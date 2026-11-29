"""oc-branch-sweep, including the #525 journal leg.

#525 is a SILENT LOSS bug: ``oc_log_extra`` writes a FIXED key, so the
per-branch call that used to sit inside the delete loop overwrote the previous
entry — a two-branch sweep journaled ONE tip and read as complete. The leg
therefore reads the journal back and requires BOTH tips.

Two controls keep it honest:

* the tool is invoked with ``OC_TOOLS_NOLOG`` UNSET (the battery exports it as
  ``1`` globally, which would suppress the journal and let the assertion pass on
  an empty string);
* a control asserts both branches are really GONE, so the two legs above test
  the journal rather than a sweep that deleted nothing.
"""

from __future__ import annotations

import json

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-branch-sweep")


def test_no_repo_is_usage_rc2(run_tool, state_dir):
    res = run_tool([str(TOOL)], timeout=120)
    assert res.rc == 2, "no --repo: rc=%s, want 2 (usage)" % res.rc


@pytest.fixture
def merged_repo(git_repo):
    """A repo with TWO merged, deletable branches whose full heads we capture
    BEFORE the sweep removes them."""
    repo = git_repo()
    g = repo.git
    base = g("rev-parse", "--abbrev-ref", "HEAD").stdout.strip()
    heads = {}
    for name in ("bs-one", "bs-two"):
        g("checkout", "-qb", name)
        (repo / name).write_text(name + "\n")
        g("add", name)
        g("commit", "-q", "-m", name)
        heads[name] = g("rev-parse", name).stdout.strip()
        g("checkout", "-q", base)
        g("merge", "-q", "--no-ff", "-m", "merge " + name, name)
    return repo, heads


def test_journal_names_every_deleted_tip(run_tool, scratch, merged_repo):
    """#525: both tips present, in order, as PREFIXES of the real heads."""
    repo, heads = merged_repo
    log = scratch.path / "bs-tools.log"

    # OC_TOOLS_NOLOG must be UNSET: the shell harness exported it as 1
    # globally, and with it set the journal is empty and this leg passes
    # vacuously.
    res = run_tool([str(TOOL), "--repo", str(repo)], timeout=180,
                   env={"OC_TOOLS_NOLOG": "", "OC_TOOLS_LOG": str(log),
                        "OC_ACTOR": "test-runner"})
    # rc 1 = "deletions happened" (0 nothing-deleted / 1 deletions / 2 usage /
    # 3 git-fail). The shell harness asserted nothing here; pinning 1 also
    # proves the sweep actually took the delete path.
    assert res.rc == 1, "sweep: rc=%s, want 1 (deletions)\n%s" % (
        res.rc, res.combined[-600:])

    assert log.exists(), "no tools log written — the journal is EMPTY (#525)"
    rows = [json.loads(x) for x in log.read_text().splitlines() if x.strip()]
    entries = [r["extra"]["branch-delete"] for r in rows
               if r.get("tool") == "oc-branch-sweep"
               and "branch-delete" in (r.get("extra") or {})]
    assert entries, "no branch-delete extra journaled (#525)"

    # A single overwritten entry is the regression: the tool used to write ONE
    # key, so a two-branch sweep left one tip and read as complete.
    extra = entries[-1]
    parts = extra.split(",")
    assert len(parts) == 2, \
        "journaled ONE tip for a two-branch sweep (#525): %r" % extra

    first, last = parts[0], parts[1]
    assert first.split("@")[0] == "bs-one", "first journal entry: %r" % first
    assert last.split("@")[0] == "bs-two", "last journal entry: %r" % last
    # The journal records %(objectname:short), so assert a PREFIX rather than
    # pinning an abbreviation length that git may change.
    assert heads["bs-one"].startswith(first.split("@")[1]), \
        "first tip %r is not bs-one's head %s" % (first, heads["bs-one"])
    assert heads["bs-two"].startswith(last.split("@")[1]), \
        "last tip %r is not bs-two's head %s" % (last, heads["bs-two"])

    # CONTROL: the branches are really gone, so the legs above test the journal
    # and not a sweep that deleted nothing.
    still = repo.git("branch", "--list", "bs-one", "bs-two").stdout.strip()
    assert not still, "CONTROL DEAD (#525): sweep deleted nothing (%r)" % still


# --- #257: the journal must survive SIGTERM ----------------------------------
#
# The #525 accumulate shape is correct and stays. What was wrong is WHEN it
# reached the journal: the only flush sat after the loop, so an interrupt lost
# the whole set. Worse than filed — with no SIGTERM trap, bash never runs the
# EXIT trap either, so not even the sweep's OWN tools.log row survived.
#
# Measured on the pre-fix tool over a 234-branch repo, SIGTERM 2 s in: 51
# branches deleted, journal row `{'signal': 'TERM'}`, zero branch-delete
# entries. Post-fix, the same run journals all 51.

def _big_merged_repo(git_repo, n=120):
    """A repo with `n` merged branches — enough that a 2 s SIGTERM lands
    mid-loop rather than before the first delete or after the last."""
    repo = git_repo()
    g = repo.git
    base = g("rev-parse", "--abbrev-ref", "HEAD").stdout.strip()
    for i in range(n):
        g("checkout", "-qb", "sweep-%d" % i)
        (repo / ("f%d" % i)).write_text("%d\n" % i)
        g("add", "f%d" % i)
        g("commit", "-q", "-m", "sweep-%d" % i)
        g("checkout", "-q", base)
        g("merge", "-q", "--no-ff", "-m", "merge %d" % i, "sweep-%d" % i)
    return repo, base


def _journal_entries(log):
    if not log.exists():
        return []
    rows = [json.loads(x) for x in log.read_text().splitlines() if x.strip()]
    return [r["extra"]["branch-delete"] for r in rows
            if r.get("tool") == "oc-branch-sweep"
            and "branch-delete" in (r.get("extra") or {})]


def test_sigterm_mid_loop_keeps_the_deletions_already_made(run_tool, scratch,
                                                           git_repo):
    """#257 THE LEG: SIGTERM mid-sweep must not lose the journal.

    The signal is delivered by a bound, not by a race: the sweep is given a 2 s
    wall-clock window over 120 branches, which reliably lands mid-loop. The leg
    then requires that the number of journaled tips equals the number of
    branches the tool actually deleted (read from its own stdout), so it cannot
    pass on a sweep that had not started, nor on one that had already finished.
    """
    repo, base = _big_merged_repo(git_repo)
    log = scratch.path / "bs257-tools.log"

    res = run_tool(["timeout", "-s", "TERM", "2", str(TOOL),
                    "--repo", str(repo)], timeout=180,
                   env={"OC_TOOLS_NOLOG": "0", "OC_TOOLS_LOG": str(log),
                        "OC_ACTOR": "test-runner"})
    # 124 is `timeout`'s "the bound fired"; the sweep's own row then carries
    # exit 143 (SIGTERM) from the trap chain.
    assert res.rc in (124, 143), "rc=%s, want 124/143 (SIGTERM); %s" % (
        res.rc, res.combined[-400:])

    deleted_in_stdout = res.out.count("deleted(tip=")
    assert deleted_in_stdout > 0, (
        "the bound fired BEFORE any deletion, so this leg proves nothing: %r"
        % res.combined[-600:])
    # A CONTROL on the other end: if the sweep finished, the leg is not testing
    # an interrupt.
    remaining = repo.git("branch", "--list", "sweep-*").stdout.strip()
    assert remaining, (
        "the sweep COMPLETED inside the bound — no interrupt happened, so this "
        "leg proves nothing")

    entries = _journal_entries(log)
    assert entries, (
        "SIGTERM lost the ENTIRE journal (#257): %d branches were deleted "
        "(stdout) and no branch-delete entry was written; rows=%r"
        % (deleted_in_stdout, log.read_text()[-400:] if log.exists() else None))
    journaled = entries[-1].split(",")
    assert len(journaled) == deleted_in_stdout, (
        "journal has %d tips but the tool deleted %d branches (#257): %r"
        % (len(journaled), deleted_in_stdout, entries[-1]))

    # Every journaled name is a branch the sweep really removed.
    for ent in journaled:
        name = ent.split("@")[0]
        assert name.startswith("sweep-"), "journal entry is not a sweep branch: %r" % ent
        assert not repo.git("branch", "--list", name).stdout.strip(), (
            "journal claims %r was deleted but it still exists" % name)


def test_sigterm_still_records_the_signal(run_tool, scratch, git_repo):
    """#74's signal honesty must survive the new traps.

    A tool that flushed the journal but dropped `extra.signal` would trade one
    silent loss for another: an interrupted run reading as a clean one.
    """
    repo, base = _big_merged_repo(git_repo, n=120)
    log = scratch.path / "bs257-signal.log"
    run_tool(["timeout", "-s", "TERM", "2", str(TOOL), "--repo", str(repo)],
             timeout=180,
             env={"OC_TOOLS_NOLOG": "0", "OC_TOOLS_LOG": str(log),
                  "OC_ACTOR": "test-runner"})
    rows = [json.loads(x) for x in log.read_text().splitlines() if x.strip()]
    rows = [r for r in rows if r.get("tool") == "oc-branch-sweep"]
    assert rows, "no row journaled at all"
    assert rows[-1].get("extra", {}).get("signal") == "TERM", (
        "the interrupt was not recorded: %r" % (rows[-1].get("extra"),))


def test_uninterrupted_sweep_still_journals_every_tip(run_tool, scratch,
                                                      git_repo):
    """CONTROL: the #525 accumulate contract is unchanged.

    #257 changed WHEN the flush happens, not WHAT it writes. A run that
    completes must still put EVERY deleted tip in ONE key — the regression the
    #525 leg above pins, re-asserted here because the flush moved into a helper.
    """
    repo, base = _big_merged_repo(git_repo, n=4)
    log = scratch.path / "bs257-full.log"
    res = run_tool([str(TOOL), "--repo", str(repo)], timeout=180,
                   env={"OC_TOOLS_NOLOG": "0", "OC_TOOLS_LOG": str(log),
                        "OC_ACTOR": "test-runner"})
    assert res.rc == 1, "rc=%s, want 1 (deletions)\n%s" % (res.rc, res.combined[-400:])
    entries = _journal_entries(log)
    assert entries, "no branch-delete entry on a completed sweep"
    assert len(entries) == 1, (
        "the flush wrote %d keys; #525 requires ONE accumulated key" % len(entries))
    names = [e.split("@")[0] for e in entries[0].split(",")]
    assert sorted(names) == ["sweep-0", "sweep-1", "sweep-2", "sweep-3"], names
