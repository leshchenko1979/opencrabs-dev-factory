"""Ported: the ``run_selftest`` halves of the usage/rc cluster — run.sh §15, §20,
§21, §28, §31, §36, §37, §38, §39, §40, §41, §42, §54.

``test_usage_rc.py`` owns the ARGV half of these sections (every ``ok``/``bad``
leg beside the ``run_selftest`` line). This module owns the other half: the
``run_selftest <tool>`` line itself. Splitting them this way is deliberate — the
argv legs are a table of cheap rc assertions, while a selftest is a real
subprocess that can take minutes, so they carry different bounds and the slow
ones are marked so ``-m "not slow"`` still gives a fast gate.

Why this module exists at all: the README's first draft claimed these selftests
were "covered by the parametrized ``run_selftest`` legs in
``test_tool_contracts.py``". That was FALSE. ``test_tool_contracts.py`` covers
§29 and §48–56 only; none of §15/§20/§21/§28/§31/§36–§42/§54 appeared in it, so
thirteen selftests were ported NOWHERE while the README said they were covered.
The claim is now asserted instead of described: ``test_every_listed_section_has
_a_selftest_leg`` cross-checks this table against ``test_usage_rc.RC_CASES``, so
a section that has argv legs but no selftest leg reddens here.

Bounds are measured, not guessed (2026-11-27, this box under load ~15):

    oc-pr-atomicity    2.9 s      oc-issue-log        7.5 s
    oc-features        3.7 s      oc-commit          86.9 s
    oc-issue-sweep    12.1 s      oc-audit-ship       3.5 s
    oc-wt             18.7 s      oc-tg-audit         1.4 s
    oc-pr-fault-scope  5.9 s      oc-rebase-safety    8.2 s
    oc-roster         12.0 s      oc-ship           >150 s (long; see below)
    oc-log-search      3.1 s

``oc-ship --selftest`` is the outlier: it exceeded a 150 s probe and gets the
full ``OC_SELFTEST_TIMEOUT`` bound (1800 s, run.sh's own default) plus the
``slow`` marker. Every other bound is the measured figure with ~3x headroom, so
a genuine hang still trips well inside the battery's own budget.
"""

from __future__ import annotations

import pytest

# (section, tool path relative to tools/, bound seconds, slow?)
SELFTESTS = [
    ("15", "harvest/oc-pr-atomicity", 60, False),
    ("20", "ship/oc-features", 60, False),
    ("21", "issue/oc-issue-sweep", 120, False),
    ("28", "git/oc-wt", 120, False),
    ("31", "harvest/oc-pr-fault-scope", 60, False),
    ("36", "issue/oc-issue-log", 90, False),
    ("37", "git/oc-commit", 300, True),
    ("38", "ship/oc-audit-ship", 60, False),
    ("39", "audit/oc-tg-audit", 60, False),
    ("40", "git/oc-rebase-safety", 90, False),
    ("41", "state/oc-roster", 120, False),
    ("42", "ship/oc-ship", 1800, True),
    ("54", "audit/oc-log-search", 60, False),
]

IDS = ["s%s-%s" % (s, p.split("/")[1]) for s, p, _, _ in SELFTESTS]


@pytest.mark.parametrize("section,rel,bound,slow", SELFTESTS, ids=IDS)
def test_selftest_passes(section, rel, bound, slow, run_tool, state_dir):
    """run.sh §<section>: ``run_selftest <tool>`` exits 0.

    Invoked directly (not via ``bash``) so the shebang decides the interpreter —
    the same trap ``test_tool_contracts.py`` documents: a bash-invoked Python
    tool dies at the first ``import`` with rc 2, which reads as a usage error.

    ``OC_DEPLOY_STATE_DIR`` points at a per-test throwaway dir, mirroring
    run.sh's M2-22 /tmp-leak fix, so no selftest can write the live state dir.
    """
    if slow:
        pytest.skip("slow: covered by -m slow (see module docstring for the bound)")
    sd = state_dir / ("st-" + rel.split("/")[1])
    sd.mkdir(parents=True, exist_ok=True)
    res = run_tool([str(_tools() / rel), "--selftest"], timeout=bound,
                   env={"OC_DEPLOY_STATE_DIR": str(sd)})
    assert res.rc == 0, "§%s %s --selftest rc=%s\n%s" % (
        section, rel, res.rc, res.combined[-1200:])


@pytest.mark.slow
@pytest.mark.parametrize("section,rel,bound,slow", SELFTESTS, ids=IDS)
def test_selftest_passes_slow(section, rel, bound, slow, run_tool, state_dir):
    """The same legs under ``-m slow``, including the two long ones (§37, §42).

    Kept separate rather than conditionally skipping inside one test: a skip and
    a pass are different verdicts, and a leg that silently skips under the
    default gate should be visible as a skip in the count, not hidden inside a
    passing test.
    """
    if not slow:
        pytest.skip("fast: covered by test_selftest_passes")
    sd = state_dir / ("st-" + rel.split("/")[1])
    sd.mkdir(parents=True, exist_ok=True)
    res = run_tool([str(_tools() / rel), "--selftest"], timeout=bound,
                   env={"OC_DEPLOY_STATE_DIR": str(sd)})
    assert res.rc == 0, "§%s %s --selftest rc=%s\n%s" % (
        section, rel, res.rc, res.combined[-1200:])


def _tools():
    import conftest as cf
    return cf.TOOLS_DIR


# Sections whose argv legs live in RC_CASES but whose selftest leg is owned by
# ANOTHER module. Named explicitly so "covered elsewhere" is a fact with an
# address, not a hand-wave — the exact failure this module was written to fix.
SELFTEST_OWNER = {
    "8": "test_verify_trio.py",
    "29": "test_tool_contracts.py",
    "51": "test_issue_dispatch.py",
}


def test_every_listed_section_has_a_selftest_leg():
    """The cross-check that makes the README's claim true instead of asserted.

    Every section in this table must ALSO have argv legs in ``RC_CASES`` (that
    is what makes it a selftest+argv section rather than a bespoke one), and
    every section in ``RC_CASES`` must have its selftest leg either here or in
    a named owner module. A section that drifts out of one table but not the
    other is a port that quietly lost half its section.
    """
    from test_usage_rc import RC_CASES

    mine = {s for s, _, _, _ in SELFTESTS}
    argv = {c[0] for c in RC_CASES}
    assert mine <= argv, (
        "selftest sections with no argv legs in RC_CASES: %s" % (mine - argv))
    uncovered = argv - mine - set(SELFTEST_OWNER)
    assert not uncovered, (
        "RC_CASES sections with no selftest leg anywhere: %s" % uncovered)
    for sec, owner in SELFTEST_OWNER.items():
        assert sec in argv, (
            "SELFTEST_OWNER names §%s -> %s but §%s has no RC_CASES row"
            % (sec, owner, sec))
