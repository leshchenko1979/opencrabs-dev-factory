# REFERENCE — the ship chain's trap stack

**Owns:** the `oc-ship` / `oc-build` failure-mode and rc register, the exit-code actions, the conflict-quality gate, the pre-LEG3 ancestor re-check, the docs-only LEG1 skip, post-rewrite swap recovery, carrier coalescence, the features-compat gate and the abort levers.

**Load when:** you are the SHIPPER reconciling a chain, or an EDITOR reading a red that came back to you. It is REFERENCE, not role procedure — `editor.md` and `shipper.md` are the procedures.

> **Not in any role's mandatory reload set** — each role's reload set is declared once, in `reference-fleet-reload.md`. Load this on demand.

## The chain, as reference — the SHIPPER invokes it, the editor never does

`oc-ship` executes the entire 5→swapped stretch mechanically, and it is the SHIPPER that invokes it (`oc-ship --from-main <sha>`, entering at LEG4):
1. **Leg 1 (CI Gate) — NOT RUN on the shipper's path.** `oc-ship --from-main` skips LEG1–LEG3 as a unit: the branch gate already fired on the push and its verdict was the landing precondition. The dispatch shape survives only for a lane calling `oc-gate` directly, watching `pr-checks.yml` on your branch (job triad: glossary **CI gate**; the `cargo test --all-features` leg was DELETED 2026-11-20 — nextest is the verdict). ⚠️ **The chain's DEFAULT gate is FAST, and FAST is NOT the CI-gate leg of the 4-Leg Smoke Rubric** (finding `127429e6`, cycle `20260919-c21`): `oc-ship` passes `--fast` to `oc-gate` unless `--full`/`--no-fast` is given, and `--fast` runs **fmt + clippy only, tests skipped**. A FAST run marks its `pr-gates` job name `… — FAST` and **skips `pr-gates-nextest` outright** (job condition `!inputs.fast`), so citing it as CI-gate evidence leaves the smoke receipt with **no test-leg evidence** — the leg the "presence and bookkeeping legs are never a smoke PASS" law protects. Pass `--full`, or dispatch `oc-gate` without `--fast`. **Exception — a pure-docs commit SKIPS this leg**: ruling, definition, tool-DERIVED `include_str!` exclusion set and recording law are all `§Docs-Only LEG1 Gate Skip` (this file). A skip is **SKIPPED**, never a passed gate — never cite it as GREEN.

**§Role gate — who may arm a chain.** The EDITOR/SHIPPER split (`SKILL.md`, `39f16724b`) is
mechanical: `oc-verify-order`'s **fifth gate**, after SIGNATURE, requires the `Session-Id` trailer's
ledger role to be `shipper`, else `rc 6 ROLE-NOT-SHIPPER` naming the resolved role. Any other role
arming a chain is an ORDER-gate violation, not a preference — the split routes shipping to 1 of 73
enrolled workers and leaves the other 72 able to run it silently. Override:
`OC_SHIP_ROLE_OVERRIDE=<role>`, journalled like `OC_SHIPCHAIN_NO_DOCS_SKIP`.
2. **Leg 2 (Issue Log) — SKIPPED on the shipper's path** (`--from-main` skips LEG1–LEG3 as a unit). On a branch-chain call, `--issue <N>` posts the per-commit implementation comment via `oc-issue-log`.
3. **Leg 3 (Fast-Forward Merge) — SKIPPED on the shipper's path**, because the sha is already on `main`. On a branch-chain call it fetches fork `main`, verifies fast-forwardability and pushes `<branch>:main`. Its `--ff-only` refusal is the designed signal for a lane to rebase. **No landing lock** (`acquire_ship_lock` deleted 2026-12-12, zero callers).
4. **Leg 4 (Carrier Ship) — ADOPTS, does not dispatch.** The landing already fired a push-triggered carrier run (`quick-build-linux.yml`, `on: push: branches: [main]`); LEG4 looks it up by `head_sha` and adopts it, passing the id onward. It dispatches `oc-build ship --sha <sha> --execute` **only when no run exists for that sha**, and a run already at terminal RED is a refusal (`oc-build` rc 6 CARRIER-RED), never a second dispatch — a fresh dispatch onto a live ref cancels the run the chain waits for. Truth: `adoptable_push_run_for_sha` in `oc-build`.
5. **Leg 5 (Swap & Seal):** Bounded-polls carrier execution (`oc-status poll --execute --wait <sec>`) until the binary is live and swapped. Ship-wait default **2700 s** (`OC_SHIPCHAIN_SHIP_WAIT`). A shorter budget mislabels a still-building run as **SHIP-WAIT-TIMEOUT — `rc 8`, not `rc 6`**: rc 8 means the run is still BUILDING and must NOT be dispatched again, while rc 6 is a poll verdict on a run already terminal. After the swap, state-repo housekeeping runs in the background at idle I/O priority (`ionice -c3 nice -n 19`) — never awaited, deduped while one runs, no cron or timer, and a failed gc does not fail the ship (factory #177; byte-aware trigger since #149).

**Carrier Coalescence & Ancestry Matching (v0.4.148):** no lane serializes on a
carrier lock before dispatch — descendant builds are accepted via ancestry matching, host swaps
stay serialized and monotonic via `host-swap.lock`. Full law: `§Carrier Concurrency & Coalescence Law` (this file).

There is NO legitimate manual exit point between gate verdict and swap. The #134 orphan class (stopping at GREEN without swapping) is structurally closed.

### Failure Modes, Tool Automations & Agent Recovery Protocol (v0.4.145)

When shipping features the chain may fail at any leg. **First rule: an rc number means nothing without the TOOL that emitted it** — name the tool before the code (the `oc-ship` rc 6 INFRA / `oc-build` rc 6 CARRIER-RED split is canonical at `shipper.md` §Duty S2). The register is `tools/docs/RC-CONTRACT.md`, one row per tool.

Failures and interruptions follow the mechanical automation vs. manual resolution contract below. **The "who acts" column is the boundary: a RED that needs CODE is the editor's; everything else in this table is the SHIPPER's, because the chain is its chain.** An editor reading this file is reading it to understand the hand-back it just received — not to drive the chain.

| Failure Mode | Return Code / Signal | What is Mechanical (Automated by Tool) | Who acts, and what they do | Tool Output & Communication |
|---|---|---|---|---|
| **1. Non-Fast-Forward Push** | `rc=5` — **any** NON-FF, clean *or* conflicted | **Mechanical only on `oc-build`'s own push path** (cause (c) below, v0.4.145): it auto-fetches `origin/main`, rebases, audits with `oc-rebase-safety audit`, retries the push in 3s. **`oc-ship` does NOT rebase** — LEG3 is a bare `git merge --ff-only` that dies `rc 5` **unconditionally** on any non-FF, so LEG4 (and the auto-rebase) is never reached. | **The EDITOR** — the landing is its own beat (`tools/ship/oc-land --sha <sha> --run <gate-run>`): it rebases the gated tip onto fork main in a detached temp worktree and lands on the carried branch-gate verdict. `oc-land` proves per-commit patch-identity before a plain push, so `TRUNK-MOVED` (rc 5) is re-run with no gate burned, and an `AUDIT-LOSS` / `REBASE-CONFLICT` / `VERDICT-NOT-GREEN` refusal is fixed, re-gated ONCE, re-run. NOT the shipper's: `--from-main` skips LEG3, so a NON-FF can never come back to it. A **semantic conflict** needs hand adjudication. | `NON-FF: rebase <branch> onto fork main (oc-rebase-safety) and re-run` (chain) OR `REBASE_CLEAN` / `REBASE_CONFLICT` (**only** on `oc-build`'s push path). Register: `tools/docs/RC-CONTRACT.md`. |
| **2. Carrier Compilation Failure** | `rc=4` (`CARRIER-RED`) — **`oc-build`'s code, not `oc-ship`'s** | **Auto-log extraction**: runs `gh run view <id> --log-failed`, parses `error[E...]` and rustc diagnostic lines, prints the compiler error and file:line to tool stderr. | **The EDITOR** — a red build is code work: fix the Rust syntax, borrow-checker or missing-module error in the worktree, commit, push, land. The SHIPPER does not fix it; it returns the chain to the contributing editor(s) named by `red_leg()`. | `CARRIER-RED: the carrier build concluded RED` (rc 4) followed by the extracted compiler error block |
| **3. Daemon Boot Panic / Swap Failure** | `rc=6` — **TWO causes; the message discriminates them (#85)** | **Auto-rollback & Auto-diag**: `oc-swap swap-execute` **automatically rolls back** to the previous binary (`/usr/local/bin/opencrabs.bak`), restarts the service, and extracts the panic backtrace from `journalctl -u opencrabs-ops.service -n 30`. **One unreadable API response is no longer a verdict**: LEG5 retries `gh api` inside its own `--wait` window (`OC_DEPLOY_POLL_API_TRIES` default 3, `OC_DEPLOY_POLL_API_BACKOFF` default 5 s) and **retains gh's stderr** rather than discarding it to `2>/dev/null`. | **The SHIPPER** (LEG5 is its leg). Read the cause first — the arms want OPPOSITE fixes. **(a) API-unreadable** (`rc=2`, `POLL_CAUSE` names `gh api`/`API`): the ship may ALREADY be live and verified — do **NOT** re-run the chain; re-run `oc-status poll --execute`. **(b) swap/handoff failure** (any other cause): the swap did not land, or the poll had no user bus — resume `oc-status poll --execute` from a shell that **has** the user bus, or fix the boot panic. **Neither arm crosses to an editor: no code change fixes a bus.** | `swap poll failed rc=<n> — oc-status's own diagnosis: <POLL_CAUSE> — host: deployed.sha=… binary=… sha256=… (<verdict>) — <HINT>`. `leg5_host_state()` prints `deployed.sha`, the installed binary's sha256 and whether it matches `deployed.meta.artifact_sha256`; `<HINT>` comes from what poll **actually reported**, never assumed. **`<POLL_CAUSE>` IS A SET, NOT A LINE (#87):** LEG5 collects **every** `oc-status: ` line and prints them joined by a literal pipe (`\|`); `<HINT>` is matched against the whole set, so a cause in ANY element counts — reading only the first is the defect, because that element can name no cause at all (how a real API fault once rendered as a host hint). A diagnosis quoting one cause shape quotes a fragment. The sibling form — `swap not confirmed after 12 polls — deployed.sha is …, expected … — host: …` (`tools/ship/oc-ship`, rc 6) — is the **no-verdict** case: every poll returned 0 but none confirmed the swap, so the host line is the whole diagnosis. |
| **4. Daemon Bounce Task Interruption** | Restart signal / `[BACKGROUND TASK INTERRUPTED]` | **State file + recovery re-run** (⚠️ **no `--resume` flag** — `oc-ship` dies `rc=2` on an unknown arg): `oc-swap swap-execute` writes the result to `/root/.opencrabs/profiles/ops/opencrabs-dev/deployed.sha`. Only `poll --execute` hands Phase B to a transient `systemd-run` unit, so a **direct** `swap-execute` runs in the caller's cgroup and can be killed by the very restart it performs — **the transient unit is the only path that survives the restart it performs**, so calling `swap-execute` directly is choosing to be interruptible. | **The SHIPPER recovers by state, not by resume**: read `deployed.sha`; if the swap landed the chain is done and the fan-out is owed. If it died before the swap, **re-run `oc-ship --from-main <sha>`** (the sha is on `main`, so `--from-main` is the correct entry — it re-enters at LEG4 and adopts the existing build). | `SWAP_SUCCESSFUL: running binary matches deployed SHA. Ready for Phase 6 smoke.` |
| **5. Carrier CANCELLED, no verdict** | `rc=4` — `CARRIER-SUPERSEDED` / `CARRIER-CANCELLED-UNKNOWN` | None — not a build failure, so no auto-log extraction | **The EDITOR** — establish the canceller FIRST. `CARRIER-SUPERSEDED`: a later push built a DESCENDANT of your sha — verify ancestry, re-arm, fix nothing. `CARRIER-CANCELLED-UNKNOWN`: read the run, never re-push an un-rejected tree. Derivation: `RC-CONTRACT.md` `oc-build` row. | the two tokens (both rc 4) — NOT row 2's "fix, push" |

**Exit codes & the ONE actor each belongs to:**

> **Scope note — which codes are even reachable.** The tick verb `oc-ship --from-main <sha>` skips LEG1–LEG3 as a unit, so **exit 7** and **eight of the nine exit-5 names** are **unreachable here** — branch-chain codes. **The ONE that is the shipper's: `rc 5` `NOT-ANCESTOR`** (the `--from-main` pre-flight found the sha not an ancestor of `origin/main` — land it, never re-gate) (`shipper.md` §Duty S1). **`REBASE-GATE` is NOT reachable here**: `oc-build` skips both its rebase half (`oc-build:702`→`:755`) and its push half (`:761`→`else`), and all four rebase-token emitters (737, 750, 911, 922) sit inside them. Reachable: 0, 2, 3, 4, 5 (`NOT-ANCESTOR` only), 6, 8.
- **Exit 0 — SWAPPED:** The new binary is running live on the host (`opencrabs-ops` user unit). This is the SHIPPER's terminal state, and it is what triggers the fan-out that wakes the editor. The editor's worktree can now be removed (`tools/git/oc-wt remove <task>`), and its next step is Phase 6 smoke.
- **Exit 2 — USAGE:** Bad or missing arguments (`--sha`/`--branch` are required; malformed flag). Correct the invocation and re-run — no lane state to resolve.
- **Exit 3 — DIRTY CHECKOUT / WRONG BRANCH:** Exit 3 covers **two** pre-flight conditions: a DIRTY
  tree, and a CLEAN tree on a **different branch** (`fork checkout on '<branch>', not main`) — the
  common case on a shared box. **Do not repair it by checking out `main` in `/root/opencrabs`**: another
  lane may hold uncommitted work there (measured 2026-12-01: 3 uncommitted files from a different
  lane). `oc-ship` resolves the `main` worktree itself — keep a clean one under a durable path
  (`/root/.opencrabs/profiles/ops/worktrees/ship-main`); `/tmp` paths are reaped mid-cycle.
  **And the fork's linear-history rule is NOT the order gate's merge-commit arms:** linear history is a
  property of what reaches `main`, the order gate inspects the branch. A rebase can satisfy the gate and
  still land non-fast-forward; a merge commit satisfies neither. Name the rule your receipt enforced.
- **Exit 4 — GATE-RED / CARRIER-RED:** The CI gate failed or the carrier build failed — **the editor's fix round** (Phase 6-Fix): keep the same branch, fix in a new worktree, commit, push, land. The SHIPPER hands it back; it never fixes it. **Also the `--gated-run` / `--gated-sha` pre-verify failure:** the supplied run was not `completed success` on a job pinned to the sha, or `--gated-sha` mismatched `--sha`. Do NOT re-dispatch — re-verify with `gh run view <id> --json status,conclusion,jobs` and re-supply the correct id.
  **And `--gated-run` is authorized by the RECEIPT, not the run.** Read
  `$STATE_DIR/oc-deploy/journal/gate-<run>.json` first: it must carry `"verdict": "GREEN"`. A receipt
  reading `"state": "adopted"` with `"jobs": []` records the run was SEEN, not that it PASSED, and is
  refused rc 4 even when the run is green on every leg — a RECEIPT defect, not a gate defect. Remedy:
  re-run the gate through the chain's own LEG1, the only path that writes a verdict-bearing receipt.
  **A manual `oc-gate <sha> --wait` prints `VERDICT GREEN` and writes no receipt at all**, so it can
  never authorize `--gated-run`: omit the flag and let LEG1 gate. Do not re-dispatch, do not hand-write.
- **Exit 5 — NON-FF / MERGE CONFLICT · TIP-MOVED · REBASE-GATE:** rc 5's vocabulary is a LIST, not a census: `oc-ship`'s header carries it, no count is stable (measured 9, then 2), and its old "keep the count equal to `grep -c 'die ".*" 5$'`" rule is retired — that command now returns 2. Nine names: NOT-ANCESTOR, NON-FF, STALE-BASE, TIP-MOVED, REBASE-GATE, ALREADY-LANDED, LOCAL-MAIN-DIVERGED, LOCAL-MAIN-AHEAD, STALE-LOCAL-MAIN; register: `tools/docs/RC-CONTRACT.md`. Three are detailed below; the rest name themselves, except **NOT-ANCESTOR** — the commit is NOT in origin/main: land it, never re-gate. **(a) NON-FF / MERGE CONFLICT** — LEG3 ran `git merge --ff-only` and refused. A **clean** non-FF and a **conflicted** one are the SAME code from the chain's side: the chain performs **no rebase of its own**, so the LANE rebases `$BRANCH` onto fork main and force-pushes first; a **semantic conflict** needs hand adjudication. (Cause **(c)** is `oc-build`'s own auto-rebase — do not wait for one the chain never runs.)
  `git -C ~/.opencrabs/profiles/ops/worktrees/<task> fetch origin && git -C ~/.opencrabs/profiles/ops/worktrees/<task> rebase origin/main` → hand-resolve → `git -C ~/.opencrabs/profiles/ops/worktrees/<task> push --force-with-lease origin <branch>`
  ⚠️ **`oc-rebase-safety` is NOT the rebase engine** — a READ-ONLY safety auditor (`audit` / `overlap`). Use standard git commands to resolve conflicts, verify zero lost edits with `oc-rebase-safety audit`, then land with `tools/ship/oc-land --sha <sha> --run <gate-run>` (it runs the same audit and lands on the carried verdict). Do not re-run `oc-ship` — that verb is the shipper's, and `--from-main` never reaches this leg.
  - **(b) TIP-MOVED** — the branch was force-pushed mid-gate, so `$TIP != $SHA`: LEG3 refuses rather than fast-forwarding fork main onto a tip NO GATE VALIDATED. Recovery: re-run the chain against the new tip — do NOT land the ungated tip.
  - **(c) REBASE-GATE** — `oc-build`'s in-tool auto-rebase refused the push (`OC_DEPLOY_GATE=rebase-conflict` / `rebase-audit-failed`). Recovery: rebase `$BRANCH` onto fork main yourself, verify with `oc-rebase-safety audit`, then re-run.
- **Exit 6 — INFRA:** dispatch or poll infrastructure failure (`oc-gate` rc 4/7/8, or ship rc other). **A LEG5 `rc=6` is NOT automatically a failed ship — read its three evidence fields before you act (#85):** (a) `oc-status`'s own wrapped diagnosis (`POLL_CAUSE` — the **whole set** of `oc-status: ` lines joined ` | `, never just the first: a cause may appear in any element), (b) `leg5_host_state()` = `deployed.sha` + the installed binary's sha256 + whether it matches `deployed.meta.artifact_sha256`, (c) a `<HINT>` chosen from what poll actually reported. **If the cause names `gh api`/`API` (rc 2) the API was unreadable, not the ship** — the binary may already be live, so re-run `oc-status poll --execute` and do **NOT** re-run the chain; any other cause keeps the user-bus hint. ⚠️ **NOT the UNSIGNED case and NOT a post-push ORDER-gate rejection:** an unsigned head exits **3** (caught BEFORE the merge), a post-push ORDER-gate rejection exits **4**. A head commit with no `Session-Id` trailer is refused by ORDER gate 4 (`oc-verify-order: UNSIGNED … attribution mandatory`); fix = an empty trailer-signed marker commit on the head (tree-identical, forward-only), then re-run — every synthesis/merge head is unsigned **by construction**. **A lineage-guard refusal ALSO exits 6** (`non-monotonic-swap`): the guard is rebase-aware (v0.4.151) and accepts `rewrite-equivalent-swap`, so recovery is **re-run the same leg** — **NEVER hand-edit `deployed.sha`** (`§Post-Rewrite Swap Recovery`). ⚠️ **A gate CANCELLED with no verdict** (a DIFFERENT instrument from row 5's carrier cancel) — recovery is in `tools/docs/RC-CONTRACT.md` `oc-gate` row, `CANCEL_CLASS`.
- **Exit 7 — GATE IN FLIGHT:** the gate was still running after the chain's budget and resume-polls (`oc-gate` rc 5, non-terminal). The run id is printed — do **NOT** dispatch it again (that concurrency-cancels the live run); wait for it and re-run with `--gated-run <id>`, which pre-verifies and skips dispatch.
- **Exit 8 — SHIP-WAIT-TIMEOUT:** the carrier build did not reach a terminal state within the LEG4 `--wait` budget (default 2700 s; `oc-build ship` rc 5 with no rebase-gate token). ⚠️ **The run is still BUILDING — do NOT dispatch it again** (a second dispatch concurrency-cancels the live run). Wait, then resume with `oc-status poll --sha <sha> --execute --wait <sec>`, or re-run the chain with a larger `--wait`. This code exists because the Exit 4/6 reflex ("re-run the chain") is the double-dispatch it prevents.

**Conflict-quality gate — MANDATORY after any rebase with hand-resolved code:**
*(A hand-resolved merge shipping a crate-alias mismatch = five E0308s + a red CI round-trip)*:
1. Re-read every hand-merged function END-TO-END, not just the conflict hunk.
2. Match crate-wide type aliases: open the definition — the error type is usually locked by the alias.
3. Grep for duplicate imports and doubled tests the resolution left behind.
4. **Prove nothing was lost** (finding `6cd8175f`, cycle `20260919-c21`): `git diff <new-base> HEAD --stat` must list ONLY files this branch changed. **`oc-rebase-safety audit` DOES settle this after a rebase onto a MOVED main (corrected 2026-12-03; the pre-#275 clause said it could not):** #275 replaced the `C..A` vs `C..B` range-diff against the OLD base with per-commit patch-ids diffed against each commit's OWN parent (`-U0`, one file), so main's edits interleaved around a branch hunk never enter the compare, and a lossless rebase onto a main touching the SAME file reads `SAME`, rc 0. A `CHANGED` / `DROPPED` row is therefore a verdict on the branch's OWN patches, not indeterminacy: `tools/ship/oc-land` refuses it as `AUDIT-LOSS` (rc 4), and the remedy is to keep every branch patch intact across the rebase (no squash, no edit, no dropped commit), re-gate once, land.

**Pre-LEG3 ancestor re-check — a LANE owes this on a branch-chain call (finding `127429e6`, cycle `20260919-c21`; re-scoped 2026-12-13 when the landing lock was deleted):** LEG3 is a bare `git merge --ff-only` with **no rebase of its own**, so any lane landing on fork `main` between your gate and your merge makes your branch a non-fast-forward and LEG3 dies `rc 5` (cause **(a)** above). **No lock serializes you against that window** and nothing re-checks for you. Before merging, re-check ancestry against the CURRENT remote tip:

```bash
git -C ~/.opencrabs/profiles/ops/worktrees/<task> fetch origin
git -C ~/.opencrabs/profiles/ops/worktrees/<task> merge-base --is-ancestor <branch> origin/main || {
  git -C ~/.opencrabs/profiles/ops/worktrees/<task> rebase origin/main      # hand-resolve any conflicts
  git -C ~/.opencrabs/profiles/ops/worktrees/<task> push --force-with-lease origin <branch>
}
```

⚠️ **Distinguish this from the v0.4.214 local-main reconcile — same `rc 5`, opposite fixes.** v0.4.214: LOCAL `main` is stale while the branch is *correctly* based on `origin/main` — a FALSE alarm, fix is **do not rebase**. This check: `origin/main` genuinely MOVED during the gate — the rebase is **real**. The v0.4.214 diagnostic (`git merge-base --is-ancestor main origin/main`) cannot separate them — test against `origin/main`, never local `main`. Automating it inside the chain (pre-LEG3) is Toolsmith's; until it lands the LANE owes it.

**A gate refusal names the remedy that clears THAT gate, and no gate may be cleared by bypassing it.**
There is no `--no-verify`, no `--force`, no "the gate is wrong" path: satisfy the condition or escalate,
because a bypass that works once becomes the mechanism every later lane reaches for.

**Gate-idle question sweep:** CI gate and carrier build waits are idle time — do not sit silent on open questions. Circle back to the user in your topic with anything unresolved (scope doubts, naming, approach forks) while the chain runs; waiting is never a reason to hold a question or to guess.
- **Checkable Completion Formula**: the one home is `editor.md §Phase 5` — quoted, never paraphrased here.

## Rebase discipline — ONCE, at ship time (never mid-development) [LANE]

**The rule.** A lane rebases `$BRANCH` onto fork `main` **only at landing time**: `tools/ship/oc-land --sha <sha> --run <gate-run>` rebases on a detached checkout in its own temp worktree (your branch ref is never rewritten); the only other rebase is the recovery one an exit-5 NON-FF forces (§Failure Modes cause (a)). **Never mid-development**, and never as a "stay current" hygiene step — commits land as they are and the branch may sit behind `main` for the whole development arc. The editor does not then run `oc-ship`: landing is its last act, and the shipper arms `oc-ship --from-main <sha>` (`editor.md`).

**Why — a replay does not MOVE commits, it REPLACES them.** Every rebase re-writes each replayed commit under a new sha. Everything the lane recorded against the OLD shas goes stale in one operation, and none of it announces the break:

| receipt recorded before the rebase | what the replay does to it |
|---|---|
| `deployed.sha` ancestor checks (`git merge-base --is-ancestor <commit> <deployed>`) | the old sha leaves the branch's history, so the check answers NO for work that IS deployed |
| `Issue-Ref` / `Session-Id` trailers | survive as text but now name a sha that exists on no remote |
| a `CHANGELOG`, ledger or issue comment citing a sha | same: the cited sha is unreachable, so no later reader can verify the citation |
| `smoke-verdicts.log` PASS rows | a verdict taken on the pre-rebase tree no longer names the tree that ships |

**And the trailer loss is silent.** `reference-fleet-build-ship.md §Swap-head signature for rebase/synthesis/merge-derived binaries` clause 4: rebase, cherry-pick and filter operations can STRIP `Session-Id` and `Issue-Ref` trailers, and the check is the TOOL (`oc-attrib --trailers-only --range <A..B>`), never a hand parse. A mid-development rebase performs that rewrite before there is any reason to, so the verification cost is paid repeatedly instead of once.

**What a lane does instead:** leave the branch alone and keep working. A moved `main` is not an emergency — the ship-time rebase handles it, and LEG3's `--ff-only` refusal at ship time is the DESIGNED signal to rebase then. If a conflict genuinely blocks (a file you must edit has moved under you), rebase once, immediately, and re-take every receipt that named an old sha. Do not make it a habit, and do not rebase "to keep CI honest": the gate runs on the tip, whatever its base.

## Docs-Only LEG1 Gate Skip (v0.4.161, owner ruling 2026-09-12 11:04Z) [LANE]

**Owner ruling (verbatim, 2026-09-12 11:04Z):** *"We don't need the pure docs commits to pass through ci on our side."* Origin: a lane's docs-only commit burned LEG1 in full before the ruling landed.

- **The law.** A commit whose changed paths are ALL **pure docs** SKIPS the LEG1 CI gate on the fork ship chain. A skip is neither PASS nor RED — it is a **SKIP**, and it MUST be recorded as one in the ship chain journal, never left implicit.
- **"Pure docs" is DEFINED HERE, never left to a tool's discretion.** A commit is pure docs iff **every** changed path (a) ends in `.md` **and** (b) is **NOT compiled into the binary** via `include_str!` / `include_bytes!`. Clause (b) is load-bearing: a `.md` compiled into the binary changes COMPILED OUTPUT, so touching it is a code change and MUST run the gate. A chain shipping a RANGE needs every commit in the range to be pure docs.
- **The exclusion set is DERIVED BY THE TOOL at gate time — never by hand, never carried in a lane's context.** Any such path list is **illustrative, not normative**: it rots the moment a template is added or removed, and reproducing it by hand is the defect this clause prevents (owner: *"that should be purely mechanical"*). The gate resolves the compiled-in `include_str!` targets against `src/**/*.rs` at run time; lanes verify with `tools/ship/oc-ship --eval-docs-skip <sha>` (Finding J-2, v0.4.170).
- **Recording is MANDATORY — an absent gate is NEVER a passed gate.** A skipped LEG1 MUST be recorded in the ship journal **and** in a `shipchain` ledger row naming the sha, the leg stated as SKIPPED. GREEN may be stated only for a gate that actually ran and returned `completed success`; a skip is cited as SKIPPED, never GREEN, and never counted as a passed leg in a smoke receipt.
- **Enforcement split.** The law text is HQ's (this section); the mechanical LEG1 behaviour is Toolsmith's: a pure-docs commit SKIPS LEG1, the exclusion set is DERIVED at gate time (`shipchain_docs_only()` — cite by function name, never by line), the skip is journalled (`GATE-SKIPPED-DOCS`) plus a `shipchain` ledger row, it applies to a FRESH dispatch only (`--gated-run`/`--gated-sha` still gate), and `OC_SHIPCHAIN_NO_DOCS_SKIP=1` forces the gate. A `**.md` / `docs/**` paths-ignore shape is deliberately NOT copied — it would skip a commit editing a compiled-in template. Never claim a skip the tool has not recorded.

## Post-Rewrite Swap Recovery (v0.4.151, Toolsmith brief 2026-09-12) [LANE]

**After a fork-main rebase, RE-RUN the same `oc-ship` leg — never hand-edit `deployed.sha` to re-point around a refusal.**

A rebase orphans the deployed sha (it stops being an ancestor of `main`). The guard is now rebase-aware: when the incoming lineage carries the deployed change under a new sha (patch-id match) it journals `rewrite-equivalent-swap` with the twin sha and admits the swap. A guard refusal surfaces as **`rc 6`** from `oc-ship`; the recovery is a re-run, not a marker edit.

`oc-verify-lineage lineage-check --prev <deployed> --sha <incoming>` returns the verdict (`ok` / `rewritten` / `absent`) read-only, without touching gate state. Re-pointing `deployed.sha` by hand leaves a false audit trail for a sha that was never built as a run and is **prohibited** (HQ ruling 2026-09-12, lane `2fbfb2f8` incident). A genuinely-absent change refuses until the audited `--allow-rewritten-lineage` override is passed with a mandatory justification.

## Carrier Concurrency & Coalescence Law (v0.4.148, Toolsmith brief 2026-09-12) [LANE]

**"Build GREEN + gate CANCELLED/ABSENT" is its own failure class** (the read step is `shipper.md`
§Duty S1): "green" says ship, "no gate verdict" says hold, so every remedy keyed to one misfires. Its
remedy is **read the timeout/cause, fix the ceiling, THEN one re-run** — never a blind re-dispatch
onto the gated ref (which cancels live runs) and never an arm.

- **Concurrency semantics:** `ci/quick-build-linux` runs under `concurrency: group: quick-build-linux` with default queuing (1 active + 1 pending; further dispatches cancel and replace the pending run). Editors push to `origin/main` immediately — no carrier lock before dispatch.
- **Coalescence:** `oc-build`/`oc-status` and `oc-ship` accept descendant builds by ancestry matching (`git merge-base --is-ancestor "$SHA" "$CAND_SHA"`), so pushes landing while a build runs coalesce into one build and every contributing editor recognises its commit as deployed without a redundant dispatch.
- **Host swap mutex:** host binary swaps stay strictly serialized and monotonic via `host-swap.lock` (`flock -x $STATE_DIR/host-swap.lock`) plus lineage verification — a stale binary cannot overwrite a newer one.
- **Merge serialization:** none — LEG3 is a bare `git merge --ff-only`; the landing lock died 2026-12-12. A concurrent landing is `rc 5`, not a queue.

## Features-compat gate — no silent feature-loss swaps (HQ ruling 2026-09-04, MANDATORY) [LANE]

`oc-swap swap-execute` **refuses** any artifact whose feature set drops a feature present in `deployed.meta.json` (exit 4, journal `features-drop-gate`, markers untouched) unless `--allow-features-drop` is passed explicitly. Feature *additions* pass freely; *drops* are the failure class. Enforced in-code (selftest 17p/17q). Rationale: the 06:36:06Z rogue swap (run `33844429519`, `features="telegram"` over a live `telegram,code-graph` binary) killed structural memory for 12h, and the 18:57Z f3c03269 swap was the same class. The gate would have refused both.

## Abort & safety levers (deploy stage tools) [LANE]

A ship that must be stopped is stopped HERE, not by killing a PID — every lever below is read by the tool itself, before it does anything.

- **Kill file aborts EVERY invocation, selftest included** (exit 9, checked first): `$STATE_DIR/oc-deploy.kill` or `${HOME:-/root}/oc-work/oc-deploy.disabled`. Touch either and every `ship` / `poll` / `swap-execute` / `fanout` refuses; remove it to re-arm. This is the only abort that survives a restart and reaches a run already dispatched.
- **Plan-only UNLESS `--execute`.** Without the flag nothing is dispatched, nothing is swapped: every action prints as `PLAN: ...`. Plan mode always prints its full delta — it never exits 0 silently, so "no output" means the invocation died, not that there was nothing to do.
- **Swap actions require stage ≥ S2** (`poll --execute`, `swap-execute`). Below S2 they refuse rather than degrade.
- **Shadow journal** `$STATE_DIR/oc-deploy-shadow.log` records every run, plan or execute — the first place to look when you cannot tell whether an invocation happened.
- **Consent gate RETIRED 2026-08-28** (owner order): a GREEN carrier run plus artifact verify IS the authorization. Post-SMOKE-FAIL rollback stays the owner's call.
