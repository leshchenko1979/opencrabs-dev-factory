# HARVEST — owner-requested upstream PR lane: port → gate → file → follow

**Load only after SKILL.md confirmed the role is HARVEST.**

**RELOAD LAW & MANIFEST CURATION (Section 10):** Canonical procedure lives in `fleet-directives.md §Post-compaction skill reload & context manifest curation` (keep `opencrabs-dev`, `harvest.md`, `fleet-directives.md` in `active_skills`; re-read on compaction/spawn).

> Single home for the upstream-PR phases. Loaded when Triage dispatches a
> READY cluster (Phase 7 trigger) or an owned PR needs lifecycle action
> (Phase 7b). Editors do NOT load this file — the editor's obligation ends at a
> behavioural PASS on the running binary; Triage surfaces and counts, never ports or files.

## Phase 7 — Owner-requested upstream filing (only for groups the owner names)

Trigger: the feature is COMPLETE — merged into fork `main`, shipped inside a
green swapped build, smoke test PASS (v0.4.104 4-Leg Smoke Rubric). **That PASS is
the finish line; nothing is owed upstream.** Only when the owner has named this group
for upstream (UPSTREAM-ON-REQUEST, step 0a) does the HARVEST lane prepare the branch,
post the smoke evidence, and file. Development-time contact stays issues-only;
this PR is the ONE sanctioned exception (owner-named groups only).

```bash
# 0a. FILING GATE (v0.4.226) — resolve the current state LIVE, never from memory:
#       tools/state/oc-ledger mode --factory opencrabs-dev
#     rc 0 = a declaration was printed. rc 1 = NO readable declaration (fail closed).
#     rc 2 = usage error (the verb REFUSES an unscoped read, because one shared ledger
#     lets another factory's row outrank yours on recency alone). **THE REFUSAL IS THE
#     FEATURE — never "fix" it back to a bare `oc-ledger mode`:** an unscoped read is
#     exactly how the meta-factory's `MODE: FACTORY-PAUSED` row won on recency. Pass
#     `--factory`; do not widen the verb.
#     ANY value outside {FORK-STANDING, UPSTREAM-ON-REQUEST, DEGRADED, HIGH-TRUST}, or
#     any non-zero rc, means FORK-STANDING — nothing is filed. Say so explicitly:
#       harvest: unknown MODE value '<v>' (row n=<n>) — failing closed to FORK-STANDING
#     Fail closed because a `MODE:` token outside the registered grammar is never
#     permission to file: `MODE: FACTORY-PAUSED` (a real owner order, 2026-11-17) sat
#     unregistered for months and was returned as a valid declaration. The ledger is
#     append-only, so such a row is NAMED and never deleted.
#     Resolution law + fail-closed default: SKILL.md §CONSENT REGISTER.
#       FORK-STANDING        -> do NOT file; the work is FINISHED at a smoke PASS on the fork.
#       UPSTREAM-ON-REQUEST  -> proceed to step 0b for the OWNER-NAMED groups only.
#     State semantics, the legacy-token mapping and the CURRENT STATE are LAW and live in
#     SKILL.md §CONSENT REGISTER — this step supplies only the READ FORM.
#     THIS VERB IS THE ONLY READER. `oc-harvest-dispatch` resolves the MODE it prints on
#     the dispatch envelope by CALLING it (rc 0 = the declaration, any non-zero =
#     FORK-STANDING) and forwards the verb's refusal line into the envelope — it does
#     not scan the event tail itself. Two readers each owning a copy of the grammar are
#     two readers that can disagree, and a private scan walks PAST a newer
#     out-of-grammar row to answer from an older one (factory #185). If you are about to
#     write `events … | grep 'MODE:'` anywhere, you are re-creating that defect.
#
#     AN APPROVAL IS STAMPED, THEN READ — it does not live in the chat scroll
#     (owner order 2026-09-26T23:50:45Z, landed 2026-09-27). A Telegram reply or
#     reaction is the approval FORM; a ledger row is its DURABLE RECORD, and only
#     the row is what another lane can find. Before filing under UPSTREAM-ON-REQUEST:
#       READ FIRST (note the --n, see below):
#         tools/state/oc-ledger events --n 3000 --kind note --full | grep -o 'FILING APPROVED[^—]*'
#       An approval covering YOUR group => file, do NOT re-ask.
#       None => request it in your topic, and THE MOMENT IT IS GIVEN, stamp it:
#         tools/state/oc-ledger stamp note "FILING APPROVED: group #N + #M — owner <ts> (\"verbatim\")"
#     The unit is the PR GROUP, not the issue — one approval covers every member and
#     a member never needs its own tap. Prefix is canonical FOR STAMPING: `FILING APPROVED: group ` — but the READ must NOT depend on it (see the PREFIX clause below).
#
#     --n IS LOAD-BEARING ON THIS READ TOO, for the tail-window reason stated in
#     SKILL.md §CONSENT REGISTER: a bare `events --kind note` returns ZERO
#     FILING APPROVED rows even when they exist, and an empty read is INDISTINGUISHABLE
#     from "no approval exists" — which makes a lane re-ask the owner, the exact defect
#     this clause exists to remove.
#
#     THE PREFIX IS NOT LOAD-BEARING — match the PHRASE, never `: group ` (measured
#     2026-10-04, this lane): the canonical pattern `'FILING APPROVED: group [^—]*'`
#     returned **7** rows while the ledger held **9** genuine stamps — it MISSED
#     `FILING APPROVED: unit #680 + #681 + #682` (n=13836) and `#645 UPSTREAM FILING
#     APPROVED BY OWNER` (n=12642). A narrow prefix reproduces the SAME defect class as a
#     missing `--n`: a false "no approval exists" that makes a lane re-ask the owner for a
#     grant he already gave. The widened match is a strict SUPERSET of the canonical one,
#     so it can only ADD candidates — a prose row that merely mentions the phrase is
#     filtered by the `covering YOUR group` test above, never silently trusted.
#
#     AND `--full` IS LOAD-BEARING ON THIS READ: `events` caps every row's `what` at 160
#     chars and discloses the cap on stderr (`N row(s) had 'what' truncated`), so a
#     non-full read can hide a stamp whose phrase sits past the cap. On the same read,
#     2070 rows were truncated; the #763 hold row (n=14175, `no FILING APPROVED row for
#     #763`) was one of them.
#
#     THE ASK CARRIES A SUMMARY, NOT A NUMBER LIST (owner order 2026-09-30T11:38Z, topic
#     "Upstream: Harvest"): per unit in the group, ONE SENTENCE OF DEFECT and ONE SENTENCE
#     OF FIX, in the user's terms — not the issue number, not test names, not gate receipts.
#     Issue links, census and gate evidence ACCOMPANY it; they do not replace it. An ask that
#     names only issue numbers is INCOMPLETE: the approver cannot approve what he has not been
#     told (owner, verbatim 2026-09-27: "what is 225 about?" — asked because the ask omitted it).
#     Binds the FILING ask ONLY: no new gate, no second approval, and no licence to bundle
#     (one issue per PR still binds — the summary describes each unit separately).
#
#     THE PR CARRIES THE VALUE AND NECESSITY OF THE CHANGE (owner order 2026-09-30T22:48:43Z,
#     relayed by the harvest lane 4b0990b7; recorded n=13833). Owner, verbatim: "It's imperative
#     for a PR to carry the value and necessity of the change. Why do the users need it? What is
#     the job to be done? You should refuse PRs if this is not clear to you from the issues."
#     The PR body MUST carry, in the user's terms: WHY the users need it, and WHAT the job to be
#     done is — a named section, not a phrase in passing.
#
#     ENFORCEMENT IS TWO-TIER, because the halves cost differently (harvest lane's assessment,
#     accepted): (a) PRESENCE is mechanical and cheap — the body carries the named section;
#     (b) SUFFICIENCY is a lane judgment and CANNOT be mechanised — a heading plus "improves
#     reliability" passes any grep and is WORSE than no section, because it launders a weak change
#     as a valuable one. Presence is not behaviour — the same law the smoke verdicts already run on.
#     THE REFUSAL TRIGGER IS "THE STATED VALUE IS UNFALSIFIABLE", never "I am not convinced":
#     unfalsifiable is decidable, unclear is not. Refuse, and name the unfalsifiable sentence.
#
#     CORRECTIVE-CHANGE CARVE-OUT: a corrective fix's value is SUBTRACTIVE — nothing new appears,
#     something false stops appearing (#680 is the specimen: it stops a diagnostic naming the wrong
#     cause). For a `fix(...)` unit the necessity is the DEFECT and the falseness it removes; do NOT
#     invent user-facing value for a change that has none — that inverts the rule's intent.
#
#     THE PRECONDITION IS AN ISSUE-SIDE PROPERTY. When the issue does not state the job to be done,
#     the right act is to FIX THE ISSUE, not to compose prose at PR time. Measured 2026-09-30 by the
#     harvest lane: the fork has NO `.github/ISSUE_TEMPLATE/` (`.github/` carries only CODEOWNERS and
#     workflows/), so a value section is a CONVENTION, not a template product, and nothing makes it
#     self-correct — 4 of 12 sampled open issues carry a value section (720, 719, 710, 709), 8 do not.
#     The issue-side repair is TRIAGE's work item; the refusal must not land on the filing lane for a
#     defect it did not cause.
#
#     TWO GAPS THIS CLAUSE DOES NOT CLOSE, both recorded 2026-09-27 (lane 7e1ebbb6, Duty-4 `20260927-c25`):
#     (a) AN APPROVAL GIVEN BEFORE 2026-09-26 HAS NO READ PATH. The stamp-then-read law begins with this
#         clause, so approvals issued earlier exist only as chat scroll — the owner's 2026-09-25T21:13Z order
#         ('harvest T3 and the 6 issues') is recorded as a ROUTING NOTE, not as a `FILING APPROVED` row, and
#         binds nobody. Treat any pre-clause approval as UNSTAMPED: re-confirm it and stamp it in the same turn,
#         rather than citing the chat line.
#     (b) THE DELIVERY LEG ASKS 'was the TARGET woken?' AND NOT 'did MY PAYLOAD land?'. A `Delivered` verdict
#         proves the route; the content is settled by the target's OWN row (messages / notify_queue), never by
#         the verdict. Where the two disagree the row wins, and a mid-turn park is a delivery, not a loss.
# 0b. FILING NOTICE: post the smoke-test EVIDENCE + the filing report in
#    YOUR forum topic (what you drove, what you saw, run id + built sha + PR URL).

# 1. list fork-only commits, pick THIS feature's (trailers + touched files)
#    — mechanized: `tools/state/oc-attrib --range <old>..<new> --contributors` (3-col TSV:
#    session-uuid / issue_refs / sha7s) or `tools/state/oc-attrib --range` for
#    roster-resolved roles; the raw form:
git -C ~/opencrabs fetch adolfousier
git -C ~/opencrabs log --format='%H%x09%s%x09%(trailers:key=Session-Id,valueonly)' \
  adolfousier/main..origin/main

# 2. harvest onto a branch off UPSTREAM main — NEW worktree, usual hygiene
#    (E1, v0.4.80: `oc-wt add --create` IS the sanctioned creation path.
#     The old "oc-wt never creates" raw `worktree add -b` ritual taught a
#     false interface fact; use `--create` unless that flag is unavailable.)
tools/git/oc-wt add up-<feature> leshchenko1979/<feature> --create --from adolfousier/main
git -C ~/opencrabs-wt/up-<feature> cherry-pick <sha1> <sha2> ...
# 2a. BASE FRESHNESS before the gate dispatch (Duty-4 P4, v0.4.80;
#         AMENDED v0.4.93 — scope NARROWED to pre-filing only, owner "go all"
#         2026-09-07 on the Adolfo-protocol amendment):
git -C ~/opencrabs fetch adolfousier
git -C ~/opencrabs rev-parse adolfousier/main   # must equal the sha the port was cut from
#    upstream moved since the port? RE-PORT onto the new base — BEFORE filing.
#    SCOPE (v0.4.93): applies ONLY while the work is fork-internal (branch,
#    gate, pre-filing). Once the upstream PR is FILED, the PR-freeze law
#    (below) takes over: NO re-port, NO force-push, NO head/body changes —
#    a filed PR is frozen regardless of upstream main movement. Conflict
#    resolution after filing is the MAINTAINER's side of the wall (merge
#    locally, fix on top, push, comment). Post-merge, upstream main carries
#    the fix; fork-side sync stays owner-gated (upstream-merge-runbook.md).

- **PR-FREEZE LAW (v0.4.93, owner "go all" on the Adolfo-protocol amendment
  2026-09-07):** an upstream PR is FROZEN the moment it is filed with CI green
  at push. NO re-port, NO force-push, NO head changes, NO body updates — even
git -C ~/opencrabs-wt/up-<feature> push -u origin leshchenko1979/<feature>

```

```bash
# 2c. CI gate on the PR head — the Phase 5 pr-checks gate, re-run.
#     CI is the ONLY executor: NEVER run cargo locally (box law). A green run URL IS the citation.
#     Pre-PR testing MUST use the FULL gate (no --fast) — flags and rationale: PR-GATE-STANDING below.
#       tools/harvest/oc-gate leshchenko1979/<feature>   |   tools/harvest/oc-gate wait leshchenko1979/<feature>

# 4. open the upstream PR — detailed description; body rules are canonical in
#    the Rules bullet below (fork-issue link at END, `Closes #N` FORBIDDEN).
#    PR TITLE TYPE PREFIX: every upstream
#    AND fork PR title starts with fix: / fix(scope): (bug fix), feat: /
#    feat(scope): (new capability), or chore: (tooling/CI/docs/deps — zero
#    user-visible change). The head-branch slug mirrors the type:
#    leshchenko1979/fix/<slug> | feat/<slug> | chore/<slug> (existing branches
#    untouched).
#    CROSS-REPO --HEAD LAW (Duty-4 P3, v0.4.80): --head is OWNER:BRANCH —
#    `leshchenko1979:<branch>`, literal branch name kept whole. The bare
#    `--head leshchenko1979/<branch>` form fails cross-repo with
#    "No commits between" (2026-09-01, opencrabs/opencrabs#1277 filing).
#    STAGED DRAFT PR MANDATE (owner order 2026-09-16): a multi-part staged wave adds `--draft` so upstream maintainers cannot merge out of order.
gh pr create -R opencrabs/opencrabs --base main --head leshchenko1979:leshchenko1979/<feature> \
  --title "<fix:|feat:|chore:> <concise feature title>" \
  --body "<detailed what/why, implementation notes, green run link, smoke-test evidence. Original issue: https://github.com/leshchenko1979/opencrabs/issues/N (exactly one)>" \
  [--draft]

# 5. close the tracked FORK issue with a pointer comment
gh issue close <issue-n> -R leshchenko1979/opencrabs -c "Implemented in upstream PR opencrabs/opencrabs#<pr-number>"

# 6. remove the worktree — done (dirty-tree gate + journal via oc-wt)
tools/git/oc-wt remove up-<feature>
```

Rules:
- **PR-FREEZE LAW (v0.4.93, owner "go all" on the Adolfo-protocol amendment
  2026-09-07):** an upstream PR is FROZEN the moment it is filed with CI green
  at push. NO re-port, NO force-push, NO head changes, NO body updates — even
  if upstream main moves or conflicts appear. *"Once you push it, you already
  did your job"* (Adolfo, 2026-09-07). Rationale: force-pushing a filed PR
  changes the head under the maintainer; if he already merged locally the merge
  sha no longer matches and auto-close breaks (2026-09-07: #1426/#1427 heads
  mismatched after he merged locally — manual close required). Base-freshness
  (2a) applies PRE-filing only. The ONLY valid re-engagement: maintainer
  explicitly asks for a change — conflict resolution, rebase and fixes-on-top
  after filing are HIS side of the wall: *"Whenever you're the maintainer
  approving changes: merge locally, fix conflicts on top, push, comment what
  you did."* Contributor = push final work once.
- **FINAL-PR STANDARD (v0.4.93):** file only when genuinely final — tests green at push, no known gaps, no planned follow-ups. All iteration happens fork-side BEFORE filing (the fork is the product; an upstream PR is an optional one-way handoff the owner may request, never the destination of the work).
- Fork-only commits means EXACTLY that: no adolfousier sync merges, no other
  feature's commits, no bare CI-config churn unless it IS the feature.
- Cherry-pick conflicts → resolve, re-run the Phase 5 gate (pr-checks), continue. NEVER merge fork
  `main` into the PR branch — upstream gets clean commits only.
- **HARVEST VERIFICATION SWEEP (Duty-4, v0.4.71):** Full 4-leg sweep checklist (symbols, attributes, foreign hunks, patch-ids) lives in §Phase 7 Reference Rules below.
- **BASE-FRESHNESS AT FILING TIME (v0.4.111):** the sweep and every gate run are valid against a NAMED upstream base — record the `adolfousier/main` sha the verification was tested against. A census/gate CLEAN result that does not name its base sha is not a CLEAN receipt.
- The PR body MUST reference THE issue as a FULL FORK URL at the END of the
  description (`Original issue: https://github.com/leshchenko1979/opencrabs/issues/N`
  — EXACTLY one, atomicity rule). `Closes #N` is FORBIDDEN on upstream PR bodies:
  it resolves against adolfousier's issue space, not ours (issues live on the
  fork). WE close the fork issue (step 5) right
  after the PR is up — do not wait for the maintainer merge.
- **NO FORK ISSUE NUMBER ON AN UPSTREAM SURFACE, BARE **OR** QUALIFIED:** owner order, canonical at `fleet-directives.md` §Item 4 (six surfaces, the code-span exemption, THE REFUSAL, authoring-is-the-binding-point). `Issue-Ref: leshchenko1979/opencrabs#N` in the trailer is the ONLY legal place for a fork ticket; a `src/**` comment must stand alone WHEN IT IS WRITTEN, because the maintainer pulls fork code directly.
- **DEEP CORE ADVANCE HEADS-UP GATE:** a PR touching **Deep Core** carries a 1-liner `Core heads-up: <symptom> → proposed fix in <subsystem> (PR #<N>)` as a comment on the upstream PR itself. Scope, paths, executor and venue history: §Deep Core Advance Heads-Up Gate below.
- **ATOMICITY & ZERO BUNDLING — harvest-local procedure only** (the law is `fleet-directives.md §Strict Atomicity & Zero Bundling`; read it there): every harvested commit carries an `Issue-Ref: #N` trailer matching EXACTLY the single issue the PR claims — no commit without one, no PR claiming more than one. Gate with `./tools/harvest/oc-gate <branch>` and the atomicity check BEFORE closing the issue.
- **PR LIFECYCLE:** One PR = one atomic change; a bug found in review is fixed
  FORWARD on the same PR or the PR is closed — no draft limbo. A MERGED PR is
  closed forever: follow-up work = new branch + new PR, NEVER extend a merged
  branch.
- **UPSTREAM CODING & TEST STANDARDS:** owned by `fleet-directives.md §Upstream Coding & Testing Standards` (items 1-8: test isolation, `mod.rs` declarations-only, no `Co-Authored-By`, real tests over mocks, zero warning suppression, `ONTOLOGY.md` sync, no clock-bomb fixtures, cross-boundary unit tests). **Read it there** — the `mod.rs` rule there carries the fork-discipline caveat this copy drops.

- **BUILD TRIGGERS = exactly TWO, no exceptions:** Canonical law lives in `SKILL.md §Hard rules` — the SHIPPER's chain (`oc-ship --from-main <sha>` adopting the landing's push-triggered carrier run), or Alexey's word. **No editor dispatches a build.** CI gate = `oc-gate` on your own branch.
- **PR-BASE-PRE-OPEN (v0.4.71, Duty-4 P6):** an upstream PR head is a harvest
  branch off `adolfousier/main` — NEVER a fork-main-based branch; base +
  atomicity check runs BEFORE the PR opens (a post-open atomicity FALSE
  (fork-divergence commits) means the base was wrong before the PR existed).
- **PR-GATE-STANDING (step 2c):** flags VERBATIM from `ci-lane-impl.yml`
  (the gate body; `pr-checks.yml` is a thin caller) — note the two feature
  selections differ BY DESIGN: clippy is `--all-features`, the nextest verdict
  is `--features <shipped set>`; never copy one onto the other. fmt soft-fail mirrors
  upstream; clippy `--locked --lib --bins --tests --benches --all-features -D
  warnings`; the test verdict is `pr-gates-nextest` (`cargo nextest run --locked
  --cargo-profile ci --no-default-features --features <shipped set>`) plus a
  SEPARATE `cargo test --locked --profile ci --doc` step, because nextest never
  runs doctests. **The `cargo test --locked --profile ci --all-features` leg was
  DELETED 2026-11-20** and nextest promoted to the blocking verdict — green here
  predicts green on adolfo's full gate. Iterate
  by EDITING CODE and re-dispatching pr-checks — NEVER run cargo locally
  (box law); test-placement policy → `editor.md` §Phase 4.
- Pre-flight gate (step 2c) is MANDATORY (v0.4.0): read the fmt STEP outcome,
  not just the run conclusion — soft-fail hides failures from the run.
- **Harvest census pre-flight gate (Cycle 5 / Duty 4, v0.4.143):** before opening an upstream PR or creating a harvest branch, run `tools/harvest/oc-harvest-census check <issue-number-or-slug>`. Refuse to file if rc=1 (finding: already MERGED or IN_FLIGHT upstream, or blocked).
- **Read the ADVISORY drop-list before branching (v0.4.218):** rc=0 `ELIGIBLE` means the target is **unharvested**, NOT that its feature can travel alone — Gate 4 (`#365`) passes when **at least one** derived subject symbol resolves upstream, so an ELIGIBLE unit may still have its whole **substance** inside a fork-only symbol. Read every `ADVISORY: hunk inside fork-only symbol — dropped at packaging (<file> :: <sym>)` line (emitted on the rc=0 path; the ONLY substance-portability signal) and judge whether the dropped symbols are the substance or merely incidental. **If the substance is dropped, the unit is a CHILD of the fork issue that introduced that symbol:** parent-link it (`gh issue edit <child> --parent <parent>`) and do **not** branch until the parent is merged upstream. The v0.4.71 symbol sweep at §Phase 7 Reference Rules is a **POST-branch** check and does **not** substitute for this one.
- `leshchenko1979/<slug>` is the RESERVED PR-head namespace (`leshchenko1979/…`
  branch names stand out in the upstream branch list): branches with that
  prefix are created ONLY in this phase, never developed on, never merged into
  fork `main` — and NOT deleted while their PR is still open (GitHub needs the
  head alive).

- **Checkable Completion Formula — PHASE-SCOPED**: DONE (this phase) = the upstream PR is OPEN with its `gh pr create` output witnessed same-turn + the gate run URL in the body + the tracked fork issue carries the pointer comment + the harvest worktree is removed. The fork finish line is this phase's **TRIGGER**, not its terminal act, and no phase DONE is the lane's terminus (PR SHIPMENT LAW, `SKILL.md`).

## Phase 7b — PR lifecycle (monitor & unblock, v0.4.0)

Every OPEN upstream PR has an owning editor: the Session-Id trailers of its
harvested commits. When a PR is not mergeable, route by BLOCKER CLASS:

| Blocker | Who acts | Action |
|---|---|---|
| fmt/clippy/test failure in THIS feature's files | Owning editor (notified with log evidence via the mechanical post-swap fan-out — `oc-fanout fanout`) | **PR-freeze check first (v0.4.93):** fixes on a FILED PR only when CI failure exists at push time or maintainer asks. Otherwise frozen. If valid: fresh worktree off the PR head → fix → Phase 5 gate (pr-checks) + conflict-quality gate → signed push to the head |
| Merge conflicts with new upstream `main` | **Maintainer (v0.4.93)** | **DO NOT rebase/force-push the filed PR** — PR-freeze law. Conflict resolution on a filed PR is the maintainer's side (he merges locally, fixes on top, pushes, comments). HARVEST action: NONE beyond a factual comment ONLY if the maintainer asks; pre-filing, 2a governs |
| Prerequisite unharvested (feature depends on fork-only changes from another issue) | **HARVEST / Triage (v0.4.174; Harvester RETIRED v0.4.176)** | **Explicit dependency notice permitted (v0.4.174 Dependent Upstream PRs Law)**: Allowed to file PR B while prerequisite PR A is pending, provided PR description states: `Depends on #<PR_A> (do not merge before #<PR_A>)`. Maintainer merges in chronological sequence. Alternatively, automated harvest pipeline holds PR B until PR A merges. |
| PRE-EXISTING upstream red (base fails in files we never touched) | ❌ NO editor pings — our code is innocent | housekeeping-PR candidate: issue filed + ledger-registered first (v0.3.8), Alexey decides |
| Maintainer rejects/closes the PR | Owning editor | REOPEN the linked issues with a pointer comment; record the outcome |

Hard rules: `oc-pr-fault-scope` decides IN-SCOPE vs BASE-FAULT — see §Upstream PR filing — base CI gate pre-claim below. Soft-fail fmt diffs are cosmetic — NEVER ping for fmt alone. Absorption ends the lifecycle: if the maintainer merges/reimplements the feature, the PR story closes with a SHIPPED UPSTREAM notice (Phase 6 item 6), not more fork-side work.
Two same-turn checks (v0.4.5): (1) BEFORE any push to a gated/frozen head branch,
RE-READ live gate state — latest issue comments + HQ notifies — session-start
knowledge structurally cannot know what changed mid-turn. (2) Before preparing ANY follow-up
commit targeting an open PR, check its state via API (`gh pr view <n> --json
state,mergedAt`) — it may have been maintainer-merged under you. **The state gate ALSO spans every port /
cherry-pick round toward a PR head (v0.4.14, proposal P4)**: before investing a
round, fresh `gh pr view <n> --json state` — if MERGED/CLOSED, STOP and report,
do not invest the round.

- **Checkable Completion Formula**: `DONE = PR state checked via API + blockers routed to responsible party (maintainer or owning editor) or closed with note.`

## Phase 7c — Mechanized Harvest Execution (v0.4.136, 2026-09-10; tightened v0.4.146)

Trigger: Operator harvest command (e.g. `/goal harvest ...`) dispatched to the HARVEST lane via `session_notify` `[HARVEST DISPATCH: #N]` wire envelope from Triage.

Contract:
1. **Dedicated Worktree**: Create isolated worktree off `adolfousier/main` tip:
   `tools/git/oc-wt add up-<slug> leshchenko1979/fix/<slug> --create --from adolfousier/main`
2. **Cherry-pick & Pre-Sweep**: Cherry-pick source commits preserving trailers (`-x` / `Issue-Ref`), then verify clean lineage with `tools/harvest/oc-harvest-sweep leshchenko1979/fix/<slug> --base adolfousier/main`.
   - **Atomic Subsystem Bundling & Fix Squashing (Owner Order 2026-09-17, v0.4.200)**: A harvest unit is not a loose series of patch commits — it is a single, cohesive, self-contained atomic commit. Squash all follow-up bugfixes, clippy cleanups, test updates, and dependent child issue commits directly into the coherent parent feature commit before CI gating and filing upstream (`git reset --soft` / `git commit --amend` to consolidate into one clean commit). Maintainer Adolfo squashes multi-commit PRs on upstream `main` anyway.
   - **Dependency & Soak Inheritance:** canonical at `upstream-merge-runbook.md` §Upstream-merge cadence.
   - **Native Sub-Issue / Child Pre-Flight Gate (Issue #188 / v0.4.198)**: A child issue, cleanup, or derivative task (such as deleting a script that exists only on fork or referencing unmerged docs/subsystems) must NEVER be harvested in isolation from its parent subsystem. If the parent subsystem is unharvested or unmerged upstream, refuse harvest staging until the parent lands upstream.
   - **In-Flight Lane Fence — REMOVED (owner ruling 2026-10-02, q46 → option D, q51 → option B).** Harvest eligibility rests on the **PORTABILITY predicate** — the parent / blocker / provenance gates above: does upstream carry the surface the fix repairs? **Re-introduction requires a fresh owner ruling, never a lane's judgment.**
3. **Smoke & Gate Verification (Hard Gate, v0.4.146 / v0.4.149 / v0.4.152)**:
   - **4-Leg Smoke Pass**: Verify full 4-leg smoke pass (Lineage, Identity, CI Gate, Behavioral probe) is recorded with live receipts in `smoke-verdicts.log`. NEVER file an unsmoked PR.
   - **Cross-Boundary Unit Test Standards (v0.4.198)**: canon: `fleet-directives.md` §Upstream Coding & Testing Standards item 8.
   - **Packaging-sha stamps (v0.4.152)**: the row's `sha=` MUST be the packaging tip being filed (the branch head), never an ancestor. A row citing an ancestor does not cover the candidate — append a fresh row after the full gate; never edit the superseded one.
   - **Owner-dependent leg → PARK, don't chase (v0.4.152, owner order 2026-09-12)**: if the remaining behavioral evidence needs the OWNER (visual pass, tap, eye-confirm), it is NOT a blocking gate. Stamp the provable legs, append `PARKED-OWNER-EYE` (owner action + packaging sha), RELEASE the lane, and let the candidate roll to the next owner-present window. Never idle on an owner leg — the owner being away is exactly when this binds. Full law: `editor-smoke.md §Owner-Dependent Smoke Legs — Park, Don't Chase`.
   - **Mandatory Full PR Gate**: push the branch to origin (`leshchenko1979/opencrabs`), then `tools/harvest/oc-gate [wait] leshchenko1979/fix/<slug>` — canon: §Full-Gate Pre-PR Testing Law below.
4. **Ship Execution**: when the gate exits GREEN AND the 4-leg smoke pass is confirmed in `smoke-verdicts.log` (plus the ≥24h post-swap soak for `feat/*` and dependent fix bundles — anchor and inheritance: `upstream-merge-runbook.md` §Upstream-merge cadence), verify the upstream baseline (`git diff origin/main...adolfousier/main`) and file the PR: `gh pr create --repo opencrabs/opencrabs --base main --head leshchenko1979:leshchenko1979/fix/<slug> [--draft]`, citing the gate run ID, quoting the smoke receipt and linking the fork issue. If upstream already resolved it, frame the narrative as extraction / refactor / hardening (`upstream-merge-runbook.md` §Upstream PR Harvest Baseline & Narrative Verification). **A PR number is not FILED until a same-turn `gh pr create` (or `gh pr view <N>`) output names it** — an unwitnessed or guard-flagged claim means UNFILED: re-verify and re-dispatch (§Guard-Flag Escalation Law).
5. **Ack & Cleanup**: Remove harvest worktree, stamp completion in ledger, and notify Triage via `session_notify`.
   - **Checkable Completion Formula — PHASE-SCOPED**: DONE (this phase) = full `oc-gate` GREEN on the branch + the upstream PR is OPEN with its `gh pr create` output witnessed same-turn + the tracked fork issue carries the pointer comment + the harvest worktree is removed. The 4-leg smoke PASS in `smoke-verdicts.log` is this phase's **TRIGGER** (step 4 opens on it), never its terminal act. Same boundary as §Phase 7: this DONE is phase-scoped and never the lane's terminus — the PR SHIPMENT LAW (`SKILL.md`) makes the fork finish line the end of the work, and filing an exception the owner grants for a named group.

## Phase 7 Reference Rules (Harvest Verification & Qualified Fork Refs)

Reference detail behind upstream PR harvesting and surfaces:

- **HARVEST VERIFICATION SWEEP (Duty-4, v0.4.71):** after
  conflict resolution on a harvested branch, BEFORE the first gate dispatch:
  (a) `git diff origin/main...HEAD` symbol sweep — grep the branch diff for
  fork-renamed/fork-only symbols and verify each has a live caller in the
  UPSTREAM tree (a write-side helper whose fork-paired read side lived in a
  renamed caller is a guaranteed clippy dead-code RED);
  (b) fork-side-only attribute sweep — diff fork-main vs PR-tree for
  `#[allow(clippy::…)]`/cfg gates on every function the PR touches, port them
  explicitly (trailer-matched cherry-picks miss attributes that rode a
  trailer-less fork commit);
  (c) foreign-hunk conflicts (a hunk on fork `main` but absent on the target
  base) resolve by DROPPING the foreign side, verified by diffstat delta vs the
  fork-side pick;
  (d) verify a rebase-ported commit by `git patch-id` before cherry-pick —
  post-port shas differ from lane records while content is identical.

- **NO FORK ISSUE NUMBER ON AN UPSTREAM SURFACE, BARE **OR** QUALIFIED (fork [#54](https://github.com/leshchenko1979/opencrabs/issues/54)):**
  a fork issue number must not appear at all on an upstream surface — PR body,
  PR title, issue body, comment, **a source/doc comment in any file the port
  ships (`src/**`, `src/tests/**` included)**, or **the commit subject's `(#N)`
  suffix**. GitHub autolinks a bare `#N` against adolfousier's issue space and
  the tooltip points at an unrelated upstream issue (upstream #29 =
  memory-process question vs fork #29 = compaction signal); where the number is
  absent upstream the ref is simply dead. **The remedy is self-contained prose
  stating the WHY inline** — what the defect WAS, never where we filed it — or
  an UPSTREAM ticket id where a ticket is genuinely needed. **The qualifier
  `leshchenko1979/opencrabs#N` is FORBIDDEN here, not a remedy:** the maintainer
  refused it on 2026-10-19 (*"hardcoding an external personal fork namespace
  into the core source code is an anti-pattern we cannot merge"*) and closed PR
  [#2126](https://github.com/opencrabs/opencrabs/pull/2126) unmerged. Bare `#N`
  stays reserved for UPSTREAM-local references; the exemption is MARKDOWN CODE
  SPANS (backticks) — never a source comment; literal log-line quotes stay
  verbatim. Fork-side surfaces are unaffected (bare `#N` resolves correctly
  there, and the `Issue-Ref:` trailer keeps `leshchenko1979/opencrabs#N` for our
  routing). **AUTHORING IS THE BINDING POINT (owner order 2026-10-19):** the
  maintainer pulls fork code DIRECTLY — measured 2026-10-08 (the whole LFL
  cluster absorbed, `5a71bd3c2`→`8257134ce`) and 2026-10-19
  (`extract_local_files` byte-identical to fork `origin/main`) — so a port
  gate is not the only door to upstream, and a comment in `src/**` must stand
  alone WHEN IT IS WRITTEN. **Measured 2026-10-19 at upstream `f01ef0e03`: 108
  bare fork-only refs across 46 files in `src/**`, over 13 numbers; the earlier
  43 was the five-number subset. STILL PRESENT — the sweep was REFUSED, so
  re-running #2126 would recreate the defect; the corpus needs inline prose.
  112 of our commits in upstream history carry `Issue-Ref` over 59 distinct
  numbers, 50 bare-only.**

### Deep Core Advance Heads-Up Gate (Core vs Integration Rule, Owner Order 2026-09-17)

Maintainer coordination protocol between Alexey (`@leshchenko1979`) and Adolfo (`@adolfodev`):
1. **Scope Classification**:
   - **Deep Core:** Runtime scheduler, context compaction algorithms, provider routing/fallbacks, subagent orchestration, tool execution loop, and **configuration** (loading, profile resolution, write guards, migrations). **The prose scope is OPERATIVE; the path list is a reading aid, never the definition.**
     - **Real paths (v0.4.204; config added 2026-09-19):** runtime scheduler `src/cron/` (`scheduler.rs`, `pipeline.rs`, `trigger.rs`, `send_scope.rs`) · tool execution loop `src/brain/agent/service/tool_loop.rs` · context compaction `src/brain/agent/context.rs` · provider routing/fallbacks `src/brain/provider/` · subagent orchestration `src/brain/tools/subagent/` · **configuration `src/config/`** (`sections.rs`, `profile.rs`, `secrets.rs`, `guard.rs`, `live_home_guard.rs`, `repair.rs`, `registry_client.rs`). Read them as a READING AID, never as the definition — the prose scope above is operative, and treating a path list as exhaustive is the wrong direction of error.
   - **Surface Integrations:** Telegram channel handler, rich cards, MTProto/MCP bridge (`src/channels/telegram/`).
2. **The Advance Heads-Up Protocol** — for any architectural change, behavior shift, or non-trivial fix touching **Deep Core**, post a concise technical 1-liner **as a comment on the upstream PR itself, by the filing lane**, before or simultaneously with opening it:
   > `Core heads-up: <observed symptom/issue> → proposed fix in <subsystem> (PR #<N>)`
   **The FILING LANE posts it** (SKILL.md §Telegram surface law bars an editor from invoking telegram send/edit tools; a GitHub PR comment invokes none), in the same turn it opens the PR. The obligation is on the CHAIN: a lane that has posted the comment has discharged it.
3. **Surface Integrations Autonomy:**
   - Changes to Telegram, rich card rendering, formatting, and local developer tooling remain under our autonomous maintainer authority; they ship directly to upstream PRs with verified 4-leg smoke receipts without requiring advance group chat discussion.

### Dependent Upstream PRs Law (Maintainer Consensus, 2026-09-14; Draft Mandate 2026-09-16)

When PR B depends on PR A (which is not yet merged upstream):
1. **Explicit Dependency Notice Permitted:** It is explicitly allowed to file PR B while PR A is open/pending, provided the PR description clearly states:
   `Depends on #<PR_A> (do not merge before #<PR_A>)`
2. **Staged Upstream Draft PR Mandate (owner order 2026-09-16):** When an upstream PR depends on another in-flight upstream PR or is part of a multi-part staged wave, it MUST be filed with `gh pr create --draft` so upstream maintainers cannot merge out of order before prerequisites land. Once PR A merges upstream, the draft status on PR B is converted to ready for review.
3. **Maintainer Order of Processing:** Upstream maintainer tackles dependent PRs in commit/chronological sequence (PR A merged before PR B).
4. **Deferred Automated Publishing:** alternatively, the automated harvest pipeline may hold PR B until PR A merges — patrol `oc-harvest-dispatch-4h` (§Upstream-merge cadence · HARVEST LAW · NO-HOLD).

### Rejected-upstream — a TYPED state decided by a CONTENT DIFF (v0.4.250, owner order 2026-09-24)

**PR state is not a rejection signal.** Across every upstream PR with `mergedAt == null`, roughly a third (37.5 %) carry content that is **already present on `adolfousier/main`** — the maintainer squashes, re-applies or reimplements, then closes our PR. So a closed-unmerged PR is an **UNKNOWN**, never a rejection.

**The predicate is a content diff, and it has three outcomes.** For each cluster, compare the PR's added lines against `adolfousier/main`:

| Outcome | Meaning | Disposition |
|---|---|---|
| `applied-upstream` | the content is present upstream | nothing owed; record it and stop |
| `absent-upstream` | genuinely not upstream | candidate for rejection, subject to Triage confirmation |
| `unmeasurable` | the diff could not be fetched | **never read as absent** — report it and re-run |

**Rejection is two-stage, and a human confirms.** An upstream PR closed unmerged creates a **candidate**; Triage confirms **rejected** vs **superseded** vs **withdrawn** after reading the maintainer outcome. Never auto-discard on PR state alone — 37.5 % of that population would be wrongly discarded.

**A dependent cluster is never silently dropped.** It leaves the *ready* count and is retained visibly as `blocked-by-rejected-upstream`, carrying exactly one disposition:

- **`exclude`** — the change only makes sense with the rejected behaviour.
- **`salvageable`** — the dependency can be split out or rewritten; the cluster is re-workable without it.
- **`needs-owner-ruling`** — the semantic dependency is unclear, so the owner decides.

**`manual_records` IS this field — extend it, do not add a parallel registry.** `oc-harvest-census` already carries a not-upstreamable marker; the typed status above is the field those records were reaching for.

**REMOVAL IS FORBIDDEN — there is deliberately no verb, flag or procedure that deletes a `manual_records` entry.** These records are load-bearing in the direction that PREVENTS work: deleting one would open the way to filing a PR that is **not owed**.

### Upstream issue filings — report-only (owner 2026-08-28 15:17Z)

**ISSUES NEVER GO UPSTREAM (owner order 2026-10-09).** Upstream `opencrabs/opencrabs` receives PULL REQUESTS ONLY — binary issues go to the FORK `leshchenko1979/opencrabs` ONLY, factory issues to `leshchenko1979/opencrabs-dev-factory`, and a binary issue never goes upstream. Canon: `fleet-directives.md §Fork as the binary issue home`.

Reporting-only ownership is canon elsewhere — `fleet-directives.md §Contributor ownership — defects in others' features/fixes` (owner 2026-10-04), dispatch gate `triage.md §D4 — AUTHORSHIP`: the editor does not fix a filed binary issue, and no lane opens a fix PR for an issue it did not author — the ONLY exception is an owner-ordered **urgent fork-only fix** (`opencrabs/opencrabs#1255` exception, owner 2026-08-28 13:59Z).

### Cross-fork PR inspection — fetch head from the fork remote (Duty-4 proposal, owner-approved 2026-09-06)

Inspecting a cross-fork PR (`gh pr view N -R upstream`): fetch the head branch
from the FORK remote (`git fetch origin <head>`), never from upstream — a
fork-namespaced head does not exist there (2026-09-05 #1392 404 incident).

## Full-Gate Pre-PR Testing Law (v0.4.149, owner order 2026-09-12) [LANE]

- **Full CI Suite Mandatory for Upstream PRs**: The `--fast` flag (`fast=true`, lint/clippy only) is strictly permitted for internal Daytime Split-Gate merging (`oc-ship`), but is **STRICTLY PROHIBITED** for final pre-PR verification.
- **Full Gate Verification**: Before opening any upstream PR (`harvest.md` Phase 7 / 7c), the HARVEST lane MUST run the full test suite (`cargo nextest run --cargo-profile ci` + `cargo test --doc` + fmt + clippy — the `cargo test --all-features` leg was DELETED 2026-11-20) via `oc-gate` full gate:
  ```bash
  # Single-invocation blocking full gate:
  tools/harvest/oc-gate wait leshchenko1979/fix/<slug>

  # Standard full gate dispatch:
  tools/harvest/oc-gate leshchenko1979/fix/<slug>
  ```
- **PR Citation**: The resulting GREEN run URL from the full CI run MUST be cited in the upstream PR body alongside the behavioral smoke test evidence.


## Upstream PR filing — base CI gate pre-claim (Duty-4 proposal, theme-1 lane, owner-approved 2026-09-06) [LANE]

Before filing an upstream PR, read base-main CI gate state with the owning
tool rather than polling by hand (lens J / F28): `tools/harvest/oc-pr-fault-scope
<pr#> --run <id>` returns **IN-SCOPE** (the PR owns the failure) or
**BASE-FAULT** (zero intersection — do NOT chase), and `tools/harvest/oc-harvest-sweep`
runs the mechanical pre-gate legs. Pre-claim any OWNERLESS red files by
carrying a sweep commit in the PR itself (Session-Id-only trailer, no
Issue-Ref). Do NOT rely on sequencing comments or separate base-repair PRs landing first — they do not protect merge order.

