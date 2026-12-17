"""#331 — a ship must report on the run IT created, never on a peer lane's.

THE DEFECT. ``gh workflow run`` returns no id. ``oc-build ship`` dispatched a
carrier run for sha S, recorded nothing, and then let its bounded poll
re-derive "its" run from an UNSCOPED recency scan::

    runs?per_page=5            # no branch, no event, no identity
    -> first row whose job names decode to S ... or to a DESCENDANT of S

A peer lane's run sat above this ship's own in that listing and won. Measured
2026-12-06: ship adopted **47654544626** (``source_ref=ci/forge-migration``,
dead ``GATE SHAPE FAIL: source_ref must be a full 40-hex sha``, having built
NOTHING) over its own **47654042689**, and reported a verdict about a tree it
never shipped.

The admission hole was the ``head_sha`` fallback. A carrier run is
``workflow_dispatch`` on the carrier ref (``ci/quick-build-linux`` when this was
measured 2026-12-06; ``main`` since the carrier was retired 2026-12-17, #410),
so its ``head_sha`` is the CARRIER BRANCH TIP — one value shared by every run on
that branch — and that
tip contains every landed sha as an ancestor. ``merge-base --is-ancestor $SHA
<head_sha>`` therefore admitted EVERY carrier run, including runs that died
before building anything. ``head_sha`` is not a statement about what a run
built; only the job names are (that is what ``run_built_sha`` decodes, #72).

THE FIX, three parts:

1. ``pin_dispatched_carrier_run`` resolves the created run's id at the one
   instant it is unambiguous — right after the dispatch, scoped to this
   workflow + this carrier branch + ``event=workflow_dispatch``, created
   at/after a pre-dispatch timestamp, and accepted only when the run's job
   names decode to the sha we asked it to build.
2. The fallback scan (used when no pin landed) applies the same three
   constraints and refuses a run that decodes to no sha at all.
3. ``oc-status poll`` — the same defect one stage later — ranks by IDENTITY
   when it was given ``--sha``: a run that BUILT the shipped sha outranks a
   newer run that merely contains it.

WHY THESE LEGS ARE PAIRED. A single "the peer did not win" assertion is
satisfied by a tool that reports nothing at all. Each negative leg therefore
carries a positive twin on the SAME fixture: the ship must land on the run it
created and say so. And each fix carries a mutation control — the pre-fix
behaviour is reconstructed in a COPY and must reproduce the defect — because a
leg that cannot be reddened proves nothing (the user's standing rule).

Nothing here reaches the network: every ``gh`` read is served by the stub.
"""

from __future__ import annotations

import os
import uuid

import pytest

import conftest as cf

BUILD = cf.tool_path("oc-build")
STATUS = cf.tool_path("oc-status")

# NOT 777-prefixed: the battery blocklist pattern-matches "777" near chmod.
OWN_RUN = "331002"
PEER_RUN = "331001"

# The stub. Two shapes matter:
#   * the PIN/SCAN listing is scoped (`...runs?event=workflow_dispatch&branch=`)
#     and answers PEER first (newest) then OWN — recency picks the peer;
#   * the peer's jobs carry NO decodable sha (a pre-build failure), while its
#     metadata carries head_sha = the carrier branch tip, a DESCENDANT of the
#     shipped sha. That is exactly the pair that made the removed fallback
#     deadly: without a decodable job name the old code fell back to head_sha
#     and the ancestry test then admitted a run that built nothing.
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

# oc-status's poll listing: peer FIRST so a recency rule names it.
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
  # factory #412 — the poll's containment gate asks compare/<want>...<built>.
  # In THIS fixture the peer run's tip is a DESCENDANT of the shipped sha (see
  # GH_STUB's note), so `ahead` is truthful: the substituted run really does
  # contain the requested commit. Answering `{}` would make the gate read
  # "unreadable" and refuse — correct behaviour, but it would turn this #331
  # recency control into a #412 refusal leg, already covered by deploy-selftest
  # 412a/412b/412c.
  *compare/*)
    # Honour --jq like the real gh: the poll asks for `.status` and parses the
    # bare word, not JSON.
    case "$*" in *"--jq"*) echo ahead ;; *) echo '{"status":"ahead"}' ;; esac ;;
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
def lane(git_repo, scratch):
    """A fork repo one commit ahead of its bare remote, plus both gh stubs.

    The CARRIER BRANCH TIP is a real object cut with ``commit-tree``: an
    unreferenced commit parented on the shipped sha. It leaves HEAD and the
    index untouched (a plain ``git commit`` would MOVE the tip and hand every
    later leg a different sha) while still satisfying
    ``merge-base --is-ancestor $SHA <tip>`` — the scan's own admission test,
    and the reason the removed ``head_sha`` fallback could admit a peer.
    """
    tag = uuid.uuid4().hex[:8]
    remote = git_repo(name="p331-remote-" + tag, bare=True)
    repo = git_repo(name="p331-repo-" + tag)
    repo.git("commit", "-q", "--allow-empty", "-m", "second")
    sha = repo.git("rev-parse", "HEAD").stdout.strip()
    repo.git("push", "-q", str(remote), "HEAD~1:refs/heads/main")

    tip = repo.git("commit-tree", sha + "^{tree}", "-p", sha,
                   "-m", "fixture: carrier branch tip (#331)").stdout.strip()
    assert tip and repo.git(
        "merge-base", "--is-ancestor", sha, tip).returncode == 0, (
        "fixture could not cut a carrier-tip descendant of the shipped sha; "
        "the peer temptation would be inert")

    state = scratch.path / ("p331-state-" + tag)
    state.mkdir()
    stub = _exec(scratch.path / ("p331-gh-" + tag), GH_STUB)
    status_stub = _exec(scratch.path / ("p331-status-gh-" + tag), STATUS_GH_STUB)
    val = _exec(scratch.path / ("p331-val-" + tag), "#!/bin/sh\nexit 0\n")

    # #291: oc-features binds its OWN two seams, not the OC_DEPLOY_* family.
    # Unpinned, an omitted --features makes a LIVE gh api call.
    carrier_repo = git_repo(name="p331-carrier-" + tag)
    carrier_repo.git("remote", "add", "origin",
                     "git@github.com:fixture/carrier.git")
    carrier_yml = scratch.path / ("p331-yml-" + tag)
    carrier_yml.write_text(CARRIER_YML)
    carrier_gh = _exec(scratch.path / ("p331-carrier-gh-" + tag),
                       CARRIER_GH_STUB)

    return {
        "repo": repo, "remote": remote, "sha": sha, "tip": tip,
        "state": state, "stub": stub, "status_stub": status_stub, "val": val,
        "carrier_env": {
            "OC_CARRIER_REPO": str(carrier_repo.path),
            "OC_CARRIER_GH": str(carrier_gh),
            "OC_CARRIER_FX": str(carrier_yml),
        },
    }


@pytest.fixture
def mirror(scratch):
    """A SELF-CONTAINED tools tree that a neutered copy can live in.

    A copy dropped in ``scratch`` cannot run: the oc-root bootstrap walks UP
    from the script for ``lib/oc-root.sh``, finds nothing, falls back to
    ``dirname($0)``, and dies 2 "broken LOCAL TOOL TREE" BEFORE any ship arm
    runs — so the control would assert against a binary that never started and
    redden for a fixture reason. The selftest has the same constraint and
    answers it by writing into the real tree; a pytest worker must not, since a
    live ship chain may be executing those files.

    So: a throwaway root with a REAL ``lib/`` (the resolver rejects a symlinked
    lib/ on purpose) and the peer tools this stage loads. The neutered copy is
    written in as ``ship/oc-build`` or ``ship/oc-status``.
    """
    import shutil

    root = scratch.path / ("p331-mirror-" + uuid.uuid4().hex[:8])
    (root / "tools").mkdir(parents=True)
    shutil.copytree(cf.TOOLS_DIR / "lib", root / "tools" / "lib")
    (root / "tools" / "ship").mkdir()
    # Every stage the tool reaches by NAME: oc_deploy_load_funcs pulls
    # oc-fanout/oc-status, and the features resolution execs ship/oc-features.
    # A missing one is a hard rc 2 before any arm under test runs.
    for peer in ("oc-fanout", "oc-status", "oc-build", "oc-swap",
                 "oc-features"):
        src = cf.TOOLS_DIR / "ship" / peer
        if src.is_file():
            shutil.copy2(src, root / "tools" / "ship" / peer)
    return root / "tools" / "ship"


def _ship(run_tool, lane, **extra):
    env = {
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
    }
    env.update(extra)
    return run_tool(
        ["bash", str(BUILD), "ship", "--sha", lane["sha"],
         "--allow-ungated-push",
         "pytest fixture: local temp repo, no live gate exists",
         "--execute", "--wait", "20"],
        timeout=300, cwd=lane["repo"], env=env)


# ---------------------------------------------------------------------------
# 1. THE PIN — a dispatched run is polled BY ID
# ---------------------------------------------------------------------------

def test_pinned_dispatch_polls_the_run_it_created(run_tool, lane):
    """The ship must name the run it created, and never re-derive one.

    Under the pre-#331 code this leg fails two ways at once: no PINNED line
    exists at all, and the poll adopts the peer.
    """
    res = _ship(run_tool, lane)

    assert res.rc == 0, "rc=%s, want 0\n%s" % (res.rc, res.combined[-2000:])
    assert "PINNED dispatched carrier run %s" % OWN_RUN in res.combined, (
        "the dispatch arm did not pin the id of the run it created:\n%s"
        % res.combined[-2000:])
    assert "SHIP-WAIT: run %s GREEN" % OWN_RUN in res.combined, (
        "the poll did not report the pinned run:\n%s" % res.combined[-2000:])
    assert "SHIP-WAIT: run %s" % PEER_RUN not in res.combined, (
        "the poll re-derived peer run %s instead of the pinned %s — the "
        "#331 hole is back:\n%s"
        % (PEER_RUN, OWN_RUN, res.combined[-2000:]))


def test_the_pin_is_journaled(run_tool, lane):
    """A durable receipt of WHICH run a ship bound to, not just a log line."""
    res = _ship(run_tool, lane)
    assert res.rc == 0, res.combined[-2000:]
    shadow = (lane["state"] / "oc-deploy-shadow.log").read_text()
    assert "pinned-dispatched-run:%s" % OWN_RUN in shadow, (
        "no pinned-dispatched-run shadow row — the binding is not durable:\n%s"
        % shadow[-1500:])


# ---------------------------------------------------------------------------
# 2. THE FALLBACK SCAN — when no pin lands, the guess must still be honest
# ---------------------------------------------------------------------------

def test_unpinned_scan_refuses_a_run_that_built_nothing(run_tool, lane):
    """OC_DEPLOY_PIN_TRIES=0 forces the scan path.

    The peer decodes to NO sha (its only job is ORDER gates), so it cannot be
    the build of anything. The old code fell back to head_sha — the carrier
    branch tip, a descendant of our sha — and admitted it.
    """
    res = _ship(run_tool, lane, OC_DEPLOY_PIN_TRIES="0")

    assert res.rc == 0, "rc=%s, want 0\n%s" % (res.rc, res.combined[-2500:])
    assert "could not resolve its id" in res.combined, (
        "the unpinned dispatch was not announced (it must never be silent):\n%s"
        % res.combined[-2500:])
    assert "decodes to no built sha" in res.combined, (
        "the scan did not say WHY it refused the peer:\n%s"
        % res.combined[-2500:])
    assert "SHIP-WAIT: run %s GREEN" % OWN_RUN in res.combined, (
        "the scoped scan did not fall through to our own run:\n%s"
        % res.combined[-2500:])
    assert "SHIP-WAIT: run %s" % PEER_RUN not in res.combined, (
        "the scoped scan still adopted peer run %s — a run that built nothing "
        "was taken as the build of our sha:\n%s"
        % (PEER_RUN, res.combined[-2500:]))


def test_scan_refuses_a_run_created_before_the_dispatch(run_tool, lane):
    """A run older than the dispatch cannot be the run the dispatch created.

    Driven against the helper directly (the stub bakes a fixed ``created_at``
    into its rows, so the fixture cannot move the clock). Each case names the
    answer it must get, including the "cannot tell" cases: an unreadable or
    absent stamp must ADMIT, never exclude — turning "cannot tell" into "no
    run" is the #932 defect this rule must not reintroduce.
    """
    cases = [
        # (created_at, dispatch instant, expected)
        ("1999-01-01T00:00:00Z", "2026-12-06T13:22:05Z", "EXCLUDED"),  # before
        ("2026-12-06T13:22:04Z", "2026-12-06T13:22:05Z", "EXCLUDED"),  # 1s before
        ("2026-12-06T13:22:05Z", "2026-12-06T13:22:05Z", "ADMITTED"),  # equal
        ("2026-12-06T13:22:06Z", "2026-12-06T13:22:05Z", "ADMITTED"),  # after
        ("", "2026-12-06T13:22:05Z", "ADMITTED"),                     # absent
        ("not-a-date", "2026-12-06T13:22:05Z", "ADMITTED"),           # unreadable
        ("1999-01-01T00:00:00Z", "", "ADMITTED"),                     # no instant
    ]
    lines = ["OC_DEPLOY_FUNCS_ONLY=1 . %r >/dev/null 2>&1" % str(BUILD)]
    for at, since, want in cases:
        lines.append(
            'if shipwait_run_at_or_after "%s" "%s"; then echo "%s ADMITTED"; '
            'else echo "%s EXCLUDED"; fi' % (at, since, at or "<empty>",
                                             at or "<empty>"))
    res = run_tool(["bash", "-c", "\n".join(lines)], timeout=120,
                   cwd=lane["repo"], env={"OC_TOOLS_DIR": str(cf.TOOLS_DIR),
                                          "OC_TOOLS_NOLOG": "1"})
    for at, since, want in cases:
        label = at or "<empty>"
        assert "%s %s" % (label, want) in res.combined, (
            "shipwait_run_at_or_after(%r, %r) should have %s; got:\n%s"
            % (at, since, want, res.combined[-2000:]))


# ---------------------------------------------------------------------------
# 3. MUTATION CONTROL — reconstruct the pre-fix scan, the peer must win
# ---------------------------------------------------------------------------

def test_restoring_the_head_sha_fallback_lets_the_peer_win(run_tool, lane, mirror):
    """The control that keeps leg 2 honest.

    The removed ``head_sha`` fallback is spliced back into a COPY of the tool
    and the SAME fixture is re-run. It must now hand the ship to the peer (a
    RED naming %s), which is the measured pre-fix behaviour. If this leg
    passes WITHOUT the fallback being restored, leg 2 was never testing it.
    """
    src = BUILD.read_text()
    needle = ('            CAND_SHA="$(shipwait_candidate_built_sha "$CANDID" '
              '|| true)"')
    assert src.count(needle) == 1, (
        "the scan's built-sha call site is not unique — the control cannot be "
        "scoped (%d matches)" % src.count(needle))
    replacement = (
        '            CAND_SHA="$(shipwait_candidate_built_sha "$CANDID" '
        '|| true)"; [ -n "$CAND_SHA" ] || CAND_SHA="$("$GH" api '
        '"repos/$FORK/actions/runs/$CANDID" 2>/dev/null | jq -r '
        '".head_sha // empty" 2>/dev/null)"   # NEUTERED #331')
    neutered = mirror / "oc-build"
    neutered.write_text(src.replace(needle, replacement))
    os.chmod(neutered, 0o755)

    env = {
        "OC_DEPLOY_STATE_DIR": str(lane["state"]),
        "OC_DEPLOY_REPO": str(lane["repo"].path),
        "OC_DEPLOY_REMOTE": str(lane["remote"]),
        "OC_DEPLOY_VALIDATE": str(lane["val"]),
        "OC_DEPLOY_GH": str(lane["stub"]),
        "OC_DEPLOY_POLL_INTERVAL": "1",
        "OC_DEPLOY_PIN_TRIES": "0",
        "OC_TEST_OWN_RUN": OWN_RUN,
        "OC_TEST_PEER_RUN": PEER_RUN,
        "OC_TEST_SHIPPED": lane["sha"],
        "OC_TEST_TIP": lane["tip"],
        "OC_TOOLS_NOLOG": "1",
        **lane["carrier_env"],
    }
    res = run_tool(
        ["bash", str(neutered), "ship", "--sha", lane["sha"],
         "--allow-ungated-push",
         "pytest fixture: local temp repo, no live gate exists",
         "--execute", "--wait", "20"],
        timeout=300, cwd=lane["repo"], env=env)

    assert res.rc == 6, (
        "with the head_sha fallback restored the ship should have gone RED on "
        "the peer (rc 6); got rc=%s — the control is not reproducing the "
        "defect, so leg 2 proves nothing:\n%s"
        % (res.rc, res.combined[-2500:]))
    assert "SHIP-WAIT: run %s" % PEER_RUN in res.combined, (
        "the neutered copy did not name the peer:\n%s" % res.combined[-2500:])


# ---------------------------------------------------------------------------
# 4. oc-status POLL — identity outranks recency one stage later
# ---------------------------------------------------------------------------

def test_status_poll_prefers_the_run_that_built_the_shipped_sha(run_tool, lane):
    """Both runs decode here, so this is purely about ORDER.

    The peer is a genuine coalesced descendant (its job names decode to the
    carrier tip, which CONTAINS our sha) and it is newer. A recency rule names
    it, and the swap leg then arms ``swap-execute --sha <peer sha>`` —
    installing an artifact from a tree this chain never shipped.
    """
    res = run_tool(
        ["bash", str(STATUS), "poll", "--sha", lane["sha"], "--wait", "0"],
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

    assert res.rc == 0, "rc=%s, want 0\n%s" % (res.rc, res.combined[-2000:])
    assert "built sha=%s" % lane["sha"] in res.combined, (
        "the poll did not report the shipped sha:\n%s" % res.combined[-2000:])
    assert "built sha=%s" % lane["tip"] not in res.combined, (
        "the poll reported the PEER's built sha (%s, a descendant) instead of "
        "the shipped %s — the swap leg would install the wrong artifact:\n%s"
        % (lane["tip"], lane["sha"], res.combined[-2000:]))


def test_status_poll_recency_control(run_tool, lane, mirror):
    """Drop the expected-sha argument: the old pure-recency rule must return."""
    src = STATUS.read_text()
    needle = '      poll_select_run "$RUNS_JSON" "${SHA:-}"'
    assert src.count(needle) == 1, (
        "poll_select_run call site is not unique (%d matches)"
        % src.count(needle))
    neutered = mirror / "oc-status"
    neutered.write_text(src.replace(
        needle, '      poll_select_run "$RUNS_JSON" ""   # NEUTERED #331'))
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

    assert res.rc == 0, "rc=%s, want 0\n%s" % (res.rc, res.combined[-2000:])
    assert "built sha=%s" % lane["tip"] in res.combined, (
        "with identity dropped the recency rule should have named the peer "
        "(%s); it did not, so the positive leg above proves nothing:\n%s"
        % (lane["tip"], res.combined[-2000:]))
