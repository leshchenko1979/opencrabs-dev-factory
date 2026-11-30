"""`oc-ledger mode` — the ENFORCED declaration grammar and `--factory` scope
(factory #220).

THE DEFECT
    ``mode``'s declaration predicate was ``^MODE:[ ]+[A-Z][A-Z0-9_-]*`` — ANY
    uppercase token counted as a declaration. A row stamped by another factory
    reading ``MODE: FACTORY-PAUSED`` was therefore returned as the ruling with
    rc 0, and the consumer had no arm for that value: it read a pause as if it
    were a mode. The read was also UNSCOPED, so a foreign row won on recency
    alone. Both halves are the same defect: the verb answered a question the
    ledger did not answer.

WHAT IS PINNED HERE
    * the four-value grammar (``FORK-STANDING``, ``UPSTREAM-ON-REQUEST``,
      ``DEGRADED``, ``HIGH-TRUST``) is ENFORCED, not merely documented;
    * an out-of-grammar token in the requested scope is REFUSED with rc 1 and
      the row is NAMED (n + token) rather than dropped or returned;
    * a foreign factory's row is not a candidate;
    * a declaration row with NO factory field is not a candidate either — but it
      is NAMED on stderr, never silently excluded;
    * a bare ``mode`` is rc 2 and names ``--factory``;
    * ``stamp --factory`` round-trips, and a stamp WITHOUT it writes no
      ``factory`` key at all (not ``factory: ""``).

FIXTURE
    Every leg writes its own scratch ledger and points ``OC_LEDGER`` /
    ``OC_DEV_STATE`` at it. Nothing here can reach the live record: ``env_guard``
    redirects both vars first, and ``run_tool`` refuses a production path at
    launch. The legs run in LEGACY single-file mode, which is the reader path
    ``mode`` shares with the JSONL record (``ledger_load`` is the one reader for
    both), so a scope bug cannot hide behind the storage format.
"""

from __future__ import annotations

import itertools
import json

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ledger")

DEV = "opencrabs-dev"
FOREIGN = "other-factory"

# A row's ``by`` is deliberately IDENTICAL across factories in the historical
# record (both MODE rows carry the same ``by``), which is why `by` cannot
# discriminate a factory. The fixtures keep that shape where it matters.
BY = "hq 0117dd29-0000-0000-0000-000000000000"

# One counter for the WHOLE module: ``scratch`` is session-scoped, so a
# per-fixture counter restarts at 0 in every test and hands the second leg the
# first leg's directory — which is how two storage shapes come to coexist and
# `_jsonl_mode` answers for the wrong fixture.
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
def mode_ledger(scratch, env_guard, monkeypatch):
    """Factory: ``mode_ledger(events, jsonl=False)`` -> a Node.

    One scratch ledger per call, in its own directory so two legs can never read
    each other's rows. ``jsonl=True`` builds the RECORD shape the live profile
    runs (``events.jsonl`` + ``workers.json``) instead of the legacy single file:
    ``cmd_stamp`` has two write branches and only the JSONL one is live, so the
    round-trip leg has to cover it explicitly or a regression there ships green.
    """
    def _make(events, jsonl=False):
        root = scratch.path / "mode220" / ("m%d" % next(_SEQ))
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
            # ledger. The seed row is a non-MODE note, so it can never be
            # mistaken for a declaration.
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
# (a) a foreign factory's row is NOT a candidate, even when it is newer
# =============================================================================
def test_foreign_factory_row_does_not_win_on_recency(mode_ledger, run_tool):
    """The #220 headline: recency alone used to hand the ruling to a foreign row.

    The foreign row is deliberately NEWER (n=11 > n=10) AND out of grammar, so
    the leg fails in both directions if scoping is dropped: a regression returns
    either the foreign row or an rc-1 refusal naming it.
    """
    node = mode_ledger([
        _row(10, "2026-01-01T00:00:00Z", "MODE: FORK-STANDING — dev row", DEV),
        _row(11, "2026-02-01T00:00:00Z",
             "MODE: FACTORY-PAUSED — foreign row", FOREIGN),
    ])

    res = run_tool([str(TOOL), "mode", "--factory", DEV], timeout=120)

    assert res.rc == 0, (
        "mode --factory %s: rc=%s, want 0 (the dev row IS a valid declaration; "
        "the foreign row must not be a candidate)\n%s"
        % (DEV, res.rc, res.combined[-800:]))
    assert res.out.startswith("10\t"), (
        "mode returned %r, want the n=10 dev row — the n=11 row belongs to "
        "factory %r and must not answer a %r read"
        % (res.out.strip(), FOREIGN, DEV))
    assert "FORK-STANDING" in res.out, (
        "mode did not return FORK-STANDING: %r" % (res.out.strip(),))
    assert "FACTORY-PAUSED" not in res.combined, (
        "the foreign factory's token leaked into the answer: %r"
        % (res.combined[-800:],))


# =============================================================================
# (b) an out-of-grammar token IN THE REQUESTED SCOPE is refused, and NAMED
# =============================================================================
def test_out_of_grammar_token_in_scope_is_refused_and_named(mode_ledger, run_tool):
    """Pre-fix this returned ``FACTORY-PAUSED`` with rc 0 (the consumer had no
    arm for it). Now: rc 1, nothing on stdout, and the row is named with its n
    and its token on stderr — refused, not dropped, and not silently demoted to
    an older row.
    """
    node = mode_ledger([
        _row(70, "2026-01-01T00:00:00Z", "MODE: FORK-STANDING — older dev row", DEV),
        _row(77, "2026-11-20T06:54:20Z",
             "MODE: FACTORY-PAUSED — paused by the other factory", DEV),
    ])

    res = run_tool([str(TOOL), "mode", "--factory", DEV], timeout=120)

    assert res.rc == 1, (
        "mode --factory %s over an out-of-grammar row: rc=%s, want 1 (refused, "
        "fail closed)\n%s" % (DEV, res.rc, res.combined[-800:]))
    assert res.out.strip() == "", (
        "mode printed a declaration (%r) while refusing — an out-of-grammar "
        "token must never be returned as a ruling" % (res.out.strip(),))
    assert "n=77" in res.err, (
        "the refused row is not NAMED on stderr (want n=77): %r"
        % (res.err[-800:],))
    assert "FACTORY-PAUSED" in res.err, (
        "the refused token is not NAMED on stderr (want FACTORY-PAUSED): %r"
        % (res.err[-800:],))


# =============================================================================
# (c) the LEGACY values still read forward
# =============================================================================
@pytest.mark.parametrize("token", ["DEGRADED", "HIGH-TRUST"], ids=["DEGRADED", "HIGH-TRUST"])
def test_legacy_values_are_still_valid_declarations(mode_ledger, run_tool, token):
    """``DEGRADED`` and ``HIGH-TRUST`` predate the current two-value grammar and
    are read forward. Enforcing the grammar must not retroactively void them:
    a live row carries ``MODE: DEGRADED`` and dropping it would answer "no
    declaration" for a ledger that plainly has one.
    """
    node = mode_ledger([
        _row(5, "2026-01-01T00:00:00Z", "MODE: %s — legacy value" % token, DEV),
    ])

    res = run_tool([str(TOOL), "mode", "--factory", DEV], timeout=120)

    assert res.rc == 0, (
        "mode --factory %s over a %s row: rc=%s, want 0 (legacy values read "
        "forward)\n%s" % (DEV, token, res.rc, res.combined[-800:]))
    assert token in res.out, (
        "mode returned %r, want the %s row" % (res.out.strip(), token))


# =============================================================================
# (d) an UNSCOPED read is refused
# =============================================================================
def test_unscoped_mode_is_refused_and_names_the_flag(mode_ledger, run_tool):
    """The unscoped read IS the defect — it is how a foreign row won. There is
    no live caller of the verb in the tree, so refusing breaks nothing; and a
    refusal that does not name the flag is a dead end for the operator.
    """
    node = mode_ledger([
        _row(10, "2026-01-01T00:00:00Z", "MODE: FORK-STANDING — dev row", DEV),
    ])

    res = run_tool([str(TOOL), "mode"], timeout=120)

    assert res.rc == 2, (
        "bare `mode`: rc=%s, want 2 (usage — an unscoped read spans every "
        "factory)\n%s" % (res.rc, res.combined[-800:]))
    assert res.out.strip() == "", (
        "bare `mode` printed a declaration (%r) instead of refusing"
        % (res.out.strip(),))
    assert "--factory" in res.err, (
        "the refusal does not NAME --factory, so it cannot be acted on: %r"
        % (res.err[-800:],))


# =============================================================================
# (e) unattributable rows are NAMED, not dropped and not candidates
# =============================================================================
def test_unattributable_row_is_named_and_not_returned(mode_ledger, run_tool):
    """Historical rows carry NO factory field (both live MODE rows do, with an
    identical ``by``). They cannot be attributed to any scope, so they are
    neither candidates nor blockers — but silently excluding them would hide a
    restriction, so every one is named on stderr with its n.

    Here the fixture's ONLY declaration row is unattributable: the answer must be
    "no declaration" (rc 1) with the row named, never the row itself.
    """
    node = mode_ledger([
        _row(9802, "2026-09-20T00:44:14Z", "MODE: DEGRADED — historical row"),
    ])

    res = run_tool([str(TOOL), "mode", "--factory", DEV], timeout=120)

    assert res.rc == 1, (
        "mode --factory %s with only an unattributable row: rc=%s, want 1 "
        "(fail closed)\n%s" % (DEV, res.rc, res.combined[-800:]))
    assert res.out.strip() == "", (
        "the unattributable row was RETURNED as the ruling (%r) — it names no "
        "factory and cannot answer a scoped read" % (res.out.strip(),))
    assert "n=9802" in res.err, (
        "the unattributable row was silently DROPPED: stderr does not name "
        "n=9802\n%r" % (res.err[-800:],))


# =============================================================================
# (f) stamp --factory round-trips; a bare stamp writes NO factory key
# =============================================================================
@pytest.mark.parametrize("jsonl", [False, True], ids=["legacy", "jsonl"])
def test_stamp_factory_round_trips_into_a_scoped_mode(mode_ledger, run_tool, jsonl):
    """The write half of the contract. Without it, `mode --factory` can never be
    answered by a NEW row: every row would be unattributable forever.

    Run over BOTH storage shapes: ``cmd_stamp`` writes the field in two
    independent jq programs (the JSONL append and the legacy ``atomic_jq``
    rewrite), and the JSONL one is the LIVE branch. A leg that only ever drove
    the legacy branch would report green on a tool that never scoped a real row.
    """
    node = mode_ledger([], jsonl=jsonl)

    res = run_tool([str(TOOL), "stamp", "note", "--factory", DEV,
                    "MODE: FORK-STANDING — test"], timeout=180)
    assert res.rc == 0, "stamp rc=%s\n%s" % (res.rc, res.combined[-800:])

    rows = _events(node)
    assert rows, "the stamp wrote no event"
    assert rows[-1].get("factory") == DEV, (
        "the stamped row's factory is %r, want %r — `stamp --factory` did not "
        "write the field, so the row can never be scoped"
        % (rows[-1].get("factory"), DEV))

    got = run_tool([str(TOOL), "mode", "--factory", DEV], timeout=120)
    assert got.rc == 0, (
        "mode --factory %s after a --factory stamp: rc=%s, want 0\n%s"
        % (DEV, got.rc, got.combined[-800:]))
    assert "FORK-STANDING" in got.out, (
        "mode returned %r, want the stamped FORK-STANDING row" % (got.out.strip(),))


@pytest.mark.parametrize("jsonl", [False, True], ids=["legacy", "jsonl"])
def test_stamp_without_factory_writes_no_factory_key(mode_ledger, run_tool, jsonl):
    """Absent, not empty. ``factory: ""`` would be indistinguishable from a
    scoped row at the jq predicate's ``(.factory // "") == $fac`` test only by
    accident; the row must not carry the key at all so a reader can tell
    "never stamped with a factory" from "stamped with an empty one".
    """
    node = mode_ledger([], jsonl=jsonl)

    res = run_tool([str(TOOL), "stamp", "note", "plain row"], timeout=180)
    assert res.rc == 0, "stamp rc=%s\n%s" % (res.rc, res.combined[-800:])

    rows = _events(node)
    assert rows, "the stamp wrote no event"
    assert "factory" not in rows[-1], (
        "a stamp WITHOUT --factory wrote factory=%r; the key must be ABSENT, "
        "not empty (row: %r)" % (rows[-1].get("factory"), rows[-1]))

# =============================================================================
# (g) the --factory=VALUE spelling, and --json reporting the scope
# =============================================================================
def test_factory_equals_form_and_json_carry_the_scope(mode_ledger, run_tool):
    """``--factory=X`` is accepted for the read verb (the ``--flag=value``
    spelling is what an argv assembler produces), and ``--json`` reports the
    factory the ruling came from — a consumer that cannot see WHICH factory
    answered is back to guessing.
    """
    node = mode_ledger([
        _row(50, "2026-11-01T00:00:00Z", "MODE: FORK-STANDING — scoped", DEV),
    ])

    res = run_tool([str(TOOL), "mode", "--factory=" + DEV, "--json"], timeout=120)
    assert res.rc == 0, (
        "`mode --factory=%s --json`: rc=%s, want 0\n%s"
        % (DEV, res.rc, res.combined[-800:]))
    doc = json.loads(res.out)
    assert doc.get("n") == 50, "json n=%r, want 50" % (doc.get("n"),)
    assert doc.get("factory") == DEV, (
        "json factory=%r, want %r" % (doc.get("factory"), DEV))
    assert doc.get("value") == "FORK-STANDING", (
        "json value=%r, want FORK-STANDING" % (doc.get("value"),))

def test_stamp_factory_equals_form_writes_the_field(mode_ledger, run_tool):
    """``stamp --factory=X`` (the ``--flag=value`` arm) must write the field too.

    The two spellings are separate ``case`` arms in ``cmd_stamp``, so a leg that
    only drove the space form would leave the equals arm uncovered — and an argv
    assembler emits the equals form.
    """
    node = mode_ledger([], jsonl=True)

    res = run_tool([str(TOOL), "stamp", "note", "--factory=" + DEV,
                    "MODE: FORK-STANDING — equals form"], timeout=180)
    assert res.rc == 0, "stamp rc=%s\n%s" % (res.rc, res.combined[-800:])

    rows = _events(node)
    assert rows[-1].get("factory") == DEV, (
        "`stamp --factory=%s` wrote factory=%r — the equals arm did not carry "
        "the value" % (DEV, rows[-1].get("factory")))


def test_mode_factory_without_a_value_is_usage_rc2(mode_ledger, run_tool):
    """``--factory`` at end-of-argv is a usage error, not a silent unscoped read.

    Without this arm the flag would consume nothing and ``$factory`` would stay
    empty — i.e. a typo'd command would take the REFUSED path with a message
    about scope rather than about the missing value.
    """
    node = mode_ledger([
        _row(10, "2026-01-01T00:00:00Z", "MODE: FORK-STANDING — dev row", DEV),
    ])

    res = run_tool([str(TOOL), "mode", "--factory"], timeout=120)
    assert res.rc == 2, (
        "`mode --factory` (no value): rc=%s, want 2\n%s"
        % (res.rc, res.combined[-800:]))
    assert "--factory" in res.err, (
        "the usage error does not name --factory: %r" % (res.err[-600:],))
