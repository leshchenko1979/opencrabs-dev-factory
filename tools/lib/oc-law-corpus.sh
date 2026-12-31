#!/usr/bin/env bash
# oc-law-corpus.sh — the ONE declaration of the AGENTS.md law-file population.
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
# WHY DECLARED AND NOT DISCOVERED (#406, ruling 2026-12-17). #377 answered the
# missing-file problem by reading the population OFF THE DISK:
#     "$root/AGENTS.md" "$root"/profiles/*/AGENTS.md
# That closed the hole and opened a worse one. Measured 2026-12-16 across the 9
# profile dirs on this box: FOUR were test artefacts (oc1263probe, oc348probe,
# smoke845, smoke857), and THREE of those carried a real config.toml AND a
# session db — so "has config.toml" and "has a db" are both refuted as
# predicates. The glob did not care: creating a scratch profile moved the digest
# and flipped `check-version` to MISMATCH / UNBUMPED-LAW with no law change at
# all, and deleting one moved it back. A gate that a directory CREATION can
# redden is a gate operators learn to ignore, and the flip is indistinguishable
# from the real signal it exists to carry. Naming is refuted for the same reason
# a `*.probe` suffix rule would be: the next artefact will pick a different name.
#
# So membership is a LIST in this file. A profile joins the corpus by an edit
# HERE — which bumps the skill, which is exactly when a law-corpus change should
# be declared. A profile outside the list does NOT join the digest no matter
# what lands on disk, so a scratch profile can neither flip `check-version` nor
# hide inside the population.
#
# WHAT THE LIST IS, AND THE EVIDENCE FOR EACH ENTRY (measured 2026-12-17):
#   ops     — the skill tree's owner; 1885 sessions / 34,505 messages, logs
#             current to the minute, 190 memory entries.
#   family  — a real household agent: 52 sessions / 3,633 messages, a live
#             config.toml, logs current to 2026-12-17, 142 memory entries.
# DELIBERATELY ABSENT, with the measurement that excludes each:
#   avito, code-spike, miidas — byte-identical scaffold brains (AGENTS.md
#             sha256 524c61f4…, 17,677 B, MEMORY.md 1,039 B, SOUL.md 5,997 B),
#             ZERO sessions, zero messages, empty logs/, no config.toml,
#             untouched since 2026-10 (the 2026-12-14 dir mtimes are the
#             migration backup landing in every profile).
#   oc1263probe, oc348probe, smoke845, smoke857 — named test artefacts (#1263,
#             #348, smoke runs).
# Adding a name here is the ONLY supported way to enrol a profile in the LINT
# corpus. Enrolling it in the VERSION DIGEST is a second, separate edit to
# OC_LAW_AGENTS_DIGEST_PROFILES below — the two answers are not the same
# question, and a name in one does not imply the other.
#
# WHY ONE HELPER AND NOT TWO COPIES. `test_law_rosters.py` asserts the two
# rosters describe the SAME corpus. A second declaration would drift from the
# first the day a profile was added — the exact defect the invariant test exists
# to catch. This file is the single home; both tools source it.
#
# WHAT THE ROSTER DOES AND DOES NOT COVER. It decides the AGENTS.md population
# only. The skill-relative law names stay DECLARED in each roster, because a
# name there is a claim that the file is live law and `law_digest` REFUSES a
# declared name that is absent (the #71 / editor-ship.md silent-shrink guard).
# Those keep their refusal semantics untouched.
#
# ENV: OC_LAW_AGENTS_HOME  (default $HOME/.opencrabs) — the root the roster is
#      resolved under. A fixture points this at a temp dir so the population is
#      HERMETIC and a test never reads the box's real brain files. The SAME
#      roster applies to any root: a fixture that provides `profiles/ops` and
#      `profiles/family` gets both, and an unlisted fixture profile is ignored —
#      so the hermetic seam doubles as the proof that membership is declared.
#      An absent root resolves to nothing, which is the correct answer for a
#      tree that has no profiles.

# The declared roster: profile DIRECTORY NAMES under $OC_LAW_AGENTS_HOME/profiles.
# One name per line, no globs, no discovery. Order is irrelevant (the population
# is printed in this order, home file first).
OC_LAW_AGENTS_PROFILES=(
  ops
  family
)

# THE DIGEST POPULATION — the SUBSET of the lint population whose edits owe a
# SKILL VERSION (#406 residue, owner ruling 2026-12-31). One roster with two
# consumers was the defect: `oc-lint-laws` wants the cross-profile files (the
# 32 KiB cap and the citation sweep must catch an oversize brain wherever it
# lives), while `oc-ledger`'s law_digest answers a different question — "what
# law does THIS skill version contain" — and two of the three members are not
# ours. Measured 2026-12-31:
#     ~/.opencrabs/AGENTS.md              16,947 B  last edited 2026-12-29 (default-profile agent)
#     profiles/family/AGENTS.md           34,097 B  last edited 2026-10-09 (another agent)
#     profiles/ops/AGENTS.md               9,223 B  OURS
# The home file was edited four times in the fortnight before this ruling and
# moved the digest each time with no skill edit anywhere: every such edit minted
# a release that named no law change here (the v0.4.403 shape, one layer up).
# A foreign agent's brain edit is not a change to this skill's law.
#
# LINT keeps all three; THE DIGEST covers only what this skill owns.
OC_LAW_AGENTS_DIGEST_PROFILES=(
  ops
)

_oc_law_agents_paths() { # $1 = "home" to prepend the root AGENTS.md, then profile names
  local root="${OC_LAW_AGENTS_HOME:-$HOME/.opencrabs}" p n
  if [ "${1:-}" = home ]; then
    shift
    # The default profile's brain file is a member of the LINT population
    # unconditionally: it is unique, so there is nothing to declare and nothing
    # to accidentally discover.
    p="$root/AGENTS.md"
    # `if`, not `[ ] &&`: a bare `&&` list returns 1 when the file is absent, and
    # a future consumer running under `set -e` would die on a legitimately empty
    # tree.
    if [ -f "$p" ]; then printf '%s\n' "$p"; fi
  fi
  # Every other member is named by its roster and resolved under THIS root. A
  # profile dir the roster does not name is never consulted, so nothing a scratch
  # profile drops on disk can join the population.
  for n in "$@"; do
    p="$root/profiles/$n/AGENTS.md"
    [ -f "$p" ] || continue
    printf '%s\n' "$p"
  done
  return 0
}

oc_law_agents_files() { # LINT population: home + every declared profile
  _oc_law_agents_paths home "${OC_LAW_AGENTS_PROFILES[@]}"
}

oc_law_agents_digest_files() { # VERSION DIGEST population: THIS skill's own profiles only
  _oc_law_agents_paths "${OC_LAW_AGENTS_DIGEST_PROFILES[@]}"
}

# oc_law_agents_list <label> — the `--corpus`-style report line, so a caller can
# print the population it actually resolved instead of asserting it. The count is
# the load-bearing half: a resolver that silently returned nothing would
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
  printf '%s: %d declared AGENTS.md member(s)\n' "$_lbl" "$_n"
  return 0
}
