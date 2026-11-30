"""`oc-ledger` refuses to read or write a ledger FORKED by `git worktree add`
(factory #213).

THE DEFECT
    The record is TRACKED (``events.jsonl`` + ``workers.json``). A tracked file is
    checked out per worktree, so ``git worktree add`` hands the new worktree its
    own copy frozen at the branch point. Nothing marks it as a snapshot: a reader
    inside the worktree gets a valid-looking ledger from the past, and a writer
    appends to a fork that never reaches the shared record.

    Measured in a throwaway repo (this file's ``fork`` fixture, same three
    commands): main 2 rows, worktree 1 row, and no signal anywhere that the
    second is stale. The live incident the issue cites is that shape twelve days
    deep — a merged lane's leftover worktree held 437 rows against main's 584.

THE GUARD
    ``worktree_ledger_refusal`` refuses the writing verbs and the ``tail``/
    ``events`` read when the ledger's state dir is a LINKED WORKTREE OF THE LIVE
    STATE REPO. It recognises one by ``.git`` being a FILE rather than a
    directory, parses the main repo out of the ``gitdir:`` line, and compares
    that to ``$HOME/.opencrabs/profiles/ops/opencrabs-dev``.

    The predicate is deliberately "whose worktree", not "is this the live path":
    the defect lives at a DIFFERENT path than the live dir, so a path comparison
    would answer "not live" on exactly the case that matters.

WHAT THESE LEGS PIN
    * the fixture really builds a linked worktree — ``.git`` a FILE in the
      worktree, a DIRECTORY in main. Without that control every refusal below
      could pass for the wrong reason;
    * the four refusal arms (stamp / tail / commit-pending / sync) return rc 7
      and NAME the fork, so a guard wired to the wrong verb set reddens the arm
      that verb owns;
    * a worktree of a SCRATCH repo is still lawful — a guard that refused in
      every worktree would break the ``git70`` state-commit guarantee, which
      exists to prove the state tail WORKS in a worktree;
    * the main checkout still writes;
    * read-only projections (``roster``) are NOT guarded;
    * both opt-outs (``OC_LEDGER_ALLOW_WORKTREE=1``, ``--allow-worktree-ledger``)
      work, because the refusal names both and a remedy that does not work is
      worse than none.

FIXTURE
    ``$HOME`` is redirected into ``scratch`` so ``LIVE_STATE_DIR`` (spelled from
    ``$HOME`` at tool load) resolves to a throwaway root. The tool has no
    test-only seam for this: the guard is exercised end-to-end exactly as a lane
    would hit it.
"""

from __future__ import annotations

import itertools
import json
import os
import subprocess

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ledger")
ACTOR = cf.LEDGER_ACTOR
_SEQ = itertools.count()

LIVE_REL = ".opencrabs/profiles/ops/opencrabs-dev"


def _git(repo, *args):
    # Bounded at the HELPER, so all six call sites inherit it: cheap local git
    # (init/config/add/commit/worktree add) with no network arm.
    subprocess.run(
        ["git", "-C", str(repo), *args],
        check=True, capture_output=True, text=True, timeout=60,
        env={**os.environ,
             "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t",
             "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t"},
    )


def _init_repo(repo, rows):
    """A one-commit repo whose ``events.jsonl`` carries ``rows`` notes."""
    repo.mkdir(parents=True, exist_ok=True)
    body = "".join(json.dumps(r) + "\n" for r in rows)
    (repo / "events.jsonl").write_text(body, encoding="utf-8")
    (repo / "workers.json").write_text(json.dumps({"workers": []}) + "\n",
                                       encoding="utf-8")
    _git(repo, "init", "-q")
    _git(repo, "config", "commit.gpgsign", "false")
    _git(repo, "add", "-A")
    _git(repo, "commit", "-q", "-m", "base")


def _row(n, what):
    return {"n": n, "t": "2026-01-01T00:00:00Z", "by": "t",
            "kind": "note", "what": what}


@pytest.fixture
def fork(scratch, env_guard, monkeypatch):
    """Factory: ``fork()`` -> Node(home=, live=, wt=) with a real linked worktree.

    ``live`` is the main checkout at ``$HOME/<live profile>``; ``wt`` is a
    worktree of it. Both are real git checkouts, because the guard's whole
    predicate is a filesystem fact about ``.git`` — a mocked fixture would test
    nothing.
    """
    def _make():
        root = scratch.path / "wt213" / ("w%d" % next(_SEQ))
        home = root / "home"
        live = home / LIVE_REL
        _init_repo(live, [_row(1, "main row")])
        wt = root / "wt"
        _git(live, "worktree", "add", "-q", str(wt), "-b", "wt213lane%d" % next(_SEQ))

        monkeypatch.setenv("HOME", str(home))
        monkeypatch.setenv("OC_LEDGER", str(wt / "events.jsonl"))
        monkeypatch.setenv("OC_DEV_STATE", str(wt))
        monkeypatch.setenv("OC_ACTOR", ACTOR)
        monkeypatch.setenv("OC_SHIP_AUDIT_CHAIN", "0")
        monkeypatch.setenv("OC_LEDGER_LOCK_WAIT", "1")
        monkeypatch.setenv("OC_LEDGER_PUSH_TIMEOUT", "1")
        monkeypatch.setenv("OC_LEDGER_PUSH_MIN", "1")
        monkeypatch.setenv("OC_LEDGER_GIT_TAIL_WAIT", "5")
        return cf.Node(root, home=home, live=live, wt=wt)

    return _make


# =============================================================================
# (a) CONTROL — the fixture really is a linked worktree
# =============================================================================
def test_the_fixture_builds_a_real_linked_worktree(fork):
    """The predicate IS "``.git`` is a file". Without this control every refusal
    leg below could pass on a fixture that never made a worktree at all.
    """
    n = fork()

    assert (n.live / ".git").is_dir(), (
        "the main checkout's .git is not a DIRECTORY — the fixture is not a "
        "checkout, so 'main works' would prove nothing")
    assert (n.wt / ".git").is_file(), (
        "the worktree's .git is not a FILE — `git worktree add` did not produce "
        "a linked worktree, so every refusal arm below would pass for the "
        "wrong reason")
    assert "worktrees" in (n.wt / ".git").read_text(encoding="utf-8"), (
        "the worktree's gitdir line does not name a /worktrees/ path, which is "
        "the substring the guard keys on")


# =============================================================================
# (b) REFUSALS — rc 7, naming the fork
# =============================================================================
@pytest.mark.parametrize("argv,label", [
    (["stamp", "note", "forked write"], "stamp"),
    (["tail", "--n", "3"], "tail"),
    (["commit-pending"], "commit-pending"),
    (["sync", "--version", "0.4.9", "--why", "wt213 probe phrase"], "sync"),
],
                         ids=["stamp", "tail", "commit-pending", "sync"])
def test_a_forked_ledger_is_refused(fork, run_tool, argv, label):
    """Each verb owns its own arm, so a guard wired to the wrong verb set reddens
    the arm that verb owns rather than one generic leg.
    """
    n = fork()

    res = run_tool([str(TOOL), *argv], timeout=120)

    assert res.rc == 7, (
        "%s from a forked ledger: rc=%s, want 7 (the stray-guard's refusal "
        "class)\n%s" % (label, res.rc, res.combined[-900:]))
    assert str(n.wt) in res.err, (
        "%s refused but did not NAME the forked directory (%s): %r"
        % (label, n.wt, res.err[-900:]))
    assert "worktree" in res.err.lower(), (
        "%s refused without saying WHY (no mention of the worktree): %r"
        % (label, res.err[-900:]))


def test_a_refused_stamp_writes_nothing(fork, run_tool):
    """A refusal that still appended would be the defect wearing a guard."""
    n = fork()
    before = (n.wt / "events.jsonl").read_text(encoding="utf-8")

    run_tool([str(TOOL), "stamp", "note", "must not land"], timeout=120)

    after = (n.wt / "events.jsonl").read_text(encoding="utf-8")
    assert after == before, (
        "the refused stamp MODIFIED the forked record:\nbefore=%r\nafter=%r"
        % (before, after))


# =============================================================================
# (c) POSITIVE CONTROLS — a guard that refused everywhere would pass (b)
# =============================================================================
def test_the_main_checkout_still_writes(fork, run_tool, monkeypatch):
    n = fork()
    monkeypatch.setenv("OC_LEDGER", str(n.live / "events.jsonl"))
    monkeypatch.setenv("OC_DEV_STATE", str(n.live))

    res = run_tool([str(TOOL), "stamp", "note", "main checkout write"],
                   timeout=120)

    assert res.rc == 0, (
        "the MAIN checkout was refused: rc=%s — the guard has widened into "
        "'refuse everywhere'\n%s" % (res.rc, res.combined[-900:]))


def test_a_scratch_worktree_is_still_lawful(fork, run_tool, scratch, monkeypatch):
    """The ``git70`` shape: a worktree of a THROWAWAY repo, which exists to prove
    the state commit tail WORKS in a worktree. Refusing here would trade one
    defect for another — so the guard is scoped to worktrees OF THE LIVE REPO.
    """
    fork()
    other = scratch.path / "wt213" / ("scratch%d" % next(_SEQ))
    _init_repo(other, [_row(1, "scratch row")])
    other_wt = other.parent / (other.name + "-wt")
    _git(other, "worktree", "add", "-q", str(other_wt), "-b", "s%d" % next(_SEQ))
    monkeypatch.setenv("OC_LEDGER", str(other_wt / "events.jsonl"))
    monkeypatch.setenv("OC_DEV_STATE", str(other_wt))

    res = run_tool([str(TOOL), "stamp", "note", "scratch worktree write"],
                   timeout=120)

    assert res.rc == 0, (
        "a worktree of a SCRATCH repo was refused: rc=%s — the guard is not "
        "scoped to the live repo, so it breaks the git70 state-commit "
        "guarantee\n%s" % (res.rc, res.combined[-900:]))


# =============================================================================
# (d) THE BOUNDARY — read-only projections are NOT guarded
# =============================================================================
def test_read_only_projections_are_not_guarded(fork, run_tool):
    """A lane resolving a role from a worktree is lawful. Refusing it would cost
    more than the defect — and a future widening reddens here.
    """
    fork()

    res = run_tool([str(TOOL), "roster"], timeout=120)

    assert res.rc != 7, (
        "`roster` (read-only) was refused with rc 7 — the guard has spread past "
        "the verbs that can fork the record\n%s" % (res.combined[-900:],))


# =============================================================================
# (e) THE OPT-OUTS — the refusal names both, so both must work
# =============================================================================
def test_the_env_override_permits_a_deliberate_fork(fork, run_tool, monkeypatch):
    fork()
    monkeypatch.setenv("OC_LEDGER_ALLOW_WORKTREE", "1")

    res = run_tool([str(TOOL), "stamp", "note", "deliberate fork"], timeout=120)

    assert res.rc == 0, (
        "OC_LEDGER_ALLOW_WORKTREE=1 did not lift the guard: rc=%s — the "
        "refusal names this remedy, so it must work\n%s"
        % (res.rc, res.combined[-900:]))


def test_the_flag_override_permits_a_deliberate_fork(fork, run_tool):
    fork()

    res = run_tool([str(TOOL), "--allow-worktree-ledger",
                    "stamp", "note", "deliberate fork"], timeout=120)

    assert res.rc == 0, (
        "--allow-worktree-ledger did not lift the guard: rc=%s\n%s"
        % (res.rc, res.combined[-900:]))


def test_help_is_exempt_so_the_remedy_is_readable(fork, run_tool):
    """A lane refused by the tool must still be able to ask it what to do."""
    fork()

    res = run_tool([str(TOOL), "stamp", "--help"], timeout=120)

    assert res.rc == 0, (
        "`stamp --help` was refused from a worktree (rc=%s) — the remedy is "
        "unreadable from the tool that refused\n%s"
        % (res.rc, res.combined[-900:]))
