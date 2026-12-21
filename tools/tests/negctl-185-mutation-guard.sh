#!/usr/bin/env bash
#
# FULLY RETIRED (2026-12-09) — BOTH HALVES OF THIS CONTROL ARE NOW DEAD.
# Keep this file for the record; it is NOT a gate and MUST NOT be re-pointed.
#
#   * the DISPATCH half died with #348: `tools/harvest/oc-harvest-dispatch` was
#     ARCHIVED to `tools/archive/` with zero live callers, so the `DISPATCH_REL`
#     arms would report INERT / rc 126-127 rather than testing anything.
#   * the `oc-ledger mode` half died with #358: the MODE register was retired at
#     v0.4.376 and the verb itself was REMOVED — `oc-ledger mode` is now an
#     UNKNOWN verb (rc 2). `probe_mode` below would therefore read rc 2 on every
#     fixture and every mutant, which is exactly the "guard reports INERT instead
#     of testing anything" shape the #759 lesson names. The retirement is pinned
#     LIVE instead, in two places that CANNOT go inert: `oc-ledger --selftest`
#     (`mode-verb-is-unknown-rc2`, `verbs-does-not-list-mode`,
#     `usage-line-does-not-advertise-mode`) and
#     `tools/tests/pytest/tools/test_ledger_mode_scope.py`.
#
# Do not re-point either half at the archive, and do not restore the mode arms:
# an archived tool's selftest is not a live gate, and a removed verb has nothing
# to probe. See RC-CONTRACT.md's RETIRED & ALIASED table and the oc-ledger row.
#
# Mutation guard for factory #185 — prove the MODE VOCABULARY + NEWEST arm is LIVE.
#
# #185: `oc-ledger mode` validated the SHAPE of a MODE declaration but not its
# VALUE, and `oc-harvest-dispatch`'s reader kept its own private token scan. The
# two defects compound into one fail-OPEN read of the register that decides
# whether anything is filed upstream:
#
#   ledger rows   n=200 MODE: DEGRADED              (older, legal)
#                 n=300 MODE: UPSTREAM-ON-REQUEST   (older, legal, owner-named)
#                 n=500 MODE: FACTORY-PAUSED        (NEWEST, unknown token)
#
#   pre-fix       `oc-ledger mode` -> rc 0, value FACTORY-PAUSED (no such
#                 register value, answered as if it were one), and the dispatch
#                 reader walked PAST the unknown row to n=300 and printed
#                 `Mode: UPSTREAM-ON-REQUEST` — the filing arm OPENED on an
#                 unreadable declaration.
#   required      `oc-ledger mode` -> rc 1, stdout EMPTY, stderr naming the
#                 token + row + instant; dispatch -> FORK-STANDING + a refusal
#                 note naming the refused token. Nothing is filed.
#
# THE FIX ON MAIN (verified present before this guard asserts anything) has two
# halves and this guard mutates BOTH, because either one alone would leave the
# guard satisfiable by a half-fix:
#   A (oc-ledger)  the register whitelist `def is_valid: (tok | IN("FORK-STANDING",
#                  "UPSTREAM-ON-REQUEST", "DEGRADED", "HIGH-TRUST"));` replaced by
#                  `true` — the pre-fix SHAPE-ONLY predicate. Only the register's
#                  own arms can catch this: the dispatch reader DELEGATES to the
#                  verb, so it inherits the hole.
#   B (dispatch)   the reader's private newest-first token scan RESTORED, taken
#                  VERBATIM from `d80f93cc4:tools/harvest/oc-harvest-dispatch`
#                  (the real pre-#185 implementation, not an invented stand-in).
#                  Only the dispatch's own envelope can catch this.
#   C (oc-ledger)  `sort_by(.n // 0) | last` -> `first` — the OLDEST declaration
#                  wins, which is the OTHER half of the issue title ("the MODE
#                  gate reads the oldest declaration"). Separate mutant, because
#                  A and C are independent predicates in the same projection.
#
# WHY THIS IS A NARROW PROBE AND NOT `--selftest` TWICE (the 280 s timeout in the
# issue): `oc-harvest-dispatch --selftest` measured 7m54s on this box (76 legs,
# 2026-11-30) — running it twice, as the salvaged guard did, is ~16 minutes and
# is exactly what blew the budget against disk contention. The dispatch legs that
# matter here are 6a-9..6a-12, and they need a mock repo, a scoped ledger and a
# dry-run dispatch; the probe below builds precisely that and reads the ENVELOPE,
# so it asserts the same fact the selftest legs assert, in ~3s per direction.
# `oc-ledger mode` is driven directly (it is fast). The full dispatch selftest is
# NOT run here at all — deliberately, and this paragraph is the reason.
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
#: real regression, not only to convict its own internal mutants.
_HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${OC_NEGCTL_SRC:-$(cd -- "$_HERE/.." && pwd)}"
LEDGER_REL="state/oc-ledger"
DISPATCH_REL="harvest/oc-harvest-dispatch"
export OC_TOOLS_NOLOG=1
#: The copied tree has no SKILL.md; pin the law reads at the REAL skill dir so a
#: red baseline can never come from a reason UNRELATED to the mutation (same fix
#: as negctl-38).
export OC_SKILL_DIR="$SKILL_DIR"
#: The factory scope key. Never optional: an unscoped read spans every factory in
#: one ledger, and `oc-ledger mode` refuses it with rc 2 (#220).
FACTORY_KEY="opencrabs-dev"
#: The dispatch fixture's target lane. Pinned with --to because the AUTO pool
#: reads the ledger as JSON while this fixture is JSONL, so auto-selection cannot
#: run here — the MODE read is what this guard is about, not lane selection.
TARGET_UUID="11111111-1111-1111-1111-111111111111"

#: The three clauses the guard rewrites. Each is asserted UNIQUE on a
#: whole-stripped-line match before it is touched.
NEEDLE_WHITELIST='def is_valid: (tok | IN("FORK-STANDING", "UPSTREAM-ON-REQUEST", "DEGRADED", "HIGH-TRUST"));'
NEEDLE_OLDEST='| { decl: ([ $m[] | select(scoped) | select(is_valid) ] | sort_by(.n // 0) | last),'
NEEDLE_READER='    def read_harvest_mode(ledger_file):'

WORK="$(mktemp -d)"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

fails=0
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/oc-harness.sh" || { echo "cannot source lib/oc-harness.sh" >&2; exit 2; }

echo "=== #185 mutation guard (an unknown MODE value must REFUSE, never walk past) ==="

# --- fixtures ----------------------------------------------------------------
# NOTE the fixture FILENAME: `_jsonl_mode()` in oc-ledger keys on the basename
# `events.jsonl`, so a ledger called `unknown.json` is read in LEGACY mode and the
# projection dies with `n=?` / empty token (measured 2026-11-30). Every fixture is
# therefore written as <dir>/events.jsonl.
mk_unknown() {  # mk_unknown <dir> — newest row carries an UNKNOWN token; the two older rows are legal
  mkdir -p "$1"; cat > "$1/events.jsonl" <<'JSON'
{"n":200,"t":"2026-02-01T00:00:00Z","kind":"note","by":"x","what":"MODE: DEGRADED — older declaration","factory":"opencrabs-dev"}
{"n":300,"t":"2026-03-01T00:00:00Z","kind":"note","by":"x","what":"MODE: UPSTREAM-ON-REQUEST — owner named group 3","factory":"opencrabs-dev"}
{"n":500,"t":"2026-11-20T06:54:20Z","kind":"note","by":"x","what":"MODE: FACTORY-PAUSED — newest, outside the register","factory":"opencrabs-dev"}
JSON
}
mk_clean() {  # mk_clean <dir> — the same legal rows, no unknown above them (the positive control)
  mkdir -p "$1"; cat > "$1/events.jsonl" <<'JSON'
{"n":200,"t":"2026-02-01T00:00:00Z","kind":"note","by":"x","what":"MODE: DEGRADED — older declaration","factory":"opencrabs-dev"}
{"n":300,"t":"2026-03-01T00:00:00Z","kind":"note","by":"x","what":"MODE: UPSTREAM-ON-REQUEST — newest, owner named group 3","factory":"opencrabs-dev"}
{"n":400,"t":"2026-04-01T00:00:00Z","kind":"note","by":"x","what":"PHASE 7 MODE: GATE. MODE: resolved live at 12:00","factory":"opencrabs-dev"}
JSON
}

# --- half 1: the REGISTER VERB ------------------------------------------------
# probe_mode <tools-tree> <ledger> -> "<rc>|<stdout first line>|<stderr first line>"
probe_mode() {
  local tree="$1" led="$2" rc=0 out err
  out="$(OC_LEDGER="$led" bash "$tree/$LEDGER_REL" mode --factory "$FACTORY_KEY" 2>"$WORK/merr")" || rc=$?
  err="$(head -1 "$WORK/merr")"
  printf '%s|%s|%s' "$rc" "$out" "$err"
}

# --- half 2: the DISPATCH ENVELOPE -------------------------------------------
# probe_dispatch <tools-tree> <ledger> <workdir> -> "<rc>|mode=<TOKEN>|named=<y/n>|files=<y/n>"
# Builds a mock repo + a scoped ledger + a dry-run dispatch. ~3s. The envelope's
# `Mode: <TOKEN>.` line is the contract line the filing decision is made from.
probe_dispatch() {
  local tree="$1" led="$2" d="$3"
  local home="$d/home" repo="$d/repo" C83 rc=0 out
  rm -rf "$d"; mkdir -p "$home/.opencrabs/profiles/ops/$FACTORY_KEY" "$repo"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.email "t@e.com"; git -C "$repo" config user.name "T"
  echo base > "$repo/f1.txt"; echo old > "$repo/table.rs"; echo old > "$repo/options.rs"
  git -C "$repo" add .; git -C "$repo" commit -q -m "base commit"; git -C "$repo" branch adolfousier/main
  git -C "$repo" checkout -q adolfousier/main
  echo merged > "$repo/table.rs"; git -C "$repo" add table.rs; git -C "$repo" commit -q -m "upstream table merge (#95)"
  git -C "$repo" checkout -q main
  echo merged > "$repo/table.rs"; git -C "$repo" add table.rs
  git -C "$repo" commit -q -m "fix(table): blank line" --trailer "Issue-Ref: #95"
  echo cfg > "$repo/config.rs"; mkdir -p "$repo/src/tests"; echo 'pub mod old_test;' > "$repo/src/tests/mod.rs"
  git -C "$repo" add config.rs src/tests/mod.rs
  GIT_COMMITTER_DATE="2026-08-01T12:00:00Z" GIT_AUTHOR_DATE="2026-08-01T12:00:00Z" \
    git -C "$repo" commit -q -m "fix(config): serde_ignored write guard (#83)"
  C83="$(git -C "$repo" rev-parse HEAD)"
  # The engine reads its ledger from the POSITIONAL slot, which cmd_dispatch
  # fills from $STATE_DIR/events.jsonl (derived from $HOME). Plant it there.
  cp "$led" "$home/.opencrabs/profiles/ops/$FACTORY_KEY/events.jsonl"
  out="$(env HOME="$home" OC_HARVEST_FACTORY="$FACTORY_KEY" \
        OC_HARVEST_MOCK_PRS="$d/mock_prs.json" OC_HARVEST_MOCK_DEPLOYED_TS=100000 \
        OC_HARVEST_REGISTRY_FILE="$d/reg.json" OC_TOOLS_NOLOG=1 \
        bash "$tree/$DISPATCH_REL" dispatch 83 "$C83" --to "$TARGET_UUID" \
             --repo "$repo" --base adolfousier/main --dry-run 2>&1)" || rc=$?
  printf '%s|mode=%s|named=%s|files=%s' "$rc" \
    "$(printf '%s\n' "$out" | sed -n 's/^Mode: \([A-Z-]*\)\..*$/\1/p' | head -1)" \
    "$(printf '%s\n' "$out" | grep -q 'FACTORY-PAUSED' && echo yes || echo no)" \
    "$(printf '%s\n' "$out" | grep -q 'File PR (' && echo yes || echo no)"
}

# --- mutations ---------------------------------------------------------------
mutate_whitelist() {  # A: the register whitelist replaced by `true`
  python3 - "$1/$LEDGER_REL" "$NEEDLE_WHITELIST" <<'PYEOF'
import sys
path, needle = sys.argv[1], sys.argv[2]
lines = open(path, encoding="utf-8").read().split("\n")
hits = [i for i, l in enumerate(lines) if l.strip() == needle]
if len(hits) != 1:
    sys.stderr.write("mutation A: %d whitelist sites, need exactly 1\n" % len(hits))
    sys.exit(2)
lines[hits[0]] = '    def is_valid: true;   # MUTANT A (factory #185): the register whitelist DISABLED'
open(path, "w", encoding="utf-8").write("\n".join(lines))
PYEOF
}

mutate_oldest() {  # C: newest declaration -> oldest
  python3 - "$1/$LEDGER_REL" "$NEEDLE_OLDEST" <<'PYEOF'
import sys
path, needle = sys.argv[1], sys.argv[2]
lines = open(path, encoding="utf-8").read().split("\n")
hits = [i for i, l in enumerate(lines) if l.strip() == needle]
if len(hits) != 1:
    sys.stderr.write("mutation C: %d declaration-selection sites, need exactly 1\n" % len(hits))
    sys.exit(2)
lines[hits[0]] = needle.replace("| last),", "| first),") + '   # MUTANT C (factory #185): OLDEST declaration wins'
open(path, "w", encoding="utf-8").write("\n".join(lines))
PYEOF
}

mutate_reader() {  # B: the pre-#185 private token scan RESTORED
  python3 - "$1/$DISPATCH_REL" "$NEEDLE_READER" <<'PYEOF'
import sys
path, start = sys.argv[1], sys.argv[2]
PRE_FIX_READER = """    def read_harvest_mode(ledger_file):
        '''Resolve the live MODE; fail closed to FORK-STANDING.

        Fail-closed direction is "nothing is filed": no MODE row, an unreadable
        ledger and a missing oc-ledger all read FORK-STANDING.
        '''
        ledger_tool = os.path.join(os.environ.get('OC_TOOLS_DIR', ''), 'state', 'oc-ledger')
        if not ledger_tool or not os.path.exists(ledger_tool):
            return 'FORK-STANDING'
        try:
            res = subprocess.run([ledger_tool, 'events', '--n', '2000', '--kind', 'note', '--full'],
                                 capture_output=True, text=True, timeout=10)
        except Exception:
            return 'FORK-STANDING'
        if res.returncode != 0:
            return 'FORK-STANDING'
        for line in reversed(res.stdout.splitlines()):
            upper = line.upper()
            if 'MODE:UPSTREAM-ON-REQUEST' in upper or 'MODE: UPSTREAM-ON-REQUEST' in upper:
                return 'UPSTREAM-ON-REQUEST'
            if 'MODE:FORK-STANDING' in upper or 'MODE: FORK-STANDING' in upper:
                return 'FORK-STANDING'
            if 'MODE:HIGH-TRUST' in upper or 'MODE: HIGH-TRUST' in upper:
                return 'UPSTREAM-ON-REQUEST'
            if 'MODE:DEGRADED' in upper or 'MODE: DEGRADED' in upper:
                return 'FORK-STANDING'
        return 'FORK-STANDING'

"""
src = open(path, encoding="utf-8").read()
i = src.index(start)
j = src.index('    harvest_mode, mode_reason = read_harvest_mode(ledger_file)')
src = src[:i] + PRE_FIX_READER + src[j:]
caller_old = ('    harvest_mode, mode_reason = read_harvest_mode(ledger_file)\n'
              "    mode_note = ''\n"
              '    if mode_reason:\n')
if src.count(caller_old) != 1:
    sys.stderr.write("mutation B: caller site not found exactly once (%d)\n" % src.count(caller_old))
    sys.exit(2)
src = src.replace(caller_old,
                  '    harvest_mode = read_harvest_mode(ledger_file)'
                  '   # MUTANT B (factory #185): pre-fix walk-past reader RESTORED\n'
                  "    mode_reason = ''\n"
                  "    mode_note = ''\n"
                  '    if False:\n', 1)
open(path, "w", encoding="utf-8").write(src)
PYEOF
}

# --- baseline ----------------------------------------------------------------
cp -a "$SRC" "$WORK/base" || { echo "copy failed"; exit 2; }
mk_unknown "$WORK/fx-unknown"; mk_clean "$WORK/fx-clean"
UNK_LED="$WORK/fx-unknown/events.jsonl"; CLN_LED="$WORK/fx-clean/events.jsonl"

# The guard is VACUOUS unless the pristine tree carries every clause it mutates.
check_clause() {  # check_clause <rel-path> <needle> <label>
  if awk -v n="$2" '{ gsub(/^[ \t]+|[ \t]+$/, ""); if ($0 == n) c++ } END { exit (c == 1 ? 0 : 1) }' "$SRC/$1"; then
    ok "baseline carries $3 (exactly 1 site)"
  else
    bad "$3 is not present EXACTLY ONCE in $1 — the guard would be vacuous"
  fi
}
check_clause "$LEDGER_REL" "$NEEDLE_WHITELIST" "the register whitelist"
check_clause "$LEDGER_REL" "$NEEDLE_OLDEST"    "the newest-declaration selection"
grep -qF "$NEEDLE_READER" "$SRC/$DISPATCH_REL" \
  && ok "baseline carries the ONE-resolver reader in oc-harvest-dispatch" \
  || bad "the ONE-resolver reader is MISSING from $DISPATCH_REL — the guard would be vacuous"
grep -qF "oc-ledger mode --factory" "$SRC/$DISPATCH_REL" \
  && ok "baseline dispatch delegates MODE to the verb (no private token scan)" \
  || bad "dispatch does not delegate MODE to 'oc-ledger mode --factory' — the #185 fix is absent"

echo
echo "-- baseline (fix PRESENT) --"
bm_u="$(probe_mode "$WORK/base" "$UNK_LED")"
bm_c="$(probe_mode "$WORK/base" "$CLN_LED")"
bd_u="$(probe_dispatch "$WORK/base" "$UNK_LED" "$WORK/bd-unknown")"
bd_c="$(probe_dispatch "$WORK/base" "$CLN_LED" "$WORK/bd-clean")"
printf '   mode  unknown : rc=%s out=[%s] err=[%s]\n' "${bm_u%%|*}" \
  "$(printf '%s' "$bm_u" | cut -d'|' -f2)" "$(printf '%s' "$bm_u" | cut -d'|' -f3-)"
printf '   mode  clean   : rc=%s out=[%s]\n' "${bm_c%%|*}" "$(printf '%s' "$bm_c" | cut -d'|' -f2)"
printf '   dispat unknown: %s\n' "$bd_u"
printf '   dispat clean  : %s\n' "$bd_c"

[ "${bm_u%%|*}" = 1 ] && ok "baseline: an unknown MODE token is REFUSED (rc=1)" \
                      || bad "baseline: expected rc=1 on the unknown token, got ${bm_u%%|*}"
[ -z "$(printf '%s' "$bm_u" | cut -d'|' -f2)" ] && ok "baseline: the refusal prints NOTHING on stdout (fail closed)" \
                                              || bad "baseline: the refusal printed a value on stdout"
grep -qF 'FACTORY-PAUSED' <<< "$(printf '%s' "$bm_u" | cut -d'|' -f3-)" \
  && ok "baseline: the refusal NAMES the refused token on stderr" \
  || bad "baseline: the refusal does not name the token — a refusal with no reason is indistinguishable from a reader that never ran"
grep -qF 'n=500' <<< "$(printf '%s' "$bm_u" | cut -d'|' -f3-)" \
  && ok "baseline: the refusal NAMES the row n" \
  || bad "baseline: the refusal does not name the row n"

grep -qF '300' <<< "$(printf '%s' "$bm_c" | cut -d'|' -f2)" \
  && ok "baseline: the NEWEST legal declaration answers (n=300, not the oldest n=200)" \
  || bad "baseline: expected n=300 from the clean fixture, got [$(printf '%s' "$bm_c" | cut -d'|' -f2)]"

grep -qF 'mode=FORK-STANDING' <<< "$bd_u" \
  && ok "baseline dispatch: the unknown newest row reads FORK-STANDING (fail closed)" \
  || bad "baseline dispatch: expected FORK-STANDING, got $bd_u"
grep -qF 'files=no' <<< "$bd_u" \
  && ok "baseline dispatch: the filing arm is CLOSED (no 'File PR (' contract line)" \
  || bad "baseline dispatch: the filing arm OPENED on an unreadable declaration"
grep -qF 'named=yes' <<< "$bd_u" \
  && ok "baseline dispatch: the refused token is NAMED in the envelope" \
  || bad "baseline dispatch: the envelope does not name the refused token"
grep -qF 'mode=UPSTREAM-ON-REQUEST' <<< "$bd_c" \
  && ok "baseline dispatch POSITIVE CONTROL: a clean owner-named row still authorises filing" \
  || bad "baseline dispatch POSITIVE CONTROL: expected UPSTREAM-ON-REQUEST, got $bd_c"
grep -qF 'files=yes' <<< "$bd_c" \
  && ok "baseline dispatch POSITIVE CONTROL: the filing contract IS emitted when it should be" \
  || bad "baseline dispatch POSITIVE CONTROL: the filing contract is missing — the guard could pass on a reader that files nothing ever"

# --- mutants -----------------------------------------------------------------
# run_mutant <label> <mutator-fn> <rel-path> <marker> <expect-mode> <expect-named>
run_mutant() {
  local label="$1" fn="$2" rel="$3" marker="$4"
  local dir="$WORK/$label"
  cp -a "$SRC" "$dir" || { bad "$label: could not copy the tools tree"; return; }
  if ! "$fn" "$dir" 2>"$dir.mutate.err"; then
    bad "$label: could not apply the mutation — guard is inert ($(cat "$dir.mutate.err"))"
    return
  fi
  if cmp -s "$SRC/$rel" "$dir/$rel"; then
    bad "$label: mutant is byte-identical to the pristine tool — no-op mutation"
  else
    ok "$label: mutant applied ($(cmp -l "$SRC/$rel" "$dir/$rel" 2>/dev/null | wc -l) differing bytes in $rel)"
  fi
  grep -qF "$marker" "$dir/$rel" \
    && ok "$label: mutant carries its marker" \
    || bad "$label: marker absent — the mutation did not land where expected"
  bash -n "$dir/$rel" 2>"$dir.syntax.err" \
    && ok "$label: mutant parses (bash -n)" \
    || bad "$label: mutant does not parse — $(head -1 "$dir.syntax.err")"
}

echo
echo "-- mutant A (register whitelist DISABLED: shape-only, the pre-fix predicate) --"
run_mutant mutA mutate_whitelist "$LEDGER_REL" "MUTANT A (factory #185)"
am_u="$(probe_mode "$WORK/mutA" "$UNK_LED")"
am_c="$(probe_mode "$WORK/mutA" "$CLN_LED")"
ad_u="$(probe_dispatch "$WORK/mutA" "$UNK_LED" "$WORK/ad-unknown")"
printf '   mode  unknown : rc=%s out=[%s]\n' "${am_u%%|*}" "$(printf '%s' "$am_u" | cut -d'|' -f2)"
printf '   mode  clean   : rc=%s out=[%s]\n' "${am_c%%|*}" "$(printf '%s' "$am_c" | cut -d'|' -f2)"
printf '   dispat unknown: %s\n' "$ad_u"

[ "${am_u%%|*}" = 0 ] \
  && ok "[redden A] the unknown token is ANSWERED rc 0 — this IS the #185 defect" \
  || bad "[redden A] the mutant still refuses (rc=${am_u%%|*}) — the whitelist mutation did not land"
grep -qF 'FACTORY-PAUSED' <<< "$(printf '%s' "$am_u" | cut -d'|' -f2)" \
  && ok "[redden A] the mutant RETURNS 'FACTORY-PAUSED' as if it were a register value" \
  || bad "[redden A] the mutant did not return the unregistered token"
# SURVIVE: the legal rows are unaffected by a whitelist that accepts everything.
grep -qF '300' <<< "$(printf '%s' "$am_c" | cut -d'|' -f2)" \
  && ok "[control A] the clean fixture still answers n=300 under the mutant (mutation-independent)" \
  || bad "[control A] the clean fixture moved under the mutant — not mutation-independent"
# The dispatch INHERITS the hole by delegation: it reports a live mode it cannot
# justify, and its refusal note (which only a refused read produces) is gone.
# The dispatch does NOT flip its contract line under mutant A — its own forward
# map already sends any unrecognised token to FORK-STANDING (it files nothing),
# which is the second half of the fix working. What mutant A destroys is the
# REFUSAL itself: with the verb answering rc 0 there is nothing to report, so the
# envelope silently loses the note that names the unreadable row. An operator
# then cannot tell "no declaration" from "a declaration nobody can read" — the
# fail-closed-with-no-reason shape the issue calls out.
grep -qF 'files=no' <<< "$ad_u" \
  && ok "[control A] the dispatch still files nothing under mutant A (its own forward map holds)" \
  || bad "[control A] the dispatch opened the filing arm under mutant A"
grep -qF 'named=no' <<< "$ad_u" \
  && ok "[redden A] the envelope no longer names the refused row — the read is now silently unaccountable" \
  || bad "[redden A] the envelope still names the token — the delegation did not change"

echo
echo "-- mutant C (OLDEST declaration wins: the other half of the #185 title) --"
run_mutant mutC mutate_oldest "$LEDGER_REL" "MUTANT C (factory #185)"
cm_c="$(probe_mode "$WORK/mutC" "$CLN_LED")"
printf '   mode  clean   : rc=%s out=[%s]\n' "${cm_c%%|*}" "$(printf '%s' "$cm_c" | cut -d'|' -f2)"
grep -qF '200' <<< "$(printf '%s' "$cm_c" | cut -d'|' -f2)" \
  && ok "[redden C] the mutant answers the OLDEST declaration (n=200) — the documented-but-wrong read" \
  || bad "[redden C] the mutant did not answer n=200, got [$(printf '%s' "$cm_c" | cut -d'|' -f2)]"
grep -qF 'DEGRADED' <<< "$(printf '%s' "$cm_c" | cut -d'|' -f2)" \
  && ok "[redden C] the mutant answers retired vocabulary (DEGRADED) instead of the live token" \
  || bad "[redden C] the mutant did not answer the retired token"

echo
echo "-- mutant B (pre-#185 private token scan RESTORED in the dispatch reader) --"
run_mutant mutB mutate_reader "$DISPATCH_REL" "MUTANT B (factory #185)"
bdm_u="$(probe_dispatch "$WORK/mutB" "$UNK_LED" "$WORK/bdm-unknown")"
bdm_c="$(probe_dispatch "$WORK/mutB" "$CLN_LED" "$WORK/bdm-clean")"
printf '   dispat unknown: %s\n' "$bdm_u"
printf '   dispat clean  : %s\n' "$bdm_c"

grep -qF 'mode=UPSTREAM-ON-REQUEST' <<< "$bdm_u" \
  && ok "[redden B] the mutant WALKS PAST the unknown row to the older authorising one — the fail-OPEN read" \
  || bad "[redden B] the mutant did not walk past, got $bdm_u"
grep -qF 'files=yes' <<< "$bdm_u" \
  && ok "[redden B] the filing arm OPENS on an unreadable declaration (the defect, not a near-miss)" \
  || bad "[redden B] the filing arm stayed closed under the mutant"
grep -qF 'named=no' <<< "$bdm_u" \
  && ok "[redden B] the mutant names nothing — the walk-past is silent" \
  || bad "[redden B] the mutant still names the token"
# SURVIVE: the same reader still authorises a genuinely clean row, so mutant B is
# aimed at the walk-past and not at "read nothing".
grep -qF 'mode=UPSTREAM-ON-REQUEST' <<< "$bdm_c" \
  && ok "[control B] the clean fixture still authorises filing under the mutant (mutation-independent)" \
  || bad "[control B] the clean fixture moved under the mutant — not mutation-independent"

echo
if [ "$fails" -eq 0 ]; then
  echo "MUTATION GUARD PASSED — all three halves of #185 (register whitelist, newest-declaration, ONE-resolver reader) fail under their restored-pre-fix mutants and stay green on the pristine tree"
  exit 0
fi
echo "MUTATION GUARD FAILED (failures=$fails)"
exit 1
