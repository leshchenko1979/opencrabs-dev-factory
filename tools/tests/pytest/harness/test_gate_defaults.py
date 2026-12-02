"""The gate's own definition: concurrency, selection, and the receipt path.

The shell harness used to hold these as four terms inside one ``section`` call,
each chosen against a measured failure. With the shell retired they live in
``pytest.ini``'s ``addopts``, which means the bare command IS the gate — and that
makes ``pytest.ini`` load-bearing code that nothing was testing.

WHAT EACH TERM PREVENTS (the receipts, kept because they are why the numbers are
what they are, not provenance)

* ``-n 4`` — NOT the old ``-n 2``. ``-n 2`` existed because at ``-n 4`` on this
  3.9 GB box seventeen unrelated tests reddened with identical jemalloc
  ``EAGAIN`` (errno 11) thread-creation noise: overlapping ``--selftest``
  process trees against a box-wide ``pids.max = 64``. ``caps_for(n)`` re-execs
  into a per-run scope with ``TasksMax = 128 x n``, so that cause is gone and
  ``-n 4`` runs under 512. Re-measured in #289 against full batteries: warm
  175.9 s vs the old ``-n 2``'s 294.7 s, cold 276.4 s vs 283.2 s, 798 passed
  2 skipped and zero EAGAIN in every arm. A gate that reddens for reasons
  unrelated to the change is a gate people learn to ignore; so is one that
  leaves 40% of the wall on the table for a cap that no longer binds.
* ``-m "not slow"`` — ``slow`` means "on request". Those legs drive full tool
  selftests and take minutes each; in the gate they would make every run a
  half-hour.
* The receipt path — ``oc-ledger sync`` reads ``tools/tests/battery-last.json``
  and dies rc 5 on a missing, stale or RED verdict, so the writer must not move
  it (``test_receipt.py`` pins that; this module pins that the gate can write it
  at all).

WHY A GUARD AND NOT JUST THE VALUES
Each of these can be "simplified" back into its failure by a later editor who
sees a bare number and no reason. The guard sits in `pytest.ini`, where the
values now live, so it cannot drift from them.
"""

from __future__ import annotations

import os
import re
import shlex
from pathlib import Path

import pytest

import conftest as cf

INI = cf.PYTEST_DIR / "pytest.ini"


def addopts() -> list[str]:
    """The ``addopts`` value, split on whitespace.

    Read from the ini's TEXT rather than from the live config object: the live
    object includes whatever the command line added, so a test asserting on it
    would pass or fail depending on how the suite was invoked — and a guard whose
    verdict depends on the invocation is not a guard.
    """
    text = INI.read_text(encoding="utf-8")
    m = re.search(r"^addopts\s*=\s*(.+)$", text, re.MULTILINE)
    assert m, "pytest.ini has no addopts line — the gate lost its defaults"
    # shlex, not str.split(): ``-m "not slow"`` is ONE argument, and a plain
    # split yields ``"not`` + ``slow"`` — which silently reads as no -m at all.
    return shlex.split(m.group(1))


def test_gate_runs_at_four_workers_and_the_cap_allows_it():
    """``-n 4`` is the gate — the fastest full battery measured, in BOTH regimes.

    This leg was rewritten twice, and the history matters because the obvious
    "cleanup" here is to put the number back down.

    THE OLD CLAIM was "``-n 2`` is the box's capacity; ``-n 4`` is the EAGAIN
    trap", justified by a box-wide ``pids.max = 64`` where four overlapping
    ``--selftest`` trees reddened seventeen unrelated tests with jemalloc
    EAGAIN. THAT CAUSE IS GONE: ``caps_for(n)`` re-execs into a per-run scope
    with ``TasksMax = 128 x n``, so ``-n 4`` runs under 512, and a measured
    four-tree peak was 69 pids (13% of the cap). The assertion below pins that
    scaling, so if it is ever dropped ``-n 4`` IS the EAGAIN trap again and this
    reddens here rather than in seventeen unrelated legs.

    SO ``-n 4`` WAS RE-TESTED against full batteries, serially, on a quiet box,
    with warm and cold runs kept apart. Six arms, every one ``798 passed,
    2 skipped`` except the one red described below, and ZERO EAGAIN rows in all:

        arm  n  cold/warm    wall
        C2   2  cold        283.2 s
        W2   2  warm        294.7 s   <- the incumbent, in the gate's own regime
        D3   3  cold        239.1 s
        W3   3  warm        196.6 s
        D4   4  cold        276.4 s
        W4   4  warm        175.9 s

    A CANDIDATE DEFAULT IS JUDGED AGAINST THE INCUMBENT IN THE INCUMBENT'S OWN
    REGIME, and that is the trap this leg exists to keep shut. The setting being
    replaced is ``-n 2``, so the deciding pair is W2 vs W4: 294.7 s against
    175.9 s, a 40% cut. Cold, ``-n 4`` leads the incumbent too, narrowly (276.4 s
    vs 283.2 s). ``-n 4`` therefore has no losing arm against ``-n 2``. An
    earlier cut of this docstring compared ``-n 4`` against ``-n 3`` — a setting
    that is not the gate — and "proved" a 15% cold regression that the incumbent
    comparison does not show. ``-n 3`` is the cold-optimal NARROWING (239.1 s
    cold), documented and supported, not adopted.

    WHY WARM IS THE DECIDING ROW: nothing in CI runs this battery — there is no
    workflow that invokes pytest. The gate runs on this box, by hand, warm, so
    warm is the steady state a committed default serves. Cold is the rare
    first-run-after-reboot case, and ``-n 4`` leads there as well. Note the warm
    row is not uniformly faster than the cold one: W2 came in slightly SLOWER
    than C2 (294.7 s vs 283.2 s). Warm/cold is a property of the box's cache
    state, not a monotonic discount, which is exactly why the comparison is made
    same-regime and not across it.

    One leg reddened ONCE at ``-n 2`` (arm C2) and it is worth recording what it
    was NOT: ``test_green_run_for_this_sha_still_lands`` failed on
    ``oc-features: carrier yml unreadable ... (gh api rc=1)``. That leg makes a
    LIVE network call — ``_ship()`` stubs ``OC_DEPLOY_GH`` but not
    ``OC_CARRIER_GH``/``OC_CARRIER_REPO``, which is the seam ``oc-features``
    actually reads. Re-running it isolated passed in 2.05 s, and poisoning
    ``OC_CARRIER_GH=/bin/false`` reproduced the failure byte-for-byte. It is a
    hermeticity defect and a latent flake on EVERY arm, not a ``-n 2`` result.

    The leg therefore pins BOTH halves: the value is 4, AND the cap that admits
    it is asserted to be the per-worker-scaled one rather than luck.
    """
    opts = addopts()
    assert "-n" in opts, (
        "addopts lost -n: the gate now runs at pytest's default (one worker per "
        "CPU via xdist auto, or serial) — neither is the measured-safe value")
    n = opts[opts.index("-n") + 1]
    assert n == "4", (
        "the gate runs at -n %s. #289 measured -n 4 as the fastest full battery "
        "in both regimes against the former -n 2 incumbent: warm 175.9 s vs "
        "294.7 s (-40%%), cold 276.4 s vs 283.2 s (-2.4%%), 798 passed 2 "
        "skipped, zero EAGAIN in every arm (see the docstring). If this reddens, "
        "the default was lowered without new measurements — -n 3 (cold-optimal, "
        "239.1 s) and -n 2 (conservative) remain supported narrowings" % n)

    # The cap must ADMIT 4, and by the per-worker scaling rather than by luck:
    # assert the mechanism, so a silent drop of the scaling is caught here.
    from lib import cgroup as C
    caps = C.caps_for(4)
    tasks = next(int(v.split("=")[1]) for k, v in zip(caps, caps[1:])
                 if k == "-p" and v.startswith("TasksMax="))
    assert tasks == C.PER_WORKER["TasksMax"] * 4, (
        "caps_for(4) gave TasksMax=%d, not %d — the per-worker scaling is gone, "
        "so -n 4 IS the EAGAIN trap again and the docstring above is now wrong"
        % (tasks, C.PER_WORKER["TasksMax"] * 4))

def test_gate_schedules_the_wrapper_slots_it_declares():
    """The wrapper module's slot count must be >= the worker count, or a split
    group serialises back onto the same worker.

    The slot split is the #288 win: at ``-n 2`` it took the 42 wrapper legs from
    162.5 s to 91.2 s (1.78x) in a full battery, all 42 passing. The legs are ONE
    ``xdist_group`` today, so without a split they all land on one worker and the
    second worker idles through the entire tool lane — which is why the gate's
    wall time is ``max(lane)`` rather than ``sum(legs)/workers``.

    HERMETIC BY CONSTRUCTION: the leg compares the gate's DECLARED worker count
    against the slot count the SAME declared run would resolve, so it injects
    that run's cap instead of reading the live one.
    """
    import importlib
    import sys

    opts = addopts()
    n = int(opts[opts.index("-n") + 1])
    sys.path.insert(0, str(cf.PYTEST_DIR))
    try:
        W = importlib.import_module("tools.test_tool_wrappers")
    finally:
        sys.path.pop(0)
    # HERMETIC, and this is the whole point: the leg compares the gate's DECLARED
    # worker count against the slot count the SAME declared run would resolve, so
    # it must inject that run's cap rather than read the live one. An earlier cut
    # read `_wrapper_slots()` with no env override and compared it to `-n 4` from
    # the ini — so the leg reddened on a `-n 2` run (cap 256 -> 2 slots) while the
    # gate it was guarding was fine. That is the "guard whose verdict depends on
    # the invocation" defect this file's docstring warns about, reproduced in the
    # guard itself. The cap a `-n 4` gate runs under is `PER_WORKER["TasksMax"]*4`.
    from lib import cgroup as C
    gate_cap = C.PER_WORKER["TasksMax"] * n
    saved = os.environ.pop("OC_WRAPPER_SLOTS", None)
    try:
        # The module's own clamp, with the gate's cap injected instead of read.
        slots = W._clamp(4, gate_cap)
    finally:
        if saved is not None:
            os.environ["OC_WRAPPER_SLOTS"] = saved
    assert slots >= n, (
        "the gate runs -n %d under a %d-pid scope, where the wrapper module "
        "resolves to %d slot(s): the tool-selftest legs will pack into %d "
        "group(s) and serialise on %d worker(s), so the extra workers buy nothing "
        "(measured: -n 4 slots=1 = 171 s vs -n 4 slots=4 = 65.7 s)"
        % (n, gate_cap, slots, slots, slots))


def test_gate_deselects_the_slow_legs():
    """``slow`` legs are minutes each; a gate that includes them is unusable."""
    opts = addopts()
    assert "-m" in opts, "addopts lost -m: the slow legs are back in the gate"
    expr = opts[opts.index("-m") + 1].strip("\"'")
    assert "not slow" in expr, (
        "the gate's -m expression is %r — the slow legs drive full tool "
        "selftests and would make every gate run a half-hour" % expr)


def test_gate_keeps_loadgroup_scheduling():
    """``--dist loadgroup`` is what makes ``xdist_group`` mean anything.

    xdist's default scheduler is ``load``, which IGNORES ``xdist_group``
    entirely: every ``serial`` marker in this suite would be inert, and two
    same-group legs could hold at once. A marker that schedules nothing is worse
    than no marker — it reads as a guarantee.
    """
    opts = addopts()
    assert "--dist" in opts, "addopts lost --dist: xdist_group is now inert"
    assert opts[opts.index("--dist") + 1] == "loadgroup", (
        "--dist is %r, not loadgroup — every serial/xdist_group leg can now "
        "overlap" % opts[opts.index("--dist") + 1])


def test_gate_blocks_the_foreign_pytest_plugin():
    """The gate must not depend on a plugin this tree never imports.

    ``logfire`` is installed globally on this box, so pytest AUTO-LOADS its two
    ``pytest11`` entry points into every invocation — including this suite, which
    imports it zero times. On 2026-12-02 a lane upgraded ``opentelemetry-api`` to
    1.45.3 while the SDK stayed 1.41.1; logfire's plugin imports
    ``_ExtendedAttributes`` from ``opentelemetry.util.types``, present in 1.41 and
    gone in 1.45, so collection died before one test ran, on every pytest on the
    box, naming a package this suite does not use.

    Blocking it makes the gate's verdict a function of THIS tree rather than of a
    global plugin's release schedule — the same reason the receipt path and the
    worker count are pinned. BOTH entry points are asserted, because disabling
    only ``logfire`` leaves ``pytest_logfire`` (-> logfire._internal.integrations
    .pytest) free to import the same broken module.

    This is not a silencer: logfire instruments nothing here, so no leg loses
    coverage. A future leg that genuinely needs it must re-enable the plugin
    explicitly — and redden this guard on the way, which is the point.
    """
    opts = addopts()
    blocked = {opts[i + 1] for i, a in enumerate(opts) if a == "-p" and i + 1 < len(opts)}
    assert "no:logfire" in blocked, (
        "addopts no longer blocks the `logfire` plugin — a globally-installed "
        "plugin this tree never imports can again break collection before any "
        "test runs (2026-12-02: opentelemetry-api 1.45 vs sdk 1.41)")
    assert "no:pytest_logfire" in blocked, (
        "addopts blocks `logfire` but not `pytest_logfire` — logfire ships TWO "
        "pytest11 entry points and the second imports the same module")

def test_gate_can_write_the_version_bump_receipt():
    """The gate must be able to produce the file ``oc-ledger sync`` reads.

    Asserted as a path relationship rather than by running the gate: the receipt
    path comes from ``lib.receipt.DEFAULT_RECEIPT``, and a scoped run must
    override it, so the check is that the default lands where sync looks.
    """
    from lib import receipt as R

    assert R.DEFAULT_RECEIPT == cf.REPO_ROOT / "tools" / "tests" / "battery-last.json", (
        "the receipt default is %s — oc-ledger sync reads battery-last.json and "
        "would die rc 5 or read a stale verdict" % R.DEFAULT_RECEIPT)


# ---------------------------------------------------------------------------
# the receipt is actually WRITTEN by the gate as the gate runs
# ---------------------------------------------------------------------------
def test_the_gate_writes_its_receipt_under_xdist(tmp_path):
    """A ``-n 2`` run must produce the receipt file.

    This is the leg that would have caught the defect found on 2026-11-28: the
    run was armed from ``pytest_collection_modifyitems``, a hook xdist executes
    ONLY IN WORKERS. The controller's run object stayed ``None``, so a full
    492-test gate reported success and wrote NOTHING — while ``oc-ledger sync``
    read whatever stale PASS sat at the canonical path and let a version bump
    through on numbers from an earlier run.

    Driven as a REAL subprocess run of one cheap module, because the property is
    about pytest's hook dispatch under xdist and no in-process assertion can
    observe that. ``OC_PYTEST_RECEIPT`` keeps it off the tracked receipt.
    """
    import json
    import subprocess
    import sys

    out = tmp_path / "receipt.json"
    env = dict(os.environ, OC_PYTEST_RECEIPT=str(out))
    r = subprocess.run(
        [sys.executable, "-m", "pytest", "harness/test_gate_defaults.py",
         "-q", "-n", "2", "-p", "no:randomly",
         "--no-header", "-k", "test_gate_runs_at_four_workers"],
        capture_output=True, text=True, timeout=300, env=env,
        cwd=str(cf.PYTEST_DIR))
    assert r.returncode == 0, (r.stdout[-2000:] + r.stderr[-2000:])
    assert out.is_file(), (
        "a -n 2 run wrote no receipt — the controller never got a run object, "
        "so the gate's numbers never reach oc-ledger sync")
    data = json.loads(out.read_text())
    assert data.get("verdict") == "PASS"
    assert data.get("pass", 0) >= 1, "the receipt records no passing test"
