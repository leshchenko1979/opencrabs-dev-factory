"""#271/#307: ``oc-questions --selftest`` must be killable without leaking.

History (this tool's own selftest history is the evidence): the selftest left
behind ``/tmp/questions-selftest-*`` roots — nine of them, oldest 2026-11-23 —
because the 420s battery timeout killed the python process alone: no trap, no
reap, and a mid-flight ``subprocess.run`` probe outlived its parent. The fix
(#271, ``tools/state/oc-questions`` selftest()) has two arms:

  1. ``os.setsid()`` at selftest entry: the process becomes its own session
     leader, so every bare ``subprocess.run`` probe and the ``node render.mjs``
     grandchild inherit the SAME process group. The trap can sweep the whole
     tree by pgid membership — a name-wide pattern kill is forbidden (peer lanes
     run the same tool name out of their own worktrees; rule 23).
  2. a TERM/INT/HUP handler that (a) killpgs the tracked concurrent-race Popens,
     (b) sweeps every same-pgid pid except itself (TERM wave, 0.3s, KILL wave),
     (c) rmtree's the temp root, (d) ``os._exit(128+signum)`` — never unwinding.

This leg exercises that handler with a TRAP-VISIBLE TERM (a plain Popen handle,
NOT ``run_tool`` — whose expiry path is ``killpg(SIGKILL)``, the trapless kill
that made the old leak inevitable) and asserts the two-sided contract:

  - a run that finishes inside the window passes on its own rc (the 530-check
    selftest measured 16m22s at 2026-11-30 — far past any sane leg bound), OR
  - a run that is TERM'd at the bound exits 143 with ZERO survivors and ZERO
    ``/tmp/questions-selftest-*`` roots left behind.
"""
from __future__ import annotations

import glob
import os
import signal
import subprocess
import time

import pytest

import conftest as cf

TOOL = cf.TOOLS_DIR / "state" / "oc-questions"
# The trap-visible TERM must land while probes are mid-flight. 25s (measured
# 2026-11-30, box under fork pressure: selftest reaches the env-ask section at
# ~24s) is deep enough to have spawned probes+render children, short enough
# that the leg stays bounded. The 16m22s full duration is the C.I.T. note:
# the leg exercises the KILL path, never the pass path.
TERM_AT = 25
# After TERM: poll for parent exit, then let stragglers die. If anything is
# still alive or any root survives, the leak class is back.
DRAIN = 8


def _leak_scan(selftest_pgid=None):
    """Return (survivors, roots) for THIS run only.

    Scope discipline (rule 23 in reverse): ``pgrep -f render.mjs`` matches
    ANY tree's renderer — a peer lane (measured: the miidas factory runs its
    own ``render.mjs`` from /root/miidas) is not this run's leak. A survivor
    is therefore a pid whose cmdline carries THIS checkout's path AND whose
    pgid is not its own pid (a bare-run child of the dead selftest — the
    selftest itself and its start_new_session children lead their OWN group).
    """
    survivors = []
    me_path = str(cf.REPO_ROOT)
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            cmd = open("/proc/%s/cmdline" % entry, "rb").read().replace(b"\0", b" ")
            if me_path.encode() not in cmd:
                continue  # another tree's process — not ours
            with open("/proc/%s/stat" % entry, "rb") as fh:
                pgrp = int(fh.read().rsplit(b")", 1)[1].split()[2])
        except (OSError, ValueError, IndexError):
            continue  # died between listdir and read — fine
        if pgrp != int(entry):
            survivors.append(int(entry))
    roots = glob.glob("/tmp/questions-selftest-*")
    return survivors, roots


@pytest.mark.slow
def test_oc_questions_selftest_no_leak_on_term(tmp_path):
    """§9: TERM the selftest mid-flight; nothing survives, nothing leaks.

    The bound is the POINT: the trap handler's two arms (setsid + pgid sweep)
    exist exactly for this moment. rc 143 = 128+SIGTERM — the handler ran.
    rc 0 would mean the run finished early (also fine: zero leaks required
    either way).
    """
    assert TOOL.exists(), "oc-questions moved? %s" % TOOL
    # OC_DEPLOY_STATE_DIR per-call scratch (M2-22): never the live state dir.
    #
    # UNDER ``tmp_path``, NOT ``REPO_ROOT`` (factory #361/D4). This used to be
    # ``cf.REPO_ROOT / "st-oc-questions"``, which created an untracked EMPTY
    # directory in the SKILL repo root that nothing reaped: `st-` is not in
    # ``.gitignore``, and the leg is ``@pytest.mark.slow`` so the gate's
    # ``-m "not slow"`` never even ran it — the dir only appeared on a
    # ``-m slow`` run and then survived every subsequent checkout-cleanliness
    # census. pytest's ``tmp_path`` is function-scoped and auto-removed, so the
    # residue cannot outlive the test. The directory name is preserved (the
    # selftest reads nothing from it; it is a scratch sink), so behaviour is
    # unchanged.
    env = dict(os.environ)
    sd = tmp_path / "st-oc-questions"
    sd.mkdir(parents=True, exist_ok=True)
    env["OC_DEPLOY_STATE_DIR"] = str(sd)
    env["OC_TOOLS_NOLOG"] = "1"
    env["OC_GH"] = "/bin/false"

    p = subprocess.Popen(
        [str(TOOL), "--selftest"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        env=env, start_new_session=True,
    )
    time.sleep(TERM_AT)
    try:
        os.kill(p.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass

    t0 = time.monotonic()
    while time.monotonic() - t0 < DRAIN:
        if p.poll() is not None:
            break
        time.sleep(0.2)
    if p.poll() is None:  # handler wedged: force-fail loudly
        p.kill()
        p.wait(timeout=5)
        pytest.fail("oc-questions --selftest survived TERM+KILL after %ds" % DRAIN)

    survivors, roots = _leak_scan()
    assert not survivors and not roots, (
        "#271 leak: survivors=%s roots=%s" % (survivors, roots))
    # rc must be 0 (finished early) or 143 (trap ran). Anything else is a
    # mid-flight crash the selftest itself would have printed.
    assert p.returncode in (0, 143), (
        "oc-questions --selftest rc=%s (want 0 or 143)" % p.returncode)
