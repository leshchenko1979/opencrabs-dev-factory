"""The ``--selftest`` REGISTRY cross-check (factory #420).

THE DEFECT THIS PINS
    The pytest blanket (``test_tool_wrappers.py``) drives ``--selftest`` for a
    HAND-TYPED ``TOOLS`` list. The verb census is mechanically discoverable, so
    the two drift apart and nobody sees the gap: measured 2026-12-21 at
    ``9eb024a12`` with a dispatch-shape regex, the issue's own census found 49
    tools carrying a real ``--selftest`` dispatch while ``TOOLS`` held 41 rows,
    five driven by a bespoke module, and TEN with a verb and no driver anywhere
    (re-measured below with the byte rule: six gaps, not ten).
    ``test_selftest_cluster.py`` cannot see
    that: its cross-check is scoped to the 16 ``RC_CASES`` sections (rc section
    -> owner), the one direction that was already guarded. The unguarded
    direction -- tool verb -> driver -- is the one that grows, so this module
    closes it.

THE CENSUS IS DERIVED, NEVER TYPED
    A tool is "in the census" when its FILE CONTAINS the bytes ``--selftest``
    anywhere. That is deliberately OVER-APPROXIMATING: an earlier dispatch-shape
    regex produced two false zeros (it missed ``oc-ship:1372``, where the verb is
    dispatched as ``[ "$1" = "--selftest" ]`` in a sourced stage, and it missed
    a ``. "$_csf"; exit $?`` forwarding arm). Over-approximation costs an EXTRA
    row that must be classified; under-approximation is a silent hole, which is
    the defect. Nothing here re-runs a selftest -- this is a table-to-table
    assertion, milliseconds, and cannot fail for load reasons.

THREE PLACES A TOOL MAY BE ACCOUNTED FOR
    * ``TOOLS`` in ``test_tool_wrappers.py`` -- the blanket, which actually RUNS
      the verb and asserts rc 0.
    * ``DRIVEN_ELSEWHERE`` -- a dedicated module that spawns the tool's
      ``--selftest``. Each entry names the module, the module must EXIST beside
      the pytest root, and its text must NAME the tool (existence alone is a
      hand-wave: a real module that never mentions the tool covers nothing).
    * ``EXEMPT`` -- with a STATED REASON. Exemption is not coverage; the reason
      has to say WHY, and the ``GAP`` entries say so in as many words: they are
      tools that carry a verb and have no driver, kept visible here rather than
      hidden in a silence.

BOTH DIRECTIONS ARE ASSERTED
    1. accounted-for: no tool in the census is unclassified. A new tool with a
       ``--selftest`` verb reddens the battery and the FAIL text names it and
       says which of the three places to add it to.
    2. no-rot: every ``DRIVEN_ELSEWHERE`` / ``EXEMPT`` name is still a real
       ``oc-*`` file under ``tools/``, is not ALSO in ``TOOLS`` (a stale
       exemption for a tool the blanket drives is a lie about coverage), every
       ``TOOLS`` row still has a verb, and no entry is duplicated across tables.

WHAT THE ISSUE MEASURED, AND WHAT THIS CENSUS RE-MEASURED
    The issue graded the tree with a dispatch-shape regex and reported 49 verbs
    / 41 blanket rows / 5 dedicated-module drives / 10 undriven. Re-measured
    here on the same tree (``9eb024a12``) with the byte rule below: 51 live
    ``oc-*`` files in the eight function groups carry the verb (41 in ``TOOLS``,
    5 in ``DRIVEN_ELSEWHERE``, 5 more classified in ``EXEMPT``), plus the four
    archived ones and five files that carry the prefix without being tools (the
    standalone ``oc-mutate`` harness, the ``lib`` helpers ``oc-log.sh`` /
    ``oc-snap.sh``, and the two sourced arms/fixture files ``oc-mutate-selftest.sh``
    / ``oc-roster-selftest``) -- 60 files in all, which is the number a byte
    census finds. Two of the issue's "5 dedicated-module drives" do NOT
    survive: ``oc-ledger`` is a
    ``TOOLS`` row (its name in conftest's ``run_selftest`` docstring is an
    EXAMPLE, not a call), and ``oc-stub`` does not exist in this tree. One it
    did not list does: ``oc-issue-scope``, driven as
    ``run_selftest(CHEAP_SELFTEST)`` in ``harness/test_fixtures.py``.

    The census counts FILES, so a name that only appears inside a comment still
    lands in it. That is the honest direction: it costs a classified row, never
    a silent hole.

TIMEOUTS, ARM COUNTS AND VERBS ARE UNTOUCHED
    This module adds a registry, not a budget: it changes no bound in
    ``test_tool_wrappers.py``, deletes no ``--selftest`` arm, and plants no
    top-level tool (the placement law is ``test_tool_placement.py``'s).
"""

from __future__ import annotations

import os
import re
from pathlib import Path

import conftest as cf

TESTS_DIR = Path(__file__).resolve().parent
TOOLS_DIR = cf.TOOLS_DIR

# Never counted as a tool (#283/#284 corpus leg): stale sidecars and bytecode
# carry the verb and would inflate the census with copies of a live tool.
EXCLUDED_SUFFIXES = (".bak", ".orig", ".rej", ".pyc", ".pyo", ".swp", "~")
EXCLUDED_DIRS = {"__pycache__", ".git", "node_modules", "target"}

# Tools whose ``--selftest`` leg is driven by a BESPOKE module, not the blanket.
# The module is a path relative to THIS directory: a sibling module by bare
# filename, or a neighbouring suite as ``../e2e/...``.
DRIVEN_ELSEWHERE = {
    "oc-health": "test_health.py",
    "oc-skill": "test_oc_skill.py",
    "oc-vendor-drift": "test_vendor_drift.py",
    "oc-verify-tools-live": "test_verify_tools_live.py",
    # ``run_selftest(CHEAP_SELFTEST)`` -- the wiring leg, chosen for its 0.5 s
    # cost rather than its coverage (harness/test_fixtures.py).
    "oc-issue-scope": "../harness/test_fixtures.py",
    # ``oc-build --selftest`` is the slow (marked) log-hermeticity leg.
    "oc-build": "../e2e/test_e2e_deploy_stage.py",
}

# Tools with a ``--selftest`` verb that NO leg drives, or that are not
# dispatchable tools at all. Every reason is stated; the ``GAP`` ones are
# honest coverage holes, not claims.
# MARKERS THAT IDENTIFY A NON-TOOL / RETIRED ENTRY, mechanically. An EXEMPT
# reason that matches NONE of these must carry a tracked gap instead -- see
# ``test_every_exemption_states_its_kind_mechanically``. Without this, the next
# lane can exempt a brand-new tool with "not important right now" and stay
# green, which is this module's own defect mode one layer out.
NON_TOOL_MARKERS = (
    "archived",              # retired to tools/archive/ (#348)
    "shared library",        # lib helper, sourced not dispatched
    "not a fleet tool",      # the prefix without the standing
    "not a dispatchable tool",
    "arms file",             # sourced by another tool's --selftest
    "fixture suite",         # invoked BY a tool's --selftest
    "standalone by design",  # documented standalone (oc-mutate)
)

# A REAL coverage gap needs a tracker number, so it has somewhere to be closed.
GAP_RE = re.compile(r"GAP \(#\d+\)")

EXEMPT = {
    # --- deliberately held out of the blanket (#271) ----------------------
    "oc-questions": (
        "GAP (#271): its selftest ran past a 300 s wall and leaked "
        "/tmp/questions-selftest-* dirs (9 orphans). Deliberately ABSENT from "
        "TOOLS (test_tool_wrappers.py comment) until the trap+reap fix lands; "
        "test_questions_selftest_no_leak.py drives only a kill-and-drain leg, "
        "never a green rc-0 leg."),
    # --- retired to tools/archive/ (#348), zero live callers --------------
    "oc-harvest-census": "archived (#348) at tools/archive/oc-harvest-census; no live caller",
    "oc-harvest-dispatch": "archived (#348) at tools/archive/oc-harvest-dispatch; no live caller",
    "oc-harvest-sweep": "archived (#348) at tools/archive/oc-harvest-sweep; no live caller",
    "oc-upstream-delta": "archived at tools/archive/oc-upstream-delta; no live caller",
    # --- GAP (#420): a real verb and NO pytest driver anywhere ------------
    "oc-ship-reconcile": (
        "GAP (#420): real --selftest (21+ offline legs over synthetic fixture "
        "journals) and NO pytest leg spawns it; exempted to make the hole "
        "visible, not to claim coverage."),
    "oc-issue-create": (
        "GAP (#420): real --selftest arm; the only pytest module "
        "(test_issue_create.py) drives the create-reconcile path, not the verb."),
    "oc-ship-discover": (
        "GAP (#420): real --selftest arm; test_ship_discover.py drives --apply "
        "counting legs only, never the verb."),
    "oc-status": (
        "GAP (#420): --selftest delegates to tools/tests/deploy-selftest.sh, "
        "whose body is driven ONLY through `oc-build --selftest` in "
        "e2e/test_e2e_deploy_stage.py -- never under oc-status's own entry."),
    "oc-mutate": (
        "GAP (#420): the mutation harness (tools/tests/oc-mutate) is standalone "
        "by design -- reference-tools.md says the gate drives an explicit tool "
        "list, not a tools/* sweep -- so NO pytest leg drives its --selftest. "
        "The gap is a recorded decision, not an oversight."),
    # --- not dispatchable tools, but carry the oc-* name -------------------
    "oc-log.sh": (
        "shared library sourced by the group tools, not a fleet tool; the "
        "string appears in its selftest log-suppression heuristic."),
    "oc-snap.sh": (
        "shared library sourced by the group tools, not a fleet tool; "
        "`--selftest` appears only in an example."),
    "oc-mutate-selftest.sh": (
        "ARMS file sourced by `oc-mutate --selftest`, not a dispatchable tool."),
    "oc-roster-selftest": (
        "fixture suite invoked BY `oc-roster --selftest` (oc-roster itself is "
        "in TOOLS), not a dispatchable tool."),
}


def _is_tool_name(name):
    """The census name rule: the fleet's ``oc-`` prefix, minus sidecars.

    ``oc-log.sh`` and ``oc-mutate-selftest.sh`` are NOT tools -- they carry the
    prefix and are classified in ``EXEMPT`` rather than silently dropped, so a
    reader of this table sees them named instead of wondering where they went.
    """
    if not name.startswith("oc-"):
        return False
    return not name.endswith(EXCLUDED_SUFFIXES)


def _census_files():
    """Every live ``oc-*`` file under ``tools/`` whose BYTES contain ``--selftest``.

    Walks the whole ``tools/`` subtree (archive/, lib/ and tests/ included): a
    verb in an archived tool is still a verb on disk, and the exemption table is
    the right place to say why it is not driven -- dropping it from the census
    would make the exemption unverifiable.
    """
    hits = []
    for dirpath, dirnames, filenames in os.walk(TOOLS_DIR):
        dirnames[:] = sorted(d for d in dirnames if d not in EXCLUDED_DIRS)
        for name in sorted(filenames):
            if not _is_tool_name(name):
                continue
            p = Path(dirpath) / name
            try:
                blob = p.read_bytes()
            except OSError:
                continue    # unreadable is not a verb; the file is not evidence
            if b"--selftest" in blob:
                hits.append(p)
    return hits


def _census_names():
    return {p.name for p in _census_files()}


def _all_tool_files():
    """Every live ``oc-*`` file under ``tools/``, verb or not (for the no-rot legs)."""
    names = {}
    for dirpath, dirnames, filenames in os.walk(TOOLS_DIR):
        dirnames[:] = sorted(d for d in dirnames if d not in EXCLUDED_DIRS)
        for name in filenames:
            if _is_tool_name(name):
                names.setdefault(name, Path(dirpath) / name)
    return names


def _blanket():
    from test_tool_wrappers import TOOLS
    return {t for t, _bound in TOOLS}


def test_no_tool_with_a_selftest_verb_is_unaccounted_for():
    """Direction 1: the census has NO name outside the three tables.

    A tool invented with a ``--selftest`` verb and no driver reddens HERE, and
    the FAIL text names it -- the mutation control the issue asks for.
    """
    blanket = _blanket()
    census = _census_names()

    assert census, (
        "the --selftest census is EMPTY -- the walker or the tree moved, and an "
        "empty census would make this whole guard pass vacuously")
    assert blanket, (
        "test_tool_wrappers.TOOLS is EMPTY -- nothing in the gate drives a "
        "--selftest, so every tool would look unaccounted-for")

    unaccounted = sorted(
        name for name in census
        if name not in blanket
        and name not in DRIVEN_ELSEWHERE
        and name not in EXEMPT)

    assert not unaccounted, (
        "%d tool(s) carry a --selftest verb and appear in NONE of the three "
        "tables, so no leg in the battery ever runs them: %s\n"
        "Add each one to exactly one of: TOOLS in test_tool_wrappers.py "
        "(it actually RUNS the verb), DRIVEN_ELSEWHERE here (naming the module "
        "that spawns it), or EXEMPT here with a STATED reason."
        % (len(unaccounted), ", ".join(unaccounted)))


def test_every_driven_elsewhere_module_exists_and_names_its_tool():
    """Direction 2a: a ``DRIVEN_ELSEWHERE`` entry is an address, not a promise.

    The module must sit where the entry says, and its text must NAME the tool --
    a real module that never mentions the tool covers nothing, and would rot
    back into the hand-wave this table exists to replace.
    """
    assert DRIVEN_ELSEWHERE, (
        "DRIVEN_ELSEWHERE is empty -- either every tool really is blanket-driven "
        "(then delete this leg) or the table rotted")
    missing, silent = [], []
    for tool, rel in sorted(DRIVEN_ELSEWHERE.items()):
        mod = (TESTS_DIR / rel).resolve()
        if not mod.is_file():
            missing.append("%s -> %s" % (tool, rel))
            continue
        if tool not in mod.read_text(errors="replace"):
            silent.append("%s -> %s" % (tool, rel))
    assert not missing, (
        "DRIVEN_ELSEWHERE names modules that do not exist: %s" % ", ".join(missing))
    assert not silent, (
        "DRIVEN_ELSEWHERE names modules that never MENTION the tool they are "
        "said to drive: %s" % ", ".join(silent))


def test_no_exemption_rot_no_duplicates_and_every_blanket_row_has_a_verb():
    """Direction 2b: the tables describe the tree that actually exists.

    * every EXEMPT / DRIVEN_ELSEWHERE name is still a real ``oc-*`` file;
    * no name is in two tables (a stale exemption for a tool the blanket now
      drives claims a hole that is closed -- or hides a leg that is gone);
    * every ``TOOLS`` row still carries the verb it is said to run;
    * every EXEMPT reason is a real sentence, not an empty string.
    """
    blanket = _blanket()
    real = _all_tool_files()
    census = _census_names()

    gone = sorted(
        n for n in list(EXEMPT) + list(DRIVEN_ELSEWHERE) if n not in real)
    assert not gone, (
        "these table entries name no live oc-* file under tools/ (renamed, "
        "deleted, or moved): %s" % ", ".join(gone))

    both = sorted((set(EXEMPT) & blanket) | (set(DRIVEN_ELSEWHERE) & blanket))
    assert not both, (
        "these tools are BOTH in test_tool_wrappers.TOOLS (which runs them) and "
        "in a table here that says they are driven elsewhere or exempt: %s"
        % ", ".join(both))

    overlap = sorted(set(EXEMPT) & set(DRIVEN_ELSEWHERE))
    assert not overlap, (
        "these tools are in BOTH EXEMPT and DRIVEN_ELSEWHERE -- one name, one "
        "home: %s" % ", ".join(overlap))

    verbless = sorted(t for t in blanket if t not in census)
    assert not verbless, (
        "these TOOLS rows have NO --selftest verb in their tool file, so the "
        "blanket leg passes without running anything: %s" % ", ".join(verbless))

    hollow = sorted(t for t, why in EXEMPT.items() if not str(why).strip())
    assert not hollow, (
        "EXEMPT entries with no stated reason: %s" % ", ".join(hollow))


def test_every_exemption_states_its_kind_mechanically():
    """Direction 2c: an EXEMPT reason is a CLASSIFICATION, not a shrug.

    The rot leg above only demands a non-empty string, which lets the next lane
    exempt a brand-new tool with "not important right now" and stay green --
    this module's own defect mode, one layer out. Every entry must therefore be
    one of exactly two kinds, checked on the WORDS that name the kind:

      (a) NOT A TOOL / RETIRED -- it names one of ``NON_TOOL_MARKERS``
          ("archived", "shared library", "not a fleet tool", ...). This is the
          kind that carries an issue ref without being a gap (the four #348
          archive rows); the marker, not the ``(#N)``, is what classifies it.
      (b) A REAL COVERAGE GAP -- it carries a tracked ``GAP (#N)`` so the hole
          has somewhere to be closed. A gap with no issue number is a hole with
          no owner.
    """
    unclassified = []
    for tool, why in sorted(EXEMPT.items()):
        text = str(why)
        low = text.lower()
        is_non_tool = any(m in low for m in NON_TOOL_MARKERS)
        is_gap = bool(GAP_RE.search(text))
        if not (is_non_tool or is_gap):
            unclassified.append("%s (%r)" % (tool, text[:80]))

    assert EXEMPT, "EXEMPT is empty -- this leg would pass vacuously"
    assert not unclassified, (
        "EXEMPT entries that are neither marked as a non-tool/retired nor carry "
        "a tracked GAP (#N): %s. A gap needs an issue number, or it will never "
        "be closed." % ", ".join(unclassified))

    # NON-VACUITY: the kind-(b) branch is the one that can hide a hole, so the
    # set of tracked gaps is asserted NON-EMPTY -- a run where the regex stopped
    # matching would otherwise fall through to kind (a) for every row and read
    # green. The measured count is NOT pinned here: a new gap is a legitimate
    # edit, and a magic number would redden for it.
    gaps = sorted(t for t, why in EXEMPT.items() if GAP_RE.search(str(why)))
    assert gaps, (
        "no EXEMPT entry carries a tracked GAP (#N) -- either every hole is "
        "closed (then delete this branch) or GAP_RE stopped matching and the "
        "kind-(b) classification is now vacuous")

    # The kind-(a) branch must also accept a real non-tool: the archived rows
    # are the positive control that the marker list is not over-strict.
    markers = sorted(
        t for t, why in EXEMPT.items()
        if any(m in str(why).lower() for m in NON_TOOL_MARKERS))
    assert markers, (
        "no EXEMPT entry is classified as a non-tool/retired -- NON_TOOL_MARKERS "
        "matches nothing, so a legitimately archived tool would redden here")
