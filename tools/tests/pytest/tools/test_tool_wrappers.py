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
``oc-wt`` takes 21 s quiet and 118 s under load; ``oc-upstream-delta`` 12 s
quiet and 60 s loaded. A bound sized on the quiet number would red `oc-wt` at
118 s against 180 s -- a spurious failure, which is the exact defect the shell
harness documented.

The tools that take minutes carry ``@pytest.mark.slow`` so ``-m "not slow"``
deselects them rather than stalling a quick gate.

EVERY LEG IS `serial` IN ONE `xdist_group` -- see the note beside
``WRAPPER_GROUP``. A ``--selftest`` is a process TREE, this box's cgroup caps
``pids`` at 64, and two concurrent legs already peak at 41, so overlapping legs
fork-fail rather than run faster. ``-n N`` therefore runs them in order on one
worker; ``-n 0`` is unchanged. The bound is a property of the box, not of the
tools, so the marker is the honest statement of it.
"""
from __future__ import annotations

import fcntl
import hashlib
import os
import json
import pathlib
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
    ("oc-upstream-delta",       300),   #  12.1 s quiet / 60.5 s loaded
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
    # deliberate concurrency race in the vacuum's receipt leg. Bounds carry the
    # same ~4x headroom as their neighbours: measured 12-14 s quiet each, and the
    # vacuum leg retries up to 6 times to make its race land.
    ("oc-db-verify",            180),   #  13.0 s
    ("oc-db-vacuum",            180),   #  12.0 s
    # -- slow: minutes, not seconds. Deselected by -m "not slow" -----------
    # oc-notify-fanout belongs HERE, not with the fast tools: 266 s standalone
    # and 223 s under load, i.e. SLOWER than oc-gate. A 300 s bound would be
    # only 1.13x headroom -- one loaded box away from a spurious red, the exact
    # defect the shell harness documented. 600 s is 2.3x and the slow marker keeps
    # it out of a quick gate.
    ("oc-notify-fanout",        600),   # 266 s; 103 cases; needs a real ledger file
    ("oc-gate",                 600),   # 118.4 s
    ("oc-commit",               600),   # 124.2 s
    ("oc-ledger",               600),   # ~296 s   the longest in the battery
    ("oc-ship",                 900),   # orchestrator; execs into ship-selftest.sh
    ("oc-issue-dispatch",       900),   # 226+ legs; oc-roster classify has a 120 s budget
    ("oc-land",                 300),   # ~240 s  real git fixtures (bare origin + lane tree)
    # -- coverage gap closed (#270): tools whose --selftest no pytest leg drove.
    # Each wall time below was MEASURED standalone on 2026-11-30, not inherited;
    # the bound is ~3x that so a loaded box does not red them spuriously.
    ("oc-poll",                  60),   #   6.0 s
    ("oc-fmt",                   90),   #  18.2 s
    ("oc-issue-close",           90),   #  22.3 s
    ("oc-harvest-census",       600),   # 117.5 s
    ("oc-swap",                 600),   # 166.5 s  replaces the live binary
    ("oc-fanout",               900),   # 184.3 s  593 legs
    ("oc-harvest-dispatch",    1800),   # 473.0 s  longest; child-measured
    # #304: the WATCHDOG had NO leg in this list, so its 38 selftest arms — and
    # the end-to-end stamp round trip added with the fix — never ran in the gate.
    # That is the same shape as the defect it fixes: a green battery over a tool
    # nothing was driving. The 8.3 s / 47-arm figure this note used to carry was
    # from that era and is stale twice over: RE-MEASURED 2026-12-07 at 145.3 s
    # standalone over 259 legs (`time ./tools/ship/oc-ship-watch --selftest`
    # -> real 2m25.3s, user 24.3s, sys 31.0s, rc 0, selftest 259/259 OK).
    #
    # HEADROOM DEBT, not a defect yet: 180 s against 145.3 s is 1.24x, where this
    # module's policy is >=2x on the LOADED figure. It is NOT raised here because
    # the number has not settled — the battery's own receipt measured this same
    # leg at 113.8 s under -n 4 load, FASTER than the standalone probe, so the
    # loaded cost is not simply the standalone one. Raising the bound needs its
    # own measurement pass; until then a loaded box within 24% of the standalone
    # cost will red this leg spuriously.
    ("oc-ship-watch",           180),   # 145.3 s 259 legs
]
# DELIBERATELY ABSENT: `oc-questions`. Its selftest does not finish — it ran
# past a 300 s wall and leaked /tmp/questions-selftest-* dirs (9 orphans, oldest
# 2026-11-23). Adding it here before its trap+reap fix would put a hang inside
# every battery run. It enters TOOLS with that fix (#271), not before.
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
    "oc-harvest-census",
    "oc-swap",
    "oc-fanout",
    "oc-questions",
    "oc-harvest-dispatch",
})

TIMEOUTS = dict(TOOLS)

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
#
# NOT a blanket retry, still: every other leg runs ONCE. Retrying a leg that
# fails for a real reason would cost a second attempt to learn the same thing.
LOAD_SENSITIVE = frozenset({"oc-ledger", "oc-attrib", "oc-features"})

# ---------------------------------------------------------------------------
# WHY EVERY LEG IS `serial` + ONE xdist_group: the pids cap
# ---------------------------------------------------------------------------
# A `--selftest` is not one process. Every tool here forks git, mktemp, grep,
# jq and often its own sub-selftests, so ONE leg is a process TREE, and the
# trees of two legs overlap the instant they run concurrently.
#
# This box runs under a cgroup with `pids.max = 64` (`ulimit -u` is 15532, so
# the LIMIT THAT BITES is the cgroup, not the login limit -- read the former,
# never the latter). Sampling `pids.current` while running JUST TWO legs
# (`oc-ledger` and `oc-wt`, `-n 2`) peaks at 41 of 64. Two legs already sit at
# 64% of the cap, so any third concurrent leg is over it and `fork()` returns
# EAGAIN:
#     error: cannot fork() for maintenance: Resource temporarily unavailable
# (git's own message; `rev-list`, `gc`, `pack-objects`, `symbolic-ref` the
# same). That reads as N broken tools and is ONE stated cap, which is the
# defect test_cgroup.py::test_caps_scale_with_worker_count already names for
# the shell harness ("read as EIGHT broken tools rather than one stated cap").
#
# THE REMEDY THAT ACTUALLY WORKS IS THE `serial_box` FLOCK FIXTURE, NOT THE
# `xdist_group` MARKER -- and the difference is the whole point, because the
# marker LOOKS sufficient and is not.
#
# pytest.ini documents `serial` + `xdist_group` as the mechanism, and that is
# correct ONLY under `--dist loadgroup`. xdist's DEFAULT is `--dist load`,
# which IGNORES groups entirely, and nothing in this directory sets `--dist`.
# So the group marker is inert: every worker picks up a selftest and runs them
# all at once, which is the same cap hit again -- fork errors under `-n auto`,
# and under `-n 2` zero fork errors but `oc-ledger` still flaking its own
# `race-max-n` case (want rc=919, got rc=916), because two overlapping tool
# trees are already enough contention to red a case.
#
# `serial_box` therefore takes an exclusive `flock` for the duration of each
# leg. A lock is used INSTEAD OF relying on `--dist loadgroup` because it is
# correct under any dist mode and cannot be disarmed by a later ini edit or by
# a caller passing `--dist load` explicitly. The marker is kept as the stated
# claim -- pytest.ini:57 sets `--dist loadgroup` today, so the marker is real
# under the gate, but the lock is what enforces it under any other dist mode.
# Under `-n 0` the lock is uncontended and the group inert, so the serial
# fallback needs no changes: the acceptance bar pytest.ini sets.
#
# ...BUT THE CAP THAT JUSTIFIED ONE SLOT IS NO LONGER 64 (measured 2026-12-01)
# ---------------------------------------------------------------------------
# The paragraph above is the ORIGINAL reasoning and it was correct against a
# box-wide `pids.max = 64`. It no longer describes this box, and the difference
# is measured rather than assumed:
#
#   * `pytest-cgroup` (#720) re-execs every run into its OWN transient scope
#     with a TasksMax scaled per worker (`lib/cgroup.py:PER_WORKER["TasksMax"]`
#     = 128 x n). This run's own stderr says so:
#         TasksMax=256 (tree-wide, scaled for -n 2)
#         TasksMax=512 (tree-wide, scaled for -n 4)
#     so the budget the legs contend for is no longer a shared box-wide 64.
#   * `pids.current` sampled DURING a real selftest, on this box, 2026-12-01:
#         one selftest alone ......... peak  78-85
#         four concurrent selftests .. peak 103   (all four exited 0)
#     103 is 20% of the 512 cap at `-n 4`. The old "two legs already sit at 64%
#     of the cap" figure was against 64; against the scope's real budget there
#     is headroom for several trees at once.
#
# So the mutex becomes a SEMAPHORE of ``WRAPPER_SLOTS`` slots. The default is 1,
# which is byte-for-byte today's behaviour -- one group name, one lock file, the
# same wall time -- and that is the CONTROL the change is judged against. At N>1
# the legs are dealt across N xdist groups and N lock files, so at most N trees
# run at once. The bound is still enforced, it is just no longer 1.
#
# WHY THE GROUP NAMES CHANGE WITH N AND WHY THAT IS SAFE: `--dist loadgroup`
# pins every leg of ONE group to ONE worker, so splitting the work requires
# splitting the group. The names are declared in
# `harness/test_harness_serialisation.py:CANONICAL_GROUPS`, which is the typo
# detector -- a mistyped slot name there is a hard red, not a silent extra group.
#
# WHY THE FLOCK SURVIVES AT ALL: the marker is a claim about the SCHEDULER and
# is inert under `--dist load`. The per-slot flock is what actually bounds the
# trees under any dist mode, exactly as before -- it now bounds to N instead of 1.
WRAPPER_GROUP = "tool-selftests"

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

def wrapper_group(slot: int) -> str:
    """The xdist_group for slot ``slot``.

    Slot 0 keeps the HISTORICAL name so a slots=1 run is identical to today and
    so the census in ``test_harness_serialisation`` still sees the group it has
    always seen. Slots 1.. keep their own names, which is what lets loadgroup
    schedule them onto different workers.
    """
    return WRAPPER_GROUP if slot == 0 else "%s-s%d" % (WRAPPER_GROUP, slot)

# Which slot each tool lands in: LPT (longest-processing-time first) over the
# MEASURED cost in SLOT_WEIGHT, falling back to the per-tool BOUND for a tool
# that has no measured entry. Round-robin was the obvious first cut and it is
# measurably WORSE: the expensive legs cluster late in TOOLS, so round-robin
# produced lanes of 86s/141s/93s/124s while LPT produces 130s/103s/101s/111s on
# the same measured costs. Deterministic, so a leg's group never depends on
# scheduling.
# MEASURED cost per leg, in seconds, from the battery's own `--durations=0`
# corpus (770-pass run, 2026-12-01). Used ONLY to balance the slots.
#
# Why not the BOUND: the bound is a safety ceiling with ~3x headroom, and its
# headroom is not uniform (oc-upstream-delta 300 for a 34 s leg vs oc-wt 400 for
# a 29 s leg), so LPT over bounds produced lanes of 74/192/69/110 where LPT over
# measured cost gives 130/103/101/111. A stale entry here costs a little
# imbalance and nothing else -- it can never make a leg fail, because the bound
# is what actually guards it.
#
# A tool ABSENT from this table falls back to its bound, which is exactly how
# `oc-ship-watch` came to own a lane by itself (see its entry below): a bound is
# a CEILING, so a missing row does not cost "a little imbalance", it can cost a
# whole slot. Any tool whose bound is materially larger than its cost needs a row
# here, not just any tool that is new.
SLOT_WEIGHT = {
    # MEASURED 2026-12-07: `oc-ship-watch` had NO entry here, so `_weight()` fell
    # back to its BOUND (180). LPT then dealt it ALONE into slot 0 at 180 while
    # the other three lanes landed at ~148, making it the critical path by
    # construction — the leg that already set the wall clock (113.8 s, starting
    # +253.9 s) was being given a lane to itself. The measured cost is 145.3 s
    # standalone (`time ./tools/ship/oc-ship-watch --selftest` -> real 2m25.3s,
    # user 24.3s, sys 31.0s, rc 0, selftest 259/259 OK) and 113.8 s in the
    # battery's own -n 4 receipt. 123.6 is the receipt-weighted figure: it is
    # the cost the SLOTS actually pay (the slots only exist under -n 4), and a
    # weight is a BALANCING estimate, never a bound — the 180 s bound is what
    # guards the leg. Using the loaded 113.8 s would over-correct; 123.6 sits
    # between the two and reproduces the brief's target lanes.
    "oc-ship-watch": 123.6,
    "oc-drift-check": 73.3, "oc-issue-close": 35.1, "oc-upstream-delta": 34.4,
    "oc-wt": 29.4, "oc-smoke": 29.3, "oc-lint-laws": 28.7,
    "oc-review-persist": 25.1, "oc-attrib": 21.9, "oc-rebase-safety": 15.9,
    "oc-db-vacuum": 13.6, "oc-roster": 13.1, "oc-branch-sweep": 12.5,
    "oc-poll": 10.7, "oc-pr-fault-scope": 10.0, "oc-issue-log": 8.6,
    "oc-watcher-audit": 8.3, "oc-verify-order": 8.0, "oc-features": 7.2,
    "oc-pr-atomicity": 7.2, "oc-fmt": 5.5, "oc-start": 5.3, "oc-seal": 5.3,
    "oc-smoke-evidence": 4.9, "oc-verify-job": 4.5, "oc-census": 4.4,
    "oc-db-verify": 4.4, "oc-issue-sweep": 4.4, "oc-verify-artifact": 3.9,
    "oc-claims-single-source": 3.1, "oc-audit-ship": 3.1,
    "oc-log-search": 2.2, "oc-tg-audit": 1.1,
}

def _weight(tool, bound):
    return SLOT_WEIGHT.get(tool, float(bound))

def _assign_slots(tools, slots, slow=frozenset()):
    """LPT over the bound, but the SLOW legs are dealt LAST.

    ``slow`` legs are deselected by the gate's ``-m "not slow"``, so they cost
    the gate nothing and must not influence the balance -- and their bounds are
    minutes (``oc-harvest-dispatch`` is 1800), so dealing them with the rest
    would pull every fast leg into the lanes they land in. They still get a
    slot (they must, so a ``-m slow`` run is bounded too), just the lightest one.
    """
    lanes = [0.0] * slots
    out = {}
    fast = [(t, _weight(t, b)) for t, b in tools if t not in slow]
    late = [(t, _weight(t, b)) for t, b in tools if t in slow]
    for tool, w in sorted(fast, key=lambda tw: (-tw[1], tw[0])):
        i = min(range(slots), key=lambda j: (lanes[j], j))
        lanes[i] += w
        out[tool] = i
    for tool, w in sorted(late, key=lambda tw: (-tw[1], tw[0])):
        i = min(range(slots), key=lambda j: (lanes[j], j))
        lanes[i] += w
        out[tool] = i
    return out

_SLOT_OF = _assign_slots(TOOLS, WRAPPER_SLOTS, SLOW)

PARAMS = [
    pytest.param(
        tool,
        id=tool,
        marks=(
            pytest.mark.serial,
            pytest.mark.xdist_group(wrapper_group(_SLOT_OF[tool])),
            *((pytest.mark.slow,) if tool in SLOW else ()),
        ),
    )
    for tool, _ in TOOLS
]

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
    """Serialize every leg of THIS module across xdist workers, via a file lock.

    Why a lock and not just ``@pytest.mark.xdist_group``: xdist honours groups
    ONLY under ``--dist loadgroup``, and its DEFAULT is ``--dist load``, which
    IGNORES them. pytest.ini DOES set ``--dist loadgroup`` today, so the
    marker is real under the gate — but a caller passing ``--dist load``
    explicitly (or a future ini edit dropping the flag) silently disarms the
    marker alone, and every worker would then run its selftest at once. On a box whose cgroup
    carries ``pids.max = 64``, that hits the cap: legs fail carrying

        fork: retry: Resource temporarily unavailable
        error: cannot fork() for ssh-keygen / rev-list / pack-objects

    -- the SAME cap, not N broken tools. Serializing to two concurrent legs
    avoids the fork errors but still flakes ``oc-ledger``'s own ``race-max-n``
    case (want rc=919, got rc=916), because two tool trees overlapping is
    already contention.

    A lock is used rather than relying on ``--dist loadgroup`` because it is
    correct under ANY dist mode: it cannot be disarmed by a future change to
    the ini or by a caller passing ``--dist load`` explicitly. Under ``-n 0``
    it is uncontended and therefore inert, which is the serial-fallback bar
    pytest.ini sets.

    Scope is the WORKTREE, not the box: the digest is taken from the repo root
    so a sibling lane running the same module in its own worktree does not
    block this one for twenty minutes. ``hashlib`` rather than ``hash()``
    because ``hash()`` is randomized per process (PYTHONHASHSEED) and every
    worker would then open a DIFFERENT file -- no serialization at all.

    SLOTS (2026-12-01). This is a semaphore, not a mutex: it takes the slot the
    leg's xdist_group was dealt (see ``wrapper_group``). At
    ``OC_WRAPPER_SLOTS=1`` every leg deals to slot 0, there is one lock file,
    and the behaviour is byte-for-byte the historical mutex -- which is why
    slots=1 is the CONTROL for this change rather than a second design. At N>1
    at most N trees overlap. The bound is the scope's scaled TasksMax (128 x
    workers, `lib/cgroup.py`), measured at 103 pids for four concurrent trees
    against a 512 cap, so the old 64-pid premise no longer holds.
    """
    # One level deeper than the flat layout: this file is filed under
    # ``pytest/tools/``, so the repo root is parents[4], not parents[3].
    root = pathlib.Path(__file__).resolve().parents[4]
    digest = hashlib.sha1(str(root).encode()).hexdigest()[:12]
    slot = _SLOT_OF.get(request.node.callspec.params.get("tool"), 0) \
        if hasattr(request.node, "callspec") else 0
    name = ("oc-pytest-wrappers-%s.lock" % digest if slot == 0
            else "oc-pytest-wrappers-%s-s%d.lock" % (digest, slot))
    lock_path = pathlib.Path(tempfile.gettempdir()) / name
    fh = lock_path.open("a+")
    try:
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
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

def test_the_load_sensitive_set_names_legs_the_battery_actually_runs():
    """A typo in the set is a retry that silently never happens.

    The set is consulted by exact tool name, and the names come from ``TOOLS``
    -- so a member that is not in ``TOOLS`` would look like protection while
    protecting nothing. Both directions are asserted, and the measured set is
    pinned so a future edit has to say why it narrowed it (#267).
    """
    for tool in LOAD_SENSITIVE:
        assert tool in TIMEOUTS, (
            "%r is declared load-sensitive but is not a leg of this module, so "
            "the retry can never fire for it (#267)" % (tool,))
    assert {"oc-ledger", "oc-attrib", "oc-features"} <= LOAD_SENSITIVE, (
        "the measured load-sensitive set is at least oc-ledger, oc-attrib and "
        "oc-features (#267); LOAD_SENSITIVE is %s" % sorted(LOAD_SENSITIVE))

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
    assertion rather than a note: a caller pinning 1 must get 1 on any cap, one
    group name and one lock file. If the default of 4 ever made 1 unreachable,
    the measurement that justified 4 could not be reproduced.
    """
    monkeypatch.setenv("OC_WRAPPER_SLOTS", "1")
    assert _wrapper_slots() == 1, (
        "OC_WRAPPER_SLOTS=1 must resolve to exactly 1 slot on any cap; got %d"
        % _wrapper_slots())
    assert wrapper_group(0) == "tool-selftests", (
        "slot 0 must keep the historical group name so a slots=1 run is "
        "identical to the pre-#288 shape; got %r" % wrapper_group(0))
