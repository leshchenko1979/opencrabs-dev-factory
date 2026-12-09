# Fleet directives — opencrabs-dev cross-role law

**Owns:** the binding owner directives that apply to EVERY opencrabs-dev lane — the `[LANE]` law every worker reads in full at spawn and at compaction reload, plus a residual of cross-cutting rulings that belong to no single role.

**Shape after the 2026-10-02 binding-scope split.** Role-scoped law does not live here: sections whose law binds ONE role were relocated byte-exact into the file that owns that role, and this file keeps a pointer only — one concept, one home. **The split test is BINDING SCOPE, never a citation tag and never a section's name.** The 2026-09-18 split by `[LANE]` citation was REVERTED for exactly that reason (CHANGELOG.md v0.4.206 (2026-09-19): *"citation is not scope"*; `[LANE]` is the must-read-at-reload marker, not a role marker). Law that LOOKS role-specific but binds EVERY lane stays here — **Attribution & Goal Hygiene** and **Decision Rollcall** are the measured instances. Read scoped law THERE:

| Kind of law | Canonical file |
|---|---|
| sync model & rebase, seam resolution, harvest cadence / HARVEST LAW / NO-HOLD, PHOP | `upstream-merge-runbook.md` |
| full-gate pre-PR testing, upstream PR filing pre-claim, upstream PR lifecycle, deep-core heads-up gate, dependent PRs law, cross-fork PR inspection | `harvest.md` |
| editor phases, smoke procedure, carrier concurrency & coalescence, features-compat gate, no auto-rollback, docs-only LEG1 gate skip, owner-dependent smoke legs, post-rewrite swap recovery, autonomous editor goal | `editor.md` core; Phase 6 smoke material in `editor-smoke.md`; the chain trap stack (rc register, failure modes) in `reference-ship-traps.md` |
| trunk Manifest: tick the delta, arm `oc-ship --from-main`, read a red, stamp `COVERED`, fan-out | `shipper.md` |
| intake & assignment, dispatch hygiene, dispatch eligibility (the 4-bucket predicate), out-of-feature-set issues, parked issues, creating new editors, night-shift cadence (Phase 3, Idle-Lane Issue Triage) | `triage.md` |
| tool-problem reports | `toolsmith.md` |
| HQ duties, cadence boundary, rule-text provenance | `hq.md` |
| Duty-6 lens briefs (A–J families + brain-scrub) | `review-lenses.md` |
| post-swap notify / fan-out vocabulary | `s2-swap-journal-spec.md` |

**THIS FILE IS EXEMPT FROM THE 500-LINE LAW-FILE BUDGET** (owner ruling 2026-10-02, q44 "combine: move + exempt"): it is the always-loaded `[LANE]` register, and its size is the cost of the read-in-full guarantee rather than a symptom of bloat. The exemption is recorded beside the budget law itself in §Upstream Coding & Testing Standards. **The exemption does NOT relax the split test** — law that binds one role still belongs in that role's file, and the register carries only what survives that test.

**Thematic index** (lens B-17/G-F9 v0.4.90 — file is flat; jump via section name). **[LANE] tag (v0.4.95):** sections every worker MUST read in full at spawn/compaction reload (editor.md/triage.md/toolsmith.md/hq.md RELOAD LAW v0.4.95). EXCEPTION (v0.4.96, lens B-F1): HQ re-reads THIS ENTIRE FILE IN FULL — it owns and rules on the directives; the other three roles may use this thematic-index minimum for non-[LANE] sections.

**Owner holds & gates:** **Owner Push Freeze — RETIRED** (see its section; now SOAKING + the no-upstream-filing default (`SKILL.md` §CONSENT REGISTER)) · **Discussion links (item 1) + design gate (items 2–7, with §Design-gate SCOPE and §Design-gate EXCEPTIONS)** · **Stage-entry consent** · **Guard-Flag Escalation Law** · **Claim Release & Superseded Plans** · **Open Questions register**

**Roles & authority:** **Autonomous Priority Authority Law** · **Designated Domain Affinity & Topic Context Focus Law** · **Early Claim** · **Strict Atomicity & Zero Bundling** · **PR naming convention** · **External lanes** · **Fork as the binary issue home** · **Contributor ownership** · **Factory tree boundaries**

**Channels & messaging:** **Telegram surface — own-feature probes** · **telegram_send addressing rule** · **Cross-lane message delivery discipline** · **Direct dispatch** · **Receiver-side dedupe of reload demands** · **Attribution guard** · **Unified Event Capture**

**Ships & carriers:** **Upstream Coding & Testing Standards** · **LLM Ergonomics & Efficiency Law** · **Tool logging rule** · **CI-wait discipline & actor attribution** · **Swap-head signature for rebase/synthesis/merge-derived binaries** · **Issue provenance — blame, relations, rationale**

**Smoke & dispatch:** **Attribution & Goal Hygiene** · **Decision Rollcall** · **Inherited-claim three-pillar verification** · **Verification during a truncated-output window is not verification** · **Log evidence — a stream is not a receipt** · **Topic domain alignment & rename authority** · **HQ does not execute lane work — refuse and reroute** · **Throwaway probe homes**

**Reload & orientation:** **Post-compaction skill reload & context manifest curation** · **Every turn ends with a "what now/next?" answer** · **Explain open questions & re-anchor context** · **Cron prompts are POINTERS** · **Cron discipline — cadence floor & watchdog placement** · **Daemon no-reap**

## Owner Push Freeze — RETIRED (owner order 2026-09-24 21:04Z)

**Owner order, verbatim:** *"Remove the freeze register. It's stale. Now the concepts are soaking and degraded state with global harvest freeze"* (OC DEV Factory, Triage topic, 2026-09-24T21:04Z).

The per-group register is **gone** — its `json` block, the T1–T18 / Tier-3 table, the T3 disputed-release ruling and the pre-freeze-PR ruling are all removed with this order. **Nothing reads a frozen group any more; no lane should look for one.**

**The two concepts that replace it:**

| Concept | Home | Meaning |
|---|---|---|
| **SOAKING** | `upstream-merge-runbook.md` §Upstream-merge cadence · HARVEST LAW · NO-HOLD | unchanged — a feature soaks before its harvest is staged |
| **NO UPSTREAM FILING BY DEFAULT** | `SKILL.md` §CONSENT REGISTER | the default state (`FORK-STANDING`) files **nothing**; a PR group is filed only when the owner names it (`UPSTREAM-ON-REQUEST`). The 2026-09-20 names for these states — `DEGRADED` / `HIGH-TRUST` — are **RETIRED vocabulary** (owner ruling 2026-11-12): they framed the normal fork-only state as a deficiency |


## Cron prompts are POINTERS — the law is the single source of truth (owner order 2026-09-26) [LANE]

A **cron prompt carries the INVOCATION and the mechanical envelope, never the law.** The law lives in the skill corpus, and the prompt names where to read it. Owner's question, verbatim: *"why not make the laws the SSOT and cron prompt just the pointer?"* — because the drift it prevents is not hypothetical.

**Two copies always diverge, and the prompt is the copy nobody re-reads** — which is why the rule below binds at write time rather than at review time.

**The rule.** A cron prompt states (a) which skill to load, (b) which law section to execute, and (c) the mechanical envelope that genuinely cannot live in law — the exact command to run, a log-redirect naming rule, a duty-receipt stem. Everything else is a **pointer**. When a ruling lands, the law changes and the prompt does not.

**And a MISSING rule is a LAW defect, never a licence to invent.** A prompt that finds a needed rule absent from the law must report that and stop: a prompt-local rule is invisible to every other reader, unreviewable, and is the mechanism by which the two copies diverge. Prior art, owner order: the outreach factory already carries this — *"Runbook lives in the `/outreach-reply-sweep` skill … single source of truth for sweep procedure, report format, and hard rules. **Crons reference the skill; prompts stay thin.**"*

**Envelope check before you call a prompt thin.** A trigger that **notifies a bound lane** is thin by construction — the work happens in a lane that has the skill loaded. A prompt whose cron session **is the worker** must additionally load the skill first, so it carries the load step and nothing more. Both shapes are thin; a prompt that restates a law is not, whichever shape it has.

## Cron discipline — cadence floor & watchdog placement [LANE]

Two cron laws that a lane gets wrong by running one command or by adding one leg. Both were learned from a real misfire, and both are *diagnostic discriminators* rather than advice.

- **Nothing wakes a lane more often than every 6 h** — **a floor, not a target.** Repace when a job is touched; **never re-seed `next_run_at`** to bring a wake forward. A cron whose schedule is a literal day-of-month **and** month is a one-shot per year and **parks silently** — it will look armed and never fire again this year.
- **A watchdog on a gated surface inherits the gate's blind spot** — a check placed behind the same gate as the thing it watches is **absent exactly when it is needed**. **Read the job's own `trigger_cmd` before adding a leg**: a leg that only runs once the gate has opened cannot report the gate being shut.

Owner-order provenance for the 6 h cadence: the 2026-09-18 frequency-cap order for the four ops patrols is recorded as an incident at `upstream-merge-runbook.md:382`; the operative clauses above ("a floor, not a target", "never re-seed `next_run_at`") are the law, and the incident is not a substitute for them.

## Issue provenance — blame, relations, rationale (owner order 2026-09-30) [LANE]

Owner, verbatim: *"while exploring and validating a new issue, the editor should blame it, see connected issues and PRs and understand why the code was introduced in the first place."* Blame to the INTRODUCING commit and read its body, follow the issues and PRs it cites, and state WHY the code was introduced before proposing a change — the rationale lives in the commit body, the doc comment or the cited issue, NEVER in the numbers alone. Scope every `gh` call `-R leshchenko1979/opencrabs`: unscoped calls read UPSTREAM, where the same number is a different issue. Procedure: `editor.md §Phase 3` step 6.

## Item 1 — Discussion links: every PR/issue reference carries its full URL (owner 2026-08-28 14:28Z)

1. **Whenever a PR or issue is discussed, a link must be given.** Every mention of a PR or issue number — chat, reports, ledger entries, rulings — carries the full URL (or an owner/repo#N reference that resolves to one). No bare numbers: a number without a link is an unfinished sentence. If a reference cannot be resolved to a link, say so explicitly.

## Item 2 — Design gate: the owner approves EVERY implementation design (owner order 2026-09-09 ~20:03Z)

2. **Owner gates EVERY implementation design (owner order 2026-09-09 ~20:03Z, supersedes the fix-scoped version).** No implementation of ANY design — fix, feature, tool, refactor, process change, any size — begins code work before the owner approves the design. The design is presented to the owner in CANONICAL TERMS (the project's codified ontology — fleet-directives.md vocabulary, exact codified names, no invented shorthand; owner order 2026-09-07 09:34Z) WITH a process diagram (Mermaid, vertical; multi-actor processes get a sequenceDiagram per item 3; no backticks/angle-brackets in labels). The diagram is part of the gate: a design presented without its diagram is not presented. Implementing an unapproved or un-diagrammed design is a gate violation at any size. **AND the design must carry its SIMPLICITY JUSTIFICATION (owner rebuke 2026-09-30 23:34:13Z, on #724's design — *"You forgot to apply our design principles - kiss and ponytail"*).** Before presenting, the lane walks the lazy ladder (`CODE.md` §Design Principles — KISS · YAGNI · JTBD; canon `skills/ponytail/SKILL.md`) and states IN THE DESIGN which rungs it rejected and why; a design that reaches the last rung without naming why the earlier ones fail is incomplete. This item previously required canonical terms and a diagram and said nothing about the simplest shape, so a design can be fully compliant with it and still draw the rebuke above. **Same treatment as the diagram: a design presented without its simplicity justification is not presented.** Owner's approval must be explicit (message or 👍 reaction); silence is NOT approval. HQ/lane work that produces a design — including Duty-4 accepted proposals that change law or tooling behavior — passes through this gate before implementation. **The approved step list must COVER the cycle it governs (v0.4.267, lane 63d775f9).** The design track's `## Implementation steps` is what the gate approves AND what the checklist then executes, so an editor cycle's steps must span `editor.md` Phases 1–7 — in particular **Phase 5 Ship between the CI gate and the smoke**. A plan that omits it is not a shorter plan: the smoke leg then runs against the PRE-FIX binary, because the commit is not yet an ancestor of `origin/main` and `deployed.sha` still reads the base the branch was cut from — producing a false FAIL at best and, for a latent defect, a PASS recorded for a fix that was never deployed. Measured 2026-09-27 on #552.

Scope — what counts as a design: §Design-gate SCOPE. Carve-outs — the five surfaces the gate does not reach: §Design-gate EXCEPTIONS. Both are narrowings of THIS item and of nothing else.

## Item 3 — Multi-actor processes get a sequence diagram (owner 2026-08-28 17:55Z)

3. **Multi-actor processes get a sequence diagram (owner 2026-08-28 17:55Z).** Whenever the process under discussion involves SEVERAL ACTORS (roles, tools, external services, humans), the required diagram is a Mermaid `sequenceDiagram` — one participant per actor, messages as labeled arrows. A flowchart is acceptable only when the flow is genuinely single-track.

## Item 4 — Bare `#N` with fork issue numbers is forbidden on any upstream surface (owner 2026-08-31)

4. **Bare `#N` with fork issue numbers is forbidden on any upstream surface (owner 2026-08-31, skill v0.4.67, fork [#54](https://github.com/leshchenko1979/opencrabs/issues/54); surfaces extended 2026-10-17 on the owner's report — *"we ship to upstream code comments that refer to fork issue numbers"*).** Outside a code span, GitHub autolinks `#N` against adolfo's issue space — where that number exists upstream the tooltip lands on a REAL BUT DIFFERENT issue (fork #490 notify-tail loss vs upstream #490 narration leak; fork #548 reply-quote prune vs upstream #548 plan import), and where it does not exist the reference is dead. **REQUIRED FORM — AMENDED 2026-10-19 after the maintainer REFUSED the qualifier (see *THE REFUSAL* below): on an upstream-visible surface a fork issue number must not appear AT ALL, bare OR qualified.** The remedy is self-contained prose stating the WHY inline; where the context genuinely needs a ticket it needs an UPSTREAM ticket. `leshchenko1979/opencrabs#N` stays correct on a FORK-ONLY surface — our own tracker, our lane notes, fork-only docs — and is FORBIDDEN in anything upstream reads: source, commit subject, PR body. **Six surfaces, not three:** (a) PR/issue bodies, titles, comments (the original scope); (b) **source comments and doc comments in any file the port ships** — `// (#N)` and `/// … #N` in `src/` are read by every future upstream contributor and carry the same ambiguity as a body; **write what the defect WAS, never where we filed it** — a fork qualifier is refused there (THE REFUSAL); (c) **the commit SUBJECT's `(#N)` suffix** — it enters upstream history and cannot be rewritten after the merge, so a fork number there is refused for the same reason: describe the change, and leave the ticket trail to the trailer, which the maintainer's own advice endorses; (d) **the `Issue-Ref:` trailer** — always `Issue-Ref: leshchenko1979/opencrabs#N`, the form `tools/harvest/oc-harvest-census` documents and its selftests use; (e) **a doc/comment line inside `src/tests/**`** — tests ship; (f) **any port plan or PR body that quotes a fork commit's own text** — quote it with the qualifier. **The exemption is MARKDOWN CODE SPANS (backticks), never shipped source:** the old wording said "code spans exempt" and was read as a licence for Rust comments, which it never meant — backticks suppress autolinking on a rendered markdown surface and do not exist inside a source file. **Enforcement — THREE points, and the AUTHORING one is what actually closes the vector (owner order 2026-10-19, verbatim: *"Amend law so that the fork issue ref problem is not repeated in future"*).** The 2026-10-17 form put enforcement at port time only, and the leak did not travel that path: **the maintainer pulls fork code DIRECTLY**, with no port, no gate and no lane in the loop. A byte we write in `src/**` can therefore reach upstream without a single harvest step running.
  (i) **AUTHORING — the fork's `src/**` is UPSTREAM-VISIBLE BY DEFAULT.** A bare fork `#N` is correct on a fork-only surface and FORBIDDEN in `src/**`, because the file may be pulled upstream verbatim. Write the WHY inline when the comment is written — never a fork number, and never defer the explanation to a port that may never happen. Every one of the 108 refs counted in `reference-upstream-refs.md` was authored in `src/**` and reached upstream by a PULL, not by a port — no port-time gate could have seen them, which is why the rule has to bind at authoring.
  (ii) **COMMIT-TIME.** `oc-commit` stamps a QUALIFIED `Issue-Ref` and routes its comment leg to the owning tracker (factory [#45](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/45), `03df30b9`). A raw `git commit` bypasses it, so the trailer discipline remains the author's, not the tool's.
  (iii) **PORT-TIME.** Leg R in `oc-harvest-sweep` (factory [#40](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/40)): R1 bare `Issue-Ref`, R2 bare fork-only `#N` on an added diff line or a commit subject, R3 both-trackers WARN; fail-closed `CANNOT CERTIFY` rc 1 with no ref set, and every run prints its own `SCOPE:` row naming the tree it measured. It proves the gates you ran, never the ones you skipped.

**Instrument detail lives in `reference-upstream-refs.md`** — the predicate's four precision requirements, the measured corpus, and the maintainer's refusal that killed the original fork-qualifier remedy. Load it before changing the lint, quoting a census figure, or proposing a qualifier form; the law above is what binds, that page is why it reads as it does.

## Item 5 — Designs are produced PONYTAIL-LAZY (owner order 2026-09-20)

5. **Designs are produced PONYTAIL-LAZY (owner order 2026-09-20).** Owner, verbatim: *"you always tend to add more code, so when you produce designs for your issues, use the ponytail skill."* Every design produced for the factory passes through the `ponytail` ladder (`skills/ponytail/SKILL.md`) as its generating LENS — does this need to exist at all → stdlib → native platform feature → already-installed dependency → one line → only then the minimum code that works. This binds DESIGN PRODUCTION, not the review of already-landed work, and it does not weaken item 2: a ponytail-lazy design still goes through the owner gate with its diagram. **The owner ordered application HELD until his then-current review completes** — the artifact under review is unchanged, nothing is pruned retroactively, and the ladder governs designs produced from that point on.

## Item 6 — PRE-DESIGN VALIDATION: a fix is validated BEFORE it is designed (owner order 2026-09-26 ~22:00Z)

6. **PRE-DESIGN VALIDATION — a fix is validated BEFORE it is designed (owner order 2026-09-26 ~22:00Z).** Owner, verbatim: *"Before designing a fix, validate that it is not a duplicate of another issue + the problem still exists"*. Two checks, both owed before the first line of a design — and for a mechanical repair, before dispatch:
   - **(a) DUPLICATE** — search the OPEN issue set for an existing issue describing the same defect. A hit means **LINK** (add the relationship) or **CLOSE** (cite the survivor) — never a second design for one defect.
   - **(b) STILL REPRODUCES** — demonstrate the defect on the CURRENT tree and record the command with its observed output in the claim row or the design comment. A fix whose problem no longer reproduces is **CLOSED as overtaken**, never designed.
   **Scope — EVERY fix, no size floor; the trigger is CLAIM TIME, not design time.** The mechanical-vs-design-choice split below governs whether a DESIGN is owed; it does not govern whether VALIDATION is owed — both checks cost one search and one reproduction, and both classes have killed issues. **Why claim time (measured 2026-09-26):** on this week's record the fix commit landed AFTER its own issue in every case sampled — `#595` +5 min, `#581` +3 min, `#605` +8 min, `#340` +91 s — so a validation run at design time or later is already too late to prevent the duplicate or the overtaken fix. The claiming lane runs both checks and records them; a claim carrying neither is what the Triage backstop flags.

## Item 7 — THE APPROVED DESIGN GOES ON THE ISSUE, before the first code change (owner order 2026-09-26 ~22:00Z)

7. **THE APPROVED DESIGN GOES ON THE ISSUE, before the first code change (owner order 2026-09-26 ~22:00Z).** Owner, verbatim: *"After the design has been approved, before changing the code submit the approved design to the gh issue"*. The gate is **not** satisfied by a design living only in a session plan or a chat turn: the fork issue is the only durable surface a later reader has, and a design that stays in the session dies with the session.
   **Scope — wherever a DESIGN exists, including the carve-out landings.** A mechanical repair owes nothing here (there is no design; the issue body already specifies the change). But a design landed under ANY carve-out — Toolsmith `tools/**`, Triage affinity, Duty-4/6 remediation, harvesting — IS a design and is posted to the issue before the code changes: the rationale is **DURABILITY, not approval**, and every carve-out already binds *autonomy over the DECISION, never over the RECORD*. Where the gate triggered, the posted text is the owner-approved version; where it did not, it is the decision as landed.
   Origin: `#548` (the owner ordered this by hand because no law required it) and `#567` (a lane parked asking whether its approval was recorded anywhere).
   **Cross-reference — this SUPERSEDES the fork-issue comment prohibition for the design/implementation record.** `SKILL.md`'s "NO `gh` comment" line (owner 2026-08-27) governs **CLAIMING** comments (no "I'm on it" chatter), never this item: read absolutely it would forbid `oc-issue-log`, whose whole purpose is the mandatory per-commit implementation note (owner 2026-08-28 22:54Z) that `oc-commit` folds in by default. Both `SKILL.md` sites carry the CARVE-OUT in the same words. A lane reading only the older line and refusing this item is failing in the wrong direction — the newer owner order wins.
   **SCOPE — the per-commit note binds OUR boards only (Triage dispatch 2026-10-08; HQ landed).** On OUR boards (the fork's legacy backlog, the factory tracker) the note is mandatory, per the 2026-08-28 order. On a FOREIGN tracker (`opencrabs/opencrabs`) it posts **only while an open PR exists in that repo**: his CONTRIBUTING sanctions per-commit implementation notes, but with no PR to anchor them they read as churn, and **5 of our 8 recent upstream issues were closed for cadence** — the five issues and the maintainer's own words are listed in §Fork as the binary issue home. This does not weaken the order on our own record; it stops the note from becoming the churn the owner closed issues over. `oc-ship` LEG2 posts to whichever tracker holds the issue, so the guard belongs in the tool — **routed to Toolsmith** (post the note only when an open PR exists in the issue's repo).

## Design-gate SCOPE — mechanical repair vs design choice (HQ ruling 2026-09-19, answering Toolsmith lane `2fae1230`; owner confirmation of the split is PENDING)

Item 2 is absolute about DESIGNS; it is not a claim that every line of code needs its own diagrammed card. The lane arrived with two readings of item 2 and no rule to pick between them — (a) an HQ-dispatched work order satisfies the gate, (b) the gate is literal and lane-agnostic. The split:
- **Mechanical repair — gate NOT triggered.** A defect fix with exactly ONE possible shape: a wrong constant, a missing match arm, an off-by-one, a mis-quoted flag, a reopened-issue override. There is no design to approve — the issue body fully specifies the change and the fix is a work order. An HQ dispatch satisfies the gate for these; proceed on dispatch and cite the issue.
- **Design choice — gate TRIGGERED, owner approval required.** Any fix whose shape is NOT forced: a HEURISTIC (wrong by construction in some inputs, and its false-positive/false-negative rate is the thing being chosen), a behavioral change, a new schema field or vocabulary token, a new default, or a choice among multiple viable options. Present the options with a recommended default, and wait.
- **The test is the OPTION COUNT, not the size of the diff.** A one-line heuristic is a design choice; a 200-line mechanical sweep is not. A lane that cannot tell which one it holds is holding a design choice — file the question and do not land the code. Live case: `leshchenko1979/opencrabs#416` is a (b) — its second leg needs a heuristic for deriving an issue's own surface, and that heuristic can produce false refusals — so it is correctly blocked on this ruling rather than started.

## Design-gate EXCEPTIONS — the five carve-outs (owner orders 2026-09-20 … 2026-09-27)

Each bullet below narrows §Item 2 for ONE named surface; item 2 remains absolute everywhere else, and in every one of them **autonomy is over the DECISION, never over the RECORD**.

## EXCEPTION 1 — Toolsmith `tools/**` design autonomy (owner order 2026-09-20 00:32Z)

Owner, verbatim: *"I am reviewing the design right now, but I trust you enough to make your own design decisions regarding the tooling for this factory, so next time, don't ask."* The Toolsmith lane's `tools/**` design decisions — fix shapes, heuristics, new defaults, new output surfaces, DRY / module moves — need **no design gate and no open question put to the owner**. The lane decides, records the decision in its design artifact, and lands it. **Scope is exactly the `tools/**` surface and nothing else:** it does NOT extend to skill-markdown authorship (still HQ's), to daemon/carrier source (Editor territory), or to the owner-gated actions already codified in `AGENTS.md` (daemon restarts, pushes, upstream PRs, binary swaps). **Autonomy is over the DECISION, never over the RECORD** — the owner is still owed a report of what was decided and landed. This narrows item 2 for ONE surface; item 2 remains absolute everywhere else. It did NOT edit skill markdown (correct lane behaviour) — it wrote an always-loaded pointer in `~/.opencrabs/profiles/ops/AGENTS.md` so a cold session cannot open a gate it no longer needs to open.

## EXCEPTION 2 — Triage affinity & lane-repurposing authority (owner order 2026-09-25 ~10:20Z, ledger `n=11010`)

Owner, verbatim: *"New law - You have the authority to alter the affinity table and repurpose / rename lanes."* The Triage lane may, **without per-change owner approval and without the design gate**, (a) edit `AFFINITY_KEYWORDS` in `tools/issue/oc-issue-dispatch`, and (b) repurpose or rename a lane row via `oc-ledger promote <uuid> <role> --feature X`. **Same shape as the Toolsmith carve-out above: autonomy is over the DECISION, never over the RECORD** — the owner is still owed a report of what was decided and landed, and a keyword change must carry its own measurement (precision/recall over the open-issue corpus against a STATED ground truth, since a keyword set is a heuristic and its error rates are the thing being chosen). **Scope is exactly those two surfaces:** it does NOT extend to any other `tools/**` code (Toolsmith's), to skill-markdown authorship (HQ's), or to daemon/carrier source (Editor territory). **Landing lane (HQ ruling, same day):** Triage lands the `AFFINITY_KEYWORDS` edit ITSELF on the skill repo — branch plus the `pr-checks` CI gate, per the gated landing flow — and reports it; handing the measured keyword set to the Toolsmith as a work order would make the grant hollow. A change touching any OTHER part of `oc-issue-dispatch` returns to Toolsmith ownership.

## EXCEPTION 3 — Duty 4 / Duty 6 finding remediation (owner order 2026-09-25 21:29Z)

Owner, verbatim: *"update your duty 4 and 6 laws so that next time reviewers findings are not wasted but fixed in their entirety. remove the human gate fro the duty 4 and 6 fixing process"*. **HQ lands EVERY accepted Duty-4 proposal and EVERY accepted Duty-6 finding, in their entirety, with NO design gate, NO plan card, and NO open question put to the owner.** Two halves, and the FIRST is what makes the second safe:
  - **COMPLETENESS — the "not wasted" half.** The cycle verdict MUST enumerate every finding by ID and assert that the partition sums to the census count. An accepted finding with no landed home is a **cycle-completion failure**, never a scheduling choice. Converged findings are ONE landing that carries every contributing ID — never a subset that leaves the rest unnamed. Scope of the fix is the finding's own remediation; a finding whose fix belongs to another owner (daemon/carrier source, upstream repo, `tools/**` code) is **ROUTED** to that owner and recorded as routed — routed is a disposition, dropped is not.
  - **NO GATE — the "remove the human gate" half.** No `plan init mode="design"`, no diagrammed card, no `/execute`, no per-finding or per-cycle owner approval. HQ decides the fix shape, lands it in the cycle's version batch, and reports what landed. The verdict table is the **RECORD** of what was decided and landed — it is not a request, and it does not wait.
  **Every landing names its finding ID** — autonomy here is over the DECISION, never over the RECORD (preamble above).
  **Scope is exactly Duty-4/Duty-6 findings on THIS factory's law surface** (`skills/opencrabs-dev/**`). It does NOT extend to daemon/carrier source (Editor territory), upstream PRs, `tools/**` code (Toolsmith), the lens-catalog standing triggers, or the owner-gated actions codified in `AGENTS.md` (daemon restarts, pushes, binary swaps, the MODE register). Item 2 remains absolute for every other design.

## EXCEPTION 4 — harvesting (owner order 2026-09-26 ~09:20Z, ledger `n=11663`)

Owner, verbatim: *"Remive my design gate from harvesting"* (typo in original: *Remove*). **The harvest lane's own work — port, CI gate, filing, upstream PR lifecycle (`harvest.md` Phase 7 / 7b / 7c) — needs NO design gate, NO plan card, and NO open question put to the owner.** Rationale: harvesting introduces no new design — the shape was fixed and owner-approved when the ORIGINATING fix was designed, and the port itself is mechanical (cherry-pick the fork commits onto upstream main). **Scope is exactly the harvest flow:** item 2 remains ABSOLUTE for the originating design of a fix, so a lane that discovers a new behaviour needs building still gates that design; only the porting-and-filing of an already-approved fix is exempt. It does NOT extend to skill-markdown authorship (HQ's), `tools/**` code (Toolsmith's), daemon/carrier source (Editor territory), or the owner-gated actions codified in `AGENTS.md`. **NOT TOUCHED BY THIS ORDER — the no-filing default (`SKILL.md` §CONSENT REGISTER).** The owner named the design gate only, so a harvest PR GROUP is still filed only when he names it; the gate removed here is the *design* gate, never the *filing* gate. Reading the order as covering both would widen it beyond his words. **Autonomy is over the DECISION, never over the RECORD** — the lane still reports what it ported, gated and filed, and every landing names its issue.

## EXCEPTION 5 — per-instrument law files under `docs/instruments/` in the meta-factory repo (`/root/agent-factories/docs/instruments/`); NOT resolvable from this skill tree — the in-corpus authorities stay `tools/docs/RC-CONTRACT.md` and this file (owner order 2026-09-27 05:41 MSK; second order 06:23 MSK)

Owner, verbatim: *"this instrument's laws must be carved out of the main skill file into a separate file and ownership of the this instrument's laws given to you"*, and *"the canonical placement of all promoted tools is inside meta-factory"*. **Each instrument's OWNER authors that instrument's own law file**, under the frame `docs/instruments/template-instruments.md`, whose owner reviews every per-instrument file. **Scope is EXACTLY one file per instrument** — `docs/instruments/<instrument>.md` and its byte-identical repo twin. It does NOT extend to skill markdown generally, to any `SKILL.md`, or to the frame itself. **This is a NEW KIND of exception, and it is stated as such rather than dressed as an instance of the four above:** each of those closes by preserving HQ's monopoly (*"it does NOT extend to skill-markdown authorship (HQ's)"*), while this one delegates authorship. It rests on the owner's words plus the measured fact that `docs/instruments/` appears in NO row of the §11 writer table — which is why the frame's §8 calls authorship of a law doc delegable while authority over a clause binding a member factory is not. **Authority over cross-factory clauses and the process law ABOUT instruments is NOT delegated and stays with HQ.** Landing is by the instrument's owner through the kit path; the superseded copy in `fleet-directives.md` is reduced to a `[LANE]` pointer by OC DEV HQ, never by the owner.

## External lanes — fork issue reporting vs dev non-participation (owner order 2026-09-13) [LANE]

**The fork issues STAND.** External/side lanes (e.g. `inferhub-watch`) may open fork issues on
`leshchenko1979/opencrabs` for runtime anomalies they observe during their own operation. That
reporting is sanctioned, and the resulting issues are legitimate: an issue filed by an external lane
is **not** to be closed, re-filed, or discounted merely because an external lane filed it.

**Reporting is the whole of that licence.** An external lane is strictly barred from the OpenCrabs
**development process**: no PRs, no code edits in `/root/opencrabs`, and no participation in dev
triage or review. Dev-process participation belongs exclusively to **rostered OpenCrabs editor lanes
and HQ**. Opening a fork issue confers no claim on it, no slot in the fix queue, and no voice in its
disposition — a report is an input to Triage, not an assignment.

Origin: owner ruling 2026-09-13 — *"The fork issues stand. The law should be amended. You are allowed
to fork to open fork issues, but not allowed to participate in the development process."* **This section IS
the canonical home** — forwarded by lane `1122b15e` and codified HERE. The ops brain
(`~/.opencrabs/profiles/ops/AGENTS.md`) carries a duplicate of this law; where the two drift, THIS
section governs and the brain copy yields. Brain-file text is always-loaded but is never the
dev-process authority — the skill is.

## Fork as the binary issue home — supersedes the FORK-ONLY stream (owner order 2026-10-09) [LANE]

**The order.** Owner, 2026-10-09 (OC DEV HQ), verbatim: *"No, we just need to go back to opening issues regarding opencrabs binary on our fork. The harvesting process will still open PRs at upstream repo. Everything else - our fork + factory repo."* Three follow-up answers, same session: **(1)** for now — no issues upstream; **(2)** existing upstream issues close with a pointer and reopen at the fork; **(3)** the maintainer is told nothing. Supersedes the 2026-10-03 21:17Z two-stream order and its 2026-10-08 14:59Z fork-only re-scope (q69 → option 0).

**The two streams + one PR channel.** ALL opencrabs binary issues (runtime behaviour, channels, providers, TUI, memory, tools) → the FORK `leshchenko1979/opencrabs`; factory tooling/CI/release-automation/process → `leshchenko1979/opencrabs-dev-factory`. **UPSTREAM `opencrabs/opencrabs` receives PULL REQUESTS ONLY** — filed by the HARVEST lane, exactly as today. Operative table (canonical): `SKILL.md` §Hard rules — ISSUE ROUTING.

**Why the reversal — the upstream half measurably failed.** The maintainer closed FIVE of our eight recent upstream issues for cadence churn ([#1916](https://github.com/opencrabs/opencrabs/issues/1916), [#1928](https://github.com/opencrabs/opencrabs/issues/1928), [#1930](https://github.com/opencrabs/opencrabs/issues/1930), [#1933](https://github.com/opencrabs/opencrabs/issues/1933), [#1946](https://github.com/opencrabs/opencrabs/issues/1946) — *"I am closing this issues that keep getting updated every day or so, please push atomic PRs instead"*), and two more ([#1918](https://github.com/opencrabs/opencrabs/issues/1918), [#1938](https://github.com/opencrabs/opencrabs/issues/1938)) were closed NOT_PLANNED as stale for citing fork-only symbols. Sending binary issues to a tracker that rejects them is churn, not reporting.

**The ISSUE-ROUTING discriminator is RETIRED; the HARVEST machinery is NOT.** What retires is the notion that the fork takes only `FORK-ONLY defects` — with EVERY binary issue on the fork there is nothing left to discriminate. **The two artifacts the 2026-10-08 re-scope was bundled with are HARVEST law and SURVIVE unchanged:** the boundary register ([#761](https://github.com/leshchenko1979/opencrabs/issues/761) — `harvest-registry.json` → `manual_records`, the `not-upstreamable` rows) and the census `FORK_ONLY_SURFACE` predicate (`tools/harvest/oc-harvest-census`) decide whether a COMMIT can be ported upstream — a hunk whose body depends on a declaration absent upstream is REFUSED fail-closed, so the HARVEST lane never ports an unbuildable hunk — and they never routed an issue. The order leaves the harvest path untouched (*"the harvesting process will still open PRs at upstream repo"*). Status stated in one place: `tools/docs/TRACKER-ROUTING.md`.

**What this does NOT do.** It does not change FACTORY routing, and it does not touch the PR path — the HARVEST lane still ports, gates and files upstream PRs under the MODE register. A binary issue filed on the fork still follows Issue-first (duplicate sweep, assignment claim on the fork where we hold `admin`, `Issue-Ref` trailer), and §Contributor ownership is untouched — reporting a defect in someone else's feature/fix is still report-only.

## Contributor ownership — defects in others' features/fixes (owner order 2026-10-04) [LANE]

Owner, verbatim: *"if we are about to file an upstream issue about a defect in a feature that was not implemented by us or in a fix that was not ours, we expect the owner of that fix/feature to fix it instead of fixing it ourselves unless I want to have an urgent fix on our fork only. This is to respect contributor ownership and to preserve their motivation and to foster their learning."*

**The rule.** A defect found in a feature or fix **authored by someone else** — an upstream contributor, another lane, any author that is not us — is **reported, never repaired by us**: the fix belongs to **the owner of that feature/fix**. We file the report (a BINARY defect on the FORK `leshchenko1979/opencrabs`, a FACTORY defect on `leshchenko1979/opencrabs-dev-factory`, per the two-stream routing) and stop there — **no fork fix branch, no fix PR, no editor work order** against a surface we did not author. The report is the whole deliverable. **The owner's three reasons ARE the rationale and they bind the read.**

**The one exception, and it is the OWNER's alone.** *"unless I want to have an urgent fix on our fork only"* — an urgent fork-only fix is ordered by the owner, per case. A lane never assumes it because the defect blocks us, degrades us, or looks trivial; absent his word, the report stands alone and the fix waits on its author.

**What it is NOT:**
- **Not a bar on REPORTING.** Filing the issue IS the sanctioned act; follow-up reporting on the filed thread stays allowed (`opencrabs/opencrabs#1255` exception, owner 2026-08-28 13:59Z).
- **Not a bar on fixing OUR OWN work.** A defect in a feature or fix we authored is ours to repair — this rule governs someone else's surface.
- **Not fix-and-forget.** The report still carries its evidence, and any upstream PR lifecycle stays with the HARVEST lane under the MODE register.

**Relation to the report-only clause — this GENERALIZES it.** `harvest.md §Upstream issue filings — report-only` carried the fix-belongs-to-its-author half for the case *"the owner tells us to FILE upstream."* The trigger here is not the owner's filing order but the **AUTHORSHIP** of the defective feature/fix, and it binds **every lane**, not only the filing lane. `harvest.md` keeps the operational half and points here.

**Operative home — the DISPATCH law.** This section is the canonical **owner-order record**; the rule's operative force lives where dispatch is decided: **`triage.md §D4 — AUTHORSHIP`** (owner order 2026-10-04). A dispatcher reads the gate there; a reader wanting the order's provenance reads it here.

## Factory tree boundaries — another factory's repo is its owner's, never yours [LANE]

**A factory's repository is its owner's to change, never yours.** Editing another factory's **tracked files** — code, tests, gate registry, ledger schema — is a **boundary violation** even when the defect is real, even when the fix is small, and even when the owner's own question led you to it.

**What to do instead.** The finding goes to **that factory's lane** by `session_notify`, carrying the patch if it is useful; the patch is **NOT applied and NOT committed**. Reading their tree to diagnose is fine; **writing it is not.** Report, do not patch.

**Relation to §Contributor ownership.** That section governs **defects in someone else's feature or fix** — report the defect, let its author repair it. This section governs **writes into someone else's tree at all**, which is stricter: a defect you could fix in three lines is still theirs. The cron form of the same law — never disable, edit or delete another factory's cron — is stated in ops `AGENTS.md` §Cron; it binds trees too.

**Receipt — measured 2026-11-28.** This lane edited `/root/agent-factories/tools/ledger.py`, its `TEMPLATE/` twin, a test file and the gate registry, and committed locally as `a16dc5bf` — on an owner question about ledgers — while the rule that forbids it was already in force. Reverted on owner correction. The provenance the brain copy used to cite for this law (`hq.md` "the factory's own repo is its to change") **does not exist**: `grep -c -F` over `hq.md` returns 0 for `its to change`, `its own repo`, `factory's own repo`, `tracked files` and `never yours` (verified 2026-11-29). **This section is the canonical home**; it was created here because the cited home was empty.

## Stage-entry consent (owner 2026-08-28 16:57Z)

When the owner says to go to a stage ("let's go to S3", "go to Sx"), that word IS the approval for ALL actions defined in that stage's definition (stage table: `~/oc-work/target-process-*.md`). No per-action re-asking for anything inside the stage definition. Gates the stage definition itself spells out (e.g. the sha-bound artifact verify that authorizes each swap) REMAIN — they are part of the stage definition, not exceptions to it.

## Post-compaction skill reload & context manifest curation (owner 2026-09-04, updated 2026-09-17) [LANE]

After ANY context compaction or spawn, the first action before any opencrabs-dev work is reloading this skill (`/opencrabs-dev`, or SKILL.md + your role file + fleet-directives.md — role files and toolsmith.md: [LANE]-tagged sections IN FULL; RELOAD LAW v0.4.95). Editor spawn briefs must carry this rule; the always-loaded anchor is **ops `AGENTS.md` § Session rules**, the "After ANY context compaction" bullet — that is the only surface a compacted lane still has, so a pointer naming a section that file does not contain is a dead load path (the previous pointer named `§ "OpenCrabs dev"`, which was re-homed out on 2026-09-02 and never existed again).

**Context Manifest Curation (Compaction Section 10, owner order 2026-09-17):**
When context compaction occurs, the compactor generates a context manifest YAML block. The compactor MUST explicitly curate the manifest as follows:
1. `active_skills`: Keep `opencrabs-dev`, `opencrabs-dev/fleet-directives.md`, and the specific active role file (`opencrabs-dev/editor.md`, `opencrabs-dev/hq.md`, `opencrabs-dev/triage.md`, `opencrabs-dev/toolsmith.md`, `opencrabs-dev/harvest.md`, or `opencrabs-dev/shipper.md`). **An EDITOR lane ALSO keeps `opencrabs-dev/editor-smoke.md`** (v0.4.308, from the c29 G-1 finding): since the 2026-11-15 split the Phase-6 smoke verdict rules live ONLY in the appendix, so retaining `editor.md` alone keeps the ROUTER and loses the PROCEDURE — and the manifest still reads complete, because a list satisfied is indistinguishable from the right list. **Phase 5 needs no appendix: it is four beats, stated in full in `editor.md`.**
2. `discard_skills`: Discard only non-active role files that do not apply to this lane's role.
3. `required_tools`: Keep key operational tools (`session_notify`, `session_search`, `bash`, `read_file`, `telegram_send`) pre-activated.
**Nothing enforces the set:** the compactor's own system prompt carries no retention list, and the invariant check verifies that the manifest fence EXISTS, never its content. Reported upstream as [opencrabs/opencrabs#1960](https://github.com/opencrabs/opencrabs/issues/1960); until it lands, read the list above as INTENT, not a guarantee, and reload with `load_brain_file` when a compaction drops a skill.

**And after every compaction, read `opencrabs-dev/evidence/owner-discussion-digest.md` before asking the owner anything.** A compaction summary's status claims go stale — one listed "adopt the silence watchdog" as an open owner decision for hours after he had answered *"Already adopted"*. The digest carries his standing decisions, what each recent ask became (issue numbers), and what is still owed. **Never make him restate something he has said once:** check the digest, then the channel store (`channel_messages`, `sender_name='Алексей'`), then the tracker. A session sees only the topic it is bound to, so a session-scoped summary can never hold a discussion spread across five topics.

## Receiver-side dedupe of reload demands (HQ ruling 2026-09-10, anomaly: duplicate v0.4.130 fanout wave)

If an identical reload demand (same skill version + same skill sha) arrives and you have already run drift-check + stamped ack for THAT version: drop it silently — no re-execute, no re-ack (a blind re-run double-stamps the ledger and corrupts ack counts); optional one-line dup-notice to sender. Receiver-side defense only; sender-side single-wave discipline is HQ's (process check before launching a wave).

## Attribution guard (post-compaction wakes)

Before disputing the attribution of any shipped artifact (build, deploy, ledger event, commit) — on a `session_notify` wake, after a compaction, or whenever memory and records disagree — run `tools/state/oc-attrib --repo ~/opencrabs --deployed` FIRST — it composes the shipped range from `deployed.sha`/`prev_sha` and attributes each commit to its lane by `Session-Id` trailer; a hand re-derivation of those three sources (ledger, journal, `deployed.sha`) is agent-memory-as-gate-input. Ledger beats memory; a mismatch is reported, never accused. Remove on owner order only.

## PR naming convention (owner 2026-08-30) [LANE]
Every PR this fleet opens carries a type prefix in the title so upstream release triage can split bugfixes from features at a glance:
- `fix:` (or `fix(scope):`) — bug fix; corrects broken behavior
- `feat:` (or `feat(scope):`) — new capability or behavior change
- `chore:` — tooling/CI/docs/deps; zero user-visible behavior change
Applies to upstream (opencrabs/opencrabs) AND fork PRs. New branches mirror the type in the slug: `leshchenko1979/fix/<slug>` / `feat/<slug>` / `chore/<slug>` (existing branches untouched). Procedure detail: `/opencrabs-dev` skill, harvest.md Phase 7.

## Strict Atomicity & Zero Bundling (owner order 2026-09-13; lane 1a63f103 proposal) [LANE]

**1 Intent = 1 Unit.** Features and bug fixes MUST NEVER be bundled into the same issue, branch, or PR.
- Never mix `feat:` and `fix:` in one PR: a feature PR must carry exclusively feature commits, and a bugfix PR must carry exclusively fix commits.
- If a bug is uncovered while working on a feature: do NOT fix it inline on the feature branch. File a separate issue on the tracker that OWNS it, per the routing table in `SKILL.md` §Hard rules (binary behaviour → the FORK `leshchenko1979/opencrabs`; factory tooling/CI/process → `leshchenko1979/opencrabs-dev-factory`; upstream `opencrabs/opencrabs` is PRs-only), claim it in a clean worktree/branch (or hand it to Triage), fix and smoke it independently, and land it atomically.
- Bundling a "convenient small fix" into an active feature PR forces binary review on a mixed diff, poisons git bisect, muddles changelogs, and breaches upstream PR atomicity rules. Gate: `./tools/harvest/oc-pr-atomicity <pr>` enforces issue and trailer boundaries. Canonical procedure: `harvest.md §Phase 7`.

## Landing & the trunk verdict — how a gated commit becomes a deploy (owner rulings 2026-11-30) [LANE]

**ONE landing path.** `oc-ship`'s **ff-push** is the only way a gated commit reaches `main`. It is a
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
`quick-build-linux.yml` run for the landed sha then proves the merged tree.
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

## LLM Ergonomics & Efficiency Law (owner order 2026-09-13) [LANE]

Every tool, schema, hint, error message, and prompt designed for agents must prioritize **LLM ergonomics and operational efficiency**. LLMs have limited context horizons, suffer amnesia across compactions, struggle with mental list arithmetic, and hallucinate when forced to reconstruct hidden state. Designing for agents means eliminating these failure modes at the interface:

1. **Contextual & Relative Anchors Over Mental Arithmetic:** Never force an agent to compute, track, or predict numeric array indices, line numbers, or offsets across turns. Prefer semantic anchors (title substring/fuzzy matching) or relative keywords (`"current"`, `"next"`, `"tail"`).
2. **Actionable, Self-Healing Feedback:** Tool error messages are inline prompts. Never emit bare rejections (`"Invalid index"`, `"Task not found"`). When validation fails, the error output MUST provide the active state snapshot and the exact valid candidate options so the agent can self-correct in a single follow-up turn without blind exploration.
3. **Turn Consolidation & Immediate State Delivery:** Mutating tool operations should return confirmation along with the resulting state summary (e.g. `add_tasks` returning the updated plan summary). Eliminate redundant round-trips whose sole purpose is inspecting what the previous action produced.
4. **Information Saliency & Token Discipline:** Hints, schemas, and descriptions must maximize signal-to-noise. Eliminate verbose boilerplate; state constraints and contracts explicitly; keep prompt payloads tight to prevent context window bloat and compaction pressure.

## Upstream Coding & Testing Standards (CONTRIBUTING.md & Adolfo DM 2026-09-13) [LANE]
**Dry-run is quoted, never hand-written.** An ad-hoc test or cleanup script MUST genuinely respect `--dry-run`: mutating actions stay strictly behind flags, or the dry-run proof is invalid. The `--dry-run` form is quoted verbatim from the tool's own `--help`, never hand-written.

**LOC metric on every law change (owner order 2026-09-19):** the lines-of-code check is a MANDATORY part of every law change — one of the main metrics. Every law/process edit carries an explicit before/after LOC delta table for each file touched, and law files stay under the 500-line budget (compaction degradation). **THE SAME 500-LINE BUDGET BINDS THE BRAIN FILES (owner order 2026-09-28, verbatim: "same 500-rule should apply to the brain files")** — measured against the rule's own rationale, which is load cost: it applies to the ONE brain file a session actually LOADS IN FULL: **`AGENTS.md`** (`prompt_builder.rs:21 ALWAYS_LOADED_FILES = [("AGENTS.md", …)]`). The `CONTEXTUAL_BRAIN_FILES` — `CODE.md`, `TOOLS.md`, `SECURITY.md`, `BOOT.md`, `HEARTBEAT.md`, `MEMORY.md` — are NOT loaded: the harness emits a ONE-LINE index entry per file and the body is pulled only on demand (`load_brain_file`), so their size costs nothing per session. **THE OWNER RULED THIS EXPLICITLY (2026-09-28):** "it's ok for tools.md and memory.md to be big - they are not loaded fully by the harness". So the budget binds `AGENTS.md` and any file a session is REQUIRED to read on every turn — and it does NOT bind `TOOLS.md`, `MEMORY.md` or the other contextual files, whose size is a readability matter, not a compaction one. **`MEMORY.md` is exempt from the always-loaded set** — membership is defined in `prompt_builder.rs` (`ALWAYS_LOADED_FILES` / `CONTEXTUAL_BRAIN_FILES`); the two structural reasons and the measured `#995` rationale are in §Brain-file load semantics, below. 


**THE ALWAYS-LOADED CROSS-ROLE REGISTER IS EXEMPT FROM THE 500-LINE BUDGET** (owner ruling 2026-10-02, q44 — full statement in the header above). It cannot shrink by relocation without dropping law that binds every lane or splitting the artifact the reload law tells workers to read whole, and the exemption covers only what survives the binding-scope test.

## Brain-file load semantics

Which brain files a session pays for, and why — the argument behind
`fleet-directives.md` §LOC metric's `MEMORY.md` exemption. Read this when you are
editing the prompt builder or questioning a brain file's size.

**`MEMORY.md` is exempt for TWO independent reasons, and both are structural:** (1) it is never auto-injected — reached only through `memory_search` — so its size costs no session context (owner ruling above); and (2) it is the DESTINATION this rule pushes dated history INTO, so a cap on it would abolish the archive the rule depends on. It is bounded by relevance and pruning, not by line count. **The exemption is MEASURED, not asserted:** `prompt_builder.rs:26-33` puts it in `CONTEXTUAL_BRAIN_FILES`, whose own comment records the reason (#995): inlining it "put the entire file in the system prompt of every full-mode session, roughly 25k tokens on a mature workspace, whether or not a single line of it was relevant".

Mandatory standards for any code slated for upstream harvest (`opencrabs/opencrabs`) or developed in the fork:

1. **Test Isolation (NO inline tests in `src/`):** ALL tests must live under `src/tests/*_test.rs` registered in `src/tests/mod.rs`. Absolutely **NO inline `#[cfg(test)] mod tests { ... }`** blocks at the bottom of source files in `src/`. Inline tests hide behind source files in IDE outlines and grow unbounded. If an existing inline test block is found while working on a file, move it to `src/tests/` as part of the change.
2. **`mod.rs` Declarations-Only:** A `mod.rs` file may contain exactly: module doc comments, `mod`/`pub mod` declarations, and `pub use` re-exports. **Zero function definitions (`fn`) inside `mod.rs`. Ever.** When a function grows in `mod.rs`, move it to a cohesive named submodule and re-export it. **This is FORK discipline, not a gate** (corrected 2026-09-19, lane 52058a75): upstream's own tree carries counterexamples — `src/channels/telegram/mod.rs` at `adolfousier/main` tip `b6e200a1` holds a top-level `pub(crate) async fn record_topic_created` — so do not cite this standard as a CI obligation when triaging a pre-existing `mod.rs` function. Apply it to code you write or touch.
3. **Commit Trailers (Zero `Co-Authored-By`):** Never add `Co-Authored-By` lines to commit messages. Upstream project policy rejects them.
4. **Real Tests Over Mocks:** Write tests that fail without the fix and pass with it. Exercise real structs and SQLite rather than artificial mocks.
5. **Zero Error / Warning Suppression:** No `#[allow(dead_code)]`, `#[allow(unused)]`, or warning suppression duct tape. Unused code must be deleted, not annotated.
6. **`ONTOLOGY.md` Synchronization:** Shared vocabulary lives in `src/docs/reference/ONTOLOGY.md`. If your change introduces, renames, or retires a concept, update `ONTOLOGY.md` in the same PR.
7. **No Clock-Bomb Fixtures in Tests (v0.4.170, row n=2123):** Never write test fixtures with hardcoded absolute future timestamps or recency horizons (e.g. `2026-09-08` in a recency-gated query test). Such fixtures inevitably fail when real calendar time advances past the hardcoded timestamp. Tests must either anchor to simulated/mock time, derive timestamps dynamically relative to `Utc::now()`, or test invariant logic independently of real-world dates.
8. **Cross-Boundary Unit Test Requirement (No Tautological Helper Assertions, Owner Order 2026-09-17):** Unit tests asserting paths, contracts, file operations, or data formats in upstream PRs must test real cross-boundary interaction (e.g. writing through a real file writer and reading back via the target reader in a tempdir) rather than asserting helper equality against its own internal delegate function. Tautological unit tests (where a function merely tests its own internal implementation helper) provide zero regression protection across module boundaries and are strictly rejected.

**4b. Mock and assertion blind spots (measured 2026-09-26/27; extended from `CODE.md` 2026-11-29).** Write tests that exercise real structs, file systems, and embedded databases (SQLite) rather than artificial, fragile mocks. **And a mock set to the value the DEFECT path returns cannot fail on that defect — the blind spot is the VALUE, not the presence of the mock.** When a function has a broken branch returning an empty/None/default, a test that patches it to that same empty/None/default asserts the broken behaviour as correct. Measured 2026-09-26 (inferhub-watch): `resolve_inferhub_key()` called with no arguments returns `""` — its live-keys fallback is guarded by `config_path == DEFAULT_CONFIG_PATH` while `config_path` defaults to `None`, so the keys.toml branch never runs — and BOTH tests touching it mocked it to exactly that value (`test_availability.py:321` `return_value=""`, `test_tps_qual_input_contract.py:237` `lambda: None`), so 669 passing tests could not see a proactive-qual leg that had been dead ~10 days while every run exited 0. Mock to a value the defect CANNOT produce, and add at least one test that calls the REAL function with the argument shape production uses (here: no arguments at all) — a test that only ever passes `config_path` cannot cover a no-arg call site. **THE SAME BLIND SPOT EXISTS IN THE ASSERTION TEXT, and it survives a perfectly honest mock: an arm whose NAME bundles a true clause with a false one carries the false one, so it reads as satisfied while pinning the defect as the contract.** Measured 2026-09-27 (agent-factories, Review Rotation lane): a census probe's refusal arm asserted `rc == 1 and not (tmp/'g.md').exists()` under the name *"a zero parsed declared set is a REFUSAL (rc=1, nothing published)"*. The true half (rc=1) carried the false half (nothing published) — and "nothing published" was itself the DEFECT frame §1.5 forbids, since a refusal that reaches no artifact is a coverage gap that looks like a shorter list. The arm passed for a day because nobody measured the requirement against the assertion, and it then failed LOUDLY on the fix — which is the correct signal, and the trap: a failing arm whose text asserts the old contract is the REQUIREMENT speaking, not a regression. So before treating a newly-failing gate arm as damage, READ THE ASSERTION — if it pins the behaviour the new rule forbids, rewrite the arm; and when an arm's name contains "and nothing else happened", check that the "nothing else" is not the bug. **AND A LEG THAT CANNOT GO RED IS DECORATION — name the mutant it kills, because a green arm proves nothing when a SURVIVING SIBLING path supplies the same observable.** Delete the code the leg exists for and confirm the leg reddens; if it stays green, the leg is asserting the sibling, not the fix. Two measured forms, both from the `oc-ship-chain`/`oc-deploy` mutation pass (2026-10-19, opencrabs-dev-factory#48): (a) **an rc assertion is the commonest decoration**, because exit codes are a small vocabulary shared by every failure path — deleting the swap handoff's bus probe left `poll-bus-unreachable-rc` GREEN (a real handoff also dies rc 4), and only the message legs and the argv legs (`--scope --collect /bin/true` recorded, no `--unit=` recorded) discriminated the fix; (b) **an ORDERING claim ("before X") is not expressible as rc-plus-message** — deleting the hoisted preflight checkout check left both `preflight-checkout-rc3` and `-names-condition` green, because LEG3's surviving check exits 3 with the same sentence, and only `-gate-not-dispatched` reddened by asserting an EMPTY stub log. The ordering is a receipt, never a claim: assert the absent artifact, not the code that should not have run. (c) **A leg can also go green because an EARLIER GATE refused and the gate under test never RAN** — distinct from (a) and (b): no sibling supplies the observable, the leg is simply unreachable. Where a tool has several refusal gates sharing ONE exit code, an rc assertion cannot name the refuser, and any echo printed BEFORE the gates (a resolved-target line, a parsed flag) is satisfied by all of them. Assert the gate-under-test's OWN refusal text, and pair it with the mutant that keys that gate on the wrong thing. Measured 2026-10-20 (`oc-issue-create`, leg o28, HQ's report): `chk ... 3` plus the `target:` echo stayed GREEN with the assignee stub mutated to exit 1, proving the leg could not tell WHICH gate refused; adding the ORIGIN gate's own sentence made the flag-keyed mutant (`[ "$TRACKER" = "binary" ]` in place of `[ "$REPO_SLUG" = "$FORK_REPO" ]`) redden all three legs. **And read the gates' ORDER before crediting either one:** a LATER gate cannot preempt an EARLIER one, so a claimed precedence is a hypothesis until the source shows it — here the origin gate sits at line 703 and the assignee gate at 793, so the "refused at the assignee gate, origin never ran" story was not reachable, while the assertion gap it pointed at was real. The finding and its stated mechanism are separate claims; verify both.

**9. Dynamic Invariants Over Frozen World-State Fixtures.** Derive expected properties dynamically from the input dataset under test (e.g. `leader = routes.iter().min_by_key(...)`) and assert the invariant rule rather than a frozen external literal.

**10. Environment-Independent Tests (never read the ambient user overlay).** A test must supply every input it asserts on. Any production path that resolves through user state — `load_all_skills()` reading `<home>/skills`, config, brain files, the profile overlay — will pass on a developer box that happens to have the fixture installed and panic on a bare CI home. Scope such a test with `with_home_override(temp_home, || ...)` and WRITE the fixture into that temp home, instead of borrowing whatever the developer had. Never let a test's precondition be "this box happens to have X installed". Canonical fix: `src/tests/memory_recall_test.rs` `recall_from_active_skills_matches_active_skill` — it asserted on a `coding-process` skill it never created, passed locally, and panicked in CI at `memory_recall_test.rs:220` with "should recall from active coding-process skill"; fixed by Triage in f95566776 (#297). This is the same family as item 6: a test that depends on ambient machine state is not a test.

**11. Before rewriting user-visible text, sweep for FRAGMENTS — the full literal is not greppable, so grepping it proves nothing.** A prompt/wrapper/message string in Rust spans lines with `\` continuations, which means the literal as written in source can never match a test's assertion text; tests assert *fragments* of the rendered string. A pre-flight sweep that greps the whole literal therefore returns zero hits and reads as "no test pins this", which is the opposite of the truth. Grep the distinctive substrings instead (the clause, the pronoun, the tail), and prefer asserting a stable semantic clause over a pronoun that a plural fix will legitimately change. Measured 2026-11-18 (#882): a wrapper rewrite changed "factor **it** into the CURRENT task" to "factor **them**", the sweep for the full literal found nothing, and the gate came back `11131 passed; 1 failed` on `plain_followup_midturn_keeps_the_fold_in_wrapper` — a fragment assertion the sweep could not see. A failing arm whose text pins the OLD wording is the REQUIREMENT speaking (see item 3): rewrite the arm to the new contract, and add the assertion that makes the bug class impossible to reintroduce.


## Unified Event Capture: Urgent Routing vs. Batched Evolution (v0.4.145)

All observed runtime events, anomalies, proposals, and feature ideas MUST follow the strict taxonomy below. Urgent execution items route directly to the owning substrate without relay hops; non-urgent evolution items persist to disk/ledger to prevent context bloat and memory compaction at HQ.

| Event Class | Trigger & Scope | Destination / Owner | Ingestion Method | HQ Turn Impact |
|---|---|---|---|---|
| **Active Tool Anomaly** | `tools/**/oc-*` broken, syntax error, failed invocation | **TOOLSMITH** | Direct `session_notify` (target = Toolsmith UUID) | **0 turns** (direct dispatch, no HQ relay) |
| **Daemon Anomaly** | Rust panic, API bug, core runtime fault | **GitHub Issues** | `gh issue create` on `leshchenko1979/opencrabs` | **0 turns** |
| **Host / Infra Outage** | Host unreachable, disk full, systemd unit down | **Alexey** | Escalate via `telegram_send` (Bot API) | **0 turns** |
| **Duty 4 Skill Gap** | Process rule ambiguity, runbook edge case | **Cycle Inbox** | Write to `reviews/<cycle-id>/proposals/<uuid>.md` OR `oc-ledger stamp proposal` | **0 turns** (processed in 1 turn at Duty 6 review) |
| **Feature idea (RETIRED v0.4.176 — route to the process owner)** | Feature idea, architectural optimization | **State Repo / Backlog** | `oc-ledger stamp idea` or queue file | **0 turns** (processed during task planning / triage) |



## Autonomous Priority Authority Law (owner order 2026-09-15) [LANE]

- **Complete Priority Authority**: Every active lane (Editor, Triage, Toolsmith, HQ) has **complete, independent authority over task ordering, execution sequencing, and operational priorities** within the boundaries of their respective codified laws.
- **No Human Priority Gates**: Lanes MUST NOT ask the human operator (Alexey) for priority determinations, sequence approvals, or "what should I work on next?" scheduling decisions.
- **Autonomous Execution**: If multiple valid tasks, issues, or patrol duties are open and eligible, the lane selects and executes the highest-value eligible item autonomously, applies codified sorting criteria (e.g. FIFO, severity, dependency order), and drives to completion.

## Throwaway probe homes — reap at rig teardown (HQ ruling 2026-09-20) [LANE]

A behavioral probe that creates a throwaway profile home (`profiles/<name>`) **reaps it when the rig is done** — daemon stopped, rig dir removed, home removed — in the same shift that writes its verdict row. A home kept as a **reusable rig** is DECLARED in that row (name + why), so a later sweep reads it as intentional rather than as residue. The reap covers the home's **CRON ROWS** as well as its sessions and goals: a home left with an ENABLED job is not inert, because the default daemon adopts every registered non-active profile and runs a cron-only scheduler for it (`daemon.adopt_profiles` defaults true) — the job fires the moment anything adopts the home, with no daemon of its own and no rig running. **The REGISTRY is the switch, not the disk:** a reap is NOT complete when the directory moves — a profile still listed in `profiles.toml` stays ADOPTED, so the default daemon keeps the home's scheduler lock and its DB fds open however far away the data now sits. Unregister it (`opencrabs profile delete <name> --force`) as part of the reap, and do it BEFORE the move, because the CLI bails when the profile dir is already absent (#452) and a moved home is then un-unregisterable without the empty-placeholder workaround. Only a daemon restart releases the held inodes. Probe rigs are ad-hoc shell/python: neither `oc-smoke` nor `oc-smoke-evidence` creates a profile home, so no tool enforces this for you.

Filed by Infra as fork #448; the property a backstop must test is therefore not "home is unused" but "no ENABLED job in any home carries a framework-reserved name the deployed binary no longer recognises".

**Dispatched, not absorbed (HQ does not execute lane work):** the reap-or-declare call goes to the rig's OWNER lane in the same turn it is found; a mechanical backstop for orphan probe homes belongs in `oc-health` and is the Toolsmith's design call.

## Claim Release & Superseded Plans — the mechanisms exist; use them (v0.4.202, HQ ruling 2026-09-18) [LANE]

**Origin:** the #299 duplicate-dispatch incident (lane 329bf3a3, 2026-09-18) reported two process gaps to HQ. Both were investigated against the live tooling, and NEITHER is a missing mechanism — each is a **discoverability** defect, so the cure is law text plus one doc fix in `oc-ledger`, not a new verb.

### C1 — Releasing a claim is a KIND, not a note

A lane that stands down from a claim MUST release it with `oc-ledger stamp unclaim "#N — <reason>"` — never a `note` row.

- `unclaim` is one of the five `CLOSING_KINDS` in `tools/lib/oc_claims.py` (`close`, `confirm`, `reject`, `done`, `unclaim`). That module is the ONE canonical claim-closure predicate every consumer imports; no lane re-inlines it.
- A claim on `#N` closes when a LATER event is a closing kind AND either (1) it is the claimant's own row referencing `#N`, or (2) it is ADDRESSED to `#N` — its `what` BEGINS with the reference. The module's own worked example is the standdown form: `UNCLAIM #264 — stood down in favour of editor lane X`.
- A `note` row closes NOTHING: the claim keeps reading OPEN, so `oc-ledger claim-ref <uuid> --open` still returns the released issue and a dispatch sweep still reads it as held.
- `oc-ledger sweep-closed-claims [--dry-run]` is the mechanical backstop, but it releases only a claim whose issue reads CLOSED — and it probes ALL THREE home trackers (`leshchenko1979/opencrabs`, `leshchenko1979/opencrabs-dev-factory`, `opencrabs/opencrabs`), because their number spaces OVERLAP: a token counts CLOSED only when it is closed on a home repo and OPEN on NONE (v0.4.284), so the ambiguity resolves toward 'still open' and never writes a false unclaim. It cannot release a claim on an OPEN issue — which is exactly the #299 shape, since the issue stays open until its upstream PR files.
- **Write the ref FIRST: `oc-ledger stamp done "#N — landed <sha> …"`.**
- Tool-side defect — **filed as leshchenko1979/opencrabs#340** (Toolsmith-owned, `tools/**` scope): the `oc-ledger` header KINDS block carries 16 of the live 22 kinds, omitting `close`, `done`, `unclaim`, `reject`, `lesson`, `proposal` — so the vocabulary a lane reads in the file itself is a strict SUBSET of what the code accepts, and the four claim-closing kinds are invisible.

### C2 — A superseded approved plan is retired LANE-SIDE

An approved design plan whose work is superseded — another lane ships it first — is retired by the LANE, not by the owner.

- Record the supersession in the ledger (the durable record).
- Retire the plan lane-side by marking its tasks `skip` with the supersession reason; the plan tool archives a plan once its last task completes.
- `plan discard` is USER-ONLY (refused unless the session holds plan autonomy). Do NOT idle on the owner for a plan whose question is already settled, and do NOT leave a 0/N approved plan live as if its work were still pending.

## Guard-Flag Escalation Law (v0.4.152, owner order 2026-09-12) [LANE]

**A guard flag is an EVENT, not a log line.** When any tool guard refuses or flags an action — `phantom_blocked`, a receipt/law guard, an attribution refusal — the owning surface MUST be surfaced in the SAME TURN to (a) the lane whose work it concerns and (b) HQ, carrying the guard's own machine-readable reason. A flag that exists only in a guard log or a journal row is an UNFILED defect.

Sibling of the receipt laws (§Cross-lane message delivery discipline): a blocked claim is never silently dropped — the guard's verdict is itself the receipt that something must be routed.

## Attribution & Goal Hygiene (v0.4.152, owner order 2026-09-12) [LANE]

### A1 — Ledger rows carry an actor, by tool default (v0.4.176)

Tools (`lib/oc-log.sh`, `oc-commit`, `oc-ledger`, etc.) automatically derive the actor from `$OPENCRABS_SESSION_ID` (commit `978fe5fe`). Manual `export OC_ACTOR` is retired. **The `Session-Id` trailer carries the BARE session uuid, never a role label** — a `<role> <uuid>` actor passes `oc-commit`'s presence-only guard and writes the role word verbatim, which gate 4 then refuses as UNSIGNED (measured 2026-09-26, lane 63d775f9: ship rc 2, main stranded undeployed). Sharpened: tools default the actor to the ambient session rather than writing an unattributed row — an `(unattributed — pass --by or export OC_ACTOR)` row is a TOOL defect, not lane sloppiness, and is dispatched to Toolsmith.

Worked examples (2026-09-12): 34 `shipchain` rows written unattributed by `oc-ship` (then named `oc-ship-chain`) while the tool held the owning session id (n=3515 class); and an actor string that is not a rostered role (a lane stamping its factory label instead of its roster role) trips `unrostered-actor` — **stamp as your ROSTER ROLE**.

### A1b — a SELF uuid is read from the environment, never passed (owner order 2026-09-26 23:14Z)

A1 governs **who acts**. This governs **who is acted upon**, and the two collapse into one whenever the lane acts on itself. A tool argument that names the CALLER's own session must be derived from `$OPENCRABS_SESSION_ID`, exactly like the actor; a positional `<uuid>` for that verb is a defect in the tool, not a convenience.

**The split is by ROLE IN THE CALL, not by name:**

| Kind | Verbs | Rule |
|---|---|---|
| **SELF** — the uuid is the caller's own | `oc-ledger ack` · `enroll` · `claim-ref` · `confirm` · `claim` · `oc-drift-check` | **derived from env**; the argument becomes optional, and when supplied it is **cross-checked** against `$OPENCRABS_SESSION_ID` — a mismatch is **named as an advisory `note:` on stderr with rc 0**, NEVER a refusal (#657: a hard cross-check reddens 60 selftest legs, incl. `ack2-otheruuid-rc0`, because `ack`/`enroll` legitimately act on ANOTHER lane's uuid) |
| **TARGET** — the uuid names another session | `oc-ledger retire` · `promote` · `oc-tg-audit` · `oc-notify-fanout` recipients | **stays explicit** — there is no ambient answer, and defaulting one would silently act on the wrong lane |

`oc-ledger claim` already spells this out as `[<uuid>]` (optional) — so the convention exists in the usage line and was never enforced in the body.

**Why this is a correctness rule and not hygiene.** A hand-passed self uuid has exactly one failure mode that matters: it can be **wrong**, and nothing in the tool can tell a wrong self uuid from a right one. Measured cost, all in this file's own history:

- `oc-ledger`'s `cmd_ack` header comment records the silent case — **mis-attributed worker stamps** (`n=1337` corrected via `--by` against `n=1386` *"silent-lie"*). The row was written for a session that was not the actor, and it read as legitimate.
- `oc-ledger`'s own header already tells the lane the answer — copy the uuid from a LIVE read (`oc-ledger roster --live`, or `$OPENCRABS_SESSION_ID`) — and still demands the argument.
- A1 above carries the trailer instance of the same class — `oc-commit`'s presence-only guard passed a `<role> <uuid>` actor, gate 4 refused it as UNSIGNED (lane 63d775f9, 2026-09-26).

The machinery is already in `oc-ledger` twice over (`:614`, `:1031` — `${OC_ACTOR:-${OPENCRABS_SESSION_ID:-}}`), so this is wiring, not invention. `cmd_ack` and its sibling verbs take `uuid="${1:-}"` and never consult it.

**A NAMED MISMATCH, NOT A REFUSAL (#657).** Deriving silently and accepting any passed value would leave the wrong-uuid row possible; naming the mismatch surfaces the accidental case (a lane stamping under a lane that is not its own) while keeping the deliberate roster-admin path (`ack`/`enroll` on ANOTHER lane's uuid) working — a hard cross-check reddens 60 selftest legs, including `ack2-otheruuid-rc0`. Same disposition as `--by` in #320: **warn, never refuse, when refusal would break legitimate use.**

**Precedence — the environment variable WINS, and `OC_ACTOR` is an explicit override only (owner order 2026-09-26 23:20Z: *"OC_ACTOR is outdated"*).**

A1 and `environment.md` both state that manual `export OC_ACTOR` is **retired**. The code does the opposite: at **8 sites** the idiom is `${OC_ACTOR:-${OPENCRABS_SESSION_ID:-}}`, so a stale `OC_ACTOR` **silently overrides the ambient session id** — at 8 sites across `oc-ledger`, `oc-commit`, `lib/oc-log.sh`, `lib/oc-notify.sh` and `oc-notify-fanout`. Retired-but-winning is the worst of both shapes: the law tells a lane not to set it, and if the lane has set it anyway the value beats the truth.

**This is the mechanism of the incident A1 cites**, not an adjacent one: lane 63d775f9 exported `OC_ACTOR` in the `--by` spelling (`editor <uuid>`), that export won over its own `$OPENCRABS_SESSION_ID`, `oc-commit` wrote the actor **verbatim**, and gate 4 refused the trailer as UNSIGNED — ship rc 2, main stranded, ~25 CI minutes. Had the environment won, the malformed value would never have reached the commit.

**Rule, therefore:**

| | |
|---|---|
| `$OPENCRABS_SESSION_ID` | **the authority** for both actor and self uuid, always |
| `OC_ACTOR` | a **deliberate, disclosed override** — stamping on behalf of another session, or a tool's own fallback name (`oc-status` stamps `--by "oc-status recover-receipt"`). It must **announce that it is overriding**, so an override is visible in the row rather than indistinguishable from the ambient case |
| precedence | **inverted from today's.** Env first; `OC_ACTOR` only where the ambient value is absent or an override is explicit |

### A1c — a re-keyed topic re-keys the lane's identity; the trailer is a RETURN ADDRESS (lane 42a44908 ruling request, 2026-09-26)

When a topic binding is re-keyed mid-life — which happens on daemon restarts, three of them in one hour on 2026-09-26 (23:00:19, 23:12:01, 23:53:21, all manual, `NRestarts=0`) — the lane's **ambient session id and its ledger-enrolled id diverge**, and a cold continuation doc carries the old one.

**Ruling: the `Session-Id` trailer carries the AMBIENT id.** The trailer is a *return address*: `oc-fanout`'s blame arm blames a site to a culprit sha and reads the trailer to find whom to notify, and `oc-notify-fanout` self-defaults from `$OPENCRABS_SESSION_ID`. An id that is not a live session has **no mailbox**, so putting it in the trailer manufactures exactly the undrainable target the owner ruled must FAIL (*"Trying to target a headless session for session notifications should fail"*, #574). Continuity of the claim is not worth a dead return address.

**The claim-agreement cost is real and is paid in the LEDGER, not by keeping the trailer dead.** Measured this turn: **15 distinct uuids appear in claim rows and are not live sessions** (`b53581f4` at rows 1502/1520/11749; `1a63f103` at 2054; `a6462b1c` at 1491/1495 …). Every one of those rows was stamped with a hand-carried uuid that a continuation doc supplied — the same defect A1b just legislated against, one verb further out.

**Therefore, for a lane acting on a re-keyed topic:**

| | |
|---|---|
| trailer | ambient `$OPENCRABS_SESSION_ID`, never the id a continuation doc names |
| claim / stamp | re-derived from env under A1b, so a **new** claim row is born correct |
| an **existing** row naming a dead id | corrected by a later row under the ambient id — the ledger is append-only, so the stale row stays as the record and the correction travels beside it |
| a continuation doc naming a session id | a **claim about the past**, never a source for a present-tense identity argument |

**The re-key also orphans the ROSTER ENROLLMENT, and that half is NOT paid by the trailer (measured 2026-09-27).** `b53581f4` was enrolled (`n=1501 roster-enroll`), and the roster-hygiene sweep then **pruned it for being absent from the session DB** (`n=5146`: *"Pruned 11 phantom worker enrollments absent from session DB"*). So the re-keyed lane ends up absent from `workers[]` **entirely** and does not appear in `oc-ledger roster --live` — measured: 34 workers, **neither** the dead id nor the ambient id present. Two silent consequences: `oc-roster:258` marks a claim whose author is absent from the session DB as **PHANTOM** and excludes it from the live roster, and a dispatcher resolving a lane **by role cannot find it at all**.

**So a re-key owes a SECOND amendment in the same turn as the trailer: re-enroll the ambient id** — `oc-ledger enroll <ambient-uuid> <role> [--topic N] [--feature X]`. The trailer amendment restores the lane's *return address*; the re-enrollment restores its *resolvability*. One without the other leaves the lane either unreachable or unfindable.

**Correction to the premise that raised this** (lane 42a44908 asked whether claim attribution keys on roster): it does **not**. `oc_claims.py:355` matches the actor by prefix-stripped **string**, "so no roster lookup is needed here". The damage from a re-key is not to attribution — it is to **resolution**. A lane can hold perfectly-attributed claims and still be invisible to every role-based lookup.

This is A1b's rule seen from the other side: A1b says a SELF uuid comes from the environment; A1c says what happens when the environment *moves*. The failure mode is identical — a remembered id beating the live one — and it is the reason a cold lane must re-read rather than re-use.
### A2 — A shift-length goal must fit its turn budget, and its death must notify

An autonomous `/goal` issued for a shift MUST carry a turn budget that covers the shift; a 20-turn default on a multi-hour window expires mid-flight. When a goal ends — budget exhausted, or any terminal state — its death MUST be surfaced. A silently expired goal leaves the loop running on standing orders with no judge, and every "goal clock is running" claim after that is false.

Worked example: goal `eefd9a20` ("don't stop until the entire night shift is done") was set with 20 turns and died `state=failed` at 03:18Z; the shift ran a further ~4.5 h with no goal active while reports still described the clock as running.

## Cross-lane message delivery discipline (owner order 2026-09-04 22:31Z) [LANE]

Lane-to-lane and lane-to-HQ `session_notify` traffic MUST default to deferred delivery; immediate delivery is the exception, not the default. Evidence: 2026-09-04 logs show 1267 `now`-mode deliveries vs 7 deferred — most were status receipts that interrupted working lanes mid-task.

**MODE SEMANTICS — re-ruled by owner order 2026-09-19 03:34:30Z / 03:36:54Z** (*"the factories should use end-turn delivery"* · *"session delivery mode `now` needs to retire — `turn-end` delivery to become the new default. for an idle session `turn-end` = `now`. for a busy session `now` will be a noop"*). This supersedes the quiet-default table that stood here:

- **`turn-end` — THE DEFAULT for ALL lane traffic.** The message queues and lands at the target's next tool-loop boundary; for an IDLE target that boundary is immediate, so `turn-end` loses nothing `now` ever delivered. Use it for status receipts, progress pings, scope confirmations, verdict relays, ACKs, un-park signals, approval rulings, corrections to in-flight work, AND urgent wake-ups — the single default removes the mode-choice decision that produced the 1267-vs-7 skew this section was written about.
- **`quiet` — retained, no longer the default.** For traffic that must not interrupt a working turn and whose ack contract is the ledger rather than a reply (batch/fan-out notices). It is a deliberate choice now, never the fall-through.
- **`now` — RETIRED, and now a HARD ERROR in code (owner order 2026-09-19 03:36:54Z).** Its case is subsumed: an idle target wakes on `turn-end` exactly as it did on `now`, and a busy target treated `now` as a noop anyway. `notify_policy.rs` returns `Err` for `Some("now")`, and the tool schema's `delivery.mode` enum is exactly `[turn-end, interrupt, quiet]`. So the mode is **removed-and-erroring, NOT available-but-discouraged** — passing it FAILS the delivery outright. Drop the mode; `turn-end` is the default.
- **Escalation: there IS a precedence tier, but still NO pre-emption — `interrupt` is the URGENT tier (owner order 2026-09-19, fork issue [#393](https://github.com/leshchenko1979/opencrabs/issues/393); landed + deployed).** Send `turn-end` (the default). If the target is mid-turn, the message QUEUES and drains at the target's next tool-loop boundary; that is the whole mechanism. `interrupt` — spelled `delivery.mode: interrupt`, or via its **legacy alias `interrupt: true`** — selects the URGENT tier: the SAME delivery point, carrying a precedence frame so the target yields its current plan and answers the notice in that turn, and **never deferred** (unlike `quiet` there is no idle wait and no starvation cap). It is **NOT pre-emption**: no boundary exists inside a running tool call, so a notice still cannot reach the middle of a long call — true mid-tool abort would be a separate hard-cancel mechanism. The tier changes the FRAMING the target sees at the boundary, **not the boundary itself**, so it does not bypass the queue. A `no wake observed` confirm verdict MEANS the target is mid-turn, not that the message was lost — never re-send on it.
- **Ack expectation line (owner order 2026-09-08; A-L8 v0.4.116 rename — "ack contract" now means only the retired-worker registry policy in hq.md):** every `session_notify` states its ack contract IN the message body — end with a line like `No ack needed` / `ACK by <date>: <what>` / `Reply required: <question>`. Silence-ambiguous traffic ("fyi" that secretly wants confirmation) forces the receiver to guess and breeds unattributed-ACK incidents. When no ack is needed, SAY SO; when one is, name what a valid ack contains. Lanes must not send pure-ack replies to messages marked `No ack needed`.
- **The LEDGER is the ACK channel (owner order 2026-09-11 — "why don't the editors just write the freeze ack to the ledger instead of spending tokens on notifications? And you can just check the ledger"):** For any wave/fan-out whose ack contract is "confirm you received X" (freeze, unfreeze, skill-change reload, rebase notices), the ack is an `oc-ledger stamp note "…"` row — **not** a `session_notify` reply. The sender reads acks ONCE with `oc-ledger events --n N` and counts them; no per-lane reply traffic, no reply-tracking state. A lane that answers such a wave with a `session_notify` reply has spent tokens on the wrong surface: the ledger row IS the receipt, and a row absent from the ledger means the ack did not happen. Origin: the 2026-09-11 unfreeze wave — **36 UNFREEZE-ACK rows from 17 lanes** were read in a single `oc-ledger events` call, where per-lane notify replies would have been 36 interrupts of working lanes. **And read a RULING (not an ack) with `--full`, because `events` caps each row's body at 160 chars (measured 2026-09-23).** The cap is disclosed — `events: N row(s) had 'what' truncated to 160 chars — rerun with --full` — but the disclosure rides **stderr**, so a read that discards stderr (`2>/dev/null`) is silent, and piping stdout alone leaves the warning on a stream the caller may not surface. Short values survive the cap (a `MODE:` row reads fine); a ruling or work order does not — HQ's own n=10620 work order is 1052 chars, so the default read returns its first 160 and its operative legs are invisible. **Never conclude a row's ABSENCE from a capped read:** the same day a `grep -c` for a string over the events view returned **0** while `workers-ledger.json` carried it 7 times, and a peer lane's correct correction was nearly contradicted on that false zero. This is the second trap on this one verb — the first (the 20-row default window, fixed 2026-09-22) hid rows entirely; this one hides the BODY of rows you can see.
- **Task & Harvest Dispatches are ZERO-ACK (owner order 2026-09-13 — "Why do you need all these acks?"):** Task dispatches (`[ISSUE DISPATCH: #N]`) and harvest dispatches (`[HARVEST DISPATCH: #N]`) are strictly one-way work directives. **The receiving lane MUST NOT reply with a conversational `session_notify` ack** (e.g. `[ack] Received dispatch...`, `Starting now...`). Conversational acks interrupt the dispatching lane, pollute session queues, and waste tokens on the wrong surface. The **ONLY** valid receipt for a task dispatch is the lane's ledger claim: `oc-ledger claim <issue>` (or for a harvest dispatch, the upstream PR filing link). Senders verify task receipt by querying the ledger record `events.jsonl` (`oc-ledger events --kind claim`), never by waiting for a message. Every dispatch wire envelope MUST conclude with: `Ack contract: NONE — claim on ledger (oc-ledger claim) and proceed.` **Stalled Claim Nudge Exception (owner order 2026-09-16 08:54 UTC)**: Triage or patrol lanes MAY send a progress check nudge via `session_notify` (`delivery.mode="turn-end"`) to an active claim holder if expected work has not arrived or progress has stalled beyond the patrol window. **Design-gated exemption (owner order 2026-09-19 03:49:33Z — *"if a lane is design-gated, don't nudge it anymore, just mark it in the ledger"*): a lane parked on the OWNER design gate is NOT stalled and MUST NOT be nudged — stamp the park in the ledger and let the patrol continue past it. Full rule + the counterexample evidence: `triage.md §Duty T5`.**
- **Skill-change notification policy — JIT turn-start hints vs Proactive waves (v0.4.172, advisory n=5322; owner order 2026-09-14):**
  - **Routine version bumps:** Shift from proactive `PUSH-ALL-QUIET` broadcast waves to **JIT / pull-absorption**. The daemon harness automatically evaluates and injects a JIT turn-start skill hint whenever an active skill diffs on disk (shipped in `#210`, commit `acb8c5e6`). Routine version bumps do NOT emit mass fanout pings across dormant lanes; lanes absorb the diff and reload at their own natural turn boundaries without session churn.
  - **Proactive `oc-notify-fanout` waves:** Strictly reserved for **breaking process shifts**, **fleet-wide safety halts**, or **explicit owner-ordered fleet reloads**.
- **Skill-change notifies MUST carry the reload instruction (owner order 2026-09-09):** a notify announcing a skill version bump / law change ends with an explicit reload line — `RELOAD: run oc-drift-check <your-uuid> --ack, re-read changed files.` — this line is EMITTED BY THE TOOL (`tools/notify/oc-notify-fanout`), omit-arg since v0.4.166. **`--ack` IS the ack — never prescribe a second `oc-ledger ack` or note row after it (v0.4.159, proposal n=4055):** `oc-drift-check --ack` delegates directly to `oc-ledger ack`, so the brief phrase `ACK after drift-check — a ledger note row is the receipt` is RETIRED. Running `oc-drift-check --ack` completely fulfills both the drift check and the ledger acknowledgment in one step; prescribing an additional note or separate ack row wastes ledger spend and generates duplicate rows. The live half is the hand-stamp path: re-ack remains possible wherever a lane stamps WITHOUT `--ack`. Stamp `oc-ledger ack <uuid> <new-version>` **ONLY when drift-check ran WITHOUT `--ack`**.
   **The drift ack is BOOKKEEPING, never a gate** (2026-11-19, Duty-4 127429e6 P1 / 40427d4f P2 /
   95bec69b P3). A missed or rc-4 ack is a QUEUE condition, not a law violation, and no consumer may
   judge compliance from an absent `last_acked` row before reading `tools.log` for that actor's
   `"exit":4` entry — an ack that never landed is not an ack that was never attempted. **And a
   fan-out poll carries the drift-check WITHOUT `--ack`**: a broadcast that wakes N lanes at one
   instant must not ask all of them to write at that instant, because `oc-ledger` serialises every
   write under one global `flock` and the poll's own fan-out saturates it. Never put the retired
   `RELOAD: … --ack` line and the "acks are NO LONGER EXPECTED" sentence in one body without the
   reconciling clause that says which one binds. A brief that states what changed without the reload verb leaves lanes running the old law in-context (v0.4.120 notify-wave lesson, 2026-09-09).
- **The RELOAD line's version token is the lane's OWN CLAIM, not the announced version.** `oc-drift-check <uuid> <claimed>` compares ARGV to the live `SKILL.md` version and nothing else, so a brief that prescribes the NEW version — `oc-drift-check <uuid> <new-ver> --ack` — makes argv == live BY CONSTRUCTION and the verdict is ALWAYS `NO-DRIFT`: the sensor cannot fire on the invocation every brief prescribes. The fix was therefore a TOOL fix, not a brief fix — the omit-arg form is canonical on every teaching surface AND in the emitter, so there is no token left to get wrong. **On the legacy `<uuid> <claimed-ver>` form the lane must pass the version IT last adopted** — the one it holds from the previous brief — or the check verifies nothing. **A `NO-DRIFT` obtained by passing the announced version is NOT evidence of compliance and must never be cited as a receipt.** The `--ack` arm is unaffected and CORRECT: it stamps the LIVE version on both paths. A uuid with no history returns `NO-HISTORY` as its OWN verdict (rc 0, "treat as DRIFT"), never folded into `NO-DRIFT`. Cite a tool by COMMIT + subcommand, never by line.
- **A law clause that says "until X lands" is stale the moment X lands, and MUST be revisited in the SAME version window.** A tool commit touches `tools/**` and a law commit touches the law files, and nothing makes the two meet — so a cold reader can learn that a mode does not exist and fall back to the form the same clause warns is vacuous. **When law text dispatches a tool change, the tool's landing commit must be matched by a law-text edit in the same version window** — check `git log --oneline` for the landing before closing the version.

  - **A clause's own text is not evidence of its currency.** Before emitting any skill-change brief, re-read `git log --oneline` for the landing and `oc-status status --json` for the swap: a stale law is copied into every brief generated from it, so one un-rechecked clause propagates fleet-wide in a single wave.

- **A re-ruling ships a SWEEP, not only an edit.** When a ruling changes what a term MEANS — retiring a mode, inverting a default, converting a parameter from active to INERT — the same wave MUST run a term sweep for the OLD spelling across every live law file: `grep -rn '<old spelling>' --include='*.md' .`, excluding `CHANGELOG.md` and `reviews/`. Every hit is either corrected in that wave or explicitly filed against its owning file, and the sweep output IS the completion evidence. A re-ruling with no sweep is only half-applied, and the residual stays invisible until a lane trips over it mid-task.

- **A brief written during a blocked state carries that state as fact unless re-verified at broadcast (v0.4.168; v0.4.167 brief incident).** The v0.4.167 brief written during a blocked sync stated that the lock defect was dispatched and in flight — but Toolsmith had already landed `06c12689` before the wave fired, so the durable brief told lanes an already-fixed defect was still broken. Re-read the git log and active dispatch receipts right before firing the wave; never emit a brief from an unverified draft snapshot.

- **The reload line's ack verb is POSITIONAL and must be quoted exactly (v0.4.155).** The canonical form is `oc-ledger ack <uuid> <0.N.N version>` — `ack` takes **no `--by` flag** (that flag belongs to `stamp` — see the `stamp <kind> "<what>" [--by <label>]` usage line in `tools/state/oc-ledger`), so the invented form `oc-ledger ack --by <uuid> <ver>` dies `rc 2` with `uuid shape invalid (want 8-4-4-4-12 hex): '--by'`. **Never hand-write the ack form into a brief body** — `oc-notify-fanout` auto-appends the canonical RELOAD line (the emitted `RELOAD: run oc-drift-check <uuid> --ack` line in `tools/notify/oc-notify-fanout` (omit-arg since v0.4.166)), and a hand-written second ack line is exactly how a malformed form reaches every lane in a wave. Same family as the `oc-ship --resume` phantom: **law and briefs name only invocations that exist and are quoted verbatim from the tool.**
- **Forum-scope & Process-Owner Delivery guard (owner order 2026-09-10 03:16Z, clarified 15:33Z):** ALL opencrabs-dev work happens ONLY in the opencrabs-dev forum chat (-1003936827469). Automated dev cron alerts and watchdogs MUST deliver directly to the process owner's session via `session_notify` (mode: turn-end), NEVER to a Telegram topic or the owner's private DM. When human-facing Telegram posts are required by protocol, they route exclusively to forum topic 30220 (`reply_to_message_id=30220`), NEVER to private DMs. Skill-change fanout (oc-notify-fanout) MUST NOT wake sessions outside the forum: every target is verified bound to the forum chat (session_bindings.chat_id in the profile session DB) before any send; out-of-scope targets are skipped with a visible `SKIP <uuid> <role> SCOPE(...)` receipt. Fail-closed: an unbound session is out of scope even if it is a known lane — a freshly spawned lane receives fanout only after it has exchanged messages in the forum (binding rows are created lazily on first exchange). Override for drills: `--forum-chat` / `OC_FANOUT_FORUM_CHAT`. Enforced in oc-notify-fanout law 6 (v0.4.130); selftest proves both leak paths (bound-elsewhere, unbound) receive no send.
- **Reading a delivery verdict — `no wake observed` is NOT a failure.** A `session_notify` confirm verdict of `routed … no wake was observed within 10s` means the **TARGET IS MID-TURN**: the message is injected at its next tool-loop boundary. It is not a drop, and it does not justify a re-send — a re-send on that verdict is a duplicate, not a fix. Corollary: **`session-notify.journal` absence is not evidence of failure** — confirm delivery from the daemon log (`Stamped N notify receipt(s) injected for session <uuid>`) before declaring anything lost.
- **What actually gates a delivery — the await record is NOT on the delivery path (measured 2026-09-19, v0.4.225).** A `session_notify` that lands late is a symptom of the TARGET'S TURN LENGTH, never of a stale `await_kind`. Two mechanisms are easy to conflate and only one of them gates delivery:
  - **`AWAITING_CHANNEL`** (`brain/agent/service/restart_recovery.rs:44`) — an **IN-MEMORY** set, populated ONLY by `expect_channel_route()`, whose sole production caller is the boot/TUI recovery path (`cli/ui.rs:1399`), and cleared by `claim_session`. `session_routes.rs` consults it (`:81`, `:377`) to choose the parking route. Process-local, never persisted, and **unrelated to the DB await columns**.
  - **`session_bindings.await_kind/await_ref/await_at`** (fork [#344](https://github.com/leshchenko1979/opencrabs/issues/344)) — the DURABLE await record, written by the `await_external` tool (`set`/`clear`) and read by exactly TWO consumers: the boot classifier (`channels/telegram/resume.rs`, an OR-path beside the freshness gate, only at process BOOT) and the periodic sweep (`channels/telegram/await_sweep.rs` — default period 300 s, patience `await_stale_secs` = 3600 s, and it CONSUMES the record before waking). **It is consulted nowhere on the delivery path.**
  - **Diagnostic consequence:** a lane parked on a run that has ALREADY completed keeps a stale await record by design — it is cleared by the lane (`await_external clear`), by the sweep at the 1 h mark, or never if the lane resumes by another path. That state is normal and explains nothing about a late message. **Measured:** the #437 ruling, sent 22:02:50Z, drained into lane `6cd8175f` at 22:40:34Z (**37 m 44 s**) while that lane sat in an uninterrupted ~40-minute turn (the #438 compaction spiral). The queue drains at the target's **turn boundary**, so a turn that never ends starves its own inbound queue — **do not file a stale-await defect for a late notify; the delay belongs to the long turn.**
  - **A zero-line await-sweep log is not an inert sweep.** The sweep logs ONLY when it wakes someone, so "no `Await sweep` lines today" is the correct output of a healthy sweep with nothing past its patience. Read the live population first (`select … from session_bindings where await_at is not null`) before calling the sweep dead — on 2026-09-19 the box held exactly ONE awaiting row, 43 min old, under the 60 min patience.

- **What a "downstream handler" is (definition of the term used by `AGENTS.md` rule 12 and by this section).** A **downstream handler** is whatever consumes a profile's traffic — the lane bound to that profile's topic, **or** the worker that drains its queue. **Tell the handler itself, in the same turn**, with measured evidence; a note in a topic report is **not** a tell. A cross-profile notify must go through **that profile's own A2A gateway** (`session/notify`; required param `session_id`, delivery arrives attributed as a CLI — put your own id in the body and verify landing by content). **A refused delivery is not a tell.** **24-hour clock, then escalate to the owner** with the measurements.
- **A notify starts a turn, not a queue — a quiet lane does not work a dispatch list.** A notify is one wake. **Size a dispatch to one turn**, or accept one wake per unit. A dispatch list sent to a quiet lane does not get worked in order; only the wake it produces does.
- **A lane bound to a chat/topic: the final reply IS the delivery.** Do not also `telegram_send` the same report. Measured 2026-10-11: the auto-kick report and the 12:15 poll card each landed **twice**, while the reply-only sweep report landed **once**. `telegram_send` is for a DIFFERENT chat/topic, an unbound session, or content the reply cannot carry.
- **How to verify delivery, in order (measured 2026-11-22).** (1) `tg_get_messages chat=<id> reply_to_id=<thread>` and read the **LAST** message's content for a string only the report carries (class, stamp `n=`, commit sha); (2) only if absent, check `channel_messages` for the topic; (3) the daemon telemetry `Telegram send ok: … path=sendRichMessage chat=… thread=Some(N) msg=N` is the **SEND**, never the content proof. **A demand for a delivery receipt does not license a second send:** read the auto-delivered reply back by content and take its `id`/`date`/`link`. Measured 2026-11-06: a cycle report sent explicitly to obtain an id landed as `7229` beside the auto-delivered `7227` and had to be deleted — the exact repeat at `8224` beside `8222`. **Read the topic back BEFORE sending**; the auto-delivery is usually already there and the only missing thing is the read.
- **A lane cannot be silent from inside a tool-running turn** — silence is a property of whether the lane **was woken**, not of the reply. **Gate the trigger, fail open.**

## Direct dispatch — no relay hops (owner order 2026-09-10 ~02:4xZ "Go", discussion 02:30Z) [LANE]

Work notifications go **sender → resource-owner directly**. No intermediary lane re-sends, forwards, or "relays" work to a third lane. Every relay hop is a silent-failure surface; direct delivery fails loudly at the sender instead.

- **Rule 1 — Direct dispatch:** the sender of a work order notifies the lane that owns the resource directly. An intermediary may name the target, never carry the payload.
- **Rule 2 — Address by receipt:** the target's full uuid comes from a same-turn roster/ledger read — never from memory or a remembered prefix. The v0.4.129 livecheck (session-DB full-id match) enforces this mechanically: dead/frankenstein ids refuse at send.
- **Rule 3 — Ledger stays the record:** every direct dispatch stamps dispatch + delivery-receipt id via oc-ledger. No send exists that isn't on the ledger; DM history is not the record.
- **Rule 4 — Triage re-roles to auditor:** Triage no longer relays work between lanes. It runs periodic ledger sweeps for unclaimed/stale dispatches and escalates orphans **directly to the sender** (not through HQ). Verify-unclaimed (grep open claim-refs before dispatch) STAYS with Triage — it is an audit, not a relay.
- **Rule 5 — Escalation is direct too:** a dispatch that is BLOCKED, or whose work has visibly stalled, is escalated by the sender straight to HQ. No third-lane relay. (Task/harvest dispatches are ZERO-ACK — the receipt is the ledger claim, never a reply, so there is no "ack deadline" to miss; see §Cross-lane message delivery discipline.)
- **Exceptions (not relays):** skill-change broadcast waves (oc-notify-fanout) and HQ rulings/broadcasts are fanout, not relayed work. The owner's design gate (v0.4.128) and roster authority stay with HQ.


## Designated Domain Affinity & Topic Context Focus Law (owner order 2026-09-17) [LANE]

**Dispatching to a random lane with no regard for its designated domain/feature area mixes up topic history for the human operator and wastes the lane's existing in-context focus.**

1. **Domain Affinity Gating**: When dispatching issues via Triage patrols or `tools/issue/oc-issue-dispatch`, dispatches MUST route to an idle editor lane whose designated feature or topic domain matches the issue domain (e.g., Telegram/UI, Mermaid/Diagrams, DB/Persistence, Bash/Subshell, Cron/Scheduler, Memory/Search).
2. **Negative Affinity & Misallocation Refusal**: Mismatched dispatches to specialized feature lanes (e.g. dumping a DB/persistence issue onto a Mermaid or Photo lane) are strictly forbidden. Specialized lanes receive a severe negative affinity penalty (-50) and refuse fallback dispatch.
3. **No Random Fallbacks**: If no idle lane matches the issue's domain affinity, the issue remains queued as `CAPACITY_EXHAUSTED: No available lane with matching domain affinity` until a matching lane becomes idle or Triage commissions a dedicated topic lane. Random fallbacks across unrelated topics are blocked.
4. **Override Gate**: Bypassing domain affinity requires explicit `--force` and owner authorization.

## Early Claim — claim at domain recognition, not at dispatch (owner order 2026-09-18) [LANE]

**Owner order, verbatim:** *"I think the claim shoud happen sooner - when the lane decides that the issue is within it's area of expertise. then the double dispatch problem may be solved."* (2026-09-18 17:38Z)

**The rule — the claim is a LOCK, and it is taken EARLIER than the dispatch:**

1. **Claim at recognition, not at dispatch.** The moment a lane reads an issue and judges it inside its designated domain (see §Designated Domain Affinity above), it claims it — `oc-ledger claim <issue>` — BEFORE it starts work, and independently of whether a dispatch wire has arrived. The dispatch is a notification; the claim is the lock.
2. **First claim wins, and it is exclusive.** A lane that finds an OPEN claim-ref for an issue does not start it, does not dispatch it, and does not "help" — the owning lane holds it. The claim row is the fleet's mutual-exclusion primitive; nothing else is. This is the recognition-side twin of the dispatch-side rule already in force (verify-unclaimed before dispatch, `triage.md` §Dispatch Eligibility).
3. **Why earlier closes the double-dispatch window:** double dispatch happens because routing decides BEFORE any lane holds the issue — two dispatchers reading the same free backlog can each pick a lane, and both start. Moving the claim to the recognition instant puts the lock on the issue before a second dispatcher can read it as free, which is also what makes `DISPATCHABLE = unclaimed AND vetted AND NOT landed` honest rather than aspirational.
4. **An early claim carries an early release duty.** A lane that claims and then cannot proceed releases with `oc-ledger stamp unclaim "<what>"` (§Claim Release C1: `unclaim` is a ledger KIND, not a verb; a `note` row closes nothing). An early claim left stale is a hold on the work, not a safety net.

**Honest limit — what this does NOT fix (the owner's own words):** *"as for releasing the lanes - we have lots of them. the problem is throughput and human gate. but there is currently no way to make the human work faster. today was a one-time when I was busy with other stuff."* The early claim removes duplicate **work**; it does nothing for **owner-gate throughput**, which is the real ceiling on the harvest cadence. Two corollaries a lane must not get wrong:

- **Never present the early claim as a fix for owner-gate latency**, and never report the fleet as unblocked because of it.
- **The owner's 2026-09-18 gate delay was exceptional, not a new normal.** His absence from the gate is not licence to relax it, bypass it, or self-approve anything the gate reserves.

## Every turn ends with a "what now/next?" answer (owner order 2026-09-05 ~07:29Z)

The fleet runs many lanes; the owner cannot track them all. Therefore EVERY lane and HQ turn — channel replies, reports, acks — MUST end with a short **What now/next** block answering: what is in flight, what happens next and by whom, and what (if anything) is blocked on the owner. No turn ends on bare receipts or a bare ack without orientation. Keep it to 1-3 lines; a "nothing pending" answer is valid and required too. This is report discipline, not status spam — it replaces the owner having to ask "What now?" every time.

## Explain open questions & re-anchor context (owner order 2026-09-13) [LANE]

Due to high information volume across many factory lanes, the owner naturally forgets the details of past dialogues with individual lanes.

When engaging the owner — especially when time has elapsed since the dialogue occurred, or when re-raising a parked issue or decision:
- **Never merely mention or index open questions:** A bare note stating that *"open questions Q1–Q5 remain"* or *"requires owner answers to the 5 design questions"* provides zero actionable context, forces the owner to reconstruct context, and wastes a turn prompting *"explain open questions"*.
- **Explain the most important open question:** The lane MUST explain the most critical open question directly in the message — stating its core dilemma, the trade-off, and the lane's recommended default — so the owner can decide immediately without digging through past history.

## Open Questions register — the sanctioned "blocked on you" channel [LANE]
**MOVED 2026-09-27.** The contract now lives at `docs/instruments/open-questions.md` **in the meta-factory repo (`/root/agent-factories/`) — NOT resolvable from this skill tree**, which is why the in-corpus authorities stay `tools/docs/RC-CONTRACT.md` and this file; authored by the Open Questions instrument lane (owner order 2026-09-27). It reaches the skill-reload path through the **profile home's** `skills/meta-factory/open-questions.md` (`~/.opencrabs/profiles/ops/skills/meta-factory/open-questions.md`), a symlink to that file's template half — one inode, two paths, so the halves cannot drift. The heading and its position are kept so the `[LANE]` tag keeps resolving. The moved text was compared byte-identical to this section before the move; two deliberate corrections (the page-URL mechanism, read from the tool; one de-positioned line citation) are disclosed in the new file. Do not restate the contract here — a second copy is the drift this carve removed.

## Verification during a truncated-output window is not verification (Duty-4 proposal, owner-approved 2026-09-06; sharpens AGENTS.md truncated-output law)

When the earlier run's output was truncated, VERIFICATION ITSELF must be
re-run fresh OUTSIDE that window — a compat check performed during the
truncated window counts as unverified, not as evidence (2026-09-05 #1398:
compat check in a truncated window missed the subject function was deleted
upstream; restoration shipped E0432, retracted same day).

## Log evidence — a stream is not a receipt [LANE]

**Never quote a log line as evidence unless the real `grep` receipt is in the SAME turn's tool result.** Two distinct traps, both measured:

- **The daemon logs its OWN streaming output, so the log contains whatever you just typed.** `grep <term> today's-log` returns hundreds of `TEXT_ACCUM` / `TEXT_TAIL` debug rows — your own narration, echoed back — and stream-noise hits look exactly like evidence. Measured 2026-09-01 (ops lane `1a63f103`): three log lines narrated as proof ("status 503 fallback disallowed", a msg id, "fence preserved") **never existed**; a peer lane caught it — *"that string exists in NO source tree"* — after an incident report, a smoke stamp and a notify had been built on them. When a log is unreadable (restart, 404, empty grep), the only allowed output is *"I cannot see the logs yet"* plus the next fetch attempt — never a diagnosis from remembered grep output.
- **The operative procedure, so a hit can be trusted.** (1) After any grep against the ops log, EXCLUDE stream noise before believing a hit — `grep <term> <log> | grep -v 'TEXT_ACCUM\|TEXT_TAIL\|custom_openai_compatible'`: `mermaid.rs`/`telemetry.rs`/`handler.rs` source-path lines are real, provider-stream lines are noise. (2) Cross-check a claimed timestamp/id against a SECOND field (the telemetry `Telegram send ok` line carries the msg id and length). (3) If a "correction stamped" / "note written" claim matters, `tail` the file and READ the line back in the same turn. (4) A symptom-based verdict (the owner saw a raw fence) can be REAL while your log reconstruction is fake — separate the trusted symptom from the suspect reconstruction. **Ledger/log lines beat narration; a written record beats memory.**
- **Tool-call ARGUMENTS do not survive a compaction, so read them back before citing any of them.** A `session_notify` recorded as `mode: now` in a report had actually run `delivery.mode=turn-end` — the value was written from memory, not from a receipt (measured 2026-09-12, inferhub ledger). The daemon's `[TOOL_ACCUM]` row for that call id carries `args_len` + `args_tail`: grep the call id, take the largest `args_len`, read the tail (the trailing JSON keys sit there). **But that row is `tracing::trace!` and the profile runs at `info`** — at the current level it is NEVER emitted (verified 2026-09-18: 0 genuine rows; last real emission 2026-09-15 under trace). When it is absent, read the DELIVERED ARTIFACT instead (for a notify, the target session's `messages` row in `opencrabs.db`), and **never claim a parameter you could not read back.**

## Daemon sync — ruling 1273 SUPERSEDED (owner, 2026-12-09)

A green ops swap brings **every** daemon to the deployed binary: `opencrabs-ops`,
`opencrabs-family` and the default-profile `opencrabs.service` all run the same sha
afterwards. No opt-in switch, no per-unit carve-out, no "expected to be stale" clause.

The retired ruling (1273, 2026-09-03) held that a swap restarts `opencrabs-ops` ONLY
and that a stale default/family pair is EXPECTED. Its cost was measured on 2026-12-09:
the pair sat on a Dec-8 binary through 11 landed commits — including a whole subagent
feature — and every landing produced a manual step that needed the owner's word. Three
pieces of machinery existed to protect that state (the `OC_SWAP_SIDECARS` opt-in, the
"stale is expected" clause, and the journal-sequence sidecar exception); their only
product was the manual step.

**The code half landed 2026-12-09** (factory#345, `fbfa93b83`, TOOLSMITH's surface):
`sidecar_sync()` in `tools/ship/oc-swap` runs on every non-`DRILL` swap with no
opt-in, and its lister glob is `opencrabs*.service` — the hyphen-less
`opencrabs.service` is now a candidate. The fan-out is live; this section is
DESCRIPTION, not aspiration.

## telegram_send addressing rule (owner ruling 2026-09-07, telegram_send error audit) — AS-IS law [LANE]

`telegram_send` calls must ALWAYS carry the full id set: explicit `chat_id`
AND explicit `thread_id` (for forum-enabled chats). Never omit either.

- Omission is not a routing mode — it silently falls back to session-origin
  or last-seen-topic memory, which is how the dominant tool failure
  (`Bad Request: message thread not found`, 2026-09-07 audit) happens.
- Source the ids from the `[Channel: Telegram (chat_id, thread_id)]` header
  of the message being replied to; if absent, resolve via `list_topics`
  before sending.
- `thread_id: null` (explicit General) is the only sanctioned way to target
  General; blind omission is not.

## Topic domain alignment & rename authority (owner order 2026-09-10 03:48Z, updated 2026-09-14) [LANE]

- **Topic domain alignment (owner order 2026-09-14):** Factory forum topics are organized around **persistent functional domain subsystems** (e.g. `Telegram: Host & Session Guards`, `Core: Streaming & Loop`, `Memory: Search & Indexing`, `Config: Typings & Writers`, `Upstream: Harvest Fleet`, `Governance: Role Architecture`) rather than ephemeral issue numbers or short-lived task names. Topics serve as dedicated domain centers for issues within that area and cross-area issues touching their domain.
- **Continuous topic alignment:** Auditor (Triage) and HQ actively rename topics whenever a lane's scope shifts or drifts to ensure topics remain strictly connected to their subsystem contents.
- **Rename authority:** Auditor (Triage) and HQ are free to rename chats and forum topics — no owner approval needed. Keep titles descriptive (3–8 words, reflect actual domain/subsystem per the topic domain alignment policy); renames are bookkeeping, not surface-law sends, so this is not an editor carve-out — editors still never touch Telegram tools.

## Tool logging rule (owner 2026-08-28) [LANE]

Every tool/script we build must be debuggable from its logs alone. Each state-changing step writes a timestamped, append-only journal line (input, action, outcome, exit code) to durable storage BEFORE the next step begins — the journal, not memory, is the record. If a crash or restart can leave a run unreconstructable from durable state (journal line + marker file + ledger event), the tool is NOT DONE. Applies to every stage tool and every future tool. **The swap journal VOCABULARY (line types, required fields, per-leg rows) is maintained in `s2-swap-journal-spec.md`** — this section carries the RULE, that file carries the vocabulary. 

## CI-wait discipline & actor attribution (owner 2026-08-30 — fix batch) [LANE]

**Canonical Waiter Discipline Standards (W1–W6):**
1. **W1 (Detached execution standard):** Long-running commands (>60s) execute detached (`background: true`). Hand-rolled nohup/sleep loops are strictly forbidden.
2. **W2 (Poll floor & ceiling):** Detached CI watchers must respect a ≥30s poll interval floor and a bounded timeout ceiling (default 2700s via `oc-gate wait`).
3. **W3 (Invocation verification):** Verify job dispatch identity before entering wait loops; never poll an ambiguous or unverified run ID (run `tools/ship/oc-verify-job <run-id> <source-ref>`, rc 4 = identity reported but never trusted).
4. **W4 (Notify wiring):** Automated watchers notify directly to the owning session UUID via `session_notify` upon terminal completion.
5. **W5 (Log-window cuts):** Grep and log queries must bound search ranges (`--since` or fixed tail) to avoid context compaction floods.
6. **W6 (Actor attribution):** automatic via ambient `$OPENCRABS_SESSION_ID` — see §Attribution & Goal Hygiene A1.
7. **W7 (Inline waiter cap, v0.4.243):** an INLINE blocking wait MUST stay under the harness tool-runner cap — **600 s** (the bash tool's own `timeout_secs` maximum; a 120 s inline cap is stale). The **2700 s** budget belongs to the DETACHED form / `oc-gate wait <ref>` ONLY, so W2's ceiling is not a licence for an inline `--wait 2700`: that call cannot survive its own budget (2700 s = 4.5× the cap). **A waiter killed at the cap does NOT void the dispatch it started** — do not read it as "the gate never dispatched": recover the run id (`gh run list -R leshchenko1979/opencrabs --workflow=pr-checks.yml`, or the run URL in the journal's `extra.run_id`) and re-attach with `oc-gate resume <run-id>` (no dispatch, no adoption). **Never re-issue the original call.** This is the rc-5-TIMEOUT law's missing sibling: the law covered a wait that RETURNED a timeout, never one killed outright.

## Swap-head signature for rebase/synthesis/merge-derived binaries (owner 2026-09-03 "Land 1+2 only, keep version as-is") [LANE]

Gate 4 (Session-Id trailer, `quick-build-linux.yml` ORDER gates) applies to every swap head. **Rebase, synthesis and merge heads cannot carry trailers**, so a bare (unsigned) head must never be dispatched to the build leg (2026-09-03: bare merge `d02f4e08` passed pr-checks GREEN, swap blocked exit 2 pre-install; fixed forward-only with empty marker `1d0dd4cc`. 2026-09-11: the atomic cutover head `12d25260` hit the same wall — `oc-verify-order: UNSIGNED`, chain rc 6 — and stranded main undeployed until marker `70b04864` was landed). **Every upstream sync produces such a head, so this recurs on every sync.** Standing law:

1. **Marker, not waiver** — the marker-commit procedure (tree-identical empty trailer-signed commit before the build dispatch) lives in upstream-merge-runbook.md **step 9** — this file carries the RULING only: never dispatch a bare (unsigned) head, never loosen gate 4. Owner's swap ruling carries over; the marker changes no bytes.
2. **pr-checks mirrors gate 4 in swap mode** — `pr-checks.yml` (carrier branch `ci/quick-build-linux`, landed `464f77c4`) takes `swap=true`: runs the exact gate-4 regex on the gated ref before fmt/clippy/tests. Swap-mode GREEN ⇒ swappable — the build leg has no remaining semantic failure mode (clippy+tests subsume build success; the binary build itself stays quick-build's job, no duplicate artifact per the 2026-08-31 de-dup ruling). Input-gated: ordinary PR-lane runs unchanged.
3. **Version stays put on merges/swaps** — merge-derived binaries ship with the tree's standing version; `deployed.meta.json` (sha + artifact sha256) is the identity record, not the version string. Owner 2026-09-03: a version bump is a release-flow event, not a merge or swap event.
4. **Trailer retention across history rewrites (v0.4.170, row n=2102)** — Rebase, cherry-pick, or filter operations can silently strip `Session-Id` and `Issue-Ref` git trailers. Before fast-forwarding or pushing a rewritten range, verify retention with the TOOL, never by hand: `./tools/state/oc-attrib --repo <path> --trailers-only --range <A..B>` emits `sha<TAB>session|(unsigned)` and keeps `(unsigned)` visible. A hand-rolled trailer parse is agent memory as a gate input; the tool is the check. Any commit stripped of its trailer during rebase must have its trailer restored before ff-merge.
   **And a sha cited in a durable record is a claim of REACHABILITY** (2026-11-19, Duty-4 facd50af P1): after any `rebase`, `cherry-pick`, `--amend` or `filter` on a branch, re-verify every sha that branch cites — in a CHANGELOG entry, a verdict row, an issue body — against the head that will actually ship. The instrument is `git merge-base --is-ancestor <sha> HEAD`, **never `git cat-file -e`**: a rewritten commit's object LINGERS until GC, so `cat-file -e` returns rc 0 for a commit no ref contains and no remote will ever receive. The failure mode is self-concealing — the commit that repairs a citation is itself rewritten by the next rebase — so only a reachability read on the SHIPPING head catches it.

## Decision Rollcall — owner-decision sweep, lanes post direct (owner order 2026-09-08 ~06:1xZ, topic 42487, ruling n=1994) [LANE]

A repeatable owner-facing procedure, distinct from the T5 sweep (issue triage)
and Duty-4 (skill input). When the owner says **"run a Decision Rollcall"**:

1. **Content — owner decisions ONLY.** Each lane presents outstanding decisions
   that need the OWNER's word: one decision + the lane's recommendation + one
   line of context each. NO status reports, no "nothing owed" chatter, no
   ledger trivia. The lane knows its own asks best — nobody filters or
   paraphrases them.
2. **Delivery — LANE-DIRECT, THE ONLY MODE.** Each lane posts IN ITS OWN
   LANE TOPIC, addressed to the owner directly. Lanes do NOT route their list
   through Triage or HQ; Triage does not relay, aggregate, or edit. A lane
   with zero outstanding owner decisions posts NOTHING — silence is the
   "nothing owed" signal. **Present-here mode is RETIRED** (owner override
   2026-09-08 09:05Z, topic 30220: "I don't want the decisions to be
   presented in triage lane. Every editor should be instructed to present
   their decisions in their own lane" — superseding the 08:34Z topic-42487
   amendment). Triage NEVER collects or presents decisions on any word;
   decisions NEVER appear in a Triage/HQ message, only in each lane's own
   topic.
3. **Triage role — coverage + stamp, nothing more.** Triage triggers the
   Rollcall on owner word, verifies every holding lane actually posted (or is
   sanctioned-silent: a same-turn lane-targeted chase receipt, or the lane's
   own zero-decision statement on the ledger — a bare non-post is neither),
   and stamps completion in the ledger. (This criterion is the single home;
   triage.md T7 points here.)
4. **Trigger — on demand** ("run a Decision Rollcall"). A cron or post-ship-chain
   hook is possible later; the owner has not ordered one. Do not self-schedule.

**Format law (owner amendment 2026-09-08 ~06:3xZ, topic 30220):**

5. **No acks.** A lane posts its decisions and nothing else — no "Rollcall
   received", no confirmation posts, no receipt chatter. The post IS the ack.
6. **No telegram_send.** Lane posts as its topic's final chat message
   (text auto-posts). `telegram_send` / `send_document` / media calls are
   forbidden in a Rollcall post.
7. **Context + diagrams.** Each decision is presented WITH its context and,
   where the decision has shape (flow, options, architecture), a mermaid
   diagram — the owner judges renderings, not descriptions.
8. **One decision per message.** Present 1 by 1 — sequential posts, never a
   batched wall. Each post: decision + recommendation + context (+ diagram).
9. **Owner gates designs and special cases.** A lane does NOT implement a
   design or a special case on its own recommendation — those await the
   owner's explicit word, same as any semantic gate.

## Inherited-claim three-pillar verification [LANE]

When adopting another session's claim (branch, gate, fix): (1) the artifact
exists on disk/remote as claimed, (2) the evidence trail (gate run, job-name
sha pin) is live-verified by the adopting session itself, (3) no newer state
invalidates it (main moved, superseded fix). All three or the claim is
treated as unverified input, not as a receipt.

## HQ does not execute lane work — refuse and reroute (owner order 2026-09-09 ~10:4xZ: "you should refuse work that should be done by the triage lane and tell the requesting lane to reroute") [LANE]

When a lane sends HQ work that belongs to an executing lane — editor-lane fixes/rebases/carrier chains, Triage-lane intake verification, TOOLSMITH tool code — HQ REFUSES execution and tells the requesting lane to reroute to the owning lane (`session_notify` back to sender, one line: refused per HQ-no-execute law, reroute to <owning lane>). HQ executes ONLY: rulings, skill authoring (via the Triage intake channel), verdicts/gates with same-turn receipts, dispatch GOs, and its own duties (Duty 4/6, patrols, board reporting). If ownership is genuinely ambiguous, HQ rules on ownership (that IS HQ work), then reroutes.


## Telegram surface — own-feature probes (HQ ruling 2026-09-21)

- **The conflict was real as written.** `SKILL.md §Telegram surface law` ("Editors NEVER invoke send/edit telegram tools ... not even into their own topic") binds every editor with no carve-out, while leg-4 of the 4-leg smoke rubric requires a live behavioural probe of a telegram-surface feature that only fires on a bot-initiated send — the same forbidden tool.
- **Ruling: the precedent EXTENDS to the remaining instance. NO editor carve-out** — the precedent's own words stand.
  - **leg-4 probe:** the lane must FIRST establish the probe is not achievable through its own session text — an editor's ordinary reply already traverses the Telegram channel and renders in its own topic, so rendering-path features are probeable with no send tool at all. Where the feature only fires on a **bot-initiated** send, the lane states the exact probe (what to send, to which destination, what to observe) and **HQ executes it and returns the receipt**; the lane stamps the verdict citing HQ's receipt.
- **The prohibition is UNCHANGED for everything else:** any destination other than the lane's own topic (other lanes' topics, forum General, the owner DM), any purpose other than the two above (chat, status pings, cross-lane messages), and the user-account tools `tg_send_message` / `tg_edit_message` / `tg_send_to_phone` — those last are categorically forbidden by the Telegram identity law, and this ruling touches nothing about them.
- **Historical `oc-tg-audit` hits under the old law are a symptom of the defect, not lane indiscipline** — the shape of the ai-antispam 29-post incident. The tool's predicate is a bare tool-NAME match (`BANNED='telegram_send|tg_send_message|tg_edit_message|telegram_edit'`, `tools/audit/oc-tg-audit`, the `BANNED=` predicate) with no destination or purpose filter, so it cannot separate a compliant relay-request from a breach: **predicate refinement requested from the Toolsmith lane** (destination + purpose from the logged `args_tail`).
