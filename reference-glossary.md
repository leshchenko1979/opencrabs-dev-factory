# reference-glossary — official terms

> On-demand reference, moved verbatim out of `SKILL.md` §Glossary (2026-11-17).
> One concept = one name. A NEW concept is proposed via the poll format and named on owner
> word — never coined in a lane file, never a second name for an existing concept.

- **FIRE** — the release window between version bump and prod swap. The
  Duties-4+6 cadence threshold verdict (≥5 bumps/5 days) is a DISTINCT concept
  and must not carry this token: tool output prints `cadence: N/5 FIRE`, which is the
  threshold verdict, never a release window.
- **carrier** — the single build lane: branch `ci/quick-build-linux` + its
  `quick-build-linux.yml` + dispatches from it. workflow_dispatch runs record
  the CARRIER ref/head, never the `-f ref` input; the carrier yml is the
  single source of truth for the prod feature set.
- **fan-out** — the automatic GREEN/RED notify fired at the swap_execute tail
  (`oc-fanout fanout`, idempotent via `fanout.state`).
- **state dir vs skill dir** — the v0.4.60 split: skill repo
  (`skills/opencrabs-dev/`, versioned code+docs) vs state dir
  (`opencrabs-dev/`, runtime). The state dir has NO tools/ — tools always
  resolve next to the invoking script.
  Its content is declared in TWO classes (v0.4.238, a RECOVERABILITY rule: a
  tracked file's only durable record is git):
  - **TRACKED** — `events.jsonl` · `workers.json` (the ledger record, carried by the
    ledger-tracked-names helper) · `journal/` · `oc-deploy/` incl. its `journal/` (the deploy
    audit trail the recover-receipt verb reads) · the lane `*-state.md` records (the glob
    variable) · `reviews/` · `evidence/` · `runs/` · `reports/` · `questions/` ·
    `harvest-registry.json` · `orders.json` · `health-rotation.json` · `smoke-verdicts.log` ·
    `deployed.sha`/`.meta.json` · `baseline.json` · `fanout.state` · `base-red.json` (the
    BASE-RED marker store, #630) · `oc-deploy-shadow.log` · `oc-deploy-shadow.archive.log` ·
    markers (`pacemakers-off`).
  - **GENERATED-IGNORED** — the generated class: `.bak`/`.bak-*` sidecars ·
    `.ledger.*` temps · `__pycache__/` · `*.pyc` · `*.lock`. Never committed,
    reaped on the hygiene cadence WITH a keep-window (a sidecar taken while its
    source was still UNTRACKED is the only copy of that reading).
  A TRACKED class's additions and updates MUST be committed by the state-repo
  commit path. That path has ONE home (#508, 2026-09-22): the `STATE_TRACKED_PATHS`
  and `STATE_TRACKED_GLOB` assignments in `tools/state/oc-ledger`, consumed by
  `state_sweep_tracked`, with a selftest asserting the single source. BOTH callers
  sweep the SAME namespace — the auto-commit tail and `commit-pending --bundle`.
  Consequence for authorship: a class named TRACKED above is only actually swept if it is in
  `STATE_TRACKED_PATHS` — naming it here without adding it there leaves it
  accumulating while the law reads as covered. **The unified `tools.log` is NOT a TRACKED member
  and must not be added to either variable:** it is an EPHEMERAL audit surface — written on nearly
  every tool call, 22,978,163 B and growing at 2026-11-29, gitignored by design (`.gitignore:12`)
  and never tracked. Sweeping it would commit a continuously-appended file on every ledger
  mutation. **Not recoverable from git is its correct property, not a gap** — the durable record
  is the ledger, and `tools/docs/RC-CONTRACT.md` owns the log's schema.
- **single-flight** — the one box-wide LANDING lock (`$STATE_DIR/ship.lock`,
  `flock -n`). It serializes **landings, never gate dispatches**: it is taken at
  LEG3 (ff-merge) and released from the exit trap after LEG5 (swap poll), so it
  is held across a real carrier build, not across the CI gate — LEG1 runs
  unlocked, and concurrent gates are normal. Budget `SHIP_LOCK_WAIT` =
  `WAIT + 600` s (3300 s), i.e. it OUTLASTS the hold it waits on; a budget
  shorter than the hold expires every queued chain by construction. Env
  `SHIP_LOCK_TIMEOUT` wins over the default; `OC_SHIPCHAIN_LOCK_WAIT` is the
  file's own-prefix alias. Contention is a QUEUE condition, not a fault: it
  exits **rc 9 SHIP-LOCK-TIMEOUT**, and the chain re-arms that class itself
  (`OC_SHIPCHAIN_REARM_MAX`, default 2).
- **CI gate** — the `pr-checks.yml` dispatch on a worktree/PR head branch:
  fmt (soft-fail) + clippy (`--all-features`) + the blocking verdict `pr-gates-nextest`
  (`cargo nextest run --cargo-profile ci --features <shipped set>`) plus a SEPARATE
  `cargo test --doc` step, because nextest never runs doctests. The ONLY code-test locus.
  The gate is four jobs — `fmt` + `clippy --all-features` + the nextest verdict
  (`--features <shipped set>`) + a separate `cargo test --doc` step — and legacy synonyms
  "CI lint gate" / "lint gate" / "UPSTREAM CI TRIAD GATE" all mean THIS gate; the named rule
  UPSTREAM CI GATE (SKILL.md) is this gate run before any upstream PR.
- **ORDER gates** — the 4 pure-git pre-dispatch checks inside
  `oc-build ship` (SHAPE / EXISTENCE / CONTAINMENT / SIGNATURE); no cargo.
- **S2 / S3** — deploy pipeline stages: S2 = sha-bound poll + auto-swap on
  GREEN; S3 = live cutover 2026-08-28 (swap chain mechanical, consent
  eliminated). Rules saying "below S2"/"S3" mean the stage gate.
- **Lane** — one editor session (worker) owning one fork issue + its topic.
  (v0.4.89, lens A7: extended to any role session — Triage/TOOLSMITH/HQ
  lanes exist too; "lane" ≠ editor-only.)
- **disk absorption** — the v0.4.19 worker-update model: skill files are plain
  disk; workers absorb re-reads at their own boundaries (turn start, role-file
  load), no reload pings are owed or sent (defined here lens A16 v0.4.89;
  used in editor.md/triage.md/toolsmith.md).
- **Triage lane** — the interrupt lane carved out of HQ at v0.4.86 (fix routing,
  enforcement patrols — `triage.md`); never edits skill files.
- **Toolsmith lane** — the CLI tool lane carved out at v0.4.87 (owner "Go toolsmith" 2026-09-06): owns
  `tools/` code — makes + fixes the CLI tools every other role uses (`toolsmith.md`); never edits skill
  markdown. (Discover EITHER session via `session_search`, never uuid-from-memory.)
- **Lens (Reviewer A–J)** — one Duty-6 read-only review perspective
  (catalog + full briefs: `review-lenses.md`; factory-side summary: `hq.md §Duty 6`).
- **HQ** — the skill-owning lane. The former name *Supervisor* is RETIRED
  (owner order 2026-09-11 folded the term into HQ — one role, one term);
  unofficial variants ("Author lane", "Carrier") seen in lane files are also
  retired — lens A-L3 v0.4.116.
- **Selftest** — a tool's built-in test mode (`oc-build --selftest` etc.);
  **battery** — `python3 -m pytest` across all tools. Both green before
  ANY version bump.
- **GREEN / RED** — a GitHub Actions run conclusion read by terminal truth
  (`gh run view --json conclusion`), never exit-code inference.
- **TOOL_ACCUM** — the per-session tool-usage rows accumulated in the unified
  tools log; evidence base for Telegram surface-law audits (triage.md Duty T4
  — ex hq.md Duty 7).
- **PARKED-OWNER-EYE** — non-blocking smoke row state (v0.4.152) stamped when
  the sole remaining behavioral evidence requires the human owner (visual pass,
  tap, UI inspection); frees the lane to continue or complete without blocking.
- **4-Leg Smoke Rubric** — the mandatory verification standard (v0.4.104) for
  shipping candidates: (1) Lineage (`git merge-base --is-ancestor`), (2) Identity
  (`oc-smoke-evidence` artifact checksum), (3) CI Gate (GREEN run on head sha),
  (4) Behavioral Probe (executing live binary path or structural N/A). All four
  must pass before an upstream PR leaves a lane.
- **issue cluster** — the harvest unit: fork-only commits grouped by their
  canonical issue ref, filtered on the ISSUE TITLE for fix-type. The dependency
  leg is the **UNION of TWO graphs** (owner ruling 2026-09-25) — the COMMIT/FILE
  graph AND the gh relationship graph — and they do NOT behave alike: only
  **1-HOP** file overlap is usable as a leg, because transitive closure collapses
  the whole delta; the gh graph is sparse and semantic but structurally weak while
  parent-linking is unenforced (13 of 55 open fix-titled clusters carry a parent).
  A set is **READY** iff (a) the most recent swap among its ready members is >24h
  ago AND (b) it has **no unready members**, where ready = swapped + smoked +
  **closed**. **THE TARGET IS EXCLUDED FROM ITS OWN READINESS SET** (HQ ruling
  2026-09-26, `n=11674`): the issue BEING harvested never gates itself; its **gh
  relatives** do. Including it was **circular** — closure is the harvest's OUTPUT
  (`triage.md §Autonomous closure`), never its precondition. Residual (mutually-linked pair): `upstream-merge-runbook.md §Cluster readiness`.
  Defined by `tools/harvest/oc-harvest-census clusters`, which derives it and emits
  every cluster (never pages silently); the soak gate keys on it and Triage surfaces
  by it. NOT "convergence cluster" (a Duty-4/6 group of rule proposals merged
  into one law change) and NOT a retired freeze T-group (the register was
  removed 2026-09-24); the bare word "cluster" in harvest law always means
  this one.

- **upstream-rooted** — a fix whose surface upstream shipped and we inherited; its ROOT is an upstream object
  (`--root upstream:<sha|PR|path>`, which must resolve), not a fork feature issue. Declared, never "an orphan".

## Ship ontology — the manifest vocabulary (2026-11-30)

> The objects and states the SHIPPING pipeline moves through. Design + the owner's five rulings:
> `reports/ship-ontology-20261130.md` (the skill repo's `reports/`, NOT a git repo — read it there).
> Coverage is MECHANICAL: `tools/instruments/oc-ontology-coverage` fails when a term here has no
> producer in code, so this vocabulary cannot rot into prose.

- **Manifest** — the transactional unit of landing. Orders accumulate into it, it FREEZES at a
  pinned tip, lands, and reaches exactly ONE terminal. The verdict is per MANIFEST at its pinned
  tip and distributes over its Orders by ancestry (Q1): one verdict, not N per-commit CI runs.
- **Order** — one commit accepted into a manifest, identified by its **sha on a `kind=manifest`
  ledger row**. There is no `orders.json` and no `accept <sha>` verb: `orders.json` was **deleted
  from the design, never populated** (§I6), because the fleet ledger already carries the identity.
  An Order has a STATUS, not a lifecycle.
- **Commit** · **GateVerdict** · **TrunkVerdict** · **Deployment** — a commit's identity; the
  BRANCH verdict from the PR-lane gate; the TRUNK verdict proved after landing; the host-global
  deployed sha. `Deployment` has no back-pointer from Manifest — `COVERED_BY` is that missing edge.
- **The two gate kinds are NOT symmetric, and confusing them is what produced 15 false gaps:** the
  BRANCH verdict exists BEFORE landing (it gates the way in), the TRUNK verdict exists AFTER it.
  A manifest does not land, its orders do, in ONE ff-merge — so `LANDED` is an ORDER state.
- **`CLEARED` (renamed from `GATED` 2026-11-30, owner ruling)** — the BRANCH verdict passed and the
  manifest is frozen at its pinned tip. `GATED` was the wrong word because it read as "the gate is
  done", when in practice *"when we land, then the CI gate starts working"* (owner note): the gate
  that starts at landing is the TRUNK gate, and it gets NO state — the manifest is already on
  `main`, and the trunk outcome is the transitions OUT of `LANDED`.
- **`QUEUED`** — admitted and BUILT, not yet deployed, held behind another manifest's in-flight
  deploy. **The EXCEPTIONAL edge**, never a stage: `BUILT → DEPLOYED` is the ordinary path
  (`oc-swap:605`/`:713` stamp `DEPLOYED` directly; no `QUEUED` stamp exists on the normal path).
  A trunk-red manifest is `FAILED_TRUNK_RED`, terminal — the two words never describe one manifest.
- **`ACCUMULATING` / `PENDING`** — a second Order accepted into an open manifest; an Order accepted
  and awaiting its manifest's freeze. **`ABANDONED`** — the AUTHOR closes its own manifest.
- **Six terminals, four of them failures:** `DEPLOYED` · `COVERED` · `FAILED_GATE_RED` ·
  `FAILED_TRUNK_RED` · `FAILED_DEPLOY_LOST` · `ABANDONED`. `SUPERSEDED` — an Order replaced by a
  later manifest's Order (never a repair in place).
- **Repair is a NEW MANIFEST, never in-place (Q3).** A landed-but-never-deployed manifest terminates
  carrying `replaced_by`; `FAILED_TRUNK_RED` carries `repaired_by`. Both keep the failure readable
  instead of overwriting it with a success — marking it `COVERED` would erase the incident.
- **The queue is strict FIFO with deliberate head-of-line blocking (Q5).** No queue priority is
  added: a red manifest stops every manifest behind it. `PRIORITY` in `oc-ship` is `nice`/`ionice`
  (CPU/IO scheduling), never manifest ordering — the earlier draft's claim that it was a queue knob
  was a measured error.
- **A red trunk holds the SWAP, never the landing (I5, owner ruling).** A queued manifest rebases
  onto the moved trunk and lands on the carried verdict — **no re-gate** — because the carrier's
  run for the landed sha then proves the merged tree. `ACCUMULATING → CLEARED` is earned ONCE, by the branch gate, and a
  moved trunk does not send it back.
- **Editor passivity (owner ruling):** NO editor lane polls GitHub. The shipping agent watches; a
  red leg notifies the culprit lane. An editor's obligation ends when it supplies a fix commit.

