"""factory #452 — tool code is in NO digested population, so a `tools/**`
landing that skips its version bump was invisible to every gate.

The measured hole (2026-12-30, HQ lane): two landings in one day, both
`tools/**`, both with `SKILL.md` still on the previous version, and
`oc-ledger check-version` answered "ok: all fields agree" — because `LAW_FILES`
holds law `.md` files and three `tools/docs/*.md`, and not one tool script or
test. The nearby gates miss it too: `sync`'s stray-guard runs only AT a bump,
`oc-drift-check` compares a version against itself, `oc-issue-close` grades the
tree and never asks whether the tree was PUBLISHED, and the daily heartbeat
wraps `check-version` and inherits its predicate.

The fix is a new leg inside `check-version`: diff `tools/` between the PUBLISHED
TAG and HEAD. The tag is the one artifact that makes a version real (#221), so
`git diff v$sv..HEAD -- tools/` is empty exactly when the bump rode the landing
and names the unpublishable paths when it did not.

Every leg here is paired with its control, because a guard that always reds
passes for a gate:

* ``test_tools_change_without_a_bump_refuses_and_names_the_paths`` — the defect,
  rc 1, `UNPUBLISHED-TOOLS`, the path named.
* ``test_the_bump_riding_the_landing_is_clean`` — the pre-flight control, rc 0 on
  the SAME tree once the bump rode the landing.
* ``test_a_runtime_artifact_alone_is_not_unpublishable`` — `battery-last.json`
  is rewritten by a gate run, so a diff that carries only it must stay clean.
* ``test_a_non_git_skill_dir_discloses_the_skip`` — unmeasurable is disclosed,
  never asserted as clean and never a false refusal.
"""

from __future__ import annotations

import json
import subprocess

import conftest as cf

TOOL = cf.tool_path("oc-ledger")


def _git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), *args],
                          capture_output=True, text=True, timeout=60)


def _cv_ready(sandbox):
    """Put the sandbox in a state where ONLY the tools-vs-published leg varies.

    The three ledger fields agree with `SKILL.md` (0.4.2) and the release is
    tagged at a commit whose `SKILL.md` says 0.4.2 — otherwise the MISSING-TAG
    or TAG-MISMATCH branches (both rc 1) would be the verdict these legs read,
    and they would measure the wrong gate. The law digest has no baseline in a
    fresh fixture, which `check-version` discloses as a note, never a failure.
    """
    doc = json.loads(sandbox.ledger.read_text())
    doc["current_skill_version"] = "0.4.2"
    doc.setdefault("meta", {})
    doc["meta"]["skill_version"] = "0.4.2"
    doc["meta"]["current_skill_version"] = "0.4.2"
    sandbox.ledger.write_text(json.dumps(doc))
    _git(sandbox.skill, "add", "-A")
    _git(sandbox.skill, "commit", "-q", "-m", "fixture at 0.4.2")
    _git(sandbox.skill, "tag", "-f", "v0.4.2")


def test_tools_change_without_a_bump_refuses_and_names_the_paths(
        ledger_sandbox, run_tool):
    """THE DEFECT: a tool landed, the version stood still -> rc 1, path named.

    Before the leg existed this returned rc 0 / "ok: all fields agree": tool
    code is in no digested population, so the version string was the only thing
    any gate compared to itself.
    """
    _cv_ready(ledger_sandbox)
    probe = ledger_sandbox.skill / "tools" / "ship" / "oc-probe-452"
    probe.parent.mkdir(parents=True, exist_ok=True)
    probe.write_text("#!/usr/bin/env bash\necho probe\n")
    _git(ledger_sandbox.skill, "add", "-A")
    _git(ledger_sandbox.skill, "commit", "-q", "-m",
         "fix(tools): a tools-only landing that skips the bump")

    res = run_tool([str(TOOL), "check-version"], timeout=120)
    assert res.rc == 1, (
        "a tools-only landing that skipped the bump passed check-version "
        "(rc=%s) — tool code is in no digested population, so nothing saw "
        "it:\n%s" % (res.rc, res.combined[-800:]))
    assert "UNPUBLISHED-TOOLS" in res.combined, (
        "the refusal names no cause:\n%s" % res.combined[-600:])
    assert "tools/ship/oc-probe-452" in res.combined, (
        "the refusal does not NAME the unpublishable path, so the operator "
        "cannot tell what it means:\n%s" % res.combined[-600:])
    assert "ok: all fields agree" not in res.combined, (
        "an unpublishable tree still reported a clean verdict:\n%s"
        % res.combined[-600:])
    # NOT the neighbouring rc-1 branches: the tag is sound, no law moved, and
    # the changelog is not out of order. Two structurally different states
    # sharing one rc must stay legible (#359).
    for other in ("HALF-LANDED-BUMP", "UNBUMPED-LAW", "CHANGELOG-ORDER"):
        assert other not in res.combined, (
            "an unpublished tool landing was blamed on %s:\n%s"
            % (other, res.combined[-600:]))


def test_the_bump_riding_the_landing_is_clean(ledger_sandbox, run_tool):
    """PRE-FLIGHT CONTROL: the SAME tree, once the bump rode the landing.

    Without this pair a leg that always redded would pass for a guard. The tool
    change is identical; only the release moved with it.
    """
    _cv_ready(ledger_sandbox)
    probe = ledger_sandbox.skill / "tools" / "ship" / "oc-probe-452"
    probe.parent.mkdir(parents=True, exist_ok=True)
    probe.write_text("#!/usr/bin/env bash\necho probe\n")
    # the bump that rides the same commit
    (ledger_sandbox.skill / "SKILL.md").write_text(
        "name: fixture\nversion: 0.4.3\n---\n# fixture\n")
    doc = json.loads(ledger_sandbox.ledger.read_text())
    doc["current_skill_version"] = "0.4.3"
    doc["meta"]["skill_version"] = "0.4.3"
    doc["meta"]["current_skill_version"] = "0.4.3"
    ledger_sandbox.ledger.write_text(json.dumps(doc))
    _git(ledger_sandbox.skill, "add", "-A")
    _git(ledger_sandbox.skill, "commit", "-q", "-m",
         "release: v0.4.3 — the tool lands with its bump")
    _git(ledger_sandbox.skill, "tag", "-f", "v0.4.3")

    res = run_tool([str(TOOL), "check-version"], timeout=120)
    assert res.rc == 0, (
        "the bump rode the landing and check-version still refused — the "
        "guard reds on the healthy tree it exists to permit:\n%s"
        % res.combined[-800:])
    assert "ok: all fields agree at 0.4.3" in res.combined, (
        "no clean verdict on a published tree:\n%s" % res.combined[-600:])
    assert "UNPUBLISHED-TOOLS" not in res.combined, (
        "a published tool change was called unpublishable:\n%s"
        % res.combined[-600:])


def test_a_runtime_artifact_alone_is_not_unpublishable(ledger_sandbox,
                                                       run_tool):
    """`battery-last.json` is REWRITTEN BY A GATE RUN, so a diff carrying only
    it must stay clean.

    Fifteen of the last forty commits touch it; a naive `tools/` diff would make
    this leg a permanent alarm, and a permanently-red guard is one every lane
    learns to ignore.
    """
    _cv_ready(ledger_sandbox)
    receipt = ledger_sandbox.skill / "tools" / "tests" / "battery-last.json"
    receipt.parent.mkdir(parents=True, exist_ok=True)
    receipt.write_text('{"verdict":"PASS","fail":0}\n')
    _git(ledger_sandbox.skill, "add", "-A")
    _git(ledger_sandbox.skill, "commit", "-q", "-m",
         "chore(battery): receipt only")

    res = run_tool([str(TOOL), "check-version"], timeout=120)
    assert res.rc == 0, (
        "a receipt-only commit was read as an unpublished tool change:\n%s"
        % res.combined[-800:])
    assert "UNPUBLISHED-TOOLS" not in res.combined, (
        "the runtime artifact was named as unpublishable tool code:\n%s"
        % res.combined[-600:])


def test_a_non_git_skill_dir_discloses_the_skip(ledger_sandbox, run_tool,
                                                tmp_path):
    """UNMEASURABLE IS NOT CLEAN, and it is not a refusal either.

    A skill dir with no git history has no published tag to diff against, so the
    leg discloses the skip in a note — exactly the shape the changelog-position
    check uses. Reddening here would be a claim the instrument cannot support.
    """
    import shutil
    plain = tmp_path / "nogit-skill"
    shutil.copytree(ledger_sandbox.skill, plain,
                    ignore=shutil.ignore_patterns(".git"))
    doc = json.loads(ledger_sandbox.ledger.read_text())
    doc["current_skill_version"] = "0.4.2"
    doc.setdefault("meta", {})
    doc["meta"]["skill_version"] = "0.4.2"
    doc["meta"]["current_skill_version"] = "0.4.2"
    ledger_sandbox.ledger.write_text(json.dumps(doc))

    import os
    res = run_tool([str(TOOL), "check-version"], timeout=120,
                   env={"OC_SKILL_DIR": str(plain)})
    assert res.rc == 0, (
        "a skill dir with no git repo was refused by the tools leg:\n%s"
        % res.combined[-800:])
    assert "tools-vs-published check skipped" in res.combined, (
        "the skipped tools check was not disclosed — silence reads as "
        "measured:\n%s" % res.combined[-600:])
