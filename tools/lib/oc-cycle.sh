# =============================================================================
# lib/oc-cycle.sh — the publish leg's `fork-cycle` BUMP predicate, ONE home
# (factory #465).
# =============================================================================
# A successful publish commits a new `fork-cycle` (the counter that keeps
# `fork_version` monotonic across a landing; see
# reports/ship-task15-fork-version-decision.md). That commit lands on the trunk
# like any other, and it is machine-written, not lane work: the publish leg
# derives its `Session-Id` trailer from the sha being published
# (tools/lib/oc-deploy-lib.sh `_publish_session_id`), so the bump carries a
# real lane's uuid for work that lane never did.
#
# THREE readers must agree that such a commit is not work:
#   * oc-ship-discover  — must not arm a chain for it (a chain would build an
#     identical binary, publish, bump again, arm the next: the treadmill);
#   * oc-ship-watch     — must not arm a chain for a delta made only of bumps,
#     and not print an `action=arm` line for it;
#   * oc-fanout         — must not notify a lane for it (factory #465: a lane
#     woken for the publish's own counter bump, indistinguishable from "your
#     feature is live").
#
# THE PREDICATE USED TO LIVE ONLY IN oc-ship-discover (`shipchain_cycle_only`)
# and was PORTED to oc-ship-watch (`ship_watch_cycle_only` + its delta form)
# rather than re-described. oc-fanout had NO reference to `fork-cycle` at all,
# which is #465. Three copies is how a predicate drifts, so both former copies
# are now thin wrappers over the ONE implementation below, and each file keeps
# its own wrapper name so its selftest arms keep reading the same symbol.
#
# SKIP ONLY ON A POSITIVE, COMPLETE READING: the diff is non-empty, EVERY path
# in it is `fork-cycle`, and the content at that sha is a bare integer. ANY
# doubt returns 1 and the commit counts as REAL WORK. That direction is
# deliberate — an unreadable diff means git is broken, not that the commit is
# disposable, and a silently dropped commit is far worse than the loop this
# prevents: the loop is loud on every tick, a dropped commit is invisible
# forever.
# =============================================================================

# oc_cycle_only <repo> <sha> -- 0 = a publish-leg fork-cycle bump and nothing
# else. <repo> is the checkout the commit lives in; a caller that has already
# resolved its own repo passes it (oc-ship-watch's OC_WATCH_FORK_REPO seam stays
# in its wrapper). Returns 1 on any doubt.
oc_cycle_only() { # <repo> <sha> -- 0 = a cycle bump and nothing else
  local repo="${1:-}" s="${2:-}" paths p content
  case "$s" in ''|'-') return 1 ;; esac
  [ -n "$repo" ] || return 1
  git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || return 1
  paths="$(git -C "$repo" diff-tree --no-commit-id --name-only -r "$s" 2>/dev/null)" || return 1
  [ -n "$paths" ] || return 1                  # empty or unreadable diff: real work
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    [ "$p" = "fork-cycle" ] || return 1        # any other path: real work
  done <<OC_CYCLE_PATHS
$paths
OC_CYCLE_PATHS
  content="$(git -C "$repo" show "$s:fork-cycle" 2>/dev/null)" || return 1
  case "$content" in ''|*[!0-9]*) return 1 ;; esac   # not a bare integer: real work
  return 0
}

# oc_cycle_only_range <repo> <dep> <tip> -- 0 = EVERY commit in dep..tip is a
# cycle bump, so there is nothing to ship. (The sibling delta form, ONE home:
# oc-ship-watch's `ship_watch_delta_cycle_only` delegates here.)
#
# WHY THE WHOLE RANGE AND NOT JUST THE TIP. The arm dispatches ONE chain for the
# TIP, so a tip-only check would be the smaller change -- and it would be wrong
# in the one direction that matters: a real commit sitting BELOW an unshipped
# bump would be skipped with the bump and vanish from the manifest forever. This
# walks `dep..tip` and answers 0 only when the range is non-empty and EVERY
# commit in it is cycle-only. Anything else -- a real commit anywhere in the
# range, an unreadable rev-list, an empty range -- returns 1. Fail toward
# acting, always.
oc_cycle_only_range() { # <repo> <dep> <tip> -- 0 = cycle bumps only
  local repo="${1:-}" dep="${2:-}" tip="${3:-}" shas s n=0
  case "$dep" in ''|'-') return 1 ;; esac
  [ "${#tip}" -eq 40 ] || return 1
  [ -n "$repo" ] || return 1
  git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || return 1
  shas="$(git -C "$repo" rev-list "${dep}..${tip}" 2>/dev/null)" || return 1
  [ -n "$shas" ] || return 1
  while IFS= read -r s; do
    [ -n "$s" ] || continue
    n=$((n + 1))
    oc_cycle_only "$repo" "$s" || return 1
  done <<OC_CYCLE_SHAS
$shas
OC_CYCLE_SHAS
  [ "$n" -gt 0 ] || return 1
  return 0
}
