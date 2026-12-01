"""``oc-ship-discover`` — the COUNTING legs.

Every assertion here is a COUNT of invocations, because the property that makes
the discovery loop safe to run on a 15-minute timer is not "it printed the right
thing" — it is "it acted N times, and on the second pass it acted ZERO times".
A tick that arms a second chain for a sha that is already shipping is the worst
failure this lane can have, and it is invisible in the output: both passes print
a well-formed summary line.

The three counts that carry the weight:

* one arm per unshipped sha, never two for the same sha;
* a second pass over the same delta arms NOTHING and covers NOTHING (the first
  pass's own ``kind=shipchain`` ledger row is the dedupe — there is no state
  file, so the fixture that stands in for the ledger is the ONLY thing that can
  make the second pass quiet);
* a chain that has ENDED and whose code the reconciler already places in
  production is stamped COVERED exactly ONCE, and a RUNNING chain is left
  strictly alone.

HERMETIC BY CONSTRUCTION. The fixture repo is a real ``git init`` with real
commits, so ``rev-list`` and the trailer reads are the REAL code path — but the
network is off (``OC_DISCOVER_NO_FET``), the deployed marker lives in a throwaway
state dir, and the two READS (``--in-flight``, ``reconcile --json``) plus the two
WRITES (arm, cover) are file seams and argv-logging stubs. Nothing here can
reach the fleet ledger, and ``OC_TOOLS_NOLOG=1`` keeps the fixture's synthetic
shas out of the production tools.log, where ``oc-audit-ship`` reads them back as
real dispatches (the 08-31 -> 09-12 incident: 93 rows per run).
"""

from __future__ import annotations

import shutil
import subprocess

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ship-discover")

# The four tools this tick drives are NOT on PATH (shipper.md, "Commands"), so a
# leg that let the tool fall back to its defaults would either find nothing or —
# worse — find the production checkout's tools. Both write seams are stubs that
# APPEND their argv, which turns "how many times did it act" into a line count.
# "call " is load-bearing: the COVER command takes NO arguments (it is
# `oc-ship-reconcile --write-coverage`), so a bare `printf '%s\n' "$*"` appends an
# EMPTY line and a line count of non-empty lines would read a real coverage write
# as no write at all. Measured while writing this leg: 1 cover, 0 counted.
_STUB = """#!/bin/sh
printf 'call %s\\n' "$*" >> "__LOG__"
"""


def _git(repo, *args):
    return subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@t",
         "-c", "commit.gpgsign=false", "-C", str(repo), *args],
        capture_output=True, text=True, check=True)


@pytest.fixture
def trunk(tmp_path):
    """A real repo with 4 commits on ``origin/main``; returns (repo, shas).

    ``origin/main`` is set with ``update-ref`` rather than a clone: the tool
    resolves ``origin/main`` and nothing else, so the ref is the whole contract
    and a clone would only add a second failure mode (no local remote).
    """
    if not shutil.which("git"):
        pytest.skip("git is not installed: the delta computation cannot be exercised")
    repo = tmp_path / "repo"
    repo.mkdir()
    _git(repo, "init", "-q", "-b", "main")
    shas = []
    for i in range(4):
        (repo / "f.txt").write_text("line %d\n" % i)
        _git(repo, "add", "-A")
        _git(repo, "commit", "-q",
             "-m", "commit %d" % i,
             "-m", "Issue-Ref: #%d\nSession-Id: sess-%d" % (900 + i, i))
        shas.append(_git(repo, "rev-parse", "HEAD").stdout.strip())
    _git(repo, "update-ref", "refs/remotes/origin/main", shas[-1])
    return repo, shas


class Rig:
    """The seams, and the counts they leave behind."""

    def __init__(self, root, repo):
        self.root = root
        self.repo = repo
        self.state = root / "state"
        self.state.mkdir(exist_ok=True)
        self.arm_log = root / "arm.log"
        self.cover_log = root / "cover.log"
        self.arm_log.write_text("")
        self.cover_log.write_text("")
        self.arm_stub = root / "arm"
        self.cover_stub = root / "cover"
        self.arm_stub.write_text(_STUB.replace("__LOG__", str(self.arm_log)))
        self.cover_stub.write_text(_STUB.replace("__LOG__", str(self.cover_log)))
        self.arm_stub.chmod(0o755)
        self.cover_stub.chmod(0o755)
        self.inflight = root / "inflight.tsv"
        self.reconcile = root / "reconcile.json"
        self.verbose = root / "reconcile.verbose"

    # -- fixture writes ------------------------------------------------------
    def deploy(self, sha):
        (self.state / "deployed.sha").write_text(sha + "\n")

    def set_inflight(self, rows):
        """rows: (chain, sha, verdict) — the verb's OWN 7-column TSV, header
        included, because the parser keys on that header and a fixture without
        one would exercise a different branch than the live ledger does."""
        out = ["CHAIN\tISSUE\tSHA\tPID\tLAST\tAT\tVERDICT"]
        for chain, sha, verdict in rows:
            out.append("%s\t-\t%s\t-\tDONE\t2026-12-01T00:00:00Z\t%s"
                       % (chain, sha, verdict))
        self.inflight.write_text("\n".join(out) + "\n")

    def set_reconcile(self, gaps=(), in_flight=()):
        import json
        rep = {
            "journal": str(self.root / "journal"),
            "deployed_marker": None,
            "chains_total": len(gaps) + len(in_flight),
            "chains_landed": len(gaps) + len(in_flight),
            "counts": {"GAP": len(gaps)},
            "gaps": [{"chain": c, "landed": s[:9], "verdict": "GAP",
                      "terminal": None} for c, s in gaps],
            "in_flight": [{"chain": c, "landed": s[:9], "verdict": "IN_FLIGHT",
                           "terminal": None} for c, s in in_flight],
            "chains_with_no_terminal_row": 0,
            "terminal_row_rate": None,
            "coverage_write": None,
        }
        self.reconcile.write_text(json.dumps(rep, indent=2) + "\n")

    def set_verbose(self, rows):
        """rows: (chain, verdict, landed) — the ONLY per-chain verdict surface
        the reconciler exposes (its --json carries gaps[] and in_flight[] only,
        so an OK_* chain is invisible there)."""
        body = ["=== oc-ship reconciler (REPORT-ONLY) ===", "", "--- all landed chains ---"]
        for chain, verdict, landed in rows:
            body.append("  %-42s %-22s %s" % (chain, verdict, landed))
        self.verbose.write_text("\n".join(body) + "\n")

    # -- counts --------------------------------------------------------------
    def arms(self):
        return [ln for ln in self.arm_log.read_text().splitlines() if ln.strip()]

    def covers(self):
        return [ln for ln in self.cover_log.read_text().splitlines() if ln.strip()]

    def env(self, verbose=False):
        e = {
            "OC_DEPLOY_STATE_DIR": str(self.state),
            "OC_DISCOVER_NO_FET": "1",
            "OC_TOOLS_NOLOG": "1",
            "OC_DISCOVER_ARM": "%s --from-main" % self.arm_stub,
            "OC_DISCOVER_COVER": str(self.cover_stub),
            "OC_DISCOVER_INFLIGHT_FILE": str(self.inflight),
            "OC_DISCOVER_RECONCILE_FILE": str(self.reconcile),
        }
        if verbose:
            e["OC_DISCOVER_RECONCILE_VERBOSE_FILE"] = str(self.verbose)
        return e


@pytest.fixture
def rig(tmp_path, trunk):
    repo, shas = trunk
    return Rig(tmp_path, repo), shas


def test_one_arm_per_unshipped_sha(run_tool, rig):
    """Three commits past the deployed marker -> exactly THREE arms, one each.

    The count is the assertion, not the text: a tick that armed the same sha
    twice would still print a well-formed summary line, and the duplicate chain
    would only surface later as two chains racing for one landing.
    """
    r, shas = rig
    r.deploy(shas[0])                       # C1 deployed -> C2, C3, C4 unshipped
    r.set_inflight([])                      # nothing armed yet
    r.set_reconcile()

    res = run_tool([str(TOOL), "--apply", "--repo", str(r.repo)],
                   timeout=120, env=r.env())
    assert res.rc == 0, "rc=%s, want 0; stderr:\n%s" % (res.rc, res.err)

    arms = r.arms()
    assert len(arms) == 3, "want exactly 3 arm invocations, got %d: %r" % (len(arms), arms)
    assert r.covers() == [], "an unshipped delta must stamp no coverage: %r" % (r.covers(),)

    # One per sha, each entering at LEG4 -- the editor already LANDED the commit,
    # so re-running the landing half against a merged branch is never right.
    for sha in (shas[1], shas[2], shas[3]):
        hits = [a for a in arms if sha in a]
        assert len(hits) == 1, "want exactly 1 arm for %s, got %r" % (sha, hits)
        assert "--from-main" in hits[0], "the arm for %s lost --from-main: %r" % (sha, hits[0])

    assert "shipper tick chains=0 stale=0 rearmed=3" in res.out, \
        "summary line missing or miscounted:\n%s" % res.out


def test_second_pass_is_a_no_op(run_tool, rig):
    """The SAME delta, now that the ledger carries a chain per sha: zero calls.

    This is the leg the whole tool exists for. The first pass's own
    ``kind=shipchain`` rows are the dedupe — no state file, no lock, no marker —
    so the in-flight fixture standing in for those rows is the only thing that
    can make the second pass quiet. The chains are GAP, not OK_*, so the coverage
    axis stays silent too and this leg measures the ARM dedupe alone.
    """
    r, shas = rig
    r.deploy(shas[0])
    chains = [("CHAIN-%s-20261201T00000%dZ" % (s[:8], i), s, "ENDED")
              for i, s in enumerate((shas[1], shas[2], shas[3]))]
    r.set_inflight(chains)
    # GAP: the reconciler does NOT place this code in production, so nothing may
    # be stamped COVERED for it.
    r.set_reconcile(gaps=[(c, s) for c, s, _ in chains])

    res = run_tool([str(TOOL), "--apply", "--repo", str(r.repo)],
                   timeout=120, env=r.env(verbose=True))
    assert res.rc == 0, "rc=%s, want 0; stderr:\n%s" % (res.rc, res.err)

    assert r.arms() == [], "a second pass armed %r -- that is the duplicate-chain bug" % (r.arms(),)
    assert r.covers() == [], "a GAP chain must never be stamped COVERED: %r" % (r.covers(),)
    assert "rearmed=0" in res.out, "summary says the pass acted:\n%s" % res.out


def test_ended_chain_stamps_coverage_once(run_tool, rig):
    """ENDED + OK_SUPERSEDED -> exactly ONE coverage write, and no re-arm.

    ``OK_SUPERSEDED`` is the verdict that says a LATER deploy carried this
    chain's code to production, which is the one fact only the reconciler can
    see (``deployed.sha`` is a GLOBAL marker, not per-chain). The write goes
    through ``--write-coverage`` because ``oc-ship`` has no such flag.
    """
    r, shas = rig
    # The marker sits at shas[1], so the delta is EXACTLY the two shas below and
    # there is no third, unarmed sha that would legitimately be armed and make
    # the "no re-arm" assertion below measure the wrong thing.
    r.deploy(shas[1])
    ended = "CHAIN-%s-20261201T000010Z" % shas[2][:8]
    running = "CHAIN-%s-20261201T000011Z" % shas[3][:8]
    r.set_inflight([(ended, shas[2], "ENDED"), (running, shas[3], "RUNNING")])
    r.set_reconcile()                       # neither is a gap nor in flight
    r.set_verbose([(ended, "OK_SUPERSEDED", shas[2][:9])])

    res = run_tool([str(TOOL), "--apply", "--repo", str(r.repo)],
                   timeout=120, env=r.env(verbose=True))
    assert res.rc == 0, "rc=%s, want 0; stderr:\n%s" % (res.rc, res.err)

    covers = r.covers()
    assert len(covers) == 1, "want exactly 1 coverage write, got %d: %r" % (len(covers), covers)
    assert "COVER chain=%s" % ended in res.out, \
        "the covered chain was not named:\n%s" % res.out
    # Both shas are already in flight, so nothing may be armed on top of them.
    assert r.arms() == [], "an in-flight sha was re-armed: %r" % (r.arms(),)


def test_running_chain_is_left_alone(run_tool, rig):
    """A RUNNING chain gets no arm, no cover, and no NOTIFY.

    A running chain needs nothing from this tick, and any intervention would race
    it for its own landing. The NOTIFY assertion matters as much as the counts:
    ``DEAD``/``UNKNOWN`` are named and left for the caller (Duty S2) to repair,
    and a tick that shouted about a healthy running chain would train its reader
    to ignore the shout.
    """
    r, shas = rig
    # Marker at shas[1] again: the delta is exactly the two RUNNING chains, so a
    # stray arm here can only be the RUNNING chain itself.
    r.deploy(shas[1])
    r.set_inflight([("CHAIN-%s-20261201T000020Z" % shas[2][:8], shas[2], "RUNNING"),
                    ("CHAIN-%s-20261201T000021Z" % shas[3][:8], shas[3], "RUNNING")])
    r.set_reconcile()

    res = run_tool([str(TOOL), "--apply", "--repo", str(r.repo)],
                   timeout=120, env=r.env(verbose=True))
    assert res.rc == 0, "rc=%s, want 0; stderr:\n%s" % (res.rc, res.err)

    assert r.arms() == [], "a RUNNING chain was re-armed: %r" % (r.arms(),)
    assert r.covers() == [], "a RUNNING chain was stamped COVERED: %r" % (r.covers(),)
    assert "NOTIFY " not in res.out, "a RUNNING chain raised a NOTIFY:\n%s" % res.out
    assert "shipper tick" in res.out, "no summary line -- a quiet tick must still be visible"
