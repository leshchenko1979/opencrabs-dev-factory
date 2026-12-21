#!/usr/bin/env bash
# Mutation guard for factory #163 — prove the ANSWER-CONTAINMENT arms are LIVE.
#
# #163: `oc-poll status` built `answered` from `index.log` alone, so an answer
# written for a uuid that is NOT a frozen target raised the numerator. Measured
# on the pre-fix tool: targets {A,B,C} / sent {A,B,C} / index rows {A,Z} read
# `answered=2` (66.67 %) for a poll where exactly ONE target answered (33.33 %),
# and a targeted-but-never-delivered uuid could be named undelivered AND counted
# as answered in the same block (`answered=4` on 3 delivered = 133 %).
#
# THE FIX ON MAIN (verified present before this guard asserts anything): the
# frozen target list is the denominator AND the fence on the numerator, enforced
# by construction —
#     comm -12 "$W/answered_raw"      "$W/targeted" > "$W/answered_targeted"
#     comm -12 "$W/answered_targeted" "$W/delivered" > "$W/answered"
# so answered ⊆ delivered ⊆ targeted. This guard mutates the SECOND intersection
# back to the raw index.log count — the pre-#163 world, exactly — on a COPY of
# the tools tree, and requires the probe to redden while the pristine copy stays
# green.
#
# TWO DEFECTS, one mutant, because the mutation restores BOTH at once and either
# one alone would leave the guard satisfiable by a half-fix:
#   (a) a NON-TARGET answer counted (targets {A,B,C}, answers {A,Z}) —
#       answered=1 of 3 before, answered=2 after;
#   (b) an UNDELIVERED answer counted (targets {A,B,C,D}, sent {A,B,C},
#       answers {A,B,C,D}) — answered=3 of 4 before, answered=4 after, i.e. the
#       same uuid named under `targeted-but-undelivered` AND counted answered.
#
# SURVIVE (the controls that prove the mutant is AIMED, not merely destructive):
#   - the `3/3/3` positive control (every target answered) must stay answered=3,
#     because the fence must not subtract a legitimate answer;
#   - the section headers (`answered-but-not-targeted (1):`,
#     `answered-but-not-delivered (1):`) and the NAMED uuids must stay put: the
#     mutation moves the COUNT, never the emit, so a uuid outside the fence is
#     still named rather than silently dropped;
#   - `targeted=` and `delivered=` must not move at all — they are not the
#     mutation's subject.
#
# WHY A HERMETIC PROBE AND NOT THE TOOL'S OWN --selftest: the selftest is the
# right surface here (it is fast — 73 legs in 8s) and this guard DRIVES IT TOO,
# below, as a second independent signal. But the probe is what makes the guard
# readable: it prints the exact counts line for both directions, so a reviewer
# sees `answered=1` become `answered=2` instead of a leg name going red. The
# selftest is also asserted for its PASS-count drop, because a leg that silently
# stopped running is caught by the count rather than by silence.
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
#: not carry the fix and reported itself inert while the pristine baseline came
#: from a DIFFERENT tree than the one under review. (Lesson from `54a69d4ea`.)
#: SRC stays overridable so the guard can be pointed at a DELIBERATELY REVERTED
#: tree (OC_NEGCTL_SRC=...) and shown to exit non-zero — i.e. shown to detect a
#: real regression, not only to convict its own internal mutant.
_HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${OC_NEGCTL_SRC:-$(cd -- "$_HERE/.." && pwd)}"
TOOL_REL="state/oc-poll"
export OC_TOOLS_NOLOG=1

#: The line the guard rewrites. Asserted UNIQUE on a whole-stripped-line match:
#: two matches would mean the guard cannot say which it mutated, and zero means
#: it is inert.
NEEDLE='comm -12 "$W/answered_targeted" "$W/delivered" > "$W/answered"'

#: Legs that depend on the containment. Arm 11 is the #163 reproducer itself;
#: arm 12 is the same defect on the DELIVERED leg. Both are asserted BY NAME on
#: a FAIL line, not merely by rc.
REDDEN_LEGS="11-nontarget-answer-not-counted 11-ceiling-is-denominator 12-undelivered-answer-not-counted"
#: Legs INDEPENDENT of the mutation: the write-integrity arms and the positive
#: control. They must survive, or the guard would be satisfied by a mutant that
#: simply broke `status`.
SURVIVE_LEGS="10-counts 11-nontarget-section-count 11-not-delivered-empty 12-open 4-orphan-file-not-counted"
#: Exactly how many selftest legs the mutant must redden (measured: 3).
EXPECTED_DROP=3

WORK="$(mktemp -d)"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

fails=0
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/oc-harness.sh" || { echo "cannot source lib/oc-harness.sh" >&2; exit 2; }

echo "=== #163 mutation guard (answered must be CONTAINED in targets ∩ delivered) ==="

run_st() {  # run_st <tool-path> <outfile> -> echoes rc. stderr FOLDED IN: chk writes there.
  local tool="$1" outfile="$2" rc=0 out=""
  out="$(timeout 900 bash "$tool" selftest 2>&1)" || rc=$?
  printf '%s\n' "$out" > "$outfile"
  echo "$rc"
}

passed_of() {  # passed_of <outfile> -> the N of "oc-poll selftest: PASS=N FAIL=M"
  grep -Eo 'selftest: PASS=[0-9]+' "$1" | tail -1 | cut -d= -f2
}

# --- aimed scenario probes ---------------------------------------------------
# Both are hand-built and hermetic: nothing touches a live poll dir.
#
# THE TARGET LIST MUST CARRY THE BUILDER'S PROVENANCE HEADER (factory #368).
# `oc-poll open` refuses a headerless list at rc 2 — a uuid list with no
# provenance is indistinguishable from one typed from memory, and that refusal
# is load-bearing, not incidental. Every probe below used to write a bare
# `printf '%s\n' "$A" "$B" > t.txt`, so `open` refused, no poll dir was
# created, and all 12 baseline probes read "poll dir not found" — the guard was
# DEAD at HEAD while still reporting its own mutation detection as working
# (the selftest legs it drives were alive; the probes that name the counts were
# not). The fixture is repaired HERE, by writing what the builder writes; the
# refusal is NOT weakened to accommodate it.
HDR='# since=2026-11-01T00:00:00Z wave_open=2026-11-02T00:00:00Z tool=oc-roster-poll-targets'
# tlist <file> <uuid>... — a target list in the shape `oc-poll open` accepts.
tlist() { local f="$1"; shift; { printf '%s\n' "$HDR"; printf '%s\n' "$@"; } > "$f"; }
# The wave store is ISOLATED per probe: `status` reads `$OC_FANOUT_RUN_DIR` (else
# `$SKILL_DIR/run`), which on a working box holds every wave the fleet ever sent.
# A probe measured against live history proves nothing.
export OC_FANOUT_RUN_DIR="$WORK/run-store"
mkdir -p "$OC_FANOUT_RUN_DIR"
# probe_non_target <tools-tree> -> the counts line + the not-targeted section.
#   targets {A,B,C}, all three sent, ONE target answers and a NON-TARGET answers.
#   Fix present: `answered=1`. Mutant: `answered=2` — the #163 repro exactly.
probe_non_target() {
  local tree="$1" d="$WORK/p11"
  local A=11111111-1111-4111-8111-111111111111 B=22222222-2222-4222-8222-222222222222
  local C=33333333-3333-4333-8333-333333333333 Z=99999999-9999-4999-8999-999999999999
  rm -rf "$d"; mkdir -p "$d"
  tlist "$d/t.txt" "$A" "$B" "$C"
  printf 'a\n' > "$d/bodyA.md"; printf 'z\n' > "$d/bodyZ.md"
  bash "$tree/$TOOL_REL" open "$d/p" --targets "$d/t.txt" >/dev/null 2>&1
  printf '%s\n' "$A" "$B" "$C" > "$d/p/wave-001.targets"
  printf '%s\n' "$A" "$B" "$C" > "$d/p/wave-001.sent"
  bash "$tree/$TOOL_REL" answer "$d/p" "$A" "$d/bodyA.md" >/dev/null 2>&1
  bash "$tree/$TOOL_REL" answer "$d/p" "$Z" "$d/bodyZ.md" >/dev/null 2>&1
  bash "$tree/$TOOL_REL" status "$d/p" 2>&1
}

# probe_undelivered <tools-tree> -> the counts line + the not-delivered section.
#   targets {A,B,C,D}, sent {A,B,C}, ALL FOUR answer. D was never delivered, so
#   its answer cannot count. Fix present: `answered=3`. Mutant: `answered=4`.
probe_undelivered() {
  local tree="$1" d="$WORK/p12"
  local A=11111111-1111-4111-8111-111111111111 B=22222222-2222-4222-8222-222222222222
  local C=33333333-3333-4333-8333-333333333333 D=44444444-4444-4444-8444-444444444444
  rm -rf "$d"; mkdir -p "$d"
  tlist "$d/t.txt" "$A" "$B" "$C" "$D"
  local u
  for u in "$A" "$B" "$C" "$D"; do printf 'x\n' > "$d/b.$u.md"; done
  bash "$tree/$TOOL_REL" open "$d/p" --targets "$d/t.txt" >/dev/null 2>&1
  printf '%s\n' "$A" "$B" "$C" "$D" > "$d/p/wave-001.targets"
  printf '%s\n' "$A" "$B" "$C" > "$d/p/wave-001.sent"
  for u in "$A" "$B" "$C" "$D"; do
    bash "$tree/$TOOL_REL" answer "$d/p" "$u" "$d/b.$u.md" >/dev/null 2>&1
  done
  bash "$tree/$TOOL_REL" status "$d/p" 2>&1
}

# probe_ceiling <tools-tree> -> the POSITIVE CONTROL. targets {A,B,C}, all sent,
#   ALL THREE answer: the fence must not subtract a legitimate answer, so this
#   reads `answered=3` on BOTH the pristine tree and the mutant.
probe_ceiling() {
  local tree="$1" d="$WORK/pc"
  local A=11111111-1111-4111-8111-111111111111 B=22222222-2222-4222-8222-222222222222
  local C=33333333-3333-4333-8333-333333333333
  rm -rf "$d"; mkdir -p "$d"
  tlist "$d/t.txt" "$A" "$B" "$C"
  local u
  for u in "$A" "$B" "$C"; do printf 'x\n' > "$d/b.$u.md"; done
  bash "$tree/$TOOL_REL" open "$d/p" --targets "$d/t.txt" >/dev/null 2>&1
  printf '%s\n' "$A" "$B" "$C" > "$d/p/wave-001.targets"
  printf '%s\n' "$A" "$B" "$C" > "$d/p/wave-001.sent"
  for u in "$A" "$B" "$C"; do
    bash "$tree/$TOOL_REL" answer "$d/p" "$u" "$d/b.$u.md" >/dev/null 2>&1
  done
  bash "$tree/$TOOL_REL" status "$d/p" 2>&1
}

# --- mutation: restore the unconstrained answered count ----------------------
mutate() {  # mutate <tools-tree> -> rc 0 on success
  python3 - "$1/$TOOL_REL" "$NEEDLE" <<'PYEOF'
import sys
path, needle = sys.argv[1], sys.argv[2]
lines = open(path, encoding="utf-8").read().split("\n")
hits = [i for i, l in enumerate(lines) if l.strip() == needle]
if len(hits) != 1:
    sys.stderr.write("mutation: %d containment lines, need exactly 1\n" % len(hits))
    sys.exit(2)
lines[hits[0]] = ('    cp "$W/answered_raw" "$W/answered"'
                  '   # MUTANT (factory #163): the unconstrained answered count RESTORED')
open(path, "w", encoding="utf-8").write("\n".join(lines))
PYEOF
}

# --- baseline ----------------------------------------------------------------
cp -a "$SRC" "$WORK/base" || { echo "copy failed"; exit 2; }

# The guard is VACUOUS unless the pristine tree carries the clause it mutates AND
# the legs it later requires to redden: a renamed or deleted arm would silently
# disarm it.
if awk -v n="$NEEDLE" '{ gsub(/^[ \t]+|[ \t]+$/, ""); if ($0 == n) c++ } END { exit (c == 1 ? 0 : 1) }' "$SRC/$TOOL_REL"; then
  ok "baseline carries the answered containment (exactly 1 site)"
else
  bad "the answered containment is not present EXACTLY ONCE in $TOOL_REL — the guard would be vacuous"
fi
for leg in 11-nontarget-answer-not-counted 12-undelivered-answer-not-counted 11-ceiling-is-denominator; do
  grep -qF "\"$leg\"" "$SRC/$TOOL_REL" \
    && ok "baseline carries leg $leg" \
    || bad "leg $leg is MISSING from oc-poll — the guard would be vacuous"
done

echo
echo "-- baseline (fix PRESENT) --"
b11="$(probe_non_target "$WORK/base")"
b12="$(probe_undelivered "$WORK/base")"
bc="$(probe_ceiling "$WORK/base")"
printf '   non-target : %s\n' "$(printf '%s\n' "$b11" | head -1)"
printf '   undelivered: %s\n' "$(printf '%s\n' "$b12" | head -1)"
printf '   ceiling    : %s\n' "$(printf '%s\n' "$bc" | head -1)"

grep -qF 'targeted=3 delivered=3 answered=1' <<< "$b11" \
  && ok "baseline probe (a): the NON-TARGET answer is NOT counted (answered=1 of 3)" \
  || bad "baseline probe (a): expected 'targeted=3 delivered=3 answered=1', got: $b11"
grep -qF 'answered-but-not-targeted (1):' <<< "$b11" \
  && ok "baseline probe (a): the non-target is NAMED in its own section" \
  || bad "baseline probe (a): the answered-but-not-targeted section is missing"
grep -qF '99999999-9999-4999-8999-999999999999' <<< "$b11" \
  && ok "baseline probe (a): the non-target uuid is NAMED, not dropped" \
  || bad "baseline probe (a): the non-target uuid is absent from the output"

grep -qF 'targeted=4 delivered=3 answered=3' <<< "$b12" \
  && ok "baseline probe (b): the UNDELIVERED answer is NOT counted (answered=3 of 4)" \
  || bad "baseline probe (b): expected 'targeted=4 delivered=3 answered=3', got: $b12"
grep -qF 'answered-but-not-delivered (1):' <<< "$b12" \
  && ok "baseline probe (b): the undelivered answer is NAMED in its own section" \
  || bad "baseline probe (b): the answered-but-not-delivered section is missing"

grep -qF 'targeted=3 delivered=3 answered=3' <<< "$bc" \
  && ok "baseline POSITIVE CONTROL: 3 of 3 answered reads answered=3 (the fence subtracts nothing legitimate)" \
  || bad "baseline positive control: expected 'targeted=3 delivered=3 answered=3', got: $bc"

rc_b="$(run_st "$WORK/base/$TOOL_REL" "$WORK/base.out")"
n_b="$(passed_of "$WORK/base.out")"
[ "$rc_b" = 0 ] && ok "baseline oc-poll selftest GREEN (rc=0, ${n_b:-?} passed)" \
               || bad "baseline oc-poll selftest rc=$rc_b (expected 0)"
[ -n "$n_b" ] || bad "baseline did not print a pass-count marker (cannot measure the drop)"

# --- mutant ------------------------------------------------------------------
cp -a "$SRC" "$WORK/mut" || { bad "could not copy the tools tree"; echo "MUTATION GUARD FAILED (failures=$fails)"; exit 1; }
if ! mutate "$WORK/mut" 2>"$WORK/mutate.err"; then
  bad "could not apply the mutation — guard is inert ($(cat "$WORK/mutate.err"))"
else
  # A no-op mutation would make every assertion below vacuous while still passing.
  if cmp -s "$SRC/$TOOL_REL" "$WORK/mut/$TOOL_REL"; then
    bad "mutant tool is byte-identical to the pristine one — no-op mutation"
  else
    ok "mutant applied ($(cmp -l "$SRC/$TOOL_REL" "$WORK/mut/$TOOL_REL" 2>/dev/null | wc -l) differing bytes in $TOOL_REL)"
  fi
  grep -qF 'MUTANT (factory #163)' "$WORK/mut/$TOOL_REL" \
    && ok "mutant carries the marker and counts the raw index.log set" \
    || bad "mutant marker absent — the mutation did not land where expected"
  bash -n "$WORK/mut/$TOOL_REL" 2>"$WORK/syntax.err" \
    && ok "mutant parses (bash -n)" \
    || bad "mutant does not parse — $(head -1 "$WORK/syntax.err")"

  echo
  echo "-- mutant (fix REVERTED: raw index.log count) --"
  m11="$(probe_non_target "$WORK/mut")"
  m12="$(probe_undelivered "$WORK/mut")"
  mc="$(probe_ceiling "$WORK/mut")"
  printf '   non-target : %s\n' "$(printf '%s\n' "$m11" | head -1)"
  printf '   undelivered: %s\n' "$(printf '%s\n' "$m12" | head -1)"
  printf '   ceiling    : %s\n' "$(printf '%s\n' "$mc" | head -1)"

  # REDDEN — the named regression, on both live reproducers.
  grep -qF 'targeted=3 delivered=3 answered=2' <<< "$m11" \
    && ok "[redden] (a) mutant counts the NON-TARGET answer — this IS the #163 repro (answered=2 of 3)" \
    || bad "[redden] (a) mutant did not restore answered=2; the probe is not aimed at the mutation"
  grep -qF 'targeted=4 delivered=3 answered=4' <<< "$m12" \
    && ok "[redden] (b) mutant counts the UNDELIVERED answer (answered=4 on 3 delivered)" \
    || bad "[redden] (b) mutant did not restore answered=4; the delivered leg is not aimed"

  # SURVIVE — the emit must not move: a uuid outside the fence is still NAMED.
  grep -qF 'answered-but-not-targeted (1):' <<< "$m11" \
    && ok "[control] the not-targeted SECTION survives the mutant (the mutation moves the count, not the emit)" \
    || bad "[control] the not-targeted section disappeared under the mutant — the mutant is destructive, not aimed"
  grep -qF '99999999-9999-4999-8999-999999999999' <<< "$m11" \
    && ok "[control] the non-target uuid is still NAMED under the mutant" \
    || bad "[control] the non-target uuid vanished under the mutant"
  grep -qF 'answered-but-not-delivered (1):' <<< "$m12" \
    && ok "[control] the not-delivered SECTION survives the mutant" \
    || bad "[control] the not-delivered section disappeared under the mutant"
  grep -qF 'targeted=3 delivered=3 answered=3' <<< "$mc" \
    && ok "[control] POSITIVE CONTROL holds under the mutant: 3 of 3 still reads answered=3" \
    || bad "[control] the positive control broke under the mutant — the mutation is destructive, not aimed"

  # --- the tool's own selftest, as a second independent signal --------------
  rc_m="$(run_st "$WORK/mut/$TOOL_REL" "$WORK/mut.out")"
  n_m="$(passed_of "$WORK/mut.out")"
  [ "$rc_m" = 0 ] && bad "mutant selftest PASSED (rc=0) — the containment arms do not catch the regression" \
                  || ok "mutant selftest RED (rc=$rc_m)"

  for tok in $REDDEN_LEGS; do
    grep -qF "FAIL oc-poll - $tok" "$WORK/mut.out" \
      && ok "[named] $tok is on a FAIL line under the mutant" \
      || bad "[named] $tok did NOT redden under the mutant — that leg is decoration"
  done
  for tok in $SURVIVE_LEGS; do
    grep -qF "FAIL oc-poll - $tok" "$WORK/mut.out" \
      && bad "[control] $tok reddened under the mutant — it is not mutation-independent" \
      || ok "[control] $tok survived the mutant (mutation-independent)"
  done

  if [ -n "$n_b" ] && [ -n "$n_m" ]; then
    drop=$(( n_b - n_m ))
    if [ "$drop" -eq "$EXPECTED_DROP" ]; then
      ok "CAUGHT — pass-count dropped by exactly $drop ($n_b -> $n_m): the $EXPECTED_DROP containment arms are LIVE"
    else
      bad "pass-count dropped by $drop ($n_b -> $n_m), expected $EXPECTED_DROP — either a containment arm is decoration or another leg is coupled to the count"
    fi
  else
    bad "could not measure the drop (baseline='$n_b' mutant='$n_m')"
  fi
fi

echo
if [ "$fails" -eq 0 ]; then
  echo "MUTATION GUARD PASSED — the #163 containment arms fail under the restored-unconstrained-count mutant and stay green on the pristine tree"
  exit 0
fi
echo "MUTATION GUARD FAILED (failures=$fails)"
exit 1
