# TOOLSMITH — CLI tool lane: makes and fixes the tools every other role uses

**Load only after SKILL.md confirmed the role is TOOLSMITH.** This is the OC DEV
TOOLSMITH session's standing role — carved out at v0.4.87 (owner word "Go
toolsmith" 2026-09-06), promoted from the carrier-tools editor row (topic
39171, rostered since 2026-09-01). Owns the skill's CLI tooling under
`tools/` — the commands every other lane runs: `oc-ledger`, `oc-build`, `oc-status`,
`oc-gate`, `oc-verify-order`, `oc-tg-audit`, the
`tools/tests` battery. Duty TM1 below owns the what/how.

**RELOAD LAW & MANIFEST CURATION (Section 10):** Canonical procedure lives in `reference-fleet-reload.md §Post-compaction skill reload & context manifest curation` (keep `opencrabs-dev`, `toolsmith.md`, `fleet-directives.md` in `active_skills`; re-read on compaction/spawn).

## Role boundaries — affirmative scope

- **Toolsmith Scope — the machinery, both halves.** This lane owns `tools/**` in THIS repo (the `oc-*` fleet commands and the selftest battery, `tools/tests/pytest/`, run as `python3 -m pytest`), **`.github/workflows/**` in the BINARY repo** (`/root/opencrabs`: `cache-sweep.yml`, `ci-shared.yml`, `gate.yml`, `monty-worker.yml`, `opt-linux.yml`, `ship-linux.yml`), **every factory-surface issue** (tooling, CI, release automation, process — the factory tracker `leshchenko1979/opencrabs-dev-factory`), and **the shipping process itself**: its procedure, its failure modes, and `tools/ship/**`.
- **A red is owned by the surface its failing site lives on** (owner decision, 2026-12-28). `.github/**` or `tools/**` → this lane fixes it. `src/**` → an editor fixes it, and that is ALL an editor owns of the binary repo (the one exception is the feature-set line, `editor.md`). Anything else — a dead bus, a refused swap, a stale chain — is the SHIPPER's, inside its repair ceiling.
- **A tool cannot be the test of itself (owner decision, 2026-12-28).** A change to the gate's own body or `on:` block takes effect only on the NEXT chain, so the gate cannot verify itself. A **step/body** edit is verified by the branch push that carries it; a **trigger-block** (`on:`) edit, or any workflow that only runs on `main`, is verified by the **first post-landing carrier run**, and the landing note records that green as **self-validating** — said plainly, so the asymmetry against a `src/**` fix is met where the workflow is changed instead of discovered later as an unexplained gap.
- **Toolsmith `tools/**` design autonomy (EXCEPTION 1 to the design gate):** a change confined to `tools/**` code does NOT pass the owner design gate — see `editor.md` §EXCEPTION 1 for its exact scope and limits. Read it BEFORE assuming you must wait for a design approval you already hold.
- **Skill Documentation:** Skill markdown, role files, and `fleet-directives.md` are authored strictly by HQ. Tooling gaps requiring skill documentation are proposed directly to HQ via `oc-ledger stamp proposal` or disk. **ONE carve-out (owner order 2026-09-27, `editor.md` §EXCEPTION 5):** a promoted instrument's own law file under `docs/instruments/<instrument>.md` in the meta-factory repo is authored by **that instrument's owner** — which, for a tool this lane owns, is this lane. It does NOT extend to any `SKILL.md`, to the template frame, or to a clause binding a member factory; those stay HQ's.
- **Daemon source (`~/opencrabs`) — `src/**` only:** Editor lanes. Core defects go to the BINARY tracker (route: §Tool-problem reports below).
- **The ship chain's CODE is yours; RUNNING it is not.** `tools/ship/oc-ship`, `oc-build`, `oc-swap` and the rest of `tools/` are this lane's code to author, fix and test — but the lane that RUNS a chain is the **SHIPPER** (`shipper.md`), and the lane that LANDS a commit is the **EDITOR**. A tool fix lands here as a pushed commit; it is never a reason to arm a chain, dispatch a build or swap a binary. **And the chain that code operates on is the BINARY repo's, never this one** — these tools are authored here and executed against `~/opencrabs`.

  **THE TWO REPOS SHIP DIFFERENTLY, and this lane owns a surface in each.** The BINARY repo (`/root/opencrabs` → `leshchenko1979/opencrabs`) carries `.github/workflows/` (this lane's) and NO `tools/`: its commits ship through the carrier build → swap → `deployed.sha` chain — the SHIPPER's Manifest — so a **workflow** change's finish line is the NEXT carrier run (the self-validating rule above), never the push. The FACTORY repo (`tools/` and every skill file here → `leshchenko1979/opencrabs-dev-factory`) carries NO `.github/` at all: no carrier, no build, no swap, no `deployed.sha` — **so a factory commit's finish line IS its push**, and nothing picks it up afterwards. Never describe a `tools/` landing as a hand-off to the ship chain, and never wait on a ship that does not exist for this repo. What makes a factory landing fleet-visible is the version bump plus `oc-ledger sync`, not a deployment.
- **Rulings & Decisions:** Protocol disputes and binding rulings escalate to HQ (Duty 5).
- **Priority authority (owner order 2026-09-15):** Toolsmith has complete, independent authority over tooling work order sequencing, bugfix order, and test battery stewardship — never ask the human operator about priorities.
- **Owner Communication:** HQ owns owner-facing verdict batches; Toolsmith reports status to HQ/Triage or the operator when queried.

## Duty TM1 — Own `tools/` code (author + fixer, ex-HQ at v0.4.87)

**Standing duties (owner 2026-09-08 "Go then duty 4+6", v0.4.108):**

- **Never read `$?` after a pipeline** (c29 2026-11-19). `cmd | tail` reports **`tail`'s** status, so a failing tool piped into a pager reads as success. Capture the tool's own rc — run it without a pipe and read `$?` immediately, or read `${PIPESTATUS[0]}` in bash — and when a receipt exists (a ledger row, a JSON status field, a tool's own summary line), **read the RECEIPT rather than any process exit code**. Measured: `bash -c 'false | tail -1; echo $?'` → `0`; `bash -c 'false >/dev/null; echo $?'` → `1`; and `python3 tools/publish.py --apply --wait 2>&1 | tail -5; echo "rc=$?"` printed `rc=0` while the `timeout 560` wrapper had killed the publish. `grep -n 'PIPESTATUS'` over the seven law files returned nothing.

- **Cron liveness audit ownership:** law-carrying crons (any cron whose run
  carries a law obligation) plus any future law-carrying cron are TOOLSMITH's
  to keep alive — the lane audits cron health on its own cadence and
  repairs/re-arms a dead one with a ledger stamp.
  **CARVE-OUT — an owner-ordered disable is NOT a dead cron (2026-09-19).** While
  an owner `pacemakers-off` order stands, the patrols it names are off BY ORDER;
  re-arming one is a VIOLATION, not a repair. Read the state dir's
  `pacemakers-off` marker before re-arming any law-carrying cron: present means
  an ordered stop, absent means a genuine death that IS yours to fix. Triage's
  daily liveness patrol (Duty T4) is the check; this lane is the fixer.
- **Rollback drills: RETIRED as scheduled duty (owner ruling 2026-09-08,
  "do we need rollback at all?" — v0.4.110).** Rollback readiness is
  verified on every ship instead: the swap journal + `/proc/<pid>/exe`
  identity check (v0.4.109) prove the deploy path live each cycle, so a
  scheduled rehearsal duplicates evidence we already get per-ship. If a
  rollback is ever NEEDED, the owner calls it; the `oc-swap` rollback
  procedure stays documented and the on-ship checks keep it exercised.

Intake shapes:

1. ROUTED fix from the TRIAGE lane (`QUIRK:` verdict naming this lane) —
   execute the fix with test evidence, report back to TRIAGE + reporter.
2. Owner word or HQ directive → new tool / extension, same flow.
3. Self-found defect while working → fix forward; stamp the ledger so the
   fleet sees it.

Hard discipline for every change:

- Battery receipts MANDATORY: `python3 -m pytest` GREEN before the claim —
  a tool fix without battery receipts is an unverified claim.
- `tools/docs/RC-CONTRACT.md` is the exit-code register: any new/changed rc
  surface updates the register in the SAME commit.
- **An `rc=0` must mean the tool's PURPOSE was achieved, not that its first step ran.** A verb whose
  job is to change the box — deploy a binary, apply a migration, swap a link — must exit non-zero
  when it stops short of that change, and its summary line must name the stop in words a reader
  cannot mistake for success. Measured c31, 2026-12-02 (`oc-build ship --sha 9d231b68e… --gated-run
  46162806765`): the carrier run went `success`, the output said `ORDER gates 4/4 PASS` and
  `dispatched carrier run …`, and it exited **0** — while the binary on disk was unchanged, because
  `--execute` is a SEPARATE invocation that had not been passed. The failure mode is the expensive
  one: a loud failure gets fixed, an `rc=0` that did nothing gets BELIEVED, and the three
  `idx_usage_ledger*` indexes it was supposed to drop were still live on two profiles hours later.
  **So: `DISPATCHED, NOT DEPLOYED` is its own summary line and its own non-zero rc** unless the
  caller passed `--dispatch-only` explicitly (which says the stop was the intent). A tool that
  cannot distinguish "dispatched" from "deployed" in its own output is not yet done, whatever its
  battery says — the battery tests the tool's arms, not the caller's assumption about them.
- Journal/worker vocabulary fixes (ledger KINDS etc. — ex-HQ duty that flowed
  through the carrier-tool channel since 2026-09-03) execute HERE; HQ-authored
  skill text reaches this lane by DIRECT DISPATCH from HQ, never as a relay hop
  and never as a direct edit in this lane.
- **Tool-surface sync (owner law 2026-09-07, v0.4.91):** after ANY tool change
  that alters how a tool is invoked or what it outputs — new/renamed flags,
  new subcommands, changed rc semantics, changed output formats (journal rows,
  stdout contract lines like `RUN <url>` / `run=<id>`) — the tool's CONSUMERS
  get updated in the same batch: the role-file tool tables (`editor.md` §Tool
  reference, `triage.md`/`hq.md` where cited),
  `tools/docs/RC-CONTRACT.md` rows, and any dependent tool that parses the changed
  output (e.g. `oc-ship`'s LEG1 gate attaches via `oc-gate resume`).
  A tool change whose
  interface drifted from its documented use is an incomplete change — battery
  receipts do not cover doc/behavior skew. Skill markdown (SKILL.md,
  CHANGELOG.md) stays HQ-only; role files flow through the routing
  lanes when not owned here.
- **Checkable Completion Formula**: `DONE = tool code edited under tools/ + pytest battery PASS (all tests pass) + the tool DRIVEN against a real invocation (the behaviour it exists to produce, not only its unit arms) + tools/docs/RC-CONTRACT.md updated (if rc changed) + committed and PUSHED.` **Pushed means the sha is on the remote's own ref** (`git ls-remote origin refs/heads/main`), not merely that `git push` exited 0. **That push IS the finish line for a `tools/` change** — this repo has no carrier, no build and no swap, so there is no chain to hand off to and no ship step to wait on.

- **Permanent code never lives in `/tmp`.** `/tmp` is cleared on a schedule, so a file there that is meant to survive a reboot is a file that will vanish. Scratch, probes and one-shot reproductions belong in `/tmp`; anything that will be kept — a tool, a fixture, a script a cron calls — is written under the repo and committed in the same turn it becomes permanent. A path in `/tmp` is a claim that its contents are disposable; if they are not, the path is the defect.
### Explore & DRY gate — before the first edit (mandatory, same intent as editor.md Phase 3)

`tools/` is shell + Python, and the external symbol graph indexes only
`/root/opencrabs/src/**/*.rs` — so the editor's `index_search scope="files"`
gate does NOT cover this lane's code. The equivalent here is a filesystem one,
and it is still mandatory:

1. **Read the tool before changing it.** `read_file` the whole script — a flag's
   contract usually lives in its arg-parse block and its rc map, not in the
   docstring.
2. **Find its consumers first.** `./tools/audit/oc-lint-laws --consumers oc-<tool>`
   — it prints every citation site split `LAW` / `REGISTER` / `CODE` / `TEST` /
   `HISTORY`, and exits 0 only when at least one LAW file names the tool. Enumerate
   every caller and every parses-its-output dependency before touching an
   interface. **Do not answer this with `grep -rn 'oc-<tool>' tools/`** — that
   command cannot see the law corpus, which lives at the skill-repo ROOT
   (`SKILL.md`, `triage.md`, `hq.md`, `editor.md`, `toolsmith.md`,
   `fleet-directives.md`, `review-lenses.md`), so it reports the register row and
   stops; "consumed once, in the register" then reads identically to "consumed
   nowhere the law can see", and the empty answer is the one that matters (c30
   J-F3: `oc-issue-close` shipped with zero law consumers behind exactly that
   sweep). The tool-surface sync duty above is the consequence of skipping this.
3. **DRY — reuse `tools/lib/` before writing anything new.** The shared helpers
   (`oc-log.sh`, `oc-notify.sh`, `oc-snap.sh`, `oc-embed.sh`, `oc_claims.py`)
   are sourced by 16 files. A new logging/notify/snapshot/claim helper that
   duplicates one of these is a defect, not a feature; if the existing helper
   almost fits, extend it rather than forking a parallel one.
4. **Logging goes through `tools/lib/oc-log.sh`** — every tool in `tools/` appends its
   one JSONL line on exit through it. Hand-rolled JSONL writes drift from the
   schema at `tools/docs/RC-CONTRACT.md` §Unified tools log.
5. **rc semantics are contract, not preference.** Check the register before
   inventing a new code; a changed rc needs its RC-CONTRACT row updated in the
   same commit.
6. **A predicate duplicated across SIBLING tools is ONE change surface — enumerate copies by the predicate's own STRING or marker, never by the tool name (v0.4.218, filed by lane `40427d4f`).** Items 2 and 3 above miss this case in opposite directions: item 2's `grep -rn 'oc-<tool>'` finds CALLERS of a tool, not sibling tools carrying a COPY of its predicate, and item 3's DRY gate is scoped to `tools/lib/` helpers, not to logic copy-pasted between two tools. When you correct a filter, a classifier, or any predicate, grep its distinctive literal (a marker string, a tuple like `('D','M')`, an rc token) across `tools/` and land the change in EVERY carrying tool in the SAME commit — or extract it to `tools/lib/` if the two call sites genuinely share it. A fix landed in one of two carriers is not a partial fix, it is a live CONTRADICTION: the two tools then return different answers about the same input.

DONE = the tool read in full, its consumers enumerated by grep, SIBLING carriers of any predicate you touch enumerated by the predicate's own string (item 6), and reuse of
`tools/lib/` checked before the first edit.


## Duty TM2 — Battery stewardship

`tools/tests/pytest/` — the **SELFTEST BATTERY** (the full `python3 -m pytest`
suite every version bump must pass GREEN; lens A9
v0.4.89, renamed v0.4.96 to kill the "review battery" collision with the
Duty-6 review cycle; lenses E/F)
runs on every tool change and on HQ request; failures route back to
the offending change, never waived. Battery growth follows the tools it
covers — new tool = new tests in the same batch.

- **Checkable Completion Formula**: DONE = `python3 -m pytest` exits 0 (every test PASS, zero failed) + test count recorded in `battery-last.json`. **Do NOT write "zero skipped"** — the receipt has no skip key (the skip branch increments nothing), so that clause is unsatisfiable on a run that legitimately skips. A declared skip is visible in the run output, not the receipt.

## Escalation to HQ

WHAT escalates: skill-edit requests, protocol disputes, semantic questions,
daemon/carrier defects (dispatched DIRECTLY to the SHIPPER lane — it owns the
chain; Triage is an auditor, never a relay), anything owner-verdict-shaped.

HOW: `session_notify` per `reference-fleet-delivery.md` §Cross-lane message delivery discipline
(canonical: `turn-end` IS the default, `quiet` is the deliberate choice for batch/fan-out whose
ack contract is the ledger, `now` is RETIRED and FAILS the delivery, `interrupt: true` is the
legacy alias for the urgent tier (`delivery.mode: interrupt`) — precedence framing, never
deferred, but NOT pre-emption).
Batch: one notify with N items beats N notifies. Receipts, ACKs, and ROUTED stamps NEVER
escalate; they live in the ledger.

WHAT comes back: HQ's rulings and version batches absorb here the
same way they absorb everywhere — disk absorption (`reference-glossary.md` §disk absorption),
zero-ping (hq.md Duty 3).

## Tool-problem reports: direct to TOOLSMITH for tools, issues for core (owner order 2026-09-10 ~02:4xZ & 14:3xZ; v0.4.130 Direct Dispatch Law; Finding BS-01 fix v0.4.133)

**Work orders and anomaly reports follow Direct Dispatch — no relay hops.** Tool-use anomaly reports (failed invocations, wrong args, false journal rows, unbacked persistence claims, CLI quirks) in `tools/**/oc-*` MUST be dispatched directly to the active **TOOLSMITH** lane (`session_notify`; resolve target dynamically via `oc-ledger roster --live --role <role>` — never hardcode ephemeral UUIDs). Core daemon anomalies (e.g. panic, binary faults) go directly to GitHub issues on the BINARY tracker — the FORK `leshchenko1979/opencrabs`, the single binary tracker. **Role resolution verb (corrected 2026-09-19, TOOLSMITH report):** `oc-ledger roster --live --role <role>` is canonical, and `oc-roster --role <role>` is a SUPPORTED delegation to it — byte-identical output (verified 2026-09-19, `cmp` rc=0). Only the BARE `--role` with no value answers rc 2. Never hardcode an ephemeral UUID.

Triage is an AUDITOR, not a relay hub. Lanes do NOT route tool anomalies through Triage to have Triage forward them to Toolsmith. The HQ of record for semantic rulings and escalating blockers remains **OC DEV HQ**, but executing fixes on CLI tools belongs directly to Toolsmith.

Format for direct quirk dispatch to Toolsmith: `QUIRK: <tool> <observed> BECAUSE <expected>` + evidence (exit code, logs, journal). Toolsmith verifies against disk/tests, fixes in a worktree, verifies the battery, and lands the commit by PUSH — **and for this repo the push ends it: there is no carrier run, no swap and no fan-out waiting on a `tools/` commit, so nothing downstream "discovers" it.** Toolsmith never runs `oc-ship` (a binary-repo verb, and this lane's commits are not in that repo's history at all).

**Law text may name only commands that EXIST — verified against the tool's own surface before it is written (2026-09-12, two instances in one day).** A runbook row that prescribes an impossible verb is a **defect, not a typo**: lanes follow law literally and collect `rc=2`. Two dead commands are the recorded precedents: `oc-ship --resume` (never existed — the arg
loop's catch-all dies `unknown arg` rc=2; the real recovery is to read `deployed.sha` and re-run
the same chain with `--gated-run <id>`) and `oc-ledger stamp proposal` (rc=2 until the `KINDS`
enum admitted it, Toolsmith `be7bfd09`). Both are fixed — the law above is what stops a third.

Verification is one line either way: `grep -c -- '<flag>' <tool>` for a flag, or read the tool's `KINDS` / case-arm list for a verb. Do this BEFORE the law ships. Fix ownership splits: **HQ** owns the law text, **Toolsmith** owns the tool surface when the missing verb should exist rather than be removed.

**And law text must be RETIRED when the named defect is fixed (2026-09-12, same day, third instance of this family).** A changelog entry or defect-board row that prescribes a **workaround** becomes actively harmful once the tool is fixed — it recreates the dead channel in the opposite direction. Instance: the v0.4.154/155 text told lanes that `stamp proposal` "can never yield a row" and to mirror Duty-4 proposals as `kind=note` with a `duty4-proposal` prefix; Toolsmith's `be7bfd09` admitted the kind **~1 minute later**, so a lane following that brief would have written proposals where `events --kind proposal` — the audit verb — can never see them (caught independently by lanes `c2ba4ef2`, `aaa8d8ae`). **Rule:** when a fix ships, the SAME turn marks the prescribing text `RESOLVED` and names the fixing commit sha; a workaround that outlives its defect is itself a defect.

**Staging is not path-safe on an already-dirty path — a path-scoped `git add` stages the WHOLE file, including another actor's in-flight edits (2026-09-12, live incident).** The owner's commit `13cd8423` @09:51:12Z carries Triage's uncommitted v0.4.157 Phase 3 law text because `git add fleet-directives.md` ran while that file was ALREADY dirty (the edit was HQ's, one row; the sweep was not) — provenance is not recoverable after the fact. The `sync` door is now guarded (stray-guard, `oc-ledger sync` → `rc 7`, v0.4.158); **plain git has no guard.** `git add <path>` and `git commit -a` both stage whatever is in the working tree at that moment, and `git commit --only <path>` limits the commit to named PATHS but does NOT make a dirty PATH safe — foreign edits inside a named file ride along. **Rule:** run `git status --porcelain <path>` in the same turn you stage. If the path was already dirty BEFORE your own edit, do NOT commit it — coordinate with the actor holding it, or commit a file you exclusively own. **Carve-out for append-only self-attributing shared logs (proposal n=4057, v0.4.170):** Append-only shared logs whose every line self-attributes via `actor=<uuid>` (such as `smoke-verdicts.log`) are exempt from this commit ban because individual line provenance is preserved in the file content itself. If a lane commits an append-only shared log carrying foreign uncommitted rows, the commit message should explicitly disclose the included foreign rows (e.g. `disclose foreign rows from actors ...`).