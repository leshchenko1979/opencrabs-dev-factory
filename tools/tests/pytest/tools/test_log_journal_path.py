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


def test_log_scan_no_match_is_rc0_and_empty(tmp_path):
    """CONTROL for the two legs above: a readable file with no match is rc 0.

    If this also returned 4, the blindness signal would be meaningless — every
    clean scan would read as blind.
    """
    p = _journal(tmp_path, 5, match_first=False)
    r = _source({}, f'oc_log_scan "{p}" \'fromjson? | select(.tool == "oc-gate") | .tool\'')
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == ""
