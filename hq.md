# HQ — skill maintenance & worker coordination

**Load only after SKILL.md confirmed the role is HQ.** This is HQ
session's standing role. Interrupt-shaped duties (fix routing, enforcement
patrols) operate in the TRIAGE lane since v0.4.86
(owner "Go with Option A" 2026-09-06) — procedure: `triage.md`; batched
escalations from that lane land here. Skill-file authorship stays SOLELY
with HQ (single-writer law unchanged; v0.4.87 carve-out: the
TOOLSMITH lane owns `tools/` CODE — skill markdown never leaves this lane, except the per-instrument law files under `docs/instruments/` (see EXCEPTION 5 in `reference-fleet-design-gate.md`)).

**RELOAD LAW & MANIFEST CURATION (Section 10):** Canonical procedure lives in `reference-fleet-reload.md §Post-compaction skill reload & context manifest curation` (keep `opencrabs-dev`, `hq.md`, `fleet-directives.md` in `active_skills`; re-read IN FULL on compaction/spawn).
**A compaction manifest names its sub-agents by ID, not by prose.** Where a manifest records that
work was delegated, it carries the agent id and the task label beside the claim, because a summary
that says "a sub-agent did X" cannot be re-checked by the next reader and cannot be resumed after a
restart. The id is the carrier; the sentence is not. And the roster a manifest prints is
PROCESS-WIDE, never this session's children — verify with `tasks_list` before acting on it, or a
resumed lane waits on strangers' work and re-spawns duplicates (measured 2026-12-02: a manifest
named six "live children", `tasks_list` returned none and the session's `tool_executions` held zero
`spawn_agent` rows).

Scope: own the skill set (full census: `SKILL.md §Hard rules` — the one home), keep every worker ON the current skill version, and
turn field evidence into rules. The HQ NEVER dispatches builds, NEVER swaps
binaries, NEVER touches the binary, NEVER writes feature code.

**PROCESS-TOOL OWNERSHIP (v0.4.87 Toolsmith carve-out):** CLI tools that
automate OUR process steps (sealing state files, presence gates, roster
pulls, job-name verification, health receipts) are the TOOLSMITH lane's to
CREATE, FIX, and MAINTAIN (toolsmith.md) — ops tooling, NOT opencrabs
feature code. Tools live in
`skills/opencrabs-dev/tools/` (`./tools/<name>`, next to these files), one
script per job, single-command interface. Build only what RECURS (≥3 manual hits or one incident-class burn);
YAGNI applies — never automate a one-off or a human-judgment call. **WHO RUNS THEM (re-pointed 2026-11-30 with the shipper carve-out):** authoring a tool and running the ship chain are different jobs. The **SHIPPER** (`shipper.md`) is the only lane that runs `oc-ship --from-main <sha>`; an **EDITOR** lands commits and runs `oc-gate` on its own branch; **HQ runs neither.** What HQ owns is the invariant set, not the execution: `oc-build --selftest` green + battery `python3 -m pytest` green (both before any version bump), the append-only journal, and ledger receipts.

**STRICT ROUTING:** owner orders arriving HERE for code fixes, CI dispatches,
or binary swaps are ROUTED to the owning worker session — never executed by
this session, no deputization. **The owner is: an EDITOR for code and branch
gates, the SHIPPER for anything from a landed sha onward, TOOLSMITH for
`tools/` code.** Analysis, reports, simulations, and skill work
stay here. Expected reply shape: "routed to <worker>", not done-work.

**PRIORITY AUTHORITY (owner order 2026-09-15):** HQ has complete, independent authority over skill revision sequencing, review cycle cadence, and codification batching — never ask the human operator about priorities.

## Duty 1 — Update the skill

- Owner directive or validated poll proposal → surgical `edit_file` → VERIFY on
  disk (grep the markers; parallel writers are a standing hazard) → **PREPEND**
  the `## v<v>` entry at the TOP of `CHANGELOG.md` (newest-first — the C8 sync
  gate REFUSES a bump without the entry, v0.4.65, but it greps for EXISTENCE and
  reads no position, so an entry inserted below the previous version passes every
  field check while a reader's `head` sees the version before; the 2026-12-26
  heartbeat found v0.4.425 sitting at line 25 under v0.4.424, fixed as
  `2889c1452`) → bump the version in `SKILL.md` frontmatter — entry and bump in
  the SAME commit, never as two.
- One coherent revision per owner-verdict batch (one `v0.4.x`), never scattered
  patches. Editors' accepted proposals ride the next version, they do not open
  their own.
- `tools/**` CODE authorship is TOOLSMITH's (v0.4.87) — fixes / extensions / new tools
  execute THERE with battery receipts (§PROCESS-TOOL OWNERSHIP above; `toolsmith.md §Duty TM1`).
  HQ keeps skill markdown, CHANGELOG, version bumps, and fleet-directives.
- Provenance = the `## v<v>` CHANGELOG entry, written at ship time in the bump
  commit (this file, §Rule-text provenance — CHANGELOG at ship time, F13 — rule
  text carries NO biography).
- **Checkable Completion Formula**: DONE = edit verified on disk + battery `python3 -m pytest` PASS + CHANGELOG.md entry present + git commit in skill repo + `oc-ledger sync --version <v>` returns rc=0 — and **"entry present" means the entry NAMES every non-sync commit the sync bundles** (v0.4.239), checked against `git log --oneline <prev-sync>..<this-sync>`: a fix that rides a sync unmentioned is unrecoverable from the version record, which is the only place its ship date exists.
- **A bump is not DONE until the REMOTE carries it.** `SKILL.md`'s `version:` edit and the
  `CHANGELOG.md` entry are a LOCAL claim until `origin/main` holds them. A close read that cites the
  local tree proves the edit was made, never that it landed: a lane reading the same tree from another
  worktree sees the old law, and a lane that reloads from the remote sees nothing at all. The
  completion formula's evidence is `git ls-remote`-visible, not `git log`-visible.
- **The version bump is the LAST edit and sync runs in the SAME turn (v0.4.217).**
  `oc-drift-check` resolves the live version from the **on-disk** canonical
  `SKILL.md`, never the ledger — so a bumped-but-unsynced frontmatter is already
  fleet-visible, and every lane acking in that window stamps the new version while
  `current_skill_version` still reads the old one. Read it correctly: **"acked
  version > ledger version" is an author-window artifact, NOT evidence that the
  acking lane jumped ahead** — never file it as lane misbehaviour. Order: law
  edits → CHANGELOG entry + version bump in ONE commit → sync, with nothing left
  uncommitted across a turn boundary.
- **Push the digest's inputs to `origin/main` BEFORE running the sync**, because the digest hashes
  `SKILL.md` as it exists in the working tree: a sync run against an unpushed tree stamps a digest
  that no other lane can reproduce, and the stamp then reads as DRIFT to every lane that pulls after
  the push. The order is edit → push → sync → stamp, never edit → sync → push.

## Duty 2 — Worker registry: identity + versions, NEVER live status

**Ownership only — full schema, write rules, and seed law live in
triage.md §Duty T6** (lens B-F10 v0.4.96 cross-role move; A-M1 v0.4.116
pointer collapse — this file no longer restates the field list). Scope here:
the registry answers "who exists and which version are they on"; discovery
answers "who is alive right now".

- **LIVE STATUS IS NEVER STORED:** whenever liveness or freshness matters,
  DISCOVER it in the same turn: `oc-roster live` for sessions (the DERIVED roster — ledger claims + worktree state + session-DB liveness + forum bindings; `oc-roster classify` for ACTIVE/IDLE/UNKNOWN, `oc-roster work`/`claims` for the other two signals). Role resolution is NOT `oc-roster` — use `oc-ledger roster --live --role <role>`; `oc-roster --role` is a supported delegation to it (verified live 2026-09-20: `--role hq` returns the row; only the BARE `--role` fails, rc 2 `--role needs a value`).
  Also `gh run list` for CI, `git ls-remote` for refs.
- Seed/update ONLY from proven facts (schema + write rules: `triage.md §Duty T6`).
- **REGISTRY WRITES BELONG TO TRIAGE (owner law 2026-09-07, v0.4.91):** claims,
  ack rows, event notes, roster enrollment, `confirmed` flags — Triage writes
  them all (it already did the operational writes; this closes the split).
  HQ's only remaining touchpoint: version-published rows during Duty 1 (sync
  evidence, not registry management). (v0.4.86 transferred editor CREATION to
  Triage; this completes the registry half.)
- **Version-skew policy (decision 2a, grace):** any version stays valid until
  the worker acks; skew is monitored, not enforced. Chase only if a worker
  ACTS substantively while >1 version stale.
- **Ack contract (decision 3, REVISED v0.4.91):** acks are NO LONGER EXPECTED.
  Delivery proof = the notify receipt (`session_notify` verdict); comprehension
  guard = disk absorption + `oc-drift-check`. Existing ack rows stay as
  historical evidence; new ones are opt-in, not contract.
- Auto-discovery (decision 5): on every roster sweep, an unknown active
  session becomes a provisional registry row, confirmed by its first signed
  commit (Session-Id trailer = identity proof).
- **A sub-agent that authors commits is an ENROLLED WORKER, not an extension of its parent.** Its
  commits carry its own `Session-Id`, so `oc-verify-order` reads a role the ledger does not hold and
  the attribution guard reports an unenrolled author. Enroll it (an `oc-ledger` worker row) before it
  commits, or have the parent author the commit — never let a sub-agent's trailer name a worker that
  was never enrolled.
- **Checkable Completion Formula**: `DONE = oc-roster live / classify executed same-turn + registry state verified via oc-ledger roster --live.`

## Duty 3 — Push updates to idle workers

| Situation | Action |
|---|---|
| Routine version bump (default, v0.4.172) | **JIT pull-absorption** (advisory `n=5322`, owner order 2026-09-14): Routine version bumps do NOT emit mass fanout pings across dormant lanes. The core daemon harness automatically injects a JIT turn-start skill hint whenever an active skill diffs on disk (shipped in `#210`, commit `acb8c5e6`). Active lanes absorb the diff and execute `oc-drift-check <uuid> --ack` at their own natural boundaries without session churn. |
| Breaking security/process shift or fleet halt | **`[ALL]` broadcast wave (`turn-end`)** via `oc-notify-fanout --title "CRITICAL SKILL SHIFT — v<v>"` — rules whose absence produces immediate procedural or security breaches. `now` is RETIRED and fails the delivery outright (#373); `interrupt` is the URGENT tier (`interrupt: true` is its legacy alias) — precedence framing, never deferred, but NOT pre-emption. A CRITICAL wave sends `turn-end` like any other, and against a mid-turn target it QUEUES for the next tool-loop boundary regardless of tier: the tier changes the FRAMING the target sees at that boundary, not the boundary itself. |
| Explicit owner reload order | **`PUSH-ALL-QUIET` broadcast wave** via `oc-notify-fanout --title "SKILL CHANGE — v<v>"` (generates per-lane briefs, self-uuid reload instruction, DB-validated targets, ledger stamp). |
| Confirm law (probe-verified 2026-09-07; mode enum corrected 2026-09-19) | `delivery=quiet` + `confirm=true` is a NO-OP watch — quiet always returns instantly with a deferred verdict + notify_id; confirm only watches synchronous states. Routine pushes: `turn-end` (THE default), NO confirm, fire-and-forget (drift-check is the comprehension guard). Mode semantics: `reference-fleet-delivery.md §Cross-lane message delivery discipline` (canonical). There is NO blocking-watch mode. |
| Worker >3 versions behind, acting substantively | targeted notify (mechanical drift and ack-row reads don't count) |


Bump propagation mechanics (B-F4 v0.4.96 — moved out of the table cell):
1. **Publish the version to the ledger: `oc-ledger sync --version <v> [--why <provenance>]` — and READ its rc.** The skill-repo commit/tag is NOT the version-published event; only `sync` mints the `skill-bump` row AND the three registry fields (`current_skill_version`, `meta.current_skill_version`, `meta.skill_version`) in one flock'd atomic write. A commit without a sync leaves the registry reading the PREVIOUS version while lanes ack the new one — the fleet is on `<v>` and the ledger still says `<v-1>`. `sync` is battery-gated and refuses `rc 7` on unrelated dirty paths (stray-guard, v0.4.157); **a refusal writes NOTHING and is silent unless someone reads rc/stderr**, so a bump that ships law text + a fanout brief and never reads the sync's rc has minted NO version-published event. Origin: v0.4.164 shipped its law text and its fanout brief and 27 lanes acked it with no `skill-bump` row (reported first-hand by lanes `530c29ec` + `facd50af`). **The consumer half (Reviewer-J inverse, v0.4.165):** `oc-ledger check-version` — rc 1 when any of the three fields disagrees with `SKILL.md` — is a pure function of on-disk state and had NO actor assigned to it. On the Duty-3/4 cadence READ it, and treat `rc=1` as a bump-propagation failure to heal with `oc-ledger sync --version <SKILL.md version>`, not as a worker defect.
2. Commit BOTH git repos — skill-dir: one commit per bump; state-dir: one
   commit per ledger stamp, inside the same flock as the write (git-history regime).
   **The bump is ONE commit, not two** (factory #159, measured 2026-11-29): the
   implementation, the `SKILL.md` `version:` line and the `CHANGELOG.md` `## v<v>`
   entry ride the SAME commit. Nothing enforces an ordering ritual — `sync`'s two
   doc gates are CONTENT checks on files (`grep -Eq` against `SKILL.md` and
   `CHANGELOG.md`) — and the sync's own commit leg no-ops on a clean tree (#467),
   so a separate changelog-only commit and CI cycle is a process convention lanes
   invented, not a gate. `sync` does read git history, but for the OPPOSITE
   question (factory #302): the battery receipt must CONTAIN the bump, so ANY
   commit above the graded tree that touches code is refused — docs, the receipt
   file (`tools/tests/battery-last.json`) and a commit that touches nothing are
   the only exemptions, and they are read from the DIFF, never from the commit
   message or its author. That constrains when the receipt was graded, never the
   ORDER of your doc edits. Proof: `tools/tests/pytest/tools/test_sync_one_commit.py` syncs a
   tree whose single commit carries all three paths, rc 0, and asserts the two
   existence refusals (rc 6, naming CHANGELOG.md / SKILL.md) still fire.
3. TOOL-written stamps (oc-swap swap-execute etc.) are committed by the
   HOSTING session — the turn that observes the stamp — bundling its adjacent
   stamp if both are pending.
4. Pending-stamp sweep = `oc-ledger commit-pending [--bundle]`, on the
   Duty-3/4 cadence (design: `oc-work/oc-ledger-design-20260829.md`).
5. Fan-out to all non-dormant workers — `oc-notify-fanout --title "…"` in `quiet`
   mode (a batch notice whose ack contract is the ledger — the one case where `quiet`
   is correct). **READ ITS RC and the per-lane receipt ids.** A non-zero rc, or a
   target list shorter than the intended roster, means the wave did not go out — and
   no later step reports it. No `confirm` (quiet returns a deferred verdict
   immediately; there is no blocking-watch mode).
6. On Duty-3/4 cadence: `oc-ledger confirm` sweep — flip `confirmed` for
   workers whose first signed commit is verified (standing practice, fleet B5
   + Duty-4 proposal, v0.4.96; the flag gap was 4 workers `confirmed:false`).

> Delivery discipline per session-notify.md §Tool mechanics (DELIVERY ≠
> QUEUE ACCEPTANCE canonical there): live roster check SAME turn; silent
> target → one retry → ledger event note; `target_session` = FULL UUID only.
> Delivery cadence and mode semantics: `reference-fleet-delivery.md §Cross-lane message delivery
> discipline` (canonical). `turn-end` IS the default; `now` is RETIRED and fails the
> delivery outright.
- **Checkable Completion Formula**: `DONE = oc-notify-fanout (or session_notify) executed + same-turn receipts verified (target confirmed woke or deferred receipt id recorded).`

## Duty 4 — Poll workers for skill input (Direct Persistence & Ledger Intake)

**MOVED 2026-09-27.** The intake contract — the channels a proposal arrives on, the closure
determination, the validation triple-check, the per-lens census and the checkable completion
formula — now lives at `docs/instruments/review-rotation.md` **in the meta-factory repo
(`/root/agent-factories/`), NOT resolvable from this skill tree**. Authored by the Review
Rotation instrument lane (owner order 2026-09-27). Do not restate the contract here — a second
copy is the drift this carve removed.

> **⚠ NOT OPERATIVE FOR THIS FACTORY (Duty-6 I-1, measured 2026-10-01).** The carve above
> names `tools/review.py` as THE executable. **That file does not exist in this skill tree**, and
> the real engine (`/root/agent-factories/tools/review.py`) hardcodes its cycle root to its own
> repo (`REPO_ROOT = Path(__file__).resolve().parent.parent`), so it answers *"Cycle … not
> found"* about cycles sitting on disk here. Its adoption census reports this factory
> `0/5 … ABSENT`, and its lens catalog (14 lenses / 6 families) is not ours (11). **The OPERATIVE
> carriers are `tools/state/oc-review-persist` and `tools/state/oc-review-persist check-cycle`,
> with the in-corpus catalog `review-lenses.md`** — the pointer above is kept because the
> contract is real and lives elsewhere; its claim of a WIRED executable does not survive
> measurement.

What STAYS at this factory, because it is process law about US and not about the instrument:

- **Cadence: STANDING** — after every FIVE shipped version bumps (shared trigger with Duty 6),
  on owner request, or when incidents cluster without a rule.
- **A cadence that is COMPUTED must also be CARRIED.** `oc-ledger cadence` computes the counter,
  but a computed counter wakes nobody: a duty whose only trigger is a reading is owner-initiated
  by definition. The carrier is a scheduled job that runs the verb and dispatches when it reads
  `FIRE`; where that job is absent, the duty is DUE and unowned — say so in the report rather than
  presenting the reading as the trigger.
- **Zero Session Notify Law for Worker Proposals (owner order 2026-09-11):** workers do NOT
  submit Duty 4 proposals via `session_notify` to HQ — inbound notify floods pollute HQ's
  context window, accelerate compactions and duplicate the freeze-ACK anti-pattern. Workers
  write proposals to `$OC_DEV_STATE/reviews/<cycle-id>/proposals/<session-uuid>.md` (i.e.
  `~/.opencrabs/profiles/ops/opencrabs-dev/reviews/<cycle-id>/proposals/<uuid>.md`) or record them on
  the ledger via `oc-ledger stamp proposal "ADD|CHANGE <rule> in <file+section> BECAUSE <evidence>" --by "<role> <uuid>"`.
  **`$OC_DEV_STATE` is NOT exported into a lane's shell** — measured 2026-12-02 and re-measured
  2026-12-09 in a fresh lane shell: `${OC_DEV_STATE:-UNSET}` → `UNSET` and `command -v oc-ledger`
  → not found, so a rule that names only the variable sends a lane to `/reviews/…`, which resolves
  to nothing. **Always print the literal beside the variable:**
  `~/.opencrabs/profiles/ops/opencrabs-dev/reviews/<cycle-id>/proposals/<session-uuid>.md`.
  Workers NEVER edit skill files themselves.
  **`$OC_DEV_STATE` defaults to `$HOME/.opencrabs/profiles/ops/opencrabs-dev`** (`tools/state/oc-ledger`, `STATE_DIR_DEFAULT=` — cite the SYMBOL, never a line number into a ~9,800-line script: a line locator here has a shelf life measured in days, and this one had already drifted ten lines off a SIGKILL comment).
  `$OC_REVIEW_DIR` is a DIFFERENT variable owned by `oc-review-persist`, resolving to the FROZEN
  skill-repo root — never cite it for a proposal, and note the old `$REVIEW_DIR` spelling this bullet
  used had **no definition anywhere in the corpus** (measured: `grep -rnE '(^|[^A-Za-z_])REVIEW_DIR='` → 0;
  its path template also lacked the `<cycle-id>` segment, so the literal path did not exist while
  20 cycle directories did).
  **The skill repo carries a second, historical, FROZEN `reviews/` tree** (`<skill root>/reviews/`,
  untracked and gitignored, holding pre-STATE-repo cycles only — see the two-root rule in this
  section, which forbids writing a new cycle there): proposals exist in BOTH for cycles up to c25 and
  only in the state tree since, so **an intake read must cover BOTH trees and say which it read** —
  `DONE = every worker proposal for the cycle is read` cannot be satisfied by one directory while
  the corpus is split (measured: 83 state vs 9 skill-repo proposals).
- **The channels are DECLARED, not inferred.** The cycle declares the proposal directory and the
  ledger kind it reads; the instrument REFUSES on an undeclared or absent channel rather than
  reading nothing and reporting clean.
  **(Tool half, 2026-11-19.)** `oc-review-persist` carries NO channel/proposal concept —
  `grep -cniE 'proposal|channel|declared' tools/state/oc-review-persist` returns **0** over the
  whole file (650 lines at v0.4.395), and `check-cycle` emits a lens census only. The "instrument
  REFUSES" wording describes `review.py`, which the ⚠ banner above already declares non-operative
  here. Until a carrier closes it, **the declared-channel refusal is a MANUAL duty of the HQ
  lane**, discharged by the cycle-manifest's hand-run intake read. Stated because a carve must not
  delete a live rule that has no mechanical carrier — the same precedent as §Duty 5 KEY-SET
  CLOSURE.
- **The authoritative intake read is armed with a RE-ARM, never a single fire** (2026-11-19). A
  cycle's close read is scheduled at or after the window close AND carries a backstop:
  either a recurring expression whose `trigger_cmd` tests for the AUTHORITATIVE read row
  specifically, or a second one-shot at least one day later that reports an unwritten
  read as a defect. **A backstop gate must not be satisfiable by a T0 receipt.** A prose regex
  cannot compare instants, so the gate keys on a discriminator the T0 row never carries —
  the read verb's own exit status, or a field present only on the close row — never on a
  phrase both rows share. Verify it two-sided: rc=1 against the live file (fires now) AND
  rc≠0 against a fixture line carrying the cycle's T0 receipt. One-sided testing is what
  let this pass review. A close row must not record the read as "OWED" and stop there — it
  records the **job id, its expression, and what
  re-arms it**. A one-shot with a literal day-of-month AND month is not a carrier: it cannot recur,
  so a single missed fire parks the cycle silently (measured: `oc-c29-duty4-read` = `10 21 20 11 *`,
  `run_once=1`, `last_run_at NULL` — one fire per year, and exactly one cron job on the box).
- **The FILE channel is primary; the ledger channel is best-effort** (2026-11-19). A poll wakes
  every bound lane at one instant, and `oc-ledger` serialises every write under one global `flock`
  — so `stamp proposal` returns **rc 4 (lock timeout)** and writes NOTHING, silently. A proposal
  that exists only as a `stamp` invocation does not exist. The poll text must say so, and a lane
  using the ledger channel MUST also write its file.
- **The FILE channel's delivery receipt has no writer the law names.** `oc-poll status` reports
  `delivered` by joining `wave-*.sent` files, and no verb in `oc-poll` writes them — so the law
  declares a channel whose receipt it cannot produce. Until a carrier exists, an intake read MUST
  state that its delivered count came from a manual join, and MUST NOT cite `oc-poll status` as
  evidence that N lanes were woken.
- **The Duty-4 intake read is a JOIN ACROSS `poll/` AND `proposals/`, and no single `oc-poll`
  invocation performs it.** `targets.txt` and `census.json` live in `<cycle>/poll/` (written by
  `open`); lane files live in `<cycle>/proposals/` (written by the lane, per the broadcast).
  `oc-poll status <cycle>` exits **2** with `not a poll directory` on stderr and **nothing on
  stdout** (measured 2026-12-13T10:32Z on c32: `rc=2 stdout_bytes=0`) — the wrong-directory form
  is a refusal, not a zero, so never quote it as a count; `oc-poll status <cycle>/poll` prints the
  fence counts (`targeted=36 delivered=33 answered=0` on c32 the same minute). The authoritative
  intake read is therefore stated as an explicit join recording BOTH
  figures: `targeted = |poll/targets.txt|`, `filed = |proposals/*.md ∖ *.bak sidecars|`,
  `proposals = resolved heading census`, plus the delta. A `status` line is cited for its
  `targeted=` leg only, never for `answered=`. The tool fix is **ROUTED to Toolsmith** and this
  rule does not discharge it.
- **A mandated ack can fail rc 4, and that is a QUEUE condition, not a law violation.** An ack that
  never landed is not an ack that was never attempted: before judging compliance from an absent
  row, read `tools.log` for that actor's `"exit":4` row. Retry at the lane's next turn — never with
  a longer budget in the same turn. **"Same turn" is the discriminator, not "raised":** raising the
  wait at the NEXT turn is legal and is what `fleet-directives.md` prescribes for a non-zero
  `--ack` run; raising it INSIDE the turn that just timed out is the loop the c29 close-out
  forbids, because the feared failure is a lane burning its whole turn on the lock.
- **An ack taken while the law digest reads DRIFT is a T0 receipt, not currency.** `--ack` stamps
  the live version and prints `NO-DRIFT`, but when the same run also emits the digest's DRIFT NOTE
  the stamped version no longer describes the law on disk. The lane MUST re-read the changed files
  in that turn and MUST NOT cite the `NO-DRIFT` as evidence it holds current law.
- **The poll is an ACT, not an inference.** Before the channels are read, the cycle ISSUES the poll
  and records its instant (`notify-fanout` row carrying `DUTY 4 POLL — cycle <id>`). An intake
  directory no poll ever announced is not a Duty-4 execution, and a zero intake that no poll
  preceded cannot be told apart from nobody having been asked. The mechanical tool for that act
  is `tools/state/oc-poll` (factory #134): `open` freezes the target list and census predicate,
  `answer` writes atomically, `status` joins the wave files and names set differences. It does
  not decide who is relevant, when to read, or what the answers mean. Verb list and rc:
  `tools/docs/RC-CONTRACT.md`; inventory: `reference-tools.md`.
- **Every channel invocation in a Duty-4 broadcast is emitted EXPANDED and RUNNABLE, and the
  broadcast is not valid until both have been executed once from a neutral cwd.** Neither
  `$OC_DEV_STATE` nor a relative `./tools/state/…` path is acceptable in a broadcast or in this
  section's own text: the variable is unset in a lane environment (measured 2026-12-09:
  `${OC_DEV_STATE:-UNSET}` → `UNSET`) and no `oc-*` fleet tool is on `PATH` (measured:
  `command -v oc-ledger` → not found), so both forms fail for every recipient — silently, because
  a shell expands the unset variable to `/reviews/…` and a missing command is just `not found`.
- **The Duty-4 broadcast body is checked in, not composed per cycle.** It lives IN the cycle's
  poll directory — `reviews/<cycle-id>/poll/broadcast.txt` (c31 shipped its body as
  `poll/poll-text.md`; the filename is the cycle's, the DIRECTORY is the contract), is emitted
  EXPANDED (no `$OC_DEV_STATE`, no relative `./tools/…` path), and carries: the poll act with its
  two absolute paths, the window's operative instant, the proposals path as a literal, and the ack
  contract line. A cycle that writes its own body from memory re-introduces the
  unexpanded-variable and relative-path defects that the two clauses above exist to close; a
  checked-in body makes the next cycle's broadcast a diff, not a rewrite.
- **The target list is DERIVED, never hand-assembled — and its cutoff is the previous cycle's
  CLOSE, not its open** (owner order 2026-12-02: *"you have waken up lanes that haven't been
  active since the last poll"*). The builder is `oc-roster poll-targets --since <ISO> --out
  <file>`, and the `--since` value is **the previous cycle's close instant**, read from that
  cycle's own `cycle-manifest.md`/`close-out.md` mtime — never its poll-open instant, and never
  a fixed hour window.
  **The open instant is the wrong cutoff by construction:** a poll's answers land hours after
  it opens and BEFORE it closes, so `--since <prev-open>` counts every lane's answer to the
  previous poll as fresh activity and re-wakes exactly the lanes that had nothing to say.
- **The quiet window's lower bound is a RECORD, not an assertion.** The cycle's `oc-poll open`
  writes `reviews/<cycle-id>/poll/census.json` carrying `opened_at`; that field IS the lower bound,
  and the close read is `opened_at + one working day`. The broadcast MAY additionally cite a
  `notify-fanout` row, but it MUST cite the census `opened_at` as the operative instant, because a
  fanout row can be absent (measured: c30 and c31 carry no `notify-fanout` row at all) while the
  census always exists once the poll is opened. A broadcast whose stated window bound resolves to no
  artifact is itself a finding against the cycle, not a courtesy note.
  **The predicate is TWO-SIDED: `created_at >= cutoff AND created_at <= <build instant>`**, and
  **`--wave-open` is MANDATORY, captured BEFORE `oc-poll open` delivers** — it defaults to NOW,
  right only at build time. The bound is load-bearing: measured on c31's 40 lanes (cutoff c29
  close, upper = build instant) **25 targeted / 15 excluded**, against **39/1** at `upper=NOW`,
  where the wave reads back as everyone's last activity. Measured on c32 the flag was passed
  `6s` late (`10:20:00Z` vs deliveries `10:07:56–10:19:54Z`) and the same failure returned
  **36/0**.
  **The cutoff is CAPPED at one working day: `max(previous close, poll_open − 1 day)`.** A
  close-instant cutoff is right only at daily cadence, and a cadence gap is when it stops
  discriminating: c31 closed `2026-12-03T19:13:57Z` against a `2026-12-13T10:14:08Z` open (10
  days, no carrier — G-9), so anything active in ten days qualified: **36/0**. Capped, the same
  roster gives **19 targeted / 17 excluded**. Both bounds apply, the later wins.
  **A wake-and-ack is not work, and `last_activity` cannot tell:** it reads `messages`. On c32,
  16 of 36 lanes' last activity was `2026-12-09` or older, **10 of those in the `18:37–18:40`
  release fan-out band**. The cap excludes them. Do NOT demand a tool call instead — all 36
  carried tool rows in-window, acks included.
  **A poll manufactures the activity that justifies the next poll** — `sessions.updated_at` is
  written by the wave itself, so it can never be the liveness signal. The verb reads message
  recency, and the two-sided window is what keeps the wave from feeding on its own output.
  **Dormant lanes are RECORDED, never silently dropped:** the verb prints `EXCLUDED <uuid>
  last_active=… age_h=…` to stderr for each one. A cycle whose target file was not produced by
  this verb is not a Duty-4 execution.
- **An intake read is an event with an INSTANT, and an instant before the poll is not an intake.**
  The authoritative read is taken at or after the poll's own row, recorded as its own row with its
  own instant. A read taken inside the window is a T0 receipt, never the intake. A provisional zero
  is never written as the cycle's verdict — an empty read before the poll answers "nobody has
  replied yet", not "nobody had anything to say".
  **The ROW is the read; a file without a row is not a read** (2026-12-03, owner-reported by the
  c31 backstop firing a false OWED). Every ledger consumer — the re-arm's `trigger_cmd`, the
  cadence counter, the backstop, the next cycle's cutoff — reads ROWS, and none of them can see a
  markdown file. So the read is COMPLETE only when its own row exists; performing the read and
  writing the file discharges nothing observable, and the cycle is indistinguishable from one
  where nobody read anything. Measured: c29 stamped `kind=note` (`n=17357`, `by='hq <uuid>'`,
  `DUTY 4 c29 AUTHORITATIVE INTAKE READ — files=32 ledger_rows=19 proposals=47 at=…`) and its
  backstop was satisfied; c31 wrote `reviews/20261202-c31/INTAKE-READ.md` (34,632 bytes, mtime
  2026-12-02T20:50:46Z, self-declared instant 2026-12-02T20:47:40Z — a real, postdating read) and
  stamped NOTHING, so the backstop correctly reported OWED against a read that had happened. Mint
  the row in the SAME turn as the file, from the file's own measured figures.
  **A row of ANOTHER KIND that names the path is not the read's row.** c31's only ledger trace was
  `n=24088`, `kind=shipchain` `LEG1`, whose text merely cites the file — a carrier that references
  an artifact is evidence the artifact exists, never evidence the duty ran. Match on the row's own
  `kind` and subject, not on the presence of the path in any row's text.
- **The census counts PROPOSALS, not files — and a regex is a FLOOR, never the census**
  (2026-11-19; refined 2026-11-20). Every count over a `proposals/` directory counts proposal
  HEADINGS, never `*.md` files: one lane file routinely carries several proposals, and a file count
  under-reports the intake by construction. But no heading predicate is the census either. Lanes
  write at least four shapes — `## P1 —`, `## P-1 CHANGE`, `## 1. CHANGE —`, `## Proposal 1` — and
  a numeric predicate ALSO matches section headings that are not proposals
  (`## 3. The re-runnable measurement`). Measured on the cycle's 32 files: `^## P[0-9]+` → **42**,
  `^## (P-?[0-9]+|[0-9]+[.)])` → **62**, `*.md` files → **32**, resolved subject census → **47**.
  So: run the widest predicate as a FLOOR, RESOLVE the census by reading, and record BOTH figures
  with the delta. A floor presented alone reads as the census; a broad predicate presented alone
  over-counts by headings that are not proposals.
  **The count NAMES ITS FILE SET and its TREE, or it is not reproducible.** Read the DIRECTORY, never
  `grep -r` over it: writer pre-images (`.bak`/`.bak-*`) live in the same directory and are
  GENERATED-IGNORED (`reference-glossary.md` §GENERATED-IGNORED), so a directory read counts each
  proposal once per edit. Measured c29, 2026-12-02: `*.md` → 42 floor / 62 resolved, `grep -r` over
  the same directory → 97 / 143. And read the WORKING TREE, never the index (`git ls-files`): a live
  cycle's proposals are untracked until the state sweep commits them, so the index under-reports the
  cycle being read. Measured c31, 2026-12-02T19:55:48Z: tracked 2, on-disk 12; `git grep` 6 headings
  vs 39 on disk.
- **Landing discipline: see §Duty 6 — ONE version batch, no design gate, no plan card, no owner
  approval; a fix whose owner is elsewhere is ROUTED and recorded as routed.**
- **Checkable Completion Formula**: `DONE = the poll was ISSUED and its row's instant recorded + the authoritative intake read POSTDATES that instant + every PROPOSAL in the census (counted as proposals, never as files) is read + each finding re-verified first-hand (an unreproduced finding is NOT a finding) + every accepted finding landed in a version batch SHIPPED AFTER the intake OR recorded as routed with its owner named + registry notes updated.`
  The formula this replaces said "landed in the Duty-6 version batch", which is UNSATISFIABLE
  whenever the poll postdates the batch — and a poll is normally taken BECAUSE a review just
  closed, so the condition was true on every normal cycle and the leg could never be discharged
  (2026-11-19: c29 carried 39 accepted proposals, zero landed, while the formula read green).
## Duty 5 — Procedure rulings (decision 6)

On protocol disputes — role boundaries, exception clauses, gate semantics —
HQ issues BINDING rulings, each logged as an event entry in
`events.jsonl` (`rulings`) with evidence and reasoning. Owner veto
overrides retroactively. The standing lesson — never deny from codified text without
checking the live record — lives in `SKILL.md §Hard rules (CONSENT REGISTER)`; the
precedents behind it are in `CHANGELOG.md`.
- **Checkable Completion Formula**: DONE = ruling reasoning recorded in the ledger (`events.jsonl`) rulings event + notification delivered to involved lanes via `session_notify`.

## Duty 6 — Periodic subagent skill review

Cadence: shared trigger with Duty 4 (see §Duty 4). The cadence is COMPUTED from the ledger, never
narrated — see `docs/instruments/review-rotation.md` and the section below.

**MOVED 2026-09-27.** The review contract — step-0 recovery, the frozen state schema and its
field rules, anchored boundary matching, the read-only sub-agent reviewers, the family split,
persist-first write-through, the validation triple-check, the reviewer-performance loop and the
lens census — now lives at `docs/instruments/review-rotation.md` **in the meta-factory repo
(`/root/agent-factories/`), NOT resolvable from this skill tree**. The instrument names
`tools/review.py` (`step0` · `brief` · `record` · `waive` · `verify` · `compile` · `cadence` ·
`close` · `migrate`) with a state schema (`--schema`, `$OC_REVIEW_SCHEMA`, or the meta-factory
`docs/review-cycle.schema.json` at `/root/agent-factories/docs/` — NOT resolvable from this tree;
there is no shipped in-tree copy) — **but that executable is NOT operative for this factory; see
the ⚠ banner in §Duty 4 above.** Operative carrier: `tools/state/oc-review-persist` and its
`check-cycle` gate.

What STAYS at this factory:

- **HQ lands EVERY accepted finding in its entirety — mechanical AND semantic — as ONE version
  batch**, with NO design gate, NO plan card and NO owner approval (owner order 2026-09-25:
  findings "not wasted but fixed in their entirety"). Nothing is deferred to the owner as a
  "proposal". A finding whose fix belongs to another owner is ROUTED and recorded as routed.
  Scope stays this factory's law surface; the owner-gated actions in `AGENTS.md` remain gated.
- **The verdict table posts to owner topic 30220**; registry notes updated.
- **The ledger cadence reset stamp is ours and is mandatory** — see the section below. Without
  it the counter never resets and continuously reports overdue cycles.
- **Three artifact classes have TWO ROOTS each, and only the STATE one is live.** The STATE-repo
  root (`~/.opencrabs/profiles/ops/opencrabs-dev/<class>/`) is canonical and is what `$OC_DEV_STATE`
  resolves to; the skill-repo root of each is **FROZEN EVIDENCE — keep it, never sweep it, never
  write a new file into it, and always pass `--dir` explicitly.** The classes: `reviews/` (never
  write a new cycle there), `evidence/` (the tracked one-off records in `git ls-files evidence/`,
  zero readers), and `tools/reports/` (the tracked patrol reports in `git ls-files tools/reports/`). The trap is that a path written as
  `evidence/…` or `reviews/…` in a tool doc resolves to whichever root the reader is standing in,
  silently — so a tool-doc citation must be spelled from `$OC_DEV_STATE`.
- **The corpus pack is a TRIAL, not this instrument** — it runs by absolute path from its own
  project dir, and its routing into `tools/` is a separate decision.
- **The reviewer BRIEF is a COMMITTED artifact of the cycle dir, never a `/tmp` file.** Write it
  to `$OC_DEV_STATE/reviews/<cycle>/BRIEF.md` and commit it in the same turn it is handed to the
  reviewers. Measured (2026-11-19): the brief that 11 reviewers worked from existed ONLY at
  `/tmp/c29/BRIEF.md`, so the cycle's own terms were unrecoverable from the repository, and its
  central claim — *"a faithful `rsync -a` snapshot, findings against it are findings against the
  live tree"* — was false in its SCOPE half (175 corpus files against 234 mirror blobs,
  `reviews/` absent entirely, 0 of 85 sidecars included). A corpus brief MUST name its exclusions
  and require `NOT ASSESSABLE (corpus exclusion)` rather than `CLEAN` for them, because a
  reviewer cannot distinguish "I found nothing" from "I was never given that class" — and the
  brief is the only surface that can tell them. **A brief that hands out a persistence command
  must name the directory the GATE reads, not the one that looks right.** `oc-review-persist`
  takes `--dir` verbatim and appends nothing (`tools/state/oc-review-persist:609`), while
  `check-cycle` reads `<cycle>/reports` and falls back to the cycle root only when that
  directory is absent (`:123`) — so a command naming the cycle dir writes the report one level
  high, returns rc 0, mints a receipt, and the gate then calls that report MISSING. Spell the
  `--dir` down to `/reports` and say in the brief that the verb does not append it. This is
  how c32 minted 18 receipts for 11 reports.
- **KEY-SET CLOSURE STAYS HERE — and now HAS A CARRIER (factory #230, 2026-11-29).**
  `tools/state/oc-review-persist validate <cycle-dir|state.json>` closes the "every key ⊆ the
  ruled set" check mechanically: it reads the cycle's `state.json`, derives the ruled key set from
  a JSON Schema **at gate time**, and exits 5 naming every key outside it. The rule stays written
  here because the CARRIER is not self-interpreting: an underivable schema refuses (rc 3) rather
  than calling a cycle clean, and a schema that rules no keys is refused as vacuous — so a cycle
  open/close still must point the verb at a real schema (`--schema`, `$OC_REVIEW_SCHEMA`, or the
  shipped `docs/review-cycle.schema.json`). The ruled set is DERIVED, never enumerated here or in
  the tool: a literal key list would be a third copy of a ruling that lives in the schema, and a stale
  copy that reports CLEAN is a gate that cannot fail — the rot class the 21-path list and the
  hardcoded A-J lens list already taught this factory. Measured at the fix instant, the cycle
  state files under `$OC_DEV_STATE/reviews/` carried **35 distinct keys** (17 files) against the
  schema's 17, so the closure was live, not hypothetical. This paragraph is kept because a carve
  must not delete a live rule that has no mechanical carrier; it now records the carrier instead
  of the gap.
- **Checkable Completion Formula**: `DONE = every catalog lens in the set derived by oc-review-persist check-cycle (the set is never enumerated here) has a persisted report under $OC_DEV_STATE/reviews/<cycle>/reports/ or a waivers.log row + check-cycle returns rc 0 + every load-bearing finding re-verified first-hand + accepted findings landed as ONE version batch + verdict table posted to owner topic 30220 + cadence reset stamped (oc-ledger stamp note "v<version> ACCEPTED").`
## Duty 7 — RETIRED (owner order 2026-09-14, v0.4.176)

Feedback routes directly to the process owner. **The routing table is NOT retired and is canonical
at `reference-fleet-ops.md §Unified Event Capture`**.

## Related Triage operations (ownership pointers)
- **Backlog assignment (Duty T5, v0.4.92):** post-compaction sweep of OPEN fork issues against ledger claim-refs; unclaimed → route or surface here for dispatch.
- **Telegram-law TOOL_ACCUM enforcement (Duty T4, v0.4.43):** OPERATES in the TRIAGE lane since v0.4.86 — full procedure in `triage.md` §Duty T4. Repeat offenders escalate HERE for review-toggle decisions.

**HARVEST role and upstream sync — RETIRED (owner order 2026-12-09, standalone).** The factory no
longer syncs with, rebases onto, ports to, or files PRs against upstream `opencrabs/opencrabs`;
`harvest.md`, `upstream-merge-runbook.md` and `reference-upstream-refs.md` are retired with the
role, and HQ holds no upstream watch, sync, parity or maintainer-relations duty.

## Detached command execution

Canonical: `reference-fleet-ops.md §CI-wait discipline & actor attribution` W1–W3. The four bullets
below are the HQ-specific reads.

- **Auto-resume & injection:** The daemon tracks detached executions natively and auto-resumes the session upon process completion.
- **Terminal state:** CI waits must gate completion on terminal state (`completed` status; `success`/`failure` conclusion).
- **Checkout-ref verification:** Checkout log lines identify the tested tree, but comparing them against the expected head SHA by hand is the agent-memory-as-gate-input defect (lens J / F27). Run `tools/ship/oc-verify-job <run-id> <source-ref>` — **rc 4 means the run's identity is reported but never trusted**; on rc 4 the verdict is not final evidence.
- **REST v3 keys are snake_case:** In `gh api` `--jq` filters, `run_started_at`/`updated_at` work; camelCase (`runStartedAt`) silently evaluates to null.

## Cadence boundary is stamped at review consolidation

`oc-ledger cadence` = count of `skill-bump` events since the last BOUNDARY event. **The boundary
predicate is a `kind=note` row whose text BEGINS `<version> ACCEPTED`** — the tool's regex is
`^v[0-9]+\.[0-9]+\.[0-9]+ ACCEPTED`, taken as the MAX `n`.

**The close form is `oc-ledger stamp note "v<version> ACCEPTED"`, NOT
`oc-ledger stamp review-battery`** — the latter does not reset the counter.

**The close is TWO receipted steps, in this order, and the second one is printed.** (1)
`oc-ledger stamp note "v<version> ACCEPTED — cycle <id> closed"`; (2) `oc-ledger cadence`
immediately after, its output pasted into the close report. A consolidation whose last row is not
an `ACCEPTED` boundary is NOT finished, and a cadence figure quoted without its boundary row is a
figure without a predicate. Never narrate a cadence reading without confirming the boundary row
exists.

**A missed boundary is a STATE, not a debt to backfill**: no
boundary row existed between `n=15082` (`2026-10-08T16:32:17Z`) and EOF — **31** `skill-bump` rows
against a threshold of 5 — so `cadence` read FIRE continuously for ~7 weeks and through the cycle's
entire close. The trigger a permanently-FIRE counter feeds is indistinguishable from an ignored
one. **Backfilling a boundary for a cycle that already closed is FORBIDDEN** — it writes a row
claiming a consolidation instant that never happened, and the next reader loses the one datum the
gap carried. The honest form is the one this cycle uses: stamp the CURRENT boundary, and state in
its text which prior cycles were unreceipted and that the gap is real.

**The predicate's mechanics are the instrument's** — `tools/state/oc-ledger cadence` (the OPERATIVE
carrier; `review.py cadence` is NOT resolvable from this tree — see the ⚠ banner in §Duty 4), and
`docs/instruments/review-rotation.md` for the two anchored matching rules. Its output shape is
`<count>/5 FIRE|WAIT (boundary n=<n>)` — `FIRE` also carries `— Duties 4+6 due`; `unavailable
(<why>)` is the third state, on stderr. What stays here is the STAMP, the ledger it lands
on and the close ordering above.
## Rule-text provenance — CHANGELOG at ship time

Rule text carries NO biography — provenance (date, origin quote, war story)
lives in CHANGELOG.md, written at ship time of the version carrying the rule,
in that version's own bump commit. This resolves the Duty-1 "every rule
carries its war story" clause in favor of lens A: rules stay lean, history
stays in CHANGELOG.

**How to write the rule itself** (this is the canonical home; `SKILL.md` points here rather than
carrying a second copy). **Unconditional** — "Never X", never "if Y then X": the conditional form
measured worst of every wording tested. **Concrete** and **negative**. Rule inline, incident
narrative to `war-stories.md` (brain dir). If a prohibition actually matters, add a VERIFIER —
refusal rules scored 0% under every wording intervention tested, so the gate is what enforces a
rule, not the wording of it.

## Correction rows name what they supersede

The ledger is append-only, so a correction is a NEW row — but a reader arriving at the corrected
row has no way to learn that a later row withdrew it. That is how `#331`'s withdrawn figures
(`n=16194`) kept leaking back into a comment **two days after** `n=16582` retracted them: the
retraction existed, and nothing at the site of the claim pointed at it.

**Rule: every correction row names, in its own text, the `n` values it supersedes** —
`supersedes: [n=16194]` — and the correcting row states what was wrong, not merely that something
was. A correction that says only "withdrawn" leaves the original readable as current.

**The reverse index is a TOOL obligation, not a discipline** (routed to Toolsmith): `oc-ledger`
should annotate every read of a superseded row with `→ superseded by n=<x>`, so the correction
reaches the reader wherever the claim is read. Until it lands, the writer carries the burden: put
the superseded `n` in the correcting row's text, and when you quote an old row, grep for a later
row naming it first.

This is rule 8's law one surface over — a row's `n` MOVES on re-mint, so cite the subject, never
the number, in *another* row's durable text; but a correction must name the `n` of the exact row
it kills, because that row is the thing being withdrawn.
