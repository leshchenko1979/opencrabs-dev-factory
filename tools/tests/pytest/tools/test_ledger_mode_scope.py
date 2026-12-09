"""The RETIRED ``oc-ledger mode`` verb — the NEGATIVE contract (#358).

WHAT WAS HERE, AND WHY IT IS NEGATIVE NOW
    This module used to pin the ENFORCED declaration grammar and the
    ``--factory`` scope of ``mode`` (factory #220): four accepted values, an
    out-of-grammar token refused and named, a foreign factory's row never a
    candidate, an unattributable row named rather than dropped, an unscoped read
    refused.

    That verb is gone. v0.4.376 retired the MODE register on an owner order
    (2026-12-09 — the factory is STANDALONE, nothing is ever filed outside our
    own trackers, so there is no filing state to resolve) and v0.4.379 named the
    verb's removal as Toolsmith's. It survived as dead code that still RAN: the
    dispatcher answered, ``--verbs`` advertised it, and the usage line offered
    it, so a reader could not tell the register was retired from the tool.

    Deleting the arms with the verb would have deleted the only proof that the
    verb STAYS gone — the shape that comes back as "the register is live again"
    six months later, with nothing to redden. So every leg here is inverted: a
    verb that returns at all fails, and so does a verb that is dispatchable but
    unadvertised (or advertised but not dispatchable), because the two discovery
    surfaces are two statements of one fact.

WHAT SURVIVED THE VERB, AND IS STILL PINNED
    ``stamp --factory`` still WRITES the ``factory`` field on a row: the
    retirement removed the READER, not the provenance a row carries, and
    historical rows must not lose a field new rows stop emitting. The field is
    absent — not ``factory: ""`` — when the flag is omitted, over BOTH storage
    shapes (the legacy blob and the live JSONL record), because ``cmd_stamp``
    writes the field in two independent jq programs.

FIXTURE
    Every leg writes its own scratch ledger and points ``OC_LEDGER`` /
    ``OC_DEV_STATE`` at it. Nothing here can reach the live record: ``env_guard``
    redirects both vars first, and ``run_tool`` refuses a production path at
    launch.
"""

from __future__ import annotations

import itertools
import json

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ledger")

DEV = "opencrabs-dev"

# A row's ``by`` is deliberately the historical shape (both live MODE rows carry
# an identical one), so a leg can never pass by discriminating on it.
BY = "hq 0117dd29-0000-0000-0000-000000000000"

# One counter for the WHOLE module: ``scratch`` is session-scoped, so a
# per-fixture counter restarts at 0 in every test and hands the second leg the
# first leg's directory.
_SEQ = itertools.count()

_EMPTY = {
    "current_skill_version": "0.4.1",
    "meta": {"skill_version": "0.4.1"},
    "updated_at": "2026-01-01T00:00:00Z",
    "workers": [],
    "events": [],
}

def _row(n, t, what, factory=None):
    row = {"n": n, "t": t, "by": BY, "kind": "note", "what": what}
    if factory is not None:
        row["factory"] = factory
    return row

@pytest.fixture
def factory_ledger(scratch, env_guard, monkeypatch):
    """Factory: ``factory_ledger(events, jsonl=False)`` -> a Node.

    One scratch ledger per call, in its own directory so two legs can never read
    each other's rows. ``jsonl=True`` builds the RECORD shape the live profile
    runs (``events.jsonl`` + ``workers.json``) instead of the legacy single file:
    ``cmd_stamp`` has two write branches and only the JSONL one is live, so the
    round-trip leg has to cover it explicitly or a regression there ships green.
    """
    def _make(events, jsonl=False):
        root = scratch.path / "mode358" / ("m%d" % next(_SEQ))
        state = root / "state"
        skill = root / "skill"
        state.mkdir(parents=True, exist_ok=True)
        (skill / "tools" / "tests").mkdir(parents=True, exist_ok=True)
        (skill / "tools" / "tests" / ".keep").write_text("")

        if jsonl:
            ledger = state / "events.jsonl"
            # A JSONL record must carry at least one row: `ledger_ok` runs
            # `jq -e` over the stream, and `jq -e` on EMPTY input exits 4, so an
            # empty record reads as "unparseable" (rc 3) rather than as an empty
            # ledger.
            rows = list(events) or [{"n": 0, "t": "2026-01-01T00:00:00Z",
                                     "by": BY, "kind": "note", "what": "seed"}]
            ledger.write_text(
                "".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")
            workers = {"workers": [],
                       "current_skill_version": "0.4.1",
                       "meta": {"skill_version": "0.4.1"},
                       "updated_at": "2026-01-01T00:00:00Z"}
            (state / "workers.json").write_text(
                json.dumps(workers) + "\n", encoding="utf-8")
        else:
            ledger = state / "workers-ledger.json"
            doc = dict(_EMPTY)
            doc["events"] = list(events)
            ledger.write_text(json.dumps(doc) + "\n", encoding="utf-8")

        monkeypatch.setenv("OC_LEDGER", str(ledger))
        monkeypatch.setenv("OC_DEV_STATE", str(state))
        monkeypatch.setenv("OC_SKILL_DIR", str(skill))
        # Fast contention, as ledger_sandbox does: a failure in the lock/git
        # tail must cost ~1 s here, not the production budget.
        monkeypatch.setenv("OC_SHIP_AUDIT_CHAIN", "0")
        monkeypatch.setenv("OC_LEDGER_LOCK_WAIT", "1")
        monkeypatch.setenv("OC_LEDGER_PUSH_TIMEOUT", "1")
        monkeypatch.setenv("OC_LEDGER_PUSH_MIN", "1")
        monkeypatch.setenv("OC_LEDGER_GIT_TAIL_WAIT", "5")
        return cf.Node(root, state=state, skill=skill, ledger=ledger)

    return _make

def _events(node):
    """The event rows, from whichever storage shape the fixture built."""
    if node.ledger.name == "events.jsonl":
        return [json.loads(ln) for ln in
                node.ledger.read_text(encoding="utf-8").splitlines() if ln.strip()]
    return json.loads(node.ledger.read_text(encoding="utf-8")).get("events") or []

# =============================================================================
# (a) the verb is UNKNOWN — every spelling of the invocation
# =============================================================================
@pytest.mark.parametrize("argv", [
    ["mode"],
    ["mode", "--factory", DEV],
    ["mode", "--factory=" + DEV],
    ["mode", "--json", "--factory", DEV],
    ["mode", "--bogus"],
    ["mode", "-h"],
], ids=["bare", "scoped", "equals", "json", "unknown-flag", "help"])
def test_mode_verb_is_an_unknown_verb(factory_ledger, run_tool, argv):
    """A retired verb must be UNKNOWN, not merely undocumented.

    The pre-#358 tool answered ``--factory`` with a declaration (rc 0) and a bare
    invocation with a scope refusal (rc 2), which is why a caller could not tell
    the register was retired: the verb answered. ``-h`` is included because a
    help surface is a promise that the verb exists — a retired verb that still
    prints its own help is the most convincing possible lie about its status.
    """
    factory_ledger([_row(10, "2026-01-01T00:00:00Z",
                         "MODE: FORK-STANDING — dev row", DEV)])

    res = run_tool([str(TOOL)] + argv, timeout=120)

    assert res.rc == 2, (
        "`oc-ledger %s`: rc=%s, want 2 (unknown verb — the MODE register is "
        "retired, #358)\n%s" % (" ".join(argv), res.rc, res.combined[-800:]))
    assert res.out.strip() == "", (
        "`oc-ledger %s` printed on stdout (%r) — an unknown verb must print no "
        "answer at all" % (" ".join(argv), res.out.strip()))
    assert "unknown verb 'mode'" in res.err, (
        "the refusal does not name the verb as unknown: %r" % (res.err[-800:],))

# =============================================================================
# (b) neither discovery surface advertises it
# =============================================================================
def test_verbs_does_not_list_mode(factory_ledger, run_tool):
    """``--verbs`` is what a caller enumerates. A retired verb listed there is
    findable and therefore invocable — the same defect as an unregistered verb,
    arriving through the other end (#184)."""
    factory_ledger([])

    res = run_tool([str(TOOL), "--verbs"], timeout=120)
    assert res.rc == 0, "--verbs rc=%s\n%s" % (res.rc, res.combined[-400:])
    verbs = res.out.split()
    assert verbs, "--verbs printed nothing — the scan is not reading it"
    # positive control: the surface still lists real verbs, so an empty or
    # truncated answer cannot pass this leg by containing no `mode` either.
    assert "stamp" in verbs and "duplicates" in verbs, (
        "--verbs read %r — not the verb list, so `mode`'s absence proves "
        "nothing" % (verbs,))
    assert "mode" not in verbs, (
        "--verbs still advertises the retired `mode` verb (#358): %r" % (verbs,))

def test_help_usage_line_does_not_advertise_mode(factory_ledger, run_tool):
    """``--help`` is the surface an operator reads first. The usage line carried
    ``<…|duplicates|mode|workers|…>`` after the verb was retired."""
    factory_ledger([])

    res = run_tool([str(TOOL), "--help"], timeout=120)
    assert res.rc == 0, "--help rc=%s\n%s" % (res.rc, res.combined[-400:])
    assert "|duplicates|workers|" in res.out, (
        "the usage line no longer reads as expected, so this leg cannot tell "
        "what it is checking: %r" % (res.out[:400],))
    assert "|mode|" not in res.out, (
        "the --help usage line still advertises the retired `mode` verb "
        "(#358): %r" % (res.out[:400],))

# =============================================================================
# (c) `stamp --factory` SURVIVES the verb: the field is provenance, not a read
# =============================================================================
@pytest.mark.parametrize("jsonl", [False, True], ids=["legacy", "jsonl"])
@pytest.mark.parametrize("spelling", ["space", "equals"], ids=["space", "equals"])
def test_stamp_factory_still_writes_the_field(factory_ledger, run_tool,
                                              jsonl, spelling):
    """The retirement removed the READER, not the field.

    ``stamp`` writes ``factory`` in two independent jq programs (the JSONL
    append and the legacy ``atomic_jq`` rewrite) and parses the flag in two
    ``case`` arms; all four combinations are covered here, because a leg that
    drove only one of each would report green on a tool that silently stopped
    recording provenance on the live path.
    """
    node = factory_ledger([], jsonl=jsonl)
    argv = [str(TOOL), "stamp", "note"]
    if spelling == "equals":
        argv += ["--factory=" + DEV]
    else:
        argv += ["--factory", DEV]
    argv += ["MODE: FORK-STANDING — provenance probe"]

    res = run_tool(argv, timeout=180)
    assert res.rc == 0, "stamp rc=%s\n%s" % (res.rc, res.combined[-800:])

    rows = _events(node)
    assert rows, "the stamp wrote no event"
    assert rows[-1].get("factory") == DEV, (
        "the stamped row's factory is %r, want %r — `stamp --factory` stopped "
        "writing provenance that outlived the reader (#358)"
        % (rows[-1].get("factory"), DEV))

@pytest.mark.parametrize("jsonl", [False, True], ids=["legacy", "jsonl"])
def test_stamp_without_factory_writes_no_factory_key(factory_ledger, run_tool,
                                                     jsonl):
    """Absent, not empty. ``factory: ""`` would be a row that LOOKS attributed
    and is not, so a reader could not tell "never stamped" from "stamped with
    an empty one"."""
    node = factory_ledger([], jsonl=jsonl)

    res = run_tool([str(TOOL), "stamp", "note", "plain row"], timeout=180)
    assert res.rc == 0, "stamp rc=%s\n%s" % (res.rc, res.combined[-800:])

    rows = _events(node)
    assert rows, "the stamp wrote no event"
    assert "factory" not in rows[-1], (
        "a stamp WITHOUT --factory wrote factory=%r; the key must be ABSENT "
        "(row: %r)" % (rows[-1].get("factory"), rows[-1]))
