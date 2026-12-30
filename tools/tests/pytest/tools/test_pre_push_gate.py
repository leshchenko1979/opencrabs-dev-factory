"""The fork's ``pre-push`` hook refuses an UNGATED sha on main (factory #453).

THE DEFECT THIS PINS
    Measured 2026-12-30: ``71181fb55824202771a5bb23c05709ffa0035337`` reached
    fork ``origin/main`` with NO gate verdict (0 ``Gate (commit)`` runs, 0
    ``oc-land`` receipts), reddened the trunk and held 6 commits. ``oc-land``'s
    RUN-OTHER-SHA guard binds only the caller who runs oc-land; a direct
    ``git push origin <sha>:main`` never enters that process, and the Ship
    workflow's Order gates can only REDDEN the trunk AFTER the push. The hook
    was a FREEZE-only arm; this adds the gate arm.

THE SHAPE (three legitimate push paths, one hook)
    A. ``oc-land`` (tools/ship/oc-land p5_push) — sets the marker around its push
    B. ``publish_fork_release`` (tools/lib/oc-deploy-lib.sh:1080) — sets the
       marker AND the hook allows its fork-cycle bump COMMIT SHAPE without it,
       because oc-swap runs that leg non-fatally (``|| PUB_RC=$?``) and a hook
       refusal there would be a green swap with a frozen counter (#434
       re-entering through #453's guard)
    C. ``oc-build:922`` — sets the marker around its gate-checked push

    The marker is ``OC_PREPUSH_ALLOW_SHA=<the sha being pushed>``. The hook
    reads NO ledger, calls NO gh and touches NO network: the marker (arm 2), a
    local git object read (arm 3) and the refusal (arm 4) are the whole check.
    ``oc-land`` writes the LANDED stamp AFTER the push (p6_receipt), so a hook
    demanding that stamp would refuse every legitimate landing.

WHAT THE LEGS ARE, AND WHAT REDS EACH ONE
    arms:    2 marker · 3 bump shape (parent == origin/<branch> tip, subject
             matches) · 1 freeze (FIRST, wins over the marker) · 4 refusal.
    mutants: ``neuter()`` rewrites the hook source into a scratch copy and the
             mutated hook is run through the SAME leg — a leg that stays green
             under a neutered arm is decoration, so each mutant asserts the
             opposite outcome.
"""

from __future__ import annotations

import os
import subprocess
from pathlib import Path

import pytest

import conftest as cf

HOOK = cf.REPO_ROOT / "hooks" / "pre-push"
REMOTE = "git@github.com:leshchenko1979/opencrabs.git"
BUMP_SUBJECT = "chore(fork-cycle): bump to 354 after publishing 0.5.4+fork.354"


# ---------------------------------------------------------------------------
# the fixture: a bare remote, a work checkout with origin/main fetched, and a
# detached commit that is NOT on the remote (the "ungated push" candidate)
# ---------------------------------------------------------------------------
@pytest.fixture
def fork(scratch, git_repo):
    """``fork(repo=..., sha=ref, env=...)`` runs the hook as git would.

    git invokes pre-push with the remote NAME as $1, the remote URL as $2, the
    working tree as cwd and one ``<local-ref> <local-sha> <remote-ref>
    <remote-sha>`` line per ref on stdin — the fixture reproduces exactly that
    and never touches a remote.
    """
    remote = git_repo(name="pp-remote", bare=True)
    cf._git(remote, "init", "-q", "--bare", "-b", "main")  # idempotent, pins main

    work = git_repo(name="pp-work")
    cf._git(work, "remote", "add", "origin", str(remote))
    cf._git(work, "push", "-q", "origin", "main:refs/heads/main")
    cf._git(work, "fetch", "-q", "origin", "main")
    base = cf._git(work, "rev-parse", "refs/remotes/origin/main").stdout.strip()
    assert base == cf._git(work, "rev-parse", "HEAD").stdout.strip(), \
        "fixture setup: origin/main does not name the pushed base"

    # a commit that is NOT on the remote: the sha an ungated push would carry
    (work / "ungated.txt").write_text("ungated\n")
    cf._git(work, "add", "-A")
    cf._git(work, "commit", "-q", "-m", "an ungated change")
    ungated = cf._git(work, "rev-parse", "HEAD").stdout.strip()
    assert ungated != base, "fixture: the ungated candidate is the base commit"

    tree = cf._git(work, "rev-parse", "HEAD^{tree}").stdout.strip()

    def _commit_tree(parent, subject=BUMP_SUBJECT):
        return cf._git(work, "commit-tree", tree, "-p", parent,
                       "-m", subject).stdout.strip()

    # one freeze path per fixture call (scratch is session-scoped: a shared path
    # would let an earlier leg's freeze file decide a later leg's verdict)
    freeze = Path(str(work) + ".freeze")

    def _run(ref_line, env=None, hook=None, cwd=None):
        cmd = ["bash", str(hook or HOOK), "origin", REMOTE]
        full = {"OC_FREEZE_FILE": str(freeze)}
        full.update(env or {})
        return cf._run(cmd, timeout=60, cwd=str(cwd or work), env=full,
                       stdin_data=ref_line + "\n")

    return cf.Node(work, base=base, tip=base, ungated=ungated, remote=remote,
                   freeze=freeze, run=_run, commit_tree=_commit_tree,
                   work=work)


def _line(local_sha, local_ref="refs/heads/main",
          remote_ref="refs/heads/main", remote_sha="0" * 40):
    return "%s %s %s %s" % (local_ref, local_sha, remote_ref, remote_sha)


def _env_without(monkeypatch, **extra):
    """The four hook knobs UNSET for the duration of the leg (ambient leaks
    would otherwise decide the verdict — the battery's own lanes export none of
    these, but a leg that depends on that is not a leg)."""
    for k in ("OC_PREPUSH_ALLOW_SHA", "OC_PUSH_OVERRIDE", "OC_FREEZE_OVERRIDE",
              "OC_FREEZE_FILE"):
        monkeypatch.delenv(k, raising=False)
    return dict(extra)


# ---------------------------------------------------------------------------
# 0. the fixture is what it claims
# ---------------------------------------------------------------------------
def test_fixture_has_a_tip_and_a_candidate_off_the_remote(fork):
    """POSITIVE CONTROL: the bump parent (tip) really differs from the candidate.

    Without this the "wrong parent is refused" leg could pass on a fixture
    where parent and tip are the same sha — a vacuous comparison.
    """
    assert fork.tip == fork.base
    assert fork.ungated != fork.tip
    assert not fork.freeze.exists()


# ---------------------------------------------------------------------------
# 1. (a) NO marker on refs/heads/main -> REFUSED, actionably
# ---------------------------------------------------------------------------
def test_main_push_without_marker_is_refused(fork, monkeypatch):
    env = _env_without(monkeypatch)
    res = fork.run(_line(fork.ungated), env=env)
    assert res.rc == 1, "ungated push to main was NOT refused: rc=%s\n%s" % (
        res.rc, res.combined[-800:])
    err = res.err
    assert fork.ungated in err, "refusal does not name the pushed sha"
    assert "#453" in err, "refusal does not cite section 453"
    assert "oc-land --sha" in err, \
        "refusal does not name the remedy (oc-land --sha … --run …)"
    assert "OC_PUSH_OVERRIDE=1" in err, \
        "refusal does not name the HQ override escape"


# ---------------------------------------------------------------------------
# 2. (b) matching marker -> ALLOWED
# ---------------------------------------------------------------------------
def test_matching_marker_allows_the_push(fork, monkeypatch):
    env = _env_without(monkeypatch, OC_PREPUSH_ALLOW_SHA=fork.ungated)
    res = fork.run(_line(fork.ungated), env=env)
    assert res.rc == 0, "a marker naming the pushed sha was refused: rc=%s\n%s" % (
        res.rc, res.combined[-800:])
    assert res.err == "", "allowed push was noisy: %r" % res.err


# ---------------------------------------------------------------------------
# 3. (c) a marker naming a DIFFERENT sha -> REFUSED
# ---------------------------------------------------------------------------
def test_marker_for_a_different_sha_is_refused(fork, monkeypatch):
    env = _env_without(monkeypatch, OC_PREPUSH_ALLOW_SHA=fork.base)
    res = fork.run(_line(fork.ungated), env=env)
    assert res.rc == 1, "a marker for another sha allowed this push: rc=%s\n%s" % (
        res.rc, res.combined[-800:])
    assert fork.ungated in res.err and "#453" in res.err


# ---------------------------------------------------------------------------
# 4. (d) the freeze arm still refuses — and WINS over a marker
# ---------------------------------------------------------------------------
def test_freeze_wins_over_the_marker(fork, monkeypatch):
    fork.freeze.write_text("freeze\n")
    env = _env_without(monkeypatch, OC_PREPUSH_ALLOW_SHA=fork.ungated)
    res = fork.run(_line(fork.ungated), env=env)
    assert res.rc == 1, "freeze file present + marker was ALLOWED: rc=%s\n%s" % (
        res.rc, res.combined[-800:])
    assert "FREEZE" in res.err, \
        "the refusal did not come from the freeze arm: %r" % res.err[:400]
    assert "#453" not in res.err, \
        "the gate arm fired instead of the freeze arm (order is load-bearing)"


def test_freeze_override_escape_is_preserved(fork, monkeypatch):
    """OPS: OC_FREEZE_OVERRIDE=1 still lifts the freeze arm, verbatim."""
    fork.freeze.write_text("freeze\n")
    env = _env_without(monkeypatch, OC_PREPUSH_ALLOW_SHA=fork.ungated,
                       OC_FREEZE_OVERRIDE="1")
    res = fork.run(_line(fork.ungated), env=env)
    assert res.rc == 0, "OC_FREEZE_OVERRIDE=1 did not lift the freeze: rc=%s\n%s" % (
        res.rc, res.combined[-800:])


# ---------------------------------------------------------------------------
# 5. (e) a non-main ref is unaffected
# ---------------------------------------------------------------------------
def test_non_main_ref_is_unaffected(fork, monkeypatch):
    env = _env_without(monkeypatch)
    res = fork.run(_line(fork.ungated, local_ref="refs/heads/ci/x",
                         remote_ref="refs/heads/ci/x"), env=env)
    assert res.rc == 0, "a feature-branch push was refused: rc=%s\n%s" % (
        res.rc, res.combined[-800:])
    assert res.err == ""


# ---------------------------------------------------------------------------
# 6. (f) the fork-cycle bump commit is allowed WITHOUT a marker
# ---------------------------------------------------------------------------
def test_fork_cycle_bump_shape_is_allowed_without_marker(fork, monkeypatch):
    bump = fork.commit_tree(fork.tip)
    assert bump != fork.tip
    env = _env_without(monkeypatch)
    res = fork.run(_line(bump), env=env)
    assert res.rc == 0, (
        "the fork-cycle bump (single parent == origin/main tip, bump subject) "
        "was refused without a marker: rc=%s\n%s" % (res.rc, res.combined[-800:]))


# ---------------------------------------------------------------------------
# 7. (g) the same SUBJECT on a parent that is NOT the tip -> REFUSED
# ---------------------------------------------------------------------------
def test_bump_subject_on_a_non_tip_parent_is_refused(fork, monkeypatch):
    bump = fork.commit_tree(fork.ungated)          # parent != origin/main tip
    parent = cf._git(fork.work, "rev-parse", "%s^" % bump).stdout.strip()
    assert parent != fork.tip, "fixture: parent IS the tip, leg is vacuous"
    env = _env_without(monkeypatch)
    res = fork.run(_line(bump), env=env)
    assert res.rc == 1, (
        "arm 3 passed on SUBJECT ALONE (parent was %s, tip is %s): rc=%s\n%s"
        % (parent[:8], fork.tip[:8], res.rc, res.combined[-800:]))


# ---------------------------------------------------------------------------
# 8. the hook is hermetic: no gh, no ledger, no network
# ---------------------------------------------------------------------------
def test_hook_calls_no_instrument(fork, monkeypatch, scratch):
    """A stub ``gh`` and ``oc-ledger`` on PATH record any call; both stay absent.

    The hook's whole check is the marker (plus a local git object read) — an
    instrument that can fail would refuse legitimate landings.
    """
    stub_bin = scratch.path / "pp-stub-bin"
    stub_bin.mkdir()
    calls = scratch.path / "pp-instrument-calls"
    for name in ("gh", "oc-ledger"):
        s = stub_bin / name
        s.write_text("#!/bin/sh\necho %s \"$@\" >> %s\nexit 1\n" % (name, calls))
        s.chmod(0o755)
    monkeypatch.setenv("PATH", "%s:%s" % (stub_bin, os.environ.get("PATH", "")))
    env = _env_without(monkeypatch, OC_PREPUSH_ALLOW_SHA=fork.ungated)
    res = fork.run(_line(fork.ungated), env=env)
    assert res.rc == 0, "allowed push refused with stubs on PATH: %s" % res.combined[-400:]
    assert not calls.exists(), \
        "the hook called an instrument: %s" % calls.read_text()


# ---------------------------------------------------------------------------
# 9. the HQ escape on the gate arm
# ---------------------------------------------------------------------------
def test_push_override_allows_without_marker(fork, monkeypatch):
    env = _env_without(monkeypatch, OC_PUSH_OVERRIDE="1")
    res = fork.run(_line(fork.ungated), env=env)
    assert res.rc == 0, "OC_PUSH_OVERRIDE=1 did not allow: rc=%s\n%s" % (
        res.rc, res.combined[-800:])
    assert "OC_PUSH_OVERRIDE=1" in res.err and "bypass" in res.err, \
        "the override was silent: %r" % res.err


# ---------------------------------------------------------------------------
# 10. NON-VACUITY — each arm, neutered, reds the leg that claims to test it
# ---------------------------------------------------------------------------
def _mutant(scratch, name, needle, replacement):
    """Write a copy of the hook with ONE needle replaced; assert it was there."""
    src = HOOK.read_text()
    assert needle in src, \
        "NEUTER TARGET GONE from hooks/pre-push — the mutant below tests nothing:\n%s" % needle
    mutated = src.replace(needle, replacement)
    assert mutated != src
    path = scratch.path / ("pp-mutant-%s" % name)
    path.write_text(mutated)
    path.chmod(0o755)
    return path


def test_neutered_marker_arm_reds_the_allow_leg(fork, monkeypatch, scratch):
    mutant = _mutant(
        scratch, "no-marker-arm",
        'if [ -n "${OC_PREPUSH_ALLOW_SHA:-}" ] && [ "$OC_PREPUSH_ALLOW_SHA" = "$local_sha" ]; then',
        "if false; then")
    env = _env_without(monkeypatch, OC_PREPUSH_ALLOW_SHA=fork.ungated)
    res = fork.run(_line(fork.ungated), env=env, hook=mutant)
    assert res.rc == 1, \
        "with arm 2 neutered the marker leg STILL passed — it is vacuous"


def test_neutered_refusal_arm_reds_the_refuse_leg(fork, monkeypatch, scratch):
    mutant = _mutant(
        scratch, "no-refusal",
        '[ "$fail" = 1 ] && exit 1\nexit 0',
        "exit 0")
    env = _env_without(monkeypatch)
    res = fork.run(_line(fork.ungated), env=env, hook=mutant)
    assert res.rc == 0, \
        "with the refusal arm neutered the push was still refused — arm 4 is not what refuses"


def test_removed_bump_arm_reds_the_bump_allow_leg(fork, monkeypatch, scratch):
    mutant = _mutant(
        scratch, "no-bump-arm",
        'if [ -n "$_tip" ] && [ "${#_fields[@]}" -eq 2 ] && [ "${_fields[1]}" = "$_tip" ] \\',
        "if false \\")
    bump = fork.commit_tree(fork.tip)
    env = _env_without(monkeypatch)
    res = fork.run(_line(bump), env=env, hook=mutant)
    assert res.rc == 1, \
        "with arm 3 removed the bump commit was still allowed — another arm is doing its work"


def test_subject_only_mutant_reds_the_wrong_parent_leg(fork, monkeypatch, scratch):
    mutant = _mutant(
        scratch, "subject-only",
        '[ "${_fields[1]}" = "$_tip" ] \\',
        "true \\")
    bump = fork.commit_tree(fork.ungated)
    env = _env_without(monkeypatch)
    res = fork.run(_line(bump), env=env, hook=mutant)
    assert res.rc == 0, (
        "the subject-only mutant did NOT allow the wrong-parent bump — so the "
        "refusal leg is not actually testing the parent check")


# ---------------------------------------------------------------------------
# 11. the tracked file is the one INSTALLED, and the install line is documented
# ---------------------------------------------------------------------------
def test_source_of_record_documents_the_install_line():
    src = HOOK.read_text()
    assert "install -m 0755 hooks/pre-push /root/opencrabs/.git/hooks/pre-push" in src, \
        "the hook header lost the install line — box state would silently drift"
    assert HOOK.stat().st_mode & 0o111, "hooks/pre-push is not executable"
