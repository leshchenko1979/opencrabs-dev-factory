## Attribution & Goal Hygiene (v0.4.152, owner order 2026-09-12) [LANE]

### A1 — Ledger rows carry an actor, by tool default (v0.4.176)

Tools (`lib/oc-log.sh`, `oc-commit`, `oc-ledger`, etc.) automatically derive the actor from `$OPENCRABS_SESSION_ID` (commit `978fe5fe`). Manual `export OC_ACTOR` is retired. **The `Session-Id` trailer carries the BARE session uuid, never a role label** — a `<role> <uuid>` actor passes `oc-commit`'s presence-only guard and writes the role word verbatim, which gate 4 then refuses as UNSIGNED (measured 2026-09-26, lane 63d775f9: ship rc 2, main stranded undeployed). An `(unattributed — pass --by or export OC_ACTOR)` row is a **TOOL defect**, not lane sloppiness, and is dispatched to Toolsmith. An actor string that is not a rostered role trips `unrostered-actor` — **stamp as your ROSTER ROLE**, never your factory label.

### A1b — a SELF uuid is read from the environment, never passed (owner order 2026-09-26 23:14Z)

A1 governs **who acts**. This governs **who is acted upon**, and the two collapse into one whenever the lane acts on itself. A tool argument naming the CALLER's own session must be derived from `$OPENCRABS_SESSION_ID`; a positional `<uuid>` for that verb is a defect in the tool, not a convenience.

**The split is by ROLE IN THE CALL, not by name:**

| Kind | Verbs | Rule |
|---|---|---|
| **SELF** — the uuid is the caller's own | `oc-ledger ack` · `enroll` · `claim-ref` · `confirm` · `claim` · `oc-drift-check` | **derived from env**; the argument becomes optional, and when supplied it is **cross-checked** — a mismatch is a `note:` on stderr with rc 0, NEVER a refusal (#657: a hard cross-check reddens 60 selftest legs, incl. `ack2-otheruuid-rc0`, because `ack`/`enroll` legitimately act on ANOTHER lane's uuid) |
| **TARGET** — the uuid names another session | `oc-ledger retire` · `promote` · `oc-tg-audit` · `oc-notify-fanout` recipients | **stays explicit** — there is no ambient answer, and defaulting one would silently act on the wrong lane |

**Why this is a correctness rule, not hygiene.** A hand-passed self uuid has one failure mode that matters: it can be **wrong**, and nothing in the tool can tell a wrong self uuid from a right one. A lane needing its own uuid copies it from a LIVE read (`oc-ledger roster --live`, or `$OPENCRABS_SESSION_ID`) — never from a continuation doc. `oc-ledger`'s `cmd_ack` records the silent case — mis-attributed worker stamps (`n=1337` corrected via `--by` against `n=1386` *"silent-lie"*): the row was written for a session that was not the actor, and it read as legitimate. The machinery already exists in `oc-ledger`; `cmd_ack` and its sibling verbs take `uuid="${1:-}"` and never consult it.

**A NAMED MISMATCH, NOT A REFUSAL (#657).** Deriving silently would leave the wrong-uuid row possible; naming the mismatch surfaces the accidental case while keeping the roster-admin path (`ack`/`enroll` on another lane's uuid) working. Same disposition as `--by` in #320: **warn, never refuse, when refusal would break legitimate use.**

**Precedence — the environment variable WINS, and `OC_ACTOR` is an explicit override only (owner order 2026-09-26 23:20Z: *"OC_ACTOR is outdated"*).**

| | |
|---|---|
| `$OPENCRABS_SESSION_ID` | **the authority** for both actor and self uuid, always |
| `OC_ACTOR` | a **deliberate, disclosed override** — stamping on behalf of another session, or a tool's own fallback name (`oc-status` stamps `--by "oc-status recover-receipt"`). It must **announce that it is overriding**, so an override is visible in the row rather than indistinguishable from the ambient case |
| precedence | **env first; `OC_ACTOR` only where the ambient value is absent or an override is explicit** |

**The actor path CONVERGED on this rule — measured 2026-12-12, repaired the same day.** Every site reads the ambient first: `oc-ship:631`, `oc-ledger:1384,2219,3112,3118,8289,8346,8380`, `lib/oc-log.sh:442`, `lib/oc-notify.sh:152`, `oc-notify-fanout:1418,1419,1724`, `oc-gate:361` and `oc-commit:722`. A `grep` for `OC_ACTOR:-${OPENCRABS_SESSION_ID` now returns **no executable site** — its only remaining hit is the archived changelog entry that DESCRIBES this defect (`tools/docs/archive/CHANGELOG-pre-v0.4.354.md`), i.e. prose about the shape, not the shape.

Two traps are worth naming, because a grep alone reads them wrong:

- **`oc-commit:720` was the dangerous one.** It assigned `OC_ACTOR="${OC_ACTOR:-${OPENCRABS_SESSION_ID:-}}"` — which RESOLVES to the env value while KEEPING the `OC_ACTOR` name — so it looked inverted in a grep and was, in fact, the exact site where a stale export beat the truth and reached a commit trailer. It now reads the ambient first.
- **`oc-ledger`'s four label-path sites are NOT an exception, and the doc said they were.** `derive_by` and `cmd_claim`'s three fallbacks were described here as "the `--by` attribution-label path, by design". That rationale is self-refuting: `derive_by` runs only when `--by` was ABSENT (`cmd_stamp`: `[ -n "$by" ] || by="$(derive_by)"`), and `cmd_claim`'s `by` also comes only from the flag — so on those lines there is no explicit label to outrank anything, and `OC_ACTOR` was winning by default, which is exactly the A1 defect. Flipped; the `--by` FLAG still wins because it is a flag, not an environment variable.

**A selftest that inherits the runner's ambient cannot test precedence at all.** The flip first read as 40 red selftest legs, which was the fixture, not the code: the legs express attribution with an explicit `OC_ACTOR=<uuid>` and the launching lane's `$OPENCRABS_SESSION_ID` leaked in through the harness, where under this rule the ambient legitimately wins. `cmd_selftest` now `unset`s both at its single entry point, and the pytest `_run` helper clears the inherited counterpart whenever a test names one identity — otherwise every precedence leg measures the developer's environment. Both are the same non-hermeticity that reddened `infra/test_wire.py`.

**Retired-but-winning is the worst of both shapes**, and it is what this paragraph used to record: the law tells a lane not to set `OC_ACTOR`, and if the lane has set it anyway the value beat the truth. That is the mechanism of the A1 incident, not an adjacent one — lane 63d775f9 exported `OC_ACTOR` in the `--by` spelling, the export won over its own `$OPENCRABS_SESSION_ID`, and the malformed actor reached the commit. A stale export is now inert at every stamping site: it speaks only where the ambient is absent, which is the fallback it was always meant to be.

### A1bis — a SUB-AGENT id is not a session id: a child commits as its PARENT LANE (2026-12-24, #424)

A child spawned by `spawn_agent` has **two different identifiers**, and only one of them is a session:

| | what it is | in the store? | admissible as `Session-Id`? |
|---|---|---|---|
| `child_session_id` | the child's own session row, title `subagent: <label>`, `parent_session_id` = the lane | **yes** (`create_child_session(Some(format!("subagent: {}", label)), …)`, `src/brain/tools/subagent_host/spawn.rs`) | **no** — `oc-commit` gate 2c refuses it, rc 6 |
| `agent_id` | `SubAgentManager::generate_id()` — **8 hex chars**, used for the worktree/branch name | never — it is not a uuid-namespace object | no, only because gate 2c cannot see an 8-char id at all |
| **the parent lane uuid** | the session that called `spawn_agent` | yes, kind `lane` | **yes — this is the only correct value** |

**A child commits as its PARENT LANE.** Gate 2c (`oc-commit:743-798`) exists for exactly this: a `child <lane>` actor is REFUSED at rc 6 with the lane named in the remedy, because a trailer naming a sub-agent session attributes the commit to a session no lane reads and the post-swap fan-out wakes nobody. The child session id is therefore the ONE value that looks right and is guaranteed refused.

**The ambient id a child receives is already correct** — `bash.rs:188` writes `context.session_id`, i.e. the child's own session row, so `$OPENCRABS_SESSION_ID` in a child's bash is the `subagent:` session. It is refused by gate 2c *by design*, so a child must pass the parent lane explicitly:

```bash
OC_ACTOR=<parent-lane-uuid> oc-commit -m "…"    # never `env -u OPENCRABS_SESSION_ID` + a hand-built id
```

**A child does not have to be TOLD the lane — it can read it off its own ambient** (measured 2026-12-24: `oc_sessions_lane 3b6b7e5b-e804-4382-831d-8a5c9e1e4c80` → `a38499fc-76a4-4aff-8953-fa5931ad0e5c`, rc 0 — the #424 child's own session uuid resolved to its lane; and `oc_sessions_lane "$OPENCRABS_SESSION_ID"` in a lane → that lane's own uuid, rc 0):

```bash
OC_ACTOR="$(oc_sessions_lane "$OPENCRABS_SESSION_ID")" oc-commit -m "…"   # child -> its lane, one lookup
```

`oc_sessions_lane` (`tools/lib/oc-sessions.sh:217`) walks `child -> lane` and returns the input unchanged when it is already a lane, so a lane can run the same line unconditionally. The child's ambient is its own `subagent:` session uuid — never an `agent_id`, and never a uuid you assembled yourself.

**NEVER hand-assemble a uuid** (AGENTS.md rule 8). The measured failure: `generate_id()` truncates to 8 chars, a child's compaction note recorded that 8-char `agent_id`, the next turn padded it to a 36-char uuid and ran `env -u OPENCRABS_SESSION_ID OC_ACTOR=014cbc8a-0f6b-4f6c-9a3e-0f9d0e8b1c7a oc-commit …`. That padded id is in **no row of any of the nine profile stores**. Gate 2c's `unknown` arm found it, printed `gate-warn (#192): … the commit will be unattributable`, and **allowed it** — so the commit landed unattributed and the parent lane never heard its work shipped. The backwards arm (a recoverable child REFUSED, an unrecoverable phantom WAVED THROUGH) is filed as #424; until it flips, the `unknown` warning is the last line of defence and must be treated as a REFUSAL, not noise. An 8-char id is never a uuid — if you have one, you have an `agent_id` and you need the lane.

**The upstream gap is the spawn prompt, and it is filed.** `stack_child_prompt()` (`src/brain/tools/subagent_host/brain.rs`) stacks the notes, the headless preamble, the answer-channel line and the task, and carries NO session id — so the 8-char `agent_id` was the only self-id the child had. Filed as fork#1299 (spawn-side fix: name the routable id first, label the agent id NOT a session id). Until it lands the ambient is the route: `oc_sessions_lane "$OPENCRABS_SESSION_ID"`.

**And the BRIEF can defeat that route — a lane writing a child's task must not.** Measured on the #424 child's own spawn prompt (a `messages` row, 8460 chars): it carries **zero uuids** and two instructions that cancel each other — `env -u OPENCRABS_SESSION_ID OC_ACTOR=<your own session uuid> … oc-commit`, and *"Your session uuid is in your runtime prompt/session context — read it from there."* `OPENCRABS_SESSION_ID` is the only carrier of that uuid (`bash.rs:188`), so the brief deleted the identity and then pointed at an empty place: the child found nothing, and padded its 8-char `agent_id` into a phantom. So, for any lane briefing a child:

- do **NOT** write `env -u OPENCRABS_SESSION_ID` into the brief;
- do **NOT** tell the child its uuid is "in the runtime prompt" — it is not there;
- **DO** write the working line: `OC_ACTOR="$(oc_sessions_lane "$OPENCRABS_SESSION_ID")" oc-commit -m "…"`.

### A1c — a re-keyed topic re-keys the lane's identity; the trailer is a RETURN ADDRESS (lane 42a44908 ruling request, 2026-09-26)

When a topic binding is re-keyed mid-life — which happens on daemon restarts — the lane's **ambient session id and its ledger-enrolled id diverge**, and a cold continuation doc carries the old one.

**Ruling: the `Session-Id` trailer carries the AMBIENT id.** The trailer is a *return address*: `oc-fanout`'s blame arm reads it to find whom to notify, and `oc-notify-fanout` self-defaults from `$OPENCRABS_SESSION_ID`. An id that is not a live session has **no mailbox**, so putting it in the trailer manufactures exactly the undrainable target the owner ruled must FAIL (*"Trying to target a headless session for session notifications should fail"*, #574). Continuity of the claim is not worth a dead return address.

**The claim-agreement cost is paid in the LEDGER, not by keeping the trailer dead.** Measured: 15 distinct uuids appear in claim rows and are not live sessions — every one stamped with a hand-carried uuid a continuation doc supplied, the same defect A1b legislates against one verb further out.

| | |
|---|---|
| trailer | ambient `$OPENCRABS_SESSION_ID`, never the id a continuation doc names |
| claim / stamp | re-derived from env under A1b, so a **new** claim row is born correct |
| an **existing** row naming a dead id | corrected by a later row under the ambient id — the ledger is append-only, so the stale row stays as the record and the correction travels beside it |
| a continuation doc naming a session id | a **claim about the past**, never a source for a present-tense identity argument |

**The re-key also orphans the ROSTER ENROLLMENT, and that half is NOT paid by the trailer.** The roster-hygiene sweep prunes enrollments absent from the session DB, so a re-keyed lane can end up absent from `workers[]` entirely and not appear in `oc-ledger roster --live` — neither the dead id nor the ambient id present. Two silent consequences: `oc-roster:258` marks a claim whose author is absent from the session DB as **PHANTOM** and excludes it from the live roster, and a dispatcher resolving a lane **by role cannot find it at all**.

**So a re-key owes a SECOND amendment in the same turn as the trailer: re-enroll the ambient id** — `oc-ledger enroll <ambient-uuid> <role> [--topic N] [--feature X]`. The trailer amendment restores the lane's *return address*; the re-enrollment restores its *resolvability*. One without the other leaves the lane either unreachable or unfindable.

**Attribution keys on the ACTOR STRING, not the roster.** `oc_claims.py:355` matches by prefix-stripped string, "so no roster lookup is needed here". The damage from a re-key is not to attribution — it is to **resolution**: a lane can hold perfectly-attributed claims and still be invisible to every role-based lookup. This is A1b's rule seen from the other side — A1b says a SELF uuid comes from the environment; A1c says what happens when the environment *moves*. The failure mode is identical (a remembered id beating the live one), and it is why a cold lane must re-read rather than re-use.

### A2 — A shift-length goal must fit its turn budget, and its death must notify

An autonomous `/goal` issued for a shift MUST carry a turn budget that covers the shift; a 20-turn default on a multi-hour window expires mid-flight. When a goal ends — budget exhausted, or any terminal state — its death MUST be surfaced. A silently expired goal leaves the loop running on standing orders with no judge, and every "goal clock is running" claim after that is false.

## Landing route for `/root/agent-factories` (moved from ops `AGENTS.md`)

**Every write to `/root/agent-factories` lands through `python3 tools/publish.py --apply --json`** — never a raw `git push`, which writes no receipt and leaves publish-freshness reporting a TRUE mismatch. A detached worktree is not a reason to bypass; `status:"held"` inside its 900 s window is the pusher working.

**`held` says NOTHING about the cron: `factory-publish` runs against the MAIN worktree, so a commit made in a detached worktree is invisible to it** — from there the tree is LEVEL and it reports `in-sync, unpushed: 0 commit(s)` forever, while the same invocation against your own worktree reads `held, unpushed: 1`. Arm it yourself against YOUR tree — `python3 /tmp/oc-publish.py --repo <your-worktree> --apply --wait --timeout 1400` — and do not report the row as landed until THAT returns `status=published`.

**The pusher's verdict is not a claim about the REMOTE:** both describe THIS checkout, never `origin`, and a PEER lane's pusher can land your commits first. Read the remote's own copy — `git fetch && git rev-parse origin/main`, then `git show origin/main:events.jsonl`.

**Canonical home:** `skills/meta-factory/SKILL.md` §Landing work (symlinked into `/root/agent-factories`, another factory's tree — report, do not patch). The clause lived in ops `AGENTS.md` on the rationale that "a compaction discards the skill that owns it"; that rationale is **falsified** — the skill body is re-injected every turn (`tool_loop.rs:1498`), so this companion is a safe home.
