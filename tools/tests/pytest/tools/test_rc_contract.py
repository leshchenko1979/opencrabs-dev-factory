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

# --- §47: the register row must name every verb the tool DISCOVERS ----------

# #184: the row for `oc-ledger` predated the `mode` verb, and nothing noticed —
# both completeness guards key on TOOLS, not verbs, so a row that exists but
# predates a verb passes every one of them. `mode` was documented by hand in
# 6c6657a2d, but the GUARD the issue asked for was never built, and by the time
# it was written three more verbs had drifted out of the row (`cadence`,
# `commit-pending`, `ok`) — the exact class the missing leg exists to catch.
#
# The leg reads the tool's OWN discoverability surface (`--verbs`) rather than a
# list kept here: a hand-kept list in the battery is a second register that
# drifts from the first, which is the defect the single-register rule forbids.
VERB_TOOLS = ("oc-ledger",)

def _verbs(path, timeout):
    """The verbs the tool itself prints for `--verbs`, or None if it has none."""
    import subprocess
    r = subprocess.run([str(path), "--verbs"], capture_output=True, text=True,
                       timeout=timeout)
    if r.returncode != 0 or not r.stdout.strip():
        return None
    return r.stdout.split()

def _full_verdict_cell(row):
    """The VERDICT cell (index 4 of 7), split on UNESCAPED pipes only.

    ``_verdict_cell`` above splits on every ``|``, which is correct for the
    ``/ N`` code scan (the codes sit before the first escaped pipe) but
    TRUNCATES a cell that embeds ``\\|`` in a flag list — the oc-ledger cell
    does, in its `events` row. A verb-name scan over the truncated slice would
    report ~20 verbs as unregistered on a perfectly good row, so this leg
    needs the whole cell. The §44 scanner already proves the escape form is
    what the table uses.
    """
    cells = re.split(r"(?<!\\)\|", row)
    assert len(cells) == 7, "row does not split into 5 cells: %r" % (len(cells),)
    return cells[4].strip()

def _named_tokens(cell):
    """Every identifier appearing inside a code span of the verdict cell."""
    toks = set()
    for span in re.findall(r"`([^`]*)`", cell):
        toks.update(t for t in re.split(r"[^A-Za-z0-9_-]+", span) if t)
    return toks

@pytest.mark.parametrize("tool", VERB_TOOLS)
def test_register_row_names_every_discovered_verb(tool):
    """#184: a verb the tool ships but the register never names is unfindable."""
    path = cf.TOOLS_DIR / "state" / tool
    verbs = _verbs(path, timeout=60)
    assert verbs, "%s: --verbs printed nothing — the scan is not reading it" % tool
    assert "stamp" in verbs and "mode" in verbs, \
        "%s: --verbs read %r — not the verb list" % (tool, verbs)
    cell = _full_verdict_cell(_row_for(tool))
    unregistered = [v for v in verbs if v not in _named_tokens(cell)]
    assert not unregistered, (
        "%s ships verb(s) its register row never names (#184): %s — a caller "
        "obeying the register cannot find them, and the completeness guards "
        "key on TOOLS, so nothing else reddens"
        % (tool, unregistered))

def test_verb_scan_can_fire():
    """POSITIVE control: strip a real verb's span from a COPY of the cell.

    A scanner that reports nothing is indistinguishable from a complete
    register, and this one is a set-difference — the shape that silently
    reports [] when its extractor breaks.

    The verb removed is `mode`, the one #184 was actually filed about. The
    control deletes the WHOLE code span that documents it, not a slice up to
    the next backtick: `cadence` was tried first and failed for an instructive
    reason — the token also occurs inside a selftest leg NAME
    (`cadence-counts-after-close`), so a slice-edit left the token set intact
    and the control could not distinguish a working scanner from a broken one.
    `mode` is asserted to live in exactly one span for the same reason.
    """
    cell = _full_verdict_cell(_row_for("oc-ledger"))
    spans = [sp for sp in re.findall(r"`([^`]*)`", cell)
             if "mode" in re.split(r"[^A-Za-z0-9_-]+", sp)]
    assert len(spans) == 1, \
        "the control needs `mode` in exactly ONE span, found %d: %r" % (
            len(spans), spans)
    stripped = cell.replace("`%s`" % spans[0], "", 1)
    assert "mode" not in _named_tokens(stripped), \
        "the control edit did not remove `mode` from the token set"
    verbs = _verbs(cf.TOOLS_DIR / "state" / "oc-ledger", timeout=60)
    assert "mode" in [v for v in verbs if v not in _named_tokens(stripped)], \
        "the scanner cannot fire: dropping a verb from the cell reported nothing"
