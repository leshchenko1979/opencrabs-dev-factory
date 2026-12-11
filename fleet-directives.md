# Fleet directives — opencrabs-dev cross-role law (INDEX)

**Owns:** the binding owner directives that apply to EVERY opencrabs-dev lane, and the map to where each one lives. This file is an INDEX, not the law itself.

**Shape after the 2026-12-11 budget split.** The 2026-10-02 q44 exemption was REVOKED by owner order 2026-12-11: this register is bound by the 500-line / 32 KiB budget like every other law file. It could not meet it by relocation. Of its 58 sections, **54 bind ALL roles** (118,420 B); the four remaining candidates total 8,658 B — the entire theoretical reach of a role-file relocation — and each turned out on reading to bind two or more roles as well: the design gate says *"ANY design — fix, feature, tool, refactor, process change, any size"*; the Decision Rollcall addresses *"each lane"*; EXCEPTION 5 splits authority between HQ and instrument owners; Daemon sync is a fleet-wide fact restated in the always-loaded `SKILL.md:301`. **So no section was relocatable** and the law moved byte-exact into seven companion files, grouped by subject, each under both caps. **No wording was rewritten and no heading renamed**, so every inbound citation still resolves.

**The split test is BINDING SCOPE, never a citation tag and never a section's name.** The 2026-09-18 split by `[LANE]` citation was REVERTED for exactly that reason (CHANGELOG.md v0.4.206, 2026-09-19: *"citation is not scope"*). `[LANE]` is the must-read-at-reload marker, not a role marker. Law that LOOKS role-specific but binds every lane stays in the cross-role set.

## Reload law

**`[LANE]` means SILENT-FAILURE LAW, not "important law".** Narrowed by owner order 2026-12-11. The test a section must pass to carry the tag: **if a lane never reads it, does the lane break something with no error, no red gate, and no other lane noticing?** Only then does it belong in every worker's reload set. A section that is important but *self-announcing* — a gate that reddens, a tool that refuses, a reviewer that rejects — does not need to be preloaded; the lane meets it at the moment it acts, and the act-scoped companion is the right home.

- **[LANE] sections MUST be read IN FULL** at spawn and at compaction reload by every worker (`editor.md` / `triage.md` / `toolsmith.md` / `hq.md` RELOAD LAW). **17 sections, 48,252 B.** Before the 2026-12-11 narrowing this was 33 sections / 84,205 B — a third of it law a lane meets by doing its job. The 2026-12-11 receipt pass moved the incident narrative out of the delivery section to `war-stories.md`, taking the preload set from 57,420 B to 48,252 B with no rule demoted.
- **Everything untagged is ACT-SCOPED: read the section before you act in its area, never preloaded.** The index below is the map; the section is opened on approach. Untagged is **not** "optional" and **not** "weaker" — it is law that announces itself. A lane that skips an act-scoped section gets refused, reddened or corrected; a lane that skips a `[LANE]` section ships a silent defect.
- **HQ re-reads the WHOLE register IN FULL** — every companion below — because it owns and rules on the directives (v0.4.96, lens B-F1).
- A companion is opened by its own path; the index names every section it contains, so a lane can find a rule without loading a file that does not carry it.

**Why the survivors carry it:** each is a trap that leaves no trace when missed — delivery modes that silently mis-route, attribution that stamps the wrong actor, evidence rules where a plausible answer is a false one, dispatch and claim rules whose violation surfaces only as duplicated work, and the reload law itself.

## Role-scoped law lives in the role files, not here

| Kind of law | Canonical file |
|---|---|
| editor phases, smoke procedure, carrier concurrency & coalescence, features-compat gate, no auto-rollback, docs-only LEG1 gate skip, owner-dependent smoke legs, post-rewrite swap recovery, autonomous editor goal | `editor.md` core; Phase 6 smoke material in `editor-smoke.md`; the chain trap stack (rc register, failure modes) in `reference-ship-traps.md` |
| trunk Manifest: tick the delta, arm `oc-ship --from-main`, read a red, stamp `COVERED`, fan-out | `shipper.md` |
| intake & assignment, dispatch hygiene, dispatch eligibility (the 4-bucket predicate), out-of-feature-set issues, parked issues, creating new editors, night-shift cadence | `triage.md` |
| tool-problem reports | `toolsmith.md` |
| HQ duties, cadence boundary, rule-text provenance | `hq.md` |
| Duty-6 lens briefs (A–J families + brain-scrub) | `review-lenses.md` |
| post-swap notify / fan-out vocabulary | `s2-swap-journal-spec.md` |

## Companion files — the cross-role law

Seven files, 57 sections, 114,447 B total. Every heading below is byte-identical to the one this register carried.

### `reference-fleet-attribution.md` — 1 sections, 1 [LANE]

- Attribution & Goal Hygiene (v0.4.152, owner order 2026-09-12) **[LANE]**

### `reference-fleet-build-ship.md` — 7 sections, 2 [LANE]

- Landing & the trunk verdict — how a gated commit becomes a deploy (owner rulings 2026-11-30)
- LLM Ergonomics & Efficiency Law (owner order 2026-09-13)
- Coding & Testing Standards **[LANE]**
- Claim Release & Superseded Plans — the mechanisms exist; use them (v0.4.202, HQ ruling 2026-09-18)
- Verification during a truncated-output window is not verification (Duty-4 proposal, owner-approved 2026-09-06; sharpens AGENTS.md truncated-output law)
- Log evidence — a stream is not a receipt **[LANE]**
- Swap-head signature for rebase/synthesis/merge-derived binaries (owner 2026-09-03 "Land 1+2 only, keep version as-is")

### `reference-fleet-delivery.md` — 3 sections, 2 [LANE]

- Owner Push Freeze — RETIRED (owner order 2026-09-24 21:04Z)
- Guard-Flag Escalation Law (v0.4.152, owner order 2026-09-12) **[LANE]**
- Cross-lane message delivery discipline (owner order 2026-09-04 22:31Z) **[LANE]**

### `reference-fleet-design-gate.md` — 15 sections, 0 [LANE]

- Item 1 — Discussion links: every PR/issue reference carries its full URL (owner 2026-08-28 14:28Z)
- Item 2 — Design gate: the owner approves EVERY implementation design (owner order 2026-09-09 ~20:03Z)
- Item 3 — Multi-actor processes get a sequence diagram (owner 2026-08-28 17:55Z)
- Issue references in commits — the `Issue-Ref` trailer is the routing form (owner 2026-12-09, standalone)
- Item 5 — Designs are produced PONYTAIL-LAZY (owner order 2026-09-20)
- Item 6 — PRE-DESIGN VALIDATION: a fix is validated BEFORE it is designed (owner order 2026-09-26 ~22:00Z)
- Item 7 — THE APPROVED DESIGN GOES ON THE ISSUE, before the first code change (owner order 2026-09-26 ~22:00Z)
- Design-gate SCOPE — mechanical repair vs design choice (HQ ruling 2026-09-19, answering Toolsmith lane `2fae1230`; owner confirmation of the split is PENDING)
- Design-gate EXCEPTIONS — five carve-outs ever granted, FOUR live (owner orders 2026-09-20 … 2026-09-27; EXCEPTION 4 retired with HARVEST 2026-12-09)
- EXCEPTION 1 — Toolsmith `tools/**` design autonomy (owner order 2026-09-20 00:32Z)
- EXCEPTION 2 — Triage affinity & lane-repurposing authority (owner order 2026-09-25 ~10:20Z, ledger `n=11010`)
- EXCEPTION 3 — Duty 4 / Duty 6 finding remediation (owner order 2026-09-25 21:29Z)
- EXCEPTION 4 — RETIRED with the HARVEST role (2026-12-09)
- EXCEPTION 5 — per-instrument law files under `docs/instruments/` in the meta-factory repo (`/root/agent-factories/docs/instruments/`); NOT resolvable from this skill tree — the in-corpus authorities stay `tools/docs/RC-CONTRACT.md` and this file (owner order 2026-09-27 05:41 MSK; second order 06:23 MSK)
- Stage-entry consent (owner 2026-08-28 16:57Z)

### `reference-fleet-ops.md` — 13 sections, 4 [LANE]

- Cron prompts are POINTERS — the law is the single source of truth (owner order 2026-09-26)
- Cron discipline — cadence floor & watchdog placement
- Unified Event Capture: Urgent Routing vs. Batched Evolution (v0.4.145)
- Autonomous Priority Authority Law (owner order 2026-09-15) **[LANE]**
- Throwaway probe homes — reap at rig teardown (HQ ruling 2026-09-20)
- Daemon sync — ruling 1273 SUPERSEDED (owner, 2026-12-09)
- telegram_send addressing rule (owner ruling 2026-09-07, telegram_send error audit) — AS-IS law **[LANE]**
- Topic domain alignment & rename authority (owner order 2026-09-10 03:48Z, updated 2026-09-14)
- Tool logging rule (owner 2026-08-28)
- CI-wait discipline & actor attribution (owner 2026-08-30 — fix batch)
- Inherited-claim three-pillar verification **[LANE]**
- HQ does not execute lane work — refuse and reroute (owner order 2026-09-09 ~10:4xZ: "you should refuse work that should be done by the triage lane and tell the requesting lane to reroute") **[LANE]**
- Telegram surface — own-feature probes (HQ ruling 2026-09-21)

### `reference-fleet-reload.md` — 4 sections, 1 [LANE]

- Post-compaction skill reload & context manifest curation (owner 2026-09-04, updated 2026-09-17) **[LANE]**
- Receiver-side dedupe of reload demands (HQ ruling 2026-09-10, anomaly: duplicate v0.4.130 fanout wave)
- Attribution guard (post-compaction wakes)
- Brain-file load semantics

### `reference-fleet-routing.md` — 14 sections, 7 [LANE]

- Issue provenance — blame, relations, rationale (owner order 2026-09-30)
- External lanes — fork issue reporting vs dev non-participation (owner order 2026-09-13)
- Fork as the binary issue home — and now the only home (owner orders 2026-10-09, 2026-12-09) **[LANE]**
- Contributor ownership — defects in others' features/fixes (owner order 2026-10-04)
- Factory tree boundaries — another factory's repo is its owner's, never yours **[LANE]**
- PR naming convention (owner 2026-08-30)
- Strict Atomicity & Zero Bundling (owner order 2026-09-13; lane 1a63f103 proposal) **[LANE]**
- Direct dispatch — no relay hops (owner order 2026-09-10 ~02:4xZ "Go", discussion 02:30Z) **[LANE]**
- Designated Domain Affinity & Topic Context Focus Law (owner order 2026-09-17) **[LANE]**
- Early Claim — claim at domain recognition, not at dispatch (owner order 2026-09-18) **[LANE]**
- Every turn ends with a "what now/next?" answer (owner order 2026-09-05 ~07:29Z)
- Explain open questions & re-anchor context (owner order 2026-09-13) **[LANE]**
- Open Questions register — the sanctioned "blocked on you" channel
- Decision Rollcall — owner-decision sweep, lanes post direct (owner order 2026-09-08 ~06:1xZ, topic 42487, ruling n=1994)

