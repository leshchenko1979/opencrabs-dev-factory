"""#337 — no branch may be checked out by two worktrees at once.

THE HAZARD. Two worktrees on one branch means a commit in either moves that
branch while the other tree's index is stale, and a ``checkout``/``reset`` in
one silently clobbers work in the other. Neither tree can see the other's
index, so nothing warns. Measured 2026-12-07: ``refs/heads/main`` was checked
out twice — the LIVE tree and ``/root/oc-wt/ship-discover``, the latter
carrying 84 dirty entries including a staged rename absent from the canonical
tree.

WHY A LEG AND NOT A CONVENTION. The three lanes had already agreed the
convention (live tree read-only, edits in ``/root/oc-wt/<lane>-<topic>`` on a
NEW branch, land by ff-merge). The hazard was created by following that
convention's letter — ``git worktree add ... main`` — while breaking its
intent. A rule with no instrument is what produced the duplicate.

THE SHAPE. ``_duplicate_branches`` is pure over ``git worktree list
--porcelain`` TEXT, so every leg drives it with synthetic input and no leg
needs a second real checkout to exist. One live leg reads this repo's own list
and must be green.

HOW THE COLLISION IS CREATED (measured 2026-12-07, so the remedy can be
written down): plain ``git worktree add <path> main`` is REFUSED when ``main``
is already checked out, and ``git switch main`` from a second tree is refused
too — with and without ``--force``. The one path that succeeds is
``git worktree add --force <path> main``, which produced a real second
``main`` checkout on this box and was then caught by the live leg below,
naming both paths. So the convention's missing word is not "use a worktree",
it is "use ``-b``": ``git worktree add <path> -b fix/<topic> main``.
"""

import json
import subprocess
from pathlib import Path

import conftest as cf

EXEMPTIONS = cf.PYTEST_DIR / "worktree-branch-exemptions.json"
REPO_ROOT = cf.PYTEST_DIR.parents[2]


def _parse_worktrees(porcelain: str) -> list[tuple[str, str | None]]:
    """``[(path, branch_ref_or_None)]`` from ``git worktree list --porcelain``.

    A detached worktree has no ``branch`` line; it is returned with ``None``
    because a detached HEAD owns no branch and can never collide.
    """
    out: list[tuple[str, str | None]] = []
    path: str | None = None
    branch: str | None = None
    for line in porcelain.splitlines():
        if line.startswith("worktree "):
            if path is not None:
                out.append((path, branch))
            path, branch = line[len("worktree "):], None
        elif line.startswith("branch ") and path is not None:
            branch = line[len("branch "):]
        elif line == "" and path is not None:
            out.append((path, branch))
            path, branch = None, None
    if path is not None:
        out.append((path, branch))
    return out


def _duplicate_branches(porcelain: str) -> dict[str, list[str]]:
    """``{branch: [paths]}`` for every branch claimed by more than one worktree.

    Exemptions are subtracted AFTER detection, so the leg can still PRINT what
    was exempted — a silent subtraction would make a real duplicate
    indistinguishable from an absent one.
    """
    claims: dict[str, list[str]] = {}
    for path, branch in _parse_worktrees(porcelain):
        if branch is None:
            continue                       # detached: owns no branch
        claims.setdefault(branch, []).append(path)
    dups = {b: ps for b, ps in claims.items() if len(ps) > 1}
    if not dups:
        return {}
    exempt = _declared_exemptions()
    return {b: ps for b, ps in dups.items() if b not in exempt}


def _declared_exemptions() -> set[str]:
    """Branches this repo DECLARES may be double-checked-out. Absent = none."""
    try:
        raw = json.loads(EXEMPTIONS.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return set()
    return set(raw.get("branches") or ())


def _live_porcelain() -> str:
    res = subprocess.run(["git", "-C", str(REPO_ROOT), "worktree", "list",
                          "--porcelain"],
                         capture_output=True, text=True, timeout=60)
    assert res.returncode == 0, \
        "git worktree list failed: %s" % res.stderr[-400:]
    return res.stdout


# --------------------------------------------------------------------------
# The positive control: the detector must SEE a duplicate.
# --------------------------------------------------------------------------
def test_two_worktrees_on_one_branch_are_reported():
    """The leg that would have caught ship-discover the day it was created."""
    porcelain = (
        "worktree /live/tree\nHEAD aaaa\nbranch refs/heads/main\n\n"
        "worktree /root/oc-wt/ship-discover\nHEAD aaaa\nbranch refs/heads/main\n\n"
    )
    dups = _duplicate_branches(porcelain)
    assert "refs/heads/main" in dups, (
        "two worktrees on refs/heads/main were NOT reported — the guard cannot "
        "see the exact configuration it exists to catch (#337)")
    assert sorted(dups["refs/heads/main"]) == ["/live/tree", "/root/oc-wt/ship-discover"], (
        "the report must NAME both paths, else the reader cannot tell which "
        "checkout to rebranch: %r" % (dups,))


def test_distinct_branches_are_clean():
    """The negative control: a normal multi-worktree tree must stay green.

    Without this, a detector that reported every branch would pass the leg
    above while reddening every correct tree.
    """
    porcelain = (
        "worktree /live/tree\nHEAD aaaa\nbranch refs/heads/main\n\n"
        "worktree /root/oc-wt/337-wt-branch\nHEAD bbbb\n"
        "branch refs/heads/fix/337-worktree-branch-guard\n\n"
    )
    assert _duplicate_branches(porcelain) == {}, \
        "distinct branches were reported as a duplicate — the guard reds on a correct tree"


def test_detached_worktrees_never_collide():
    """Two detached HEADs are legal; they own no branch.

    ``oc-wt/205-baseline``-style checkouts are detached by design, and a
    detector that counted them would red a correct tree.
    """
    porcelain = (
        "worktree /live/tree\nHEAD aaaa\nbranch refs/heads/main\n\n"
        "worktree /root/oc-wt/detached-a\nHEAD bbbb\ndetached\n\n"
        "worktree /root/oc-wt/detached-b\nHEAD cccc\ndetached\n\n"
    )
    assert _duplicate_branches(porcelain) == {}, \
        "detached worktrees were counted as branch claims"


def test_a_declared_exemption_is_honoured():
    """An exemption must actually silence, or the leg is unusable on a real tree."""
    porcelain = (
        "worktree /live/tree\nHEAD aaaa\nbranch refs/heads/main\n\n"
        "worktree /root/oc-wt/audit\nHEAD aaaa\nbranch refs/heads/main\n\n"
    )
    exempt = {"branches": ["refs/heads/main"]}
    EXEMPTIONS.write_text(json.dumps(exempt), encoding="utf-8")
    try:
        assert _duplicate_branches(porcelain) == {}, \
            "a branch declared exempt was still reported"
    finally:
        EXEMPTIONS.unlink()


# --------------------------------------------------------------------------
# The live leg: this repo, right now.
# --------------------------------------------------------------------------
def test_no_branch_is_checked_out_twice_in_this_repo():
    """The gate itself. Names every offender, so the fix is one rebranch away."""
    porcelain = _live_porcelain()
    parsed = _parse_worktrees(porcelain)
    assert parsed, "git worktree list returned no worktrees — the reader is broken"

    exempt = _declared_exemptions()
    dups = _duplicate_branches(porcelain)
    assert not dups, (
        "branch(es) checked out by more than one worktree — a commit in either "
        "moves the branch under the other's stale index (#337):\n"
        + "\n".join("  %s: %s" % (b, ", ".join(ps)) for b, ps in sorted(dups.items()))
        + "\nFix: `git -C <second-path> switch -c fix/<topic>` (rebranch), or "
          "`git worktree remove <second-path>`. Declare a deliberate duplicate "
          "in %s." % EXEMPTIONS.name)

    # PRINTED, never silently subtracted: a reader must be able to tell an
    # exempted duplicate from one that never existed.
    if exempt:
        print("declared worktree-branch exemptions: %s" % ", ".join(sorted(exempt)))
