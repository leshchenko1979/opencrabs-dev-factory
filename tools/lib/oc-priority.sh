#!/usr/bin/env bash
# oc-priority.sh — the ONE definition of `oc_priority_apply` (#77, extracted #284).
#
# WHY THIS FILE EXISTS
#   `tools/lib/oc-deploy-lib.sh` and `tools/ship/oc-ship` each carried a 29-line
#   copy of this function. The bodies were byte-identical except for the warning
#   prefix — the lib interpolated `$OC_DEPLOY_PROG`, the chain hardcoded
#   `"oc-ship"`. Five `printf` lines differed; zero logic did. So a change to the
#   renice/ionice fallback ladder had to be made twice, and the copy had no test
#   that would notice the second site going stale.
#
#   The alternative — having `oc-ship` source `lib/oc-deploy-lib.sh` — was
#   REJECTED (issue #284 says verify this first, and it does not hold): that lib
#   runs a large top-level config surface at source time (STATE_DIR, the ledger
#   resolution, kill files, swap targets, the journal dir, plus three conditional
#   library probes that source oc-embed.sh / oc-notify.sh / oc-sessions.sh and set
#   _OC_*_MISSING flags). `oc-ship` is a chain, not a deploy stage: it may not
#   inherit a STATE_DIR, a LEDGER or a probe result it never asked for. A lib
#   with side effects cannot be sourced for one function.
#
#   So the function moved here, into a file whose ONLY content is this function
#   and the prefix default below. Sourcing it defines a function and reads one
#   variable; it sets no state and runs no verb.
#
# THE PREFIX IS PER-CALLER, NOT BAKED IN
#   The warning text names the tool that emitted it, and each caller must keep
#   printing its OWN name — that is the one thing the two copies got right, and
#   merging it into a single literal would trade a drift for a lie. A sourcing
#   tool therefore sets `OC_PRIORITY_PROG` before (or immediately after) the
#   source. The default chain is deliberate:
#
#     OC_PRIORITY_PROG  -> the caller's explicit choice (oc-ship sets it)
#     OC_DEPLOY_PROG    -> what the deploy lib already publishes for its stages
#     basename "$0"     -> the historical default, for any other caller
#
#   `oc-deploy-lib.sh` sets nothing new: it already exports OC_DEPLOY_PROG, so
#   its four stage tools keep printing `oc-build:` / `oc-swap:` / `oc-fanout:` /
#   `oc-status:` exactly as before.
#
# BEHAVIOUR IS UNCHANGED (#77 contract)
#   A failed renice/ionice is a WARNING and never a die — refusing to ship
#   because we could not lower our own priority would trade a scheduling nicety
#   for an outage. What the class actually APPLIED is re-read from the kernel and
#   carried in the journal row, so a run can be classified afterwards rather than
#   inferred from the flag someone typed.

# The prefix, resolved once at source time so a caller may set either name in
# either order. `${VAR:-...}` is safe under `set -u`.
OC_PRIORITY_PROG="${OC_PRIORITY_PROG:-${OC_DEPLOY_PROG:-$(basename "${0:-oc-priority}")}}"

oc_priority_apply() {  # $1 = low|normal ; sets PRIORITY_NICE/PRIORITY_IOPRIO/PRIORITY_APPLIED
  local want="$1" a=""
  PRIORITY_APPLIED="none"
  PRIORITY_NICE="$(ps -o nice= -p $$ 2>/dev/null | tr -d ' ')"
  PRIORITY_IOPRIO="$(ionice -p $$ 2>/dev/null || true)"
  if [ "$want" = "low" ]; then
    if command -v renice >/dev/null 2>&1; then
      if renice -n 19 -p $$ >/dev/null 2>&1; then
        a="renice"
      else
        printf '%s\n' "$OC_PRIORITY_PROG: WARNING: renice -n 19 failed -- running at nice ${PRIORITY_NICE:-?} (#77)" >&2
      fi
    else
      printf '%s\n' "$OC_PRIORITY_PROG: WARNING: no renice -- running at nice ${PRIORITY_NICE:-?} (#77)" >&2
    fi
    if command -v ionice >/dev/null 2>&1; then
      if ionice -c3 -p $$ >/dev/null 2>&1; then
        a="${a:+$a+}ionice"
      else
        printf '%s\n' "$OC_PRIORITY_PROG: WARNING: ionice -c3 failed -- I/O priority unchanged (#77)" >&2
      fi
    else
      printf '%s\n' "$OC_PRIORITY_PROG: WARNING: no ionice -- I/O priority unchanged (#77)" >&2
    fi
    PRIORITY_APPLIED="${a:-none}"
    PRIORITY_NICE="$(ps -o nice= -p $$ 2>/dev/null | tr -d ' ')"
    PRIORITY_IOPRIO="$(ionice -p $$ 2>/dev/null || true)"
  fi
}
