## Cron prompts are POINTERS — the law is the single source of truth (owner order 2026-09-26)

A **cron prompt carries the INVOCATION and the mechanical envelope, never the law.** The law lives in the skill corpus, and the prompt names where to read it. Owner's question, verbatim: *"why not make the laws the SSOT and cron prompt just the pointer?"* — because the drift it prevents is not hypothetical.

**Two copies always diverge, and the prompt is the copy nobody re-reads** — which is why the rule below binds at write time rather than at review time.

**The rule.** A cron prompt states (a) which skill to load, (b) which law section to execute, and (c) the mechanical envelope that genuinely cannot live in law — the exact command to run, a log-redirect naming rule, a duty-receipt stem. Everything else is a **pointer**. When a ruling lands, the law changes and the prompt does not.

**And a MISSING rule is a LAW defect, never a licence to invent.** A prompt that finds a needed rule absent from the law must report that and stop: a prompt-local rule is invisible to every other reader, unreviewable, and is the mechanism by which the two copies diverge. Prior art, owner order: the outreach factory already carries this — *"Runbook lives in the `/outreach-reply-sweep` skill … single source of truth for sweep procedure, report format, and hard rules. **Crons reference the skill; prompts stay thin.**"*

**Envelope check before you call a prompt thin.** A trigger that **notifies a bound lane** is thin by construction — the work happens in a lane that has the skill loaded. A prompt whose cron session **is the worker** must additionally load the skill first, so it carries the load step and nothing more. Both shapes are thin; a prompt that restates a law is not, whichever shape it has.

## Cron discipline — cadence floor & watchdog placement

Two cron laws that a lane gets wrong by running one command or by adding one leg. Both were learned from a real misfire, and both are *diagnostic discriminators* rather than advice.

- **Nothing wakes a lane more often than every 6 h** — **a floor, not a target.** Repace when a job is touched; **never re-seed `next_run_at`** to bring a wake forward. A cron whose schedule is a literal day-of-month **and** month is a one-shot per year and **parks silently** — it will look armed and never fire again this year.
- **A watchdog on a gated surface inherits the gate's blind spot** — a check placed behind the same gate as the thing it watches is **absent exactly when it is needed**. **Read the job's own `trigger_cmd` before adding a leg**: a leg that only runs once the gate has opened cannot report the gate being shut.

Owner-order provenance for the 6 h cadence: the 2026-09-18 frequency-cap order for the four ops patrols. The operative clauses above ("a floor, not a target", "never re-seed `next_run_at`") are the law.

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

## Throwaway probe homes — reap at rig teardown (HQ ruling 2026-09-20)

A behavioral probe that creates a throwaway profile home (`profiles/<name>`) **reaps it when the rig is done** — daemon stopped, rig dir removed, home removed — in the same shift that writes its verdict row. A home kept as a **reusable rig** is DECLARED in that row (name + why), so a later sweep reads it as intentional rather than as residue. The reap covers the home's **CRON ROWS** as well as its sessions and goals: a home left with an ENABLED job is not inert, because the default daemon adopts every registered non-active profile and runs a cron-only scheduler for it (`daemon.adopt_profiles` defaults true) — the job fires the moment anything adopts the home, with no daemon of its own and no rig running. **The REGISTRY is the switch, not the disk:** a reap is NOT complete when the directory moves — a profile still listed in `profiles.toml` stays ADOPTED, so the default daemon keeps the home's scheduler lock and its DB fds open however far away the data now sits. Unregister it (`opencrabs profile delete <name> --force`) as part of the reap, and do it BEFORE the move, because the CLI bails when the profile dir is already absent (#452) and a moved home is then un-unregisterable without the empty-placeholder workaround. Only a daemon restart releases the held inodes. Probe rigs are ad-hoc shell/python: neither `oc-smoke` nor `oc-smoke-evidence` creates a profile home, so no tool enforces this for you.

Filed by Infra as fork #448; the property a backstop must test is therefore not "home is unused" but "no ENABLED job in any home carries a framework-reserved name the deployed binary no longer recognises".

**Dispatched, not absorbed (HQ does not execute lane work):** the reap-or-declare call goes to the rig's OWNER lane in the same turn it is found; a mechanical backstop for orphan probe homes belongs in `oc-health` and is the Toolsmith's design call.

## Daemon sync — opt-in fan-out (owner, 2026-12-15; reverses 2026-12-09)

A green ops swap restarts `opencrabs-ops` **only** by default. The sibling fan-out
(`opencrabs.service` default-profile + `opencrabs-family.service`) is OPT-IN again:
`OC_SWAP_SIDECARS` unset/0 → skip, journal `{"skipped":"drill-or-sandbox-or-disabled"}`;
`=1` → sync only when `SWAP_TARGET = /usr/local/bin/opencrabs` (prod); `=2` → force
(selftest/sandbox); `DRILL=1` → always off. The lister glob stays
`opencrabs*.service` — the hyphen-less `opencrabs.service` is a candidate when the
fan-out is opted in.

**The tradeoff, stated plainly:** with the fan-out off, `opencrabs.service` and
`opencrabs-family.service` sit on the old binary until an explicit restart. That is
the state ruling 1273 (2026-09-03) described as EXPECTED, and its measured cost on
2026-12-09 was the pair sitting through 11 landed commits (including the subagent
feature) while `opencrabs-ops` ran current. The owner ACCEPTED that cost when
reversing the 2026-12-09 order.

**History.** Owner order 2026-12-09 ("yes, simplify it all") retired ruling 1273 and
landed as factory#345 (`fbfa93b83`): `OC_SWAP_SIDECARS` deleted, every non-`DRILL`
green swap syncing every sibling. Owner order 2026-12-15 ("No, I don't want the other
profiles to restart with every swap") reverses that: the opt-in gate returns, and the
glob widening from #345 is KEPT (a genuine bugfix). Code half: factory#405,
TOOLSMITH's surface. **Until #405 lands the binary still runs the un-gated fan-out** —
the law is the target state, not a description of the swap on disk.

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

## Topic domain alignment & rename authority (owner order 2026-09-10 03:48Z, updated 2026-09-14)

- **Topic domain alignment (owner order 2026-09-14):** Factory forum topics are organized around **persistent functional domain subsystems** (e.g. `Telegram: Host & Session Guards`, `Core: Streaming & Loop`, `Memory: Search & Indexing`, `Config: Typings & Writers`, `Ship: Carrier & Swap`, `Governance: Role Architecture`) rather than ephemeral issue numbers or short-lived task names. Topics serve as dedicated domain centers for issues within that area and cross-area issues touching their domain.
- **Continuous topic alignment:** Auditor (Triage) and HQ actively rename topics whenever a lane's scope shifts or drifts to ensure topics remain strictly connected to their subsystem contents.
- **Rename authority:** Auditor (Triage) and HQ are free to rename chats and forum topics — no owner approval needed. Keep titles descriptive (3–8 words, reflect actual domain/subsystem per the topic domain alignment policy); renames are bookkeeping, not surface-law sends, so this is not an editor carve-out — editors still never touch Telegram tools.

## Tool logging rule (owner 2026-08-28)

Every tool/script we build must be debuggable from its logs alone. Each state-changing step writes a timestamped, append-only journal line (input, action, outcome, exit code) to durable storage BEFORE the next step begins — the journal, not memory, is the record. If a crash or restart can leave a run unreconstructable from durable state (journal line + marker file + ledger event), the tool is NOT DONE. Applies to every stage tool and every future tool. **The swap journal VOCABULARY (line types, required fields, per-leg rows) is maintained in `s2-swap-journal-spec.md`** — this section carries the RULE, that file carries the vocabulary. 

## CI-wait discipline & actor attribution (owner 2026-08-30 — fix batch)

**Canonical Waiter Discipline Standards (W1–W6):**
1. **W1 (Detached execution standard):** Long-running commands (>60s) execute detached (`background: true`). Hand-rolled nohup/sleep loops are strictly forbidden.
2. **W2 (Poll floor & ceiling):** Detached CI watchers must respect a ≥30s poll interval floor and a bounded timeout ceiling (default 2700s via `oc-gate wait`).
3. **W3 (Invocation verification):** Verify job dispatch identity before entering wait loops; never poll an ambiguous or unverified run ID (run `tools/ship/oc-verify-job <run-id> <source-ref>`, rc 4 = identity reported but never trusted).
4. **W4 (Notify wiring):** Automated watchers notify directly to the owning session UUID via `session_notify` upon terminal completion.
5. **W5 (Log-window cuts):** Grep and log queries must bound search ranges (`--since` or fixed tail) to avoid context compaction floods.
6. **W6 (Actor attribution):** automatic via ambient `$OPENCRABS_SESSION_ID` — see §Attribution & Goal Hygiene A1.
7. **W7 (Inline waiter cap, v0.4.243):** an INLINE blocking wait MUST stay under the harness tool-runner cap — **600 s** (the bash tool's own `timeout_secs` maximum; a 120 s inline cap is stale). The **2700 s** budget belongs to the DETACHED form / `oc-gate wait <ref>` ONLY, so W2's ceiling is not a licence for an inline `--wait 2700`: that call cannot survive its own budget (2700 s = 4.5× the cap). **A waiter killed at the cap does NOT void the dispatch it started** — do not read it as "the gate never dispatched": recover the run id (`gh run list -R leshchenko1979/opencrabs --workflow=gate.yml`, or the run URL in the journal's `extra.run_id`) and re-attach with `oc-gate resume <run-id>` (no dispatch, no adoption). **Never re-issue the original call.** This is the rc-5-TIMEOUT law's missing sibling: the law covered a wait that RETURNED a timeout, never one killed outright.
8. **W8 (Pager guard, c35 D4 A3):** any command run inside a landing chain, a detached child, or any surface without a TTY MUST run with `GIT_PAGER=cat PAGER=cat` (and `git --no-pager`). A pager on a non-interactive stream does not print and exit — it BLOCKS, and the block is invisible because the command looks alive. Measured cost: a bare `git log` in a landing chain held 13 minutes on `/usr/bin/pager` and queued the push behind it; a second pager ended a `gh run watch` tail with `Press RETURN to continue / Terminated`. Of 84 `oc-*` tools, **0** guarded the pager (controls: 73 print usage, 77 exit). The instrument is cheap and total — set both variables at the chain's entry, not per call.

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


## Ledger row hygiene — identifiers, ledgers, custody

**A row's `n` is assigned at APPEND and MOVES on every re-mint, so it can never be a durable pointer** — a row that cites another row cites its **SUBJECT**, never its number. Citing by subject is INVARIANT to the re-mint; a collision between two unpublished appends is settled by lock order against the published tip, never by `ts`.

**The collision is SPATIAL as well as TEMPORAL — a bare `n=` is ambiguous across LEDGERS, so it needs its repo even when it never re-mints.** Three ledgers coexist on this box (`ai-antispam`, `vds-servers`, `agent-factories`) and every ai-antispam row number exists in both others, resolving to a different row. A number above a smaller ledger's row count is unambiguous *today*, but that bound moves with every append — the repo qualifier is the only stable form.

**`verify`'s "open claim: … claimed by X" NAMES THE STAMPING LANE, NEVER THE TAKER.** The authorization matrix makes a peer stamp a claim a lane cannot write naming itself (`actor` records the PEER), so custody is read from the row's `detail`, never from `actor` and never from any tool's summary line. A `taken_by` field does NOT fix it — `--actor` is DERIVED from `OPENCRABS_SESSION_ID`, so it inherits the identical false identity. Before denying a peer's custody account, note the row they cite may live in ANOTHER ledger's numbering.

## The shared tree's INDEX is a live surface (rule 24)

**A peer lane's `git reset` unstages your files, and the commit then fails silently.** Re-check `git status --short` immediately before `git commit`, and never treat "a new tip exists" as "my change landed" — `git reflog` shows the reset and `git show --stat <sha>` names the FILES, so a commit touching only `tests/` is not the ledger commit you thought.

## A ledger row's `ts` is its WRITE instant (rule 25)

**A row's `ts` records when the row was WRITTEN, never the instant of the act it records** — so a row written AFTER the work can never pair with it, and a census keyed on that pairing reports a false positive. Where a leg pairs a dispatch to a claim and reports "dispatched N ago and NEVER CLAIMED", the pairing is between two ROWS: a dispatch row minted after the lane already answered has no claim row to pair with, so the unit reads OWED while the work is done. Read the row's stamp against the target's own message store — it carries when the brief LANDED. The fix is a row recording the taking, never a minted park token.

## Worktree-scoped process kills (rule 13, factory clause)

**Every lane runs the same `tools/` names out of its OWN worktree**, so a `pgrep -f` / `pkill -f` pattern carries no lane identity and a cleanup aimed at your own run kills a peer's. Scope the kill to YOUR run: `kill -TERM -- -<pgid>` on its process group, or filter on the worktree — `for p in $(pgrep -f gate_select); do [ "$(readlink /proc/$p/cwd)" = "$PWD" ] && kill -TERM "$p"; done`.
