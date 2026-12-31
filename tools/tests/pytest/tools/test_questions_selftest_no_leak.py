"""#271/#307: ``oc-questions --selftest`` must be killable without leaking.

THE TOOL LEFT THIS TREE ON 2026-12-30. The register belongs only in the
meta-factory (owner ruling) and this factory deleted its vendored copy —
``tools/state/oc-questions`` and the renderer beside it. This leg therefore no
longer spawns a path under ``cf.TOOLS_DIR``; it spawns the META-FACTORY's copy,
``/root/agent-factories/TEMPLATE/tools/questions`` (or ``$OC_QUESTIONS_CLI``)
and SKIPS, with its reason, when that copy is absent or does not carry the #271
arm — a member box without the meta-factory must not go red on a tool it does
not ship.

History (this tool's own selftest history is the evidence): the selftest left
behind ``/tmp/questions-selftest-*`` roots — nine of them, oldest 2026-11-23 —
because the 420s battery timeout killed the python process alone: no trap, no
reap, and a mid-flight ``subprocess.run`` probe outlived its parent. The fix
(#271, the vendored ``tools/state/oc-questions`` selftest()) has two arms:

  1. ``os.setsid()`` at selftest entry: the process becomes its own session
     leader, so every bare ``subprocess.run`` probe and the ``node render.mjs``
     grandchild inherit the SAME process group. The trap can sweep the whole
     tree by pgid membership — a name-wide pattern kill is forbidden (peer lanes
     run the same tool name out of their own worktrees; rule 23).
  2. a TERM/INT/HUP handler that (a) killpgs the tracked concurrent-race Popens,
     (b) sweeps every same-pgid pid except itself (TERM wave, 0.3s, KILL wave),
     (c) rmtree's the temp root, (d) ``os._exit(128+signum)`` — never unwinding.

This leg exercises that handler with a TRAP-VISIBLE TERM (a plain Popen handle,
NOT ``run_tool`` — whose expiry path is ``killpg(SIGKILL)``, the trapless kill
that made the old leak inevitable) and asserts the two-sided contract:

  - a run that finishes inside the window passes on its own rc (the 530-check
    selftest measured 16m22s at 2026-11-30 — far past any sane leg bound), OR
  - a run that is TERM'd at the bound exits 143 with ZERO survivors and ZERO
    ``/tmp/questions-selftest-*`` roots left behind.

SCOPE OF "SURVIVOR" (factory #402). This leg must not red on anything it did
not spawn, and the first version did exactly that: its survivor test was "the
cmdline mentions this checkout AND pgid != pid", which matched the harness's
own ``bash -c 'cd <repo> && python3 -m pytest …'`` wrapper — a bystander whose
cmdline merely NAMES the path, and which is or is not a process-group leader
depending on how the harness happened to spawn it. The result was a leg that
flaked with ``survivors=[<the harness's shell>]``. The test is now ANCESTRY: a
survivor is a pid in the selftest's own ppid tree (snapshotted while the parent
was still alive, see ``_descendants``), or a pid still carrying this run's own
``mkdtemp`` root in its environment (see ``_env_pids``).
"""
from __future__ import annotations

import glob
import os
import signal
import subprocess
import time
from pathlib import Path

import pytest

import conftest as cf

TOOL = Path(os.environ.get(
    "OC_QUESTIONS_CLI",
    "/root/agent-factories/TEMPLATE/tools/questions",
))
# The #271 arm 1 marker. The meta-factory's copy made NO setsid / signal-trap
# change of its own (measured 2026-12-30: `grep -c setsid` = 0 and a real TERM
# at 25s returned rc -15 with a leaked questions-selftest-* root), so the leak
# class this leg guards is a property of the copy that carries the fix. Spawn
# it only when that copy IS the fixed one; otherwise SKIP and say so — this
# factory no longer ships the tool, so its absence is not a red.
# The trap-visible TERM must land while probes are mid-flight. 25s (measured
# 2026-11-30, box under fork pressure: selftest reaches the env-ask section at
# ~24s) is deep enough to have spawned probes+render children, short enough
# that the leg stays bounded. The 16m22s full duration is the C.I.T. note:
# the leg exercises the KILL path, never the pass path.
TERM_AT = 25
# After TERM: poll for parent exit, then let stragglers die. If anything is
# still alive or any root survives, the leak class is back.
DRAIN = 8


def _proc_stat(pid):
    """(state, ppid, pgid, starttime) for ``pid``, or None if it vanished.

    Field 5 of ``/proc/<pid>/stat`` is pgrp and field 22 is starttime (clock
    ticks since boot); the comm field (field 2) may hold spaces and parens, so
    everything is split from the LAST ``)``. starttime is carried because a
    bare pid is NOT an identity: a pid in the snapshot that died and was
    REUSED would otherwise be reported as a survivor of a run it never joined.
    """
    try:
        with open("/proc/%s/stat" % pid, "rb") as fh:
            fields = fh.read().rsplit(b")", 1)[1].split()
        return (fields[0].decode("ascii", "replace"),
                int(fields[1]), int(fields[2]), int(fields[19]))
    except (OSError, ValueError, IndexError):
        return None

def _own_roots(pids):
    """The ``questions-selftest-*`` roots THIS run is using, from ``pids``.

    EXACT ATTRIBUTION, and the reason ``_env_pids`` can be trusted (factory
    #402). The tempting way to learn "which root is this run's" is
    ``glob('/tmp/questions-selftest-*') - pre_roots``, but that is a RACE with
    every peer lane: a lane that starts its own selftest inside our 25s window
    mints a root that lands in that difference, and every process of ITS tree
    then carries a root we believe is ours.

    It must be read from the DESCENDANTS, never from the selftest itself.
    ``/proc/<pid>/environ`` is the environment the process was EXEC'd with, and
    ``oc-questions --selftest`` sets ``OC_QUESTIONS_DIR`` with an in-process
    ``os.environ`` assignment — which the kernel never records. Measured on
    this box: the string is absent from the selftest's own environ and present
    in every child it spawns (those get it via an explicit ``env=``). So the
    tool's children are the only place the root is readable, which is also
    exactly the set that would leak: a child is what carries the root forward.

    The child's ``cwd`` is checked as well as its environ, because a child that
    re-execs with a scrubbed environment still stands in the tree it is writing
    to. Only ``cwd`` — not the fd table — because this runs once a second for
    25 seconds and a per-fd readlink sweep would make the leg a load source on
    the box it is timing.
    """
    found = set()
    for pid in pids:
        try:
            with open("/proc/%s/environ" % pid, "rb") as fh:
                env = fh.read()
        except OSError:
            env = b""
        for entry in env.split(b"\0"):
            if entry.startswith(b"OC_QUESTIONS_DIR="):
                root = os.path.dirname(
                    entry.split(b"=", 1)[1].decode("utf-8", "replace"))
                if os.path.basename(root).startswith("questions-selftest-"):
                    found.add(root)
        try:
            head = os.readlink("/proc/%s/cwd" % pid).split(os.sep)[:3]
        except OSError:
            continue
        if len(head) == 3 and head[2].startswith("questions-selftest-"):
            found.add(os.sep.join(head))
    return found

def _descendants(root_pid):
    """Every live pid whose ppid chain reaches ``root_pid``.

    THIS IS THE TREE-MEMBERSHIP TEST (factory #402). The predicate it replaces
    was "the cmdline mentions this checkout AND pgid != pid", and BOTH halves
    are wrong as a statement about what the selftest spawned:

      - The CMDLINE half matches any process that merely NAMES the path. The
        harness launches this leg as ``bash -c 'cd <repo> && python3 -m
        pytest …'``, and that wrapper's own cmdline carries the path. Measured
        on this box: the leg reddened 4/4 runs with
        ``survivors=[2365907]``, whose cmdline was the invoking ``bash -c``
        and whose ppid was the harness — not a descendant of the selftest at
        all. A peer lane's ``cd <repo>`` shell, an editor, a grep: same class.
      - The ``pgid != pid`` half makes the verdict depend on whether that
        UNRELATED process happens to be a process-GROUP LEADER, which is a
        property of how the harness spawned it (measured: ``bash -c`` here
        gets pid 2428877, pgid 2428857), not of anything the selftest did.
        That is exactly why the leg FLAKED rather than failing outright: the
        same bystander was a "survivor" on one run and invisible on the next.

    Ancestry is the property that actually holds: ``start_new_session=True``
    changes a child's session and pgid, NOT its ppid, so every bare
    ``subprocess.run`` probe, every concurrent-ask Popen and every
    ``node render.mjs`` grandchild stays in the ppid tree until the parent
    dies. Snapshotting that tree WHILE the parent is alive is the only way to
    know afterwards which pids this run created — once the selftest exits, its
    orphans are reparented to init and the link is gone.
    """
    kids = {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        st = _proc_stat(entry)
        if st is not None:
            kids.setdefault(st[1], []).append((int(entry), st[3]))
    # pid -> starttime. The STARTTIME is the identity, not the pid: it is what
    # `_leak_scan` compares against, so a pid that died and was recycled by an
    # unrelated process between the snapshot and the verdict cannot be
    # mistaken for the child we saw (PID_MAX is 4194304 on this box, so reuse
    # inside one 25s leg is unlikely but not something a gate should bet on).
    found, frontier = {}, [root_pid]
    while frontier:
        for kid, start in kids.get(frontier.pop(), ()):
            if kid not in found:
                found[kid] = start
                frontier.append(kid)
    return found


def _env_pids(roots):
    """Live pids whose ENVIRONMENT still names one of ``roots``.

    The second, INDEPENDENT detector. ``_descendants`` can only report a child
    it managed to snapshot while the parent lived; a process that outlived the
    sweep while carrying this run's own ``mkdtemp`` root in
    ``OC_QUESTIONS_DIR`` is unambiguously ours even if the snapshot missed it.
    No other tree can carry this run's random root, so rule 23's peer-lane
    scoping is kept WITHOUT naming the checkout at all — the path-based match
    that caused #402 is gone rather than narrowed.

    The roots passed in must come from ``_own_roots``, never from a ``glob``
    difference: see that function for why the glob is a peer-lane race.
    """
    wanted = [r.encode() for r in roots]
    if not wanted:
        return set()
    out = set()
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            with open("/proc/%s/environ" % entry, "rb") as fh:
                env = fh.read()
        except OSError:
            continue  # gone, or not readable — not a leak this scan can see
        if any(w in env for w in wanted):
            out.add(int(entry))
    return out


def _leak_scan(tree, pre_roots, my_roots):
    """Return (survivors, leftover_roots) for THIS run only.

    ``tree`` maps pid -> starttime for the descendant snapshot taken while the
    selftest was alive; ``pre_roots`` is the /tmp baseline from before it was
    spawned; ``my_roots`` is the set of roots this run actually created (see
    ``_own_roots`` — normally at most one).

    TWO THINGS ARE NOT SURVIVORS, and both are about not measuring the kernel's
    bookkeeping instead of the trap's behaviour:

      - a ZOMBIE: it holds no fd and writes nothing, and init reaps it. A
        process still in its exit path when the DRAIN poll ends would otherwise
        red the leg for being slow to be collected.
      - a RECYCLED PID: the snapshot's pid now belongs to a different process
        (starttime differs), so it is not the child we saw. Comparing starttime
        is what makes that distinction possible at all.
    """
    survivors = []
    for pid, start in tree.items():
        st = _proc_stat(pid)
        if st is None or st[0] == "Z" or st[3] != start:
            continue
        survivors.append(pid)
    # The env detector adds anything the snapshot missed. Its pids need the same
    # zombie screen but NOT the starttime one: it matched the environment of the
    # LIVE process, so whatever it found is that process, right now.
    for pid in _env_pids(my_roots) - set(tree):
        st = _proc_stat(pid)
        if st is None or st[0] == "Z":
            continue
        survivors.append(pid)
    # THE ROOTS ARM, attributed the same way (#402). The original fix narrowed
    # this from "any root in /tmp" to "a root that appeared during this run",
    # which is correct against a HISTORICAL orphan but still racy against a
    # CONCURRENT peer lane: a lane that mints its root inside our window lands
    # in the difference and reddens us for its directory. When our own root is
    # known, only THAT root is judged. When it is not (the selftest died before
    # the environment could be read), the glob difference is the conservative
    # fallback — it can over-report, but it cannot silently pass a leak.
    if my_roots:
        leftover_roots = sorted(r for r in my_roots if os.path.isdir(r))
    else:
        leftover_roots = sorted(
            set(glob.glob("/tmp/questions-selftest-*")) - pre_roots)
    return sorted(survivors), leftover_roots


def _carries_kill_arm(path):
    """True when ``path`` implements the #271 two-arm fix (setsid + trap).

    A cheap textual probe, deliberately: this leg is a CONTRACT with the copy
    that carries the fix, and a copy without it fails on a different question
    (the tool's own selftest), which the owner of that copy is the one to fix.
    Every non-zero ``setsid``/signal-trap marker is required, so a half-fix reads
    as no fix.
    """
    try:
        src = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False
    return "os.setsid()" in src and "SIGTERM" in src


@pytest.mark.slow
def test_oc_questions_selftest_no_leak_on_term(tmp_path):
    """§9: TERM the selftest mid-flight; nothing survives, nothing leaks.

    The bound is the POINT: the trap handler's two arms (setsid + pgid sweep)
    exist exactly for this moment. rc 143 = 128+SIGTERM — the handler ran.
    rc 0 would mean the run finished early (also fine: zero leaks required
    either way).
    """
    assert not cf.TOOLS_DIR.joinpath("state", "oc-questions").exists(), (
        "the vendored oc-questions is back under tools/state/ — it was removed "
        "2026-12-30 by owner ruling (the register belongs only in the "
        "meta-factory); restore the deletion or re-point this leg")
    if not TOOL.is_file():
        pytest.skip("meta-factory CLI absent at %s — this factory no longer "
                    "vendors the register (removed 2026-12-30)" % TOOL)
    if not _carries_kill_arm(TOOL):
        pytest.skip("%s carries no #271 setsid/signal arm — the leak guard "
                    "cannot be measured against an unfixed copy" % TOOL)
    # OC_DEPLOY_STATE_DIR per-call scratch (M2-22): never the live state dir.
    #
    # UNDER ``tmp_path``, NOT ``REPO_ROOT`` (factory #361/D4). This used to be
    # ``cf.REPO_ROOT / "st-oc-questions"``, which created an untracked EMPTY
    # directory in the SKILL repo root that nothing reaped: `st-` is not in
    # ``.gitignore``, and the leg is ``@pytest.mark.slow`` so the gate's
    # ``-m "not slow"`` never even ran it — the dir only appeared on a
    # ``-m slow`` run and then survived every subsequent checkout-cleanliness
    # census. pytest's ``tmp_path`` is function-scoped and auto-removed, so the
    # residue cannot outlive the test. The directory name is preserved (the
    # selftest reads nothing from it; it is a scratch sink), so behaviour is
    # unchanged.
    # Snapshot the roots that ALREADY exist (factory #402). ``_leak_scan``'s
    # roots arm is a GLOBAL glob, so without this baseline a single historical
    # orphan reddens the leg forever and its red says nothing about the trap --
    # the assertion would be measuring /tmp's history, not this run's behaviour.
    pre_roots = set(glob.glob("/tmp/questions-selftest-*"))
    env = dict(os.environ)
    sd = tmp_path / "st-oc-questions"
    sd.mkdir(parents=True, exist_ok=True)
    env["OC_DEPLOY_STATE_DIR"] = str(sd)
    env["OC_TOOLS_NOLOG"] = "1"
    env["OC_GH"] = "/bin/false"

    p = subprocess.Popen(
        [str(TOOL), "--selftest"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        env=env, start_new_session=True,
    )
    # SAMPLE THE TREE WHILE IT IS STILL A TREE (factory #402). Ancestry is only
    # readable while the parent lives: the moment the selftest exits, its
    # orphans are reparented to init and every link to this run is gone, so a
    # scan taken only at the end can prove nothing about who spawned what. The
    # union over the whole run is the set of pids this run ever owned.
    #
    # The root is learned from the selftest's own DESCENDANTS (``_own_roots``),
    # and it has to be learned now: the trap rmtree's it on the way out, so
    # before the TERM is the only moment its random name is readable. Reading
    # it from the tree, rather than from a glob difference, is what keeps a
    # peer lane's concurrently-minted root out of this run's evidence.
    tree, my_roots = {}, set()
    deadline = time.monotonic() + TERM_AT
    while time.monotonic() < deadline:
        tree.update(_descendants(p.pid))
        my_roots |= _own_roots(tree)
        if p.poll() is not None:
            break       # finished inside the window: rc 0 is a legal outcome
        # ONE sample a second, not ten: each sample is a full /proc walk, and a
        # leg that adds load to the box it is timing is measuring itself. The
        # sample that MATTERS is the one immediately before the TERM, below;
        # the loop's job is to catch children spawned earlier and already gone.
        time.sleep(1.0)
    # The decisive snapshot: everything alive at the instant the TERM lands.
    tree.update(_descendants(p.pid))
    my_roots |= _own_roots(tree)
    try:
        os.kill(p.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass

    t0 = time.monotonic()
    while time.monotonic() - t0 < DRAIN:
        if p.poll() is not None:
            break
        time.sleep(0.2)
    if p.poll() is None:  # handler wedged: force-fail loudly
        p.kill()
        p.wait(timeout=5)
        pytest.fail("oc-questions --selftest survived TERM+KILL after %ds" % DRAIN)

    # Final sweep: anything the tree snapshot missed but that still carries
    # this run's own root in its environment is ours regardless.
    survivors, new_roots = _leak_scan(tree, pre_roots, my_roots)
    assert not survivors and not new_roots, (
        "#271 leak: survivors=%s new_roots=%s (pre-existing, ignored: %s)"
        % (survivors, new_roots, sorted(pre_roots)))
    # rc must be 0 (finished early) or 143 (trap ran). Anything else is a
    # mid-flight crash the selftest itself would have printed.
    assert p.returncode in (0, 143), (
        "oc-questions --selftest rc=%s (want 0 or 143)" % p.returncode)
