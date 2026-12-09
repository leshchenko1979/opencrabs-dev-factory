"""The deploy stage tools — oc-build / oc-status, FAST legs.

Each leg here is a REAL process that dies on its own argument validation in a
couple of seconds — no carrier read, no fanout sweep, no network:

(#291) THAT LAST CLAUSE WAS FALSE. ``oc-status`` calls ``oc_features_resolve``
at top level, BEFORE the ``poll`` arm validates ``--wait``, and the resolver's
defaults are ``OC_CARRIER_REPO`` / ``OC_CARRIER_GH`` (tools/ship/oc-features:68,
:131). Unpinned, the ``--wait abc`` leg read the live carrier over the network
first: with networking cut it took 54.8 s and answered rc 2 (carrier read
failed) instead of rc 1 (bad ``--wait``), and it passed on a box with working
network — i.e. green by luck, and 54.8 s of live API in the battery. The
``carrier`` fixture below pins both seams in the shape ``oc-features``' own
selftest uses. Verified failing on origin/main (83fadbdb7) with networking cut.

* usage rc 1 (no args)
* unknown arg rc 1
* the kill-file brake at 9 (it sits at the TOP of every real-mode arm, and must
  precede carrier resolution — a brake that needs the network is not a brake)
* ``--wait`` validated BEFORE any RED-scan side effect — a bad ``--wait`` must
  die rc 1 having written nothing but the shadow log

The legs that carry real weight are in ``test_e2e_deploy_stage.py``: the
log-hermetic ``oc-build --selftest`` (561 assertions, 0 fail, ~7m45s wall under
load on 4 cores), the dispatched-sha SWAP-PENDING probe (~2.3 s) and the
stale-pinned-ref round-trip (~4.9 s). Only the selftest is genuinely slow; all
three are excluded together because they drive REAL subprocesses and build real
git repos, so their cost tracks machine load rather than the code under test —
the two cheap legs alone blew past 200 s on a loaded box. Same reason
``test_e2e_cache.py`` is excluded: a gate that waits 15 minutes for one
assertion is a gate nobody runs.
"""

from __future__ import annotations

import os

import pytest

import conftest as cf

STATUS = cf.tool_path("oc-status")

# The carrier yml the fixture repo serves: a `features:` input with a
# `default:`, which is all `oc-features` extracts.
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

# The carrier `gh` stub: answers the ONE read `oc-features` makes and fails
# LOUDLY on anything else, so a seam that regresses to the live `gh` cannot
# pass quietly.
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
def carrier(git_repo, scratch):
    """#291: the two env seams ``oc-features`` actually reads, pinned offline.

    The origin is a GITHUB-SHAPED slug because the read is remote by
    construction — a local bare remote cannot serve it.
    """
    repo = git_repo(name="stage-carrier")
    repo.git("remote", "add", "origin", "git@github.com:fixture/carrier.git")
    yml = scratch.path / "stage-carrier.yml"
    yml.write_text(CARRIER_YML)
    gh = scratch.path / "stage-carrier-gh"
    gh.write_text(CARRIER_GH_STUB)
    os.chmod(gh, 0o755)
    return {"OC_CARRIER_REPO": str(repo.path),
            "OC_CARRIER_GH": str(gh),
            "OC_CARRIER_FX": str(yml)}

# --- oc-status boundary ------------------------------------------------------

def test_status_no_args_is_usage_rc1(run_tool, state_dir):
    res = run_tool([str(STATUS)], timeout=120)
    assert res.rc == 1, "no args: rc=%s, want 1 (usage)" % res.rc

def test_status_unknown_arg_is_rc1(run_tool, state_dir):
    res = run_tool([str(STATUS), "--bogus"], timeout=120)
    assert res.rc == 1, "unknown arg: rc=%s, want 1" % res.rc

def test_watch_with_delta_is_refused_rc2(run_tool, state_dir):
    """#353: `--with-delta` is RETIRED and REFUSED, not silently ignored.

    The flag selected `tools/harvest/oc-upstream-delta`, which did
    fork-vs-upstream set arithmetic against remote `adolfousier` — removed from
    `/root/opencrabs/.git/config`, so every production invocation exited rc 3
    with a WARN while the selftest stayed green (its fixture `git init`ed a bare
    repo literally named after the missing remote). The tool is archived.

    The refusal must be LOUD and NAME the issue: accepting the flag and running
    a bare tripwire would report "no delta" for a delta nobody measured. This
    leg sits before the kill-file brake, so it costs no network read — the
    refusal comes out of `oc_deploy_parse_args`.
    """
    res = run_tool([str(STATUS), "watch", "--with-delta"], timeout=120)
    assert res.rc == 2, "watch --with-delta: rc=%s, want 2 (refused)\n%s" % (
        res.rc, res.combined[-600:])
    assert "--with-delta is RETIRED (#353)" in res.combined, (
        "the refusal does not name #353, so a stale caller cannot tell a "
        "deliberate retirement from a typo:\n%s" % res.combined[-600:])
    assert "WATCH-" not in res.combined, (
        "the retired flag still ran the tripwire (it was silently accepted):\n%s"
        % res.combined[-600:])

def test_status_kill_file_brake_is_rc9(run_tool, state_dir):
    """The brake sits at the top of every real-mode arm.

    It must precede carrier resolution: a brake that needs the network to
    engage is not a brake (see oc-status's own note, #143-bis)."""
    (state_dir / "oc-deploy.kill").write_text("x")
    res = run_tool([str(STATUS), "poll"], timeout=180)
    assert res.rc == 9, "kill file: rc=%s, want 9 (real-mode brake)" % res.rc

def test_status_bad_wait_dies_before_side_effects(run_tool, scratch, carrier):
    """Duty-6 lens F task 5: ``--wait`` is validated FIRST, so a bad value must
    not burn a fanout sweep or write state."""
    sd = scratch.path / "wait-state"
    sd.mkdir()
    res = run_tool([str(STATUS), "poll", "--wait", "abc"], timeout=180,
                   env={"OC_DEPLOY_STATE_DIR": str(sd),
                        "OC_DEPLOY_GH": "/bin/false",
                        **carrier})          # #291: no live carrier read
    assert res.rc == 1, "bad --wait: rc=%s, want 1" % res.rc
    left = sorted(p.name for p in sd.iterdir())
    assert left in ([], ["oc-deploy-shadow.log"]), (
        "bad --wait wrote state before validating: %s" % left)

# --- #167: the SOURCED-ONLY body refuses standalone execution ----------------
#
# ``tools/tests/deploy-selftest.sh`` is the BODY of the deploy suite and its
# only supported entry is ``selftest()`` (tools/lib/oc-deploy-lib.sh), which
# loads the four stage tools' functions FIRST and only then sources this file.
# Executed directly, no function is defined: the first ``post_verify`` call dies
# "command not found" (rc 127, non-fatal), and the next read of ``$PV_MATCH``
# dies under ``set -u`` with ``PV_MATCH: unbound variable`` — a red that
# describes the INVOCATION, not the code. This leg pins the guard that turns
# that ghost into a named refusal, and it REDDENS the moment the guard is
# removed (rc goes back to 1 with the unbound-variable message).
SELFTEST_BODY = cf.PYTEST_DIR.parents[0] / "deploy-selftest.sh"

def test_deploy_selftest_body_refuses_standalone_execution(scratch):
    """``bash tools/tests/deploy-selftest.sh`` must die rc 3 and NAME the entry.

    rc 3, not rc 1: a refused invocation is not a test verdict, so it must not
    be readable as "the deploy suite failed". The message must name the real
    entry — a bare "sourced only" leaves the reader where they started.
    """
    assert SELFTEST_BODY.is_file(), "missing suite body: %s" % SELFTEST_BODY
    import subprocess
    r = subprocess.run(["bash", str(SELFTEST_BODY)],
                       capture_output=True, text=True, timeout=120,
                       cwd=str(scratch.path))
    assert r.returncode == 3, (
        "standalone execution exited rc=%s (want 3 — a REFUSED invocation, not a "
        "verdict); stderr tail:\n%s" % (r.returncode, r.stderr[-600:]))
    assert "SOURCED-ONLY" in r.stderr, (
        "the refusal does not say SOURCED-ONLY:\n%s" % r.stderr[-600:])
    assert "--selftest" in r.stderr, (
        "the refusal does not name the supported entry (--selftest):\n%s"
        % r.stderr[-600:])
    assert "PV_MATCH" not in r.stderr, (
        "the standalone run still reached the body (PV_MATCH: unbound variable) "
        "— the guard is not at the top:\n%s" % r.stderr[-600:])

def test_the_guard_does_not_fire_when_the_body_is_sourced(scratch):
    """POSITIVE CONTROL: a sourced body must not see the refusal at all.

    Without this, a guard that refused EVERY invocation would satisfy the leg
    above and break the only supported entry.

    The bound here TRUNCATES, it does not fail. This file is a script BODY, so
    `.`-sourcing it does not merely reach the guard — it runs the entire
    2,500-line suite, fixtures and all. A plain ``timeout=`` therefore made this
    leg a load-dependent flake: under the battery's xdist workers the suite took
    longer than the bound and ``TimeoutExpired`` reddened the leg, while the same
    leg passed in isolation in ~1s (measured on the merged tree: 1 failed / 558
    passed, and the failure's captured stderr carried no SOURCED-ONLY marker at
    all — the guard had not fired). A positive control that goes red when the
    machine is busy is not a control, it is a load sensor.

    So the assertion is on the marker in whatever output was produced BEFORE the
    bound, which is exactly what the control is about: a false positive would
    print immediately, long before any timeout.
    """
    import subprocess
    try:
        r = subprocess.run(
            ["bash", "-c", '. "$1"', "_", str(SELFTEST_BODY)],
            capture_output=True, text=True, timeout=5, cwd=str(scratch.path))
        err = r.stderr
    except subprocess.TimeoutExpired as e:
        # Expected on a loaded box: the body keeps running. Take what it said.
        err = (e.stderr or b"").decode("utf-8", "replace") if isinstance(e.stderr, bytes) else (e.stderr or "")
    assert "SOURCED-ONLY" not in err, (
        "the guard fired on a SOURCED body — the supported entry is broken:\n%s"
        % err[-600:])
