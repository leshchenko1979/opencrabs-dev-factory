"""`oc_issue_ref_bare` — a BARE `Issue-Ref: #N` is a WRONG citation (factory #436).

THE DEFECT. ``Issue-Ref: #428`` is not a vague reference that still points
somewhere useful — GitHub autolinks ``#428`` to issue 428 of the repository the
commit LANDS IN (the fork), not the issue the lane meant. Measured 2026-12-28
over the last 60 commits of fork ``origin/main``: 3 of 60 carried a bare value
(``0c499562b`` = ``#428``, where fork #428 is CLOSED and is a different issue;
``a926d4d38`` and ``2faa5a962`` = ``#1299``) against 52 qualified. All three came
from a RAW ``git commit``: no wrapper can see that, so the check has to live on
the landing path, where every commit passes whatever wrote it.

WHAT THIS MODULE PINS — four claims, one leg each plus the structural pair:

1. A bare value FIRES, on the exact text the three measured offenders carry.
2. A slug-qualified value does NOT fire, and neither does an ABSENT Issue-Ref —
   the existing law already tolerates an absent trailer (``oc-commit
   --session-id-only`` emits Session-Id alone and ``oc_claims`` accepts it), so
   this predicate closes the WRONG-citation hole and invents no rule about a
   missing one. A red leg here would mean the fix had overreached into a law
   the fleet never had.
3. A comma-separated value is judged PART BY PART, the same split
   ``tools/lib/oc_claims.py:parse_issue_ref_value`` already performs: one
   qualified part may not launder a bare sibling.
4. When git cannot parse the trailer set the answer is rc 3, NEVER "clean" —
   the #266 discriminator, tested with a PATH ``git`` that fails only
   ``interpret-trailers`` (the measured shape: git works, the fork for that one
   step does not). A fix that returned 1 on failure would silently report every
   commit as properly cited.

Plus the two structural guards: the predicate has ONE definition (#284 anti-fork)
and no caller pipes its output (the #266 shell trap — a pipeline returns its
LAST command's status, so a git failure would be masked again).
"""

from __future__ import annotations

import os
import re
import shutil

import pytest

import conftest as cf

# Every arm in ONE script: `say name=value` lines are parsed by _say(). The
# messages are built with printf so the trailer block is exactly what
# `git interpret-trailers --parse` expects (last paragraph), and nothing in
# this file depends on a real repository.
ARMS_SCRIPT = r'''
set -u
. "$1/lib/oc-log.sh"
say() { printf '%s\n' "$1=$2"; }

# trailer_block <trailer lines...> -> subject + blank + trailers
m() { printf 'subject line\n\n%s\n' "$1"; }

arm() {  # arm <name> <message>
  local name="$1" msg="$2" v rc
  v="$(oc_issue_ref_bare "$msg")"; rc=$?
  say "${name}_rc" "$rc"
  # newlines collapsed to '|' so a two-trailer answer is countable, not split
  say "${name}_out" "$(printf '%s' "$v" | tr '\n' '|')"
}

# --- 1. the three measured offender shapes -------------------------------
arm bare428   "$(m 'Issue-Ref: #428')"
arm bare1299  "$(m 'Issue-Ref: #1299')"
arm bare_lc   "$(m 'issue-ref: #428')"

# --- 2. qualified, and the absences the existing law tolerates -----------
arm qualified   "$(m 'Issue-Ref: leshchenko1979/opencrabs#1295')"
arm qualified2  "$(m 'Issue-Ref: leshchenko1979/opencrabs-dev-factory#436')"
arm absent      "$(m 'body line only')"
arm sessiononly "$(m 'Session-Id: 00000000-0000-4000-8000-000000000001')"

# --- 3. comma lists, judged part by part ---------------------------------
arm mixed        "$(m 'Issue-Ref: leshchenko1979/opencrabs#1295, #1310')"
arm both_qual    "$(m 'Issue-Ref: leshchenko1979/opencrabs#1295, opencrabs#1310')"
arm two_bare     "$(m 'Issue-Ref: #1, #2')"
arm two_trailers "$(printf 'subject line\n\nIssue-Ref: #428\nIssue-Ref: #1299\n')"

# --- 4. shapes that LOOK like a bare number but are not one --------------
arm hash_word  "$(m 'Issue-Ref: #12a')"
arm hash_only  "$(m 'Issue-Ref: #')"
arm bare_num   "$(m 'Issue-Ref: 428')"

# --- 5. the stdin form (the helper reads $1, else stdin) ------------------
v="$(printf 'subject line\n\nIssue-Ref: #428\n' | oc_issue_ref_bare)"; rc=$?
say stdin_rc "$rc"; say stdin_out "$(printf '%s' "$v" | tr '\n' '|')"
'''


def _shim(scratch, name, real_git):
    """A ``git`` on PATH that fails ONLY ``interpret-trailers``.

    Every other subcommand execs the real binary, because that is the measured
    failure shape: the box's git is fine and the fork for the parse step is
    starved. Removing git entirely would prove something weaker.
    """
    d = scratch.path / name
    d.mkdir(parents=True, exist_ok=True)
    g = d / "git"
    g.write_text(
        "#!/usr/bin/env bash\n"
        "for a in \"$@\"; do\n"
        "  case \"$a\" in\n"
        "    interpret-trailers) printf 'fatal: could not fork: Resource "
        "temporarily unavailable\\n' >&2; exit 128 ;;\n"
        "  esac\n"
        "done\n"
        "exec %s \"$@\"\n" % real_git)
    g.chmod(0o755)
    return d


def _say(res):
    out = {}
    for line in res.out.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


@pytest.fixture
def real_git():
    path = shutil.which("git")
    assert path, "no git on this box — every arm here would be vacuous"
    return path


@pytest.fixture
def arms(scratch, real_git, run_tool):
    p = scratch.path / "bare-arms.sh"
    p.write_text(ARMS_SCRIPT)
    res = run_tool(["bash", str(p), str(cf.TOOLS_DIR)], timeout=60)
    return _say(res)


def test_a_bare_issue_ref_fires_on_the_three_measured_offender_shapes(arms):
    """Claim 1: the three commits that landed wrong would have been refused."""
    for name, quoted in (("bare428", "Issue-Ref: #428"),
                         ("bare1299", "Issue-Ref: #1299"),
                         ("bare_lc", "issue-ref: #428")):
        assert arms.get(name + "_rc") == "0", (
            "a bare Issue-Ref did not fire on %s (rc=%s) — the exact defect "
            "0c499562b / a926d4d38 / 2faa5a962 landed with: %r"
            % (name, arms.get(name + "_rc"), arms))
        assert quoted in arms.get(name + "_out", ""), (
            "the offending trailer was not quoted verbatim for %s, so a "
            "refusal could not name it: %r" % (name, arms.get(name + "_out")))


def test_a_qualified_issue_ref_does_not_fire(arms):
    """Claim 2a, the positive control on the other side: qualified is clean."""
    for name in ("qualified", "qualified2"):
        assert arms.get(name + "_rc") == "1", (
            "a slug-qualified Issue-Ref fired (rc=%s) — the check would refuse "
            "every CORRECT citation: %r" % (arms.get(name + "_rc"), arms))
        assert arms.get(name + "_out", "") == "", (
            "a qualified ref still printed a bare-trailer line: %r"
            % arms.get(name + "_out"))


def test_an_absent_issue_ref_does_not_fire(arms):
    """Claim 2b: absence is NOT this hole — the existing law tolerates it.

    ``oc-commit --session-id-only`` (``#728``) emits ``Session-Id`` alone with
    no Issue-Ref, and ``tools/lib/oc_claims.py`` accepts it; the 2026-12-09
    standalone law calls the trailer the author's own duty rather than a
    machine requirement. So rc 1 for both an empty trailer block and a
    Session-Id-only message — asserting rc 0 here would mean the fix invented a
    rule the fleet never had.
    """
    for name in ("absent", "sessiononly"):
        assert arms.get(name + "_rc") == "1", (
            "a message with NO Issue-Ref fired (rc=%s) — absence is a separate "
            "question the existing law tolerates: %r"
            % (arms.get(name + "_rc"), arms))
        assert arms.get(name + "_out", "") == "", \
            "an absent Issue-Ref still printed something: %r" % arms.get(name + "_out")


def test_a_comma_list_is_judged_part_by_part(arms):
    """Claim 3: one qualified part may not launder a bare sibling.

    ``parse_issue_ref_value`` in ``tools/lib/oc_claims.py`` already splits on
    commas; a ``#N`` carrying a slug is a citation, a bare ``#N`` autolinks.
    """
    assert arms.get("mixed_rc") == "0", (
        "`leshchenko1979/opencrabs#1295, #1310` did not fire — the bare second "
        "part autolinks to the fork's issue 1310 (%r)" % (arms,))
    assert "Issue-Ref: leshchenko1979/opencrabs#1295, #1310" in arms.get("mixed_out", ""), (
        "the WHOLE trailer line must be quoted (that is what the lane has to "
        "rewrite): %r" % arms.get("mixed_out"))
    assert arms.get("both_qual_rc") == "1", (
        "a comma list whose parts are ALL slug-qualified fired: %r" % (arms,))
    # ONE line per OFFENDING TRAILER, not per offending part: `#1, #2` is one
    # trailer with two bare parts, and quoting it twice would read as two
    # separate defects. (The shell arm folds newlines to `|`, and command
    # substitution already stripped the trailing one, so N lines have N-1.)
    assert arms.get("two_bare_out", "").count("|") == 0, (
        "`Issue-Ref: #1, #2` should be reported once, not once per part: %r"
        % arms.get("two_bare_out"))
    # ...but two SEPARATE bare trailers are two lines, so neither is hidden.
    assert arms.get("two_trailers_out", "").count("|") == 1, (
        "two bare Issue-Ref trailers collapsed into one line: %r"
        % arms.get("two_trailers_out"))


def test_a_lookalike_is_not_a_bare_reference(arms):
    """Lookalikes must not fire: the digits test is on the WHOLE value.

    A predicate that fired on any ``#`` would refuse ``#12a`` and a bare ``#``,
    which are not GitHub references at all, and ``428`` without a ``#`` is a
    word, not a citation. Three false-positive shapes, one leg.
    """
    for name in ("hash_word", "hash_only", "bare_num"):
        assert arms.get(name + "_rc") == "1", (
            "%s fired — a lookalike that is not a bare `#N` reference (rc=%s): "
            "%r" % (name, arms.get(name + "_rc"), arms))


def test_the_stdin_form_works(arms):
    """The helper reads ``$1``, else stdin — same contract as its neighbour."""
    assert arms.get("stdin_rc") == "0" and "Issue-Ref: #428" in arms.get("stdin_out", ""), (
        "the stdin form regressed: %r" % (arms,))


def test_a_failed_interpret_trailers_is_rc_3_never_a_clean_answer(
        scratch, real_git, run_tool):
    """Claim 4, the #266 discriminator: git fails -> rc 3 and NO output.

    A predicate that returned 1 (clean) on a failed parse would report every
    commit on the branch as properly cited — the exact green-looking answer to
    a question it could not ask. Every arm is asserted, and the output is
    asserted EMPTY so "rc 3 with a stale value" cannot pass.
    """
    p = scratch.path / "bare-arms2.sh"
    p.write_text(ARMS_SCRIPT)
    shim = _shim(scratch, "bare-shim", real_git)
    res = run_tool(["bash", str(p), str(cf.TOOLS_DIR)], timeout=60,
                   env={"PATH": "%s:%s" % (shim, os.environ.get("PATH", ""))})
    got = _say(res)
    for name in ("bare428", "qualified", "absent", "mixed"):
        assert got.get(name + "_rc") == "3", (
            "with interpret-trailers failing, %s reported rc=%s — the trailer "
            "set was unreadable and must say so (#266): %r"
            % (name, got.get(name + "_rc"), got))
        assert got.get(name + "_out", "") == "", (
            "%s emitted a value on a failed read: %r" % (name, got.get(name + "_out")))


def test_no_caller_pipes_the_predicate_and_it_has_one_definition(scratch):
    """Structural: one definition (#284), no caller-side pipe (#266).

    The pipe scan gets its own POSITIVE CONTROL — a synthetic caller line with a
    pipe — because a scanner that matches nothing reports a perfect score.
    """
    # exactly one definition, in the lib
    lib = (cf.TOOLS_DIR / "lib" / "oc-log.sh").read_text()
    assert len(re.findall(r"(?m)^oc_issue_ref_bare\(\)", lib)) == 1, \
        "oc_issue_ref_bare is not defined exactly once in tools/lib/oc-log.sh"
    body = lib[lib.index("oc_issue_ref_bare() {"):]
    body = body[:body.index("\n}")]
    assert "interpret-trailers --parse 2>/dev/null)" in body and "|| return 3" in body, \
        "the helper no longer reports rc 3 when git interpret-trailers fails"
    assert "return 3" in body and "return 0" not in body, \
        "the helper must carry the extraction itself and report rc 3 on failure"

    # the positive control: this line WOULD be flagged
    probe = 'x="$(oc_issue_ref_bare "$m" | tr -d " ")"'
    assert re.search(r"(?<!\|)\|(?!\|)", probe.split("oc_issue_ref_bare", 1)[1]), \
        "the pipe detector cannot see a piped call — the scan below proves nothing"

    offenders = []
    for dirpath, dirnames, filenames in os.walk(cf.TOOLS_DIR):
        dirnames[:] = [d for d in dirnames
                       if d not in ("__pycache__", ".pytest_cache", "tests")]
        for fn in filenames:
            if fn.endswith((".bak", ".pyc", "~", ".md")):
                # `.md` is DOCUMENTATION, not a caller: RC-CONTRACT.md and the
                # skill docs NAME both helpers inside markdown tables, whose
                # `|` is a column separator and not a pipeline. Scanning them
                # would flag prose (measured 2026-12-28: the #436 row itself
                # reddened this leg) and the tempting repair would be to
                # delete the guard. A pipe in an executable line is the trap
                # #266 measured; a table row is not one.
                continue
            fp = os.path.join(dirpath, fn)
            try:
                with open(fp, encoding="utf-8", errors="ignore") as f:
                    for n, line in enumerate(f, 1):
                        if "oc_issue_ref_bare" not in line:
                            continue
                        if line.lstrip().startswith("#"):
                            continue
                        if "oc_issue_ref_bare()" in line:
                            continue          # the definition
                        if re.search(r"(?<!\|)\|(?!\|)",
                                     line.split("oc_issue_ref_bare", 1)[1]):
                            offenders.append("%s:%d: %s"
                                             % (os.path.relpath(fp, cf.TOOLS_DIR),
                                                n, line.strip()))
            except OSError:
                continue
    assert not offenders, (
        "a caller pipes the predicate's output — a pipeline returns its LAST "
        "command's status, so a git failure (rc 3) would be masked into a clean "
        "answer (#266): %r" % offenders)
