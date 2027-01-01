# reference-glossary — official terms

> On-demand reference, moved verbatim out of `SKILL.md` §Glossary (2026-11-17).
> One concept = one name. A NEW concept is proposed via the poll format and named on owner
> word — never coined in a lane file, never a second name for an existing concept.

- **FIRE** — the release window between version bump and prod swap. The
  Duties-4+6 cadence threshold verdict (≥5 bumps/5 days) is a DISTINCT concept
  and must not carry this token: tool output prints `cadence: N/5 FIRE`, which is the
  threshold verdict, never a release window.
- **carrier** — RETIRED 2026-12-17 (owner order "standalone fork, simplify all CI"). The former
  single build lane: the retired `ci/quick-build-linux` branch + its `ship-linux.yml` + dispatches on `main`
  from it. Fork CI is now ONE ref (`main`), and every dispatch uses `--ref main`. The historical
  fact that still governs reads: a workflow_dispatch run records the DISPATCHED ref/head, never
  the `-f ref` input, so the gated/built sha lives in the JOB NAME. The yml on `main` is the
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
    `orders.json` · `health-rotation.json` · `smoke-verdicts.log` ·
    `deployed.sha`/`.meta.json` · `baseline.json` · `fanout.state` · `base-red.json` (the
    BASE-RED marker store, #630) · `oc-deploy-shadow.log` · `oc-deploy-shadow.archive.log` ·
    markers (`pacemakers-off`) ·
    `.gitignore` (the state repo's standing law — its own comment blocks are the
    #80 / #540-class / #149 remediation records; TRACKED and swept since #360).
  - **GENERATED-IGNORED** — the generated class: `.bak`/`.bak-*` sidecars ·
    `.ledger.*` temps · `__pycache__/` · `*.pyc` · `*.lock` ·
    **CRASH-ARTIFACT** `core`, `core.<pid>`, `*.core`, `vgcore.*` (c34 D4-7: delete on sight,
    never commit — a dirty-checkout rc 3 with no lane edit behind it means check for a core
    FIRST). Never committed,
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
- **single-flight** — the one-active-build invariant, carried by the carrier workflow's GitHub
  Actions `concurrency: group:` (1 active + 1 pending; a further run replaces the PENDING run
  only). **The replacement happens among PENDING runs only (owner order 2026-12-21):** the push
  arm runs `cancel-in-progress: false`, so a landing arriving mid-build never kills the running
  build — it supersedes the entry queued behind it (finish-current / supersede-queued). A
  dispatched run sits in its own immutable-`run_id` group and is never cancelled. **Live on
  `main`** since 2026-12-21T11:27:33Z as `e3c0b7929` — a push no longer cancels a running push
  build (`environment.md §Fork CI — ONE ref, `main`, FOUR workflows` carries the landing receipt). It serializes
  **builds**, never landings and never gate dispatches: `oc-status`
  and `oc-ship` accept descendant builds by ancestry matching, so pushes landing during a build
  coalesce into it instead of queueing behind it. **The landing lock was RETIRED 2026-12-12**:
  `acquire_ship_lock` had zero callers (`--from-main` takes no lock and the landing half that held
  it is gone), so `$STATE_DIR/ship.lock`, `SHIP_LOCK_TIMEOUT`, `OC_SHIPCHAIN_LOCK_WAIT` and
  `rc 9 SHIP-LOCK-TIMEOUT` all went with it — do not raise either env var, and do not read rc 9
  as a queue condition. `RC-CONTRACT.md` keeps the rc-9 row as history only.
- **CI gate** — the `gate.yml` dispatch on a worktree/PR head branch: four jobs —
  `fmt` (soft-fail) + `clippy --all-features` + the blocking verdict `rust-tests`
  (`cargo nextest run --cargo-profile ci --features <shipped set>`). The separate
  `cargo test --doc` step was DELETED 2026-12-25 (#427 — its 3 runnable doctests became
  unit tests and the illustrative fences became `text`), so nextest is the whole test
  verdict. The ONLY code-test locus, and it gates the way IN to a landing.
  Legacy synonyms "CI lint gate" / "lint gate" mean THIS gate.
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
  must pass before the lane lands.

## Ship ontology — the manifest vocabulary (2026-11-30)

> The objects and states the SHIPPING pipeline moves through. Design + the owner's five rulings:
> `~/.opencrabs/profiles/ops/reports/ship-ontology-20261130.md` (the profile home, NOT the skill tree
> and not a git repo — read it there).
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
