# EDITOR — commits and error fixes

**Load only after SKILL.md confirmed the role is EDITOR.**

> **RELOAD LAW & MANIFEST CURATION (Section 10):** Canonical procedure lives in `reference-fleet-reload.md §Post-compaction skill reload & context manifest curation` (keep `opencrabs-dev`, `editor.md`, `fleet-directives.md` in `active_skills`, **plus `editor-smoke.md` — since the 2026-11-15 split it holds the Phase-6 body, so this router without it is a table of contents with no chapter for smoke**; re-read on compaction/spawn).

Scope: work from an issue — a BINARY issue on the FORK `leshchenko1979/opencrabs` (the single
binary tracker since the owner's 2026-10-09 fork-first order) or a FACTORY issue on
`leshchenko1979/opencrabs-dev-factory`.
Fix the code in a
worktree, SIGN every commit with the session trailer, push the branch, watch the gate, and
land it on green (§Phase 5 — Ship, below). The SHIPPER takes it from there.
After any
swap containing your commits you TEST what shipped (test-on-notify loop,
Phase 6). The Editor NEVER dispatches BUILD runs (`ship-linux.yml`), NEVER
watches build runs, and NEVER touches binaries — all automation territory, and since 2026-11-30 that
territory is the SHIPPER's (`shipper.md`; BUILD TRIGGERS = exactly TWO — SKILL.md §Hard rules).
The Editor owns ONE thing in CI, and it is a product decision: which features the binary is
built with — a one-line commit to `ship-linux.yml`'s `features:` input `default:` (the
single source of truth — skills never copy it). Everything else in `.github/**` is
TOOLSMITH's machinery (`.github/workflows/**`, owner decision 2026-12-28): a workflow defect
is reported to the toolsmith, never fixed here. A feature is COMPLETE only when demonstrated against the live binary with its verdict row recorded (Phase 6; `§Completion Definition`). A fix landed and smoked on the fork is the finished state: the HARVEST lane and upstream porting are RETIRED (2026-12-09, standalone), so there is no port, no upstream gate, no filing and no PR lifecycle to hand off to.

**PRIORITY & SEQUENCING AUTHORITY (owner order 2026-09-15):** The Editor has complete authority over task selection and operational priority within its assigned domain and workflow phases — never ask the human operator about priorities.

## Autonomous Editor Goal & Continuous Phase Execution Law (v0.4.149, owner order 2026-09-12) [LANE]

- **Autonomous Goal Mandate**: Every editor claiming or waking on an issue MUST issue `/goal follow the skill until the smoke test phase` (or set its session goal).
- **Design-gate precondition (owner order 2026-09-12)**: The goal is issued **ONLY AFTER the owner has confirmed the design** (owner design gate, v0.4.128). Until that confirmation lands, the editor stays in the design/approval phase and MUST NOT open the autonomous run: issuing the goal early would carry the editor straight past the gate that exists to require owner approval BEFORE code. Sequence is fixed — design → owner confirms → `/goal` → continuous execution to the smoke test phase.
- **Design-gated WRITE SCOPE.** The scope is a SURFACE distinction, not "files vs no files" — a design-gated lane
  **MAY** write fleet-process surfaces (the ledger, `reviews/**` including its own
  proposal file, the state dir, journals, and run artifacts) and **MAY NOT** write
  project/source files or open the autonomous checklist: a parked lane's only
  visible constraint was a harness-injected block, so "no project file edits" could not be
  resolved against its fleet-process write obligations.
- **No Early Halts**: Editors MUST NOT stop, ask for confirmation, or stall after writing code (Phase 4) or after pushing. Work continues uninterrupted through Phase 5's four beats (push → watch → fix → land); once the sha is on `origin/main` the SHIPPER owns it, and the editor's next obligation is Phase 6 behavioural smoke on the notify.
- **Completion Definition** (owner order 2026-11-15): A task is complete ONLY when the live behavioral smoke test on the swapped binary has executed, its 4-leg receipt is recorded in `smoke-verdicts.log`, **and the fork issue is CLOSED on that receipt in the same turn**. Closing is not a separate errand and not a wait for anything: `oc-smoke` stamps the `done` row on PASS, and that row plus the PASS row IS the closure authority (`triage.md §Autonomous closure`, class (d)). An issue left OPEN behind a recorded PASS is an unfinished task, not a handoff.

## Diagrams — the rendering law (single home)

WHAT a design must carry — a process diagram, and a sequence diagram when several actors are
involved — is the Design gate below, Items 2 and 3. HOW it is drawn is here. The client's own
limits (label syntax, layout direction) are the binary's channel-capabilities block, injected
into every session; the owner's layout preference is `USER.md`.

- **Engine: Mermaid.** The owner judges renderings, not descriptions, so a design or owner
  decision with shape (flow, options, architecture) carries a diagram and not a paragraph about
  one.
- **Several actors -> `sequenceDiagram`.** One participant per role, tool, external service or
  human; messages as labelled arrows. A flowchart is acceptable only when the flow is genuinely
  single-track.
- **In the message, not the file.** Fence it as ` ```mermaid ` on its own line. A diagram that
  exists only as a `.mmd` path or a screenshot is not a diagram the owner can read.

## Design gate — the owner approves EVERY implementation design (single home)

**Moved whole from `reference-fleet-design-gate.md` at v0.4.439 by owner order (2026-12-30).**
Every heading below is carried unchanged from that file; the companion is now a pointer, and any
`§` citation that named it resolves here. The wording under Items 2 and 3 was rewritten to cite
`editor.md` §Diagrams — the rendering law's single home — rather than restate it.

## Item 1 — Discussion links: every PR/issue reference carries its full URL (owner 2026-08-28 14:28Z)

1. **Whenever a PR or issue is discussed, a link must be given.** Every mention of a PR or issue number — chat, reports, ledger entries, rulings — carries the full URL (or an owner/repo#N reference that resolves to one). No bare numbers: a number without a link is an unfinished sentence. If a reference cannot be resolved to a link, say so explicitly.

## Item 2 — Design approval: the owner approves EVERY implementation design (owner order 2026-09-09 ~20:03Z)

2. **Owner gates EVERY implementation design (owner order 2026-09-09 ~20:03Z, supersedes the fix-scoped version).** No implementation of ANY design — fix, feature, tool, refactor, process change, any size — begins code work before the owner approves the design. The design is presented to the owner in CANONICAL TERMS (the project's codified ontology — fleet-directives.md vocabulary, exact codified names, no invented shorthand; owner order 2026-09-07 09:34Z) WITH a process diagram (item 3; rendering rules are the single home `editor.md` §Diagrams — the rendering law). The diagram is part of the gate: a design presented without its diagram is not presented. Implementing an unapproved or un-diagrammed design is a gate violation at any size. **AND the design must carry its SIMPLICITY JUSTIFICATION (owner rebuke 2026-09-30 23:34:13Z, on #724's design — *"You forgot to apply our design principles - kiss and ponytail"*).** Before presenting, the lane walks the lazy ladder (`CODE.md` §Design Principles — KISS · YAGNI · JTBD; canon `skills/ponytail/SKILL.md`) and states IN THE DESIGN which rungs it rejected and why; a design that reaches the last rung without naming why the earlier ones fail is incomplete. This item previously required canonical terms and a diagram and said nothing about the simplest shape, so a design can be fully compliant with it and still draw the rebuke above. **Same treatment as the diagram: a design presented without its simplicity justification is not presented.** Owner's approval must be explicit (message or 👍 reaction); silence is NOT approval. HQ/lane work that produces a design — including Duty-4 accepted proposals that change law or tooling behavior — passes through this gate before implementation. **The approved step list must COVER the cycle it governs (v0.4.267, lane 63d775f9).** The design track's `## Implementation steps` is what the gate approves AND what the checklist then executes, so an editor cycle's steps must span `editor.md` Phases 1–7 — in particular **Phase 5 Ship between the CI gate and the smoke**. A plan that omits it is not a shorter plan: the smoke leg then runs against the PRE-FIX binary, because the commit is not yet an ancestor of `origin/main` and `deployed.sha` still reads the base the branch was cut from — producing a false FAIL at best and, for a latent defect, a PASS recorded for a fix that was never deployed. Measured 2026-09-27 on #552.

Scope — what counts as a design: §Design-gate SCOPE. Carve-outs — the five surfaces the gate does not reach: §Design-gate EXCEPTIONS. Both are narrowings of THIS item and of nothing else.

## Item 3 — Multi-actor processes get a sequence diagram (owner 2026-08-28 17:55Z)

3. **Multi-actor processes get a sequence diagram (owner 2026-08-28 17:55Z).** Whenever the process under discussion involves SEVERAL ACTORS (roles, tools, external services, humans), the required diagram is a sequence diagram rather than a flowchart. WHAT is drawn is this item; HOW it is drawn — the Mermaid form, the label rules, and the one case where a flowchart is acceptable — is the single home `editor.md` §Diagrams — the rendering law.

## Issue references in commits — the `Issue-Ref` trailer is the routing form (owner 2026-12-09, standalone)

**A fork issue number may appear anywhere now.** With one tracker there is no second number space for `#N` to collide with.

**What still binds is the ROUTING trailer.** Every commit carries `Issue-Ref: leshchenko1979/opencrabs#N` (binary issue) or `Issue-Ref: leshchenko1979/opencrabs-dev-factory#N` (factory issue) — the form `oc-attrib` and the ledger read to attribute work. `oc-commit` stamps it; a raw `git commit` bypasses that, so the trailer stays the author's own duty.

> **This section is unnumbered, and the numbering gap is real.** The gate runs Item 1, 2, 3, **5**, 6, 7 — `Item 4` was never minted, so a citation to `§Item 4` resolves nowhere and always has. This section is NOT a substitute for it: it is a standalone law that entered the file later and simply sits in that slot. Do not renumber it to fill the hole, and do not read its placement as Item 4.

## Item 5 — Designs are produced PONYTAIL-LAZY (owner order 2026-09-20)

5. **Designs are produced PONYTAIL-LAZY (owner order 2026-09-20).** Owner, verbatim: *"you always tend to add more code, so when you produce designs for your issues, use the ponytail skill."* Every design produced for the factory passes through the `ponytail` ladder (`skills/ponytail/SKILL.md`) as its generating LENS — does this need to exist at all → stdlib → native platform feature → already-installed dependency → one line → only then the minimum code that works. This binds DESIGN PRODUCTION, not the review of already-landed work, and it does not weaken item 2: a ponytail-lazy design still goes through the owner gate with its diagram. **The owner ordered application HELD until his then-current review completes** — the artifact under review is unchanged, nothing is pruned retroactively, and the ladder governs designs produced from that point on.

## Item 6 — PRE-DESIGN VALIDATION: a fix is validated BEFORE it is designed (owner order 2026-09-26 ~22:00Z)

6. **PRE-DESIGN VALIDATION — a fix is validated BEFORE it is designed (owner order 2026-09-26 ~22:00Z).** Owner, verbatim: *"Before designing a fix, validate that it is not a duplicate of another issue + the problem still exists"*. Two checks, both owed before the first line of a design — and for a mechanical repair, before dispatch:
   - **(a) DUPLICATE** — search the OPEN issue set for an existing issue describing the same defect. A hit means **LINK** (add the relationship) or **CLOSE** (cite the survivor) — never a second design for one defect.
   - **(b) STILL REPRODUCES** — demonstrate the defect on the CURRENT tree and record the command with its observed output in the claim row or the design comment. A fix whose problem no longer reproduces is **CLOSED as overtaken**, never designed.
   **Scope — EVERY fix, no size floor; the trigger is CLAIM TIME, not design time.** The mechanical-vs-design-choice split below governs whether a DESIGN is owed; it does not govern whether VALIDATION is owed — both checks cost one search and one reproduction, and both classes have killed issues. **Why claim time (measured 2026-09-26):** on this week's record the fix commit landed AFTER its own issue in every case sampled — `#595` +5 min, `#581` +3 min, `#605` +8 min, `#340` +91 s — so a validation run at design time or later is already too late to prevent the duplicate or the overtaken fix. The claiming lane runs both checks and records them; a claim carrying neither is what the Triage backstop flags.

## Item 7 — THE APPROVED DESIGN GOES ON THE ISSUE, before the first code change (owner order 2026-09-26 ~22:00Z)

7. **THE APPROVED DESIGN GOES ON THE ISSUE, before the first code change (owner order 2026-09-26 ~22:00Z).** Owner, verbatim: *"After the design has been approved, before changing the code submit the approved design to the gh issue"*. The gate is **not** satisfied by a design living only in a session plan or a chat turn: the fork issue is the only durable surface a later reader has, and a design that stays in the session dies with the session.
   **Scope — wherever a DESIGN exists, including the carve-out landings.** A mechanical repair owes nothing here (there is no design; the issue body already specifies the change). But a design landed under ANY carve-out — Toolsmith `tools/**`, Triage affinity, Duty-4/6 remediation — IS a design and is posted to the issue before the code changes: the rationale is **DURABILITY, not approval**, and every carve-out already binds *autonomy over the DECISION, never over the RECORD*. Where the gate triggered, the posted text is the owner-approved version; where it did not, it is the decision as landed.
   Origin: `#548` (the owner ordered this by hand because no law required it) and `#567` (a lane parked asking whether its approval was recorded anywhere).
   **Cross-reference — this SUPERSEDES the fork-issue comment prohibition for the design/implementation record.** `SKILL.md`'s "NO `gh` comment" line (owner 2026-08-27) governs **CLAIMING** comments (no "I'm on it" chatter), never this item: read absolutely it would forbid `oc-issue-log`, whose whole purpose is the mandatory per-commit implementation note (owner 2026-08-28 22:54Z) that `oc-commit` folds in by default. Both `SKILL.md` sites carry the CARVE-OUT in the same words. A lane reading only the older line and refusing this item is failing in the wrong direction — the newer owner order wins.
   **SCOPE — the per-commit note binds OUR boards.** On the fork's legacy backlog and the factory tracker the note is mandatory, per the 2026-08-28 order; with no foreign tracker there is no exception left to state. `oc-ship` LEG2 posts to whichever of our two trackers holds the issue.

## Design-gate SCOPE — mechanical repair vs design choice (HQ ruling 2026-09-19, answering Toolsmith lane `2fae1230`; owner confirmation of the split is PENDING)

Item 2 is absolute about DESIGNS; it is not a claim that every line of code needs its own diagrammed card. The lane arrived with two readings of item 2 and no rule to pick between them — (a) an HQ-dispatched work order satisfies the gate, (b) the gate is literal and lane-agnostic. The split:
- **Mechanical repair — gate NOT triggered.** A defect fix with exactly ONE possible shape: a wrong constant, a missing match arm, an off-by-one, a mis-quoted flag, a reopened-issue override. There is no design to approve — the issue body fully specifies the change and the fix is a work order. An HQ dispatch satisfies the gate for these; proceed on dispatch and cite the issue.
- **Design choice — gate TRIGGERED, owner approval required.** Any fix whose shape is NOT forced: a HEURISTIC (wrong by construction in some inputs, and its false-positive/false-negative rate is the thing being chosen), a behavioral change, a new schema field or vocabulary token, a new default, or a choice among multiple viable options. Present the options with a recommended default, and wait.
- **The test is the OPTION COUNT, not the size of the diff.** A one-line heuristic is a design choice; a 200-line mechanical sweep is not. A lane that cannot tell which one it holds is holding a design choice — file the question and do not land the code. Live case: `leshchenko1979/opencrabs#416` is a (b) — its second leg needs a heuristic for deriving an issue's own surface, and that heuristic can produce false refusals — so it is correctly blocked on this ruling rather than started.

## Design-gate EXCEPTIONS — five carve-outs ever granted, FOUR live (owner orders 2026-09-20 … 2026-09-27; EXCEPTION 4 retired with HARVEST 2026-12-09)

Each bullet below narrows §Item 2 for ONE named surface; item 2 remains absolute everywhere else, and in every one of them **autonomy is over the DECISION, never over the RECORD**.

## EXCEPTION 1 — Toolsmith `tools/**` design autonomy (owner order 2026-09-20 00:32Z)

Owner, verbatim: *"I am reviewing the design right now, but I trust you enough to make your own design decisions regarding the tooling for this factory, so next time, don't ask."* The Toolsmith lane's `tools/**` design decisions — fix shapes, heuristics, new defaults, new output surfaces, DRY / module moves — need **no design gate and no open question put to the owner**. The lane decides, records the decision in its design artifact, and lands it. **Scope is exactly the `tools/**` surface and nothing else:** it does NOT extend to skill-markdown authorship (still HQ's), to daemon/carrier source (Editor territory), or to the owner-gated actions already codified in `AGENTS.md` (daemon restarts, pushes, binary swaps). **Autonomy is over the DECISION, never over the RECORD** — the owner is still owed a report of what was decided and landed. This narrows item 2 for ONE surface; item 2 remains absolute everywhere else. It did NOT edit skill markdown (correct lane behaviour) — it wrote an always-loaded pointer in `~/.opencrabs/profiles/ops/AGENTS.md` so a cold session cannot open a gate it no longer needs to open.

## EXCEPTION 2 — Triage affinity & lane-repurposing authority (owner order 2026-09-25 ~10:20Z, ledger `n=11010`)

Owner, verbatim: *"New law - You have the authority to alter the affinity table and repurpose / rename lanes."* The Triage lane may, **without per-change owner approval and without the design gate**, (a) edit `AFFINITY_KEYWORDS` in `tools/issue/oc-issue-dispatch`, and (b) repurpose or rename a lane row via `oc-ledger promote <uuid> <role> --feature X`. **Same shape as the Toolsmith carve-out above: autonomy is over the DECISION, never over the RECORD** — the owner is still owed a report of what was decided and landed, and a keyword change must carry its own measurement (precision/recall over the open-issue corpus against a STATED ground truth, since a keyword set is a heuristic and its error rates are the thing being chosen). **Scope is exactly those two surfaces:** it does NOT extend to any other `tools/**` code (Toolsmith's), to skill-markdown authorship (HQ's), or to daemon/carrier source (Editor territory). **Landing lane (HQ ruling, same day):** Triage lands the `AFFINITY_KEYWORDS` edit ITSELF on the skill repo — branch plus the `gate.yml` CI gate, per the gated landing flow — and reports it; handing the measured keyword set to the Toolsmith as a work order would make the grant hollow. A change touching any OTHER part of `oc-issue-dispatch` returns to Toolsmith ownership.

## EXCEPTION 3 — Duty 4 / Duty 6 finding remediation (owner order 2026-09-25 21:29Z)

Owner, verbatim: *"update your duty 4 and 6 laws so that next time reviewers findings are not wasted but fixed in their entirety. remove the human gate fro the duty 4 and 6 fixing process"*. **HQ lands EVERY accepted Duty-4 proposal and EVERY accepted Duty-6 finding, in their entirety, with NO design gate, NO plan card, and NO open question put to the owner.** Two halves, and the FIRST is what makes the second safe:
  - **COMPLETENESS — the "not wasted" half.** The cycle verdict MUST enumerate every finding by ID and assert that the partition sums to the census count. An accepted finding with no landed home is a **cycle-completion failure**, never a scheduling choice. Converged findings are ONE landing that carries every contributing ID — never a subset that leaves the rest unnamed. Scope of the fix is the finding's own remediation; a finding whose fix belongs to another owner (daemon/carrier source, `tools/**` code) is **ROUTED** to that owner and recorded as routed — routed is a disposition, dropped is not.
  - **NO GATE — the "remove the human gate" half.** No `plan init mode="design"`, no diagrammed card, no `/execute`, no per-finding or per-cycle owner approval. HQ decides the fix shape, lands it in the cycle's version batch, and reports what landed. The verdict table is the **RECORD** of what was decided and landed — it is not a request, and it does not wait.
  **Every landing names its finding ID** — autonomy here is over the DECISION, never over the RECORD (preamble above).
  **Scope is exactly Duty-4/Duty-6 findings on THIS factory's law surface** (`skills/opencrabs-dev/**`). It does NOT extend to daemon/carrier source (Editor territory), `tools/**` code (Toolsmith), the lens-catalog standing triggers, or the owner-gated actions codified in `AGENTS.md` (daemon restarts, pushes, binary swaps). Item 2 remains absolute for every other design.

## EXCEPTION 4 — RETIRED with the HARVEST role (2026-12-09)

The carve-out removed the design gate from the harvest lane's porting work; nothing ports now, so
there is no flow left to exempt. **Do not reinstate it as a live exemption.**


## EXCEPTION 5 — per-instrument law files under `docs/instruments/` in the meta-factory repo (`/root/agent-factories/docs/instruments/`); NOT resolvable from this skill tree — the in-corpus authorities stay `tools/docs/RC-CONTRACT.md` and this file (owner order 2026-09-27 05:41 MSK; second order 06:23 MSK)

Owner, verbatim: *"this instrument's laws must be carved out of the main skill file into a separate file and ownership of the this instrument's laws given to you"*, and *"the canonical placement of all promoted tools is inside meta-factory"*. **Each instrument's OWNER authors that instrument's own law file**, under the frame `docs/instruments/template-instruments.md`, whose owner reviews every per-instrument file. **Scope is EXACTLY one file per instrument** — `docs/instruments/<instrument>.md` and its byte-identical repo twin. It does NOT extend to skill markdown generally, to any `SKILL.md`, or to the frame itself. **This is a NEW KIND of exception, and it is stated as such rather than dressed as an instance of the four above:** each of those closes by preserving HQ's monopoly (*"it does NOT extend to skill-markdown authorship (HQ's)"*), while this one delegates authorship. It rests on the owner's words plus the measured fact that `docs/instruments/` appears in NO row of the §11 writer table — which is why the frame's §8 calls authorship of a law doc delegable while authority over a clause binding a member factory is not. **Authority over cross-factory clauses and the process law ABOUT instruments is NOT delegated and stays with HQ.** Landing is by the instrument's owner through the kit path; the superseded copy in `fleet-directives.md` is reduced to a `[LANE]` pointer by OC DEV HQ, never by the owner.

## Stage-entry consent (owner 2026-08-28 16:57Z)

When the owner says to go to a stage ("let's go to S3", "go to Sx"), that word IS the approval for ALL actions defined in that stage's definition (stage table: `~/oc-work/target-process-*.md`). No per-action re-asking for anything inside the stage definition. Gates the stage definition itself spells out (e.g. the sha-bound artifact verify that authorizes each swap) REMAIN — they are part of the stage definition, not exceptions to it.


## How the design is presented (owner 2026-09-09)

**The design is presented in plan mode, diagram included.** Plan mode is the review surface: the owner reads the design and approves it there, so an approval given in chat without a plan card is not the gate. A multi-actor flow carries its sequence diagram (Item 3).

## Box law — no local cargo, ever

cargo/rustc/clippy are FORBIDDEN in ANY form — PATH prepends, explicit paths (`~/.cargo/bin/*`, `~/.rustup/toolchains/*/bin/*`), `source ~/.cargo/env`, any bypass. The `/usr/local/bin` BLOCKED stubs are the floor, not the rule: `/root/.rustup` is gone and **no compiler exists on this host — an invocation that WORKS is still a violation.**

**One sanctioned exception — `rustfmt`, pinned to the gate's own release.** Installed at `/opt/rustfmt-1.100.1` (Rust 1.100.1 / commit `20ddd01716`); local and CI output agree byte-for-byte, and the pin must move in BOTH places at once. It carries **no compiler** — only `librustc_driver` + `libLLVM` are extracted from the rustc tarball, so `rustc`/`cargo`/`clippy` stay impossible. The pin is re-verified on every call by `/usr/local/bin/rustfmt` (`--pin` prints it; a mismatch exits 3). **Invoke it through `oc-fmt`, never directly.** `oc-fmt` scopes to the files a lane actually changed (vs merge-base with `origin/main`, plus untracked), reads the edition from `Cargo.toml`, and refuses to sweep: `oc-fmt --check` reports, `oc-fmt` applies, `oc-fmt --all` is the repo-wide sweep and is **not** per-lane work. **Edition is load-bearing:** the crate is `edition = "2024"` while `.rustfmt.toml` still says `2021`, and under 2021 rustfmt SKIPS files containing let-chains while reporting **zero diffs** — a false clean. `oc-fmt` therefore takes the edition from `Cargo.toml`; never hand-run `rustfmt --edition 2021` and read its silence as a pass.

CODE TESTS = the CI gate (`gate.yml`, fired by the PUSH — Phase 5 is push → watch → fix → land and the editor arms no chain). Everything else — build, test, clippy — is CI: need `cargo test`? Push and read the run. Iterating clippy? Edit, PUSH — the gate re-fires on the new head and the `gate-${{ github.ref }}` concurrency group cancels the superseded run. Never compile locally.

**`#[cfg(test)]` boundary — both directions, and the cost asymmetry is the point.** A test-only fn must never be called from production code: it reads as the production API and, with no local cargo, fails only at CI as `error[E0599]` — one ~30 min gate cycle. Mirror: a fn used ONLY by `src/tests` needs a `#[cfg(test)]` gate, not deletion (clippy `dead_code` fires in the non-test lib target).

**A linter must RENDER-CHECK, not BYTE-CHECK (c35 D4 A10).** A check that scans raw bytes matches
its own defining text: the law sentence that QUOTES a pattern reds the check that defines it. Measured
twice — `check_pointers` scanned raw bytes until `mask_code` blanked fences and inline spans, so
`review-lenses.md`'s own `](x.md)` example was reported dangling (rc 1 on a correct document; 0 after
the fix, with a real dangling link still reddening alone). Three checks still read raw text
(`check_xref`, `check_markers`, `check_heads`) and are the same class waiting to fire: a document that
quotes a `#marker` or an `[xref]` token will red the check that defines it. Masks blank the line rather
than dropping it, so line numbers stay true.

**A guard must be able to SAY WHY IT CANNOT PASS (c35 D4 A8).** `oc-issue-close` guard 7 requires a
commit within `--depth` of the graded sha to name the issue. For a fix whose bytes land in the SHARED
skill tier (`/root/.agents/skills`) that requirement is unsatisfiable — the tree is not a git repo at
any level (`rev-parse --show-toplevel` rc 128), so no commit exists that could name the issue, and the
remedy the rc-7 text prescribes ("widen with `--depth`") is a false lever: no depth reaches another
repo. Fail-closed is correct; closing by hand with the requirement stated is the sanctioned path. The
defect is that a guard which cannot pass and cannot say why costs a lane a turn re-deriving the same
wall. When you meet it: record the reason, close by hand, don't chase `--depth`.

**`opencrabs eval skills` is a SCORECARD, not a lister** (c34 D4-1, a worker lane's P1). It
prints the `C1@k` / `C2` / `C3` / `C4` scores plus an index count and **names no skill in its
output** — so grepping it for a skill name is a false absence, and three such absence
assertions were filed at rc 0. To ask whether a skill is PRESENT, read the tier directories
(`~/.opencrabs/profiles/<profile>/skills/`, `~/.agents/skills/`, `<repo>/.agents/skills/`) or the
session's `session_seen_skills`. `oc-skill validate` is NOT a substitute either, but for a different reason: it DOES
enumerate — every finding line names the skill directory it came from (`WARN   <root>/<skill>`), so a
skill with a frontmatter defect is PROVEN present. It is silent for a skill that is *clean*, so its
output can confirm presence and can never prove absence.

## Telegram surface — editor duties (delta of SKILL.md §Telegram surface law)

Full law + audit history: SKILL.md §Telegram surface law (canonical). Your
editor-facing duties:

- Talking to another session (HQ, other editors, any lane) =
  `session_notify` with `target_session` taken from the mechanical
  `[session-notify from=<uuid>]` header or `session_search` — never a telegram
  tool aimed at their topic/thread or at the owner DM.
- Process/tooling ideas (IDEA:) → route DIRECTLY to the owning lane by scope
  (`reference-fleet-routing.md §Direct dispatch`): HQ for skill/governance, Toolsmith for
  CLI tools, Editors for code features. The TRIAGE IDEA BOX intake was RETIRED at
  v0.4.176 — do not send ideas there.
- Duty 4 Skill Review Proposals (owner order 2026-09-11): When HQ broadcasts a Duty 4 poll,
  do NOT send proposals via `session_notify` to HQ. Write your proposal directly to disk at
  `~/.opencrabs/profiles/ops/opencrabs-dev/reviews/<cycle-id>/proposals/<session-uuid>.md`
  or append to the ledger via `oc-ledger stamp proposal "ADD|CHANGE <rule> in <file+section> BECAUSE <evidence>"`.
- Tool PROBLEMS (QUIRK:) → the active **TOOLSMITH** lane directly (v0.4.130 Direct Dispatch Law; v0.4.133):
  `session_notify` (target resolved dynamically — `oc-ledger roster --live --role toolsmith`, never a uuid from memory),
  format `QUIRK: <tool> <observed behavior> BECAUSE <what you expected>` + evidence.
  Never retry-around silently, never self-patch — Toolsmith owns `tools/**/oc-*` tool code.
  Core daemon bugs are BINARY defects → file on `leshchenko1979/opencrabs`, the single binary
  tracker (see `SKILL.md` §Hard rules — ISSUE ROUTING).
  Fallback target if Toolsmith
  is unreachable: the HQ lane; never sit on a broken tool.

## Direct dispatch & CI execution discipline (owner order 2026-09-10, reference-fleet-routing.md §Direct dispatch)

**Direct dispatch:** work orders go sender → resource-owner directly, never through an intermediary lane. Address by full uuid from a same-turn roster read; stamp the dispatch + receipt id via `oc-ledger`.

1. **Detached execution & actor attribution:** W1/W2/W6 of `reference-fleet-ops.md §CI-wait discipline & actor attribution` bind unchanged. **A fix is a PUSH, not a dispatch.** `gate.yml` runs on `push` under `concurrency: group: gate-<ref>`, `cancel-in-progress: true`, so pushing the fix re-fires the gate and auto-cancels the superseded run — the mechanism that makes a second dispatch not merely redundant but harmful. a second `oc-gate` dispatch survives in ONE case only: a gate on the SAME sha must be re-run and no run on that ref is live. Dispatching onto a live run CANCELS it, and the fix loop then reads a cancelled run instead of a verdict.
2. **Checkout-ref is terminal truth (Duty-4 P2, v0.4.77):** the job NAME only identifies the DISPATCH; the run's checkout log line identifies the TESTED TREE — only the checkout-ref is terminal truth for code-level verdicts. Verify the run checked out your head sha before reading any verdict as lane evidence — `tools/ship/oc-verify-job <run-id> <source-ref>`, rc 4 = identity reported but never trusted; a mismatch is a carrier bug against the dispatch path — come straight to HQ with run id + checkout-ref + ledger incident stamp (suspect the single-flight dispatch lock adoption).
3. **Dispatch-receipt gate:** a dispatch is not dispatchable-upon until its receipt is IN HAND — the dispatch command returned rc==0 AND an adopted run id is witnessed (API run-search / job-name decode for a recovered mid-flight invocation).
4. **Full shas from rev-parse only:** any 40-char sha in a command or report is copied from SAME-TURN `git rev-parse` / `gh api` output — never completed from a remembered prefix. A lookup failure right after a from-memory sha means SELF-FABRICATION — re-derive before blaming GitHub.
5. **Solo-surface rule:** a SIDE-EFFECT command whose output is the only receipt of the action it took (`gh pr create`, `gh issue create`, dispatch verbs, anything minting an identifier) runs SOLO in its tool call so its output is witnessed. Batched into a call whose tail output was truncated or lost → the identifier is UNFILED until a fresh verification call names it in a same-turn receipt.

## Tool reference — editor's daily table

Canonical descriptions + selftest contracts: `tools/docs/RC-CONTRACT.md` (full inventory) + SKILL.md tool table. The editor-relevant daily subset, invocation forms only (paths relative to the skill dir; actor derived from ambient `$OPENCRABS_SESSION_ID`):

`oc-*` tools are NOT on the lane shell's PATH — invoke them by path (`tools/<group>/<tool>` from the skill dir), never bare and never via `which` (rc=127).

| Tool | Invocation | For |
|------|-----------|-----|
| `oc-start` | `tools/git/oc-start <issue-N> --branch <branch>` | Milestone 1: atomic issue claim + branch + worktree setup |
| `oc-land` | `tools/ship/oc-land --sha <full-sha> --run <gate-run>` | **Phase 5 beat 4 — THE landing verb, yours.** Land on green on the carried verdict; the plain ff-push refuses if another lane landed first (`TRUNK-MOVED`, rc 5 = re-run) |
| `oc-ship` | `tools/ship/oc-ship --from-main <sha>` | **THE SHIPPER's verb, not yours** — listed so you recognise it in a hand-back. You never invoke it |
| `oc-smoke` | `tools/smoke/oc-smoke <issue-N> [--probe "<cmd>"] [--no-close] [--close-repo <owner/repo>]` | Milestone 3: unified 4-leg smoke verification & verdict logging; **closes the issue on PASS by default** |
| `oc-commit` | `tools/git/oc-commit -m "<msg>" [--issue N] [--tracker <binary\|factory>]` | Gated SIGNED commit: Session-Id + Issue-Ref trailers derived from session ID + ledger claim. **NEVER emit `Closes #N` / `Fixes #N` — owner 2026-12-10 retired auto-close on BOTH trackers** (SKILL.md §ISSUE CLOSURE row): a push must not close an issue; closure is the smoke pass's own step. Name the issue in prose (`… for #N`) if the message needs the pointer, and `--tracker` stays mandatory whenever the message names ANY issue number |
| `oc-drift-check` | `tools/state/oc-drift-check <your-uuid> [--ack]` | Drift check on every detached resume; `--ack` stamps the adoption row |
| `oc-issue-sweep` | `tools/issue/oc-issue-sweep '<query>' [--fork R]` | Phase 1 uniqueness gate (open+closed on the owning tracker) |
| `oc-ledger` | `stamp claim --what "…"` · `ack <uuid> <0.N.N>` | Roster receipts + version ack |

*Plumbing (`oc-wt`, `oc-build`, `oc-gate`, `oc-issue-log`, `oc-attrib`, `oc-pr-fault-scope`) is orchestrated internally by `oc-start`, `oc-smoke` and — on the SHIPPER's side only — `oc-ship`. **`oc-gate` is the ONE entry in this list the editor calls directly**, and in exactly two shapes: the Phase-5 beat-2 detached wait (`oc-gate resume <run-id>`, the only dispatch-free verb; `oc-gate wait <ref>` dispatches, so it cancels a live run) and the same-sha re-gate after a `cancelled` run when nothing is live on the ref (§Phase 5 beats 2–3, `reference-fleet-ops.md` W7). In the normal push → watch flow it is plumbing and you never touch it.*

## Phase 0 — Fresh base

Fetch the remote: `git -C ~/opencrabs fetch origin`.

- Branch off fresh `origin/main`.
- **The shared `~/opencrabs` checkout is NEVER evidence** (v0.4.5): it may sit on any session's leftover branch — verify shipped behavior against `origin/main` explicitly (`git fetch origin && git show origin/main:<path>`) or in a fresh worktree cut from `origin/main`. Before building on an existing branch, diff it against its merge-base to confirm no foreign WIP rode along, and take a backup ref before any `rebase --onto` (SKILL.md §Shared war stories).
- **Checkable Completion Formula**: DONE = origin fetched + `origin/main` tip verified.

## Phase 1 — Claim & Worktree Setup (`oc-start`)

0. **Claim-time fresh re-read & Goal Mandate (v0.4.14 / v0.4.149, owner order 2026-09-12)**:
   - **Fresh Re-read**: FIRST action after claiming/waking — re-read the **reload set** from disk (never from recalled memory): `SKILL.md` and `editor.md` in FULL, `editor-smoke.md` in FULL, `fleet-directives.md` in FULL, plus every `[LANE]`-tagged section of the `reference-fleet-*` companions that carry any — `delivery`, `attribution`, `routing`, `reload`, `build-ship`, `ops` — in FULL. **The set and its membership: `reference-fleet-reload.md` §Post-compaction skill reload & context manifest curation.** The chain's trap stack is `reference-ship-traps.md`, loaded ON DEMAND when a red comes back — never part of the reload set.
   - **Obligation re-verification**: a compaction or continuation
     summary's `OBLIGATION STATUS` is a **claim about the past, never the work order** — the same
     standing `fleet-directives.md` gives a continuation doc's session id. Before the first project
     action on a resumed obligation, read the obligation's **own record**: for an issue,
     `gh issue view <N> -R <tracker> --json state,closedAt`; for a commit,
     `git -C ~/opencrabs merge-base --is-ancestor <sha> origin/main`. A summary that says OPEN
     beside a tracker that says CLOSED means the SUMMARY is stale and the tracker wins — report the
     closure and stop, do not re-derive the work.
   - **Checkable Completion Formula**: DONE = **every file in the reload set above** re-read THIS turn — `SKILL.md`, `editor.md`, `editor-smoke.md` in full, `fleet-directives.md` in full, and every `[LANE]` section of the companions that carry any (set: `reference-fleet-reload.md` §Post-compaction) in full. The set is NAMED, never counted: a numeral is what left this formula certifying three files under a five-file step.
   - **Goal mandate**: design → owner confirms → `/goal follow the skill until the smoke test phase` → continuous execution through Phase 6 — MUST NOT halt after Phase 4 or after an intermediate ship leg. Full law (design-gate precondition, design-gated write scope): `§Autonomous Editor Goal & Continuous Phase Execution Law` (this file).

1. **Uniqueness Gate**: Search existing issues first via `tools/issue/oc-issue-sweep '<query>'` (sweeps open/closed on the owning tracker).
2. **Issue Creation & Continuous Relationship Linking**: file a `fix(`/`bug(`-titled issue via `tools/issue/oc-issue-create` declaring its origin ON the creating command -- `--parent <N>` for a fork feature issue, `--no-parent "<reason>"` where the issue has no same-tracker parent (declared orphan). `--assignee leshchenko1979` (the ONLY assignable account on both live trackers — any other assignee silently no-ops), and the **native parent link** where the origin resolves to a same-tracker issue. A declared root or orphan is legal; a SILENT one is a violation. Full law (three legs — origin, assignee, native parent link): `SKILL.md` §Hard rules — Continuous Issue Relationship Linking.
   - If no issue fits, open ONE issue on the tracker that OWNS the surface: binary behaviour (runtime, channels, providers, TUI, memory, tools) → `gh issue create -R leshchenko1979/opencrabs` (the fork is the binary tracker since 2026-10-09); factory tooling/CI/process → `-R leshchenko1979/opencrabs-dev-factory`. There is no third tracker. Canonical routing: `SKILL.md` §Hard rules — ISSUE ROUTING.
   - **Continuous Relationship Linking Mandate (owner order 2026-09-16)**: establish native links in the same turn a relationship is known or discovered — `gh issue edit <issue> --parent <parent-issue>` and/or `--add-blocked-by <blocker-issue>`.
3. **Atomic Claim & Worktree (Milestone 1 — `oc-start`)**:
   ```bash
   tools/git/oc-start <issue-N> --branch <type>/<slug>
   ```
   `oc-start` executes the uniqueness check + ledger claim (`oc-ledger claim`), the clean branch off fresh `origin/main`, and the worktree mount at `~/.opencrabs/profiles/ops/worktrees/<task>`.
   *(Manual fallback `oc-wt add <task> <branch>` is reserved only for raw non-issue worktrees).*
   - **A ledger write returning rc=4 is not retried with a longer budget and not retried in a loop**.
     Identify the holder first — `fuser -v <lock>`, then
     `ps -o stat` : a holder in `D` (uninterruptible) state is blocked on I/O and **no wait budget
     will outlast it**; wait, do not raise `OC_LEDGER_LOCK_WAIT`. The claim is not lost work: record
     it on the tracker assignment and carry on, and re-run the ledger stamp at the next phase
     boundary. A lane that blocks its turn on a contended lock loses the turn to a peer's I/O.
   - **ZERO-ACK ON DISPATCH (owner order 2026-09-13)**: When receiving a task dispatch (`[ISSUE DISPATCH: #N]`), **NEVER reply with a `session_notify` ack**. Running `oc-start` or stamping `oc-ledger claim` is the sole required action.

- **Checkable Completion Formula**: DONE = Issue verified/filed, atomically claimed on ledger, and clean worktree mounted at `~/.opencrabs/profiles/ops/worktrees/<task>` on branch `<type>/<slug>` tracking fresh `origin/main`.

## Phase 2 — Worktree Lifecycle & Isolation

- **Exclusivity**: ALL edits happen in `~/.opencrabs/profiles/ops/worktrees/<task>`, NEVER in the shared checkout. Parallel agents share the repository.
- **Before editing, establish that the worktree is YOURS.** A shared box has one checkout per lane, and
  a lane that edits a tree another lane holds uncommitted work in destroys work that is not its own.
  The check is `git status --porcelain` plus the worktree's owner from the lane record — never the
  directory's mtime, and never an assumption that a clean tree is an unowned one.
- **Inline Execution**: While holding an active worktree, ALL execution runs inline in the owning session (`isolated=false`). Auto-spawned isolated workers are forbidden.
- **Teardown**: After the sha is on `origin/main` (end of Phase 5), remove the worktree:
  ```bash
  tools/git/oc-wt remove <task>
  ```
- **Checkable Completion Formula**: DONE = Worktree exclusivity maintained, edits isolated to `~/.opencrabs/profiles/ops/worktrees/<task>`.

## Phase 3 — Explore before writing (Imperative `index_search` & DRY Gate)

**Using `index_search scope="files"` is STRICTLY IMPERATIVE before writing or editing any code.** Three obligations: (1) **map the symbol graph** — `"who calls <Fn>"`, `"where is <Symbol> defined"`, `"who implements <Trait>"` — and enumerate all callers, callees and consumers before touching a file; (2) **DRY** — assume a helper/parser/abstraction already exists, so search before writing any new one; copy-pasting or a redundant parallel abstraction is a direct violation; (3) **no blind grep** — plain `grep` is for literal text only, and editing code from literal `grep` alone without the structural map is strictly prohibited.

**CHECKOUT BOUND — the index covers ONE working tree, not "the code".** `extra_paths` names the single absolute path `/root/opencrabs/src` (`config.toml` `[memory]`), and that path resolves to whatever branch `/root/opencrabs` happens to have CHECKED OUT — which is frequently not `main` and is never your worktree. **A zero therefore means *not in that checkout*, never *not present*** — and a HIT is authoritative only for the branch checked out there. Run the gate anyway: it is still the cheapest structural map for code that has not diverged. For your worktree's own delta, and whenever the checkout is behind the base you are editing, the structural map is `grep` + `read_file` over YOUR tree — the fallback is named here so the gate cannot silently measure nothing. A `scope="files"` zero with no fallback read is a DRY gate that did not run. The stale-index half is [opencrabs#1213](https://github.com/leshchenko1979/opencrabs/issues/1213).
- **Library APIs & Traits**:
   - Verify external/crate traits and version-specific methods with `grep_docs` (Context7) before calling them.
- **Module Sizing**:
   - Prefer extracting a clean, modular submodule over growing any existing file past ~1000 lines.
- **Issue provenance — blame it, then believe it (owner order 2026-09-30)**:
   - `git log -L` / `git blame` the line to the commit that INTRODUCED it, and read that commit's body, not just its diff.
   - Read the connected issues and PRs that commit cites (`Issue-Ref:` / `Closes #` / `Original issue:`), and search the tracker for the defect class.
   - **Scope every `gh` call `-R leshchenko1979/opencrabs`**: the single remote is `origin`, so `-R` guards against a stale `gh-resolved` key pointing at a REMOVED remote — where the same number resolves to a DIFFERENT issue.
   - State WHY the code was introduced before proposing to change it. A guard, cap or band that looks wrong is often a deliberate trade against a named incident — the rationale lives in the commit body, the doc comment or the cited issue, NEVER in the numbers alone.
   - An issue TITLE is a claim, not a finding: a stale-open issue asserting an unfixed defect makes a lane re-implement landed work. Reproduce at HEAD before believing it.

- **Checkable Completion Formula**: DONE = Full symbol graph & caller tree mapped via `index_search scope="files"`, DRY reuse verified, trait/API signatures confirmed via `grep_docs`, and issue provenance (blame → connected issues/PRs → stated rationale) established before the first edit.

## Phase 4 — Shape the change

- One logical change per branch; drive-by refactors go to their own branch + issue.
- Stage only paths YOU changed: `git add <paths>`. Never `git add -A`, never `commit -a`.
- **A redirect into a TRACKED file destroys it before the command can fail.** `cmd > tracked_file` truncates the target at open time, so a command that then fails leaves an EMPTY tracked file — and `git checkout -- <path>` is the only repair, since the content is gone. Redirect to a scratch path (`/tmp/...`) and move it into place only on success, or use `git show <sha>:<path> > /tmp/x` then compare before writing.
- **A zero-match `grep -c` exits 1, and inside an `&&` chain it silently CANCELS the next command.** `grep -c PAT f && next` does not run `next` when the count is 0 — the chain short-circuits on a result that is a legitimate answer, not an error. So a verification step written this way reports nothing and looks like it passed. Use `grep -c PAT f; rc=$?` and branch on the COUNT, or `|| true` when the zero is expected. The same holds for `[ ... ]` tests whose false branch is not a failure.
- Never revert/reset/amend commits you did not write — report and wait, or branch off.
- **New enum variant → grep ALL matches on it before committing** (v0.4.71,
  Duty-4 P14). `grep -rn '<Variant>::' src/`
  catches both classes pre-commit — box law means they otherwise surface only
  at the CI gate.
- **Revert hygiene (Duty-4 P1, v0.4.77):** after any `git revert`, grep the
  tree for stranded references to the reverted code (callers, args, fields,
  flags) BEFORE committing — a revert that leaves callers is a guaranteed CI
  RED.
- **Read back every `edit_file` result** (v0.4.5): re-read the touched region with
  `read_file` before trusting it — the tool's line report and rendered diff are
  UNTRUSTED UI.

**Branch-attached HEAD before signing (v0.4.14, proposal P5)**: confirm
`git symbolic-ref -q HEAD` resolves (non-empty) BEFORE committing + signing — a
detached HEAD commits silently to a nameless sha, invisible to branch pushes and
unreachable by remote-tracking name. If detached: land the sha to an explicit
ref immediately.

Signing is not optional: an unsigned commit makes you invisible to the notification loop. `tools/git/oc-commit` adds the ambient Session-Id and Issue-Ref trailers automatically — never compose them by hand.

**Verify the trailer block parses after ANY amend/rebase/cherry-pick that
touches the trailer area** (v0.4.71, Duty-4 P2). `tools/state/oc-attrib --repo <path>
--trailers-only --range <A..B>` must show every expected trailer before the sha enters
any gate or push (a hand-rolled `git interpret-trailers --parse` is agent-memory-as-gate-input; c27 J-5).

**Test placement & coding standards** — the register is `reference-fleet-build-ship.md §Coding & Testing Standards` (items 1–3, 5–6: no inline `#[cfg(test)]` in `src/`, `mod.rs` declarations-only, zero `Co-Authored-By`, zero `#[allow(dead_code)]`/`#[allow(unused)]`, `ONTOLOGY.md` sync). Two fork-discipline nuances are NOT CI gates and must not be cited as one: the `mod.rs` zero-`fn` rule, and the `ONTOLOGY.md` sync (v0.4.211/v0.4.213).

**MAIN-CHECKOUT GUARD (v0.4.422, owner order 2026-12-24).** The `pre-commit` hook REFUSES (exit 1) any commit made in the MAIN checkout (`git rev-parse --git-dir` equals `--git-common-dir`) or with HEAD on branch `main`/`master` in ANY tree — a linked worktree on a feature branch is the only place an editor commits. It is a HARD gate: it runs BEFORE `OC_PRECOMMIT_SKIP` and before the rebase/merge skip, so neither disarms it. Bypass is deliberate and HQ-only: `git commit --no-verify`, or `OC_MAIN_COMMIT_OK=1`. Measured safe for the sanctioned landing path: `oc-land` rebases in its own detached temp worktree (`oc-land:253`, `git worktree add --detach`), and a rebase replay does not fire pre-commit at all (driven in a scratch repo). Honest limit: `--no-verify` exists, so it kills the habit, not a determined lane — and the remote cannot tell lanes apart (one GitHub identity), so no server rule can replace it.

**fmt-clean ≠ compiles — audit CALL-SITE SHAPE before you chain (v0.4.141).**
`which cargo` prints a path, but running it prints `BLOCKED` — *the presence of a
path is not evidence of a toolchain*, same family as "an empty result from a wrong
path is not a verdict". Before you push, mechanically
cross-check every NEW or CHANGED call site against the callee's real definition:
**free fn vs associated fn** (a free-fn path on an associated fn is `E0425`),
the **receiver** (`&self` / `&mut self` / none), and **`Drop`-impl move rules**
(moving a field out of `&mut self` in `drop` is `E0507` — take it with
`Option::take()`).
- **Checkable Completion Formula**: DONE = Target change implemented, call-site shapes verified, and signed commit landed on branch with Session-Id trailer.

## Phase 5 — Ship (four beats, then you are done)

The editor's whole shipping instruction is four beats. Nothing else is yours.

1. **Push** the branch. The gate fires by itself (`gate.yml`, `on: push`, `concurrency: gate-<ref>`). There is no dispatch to make.
2. **Watch** the run to its conclusion (`gh run list --workflow gate.yml --limit 5`, `gh run watch <id>`). The run's job NAME carries the head sha — that name, never `headSha`, is the pin. **A wait that cannot finish inside the inline 600 s tool cap is the detached form of this same beat, not a different verb:** `tools/gate/oc-gate resume <run-id>` re-attaches with no dispatch, and `oc-gate wait <ref>` (2700 s budget) is the dispatch-and-wait form — it cancels any live run on that ref, so it is never the way to rejoin one already in flight (`reference-fleet-ops.md` W7).
3. **Fix** by pushing again. The push re-fires the gate and the concurrency group cancels the superseded run. A fix is a push, never a dispatch — a manual dispatch onto a live ref CANCELS the run you are about to read.
4. **Land** on green: `tools/ship/oc-land --sha <sha> --run <gate-run>` — it rebases onto `origin/main` when the tip is behind it, proves the rebase's per-commit patch-identity, and lands on the carried verdict, so a `TRUNK-MOVED` (rc 5) refusal is re-run and an `AUDIT-LOSS` / `REBASE-CONFLICT` / `VERDICT-NOT-GREEN` (rc 4) refusal is fixed and re-gated ONCE. Landing is the last act: no submit, no ledger write, no notify — the `kind=shipchain state=LANDED` row is `oc-land`'s, not yours.

**Then stop.** A commit on trunk that is not yet deployed is the **shipper's** work (`shipper.md`): it discovers the delta against `deployed.sha` and runs `oc-ship --from-main <sha>`. An editor that arms a chain, runs `oc-ship`, or waits on a swap has taken work it does not own.

- **A branch-chain call and a manifest-path call are different entry points, and the difference is
  not cosmetic.** A branch-chain call resolves its tip from the branch ref and lands whatever that ref
  points at when the gate returns; a manifest-path call lands a pinned sha. A lane that reads a
  branch-chain receipt as if it attested a sha has a receipt for a tip that may have moved. State
  which entry the chain used before citing its receipt (`shipper.md §Commands`,
  `reference-ship-traps.md`).

**When a chain comes back to you red**, the diagnosis vocabulary is `shipper.md §Duty S2` (the rc meanings) and `tools/docs/RC-CONTRACT.md` (the canonical register); the fix round is §Phase 6-Fix. Do not re-dispatch a gate to "check" it.

- **`worktree: none` on a spawn is a SILENT COLLISION, not a cosmetic line** (c36 ED-a384-P5). The child shares your directory, so any already-running child of yours is editing the same files — check for live siblings before spawning a second one. The five causes and their remedies: `SKILL.md` §Shared environment facts.

- **Checkable Completion Formula**: DONE = the sha is on `origin/main` and the editor's turn ends there. The ship phase is the SHIPPER's; your obligation resumes at Phase 6 smoke, on the notify.

- **The HAND-OFF is a push, and the ONE read you may make afterwards is `oc-ship --status`** — read-only, it composes "is it live" without arming anything. It is not `oc-ship`, `oc-land` or a wait: those take work you do not own.
- **A FACTORY commit does not go through `oc-land`** (binary-only by design, owner ruling 2026-12-30): land it with a plain `git merge --ff-only` + `git push origin main`. Canon: `reference-fleet-build-ship.md` §`SCOPE-BINARY-ONLY`.

## Phase 6 — Smoke Verification (oc-smoke)

A post-swap notify means your commits are in the new binary: prove the FEATURE works behaviourally against the RUNNING one.

**Everything about Phase 6 has ONE home: `editor-smoke.md`.** The `oc-smoke` invocation and its close-on-PASS default (closing is ON by default and `--no-close` suppresses it; `--no-ledger` close-free, `--close-repo leshchenko1979/opencrabs-dev-factory` for a factory issue, no constant default since #154), the procedural steps, the verdict rules, presence-is-not-behaviour, the channel-RENDERING receipt surface, the UX live-verification stamp, leg-4 probe hygiene, `PARKED-OWNER-EYE` with the L1–L4 law, swap-timing non-coordination and no-auto-rollback all live there. **Read it before writing any verdict row.** Nothing in this section restates them: a second copy is a defect by definition, and a summary of a procedure that lives elsewhere is exactly the shape that certifies the wrong file — the formula below is the ONLY thing this section owns.

- **Checkable Completion Formula**: DONE = mechanical proof of the target feature executing against the running binary (command output, log line with PID/timestamp match, or API receipt), confirmed via `tools/smoke/oc-smoke` (exit 0), recorded in `smoke-verdicts.log`, **and the issue CLOSED on that receipt** — closing is ON by default (`--no-close` suppresses it); a PASS behind an OPEN issue is an UNFINISHED task (`triage.md §Autonomous closure`, class (d)).

## Phase 6-Fix — Fix Loop (Red Carrier Build or Failed Smoke)

A RED carrier run or a failed smoke attributes the failure (via
`oc-attrib` Session-Id trailers) and the SHIPPER routes the fix to the guilty editor WITH evidence.
Your answer is always the SAME sequence:

0. GATE — the bug must already HAVE an issue; the red-run hand-off names
   it. Missing? File it first (Phase 1 procedure). Fixing before filing
   violates the issue-first hard rule (SKILL.md).
1. **DRY GATE (§Phase 3 binds unchanged)**: before editing any file you MUST run
   `index_search scope="files"` over `/root/opencrabs/src/**/*.rs` to map callers and symbol definitions.

2. `tools/git/oc-wt add <task> <branch>` — fresh worktree at the relevant sha (§Phase 2 lifecycle).
3. reproduce → fix → `tools/git/oc-commit -m "<msg>"` — the gated wrapper takes `Session-Id` from the
   ambient session, derives `Issue-Ref` from your latest ledger claim, and folds the
   implementation comment in (§Phase 4 signing laws).
4. push the branch and watch the gate to green (§Phase 5 beats 1–2); on green land with
   `tools/ship/oc-land --sha <sha> --run <gate-run>` (§Phase 5 beat 4 — a bare ff-push refuses
   `TRUNK-MOVED`, rc 5 = re-run). **The fix round is a push, never a chain** — the SHIPPER ships the landed sha.
5. The shipper's `DEPLOYED` fan-out wakes you → `oc-wt remove <task>` when you are done, then
   re-run the §Phase 6 smoke on the swapped binary. A red whose cause is NOT code (infra, a
   dead bus, a refused swap) is the shipper's and does not come back to you; when one does,
   the rc register is `tools/docs/RC-CONTRACT.md` (one row per tool); `reference-ship-traps.md` carries the failure-mode TABLE — coarse rc buckets that cannot distinguish `CARRIER-RED` from `CARRIER-SUPERSEDED`, both rc 4.

**Per-commit laws live in their phases:** branch-attached HEAD + signing → §Phase 4; worktree-writer exclusivity → §Phase 2. They bind EVERY commit in ANY phase — read them there.
- **Checkable Completion Formula**: DONE = Bug reproduced + `index_search` caller check performed + fix committed with trailers + the fix sha is on `origin/main` and the shipper reports it DEPLOYED + **Phase 6 smoke re-test PASSED on the swapped binary** + worktree removed.

## Red-run triage heuristics (shared core, v0.4.10)

ONE location: red-run diagnosis reads these (`oc-build` RED reports + HQ triage); the Editor applies the same ones in its fix round
(§Phase 6-Fix, above). No lane uses them as a licence to fix outside its scope.
- **A new reporting channel owes an enumeration of every call site before it is trusted.** Where a
  fix routes a message through a new surface, every producer that used the old surface must be named
  and moved, because a producer left behind fails silently: the channel is quiet, which reads as
  "nothing to report". The enumeration is the deliverable, not the new channel.
- **Never judge a run by where its log ends.** `gh run view --log` truncates at ~3.66 MB with no
  marker: a GREEN run's stream can stop mid-compilation, 19 min before completion, with zero
  `test result:` lines (measured: run 43872135143, `wc -c` → 3667288, GREEN, log ends
  mid-compilation, and the absence was read as a stall, burning two dispatches). A log tail proves
  only what it contains, never what happened after it stopped. Read `status`/`conclusion` from
  `gh run view <id> --json status,conclusion,jobs` for live or wedged runs; reserve `--log` for a
  completed run whose conclusion is already known.
- **`jobs[]` carries no `id` field.** The identifier a lane needs is on the RUN (`runs[].id`), and the
  job objects carry `name`, `conclusion`, `status` and `steps[]` — so a triage rule that selects
  `.jobs[].id` returns `null` for every job and reads as "the API has no job ids". Select the run id
  from the runs endpoint and match jobs by `name`; never join on a field the payload does not have.

- **`rustfmt` / `oc-fmt` exit 0 proves PARSE, never NAME RESOLUTION** (c34 D4-3, from a
  worker lane that shipped a commit containing `E0428` while reading formatter success as a
  build check). A formatter that succeeds has only parsed the file: a duplicate definition, a
  dropped import or a renamed item fails later on the CI gate as `E0428` / `E0425`. Any diff
  that ADDS or REMOVES an item is UNPROVEN until a gate run stays green on it.
- **Key a watcher on the tracing SOURCE PREFIX, never message text** (c34 D4-5). The watched
  log carries the lane's own command echoes alongside the daemon's events, so `grep -c
  '<phrase>'` counts them — measured 9 "fires" where 4 happened. Match `<file>.rs:<line>:`,
  or a string literal present in exactly one `warn!` call site. (`editor-smoke.md` L2 owns
  WATCH-ARMED; that file sits at the 32 KiB cap, which is where this rule belongs.)
- **`jobs[].started_at` is `null` on a job that HAS started** (c34 D4-4). QUEUED and
  IN-PROGRESS jobs both report `null` there, so the null is not "never started"; liveness is
  `status` together with `steps[]`. And a null `conclusion` is the ABSENCE of a value, never a
  negative verdict — the same law as the EMPTY-read bullet below.
- **An EMPTY read is not a NEGATIVE read** (c29 2026-11-19). A verdict is a *value*; `""`, `null` and a failed call are the *absence* of a value, and absence must fail toward RETRY or UNKNOWN — never toward RED, never toward GREEN. Any code or lane that compares a freshly-read conclusion against `success` and treats everything else as failure has converted a network blip into a verdict. The correct shape is the one `oc-ship`'s LEG5 read already uses — distinguish "read and it was not success" from "could not read", and say which. Neither marker present ⇒ UNKNOWN ⇒ stop, never health. Contrast: the pre-split monolith's LEG5 wait was UNGUARDED (empty conclusion ⇒ `ship-wait-red` + `die 6`); `oc-ship`'s LEG5 wait is guarded — a chain stopped `rc=4 CARRIER-RED` naming a run that had already concluded `success`.
- **Daemon log timestamps are suffixed `+00:00`, never `Z`** (c29 2026-11-19). Any log sweep whose regex keys on a `Z` suffix silently returns ZERO rows and reads as a clean result. Every zero-count log sweep must be validated against a **known-positive control line from the same file** before its zero is believed.
- Fix unresolved-name/import errors FIRST (E0425/E0433...) — later errors are
  usually poisoned fallout. When scopes look shifted, count brace DEPTH, not
  brace counts.
- Match-arm narrowing does not inherit through outer arms — an inner match
  needs its own exhaustive arms regardless of the outer guard.
- **Contradictory INCOMING verdicts → settle via live GH API before acting**
  (v0.4.14, proposal P3): when two claims about the SAME run/sha disagree (e.g.
  a RED report vs an ACK calling that run "in_progress"), resolve with
  `gh run view <id> --json status,conclusion` FIRST — even ACKs can be
  stale. v0.4.6 predicates govern claims WE pass on; nothing sanitizes claims
  that ARRIVE — the receiver checks.
- **A step RED carrying `STALLWATCH FIRE` is a STALL, not a failure of the work**
  (2026-11-17; thresholds re-read 2026-11-19; the LINT leg armed 2026-11-22):
  the gate's watchdog SIGTERMs the build after **480 s** of flat CPU across the
  step's own process tree, so the step dies with no failing test name, usually in
  ~5 min instead of burning to its cap. **The CARRIER is the authority for every
  threshold** — read the step's own `env:` block, never a figure in prose, and a
  `300 s` figure in older text is superseded. **It runs on TWO legs, and they do
  not carry the same predicates:**
  - `rust-tests` (was `pr-gates-nextest`) — THREE predicates: flat CPU **480 s**, no test completing
    **780 s** (armed only after the first completion), log silence **900 s**
    (armed only once the log is non-empty). Silence calibration there is the worst
    healthy compile gap; do NOT derive the 780 s progress figure from silence.
  - the LINT job (fmt + clippy) — **TWO predicates only**: flat CPU **480 s** and
    log silence **900 s**. Predicate B is absent by design: that job compiles and
    never executes a test binary, so it has no completion to count.
  A fire from either leg names `predicate=flat_cpu|progress|silence`, so the
  verdict says which clock ran out.
  **Calibration on the green side only:** the green log is the only COMPLETE one,
  so thresholds rest on it and never on the hung side.
  Read the dump before touching a test: `wchan`/`kstack` (futex vs
  read/io_schedule) is the #781-deadlock vs I/O-thrash discriminator and
  `syscall` names the blocking call. **Do not read a "test hang" off the log:**
  a cancelled run delivers only ~9 min of its 45, so the phase — compile, test,
  deadlock or I/O — is UNMEASURED from logs alone; the stallwatch dump is the first instrument that can answer it.
- **A `cancelled` run is NOT a RED verdict and carries no information about the code**
  (Duty-4 P1). `gh run view <id> --json conclusion` returns
  `cancelled` both when a lane cancelled deliberately and when the 45-min job cap
  expired; neither says anything about the tree under test. Read the run's own
  `conclusion` and require `failure` before triaging it. A `cancelled` run is
  **re-gated on the identical sha**, and the re-run's verdict is the one that
  counts. **Which verb that is depends on whether the sha moved:** if the fix is
  new code, PUSH it — the gate re-fires on the new head and the concurrency group
  cancels the superseded run, which is the normal path; if the sha is unchanged,
  nothing fires on a push (git reports up-to-date and no run is created), so an
  `oc-gate` dispatch IS the recovery and is safe precisely because the cancelled
  run is terminal and nothing is live on that ref. Never dispatch onto a ref with
  a live run: that cancels it, and the loop then reads a cancelled run. Corollary: two runs on a byte-identical tree that disagree are evidence
  about the RUNNER, not about the code — never open a fix round on the failing arm alone.
- **Attribute a gate run to its tested sha by the JOB NAME, never by the run's
  `head_sha`** (Duty-4 P2). Carrier gate runs all execute on the
  carrier branch, so `head_sha` is identical across every lane's runs and cannot
  discriminate them; the tested sha is embedded in the job name
  (`gate / PR-lane gates (<full-sha>)`). Read it with
  `gh api repos/<owner>/<repo>/actions/runs/<id>/jobs --jq '.jobs[].name'`. A run
  attributed from `head_sha` reads as "mine" when it belongs to a peer lane, and the
  misattribution is indistinguishable from a verified one once written into a report.
