"""``oc-rebase-safety audit`` — the #275 both-direction proof, as a pytest leg.

WHAT #275 WAS
    The audit computed BOTH sides of its patch-id compare against
    ``$base = merge-base(old_tip, new_tip)`` — the OLD base. So when main
    advanced and interleaved an unrelated hunk into a file the branch also
    touched, ``$base..$new_tip`` necessarily contained main's hunk, ``pa != pb``
    followed arithmetically, and a rebase that lost nothing reported
    ``CHANGED`` / ``LOSSES FOUND``. The documented carry-forward ("the same
    patch-id carries the existing GREEN forward") was therefore unreachable in
    exactly the case it was written for.

WHY THREE LEGS AND NOT ONE
    A guard nobody has seen fail is a comment with a pass count. The GREEN leg
    alone is satisfied by a tool that answers ``SAME`` unconditionally, so the
    RED leg constructs a rebase that GENUINELY drops the branch's patch and
    requires ``CHANGED`` / rc 1. The third leg pins the ``-U0`` detail: after a
    rebase the commit's parent is the new main, so an ADJACENT line main
    inserted becomes diff CONTEXT — with default context the patch-id of an
    unchanged patch changes. Its first assertion proves that effect is real on
    the fixture, so the leg would go red if ``-U0`` were dropped.

FIXTURE
    Each leg builds its own throwaway repo under ``scratch`` with identity
    pinned via the shared ``_git`` helper — never the container's global config,
    and never the production checkout (``run_tool`` refuses that outright).
"""

from __future__ import annotations

import subprocess

import pytest

import conftest as cf
from conftest import _git

TOOL = cf.tool_path("oc-rebase-safety")


def _rev(path, ref="HEAD"):
    return _git(path, "rev-parse", ref).stdout.strip()


def _audit(run_tool, repo, old_tip, new_tip, base):
    return run_tool(
        [str(TOOL), "audit", "--repo", str(repo),
         "--old-tip", old_tip, "--new-tip", new_tip, "--base", base],
        timeout=120,
    )


def _rows(res):
    """FILE -> verdict from the TSV on stdout."""
    out = {}
    for line in res.out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 3 and parts[0] == "FILE":
            out[parts[1]] = parts[2]
    return out


# ---------------------------------------------------------------------------
# GREEN: main interleaves unrelated lines into a file the branch also touched
# ---------------------------------------------------------------------------
def test_interleaved_main_reports_same(run_tool, scratch):
    repo = scratch.path / "rs-interleave"
    repo.mkdir(parents=True)
    _git(repo, "init", "-q", "-b", "main")
    _git(repo, "config", "user.email", "t@t")
    _git(repo, "config", "user.name", "t")
    _git(repo, "config", "commit.gpgsign", "false")

    filler = "".join("pub mod filler_%d;\n" % i for i in range(1, 39))
    (repo / "m.rs").write_text("pub mod a;\n" + filler + "pub mod b;\n")
    _git(repo, "add", "-A")
    _git(repo, "commit", "-q", "-m", "base")
    base = _rev(repo)

    _git(repo, "checkout", "-q", "-b", "feat")
    (repo / "m.rs").write_text(
        "pub mod a;\n" + filler
        + "pub mod branch_route_test;\npub mod b;\n")
    _git(repo, "commit", "-q", "-a", "-m", "feat: add route test module")
    old_tip = _rev(repo)

    _git(repo, "checkout", "-q", "main")
    (repo / "m.rs").write_text(
        "pub mod main_fts_test;\npub mod main_vec_test;\n"
        "pub mod a;\n" + filler + "pub mod b;\n")
    _git(repo, "commit", "-q", "-a", "-m", "test: main adds two modules")
    new_main = _rev(repo)

    _git(repo, "checkout", "-q", "feat")
    _git(repo, "rebase", "-q", new_main)
    new_tip = _rev(repo)

    # CONTROL: the rebase really was lossless, else this leg proves nothing.
    assert "pub mod branch_route_test;" in (repo / "m.rs").read_text(), \
        "FIXTURE DEAD: the branch's line did not survive the rebase"

    res = _audit(run_tool, repo, old_tip, new_tip, base)
    rows = _rows(res)
    assert rows.get("m.rs") == "SAME", (
        "#275: interleaved main must read SAME, got %r\n%s\n%s"
        % (rows.get("m.rs"), res.out, res.err))
    assert res.rc == 0, (
        "#275: a lossless rebase must exit 0, got rc=%s\n%s" % (res.rc, res.err))
    assert "LOSSES FOUND" not in res.err, \
        "#275: a lossless rebase must not report LOSSES FOUND\n%s" % res.err


# ---------------------------------------------------------------------------
# RED: the rebase genuinely DROPS the branch's patch
# ---------------------------------------------------------------------------
def test_genuine_loss_still_reports_changed(run_tool, scratch):
    repo = scratch.path / "rs-loss"
    repo.mkdir(parents=True)
    _git(repo, "init", "-q", "-b", "main")
    _git(repo, "config", "user.email", "t@t")
    _git(repo, "config", "user.name", "t")
    _git(repo, "config", "commit.gpgsign", "false")

    body = "".join("line%d;\n" % i for i in range(1, 31))
    (repo / "m.rs").write_text(body)
    _git(repo, "add", "-A")
    _git(repo, "commit", "-q", "-m", "base")
    base = _rev(repo)

    _git(repo, "checkout", "-q", "-b", "feat")
    lines = body.splitlines(True)
    lines.insert(10, "BRANCH_ADD;\n")
    (repo / "m.rs").write_text("".join(lines))
    _git(repo, "commit", "-q", "-a", "-m", "feat: insert a line")
    old_tip = _rev(repo)

    _git(repo, "checkout", "-q", "main")
    (repo / "m.rs").write_text(body.replace("line10;\n", "line10_main_edited;\n"))
    _git(repo, "commit", "-q", "-a", "-m", "main: edit adjacent line")
    new_main = _rev(repo)

    _git(repo, "checkout", "-q", "feat")
    # -X ours resolves the conflict toward UPSTREAM, dropping the branch hunk.
    _git(repo, "rebase", "-q", "-X", "ours", new_main)
    new_tip = _rev(repo)

    # CONTROL: the fixture must really have lost the patch.
    assert "BRANCH_ADD" not in (repo / "m.rs").read_text(), \
        "FIXTURE DEAD: the branch's line survived — nothing was lost to detect"

    res = _audit(run_tool, repo, old_tip, new_tip, base)
    rows = _rows(res)
    assert rows.get("m.rs") == "CHANGED", (
        "#275 RED: a genuine loss must read CHANGED, got %r — the fix has made "
        "the tool blind\n%s\n%s" % (rows.get("m.rs"), res.out, res.err))
    assert res.rc == 1, \
        "#275 RED: a genuine loss must exit 1 (verdict), got rc=%s" % res.rc
    assert "LOSSES FOUND" in res.err, \
        "#275 RED: a genuine loss must report LOSSES FOUND\n%s" % res.err


# ---------------------------------------------------------------------------
# CONTEXT: -U0 is what makes an adjacent main insert invisible
# ---------------------------------------------------------------------------
def test_adjacent_main_insert_stays_same_but_default_context_ids_differ(
        run_tool, scratch):
    repo = scratch.path / "rs-adjacent"
    repo.mkdir(parents=True)
    _git(repo, "init", "-q", "-b", "main")
    _git(repo, "config", "user.email", "t@t")
    _git(repo, "config", "user.name", "t")
    _git(repo, "config", "commit.gpgsign", "false")

    body = "".join("line%d;\n" % i for i in range(1, 31))
    (repo / "m.rs").write_text(body)
    _git(repo, "add", "-A")
    _git(repo, "commit", "-q", "-m", "base")
    base = _rev(repo)

    _git(repo, "checkout", "-q", "-b", "feat")
    lines = body.splitlines(True)
    lines.insert(10, "BRANCH_ADD;\n")
    (repo / "m.rs").write_text("".join(lines))
    _git(repo, "commit", "-q", "-a", "-m", "feat: insert branch line")
    old_tip = _rev(repo)

    _git(repo, "checkout", "-q", "main")
    lines = body.splitlines(True)
    lines.insert(9, "MAIN_ADJACENT;\n")
    (repo / "m.rs").write_text("".join(lines))
    _git(repo, "commit", "-q", "-a", "-m", "main: insert adjacent line")
    new_main = _rev(repo)

    _git(repo, "checkout", "-q", "feat")
    _git(repo, "rebase", "-q", new_main)
    new_tip = _rev(repo)

    # The parent of each commit is what the diff is taken against, so with
    # DEFAULT context the ids differ. Asserting this keeps the -U0 claim honest.
    def pid(rev, ctx):
        diff = _git(repo, "diff", *ctx, rev + "^", rev, "--", "m.rs").stdout
        p = subprocess.run(
            ["git", "patch-id", "--stable"], input=diff, cwd=str(repo),
            capture_output=True, text=True, check=True)
        return p.stdout.split()[0]

    assert pid(old_tip, ()) != pid(new_tip, ()), (
        "FIXTURE DEAD: default-context ids already match, so this leg cannot "
        "show that -U0 is load-bearing")
    assert pid(old_tip, ("-U0",)) == pid(new_tip, ("-U0",)), (
        "FIXTURE DEAD: -U0 ids differ, so the branch patch really changed")

    res = _audit(run_tool, repo, old_tip, new_tip, base)
    rows = _rows(res)
    assert rows.get("m.rs") == "SAME", (
        "#275 context: an adjacent main insert must not change identity, got "
        "%r\n%s" % (rows.get("m.rs"), res.out))
    assert res.rc == 0, "#275 context: rc=%s, want 0" % res.rc
