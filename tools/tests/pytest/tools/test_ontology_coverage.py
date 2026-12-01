"""oc-ontology-coverage — the ship ontology's document-to-code coverage check.

The instrument answers one question: does every term the ontology defines exist as
code? Its own worst failure mode is the one every scanner has — a checker that
cannot fire reports a perfect score. So these tests carry the two controls that
matter, and they are the load-bearing half:

  POSITIVE  the live contract passes --audit-terms with rc 0 once every term is
            emitted (today: it must FAIL, because unlanded phases leave gaps; the
            test asserts the *mechanism*, not today's verdict)

  NEGATIVE  a contract with an anchor pointing at a string that is not in the file
            MUST report MISSING. If this arm ever passes, the tool is measuring
            nothing.

  NEGATIVE  a term the document's own diagrams name but the contract lacks MUST be
            reported by --audit-terms. This is the arm that caught a REAL defect:
            the state machine carried a `LANDED` node under `Subject: Manifest`
            while §I6 states `LANDED` is never a manifest state.

  NEGATIVE  strict-by-default: a DEFINED-but-unemitted term must exit 1 unless
            --allow-scheduled is passed. A check that tolerates an unimplemented
            term cannot distinguish "implemented" from "documented".
"""

from __future__ import annotations

import json
import subprocess
import sys

import pytest

import conftest as cf

TOOL = cf.TOOLS_DIR / "instruments" / "oc-ontology-coverage"

# ``reports/`` IS versioned (git ls-tree shows it), but this particular document
# was never committed, so no checkout has it. A test that cannot pass in ANY
# checkout is not a test -- skip the live-doc legs when the document is absent
# instead of dying on an empty stdout (#285). The negative controls below build
# their own doc in ``tmp_path`` and therefore ALWAYS run.
LIVE_DOC = cf.REPO_ROOT / "reports" / "ship-ontology-20261130.md"
needs_live_doc = pytest.mark.skipif(
    not LIVE_DOC.is_file(),
    reason=f"live ontology document absent ({LIVE_DOC}); never committed (#285)",
)


def run(*args, cwd=None):
    return subprocess.run(
        [sys.executable, str(TOOL), *args],
        capture_output=True, text=True, cwd=str(cwd or cf.REPO_ROOT), timeout=180,
    )


# --- the tool exists and is executable ---------------------------------------

def test_instrument_present():
    assert TOOL.is_file(), f"instrument absent: {TOOL}"


def test_help_works():
    r = run("--help")
    assert r.returncode == 0, r.stderr
    assert "coverage" in r.stdout.lower()


# --- JSON shape -------------------------------------------------------------

def test_json_reports_every_contract_term():
    r = run("--json")
    # rc may be 0 or 1 depending on phase progress; the SHAPE is what is asserted.
    assert r.returncode in (0, 1), r.stderr
    data = json.loads(r.stdout)
    for key in ("rows", "missing", "unexplained", "scheduled_gaps", "audit"):
        assert key in data, f"missing key: {key}"
    assert len(data["rows"]) >= 20, "contract lost terms"
    for row in data["rows"]:
        for key in ("term", "kind", "defined", "emitted"):
            assert key in row


# --- NEGATIVE CONTROL 1: a broken anchor must read MISSING -------------------

def test_broken_anchor_reads_missing(tmp_path):
    """Copy the instrument, point ONE anchor at a string no file contains, and the
    term must be reported MISSING. Without this arm a green run proves nothing."""
    src = TOOL.read_text()
    broken = src.replace(
        'r"KINDS=.*\\bmanifest\\b"',
        'r"THIS_STRING_IS_NOT_IN_ANY_FILE_XYZ123"',
        1,
    )
    assert broken != src, "fixture could not neuter the anchor — test is not armed"
    clone = tmp_path / "oc-ontology-coverage"
    clone.write_text(broken)
    clone.chmod(0o755)
    r = subprocess.run([sys.executable, str(clone), "--json"],
                       capture_output=True, text=True, timeout=180)
    data = json.loads(r.stdout)
    assert "Manifest" in data["missing"], (
        "NEGATIVE CONTROL FAILED: a neutered anchor still reported DEFINED — "
        "the tool is not reading the file"
    )
    assert r.returncode == 1


# --- NEGATIVE CONTROL 2: a doc-only term must be flagged --------------------

def test_doc_term_absent_from_contract_is_flagged(tmp_path):
    """A term the document's state machine names but the contract lacks MUST be
    reported. This is the arm that found the LANDED/§I6 contradiction."""
    doc = tmp_path / "doc.md"
    doc.write_text(
        "```mermaid\nstateDiagram-v2\n"
        "    [*] --> OPENED\n"
        "    OPENED --> INVENTED_STATE\n"
        "```\n\n"
        "| **Manifest** | id | 1 | born | OPENED |\n",
        encoding="utf-8",
    )
    r = subprocess.run(
        [sys.executable, str(TOOL), "--audit-terms", "--json", "--doc", str(doc)],
        capture_output=True, text=True, cwd=str(cf.REPO_ROOT), timeout=180,
    )
    data = json.loads(r.stdout)
    joined = "\n".join(data["audit"])
    assert "INVENTED_STATE" in joined, (
        f"NEGATIVE CONTROL FAILED: an invented diagram term was not flagged.\naudit={joined}"
    )


# --- NEGATIVE CONTROL 3: strict by default ----------------------------------

def test_defined_but_unemitted_fails_by_default():
    """A term DEFINED but with no producer is NOT implemented. The default run must
    exit 1 while any such gap exists; --allow-scheduled is the only downgrade."""
    strict = run("--json")
    data = json.loads(strict.stdout)
    if data["scheduled_gaps"] or data["unexplained"]:
        assert strict.returncode == 1, (
            "strict run exited 0 with unemitted terms — the check tolerates "
            "unimplemented vocabulary"
        )
    else:
        assert strict.returncode == 0, "no gaps reported but rc != 0"


@needs_live_doc
def test_allow_scheduled_downgrades_to_zero():
    r = run("--audit-terms", "--allow-scheduled", "--json")
    data = json.loads(r.stdout)
    assert r.returncode == 0, (
        f"--allow-scheduled should pass when only scheduled gaps remain: "
        f"missing={data['missing']} unexplained={data['unexplained']} audit={data['audit']}"
    )


# --- the real document and contract must agree ------------------------------

@needs_live_doc
def test_live_doc_audit_is_clean():
    """The doc, its diagrams and the contract must agree TODAY. This is a real
    assertion, not a placeholder: it went red on the LANDED/§I6 contradiction."""
    r = run("--audit-terms", "--allow-scheduled", "--json")
    data = json.loads(r.stdout)
    assert data["audit"] == [], (
        "document and contract disagree:\n  " + "\n  ".join(data["audit"])
    )

# --- NEGATIVE CONTROL 4: a REMOVED producer is caught ------------------------
#
# The three controls above all add something invented. This one does the
# opposite and is the shape the goal actually depends on: the contract claims a
# producer that the producing file does NOT carry. It is the exact mutation that
# was run by hand on 2026-12-01 to prove `COVERED`'s new anchor was load-bearing
# — strip the `'--state', 'COVERED'` argument out of oc-ship-reconcile and the
# term must fall from EMITTED to a gap. If this arm passes with the anchor
# broken, "EMITTED: N/21" is a number the tool cannot justify.

def test_emitted_anchor_can_fail(tmp_path):
    """A contract row whose emitted_by names text absent from the producer MUST
    read as not-emitted, and the run must not exit 0 on it."""
    tool_src = TOOL.read_text()
    # Point COVERED's producer anchor at a string no file carries. The tool is
    # copied and patched rather than the contract being injectable: there is no
    # --contract flag, and inventing one just to test would be testing the flag.
    needle = """r\"'--state', 'COVERED'\""""
    assert needle in tool_src, (
        "anchor text changed — this control is now aimed at nothing; retarget it"
    )
    # NB: the replacement must be a CLOSED python string literal — an earlier
    # version of this test left a trailing backslash inside a raw string, so the
    # patched tool died with a SyntaxError and the arm failed for the wrong
    # reason. Asserting on stderr below is what makes that class visible.
    patched = tool_src.replace(
        needle, 'r"THIS_STRING_IS_IN_NO_FILE_ANYWHERE"', 1)
    fake = tmp_path / "oc-ontology-coverage"
    fake.write_text(patched)
    fake.chmod(0o755)
    r = subprocess.run([sys.executable, str(fake), "--json"],
                       capture_output=True, text=True,
                       cwd=str(cf.REPO_ROOT), timeout=180)
    assert r.stdout.strip(), (
        "the patched instrument produced no stdout — it did not RUN, so this "
        f"control proves nothing. stderr={r.stderr[-400:]}"
    )
    data = json.loads(r.stdout)
    row = next(x for x in data["rows"] if x["term"] == "COVERED")
    assert row["emitted"] is False, (
        "NEGATIVE CONTROL FAILED: a producer anchor pointing at text that exists "
        f"nowhere still reported EMITTED — the check is not reading the file. row={row}"
    )
    assert r.returncode == 1, (
        f"a not-emitted term must fail the strict run, got rc={r.returncode}"
    )


# The defect this arm exists for, measured 2026-12-01: FAILED_TRUNK_RED and
# TrunkVerdict carried `emitted_by: None`, which the tool renders as "no producer
# by design" — a FALSE claim, because oc-swap's trunk_gate_read()/stamp path was
# being written at that very moment and does produce both. A None anchor is
# indistinguishable from "deliberately unproduced", so it silently absorbs a
# producer that exists. The rule enforced here: an unproduced term must NAME its
# phase. Anything else is either an anchored term (which can go red) or an
# unexplained gap (which already fails the run).

def test_every_unproduced_term_names_a_phase():
    """A term with no emitted_by anchor MUST appear in SCHEDULED, with a phase."""
    r = subprocess.run([sys.executable, str(TOOL), "--json"],
                       capture_output=True, text=True,
                       cwd=str(cf.REPO_ROOT), timeout=180)
    assert r.stdout.strip(), f"instrument produced no stdout: {r.stderr[-400:]}"
    data = json.loads(r.stdout)
    silent = [row["term"] for row in data["rows"]
              if row["emitted"] is None and not row["scheduled"]]
    assert silent == [], (
        "NEGATIVE CONTROL FAILED: term(s) with no producer anchor and no named "
        f"phase — the tool renders these as 'no producer by design': {silent}. "
        "Either anchor the real producer or declare the phase in SCHEDULED."
    )
