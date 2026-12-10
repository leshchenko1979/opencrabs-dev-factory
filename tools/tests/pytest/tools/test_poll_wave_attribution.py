"""`oc-poll status` — wave ATTRIBUTION is time + ownership, never containment.

THE DEFECT (#365, superseding the subset fence of #363 rows 4/8/18/19)
    ``262c11da8`` attributed a wave in the shared fan-out store to a poll
    whenever its ``.targets`` sibling was a SUBSET of the poll's frozen list.
    Every poll on the box shares one roster, so every HISTORICAL wave is a
    subset of every new poll's list: 47 waves of history were admitted as one
    poll's delivery and c31's ``delivered`` read 37 instead of 36. The test also
    FAILED OPEN — ``[ -z "$(…)" ]`` discards the pipeline status, so a broken
    ``sort`` or an empty ``.targets`` read as "subset, admit it" — and it threw
    away the poll's OWN wave whenever that wave named one lane outside the list.

    Related defects in the same commit: ``SKILL_DIR`` came from ``$0``, so a
    symlink on PATH made the reader read a different store than the writer;
    ``grep -qxF "$b"`` had no ``--``, so a ``proposals/--help.md`` basename
    printed grep's usage on stdout and broke the ``targeted=`` first line; the
    naming sweep walked ``"$dir"/*.md`` and ``"$dir"/../proposals/*.md``, so a
    poll at a CYCLE ROOT named the cycle's own reports and split basenames
    containing a space; and the delivery fence was switched on by the mere
    PRESENCE of an admitted wave, so an empty ``.targets``/``.sent`` pair erased
    a receipted answer (``answered=1 -> 0``).

WHAT IS PINNED HERE
    * a store wave older than the poll is NOT admitted (attribution by time);
    * a store wave newer than the poll IS admitted (the #43 shape still works);
    * while the poll dir has its own ``wave-*.sent`` the store is not read at
      all, even for a newer wave that names a target;
    * a store wave contributes only rows that are also targets — never an
      outside lane;
    * an empty ``.targets``/``.sent`` pair cannot erase a receipted answer;
    * a ``--help.md`` proposal does not corrupt the ``targeted=`` first line;
    * the naming sweep names uuid-keyed files only, reads the NEAREST proposals
      dir, and keeps a spaced basename in one piece;
    * a symlinked invocation reads the same store as a direct one.

Every leg builds its own poll in ``tmp_path`` and runs the real tool. The wave
store is isolated per test with ``OC_FANOUT_RUN_DIR`` — without that, an arm is
measured against live fleet history and proves nothing.
"""

from __future__ import annotations

import os
import re
import subprocess
import time

import pytest

import conftest as cf

POLL = cf.tool_path("oc-poll")

A = "11111111-1111-4111-8111-111111111111"
B = "22222222-2222-4222-8222-222222222222"
C = "33333333-3333-4333-8333-333333333333"
X = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"   # a lane OUTSIDE every target list
Z = "99999999-9999-4999-8999-999999999999"   # another non-target

HDR = ("# since=2026-11-01T00:00:00Z wave_open=2026-11-02T00:00:00Z"
       " tool=oc-roster-poll-targets")


def _field(name, text):
    hits = re.findall(r"(?:^|\s)%s=(\d+)" % re.escape(name), text, re.M)
    return int(hits[-1]) if hits else None


def _section(text, header):
    out, inside = [], False
    for line in text.splitlines():
        if re.match(r"^[a-z-]+ \(\d+\):$", line):
            inside = line.startswith(header + " (")
            continue
        if inside and line.startswith("  "):
            out.append(line.strip())
    return out


@pytest.fixture
def env(tmp_path):
    """A hermetic run dir + a helper that opens a poll over given targets."""
    run_dir = tmp_path / "run-store"
    run_dir.mkdir()
    bodies = tmp_path / "bodies"
    bodies.mkdir()
    for name, uuid in (("a", A), ("b", B), ("c", C)):
        (bodies / ("%s.md" % name)).write_text("body %s\n" % uuid)

    def _open(targets, name="poll"):
        # the list name is a FLAT file: a nested poll name ("cycle/poll") must
        # not turn the target list into a path that does not exist
        tfile = tmp_path / ("%s-targets.txt" % name.replace("/", "-"))
        tfile.write_text(HDR + "\n" + "\n".join(targets) + "\n")
        pdir = tmp_path / name
        r = subprocess.run(["bash", str(POLL), "open", str(pdir),
                            "--targets", str(tfile)],
                           capture_output=True, text=True, timeout=60)
        assert r.returncode == 0, r.stdout + r.stderr
        return pdir

    def _status(pdir, run=None):
        e = dict(os.environ)
        e["OC_FANOUT_RUN_DIR"] = str(run or run_dir)
        r = subprocess.run(["bash", str(POLL), "status", str(pdir)],
                           capture_output=True, text=True, timeout=60, env=e)
        assert r.returncode == 0, r.stdout + r.stderr
        return r.stdout

    def _answer(pdir, uuid, nick):
        r = subprocess.run(["bash", str(POLL), "answer", str(pdir), uuid,
                            str(bodies / ("%s.md" % nick))],
                           capture_output=True, text=True, timeout=60)
        assert r.returncode == 0, r.stdout + r.stderr

    return run_dir, _open, _status, _answer


def _wave(run_dir, name, targets, sent, age_seconds=None):
    (run_dir / ("wave-%s.targets" % name)).write_text("\n".join(targets) + "\n")
    (run_dir / ("wave-%s.sent" % name)).write_text("\n".join(sent) + "\n")
    if age_seconds is not None:
        stamp = time.time() - age_seconds
        for ext in ("targets", "sent"):
            p = run_dir / ("wave-%s.%s" % (name, ext))
            os.utime(p, (stamp, stamp))


def test_historical_store_wave_is_not_admitted(env):
    """A store wave last written BEFORE the poll opened belongs to someone else.

    This is the #365 V1/V2 shape: list containment cannot tell "sent for this
    poll" from "sent before it existed", and on the live box 47 waves of history
    were admitted as one poll's delivery.
    """
    run_dir, open_poll, status, _ = env
    pdir = open_poll([A, B])
    _wave(run_dir, "old", [A, B], [A, B], age_seconds=86400)
    out = status(pdir)
    assert _field("targeted", out) == 2
    assert _field("delivered", out) == 0, out
    assert _section(out, "targeted-but-undelivered") == [A, B], out


def test_store_wave_after_open_is_admitted(env):
    """The #43 shape must still work: a wave in the writer's store counts."""
    run_dir, open_poll, status, _ = env
    pdir = open_poll([A, B])
    _wave(run_dir, "new", [A, B], [A], age_seconds=-86400)
    out = status(pdir)
    assert _field("targeted", out) == 2
    assert _field("delivered", out) == 1, out
    assert _section(out, "delivered-but-unanswered") == [A], out


def test_poll_dir_is_authoritative_over_the_store(env):
    """While the poll dir records delivery, a newer store wave is not read.

    The directory IS the attribution; consulting the shared store anyway is how
    a foreign wave got counted as this poll's delivery.
    """
    run_dir, open_poll, status, _ = env
    pdir = open_poll([A, B])
    (pdir / "wave-own.targets").write_text(A + "\n")
    (pdir / "wave-own.sent").write_text(A + "\n")
    _wave(run_dir, "foreign", [A, B], [A, B], age_seconds=-86400)
    out = status(pdir)
    assert _field("delivered", out) == 1, out
    assert _section(out, "targeted-but-undelivered") == [B], out


def test_store_wave_imports_no_outside_lane(env):
    """A store wave contributes only rows that are also this poll's targets."""
    run_dir, open_poll, status, _ = env
    pdir = open_poll([A, B])
    _wave(run_dir, "mixed", [A, X], [A, X], age_seconds=-86400)
    out = status(pdir)
    assert _field("delivered", out) == 1, out
    assert _section(out, "delivered-but-not-targeted") == [], out
    assert X not in out, out


def test_empty_store_pair_cannot_erase_a_receipted_answer(env):
    """#365 V5: an empty ``.targets``/``.sent`` pair must not switch the fence on.

    The fence is tied to ``delivered`` being NON-EMPTY. An empty record is no
    evidence about delivery, so it cannot subtract a real answer.
    """
    run_dir, open_poll, status, answer = env
    pdir = open_poll([A, B])
    answer(pdir, A, "a")
    assert _field("answered", status(pdir)) == 1
    (run_dir / "wave-empty.targets").write_text("")
    (run_dir / "wave-empty.sent").write_text("")
    stamp = time.time() + 86400
    for ext in ("targets", "sent"):
        os.utime(run_dir / ("wave-empty.%s" % ext), (stamp, stamp))
    out = status(pdir)
    assert _field("delivered", out) == 0, out
    assert _field("answered", out) == 1, out


def test_dashfile_proposal_does_not_break_the_first_line(env, tmp_path):
    """#365 V7: ``grep -qxF --`` keeps a ``--help.md`` basename out of argv.

    Without ``--`` grep parses the basename as an option and prints its usage on
    STDOUT, so line 1 of ``status`` is no longer ``targeted=``.
    """
    _, open_poll, status, _ = env
    pdir = open_poll([A])
    (pdir / "proposals").mkdir()
    (pdir / "proposals" / "--help.md").write_text("proposal\n")
    out = status(pdir)
    assert out.splitlines()[0].startswith("targeted="), out
    assert "Usage:" not in out, out


def test_naming_sweep_is_bounded_at_a_cycle_root(env, tmp_path):
    """#365 V8: the cycle's own reports are not answers; a spaced name stays whole.

    At a CYCLE ROOT ``"$dir"/*.md`` is the cycle's documents (CENSUS.md,
    DISPOSITIONS.md, ``ANALYSIS BRIEF.md`` …). The answer key is a uuid by
    contract, so only uuid-keyed files are answers.
    """
    _, open_poll, status, _ = env
    pdir = open_poll([A], name="cycle")
    (pdir / "CENSUS.md").write_text("doc\n")
    (pdir / "DISPOSITIONS.md").write_text("doc\n")
    (pdir / "ANALYSIS BRIEF.md").write_text("doc\n")
    (pdir / "proposals").mkdir()
    (pdir / "proposals" / "2fae1230-de9e-4fa5-aa24-822cf7188c3e.md").write_text("p\n")
    out = status(pdir)
    named = _section(out, "unreceipted-answers")
    assert named == ["2fae1230-de9e-4fa5-aa24-822cf7188c3e"], out
    for doc in ("CENSUS", "DISPOSITIONS", "ANALYSIS", "BRIEF"):
        assert doc not in out, (doc, out)


def test_naming_sweep_reads_the_nearest_proposals_dir(env, tmp_path):
    """``poll/proposals`` wins over ``poll/../proposals``; the parent is not read."""
    _, open_poll, status, _ = env
    pdir = open_poll([A], name="cycle/poll")
    (pdir / "proposals").mkdir()
    (pdir / "proposals" / "bbbbbbbb-0000-4000-8000-000000000000.md").write_text("mine\n")
    (pdir.parent / "proposals").mkdir(exist_ok=True)
    (pdir.parent / "proposals" / "cccccccc-0000-4000-8000-000000000000.md").write_text("other\n")
    out = status(pdir)
    named = _section(out, "unreceipted-answers")
    assert named == ["bbbbbbbb-0000-4000-8000-000000000000"], out


def test_symlinked_invocation_reads_the_real_store(tmp_path):
    """#365 V6: the reader resolves through symlinks exactly as the writer does.

    A shim on PATH used to derive the SHIM's tree while the writer derived the
    real one, so the two read different stores and delivered read 0 over a wave
    that had been sent.
    """
    root = tmp_path / "skill"
    (root / "tools" / "state").mkdir(parents=True)
    (root / "run").mkdir()
    (root / "bin").mkdir()
    import shutil
    shutil.copy2(str(POLL), str(root / "tools" / "state" / "oc-poll"))
    os.symlink(str(root / "tools" / "state" / "oc-poll"), str(root / "bin" / "oc-poll"))
    tfile = tmp_path / "t.txt"
    tfile.write_text(HDR + "\n" + A + "\n" + B + "\n")
    pdir = root / "p"
    r = subprocess.run(["bash", str(root / "tools" / "state" / "oc-poll"),
                        "open", str(pdir), "--targets", str(tfile)],
                       capture_output=True, text=True, timeout=60)
    assert r.returncode == 0, r.stdout + r.stderr
    (root / "run" / "wave-1.targets").write_text(A + "\n" + B + "\n")
    (root / "run" / "wave-1.sent").write_text(A + "\n" + B + "\n")
    stamp = time.time() + 86400
    for ext in ("targets", "sent"):
        os.utime(root / "run" / ("wave-1.%s" % ext), (stamp, stamp))
    e = dict(os.environ)
    e.pop("OC_FANOUT_RUN_DIR", None)
    r = subprocess.run(["bash", str(root / "bin" / "oc-poll"), "status", str(pdir)],
                       capture_output=True, text=True, timeout=60, env=e)
    assert r.returncode == 0, r.stdout + r.stderr
    assert _field("delivered", r.stdout) == 2, r.stdout
