"""``oc-skill validate`` — SKILL.md frontmatter validation (plan step 7, #1314).

THE CONTRACT
    Six checks, ported from ``agentskills/agentskills`` ``skills-ref validate``
    without its third-party YAML dependency (``tools/`` is stdlib-only here):

      1  SKILL.md exists in the directory                            ERROR
      2  frontmatter fenced by ``---`` and parses as a mapping       ERROR
      3  ``name`` present, <=64 chars, [a-z0-9-], no edge/double -   ERROR
      4  ``description`` present, non-empty, <=1024 chars            ERROR
      5  ``name`` equals the containing directory name               WARNING (error under --strict)
      6  no unknown top-level frontmatter keys                       WARNING (error under --strict)
      7  ``description`` <= 200 chars — our per-turn index budget    WARNING (error under --strict)

    rc 0 = no errors (warnings allowed) · rc 1 = at least one error ·
    rc 2 = usage, a bad path, or **ZERO SKILLS CHECKED**.

NEVER PASSES VACUOUSLY
    A run over an empty directory is rc 2, never rc 0. "Nothing was checked" and
    "everything is clean" must not be the same verdict — the leg below is the
    one that catches a silent empty walk (a tool whose predicate broke returns
    a clean verdict over zero skills and looks green forever).

WHY LEG 5/6 ARE WARNINGS IS A MEASUREMENT, NOT TIMIDITY
    On the live corpus (97 skills, 2026-12-29) FIVE skills carry a ``name`` that
    is not their directory's and 47 carry a non-standard top-level key
    (``globs``, ``version``, ``author``, ``alwaysApply``, ...). Making either an
    error makes the corpus permanently red, and a permanently red tool is a
    muted tool — the exact failure mode plan step 7 names. ``--strict`` escalates
    them for anyone who wants the hard reading.

EVERY LEG HAS A POSITIVE CONTROL
    Each ``rc == 1`` leg ships with the SAME fixture minus the defect at rc 0
    (``test_clean_skill_is_rc0`` / ``test_rule5_mismatch_is_only_a_warning``), so
    a tool that returned 1 for everything could not pass this module. Every
    invocation goes through the ``run_tool`` fixture (hard process-group bound,
    no live state) and every fixture is built in ``tmp_path``.
"""

from __future__ import annotations

import json

import pytest

import conftest as cf

TOOL = cf.TOOLS_DIR / "audit" / "oc-skill"

GOOD_NAME = "demo-skill"
GOOD_DESC = "a fixture skill used by the battery"

# The pass count the tool's own selftest reports. A FLOOR, never an exact total:
# an exact number reddens on every legitimate new leg and the tempting repair is
# to lower it, which is how a leg gets deleted.
SELFTEST_FLOOR = 30


@pytest.fixture
def skill_tree(tmp_path):
    """Build a skills ROOT with the named skills; returns ``(root, write)``."""
    root = tmp_path / "skills"
    root.mkdir()

    def write(dirname, body):
        d = root / dirname
        d.mkdir(parents=True, exist_ok=True)
        (d / "SKILL.md").write_text(body, encoding="utf-8")
        return d

    return root, write


def _skill_md(name, description=GOOD_DESC, extra=""):
    return "---\nname: %s\ndescription: %s\n%s---\n\n# body\n" % (
        name, description, extra)


def test_python_tools_are_not_run_through_bash():
    """The interpreter guard behind every leg here.

    ``bash tools/audit/oc-skill --selftest`` dies at the first ``import`` with
    rc 2 — the SAME rc as a usage error — so a bash-invoked usage leg would
    PASS while the tool never ran. This asserts the shebang, which is the fact
    that makes direct invocation correct (``test_tool_contracts.py`` owns the
    fleet-wide version of this check for the tools it enumerates).
    """
    with TOOL.open(encoding="utf-8", errors="replace") as fh:
        head = fh.readline()
    assert "python" in head, (
        "%s starts with %r, not a python shebang" % (TOOL.name, head.strip()))


def test_clean_skill_is_rc0(skill_tree, run_tool):
    """POSITIVE CONTROL: a well-formed skill validates clean and rc 0."""
    root, write = skill_tree
    write(GOOD_NAME, _skill_md(GOOD_NAME))
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 0, "a clean skill is rc=%s, want 0\n%s" % (
        res.rc, res.combined[-1000:])
    assert "1 skill(s) checked" in res.out, (
        "the ok line does not report the skill it checked:\n%s" % res.combined[-800:])
    assert "0 error(s)" in res.out, "clean run reports an error:\n%s" % res.combined[-800:]


def test_bad_name_charset_is_rc1_naming_rule3(skill_tree, run_tool):
    """Rule 3 ERROR, and the message NAMES the rule.

    The sibling of ``test_clean_skill_is_rc0`` is the control: same fixture, one
    defect — the name is no longer [a-z0-9-] — and the verdict must flip to 1.
    """
    root, write = skill_tree
    write("bad-name", _skill_md("Bad_Name"))
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 1, "a bad name charset is rc=%s, want 1\n%s" % (
        res.rc, res.combined[-1000:])
    assert "rule 3" in res.combined, (
        "the error does not name rule 3:\n%s" % res.combined[-1000:])
    assert "Bad_Name" in res.combined, (
        "the error does not carry the offending name:\n%s" % res.combined[-1000:])


def test_missing_description_is_rc1_naming_rule4(skill_tree, run_tool):
    """Rule 4 is an ERROR: an empty ``description`` makes the skill unloadable."""
    root, write = skill_tree
    write("no-desc", "---\nname: no-desc\ndescription: \"\"\n---\n\n# body\n")
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 1, "an empty description is rc=%s, want 1\n%s" % (
        res.rc, res.combined[-1000:])
    assert "rule 4" in res.combined, (
        "the error does not name rule 4:\n%s" % res.combined[-1000:])


def test_no_frontmatter_fence_is_rc1_naming_rule2(skill_tree, run_tool):
    """Rule 2 ERROR: a SKILL.md with no ``---`` fence is not a skill.

    Measured on the live corpus: two family skills (`sasha-zayavlenie`,
    `tamara-raschety`) have no frontmatter at all and load as nothing.
    """
    root, write = skill_tree
    write("no-fence", "# no frontmatter here\n\njust markdown\n")
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 1, "a missing fence is rc=%s, want 1\n%s" % (
        res.rc, res.combined[-1000:])
    assert "rule 2" in res.combined, (
        "the error does not name rule 2:\n%s" % res.combined[-1000:])


def test_missing_skill_md_inside_a_named_dir_is_rc1_naming_rule1(skill_tree, run_tool):
    """Rule 1 ERROR: a directory under a skills root with no SKILL.md.

    It is enumerated (never silently skipped) — an unloadable entry in the
    corpus is exactly what this tool exists to report.
    """
    root, write = skill_tree
    write(GOOD_NAME, _skill_md(GOOD_NAME))
    (root / "empty-dir").mkdir()
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 1, "a dir with no SKILL.md is rc=%s, want 1\n%s" % (
        res.rc, res.combined[-1000:])
    assert "rule 1" in res.combined, (
        "the error does not name rule 1:\n%s" % res.combined[-1000:])
    assert "2 skill(s) checked" in res.out, (
        "the walk skipped the dir instead of reporting it:\n%s" % res.combined[-800:])


def test_rule5_mismatch_is_only_a_warning(skill_tree, run_tool):
    """Rule 5 WARNS by default and does NOT change rc — the corpus measurement.

    Five live skills (``ai-antispam``, ``kostja94-marketing-skills``, ``miidas``,
    ``inferhub``, ``joke``) have a ``name`` that is not their directory's and
    must not read as broken.
    """
    root, write = skill_tree
    write("dir-name", _skill_md("other-name"))
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 0, (
        "a rule-5 mismatch reddens rc=%s — it is a WARNING by default\n%s" % (
            res.rc, res.combined[-1000:]))
    assert "rule 5" in res.combined, (
        "the warning does not name rule 5:\n%s" % res.combined[-1000:])
    assert "other-name" in res.combined, (
        "the warning does not name the frontmatter name:\n%s" % res.combined[-1000:])
    assert "1 warning(s)" in res.out, (
        "the summary does not count the rule-5 warning:\n%s" % res.combined[-800:])


def test_rule5_mismatch_is_an_error_under_strict(skill_tree, run_tool):
    """``--strict`` escalates rule 5 to an error — SAME fixture, rc flips 0 -> 1.

    This is the mutation control for the leg above: without it a tool that
    simply ignored ``--strict`` would pass both.
    """
    root, write = skill_tree
    write("dir-name", _skill_md("other-name"))
    res = run_tool([str(TOOL), "validate", "--strict", str(root)], timeout=120)
    assert res.rc == 1, "--strict did not escalate rule 5 (rc=%s)\n%s" % (
        res.rc, res.combined[-1000:])
    assert "rule 5" in res.combined, (
        "the escalated error does not name rule 5:\n%s" % res.combined[-1000:])
    assert "--strict" in res.out, (
        "the summary does not disclose that --strict was in force:\n%s"
        % res.combined[-800:])


def test_unknown_top_level_key_is_a_warning_and_strict_reddens(skill_tree, run_tool):
    """Rule 6: a non-standard top-level key WARNS, ``--strict`` makes it an error.

    47 live skills carry one (``globs``, ``version``, ``author``, ...) and the
    harness itself reads several of them — an error by default would make the
    corpus permanently red. The clean/extra pair is its own control.
    """
    root, write = skill_tree
    write("with-extra", _skill_md("with-extra", extra="globs: \"*.md\"\n"))
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 0, (
        "an unknown top-level key reddens rc=%s — it is a WARNING by default\n%s"
        % (res.rc, res.combined[-1000:]))
    assert "rule 6" in res.combined and "globs" in res.combined, (
        "the warning does not name rule 6 and the offending key:\n%s"
        % res.combined[-1000:])

    res_strict = run_tool([str(TOOL), "validate", "--strict", str(root)], timeout=120)
    assert res_strict.rc == 1, (
        "--strict did not escalate rule 6 (rc=%s)\n%s" % (
            res_strict.rc, res_strict.combined[-1000:]))


def test_description_over_200_is_a_warning_and_strict_reddens(skill_tree, run_tool):
    """Rule 7: a description over the 200-char index budget WARNS, strict errors.

    Rule 4 already enforces the spec's 1024 ceiling. Rule 7 is OUR budget:
    every skill's description is rendered into the per-turn skill index, so a
    long one is paid on every wake and clipped mid-sentence. Measured
    2026-12-31: 25 of 35 live descriptions exceed 200, so it cannot be an
    error by default without making the corpus red on day one.
    """
    root, write = skill_tree
    write("long-desc", _skill_md("long-desc", description="y" * 201))
    res = run_tool([str(TOOL), "validate", str(root)], timeout=120)
    assert res.rc == 0, (
        "a 201-char description reddens rc=%s — rule 7 is a WARNING by default\n%s"
        % (res.rc, res.combined[-1000:]))
    assert "rule 7" in res.combined and "200" in res.combined, (
        "the warning does not name rule 7 and the 200 budget:\n%s"
        % res.combined[-1000:])

    res_strict = run_tool([str(TOOL), "validate", "--strict", str(root)], timeout=120)
    assert res_strict.rc == 1, (
        "--strict did not escalate rule 7 (rc=%s)\n%s" % (
            res_strict.rc, res_strict.combined[-1000:]))


def test_zero_skills_checked_is_rc2_never_a_vacuous_0(tmp_path, run_tool):
    """The load-bearing leg: an EMPTY root is rc 2, never rc 0.

    A validator whose walk broke returns "0 errors" over 0 skills and reads as
    a clean corpus forever. "Nothing checked" is not a verdict.
    """
    empty = tmp_path / "empty-root"
    empty.mkdir()
    res = run_tool([str(TOOL), "validate", str(empty)], timeout=120)
    assert res.rc == 2, "an empty skills root is rc=%s, want 2\n%s" % (
        res.rc, res.combined[-1000:])
    assert "0 skill" in res.combined, (
        "the refusal does not say it checked zero skills:\n%s" % res.combined[-1000:])

    # The control: the SAME root with one skill in it is rc 0 — so the leg is
    # reading the emptiness and not a broken invocation.
    (empty / GOOD_NAME).mkdir()
    (empty / GOOD_NAME / "SKILL.md").write_text(_skill_md(GOOD_NAME),
                                               encoding="utf-8")
    res2 = run_tool([str(TOOL), "validate", str(empty)], timeout=120)
    assert res2.rc == 0, (
        "the same root WITH a skill is rc=%s, want 0 — the empty-root refusal is "
        "not reading emptiness\n%s" % (res2.rc, res2.combined[-1000:]))


def test_bad_path_and_unknown_arg_are_rc2(tmp_path, run_tool):
    """Usage contract (C-#3): an unknown flag and a non-directory are both rc 2.

    Invoked DIRECTLY (never through ``bash``), so the rc cannot be bash's own
    import error masquerading as a usage verdict."""
    res = run_tool([str(TOOL), "validate", "--no-such-arg"], timeout=120)
    assert res.rc == 2, "--no-such-arg is rc=%s, want 2\n%s" % (
        res.rc, res.combined[-800:])

    missing = tmp_path / "not-a-dir"
    res2 = run_tool([str(TOOL), "validate", str(missing)], timeout=120)
    assert res2.rc == 2, "a missing path is rc=%s, want 2\n%s" % (
        res2.rc, res2.combined[-800:])


def test_no_verb_is_rc2_and_help_is_rc0_on_stdout(run_tool):
    """C-#3: a bare invocation is a usage error (rc 2); ``--help`` is rc 0 on STDOUT."""
    bare = run_tool([str(TOOL)], timeout=120)
    assert bare.rc == 2, "a bare invocation is rc=%s, want 2\n%s" % (
        bare.rc, bare.combined[-800:])

    helptext = run_tool([str(TOOL), "--help"], timeout=120)
    assert helptext.rc == 0, "--help is rc=%s, want 0\n%s" % (
        helptext.rc, helptext.combined[-800:])
    assert helptext.out.strip(), (
        "--help wrote nothing to STDOUT, so `oc-skill --help | grep` finds "
        "nothing:\nstderr=%s" % helptext.err[-500:])


def test_json_shape_and_rc_mirrors_the_errors(skill_tree, run_tool):
    """``--json`` emits one object carrying every record and the counts.

    The declared record keys come from the plan: ``{path, dir, name,
    frontmatter_name, ok, errors[], warnings[]}``.
    """
    root, write = skill_tree
    write("clean-one", _skill_md("clean-one"))
    write("warn-only", _skill_md("renamed", extra="version: 2\n"))
    res = run_tool([str(TOOL), "validate", "--json", str(root)], timeout=120)
    assert res.rc == 0, "a warnings-only tree is rc=%s, want 0\n%s" % (
        res.rc, res.combined[-800:])
    payload = json.loads(res.out)
    assert payload["checked"] == 2, "checked=%r, want 2" % payload.get("checked")
    assert payload["errors"] == 0, "errors=%r, want 0" % payload.get("errors")
    assert payload["warnings"] == 2, (
        "warnings=%r, want 2 (rule 5 + rule 6 on the second skill)"
        % payload.get("warnings"))
    assert len(payload["skills"]) == 2
    keys = {"path", "dir", "name", "frontmatter_name", "ok", "errors", "warnings"}
    for rec in payload["skills"]:
        assert keys <= set(rec), "record is missing %r: %r" % (
            sorted(keys - set(rec)), sorted(rec))

    # And the SAME tree with an error in it: rc 1, and `errors` is non-zero.
    write("bad-name", _skill_md("NOPE!"))
    res_bad = run_tool([str(TOOL), "validate", "--json", str(root)], timeout=120)
    assert res_bad.rc == 1, "an error in the tree is rc=%s, want 1\n%s" % (
        res_bad.rc, res_bad.combined[-800:])
    payload_bad = json.loads(res_bad.out)
    assert payload_bad["errors"] >= 1, (
        "rc 1 but the JSON says errors=%r" % payload_bad.get("errors"))


def test_selftest_passes_with_a_floor(run_selftest):
    """The tool's own selftest: rc 0, a printed verdict, at or above a FLOOR.

    Routed through ``run_selftest`` so the leg inherits the harness guarantees
    (per-call throwaway ``OC_DEPLOY_STATE_DIR``, fail-closed ``OC_GH``). The
    floor is what keeps a selftest that stopped asserting from reading green:
    a pass total of 0 would satisfy "no failures".
    """
    res = run_selftest("oc-skill", timeout=300)
    assert res.rc == 0, "oc-skill --selftest rc=%s\n%s" % (
        res.rc, res.combined[-1500:])
    line = next((ln for ln in res.out.splitlines()
                 if ln.startswith("selftest:")), None)
    assert line, (
        "the selftest printed no 'selftest: N/M OK' line:\n%s" % res.combined[-1500:])
    passed, total = line.split()[1].split("/")
    assert passed == total, "the selftest reports a FAILURE: %r" % line
    assert int(passed) >= SELFTEST_FLOOR, (
        "the selftest is down to %s legs (floor %d) — legs were deleted, and the "
        "'N/N OK' above is then vacuous" % (passed, SELFTEST_FLOOR))
