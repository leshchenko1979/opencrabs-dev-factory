"""#437's conditional SLOW tier, in ONE place, for its two consumers (#467).

THE RULE (#437). ``pytest.ini`` carries ``-m "not slow"``, so every SLOW leg is
deselected on every gate run, whatever the lane changed. Since #437 the mark is
CONDITIONAL: a SLOW tool whose dependency closure was touched in the gate's
range ships its leg UNMARKED, so ``-m "not slow"`` no longer deselects it.

    base    $OC_GATE_BASE when set, else ``git merge-base origin/main HEAD``,
            else the range is UNAVAILABLE.
    touched ``git diff --name-only <base>`` (committed, staged AND worktree)
            plus untracked files under ``tools/``.
            ``tools/tests/battery-last.json`` is EXCLUDED: every battery run
            rewrites it.
    empty or unavailable range -> NOTHING wakes (the pre-#437 behaviour, kept
            as the fallback so a clean tree costs no slow legs).

WHAT THIS MODULE IS FOR (#467). A battery receipt's ``pass`` count is a
function of three inputs — the TREE, the GATE BASE, and ``OC_GATE_ALL_SLOW`` —
and the receipt recorded only the tree. Two receipts at ONE sha, both
``tree_dirty: false`` and both PASS, read pass=1272 and pass=1268 with nothing
to explain the gap; measured ``--collect-only`` at one commit gives 61/70 with
no base and 65/70 with ``OC_GATE_BASE=8ebef0880`` (delta exactly 4: the
oc-fanout / oc-gate / oc-ship / oc-swap legs).

So the receipt now records the other two inputs (``gate_base``,
``slow_awoken``), and BOTH consumers of the rule must agree:

  * ``tools/test_tool_wrappers.py`` — decides the MARKS at collection time;
  * ``conftest.record_gate_selection`` — records what was selected, at the
    controller's session finish.

The collector's module state is NOT reliably reachable from the controller, so
this module never reads it. MEASURED, with a ``pytest_sessionfinish`` probe
that distinguishes the two roles:

  * ``-n 4`` — four ``role=WORKER`` lines carry ``in_sys_modules=True`` with
    ``SLOW_AWOKEN=[]``; the single ``role=CONTROLLER`` line reads
    ``in_sys_modules=False SLOW_AWOKEN=ABSENT``. The controller runs no
    collection and never imports the module, so the set is unreachable there.
  * ``-n 0`` — no workers exist, so the sole ``role=CONTROLLER`` line reads
    ``in_sys_modules=True SLOW_AWOKEN=[]``: the controller IS the collecting
    process and does hold the real set.

So visibility is a function of ``-n``, and a consumer that branched on it would
be correct in one mode and blind in the other. Importing a ~1700-line collection
module into the controller to read one global would instead re-run its
import-time git work in a process that runs no tests and double the ``[#437]``
console line.

A SECOND COPY of the rule in conftest was the other option and is REJECTED: a
selector that reports one thing and selects another is worse than no field at
all, and two implementations drift the first time either is edited. Hence this
module: one implementation, two callers, no reading of another module's globals.
"""

from __future__ import annotations

import os
import re
import subprocess
from typing import NamedTuple

# ---------------------------------------------------------------------------
# THE SLOW TIER — the roster the selector decides about.
# ---------------------------------------------------------------------------
# Moved here verbatim from tools/test_tool_wrappers.py by #467, because the
# receipt's recorded selection has to be computed over the SAME roster the
# marks are decided over. test_tool_wrappers re-exports it as ``SLOW``.
SLOW_TOOLS = frozenset({
    "oc-notify-fanout",
    "oc-gate",
    "oc-commit",
    "oc-ledger",
    "oc-ship",
    "oc-issue-dispatch",
    "oc-land",
    # the measured-minutes tier added by #270: each is >100 s standalone, so a
    # quick gate must be able to deselect them with -m "not slow".
    # #348 retired oc-harvest-census and oc-harvest-dispatch to tools/archive/,
    # so their SLOW memberships went with their TOOLS rows.
    "oc-swap",
    "oc-fanout",
})

GIT_TIMEOUT_S = 30
ENV_GATE_BASE = "OC_GATE_BASE"
ENV_ALL_SLOW = "OC_GATE_ALL_SLOW"

_SHA40 = re.compile(r"\A[0-9a-f]{40}\Z")


def git(root, *args):
    """stdout of a git call in ``root``, or ``None`` when git cannot answer.

    Every failure mode (git missing, not a repo, bad sha, timeout) returns
    ``None`` rather than raising: this runs at COLLECTION time, and a
    collection-time exception would turn a missing `origin/main` into an
    import error that kills the whole battery. ``None`` reads as "range
    unavailable", which the caller turns into "keep the current behaviour".

    THE `except` IS NAMED, NOT BARE (#437). A bare ``except Exception`` turned a
    programming error inside this helper into "range unavailable", which is a
    LEGITIMATE, SILENT, COVERAGE-LOSING state -- so the whole tier could be
    deselected for ever while every leg read green. It did exactly that: this
    module's predecessor used ``subprocess`` without importing it, so every call
    raised ``NameError``, the bare clause swallowed it, ``_touched_paths``
    returned ``None`` and no SLOW leg ever woke. A ``NameError``/``AttributeError``
    is a bug in the helper and must PROPAGATE; only the three failures that MEAN
    "git could not answer" are swallowed here.
    """
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), *args],
            capture_output=True, text=True, timeout=GIT_TIMEOUT_S)
    except (OSError, subprocess.SubprocessError, ValueError):
        return None
    if proc.returncode != 0:
        return None
    return proc.stdout


def gate_base(root):
    """``(base, source)`` for the gate's diff range; ``(None, why)`` when none.

    ``$OC_GATE_BASE`` WINS over the merge-base, because a caller who sets it is
    stating the range explicitly (an A/B harness, a PR against another base, a
    lane whose origin/main has moved). It is taken verbatim and VERIFIED by the
    diff call rather than validated here: a bogus sha makes `git diff` fail,
    which yields ``None``, which is the safe direction.
    """
    env = os.environ.get(ENV_GATE_BASE, "").strip()
    if env:
        return env, ENV_GATE_BASE
    out = git(root, "merge-base", "origin/main", "HEAD")
    if out and out.strip():
        return out.strip().splitlines()[0], "merge-base origin/main HEAD"
    return None, "no %s and no 'origin/main' merge-base" % ENV_GATE_BASE


def touched_paths(root, base=None):
    """Repo-relative paths touched in the gate range; ``None`` if unavailable.

    ``None`` (unavailable) and ``frozenset()`` (an empty diff) mean the same
    thing to the caller -- wake nothing -- but stay distinct so a test can tell
    "the range could not be resolved" from "the range resolved to nothing":
    the first is a fallback, the second is a clean tree.
    """
    if base is None:
        base, _why = gate_base(root)
    if base is None:
        return None
    diff = git(root, "diff", "--name-only", base)
    if diff is None:
        return None
    touched = {ln.strip() for ln in diff.splitlines() if ln.strip()}
    others = git(root, "ls-files", "--others", "--exclude-standard", "--", "tools")
    for ln in (others or "").splitlines():
        if ln.strip():
            touched.add(ln.strip())
    # Rewritten by every battery run -- see the module docstring.
    touched.discard("tools/tests/battery-last.json")
    return frozenset(touched)


def resolve_commit(root, ref):
    """The 40-char sha ``ref`` names, or ``None`` when it names no commit.

    A receipt field must be a COMMIT: ``$OC_GATE_BASE`` may legally hold a ref
    ("origin/main") and the diff honours it, and turning it into the sha it
    resolved to at selection time is what lets a reader compare the field with
    ``head_sha``.
    """
    out = git(root, "rev-parse", "--verify", "%s^{commit}" % ref)
    if not out:
        return None
    line = out.strip().splitlines()[0].strip() if out.strip() else ""
    return line if _SHA40.match(line) else None


def slow_dependency_closure(tool, tool_path, repo_root):
    """``{repo-relative paths}`` whose change must wake ``tool``'s SLOW leg.

    The tool's own file plus the transitive `tools/lib` / `tools/tests`
    closure from `lib.cache.sourced_libs`. `lib.cache` is imported LAZILY: it
    is a pytest plugin registered by conftest, and importing it any earlier
    than conftest has registered it re-creates the rewrite ordering defect
    conftest.py:58 documents.
    """
    from lib import cache as _cache
    path = tool_path(tool)
    closure = {path.resolve().relative_to(repo_root).as_posix()}
    closure.update(_cache.sourced_libs(path))
    return frozenset(closure)


def slow_closures(tools, tool_path, repo_root):
    """``{tool: closure}`` over ``tools``, in SORTED tool order.

    Sorted because the dict is compared between processes (the collector's
    value and the recorded one) and report order is not evidence.
    """
    return {t: slow_dependency_closure(t, tool_path, repo_root)
            for t in sorted(tools)}


def woken_slow_tools(touched, closures, all_slow=False):
    """The SLOW legs this gate must RUN, as a frozenset.

    Pure on purpose, so every rule below is driven by a test with synthetic
    inputs and none of it depends on the live checkout's git state:

    * ``all_slow`` (``OC_GATE_ALL_SLOW=1``) -> every SLOW leg;
    * ``touched`` is None or empty -> NOTHING wakes (the #437 fallback: a clean
      tree and an unresolvable range both behave as they did before the fix);
    * otherwise -> every SLOW leg whose closure intersects ``touched``.
    """
    if all_slow:
        return frozenset(closures)
    if not touched:
        return frozenset()
    return frozenset(tool for tool, closure in closures.items()
                     if closure & touched)


class Selection(NamedTuple):
    """What the selector decided, in the shape the RECEIPT records (#467).

    ``gate_base``    a 40-char sha, or ``None`` when the range was unavailable.
                     Never a fabricated ``""``: an empty string satisfies a
                     presence check while naming no commit.
    ``slow_awoken``  the SORTED tool names whose SLOW legs were woken; ``[]``
                     when the read succeeded and nothing woke; ``None`` when it
                     could not be determined. The two are DIFFERENT FACTS -- the
                     same discipline as ``load``'s unreadable keys (#354).
    ``problem``      ``""`` when both were determined, else the reason, one
                     sentence, for the console.
    """

    gate_base: object
    slow_awoken: object
    problem: str


def select(root, tool_path, *, all_slow=None, tools=None):
    """Compute the gate selection for ``root``: what the marks are decided on.

    THE SAME FUNCTION ``test_tool_wrappers`` uses to build ``SLOW_AWOKEN`` and
    ``conftest.record_gate_selection`` uses to record it — one implementation,
    so a recorded value cannot describe a selection other than the one made.

    ``all_slow`` defaults to the ``OC_GATE_ALL_SLOW=1`` hatch; ``tools``
    defaults to the SLOW tier roster. Raises nothing for an unavailable range
    (that is ``gate_base=None``, ``slow_awoken=None``); an unexpected exception
    is the caller's to report.
    """
    if all_slow is None:
        all_slow = os.environ.get(ENV_ALL_SLOW) == "1"
    roster = SLOW_TOOLS if tools is None else frozenset(tools)

    base, why = gate_base(root)
    touched = touched_paths(root, base=base)
    closures = slow_closures(roster, tool_path, root)
    woken = woken_slow_tools(touched, closures, all_slow=all_slow)

    problems = []
    if base is None:
        problems.append(why)
    elif touched is None:
        problems.append("git diff against %s could not be resolved" % (base,))

    sha = resolve_commit(root, base) if base is not None else None
    if base is not None and sha is None:
        problems.append("gate base %r does not name a commit" % (base,))

    # `[]` means "read succeeded, nothing woke"; `None` means "could not
    # determine". An unavailable range is the second: NOTHING waking from an
    # unresolvable range is the fallback, not evidence that nothing was touched.
    determined = bool(all_slow) or touched is not None
    return Selection(
        gate_base=sha,
        slow_awoken=sorted(woken) if determined else None,
        problem="; ".join(problems),
    )
