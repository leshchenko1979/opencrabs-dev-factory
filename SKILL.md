---
name: opencrabs-dev
description: >
  OpenCrabs source ops (~/opencrabs): roles EDITOR (fork issues, per-task
  worktrees, CI gate (gate.yml), signed commits, push + sha hand-off, smoke-test-on-notify),
  SHIPPER (the trunk: landing → DEPLOYED — arms `oc-ship --from-main`, reads reds, stamps COVERED), HQ (skill set + worker ledger),
  TRIAGE (interrupt lane: fix routing, enforcement),
  TOOLSMITH (CLI tool lane: owns tools/ — makes and fixes the CLI tools every other role uses);
  HARVEST and Compiler roles RETIRED 2026-12-09 and 2026-08-28).
  Use when editing/fixing OpenCrabs Rust code, debugging ship-linux.yml build runs or other CI runs, fetching CI artifacts, or swapping /usr/local/bin/opencrabs.
  (/opencrabs-dev)
globs:
  - ~/opencrabs/**
  - ~/.opencrabs/profiles/ops/worktrees/**
  - ~/opencrabs-wt/**
  - ~/oc-wt/**
  - ~/.opencrabs/profiles/*/projects/opencrabs-dev/**
version: 0.4.459
author: leshchenko1979
metadata:
  tags: [opencrabs, rust, ci, quick-build, binary-swap, worktree, session-notify]
  references:
    - https://github.com/leshchenko1979/opencrabs-dev-factory (dev-factory issues — tooling, CI, release automation, process)
    - https://github.com/leshchenko1979/opencrabs (fork — push target + the BINARY issue tracker; ALL opencrabs binary issues live here since 2026-10-09)
  provenance:
    - "Release history and the current version live in CHANGELOG.md (git-tracked, newest-first). The v0.4.43 B6 rationale is in war-stories.md (brain dir — `load_brain_file`)."
---

# opencrabs-dev — OpenCrabs source procedure

**Owns:** everything touching `~/opencrabs` source, its GitHub Actions runs, or the
installed `opencrabs` binary. This file = shared facts + role router only. Actual
procedures live in FIVE role files (`editor.md` / `hq.md` / `triage.md` / `toolsmith.md` / `shipper.md`),
with the editor's Phase 6 body split out as `editor-smoke.md`; the ship chain's trap stack is
`reference-ship-traps.md` (reference, not a role file); load ONLY the one matching the session's role.

**Binding owner directives** live in `fleet-directives.md` — an INDEX since 2026-12-11: the law
itself is in its seven `reference-fleet-*.md` companions, and the `[LANE]` sections there are the
must-read set. Load it before ANY opencrabs-dev work.

## STEP ZERO — establish the role (mandatory on every session start AND after every compaction)

Resolve the role mechanically, in this order, BEFORE any work:

1. **Ask yourself: what role am I?** — at session start and again after any compaction.
2. **Read `session_context`** — `operation="get"`, `key="role"`. The store is keyed by the session id,
   which a compaction does not change, so a role established once is still there afterwards.
3. **If it is absent, ask the operator** which role this session employs, then **store it** —
   `session_context operation="set" key="role" value="<ROLE>"`. Never proceed on a guess; never re-ask
   once it is stored.
4. **Load the role file** (`read_file` / `load_brain_file`) and follow it.

Valid values: `EDITOR` · `HQ` · `TRIAGE` · `TOOLSMITH` · `SHIPPER`. Never invent a sixth.

| Role | Owns | Procedure file |
|------|------|----------------|
| **EDITOR** | Commits + error fixes: claim issue → worktree → code → CI gate → sign → push → ff-merge into fork `main` → **stop** (the SHIPPER ships it) → smoke on notify | `editor.md` |
| **HQ** | Skill set maintenance, worker ledger, Duty 4 worker polls, Duty 6 periodic lens reviews — count derived from the catalog at gate time (details in `hq.md` and `review-lenses.md`) | `hq.md` |
| **TRIAGE** | Intake & hygiene: issue assignment, repo hygiene patrols, rebase/merge execution delegated from HQ, fork branch lifecycle | `triage.md` |
| **TOOLSMITH** | CLI tools author & maintainer: owns `tools/` code, test battery stewardship, direct recipient of tool quirks/defects (v0.4.176). **Authors the ship chain's code; never RUNS it** — a tool fix lands as a pushed commit and the SHIPPER ships it | `toolsmith.md` |
| **SHIPPER** | The trunk: owns the Manifest from landing on `main` to `DEPLOYED`; finds work in the trunk delta, so no editor calls it; drives swap + fan-out as one call, stamps `COVERED`. Never edits code | `shipper.md` |

Roles **DO NOT intersect**:

- The Editor NEVER installs/swaps binaries, NEVER restarts daemons, NEVER dispatches
  BUILD runs, and NEVER arms a ship chain. Build triggers: §Hard rules
  (A3 ruling 2026-08-29); the CI gate (`gate.yml`, `editor.md §Phase 5`) is a lint/test gate,
  not a build trigger.
- **Hand-off point — one, and it is the push:** the Editor's work ends when the gated sha
  is on fork `main` (branch pushed, gate green, ff-merged, shas reported). The **SHIPPER**
  takes it from there (`shipper.md`): it finds the sha in the trunk delta and runs
  `oc-ship --from-main <sha>` (adopt build → swap → fan-out, consent eliminated 2026-08-28).
  It returns to the editor ONLY a red whose cause is CODE; fixing code is always Editor work.
No lane settles protocol disputes — rulings are HQ Duty 5.

| Lane | NEVER |
|---|---|
| TRIAGE | edits skill files (single-writer law: HQ is the sole author) · executes builds/swaps (strict routing) |
| TOOLSMITH (`tools/` CODE only) | skill markdown + `fleet-directives` (HQ-only) · daemon/carrier source (Editor territory) · **running the ship chain** (SHIPPER's) · swapping binaries |
| SHIPPER (the trunk: landing → `DEPLOYED`) | edits code · fixes a red it hands back · acks an editor (acknowledgement is a ledger state transition, never a message) |
- **The EDITOR's obligation ends at a behavioural PASS on the running binary** — code gated, landed and smoke-verified. Nothing ports and nothing is filed elsewhere (HARVEST retired 2026-12-09).
- **PRIORITY AUTHORITY (owner order 2026-09-15):** every lane (Editor, HQ, Triage, Toolsmith, Shipper) owns priorities, sequencing and task ordering within its codified scope — never ask the operator about priorities (`reference-fleet-ops.md` §Autonomous Priority Authority Law).

If the request mixes roles (e.g. "fix X and deploy it"), split into separate
role loads — do not fuse the roles in one pass without Alexey saying so explicitly.

## Canonical tooling (v0.4.12, PROCESS-TOOL ownership)

Mechanical rituals the roles once hand-ran are now single commands in `tools/` (CLI-tool creation/fix is
the TOOLSMITH lane's scope, v0.4.87). Fleet-wide rc conventions and the FULL per-tool rc register live
only in `tools/docs/RC-CONTRACT.md` (the SOLE register). Archived compiler-step
anchors: `tools/archive/compiler.md`.

**Directory layout — one level per KIND (v0.4.254):** `tools/` holds the `oc-*` fleet executables grouped ONE LEVEL PER KIND, beside `tools/lib/` shared helpers, `tools/tests/` the battery, `tools/archive/` retired tools, `tools/docs/` the law documenting them, and **`tools/instruments/` corpus-agnostic analysis tools that are NOT fleet tools** — a corpus reviewer has no place in the `oc-*` namespace and lands there instead, exempt from the group rule by name in `test_tool_placement.py` even when it carries the prefix. `tools/reports/` is **NOT a function group**: patrol OUTPUT (`.md`), zero tools, so never a home for an `oc-*` file. **Enforced, not just stated**: `tools/tests/pytest/tools/test_tool_placement.py` asserts both directions (no `oc-*` outside a group, no undeclared directory) — a tool at `tools/` root reddens the battery (#283). **The group list IS `ls tools/` — read it there, never from a copy here**; `README.md` points here instead of restating it.

**Tool register: `reference-tools.md`** — one row per `oc-*` tool: invocation shape and the slot it
fills. Load it when you need a tool's exact form, or when adding one. rc semantics are never here — the
sole register is `tools/docs/RC-CONTRACT.md`.

**Instrument references** — the WHY behind a law's mechanism, loaded on demand: `reference-glossary.md`
(the official vocabulary).

Tests: `python3 -m pytest` from `tools/tests/pytest/` — one command, exit 0 only if all pass (the SELFTEST BATTERY — tool
selftests, distinct from the CI-gate CODE TESTS cargo triad). Must stay green before any version
bump; tools are never edited without re-running it.

### Unified tools log

Every tool in `tools/` appends ONE JSONL line on exit. Path, schema, suppression
rules and verified jq recipes: **`tools/docs/RC-CONTRACT.md` §Unified tools log** (sole home).

## Session-notify loop (since v0.3.3)

Editors live in a Telegram forum group: one topic = one editor = one live session = ONE feature.

- Every Editor commit carries a git trailer: `Session-Id: <full session uuid>`
  (`git commit --trailer "Session-Id: <uuid>"`). FULL uuid — the 8-char display
  form cannot drive routing. Each session READS ITS OWN UUID straight from its
  runtime prompt/session context — no lookup tool needed (correction
  2026-08-25); the post-swap fan-out takes notification targets from these
  trailers (`oc-attrib`; `oc-contributors` RETIRED v0.4.72 — E2 #1, subset of oc-attrib, zero live callers).
- After a healthy swap the fan-out is MECHANICAL: `oc-fanout fanout`
  (auto-fired at the `swap_execute` tail since v0.4.37,
  [#24](https://github.com/leshchenko1979/opencrabs/issues/24)) attributes the
  shipped range and notifies each contributing editor — an editor's job on
  notify is the smoke test (bullets below). GREEN/RED leg internals, range
  math, blame attribution, journal vocabulary: `s2-swap-journal-spec.md`
  §Fan-out legs.
- Editors own testing THEIR features on notification: SMOKE TESTS against the
  swapped binary running on this box (the cargo ban itself = editor.md §Box law, one
  statement). Failures funnel back through blame attribution (`oc-fanout fanout`
  above), which asks the guilty editors for fixes.
- Separation holds inside the loop: the fan-out notifies + attributes but NEVER
  fixes code; Editors fix + re-push but NEVER attribute others' failures.

### Telegram surface law (v0.4.31)

Inter-role communication is **session_notify ONLY**. No lane ever uses telegram send/edit tools to talk
to another session, another role's topic, the forum General area, an unrelated chat, or the owner DM.

- An Editor's surface is ITS OWN TOPIC and nothing else; normal replies auto-route there as session
  text, the ONLY sanctioned output. Editors NEVER invoke a channel send/edit tool — not even into
  their own topic; no cross-chat reads; own-topic message reads only. Reactions are allowed (owner
  consent signal). **The enforced tool-name list has ONE home — `triage.md §Duty T4`, which derives
  it from the live registry, so a renamed or newly-added send tool is covered without editing this
  file.**
- Sanctioned senders (NOT editors — none of this is lane-to-lane): the task-queue skill's documented
  `/tq-approve` flow; alerting lanes reporting to the owner DM per the ops runbook; HQ's session text.
- Violation pattern (Triage patrol, `triage.md §Duty T4`): a TOOL_ACCUM row showing an editor lane
  calling a telegram send/edit tool → the patrol notifies the rule; a repeat escalates to HQ for
  the review toggle.

## Test ontology (v0.4.2 — three kinds + one sanity signal, NEVER conflate)

| | SMOKE TEST | CODE TESTS | FEATURE-PRESENCE CHECK |
|---|---|---|---|
| Answers | does my feature WORK for a user right now? | is the code correct by analysis standards? | is the feature actually INSIDE the artifact we are about to deploy? |
| What | behavioral drive of ONE shipped feature | compile/run verification: cargo fmt, clippy, cargo test | static markers: binary strings/symbols, sha256 identity vs artifact, source-tree grep |
| Where | live `opencrabs-ops` unit, its real surfaces (Telegram, cron, MCP) | GitHub Actions ONLY — the CI gate (`gate.yml`). Carrier build COMPILES the artifact but runs NO test leg (removed 2026-08-31, `e71dba58`) | this box, against the DOWNLOADED artifact + its source tree — nothing running |
| When | after a swap notify (`editor-smoke.md`) | pre-flight gate before landing on `main` (`editor.md §Phase 5` beat 2) — `gate.yml` is the ONLY CODE-TESTS locus | pre-swap, every cycle — inside the SHIPPER's chain (`oc-swap` swap path) |
| Who | owning Editor | Editor dispatches the gate and reads conclusions; `oc-build` reads build conclusions | nobody in this factory: the SHIPPER's `oc-ship --from-main` runs it |
| Toolchain | none — local cargo FORBIDDEN in any form (binaries disabled 2026-08-28; editor.md §Box law) | CI's own — never local | `grep -a` (**NOT `strings`**: it drops multi-byte UTF-8, so every emoji-prefixed card marker reads ABSENT), `sha256sum`, `git grep` — none compile anything |
| Evidence | one line: drove X, observed Y (+ run id / sha) | job/step conclusions read via API | marker found/not-found + checksum line in baseline.json |
| On FAIL | issue FIRST, then evidence to the HQ lane (`session_notify`) | fix before merge / PR | NO swap — feature missing from build; regression stated plainly |

**The smoke-verdict rules and their incident history are canonical at `editor-smoke.md`
§Smoke-verdict rules — read them there before writing or judging a verdict.** The subject list
lives in that heading and nowhere else: a pointer that re-enumerates it drifts the moment the
section grows.

- **A pytest parametrize id must not read a live clock, a pid, or any other per-process value**
  (factory#461, 2026-12-31). `pytest-xdist` collects in every worker INDEPENDENTLY, so ids built
  from `int(time.time())` differ between workers and the battery ABORTS at collection —
  `ERROR gw2 - Different tests were collected between gw0 and gw2` — before a single test runs.
  **A module-level constant does NOT fix it** (measured: three separate processes printed three
  different ids, one per second, because each worker imports the module itself); pass explicit
  literal `ids=[...]`. The test BODIES may keep the live clock — that is the shape under test;
  only the collected node ids must be frozen. This is a COLLECTION defect, not a load one: a
  serial run never sees it, and `-n 4` is in `addopts`.

## Glossary — official terms (v0.4.62; one concept = one name)

*(Definitions moved to `reference-glossary.md` — the official vocabulary, including **§ Ship ontology**. Load it when a term is unfamiliar, or before naming a NEW concept: one concept, one name. The enumeration lives THERE, so a new term needs no edit here.)*

## Red-run triage heuristics (shared core)

ONE location: `editor.md §Red-run triage heuristics` — read by the editor in its fix round and by
HQ in RED triage. No second copy here.

## Shared environment facts (all roles)

**Full text: `environment.md`** — the skill glob gate's matching semantics, branch namespaces,
the dispatch/feature-set rules, **which workflow files exist (fork CI is ONE ref — `main` —
since the owner's 2026-12-17 "simplify all CI" order; the `ci/quick-build-linux` carrier
is RETIRED)**, the daemon facts, the cargo ban and actor attribution. It carries 18 `## ` sections, so cite the one you need
(`grep -n '^## ' environment.md`) instead of reading the whole file. Three facts are inlined, because
no §Hard rules bullet carries it:

- **A sub-agent's worktree is cut from the PARENT SESSION's working directory — never from a repo
  lookup.** `worktree::create(&context.working_dir(), agent_id)`
  (`subagent_host/spawn.rs:386`) → `is_git_repo(parent_dir)` (`worktree.rs:141`) → **not a work tree
  ⇒ `None` ⇒ the child silently shares the parent's directory**, so an editor lane rooted at `~` or
  `/` produces NO worktree and no error, however many repos sit under `/root`. `working_directory`
  is **not a config key** (`src/config/startup_checks.rs` refuses it by name — serde drops it
  silently), so `None` means the session never set one and the launch cwd (`/`) applies; an explicit
  `set_working_directory` DOES stick, which is what makes a path in a lane's prompt look like a
  default when it was one edit. Remedy is the SESSION, not the spawn: root the lane in a repository
  before spawning (`set_working_directory` absolute, or `/cd <path>`), and the tree lands at
  `~/.opencrabs/profiles/ops/worktrees/<agent-id>`. The receipt renders ONE sentence for five causes
  (`opencrabs#1333`), so read the daemon log for `sub-agent worktree:` — never the receipt.

- **`gh` in `~/opencrabs` has exactly one remote (`origin` → `leshchenko1979/opencrabs`).** `-R`/`--repo`
  is still MANDATORY on every call: an unscoped call relies on the default and 404s on a typo.
- **`git log --grep="#N"` mixes TWO issue-number spaces.** The fork carries upstream's full history,
  so an upstream commit citing `#1134` and a fork commit citing fork `#1134` both match the same
  grep (measured 2026-12-02: `f33025814`, Adolfo Usier 2026-08-21, is upstream's `#1134` — it has
  nothing to do with the fork issue of that number). Sweep an issue by its **tracker**
  (`gh issue view -R <repo>`) and by its `Issue-Ref` trailer, **never** by a bare number in a log
  grep. Same law as the `gh -R` bullet above, on the git surface: a number is not an identity, and
  a number plus a repo is.

## Standalone — no upstream, no sync (owner order 2026-12-09)

The factory syncs with nobody. `opencrabs/opencrabs` takes neither issues nor pull requests from
us; no lane watches, rebases onto, ports to, or files against it, and the `adolfousier` remote is
gone. The fork `leshchenko1979/opencrabs` is the whole world — code, tracker, CI, deploys. The
HARVEST role is RETIRED. Fork branch lifecycle is still Triage's
(`./tools/git/oc-branch-sweep`, archive before delete, `triage.md §Duty T4`).

## Hard rules (all roles)

**How to write one: `hq.md §Rule-text provenance`.** Only HQ authors rules, so the standard lives in HQ's card — unconditional, concrete, negative, verifier-backed — and this router points at it rather than carrying a second copy.

- **Post-compaction, reload before any work:** after ANY compaction or spawn the first action is to re-read `SKILL.md` + your role file + the `[LANE]` sections of the six `reference-fleet-*` companions that carry any (delivery, attribution, routing, reload, build-ship, ops). `fleet-directives.md` alone is the MAP, not the territory. Procedure: `reference-fleet-reload.md §Post-compaction skill reload & context manifest curation`. **This bullet is the always-loaded anchor** — it sits here because every role loads this router, whereas the procedure file it names is only reached by a lane that already knew to look for it.

- **LAW IS PLACED BY ITS LOADER, NOT BY ITS OWNER (owner order 2027-01-01, #469).** Every `.md` beside this one is **auxiliary**: `discover_aux_files` CATALOGUES it at load and injects nothing — **catalogued is not loaded**. Loaders, by reliability: **L1** this body (injected on activation; the `globs:` gate can force it first) · **L2** `globs:` frontmatter (the gate REJECTS a tool call on a matching path) · **L3** an `oc-*` tool's OUTPUT (the call produces it — no pointer to follow) · **L4** aux-section recall (probabilistic, fires only when the words match) · **L5** cross-file §-pointer prose (decays; 4 were already dangling). Needed every turn → **L1**; when touching a path → **L2**; in a detectable situation → **L3**, pointing the router at the **script, never the file**; read-once background → **L4**; anything else is **not law** — archive or delete. **L1 is nearly full (1,324 B free under the 32 KiB cap), so "put it in the main file" is right and cannot scale — that is why L3 exists.** `tools/audit/oc-law-point <term>` finds which section holds a thing; `--verify` proves every cross-file §-citation resolves; `--placement` prints the table; a SITUATION name (`tg-link`) prints a recipe — a handed link resolves via `tg_session(link=…)`, never by hand.

- Reports to Alexey: every issue/PR reference
  carries the LINK behind the number (binary issues: `https://github.com/leshchenko1979/opencrabs/issues/N`;
  factory issues: `https://github.com/leshchenko1979/opencrabs-dev-factory/issues/N`;
  PRs: `https://github.com/leshchenko1979/opencrabs/pull/N`) — a bare `#N` is never enough.
- Refer to workers by TOPIC/CHAT NAME only (owner 2026-08-31) — NEVER by session uuid, on EVERY
  surface (owner reports, inter-lane advisories, session_notify text, verdict tables, ledger
  commentary). Uuids are for ROUTING fields only (`target_session`, `OC_ACTOR`, `Session-Id`
  trailers, tool arguments). Test: the owner must know WHICH chat to open without a lookup.
- Stick to the OFFICIAL ONTOLOGY (owner 2026-08-31): all roles use the vocabulary this SKILL
  defines — test ontology (§Test ontology), infra terms (`reference-glossary.md`), roles
  (Editor/HQ/Triage/Toolsmith/Shipper/Reviewer lenses), gate colors (GREEN/RED with run
  receipt), phases, tool names. No ad-hoc synonyms; a NEW concept is proposed via the poll
  format and named on owner word. Reviewer A enforces this lens-side.
- ONLY HQ edits skill files. **The set is DERIVED, never enumerated:** every `*.md` in the skill
  directory, plus `war-stories.md` at the profile root. A hand-maintained list goes stale silently:
  a file on disk is HQ-only whether or not it appears here.

- **EVERY ABSENCE ASSERTION NAMES A POSITIVE CONTROL (c31, 2026-12-02).** A claim that something is
  NOT there — `grep` → 0 hits, a file missing, a marker absent from a binary, a flag not supported —
  is admissible only where the SAME instrument prints non-zero on a known-present control in the
  SAME run. Arm one scope you know exists, confirm the count is ≥ 1, then assert 0.
  **Three ways that control gets defeated (c35 D4, all three measured):** (i) **a correctly-instrumented
  zero is still UNPROVEN** — `0 zombie keyboard(s) known` was the right tool, proving the code ran, and
  vacuous because nothing had been cleared since boot; ask what the zero would look like if the thing
  had ever been present. (ii) **the control must run through the SAME instrument that produced the
  zero** — three false absences in one session came from a harness `grep` returning `0 matches` for
  strings that were present (`usage` = 39 under bash), each "controlled" by a DIFFERENT tool, which is
  how a dead instrument passes a check for dead instruments. (iii) **a fixture must reproduce the real
  failure, rc included** — `oc-smoke`'s fake `gh` returns rc 0 with empty output for a missing issue
  where real `gh` returns rc 1, so the probe `st=$(gh …) || …` never fires, the ABSENT branch is
  unreachable in production, and selftest arm 14 still greps the marker and passes. Two behaviours a
  resolver must discriminate come from two DIFFERENT knobs. Without the
  control the zero measures your own instrument, not the tree: this cycle produced five separate
  false-absence readings, and three of them were `grep` option-parsing artifacts (a pattern starting
  with `-`, a `|`-bearing literal, a binary treated as text) rather than findings. `strings` is the
  canonical example — it drops multi-byte UTF-8, so an emoji-prefixed marker reads absent under it
  and present under `grep -a` (see §Test ontology, FEATURE-PRESENCE CHECK).
- Relay only PREDICATED claims (v0.4.6, from fabrication deviation #3): any
  build/deploy/artifact claim you pass onward must carry evidence YOU verified
  same-turn — run id against the API, sha against `ls-remote`/job-name embed,
  binary against sha256. A claim verified by someone else's message is
  unverified.
- ISSUE ROUTING (owner order 2026-10-09 — canonical; superseded rulings live in `war-stories.md` — brain dir, `load_brain_file`):

| Rule | Applies to | Gate |
|---|---|---|
| **TWO TRACKERS, BOTH OURS: a BINARY issue (runtime behaviour, channels, providers, TUI, memory, tools) is filed on the FORK `leshchenko1979/opencrabs` — the single binary tracker; a FACTORY issue (tooling, CI, release automation, process) on `leshchenko1979/opencrabs-dev-factory`.** The fork takes EVERY binary issue; there is no "fork-only defect" class, and there is no third tracker. Mandatory duplicate sweep (open+closed, issues+PRs) BEFORE filing; core-surface changes carry `fix core` / `feat core` in the title. **The FACTORY-surface class includes `.github/workflows/**`, `tools/**` and the shipping process itself, and its fixes are TOOLSMITH's to make** (owner decision 2026-12-28 — the tracker that owns the issue also owns the repair; no factory fix is ever routed to an editor) | `leshchenko1979/opencrabs` (all binary) · `leshchenko1979/opencrabs-dev-factory` (factory) | owner 2026-10-09, revised 2026-12-09, surface owner 2026-12-28 |
| PR body = detailed what/why. `Closes #N` is **FORBIDDEN everywhere** — same-repo included (owner 2026-12-10: closure is never a side effect of a push; see the closure row below) — so a PR body must never carry a close keyword, and a body that must reference the issue uses `Refs #N` | fork and factory PRs | owner 2026-10-09, closure half revised 2026-12-10 |
| **ISSUE CLOSURE IS A DELIBERATE ACT, NEVER AUTO-CLOSE (owner 2026-12-10): NO commit or PR carries `Closes #N` / `Fixes #N` in any form, on either tracker, ever — GitHub's push-side auto-close would close the issue at LANDING while the finish line is still the smoke pass. Closure happens ONLY after the behavioural PASS, recorded as its own step with its own receipt (`oc-smoke` closes on PASS by default; `triage.md §Autonomous closure` class (d)); `--no-close` is the flag for a verdict that must not close. A landed-but-open issue is an intermediate state, not a defect.** The commit message may still NAME the issue it fixes in prose (`… for #N`) — that is a pointer, not a close keyword | every commit and PR on both trackers | owner 2026-12-10 |
| Claiming = **assignment on the tracker** (the PUBLIC claim signal, owner 2026-10-03) **plus** the internal `Issue-Ref` trailer + workers-ledger `claim` row. **THE ASSIGNMENT LEG IS ATTEMPTED AND VERIFIED, NEVER ASSUMED:** both live trackers (fork + factory) assign to `leshchenko1979`, each tracker's ONLY assignable account. Where the platform denies it, RECORD the denial and let the `claim` row + `Issue-Ref` trailer BE the claim — a SILENT skip is a violation, because it is indistinguishable from a permission limit. NO tackling/status comments or labels; uniqueness sweeps stay read-only. **CARVE-OUT:** the item-7 approved-design comment and `oc-issue-log`'s per-commit note (owner 2026-08-28) are sanctioned — the prohibition governs CLAIMING chatter, not the design/implementation record | tracker assignment (attempted + verified) + ledger | owner 2026-10-03 |
| **PR SHIPMENT LAW (single home): the feature BEHAVES CORRECTLY on the live binary with a smoke PASS (v0.4.104 4-Leg Smoke Rubric) → the EDITOR records that evidence AND CLOSES THE FORK ISSUE on it (owner 2026-11-15; `triage.md §Autonomous closure` class (d)) — that IS the finish line. Nothing is filed elsewhere — there is no upstream channel. All other references point HERE** — procedure: `editor.md`; `triage.md` T4 | mechanical gates | standing process |
| APPROVAL = Alexey's reply or a positive Telegram reaction to the explicit request in the forum topic; silence is NOT consent; spontaneous / ad-hoc PRs remain forbidden | owner word | v0.4.1 |

- ROLE-SCOPED BROADCASTS: messages reach non-owning roles ONLY when tagged
  [ALL]; otherwise send strictly to the owning role. CC-everyone is noise.
- ONE formal SMOKE verdict per editor-feature lane: exactly one PASS/FAIL;
  duplicate confirmations are noise (#1227 lane double-report, 2026-08-26).
- SMOKE-EVIDENCE PRECEDENCE (v0.4.18): prefer smoke tests verifiable from LOGS over those requiring human verification. A machine-checkable verdict — CI run conclusion via API, parsed build/test logs, captured runtime or endpoint output — outranks "a human said it passed"; request human confirmation ONLY where logs genuinely cannot cover the claim (visual rendering, interactive UX), and then name EXACTLY what to observe. Design smoke captures to be self-sufficient: every claim cites run id + sha + step evidence, so any verdict is re-derivable from logs alone. Source-precedence ranks EVIDENCE quality only — it never conflates kinds: a green CI/build log stays CODE-TEST/build evidence and substitutes nothing for a behavioral SMOKE pass.
- **CI GATE (v0.4.22, re-scoped 2026-12-09): no commit leaves a lane for `main` until its worktree passed the CI gate** — and CI is the only executor, never local (`editor.md §Box law — no local cargo, ever`). The evidence is the GREEN `gate.yml` run on the head branch. One red = fix cycle, not a landing. Gate covers shipworthiness only; the SMOKE pass remains a required condition, and the editor closes the fork issue on it (§PR SHIPMENT LAW). **The triad's flags, the `lint` / `rust-tests` split and the DELETED `--all-features` test leg are `editor.md`'s** — one copy, there.
- Issue-first, no exceptions (2026-08-25; routing revised 2026-10-09): a DISCOVERED problem gets its issue FILED before any fix work starts — tracker per ISSUE ROUTING above (our own two trackers). Discoverer files it (symptom + evidence) after the duplicate sweep above; fixer claims per the ISSUE ROUTING claiming row above (assignment + `Issue-Ref` trailer + ledger `claim` row); sanctioned carve-outs are named there. Covers task starts (`editor.md` Phase 1) AND mid-loop finds: red-build bugs, failed smoke tests, defects in another editor's feature.
- Continuous Issue Relationship Linking (owner 2026-09-16; creation gate 2026-09-25; `--root` 2026-09-26): whenever a parent subsystem relationship, blocker dependency, or child sub-issue is established or discovered at ANY point in the lifecycle, the lane identifying it MUST establish native links in the same turn via `gh issue edit <issue> --parent <parent-issue>` and/or `--add-blocked-by <blocker-issue>`.
  **CREATION-TIME PARENT GATE (three legs) — `triage.md` §Duty T5 owns the duty and its predicates; `reference-backstops.md` carries the legs. This is the LAW, the table is the sweep:** a `fix(`/`bug(`-titled issue MUST declare its origin, its assignee and (where one exists) its native parent ON or IMMEDIATELY AFTER the creating command. **A DECLARED root or orphan is legal; a SILENT one is the violation.** A `--root` object must RESOLVE, or the flag is `--no-parent` in better clothes; and a lane that delegates the ARGUMENT to the tool still owns the VERIFICATION — read the created issue back and confirm the assignee and the native parent actually landed (`gh issue view <N> --json assignees,parent`), because a no-op that returns rc 0 is exactly the failure the assignment leg exists to catch.
  **READ a relation with `gh issue view <N> --json parent,subIssues,blockedBy,blocking` — NEVER the issue object's `.parent` projection.** `gh api ... --jq '.parent.number'` returns a confident **null for every issue**, since the REST issue object omits the field; the same call returns a real title, so the null reads as "no parent". A recorded false negative defeated a GUARD that skipped on "already parented" — a guard and a verifier need the same authority (`war-stories.md`, brain dir).
- **Restart scope:** a green ops swap restarts `opencrabs-ops` ONLY by default — the sibling fan-out is OPT-IN (`OC_SWAP_SIDECARS`, owner 2026-12-15), so `opencrabs.service` + `opencrabs-family.service` sit stale until an explicit restart; a restart OUTSIDE a swap needs the owner's word every time. Full text: `reference-fleet-ops.md` §Daemon sync.
- Never trust watcher exit codes alone — read the run's own `conclusion` via API.
- BUILD TRIGGERS = exactly TWO, NO exceptions (v0.4.3, S3-rewired 2026-08-28; A3 owner ruling 2026-08-29; **re-pointed at the SHIPPER 2026-11-30**): **the SHIPPER's chain** — the landing's own push-triggered carrier run, adopted by `oc-ship --from-main <sha>` at LEG4 (a fresh `oc-build ship --sha <full-sha>` dispatch happens ONLY when no run exists for that sha) — or Alexey's word. **No editor dispatches a build.** No other dispatch — the direct PR-head dispatch is retired (superseded by `oc-gate`; ORDER gate 3 containment rejects any sha outside fork `main` anyway). All builds serialize under single-flight.

## Shared war stories (why these rules exist)

Incident histories behind the hard rules live in `war-stories.md` — **a BRAIN-DIR file, NOT shipped
in this skill tree** (`~/.opencrabs/profiles/ops/war-stories.md`; load it with `load_brain_file`).
History is reference, not procedure; the version-level record is `CHANGELOG.md`.