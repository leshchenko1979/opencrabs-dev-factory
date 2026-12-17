"""factory #411 — the fork CI rename, in COMPAT mode.

The fork's workflows are being renamed (``quick-build-linux.yml`` ->
``ship-linux.yml``, ``pr-checks.yml`` -> ``gate.yml``, ``ci-lane-impl.yml`` ->
``ci-shared.yml``). The tools land BEFORE the fork changes, so every reader must
work with ONLY the old names present AND switch to the new names the moment
they appear. One home for both questions: ``tools/lib/oc-workflow-compat.sh``.

WHAT IS PINNED HERE, and why each leg is discriminating:

1. ``oc_wf_resolve`` answers the NEW file name only when the repo's OWN listing
   names it. Every non-answer — a gh that fails, a ``{}`` envelope, a stub that
   serves the yml BODY for any contents path, jq absent — must answer the OLD
   name. That is not politeness: an unreadable instrument that guessed the new
   name would break every existing call site on the day it was installed, and
   the pre-rename state IS the old name.
2. ``oc_wf_family`` / ``oc_wf_same`` collapse the two generations of ONE
   workflow onto one token, and keep an unrelated workflow distinct. Without
   the negative leg, "everything is the same family" would pass.
3. END TO END through ``oc-features`` — a real tool, real argv, real rc — the
   resolver is shown to reach the FILE READ: renamed repo reads ``ship-linux.yml``
   (rc 0 with the right feature set), un-renamed repo reads the old name, and a
   repo whose listing is unavailable still reads the old name.

The mutation leg (a repo that carries ONLY the new name and answers NO listing)
must fail rc 3. It is what proves the legs above are reading a MEASURED choice
and not "try the new name first, it usually works".
"""

from __future__ import annotations

import os
import subprocess

import pytest

import conftest as cf

LIB = cf.TOOLS_DIR / "lib" / "oc-workflow-compat.sh"
FEATURES = cf.tool_path("oc-features")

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

# The stub's TWO arms are keyed on the PATH SHAPE, not on a flag, so the leg
# cannot pass by the tool asking for the wrong thing:
#   .../contents/.github/workflows?ref=...      -> the DIRECTORY LISTING
#   .../contents/.github/workflows/<file>?ref=.. -> the FILE READ
#
# OC_WF_LISTING:  names  -> a listing naming ship-linux.yml
#                 bare   -> a listing naming only quick-build-linux.yml
#                 error  -> rc 1 (the API could not be asked)
#                 body   -> the yml BODY (a stub that answers every contents
#                           path with the file it serves — five fleet stubs do)
#                 unset  -> rc 1
# OC_WF_FILE:     which workflow FILE the read arm will serve (default: both)
STUB = """#!/usr/bin/env bash
for a in "$@"; do
  case "$a" in
    repos/*/contents/.github/workflows\\?ref=*)
      case "${OC_WF_LISTING:-unset}" in
        names) printf '[{"name":"ship-linux.yml","type":"file"},{"name":"other.yml","type":"file"}]\\n'; exit 0 ;;
        bare)  printf '[{"name":"quick-build-linux.yml","type":"file"}]\\n'; exit 0 ;;
        body)  printf 'name: %s\\n' quick-build-linux; exit 0 ;;
        *)     echo "gh: 404 Not Found" >&2; exit 1 ;;
      esac ;;
    repos/*/contents/.github/workflows/*)
      # the ref carries SLASHES (ci/quick-build-linux), so the query must be
      # stripped BEFORE the basename — a bare ${a##*/} answers the ref's tail.
      _f="${a%%\\?*}"; _f="${_f##*/}"
      case "${OC_WF_FILE:-any}" in
        any) case "$_f" in ship-linux.yml|quick-build-linux.yml) cat "$OC_WF_FX"; exit 0 ;; esac ;;
        *)   [ "$_f" = "${OC_WF_FILE}" ] && { cat "$OC_WF_FX"; exit 0; } ;;
      esac
      echo "gh: 404 Not Found" >&2; exit 1 ;;
  esac
done
echo "stub: unexpected args: $*" >&2
exit 1
"""


def _resolver(stub_dir, listing, new="ship-linux.yml", old="quick-build-linux.yml"):
    """Drive oc_wf_resolve against a stub gh. Returns the token it printed."""
    stub = stub_dir / "gh"
    stub.write_text(STUB)
    os.chmod(stub, 0o755)
    r = subprocess.run(
        ["bash", "-c",
         '. "$1" || exit 9; oc_wf_resolve "$2" acme/carrier ci/quick-build-linux "$3" "$4"',
         "_", str(LIB), str(stub), old, new],
        capture_output=True, text=True, timeout=60,
        env={**os.environ, "OC_WF_LISTING": listing})
    assert r.returncode == 0, "resolver rc=%s\n%s" % (r.returncode, r.stderr)
    return r.stdout.strip()


@pytest.fixture
def stub_dir(scratch):
    d = scratch.path / "wfc-stub"
    d.mkdir(exist_ok=True)
    return d


# ---------------------------------------------------------------------------
# 1. the resolver: new name ONLY on a positive listing
# ---------------------------------------------------------------------------
def test_listing_naming_the_new_file_resolves_to_it(stub_dir):
    assert _resolver(stub_dir, "names") == "ship-linux.yml"


def test_listing_with_only_the_old_file_keeps_the_old_name(stub_dir):
    """The PRE-RENAME state — the one every call site must keep working in."""
    assert _resolver(stub_dir, "bare") == "quick-build-linux.yml"


@pytest.mark.parametrize("listing", ["unset", "error", "body"])
def test_an_unusable_listing_answers_the_old_name(stub_dir, listing):
    """Not a listing => not evidence.

    ``body`` is the one that matters: a fixture that answers every contents
    path with the yml it serves is NOT a listing, and reading it as "the new
    name is there" would flip every stub in the fleet at once.
    """
    assert _resolver(stub_dir, listing) == "quick-build-linux.yml"


def test_resolver_never_fails_when_gh_is_absent(scratch):
    """A missing binary is an unmeasurable instrument, not a crash."""
    r = subprocess.run(
        ["bash", "-c",
         '. "$1" || exit 9; oc_wf_resolve /nonexistent/gh acme/carrier "" '
         'quick-build-linux.yml ship-linux.yml',
         "_", str(LIB)],
        capture_output=True, text=True, timeout=60)
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == "quick-build-linux.yml"


# ---------------------------------------------------------------------------
# 2. the family compare: both generations equal, anything else distinct
# ---------------------------------------------------------------------------
@pytest.mark.parametrize("a,b", [
    (".github/workflows/quick-build-linux.yml", ".github/workflows/ship-linux.yml"),
    ("ship-linux.yml", "quick-build-linux.yml"),
    ("pr-checks.yml", "gate.yml"),
    ("ci-lane-impl.yml", "ci-shared.yml"),
])
def test_both_generations_of_one_workflow_are_the_same_family(a, b):
    r = subprocess.run(
        ["bash", "-c",
         '. "$1" || exit 9; oc_wf_same "$2" "$3" && printf same || printf diff',
         "_", str(LIB), a, b], capture_output=True, text=True, timeout=60)
    assert r.returncode == 0, r.stderr
    assert r.stdout == "same", "%s and %s must be one workflow family" % (a, b)


def test_a_different_workflow_is_not_the_same_family():
    """NEGATIVE leg: without it, "everything is a carrier run" would pass."""
    for a, b in [(".github/workflows/ship-linux.yml", ".github/workflows/gate.yml"),
                 ("ship-linux.yml", ".github/workflows/pr-checks.yml"),
                 ("foreign.yml", "quick-build-linux.yml")]:
        r = subprocess.run(
            ["bash", "-c",
             '. "$1" || exit 9; oc_wf_same "$2" "$3" && printf same || printf diff',
             "_", str(LIB), a, b], capture_output=True, text=True, timeout=60)
        assert r.returncode == 0, r.stderr
        assert r.stdout == "diff", "%s and %s are DIFFERENT workflows" % (a, b)


# ---------------------------------------------------------------------------
# 3. end to end through oc-features (a real tool, real rc)
# ---------------------------------------------------------------------------
@pytest.fixture
def carrier_repo(git_repo, scratch):
    """A repo whose origin is a github slug, so the carrier read MUST be remote."""
    repo = git_repo(name="wfc-carrier")
    repo.git("remote", "add", "origin", "git@github.com:acme/carrier.git")
    fx = scratch.path / "wfc-carrier.yml"
    fx.write_text(CARRIER_YML)
    stub = scratch.path / "wfc-gh"
    stub.write_text(STUB)
    os.chmod(stub, 0o755)
    return repo, fx, stub


def _features(repo, fx, stub, listing, file_knob="any"):
    return subprocess.run(
        ["bash", str(FEATURES), "--repo", str(repo.path),
         "--ref", "ci/quick-build-linux"],
        capture_output=True, text=True, timeout=120,
        env={**os.environ,
             "OC_CARRIER_GH": str(stub), "OC_WF_FX": str(fx),
             "OC_WF_LISTING": listing, "OC_WF_FILE": file_knob,
             "OC_TOOLS_NOLOG": "1", "OC_ACTOR": "battery-wfc",
             "OPENCRABS_SESSION_ID": ""})


def test_renamed_repo_reads_the_new_file(carrier_repo):
    """A repo whose listing names ship-linux.yml: the yml read must be THAT file."""
    repo, fx, stub = carrier_repo
    r = _features(repo, fx, stub, "names", file_knob="ship-linux.yml")
    assert r.returncode == 0, (
        "renamed carrier: oc-features rc=%s (want 0, features read through "
        "ship-linux.yml)\n%s" % (r.returncode, r.stderr[-800:]))
    assert r.stdout.strip() == "telegram", "got %r" % r.stdout


def test_unrenamed_repo_still_reads_the_old_file(carrier_repo):
    """CONTROL: the pre-rename repo must behave exactly as it does today."""
    repo, fx, stub = carrier_repo
    r = _features(repo, fx, stub, "bare", file_knob="quick-build-linux.yml")
    assert r.returncode == 0, (
        "un-renamed carrier: oc-features rc=%s (want 0, features read through "
        "quick-build-linux.yml)\n%s" % (r.returncode, r.stderr[-800:]))
    assert r.stdout.strip() == "telegram", "got %r" % r.stdout


def test_no_listing_still_reads_the_old_file(carrier_repo):
    """The listing being unavailable must not change the answer."""
    repo, fx, stub = carrier_repo
    r = _features(repo, fx, stub, "error", file_knob="quick-build-linux.yml")
    assert r.returncode == 0, (
        "no listing: oc-features rc=%s (want 0 — the old name is the fallback"
        ")\n%s" % (r.returncode, r.stderr[-800:]))
    assert r.stdout.strip() == "telegram", "got %r" % r.stdout


def test_new_name_is_never_read_without_the_listing(carrier_repo):
    """MUTATION: a repo carrying ONLY the new file, with NO listing, must fail.

    This is the leg that proves the three above are reading a MEASURED choice.
    A resolver that had been "try the new name first" would pass them all and
    then read a file that does not exist on every un-renamed carrier.
    """
    repo, fx, stub = carrier_repo
    r = _features(repo, fx, stub, "error", file_knob="ship-linux.yml")
    assert r.returncode == 3, (
        "no listing + a repo carrying only ship-linux.yml: oc-features rc=%s "
        "(want 3 — the old name is the fallback and it is not there)\n%s"
        % (r.returncode, r.stderr[-800:]))
