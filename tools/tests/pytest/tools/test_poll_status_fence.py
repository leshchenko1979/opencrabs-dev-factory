"""`oc-poll status` — the frozen target list FENCES the counts (factory #163).

THE DEFECT
    ``answered`` was the ``index.log`` row count and nothing else. The frozen
    ``targets.txt`` was used as the DENOMINATOR but never as a fence on the
    numerator or on ``delivered``, so an answer written for a uuid that is not a
    target raised ``answered/targeted`` with no target answering — and with
    every target answering plus one stray uuid the same block printed a 133 %
    response rate. ``status`` also printed one uuid as ``targeted-but-
    undelivered`` and counted it in ``answered`` at the same time, in the same
    block.

    The tool's own header promised the opposite ("An ABSENT target ... is NEVER
    counted as answered"), and its selftest was blind: 51 arms, all green, none
    of which wrote an index row for a uuid outside ``targets.txt``.

WHAT IS PINNED HERE
    * a non-target answer does NOT increment ``answered`` and IS named under
      ``answered-but-not-targeted (N):``;
    * ``answered`` can never exceed ``targeted`` (the ceiling is the
      denominator);
    * an answer for a targeted-but-never-delivered uuid is named under
      ``answered-but-not-delivered (N):`` and not counted in ``answered``;
    * a ``wave-*.sent`` row outside ``targets.txt`` is named under
      ``delivered-but-not-targeted (N):`` and not counted in ``delivered``;
    * POSITIVE CONTROL — 3 targeted / 3 delivered / 3 answered prints every
      out-of-fence section as ``(0):`` and names no uuid, so the legs above
      cannot be satisfied by a tool that names uuids unconditionally;
    * the three section names are part of the printed contract, so the
      ``oc-poll`` row of ``tools/docs/RC-CONTRACT.md`` and the tool's own usage
      header must carry them — a doc that drops them reddens here.

COUNTERS ARE READ AS FIELDS, never substrings: ``answered=1`` is a prefix of
``answered=12``, and the fence is exactly the kind of bug that moves a count by
one. ``_field`` anchors on a key boundary and takes the last hit.

FIXTURE
    Every leg builds its own poll in ``tmp_path`` and runs the real tool. No
    ``OC_DEPLOY_STATE_DIR`` / ledger / network state is touched: ``oc-poll``
    reads and writes one directory and nothing else.
"""

from __future__ import annotations

import re

import pytest

import conftest as cf

POLL = cf.tool_path("oc-poll")
CONTRACT = cf.TOOLS_DIR / "docs" / "RC-CONTRACT.md"

A = "11111111-1111-4111-8111-111111111111"
B = "22222222-2222-4222-8222-222222222222"
C = "33333333-3333-4333-8333-333333333333"
D = "44444444-4444-4444-8444-444444444444"
Z = "99999999-9999-4999-8999-999999999999"   # deliberately NOT a target

SECTIONS = (
    "targeted-but-undelivered",
    "delivered-but-unanswered",
    "answered-but-not-targeted",
    "answered-but-not-delivered",
    "delivered-but-not-targeted",
)


def _field(name, text):
    """The LAST ``name=N`` in the output, or ``None`` (key-boundary anchored)."""
    hits = re.findall(r"(?:^|\s)%s=(\d+)" % re.escape(name), text, re.M)
    return int(hits[-1]) if hits else None


def _section(text, header):
    """The uuids named under one ``<header> (N):`` block, in print order."""
    out, inside = [], False
    for line in text.splitlines():
        if re.match(r"^[a-z-]+ \(\d+\):$", line):
            inside = line.startswith(header + " (")
            continue
        if inside and line.startswith("  "):
            out.append(line.strip())
    return out


def _section_count(text, header):
    m = re.search(r"^%s \((\d+)\):$" % re.escape(header), text, re.M)
    return int(m.group(1)) if m else None


@pytest.fixture
def poll(tmp_path, run_tool):
    """Build a poll and return a ``run(argv) -> Result`` bound to it."""
    bodies = tmp_path / "bodies"
    bodies.mkdir()
    for name, uuid in (("a", A), ("b", B), ("c", C), ("d", D), ("z", Z)):
        (bodies / ("%s.md" % name)).write_text("body %s\n" % uuid)

    def _make(targets, sent, answered, extra_sent=()):
        tfile = tmp_path / "targets-in.txt"
        # `oc-poll open` refuses a target list without the builder's provenance
        # header, because a hand-written list is the defect the header exists to
        # stop. The fixture must therefore write what `oc-roster poll-targets`
        # actually writes; the assertion under test is the STATUS arithmetic,
        # not the refusal.
        tfile.write_text("# since=2026-11-01T00:00:00Z wave_open=2026-11-02T00:00:00Z"
                         " tool=oc-roster-poll-targets\n" + "\n".join(targets) + "\n")
        pdir = tmp_path / "poll"
        res = run_tool([str(POLL), "open", str(pdir), "--targets", str(tfile)],
                       timeout=60)
        assert res.rc == 0, res.combined
        if targets:
            (pdir / "wave-001.targets").write_text("\n".join(targets) + "\n")
        if sent or extra_sent:
            (pdir / "wave-001.sent").write_text(
                "\n".join(list(sent) + list(extra_sent)) + "\n")
        for uuid in answered:
            res = run_tool([str(POLL), "answer", str(pdir), uuid,
                            str(bodies / ("%s.md" % _nick(uuid)))], timeout=60)
            # #391: `answer` RECORDS a uuid absent from the frozen target set but
            # mints NO receipt for it, exiting 5 — accept-and-announce, not
            # refuse, so the state `answered-but-not-targeted` can still exist.
            # A target (delivered or not) is still rc 0. Asserting the exact code
            # per class pins the write-side fence HERE as well as in the selftest:
            # a fixture that accepted any rc would go green on the #391 defect.
            want_rc = 0 if uuid in targets else 5
            assert res.rc == want_rc, (uuid, want_rc, res.combined)
        return pdir

    def _status(pdir):
        res = run_tool([str(POLL), "status", str(pdir)], timeout=60)
        assert res.rc == 0, res.combined
        return res.out

    return _make, _status


def _nick(uuid):
    return {A: "a", B: "b", C: "c", D: "d", Z: "z"}[uuid]


def test_nontarget_answer_does_not_inflate_answered(poll):
    """#163 acceptance 1: targets {A,B,C} / sent {A,B,C} / rows {A,Z}.

    Before the fix this printed ``answered=2`` (2/3 = 66.67 %) for a poll where
    exactly ONE target answered, and named Z nowhere.
    """
    make, status = poll
    out = status(make([A, B, C], [A, B, C], [A, Z]))
    assert _field("targeted", out) == 3
    assert _field("delivered", out) == 3
    assert _field("answered", out) == 1, out
    assert _section_count(out, "answered-but-not-targeted") == 1, out
    assert _section(out, "answered-but-not-targeted") == [Z], out
    # the non-target answer must NOT be reported as a target that went unanswered
    assert _section(out, "delivered-but-unanswered") == [B, C], out


def test_answered_cannot_exceed_targeted(poll):
    """Every target answers PLUS a non-target: the ceiling is the denominator."""
    make, status = poll
    out = status(make([A, B, C], [A, B, C], [A, B, C, Z]))
    assert _field("answered", out) == _field("targeted", out) == 3, out
    assert _section(out, "answered-but-not-targeted") == [Z], out


def test_answered_but_never_delivered_is_named_not_counted(poll):
    """#163 acceptance 2: targets {A,B,C,D} / sent {A,B,C} / rows {A,B,C,D}.

    Pre-fix this one block printed ``answered=4`` AND listed D under
    ``targeted-but-undelivered`` — the same uuid as both undelivered and
    answered.
    """
    make, status = poll
    out = status(make([A, B, C, D], [A, B, C], [A, B, C, D]))
    assert _field("targeted", out) == 4
    assert _field("delivered", out) == 3
    assert _field("answered", out) == 3, out
    assert _section(out, "targeted-but-undelivered") == [D], out
    assert _section_count(out, "answered-but-not-delivered") == 1, out
    assert _section(out, "answered-but-not-delivered") == [D], out
    assert _section(out, "answered-but-not-targeted") == [], out


def test_nontarget_delivery_is_named_not_counted(poll):
    """A ``wave-*.sent`` row outside ``targets.txt`` must not inflate delivered."""
    make, status = poll
    out = status(make([A, B, C], [A, B, C], [], extra_sent=[Z]))
    assert _field("delivered", out) == 3, out
    assert _section_count(out, "delivered-but-not-targeted") == 1, out
    assert _section(out, "delivered-but-not-targeted") == [Z], out
    # ... and it is not reported as a real target that went unanswered
    assert _section(out, "delivered-but-unanswered") == [A, B, C], out


def test_positive_control_every_out_of_fence_section_is_empty(poll):
    """3/3/3 — every section prints ``(0):`` and names no uuid.

    Without this control the four legs above would also pass on a tool that
    named uuids unconditionally.
    """
    make, status = poll
    out = status(make([A, B, C], [A, B, C], [A, B, C]))
    assert _field("targeted", out) == 3
    assert _field("delivered", out) == 3
    assert _field("answered", out) == 3
    for header in SECTIONS:
        assert _section_count(out, header) == 0, (header, out)
        assert _section(out, header) == [], (header, out)


def test_answer_withholds_the_receipt_for_a_nontarget(poll, tmp_path, run_tool):
    """#391 C-1/C-8 — the WRITE side judges provenance too, and announces it.

    ``answer`` used to mint a full ``receipt:`` for ANY uuid, so a lane believed
    it had answered a poll whose frozen list never named it. The fix RECORDS the
    answer (keeping ``answered-but-not-targeted`` observable — a refusal would
    make the state uncreatable and blind the join) but WITHHOLDS the receipt line
    and exits 5. A target is still receipted rc 0, delivered or not.
    """
    make, status = poll
    pdir = make([A, B], [A], [])          # A targeted, B targeted, nothing sent
    body = tmp_path / "bodies" / "z.md"

    # non-target Z: recorded, NOT receipted, rc 5
    res = run_tool([str(POLL), "answer", str(pdir), Z, str(body)], timeout=60)
    assert res.rc == 5, res.combined
    assert "receipt: %s" % Z not in res.combined, res.combined
    assert "PROVENANCE" in res.combined, res.combined
    assert (pdir / ("%s.md" % Z)).exists(), "the write must be KEPT (#391)"
    # ... and the join still NAMES it, which is why the write was not refused
    out = status(pdir)
    assert _section(out, "answered-but-not-targeted") == [Z], out

    # POSITIVE CONTROL: a TARGETED-but-undelivered uuid is receipted rc 0.
    # Without this, a blanket refusal would pass the leg above while destroying
    # the tool's ability to report `answered-but-not-delivered`.
    res = run_tool([str(POLL), "answer", str(pdir), B, str(body)], timeout=60)
    assert res.rc == 0, res.combined
    assert "receipt: %s sha256=" % B in res.combined, res.combined


def test_answer_refuses_to_guess_when_the_target_list_is_unreadable(poll, tmp_path, run_tool):
    """#383 — absence and unreadability are different answers.

    A blind read must never be reported as "never minted": that sends a lane to
    re-open a poll that was fine. The tool exits 6 and writes NOTHING. The
    ``OC_POLL_FAULT=unreadable`` hook is how the branch is reached from a suite
    that may run as root, where a ``chmod 000`` file is still readable.
    """
    make, _status = poll
    pdir = make([A], [A], [])
    body = tmp_path / "bodies" / "a.md"
    res = run_tool([str(POLL), "answer", str(pdir), A, str(body)], timeout=60,
                           env={"OC_POLL_FAULT": "unreadable"})
    assert res.rc == 6, res.combined
    assert "UNREADABLE" in res.combined, res.combined
    assert "receipt:" not in res.combined, res.combined
    assert not (pdir / ("%s.md" % A)).exists(), "a blind read must write nothing"
    assert not (pdir / "index.log").exists(), "a blind read must append no row"


def test_contract_names_the_three_new_sections():
    """The section names are the printed contract — docs must not drift.

    The ``oc-poll`` register row and the tool's own usage header both describe
    what ``status`` prints; a doc fix that silently drops the fence sections
    re-opens #163 for every reader.
    """
    row = next((ln for ln in CONTRACT.read_text(encoding="utf-8").splitlines()
                if ln.startswith("| oc-poll ")), None)
    assert row, "oc-poll has no register row in RC-CONTRACT.md"
    for header in ("answered-but-not-targeted", "answered-but-not-delivered",
                   "delivered-but-not-targeted"):
        assert header in row, "RC-CONTRACT oc-poll row omits %s (#163)" % header
    header_block = POLL.read_text(encoding="utf-8").split("set -u", 1)[0]
    for header in ("answered-but-not-targeted", "answered-but-not-delivered",
                   "delivered-but-not-targeted"):
        assert header in header_block, "oc-poll usage header omits %s (#163)" % header
