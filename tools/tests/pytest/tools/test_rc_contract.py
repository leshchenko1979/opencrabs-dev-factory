"""RC-contract table integrity (§44, §48) + coverage (§45) + log instrumentation.

§44 and §45 are scanners over ``tools/docs/RC-CONTRACT.md``, and both carry
their own positive AND negative controls, because a scanner that cannot fire
reports a perfect score. The controls are the load-bearing half: §44's escaped-
pipe row must still read as a six-pipe row while a bare pipe must be flagged,
and §45's dropped-row / invented-row fixtures must be seen.

§48 widens the row-integrity guard from that ONE file to EVERY markdown table in
the law surface (skill-root ``*.md`` plus ``tools/docs/*.md``), because §44 keys
on ``| oc-`` and the table where the 1,566 B incident happened carries no such
row. §44 stays: it is the RC-CONTRACT-specific floor, and a widened guard that
replaced a narrow one would lose the 6-pipe assertion for the register.

§50 and §51 close the OPPOSITE direction of §45: not "every row names a live
executable" but "every live executable can emit a log line at all" (§50), and
"the zero-log census the CONTRACT states in prose reproduces itself" (§51).
Both were carried in as §48/§49 by the #361 branch and RENUMBERED here, because
the #391-persist landing claimed §48/§49 for the table surface first; the trunk
numbers are the newer, wider authority and are left untouched.

The canary rows are built by INTERPOLATION, never written literally — a
literal well-formed ``| oc-…`` row in this file would be found by the live scan
as a real site (the same move the shell harness's shell-quoting canary made).
"""

from __future__ import annotations

import os
import re
import subprocess
from pathlib import Path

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

# ``instruments/`` is NOT skipped: it holds corpus-agnostic instruments, and
# v0.4.363 registered one of them (oc-ontology-coverage) in RC-CONTRACT.md. A
# SKIP_DIR that hides a directory the register documents turns every such row
# into a phantom — the scanner's blind spot inventing a defect. Measured
# 2026-12-01: with "instruments" skipped, test_no_phantom_rows reported
# oc-ontology-coverage as nonexistent while the executable sat in the tree.
SKIP_DIR = {"lib", "tests", "archive", "__pycache__", "docs"}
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

@pytest.mark.parametrize("tool", CODE_TOOLS, ids=["oc-ledger"])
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

# --- #255: a code the tool EMITS must be in the row, not only a code it `die`s --
# The #239 guard above reads `die N` only, and only oc-ledger. `oc-log-search`
# emits rc 3 and rc 4 through plain `exit N`, so both were invisible to it and
# the row shipped listing 0 and 2 alone. This leg reads BOTH emitter spellings
# (`die N` and `exit N`) across all three enumerated columns.
#
# SCOPE IS DELIBERATELY ONE TOOL. A fleet-wide version was measured and reddens
# 49 of 54 rows at once (rc 0 and rc 2 are emitted almost everywhere and the
# rows document the DISTINCTIVE codes), and `oc-branch-sweep`/`oc-gate` exit
# 129/130/143 from signal arithmetic. That sweep is a separate decision about
# what a register row must enumerate — it is not this defect's fix, and widening
# it here would have buried the measured hole under 49 unrelated ones.
EMITTER_TOOLS = ("oc-log-search",)

def _emitted_codes(src):
    """Every integer the source can exit with, via `die N` OR `exit N`."""
    return {int(m) for m in re.findall(r"\b(?:die|exit)\s+(\d+)\b", src)}

def _row_for_path(tool):
    return next((p for p in (cf.TOOLS_DIR).glob("*/" + tool) if p.is_file()), None)

def _all_documented_codes(row):
    """Union of the help, usage and verdict columns.

    A code documented in ANY enumerated column is documented: the columns say
    WHICH surface returns it, and reading only the verdict column is what let
    rc 3/4 look absent on a row whose usage column already listed 2.
    """
    # Every cell is `.strip()`ed first: `_documented_codes` anchors its `0`
    # head with `^`, and an unstripped cell starts with a space, so an
    # unstripped column silently reports NO codes at all.
    parts = [c.strip() for c in row.split("|")]
    return (_documented_codes(parts[2]) | _documented_codes(parts[3])
            | _documented_codes(parts[4]))

@pytest.mark.parametrize("tool", EMITTER_TOOLS, ids=["oc-log-search"])
def test_every_emitted_code_is_in_the_register_row(tool):
    """#255: `exit N` was invisible to the `die N` scanner."""
    src_path = _row_for_path(tool)
    assert src_path is not None, "%s: no executable found under tools/*/" % tool
    emitted = _emitted_codes(src_path.read_text(encoding="utf-8"))
    assert {2, 3} <= emitted, (
        "%s: only %s emitter code(s) found — the scan is not reading the source"
        % (tool, sorted(emitted)))
    row = _row_for(tool)
    assert row, "%s has no register row — see test_every_executable_has_a_row" % tool
    undocumented = sorted(emitted - _all_documented_codes(row))
    assert not undocumented, (
        "%s can exit rc %s but its register row documents only %s (#255) — a "
        "lane meeting an undocumented code reads a deliberate outcome as a tool "
        "fault" % (tool, undocumented, sorted(_all_documented_codes(row))))

def test_emitted_code_scan_can_fire():
    """POSITIVE control: the scanner must FLAG a code the row does not list.

    Removing exactly rc 3 from a COPY of the live row must make the same
    predicate report 3 and nothing else — otherwise a scanner that reports
    nothing is indistinguishable from a clean contract.
    """
    row = _row_for("oc-log-search")
    assert 3 in _all_documented_codes(row), \
        "rc 3 is not in the row — the control would prove nothing"
    without3 = row.replace("/ 3 log not found", "")
    assert 3 not in _all_documented_codes(without3), \
        "the control edit did not remove rc 3 from the enumerated set"
    src = _row_for_path("oc-log-search").read_text(encoding="utf-8")
    undocumented = sorted(_emitted_codes(src) - _all_documented_codes(without3))
    assert undocumented == [3], (
        "the scanner cannot fire: dropping rc 3 from the row reported %r, not "
        "[3]" % (undocumented,))

# --- #184/§47: the register row must name every verb the tool DISCOVERS ----
# Two lanes built this guard independently and BOTH are kept: the
# PARAMETRIZED leg reads every tool's own `--verbs` (b1-ledger's #184/#237
# work); the oc-ledger-specific legs and the #248 usage!=2 legs after it are
# b1-ship's. Neither subsumes the other.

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

@pytest.mark.parametrize("tool", VERB_TOOLS, ids=["oc-ledger"])
def test_register_row_names_every_discovered_verb(tool):
    """#184: a verb the tool ships but the register never names is unfindable."""
    path = cf.TOOLS_DIR / "state" / tool
    verbs = _verbs(path, timeout=60)
    assert verbs, "%s: --verbs printed nothing — the scan is not reading it" % tool
    # The pair is a positive control on the SURFACE, not on a verb that
    # matters to this leg: `mode` used to sit here, and #358 retired it, so it
    # would now be the absence this module is checking for.
    assert "stamp" in verbs and "duplicates" in verbs, \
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

    The canary is `duplicates`: the verb `mode` served here until #358 retired
    it, and a control whose canary has left the tool proves nothing (the
    assertion below would fail for the wrong reason — a missing verb rather
    than a broken scanner). The control deletes the WHOLE code span that
    documents the canary, not a slice up to the next backtick: `cadence` was
    tried first and failed for an instructive reason — the token also occurs
    inside a selftest leg NAME (`cadence-counts-after-close`), so a slice-edit
    left the token set intact and the control could not distinguish a working
    scanner from a broken one. The canary is asserted to live in exactly one
    span for the same reason, and to be advertised by the tool, so a future
    retirement reddens HERE rather than silently disarming the control.
    """
    canary = "duplicates"
    cell = _full_verdict_cell(_row_for("oc-ledger"))
    verbs = _verbs(cf.TOOLS_DIR / "state" / "oc-ledger", timeout=60)
    assert canary in verbs, (
        "canary %r is not advertised by `--verbs` (%r) — it was retired or "
        "renamed, so this control is disarmed; pick another" % (canary, verbs))
    spans = [sp for sp in re.findall(r"`([^`]*)`", cell)
             if canary in re.split(r"[^A-Za-z0-9_-]+", sp)]
    assert len(spans) == 1, \
        "the control needs %r in exactly ONE span, found %d: %r" % (
            canary, len(spans), spans)
    stripped = cell.replace("`%s`" % spans[0], "", 1)
    assert canary not in _named_tokens(stripped), \
        "the control edit did not remove %r from the token set" % (canary,)
    assert canary in [v for v in verbs if v not in _named_tokens(stripped)], \
        "the scanner cannot fire: dropping a verb from the cell reported nothing"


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


def test_oc_ledger_verb_scan_can_fire():
    """POSITIVE control: strip a real verb from a COPY of the row and the same
    predicate must report it. Without this, the leg above passes on a scanner
    that cannot see anything — the exact failure that let #184 through."""
    row = _row_for("oc-ledger")
    # The canary must be a verb whose name appears in the row ONLY as the verb.
    # `roster repair` is a SUBCOMMAND: the merged row also carries the
    # hyphenated `roster-repair` (b1-ledger's #233 segment), so stripping the
    # spaced form leaves the token behind and the control proves nothing.
    # `cadence` is advertised, appears once, and is not a substring of another
    # advertised verb — assert that before relying on it.
    verbs = _advertised_verbs("tools/state/oc-ledger")
    canary = "cadence"
    assert canary in verbs, "canary %r not advertised — pick another" % canary
    assert canary in row, \
        "canary verb absent from the row — pick another; the control would prove nothing"
    stripped = row.replace(canary, "")
    missing = sorted(v for v in verbs
                     if v not in stripped and v.replace("-", " ") not in stripped)
    assert canary in missing, (
        "the verb scanner cannot fire: dropping %r from the cell did not report "
        "it (got %r)" % (canary, missing))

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

# #361 E1: the same predicate, for the facade that composes the census and the
# journal. Kept as its own leg rather than a parametrisation of the one above
# because the ASSERTIONS differ in kind: --in-flight's row must name the flag
# somewhere, while --status additionally must not be described as a fourth
# reader. A single parametrised body would have to weaken both.
def test_status_is_in_help_and_register():
    """#361 E1: a facade absent from `--help` and the row does not exist."""
    import subprocess
    tool = cf.TOOLS_DIR / "ship" / "oc-ship"
    src = tool.read_text(encoding="utf-8")
    assert "--status" in _dispatched_flags(src), (
        "the arg loop no longer dispatches --status — if it was retired, "
        "retire this leg with it, do not delete the leg to make it green")
    help_out = subprocess.run([str(tool), "--help"], capture_output=True,
                              text=True, env={**os.environ, "OC_SHIPCHAIN_IMPL": "0"},
                              timeout=60)
    assert "--status" in help_out.stdout, (
        "--status is dispatchable but --help never names it: a verb nobody can "
        "discover does not exist for its users (#246's rule, #361 E1)")
    # The SYNOPSIS line, not just a prose mention: a tool can grow a bare
    # mention while the invocation form stays undiscoverable.
    assert "oc-ship --status" in help_out.stdout, (
        "--help mentions --status but never shows the invocation form "
        "`oc-ship --status [--n <rows>]` (#361 E1)")
    row = _row_for("oc-ship")
    assert row, "oc-ship has no register row"
    assert "--status" in row, (
        "the oc-ship register row never names --status, so a sibling lane "
        "reading the contract cannot know the verb exists (#361 E1)")

def test_status_leg_can_fire():
    """POSITIVE control: the same predicates must flag an undiscoverable verb.

    Without this, the leg above is green on a scanner that cannot see anything —
    the exact failure that let #246's flag ship undiscoverable.
    """
    src = "    --status) STATUS=1; shift ;;\n"
    assert "--status" in _dispatched_flags(src), (
        "the dispatch scanner cannot enumerate a --status arm: %r"
        % (_dispatched_flags(src),))
    assert "--status" not in "oc-ship --in-flight [--n <rows>]", (
        "the control text already names --status — the control would prove nothing")
    # ...and the row predicate: a row that omits the token must report it absent.
    row = "| oc-ship | 0 | 2 | 0 ok / 2 usage |"
    assert "--status" not in row, (
        "the control row names --status, so the absence check proves nothing")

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

# --- #272: no law SPAN may invoke a tool that does not exist ---------------
#
# The oc-ship row cited the retired `oc-deploy` dispatcher in two AFFIRMATIVE
# spans — "`04b87402` made LEG1 consume `oc-deploy`'s gate receipt" and "the
# `SHIP-WAIT: run <id> GREEN` line `oc-deploy ship --execute --wait` prints" —
# while #168 had renamed that surface to `oc-build`. The law therefore invoked a
# file that does not exist, and oc-lint-laws' UNKNOWN-TOOL class kept the corpus
# lint red. Every structural leg above reads ROWS; this defect lived in a row's
# PROSE, which is why nothing here reddened on it.
#
# The predicate is DELEGATED to the tool that owns it rather than re-implemented
# here: oc-lint-laws scopes a citation to its markdown SPAN (the unit a reader
# copies) and its own selftest carries the negative controls for the class. The
# leg asserts the CLASS, not rc — a corpus run can carry findings that belong to
# other files and other issues, and a leg pinning rc 0 would report those as
# this defect.

LINT_LAWS = cf.TOOLS_DIR / "audit" / "oc-lint-laws"


def _unknown_tool_hits(text):
    return [ln for ln in text.split("\n") if ": UNKNOWN-TOOL " in ln]


def test_rc_contract_invokes_no_nonexistent_tool(run_tool):
    """#272: a span that invokes a phantom tool is a law nobody can obey."""
    res = run_tool([str(LINT_LAWS), "--file", str(CONTRACT)], timeout=120)
    hits = _unknown_tool_hits(res.combined)
    assert not hits, (
        "RC-CONTRACT.md invokes tool(s) that do not exist (#272):\n  %s\n"
        "Name the SURVIVING surface, and keep a retired name only as a "
        "historical subject ('the dispatcher then named oc-deploy') — never as "
        "an invocation." % "\n  ".join(hits))


def test_phantom_span_scan_can_fire(run_tool, tmp_path):
    """POSITIVE control: the same invocation must FLAG a fabricated span.

    Without it the leg above passes on a lint that reports nothing, which is
    exactly the failure a corpus-wide green hides.
    """
    fx = tmp_path / "phantom.md"
    fx.write_text("Run `oc-ghost-tool ship --execute` to ship.\n", encoding="utf-8")
    res = run_tool([str(LINT_LAWS), "--file", str(fx)], timeout=120)
    assert _unknown_tool_hits(res.combined), (
        "the lint did not flag a fabricated `oc-ghost-tool` span — the control "
        "cannot fire, so the green above proves nothing:\n%s" % res.combined[-800:])

# --- §50: every executable must be ABLE to write a tools.log row ------------
#
# #361 rows C1/F1. Every structural leg above reads the register in ONE
# direction: row -> executable (§45), code/verb -> row (§46/§47). Nothing
# asserted executable -> row, i.e. that a registered tool can emit a log line at
# all. The gap was not theoretical: SEVEN live executables (oc-db-verify,
# oc-db-vacuum, oc-poll, oc-ship-reconcile, oc-ship-watch,
# oc-ontology-coverage, oc-issue-close) carried register rows and zero
# oc_log/oc-log.sh/OC_TOOLS_LOG references, so they could never appear in the
# unified log however often they ran — and that log is the fleet's only ground
# truth about what ran. oc-issue-close made it acute: a close attempt that
# failed left no fleet-visible trace anywhere, so its eleven refusal codes were
# unreachable as evidence.
#
# WHY A LEG AND NOT A CENSUS PARAGRAPH. RC-CONTRACT's zero-log-row section
# stated the population as four when the measured set was nine. Prose is
# re-derived by hand and drifts; this leg re-derives it from the tree.

# What counts as "can write a row": the bash lib's entry point, its path, the
# Python lib's import forms, or the env var both read. Deliberately permissive
# on SPELLING and strict on PRESENCE — a tool that mentions the lib but never
# calls it is a weaker, different defect; a tool that has never heard of it is
# this leg's class.
LOG_REF_RE = re.compile(r"oc_log_init|oc-log\.sh|from oc_log import|import oc_log|OC_TOOLS_LOG")

# The ONE earned exemption. ``tools/lib/oc-log.sh`` expands `${VAR:0:500}` to
# clip log fields, which POSIX sh (dash) rejects with "Bad substitution", so a
# ``#!/bin/sh`` tool cannot source it without breaking its own output. Named
# explicitly — and the claim is re-DERIVED by
# test_log_exemptions_are_earned, because a hand-kept set is exactly where a
# second tool goes to hide.
LOG_EXEMPT = {"oc-fmt"}

def _exe_paths():
    """{name: Path} for every enumerated oc-* executable (same walk as §45)."""
    out = {}
    for root, dirs, files in os.walk(cf.TOOLS_DIR):
        dirs[:] = [d for d in dirs if d not in SKIP_DIR and not d.startswith(".")]
        for f in files:
            if not f.startswith("oc-") or ".bak" in f or ".pre-" in f:
                continue
            p = os.path.join(root, f)
            if os.path.isfile(p) and os.access(p, os.X_OK):
                out[f] = cf.Path(p)
    return out

def _shebang(path):
    try:
        return path.read_text(encoding="utf-8", errors="ignore").split("\n", 1)[0]
    except OSError:
        return ""

def _has_log_ref(path):
    try:
        return bool(LOG_REF_RE.search(path.read_text(encoding="utf-8", errors="ignore")))
    except OSError:
        return False

def _unlogged(paths):
    """Enumerated, non-library, non-exempt executables with no log reference."""
    return sorted(n for n, p in paths.items()
                  if n not in LIB_RESIDENT and n not in LOG_EXEMPT and not _has_log_ref(p))

def test_every_executable_sources_the_log_lib():
    """#361 C1/F1: a registered tool that cannot log is invisible to the fleet."""
    paths = _exe_paths()
    assert len(paths) >= 45, "only %d executable(s) enumerated (floor 45)" % len(paths)
    unlogged = _unlogged(paths)
    assert not unlogged, (
        "%d executable(s) carry a register row but no log instrumentation, so "
        "they can never appear in tools.log (#361): %s\n"
        "Source lib/oc-log.sh (bash) or import lib/oc_log.py (python) and call "
        "its entry point." % (len(unlogged), unlogged))

def test_log_exemptions_are_earned():
    """POSITIVE control on the EXEMPTION: it must be a measurement, not a hole.

    Two halves, both re-derived here rather than trusted. (a) each exempt tool
    must still be a POSIX-sh script that still has no log reference — a stale
    entry that was quietly wired would otherwise excuse nothing forever; (b) no
    OTHER enumerated tool may be a POSIX-sh script, because a new one is a new
    decision someone has to make out loud. Without (b) a second /bin/sh tool
    joins the fleet and the exemption set silently under-covers.
    """
    paths = _exe_paths()
    sh = {n for n, p in paths.items() if _shebang(p).lstrip().startswith("#!/bin/sh")}
    assert sh == LOG_EXEMPT, (
        "the POSIX-sh set moved to %s (pinned %s). Either the tool gained a bash "
        "shebang — then drop it here and wire it to lib/oc-log.sh — or a NEW "
        "/bin/sh tool joined the fleet and needs its own stated reason."
        % (sorted(sh), sorted(LOG_EXEMPT)))
    wired = sorted(n for n in LOG_EXEMPT if _has_log_ref(paths[n]))
    assert not wired, (
        "%s is exempt AND instrumented — the exemption is stale, drop it so the "
        "leg above covers the tool" % wired)

def test_log_lib_scan_can_fire(tmp_path):
    """POSITIVE control: the SAME predicate must redden on a stripped copy.

    Without this the leg above passes on a scanner that returns True for
    everything — which is precisely how seven tools shipped into the gap.
    """
    paths = _exe_paths()
    canary = next((n for n in ("oc-wt", "oc-poll") if n in paths and _has_log_ref(paths[n])), None)
    assert canary, "no instrumented canary tool found — the control cannot be built"
    text = paths[canary].read_text(encoding="utf-8", errors="ignore")
    stripped = tmp_path / "oc-stripped"
    stripped.write_text(LOG_REF_RE.sub("_gone_", text), encoding="utf-8")
    assert not _has_log_ref(stripped), (
        "the scanner cannot fire: stripping every log reference from %s still "
        "read as instrumented, so the green above proves nothing" % canary)

# --- §51: the zero-log census in the PROSE must reproduce itself ------------
#
# #361 row F2. RC-CONTRACT stated the zero-log-row population as "four register
# rows" and named them by hand. By the time it was re-derived the set was three
# and the names were wrong in BOTH directions: oc-poll had been instrumented and
# no longer belonged, while the count had simply been copied forward. Prose that
# states a measurement is a cached query with no invalidation — the fix is not a
# better number, it is a command, and a command nobody runs is prose again.
#
# So the section's fenced block is EXECUTED here and its output is compared to
# the census the legs above derive. The doc may not disagree with the tree.

DOC_ZERO_LOG_HEAD = '### Zero log rows is NOT'

def _doc_census_script():
    """The bash block under the zero-log heading, as (script, section_text)."""
    text = CONTRACT.read_text(encoding="utf-8")
    lines = text.split("\n")
    head = next((i for i, ln in enumerate(lines) if ln.startswith(DOC_ZERO_LOG_HEAD)), None)
    assert head is not None, (
        "the zero-log section is gone — if it was renamed, point this leg at the "
        "new heading; if it was deleted, delete this leg and say why")
    start = next((i for i in range(head, len(lines)) if lines[i] == "```bash"), None)
    assert start is not None, "the zero-log section carries no ```bash derivation block"
    end = next((i for i in range(start + 1, len(lines)) if lines[i] == "```"), None)
    assert end is not None, "the ```bash block is unterminated"
    return "\n".join(lines[start + 1:end]) + "\n"

def _run_census_script(script):
    """Run the doc's block from the repo root; return the set of tool names."""
    res = subprocess.run(["bash", "-c", script], cwd=str(cf.REPO_ROOT),
                         capture_output=True, text=True, timeout=120)
    assert res.returncode == 0, (
        "the doc's derivation command FAILED (rc=%d) — a recipe a reader cannot "
        "run is worse than no recipe:\n%s" % (res.returncode, res.stderr[-800:]))
    return {ln.split("\t")[0] for ln in res.stdout.split("\n") if ln.strip()}

def _authority_census():
    """What the legs above say: exempt + library-resident register rows."""
    paths = _exe_paths()
    rows = _enumerate_rows(CONTRACT.read_text(encoding="utf-8"))
    return (set(LIB_RESIDENT) | set(LOG_EXEMPT)) & rows | set(_unlogged(paths))

def test_doc_zero_log_census_matches_the_tree():
    """#361 F2: the section's own command must print the census, not a memory."""
    got = _run_census_script(_doc_census_script())
    want = _authority_census()
    assert got == want, (
        "RC-CONTRACT's zero-log section disagrees with the tree.\n"
        "  the doc's command printed: %s\n"
        "  the tree says:             %s\n"
        "Fix the COMMAND if it is wrong; if the tree moved, the section's prose "
        "naming individual tools is stale and must be re-derived." % (sorted(got), sorted(want)))

def test_doc_census_comparison_can_fire():
    """POSITIVE control: a census that cannot disagree proves nothing.

    Two perturbations of the SAME script the doc ships: (a) invert the log test
    so it selects instrumented tools instead of unlogged ones, (b) drop the
    library-resident branch so a declared row falls through. Either must change
    the printed set — otherwise the comparison above is a tautology.
    """
    script = _doc_census_script()
    base = _run_census_script(script)
    inverted = script.replace('grep -qE "$LOGREF" "$f" ||', 'grep -qE "$LOGREF" "$f" &&')
    assert inverted != script, "the control could not find the log test to invert"
    assert _run_census_script(inverted) != base, (
        "inverting the log test did not change the census — the script is not "
        "actually deciding anything")
    no_lib = script.replace('tools/lib/*|tools/tests/*) printf', 'tools/NOPE/*) printf')
    assert no_lib != script, "the control could not find the library branch"
    assert _run_census_script(no_lib) != base, (
        "dropping the library-resident branch did not change the census")

# --- §48: EVERY table in the law surface is row-consistent -------------------
#
# THE INCIDENT (2026-12-14). A 1,566 B append landed INSIDE an escape pair
# `\|\|` in a table row and split it: the row carried 7 unescaped pipes where
# its table carried 6. GFM DISCARDS everything after a stray delimiter, so all
# 1,566 B were invisible to a reader while sitting byte-intact in the file. A
# human found it by reading, not by a gate. The answer that came back was
# blunt: a guard that depends on a human reading carefully is not a guard.
#
# WHY §44 ABOVE COULD NOT SEE IT. `_scan_rows()` filters on
# `ln.startswith("| oc-")` and reads exactly ONE file. Measured 2026-12-14:
# `grep -c '^| oc-' tools/docs/RC-CONTRACT.md` = 56, `reference-ship-traps.md` =
# 0 — the traps table, the table this defect class lives in, had ZERO coverage.
# A guard that reads only the file it was born in does not guard the corpus.
#
# THE WIDENING. Every markdown table in the LAW SURFACE — skill-root `*.md`
# plus `tools/docs/*.md` — is scanned, whatever its first cell says. A table is
# a maximal run of consecutive lines whose STRIPPED form starts with `|`; every
# row in a table must carry the same number of unescaped (`(?<!\\)\|`) pipes,
# header and separator INCLUDED, because the header is what sets the count.
#
# WHAT IS DELIBERATELY NOT SCANNED, AND WHY
#   * HISTORY. `reviews/`, `evidence/`, `reports/`, `archive/` are FROZEN
#     records of past cycles. A report that quotes a malformed table is quoting
#     a FACT; editing history until a gate goes green is how a record stops
#     being one, and gating it would pressure the next lane to rewrite the past.
#     Excluded by `_is_history()` — a NAMED predicate, not a glob accident — so
#     widening the surface later cannot silently pull them back in.
#   * FENCED BLOCKS. A `|` inside ``` … ``` is code, or a picture of a table,
#     not a row. GFM does not parse tables inside a fence and neither do we.
#   * A LONE `|` LINE. A run of one row has nothing to disagree with, so it is
#     counted toward the population floors and never flagged.
#
# THE LIVE STATE, MEASURED — AND NOTHING HERE EXEMPTS IT. Run against base
# `7b82f6c55` on 2026-12-14 the scan found exactly 5 defects, all in
# `reference-tools.md` — skill markdown that is HQ-OWNED, so an editor must not
# edit it. Each was a bare `|` inside inline code (`` `<record|resolve|show|
# clear>` ``), which truncated the Slot cell for every reader:
#
#     reference-tools.md:24 (table@9)  bare=6 want=3
#     reference-tools.md:39 (table@9)  bare=4 want=3
#     reference-tools.md:43 (table@9)  bare=2 want=3
#     reference-tools.md:52 (table@48) bare=5 want=3
#     reference-tools.md:66 (table@48) bare=7 want=3
#
# HQ fixed all five (and the oc-smoke row a pipe counter cannot see, because
# d53650bbb had split it across five lines that were not rows) in `132446ee1`.
# So the leg is GREEN on the base this branch lands on, and that green is earned,
# not exempted: there is no allowlist, no xfail, no skip and no "known-open"
# ledger here. The five measurements above are the record of the leg firing on
# real text, and the mutation controls below are what keep it able to fire again.

_FENCE_RE = re.compile(r"^(?:`{3,}|~{3,})")
_BARE_PIPE_RE = re.compile(r"(?<!\\)\|")

# Skill root (``.``) and ``tools/docs`` — the surface a lane OBEYS.
LAW_ROOTS = (".", "tools/docs")

# FROZEN HISTORY — see the block comment above. Never gate on it.
HISTORY_DIRS = frozenset({"reviews", "evidence", "reports", "archive"})

def _is_history(rel):
    """True for a repo-relative path under a frozen-history directory."""
    return bool(HISTORY_DIRS & set(Path(rel).parts[:-1]))

def _law_surface():
    """Every law-surface markdown file, as (path, repo-relative posix name)."""
    seen, out = set(), []
    for root in LAW_ROOTS:
        for p in sorted((cf.REPO_ROOT / root).glob("*.md")):
            rel = p.relative_to(cf.REPO_ROOT).as_posix()
            if rel in seen or _is_history(rel):
                continue
            seen.add(rel)
            out.append((p, rel))
    return out

def _walk_tables(text):
    """Yield ``(table, terminator)`` for every table in ``text``.

    ``table`` is the list ``_iter_tables`` yields. ``terminator`` is
    ``(lineno, raw_line)`` of the first NON-BLANK line that did not start with
    a pipe after the table began, or ``None`` when the table ran to EOF or was
    ended by a blank line.

    A terminator is what a row split across physical lines looks like from
    outside: the continuation lines carry no leading pipe, so a pipe counter
    never sees them at all (#399).
    """
    tables, cur, fence = [], [], None
    for i, ln in enumerate(text.split("\n"), 1):
        s = ln.strip()
        m = _FENCE_RE.match(s)
        if m:
            run = m.group(0)
            if fence is None:
                fence = (run[0], len(run))
            elif run[0] == fence[0] and len(run) >= fence[1]:
                fence = None
            if cur:
                tables.append((cur, (i, ln)))
                cur = []
            continue
        if fence is not None:
            continue
        if s.startswith(PIPE):
            cur.append((i, len(_BARE_PIPE_RE.findall(ln)), ln))
        elif cur:
            # A blank line ends a table CLEANLY — it is not a terminator.
            tables.append((cur, (i, ln) if s else None))
            cur = []
    if cur:
        tables.append((cur, None))
    return tables

def _iter_tables(text):
    """Yield each table as [(lineno, unescaped_pipe_count, raw_line), ...]."""
    return [rows for rows, _term in _walk_tables(text)]

def _scan_tables(text, rel="<fixture>"):
    """[(rel, lineno, header_lineno, want, got, stripped_line)]; [] is clean.

    `want` is the pipe count of the table's FIRST row (its header) and `got` the
    offending row's. Both are reported: a bare count alone cannot tell a lane
    whether a row GAINED a pipe or the whole table lost one.
    """
    bad = []
    for table in _iter_tables(text):
        if len(table) < 2:
            continue
        want = table[0][1]
        for lineno, got, raw in table[1:]:
            if got != want:
                bad.append((rel, lineno, table[0][0], want, got, raw.strip()))
    return bad

def _scan_terminators(text, rel="<fixture>"):
    """[(rel, term_lineno, row_lineno, want, got, term_text, row_text)]; [] clean.

    A table whose LAST row is PIPE-SHORT and is immediately followed by a
    non-blank, non-row line is a row SPLIT across physical lines: the row's tail
    became an orphan paragraph below the table (#399). A pipe counter reports
    that as a generic one-pipe shortfall and cannot say the content still exists
    on the next line; this names the terminator, which is the actionable half.

    The shortfall is what makes it a defect rather than a benign missing blank
    line: a COMPLETE last row followed by a paragraph is a formatting nit and is
    deliberately NOT flagged.
    """
    bad = []
    for table, term in _walk_tables(text):
        if term is None or len(table) < 2:
            continue
        want = table[0][1]
        lineno, got, raw = table[-1]
        if got != want:
            bad.append((rel, term[0], lineno, want, got,
                        term[1].strip(), raw.strip()))
    return bad

def _scan_surface_terminators():
    """Every split row in the live law surface, plus the population it walked.

    The population is TABLES WALKED, not terminators: a terminator is a rare
    shape by design (a well-formed table is followed by a blank line), so
    counting terminators would give a floor near zero and prove no reach at all.
    The tables are what the walker must see.
    """
    bad, tables = [], 0
    for path, rel in _law_surface():
        text = path.read_text(encoding="utf-8", errors="replace")
        tables += len(_iter_tables(text))
        bad.extend(_scan_terminators(text, rel))
    return bad, tables

def _fmt_terminators(bad):
    return "\n".join(
        "%s:%d (row@%d) bare=%d want=%d ends %r"
        % (rel, tln, rln, got, want, (row[-40:] if len(row) > 40 else row))
        for rel, tln, rln, want, got, _ttxt, row in bad)


    bad, files, tables, rows = [], 0, 0, 0
    for path, rel in _law_surface():
        files += 1
        text = path.read_text(encoding="utf-8", errors="replace")
        found = _iter_tables(text)
        tables += len(found)
        rows += sum(len(t) for t in found)
        bad.extend(_scan_tables(text, rel))
    return bad, files, tables, rows

def _scan_surface():
    """Every inconsistency in the live law surface, plus the population sizes."""
    bad, files, tables, rows = [], 0, 0, 0
    for path, rel in _law_surface():
        files += 1
        text = path.read_text(encoding="utf-8", errors="replace")
        found = _iter_tables(text)
        tables += len(found)
        rows += sum(len(t) for t in found)
        bad.extend(_scan_tables(text, rel))
    return bad, files, tables, rows

def _fmt(bad):
    return "\n".join(
        "%s:%d (table@%d) bare=%d want=%d" % (rel, ln, t0, got, want)
        for rel, ln, t0, want, got, _txt in bad)

def test_scan_population_is_the_whole_law_surface():
    """FLOOR: a scanner that enumerated nothing reports a perfect score.

    Measured 2026-12-14: 31 files, 47 tables, 494 rows (48 tables at base
    `7b82f6c55`, before HQ joined the split `oc-smoke` row). The floors sit well
    under that so ordinary edits do not trip them, and far above zero so a
    broken glob cannot pass.
    """
    _bad, files, tables, rows = _scan_surface()
    assert files >= 25, "only %d law-surface file(s) scanned (floor 25)" % files
    assert tables >= 40, "only %d table(s) enumerated (floor 40)" % tables
    assert rows >= 400, "only %d table row(s) enumerated (floor 400)" % rows

def test_the_surface_reaches_the_files_the_defect_lives_in():
    """COVERAGE, asserted BY NAME — §44's blind spot was a filter, not a glob.

    The register (§44's one file) must still be scanned, and so must the files
    that carry no `| oc-` row at all and were therefore invisible to §44:
    `reference-ship-traps.md` measured 0 such rows. Counts are floors, not
    equalities, so HQ editing those files cannot redden this leg.
    """
    seen = {rel: path for path, rel in _law_surface()}
    # ROWS, not tables: `reference-tools.md` is one 55-row register today, and a
    # HEADER change is free to split or join it. Counting tables there would
    # redden on an editorial decision and say nothing about coverage. Rows are
    # the population this guard must see.
    for rel, floor in (("tools/docs/RC-CONTRACT.md", 60),
                       ("reference-tools.md", 45),
                       ("reference-ship-traps.md", 10), ("SKILL.md", 20)):
        assert rel in seen, "%s is not in the law surface — the roots are wrong" % rel
        found = _iter_tables(seen[rel].read_text(encoding="utf-8", errors="replace"))
        rows = sum(len(t) for t in found)
        assert rows >= floor, (
            "%s: only %d table row(s) enumerated (floor %d) — the scan stopped "
            "covering the file" % (rel, rows, floor))

def test_history_is_never_scanned():
    """The exclusions are NAMED, not accidental: all four frozen dirs, at any
    depth, and nothing the surface yields is history."""
    for d in ("reviews", "evidence", "reports", "archive"):
        assert _is_history("%s/x.md" % d), "%s is not excluded from the scan" % d
        assert _is_history("tools/%s/deep/x.md" % d), \
            "nested %s is not excluded from the scan" % d
    assert not _is_history("reference-tools.md")
    assert not _is_history("tools/docs/RC-CONTRACT.md")
    for _p, rel in _law_surface():
        assert not _is_history(rel), "%s is history and must not be gated" % rel

def test_gfm_table_integrity():
    """THE ASSERTION: no table row in the law surface may disagree with its own
    header. Such a row is text GFM silently DROPS — contract text a reader
    loses while the bytes sit intact in the file (§48).

    Measured RED on 5 rows of `reference-tools.md` at base `7b82f6c55` (listed
    in the §48 block above); HQ escaped them in `132446ee1`. No exemption list:
    the first row that disagrees again reddens this leg, and the mutation
    controls below are the standing proof that it can.
    """
    bad, _files, _tables, _rows = _scan_surface()
    assert not bad, (
        "%d table row(s) disagree with their table's header — GFM drops "
        "everything after the stray pipe, so a reader loses the rest of the "
        "cell (§48). Escape the pipe as \\| or move it out of the cell:\n  %s"
        % (len(bad), _fmt(bad).replace("\n", "\n  ")))

# =============================================================================
# CONTROLS — a scanner that cannot fire reports a perfect score
# =============================================================================
# Every fixture is BUILT BY INTERPOLATION from PIPE/BS, never written as a
# literal malformed table: this file lives under `tools/`, and a hazard spelled
# out literally would be read by the live scan as a REAL site.

def test_wellformed_table_passes():
    """POSITIVE control: a clean 2-column table with an ESCAPED pipe in a cell
    produces nothing. Without it the leg above could be red on everything."""
    text = "\n".join([
        "%s Tool %s Slot %s" % (PIPE, PIPE, PIPE),
        "%s---%s---%s" % (PIPE, PIPE, PIPE),
        "%s a %s 1 %s%s 2 %s" % (PIPE, PIPE, BS, PIPE, PIPE),
        "%s b %s plain %s" % (PIPE, PIPE, PIPE),
    ])
    assert not _scan_tables(text), \
        "a well-formed table was flagged: %r" % (_scan_tables(text),)

def test_extra_bare_pipe_is_flagged_with_both_counts():
    """NEGATIVE control: one bare pipe in a cell splits the GFM column. The
    finding must carry file:line AND both counts, or a lane cannot act on it."""
    row = "%s a %s 1 %s 2 %s" % (PIPE, PIPE, PIPE, PIPE)
    text = "\n".join([
        "%s Tool %s Slot %s" % (PIPE, PIPE, PIPE),
        "%s---%s---%s" % (PIPE, PIPE, PIPE),
        row,
    ])
    bad = _scan_tables(text, "fixture.md")
    assert bad == [("fixture.md", 3, 1, 3, 4, row)], \
        "the scanner cannot fire on an extra bare pipe: %r" % (bad,)
    assert _fmt(bad) == "fixture.md:3 (table@1) bare=4 want=3", \
        "the report does not name file:line and both counts: %r" % _fmt(bad)

def test_incident_mutation_reddens():
    """MUTATION CONTROL — THE ACCEPTANCE CRITERION.

    The ACTUAL incident, replayed. A clean 6-pipe `| oc-…` row whose verdict
    cell holds an escape pair `\\|\\|`. The 1,566 B append landed INSIDE that
    pair, so `\\|\\|` became `\\| <text> | <text> \\|` — both escapes survive and
    ONE bare pipe is inserted between them, taking the row from 6 to 7. GFM
    drops everything after that bare pipe: exactly how 1,566 B went invisible.

    If this does not redden, the leg above is decoration.
    """
    header = "%s Tool %s help %s usage %s verdicts %s defaults %s" % (
        PIPE, PIPE, PIPE, PIPE, PIPE, PIPE)
    sep = "%s---%s---%s---%s---%s---%s" % (PIPE, PIPE, PIPE, PIPE, PIPE, PIPE)
    clean = "%s oc-gate %s 0 %s 1 %s a %s%s%s%s b %s 2700 %s" % (
        PIPE, PIPE, PIPE, PIPE, BS, PIPE, BS, PIPE, PIPE, PIPE)
    assert len(_BARE_PIPE_RE.findall(header)) == 6, \
        "the fixture header is not a 6-pipe row: %r" % header
    assert len(_BARE_PIPE_RE.findall(clean)) == 6, \
        "the clean fixture is not a 6-pipe row: %r" % clean
    table = "\n".join([header, sep, clean])
    assert not _scan_tables(table), \
        "the clean fixture is already red — the control proves nothing: %r" % table

    split = clean.replace(BS + PIPE + BS + PIPE,
                          BS + PIPE + " appended" + PIPE + " text " + BS + PIPE)
    assert split != clean, "the mutation did not apply — no escape pair found"
    assert len(_BARE_PIPE_RE.findall(split)) == 7, \
        "the mutation did not produce a 7-pipe row: %r" % split
    bad = _scan_tables("\n".join([header, sep, split]), "RC-CONTRACT.md")
    assert bad and bad[0][1:5] == (3, 1, 6, 7), (
        "the guard did NOT redden on the replayed incident — a 6-pipe row split "
        "to 7 went unseen, so this leg is decoration: %r" % (bad,))
    assert _fmt(bad) == "RC-CONTRACT.md:3 (table@1) bare=7 want=6", \
        "the incident report is not actionable: %r" % _fmt(bad)

def test_inline_code_pipe_mutation_reddens():
    """MUTATION CONTROL: a bare `|` INSIDE inline code is still a bare pipe to
    GFM. This is the class of all 5 live defects (`` `<record|resolve|show>` ``)
    — the one a reader trusts most, because backticks LOOK like protection. A
    guard that counted only pipes outside code spans would miss every one."""
    row = "%s `oc-x <a%sresolve%sshow>` %s truncated %s" % (
        PIPE, PIPE, PIPE, PIPE, PIPE)
    text = "\n".join([
        "%s Tool %s Slot %s" % (PIPE, PIPE, PIPE),
        "%s---%s---%s" % (PIPE, PIPE, PIPE),
        row,
    ])
    bad = _scan_tables(text, "reference-tools.md")
    assert bad and bad[0][3:5] == (3, 5), (
        "a bare pipe inside inline code went unseen — the guard cannot find the "
        "live defects: %r" % (bad,))
    assert "bare=5 want=3" in _fmt(bad), \
        "the report does not name both counts: %r" % _fmt(bad)

def test_fenced_block_is_not_a_table():
    """A `|` inside a fence is not a row: a table QUOTED in a fence must not
    redden, and the real table after the fence still must."""
    fence = chr(96) * 3
    text = "\n".join([
        fence, "%s a %s b %s c %s" % (PIPE, PIPE, PIPE, PIPE), fence,
        "%s Tool %s Slot %s" % (PIPE, PIPE, PIPE),
        "%s---%s---%s" % (PIPE, PIPE, PIPE),
        "%s a %s 1 %s" % (PIPE, PIPE, PIPE),
    ])
    assert not _scan_tables(text), \
        "a fenced block was read as a table: %r" % (_scan_tables(text),)
    reddened = text + "\n%s b %s 1 %s 2 %s" % (PIPE, PIPE, PIPE, PIPE)
    assert _scan_tables(reddened), \
        "the table AFTER the fence is not being scanned — the fence skip ate it"

# =============================================================================
# §52 — a row SPLIT across physical lines (#399)
# =============================================================================
# §48 counts pipes per row. That catches an INTRA-row stray pipe and is
# structurally blind to the opposite shape: a row broken across physical lines,
# where the continuation carries no leading `|` and is therefore not a row at
# all. Measured at `d53650bbb`: `reference-tools.md:43` ended `named explicitly:`
# and four continuation lines held the rest of the cell, rendering as an orphan
# paragraph below the table while the bytes sat intact. HQ joined it in
# `132446ee1`; this section is the guard that keeps it joined.

def test_no_split_row_in_the_law_surface():
    """THE ASSERTION: no table's last row may be pipe-short when a non-blank
    line follows it. That shape is a row split across physical lines, whose tail
    GFM renders as an orphan paragraph outside the table (#399).

    A COMPLETE last row followed by a paragraph is a formatting nit and is not
    flagged — the shortfall is what makes the split a defect.
    """
    bad, _seen = _scan_surface_terminators()
    assert not bad, (
        "%d table row(s) end PIPE-SHORT with a non-blank line after them — the "
        "row is split across physical lines and its tail renders OUTSIDE the "
        "table (§52). Join the continuation into the row:\n  %s"
        % (len(bad), _fmt_terminators(bad).replace("\n", "\n  ")))

def test_terminator_scan_population():
    """FLOOR: a scanner that walked nothing reports a perfect score.

    The population is TABLES, not terminators — a terminator is a rare shape by
    design, so its count proves no reach. Measured 2026-12-14: 47 tables on the
    law surface (the §48 population test's own figure); the floor sits far under
    that so ordinary editing cannot trip it.
    """
    _bad, tables = _scan_surface_terminators()
    assert tables >= 40, (
        "only %d table(s) walked (floor 40) — the walker is not reaching the "
        "tables, so the assertion above passes on nothing" % tables)

def test_incident_split_row_reddens():
    """MUTATION CONTROL — THE ACCEPTANCE CRITERION for #399.

    The ACTUAL incident, replayed: a 3-pipe row whose text is cut mid-sentence
    and continued on the next physical line, with the table then followed by
    prose. §48's pipe counter sees only a generic shortfall; THIS leg must name
    the terminator. If it does not redden, the leg is decoration.
    """
    header = "%s Tool %s Slot %s" % (PIPE, PIPE, PIPE)
    sep = "%s---%s---%s" % (PIPE, PIPE, PIPE)
    short = "%s oc-smoke %s unified 4-leg, named explicitly:" % (PIPE, PIPE)
    cont = "`oc-smoke` refuses when the probe is ambiguous, and that is the default"
    text = "\n".join([header, sep, short, cont])
    # The counter DOES see this one (2 != 3) — that half was never the gap.
    assert _scan_tables(text, "reference-tools.md"), \
        "the fixture does not reproduce the pipe shortfall"
    bad = _scan_terminators(text, "reference-tools.md")
    assert bad, (
        "a row split across physical lines went unseen — the guard cannot tell "
        "a split row from a table that simply ended: %r" % (bad,))
    rel, tln, rln, want, got, ttxt, _rtxt = bad[0]
    assert (rel, tln, rln, want, got) == ("reference-tools.md", 4, 3, 3, 2), \
        "the finding does not name the terminator line and both counts: %r" % (bad,)
    assert ttxt.startswith("`oc-smoke` refuses"), \
        "the finding does not quote the orphaned continuation: %r" % ttxt
    assert "ends" in _fmt_terminators(bad), \
        "the report is not actionable: %r" % _fmt_terminators(bad)

def test_joined_row_and_benign_shapes_do_not_redden():
    """POSITIVE control — the three shapes that must stay GREEN, or the leg
    above reddens on ordinary prose and gets muted.

    (a) the row JOINED (the fixed state); (b) a COMPLETE last row followed by a
    paragraph — the `SKILL.md:89-90` shape, a bullet list after a table, which
    the issue explicitly says must not be flagged; (c) a table ended by a blank
    line, which is not a terminator at all.
    """
    header = "%s Tool %s Slot %s" % (PIPE, PIPE, PIPE)
    sep = "%s---%s---%s" % (PIPE, PIPE, PIPE)
    joined = "%s oc-smoke %s unified 4-leg, named explicitly and then continued here %s" % (
        PIPE, PIPE, PIPE)
    assert not _scan_terminators("\n".join([header, sep, joined, "Prose after."])), \
        "a JOINED row followed by prose was flagged as split"

    complete = "%s oc-x %s a complete cell %s" % (PIPE, PIPE, PIPE)
    benign = "\n".join([header, sep, complete, "- a bullet", "- another bullet"])
    assert not _scan_terminators(benign), (
        "a COMPLETE last row followed by a bullet list was flagged — that is the "
        "benign SKILL.md shape the issue says must not redden")

    blank_ended = "\n".join([header, sep, complete, "", "Prose after a blank."])
    assert not _scan_terminators(blank_ended), \
        "a table ended by a BLANK line was treated as terminated mid-row"
