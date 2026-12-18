"""factory #411 — the fork CI rename, PASS 2: the preference is INVERTED.

The fork's workflows WERE renamed (``quick-build-linux.yml`` ->
``ship-linux.yml``, ``pr-checks.yml`` -> ``gate.yml``, ``ci-lane-impl.yml`` ->
``ci-shared.yml``) and the rename is LIVE on the fork's ``main`` since
2026-12-17. Step 1 landed the compat shim BEFORE the rename; this pass inverts
the preference: callers now pass the NEW name FIRST (the preferred token) and
the PRE-RENAME name second (a historical fallback for a pinned old ref, a tree
that has not renamed, and any fixture that answers no listing at all). One home
for both questions: ``tools/lib/oc-workflow-compat.sh``.

WHAT IS PINNED HERE, and why each leg is discriminating:

1. ``oc_wf_resolve`` answers its FIRST name only when the repo's OWN listing
   names it; every other outcome — the listed file is the second name, the
   listing names neither, the gh call fails, a ``{}`` envelope, a stub that
   serves the yml BODY for any contents path, jq absent — must answer the
   SECOND name, which is the pre-rename one. A listing naming NEITHER is the
   leg that actually discriminates the argument ORDER: with the pair reversed a
   resolver would answer the new name there, and an unreadable instrument that
   guessed the new name would break every existing call site.
2. ``oc_wf_family`` / ``oc_wf_same`` collapse the two generations of ONE
   workflow onto one token, and keep an unrelated workflow distinct. Without
   the negative leg, "everything is the same family" would pass. They are NOT
   dead compat: a pre-rename run still exists in GitHub's history, and a
   literal compare would call it "a different workflow" — a silent refusal.
3. END TO END through ``oc-features`` — a real tool, real argv, real rc — the
   resolver is shown to reach the FILE READ: renamed repo reads ``ship-linux.yml``
   (rc 0 with the right feature set), un-renamed repo reads the old name, and a
   repo whose listing is unavailable (or names neither file) still reads the old
   name, which is the fallback.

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

CARRIER_YML = """name: ship-linux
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
#                 both   -> a listing naming BOTH generations (the preferred
#                           token must win; with the pair reversed the old name
#                           would win instead)
#                 bare   -> a listing naming only quick-build-linux.yml
#                 neither-> a listing naming NEITHER of the two (the leg that
#                           discriminates the argument ORDER: the answer is the
#                           SECOND name — the pre-rename fallback)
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
        names)   printf '[{"name":"ship-linux.yml","type":"file"},{"name":"other.yml","type":"file"}]\\n'; exit 0 ;;
        both)    printf '[{"name":"quick-build-linux.yml","type":"file"},{"name":"ship-linux.yml","type":"file"}]\\n'; exit 0 ;;
        bare)    printf '[{"name":"quick-build-linux.yml","type":"file"}]\\n'; exit 0 ;;
        neither) printf '[{"name":"other.yml","type":"file"},{"name":"another.yml","type":"file"}]\\n'; exit 0 ;;
        body)    printf 'name: %s\\n' quick-build-linux; exit 0 ;;
        *)       echo "gh: 404 Not Found" >&2; exit 1 ;;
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


def _resolver(stub_dir, listing, pref="ship-linux.yml", fb="quick-build-linux.yml"):
    """Drive oc_wf_resolve against a stub gh. Returns the token it printed.

    The call shape is the INVERTED one: PREFFERED name (the live name) first,
    FALLBACK name (the pre-rename name) second.
    """
    stub = stub_dir / "gh"
    stub.write_text(STUB)
    os.chmod(stub, 0o755)
    r = subprocess.run(
        ["bash", "-c",
         '. "$1" || exit 9; oc_wf_resolve "$2" acme/carrier main "$3" "$4"',
         "_", str(LIB), str(stub), pref, fb],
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
# 1. the resolver: preferred name ONLY on a positive listing
# ---------------------------------------------------------------------------
def test_listing_naming_the_preferred_file_resolves_to_it(stub_dir):
    assert _resolver(stub_dir, "names") == "ship-linux.yml"


def test_listing_naming_both_generations_picks_the_first_arg(stub_dir):
    """The ARGUMENT ORDER, pinned: with both files present the PREFERRED
    (first) token wins. If a caller passed the pair reversed, this answers the
    old name instead — which no longer reads as the same thing."""
    assert _resolver(stub_dir, "both") == "ship-linux.yml"


def test_listing_with_only_the_old_file_keeps_the_old_name(stub_dir):
    """The PRE-RENAME state — the one a historical ref still carries."""
    assert _resolver(stub_dir, "bare") == "quick-build-linux.yml"


@pytest.mark.parametrize("listing", ["neither", "unset", "error", "body"])
def test_an_unusable_or_silent_listing_answers_the_fallback(stub_dir, listing):
    """Not a positive listing => not evidence => the FALLBACK (second arg).

    ``neither`` is the ORDER discriminator: a listing that names neither file
    answers the pre-rename name, so a reverse-ordered call site would answer
    the new name here instead. ``body`` is the one that matters for the fleet:
    a fixture that answers every contents path with the yml it serves is NOT a
    listing, and reading it as "the new name is there" would flip every stub in
    the fleet at once.
    """
    assert _resolver(stub_dir, listing) == "quick-build-linux.yml"


def test_resolver_never_fails_when_gh_is_absent(scratch):
    """A missing binary is an unmeasurable instrument, not a crash."""
    r = subprocess.run(
        ["bash", "-c",
         '. "$1" || exit 9; oc_wf_resolve /nonexistent/gh acme/carrier "" '
         'ship-linux.yml quick-build-linux.yml',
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
    # `--ref main`: the one ref fork CI has had since #410 (the retired
    # `ci/quick-build-linux` branch is gone, and a leg that pinned it would be
    # testing a ref no caller can use any more).
    return subprocess.run(
        ["bash", str(FEATURES), "--repo", str(repo.path), "--ref", "main"],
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


@pytest.mark.parametrize("listing", ["error", "neither"])
def test_no_positive_listing_still_reads_the_old_file(carrier_repo, listing):
    """An unmeasured answer must not change the file read.

    ``neither`` is the ORDER leg end to end: the listing answers fine and names
    neither workflow, so the resolver's SECOND argument (the pre-rename name) is
    what the tool must read. A call site that had its pair reversed would read
    ship-linux.yml here and this leg would go red.
    """
    repo, fx, stub = carrier_repo
    r = _features(repo, fx, stub, listing, file_knob="quick-build-linux.yml")
    assert r.returncode == 0, (
        "listing=%s: oc-features rc=%s (want 0 — the old name is the fallback"
        ")\n%s" % (listing, r.returncode, r.stderr[-800:]))
    assert r.stdout.strip() == "telegram", "got %r" % r.stdout


def test_new_name_is_never_read_without_the_listing(carrier_repo):
    """MUTATION: a repo carrying ONLY the new file, with NO listing, must fail.

    This is the leg that proves the legs above are reading a MEASURED choice.
    A resolver that had been "try the new name first" would pass them all and
    then read a file that does not exist on every un-renamed carrier.
    """
    repo, fx, stub = carrier_repo
    r = _features(repo, fx, stub, "error", file_knob="ship-linux.yml")
    assert r.returncode == 3, (
        "no listing + a repo carrying only ship-linux.yml: oc-features rc=%s "
        "(want 3 — the old name is the fallback and it is not there)\n%s"
        % (r.returncode, r.stderr[-800:]))
