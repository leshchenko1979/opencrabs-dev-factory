"""factory #450 — the unarmed-delta ration must be keyed to the DELTA, not the host.

THE MEASURED DEFECT
    ``unarmed-delta.stamp`` was 11 bytes: ONE unix epoch and nothing else. The
    tool's own header promised "one wake per chain per WAKE_HOURS", but a stamp
    with no identity can only mean "one wake per HOST per WAKE_HOURS". Two
    consequences, both measured on the live host:

      * an arm dispatched for tip A silenced the alarm for tip B that landed an
        hour later — the newer delta was never reported, and its stamp was never
        rewritten;
      * a swap that shipped the delta cleared NOTHING, so the stamp outlived the
        delta it described (``grep -c 'rm -f "$stamp_file"'`` was 0 against
        ``rm -f "$fail_stamp"`` at 1) and the next real delta could be swallowed
        by a ration whose subject no longer existed.

    #439 and #450 are DIFFERENT mechanisms on the same file. #439: the stamp
    never LANDED (a SIGPIPE on a diagnostic killed the tick one instruction
    before the write; fixed by the ``ship_watch_emit`` helper, tested in
    ``test_ship_watch_dead_stderr.py``). #450: the stamp landed but KEYED
    nothing and CLEARED nothing.

WHAT IS PINNED HERE
    The stamp's shape (``<epoch> <tip>``), the window's predicate (only the SAME
    tip inside WAKE_HOURS is suppressed), the fail-open directions (an absent,
    garbage, or epoch-only stamp rations nothing), and the clear on the
    verified-GREEN swap path (``test_swap.py``, same commit).
"""

from __future__ import annotations

import os
import shutil
import subprocess
import time

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ship-watch")
TICK_TIMEOUT = 60

# A tip the fixture repo has never seen: the "different delta" half of every
# leg. A 40-hex string, so `rev-parse` cannot accidentally resolve it.
OTHER_TIP = "0123456789abcdef0123456789abcdef01234567"


def _git(cwd, *args):
    return subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@t",
         "-c", "commit.gpgsign=false", "-C", str(cwd), *args],
        capture_output=True, text=True, check=True)


@pytest.fixture
def rig(tmp_path):
    """A real fork + stub readers. Identical seams to the #439 module, minus the
    dead pipe: this module is about the RATION's predicate, not the write."""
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

    ship_verb = root / "ship-verb"
    ship_verb.write_text(
        "#!/usr/bin/env bash\n"
        "printf 'CHAIN\\tISSUE\\tSHA\\tPID\\tLAST\\tAT\\tVERDICT\\n'\n"
        "exit 0\n")
    ship_verb.chmod(0o755)

    arm_log = root / "arm.log"
    arm_log.write_text("")
    ship = root / "ship-arm"
    ship.write_text(
        "#!/usr/bin/env bash\n"
        'printf "%s\\n" "$*" >> "${FAKE_ARM_LOG:?}"\n'
        "exit 0\n")
    ship.chmod(0o755)

    reconcile = root / "reconcile"
    reconcile.write_text('#!/usr/bin/env bash\n'
                         'printf \'{"counts":{"GAP":0,"IN_FLIGHT":0}}\'\n')
    reconcile.chmod(0o755)

    swap = root / "swap"
    swap.write_text("#!/usr/bin/env bash\nexit 0\n")
    swap.chmod(0o755)

    notify = root / "notify-stub"
    notify.write_text("#!/usr/bin/env bash\n"
                      'mkdir -p "${FAKE_NOTIFY_DIR:?}"\n'
                      'printf "%s" "${OC_WATCH_NOTIFY_TEXT:-}" > "${FAKE_NOTIFY_DIR}/body.$$"\n'
                      "exit 0\n")
    notify.chmod(0o755)
    notify_dir = root / "notify"
    notify_dir.mkdir()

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
        "OC_WATCH_ARM_VERIFY_SECS": "0",
        "OC_WATCH_ARM_POLL_SECS": "1",
        "OC_WATCH_SWAP_LISTER": str(swap),
        "OC_WATCH_JOURNAL_DIR": str(root / "no-journal"),
        "OC_WATCH_FANOUT_STATE": str(root / "no-fanout.state"),
        "OC_WATCH_ORPHAN_STAMP": str(root / "fanout-orphan.stamp"),
        "OC_WATCH_GH": str(gh),
        "OC_WATCH_FORK_SLUG": "fixture/repo",
        "OC_WATCH_NOTIFY": str(notify),
        "FAKE_NOTIFY_DIR": str(notify_dir),
        "FAKE_ARM_LOG": str(arm_log),
        "OC_TOOLS_NOLOG": "1",
    }
    return {"root": root, "env": env, "stamp": root / "unarmed.stamp",
            "arm_log": arm_log, "shas": shas, "tip": shas[-1]}


def _probe(rig):
    env = dict(os.environ)
    env.update(rig["env"])
    p = subprocess.Popen([str(TOOL), "--probe"], stdout=subprocess.PIPE,
                         stderr=subprocess.PIPE, env=env, start_new_session=True)
    try:
        out, err = p.communicate(timeout=TICK_TIMEOUT)
    except subprocess.TimeoutExpired:
        p.kill()
        p.communicate()
        pytest.fail("the tool did not finish within %ss" % TICK_TIMEOUT)
    return p.returncode, out.decode(), err.decode()


def _apply(rig):
    env = dict(os.environ)
    env.update(rig["env"])
    p = subprocess.Popen([str(TOOL), "--probe", "--apply"],
                         stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                         env=env, start_new_session=True)
    try:
        out, err = p.communicate(timeout=TICK_TIMEOUT)
    except subprocess.TimeoutExpired:
        p.kill()
        p.communicate()
        pytest.fail("the tool did not finish within %ss" % TICK_TIMEOUT)
    return p.returncode, out.decode(), err.decode()


def _wait(secs=2.0):
    """A settle window. The arm's dispatch is a detached child, so a leg that
    reads a counter on the very next instruction races it (factory #451)."""
    time.sleep(secs)


# =============================================================================
# the stamp's SHAPE
# =============================================================================
def test_what_the_stamp_writes_is_the_epoch_and_the_tip(rig):
    """PRE-FIX RED: the stamp was one field, the epoch alone.

    The ration can only be keyed to a delta if the delta is IN the file. This leg
    is the shape the whole module stands on: with one field, no predicate over
    the file can tell tip A from tip B.
    """
    rc, out, err = _apply(rig)
    assert rc == 0, "rc=%s; stderr:\n%s" % (rc, err)
    fields = rig["stamp"].read_text().split()
    assert len(fields) == 2, (
        "the stamp must be `<epoch> <tip>`, got %r (a one-field stamp rations "
        "the host, not the delta — factory #450)"
        % rig["stamp"].read_text())
    assert fields[0].isdigit(), fields
    assert fields[1] == rig["tip"], (
        "the stamp must name the tip it rationed: %r, want %r"
        % (fields[1], rig["tip"]))
    assert "unarmed-delta=3" in out, out


# =============================================================================
# the window's PREDICATE — the defect, twice
# =============================================================================
def test_a_different_tip_inside_the_window_is_due(rig):
    """PRE-FIX RED — THE DEFECT IN ONE LINE.

    A stamp seconds old, for a tip that is NOT the current one. Pre-fix the
    epoch alone was inside WAKE_HOURS and the tick went silent: the newer delta
    was never reported and its stamp was never rewritten. The tip it was written
    for is gone, so the ration has no subject and the alarm is DUE.
    """
    now = int(time.time())
    rig["stamp"].write_text("%d %s\n" % (now, OTHER_TIP))

    rc, out, err = _probe(rig)
    assert rc == 0, "rc=%s; stderr:\n%s" % (rc, err)
    assert "unarmed-delta=3" in out, (
        "a fresh stamp written for an UNRELATED tip silenced this delta "
        "(stdout %r). That is the ration keyed to the host, not to the delta."
        % out)


def test_the_same_tip_inside_the_window_is_still_silent(rig):
    """THE CONTROL. Without it, "DUE" could be an arm that never rations at all.

    Same fresh epoch, but naming THIS tip: the window holds, the tick is silent.
    """
    now = int(time.time())
    rig["stamp"].write_text("%d %s\n" % (now, rig["tip"]))

    rc, out, err = _probe(rig)
    assert rc == 0, "rc=%s; stderr:\n%s" % (rc, err)
    assert out.strip() == "", (
        "the SAME tip inside WAKE_HOURS must be rationed (silent), got %r" % out)


def test_the_same_tip_after_the_window_speaks_again(rig):
    """THE WINDOW STILL EXPIRES, keyed or not. A keyed ration that never
    reopened would silence a delta forever — worse than the defect."""
    old = int(time.time()) - 7 * 3600
    rig["stamp"].write_text("%d %s\n" % (old, rig["tip"]))

    rc, out, err = _probe(rig)
    assert rc == 0, "rc=%s; stderr:\n%s" % (rc, err)
    assert "unarmed-delta=3" in out, (
        "an aged stamp for THIS tip must re-open the window, got %r" % out)


# `ids=` is not cosmetic: pytest derives a param id from the VALUE, and these
# bodies carry `int(time.time())`. pytest-xdist collects in each worker
# INDEPENDENTLY, so two workers started a second apart computed different ids
# and the whole battery aborted with "Different tests were collected between
# gw0 and gw2" (measured 2026-12-30, c35 batch). A module constant does not
# help — each worker imports the module itself. The ids below are literals, so
# the collected node ids are identical in every worker; the BODIES still use a
# live epoch, which is what the shapes under test are about.
_EPOCH = int(time.time())

@pytest.mark.parametrize("body,why", [
    ("", "no stamp at all"),
    ("not-a-timestamp\n", "garbage"),
    ("%d\n" % _EPOCH, "the pre-#450 epoch-only shape still on the live host"),
    ("%d \n" % _EPOCH, "an epoch with an empty tip field"),
    ("%d %s\n" % (_EPOCH, "deadbeef"), "a tip that is not 40 hex"),
], ids=["empty", "garbage", "epoch-only", "epoch-empty-tip", "non-hex-tip"])
def test_a_stamp_that_cannot_name_a_delta_rations_nothing(rig, body, why):
    """FAIL OPEN, in the one direction that matters: a stamp that cannot name
    the delta it rationed must not be read as "this tip, recently". Every one of
    these shapes pre-fix silenced the arm for a whole WAKE_HOURS window."""
    rig["stamp"].write_text(body)

    rc, out, err = _probe(rig)
    assert rc == 0, "%s: rc=%s; stderr:\n%s" % (why, rc, err)
    assert "unarmed-delta=3" in out, (
        "%s: must be DUE (fail open), got %r" % (why, out))


def test_the_legacy_epoch_only_stamp_does_not_silence_the_first_real_delta(rig):
    """THE LIVE-HOST MIGRATION, explicitly.

    The installed host carries an 11-byte epoch-only stamp written before this
    fix. It names no delta, so the first tick after the fix must SPEAK (and then
    rewrite the file in the keyed shape) rather than inherit a window it can no
    longer justify.
    """
    rig["stamp"].write_text("%d\n" % int(time.time()))

    rc, out, err = _probe(rig)
    assert rc == 0, "rc=%s; stderr:\n%s" % (rc, err)
    assert "unarmed-delta=3" in out, out
    rc2, _, err2 = _apply(rig)
    assert rc2 == 0, "rc2=%s; stderr:\n%s" % (rc2, err2)
    fields = rig["stamp"].read_text().split()
    assert len(fields) == 2 and fields[1] == rig["tip"], (
        "the apply tick must rewritè the legacy stamp in the keyed shape, got %r"
        % rig["stamp"].read_text())


def test_an_arm_stamps_the_tip_it_dispatched(rig):
    """THE ARM PATH WRITES THE SAME SHAPE, not only the notify fallback.

    The cron's `--apply --wake` composition takes the ARM branch, and a keyed
    reader with a one-field writer would re-arm the same tip on every tick: the
    twice-in-half-an-hour defect of factory #328, restored.
    """
    env = dict(os.environ)
    env.update(rig["env"])
    p = subprocess.Popen(
        [str(TOOL), "--probe", "--apply", "--wake"], stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, env=env, start_new_session=True)
    try:
        out, err = p.communicate(timeout=TICK_TIMEOUT)
    except subprocess.TimeoutExpired:
        p.kill()
        p.communicate()
        pytest.fail("the tool did not finish within %ss" % TICK_TIMEOUT)
    assert p.returncode == 0, "rc=%s; stderr:\n%s" % (p.returncode, err.decode())
    _wait(1.5)
    fields = rig["stamp"].read_text().split()
    assert len(fields) == 2, (
        "the ARM branch wrote a one-field stamp: %r" % rig["stamp"].read_text())
    assert fields[1] == rig["tip"], fields

    # ...and the next tick for the SAME tip is silent AND does not re-arm.
    n_before = len(rig["arm_log"].read_text().splitlines())
    rc2, out2, err2 = _probe(rig)
    assert rc2 == 0, "rc2=%s; stderr:\n%s" % (rc2, err2)
    assert out2.strip() == "", "tick 2 must be silent, got %r" % out2
    _wait(1.0)
    assert len(rig["arm_log"].read_text().splitlines()) == n_before, (
        "tick 2 re-armed the same tip: the keyed stamp did not hold the window")
