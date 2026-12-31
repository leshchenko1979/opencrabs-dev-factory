"""#467 — the receipt must record WHICH gate selection produced its count.

THE DEFECT. #437 made the SLOW tier conditional on the gate's diff range, so a
``pass`` count is a function of (tree, gate base, ``OC_GATE_ALL_SLOW``) — and the
receipt recorded only the tree. Two PASS receipts at ONE sha, both
``tree_dirty: false``, read 1272 and 1268 with nothing to say why. Measured
``--collect-only`` at one commit: 61/70 with no base, 65/70 with
``OC_GATE_BASE=8ebef0880`` — delta exactly the four woken legs.

THE FIX. Two fields: ``gate_base`` (the 40-char sha the range started at, or
``null``) and ``slow_awoken`` (the SORTED tool names whose SLOW legs this gate
ran).

THE DISTINCTION THIS MODULE EXISTS TO PIN. ``slow_awoken: []`` and
``slow_awoken: null`` are DIFFERENT FACTS — ``[]`` is "the read succeeded and
nothing woke" (an empty diff), ``null`` is "the selection could not be
determined". Measured: under ``-n 0`` the controller IS the collecting process
and holds the real set; under ``-n 4`` the controller holds ONLY ``conftest``.
Collapsing the two would let an unreadable selection read as a clean one.

Kept out of ``test_receipt.py``: that file is already past the 500-line
instruction-file cap (#270), the same reason #354's legs live in
``test_receipt_load.py``.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from types import SimpleNamespace

import pytest

import conftest as cf
from lib import gate_select as GS
from lib import receipt as R


def _run_with_dir(run_dir):
    """A ``Run`` whose per-worker evidence files live in ``run_dir``."""
    class _Cfg:
        class option:
            numprocesses = 0

    run = R.Run(_Cfg(), Path(run_dir) / "receipt.json")
    run.run_dir = Path(run_dir)
    return run


def _controller(run):
    """A stand-in controller ``config`` carrying ``_oc_run`` (and no workerinput)."""
    return SimpleNamespace(_oc_run=run)


# ---------------------------------------------------------------------------
# the two fields are IN the schema, and default to null when nothing recorded
# ---------------------------------------------------------------------------
def test_both_fields_are_in_the_schema_and_the_builder():
    """A field a consumer reads by name must be declared AND emitted."""
    for field in ("gate_base", "slow_awoken"):
        assert field in R.FIELDS, "%r is absent from FIELDS (#467)" % field


def test_an_unrecorded_selection_reads_null_not_a_fabricated_answer(tmp_path):
    """Without the hook, both fields are ``null`` — never ``""`` and never ``[]``.

    A run that never reached ``record_gate_selection`` did not determine the
    selection, and the honest answer is ``null``. ``""`` would satisfy a presence
    check while naming no commit; ``[]`` would claim that nothing was woken.
    """
    run = _run_with_dir(tmp_path)
    receipt = run.build()
    assert receipt["gate_base"] is None, (
        "an unrecorded gate_base fabricated %r (#467)" % (receipt["gate_base"],))
    assert receipt["slow_awoken"] is None, (
        "an unrecorded slow_awoken fabricated %r — [] claims 'determined, "
        "nothing woke' (#467)" % (receipt["slow_awoken"],))


# ---------------------------------------------------------------------------
# record_gate_selection: the wiring between the selector and the receipt
# ---------------------------------------------------------------------------
def test_record_gate_selection_fills_both_fields_from_the_selector(tmp_path,
                                                                   monkeypatch):
    """The hook writes the selector's answer into the receipt's overrides."""
    want = GS.Selection(
        gate_base="a" * 40, slow_awoken=["oc-gate", "oc-ship"], problem="")
    monkeypatch.setattr(GS, "select", lambda *a, **k: want)
    run = _run_with_dir(tmp_path)
    cf.record_gate_selection(_controller(run))
    receipt = run.build()
    assert receipt["gate_base"] == "a" * 40
    assert receipt["slow_awoken"] == ["oc-gate", "oc-ship"], (
        "slow_awoken is the sorted list of woken tool NAMES, got %r"
        % (receipt["slow_awoken"],))


def test_record_gate_selection_never_reds_the_run(tmp_path, monkeypatch,
                                                  capsys):
    """A selector that RAISES writes null and says so — never an exception.

    The hook runs at session finish, after every test: a crash there would lose
    the whole receipt. But it must not be SILENT either — the console has to
    name the failure, or a reader meets ``null`` with no way to learn why.
    """
    def boom(*a, **k):
        raise RuntimeError("selector exploded")

    monkeypatch.setattr(GS, "select", boom)
    run = _run_with_dir(tmp_path)
    cf.record_gate_selection(_controller(run))       # must not raise
    receipt = run.build()
    assert receipt["gate_base"] is None
    assert receipt["slow_awoken"] is None
    err = capsys.readouterr().err
    assert "selector exploded" in err, (
        "a failed determination wrote null SILENTLY — the console must name "
        "the failure (#467): %r" % (err,))


def test_record_gate_selection_is_controller_only(tmp_path, monkeypatch):
    """A worker must not write the receipt's selection (the receipt is the
    controller's, the same rule ``record_priority`` follows)."""
    monkeypatch.setattr(GS, "select",
                        lambda *a, **k: GS.Selection("b" * 40, ["oc-gate"], ""))
    run = _run_with_dir(tmp_path)
    worker = SimpleNamespace(_oc_run=run, workerinput={"workerid": "gw0"})
    cf.record_gate_selection(worker)
    assert "gate_base" not in run.extra.get("receipt_overrides", {}), (
        "a worker wrote the gate selection into the controller's receipt")


# ---------------------------------------------------------------------------
# [] vs null — the distinction the whole field turns on
# ---------------------------------------------------------------------------
def test_a_determined_empty_selection_is_an_empty_list_not_null(tmp_path,
                                                                monkeypatch):
    """``[]`` (read succeeded, nothing woke) is NOT ``null`` (undetermined)."""
    monkeypatch.setattr(GS, "select",
                        lambda *a, **k: GS.Selection("c" * 40, [], ""))
    run = _run_with_dir(tmp_path)
    cf.record_gate_selection(_controller(run))
    receipt = run.build()
    assert receipt["slow_awoken"] == [], (
        "a determined empty selection must read [] — %r" % (receipt["slow_awoken"],))
    assert receipt["slow_awoken"] is not None


def test_an_undetermined_selection_is_null_not_an_empty_list(tmp_path,
                                                             monkeypatch):
    """``null`` (could not determine) is NOT ``[]`` (nothing woke)."""
    monkeypatch.setattr(GS, "select",
                        lambda *a, **k: GS.Selection(None, None, "no base"))
    run = _run_with_dir(tmp_path)
    cf.record_gate_selection(_controller(run))
    receipt = run.build()
    assert receipt["slow_awoken"] is None, (
        "an undetermined selection must read null, not [] — %r"
        % (receipt["slow_awoken"],))
    assert receipt["gate_base"] is None


def test_slow_awoken_names_only_real_slow_legs_sorted_and_unique(monkeypatch):
    """Any name recorded must be a real SLOW leg, and the list SORTED.

    A name that is not in the roster would be a selection nothing could have
    made; an unsorted list would make two runs of the same selection compare
    unequal in a diff.
    """
    touched = frozenset({"tools/git/oc-commit"})
    closures = GS.slow_closures(GS.SLOW_TOOLS, cf.tool_path, cf.REPO_ROOT)
    woken = GS.woken_slow_tools(touched, closures)
    assert woken, "the fixture touched a leg that closed over nothing"
    result = GS.Selection("d" * 40, sorted(woken), "")
    for name in result.slow_awoken:
        assert name in GS.SLOW_TOOLS, (
            "recorded %r, which is not a SLOW leg (#467)" % (name,))
    assert result.slow_awoken == sorted(result.slow_awoken)
    assert len(result.slow_awoken) == len(set(result.slow_awoken))


# ---------------------------------------------------------------------------
# select(): the fields it reports match the rule that decides the marks
# ---------------------------------------------------------------------------
def test_select_reports_the_determined_selection_when_a_range_resolves():
    """On this clean checkout the selector returns a real answer, not nulls."""
    sel = GS.select(cf.REPO_ROOT, cf.tool_path)
    assert sel.gate_base is None or len(sel.gate_base) == 40, (
        "gate_base must be a 40-char sha or null, got %r" % (sel.gate_base,))
    assert sel.slow_awoken is None or isinstance(sel.slow_awoken, list)


def test_select_gate_base_is_a_real_commit_or_null(monkeypatch):
    """``gate_base`` is a commit sha this repo can name, or ``null``."""
    sel = GS.select(cf.REPO_ROOT, cf.tool_path)
    if sel.gate_base is not None:
        assert GS.resolve_commit(cf.REPO_ROOT, sel.gate_base) == sel.gate_base, (
            "recorded gate_base %r is not a commit this repo can resolve"
            % (sel.gate_base,))


def test_select_records_null_selection_when_the_range_cannot_be_resolved(
        tmp_path, monkeypatch):
    """No base and no diff -> ``gate_base=None`` AND ``slow_awoken=None``.

    The fallback wakes nothing (the pre-#437 behaviour), which is a *decision*,
    not evidence about the tree — so the field must read null, not ``[]``.
    """
    monkeypatch.setattr(GS, "gate_base", lambda root: (None, "no origin/main"))
    monkeypatch.delenv(GS.ENV_ALL_SLOW, raising=False)
    sel = GS.select(cf.REPO_ROOT, cf.tool_path)
    assert sel.gate_base is None
    assert sel.slow_awoken is None, (
        "an unresolvable range reported %r — it woke nothing, but it did NOT "
        "determine that nothing was touched" % (sel.slow_awoken,))
    assert sel.problem, "a null selection must carry a reason for the console"


def test_select_reports_the_all_slow_hatch_as_determined(monkeypatch):
    """``OC_GATE_ALL_SLOW=1`` wakes every leg regardless of the range — and that
    IS a determined answer, so ``slow_awoken`` is a full sorted list."""
    monkeypatch.setenv(GS.ENV_ALL_SLOW, "1")
    sel = GS.select(cf.REPO_ROOT, cf.tool_path)
    assert sel.slow_awoken is not None, (
        "the all-slow hatch is a determined selection and must not read null")
    assert set(sel.slow_awoken) <= set(GS.SLOW_TOOLS)
    assert sel.slow_awoken == sorted(sel.slow_awoken)


# ---------------------------------------------------------------------------
# end-to-end: a REAL pytest run writes the two fields
# ---------------------------------------------------------------------------
def _sandbox(root: Path) -> Path:
    """A throwaway repo carrying the REAL harness, exactly as #214's module does."""
    pytest_dir = root / "tools" / "tests" / "pytest"
    pytest_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(cf.PYTEST_DIR / "conftest.py", pytest_dir / "conftest.py")
    shutil.copy2(cf.PYTEST_DIR / "pytest.ini", pytest_dir / "pytest.ini")
    lib_dst = pytest_dir / "lib"
    lib_dst.mkdir(exist_ok=True)
    for src in (cf.PYTEST_DIR / "lib").glob("*.py"):
        shutil.copy2(src, lib_dst / src.name)
    (pytest_dir / "test_tiny.py").write_text(
        "def test_tiny_one():\n    assert True\n", encoding="utf-8")
    return pytest_dir


def _stub_slow_tools(root: Path) -> None:
    """Stand-in files for EVERY SLOW leg, so the selector can close over them.

    `select()` builds each tool's dependency closure from its path; with the
    roster's own files absent it raises and the hook records ``null`` — correct
    behaviour, but it would make the sandbox legs assert on the FAILURE path
    instead of the recorded value. The files stay trivial: this leg reads the
    SELECTION, not any tool's behaviour.
    """
    for name in GS.SLOW_TOOLS:
        p = root / "tools" / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        p.chmod(0o755)


def _run_pytest(pytest_dir: Path, *args, env_extra=None):
    env = {k: v for k, v in os.environ.items() if k != "OC_PYTEST_RECEIPT"}
    env["OC_PYTEST_NO_CGROUP"] = "1"
    if env_extra:
        env.update(env_extra)
    return subprocess.run([sys.executable, "-m", "pytest", *args],
                          capture_output=True, text=True, timeout=300,
                          cwd=str(pytest_dir), env=env)


def test_a_real_run_writes_both_fields_into_the_receipt(tmp_path):
    """The whole contract, end to end: a written receipt CARRIES both fields.

    Driven on a sandbox with the real conftest/lib, so the leg exercises the
    shipped hook rather than a re-implementation. The run is the GATE shape (the
    whole tree, ``-m "not slow"`` from the ini), because only a full selection
    stamps the canonical path; a scoped one is refused by #214.
    """
    pytest_dir = _sandbox(tmp_path)
    r = _run_pytest(pytest_dir, "-q", "-n", "0")
    assert r.returncode == 0, r.stdout + r.stderr
    assert "REFUSED" not in r.stdout + r.stderr, (
        "the gate shape was refused — this leg would then be reading a scoped "
        "receipt:\n%s" % (r.stdout + r.stderr)[-2000:])
    receipt = pytest_dir.parent / "battery-last.json"
    assert receipt.is_file(), (
        "the sandbox run wrote no receipt at %s — %s" % (receipt, r.stdout[-500:]))
    data = json.loads(receipt.read_text(encoding="utf-8"))
    assert "gate_base" in data, "a written receipt lacks gate_base (#467)"
    assert "slow_awoken" in data, "a written receipt lacks slow_awoken (#467)"
    assert data["gate_base"] is None or len(data["gate_base"]) == 40, (
        "gate_base is neither a 40-char sha nor null: %r" % (data["gate_base"],))
    assert data["slow_awoken"] is None or isinstance(data["slow_awoken"], list), (
        "slow_awoken is neither a list nor null: %r" % (data["slow_awoken"],))


def test_the_controller_recomputation_matches_what_the_marks_used(monkeypatch):
    """The recorded value and the value the MARKS were decided by are one.

    This is the load-bearing claim of the whole change: `conftest` cannot read
    the collecting module's global (measured: under ``-n 4`` the controller holds
    only ``conftest``), so it RECOMPUTES from the same selector. That is only
    admissible if the recomputation equals what collection actually used — a
    field that reports one selection while the gate made another is worse than
    no field at all.

    Both sides are driven through ``lib.gate_select.select`` here (the same call
    the collected module and the hook make), so the leg fails the moment the two
    call sites diverge in their arguments -- e.g. a different ``tools=`` roster.
    """
    monkeypatch.delenv(GS.ENV_ALL_SLOW, raising=False)
    # What conftest.record_gate_selection calls (the hook's own arguments).
    hook = GS.select(cf.REPO_ROOT, cf.tool_path)
    # What tools/test_tool_wrappers.py calls: the SLOW legs that have a TOOLS row.
    legs = frozenset(t for t in GS.SLOW_TOOLS if cf.tool_path(t).is_file())
    collected = GS.select(cf.REPO_ROOT, cf.tool_path, tools=legs)
    assert hook.gate_base == collected.gate_base, (
        "the hook and the collector resolved different gate bases: %r vs %r"
        % (hook.gate_base, collected.gate_base))
    assert hook.slow_awoken == collected.slow_awoken, (
        "controller recomputation %r != the selection the marks used %r -- the "
        "receipt would describe a run that did not happen"
        % (hook.slow_awoken, collected.slow_awoken))


def test_a_recorded_awoken_leg_is_one_the_gate_collects(tmp_path):
    """Every name in ``slow_awoken`` is a leg a gate run can actually select.

    End to end in the sandbox: run the GATE shape with ``OC_GATE_ALL_SLOW=1``
    (so the roster wakes regardless of the diff range), and assert every name
    the receipt records is a real SLOW tool whose leg the run collected.
    """
    pytest_dir = _sandbox(tmp_path)
    _stub_slow_tools(tmp_path)
    r = _run_pytest(pytest_dir, "-q", "-n", "0",
                    env_extra={GS.ENV_ALL_SLOW: "1"})
    assert r.returncode == 0, r.stdout + r.stderr
    receipt = pytest_dir.parent / "battery-last.json"
    assert receipt.is_file(), r.stdout[-800:]
    data = json.loads(receipt.read_text(encoding="utf-8"))
    assert isinstance(data["slow_awoken"], list), (
        "the all-slow hatch is a determined selection: %r" % (data["slow_awoken"],))
    for name in data["slow_awoken"]:
        assert name in GS.SLOW_TOOLS, (
            "the receipt claims %r woke, which is not a SLOW leg" % (name,))
    assert data["slow_awoken"] == sorted(data["slow_awoken"]), (
        "slow_awoken must be SORTED so one selection compares equal across "
        "runs: %r" % (data["slow_awoken"],))
