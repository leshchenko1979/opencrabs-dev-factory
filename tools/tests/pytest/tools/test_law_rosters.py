"""The TWO law rosters must describe the SAME corpus — derived from disk (#376).

THE CLAIM
    ``oc-lint-laws`` ``DEFAULT_CORPUS`` (what the size/lint gate reads) and
    ``oc-ledger`` ``LAW_FILES`` (what the version stamp digests) name the same
    law, with a SHORT, DECLARED difference:

        README.md                 — partly the Toolsmith's tool-fleet surface
        tools/docs/RC-CONTRACT.md — the rc register, 10x over the 32 KiB cap

    Every other top-level ``*.md`` in the skill tree is law and belongs in both.

WHY A DERIVED GUARD AND NOT A LONGER COMMENT
    This roster pair went stale FIVE times (#47, #71, 2026-11-29, #351, #376),
    and every single occurrence was found by a human diffing ``ls *.md`` against
    the array. The class is not "someone forgot a name" — it is that a hardcoded
    list has no way to notice a NEW file, so the finding cost is paid by whoever
    happens to look next. This leg inverts that: the invariant is read off the
    disk, so a sixth split reddens the battery in the commit that makes it.

    Deliberately NOT a glob in the arrays themselves. ``reference-fleet-*.md``
    would fix today's seven and still miss the next rename that is not
    ``reference-fleet``-shaped, and it would silently absorb a file that ought to
    be EXCLUDED. The arrays stay explicit (a name is a claim that the file is
    live law); this leg is what makes forgetting one loud.

WHAT IT CANNOT SEE
    Both arrays are parsed from source text, so a reformat that breaks the
    regex reddens here rather than passing silently — that is intentional, and
    the parse legs below assert non-empty before anything else is compared.
"""

from __future__ import annotations

import re

import pytest

import conftest as cf

SKILL_DIR = cf.REPO_ROOT
LEDGER = cf.TOOLS_DIR / "state" / "oc-ledger"
LINTER = cf.TOOLS_DIR / "audit" / "oc-lint-laws"

# The declared, reasoned difference between the two rosters. Adding a name here
# is a LAW change (it takes a file out of one roster's coverage); the point of
# naming it in the test is that it cannot be done quietly.
CORPUS_ONLY = {"README.md", "tools/docs/RC-CONTRACT.md"}

# Top-level files that are NOT law and are deliberately in NEITHER roster.
# CHANGELOG.md is exempt from the size rule by its own ROTATION HEADER (an entry
# that ages out moves to the archive), so it is exempt by the rule's own
# mechanism rather than by a filename list — the exact shape #270 prescribes.
# Gating it would redden every legitimate release bump.
NOT_LAW = {"CHANGELOG.md"}


def _corpus():
    src = LINTER.read_text()
    m = re.search(r'^DEFAULT_CORPUS="(.*)"$', src, re.M)
    assert m, "could not parse DEFAULT_CORPUS out of oc-lint-laws"
    return m.group(1).split()


def _law_files():
    src = LEDGER.read_text()
    m = re.search(r"^LAW_FILES=\((.*?)^\)", src, re.S | re.M)
    assert m, "could not parse LAW_FILES out of oc-ledger"
    return m.group(1).split()


def _top_level_md():
    return sorted(p.name for p in SKILL_DIR.glob("*.md"))


def test_both_rosters_parse_non_empty():
    """A broken parse must redden HERE, not pass by comparing nothing."""
    assert len(_corpus()) >= 20, "DEFAULT_CORPUS parsed suspiciously short"
    assert len(_law_files()) >= 18, "LAW_FILES parsed suspiciously short"


def test_no_name_is_declared_twice():
    for name, roster in (("DEFAULT_CORPUS", _corpus()), ("LAW_FILES", _law_files())):
        dupes = sorted({x for x in roster if roster.count(x) > 1})
        assert not dupes, "%s declares %s more than once" % (name, dupes)


def test_every_roster_name_exists_on_disk():
    """PHANTOM direction: a declared name that is absent is a false claim."""
    missing = [n for n in set(_corpus()) | set(_law_files())
               if not (SKILL_DIR / n).is_file()]
    assert not missing, "rosters declare files that do not exist: %s" % sorted(missing)


def test_every_top_level_md_is_in_the_lint_corpus():
    """UNDECLARED direction — the one that bit five times, derived from disk."""
    undeclared = sorted(set(_top_level_md()) - set(_corpus()) - NOT_LAW)
    assert not undeclared, (
        "top-level law files absent from oc-lint-laws DEFAULT_CORPUS: %s\n"
        "If a file is genuinely NOT law, add it to NOT_LAW in this test with its "
        "reason; if it IS law, name it in BOTH rosters." % undeclared)


def test_no_law_file_is_also_declared_not_law():
    """NOT_LAW and the rosters are mutually exclusive — no contradictory claims."""
    overlap = sorted(NOT_LAW & (set(_corpus()) | set(_law_files())))
    assert not overlap, "%s is declared NOT_LAW and also rostered as law" % overlap



def test_the_rosters_differ_by_exactly_the_declared_set():
    """The whole invariant: same corpus, minus the two reasoned exclusions."""
    corpus, law = set(_corpus()), set(_law_files())
    assert law <= corpus, (
        "LAW_FILES names files the lint corpus does not hold (the digest covers "
        "what the linter does not gate): %s" % sorted(law - corpus))
    assert corpus - law == CORPUS_ONLY, (
        "the rosters diverge beyond the declared exclusions.\n"
        "  corpus-only, undeclared: %s\n  declared but now present in both: %s"
        % (sorted((corpus - law) - CORPUS_ONLY),
           sorted(CORPUS_ONLY - (corpus - law))))


@pytest.mark.parametrize("name", sorted(CORPUS_ONLY))
def test_each_declared_exclusion_is_still_out_of_the_law_roster(name):
    """A declared exclusion that has been quietly added back is stale law."""
    assert name not in set(_law_files()), (
        "%s is declared CORPUS_ONLY but is now in LAW_FILES — update CORPUS_ONLY "
        "in this test in the same change" % name)
