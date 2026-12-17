#!/usr/bin/env bash
# =============================================================================
# lib/oc-workflow-compat.sh — the fork CI RENAME, resolved in ONE place
#                                (factory #411, TOOLSMITH step 1: compat)
# =============================================================================
# The fork's workflows are being renamed (editore lane, factory #411):
#
#   .github/workflows/quick-build-linux.yml -> ship-linux.yml
#   .github/workflows/pr-checks.yml         -> gate.yml
#   .github/workflows/ci-lane-impl.yml      -> ci-shared.yml
#
# and the JOB DISPLAY NAMES change with them (ORDER gates -> Order gates,
# "PR-lane gates (...)" -> "Gate (...)", "PR-lane nextest (blocking verdict)"
# -> "Rust tests (blocking verdict)"; the job ID `pr-gates-nextest` becomes
# `rust-tests`). Channel prefixes stay: `gate / `, `ship / `, `prchecks-`.
#
# ORDER IS MANDATORY (issue #411): this compat lands BEFORE the fork rename, so
# every reader must keep working with ONLY the old names present AND switch to
# the new names the moment they appear. Two primitives, ONE home for each:
#
#   oc_wf_resolve <gh> <repo> <ref> <old> <new>   which FILE NAME to use NOW
#   oc_wf_family  <name-or-path>                  which FAMILY a name belongs to
#
# WHY THE LISTING, NOT A DIRECT READ OF THE NEW FILE. "the new name is
# preferred, the old one is still accepted" must be a MEASURED preference, not
# a guess: a fenced read of `ship-linux.yml` cannot tell "renamed" from "wrong
# ref" from "rate limit", and a same-bytes stub answers ANY contents path, so a
# direct read would make every fixture in the fleet believe the rename had
# already happened. The directory LISTING names what is actually there, so the
# answer is decidable, and any unreadable/absent/odd listing falls back to the
# OLD name — the pre-rename truth.
#
#   oc_wf_family collapses BOTH generations onto one token, for the sites that
#   ask "is this the carrier build workflow?" about a run's own `path` field.
#   Those sites must accept a run of EITHER file: the rename is a rename, not a
#   different workflow, and the gate must not silently stop adopting the runs
#   it used to adopt the day the file moves.
#
# `ci-shared.yml` and the job-name display changes need no resolver: the
# callee follow in oc-gate was DELETED (issue #5) and oc_job_sha /
# oc_decode_job_sha_any read the "(...)" embed, which carries no display text.
# oc-audit-ship's ORDER-gates exclusion is the ONE place that tested a display
# literal, and it is case-INSENSITIVE since #411.
# =============================================================================

# oc_wf_resolve <gh-bin> <repo> <ref> <old-name> <new-name>
#   -> the workflow FILE NAME to use, now, on stdout (always one token, rc 0).
#
# The listing is VALIDATED, not pattern-matched: a JSON array whose elements
# carry a `name` key. A fixture that answers every contents path with the yml
# body it serves (five of the fleet's stubs do) is therefore NOT read as "the
# new name is there" — it is not a listing, and an unreadable instrument must
# answer the state that is true when nothing can be measured, which is the
# pre-rename one. jq absent is the same case.
#
# `ref` is optional: empty means the repo's DEFAULT branch (what `gh run list
# --workflow <file>` resolves a bare file name against). A caller pinned to a
# specific branch passes it and gets that branch's answer.
oc_wf_resolve() {
  local gh="${1:-gh}" repo="${2:-}" ref="${3:-}" old="${4:-}" new="${5:-}"
  [ -n "$old" ] || return 0
  [ -n "$new" ] || { printf '%s' "$old"; return 0; }
  [ -n "$repo" ] || { printf '%s' "$old"; return 0; }
  command -v jq >/dev/null 2>&1 || { printf '%s' "$old"; return 0; }
  local url="repos/$repo/contents/.github/workflows"
  if [ -n "$ref" ]; then url="$url?ref=$ref"; fi
  local list=""
  list="$("$gh" api "$url" 2>/dev/null || true)"
  [ -n "$list" ] || { printf '%s' "$old"; return 0; }
  printf '%s' "$list" | jq -e 'type == "array" and all(.[]; (type == "object") and has("name"))' >/dev/null 2>&1 \
    || { printf '%s' "$old"; return 0; }
  if printf '%s' "$list" | jq -e --arg n "$new" 'any(.[]; .name == $n)' >/dev/null 2>&1; then
    printf '%s' "$new"
  else
    printf '%s' "$old"
  fi
}

# oc_wf_family <name-or-path> -> family token (always one token, rc 0)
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
