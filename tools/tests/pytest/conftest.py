"""pytest foundation for the oc-* tool battery.

Every fixture here exists because a battery once got it wrong. The defect is
named, not the harness that committed it:

  1. ``scratch``      one root per worker, instead of 59 hand-rolled ``mktemp -d``
                      sites. The root carries a ``.oc-battery-owner`` pid marker
                      because a child's EXIT trap once deleted its caller's tree
                      mid-run (#171).
  2. ``state_dir``    ``OC_DEPLOY_STATE_DIR``, pinned per test instead of set by
                      hand at 21 sites — the tool default is the REAL profile.
  3. ``env_guard``    autouse; blocks the four live-state leaks (see
                      ``LIVE_ENV_VARS`` below) and restores PATH/HOME.
  4. ``ledger_sandbox`` copies the recipe at ``tools/state/oc-ledger:2771-2800``
                      verbatim — it is already correct and the tool's own
                      selftest proves it.
  5. ``git_repo``     identity pinned via ``-c user.name/-c user.email``,
                      because 4 repos today only work by accident of the
                      container's global git config.
  6. ``run_tool`` /   ``timeout`` is a REQUIRED kwarg and the kill is a
     ``run_selftest`` process-GROUP kill, because ``subprocess.run(timeout=)``
                      signals only the direct child and a selftest's
                      grandchildren survive (#753; ``timeout --kill-after``
                      killed the whole group and that must not be lost).
  7. ``gh_stub``      three seams in one factory (OC_DEPLOY_GH,
                      OC_ISSUE_CREATE_GH, PATH).

Fixture order is load-bearing: each layer may use the ones above it.
"""

from __future__ import annotations

import itertools
import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import pytest

# --- lib/ is a sibling package; this file's dir goes on sys.path (prepend) ----
_PYTEST_DIR = Path(__file__).resolve().parent
if str(_PYTEST_DIR) not in sys.path:
    sys.path.insert(0, str(_PYTEST_DIR))

from lib import cgroup as _cgroup  # noqa: E402
from lib import gate_select as _gate_select  # noqa: E402
from lib import harness as H  # noqa: E402
from lib import lastrun as _lastrun  # noqa: E402
from lib import receipt as _receipt  # noqa: E402

def _cache_module():
    """``lib.cache``, resolved LAZILY — never imported eagerly here.

    An eager ``from lib import cache`` put the module in ``sys.modules`` before
    pytest's ``pytest_plugins`` registration reached it, so the assertion
    rewriter could not patch it and EVERY run emitted
    ``PytestAssertRewriteWarning: Module already imported so cannot be
    rewritten; lib.cache``. Filtering that warning would have hidden a real
    ordering defect: the module is a pytest PLUGIN, and a plugin must be
    imported BY pytest to be rewritable. By the time the fixture below calls
    this, registration has already imported it, so the lookup always hits.
    """
    from lib import cache
    return cache

# --- the opt-in content-hash selftest cache (#197) ---------------------------
# ``lib/cache.py`` carries pytest hookimpls (``pytest_addoption`` and friends),
# so it has to be REGISTERED as a plugin. ``-p lib.cache`` cannot work: ``-p``
# is resolved at preparse, before this conftest has put ``lib/`` on sys.path, so
# it dies with "No module named 'lib'". ``pytest_plugins`` here is loaded after
# this module is imported, i.e. after the sys.path insert above.
#
# This is ADDITIVE and INERT: the plugin adds four options and, with none of
# them and no ``OC_PYTEST_CACHE=1``, ``from_config`` returns ``None`` — no read,
# no write, no output. Registration alone changes no existing test's behaviour.
pytest_plugins = ("lib.cache",)

# =============================================================================
# the battery's own scheduling priority (#378 — restores factory#76's setter)
# =============================================================================
# factory#76 lowered the battery to nice 19 / I/O class idle in the shell
# harness (``tools/tests/run.sh``, ac9c25b9) so that BACKGROUND work loses every
# race against the daemon; the incident it answered was a one-hour host stall on
# 2026-11-17 (disk 86-95 % busy, swap 250 MB -> 1 GB, 16 daemon threads blocked
# on page faults). That file was DELETED when the gate flipped to pytest
# (4b54d3c7d) and the SETTER went with it, while ``lib/receipt.py`` kept
# READING the fields: a month of gate receipts reported ``"nice": "0"``
# truthfully, which is exactly the defect — a gate that was deliberately lowered
# ran at the same priority as user-facing work.
#
# WHY ``pytest_configure`` ON THE CONTROLLER. It is after ``lib/cgroup``'s
# ``pytest_cmdline_main`` re-exec (so the value lands in the transient scope,
# not in a process that then replaces itself) and BEFORE
# ``pytest_sessionstart``, which is where xdist forks its workers. Every worker,
# and every tool subprocess a leg spawns, therefore inherits both classes at
# fork from ONE call. Workers skip it (``workerinput``): re-applying it there
# would only restate what inheritance already guaranteed.
#
# ABSOLUTE (``os.setpriority``), NOT RELATIVE (``os.nice``). ``nice(19)`` ADDS
# to the current value, so a controller whose launcher had already reniced it
# (#76's own pattern, and how this box runs the gate) would be pushed to 38 and
# the receipt would report a number nobody asked for. ``setpriority`` states the
# value, which makes the call idempotent and the receipt's number meaningful.
#
# BEST EFFORT, NEVER RED — #76's rule, kept: a harness that refuses to run
# because it cannot renice is worse than one running at the wrong class. But a
# failure is RECORDED, not swallowed: ``nice`` becomes a ``set-failed(...)``
# string instead of a clean number, because "we asked for 19 and the kernel said
# no" must not read as "we asked for 19 and got it" (#378 item 3).
#
# THE OTHER HALF OF #76 (``jobs=1``) IS NOT RESTORED, DELIBERATELY (#378 item 2).
# #76 shipped two things: a priority and a worker count. Only the priority was
# lost by accident — ``jobs=1`` was SUPERSEDED ON PURPOSE by #289, which measured
# the gate at six arms and adopted ``-n 4`` (warm 175.9 s vs 294.7 s at ``-n 2``,
# a 40 % cut; cold 276.4 s vs 283.2 s), and ``harness/test_gate_defaults.py``
# pins that value as load-bearing. Reverting to one worker would red that leg and
# needs new full-battery measurements to justify, which is not what this issue is
# about. The two halves are also not equivalent: ``jobs=1`` bought safety by
# making the battery slow, while nice 19 / I/O idle buys it by making the battery
# YIELD — which keeps working at 4 workers, because the scheduler demotes all
# four. Measured here on one module (test_usage_rc.py, 23 legs, 3 runs each):
# serial 10.1 s best vs ``-n 4`` 11.3 s best — a tie at this size, where xdist's
# ~4 s startup dominates 6 s of work, and therefore no evidence either way for
# the full battery, whose ~1000 s leg-sum is where #289's 3.5x parallelism lives.
NO_PRIORITY_ENV = "OC_BATTERY_NO_PRIORITY"        # #76's contract, verbatim
NO_PRIORITY_ENV_ALIAS = "OC_PYTEST_NO_PRIORITY"   # the OC_PYTEST_* spelling
PRIORITY_NICE = 19
PRIORITY_WARNING_ENV = "OC_PYTEST_PRIORITY_WARNING"
PRIORITY_STATE_ENV = "OC_PYTEST_PRIORITY_STATE"

def _warn_priority(msg: str) -> None:
    print("pytest-priority: WARNING: %s" % msg, file=sys.stderr)
    os.environ[PRIORITY_WARNING_ENV] = msg

def lower_priority() -> dict:
    """Drop THIS process to nice 19 / I/O class idle; return what was SET.

    The keys are the receipt's own field names (``nice``, ``ioprio``) so the
    session-finish hook can hand the dict straight to ``receipt_overrides``.
    ``state``/``warning`` are for the console and for a later reader of the env.
    An empty value means "do not override" — the receipt then reports its own
    honest reading, which is what an opt-out should show.
    """
    rec = {"nice": "", "ioprio": "", "state": "", "warning": ""}
    if (os.environ.get(NO_PRIORITY_ENV) == "1"
            or os.environ.get(NO_PRIORITY_ENV_ALIAS) == "1"):
        rec["state"] = "opted-out"
        os.environ[PRIORITY_STATE_ENV] = "opted-out"
        return rec
    os.environ[PRIORITY_STATE_ENV] = "set"

    # -- CPU: nice 19 ------------------------------------------------------
    try:
        os.setpriority(os.PRIO_PROCESS, 0, PRIORITY_NICE)
    except (AttributeError, OSError) as exc:
        # Not fatal: the run continues at whatever class it already had, and the
        # receipt says so instead of reporting that class as if it were asked for.
        detail = getattr(exc, "strerror", None) or str(exc)
        rec["nice"] = "set-failed(%s)" % detail
        rec["warning"] = ("setpriority(%d) failed: %s — the battery runs at "
                          "whatever priority it inherited (#378)"
                          % (PRIORITY_NICE, detail))
        _warn_priority(rec["warning"])
    else:
        try:
            rec["nice"] = str(os.getpriority(os.PRIO_PROCESS, 0))
        except OSError:                       # pragma: no cover - defensive
            rec["nice"] = "set-unverified"
        if rec["nice"] != str(PRIORITY_NICE):
            rec["warning"] = ("setpriority(%d) left the process at nice %s"
                              % (PRIORITY_NICE, rec["nice"]))
            _warn_priority(rec["warning"])

    # -- I/O: class idle (``-c3``) -----------------------------------------
    # ``ionice`` is util-linux, absent on a minimal image; that is a WARNING and
    # never a red (same rule as the nice half), and the receipt says
    # ``unset(...)`` rather than the empty string a reader could mistake for
    # "class none, prio 0" — which is what an unread process reports.
    exe = shutil.which("ionice")
    if not exe:
        rec["ioprio"] = "unset(no ionice)"
        rec["warning"] = (rec["warning"] + "; " if rec["warning"] else "") + (
            "no ionice on PATH — I/O priority unchanged (#378)")
        _warn_priority("no ionice on PATH — I/O priority unchanged (#378)")
        return rec
    try:
        proc = subprocess.run([exe, "-c3", "-p", str(os.getpid())],
                              capture_output=True, text=True, timeout=5)
        ok = proc.returncode == 0
        detail = (proc.stderr or proc.stdout or "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        ok, detail = False, str(exc)
    if not ok:
        rec["ioprio"] = "set-failed(%s)" % (detail or "ionice rc!=0")
        rec["warning"] = (rec["warning"] + "; " if rec["warning"] else "") + (
            "ionice -c3 failed — I/O priority unchanged (#378)")
        _warn_priority("ionice -c3 failed — I/O priority unchanged (#378)")
        return rec
    # Read it BACK through the same probe the receipt uses, so the recorded
    # string is the one a reader will see on the next run.
    rec["ioprio"] = _receipt.read_ioprio() or "set-unverified"
    if rec["ioprio"] != "idle":
        rec["warning"] = (rec["warning"] + "; " if rec["warning"] else "") + (
            "ionice -c3 left I/O class %r, not idle" % rec["ioprio"])
        _warn_priority(rec["warning"])
    if not rec["warning"]:
        # Said once, on stderr, in the same voice as ``pytest-cgroup``'s line: a
        # reader of the console learns the class the run actually took without
        # opening the receipt.
        print("pytest-priority: nice=%s ioprio=%s — battery yields to the "
              "daemon (factory#76, #378)" % (rec["nice"], rec["ioprio"]),
              file=sys.stderr)
    return rec

def record_priority(config) -> None:
    """Merge what ``lower_priority`` SET into the receipt's overrides (#378).

    The receipt already carries ``nice``/``ioprio`` fields, and ``build()``
    applies ``receipt_overrides`` last — so this is where "what we asked for"
    replaces "what the reader happens to see", and where a failed set becomes
    visible as a failure rather than as a clean ``0``.
    """
    rec = getattr(config, "_oc_priority", None)
    run = getattr(config, "_oc_run", None)
    if not rec or run is None or hasattr(config, "workerinput"):
        return                       # controller only, same rule as the receipt
    overrides = run.extra.setdefault("receipt_overrides", {})
    for field in ("nice", "ioprio"):
        if rec.get(field):
            overrides[field] = rec[field]

def record_gate_selection(config) -> None:
    """Record WHAT THE GATE SELECTED into the receipt's two #467 fields.

    A battery's ``pass`` count is a function of (tree, gate base,
    ``OC_GATE_ALL_SLOW``) since #437 made the SLOW tier conditional, and the
    receipt recorded only the tree -- so two receipts at one sha could disagree
    by the size of the conditional tier with nothing to explain the gap.

    COMPUTED HERE, not read from the collecting module. Measured: at
    ``pytest_sessionfinish`` the controller holds ONLY ``conftest`` under
    ``-n 4`` (``test_tool_wrappers`` is in neither ``sys.modules`` nor
    importable by name), and under ``-n 0`` it is the collecting process and
    does hold the real set. Rather than branch on that, both this hook and
    ``test_tool_wrappers`` call the SAME selector
    (``lib/gate_select.select``) over the same inputs -- so the recorded value
    cannot describe a selection other than the one the marks were decided by.
    ``OC_GATE_BASE`` is in the environment and inherited by the controller, so
    the recomputation sees exactly the worker's range.

    NEVER RAISES (a failed determination writes ``null``, never a red run): this
    runs at session finish, after the tests, and a crash here would lose the
    whole receipt. But never silent either -- one stderr line, in the tone of
    the ``[#437] slow tier woken`` print, and from the controller only.
    """
    run = getattr(config, "_oc_run", None)
    if run is None or hasattr(config, "workerinput"):
        return                       # controller only, same rule as the receipt
    try:
        sel = _gate_select.select(REPO_ROOT, tool_path)
        gate_base, slow_awoken = sel.gate_base, sel.slow_awoken
        problem = sel.problem
    except Exception as exc:         # noqa: BLE001 - must not red the run
        gate_base, slow_awoken = None, None
        problem = "selector raised %s: %s" % (type(exc).__name__, exc)
    overrides = run.extra.setdefault("receipt_overrides", {})
    overrides["gate_base"] = gate_base
    overrides["slow_awoken"] = slow_awoken
    if problem:
        # `slow_awoken: null` is a legitimate answer, but a reader who finds it
        # must be able to learn WHY from the console that produced the receipt.
        print("pytest-gate-selection: %s -- recording gate_base=%s "
              "slow_awoken=%s"
              % (problem, gate_base or "null",
                 "null" if slow_awoken is None else ",".join(slow_awoken) or "[]"),
              file=sys.stderr)

# =============================================================================
# Constants
# =============================================================================
PYTEST_DIR = _PYTEST_DIR
REPO_ROOT = PYTEST_DIR.parents[2]          # <repo>/tools/tests/pytest -> <repo>
TOOLS_DIR = REPO_ROOT / "tools"

# THE LOCK PATH IS NOT DERIVED FROM TMPDIR (#171, trap documented at
# ``scratch`` exports a per-run TMPDIR; a lock path derived
# from it would give every lane its OWN lock file while the lanes still share
# one canonical receipt — both would "acquire" and both would write, silently.
# Read ONCE at import time, i.e. before any fixture touches the environment.
BATTERY_LOCK_PATH = os.environ.get("OC_BATTERY_LOCK") or "/tmp/oc-battery.lock"

HOME = Path(os.environ.get("HOME") or "/root")
# The four live-state leaks env_guard exists to block.
LIVE_PROFILE = HOME / ".opencrabs" / "profiles" / "ops" / "opencrabs-dev"
LIVE_FANOUT_LEDGER = LIVE_PROFILE / "events.jsonl"
LIVE_STATE_DIR = LIVE_PROFILE
PROD_REPO = Path("/root/opencrabs")

# Env vars whose value must never resolve inside live state.
LIVE_ENV_VARS = (
    "OC_FANOUT_LEDGER",
    "OC_LEDGER",
    "OC_DEPLOY_STATE_DIR",
    "OC_DEV_STATE",
    "OC_SESSIONS_DB",
    "OC_TOOLS_LOG",
    "OC_NOTIFY_DB",
)

OWNER_MARKER = ".oc-battery-owner"
# The fixed actor oc-ledger:2771-2800 uses. `stamp` REFUSES an anonymous row
# (#19, oc-ledger:1302), so a fixture without one asserts nothing — it gets rc 2
# and the section reports green.
LEDGER_ACTOR = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
# The version the oc-health fixture corpus (#288) declares in its SKILL.md,
# stamps into its ledger and tags in git. ONE value, because check-version
# compares all three and a fixture that disagrees with itself reddens the
# leg for a reason unrelated to the code under test.
HEALTH_FIXTURE_VERSION = "0.0.1"
_SEQ = itertools.count()


class LiveStateLeak(RuntimeError):
    """A test tried to point a tool at real fleet state."""


class Node:
    """A filesystem path that can also carry FACTS about itself.

    ``pathlib.Path`` refuses attribute assignment (no ``__dict__`` slots), and
    every fixture here needs to hang a little context off its path (``.ledger``,
    ``.calls``, ``.owned``). This wraps a ``Path`` and delegates everything else
    to it, so it is usable anywhere a path is: ``str(n)``, ``os.fspath(n)``,
    ``Path(n)``, ``n / "child"``, ``n.is_dir()``.
    """

    __slots__ = ("_p", "__dict__")

    def __init__(self, path, **facts):
        object.__setattr__(self, "_p", Path(path))
        for k, v in facts.items():
            setattr(self, k, v)

    # -- path protocol -------------------------------------------------------
    def __fspath__(self):
        return str(self._p)

    def __str__(self):
        return str(self._p)

    def __repr__(self):
        facts = ", ".join("%s=%r" % (k, v) for k, v in sorted(self.__dict__.items())
                          if not k.startswith("_"))
        return "Node(%r%s)" % (str(self._p), (", " + facts) if facts else "")

    def __truediv__(self, other):
        return self._p / other

    def __eq__(self, other):
        if isinstance(other, Node):
            return self._p == other._p
        if isinstance(other, (str, Path)):
            return self._p == Path(other)
        return NotImplemented

    def __hash__(self):
        return hash(self._p)

    def __getattr__(self, name):
        # Path methods/attributes (is_dir, parent, name, ...) fall through.
        if name == "_p":
            raise AttributeError(name)
        return getattr(object.__getattribute__(self, "_p"), name)

    @property
    def path(self):
        return self._p


# =============================================================================
# helpers
# =============================================================================
def _pid_alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


# The xdist layout nests a worker's root TWO levels deeper than the flat
# ``-n 0`` layout: ``<base>/pytest-NNNN/popen-gwN/oc-batteryN`` against
# ``<base>/oc-batteryN``. A reaper that globs ``oc-battery*`` directly under
# ``base`` sees the flat case and nothing else, so under ``-n 4`` it finds no
# roots and reports a confident zero. Measured 2026-12-07: 18 oc-snap mirrors
# / 154 MiB owned by a dead pid (2079003) sat in
# ``pytest-13452/popen-gw3/oc-battery0`` across five later runs.
#
# Descend ONLY into names this layout actually produces. An unbounded walk is
# not an option here: the box has measured ``/proc/pressure/io avg10=70.74``,
# where a bare ``find /tmp`` did not finish in 178 s.
_ROOT_DESCENT = ("pytest-", "popen-gw")
_ROOT_MAX_DEPTH = 4

def _root_dirs(base: Path) -> list[Path]:
    """Every ``oc-battery*`` directory under ``base``, bounded to 4 levels."""
    found: list[Path] = []
    stack: list[tuple[Path, int]] = [(base, 0)]
    while stack:
        d, depth = stack.pop()
        try:
            with os.scandir(d) as it:
                for e in it:
                    if not e.is_dir(follow_symlinks=False):
                        continue
                    if e.name.startswith("oc-battery"):
                        found.append(Path(e.path))
                    elif depth < _ROOT_MAX_DEPTH and e.name.startswith(_ROOT_DESCENT):
                        stack.append((Path(e.path), depth + 1))
        except OSError:
            continue
    return found

def _reap_snap_mirrors(base: Path) -> int:
    """Remove dead ``oc-snap-*`` tool mirrors under ``base``; return the count.

    WHY THIS IS HERE AT ALL (third recurrence, 2026-12-07)
    -----------------------------------------------------
    Every ``oc-ship``/``oc-gate``/``oc-build`` invocation runs its tools from an
    immutable mirror at ``/tmp/oc-snap-<tool>-<pid>``, copied from ``tools/``.
    Those mirrors are ~7 MB each and NOTHING on the battery path removed them:
    the shell harness did it from an EXIT trap, and that trap died with
    ``tools/tests/run.sh`` when the gate moved to pytest (#53, #52, and the
    v0.4.255 entry before them). Measured on this box before this hook existed:
    **397-414 mirrors holding ~3 GB, on a root filesystem at 90%.**

    ``oc_snap_reap`` already implements the two conditions correctly and
    conservatively — the mirror's name-pid is gone AND no live process names the
    path in its argv — so this is a CALL, not a reimplementation. Re-deriving the
    predicate here would be a second copy that drifts, which is the defect class
    this file has already been burned by twice.

    Age is deliberately not a criterion and must not become one: a live chain
    legitimately holds its mirror for 30+ minutes.

    FAIL-SOFT: a missing lib, a non-zero rc, or an unparseable count returns 0
    and removes nothing. Cleanup must never be able to red a battery run.
    """
    lib = Path(__file__).resolve().parents[2] / "lib" / "oc-snap.sh"
    if not lib.is_file():
        return 0
    try:
        r = subprocess.run(
            ["bash", "-c", '. "$1"; oc_snap_reap "$2"', "oc-snap-reap",
             str(lib), str(base)],
            capture_output=True, text=True, timeout=120,
        )
    except (OSError, subprocess.SubprocessError):
        return 0
    if r.returncode != 0:
        return 0
    try:
        return int((r.stdout or "0").strip() or 0)
    except ValueError:
        return 0

def _reap_dead_roots(base: Path) -> list[Path]:
    """Remove roots whose ``.oc-battery-owner`` pid is dead.

    Match the pid in the marker, never a name-wide pattern:
    ENCODED IN THE MARKER, never ``pgrep -f oc-battery`` (a name-wide pattern
    matches unrelated command lines and this run's own children). A live owner
    pid means the root is in use and is left alone.
    """
    removed: list[Path] = []
    if not base.is_dir():
        return removed
    try:
        entries = _root_dirs(base)
    except OSError:
        return removed
    for d in entries:
        if not d.is_dir() or d.is_symlink():
            continue
        try:
            raw = (d / OWNER_MARKER).read_text().strip()
        except OSError:
            continue                       # no marker: not ours to judge
        try:
            pid = int(raw)
        except ValueError:
            continue
        if pid == os.getpid() or _pid_alive(pid):
            continue
        shutil.rmtree(d, ignore_errors=True)
        removed.append(d)
    return removed


def _live_hits(env: dict) -> list[str]:
    """Return ``NAME=value`` for every env var pointing into live state."""
    hits = []
    live_root = str(LIVE_PROFILE)
    prod = str(PROD_REPO)
    for name in LIVE_ENV_VARS:
        val = env.get(name)
        if not val:
            continue
        if (val == prod or val.startswith(prod + "/")
                or val == live_root or val.startswith(live_root + "/")):
            hits.append("%s=%s" % (name, val))
    return hits


def _git(cwd, *args, check=True):
    """git with the identity pinned via -c (see ``git_repo``)."""
    cmd = [
        "git",
        "-c", "user.name=t",
        "-c", "user.email=t@t",
        "-c", "commit.gpgsign=false",
        "-C", str(cwd),
        *args,
    ]
    return subprocess.run(cmd, capture_output=True, text=True, check=check)

def _law_names():
    """The declared LAW_FILES names, read from the TOOL's own array.

    Deliberately parsed out of ``tools/state/oc-ledger`` at call time rather than
    copied here. A second hardcoded list is the defect this helper exists to
    absorb: the day a law file is added to the array, a copy silently stops
    describing the corpus, and every fixture built from the copy models a state
    the tool would REFUSE — which is exactly how the 2026-12-02 ``editor-ship.md``
    phantom survived three passes.
    """
    src = (TOOLS_DIR / "state" / "oc-ledger").read_text()
    m = re.search(r"^LAW_FILES=\((.*?)^\)", src, re.S | re.M)
    if not m:
        raise AssertionError("conftest: could not parse LAW_FILES out of oc-ledger")
    return m.group(1).split()

def _law_stub(skill_dir):
    """Give a fixture skill dir a WHOLE, valid law corpus.

    2026-12-02: ``law_digest()`` REFUSES (rc 1 -> callers ``die 4``) when
    ``LAW_FILES`` names a file that is absent, instead of hashing the constant
    ``ABSENT``. That refusal is the fix for a silent corpus shrink (#71
    ``war-stories.md``; ``editor-ship.md``), but it means a fixture that models
    only ``SKILL.md`` is, from the tool's side, the PHANTOM state the guard
    exists to catch: every ``sync``/``check-version``/``law-digest`` leg against
    it dies 4.

    So fixtures must carry a VALID corpus, and the refusal keeps its own
    discriminating legs elsewhere (oc-ledger's selftest: a deleted declared name
    must redden rc 4 and name the file). NEVER overwrites — ``SKILL.md`` and
    ``CHANGELOG.md`` are written by the caller with real content, and a stub must
    not clobber them.
    """
    d = Path(skill_dir)
    for name in _law_names():
        f = d / name
        if not f.exists():
            # #351: a declared name may carry a directory (``tools/docs/*.md``),
            # so the parent must exist before the stub is written — otherwise the
            # fixture models an INCOMPLETE corpus and every leg against it dies 4.
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_text("# fixture law: %s\n" % name)

# =============================================================================
# 1. scratch — one root per worker, ownership marker, controller-side reaper
# =============================================================================
@pytest.fixture(scope="session")
def scratch(request, tmp_path_factory):
    """One scratch root per worker; TMPDIR / OC_BATTERY_TEST_TMPDIR / OC_SNAP_ROOT.

    ``tmp_path_factory`` is already per-worker under xdist (each worker gets its
    own basetemp), so ``mktemp`` here yields a per-worker root with no extra
    bookkeeping — and the same call is correct under ``-n 0``.

    OWNERSHIP, NOT POSSESSION (#171). The root is exported, so every child
    inherits it. If a child treated an INHERITED root as its own, its exit path
    would delete the tree its parent and siblings are still filling — that
    happened, and section 10's own capture file vanished mid-section. The marker
    answers the only question that matters: does this directory already belong
    to a live process? Only the process whose pid is IN the marker removes it.
    """
    config = request.config

    # BOTH ROLES SWEEP, and the reason is measured. A controller-only sweep
    # NEVER RUNS in the gate: under ``-n 4`` the controller executes no test, so
    # it never instantiates a session fixture — verified 2026-12-07, ``SETUP
    # scratch`` fires for gw0..gw3 and never for the controller. The original
    # ``if is_controller`` guard therefore disabled the sweep in exactly the
    # configuration the gate uses, and the roots it was written to reclaim
    # accumulated untouched (18 mirrors / 154 MiB, dead pid 2079003).
    #
    # The hook-level sweep in ``pytest_configure`` is the one that covers the
    # gate; this one covers ``-n 0`` and re-checks after workers have started.
    #
    # The cost is bounded and the DECISION is not the caller's: the walk descends
    # only into ``pytest-*``/``popen-gw*`` (see ``_root_dirs``), and a root is
    # removed only when the pid IN ITS MARKER is dead. N workers scanning the
    # same directory is safe — a live root is spared by every one of them, and a
    # dead one is removed idempotently (``ignore_errors=True``).
    _reap_dead_roots(tmp_path_factory.getbasetemp().parent)
    _reap_dead_roots(Path(os.environ.get("TMPDIR") or "/tmp"))

    root = Path(tmp_path_factory.mktemp("oc-battery"))
    (root / "oc-snap").mkdir(parents=True, exist_ok=True)
    (root / "fanout").mkdir(parents=True, exist_ok=True)

    marker = root / OWNER_MARKER
    try:
        prev = marker.read_text().strip()
    except OSError:
        prev = ""
    try:
        prev_pid = int(prev)
    except ValueError:
        prev_pid = None
    # Claim only an unclaimed / stale / re-entered root; a LIVE foreign owner
    # means we inherited it and must never delete it.
    owned = (prev_pid is None or prev_pid == os.getpid()
             or not _pid_alive(prev_pid))
    if owned:
        marker.write_text("%d\n" % os.getpid())

    mp = pytest.MonkeyPatch()
    request.addfinalizer(mp.undo)
    # TMPDIR redirects every bare `mktemp` in a child; OC_SNAP_ROOT redirects
    # oc_snap_guard's mirrors (tools/lib/oc-snap.sh:31,212 read the same var).
    mp.setenv("TMPDIR", str(root))
    mp.setenv("OC_BATTERY_TEST_TMPDIR", str(root))
    mp.setenv("OC_SNAP_ROOT", str(root / "oc-snap"))
    # Stable and TMPDIR-INDEPENDENT: children must inherit the ONE shared lock.
    mp.setenv("OC_BATTERY_LOCK", BATTERY_LOCK_PATH)

    def _cleanup():
        # Never delete a tree whose marker names another live process.
        if not owned:
            return
        try:
            if marker.read_text().strip() != str(os.getpid()):
                return
        except OSError:
            return
        shutil.rmtree(root, ignore_errors=True)

    request.addfinalizer(_cleanup)
    return Node(root,
                worker=os.environ.get("PYTEST_XDIST_WORKER", "ctrl"),
                owned=owned)


# =============================================================================
# 2. state_dir — OC_DEPLOY_STATE_DIR pointing into scratch
# =============================================================================
@pytest.fixture
def state_dir(scratch, monkeypatch):
    """A fresh ``OC_DEPLOY_STATE_DIR`` per test, inside this worker's scratch.

    Replaces 21 hand-set sites. Function-scoped on purpose: these tools write
    journals, receipts and lock files into the state dir, so a shared one leaks
    verdicts between tests.
    """
    d = scratch.path / "state" / ("t%d-%d" % (next(_SEQ), os.getpid()))
    d.mkdir(parents=True, exist_ok=True)
    monkeypatch.setenv("OC_DEPLOY_STATE_DIR", str(d))
    return d


# =============================================================================
# 3. env_guard — autouse; blocks the four live-state leaks, restores PATH/HOME
# =============================================================================
_UNSET = object()

# --- oc-health's fixture corpus (factory #288) --------------------------------
# ``oc-health`` resolves SIX of its own inputs to LIVE state, and not one of them
# was in ``live_state_redirects``:
#
#   OC_HEALTH_FORK          $HOME/opencrabs           the real checkout
#   OC_HEALTH_SKILL_DIR     this repo                 the real skill checkout
#   OC_HEALTH_WT_PATTERNS   /root/oc-work/* ...       every worktree on the box
#   OC_HEALTH_STATE         the live profile dir      AND THE TOOL WRITES THERE
#   OC_HEALTH_DETACHED_DIR  the live detached corpus  ~19,651 files
#   OC_HEALTH_TMP_GLOB      /tmp/oc-*                 the whole host's scratch
#
# So a leg that ran the tool bare measured the BOX, not the code. Measured
# 2026-12-01, one leg, same binary, rotation pinned to each class in turn:
# filesystem 25.3 s, runtime_procs 183.3 s, persistence 31.7 s, git_vcs 13.2 s,
# logs 12.0 s, issue_portfolio 3.3 s, fleet_lanes 0.8 s, schedulers 0.5 s. The
# spread IS the defect: check 18 runs one ``git status --porcelain`` per
# REGISTERED worktree (95 in the fork + 45 in the skill checkout today), so the
# leg's runtime was a function of what happened to be on disk, and ``battery-
# last.json`` recorded 38.6 s for it on a class that happened to be cheap. A
# busier box reddens the 600 s bound with no defect present.
#
# The tool's OWN selftest has always pinned these (tools/state/oc-health:341,
# :678). The battery did not. That is the hole, and it is closed HERE rather
# than at the call site so the next ported section inherits it.
#
# MATERIALISED, not merely named — the docstring of ``live_state_redirects``
# states the reason and it applies verbatim: ``oc-health`` counts a path it
# cannot measure as a MEASUREMENT FAILURE (rc 3), so a redirect to a directory
# nobody created turns a green leg red for a reason unrelated to the code under
# test. This builds a real corpus: two git repos with commits, a LINKED
# worktree, a parseable ledger, a schedulers DB and a well-formed tools.log.
def health_corpus(root, name="default", dirty=False, materialise=True):
    """Materialise a corpus ``oc-health`` can measure with no live input.

    ``materialise=False`` builds only the DIRECTORY skeleton and returns, and
    that is not a micro-optimisation — it is what keeps this helper legal on the
    GUARD path. ``live_state_redirects`` is applied by BOTH autouse guards, so
    everything here runs on EVERY TEST IN THE SUITE, and the full corpus shells
    out to ``git`` and to ``tools/lib/oc_sqlite``. Measured 2026-12-01: with the
    full build on that path, ``harness/test_receipt_selection.py`` went red —
    it copies ``conftest.py`` into a throwaway tree that carries no
    ``tools/lib/``, so ``oc_sqlite`` was a FileNotFoundError at fixture setup and
    TWO tests failed for a reason that has nothing to do with receipts. A
    redirect helper that every test depends on must not depend on the tooling it
    is redirecting FOR.

    A skeleton is the right shape for the guards anyway: their contract is that
    nothing resolves into live state, and empty directories satisfy it. The legs
    that actually DRIVE ``oc-health`` ask for the real corpus via
    ``health_env``, which passes ``materialise=True``.

    Returns the corpus root. Layout: ``state/`` (ledger, tools.log, rotation),
    ``fork/`` (the repo the census walks), ``skill/`` (check 6's subject),
    ``wt/`` (its linked worktrees), ``db.sqlite``, ``logs/``, ``detached/``,
    ``tmp{,,2,3}/``.

    ``dirty=True`` adds a SECOND linked worktree whose tracked file is deleted
    and left UNSTAGED (porcelain `` D``) — the exact state check 18 exists to
    report. That is what keeps the leg able to go RED: a corpus that can only
    ever be clean would make the leg fast and vacuous, which is the failure mode
    this whole factory exists to prevent.

    CACHED on a marker file: ``live_state_redirects`` is applied by BOTH guards
    (module- and function-scoped), so it runs twice per test. A git build on that
    path would cost more than the leg it is speeding up.
    """
    base = Path(root) / "health" / name
    if (base / ".built").is_file():
        return base

    for sub in ("state", "logs", "detached", "tmp", "tmp2", "tmp3", "wt", "homes"):
        (base / sub).mkdir(parents=True, exist_ok=True)
    # CLASS 9 probe_homes (oc-health, #361): the tool reads the PROFILE REGISTRY
    # to decide what the daemon adopts, and an unreadable registry is a
    # MEASUREMENT FAILURE (rc 3), not a clean sweep. A corpus that names no
    # registry at all would therefore redden every leg that drives oc-health for
    # a reason unrelated to the code under test, and a corpus that inherited the
    # LIVE registry would report this box's own orphan profiles as findings.
    # An EMPTY registry with an EMPTY homes/ dir is clean BY CONSTRUCTION: zero
    # registered profiles, zero homes on disk, nothing adopted, nothing to say.
    # Written on the GUARD path too — it is one `touch`, no subprocess, so it
    # costs the guards nothing and keeps them from resolving into live state.
    (base / "profiles.toml").write_text(
        "# fixture registry: intentionally EMPTY (class 9 probe_homes)\n")
    if not materialise:
        return base

    # FORK and SKILL_DIR: both must be real checkouts. SKILL_DIR also needs an
    # ``origin/main`` ref (else check 6 reports a divergence that has nothing to
    # do with the code under test) and a ``v<version>`` TAG, because
    # ``oc-ledger check-version`` reads the tag as the artifact that makes a
    # version real (#221) and reports HALF-LANDED-BUMP when it is missing.
    fork, skill = base / "fork", base / "skill"
    for repo in (fork, skill):
        repo.mkdir(parents=True, exist_ok=True)
        _git(repo, "init", "-q", "-b", "main")
        (repo / "base.txt").write_text("base\n")
    (skill / "SKILL.md").write_text("name: fixture\nversion: %s\n---\n# fixture\n"
                                    % HEALTH_FIXTURE_VERSION)
    # 2026-12-02: check 6 (git_vcs) drives ``check-version``, which dies 4 on a
    # corpus missing a declared law name. A stub corpus is the right shape here:
    # these legs measure oc-health's ROUTING, not the law's content.
    _law_stub(skill)
    for repo in (fork, skill):
        _git(repo, "add", "-A")
        _git(repo, "commit", "-q", "-m", "base")
    _git(skill, "update-ref", "refs/remotes/origin/main", "HEAD")
    _git(skill, "tag", "v" + HEALTH_FIXTURE_VERSION)

    # One CLEAN linked worktree, always.
    _git(fork, "worktree", "add", "-q", str(base / "wt" / "clean"), "-b", "wt-clean")
    if dirty:
        dw = base / "wt" / "dirty"
        _git(fork, "worktree", "add", "-q", str(dw), "-b", "wt-dirty")
        # `` D`` (unstaged), never ``D ``: the staged form is a DELIBERATE
        # removal and check 18 must not flag it.
        (dw / "base.txt").unlink()

    # The schedulers class counts a MISSING DB as a measurement failure
    # (oc-health:1739 ``else FAILED=$((FAILED + 1))``), so the corpus carries a
    # real one, built through the sanctioned reader (#371: never the sqlite3
    # CLI). Rows are ENABLED and carry no telegram route — the quiet side of
    # both cron checks, so the class has something to read and nothing to say.
    db = base / "db.sqlite"
    subprocess.run([str(TOOLS_DIR / "lib" / "oc_sqlite"), str(db),
                    "CREATE TABLE cron_jobs (name TEXT, enabled INTEGER, "
                    "deliver_to TEXT, prompt TEXT);"], check=True)
    subprocess.run([str(TOOLS_DIR / "lib" / "oc_sqlite"), str(db),
                    "INSERT INTO cron_jobs VALUES "
                    "('oc-roster-detached-sweep',1,'','silent');"], check=True)

    # A VALID ledger, so persistence's syntax check, fleet_lanes' roster read and
    # git_vcs' ``check-version`` have a SUBJECT instead of silently skipping — a
    # class that skips asserts nothing, and its clean line reads the same as a
    # pass. Both files are needed and both are consistent with the fixture
    # SKILL.md: the events row satisfies JSONL-mode's ``tail -n1 | jq`` gate, and
    # workers.json carries the three version fields check-version compares.
    # ``last_acked`` is null, which check-version treats as "no claim" rather
    # than "behind", so it cannot fire LANE-LEVEL drift.
    (base / "state" / "events.jsonl").write_text(
        '{"n":1,"t":"2026-01-01T00:00:00Z","by":"seed","kind":"note",'
        '"what":"seed"}\n')
    (base / "state" / "workers.json").write_text(json.dumps({
        "workers": [{"uuid": LEDGER_ACTOR, "role": "tester", "topic_id": 1,
                     "feature": "-", "confirmed": True, "last_acked": None,
                     "notes": [], "events": []}],
        "current_skill_version": HEALTH_FIXTURE_VERSION,
        "meta": {"current_skill_version": HEALTH_FIXTURE_VERSION,
                 "skill_version": HEALTH_FIXTURE_VERSION},
        "updated_at": "2026-01-01T00:00:00Z",
    }) + "\n")
    (base / "state" / "workers-ledger.json").write_text(_LEDGER_JSON)
    # A well-formed tools.log, for the same reason: the logs class's ABSENT
    # branch is also a clean line, so a corpus without one would exercise no
    # parsing at all.
    (base / "state" / "tools.log").write_text(
        '{"ts":"2026-01-01T00:00:00Z","tool":"oc-demo","args":"",'
        '"exit":0,"secs":0.1,"extra":{}}\n')
    # A state-gc receipt, for the J-F4 backstop arm (#361) — and for the same
    # reason as tools.log above: the arm's ABSENT branch is a clean line too, so
    # a corpus without one would exercise no parsing at all. The timestamp is
    # written as NOW rather than a fixed literal because the arm measures
    # CADENCE: a hardcoded 2026-01-01 receipt would age past the 48 h threshold
    # and turn every clean-corpus leg red on the calendar, not on a code change.
    # The CONSEQUENCE half needs no fixture: ``state/`` here is not a git repo,
    # so ``git count-objects`` has no subject and the arm skips it.
    (base / "state" / "state-gc.log").write_text(
        time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()) +
        " state-gc ok (12s, reclaimed 71 MiB, loose 74000 -> 0 KiB / "
        "210 -> 0 objs; trigger: loose 74000 KiB >= 64 MiB)\n")

    (base / ".built").write_text("")
    return base


def health_redirects(root, name="default", dirty=False, materialise=False):
    """The ``OC_HEALTH_*`` sinks, pointed at a corpus under ``root``.

    ``materialise`` defaults to FALSE, and the default is the safe one because
    this function runs on the GUARD path (see ``health_corpus``): the guards need
    the sinks pointed somewhere that is not live state, not a corpus a tool can
    measure. ``health_env`` — which only the ``oc-health`` legs call — passes
    True and gets the full build.

    Pinning ``OC_HEALTH_STATE`` is what closes the WRITE half of the leak: the
    tool derives ``SIDE_WIDE``, ``LOGF`` and ``ROTATION_FILE`` from it
    (oc-health:42, :80, :85), so leaving it live let the battery advance the
    REAL rotation pointer — measured 2026-12-01, the live
    ``health-rotation.json`` mtime moved to the second the leg ran, and it
    landed on a different class every time, which is the other half of why the
    leg's duration was not reproducible.
    """
    base = health_corpus(root, name=name, dirty=dirty, materialise=materialise)
    return {
        "OC_HEALTH_STATE": str(base / "state"),
        "OC_HEALTH_FORK": str(base / "fork"),
        "OC_HEALTH_SKILL_DIR": str(base / "skill"),
        "OC_HEALTH_WT_PATTERNS": str(base / "wt" / "*"),
        # NO OC_HEALTH_SIDE_WIDE. It is DERIVED (oc-health:50,
        # ``${OC_HEALTH_SIDE_WIDE:-$(dirname "$STATE")}``), so pinning STATE
        # already pins it to the corpus root — and pinning it as well OVERRIDES
        # the derivation for every child, including the tool's own selftest,
        # whose ``wide-root-is-fixture-scoped`` case asserts that the walk root
        # is ITS fixture (oc-health:509). Measured: that case went red with this
        # key present and green without it. A redirect that reaches a tool's
        # selftest is not a redirect, it is a collision.
        "OC_HEALTH_DB": str(base / "db.sqlite"),
        "OC_HEALTH_LOG": str(base / "state" / "tools.log"),
        "OC_HEALTH_DAEMON_LOG_DIR": str(base / "logs"),
        "OC_HEALTH_DETACHED_DIR": str(base / "detached"),
        "OC_HEALTH_TMP_GLOB": str(base / "tmp" / "oc-*"),
        "OC_HEALTH_TMP2_GLOB": str(base / "tmp2" / "tmp.*"),
        "OC_HEALTH_TMP3_GLOB": str(base / "tmp3" / "tmp.*"),
        "OC_HEALTH_ROTATION_FILE": str(base / "state" / "health-rotation.json"),
        # CLASS 9 probe_homes (#361). The tool resolves these to
        # ``${OC_HEALTH_PROFILES_TOML:-$HOME/.opencrabs/profiles.toml}`` and
        # ``${OC_HEALTH_HOMES_DIR:-$HOME/.opencrabs/profiles}``, so WITHOUT them
        # the clean-corpus leg measured the LIVE registry: measured 2026-12-14,
        # a hermetic leg read the box's own ``oc348probe`` entry (registered,
        # zero enabled crons) and reported ``probe-home-orphan`` — rc 1 on a
        # corpus whose whole contract is that it is CLEAN. Pinning them to the
        # corpus (an empty registry, an empty homes/) is what makes class 9
        # hermetic; the tool's own ``--selftest`` still overrides both with its
        # per-case fixtures, so no coverage moves.
        "OC_HEALTH_PROFILES_TOML": str(base / "profiles.toml"),
        "OC_HEALTH_HOMES_DIR": str(base / "homes"),
        # The disk check reads the LIVE HOST (``df -P /``), so without this the
        # clean arm's rc is a function of how full the box happens to be: at
        # >= 85 % the tool emits ``disk-high``, which is a FINDING, which is
        # rc 1. Measured 2026-12-01, the root fs sat at 83 % — two points of
        # headroom between a green gate and a red one with no code change. This
        # is not hypothetical: on 2026-09-12 the same read reddened four
        # assertions in the tool's own selftest (oc-health:987 records it), and
        # the hook exists there for exactly this reason. 10 % is the tool's own
        # selftest default (oc-health:343), and the branch logic is unchanged —
        # the selftest still exercises the 85 and 89 thresholds in both
        # directions, so pinning the hook here removes no coverage.
        "OC_HEALTH_DISK_PCT": "10",
        # #445: the disposable sweep's walk roots. The tool DEFAULTS them to
        # ``$STATE:$SKILL_CHECK`` — and SKILL_CHECK is this repo, so an
        # unredirected --disposable leg would walk the whole worktree. Pinned to
        # the corpus here (both dirs exist in the skeleton). The tool's own
        # selftest sets it per-arm too, so nothing is collided with.
        "OC_HEALTH_DISPOSABLE_ROOTS": str(base / "state") + ":" + str(base / "skill"),
    }


def health_env(root, name="default", dirty=False):
    """``health_redirects`` plus the two oc-ledger seams check 7 needs.

    Deliberately NOT part of ``health_redirects``: ``OC_LEDGER`` and
    ``OC_SKILL_DIR`` are read by oc-ledger, oc-drift-check and a dozen legs that
    pin them per test, so forcing them on every test in the suite would move
    state under legs that never asked for it. They are already covered by
    ``LIVE_ENV_VARS`` as things that must never resolve into the live profile;
    redirecting them for oc-health is the HEALTH leg's business.

    Why they are needed at all: check 7 shells out to ``oc-ledger
    check-version``, whose LEDGER precedence is OC_LEDGER > OC_DEPLOY_STATE_DIR >
    the live profile and whose SKILL_DIR is OC_SKILL_DIR (oc-ledger:210, :276).
    With only ``OC_DEV_STATE`` redirected (an EMPTY events.jsonl), ledger_ok
    fails and check 7 reports ``version-unreadable`` — a FINDING, so rc 1, for a
    reason unrelated to the code under test. The corpus's SKILL.md, ledger and
    ``v0.0.1`` tag agree by construction (HEALTH_FIXTURE_VERSION), so with both
    seams pointed at it check 7 reports ``ok: all fields agree at 0.0.1`` and the
    clean arm is genuinely clean.
    """
    env = health_redirects(root, name=name, dirty=dirty, materialise=True)
    base = Path(env["OC_HEALTH_STATE"]).parent
    env["OC_LEDGER"] = str(base / "state" / "events.jsonl")
    env["OC_SKILL_DIR"] = str(base / "skill")
    return env


def live_state_redirects(root: Path) -> dict:
    """The ONE list of live-state sinks and their scratch replacements.

    Both guards below apply exactly this dict, so a new sink is added here and
    nowhere else. Before this helper existed the list was inline in
    ``env_guard``, which meant the module-scoped twin could not reuse it — and a
    module-scoped fixture that spawns a process ran with the inherited LIVE
    state, a hole ``env_guard`` structurally could not reach (pytest-canon
    audit, 2026-11-30: ``help_runs`` in test_rc_help.py).

    Both paths are MATERIALISED, not merely named: a tool that resolves its
    ledger to ``$OC_DEV_STATE/events.jsonl`` dies rc 3 on a directory with no
    such file, and a redirect to a path nobody created turns a green leg red
    for a reason unrelated to the code under test.
    """
    fanout_ledger = root / "fanout" / "events.jsonl"
    fanout_ledger.parent.mkdir(parents=True, exist_ok=True)
    fanout_ledger.touch()
    dev_state = root / "dev-state"
    dev_state.mkdir(parents=True, exist_ok=True)
    (dev_state / "events.jsonl").touch()
    return {
        "OC_FANOUT_LEDGER": str(fanout_ledger),
        # Defence in depth: OC_DEV_STATE is the directory the profile-derived
        # defaults fall back to (tools/lib/oc-log.sh:oc_ledger_path).
        "OC_DEV_STATE": str(dev_state),
        "OC_BATTERY_LOCK": str(BATTERY_LOCK_PATH),
        # The battery stays silent in the unified tools log.
        "OC_TOOLS_NOLOG": "1",
        # OPENCRABS_SESSION_ID is inherited from the lane that launched pytest
        # and oc-ledger's derive_by reads it when OC_ACTOR is empty
        # (oc-ledger:1060), so leaving it would attribute fixture rows to the
        # REAL lane. Pin both.
        "OC_ACTOR": LEDGER_ACTOR,
        "OPENCRABS_SESSION_ID": LEDGER_ACTOR,
        # #753: every selftest is BOUNDED. 1800 s is the battery default and
        # cannot red a slow-but-legitimate selftest (longest measured section:
        # 296.5 s).
        "OC_SELFTEST_TIMEOUT": os.environ.get("OC_SELFTEST_TIMEOUT", "1800"),
        # oc-health (#288): the sinks it resolves on its own. They belong in
        # THIS dict and nowhere else — the two guards below apply it, so NO leg
        # in the suite can reach live state through them by forgetting to opt
        # out, which is the property that makes the next ported section hermetic
        # by default rather than by remembering.
        #
        # ``materialise`` is LEFT AT ITS DEFAULT (False) here, and that is the
        # load-bearing part: this dict runs on every test, so the corpus it names
        # is an empty SKELETON. The legs that actually drive ``oc-health`` get
        # the materialised one from ``health_env``, which passes True. Building
        # the real corpus on this path was measured and reverted — it shells out
        # to ``git`` and ``oc_sqlite``, and the receipt sandbox has neither.
        **health_redirects(root),
    }

@pytest.fixture(scope="module", autouse=True)
def module_env_guard(scratch):
    """Module-scope twin of ``env_guard``: pins the SAME sinks, one scope up.

    pytest builds a module-scoped fixture BEFORE any function-scoped one, so a
    module-scoped fixture that spawns a process (``test_rc_help.py``'s
    ``help_runs``, one invocation per tool) ran with whatever live state the
    launching lane had exported, and ``env_guard`` — function-scoped, hence not
    yet instantiated — could never reach it. The failure mode was the guard
    blaming itself: ``LiveStateLeak: ... env_guard should have redirected
    these``, about a redirect it structurally could not perform.

    A MODULE-scoped state dir, not the function-scoped ``state_dir``: these tools
    write journals, receipts and lock files, so sharing one across the whole
    session would leak verdicts between modules. Per-module is the coarsest
    granularity that still isolates.
    """
    redirects = live_state_redirects(scratch.path)
    sd = scratch.path / "state-module" / ("m%d" % next(_SEQ))
    sd.mkdir(parents=True, exist_ok=True)
    redirects["OC_DEPLOY_STATE_DIR"] = str(sd)

    saved = {}
    for k, v in redirects.items():
        saved[k] = os.environ.get(k, _UNSET)
        os.environ[k] = v

    hits = _live_hits(os.environ)
    if hits:                                  # pragma: no cover - misconfiguration
        for k, prev in saved.items():
            if prev is _UNSET:
                os.environ.pop(k, None)
            else:
                os.environ[k] = prev
        pytest.fail("module_env_guard: live state reachable at setup: %s"
                    % ", ".join(hits))

    yield

    for k, prev in saved.items():
        if prev is _UNSET:
            os.environ.pop(k, None)
        else:
            os.environ[k] = prev

@pytest.fixture(autouse=True)
def env_guard(scratch, state_dir, monkeypatch):
    """Block the four ways a leg could reach live state.

    * ``OC_FANOUT_LEDGER`` defaults to the LIVE fleet ledger
      (``$HOME/.opencrabs/profiles/ops/opencrabs-dev/events.jsonl``) — a fanout
      leg that inherited it would write the real ledger.
    * ``--repo /root/opencrabs`` reads the production checkout. An argument
      cannot be blocked by an env var, so ``run_tool`` refuses it (see
      ``_assert_no_live_state``).
    * ``OC_DEPLOY_STATE_DIR`` defaults to the real profile — pinned by
      ``state_dir``.
    * ``PATH`` accumulation, where a later test inherits an earlier test's stub
      dirs. PATH and HOME are snapshotted here and restored after every test.
    """
    base_path = os.environ.get("PATH", "")
    base_home = os.environ.get("HOME", "")

    # Live-state sinks, redirected into this worker's scratch. ONE list, shared
    # with ``module_env_guard`` above — a sink added to only one of the two
    # guards is the exact hole this pair exists to close.
    for k, v in live_state_redirects(scratch.path).items():
        monkeypatch.setenv(k, v)

    hits = _live_hits(os.environ)
    if hits:                                  # pragma: no cover - misconfiguration
        pytest.fail("env_guard: live state reachable at setup: %s" % ", ".join(hits))

    yield

    # Restore PATH/HOME even when a test mutated os.environ directly (monkeypatch
    # only undoes ITS OWN writes). This is the fix for the 4x-prepend leak.
    #
    # OC_PYTEST_NO_ENV_RESTORE=1 disables it, and exists ONLY so the restore can
    # be proven to be doing something: a leg that cannot fail is decoration
    # (the battery's NEGATIVE CONTROL idiom). Never set it in a real run.
    if os.environ.get("OC_PYTEST_NO_ENV_RESTORE") == "1":
        return
    if os.environ.get("PATH", "") != base_path:
        os.environ["PATH"] = base_path
    if os.environ.get("HOME", "") != base_home:
        os.environ["HOME"] = base_home


# =============================================================================
# 4. ledger_sandbox — recipe copied VERBATIM from tools/state/oc-ledger:2771-2800
# =============================================================================
# The fixture ledger payload is byte-identical to the heredoc at
# oc-ledger:2786-2789 (two lines; the second starts with a single space).
_LEDGER_JSON = (
    '{"current_skill_version":"0.4.1","meta":{"skill_version":"0.4.1",'
    '"current_skill_version":"0.4.1"},\n'
    ' "updated_at":"2026-01-01T00:00:00Z","workers":[{"uuid":'
    '"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee","role":"tester","topic_id":1,'
    '"feature":"-","confirmed":true,"last_acked":null,"notes":[],"events":[]}],'
    '"events":[]}\n'
)


@pytest.fixture
def ledger_sandbox(scratch, env_guard, monkeypatch):
    """A throwaway ledger + skill dir + repos, exactly as oc-ledger's selftest does.

    Verbatim from ``tools/state/oc-ledger:2771-2800`` — it is already correct and
    the tool's own 418-case selftest proves it, so this is a copy, not a design.

    Two details are load-bearing rather than cosmetic:

    * ``OC_ACTOR`` is a FIXED uuid because ``stamp`` REFUSES an anonymous row
      (#19, oc-ledger:1302) — a fixture without an actor asserts nothing, it
      just gets rc 2 while the section reports green.
    * ``tools/tests/.keep`` keeps ``tools/`` TRACKED (v0.4.157): an entirely
      untracked directory collapses to ``?? tools/`` in porcelain and the
      stray-guard reads that as another lane's dirty work.

    The fast-contention vars make the lock/push/git-tail paths fail in ~1 s
    instead of waiting out their production budgets under a test.
    """
    t = scratch.path / "ledger" / ("L%d" % next(_SEQ))
    state = t / "state"
    skill = t / "skill"
    (skill / "tools" / "tests").mkdir(parents=True, exist_ok=True)
    state.mkdir(parents=True, exist_ok=True)

    (state / "workers-ledger.json").write_text(_LEDGER_JSON)
    (skill / "SKILL.md").write_text("name: fixture\nversion: 0.4.2\n---\n# fixture\n")
    (skill / "CHANGELOG.md").write_text("# fixture changelog\n")
    # 2026-12-02: a WHOLE law corpus, or law_digest refuses rc 1 -> sync/
    # check-version die 4. The fixture models a publishable skill tree, and a
    # publishable tree by definition has every declared law file present.
    _law_stub(skill)
    (skill / "tools" / "tests" / ".keep").write_text("")

    for repo in (state, skill):
        _git(repo, "init", "-q")
        _git(repo, "add", "-A")
        _git(repo, "commit", "-q", "-m", "base")

    monkeypatch.setenv("OC_LEDGER", str(state / "workers-ledger.json"))
    monkeypatch.setenv("OC_SKILL_DIR", str(skill))
    monkeypatch.setenv("OC_DEPLOY_STATE_DIR", str(state))
    monkeypatch.setenv("OC_ACTOR", LEDGER_ACTOR)
    # Selftest/battery fixtures disable the ship audit chain (oc-ledger:6198).
    monkeypatch.setenv("OC_SHIP_AUDIT_CHAIN", "0")
    # Fast contention: fail in ~1 s, never wait out the production budgets.
    monkeypatch.setenv("OC_LEDGER_LOCK_WAIT", "1")
    monkeypatch.setenv("OC_LEDGER_PUSH_TIMEOUT", "1")
    monkeypatch.setenv("OC_LEDGER_PUSH_MIN", "1")
    monkeypatch.setenv("OC_LEDGER_GIT_TAIL_WAIT", "20")

    return Node(t,
                state=state,
                skill=skill,
                ledger=state / "workers-ledger.json")


# =============================================================================
# 5. git_repo — identity pinned via -c, never the container's global config
# =============================================================================
@pytest.fixture
def git_repo(scratch, monkeypatch):
    """Factory: ``git_repo()`` -> an initialised repo with a base commit.

    Identity is pinned with ``-c user.name/-c user.email`` on init and on every
    commit helper (``_git``), AND written to the repo-local config so a tool
    that commits on its own inherits it. Four repos in the battery today only
    work because this container happens to carry a global git identity — on a
    box without one they fail with "Author identity unknown", which reads as a
    broken tool rather than as a fixture defect.

    EVERY CALL GETS A FRESH DIRECTORY (#pytest-canon-audit, 2026-11-30). The
    root is ``scratch``, which is SESSION-scoped and shared by every test in the
    worker, so a fixed ``name`` used to mean a fixed path: the second call
    re-entered a tree that already carried the first call's commits, and
    ``git init`` in a populated tree silently succeeds. The corpus paid for that
    in workarounds (``test_fanout.py`` passed no name at all; ``test_gate_identity.py``
    minted a uuid tag by hand), and it is invisible under ``-n 0`` because a
    single process happens to run the colliding tests in a forgiving order.

    ``name`` is therefore a LABEL, never a key: it prefixes the directory for a
    readable failure path and a per-call sequence token makes the path unique.
    A factory that hands back a used tree is not a factory.
    """
    def _make(name=None, bare=False, branch="main", files=None):
        label = name if name else "r"
        path = scratch.path / "git" / ("%s-%d" % (label, next(_SEQ)))
        path.mkdir(parents=True, exist_ok=True)
        init = ["init", "-q", "-b", branch]
        if bare:
            init.append("--bare")
        _git(path, *init)
        _git(path, "config", "user.email", "t@t")
        _git(path, "config", "user.name", "t")
        _git(path, "config", "commit.gpgsign", "false")
        if not bare:
            for fn, body in (files or {"base.txt": "base\n"}).items():
                (path / fn).write_text(body)
            _git(path, "add", "-A")
            _git(path, "commit", "-q", "-m", "base")
        return Node(path, git=lambda *a, **k: _git(path, *a, **k))

    return _make


# =============================================================================
# 6. run_tool / run_selftest — process-GROUP kill, timeout REQUIRED
# =============================================================================
class Result:
    """Small result object: ``.rc .out .err .duration_ms`` (+ ``.timed_out``)."""

    __slots__ = ("rc", "out", "err", "duration_ms", "timed_out", "cmd",
                 "cached")

    def __init__(self, rc, out, err, duration_ms, timed_out, cmd,
                 cached=False):
        self.rc = rc
        self.out = out
        self.err = err
        self.duration_ms = duration_ms
        self.timed_out = timed_out
        self.cmd = cmd
        # True only when a cache HIT produced this Result, i.e. no subprocess
        # ran. Always False for a real run, so `assert not res.cached` is the
        # "this leg actually executed" assertion the cache tests use.
        self.cached = cached

    @property
    def combined(self):
        return self.out + self.err

    def __repr__(self):
        return "<Result rc=%s %.1fms%s>" % (
            self.rc, self.duration_ms, " TIMEOUT" if self.timed_out else "")


def _assert_no_live_state(cmd: list[str], env: dict, allow_live_state: bool):
    """Refuse a launch that would reach real fleet state.

    ``--repo /root/opencrabs`` is the leak an env var cannot block (
    :1974): the argument is spelled at the call site, so the check has to sit on
    the launch path. Everything else is caught by value, because the live
    profile path is what the tools fall back to when nothing is exported.
    """
    if allow_live_state:
        return
    prod = str(PROD_REPO)
    for arg in cmd:
        s = str(arg)
        if s == prod or s.startswith(prod + "/"):
            raise LiveStateLeak(
                "run_tool: argument reaches the PRODUCTION checkout (%s). Pass a "
                "fixture repo, or pass allow_live_state=True if the leg genuinely "
                "means to read the real store." % s)
    hits = _live_hits(env)
    if hits:
        raise LiveStateLeak(
            "run_tool: live fleet state reachable: %s. env_guard should have "
            "redirected these; if a test set them on purpose, pass "
            "allow_live_state=True." % ", ".join(hits))


def _run(cmd, *, timeout, cwd=None, env=None, allow_live_state=False,
         stdin_data=None):
    """Run ``cmd`` with a HARD bound, killing the whole PROCESS GROUP on expiry.

    ``subprocess.run(timeout=)`` signals only the direct child, so a selftest's
    grandchildren survive their parent and keep burning the box: a detached
    ``oc-harvest-sweep --selftest`` spins for hours at a third of a core each
    with nothing to reap it. ``timeout --kill-after`` does kill the group;
    ``start_new_session=True`` + ``os.killpg`` reproduces that.
    ``timeout`` has NO default on purpose: a bound that can be omitted is a
    bound that will be omitted, and the #753 hang is then unreproducible.
    """
    if isinstance(cmd, str):
        cmd = shlex.split(cmd)
    cmd = [str(c) for c in cmd]

    full_env = dict(os.environ)
    if env:
        # ONE-IDENTITY DISCIPLINE (2026-12-12). A fixture that names an actor
        # means THAT actor; under A1b the ambient outranks OC_ACTOR, so an
        # inherited $OPENCRABS_SESSION_ID from the launching lane would silently
        # win and the fixture would stamp rows as the REAL lane. Supplying one
        # of the pair therefore CLEARS the other, unless the caller supplied
        # both (the explicit both-identities case, cf. test_ledger_edge.py).
        for k, other in (("OC_ACTOR", "OPENCRABS_SESSION_ID"),
                         ("OPENCRABS_SESSION_ID", "OC_ACTOR")):
            if k in env and other not in env:
                full_env.pop(other, None)
        full_env.update({k: str(v) for k, v in env.items()})
    _assert_no_live_state(cmd, full_env, allow_live_state)

    t0 = time.monotonic()
    p = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        stdin=subprocess.PIPE if stdin_data is not None else subprocess.DEVNULL,
        cwd=str(cwd) if cwd else None,
        env=full_env,
        start_new_session=True,     # own process group => killpg reaches all of it
    )
    timed_out = False
    try:
        out, err = p.communicate(
            input=stdin_data.encode() if isinstance(stdin_data, str) else stdin_data,
            timeout=timeout)
    except subprocess.TimeoutExpired:
        timed_out = True
        # SIGKILL the GROUP. SIGTERM alone is not enough: the #753 class is a
        # selftest that ignores TERM, which is exactly why the battery uses
        # --kill-after.
        try:
            os.killpg(os.getpgid(p.pid), signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass
        try:
            p.kill()
        except ProcessLookupError:
            pass
        # The drain must ITSELF be bounded. Measured while writing this: after a
        # direct-child-only kill, a surviving grandchild holds the pipe write
        # end and `communicate()` never returns — the caller wedges with the
        # bound already fired, which is #753 wearing a different hat. killpg
        # normally makes this instant; the timeout is for a descendant that
        # escaped the group (setsid) or a pipe held by something else.
        try:
            out, err = p.communicate(timeout=10)
        except subprocess.TimeoutExpired:
            try:
                p.kill()
            except ProcessLookupError:
                pass
            try:
                out, err = p.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                out, err = b"", b"[oc-pytest] output pipe never closed after the kill"
    duration_ms = (time.monotonic() - t0) * 1000.0
    # 124 is `timeout(1)`'s "the bound fired" code; the battery reads it as
    # "HUNG -- killed at the Ns bound", not as a tool verdict.
    rc = 124 if timed_out else p.returncode
    return Result(
        rc=rc,
        out=(out or b"").decode("utf-8", "replace"),
        err=(err or b"").decode("utf-8", "replace"),
        duration_ms=duration_ms,
        timed_out=timed_out,
        cmd=cmd,
    )


@pytest.fixture(scope="session")
def tools_dir():
    """The ``tools/`` dir of THIS checkout (never the production one)."""
    return TOOLS_DIR


def tool_path(name: str) -> Path:
    """Resolve an ``oc-*`` tool by NAME.

    tools/ is grouped by KIND, so a tool can be moved without touching every
    leg; the same exclusion list (lib/tests/archive/docs/instruments) applies.
    """
    direct = TOOLS_DIR / name
    if direct.is_file() and os.access(direct, os.X_OK):
        return direct
    skip = {"lib", "tests", "archive", "docs", "instruments"}
    for sub in sorted(TOOLS_DIR.iterdir()):
        if not sub.is_dir() or sub.name in skip:
            continue
        cand = sub / name
        if cand.is_file() and os.access(cand, os.X_OK):
            return cand
    raise FileNotFoundError("tool not found: %s (under %s)" % (name, TOOLS_DIR))


@pytest.fixture
def run_tool(env_guard):
    """Callable: ``run_tool(cmd, *, timeout=...)`` -> ``Result``.

    ``timeout`` is a REQUIRED keyword argument. The bound is the point: the
    battery's worst defect class is a leg that never returns (#753), and a
    default would let the next ported section reintroduce it silently.
    """
    def _call(cmd, *, timeout, cwd=None, env=None, allow_live_state=False,
              stdin_data=None):
        return _run(cmd, timeout=timeout, cwd=cwd, env=env,
                    allow_live_state=allow_live_state, stdin_data=stdin_data)
    return _call


@pytest.fixture
def run_selftest(run_tool, state_dir):
    """Callable: ``run_selftest("oc-ledger", timeout=900)`` -> ``Result``.

    A per-call throwaway ``OC_DEPLOY_STATE_DIR``
    (the /tmp-leak fix, M2-22), the ``OC_SELFTEST_TIMEOUT`` default, the
    ``OC_GH`` fail-closed default, and the group kill on expiry.
    """
    def _call(tool, *, timeout=None, extra_args=(), env=None,
              allow_live_state=False):
        path = tool_path(tool)
        bound = timeout
        if bound is None:
            bound = float(os.environ.get("OC_SELFTEST_TIMEOUT", "1800"))
        sd = state_dir / ("st-" + tool)
        sd.mkdir(parents=True, exist_ok=True)
        call_env = {"OC_DEPLOY_STATE_DIR": str(sd)}
        # OC_GH FAIL-CLOSED BY DEFAULT (#240 follow-up). This is the harness-level
        # half of the #240 fix and the reason it belongs HERE rather than only in
        # each tool: the guard inside ``oc-smoke``'s ``do_selftest()`` protects
        # only a tree whose ``oc-smoke`` already carries it. A worktree that
        # predates the fix has NO guard at all, and ``oc-smoke`` is hardcoded in
        # ``tools/test_tool_wrappers.py:110``, so any tree running the battery
        # reaches the armed leg. Measured 2026-11-29: 16 of 18 worktrees were
        # armed and one had already closed a live factory issue twice.
        #
        # ``/bin/false`` rather than a missing var: a tool that shells out to
        # ``gh`` fails closed and the close lib refuses on a non-zero gh (guard
        # 7), so a lost in-tool guard degrades to "cannot reach a board" instead
        # of "closes an unrelated live issue". A test that genuinely needs a gh
        # seam passes its own ``OC_GH`` via ``env=`` and overrides this.
        call_env.setdefault("OC_GH", "/bin/false")
        if env:
            call_env.update(env)
        return run_tool([str(path), "--selftest", *extra_args],
                        timeout=bound, env=call_env,
                        allow_live_state=allow_live_state)
    return _call


# =============================================================================
# 7. gh_stub — one factory, three seams
# =============================================================================
@pytest.fixture
def gh_stub(scratch, env_guard, monkeypatch):
    """Factory: ``gh_stub()`` -> stub wired into all three seams at once.

    The battery builds a bespoke stub dir per test (separately for
    oc-issue-create and for the deploy/ship legs). The three seams
    are ``OC_DEPLOY_GH`` (tools/lib/oc-deploy-lib.sh:91), ``OC_ISSUE_CREATE_GH``
    (tools/issue/oc-issue-create:73) and ``PATH`` (for tools that call a bare
    ``gh``).

    Every invocation is logged as one JSON line, so a leg can assert WHAT was
    asked as well as what came back.
    """
    def _make(rules=None, name=None, default_stdout="", default_rc=0):
        """``rules``: ``[(substring, stdout, rc), ...]`` — first match wins."""
        d = scratch.path / "gh" / ("g%d" % next(_SEQ))
        bindir = d / "bin"
        bindir.mkdir(parents=True, exist_ok=True)
        log = d / "calls.jsonl"
        rules_file = d / "rules.json"
        rules_file.write_text(json.dumps(
            [{"match": m, "stdout": o, "rc": r} for m, o, r in (rules or [])]))
        stub = bindir / (name or "gh")
        stub.write_text(
            "#!/usr/bin/env python3\n"
            "# generated by tools/tests/pytest/conftest.py::gh_stub\n"
            "import json, os, sys\n"
            "log = os.environ.get('GH_STUB_LOG') or %r\n"
            "argv = sys.argv[1:]\n"
            "with open(log, 'a', encoding='utf-8') as fh:\n"
            "    fh.write(json.dumps(argv) + '\\n')\n"
            "joined = ' '.join(argv)\n"
            "for rule in json.load(open(%r, encoding='utf-8')):\n"
            "    if rule['match'] in joined:\n"
            "        sys.stdout.write(rule['stdout'])\n"
            "        raise SystemExit(rule['rc'])\n"
            "sys.stdout.write(%r)\n"
            "raise SystemExit(%r)\n"
            % (str(log), str(rules_file), default_stdout, int(default_rc))
        )
        stub.chmod(0o755)

        monkeypatch.setenv("OC_DEPLOY_GH", str(stub))
        monkeypatch.setenv("OC_ISSUE_CREATE_GH", str(stub))
        monkeypatch.setenv("GH_STUB_LOG", str(log))
        monkeypatch.setenv("PATH",
                           str(bindir) + os.pathsep + os.environ.get("PATH", ""))

        def calls():
            try:
                lines = log.read_text().splitlines()
            except OSError:
                return []
            return [json.loads(x) for x in lines if x.strip()]

        def set_rules(new_rules):
            rules_file.write_text(json.dumps(
                [{"match": m, "stdout": o, "rc": r} for m, o, r in new_rules]))

        return Node(stub, bindir=bindir, log=log,
                    calls=calls, set_rules=set_rules)

    return _make


# =============================================================================
# battery lock — the ONE shared path, TMPDIR-independent
# =============================================================================
@pytest.fixture(scope="session")
def battery_lock(request):
    """Hold the battery's single-flight flock for the whole session, on demand.

    The lock path is the module constant, NOT anything derived from ``scratch``:
    a per-run TMPDIR that moved the lock would give every lane its own lock
    while they share one receipt. Tests that
    write the canonical receipt must be ``@pytest.mark.serial`` and take this.
    """
    import fcntl

    wait = int(os.environ.get("OC_BATTERY_LOCK_WAIT", "900"))
    fh = open(BATTERY_LOCK_PATH, "a+")
    deadline = time.monotonic() + wait
    while True:
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            if time.monotonic() >= deadline:
                fh.close()
                pytest.skip("battery lock %s not released within %ss"
                            % (BATTERY_LOCK_PATH, wait))
            time.sleep(0.2)

    def _release():
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
        finally:
            fh.close()

    request.addfinalizer(_release)
    return BATTERY_LOCK_PATH

# =============================================================================
# serial witness — makes "these legs never overlap" an OBSERVATION
# =============================================================================
# ``@pytest.mark.serial`` + ``@pytest.mark.xdist_group(g)`` is a claim about the
# SCHEDULER: xdist promises to keep same-group legs apart. A claim about the
# scheduler is not evidence about the legs — a mistyped group name, a worker
# restart or a ``-p no:xdist`` run all keep the marks and drop the guarantee,
# and every assertion in those legs then rests on a premise nobody tested.
#
# ``H.SerialWitness`` takes an exclusive flock for the body of a leg. Two
# same-group legs overlapping raise ``Overlap`` from the second one, so the pin
# FAILS rather than interleaving silently; each hold is logged, so the whole
# session can be censused after the fact (``witness_session_report``).
@pytest.fixture(scope="session")
def serial_witness_dir(tmp_path_factory):
    """ONE witness dir for the session — workers must agree on the path.

    Deliberately NOT ``scratch`` (per-worker) and not ``tmp_path`` (per-test):
    an overlap between two workers is only observable if both open the same
    inode, which is the same reason the battery lock is TMPDIR-independent
    (the lock path is never derived from TMPDIR).

    Anchored on the RUN root, never on ``basetemp``'s parent — those are two
    different directories and only one of them is unique to this run:

      * ``-n 0``          basetemp is ``/tmp/pytest-of-root/pytest-NNNN``, so
        its PARENT is ``/tmp/pytest-of-root``: shared with every other pytest
        run as this user, peer lanes included. Sweeping stale logs there would
        delete a live lane's evidence.
      * ``-n N`` (worker) basetemp is ``<run>/popen-gwK``, so the run root is
        its parent — shared with the sibling workers, which is the point.
    """
    base = Path(tmp_path_factory.getbasetemp())
    run_root = base.parent if base.name.startswith("popen-gw") else base
    d = run_root / "oc-witness"
    d.mkdir(parents=True, exist_ok=True)
    # A stale interval log from an earlier session would be censused as THIS
    # session's evidence — the from-zero defect, one surface over. Safe to
    # sweep only because the directory is per-run (see above).
    for f in d.glob("intervals.*"):
        f.unlink(missing_ok=True)
    return d

@pytest.fixture(autouse=True)
def _serial_witness(request, serial_witness_dir):
    """Observe the claim a group marker makes, for the test's OWN group.

    Reads the marker off the test node rather than taking a group from the
    module: a module may carry legs in TWO groups which are allowed to overlap
    each other by design, so a module-wide hold would report a false overlap on
    a correct run — which is why this is per-test.

    A test with no group marker is not witnessed at all: there is no claim to
    observe, and holding one would fence it against legs it is meant to run
    beside.
    """
    marker = request.node.get_closest_marker("xdist_group")
    if marker is None or not marker.args:
        yield
        return
    with H.SerialWitness(serial_witness_dir, marker.args[0], hold_s=0.0):
        yield

def witness_session_report(directory, group: str) -> dict:
    """The receipt-side half: what the witness OBSERVED for ``group``.

    ``legs``      completed holds (a killed leg logs ``enter`` and no ``exit``)
    ``peak``      most simultaneous holders — 1 means the pin held
    ``overlaps``  every pair that ran at once — [] means the pin held
    ``unclosed``  holds with no ``exit``, i.e. legs a kill cut short

    An EMPTY ``legs`` is not a pass: it means no leg of that group ran, so the
    census proves nothing. Callers assert the count they expect.
    """
    from lib import harness as _H

    legs = _H.SerialWitness.spans(directory, group)
    log = Path(directory) / ("intervals.%s" % group)
    enters = exits = 0
    if log.is_file():
        for line in log.read_text().splitlines():
            parts = line.split()
            if len(parts) >= 3 and parts[0] in ("enter", "exit"):
                enters += parts[0] == "enter"
                exits += parts[0] == "exit"
    return {
        "legs": len(legs),
        "peak": _H.SerialWitness.peak(directory, group),
        "overlaps": _H.SerialWitness.overlaps(directory, group),
        "unclosed": max(0, enters - exits),
    }


# =============================================================================
# 8. cached_selftest — the OPT-IN content-hash cache (#197)
# =============================================================================
@pytest.fixture
def cached_selftest(request, run_selftest):
    """Callable: ``cached_selftest("oc-ledger", timeout=900)`` -> ``Result``.

    A thin wrapper over ``run_selftest`` that, WHEN the cache is enabled, skips
    the subprocess on a byte-identical PASS. With no ``--oc-cache`` and no
    ``OC_PYTEST_CACHE=1`` the cache object is ``None`` and this is a pure
    passthrough — the returned ``Result`` is the one ``run_selftest`` produced,
    with nothing added, so today's behaviour is unchanged (rule 1).

    A cache HIT returns a ``Result`` with ``rc=0`` and the STORED duration, and
    ``.cached`` set, so a caller can assert "this did not run" without a clock.
    """
    def _call(tool, *, timeout=None, extra_args=(), env=None,
              allow_live_state=False, emit=None):
        # Read the cache at CALL time, not at setup time: a test that installs
        # its own cache on the config (the cache module's own legs do) must see
        # its cache honoured, and the fixture is set up before that install.
        cache = getattr(request.config, "_oc_cache", None)

        # Rule 5: a HIT is never invisible. When the caller passes no emitter
        # and the cache is on, the default emitter writes the hit line to
        # stderr — but ONLY when the run is verbose, so a normal (non -v) run's
        # output stays byte-identical to today's (rule 1). Without this the
        # fixture's own hits would be silent, which is exactly the failure mode
        # the requirement exists to prevent.
        _cache = _cache_module()
        if emit is None and cache is not None and _cache.verbose(request.config):
            emit = lambda line: sys.stderr.write(line + "\n")  # noqa: E731

        def _runner():
            return run_selftest(tool, timeout=timeout, extra_args=extra_args,
                                env=env, allow_live_state=allow_live_state)

        outcome = _cache.run_cached(
            cache, tool=tool, tool_path=tool_path(tool), runner=_runner,
            args=extra_args, emit=emit)

        return Result(rc=outcome.rc, out=getattr(outcome, "out", ""),
                      err=getattr(outcome, "err", ""),
                      duration_ms=outcome.duration_ms, timed_out=False,
                      cmd=[str(tool_path(tool)), "--selftest", *extra_args],
                      cached=outcome.cached)

    return _call

# =============================================================================
# hooks — pytest only sees hooks defined in a conftest or a plugin, so the
# implementations live in lib/ and are DELEGATED here.
# =============================================================================
def pytest_configure(config):
    # LOWER THIS PROCESS FIRST, before anything else it does (#378). The value
    # must be in place before xdist forks (``pytest_sessionstart``) and it costs
    # one syscall, so it goes ahead of the receipt arming and the scratch sweep —
    # the sweep's walk is background work too, and a run that reaps at nice 0 is
    # the same defect one layer down. Workers skip it via ``workerinput`` inside
    # ``lower_priority``'s caller (``record_priority``); the SETTER itself is
    # idempotent, so a double call would be harmless even if it fired.
    if not hasattr(config, "workerinput"):
        config._oc_priority = lower_priority()   # type: ignore[attr-defined]

    # Which xdist_group values this run actually carries. Collected from the
    # NODES, never from a list kept by hand: a hardcoded tuple in the census
    # module silently stops covering a group the moment someone adds one, and a
    # census that skips a group reports clean on it forever. (Measured: the
    # hand-kept tuple named 4 groups while the suite carried 7 — battery-nested,
    # battery-scratch and path-restore were unwitnessed and uncensused.)
    config._oc_witness_groups = set()

    # THE RECEIPT IS ARMED HERE, NOT IN ``collection_modifyitems``. Under xdist
    # that hook runs ONLY IN WORKERS — the controller never sees it — so arming
    # the run from there left the controller's ``_oc_run`` None and the gate
    # wrote NO receipt at all: ``oc-ledger sync`` then read whatever stale
    # PASS sat at the canonical path. Measured 2026-11-28: a full ``-n 2`` gate
    # reported 492 passed while ``battery-last.json`` still held the previous
    # run's numbers. ``pytest_configure`` runs once, on the controller.
    _receipt.pytest_configure(config)

    # SWEEP DEAD SCRATCH ROOTS HERE, because this hook is the ONLY place that
    # runs in the gate. Under ``-n 4`` the controller executes no test, so it
    # never instantiates the session-scoped ``scratch`` fixture and the sweep
    # inside it NEVER RUNS — verified 2026-12-07: ``SETUP scratch`` fires for
    # gw0..gw3 and never for the controller. The sweep was therefore disabled in
    # exactly the configuration the gate uses, and the roots it exists to
    # reclaim accumulated untouched: 18 oc-snap mirrors / 154 MiB owned by a
    # dead pid (2079003) survived five later runs.
    #
    # The shell harness reaped these from an EXIT trap (972e2bf7, factory #53).
    # That trap died with ``tools/tests/run.sh`` when the gate moved to pytest,
    # and nothing replaced it — so this is the migration's lost leg, restored at
    # the one boundary every run crosses.
    #
    # Only DEAD owners are removed (pid read from the marker); a concurrent
    # lane's live root is spared. ``pytest_configure`` runs once per session on
    # the controller, so this costs one bounded walk per run.
    for _base in {Path(os.environ.get("TMPDIR") or "/tmp"), Path(tempfile.gettempdir())}:
        _reap_dead_roots(_base)
        _reap_snap_mirrors(_base)


def pytest_collection_modifyitems(session, config, items):
    # HEAVIEST FIRST, from the PREVIOUS run's own receipt (lib/lastrun.py).
    # xdist deals in collection order and never predicts duration, so without
    # this the 201 s oc-ship-watch leg is dealt mid-run and then owns the wall
    # clock while three workers idle. The weights are READ, never typed, and a
    # failure here is swallowed on purpose: ordering must never red a run.
    try:
        _moved = _lastrun.apply(config, items)
    except Exception:                       # pragma: no cover - fail-safe path
        _moved = 0
    if _moved:
        config._oc_reordered = _moved

    groups = getattr(config, "_oc_witness_groups", None)
    if groups is None:
        return
    offenders = []
    for item in items:
        marked = [str(m.args[0]) for m in item.iter_markers("xdist_group") if m.args]
        for g in marked:
            groups.add(g)
        if item.get_closest_marker("serial") and not marked:
            offenders.append(item.nodeid)
    config._oc_witness_groups = groups
    config._oc_serial_without_group = offenders


def pytest_cmdline_main(config):
    # The EARLIEST hook: by fixture time xdist workers already exist, so the
    # cgroup re-exec has to happen here or not at all.
    return _cgroup.pytest_cmdline_main(config)


def pytest_runtest_logreport(report):
    _receipt.pytest_runtest_logreport(report)


def pytest_sessionfinish(session, exitstatus):
    # Order matters: cgroup records its receipt overrides, then the priority
    # this run SET (#378 — a failed set must reach the receipt as a failure, not
    # as the clean ``0`` the reader would otherwise see), then what the gate
    # SELECTED (#467 — the pass count is a function of it), then the receipt is
    # written once (controller only, enforced inside each).
    _cgroup.pytest_sessionfinish(session, exitstatus)
    record_priority(session.config)
    record_gate_selection(session.config)
    _receipt.pytest_sessionfinish(session, exitstatus)


def pytest_terminal_summary(terminalreporter, exitstatus, config):
    path = _receipt.receipt_path_for(config)
    run = getattr(config, "_oc_run", None)
    if run is None or hasattr(config, "workerinput"):
        return
    if getattr(config.option, "collectonly", False):
        terminalreporter.write_line("pytest-receipt: collect-only run, no receipt written")
        return
    refused = _receipt.refusal_reason(config)
    if refused:
        # #214. Said on its own line, naming the reason and where the receipt
        # actually went: a scoped run must never look like it refreshed the
        # version-bump gate, and a reader must be able to tell which verdict
        # ``oc-ledger sync`` will now see (the last FULL one, untouched).
        terminalreporter.write_line(
            "pytest-receipt: REFUSED the canonical gate receipt (%s) — this run's "
            "selection is scoped: %s. Wrote %s instead; oc-ledger sync keeps "
            "reading the last FULL verdict."
            % (_receipt.DEFAULT_RECEIPT, refused, path))
        return
    terminalreporter.write_line(
        "pytest-receipt: %s (pass=%d fail=%d wall=%dms)"
        % (path, run.n_pass, run.n_fail, run.wall_ms()))
    # #267: a retried pass is still a PASS, and saying so on its own line is the
    # difference between a gate and a lottery. The receipt carries the same list;
    # this line exists because a human reads the console, not the JSON.
    retried = _receipt.retried_for(config)
    if retried:
        terminalreporter.write_line(
            "pytest-receipt: RETRIED after a first-attempt failure (still PASS, "
            "load-sensitive legs): %s" % ", ".join(retried))
