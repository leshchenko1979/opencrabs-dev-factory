"""Receipt shape, path contract, and write-path guards.

The canonical path is ``tools/tests/battery-last.json`` because ``oc-ledger sync``
hard-reads that file and nothing else. This module pins that contract, the 23-field
schema, and the controller-only write path.

The field list is asserted against ``lib.receipt.FIELDS`` itself, which is the
single declaration now that the shell harness is retired. Re-listing the names here
would be a second copy that drifts — the ``#111`` defect one layer out.
"""

from __future__ import annotations

import json
from pathlib import Path

import pytest

import conftest as cf
from lib import receipt as R


def test_receipt_has_twenty_five_fields():
    """The schema is 25 fields, and the list is the one the writer validates.

    18 were inherited from the shell harness; ``head_sha`` and ``run_id`` were
    added by #234 so the pass count travels with the tree it graded,
    ``tree_dirty`` by #151 because a COMMIT is not a TREE (a run on a dirty
    checkout of X and a run on clean X share a ``head_sha`` and differ in the
    only way that matters to a reader), ``retried`` by #267 because a leg
    that failed once on box load and passed on the declared retry is GREEN and
    must stay green — while the fact that it took two attempts has to be in the
    artifact the version-bump gate reads, or the gate learns to lie — ``load``
    by #354 because ``wall_ms`` is uninterpretable without knowing what else
    the box was running, and ``gate_base``/``slow_awoken`` by #467 because a
    count is not a property of the tree alone: #437 made the expensive tier
    conditional on the gate's DIFF RANGE, so two runs at one sha can select
    differently and the receipt must say which selection it made.
    """
    assert len(R.FIELDS) == 25, (
        "the receipt schema is %d fields (%s) — consumers read it by name"
        % (len(R.FIELDS), list(R.FIELDS)))

def test_receipt_names_the_tree_it_graded():
    """#234: a count with no tree is unauditable, and `oc-ledger sync` refuses it.

    Asserted as the three-way contract the consumer keys on, not merely as "the
    keys exist": ``pass`` is the number, ``head_sha`` the 40-hex commit,
    ``run_id`` the run. ``sync`` reads exactly these to compose
    ``gate <n> passed @ sha <12> run <id>``, so a renamed or dropped field would
    leave it composing a row bound to nothing.
    """
    for field in ("pass", "head_sha", "run_id"):
        assert field in R.FIELDS, (
            "%r left the schema — oc-ledger sync binds the pass count to its "
            "tree through it (#234)" % field)

def test_head_sha_is_a_real_commit_or_empty(tmp_path):
    """Never a placeholder: 40-hex from `rev-parse HEAD`, or ``""``.

    ``"unknown"`` would satisfy a presence check while naming no commit, so the
    reader must return ``""`` in every failure mode and `oc-ledger sync` must
    then refuse. This leg runs in the repo, where a sha IS available.
    """
    sha = R.read_head_sha()
    assert sha == "" or (len(sha) == 40 and all(c in "0123456789abcdef" for c in sha)), (
        "read_head_sha returned %r — not 40-hex and not the documented empty "
        "sentinel" % sha)

def test_read_head_sha_refuses_a_non_repo(tmp_path, monkeypatch):
    """NEGATIVE control: outside a checkout the answer is ``""``, not a guess."""
    monkeypatch.setattr(R, "REPO_ROOT", tmp_path)
    assert R.read_head_sha() == "", (
        "a non-git tree produced a head_sha — a fabricated tree is worse than "
        "no tree, because sync would quote it")

def test_run_id_is_never_empty(monkeypatch):
    """``run_id`` names THIS run, so there is always one to name.

    ``OC_RUN_ID``/``GITHUB_RUN_ID`` win when present; locally it is derived from
    the start stamp and pid. The consumer refuses an empty one, so an empty
    return here would make every local sync fail rc 5.
    """
    monkeypatch.delenv("OC_RUN_ID", raising=False)
    monkeypatch.delenv("GITHUB_RUN_ID", raising=False)
    local = R.read_run_id()
    assert local.startswith("local-"), "local run id shape: %r" % local
    monkeypatch.setenv("GITHUB_RUN_ID", "39281758213")
    assert R.read_run_id() == "39281758213"
    monkeypatch.setenv("OC_RUN_ID", "explicit-run")
    assert R.read_run_id() == "explicit-run", "OC_RUN_ID must outrank GITHUB_RUN_ID"


def test_canonical_path_is_the_version_bump_gate():
    """The receipt lands where ``oc-ledger sync`` looks, or the gate reads stale.

    ``sync`` dies rc 5 on a missing/stale/RED receipt and names the file in its
    message. If the writer moved the path, every bump would either fail or — worse,
    if the old file were left behind — succeed on a verdict nothing refreshed.
    """
    expected = cf.REPO_ROOT / "tools" / "tests" / "battery-last.json"
    assert R.DEFAULT_RECEIPT == expected, (
        "receipt path moved to %s — oc-ledger sync reads %s"
        % (R.DEFAULT_RECEIPT, expected))


def test_receipt_has_the_timing_object_shape(tmp_path):
    """``timing`` = {max_concurrency, section_count, sum_ms, slowest[<=10]}.

    Each slowest entry is ``{n, title, ms, start_ms, end_ms}`` — the shell
    harness's battery_timing_json emitted exactly these keys, and the receipt is
    the only place a reader can learn WHICH section cost the wall (58 of 68
    sections have no measured seconds in any other artifact).
    """
    class _Cfg:
        class option:
            numprocesses = 0
    run = R.Run(_Cfg(), tmp_path / "r.json")
    for i in range(14):
        run.add_row(1000.0 + i, 1000.5 + i, "test_mod.py::t%d" % i)
    run.n_pass = 14
    receipt = run.build()

    assert set(receipt) == set(R.FIELDS)
    timing = receipt["timing"]
    assert set(timing) == {"max_concurrency", "section_count", "sum_ms", "slowest"}
    assert timing["section_count"] == 14
    assert timing["max_concurrency"] == 1, "non-overlapping rows cannot overlap"
    assert timing["sum_ms"] == 7000, "14 rows x 500ms"
    assert len(timing["slowest"]) == 10, "slowest is capped at 10"
    for entry in timing["slowest"]:
        assert set(entry) == {"n", "title", "ms", "start_ms", "end_ms"}
        assert entry["ms"] == entry["end_ms"] - entry["start_ms"]


def test_timing_max_concurrency_measures_overlap(tmp_path):
    """Peak overlap, not duration sum: the direct test of "did the pool hold N"."""
    class _Cfg:
        class option:
            numprocesses = 3
    run = R.Run(_Cfg(), tmp_path / "r.json")
    # three overlapping [0,1000] rows
    run.add_row(0.0, 1.0, "a")
    run.add_row(0.1, 1.1, "b")
    run.add_row(0.2, 1.2, "c")
    # one later, alone
    run.add_row(5.0, 5.5, "d")
    assert run.timing()["max_concurrency"] == 3


def test_fail_rows_come_from_per_worker_files(tmp_path, monkeypatch):
    """A green worker must never erase a sibling's evidence (#517/#614, one out).

    The shell harness's single $FAIL_LOG was truncated by whoever started a run
    and removed on green; under N workers that would let one green worker destroy
    another's rows. Here: two per-worker files, concatenated by the controller.
    """
    class _Cfg:
        class option:
            numprocesses = 2
    run_dir = tmp_path / "rundir"
    run_dir.mkdir()
    (run_dir / "fails.gw0.jsonl").write_text(json.dumps("row from worker 0") + "\n")
    (run_dir / "fails.gw1.jsonl").write_text(json.dumps("row from worker 1") + "\n")
    run = R.Run(_Cfg(), tmp_path / "r.json")
    run.run_dir = run_dir

    rows, truncated = run.collected_fails()
    assert rows == ["row from worker 0", "row from worker 1"]
    assert truncated is False

    # A worker appends only to ITS OWN file.
    monkeypatch.setenv("PYTEST_XDIST_WORKER", "gw7")
    run.append_fail("row from worker 7")
    assert (run_dir / "fails.gw7.jsonl").is_file()
    assert "gw7" not in (run_dir / "fails.gw0.jsonl").read_text()


def test_fail_rows_are_capped_and_disclosed(tmp_path):
    """Bounded rows plus a truthful ``fail_rows_truncated`` flag."""
    class _Cfg:
        class option:
            numprocesses = 0
    run_dir = tmp_path / "rundir"
    run_dir.mkdir()
    many = [json.dumps("row %d" % i) for i in range(R.FAIL_ROWS_CAP + 5)]
    (run_dir / "fails.ctrl.jsonl").write_text("\n".join(many) + "\n")
    run = R.Run(_Cfg(), tmp_path / "r.json")
    run.run_dir = run_dir
    rows, truncated = run.collected_fails()
    assert len(rows) == R.FAIL_ROWS_CAP
    assert truncated is True


def test_receipt_refuses_field_drift(tmp_path):
    """Writing a receipt with a missing or extra field is an error, not a silent
    schema change that every consumer discovers later."""
    class _Cfg:
        class option:
            numprocesses = 0
    run = R.Run(_Cfg(), tmp_path / "r.json")
    run.extra["receipt_overrides"] = {"surprise": 1}
    with pytest.raises(AssertionError, match="receipt field drift"):
        run.write()


def test_receipt_is_controller_only():
    """The canonical path is guarded by ``hasattr(config, 'workerinput')``.

    Static, because the guard's WHOLE value is that it cannot be observed from a
    passing worker: an xdist worker that wrote the receipt would race the
    controller and the last writer would win, so the test has to read the code.
    """
    src = Path(R.__file__).read_text(encoding="utf-8")
    assert 'hasattr(config, "workerinput")' in src, (
        "the controller guard vanished — workers can now write the canonical receipt")
    fin = src[src.index("def pytest_sessionfinish"):]
    assert 'hasattr(config, "workerinput")' in fin, (
        "the guard is no longer in the WRITE path (sessionfinish)")


def test_collect_only_writes_no_receipt():
    """A collect-only run is not a verdict, so it must not overwrite a real one."""
    src = Path(R.__file__).read_text(encoding="utf-8")
    fin = src[src.index("def pytest_sessionfinish"):]
    assert 'collectonly' in fin, "a collect-only run can now clobber the last verdict"

# ---------------------------------------------------------------------------
# #151 — a receipt names its TREE, not only its commit
# ---------------------------------------------------------------------------
def test_tree_dirty_is_captured_at_configure_time_not_at_finish(tmp_path):
    """``tree_dirty`` answers "was the tree clean WHEN THE RUN STARTED".

    The defect #151 filed: ``head_sha`` names a commit, and two runs at the same
    commit — one clean, one with a working-tree edit — carry identical
    ``head_sha`` while measuring different code. ``tree_changed`` cannot stand
    in, because it compares the tools fingerprint ACROSS the run: an
    already-dirty tree reads ``false`` ("nothing moved"), which is true and
    useless.

    Pinned as a configure-time snapshot: the value is read in ``Run.__init__``,
    so a later mutation of the box cannot change it.
    """
    class _Cfg:
        class option:
            numprocesses = 0
    run = R.Run(_Cfg(), tmp_path / "r.json")
    assert isinstance(run.tree_dirty, bool), (
        "tree_dirty is %r — a receipt cannot carry a tri-state dirty flag"
        % (run.tree_dirty,))
    receipt = run.build()
    assert receipt["tree_dirty"] is run.tree_dirty, (
        "build() re-read the tree instead of reporting the configure-time "
        "snapshot — a run's dirt is a fact about its START")

def test_tree_dirty_reddens_when_the_reader_is_reverted(monkeypatch, tmp_path):
    """The field is only worth carrying if its READER discriminates.

    ``read_tree_dirty`` must return True on a tree with an uncommitted path and
    False on a clean one. Asserted against a REAL scratch repo rather than by
    monkeypatching subprocess, because the property that matters is "git status
    --porcelain is non-empty", and a stub cannot show that the invocation is
    right. The negative control (clean -> False) is what makes the positive one
    non-vacuous.
    """
    import subprocess
    repo = tmp_path / "t"
    repo.mkdir()
    subprocess.run(["git", "init", "-q", str(repo)], check=True, timeout=60)
    subprocess.run(["git", "-C", str(repo), "config", "user.email", "t@t"],
                   check=True, timeout=60)
    subprocess.run(["git", "-C", str(repo), "config", "user.name", "t"],
                   check=True, timeout=60)
    (repo / "a.txt").write_text("a\n")
    subprocess.run(["git", "-C", str(repo), "add", "-A"], check=True, timeout=60)
    subprocess.run(["git", "-C", str(repo), "commit", "-qm", "base"],
                   check=True, timeout=60)

    monkeypatch.setattr(R, "REPO_ROOT", repo)
    assert R.read_tree_dirty() is False, (
        "a clean checkout read as dirty — the flag would cry wolf on every run")

    (repo / "a.txt").write_text("changed\n")
    assert R.read_tree_dirty() is True, (
        "an uncommitted edit read as clean — this is the #151 defect: the "
        "receipt would name the commit and describe code that is not in it")

def test_an_unreadable_tree_is_reported_dirty_never_clean(monkeypatch, tmp_path):
    """Fail CLOSED: a tree we cannot inspect must not be certified clean.

    ``""`` is the empty sentinel for ``head_sha``; the equivalent polarity here
    is ``True``. A receipt that cannot prove cleanliness must not claim it,
    because the reader's next move is to trust the commit it names.
    """
    monkeypatch.setattr(R, "REPO_ROOT", tmp_path / "definitely-not-a-repo")
    assert R.read_tree_dirty() is True, (
        "a non-repo tree was certified CLEAN — fail-closed means dirty")

# ---------------------------------------------------------------------------
# #265 — the receipt is the run's own output, not evidence about the code
# ---------------------------------------------------------------------------
def _repo_with_tracked_receipt(tmp_path):
    """A scratch repo whose TRACKED tree carries the canonical receipt path.

    Real git for the same reason as the arm above: the property under test is
    what ``git status --porcelain`` PRINTS, and a stub cannot show that the
    invocation is right. ``neighbour.txt`` sits in the receipt's OWN directory,
    so the exclusion has to be path-exact — a directory-level exclusion would
    swallow it and read clean, which is the failure direction #265 warns about.
    """
    import subprocess
    repo = tmp_path / "t265"
    repo.mkdir()
    subprocess.run(["git", "init", "-q", str(repo)], check=True, timeout=60)
    subprocess.run(["git", "-C", str(repo), "config", "user.email", "t@t"],
                   check=True, timeout=60)
    subprocess.run(["git", "-C", str(repo), "config", "user.name", "t"],
                   check=True, timeout=60)
    rec = repo / R.RECEIPT_REL_PATH
    rec.parent.mkdir(parents=True, exist_ok=True)
    rec.write_text('{"verdict": "PASS", "pass": 670, "fail": 0}\n')
    (rec.parent / "neighbour.txt").write_text("n\n")
    (repo / "a.txt").write_text("a\n")
    subprocess.run(["git", "-C", str(repo), "add", "-A"], check=True, timeout=60)
    subprocess.run(["git", "-C", str(repo), "commit", "-qm", "base"],
                   check=True, timeout=60)
    return repo

def test_the_excluded_path_is_the_receipt_contract_path():
    """The exclusion names the CANONICAL receipt path, not a second copy of it.

    If this were a hand-typed literal, moving the receipt would leave the
    exclusion pointing at nothing and #265 would come back silently — the same
    two-copies-drift defect the path contract itself exists to prevent.
    """
    assert R.RECEIPT_REL_PATH, (
        "RECEIPT_REL_PATH is empty — the exclusion would be a no-op and every "
        "second run would grade a dirty tree (#265)")
    assert R.RECEIPT_REL_PATH == R.DEFAULT_RECEIPT.relative_to(R.REPO_ROOT).as_posix(), (
        "the excluded path (%r) is not the receipt's own repo-relative path — "
        "the exclusion and the path contract have drifted apart"
        % (R.RECEIPT_REL_PATH,))

def test_a_run_does_not_grade_its_own_previous_receipt_as_dirt(monkeypatch, tmp_path):
    """#265 direction 1: only the receipt changed -> ``tree_dirty: false``.

    This is the defect exactly as it lands: run N rewrites the tracked receipt at
    sessionfinish, run N+1 opens with `` M tools/tests/battery-last.json`` and
    stamps ``tree_dirty: true``, and then `oc-ledger sync` (rc 5) and
    `oc-issue-close` (rc 6) refuse a receipt that graded a clean tree. The
    operator's remedy was a manual ``git checkout --`` between every pair of
    runs.
    """
    repo = _repo_with_tracked_receipt(tmp_path)
    monkeypatch.setattr(R, "REPO_ROOT", repo)
    assert R.read_tree_dirty() is False, (
        "the fixture tree is not clean — the arms below would be vacuous")

    (repo / R.RECEIPT_REL_PATH).write_text('{"verdict": "PASS", "pass": 671, "fail": 0}\n')
    assert R.read_tree_dirty() is False, (
        "the receipt's OWN rewrite read as dirt — run N+1 stamps tree_dirty and "
        "the fleet's bump gate can never be satisfied twice in a row (#265)")

def test_a_real_edit_beside_the_receipt_still_reads_dirty(monkeypatch, tmp_path):
    """#265 direction 2: the receipt PLUS one real edit -> ``true``.

    Without this arm, "exclude the receipt" can be satisfied by an exclusion that
    swallows the whole directory — or by returning ``false`` whenever the receipt
    is dirty. Both pass direction 1 and both hide the dirt this flag exists to
    report, so the pair is the test.
    """
    repo = _repo_with_tracked_receipt(tmp_path)
    monkeypatch.setattr(R, "REPO_ROOT", repo)
    (repo / R.RECEIPT_REL_PATH).write_text('{"verdict": "PASS", "pass": 671, "fail": 0}\n')
    (repo / R.RECEIPT_REL_PATH).parent.joinpath("neighbour.txt").write_text("edited\n")
    assert R.read_tree_dirty() is True, (
        "the receipt plus a REAL edit in its own directory read as clean — the "
        "exclusion swallowed dirt (#265)")

def test_the_receipt_is_excluded_in_every_status_but_a_rename_is_not(monkeypatch, tmp_path):
    """The exclusion is PATH-exact, not status-aware — and a MOVE is not the path.

    ``git status`` reports the receipt's rewrite (`` M``), a staged form
    (``M ``) and a deletion (`` D``) as three different statuses and ONE fact:
    the receipt is not as committed. None of them says anything about the CODE
    this run graded, and the run rewrites the file at sessionfinish either way,
    so all three are excluded. A RENAME prints ``R  old -> new``: the receipt's
    own path is still dropped, but the destination it moved to is a real change
    to the tree and must read dirty.
    """
    import subprocess
    repo = _repo_with_tracked_receipt(tmp_path)
    monkeypatch.setattr(R, "REPO_ROOT", repo)
    rec = repo / R.RECEIPT_REL_PATH

    rec.write_text('{"verdict": "FAIL", "pass": 0, "fail": 1}\n')
    subprocess.run(["git", "-C", str(repo), "add", R.RECEIPT_REL_PATH],
                   check=True, timeout=60)
    assert R.read_tree_dirty() is False, (
        "a STAGED receipt read as dirt — it is still only the receipt")

    rec.unlink()
    assert R.read_tree_dirty() is False, (
        "a DELETED receipt read as dirt — the run rewrites it at sessionfinish, "
        "so the deletion is the receipt's bookkeeping, not the code's")

    subprocess.run(["git", "-C", str(repo), "checkout", "--", R.RECEIPT_REL_PATH],
                   check=True, timeout=60)
    subprocess.run(["git", "-C", str(repo), "mv", R.RECEIPT_REL_PATH,
                    R.RECEIPT_REL_PATH + ".moved"], check=True, timeout=60)
    assert R.read_tree_dirty() is True, (
        "a RENAMED receipt read as clean — the move is a real change to the "
        "tree, and only the receipt's own path may be excluded")

# ---------------------------------------------------------------------------
# #267 — a retried pass is a PASS, and the retry is WRITTEN DOWN
# ---------------------------------------------------------------------------
# The retry exists because this box shares its process budget with sibling
# lanes: three legs (oc-ledger, oc-attrib, oc-features) flake on LOAD and pass
# standalone. Retrying them keeps a busy box from blocking a release; recording
# the retry is what keeps the gate honest, because a receipt that reads PASS
# with no memory of the second attempt is indistinguishable from a clean run.

def _run_with_dir(run_dir):
    """A ``Run`` whose per-worker evidence files live in ``run_dir``."""
    class _Cfg:
        class option:
            numprocesses = 0
    run = R.Run(_Cfg(), Path(run_dir) / "receipt.json")
    run.run_dir = Path(run_dir)
    return run

def test_retried_is_present_and_empty_on_a_clean_run(tmp_path):
    """Never absent, never null: ``[]`` is what "no retry happened" looks like.

    A consumer that had to distinguish a missing key from an empty list would be
    guessing about the shape of every historical receipt, and ``null`` would
    make ``len()`` and ``in`` raise in the readers that quote it.
    """
    run_dir = tmp_path / "rundir"
    run_dir.mkdir()
    run = _run_with_dir(run_dir)
    run.n_pass = 3

    receipt = run.build()
    assert "retried" in receipt, "the field is absent — a consumer cannot tell this from a pre-#267 receipt"
    assert receipt["retried"] == [], "a clean run reported retries: %r" % (receipt["retried"],)
    assert isinstance(receipt["retried"], list), "retried must be a LIST, never a string or null"

def test_retried_lists_every_worker_record_sorted_and_deduplicated(tmp_path):
    """Two workers may each retry, and one worker may retry the same leg twice.

    The list is sorted because it is evidence a human diffs between two receipts
    and per-worker concatenation order is an artifact of the scheduler; it is
    de-duplicated because a receipt whose length grows with the attempt count
    says nothing a reader can use.
    """
    run_dir = tmp_path / "rundir"
    run_dir.mkdir()
    (run_dir / "retries.gw1.jsonl").write_text(
        json.dumps("oc-features") + "\n" + json.dumps("oc-attrib") + "\n")
    (run_dir / "retries.gw0.jsonl").write_text(
        json.dumps("oc-attrib") + "\n")

    run = _run_with_dir(run_dir)
    receipt = run.build()
    assert receipt["retried"] == ["oc-attrib", "oc-features"], (
        "retried was %r — want the sorted, de-duplicated set across workers"
        % (receipt["retried"],))

def test_a_retried_pass_still_writes_a_PASS_verdict(tmp_path):
    """The gate must not refuse a legitimately green run.

    ``oc-ledger sync`` refuses with rc 5 unless ``verdict == "PASS"``, so a
    retry that turned the verdict red would let a busy box block a release —
    #267's whole complaint. The visibility comes from ``retried``, not from the
    verdict.
    """
    run_dir = tmp_path / "rundir"
    run_dir.mkdir()
    (run_dir / "retries.gw0.jsonl").write_text(json.dumps("oc-attrib") + "\n")
    run = _run_with_dir(run_dir)
    run.n_pass = 678

    receipt = run.build()
    assert receipt["verdict"] == "PASS", (
        "a retried pass wrote verdict=%r — the bump gate refuses anything but "
        "PASS" % (receipt["verdict"],))
    assert receipt["fail"] == 0
    assert receipt["retried"] == ["oc-attrib"], (
        "the retry is invisible in the artifact the gate reads (#267)")

def test_a_receipt_missing_retried_is_refused_as_field_drift(tmp_path, monkeypatch):
    """A writer that stopped emitting ``retried`` must FAIL, not degrade.

    This is the #267 direction the field exists for: a receipt with no retry
    record is exactly what the gate cannot audit, so the drift guard has to
    catch it at the write rather than let a consumer discover it months later.
    """
    class _Cfg:
        class option:
            numprocesses = 0
    run = R.Run(_Cfg(), tmp_path / "r.json")
    built = run.build()
    built.pop("retried")
    monkeypatch.setattr(run, "build", lambda: dict(built))
    with pytest.raises(AssertionError, match="retried"):
        run.write()

def test_note_retry_records_into_the_run_it_is_given(tmp_path):
    """The module-level seam the wrapper leg calls, driven directly.

    ``note_retry`` writes into the RUN it is handed (the armed one by default)
    and never into ``_CURRENT`` behind the caller's back — a unit test that
    patched that global to watch the write would stop the real run counting its
    own pass.
    """
    run_dir = tmp_path / "rundir"
    run_dir.mkdir()
    run = _run_with_dir(run_dir)
    R.note_retry("oc-ledger", run=run)
    R.note_retry("oc-ledger", run=run)
    assert run.collected_retries() == ["oc-ledger"], (
        "note_retry did not reach the run it was given: %r"
        % (run.collected_retries(),))

def test_stale_retry_files_are_not_read_as_this_runs_evidence():
    """The controller clears both per-worker file kinds BEFORE workers fork.

    A leftover ``retries.*.jsonl`` from a previous session would make this
    receipt name a leg that passed first time — the receipt would then lie about
    box load, which is the one thing the field must never do.
    """
    src = Path(R.__file__).read_text(encoding="utf-8")
    cfg = src[src.index("def pytest_configure"):src.index("def pytest_runtest_logreport")]
    assert "retries.*.jsonl" in cfg, (
        "the retry files are no longer cleared at configure time — a stale "
        "record can survive into this run's receipt (#267)")
