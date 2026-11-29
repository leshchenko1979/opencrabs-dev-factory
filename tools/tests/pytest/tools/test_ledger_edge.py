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
