"""Deal the heaviest legs first — read from the LAST run's own receipt.

WHY THIS EXISTS
---------------
xdist hands items to workers in COLLECTION order and never predicts duration.
So the heaviest leg gets dealt late, and it then sets the wall clock by itself
while three workers sit idle. Measured 2026-12-07 on the committed receipt
(``bca`` at ``dc1a1445d``, 552 s wall)::

    201.15 s  tools/test_tool_wrappers.py::test_tool_selftest[oc-ship-watch]
     86.45 s  tools/test_health.py::test_selftest_passes
     81.80 s  tools/test_tool_wrappers.py::test_tool_selftest[oc-drift-check]

``oc-ship-watch`` is 13.5% of the whole run's leg-sum in ONE leg, and it was
dealt somewhere in the middle. Longest-processing-time-first is the standard
answer, and it is optimal-ish for makespan: put the biggest job in first so it
runs while everything else fills the remaining workers.

WHY IT IS NOT A COST TABLE
--------------------------
This module holds NO numbers. Every weight comes from ``timing.slowest`` in the
receipt the previous run WROTE, so it is re-measured by every full battery and
cannot go stale. A hand-typed table (the ``SLOT_WEIGHT`` this corpus deleted, and
the ``_HEAVY_FIRST`` typed two hours later) is a second copy of data the run
already produces, and it drifts the moment a tool grows.

WHAT IT CANNOT DO (the failure mode that killed the old scheduler)
-----------------------------------------------------------------
The old bin-packer assigned legs to NAMED groups, so a missing row dealt a leg
at its TIMEOUT BOUND and pinned a whole worker. This does not assign anything:
it sorts a list. A stale or missing weight costs a few seconds of suboptimal
ordering and nothing else — never a worker, never a red.

FAIL-SAFE
---------
No receipt, unreadable receipt, unexpected schema, or a nodeid that no longer
exists: the weight is simply unknown, and unknown items keep their original
relative order after the known-heavy ones. ``OC_PYTEST_NO_ORDER=1`` disables it
outright, which is how a leg proves the ordering is load-bearing.
"""

from __future__ import annotations

import json
import os
from pathlib import Path

# The nodeids are exact pytest node ids; a renamed test simply stops matching
# and falls back to unknown, which is the safe direction.
ENV_OFF = "OC_PYTEST_NO_ORDER"


def weights_from(receipt_path: Path) -> dict:
    """``{nodeid: seconds}`` from the receipt's ``timing.slowest`` rows.

    Empty dict on ANY problem — this function must never be able to red a run.
    """
    try:
        data = json.loads(Path(receipt_path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    if not isinstance(data, dict):
        return {}
    timing = data.get("timing")
    if not isinstance(timing, dict):
        return {}
    rows = timing.get("slowest")
    if not isinstance(rows, list):
        return {}
    out = {}
    for row in rows:
        if not isinstance(row, dict):
            continue
        nid, ms = row.get("title"), row.get("ms")
        if isinstance(nid, str) and isinstance(ms, (int, float)) and ms > 0:
            out[nid] = ms / 1000.0
    return out


def reorder(items, weights: dict) -> list:
    """Heaviest KNOWN leg first; everything else keeps its original order.

    A stable partition, not a full sort: an item with no weight is not evidence
    of being fast, so it is not pushed to the back of the run — it keeps the
    collection order it always had, after the known-heavy head.
    """
    if not weights:
        return list(items)
    known, rest = [], []
    for item in items:
        (known if getattr(item, "nodeid", None) in weights else rest).append(item)
    known.sort(key=lambda it: -weights[it.nodeid])
    return known + rest


def apply(config, items) -> int:
    """Reorder ``items`` in place from the previous receipt. Returns the count moved.

    Called from ``pytest_collection_modifyitems`` in the CONTROLLER, which is
    where xdist decides dispatch order.
    """
    if os.environ.get(ENV_OFF) == "1":
        return 0
    from lib import receipt as _receipt

    weights = weights_from(_receipt.DEFAULT_RECEIPT)
    if not weights:
        return 0
    new = reorder(items, weights)
    moved = sum(1 for a, b in zip(items, new) if a is not b)
    items[:] = new
    return moved
