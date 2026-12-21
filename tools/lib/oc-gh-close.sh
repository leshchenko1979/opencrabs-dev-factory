#!/usr/bin/env bash
# tools/lib/oc-gh-close.sh — ONE implementation of "close an issue on a receipt"
# (triage.md §Autonomous closure: class (d) behavioural-smoke-landed and class (e)
# battery-verified-landed). The receipt KIND differs per class; the guards do not.
#
# SOURCED, never executed. Provides oc_close_on_receipt().
#
# WHY THIS IS A LIB (T-10, 2026-11-20): class (d) closure goes through ONE
# function so a second close path cannot drift from `oc-smoke --close`. The
# catch-up sweep that used to share this path was removed (factory #177);
# `oc-smoke --close` remains the caller. The lib never exits; rc policy stays
# with the caller.
#
# CONTRACT
#   oc_close_on_receipt <prog> <gh> <repo> <issue> <receipt-1> <receipt-2> [class-label]
#     prog        program name used in the stderr messages
#     gh          gh binary (selftests pass a stub, so never hardcode `gh`)
#     repo        owner/repo
#     issue       NUMERIC issue number; a slug is refused (rc 4) — gh cannot close
#                 a slug and resolving one would be a guess about which tracker
#     receipt-1   first receipt line, pre-formatted by the caller
#     receipt-2   second receipt line, pre-formatted by the caller
#     class-label which closure class the comment CLAIMS, default
#                 `class (d) behavioural-smoke-landed`. It is a parameter, not a
#                 constant, because the classes do not share a receipt kind: a
#                 `tools/**` fix closes on the harness battery (class (e),
#                 triage.md §Autonomous closure, HQ ruling 2026-11-20) and a
#                 comment asserting a behavioural smoke it never ran is a false
#                 receipt on a public tracker. Callers pass THEIR class; the
#                 default keeps `oc-smoke --close` byte-identical.
#
#   rc 0  closed by THIS call
#      1  already CLOSED — idempotent no-op, nothing written (guard 4)
#      2  tracker state unreadable — nothing attempted (guard 7)
#      3  close attempted and FAILED — nothing closed (guard 7)
#      4  issue is not numeric — nothing attempted
#
# The function NEVER exits and NEVER toggles the caller's shell options: the
# caller owns rc policy (guard 7 — a gh failure must not change a verdict that is
# already on disk). Every failure path writes NOTHING to the tracker.
#
# The comment is built with printf, never a heredoc: receipt text carries PROBE
# OUTPUT, and an unquoted heredoc would expand `$(...)`/backticks out of a probe
# that merely printed them. printf takes its arguments literally.
#
# Guard 7 is about the CALLER's exit code, but the messages still name it, because
# a caller that lets a failed close change its rc is the defect this records.

oc_close_on_receipt() {
  local prog="${1:-oc-close}" gh="${2:-gh}" repo="$3" issue="$4" r1="$5" r2="$6"
  local cls="${7:-class (d) behavioural-smoke-landed}"
  local state vrc comment out crc

  case "$issue" in
    ''|*[!0-9]*)
      printf "%s: NOTE --close skipped: '%s' is not a numeric ref, so there is no issue to close\n" \
        "$prog" "$issue" >&2
      return 4
      ;;
  esac

  # `|| { ... }` rather than set +e/set -e: a command in an OR-list is exempt from
  # `set -e` in the caller, so the caller's shell options are never touched.
  state="$("$gh" issue view "$issue" -R "$repo" --json state --jq .state 2>&1)" || {
    vrc=$?
    printf '%s: WARNING: --close skipped — cannot read state of %s#%s (gh rc=%s): %s\n' \
      "$prog" "$repo" "$issue" "$vrc" "$(printf '%s' "$state" | tr '\n' ' ')" >&2
    printf '%s:          the verdict row stands and the exit code is unchanged (guard 7);\n' "$prog" >&2
    printf '%s:          close %s#%s by hand once the tracker is reachable\n' "$prog" "$repo" "$issue" >&2
    return 2
  }
  state="$(printf '%s' "$state" | tr -d '[:space:]')"

  if [ "$state" = "CLOSED" ]; then
    # Idempotent (guard 4): a second close is noise on the tracker and a second
    # receipt on the record, so say it and stop.
    printf '%s: NOTE %s#%s is already CLOSED — no second close\n' "$prog" "$repo" "$issue" >&2
    return 1
  fi

  # The class (d) wording is kept VERBATIM, because that caller's comment is
  # already on hundreds of issues and a silent reword would look like a new
  # kind of closure. Only the newer classes use the generic head.
  local head
  if [ "$cls" = "class (d) behavioural-smoke-landed" ]; then
    head="Closed on behavioural receipt ($cls)."
  else
    head="Closed on receipt ($cls)."
  fi
  comment="$(printf '%s\n\n- %s\n- %s\n' "$head" "$r1" "$r2")"

  out="$("$gh" issue close "$issue" -R "$repo" --comment "$comment" 2>&1)" || {
    crc=$?
    printf '%s: WARNING: close of %s#%s failed (gh rc=%s): %s\n' \
      "$prog" "$repo" "$issue" "$crc" "$(printf '%s' "$out" | tr '\n' ' ')" >&2
    printf '%s:          the verdict row stands and the exit code is unchanged (guard 7)\n' "$prog" >&2
    return 3
  }

  printf '%s: closed %s#%s on the receipt (%s)\n' \
    "$prog" "$repo" "$issue" "$cls"
  return 0
}

# oc_resolve_close_board — WHICH tracker holds this issue number (#154).
#
# WHY. `oc-smoke --close` used to default its target to a CONSTANT
# (`leshchenko1979/opencrabs`, the fork). A number is not a board: 121 issue
# numbers are held by BOTH live trackers (measured 2026-11-22), so a factory
# issue #68 and the fork's #68 are different subjects sharing one integer. A
# close aimed by a baked-in default therefore lands on whichever board the
# author happened to be thinking about — and when that board's #68 is a closed
# telegram fix, the close either re-closes an unrelated issue or silently
# targets the wrong tracker entirely.
#
# The rule this replaces a constant with: a board is RESOLVED from the tracker,
# never assumed. Ladder, highest first:
#
#   1. explicit --close-repo                 -> source=flag
#   2. $OC_SMOKE_CLOSE_REPO                  -> source=env
#   3. probe the live trackers, keep the ones that HOLD the number:
#        exactly one OPEN                    -> source=probe
#        one OPEN + the other CLOSED         -> source=probe (the live one)
#        two or more OPEN                    -> AMBIGUOUS, refuse (rc 5)
#        none OPEN, some CLOSED              -> already closed, nothing owed
#                                               (rc 1: caller treats as no-op)
#        none holds it                       -> ABSENT, refuse (rc 6)
#        probe unreadable                    -> refuse (rc 2)
#
# A CLOSED copy of the number is never a close target: it is the SHADOW that
# makes the wrong close look plausible. Where the only holders are closed there
# is nothing to close, which is a no-op rather than an error.
#
# CONTRACT
#   oc_resolve_close_board <prog> <gh> <issue> [explicit] [boards...]
#     prints "<owner/repo>\t<source>" on rc 0
#     rc 0 resolved | 1 all holders already CLOSED | 2 probe unreadable
#     5 ambiguous (2+ OPEN) | 6 absent from every board | 4 non-numeric
#   NEVER exits; every refusal writes NOTHING to any tracker.
oc_resolve_close_board() {
  local prog="${1:-oc-close}" gh="${2:-gh}" issue="$3" explicit="${4:-}"
  shift 4 2>/dev/null || shift $#
  local boards=("$@") open_slugs=() closed_slugs=() b st any=0
  local _pf _prc _perr _plc

  case "$issue" in
    ''|*[!0-9]*)
      printf "%s: NOTE close-board unresolved: '%s' is not a numeric ref\n" "$prog" "$issue" >&2
      return 4 ;;
  esac

  # 1/2. A NAMED board wins. It is not verified here — naming a board is the
  # caller's assertion, and oc_close_on_receipt already fails closed on an
  # unreadable state, so a wrong name cannot close anything blind.
  if [ -n "$explicit" ]; then
    printf '%s\tflag\n' "$explicit"; return 0
  fi
  if [ -n "${OC_SMOKE_CLOSE_REPO:-}" ]; then
    printf '%s\tenv\n' "$OC_SMOKE_CLOSE_REPO"; return 0
  fi

  [ "${#boards[@]}" -gt 0 ] || boards=(leshchenko1979/opencrabs leshchenko1979/opencrabs-dev-factory)

  # 3. Probe. State is the discriminator, and it is the ONLY fact a tracker
  # gives us that separates a shadow from a subject.
  #
  # #417: `gh issue view <n> -R <repo>` exits 1 BOTH when the board does not
  # hold the number AND when the repo is unreadable. An rc-only test therefore
  # cannot separate "not held on this board" — the ORDINARY case, since under
  # issue routing every factory issue lives on the fork only — from a broken
  # tracker, and the old `2>/dev/null` discarded the ONE discriminator there is:
  #   not held      -> rc 1, stdout EMPTY, stderr "Could not resolve to an issue
  #                    or pull request with the number of N. (repository.issue)"
  #   unreadable    -> rc 1, stdout EMPTY, stderr "Could not resolve to a
  #                    Repository with the name '...'. (repository)"
  # Measured live on both shapes 2026-12-21. Only the first is "this board does
  # not hold it": continue the loop so the OTHER board's answer decides the
  # verdict. Every other rc-non-zero text is a tracker failure and stays
  # fail-closed (guard 7), because turning an unreadable repo into a silent
  # "not held" is exactly how a wrong board gets closed.
  for b in "${boards[@]}"; do
    _pf="$(mktemp "${TMPDIR:-/tmp}/oc-close-board-probe.XXXXXX" 2>/dev/null)" || _pf=""
    _perr=""
    if [ -n "$_pf" ]; then
      # `if` (not `||`) so the caller's `set -e` can never fire on a failed
      # view: only the rc decides, and it is read from $? inside the else.
      if st="$("$gh" issue view "$issue" -R "$b" --json state --jq .state 2>"$_pf")"; then
        _prc=0
      else
        _prc=$?; _perr="$(cat "$_pf" 2>/dev/null || true)"; st=""
      fi
      rm -f "$_pf" 2>/dev/null || true
    else
      # No writable temp dir: take the combined stream and keep the state line
      # only when the view SUCCEEDED (a failed view prints no state at all, so
      # _prc still decides which of the two shapes this is).
      if st="$("$gh" issue view "$issue" -R "$b" --json state --jq .state 2>&1)"; then
        _prc=0; st="$(printf '%s\n' "$st" | tail -n 1)"
      else
        _prc=$?; _perr="$st"; st=""
      fi
    fi
    if [ "$_prc" -ne 0 ]; then
      _plc="$(printf '%s' "$_perr" | tr 'A-Z' 'a-z')"
      case "$_plc" in
        *"could not resolve to an issue or pull request"*)
          continue ;;  # this board does not hold #N — not a failure; ask the next one
      esac
      printf '%s: WARNING: close-board unresolved — cannot read %s#%s; no close attempted (guard 7)\n' \
        "$prog" "$b" "$issue" >&2
      return 2
    fi
    st="$(printf '%s' "$st" | tr -d '[:space:]')"
    case "$st" in
      OPEN)   open_slugs+=("$b");   any=1 ;;
      CLOSED) closed_slugs+=("$b"); any=1 ;;
      '')     ;;  # not on this board
      *)      ;;  # unknown state reads as not-held; never as closable
    esac
  done

  if [ "${#open_slugs[@]}" -eq 1 ]; then
    printf '%s\tprobe\n' "${open_slugs[0]}"; return 0
  fi
  if [ "${#open_slugs[@]}" -gt 1 ]; then
    printf '%s: NOTE close-board AMBIGUOUS — #%s is OPEN on %s; refusing to guess which one this smoke belongs to.\n' \
      "$prog" "$issue" "$(printf '%s ' "${open_slugs[@]}" | sed 's/ $//')" >&2
    printf '%s:      pass --close-repo <owner/repo> (or set OC_SMOKE_CLOSE_REPO) to name the board.\n' "$prog" >&2
    return 5
  fi
  if [ "${#closed_slugs[@]}" -gt 0 ]; then
    printf '%s: NOTE close-board #%s is already CLOSED on %s — nothing owed\n' \
      "$prog" "$issue" "$(printf '%s ' "${closed_slugs[@]}" | sed 's/ $//')" >&2
    return 1
  fi
  if [ "$any" -eq 0 ]; then
    printf '%s: NOTE close-board ABSENT — no checked tracker holds #%s; no close attempted\n' \
      "$prog" "$issue" >&2
    return 6
  fi
  return 6
}
