#!/usr/bin/env bash
# =============================================================================
# lib/oc-log.sh — unified tool log (KERNEL batch D0, 2026-08-28, owner order:
# "all tools save also to a single log file we will analyse in future").
#
# Every oc-* tool sources this lib and calls:
#     oc_log_init "<toolname>" "$@"      # right after set -u / arg parse
#     trap 'oc_log_finish $?' EXIT       # merge with any existing EXIT trap
#
# ONE JSONL line per PROCESS is appended at exit to $OC_TOOLS_LOG
# (default: /root/.opencrabs/profiles/ops/opencrabs-dev/tools.log):
#     {"ts":"…Z","tool":"oc-x","actor":"<uuid>","args":"…","exit":0,"secs":1.2,"extra":{},"pid":123}
#
# "per process", not "per invocation": a tool that RE-EXECS itself writes one
# row per process, and `oc-gate` does exactly that (its detach escalation
# re-execs $0 from the immutable mirror, so the parent and the escaped child
# each run this lib's EXIT trap). The rows are distinguished by `pid` — the
# parent's hand-off sets OC_LOG_ENABLED=0 so only the CHILD journals, and the
# child tags extra.detached="1". Before `pid` existed the two rows were
# byte-identical apart from their exit codes, which made a detach look like a
# duplicate write (fork #98). Read a row's `pid` against its `extra` before
# calling two rows a double log.
#
# actor — $OC_ACTOR (a session/role uuid) when set, else "unknown". Every
# oc-* invocation must carry OC_ACTOR=<session-uuid> (owner rule 2026-08-30)
# so floods/behavior stay attributable after the fact (ledger-beats-memory
# guard); an unset tool logs "unknown" so gaps are visible, never silent.
#
# Filterable/searchable by design — jq recipes live in SKILL.md §Unified
# tools log. Per-tool journals (the logging law) are UNTOUCHED: journals stay
# the durable step-by-step record, this file is the cross-tool analysis
# aggregate.
#
# Suppression: the invocation IS a selftest -- either the `--selftest` FLAG or
# the bare `selftest` SUBCOMMAND (each tool dispatches both from one case arm),
# see oc_is_selftest() below -- or OC_TOOLS_NOLOG=1 (the battery sets this so
# suites stay silent). A bare-subcommand selftest used to slip the flag-only
# predicate and log every fixture child it spawned into the PRODUCTION log.
# Degrades to silence (never breaks the host tool): no jq, no line, no write.
# =============================================================================

OC_LOG_ENABLED=0
OC_LOG_TOOL=""
OC_LOG_ARGS=""
OC_LOG_EXTRA="{}"
OC_LOG_START=""

# oc_is_selftest -- TRUE when this invocation is the tool's own selftest.
# M2-21 (2026-09-12, toolsmith): the `--selftest` FLAG is not the only spelling --
# the (now-retired) `oc-deploy` dispatched `--selftest|selftest) selftest "$@" ;;` as ONE
# case arm, and
# the bare SUBCOMMAND slipped the flag-only predicate. Consequence: OC_TOOLS_NOLOG
# was never exported, so every fixture child the selftest spawned was logged to the
# PRODUCTION tools.log -- six fixture shas across two weeks (08-31 -> 09-12) that
# oc-audit-ship read back as ORPHANED dispatches, reddening a gate that fronts
# `oc-ledger commit-pending`. The same predicate guards oc_log_flood_guard, which
# must never trip on a selftest replaying its own failure fixtures.
# First-token match for the bare form ONLY: a VALUE that happens to read
# "selftest" (e.g. `--dir selftest`) must never silence a real invocation.
#
# #749b (2026-10-01, toolsmith): the first-token arm still misfired when the
# VALUE IS the first token. oc-drift-check's first positional is a session uuid
# and `selftest` is legal there, so `oc-drift-check selftest` ran a REAL check
# (rc 1, NO-HISTORY) and wrote NO row at all -- and because OC_TOOLS_NOLOG is
# EXPORTED, the suppression was inherited by its children, so the oc-ledger
# grandchild went dark too. A row never written is indistinguishable from a run
# that never happened. The same hole swallowed the tools whose first positional
# is free text -- oc-log-search (pattern), oc-issue-sweep (query),
# oc-harvest-sweep (branch) -- measured at 0 rows each.
#
# The bare SUBCOMMAND spelling is therefore a property of the TOOLS that
# dispatch one -- exactly five carry a `selftest)` case arm -- and NOT of the
# fleet. oc_log_init sets OC_LOG_TOOL BEFORE this predicate runs, so the arm can
# be scoped to its owners: a free-text positional that reads `selftest` in any
# other tool now logs normally. Battery section 00d holds this list EQUAL to the
# real set of arms in both directions, and its negative control (the env hook
# below) proves the arm is what suppresses the row.
OC_LOG_BARE_SELFTEST_TOOLS_DEFAULT=" oc-commit oc-ledger oc-poll oc-roster oc-watcher-audit "
OC_LOG_BARE_SELFTEST_TOOLS="${OC_LOG_BARE_SELFTEST_TOOLS:-$OC_LOG_BARE_SELFTEST_TOOLS_DEFAULT}"
oc_is_selftest() {
  case " $OC_LOG_ARGS " in
    *" --selftest "*) return 0 ;;
  esac
  case "$OC_LOG_BARE_SELFTEST_TOOLS" in
    *" ${OC_LOG_TOOL:-} "*) [ "${OC_LOG_ARGS%% *}" = "selftest" ] && return 0 ;;
  esac
  return 1
}

oc_log_init() {
  OC_LOG_TOOL="${1:-unknown}"
  shift 2>/dev/null || true
  OC_LOG_ARGS="$*"
  case " $OC_LOG_ARGS " in
    *" --no-log "*)   export OC_TOOLS_NOLOG=1 ;;  # lib-level suppression (E-B1, 2026-08-31): tools no longer pre-scan argv
  esac
  # recursive selftest children stay silent too (M2-21: the bare subcommand counts)
  if oc_is_selftest; then export OC_TOOLS_NOLOG=1; fi
  if [ "${OC_TOOLS_NOLOG:-0}" = "1" ]; then
    OC_LOG_ENABLED=0
    return 0
  fi
  OC_LOG_ENABLED=1
  # #253: when this invocation runs with OC_LOG_FIXTURE=1 it DECLARES itself a
  # fixture in the row's extra, so a census over tools.log can exclude test
  # traffic by construction instead of guessing from the args spelling. The
  # declaration is an env hook (OC_LOG_FIXTURE), NOT a behaviour change: with
  # the hook unset the lib is byte-for-byte the pre-#253 lib. Deliberate order:
  # the hook fires AFTER the suppression branch, so a suppressed invocation
  # (no row at all) is also unmarked -- a marker on a row that does not exist
  # is meaningless, and suppression always wins. A row written WITHOUT the
  # hook but with selftest-shaped args is exactly the pre-#253 class the
  # marker exists to end. (First cut had the hook BEFORE the branch; that was
  # also a live bug -- oc_log_extra is guarded by OC_LOG_ENABLED, which is
  # still unset there, so a fresh shell dropped the marker silently.)
  if [ "${OC_LOG_FIXTURE:-0}" = "1" ]; then oc_log_extra "fixture" "1"; fi
  OC_LOG_START="$(date +%s.%N)"
  oc_log_flood_guard
  # Signal honesty (#74, A3-lane report 2026-09-03): an async kill left $? at
  # the last COMPLETED command (usually 0), so the EXIT trap journaled an
  # exit-0 success row for an interrupted invocation. Trap TERM/INT/HUP and
  # exit 128+N: the EXIT trap then logs the true kill status, and extra.signal
  # names the signal — "interrupted" can never read as "success".
  trap 'oc_log_extra "signal" "TERM"; exit 143' TERM
  trap 'oc_log_extra "signal" "INT";  exit 130' INT
  trap 'oc_log_extra "signal" "HUP";  exit 129' HUP
  return 0
}

# OC_LOG_JQ_TS — unified-log timestamp -> epoch seconds, as a jq FUNCTION
# DEFINITION to prepend to any reader program. Producers write the ts in TWO
# forms: this lib emits `…Z` (date -u +%Y-%m-%dT%H:%M:%SZ) and the questions
# register emits `…+00:00` (datetime.isoformat). That tool used to be vendored
# here at tools/state/oc-questions and LEFT THIS TREE 2026-12-30 (owner ruling:
# it belongs only in the meta-factory), but its rows are in the log to stay —
# the log is append-only.
# jq's fromdateiso8601 accepts ONLY the Z form and yields null for an offset, so
# the naive read `(.ts // "" | fromdateiso8601? // 0)` silently DROPS every
# +00:00 row — #738: oc_log_flood_guard below was blind to the register, the one
# tool it exists to stop, and the failure mode was silent. ONE home for the
# reader: splice it as ADJACENT quoted strings so a consumer keeps its own
# single-quoted program —
#     jq -R -r "$OC_LOG_JQ_TS"'… | select((ts_epoch) >= $cutoff)'
OC_LOG_JQ_TS='def ts_epoch: (.ts // "" | sub("\\+00:00$";"Z") | fromdateiso8601? // 0);'

# OC_LOG_GUARD_SEL — the flood guard's MATCH PREDICATE, as ONE jq definition
# shared by both read paths (#298). The windowed read and the whole-file
# fall-through must agree row-for-row, or the fast path would answer a subtly
# different question than the backstop it replaces. Every clause below is a
# property with an incident behind it:
#   .tool == $tool and .args == $args  — IDENTICAL tool+args only (F-L4 limit,
#                                        documented; deliberately NOT widened)
#   (.exit // 0) != 0                  — a success is not a failure
#   $vrc == null or .exit != $vrc      — a declared VERDICT rc is not a failure
#                                        (#68-follow-up)
#   (ts_epoch) >= $cutoff              — the 120 s window
OC_LOG_GUARD_SEL='def guard_hit: (.tool == $tool and .args == $args and ((.exit // 0) != 0))
  and ($vrc == null or (.exit // 0) != $vrc)
  and ((ts_epoch) >= $cutoff);'

# OC_LOG_GUARD_WINDOW_BYTES — how much of the journal's TAIL the fast path reads
# (#298). On 2026-12-01 the live journal measured 24.9 MB / 105k rows and 262144
# B of its tail held 982 rows spanning 34,049 s (9.5 h) — ~285x the 120 s
# interval — and read in ~0.04-0.06 s against ~1.0-1.9 s for the whole-file
# scan. That span is a property of THIS fleet's traffic rate, not a guarantee:
# on a much busier journal 256 KB could be less than 120 s, in which case the
# sufficiency test falls through and the guard stays correct — only slower.
OC_LOG_GUARD_WINDOW_BYTES_DEFAULT=262144
OC_LOG_GUARD_WINDOW_BYTES="${OC_LOG_GUARD_WINDOW_BYTES:-$OC_LOG_GUARD_WINDOW_BYTES_DEFAULT}"

# OC_LOG_GUARD_SKEW_SECS — margin on the sufficiency test (#298), bounding the
# delay between a row's `date -u` sample and its append. ts is NOT strictly
# non-decreasing on a live journal (measured 2026-12-01: 8 inversions, worst
# 16 s), because oc_log_finish samples `date -u` BEFORE taking the append
# flock. 30 s is ~2x the worst ever observed; see the long note in
# oc_log_flood_guard for why the anchor is the FIRST row and not the minimum.
OC_LOG_GUARD_SKEW_SECS_DEFAULT=30
OC_LOG_GUARD_SKEW_SECS="${OC_LOG_GUARD_SKEW_SECS:-$OC_LOG_GUARD_SKEW_SECS_DEFAULT}"

# oc_tools_log_path — THE canonical tools.log path, and the ONLY place the
# fallback chain is written down (factory #274). Precedence: OC_TOOLS_LOG >
# OC_DEV_STATE > the profile default.
#
# WHY A HELPER AND NOT AN EXPRESSION: the writer (oc_log_finish) and every
# READER of the journal carried their own copy of this chain. `oc-gate`'s C-F2
# dedup guard carried a VARIANT — `[ -f "${OC_TOOLS_LOG:-/nonexistent}" ]`, with
# no default resolution at all — so on the normal agent path (OC_TOOLS_LOG
# unset) the guard tested a path that never exists, skipped itself SILENTLY, and
# every dispatch ran guardless: five same-ref dispatches minutes apart, each
# concurrency-cancelling the previous one (#274). Writer and reader disagreed
# about where the journal lives, and only the writer was right. A duplicated
# default IS that drift, so the resolution lives here once and every reader
# calls it.
#
# Prints the path on stdout. PURE: no mkdir, no touch, no side effects — a
# reader must be able to ask where the journal is WITHOUT creating it (a reader
# that creates the file it is about to read turns "no journal yet" into "empty
# journal", which is the confusion this fix exists to end).
oc_tools_log_path() {
  printf '%s\n' "${OC_TOOLS_LOG:-${OC_DEV_STATE:-$HOME/.opencrabs/profiles/ops/opencrabs-dev}/tools.log}"
}

# oc_log_scan <log> <jq-args...> — WHOLE-FILE JSONL scan, NO line cap (#274).
#
# Two properties, and both are the fix:
#
#   1. NO `tail -n N`. A line cap is not a time bound and cannot stand in for
#      one. `oc-gate`'s C-F2 dedup read `tail -n 300`, which on this fleet spans
#      ~4 minutes (117 oc-ledger + 69 oc-lint-laws + 51 oc-gate rows per 300)
#      while a carrier build runs 15-40 — so the intended 6h window was defeated
#      by the cap and a lane re-dispatching ten minutes later saw no witness.
#      The CALLER's ts_epoch cutoff is the bound; the cap was redundant and
#      harmful.
#
#   2. THE RETURN CODE SEPARATES "no match" FROM "could not look". `jq -R`
#      piped through a `tail` returns the tail's rc, so an unreadable journal
#      and an empty result were the same answer — which is how a guard ends up
#      reporting "no duplicate" about a file it never opened (#274). Here a
#      read failure is rc 4 and jq's own failure propagates, so the caller must
#      decide; it can no longer accidentally treat blindness as a clean scan.
#
# Prints matching rows in file order, one per line. PURE: reads only.
oc_log_scan() {
  local _lf="${1:-}"
  [ -n "$_lf" ] || return 3
  shift
  [ -f "$_lf" ] && [ -r "$_lf" ] || return 4
  jq -R -r "$@" "$_lf" 2>/dev/null
}

# VERDICT RCS — the clause the guard was missing (#68-follow-up, toolsmith
# 2026-11-20, reported by lane aaa8d8ae). RC-CONTRACT.md declares, per tool,
# which non-zero codes are VERDICTS (the tool worked and answered) rather than
# failures. The guard counted EVERY non-zero exit as a failure, so four lanes
# legitimately reading a verdict inside one 120s window armed it against the
# whole fleet and the 5th run was refused rc 8. Measured live before the fix:
# `oc-ledger law-digest` 33 rows, `check-version` 27, `cadence` 8 — all rc-1
# verdicts, and the DRIFT they reported was TRUE (an unbumped law). Every lane
# was punished for reading correctly, and `oc-drift-check` then swallowed the
# rc 8 and reported a CLEANER run than it had (see its law_note else-branch).
#
# THE LIST IS DERIVED, NOT INVENTED. Every entry below is a tool whose
# RC-CONTRACT.md row declares rc 1 as an OUTCOME (`0 <ok> / 1 <finding>`) AND
# whose work is READ-ONLY. A battery leg asserts both halves against the
# contract, so an entry that outlives its contract row reddens instead of
# silently widening the exemption.
#
# DELIBERATELY ABSENT, each because rc 1 there is NOT a benign answer:
# #   oc-branch-sweep      1 = "deletions"               — destructive; 4x IS a storm
#   oc-fmt               1 = "formatting diffs"        — may write
#   oc-mutate            1 = "not proven"              — expensive; retry storm
#   oc-issue-dispatch / oc-harvest-dispatch / oc-harvest-census / oc-census
#                        1 = refused/vetting-failed   — refusal, not an answer
#   oc-smoke             1 = "Smoke FAIL"              — writes a ledger row, closes
#   oc-seal        1 = bare noop                 — keep the guard strict
# #353: oc-upstream-delta was DROPPED from the list above, not kept for its
#   rc 1 "delta present" verdict: the tool is archived, so it has no RC-CONTRACT
#   register row and test_verdict_rc_list_agrees_with_contract (infra/
#   test_flood_guard.py) refuses an entry that outlives its row. Same move #348
#   made for oc-harvest-sweep. Nothing invokes the tool, so the guard's
#   verdict-rc exemption would protect a name no process can log.
#   oc-verify-job / oc-verify-order / oc-pr-atomicity /
#   oc-verify-artifact   1 = legacy USAGE code         — exempting it hides a
#                                                        real usage bug
OC_LOG_VERDICT_RCS_DEFAULT=" oc-ledger:1 oc-drift-check:1 oc-lint-laws:1 oc-vendor-drift:1 oc-claims-single-source:1 oc-health:1 oc-issue-sweep:1 oc-log-search:1 oc-pr-fault-scope:1 oc-rebase-safety:1 oc-audit-ship:1 oc-smoke-evidence:1 oc-tg-audit:1 oc-watcher-audit:1 "
OC_LOG_VERDICT_RCS="${OC_LOG_VERDICT_RCS:-$OC_LOG_VERDICT_RCS_DEFAULT}"

# oc_log_flood_guard — C-F1 (lens C 2026-08-31, owner "Go all"): a runaway
# lane re-invoking a failing tool in a loop (evidence: 140-row storm, one
# night) is refused at init. Counts PRIOR failed invocations with identical
# tool+args in the last 120s; >=4 prior failures -> the 5th attempt exits 8
# with a loud stderr banner. Bypass: OC_NO_FLOODGUARD=1 (selftests always
# bypass — a selftest replaying failures must not trip its own guard).
# Known limit (F-L4, v0.4.77): the guard matches IDENTICAL tool+args only —
# varying-arg storms (timestamps/run-ids interpolated into args) never trip
# rc 8; identical-args loops do.
oc_log_flood_guard() {
  [ "${OC_NO_FLOODGUARD:-0}" = "1" ] && return 0
  if oc_is_selftest; then return 0; fi   # M2-21: the bare `selftest` subcommand bypasses too
  command -v jq >/dev/null 2>&1 || return 0
  local logf; logf="$(oc_tools_log_path)"
  [ -f "$logf" ] || return 0
  local cutoff n
  cutoff="$(($(date +%s) - 120))"
  # The tool's declared VERDICT rc, if any: a run that exits with it was working,
  # not failing, so it must not arm the guard (#68-follow-up).
  local vrc=""
  case " $OC_LOG_VERDICT_RCS " in
    *" ${OC_LOG_TOOL:-}:1 "*) vrc="1" ;;
  esac
  # --- bounded lookback (factory #298) ---------------------------------------
  # This guard runs at INIT of all 53 tools that source this lib, and it used to
  # re-scan the WHOLE journal every time — 24.9 MB / 105k rows / ~4-5 s here on
  # 2026-12-01. The 120 s window is the only part the answer depends on, so read
  # the TAIL first and fall back to the whole file when the tail cannot be shown
  # to cover the window.
  #
  # THE SUFFICIENCY TEST IS THE WHOLE FIX, and it is NOT a heuristic. Rows are
  # appended in time order, so if the OLDEST complete row in the window is older
  # than the cutoff, every row before the window is older still and the windowed
  # count is authoritative. Otherwise — oldest row inside the window, empty
  # window, no complete rows, jq or tail failed — fall through to oc_log_scan.
  #
  # WHY THE ANCHOR IS THE FIRST ROW, AND WHY A MARGIN. The naive premise ("ts
  # is non-decreasing across writers") is FALSE on this journal, and #298
  # asserted it. oc_log_finish samples `date -u` BEFORE it takes the append
  # flock, so a writer descheduled between the two appends a row whose ts is
  # EARLIER than rows already on disk. MEASURED 2026-12-01 on the live
  # 105,321-row journal: 8 epoch inversions, the largest 16 s.
  #
  # The bound that matters: a row OUTSIDE the window was appended before the
  # window's first row W, so its ts was sampled before W's append, i.e.
  #   ts(outside) < t_append(W) <= ts(W) + delay(W)
  # where delay(W) is W's own sample-to-append gap. So the test is anchored on
  # the FIRST COMPLETE ROW's ts — not on the window's MINIMUM ts. That
  # distinction is load-bearing, not pedantic: an inverted row is BY DEFINITION
  # a row with a large delay(W), so anchoring on the minimum would pick exactly
  # the row whose delay breaks the bound and would accept a window that cannot
  # cover the interval. The battery's anchor leg drives that case (a 200 s
  # inversion inside the window) and reddens a min()-anchored guard.
  #
  # OC_LOG_GUARD_SKEW_SECS covers delay(W) and defaults to 30 — ~2x the largest
  # inversion ever measured here (16 s). It is an EMPIRICAL bound, stated as
  # such: a >30 s deschedule between `date -u` and the flock would defeat it,
  # and the failure mode is a window accepted one interval too early, which is
  # exactly the silent weakening #298 warns about. A margin too large only costs
  # a whole-file scan, so the error is biased toward correctness.
  local _win="${OC_LOG_GUARD_WINDOW_BYTES:-$OC_LOG_GUARD_WINDOW_BYTES_DEFAULT}"
  case "$_win" in ''|*[!0-9]*) _win="$OC_LOG_GUARD_WINDOW_BYTES_DEFAULT" ;; esac
  [ "$_win" -gt 0 ] 2>/dev/null || _win="$OC_LOG_GUARD_WINDOW_BYTES_DEFAULT"
  local _skew="${OC_LOG_GUARD_SKEW_SECS:-$OC_LOG_GUARD_SKEW_SECS_DEFAULT}"
  case "$_skew" in ''|*[!0-9]*) _skew="$OC_LOG_GUARD_SKEW_SECS_DEFAULT" ;; esac
  local _wres="" _wn="" _wanchor="" _wbad=""
  # `reduce inputs` emits ONE line: "<windowed count> <first complete row's
  # ts_epoch, or -1>". The window's first line is routinely a PARTIAL row cut
  # mid-object by `tail -c`; fromjson? drops it, so it can neither be counted
  # nor become the anchor (falling to the next row can only move the anchor
  # LATER in file order, i.e. toward falling through — never toward trusting).
  _wres="$(tail -c "$_win" "$logf" 2>/dev/null | jq -n -R -r \
    --arg tool "$OC_LOG_TOOL" --arg args "${OC_LOG_ARGS:0:500}" \
    --argjson cutoff "$cutoff" --argjson vrc "${vrc:-null}" \
    "$OC_LOG_JQ_TS$OC_LOG_GUARD_SEL"'reduce inputs as $ln ({n: 0, anchor: null};
      ($ln | fromjson? // null) as $r
      | if $r == null then .
        else (if .anchor == null then .anchor = ($r | ts_epoch) else . end)
        | (if ($r | guard_hit) then .n += 1 else . end)
        end)
    | "\(.n) \(.anchor // -1)"' 2>/dev/null)" || _wres=""
  _wn="${_wres%% *}"
  _wanchor="${_wres##* }"
  # NUMERIC VALIDATION IS PART OF THE SOUNDNESS, not politeness: a non-numeric
  # field would make `-lt` error, and an errored test must FALL THROUGH, never
  # be read as "sufficient". Both fields must be all-digits, and the anchor must
  # be >= 1: `-1` is jq's "no complete row" and `0` is ts_epoch's "the anchor
  # row's ts did not parse", neither of which proves anything.
  case "$_wn" in ''|*[!0-9]*) _wbad=1 ;; esac
  case "$_wanchor" in ''|*[!0-9]*) _wbad=1 ;; esac
  [ "${_wanchor:-0}" -ge 1 ] 2>/dev/null || _wbad=1
  local _path="whole-file"
  if [ -z "$_wbad" ] && [ "$_wanchor" -lt "$((cutoff - _skew))" ]; then
    n="$_wn"
    _path="window"
  fi
  # `-c` is LOAD-BEARING, not cosmetic (#770): the selector emits the matched ROW
  # OBJECT, and jq PRETTY-PRINTS objects by default -- `-r` only affects STRINGS.
  # So one matched row printed NINE lines (`{`, seven field lines, `}`) and the
  # `wc -l` below counted LINES, not MATCHES: a population of ONE read as n=9 and
  # the guard refused a lane whose single precondition failure had already been
  # fixed. `-c` puts each object on one line so the count is a count of rows.
  # WHOLE FILE, no line cap, and an UNREADABLE journal must not abort init
  # (#274). The old `tail -n 300 | jq | wc -l` under `set -o pipefail` made the
  # tail's failure the pipeline's rc, so `n="$(...)"` tripped errexit and the
  # TOOL died at init with rc 1 and no message — a worse silence than the one
  # this guard implements. A rate limit may fail OPEN; it must not fail LOUD in
  # the wrong direction. `|| n=0` is that fail-open, and it is only reachable
  # when the scan could not run (oc_log_scan returns 4), never on a clean read.
  # This arm is now the FALL-THROUGH: it runs whenever the window could not be
  # proven to cover the interval, and it remains the correctness backstop.
  if [ -z "${n:-}" ]; then
    n="$(oc_log_scan "$logf" -c \
      --arg tool "$OC_LOG_TOOL" --arg args "${OC_LOG_ARGS:0:500}" --argjson cutoff "$cutoff" \
      --argjson vrc "${vrc:-null}" \
      "$OC_LOG_JQ_TS$OC_LOG_GUARD_SEL"'fromjson? | select(guard_hit)' 2>/dev/null | wc -l)" || n=0
  fi
  # OC_LOG_GUARD_DEBUG=1 names the arm that decided, on stderr. Inert by default;
  # the battery's #298 legs read it so "the fast path won" is OBSERVED rather
  # than inferred from a stopwatch (a slow box cannot prove which arm ran).
  if [ "${OC_LOG_GUARD_DEBUG:-0}" = "1" ]; then
    echo "FLOOD-GUARD-DEBUG path=$_path win=${_win}B rows=$_wn anchor=${_wanchor:--} cutoff=$cutoff skew=$_skew n=${n:-?}" >&2
  fi
  if [ "${n:-0}" -ge 4 ]; then
    echo "FLOOD-GUARD (rc 8): $OC_LOG_TOOL with identical args already failed ${n}x in the last 120s — refusing to run again." >&2
    echo "  Fix the underlying failure, change the args, or set OC_NO_FLOODGUARD=1 to bypass (and say why in the lane journal)." >&2
    exit 8
  fi
  return 0
}

# oc_log_extra <key> <value> — add a string field to the invocation's extra{}
oc_log_extra() {
  [ "${OC_LOG_ENABLED:-0}" = "1" ] || return 0
  command -v jq >/dev/null 2>&1 || return 0
  OC_LOG_EXTRA="$(jq -cn --argjson e "${OC_LOG_EXTRA:-{\}}" --arg k "${1:-}" --arg v "${2:-}" \
    '$e + {($k): $v}' 2>/dev/null)" || OC_LOG_EXTRA="{}"
  return 0
}

# oc_log_rotate -- bound the log's GROWTH (factory #80). The file is append-only
# and rewritten on nearly every tool call; unbounded it reached 19.4 MB, and
# while it was still TRACKED that made every ledger stamp commit a full copy
# under the global lock (6,199 commits, .git at 3.9 GB, 90 s lock timeouts that
# silently cost lanes their ledger trail). Untracking stopped the COMMITS; this
# stops the FILE. Called from inside the same flock as the append, so a
# concurrent writer can never observe a half-rotated pair.
# One generation is kept ($logf.1, already covered by .gitignore's tools.log.*):
# the flood guard only reads the last 300 rows, so a single generation is ample
# history, and the disk bound is 2 x the cap rather than unbounded.
oc_log_rotate() { # $1 = log path
  local _lf="${1:-}"
  [ -n "$_lf" ] && [ -f "$_lf" ] || return 0
  local _cap="${OC_TOOLS_LOG_MAX_BYTES:-33554432}"
  case "$_cap" in ''|*[!0-9]*) _cap=33554432 ;; esac
  [ "$_cap" -gt 0 ] || return 0
  local _sz; _sz="$(wc -c <"$_lf" 2>/dev/null || echo 0)"
  case "$_sz" in ''|*[!0-9]*) return 0 ;; esac
  [ "$_sz" -ge "$_cap" ] || return 0
  mv -f "$_lf" "$_lf.1" 2>/dev/null || return 0
  : > "$_lf" 2>/dev/null
  return 0
}

# oc_log_finish <exit-code> — append the JSONL line. Never fails, never
# changes the host tool's exit code.
oc_log_finish() {
  local rc="${1:-0}"
  [ "${OC_LOG_ENABLED:-0}" = "1" ] || return 0
  command -v jq >/dev/null 2>&1 || return 0
  local end secs line logf
  end="$(date +%s.%N)"
  secs="$(awk -v s="${OC_LOG_START:-$end}" -v e="$end" 'BEGIN { printf "%.1f", e - s }' 2>/dev/null)"
  [ -n "$secs" ] || secs="0.0"
  line="$(jq -cn \
    --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --arg tool "$OC_LOG_TOOL" \
    --arg actor "${OPENCRABS_SESSION_ID:-${OC_ACTOR:-unknown}}" \
    --arg args "${OC_LOG_ARGS:0:500}" \
    --argjson exit "$rc" \
    --arg secs "$secs" \
    --argjson pid "$$" \
    --argjson extra "${OC_LOG_EXTRA:-{\}}" \
    '{ts:$ts, tool:$tool, actor:$actor, args:$args, exit:$exit, secs:($secs|tonumber), pid:$pid, extra:$extra}' 2>/dev/null)" || return 0
  [ -n "$line" ] || return 0
  logf="$(oc_tools_log_path)"
  mkdir -p "$(dirname "$logf")" 2>/dev/null
  if command -v flock >/dev/null 2>&1; then
    ( flock -x 9; oc_log_rotate "$logf"; printf '%s\n' "$line" >>"$logf" ) 9>>"$logf.lock" 2>/dev/null \
      || { oc_log_rotate "$logf"; printf '%s\n' "$line" >>"$logf" 2>/dev/null; }
  else
    oc_log_rotate "$logf"
    printf '%s\n' "$line" >>"$logf" 2>/dev/null
  fi
  return 0
}

# oc_ledger_path -- THE canonical ledger path (v0.4.38 precedence: OC_LEDGER >
# OC_DEV_STATE > profile default). #177: the default is the record (events.jsonl).
# There is no fallback to the retired workers-ledger.json view.
# A caller with its own ledger source (a --ledger flag, a fixture) parses that
# itself and skips this helper.
oc_ledger_path() {
  if [ -n "${OC_LEDGER:-}" ]; then
    printf '%s\n' "$OC_LEDGER"
    return 0
  fi
  local dir="${OC_DEV_STATE:-$HOME/.opencrabs/profiles/ops/opencrabs-dev}"
  printf '%s\n' "$dir/events.jsonl"
}

# oc_session_trailer <commit-message-text> — Duty-6 lens F task 2 (v0.4.91 batch)
# ONE Session-Id convention for ALL tools: git interpret-trailers semantics —
# the LAST Session-Id trailer wins (trailers are an ordered stack; the last one
# is the most recent attribution). Replaces the head -1 (oc-verify-order) vs
# tail -1 (oc-attrib) split that let one quoted-trailer message validate as
# signed but attribute as unsigned.
#
# rc: 0 = answered (stdout carries the uuid, or is EMPTY when the message holds
# no Session-Id trailer at all) · 3 = git interpret-trailers could not run, so
# the answer is UNKNOWN (#266). The two outcomes used to be indistinguishable
# because both printed nothing and `2>/dev/null` discarded the reason: under
# fork pressure (this box's `pids.max=64`) a starved fork() makes git exit 128,
# the trailer degrades to empty, and oc-attrib reports the commit as unsigned —
# failing at its FIRST MAPPING ASSERTION (`selftest: mapped row wrong rc=1`),
# which describes a mapping bug when the cause is external and transient.
#
# THE EXTRACTION LIVES INSIDE THIS FUNCTION, and that is load-bearing. Every
# caller used to pipe the helper's stdout into `tr`/`sed`, and a pipeline's
# status is its LAST command's, so a `tr` returning 0 masked git's 128. Two
# callers happened to run under `set -o pipefail` and `oc-fanout` did not, which
# made correctness a property of each caller's shell options rather than of this
# function. With no pipe crossing the boundary, `sid="$(oc_session_trailer
# "$msg")"` carries rc 3 to EVERY caller, pipefail or not — which is why callers
# must not re-add one.
#
# There is NO grep fallback: this needs git's trailer parser (last-wins over an
# ordered stack is precisely what a grep cannot express). A caller that cannot
# run git gets rc 3 and says so, rather than a silent empty that reads as
# "unsigned".
oc_session_trailer() { # stdin/arg: commit message text; stdout: uuid or empty; rc 3 = git unavailable
  local msg="${1:-}" parsed
  [ -n "$msg" ] || msg="$(cat)"
  parsed="$(printf '%s\n' "$msg" | git interpret-trailers --parse 2>/dev/null)" || return 3
  printf '%s\n' "$parsed" | sed -n 's/^[Ss]ession-[Ii][Dd]:[[:space:]]*//p' | tail -1
}

# oc_issue_ref_bare <commit-message-text> — factory #436: does the message carry
# a BARE `Issue-Ref: #N` trailer (no `owner/repo` prefix)?
#
# WHY THIS PREDICATE EXISTS
#   A bare `#N` trailer is not a "sloppy" reference that still points somewhere
#   useful — it points at a DIFFERENT ISSUE SPACE. GitHub autolinks `#428` in a
#   commit message to issue 428 of the repository the commit LANDS IN (the fork
#   `leshchenko1979/opencrabs`), not to the factory issue of that number. So the
#   citation is not vague, it is WRONG, and it is wrong silently.
#   Measured 2026-12-28 over the last 60 commits of fork `origin/main`: 3 of 60
#   carried a bare ref — 0c499562b `Issue-Ref: #428` (fork #428 is CLOSED and is
#   another issue), a926d4d38 and 2faa5a962 `Issue-Ref: #1299` — against 52 of 60
#   carrying the slug-qualified form, so the delta is visible to the instrument
#   rather than inferred. All three came from a RAW `git commit` (no oc-commit row
#   in the tools log), which is why the check has to live downstream of the
#   wrapper: `oc-commit` derives a qualified ref, and nothing refused a lane that
#   walked past it.
#
# WHAT COUNTS — a comma-separated value is judged PART BY PART, exactly the split
#   `tools/lib/oc_claims.py:parse_issue_ref_value` already performs. So
#   `Issue-Ref: leshchenko1979/opencrabs#1295, #1310` FIRES on the second part
#   (it autolinks) while `Issue-Ref: leshchenko1979/opencrabs#1295, opencrabs#1310`
#   does not. A value that carries a slug anywhere in the whole string is NOT
#   cleared as a unit: that would let one qualified part launder a bare sibling.
#
# ABSENT IS NOT BARE. A message with NO Issue-Ref trailer at all returns 1, the
#   same as a clean one — no new law is invented here. The existing law already
#   tolerates it (`oc-commit --session-id-only` emits Session-Id alone with no
#   Issue-Ref, and `tools/lib/oc_claims.py` accepts that), and the caller decides
#   what absence means; this predicate only answers "is this citation mangled".
#
# rc: 0 = AT LEAST ONE bare value (stdout: one `Issue-Ref: <value>` line per
#           offending trailer, so a caller can quote the evidence verbatim)
#     1 = none — every value is slug-qualified, or there is no Issue-Ref at all
#     3 = git interpret-trailers could not run, so the answer is UNKNOWN. Same
#         discriminator as oc_session_trailer above and for the same reason
#         (#266): an unreadable trailer set must never read as "clean", and the
#         extraction stays INSIDE this function so no caller can mask the rc
#         with a pipe.
oc_issue_ref_bare() { # stdin/arg: commit message text; stdout: offending lines; rc 0/1/3
  local msg="${1:-}" parsed line rest part digits found=0 hit=0
  [ -n "$msg" ] || msg="$(cat)"
  parsed="$(printf '%s\n' "$msg" | git interpret-trailers --parse 2>/dev/null)" || return 3
  while IFS= read -r line; do
    case "$line" in
      [Ii]ssue-[Rr]ef:*) ;;
      *) continue ;;
    esac
    rest="${line#*:}"
    hit=0
    while [ -n "$rest" ]; do
      part="${rest%%,*}"
      case "$rest" in
        *,*) rest="${rest#*,}" ;;
        *)   rest="" ;;
      esac
      part="$(printf '%s' "$part" | tr -d '[:space:]')"
      [ -n "$part" ] || continue
      case "$part" in
        '#'[0-9]*)
          digits="${part#\#}"
          case "$digits" in
            ''|*[!0-9]*) : ;;   # `#12a` / `#` — not a bare reference
            *) hit=1 ;;
          esac ;;
        *) : ;;                 # slug-qualified (`owner/repo#N`) or not a ref
      esac
    done
    # ONE line per OFFENDING TRAILER, not per offending part: `Issue-Ref: #1, #2`
    # is one trailer with two bare parts, and quoting it twice reads like two
    # separate defects.
    if [ "$hit" = 1 ]; then printf '%s\n' "$line"; found=1; fi
  done <<< "$parsed"
  [ "$found" = 1 ]
}

# oc_issue_ref_bare_range <repo-dir> <rev-range> — factory #436: does ANY commit
# in the range carry a BARE `Issue-Ref: #N` (var: oc_issue_ref_bare)?
#
#     rc 0  AT LEAST ONE offender (stdout: one `  <sha9> Issue-Ref: #N` line each)
#     rc 1  clean — every Issue-Ref in the range is slug-qualified, or absent
#     rc 3  INSTRUMENT fault — git could not LIST the range, or the predicate
#           reported its own rc 3 on a commit. NEVER read as clean: an unreadable
#           trailer set answering "properly cited" is the #266 class.
#
# THE RANGE, NOT THE TIP. A branch that rebases in carrying three commits lands
# all three, so a tip-only check passes a branch whose first two are mangled.
# On a one-commit branch `origin/main..HEAD` is the same set as the tip alone,
# which is why the wider range costs nothing and closes the multi-commit case.
#
# Why it lives HERE and not in a caller: two tools push to `refs/heads/main`
# (tools/ship/oc-land, and tools/ship/oc-build's ship leg reached through
# oc-ship), and #284 was two copies of ONE helper answering differently. One
# loop, one answer, so the number an operator measures with
# `oc-land --scan-range` is the number both refusals read.
oc_issue_ref_bare_range() { # $1=repo dir  $2=rev-range -> evidence on stdout; rc 0/1/3
  local d="$1" rng="$2" revs bc row brc out=""
  revs="$(git -C "$d" rev-list "$rng" 2>/dev/null)" || return 3
  while IFS= read -r bc; do
    [ -n "$bc" ] || continue
    row="$(oc_issue_ref_bare "$(git -C "$d" log -1 --format=%B "$bc" 2>/dev/null)")" && brc=0 || brc=$?
    case "$brc" in
      # 9-hex: the abbreviation the fork repo's own `git log --oneline` prints,
      # so an operator can paste the sha straight back into a git command.
      0) out="${out:+$out
}  ${bc:0:9} ${row}" ;;
      1) : ;;
      *) return 3 ;;
    esac
  done <<BARE_REVS
$revs
BARE_REVS
  [ -n "$out" ] || return 1
  printf '%s\n' "$out"
}

# oc_has <haystack> <needle> — LITERAL substring test; rc 0 present / 1 absent.
# (#537) The SIGPIPE-free replacement for the fleet's `echo "$out" | grep -q PAT`
# idiom, which under `set -o pipefail` is a latent FALSE NEGATIVE: `grep -q`
# exits at the FIRST match and closes the pipe, the writer (`echo`/`printf`, a
# shell builtin) then takes SIGPIPE, and the pipeline's status becomes 141 —
# not 0 — so the compound is false EVEN THOUGH THE PATTERN MATCHED. Whether it
# fires is a race gated by payload size and by whether a newline follows the
# match; 129 sites in the echo form and 78 in the printf form carry the class.
#
# `case` matches inside the shell itself — no pipe, no second process, so the
# status is the comparison's alone and cannot be the writer's.
#
# The needle is QUOTED inside the case arm. That is what makes it a literal
# substring rather than a pattern, and it is load-bearing: unquoted, real tokens
# from this corpus are PARSE-TIME syntax errors, not wrong matches —
#     case "$out" in *Draft: true (--draft)*)  -> syntax error near `true'
#     case "$out" in *age: 0.3h*)              -> syntax error near `0.3h*'
#
# Quoting also makes glob metacharacters in the needle literal: a needle of `*`
# matches a literal `*`, NOT "anything" — the deliberate difference from grep,
# which would read it as a pattern. An EMPTY needle matches everything (every
# string contains the empty string), mirroring `grep -q ""`.
#
# Safe under `set -u` (both params default) and `set -o pipefail` (no pipeline).
oc_has() { # <haystack> <needle> -> 0 present / 1 absent
  case "${1:-}" in *"${2:-}"*) return 0 ;; *) return 1 ;; esac
}

# J-5 (c23): the newline-safe append predicate has ONE home.
# An unterminated append poisons the NEXT writer -- the last row of the log
# glues onto the first line of the new one, and the damage is silent (a reader
# sees a longer line, never an error). Two tools each hand-rolled this check
# before this helper existed (oc-smoke's append_log_safe, oc-smoke-evidence's
# append_log); they were functionally identical, which is the shape the
# single-source guard exists to collapse. Cost already paid: proposal n=4177,
# the glued-rows incident on lane c10cd97b (2026-09-12).
oc_append_line_safe() { # <file> <line> -> appends, terminating a prior unterminated row
  local f="${1:-}" c="${2:-}"
  [ -n "$f" ] || return 2
  mkdir -p "$(dirname "$f")" 2>/dev/null || true
  if [ -s "$f" ] && [ -n "$(tail -c 1 "$f" 2>/dev/null || true)" ]; then
    printf '\n' >> "$f"   # terminate the previous writer's unterminated row
  fi
  printf '%s\n' "$c" >> "$f"
}

# #588: the CHARACTER-safe clip has ONE home.
# `cut -c1-N` counts BYTES under C.UTF-8 (this box's locale), not characters.
# A cap landing inside a multi-byte character leaves a DANGLING LEAD BYTE, and
# appending a literal ellipsis after it yields a string no UTF-8 reader can
# decode — the whole file then fails a plain text read. Measured on the live
# smoke-verdicts.log: 2 rows carry `...PASS \xe2\xe2\x80\xa6[tru`, and
# `open(path, encoding='utf-8').read()` dies on them. The damage is silent to
# grep/tail, which is why it survived a green battery.
# Bash's `${var:0:N}` is character-safe (and this lib is bash-only: it already
# uses `local`). Use it for ANY text that can hold non-ASCII.
oc_clip_chars() { # <text> <cap-chars> -> prints at most <cap> CHARACTERS
  local t="${1:-}" cap="${2:-0}"
  case "$cap" in ''|*[!0-9]*) cap=0 ;; esac
  if [ "$cap" -le 0 ] || [ "${#t}" -le "$cap" ]; then
    printf '%s' "$t"
  else
    printf '%s' "${t:0:$cap}"
  fi
}
