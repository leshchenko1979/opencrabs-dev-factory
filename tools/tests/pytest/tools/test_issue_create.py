"""`oc-issue-create` create-failure reconciliation (factory #183).

THE DEFECT THIS PINS: `gh issue create` can return a NON-ZERO exit for an issue
GitHub DID create. Measured 2026-11-25 15:44:2x: the wrapper printed
`502 Bad Gateway`, exited 4, and #181 existed with `createdAt 15:44:26Z`. A lane
that follows Issue-first and re-runs on failure files a DUPLICATE.

The old code read only `gh`'s exit code, so every failure was indistinguishable
from every other. The fix reads the RECEIPT (the tracker) after a failed create
and separates three outcomes: CREATED-ANYWAY (exit 0, number reported),
NOT-CREATED (exit 4), UNDETERMINED (exit 6, state not established).

EVERY LEG RUNS AGAINST A STUB `gh` — this module must never file a real issue.
The stub is injected via `OC_ISSUE_CREATE_GH` (the tool's own seam) and
DISCRIMINATES: `issue create` fails while `api repos/.../issues?...` answers a
canned tracker, which is exactly the production asymmetry.

Non-vacuity: the positive leg asserts exit 0 AND the issue number on stdout AND
that the declarations were still recorded; the control leg proves the SAME stub
with a tracker that does NOT contain the title yields exit 4 (so the 0 above is
the reconciliation, not a stub that answers 0 to everything).
"""

from __future__ import annotations

import os
import stat
import time

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-issue-create")
TITLE = "fix(tools): a create that GitHub landed while gh said 502"


def _stub_gh(tmp_path, *, create_out: str, create_rc: int,
             tracker_rows: list[tuple[int, str, str]] | None,
             tracker_rc: int = 0):
    """A `gh` that fails `issue create` and answers a canned REST tracker.

    `tracker_rows` is [(number, created_at, title)]; None makes the REST read
    fail (the UNDETERMINED arm). Every other subcommand answers rc 0 so the
    pre-create legs (assignee verification, candidate lookup) do not interfere.
    """
    bindir = tmp_path / "bin"
    bindir.mkdir(exist_ok=True)
    gh = bindir / "gh"
    gh.write_text(
        "#!/bin/sh\n"
        'case "$1" in\n'
        '  issue) case "$2" in\n'
        "           list) echo '[]' ;;\n"
        "           create) printf '%s\\n' \"$OC_STUB_CREATE_OUT\" >&2; exit \"$OC_STUB_CREATE_RC\" ;;\n"
        "           # `gh issue comment <N> -R <slug> --body-file <f>`: record the\n"
        "           # BODY, so the leg can assert the declaration really landed.\n"
        "           comment) for a in \"$@\"; do prev=\"$cur\"; cur=\"$a\";\n"
        "                      [ \"$prev\" = \"--body-file\" ] && cat \"$cur\" >> \"$OC_STUB_COMMENT_LOG\";\n"
        "                    done; exit 0 ;;\n"
        "           *) exit 0 ;;\n"
        "         esac ;;\n"
        '  api) case "$2" in\n'
        "         */assignees/*) exit 0 ;;\n"
        '         *"issues?state=all"*) cat "$OC_STUB_TRACKER"; exit "$OC_STUB_TRACKER_RC" ;;\n'
        "         *) exit 1 ;;\n"
        "       esac ;;\n"
        "  *) exit 0 ;;\n"
        "esac\n"
    )
    gh.chmod(gh.stat().st_mode | stat.S_IEXEC)
    tracker = tmp_path / "tracker.json"
    if tracker_rows is None:
        tracker.write_text("")
    else:
        rows = ",".join(
            '{"number":%d,"created_at":"%s","title":"%s","pull_request":null}'
            % (n, c, t) for n, c, t in tracker_rows)
        tracker.write_text("[%s]" % rows)
    env = {
        "OC_ISSUE_CREATE_GH": str(gh),
        "OC_STUB_CREATE_OUT": create_out,
        "OC_STUB_CREATE_RC": str(create_rc),
        "OC_STUB_TRACKER": str(tracker),
        "OC_STUB_TRACKER_RC": str(tracker_rc),
        "OC_STUB_COMMENT_LOG": str(tmp_path / "comments.log"),
    }
    return env


def _run(run_tool, tmp_path, env, *args):
    full = dict(env)
    full["OC_TOOLS_NOLOG"] = "1"
    return run_tool([str(TOOL), *args], timeout=120, env=full)


def _iso_now() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def test_created_anyway_is_not_reported_as_a_failure(run_tool, tmp_path):
    """THE #183 LEG: gh rc=1 + the row IS on the tracker -> exit 0, number named.

    Before the fix this exited 4 (`gh issue create failed rc=1`), which is the
    instruction that makes a lane file a duplicate.
    """
    env = _stub_gh(tmp_path, create_out="502 Bad Gateway", create_rc=1,
                   tracker_rows=[(181, _iso_now(), TITLE)])
    res = _run(run_tool, tmp_path, env, "--title", TITLE, "--body", "x",
               "--no-parent", "standalone")
    assert res.rc == 0, "rc=%s (want 0: the issue EXISTS); out=%r err=%r" % (
        res.rc, res.out[-600:], res.err[-600:])
    assert "CREATED-ANYWAY" in res.out, res.out[-600:]
    assert "#181" in res.out, "the created number must be reported: %r" % res.out[-600:]
    assert "DO NOT RE-FILE" in res.out
    # The declarations were lost on the old rc-4 path too; reconciliation must
    # carry them through, or the gate's contract ("silence is impossible")
    # breaks on exactly the run where the create was flaky.
    comments = (tmp_path / "comments.log").read_text()
    assert "no parent derivable: standalone" in comments, comments


def test_control_same_stub_without_the_row_still_fails(run_tool, tmp_path):
    """NEGATIVE control: the SAME failing gh, tracker WITHOUT the title -> rc 4.

    Without this, the leg above could be satisfied by a stub that answers 0 to
    everything.
    """
    env = _stub_gh(tmp_path, create_out="502 Bad Gateway", create_rc=1,
                   tracker_rows=[(99, _iso_now(), "fix(tools): some other issue")])
    res = _run(run_tool, tmp_path, env, "--title", TITLE, "--body", "x",
               "--no-parent", "standalone")
    assert res.rc == 4, "rc=%s (want 4: the tracker was READ and holds no such row)" % res.rc
    assert "NOT-CREATED" in res.err, res.err[-600:]
    assert "Safe to re-file" in res.err
    assert not (tmp_path / "comments.log").exists(), "nothing must be recorded"


def test_unreadable_tracker_is_undetermined_not_failed(run_tool, tmp_path):
    """gh failed AND the tracker cannot be read -> rc 6, never a confident 4.

    A tool that cannot tell "failed" from "unknown" forces every caller to
    guess, and the guess is a duplicate.
    """
    env = _stub_gh(tmp_path, create_out="GraphQL: Something went wrong",
                   create_rc=1, tracker_rows=None, tracker_rc=1)
    res = _run(run_tool, tmp_path, env, "--title", TITLE, "--body", "x",
               "--no-parent", "standalone")
    assert res.rc == 6, "rc=%s (want 6: UNDETERMINED); err=%r" % (res.rc, res.err[-600:])
    assert "UNDETERMINED" in res.err, res.err[-600:]
    assert "LOOK BEFORE RE-FILING" in res.err
    assert "NOT-CREATED" not in res.err, "an unread tracker must never read as 'safe to re-file'"


def test_old_row_outside_the_window_is_not_created_anyway(run_tool, tmp_path):
    """A same-titled issue from LAST WEEK is not this create.

    Without the recency bound, any historical same-title issue would turn every
    real failure into a phantom success.
    """
    old = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 30 * 86400))
    env = _stub_gh(tmp_path, create_out="502 Bad Gateway", create_rc=1,
                   tracker_rows=[(7, old, TITLE)])
    res = _run(run_tool, tmp_path, env, "--title", TITLE, "--body", "x",
               "--no-parent", "standalone")
    assert res.rc == 4, "rc=%s (want 4: an old same-title row is not this create)" % res.rc
    assert "NOT-CREATED" in res.err, res.err[-600:]


def test_url_in_the_failed_output_is_read_as_the_receipt(run_tool, tmp_path):
    """gh printed the URL and THEN failed -> no network read needed, exit 0."""
    url = "https://github.com/leshchenko1979/opencrabs-dev-factory/issues/4242"
    env = _stub_gh(tmp_path, create_out="Creating issue in x\n" + url,
                   create_rc=1, tracker_rows=None, tracker_rc=1)
    res = _run(run_tool, tmp_path, env, "--title", TITLE, "--body", "x",
               "--no-parent", "standalone")
    assert res.rc == 0, "rc=%s; err=%r" % (res.rc, res.err[-600:])
    assert "CREATED-ANYWAY" in res.out and "#4242" in res.out, res.out[-600:]


def test_a_successful_create_is_unchanged(run_tool, tmp_path):
    """POSITIVE control on the untouched happy path: rc 0, number, no reconcile."""
    url = "https://github.com/leshchenko1979/opencrabs-dev-factory/issues/5150"
    env = _stub_gh(tmp_path, create_out=url, create_rc=0,
                   tracker_rows=[(5150, _iso_now(), TITLE)])
    res = _run(run_tool, tmp_path, env, "--title", TITLE, "--body", "x",
               "--no-parent", "standalone")
    assert res.rc == 0, "rc=%s; err=%r" % (res.rc, res.err[-600:])
    assert "created #5150" in res.out, res.out[-600:]
    assert "CREATED-ANYWAY" not in res.out, "a clean create must not take the reconcile path"
