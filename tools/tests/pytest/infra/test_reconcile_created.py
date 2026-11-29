"""`lib/oc_reconcile_created.py` — the create-failure reconciliation predicate.

The shell tool `oc-issue-create` calls this after a FAILED `gh issue create` to
decide which of three outcomes happened (factory #183): the row IS on the
tracker (CREATED-ANYWAY), the tracker was read and holds no such row
(NOT-CREATED), or the body could not be parsed (UNDETERMINED).

The predicate is a unit here rather than only a shell leg because the shell
version could not be trusted: a heredoc inside `$( ... )` REPLACES a piped
stdin, so the first in-shell parser read nothing and answered "no match" on a
tracker that had a match. These cases pin the three exit codes and the
recency/title/PR discriminations that make the answer trustworthy.
"""

from __future__ import annotations

import json
import subprocess
import sys
from datetime import datetime, timedelta, timezone

import pytest

import conftest as cf

MOD = cf.TOOLS_DIR / "lib" / "oc_reconcile_created.py"
TITLE = "fix(tools): a create that GitHub landed while gh said 502"

sys.dont_write_bytecode = True


@pytest.fixture(scope="module")
def mod():
    lib = str(cf.TOOLS_DIR / "lib")
    sys.path.insert(0, lib)
    try:
        import oc_reconcile_created
    finally:
        sys.path.remove(lib)
    return oc_reconcile_created


def _row(num, title=TITLE, age_s=60, pr=None):
    ts = datetime.now(timezone.utc) - timedelta(seconds=age_s)
    return {
        "number": num,
        "title": title,
        "created_at": ts.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "pull_request": pr,
    }


def _run(payload, title=TITLE, window=3600):
    return subprocess.run(
        [sys.executable, str(MOD), title, str(window)],
        input=payload, capture_output=True, text=True, timeout=60)


def test_module_parses():
    import ast
    ast.parse(MOD.read_text())


def test_recent_matching_row_is_created_anyway(mod):
    assert mod.find_created([_row(181)], TITLE, 3600) == 181


def test_old_row_is_not_this_create(mod):
    """A same-titled issue from LAST WEEK is a different filing."""
    assert mod.find_created([_row(7, age_s=30 * 86400)], TITLE, 3600) is None


def test_title_must_match_exactly(mod):
    """A near-miss title is not the row we created — substring matching here
    would turn a real failure into a phantom success."""
    assert mod.find_created([_row(9, title=TITLE + " (part 2)")], TITLE, 3600) is None


def test_a_pull_request_is_not_the_created_issue(mod):
    assert mod.find_created([_row(9, pr={"url": "x"})], TITLE, 3600) is None


def test_unparseable_timestamp_is_skipped_not_matched(mod):
    row = _row(9)
    row["created_at"] = "not-a-date"
    assert mod.find_created([row], TITLE, 3600) is None


def test_clock_skew_tolerance(mod):
    """A row 30 s in the FUTURE (box clock behind GitHub) still matches."""
    assert mod.find_created([_row(11, age_s=-30)], TITLE, 3600) == 11


# --- exit-code contract: the shell caller branches on these --------------------

def test_exit_0_and_the_number_on_stdout():
    res = _run(json.dumps([_row(181)]))
    assert res.returncode == 0, res.stderr
    assert res.stdout.strip() == "181"


def test_exit_1_when_the_tracker_was_read_and_has_no_match():
    res = _run(json.dumps([_row(9, title="fix(tools): some other issue")]))
    assert res.returncode == 1, "want 1 (NOT-CREATED), got %s" % res.returncode
    assert res.stdout == ""


def test_exit_2_when_the_body_is_not_json():
    """UNDETERMINED must be distinct from NOT-CREATED: one of the two leads a
    lane to re-file, and the wrong choice is a duplicate."""
    res = _run("502 Bad Gateway")
    assert res.returncode == 2, "want 2 (UNDETERMINED), got %s" % res.returncode


def test_exit_2_when_the_body_is_not_a_list():
    res = _run('{"message": "Bad credentials"}')
    assert res.returncode == 2, "want 2 (UNDETERMINED), got %s" % res.returncode


def test_usage_error_is_exit_2():
    res = subprocess.run([sys.executable, str(MOD)], input="[]",
                         capture_output=True, text=True, timeout=60)
    assert res.returncode == 2
