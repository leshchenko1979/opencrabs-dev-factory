"""The battery receipt -- the shell harness's 18 fields plus the graded tree.

**The canonical path is ``tools/tests/battery-last.json``, and it is deliberate.**
That file is the fleet's version-bump gate: ``oc-ledger sync`` reads it, refuses
with rc 5 unless ``verdict == "PASS"``, ``fail == 0`` and the stamp is under six
hours old, and names it in its own die message. Every law file that says "battery
green" (``hq.md``, ``toolsmith.md``, ``triage.md``, ``README.md``) means this file.
So the receipt path is a CONTRACT with consumers that do not know pytest exists,
and it does not move when the writer changes. A run that wrote anywhere else
would leave the bump gate reading a stale verdict forever, and reading green
while the suite is red is the
one failure mode this file exists to prevent.

Four rules this module enforces:

* **Full-selection only (#214).** pytest is designed to be run SCOPED, so once
  the canonical path became a tracked file, ANY invocation became the gate's
  writer: a one-file run stamped ``{"pass": 9, "fail": 0, "verdict": "PASS"}``
  and every predicate ``oc-ledger sync`` checks passed on 9 tests. So a run whose
  selection is not the full gate REFUSES the canonical path: it writes its
  receipt to a scratch path and says so. ``sync`` then keeps reading the last
  full verdict -- the honest answer -- and no consumer changes. See
  ``selection_problem()`` for the boundary and why ``-m "not slow"`` is FULL.
* **Controller-only.** No xdist worker may write the canonical path. Guarded with
  ``if not hasattr(config, "workerinput")`` -- that attribute is set by xdist on
  worker processes only, so it is the cheapest and most reliable test for
  "am I the controller".
* **The graded tree is IN the record (#234).** ``head_sha`` and ``run_id`` are
  read once, at configure time, so the pass count travels with the commit it
  graded. ``oc-ledger sync`` refuses (rc 5) a receipt that names neither, because
  a count bound to no tree is the #214 defect one level up: four ``skill-bump``
  rows of 2026-11-28 (n=20366/20385/20444/20445) quoted pass counts and no sha,
  so the graded tree had to be inferred from the row's position in time.
* **A commit is not a tree (#151).** ``tree_dirty`` is read at the same instant
  as ``head_sha`` and says whether the working tree carried uncommitted changes
  when the run started. Without it two receipts can name one commit and describe
  different code -- the clean one is evidence, the dirty one measures code that
  exists in no commit. ``tree_changed`` cannot stand in: it compares the tools
  fingerprint across the run, so an ALREADY-dirty tree reads ``false``.
* **Fail rows are per-worker files, concatenated by the controller.** The shell
  harness's single ``$FAIL_LOG`` was truncated by whoever started a run and
  removed on green; with N workers, one green worker removing the shared file
  would erase a sibling's evidence (the #517/#614 class, one layer out). A worker
  appends only to its OWN file; the controller concatenates them into
  ``fail_rows``.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import time
from pathlib import Path

# The 25 fields, in emit_summary's order. Asserted by test_receipt_parity.
FIELDS = (
    "path",
    "ts",
    "pass",
    "fail",
    "verdict",
    "mode",
    "pids_max",
    "pids_cap",
    "fail_log",
    "fail_rows",
    "fail_rows_truncated",
    "tree_changed",
    "cgroup",
    "cgroup_isolated",
    "nice",
    "ioprio",
    "wall_ms",
    # #354: `wall_ms` is UNINTERPRETABLE alone -- it says how long the battery
    # took, not what it was racing. The SAME 894-test battery was reported at
    # 316 s and at 282 s inside one hour on this 4-core box while a
    # `llama-server` held ~73% CPU for 19 days, and the receipt could not tell a
    # real speed-up from a quiet moment. So the load regime is read at the SAME
    # instant as `wall_ms`, in `build()`: a dict `{load1, load5, psi_cpu_avg10,
    # cpus}` (like `timing`) -- `/proc/loadavg` fields 1 and 2 (floats), CPU PSI
    # `some avg10` from `/proc/pressure/cpu` (float, or `null` where no PSI
    # exists -- never a fabricated 0), and `os.cpu_count()` so load reads
    # per-core. The scheduling fields above say what WE asked for; this says
    # what the BOX was doing.
    "load",
    "head_sha",
    "run_id",
    # #151: `head_sha` names a COMMIT, which is not the same as naming the TREE
    # that was graded. A run on a dirty checkout of X and a run on clean X share
    # a `head_sha` and differ in every way a reader cares about -- the second is
    # evidence, the first measures code that is in no commit. `tree_changed`
    # cannot answer this: it compares the tools fingerprint at configure time to
    # session finish, so a tree that was ALREADY dirty when the run started reads
    # `false`. This field is captured ONCE, at configure time, and is the
    # before-the-run answer the #151 receipt was missing.
    "tree_dirty",
    "timing",
    # #267: a leg that FAILED once and then PASSED on the declared load-sensitive
    # retry. The retry exists because this box shares its process budget with
    # sibling lanes, and three legs flake on LOAD rather than on a defect -- but a
    # retry that is not written down is a gate that learns to lie: the next
    # reader sees a clean PASS and cannot tell a first-attempt pass from a
    # second-attempt one. Always present and always a LIST (empty on a clean run,
    # never null, never absent), so a consumer reads it without a tri-state.
    "retried",
    # #467: A `pass` COUNT IS NOT A PROPERTY OF THE TREE ALONE. Two runs at one
    # sha, both `tree_dirty: false` and both PASS, read pass=1272 and pass=1268
    # and the receipt could not say why -- the gate had SELECTED differently.
    # #437 made the SLOW tier conditional on the gate's diff range, so the
    # selection is a function of (tree, gate base, OC_GATE_ALL_SLOW) and only
    # the tree was recorded. Measured at one commit, `--collect-only` gives
    # 61/70 with no base and 65/70 with a base, the delta exactly the four
    # woken legs. `head_sha` cannot stand in for the base: the base is the
    # range's other end, and it moves when origin/main moves.
    #
    # `gate_base` is the 40-char sha that range started at, or `null` when no
    # range could be resolved (no OC_GATE_BASE and no `origin/main` merge-base)
    # -- never a fabricated `""`, which satisfies a presence check while naming
    # no commit (the `load` rule: unreadable is `null`, never a made-up 0).
    #
    # `slow_awoken` is the SORTED list of tool names whose SLOW legs this gate
    # ran. `[]` means the read SUCCEEDED and nothing woke (a clean range);
    # `null` means the selection could NOT be determined -- the two are different
    # facts and are never collapsed into one. Which one you get depends on the
    # run shape: under `-n 0` the controller IS the collecting process, so it
    # holds the real set; under `-n 4` the collection happens in a worker and
    # the controller cannot see it, which reads as `null` unless recomputed --
    # and a recomputation is only admissible because it is the SAME selector
    # (`lib/gate_select.py`) the marks were decided by.
    "gate_base",
    "slow_awoken",
)

FAIL_ROWS_CAP = int(os.environ.get("OC_BATTERY_FAIL_ROWS_CAP", "200"))
SLOWEST_N = 10          # ten rows is the whole receipt needs to show a trend

# #354: the two /proc files behind the `load` field. Module-level so a test can
# point them at a fixture -- or at a path that does not exist, which is the
# case that matters: PSI is optional at kernel build time and absent inside
# many containers, so "unreadable" is a normal answer and must read as `null`.
LOADAVG_PATH = Path("/proc/loadavg")
PSI_CPU_PATH = Path("/proc/pressure/cpu")

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
DEFAULT_RECEIPT = TOOLS_DIR / "tests" / "battery-last.json"

# The receipt's path RELATIVE TO THE GRADED REPO -- the form ``read_tree_dirty``
# excludes from its dirtiness read (factory #265). DERIVED from
# ``DEFAULT_RECEIPT``, never restated: the exclusion and the path contract above
# are then the same fact, and cannot drift apart. ``""`` when the receipt is
# somehow outside the graded tree, which makes the exclusion a no-op -- an
# exclusion naming nothing is honest, while a guessed path could hide a real
# edit.
try:
    RECEIPT_REL_PATH = DEFAULT_RECEIPT.relative_to(REPO_ROOT).as_posix()
except ValueError:      # pragma: no cover - the receipt is inside the tree by construction
    RECEIPT_REL_PATH = ""

# The battery's own directory and ini -- the tree the gate means by "everything".
PYTEST_DIR = Path(__file__).resolve().parents[1]
PYTEST_INI = PYTEST_DIR / "pytest.ini"

def _norm_expr(expr) -> str:
    """Whitespace-normalised ``-m`` expression (``"not  slow "`` -> ``"not slow"``)."""
    return " ".join(str(expr or "").split())

# The gate's own -m expression. Read from ``pytest.ini``'s ``addopts`` -- the
# file that DEFINES the gate -- rather than kept here as a second copy that
# drifts the moment someone edits the gate. ``slow`` means "on request" (minutes
# per leg), so DESELECTING the slow legs is the gate, not a narrowing of it: a
# run carrying exactly this expression executes every test a version bump may
# rely on. Anything else -- ``-m slow``, ``-m serial``, ``-m "not slow and not
# e2e"`` -- is a subset. The literal is the fallback for an unreadable ini.
GATE_MARKEXPR_FALLBACK = "not slow"

def gate_markexpr() -> str:
    """The ``-m`` value ``addopts`` supplies, whitespace-normalised.

    ``shlex``, not ``str.split()``: ``-m "not slow"`` is ONE argument and a
    plain split yields ``"not`` + ``slow"``, which reads as no ``-m`` at all --
    the same trap ``test_gate_defaults.addopts()`` documents.
    """
    import shlex

    try:
        text = PYTEST_INI.read_text(encoding="utf-8")
    except OSError:
        return GATE_MARKEXPR_FALLBACK
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped.startswith("addopts"):
            continue
        try:
            argv = shlex.split(stripped.split("=", 1)[1])
        except (IndexError, ValueError):
            return GATE_MARKEXPR_FALLBACK
        # ``-m`` is the only flag that sets ``option.markexpr``; ``--markers``
        # LISTS markers and sets nothing, so matching it would be a false read.
        if "-m" in argv:
            i = argv.index("-m")
            return _norm_expr(argv[i + 1]) if i + 1 < len(argv) else GATE_MARKEXPR_FALLBACK
        return ""            # addopts carries no -m: the gate is the whole tree
    return GATE_MARKEXPR_FALLBACK

# =============================================================================
# environment probes (one per receipt field)
# =============================================================================
def read_cgroup() -> str:
    """The cgroup this process is ACTUALLY in, read from /proc, never assumed."""
    try:
        for line in Path("/proc/self/cgroup").read_text().splitlines():
            if line.startswith("0::"):
                return line[3:]
    except OSError:
        pass
    return ""


def read_pids_max() -> str:
    """``pids.max`` of our own cgroup, or ``""`` when unreadable.

    Reported, never enforced here: the #74 cap decision belongs to the pids
    preflight, and the receipt's job is to say what the budget WAS.
    """
    cg = read_cgroup()
    if not cg:
        return ""
    try:
        return Path("/sys/fs/cgroup" + cg + "/pids.max").read_text().strip()
    except OSError:
        return ""


def read_nice() -> str:
    try:
        return str(os.getpriority(os.PRIO_PROCESS, 0))
    except OSError:
        return ""


def read_ioprio() -> str:
    exe = shutil.which("ionice")
    if not exe:
        return ""
    try:
        out = subprocess.run([exe, "-p", str(os.getpid())],
                             capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return ""
    return out.stdout.strip()


def read_load() -> dict:
    """The box's contention regime: ``{load1, load5, psi_cpu_avg10, cpus}``.

    #354: `wall_ms` cannot be read without this. A duration says what the battery
    cost, never what it was competing with, so on a shared 4-core box the same
    suite reads 316 s one hour and 282 s the next and no reader can tell a real
    improvement from a quiet moment. The scheduling fields beside this one
    (`nice`, `ioprio`, `cgroup`) describe what WE asked the kernel for; this
    describes what the BOX was doing.

    ``load1``/``load5`` are ``/proc/loadavg`` fields 1 and 2 as FLOATS (raw, not
    normalised -- ``cpus`` travels with them so a reader divides);
    ``psi_cpu_avg10`` is the ``some avg10`` of ``/proc/pressure/cpu`` as a float
    (share of the last 10 s with at least one task stalled on CPU); ``cpus`` is
    ``os.cpu_count()``.

    An unreadable key is ``None``, NEVER an exception and NEVER a fabricated
    ``0``: ``0`` is a real measurement ("idle"), so a fabricated one would make
    a kernel without CONFIG_PSI -- or a container hiding ``/proc/pressure`` --
    indistinguishable from a quiet box, the very confusion this field ends. Same
    fail-honest polarity as ``read_pids_max`` returning ``""``. The paths are
    module-level so a test can aim them at a fixture or a nonexistent path.
    """
    load: dict = {"load1": None, "load5": None, "psi_cpu_avg10": None,
                  "cpus": os.cpu_count()}
    try:
        fields = LOADAVG_PATH.read_text().split()
        load["load1"] = float(fields[0])
        load["load5"] = float(fields[1])
    except (OSError, IndexError, ValueError):
        pass
    try:
        for line in PSI_CPU_PATH.read_text().splitlines():
            if not line.startswith("some "):
                continue
            for token in line.split():
                if token.startswith("avg10="):
                    load["psi_cpu_avg10"] = float(token[6:])
                    break
            break
    except (OSError, ValueError):
        pass
    return load

def read_head_sha() -> str:
    """The commit the battery graded: ``git rev-parse HEAD`` of the skill tree.

    factory #234: ``oc-ledger sync`` quotes this into the bump row, so the pass
    count travels WITH its tree instead of leaving a later reader to infer the
    graded commit from the row's position in time. The four ``skill-bump`` rows
    of 2026-11-28 (n=20366/20385/20444/20445) each carried a pass count and no
    sha, and the counts were consistent only by inference.

    ``""`` when the tree is not a git checkout -- NEVER a placeholder like
    ``"unknown"``, because a placeholder would satisfy a "does the field exist"
    check while naming no commit. ``oc-ledger sync`` refuses an empty value
    (rc 5) rather than quoting one.
    """
    try:
        out = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "rev-parse", "HEAD"],
            capture_output=True, text=True, timeout=10,
            env=dict(os.environ, GIT_OPTIONAL_LOCKS="0"),
        )
    except (OSError, subprocess.SubprocessError):
        return ""
    sha = out.stdout.strip()
    if out.returncode != 0 or len(sha) != 40 or any(c not in "0123456789abcdef" for c in sha):
        return ""
    return sha

def _porcelain_paths(text: str) -> list[str]:
    """The repo-relative paths a ``git status --porcelain`` listing names.

    Porcelain v1 is ``XY <path>`` -- two status columns, a space, then the path.
    A RENAME is ``XY <old> -> <new>`` and yields BOTH paths: renaming the
    receipt is not "the run rewrote its own output", it is a real change to the
    tree, so it must be able to read as dirt. Anything too short to carry a path
    is dropped rather than guessed at.
    """
    paths: list[str] = []
    for line in text.splitlines():
        if len(line) < 4:
            continue
        body = line[3:]
        if " -> " in body:
            old, _, new = body.partition(" -> ")
            paths.extend([old, new])
        else:
            paths.append(body)
    return paths

def read_tree_dirty() -> bool:
    """Whether the graded tree carried uncommitted changes WHEN THE RUN STARTED.

    #151: the receipt's job is to name the tree it measured, and `head_sha`
    alone names a COMMIT -- not a tree. Two runs on the same commit, one clean and
    one with a working-tree edit, produce the same `head_sha` and different
    evidence; without this flag a reader cannot tell them apart, and the dirty
    one silently claims to describe the commit.

    `tree_changed` is NOT this: it fingerprints the tools at configure and at
    session finish, so a tree that was ALREADY dirty when the run began reads
    `false` -- "nothing moved during the run", which is true and irrelevant.

    Read ONCE, at configure time, before the first section runs: a later read
    would report dirt the run itself created (a scratch file, a receipt), which
    is not what "what did this run grade" means. Unreadable/not-a-repo reads
    ``True`` (dirty): a receipt that cannot prove the tree was clean must not
    claim it was, which is the same fail-closed polarity `read_head_sha` uses
    with its empty sentinel.

    **The receipt itself is EXCLUDED from the dirt it reports (#265).** The
    canonical path is a TRACKED file -- that is a contract with `oc-ledger sync`,
    which reads it, names it in its die message, and refuses a dirty-tree receipt
    (rc 5); `oc-issue-close` refuses one too (rc 6). Every full run REWRITES it
    at sessionfinish, so without this exclusion run N+1 opens with
    `` M tools/tests/battery-last.json`` already in the tree, stamps
    `tree_dirty: true`, and the fleet's bump gate becomes unsatisfiable twice in
    a row without a manual ``git checkout --`` between runs. The file is the
    run's own OUTPUT, not evidence about the code it graded, so a change to it
    says nothing about whether the tree matches its commit. Excluding it is
    therefore safe in exactly the sense the flag needs -- and the exclusion is
    NARROW: it matches that one repo-relative path, so any real edit beside it
    still reads dirty (pinned in both directions by
    ``harness/test_receipt.py::test_a_run_does_not_grade_its_own_previous_receipt_as_dirt``
    and ``::test_a_real_edit_beside_the_receipt_still_reads_dirty``).

    The exclusion is path-wide, not status-aware: a modified, staged, deleted or
    untracked receipt all describe the receipt's own bookkeeping rather than the
    code, and the run rewrites the file at sessionfinish either way. A RENAME is
    deliberately NOT swallowed -- the destination is a real change to the tree, so
    ``_porcelain_paths`` reads both sides of ``old -> new``.

    A path git CHOOSES to quote (non-ASCII bytes, control characters) cannot
    match the plain receipt path, so a quoted listing of it reads dirty: the
    exclusion can only fail towards the fail-closed answer, never towards a
    false "clean".
    """
    try:
        out = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "status", "--porcelain"],
            capture_output=True, text=True, timeout=20,
            env=dict(os.environ, GIT_OPTIONAL_LOCKS="0"),
        )
    except (OSError, subprocess.SubprocessError):
        return True
    if out.returncode != 0:
        return True
    return any(p != RECEIPT_REL_PATH for p in _porcelain_paths(out.stdout))

def read_run_id() -> str:
    """This run's identity -- CI's run id when there is one, else a local stamp.

    ``OC_RUN_ID`` wins so a CI invocation can bind the receipt to its own run;
    ``GITHUB_RUN_ID`` is honoured next because that is the identity every other
    artifact in this fleet already cites. Locally there is no run id to be had,
    so one is DERIVED from the run's own start time and pid -- honest (it names
    THIS run, not a fabricated CI id) and unique enough to tell two runs apart.
    """
    for var in ("OC_RUN_ID", "GITHUB_RUN_ID"):
        val = (os.environ.get(var) or "").strip()
        if val:
            return val
    return "local-%s-%d" % (
        time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()), os.getpid())

def tree_fingerprint() -> str:
    """md5 over the tools tree: the fingerprint a bump receipt pins.

    The battery executes tools FROM THE WORKTREE, so a tool rewritten mid-run
    yields a MIXED generation whose legs fail for reasons that describe the
    EDIT, not the tool. A concurrent writer cannot be prevented from here, so
    the receipt STATES whether the tree moved instead of implying it did not.
    """
    import hashlib

    h = hashlib.md5()
    suffixes = {".sh", ".py", ".mjs"}
    paths = []
    try:
        for sub in sorted(TOOLS_DIR.iterdir()):
            if not sub.is_file():
                continue
            if sub.name.startswith("oc-") or sub.suffix in suffixes:
                if ".pre-" in sub.name or sub.name.endswith(".bak"):
                    continue
                paths.append(sub)
        for sub in sorted(TOOLS_DIR.iterdir()):
            if not sub.is_dir():
                continue
            for f in sorted(sub.iterdir()):
                if not f.is_file():
                    continue
                if f.name.startswith("oc-") or f.suffix in suffixes:
                    if ".pre-" in f.name or f.name.endswith(".bak"):
                        continue
                    paths.append(f)
    except OSError:
        return ""
    for p in sorted(set(paths)):
        try:
            h.update(p.read_bytes())
        except OSError:
            continue
    return h.hexdigest()

# =============================================================================
# selection provenance (#214) -- who is allowed to stamp the bump gate
# =============================================================================
# The canonical receipt is the fleet's version-bump gate, and pytest is built to
# be run SCOPED. The two facts together mean a one-file run would otherwise hand
# ``oc-ledger sync`` a green verdict backed by the nine tests it happened to
# select -- the same false-green the receipt exists to prevent, one layer out.
#
# The question this section answers is NOT "was the run big?" (a pass count is a
# number a run can be short of for honest reasons) but "was the SELECTION the
# gate's own?" -- which the controller knows exactly, before a single test runs.
# Every attribute below was READ from a real pytest 9 config at
# ``pytest_configure`` time, not guessed: ``option.file_or_dir``,
# ``option.keyword``, ``option.markexpr``, ``option.deselect``,
# ``option.ignore``, ``option.ignore_glob``, ``option.lf``, ``option.newfirst``,
# ``option.failedfirst``, ``option.stepwise``, ``option.pyargs``,
# ``invocation_params.dir`` and ``inipath``.
def _is_the_tree(arg, base) -> bool:
    """True when one path argument names the battery tree itself, not a part of it.

    ``arg`` may be a nodeid (``dir/test_x.py::test_one``), a file, or a directory.
    Only the directory case can be FULL, and only when it resolves to
    ``PYTEST_DIR`` exactly: ``tools/tests/pytest/`` from the repo root and ``.``
    from inside the battery are the SAME selection, and both are the gate.
    """
    path_part = str(arg).split("::", 1)[0]
    if not path_part.strip():
        return False
    try:
        return (Path(base) / path_part).resolve() == PYTEST_DIR
    except OSError:
        return False

def selection_problem(config) -> str:
    """``""`` when this run's selection IS the gate, else WHY it is scoped.

    FULL means: every test the version bump may rely on, and nothing selected
    away. Concretely, in the order the reasons are reported:

    * no ``-k`` expression;
    * ``-m`` exactly the gate's own expression, read from ``pytest.ini`` by
      ``gate_markexpr()`` -- the slow legs are deselected BY the gate, so
      requiring their absence is not a narrowing;
    * no re-run narrowing (``--lf`` / ``--nf`` / ``--ff`` / ``--sw``) and no
      ``--deselect`` / ``--ignore`` / ``--ignore-glob`` / ``--pyargs``;
    * every path argument names the battery tree itself -- or there are none, in
      which case ``testpaths`` supplies it and the ini in force must be the
      battery's own.

    DELIBERATELY NOT part of the test: ``-n`` (concurrency is not selection),
    ``-q``/``--durations``/``-ra`` (reporting), ``-x``/``--maxfail`` (they can
    only stop a run that has ALREADY failed, and a stopped run's verdict is FAIL,
    never a green backed by a subset), ``-p``/``-o`` (plugin/ini plumbing) and
    ``--collect-only`` (writes no receipt at all). Refusing any of those would
    red-flag the fleet's own ship path, which is the worse failure.
    """
    opt = config.option

    keyword = str(getattr(opt, "keyword", "") or "").strip()
    if keyword:
        return "-k %r selects by name" % keyword

    expr = _norm_expr(getattr(opt, "markexpr", ""))
    gate_expr = gate_markexpr()
    if expr != gate_expr:
        if not expr:
            return ('no -m expression at all (the gate carries -m %r, so this '
                    'run describes a different selection)' % gate_expr)
        return '-m %r is not the gate\'s -m %r' % (expr, gate_expr)

    for attr, flag in (("lf", "--lf"), ("newfirst", "--nf"),
                       ("failedfirst", "--ff"), ("stepwise", "--sw")):
        if getattr(opt, attr, False):
            return "%s re-runs only part of the tree" % flag

    for attr, flag in (("deselect", "--deselect"), ("ignore", "--ignore"),
                       ("ignore_glob", "--ignore-glob")):
        values = getattr(opt, attr, None)
        if values:
            shown = ", ".join(map(str, values)) if isinstance(values, (list, tuple)) else str(values)
            return "%s %s deselects tests" % (flag, shown)

    if getattr(opt, "pyargs", False):
        return "--pyargs resolves a module name, not the tree"

    args = [a for a in (getattr(opt, "file_or_dir", None) or []) if str(a).strip()]
    if not args:
        # No path arguments: ``testpaths`` decides. That is only the battery tree
        # when the ini in force is the battery's own.
        ini = getattr(config, "inipath", None)
        try:
            ini_is_ours = ini is not None and Path(ini).resolve() == PYTEST_INI
        except OSError:
            ini_is_ours = False
        if not ini_is_ours:
            return ("no path arguments and no battery pytest.ini (inipath=%s), "
                    "so testpaths is not the battery tree" % ini)
        return ""

    base = getattr(getattr(config, "invocation_params", None), "dir", None) or Path.cwd()
    outside = [a for a in args if not _is_the_tree(a, base)]
    if outside:
        return "path selection %s is a part of the tree, not the tree" % (
            ", ".join(map(str, outside)))
    return ""

def refusal_target(config) -> tuple[Path, str]:
    """``(receipt path this run may write, why it was refused or "")``.

    The refusal keys off the CANONICAL PATH, not off how the path was chosen: if
    a scoped run would land on ``DEFAULT_RECEIPT`` -- whether by default or by an
    explicit ``OC_PYTEST_RECEIPT`` aimed there -- it is redirected to a scratch
    file inside this session's run dir. An override aimed anywhere else is
    honoured untouched, which is what every scoped leg in the suite uses.
    """
    requested = Path(os.environ.get("OC_PYTEST_RECEIPT") or DEFAULT_RECEIPT)
    reason = selection_problem(config)
    if not reason:
        return requested, ""
    try:
        aimed_at_gate = requested.resolve() == DEFAULT_RECEIPT.resolve()
    except OSError:
        aimed_at_gate = requested == DEFAULT_RECEIPT
    if not aimed_at_gate:
        return requested, ""
    scratch = Path(os.environ.get("OC_PYTEST_RUN_DIR") or "/tmp") / "receipt-scoped.json"
    return scratch, reason

# =============================================================================
# the run state
# =============================================================================
class Run:
    """Per-session receipt state. Lives on ``config._oc_run``."""

    def __init__(self, config, receipt_path: Path, refused: str = ""):
        self.config = config
        self.receipt_path = Path(receipt_path)
        # "" unless this run's selection was scoped and its receipt was therefore
        # refused the canonical path (#214). Named in the terminal summary.
        self.refused = refused
        self.t0_mono = time.monotonic()
        self.t0_epoch_ms = int(time.time() * 1000)
        self.rows: list[tuple[int, int, int, str]] = []   # (ordinal, start_ms, end_ms, nodeid)
        self.seen: set[str] = set()
        self.n_pass = 0
        self.n_fail = 0
        self.fp_start = tree_fingerprint()
        # Read ONCE, at configure time: the tree being graded is the tree as the
        # run found it. Re-reading at sessionfinish would report a sha the run
        # never tested if a concurrent lane committed mid-run (#234).
        self.head_sha = read_head_sha()
        # #151: captured at the SAME instant and for the same reason as head_sha
        # -- the tree as the run FOUND it, not as it was left.
        self.tree_dirty = read_tree_dirty()
        self.run_id = read_run_id()
        self.cgroup = read_cgroup()
        self.cgroup_isolated = (
            os.environ.get("BATTERY_CGROUP_ISOLATED", "") == "1"
            and bool(self.cgroup)
            and self.cgroup != os.environ.get("BATTERY_CGROUP_PARENT_CG", "")
        )
        self.extra: dict = {}
        # Per-worker fail evidence lives here; only the controller reads it back.
        self.run_dir = Path(os.environ.get("OC_PYTEST_RUN_DIR") or "/tmp/oc-pytest-run")
        self.run_dir.mkdir(parents=True, exist_ok=True)

    # -- fail evidence -------------------------------------------------------
    @property
    def worker_id(self) -> str:
        return os.environ.get("PYTEST_XDIST_WORKER", "controller")

    @property
    def fail_file(self) -> Path:
        return self.run_dir / ("fails.%s.jsonl" % self.worker_id)

    def append_fail(self, line: str) -> None:
        """Append one row to THIS worker's file. Never a shared path."""
        try:
            with open(self.fail_file, "a", encoding="utf-8") as fh:
                fh.write(json.dumps(line) + "\n")
        except OSError:
            pass

    def collected_fails(self) -> tuple[list[str], bool]:
        rows: list[str] = []
        for f in sorted(self.run_dir.glob("fails.*.jsonl")):
            try:
                rows.extend(f.read_text(encoding="utf-8").splitlines())
            except OSError:
                continue
        rows = [r for r in rows if r.strip()]
        truncated = len(rows) > FAIL_ROWS_CAP
        out = []
        for r in rows[:FAIL_ROWS_CAP]:
            try:
                out.append(json.loads(r))
            except json.JSONDecodeError:
                out.append(r)
        return out, truncated

    # -- retry evidence (#267) ------------------------------------------------
    #
    # The same per-worker-file discipline as the fail rows, for the same reason:
    # under `-n N` two workers can each retry a leg, and a shared file would let
    # one truncate the other's record. The controller is the only reader.
    @property
    def retry_file(self) -> Path:
        return self.run_dir / ("retries.%s.jsonl" % self.worker_id)

    def append_retry(self, test_id: str) -> None:
        """Record one leg that failed once and then passed. THIS worker's file."""
        try:
            with open(self.retry_file, "a", encoding="utf-8") as fh:
                fh.write(json.dumps(str(test_id)) + "\n")
        except OSError:
            pass

    def collected_retries(self) -> list[str]:
        """Every retried id across workers: SORTED and de-duplicated.

        Sorted because the list is evidence a human diffs between two receipts
        and a per-worker concatenation order is an artifact of the scheduler, not
        of the run. De-duplicated because one worker may legitimately retry the
        same leg twice over two parametrisations, and a receipt that grows with
        the attempt count is a receipt whose length means nothing.
        """
        ids: list[str] = []
        for f in sorted(self.run_dir.glob("retries.*.jsonl")):
            try:
                lines = f.read_text(encoding="utf-8").splitlines()
            except OSError:
                continue
            for r in lines:
                if not r.strip():
                    continue
                try:
                    ids.append(str(json.loads(r)))
                except json.JSONDecodeError:
                    ids.append(r)
        return sorted(set(ids))

    # -- timing --------------------------------------------------------------
    def add_row(self, start: float, stop: float, nodeid: str) -> None:
        start_ms = int(start * 1000)
        end_ms = int(stop * 1000)
        self.rows.append((len(self.rows) + 1, start_ms, end_ms, nodeid))

    def timing(self) -> dict:
        """``{max_concurrency, section_count, sum_ms, slowest[<=10]}``.

        max_concurrency is the peak overlap of the intervals -- the direct answer
        to "did the pool ever actually hold N tests?", which a duration sum
        cannot answer.
        """
        events = []
        for _, s, e, _nid in self.rows:
            events.append((s, 1))
            events.append((e, -1))
        events.sort()
        depth = peak = 0
        for _, delta in events:
            depth += delta
            peak = max(peak, depth)
        slowest = [
            {"n": n, "title": nid, "ms": e - s, "start_ms": s, "end_ms": e}
            for n, s, e, nid in sorted(self.rows, key=lambda r: -(r[2] - r[1]))[:SLOWEST_N]
        ]
        return {
            "max_concurrency": peak,
            "section_count": len(self.rows),
            "sum_ms": sum(e - s for _n, s, e, _nid in self.rows),
            "slowest": slowest,
        }

    def wall_ms(self) -> int:
        return int((time.monotonic() - self.t0_mono) * 1000)

    def mode(self) -> str:
        n = getattr(self.config.option, "numprocesses", None)
        if n in (None, 0):
            return "pytest sequential"
        return "pytest parallel jobs=%s" % n

    # -- the receipt ---------------------------------------------------------
    def build(self) -> dict:
        fails, trunc = self.collected_fails()
        fp_end = tree_fingerprint()
        verdict = "PASS" if self.n_fail == 0 else "FAIL"
        receipt = {
            "path": str(self.receipt_path),
            "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "pass": self.n_pass,
            "fail": self.n_fail,
            "verdict": verdict,
            "mode": self.mode(),
            "pids_max": read_pids_max(),
            "pids_cap": self.extra.get("pids_cap", ""),
            "fail_log": "",                       # no shared log: fail_rows is durable
            "fail_rows": fails,
            "fail_rows_truncated": trunc,
            "tree_changed": bool(fp_end and self.fp_start and fp_end != self.fp_start),
            "cgroup": self.cgroup,
            "cgroup_isolated": bool(self.cgroup_isolated),
            "nice": read_nice(),
            "ioprio": read_ioprio(),
            "wall_ms": self.wall_ms(),
            # #354: read at the SAME instant as `wall_ms`, because the point is
            # to say what the box was doing WHILE this number was being spent.
            # A dict (like `timing`), and its unreadable keys are `null`, never
            # a fabricated 0 -- see `read_load`.
            "load": read_load(),
            # #234: the tree these numbers grade. `oc-ledger sync` refuses (rc 5)
            # a receipt whose `head_sha`/`run_id` are empty, so a count can never
            # ship bound to no commit -- the #214 defect one level up.
            "head_sha": self.head_sha,
            "run_id": self.run_id,
            # #151: the tree, not just the commit. `head_sha` on a dirty checkout
            # names code that is in no commit, so a receipt without this flag
            # cannot be reproduced from git.
            "tree_dirty": bool(self.tree_dirty),
            "timing": self.timing(),
            # #267: empty on a clean run, never absent and never null -- a
            # consumer must be able to distinguish "no retry happened" from
            # "this receipt predates the field" without guessing.
            "retried": self.collected_retries(),
            # #467: the two inputs of the SELECTION, which the `pass` count is a
            # function of (see the FIELDS block). Both start at `null` and are
            # filled by `conftest.record_gate_selection` through
            # `receipt_overrides` before this dict is returned; a run that never
            # reached that hook (a scoped/dry run) therefore reads `null` --
            # "not determined" -- rather than a fabricated empty answer.
            "gate_base": None,
            "slow_awoken": None,
        }
        # The cgroup session-finish hook may have improved on the configure-time
        # reading (e.g. the re-exec happened before we got here, so it is equal;
        # but a hook that re-reads gets the truth).
        receipt.update(self.extra.get("receipt_overrides", {}))
        return receipt

    def write(self) -> Path:
        receipt = self.build()
        missing = [f for f in FIELDS if f not in receipt]
        extra = [k for k in receipt if k not in FIELDS]
        if missing or extra:
            raise AssertionError(
                "receipt field drift: missing=%s extra=%s (FIELDS has %d)"
                % (missing, extra, len(FIELDS)))
        self.receipt_path.parent.mkdir(parents=True, exist_ok=True)
        self.receipt_path.write_text(json.dumps(receipt, indent=2) + "\n",
                                     encoding="utf-8")
        return self.receipt_path


# =============================================================================
# hooks -- called from conftest.py (a hook must be defined where pytest sees it)
# =============================================================================
# The run object for THIS process. ``pytest_runtest_logreport``'s hookspec takes
# only ``report`` (no config), so the object is published here at configure time.
_CURRENT = None
def pytest_configure(config) -> None:
    global _CURRENT
    is_controller = not hasattr(config, "workerinput")
    if is_controller:
        # One run dir per session, created BEFORE workers fork: xdist workers
        # inherit the controller's os.environ, so this is how a worker learns
        # where to put its fail file without a shared mutable path.
        run_dir = Path(os.environ.get("TMPDIR") or "/tmp") / (
            "oc-pytest-run.%d.%d" % (os.getpid(), int(time.time())))
        run_dir.mkdir(parents=True, exist_ok=True)
        os.environ["OC_PYTEST_RUN_DIR"] = str(run_dir)
        # Both per-worker evidence files are cleared HERE, once, before any
        # worker forks: a stale row from a previous session would otherwise be
        # read back as this run's evidence (#267: a `retried` entry that names a
        # leg which passed first time is a receipt that lies about load).
        for pattern in ("fails.*.jsonl", "retries.*.jsonl"):
            for stale in run_dir.glob(pattern):
                stale.unlink(missing_ok=True)
        # #214: a scoped run must not stamp the version-bump gate. Decided HERE,
        # at configure time, from the controller's own parsed selection -- before
        # a single test runs, and on the one process that writes the receipt.
        receipt_path, refused = refusal_target(config)
        config._oc_run = Run(config, receipt_path, refused=refused)  # type: ignore[attr-defined]
    else:
        # Worker: same dir (inherited), own file.
        config._oc_run = Run(config, Path("/dev/null"))     # type: ignore[attr-defined]
    _CURRENT = config._oc_run


def pytest_runtest_logreport(report) -> None:
    run = _CURRENT
    if run is None:
        return
    nodeid = report.nodeid
    if report.failed:
        # Per-worker file. A worker writes only its own rows, so a green
        # sibling can never remove this evidence.
        detail = ""
        if report.longrepr is not None:
            detail = str(report.longrepr)
        run.append_fail("%s [%s] %s" % (nodeid, report.when, detail.splitlines()[-1] if detail else ""))
    if report.when != "call":
        # A setup/teardown failure is a failed item, but its interval is not
        # the test's cost; count the item, skip the row.
        if report.failed and nodeid not in run.seen:
            run.seen.add(nodeid)
            run.n_fail += 1
        return
    if nodeid in run.seen:
        return
    run.seen.add(nodeid)
    if report.passed:
        run.n_pass += 1
    elif report.failed:
        run.n_fail += 1
    elif getattr(report, "skipped", False):
        pass
    run.add_row(report.start, report.stop, nodeid)


def pytest_sessionfinish(session, exitstatus) -> None:
    config = session.config
    run = getattr(config, "_oc_run", None)
    if run is None or hasattr(config, "workerinput"):
        return                       # CONTROLLER ONLY: workers never write
    if getattr(config.option, "collectonly", False):
        return                       # a collect-only run is not a verdict
    try:
        run.write()
    except AssertionError:
        raise
    except OSError as exc:           # a read-only tree must not turn green->red
        print("pytest-receipt: WARNING: could not write %s: %s"
              % (run.receipt_path, exc))


def note_retry(test_id: str, run=None) -> None:
    """Record that ``test_id`` failed once and then PASSED on the declared retry.

    Called from the leg that performed the retry, so the evidence is written by
    the process that observed it (an xdist worker) into that worker's own file,
    and the controller concatenates it at sessionfinish -- the same discipline as
    the fail rows, for the same reason.

    ``run`` is for tests, and it is an ARGUMENT rather than a patched global on
    purpose: ``_CURRENT`` is what ``pytest_runtest_logreport`` counts every test
    through, so a leg that swapped it out to observe a write would silently stop
    the real run counting ITS OWN pass. A seam that corrupts the thing it
    measures is not a seam.

    A no-op when no run is armed (a bare ``pytest`` of a scratch file): the
    caller must never have to ask whether the receipt exists before saying what
    it saw.
    """
    target = run if run is not None else _CURRENT
    if target is None:
        return
    target.append_retry(test_id)

def retried_for(config) -> list[str]:
    """What this run recorded as retried, for the terminal summary."""
    run = getattr(config, "_oc_run", None)
    return run.collected_retries() if run is not None else []

def receipt_path_for(config) -> Path:
    run = getattr(config, "_oc_run", None)
    return run.receipt_path if run is not None else DEFAULT_RECEIPT

def refusal_reason(config) -> str:
    """Why this run was refused the canonical path, or ``""`` if it was not."""
    run = getattr(config, "_oc_run", None)
    return getattr(run, "refused", "") if run is not None else ""
