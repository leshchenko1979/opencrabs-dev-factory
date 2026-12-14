"""``tools/lib/oc-log.sh`` — the #274 journal-resolution helpers, as pytest legs.

WHAT #274 WAS
    ``oc-gate``'s C-F2 same-ref dedup guard carried its OWN copy of the journal
    path chain, and that copy had no default resolution at all:
    ``[ -f "${OC_TOOLS_LOG:-/nonexistent}" ]``. On the normal agent path the
    variable is ABSENT (measured: ``env | grep -c OC_TOOLS_LOG`` = 0), so the
    guard tested a path that can never exist, skipped the whole block silently,
    and dispatched — while the WRITER resolved the profile default and appended
    there. Reader and writer disagreed about where the journal lives, and only
    the writer was right. Five same-ref dispatches minutes apart, each
    concurrency-cancelling the previous one.

WHY THESE LEGS EXIST BESIDE THE SELFTEST
    The selftest proves the BEHAVIOUR (a witness at the default path is adopted,
    a 400-row-deep witness is found, a blind guard warns). These legs pin the two
    helpers that make that behaviour possible, at the unit, because the failure
    this issue represents is exactly a reader that quietly disagreed with the
    writer. A single resolution function with no fallback copy is the remedy, so
    the remedy is what gets tested.

    Both helpers are PURE — ``oc_tools_log_path`` must not create the file it
    names (a reader that creates what it reads turns "no journal yet" into
    "empty journal"), and ``oc_log_scan`` must separate "no match" from "could
    not look". Those are the properties, and each has a control.
"""

from __future__ import annotations

import subprocess

import pytest

import conftest as cf

LIB = cf.TOOLS_DIR / "lib" / "oc-log.sh"


def _source(env_extra: dict, body: str) -> subprocess.CompletedProcess:
    """Source oc-log.sh in a clean bash and run ``body``; return the result."""
    script = f'. "{LIB}"\n{body}\n'
    env = {
        "PATH": "/usr/local/bin:/usr/bin:/bin",
        "HOME": env_extra.pop("HOME", "/tmp"),
        **env_extra,
    }
    return subprocess.run(
        ["bash", "-c", script], capture_output=True, text=True, env=env
    )


# ---------------------------------------------------------------------------
# oc_tools_log_path — ONE resolution, writer and reader alike
# ---------------------------------------------------------------------------

def test_tools_log_path_prefers_oc_tools_log():
    """The explicit override wins: an operator pointing at a journal gets it."""
    r = _source(
        {"OC_TOOLS_LOG": "/tmp/explicit/tools.log", "OC_DEV_STATE": "/tmp/dev"},
        'oc_tools_log_path',
    )
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == "/tmp/explicit/tools.log"


def test_tools_log_path_falls_back_to_dev_state():
    """#274's core: with the override ABSENT, the OC_DEV_STATE default is used.

    This is the leg the pre-fix guard failed — it had no fallback at all, so
    this resolution did not exist anywhere except inside the writer.
    """
    r = _source(
        {"OC_DEV_STATE": "/tmp/devstate"},
        'unset OC_TOOLS_LOG; oc_tools_log_path',
    )
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == "/tmp/devstate/tools.log"


def test_tools_log_path_profile_default_is_last_resort():
    """No override and no OC_DEV_STATE -> the profile default, under $HOME."""
    r = _source(
        {"HOME": "/tmp/fakehome"},
        'unset OC_TOOLS_LOG OC_DEV_STATE; oc_tools_log_path',
    )
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == (
        "/tmp/fakehome/.opencrabs/profiles/ops/opencrabs-dev/tools.log"
    )


def test_tools_log_path_creates_nothing(tmp_path):
    """PURE: asking where the journal is must not create it.

    A reader that creates the file it is about to read turns "no journal yet"
    into "empty journal" — the same confusion #274 exists to end, one layer up.
    """
    target = tmp_path / "never" / "created"
    r = _source(
        {"OC_DEV_STATE": str(target)},
        'unset OC_TOOLS_LOG; oc_tools_log_path',
    )
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == f"{target}/tools.log"
    assert not target.exists(), "oc_tools_log_path created the state dir"


# ---------------------------------------------------------------------------
# oc_log_scan — WHOLE file, and blindness is not "no match"
# ---------------------------------------------------------------------------

# NOTE: oc_log_scan runs `jq -R` (raw), so a JSONL scan's filter must open with
# `fromjson? |` — exactly as oc-gate's C-F2 call site does. Omitting it makes jq
# fail on a raw string (rc 5), which is a caller bug, not a helper defect.


def _journal(tmp_path, n_rows: int, *, match_first: bool = True):
    p = tmp_path / "tools.log"
    rows = []
    if match_first:
        rows.append('{"tool":"oc-gate","extra":{"run_id":"4242"}}')
    rows.extend(f'{{"tool":"noise","n":{i}}}' for i in range(n_rows))
    p.write_text("\n".join(rows) + "\n")
    return p


def test_log_scan_reads_past_the_old_300_line_cap(tmp_path):
    """#274's second half: a match 400 rows from EOF is still found.

    ``tail -n 300`` is a LINE bound, not a TIME bound — on this fleet 300 rows
    span ~4 minutes while a carrier build runs 15-40, so the cap defeated the 6h
    window it was supposed to enforce. The scan reads the whole file.
    """
    p = _journal(tmp_path, 400)
    r = _source(
        {},
        f'oc_log_scan "{p}" \'fromjson? | select(.extra.run_id == "4242") | .extra.run_id\'',
    )
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == "4242"


def test_log_scan_control_the_old_cap_would_miss_it(tmp_path):
    """CONTROL for the leg above: `tail -n 300` genuinely cannot see it.

    Without this, a fixture whose match happened to be inside 300 lines would
    make the previous leg pass for the wrong reason (#269: a guard nobody has
    seen fail is a comment with a pass count).
    """
    p = _journal(tmp_path, 400)
    r = subprocess.run(
        ["bash", "-c", f'tail -n 300 "{p}" | grep -c 4242 || true'],
        capture_output=True, text=True,
    )
    assert r.stdout.strip() == "0", "the 300-line cap saw the witness — fixture is wrong"


def test_log_scan_unreadable_journal_is_rc4_not_empty(tmp_path):
    """A journal that exists but cannot be read must NOT answer "no match".

    This is the exact shape that let #274 stay invisible: an unreadable file and
    an empty result were the same answer, so a guard reported "no duplicate"
    about a file it never opened.
    """
    d = tmp_path / "adir.log"
    d.mkdir()
    r = _source({}, f'oc_log_scan "{d}" \'fromjson? | .tool\'')
    assert r.returncode == 4, f"want rc 4 (could not look), got {r.returncode}"


def test_log_scan_missing_file_is_rc4(tmp_path):
    """Absent is also "could not look" — the caller decides, the helper does not guess."""
    r = _source({}, f'oc_log_scan "{tmp_path}/nope.log" \'fromjson? | .tool\'')
    assert r.returncode == 4, f"want rc 4, got {r.returncode}"


# ---------------------------------------------------------------------------
# #363 row 17 — a JSONL census must survive the NON-JSON rows the file carries
# ---------------------------------------------------------------------------
#
# THE DEFECT: tools.log is documented as JSONL, but it carries two hand-appended
# PROSE lines (an evidentiary actor-correction; deliberately not deleted). A
# plain `jq -r '.tool'` over the whole file ABORTS at the first one, and the
# truncation is SILENT to a reader who only looks at the printed rows — the
# command has failed, but the output it already emitted looks like an answer.
#
# MEASURED on the live journal 2026-12-14 (125,144 lines, 2 prose rows at
# 85,534 and 85,539): plain `jq -r '.tool'` emitted 85,533 rows and exited 5,
# reporting **54** distinct tools; `fromjson?` emitted 125,142 rows and
# reported **73**. Two prose lines hid NINETEEN tools — every census, ranking
# and "is this tool used" answer drawn from the plain form is wrong from the
# first prose line onward, and wrong in the direction that reads as disuse.
#
# So the recipe is part of the contract: `-Rr 'fromjson?'` is the ONLY correct
# read of this file, and the legs below pin both the failure and the fix.

_PROSE = [
    "This is a prose line appended by hand (evidentiary actor-correction).",
    "Another prose line, the 443 style — NOT deleted, deliberately.",
]

def _mixed_journal(tmp_path, n_before=3, n_after=3):
    """A journal with prose lines BETWEEN valid rows — the live file's shape."""
    p = tmp_path / "tools.log"
    rows = [f'{{"ts":"2026-01-01T00:00:0{i}Z","tool":"oc-before","exit":0}}'
            for i in range(n_before)]
    rows += _PROSE
    rows += [f'{{"ts":"2026-01-01T00:01:0{i}Z","tool":"oc-after","exit":0}}'
             for i in range(n_after)]
    p.write_text("\n".join(rows) + "\n")
    return p, n_before + n_after

def test_plain_jq_truncates_at_a_prose_row(tmp_path):
    """The DEFECT, pinned: a plain read must fail, and must lose rows doing it.

    Both halves matter. An rc-only assertion would pass a jq that failed but
    still printed everything (there is none, but the leg should say WHY it is
    red); a count-only assertion would pass a read that silently skipped the
    prose without erroring, which is a different and worse contract.
    """
    p, total = _mixed_journal(tmp_path)
    r = subprocess.run(["jq", "-r", ".tool", str(p)],
                       capture_output=True, text=True)
    assert r.returncode != 0, (
        "plain jq read the prose rows without complaint — if the file ever stops "
        "carrying prose, this leg and the recipe it guards are both moot")
    got = [ln for ln in r.stdout.split("\n") if ln.strip()]
    assert len(got) < total, (
        "plain jq emitted %d rows of %d — it should STOP at the first prose line; "
        "if it now reads the whole file, the documented hazard is gone" % (len(got), total))
    assert "oc-after" not in got, (
        "plain jq reached a row AFTER the prose line — then the truncation this "
        "leg documents no longer happens and the recipe can be simplified")

def test_fromjson_survives_the_prose_rows(tmp_path):
    """The FIX: `-Rr 'fromjson?'` skips the unparseable lines and reads the rest.

    This is the shape every recipe in RC-CONTRACT uses, and it is what makes the
    census total rather than truncated.
    """
    p, total = _mixed_journal(tmp_path)
    r = subprocess.run(["jq", "-Rr", "fromjson? | .tool", str(p)],
                       capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    got = [ln for ln in r.stdout.split("\n") if ln.strip()]
    assert len(got) == total, (
        "fromjson? emitted %d of %d rows — it must skip ONLY the prose, never a "
        "valid row" % (len(got), total))
    assert "oc-after" in got, (
        "fromjson? did not reach the rows past the prose — the whole point of the "
        "`?` is that the census continues")

def test_census_join_reads_through_the_prose_rows(tmp_path):
    """The SANCTIONED census helper must see the post-prose rows too.

    A leg on the recipe alone would leave the shipped tool unguarded: the helper
    is what the contract tells a reader to RUN, so it is the artifact under test.
    """
    p, total = _mixed_journal(tmp_path)
    census = cf.TOOLS_DIR / "lib" / "oc-census-join.sh"
    r = subprocess.run(["bash", str(census), str(p)],
                       capture_output=True, text=True, timeout=120)
    assert r.returncode == 0, r.stderr
    # oc-after rows are folded through the retired-name table; either name counts
    assert "oc-after" in r.stdout or "<retired>" in r.stdout, (
        "the census lost every row past the prose lines:\n%s" % r.stdout)
    counted = sum(int(ln.split()[0]) for ln in r.stdout.split("\n") if ln.strip())
    assert counted == total, (
        "the census counted %d rows of %d — prose lines must be skipped, not "
        "truncate the walk:\n%s" % (counted, total, r.stdout))

def _recipe_block():
    """The fenced ```bash block under RC-CONTRACT's 'Recipes (verified live)'."""
    text = (cf.TOOLS_DIR / "docs" / "RC-CONTRACT.md").read_text(encoding="utf-8")
    lines = text.split("\n")
    head = next((i for i, ln in enumerate(lines)
                 if ln.strip() == "Recipes (verified live):"), None)
    assert head is not None, (
        "the 'Recipes (verified live)' heading is gone — if it was renamed, point "
        "this leg at the new heading; if it was deleted, delete this leg")
    start = next((i for i in range(head, len(lines)) if lines[i] == "```bash"), None)
    assert start is not None, "the recipes section carries no ```bash block"
    end = next((i for i in range(start + 1, len(lines)) if lines[i] == "```"), None)
    assert end is not None, "the recipes ```bash block is unterminated"
    return "\n".join(lines[start + 1:end])

def _untolerant_jq_lines(block):
    """Executable jq recipe lines that would ABORT on a prose row.

    A line is admissible only if it reads raw (`-R`/`-Rr`) AND filters through
    `fromjson?`, OR it is the sanctioned newest-line read (`tail -1 ... | jq -c`)
    whose subject is a single line already assumed to be JSON. Comment lines are
    skipped: the block documents the BROKEN form on purpose, to explain the fix.
    """
    bad = []
    for ln in block.split("\n"):
        t = ln.strip()
        if not t or t.startswith("#") or "jq" not in t:
            continue
        if "fromjson?" in t:
            continue
        if t.startswith("tail -1") and "| jq -c ." in t:
            continue
        if "oc-census-join" in t:
            continue
        bad.append(t)
    return bad

def test_doc_recipes_tolerate_the_prose_rows():
    """#363 row 17: the shipped recipes must not regress to a plain `jq -r`.

    The block already explains why plain `jq` is wrong, but nothing stopped a
    later edit from ADDING one — and a recipe labelled "verified live" that
    aborts on line 85,535 is worse than no recipe, because the rows it printed
    before dying look like the answer.
    """
    bad = _untolerant_jq_lines(_recipe_block())
    assert not bad, (
        "RC-CONTRACT ships jq recipe(s) that ABORT on the journal's prose rows:\n  "
        + "\n  ".join(bad)
        + "\nUse `-Rr 'fromjson? | ...'` (or the newest-line `tail -1 | jq -c .`).")

def test_doc_recipe_scanner_can_fire():
    """POSITIVE control: the scanner above must flag a plain `jq -r` recipe."""
    block = _recipe_block()
    assert not _untolerant_jq_lines(block), "precondition: the shipped block is clean"
    planted = block + "\njq -r '.tool' tools.log | sort | uniq -c\n"
    assert _untolerant_jq_lines(planted), (
        "the scanner failed to flag a planted plain-`jq` recipe — a green above "
        "would prove nothing")

def test_plain_jq_and_fromjson_agree_on_a_clean_log(tmp_path):
    """POSITIVE CONTROL: on a log with NO prose, both reads agree.

    Without this, the legs above could pass a jq that is simply broken for any
    input — the difference must be the prose, not the instrument.
    """
    p = tmp_path / "clean.log"
    p.write_text("".join(
        f'{{"tool":"oc-x","n":{i}}}\n' for i in range(6)), encoding="utf-8")
    plain = subprocess.run(["jq", "-r", ".tool", str(p)],
                           capture_output=True, text=True)
    tolerant = subprocess.run(["jq", "-Rr", "fromjson? | .tool", str(p)],
                              capture_output=True, text=True)
    assert plain.returncode == 0 and tolerant.returncode == 0, (
        "a CLEAN log must satisfy both reads; a failure here means the legs "
        "above are measuring a broken jq, not the prose rows")
    assert plain.stdout == tolerant.stdout, (
        "the two reads disagree on a log with no prose:\nplain=%r\ntolerant=%r"
        % (plain.stdout, tolerant.stdout))


def test_log_scan_no_match_is_rc0_and_empty(tmp_path):
    """CONTROL for the two legs above: a readable file with no match is rc 0.

    If this also returned 4, the blindness signal would be meaningless — every
    clean scan would read as blind.
    """
    p = _journal(tmp_path, 5, match_first=False)
    r = _source({}, f'oc_log_scan "{p}" \'fromjson? | select(.tool == "oc-gate") | .tool\'')
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == ""
