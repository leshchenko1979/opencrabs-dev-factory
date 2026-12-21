#!/usr/bin/env bash
# Mutation guard for factory #193 — prove the FAST-PATH predicate is LIVE.
#
# #193: atomic_jq's TRUE-APPEND predicate tested ONLY the .events delta:
#   if ($new|length) == (($old|length)+1) and ($new[0:($old|length)] == $old)
# When that matched it appended one line to events.jsonl and SKIPPED the whole
# record rewrite — including the `del(.events) > workers.json` block in the else
# arm, the ONLY place non-event state is ever written. Any verb that appended
# exactly one event AND mutated non-event state therefore reported success while
# discarding the mutation. Measured on a copy of the live record: enroll lost its
# roster row, promote its role/feature, ack its last_acked, confirm its
# .confirmed, sync its three version fields, and retire printed "row removed,
# signing revoked" while the uuid kept a .role and went on signing.
#
# THE FIX ON MAIN (verified present before this guard asserts anything):
#   | if (...) and (...)
#        and ($new_rest == $old_rest)          <-- the #193 clause
# where $new_rest / $old_rest are the records with .events AND .updated_at
# dropped. `.updated_at` is excluded deliberately (#149/#177): every
# append-shaped program bumps it, so comparing it would send every stamp down
# the full-rewrite path.
#
# This guard mutates that clause to `and true` — exactly the pre-#193
# event-count-only world — on a COPY of the tools tree, and requires:
#
#   REDDEN  (the defect): enroll loses its row, promote its role/feature, ack
#           its last_acked, confirm its .confirmed + worker-scoped event, retire
#           leaves the row, sync appends the bump row but drops all three meta
#           fields, and the ORPHAN-REPAIR legs (first enroll admitted but the
#           row dropped, so a SECOND enroll is no longer refused — there is no
#           row to collide with).
#   SURVIVE (the throughput half): a STAMP must still take the append path —
#           events.jsonl +1 line and workers.json BYTE-IDENTICAL. That is what
#           stops this guard being satisfied by "rewrite everything always",
#           which would cure the defect by throwing away #149/#177 (one
#           ~200-byte line per stamp instead of a fresh 2.8MB blob).
#   SURVIVE (the zero-event control): a duplicate ack appends NO event, so the
#           OLD predicate already failed for it and it reached the full rewrite.
#           It is mutation-INDEPENDENT and must stay green, which is what proves
#           the guard is aimed at the predicate and not merely breaking writes.
#
# WHY A HERMETIC PROBE AND NOT THE TOOL'S OWN --selftest (measured 2026-11-30):
# the oc-ledger selftest is 927 legs and takes 4m44s on this box, so driving it
# twice (pristine + mutant) costs ~10 minutes and is exposed to the disk
# contention that blew the #185 budget. It is also the WRONG surface here: the
# `j193-*` arms this guard was written against were authored in the closed
# PR #195 and NEVER LANDED on main (main carries `j193` 0 times), so a selftest
# leg-name assertion would be vacuous on every tree this guard is pointed at.
# The probe below drives the real verbs on a real JSONL record (events.jsonl +
# workers.json sidecar — the shape the defect ate) and reads the STATE back, so
# it asserts the invariant itself rather than a leg name. Measured: ~1.2s for
# both directions.
#
# Standalone by design — the negctl-* family is not wired into tools/tests/run.sh;
# it is run deliberately when the legs it guards change.
#
# Harness guards (AGENTS.md §Repro harnesses): explicit tool path, recursion
# guard, process budget cap, timeout.
set -u
[ "${OC_REPRO_DEPTH:-0}" -ge 1 ] && exit 99
export OC_REPRO_DEPTH=1
ulimit -u $(( $(ps -e --no-headers | wc -l) + 200 )) 2>/dev/null || true

SKILL_DIR="/root/.opencrabs/profiles/ops/skills/opencrabs-dev"
#: SRC DEFAULTS TO THIS GUARD'S OWN TOOLS TREE, resolved from the script's real
#: location — never the live skill dir. A guard that copies the LIVE tree tests
#: whatever is installed there, so run from a worktree it mutated code that did
#: not carry the fix, found no #193 clause to rewrite, and reported itself inert
#: while the pristine baseline it printed came from a DIFFERENT tree than the one
#: under review. That is the fail-loud-and-vacuous shape: it did not pass
#: wrongly, but the only way to get a verdict was to remember the override by
#: hand, which is the same trap one step later. (Lesson from `54a69d4ea`.)
#: SRC stays overridable so the guard can be pointed at a DELIBERATELY REVERTED
#: tree (OC_NEGCTL_SRC=...) and shown to exit non-zero — i.e. shown to detect a
#: real regression, not only to convict its own internal mutant.
_HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${OC_NEGCTL_SRC:-$(cd -- "$_HERE/.." && pwd)}"
TOOL_REL="state/oc-ledger"
export OC_TOOLS_NOLOG=1
#: The copied tree has no SKILL.md, so $SKILL_DIR would resolve into the temp dir
#: and the sync legs (which read $OC_SKILL_DIR/SKILL.md) would redden for a
#: reason UNRELATED to the mutation, leaving a red baseline and a meaningless
#: drop. Pin it at the REAL skill dir: the mutation lands in the copied CODE
#: while law reads still see the law (same fix as negctl-38).
export OC_SKILL_DIR="$SKILL_DIR"

#: The clause the guard rewrites. Asserted UNIQUE: two matches would mean the
#: guard cannot say which it mutated, and zero means it is inert.
NEEDLE='and ($new_rest == $old_rest)'

WORK="$(mktemp -d)"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

fails=0
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/oc-harness.sh" || { echo "cannot source lib/oc-harness.sh" >&2; exit 2; }

echo "=== #193 mutation guard (fast path must prove non-event state unchanged) ==="

# --- the probe ---------------------------------------------------------------
# probe <tools-tree> -> one `key=value` line per assertion on stdout.
# Hermetic: every fixture is built fresh inside $WORK, nothing touches a live
# ledger. Deliberately NO `set -e`: a verb that fails is a RESULT to report, and
# the mutant's whole signature is verbs that return rc 0 while dropping state.
probe() {
  local tree="$1" d="$WORK/probe.$2" L WD
  local JU1=11111111-1111-4111-8111-111111111111
  local JU2=22222222-2222-4222-8222-222222222222
  local JU3=33333333-3333-4333-8333-333333333333
  local JO=44444444-4444-4444-8444-444444444444
  rm -rf "$d"; mkdir -p "$d/state" "$d/skill/tools/tests"
  L="$d/state/events.jsonl"; WD="$d/state/workers.json"

  # Seed: one plain row, one CLAIM row for JU1 (confirm derives its issue from
  # the latest claim), and a roster with JU1 + JU2.
  printf '%s\n' \
    '{"n":1,"t":"2026-01-01T00:00:00Z","by":"hq","kind":"note","what":"seed"}' \
    "{\"n\":2,\"t\":\"2026-01-01T00:00:01Z\",\"by\":\"editor $JU1\",\"kind\":\"claim\",\"what\":\"CLAIM #999 — fixture claim\",\"issues\":[999]}" \
    > "$L"
  printf '%s' "{\"current_skill_version\":\"0.4.8\",\"meta\":{\"skill_version\":\"0.4.8\",\"current_skill_version\":\"0.4.8\"},\"updated_at\":\"2026-01-01T00:00:00Z\",\"workers\":[{\"uuid\":\"$JU1\",\"role\":\"editor\",\"topic_id\":1,\"feature\":\"f-old\",\"confirmed\":false,\"last_acked\":{\"version\":\"0.4.0\",\"at\":\"2026-01-01T00:00:00Z\"},\"notes\":[],\"events\":[]},{\"uuid\":\"$JU2\",\"role\":\"editor\",\"topic_id\":2,\"feature\":\"f-two\",\"confirmed\":false,\"last_acked\":null,\"notes\":[],\"events\":[]}]}" \
    > "$WD"

  local run rc ev_b ev_a w_b w_a
  run() { env OC_LEDGER="$L" OC_DEV_STATE="$d/state" OC_SKILL_DIR="$d/skill" \
              OC_SHIP_AUDIT_CHAIN=0 OC_LEDGER_LOCK_WAIT=2 OC_LEDGER_PUSH_TIMEOUT=1 \
              OC_LEDGER_PUSH_MIN=1 OC_LEDGER_GIT_TAIL_WAIT=5 OC_TOOLS_NOLOG=1 \
              bash "$tree/$TOOL_REL" "$@" >/dev/null 2>&1; }

  # --- CONTROL: a stamp keeps the FAST PATH (#149/#177 throughput half) ------
  w_b="$(sha256sum "$WD" | awk '{print $1}')"
  ev_b="$(wc -l < "$L" | tr -d ' ')"
  run stamp note "j193 probe stamp"
  w_a="$(sha256sum "$WD" | awk '{print $1}')"
  ev_a="$(wc -l < "$L" | tr -d ' ')"
  [ "$ev_a" = "$((ev_b + 1))" ] && echo "stamp_events_plus_one=yes" || echo "stamp_events_plus_one=NO"
  [ "$w_b" = "$w_a" ] && echo "stamp_workers_identical=yes" || echo "stamp_workers_identical=NO"

  # --- VICTIM 1: enroll appends ONE event AND adds ONE .workers row ---------
  rc=0; run enroll "$JU3" auditor --feature f-193 || rc=$?
  echo "enroll_rc=$rc"
  echo "enroll_row=$(jq -c --arg u "$JU3" '[.workers[]?|select(.uuid==$u)]|length' "$WD" 2>/dev/null)"
  rc=0
  env OC_LEDGER="$L" OC_TOOLS_NOLOG=1 bash "$tree/$TOOL_REL" worker --uuid "$JU3" --json >/dev/null 2>&1 || rc=$?
  echo "enroll_resolvable=$rc"

  # --- VICTIM 2: promote changes role AND feature on disk -------------------
  run promote "$JU1" reviewer --feature f-new
  echo "promote_role=$(jq -r --arg u "$JU1" '.workers[]|select(.uuid==$u)|.role' "$WD" 2>/dev/null)"
  echo "promote_feature=$(jq -r --arg u "$JU1" '.workers[]|select(.uuid==$u)|.feature' "$WD" 2>/dev/null)"

  # --- VICTIM 3: ack persists last_acked on the append path -----------------
  run ack "$JU1" 0.4.1
  echo "ack_last_acked=$(jq -r --arg u "$JU1" '.workers[]|select(.uuid==$u)|.last_acked.version' "$WD" 2>/dev/null)"

  # --- CONTROL: a DUPLICATE ack appends NO event (zero-event path) ----------
  ev_b="$(wc -l < "$L" | tr -d ' ')"
  run ack "$JU1" 0.4.1 --at 2026-02-02T00:00:00Z
  ev_a="$(wc -l < "$L" | tr -d ' ')"
  [ "$ev_b" = "$ev_a" ] && echo "ackdup_no_event=yes" || echo "ackdup_no_event=NO"
  echo "ackdup_at=$(jq -r --arg u "$JU1" '.workers[]|select(.uuid==$u)|.last_acked.at' "$WD" 2>/dev/null)"

  # --- VICTIM 4: confirm persists .confirmed AND the worker-scoped event ----
  printf '#!/bin/sh\nexit 0\n' > "$d/gh.sh"; chmod +x "$d/gh.sh"
  run confirm "$JU1" --gh "$d/gh.sh"
  echo "confirm_flag=$(jq -r --arg u "$JU1" '.workers[]|select(.uuid==$u)|.confirmed' "$WD" 2>/dev/null)"
  echo "confirm_wevents=$(jq -c --arg u "$JU1" '.workers[]|select(.uuid==$u)|(.events|length)' "$WD" 2>/dev/null)"

  # --- VICTIM 5: retire removes the row ------------------------------------
  run retire "$JU2" --why "j193 probe"
  echo "retire_row=$(jq -c --arg u "$JU2" '[.workers[]?|select(.uuid==$u)]|length' "$WD" 2>/dev/null)"

  # --- VICTIM 6: sync appends the bump row AND lands all three meta fields --
  # The bump row is the event; the meta fields live in workers.json. Under the
  # old predicate the row landed and the fields were silently dropped — which is
  # exactly the n=18161 shape (#188) this arm pins.
  printf 'name: fixture\nversion: 0.4.9\n---\n# fixture\n' > "$d/skill/SKILL.md"
  printf '# fixture changelog\n## v0.4.9\n' > "$d/skill/CHANGELOG.md"
  printf '{"verdict":"PASS","fail":0,"pass":499,"ts":"%s","head_sha":"x","run_id":"r"}\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$d/skill/tools/tests/battery-last.json"
  run sync --version 0.4.9 --why "#193 mutation probe: the bump row and its meta fields must land together"
  echo "sync_cur=$(jq -r '.current_skill_version' "$WD" 2>/dev/null)"
  echo "sync_metacur=$(jq -r '.meta.current_skill_version' "$WD" 2>/dev/null)"
  echo "sync_metaskill=$(jq -r '.meta.skill_version' "$WD" 2>/dev/null)"
  echo "sync_bumps=$(jq -s '[.[]|select(.kind=="skill-bump")]|length' "$L" 2>/dev/null)"

  # --- VICTIM 7: ORPHAN REPAIR — an event with no row is re-enrollable ------
  # The issue's second half. enroll's dup guard keys on the ROSTER, not the
  # event log, so an orphan (roster-enroll event, no row — the shape the old
  # fast path produced) is admitted; a second enroll of the now-existing row is
  # refused. Under the mutant the row is dropped again, so the second enroll is
  # admitted too.
  local d2="$WORK/probe.$2.orphan" L2 WD2 rc1=0 rc2=0
  rm -rf "$d2"; mkdir -p "$d2/state"
  L2="$d2/state/events.jsonl"; WD2="$d2/state/workers.json"
  printf '%s\n' \
    '{"n":1,"t":"2026-01-01T00:00:00Z","by":"hq","kind":"note","what":"seed"}' \
    "{\"n\":2,\"t\":\"2026-01-01T00:00:02Z\",\"by\":\"oc-ledger enroll\",\"kind\":\"roster-enroll\",\"what\":\"enrolled editor $JO\"}" \
    > "$L2"
  printf '%s' '{"current_skill_version":"0.4.1","meta":{"skill_version":"0.4.1","current_skill_version":"0.4.1"},"updated_at":"2026-01-01T00:00:00Z","workers":[]}' > "$WD2"
  env OC_LEDGER="$L2" OC_TOOLS_NOLOG=1 bash "$tree/$TOOL_REL" enroll "$JO" editor --feature f-orphan >/dev/null 2>&1 || rc1=$?
  env OC_LEDGER="$L2" OC_TOOLS_NOLOG=1 bash "$tree/$TOOL_REL" enroll "$JO" editor >/dev/null 2>&1 || rc2=$?
  echo "orphan_first_rc=$rc1"
  echo "orphan_row=$(jq -c --arg u "$JO" '[.workers[]?|select(.uuid==$u)]|length' "$WD2" 2>/dev/null)"
  echo "orphan_second_rc=$rc2"
}

#: key -> the value a FIXED tree must produce. The mutant must break every key
#: in REDDEN and leave every key in SURVIVE exactly as it was.
EXPECTED="stamp_events_plus_one=yes
stamp_workers_identical=yes
enroll_rc=0
enroll_row=1
enroll_resolvable=0
promote_role=reviewer
promote_feature=f-new
ack_last_acked=0.4.1
ackdup_no_event=yes
ackdup_at=2026-02-02T00:00:00Z
confirm_flag=true
confirm_wevents=1
retire_row=0
sync_cur=0.4.9
sync_metacur=0.4.9
sync_metaskill=0.4.9
sync_bumps=1
orphan_first_rc=0
orphan_row=1
orphan_second_rc=2"

REDDEN="enroll_row enroll_resolvable promote_role promote_feature ack_last_acked
confirm_flag confirm_wevents retire_row sync_cur sync_metacur sync_metaskill
orphan_row orphan_second_rc"

SURVIVE="stamp_events_plus_one stamp_workers_identical ackdup_no_event ackdup_at
sync_bumps enroll_rc orphan_first_rc"

# --- mutation: restore the event-count-only predicate -----------------------
mutate() {  # mutate <tools-tree> -> rc 0 on success
  python3 - "$1/$TOOL_REL" "$NEEDLE" <<'PYEOF'
import sys
path, needle = sys.argv[1], sys.argv[2]
lines = open(path, encoding="utf-8").read().split("\n")
# Matched on STRIPPED text so the mutation survives an indentation change, and
# required to be UNIQUE: two matches would mean the guard cannot say which it
# mutated.
hits = [i for i, l in enumerate(lines) if l.strip() == needle]
if len(hits) != 1:
    sys.stderr.write("mutation: %d #193 predicate clauses, need exactly 1\n" % len(hits))
    sys.exit(2)
i = hits[0]
indent = lines[i][:len(lines[i]) - len(lines[i].lstrip())]
# The mutant must DELETE the continuation, not leave `and` dangling: a
# non-parsing mutant fails EVERY verb (reading as a bogus wholesale break)
# instead of the named regression this guard measures. `and true` is exactly the
# pre-#193 predicate — the length/prefix test alone.
lines[i] = indent + "and true   # MUTANT (factory #193): pre-#193 event-count-only predicate"
open(path, "w", encoding="utf-8").write("\n".join(lines))
PYEOF
}

# --- helpers -----------------------------------------------------------------
# val <report-file> <key> -> the value, or the sentinel <MISSING>.
val() { sed -n "s/^$2=//p" "$1" 2>/dev/null | head -1 | grep . || echo "<MISSING>"; }

# compare <report> <expected-block> -> per-key ok/bad, into $fails
compare() {
  local rep="$1" block="$2" key want got
  while IFS= read -r kv; do
    [ -n "$kv" ] || continue
    key="${kv%%=*}"; want="${kv#*=}"
    got="$(val "$rep" "$key")"
    if [ "$got" = "$want" ]; then
      ok "$key = $got"
    else
      bad "$key = $got (expected $want)"
    fi
  done <<< "$block"
}

# --- baseline ----------------------------------------------------------------
cp -a "$SRC" "$WORK/base" || { echo "copy failed"; exit 2; }

# The guard is VACUOUS unless the pristine tree carries the clause it mutates.
# Matched on the WHOLE STRIPPED LINE, exactly as `mutate` does — a bare `grep -F`
# would also be satisfied by the tool's OWN selftest line that greps for this
# clause as a literal (`if grep -q 'and ($new_rest == $old_rest)' "$ME"`), so a
# tree whose real predicate had been deleted would still read as carrying it.
if awk -v n="$NEEDLE" '{ gsub(/^[ \t]+|[ \t]+$/, ""); if ($0 == n) c++ } END { exit (c == 1 ? 0 : 1) }' "$SRC/$TOOL_REL"; then
  ok "baseline carries the #193 non-event projection clause (exactly 1 site)"
else
  bad "the #193 clause ($NEEDLE) is not present EXACTLY ONCE in $TOOL_REL — the guard would be vacuous"
fi
# ...and unless the tool it drives is there at all.
[ -f "$SRC/$TOOL_REL" ] && ok "baseline has $TOOL_REL" \
                         || bad "$SRC/$TOOL_REL is missing — nothing to drive"

probe "$WORK/base" base > "$WORK/base.out" 2>"$WORK/base.err"
echo
echo "-- baseline (fix PRESENT) --"
sed 's/^/   /' "$WORK/base.out"
compare "$WORK/base.out" "$EXPECTED"

# --- mutant ------------------------------------------------------------------
cp -a "$SRC" "$WORK/mut" || { bad "could not copy the tools tree"; echo "MUTATION GUARD FAILED (failures=$fails)"; exit 1; }
if ! mutate "$WORK/mut" 2>"$WORK/mutate.err"; then
  bad "could not apply the mutation — guard is inert ($(cat "$WORK/mutate.err"))"
else
  if cmp -s "$SRC/$TOOL_REL" "$WORK/mut/$TOOL_REL"; then
    bad "mutant tool is byte-identical to the pristine one — no-op mutation"
  else
    ok "mutant applied ($(cmp -l "$SRC/$TOOL_REL" "$WORK/mut/$TOOL_REL" 2>/dev/null | wc -l) differing bytes in $TOOL_REL)"
  fi
  bash -n "$WORK/mut/$TOOL_REL" 2>"$WORK/syntax.err" \
    && ok "mutant parses (bash -n)" \
    || bad "mutant does not parse — $(head -1 "$WORK/syntax.err")"

  probe "$WORK/mut" mut > "$WORK/mut.out" 2>"$WORK/mut.err"
  echo
  echo "-- mutant (fix REVERTED: event-count-only predicate) --"
  sed 's/^/   /' "$WORK/mut.out"

  # REDDEN — every mutation the predicate used to discard must now be visible.
  for key in $REDDEN; do
    want="$(sed -n "s/^$key=//p" <<< "$EXPECTED" | head -1)"
    got="$(val "$WORK/mut.out" "$key")"
    if [ "$got" != "$want" ]; then
      ok "[redden] $key = $got (fix present would be $want) — the leg BITES"
    else
      bad "[redden] $key = $got under the mutant — that assertion is DECORATION"
    fi
  done

  # SURVIVE — the throughput half and the zero-event controls must NOT move.
  for key in $SURVIVE; do
    want="$(sed -n "s/^$key=//p" <<< "$EXPECTED" | head -1)"
    got="$(val "$WORK/mut.out" "$key")"
    if [ "$got" = "$want" ]; then
      ok "[control] $key = $got survived the mutant (mutation-independent)"
    else
      bad "[control] $key = $got under the mutant — it is not mutation-independent (expected $want)"
    fi
  done
fi

echo
if [ "$fails" -eq 0 ]; then
  echo "MUTATION GUARD PASSED — every #193 victim reddens under the restored event-count-only predicate and stays green on the pristine tree, while the stamp fast path never moves"
  exit 0
fi
echo "MUTATION GUARD FAILED (failures=$fails)"
exit 1
