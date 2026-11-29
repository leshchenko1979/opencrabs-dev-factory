"""RC-contract table integrity (§44) + coverage (§45).

Both sections are scanners over ``tools/docs/RC-CONTRACT.md``, and both carry
their own positive AND negative controls, because a scanner that cannot fire
reports a perfect score. The controls are the load-bearing half: §44's escaped-
pipe row must still read as a six-pipe row while a bare pipe must be flagged,
and §45's dropped-row / invented-row fixtures must be seen.

The canary rows are built by INTERPOLATION, never written literally — a
literal well-formed ``| oc-…`` row in this file would be found by the live scan
as a real site (the same move the shell harness's shell-quoting canary made).
"""

from __future__ import annotations

import os
import re

import pytest

import conftest as cf

CONTRACT = cf.TOOLS_DIR / "docs" / "RC-CONTRACT.md"
PIPE = "|"
BS = "\\"

# --- §44: a 5-column row is exactly SIX unescaped pipes ----------------------


def _scan_rows(text):
    """(rows, bad) — bad is [(lineno, tool, unescaped_pipe_count)]."""
    rows = 0
    bad = []
    for i, ln in enumerate(text.split("\n"), 1):
        if not ln.startswith("| oc-"):
            continue
        rows += 1
        n = len(re.findall(r"(?<!\\)\|", ln))
        if n != 6:
            bad.append((i, ln.split("|")[1].strip(), n))
    return rows, bad


def test_escaped_pipe_stays_a_six_pipe_row():
    """POSITIVE control: an escaped pipe in the verdict cell must not count."""
    row = "%s oc-good %s 0 %s 1 %s a %s%s b %s 2700 %s" % (
        PIPE, PIPE, PIPE, PIPE, BS, PIPE, PIPE, PIPE)
    rows, bad = _scan_rows(row + "\n")
    assert rows == 1, "the canary row did not enumerate (rows=%d)" % rows
    assert not bad, "the scanner flagged an ESCAPED pipe — control broken: %r" % bad


def test_bare_pipe_is_flagged():
    """NEGATIVE control: a bare pipe in a cell splits the GFM column."""
    row = "%s oc-bad %s 0 %s 1 %s a %s b %s 2700 %s" % (
        PIPE, PIPE, PIPE, PIPE, PIPE, PIPE, PIPE)
    rows, bad = _scan_rows(row + "\n")
    assert rows == 1
    assert bad == [(1, "oc-bad", 7)], "the scanner cannot fire: %r" % (bad,)


def test_live_contract_table_is_clean():
    """FLOOR + the real assertion: the population is enumerated and no oc-* row
    carries an unescaped pipe. GFM DROPS the text after a stray pipe, so this is
    contract text a reader silently loses."""
    rows, bad = _scan_rows(CONTRACT.read_text(encoding="utf-8"))
    assert rows >= 40, \
        "only %d oc-* row(s) enumerated (floor 40) — the scan stopped covering " \
        "the table" % rows
    assert not bad, (
        "%d oc-* row(s) carry an unescaped pipe — GFM drops the text after it "
        "(#4): %r" % (len(bad), bad[:5]))


# --- §45: every executable has a row, every row has an executable -----------

SKIP_DIR = {"lib", "tests", "archive", "__pycache__", "docs", "instruments"}
# Library-resident rows: they document a shared library, not an executable of
# their own. Named explicitly so a THIRD one cannot join silently.
LIB_RESIDENT = {"oc-base-red", "oc-mutate"}


def _enumerate_exes():
    exes = set()
    for root, dirs, files in os.walk(cf.TOOLS_DIR):
        dirs[:] = [d for d in dirs if d not in SKIP_DIR and not d.startswith(".")]
        for f in files:
            if not f.startswith("oc-") or ".bak" in f or ".pre-" in f:
                continue
            p = os.path.join(root, f)
            if os.path.isfile(p) and os.access(p, os.X_OK):
                exes.add(f)
    return exes


def _enumerate_rows(text):
    return {ln.split("|")[1].strip()
            for ln in text.split("\n") if ln.startswith("| oc-")}


@pytest.fixture(scope="module")
def live_table():
    text = CONTRACT.read_text(encoding="utf-8")
    return text, _enumerate_exes(), _enumerate_rows(text)


def test_coverage_floors(live_table):
    """A scanner that enumerated nothing reports a perfect score."""
    _text, exes, rows = live_table
    assert len(exes) >= 45, "only %d executable(s) enumerated (floor 45)" % len(exes)
    assert len(rows) >= 45, "only %d register row(s) parsed (floor 45)" % len(rows)


def test_every_executable_has_a_row(live_table):
    """#139: an unregistered tool ships with undocumented exit codes and nothing
    reddens."""
    _text, exes, rows = live_table
    residue = sorted(exes - rows)
    assert not residue, (
        "%d executable(s) have NO register row — undocumented exit codes "
        "(#139): %s" % (len(residue), residue))


def test_no_phantom_rows(live_table):
    """A row naming a tool that does not exist is a contract claiming something
    false. Two rows are legitimately library-resident."""
    _text, exes, rows = live_table
    phantom = sorted(rows - exes - LIB_RESIDENT)
    assert not phantom, (
        "%d row(s) name a tool that does not exist (#139): %s"
        % (len(phantom), phantom))


def test_dropped_row_is_seen_as_residue(live_table):
    """POSITIVE control: remove a real row from a COPY and the same scanner must
    report it — otherwise the leg passes on a scanner that cannot fire."""
    text, exes, _rows = live_table
    assert "| oc-poll " in text, "oc-poll row is absent — pick another canary"
    dropped = "\n".join(ln for ln in text.split("\n")
                        if not ln.startswith("| oc-poll "))
    residue = sorted(exes - _enumerate_rows(dropped))
    assert "oc-poll" in residue, \
        "the coverage scanner cannot fire: a dropped oc-poll row went unseen"


def test_invented_row_is_seen_as_phantom(live_table):
    """POSITIVE control: a row for a nonexistent tool must be flagged."""
    text, exes, _rows = live_table
    ghost = text + "\n| oc-ghost-tool | 0 | 2 | 0 |\n"
    phantom = sorted(_enumerate_rows(ghost) - exes - LIB_RESIDENT)
    assert "oc-ghost-tool" in phantom, \
        "the phantom scanner cannot fire: an invented row went unseen"


# --- §46: every `die N` in a tool's source must be in its register row -------

# #239: `oc-ledger sync` refuses a bump that would sweep unrelated dirty paths
# with rc 7 — and neither the tool's own exit list nor this register row said so.
# The stray-guard shipped in v0.4.157 with a careful refusal ("REFUSED … would
# ride the bump commit"), but the DOCUMENTED contract stopped at 6, so a lane
# that met 7 had no way to tell a deliberate refusal from a tool fault — and the
# natural response to a tool fault is to re-run the same command.
#
# The general form (every tool) needs each row's verdict cell to be enumerable
# and most cells are prose, so this holds the contract where the omission was
# measured; another tool is one tuple entry away.
CODE_TOOLS = ("oc-ledger",)

def _documented_codes(cell):
    """Codes the verdict cell lists as a `/ N` item (or as its `0` head)."""
    return {int(m) for m in re.findall(r"(?:^|/ )(\d+)(?!\d)", cell)}

def _die_codes(src):
    """Every integer a `die N` in the source can exit with."""
    return {int(m) for m in re.findall(r"\bdie (\d+)\b", src)}

def _row_for(tool, text=None):
    text = CONTRACT.read_text(encoding="utf-8") if text is None else text
    return next((ln for ln in text.split("\n") if ln.startswith("| %s " % tool)),
                None)

def _verdict_cell(row):
    """Cell 3 of 5 — ``| Tool | help | usage | verdicts | defaults |``.

    ``split("|")`` yields a leading empty element, so the verdict cell is index
    4; index 3 is the USAGE column, and slicing that would report every code as
    undocumented. The control below is what proves the slice is the right one.
    """
    return row.split("|")[4].strip()

@pytest.mark.parametrize("tool", CODE_TOOLS)
def test_every_die_code_is_in_the_register_row(tool):
    """#239: a code the source can exit with, absent from the row, is a hole."""
    codes = _die_codes((cf.TOOLS_DIR / "state" / tool).read_text(encoding="utf-8"))
    assert {2, 3} <= codes, \
        "%s: only %s die code(s) found — the scan is not reading the source" % (
            tool, sorted(codes))
    row = _row_for(tool)
    assert row, "%s has no register row — see test_every_executable_has_a_row" % tool
    cell = _verdict_cell(row)
    undocumented = sorted(codes - _documented_codes(cell))
    assert not undocumented, (
        "%s can exit rc %s but its register row documents only %s (#239) — a "
        "lane meeting an undocumented code reads a deliberate refusal as a tool "
        "fault and re-runs it: %r"
        % (tool, undocumented, sorted(_documented_codes(cell)), cell[:300]))

def test_die_code_scan_can_fire():
    """POSITIVE control: the scanner must FLAG a code the row does not list.

    A scanner that reports nothing is indistinguishable from a clean contract.
    rc 7 was the measured hole, so the control removes exactly it from a COPY of
    the live cell and requires the same predicate to report 7 and nothing else —
    which also proves the cell slice is not landing on the usage column.
    """
    cell = _verdict_cell(_row_for("oc-ledger"))
    assert 7 in _documented_codes(cell), \
        "rc 7 is not in the cell — the control would prove nothing"
    without7 = cell.replace("/ 7 stray-guard", "")
    assert 7 not in _documented_codes(without7), \
        "the control edit did not remove rc 7 from the enumerated set"
    undocumented = sorted(_die_codes((cf.TOOLS_DIR / "state" / "oc-ledger")
                                     .read_text(encoding="utf-8"))
                          - _documented_codes(without7))
    assert undocumented == [7], (
        "the scanner cannot fire: dropping rc 7 from the cell reported %r, not "
        "[7]" % (undocumented,))


# --- #184: a row must name every verb the tool advertises ---------------------
# The completeness guards above key on TOOLS, not VERBS, so a row that exists but
# predates a verb passes every one of them. That is how `mode` shipped unregistered
# for weeks (factory #184) and how `roster repair` did it again in the same week.
# The verb list is read from the TOOL (`--verbs`), never from a hardcoded list, so a
# newly added verb cannot land unregistered.

def _advertised_verbs(tool_relpath):
    """Verbs a tool advertises, from its own `--verbs` output.

    Normalisation is deliberate: `--verbs` prints the roster sub-verb as
    `roster-repair` while prose writes it `roster repair`, and a strict compare
    would report a documented verb as missing on a hyphen/space difference. The
    set therefore carries BOTH spellings of each entry.
    """
    import subprocess

    proc = subprocess.run(
        ["bash", str(cf.TOOLS_DIR.parent / tool_relpath), "--verbs"],
        capture_output=True, text=True, timeout=60,
    )
    if proc.returncode != 0:
        pytest.skip("`%s --verbs` did not answer rc 0 (rc %d)"
                    % (tool_relpath, proc.returncode))
    return set(proc.stdout.split())


def test_every_advertised_verb_is_named_in_its_row():
    """#184: a verb that ships undocumented forces every caller to re-derive it
    from `--help` or miss it entirely."""
    row = _row_for("oc-ledger")
    assert row, "no oc-ledger row found"
    cell = row
    missing = sorted(v for v in _advertised_verbs("tools/state/oc-ledger")
                     if v not in cell and v.replace("-", " ") not in cell)
    assert not missing, (
        "%d verb(s) are advertised by `oc-ledger --verbs` but absent from its "
        "RC-CONTRACT row (#184): %s" % (len(missing), missing))


def test_verb_scan_can_fire():
    """POSITIVE control: strip a real verb from a COPY of the row and the same
    predicate must report it. Without this, the leg above passes on a scanner
    that cannot see anything — the exact failure that let #184 through."""
    row = _row_for("oc-ledger")
    assert "roster repair" in row, \
        "canary verb absent — pick another; the control would prove nothing"
    stripped = row.replace("roster repair", "")
    verbs = _advertised_verbs("tools/state/oc-ledger")
    missing = sorted(v for v in verbs
                     if v not in stripped and v.replace("-", " ") not in stripped)
    assert "roster-repair" in missing, (
        "the verb scanner cannot fire: dropping `roster repair` from the cell "
        "did not report it (got %r)" % (missing,))

# --- §47: the usage≠2 legacy list must agree with the tool's own row --------

# #248: the fleet convention paragraph listed `oc-ship` among the tools whose
# usage error is NOT 2 (`oc-ship` 3/7), while oc-ship's own register row says
# usage 2 and the tool exits 2 on both a bare invocation and an unknown arg.
# The paragraph and the row are two statements about one contract, so the
# paragraph is checked against the TOOL, not against the row: a paragraph that
# agrees with a wrong row is still wrong.
def _usage_ne_2_tools(text=None):
    """Tool names the fleet paragraph lists as NOT exiting 2 on usage."""
    text = CONTRACT.read_text(encoding="utf-8") if text is None else text
    m = re.search(r"usage≠2:(.*?)—", text, re.S)
    assert m, "the usage≠2 paragraph is gone — this leg has nothing to read"
    return set(re.findall(r"`(oc-[a-z0-9-]+)`", m.group(1)))

def test_usage_ne_2_list_agrees_with_oc_ship():
    """#248: oc-ship exits 2 on usage, so the paragraph must not claim 3/7."""
    assert "oc-ship" not in _usage_ne_2_tools(), (
        "the fleet paragraph still lists oc-ship as usage≠2 — its row says "
        "usage 2 and `oc-ship` with no args exits 2 (#248)")

def test_usage_ne_2_paragraph_is_still_reading_a_list():
    """POSITIVE control: the scanner must FIND a known member and be able to
    report a violation it is shown."""
    listed = _usage_ne_2_tools()
    assert "oc-seal" in listed, (
        "the scanner read %r — it is not seeing the list it claims to check"
        % (sorted(listed),))
    poisoned = CONTRACT.read_text(encoding="utf-8").replace(
        "`oc-seal` 1/2/3", "`oc-seal` 1/2/3, `oc-ship` 3/7", 1)
    assert "oc-ship" in _usage_ne_2_tools(poisoned), (
        "the scanner cannot fire: a re-added `oc-ship` went unseen (#248)")
