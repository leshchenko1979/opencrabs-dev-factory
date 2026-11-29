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

# --- §47: a flag the source dispatches must be discoverable ----------------
#
# #246: `oc-ship --in-flight` was implemented (`ship_in_flight`, dispatch arm
# `--in-flight)`) and selftested, while appearing in NEITHER `--help` nor this
# register — and the two absences reinforced each other: `--help` is what a
# caller reads, the register is what a SIBLING LANE reads, and a flag in
# neither does not exist for its users. The row is prose, so the predicate is
# the flag TOKEN: a dispatchable flag the row never names is undiscoverable
# from the contract, whatever the prose says about it.

def _dispatched_flags(src):
    """Flags the arg loop actually dispatches: ``    --flag)`` / ``--flag|-f)``."""
    flags = set()
    for m in re.finditer(r"^\s{2,}((?:--[a-z0-9-]+)(?:\|--?[a-z0-9-]+)*)\)", src, re.M):
        for tok in m.group(1).split("|"):
            if tok.startswith("--"):
                flags.add(tok)
    return flags

def test_in_flight_is_in_help_and_register():
    """#246: implemented + selftested but absent from `--help` and the row."""
    import subprocess
    tool = cf.TOOLS_DIR / "ship" / "oc-ship"
    src = tool.read_text(encoding="utf-8")
    assert "--in-flight" in _dispatched_flags(src), (
        "the arg loop no longer dispatches --in-flight — if it was retired, "
        "retire this leg with it, do not delete the leg to make it green")
    help_out = subprocess.run([str(tool), "--help"], capture_output=True,
                              text=True, env={**os.environ, "OC_SHIPCHAIN_IMPL": "0"},
                              timeout=60)
    assert "--in-flight" in help_out.stdout, (
        "--in-flight is dispatchable but --help never names it: a flag nobody "
        "can discover does not exist for its users (#246)")
    row = _row_for("oc-ship")
    assert row, "oc-ship has no register row"
    assert "--in-flight" in row, (
        "the oc-ship register row never names --in-flight, so a sibling lane "
        "reading the contract cannot know the verb exists (#246)")

def test_flag_discovery_scan_can_fire():
    """POSITIVE control: the same predicate must FLAG an undiscoverable flag.

    A scanner that reports nothing is indistinguishable from a clean contract.
    The canary is a dispatch line + a row that never names it.
    """
    src = "    --ghost-flag) GHOST=1; shift ;;\n    --real-flag) REAL=1; shift ;;\n"
    flags = _dispatched_flags(src)
    assert flags == {"--ghost-flag", "--real-flag"}, \
        "the dispatch scanner cannot enumerate the arg loop: %r" % (flags,)
    row = "%s oc-ghost %s 0 %s 2 %s 0 ok / 2 usage %s — %s" % (
        PIPE, PIPE, PIPE, PIPE, PIPE, PIPE)
    assert "--ghost-flag" not in row, \
        "the control row names the flag — the control would prove nothing"
    assert flags - {f for f in flags if f in row} == {"--ghost-flag", "--real-flag"}, \
        "the control cannot see a flag the row omits"
