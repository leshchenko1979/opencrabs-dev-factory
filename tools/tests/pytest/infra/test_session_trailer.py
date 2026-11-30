"""`oc_session_trailer` — rc 3 means "cannot READ", rc 0 + empty means "absent" (#266).

THE DEFECT. ``git interpret-trailers --parse`` was invoked at the CALL SITE, as
one stage of a pipeline that continued into ``sed``/``tr``. A pipeline reports
its LAST command's status, so git exiting 128 (fork starvation — this box runs
``pids.max=64``) produced an empty string, rc 0, and ``2>/dev/null`` discarded
the reason. ``oc-attrib`` then called the commit UNSIGNED and failed at its
FIRST MAPPING ASSERTION, which reads as a mapping bug when the cause is a
transient box condition; ``oc-fanout`` reported the site ``unowned``, notified
nobody, and returned 0 — a green-looking run answering a question it could not
ask.

The fix moved the extraction INSIDE the helper and gave the failure its own rc.
Four claims follow, one leg each:

1. With a working git the value semantics are unchanged: LAST trailer wins (the
   convention that replaced a ``head -1``/``tail -1`` split which let one
   message validate as signed and attribute as unsigned), no trailer is rc 0 +
   empty, and the stdin form still works.
2. When git cannot run, EVERY call reports rc 3 rather than an empty string —
   the discriminator, tested with a PATH ``git`` that fails only
   ``interpret-trailers`` (the measured shape: git exists and works, the parse
   step does not).
3. The caller-side pipe that hid the failure is gone: the negative control
   reproduces the masking (rc 0) with the old shape, and the shipped shape (bare
   assignment, NO pipefail) sees rc 3.
4. The acceptance arm from the issue — a live ``oc-fanout`` red leg with the
   shim on PATH exits 3, notifies nobody, and does NOT mark the run.

WHAT NEUTERS WHICH ARM — two fixes are in play and they are not the same fix.

  * The helper arms redden when the HELPER BODY goes back to the piped form:
    git's 128 then becomes an empty string at rc 0, everywhere.
  * The fan-out arm reddens when the CALL SITE goes back to the piped form
    (measured: rc 0, ``unowned=1``, notified 0 — the defect's own signature).

It does NOT redden when only the helper is reverted, and that is worth stating
rather than discovering later: ``oc-fanout`` runs ``set -uo pipefail`` at script
level, so once the call site reads the helper's status through a bare
assignment, a helper whose own pipeline fails is still caught. That is exactly
the issue's "a correctness property that holds by accident is the same defect
one level up" — the site was safe only because of a ``set`` three hundred lines
away, in a different concern. The ``set`` is also NOT in force in the shape the
deploy selftest uses (it sits after the ``OC_DEPLOY_FUNCS_ONLY`` early return),
and at the old sites the status was unobservable regardless of shell options,
because the helper's output was piped into ``sed``/``sort`` inside a here-string
substitution where nothing reads a status at all.

So the two arms together pin both halves: the helper must report, and the caller
must look.
"""

from __future__ import annotations

import os
import re
import shutil

import pytest

import conftest as cf

# The fan-out sandbox and its RED fixture live beside the fan-out section and are
# imported rather than re-derived, so the acceptance leg drives the REAL tool
# through the same wiring the shipped path does (the pytest root is on sys.path,
# which is why `import conftest` works here too).
import importlib.util as _ilu

_spec = _ilu.spec_from_file_location(
    "_fanout_section", cf.PYTEST_DIR / "tools" / "test_fanout.py")
_fanout_section = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(_fanout_section)
fanout_env = _fanout_section._env
fanout = _fanout_section.fanout          # fixtures, resolved by name
red_repo = _fanout_section.red_repo

HELPER_SCRIPT = r'''
set -u
. "$1/lib/oc-log.sh"
say() { printf '%s\n' "$1=$2"; }

# 1. LAST trailer wins — the load-bearing convention.
v="$(oc_session_trailer 'subject

Session-Id: first-1111
Session-Id: last-2222')"; rc=$?
say last_wins "$v"; say last_wins_rc "$rc"

# 2. no trailer at all -> rc 0 AND empty: a genuine "unsigned", not a failure.
v="$(oc_session_trailer 'subject

body only')"; rc=$?
say absent_value "$v"; say absent_rc "$rc"

# 3. the stdin form still works (the helper reads $1, else stdin).
v="$(printf 's\n\nSession-Id: cccc-3333\n' | oc_session_trailer)"; rc=$?
say stdin_value "$v"; say stdin_rc "$rc"

# 4. git cannot run -> rc 3. This is the whole point of the change.
v="$(oc_session_trailer 'subject

Session-Id: x')"; rc=$?
say unreadable_value "$v"; say unreadable_rc "$rc"
'''

MASK_SCRIPT = r'''
set -u
set +o pipefail          # oc-fanout's shape at its call sites: NO pipefail
. "$1/lib/oc-log.sh"

# NEGATIVE CONTROL — the naive caller-side pipe hides the failure completely.
masked="$(oc_session_trailer 'Session-Id: x' | tr -d '[:space:]')"; mrc=$?
printf 'masked_rc=%s\n' "$mrc"

# THE SHIPPED SHAPE — bare assignment, rc read straight off it.
bare="$(oc_session_trailer 'Session-Id: x')"; brc=$?
printf 'bare_rc=%s\n' "$brc"
'''


def _shim(scratch, name, real_git):
    """A ``git`` on PATH that fails ONLY ``interpret-trailers``.

    Every other subcommand execs the real binary, because that is the measured
    failure shape: the box's git is fine and the fork for the parse step is
    starved. A leg that passed with git removed entirely would be proving
    something weaker.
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
    """``name=value`` lines the shell legs print -> dict (value may be empty)."""
    out = {}
    for line in res.out.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


@pytest.fixture
def real_git():
    path = shutil.which("git")
    assert path, "no git on this box — every leg here would be vacuous"
    return path


def test_helper_value_semantics_are_unchanged_with_a_working_git(
        scratch, real_git, run_tool):
    """Claim 1: the rc change must not disturb last-wins, absent, or stdin."""
    p = scratch.path / "helper-arms.sh"
    p.write_text(HELPER_SCRIPT)
    res = run_tool(["bash", str(p), str(cf.TOOLS_DIR)], timeout=60)
    got = _say(res)
    assert got.get("last_wins") == "last-2222" and got.get("last_wins_rc") == "0", \
        "last-trailer-wins or its rc broke with a working git: %r" % (got,)
    assert got.get("absent_value") == "" and got.get("absent_rc") == "0", \
        "a message with no trailer is NOT a failure, but: %r" % (got,)
    assert got.get("stdin_value") == "cccc-3333" and got.get("stdin_rc") == "0", \
        "the stdin form regressed: %r" % (got,)
    assert got.get("unreadable_rc") == "0", \
        "a working git reported 'cannot read' — rc 3 must mean git FAILED"


def test_a_failed_interpret_trailers_is_rc_3_everywhere_never_an_empty_string(
        scratch, real_git, run_tool):
    """Claim 2, the discriminator: git fails -> rc 3 on every call.

    A fix that returned 3 unconditionally reddens the leg above; a fix that kept
    the empty-string-on-failure shape reddens this one. The values are asserted
    empty as well, so "rc 3 and a stale value" cannot pass.
    """
    p = scratch.path / "helper-arms2.sh"
    p.write_text(HELPER_SCRIPT)
    shim = _shim(scratch, "trailer-shim", real_git)
    res = run_tool(["bash", str(p), str(cf.TOOLS_DIR)], timeout=60,
                   env={"PATH": "%s:%s" % (shim, os.environ.get("PATH", ""))})
    got = _say(res)
    for leg in ("last_wins", "absent", "stdin", "unreadable"):
        assert got.get(leg + "_rc") == "3", (
            "with interpret-trailers failing, %s reported rc=%s — the trailer "
            "set was unreadable and must say so (#266): %r"
            % (leg, got.get(leg + "_rc"), got))
    assert got.get("last_wins") == "" and got.get("unreadable_value") == "", \
        "a failed read emitted a value anyway: %r" % (got,)


def test_the_caller_pipe_that_masked_git_is_gone_and_the_helper_owns_extraction(
        scratch, real_git, run_tool):
    """Claim 3, negative control + structural: the trap was the CALLER's pipe.

    The negative control is not decoration. Without it, "the shipped shape sees
    rc 3" could be satisfied by a shell that simply propagates statuses; with
    it, the SAME shell prints rc 0 for the old shape, so the only difference
    between the two lines is where the pipe sits.
    """
    p = scratch.path / "mask-arms.sh"
    p.write_text(MASK_SCRIPT)
    shim = _shim(scratch, "trailer-shim2", real_git)
    res = run_tool(["bash", str(p), str(cf.TOOLS_DIR)], timeout=60,
                   env={"PATH": "%s:%s" % (shim, os.environ.get("PATH", ""))})
    got = _say(res)
    assert got.get("masked_rc") == "0", (
        "the negative control did not reproduce the masking (%r) — without it "
        "this leg cannot show the caller-side pipe was the defect" % (got,))
    assert got.get("bare_rc") == "3", (
        "the shipped call shape (bare assignment, no pipefail) did NOT see rc 3 "
        "— the helper's status is still being swallowed (#266): %r" % (got,))

    # Structural half: the extraction lives in the helper and no caller may pipe
    # its output again. A `| sed`/`| tail` INSIDE the helper is the extraction;
    # the same pipe one line out is the bug.
    src = (cf.TOOLS_DIR / "lib" / "oc-log.sh").read_text()
    body = src[src.index("oc_session_trailer() {"):]
    body = body[:body.index("\n}")]
    assert "interpret-trailers --parse 2>/dev/null)" in body and \
        "|| return 3" in body, \
        "the helper no longer reports rc 3 when git interpret-trailers fails"
    assert "tail -1" in body, \
        "the helper no longer extracts (last-trailer-wins) itself"

    offenders = []
    for tool in ("oc-attrib", "oc-verify-order", "oc-fanout"):
        for n, line in enumerate(cf.tool_path(tool).read_text().splitlines(), 1):
            if line.lstrip().startswith("#") or "oc_session_trailer" not in line:
                continue
            # a PIPE, not the `||` that carries the rc — `||` is the fix
            if re.search(r"(?<!\|)\|(?!\|)", line.split("oc_session_trailer", 1)[1]):
                offenders.append("%s:%d: %s" % (tool, n, line.strip()))
    assert not offenders, (
        "a caller pipes the helper's output again — a pipeline returns its LAST "
        "command's status, so a git failure is masked (#266): %r" % offenders)


def test_oc_fanout_red_leg_dies_rc_3_without_pipefail_and_notifies_nobody(
        fanout, red_repo, gh_stub, scratch, real_git, run_tool):
    """Claim 4 — the acceptance arm from the issue: the caller the naive fix misses.

    This is the caller the issue's comment singles out, and the reason it is the
    acceptance arm: ``oc-fanout`` decides for itself whether a trailer failure is
    visible. ``set -uo pipefail`` sits AFTER the ``OC_DEPLOY_FUNCS_ONLY`` early
    return, so it is absent in the sourced shape the deploy selftest drives these
    functions in, and at the old sites the helper's output was piped into
    ``sed``/``sort`` inside a here-string substitution, where no status is read
    under ANY shell option. Pre-fix, with interpret-trailers failing, the red leg
    blamed nothing, counted the site ``unowned``, notified zero lanes and returned
    0 — a green-looking run answering a question it could not ask.

    The neuter for THIS arm is the call-site shape, not the helper body (see the
    module docstring for why the helper alone does not redden it — measured, not
    assumed: reverting only the helper left this arm green, because the tool's
    own ``set -uo pipefail`` then caught the failure in the bare assignment).
    """
    (fanout / "red-head").write_text(red_repo.head + "\n")
    gh_stub(rules=[
        ("actions/runs/667/jobs",
         '{"jobs": [{"name": "Linux amd64 (build)", "conclusion": "failure",'
         ' "check_run_url": "https://api.github.com/repos/x/y/check-runs/9002"}]}', 0),
        ("check-runs/9002/annotations",
         '[{"path": "bad.txt", "start_line": 3}]', 0),
        ("actions/runs/667",
         '{"status": "completed", "conclusion": "failure", "head_sha": "%s"}'
         % red_repo.head, 0),
    ])
    shim = _shim(scratch, "trailer-shim-fanout", real_git)
    res = run_tool([str(cf.tool_path("oc-fanout")), "fanout", "--run", "667"],
                   timeout=180, cwd=red_repo,
                   env=fanout_env(fanout,
                                  OC_DEPLOY_REPO=str(red_repo),
                                  OC_DEPLOY_REMOTE=str(red_repo.bare),
                                  PATH="%s:%s" % (shim, os.environ.get("PATH", ""))))
    assert res.rc == 3, (
        "the red leg did not die rc 3 on an unreadable trailer set (rc=%s):\n%s"
        % (res.rc, res.combined[-1500:]))
    assert "unowned=1" not in res.combined, (
        "an instrument fault was reported as an unowned site — exactly the #266 "
        "defect:\n%s" % res.combined[-1500:])
    assert fanout.notify_log.read_text().strip() == "", (
        "a lane was notified on a run whose attribution never completed:\n%s"
        % fanout.notify_log.read_text())
    state = fanout.state.read_text() if fanout.state.exists() else ""
    assert '"667"' not in state, (
        "the run was MARKED despite dying — the next scan will not retry it: %s"
        % state)
