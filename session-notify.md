# session-notify — tool mechanics (split out of SKILL.md, v0.4.262)

**Owns:** the `session_notify` TOOL's delivery mechanics — what the call does, what it
cannot do, and how to read its verdict. The delivery LAW (which mode, what ack, the
escalation tier) is canonical at `reference-fleet-delivery.md` §Cross-lane message delivery
discipline — **not restated here.**

## Tool mechanics

- Same-process only: pushes into a LIVE session's queue on THIS box. Target must
  have messaged since boot; dead/cross-instance targets error → fall back to
  `a2a_send`, else list UNREACHABLE in the report.
- DELIVERY ≠ QUEUE ACCEPTANCE: a ping counts as delivered
  ONLY with post-ping proof — same-turn live roster check (`session_search`),
  target PINGED-WOKEN (`last_active` > ping time) or PINGED-SILENT. Ledger
  entries saying "pinged" without wake evidence are forbidden (all roles).
- Sender identity is mechanical — deliveries arrive prefixed
  `[session-notify from=<uuid>]`; replies route back with `target_session = from`.
  Neither role can forge or strip identity.

## Wire shape (#1301) — the three-line frame

One module owns it: `src/brain/agent/service/notify_header.rs` (`notify_frame` /
`parse_notify_header`) — the tool, the A2A handler and the telegram echo all go
through it, so the three surfaces cannot drift.

```
[session-notify from=<addr>]
[session-notify-ctx reply=<no|sender|owner> name=<display name>]
[session-notify-reply: <instruction sentence>]

<message>
```

- **Line 1 is the ADDRESS only** (the reply target). It keeps every pre-#1301 value:
  a bare session uuid, `cli:<label>`, and the profile-scoped session URL
  `oc://profile/<name>/session/<uuid>` the tool now stamps (a local send stamps the
  caller's OWN profile). `name=`/`reply=` must never ride line 1 — the CLI label
  contains a space and line 1's bracket parser is strict, so a shape change there
  drops the whole echo.
- **Line 2** (optional) appears iff `reply != no` or a display name is known;
  `reply=` comes first as one whitespace token, `name=` last (spaces and colons
  are free; sanitized, max 64 chars). **The name is never derived from the
  address** — a same-profile echo must not leak a bare uuid.
- **Line 3** appears only when a reply is owed and carries the sentence the
  recipient must obey.
- `reply` vocabulary is **`no` (default) | `sender` | `owner`**: `sender` = answer
  via `session_notify` to the `from=` address, never in your own channel; `owner`
  = answer the human owner in your own channel/topic, not the sender.
  `reply=sender` is refused for a `cli:<label>` sender — it has no mailbox.
  (`rsvp` never became the wire name; do not reintroduce it.)
- All three lines are scaffolding: the parser strips them so the operator never
  sees the address or the sentence. A malformed line 1 drops the whole echo
  (pre-#1301 behaviour); a malformed line 2 consumes the scaffolding and falls
  back to the legacy reading.

## Cross-profile targets (#1301)

The `oc://` grammar the resolver accepts (canonical copy: the module doc of
`src/channels/target_resolver.rs`, the ONLY place that parses or builds these
strings):

```
oc://session/<uuid | 8-char-prefix>
oc://profile/<name>                    that profile's A2A endpoint (#1301)
oc://profile/<name>/session/<uuid>     a session on that profile (#1301)
oc://telegram/<chat_id>[/<thread>]     thread=1 => General topic, delivered threadless;
                                       thread=0 is a PARSE ERROR
oc://discord/<channel_id>
oc://slack/<channel_id>
oc://whatsapp/<phone | jid>
here (bare token, no scheme)          ambient — resolves against the origin stamp;
                                       `oc://here` is a PARSE ERROR, never served
```

`session_notify`'s `target_session` accepts only the session-shaped subset
(rows 1 and 3), and only with a FULL uuid — `session_address` parses a real
uuid, so the 8-char prefix that `resolve_target` accepts does not work here.
The channel forms resolve to a channel destination, not a session mailbox.
The legacy `telegram:<chat>[:<thread>]` form (no `://`) is separate and still
accepted for cron rows.

- `target_session` takes ANY of three forms: a bare UUID, `oc://session/<uuid>`, or
  `oc://profile/<name>/session/<uuid>` (the value stamped on a notify you received).
  The separate `target` param is gone. To reply to a notify, pass its `from=` value
  straight back — no uuid lookup, no guessing.
- A profile-scoped URL naming THIS profile is the ordinary same-process fast path.
  Any OTHER profile is dialled over that profile's A2A `session/notify` gateway
  (`cross_profile.rs`, which must have `[a2a] enabled`); a transport failure returns
  a `transport_error` verdict carrying the `notify_id`. `confirm: true` is refused
  for a cross-profile target (the wake watch runs in the dialing process, not the
  peer's). A bare `oc://profile/<name>` (no session) is refused — it names an
  endpoint, use `a2a_send` for a new task on another profile.
- `sender_name` sets the display name on the recipient's ctx line (default: the
  calling session's title, sanitized).
- A cron job cannot bake a cross-profile target: `bake_delivery_target` refuses it
  at bake time and points at `session_notify`.
- Opaqueness wall: only `src/channels/target_resolver.rs` parses or constructs
  `oc://` strings (`session_address`, `session_address_url`); every other module
  asks the resolver.
- Delivery drains at the target's next tool-loop boundary and wakes idle
  sessions — no polling anywhere.

- **RATE LIMITS ARE ENFORCED PER SURFACE (owner ruling 2026-09-08, research-backed —
  `governor.rs`):** Telegram's per-chat flood limits are enforced **per surface** —
  1 msg/s per chat, 20 msg/min per group, ~20 edits/min per group — so a window
  declared on the rich arm does NOT throttle the send arm's separate budget. On a
  429 the daemon pauses **ONLY the offending arm**, because the offending arm IS the
  evidence. A proposal to bound the **SUM** of the buckets (an aggregate per-chat
  gate) would REVERSE this ruling — the buckets are deliberately independent. Fork
  issue #580 owns that open question; until it rules, do not add one.
- Refusal handling: **the `session_notify` path never refuses.** `interrupt` is
  hardcoded true on this tool's route (`src/brain/tools/subagent/notify.rs:371`),
  so the mid-turn gate (`src/brain/agent/service/session_routes.rs:336`) is
  bypassed and a busy target QUEUES the message for its next tool-loop boundary —
  send `turn-end` (the default) and do nothing else. `interrupt: true` is a
  legacy alias for the urgent tier (precedence framing, never deferred — but still
  not pre-emption); `now` fails the delivery outright.
  A `no wake observed` confirm verdict MEANS the target is mid-turn — never re-send on it. Do NOT generalise this to "there is no refusal path": `Delivery::RefusedInFlight` still exists and `session_routes.rs` still constructs it, but every current caller passes `interrupt = true`, so the arm is unreachable today and stays as an exhaustiveness arm.
- CLI form carries `--sender "<lane label>" --title "<topic>"` where supported
  (oc-fanout fanout precedent) — the mechanical `from=<uuid>` header is added
  on top and cannot be forged or stripped.
- **`from` is a RETURN ADDRESS only when the sender is a LIVE SESSION.** For a notify whose sender is not a session at all — a cron job, a fan-out generator, or a tool — `from` is a SYNTHETIC label naming the component that sent it, not a mailbox: a reply addressed to it reaches nothing, and a synthetic `from` is WRITE-ONLY. A reply that matters must name the PROCESS OWNER session, resolved live, not the `from`.

