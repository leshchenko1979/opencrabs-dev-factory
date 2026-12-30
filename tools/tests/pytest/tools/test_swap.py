"""``oc-swap swap-execute`` — the refusal ladder, the journal, and containment.

WHY THIS MODULE EXISTS (and why it does not drive ``--selftest``)
----------------------------------------------------------------
``test_tool_wrappers.py`` already owns ``oc-swap --selftest`` exiting 0, once,
slow-marked (593 assertions, ~150 s). Repeating that here would buy one more
``rc == 0`` for two and a half minutes of wall, and the README's rule is
explicit: a subject module asserts what the blanket CANNOT see about its
subject — argv/rc vocabulary, a state-dir containment, a counter read back as
a field.

What the blanket cannot see is the thing that actually matters on this tool.
``oc-swap`` REPLACES THE LIVE BINARY. Every guard in it is a refusal, and a
refusal that has silently stopped refusing still returns a green selftest: the
selftest drives its own fixtures and asserts its own counters. So each leg
below pins ONE rung of the ladder by its DOCUMENTED rc and by the JOURNAL ROW
that rung writes — because ``rc 2`` alone cannot distinguish "already
deployed" from "stale build" from "seal failed", and those three need three
different operator responses.

THE LADDER, AS MEASURED (not as documented — see the two corrections below)
--------------------------------------------------------------------------
    rc 1   usage: no args, unknown arg, sha not 40-hex, --sha without --run
    rc 2   --priority outside {low,normal}; artifact download/verify fail;
           seal fail; already-deployed; stale-build lineage; prod rollback
    rc 4   stage gate (< S2) AND the features-drop law (HQ 2026-09-04)
    rc 9   kill file
    rc 0   green swap, and ``--drill`` on a restorable marker set

TWO THINGS THIS MODULE GOT WRONG BEFORE IT MEASURED THEM, recorded because
each one would have shipped as a leg asserting the opposite of the truth:

1. ``--drill`` rc 0 does NOT require ``deployed.sha`` to be ABSENT. It requires
   it PRESENT and holding the PREVIOUS sha, with ``deployed.meta.json`` absent.
   The rollback's second ``post_verify`` is called as
   ``post_verify "$BAK_SHA" "$PREV_SHA" "$HAD_META"``: with no marker file,
   ``PREV_SHA`` is the literal string ``none`` while the restore deletes the
   file, so the marker leg compares ``MISSING`` against ``none`` and the drill
   dies rc 2 "rollback re-verify did not match". A fixture with the marker
   absent reads as "the drill is broken"; it is the fixture that is wrong.
2. A features-DROP leg is NOT reachable from an arbitrary ``deployed.sha``. The
   lineage guard runs after the features gate, so a prev sha that is not an
   ancestor of the incoming one dies rc 2 ``stale-build`` FIRST and the leg
   reports the wrong guard. The drop fixture must therefore hold a prev sha
   that the incoming commit actually carries (this module builds one).

HERMETICITY — the load-bearing fixture
--------------------------------------
``oc-swap``'s production defaults are all live: ``/usr/local/bin/opencrabs`` as
the swap target, ``~/opencrabs-binary-backups``, the profile state dir, and
``systemctl --user restart opencrabs-ops.service``. A leg that inherits any of
them is not a test, it is a deployment. So every invocation below runs against
a scratch target, a scratch backup dir and a scratch state dir, with the
restart/active/verify/seal/curl seams pointed at shell stubs.

``OC_SWAP_IN_UNIT_CGROUP=0`` is not decoration: without it ``swap_ensure_detached``
notices the swap is inside the ops unit's cgroup and ``exec``s itself under
``systemd-run --user --scope``, so the leg's exit code belongs to a transient
unit rather than to the tool.

UNTESTABLE HERE BY DESIGN (and why, so nobody "fixes" them into a red gate)
--------------------------------------------------------------------------
* the real ``gh run download`` of the ~83 MB carrier artifact — needs a live
  green run; the ``--artifact-dir`` seam is the documented offline path and is
  what every leg uses.
* ``oc-verify-artifact`` / ``oc-verify-job`` against live GitHub — stubbed at
  ``OC_DEPLOY_ARTVERIFY`` (the seam exists for exactly this).
* the real ``systemctl --user restart opencrabs-ops.service`` bounce and the
  sidecar fan-out (real units) — ``OC_SWAP_RESTART_CMD`` / ``OC_SWAP_ACTIVE_CMD``
  are stubs, and the sidecar lister is stubbed EMPTY (``OC_SWAP_SIDECAR_LISTER``
  -> a no-op), so the fan-out has no candidates. Since factory#405 the fan-out is
  OPT-IN again (``OC_SWAP_SIDECARS`` unset/0 -> skip), so a green swap would not
  reach the sibling daemons at all; the empty lister is a second, independent
  floor — an opted-in leg that forgot its own stubs still cannot touch this box.
* ``systemd-run`` cgroup detach — ``OC_SWAP_IN_UNIT_CGROUP=0`` disables it.
* publishing the fork release — ``OC_DEPLOY_NOPUBLISH=1``.
* the live ledger write — ``OC_LEDGER`` resolves inside the scratch state dir.
* a REAL swap on this box: it would replace the live binary. Nothing here does.
"""

from __future__ import annotations

import hashlib
import itertools
import json
import time

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-swap")

# The two commits every lineage leg needs: ``BASE`` is what a marker file may
# name as already-deployed, ``NEW`` is what the artifact claims to be. BASE is
# an ANCESTOR of NEW, so the lineage guard judges the pair monotonic and the
# guard under test is the one the leg names.
BASE_FILES = {"f.txt": "base\n"}
NEW_FILES = {"f.txt": "base\nincoming\n"}

BOUND = 120.0

# Module-level, NOT inside the fixture: ``scratch`` is session-scoped, so a
# per-fixture counter restarts at 1 for every test and hands the second test a
# directory that already carries the first test's journal, markers and backups.
# That is not a hypothetical — it is how this module first failed, in the
# features-drop leg, which read a journal an EARLIER test had written.
_BOX_SEQ = itertools.count(1)


def sha256_file(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class SwapBox:
    """A sandboxed host for one ``oc-swap`` invocation set.

    Every path the tool would take from the environment is redirected here, so
    a leg can assert on the WHOLE effect of a swap (target bytes, backups,
    markers, journal, shadow log) without one of them being the real host.
    """

    def __init__(self, root, repo, target, artifact, state, backups, shims,
                 base, new, side):
        self.root = root
        self.repo = repo
        self.target = target
        self.artifact = artifact
        self.state = state
        self.backups = backups
        self.shims = shims
        # base = the commit a marker file may name as already-deployed;
        # new = the commit the artifact claims to be. base is an ANCESTOR of
        # new, so the lineage guard judges the pair monotonic.
        self.base = base
        self.new = new
        # side = a commit on a DIVERGED branch: an ancestor of neither base nor
        # new, carrying content that is nowhere in new's lineage. This is the
        # only shape that makes the lineage guard answer "absent" — a commit
        # whose TREE matches new's is judged ``rewrite-equivalent-swap`` and
        # ACCEPTED (correctly), which is how the first version of this fixture
        # lied about what it was testing.
        self.side = side

    # -- invocation ---------------------------------------------------------
    def env(self, **over):
        """The env for one call: the sandbox defaults, plus ``over``.

        Rebuilt per call rather than mutated, so a leg that overrides a seam
        cannot leak it into the next leg of the same box.
        """
        e = {
            "OC_DEPLOY_STATE_DIR": str(self.state),
            # Without this the tool re-execs itself under `systemd-run --user
            # --scope` and the leg's rc belongs to a transient unit.
            "OC_SWAP_IN_UNIT_CGROUP": "0",
            "OC_TOOLS_NOLOG": "1",
            "OC_SWAP_TARGET": str(self.target),
            "OC_SWAP_BACKUP_DIR": str(self.backups),
            # Both brake files must be named: KILL_FILE2 defaults to
            # $HOME/oc-work/oc-deploy.disabled, which would make every leg on a
            # box that happens to carry that file die rc 9 for an unrelated
            # reason.
            "OC_DEPLOY_KILL_FILE": str(self.root / "no-such-kill-file"),
            "OC_SWAP_RESTART_CMD": str(self.shims / "restart"),
            "OC_SWAP_ACTIVE_CMD": str(self.shims / "active"),
            # (#405) THE SIDECAR FAN-OUT IS OPT-IN AGAIN. The OC_SWAP_SIDECARS
            # gate is back (unset/0 -> skip, =1 prod-only, =2 force), so a green
            # swap no longer reaches sidecar_sync's sibling loop by default. The
            # four redirects stay as an independent floor: a leg that opts the
            # fan-out in (=2) without arming its own stubs would otherwise drive
            # the REAL `systemctl --user` on this box's units plus a REAL
            # `systemctl --user restart` on each whose MainPID exe sha differs
            # from the artifact's — which it always does here — and bounce the
            # operator's opencrabs.service and opencrabs-family.service. The
            # empty lister is the documented seam and means "no candidates": the
            # fan-out is inert, and a leg that wants to exercise it sets these
            # itself.
            "OC_SWAP_SIDECAR_LISTER": str(self.shims / "no-units"),
            "OC_SWAP_SIDECAR_ACTIVE": str(self.shims / "active"),
            "OC_SWAP_SIDECAR_SHOW": str(self.shims / "no-pid"),
            "OC_SWAP_SIDECAR_RESTART": str(self.shims / "restart"),
            "OC_SWAP_PROC_PREFIX": str(self.root / "proc"),
            # A real /proc/<pid>/exe check would compare the stub's process
            # against the artifact sha and never match.
            "OC_SWAP_SKIP_PROC": "1",
            # The production settle is 5 s and the retry budget 30 x 2 s; a
            # fixture whose answer is already correct must not pay either.
            "OC_SWAP_SETTLE": "0",
            "OC_SWAP_TRIES": "1",
            "OC_ACTOR": cf.LEDGER_ACTOR,
            # Empty A2A_URL short-circuits the receipt to "no A2A_URL" with NO
            # retry loop. A leg that wants the receipt to actually run sets
            # both the URL and a curl stub (see ``receipt_leg``).
            "OC_A2A_URL": "",
            "OC_DEPLOY_NOFANOUT": "1",
            "OC_DEPLOY_NOPUBLISH": "1",
            "OC_DEPLOY_ARTVERIFY": str(self.shims / "artverify"),
            "OC_DEPLOY_SEAL": str(self.shims / "seal"),
            "OC_DEPLOY_REPO": str(self.repo),
            # No carrier read, no network: the download path is only reached
            # when --artifact-dir is absent, and the stub makes it fail fast
            # and loudly instead of reaching for a real GitHub. The stub DOES
            # answer the trunk-gate query (Phase 4's pre-swap read); every
            # other gh invocation still exits 1.
            "OC_DEPLOY_GH": str(self.shims / "gh"),
        }
        e.update({k: str(v) for k, v in over.items()})
        return e

    def run(self, run_tool, *args, env=None, timeout=BOUND):
        cmd = [str(TOOL), *args]
        return run_tool(cmd, timeout=timeout, env=self.env(**(env or {})))

    # -- reads --------------------------------------------------------------
    def journal_files(self):
        d = self.state / "oc-deploy" / "journal"
        return sorted(d.glob("*.jsonl")) if d.is_dir() else []

    def journal(self):
        """The rows of the ONE journal this box produced.

        A box that produced two journals is a fixture defect (two runs in one
        box), and silently reading the newest would hide it.
        """
        files = self.journal_files()
        assert len(files) == 1, "expected exactly one journal, got %s" % (
            [f.name for f in files],)
        rows = [json.loads(line) for line in files[0].read_text().splitlines() if line.strip()]
        return rows

    def shadow(self):
        """The shadow log as tuples of fields (``shadow_log`` is tab-separated)."""
        p = self.state / "oc-deploy-shadow.log"
        if not p.is_file():
            return []
        return [tuple(line.split("\t")) for line in p.read_text().splitlines() if line.strip()]

    def plant_backups(self, n):
        """``n`` pre-existing backups with DISTINCT, older filename stamps.

        Retention is keyed on the filename stamp and never on mtime (#497),
        so the fixture must vary the stamp: ``cp -p`` preserves the source's
        mtime and several real backups share one.
        """
        for i in range(1, n + 1):
            (self.backups / ("opencrabs-202001%02d-000000-pre-deadbeef" % i)).write_text("old%d\n" % i)

    def plant_markers(self, sha, features=None):
        """Mark ``sha`` as already deployed, optionally with a feature set."""
        (self.state / "deployed.sha").write_text(sha + "\n")
        if features is not None:
            (self.state / "deployed.meta.json").write_text(
                json.dumps({"sha": sha, "features": features}) + "\n")


def _steps(rows):
    return [(r["step"], r["exit"]) for r in rows]


def _step(rows, name, nth=0):
    """The ``nth`` row named ``name`` — so a leg can assert on the SECOND
    ``post-verify`` (the rollback re-verify) without positional arithmetic."""
    hits = [r for r in rows if r["step"] == name]
    assert len(hits) > nth, "no journal row %r[%d]; steps=%s" % (
        name, nth, [r["step"] for r in rows])
    return hits[nth]


def _assert_order(rows, names):
    """Every name appears, in this relative order.

    Deliberately a SUBSEQUENCE rather than an exact list: ``backup-prune`` and
    ``fanout``/``publish`` rows are conditional, so pinning the whole sequence
    would redden the leg the day a conditional step fires, which is a change in
    the tool's optional legs rather than in its order.
    """
    seen = [r["step"] for r in rows]
    idx = -1
    for name in names:
        assert name in seen[idx + 1:], "step %r missing or out of order after %d: %s" % (
            name, idx, seen)
        idx = seen.index(name, idx + 1)


@pytest.fixture
def swap_box(scratch, git_repo):
    """Factory: ``swap_box(stage="S2")`` -> a fresh, fully redirected swap host.

    A FACTORY, not a single fixture, because two legs need two boxes at once
    (containment: a swap in one must not touch the other), and because
    ``scratch`` is session-scoped, so a fixed path would hand the second call a
    tree carrying the first call's markers and journal.
    """
    def _make(stage="S2"):
        n = next(_BOX_SEQ)
        root = scratch.path / "swap" / ("box%d" % n)
        for sub in ("bin", "art", "state", "backups"):
            (root / sub).mkdir(parents=True, exist_ok=True)

        repo = git_repo(name="swap%d" % n, files=BASE_FILES)
        base = repo.git("rev-parse", "HEAD").stdout.strip()

        # A diverged commit, built BEFORE the incoming one and left unmerged.
        repo.git("checkout", "-q", "-b", "side")
        (repo.path / "side-only.txt").write_text("side\n")
        repo.git("add", "-A")
        repo.git("commit", "-q", "-m", "side")
        side = repo.git("rev-parse", "HEAD").stdout.strip()
        repo.git("checkout", "-q", "main")

        for fn, body in NEW_FILES.items():
            (repo.path / fn).write_text(body)
        repo.git("add", "-A")
        repo.git("commit", "-q", "-m", "incoming")
        new = repo.git("rev-parse", "HEAD").stdout.strip()
        assert base != new, "fixture built one commit, not two"

        # The stage the gate reads. `ledger_view` answers this file because the
        # dir carries no events.jsonl, so stage() reads .meta off it directly.
        (root / "state" / "workers-ledger.json").write_text(
            json.dumps({"meta": {"oc_deploy_stage": stage}, "events": []}) + "\n")

        target = root / "bin" / "oc-target"
        target.write_text("v0-original\n")
        target.chmod(0o755)

        artifact = root / "art" / "opencrabs"
        artifact.write_text("v1-artifact\n")
        artifact.chmod(0o755)

        shims = root / "bin"
        stubs = {
            "restart": "exit 0",
            "restart-fail": "exit 1",
            "active": "echo active",
            "inactive": "echo inactive",
            "artverify": "exit 0",
            "artverify-fail": "exit 7",
            "seal": "exit 0",
            "seal-fail": "exit 3",
            # the sidecar fan-out's inert default: no candidate units,
            # and no pid for any unit asked about.
            "no-units": "exit 0",
            "no-pid": "echo 0",
        }
        for name, body in stubs.items():
            p = shims / name
            p.write_text("#!/bin/sh\n%s\n" % body)
            p.chmod(0o755)

        # `gh` stub — Phase 4 (ship ontology) made oc-swap read the post-merge
        # verdict BEFORE it touches anything, so a box whose gh is
        # /bin/false now refuses EVERY leg rc 4 "verdict absent". That is the
        # gate working, not a fixture bug, but it means the sandbox must answer
        # the read. The workflow answered here is the CARRIER (owner order
        # 2026-12-07): the post-merge verdict is its run for the landed sha, not
        # a separate trunk-gate workflow's. Everything that is NOT that query
        # still fails
        # fast (rc 1) so no leg can silently reach the network — the property
        # /bin/false was there to guarantee.
        #
        # GH_STUB_TRUNK selects the verdict a leg wants:
        #   success (default) -> a completed green run for the asked sha
        #   failure           -> a completed red run (exercises the refusal)
        #   empty             -> [] (the gate never ran: also a refusal, and a
        #                        DIFFERENT one — absent is not red)
        gh = shims / "gh"
        gh.write_text(
            "#!/bin/sh\n"
            "case \"$*\" in\n"
            "  *\"run list\"*ship-linux.yml*)\n"
            "    sha=\"\"; prev=\"\"\n"
            "    for a in \"$@\"; do [ \"$prev\" = \"--commit\" ] && sha=\"$a\"; prev=\"$a\"; done\n"
            "    case \"${GH_STUB_TRUNK:-success}\" in\n"
            "      empty) printf '[]\\n' ;;\n"
            "      failure) printf '[{\"databaseId\":999,\"headSha\":\"%s\",\"status\":\"completed\",\"conclusion\":\"failure\",\"url\":\"https://example.invalid/run/999\"}]\\n' \"$sha\" ;;\n"
            "      *) printf '[{\"databaseId\":999,\"headSha\":\"%s\",\"status\":\"completed\",\"conclusion\":\"success\",\"url\":\"https://example.invalid/run/999\"}]\\n' \"$sha\" ;;\n"
            "    esac\n"
            "    exit 0 ;;\n"
            "esac\n"
            "exit 1\n")
        gh.chmod(0o755)

        return SwapBox(root, repo, target, artifact, root / "state",
                       root / "backups", shims, base, new, side)

    return _make


def _swap_args(box, run="1", features="telegram"):
    """The argv every path leg shares: a real sha, a run id, an artifact dir."""
    return ["swap-execute", "--sha", box.new, "--run", run,
            "--features", features, "--artifact-dir", str(box.artifact.parent)]


# =============================================================================
# argv / rc vocabulary — the cheapest rungs, and the ones a wrapper gets wrong
# =============================================================================
def test_bare_invocation_is_usage_rc1(swap_box, run_tool):
    """No argv at all. The arm's own validation answers, and the documented
    code for "needs --sha and --run" is rc 1 (usage), not rc 2."""
    box = swap_box()
    res = box.run(run_tool)
    assert res.rc == 1, "bare: rc=%s want 1\n%s" % (res.rc, res.combined[-600:])
    assert box.journal_files() == [], "usage failure wrote a journal"


def test_unknown_arg_is_rc1(swap_box, run_tool):
    box = swap_box()
    res = box.run(run_tool, "bogus")
    assert res.rc == 1, "unknown verb: rc=%s want 1\n%s" % (res.rc, res.combined[-400:])
    assert "unknown arg" in res.err, res.combined[-400:]


@pytest.mark.parametrize("sha", ["zz", "abc", "A" * 40, "a" * 39, "a" * 41],
                         ids=["not-hex", "too-short", "uppercase", "39-hex", "41-hex"])
def test_sha_must_be_lowercase_40_hex(swap_box, run_tool, sha):
    """The sha is the identity every later guard compares; a 39-hex or an
    uppercase sha must die at the argument boundary, not reach the journal as a
    "different" commit."""
    box = swap_box()
    res = box.run(run_tool, "swap-execute", "--sha", sha, "--run", "1")
    assert res.rc == 1, "sha=%r rc=%s want 1\n%s" % (sha, res.rc, res.combined[-400:])
    assert box.journal_files() == [], "bad sha %r still opened a journal" % sha


def test_sha_without_run_is_usage_rc1(swap_box, run_tool):
    box = swap_box()
    res = box.run(run_tool, "swap-execute", "--sha", box.new)
    assert res.rc == 1, "missing --run: rc=%s want 1\n%s" % (res.rc, res.combined[-400:])


def test_bad_priority_is_rc2_and_writes_nothing(swap_box, run_tool):
    """#77: the class is validated at the CALLER's argument boundary, so a typo
    dies rc 2 before any work — not later, as a silently normal-priority ship."""
    box = swap_box()
    res = box.run(run_tool, "--priority", "bogus", "swap-execute",
                  "--sha", box.new, "--run", "1")
    assert res.rc == 2, "bad --priority: rc=%s want 2\n%s" % (res.rc, res.combined[-400:])
    assert "low" in res.err and "normal" in res.err, res.combined[-400:]
    assert box.journal_files() == [], "bad --priority wrote a journal"


def test_resolve_priority_reports_the_class_a_child_actually_inherits(swap_box, run_tool):
    """#77 req 2, read as FIELDS.

    A nice 19 parent does not guarantee a child that forked at 19, so the probe
    forks a REAL child and reports what it reads. Asserting only the parent's
    nice would pass for a block that reniced after the children forked.
    """
    box = swap_box()
    res = box.run(run_tool, "--resolve-priority")
    assert res.rc == 0, "rc=%s\n%s" % (res.rc, res.combined[-400:])
    fields = dict(line.split("=", 1) for line in res.out.splitlines() if "=" in line)
    assert fields.get("priority") == "low", fields
    # The two must AGREE, and both must be the low class. Either alone is
    # satisfiable by the defect this leg exists to catch.
    assert fields.get("nice") == "19", fields
    assert fields.get("child_nice") == "19", (
        "child did not inherit the low class: %s" % fields)


# =============================================================================
# the gates — each rung by its DOCUMENTED rc AND its journal/shadow row
# =============================================================================
@pytest.mark.parametrize("stage", ["S0", "S1"], ids=["S0", "S1"])
def test_stage_gate_refuses_below_s2(swap_box, run_tool, stage):
    """A swap requires stage >= S2. The refusal must be rc 4 (the stage-gate
    family), NOT rc 2, and it must leave a shadow row naming the stage it saw —
    otherwise an operator staring at rc 4 cannot tell "not staged yet" from
    "features dropped"."""
    box = swap_box(stage=stage)
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 4, "stage %s: rc=%s want 4\n%s" % (stage, res.rc, res.combined[-500:])
    rows = box.shadow()
    assert rows, "stage gate wrote no shadow row"
    assert rows[-1][4] == "stage-gate", rows
    assert rows[-1][5] == "stage=%s" % stage, rows
    assert box.journal_files() == [], "stage gate opened a journal"


def test_stage_s3_is_allowed(swap_box, run_tool):
    """The gate is ``S2 or S3``, not ``S2``. A leg that only proves the refusal
    would pass for a gate that refuses everything."""
    box = swap_box(stage="S3")
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 0, "stage S3: rc=%s want 0\n%s" % (res.rc, res.combined[-800:])
    assert box.shadow()[-1][4] == "deployed", box.shadow()


# =============================================================================
# Phase 4 — the post-merge trunk verdict gates the swap
# =============================================================================
# The three arms below exist because the sandbox's `gh` stub answers GREEN by
# default. Without them the fixture change that let 15 legs pass would be a
# default nobody proved is refusable — a gate whose only tested branch is the
# permissive one. Each drives a DIFFERENT verdict, and they must be
# distinguishable: `red` is a negative measurement, `empty` is a missing one,
# and the ontology treats them as different terminals (FAILED_TRUNK_RED vs
# nothing at all).
def test_a_red_trunk_verdict_refuses_the_swap(swap_box, run_tool):
    """A completed trunk run that concluded not-success must HOLD the swap."""
    box = swap_box()
    res = box.run(run_tool, *_swap_args(box), env={"GH_STUB_TRUNK": "failure"})
    assert res.rc == 4, "red trunk: rc=%s want 4\n%s" % (res.rc, res.combined[-800:])
    assert "OC_DEPLOY_GATE=red-trunk" in res.err, res.combined[-800:]
    # The host keeps its binary: a refusal that still swapped would be worse
    # than no gate at all.
    assert box.target.read_text() == "v0-original\n", "a refused swap touched the target"
    assert box.shadow() == [] or box.shadow()[-1][4] != "deployed", box.shadow()


def test_an_absent_trunk_verdict_also_refuses(swap_box, run_tool):
    """No run at all is NOT green. The gate never ran is a missing measurement,
    and shipping on a missing measurement is the defect the gate exists to
    stop — so this leg must refuse exactly like the red one, but for its own
    reason."""
    box = swap_box()
    res = box.run(run_tool, *_swap_args(box), env={"GH_STUB_TRUNK": "empty"})
    assert res.rc == 4, "absent trunk: rc=%s want 4\n%s" % (res.rc, res.combined[-800:])
    assert "OC_DEPLOY_GATE=red-trunk" in res.err, res.combined[-800:]
    assert box.target.read_text() == "v0-original\n", "an absent-verdict swap touched the target"


def test_the_escape_hatch_lets_a_red_trunk_ship_on_the_record(swap_box, run_tool):
    """The refusal must be OVERRIDABLE by a human who says so in writing — a
    gate with no escape hatch gets bypassed by editing the script, which leaves
    no record. The justification must land in the journal, or the hatch is a
    silent hole."""
    box = swap_box()
    res = box.run(run_tool, *_swap_args(box), "--allow-red-trunk", "gate is broken, shipping",
                  env={"GH_STUB_TRUNK": "failure"})
    assert res.rc == 0, "escape hatch: rc=%s want 0\n%s" % (res.rc, res.combined[-800:])
    # The override row lives in the SHADOW log (tab-separated), not the JSON
    # journal: `shadow_log` is the per-ship audit trail this gate writes to, and
    # the justification must be readable THERE — a row naming only
    # "trunk-gate-red-override" with no text would record that someone bypassed
    # the gate without recording why.
    rows = [r for r in box.shadow() if any("trunk-gate" in f for f in r)]
    assert rows, "no trunk-gate override row in the shadow log:\n%s" % box.shadow()
    assert "gate is broken, shipping" in " ".join(rows[-1]), (
        "the justification was not in the shadow row: %r" % (rows[-1],))
    assert box.shadow()[-1][4] == "deployed", box.shadow()


def test_features_drop_is_refused_rc4(swap_box, run_tool):
    """HQ LAW 2026-09-04: the 06:36Z rogue swap shipped ``telegram`` over a live
    ``telegram,code-graph`` binary and structural memory died silently for 12 h.

    The prev sha must be an ANCESTOR of the incoming one or the lineage guard
    fires first and this leg reports the wrong rung — see the module docstring.
    """
    box = swap_box()
    box.plant_markers(box.base, features="telegram,code-graph")
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 4, "drop: rc=%s want 4\n%s" % (res.rc, res.combined[-600:])
    # The message must NAME the dropped feature: "refused" without the name is
    # an operator guessing which of several features was lost.
    assert "code-graph" in res.err, res.combined[-600:]
    assert box.shadow()[-1][4] == "features-drop-gate", box.shadow()
    assert box.journal_files() == [], "features gate opened a journal"
    assert box.target.read_text() == "v0-original\n", "features gate touched the target"


def test_features_drop_is_allowed_with_the_escape_hatch(swap_box, run_tool):
    """``--allow-features-drop`` is the deliberate override; it must reach a
    green swap, or the hatch is decorative."""
    box = swap_box()
    box.plant_markers(box.base, features="telegram,code-graph")
    res = box.run(run_tool, *_swap_args(box), "--allow-features-drop")
    assert res.rc == 0, "drop+hatch: rc=%s want 0\n%s" % (res.rc, res.combined[-800:])


def test_features_addition_is_not_refused(swap_box, run_tool):
    """Additions are FINE — the law is drop-only (#108). A gate that refused
    additions would make the deployed feature set immutable."""
    box = swap_box()
    box.plant_markers(box.base, features="telegram")
    res = box.run(run_tool, *_swap_args(box, features="telegram,code-graph"))
    assert res.rc == 0, "addition: rc=%s want 0\n%s" % (res.rc, res.combined[-800:])


def test_double_execution_is_refused_and_journaled(swap_box, run_tool):
    """Found live 2026-08-31: run 33388930453 executed twice, the second time
    recording ``prev_sha == deployed sha`` and corrupting the attribution range.

    rc 2 alone would be indistinguishable from stale-build, so the leg reads the
    journal row that names the reason."""
    box = swap_box()
    box.plant_markers(box.new, features="telegram")
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 2, "double exec: rc=%s want 2\n%s" % (res.rc, res.combined[-600:])
    guard = _step(box.journal(), "guard")
    assert guard["reason"] == "already-deployed", guard
    assert guard["exit"] == 2, guard
    assert box.target.read_text() == "v0-original\n", "refused swap still installed"


def test_same_sha_with_a_feature_change_is_a_legitimate_redeploy(swap_box, run_tool):
    """v0.4.85 made the dedup guard features-aware: the rogue telegram-only swap
    marked a sha deployed and made the SAME commit's codegraph artifact
    unswappable. Same sha + different features must proceed, and say so."""
    box = swap_box()
    box.plant_markers(box.new, features="telegram")
    res = box.run(run_tool, *_swap_args(box, features="telegram,code-graph"))
    assert res.rc == 0, "same-sha redeploy: rc=%s want 0\n%s" % (res.rc, res.combined[-800:])
    guard = _step(box.journal(), "guard")
    assert guard["reason"] == "same-sha-redeploy-feature-change", guard
    assert guard["exit"] == 0, guard


def test_stale_lineage_is_refused_with_the_documented_token(swap_box, run_tool):
    """A delayed or retried build must never regress the live binary.

    ``OC_DEPLOY_SWAP_GUARD=stale-build`` is a MACHINE-READ token on stderr, not
    prose: a wrapper scripts on it. Asserting the sentence would let the token
    be renamed silently."""
    box = swap_box()
    # The marker names a diverged commit the incoming one does NOT carry.
    box.plant_markers(box.side, features="telegram")
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 2, "stale: rc=%s want 2\n%s" % (res.rc, res.combined[-600:])
    assert "OC_DEPLOY_SWAP_GUARD=stale-build" in res.err, res.combined[-600:]
    assert _step(box.journal(), "guard")["reason"] == "non-monotonic-swap"
    assert box.target.read_text() == "v0-original\n"


def test_stale_lineage_override_requires_a_justification(swap_box, run_tool):
    """The audited override exists because a fork-main rebase REWRITES shas and
    made the plain ancestry test refuse every legitimate post-rewrite swap —
    fleet-blocking (reported 2026-09-12).

    An override with no justification is an unaudited bypass, so it is refused
    with its own gate token rather than a bare rc 2."""
    box = swap_box()
    box.plant_markers(box.side, features="telegram")
    res = box.run(run_tool, *_swap_args(box), "--allow-rewritten-lineage")
    assert res.rc == 2, "bare override: rc=%s want 2\n%s" % (res.rc, res.combined[-600:])
    assert "override-needs-justification" in res.err, res.combined[-600:]
    assert box.target.read_text() == "v0-original\n"


def test_stale_lineage_override_is_journaled_with_actor_and_text(swap_box, run_tool):
    """The override's WHOLE value is the audit trail. A green rc with no journal
    row would be the worst outcome: an unaudited bypass that reads as success."""
    box = swap_box()
    box.plant_markers(box.side, features="telegram")
    res = box.run(run_tool, *_swap_args(box),
                  "--allow-rewritten-lineage", "audited: fixture rebase",
                  "--actor", "lane-fixture")
    assert res.rc == 0, "audited override: rc=%s want 0\n%s" % (res.rc, res.combined[-800:])
    guard = _step(box.journal(), "guard")
    assert guard["reason"] == "rewritten-lineage-override", guard
    assert guard["justification"] == "audited: fixture rebase", guard
    assert guard["actor"] == "lane-fixture", guard
    assert guard["current_deployed"] == box.side, guard


def test_kill_file_brake_is_rc9(swap_box, run_tool):
    """The brake must precede carrier resolution: a brake that needs the network
    to engage is not a brake (#143-bis). rc 9 is its own family for the same
    reason — "disabled on purpose" is not "failed"."""
    box = swap_box()
    (box.state / "oc-deploy.kill").write_text("x")
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 9, "kill file: rc=%s want 9\n%s" % (res.rc, res.combined[-600:])
    assert box.journal_files() == [], "kill brake wrote a journal"
    assert box.target.read_text() == "v0-original\n"


# =============================================================================
# artifact + verify — the legs that decide WHICH bytes may be installed
# =============================================================================
def test_missing_binary_in_artifact_is_refused(swap_box, run_tool):
    """An artifact dir with no ``opencrabs`` inside it is a carrier fault, and
    the swap must die BEFORE the backup: a backup of the live binary taken for a
    swap that then fails is a pointless 260 MB write on a box with 11 GB free."""
    box = swap_box()
    empty = box.root / "empty-art"
    empty.mkdir()
    res = box.run(run_tool, "swap-execute", "--sha", box.new, "--run", "1",
                  "--features", "telegram", "--artifact-dir", str(empty))
    assert res.rc == 2, "empty artifact: rc=%s want 2\n%s" % (res.rc, res.combined[-600:])
    assert "no 'opencrabs' binary" in res.err, res.combined[-600:]
    assert list(box.backups.iterdir()) == [], "took a backup before verifying"
    assert box.target.read_text() == "v0-original\n"


def test_failed_artifact_verify_is_refused_before_anything_is_touched(swap_box, run_tool):
    """``oc-verify-artifact`` is the provenance gate. Its failure message says
    "nothing touched" and the leg holds it to that: no backup, no install, no
    marker."""
    box = swap_box()
    res = box.run(run_tool, *_swap_args(box),
                  env={"OC_DEPLOY_ARTVERIFY": str(box.shims / "artverify-fail")})
    assert res.rc == 2, "artverify fail: rc=%s want 2\n%s" % (res.rc, res.combined[-600:])
    assert "oc-verify-artifact FAILED" in res.err, res.combined[-600:]
    assert list(box.backups.iterdir()) == []
    assert box.target.read_text() == "v0-original\n"
    assert not (box.state / "deployed.sha").exists(), "verify failure wrote a marker"


def test_download_failure_is_rc2_and_journaled(swap_box, run_tool):
    """No ``--artifact-dir`` means ``gh run download``, which the sandbox points
    at /bin/false. The leg asserts the rc AND the journal row, because a swap
    that dies before its journal is opened leaves no trace of having tried."""
    box = swap_box()
    res = box.run(run_tool, "swap-execute", "--sha", box.new, "--run", "1",
                  "--features", "telegram")
    assert res.rc == 2, "download fail: rc=%s want 2\n%s" % (res.rc, res.combined[-600:])
    assert "artifact download failed" in res.err, res.combined[-600:]
    verify = _step(box.journal(), "verify")
    assert verify["exit"] == 1, verify
    assert verify["reason"] == "download-fail", verify


# =============================================================================
# the GREEN path — every claim the receipt makes, read as a field
# =============================================================================
def test_green_swap_writes_the_whole_sequence_and_installs_the_bytes(swap_box, run_tool):
    """The happy path, asserted on EFFECTS rather than on the banner.

    ``SWAP COMPLETE`` on stdout is a sentence the tool prints to itself; the
    journal, the marker files and the target's BYTES are what the next stage
    and the next operator actually read.
    """
    box = swap_box()
    old_sha = sha256_file(box.target)
    new_sha = sha256_file(box.artifact)

    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 0, "green: rc=%s want 0\n%s" % (res.rc, res.combined[-1200:])

    # 1. the target now holds the artifact's bytes, byte for byte.
    assert box.target.read_bytes() == box.artifact.read_bytes()
    assert sha256_file(box.target) == new_sha != old_sha

    # 2. markers: the sha, and a meta file carrying the run + artifact + prev.
    assert (box.state / "deployed.sha").read_text().strip() == box.new
    meta = json.loads((box.state / "deployed.meta.json").read_text())
    assert meta["sha"] == box.new, meta
    assert meta["run_id"] == "1", meta
    assert meta["artifact_sha256"] == new_sha, meta
    assert meta["features"] == "telegram", meta
    assert meta["prev_sha"] == "none", meta  # no marker existed before

    # 3. the journal carries the whole ladder, in order, all green.
    rows = box.journal()
    _assert_order(rows, ["priority", "auto-swap", "verify", "backup", "install",
                         "seal", "marker-write", "restart", "post-verify",
                         "receipt"])
    assert [r["exit"] for r in rows] == [0] * (len(rows) - 1) + [1], _steps(rows)

    # 4. the install row is the ONE place old and new sha are both recorded.
    install = _step(rows, "install")
    assert install["old_sha256"] == old_sha, install
    assert install["new_sha256"] == new_sha, install

    # 5. the backup is a real, restorable copy of what was replaced.
    backups = list(box.backups.iterdir())
    assert len(backups) == 1, backups
    assert sha256_file(backups[0]) == old_sha, "backup is not the pre-swap binary"

    # 6. post-verify says match, and the shadow log records the deployed result.
    assert _step(rows, "post-verify")["match"] is True
    assert box.shadow()[-1][4] == "deployed", box.shadow()


def test_green_swap_prunes_backups_to_the_retention_bound(swap_box, run_tool):
    """#497: the swap path took a backup on EVERY swap and never removed one, so
    the dir reached 38 files / 3.3 GB on a box with 11 GB free.

    Retention is keyed on the FILENAME STAMP, never on mtime — ``cp -p``
    preserves the source's timestamps, so several real backups share one mtime
    and an mtime-ordered "newest N" is ambiguous. The fixture therefore varies
    the STAMP, which is the property the prune actually sorts on.
    """
    box = swap_box()
    box.plant_backups(8)
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 0, "rc=%s\n%s" % (res.rc, res.combined[-800:])

    kept = sorted(p.name for p in box.backups.iterdir())
    assert len(kept) == 5, "retention kept %d backups, want 5: %s" % (len(kept), kept)
    # The five survivors must be the four NEWEST planted stamps plus this swap's
    # own backup — proving the prune sorts, rather than deleting arbitrarily.
    assert kept[:4] == ["opencrabs-202001%02d-000000-pre-deadbeef" % i
                        for i in (5, 6, 7, 8)], kept
    assert kept[4].startswith("opencrabs-") and kept[4].endswith("-pre-" + box.new[:8]), kept


def test_seal_failure_leaves_the_binary_installed_but_unmarked_and_unrestarted(swap_box, run_tool):
    """The documented hazard, asserted as a SHAPE.

    Seal runs AFTER install and BEFORE the marker writes, so its failure leaves
    a new binary on disk that is neither recorded nor running — the operator's
    rollback source is the backup, and the tool must say so rather than pretend
    it refused. This leg pins that state exactly, because "installed but
    unmarked" is the one state a reader must never have to infer.
    """
    box = swap_box()
    res = box.run(run_tool, *_swap_args(box),
                  env={"OC_DEPLOY_SEAL": str(box.shims / "seal-fail")})
    assert res.rc == 2, "seal fail: rc=%s want 2\n%s" % (res.rc, res.combined[-800:])
    assert "manual attention" in res.err, res.combined[-800:]

    # The bytes ARE installed (install precedes seal) ...
    assert box.target.read_bytes() == box.artifact.read_bytes()
    # ... but nothing claims they are deployed, and the restart never ran.
    assert not (box.state / "deployed.sha").exists(), "seal failure wrote a marker"
    assert not (box.state / "deployed.meta.json").exists()
    rows = box.journal()
    assert _step(rows, "seal")["exit"] == 3, _step(rows, "seal")
    assert "restart" not in [r["step"] for r in rows], "restart ran after a failed seal"


# =============================================================================
# containment — the property that makes every other leg safe to run at all
# =============================================================================
def test_a_swap_touches_only_its_own_state_dir_and_target(swap_box, run_tool):
    """The containment leg, and the reason this module can exist.

    ``oc-swap``'s defaults are ALL live: ``/usr/local/bin/opencrabs`` as the
    target, ``~/opencrabs-binary-backups``, the profile state dir. This leg
    swaps in one box and then asserts a SECOND, untouched box is byte-identical
    — target, markers, backups and journal. If a redirect ever stops being
    honoured, that is where it shows up, before it reaches a real binary.
    """
    box = swap_box()
    bystander = swap_box()

    before = {
        "target": bystander.target.read_bytes(),
        "backups": sorted(p.name for p in bystander.backups.iterdir()),
        "markers": sorted(p.name for p in bystander.state.iterdir()),
    }
    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 0, "rc=%s\n%s" % (res.rc, res.combined[-800:])

    assert bystander.target.read_bytes() == before["target"], \
        "the swap wrote through to another box's target"
    assert sorted(p.name for p in bystander.backups.iterdir()) == before["backups"]
    assert sorted(p.name for p in bystander.state.iterdir()) == before["markers"]
    assert bystander.journal_files() == [], "the swap wrote into another box's journal"

    # And the whole effect landed inside THIS box, nowhere above it.
    assert box.target.read_bytes() == box.artifact.read_bytes()
    assert str(box.state) in str(box.journal_files()[0])
    assert box.journal_files()[0].is_relative_to(box.root)


def test_the_live_swap_target_is_never_named_in_the_sandbox(swap_box, run_tool):
    """A blunt structural guard on the fixture itself.

    Every path the tool resolves must sit under the box. This is the leg that
    catches the day someone adds an env var to ``SwapBox.env`` and forgets that
    the tool's default for it is a live path — the assertion is about the FIXTURE,
    so it fails in the fixture's own vocabulary instead of as a red deploy leg.
    """
    box = swap_box()
    env = box.env()
    live = ("/usr/local/bin/opencrabs", str(cf.LIVE_PROFILE))
    for key, value in env.items():
        for path in live:
            assert path not in str(value), (
                "%s=%r names a LIVE path (%s) — the box is not hermetic"
                % (key, value, path))
    assert str(box.target).startswith(str(box.root))
    assert str(box.state).startswith(str(box.root))
    assert str(box.backups).startswith(str(box.root))


# =============================================================================
# factory #450 — the unarmed-delta ration is CLEARED by a verified swap
# =============================================================================
def _plant_unarmed_stamp(box, stamp_epoch):
    """A fresh, tip-keyed ration in the box's own state dir.

    ``oc-ship-watch`` writes ``<epoch> <tip>`` in this exact shape since #450;
    the fixture writes the same two fields so the leg asserts the CLEAR against
    the file the watchdog actually produces, not a placeholder.
    """
    p = box.state / "unarmed-delta.stamp"
    p.write_text("%d %s\n" % (stamp_epoch, box.new))
    return p


def test_a_verified_green_swap_clears_the_unarmed_delta_stamp(swap_box, run_tool):
    """PRE-FIX RED: `rm -f "$stamp_file"` appeared nowhere in the tool.

    The watchdog rations the unarmed-delta alarm on this file, keyed to the tip
    it rationed. A verified deploy makes that record HISTORY — deployed.sha has
    just moved past the delta the stamp describes — so leaving it on disk would
    let a stale ration suppress the alarm for a delta nobody ever reported.
    `swap-pending.json` is cleared on this same path for the same reason; the
    ration belongs beside it.
    """
    box = swap_box()
    stamp = _plant_unarmed_stamp(box, int(time.time()))
    assert stamp.is_file(), "fixture: the ration stamp was not planted"

    res = box.run(run_tool, *_swap_args(box))
    assert res.rc == 0, "green: rc=%s want 0\n%s" % (res.rc, res.combined[-1200:])
    assert (box.state / "deployed.sha").read_text().strip() == box.new, (
        "fixture wrong: the swap did not land, so the clear proves nothing")
    assert not stamp.exists(), (
        "a verified-GREEN swap left the watchdog's unarmed-delta ration in "
        "place: the record describes a delta this swap already shipped "
        "(factory #450)")


def test_a_rolled_back_swap_leaves_the_unarmed_delta_stamp_alone(swap_box, run_tool):
    """THE CONTROL — the clear must be on the GREEN path ONLY.

    A swap that post-verifies FALSE shipped nothing: the delta is still owed and
    its ration must survive, so the watchdog can go on reporting it (and
    re-arm) instead of being handed a cleared record for a delta that is still
    there. Driven by making every unit read back inactive, which is the same
    condition post_verify refuses on.
    """
    box = swap_box()
    stamp = _plant_unarmed_stamp(box, int(time.time()))
    body = stamp.read_text()

    res = box.run(run_tool, *_swap_args(box), env={
        "OC_SWAP_ACTIVE_CMD": str(box.shims / "inactive")})
    assert res.rc != 0, (
        "a swap whose unit reads inactive must not exit 0\n%s"
        % res.combined[-1200:])
    assert stamp.is_file(), (
        "a FAILED swap (the rollback path) deleted the unarmed-delta ration — "
        "the clear belongs on the verified-GREEN path only (factory #450)")
    assert stamp.read_text() == body, (
        "the rollback path rewrote the ration: %r -> %r"
        % (body, stamp.read_text()))
