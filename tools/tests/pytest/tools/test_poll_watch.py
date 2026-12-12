"""`oc-poll` — the timer ends the WATCH, never the POLL (factory #382).

THE DEFECT
    A poller asked a fleet for answers and then had to *sit and read*, because
    the tool had no way to end its turn when the answers arrived. The two
    obvious shortcuts are both wrong and this file pins the difference:

    * a DEADLINE — a lane told "by 18:00" stops writing at 18:00, while
      ``answer`` keeps accepting and the poll keeps counting, so the poller
      measures its own nagging instead of the fleet. The tool therefore still
      has no ``closes_at``, no deadline and no ``close`` verb, and ``answer``
      still has NO time predicate;
    * a SHARED watcher path — two concurrent polls then wake each other's
      pollers, and a poller is told about a poll it never opened.

    What was added is a detached per-poll watcher whose state lives INSIDE the
    poll directory (``watch.json``), which fires on all-in or on its instant,
    writes a summary, and then keeps a DRAIN leg open so a post-timer answer
    still reaches the poller.

WHAT IS PINNED HERE
    * ``brief`` names NO instant, date, clock time or poller uuid — the owner's
      hard constraint, asserted rather than trusted, because a brief is text
      nobody re-reads before sending;
    * ``open`` refuses half the pair (``--until`` without ``--notify`` and the
      reverse): a flag with no predicate is the shape this tool refuses
      everywhere;
    * the legacy path is untouched — no ``watch.json``, no ``watch.log``, no
      ``watching:`` line — so a poll opened without the pair spawns no process;
    * ``status --json`` and ``summary`` report the SAME join as the prose
      ``status`` (a second rendering of a count is a second count to keep in
      sync, so it is asserted equal, not merely "valid JSON");
    * one real watcher leg, end to end: all-in ends the watch, the wake carries
      the summary PATH as ``--text`` and the session uuid as argv (never in a
      body), and the process is gone afterwards.

FIXTURE
    Every leg builds its own poll in ``tmp_path`` and runs the real tool. The
    send is STUBBED through ``OC_POLL_NOTIFY_BIN`` (a script that records its
    argv), so no leg can notify a live session — and a wake is assertable only
    because it is observable. ``OC_FANOUT_RUN_DIR`` points into ``tmp_path`` so
    no leg reads the box's real wave store.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import time

import pytest

import conftest as cf

POLL = cf.tool_path("oc-poll")
CONTRACT = cf.TOOLS_DIR / "docs" / "RC-CONTRACT.md"

A = "11111111-1111-4111-8111-111111111111"
B = "22222222-2222-4222-8222-222222222222"
S1 = "55555555-5555-4555-8555-555555555555"
S2 = "66666666-6666-4666-8666-666666666666"

HDR = ("# since=2026-11-01T00:00:00Z wave_open=2026-11-02T00:00:00Z"
       " tool=oc-roster-poll-targets")


@pytest.fixture
def poll(tmp_path, run_tool):
    """A poll factory plus a stub notify binary that records every argv."""
    bodies = tmp_path / "bodies"
    bodies.mkdir()
    (bodies / "a.md").write_text("body a\n")
    (bodies / "b.md").write_text("body b\n")

    stub = tmp_path / "bin" / "notify-stub"
    stub.parent.mkdir()
    log = tmp_path / "wakes.log"
    stub.write_text(
        "#!/usr/bin/env bash\n"
        "{ printf 'ARGV'; for a in \"$@\"; do printf ' [%s]' \"$a\"; done;"
        " printf '\\n'; } >> \"${STUB_LOG:?}\"\n"
        "exit 0\n")
    stub.chmod(0o755)

    env = {
        "OC_FANOUT_RUN_DIR": str(tmp_path / "run"),
        "OC_POLL_NOTIFY_BIN": str(stub),
        "STUB_LOG": str(log),
        "OC_POLL_WATCH_INTERVAL": "1",
        "OC_POLL_WAKE_FLOOR": "0",
    }
    (tmp_path / "run").mkdir()

    def _open(name, targets, extra=()):
        tfile = tmp_path / ("t-%s.txt" % name)
        tfile.write_text(HDR + "\n" + "\n".join(targets) + "\n")
        pdir = tmp_path / name
        res = run_tool([str(POLL), "open", str(pdir), "--targets", str(tfile),
                        *extra], timeout=60, env=env)
        return pdir, res

    return _open, bodies, env, log, tmp_path, run_tool


def _wake_log(log):
    return log.read_text() if log.exists() else ""


def test_brief_names_no_instant(poll):
    """The owner's hard constraint: a lane is never told when the poll closes.

    The poll HAS an instant in ``watch.json``; the brief must not leak it in any
    spelling — not the epoch, not a date, not a clock time, not the poller uuid.
    """
    make, _bodies, _env, _log, _tmp, run_tool = poll
    pdir, res = make("p", [A], ["--until", "1s", "--notify", S1, "--drain", "1s"])
    assert res.rc == 0, res.combined
    watch = json.loads((pdir / "watch.json").read_text())
    assert watch["until_epoch"] > 0, "fixture did not record an instant"

    res = run_tool([str(POLL), "brief", str(pdir)], timeout=60)
    assert res.rc == 0, res.combined
    out = res.out
    assert "answer required" in out
    # the receipt line `answer` actually prints is what the lane is told to look for
    assert "receipt: <uuid> sha256=<hex> bytes=<n>" in out
    assert str(pdir.resolve()) in out, "brief must name a runnable poll dir"
    # ... and NOTHING about time
    assert str(watch["until_epoch"]) not in out, "brief leaked the instant"
    assert str(watch["drain_until_epoch"]) not in out
    assert S1 not in out, "brief leaked the poller's session uuid"
    assert not re.search(r"\d{4}-\d{2}-\d{2}", out), "brief leaked a date"
    assert not re.search(r"(?<!\d)\d{1,2}:\d{2}(?!\d)", out), "brief leaked a clock time"


def test_brief_refuses_a_non_poll_directory(run_tool, tmp_path):
    res = run_tool([str(POLL), "brief", str(tmp_path / "nope")], timeout=60)
    assert res.rc == 2, res.combined


def test_open_refuses_half_the_pair(poll):
    """`--until` and `--notify` are one feature; each alone is refused."""
    make, _bodies, _env, _log, tmp, run_tool = poll
    pdir, res = make("half1", [A], ["--until", "60s"])
    assert res.rc == 2, res.combined
    assert "--notify" in res.combined
    assert not pdir.exists(), "a refused open must write nothing"

    pdir, res = make("half2", [A], ["--notify", S1])
    assert res.rc == 2, res.combined
    assert "--until" in res.combined

    pdir, res = make("half3", [A], ["--until", "60s", "--notify", S1, "--drain", "1h"])
    assert res.rc == 0, res.combined
    # the drain leg belongs to the watcher, so it is refused without one
    pdir2, res = make("half4", [A], ["--drain", "1h"])
    assert res.rc == 2, res.combined


def test_legacy_open_spawns_no_watcher(poll):
    """Without the pair the poll is BYTE-IDENTICAL to before: no watcher state."""
    make, _bodies, _env, _log, tmp, run_tool = poll
    pdir, res = make("legacy", [A])
    assert res.rc == 0, res.combined
    assert "opened: dir=" in res.out
    assert "watching:" not in res.out
    assert "wake:" not in res.out
    assert not (pdir / "watch.json").exists(), "legacy poll grew a watch.json"
    assert not (pdir / "watch.log").exists(), "legacy poll grew a watch.log"


def test_status_json_agrees_with_prose(poll):
    """Two renderings of one join must not drift: the counts are asserted EQUAL."""
    make, bodies, _env, _log, tmp, run_tool = poll
    pdir, res = make("sj", [A, B])
    assert res.rc == 0, res.combined
    (pdir / "wave-001.targets").write_text(A + "\n" + B + "\n")
    (pdir / "wave-001.sent").write_text(A + "\n")
    res = run_tool([str(POLL), "answer", str(pdir), A, str(bodies / "a.md")],
                      timeout=60)
    assert res.rc == 0, res.combined

    prose = run_tool([str(POLL), "status", str(pdir)], timeout=60)
    assert prose.rc == 0, prose.combined
    js = run_tool([str(POLL), "status", str(pdir), "--json"], timeout=60)
    assert js.rc == 0, js.combined
    doc = json.loads(js.out)

    for key in ("targeted", "delivered", "answered"):
        m = re.search(r"(?:^|\s)%s=(\d+)" % key, prose.out, re.M)
        assert m, prose.out
        assert doc["counts"][key] == int(m.group(1)), (key, doc, prose.out)
    assert doc["counts"] == {"targeted": 2, "delivered": 1, "answered": 1}
    assert doc["targeted_but_undelivered"] == [B]
    assert doc["delivered_but_unanswered"] == []
    # the same uuids the prose names, in the same order
    assert B in prose.out


def test_summary_marks_partial_and_names_the_fence(poll):
    make, bodies, _env, _log, tmp, run_tool = poll
    pdir, res = make("sum", [A, B])
    assert res.rc == 0, res.combined
    res = run_tool([str(POLL), "answer", str(pdir), A, str(bodies / "a.md")],
                      timeout=60)
    assert res.rc == 0, res.combined

    res = run_tool([str(POLL), "summary", str(pdir), "--json"], timeout=60)
    assert res.rc == 0, res.combined
    doc = json.loads(res.out)
    assert doc["counts"] == {"targeted": 2, "delivered": 0, "answered": 1}
    assert doc["partial"] is False, "partial is the caller's claim, not a guess"

    res = run_tool([str(POLL), "summary", str(pdir), "--json", "--partial",
                       "--write"], timeout=60)
    assert res.rc == 0, res.combined
    assert json.loads((pdir / "summary.json").read_text())["partial"] is True
    md = (pdir / "summary.md").read_text()
    assert "partial: true" in md
    # the summary itself says the poll is still open — the receipt of the law
    assert "still accepted and counted" in md


def test_watcher_fires_on_all_in_and_exits(poll):
    """END TO END: one real watcher, one real wake, no process left behind.

    The instant is 60s away, so nothing but the answered count can end this
    watcher. The body is asserted to be the summary PATH with the session uuid
    as its own argv element: an address in a body is a uuid a human can
    mis-copy into a reply.
    """
    make, bodies, _env, log, _tmp, run_tool = poll
    pdir, res = make("w", [A], ["--until", "60s", "--notify", S1, "--drain", "60s"])
    assert res.rc == 0, res.combined
    res = run_tool([str(POLL), "answer", str(pdir), A, str(bodies / "a.md")],
                      timeout=60)
    assert res.rc == 0, res.combined

    deadline = time.time() + 30
    while time.time() < deadline:
        if "|%s|all-in|0" % S1 in (pdir / "wake.log").read_text() \
                if (pdir / "wake.log").exists() else False:
            break
        time.sleep(0.2)
    wakes = (pdir / "wake.log").read_text() if (pdir / "wake.log").exists() else ""
    assert "|%s|all-in|0" % S1 in wakes, wakes

    doc = json.loads((pdir / "summary.json").read_text())
    assert doc["partial"] is False
    assert doc["counts"] == {"targeted": 1, "delivered": 0, "answered": 1}

    # ONE WAKE, ONE PATH — path as --text, uuid as argv, never in the body
    want = "[--text] [%s/summary.md] [%s]" % (pdir.resolve(), S1)
    assert want in _wake_log(log), _wake_log(log)

    # and the watcher is GONE: a timer that ended the watch must end the process
    gone = time.time() + 20
    while time.time() < gone:
        try:
            subprocess.run(["pgrep", "-f", "oc-poll watch %s" % pdir],
                           capture_output=True, check=True)
        except (subprocess.CalledProcessError, FileNotFoundError):
            return
        time.sleep(0.2)
    pytest.fail("watcher still running for %s" % pdir)


def test_contract_row_documents_the_watcher():
    """The register row is the printed contract: a doc that drops #382 drifts."""
    row = next((ln for ln in CONTRACT.read_text(encoding="utf-8").splitlines()
                if ln.startswith("| oc-poll ")), None)
    assert row, "oc-poll has no register row in RC-CONTRACT.md"
    for token in ("#382", "--until", "--notify", "watch.json", "brief",
                  "summary", "drain"):
        assert token in row, "RC-CONTRACT oc-poll row omits %s (#382)" % token
    # the OLD promise must survive the new verbs: no deadline, no close verb
    assert "closes_at" in row and "no deadline" in row
