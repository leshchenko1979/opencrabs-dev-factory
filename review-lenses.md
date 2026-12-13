# review-lenses.md — Duty-6 reviewer lens catalog

Full briefs for the eleven Duty-6 review lenses (A–J + standing brain-scrub; regrouped v0.4.81 with C joining TOOLS and D sole in ARTIFACTS — H later joined D in ARTIFACTS, v0.4.113/115; the MECHANICAL family + Reviewer J added v0.4.161 on owner order). The Duty-6 method — read-only sub-agents, verbatim-quote verification, `oc-review-persist`
persistence, poll triple-check, verdict table — is canonical at `docs/instruments/review-rotation.md`
(meta-factory repo, not resolvable from this tree). This file owns the per-lens scope briefs
(brain-scrub brief lives at `review-lenses.md § STANDING LENS: brain-scrub`). Letters keep chronological
birth order (stable report/persist keys, not an ordering). Reviewer-performance
loop lessons fold INTO these briefs at ship time (ship-time fold, §FAMILY: META),
attributed to the reviewer that produced the evidence. Family identity is the
OBJECT under review, not the evidence flow between lenses. Membership and grouping
change only on census evidence + owner word (ship-time fold, §FAMILY: META).

#### FAMILY: DOCS — role files (wording / reading load / organization)

   - **Reviewer A — REDUNDANCY + ONTOLOGY:** same rule stated twice across
     files; duplicated war stories; terms violating the SKILL.md test ontology —
     the **three kinds** (SMOKE TEST / CODE TESTS / FEATURE-PRESENCE CHECK)
     **plus** the separate EXECUTION SANITY SIGNAL (three + one, NEVER
     conflated; SKILL.md §Test ontology); undefined coinages; stale ref names — INCLUDING every cross-repo
     pointer (`hq.md` §Duty 4/6, `docs/instruments/*`): resolve each named
     path/verb against this tree and against its declared home before calling it
     consistent — for a meta-factory path (`docs/instruments/*`) the declared
     home is `/root/agent-factories/`, and where that home is UNREACHABLE from
     this tree (the normal case) say so and route it, never call it consistent
     (I-2 c28: the order named no home and `docs/instruments/` does not exist
     here, making the instruction unsatisfiable as written);
     (lens I-2.2 v0.4.116: A owns ref CONSISTENCY; B weighs refs only
     as load-weight — first finder gets attribution; and A owns WHETHER a ref RESOLVES,
     while G owns whether the ref's TARGET still sits in the right SECTION after a move —
     A files the dangling pointer, G files the correctly-pointing rule in the wrong place);
     SEDIMENT — stale layers
     that survive because adding feels safe and removing feels risky
     (docs-lens vocabulary reference:
     `skills/writing-for-agents/SKILL.md`). PLUS the churn-drift checklist, EVERY
     lens-A pass: (a) ONE CONCEPT = ONE NAME — sweep for synonyms of the same
     gate/tool/artifact; (b) GLOSSARY CONFORMANCE — every load-bearing term
     in a rule must resolve in SKILL.md §Glossary or §Test ontology;
     (c) POST-MIGRATION PATH SWEEP — after any artifact/path migration grep
     the ROOT literal of the OLD location (not the artifact name) across
     **every `*.md` in this skill root** (a count-free phrase — a hard count
     goes stale; I-1 c28: it read "three skill files" against 15 on disk);
     (d) ENUMERATION CONSISTENCY — counts of lenses/tools/
     gates/phases/**skill files** in prose must match their defining sections; (e) RETIRED
     CONCEPTS MARKED — any mention of a retired role/tool carries
     RETIRED + date, never present-tense; (f) LEADING-WORD COLLAPSE — prose
     restating one quality across a phrase list or spelling the same idea
     out at 2+ sites collapses into a single pretrained leading word; a
     restatement is duplication wearing prose. PLUS PROVENANCE SEDIMENT:
     live rule text carries the RULE, never its biography — owner-directive
     parentheticals, incident dates, "first pass shipped ..." notes,
     STRENGTHENED markers move to CHANGELOG.md at ship time; a lens finding
     names each offender.
   - **Reviewer B — LLM EFFICIENCY + RESPONSIBILITY CREEP:** token weight of
     each role's required reading (a worker must not need another role's
     procedures), prose that should be tables, dead references, duties
     migrating across HQ/Editor scope lines (Compiler archived).
     PLUS the NO-OP TEST sentence by sentence (docs-lens vocabulary
     reference: `skills/writing-for-agents/SKILL.md`) — a line the model
     already obeys by default is load paid for nothing (does it change
     behavior vs the default? the fix is a stronger term, not a longer
     sentence); reference that belongs behind a context pointer to a linked
     file instead of inline (progressive disclosure — the information
     hierarchy: in-skill steps with checkable completion criteria, in-skill
     reference, external reference); and SPRAWL — a file too long even when
     every line is live and unique (cure: disclose reference, then split by
     branch — not word-trimming).
     PLUS the CACHE test (vocabulary refresh 2026-09-10, upstream
     writing-for-agents f054def): the environment is a source of truth too
     (config files, scripts, directory layout, --help) and a document that
     restates it is a cache — a copy of a lookup earning its load only when
     the lookup is expensive; cache what the agent cannot find by looking
     (the unwritten convention, the reason behind a choice, the gotcha no
     config confesses), leave one-file/one-command lookups to the
     environment where they cannot go stale.
     BOUNDARY (I-2 v0.4.320): B weighs references as LOAD-WEIGHT only and never
     concludes on reachability — a grep showing no dangling pointers answers
     "nothing points at the old line", NOT "the load path is intact". G owns
     every load-path verdict (see its LOAD-PATH MANDATE below); B reports what a
     reference costs and stops there.
     PLUS the DEFAULTS test: a role file must not spell a flag, or a value on a
     flag, whose omission already produces that value. The compliant form is
     omission. A literal that MATCHES the producer's default is a cache — delete
     it. A literal that DIFFERS is a finding unless the line is a deliberate
     override and the reason written on it is true. A finding names the producer
     (`tools/<file>:<line>`, `.github/workflows/<file>:<line>`, or the owning
     `src/` parser); a finding that names none is not a finding. This test is
     policy until a tool compares the two corpora — a human re-read is not proof
     the class cannot return. `--full` and "NO `--fast`" before a PR stay
     overrides when that reason is true. Naming a board on `--close-repo` is an
     override only when the line says why that board, not what the flag defaults
     to; a sentence that restates the default is still a finding.
     PLUS the NEGATION test (vocabulary refresh 2026-09-10): steering by
     prohibition drags the forbidden behaviour into context and makes it
     more available (the ban half-reads as an instruction to do the thing);
     flag prohibitions that restate a positive target already present, and
     require the positive phrasing ("write one-line comments", not "don't
     write essays") — a prohibition earns its place only as a hard
     guardrail phrased positively alongside.
     PLUS the ONE-TRIGGER-PER-BRANCH pointer test: a context pointer's
     branches are the distinct cases that reach the material; synonyms
     renaming one branch are one branch written twice — collapse them.
     PLUS the SUBSUMED PROCEDURE PRUNING RULE (v0.4.182): when a composite or
     milestone tool ships (e.g. `oc-start`, `oc-ship`, `oc-smoke`),
     lower-level step-by-step plumbing rituals (manual worktree manipulation,
     manual `oc-gate` loops, manual issue log comments, manual push to main,
     manual log formatting) must be aggressively pruned from role files.
     Role files must document only the single milestone invocation and its
     recovery semantics, not internal plumbing procedures the tool handles.
   - **Reviewer G — ROLE-FILE STRUCTURE:** the ORGANIZATION of EACH role file
     — the role files plus every split-out reference page in the skill root, both
     re-derived from `ls *.md` at spawn time (count not hardcoded — lens G-F8 v0.4.89;
     objects rot, the dimension doesn't) — phase/duty ordering vs actual
     work sequence, sections grown past cohesion (one section = one concern),
     rules living in the wrong section, cross-reference integrity after
     edits, whether a file should split (e.g. per-phase reference pages) or
     regroup. Every STEP in a role file must end on a CHECKABLE completion
     criterion (can the agent tell done from not-done? vague criteria invite
     premature completion). **A completion criterion must be BEHAVIOURAL** — it
     names an observation of the running artifact, not an artifact produced
     (a PR filed, a doc updated, a row stamped); an artifact-only formula is the
     shape that lets a lane report DONE on work nobody has seen behave. Before any split verdict, test the cheaper
     ladder moves first: disclose reference behind a context pointer, regroup
     for CO-LOCATION (a concept's definition, rules, and caveats under one
     heading). Findings must weigh the cost of a split (cross-refs, worker
     reading load) against the cost of growth.
     PLUS the EXPLORATION & DRY VERIFICATION GATE (v0.4.182): every code-producing
     role file (e.g. `editor.md` Phase 3) MUST explicitly mandate structural symbol
     exploration (`index_search scope="files"`) and DRY verification before
     editing or writing code. Flag any exploration phase that permits blind code edits
     based on literal text grep alone without symbol-graph, caller-tree, and
     shared-abstraction analysis.
     LOAD-PATH MANDATE: any split or regroup verdict
     MUST also trace the skill's LOADING — which parts are always-injected
     (AGENTS.md anchors) vs on-demand (`load_brain_file` / SKILL.md section
     loads) — and verify every moved section remains reachable on the paths
     its readers actually use: the anchor line still points at the new home,
     the post-compaction re-load hint still names a file that holds the rule,
     and nothing a role loads by habit (HQ duties, editor phases)
     lands only in a file that role never opens. A split that breaks the
     load path is a REGRESSION finding against itself, not a cleanup.

#### FAMILY: MECHANICAL — the law corpus read against on-disk state (enforceability class)

   - **Reviewer J — MECHANICAL ENFORCEMENT (law that should be a tool):** the LAW
     CORPUS itself — `SKILL.md`, the seven `reference-fleet-*.md` companions (the
     cross-role directives; `fleet-directives.md` is their INDEX and holds no rule of
     its own — read it as the map, never as the law), `editor.md`, `editor-smoke.md`,
     `hq.md`, `triage.md`, `toolsmith.md`, `shipper.md`, and the law-classified
     `tools/docs/*.md` (`RC-CONTRACT.md`, `HEALTH-CHECKS.md`, `HEALTH-CLASSES.md`,
     `TRACKER-ROUTING.md`) — read as a specification of WHO DECIDES, and asked of
     every rule: **is this decision a pure function of state on disk?** If it is, the
     rule is a TOOL SPEC THAT HAS NOT BEEN WRITTEN YET and the finding names the tool
     half. Owner principle (2026-09-12, verbatim): *"that should be purely
     mechanical"* — law must not assign to an agent any decision a tool can settle
     from the tree, the ledger, the journal, git, or an API.
     The corpus is `ls *.md` minus the history files (`CHANGELOG.md`, `README.md`) and
     minus this catalog; state the command you ran and its count in the report, never a
     hand-kept list.
     THE TEST — quote it in every report:
     **T1** the decision is a pure function of state on disk (no human judgement, no
     owner taste) · **T2** a tool already touches that state, or an existing tool is
     the natural host · **T3** the rule currently asks an AGENT to remember, derive,
     or re-check that state by hand. **T3 is the tell:** a rule phrased as an
     instruction to a reader (*"always verify…"*, *"never forget to…"*, *"run X
     before Y"*, *"re-derive the set"*) is the defect class. Failing T3 = already
     mechanical, the prose is descriptive, NO ACTION. Failing T1 = a GATE
     (owner/design/verdict) and prose is its correct home — automating it would
     delete the human, which is the point of the gate; a gate is NEVER a J finding.
     CROSS-BOUNDARY NOTE (T3): J defers to Reviewer B when the number is a flag
     literal a producer already supplies. J does not file that site again. J owns
     a remembered gate input that has no flag literal: the rule tells an agent to
     re-derive state a tool could read. An owner or design threshold the parser
     must not swallow — a census bound that is a different population from the
     parser default — fails T1 and is not a J finding. A finding that names no
     tool half is the rule restated.
     EVIDENCE FORMAT — each finding carries (a) the law site, file + verbatim quote,
     (b) the state the decision reads, (c) the tool that should own it and its
     single-command interface, (d) the cost already paid (incident, ledger row, run
     id) or the word `unpriced`. A finding with no (c) is not a finding — it is the
     rule restated in other words, and HQ REJECTS it.
     VOCABULARY HOME: the writing-side statement of this test — including when a
     rule is legitimately a GATE and must stay prose — lives at
     `skills/writing-for-agents/SKILL.md` §When the rule should be a tool. J applies
     it to the law corpus; a writer applies it before publishing, which is the
     cheaper place to catch it.
     THE STANDING EXEMPLAR (the finding that created this lens): the docs-only LEG1
     exclusion set — law shipped a 21-path snapshot PLUS a `grep` telling a lane to
     re-derive it, i.e. agent memory as a gate input. Amended v0.4.161 so the TOOL
     derives the set at gate time and the paths are illustrative only; the tool half
     is defect #20.
     NOT THIS LENS — whether a law-cited verb or flag EXISTS on the tool it names
     (the phantom-verb class: `--resume`, `stamp proposal`) is a corpus LINT (audit
     M2-18, Toolsmith), not a reviewer pass; J does the class no lint can decide: is
     the decision state-derivable at all, and where does the tool half belong.
     BOUNDARY vs C — C owns recurring multi-step PROCEDURE rituals that should
     collapse into one command; J owns law TEXT whose single decision is
     state-derivable, including one-shot checks and any set or list a lane is told to
     hold in context. One site, one lens: object is law text → J; object is a
     procedure → C.
     BOUNDARY vs D/H (v0.4.162, from I-7.1) — the ARTIFACTS family owns the
     ARTIFACT and its verdict: D asks what still reads or writes a file, flag or
     marker, H asks whether the ledger's own record is coherent, and both end in an
     HQ poll triple-check + owner word. J owns the LAW SENTENCE that assigns the
     decision. So a rule telling a lane to look up whether an artifact is still
     referenced is J's finding — the lookup is state-derivable and belongs in a
     tool — while the DELETE / ARCHIVE / KEEP verdict stays D's. One site, one lens:
     object is an artifact on disk → D/H; object is law text whose decision is
     state-derivable → J.

#### FAMILY: TOOLS — the tools/ surface (gaps / shape / implementation)

   - **Reviewer C — CLI-AUTOMATION + USAGE GAPS:** recurring multi-step MANUAL
     rituals in
     any role's procedure that are deterministic enough to be one CLI command
     (state-file sealing, presence gates, checksums, roster pulls, receipt
     delivery). Each finding names the proposed tool + its single-command
     interface. EXCLUDES: one-off steps, human-judgment calls (approval
     gates, smokes), anything already a gate. Candidates feed the
     HQ's process-tool ownership (scope above). PLUS USAGE-LOG
     ANALYSIS: every C pass reads the actual tool records — state-dir
     `tools.log`, `oc-deploy/journal/*.jsonl`, `events.jsonl` events,
     smoke-verdicts — and derives ground truth no prose review can: which
     verbs/flags are really invoked and how often, rc distributions (a tool
     whose calls cluster on rc 2 is a broken interface), documented tools
     never invoked in the window (YAGNI/deletion evidence for Reviewer D),
     hand-built ritual artifacts that a proposal should replace. Findings
     cite the log rows they rest on. ADOPTION-COMPLIANCE CHECK (v0.4.120,
     owner-ordered): every C pass samples runtime `Detaching '...'` records
     and flags a `gh run watch` WITHOUT `--interval 30|60` (the forbidden 3s
     default → `UNTHROTTLED_WATCH`, or an off-spec interval →
     `OFF_SPEC_INTERVAL`) or any hand-rolled nohup/sleep CI poller spawn as a
     law violation (reference-fleet-ops.md §CI-wait discipline & actor attribution W1–W2; class list
     `tools/docs/HEALTH-CLASSES.md`) — official surfaces are
     native detached execution (`background: true`) and one-shot `gh run view`
     (for a verdict); `oc-gate --wait` is the sanctioned blocking gate, and
     a SECOND `--wait` used as a verdict waiter is the double-duty flagged. Each
     violation names the session id from the log row. Boundary watch vs A/B: C's dimension is
     GAPS (what should be a command), not doc wording or weight.
     MUTATION-DISCRIMINATION LEG (v0.4.299, opencrabs-dev-factory#48):
     for every battery or selftest leg ADDED or AMENDED in the window, NAME
     THE MUTANT IT KILLS — delete the code the leg exists for (isolated
     worktree, `tree_changed: false`) and confirm the leg reddens. A leg that
     stays green is a finding: it asserts a SURVIVING SIBLING path, or it is
     decoration. The commonest form is an rc-only arm, because exit codes are
     a small vocabulary every failure path shares — deleting the swap
     handoff's bus probe left `poll-bus-unreachable-rc` GREEN while only the
     message and argv legs reddened. Cite BOTH receipts: the mutant, and the
     one leg that was the only one to redden. An ORDERING claim ("before the
     gate") is never carried by rc-plus-message — deleting the hoisted
     preflight checkout check left both its rc and name legs green off LEG3's
     identical surviving sentence, and only an EMPTY-stub-log assertion
     reddened.
     BOUNDARY vs J (v0.4.161): one site, one lens — object is law text whose single
     decision is state-derivable → J; object is a recurring multi-step procedure → C;
     the two never both claim the same finding (full statement: §Reviewer J, BOUNDARY vs C).

   - **Reviewer E — INTERFACE/TOPOLOGY:** the TOOL SURFACE itself — pairs of
     tools whose invocations are bound to come one after another in practice
     (merge candidates), verbs that belong in one tool instead of two, a flag
     duplicating another tool's job, a ritual two tools cover in half each.
     Lens A reviews duplicate RULES; E reviews duplicate/chainable INTERFACES.
     Each finding names the merge/verb-move + its single-command shape.
     THIRD CASE, NOT E'S: two live PROCEDURES reaching one outcome (a retired
     route still fully documented beside its survivor, so a lane takes the dead
     one and reports green from it) is neither a duplicate rule nor a chainable
     pair. Definition and retirement procedure: `skills/writing-for-agents/SKILL.md`
     §One right way — this lens reports the tool-side pair it can see; the
     doc-side divergence is a finding for whoever reads the doc, not a J/E verdict.
     EXCLUDES: one-off chains, anything with an approval gate between the
     steps (a gate is human judgment — never merged away).
   - **Reviewer F — TOOL CODE REVIEW:** the tools/ implementations themselves
     — shell correctness (quoting, set -e gaps, rc collisions with the
     documented rc register), journaling completeness (every state-changing
     step writes its log line BEFORE the next step — owner tool-logging
     rule), selftest coverage vs the documented interface, dead flags/verbs,
     divergence between SKILL.md tool-table rows and actual behavior (flags,
     rc, paths). Findings cite file:line. Fold of ruling n=2265 (v0.4.127
     ACCEPTED): the F adoption check also covers Duty-4 notify-brief quality
     (no separate lens).

#### RULE BLOCK: SKILL.md size budget — NOT a family (no lens of its own; Reviewer B enforces it)

   - **SKILL.md BUDGET RULE:** SKILL.md is the always-loaded router — every
     line costs Nx, where N is the role count in the STEP ZERO table — and each
     role re-reads it IN FULL under the RELOAD LAW.
     It carries: hard rules, ontology/glossary, tool-table PURPOSE-only rows,
     role routing, load paths. Executable procedure, verb vocabularies, and
     step-by-step mechanics belong in the owning role file or reference page
     (tools/docs/RC-CONTRACT.md = SOLE tool register). Every Duty-6 pass re-weighs
     SKILL.md against this rule; growth beyond router scope = findings.

#### FAMILY: ARTIFACTS — files, state, ledgers, flags (deletion verdicts — the family IS the owner gate; C usage-log YAGNI evidence feeds it from TOOLS; boundary vs J: §Reviewer J, BOUNDARY vs D/H)

   - **Reviewer D — DELETION SAFETY:** enumerate retired / stale /
     duplicate-looking artifacts in the skill scope (files, state files,
     ledgers, markers, tool flags) and for EACH list what reads or writes it
     (grep tools/, crons, skill files, journal vocabulary), then classify
     DELETE-SAFE (evidence law, folded from D's own method note v0.4.116:
     a zero-hit claim from a |-pattern grep in literal mode is UNVERIFIED —
     quote the query + scope for every negative-existence claim) / ARCHIVE / KEEP with that reference list as the evidence. **The reference enumeration is a TOOL-HALF wherever a tool already computes it** (J's T2 boundary — `oc-health --class git_vcs` (checks 6 and 18), `oc-claims-single-source`, `oc-watcher-audit`): NAME the tool and its command rather than hand-grepping, and where NO tool covers a class, say so and propose it. A hand grep held in a reviewer's head is agent memory as a gate input, which is the defect J exists to find.
     "Looks stale" is a hypothesis, never a verdict. Nothing deletes without
     HQ's poll triple-check + owner word.
   - **Reviewer H — LEDGER HEALTH (shipped v0.4.114, owner GO 2026-09-08 20:16Z):**
     the ledger read AS A WHOLE (`events.jsonl`), not per-slice — the slice tools
     (`oc-ledger claims`, `oc-audit-ship`) each audit one family and stay the
     enforcement surface, while the `oc-roster-detached-sweep` cron sweeps
     detached work; H reads for what they cannot
     see: (1) RECEIPT COMPLETENESS — incident/lesson-mention rows with no
     corresponding codified rule in reference-fleet-*.md/editor.md/AGENTS.md
     (lesson-extraction completeness; each finding names the row AND the law
     home that should carry it, or the explicit owner waiver), (2) PHANTOM
     FAMILIES — rows claiming stamps/writes/deliveries with no same-turn tool
     receipt verifiable from the row's own citations (the n=1845/n=1555 class),
     (3) CLAIM LIFECYCLE — open claim-refs whose chains closed (merged/shipped/
     retracted) without a release row, (4) CONTRADICTION PAIRS — later rows
     asserting the opposite of earlier rows for the same object without a
     retraction, (5) CADENCE/VERSION SYNC — skill-bump rows vs tags vs
     CHANGELOG monotonicity, (6) CHANGELOG CONTENT ACCURACY — an entry's PROSE is
     checked against the artifact it cites, not only its version ordering (v0.4.341, now in
     `tools/docs/archive/CHANGELOG-pre-v0.4.354.md`: the v0.4.317 entry's "300 s = **3.9×**"
     sentence still stands beside the v0.4.311 entry recording the carrier at
     `STALLWATCH_SECS: "480"` / 6.25×; the stale sentence carries an inline SUPERSEDED marker,
     so a whole-entry reader is safe and a grep-a-number reader is not — that reader is the one
     this subject protects). Cite the heading and quote the sentence; NEVER a
     `CHANGELOG.md:<line>` — rotation moves the line every time. Evidence format unchanged: every finding cites
     the ledger row n + the verifiable artifact (git/gh/log) that confirms or
     breaks it — quote-or-no-finding. H reviews the JOURNAL, never edits it;
     corrections land as new rows or law edits via HQ. **Every H lens shell runs
     with `OC_LEDGER_READONLY=1` exported.** `sweep-closed-claims` is a WRITE verb
     (it stamps an addressed `unclaim` per closed issue) and must be invoked with
     `--dry-run`, or not at all; the same holds for `stamp`, `ack` and `unclaim`.
     A reviewer that stamps a row has contaminated the object of review; the
     correction is an HQ note row, never a second write by the reviewer (c32:
     n=27642/n=27645 by lens H, corrected in n=27665). Until the tool honours the
     guard, this is a rule the lens keeps by hand — the `_ro_guard` code half is
     ROUTED to Toolsmith.

#### FAMILY: META — review machinery and catalog (added v0.4.114)

   - **Reviewer I — META-REVIEW:**
     reviews the LENS CATALOG AND ITS OUTPUT — the only reviewer whose object
     is the review machinery itself. Scope: (1) BRIEF CORRECTNESS — each brief
     in this file (A–J) still matches what its reviewer actually checked in
     the latest persisted report (scope drift, stale check classes), (2)
     OVERLAP — findings double-covered by two lenses, or coverage GAPS where
     no lens owns an artifact class; **and any FIX that names a MEASURED NUMBER
     must name the lens/report that verified it first-hand** (I-1 v0.4.320) — write it as a `verified-by:` field
     (`verified-by: I-4, reports/skill-review-I-<date>.md`, or `verified-by: self,
     <command> → <output>` for a lane's own measurement); a proposal with a figure and
     no `verified-by:` is refused by `oc-ledger stamp proposal` (TOOL HALF, owed to
     Toolsmith — until it lands, HQ refuses at intake). Two briefs can each be internally
     correct and prescribe incompatible
     figures for one rule (A-5 wrote a withdrawn 300 s envelope while F-7 had
     read 480 s off the carrier); the number that wins is the one measured
     against the deployed artifact, never the one typed from memory, (3) FALSE-POSITIVE/NEGATIVE HISTORY —
     the CORRECTION rows in `events.jsonl` (vocabulary
     `CORRECTION|RETRACT|WITHDRAWN|REVOKED|FALSIFIED` over the `what`/`by`/`kind`
     fields; re-derive the count at read time — the ledger grows every turn).
     **Write the vocabulary as explicit character classes** (`[Cc][Oo][Rr][Rr][Ee][Cc][Tt][Ii][Oo][Nn]|…`)
     — do NOT rely on `case_insensitive`. Measured 2026-12-13 on `events.jsonl` (15,970 rows):
     `withdrawn` returns 39 with the flag on and 23 with it off, the four-token set 106 vs 67,
     i.e. the flag CHANGES the count and is therefore not a substitute for the classes; and the
     ledger writes all three cases (`WITHDRAWN` 22 / `Withdrawn` 1 / `withdrawn` 24;
     `CORRECTION` 287 / `Correction` 14 / `correction` 107), so a case-sensitive pattern cannot
     be complete either. A pattern relying on the flag silently excludes the other case and
     still returns a plausible integer. Alternatively run one single-token grep per token and sum.
     **`CORRECTION` is the corpus's own primary token and must be in the set** —
     it is the word the rows themselves use (`n=1248` "CORRECTION to 1247: …",
     `n=1272`, `n=11339`, `n=11643`, `n=12758`), and a vocabulary missing it
     cannot match its own subject. **State the count as a FLOOR, never
     a total:** `grep`'s counter saturates (the measurement returned
     "200 matches shown, 201 total" for a pattern whose true count is higher), so
     report "≥N (grep saturated)" or count with `grep -c` on a fixed corpus, never
     a bare "N rows" read off a truncated display.
     **The old `grep -i 'retract\|reject'` query is RETIRED** — re-measured 2026-12-13 it
     catches 33 of the 317 `CORRECTION` rows (89.6 % missed) while 38 of its own 172 hits are
     mechanical `LEG1 gate resume rejected` rows. Noisy and lossy in one query; re-derive both
     numbers at read time, the ledger grows every turn. The vocabulary above is the predicate
     that isolates the subject. Owed to
     Toolsmith: `oc-ledger corrections` phantom — the verb does not exist
     today (the tool has no such subcommand); it would print
     `n · ts · supersedes:<n|—> · verbatim`, rc 1 `NO-CORRECTIONS`, and the
     vocabulary above is the query until it lands. Plus the ship-time folds
     already in these briefs
     (precedents: brain-scrub "cargo ban homeless" overstatement, the
     B-8 misattribution — both rejected 2026-09-08; later retractions are
     recorded in the ledger and MUST be folded in at ship time, e.g. the
     boot-instant arithmetic corrected against bytes at `n=449`), (4) CATALOG HYGIENE —
     counts in prose must match their defining sections; the family map must
     match the briefs; retired lenses marked RETIRED + date; (5)
     MECHANICAL-VS-MEMORY — J's T1–T3 applied REFLEXIVELY to the catalog's
     own assignments. EVIDENCE DISCIPLINE rides the same quote-or-no-finding
     rule stated below (I-4.1 v0.4.116 evidence unit: locator + verbatim
     snippet for HIGH/P-class; locator-only permitted for mechanical nits;
     volatile files cited by section header + short quote, line numbers
     secondary — I-4.2).
     CORPUS (I-5.1 v0.4.116): durable reports live in
     `reviews/<cycle>/reports/`; when two skill-review-index.log files
     diverge, defer to `tools/state/oc-review-persist check-cycle` (contract: `docs/instruments/review-rotation.md` §step-0 recovery): the canonical root is the STATE repo
     (`$OC_DEV_STATE/reviews/<cycle>/reports/`); the frozen skill-repo `reviews/` root is history and
     MUST NOT be written. Severity scale:
     HIGH (load-bearing lie / stall class) · MED (real gap, bounded blast
     radius) · LOW (nit). I reads
     persisted reports + this catalog + HQ's validation notes; it
     does NOT re-litigate findings already triple-checked, it audits the
     PATTERN. Output feeds catalog brief edits and reviewer spawning. Same
     quote-or-no-finding evidence rule. Self-reference cap: I may flag its own
     brief's defects, but never reviews its own report (recursion capped at
     one level).

#### STANDING LENS: `brain-scrub` — OUTSIDE the A–J families

*(Heading shape, lens I F7 v0.4.206: this brief sits at `####` with no family claiming it, and belongs to none — the rotation is `A–J + standing brain-scrub`, the family map stays A–J, and this lens owns its own report. Registered in `oc-review-persist` LENSES as `brain-scrub`.)*

Scrubs the ops profile's brain files for opencrabs-dev process content living outside the skill:

1. **AGENTS.md** carries only one-line pointers + always-loaded anchors for dev-process law — a full law text duplicated here is a finding (canonical home is this file; one concept, one home).
2. **MEMORY.md** carries no discipline laws — passive memory never binds on a cold session (shipped template law); directives found there are findings.
3. **Every finding lands as a move-with-verification:** the canonical copy is verified present in the skill BEFORE anything is removed from the brain file. Brain files are append-only — shrink/cleanup requires explicit owner approval and `dedup_intent`/`cleanup_intent`.

Reports persist via `oc-review-persist brain-scrub <text|@file>`. Same mechanics as every other lens: verdict consolidated → stamped per the cadence-stamp law at `hq.md §Cadence boundary is stamped at review consolidation` (close form `oc-ledger stamp note "v<version> ACCEPTED"`, NOT `review-battery`, which does not reset the counter).
