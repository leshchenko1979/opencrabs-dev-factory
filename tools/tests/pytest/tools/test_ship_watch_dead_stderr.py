"""factory #439 — a dead STDERR must not kill the unarmed-delta arm.

THE MEASURED DEFECT
    The daemon runs ``oc-ship-watch`` as a cron TRIGGER and caps the trigger at
    30 s (``src/cron/trigger.rs:88``, ``kill_on_drop`` at ``:109``). The
    ``/bin/sh -c`` that wraps the command is SIGKILLed, and the pipe that was the
    tool's STDERR loses its reader. The tool survives its own wrapper as an
    ORPHAN — a tick measured 34.4 s before it even reached the arm
    (``oc-ship-reconcile --json`` alone is 26.6 s) — and then died of SIGPIPE on
    its own next diagnostic::

        ship_watch_arm_chain  →  printf 'auto-arm=verified …' >&2   → SIGPIPE
                              →  the shell exits
                              →  printf '%s\\n' "$now" > "$stamp_file"  NEVER RAN

    ``unarmed-delta.stamp`` stayed frozen at 1796450456 (2026-12-05T06:00:56Z)
    while four chains armed on 2026-12-28. The ration is one global epoch in one
    file, and every ``*/15`` tick with a delta minted a fresh chain.

WHY THE FIXTURE IS A DEAD PIPE AND NOT A CLOSED FD
    A closed fd 2 does NOT reproduce the defect (measured: the stamp still
    landed). ``EBADF`` is a failure, not a signal, and a failing ``printf`` inside
    a condition is exempt from ``set -e``. The defect is exclusively the SIGNAL,
    so the fixture has to produce a real SIGPIPE: the child is handed the write
    end of a pipe whose read end is already closed.

    ``test_a_bare_stderr_write_is_killed_by_this_fixture`` is the non-vacuity
    control. If it ever passes, the pipe was not dead and every assertion in this
    module is decoration.

THE FIX, AND WHY IT IS SHAPED THIS WAY
    A global ``trap '' PIPE`` is a REGRESSION: with SIGPIPE ignored a
    ``printf | grep -q`` pipeline returns 1 instead of dying, and under
    ``set -o pipefail`` that reddens the tool's own pipelines (measured rc=1 on
    the wake-marker lookup). ``printf … >&2 || true`` ALONE does not save the
    script either — the shell is KILLED BY THE SIGNAL, so ``|| true`` never
    runs (measured rc=-13). The two together, in a SUBSHELL, is what survives:
    the subshell ignores PIPE so printf returns EPIPE, and ``|| true`` absorbs
    the non-zero return that ``set -e`` would turn into an exit.

    So every diagnostic in the tool now goes through ``ship_watch_diag`` and the
    probe-mode action lines through ``ship_watch_emit``. This module pins both
    halves of the contract:

    * ``test_tick_on_a_dead_stderr_stamps_the_ration`` — the write that the
      signal used to eat now lands, and the dispatch still happens;
    * ``test_second_tick_with_the_same_delta_mints_no_chain`` — the ration does
      its job: tick N+1 is silent and dispatches NOTHING;
    * ``test_the_diagnostic_still_reaches_a_live_stderr`` — the helper must not
      have muted the diagnostic, which is the other way to "pass" this module.

    These are the legs the issue asks for, kept in the FAST tier: they spawn the
    tool four times against stubbed readers and complete in ~6 s, so they run in
    ``python3 -m pytest`` rather than only behind ``--selftest``.

EVERY SEAM IS PINNED
    Both readers, the dispatcher, the arm log, the swap lister, the fan-out
    journal, the notify target and the gh probe are file stubs under ``tmp_path``.
    ``OC_TOOLS_NOLOG=1`` keeps the fixture's synthetic shas out of the
    production tools.log.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import time

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ship-watch")

# How long the tool may take to finish one tick against stubbed readers. It is
# ~1 s in practice; the bound is generous because a loaded box still has to fork
# git for the delta, and a hung tick must fail rather than hang the battery.
TICK_TIMEOUT = 60


def _git(cwd, *args):
    return subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@t",
         "-c", "commit.gpgsign=false", "-C", str(cwd), *args],
        capture_output=True, text=True, check=True)


@pytest.fixture
def rig(tmp_path):
    """A dense fixture: a real git fork, stub readers, a recording dispatcher.

    The fork is a REAL repo because the delta is a git question
    (``rev-list --count``) and a stub that answered a number would prove nothing
    about the measurement. Everything the tool ACTS through is a stub that
    records its argv, so "did this tick dispatch?" is a line count.
    """
    if not shutil.which("git"):
        pytest.skip("git is not installed: the delta cannot be measured")

    root = tmp_path
    repo = root / "fork"
    repo.mkdir()
    _git(repo, "init", "-q", "-b", "main")
    shas = []
    for i in range(4):
        (repo / "f.txt").write_text("line %d\n" % i)
        _git(repo, "add", "-A")
        _git(repo, "commit", "-q", "-m", "commit %d" % i)
        shas.append(_git(repo, "rev-parse", "HEAD").stdout.strip())
    _git(repo, "update-ref", "refs/heads/dtrunk", shas[-1])

    (root / "deployed.sha").write_text(shas[0] + "\n")

    arm_log = root / "arm.log"
    arm_log.write_text("")

    # OC_WATCH_SHIP IS THE VERB, NOT THE DISPATCHER (measured: swapping the two
    # makes every tick exit 2 with `no oc-ship at …`, because ship_watch_inflight
    # runs the seam through --in-flight and DEMANDS the verb's 7-column header).
    # The verb prints the header and whatever rows the leg wants it to see.
    ship_verb = root / "ship-verb"
    ship_verb.write_text(
        "#!/usr/bin/env bash\n"
        "printf 'CHAIN\\tISSUE\\tSHA\\tPID\\tLAST\\tAT\\tVERDICT\\n'\n"
        "[ -n \"${FAKE_INFLIGHT_ROWS:-}\" ] && printf '%s\\n' \"$FAKE_INFLIGHT_ROWS\"\n"
        "exit 0\n")
    ship_verb.chmod(0o755)

    # OC_WATCH_SHIP_BIN IS THE DISPATCHER. It records its argv (so "did this tick
    # mint a chain?" is a line count) and announces a `CHAIN-` line when
    # FAKE_ARM_SAY is set — that is the log half of the arm's verification seam.
    # EMPTY FAKE_ARM_SAY MUST ANNOUNCE NOTHING: an unconditional printf would
    # emit the literal `CHAIN--arm`, which the verifier matches, so the fixture
    # would verify itself.
    ship = root / "ship-arm"
    ship.write_text(
        "#!/usr/bin/env bash\n"
        'printf "%s\\n" "$*" >> "${FAKE_ARM_LOG:?}"\n'
        "if [ -n \"${FAKE_ARM_SAY:-}\" ]; then\n"
        "  printf 'CHAIN-%s-arm dispatched from-main\\n' \"$FAKE_ARM_SAY\"\n"
        "fi\n"
        "exit 0\n")
    ship.chmod(0o755)

    reconcile = root / "reconcile"
    reconcile.write_text('#!/usr/bin/env bash\n'
                         'printf \'{"counts":{"GAP":0,"IN_FLIGHT":0}}\'\n')
    reconcile.chmod(0o755)

    swap = root / "swap"
    swap.write_text("#!/usr/bin/env bash\nexit 0\n")
    swap.chmod(0o755)

    # THE NOTIFY SEAM IS PINNED TOO. An un-pinned --apply --wake leg sends the
    # live shipper a message; the stub writes the body under tmp_path so the
    # module can assert no message was composed on a verified arm.
    notify = root / "notify-stub"
    notify.write_text(
        "#!/usr/bin/env bash\n"
        'mkdir -p "${FAKE_NOTIFY_DIR:?}"\n'
        'printf "%s\\n" "${OC_WATCH_NOTIFY_TIER:-?}" >> "${FAKE_NOTIFY_LOG:?}"\n'
        'printf "%s" "${OC_WATCH_NOTIFY_TEXT:-}" > "${FAKE_NOTIFY_DIR}/body.$$"\n'
        "exit 0\n")
    notify.chmod(0o755)
    notify_dir = root / "notify"
    notify_dir.mkdir()

    # A gh that answers "no run for this tip": no CI can have run on a commit in
    # a throwaway temp repo, and without the pin every leg makes a LIVE `gh run
    # list` call. A fixture is only as hermetic as its LEAST-pinned seam.
    gh = root / "gh-norun"
    gh.write_text("#!/usr/bin/env bash\n"
                  'case "${1:-}" in\n'
                  '  run) case "${2:-}" in list) printf \'[]\\n\'; exit 0 ;; esac ;;\n'
                  "esac\nexit 0\n")
    gh.chmod(0o755)

    env = {
        "OC_WATCH_SHIP": str(ship_verb),
        "OC_WATCH_RECONCILE": str(reconcile),
        "OC_WATCH_LEDGER": str(root / "ledger"),
        "OC_WATCH_DEPLOYED": str(root / "deployed.sha"),
        "OC_WATCH_FORK_REPO": str(repo),
        "OC_WATCH_TRUNK_REF": "refs/heads/dtrunk",
        "OC_WATCH_UNARMED_STAMP": str(root / "unarmed.stamp"),
        "OC_WATCH_FAIL_STAMP": str(root / "unarmed-fail.stamp"),
        "OC_WATCH_SHIP_BIN": str(ship),
        "OC_WATCH_ARM_LOG": str(root / "arm-dispatch.log"),
        "OC_WATCH_ARM_VERIFY_SECS": "2",
        "OC_WATCH_ARM_POLL_SECS": "1",
        "OC_WATCH_SWAP_LISTER": str(swap),
        "OC_WATCH_JOURNAL_DIR": str(root / "no-journal"),
        "OC_WATCH_FANOUT_STATE": str(root / "no-fanout.state"),
        "OC_WATCH_ORPHAN_STAMP": str(root / "fanout-orphan.stamp"),
        "OC_WATCH_GH": str(gh),
        "OC_WATCH_FORK_SLUG": "fixture/repo",
        "OC_WATCH_NOTIFY": str(notify),
        "FAKE_NOTIFY_LOG": str(root / "notify.log"),
        "FAKE_NOTIFY_DIR": str(notify_dir),
        "FAKE_ARM_LOG": str(arm_log),
        "FAKE_ARM_SAY": shas[-1][:8],
        "OC_TOOLS_NOLOG": "1",
    }

    return {"root": root, "env": env, "arm_log": arm_log,
            "stamp": root / "unarmed.stamp", "shas": shas,
            "notify_log": root / "notify.log"}


def _tick(rig, *, dead_stderr, extra_args=()):
    """Run one probe/apply wake tick; return (rc, stdout, stderr).

    ``dead_stderr`` hands the child the write end of a pipe whose read end is
    already closed — a real SIGPIPE, exactly like the killed cron trigger's pipe.
    """
    env = dict(os.environ)
    env.update(rig["env"])

    if dead_stderr:
        r, w = os.pipe()
        os.close(r)                       # the reader is gone BEFORE the fork
        p = subprocess.Popen(
            [str(TOOL), "--probe", "--apply", "--wake", *extra_args],
            stdout=subprocess.PIPE, stderr=w, env=env,
            start_new_session=True)
        os.close(w)
        try:
            out, _ = p.communicate(timeout=TICK_TIMEOUT)
        except subprocess.TimeoutExpired:
            p.kill()
            p.communicate()
            pytest.fail("the tool did not finish within %ss" % TICK_TIMEOUT)
        return p.returncode, out.decode(), ""

    p = subprocess.Popen(
        [str(TOOL), "--probe", "--apply", "--wake", *extra_args],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env,
        start_new_session=True)
    try:
        out, err = p.communicate(timeout=TICK_TIMEOUT)
    except subprocess.TimeoutExpired:
        p.kill()
        p.communicate()
        pytest.fail("the tool did not finish within %ss" % TICK_TIMEOUT)
    return p.returncode, out.decode(), err.decode()


def _dispatched(rig):
    return sum(1 for ln in rig["arm_log"].read_text().splitlines() if ln.strip())


# THE DISPATCH IS ASYNCHRONOUS BY DESIGN, SO THE LEG MUST WAIT FOR IT (factory
# #451). `ship_watch_arm_chain` launches the dispatcher as a DETACHED child
# (`( setsid env ... & )`) and returns after at most OC_WATCH_ARM_VERIFY_SECS —
# the `unverified` path returns 0 on purpose, because the dispatch is the act.
# Reading `arm.log` on the very next instruction is therefore a RACE against the
# child's first scheduling: on a loaded box it has not run yet and the file is
# legitimately empty. Measured 2026-12-30 on this box with the `ship-arm` stub
# made to sleep 3 s before its append (i.e. slower than the 2 s verify budget):
# `rc=0 dispatch_now=0 dispatch_after_wait=1 stamp=True`. A full SLOW battery at
# load ~19 reddened this leg with exactly that shape (`rc 0`, `want exactly 1
# dispatch, got 0: ''`), while the same test passed in isolation in 0.68 s.
#
# So every dispatch assertion POLLS with a bounded deadline instead of reading
# once — the bound is the module's own TICK_TIMEOUT.
DISPATCH_WAIT = 30.0


def _wait_dispatched(rig, timeout=DISPATCH_WAIT):
    """Poll until the detached dispatch lands, or the deadline expires."""
    deadline = time.monotonic() + timeout
    n = _dispatched(rig)
    while n == 0 and time.monotonic() < deadline:
        time.sleep(0.1)
        n = _dispatched(rig)
    return n


def test_a_bare_stderr_write_is_killed_by_this_fixture():
    """NON-VACUITY: the dead-pipe construct really does produce a SIGPIPE.

    Without this leg every assertion below could pass against a pipe that was
    still open, and the module would prove nothing. A bare write must be KILLED
    (rc -13), not merely fail.
    """
    r, w = os.pipe()
    os.close(r)
    p = subprocess.Popen(
        ["bash", "-c", "sleep 0.1; printf 'control\\n' >&2"],
        stdout=subprocess.DEVNULL, stderr=w, start_new_session=True)
    os.close(w)
    rc = p.wait(timeout=30)
    assert rc == -13, (
        "a bare write to >&2 through the fixture returned rc=%s, want -13 "
        "(SIGPIPE). The pipe was not dead, so every leg in this module would "
        "be vacuous." % rc)


def test_tick_on_a_dead_stderr_stamps_the_ration(rig):
    """THE DEFECT: the tick must survive its own diagnostic and stamp.

    Pre-fix this was rc 0, one dispatch, NO stamp — the shell died at
    ``auto-arm=verified`` one instruction before the write.
    """
    rc, out, _ = _tick(rig, dead_stderr=True)

    assert rc == 0, "rc=%s, want 0" % rc
    got = _wait_dispatched(rig)
    assert got == 1, (
        "want exactly 1 dispatch, got %d: %r"
        % (got, rig["arm_log"].read_text()))
    assert rig["stamp"].is_file() and rig["stamp"].read_text().strip(), (
        "the unarmed-delta stamp did NOT land: the tick died of SIGPIPE on its "
        "own diagnostic before the write (factory #439)")
    # THE STAMP IS `<epoch> <tip>` SINCE FACTORY #450. The epoch is still the
    # ration's clock (asserted here) and the tip is the key it is rationed FOR
    # (asserted in test_ship_watch_unarmed_ration.py). A bare epoch alone is the
    # pre-#450 shape: it rationed the HOST, not the delta.
    fields = rig["stamp"].read_text().split()
    assert len(fields) == 2, (
        "the stamp must carry `<epoch> <tip>`, got %r" % rig["stamp"].read_text())
    assert fields[0].isdigit(), (
        "the stamp's first field must be a unix epoch, got %r" % fields[0])
    assert fields[1] == rig["shas"][-1], (
        "the stamp's second field must be the tip it rationed, got %r want %r"
        % (fields[1], rig["shas"][-1]))


def test_second_tick_with_the_same_delta_mints_no_chain(rig):
    """THE RATION: tick N stamps, tick N+1 with the same delta dispatches nothing.

    This is the acceptance criterion of #439 — the stamp is only useful if the
    next tick READS it. Asserted after a dead-stderr tick 1, because that is the
    state the live cron is in when it runs out of time.
    """
    rc1, _, _ = _tick(rig, dead_stderr=True)
    assert rc1 == 0, "tick 1 rc=%s" % rc1
    after_one = _wait_dispatched(rig)
    assert after_one == 1, (
        "tick 1 must dispatch exactly once, got %d" % after_one)
    stamp_after_one = rig["stamp"].read_text().strip()

    rc2, out2, _ = _tick(rig, dead_stderr=True)

    assert rc2 == 0, "tick 2 rc=%s" % rc2
    # tick 2 is the RATIONED tick: it must mint NOTHING. A settle window is what
    # makes that claim non-vacuous — tick 1's dispatch is a detached child, so a
    # count read the instant tick 2 returns could still be racing tick 1's own
    # write, and "no new dispatch" would be asserting on an empty file twice.
    time.sleep(2.0)
    assert _dispatched(rig) == after_one, (
        "tick 2 MINTED A FRESH CHAIN for the same delta: %d dispatches, want %d"
        % (_dispatched(rig), after_one))
    assert out2 == "", (
        "tick 2 must be SILENT (the cron fires on non-empty stdout), got %r"
        % out2)
    assert rig["stamp"].read_text().strip() == stamp_after_one, (
        "tick 2 rewrote the stamp (%r -> %r); a rationed tick must not touch it"
        % (stamp_after_one, rig["stamp"].read_text().strip()))


def test_the_diagnostic_still_reaches_a_live_stderr(rig):
    """THE HELPER MUST NOT MUTE: a live stderr still gets the message.

    The other way to "pass" this module is to stop printing diagnostics at all.
    The verified-arm announcement is what the operator reads off the log.
    """
    rc, out, err = _tick(rig, dead_stderr=False)

    assert rc == 0, "rc=%s; stderr:\n%s" % (rc, err)
    assert "auto-arm=verified" in err, (
        "the verified-arm diagnostic no longer reaches stderr:\n%r" % err)
    assert out.strip() == "", (
        "a verified arm must leave stdout empty (the cron fires on it), got %r"
        % out)
    assert rig["stamp"].is_file(), "the stamp did not land on a live stderr"
