#!/usr/bin/env bash
# =============================================================================
# lib/oc-harness.sh — the ONE assertion pair shared by the negctl-* guards
# (factory #419, option C).
#
# WHY THIS FILE EXISTS
#   17 standalone mutation guards under tools/tests/ each carried their own copy
#   of the same two-line assertion pair:
#
#     ok()  { echo "  ok   - $1"; }
#     bad() { echo "  FAIL - $1"; fails=$((fails + 1)); }
#
#   The pair was byte-identical in 16 of the 17 files (sha256 over the two
#   definition lines = c67cff6d7ae495b3... measured 2026-12-21 at 604e692bf).
#   A guard family that re-declares its scaffold in every member cannot be
#   fixed in one place: a change to the output shape or the counter would have
#   to land 16 times, and the copy someone forgot would print a different
#   `FAIL` line against the predicates each guard's own tail reads.
#
# WHAT IS PRESERVED, EXACTLY
#   The two definitions below are BYTE-IDENTICAL to the copies they replace.
#   The stdout text, the counter variable name (`fails`), its increment and the
#   exit-code handling at each guard's tail are unchanged — this file moves the
#   definitions; it does not redesign them. The guards' output is the contract.
#
# THE COUNTER LIVES IN THE CALLER, NOT HERE
#   `bad()` increments `fails` in the CALLER's scope, which is where every guard
#   sets `fails=0` and where its tail tests `[ "$fails" -eq 0 ]` or prints
#   `MUTATION GUARD FAILED (failures=$fails)`. Sourcing this file is therefore
#   INERT: it defines two functions, prints nothing, sets no variable, changes
#   no shell option and does not touch the cwd.
#
# HOW A GUARD SOURCES IT — BASH_SOURCE, NEVER $0 AND NEVER A FIXED PATH
#   The negctl-* guards cd into mktemp trees and are invoked from any cwd, so a
#   path relative to the cwd (or baked to the live skill dir) would resolve
#   against the wrong tree. Each guard sources it relative to its OWN file:
#
#     . "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/oc-harness.sh" \
#       || { echo "cannot source lib/oc-harness.sh" >&2; exit 2; }
#
#   The `cd` runs in a command-substitution subshell, so the guard's own cwd is
#   unchanged. The guard sets `fails=0` before (or after) sourcing; the lib
#   never resets it, so a guard that wants a zero start still owns that line.
#
# DELIBERATE EXCEPTIONS (named, not forced to uniformity)
#   * negctl-36-mutation-guard.sh prints `  !! ` and counts `FAILS`, and it
#     already defines a `fails()` grep filter of its own — a different shape,
#     left as it is so its output does not change.
#   * negctl-307-anchored-fence.sh carries neither ok() nor bad() (its check
#     helper runs in the embedded python heredoc).
#   The three P/F-convention tools (oc-branch-sweep, oc-pr-fault-scope,
#   oc-drift-check) use a different counting convention throughout and are out
#   of scope here.
#
# The shape is pinned by tools/tests/pytest/harness/test_negctl_harness_lib.py:
# no negctl-* guard may re-declare the pair, with a planted positive control.
# =============================================================================

# ok <message> — a passing assertion line.
ok()  { echo "  ok   - $1"; }

# bad <message> — a failing assertion line; counts on the caller's `fails`.
bad() { echo "  FAIL - $1"; fails=$((fails + 1)); }
