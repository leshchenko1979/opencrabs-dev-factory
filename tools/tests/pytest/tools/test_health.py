"""oc-health — hourly health / cleanliness sweep.

TWO defects live in this file's history and they are the SAME defect: a leg that
could not go red.

1. The WATCHER-WINDOW leg (kept below) replaced a shell leg that ran against the
   LIVE detached corpus (~19,651 files, 76 s wall, growing ~2,800 files/day with
   nothing reaping it) and asserted only ``rc in (0,1)`` plus "the JSON parses" —
   both of which pass whether or not the override does anything at all. The
   replacement runs on a two-task fixture and DISCRIMINATES: one nohup violation
   is inside the window, one is three days old, so 24 h must report exactly ONE
   and all-history exactly TWO.

2. The FULL-SWEEP leg (#288) had the same shape and a worse cause: ``oc-health``
   resolves SIX of its own inputs to live state, none of which was in
   ``live_state_redirects``, so the leg measured the BOX. Measured 2026-12-01,
   one binary, rotation pinned to each class in turn: filesystem 25.3 s,
   runtime_procs **183.3 s**, persistence 31.7 s, git_vcs 13.2 s, logs 12.0 s,
   issue_portfolio 3.3 s, fleet_lanes 0.8 s, schedulers 0.5 s. The spread IS the
   defect — check 18 runs one ``git status --porcelain`` per REGISTERED worktree
   (95 in the fork + 45 in the skill checkout that day), so the leg's runtime was
   a function of what happened to be on disk, and a busier box reddened the 600 s
   bound with no defect present. The bare ``--json`` it drove also selected ONE
   class by ROTATION, so its coverage varied per run as well.

   It now runs ``--all`` — all eight classes, deterministically — against the
   materialised corpus from ``conftest.health_corpus``, and it is paired with a
   DIRTY corpus that must report ``worktree-tracked-deleted``. The pair is the
   point: the clean arm proves the corpus measures nothing from the box, and the
   red arm proves the corpus still has something to measure. A fast leg that can
   no longer fail is a regression, not a speed-up.

   ONE live-box leg is kept, marked ``slow``, because a corpus can drift from the
   real shape of the fleet and nothing else in the suite would notice. It is
   deselected by the gate (``-m "not slow"``) and run on request.

The assertion count for ``--selftest`` is read from the tool's own ``PASS=``
line, never hardcoded — a hardcoded count goes stale every time a case is added.
"""

from __future__ import annotations

import json
import re
from datetime import datetime, timedelta, timezone

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-health")

_NOHUP_TASK = "nohup /tmp/x.sh >/tmp/o.log 2>&1 &"

def _iso(dt):
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")

def _nohup_count(result):
    """The NOHUP_SPAWN violation count out of an ``oc-health --json`` run."""
    try:
        doc = json.loads(result.out)
    except ValueError:
        pytest.fail("oc-health --json is not parseable:\n%s" % result.combined[-600:])
    joined = " ".join(f.get("message", "") for f in doc.get("findings", []))
    m = re.search(r"NOHUP_SPAWNx(\d+)", joined)
    return int(m.group(1)) if m else 0

@pytest.fixture
def detached_dir(scratch):
    """Two nohup-violating detached tasks: one inside the 24 h window, one three
    days old. The AGE difference is the whole discriminator."""
    d = scratch.path / "detached"
    d.mkdir()
    now = datetime.now(timezone.utc)
    for name, when in (("wh-old", now - timedelta(days=3)), ("wh-new", now)):
        (d / (name + ".json")).write_text(json.dumps({
            "id": name, "session_id": "s", "task": _NOHUP_TASK,
            "spawned_at": _iso(when)}) + "\n")
    return d

def test_selftest_passes(run_selftest):
    """Hermetic: the tool builds its own fixture state dir, tmp glob, sqlite DB
    and git repos for the reaping cases."""
    res = run_selftest("oc-health", timeout=900)
    assert res.rc == 0, "oc-health --selftest rc=%s\n%s" % (res.rc, res.combined[-1200:])
    m = re.search(r"PASS=(\d+)", res.combined)
    assert m, "selftest printed no PASS= line:\n%s" % res.combined[-400:]
    # The count is READ, never hardcoded: a pinned number goes stale the moment a
    # case is added, and a stale number reads as a regression.
    assert int(m.group(1)) > 0, "selftest reported PASS=0 assertions"

# ---------------------------------------------------------------------------
# the full sweep, against a MATERIALISED corpus (#288)
# ---------------------------------------------------------------------------
def test_full_sweep_on_fixture_corpus(run_tool, scratch):
    """All eight classes on the corpus: rc 0, zero findings, zero failures.

    ``--all`` and not a bare ``--json``: the bare form audits ONE class chosen by
    the rotation pointer, so the old leg covered a different seventh of the tool
    on every run. ``--all`` is the only spelling whose coverage is a constant.

    The assertions are four different claims, and rc alone would hide three:

    * ``rc == 0`` — nothing to report. rc 3 (measurement failure) also fails
      here, which is what catches a corpus that stopped being materialised.
    * ``findings == []`` — a clean run that still emitted a finding would pass an
      rc-only check on a tool whose rc mapping is the thing under test.
    * ``measure_failures == 0`` — the tool counts an UNMEASURABLE path as a
      failure rather than a finding (oc-health:1739), so this is the assertion
      that fails when the corpus loses a directory, not when the box is dirty.
    * ``state_dir`` is the corpus — the redirect TOOK. Without it the leg passes
      on a box that happens to be clean while measuring the live profile, which
      is the exact defect #288 is about.
    """
    env = cf.health_env(scratch.path)
    res = run_tool([str(TOOL), "--all", "--json"], timeout=600, env=env)
    assert res.rc == 0, "corpus sweep: rc=%s (want 0)\n%s" % (
        res.rc, res.combined[-1200:])
    doc = json.loads(res.out)
    assert doc["findings"] == [], (
        "the corpus is supposed to be CLEAN and reported %d finding(s): %s"
        % (len(doc["findings"]), [f.get("slug") for f in doc["findings"]]))
    assert doc["measure_failures"] == 0, (
        "%d path(s) were unmeasurable — the corpus is missing something, which "
        "reads as rc 3 in the gate and as a broken tool to whoever reads it "
        "next" % doc["measure_failures"])
    assert doc["state_dir"] == env["OC_HEALTH_STATE"], (
        "state_dir is %r, not the corpus %r — the leg measured live state and "
        "its duration is a property of the box again"
        % (doc["state_dir"], env["OC_HEALTH_STATE"]))

def test_fixture_corpus_can_go_red(run_tool, scratch):
    """The SAME corpus with one unstaged tracked-file deletion must report it.

    This is the arm that keeps the leg above from being decoration. Check 18
    exists to catch `` D`` — a tracked file deleted and left UNSTAGED — because
    it is never a legitimate mid-work state (a deliberate removal is staged
    ``D ``). The dirty corpus carries exactly that and nothing else, so the
    correct answer is rc 1 with ONE finding, slug ``worktree-tracked-deleted``.

    The message must name the deleted file, not merely report a count: a corpus
    that inherited a stray worktree from the box would report the right slug for
    the wrong reason, and a count-only assertion cannot tell the two apart.
    """
    env = cf.health_env(scratch.path, name="dirty", dirty=True)
    res = run_tool([str(TOOL), "--all", "--json"], timeout=600, env=env)
    assert res.rc == 1, (
        "dirty corpus: rc=%s (want 1 — a corpus that cannot go red makes the "
        "clean leg vacuous)\n%s" % (res.rc, res.combined[-1200:]))
    doc = json.loads(res.out)
    slugs = [f.get("slug") for f in doc["findings"]]
    assert "worktree-tracked-deleted" in slugs, (
        "dirty corpus did not report worktree-tracked-deleted; it reported %s"
        % slugs)
    deleted = [f for f in doc["findings"]
               if f.get("slug") == "worktree-tracked-deleted"]
    assert len(deleted) == 1, (
        "expected exactly ONE deletion finding, got %d: %s"
        % (len(deleted), [f.get("message") for f in deleted]))
    assert "base.txt" in deleted[0].get("message", ""), (
        "the finding does not name the deleted file, so it is not about this "
        "corpus: %r" % deleted[0].get("message"))
    assert doc["measure_failures"] == 0, (
        "the dirty corpus is also unmeasurable (%d path(s)), so the red is not "
        "attributable to the deletion" % doc["measure_failures"])

@pytest.mark.slow
def test_live_box_full_sweep(run_tool, scratch):
    """The ONE leg that reads the real box, so the corpus cannot silently drift.

    ``--all`` is what makes this safe to keep: the rotation-record block is
    guarded by ``[ "$DO_ALL" = "0" ]`` (oc-health:1875), so a full sweep NEVER
    advances ``health-rotation.json``. Without ``--reap`` the tool is otherwise a
    pure read. A bare ``--json`` here would advance the live rotation pointer —
    measured 2026-12-01, the live ``health-rotation.json`` mtime moved to the
    second the leg ran and it landed on a different class every time — so this
    leg must not use it.

    The ``OC_HEALTH_*`` sinks are BLANKED rather than deleted: the tool's own
    defaults are ``${OC_HEALTH_STATE:-<live profile>}`` and ``:-`` treats the
    empty string as unset, so ``""`` restores the live resolution the guards
    redirected. ``allow_live_state=True`` says so out loud, because the guard
    CANNOT see this reach — ``OC_HEALTH_*`` is not in ``LIVE_ENV_VARS`` and the
    production path is not spelled as an argument.

    rc is bounded to ``(0, 1)`` and not to 0: the box is shared and a real
    finding is not a test failure. rc 3 IS a failure — the tool could not measure
    something it expects to exist, which is the regression this leg exists to
    find. Duration is deliberately NOT asserted: it is a property of the box, and
    a bound on it is what made the leg this file replaces flaky under load.
    """
    blank = {k: "" for k in cf.health_redirects(scratch.path)}
    # 1200 s, not the 600 s the hermetic legs use: this leg's duration is the
    # BOX's, and measured 2026-12-01 a full live sweep at load 3.99 took 356.4 s
    # — under two-thirds of 600 on a quiet box, which is a load spike away from a
    # red that says nothing about the code. It is deselected from the gate, so a
    # generous bound costs nothing and a false red costs a re-run plus trust.
    res = run_tool([str(TOOL), "--all", "--json"], timeout=1200, env=blank,
                   allow_live_state=True)
    assert res.rc in (0, 1), (
        "live sweep: rc=%s (want 0|1; 3 is a measurement failure)\n%s"
        % (res.rc, res.combined[-1200:]))
    doc = json.loads(res.out)
    # The discriminator. If the blanking stops working, this leg silently becomes
    # a second copy of the hermetic leg above and the drift it exists to catch
    # goes unwatched — which is the failure mode of every leg in this file.
    assert not str(doc["state_dir"]).startswith(str(scratch.path)), (
        "state_dir is %r — inside the scratch root, so this leg is NOT reading "
        "the live box and the corpus can drift from the fleet unnoticed"
        % doc["state_dir"])

def test_help_is_rc0(run_tool, state_dir):
    res = run_tool([str(TOOL), "--help"], timeout=120)
    assert res.rc == 0, "--help: rc=%s, want 0" % res.rc
    assert res.out.strip(), "--help wrote nothing to stdout"

def test_watcher_window_discriminates(run_tool, state_dir, detached_dir):
    """24 h audits ONLY in-window tasks; 0 means ALL history.

    One violation is inside the window, one is three days old, so the correct
    answers are 1 and 2 — not "both" and "both", which is what a leg that
    cannot go red reports."""
    def run(window):
        return run_tool(
            [str(TOOL), "--class", "runtime_procs", "--json"], timeout=600,
            env={"OC_HEALTH_DETACHED_DIR": str(detached_dir),
                 "OC_HEALTH_WATCHER_WINDOW_H": str(window)})

    r24 = run(24)
    assert r24.rc in (0, 1), "24h window: rc=%s (want 0|1)" % r24.rc
    assert _nohup_count(r24) == 1, (
        "watcher window 24h counted %d NOHUP_SPAWN, want 1 — the 3-day-old "
        "task must be excluded" % _nohup_count(r24))

    r_all = run(0)
    assert r_all.rc in (0, 1), "all-history: rc=%s (want 0|1)" % r_all.rc
    assert _nohup_count(r_all) == 2, (
        "watcher window 0 counted %d NOHUP_SPAWN, want 2 — 0 must mean all "
        "history" % _nohup_count(r_all))
