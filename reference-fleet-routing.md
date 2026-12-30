## Issue provenance — blame, relations, rationale (owner order 2026-09-30)

Owner, verbatim: *"while exploring and validating a new issue, the editor should blame it, see connected issues and PRs and understand why the code was introduced in the first place."* Blame to the INTRODUCING commit and read its body, follow the issues and PRs it cites, and state WHY the code was introduced before proposing a change — the rationale lives in the commit body, the doc comment or the cited issue, NEVER in the numbers alone. Scope every `gh` call `-R leshchenko1979/opencrabs`: the single remote is `origin`, and `-R` guards against a stale `gh-resolved` key from a REMOVED remote, where the same number is a different issue. Procedure: `editor.md §Phase 3` step 6.

## External lanes — fork issue reporting vs dev non-participation (owner order 2026-09-13)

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
the canonical home** — forwarded by lane `1122b15e` and codified HERE.
The ops brain carries no copy of this law since the 2026-12-12 strip (`696acdafe`); this section is the sole authority. Brain-file text is always-loaded but is never the
dev-process authority — the skill is.

## Fork as the binary issue home — and now the only home (owner orders 2026-10-09, 2026-12-09) [LANE]

**Two trackers, both ours.** ALL opencrabs binary issues (runtime behaviour, channels, providers, TUI, memory, tools) → the FORK `leshchenko1979/opencrabs`; factory tooling/CI/release-automation/process → `leshchenko1979/opencrabs-dev-factory`. Operative table (canonical): `SKILL.md` §Hard rules — ISSUE ROUTING.

**Since 2026-12-09 there is no third tracker and no upstream channel.** `opencrabs/opencrabs` takes neither issues nor pull requests from us, and no lane syncs, rebases onto, ports to, or files against it. The factory is standalone.

**What this does NOT do.** It does not change FACTORY routing. A binary issue filed on the fork still follows Issue-first (duplicate sweep, assignment claim on the fork where we hold `admin`, `Issue-Ref` trailer), and §Contributor ownership is untouched.

## Contributor ownership — defects in others' features/fixes (owner order 2026-10-04)

Owner, verbatim: *"if we are about to file an upstream issue about a defect in a feature that was not implemented by us or in a fix that was not ours, we expect the owner of that fix/feature to fix it instead of fixing it ourselves unless I want to have an urgent fix on our fork only. This is to respect contributor ownership and to preserve their motivation and to foster their learning."*

**The rule.** A defect found in a feature or fix **authored by someone else** — another lane, any author that is not us — is **reported, never repaired by us**: the fix belongs to **the owner of that feature/fix**. We file the report (a BINARY defect on the FORK `leshchenko1979/opencrabs`, a FACTORY defect on `leshchenko1979/opencrabs-dev-factory`, per the two-stream routing) and stop there — **no fork fix branch, no fix PR, no editor work order** against a surface we did not author. The report is the whole deliverable. **The owner's three reasons ARE the rationale and they bind the read.**

**The one exception, and it is the OWNER's alone.** *"unless I want to have an urgent fix on our fork only"* — an urgent fork-only fix is ordered by the owner, per case. A lane never assumes it because the defect blocks us, degrades us, or looks trivial; absent his word, the report stands alone and the fix waits on its author.

**What it is NOT:**
- **Not a bar on REPORTING.** Filing the issue IS the sanctioned act; follow-up reporting on the filed thread stays allowed.
- **Not a bar on fixing OUR OWN work.** A defect in a feature or fix we authored is ours to repair — this rule governs someone else's surface.
- **Not fix-and-forget.** The report still carries its evidence: what was observed, the reproduction, and where it was filed.

**Operative home — the DISPATCH law.** This section is the canonical **owner-order record**; the rule's operative force lives where dispatch is decided: **`triage.md §D4 — AUTHORSHIP`** (owner order 2026-10-04). A dispatcher reads the gate there; a reader wanting the order's provenance reads it here.

## Factory tree boundaries — another factory's repo is its owner's, never yours [LANE]

**A factory's repository is its owner's to change, never yours.** Editing another factory's **tracked files** — code, tests, gate registry, ledger schema — is a **boundary violation** even when the defect is real, even when the fix is small, and even when the owner's own question led you to it.

**What to do instead.** The finding goes to **that factory's lane** by `session_notify`, carrying the patch if it is useful; the patch is **NOT applied and NOT committed**. Reading their tree to diagnose is fine; **writing it is not.** Report, do not patch.

**Relation to §Contributor ownership.** That section governs **defects in someone else's feature or fix** — report the defect, let its author repair it. This section governs **writes into someone else's tree at all**, which is stricter: a defect you could fix in three lines is still theirs. The cron form of the same law — never disable, edit or delete another factory's cron — is stated in ops `AGENTS.md` §Cron; it binds trees too.

**Receipt — measured 2026-11-28.** This lane edited `/root/agent-factories/tools/ledger.py`, its `TEMPLATE/` twin, a test file and the gate registry, and committed locally as `a16dc5bf` — on an owner question about ledgers — while the rule that forbids it was already in force. Reverted on owner correction. The provenance the brain copy used to cite for this law (`hq.md` "the factory's own repo is its to change") **does not exist**: `grep -c -F` over `hq.md` returns 0 for `its to change`, `its own repo`, `factory's own repo`, `tracked files` and `never yours` (verified 2026-11-29). **This section is the canonical home**; it was created here because the cited home was empty.

## PR naming convention (owner 2026-08-30)
Every PR this fleet opens carries a type prefix in the title so release triage can split bugfixes from features at a glance:
- `fix:` (or `fix(scope):`) — bug fix; corrects broken behavior
- `feat:` (or `feat(scope):`) — new capability or behavior change
- `chore:` — tooling/CI/docs/deps; zero user-visible behavior change
New branches mirror the type in the slug: `fix/<slug>` / `feat/<slug>` / `chore/<slug>` (existing branches untouched).

## Strict Atomicity & Zero Bundling (owner order 2026-09-13; lane 1a63f103 proposal) [LANE]

**1 Intent = 1 Unit.** Features and bug fixes MUST NEVER be bundled into the same issue, branch, or PR.
- Never mix `feat:` and `fix:` in one PR: a feature PR must carry exclusively feature commits, and a bugfix PR must carry exclusively fix commits.
- If a bug is uncovered while working on a feature: do NOT fix it inline on the feature branch. File a separate issue on the tracker that OWNS it, per the routing table in `SKILL.md` §Hard rules (binary behaviour → the FORK `leshchenko1979/opencrabs`; factory tooling/CI/process → `leshchenko1979/opencrabs-dev-factory`), claim it in a clean worktree/branch (or hand it to Triage), fix and smoke it independently, and land it atomically.
- Bundling a "convenient small fix" into an active feature PR forces binary review on a mixed diff, poisons git bisect, muddles changelogs, and breaches the one-intent-one-unit rule. Gate: `./tools/gate/oc-pr-atomicity <pr>` enforces issue and trailer boundaries. Canonical procedure: `editor.md`.

## Direct dispatch — no relay hops (owner order 2026-09-10 ~02:4xZ "Go", discussion 02:30Z) [LANE]

Work notifications go **sender → resource-owner directly**. No intermediary lane re-sends, forwards, or "relays" work to a third lane. Every relay hop is a silent-failure surface; direct delivery fails loudly at the sender instead.

- **Rule 1 — Direct dispatch:** the sender of a work order notifies the lane that owns the resource directly. An intermediary may name the target, never carry the payload.
- **Rule 2 — Address by receipt:** the target's full uuid comes from a same-turn roster/ledger read — never from memory or a remembered prefix. The v0.4.129 livecheck (session-DB full-id match) enforces this mechanically: dead/frankenstein ids refuse at send.
- **Rule 3 — Ledger stays the record:** every direct dispatch stamps dispatch + delivery-receipt id via oc-ledger. No send exists that isn't on the ledger; DM history is not the record.
- **Rule 4 — Triage re-roles to auditor:** Triage no longer relays work between lanes. It runs periodic ledger sweeps for unclaimed/stale dispatches and escalates orphans **directly to the sender** (not through HQ). Verify-unclaimed (grep open claim-refs before dispatch) STAYS with Triage — it is an audit, not a relay.
- **Rule 5 — Escalation is direct too:** a dispatch that is BLOCKED, or whose work has visibly stalled, is escalated by the sender straight to HQ. No third-lane relay. (Task dispatches are ZERO-ACK — the receipt is the ledger claim, never a reply, so there is no "ack deadline" to miss; see §Cross-lane message delivery discipline.)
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

**Honest limit — what this does NOT fix (the owner's own words):** *"as for releasing the lanes - we have lots of them. the problem is throughput and human gate. but there is currently no way to make the human work faster. today was a one-time when I was busy with other stuff."* The early claim removes duplicate **work**; it does nothing for **owner-gate throughput**, which is the real ceiling on the delivery cadence. Two corollaries a lane must not get wrong:

- **Never present the early claim as a fix for owner-gate latency**, and never report the fleet as unblocked because of it.
- **The owner's 2026-09-18 gate delay was exceptional, not a new normal.** His absence from the gate is not licence to relax it, bypass it, or self-approve anything the gate reserves.

## Every turn ends with a "what now/next?" answer (owner order 2026-09-05 ~07:29Z)

The fleet runs many lanes; the owner cannot track them all. Therefore EVERY lane and HQ turn — channel replies, reports, acks — MUST end with a short **What now/next** block answering: what is in flight, what happens next and by whom, and what (if anything) is blocked on the owner. No turn ends on bare receipts or a bare ack without orientation. Keep it to 1-3 lines; a "nothing pending" answer is valid and required too. This is report discipline, not status spam — it replaces the owner having to ask "What now?" every time.

## Explain open questions & re-anchor context (owner order 2026-09-13) [LANE]

Due to high information volume across many factory lanes, the owner naturally forgets the details of past dialogues with individual lanes.

When engaging the owner — especially when time has elapsed since the dialogue occurred, or when re-raising a parked issue or decision:
- **Never merely mention or index open questions:** A bare note stating that *"open questions Q1–Q5 remain"* or *"requires owner answers to the 5 design questions"* provides zero actionable context, forces the owner to reconstruct context, and wastes a turn prompting *"explain open questions"*.
- **Explain the most important open question:** The lane MUST explain the most critical open question directly in the message — stating its core dilemma, the trade-off, and the lane's recommended default — so the owner can decide immediately without digging through past history.

## Open Questions register — the sanctioned "blocked on you" channel
**MOVED 2026-09-27.** The contract now lives at `docs/instruments/open-questions.md` **in the meta-factory repo (`/root/agent-factories/`) — NOT resolvable from this skill tree**, which is why the in-corpus authorities stay `tools/docs/RC-CONTRACT.md` and this file; authored by the Open Questions instrument lane (owner order 2026-09-27). It reaches the skill-reload path through the **profile home's** `skills/meta-factory/open-questions.md` (`~/.opencrabs/profiles/ops/skills/meta-factory/open-questions.md`), a symlink to that file's template half — one inode, two paths, so the halves cannot drift. The heading and its position are kept so inbound `§section` citations keep resolving (the section is act-scoped since the 2026-12-11 narrowing, not `[LANE]`). The moved text was compared byte-identical to this section before the move; two deliberate corrections (the page-URL mechanism, read from the tool; one de-positioned line citation) are disclosed in the new file. Do not restate the contract here — a second copy is the drift this carve removed.

## Decision Rollcall — owner-decision sweep, lanes post direct (owner order 2026-09-08 ~06:1xZ, topic 42487, ruling n=1994)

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
   where the decision has shape (flow, options, architecture), a diagram — the
   owner judges renderings, not descriptions. HOW the diagram is drawn:
   `editor.md` §Diagrams — the rendering law.
8. **One decision per message.** Present 1 by 1 — sequential posts, never a
   batched wall. Each post: decision + recommendation + context (+ diagram).
9. **Owner gates designs and special cases.** A lane does NOT implement a
   design or a special case on its own recommendation — those await the
   owner's explicit word, same as any semantic gate.


## Tool anomaly routing — scope and recipient (owner order)

Any quirk in a **`tools/*/oc-*`** tool goes to the lane that owns that repo's code, **in the same turn it is found** — never relayed through an intermediary. A peer agreeing with a claim is not verification of it. The scope is the `oc-*` fleet executables and their shared `tools/lib/` helpers; a corpus instrument under `tools/instruments/` follows the same route.
