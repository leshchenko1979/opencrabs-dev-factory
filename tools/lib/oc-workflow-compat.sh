#!/usr/bin/env bash
# =============================================================================
# lib/oc-workflow-compat.sh — the fork CI RENAME, resolved in ONE place
#                                (factory #411: compat landed, then INVERTED)
# =============================================================================
# The fork's workflows WERE renamed (editore lane, factory #411 — live on the
# fork's `main` since 2026-12-17):
#
#   .github/workflows/quick-build-linux.yml -> ship-linux.yml
#   .github/workflows/pr-checks.yml         -> gate.yml
#   .github/workflows/ci-lane-impl.yml      -> ci-shared.yml
#
# and the JOB DISPLAY NAMES changed with them (ORDER gates -> Order gates,
# "PR-lane gates (...)" -> "Gate (...)", "PR-lane nextest (blocking verdict)"
# -> "Rust tests (blocking verdict)"; the job ID `pr-gates-nextest` becomes
# `rust-tests`). Channel prefixes stay: `gate / `, `ship / `, `prchecks-`.
#
# PASS 2 — the preference is INVERTED. Step 1 landed the compat shim BEFORE
# the rename, so the old name was the preferred token and the new one was the
# guess. The rename is live now, so every caller passes the NEW name FIRST
# (the primary) and the OLD name second (a HISTORICAL fallback). The old name
# is not dead code and must not be deleted: pre-rename runs still exist in
# GitHub history, and `oc-features --ref <historical sha>` legitimately reads a
# pre-rename tree. Two primitives, ONE home for each:
#
#   oc_wf_resolve <gh> <repo> <ref> <preferred> <fallback>  which FILE NAME to use NOW
#   oc_wf_family  <name-or-path>                            which FAMILY a name belongs to
#
# WHY THE LISTING, NOT A DIRECT READ OF THE PREFERRED FILE. The preference must
# be a MEASURED fact, not a guess: a fenced read of `ship-linux.yml` cannot
# tell "renamed" from "wrong ref" from "rate limit", and a same-bytes stub
# answers ANY contents path, so a direct read would make every fixture in the
# fleet believe the rename had already happened. The directory LISTING names
# what is actually there, so the answer is decidable, and any
# unreadable/absent/odd listing answers the FALLBACK — which callers now pass
# as the PRE-RENAME name, so an unmeasurable instrument still lands on the
# pre-rename truth rather than on a filename nobody has confirmed exists.
#
#   oc_wf_family collapses BOTH generations onto one token, for the sites that
#   ask "is this the carrier build workflow?" about a run's own `path` field.
#   Those sites must accept a run of EITHER file: the rename is a rename, not a
#   different workflow. DO NOT DELETE oc_wf_family/oc_wf_same as "dead compat":
#   they are what lets a historical run (a pre-rename sha, a re-read of an old
#   gate) still be RECOGNISED; removing them converts a working historical
#   adoption into a silent refusal, because a literal compare would answer "a
#   different workflow" about a run that IS this workflow's own ancestor.
#
# `ci-shared.yml` and the job-name display changes need no resolver: the
# callee follow in oc-gate was DELETED (issue #5) and oc_job_sha /
# oc_decode_job_sha_any read the "(...)" embed, which carries no display text.
# oc-audit-ship's ORDER-gates exclusion is the ONE place that tested a display
# literal, and it is case-INSENSITIVE since #411.
# =============================================================================

# oc_wf_resolve <gh-bin> <repo> <ref> <preferred-name> <fallback-name>
#   -> the workflow FILE NAME to use, now, on stdout (always one token, rc 0).
#
# Answers <preferred-name> ONLY when the repo's own listing names it; every
# other outcome — the name is absent, the listing is unusable — answers
# <fallback-name>. Callers pass the CURRENT name as <preferred-name> and the
# historical/pre-rename name as <fallback-name>, which is what makes an
# unreadable instrument answer the pre-rename name rather than a filename
# nobody has confirmed exists.
#
# The listing is VALIDATED, not pattern-matched: a JSON array whose elements
# carry a `name` key. A fixture that answers every contents path with the yml
# body it serves (five of the fleet's stubs do) is therefore NOT read as "the
# new name is there" — it is not a listing, and an unreadable instrument must
# answer the state that is true when nothing can be measured, which is the
# fallback (the pre-rename name). jq absent is the same case.
#
# `ref` is optional: empty means the repo's DEFAULT branch (what `gh run list
# --workflow <file>` resolves a bare file name against). A caller pinned to a
# specific branch passes it and gets that branch's answer.
oc_wf_resolve() {
  local gh="${1:-gh}" repo="${2:-}" ref="${3:-}" pref="${4:-}" fb="${5:-}"
  [ -n "$pref" ] || { printf '%s' "$fb"; return 0; }
  [ -n "$fb" ] || { printf '%s' "$pref"; return 0; }
  # No repo to list, no jq to read a listing, or a listing that is absent /
  # not a listing: nothing was MEASURED, so answer the FALLBACK (callers pass
  # the pre-rename name there) — never the name nobody confirmed is there.
  [ -n "$repo" ] || { printf '%s' "$fb"; return 0; }
  command -v jq >/dev/null 2>&1 || { printf '%s' "$fb"; return 0; }
  local url="repos/$repo/contents/.github/workflows"
  if [ -n "$ref" ]; then url="$url?ref=$ref"; fi
  local list=""
  list="$("$gh" api "$url" 2>/dev/null || true)"
  [ -n "$list" ] || { printf '%s' "$fb"; return 0; }
  printf '%s' "$list" | jq -e 'type == "array" and all(.[]; (type == "object") and has("name"))' >/dev/null 2>&1 \
    || { printf '%s' "$fb"; return 0; }
  if printf '%s' "$list" | jq -e --arg n "$pref" 'any(.[]; .name == $n)' >/dev/null 2>&1; then
    printf '%s' "$pref"
  else
    printf '%s' "$fb"
  fi
}

# oc_wf_family <name-or-path> -> family token (always one token, rc 0)
# KEEP BOTH GENERATIONS: deleting the old names here would turn a working
# historical adoption (a pre-rename run, still in GitHub's history) into a
# silent refusal, because the literal compare would answer "a different
# workflow" about a run that IS this workflow's own ancestor.
#   build   quick-build-linux.yml | ship-linux.yml
#   gate    pr-checks.yml         | gate.yml
#   shared  ci-lane-impl.yml      | ci-shared.yml
#   <base>  anything else: its own basename, so two identical unknown names
#           still compare EQUAL and nothing becomes newly adoptable by accident.
oc_wf_family() {
  local base="${1##*/}"
  case "$base" in
    quick-build-linux.yml|ship-linux.yml) printf build ;;
    pr-checks.yml|gate.yml)               printf gate ;;
    ci-lane-impl.yml|ci-shared.yml)       printf shared ;;
    *)                                    printf '%s' "$base" ;;
  esac
}

# oc_wf_same <name-or-path-a> <name-or-path-b>
#   rc 0 when both name the SAME workflow in the same family (so the two
#   generations of one rename compare equal), rc 1 otherwise.
oc_wf_same() {
  [ "$(oc_wf_family "${1:-}")" = "$(oc_wf_family "${2:-}")" ]
}
