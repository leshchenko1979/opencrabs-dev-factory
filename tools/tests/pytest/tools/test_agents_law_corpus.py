"""The AGENTS.md law-file population is DERIVED, and derived from ONE place (#377).

THE CLAIM
    Both law rosters now cover the ``AGENTS.md`` brain files — the single most
    expensive law in the system, injected into every turn of every session —
    and they get that population from the SAME helper
    (``tools/lib/oc-law-corpus.sh``), never from a second hardcoded list.

WHY THIS TEST EXISTS AT ALL
    ``test_law_rosters.py`` guards the DECLARED halves (the skill-relative names
    in ``DEFAULT_CORPUS`` and ``LAW_FILES``). Measured 2026-12-13, both arrays
    named ZERO AGENTS members::

        DEFAULT_CORPUS n=21   members matching AGENTS: []
        LAW_FILES      n=19   members matching AGENTS: []

    while the ops ``AGENTS.md`` had reached 46,294 B — 13,526 B past the 32,768 B
    cap the #270 rule sets — and no gate ever said so. The roster went stale five
    times (#47, #71, 2026-11-29, #351, #376) and every occurrence was found by a
    human diffing ``ls *.md`` against an array. A list cannot notice a file it was
    never told about, so the population is read off the disk instead.

WHAT THIS PINS
    1. The helper exists and derives the shape it claims (home + per-profile).
    2. BOTH tools source it — a second derivation would drift from the first the
       day a profile layout changed, which is the defect the invariant exists to
       catch. This leg is the reason the helper is one file and not two copies.
    3. The derivation is covered by the real gates: ``--corpus`` reports a
       non-zero AGENTS membership and the resolved corpus CONTAINS those files.

    Every leg is HERMETIC: ``OC_LAW_AGENTS_HOME`` points the derivation at a temp
    tree, so nothing here reads (or depends on) the box's live brain files.
"""

from __future__ import annotations

import os
import subprocess

import conftest as cf

SKILL_DIR = cf.REPO_ROOT
LEDGER = cf.TOOLS_DIR / "state" / "oc-ledger"
LINTER = cf.TOOLS_DIR / "audit" / "oc-lint-laws"
HELPER = cf.TOOLS_DIR / "lib" / "oc-law-corpus.sh"


def _agents_home(tmp_path):
    """A brain tree shaped like the real one: a home AGENTS.md plus two profiles."""
    root = tmp_path / "brain"
    (root / "profiles" / "ops").mkdir(parents=True)
    (root / "profiles" / "family").mkdir(parents=True)
    (root / "AGENTS.md").write_text("# home AGENTS\n")
    (root / "profiles" / "ops" / "AGENTS.md").write_text("# ops AGENTS\n")
    (root / "profiles" / "family" / "AGENTS.md").write_text("# family AGENTS\n")
    return root


def _derive(root):
    """Run the helper's own listing under a fixture home; return the paths it names."""
    env = dict(os.environ, OC_LAW_AGENTS_HOME=str(root))
    out = subprocess.run(
        ["bash", "-c", '. "$1"; oc_law_agents_files', "_", str(HELPER)],
        capture_output=True, text=True, env=env, check=True,
    ).stdout
    return [ln for ln in out.splitlines() if ln.strip()]


def test_the_helper_exists_and_is_the_one_derivation():
    """Both rosters source the SAME file. Two copies would drift — that is the point."""
    assert HELPER.is_file(), "the shared derivation helper is missing: %s" % HELPER
    for tool, name in ((LEDGER, "oc-ledger"), (LINTER, "oc-lint-laws")):
        src = tool.read_text()
        assert "oc-law-corpus.sh" in src, (
            "%s does not source the shared AGENTS derivation; a second copy is "
            "the drift the roster invariant exists to catch" % name)


def test_the_derivation_finds_home_and_every_profile(tmp_path):
    """The population is a DISK READ: home plus each profile, nothing declared."""
    root = _agents_home(tmp_path)
    got = _derive(root)
    assert got == sorted([
        str(root / "AGENTS.md"),
        str(root / "profiles" / "family" / "AGENTS.md"),
        str(root / "profiles" / "ops" / "AGENTS.md"),
    ]), "derivation did not name home + both profiles: %r" % got


def test_a_new_profile_is_covered_with_no_code_change(tmp_path):
    """The half a declared list structurally cannot do, and the reason it rotted."""
    root = _agents_home(tmp_path)
    before = len(_derive(root))
    (root / "profiles" / "third").mkdir()
    (root / "profiles" / "third" / "AGENTS.md").write_text("# third AGENTS\n")
    assert len(_derive(root)) == before + 1, (
        "a newly created profile was not covered — the population is not derived")


def test_an_empty_root_derives_nothing_and_does_not_fail(tmp_path):
    """A tree with no profiles is legitimately empty; that is a probe, not silence."""
    assert _derive(tmp_path / "no-such-root") == []


def test_the_linter_corpus_actually_CONTAINS_the_derived_files(tmp_path):
    """Reporting the population is not covering it — the resolved corpus must hold it.

    ``--corpus`` is the gate describing itself, so it must read the SHIPPING
    ``DEFAULT_CORPUS``; only the brain root is redirected, which is what keeps
    this leg hermetic without making it vacuous.
    """
    root = _agents_home(tmp_path)
    env = dict(os.environ, OC_LAW_AGENTS_HOME=str(root))
    proc = subprocess.run(["bash", str(LINTER), "--corpus"],
                          capture_output=True, text=True, env=env)
    assert proc.returncode == 0, "oc-lint-laws --corpus failed: %s" % proc.stderr
    out = proc.stdout
    # The count line is the load-bearing half: a derivation that silently
    # resolved nothing would otherwise read exactly like a clean corpus.
    assert "AGENTS-derived: 3 derived AGENTS.md member(s)" in out, (
        "the derived population count is missing or wrong:\n%s" % out)
    # …and the DECLARED half still names zero AGENTS members, which is what
    # proves the two populations stayed separate (merging them would re-open
    # law_digest's absent-declared-name refusal on a missing brain dir).
    assert "members matching AGENTS: 0" in out, (
        "the declared corpus was patched to include AGENTS names; the derived "
        "half must stay a separate population:\n%s" % out)
    # ANTI-VACUITY: each derived file appears in the RESOLVED corpus listing.
    resolved = out.split("resolved corpus", 1)[-1]
    for p in _derive(root):
        assert p in resolved, (
            "derived file %s is reported but not in the corpus the gates read:\n%s"
            % (p, out))


def test_the_ledger_digest_covers_the_derived_population(tmp_path):
    """An AGENTS.md edit must MOVE the law digest, or the stamp is blind to it.

    This is the #377 defect in its own words: ``LAW_FILES n=19 members matching
    AGENTS: []`` meant an edit to the most expensive law file in the system moved
    no digest, and ``check-version`` reported "all fields agree" while the law
    underneath had changed.
    """
    root = _agents_home(tmp_path)
    # A fixture skill dir carrying every DECLARED law name, so law_digest does not
    # refuse for an unrelated reason (a missing declared file is rc 4).
    import re
    skill = tmp_path / "skill"
    (skill / "tools" / "tests").mkdir(parents=True)
    src = LEDGER.read_text()
    m = re.search(r"^LAW_FILES=\((.*?)^\)", src, re.S | re.M)
    assert m, "could not parse LAW_FILES out of oc-ledger"
    for name in m.group(1).split():
        p = skill / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("# fixture law: %s\n" % name)

    def digest():
        env = dict(os.environ,
                   OC_LAW_AGENTS_HOME=str(root),
                   OC_SKILL_DIR=str(skill),
                   OC_LEDGER=str(tmp_path / "ledger.json"),
                   OC_TOOLS_NOLOG="1")
        (tmp_path / "ledger.json").write_text('{"workers":[],"events":[]}\n')
        out = subprocess.run(["bash", str(LEDGER), "law-digest", "--json"],
                             capture_output=True, text=True, env=env)
        assert out.returncode in (0, 1), (
            "law-digest failed unexpectedly (rc %s): %s" % (out.returncode, out.stderr))
        import json
        return json.loads(out.stdout)["current"]

    before = digest()
    (root / "AGENTS.md").write_text("# home AGENTS — EDITED\n")
    after_home = digest()
    assert after_home != before, (
        "editing the home AGENTS.md did not move the law digest (#377)")

    (root / "profiles" / "ops" / "AGENTS.md").write_text("# ops AGENTS — EDITED\n")
    after_profile = digest()
    assert after_profile != after_home, (
        "editing a PROFILE's AGENTS.md did not move the law digest — the key must "
        "be profile-qualified, not a bare basename")
