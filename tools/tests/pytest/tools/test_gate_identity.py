"""#258 — a GREEN gated run must be green FOR THE SHA BEING LANDED.

THE DEFECT. ``oc-build``'s #355 GATE-BEFORE-LAND reads a ``--gated-run`` id and
asks ``gate_verdict_for_run`` for a verdict. That helper reads
``.conclusion`` from the runs API and nothing else, so any run that concluded
``success`` satisfies it — including a run dispatched for a DIFFERENT commit.
The landing is then authorised by somebody else's evidence. This is not
hypothetical: ``oc-gate``'s own adoption pin records the measured case (#631),
three concurrent dispatches whose run-list fields were IDENTICAL while their
job names pinned three different shas.

THE FIX. ``oc-verify-job`` is the fleet's answer to exactly this question —
"was THIS run dispatched for THIS sha?" — and until now no code path called it.
``oc-build`` now consults it on the GREEN arm only (a red or in-flight run is
already refused, and paying a ``gh`` read to confirm the identity of a verdict
about to be rejected would slow the refusal path for nothing).

WHY THE PAIR. A single refusal leg would also pass for a gate that refuses
every run it is shown, which is the §51 "a gate that always says no proves
nothing" lesson. The second leg presents the SAME green run pinned to the sha
being landed and requires the landing to SUCCEED and to actually move the
remote. The two legs differ only in the job-name embed.

WHY THE REMOTE IS HELD BEHIND THE SHA. ``pushed=no`` is only evidence if a push
was possible. Each leg first rewinds the bare remote to ``sha~1``, so "did not
push" can genuinely redden; the positive leg then proves the same fixture DOES
push when the identity binds, which is the control that keeps the negative leg
honest.

THE ``OC_GH`` SEAM. ``oc-verify-job`` bound a bare ``gh`` while every sibling
binds ``${OC_GH:-gh}``, so the chain's pinned CLI never reached it — and no leg
could drive a real invocation offline. That is fixed in the tool, and
``oc-build`` hands its own ``$GH`` down as ``OC_GH`` explicitly. The stub here
is wired ONLY through those seams, so if the hand-off regresses the child
reaches for the real ``gh`` and the leg fails rather than passing quietly.
"""

from __future__ import annotations

import os
import uuid

import pytest

import conftest as cf

BUILD = cf.tool_path("oc-build")

# A run id that is not 777: the battery's own blocklist pattern-matches a
# chmod call near the literal string "777" and refuses the command outright.
GATED_RUN = "424242"

OTHER_SHA = "b" * 40

GH_STUB = """#!/usr/bin/env bash
case "$*" in
  *"actions/runs/"*"/jobs"*) printf '{"jobs":[{"name":"Linux amd64 (%s, telegram)"}]}\\n' "${OC_TEST_GATED_SHA}" ;;
  *"actions/runs/"*)        printf '{"status":"completed","conclusion":"success"}\\n' ;;
  *"--json jobs"*)          printf '{"jobs":[{"name":"Linux amd64 (%s, telegram)"}]}\\n' "${OC_TEST_GATED_SHA}" ;;
  *"run view"*)             printf '{"status":"completed","conclusion":"success","displayTitle":"x","headSha":"%s","name":"x"}\\n' "${OC_TEST_GATED_SHA}" ;;
  *) echo '{}' ;;
esac
"""


@pytest.fixture
def landing(git_repo, scratch):
    """A fork repo 1 commit ahead of a bare remote, plus a gh stub.

    Returns ``(repo, remote, sha, state_dir, stub)``.
    """
    # A unique name per test: this fixture is used by three legs and the
    # battery runs with ``-n 2``, so a fixed name has two workers building the
    # SAME two repos at once. Measured 2026-11-29: the collision surfaced as an
    # ERROR in whichever leg lost the race, not as a failure — i.e. it would
    # have read as "flaky infrastructure" rather than as a fixture defect.
    tag = uuid.uuid4().hex[:8]
    remote = git_repo(name="land-remote-" + tag, bare=True)
    repo = git_repo(name="land-repo-" + tag)
    repo.git("commit", "-q", "--allow-empty", "-m", "second")
    sha = repo.git("rev-parse", "HEAD").stdout.strip()
    repo.git("push", "-q", str(remote), "HEAD~1:refs/heads/main")

    stub = scratch.path / ("landing-gh-" + tag)
    stub.write_text(GH_STUB)
    os.chmod(stub, 0o755)

    val = scratch.path / ("val-ok-" + tag)
    val.write_text("#!/bin/sh\nexit 0\n")
    os.chmod(val, 0o755)

    # Same reason as the repo names above: every artefact this fixture creates
    # is per-test, or two workers collide on a shared ``scratch.path``.
    state = scratch.path / ("land-state-" + tag)
    state.mkdir()
    return repo, remote, sha, state, stub, val


def _ship(run_tool, landing, gated_sha):
    repo, remote, sha, state, stub, val = landing
    # Hold the remote behind the sha so "did not push" is a real observation.
    repo.git("push", "-q", "-f", str(remote), sha + "~1:refs/heads/main")
    before = repo.git("--git-dir", str(remote), "rev-parse",
                      "refs/heads/main").stdout.strip()
    res = run_tool(
        ["bash", str(BUILD), "ship", "--sha", sha, "--execute", "--wait", "0",
         "--gated-run", GATED_RUN],
        timeout=300, cwd=repo,
        env={
            "OC_DEPLOY_STATE_DIR": str(state),
            "OC_DEPLOY_REMOTE": str(remote),
            "OC_DEPLOY_VALIDATE": str(val),
            "OC_DEPLOY_GH": str(stub),
            "OC_TEST_GATED_SHA": gated_sha,
            "OC_SHIPCHAIN_FREEZE_OVERRIDE": "1",
            "OC_TOOLS_NOLOG": "1",
        })
    after = repo.git("--git-dir", str(remote), "rev-parse",
                     "refs/heads/main").stdout.strip()
    return res, before, after


def test_green_run_for_a_different_sha_is_refused(run_tool, landing):
    """#258 THE LEG: a success run pinned to ANOTHER sha must not land.

    Reverting the identity gate in ``oc-build`` flips this leg to rc 0 with the
    remote MOVED — the bypass — which is what makes it discriminating rather
    than merely green.
    """
    res, before, after = _ship(run_tool, landing, OTHER_SHA)

    assert res.rc == 2, (
        "a GREEN run dispatched for a DIFFERENT sha authorised the landing "
        "(rc=%s, want 2).\n%s" % (res.rc, res.combined[-1500:]))
    assert "OC_DEPLOY_GATE=gate-identity-mismatch" in res.combined, (
        "refused without the identity token, so the lane cannot tell this from "
        "any other gate refusal:\n%s" % res.combined[-1500:])
    assert after == before, (
        "remote main MOVED (%s -> %s) although the gating run pinned another "
        "sha" % (before[:8], after[:8]))


def test_green_run_for_this_sha_still_lands(run_tool, landing):
    """CONTROL: the same run, now pinning the shipped sha, must land.

    Without this the leg above is satisfied by a gate that refuses everything.
    """
    repo, remote, sha, state, stub, val = landing
    res, before, after = _ship(run_tool, landing, sha)

    assert res.rc == 0, (
        "a correctly-bound GREEN gate was refused (rc=%s, want 0)\n%s"
        % (res.rc, res.combined[-1500:]))
    assert after != before, "the landing did not reach the remote at all"


def test_a_missing_jobverify_is_named_as_a_tree_fault(run_tool, landing):
    """A missing tool is a broken checkout, not a verdict about the run.

    #932 discipline: "identity check failed" and "your tree is incomplete" have
    opposite remedies. The tool must say which one it is.
    """
    repo, remote, sha, state, stub, val = landing
    repo.git("push", "-q", "-f", str(remote), sha + "~1:refs/heads/main")
    res = run_tool(
        ["bash", str(BUILD), "ship", "--sha", sha, "--execute", "--wait", "0",
         "--gated-run", GATED_RUN],
        timeout=300, cwd=repo,
        env={
            "OC_DEPLOY_STATE_DIR": str(state),
            "OC_DEPLOY_REMOTE": str(remote),
            "OC_DEPLOY_VALIDATE": str(val),
            "OC_DEPLOY_GH": str(stub),
            "OC_DEPLOY_JOBVERIFY": str(state / "no-such-tool"),
            "OC_TEST_GATED_SHA": sha,
            "OC_SHIPCHAIN_FREEZE_OVERRIDE": "1",
            "OC_TOOLS_NOLOG": "1",
        })
    assert res.rc == 2, "rc=%s, want 2\n%s" % (res.rc, res.combined[-1200:])
    assert "jobverify-missing" in res.combined, (
        "a missing identity tool was not named as a LOCAL TREE fault:\n%s"
        % res.combined[-1200:])
