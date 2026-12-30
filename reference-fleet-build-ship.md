## Landing & the trunk verdict — how a gated commit becomes a deploy (owner rulings 2026-11-30)

**ONE landing path — the BINARY repo's.** `oc-ship`'s **ff-push** is the only way a gated commit reaches `main`. (The FACTORY has no landing verb and none is coming: `oc-land` is binary-only by design, owner ruling 2026-12-30, so a factory commit lands with a plain `git merge --ff-only` + `git push origin main` — see `environment.md` §Environment facts, all roles.) It is a
plain push of new commits: it passes the `Ff only` ruleset (`deletion` + `non_fast_forward` +
`required_linear_history`, zero bypass actors) and needs no bypass. GitHub refuses a repo with all
three merge methods disabled (`422 no_merge_method`), so the platform end-state is **"one button
left", not "no buttons"**: merge-commit is off, squash is off, **rebase-merge is the sole survivor**
because unlike squash it preserves the `Session-Id` trailers `oc-attrib` reads. **A PR landed by the
rebase button re-mints SHAs, so landed ≠ gated tip — the pinned-tip contract is broken by that
button, and it cannot be turned off.** The guard is the process, not the platform: the normal path
never touches it.

**A landing needs no re-gate; the TRUNK verdict is what proves the merged tree.** A rebase that moves
only the parent keeps the branch gate's verdict — `tools/ship/oc-land` proves patch-identity (the
per-commit range audit, never a tip-only compare) and lands with a plain, flag-free ff-push, so a
`TRUNK-MOVED` rejection is re-run rather than re-gated; a rebase that changes any patch has no verdict
and re-gates once. An editor pushes a gated commit and **STOPS — no editor lane polls GitHub.** A queued
manifest rebases onto the moved trunk and lands on the carried verdict, because the carrier's own
`ship-linux.yml` run for the landed sha then proves the merged tree.
`ACCUMULATING → CLEARED` is earned ONCE, by the branch gate; a moved trunk never sends it back. The
only thing a red trunk holds is the **SWAP** — production keeps running the last good `deployed.sha`.

**Who owns what after hand-over:** the SHIPPING agent owns the manifest to terminal — it observes
the trunk verdict and drives `DEPLOYED`. The AUTHOR closes nothing once it has handed over; its
obligation ends when it supplies a fix commit. A red leg notifies the culprit lane by
`red_leg`/fan-out, never by asking a lane to watch a board. The reconciler still closes `COVERED`
mechanically, because that needs no judgement.

**Repair is a NEW MANIFEST, never in place.** A failed manifest terminates carrying `replaced_by` /
`repaired_by` and stays citable. Marking a real failure `COVERED` erases the incident — the mirror
of the 15 false gaps, where a success was derived that never happened.

**Vocabulary is MECHANICALLY guarded, not remembered:** `tools/instruments/oc-ontology-coverage`
fails when a term the ontology defines has no producer in shipped code. Objects, cardinality, the
state machine and the five rulings: `reference-glossary.md § Ship ontology`.

## LLM Ergonomics & Efficiency Law (owner order 2026-09-13)

Every tool, schema, hint, error message, and prompt designed for agents must prioritize **LLM ergonomics and operational efficiency**. LLMs have limited context horizons, suffer amnesia across compactions, struggle with mental list arithmetic, and hallucinate when forced to reconstruct hidden state. Designing for agents means eliminating these failure modes at the interface:

1. **Contextual & Relative Anchors Over Mental Arithmetic:** Never force an agent to compute, track, or predict numeric array indices, line numbers, or offsets across turns. Prefer semantic anchors (title substring/fuzzy matching) or relative keywords (`"current"`, `"next"`, `"tail"`).
2. **Actionable, Self-Healing Feedback:** Tool error messages are inline prompts. Never emit bare rejections (`"Invalid index"`, `"Task not found"`). When validation fails, the error output MUST provide the active state snapshot and the exact valid candidate options so the agent can self-correct in a single follow-up turn without blind exploration.
3. **Turn Consolidation & Immediate State Delivery:** Mutating tool operations should return confirmation along with the resulting state summary (e.g. `add_tasks` returning the updated plan summary). Eliminate redundant round-trips whose sole purpose is inspecting what the previous action produced.
4. **Information Saliency & Token Discipline:** Hints, schemas, and descriptions must maximize signal-to-noise. Eliminate verbose boilerplate; state constraints and contracts explicitly; keep prompt payloads tight to prevent context window bloat and compaction pressure.

## Coding & Testing Standards [LANE]
**Dry-run is quoted, never hand-written.** An ad-hoc test or cleanup script MUST genuinely respect `--dry-run`: mutating actions stay strictly behind flags, or the dry-run proof is invalid. The `--dry-run` form is quoted verbatim from the tool's own `--help`, never hand-written.

### Crate extraction gate

A module becomes a workspace crate only when its outbound `crate::` edges are zero, or invertible behind a `Host` trait — precedent: `crates/subagent-core`, the only workspace member. The gate is READ, never estimated: `git grep -n 'crate::' <sha> -- 'src/<module>/**'` prints exactly those edges. Inbound edges are irrelevant, and neither LOC nor compile time is ever a motive — the forge store already dedupes the dependency graph.

Never promote `pub(crate)` → `pub` to make an extraction compile: that is the extraction failing, not the visibility being wrong. Tests move with the module. An extraction takes a seam that is already there, opportunistically — never a dedicated campaign.

**LOC metric on every law change (owner order 2026-09-19):** the lines-of-code check is a MANDATORY part of every law change — one of the main metrics. Every law/process edit carries an explicit before/after LOC delta table for each file touched, and law files stay under the 500-line budget (compaction degradation). **THE SAME 500-LINE BUDGET BINDS THE BRAIN FILES (owner order 2026-09-28, verbatim: "same 500-rule should apply to the brain files")** — measured against the rule's own rationale, which is load cost: it applies to the ONE brain file a session actually LOADS IN FULL: **`AGENTS.md`** (`prompt_builder.rs:21 ALWAYS_LOADED_FILES = [("AGENTS.md", …)]`). The `CONTEXTUAL_BRAIN_FILES` — `CODE.md`, `TOOLS.md`, `SECURITY.md`, `BOOT.md`, `HEARTBEAT.md`, `MEMORY.md` — are NOT loaded: the harness emits a ONE-LINE index entry per file and the body is pulled only on demand (`load_brain_file`), so their size costs nothing per session. **THE OWNER RULED THIS EXPLICITLY (2026-09-28):** "it's ok for tools.md and memory.md to be big - they are not loaded fully by the harness". So the budget binds `AGENTS.md` and any file a session is REQUIRED to read on every turn — and it does NOT bind `TOOLS.md`, `MEMORY.md` or the other contextual files, whose size is a readability matter, not a compaction one. **`MEMORY.md` is exempt from the always-loaded set** — membership is defined in `prompt_builder.rs` (`ALWAYS_LOADED_FILES` / `CONTEXTUAL_BRAIN_FILES`); the two structural reasons and the measured `#995` rationale are in §Brain-file load semantics, below. 


**This register is bound by the same budget** — it carries only law that survives the binding-scope test above, and single-role law lives in that role's file.

## Claim Release & Superseded Plans — the mechanisms exist; use them (v0.4.202, HQ ruling 2026-09-18)

**Origin:** the #299 duplicate-dispatch incident (lane 329bf3a3, 2026-09-18) reported two process gaps to HQ. Both were investigated against the live tooling, and NEITHER is a missing mechanism — each is a **discoverability** defect, so the cure is law text plus one doc fix in `oc-ledger`, not a new verb.

### C1 — Releasing a claim is a KIND, not a note

A lane that stands down from a claim MUST release it with `oc-ledger stamp unclaim "#N — <reason>"` — never a `note` row.

- `unclaim` is one of the five `CLOSING_KINDS` in `tools/lib/oc_claims.py` (`close`, `confirm`, `reject`, `done`, `unclaim`). That module is the ONE canonical claim-closure predicate every consumer imports; no lane re-inlines it.
- A claim on `#N` closes when a LATER event is a closing kind AND either (1) it is the claimant's own row referencing `#N`, or (2) it is ADDRESSED to `#N` — its `what` BEGINS with the reference. The module's own worked example is the standdown form: `UNCLAIM #264 — stood down in favour of editor lane X`.
- A `note` row closes NOTHING: the claim keeps reading OPEN, so `oc-ledger claim-ref <uuid> --open` still returns the released issue and a dispatch sweep still reads it as held.
- `oc-ledger sweep-closed-claims [--dry-run]` is the mechanical backstop, but it releases only a claim whose issue reads CLOSED — and it probes BOTH home trackers (`leshchenko1979/opencrabs`, `leshchenko1979/opencrabs-dev-factory`), because their number spaces OVERLAP: a token counts CLOSED only when it is closed on a home repo and OPEN on NONE (v0.4.284), so the ambiguity resolves toward 'still open' and never writes a false unclaim. It cannot release a claim on an OPEN issue — which is exactly the #299 shape, since the issue stays open until its fix lands.
- **Write the ref FIRST: `oc-ledger stamp done "#N — landed <sha> …"`.**
- Tool-side defect — **filed as leshchenko1979/opencrabs#340** (Toolsmith-owned, `tools/**` scope): the `oc-ledger` header KINDS block carries 16 of the live 22 kinds, omitting `close`, `done`, `unclaim`, `reject`, `lesson`, `proposal` — so the vocabulary a lane reads in the file itself is a strict SUBSET of what the code accepts, and the four claim-closing kinds are invisible.

### C2 — A superseded approved plan is retired LANE-SIDE

An approved design plan whose work is superseded — another lane ships it first — is retired by the LANE, not by the owner.

- Record the supersession in the ledger (the durable record).
- Retire the plan lane-side by marking its tasks `skip` with the supersession reason; the plan tool archives a plan once its last task completes.
- `plan discard` is USER-ONLY (refused unless the session holds plan autonomy). Do NOT idle on the owner for a plan whose question is already settled, and do NOT leave a 0/N approved plan live as if its work were still pending.

## Verification during a truncated-output window is not verification (Duty-4 proposal, owner-approved 2026-09-06; sharpens AGENTS.md truncated-output law)

When the earlier run's output was truncated, VERIFICATION ITSELF must be
re-run fresh OUTSIDE that window — a compat check performed during the
truncated window counts as unverified, not as evidence (2026-09-05 #1398:
compat check in a truncated window missed that the subject function had been
deleted; restoration shipped E0432, retracted same day).

## Log evidence — a stream is not a receipt [LANE]

**Never quote a log line as evidence unless the real `grep` receipt is in the SAME turn's tool result.** Two distinct traps, both measured:

- **The daemon logs its OWN streaming output, so the log contains whatever you just typed.** `grep <term> today's-log` returns hundreds of `TEXT_ACCUM` / `TEXT_TAIL` debug rows — your own narration, echoed back — and stream-noise hits look exactly like evidence. Measured 2026-09-01 (ops lane `1a63f103`): three log lines narrated as proof ("status 503 fallback disallowed", a msg id, "fence preserved") **never existed**; a peer lane caught it — *"that string exists in NO source tree"* — after an incident report, a smoke stamp and a notify had been built on them. When a log is unreadable (restart, 404, empty grep), the only allowed output is *"I cannot see the logs yet"* plus the next fetch attempt — never a diagnosis from remembered grep output.
- **The operative procedure, so a hit can be trusted.** (1) After any grep against the ops log, EXCLUDE stream noise before believing a hit — `grep <term> <log> | grep -v 'TEXT_ACCUM\|TEXT_TAIL\|custom_openai_compatible'`: `mermaid.rs`/`telemetry.rs`/`handler.rs` source-path lines are real, provider-stream lines are noise. (2) Cross-check a claimed timestamp/id against a SECOND field (the telemetry `Telegram send ok` line carries the msg id and length). (3) If a "correction stamped" / "note written" claim matters, `tail` the file and READ the line back in the same turn. (4) A symptom-based verdict (the owner saw a raw fence) can be REAL while your log reconstruction is fake — separate the trusted symptom from the suspect reconstruction. **Ledger/log lines beat narration; a written record beats memory.**
- **Tool-call ARGUMENTS do not survive a compaction, so read them back before citing any of them.** A `session_notify` recorded as `mode: now` in a report had actually run `delivery.mode=turn-end` — the value was written from memory, not from a receipt (measured 2026-09-12, inferhub ledger). The daemon's `[TOOL_ACCUM]` row for that call id carries `args_len` + `args_tail`: grep the call id, take the largest `args_len`, read the tail (the trailing JSON keys sit there). **But that row is `tracing::trace!` and the profile runs at `info`** — at the current level it is NEVER emitted (verified 2026-09-18: 0 genuine rows; last real emission 2026-09-15 under trace). When it is absent, read the DELIVERED ARTIFACT instead (for a notify, the target session's `messages` row in `opencrabs.db`), and **never claim a parameter you could not read back.**

## Swap-head signature for rebase/synthesis/merge-derived binaries (owner 2026-09-03 "Land 1+2 only, keep version as-is")

Gate 4 (Session-Id trailer, `ci-shared.yml` ORDER gates) applies to every swap head. **Rebase, synthesis and merge heads cannot carry trailers**, so a bare (unsigned) head must never be dispatched to the build leg (2026-09-03: bare merge `d02f4e08` passed pr-checks GREEN, swap blocked exit 2 pre-install; fixed forward-only with empty marker `1d0dd4cc`. 2026-09-11: the atomic cutover head `12d25260` hit the same wall — `oc-verify-order: UNSIGNED`, chain rc 6 — and stranded main undeployed until marker `70b04864` was landed). **Every history rewrite — rebase, cherry-pick, merge — produces such a head, so this recurs.** Standing law:

1. **Marker, not waiver** — the marker-commit procedure (tree-identical empty trailer-signed commit before the build dispatch) is a tree-identical empty trailer-signed commit landed before the build dispatch — this file carries the RULING only: never dispatch a bare (unsigned) head, never loosen gate 4. Owner's swap ruling carries over; the marker changes no bytes.
2. **gate.yml mirrors gate 4 in swap mode** — `gate.yml` (renamed from `pr-checks.yml` at `09cefa023`, 2026-12-17; it formerly lived on the retired `ci/quick-build-linux` carrier) takes `swap=true`: runs the exact gate-4 regex on the gated ref before fmt/clippy/tests. Swap-mode GREEN ⇒ swappable — the build leg has no remaining semantic failure mode (clippy+tests subsume build success; the binary build itself stays quick-build's job, no duplicate artifact per the 2026-08-31 de-dup ruling). Input-gated: ordinary PR-lane runs unchanged.
3. **Version stays put on merges/swaps** — merge-derived binaries ship with the tree's standing version; `deployed.meta.json` (sha + artifact sha256) is the identity record, not the version string. Owner 2026-09-03: a version bump is a release-flow event, not a merge or swap event.
4. **Trailer retention across history rewrites (v0.4.170, row n=2102)** — Rebase, cherry-pick, or filter operations can silently strip `Session-Id` and `Issue-Ref` git trailers. Before fast-forwarding or pushing a rewritten range, verify retention with the TOOL, never by hand: `./tools/state/oc-attrib --repo <path> --trailers-only --range <A..B>` emits `sha<TAB>session|(unsigned)` and keeps `(unsigned)` visible. A hand-rolled trailer parse is agent memory as a gate input; the tool is the check. Any commit stripped of its trailer during rebase must have its trailer restored before ff-merge.
   **And a sha cited in a durable record is a claim of REACHABILITY** (2026-11-19, Duty-4 facd50af P1): after any `rebase`, `cherry-pick`, `--amend` or `filter` on a branch, re-verify every sha that branch cites — in a CHANGELOG entry, a verdict row, an issue body — against the head that will actually ship. The instrument is `git merge-base --is-ancestor <sha> HEAD`, **never `git cat-file -e`**: a rewritten commit's object LINGERS until GC, so `cat-file -e` returns rc 0 for a commit no ref contains and no remote will ever receive. The failure mode is self-concealing — the commit that repairs a citation is itself rewritten by the next rebase — so only a reachability read on the SHIPPING head catches it.

