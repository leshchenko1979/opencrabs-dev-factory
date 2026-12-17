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

THE SECOND SEAM (#291). ``OC_DEPLOY_GH`` is not the only remote read in this
chain. ``oc-build ship`` resolves an omitted ``--features`` through
``oc-features``, which binds its OWN two seams::

    tools/ship/oc-features:74    REPO="${OC_CARRIER_REPO:-$HOME/opencrabs}"
    tools/ship/oc-features:137   GH_BIN="${OC_CARRIER_GH:-gh}"

Pinning only the ``OC_DEPLOY_*`` family left the feature resolution falling
through to the real ``gh`` against the real fork ref — then the carrier branch
``leshchenko1979/opencrabs@ci/quick-build-linux``, now ``main`` since the
carrier was retired 2026-12-17 (#410) — a LIVE ``gh api`` call on every leg.
The failure it produced was about the carrier, never about the gate::

    oc-features: carrier yml unreadable at leshchenko1979/opencrabs@ci/quick-build-linux
                 (gh api rc=1) — no fallback read (rc 3)

so any network blip or API rate limit reddened a leg that says nothing about
the code under test (caught in the #289 C2 arm; passes isolated). Both carrier
seams are pinned here, in the shape ``oc-features``' own selftest uses: a
fixture repo whose origin is a GITHUB-SHAPED slug (so the read must be remote,
by construction) plus a stub ``gh`` that serves the pinned yml. Nothing in this
module reaches the network.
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

# #387 — THE UNREADABLE INSTRUMENT. Every read this stub serves SUCCEEDS except
# the one ``oc-verify-job`` makes for the run, which fails the way a box that
# could not ASK fails: a TRANSPORT fault, not a 404.
#
# The distinction is the whole point. ``oc-verify-job`` decides "the run is
# ABSENT" only on gh's own 404 wording (``vj_classify_failure``: ``*404*`` /
# ``*Not Found*`` / ``*not found*``); anything else is rc 6 UNREADABLE. So the
# stub's stderr must carry a pattern from the tool's narrow transport list
# (``TLS handshake timeout``, ``dial tcp``, ``502 Bad Gateway``, ...) and MUST
# NOT carry any of the absence wording — otherwise the leg would be pinning
# rc 5, the arm #383 already split off, and would prove nothing about rc 6.
#
# The gate's OWN verdict read (``gh api repos/<fork>/actions/runs/<id>``) still
# answers completed/success, because that read must succeed for the chain to
# reach the identity arm at all: a fixture that broke BOTH reads would redden
# the leg at ``gate-inflight``/``gate-missing`` and never exercise rc 6.
TRANSPORT_GH_STUB = """#!/usr/bin/env bash
case "$*" in
  *"run view"*) printf '%s\\n' 'Post "https://api.github.com/repos/leshchenko1979/opencrabs/actions/runs/424242": net/http: TLS handshake timeout' >&2; exit 1 ;;
  *"actions/runs/"*)        printf '{"status":"completed","conclusion":"success"}\\n' ;;
  *) echo '{}' ;;
esac
"""

# The carrier yml the fixture repo serves. Same bytes the live carrier carries:
# a `features:` input with a `default:`, which is the only thing `oc-features`
# extracts. Held here rather than read from the checkout so the leg cannot go
# red because somebody edited the workflow.
CARRIER_YML = """name: quick-build-linux
on:
  workflow_dispatch:
    inputs:
      source_ref:
        description: full 40-char sha
        required: true
      features:
        description: 'Cargo feature set passed to --features (comma-separated)'
        required: false
        default: 'telegram,code-graph,browser,eval'
jobs:
  build:
    runs-on: ubuntu-latest
"""

# The carrier `gh` stub: serves the pinned yml for the ONE read `oc-features`
# makes, and fails LOUDLY on anything else, so a seam that regresses to the
# live `gh` cannot pass quietly here.
CARRIER_GH_STUB = """#!/usr/bin/env bash
for a in "$@"; do
  case "$a" in
    repos/*/contents/*) cat "$OC_CARRIER_FX"; exit 0 ;;
  esac
done
echo "carrier-gh stub: unexpected args: $*" >&2
exit 1
"""


@pytest.fixture
def landing(git_repo, scratch):
    """A fork repo 1 commit ahead of a bare remote, plus a gh stub.

    Returns ``(repo, remote, sha, state_dir, stub)``.
    """
    # ``tag`` is still required for the non-repo artefacts below (``landing-gh-``,
    # ``val-ok-``, ``land-state-``), which this fixture creates directly in the
    # session-scoped ``scratch``. The REPO names no longer need it — ``git_repo``
    # now mints a unique directory per call — but they keep it so a failure path
    # still identifies the leg.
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

    # #291 — THE SECOND REMOTE SEAM. ``oc-features`` (reached by ``oc-build
    # ship`` for an omitted ``--features``) binds ``OC_CARRIER_REPO`` and
    # ``OC_CARRIER_GH``, NOT the ``OC_DEPLOY_*`` family this fixture already
    # stubbed. Unpinned, feature resolution made a live ``gh api`` call against
    # leshchenko1979/opencrabs and reddened the leg on any network blip.
    # Same shape as oc-features' own selftest: the origin is a GITHUB-SHAPED
    # slug (so the read must be remote — a local bare remote cannot serve it)
    # and a stub ``gh`` answers the contents URL from the pinned yml.
    carrier_repo = git_repo(name="land-carrier-" + tag)
    carrier_repo.git("remote", "add", "origin",
                     "git@github.com:fixture/carrier.git")
    carrier_yml = scratch.path / ("carrier-yml-" + tag)
    carrier_yml.write_text(CARRIER_YML)
    carrier_gh = scratch.path / ("carrier-gh-" + tag)
    carrier_gh.write_text(CARRIER_GH_STUB)
    os.chmod(carrier_gh, 0o755)

    carrier_env = {
        "OC_CARRIER_REPO": str(carrier_repo.path),
        "OC_CARRIER_GH": str(carrier_gh),
        "OC_CARRIER_FX": str(carrier_yml),
    }
    return repo, remote, sha, state, stub, val, carrier_env


def _ship(run_tool, landing, gated_sha):
    repo, remote, sha, state, stub, val, carrier_env = landing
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
            **carrier_env,          # #291: OC_CARRIER_REPO / OC_CARRIER_GH / FX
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
    repo, remote, sha, state, stub, val, _carrier = landing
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
    repo, remote, sha, state, stub, val, carrier_env = landing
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
            **carrier_env,          # #291: same two carrier seams as _ship()
        })
    assert res.rc == 2, "rc=%s, want 2\n%s" % (res.rc, res.combined[-1200:])
    assert "jobverify-missing" in res.combined, (
        "a missing identity tool was not named as a LOCAL TREE fault:\n%s"
        % res.combined[-1200:])

def test_an_unreadable_identity_read_is_not_a_mismatch(run_tool, landing):
    """#387 THE LEG: rc 6 UNREADABLE must NOT wear the mismatch token.

    ``oc-verify-job`` returns rc 6 when the box could not ASK — transport, auth,
    rate limit, 5xx — and rc 5/4 when the API ANSWERED (run absent / built
    another sha). ``oc-build`` splits those into two tokens because they carry
    OPPOSITE remedies: ``gate-identity-mismatch`` says "that run built another
    commit, re-gate", while ``gate-identity-unreadable`` says "the instrument
    failed, RETRY the read and dispatch nothing".

    Collapsing the rc 6 arm back into the mismatch branch is the exact #383
    defect: a TLS blip told a lane its already-GREEN build did not exist and
    cost a ~25 min re-dispatch. Every other leg in this module stays green
    under that collapse, which is why this one exists — it is the only
    assertion that reddens.

    The stub below fails ONLY the ``gh run view`` read (the identity read) and
    answers the gate's own ``gh api .../actions/runs/<id>`` verdict read with
    completed/success, so the chain genuinely reaches the identity arm and dies
    there. Its stderr is a transport fault, never 404 wording — otherwise this
    would be pinning rc 5, the arm #383 already split off.
    """
    repo, remote, sha, state, _stub, val, carrier_env = landing
    transport_gh = state / "gh-transport"
    transport_gh.write_text(TRANSPORT_GH_STUB)
    os.chmod(transport_gh, 0o755)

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
            "OC_DEPLOY_GH": str(transport_gh),
            "OC_TEST_GATED_SHA": sha,
            # The instrument must retry inside oc-verify-job (#383) but the leg
            # must not spend seconds doing it: 0 delay keeps the four attempts
            # (1 + the 3 default retries) instantaneous.
            "OC_VERIFY_JOB_RETRY_DELAY": "0",
            "OC_SHIPCHAIN_FREEZE_OVERRIDE": "1",
            "OC_TOOLS_NOLOG": "1",
            **carrier_env,          # #291: OC_CARRIER_REPO / OC_CARRIER_GH / FX
        })
    after = repo.git("--git-dir", str(remote), "rev-parse",
                     "refs/heads/main").stdout.strip()

    assert res.rc == 2, (
        "an UNREADABLE identity read did not refuse the landing with rc 2 "
        "(rc=%s)\n%s" % (res.rc, res.combined[-1500:]))
    assert "OC_DEPLOY_GATE=gate-identity-unreadable" in res.combined, (
        "rc 6 was not carried out as the UNREADABLE token, so the lane is told "
        "the run built another commit when in fact nobody ever asked:\n%s"
        % res.combined[-1500:])
    assert "OC_DEPLOY_GATE=gate-identity-mismatch" not in res.combined, (
        "the UNREADABLE arm collapsed into the MISMATCH branch — the #383 "
        "defect: a transport blip now reads as 'that run built another "
        "commit', whose remedy (re-dispatch) burns a gate cycle on a build "
        "that may already be GREEN:\n%s" % res.combined[-1500:])
    assert after == before, (
        "remote main MOVED (%s -> %s) although the identity was never checked"
        % (before[:8], after[:8]))
