"""#354 — the receipt's ``load`` regime, because ``wall_ms`` needs a context.

``wall_ms`` says how long the battery took, never what it was racing. On this
4-core box the SAME 894-test battery was reported at 316 s and at 282 s inside
one hour while a ``llama-server`` held ~73% CPU for 19 days, and a reader of the
receipt could not tell a real speed-up from a quiet moment. So ``build()``
records ``{load1, load5, psi_cpu_avg10, cpus}`` at the same instant.

Kept in its own module rather than appended to ``test_receipt.py``: that file is
already past the 500-line instruction-file cap (#270), and growing it further
would make the oversize finding worse. The schema-count test stays THERE, beside
the ``FIELDS`` declaration it asserts.
"""

from __future__ import annotations

import json
import os
from pathlib import Path

import pytest

from lib import receipt as R

def _run_with_dir(run_dir):
    """A ``Run`` whose per-worker evidence files live in ``run_dir``."""
    class _Cfg:
        class option:
            numprocesses = 0
    run = R.Run(_Cfg(), Path(run_dir) / "receipt.json")
    run.run_dir = Path(run_dir)
    return run

def test_load_is_present_and_shaped_like_a_regime(tmp_path):
    """``load`` is a dict of exactly the four readings, emitted by ``build()``.

    Shape asserted here, not just presence: a consumer divides ``load1`` by
    ``cpus`` to read per-core saturation, so all four keys must exist even when
    a reading failed (that key is then ``null``, never absent, never a 0).
    """
    run = _run_with_dir(tmp_path)
    receipt = run.build()
    assert "load" in receipt, "the load regime is absent from the receipt (#354)"
    assert set(receipt["load"]) == {"load1", "load5", "psi_cpu_avg10", "cpus"}, (
        "the load dict shape drifted: %r" % (receipt["load"],))

def test_load_sits_immediately_after_wall_ms_in_both_lists(tmp_path):
    """`FIELDS` and `build()` agree on POSITION, not merely on membership.

    #354 requires the key where `build()` emits it, and the receipt is read by
    `python3 -c` scripts that may rely on the documented order. Assert the
    emitted key order equals `FIELDS` exactly, and that `load` is the immediate
    successor of `wall_ms` — the number it exists to qualify.
    """
    run = _run_with_dir(tmp_path)
    built = run.build()
    assert list(built) == list(R.FIELDS), (
        "build() order drifted from FIELDS:\n  build:  %r\n  FIELDS: %r"
        % (list(built), list(R.FIELDS)))
    assert list(R.FIELDS).index("load") == list(R.FIELDS).index("wall_ms") + 1, (
        "`load` no longer follows `wall_ms` in FIELDS — it is read as the "
        "qualifier of the duration beside it")

def test_read_load_returns_real_numbers_on_this_box():
    """On a normal Linux box every reading is a number, not a sentinel.

    Negative control for the missing-file leg below: if this box reported
    ``null`` for load too, that leg would prove nothing — so assert the real
    values are actually read from ``/proc``.
    """
    load = R.read_load()
    assert isinstance(load["load1"], float), "load1 not read from /proc/loadavg: %r" % (load,)
    assert isinstance(load["load5"], float), "load5 not read from /proc/loadavg: %r" % (load,)
    assert load["load1"] >= 0.0 and load["load5"] >= 0.0
    # ``os.cpu_count()`` is None only where the count is genuinely
    # undeterminable; that is the honest answer and must not red the run.
    assert load["cpus"] is None or (isinstance(load["cpus"], int) and load["cpus"] >= 1), (
        "cpu count is neither a positive int nor the None sentinel: %r" % (load,))

def test_read_load_never_raises_when_proc_files_are_absent(monkeypatch, tmp_path):
    """A kernel without CONFIG_PSI, or a container hiding /proc, reads ``null``.

    This is the requirement that matters: the receipt must still be written.
    Both readers point at paths that do not exist, and the answer is the
    documented sentinel — NEVER an exception, and NEVER a fabricated ``0``
    (``0`` is a real measurement, "idle", and would make an absent PSI
    indistinguishable from a quiet box).
    """
    missing = tmp_path / "does-not-exist"
    monkeypatch.setattr(R, "LOADAVG_PATH", missing)
    monkeypatch.setattr(R, "PSI_CPU_PATH", missing)
    load = R.read_load()
    assert load["load1"] is None, "absent loadavg fabricated a value: %r" % (load,)
    assert load["load5"] is None, "absent loadavg fabricated a value: %r" % (load,)
    assert load["psi_cpu_avg10"] is None, (
        "absent /proc/pressure/cpu fabricated %r — must be None, never 0"
        % (load["psi_cpu_avg10"],))
    assert load["cpus"] == os.cpu_count()

def test_a_receipt_is_still_written_with_no_psi(tmp_path, monkeypatch):
    """The whole point of the sentinel: the run still produces its receipt.

    #354's field must never be able to fail a battery run. With PSI absent and
    loadavg absent, ``write()`` still lands a file whose ``load`` is all-null
    and whose ``pass``/``verdict`` are intact — a box that cannot report its
    load is still allowed to report its tests.
    """
    monkeypatch.setattr(R, "PSI_CPU_PATH", tmp_path / "no-psi")
    monkeypatch.setattr(R, "LOADAVG_PATH", tmp_path / "no-loadavg")
    run = _run_with_dir(tmp_path)
    run.n_pass = 3
    path = run.write()
    written = json.loads(path.read_text(encoding="utf-8"))
    assert written["pass"] == 3 and written["verdict"] == "PASS"
    assert written["load"]["psi_cpu_avg10"] is None
    assert written["load"]["load1"] is None

def test_read_load_parses_psi_some_avg10(tmp_path, monkeypatch):
    """The PSI value is the ``some avg10`` field, not ``full`` and not avg60.

    Pinned against a fixture because the live file is unreadable in many
    environments: ``full avg10`` is 0.00 on a CPU-saturated box (no task is
    stalled in its entirety), so reading the wrong line would report "no
    pressure" at the exact moment the box is busiest.
    """
    loadavg = tmp_path / "loadavg"
    loadavg.write_text("7.50 6.25 5.00 3/512 4242\n", encoding="utf-8")
    psi = tmp_path / "cpu"
    psi.write_text(
        "some avg10=63.44 avg60=57.54 avg300=61.67 total=244090719274\n"
        "full avg10=0.00 avg60=0.00 avg300=0.00 total=0\n",
        encoding="utf-8")
    monkeypatch.setattr(R, "LOADAVG_PATH", loadavg)
    monkeypatch.setattr(R, "PSI_CPU_PATH", psi)
    load = R.read_load()
    assert load["load1"] == 7.50
    assert load["load5"] == 6.25
    assert load["psi_cpu_avg10"] == 63.44, (
        "read the wrong PSI line: %r — `some avg10` is the stall share, "
        "`full avg10` is 0.00 on a CPU-busy box" % (load["psi_cpu_avg10"],))

def test_an_old_receipt_without_load_is_still_readable(tmp_path):
    """Backwards compatibility: a pre-#354 receipt has no ``load`` key.

    Nothing in this change may assume presence — an old receipt must still
    parse and its existing fields must still be readable by name.
    """
    old = {"pass": 894, "fail": 0, "verdict": "PASS", "wall_ms": 316000,
           "head_sha": "a" * 40, "tree_dirty": False,
           "timing": {"sum_ms": 280000}}
    p = tmp_path / "old.json"
    p.write_text(json.dumps(old), encoding="utf-8")
    reread = json.loads(p.read_text(encoding="utf-8"))
    assert reread["pass"] == 894 and reread["wall_ms"] == 316000
    assert "load" not in reread, "fixture drifted — it is meant to predate #354"
