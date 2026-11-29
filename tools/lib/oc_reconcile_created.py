#!/usr/bin/env python3
"""Reconcile a failed `gh issue create` against the tracker (factory #183).

WHY THIS EXISTS
    `gh issue create` returns a NON-ZERO exit for issues GitHub DID create.
    Measured 2026-11-25 15:44:2x: the wrapper printed `502 Bad Gateway` and
    exited 4 while #181 existed with `createdAt 15:44:26Z`. A lane that follows
    Issue-first and re-runs on failure files a DUPLICATE.

    `oc-issue-create` therefore reads the RECEIPT (the tracker) after a failed
    create. This module is that read, split out for two reasons:

      * it keeps stdin free for the JSON body — a heredoc inside `$( ... )`
        silently REPLACES a piped stdin, which made the first in-shell version
        of this parser report "no match" on a tracker that had one;
      * it is directly unit-testable, without a stub `gh`.

CONTRACT (exit status, never stdout shape)
    0  a row matches -> the issue number is printed, nothing else
    1  the tracker was READ and holds no matching row  -> NOT-CREATED
    2  the body could not be parsed                    -> UNDETERMINED

    1 and 2 must stay distinct: "I looked and it is not there" and "I could not
    look" lead to opposite advice, and one of them is a duplicate filing.

Usage: oc_reconcile_created.py <title> <window-seconds>   (JSON array on stdin)
"""
from __future__ import annotations

import json
import sys
from datetime import datetime, timezone

# A small negative allowance absorbs clock skew between this box and GitHub. A
# row OLDER than the window is a different filing that happens to share a title.
SKEW_ALLOWANCE = 120


def parse_ts(value: str) -> datetime | None:
    if not value:
        return None
    try:
        return datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ").replace(
            tzinfo=timezone.utc)
    except ValueError:
        pass
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except Exception:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt


def find_created(rows, title: str, window: int, now: datetime | None = None):
    """Return the number of the matching issue, or None.

    A row matches when it is an ISSUE (not a PR), its title is EXACTLY `title`,
    and it was created inside `window` seconds of `now`. Newest-first input is
    assumed but not required; the first match wins.
    """
    now = now or datetime.now(timezone.utc)
    for row in rows:
        if not isinstance(row, dict):
            continue
        if row.get("pull_request") is not None:
            continue
        if row.get("title") != title:
            continue
        ts = parse_ts(row.get("created_at") or "")
        if ts is None:
            continue
        age = (now - ts).total_seconds()
        if -SKEW_ALLOWANCE <= age <= window:
            return row.get("number")
    return None


def main(argv) -> int:
    if len(argv) != 3:
        print("usage: oc_reconcile_created.py <title> <window-seconds>",
              file=sys.stderr)
        return 2
    title = argv[1]
    try:
        window = int(argv[2])
    except ValueError:
        window = 3600
    try:
        rows = json.load(sys.stdin)
    except Exception:
        return 2
    if not isinstance(rows, list):
        return 2
    num = find_created(rows, title, window)
    if num is None:
        return 1
    print(num)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
