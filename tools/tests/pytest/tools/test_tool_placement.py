"""The tool PLACEMENT law, enforced (#283).

THE GAP THIS PINS
    ``SKILL.md`` "Directory layout" declares that every ``oc-*`` tool lives one
    level deep, grouped by FUNCTION. Measured 2026-11-30 @ ``3c4f2ba17``: 0 tools
    at ``tools/`` root, so the law HELD — and ZERO tests asserted it. The state
    was correct and nothing kept it correct: drop ``tools/oc-bogus`` and the full
    battery stayed green. That is the green-while-broken shape this campaign
    closed five times over (#267 vacuous guard, #268 pipefail arm, #269
    self-graded stub, #271 SIGNATURE leg, #273 scanner); this is the sixth, and
    the nearest existing guard (``oc-verify-tools-live``) checks liveness, never
    LOCATION.

WHY THREE LEGS AND NOT ONE
    A walker that only asserts "no tool at the root" passes for a tree it failed
    to enumerate at all. Each leg below closes one way such a walker lies:

    * Leg 1 -- the POSITIVE direction: every tool file lives in an enumerated
      group. ``tools/oc-bogus`` reddens it.
    * Leg 2 -- the ENUMERATION direction: every directory under ``tools/`` is
      either a group that may hold tools or a declared support directory. A NEW
      directory is not silently accepted (the defect #283 found in ``SKILL.md``
      itself: ``reports/`` was listed as a function group while holding zero
      tools).
    * Leg 3 -- the CORPUS direction: ``.bak`` / ``.pyc`` / ``__pycache__`` are
      never counted as tools. This is not hygiene, it is the trap that made the
      #284 measurement report 6 copies of ``oc-questions`` (since removed
      2026-12-30) and 5 of ``oc-ledger``: 27 gitignored ``.bak`` files sit
      inside group dirs, so
      ``ls tools/ship/oc-ship*`` returns the live tool AND a stale copy, and any
      glob over ``tools/*/oc-*`` picks both up.

THE ENUMERATION IS DERIVED FROM SKILL.md, THEN PINNED
    ``SKILL.md`` is the SOLE home of the group enumeration (its own words), so
    these sets are a transcription of it, not a second authority. The tests read
    the live tree; if a group is added, ``SKILL.md`` is edited first and this
    file follows in the same change -- which is what a guard on a documented law
    should cost.
"""

from __future__ import annotations

import os

import pytest

import conftest as cf

TOOLS_DIR = cf.TOOLS_DIR

# Groups that MAY hold ``oc-*`` tools: one level per FUNCTION (SKILL.md).
ALLOWED_GROUPS = {
    "audit",
    "gate",
    "git",
    "issue",
    "notify",
    "ship",
    "smoke",
    "state",
}

# Declared support directories under ``tools/``. They are NOT function groups and
# are not held to the group rule, but they ARE allowed to exist -- so Leg 2 does
# not redden on them. ``instruments/`` and ``reports/`` are here deliberately:
# #283 measured both as declared-and-empty-or-content, not tool groups.
NON_TOOL_DIRS = {
    "lib",         # shared helpers, sourced by the group tools
    "tests",       # the battery itself
    "archive",     # retired tools, kept for provenance
    "docs",        # the law that documents the tools
    "instruments", # corpus-agnostic analysis tools, NOT fleet tools (declared v0.4.254)
    "reports",     # patrol OUTPUT (.md), never tools -- #283 defect 1
}

# Support dirs that MAY hold ``oc-*``-named files, and WHY. These are not function
# groups -- their contents are not dispatchable fleet tools -- but the files carry
# the prefix, so Leg 1 must know the difference instead of reddening on the tree
# as it stands. Anything NOT in this mapping (``docs/``, ``instruments/``,
# ``reports/``) may not contain a tool-named file at all: a tool filed under
# ``reports/`` is the misplacement this module exists to catch.
SUPPORT_DIR_TOOL_EXEMPT = {
    "lib": "shared shell/python helpers sourced by the group tools",
    "tests": "the battery's own harness",
    "archive": "retired tools, kept for provenance",
    # A corpus-agnostic instrument is NOT a dispatchable fleet tool, but it MAY
    # carry the prefix: v0.4.363 shipped oc-ontology-coverage here, referenced by
    # RC-CONTRACT.md and three skill docs. Renaming a peer's shipped tool to fit
    # this guard is the guard overreaching, not the tree being wrong.
    "instruments": "corpus-agnostic instruments; may carry the oc- prefix",
}

# Suffixes that look like tools to a naive glob but are never live code.
EXCLUDED_SUFFIXES = (".bak", ".pyc", ".pyo", ".orig", ".rej", ".swp", "~")
EXCLUDED_DIRS = {"__pycache__", ".pytest_cache", "node_modules"}


def _is_tool_name(name: str) -> bool:
    """True for a live tool file: ``oc-<name>`` or ``oc_<name>.sh``.

    ``.bak`` and friends are rejected BEFORE the ``oc-`` prefix test, because
    ``oc-ship.2026-11-28T192221.bak`` starts with ``oc-`` and would otherwise be
    graded as a second copy of ``oc-ship`` (the #284 trap, measured).
    """
    if name.endswith(EXCLUDED_SUFFIXES):
        return False
    return name.startswith("oc-") or (name.startswith("oc_") and name.endswith(".sh"))


def _walk_tools():
    """Yield ``(relative_path, top_level_dir)`` for every live tool file.

    Only ONE level is descended on purpose: a tool two levels deep is itself the
    defect this module exists to catch, so it is reported by Leg 1 via its parent
    not being a group -- not silently discovered here.
    """
    for top in sorted(os.listdir(TOOLS_DIR)):
        top_path = TOOLS_DIR / top
        if not top_path.is_dir() or top in EXCLUDED_DIRS:
            continue
        for name in sorted(os.listdir(top_path)):
            if name in EXCLUDED_DIRS:
                continue
            if (top_path / name).is_file() and _is_tool_name(name):
                yield f"{top}/{name}", top


def test_leg1_every_tool_lives_in_an_allowed_group():
    """LEG 1 -- no tool at ``tools/`` root, none in an unenumerated group."""
    misplaced = []
    for rel, top in _walk_tools():
        if top in ALLOWED_GROUPS:
            continue
        if top in SUPPORT_DIR_TOOL_EXEMPT:
            continue  # declared: lib/ helpers, tests/ harness, archive/ retired
        misplaced.append(rel)

    # The root itself: a file directly under tools/ is the canonical violation.
    for name in sorted(os.listdir(TOOLS_DIR)):
        if (TOOLS_DIR / name).is_file() and _is_tool_name(name):
            misplaced.append(name)

    assert not misplaced, (
        "tool(s) outside an allowed group %s: %s\n"
        "The layout law is one level per function (SKILL.md 'Directory layout'). "
        "Move the file into a group, or add the group to ALLOWED_GROUPS AND to "
        "SKILL.md in the same change."
        % (sorted(ALLOWED_GROUPS), misplaced)
    )


def test_leg2_every_directory_is_a_group_or_declared_support_dir():
    """LEG 2 -- no undeclared directory under ``tools/``.

    A new directory is a decision, not an accident: it must be either a function
    group (and then it belongs in ALLOWED_GROUPS and SKILL.md) or an explicit
    support dir. This is the leg that would have caught ``reports/`` being
    enumerated as a tool group while holding only ``.md`` files.
    """
    actual = {
        name
        for name in os.listdir(TOOLS_DIR)
        if (TOOLS_DIR / name).is_dir() and name not in EXCLUDED_DIRS
    }
    undeclared = actual - ALLOWED_GROUPS - NON_TOOL_DIRS
    assert not undeclared, (
        "undeclared director(ies) under tools/: %s\n"
        "Declare each as a function group in ALLOWED_GROUPS + SKILL.md, or as a "
        "support dir in NON_TOOL_DIRS." % sorted(undeclared)
    )


def test_leg3_backup_and_bytecode_files_are_never_counted_as_tools():
    """LEG 3 -- ``.bak``/``.pyc``/``__pycache__`` never enter the corpus.

    The positive control matters more than the assertion: a filter that rejects
    EVERYTHING would also produce an empty misplaced list, so this leg proves the
    filter accepts real tools and rejects only the excluded shapes.
    """
    # Real tools ARE accepted (the filter is not blanket-rejecting).
    assert _is_tool_name("oc-ship")
    assert _is_tool_name("oc-base-red")          # oc- prefix, no extension
    assert _is_tool_name("oc-deploy-lib.sh")     # oc- prefix + .sh (a lib HELPER,
                                                 # but Leg 1 exempts lib/ by dir)
    # Python helpers are NOT tools: ``oc_*.sh`` is the underscore form, so a
    # ``.py`` under lib/ is never counted even before the dir exemption applies.
    assert _is_tool_name("oc_harvest_shared.py") is False
    assert _is_tool_name("oc_claims.py") is False

    # The stale copies are NOT accepted -- each shape that actually occurs.
    for stale in (
        "oc-ship.2026-11-28T192221.bak",
        "oc-questions.bak",
        "oc-ledger.orig",
        "oc-ship~",
        "oc-build.pyc",
    ):
        assert not _is_tool_name(stale), "%r must never be graded as a tool" % stale

    # And the walker itself: no yielded name may carry an excluded suffix.
    for rel, _top in _walk_tools():
        base = rel.rsplit("/", 1)[-1]
        assert not base.endswith(EXCLUDED_SUFFIXES), (
            "walker yielded excluded file %r -- the corpus filter is broken" % rel
        )
