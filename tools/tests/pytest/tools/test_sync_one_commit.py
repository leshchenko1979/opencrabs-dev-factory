"""The one-commit version path — proved, not assumed (factory #159).

THE CLAIM THE PLAN MADE, AND WHAT IS ACTUALLY TRUE
    The plan assumed a separate changelog-only commit and CI cycle was enforced
    somewhere, so a single commit carrying the implementation AND the version
    docs could not be synced. Nothing enforces that. ``cmd_sync``'s two doc
    gates are CONTENT checks on files (``grep -Eq "^version: $v$" SKILL.md`` /
    ``grep -Eq "^## v$v…" CHANGELOG.md``) — no "the doc must be in an earlier
    commit" test anywhere in ``cmd_sync``. And the sync's own commit leg is
    idempotent: it commits only when ``git diff --cached --quiet`` says something
    is staged, so on a clean tree it is a benign no-op (#467).

    (As of #302 ``cmd_sync`` DOES read git history — but for the opposite
    question: the battery receipt must CONTAIN the bump, so ANY commit above the
    graded tree that touches code is refused, and the test is the DIFF alone.
    Docs, the receipt file and a commit that touches nothing are the only
    exemptions; no commit message or author is ever consulted, because sync
    MINTS the ``v<v>`` token itself, so a message-keyed rule would be vacuous.
    That constrains when the receipt was graded, not the order of the lane's doc
    edits, and this module's one-commit tree satisfies it by construction: its
    receipt names HEAD.)

    So ONE commit — implementation + ``SKILL.md`` version + the ``CHANGELOG.md``
    entry — then the battery, then ``oc-ledger sync --version <v>`` is a
    complete, legal path. It was undocumented, and nothing proved it.

WHAT IS PINNED HERE
    * the one-commit tree syncs rc 0, cuts the tag, and adds NO second commit
      (a docs-only commit appearing here would mean an ordering ritual crept
      back in);
    * the single commit really does carry all three paths — the claim is about
      the commit's CONTENT, so the leg reads ``git show --name-only``;
    * a tree with no ``## v$v`` entry is still refused rc 6 NAMING CHANGELOG.md;
    * a tree with no ``version: $v`` line is still refused rc 6 NAMING SKILL.md.
      Both existence checks are the v0.4.54 backfill guard: this module pins
      that the one-commit path relaxes NOTHING.
    * ``README.md`` keeps stating the SAME-commit rule — the owner-facing prose
      is part of the fix, and a later edit that reintroduces a second commit
      reddens here.

FIXTURE
    ``ledger_sandbox`` gives a throwaway state repo + skill repo with identity
    pinned. The receipt is written with the skill repo's HEAD as ``head_sha``
    because #234 makes a receipt that names no tree rc 5, and that refusal must
    not be mistaken for the doc gates under test.
"""

from __future__ import annotations

import json
import time

import pytest

import conftest as cf
from conftest import _git

LEDGER = cf.tool_path("oc-ledger")
README = cf.REPO_ROOT / "README.md"
HQ = cf.REPO_ROOT / "hq.md"

V = "0.4.2"          # ledger_sandbox's SKILL.md already says version: 0.4.2


def _receipt(skill):
    """A PASS receipt naming this skill tree — the battery gate, satisfied."""
    p = skill / "tools" / "tests" / "battery-last.json"
    p.write_text(json.dumps({
        "verdict": "PASS",
        "fail": 0,
        "pass": 499,
        "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "head_sha": _git(skill, "rev-parse", "HEAD").stdout.strip(),
        "run_id": "pytest-onecommit",
    }) + "\n")
    return p


def _sync(sandbox, run_tool, *extra):
    return run_tool([str(LEDGER), "sync", "--version", V, "--why",
                     "one-commit path proof", *extra], timeout=120)


def test_one_commit_carrying_docs_and_impl_syncs(ledger_sandbox, run_tool):
    """AC-1: implementation + SKILL.md + CHANGELOG.md in ONE commit → rc 0."""
    skill, state = ledger_sandbox.skill, ledger_sandbox.state
    (skill / "tools" / "impl.sh").write_text("#!/bin/sh\necho impl\n")
    # SKILL.md already says `version: 0.4.2` in ledger_sandbox, so the bump adds
    # the line the release carries BELOW the frontmatter — the version line stays
    # byte-identical to what the content gate greps, and the file still moves.
    (skill / "SKILL.md").write_text(
        "name: fixture\nversion: %s\n---\n# fixture\n"
        "shipped with the implementation in one commit\n" % V)
    (skill / "CHANGELOG.md").write_text("# fixture changelog\n\n## v%s\none commit\n" % V)
    _git(skill, "add", "-A")
    _git(skill, "commit", "-q", "-m", "feat: impl + version docs in one commit")
    assert _git(skill, "status", "--porcelain").stdout.strip() == "", \
        "the fixture tree must be CLEAN at sync time — that is the one-commit path"

    # the commit really does carry all three paths (the claim is about content)
    files = _git(skill, "show", "--name-only", "--format=", "HEAD").stdout.split()
    for want in ("tools/impl.sh", "SKILL.md", "CHANGELOG.md"):
        assert want in files, "one commit must carry %s, got %r" % (want, files)
    commits_before = int(_git(skill, "rev-list", "--count", "HEAD").stdout.strip())
    head_before = _git(skill, "rev-parse", "HEAD").stdout.strip()

    _receipt(skill)
    res = _sync(ledger_sandbox, run_tool)
    assert res.rc == 0, "the one-commit path must sync rc 0:\n" + res.combined[-1500:]

    # No ORDERING ritual crept back: if the sync's commit leg fires at all on
    # this tree, the only thing it may carry is the battery receipt the fixture
    # wrote after the implementation commit (a receipt is committed on purpose —
    # README). A new commit touching SKILL.md / CHANGELOG.md / the payload is a
    # second, docs-only commit, which is exactly what #159 rules out.
    commits_after = int(_git(skill, "rev-list", "--count", "HEAD").stdout.strip())
    if commits_after > commits_before:
        carried = set(_git(skill, "show", "--name-only", "--format=", "HEAD")
                      .stdout.split())
        assert carried <= {"tools/tests/battery-last.json"}, (
            "sync minted a second commit carrying %r — an ordering ritual is back"
            % (sorted(carried),))
    assert _git(skill, "tag", "--list", "v%s" % V).stdout.strip() == "v%s" % V, \
        "sync must still cut the tag on the one-commit path"

    row = _git(state, "log", "-1", "--format=%s").stdout
    assert "skill-bump v%s" % V in row, "no skill-bump state row: %r" % row


def test_missing_changelog_entry_still_refuses_naming_changelog(ledger_sandbox,
                                                               run_tool):
    """AC-2: the one-commit path relaxes NOTHING — no entry is still rc 6."""
    skill = ledger_sandbox.skill
    (skill / "tools" / "impl.sh").write_text("#!/bin/sh\necho impl\n")
    (skill / "SKILL.md").write_text(
        "name: fixture\nversion: %s\n---\n# fixture\nno changelog entry here\n" % V)
    (skill / "CHANGELOG.md").write_text("# fixture changelog\n\n## v0.4.1\nprevious\n")
    _git(skill, "add", "-A")
    _git(skill, "commit", "-q", "-m", "impl + SKILL.md only, no CHANGELOG entry")
    _receipt(skill)
    res = _sync(ledger_sandbox, run_tool)
    assert res.rc == 6, "want rc 6, got %s:\n%s" % (res.rc, res.combined[-1200:])
    assert "CHANGELOG.md" in res.combined, \
        "the refusal must NAME CHANGELOG.md: %s" % res.combined[-600:]
    assert "v%s" % V in res.combined


def test_missing_version_line_still_refuses_naming_skillmd(ledger_sandbox, run_tool):
    """AC-3: the other existence check, same treatment."""
    skill = ledger_sandbox.skill
    (skill / "tools" / "impl.sh").write_text("#!/bin/sh\necho impl\n")
    (skill / "SKILL.md").write_text("name: fixture\n---\n# fixture, no version\n")
    (skill / "CHANGELOG.md").write_text("# fixture changelog\n\n## v%s\nentry\n" % V)
    _git(skill, "add", "-A")
    _git(skill, "commit", "-q", "-m", "impl + CHANGELOG, no version line")
    _receipt(skill)
    res = _sync(ledger_sandbox, run_tool)
    assert res.rc == 6, "want rc 6, got %s:\n%s" % (res.rc, res.combined[-1200:])
    assert "SKILL.md" in res.combined, \
        "the refusal must NAME SKILL.md: %s" % res.combined[-600:]
    assert "version" in res.combined


def test_readme_still_states_the_same_commit_rule():
    """The owner-facing prose is half the fix: a second commit must not return."""
    text = README.read_text(encoding="utf-8")
    flat = " ".join(text.split())
    assert "SAME commit" in flat, (
        "README.md no longer states that the version bump and its CHANGELOG entry "
        "ride the SAME commit as the implementation (#159)")
    assert "never a second commit of its own" in flat, (
        "README.md no longer forbids a second changelog-only commit (#159)")


def test_hq_states_the_one_commit_path():
    """The law's own bump mechanics must say ONE commit, and say why."""
    flat = " ".join(HQ.read_text(encoding="utf-8").split())
    assert "The bump is ONE commit, not two" in flat, (
        "hq.md §Duty 3 bump mechanics no longer state the one-commit path (#159)")
    # #159's original pin was the sentence "no `git log`/HEAD comparison anywhere
    # in `cmd_sync`". #302 made that sentence FALSE on purpose — sync now reads
    # the gap between the graded sha and HEAD to prove the battery receipt
    # CONTAINS the bump. The law must therefore state the surviving half: the
    # history read is about receipt containment, NOT about the order of the
    # lane's doc edits, which is what #159 was protecting.
    assert "sync` does read git history, but for the OPPOSITE question (factory #302)" in flat, (
        "hq.md no longer distinguishes #159's ordering rule from #302's "
        "containment read — a reader would think one of the two gates is gone")
    assert "so ANY commit above the graded tree that touches code" in flat, (
        "hq.md no longer states the containment rule as a DIFF test; a "
        "message-keyed phrasing would describe the predicate #302 replaced, "
        "which is vacuous because sync mints the v<v> token itself")
    # The exemption SET, named exactly as the code implements it. An earlier
    # draft of this doc listed "sync's own `skill v<v>:` landing commit" as a
    # subject-keyed carve-out. There is no such arm in the code — the exemption
    # is the DIFF — so that sentence described a bypass that cannot fire, and
    # reading it as real is how a lane would try to forge one. The set asserted
    # here is the set `_sync_docs_or_receipt_only` implements.
    assert "docs, the receipt file (`tools/tests/battery-last.json`) and a commit that touches nothing" in flat, (
        "hq.md no longer names the real exemption set (docs / receipt / empty "
        "diff), so a lane cannot tell which commits above the receipt are legal")
    assert "read from the DIFF, never from the commit message or its author" in flat, (
        "hq.md no longer says the exemptions are diff-based; without that, a "
        "reader would look for a message or authorship carve-out that does not "
        "exist and is exactly the --allow-sweep bypass #302 closes")
    # NEGATIVE PIN: the subject-keyed landing-commit exemption must never come
    # back into the law. It was shipped once, describing a gate the code does not
    # have, and this suite certified it — a doc defect a green battery cannot
    # catch, which is why it gets its own assertion rather than a comment.
    assert "landing commit" not in flat, (
        "hq.md names a 'landing commit' exemption again — the code has no "
        "subject-keyed arm; exemption is decided by the diff alone (#302)")
