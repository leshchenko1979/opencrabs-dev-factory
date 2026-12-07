"""The heaviest-first deal: its contract, its controls, and its fail-safe.

WHY THESE LEGS EXIST
--------------------
``lib/lastrun.py`` reorders collection so the longest leg from the PREVIOUS run
is dealt first. Measured 2026-12-07: ``oc-ship-watch`` is 201 s of a 552 s
battery (36% of the wall clock in one leg) and was dealt mid-run, so it owned
the tail while three workers idled.

An ordering change is invisible when it is wrong: the battery is still green,
the tests still pass, and only the wall clock differs — which on this box is
dominated by contention and swings 5x between identical runs. So the ordering
needs legs that assert the ORDER ITSELF, not the wall clock. A wall-clock leg
here would be a coin flip wearing a receipt.

WHAT IS DELIBERATELY NOT ASSERTED
---------------------------------
No timing. Not "the battery is faster", not "the leg finishes sooner". Those
depend on box load and would make a green gate hostage to a sibling lane's
workload — the exact false-red generator the pytest header documents four
times. The property is the ORDER, and the order is deterministic.
"""

from __future__ import annotations

import json
from pathlib import Path

import pytest

from lib import lastrun as L


def _item(nodeid: str):
    """A stand-in carrying the ONE attribute ``reorder`` reads."""
    class _I:
        pass

    it = _I()
    it.nodeid = nodeid
    return it


def _receipt(tmp_path: Path, rows) -> Path:
    p = tmp_path / "battery-last.json"
    p.write_text(json.dumps({
        "timing": {
            "slowest": [
                {"n": i + 1, "title": t, "ms": ms, "start_ms": 0, "end_ms": ms}
                for i, (t, ms) in enumerate(rows)
            ]
        }
    }), encoding="utf-8")
    return p


# ---------------------------------------------------------------------------
# the contract
# ---------------------------------------------------------------------------
def test_the_heaviest_known_leg_is_dealt_first(tmp_path):
    """The whole point: biggest job first, so it overlaps the rest of the run."""
    w = L.weights_from(_receipt(tmp_path, [
        ("t.py::test_light", 2_000),
        ("t.py::test_heavy", 201_000),
        ("t.py::test_mid", 50_000),
    ]))
    got = [i.nodeid for i in L.reorder(
        [_item("t.py::test_light"), _item("t.py::test_mid"), _item("t.py::test_heavy")], w)]
    assert got == ["t.py::test_heavy", "t.py::test_mid", "t.py::test_light"]


def test_an_unweighted_leg_keeps_its_collection_order(tmp_path):
    """A leg with no measurement is NOT evidence of being fast.

    It must not be pushed to the back of the run: unknown duration is not the
    same claim as short duration, and the legs missing from a receipt's
    ``slowest`` list are exactly the ones nobody has measured.
    """
    w = L.weights_from(_receipt(tmp_path, [("t.py::test_heavy", 201_000)]))
    items = [_item("a.py::x"), _item("b.py::y"), _item("t.py::test_heavy"),
             _item("c.py::z")]
    got = [i.nodeid for i in L.reorder(items, w)]
    assert got == ["t.py::test_heavy", "a.py::x", "b.py::y", "c.py::z"]


def test_reorder_is_total_and_loses_nothing(tmp_path):
    """Every item comes back exactly once — a reorder, never a filter."""
    w = L.weights_from(_receipt(tmp_path, [("t.py::h", 9_000)]))
    items = [_item("t.py::h")] + [_item("t.py::n%d" % i) for i in range(20)]
    out = L.reorder(items, w)
    assert len(out) == len(items)
    assert {id(i) for i in out} == {id(i) for i in items}


# ---------------------------------------------------------------------------
# the fail-safes — ordering must never be able to red a run
# ---------------------------------------------------------------------------
@pytest.mark.parametrize("payload", [
    "not json at all",
    "{}",
    '{"timing": null}',
    '{"timing": {"slowest": "not-a-list"}}',
    '{"timing": {"slowest": [{"title": "x.py::y"}]}}',          # no ms
    '{"timing": {"slowest": [{"title": 7, "ms": 5}]}}',          # title not str
    '{"timing": {"slowest": [{"title": "x.py::y", "ms": -1}]}}',  # non-positive
])
def test_a_malformed_receipt_yields_no_weights_and_changes_nothing(tmp_path, payload):
    """Every unreadable shape degrades to "no weights", i.e. the old order."""
    p = tmp_path / "battery-last.json"
    p.write_text(payload, encoding="utf-8")
    assert L.weights_from(p) == {}
    items = [_item("a.py::1"), _item("b.py::2")]
    assert [i.nodeid for i in L.reorder(items, {})] == ["a.py::1", "b.py::2"]


def test_a_missing_receipt_is_not_an_error(tmp_path):
    """The first run on a fresh clone has no receipt — it must still collect."""
    assert L.weights_from(tmp_path / "absent.json") == {}


# ---------------------------------------------------------------------------
# the control — proving the wiring is load-bearing
# ---------------------------------------------------------------------------
def test_the_env_control_disables_the_reorder(monkeypatch):
    """``OC_PYTEST_NO_ORDER=1`` must restore collection order EXACTLY.

    This is the mutation control for the hook: with the switch on, the hook
    must move NOTHING. Without it, a leg that "passes" cannot distinguish
    "ordering worked" from "ordering never ran", which is the blind spot that
    let a stale cost table survive three audits.
    """
    monkeypatch.setenv(L.ENV_OFF, "1")
    items = [_item("a.py::1"), _item("b.py::2")]
    before = [i.nodeid for i in items]
    assert L.apply(object(), items) == 0
    assert [i.nodeid for i in items] == before
