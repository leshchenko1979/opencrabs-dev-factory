#!/usr/bin/env bash
# oc-law-corpus.sh — the ONE derivation of the AGENTS.md law-file population.
#
# factory #377 (2026-12-13). Both law rosters were HARDCODED arrays of
# skill-relative names:
#   * oc-lint-laws DEFAULT_CORPUS — what the size caps, citation legs and span
#     legs read;
#   * oc-ledger    LAW_FILES      — what the version stamp digests.
# Neither named an AGENTS.md, so every one of those gates skipped the single
# most expensive file in the system (injected into every turn of every session).
# Measured 2026-12-13 on this box:
#     DEFAULT_CORPUS n=21   members matching AGENTS: []
#     LAW_FILES      n=19   members matching AGENTS: []
# while the ops AGENTS.md had reached 46,294 B — 13,526 B past the 32,768 B cap
# the #270 rule sets — and no gate ever said so.
#
# WHY DERIVED AND NOT DECLARED. The hardcoded shape is what rotted: this roster
# went stale FIVE times (#47, #71, 2026-11-29, #351, #376) and every occurrence
# was found by a human diffing `ls *.md` against the array. A list has no way to
# notice a file it was never told about, and a THIRD profile's AGENTS.md would
# need a further edit to an array that lives in two different files. So the
# population is read OFF THE DISK: the default profile's brain dir, plus every
# profile dir under it. A new profile is covered the moment it exists.
#
# WHY ONE HELPER AND NOT TWO COPIES. `test_law_rosters.py` asserts the two
# rosters describe the SAME corpus. A second derivation would drift from the
# first the day a profile layout changed — the exact defect the invariant test
# exists to catch. This file is the single home; both tools source it.
#
# WHAT IS DERIVED AND WHAT IS NOT. Only the AGENTS.md population is derived.
# The skill-relative law names stay DECLARED in each roster, because a name
# there is a claim that the file is live law and `law_digest` REFUSES a declared
# name that is absent (the #71 / editor-ship.md silent-shrink guard). A derived
# name is present by construction and can never carry that refusal, so the two
# populations are kept APART rather than merged into one array — the declared
# half keeps its refusal semantics untouched.
#
# ENV: OC_LAW_AGENTS_HOME  (default $HOME/.opencrabs) — the root to derive from.
#      A fixture points this at a temp dir so the population is HERMETIC and a
#      test never reads the box's real brain files. An absent root derives
#      nothing, which is the correct answer for a tree that has no profiles.

oc_law_agents_files() { # prints one ABSOLUTE path per line; existing files only
  local root="${OC_LAW_AGENTS_HOME:-$HOME/.opencrabs}" p
  # The unexpanded glob is harmless: `[ -f ]` rejects the literal pattern when a
  # profile dir does not exist, so no nullglob shim is needed.
  for p in "$root/AGENTS.md" "$root"/profiles/*/AGENTS.md; do
    [ -f "$p" ] || continue
    printf '%s\n' "$p"
  done
  return 0
}

# oc_law_agents_list <label> — the `--corpus`-style report line, so a caller can
# print the population it actually resolved instead of asserting it. The count is
# the load-bearing half: a derivation that silently returned nothing would
# otherwise read exactly like a clean corpus (probe-vs-silence, AGENTS.md).
oc_law_agents_list() { # $1 = label to prefix each line with
  local _lbl="${1:-AGENTS}" _p _n=0 _all
  _all="$(oc_law_agents_files)"
  while IFS= read -r _p; do
    [ -n "$_p" ] || continue
    printf '%s: %s\n' "$_lbl" "$_p"
    _n=$((_n + 1))
  done <<OCLAWEOF
$_all
OCLAWEOF
  printf '%s: %d derived AGENTS.md member(s)\n' "$_lbl" "$_n"
  return 0
}
