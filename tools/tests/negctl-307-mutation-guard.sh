#!/usr/bin/env bash
#
# RETIRED TARGET (2026-12-09, #348) — SECTIONS [1], [2] AND [4] ARE NOW DEAD;
# SECTION [3] IS STILL LIVE.
# `oc-harvest-census` and `oc-harvest-dispatch` were ARCHIVED to `tools/archive/`
# with zero live callers. §1, §2 and §4 drive their selftests on a copied tree;
# those paths no longer resolve, so those arms would report INERT / rc 126-127
# instead of testing anything. §3 is DIFFERENT and still works: it writes its own
# unit.py and runs it against a baseline vs mutant `lib/oc_claims.py`, needing
# neither retired tool — so the anchored Issue-Ref predicate keeps its mutation
# coverage here. That is why this file is annotated, not archived.
# Do not re-point §1/§2/§4 at the archive. See RC-CONTRACT.md's RETIRED & ALIASED
# table.
#
# Mutation guards for #307, #365 and #375 — prove the negative controls are
# LIVE, not vacuous.
#
# A negative control that cannot fail is decoration. Each section reverts one
# shipped behaviour on a COPY of the tools tree and requires the selftests to
# FAIL on that copy while the unmutated copy stays green. If a control passes
# under the mutant, it is not testing what it claims to.
#
# #307 — anchored Issue-Ref fencing. Reverts the matcher to the pre-#307
# unanchored `git log --grep=#N`. Covers all three control sites:
#   (1) tools/harvest/oc-harvest-census --selftest
#   (2) tools/harvest/oc-harvest-dispatch --selftest   (legs 11e/11f)
#   (3) the lib/oc_claims unit cases (pytest: infra/test_claims_predicate.py)
#
# #365 — the gate-4 SUBJECT predicate (symbol derivation + the declared-subject
# fallback). §4 reverts that predicate four ways, one per gate-4 shape, and
# requires the shape's own leg to be the FIRST failure on its mutant. The legs
# abort the suite on first failure, so "first bad leg == the leg aimed at" is
# the strongest assertion available without splitting the suite.
#
# #375 — the shared-declaration-registry exemption. A fifth mutation (same §4
# machinery) drops the filter call at the DEPENDENT-SOAK gate and requires the
# registry-only leg to be the FIRST failure, proving that leg is load-bearing
# rather than decoration. The leg rode the in-flight fence until that fence was
# retired (owner ruling q51 -> option B, 2026-10-02); the capability did not
# retire with it, so the leg and this mutation were re-vehicled onto gate 2.
#
# #758 — the hunk-advisory's declaration-header divergence check. Two mutations
# (same §4 machinery): one forces the check to never fire, the other to always
# fire. Each must redden its OWN leg first -- the positive leg or its negative
# control respectively -- proving the pair is discriminating rather than a
# signal that fires (or stays silent) for every upstream-present symbol.
#
# EXCEPTION to "first bad leg == aimed leg" (#216): `symbol_always_fire` is the
# one mutant whose output is textually indistinguishable from an EARLIER leg's
# forbidden string, so the suite aborts before its aimed leg is reached. That
# mutant therefore runs with its two colliding clauses removed from its OWN
# copy (see COLLATERAL in the §4 mutation heredoc), which makes the
# same-signature control the first bad leg -- the same assertion, made
# reachable. The collision clauses stay covered by the pristine baseline run.
#
# Harness guards (AGENTS.md §Repro harnesses): explicit tool path, recursion
# guard, process budget cap.
set -u

#: OUTER WALL BOUND (#215). This guard re-runs whole sections per mutant, and the
#: dispatch selftest alone costs 5-6 min, so a full pass measures ~1338 s — well
#: past the 900 s it used to be wrapped in. The bound therefore lives HERE, next
#: to the work it bounds, and is armed by the guard itself (single-shot re-exec,
#: marked by OC_NEGCTL_BUDGET_ARMED) so no caller has to carry the number:
#: 2700 s is the floor — 2x the measured pass — and OC_NEGCTL_BUDGET raises it.
NEGCTL_BUDGET="${OC_NEGCTL_BUDGET:-2700}"
if [ -z "${OC_NEGCTL_BUDGET_ARMED:-}" ] && command -v timeout >/dev/null 2>&1; then
  OC_NEGCTL_BUDGET_ARMED=1 OC_NEGCTL_BUDGET="$NEGCTL_BUDGET" \
    timeout "$NEGCTL_BUDGET" bash "$0" "$@"
  _budget_rc=$?
  if [ "$_budget_rc" -eq 124 ]; then
    echo "MUTATION GUARD FAILED — wall budget ${NEGCTL_BUDGET}s exceeded; raise OC_NEGCTL_BUDGET"
  fi
  exit "$_budget_rc"
fi

[ "${OC_REPRO_DEPTH:-0}" -ge 1 ] && exit 99
export OC_REPRO_DEPTH=1
ulimit -u $(( $(ps -e --no-headers | wc -l) + 200 )) 2>/dev/null || true

SKILL_DIR="/root/.opencrabs/profiles/ops/skills/opencrabs-dev"
SRC="$SKILL_DIR/tools"
#: The v0.4.255 regroup moved the fleet into kind subdirs; a flat
#: "$SRC/$CENSUS_REL" no longer resolves. One home for each location.
CENSUS_REL="harvest/oc-harvest-census"
DISPATCH_REL="harvest/oc-harvest-dispatch"
export OC_TOOLS_NOLOG=1

WORK="$(mktemp -d)"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

# --- #215: the hermetic fixtures every selftest below runs against -----------
# The dispatch selftest makes ~90 LIVE gh calls with no mocks (24 x `gh pr list
# --repo opencrabs/opencrabs --limit 1000` + 65 x `gh issue view`), and this
# guard re-runs whole sections per mutant. Both hooks already exist in the
# tools -- OC_HARVEST_MOCK_PRS (the PR window the vet path reads) and
# OC_HARVEST_MOCK_HIERARCHY (the fork-issue hierarchy read) -- so the guard
# supplies EMPTY fixtures for every selftest it runs. MEASURED 2026-11-28 on a
# 4-core box: 89 -> 29 gh calls and 304 s -> 287 s per dispatch selftest, green
# both ways (71/71 OK). The CALLS are what the mocks remove (60 of 89, -67 %);
# the wall saving is small because the 24 real `gh pr list --limit 1000` calls
# survive -- the vet path's PR window is not mockable through these hooks, and
# those 24 calls are ~40 % of the guard's total wall.
# EMPTY, not absent: an empty window cannot read a PR as harvested, so no leg can
# pass merely because a mock happened to carry a matching row.
MOCK_PRS_EMPTY="$WORK/mock_prs_empty.json"
MOCK_HIER_EMPTY="$WORK/mock_hier_empty.json"
printf '[]\n' > "$MOCK_PRS_EMPTY"
printf '{}\n' > "$MOCK_HIER_EMPTY"

fails=0
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/oc-harness.sh" || { echo "cannot source lib/oc-harness.sh" >&2; exit 2; }

echo "=== #307 mutation guard ==="

# --- two independent copies of the tools tree -------------------------------
cp -a "$SRC" "$WORK/baseline" || { echo "copy failed"; exit 2; }
cp -a "$SRC" "$WORK/mutant"   || { echo "copy failed"; exit 2; }

# --- mutate the matcher back to the pre-#307 unanchored form ----------------
if ! python3 - "$WORK/mutant/lib/oc_claims.py" <<'PYEOF'
import re, sys
path = sys.argv[1]
src = open(path).read()
MUTANT = '''def resolve_issue_commits(repo_path, iss, ref="--all", index=None):
    """MUTANT (mutation guard): the pre-#307 unanchored grep."""
    out = _git(repo_path, "log", "-n", "10", "--grep=#%d" % int(iss), "--format=%H")
    if not out:
        return []
    return [s.strip() for s in out.split() if s.strip()]


'''
pat = re.compile(r'^def resolve_issue_commits\(.*?(?=^def )', re.S | re.M)
new, n = pat.subn(MUTANT, src)
if n != 1:
    sys.stderr.write("mutation guard: expected exactly 1 substitution, got %d\n" % n)
    sys.exit(2)
open(path, "w").write(new)
print("  mutated: resolve_issue_commits -> unanchored `git log --grep=#N`")
PYEOF
then
  bad "could not apply the mutation — guard is inert"
  echo
  echo "MUTATION GUARD FAILED (failures=$fails)"
  exit 1
fi

# Confirm the mutant really is the unanchored form (a no-op mutation would make
# this whole guard vacuous while still reporting PASS on every leg below).
if grep -q 'MUTANT (mutation guard)' "$WORK/mutant/lib/oc_claims.py" \
   && grep -q -- '--grep=#%d' "$WORK/mutant/lib/oc_claims.py"; then
  ok "mutant carries the unanchored grep"
else
  bad "mutant does not carry the unanchored grep — guard is inert"
fi

# --- the #307 lib unit cases ------------------------------------------------
# These were a heredoc in the retired shell battery; the pytest port is
# ``infra/test_claims_predicate.py``. That module cannot be pointed at a MUTANT
# tools tree (its conftest pins TOOLS_DIR to the repo), so the guard drives the
# predicate directly, in the same shape the heredoc used: import the module
# under test from a path and exercise it against a throwaway repo.
cat > "$WORK/unit.py" <<'UNITEOF'
import os, subprocess, sys, tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import oc_claims as oc

fails = []

def chk(desc, got, want):
    if got != want:
        fails.append("%s (got %r want %r)" % (desc, got, want))

repo = tempfile.mkdtemp(prefix="claims307-")

def git(*a):
    subprocess.run(("git",) + a, cwd=repo, check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

git("init", "-q")
git("config", "user.email", "guard@example.invalid")
git("config", "user.name", "guard")

def commit(fname, *msg):
    open(os.path.join(repo, fname), "w").write(fname + "\n")
    git("add", "-A")
    git("commit", "-q", *msg)

commit("prose.txt", "-m", "fix(x): reword the note (#701)")
commit("bodyprose.txt", "-m", "fix(w): plain subject",
       "-m", "mentions #704 in the body prose only")
commit("anchored.txt", "-m", "fix(y): real work", "--trailer", "Issue-Ref: #702")
commit("thirdparty.txt", "-m", "fix(z): third-party work",
       "--trailer", "Issue-Ref: acme/widgets#703")
commit("binary.txt", "-m", "fix(b): binary-tracker work",
       "--trailer", "Issue-Ref: opencrabs/opencrabs#705")

# THE CONTROL PAIR: prose must never anchor, a real trailer must.
chk("#307 subject prose does not anchor", oc.resolve_issue_commits(repo, 701), [])
chk("#307 body prose does not anchor", oc.resolve_issue_commits(repo, 704), [])
chk("#307 real trailer anchors", oc.resolve_issue_files(repo, 702), ["anchored.txt"])
chk("#307 foreign-slug trailer does not anchor", oc.resolve_issue_files(repo, 703), [])
chk("#307 binary-tracker trailer anchors", oc.resolve_issue_files(repo, 705), ["binary.txt"])

for f in fails:
    print("FAIL - " + f)
sys.exit(1 if fails else 0)
UNITEOF
if [ -s "$WORK/unit.py" ]; then
  ok "lib unit cases written ($(wc -l < "$WORK/unit.py" | tr -d '[:space:]') lines)"
else
  bad "could not write the lib unit cases"
fi

# --- run a selftest, report its rc -----------------------------------------
run_st() {  # run_st <label> <tool-path> [outfile] -> echoes rc
  local label="$1" tool="$2" outfile="${3:-}" rc=0 out=""
  # #215: the mocks are supplied PER INVOCATION rather than exported once, so
  # they cannot leak into any other consumer in this shell; the selftests
  # themselves export their own values for the legs that need a NON-empty window,
  # and those win (an inner export shadows the ambient value for that leg).
  # The per-run bound is 900 s (was 600): the dispatch selftest measured 330 s
  # here and ~363 s on a cold network, and a bound that fires would read as a
  # CATCH, since rc=124 is neither 0 nor a resolvable-path fault (126/127).
  out="$(OC_HARVEST_MOCK_PRS="$MOCK_PRS_EMPTY" OC_HARVEST_MOCK_HIERARCHY="$MOCK_HIER_EMPTY" \
         timeout 900 "$tool" --selftest 2>&1)" || rc=$?
  printf '%s' "$out" > "$WORK/last.out"
  if [ -n "$outfile" ]; then printf '%s' "$out" > "$outfile"; fi
  echo "$rc"
}

# --- (1) census -------------------------------------------------------------
echo
echo "[1] oc-harvest-census --selftest"
# #215: the baseline output is captured to base365.out and §4 REUSES it. §1
# copies $SRC to $WORK/baseline and §4 would otherwise run $SRC itself -- the
# same byte-identical tool (md5 verified equal) on the same pristine tree, for
# ~70-100 s of duplicate work. The rc is carried in census_base_rc so §4 reports
# the SAME verdict rather than assuming success from the file's mere existence.
rc_base="$(run_st census "$WORK/baseline/$CENSUS_REL" "$WORK/base365.out")"
census_base_rc="$rc_base"
if [ "$rc_base" = "0" ]; then ok "baseline census GREEN (rc=0)"; else bad "baseline census rc=$rc_base (expected 0)"; fi
rc_mut="$(run_st census-mut "$WORK/mutant/$CENSUS_REL")"
# #759: a mutant invoked at a path that does not RESOLVE exits 126/127 (command
# not found). That is non-zero, so a bare `!= 0` test called it CAUGHT -- the
# guard reported its STRONGEST verdict on its WEAKEST evidence, and a control
# that never ran read as one that ran and caught the regression. 126/127 are
# harness faults, never a catch.
if [ "$rc_mut" != "0" ] && [ "$rc_mut" != "126" ] && [ "$rc_mut" != "127" ]; then
  ok "mutant census CAUGHT (rc=$rc_mut)"
  grep -m1 -iE 'prose|fence|#307' "$WORK/last.out" | sed 's/^/         /' || true
else
  bad "mutant census NOT CAUGHT (rc=$rc_mut — 126/127 means the mutant never RAN) — the prose-only control does not catch the regression"
fi

# --- (2) dispatch -----------------------------------------------------------
echo
echo "[2] oc-harvest-dispatch --selftest"
rc_base="$(run_st dispatch "$WORK/baseline/$DISPATCH_REL")"
if [ "$rc_base" = "0" ]; then ok "baseline dispatch GREEN (rc=0)"; else bad "baseline dispatch rc=$rc_base (expected 0)"; fi
rc_mut="$(run_st dispatch-mut "$WORK/mutant/$DISPATCH_REL")"
if [ "$rc_mut" != "0" ] && [ "$rc_mut" != "126" ] && [ "$rc_mut" != "127" ]; then
  ok "mutant dispatch CAUGHT (rc=$rc_mut)"
  grep -m1 -E 'bad 11e|bad 11f|#307' "$WORK/last.out" | sed 's/^/         /' || true
else
  bad "mutant dispatch NOT CAUGHT (rc=$rc_mut — 126/127 means the mutant never RAN) — legs 11e/11f do not catch the regression"
fi

# --- (3) lib unit cases -----------------------------------------------------
echo
echo "[3] lib/oc_claims unit cases (#307 anchored Issue-Ref)"
if python3 "$WORK/unit.py" "$WORK/baseline/lib" >"$WORK/unit_base.out" 2>&1; then
  ok "baseline lib unit cases GREEN"
else
  bad "baseline lib unit cases failed (expected green)"
  sed 's/^/         /' "$WORK/unit_base.out" | head -5
fi
if python3 "$WORK/unit.py" "$WORK/mutant/lib" >"$WORK/unit_mut.out" 2>&1; then
  bad "mutant lib unit cases PASSED — the #307 cases do not catch the regression"
else
  ok "mutant lib unit cases CAUGHT"
  grep -m1 -E '#307' "$WORK/unit_mut.out" | sed 's/^/         /' || true
fi

# --- (4) #365 gate-4 subject predicate --------------------------------------
# The #365 predicate is what decides whether a fork-only fix's SUBJECT exists
# upstream. §4 reverts it four ways -- one per gate-4 shape -- and requires each
# shape's OWN leg to be the FIRST failure on its mutant.
#
# Why "first failure" and not "all four legs": the census selftest returns 1 at
# the first failing leg, so exactly one `bad` line is ever emitted. That makes
# "the first bad leg is the leg aimed at" the strongest available assertion
# without splitting the suite, and it is sufficient -- a mutant that reddened
# some UNRELATED leg would be caught, and a mutant that reddened nothing at all
# is caught by the rc check.
echo
echo "[4] #365 gate-4 subject predicate + #375 registry exemption (oc-harvest-census --selftest)"

base365="$WORK/base365.out"
# #215: REUSED from §1 rather than re-run. §1's `census` leg ran this same tool
# ($WORK/baseline is a `cp -a` of $SRC, and the two census files are md5-equal)
# and wrote its output here. The rc is the one §1 measured, carried in
# census_base_rc -- so a §1 baseline failure still fails §4, it is not masked by
# the output file existing.
if [ "${census_base_rc:-}" = "0" ]; then
  ok "baseline census GREEN (rc=0, $(grep -c '^  ok   - ' "$base365") legs)"
else
  bad "baseline census rc=${census_base_rc:-MISSING} (expected 0)"
fi

for label in case_a_dropped refuse_all_absent parent_number_dropped empty_derivation_unnamed registry_filter_dropped symbol_always_none symbol_always_fire dep_always_none dep_upstream_test_dropped; do
  case "$label" in
    case_a_dropped)           want_ok="#253 shape:"            want_bad="subject-absent fixture" ;;
    refuse_all_absent)        want_ok="#341 shape:"            want_bad="orphan-subject fixture" ;;
    parent_number_dropped)    want_ok="parent-harvested shape:" want_bad="harvested-parent fixture" ;;
    empty_derivation_unnamed) want_ok="inconclusive shape:"    want_bad="inconclusive fixture" ;;
    registry_filter_dropped)  want_ok="registry-only overlap -> ELIGIBLE exit 0 (shared-registry exemption, re-vehicled onto gate 2)" want_bad="registry-only overlap" ;;
    symbol_always_none)       want_ok="#758 diverged header:"   want_bad="diverged-header fixture" ;;
    symbol_always_fire)       want_ok="#758 negative control:"  want_bad="same-signature fixture" ;;
    dep_always_none)          want_ok="#758: hunk body depends on a fork-only declaration" want_bad="fork-only-dep fixture" ;;
    dep_upstream_test_dropped) want_ok="#758 positive control:" want_bad="upstream-dep fixture" ;;
  esac

  # The aimed leg must be GREEN on the pristine tree, or there is nothing to
  # redden and this mutant proves nothing.
  if ! grep -q -- "^  ok   - $want_ok" "$base365"; then
    bad "[$label] baseline has no green '$want_ok' leg — mutant would be vacuous"
    continue
  fi

  mut="$WORK/m365_$label"
  rm -rf "$mut"
  if ! cp -a "$SRC" "$mut"; then
    bad "[$label] could not copy the tools tree"
    continue
  fi

  if ! python3 - "$mut/$CENSUS_REL" "$label" <<'PYEOF'
import sys
path, label = sys.argv[1], sys.argv[2]
# ASCII-only anchors, deliberately: the census source carries em-dashes and this
# heredoc is fed to python3 on stdin, so a non-ASCII anchor is one encoding
# surprise away from a silent no-op.
MUTATIONS = {
    # revert the derivation's POSITIVE-EVIDENCE branch: an all-absent
    # derivation stops refusing and falls through to ELIGIBLE (case (a) gone).
    "case_a_dropped": (
        "        if not present_syms:",
        "        if not present_syms and not absent_syms:",
    ),
    # revert class 2 to a bare file-existence test: every absent path refuses,
    # so the orphan ADVISORY shape can no longer pass.
    "refuse_all_absent": (
        "port decision required' % f_path)",
        "port decision required' % f_path)\n                    sys.exit(1)",
    ),
    # revert the harvested-parent sub-rule's EVIDENCE: it still falls through,
    # but the advisory stops naming the parent it consulted.
    "parent_number_dropped": (
        "parent #%s already harvested; port decision required' % (f_path, intro_iss))",
        "port decision required' % f_path)",
    ),
    # revert the INCONCLUSIVE branch's report: the derivation is still empty,
    # but the refusal stops saying so, so the branch is no longer identifiable.
    "empty_derivation_unnamed": (
        "tested = ', '.join(absent_syms[:6]) or 'none derived'",
        "tested = ', '.join(absent_syms[:6]) or 'symbols omitted'",
    ),
    # #375: drop the shared-declaration-registry filter from the DEPENDENT-SOAK
    # gate, so a registry-only overlap refuses again.
    #
    # VEHICLE MIGRATION (owner ruling q51 -> option B, 2026-10-02): this mutant
    # used to drop the filter at the IN-FLIGHT fence, whose call sat at
    # 12-space indent and was the only 12-space occurrence. Retiring that fence
    # deleted the occurrence, so the anchor matched 0 times and the control went
    # INERT ("could not apply the mutation") -- the #759 failure mode repeating.
    # The filter call itself SURVIVES at the dependent-soak gate; its two-line
    # 20-space pair is now verified unique in the file (count=1), so the anchor
    # moved there. The replacement is the same two lines with the filter call
    # removed -- the extra `overlap_sample` / `c_uuid` tail the old anchor
    # carried is gone, because gate 2 does not follow with those lines.
    "registry_filter_dropped": (
        "                    substantive_overlap = filter_substantive_overlap(overlap)\n"
        "                    if substantive_overlap:\n",
        "                    substantive_overlap = overlap\n"
        "                    if substantive_overlap:\n",
    ),
    # #758: force the declaration-header divergence check to NEVER fire -- the
    # diverged-header leg must go red first, because a check that can never
    # report a divergence is the false green #758 is about.
    "symbol_always_none": (
        "    return fork_hdr, upstream_hdr\n",
        "    return None\n",
    ),
    # #758: force it to ALWAYS fire -- the negative control must go red first,
    # or the signal fires for every upstream-present symbol (identical
    # signature included) and its positive leg proves nothing.
    "symbol_always_fire": (
        "    if upstream_hdr is None or fork_hdr is None or upstream_hdr == fork_hdr:\n"
        "        return None\n",
        "    if upstream_hdr is None or fork_hdr is None:\n"
        "        return None\n",
    ),
    # #761 step 2b (#758): the DECLARATION-LEVEL dependency leg. Reverting it to
    # an empty derivation is the pre-2b state -- the false green #758 reports --
    # so the fork-only-dep leg must go red first. Anchors on the CALL, not the
    # function body, because the body is where the four narrowings live and a
    # body anchor would drift the moment one of them is sharpened.
    "dep_always_none": (
        "        dep_refs = fork_only_surface_references(matching_commits, repo_path, base_ref)\n",
        "        dep_refs = {}\n",
    ),
    # #761 step 2b: drop the UPSTREAM half of the fork-only test (`i not in
    # up_decls`), so a referenced declaration the fork carries is read as a
    # dependency whether or not upstream carries it. The fork-only leg still
    # fires (its helper IS fork-declared), so the pair's POSITIVE CONTROL is the
    # first leg reddened -- the referenced declaration IS upstream, and the
    # upstream-blind test refuses it anyway.
    #
    # This REPLACES an earlier mutant (`dep_decl_exclusion_dropped`, which
    # dropped the `referenced -= declared_here` exclusion). MEASURED VACUOUS
    # 2026-10-02: mutant selftest rc=0 with 0 bad legs, both pair legs green --
    # because each fixture's added line is a bare CALL, so `declared_here` is
    # empty and the exclusion is a no-op. A mutant that reddens nothing proves
    # nothing, and the guard's own "baseline has no green leg" pre-check cannot
    # see it: the leg IS green on the pristine tree, it just never moves.
    "dep_upstream_test_dropped": (
        "        fo = sorted(i for i in referenced if i in fork_decls and i not in up_decls)\n",
        "        fo = sorted(i for i in referenced if i in fork_decls)\n",
    ),
}
if label not in MUTATIONS:
    sys.stderr.write("unknown mutation %r\n" % label)
    sys.exit(2)
anchor, repl = MUTATIONS[label]
src = open(path).read()
n = src.count(anchor)
if n != 1:
    sys.stderr.write("mutation %s: anchor occurs %d times, need exactly 1\n"
                     % (label, n))
    sys.exit(2)
src = src.replace(anchor, repl)

# #216: COLLATERAL SUPPRESSION, applied to the mutant copy ONLY, for the one
# mutant whose damage is textually indistinguishable from an EARLIER leg's
# forbidden string. `symbol_always_fire` makes the divergence check fire for
# EVERY upstream-present symbol, so the container-hunk leg (census 6349) and
# then the doc-hunk leg (6374) both redden on it -- the very `:: StreamingState`
# / `:: base_fn` strings they forbid as evidence that attribution resolved to the
# RIGHT symbol. The suite aborts at the first failure, so the mutant's AIMED leg
# (the same-signature control, census 6495) is never reached and the guard's
# "first bad leg == aimed leg" contract is unsatisfiable for this label.
#
# MEASURED 2026-11-28 on a copy: mutant alone -> first bad leg is
# `container-hunk fixture` (rc=1, 88 ok legs); with these two clauses removed
# from the SAME copy -> first bad leg is `same-signature fixture` naming
# `NOTE(HUNK_SYMBOL_DIVERGED): src/base.rs :: base_fn` (rc=1, 94 ok legs).
# So the negative control IS load-bearing; the collision only hid it.
#
# The two clauses live in DIFFERENT legs (census 6349 and 6374) and are NOT
# adjacent, so each is anchored on its own line and each must be unique.
#
# This does NOT weaken the collision clauses: they are asserted in full by the
# PRISTINE baseline run above (same tree, no mutation, no suppression), and
# suppression is scoped to this one mutant's private copy under $WORK.
COLLATERAL = {
    "symbol_always_fire": [
        '     && ! oc_has "$out" "src/flow.rs :: StreamingState" \\\n',
        '     && ! oc_has "$out" "src/flow.rs :: base_fn" \\\n',
    ],
}
for _clause in COLLATERAL.get(label, []):
    cn = src.count(_clause)
    if cn != 1:
        sys.stderr.write("collateral %s: clause %r occurs %d times, need exactly 1\n"
                         % (label, _clause.strip()[:60], cn))
        sys.exit(2)
    src = src.replace(_clause, "")
if label in COLLATERAL:
    print("  collateral suppressed: %s (%d forbidden-string clauses removed)"
          % (label, len(COLLATERAL[label])))

open(path, "w").write(src)
print("  mutated: %s (anchor occurrences=%d)" % (label, n))
PYEOF
  then
    bad "[$label] could not apply the mutation — guard is inert"
    continue
  fi

  outf="$WORK/m365_$label.out"
  rc_m="$(run_st "m365-$label" "$mut/$CENSUS_REL" "$outf")"
  if [ "$rc_m" = "0" ]; then
    bad "[$label] mutant census PASSED — the '$want_ok' leg does not catch it"
    continue
  fi
  first_bad="$(grep -m1 '^  bad  - ' "$outf" | sed 's/^  bad  - //')"
  if [ -z "$first_bad" ]; then
    bad "[$label] mutant rc=$rc_m but emitted no 'bad' leg — failure is not a leg"
  elif grep -qF -- "$want_bad" <<< "$first_bad" ; then
    ok "[$label] CAUGHT — first failure is the $want_ok leg"
    printf '%s\n' "         $first_bad" | cut -c1-150
  else
    bad "[$label] mutant reddened the WRONG leg: $first_bad"
  fi
done

echo
if [ "$fails" -eq 0 ]; then
  echo "MUTATION GUARD PASSED — every #307, #365, #375 and #758 control fails under its mutant"
  exit 0
fi
echo "MUTATION GUARD FAILED (failures=$fails)"
exit 1
