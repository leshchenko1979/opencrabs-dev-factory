"""#331 MUTATION CONTROL — prove the pytest legs redden when the fix is removed.

The user's standing rule: every fix leg needs a mutation control that REDDENS
when the fix is deleted, and the revert must be VERIFIED, not asserted.

This module is the *negative* half of ``test_carrier_run_pin.py``. It copies
the live tool into a self-contained mirror tree, deletes the fix, and runs the
SAME fixture the positive legs use. Each case asserts the pre-fix defect
reproduces: the ship names the PEER run instead of its own.

It must NOT touch ``tools/ship/oc-build`` or ``tools/ship/oc-status`` — a live
ship chain executes those — so the mutation is applied to a copy under the
pytest tmp dir, never in place.
"""

from __future__ import annotations

import os
import uuid

import pytest

import conftest as cf

BUILD = cf.tool_path("oc-build")
STATUS = cf.tool_path("oc-status")

OWN_RUN = "331002"
PEER_RUN = "331001"

GH_STUB = """#!/usr/bin/env bash
case "$*" in
  *workflows/quick-build-linux.yml/runs*event=workflow_dispatch*)
    printf '{"workflow_runs":[{"id":%s,"created_at":"2099-01-01T00:00:00Z"},{"id":%s,"created_at":"2099-01-01T00:00:00Z"}]}\\n' \
      "$OC_TEST_PEER_RUN" "$OC_TEST_OWN_RUN" ;;
  *actions/runs/"$OC_TEST_PEER_RUN"/jobs*)
    echo '{"jobs":[{"name":"ORDER gates"}]}' ;;
  *actions/runs/"$OC_TEST_PEER_RUN"*)
    printf '{"status":"completed","conclusion":"failure","created_at":"2099-01-01T00:00:00Z","head_sha":"%s"}\\n' \
      "$OC_TEST_TIP" ;;
  *actions/runs/"$OC_TEST_OWN_RUN"/jobs*)
    printf '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (%s, telegram)"}]}\\n' \
      "$OC_TEST_SHIPPED" ;;
  *actions/runs/"$OC_TEST_OWN_RUN"*)
    printf '{"status":"completed","conclusion":"success","created_at":"2099-01-01T00:00:00Z","head_sha":"%s"}\\n' \
      "$OC_TEST_TIP" ;;
  *) echo '{}' ;;
esac
"""

STATUS_GH_STUB = """#!/usr/bin/env bash
case "$*" in
  *runs?status=success*)
    printf '{"workflow_runs":[{"id":%s},{"id":%s}]}\\n' "$OC_TEST_PEER_RUN" "$OC_TEST_OWN_RUN" ;;
  *actions/runs/"$OC_TEST_PEER_RUN"/jobs*)
    printf '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (%s, telegram)"}]}\\n' "$OC_TEST_PEER_BUILT" ;;
  *actions/runs/"$OC_TEST_OWN_RUN"/jobs*)
    printf '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (%s, telegram)"}]}\\n' "$OC_TEST_SHIPPED" ;;
  *actions/runs/*)
    echo '{"status":"completed","conclusion":"success"}' ;;
  *) echo '{}' ;;
esac
"""

CARRIER_YML = """name: quick-build-linux
on:
  workflow_dispatch:
    inputs:
      source_ref:
        description: full 40-char sha
        required: true
      features:
        description: 'Cargo feature set'
        required: false
        default: 'telegram'
jobs:
  build:
    runs-on: ubuntu-latest
"""

CARRIER_GH_STUB = """#!/usr/bin/env bash
for a in "$@"; do
  case "$a" in
    repos/*/contents/*) cat "$OC_CARRIER_FX"; exit 0 ;;
  esac
done
echo "carrier-gh stub: unexpected args: $*" >&2
exit 1
"""


def _exec(p, body):
    p.write_text(body)
    os.chmod(p, 0o755)
    return p


@pytest.fixture
def mirror(scratch):
    """A self-contained tools tree the mutated copy can live in.

    A copy under ``scratch`` alone dies 2 "broken LOCAL TOOL TREE" before any
    arm runs (the oc-root walk finds no lib/), so the control would assert
    against a binary that never started. This mirrors the real lib/ plus every
    stage the tool reaches by name.
    """
    import shutil

    root = scratch.path / ("p331m-" + uuid.uuid4().hex[:8])
    (root / "tools").mkdir(parents=True)
    shutil.copytree(cf.TOOLS_DIR / "lib", root / "tools" / "lib")
    (root / "tools" / "ship").mkdir()
    for peer in ("oc-fanout", "oc-status", "oc-build", "oc-swap", "oc-features"):
        src = cf.TOOLS_DIR / "ship" / peer
        if src.is_file():
            shutil.copy2(src, root / "tools" / "ship" / peer)
    return root / "tools" / "ship"


@pytest.fixture
def lane(git_repo, scratch):
    tag = uuid.uuid4().hex[:8]
    remote = git_repo(name="p331m-remote-" + tag, bare=True)
    repo = git_repo(name="p331m-repo-" + tag)
    repo.git("commit", "-q", "--allow-empty", "-m", "second")
    sha = repo.git("rev-parse", "HEAD").stdout.strip()
    repo.git("push", "-q", str(remote), "HEAD~1:refs/heads/main")
    tip = repo.git("commit-tree", sha + "^{tree}", "-p", sha,
                   "-m", "fixture: carrier tip").stdout.strip()

    state = scratch.path / ("p331m-state-" + tag)
    state.mkdir()
    stub = _exec(scratch.path / ("p331m-gh-" + tag), GH_STUB)
    status_stub = _exec(scratch.path / ("p331m-sgh-" + tag), STATUS_GH_STUB)
    val = _exec(scratch.path / ("p331m-val-" + tag), "#!/bin/sh\nexit 0\n")

    carrier_repo = git_repo(name="p331m-carrier-" + tag)
    carrier_repo.git("remote", "add", "origin",
                     "git@github.com:fixture/carrier.git")
    carrier_yml = scratch.path / ("p331m-yml-" + tag)
    carrier_yml.write_text(CARRIER_YML)
    carrier_gh = _exec(scratch.path / ("p331m-cgh-" + tag), CARRIER_GH_STUB)

    return {
        "repo": repo, "remote": remote, "sha": sha, "tip": tip,
        "state": state, "stub": stub, "status_stub": status_stub, "val": val,
        "carrier_env": {
            "OC_CARRIER_REPO": str(carrier_repo.path),
            "OC_CARRIER_GH": str(carrier_gh),
            "OC_CARRIER_FX": str(carrier_yml),
        },
    }


def _run_ship(run_tool, lane, tool):
    return run_tool(
        ["bash", str(tool), "ship", "--sha", lane["sha"],
         "--allow-ungated-push",
         "pytest fixture: local temp repo, no live gate exists",
         "--execute", "--wait", "20"],
        timeout=300, cwd=lane["repo"],
        env={
            "OC_DEPLOY_STATE_DIR": str(lane["state"]),
            "OC_DEPLOY_REPO": str(lane["repo"].path),
            "OC_DEPLOY_REMOTE": str(lane["remote"]),
            "OC_DEPLOY_VALIDATE": str(lane["val"]),
            "OC_DEPLOY_GH": str(lane["stub"]),
            "OC_DEPLOY_POLL_INTERVAL": "1",
            "OC_TEST_OWN_RUN": OWN_RUN,
            "OC_TEST_PEER_RUN": PEER_RUN,
            "OC_TEST_SHIPPED": lane["sha"],
            "OC_TEST_TIP": lane["tip"],
            "OC_TOOLS_NOLOG": "1",
            **lane["carrier_env"],
        })


def test_removing_the_pin_alone_still_lands_on_our_own_run(run_tool, lane, mirror):
    """DEFENCE IN DEPTH, measured rather than assumed.

    With the pin disabled the ship falls back to the scoped scan — and the
    scan still refuses the peer, because its job names decode to NO sha. The
    ship therefore still lands on its own run. That is the SECOND layer doing
    the work the pin does, and it is worth a leg of its own: it says the two
    defences are independent, so a future change that weakens one does not
    silently reopen #331.
    """
    src = BUILD.read_text()
    needle = '        if pin_dispatched_carrier_run "$FORK" "$SHA" "$_DISPATCH_AT"; then'
    assert src.count(needle) == 1, (
        "the pin call site is not unique (%d matches) — the mutation cannot be "
        "scoped" % src.count(needle))

    neutered = mirror / "oc-build"
    # `if false; then` keeps the shell valid and disables ONLY the pin arm, so
    # ADOPT_WAIT_RID stays empty and the poll must guess.
    neutered.write_text(src.replace(needle, '        if false; then'))
    os.chmod(neutered, 0o755)

    res = _run_ship(run_tool, lane, neutered)

    assert "PINNED dispatched carrier run" not in res.combined, (
        "the pin still fired after the call was disabled:\n%s"
        % res.combined[-2000:])
    assert "could not resolve its id" in res.combined, (
        "with the pin disabled the tool should have WARNED it could not pin "
        "(an unpinned ship must never be silent):\n%s"
        % res.combined[-2000:])
    assert "decodes to no built sha" in res.combined, (
        "the scan did not refuse the peer on the decode rule:\n%s"
        % res.combined[-2500:])
    assert "SHIP-WAIT: run %s GREEN" % OWN_RUN in res.combined, (
        "with the pin disabled the scan should still have landed on our own "
        "run:\n%s" % res.combined[-2500:])
    assert "SHIP-WAIT: run %s" % PEER_RUN not in res.combined, (
        "the peer won even though its job names decode to no sha:\n%s"
        % res.combined[-2500:])


def test_restoring_the_pre_fix_scan_adopts_the_peer(run_tool, lane, mirror):
    """FULL PRE-FIX RECONSTRUCTION — the mutation control proper.

    Both layers removed: the pin disabled AND the removed ``head_sha``
    fallback spliced back in. This is the code as it stood when #331 was
    measured, and the same fixture must now reproduce the defect: the ship
    reports on the peer's run. If this leg passes, the positive legs are
    testing something real; if the fix were reverted wholesale, this is the
    behaviour they would be looking at.
    """
    src = BUILD.read_text()

    pin = '        if pin_dispatched_carrier_run "$FORK" "$SHA" "$_DISPATCH_AT"; then'
    assert src.count(pin) == 1, "pin call site not unique"

    cand = ('            CAND_SHA="$(shipwait_candidate_built_sha "$CANDID" '
            '|| true)"')
    assert src.count(cand) == 1, (
        "the scan's built-sha call site is not unique (%d matches)"
        % src.count(cand))
    # The exact expression #331 removed: fall back to the run's head_sha, which
    # for a workflow_dispatch carrier run is the CARRIER BRANCH TIP — one value
    # shared by every run on that branch, containing every landed sha.
    fallback = (
        cand + '; [ -n "$CAND_SHA" ] || CAND_SHA="$("$GH" api '
        '"repos/$FORK/actions/runs/$CANDID" 2>/dev/null | jq -r '
        '".head_sha // empty" 2>/dev/null)"')

    mutated = src.replace(pin, '        if false; then').replace(cand, fallback)
    assert mutated != src, "the mutation changed nothing"

    neutered = mirror / "oc-build"
    neutered.write_text(mutated)
    os.chmod(neutered, 0o755)

    res = _run_ship(run_tool, lane, neutered)

    assert "SHIP-WAIT: run %s" % PEER_RUN in res.combined, (
        "the pre-fix scan did not adopt the peer (%s), so the fixture does not "
        "reproduce #331 and the positive legs prove nothing:\n%s"
        % (PEER_RUN, res.combined[-2500:]))
    assert "SHIP-WAIT: run %s GREEN" % OWN_RUN not in res.combined, (
        "the pre-fix scan still landed on our own run — the mutation is not "
        "faithful to the measured defect:\n%s" % res.combined[-2500:])


def test_removing_the_identity_rank_makes_status_report_the_peer(run_tool, lane, mirror):
    """Drop the expected-sha argument: the poll reverts to pure recency."""
    src = STATUS.read_text()
    needle = '      poll_select_run "$RUNS_JSON" "${SHA:-}"'
    assert src.count(needle) == 1, (
        "poll_select_run call site is not unique (%d matches)"
        % src.count(needle))

    neutered = mirror / "oc-status"
    neutered.write_text(src.replace(needle, '      poll_select_run "$RUNS_JSON" ""'))
    os.chmod(neutered, 0o755)

    res = run_tool(
        ["bash", str(neutered), "poll", "--sha", lane["sha"], "--wait", "0"],
        timeout=300, cwd=lane["repo"],
        env={
            "OC_DEPLOY_STATE_DIR": str(lane["state"]),
            "OC_DEPLOY_GH": str(lane["status_stub"]),
            "OC_DEPLOY_POLL_INTERVAL": "1",
            "OC_TEST_OWN_RUN": OWN_RUN,
            "OC_TEST_PEER_RUN": PEER_RUN,
            "OC_TEST_SHIPPED": lane["sha"],
            "OC_TEST_PEER_BUILT": lane["tip"],
            "OC_TEST_TIP": lane["tip"],
            "OC_TOOLS_NOLOG": "1",
            **lane["carrier_env"],
        })

    assert "built sha=%s" % lane["tip"] in res.combined, (
        "with identity dropped the poll should have named the peer's built sha "
        "(%s) — it did not, so the positive leg proves nothing:\n%s"
        % (lane["tip"], res.combined[-2500:]))
