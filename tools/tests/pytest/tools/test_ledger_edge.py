"""`oc-ledger` edge legs — the empty-events fixture, usage, and the
confirm/derive-by stub.

``run_selftest oc-ledger`` already proves the tool's own 418 cases, and it costs
296 s — the single most expensive section in the battery. These legs are the
BESPOKE ones that sit beside it, and they exist because the selftest's own
fixture is not the shape a lane's shell produces:

* The selftest's ledger already holds events; the real battery fixture starts
  from ``"events":[]``. A stamp that numbers from the wrong base writes ``n=0``
  into an empty log and every later reader that trusts ``n`` reads a row that
  cannot exist.
* ``stamp`` REFUSES an anonymous row (#19), so a fixture without an actor does
  not assert "stamp works" — it asserts rc 2 and reports green for it. The
  actor is therefore load-bearing, not decoration.

Nothing here runs the 296 s selftest: these are single-invocation legs against a
sandbox ledger, which is why the module is seconds rather than minutes.
"""

from __future__ import annotations

import json

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ledger")

def test_first_stamp_into_an_empty_ledger_is_n_1(ledger_sandbox, run_tool):
    """The bespoke fixture: an EMPTY events array, then one stamp -> n=1.

    Numbering from 0 would make the first row indistinguishable from "no row",
    which is the reading every consumer of ``n`` takes.
    """
    res = run_tool([str(TOOL), "stamp", "note", "battery edge"], timeout=180)
    assert res.rc == 0, "stamp rc=%s\n%s" % (res.rc, res.combined[-800:])

    ledger = json.loads(ledger_sandbox.ledger.read_text())
    events = ledger.get("events") or []
    assert events, "the stamp wrote no event into the ledger"
    assert events[-1]["n"] == 1, \
        ("the first stamp into an empty ledger is n=%r, want 1 (a 0 or a gap "
         "makes the row unreadable to every consumer of n)" % events[-1].get("n"))

def test_unknown_subcommand_is_usage_rc2(ledger_sandbox, run_tool):
    res = run_tool([str(TOOL), "frobnicate"], timeout=120)
    assert res.rc == 2, \
        "unknown subcommand: rc=%s, want 2 (usage)\n%s" % (
            res.rc, res.combined[-600:])

def test_stamp_refuses_an_anonymous_row(ledger_sandbox, run_tool):
    """#19: a stamp with no actor is rc 2, never a nameless row.

    This is asserted rather than assumed because it is what makes
    ``ledger_sandbox``'s fixed ``OC_ACTOR`` necessary: a fixture that dropped it
    would report green on a refusal.
    """
    # BOTH identities must be blank: the tool reads
    # `${OPENCRABS_SESSION_ID:-${OC_ACTOR:-}}`, so clearing one still leaves an
    # actor and the leg would assert a refusal it never provoked.
    res = run_tool([str(TOOL), "stamp", "note", "anonymous"],
                   timeout=120,
                   env={"OC_ACTOR": "", "OPENCRABS_SESSION_ID": ""})
    assert res.rc != 0, \
        ("an anonymous stamp was ACCEPTED (#19) — a row with no actor cannot be "
         "attributed:\n%s" % res.combined[-600:])

# ---------------------------------------------------------------------------
# #151 — the bump row names the TREE, not only the commit
# ---------------------------------------------------------------------------
def _mkrcpt(path, repo, extra_json=None):
    """A PASS receipt bound to ``repo``'s HEAD, plus any extra members."""
    import subprocess
    sha = subprocess.run(["git", "-C", str(repo), "rev-parse", "HEAD"],
                         capture_output=True, text=True, timeout=60,
                         check=True).stdout.strip()
    # `sync` dies rc 5 on a receipt older than 6 h, so the stamp has to be the
    # run's own instant — a fixed date would red every leg here for staleness
    # rather than for the marker under test.
    import time as _time
    now = _time.strftime("%Y-%m-%dT%H:%M:%SZ", _time.gmtime())
    doc = {"verdict": "PASS", "fail": 0, "pass": 499,
           "ts": now, "head_sha": sha,
           "run_id": "edge-run"}
    doc.update(extra_json or {})
    import json as _json
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(_json.dumps(doc) + "\n")

def _bump_row(ledger):
    doc = json.loads(ledger.read_text())
    rows = [e for e in doc["events"] if e.get("kind") == "skill-bump"]
    return (rows[-1].get("what") or "") if rows else ""

def _prepare_bump(sandbox, version):
    """Bump SKILL.md + CHANGELOG to ``version`` so ``sync`` can run."""
    (sandbox.skill / "SKILL.md").write_text(
        "name: fixture\nversion: %s\n---\n# fixture\n" % version)
    with open(sandbox.skill / "CHANGELOG.md", "a") as fh:
        fh.write("\n## v%s\nedge probe\n" % version)

def test_sync_row_marks_a_dirty_tree(ledger_sandbox, run_tool):
    """A receipt that graded UNCOMMITTED code must say so in the bump row.

    #151: ``head_sha`` names a commit. A receipt whose ``tree_dirty`` is true
    graded a tree that exists in NO commit, so the row may still quote the sha
    (that is the base it was built on) but must not imply the numbers came from
    it. Reverting the marker leaves the row claiming a clean tree — this leg
    reddens on exactly that.
    """
    rcpt = ledger_sandbox.skill / "tools" / "tests" / "battery-last.json"
    _mkrcpt(rcpt, ledger_sandbox.skill, {"tree_dirty": True})
    _prepare_bump(ledger_sandbox, "0.4.2")

    res = run_tool([str(TOOL), "sync", "--version", "0.4.2",
                    "--why", "dirty tree edge probe"], timeout=180)
    assert res.rc == 0, "sync rc=%s\n%s" % (res.rc, res.combined[-900:])
    row = _bump_row(ledger_sandbox.ledger)
    assert "tree dirty" in row, (
        "the bump row claims a clean tree for a receipt that graded uncommitted "
        "code (#151): %r" % row)
    assert "@ sha " in row, (
        "the dirty marker must ADD to the sha, not replace it: %r" % row)

def test_sync_row_leaves_a_clean_receipt_unmarked(ledger_sandbox, run_tool):
    """NEGATIVE CONTROL: a clean receipt must not be labelled dirty.

    Without this, a marker that fired on every receipt would satisfy the leg
    above and relabel the fleet's whole bump history.
    """
    rcpt = ledger_sandbox.skill / "tools" / "tests" / "battery-last.json"
    _mkrcpt(rcpt, ledger_sandbox.skill, {"tree_dirty": False})
    _prepare_bump(ledger_sandbox, "0.4.2")

    res = run_tool([str(TOOL), "sync", "--version", "0.4.2",
                    "--why", "clean tree edge probe"], timeout=180)
    assert res.rc == 0, "sync rc=%s\n%s" % (res.rc, res.combined[-900:])
    row = _bump_row(ledger_sandbox.ledger)
    assert "tree dirty" not in row, (
        "a clean receipt was labelled dirty (#151 negative control): %r" % row)

def test_sync_row_reads_a_pre_151_receipt_as_clean(ledger_sandbox, run_tool):
    """A receipt with NO ``tree_dirty`` key is the shape of every historical one.

    Reading an absent key as dirty would retroactively relabel a year of bump
    rows; reading it as clean is the status quo and is what this pins.
    """
    rcpt = ledger_sandbox.skill / "tools" / "tests" / "battery-last.json"
    _mkrcpt(rcpt, ledger_sandbox.skill)          # no tree_dirty at all
    _prepare_bump(ledger_sandbox, "0.4.2")

    res = run_tool([str(TOOL), "sync", "--version", "0.4.2",
                    "--why", "pre-151 receipt probe"], timeout=180)
    assert res.rc == 0, "sync rc=%s\n%s" % (res.rc, res.combined[-900:])
    row = _bump_row(ledger_sandbox.ledger)
    assert "tree dirty" not in row, (
        "an absent tree_dirty read as DIRTY — every pre-#151 receipt would be "
        "relabelled: %r" % row)

# ---------------------------------------------------------------------------
# 2026-12-26 — POSITION: check-version reads the FIRST `## v` heading
# ---------------------------------------------------------------------------
# The C8 gate in `sync` greps CHANGELOG.md for the entry's EXISTENCE
# (`grep -Eq "^## v$v"`). Nothing read WHERE the entry sits, so `## v0.4.425`
# inserted at line 25 — BELOW `## v0.4.424` — passed every field check, the law
# digest and the tag check, while a newest-first reader's `head` saw the
# PREVIOUS version. A newest-first record whose newest entry is not first is a
# record that lies to the reader who trusts its top.
#
# These legs are the ones the shell selftest cannot carry: they run against the
# REAL pytest fixture, whose CHANGELOG.md is `# fixture changelog\n` — ONE
# heading-less file in every other leg in this suite. That shape must keep
# passing (absence is unmeasurable, not a verdict), and it is the measured
# constraint the arms are written around.
def _cv_ready(sandbox):
    """Put the sandbox in a state where ONLY the changelog position varies.

    Everything else check-version reads is satisfied: the three ledger fields
    agree with SKILL.md (0.4.2), and the release is TAGGED at a commit whose
    SKILL.md says 0.4.2 — otherwise the MISSING-TAG branch (rc 1 too) would be
    the verdict these legs are measuring. The law digest has no baseline in a
    fresh fixture, which check-version discloses as a note, never a failure.
    """
    import subprocess
    doc = json.loads(sandbox.ledger.read_text())
    doc["current_skill_version"] = "0.4.2"
    doc.setdefault("meta", {})
    doc["meta"]["skill_version"] = "0.4.2"
    doc["meta"]["current_skill_version"] = "0.4.2"
    sandbox.ledger.write_text(json.dumps(doc))
    # commit first, THEN tag: the tag must point at a tree whose SKILL.md says
    # 0.4.2, or the TAG-MISMATCH branch (rc 1 as well) would be the verdict this
    # leg reads and it would measure the wrong gate.
    subprocess.run(["git", "-C", str(sandbox.skill), "add", "-A"],
                   capture_output=True, text=True, timeout=60)
    subprocess.run(["git", "-C", str(sandbox.skill), "commit", "-q", "-m",
                    "fixture at 0.4.2"], capture_output=True, text=True,
                   timeout=60)
    subprocess.run(["git", "-C", str(sandbox.skill), "tag", "-f", "v0.4.2"],
                   capture_output=True, text=True, timeout=60, check=True)


def test_check_version_accepts_a_heading_less_changelog(ledger_sandbox, run_tool):
    """ABSENCE STAYS SILENT — the measured constraint, pinned positively.

    ``ledger_sandbox`` writes ``# fixture changelog\\n``: no ``## v`` heading at
    all. There is no position to judge, so the check must disclose that it
    could not measure — and must NOT redden. Every other leg in this suite runs
    against exactly this file; a check that reddened here would fail the whole
    battery for a fixture's shape rather than for a defect.
    """
    _cv_ready(ledger_sandbox)
    res = run_tool([str(TOOL), "check-version"], timeout=120)
    assert res.rc == 0, (
        "check-version reddened on the fixture's heading-less CHANGELOG.md — "
        "absence is unmeasurable, not a verdict:\n%s" % res.combined[-800:])
    assert "note: CHANGELOG order check skipped" in res.combined, (
        "the skipped position check was not disclosed; silence reads as "
        "measured:\n%s" % res.combined[-600:])
    assert "ok: all fields agree at 0.4.2" in res.combined, (
        "the clean verdict is missing:\n%s" % res.combined[-600:])


def test_check_version_reddens_on_an_out_of_order_changelog(ledger_sandbox,
                                                            run_tool):
    """The 0.4.425 shape: the newest entry is NOT at the top -> rc 1.

    Discriminating on BOTH sides: the previous leg proves rc 0 with the same
    fixture and a heading at the top, this one proves rc 1 with an OLDER heading
    above it. Without the pair a check that always refused would pass here.
    """
    _cv_ready(ledger_sandbox)
    chg = ledger_sandbox.skill / "CHANGELOG.md"
    # the CURRENT version first -> clean control inside this leg
    chg.write_text("# fixture changelog\n## v0.4.2\ncurrent entry\n\n")
    ok = run_tool([str(TOOL), "check-version"], timeout=120)
    assert ok.rc == 0, (
        "a NEWEST-FIRST changelog was refused:\n%s" % ok.combined[-800:])

    # now the defect: an older heading inserted ABOVE the newest
    chg.write_text("# fixture changelog\n## v0.4.1\nan older entry\n\n"
                   "## v0.4.2\ncurrent entry\n\n")
    res = run_tool([str(TOOL), "check-version"], timeout=120)
    assert res.rc == 1, (
        "an out-of-order CHANGELOG passed rc=%s — the newest entry is below an "
        "older one, so a newest-first reader's head shows the previous "
        "version:\n%s" % (res.rc, res.combined[-800:]))
    assert "CHANGELOG-ORDER" in res.combined, (
        "the verdict names no discriminator:\n%s" % res.combined[-600:])
    # BOTH versions named, or the operator must guess which side is wrong
    assert "v0.4.1" in res.combined and "v0.4.2" in res.combined, (
        "the cause must name the heading it read AND what SKILL.md "
        "claims:\n%s" % res.combined[-600:])
    assert "ok: all fields agree" not in res.combined, (
        "an out-of-order changelog reported a clean verdict:\n%s"
        % res.combined[-600:])
    # NOT the other rc-1 branches: the tag is fine and no law moved
    assert "HALF-LANDED-BUMP" not in res.combined, (
        "an out-of-order changelog was blamed on the tag:\n%s"
        % res.combined[-600:])
    assert "UNBUMPED-LAW" not in res.combined, (
        "an out-of-order changelog was blamed on unbumped law:\n%s"
        % res.combined[-600:])


def test_check_version_changelog_order_remedy_is_reorder_not_resync(
        ledger_sandbox, run_tool):
    """The REMEDY must be one that CAN heal the state.

    A re-sync cannot fix position: its gate is an existence grep, so it re-runs
    the identical check and moves no line. Prescribing sync here would send the
    operator to a command that cannot heal the state — the defect the tag
    discriminator was split to avoid, one layer down.
    """
    _cv_ready(ledger_sandbox)
    (ledger_sandbox.skill / "CHANGELOG.md").write_text(
        "# fixture changelog\n## v0.4.1\nstale at top\n\n## v0.4.2\nnewest\n\n")
    res = run_tool([str(TOOL), "check-version"], timeout=120)
    assert res.rc == 1, "expected rc 1\n%s" % res.combined[-600:]
    assert "reorder CHANGELOG.md" in res.combined, (
        "the remedy does not say REORDER:\n%s" % res.combined[-600:])
    assert "MOVE the v0.4.2 entry block to the TOP" in res.combined, (
        "the remedy does not say WHICH block to move where:\n%s"
        % res.combined[-600:])
    assert "equal-version re-sync" not in res.combined, (
        "the remedy prescribes a re-sync, which CANNOT move a line:\n%s"
        % res.combined[-600:])
