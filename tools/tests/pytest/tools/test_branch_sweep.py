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

import itertools
import json
import pathlib
import shutil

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
    """A repo with `n` merged branches — enough that a calibrated SIGTERM lands
    mid-loop rather than before the first delete or after the last.

    The count matters only for the OTHER end of the contract: it must be far
    more than the interrupt can get through, so "branches remain" is a real
    observation rather than a coincidence of timing.

    BUILT WITH PLUMBING, NOT A CHECKOUT/COMMIT/MERGE LOOP. What the legs need is
    a BRANCH TOPOLOGY -- `n` branch tips, each an ancestor of the base -- and
    nothing about the working tree or the branch CONTENT is under test: the tool
    reads refs and their merged-ness, never a file. A checkout/merge loop
    produces exactly that topology, but pays ~6 process launches plus an index
    and worktree refresh per branch; at n=120 that is ~25s of fixture build in
    the two SIGTERM legs, against a sweep the tool finishes in about a second.
    ``commit-tree`` + ``update-ref`` write the same commits and refs straight
    into the object database, so the tool is handed an identical ref graph and
    an identical ``--merged`` result for a quarter of the time.

    The equivalence is MEASURED, not assumed: both builders were run against
    ``oc-branch-sweep`` and gave the same merged count (121 = 120 tips + the
    base), the same ``rc=1``, the same ``deleted=120`` and ``remaining=0``.

    Each branch tip is a DISTINCT commit -- a distinct ``commit-tree``, hence a
    distinct oid -- parented on the running base; only the TREE is shared. The
    distinct tip matters because the tool journals ``deleted(tip=<oid>)`` and
    the #257/#525 legs count and compare those tips. Sharing the tree is safe
    precisely because content is not what is being deleted. The worktree stays
    clean (index == HEAD tree == base.txt) because every tree is the base tree,
    so no ``reset`` is owed.
    """
    repo = git_repo()
    g = repo.git
    name = g("rev-parse", "--abbrev-ref", "HEAD").stdout.strip()
    base = g("rev-parse", "HEAD").stdout.strip()
    tree = g("rev-parse", base + "^{tree}").stdout.strip()
    for i in range(n):
        branch = "sweep-%d" % i
        tip = g("commit-tree", tree, "-p", base, "-m", branch).stdout.strip()
        g("update-ref", "refs/heads/" + branch, tip)
        merged = g("commit-tree", tree, "-p", base, "-p", tip,
                   "-m", "merge %d" % i).stdout.strip()
        g("update-ref", "refs/heads/main", merged)
        base = merged
    return repo, name


def _journal_entries(log):
    if not log.exists():
        return []
    rows = [json.loads(x) for x in log.read_text().splitlines() if x.strip()]
    return [r["extra"]["branch-delete"] for r in rows
            if r.get("tool") == "oc-branch-sweep"
            and "branch-delete" in (r.get("extra") or {})]


# --- #267: the SIGTERM bound is MEASURED, never hard-coded -------------------
#
# This leg was a WALL-CLOCK RACE by construction. It ran the sweep under
# `timeout -s TERM 2` over 120 branches and required the interrupt to land after
# at least one deletion and before the last one. Quiet, the sweep deletes its
# first branch ~0.25 s in and finishes ~4.5 s in, so 2 s sat comfortably inside
# the window. Under box load -- four sibling lanes share this box's process
# budget -- the SAME sweep had not reached its first deletion at 2 s, the bound
# fired early, and the leg reported a #257 journaling regression for what was
# really a busy box. Measured in #267: three batteries at one clean tree gave
# 670/0, 669/1 (oc-attrib), 669/1 (THIS leg) -- two runs, two different
# failures, each passing standalone 3/3.
#
# A hard-coded second is a claim about the box, and this box's speed is not a
# constant. So the window is now SIZED from a measurement of the same tool on
# the same fixture (#267 option 1), and the leg keeps its contract EXACTLY:
#
#   (i)   the signal lands MID-LOOP -- the bound is a quarter of the measured
#         full sweep, and the "branches remain" control still proves it did not
#         complete;
#   (ii)  at least one deletion happened before the signal -- the bound is at
#         least 2x the measured time-to-first-deletion, so a load spike that
#         slows startup cannot make the bound fire before the first delete;
#   (iii) branches remain afterwards -- unchanged control;
#   (iv)  the journaled tips equal the deleted count -- unchanged assertion,
#         the one that actually catches the #257 regression.
#
# Both measurements come from ONE uninterrupted run of the SAME command on a
# byte copy of the SAME fixture, so they describe this box at this moment. The
# copy is what makes that possible: the calibration deletes every branch it
# sees, and the timed run needs all 120 of them.

# Where in the sweep the interrupt is aimed, as a fraction of the progress the
# calibration measured. A quarter keeps BOTH ends of the contract structural
# rather than lucky: the bound is at least 2x the measured time-to-first-
# deletion (so "a deletion happened first" survives a load spike) and a quarter
# of the measured full sweep (so "the sweep did not complete" survives the box
# getting up to ~3x faster between the two runs).
TARGET_PROGRESS = 0.25

# The leg's OWN bound, so a wedged sweep cannot hang the suite. The calibrated
# window bounds the tool; this bounds the test.
LEG_TIMEOUT_S = 180

# The sweep's progress is only visible in its STDOUT, and `run_tool` hands back
# the streams at exit -- so the calibration reads the stream as it arrives and
# stamps the first deletion. `$1` is the tool, `$2` the repo, `$0` carries the
# marker name. The stamp goes to STDERR so the tool's own rows stay byte-for-byte
# as they were: the leg counts `deleted(tip=` in stdout to check the journal
# against what the tool really deleted.
_CALIBRATION_SCRIPT = """\
start=$(date +%s%N)
"$1" --repo "$2" | while IFS= read -r line; do
  case "$line" in
    *"deleted(tip="*)
      if [ -z "${first:-}" ]; then
        first=$(( ($(date +%s%N) - start) / 1000000 ))
        printf '%s %s\n' "$0" "$first" >&2
      fi
      ;;
  esac
  printf '%s\n' "$line"
done
"""
FIRST_DELETION_MARKER = "oc-first-deletion-ms"

# Calibration scratch names are UNIQUE per call: two legs in one session share
# the worker's `scratch` root, and a fixed name would make the second
# `copytree` fail on the first one's leftover.
_CAL_SEQ = itertools.count()

def _sweep(run_tool, repo, log, timeout=300, bound_s=None):
    """Run the sweep, optionally under ``timeout -s TERM <bound_s>``."""
    cmd = (["timeout", "-s", "TERM", "%.2f" % bound_s] if bound_s else []) + \
          [str(TOOL), "--repo", str(repo)]
    return run_tool(cmd, timeout=timeout,
                    env={"OC_TOOLS_NOLOG": "0", "OC_TOOLS_LOG": str(log),
                         "OC_ACTOR": "test-runner"})

def _measure_sweep(run_tool, repo, log, timeout=300):
    """One UNINTERRUPTED sweep of ``repo``: ``(first_deletion_s, full_sweep_s)``.

    Both ends of the window come out of ONE run of the same command, so they
    describe the same box at the same moment -- which is the whole point. A
    number remembered from a quiet afternoon is what #267 is about.
    """
    res = run_tool(["bash", "-c", _CALIBRATION_SCRIPT, FIRST_DELETION_MARKER,
                    str(TOOL), str(repo)], timeout=timeout,
                   env={"OC_TOOLS_NOLOG": "0", "OC_TOOLS_LOG": str(log),
                        "OC_ACTOR": "test-runner"})
    stamps = [ln for ln in res.err.splitlines()
              if ln.startswith(FIRST_DELETION_MARKER + " ")]
    assert stamps, (
        "the calibration sweep deleted NOTHING, so it measured no progress and "
        "no honest bound can be derived from it: rc=%s %r"
        % (res.rc, res.combined[-600:]))
    return int(stamps[0].split()[1]) / 1000.0, res.duration_ms / 1000.0

def _calibrated_bound(first_s, full_s):
    """The SIGTERM bound for the timed run, from the calibration's numbers.

    ``max(2 x time-to-first-deletion, first deletion + 25% of the rest)``. Each
    term answers one of the leg's controls:

    * ``2 x t_first`` -- "the signal landed after a deletion". The timed run
      must be more than twice as slow to its first delete as the calibration
      was before this fires early, and both run on this box moments apart, so
      only a load SPIKE can move that ratio.
    * ``t_first + 25%`` -- "the sweep did not complete". The timed run must be
      several times faster than the calibration to finish inside the bound.

    The guards are the important half: an absurd calibration (a zero, a full
    sweep that did not outlast its own first deletion, a fixture too small to
    hold both ends of the window) FAILS LOUDLY here instead of silently
    producing a bound that can never fire. A bound that never fires makes this
    leg vacuous, and vacuous is worse than red.
    """
    assert first_s > 0, (
        "calibration measured a non-positive time-to-first-deletion (%r s): a "
        "bound derived from it would never fire" % (first_s,))
    assert full_s > first_s, (
        "calibration's full sweep (%.3fs) did not outlast its first deletion "
        "(%.3fs) -- the measurement is unusable" % (full_s, first_s))
    assert 2 * first_s < full_s, (
        "the fixture gives the sweep too little room: the first deletion at "
        "%.3fs is more than half of a %.3fs sweep, so no bound can both follow "
        "a deletion and precede the end. Refusing to size the window rather "
        "than run a leg that proves nothing." % (first_s, full_s))
    return max(2 * first_s, first_s + TARGET_PROGRESS * (full_s - first_s))

def _calibrated_window(run_tool, scratch, repo):
    """The SIGTERM window for ``repo``, measured on this box, moments from now.

    Both wall-clock legs below go through here: they are load-sensitive for the
    same reason, and how long the sweep takes to reach its first deletion is a
    property of the BOX, not of the tool (#267).
    """
    tag = "bs257-cal-%d" % next(_CAL_SEQ)
    copy = scratch.path / tag
    shutil.copytree(str(repo), str(copy))
    first_s, full_s = _measure_sweep(run_tool, copy,
                                     scratch.path / (tag + ".log"))
    bound_s = _calibrated_bound(first_s, full_s)
    print("\n#257 window: first deletion %.3fs, full sweep %.3fs -> SIGTERM at "
          "%.2fs (%.1fx the first deletion, %.0f%% of the sweep)"
          % (first_s, full_s, bound_s, bound_s / first_s,
             100.0 * bound_s / full_s))
    return bound_s

# --- #300: a COMPLETED sweep is a STALE BOUND, not a verdict -----------------
#
# The bound above is derived from ONE calibration sweep (#267), so it describes
# the box at ONE instant. Under xdist the real sweep can run on a box that has
# since gone quiet: measured on #300, the calibration budgeted a 43.881s full
# sweep and set the bound at 11.22s while the real sweep finished in 5.882s --
# a 7.5x divergence, 5.3s before the signal. The leg then reddened on `rc=1`,
# which is the tool's CONTRACT-NORMAL "deletions happened" (0 nothing-deleted /
# 1 deletions / 2 usage / 3 git-fail). The tool was correct; the measurement
# was old.
#
# A single sample cannot be made safe by WIDENING it. A bound wide enough to
# survive a 7.5x divergence is wide enough to let a quiet sweep run to the end,
# which makes the leg vacuous -- and vacuous is worse than red (the same reason
# `_calibrated_bound` refuses an incoherent measurement rather than averaging
# it away). So the leg RE-MEASURES instead: a run that COMPLETED is not a
# verdict, it is a stale bound, and the leg takes ONE more measurement on a
# FRESH fixture and retries. Only a retry that ALSO completes is a failure --
# at that point the box has been measured twice, moments apart, and the sweep
# beat both bounds.
#
# The fixture must be fresh on the retry, not reused: the completed sweep
# deleted every branch the first one held, and a second sweep over an empty
# repo has nothing to interrupt.
INTERRUPTED_RC = (124, 143)

# One re-measure. Not a loop: a second completed sweep means the derivation is
# not tracking this box at all, and a third sample would only delay the verdict.
MAX_SWEEP_ATTEMPTS = 2

def _sweep_until_interrupted(run_tool, scratch, git_repo, log_name):
    """Run the #257 sweep until it is INTERRUPTED, re-measuring at most once.

    Returns ``(repo, res, log, attempts)``. Each attempt gets a FRESH fixture
    and a FRESH calibration -- the calibration is what went stale (#300), so
    reusing either would re-apply the number that just failed. The retry is
    recorded in the captured output so a run that needed it is visible rather
    than silent.
    """
    for attempt in range(1, MAX_SWEEP_ATTEMPTS + 1):
        repo, _base = _big_merged_repo(git_repo)
        log = scratch.path / ("%s-%d.log" % (log_name, attempt))
        bound_s = _calibrated_window(run_tool, scratch, repo)
        res = _sweep(run_tool, repo, log, timeout=LEG_TIMEOUT_S, bound_s=bound_s)
        if res.rc in INTERRUPTED_RC:
            return repo, res, log, attempt
        # rc 0/1 = the sweep COMPLETED. The bound outlived the sweep, so it was
        # measured on a slower box than the one the sweep just ran on (#300).
        print("\n#257 retry: attempt %d/%d COMPLETED inside a %.2fs bound "
              "(rc=%s, sweep ran %.2fs) -- re-measuring on a fresh fixture "
              "and retrying once (#300)"
              % (attempt, MAX_SWEEP_ATTEMPTS, bound_s, res.rc,
                 res.duration_ms / 1000.0))
    return repo, res, log, MAX_SWEEP_ATTEMPTS

def test_sigterm_mid_loop_keeps_the_deletions_already_made(run_tool, scratch,
                                                           git_repo):
    """#257 THE LEG: SIGTERM mid-sweep must not lose the journal.

    The signal is delivered by a bound, not by a race -- and since #267 the bound
    is DERIVED from a measured sweep of this same tool on this same fixture
    rather than hard-coded to 2 s (see the block above for why, and for how each
    of the leg's four controls is preserved). The leg then requires that the
    number of journaled tips equals the number of branches the tool actually
    deleted (read from its own stdout), so it cannot pass on a sweep that had
    not started, nor on one that had already finished.

    Since #300 the leg re-measures ONCE if its first run completes instead of
    being interrupted: one calibration sample can go stale between the two runs
    under xdist, and the four controls below are unchanged by that retry.
    """
    repo, res, log, attempts = _sweep_until_interrupted(
        run_tool, scratch, git_repo, "bs257-tools")
    # 124 is `timeout`'s "the bound fired"; the sweep's own row then carries
    # exit 143 (SIGTERM) from the trap chain. A run that COMPLETED (rc 0/1) has
    # already been re-measured once inside the helper, so one reaching this
    # assertion is a sweep that beat two independently derived bounds.
    assert res.rc in INTERRUPTED_RC, (
        "rc=%s, want 124/143 (SIGTERM) after %d calibrated attempt(s): the "
        "sweep COMPLETED inside every bound this box produced, so no interrupt "
        "was ever tested (#300); %s" % (res.rc, attempts, res.combined[-400:]))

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
    # Same measured window as the leg above, for the same reason: a hard-coded
    # second is a claim about the box's speed, and this leg needs the interrupt
    # to arrive while the sweep is mid-loop just as much (#267). It carries the
    # SAME #300 retry: this leg reads `signal: TERM` off the last row, so a run
    # that completed inside a stale bound would journal `signal` absent and red
    # for a reason that has nothing to do with #74's trap.
    _repo, res, log, attempts = _sweep_until_interrupted(
        run_tool, scratch, git_repo, "bs257-signal")
    # Say WHY there is no signal row rather than letting the assert below read
    # as a #74 trap regression when the real cause is a completed sweep (#300).
    assert res.rc in INTERRUPTED_RC, (
        "rc=%s after %d calibrated attempt(s): no interrupt happened, so no "
        "signal could be recorded (#300); %s"
        % (res.rc, attempts, res.combined[-400:]))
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

# --- #267: the CALIBRATION's arithmetic and its guards -----------------------
#
# The bound is only as honest as the numbers fed to it, and the dangerous failure
# is SILENT: a zero calibration, or a "first deletion" later than the whole
# sweep, yields a window that can never fire -- and a bound that never fires makes
# the leg above VACUOUS, which is worse than red. So the arithmetic and every
# guard are pinned here rather than left to the reader of a passing run.

def test_the_bound_is_at_least_twice_the_measured_first_deletion():
    """The "a deletion happened before the signal" end of the window.

    Under load the whole prologue slows, and the timed run starts moments after
    the calibration. A factor of two is the margin that absorbs a load spike
    between the two without turning the bound into "so late it never fires".
    """
    assert _calibrated_bound(first_s=0.25, full_s=5.0) >= 0.5, (
        "a 0.25 s time-to-first-deletion produced a bound under 0.5 s, so a 2x "
        "load spike would fire the signal before any deletion (#267)")

def test_the_bound_stays_well_inside_the_measured_sweep():
    """The "the sweep did not complete" end of the window.

    A bound at or above the measured full sweep tests no interrupt at all: the
    sweep finishes first, "branches remain" goes false, and the leg reddens for
    a reason that has nothing to do with #257.
    """
    full = 5.0
    bound = _calibrated_bound(first_s=0.25, full_s=full)
    assert bound < full / 2, (
        "the bound (%.3f s) is not comfortably inside a %.3f s sweep, so a box "
        "that got faster between the calibration and the timed run would let the "
        "sweep COMPLETE (#267)" % (bound, full))

def test_a_LOADED_calibration_moves_the_bound_past_the_old_constant():
    """THE #267 SHAPE, in one assertion.

    The old code ran `timeout -s TERM 2` regardless of the box. Measured on this
    host with 40 concurrent sibling sweeps (the four-lane regime #267 was filed
    in), the sweep's FIRST deletion took 2.39 s -- so the 2 s bound fired before
    any deletion and the leg reported a #257 journaling regression for a busy
    box. A calibration that measures 2.4 s must therefore produce a bound that
    is comfortably PAST 2 s, and one that tracks the box rather than a constant.
    """
    quiet = _calibrated_bound(first_s=0.25, full_s=5.0)
    loaded = _calibrated_bound(first_s=2.39, full_s=36.5)
    assert loaded > 2.0, (
        "a calibration that measured a 2.39 s first deletion produced a %.2f s "
        "bound -- the hard-coded 2 s bound #267 replaced would fire BEFORE the "
        "first deletion on this box" % loaded)
    assert loaded > quiet * 5, (
        "the loaded window (%.2f s) barely differs from the quiet one (%.2f s): "
        "the bound is not tracking the box (#267)" % (loaded, quiet))

def test_a_zero_calibration_fails_loudly_instead_of_sizing_a_dead_bound():
    """A calibration of zero must FAIL, never become a bound that cannot fire.

    Dividing by it is only one way this goes wrong; the worse one is multiplying
    it into a window of 0 s, which makes the leg above pass vacuously.
    """
    with pytest.raises(AssertionError, match="never fire"):
        _calibrated_bound(first_s=0.0, full_s=5.0)

def test_a_calibration_that_did_not_outlast_its_first_deletion_is_refused():
    """The measurement is incoherent -- refuse it rather than average it away."""
    with pytest.raises(AssertionError, match="did not outlast"):
        _calibrated_bound(first_s=5.0, full_s=5.0)

def test_a_fixture_with_no_room_for_both_ends_is_refused():
    """No window can both follow a deletion and precede the end: say so."""
    with pytest.raises(AssertionError, match="too little room"):
        _calibrated_bound(first_s=3.0, full_s=5.0)

def test_a_calibration_that_deletes_nothing_is_a_LOUD_failure(run_tool, scratch,
                                                             git_repo):
    """The other zero: a sweep that deletes nothing measured no progress at all.

    This is the shape a fixture regression takes (every branch suddenly reads
    UNSTARTED or held-by-worktree), and it must red the leg with the reason --
    not hand ``_calibrated_bound`` a meaningless number to size a window from.
    A repo with a base commit and no merged branch is exactly that fixture.
    """
    empty = git_repo("bs267-empty")
    with pytest.raises(AssertionError, match="deleted NOTHING"):
        _measure_sweep(run_tool, empty.path, scratch.path / "bs267-empty.log")

def test_the_sigterm_leg_has_no_hard_coded_second():
    """STATIC: the leg must not go back to a remembered number.

    A bound typed at the call site is the defect #267 filed, and it is invisible
    in a passing run -- so it is asserted against the source, the same way
    ``test_receipt_is_controller_only`` pins its guard.
    """
    import re
    src = pathlib.Path(__file__).read_text(encoding="utf-8")
    # TWO shapes are the defect, and both are checked because either alone
    # restores the wall-clock race:
    #   * a numeric literal in the `timeout -s TERM <n>` argument list, and
    #   * a numeric literal handed to `bound_s=`.
    # Each needle is assembled from pieces so an assertion cannot match its own
    # source line.
    signal = '"%s",' % "TERM"
    needles = {
        "a `timeout -s TERM <n>` literal": re.compile(signal + r"\s*\"?\\d"),
        "a literal `bound_s=`": re.compile(r"bound_s\s*=\s*\d"),
    }
    hits = {why: rx.findall(src) for why, rx in needles.items()}
    hits = {why: got for why, got in hits.items() if got}
    assert not hits, (
        "a hard-coded SIGTERM bound is back in this module (%s) -- that is the "
        "wall-clock race #267 filed" % (hits,))
    assert "_calibrated_window(" in src, (
        "the calibrated window is gone: the SIGTERM legs must size their bound "
        "from a measurement, not from a constant (#267)")
