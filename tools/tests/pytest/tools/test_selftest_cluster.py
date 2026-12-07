"""The RC-cluster CROSS-CHECK — the one leg left of the former selftest cluster.

WHAT THIS MODULE USED TO BE, AND WHY THE PER-TOOL DRIVES ARE GONE
-----------------------------------------------------------------
Until 2026-12-07 this module also drove thirteen ``run_selftest <tool>`` legs
(§15, §20, §21, §28, §31, §36–§42, §54 of the retired ``run.sh``) as two
parametrised tests, a fast half and a ``slow``-marked half. Its docstring
justified the duplication by claiming the README was FALSE when it said those
selftests were "covered by the parametrized ``run_selftest`` legs in
``test_tool_contracts.py``", and that thirteen selftests were therefore "ported
NOWHERE".

That justification did not survive the tree it was written against. All thirteen
tools it listed are driven, by name, from ``test_tool_wrappers.py``'s ``TOOLS``
table — the blanket, which runs each tool's ``--selftest`` and asserts rc 0.
Checked tool-by-tool on 2026-12-07: every one of the thirteen appears in
``TOOLS``, so every one was being run TWICE per battery — once by the blanket
and once here, at the same or a looser bound. The section numbers in the old
docstring (``run.sh`` §15, §20, …) are archaeology: ``run.sh`` no longer exists,
and ``pytest.ini`` states the shell harness is retired.

So the per-tool drives were deleted as duplicate subprocess cost. Measured
2026-12-07: this module's fast half alone took 31.6 s serial, ``oc-wt`` being
22 s of it, and the blanket already pays for the same thirteen selftests.

WHAT REMAINS, AND WHY IT IS NOT VACUOUS
---------------------------------------
One leg: ``test_every_listed_section_has_a_selftest_leg``. It is the CROSS-CHECK
— the one thing the blanket cannot do for itself. ``test_usage_rc.py`` owns the
ARGV half of the RC cluster: one cheap ``<tool> <bad argv> -> rc N`` assertion
per section, in ``RC_CASES``. The blanket owns the ``--selftest`` half. Neither
module can see the other's table, so a section can keep its argv leg while
silently losing its selftest leg (or the reverse) and both files stay green.

This leg closes that gap: every section named in ``RC_CASES`` must resolve to a
``--selftest`` owner, and the owner is checked to actually drive that tool.
Today all sixteen sections resolve to the blanket (``test_tool_wrappers.py``);
``SELFTEST_OWNER`` is the place to record a section that legitimately lives
somewhere else, so "covered elsewhere" keeps an address instead of becoming the
hand-wave this module was written to kill.

It is a table-to-table assertion, not a re-run: it costs milliseconds and cannot
fail for load reasons, which is why it is the part that survives.
"""

from __future__ import annotations

import pathlib

# The module whose ``TOOLS`` table drives every RC-cluster tool's ``--selftest``.
BLANKET_OWNER = "test_tool_wrappers.py"

# Sections in ``RC_CASES`` whose ``--selftest`` leg is NOT in the blanket. EMPTY
# today — all sixteen are blanket-driven. A section that moves to a bespoke
# module belongs here with that module's filename, or the cross-check below
# reports it as uncovered (which is the point: silence is not coverage).
SELFTEST_OWNER = {}


def _module_exists(name):
    return (pathlib.Path(__file__).resolve().parent / name).is_file()


def test_every_listed_section_has_a_selftest_leg():
    """Every ``RC_CASES`` section's tool has a ``--selftest`` leg somewhere named.

    Both directions of the drift are caught: a section that keeps its argv legs
    but loses its selftest leg, and a ``SELFTEST_OWNER`` entry that names a
    section no longer in ``RC_CASES`` or a module that is not in the tree.
    """
    from test_usage_rc import RC_CASES
    from test_tool_wrappers import TOOLS

    blanket = {t for t, _ in TOOLS}
    # A section may carry several argv rows (§40, §41); the tool is the same in
    # each, so the first row's tool is the section's tool.
    tool_of = {}
    for row in RC_CASES:
        tool_of.setdefault(row[0], row[1])

    assert tool_of, "RC_CASES is empty — this cross-check would pass vacuously"
    assert blanket, (
        "%s.TOOLS is empty — nothing in the gate drives a --selftest, so every "
        "section would be uncovered and this assertion would be meaningless"
        % BLANKET_OWNER)

    uncovered = [
        "§%s (%s)" % (sec, tool_of[sec])
        for sec in sorted(tool_of)
        if sec not in SELFTEST_OWNER and tool_of[sec] not in blanket
    ]
    assert not uncovered, (
        "RC_CASES sections whose tool has no --selftest leg in %s and no "
        "SELFTEST_OWNER entry: %s" % (BLANKET_OWNER, ", ".join(uncovered)))

    for sec, owner in SELFTEST_OWNER.items():
        assert sec in tool_of, (
            "SELFTEST_OWNER names §%s -> %s but §%s has no RC_CASES row"
            % (sec, owner, sec))
        assert _module_exists(owner), (
            "SELFTEST_OWNER names §%s -> %s but no such module sits beside "
            "this one" % (sec, owner))
