"""`oc-ledger`'s path builtins: `basename`/`dirname` as bash, not execve (#293).

THE DEFECT
    ``oc-ledger --selftest`` forked ``basename`` 4,701 times and ``dirname``
    1,287 times — 5,988 execve()s of a 255.92 s leg, ~74 s of it (29.1%) spent
    in the kernel for arithmetic bash can do in-process. Eleven source lines of
    each, but they sit inside per-case loops: ``_jsonl_mode()`` alone ran
    ``basename -- "$LEDGER"`` **14 times per stamp**, because its first arm
    (``[ -f events.jsonl ]``) is false in a legacy single-file ledger, so every
    call fell through to the fork.

WHY THE OBVIOUS FIX IS A LIVE INFINITE LOOP
    ``basename`` -> ``${x##*/}`` is a direct substitution. ``dirname`` is NOT::

        dirname 'tools'  -> '.'     ${x%/*} 'tools'  -> 'tools'   (UNCHANGED)

    ``tools/state/oc-ledger:190`` walks UP to the tools root and terminates on
    ``[ "$_oc_r" != "." ]``. Hand it a no-slash path and ``${x%/*}`` returns the
    string unchanged, so the walk never advances and every guard stays true: the
    tool spins forking until something kills it. ``dirname '/a'`` is ``/`` while
    ``${x%/*}`` on ``/a`` is the EMPTY string — the second trap, one arm further.

    So the guarded form needs both arms::

        case "$p" in
          */*) p=${p%/*}; [ -n "$p" ] || p=/ ;;   # '/a' -> '' -> '/'
          *)   p=. ;;                             # 'tools' -> '.'
        esac

WHAT IS PINNED HERE
    * ``_oc_dirname`` returns ``.`` for a no-slash path and ``/`` for ``/a`` —
      the two shapes that turn the walk into a spin (``test_*_no_slash``,
      ``test_*_root_child``);
    * a WITNESS that the naive form really does not terminate, driven through
      the same bounded walk the tool uses, so the trap is demonstrated rather
      than asserted from a comment (``test_naive_substitution_never_terminates``);
    * both helpers agree with coreutils across the shapes a ledger path takes,
      INCLUDING the ``basename x .rc`` suffix form the race legs use;
    * no NEW external ``basename``/``dirname`` call site may appear in the tool.
      The fleet-wide entry preamble at :190-:191 is exempt by name — it is
      pinned byte-for-byte across 46 carriers by
      ``test_oc_root_resolver.py``, so changing it here alone would redden that
      coherence leg. Anything else is a regression.

Every leg here is milliseconds: the 255 s selftest is NOT run from this module.
"""

from __future__ import annotations

import re

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-ledger")

# Path shapes a ledger path actually takes, plus the two traps. Kept as data so
# the coreutils comparison is one loop rather than a dozen near-duplicate legs.
DIRNAME_CASES = (
    "tools",              # THE TRAP: no slash -> '.'
    "/a",                 # second trap: -> '/'
    "/a/b",
    "a/b",
    "a/b/",               # trailing slash collapsed
    "a//",                # -> '.' (all trailing slashes)
    "/",
    ".",
    "..",
    "",
    "a/./b",
    "/a//",
    "tools/state/oc-ledger",
)

BASENAME_CASES = (
    "/a/b",
    "a/b/",
    "a//b",
    "a//",
    "/",
    "//",
    ".",
    "..",
    "",
    "tools",
    "/a",
    "events.jsonl",
    "workers-ledger.json",
)

# `basename x SUFFIX` — the race legs' form (`$(basename "$_r33f" .rc)`).
SUFFIX_CASES = (
    ("10.rc", ".rc", "10"),
    ("x.rc", ".rc", "x"),
    (".rc", ".rc", ".rc"),      # the whole name is the suffix: KEPT
    ("x", ".rc", "x"),          # no suffix to strip
    ("a/b.rc", ".rc", "b"),     # dirname part is dropped first
)


# =============================================================================
# extracting the helpers from the tool
# =============================================================================
_DEF_RE = re.compile(r"^_oc_(dirname|basename|strip_suffix)\(\) \{", re.M)


def _helpers() -> str:
    """ALL three helper definitions, verbatim from the tool.

    Extracted by NAME rather than by line number so a reflow moves the
    comparison with it instead of silently comparing nothing. The WHOLE block
    is returned, not one line, because ``_oc_strip_suffix`` calls
    ``_oc_basename``: sourcing a helper without its dependency yields an empty
    string and a test that fails for the wrong reason.
    """
    text = TOOL.read_text(encoding="utf-8", errors="replace")
    found = _DEF_RE.findall(text)
    assert len(found) == 3, (
        "oc-ledger carries %d of the 3 pure-bash path helpers (%s) — a missing "
        "one means that operation went back to forking basename/dirname"
        % (len(found), ", ".join(sorted(set(found))) or "none"))
    out = []
    for m in _DEF_RE.finditer(text):
        out.append(text[m.start():text.index("\n", m.start())])
    return "\n".join(out)


def _helper(name: str) -> str:
    """The whole helper block plus a named call is what every leg needs."""
    assert "_oc_%s() {" % name in _helpers(), (
        "the `_oc_%s` helper is absent from oc-ledger's helper block" % name)
    return _helpers()


def _say(run_tool, script: str, *args, timeout=30):
    """Run a bash snippet with the helper sourced in front of it."""
    return run_tool(["/bin/bash", "-c", script, "_", *args], timeout=timeout)


# =============================================================================
# the trap — dirname('tools') must be '.', dirname('/a') must be '/'
# =============================================================================
def test_dirname_no_slash_returns_dot(run_tool):
    """THE load-bearing arm. Naive ``${x%/*}`` returns 'tools' unchanged, and
    :190's walk terminates on '.', so this single shape is the difference
    between a resolved root and an infinite fork loop."""
    res = _say(run_tool, _helper("dirname") + '\n_oc_dirname "$1"\n', "tools")
    assert res.rc == 0, "helper rc=%s\n%s" % (res.rc, res.combined[-400:])
    assert res.out.strip() == ".", (
        "dirname('tools') -> %r, want '.' — the no-slash arm is missing or "
        "wrong, and :190's walk-up terminates on '.' so the tool will SPIN "
        "forever (see test_naive_substitution_never_terminates)"
        % res.out.strip())


def test_dirname_root_child_returns_slash(run_tool):
    """``dirname '/a'`` is ``/``; ``${x%/*}`` on it is the EMPTY string. Without
    the ``[ -n "$p" ] || p=/`` arm the walk gets an empty root and every
    sibling reach becomes ``/lib/...``."""
    res = _say(run_tool, _helper("dirname") + '\n_oc_dirname "$1"\n', "/a")
    assert res.rc == 0, "helper rc=%s\n%s" % (res.rc, res.combined[-400:])
    assert res.out.strip() == "/", (
        "dirname('/a') -> %r, want '/' (the empty-prefix arm is missing)"
        % res.out.strip())


def test_naive_substitution_never_terminates(run_tool):
    """WITNESS, not a comment: the naive form really does spin.

    Drives the same walk shape :190 uses, bounded at 50 iterations so the leg
    returns. The naive impl cannot reach '.', so it exhausts the bound; the
    guarded helper terminates on the FIRST iteration. A reader tempted to
    "simplify" ``_oc_dirname`` to ``${x%/*}`` can run this and see why not.
    """
    walk = r'''
_naive_dirname() { printf '%s\n' "${1%/*}"; }
walk() {           # $1 = dirname impl name, $2 = start path
  local r=$2 i=0
  while [ "$r" != "." ] && [ "$r" != "/" ] && [ "$i" -lt 50 ]; do
    r="$("$1" "$r")"; i=$((i+1))
  done
  printf '%s %s\n' "$i" "$r"
}
walk _naive_dirname tools
'''
    res = _say(run_tool, walk)
    assert res.rc == 0, res.combined[-400:]
    iters, landed = res.out.split()
    assert landed == "tools", (
        "the witness itself is broken: naive dirname moved 'tools' to %r"
        % landed)
    assert int(iters) == 50, (
        "expected the naive form to exhaust the 50-iteration bound on a "
        "no-slash path (it can never reach '.'), got %s iterations" % iters)

    # ...and the tool's own helper terminates immediately on the same input.
    guarded = _helper("dirname") + '\n' + walk.replace(
        "walk _naive_dirname tools", "walk _oc_dirname tools")
    res = _say(run_tool, guarded)
    assert res.rc == 0, res.combined[-400:]
    iters, landed = res.out.split()
    assert (int(iters), landed) == (1, "."), (
        "the guarded helper took %s iteration(s) to reach %r from 'tools', "
        "want 1 iteration to '.'" % (iters, landed))


# =============================================================================
# coreutils parity — the helpers must be byte-identical, not merely close
# =============================================================================
@pytest.mark.parametrize("path", DIRNAME_CASES)
def test_dirname_matches_coreutils(run_tool, path):
    script = _helper("dirname") + '\n_oc_dirname "$1"\n'
    mine = _say(run_tool, script, path)
    want = _say(run_tool, 'dirname -- "$1"\n', path)
    assert mine.rc == 0 and want.rc == 0, mine.combined[-300:]
    assert mine.out == want.out, (
        "dirname(%r): helper %r != coreutils %r" % (path, mine.out, want.out))


@pytest.mark.parametrize("path", BASENAME_CASES)
def test_basename_matches_coreutils(run_tool, path):
    script = _helper("basename") + '\n_oc_basename "$1"\n'
    mine = _say(run_tool, script, path)
    want = _say(run_tool, 'basename -- "$1"\n', path)
    assert mine.rc == 0 and want.rc == 0, mine.combined[-300:]
    assert mine.out == want.out, (
        "basename(%r): helper %r != coreutils %r" % (path, mine.out, want.out))


@pytest.mark.parametrize("path,suffix,want", SUFFIX_CASES)
def test_strip_suffix_matches_coreutils(run_tool, path, suffix, want):
    script = _helper("strip_suffix") + '\n_oc_strip_suffix "$1" "$2"\n'
    res = _say(run_tool, script, path, suffix)
    assert res.rc == 0, res.combined[-300:]
    assert res.out.strip() == want, (
        "basename(%r, %r) -> %r, want %r (coreutils KEEPS a name that IS the "
        "suffix)" % (path, suffix, res.out.strip(), want))


# =============================================================================
# no NEW fork sites — the population guard
# =============================================================================
# The fleet-wide entry preamble, pinned byte-for-byte across 46 carriers by
# test_oc_root_resolver.py. Changing oc-ledger's copy alone would redden that
# coherence leg, so these two lines are exempt BY NAME and by nothing else.
_PREAMBLE = (
    '_oc_r="$(cd "$(dirname "$0")"',
    'if [ "$(basename "$_oc_r")" = "tools" ]',
)

_FORK_RE = re.compile(r"\$\(\s*(basename|dirname)\b")


def test_no_unpinned_external_path_builtin_calls():
    """A new ``$(basename ...)``/``$(dirname ...)`` in oc-ledger is a fork per
    call, and these sit in per-case loops. The helpers exist; use them."""
    offenders = []
    for lineno, line in enumerate(
            TOOL.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        if line.lstrip().startswith("#"):
            continue
        if line.startswith(_PREAMBLE):
            continue
        if _FORK_RE.search(line):
            offenders.append("%d: %s" % (lineno, line.strip()[:120]))
    assert not offenders, (
        "%d external path-builtin fork site(s) in oc-ledger — use _oc_basename/"
        "_oc_dirname/_oc_strip_suffix instead:\n  %s"
        % (len(offenders), "\n  ".join(offenders)))
