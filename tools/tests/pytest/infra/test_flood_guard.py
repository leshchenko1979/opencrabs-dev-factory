"""The three flood-guard sections — `flood guard reads both ts forms (#738)`,
`flood guard counts matches, not jq lines (#770)`, `flood guard ignores verdict
rcs (#68-follow-up)`.

Battery sections 4-6. Each leg drives the REAL guard out of lib/oc-log.sh against
a seeded tools log, because the defect in each case was that the guard's own
instrument was wrong — a re-derived count would reproduce the bug instead of
catching it.
"""

from __future__ import annotations

import json
import re
import time

import pytest

import conftest as cf

LIB = str(cf.TOOLS_DIR / "lib" / "oc-log.sh")


def _guard_rc(run_tool, log, tool, args, timeout=60):
    """Run the real oc_log_flood_guard against `log`; return (rc, stderr)."""
    script = ('. "$1/lib/oc-log.sh"; OC_LOG_TOOL="$2"; OC_LOG_ARGS="$3"; '
              'oc_log_flood_guard')
    res = run_tool(["bash", "-c", script, "_", str(cf.TOOLS_DIR), tool, args],
                   timeout=timeout, env={"OC_TOOLS_LOG": str(log)})
    return res.rc, res.err


def _seed(log, rows):
    """rows: [(tool, exit, args, ts_suffix)] — one JSONL row each."""
    stamp = time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime())
    with open(log, "w") as fh:
        for tool, code, args, suffix in rows:
            fh.write(json.dumps({
                "ts": stamp + suffix, "tool": tool, "actor": "x",
                "args": args, "exit": code, "secs": 0.1, "extra": {},
            }) + "\n")


# =============================================================================
# section 4 — the ts parser reads BOTH log forms (#738)
# =============================================================================
def test_ts_parser_maps_both_forms(scratch, run_tool):
    """#738: the shared OC_LOG_JQ_TS fragment maps `Z` and `+00:00` to the same
    epoch, and the naive read is proven blind to the offset form."""
    res = run_tool(["bash", "-c", '. "$1/lib/oc-log.sh"; printf "%s" "$OC_LOG_JQ_TS"',
                    "_", str(cf.TOOLS_DIR)], timeout=60)
    assert res.rc == 0, res.combined
    frag = res.out

    def epoch(ts):
        r = run_tool(["jq", "-n", "--arg", "t", ts, frag + "{ts:$t} | ts_epoch"],
                     timeout=60)
        return r.out.strip()

    assert epoch("2026-10-01T12:00:00Z") == "1790856000"
    assert epoch("2026-10-01T12:00:00+00:00") == "1790856000"

    naive = run_tool(["jq", "-n", "--arg", "t", "2026-10-01T12:00:00+00:00",
                      '{ts:$t} | (.ts // "" | fromdateiso8601? // 0)'], timeout=60)
    assert naive.out.strip() == "0", \
        "control: the naive read did NOT drop the +00:00 form (leg does not discriminate)"


@pytest.mark.parametrize("suffix", ["Z", "+00:00"], ids=["ts-z", "ts-offset"])
def test_flood_guard_trips_on_both_ts_forms(scratch, run_tool, suffix):
    """#738 behavioural: 4 prior identical failing rows in EITHER form -> rc 8."""
    log = scratch.path / ("fg-%s.log" % suffix.replace(":", "").replace("+", "p"))
    _seed(log, [("oc-fg", 7, "--same", suffix)] * 4)
    rc, err = _guard_rc(run_tool, log, "oc-fg", "--same")
    assert rc == 8, "flood guard BLIND to the %r form: rc=%s (%s)" % (suffix, rc, err)


# =============================================================================
# section 5 — the guard counts MATCHES, not jq LINES (#770)
# =============================================================================
def test_flood_guard_boundary_and_banner(scratch, run_tool):
    """#770: 3 rows -> rc 0 (no false positive), 4 rows -> rc 8, and the banner
    reports the ROW count (4x), not the pretty-printed line count (36x)."""
    log = scratch.path / "fg-boundary.log"

    _seed(log, [("oc-fg", 7, "fg-same", "Z")] * 3)
    rc3, _ = _guard_rc(run_tool, log, "oc-fg", "fg-same")
    assert rc3 == 0, "flood guard FALSE-POSITIVE: 3 prior rows -> rc %s" % rc3

    _seed(log, [("oc-fg", 7, "fg-same", "Z")] * 4)
    rc4, _ = _guard_rc(run_tool, log, "oc-fg", "fg-same")
    assert rc4 == 8, "flood guard blind to a real storm: 4 prior rows -> rc %s" % rc4

    _, err = _guard_rc(run_tool, log, "oc-fg", "fg-same")
    assert "failed 4x" in err, (
        "flood guard banner miscounts: %r (expected 'failed 4x'; 36x = the "
        "pretty-print bug)" % err.strip()[:80])


# =============================================================================
# section 6 — the guard ignores a tool's declared VERDICT rc (#68-follow-up)
# =============================================================================
@pytest.mark.parametrize("tool,code,args,want", [
    ("oc-ledger", 1, "vf-same", 0),        # (1) declared verdict -> no arm
    ("oc-ledger", 7, "vf-same", 8),        # (2) same tool, real failure -> arm
    ("oc-verify-job", 1, "vf-same", 8),    # (3) unlisted tool's rc 1 -> arm
], ids=["ledger-verdict-1-clean", "ledger-die-7-arms", "verify-job-rc1-arms"])
def test_flood_guard_verdict_rc_scope(scratch, run_tool, tool, code, args, want):
    """#68-follow-up: the three legs are a SET — any one alone passes on a
    broken guard."""
    log = scratch.path / ("vf-%s-%d.log" % (tool, code))
    _seed(log, [(tool, code, args, "Z")] * 4)
    rc, err = _guard_rc(run_tool, log, tool, args)
    assert rc == want, "%s rc %d x4 -> rc %s (want %s): %s" % (
        tool, code, rc, want, err.strip()[:120])


def test_verdict_rc_list_agrees_with_contract(run_tool):
    """The list must not outlive the contract it is derived from: every entry
    needs an RC-CONTRACT.md row declaring rc 1 as a benign OUTCOME."""
    res = run_tool(["bash", "-c",
                    '. "$1/lib/oc-log.sh"; printf "%s" "$OC_LOG_VERDICT_RCS_DEFAULT"',
                    "_", str(cf.TOOLS_DIR)], timeout=60)
    assert res.rc == 0, res.combined
    const = res.out.strip()

    script = r'''
import re, sys
path, const = sys.argv[1], sys.argv[2]
rows = {}
for ln in open(path):
    if not ln.startswith('| oc-'):
        continue
    c = [x.strip() for x in ln.strip().strip('|').split('|')]
    if len(c) < 4:
        continue
    rows[c[0]] = (c[2], '|'.join(c[3:]))
FAILW = re.compile(r'fail|error|refus|denied|unable|abort|crash|not\s+found', re.I)
NEG = re.compile(r'\b(?:not\s+an?|no)\s+(?:error|failure|fault)\b', re.I)
bad = []
if not FAILW.search('a close FAILED'):
    bad.append("detector INERT: does not flag the historical entry 'a close FAILED'")
else:
    if FAILW.search(NEG.sub('', 'a finding (verdict, not an error)')):
        bad.append("negation-blind: reads a DISCLAIMER as an assertion")
    if not FAILW.search(NEG.sub('', 'not an error, a close FAILED')):
        bad.append("negation strip over-reached: swallowed an asserted 'FAILED'")
for ent in const.split():
    tool = ent.split(':')[0]
    if tool not in rows:
        bad.append("%s: no RC-CONTRACT row" % tool); continue
    usage, verdict = rows[tool]
    m = re.search(r'(?:^|/)\s*1\s+([^/]*)', verdict)
    if not m:
        bad.append("%s: contract does not declare rc 1 as an outcome" % tool)
    elif usage == '1':
        bad.append("%s: contract declares rc 1 as a USAGE code" % tool)
    elif FAILW.search(NEG.sub('', m.group(1))):
        bad.append("%s: contract's rc 1 is a FAILURE (%r), not a benign verdict"
                   % (tool, m.group(1).strip()[:40]))
print('; '.join(bad))
'''
    r = run_tool(["python3", "-c", script,
                  str(cf.TOOLS_DIR / "docs" / "RC-CONTRACT.md"), const], timeout=120)
    assert r.out.strip() == "", \
        "verdict-rc list DRIFTED from the contract: %s" % r.out.strip()


_NAIVE_RE = re.compile(r'\.ts // "" \| fromdateiso8601')


@pytest.mark.parametrize("rel", ["lib/oc-log.sh", "harvest/oc-gate"],
                         ids=["lib-oc-log-sh", "harvest-oc-gate"])
def test_no_naive_ts_read_in_code(rel):
    """The ts read must go through the shared parser; comments may QUOTE the
    naive form, so the detector reads CODE only and is paired with the positive."""
    f = cf.TOOLS_DIR / rel
    assert f.is_file(), "%s missing" % rel
    code = "\n".join(ln for ln in f.read_text().splitlines()
                     if not ln.lstrip().startswith("#"))
    assert not _NAIVE_RE.search(code), \
        "%s keeps a naive ts read in code" % rel
    assert "OC_LOG_JQ_TS" in f.read_text(), \
        "%s does not reference OC_LOG_JQ_TS" % rel


def test_naive_ts_detector_fires(scratch):
    """CONTROL: the detector flags a re-introduced naive ts read."""
    c = scratch.path / "naive.jq"
    c.write_text('    | ((.ts // "" | fromdateiso8601? // 0)) | select(. >= $cutoff)\n')
    assert _NAIVE_RE.search(c.read_text()), \
        "control: detector is blind to a naive ts read"

# =============================================================================
# section 7 — the guard reads a BOUNDED window, and proves it may (#298)
# =============================================================================
# The guard runs at INIT of all 53 tools that source lib/oc-log.sh and used to
# re-scan the whole journal every time (24.9 MB / 105k rows / ~4-5 s on
# 2026-12-01). It now reads the TAIL first and only trusts that count when the
# window provably covers the 120 s interval.
#
# EVERY leg here reads OC_LOG_GUARD_DEBUG=1, which names the arm that decided
# (`path=window` / `path=whole-file`). A stopwatch cannot prove which arm ran —
# on a loaded box both arms are fast — so the arm is OBSERVED, not inferred.
#
# NOT driven under a selftest marker: oc_is_selftest() returns 0 early and the
# guard would never run, which is the trap #298 names. These legs set
# OC_LOG_TOOL/OC_LOG_ARGS and a scratch OC_TOOLS_LOG, nothing else.

def _guard_run(run_tool, log, tool, args, extra_env=None, timeout=120):
    """Drive the REAL guard; return (rc, stderr, path) where path is the arm
    named by OC_LOG_GUARD_DEBUG (`window` / `whole-file` / None)."""
    script = ('. "$1/lib/oc-log.sh"; OC_LOG_TOOL="$2"; OC_LOG_ARGS="$3"; '
              'oc_log_flood_guard')
    env = {"OC_TOOLS_LOG": str(log), "OC_LOG_GUARD_DEBUG": "1"}
    env.update(extra_env or {})
    res = run_tool(["bash", "-c", script, "_", str(cf.TOOLS_DIR), tool, args],
                   timeout=timeout, env=env)
    m = re.search(r"FLOOD-GUARD-DEBUG path=(\S+)", res.err)
    return res.rc, res.err, (m.group(1) if m else None)


def _row(tool, code, args, ts_epoch):
    """One JSONL row with an EXPLICIT epoch, so a leg can place a row relative
    to the guard's cutoff instead of hoping a wall-clock guess lands there."""
    stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(ts_epoch))
    return json.dumps({"ts": stamp, "tool": tool, "actor": "x", "args": args,
                       "exit": code, "secs": 0.1, "extra": {}})


def test_window_fast_path_wins_on_a_live_shaped_journal(scratch, run_tool):
    """#298 acceptance 1: 4 identical failures inside the window -> rc 8, and
    the decision came from the WINDOW arm (not by accident of falling through).

    The journal is padded with enough filler that the window is genuinely a
    tail slice, and the padding's oldest row is well before cutoff-30 s, so the
    sufficiency test must pass."""
    log = scratch.path / "w-fast.log"
    now = int(time.time())
    rows = [_row("oc-pad", 0, "pad-%d" % i, now - 3000 + i) for i in range(400)]
    rows += [_row("oc-fg", 7, "w-same", now - 4 + i) for i in range(4)]
    log.write_text("\n".join(rows) + "\n")

    rc, err, path = _guard_run(run_tool, log, "oc-fg", "w-same")
    assert path == "window", (
        "fast path did not decide (path=%r); the windowed arm is not exercised: %s"
        % (path, err.strip()[:200]))
    assert rc == 8, "windowed count missed a real storm: rc=%s (%s)" % (rc, err)
    assert "failed 4x" in err, "banner miscounts: %r" % err.strip()[:120]


def test_window_count_agrees_with_whole_file_on_identical_fixture(scratch, run_tool):
    """#298: the two arms must answer the SAME question. Same fixture, windowed
    vs forced whole-file (window=1 byte -> cannot cover -> falls through)."""
    log = scratch.path / "w-agree.log"
    now = int(time.time())
    rows = [_row("oc-pad", 0, "p%d" % i, now - 3000 + i) for i in range(300)]
    # 3 inside the window, 1 older than the window but inside 120 s: the
    # discriminating population (see the fall-through leg below).
    rows += [_row("oc-fg", 7, "a-same", now - 100)]
    rows += [_row("oc-pad", 0, "q%d" % i, now - 90 + i) for i in range(60)]
    rows += [_row("oc-fg", 7, "a-same", now - 3 + i) for i in range(3)]
    log.write_text("\n".join(rows) + "\n")

    rc_w, err_w, path_w = _guard_run(run_tool, log, "oc-fg", "a-same")
    rc_f, err_f, path_f = _guard_run(run_tool, log, "oc-fg", "a-same",
                                     {"OC_LOG_GUARD_WINDOW_BYTES": "1"})
    assert path_w == "window", "windowed arm did not decide: %s" % err_w.strip()[:200]
    assert path_f == "whole-file", "1-byte window did not fall through: %s" % err_f
    assert (rc_w, rc_f) == (8, 8), (
        "arms disagree on the same fixture: window=%s whole-file=%s" % (rc_w, rc_f))


def test_window_falls_through_when_it_cannot_cover_the_interval(scratch, run_tool):
    """#298 acceptance 3 — THE leg that keeps the optimisation from silently
    weakening the guard.

    One qualifying failure sits OLDER than the byte window but INSIDE the 120 s
    interval, and the other three are recent. A guard that trusted a 512-byte
    window would count 3, answer "no flood", and let a real storm through. The
    guard must notice the window cannot be shown to cover the interval, fall
    through to the whole-file scan, and still refuse."""
    log = scratch.path / "w-fall.log"
    now = int(time.time())
    rows = [_row("oc-pad", 0, "p%d" % i, now - 3000 + i) for i in range(200)]
    rows += [_row("oc-fg", 7, "f-same", now - 100)]          # older than 512 B
    rows += [_row("oc-pad", 0, "q%d" % i, now - 90 + i) for i in range(80)]
    rows += [_row("oc-fg", 7, "f-same", now - 3 + i) for i in range(3)]
    log.write_text("\n".join(rows) + "\n")

    rc, err, path = _guard_run(run_tool, log, "oc-fg", "f-same",
                               {"OC_LOG_GUARD_WINDOW_BYTES": "512"})
    assert path == "whole-file", (
        "512-byte window CLAIMED sufficiency — the guard is silently weakened: %s"
        % err.strip()[:300])
    assert rc == 8, (
        "the pre-window failure inside 120 s was NOT counted (rc=%s): the window "
        "was trusted when it could not cover the interval" % rc)
    assert "failed 4x" in err, "expected all 4 rows, banner said: %r" % err.strip()[:160]


def test_window_skew_margin_is_load_bearing(scratch, run_tool):
    """#298 — the skew margin is not defensive padding: without it the windowed
    count LOSES a row, and this leg shows both the loss and the fix.

    oc_log_finish samples `date -u` BEFORE it takes the append flock, so a row
    appended before the window can carry a ts up to `delay` seconds LATER than
    the window's first row. A sufficiency test with no margin therefore accepts
    a window whose first row is only just older than the cutoff, and misses
    qualifying failures that sit immediately before it.

    Fixture (exact byte offsets):
      row 0        qualifying failure, ts = now-100  (inside the interval,
                                                     OUTSIDE the byte window)
      rows 1..40   filler, ts = now-130 .. now-91    (window's first row: 130 s)
      rows 41..43  qualifying failures, ts = now-3..now-1
    Window = rows 1..43. cutoff = now-120, so the anchor (130 s) is older than
    the cutoff but inside a 30 s margin.

      skew=0  -> 130 > 120 -> window wins -> counts 3 -> rc 0   (WEAKENED)
      skew=30 -> 130 < 150 -> false       -> fall through -> 4 -> rc 8
    """
    now = int(time.time())
    lines = [_row("oc-fg", 7, "m-same", now - 100)]
    lines += [_row("oc-pad", 0, "q%d" % i, now - 130 + i) for i in range(40)]
    lines += [_row("oc-fg", 7, "m-same", now - 3 + i) for i in range(3)]
    log = scratch.path / "w-margin.log"
    log.write_text("\n".join(lines) + "\n")

    win = sum(len(ln) + 1 for ln in lines[1:])       # excludes row 0 only
    tiny = {"OC_LOG_GUARD_WINDOW_BYTES": str(win)}

    rc0, err0, path0 = _guard_run(run_tool, log, "oc-fg", "m-same",
                                  dict(tiny, OC_LOG_GUARD_SKEW_SECS="0"))
    rc1, err1, path1 = _guard_run(run_tool, log, "oc-fg", "m-same",
                                  dict(tiny, OC_LOG_GUARD_SKEW_SECS="30"))
    assert path0 == "window", (
        "control did not exercise the windowed arm: path=%r %s"
        % (path0, err0.strip()[:300]))
    assert rc0 == 0, (
        "control did not reproduce the LOSS (skew=0 should undercount 4 as 3 "
        "and return 0): rc=%s %s" % (rc0, err0.strip()[:300]))
    assert path1 == "whole-file", (
        "the skew margin did not force the fall-through: path=%r %s"
        % (path1, err1.strip()[:300]))
    assert rc1 == 8, (
        "with the margin the guard still undercounted (rc=%s) — the "
        "pre-window failure inside the interval was dropped" % rc1)


def test_window_anchor_ignores_a_deep_inversion_inside_the_window(scratch, run_tool):
    """#298 — THE leg that distinguishes a FIRST-ROW anchor from a min() anchor.

    An inverted row inside the window is, by construction, a row whose
    sample-to-append delay is large. A min()-anchored sufficiency test reads
    that row's ancient ts, concludes the window "reaches back far enough", and
    trusts a window that in fact starts only seconds ago — silently dropping a
    qualifying failure that sits just outside it.

    Fixture:
      row 0        qualifying failure, ts = now-100   (outside the window)
      rows 1..4    filler, ts = now-3 .. now        (the window's first rows)
      row 5        filler, ts = now-400              (DEEP inversion, in-window)
      rows 6..9    qualifying failures, ts = now-2..now
    Window = rows 1..9. First complete row is 3 s old -> cannot cover -> the
    guard MUST fall through and count row 0 as well (4 total -> rc 8).
    A min()-anchored guard sees 400 s, calls the window sufficient, counts 3,
    and returns 0 — the weakened behaviour this leg exists to forbid.
    """
    now = int(time.time())
    lines = [_row("oc-fg", 7, "d-same", now - 100)]
    lines += [_row("oc-pad", 0, "r%d" % i, now - 3 + i) for i in range(5)]
    lines += [_row("oc-pad", 0, "deep-inversion", now - 400)]
    lines += [_row("oc-fg", 7, "d-same", now - 2 + i) for i in range(4)]
    log = scratch.path / "w-deep.log"
    log.write_text("\n".join(lines) + "\n")

    win = sum(len(ln) + 1 for ln in lines[1:])       # excludes row 0 only
    rc, err, path = _guard_run(run_tool, log, "oc-fg", "d-same",
                               {"OC_LOG_GUARD_WINDOW_BYTES": str(win)})
    assert path == "whole-file", (
        "a deep in-window inversion made the window look sufficient (path=%r) — "
        "the anchor must be the FIRST row, not the minimum: %s"
        % (path, err.strip()[:300]))
    assert rc == 8, (
        "the failure just outside the window was dropped (rc=%s): a min()-"
        "anchored guard accepted a window that starts seconds ago" % rc)


def test_window_partial_first_line_is_ignored(scratch, run_tool):
    """#298: `tail -c` cuts mid-row, so the window's first line is usually a
    PARTIAL row. It must be dropped (not counted, and not allowed to decide the
    sufficiency test), and the guard must still count the 4 real rows."""
    log = scratch.path / "w-partial.log"
    now = int(time.time())
    rows = [_row("oc-pad", 0, "p%d" % i, now - 3000 + i) for i in range(200)]
    rows += [_row("oc-fg", 7, "pp-same", now - 4 + i) for i in range(4)]
    log.write_text("\n".join(rows) + "\n")

    # Pick a window that lands INSIDE the first of the four qualifying rows, so
    # the partial line is one that WOULD have counted if it parsed.
    tail4 = sum(len(r) + 1 for r in rows[-4:])
    cut = tail4 - 20
    rc, err, path = _guard_run(run_tool, log, "oc-fg", "pp-same",
                               {"OC_LOG_GUARD_WINDOW_BYTES": str(cut)})
    assert path in ("window", "whole-file"), "no decision recorded: %s" % err[:200]
    assert rc == 8, (
        "a partial first line broke the count (rc=%s) — it must be dropped, "
        "never counted and never allowed to decide sufficiency" % rc)


def test_window_unreadable_journal_still_fails_open(scratch, run_tool):
    """#298 acceptance 4 / #274: an UNREADABLE journal must fail OPEN (n=0,
    return 0) and must NOT abort init. Both read arms are blind here, so this
    covers the fast path's `tail`/`jq` failure AND the whole-file backstop.

    The file is real to `[ -f ]` and `[ -r ]` but its bytes cannot be read —
    the same shape as the #274 incident, where the guard's own instrument
    failed and `n="$(...)"` tripped errexit, killing the tool at init with no
    message at all."""
    log = scratch.path / "w-unreadable.log"
    log.symlink_to("/proc/self/mem")

    # PREMISE: this really is an unreadable-but-present file. Without this the
    # leg could pass by exercising the trivial "no journal" early return.
    probe = run_tool(["bash", "-c", 'f="$1"; [ -f "$f" ] && [ -r "$f" ] || '
                      'exit 9; tail -c 16 "$f" >/dev/null 2>&1',
                      "_", str(log)], timeout=60)
    assert probe.rc != 0, "fixture is readable; the leg would prove nothing"

    rc, err, path = _guard_run(run_tool, log, "oc-fg", "u-same")
    assert rc == 0, "unreadable journal did not fail OPEN: rc=%s (%s)" % (rc, err[:200])
    assert "FLOOD-GUARD (rc 8)" not in err, "refused on a journal it could not read"


def test_window_bypasses_still_win(scratch, run_tool):
    """#298: the two documented bypasses must still short-circuit BEFORE any
    read, so a bypassed invocation pays nothing and cannot be refused."""
    log = scratch.path / "w-bypass.log"
    now = int(time.time())
    log.write_text("\n".join(
        [_row("oc-fg", 7, "b-same", now - 4 + i) for i in range(6)]) + "\n")

    rc, err, _ = _guard_run(run_tool, log, "oc-fg", "b-same",
                            {"OC_NO_FLOODGUARD": "1"})
    assert rc == 0, "OC_NO_FLOODGUARD=1 did not bypass: rc=%s" % rc
    # a selftest marker must bypass too (and is why no other leg may use one)
    rc2, err2, _ = _guard_run(run_tool, log, "oc-fg", "b-same --selftest")
    assert rc2 == 0, "selftest marker did not bypass: rc=%s" % rc2


# =============================================================================
# section 8 — the guard driven END TO END: 4 real failing invocations (#298)
# =============================================================================
# Acceptance 2 asks for the sequence, not a seeded row set: a lane that runs the
# same failing command four times inside 120 s must be refused on the fifth.
# The tool here is a REAL script that sources lib/oc-log.sh, so the guard runs
# from oc_log_init exactly as it does for the 53 fleet tools — and it is NOT
# named like a selftest, because oc_is_selftest() would return 0 early and the
# leg would prove nothing (the trap #298 names).

_FAILER = """#!/usr/bin/env bash
set -u
source "$1/lib/oc-log.sh"
oc_log_init "oc-fg-driver" "$@"
trap 'oc_log_finish $?' EXIT
exit 7
"""


def _driver(scratch):
    d = scratch.path / "fg-driver"
    d.mkdir(parents=True, exist_ok=True)
    exe = d / "oc-fg-driver"
    exe.write_text(_FAILER.replace("$1/lib", str(cf.TOOLS_DIR) + "/lib"))
    exe.chmod(0o755)
    return exe


def test_four_identical_failing_invocations_then_refusal(scratch, run_tool):
    """#298 acceptance 2 (GREEN half): invocations 1-4 exit 7 and journal their
    failure; the 5th is refused with rc 8. Driven through the real tool, so
    the rows the guard counts are rows the LOGGER wrote, not fixture JSON."""
    exe = _driver(scratch)
    log = scratch.path / "driver.log"
    # OC_TOOLS_NOLOG=0 is REQUIRED: run_tool's default env suppresses the log,
    # and a driver that writes no rows gives the guard nothing to count.
    env = {"OC_TOOLS_LOG": str(log), "OC_LOG_GUARD_DEBUG": "1",
           "OC_TOOLS_NOLOG": "0"}

    # Pre-existing history, so the journal looks like a live one: without it
    # every row is seconds old, the window's oldest row is INSIDE the interval,
    # the sufficiency test correctly refuses to trust the window, and the leg
    # would exercise the backstop instead of the fast path. (That behaviour is
    # itself correct and is pinned by the tiny-journal leg below.)
    now = int(time.time())
    log.write_text("\n".join(
        _row("oc-pad", 0, "pad-%d" % i, now - 4000 + i) for i in range(300)) + "\n")

    for i in range(4):
        res = run_tool([str(exe), "--same"], timeout=120, env=env)
        assert res.rc == 7, "invocation %d: rc=%s (%s)" % (i + 1, res.rc, res.err[:200])
        assert log.is_file() and log.read_text().strip(), \
            "invocation %d wrote no journal row — the guard has nothing to count" % (i + 1)

    fifth = run_tool([str(exe), "--same"], timeout=120, env=env)
    assert fifth.rc == 8, (
        "the 5th identical failure was NOT refused: rc=%s (stderr=%r)"
        % (fifth.rc, fifth.err[:300]))
    assert "FLOOD-GUARD (rc 8)" in fifth.err, "no banner: %r" % fifth.err[:200]
    assert "failed 4x" in fifth.err, "banner miscounts: %r" % fifth.err[:200]
    # and the arm that decided is named, so a slow box cannot fake it
    assert "path=window" in fifth.err, (
        "the fast path did not decide this refusal (%r) — the leg is not "
        "exercising the new arm" % fifth.err[:300])


def test_three_identical_failing_invocations_are_not_refused(scratch, run_tool):
    """#298 NEGATIVE CONTROL for the leg above: the same driver, three times,
    must NOT be refused — otherwise "the 5th exits 8" could be satisfied by a
    guard that refuses everything."""
    exe = _driver(scratch)
    log = scratch.path / "driver3.log"
    env = {"OC_TOOLS_LOG": str(log), "OC_TOOLS_NOLOG": "0"}

    for i in range(3):
        res = run_tool([str(exe), "--same"], timeout=120, env=env)
        assert res.rc == 7, "invocation %d: rc=%s" % (i + 1, res.rc)

    fourth = run_tool([str(exe), "--same"], timeout=120, env=env)
    assert fourth.rc == 7, (
        "3 prior failures armed the guard (rc=%s) — false positive" % fourth.rc)


def test_tiny_fresh_journal_falls_through_and_still_refuses(scratch, run_tool):
    """#298: on a SMALL, FRESH journal the fast path must not win — every row is
    seconds old, so the window cannot be shown to cover the interval and the
    guard falls through to the whole-file scan. Correctness first, speed second:
    a small file is cheap to scan anyway.

    This is the same code path as the sufficiency fall-through, driven through
    the real logger rather than seeded JSON, and it is the leg that would go
    red if someone "optimised" the sufficiency test away."""
    exe = _driver(scratch)
    log = scratch.path / "driver-tiny.log"
    env = {"OC_TOOLS_LOG": str(log), "OC_LOG_GUARD_DEBUG": "1",
           "OC_TOOLS_NOLOG": "0"}

    for i in range(4):
        res = run_tool([str(exe), "--tiny"], timeout=120, env=env)
        assert res.rc == 7, "invocation %d: rc=%s" % (i + 1, res.rc)

    fifth = run_tool([str(exe), "--tiny"], timeout=120, env=env)
    assert fifth.rc == 8, "tiny-journal storm not refused: rc=%s" % fifth.rc
    assert "path=whole-file" in fifth.err, (
        "a fresh journal was trusted as sufficient (window cannot cover the "
        "interval — every row is seconds old): %r" % fifth.err[:300])
