"""Pure ``run_selftest <tool>`` wrapper sections.

SCOPE (factory #197, worker A). These are the battery sections whose ENTIRE
body is "run this tool's ``--selftest``, assert rc 0". Everything else lives in
its own module:

  * bespoke shell sections with real logic ................... worker B
  * harness self-tests (lock/chunk/cgroup/scratch/receipt) ... worker D
  * cache .................................................... worker E

One function, one parameter per tool, so ``-k`` and ``-m`` select individual
tools::

    pytest tools/tests/pytest/tools/test_tool_wrappers.py -k oc-seal
    pytest tools/tests/pytest/tools/test_tool_wrappers.py -m "not slow"

THE CONTRACT: RC, NOT STDERR
----------------------------------
The shell harness's ``run_selftest`` asserted EXACTLY ONE thing: the exit code.

    run_capture "$t --selftest" timeout --kill-after=30 "$_st" env \\
        OC_DEPLOY_STATE_DIR="$sd" "$_tp" --selftest
    _rc=$?
    [ "$_rc" = 124 ] && note "... HUNG -- killed at the ${_st}s bound (#753)"
    return "$_rc"

Every caller is ``run_selftest <tool> && ok <label> || bad <label>``, so the
whole assertion is ``rc == 0``. There is NO stderr contract anywhere in the
harness -- asserting ``err == ""`` here would INVENT one, and it would be
wrong: ``oc-rebase-safety`` prints its SUCCESS line ("selftest: 33/33 OK") to
stderr, and ``oc-attrib`` / ``oc-audit-ship`` / ``oc-tg-audit`` print benign
progress there. All are rc 0 and healthy. Asserting rc is therefore the
faithful port, not a vacuous one. Non-vacuity lives in three other places:

  1. Every tool in ``TOOLS`` was EXECUTED and verified to return a real,
     multi-case verdict (``selftest OK: 9/9``, ``PASS=44 FAIL=0``,
     ``117/117 passed``, ...). None is a no-op stub. A tool whose ``--selftest``
     were absent or a bare ``exit 0`` is a FALSE GREEN and is not listed.
  2. ``test_tool_selftest_reports_something`` asserts the selftest actually
     PRINTS a verdict. A stub that silently exits 0 cannot satisfy it, so the
     rc-only assertion above cannot be satisfied by a no-op.
  3. Timeouts are per-tool, so a slow-but-legitimate selftest
     cannot red spuriously -- the defect the shell harness documented.

TIMEOUTS ARE PER-TOOL, NOT A BLANKET BOUND
------------------------------------------
A blanket short bound would red a slow-but-legitimate selftest: the shell
harness's own 1800 s default existed because the longest section takes 296.5 s.

Each bound is sized on the LOADED figure, not the quiet one, with >= 2x headroom
on it, because the loaded figure is the regime this module actually runs in.
``oc-wt`` takes 21 s quiet and 118 s under load. A bound sized on the quiet
number would red `oc-wt` at 118 s against 180 s -- a spurious failure, which is
the exact defect the shell harness documented.

The tools that take minutes carry ``@pytest.mark.slow`` so ``-m "not slow"``
deselects them rather than stalling a quick gate.

EVERY LEG IS BOUNDED BY A COUNTING SEMAPHORE, NOT SCHEDULED BY A TABLE
-------------------------------------------------------------------------
A ``--selftest`` is a process TREE (78-85 pids peak for one, measured), so the
safety property is "at most N trees at once". ``serial_box`` is that bound: N
lock files derived from the LIVE pids cap, and a leg takes any one of them.
The legs carry NO ``serial`` and NO ``xdist_group`` marker -- they are plain
parametrized tests that xdist dispatches like any other. See the semaphore
block below for the cost table this replaced and what it cost.
``-n 0`` is unchanged: one lock file, uncontended.
"""
from __future__ import annotations

import fcntl
import hashlib
import os
import json
import pathlib
import re
import subprocess
import tempfile

import pytest

import conftest as cf
from lib import receipt as _receipt

# ---------------------------------------------------------------------------
# (tool, timeout_seconds) -- timeout is a hard per-call bound, REQUIRED by the
# fixture (an omittable bound is a bound that gets omitted; #753 is that hang).
# Wall time is in the comment so the next reader can audit the headroom instead
# of trusting the number.
# ---------------------------------------------------------------------------
TOOLS = [
    # -- fast: seconds. Loaded-box headroom in the comment ------------------
    ("oc-verify-order",         120),   #   2.1 s
    ("oc-verify-job",           120),   #   5.7 s
    ("oc-verify-artifact",      120),   #   4.6 s
    ("oc-seal",                 120),   #   2.9 s
    ("oc-pr-atomicity",         120),   #   2.2 s
    ("oc-attrib",               180),   #  10.4 s  benign stderr, rc 0
    ("oc-features",             120),   #   3.5 s
    ("oc-issue-sweep",          120),   #   5.6 s
    ("oc-review-persist",       120),   #   5.8 s
    ("oc-wt",                   400),   #  21.1 s quiet / 118.1 s loaded
    ("oc-drift-check",          180),   #  38.3 s
    ("oc-branch-sweep",         120),   #   7.1 s
    ("oc-pr-fault-scope",       120),   #   6.7 s
    ("oc-smoke-evidence",       180),   #  17.5 s
    ("oc-issue-log",            120),   #   9.9 s
    ("oc-audit-ship",           120),   #   2.9 s  benign stderr, rc 0
    ("oc-tg-audit",             120),   #   0.9 s  benign stderr, rc 0
    ("oc-rebase-safety",        120),   #   4.1 s  success line on STDERR
    ("oc-roster",               180),   #   7.0 s
    ("oc-watcher-audit",        180),   #   7.9 s
    ("oc-lint-laws",            180),   #  21.7 s
    ("oc-log-search",           120),   #   3.3 s
    ("oc-census",               180),   #   7.0 s
    ("oc-claims-single-source", 120),   #   3.6 s
    ("oc-start",                300),   #  14.8 s
    ("oc-smoke",                300),   #  37.3 s
    # #190: both carry hermetic offline fixture suites (17 and 11 legs) and a
    # deliberate concurrency race in the vacuum's receipt leg, which retries up
    # to 6 times to make its race land.
    #
    # SIZED ON THE LOADED FIGURE (#381). These two rows used to read 180 s with a
    # QUIET wall in the comment (13.0 s / 12.0 s), which is 13.8x on the number
    # written down but only 1.05x and 1.00x on the LOADED walls actually observed
    # -- so both red a loaded box by construction, the exact defect this module's
    # header says a bound exists to prevent. The old note here claimed "~4x
    # headroom", which was wrong in both directions: it matched neither the
    # quiet ratio (13.8x) nor the loaded one (~1x).
    #
    # Measured on this 4-core box with the battery at `-n 4` (factory #381, box
    # at load1 12.84, load5 13.52, psi_cpu avg10 21.89 -- the run that produced
    # the 909/2 red):
    #   oc-db-verify   171.27 s loaded  -> bound 420 s = 2.45x
    #   oc-db-vacuum   >180 s  loaded   -> KILLED at the old 180 s bound, so that
    #                   is a LOWER bound on its loaded wall, never a measurement.
    #                   Sized at 600 s -- ABOVE oc-db-verify's 420 s -- because
    #                   this leg carries the retry-to-6 concurrency race, so its
    #                   true loaded wall is plausibly higher still. 600 s is 3.33x
    #                   the 180 s floor and stays >= 2x even if the truth is 300 s;
    #                   480 s would have fallen under 2x at a 240 s true wall.
    #
    # Re-measured 2026-12-12 from the landing worktree for this issue, and the
    # pathology did NOT reproduce: at load1 12.7-15.1, `-n 4`, oc-db-verify took
    # 7.0-7.4 s and oc-db-vacuum 15.5-16.7 s, and a FULL battery at load1 15.6
    # graded vacuum at 16.65 s. So the 171 s regime is sibling-lane contention
    # inside the pytest cgroup, not load average alone, and it cannot be conjured
    # on demand. The bounds are therefore sized on the INCIDENT figure, which is
    # the only measurement of the regime that actually reds -- deliberately the
    # pessimistic reading, not the friendly one.
    #
    # The `loaded=` token below is machine-readable on purpose: the guard at the
    # foot of this file parses it out of THIS table and refuses any bound under
    # 2x it, so the comments and the bounds cannot drift apart again.
    ("oc-db-verify",            420),   #  13.0 s quiet / loaded=171.27 s @load1 12.84
    ("oc-db-vacuum",            600),   #  12.0 s quiet / loaded=180.00 s killed at 180 (floor)
    # -- slow: minutes, not seconds. Deselected by -m "not slow" -----------
    # oc-notify-fanout belongs HERE, not with the fast tools: 266 s standalone
    # and 223 s under load, i.e. SLOWER than oc-gate. A 300 s bound would be
    # only 1.13x headroom -- one loaded box away from a spurious red, the exact
    # defect the shell harness documented. 600 s is 2.3x and the slow marker keeps
    # it out of a quick gate.
    ("oc-notify-fanout",        600),   # 103 cases; needs a real ledger file; loaded=81.63 s @load1 5.13 standalone
    ("oc-gate",                 600),   # loaded=169.46 s @load1 9.31 standalone
    ("oc-commit",               600),   # loaded=40.78 s @load1 10.80 standalone
    ("oc-ledger",               600),   # loaded=299.55 s @load1 1.71 standalone (PASS=1068); the @-n 4 OC_DEV_STATE red (#448) is FIXED -- leg passes in 292-313 s
    ("oc-ship",                 900),   # orchestrator, execs ship-selftest.sh; loaded=355.51 s @load1 8.07 standalone
    ("oc-issue-dispatch",       900),   # 226+ legs; oc-roster classify 120 s budget; loaded=26.99 s @load1 4.77 standalone
    ("oc-land",                 300),   # real git fixtures (bare origin + lane tree); loaded=41.99 s @load1 4.82 standalone
    # -- coverage gap closed (#270): tools whose --selftest no pytest leg drove.
    # Each wall time below was MEASURED standalone on 2026-11-30, not inherited;
    # the bound is ~3x that so a loaded box does not red them spuriously.
    # #382: the selftest grew 117 -> 181 assertions when the watcher landed, so
    # the pre-rewrite 6.0 s figure is 6x stale. Sized on the LOADED wall, per the
    # header law: 42-52 s observed standalone on a loaded box (load1 10.2-13.9,
    # psi_cpu avg10 77-90), so 180 s is 3.46x on the worst of them. The old 60 s
    # bound was 1.15-1.43x on that regime and red a healthy tool by construction
    # -- the same defect class as #381, caught in the same battery.
    #
    # #393: 181 -> 183 assertions (the two waitfor-contract arms), and the inner
    # 12 s ceiling that made a loaded arm red a HEALTHY tool is gone -- `waitfor`
    # now takes SECONDS, bounded per arm by WAIT_SECS (30 s) and across all waits
    # by WAIT_TOTAL_SECS (90 s); see oc-poll's header for why the aggregate is
    # summed WAIT time and NOT a leg deadline. Re-measured on this box at load1
    # 8-17: 57.6-96.4 s standalone, 51.3-161.0 s inside the pytest leg (the 161 s
    # outlier was load1 16.7 on 4 cores, where NON-wait subprocess spawns -- not
    # the waits, which totalled 8-17 s -- dominate). The 180 s bound is unchanged
    # and still correct: it is the OUTER net, and the fix removed the INNER 12 s
    # ceiling that reddened a healthy tool, so a red at 180 s now means a real
    # hang rather than the starvation race #393 was filed for.
    ("oc-poll",                 180),   #   6.0 s quiet / loaded=52.00 s @load1 13.9
    ("oc-fmt",                   90),   #  18.2 s
    ("oc-issue-close",           90),   #  22.3 s
    # #348: oc-harvest-census (117.5 s) and oc-harvest-dispatch (473.0 s) were
    # the SLOW tier's two heaviest legs. Both tools were retired to
    # tools/archive/ with zero live callers, so their legs are gone -- and with
    # them 590 s of the battery's wall time.
    # #437 RESIZE (600 -> 900), sized on a 2026-12-30 measurement, NOT a hunch.
    # The old row read "166.5 s" -- measured 2026-11-30 at e8b0cb87b, when
    # `tools/tests/deploy-selftest.sh` (the suite oc-swap execs) was 3059 lines
    # and `oc-swap` itself 693. They are 6053 and 1527 today, so the figure
    # described a tree HALF this size: stale by construction, the same defect
    # class as the #381 figures it sat beside.
    #   measured 2026-12-30 on this 4-core box:
    #     423.70 s  the pytest leg at `-n 0` (serial quiet floor), load1 0.85
    #     407.71 s  standalone --selftest, load1 0.34 (the quiet-box re-measure)
    #     409.15 s  the leg under the GATE's own `-n 4`, four SLOW legs at once
    #               (the semaphore's full width) -- NO amplification vs the floor
    #   900 s = 2x the WORST of those (423.70 -> 847.4, rounded up), matching the
    #   oc-ship / oc-fanout / oc-issue-dispatch tier. Sized on the highest figure
    #   observed, never on a friendly one (#381's doctrine).
    ("oc-swap",                 900),   # replaces the live binary; loaded=423.70 s @load1 0.85 serial (409.15 s @-n 4, 407.71 s standalone)
    ("oc-fanout",               900),   # 593 legs; loaded=423.83 s @load1 1.15 standalone (407.06 s @-n 4) -- 2.12x, bound unchanged
    # #304: the WATCHDOG had NO leg in this list, so its 38 selftest arms — and
    # the end-to-end stamp round trip added with the fix — never ran in the gate.
    # That is the same shape as the defect it fixes: a green battery over a tool
    # nothing was driving. The 8.3 s / 47-arm figure this note used to carry was
    # from that era and is stale twice over: RE-MEASURED 2026-12-07 at 145.3 s
    # standalone over 259 legs (`time ./tools/ship/oc-ship-watch --selftest`
    # -> real 2m25.3s, user 24.3s, sys 31.0s, rc 0, selftest 259/259 OK).
    #
    # The measurement pass this note used to defer is done, and it settles the
    # direction: the LOADED figure is the larger one, so 180 s was already a
    # flake, not headroom debt. Measured 2026-12-07 on this 4-core box:
    #   143 s   quiet, load 2.75, direct       (rc 0, 259/259 OK)
    #   189 s   under the battery's own -n 4   -> KILLED at the old 180 s bound
    #   243 s   4 concurrent selftest runs, load 12.15 (all 4 rc 0, 259/259 OK)
    #   300 s   FIRED in a battery run at load 16.69 -> the leg was killed
    # The old note's 113.8 s "loaded, FASTER than standalone" reading was taken
    # before the 259th arm existed and against a different tree; it is withdrawn.
    # The scale is BOX LOAD, not worker count: the same 259 legs take 143 s quiet
    # and 243 s at 4x concurrency, and the bound fired for real at load 16.7. A
    # 300 s bound is therefore 1.23x the measured 4x-concurrency case and BELOW
    # the load-16.7 case, i.e. a false-red generator on a busy box -- the exact
    # defect the shell harness documented. 600 s is 2.5x the worst clean-tree
    # measurement and matches the slow-tier neighbours (oc-gate 600, oc-commit
    # 600); the wall this leg contributes is unchanged by the bound, because a
    # bound only costs time when it FIRES.
    ("oc-ship-watch",           600),   # 143 s quiet / 243 s at 4x / fired at 300 s
    ("oc-opt-refresh",          120),   # 5.9 s (15 hermetic arms, stub gh/systemctl/ssh)
]
# REMOVED 2026-12-30: `oc-questions` used to be DELIBERATELY ABSENT from TOOLS.
# Its selftest did not finish — it ran past a 300 s wall and leaked
# /tmp/questions-selftest-* dirs (9 orphans, oldest 2026-11-23), so it was held
# out until the trap+reap fix (#271). The register then LEFT THIS TREE by owner
# ruling (the register belongs only in the meta-factory), so the name has no
# TOOLS row to enter and no SLOW membership; it is gone, not held out.
#
# Measurement note: the wall times above come from a `time | tail -1` probe, so
# the durations are sound but the probe's rc was `tail`'s, not the tool's. Each
# entry is justified by the tool's OWN printed verdict ("selftest OK",
# "PASS=17 FAIL=0", "593 pass, 0 fail", "148/148 OK"), which is the evidence
# `test_tool_selftest` asserts on.

SLOW = frozenset({
    "oc-notify-fanout",
    "oc-gate",
    "oc-commit",
    "oc-ledger",
    "oc-ship",
    "oc-issue-dispatch",
    "oc-land",
    # the measured-minutes tier added by #270: each is >100 s standalone, so a
    # quick gate must be able to deselect them with -m "not slow".
    # #348 retired oc-harvest-census and oc-harvest-dispatch to tools/archive/,
    # so their SLOW memberships went with their TOOLS rows.
    "oc-swap",
    "oc-fanout",
})

TIMEOUTS = dict(TOOLS)

# ---------------------------------------------------------------------------
# factory #437: THE SLOW TIER IS PATH-SCOPED, NOT BLIND
# ---------------------------------------------------------------------------
# THE DEFECT THIS SECTION EXISTS FOR. `SLOW` below marks tools whose
# `--selftest` takes minutes. `pytest.ini` carries `-m "not slow"`, so EVERY
# SLOW leg is deselected on EVERY gate run, whatever the lane changed. A lane
# that rewrote `oc-ship`'s chain-wake path got a green gate having executed
# ZERO of oc-ship's 633 selftest legs (55 of them `wake-*`) -- the exact
# "green battery over a tool nothing was driving" shape this module has been
# fixing since #304, one layer up. The SLOW mark was doing the job of "do not
# pay 25 minutes for an unrelated doc edit" and, as a side effect, of "never
# test these tools here at all".
#
# THE FIX: the SLOW mark becomes CONDITIONAL on whether that tool's own
# dependency closure was touched in the gate's range. A SLOW tool whose files
# changed in the range ships its leg UNMARKED, so `-m "not slow"` no longer
# deselects it and the gate runs it. Nothing else changes: a SLOW leg nobody
# touched keeps its mark and stays deselected.
#
# WHAT THE RANGE IS
#   base = $OC_GATE_BASE when set (a sha or ref -- the caller states its range)
#          else `git merge-base origin/main HEAD`
#          else the range is UNAVAILABLE.
#   touched = `git diff --name-only <base>` (committed, staged AND worktree:
#          the base-to-worktree diff, so an uncommitted edit wakes its tool
#          too) plus untracked files under `tools/`
#          (`git ls-files --others --exclude-standard`).
#          `tools/tests/battery-last.json` is EXCLUDED: every battery run
#          rewrites it, so including it would wake on every run for no reason.
#   EMPTY OR UNAVAILABLE RANGE -> the behaviour before #437, exactly: every
#          SLOW leg stays deselected. That is what makes the change cost-free
#          on `main` and on a clean tree, and it is asserted below -- a
#          worktree whose base cannot be resolved must not silently begin
#          running a 25-minute tier.
#
# WHAT COUNTS AS "THAT TOOL'S FILES"
#   the tool file itself, plus `lib.cache.sourced_libs()`'s TRANSITIVE closure
#   of `tools/lib/*` and `tools/tests/*` -- the same closure the #197 selftest
#   cache hashes, so "what this tool depends on" has ONE definition in this
#   suite rather than two that can drift apart. That mapping is the honest one:
#   a change to `tools/lib/oc-deploy-lib.sh` wakes oc-ship, oc-swap and
#   oc-fanout because all three source it; a change to `tools/lib/oc-log.sh`
#   wakes every SLOW leg, because every SLOW leg sources it -- which is exactly
#   what a shared-library edit should do (widest blast radius of any edit, and
#   before #437 it cost ZERO SLOW legs).
#   Over-inclusion is the safe direction: a leg woken too often costs wall
#   time, a leg NOT woken because a dep went unseen costs coverage. So the
#   closure is lib.cache's (inclusive by its own docstring) and never a
#   hand-maintained list that can go stale.
#
# THE ESCAPE HATCH: `OC_GATE_ALL_SLOW=1` wakes EVERY SLOW leg, range ignored.
#   `python3 -m pytest -m slow` is the whole-suite request; this env var is for
#   a gate-shaped run that wants the tier inside the gate's own `-n 4`.

_GIT_TIMEOUT_S = 30
_ENV_GATE_BASE = "OC_GATE_BASE"
_ENV_ALL_SLOW = "OC_GATE_ALL_SLOW"


def _git(root, *args):
    """stdout of a git call in ``root``, or ``None`` when git cannot answer.

    Every failure mode (git missing, not a repo, bad sha, timeout) returns
    ``None`` rather than raising: this runs at COLLECTION time, and a
    collection-time exception would turn a missing `origin/main` into an
    import error that kills the whole battery. ``None`` reads as "range
    unavailable", which the caller turns into "keep the current behaviour".

    THE `except` IS NAMED, NOT BARE (#437). A bare ``except Exception`` turned a
    programming error inside this helper into "range unavailable", which is a
    LEGITIMATE, SILENT, COVERAGE-LOSING state -- so the whole tier could be
    deselected for ever while every leg read green. It did exactly that: this
    module used ``subprocess`` without importing it, so every call raised
    ``NameError``, the bare clause swallowed it, ``_touched_paths`` returned
    ``None`` and no SLOW leg ever woke. A ``NameError``/``AttributeError`` is a
    bug in the helper and must PROPAGATE; only the three failures that MEAN
    "git could not answer" are swallowed here.
    """
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), *args],
            capture_output=True, text=True, timeout=_GIT_TIMEOUT_S)
    except (OSError, subprocess.SubprocessError, ValueError):
        return None
    if proc.returncode != 0:
        return None
    return proc.stdout


def _gate_base(root):
    """``(base, source)`` for the gate's diff range; ``(None, why)`` when none.

    ``$OC_GATE_BASE`` WINS over the merge-base, because a caller who sets it is
    stating the range explicitly (an A/B harness, a PR against another base, a
    lane whose origin/main has moved). It is taken verbatim and VERIFIED by the
    diff call rather than validated here: a bogus sha makes `git diff` fail,
    which yields ``None``, which is the safe direction.
    """
    env = os.environ.get(_ENV_GATE_BASE, "").strip()
    if env:
        return env, _ENV_GATE_BASE
    out = _git(root, "merge-base", "origin/main", "HEAD")
    if out and out.strip():
        return out.strip().splitlines()[0], "merge-base origin/main HEAD"
    return None, "no %s and no 'origin/main' merge-base" % _ENV_GATE_BASE


def _touched_paths(root):
    """Repo-relative paths touched in the gate range; ``None`` if unavailable.

    ``None`` (unavailable) and ``frozenset()`` (an empty diff) mean the same
    thing to the caller -- wake nothing -- but stay distinct so a test can tell
    "the range could not be resolved" from "the range resolved to nothing":
    the first is a fallback, the second is a clean tree.
    """
    base, _why = _gate_base(root)
    if base is None:
        return None
    diff = _git(root, "diff", "--name-only", base)
    if diff is None:
        return None
    touched = {ln.strip() for ln in diff.splitlines() if ln.strip()}
    others = _git(root, "ls-files", "--others", "--exclude-standard", "--", "tools")
    for ln in (others or "").splitlines():
        if ln.strip():
            touched.add(ln.strip())
    # Rewritten by every battery run -- see the block comment above.
    touched.discard("tools/tests/battery-last.json")
    return frozenset(touched)


def _slow_dependency_closure(tool):
    """``{repo-relative paths}`` whose change must wake ``tool``'s SLOW leg.

    The tool's own file plus the transitive `tools/lib` / `tools/tests`
    closure from `lib.cache.sourced_libs`. `lib.cache` is imported LAZILY: it
    is a pytest plugin registered by conftest, and importing it any earlier
    than conftest has registered it re-creates the rewrite ordering defect
    conftest.py:58 documents.
    """
    from lib import cache as _cache
    path = cf.tool_path(tool)
    closure = {path.resolve().relative_to(cf.REPO_ROOT).as_posix()}
    closure.update(_cache.sourced_libs(path))
    return frozenset(closure)


def _woken_slow_tools(touched, closures, all_slow=False):
    """The SLOW legs this gate must RUN, as a frozenset.

    Pure on purpose, so every rule below is driven by a test with synthetic
    inputs and none of it depends on the live checkout's git state:

    * ``all_slow`` (``OC_GATE_ALL_SLOW=1``) -> every SLOW leg;
    * ``touched`` is None or empty -> NOTHING wakes (the #437 fallback: a clean
      tree and an unresolvable range both behave as they did before the fix);
    * otherwise -> every SLOW leg whose closure intersects ``touched``.
    """
    if all_slow:
        return frozenset(closures)
    if not touched:
        return frozenset()
    return frozenset(tool for tool, closure in closures.items()
                     if closure & touched)


# Only SLOW members that are genuinely legs of this module can be woken: a name
# in SLOW with no TOOLS row has no path to mark or unmark.
_SLOW_LEGS = frozenset(t for t in SLOW if t in TIMEOUTS)
_SLOW_CLOSURES = {t: _slow_dependency_closure(t) for t in sorted(_SLOW_LEGS)}
_GATE_TOUCHED = _touched_paths(cf.REPO_ROOT)
SLOW_AWOKEN = _woken_slow_tools(
    _GATE_TOUCHED, _SLOW_CLOSURES,
    all_slow=os.environ.get(_ENV_ALL_SLOW) == "1")

if SLOW_AWOKEN:
    # Never silent: a gate that has just decided to run ten-minute legs says so
    # on the collection output, so the wall time has a visible cause.
    print("[#437] slow tier woken for %d leg(s) touched in %s: %s"
          % (len(SLOW_AWOKEN), _gate_base(cf.REPO_ROOT)[0] or "<unavailable>",
             ", ".join(sorted(SLOW_AWOKEN))))


# ---------------------------------------------------------------------------
# THE DECLARED LOAD-SENSITIVE SET: the legs that get ONE bounded retry, and why
# a retry is the honest reading rather than a mask over a wrapper defect
# ---------------------------------------------------------------------------
# `oc-ledger --selftest` carries its own 10-way concurrent-append probe
# (tools/state/oc-ledger:4000, case `race-max-n`: ten backgrounded `stamp`
# calls, then asserts the max `n` advanced by exactly 10). Under box load that
# probe loses appends, and the tool reports it as a case failure:
#
#     FAIL selftest - race-max-n (want rc=919 got rc=916)
#     oc-ledger selftest: PASS=740 FAIL=1
#
# That is a REAL load-sensitivity inside oc-ledger's own concurrency probe --
# not a wrapper bug, and not something the `serial_box` flock can fix, because
# the contention is with the SIBLING LANES on this shared box (four worker
# worktrees), not with another leg of this module. The discriminator is BOX
# LOAD, not worker count: at load 8 the probe is 6-for-6 clean, at load 21 it
# loses 3-4 appends, and no `-n` setting changes that. Retrying once costs a
# second ~296 s leg ONLY on an already-failed run, and it separates "the tool's
# race probe got starved by a neighbour" from "the tool is broken" -- which is
# the same distinction the shell harness drew for a HUNG leg (rc 124 is not a tool
# verdict either).
#
# The set was ORIGINALLY this one leg, and the comment here said a second tool
# needing a retry "should be REPORTED, not silently widened". Factory #267 is
# what that policy produced: three consecutive gate batteries at ONE clean tree
# gave 670/0, then 669/1 (oc-attrib), then 669/1 (the wall-clock branch-sweep
# leg) -- two runs, two DIFFERENT failures, each passing standalone 3/3. The
# policy was not wrong about the RISK (a blanket retry hides a regression); it
# was wrong about the remedy, because it made "this leg is load-fragile" a fact
# that lived only in a human's memory. Reported is not recorded.
#
# So the set is DECLARED and the retry is RECORDED. `lib/receipt.py` writes
# every retried pass into the receipt's `retried` field, which is the artifact
# the version-bump gate reads -- so widening the set no longer hides anything:
# a retried PASS is green AND visibly second-attempt, and a leg that fails
# TWICE still fails (the retry never records and never launders). That is the
# whole difference between a retry and a mask.
#
# The measured members, from #267's batteries plus the recurrence at b0e5d38f4:
#
#   oc-ledger    race-max-n: ten backgrounded appends, box load loses some
#   oc-attrib    a starved fork() makes `git interpret-trailers` exit 128, the
#                trailer degrades to empty and the selftest reports a MAPPING
#                bug (#266 -- the swallowed status is why it looks like one)
#   oc-features  failed once in a battery at b0e5d38f4, passed 3/3 alone, and
#                the re-run battery was 678/0
#   oc-poll      #393: its selftest waits on WALL-CLOCK WAKES -- eleven
#                `waitfor` arms spawn real detached watchers and wait for them
#                to log a wake or exit. Under box contention a watcher that
#                legitimately takes longer than its arm's ceiling returns
#                rc != 0 from the INNER arm, so the leg reds while the tool is
#                healthy: at 0d042eaaf the leg took 94.4 s against its declared
#                loaded=52.00 s (1.8x) and still inside the 180 s bound, i.e. it
#                never timed out. The retry is the right remedy for the same
#                reason as oc-ledger's race probe -- the contention is with
#                SIBLING LANES on the shared box, which `serial_box`'s
#                per-worktree flock cannot see. #393 ALSO fixed the inner
#                ceiling (waitfor took a tick COUNT, so `waitfor 60` was 12 s,
#                not 60 s); the retry remains the honest second line, because a
#                loaded box can starve any wake-based arm and the receipt should
#                say so via `retried=["oc-poll"]` rather than hide it.
#
# NOT a blanket retry, still: every other leg runs ONCE. Retrying a leg that
# fails for a real reason would cost a second attempt to learn the same thing.
# `oc-swap` JOINED THIS SET 2026-12-30 (#458), and the evidence is a measured
# spread on ONE tree, not a stale figure: 409.15 s at -n 4 on a quiet box (the
# figure the 900 s bound was sized from, taken at 09b8cae3e with deploy-selftest.sh
# already 6053 lines) against 902.6 s killed AT that bound in a full single-flight
# battery while the box carried load1 7.84 and PSI io avg300 20.74. The suite's own
# growth story (`3059 -> 6053`) is what motivated those bounds, not what invalidates
# them; the invalidation here is CONTENTION, which is exactly what this set exists
# for. Its costliest leg had no retry, so one loaded window red the whole battery.
LOAD_SENSITIVE = frozenset({"oc-ledger", "oc-attrib", "oc-features", "oc-poll", "oc-swap"})

# The measured roster, as a PIN rather than prose. `test_the_load_sensitive_set_
# names_legs_the_battery_actually_runs` requires this whole set to be declared,
# so a future edit that DELETES a member reddens instead of quietly narrowing
# the retry -- the failure mode #381 records for the loaded= tokens (a missing
# pin lets the guard stay green when the token is deleted). Its mutation
# control, `test_deleting_a_pinned_member_reddens_the_roster_guard`, proves the
# pin bites rather than asserting it in a comment.
MEASURED_LOAD_SENSITIVE = frozenset(
    {"oc-ledger", "oc-attrib", "oc-features", "oc-poll", "oc-swap"})

# ---------------------------------------------------------------------------
# THE ONE SAFETY BOUND: a counting semaphore over the live pids cap
# ---------------------------------------------------------------------------
# A `--selftest` is not one process. Every tool here forks git, mktemp, grep,
# jq and often its own sub-selftests, so ONE leg is a process TREE, and the
# trees of two legs overlap the instant they run concurrently. The property
# that must hold is therefore "at most N trees at once" -- NOT "which worker
# runs which tool". Only the first is safety; the second was decoration.
#
# The width comes from the LIVE cap (`_wrapper_slots()` below): one tree per
# 128 pids of this run's own cgroup `pids.max`, never more than
# `OC_WRAPPER_SLOTS` asks for, never fewer than one. Measured: one selftest
# alone peaks at 78-85 pids, four concurrent at 103 (all four exited 0),
# against the 512 cap a `-n 4` run gets from `caps_for(4)`.
#
# `serial_box` is that bound, and it is a plain COUNTING SEMAPHORE: N lock
# files in TMPDIR, and a leg takes whichever one is free (it starts its scan at
# its own position in `TOOLS`, so the choice is deterministic and reproducible
# but never a pin). There is no cost table and no per-tool weight, because the
# WIDTH of the semaphore is the only thing safety depends on -- which file a
# leg takes is irrelevant to it.
#
# WHAT USED TO BE HERE, AND WHY IT IS GONE (measured 2026-12-07)
#   A hand-maintained `SLOT_WEIGHT` table (36 rows of measured seconds), an LPT
#   bin-packer (`_assign_slots`) that dealt those weights into N lanes, and one
#   `xdist_group` per lane so `--dist loadgroup` would pin each lane to one
#   worker. That was a SCHEDULER bolted on top of a SAFETY device, and it cost
#   more wall clock than it bought:
#     * a tool with no table row fell back to its BOUND -- a safety ceiling with
#       ~3x headroom -- so `oc-ship-watch` (no row) was dealt ALONE into slot 0
#       at its 180 s bound while the other three lanes landed at ~148 s. It
#       became the critical path by construction.
#     * four `xdist_group`s are pinned one-per-worker under `--dist loadgroup`,
#       so the wrapper lanes occupied ALL FOUR workers and left nothing free
#       for the other ~1232 s of ungrouped work.
#     * measured shard imbalance: `tool-selftests-s3` 680.7 s against
#       `tool-selftests-s1` 246.3 s, where the ideal is 444.5 s each.
#     * the table drifted silently: a row's comment claimed 51.0 s / 201 legs
#       where the re-measured figure was 123.6 s / 259 legs.
#     * it overloaded `serial`, which should mean "must not overlap another
#       serial leg" (the claim the witness machinery reasons about) and instead
#       meant "is in this group" for 42 legs.
#
#   The legs are now PLAIN PARAMETRIZED TESTS. xdist schedules them; the
#   semaphore bounds them. No leg's cost is an input to anything.

# Slots. Read from the environment so the gate's value is visible and a lane can
# pin it for a control run.
#
# DEFAULT = 4, CLAMPED DOWN BY THE LIVE pids CAP (#288, measured 2026-12-01).
# The default was 1 -- the historical mutex -- because the old premise was that
# one selftest tree already sat at 64% of a box-wide ``pids.max = 64``. That
# premise is gone: ``pytest-cgroup`` re-execs into a per-run scope whose
# ``TasksMax`` is ``128 x n``, so at ``-n 4`` the cap is 512 and four trees
# measured a peak of 69 pids (13% of the cap). The mutex was leaving 2.5x on the
# table for a cap that no longer exists:
#
#     arm                       -n  slots   wall     (this module, 42 legs)
#     A control                  2    1     162.5 s
#     B                          4    1     171.0 s   (-n alone gains nothing)
#     C                          2    4      91.2 s   (clamp 4->2, 256 cap)
#     D                          4    4      65.7 s   <- 2.47x, the default now
#     D repeat x2                4    4      52.7 / 52.1 s, 42 passed each
#
# WHY A DEFAULT OF 4 IS STILL SAFE, and not just fast: ``_wrapper_slots`` clamps
# to ``min(asked, cap // 128)``, so a task-runner scope that fails open at
# ``pids.max = 64`` still gets exactly ONE slot -- the historical mutex -- with
# no environment change and no caller action. The clamp is the safety property;
# the default only sets what happens when the cap is large enough to allow it.
# A caller wanting the old behaviour byte-for-byte sets ``OC_WRAPPER_SLOTS=1``,
# which is exactly how arm A above was measured.
#
# SCOPE OF THOSE ARMS: they measure the wrapper LANE, not the whole battery.
# A full battery is a different question, and #289 measured it separately (six
# serial arms, warm and cold kept apart). The gate moved to ``-n 4`` there,
# judged against the incumbent ``-n 2`` in the incumbent's own regime: warm
# 175.9 s vs 294.7 s (-40%), cold 276.4 s vs 283.2 s (-2.4%). Those are
# WORKER-COUNT results and they do not touch this default -- slots=4 at ``-n 4``
# costs ~1.9 s over slots=1 in isolation (21.0 s vs 22.9 s on test_swap.py), so
# the slot split is not what makes a battery slower or faster. The two levers
# are independent and both moved in the same direction. See the ``-n 4`` block
# in pytest.ini.
#
# CLAMPED BY THE LIVE pids CAP, NOT BY THE REQUESTED NUMBER.
#
# The cap that bounds these trees depends on HOW the battery was launched, and
# the two paths disagree by 8x -- measured on this box, 2026-12-01:
#
#   * launched from the daemon (``opencrabs-ops.service``): ``pytest-cgroup``
#     re-execs into its OWN transient scope with ``TasksMax = 128 x n``
#     (``lib/cgroup.py:PER_WORKER["TasksMax"]``), so ``-n 4`` runs under 512.
#   * launched from a TASK-RUNNER scope (``oc.slice/oc-tasks.slice/run-*.scope``):
#     the plugin sees a ``.scope`` leaf, says "already outside a service cgroup
#     — no isolation needed", and FAILS OPEN. The run then inherits that
#     scope's ``pids.max = 64``. Thirteen such scopes were live on this box.
#
# That second path is not hypothetical: a peer battery launched from a task
# scope reddened ``test_a_refused_stamp_is_never_silent`` with
# ``BlockingIOError: [Errno 11]`` raised INSIDE ``subprocess.Popen`` — the FORK
# itself refused, ten concurrent stamps under a 64 cap. The same leg passed
# alone in 2 s and had passed an hour earlier on a 256-cap scope. So a slot
# count validated only against 512 is not validated at all.
#
# The rule is therefore the SMALLER of the two bounds, read from the cgroup the
# process is actually in rather than from a comment: one slot per 128 pids of
# the live cap, never more than the caller asked for, never fewer than one.
# ``pids.max`` of ``max`` (unbounded) is treated as the requested number.
#
#   cap   64 -> 1 slot   (the fail-open / task-scope path)
#   cap  256 -> 2 slots  (the daemon path at -n 2)
#   cap  512 -> 4 slots  (the daemon path at -n 4)
#
# A clamp can only ever REDUCE concurrency, so a wrong cap costs speed and
# never a fork error — the failure mode is the safe one.
PIDS_PER_SLOT = 128          # mirrors lib/cgroup.py:PER_WORKER["TasksMax"]

def _live_pids_cap():
    """``pids.max`` of this process's own cgroup, or ``None`` when unbounded."""
    try:
        import conftest as _cf
        raw = _cf.H.pids_max_of_this_cgroup()
    except Exception:
        return None
    try:
        return int(raw)
    except (TypeError, ValueError):
        return None              # "max" or unreadable: unbounded

def _wrapper_slots() -> int:
    """The semaphore width: the caller's ask, clamped by the LIVE pids cap.

    ``OC_WRAPPER_SLOTS`` defaults to 4 (see the block above ``PIDS_PER_SLOT`` for
    the arms behind that number). The default is only a REQUEST: the clamp below
    is what decides, and it can only ever REDUCE the width, so a run can never be
    wider than its cgroup's pids budget allows.
    """
    try:
        asked = max(1, int(os.environ.get("OC_WRAPPER_SLOTS", "4")))
    except ValueError:
        asked = 4
    cap = _live_pids_cap()
    if cap is None:
        return asked
    return max(1, min(asked, cap // PIDS_PER_SLOT))

WRAPPER_SLOTS = _wrapper_slots()


# Plain parametrized legs. No `serial`, no `xdist_group`: neither claim is true
# any more. These legs ARE allowed to overlap each other, up to `WRAPPER_SLOTS`
# trees -- that is what the semaphore is for -- so marking them `serial` would
# be a false claim about them, and a group marker would only bind under
# `--dist loadgroup`, where a whole lane pinned to one worker is exactly the
# scheduling this module stopped doing.
def _leg_marks(tool, woken):
    """The marks one ``tool`` leg carries: SLOW unless ``woken`` frees it (#437).

    One function so the rule is testable with synthetic sets -- the real
    decision depends on the live checkout's git range, and a leg that could
    only be exercised on a tree with the right diff would be untested in CI.
    """
    return (pytest.mark.slow,) if tool in SLOW and tool not in woken else ()


PARAMS = [
    pytest.param(
        tool,
        id=tool,
        # #437: the SLOW mark is CONDITIONAL. A tool in SLOW stays deselected
        # UNLESS its own dependency closure was touched in the gate range
        # (SLOW_AWOKEN, computed above) -- then it ships UNMARKED so `-m "not
        # slow"` no longer drops it. With an empty or unresolvable range
        # SLOW_AWOKEN is empty and every SLOW leg is deselected exactly as
        # before #437. The mark decision has to happen HERE, at parametrize
        # time: a fixture cannot undo `-m "not slow"`, because addopts'
        # selection has already run by the time a fixture is built.
        marks=_leg_marks(tool, SLOW_AWOKEN),
    )
    for tool, _ in TOOLS
]

# The tool's position in TOOLS. It seeds the semaphore's scan order and nothing
# else: the WIDTH of the semaphore is the safety property, so which lock file a
# leg takes is arbitrary -- only that the choice is deterministic and that no
# leg's runtime is an input to it.
_TOOL_INDEX = {tool: i for i, (tool, _) in enumerate(TOOLS)}


def _semaphore_paths(digest: str, width: int) -> list:
    """The ``width`` lock files that make up the counting semaphore.

    One file per concurrent selftest tree. A leg holds exactly one, so at most
    ``width`` trees can be running -- which is the whole safety property. The
    files are per-WORKTREE (``digest`` is taken from the repo root) so a sibling
    lane in its own worktree does not serialise against this one.
    """
    base = pathlib.Path(tempfile.gettempdir())
    return [base / ("oc-pytest-wrappers-%s-%d.lock" % (digest, k))
            for k in range(max(1, width))]


def _take_a_slot(paths, preferred):
    """Take the first FREE lock, rotating from ``preferred``; block if none is.

    A counting semaphore, not a pin. Pinning each leg to ONE file (its position
    mod width) would still bound the trees to ``width``, but a long leg holding
    file 3 would idle every other leg that maps to file 3 while files 0-2 sat
    free -- a false serialisation, and exactly the shape of the cost-table
    behaviour this module just deleted. Scanning for any free file keeps the
    bound and loses nothing.
    """
    order = list(paths[preferred:]) + list(paths[:preferred])
    for path in order:
        fh = path.open("a+")
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            fh.close()
            continue
        return fh
    # All ``width`` trees are running: wait for the preferred one.
    fh = order[0].open("a+")
    fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
    return fh

# Per-tool env overrides, ONLY where env_guard's defaults are actively hostile.
#
# ``oc-notify-fanout``: env_guard sets OC_DEV_STATE to a scratch path that is
# NEVER CREATED. The selftest unsets OC_FANOUT_LEDGER for its law-17 arm and
# falls back to ``$OC_DEV_STATE/events.jsonl``; with a nonexistent directory
# the roster read fails and the WHOLE run dies rc 3 with NOTHING on either
# stream. Three probes:
#     OC_DEV_STATE=<nonexistent>  -> rc 3, silent
#     OC_DEV_STATE unset          -> rc 0, PASS=103 FAIL=0
#     OC_DEV_STATE=""             -> rc 0, PASS=103 FAIL=0
# Empty is falsy for every ``${OC_DEV_STATE:-...}`` fallback (oc-log.sh:174,
# 258,280 and oc-ledger:195), so it restores the tool's own default instead of
# pointing anywhere. It goes through the fixture's ``env=`` because
# ``run_selftest`` has no unset mechanism, and reaching into ``os.environ``
# behind the fixture's back is the exact leak class env_guard prevents.
TOOL_ENV = {
    "oc-notify-fanout": {"OC_DEV_STATE": ""},
}


@pytest.fixture
def fanout_ledger(scratch):
    """An EXISTING, empty fanout ledger.

    ``oc-notify-fanout`` dies rc 3 ``roster missing: $LEDGER`` unless its
    ledger is a real FILE (tools/notify/oc-notify-fanout:1151). The shell
    harness passed the LIVE fleet ledger; env_guard redirects
    ``OC_FANOUT_LEDGER`` into this worker's scratch where nothing has created
    the file yet. This stand-in is the shell contract, expressed as a fixture
    instead of a live path.
    """
    p = scratch.path / "fanout-ledger" / "events.jsonl"
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text("")
    return p


def _env_for(tool, fanout_ledger):
    """Env override for ``tool``, or None to inherit env_guard's redirections."""
    env = dict(TOOL_ENV.get(tool, {}))
    if tool == "oc-notify-fanout":
        env["OC_FANOUT_LEDGER"] = str(fanout_ledger)
    return env or None

@pytest.fixture
def serial_box(request):
    """The safety bound: at most ``WRAPPER_SLOTS`` selftest trees at once.

    A ``--selftest`` is a process TREE -- 78-85 pids peak for one, 103 for four
    concurrent, measured -- so what must be bounded is CONCURRENCY, not which
    worker runs which tool. This fixture is a COUNTING SEMAPHORE of
    ``WRAPPER_SLOTS`` lock files: a leg holds one for its whole body, so at most
    that many trees overlap whatever the scheduler does.

    WHY A LOCK AND NOT A MARKER: the width comes from the LIVE pids cap
    (``_wrapper_slots``), which no scheduler can know. A lock is correct under
    ANY dist mode, under ``-n 0`` (uncontended, therefore inert -- the
    serial-fallback bar pytest.ini sets), and under a future scheduler change.
    It cannot be disarmed by an ini edit.

    WHAT IT NO LONGER IS: it used to take "the slot its xdist_group was dealt",
    where the groups came from an LPT bin-packing of a hand-maintained cost
    table. That made a safety fixture into a scheduler -- and the group marker
    it keyed off binds only under ``--dist loadgroup``, so the same flock also
    had to exist as a hedge against a caller passing ``--dist load``. Both
    layers are gone (see the block above ``PIDS_PER_SLOT``); the bound never
    needed a cost model, only a width.

    Scope is the WORKTREE, not the box: the digest is taken from the repo root
    so a sibling lane running the same module in its own worktree does not block
    this one for twenty minutes. ``hashlib`` rather than ``hash()`` because
    ``hash()`` is randomized per process (PYTHONHASHSEED) and every worker would
    then open a DIFFERENT file -- no serialization at all.

    ``OC_WRAPPER_SLOTS=1`` is the historical mutex exactly: one file, legs in
    order. That is the control, not a second design.
    """
    # One level deeper than the flat layout: this file is filed under
    # ``pytest/tools/``, so the repo root is parents[4], not parents[3].
    root = pathlib.Path(__file__).resolve().parents[4]
    digest = hashlib.sha1(str(root).encode()).hexdigest()[:12]
    tool = (request.node.callspec.params.get("tool")
            if hasattr(request.node, "callspec") else None)
    preferred = _TOOL_INDEX.get(tool, 0) % max(1, WRAPPER_SLOTS)
    fh = _take_a_slot(_semaphore_paths(digest, WRAPPER_SLOTS), preferred)
    try:
        yield
    finally:
        fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
        fh.close()

def _run_with_load_retry(run_selftest, tool, bound, env, run=None):
    """Run ``tool --selftest``, retrying ONCE if it is in ``LOAD_SENSITIVE``.

    Split out of the test so the retry policy is ONE testable function: a leg
    that asserts "the retry happened and was recorded" needs to drive this
    directly, without a 296 s ``oc-ledger`` leg and without depending on a real
    flake landing on the night the suite runs.

    THE CONTRACT, in order of importance:

    1. **Only a declared member is retried.** Everything else runs once, so a
       genuine regression costs one attempt to learn, not two.
    2. **Only a PASS is recorded.** ``_receipt.note_retry`` is called after the
       second attempt succeeds and never before, so a leg that fails TWICE
       records nothing and falls through to the caller's assertions as a RED.
       This is the property that keeps a retry from laundering a regression.
    3. **The receipt stays green.** A retried pass is a PASS -- the bump gate
       refuses anything else -- and the ``retried`` list is how the gate's
       reader learns it took two attempts. A red verdict here would turn a busy
       box into a blocked release, which is #267's whole complaint.
    4. **A first-attempt pass records nothing.** ``retried`` is empty on a clean
       run, so its presence means exactly one thing.

    ``run`` is passed straight to ``_receipt.note_retry`` and exists so a test
    can observe the write without patching ``_receipt._CURRENT`` -- that global
    is what the run counts every test through, so a leg that swapped it out to
    watch a retry would silently stop the real run counting its own pass.
    """
    result = run_selftest(tool, timeout=bound, env=env)
    if tool not in LOAD_SENSITIVE or not (result.timed_out or result.rc != 0):
        return result
    first = result
    result = run_selftest(tool, timeout=bound, env=env)
    if result.rc == 0 and not result.timed_out:
        # Durable half first: stdout is not an artifact anyone gates on.
        _receipt.note_retry(tool, run=run)
        print(
            "\n%s: first attempt failed (rc=%s), passed on retry -- "
            "load-sensitive, recorded in the receipt's `retried` field (#267). "
            "First stderr tail:\n%s"
            % (tool, first.rc, first.err[-800:])
        )
    return result

@pytest.mark.parametrize("tool", PARAMS)
def test_tool_selftest(serial_box, run_selftest, fanout_ledger, tool):
    """``<tool> --selftest`` exits 0, within its bound, having printed a verdict.

    Three assertions, each earned:

    1. ``not result.timed_out`` -- a fired bound is NOT a tool verdict.
       The shell harness said so itself (rc 124 is "HUNG", not a failure of
       the tool). Keeping them apart stops a loaded box from looking like a
       broken tool.
    2. ``rc == 0`` -- the shell contract, verbatim (``run_selftest`` + the
       ``&& ok || bad`` at every call site). This is what the shell harness
       asserted.
    3. ``combined`` is non-empty -- the ANTI-STUB guard. rc alone cannot tell
       a real selftest from a no-op that returns 0, so a tool whose
       ``--selftest`` were a stub would be a false green here. Every tool in
       ``TOOLS`` was executed and verified to print a case count or an OK
       line, so this holds today and would have caught a stub at review.

    Deliberately NOT asserted: an EMPTY STDERR. Several healthy selftests
    report on stderr -- ``oc-rebase-safety`` prints its SUCCESS line
    ("selftest: 33/33 OK") there -- so requiring empty stderr would invent a
    contract the shell harness never had and red four healthy tools.
    """
    bound = TIMEOUTS[tool]
    result = _run_with_load_retry(
        run_selftest, tool, bound, _env_for(tool, fanout_ledger))

    assert not result.timed_out, (
        "%s --selftest HUNG -- killed at the %ss bound (#753)\n"
        "--- stdout (tail) ---\n%s" % (tool, bound, result.out[-2000:])
    )
    assert result.rc == 0, (
        "%s --selftest rc=%s (bound=%ss)\n"
        "--- stderr ---\n%s\n--- stdout (tail) ---\n%s"
        % (tool, result.rc, bound, result.err[-4000:], result.out[-2000:])
    )
    assert result.combined.strip(), (
        "%s --selftest exited 0 but printed NOTHING on either stream -- the "
        "signature of a no-op stub, not a selftest. Refusing to record it as "
        "green." % tool
    )

# ---------------------------------------------------------------------------
# #267: the retry is RECORDED, and it can only ever record a second-attempt PASS
# ---------------------------------------------------------------------------
# The policy above is worthless if it cannot be observed: a retry that is not in
# the receipt is a green verdict with a lie inside it. These legs drive
# ``_run_with_load_retry`` with a FAKE ``run_selftest`` so each property is a
# direct assertion instead of a hope that a real flake lands on the night the
# suite runs -- and they never touch a tool's 296 s selftest.

def _fake_selftest(*results):
    """A ``run_selftest`` stand-in that replays ``results``, counting calls."""
    queue = list(results)
    calls = []

    def _call(tool, *, timeout=None, extra_args=(), env=None,
              allow_live_state=False):
        calls.append(tool)
        return queue.pop(0) if len(queue) > 1 else queue[0]

    _call.calls = calls
    return _call

def _res(rc=0, out="selftest OK: 1/1\n", timed_out=False):
    return cf.Result(rc=rc, out=out, err="" if rc == 0 else "boom\n",
                     duration_ms=1.0, timed_out=timed_out, cmd=["fake"])

@pytest.fixture
def retry_sink(tmp_path):
    """A PRIVATE run dir, so a unit test's retry cannot reach the real receipt.

    The battery's own receipt is the artifact this field exists FOR, so a leg
    that recorded into it would make the gate claim a retry that never happened
    -- the exact lie #267 is about. Every helper below therefore takes the run
    EXPLICITLY instead of reaching through ``_receipt._CURRENT``, which stays
    armed for the real run.
    """
    return tmp_path

def _sink_run(run_dir):
    """A bare ``Run`` writing its per-worker files into ``run_dir``.

    ``run_dir`` is set on the OBJECT, exactly as ``test_fail_rows_come_from_per_
    worker_files`` does: the constructor reads ``OC_PYTEST_RUN_DIR``, and this
    leg must never write where the real battery is writing.
    """
    class _Cfg:
        class option:
            numprocesses = 0
    run = _receipt.Run(_Cfg(), pathlib.Path(run_dir) / "receipt.json")
    run.run_dir = pathlib.Path(run_dir)
    return run

def _recorded(run_dir):
    """Every retried id the per-worker files hold, sorted."""
    ids = []
    for f in sorted(pathlib.Path(run_dir).glob("retries.*.jsonl")):
        ids.extend(json.loads(x) for x in f.read_text().splitlines() if x.strip())
    return sorted(ids)

def _roster_failures(declared):
    """The reasons ``declared`` is NOT an acceptable load-sensitive roster.

    Split out of the test so the roster rule can be DRIVEN with a mutated set:
    a guard whose only caller passes the one good value cannot be shown to bite,
    and the mutation control below is what turns "the pin is there" into "the
    pin reddens when the token is deleted".
    """
    failures = []
    for tool in sorted(declared):
        if tool not in TIMEOUTS:
            failures.append(
                "%r is declared load-sensitive but is not a leg of this "
                "module, so the retry can never fire for it (#267)" % (tool,))
    missing = sorted(MEASURED_LOAD_SENSITIVE - declared)
    if missing:
        failures.append(
            "the measured load-sensitive roster lost %s (#267/#393); "
            "LOAD_SENSITIVE is %s and must still contain %s"
            % (missing, sorted(declared), sorted(MEASURED_LOAD_SENSITIVE)))
    return failures

def test_the_load_sensitive_set_names_legs_the_battery_actually_runs():
    """A typo in the set is a retry that silently never happens.

    The set is consulted by exact tool name, and the names come from ``TOOLS``
    -- so a member that is not in ``TOOLS`` would look like protection while
    protecting nothing. Both directions are asserted, and the measured set is
    pinned so a future edit has to say why it narrowed it (#267, #393).
    """
    failures = _roster_failures(LOAD_SENSITIVE)
    assert not failures, "\n".join(failures)
    # Non-vacuity in the other direction too: the pin must name every member the
    # set actually carries, or a new member could be added unpinned and then
    # deleted by a later edit without a red.
    assert set(LOAD_SENSITIVE) == set(MEASURED_LOAD_SENSITIVE), (
        "LOAD_SENSITIVE and the measured pin disagree: set=%s pin=%s -- a "
        "member was added or removed without recording why (#393)"
        % (sorted(LOAD_SENSITIVE), sorted(MEASURED_LOAD_SENSITIVE)))

def test_deleting_a_pinned_member_reddens_the_roster_guard():
    """MUTATION CONTROL: the pin must BITE, not merely exist (#393).

    #381's lesson, applied to the roster: a guard that only ever sees the good
    value stays green when the token is deleted, which is a comment wearing a
    test's clothes. So this control performs the mutation the issue names --
    ``oc-poll`` removed from the declared set -- and asserts the SAME rule the
    live test applies now reddens. If ``oc-poll`` is ever dropped from
    ``MEASURED_LOAD_SENSITIVE`` (the pin), this control reddens too, because the
    mutation would then be indistinguishable from the declared truth.
    """
    mutated = frozenset(LOAD_SENSITIVE - {"oc-poll"})
    assert mutated != LOAD_SENSITIVE, (
        "the mutation is a no-op: oc-poll was already absent from "
        "LOAD_SENSITIVE, so the retry could never fire for it (#393)")
    failures = _roster_failures(mutated)
    assert failures, (
        "removing oc-poll from LOAD_SENSITIVE did NOT redden the roster guard "
        "-- the pin is decorative (#393)")
    assert any("oc-poll" in f for f in failures), (
        "the roster guard reddened for some other reason and did not name the "
        "deleted member: %r" % (failures,))

def test_oc_poll_gets_the_retry_it_was_filed_for(retry_sink):
    """#393's direct assertion: ``oc-poll`` is a retried leg, not just a name.

    Membership in ``LOAD_SENSITIVE`` is what makes ``_run_with_load_retry``
    attempt a second time; a leg that failed once on a loaded box and passed on
    the second attempt must be returned GREEN and recorded in the receipt's
    ``retried`` list, so the battery reports the regime it ran in instead of a
    bare pass or a bare red.
    """
    fake = _fake_selftest(_res(rc=1), _res())
    result = _run_with_load_retry(fake, "oc-poll", 180, None,
                                  run=_sink_run(retry_sink))
    assert fake.calls == ["oc-poll", "oc-poll"], (
        "oc-poll was not retried exactly once: %r -- it is not in "
        "LOAD_SENSITIVE, so #267's retry never fires for the one tool whose "
        "selftest waits on wall-clock wakes (#393)" % (fake.calls,))
    assert result.rc == 0, "the retry's pass was not returned to the caller"
    assert _recorded(retry_sink) == ["oc-poll"], (
        "a retried oc-poll pass was NOT recorded in the receipt (#267/#393): %r"
        % (_recorded(retry_sink),))

def test_a_clean_first_attempt_is_never_recorded_as_a_retry(retry_sink):
    """``retried`` must mean exactly one thing: the leg took TWO attempts."""
    fake = _fake_selftest(_res())
    result = _run_with_load_retry(fake, "oc-attrib", 10, None,
                                 run=_sink_run(retry_sink))
    assert result.rc == 0
    assert fake.calls == ["oc-attrib"], (
        "a passing leg was run %d times -- the retry must cost a clean run "
        "nothing" % len(fake.calls))
    assert _recorded(retry_sink) == [], (
        "a first-attempt pass was recorded as retried: %r" % (_recorded(retry_sink),))

def test_a_pass_on_retry_is_recorded(retry_sink):
    """The #267 case: fail once on box load, pass on the second attempt.

    The run stays GREEN (a retried pass is a pass -- a red here would let a busy
    box block a release) and the receipt's ``retried`` list is what makes the
    second attempt visible instead of hidden.
    """
    fake = _fake_selftest(_res(rc=1), _res())
    result = _run_with_load_retry(fake, "oc-attrib", 10, None,
                                 run=_sink_run(retry_sink))
    assert result.rc == 0, "the retry's pass was not returned to the caller"
    assert fake.calls == ["oc-attrib", "oc-attrib"], (
        "the leg was not retried exactly once: %r" % (fake.calls,))
    assert _recorded(retry_sink) == ["oc-attrib"], (
        "a retried pass was NOT recorded in the receipt (#267): %r"
        % (_recorded(retry_sink),))

def test_a_double_failure_is_never_recorded_and_never_laundered(retry_sink):
    """The property that separates a retry from a mask.

    A leg that fails TWICE returns the FAILING result to the caller, so the
    test's own assertions still red the run -- and nothing is recorded, so the
    receipt cannot describe it as a recovered flake.
    """
    fake = _fake_selftest(_res(rc=1), _res(rc=1))
    result = _run_with_load_retry(fake, "oc-attrib", 10, None,
                                 run=_sink_run(retry_sink))
    assert result.rc == 1, (
        "a double failure was returned as rc=%s -- the retry laundered a "
        "genuine regression into a pass" % (result.rc,))
    assert len(fake.calls) == 2, (
        "a double failure was retried %d times; exactly one retry is the "
        "declared contract" % (len(fake.calls) - 1,))
    assert _recorded(retry_sink) == [], (
        "a leg that failed TWICE was recorded as retried (#267): %r"
        % (_recorded(retry_sink),))

def test_a_timed_out_leg_is_retried_and_recorded_when_it_then_passes(retry_sink):
    """A fired bound is not a tool verdict (#753), so it is retryable too."""
    fake = _fake_selftest(_res(rc=124, timed_out=True), _res())
    result = _run_with_load_retry(fake, "oc-features", 10, None,
                                 run=_sink_run(retry_sink))
    assert result.rc == 0 and not result.timed_out
    assert _recorded(retry_sink) == ["oc-features"]

def test_a_leg_outside_the_set_is_not_retried(retry_sink):
    """Every other leg runs ONCE -- a real failure costs one attempt to learn."""
    fake = _fake_selftest(_res(rc=1), _res())
    result = _run_with_load_retry(fake, "oc-seal", 10, None,
                                 run=_sink_run(retry_sink))
    assert result.rc == 1
    assert fake.calls == ["oc-seal"], (
        "an undeclared leg was retried: %r" % (fake.calls,))
    assert _recorded(retry_sink) == []

# --- the semaphore ITSELF: the bound must be an observation, not arithmetic ---
#
# The clamp below proves the WIDTH is computed safely. That is necessary and not
# sufficient: a width of 4 that admits 6 concurrent holders is still a fork
# storm. So the semaphore's own admission rule gets a leg, and it is a
# non-blocking probe rather than a comment -- take the full width, then require
# every file to REFUSE a further non-blocking take.

def test_the_semaphore_admits_exactly_its_width_and_no_more():
    """``width`` slots mean exactly ``width`` concurrent holders.

    The old design had no such leg: its bound was "the group the LPT table dealt
    you", which was a SCHEDULING property and could only be observed by timing a
    whole battery. A counting semaphore's bound is observable directly, so it is
    observed directly -- with a private digest, so the probe cannot collide with
    a real run's files.

    The negative control is built in: after taking the full width, every file
    must refuse a non-blocking take (``BlockingIOError``). If one of them
    accepted, the width would be a lie and the tree bound would be width+1.
    """
    paths = _semaphore_paths("probe-width-%d" % os.getpid(), 3)
    assert len(paths) == 3, (
        "the semaphore must expose exactly the width it was asked for; got %d "
        "file(s) for width 3" % (len(paths),))
    assert len(set(paths)) == 3, "the semaphore reused a lock file: %r" % (paths,)

    held = []
    try:
        for _ in range(3):
            held.append(_take_a_slot(paths, 0))
        # Full: no fourth holder may be admitted without waiting.
        for path in paths:
            fh = path.open("a+")
            try:
                with pytest.raises(BlockingIOError):
                    fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            finally:
                fh.close()
    finally:
        for fh in held:
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            fh.close()
        for path in paths:
            path.unlink(missing_ok=True)

    # And once released, the width is available again -- a semaphore that leaked
    # a slot would serialise the module to a stop over a long battery.
    paths = _semaphore_paths("probe-width-%d" % os.getpid(), 3)
    held = []
    try:
        for _ in range(3):
            held.append(_take_a_slot(paths, 0))
    finally:
        for fh in held:
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            fh.close()
        for path in paths:
            path.unlink(missing_ok=True)

# --- the slot clamp: the SEMAPHORE must be safe under BOTH launch paths ------
#
# The cap that bounds these trees is not a constant of the box; it depends on
# how the battery was started (see the block above PIDS_PER_SLOT). A slot count
# validated only against the daemon's 128*n scope would be UNSAFE under a
# task-runner scope, which fails open at pids.max=64 -- and that is not a
# hypothetical: a peer battery on this box reddened
# test_a_refused_stamp_is_never_silent with BlockingIOError [Errno 11] from
# INSIDE subprocess.Popen, i.e. the fork itself refused, at ten concurrent
# stamps under a 64 cap.
#
# These legs pin the ARITHMETIC, not the box: they call the same pure function
# the module uses, with a cap injected, so they hold on any host and would go
# red if someone "simplified" the clamp back to a bare env read.

def _clamp(asked, cap):
    """The module's own clamp, with the live cap injected instead of read."""
    try:
        a = max(1, int(asked))
    except (TypeError, ValueError):
        a = 1
    try:
        c = int(cap)
    except (TypeError, ValueError):
        return a                       # "max"/unreadable -> unbounded
    return max(1, min(a, c // PIDS_PER_SLOT))

def test_the_fail_open_cap_admits_exactly_one_slot():
    """A task-runner scope carries pids.max=64: the clamp must collapse to 1.

    This is the leg that makes the semaphore SAFE rather than merely faster.
    Under 64 pids, even the historical mutex is the only safe width, so a
    caller asking for 4 must not get 4.
    """
    for asked in (1, 2, 3, 4, 8, 64):
        assert _clamp(asked, 64) == 1, (
            "pids.max=64 (the fail-open task-scope cap) admitted %d slots for "
            "OC_WRAPPER_SLOTS=%d: two selftest trees under 64 pids is the "
            "EAGAIN the clamp exists to prevent" % (_clamp(asked, 64), asked))

def test_the_daemon_caps_admit_their_own_width_and_no_more():
    """The re-exec'd scope's TasksMax is 128*n; slots track it, capped by ask."""
    assert _clamp(4, 256) == 2, "a 256-pid scope must not admit 4 slots"
    assert _clamp(2, 256) == 2
    assert _clamp(4, 512) == 4, "a 512-pid scope (daemon at -n 4) admits 4"
    assert _clamp(8, 512) == 4, "and no more than the cap allows"
    assert _clamp(1, 512) == 1, "slots=1 stays byte-identical to the mutex"

def test_an_unbounded_cgroup_trusts_the_caller():
    """pids.max=max: no cap to respect, so the requested width stands."""
    for asked in (1, 2, 4):
        assert _clamp(asked, "max") == asked

def test_the_default_slot_count_is_four_clamped_by_the_live_cap(monkeypatch):
    """With no env override the module asks for 4, and the LIVE cap decides.

    The default moved from 1 to 4 in #288: the mutex was justified by a
    box-wide ``pids.max = 64`` that no longer exists (``pytest-cgroup`` re-execs
    into a scope with ``TasksMax = 128 x n``, so ``-n 4`` runs under 512). Four
    trees measured a peak of 69 pids -- 13% of that cap -- and split the 42
    wrapper legs from 162.5 s to 65.7 s.

    THE ASSERTION IS THE CLAMP, NOT THE NUMBER 4. A bare ``== 4`` would be false
    on the fail-open task-scope path (``pids.max = 64`` -> 1 slot), which is a
    real launch path on this box, so the leg states the contract instead: the
    module's default is the clamp of 4 against whatever cap is live. That is
    true on a 64-cap host (1), a 256-cap host (2), a 512-cap host (4) and an
    unbounded one (4), so it holds wherever the suite runs.

    HERMETIC: the env override is DELETED and the module's own resolver asked, so
    the leg does not redden the moment the feature is used (the defect an earlier
    cut had, when it read the ambient env and could only pass while the thing it
    controlled was switched off).
    """
    monkeypatch.delenv("OC_WRAPPER_SLOTS", raising=False)
    cap = _live_pids_cap()
    expected = _clamp(4, "max" if cap is None else cap)
    assert _wrapper_slots() == expected, (
        "with OC_WRAPPER_SLOTS unset the module must ask for 4 and let the live "
        "pids cap clamp it: cap=%r -> expected %d slots, got %d"
        % (cap, expected, _wrapper_slots()))
    # And the clamp can never widen a run past its budget, whatever the ask.
    if cap is not None:
        assert _wrapper_slots() <= cap // PIDS_PER_SLOT, (
            "the default resolved wider than the live pids budget: %d slots "
            "under pids.max=%d" % (_wrapper_slots(), cap))

def test_one_slot_is_still_available_and_byte_identical(monkeypatch):
    """``OC_WRAPPER_SLOTS=1`` is the historical mutex, and stays exact.

    This is the CONTROL the #288 change is judged against, kept as a live
    assertion rather than a note: a caller pinning 1 must get 1 on any cap, and
    with one slot every leg takes the same lock file -- the historical mutex,
    byte for byte. If the default of 4 ever made 1 unreachable, the measurement
    that justified 4 could not be reproduced.
    """
    monkeypatch.setenv("OC_WRAPPER_SLOTS", "1")
    assert _wrapper_slots() == 1, (
        "OC_WRAPPER_SLOTS=1 must resolve to exactly 1 slot on any cap; got %d"
        % _wrapper_slots())

# ---------------------------------------------------------------------------
# #381: THE SIZING LAW, ENFORCED AGAINST THE TABLE'S OWN COMMENTS
# ---------------------------------------------------------------------------
# The header states the law ("each bound is sized on the LOADED figure, with
# >= 2x headroom"), and until #381 nothing checked it. `oc-db-verify` and
# `oc-db-vacuum` sat at 180 s against loaded walls of 171.27 s and >180 s --
# 1.05x and 1.00x -- so they red a loaded box by construction while the comment
# beside them recorded a QUIET 13.0 s / 12.0 s and a stale note claimed "~4x".
# A table whose comments drift from its bounds is the class; no arm reached it.
#
# So the guard is a REAL PARSE of this file's source, not a prose grep: it pulls
# each row's tool name and bound out of the table, pulls the `loaded=<seconds>`
# token out of that same row's comment, and asserts the ratio. A row that
# records a loaded figure the bound does not cover is a red here.
#
# The parse cannot pass vacuously, which is what makes it worth having:
#   * the parsed bounds are cross-checked against the LIVE ``TIMEOUTS`` dict, so
#     a regex that stopped matching the table (a reformat, a rename) reds instead
#     of silently finding nothing;
#   * every row in the table must be parsed, so a row cannot escape by being
#     written in a shape the regex misses;
#   * the two rows #381 resized are pinned as required declarations, so the
#     loaded= coverage cannot be deleted without a red.

_ROW_RE = re.compile(r'^\s*\("(?P<tool>[A-Za-z0-9_-]+)",\s*(?P<bound>\d+)\)\s*,'
                     r'\s*#(?P<comment>.*)$', re.MULTILINE)
# A loaded figure is declared as `loaded=<seconds>`, optionally suffixed with
# `s`. Deliberately narrow: `loaded=` is a contract, so it is not matched by
# accident inside prose.
_LOADED_RE = re.compile(r'loaded=(?P<secs>\d+(?:\.\d+)?)\s*s?')

# The rows #381 exists for. Pinned so the guard's coverage cannot evaporate.
_REQUIRED_LOADED_DECLARATIONS = ("oc-db-verify", "oc-db-vacuum", "oc-poll")

MIN_LOADED_HEADROOM = 2.0


def _parsed_tool_rows():
    """``{tool: (bound, comment)}`` parsed out of this module's own source.

    ``__file__`` is the source of truth on purpose: the question is what the
    table SAYS, and reading the module's ``TOOLS`` object would answer a
    different one (and would let a comment drift freely from its bound).
    """
    source = pathlib.Path(__file__).read_text(encoding="utf-8")
    rows = {}
    for m in _ROW_RE.finditer(source):
        rows[m.group("tool")] = (int(m.group("bound")), m.group("comment"))
    return rows


def test_every_table_row_is_parsed_so_no_row_escapes_the_sizing_guard():
    """The parse must see the WHOLE table, or the guard is decorative.

    Two independent ways for this to be false, both caught: a row written in a
    shape ``_ROW_RE`` does not match (count mismatch), and a row whose parsed
    bound disagrees with what the module actually enforces (drift between the
    table text and ``TIMEOUTS``).
    """
    parsed = _parsed_tool_rows()
    assert len(parsed) == len(TOOLS), (
        "the sizing guard parsed %d rows but TOOLS has %d -- a row is written in "
        "a shape the guard cannot read, so it escapes the #381 law entirely:\n"
        "  parsed only: %s\n  missed: %s"
        % (len(parsed), len(TOOLS),
           sorted(set(parsed) - {t for t, _ in TOOLS}),
           sorted({t for t, _ in TOOLS} - set(parsed))))
    for tool, bound in TOOLS:
        assert parsed[tool][0] == bound, (
            "%s: the table row says %d s but TIMEOUTS enforces %d s -- the "
            "comment and the bound have already drifted apart (#381)"
            % (tool, parsed[tool][0], bound))


def _loaded_headroom_failures(rows, slow_tools):
    """The #381/#437 sizing failures for a ``{tool: (bound, comment)}`` table.

    Split out of the test so a MUTATION CONTROL can drive the same rule with a
    table whose SLOW row lost its token -- the property the guard exists for is
    "a SLOW row without a measured loaded figure reddens", and a guard that
    only ever sees the good table cannot show that it bites.

    TWO rules, one pass:
      * every SLOW row MUST declare a ``loaded=`` figure (#437 -- the hole: the
        loop below used to ``continue`` on a row with no token, so the ten
        SLOW rows, the ones the gate most needs to size honestly, were the
        only ones the law could not see);
      * any row that declares one must clear ``2x`` headroom on it (#381).
    """
    failures = []
    for tool, (bound, comment) in sorted(rows.items()):
        m = _LOADED_RE.search(comment)
        if not m:
            if tool in slow_tools:
                failures.append(
                    "%s is a SLOW-tier leg but its row declares NO `loaded=` "
                    "figure, so the #381 sizing law cannot be checked against "
                    "it (#437)" % tool)
            continue
        loaded = float(m.group("secs"))
        if loaded <= 0:
            failures.append(
                "%s declares a non-positive loaded figure: %r" % (tool, comment))
            continue
        ratio = bound / loaded
        if ratio < MIN_LOADED_HEADROOM:
            failures.append(
                "%s: bound %d s / loaded %.2f s = %.2fx, under the %.1fx the "
                "module's own header requires (#381)"
                % (tool, bound, loaded, ratio, MIN_LOADED_HEADROOM))
    return failures


def test_deleting_a_slow_rows_loaded_token_reddens_the_guard():
    """MUTATION CONTROL for the #437 hole in the #381 guard.

    Drive the SAME rule the live test applies with one synthetic table: a SLOW
    row whose comment carries no ``loaded=`` token. Before this fix the guard
    ``continue``d past it and reported zero failures -- the hole #437 names.
    """
    rows = {"oc-fake-slow": (600, " 123 s  no measured figure here")}
    failures = _loaded_headroom_failures(rows, {"oc-fake-slow"})
    assert failures, (
        "a SLOW row with no loaded= token passed the headroom guard -- the "
        "#437 hole is open again")
    assert any("oc-fake-slow" in f for f in failures), (
        "the guard reddened without naming the offending SLOW row: %r" % (failures,))
    # Control in the other direction: the same comment with a token that clears
    # 2x is clean, and one that does not is caught by #381's ratio rule.
    assert _loaded_headroom_failures(
        {"oc-fake-slow": (600, " loaded=120.0 s")}, {"oc-fake-slow"}) == []
    assert _loaded_headroom_failures(
        {"oc-fake-slow": (600, " loaded=500.0 s")}, {"oc-fake-slow"})


def test_every_declared_loaded_figure_has_at_least_2x_headroom():
    """THE LAW: ``bound / loaded_comment >= 2.0``, checked per declaring row.

    This is the assertion #381 was filed for. A row that records a loaded figure
    and then bounds under 2x it is red on a loaded box by construction -- the
    failure mode that trained two lanes to hunt a bug that did not exist.

    #437 CLOSED THE HOLE IN IT: the old loop did ``if not m: continue``, so a
    row that declared NO figure was simply unchecked -- which meant the SLOW
    tier, whose bounds are the largest and were justified by nothing measurable,
    was exactly what the law could not see (``oc-ship``'s 900 s had no measured
    wall behind it at all). Every SLOW row must now DECLARE a figure, and the
    rule lives in ``_loaded_headroom_failures`` so the mutation control below
    drives the same code rather than a copy of it.
    """
    parsed = _parsed_tool_rows()
    slow_legs = {t for t, _ in TOOLS if t in SLOW}
    failures = _loaded_headroom_failures(parsed, slow_legs)
    assert not failures, (
        "the #381/#437 sizing law is violated:\n  " + "\n  ".join(failures))

    checked = [t for t, (_b, c) in sorted(parsed.items()) if _LOADED_RE.search(c)]
    # Non-vacuity: the rows #381 resized must be among the checked set, so
    # deleting their `loaded=` token turns this into a red rather than a no-op.
    missing = [t for t in _REQUIRED_LOADED_DECLARATIONS if t not in checked]
    assert not missing, (
        "these rows no longer declare a machine-readable loaded figure, so the "
        "#381 law can no longer be checked against them: %s (checked: %s)"
        % (missing, checked))
    missing_slow = sorted(slow_legs - set(checked))
    assert not missing_slow, (
        "these SLOW-tier rows declare no loaded= figure (#437): %s"
        % (missing_slow,))


# ---------------------------------------------------------------------------
# #437: THE PATH-SCOPED SLOW TIER, DRIVEN WITH SYNTHETIC INPUTS
# ---------------------------------------------------------------------------
# Every rule of the wiring is driven here with SYNTHETIC inputs. A leg that
# could only be exercised on a checkout
# whose `git diff` happened to name the right tool would be untested on the
# night it mattered. So `_woken_slow_tools`, `_gate_base` and `_leg_marks` are
# pure (or take the repo root as a parameter) and are driven here directly.

# A two-tool stand-in for SLOW_CLOSURES: oc-a owns its own file, oc-b sources
# a shared lib that oc-a also sources, and oc-c shares nothing with either.
_CLOSURES = {
    "oc-a": frozenset({"tools/x/oc-a", "tools/lib/oc-shared.sh"}),
    "oc-b": frozenset({"tools/x/oc-b", "tools/lib/oc-shared.sh"}),
    "oc-c": frozenset({"tools/x/oc-c"}),
}


def test_a_touched_slow_tool_is_woken_and_its_untouched_neighbours_are_not():
    woken = _woken_slow_tools(frozenset({"tools/x/oc-a"}), _CLOSURES)
    assert woken == {"oc-a"}, (
        "touching oc-a's own file woke %r -- it must wake oc-a and nothing "
        "else (#437)" % (sorted(woken),))


def test_a_shared_lib_change_wakes_every_tool_that_sources_it():
    """The case #437 exists for: a shared lib has the widest blast radius."""
    woken = _woken_slow_tools(frozenset({"tools/lib/oc-shared.sh"}), _CLOSURES)
    assert woken == {"oc-a", "oc-b"}, (
        "a shared-lib edit woke %r -- it must wake EVERY leg that sources it "
        "and only those (#437)" % (sorted(woken),))


def test_an_unrelated_change_wakes_nothing():
    woken = _woken_slow_tools(frozenset({"docs/README.md"}), _CLOSURES)
    assert woken == frozenset(), (
        "an unrelated doc change woke %r slow legs -- the tier must stay "
        "deselected (#437)" % (sorted(woken),))


def test_an_empty_or_unavailable_range_wakes_nothing():
    """THE FALLBACK: pre-#437 behaviour, exactly, on a clean tree."""
    assert _woken_slow_tools(frozenset(), _CLOSURES) == frozenset(), (
        "an EMPTY range woke slow legs -- a clean tree must behave exactly as "
        "it did before #437 (#437)")
    assert _woken_slow_tools(None, _CLOSURES) == frozenset(), (
        "an UNAVAILABLE range (no OC_GATE_BASE, no origin/main merge-base) woke "
        "slow legs -- it must fall back to deselecting the whole tier (#437)")


def test_the_all_slow_hatch_wakes_the_whole_tier_regardless_of_the_range():
    woken = _woken_slow_tools(frozenset(), _CLOSURES, all_slow=True)
    assert woken == frozenset(_CLOSURES), (
        "OC_GATE_ALL_SLOW=1 woke %r -- it must wake every SLOW leg (#437)"
        % (sorted(woken),))


def test_the_leg_mark_is_conditional_on_the_woken_set():
    """``_leg_marks`` is the single place the SLOW mark is decided."""
    assert _leg_marks("oc-ship", frozenset()) == (pytest.mark.slow,), (
        "an untouched SLOW leg lost its mark -- it must stay deselected")
    assert _leg_marks("oc-ship", frozenset({"oc-ship"})) == (), (
        "a WOKEN SLOW leg kept its mark -- it would stay deselected")
    assert _leg_marks("oc-seal", frozenset()) == (), (
        "a fast leg was given the slow mark")


def test_the_slow_closures_name_real_files_and_cover_every_slow_leg():
    """The live closure table must be non-vacuous, and every entry a real path.

    A closure that resolved to an empty set (a renamed tool, a broken
    ``tool_path`` lookup) would mean "this leg never wakes" -- the original
    #437 bug, restored silently. So: every SLOW leg has a closure, every path
    in it exists, and each leg's own file is in its own closure.
    """
    assert _SLOW_CLOSURES, "no SLOW closures were built"
    for tool, closure in _SLOW_CLOSURES.items():
        assert closure, (
            "%s has an EMPTY closure -- a change to its own file could never "
            "wake it, i.e. #437 is unfixed for that leg" % tool)
        own = cf.tool_path(tool).resolve().relative_to(cf.REPO_ROOT).as_posix()
        assert own in closure, (
            "%s's own file %s is not in its closure %r" % (tool, own, sorted(closure)))
        missing = [rel for rel in closure
                   if not (cf.REPO_ROOT / rel).exists()]
        assert not missing, (
            "%s's closure names paths that do not exist: %r" % (tool, missing))
    # And the map covers every SLOW leg that has a TOOLS row.
    legs = {t for t, _ in TOOLS if t in SLOW}
    assert set(_SLOW_CLOSURES) == legs, (
        "the closure table covers %r but the SLOW legs are %r"
        % (sorted(_SLOW_CLOSURES), sorted(legs)))


def test_a_shared_lib_really_wakes_the_ship_legs():
    """The #437 case, on the LIVE closures: oc-deploy-lib.sh -> the ship trio."""
    woken = _woken_slow_tools(
        frozenset({"tools/lib/oc-deploy-lib.sh"}), _SLOW_CLOSURES)
    assert {"oc-ship", "oc-swap", "oc-fanout"} <= set(woken), (
        "editing tools/lib/oc-deploy-lib.sh woke only %r -- the three tools "
        "that source it must all be woken (#437)" % (sorted(woken),))
    only_ship = _woken_slow_tools(
        frozenset({"tools/ship/oc-ship"}), _SLOW_CLOSURES)
    assert "oc-ship" in only_ship, (
        "editing tools/ship/oc-ship itself did NOT wake its own leg (#437)")


def test_the_battery_receipt_path_never_wakes_a_slow_leg():
    """``battery-last.json`` is rewritten by every run: it must not wake.

    If it did, the first gate run would wake every tool that names it and the
    tier would be re-admitted on every subsequent run -- the #437 defect with a
    new cause.
    """
    assert "tools/tests/battery-last.json" not in (_GATE_TOUCHED or frozenset()), (
        "the battery receipt is in the touched set -- every run would wake a "
        "slow leg (#437)")


def test_the_gate_base_prefers_the_env_and_falls_back_safely(tmp_path, monkeypatch):
    """``OC_GATE_BASE`` wins; a bogus one yields NO range, not a crash."""
    monkeypatch.setenv("OC_GATE_BASE", "origin/main")
    base, why = _gate_base(tmp_path)
    assert (base, why) == ("origin/main", "OC_GATE_BASE"), (
        "OC_GATE_BASE was not honoured: %r" % ((base, why),))
    # A directory that is not a git repo: no merge-base, and OC_GATE_BASE unset.
    monkeypatch.delenv("OC_GATE_BASE", raising=False)
    base, why = _gate_base(tmp_path)
    assert base is None, (
        "a non-repo tree resolved a gate base %r -- it cannot" % (base,))
    # And a bogus OC_GATE_BASE makes the diff unresolvable, which the caller
    # reads as "wake nothing" rather than as a crash.
    monkeypatch.setenv("OC_GATE_BASE", "no-such-ref-xyz")
    assert _touched_paths(tmp_path) is None, (
        "an unresolvable OC_GATE_BASE produced a touched set instead of None")


def test_touched_paths_drives_real_git_and_reports_an_actual_touch(
        git_repo, monkeypatch):
    """THE PLUMBING UNDER THE RULE, DRIVEN WITH REAL GIT (#437).

    Every other #437 leg feeds ``_woken_slow_tools``/``_leg_marks`` a HAND-MADE
    frozenset, so all of them stay green while the plumbing beneath them is
    dead. That is not hypothetical: this change first shipped without
    ``import subprocess``, so every ``_git`` call raised ``NameError``, the then
    bare ``except Exception`` swallowed it, ``_touched_paths`` returned
    ``None``, ``SLOW_AWOKEN`` came out empty and EVERY slow leg kept its mark --
    the tier was a silent no-op with ten green tests sitting on top of it. A
    guard is only worth what its plumbing is worth, so ONE leg goes through
    ``_git``/``_touched_paths`` for real and asserts a real path comes back.

    Two directions, because "unavailable" and "nothing touched" are both legal
    and must stay distinguishable:
      * a resolvable range yields a SET (possibly empty), never ``None``;
      * a file actually touched in that range appears in it.
    """
    # `git_repo`'s `files=` writes at the repo root only, so the nested
    # `tools/ship/` tree is created here and committed as the base.
    repo = git_repo(name="437-touched", files={"base.txt": "base\n"})
    (repo.path / "tools" / "ship").mkdir(parents=True, exist_ok=True)
    (repo.path / "tools" / "ship" / "oc-ship").write_text("# the slow tool\n")
    repo.git("add", "-A")
    repo.git("commit", "-q", "-m", "base tools")
    base = repo.git("rev-parse", "HEAD").stdout.strip()
    monkeypatch.setenv("OC_GATE_BASE", base)

    assert (_git(repo, "rev-parse", "--is-inside-work-tree") or "").strip() == "true", (
        "_git did not actually run git -- a helper that returns None on a "
        "programming error is exactly how the #437 tier went silent")

    clean = _touched_paths(repo)
    assert clean is not None, (
        "_touched_paths returned None for a range it can resolve: a NameError "
        "or AttributeError inside _git would read as 'range unavailable' and "
        "silently deselect the whole tier")
    assert clean == frozenset(), (
        "a freshly-committed tree reported touched paths %r -- a clean range "
        "must wake nothing (#437)" % (sorted(clean),))

    # Now touch something FOR REAL: one untracked file and one edited file.
    (repo.path / "tools" / "ship" / "oc-new").write_text("x\n")
    (repo.path / "tools" / "ship" / "oc-ship").write_text("# edited\n")

    touched = _touched_paths(repo)
    assert "tools/ship/oc-ship" in touched, (
        "a modified SLOW tool did not come back from _touched_paths: %r"
        % (sorted(touched),))
    assert "tools/ship/oc-new" in touched, (
        "an UNTRACKED file under tools/ did not come back from "
        "_touched_paths: %r" % (sorted(touched),))
    # And the rule on top of it bites on that real set.
    assert "oc-ship" in _woken_slow_tools(touched, _SLOW_CLOSURES), (
        "the real touched set did not wake oc-ship through the LIVE closures")
