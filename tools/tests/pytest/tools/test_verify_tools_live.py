"""``oc-verify-tools-live`` — the live tools/ copy against the published tree (#222).

THE GAP THIS PINS
    ``tools/**`` never enters a carrier. Its ship is an out-of-tree
    ``publish.py --apply`` whose artifact is the tree on ``origin/main``, and
    nothing compared the box's LIVE copy of ``tools/`` against that tree. The
    only ``sha256sum`` in the ship path was on the BINARY (``oc-ship:2832``),
    never the tree — so a ``tools/`` fix that reached origin but not the live
    copy read as deployed. Every lane executes ``tools/*/oc-*`` out of that live
    copy, so the fleet ran whatever bytes happened to be there while the receipt
    said "shipped".

    Measured on the live box 2026-11-29 before any code was written: **10 of 165**
    tracked ``tools/`` files differed, with the live HEAD **4 commits AHEAD of
    ``origin/main``** and 0 behind. The only check that read ``origin/main``
    (``oc-health`` CLASS 4 check 6) compares HEAD to the remote sha, and a sha
    comparison is blind to an UNCOMMITTED edit — the exact state a fleet executes
    from.

WHY THE BYTE LEG IS NOT DECORATION
    "IN_SYNC" passes trivially for a comparison that compares nothing, and so
    does a sha-only check on a tree with an uncommitted edit. Two legs carry the
    meaning:

    * ``test_one_edited_byte_is_drifted`` — one byte, same fixture, verdict flips.
    * ``test_uncommitted_edit_with_head_at_origin_is_still_drifted`` — HEAD is
      asserted EQUAL to ``origin/main`` first, then a file is edited. This is the
      state a HEAD-vs-sha check calls clean, and it is the defect.

    ``test_untracked_non_executable_is_not_flagged`` is the negative control: the
    narrowing to executable ``oc-*`` is what keeps ignored residue (``*.bak``,
    ``__pycache__``) from drowning the class, and a leg that only ever sees
    findings cannot tell a narrow check from a broken one.

WHY rc 3 IS PINNED THREE WAYS
    "could not check" and "clean" must not share a verdict (the #700 rc-3
    lesson). Absent ref, not-a-repo, and a ref carrying no ``tools/`` tree are
    three different shapes of unjudgeable, and each must be rc 3 — never 0.
"""

from __future__ import annotations

import json
import os
import subprocess

import pytest

import conftest as cf

TOOL = cf.TOOLS_DIR / "audit" / "oc-verify-tools-live"

# The pass count the tool's own selftest reports. A FLOOR, never an exact total:
# an exact number reddens on every legitimate new leg, and the tempting repair is
# to lower it — which is how a leg gets deleted (a hardcoded "8 passed" reddened
# the moment #44 took the total to 13).
SELFTEST_FLOOR = 22


def _git(repo, *args):
    # Bounded at the HELPER so all six setup call sites inherit it: cheap local
    # git (init/config/add/commit/branch/update-ref), no network arm.
    return subprocess.run(
        ["git", "-C", str(repo)] + list(args),
        capture_output=True, text=True, check=False, timeout=60,
    )


@pytest.fixture
def upstream(tmp_path):
    """A throwaway repo whose 'published' ref is a local ref — no network.

    The tool's default ref is ``origin/main``; pointing ``refs/remotes/origin/main``
    at a local commit gives it exactly that ref without a remote, so the test
    exercises the shipped default rather than a special test path.
    """
    repo = tmp_path / "r"
    (repo / "tools" / "audit").mkdir(parents=True)
    one = repo / "tools" / "audit" / "oc-one"
    one.write_text("#!/usr/bin/env bash\necho one\n")
    os.chmod(one, 0o755)
    two = repo / "tools" / "audit" / "oc-two"
    two.write_text("#!/usr/bin/env bash\necho two\n")
    _git(repo, "init", "-q")
    _git(repo, "config", "user.email", "t@t")
    _git(repo, "config", "user.name", "t")
    _git(repo, "add", "-A")
    _git(repo, "commit", "-qm", "init")
    _git(repo, "branch", "-M", "main")
    _git(repo, "update-ref", "refs/remotes/origin/main", "HEAD")
    return repo


def _run(repo, *extra):
    # Bounded at the HELPER so all eight call sites inherit it. 300 s: these are
    # tool invocations (--json, --bogus, --help), not builds or sweeps.
    return subprocess.run(
        [str(TOOL), "--repo", str(repo)] + list(extra),
        capture_output=True, text=True, check=False, timeout=300,
        env={**os.environ, "OC_TOOLS_NOLOG": "1"},
    )


def test_selftest_passes(run_selftest):
    """The tool's own legs, as a floor: a lower total means legs were removed.

    Routed through the ``run_selftest`` fixture, NOT a bare ``subprocess.run``.
    A real ``--selftest`` here spawns the tool's whole fixture apparatus, and an
    unbounded call has no process-group kill and no throwaway
    ``OC_DEPLOY_STATE_DIR`` -- it was the one call in the corpus that bypassed
    all four protections ``conftest.py:679`` exists to provide, for exactly the
    workload it was built for (pytest-canon audit, 2026-11-30).
    """
    res = run_selftest("oc-verify-tools-live", timeout=600)
    assert res.rc == 0, res.combined
    line = [l for l in res.out.splitlines() if "selftest:" in l]
    assert line, "the selftest printed no total: %r" % res.out
    # "oc-verify-tools-live selftest: 22 passed, 0 failed" — the total is the
    # token AFTER "selftest:", so index off the marker rather than a fixed
    # position (the program name is prepended).
    n = int(line[-1].split("selftest:")[1].split()[0])
    assert n >= SELFTEST_FLOOR, (
        "selftest reports %d leg(s), floor %d — legs were removed, not fixed"
        % (n, SELFTEST_FLOOR))


def test_in_sync_tree_is_rc0(upstream):
    r = _run(upstream)
    assert r.returncode == 0, r.stdout + r.stderr
    assert "IN_SYNC" in r.stdout
    # The count is the anti-vacuity assertion: a comparison that enumerated
    # nothing would also report IN_SYNC.
    assert "2 tracked tools/ file(s)" in r.stdout, r.stdout


def test_one_edited_byte_is_drifted(upstream):
    """THE LEG. Same fixture as the pass above, one byte changed, verdict flips."""
    (upstream / "tools" / "audit" / "oc-one").write_text(
        "#!/usr/bin/env bash\necho ONE\n")
    r = _run(upstream)
    assert r.returncode == 1, r.stdout + r.stderr
    assert "MISMATCH" in r.stdout
    assert "tools/audit/oc-one" in r.stdout
    # The sha256 PAIR is the evidence a reader acts on, not just a verdict.
    assert "live sha256=" in r.stdout and "ref sha256=" in r.stdout


def test_uncommitted_edit_with_head_at_origin_is_still_drifted(upstream):
    """HEAD equal to origin/main is NOT the claim; the BYTES are.

    This is the defect one surface over from a sha-only divergence check: the
    checkout looks perfectly aligned by sha while the file every lane executes
    has different bytes.
    """
    head = _git(upstream, "rev-parse", "HEAD").stdout.strip()
    origin = _git(upstream, "rev-parse", "origin/main").stdout.strip()
    assert head == origin, "fixture precondition: HEAD must equal origin/main"

    (upstream / "tools" / "audit" / "oc-two").write_text(
        "#!/usr/bin/env bash\necho three\n")
    # The sha alignment SURVIVES the edit — that is the whole point.
    assert _git(upstream, "rev-parse", "HEAD").stdout.strip() == origin

    r = _run(upstream)
    assert r.returncode == 1, r.stdout + r.stderr
    assert "tools/audit/oc-two" in r.stdout


def test_missing_file_is_named(upstream):
    (upstream / "tools" / "audit" / "oc-two").unlink()
    r = _run(upstream)
    assert r.returncode == 1, r.stdout + r.stderr
    assert "MISSING" in r.stdout
    assert "tools/audit/oc-two" in r.stdout


def test_unpublished_local_commit_is_extra(upstream):
    """The live box's measured shape: local commits ahead of origin, never published."""
    (upstream / "tools" / "audit" / "oc-three").write_text(
        "#!/usr/bin/env bash\necho three\n")
    _git(upstream, "add", "-A")
    _git(upstream, "commit", "-qm", "local only")

    r = _run(upstream)
    assert r.returncode == 1, r.stdout + r.stderr
    assert "EXTRA" in r.stdout
    assert "tools/audit/oc-three" in r.stdout
    # The PUBLISHED files are still in sync: EXTRA is not a blanket over the tree.
    assert "MISMATCH" not in r.stdout


def test_untracked_executable_is_extra(upstream):
    """A file that runs but exists in no tree — no commit can restore it."""
    ghost = upstream / "tools" / "audit" / "oc-ghost"
    ghost.write_text("#!/usr/bin/env bash\necho ghost\n")
    os.chmod(ghost, 0o755)
    r = _run(upstream)
    assert r.returncode == 1, r.stdout + r.stderr
    assert "EXTRA" in r.stdout and "oc-ghost" in r.stdout
    assert "UNTRACKED" in r.stdout


def test_untracked_non_executable_is_not_flagged(upstream):
    """NEGATIVE control: the narrowing to executable oc-* is load-bearing.

    ``tools/`` carries ignored residue by design. A check that flagged every
    untracked path would bury the class it exists for, and a suite that only
    ever sees findings cannot tell a narrow check from a broken one.
    """
    (upstream / "tools" / "audit" / "notes.txt").write_text("junk\n")
    r = _run(upstream)
    assert r.returncode == 0, r.stdout + r.stderr
    assert "notes.txt" not in r.stdout


@pytest.mark.parametrize("shape", ["absent-ref", "not-a-repo", "no-tools-tree"],
                         ids=["absent-ref", "not-a-repo", "no-tools-tree"])
def test_unjudgeable_is_rc3_never_clean(tmp_path, upstream, shape):
    """Three shapes of "could not check", each rc 3 — never 0 (#700)."""
    if shape == "absent-ref":
        args = ["--ref", "origin/does-not-exist"]
        target = upstream
    elif shape == "not-a-repo":
        target = tmp_path / "plain"
        target.mkdir()
        args = []
    else:
        target = tmp_path / "empty"
        target.mkdir()
        _git(target, "init", "-q")
        _git(target, "config", "user.email", "t@t")
        _git(target, "config", "user.name", "t")
        (target / "f").write_text("x\n")
        _git(target, "add", "-A")
        _git(target, "commit", "-qm", "i")
        _git(target, "update-ref", "refs/remotes/origin/main", "HEAD")
        args = []
    r = _run(target, *args)
    assert r.returncode == 3, (
        "%s must be rc 3 (unjudgeable), got %d: %s"
        % (shape, r.returncode, r.stdout + r.stderr))
    assert "IN_SYNC" not in r.stdout, "unjudgeable reported as IN_SYNC: %s" % r.stdout


def test_json_shape_is_the_machine_contract(upstream):
    """--json is what a caller parses; it must be one object, not a line soup."""
    (upstream / "tools" / "audit" / "oc-one").write_text(
        "#!/usr/bin/env bash\necho ONE\n")
    r = _run(upstream, "--json")
    assert r.returncode == 1, r.stdout + r.stderr
    doc = json.loads(r.stdout)
    assert doc["ref"] == "origin/main"
    assert doc["verdict"] == "DRIFTED"
    assert doc["compared"] == 2
    assert doc["counts"]["mismatch"] == 1
    assert any(d["path"] == "tools/audit/oc-one" for d in doc["diffs"])


def test_unknown_arg_is_rc2(upstream):
    r = _run(upstream, "--bogus")
    assert r.returncode == 2, r.stdout + r.stderr


def test_help_is_rc0_on_stdout():
    """rc 0 AND stdout: twelve tools once printed usage to stderr while rc stayed
    0, so ``tool --help | grep flag`` found nothing and every rc-only leg passed
    (#748a)."""
    r = subprocess.run([str(TOOL), "--help"], capture_output=True, text=True,
                       check=False, timeout=300,  # one tool invocation
                       env={**os.environ, "OC_TOOLS_NOLOG": "1"})
    assert r.returncode == 0, r.stderr
    assert "--ref" in r.stdout, "usage went to stderr, not stdout"
