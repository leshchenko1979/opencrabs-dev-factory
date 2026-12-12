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


## Landing route for `/root/agent-factories` (moved from ops `AGENTS.md`)

**Every write to `/root/agent-factories` lands through `python3 tools/publish.py --apply --json`** — never a raw `git push`, which writes no receipt and leaves publish-freshness reporting a TRUE mismatch. A detached worktree is not a reason to bypass; `status:"held"` inside its 900 s window is the pusher working.

**`held` says NOTHING about the cron: `factory-publish` runs against the MAIN worktree, so a commit made in a detached worktree is invisible to it** — from there the tree is LEVEL and it reports `in-sync, unpushed: 0 commit(s)` forever, while the same invocation against your own worktree reads `held, unpushed: 1`. Arm it yourself against YOUR tree — `python3 /tmp/oc-publish.py --repo <your-worktree> --apply --wait --timeout 1400` — and do not report the row as landed until THAT returns `status=published`.

**The pusher's verdict is not a claim about the REMOTE:** both describe THIS checkout, never `origin`, and a PEER lane's pusher can land your commits first. Read the remote's own copy — `git fetch && git rev-parse origin/main`, then `git show origin/main:evidence/ledger.jsonl`.

**Canonical home:** `skills/meta-factory/SKILL.md` §Landing work (symlinked into `/root/agent-factories`, another factory's tree — report, do not patch). The clause lived in ops `AGENTS.md` on the rationale that "a compaction discards the skill that owns it"; that rationale is **falsified** — the skill body is re-injected every turn (`tool_loop.rs:1493`), so this companion is a safe home.
