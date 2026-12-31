"""The AGENTS.md law-file population is DECLARED, and declared in ONE place (#377/#406).

THE CLAIM
    Both law rosters cover the ``AGENTS.md`` brain files — the single most
    expensive law in the system, injected into every turn of every session — and
    they get that population from the SAME helper
    (``tools/lib/oc-law-corpus.sh``), never from a second hardcoded list.

WHY THIS TEST EXISTS AT ALL
    ``test_law_rosters.py`` guards the DECLARED halves (the skill-relative names
    in ``DEFAULT_CORPUS`` and ``LAW_FILES``). Measured 2026-12-13, both arrays
    named ZERO AGENTS members::

        DEFAULT_CORPUS n=21   members matching AGENTS: []
        LAW_FILES      n=19   members matching AGENTS: []

    while the ops ``AGENTS.md`` had reached 46,294 B — 13,526 B past the 32,768 B
    cap the #270 rule sets — and no gate ever said so.

WHY DECLARED AND NOT DISCOVERED (#406)
    #377 closed the hole by reading the population off the disk::
        "$root/AGENTS.md" "$root"/profiles/*/AGENTS.md
    Measured 2026-12-16 across the 9 profile dirs on this box: FOUR were test
    artefacts (oc1263probe, oc348probe, smoke845, smoke857) and THREE of those
    carried a real config.toml AND a session db — so "has config.toml" and "has
    a db" are both refuted as predicates. The glob did not care: creating a
    scratch profile moved the digest and flipped ``check-version`` to MISMATCH /
    UNBUMPED-LAW with no law change, and deleting it flipped back.

    Membership is therefore a committed LIST in the helper (``ops``, ``family``;
    evidence for each in the commit that introduced it), resolved under whichever
    root ``OC_LAW_AGENTS_HOME`` names. The default profile's ``$root/AGENTS.md``
    stays a member unconditionally — it is unique, so it needs no membership
    test.

WHAT THIS PINS
    1. The helper exists and both tools source it (one home, not two copies).
    2. The roster is DECLARED, not read off the disk: a profile dir on disk that
       the roster does not name does NOT join the population — even when it
       carries an AGENTS.md, a config.toml and a session db.
    3. A ROSTERED profile does join, and the resolved corpus CONTAINS it.
    4. Membership lives in the helper — the list is parsed out of its source, so
       an enrolment is an edit there and nowhere else.
    5. The hermetic seam still works: ``OC_LAW_AGENTS_HOME`` points resolution at
       a fixture tree, so nothing here reads the box's live brain files.

REMAINS RED (stated, not hidden): the default profile's ``~/.opencrabs/AGENTS.md``
    is a member unconditionally and sits outside this repo, so an edit to it can
    still move the digest without a skill bump. #406 covers the profile half only.

#406 RESIDUE (owner ruling 2026-12-31): the roster now answers TWO questions.
    LINT (``oc_lint_laws``) keeps every declared member — the 32 KiB cap and the
    citation sweep must catch an oversize brain wherever it lives. THE DIGEST
    (``oc-ledger``'s ``law_digest``) covers only THIS skill's own profile, so a
    foreign agent editing its own brain (the default profile's home file was
    edited four times in the fortnight before the ruling) no longer mints a
    release here.
"""

from __future__ import annotations

import os
import re
import subprocess

import conftest as cf

SKILL_DIR = cf.REPO_ROOT
LEDGER = cf.TOOLS_DIR / "state" / "oc-ledger"
LINTER = cf.TOOLS_DIR / "audit" / "oc-lint-laws"
HELPER = cf.TOOLS_DIR / "lib" / "oc-law-corpus.sh"


def _roster():
    """The declared list, parsed out of the helper's source.

    This is the ONLY way a profile is enrolled, so the parse doubles as the
    assertion that membership lives in code: an array in a script, not a
    directory listing.
    """
    src = HELPER.read_text()
    m = re.search(r"^OC_LAW_AGENTS_PROFILES=\((.*?)^\)", src, re.S | re.M)
    assert m, "could not parse OC_LAW_AGENTS_PROFILES out of the helper"
    names = [ln.strip() for ln in m.group(1).splitlines() if ln.strip()]
    assert names, "the declared roster parsed as empty"
    return names


def _agents_home(tmp_path):
    """A brain tree shaped like the real one: a home AGENTS.md plus roster members.

    `ops` and `family` are the two names the shipped roster declares. They must
    be present for the roster legs to have something to resolve; the probe dirs
    are added per-leg by the tests that need them.
    """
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


def test_the_helper_exists_and_is_the_one_declaration():
    """Both rosters source the SAME file. Two copies would drift — that is the point."""
    assert HELPER.is_file(), "the shared roster helper is missing: %s" % HELPER
    for tool, name in ((LEDGER, "oc-ledger"), (LINTER, "oc-lint-laws")):
        src = tool.read_text()
        assert "oc-law-corpus.sh" in src, (
            "%s does not source the shared AGENTS roster; a second copy is "
            "the drift the roster invariant exists to catch" % name)


def test_membership_is_declared_in_the_helper_not_read_off_the_disk():
    """The roster is a list in code: a committed array, parseable from source.

    A regex parse that fails reddens here rather than passing silently, so a
    reformat cannot quietly turn the list into a discovery predicate.
    """
    names = _roster()
    assert "ops" in names, "the roster must name the profile that owns this tree"
    assert len(names) >= 2, "roster parsed suspiciously short: %r" % names
    assert sorted(set(names)) == sorted(names), (
        "the roster declares a duplicate profile name: %r" % names)
    # A glob or a discovery predicate in the array would be the #406 defect
    # spelled as data; the names are literal directory names.
    bad = [n for n in names if any(ch in n for ch in "*?[]/")]
    assert not bad, "roster names must be literal profile dir names, got %r" % bad


def test_the_derivation_finds_home_and_the_rostered_profiles(tmp_path):
    """The population is home + the declared members, and nothing else."""
    root = _agents_home(tmp_path)
    got = _derive(root)
    # Compared as a set: the roster's print order is not load-bearing, and an
    # assertion on order would redden under a glob mutant for the wrong reason
    # (the glob sorts; the roster does not).
    assert sorted(got) == sorted([
        str(root / "AGENTS.md"),
        str(root / "profiles" / "ops" / "AGENTS.md"),
        str(root / "profiles" / "family" / "AGENTS.md"),
    ]), "population is not home + the two declared profiles: %r" % got


def test_an_unlisted_profile_on_disk_does_NOT_join_the_population(tmp_path):
    """#406 THE DEFECT. A profile dir the roster does not name stays out.

    The probe carries everything a discovery predicate might use — an AGENTS.md,
    a real config.toml and a session db — because the 2026-12-16 measurement
    refuted both "has config.toml" and "has a db" as membership tests.
    """
    root = _agents_home(tmp_path)
    before = _derive(root)
    probe = root / "profiles" / "oc9999probe"
    probe.mkdir()
    (probe / "AGENTS.md").write_text("# probe AGENTS — must NOT join\n")
    (probe / "config.toml").write_text(
        '[agent]\napproval_policy = "auto-always"\n')
    (probe / "opencrabs.db").write_text("not-a-db")
    after = _derive(root)
    assert after == before, (
        "an UNLISTED profile on disk joined the population — the disk is "
        "deciding membership again (#406): %r" % after)
    assert not any("oc9999probe" in p for p in after), (
        "the probe profile is named in the population: %r" % after)


def test_a_rostered_member_IS_in_the_population(tmp_path):
    """The positive half: a DECLARED profile joins (the #406 control).

    Without this leg the previous one could pass because the population ignored
    profile dirs wholesale — which would be the #377 hole reopened.
    """
    root = _agents_home(tmp_path)
    got = _derive(root)
    for name in _roster():
        p = str(root / "profiles" / name / "AGENTS.md")
        if (root / "profiles" / name / "AGENTS.md").is_file():
            assert p in got, (
                "a profile the roster DECLARES did not join the population: %s" % p)


def test_enrolment_is_one_edit_to_the_roster(tmp_path):
    """Declaring a name is what enrols a profile — not its presence on disk.

    Proven by resolving the SAME tree twice: once under the shipped roster (the
    probe stays out) and once under a roster that names it (it joins). The only
    difference between the two runs is the list.
    """
    root = _agents_home(tmp_path)
    probe = root / "profiles" / "scratch"
    probe.mkdir()
    (probe / "AGENTS.md").write_text("# scratch AGENTS\n")
    out_shipped = _derive(root)
    assert str(probe / "AGENTS.md") not in out_shipped, (
        "the unlisted scratch profile joined under the shipped roster")

    env = dict(os.environ, OC_LAW_AGENTS_HOME=str(root))
    out_declared = subprocess.run(
        ["bash", "-c",
         '. "$1"; OC_LAW_AGENTS_PROFILES=(ops family scratch); oc_law_agents_files',
         "_", str(HELPER)],
        capture_output=True, text=True, env=env, check=True,
    ).stdout
    assert str(probe / "AGENTS.md") in out_declared.splitlines(), (
        "declaring the profile in the roster did not enrol it:\n%s" % out_declared)


def test_an_empty_root_resolves_nothing_and_does_not_fail(tmp_path):
    """A tree with no profiles is legitimately empty; that is a probe, not silence."""
    assert _derive(tmp_path / "no-such-root") == []


def test_a_fixture_root_without_the_rostered_dirs_resolves_only_home(tmp_path):
    """The hermetic seam, one level down: the roster is resolved UNDER the root.

    A fixture that provides only a home AGENTS.md gets exactly one member — the
    roster names do not conjure files that are not there, and a fixture dir
    named outside the roster is not consulted.
    """
    root = tmp_path / "brain"
    root.mkdir()
    (root / "AGENTS.md").write_text("# home AGENTS\n")
    (root / "profiles" / "unlisted").mkdir(parents=True)
    (root / "profiles" / "unlisted" / "AGENTS.md").write_text("# unlisted\n")
    assert _derive(root) == [str(root / "AGENTS.md")]


def test_the_linter_corpus_actually_CONTAINS_the_declared_files(tmp_path):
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
    # The count line is the load-bearing half: a resolver that silently returned
    # nothing would otherwise read exactly like a clean corpus.
    assert "AGENTS-roster: 3 declared AGENTS.md member(s)" in out, (
        "the declared population count is missing or wrong:\n%s" % out)
    # …the roster itself must be printable, so an enrolment is visible from the
    # gate and not only from the source.
    assert "DECLARED AGENTS roster: ops family" in out, (
        "the declared roster is not printed by --corpus:\n%s" % out)
    # …and the DECLARED half still names zero AGENTS members, which is what
    # proves the two populations stayed separate (merging them would re-open
    # law_digest's absent-declared-name refusal on a missing brain dir).
    assert "members matching AGENTS: 0" in out, (
        "the declared corpus was patched to include AGENTS names; the roster "
        "half must stay a separate population:\n%s" % out)
    # ANTI-VACUITY: each resolved file appears in the corpus listing.
    resolved = out.split("resolved corpus", 1)[-1]
    for p in _derive(root):
        assert p in resolved, (
            "declared file %s is reported but not in the corpus the gates read:\n%s"
            % (p, out))


def test_the_ledger_digest_covers_the_declared_population(tmp_path):
    """An AGENTS.md edit must MOVE the law digest, or the stamp is blind to it.

    This is the #377 defect in its own words: ``LAW_FILES n=19 members matching
    AGENTS: []`` meant an edit to the most expensive law file in the system moved
    no digest, and ``check-version`` reported "all fields agree" while the law
    underneath had changed. The #406 half is pinned beside it: a profile the
    roster does not name must NOT move the digest.
    """
    root = _agents_home(tmp_path)
    # A fixture skill dir carrying every DECLARED law name, so law_digest does not
    # refuse for an unrelated reason (a missing declared file is rc 4).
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
    assert after_home == before, (
        "editing the home AGENTS.md MOVED the law digest — that file belongs to "
        "the default profile's agent, not to this skill (#406 residue, owner "
        "ruling 2026-12-31): a foreign brain edit must not mint a version here")

    (root / "profiles" / "family" / "AGENTS.md").write_text(
        "# family AGENTS — EDITED\n")
    after_family = digest()
    assert after_family == after_home, (
        "editing ANOTHER profile's AGENTS.md moved the digest — it is a LINT "
        "roster member, not this skill's law (#406 residue)")

    (root / "profiles" / "ops" / "AGENTS.md").write_text("# ops AGENTS — EDITED\n")
    after_profile = digest()
    assert after_profile != after_family, (
        "editing the OWNING profile's AGENTS.md did not move the law digest — the "
        "control: without it the two legs above could pass because the roster "
        "stopped resolving at all")

    # #406: a profile OUTSIDE the roster must not move the digest, whatever it
    # puts on disk. This is the scratch-profile flip the disk glob allowed.
    probe = root / "profiles" / "oc9999probe"
    probe.mkdir()
    (probe / "AGENTS.md").write_text("# probe AGENTS — NOT rostered\n")
    (probe / "config.toml").write_text(
        '[agent]\napproval_policy = "auto-always"\n')
    (probe / "opencrabs.db").write_text("not-a-db")
    assert digest() == after_profile, (
        "an UNLISTED profile's AGENTS.md moved the law digest — a scratch dir "
        "can still flip check-version (#406)")
