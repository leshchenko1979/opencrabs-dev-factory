# Obsolete-tool audit after the shipping-process change — 2026-12-03

**Question (owner, 2026-12-03):** *"Now that we have changed our shipping process, what tools
became obsolete? We need to remove them so that the editors don't use them by chance."*

**Answer: none of the ship-chain tools is obsolete. Not one file is deletable.** The
change retired a *permission*, not a program. `oc-build`, `oc-swap`, `oc-status`,
`oc-fanout`, `oc-verify-*`, `oc-features` and `oc-seal` are all still executed — by
`oc-ship`, `oc-status` and the crons. Deleting any of them breaks the shipper.

What the change DID make obsolete is **documentation that routes an editor to them**. That
is the real hazard, because nothing in the tools stops a non-shipper from invoking them.

---

## 1. Instrument

Four independent reads, because each answers a different question and none answers all:

| Read | Question | Result |
|---|---|---|
| `grep` for invocation sites across `tools/` | does anything still CALL it? | every ship tool has ≥1 live caller |
| `oc-lint-laws` (repo's own law linter) | does a doc name a verb/flag its tool lacks? | 0 verb findings; 8 FILE-OVERSIZE + 2 DIRECT-LEDGER-READ |
| RC-CONTRACT ↔ disk diff | is a documented tool missing, or an undocumented one present? | **0 missing**; 2 undocumented (`oc-post-receipts`, `oc-roster-selftest`) |
| enabled-cron prompts (DB, read-only) | is it WIRED to a schedule? | 5 tools named: `oc-ledger`, `oc-fanout`, `oc-ship-discover`, `oc-ship-watch`, `oc-verify-tools-live` |

`oc-verify-tools-live` was read and rejected as the instrument for this question: it compares
live bytes against `origin/main` (drift), not registry against reality (obsolescence).

## 2. The call graph — why nothing is dead

Measured by reading each tool's non-comment references:

| Tool | Invoked by | Verdict |
|---|---|---|
| `oc-build` | `oc-ship:765` (`BUILD_BIN`), `oc-seal:221` (`oc-build features`), cron chain | LIVE — a chain leg |
| `oc-status` | `oc-ship:766` (`STATUS_BIN`), LEG5 poll | LIVE — a chain leg |
| `oc-swap` | **`oc-status:753`** launches it (`systemd-run … swap-execute`) | LIVE — a chain leg |
| `oc-fanout` | `oc-swap:1156` (`oc_deploy_load_funcs`), `oc-ship`, cron `ship-watch-chain-probe` | LIVE |
| `oc-features` | `oc-build features`, `tools/lib/oc-deploy-lib.sh:245` (`CARRIER_TOOL_PATH`) | LIVE — internal helper |
| `oc-verify-artifact` | `oc-ship:773` (`VERIFY_ARTIFACT_BIN`) | LIVE |
| `oc-verify-job` | `oc-ship:772` (`VERIFY_JOB_BIN`) | LIVE |
| `oc-verify-order` | `oc-build` post-push ORDER validator | LIVE |
| `oc-seal` | `tools/lib/oc-deploy-lib.sh:91` (`SEAL`) | LIVE |
| `oc-audit-ship` | `oc-ledger:8722` | LIVE |
| `oc-ship-watch` / `oc-ship-discover` | cron `ship-watch-chain-probe` every 15 min | LIVE |
| `oc-post-receipts` | `tools/archive/` only, `RC-CONTRACT` row, own test | **candidate**: no live caller |
| `oc-roster-selftest` | `tools/state/oc-roster` only | LIVE (a selftest companion) |

**The `oc-ship` zero-hit trap.** `grep oc-swap tools/ship/oc-ship` returns **0** non-comment
hits, which reads as "the shipper never swaps". It is wrong: `oc-ship` runs the swap through
`oc-status poll --execute`, and `oc-status:753` is the `systemd-run` that launches
`oc-swap swap-execute`. A one-level call-graph read reports a live leg as dead. Anyone
deleting on that reading would break the swap.

## 3. What IS obsolete — the docs, and only the docs

The pre-carve-out doctrine said the four fragments were "the lane entry points". Three docs
still carried a version of it. Fixed in this change:

| File | Was | Now |
|---|---|---|
| `environment.md:123` | "ff-merged into fork `main` (editor Phase 5 `oc-ship`)" | the editor lands (`git push origin <sha>:main`); the editor never invokes `oc-ship` |
| `harvest.md:235` | BUILD TRIGGERS = "`oc-build ship` or owner word" | the SHIPPER's `oc-ship --from-main`, or owner word; no editor dispatches a build |
| `SKILL.md:179` | FEATURE-PRESENCE "Who: `oc-swap` swap path" | "nobody in this factory: the SHIPPER's `oc-ship --from-main` runs it" |

Already correct, verified rather than assumed: `editor.md:150` (oc-ship marked "THE SHIPPER's
verb, not yours"), `editor.md:290` ("an editor that arms a chain … has taken work it does not
own"), `shipper.md:59` (the one verb), `reference-tools.md:15,60`,
`reference-ship-traps.md:51,82` (landed earlier today, `910c26bfe`).

## 4. The residual hazard, stated plainly

**No tool enforces the role boundary.** `grep` for `OC_ROLE|OWNERSHIP|refuse` across
`tools/ship` finds only argument and verdict guards — there is no "am I the shipper?"
check, and `CHANGELOG` v0.4.365 records that the retired-verb guard was *removed*.

So an editor that runs `oc-build ship --sha X` will get a carrier build. The protection is
entirely documentary. That is a deliberate design (the tools stay composable and the shipper
calls them), but it means **deleting docs is the only lever this factory has**, and it also
means a doc fix is not a guarantee.

If the owner wants a hard stop, the option is a role assertion at the head of the four
fragment tools (refuse unless `oc-ledger roster --live --role shipper` names the caller).
That is a behaviour change to live chain code and needs its own decision — not taken here.

## 5. Undocumented tools found (not obsolete, but unregistered)

`oc-post-receipts` and `oc-roster-selftest` exist on disk with no `RC-CONTRACT.md` row.
`oc-post-receipts` also has no live caller. Reported, not deleted — removal is a decision,
and the file may be a deliberate archived instrument (`tools/archive/` is its only home).

## 6. Deletions made

**None.** Verified against the call graph above: every ship tool has at least one live
executor, and the two it does not have a caller for are not this change's to remove.
