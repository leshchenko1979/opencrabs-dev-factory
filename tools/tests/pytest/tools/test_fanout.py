"""`oc-fanout` + attribution (issue #24).

Two legs, and they answer different questions. GREEN asks *who contributed to
this build*, RED asks *who broke it* — and the failure that makes the pair worth
testing is that a GREEN run must never wake a lane twice, while a RED run must
never blame a lane that did not touch the broken file.

Four claims the shell section makes and this port keeps:

1. ``notified`` / ``skipped`` are SEPARATE counters. A dead uuid is a fact about
   the LANE (the transport refused it), so it must be skipped and journaled —
   never retried, never resurrected (#17 class).
2. Re-running the same ``--run`` is a NO-OP. ``fanout.state`` is the memory: a
   run that re-notifies on every sweep double-cards every lane, which is the
   TOCTOU the ``.lock`` file exists to prevent.
3. A RED run blames the CULPRIT — the session named in the commit that touched
   the annotated path — not every contributor in the range.
4. ``fanout`` with no ``--run`` is usage rc 2.

HERMETICITY is the whole difficulty here, and it is why this port passes a
session store instead of inheriting one. The fan-out resolves a commit trailer
to a LANE through ``OC_SESSIONS_DB``; with that unset it reads the LIVE ops
store, and the section then fails BOTH ways — it reddens on a box whose profile
differs, and it PASSES on a box whose DB happens to hold these fixture uuids.
The store is written per test into ``state_dir`` and passed INLINE on every
invocation, never exported: the fixture that wrote it is the only thing that
may delete it.
"""

from __future__ import annotations

import json
import sqlite3

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-fanout")

# The lane uuids the shell section uses. aaaa contributes to the GREEN build,
# bbbb is dead (the notify shim refuses it), cccc authors the RED culprit.
LANE_A = "aaaaaaaa-1111-2222-3333-444444444444"
LANE_B = "bbbbbbbb-1111-2222-3333-444444444444"
LANE_C = "cccccccc-1111-2222-3333-444444444444"
LANE_9 = "99999999-8888-7777-6666-555555555555"

GREEN_SHA = "c" * 40

@pytest.fixture
def fanout(scratch, state_dir):
    """A fan-out sandbox: session store, gh stub rules, attrib + notify shims.

    Returns a Node carrying every path a leg needs. Nothing here is exported —
    the legs pass each path inline, so the sandbox's lifetime is exactly the
    legs that use it (the shell leg made the same point about its own store).
    """
    sd = state_dir
    (sd / "tools").mkdir(parents=True, exist_ok=True)

    # -- the session store the child->lane resolver reads (#192) --------------
    # Built with python's own sqlite3 module, the same reader `lib/oc_sqlite`
    # falls back to: the box has the CLI today, but the fixture must not depend
    # on a host binary a lane may not have.
    sdb = sd / "sessions.db"
    con = sqlite3.connect(str(sdb))
    con.executescript("""
CREATE TABLE sessions (id TEXT PRIMARY KEY NOT NULL, title TEXT, model TEXT,
                       created_at INTEGER NOT NULL, parent_session_id TEXT);
INSERT INTO sessions VALUES ('%s','lane fixture A','m',0,NULL);
INSERT INTO sessions VALUES ('%s','lane fixture B','m',0,NULL);
INSERT INTO sessions VALUES ('%s','lane fixture C','m',0,NULL);
INSERT INTO sessions VALUES ('%s','lane fixture 9','m',0,NULL);
""" % (LANE_A, LANE_B, LANE_C, LANE_9))
    con.commit()
    con.close()

    # -- the deploy markers a fan-out reads ----------------------------------
    (sd / "deployed.sha").write_text(GREEN_SHA + "\n")
    (sd / "deployed.meta.json").write_text(json.dumps(
        {"prev_sha": "0" * 40, "features": "telegram"}))

    # -- oc-attrib shim: the contributors of the deployed range ---------------
    # Two sessions, one of them dead. Passed as OC_DEPLOY_ATTRIB, so the
    # fan-out's own call shape (`--repo ... --contributors --first-parent`) is
    # NOT asserted here — test_attrib.py owns that contract.
    attrib = sd / "tools" / "attrib-stub"
    attrib.write_text(
        "#!/usr/bin/env bash\n"
        "printf '%s\\t#77\\tabc1234\\n'\n"
        "printf '%s\\t#78\\tdef5678\\n'\n" % (LANE_A, LANE_B))
    attrib.chmod(0o755)

    # -- notify shim: records the call, refuses the dead lane (rc 2) ----------
    notify = sd / "notify"
    notify_log = sd / "notify.log"
    notify.write_text(
        "#!/usr/bin/env bash\n"
        "case \"$*\" in *%s*) exit 2 ;; esac\n"
        "printf '%%s\\n' \"$*\" >> '%s'\n"
        "exit 0\n" % (LANE_B, notify_log))
    notify.chmod(0o755)
    notify_log.write_text("")

    return cf.Node(sd, sdb=sdb, attrib=attrib, notify=notify,
                   notify_log=notify_log,
                   state=sd / "fanout.state",
                   journal_dir=sd / "oc-deploy" / "journal")

def _env(fanout, **extra):
    """The fan-out's env: every path inline, nothing inherited from the fleet."""
    env = {
        "OC_DEPLOY_ATTRIB": str(fanout.attrib),
        "OC_DEPLOY_NOTIFY": str(fanout.notify),
        "OC_SESSIONS_DB": str(fanout.sdb),
        # The RED leg's blame path walks a fixture repo; the GREEN leg never
        # touches the network because the gh stub answers both run reads.
        "OC_DEPLOY_NOFANOUT": "1",
        # A transient failure must not SLEEP inside a test (#623's budget).
        "OC_DEPLOY_NOTIFY_RETRY_BUDGET": "0",
    }
    env.update(extra)
    return env

def _gh(gh_stub, run_status, jobs, conclusion):
    """One stub serving both reads: the run, then its jobs list."""
    return gh_stub(rules=[
        ("actions/runs/%s/jobs" % run_status, json.dumps({"jobs": jobs}), 0),
        ("actions/runs/%s" % run_status,
         json.dumps({"status": "completed", "conclusion": conclusion}), 0),
    ])

def test_green_notifies_contributors_and_skips_the_dead_lane(fanout, gh_stub, run_tool):
    """GREEN: one notify per contributing session, the dead one SKIPPED.

    The counter split is the assertion: ``skipped=1`` must be a transport
    verdict, not a silent drop folded into ``notified``.
    """
    _gh(gh_stub, 222,
        [{"name": "ORDER gates (%s)" % GREEN_SHA, "conclusion": "success"},
         {"name": "Linux amd64 (%s, telegram)" % GREEN_SHA,
          "conclusion": "success"}],
        "success")
    res = run_tool([str(TOOL), "fanout", "--run", "222"],
                   timeout=180, env=_env(fanout))
    assert res.rc == 0, "GREEN fan-out rc=%s\n%s" % (res.rc, res.combined[-900:])
    assert "notified=1 skipped=1" in res.combined, \
        "GREEN counters wrong (want notified=1 skipped=1):\n%s" % res.combined[-900:]

    log = fanout.notify_log.read_text()
    assert LANE_A in log, "the live contributor was never woken:\n%s" % log
    assert LANE_B not in log, \
        "the dead uuid reached the shim — a refusal must not be logged as a send"

    state = json.loads(fanout.state.read_text())
    assert state["runs"]["222"], "fan-out state did not mark run 222"

    journalled = "".join(p.read_text() for p in fanout.journal_dir.glob("fanout-222-*.jsonl"))
    assert '"reason":"dead"' in journalled, \
        "the dead-lane skip was not journaled — the refusal left no evidence"

def test_rerun_is_a_noop(fanout, gh_stub, run_tool):
    """Idempotence: the SAME --run twice must not re-notify.

    ``fanout.state`` is the memory. Without it every sweep double-cards every
    lane — the failure the per-run lock exists to prevent, one layer down.
    """
    _gh(gh_stub, 222,
        [{"name": "Linux amd64 (%s, telegram)" % GREEN_SHA,
          "conclusion": "success"}],
        "success")
    first = run_tool([str(TOOL), "fanout", "--run", "222"],
                     timeout=180, env=_env(fanout))
    assert first.rc == 0, "first run rc=%s\n%s" % (first.rc, first.combined[-600:])
    sent_once = fanout.notify_log.read_text()

    second = run_tool([str(TOOL), "fanout", "--run", "222"],
                      timeout=180, env=_env(fanout))
    assert second.rc == 0, "rerun rc=%s\n%s" % (second.rc, second.combined[-600:])
    assert "reason=done" in second.combined, \
        "rerun did not report reason=done:\n%s" % second.combined[-600:]
    assert fanout.notify_log.read_text() == sent_once, \
        "the rerun SENT AGAIN — idempotence broken (state=%s)" % fanout.state

def test_fanout_without_run_is_usage_rc2(fanout, run_tool):
    res = run_tool([str(TOOL), "fanout"], timeout=120, env=_env(fanout))
    assert res.rc == 2, "fanout without --run: rc=%s, want 2 (usage)\n%s" % (
        res.rc, res.combined[-400:])

# =============================================================================
# RED leg — blame attribution
# =============================================================================
@pytest.fixture
def red_repo(scratch, git_repo):
    """A repo whose culprit commit carries LANE_C's trailer, plus the bare
    remote the fan-out fetches the run head from.

    Built on ``git_repo()`` with no name: ``name`` is only a readable label, and
    every call now gets its own directory (the session-scoped ``scratch`` used
    to make a fixed name a fixed, already-populated path).
    """
    bare = git_repo(bare=True)
    work = git_repo(files={"bad.txt": "l1\nl2\nv1\nl4\n"})
    work.git("push", "-q", str(bare), "HEAD")
    head = work.git("rev-parse", "HEAD").stdout.strip()

    # the culprit change: v1 -> v2 on the annotated line
    (work / "bad.txt").write_text("l1\nl2\nv2\nl4\n")
    work.git("add", "bad.txt")
    work.git("commit", "-q", "-m",
             "feat: culprit change\n\nSession-Id: %s" % LANE_C)
    work.git("push", "-q", str(bare), "HEAD")
    culprit = work.git("rev-parse", "HEAD").stdout.strip()
    assert culprit != head
    return cf.Node(work, bare=bare, head=culprit, base=head)

def test_red_blames_the_culprit(fanout, red_repo, gh_stub, run_tool):
    """RED: the annotated path is blamed on the commit that touched it.

    The run's jobs carry NO decodable sha (a RED build never builds one), so the
    only way to attribute is the annotation -> blame walk. ``cccccccc`` must be
    the notified lane, and the attribution must be journaled — a RED fan-out
    that notifies without recording WHY is unauditable.
    """
    (fanout / "red-head").write_text(red_repo.head + "\n")
    gh_stub(rules=[
        ("actions/runs/666/jobs",
         json.dumps({"jobs": [{"name": "Linux amd64 (build)",
                               "conclusion": "failure",
                               "check_run_url":
                                   "https://api.github.com/repos/x/y/check-runs/9001"}]}), 0),
        ("check-runs/9001/annotations",
         json.dumps([{"path": "bad.txt", "start_line": 3}]), 0),
        ("actions/runs/666",
         json.dumps({"status": "completed", "conclusion": "failure",
                     "head_sha": red_repo.head}), 0),
    ])
    res = run_tool([str(TOOL), "fanout", "--run", "666"], timeout=180,
                   cwd=red_repo, env=_env(
                       fanout,
                       OC_DEPLOY_REPO=str(red_repo),
                       OC_DEPLOY_REMOTE=str(red_repo.bare)))
    assert res.rc == 0, "RED fan-out rc=%s\n%s" % (res.rc, res.combined[-1200:])
    assert "notified=1 skipped=0 unowned=0" in res.combined, \
        "RED counters wrong:\n%s" % res.combined[-1200:]

    assert LANE_C in fanout.notify_log.read_text(), \
        "the culprit lane was never notified:\n%s" % fanout.notify_log.read_text()

    lines = [json.loads(l) for l in
             "".join(p.read_text() for p in
                     fanout.journal_dir.glob("fanout-666-*.jsonl")).splitlines()
             if l.strip()]
    attributed = [l for l in lines if l.get("step") == "attributed"]
    assert attributed, "no attributed line in the journal — the blame is unauditable"
    assert any(LANE_C in json.dumps(l) for l in attributed), \
        "the attributed line does not name the culprit: %r" % attributed

    state = json.loads(fanout.state.read_text())
    assert state["runs"]["666"]["notified"] == 1, \
        "RED fan-out state did not mark the notification: %r" % state["runs"]["666"]

# =============================================================================
# RED leg — issue #303: THREE arms, because two cannot separate the states
# =============================================================================
# The defect: a run whose workflow declared no `jobs:` key was created and failed
# immediately with ZERO jobs dispatched, and the zero-site fallback then grepped
# every Session-Id out of the whole commit range and mailed all of them (measured
# 2026-12-01 on runs 46719281843 / 46719414501 — seven lanes each, for a tree
# with no Rust change that never compiled).
#
# The issue as filed proposed branching on `.total_count`. That is one arm short:
# the pre-fix pipeline discarded `gh`'s stderr and captured no rc, so an
# UNREADABLE jobs list produced the SAME empty site list as a genuine zero-job
# run. A two-way branch cannot tell them apart, and would report a gh blip as
# "no code ran" — a false statement about the run, in the opposite direction.
#
# So the arms are:
#   A  read OK, 0 jobs   -> workflow-level failure; notify the HEAD COMMIT'S
#                           ACTOR only, never the range        token "workflow-level"
#   B  read OK, >0 jobs  -> annotations decide (UNCHANGED)      token "no-sites"
#   C  read FAILED       -> instrument fault; die 3, UNMARKED   token "jobs-unreadable"
#
# The acceptance test for A is the one that matters: a zero-job run must never
# produce a message naming a session that did not cause it.

@pytest.fixture
def zero_job_repo(scratch, git_repo):
    """A range whose OTHER lanes are loud, plus a head that names only LANE_C.

    The range deliberately carries LANE_A and LANE_B trailers on commits that
    have nothing to do with the head. If arm A ever sweeps the range again, those
    two names appear in the notify log and the test reddens — which is the whole
    point: a fix that notifies "somebody reasonable" is the bug wearing a hat.
    """
    bare = git_repo(bare=True)
    work = git_repo(files={"a.txt": "a1\n"})
    work.git("push", "-q", str(bare), "HEAD")

    (work / "b.txt").write_text("b1\n")
    work.git("add", "b.txt")
    work.git("commit", "-q", "-m",
             "feat: lane A work\n\nSession-Id: %s" % LANE_A)

    (work / "c.txt").write_text("c1\n")
    work.git("add", "c.txt")
    work.git("commit", "-q", "-m",
             "feat: lane B work\n\nSession-Id: %s" % LANE_B)

    # the actor: the push that produced the zero-job run
    (work / "d.txt").write_text("d1\n")
    work.git("add", "d.txt")
    work.git("commit", "-q", "-m",
             "ci: add workflow\n\nSession-Id: %s" % LANE_C)
    work.git("push", "-q", str(bare), "HEAD")
    head = work.git("rev-parse", "HEAD").stdout.strip()

    # a second head with NO trailer, for the no-actor arm
    (work / "e.txt").write_text("e1\n")
    work.git("add", "e.txt")
    work.git("commit", "-q", "-m", "ci: add workflow (untrailered)")
    work.git("push", "-q", str(bare), "HEAD")
    head_notrailer = work.git("rev-parse", "HEAD").stdout.strip()

    return cf.Node(work, bare=bare, head=head, head_notrailer=head_notrailer)


@pytest.fixture
def addr_notify(fanout):
    """A notify stub that keys on the ADDRESS, not on the whole argv.

    The shared ``fanout`` stub matches ``$*``, which carries ``--title/--text``
    too — and arm B's message QUOTES the range's Session-Id trailers, so a
    substring match on the argv answers "dead lane" for every recipient and the
    leg silently measures nothing (the same trap ``deploy-selftest.sh`` records
    for its own ``NOTIFY_LOG.addr``). This stub therefore reads the LAST
    argument — the uuid actually being addressed — logs it on its own stream,
    and refuses only LANE_B.
    """
    n = fanout / "notify-addr"
    log = fanout / "notify-addr.log"
    argv_log = fanout / "notify-addr.argv"
    n.write_text(
        "#!/usr/bin/env bash\n"
        "printf '%s\\n' \"$*\" >> '%s'\n"
        "for last; do :; done\n"
        "printf '%s\\n' \"$last\" >> '%s'\n"
        "[ \"$last\" = '%s' ] && exit 2\n"
        "exit 0\n" % ("%s", argv_log, "%s", log, LANE_B))
    n.chmod(0o755)
    log.write_text("")
    argv_log.write_text("")
    return cf.Node(n, log=log, argv=argv_log)


def _zero_job_env(fanout, repo, notify=None):
    extra = {"OC_DEPLOY_REPO": str(repo), "OC_DEPLOY_REMOTE": str(repo.bare)}
    if notify is not None:
        extra["OC_DEPLOY_NOTIFY"] = str(notify)
    return _env(fanout, **extra)


def _journal_rows(fanout, run):
    return [json.loads(l) for l in
            "".join(p.read_text() for p in
                    fanout.journal_dir.glob("fanout-%s-*.jsonl" % run)).splitlines()
            if l.strip()]


def test_red_zero_jobs_notifies_the_actor_and_no_range_lane(
        fanout, zero_job_repo, addr_notify, gh_stub, run_tool):
    """ARM A: 0 jobs read OK -> the head commit's actor, and NOTHING else.

    ``total_count: 0`` with an empty ``jobs`` array is exactly the live shape
    measured on 46719281843. The range carries LANE_A and LANE_B trailers; if
    either is addressed, the fix has re-committed the #303 defect.
    """
    gh_stub(rules=[
        ("actions/runs/3031/jobs", json.dumps({"total_count": 0, "jobs": []}), 0),
        ("actions/runs/3031",
         json.dumps({"status": "completed", "conclusion": "failure",
                     "head_sha": zero_job_repo.head}), 0),
    ])
    res = run_tool([str(TOOL), "fanout", "--run", "3031"], timeout=180,
                   env=_zero_job_env(fanout, zero_job_repo, addr_notify))
    assert res.rc == 0, "ARM A rc=%s (want 0)\n%s" % (res.rc, res.combined[-1500:])

    sent = addr_notify.log.read_text()
    assert LANE_C in sent, (
        "ARM A: the pushing session was never told its workflow is broken:\n%s" % sent)
    for innocent, label in ((LANE_A, "A"), (LANE_B, "B")):
        assert innocent not in sent, (
            "ARM A: lane %s was woken for a run that dispatched ZERO jobs — the "
            "#303 defect (a zero-job run must never name a session that did not "
            "cause it):\n%s" % (label, sent))

    rows = [r for r in _journal_rows(fanout, 3031) if r.get("step") == "attributed"]
    assert rows, "ARM A: no attributed line — the verdict is unauditable"
    row = rows[-1]
    assert row.get("fallback") == "workflow-level", (
        "ARM A: journal token is %r, want 'workflow-level' — a reader must be "
        "able to tell the three arms apart from the journal alone" % row.get("fallback"))
    assert row.get("jobs") == 0, "ARM A: journal does not record jobs=0: %r" % row
    assert row.get("actor") == LANE_C, (
        "ARM A: journal does not record the actor: %r" % row)

    state = json.loads(fanout.state.read_text())
    assert state["runs"]["3031"], (
        "ARM A: a zero-job run is a PERMANENT fact and must be marked done, or "
        "every poll re-strikes it forever (#42)")


def test_red_zero_jobs_without_actor_trailer_notifies_nobody(
        fanout, zero_job_repo, addr_notify, gh_stub, run_tool):
    """ARM A, no actor: no trailer on head -> NOBODY, and it says so.

    The honest option. There is no address derivable without sweeping the range,
    and sweeping is the defect; so the fact goes to the journal under its own
    token and onto the existing HUMAN-FLAG surface (stderr). This is also the
    negative control that stops "suppress everything" from passing arm A: the
    token and the HUMAN-FLAG must BOTH be present.
    """
    gh_stub(rules=[
        ("actions/runs/3032/jobs", json.dumps({"total_count": 0, "jobs": []}), 0),
        ("actions/runs/3032",
         json.dumps({"status": "completed", "conclusion": "failure",
                     "head_sha": zero_job_repo.head_notrailer}), 0),
    ])
    res = run_tool([str(TOOL), "fanout", "--run", "3032"], timeout=180,
                   env=_zero_job_env(fanout, zero_job_repo, addr_notify))
    assert res.rc == 0, "ARM A/no-actor rc=%s (want 0)\n%s" % (
        res.rc, res.combined[-1500:])
    assert addr_notify.log.read_text().strip() == "", (
        "ARM A/no-actor: a lane was notified although no address was derivable:\n%s"
        % addr_notify.log.read_text())

    rows = [r for r in _journal_rows(fanout, 3032) if r.get("step") == "attributed"]
    assert rows, "ARM A/no-actor: no attributed line"
    assert rows[-1].get("fallback") == "workflow-level-no-actor", (
        "ARM A/no-actor: token is %r, want 'workflow-level-no-actor'" %
        rows[-1].get("fallback"))
    assert "HUMAN-FLAG" in res.combined, (
        "ARM A/no-actor: the fact was not raised on the HUMAN-FLAG surface, so "
        "it is invisible to an operator:\n%s" % res.combined[-1200:])


def test_red_jobs_read_failure_is_an_instrument_fault_not_a_verdict(
        fanout, zero_job_repo, addr_notify, gh_stub, run_tool):
    """ARM C: an UNREADABLE jobs list says nothing about the run.

    This is the arm a `.total_count` branch cannot reach: `gh` exits 1, so there
    is no payload and no total_count at all. It must die 3, notify nobody, and
    leave the run UNMARKED so the next scan retries — never be reported as
    "workflow-level failure, no code ran".
    """
    gh_stub(rules=[
        ("actions/runs/3033/jobs", "HTTP 500: Server Error", 1),
        ("actions/runs/3033",
         json.dumps({"status": "completed", "conclusion": "failure",
                     "head_sha": zero_job_repo.head}), 0),
    ])
    res = run_tool([str(TOOL), "fanout", "--run", "3033"], timeout=180,
                   env=_zero_job_env(fanout, zero_job_repo, addr_notify))
    assert res.rc == 3, (
        "ARM C: rc=%s, want 3 (an unreadable jobs list is an instrument fault, "
        "not a verdict on the run)\n%s" % (res.rc, res.combined[-1500:]))
    assert addr_notify.log.read_text().strip() == "", (
        "ARM C: a lane was mailed off a jobs list that could not be READ:\n%s"
        % addr_notify.log.read_text())
    assert "workflow-level" not in res.combined, (
        "ARM C: a read failure was reported as a zero-job run — the exact "
        "inversion this arm exists to prevent:\n%s" % res.combined[-1200:])

    rows = [r for r in _journal_rows(fanout, 3033) if r.get("step") == "attributed"]
    assert rows and rows[-1].get("fallback") == "jobs-unreadable", (
        "ARM C: journal token is not 'jobs-unreadable': %r" % rows)

    state = fanout.state.read_text() if fanout.state.exists() else ""
    assert '"3033"' not in state, (
        "ARM C: the run was MARKED despite the read failing — the next scan will "
        "not retry it, converting a gh blip into a permanent loss of attribution: %s"
        % state)


def test_red_jobs_read_but_unparseable_is_also_an_instrument_fault(
        fanout, zero_job_repo, addr_notify, gh_stub, run_tool):
    """ARM C, second cause: rc 0 but a payload carrying NEITHER total_count NOR
    a jobs array.

    Without this, the arm-C predicate could be written as `jobs_rc != 0` alone and
    a jq-parseable-but-empty answer would fall through to arm B — reporting an
    uninterpretable payload as "code failed, no annotations".
    """
    gh_stub(rules=[
        ("actions/runs/3034/jobs", '{"message": "Not Found"}', 0),
        ("actions/runs/3034",
         json.dumps({"status": "completed", "conclusion": "failure",
                     "head_sha": zero_job_repo.head}), 0),
    ])
    res = run_tool([str(TOOL), "fanout", "--run", "3034"], timeout=180,
                   env=_zero_job_env(fanout, zero_job_repo, addr_notify))
    assert res.rc == 3, (
        "ARM C/unparseable: rc=%s, want 3 — a payload with no total_count and no "
        "jobs array is NOT 'zero jobs'\n%s" % (res.rc, res.combined[-1500:]))
    assert addr_notify.log.read_text().strip() == "", (
        "ARM C/unparseable: a lane was notified off an uninterpretable payload")
    rows = [r for r in _journal_rows(fanout, 3034) if r.get("step") == "attributed"]
    assert rows and rows[-1].get("fallback") == "jobs-unreadable", (
        "ARM C/unparseable: token is not 'jobs-unreadable': %r" % rows)


def test_red_nonzero_jobs_without_annotations_still_human_flags(
        fanout, zero_job_repo, addr_notify, gh_stub, run_tool):
    """ARM B: jobs WERE dispatched, no parseable annotation -> UNCHANGED.

    This is the behaviour #303 must not narrow. The range sweep and HUMAN-FLAG
    survive exactly as they were, and the journal token stays ``no-sites`` — the
    discriminator that proves arm A did not swallow arm B.
    """
    gh_stub(rules=[
        ("actions/runs/3035/jobs",
         json.dumps({"total_count": 2, "jobs": [
             {"name": "Linux amd64 (build)", "conclusion": "failure",
              "check_run_url":
                  "https://api.github.com/repos/x/y/check-runs/9301"}]}), 0),
        ("check-runs/9301/annotations", "[]", 0),
        ("actions/runs/3035",
         json.dumps({"status": "completed", "conclusion": "failure",
                     "head_sha": zero_job_repo.head}), 0),
    ])
    res = run_tool([str(TOOL), "fanout", "--run", "3035"], timeout=180,
                   env=_zero_job_env(fanout, zero_job_repo, addr_notify))
    assert res.rc == 0, "ARM B rc=%s (want 0)\n%s" % (res.rc, res.combined[-1500:])

    sent = addr_notify.log.read_text()
    assert LANE_A in sent, (
        "ARM B: the range sweep stopped reaching a range lane — #303 must not "
        "narrow the existing HUMAN-FLAG behaviour:\n%s" % sent)
    # HUMAN-FLAG lives in the message TEXT, not the address, so it is read from
    # the tool's own output/argv — asserting it on the address stream would be
    # asserting on prose that stream never carries (the #192 trap).
    assert "HUMAN-FLAG" in addr_notify.argv.read_text(), (
        "ARM B: the HUMAN-FLAG stamp is gone from the message:\n%s"
        % addr_notify.argv.read_text())

    rows = [r for r in _journal_rows(fanout, 3035) if r.get("step") == "attributed"]
    assert rows, "ARM B: no attributed line"
    assert rows[-1].get("fallback") == "no-sites", (
        "ARM B: token is %r, want 'no-sites' (arm A must not swallow arm B)" %
        rows[-1].get("fallback"))

