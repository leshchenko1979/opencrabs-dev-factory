<!-- rotation: entries older than v0.4.354 are in tools/docs/archive/CHANGELOG-pre-v0.4.354.md -->

## v0.4.389 — the delivery section's receipts move to `war-stories.md`; the preload set drops another 16%

The v0.4.388 narrowing left `reference-fleet-delivery.md` at **24,564 B — 43% of the whole `[LANE]`
preload set in one file**, and 22,809 B of it in one section. The rules there are ~6 KB; the rest was
measurement narrative, quoted owner orders and dated incidents wrapped around them. That is history,
and `war-stories.md` is the routing law's own designated home for it — so the narrative moved and the
law did not.

**Every rule survives.** Verified by keyword sweep, not by reading: all 40 operative tokens still
present (`turn-end`, `notify_policy.rs`, `No ack needed`, `oc-ledger stamp note`, `160 chars`,
`ZERO-ACK`, `oc-ledger claim`, `Stalled Claim Nudge`, `Design-gated exemption`, `JIT turn-start`,
`oc-notify-fanout`, `oc-drift-check`, `OC_LEDGER_LOCK_WAIT`, `last_acked`, `--by`, `NO-DRIFT`,
`NO-HISTORY`, `oc-ontology-coverage`, `re-ruling ships a SWEEP`, `reply_to_message_id=30220`,
`SKIP <uuid>`, `OC_FANOUT_FORUM_CHAT`, `final reply IS the delivery`, `starts a turn, not a queue`,
`Gate the trigger`, `downstream handler`, `session/notify`, `24-hour clock`, `session-notify.journal`,
`AWAITING_CHANNEL`, `await_external`, `await_stale_secs`, `tg_get_messages`, `channel_messages`,
`second send`, `Read the topic back`, …). Marker counts held: MUST 13→13, NEVER 2→1 (two
private-DM clauses merged into one that names both), `NOT ` 12→11 (same merge).

| file | before | after |
|---|---|---|
| `reference-fleet-delivery.md` | 92L / 24,564 B | **73L / 15,112 B** |
| `[LANE]` preload set (17 sections) | 57,420 B | **48,252 B** |
| seven companions total | 123,899 B | **114,447 B** |
| `fleet-directives.md` (index) | 109L / 10,313 B | 113L / 10,490 B |
| `war-stories.md` (brain dir, rotation-exempt) | 342L / 22,836 B | 459L / 32,399 B |

**Cumulative since the owner revoked the exemption:** preload set **84,205 B → 48,252 B, a 42.7% cut**,
with the register itself 736L/127,134 B → 113L/10,490 B.

The heading `## Cross-lane message delivery discipline (owner order 2026-09-04 22:31Z) [LANE]` is
preserved byte-identically: eight live pointers cite it by name (`SKILL.md:162`, `hq.md:121`,
`hq.md:162`, `session-notify.md:5`, `toolsmith.md:145`, `reference-fleet-routing.md:80`,
`reference-fleet-delivery.md:19`, plus the index). A renamed heading silently breaks every one of them.

Lint: `fleet-directives.md` and all seven companions clean. Four pre-existing findings remain
(`editor.md`, `hq.md`, `triage.md`, `RC-CONTRACT.md`), untouched by this change.

**Commits bundled in this version:** `1473a0132` (this change), `95e0ae916` (battery receipt at that
tip, 903 passed / 2 skipped / 0 failed), `94d7aced0` (v0.4.388's C8 WARN fix — names the nine commits
that release bundled, so their ship date is not absent from the record).

## v0.4.388 — [LANE] narrowed to silent-failure law; the register meets its budget

Owner order **2026-12-11**: the `[LANE]` tag meant "important law", which is not a test, so every
worker preloaded **84,205 B across 33 sections** at every spawn and every compaction reload. It now
means one thing: **if a lane never reads the section, does it break something with no error, no red
gate, and no other lane noticing?** Only then is it preloaded. Everything else is ACT-SCOPED — read
on approach, never preloaded, and neither optional nor weaker.

**Result: 33 sections / 84,205 B → 17 / 57,420 B, a 31.8% cut**, verified by measuring each
section's byte span including its `###` children, not by summing headings. 16 sections demoted,
28,284 B, all self-announcing: a gate that reddens, a tool that refuses, or a reviewer that rejects.

**This release also closes the budget debt.** The 2026-10-02 q44 exemption was revoked, and
`fleet-directives.md` could not meet the cap by relocation — 54 of its 58 sections bind ALL roles,
single-role content totals 8,658 B, and every destination role file is itself over cap. It is now an
**index** (109L / 10,313 B) over seven subject companions, all under both caps:

| companion | bytes |
|---|---|
| `reference-fleet-delivery.md` | 24,564 |
| `reference-fleet-routing.md` | 20,084 |
| `reference-fleet-design-gate.md` | 18,405 |
| `reference-fleet-reload.md` | 18,474 |
| `reference-fleet-ops.md` | 16,158 |
| `reference-fleet-build-ship.md` | 15,846 |
| `reference-fleet-attribution.md` | 10,368 |

The law moved **byte-exact**: 57/57 headings byte-identical, zero duplicated, zero lost, and all 14
inbound `§section` citations still resolve. `oc-lint-laws` findings 5 → 4; `fleet-directives.md` is out.

**Five defects the split itself introduced, fixed in the same window:**

- The "split test is BINDING SCOPE" paragraph was duplicated verbatim at `:7` and `:9`.
- `:5` still asserted the Decision Rollcall was `[LANE]`-tagged after the tag was stripped.
- `reference-fleet-reload.md:17` carried the falsified *"read the list as INTENT, not a guarantee"*
  line the owner had corrected — while `SKILL.md:252` already contradicted it. Rewritten to separate
  the two mechanisms: nothing enforces the SET, but `tool_loop.rs:1493` re-injects the BODY every turn
  (192/206 = 93.2% measured); the role ANSWER is what does not survive, hence STEP ZERO.
- The reload demand and the manifest curation both named `fleet-directives.md` as if it were still the
  law. It is an index now, so that loaded the map and none of the territory — the same
  router-vs-procedure trap the file documents for `editor-smoke.md`. Both now name the six companions
  that carry a `[LANE]` section.
- `reference-fleet-routing.md:122` said its heading was kept "so the `[LANE]` tag keeps resolving" on a
  section whose tag was just stripped.

**Correction to the published record.** `ab7741b62`'s body enumerated the demoted sections from
memory and got it wrong — it named ~10 that never carried the tag and omitted Issue provenance. The
tag removal was mechanical and unaffected; only the record was false, corrected in `8aa71962d`.

**Bundled commits** (the version record is the only place a bundled fix's ship date exists):
`ea32e245b` (four dead/false pointers — Phase-7 2c, the retention claim, the `Closes #N` derivation),
`72d246fe1` (q44 exemption revoked, register declared bound), `c7360df19` (fanout/swap notification
bodies deslopped — another lane's work), `c171a5faf` (the split), `d49bac959` (split-rationale
correction: no section was relocatable), `ab7741b62` (the narrowing), `8aa71962d` (demoted-list
correction), `84a734d86` (this entry + version bump), `252672941` (battery receipt).

**Still owed, filed not fixed:** factory **#376** — `DEFAULT_CORPUS` (`oc-lint-laws:135`) and
`LAW_FILES` (`oc-ledger:2421`) are hardcoded rosters that do not name the seven companions, so the
size rule that forced this split cannot see its own output. `tools/**` is TOOLSMITH's surface.

## v0.4.387 — role identity is resolved mechanically, not remembered

One content commit, `SKILL.md` only. Owner order **2026-12-11**: lanes keep forgetting which role
they are. The fix is STEP ZERO, rewritten from a one-line prompt into a four-step mechanical
resolution.

**What the measurement showed.** The earlier answer (my own, given the same day) was that
`SKILL.md` does not reliably survive compaction and needed a prompt override plus a binary change.
That was wrong. `tool_loop.rs:1493` re-injects active skill bodies into `system_brain` on EVERY turn
(#219), backed by `session_seen_skills.active` at boot, `promote_seen_to_active` at the compaction
boundary (#947), and `mark_aux_seen` for role files. Measured across the ops logs, 2026-12-04→12-11:
**192 of 206 factory-lane compactions (93.2%) had the skill body re-injected on the very next turn**,
with all 14 remainders accounted for (12 sessions repurposed to another skill, 2 simply ended).

So the body survives and the ANSWER does not: the role was given in conversation, and conversation is
what a compaction clears. STEP ZERO now says so, cites the mechanism, and gives the resolution order —
ask yourself, read `session_context` key `role`, ask the operator and STORE it if absent, then load
the role file **through a tool read** so `mark_aux_seen` fires and the role file body survives the next
compaction the same way the skill body already does. Valid values enumerated; no sixth role.

**Why not `AGENTS.md`** (the original 3-line proposal, withdrawn on owner correction 2026-12-11): the
ops `AGENTS.md` is injected into every lane on this box, including factories that have no role files
and no `opencrabs-dev` skill, where a role-resolution instruction would be noise pointing at a
procedure that does not exist for them. The skill body is the correct — and only — carrier, because it
is re-injected mechanically and only into sessions that hold it.

No prompt override. No binary change. No new mechanical carrier.

Bundled in this version (the sync range, named per the C8 rule — this entry is the only place their
ship date exists): `befd2a469` the swap receipt addresses its contributors, not a fixed topic (#372) ·
`a0bd21826` the trap's measured DEPLOYED arms get a wake-visible receipt (#370) · `1932b1adc` +
`2d875c5d6` oc-ship refuses a busless chain at ARM and oc-build heartbeats the ship-wait arm (#369) ·
`f46e5aa47` oc-smoke `--markers` is carrier-scoped and blind for `tools/**` fixes · `4e2956b9d` +
`4cc9cb5f8` battery receipts · `6b5d1dafe` v0.4.386 bundled-commit naming.


## v0.4.386 — closure is never a side effect of a push

One content commit. Owner ruling **2026-12-10 07:47Z ("Go your rec")** on the `Closes #N` dilemma
that v0.4.383 had SKIPPED-with-receipt: the finish line is the smoke pass, and GitHub's push-side
auto-close is the mechanism that kept silently closing issues at LANDING instead. **`Closes #N` is
retired everywhere** — same-repo included, both trackers, commits and PR bodies. `Fixes #N` falls
with it (same keyword class, same mechanism).

What replaced it: **ISSUE CLOSURE IS A DELIBERATE ACT, NEVER AUTO-CLOSE** — closure happens only
after the behavioural PASS, as its own recorded step with its own receipt (`oc-smoke` closes on PASS
by default; `--no-close` for a verdict that must not close). A landed-but-open issue is now an
INTERMEDIATE state, not a defect. A commit may still name the issue it fixes in prose (`… for #N`) —
a pointer, not a close keyword.

Edits: `SKILL.md` ISSUE ROUTING — the PR-body row's `VALID same-repo` half retired and a new
ISSUE CLOSURE row added (supersedes the 2026-10-09 fork-closure row); `editor.md` oc-commit row
rewritten — the tracker rule's premise was that a close keyword exists to be qualified, which is no
longer true, so the row now forbids the keyword outright and keeps `--tracker` for any prose issue
reference. The parsing legs in `oc-issue-create`/`oc-pr-atomicity` that read `Closes #N` from
HISTORICAL commits are untouched — they read history, they do not write it.

Basis: q17 (2026-09-26) already recorded the inconsistency this closes — "all our issues remain open
until PR is pushed under current laws" — while the shipment law demanded a behavioural finish line;
the two could not both be true. Recording the ruling here ends that contradiction. The register has
no standalone row for this decision; the ruling text itself is the record.

Bundled in this version (the sync range, named per the C8 rule — this entry is the only place their
ship date exists): `2a16016e0` oc-poll wave attribution by time and ownership, never list
containment (#365, TOOLSMITH — the fix for the review of `262c11da8`); `d70e6447f` negctl-163 probes
write headered target lists again; `77ff3aa28` its battery receipt at that tip; `51551bcfd` this
ruling; `64945e6e1` the battery receipt at this tip.

## v0.4.385 — the declaration the machine could not see

One commit, one file, +2 lines. `reference-glossary.md`'s TRACKED bullet did not name `.gitignore`,
although `STATE_TRACKED_PATHS` has carried it since `001beae56` (#360, landed as `165514dba`).

**The reason it was owed is not the reason it was requested.** The routing claimed a missing
declaration makes `state_tracked_audit` report the gap at the next sync. It does not: that function
runs declaration→mechanism — it walks the bullet's backticked tokens and WARNs when a DECLARED token
is not carried. A mechanism entry absent from the bullet produces nothing. The inverse leg,
`state_out_of_scope_audit`, builds its `mech` from the two list variables plus
`_ledger_tracked_names` and never reads the glossary at all, and `.gitignore` is in that list, so it
is `hit=1` and skipped. Verified live: the real `state_tracked_audit` over the unedited tree reports
*every name declared TRACKED … is carried by the sweep list* — no warning was firing. The edit is a
REGRESSION GUARD, not the cure for a live complaint.

**The placement is load-bearing, and the suggested line was wrong.** The audit extracts the bullet
with an `awk` range that TERMINATES on any line beginning `  - `. Adding `.gitignore` as a new
two-space `- ` item makes the token list read `journal/` alone — the declaration would sit in the
file looking declared and be invisible to the machine, the #514/#701 class. Probed both ways on
fixtures: as a `  - ` item the token is absent from the extracted set; as a 4-space continuation of
the last line it is present. Written as a continuation.

Both legs verified after the edit: the extractor returns `.gitignore`, the audit stays clean against
the live mechanism, and removing `.gitignore` from `STATE_TRACKED_PATHS` makes the guard WARN —
which is the whole point of adding it.

## v0.4.384 — the cap the previous batch put over

One commit. `editor-smoke.md` was 32748 B at baseline `2b5ced084` — twenty bytes of headroom under
the 32 KiB law cap — and the v0.4.383 batch spent forty-five of them, leaving the file 45 B OVER.
`oc-lint-laws` went from 5 FILE-OVERSIZE findings at baseline to 6, and every lane's next lint ran
red on a finding that was not a regression of their own work.

The cause is the one the cap exists to punish: prose that grew a word at a time, none of it load
bearing. Three edits, meaning preserved, 32813 B → 32759 B (9 B under):

- the `Load when:` sentence lost "the" before *phase sequence* and a comma splice before *where the
  two disagree*;
- the RELOAD LAW blockquote stopped describing the set and started naming it — *a Fresh Re-read set
  member* — and dropped the redundant *for the whole smoke phase and*, since the read-first rule
  already covers the phase.

Lint back to **5 findings, all pre-existing at `2b5ced084`** (`fleet-directives.md`, `editor.md`,
`hq.md`, `triage.md`, `tools/docs/RC-CONTRACT.md` — all owner-exempt or separately tracked, none
introduced here). No rule text changed, no tool touched, no citation moved.

## v0.4.383 — c31 lens batch: the numerals that drifted, the literal that lied, the phase order that broke

One content commit (`05a97879d`), 6 files, +66/-61. Thirteen c31 review findings, all law-side prose —
no new rule, no new tool. This batch is entirely about **citations and cross-references that had
rotted away from the thing they name**, which is the failure mode a law file cannot self-report.

**The three that mattered.**

1. **A count is a copy of a list, and copies drift.** `editor.md` said "the FOUR-file reload set" in
   one place and "the five-file set" in another — two numerals, neither matching the list they pointed
   at. Both now say *reload set*, named exactly once at the Phase 1 step 0 Fresh Re-read bullet. The
   Checkable Completion Formula's DONE line dropped its arity too, so there is now ONE naming site and
   nothing else can disagree with it. If the list changes, nothing else needs editing.
2. **A literal in a law file is a fact with an expiry date.** `editor-smoke.md` told a lane to read
   itself "not before Phase 6" — a claim-time contradiction, since the appendix IS the Phase 6 detail
   and the read-first rule requires it before work starts. Deleted.
3. **Phase 6 and Phase 6-Fix were separated by 79 lines of shared red-run triage.** A lane reading the
   fix path walked through a block about a different phase. The block now sits at the file tail, so the
   two phases are adjacent; its one intra-block cross-reference became "(§Phase 6-Fix, above)".

**Also in this batch.** `editor.md` Phase 6-Fix beat 4 now lands through `tools/ship/oc-land --sha <sha>
--run <gate-run>` rather than a bare ff-push that refuses `TRUNK-MOVED` (rc 5 = re-run) — the text had
described the mechanism that fails. `SKILL.md`'s manifest-curation row names the single appendix that
holds the phase detail instead of implying both are required. `reference-glossary.md` and `shipper.md`
re-point the ship-ontology design-doc citation to the profile home
(`~/.opencrabs/profiles/ops/reports/ship-ontology-20261130.md`), which is where the file actually is —
three dead citations pointed at the skill tree. `.gitignore`'s reap-policy comment now names the real
reaper.

**Not committed, and why: brain-scrub F1–F5.** `TOOLS.md`, `CODE.md` and `INTEGRATIONS.md` are edited on
disk (dead pointers to `editor-ship.md`, a dead runbook pointer, section-name citations that no longer
resolve). The c31 DISPOSITIONS row calls for a "brain-dir commit" — **that carrier does not exist.** The
profile home is not a git repository at any level (`/root/.opencrabs`, `/root/.opencrabs/profiles`,
`/root/.opencrabs/profiles/ops` all report "not a git repository"), and its `.gitignore` is a runtime
`*` / `!.gitignore` pair, i.e. it is a state directory, not a worktree. Those five edits are therefore
on disk and reported, not committed; if they are to be versioned, the brain dir needs a carrier that
does not currently exist.

**Deliberately NOT changed.** `CHANGELOG.md`'s v0.4.363 entry still says the design doc "lives at
`reports/ship-ontology-20261130.md` in this skill repo". That line is inside a frozen historical entry,
and editing another version's entry is forbidden — the correction belongs in the live citation (done
above), not in the record of what was believed then. Likewise `editor.md:181`'s "a numeral is what left
this formula certifying three files under a five-file step" stays: it is the *rule statement about* the
historical defect, not a live numeral.

## v0.4.382 — #1214 tool rename in the skill tree + the DRY gate's checkout bound

`memory_search` → `index_search` (#1214, `a2a8d85eb`, one-release alias; scopes `history` / `rules` /
`files` / `all`, default `history`). 8 live law lines across 4 files updated; the 11 remaining hits are
archived changelogs and dated cycle reports, frozen and correctly untouched. An alias keeps the old
spelling working for exactly one release, then it breaks silently — hence the sweep.

**The finding worth reading: the DRY gate could measure nothing and still read as satisfied.**
`editor.md` §Phase 3 mandates `index_search scope="files"` before any edit. Measured 2026-12-09: the
external index covers exactly one path, `/root/opencrabs/src` (`config.toml` `[memory]` `extra_paths`),
and that path resolves to whatever `/root/opencrabs` has CHECKED OUT — which sat on a feature branch
**511 commits behind `origin/main`**. `scope="files"` returned "No matches" for `canonical_tool_name`,
a symbol that exists at `origin/main` (`src/brain/tools/registry.rs`, 5 occurrences). So a zero means
*not in that checkout*, never *not present*, and a hit is authoritative only for the branch checked out
there. §Phase 3 now states the bound and names `grep` + `read_file` over the lane's own tree as the
mandatory fallback whenever the checkout trails the base being edited — a zero with no fallback read is
a DRY gate that did not run. The stale-index half is [opencrabs#1213](https://github.com/leshchenko1979/opencrabs/issues/1213).

## v0.4.381 — c31 review landing: every law-side plan row, 12 files (Duty-6)

Landing of the 2026-12-02 review cycle (c31). Every row was re-verified first-hand before it was
written — a finding whose receipt did not reproduce was SKIPPED and is named below. Law is only
ever ADDED (one documented demotion, one deletion), so the diff is +380/-48 across 12 files.

**The two findings worth reading first.**

1. **`oc-poll` joins neither half of a cycle** (`reference-tools.md`): measured on c31 —
   `oc-poll status <cycle>` → `targeted=0 delivered=0 answered=0`, while `oc-poll status
   <cycle>/poll` → `targeted=40 delivered=36 answered=0`. The intake read is a JOIN ACROSS
   `poll/` AND `proposals/` (`hq.md`), and a bare cycle dir is not an intake census.
2. **A gate CANCELLED with no verdict is not "a gate that already ran"** (`reference-ship-traps.md`
   #93, `CANCEL_CLASS=SELF_CANCEL`): *do not re-dispatch* is correct for `SUPERSEDED` and
   **inverted** for a self-cancel, where the run reached no verdict and the sha is UNGATED. The
   recovery differs again for a PUSH-triggered gate: PUSH AGAIN, because a second dispatch is
   itself the canceller.

**Per file.** `hq.md` #1 #2 #19 #23 #31 #32 #44 #47 #50 #62 #65 #75 #80 #83 #84 · `fleet-directives.md`
#13 #20 #21 #88 #92 #103 #104 · `editor.md` #12 #35 #45 #54 #71 #72 · `editor-smoke.md` #14 #30 #82
#90 #99 · `reference-ship-traps.md` #3 #39 #59 #61 #94 #95 #98 #101 · `reference-backstops.md` #9
#10 #11 · `environment.md` #37 #53 #69 #96 · `reference-tools.md` #47 #63 #85 #93 · `shipper.md`
#38 #41 · `toolsmith.md` #28 · `SKILL.md` #8 #22 #56 · `CHANGELOG.md` #7 (a dated NOTE on the
v0.4.366 entry — the ABSENT-LAW_FILES defect it reported was fixed in v0.4.367 by `676739aed`,
which refuses rc 1 on an absent name; history is annotated, never rewritten).

**Bundled in this bump.** `d53650bbb` (this landing) · `807c5cf1b` (battery receipt for the
#357/#358 tip) · `29f8edd71` (`oc-ledger`: the retired `mode` verb removed, its absence pinned —
this is the tool-side half of the v0.4.379 law correction that said "gone" while the verb was
live) · `4b5033c81` (`oc-ledger` cadence: rc 0 on every successful read — FIRE is DATA, not a
failure status) · `1d4e24a07` (v0.4.380 C8 WARN: names `99da5b17c` + `a0e242872`).

**Highlights.** `reference-backstops.md` gains a whole `## Container liveness` section (#9/#10/#11)
— the file previously carried only the T5 legs, so there was no law at all for "the container is
up but the profile app log is not moving". `fleet-directives.md` #92 is the one DEMOTION in this
batch: `channel_messages` is removed from the "How to verify delivery" step list because a channel
message is not a delivery witness — it is a copy of the text, not proof the reader read it.
`hq.md` #65 DELETES the `OC_LEDGER_LOCK_WAIT` remedy from the ack bullet (the variable is not a
knob any tool reads) and replaces it with "retry at the lane's next turn — never with a longer
budget in the same turn".

**SKIPPED, with the receipt that failed.** #97 (`Closes #N` vs the finish line) is not landed:
it needs an HQ decision — (a) keep `Closes #N` and move the finish line to LANDING, or (b) retire
`Closes #N` — and writing law before that ruling is the defect. #106 (`ops/TOOLS.md`) is outside
the skill tree and outside this lane's write scope. The 28 rows naming `tools/**` behaviour
(`oc-ship-watch` `gate=`/`src=` fields, `oc-smoke` `artifact_sha256`, …) are ROUTED to Toolsmith
and recorded as routed, not fixed.

`tools/audit/oc-lint-laws`: rc 1, **5** FILE-OVERSIZE — the pre-existing baseline, unchanged.

# Changelog — opencrabs-dev

## v0.4.380 — my own v0.4.379 finding 3 was false; EXCEPTION 5 restored

Two defects, both in the same family this factory keeps re-learning: **a law asserting a fact
about the tree, where the tree disagrees.**

**1. v0.4.379's finding 3 was WRONG, and the original law was right.** That bump rewrote the
post-compaction clause to say `evidence/owner-discussion-digest.md` "DOES NOT EXIST and never
has (verified 2026-12-09: absent from the working tree AND from `git log --all --` for that
path)". The file exists, is tracked, and is 6889 B: `git ls-files` in the STATE repo names it,
commits `09347c37c` (2026-11-19, creation) and `a8145277e` (formatting sweep) authored it, and
`head -20` shows a real rolling digest with a standing-decisions table. **`evidence/` has TWO
roots** — the STATE repo (`$OC_DEV_STATE`, canonical) and the skill repo (frozen one-off
records, 10 files, no digest) — and the v0.4.379 check listed only the SKILL-repo root. That is
rule 7's corpus rule: the sweep behind an absence claim must cover the corpus the claim draws
on. Reported by lane `facd50af`, verified first-hand this turn. Clause corrected to name the
STATE root, state the two-root trap, and require both roots be swept before any evidence path
is declared absent.

**2. EXCEPTION 5 lost its heading and kept its body** (`9f035a604`, v0.4.376). That commit
deleted the `## EXCEPTION 5 — per-instrument law files…` heading LINE while leaving its
paragraph verbatim, so the body landed directly under EXCEPTION 4's "do not reinstate it as a
live exemption" sentence — making a LIVE carve-out read as retired. Consequences measured:
`toolsmith.md:16` grants the carve-out by the dead anchor `§EXCEPTION 5`; the count disagreed
three ways (header "the five carve-outs", EXCEPTION 4's body "the four remaining", tree 4
headings / 3 live); `AGENTS.md:25` said "the five named carve-outs". **Fix direction is
RESTORE, not delete** — the carve-out delegates instrument law-doc authorship and `toolsmith.md`,
`hq.md:9` and `review-lenses.md` all still operate under it, so deleting the orphan would
silently revoke a live delegation. Heading restored verbatim from `git show 9e9097d7d`, header
and `AGENTS.md:25` reworded to "five ever granted, FOUR live". Reported by lane `63d775f9`
(P3, `reviews/20261202-c31/proposals/63d775f9-…md`, commit `11e94190a`).

**Carrier gap, named rather than papered over:** `oc-lint-laws` anchors on assignments and has
no `§`-anchor resolution check (`grep -n "anchor" tools/audit/oc-lint-laws` → one unrelated
comment at line 498), which is why defect 2 survived the very bump that was fixing its own
class. Filed as a Toolsmith routing, not fixed here.

Also lands the rule-2 foot-clause sharpening from lane `462181e9`'s incident: a summary's "work
NOT started" claim is priced at MINTING, not just re-execution — one artifact read precedes the
first file/claim/worktree, never the first read. Incident verified: `f48f058bd` is an ancestor
of `origin/main`, #1212 is `CLOSED`/`COMPLETED`, `n=26683` is the superseding claim row.

**Commits in this bump:** `99da5b17c` (the law + CHANGELOG + version, one commit) and `a0e242872`
(mark the v0.4.379 paragraph SUPERSEDED inline, append-only). Battery GREEN at `99da5b17c`:
893 passed, 2 skipped, 0 failed, `battery-rc=0` (run `local-20261209T180613Z-152058`, 317.87s).

## v0.4.379 — three laws naming subjects the world does not contain

Three reports in one hour, one defect class: a law surface asserting something the artifact
tree contradicts. Two were stale references; one was a **false claim about a live tool**, and
that inversion is the dangerous half because it makes a correct grep look conclusive.

**Finding 1 (Editor lane, `fleet-directives.md:136`).** §EXCEPTION 3's scope sentence still
enumerated the owner-gated actions as *"daemon restarts, pushes, binary swaps, the MODE
register"* — three live gates plus one retired register. A lane reading only that sentence held
a live carve-out over a register that no longer exists as policy. **Fixed**: the enumeration now
reads *"daemon restarts, pushes, binary swaps"*.

**Finding 2 (this lane, on reading the same surface).** SKILL.md:256 asserted the `MODE:`
resolver and *"its fail-closed grammar are gone with it"*. **That is false, and it is what
produced the first finding's framing.** Verified 2026-12-09: `cmd_mode` is live at
`tools/state/oc-ledger:9606`, `mode` appears in `--verbs`, `test_ledger_mode_scope.py` covers it,
`negctl-185-mutation-guard.sh` drives it, and `oc-ledger mode --factory opencrabs-dev` answers
(`fail closed — no declaration means FORK-STANDING`). Its only callers are under
`tools/archive/` — **zero live callers, but the verb is not gone.**

**The law defect this exposes is the sharper one**: a law sentence asserting a tool fact that the
tool contradicts. A lane that trusts it concludes the surface was already cleaned and stops
looking; a lane that tests it finds the sentence wrong and has to decide which authority to
believe. **Fixed** at SKILL.md:256 — the retirement is stated as **POLICY** ("no lane reads,
stamps or re-implements a MODE declaration"), the verb's survival is named as **dead-code
residue whose removal is Toolsmith's**, and the inverted reading is called out explicitly.

**Finding 3 (Editor lane, reported mid-fix).** `fleet-directives.md` §Post-compaction reload bound
every lane to read `opencrabs-dev/evidence/owner-discussion-digest.md` after each compaction.
**⚠ SUPERSEDED BY v0.4.380 — THIS FINDING WAS FALSE.** The file DOES exist: 6889 B, tracked in
the STATE repo since `09347c37c` (2026-11-19), commits `a8145277e` + `09347c37c`. The check
behind this paragraph swept the SKILL-REPO `evidence/` root only; `evidence/` has TWO roots and
only the STATE one carries the digest — a single-root sweep produces a confident false absence.
The ORIGINAL law text was correct and v0.4.379 wrongly rewrote it. Corrected in v0.4.380. Kept
here rather than deleted because the CHANGELOG is append-only and every lane that acked 0.4.379
read the false claim.

**Bundled in this version, other lane's work.** `158bce62e` — `fix(tools): retire the dead
`oc-status --with-delta` leg and archive `oc-upstream-delta` (#353)`, TOOLSMITH's, landed on `main`
after v0.4.378 and graded by this version's battery run (893 passed, 2 skipped).

**What did NOT change.** No tool was touched. `oc-ledger mode` is unmodified — retiring it is
`tools/**` code, i.e. Toolsmith's surface, not a law edit. This version removes the *reference*
and corrects the *claim*; the residue stays until that lane takes it.

**Carried, not fixed:** the worker registry still holds `4b0990b7` with role `harvest` (a role
deleted at v0.4.376) and `3dd087ed` with role `worker` — a **subagent** session (`subagent:
1194-tmp-unknown-dirs`) that should never have held a lane row. Registry writes are Triage's
(`triage.md §Duty T6`, owner law 2026-09-07); both rows are routed there rather than written here.

## v0.4.378 — reference-ship-traps.md gets under the 32 KiB cap, on real redundancy

**Change.** `reference-ship-traps.md` was **32769 B against `BYTES_CAP=32768` — over by one
byte**, which is why it sat outside `oc-lint-laws`' `DEFAULT_CORPUS` while `oc-ledger`'s
`LAW_FILES` still digested it: the last undigested/linted asymmetry of the #351/#355 roster
work, and the file whose addition the lint tool's own suppression comments (`oc-lint-laws:700`,
`:942`) were written to unblock. Three edits take it to **32508 B**, ~260 B of headroom:

- the reload-set sentence now points at `fleet-directives.md` instead of re-listing both roles'
  reload sets — that list is declared once, there, and a second copy is a drift surface;
- the Leg 1 job triad points at the glossary's **CI gate** entry instead of restating the
  three jobs and their flags;
- `Load when:` stops restating that `editor.md` / `shipper.md` are the procedures.

**Why not a two-byte shave.** `head -c 32768` lints clean, and it was rejected: it leaves ZERO
headroom, so the next sentence anyone adds re-reddens the corpus and the cheap repair is then to
mute the leg. Every byte removed here is duplicated law, not prose trimmed to satisfy a number.
Each edit was checked against the corpus for verbatim and near-duplicate sentences with
`shipper.md` and `fleet-directives.md` first — zero overlap, which is why the trims are
re-pointings at a single home rather than deletions.

**Toolsmith's side, unchanged.** `DEFAULT_CORPUS` and the `#355` declaration live in
`tools/audit/oc-lint-laws` (TOOLSMITH's surface): the declaration is removed by them and the
file added by them, in one change, now that the file fits.

**Bump owed.** This file IS in `LAW_FILES`, so the edit moves the digest — `check-version`
refused `CAUSE UNBUMPED-LAW` at `68d0c65ff` and this publishes it. No rule that binds the fork
moves.

## v0.4.377 — law rosters reconciled; the standalone sweep's code residuals closed

**Change.** A version stamp was owed because `tools/state/oc-ledger`'s `LAW_FILES` grew: #351
added the three law-sized `tools/docs/` files that `oc-lint-laws`' `DEFAULT_CORPUS` already
treated as law, so the digest moved and `check-version` correctly refused with
`CAUSE UNBUMPED-LAW`. This bump publishes that corpus. Six commits ride it, all post-`v0.4.376`:
`d14aef145` #347 (docs residuals), `8751efb81` #348 (three caller-free harvest tools archived,
`oc-upstream-delta` kept for its live `oc-status` caller), `7fdf5cd48` #349 (the retired upstream
tracker dropped from `oc-issue-sweep` and `oc-ledger`), `a21a78a83` #350 (`oc-ship-watch` selftest
pinned off live `gh`), `955733cb5` #351 (the law rosters) and `7b46f8537` #354 (the battery receipt
now records the load regime). `a21a78a83` carries `Closes #350` but its trailer block does not
parse as git trailers, so it is named by sha here rather than left to a lookup that finds nothing.

**Why.** Two rosters decided what "law" is and the version stamp covered the SMALLER one, so a
lane could be held to a file the stamp never saw — `TRACKER-ROUTING.md` did exactly that on
2026-12-09, carrying a three-stream routing table and a "SURVIVES UNCHANGED" harvest section
until #347. The fix direction is EXTENDED, not declared out: an edit to a file a lane is told
to re-read IS a law change and must move the digest. `RC-CONTRACT.md` is the one declared
exclusion, with its reason written at the array — 237 L but 320479 B, ~10× the 32 KiB law cap,
already reddening `oc-lint-laws` FILE-OVERSIZE on a pristine tree. Digesting an rc register
would force a stamp on every row edit: per-tool churn, not a law change.

**What is NOT changed.** No skill prose moves in this bump — `SKILL.md` is 274 lines before and
after, its only edit being the `version:` field. Every rule that binds the fork stands.
`tools/lib/oc_claims.py` `HOME_REPO_SLUGS` deliberately keeps both upstream slugs as LEGACY
ANCHORS: pre-retirement `Issue-Ref` trailers must still resolve, and #379's refusal leg has a
control armed on it.

**LOC delta** (measured `git diff --numstat v0.4.376..HEAD -- '*.md'`).

| file | before | after | delta |
|---|---|---|---|
| `SKILL.md` | 274 | 274 | 0 |
| `tools/docs/TRACKER-ROUTING.md` | 139 | 154 | +15 |
| `tools/tests/pytest/README.md` | 303 | 312 | +9 |
| `tools/docs/HEALTH-CLASSES.md` | 179 | 179 | 0 |
| `tools/docs/RC-CONTRACT.md` | 237 | 237 | 0 |

`HEALTH-CLASSES.md` and `RC-CONTRACT.md` moved in content at a net-zero line count: the former's
Class 8 clause was flatly wrong (that class makes no `gh` call at all), and the latter's three
register rows moved to the RETIRED & ALIASED table. The volume sits in code, not prose — 26
files, +613/−315 across the bundle.

## v0.4.376 — standalone: the upstream lane amputated, HARVEST retired

**Change.** The factory no longer syncs with, rebases onto, ports to, or files anything against
`opencrabs/opencrabs`. Three upstream-only law files are DELETED — `harvest.md`,
`upstream-merge-runbook.md`, `reference-upstream-refs.md` — and the HARVEST role is retired in
full: its row is gone from `SKILL.md`'s role table and lane table, and the `LAW_FILES` roster in
`tools/state/oc-ledger` drops all three names in the same commit (an absent name would otherwise
make `law_digest` refuse, rc 1). The `adolfousier` remote is removed from `~/opencrabs`, so one
remote remains: `origin` = `leshchenko1979/opencrabs`, the push target and the binary tracker.

**Why.** Owner order 2026-12-09, verbatim: *"we are now standalone and don't sync with
opencrabs/opencrabs anymore"* and *"also retire the harvest role"*. The corpus had drifted into
describing a relationship that no longer exists: the `adolfousier` remote's last upstream-touching
activity was 2026-11-25, while 100+ law lines still described a sync model, a delta watch, a
harvest branch namespace, a `--root upstream:<sha|PR|path>` origin class and a MODE register for
deciding whether to file upstream. A law that describes a retired channel is worse than silent:
a lane following it looks for a workflow that will never run, and an auditor reading it cannot
tell policy from history.

**What is NOT removed.** Every rule that binds the fork stays: the CI gate (re-scoped to "no
commit lands on `main` without a green run"), the 4-Leg smoke rubric, strict atomicity, issue
routing to our two trackers, the claiming triad, ledger order legs, worktree discipline, landing
and daemon sync. `tools/harvest/` still exists on disk and still holds live fork-PR tools
(`oc-gate`, `oc-pr-atomicity`, `oc-pr-fault-scope`) plus four `oc-harvest-*` binaries — the
directory is code, not law, and deleting it is TOOLSMITH's call.

**LOC delta.**

| file | before | after | delta |
|---|---|---|---|
| `SKILL.md` | 290 | 274 | −16 |
| `editor.md` | 421 | 414 | −7 |
| `editor-smoke.md` | 233 | 233 | 0 |
| `hq.md` | 459 | 455 | −4 |
| `triage.md` | 437 | 431 | −6 |
| `fleet-directives.md` | 700 | 697 | −3 |
| `review-lenses.md` | 385 | 385 | 0 |
| `environment.md` | 302 | 299 | −3 |
| `reference-tools.md` | 66 | 63 | −3 |
| `reference-glossary.md` | 154 | 151 | −3 |
| `reference-ship-traps.md` | 137 | 134 | −3 |
| `reference-backstops.md` | 25 | 25 | 0 |
| `toolsmith.md` | 163 | 160 | −3 |
| `shipper.md` | 169 | 169 | 0 |
| `s2-swap-journal-spec.md` | 126 | 126 | 0 |
| `harvest.md` | 113 | **deleted** | −113 |
| `upstream-merge-runbook.md` | 123 | **deleted** | −123 |
| `reference-upstream-refs.md` | 5 | **deleted** | −5 |

**Deliberate keeps.** Retirement stubs (`fleet-directives.md` §EXCEPTION 4, `SKILL.md` §Standalone,
`hq.md`/`triage.md` retired-duty entries) name what was removed so the next reader does not
re-invent it. Verbatim owner quotes keep their original wording, including the word "upstream" in
the contributor-ownership order, with a dated note that its filing premise is retired. Two senses
of "harvest" survive untouched because they are unrelated: `environment.md`'s harvested
path-token keys and `editor-smoke.md`'s spill-only harvest. `tools/harvest/` tool paths stay
because the tools exist. `review-lenses.md`'s "upstream writing-for-agents" names a skill
library, not a repo.

## v0.4.375 — the law stops describing the fan-out as pending

**Change.** Two sentences that still said the code half had not landed, both false since `fbfa93b83`:
`SKILL.md` §Hard rules restart-scope (*"Until factory#345 lands in `oc-swap`, the code still gates this and the pair is restarted by hand"*) and `fleet-directives.md` §Daemon sync (*"Code lands separately … Until that lands, this section is POLICY"*). Both now state the measured position: `sidecar_sync()` runs on every non-`DRILL` swap with no opt-in, and the lister glob `opencrabs*.service` matches the hyphen-less default-profile unit.

**Why.** v0.4.374 retired the ruling but shipped with the code half still in flight, so the law carried a forward-looking promise that expired four hours later. A reader following it would have restarted the pair by hand for no reason, and a future lane auditing "is the fan-out live?" would have read POLICY where the answer is YES. Nothing was broken — the description was stale.

**Files.** `SKILL.md` §Hard rules restart-scope bullet · `fleet-directives.md` §Daemon sync. Two law files, hence the bump.

**Not changed.** `CHANGELOG.md` v0.4.374's history entry keeps its wording — it was true when written, and the `fbfa93b83` paragraph beside it already records the landing.

## v0.4.374 — ruling 1273 retired: every daemon rides the swap

**Owner order 2026-12-09:** *"yes, simplify it all"* — after the fan-out gap was explained as an opt-in gate behind a standing ruling.

**Change.** Ruling 1273 (2026-09-03) held that a green ops swap restarts `opencrabs-ops` ONLY, and that a default/family daemon on an old binary is EXPECTED. That is retired: a swap now brings all three daemons to the deployed sha.

**Why.** The ruling cost a manual step on every landing and delivered nothing. Measured 2026-12-09: `opencrabs.service` and `opencrabs-family.service` sat on `d3848a2b` (Dec 8 13:22) through **11 landed commits**, including the whole subagent finish-evidence feature (#1205/#1206), while `opencrabs-ops` ran `70e93ab0`. Family serves a live bot on that binary. Three separate pieces of machinery existed to protect the stale state — the `OC_SWAP_SIDECARS` opt-in in `oc-swap`, the "stale is expected" clause in the law, and the journal-sequence sidecar exception in SKILL.md — and their only product was the manual step.

**Files.** `fleet-directives.md` §Daemon sync (was §Daemon no-reap) · `SKILL.md` §Hard rules restart-scope bullet. Two law files, hence the version bump — `check-version` would otherwise read `UNBUMPED-LAW`.

**Code landed the same day** — `fbfa93b83`, factory#345, TOOLSMITH's surface. The lister glob `opencrabs-*.service` became `opencrabs*.service` (the hyphen-less `opencrabs.service` could never match), and `OC_SWAP_SIDECARS` was deleted with its prod-target test, leaving `DRILL=1` as the only skip. Because the opt-in was accidentally a safety property, both test harnesses now arm an inert lister (`deploy-selftest.sh`, `test_swap.py`'s `SwapBox`) so a fixture swap can never drive real `systemctl --user` against this box; 17n/17o opt back in explicitly.

**Bundled commits in the `v0.4.373..v0.4.374` range** (named per the sync's C8 WARN — other lanes' work landed under this window):
`86fbe79b5` refactor(gate): delete the wrapper cost-table scheduler · `1c679d820` fix(ship-watch): join the detached dispatch · `8d24501df` + `2998381ea` + `d03db7510` fix(gate): raise oc-ship-watch bounds on measured loaded cost · `60c56a362` + `dc1a1445d` fix(ship): a fixture chain may never wake a human (#336) · `d3e8adbc2` + `5b0f9a7b4` fix(gate): reap dead scratch roots from pytest_configure · `e01d40f3f` test(tools): fail when two worktrees check out the same branch (#337) · `6268cafe3` fix(battery): reap dead oc-snap mirrors (#52, #53) · `36cf28298` + `2f2849902` perf(battery): deal the heaviest legs first · `45439866d` + `0ab3c8745` fix(oc-gate,oc-build): a CANCELLED-superseded carrier is not CARRIER-RED · `039d43527`..`60a7f2fb0` (#343) fix/refactor: resolve a child Session-Id to its lane before the roster reads (`oc-land` P4, `oc-ship` LEG3, `oc-verify-order`, `oc-notify-fanout`) · `05d7c2aa2` chore(battery): PASS receipt for the #343 patch set.

## v0.4.373 — the post-merge verdict is the CARRIER's run; the trunk gate is retired

**Owner order 2026-12-07:** *repoint the ship chain's post-merge verdict at the carrier and retire the trunk gate.*

**Change.** `fork main`'s post-merge net is now the carrier workflow's OWN push run. `quick-build-linux.yml` declares `on: push: branches: [main]` as well as dispatch, so a landing fires a run that BUILDS AND TESTS the landed sha (`linux-amd64`'s blocking forge-test step). That run's conclusion IS the verdict. `fork-trunk-gate.yml` (2026-11-30, ship-ontology Phase 0) is RETIRED and its file is deleted from the fork repo by a separate lane.

**Why the second read was the weaker one.** The gate re-ran lint + the shipped feature set over a tree the carrier had just built. It could not fail where the carrier passed; it could only fail later. Main's clippy/fmt coverage is not lost — `pr-checks.yml`'s `lint` job runs `cargo fmt --all -- --check` and `cargo clippy … -D warnings` on the PR head, and `oc-land` carries that verdict across a content-neutral rebase (a per-commit patch-id RANGE audit), so the merged content is exactly the linted content.

**The die-3 hazard does not reopen.** The deleted `TRUNK_WF` comment warned that a trunk run carries no build sha, so the success arm of `fanout_run` would die 3. The carrier's push arm sets `source_ref: ${{ github.event_name == 'push' && github.sha || inputs.source_ref }}`, so every job name on a push run still carries the 40-hex sha.

**Code.** `oc-swap`'s `trunk_gate_read()` reads a COMPLETED run of `quick-build-linux.yml` at the sha (still bounded by `OC_SWAP_TRUNK_TIMEOUT`, still exporting `TG_PENDING_ID`, so the #1162 unfinished-vs-final `absent` distinction survives) · `TRUNK_WF` removed from `oc-deploy-lib.sh` · `oc-status`'s duplicate RED-only trunk scan deleted — one scan, not two · `oc-ship-watch` repointed · `oc-ontology-coverage`'s `TrunkVerdict.defined_by` anchors on the carrier's `branches:` block sequence instead of the retired gate's flow form, and its SCHEDULED row flips to landed (still 21/21 DEFINED, 21/21 EMITTED, EXIT=0) · `deploy-selftest.sh`'s trunk fixture arms (889/890/891, `*trunk*runs?status=failure*`) deleted with the code they served · `test_swap.py` fixture repointed.

**Four `fork-trunk-gate.yml` mentions remain, deliberately:** `oc-swap:199`, `oc-status:680`, `oc-ship-watch:1126`, `oc-ontology-coverage:84` — each a historical comment naming what was retired and why. No live reference, no dead code path.

**Version bump:** `SKILL.md` 0.4.372 → 0.4.373. Five law files were edited (`SKILL.md`, `environment.md`, `fleet-directives.md`, `reference-glossary.md`, `shipper.md`), so without this bump `check-version` would read `UNBUMPED-LAW` and refuse.

**Battery:** 884 passed / 0 failed / 4 skipped at 2026-12-07T07:43:18Z (run `local-20261207T073616Z-1478869`, pytest parallel jobs=4, wall 422.369 s, head_sha `098a90cb0`, `tree_dirty=true` — the graded content was the uncommitted tree that became `3c4f3ae08`). Two skips are the #285 absent-ontology pair, one the `slow` cluster leg, one the module-bound skip. The receipt is committed separately as its own `chore(battery)` commit, by convention.

## v0.4.372 — `oc-land` is indexed where an editor looks for it

**Bundled commit:** `f11a988d5` docs(ship): index oc-land in the tool register + editor daily table; drop the stale EXPRESS label — `editor.md` (+1), `reference-tools.md` (+1), `tools/docs/RC-CONTRACT.md` (2 ±). Landed 2026-12-03T23:05:32Z with no version bump, so `check-version` read `UNBUMPED-LAW`: both edited law files are in `LAW_FILES`, and the law digest had moved off the 0.4.371 stamp (`17d70f3de…` → `e01707bb…`).

**Why it needed a bump rather than a shrug:** `editor.md` is the editor's daily table and `reference-tools.md` the tool register. `oc-land` (`23b75b5de`) and the law naming it as the landing verb (`13f362743`) shipped in 0.4.371's window, but the two index rows that make the verb *findable* by the lane that must use it arrived after the bump. A tool a lane cannot discover from the table it reads daily is the v0.4.369 defect one layer out — the version fields agreed only because no bump was attempted, which is exactly the state `UNBUMPED-LAW` exists to name.

**Not a half-landed bump:** no ref ever wrote 0.4.372, no `## v0.4.372` heading existed, and the newest tag `v0.4.371` → `15d70c1a8` carries `version: 0.4.371` in its own tree. Nothing to revert and nothing split.

**Battery:** 874 passed / 0 failed at `e52634d98` (run `local-20261203T213521Z-2030718`, `tree_dirty=false`, 318.3 s) — every commit above the graded tree is docs/receipt-only, so the receipt contains this bump.

**Also in the bundled range (C8, named after the sync's WARN):** `98b26d67e` chore(battery): record green full-gate receipt at `e52634d98` — the receipt this bump's battery gate read · `da35e32e2` docs(evidence): commit the landing-pipeline analysis authored by another lane — the untracked `evidence/landing-pipeline-analysis-20261204.md` (mtime `2026-12-04T00:46:08Z`, no ledger row claiming it) stood in the stray-guard's way; committed under its own message rather than swept into the bump commit, so its provenance stays its own.


## v0.4.371 — the ledger ROW is the intake read; a file without a row is not one

**Owner order, verbatim:** *"Now"* — approving the §Duty 4 amendment, after the c31 backstop fired a false `OWED`.

**Change:** `hq.md` §Duty 4 gains two clauses on the intake-read bullet.

**Defect it closes:** c31 performed its authoritative intake read and never stamped a ledger row. The read was real — `reviews/20261202-c31/INTAKE-READ.md`, 34,632 bytes, mtime `2026-12-02T20:50:46Z`, self-declared instant `2026-12-02T20:47:40Z`, postdating the poll announcement by 10m44s. But every consumer of the read — the re-arm's `trigger_cmd`, the cadence counter, the backstop, the next cycle's cutoff — reads **rows**, and none of them can see a markdown file. So the cycle was indistinguishable from one where nobody read anything, and the backstop correctly reported OWED against a read that had happened. The gap is not in the gate; it is that the duty's completion was defined by an artifact no gate can observe.

**Clause 1 — the row is the read.** Mint the row in the SAME turn as the file, from the file's own measured figures. Positive control: c29's `n=17357`, `kind=note`, `by='hq <uuid>'`, `files=32 proposals=47`, which satisfied its own backstop. Negative: c31, a file and no row.

**Clause 2 — a row of another KIND naming the path is not the read's row.** c31's only ledger trace was `n=24088`, `kind=shipchain` `LEG1`, whose text merely cites the file path. A carrier that references an artifact is evidence the artifact exists, never evidence the duty ran. Match on the row's own `kind` and subject, not on the presence of the path in any row's text.

**Operational note, not law:** the c31 row was minted retroactively as `n=24357` and the backstop cron `a7ae6837` disabled — with the row present it would fire a permanent daily no-op. The law is what stops the next cycle from repeating it.

## v0.4.370 — permanent code never lives in `/tmp`

**Owner order, verbatim:** *"The toolsmith should have a law to move out every piece of code that will stay permanent, out of /tmp because tmp is cleared out regularly."*

**Change:** `toolsmith.md` §Duty TM1 gains one bullet. `/tmp` is cleared on a schedule, so a file kept there that is meant to outlive a reboot is a file that will vanish without a trace. Scratch, probes and one-shot reproductions stay in `/tmp`; anything meant to be kept — a tool, a fixture, a script a cron calls — is written under the repo and committed in the same turn it stops being disposable. A path in `/tmp` is a claim that its contents are disposable; if they are not, the path is the defect.

**Why it is written here and not restated elsewhere:** the nearest existing rule (`hq.md` §Duty 6, the reviewer brief is a committed artifact, never a `/tmp` file) covers exactly one artifact and belongs to HQ. This one covers every file the toolsmith keeps, and a rule restated in two files drifts.

## v0.4.369 — `--scope` is named where a lane will look for it

**Change:** `a53fe9e5c` docs(roster): the audit flag `--scope` (added in v0.4.368) was in `RC-CONTRACT.md` but absent from `oc-roster`'s own `usage()` output, from the file header, and from `reference-tools.md`. A flag a lane cannot discover by getting the invocation wrong is documentation that only helps the lane that already knew. No behaviour change: `bash -n` clean, `--selftest` 99/0, `--help` now names it.

**Why it matters:** without `--scope`, `poll-targets` is evaluated over *today's* 45 live forum-bound lanes and returns 22/23 — so the c31 measurement of 25/15 is not reproducible from the CLI after the roster drifts. `--scope` is what keeps a historical claim checkable: it evaluates the **same** predicate over an explicit past roster (a cycle's `targets.txt`), narrowing the domain and never bypassing the predicate.

## v0.4.368 — the poll target list is derived, and its window is two-sided

**Bundled commits:** `b0b16a2c5` fix(roster): poll-targets takes the previous poll's CLOSE, and its window is two-sided · `107ebe4dd` oc-ledger: use the pure-bash path helpers in the new corpus leg · `b719ace61` fix(drift-check): the law-digest advisory measures the CALLER's tree, not canonical · `3a94da630` oc-ledger: selftest leg refuses an undeclared root law file. The last three are other lanes' work carried in by the range; this entry's own change is the first.

**Owner order, verbatim:** *"you have waken up lanes that haven't been active since the last poll."* Two defects in one verb, both of which made the same failure invisible.

**Defect 1 — the cutoff was the previous poll's OPEN, which is the wrong end of the window.** A poll's answers land *hours after it opens and before it closes*. A cutoff at the previous open therefore counts every lane's answer to the previous poll as fresh work, and re-wakes exactly the lanes that had nothing to say. The cutoff is now the previous cycle's **window CLOSE** (its open + one working day), and it is cycle-relative — never a fixed hour window, which drifts as cadence changes.

**Defect 2 — `last_activity` hung.** It ran `SELECT MAX(created_at) FROM messages WHERE session_id=?` per session, which on this DB (1.9 GB, ~42k content-heavy rows) is a full scan per lane: measured 2026-12-02, **one session did not finish in 100 s and the orphaned reader blocked every other DB reader for 15 minutes.** Replaced with a bounded backwards walk (`ORDER BY sequence DESC LIMIT 1` under a `created_at <` bound) served by `idx_messages_session_id` — ~3 s on the single heaviest lane.

**The finding that changed the shape of the fix: the predicate must be TWO-SIDED.** `created_at >= --since` AND `created_at <= --wave-open`. Measured on c31's 40-lane roster, cutoff = c29 close (`2026-11-20T21:04:27Z`), bound = c31's build instant (`2026-12-02T19:13:57Z`):

| cutoff | bound = c31 build | bound = NOW |
|---|---|---|
| c29 **open** | 36 / 4 | 39 / 1 |
| c29 **close** | **25 / 15** | 39 / 1 |

11 of the 15 excluded lanes last spoke `2026-11-20 07:42–07:51` — their c29 answer and nothing since. The right-hand column is the whole argument: **at `upper=NOW` the cutoff choice stops mattering** (39/1 either way) because the c31 wave wrote a wake message into every lane and the wave then reads back as everyone's last activity. The bound pins the read to the instant *before* the wave was sent, so "who was active before we woke them" stays answerable after the fact. Both numbers are in `hq.md` §Duty 4 as the evidence that the bound is load-bearing.

**`sessions.updated_at` is never read.** Measured on c31: lanes that had only answered c29 read `updated_at` = 19:58 the same evening — the wave's arrival — against a 299 h silence in `messages`. A contaminated signal does not become safe by being a fallback; an earlier cut kept it as one and re-imported the exact contamination it was written to remove (`9fa7c71a` reported "active 19:58" against 299 h of silence).

**`oc-poll open` now REFUSES a hand-written target list** (rc 2, naming the builder). The builder writes `# since=… wave_open=… tool=oc-roster-poll-targets` as line 1; a uuid list with no provenance is indistinguishable from one typed from memory, which is how c31 woke 40 lanes. An explicit `--since` is not a substitute — it records the cutoff a *human claims*, not the one the predicate ran on. Every line-counting reader now skips `#` lines: `status` was counting the header as a phantom lane in the denominator, naming it forever as targeted-but-undelivered.

**Selftest 44 → 99 (oc-roster), 23 → 77 (oc-poll).** The discriminating leg is `pt-(e)`: a lane whose ONLY message is the wave's own wake sits after the bound, so it is excluded — and flips to targeted when the bound moves to NOW. **Mutation-proven:** neutering the bound reddens exactly that leg (and `pt-(e)-bound-changes-the-answer`); restoring it is green. The first cut of the fixture failed this test honestly — PL5 was *born* after the cutoff, so the `born` clause targeted it regardless of the bound and the leg passed while testing nothing.

**Battery 874 passed / 0 failed**, including `test_poll_status_fence.py` 6/6 — its `_make` fixture wrote a bare target file and had to be taught the header, which is the fixture catching up to a new contract rather than an assertion being relaxed.

**Unverified finding, flagged for the owner:** of the 45 live forum-bound sessions, c31's hand list included 4 lanes that are **not** forum-bound (`41ca47a9` cron, `6af70ac4`, `b64ca6ba`, `e4f96a33`) and omitted 9 that are. The verb's default scope is today's live forum set; `--scope` exists to audit a past roster against the same predicate (25/15 on the frozen 40 vs 22/23 on today's 45 — the 3-lane difference is exactly the unbound-but-active lanes).

## v0.4.367 — a deleted law file is no longer invisible

**Bundled commits:** `676739aed` fix(ledger): LAW_FILES was stale in BOTH directions, and an absent name now REFUSES instead of hashing ABSENT · `405c0032e` test(pytest): fixture skill dirs must model a VALID law corpus · `0b8d88eeb` changelog: v0.4.366 names all 13 bundled commits (the C8 entry from the previous bump, which landed after its own sync).

**One defect, three passes, both directions at once.** `LAW_FILES` is the coverage boundary of the law digest — it decides which files the skill-bump stamp measures. It was wrong in both directions simultaneously, and neither direction was visible from the digest, because the digest never reported what it had measured.

- **PHANTOM (over-declared).** `editor-ship.md` was deleted from the tree by `39f16724b` ("Split editor/shipper shipping law at the hand-off") and still declared. `law_digest()` hashed a missing file as the constant string `ABSENT`, so the corpus silently shrank by one file and the digest never moved. **A deletion was unmeasurable.** Same class as #71 (`war-stories.md`, `b79161b3`) and the 2026-11-29 deslop pass.
- **UNDECLARED (under-declared).** `shipper.md` and `reference-ship-traps.md` were both tracked and present and neither was named, so edits to them sat *outside* the coverage boundary. `shipper.md` is one of SKILL.md's **six role files** — a role file nobody measures is the worse of the two directions, because the digest reads clean while the law moves.

**The root cause was the `ABSENT` constant, so that is what changed.** `law_digest()` now collects every absent declared name and **refuses** (rc 1) with three stderr lines naming the file, the mechanism and the remedy. A deletion *is* a law change and must be declared in the same bump; refusing is the only shape that cannot be absorbed silently. Digest output is byte-identical when the corpus is whole, so no published stamp is invalidated by the refusal itself.

**All three file-reading call sites turn rc 1 into `die 4`** — `sync` (before the lock, so a refused bump writes no stamp), `check-version`, and `law-digest` — so a bump can never publish a digest over a corpus that lost a declared name. `law-digest --help` and `tools/docs/RC-CONTRACT.md:64` document the code as `4 write-or-LAW-CORPUS-REFUSAL`.

**Selftest 965 → 971.** Fixtures gained a `lawmk()` helper that reads the tool's **own** `LAW_FILES` array — never a second hardcoded copy, because a copy drifts the day a law file is added, which is the defect being fixed — stubbing the corpus at 11 sites. Six new discriminating legs pin the refusal itself: absent file rc 4, the message names the file, it states the mechanism, `sync` refuses rc 4, and the verdict is restored once the file returns.

**The refusal reddened 7 battery legs, all for one reason** (`405c0032e`): `ledger_sandbox`, `health_corpus` and the `jsonl` fixture built a skill dir with only `SKILL.md` + `CHANGELOG.md` — which is, from the tool's side, precisely the PHANTOM state the guard exists to catch. A shared `_law_stub()` in conftest now reads the declared names from the tool's own array and stubs what it does not find, so the fixtures model what they always claimed to: a **publishable** skill tree. Measured `7 failed / 867 passed` → `874 passed / 0 failed`.

## v0.4.366 — the two shipping models are not the same

**Bundled commits (C8, named per the sync WARN):** this version publishes a backlog, not one fix. `8c9a8e1b6` fix(ship): adopt an in-flight push-triggered carrier run instead of dispatching a duplicate (#1167) · `b79147056` fix(ship): refuse a duplicate build when the push run already concluded RED (#1167) · `49113b0e3` test(pytest): land the usage/rc selftest cluster under tools/ · `5a5a4cf68` chore(receipt): battery PASS 873/0 at 49113b0e3 · `347a28257` fix(ship): a deployed sha must wake nobody and never escalate · `46878bac2` fix(ship): the wake tells the shipper the one thing to do · `ba356c761` fix(ship): an escalation asks the question, not the delay · `39f16724b` split editor/shipper shipping law at the hand-off; one verb per role · `8a5fb384c` fix(ship): the swap receipt carries the fan-out gap · `2ce662ca5` v0.4.365 — HQ and TOOLSMITH stop claiming each other's verbs · `dabdc8c6d` exclude logfire from the pytest gate by default · `5b6d4d115` toolsmith: a factory commit's finish line is its push, not a ship chain · `f80be86c7` fix(ship): the wake carries the fleet delta, not just the chain count. The range is other lanes' work plus the two law commits below; graded green at `f80be86c7` (874/0).

**Owner question, verbatim: "Have you taken into account the factory vs binary shipping difference?" The answer was no — and v0.4.365 made it worse.** v0.4.365 retired the false claim that a Toolsmith lane "ships via `oc-ship`" and replaced it with a second false claim: that a push is a hand-off some downstream chain discovers. That is true of one repo on this box and false of the repo the text lives in. The two repos are not the same shape, and the law now says which is which.

**The measured topology — two repos, two models, and only one of them has a ship step:**

| | BINARY | FACTORY (this repo) |
|---|---|---|
| Path | `/root/opencrabs` | `~/.opencrabs/profiles/*/skills/opencrabs-dev` |
| Remote | `leshchenko1979/opencrabs` | `leshchenko1979/opencrabs-dev-factory` |
| `.github/workflows/` | **yes** — `auto-assign`, `ci`, `fork-fmt-net`, `prerelease`, `release` | **no `.github/` directory at all** |
| `tools/` | **no** | **yes** — every CLI tool the lanes run |
| Ships via | carrier build → swap → `deployed.sha` (the SHIPPER's Manifest) | **nothing** — no carrier, no build, no swap, no `deployed.sha` |

**The defect v0.4.365 introduced.** Its replacement text told the Toolsmith lane that "the push is the hand-off, and the SHIPPER discovers it and runs the chain", and that "Shipping it is the SHIPPER's chain". Both are false *for this repo*: the shipper discovers work from the **BINARY trunk delta** — `git fetch origin main` on `/root/opencrabs` against `$STATE_DIR/deployed.sha` — and a `tools/` commit is not in that repo's history at all. A factory lane following that text literally would have pushed, then waited for a chain that can never see its commit: a hand-off to a reader that does not exist.

- **The corrected rule, now in `toolsmith.md` in three places:** a factory commit's finish line **is its push**. Fleet visibility comes from the **version bump plus `oc-ledger sync`**, not from a deployment. The QUIRK-intake paragraph and the Checkable Completion Formula both now say the push ends it — no carrier run, no swap, no fan-out waiting on a `tools/` commit — and the role boundary states the two-model split explicitly rather than leaving it to be inferred from a repo path.
- **This is a REPLACEMENT of text introduced one version earlier by the same lane** — the "law text must be retired when the defect is fixed" family, applied here to text that *was itself* the defect. v0.4.365's own rule ("when a fix ships, the SAME turn marks the prescribing text `RESOLVED`") is what made this correction owed rather than optional: the prescriber and the defect were the same paragraph.
- **Stale `editor-ship.md` references the logfire sub-agent found and did NOT fix** (flagged, deliberately out of this commit's scope): `tools/state/oc-ledger:2352` — `LAW_FILES` still declares the file deleted on 2026-12-02, and `law_digest()` hashes a missing file as the constant `ABSENT`, which is the exact silent-shrink defect that file's own comment at ~2335 documents ("an absent file hashes as ABSENT, so a rename or deletion is a law change too") — **not fixed because changing `LAW_FILES` changes version-bump gate behaviour and needs its own decision**; plus the comment-only references at `tools/docs/RC-CONTRACT.md:81`, `tools/ship/oc-ship:2870`, `tools/tests/ship-selftest.sh:1912`, and `tools/archive/compiler.md:333`.

**NOTE ADDED 2026-12-09 (c31 close read, row #7) — the defect described in the bullet above is CLOSED; do not act on it as though it were live.** The gap it names was fixed one version later, in **v0.4.367** (`676739aed`): an absent declared name now **REFUSES with rc 1** instead of hashing the constant `ABSENT`, and all three file-reading call sites turn that rc 1 into `die 4`, so a bump can no longer publish a digest over a corpus that lost a declared name. Re-read the v0.4.367 entry for the resolution. **Why this note exists rather than a silent edit:** the corpus was already correct — the record was not. A lane that greps the CHANGELOG for `law_digest` defects finds this paragraph FIRST, because it is the older entry, and the paragraph as written sends that lane to re-diagnose a fixed mechanism and to treat "changing `LAW_FILES`" as a decision still outstanding when it was taken on 2026-12-02. A stale record pointing at a closed gap is a defect in its own right, and the cheapest remedy is the one applied here: leave the history intact, and put the correction where the stale claim is read.

## v0.4.365 — HQ and TOOLSMITH stop claiming each other's verbs

**Seven seams between the two role files, one of them inside a single document.** The shipping carve-out of 2026-11-30 gave the SHIPPER the chain, but `hq.md` and `toolsmith.md` still described the pre-carve-out world in which a tool lane "ships via `oc-ship`" and HQ verifies dispatch. Neither lane ever had that authority; both files said they did.

**`toolsmith.md` — four seams, all now naming the lane that owns the verb:**

- **"ships via `oc-ship`" → push-and-stop.** The QUIRK intake paragraph ended by telling Toolsmith to ship its own fix, which is the one verb the carve-out reserves to the shipper. It now lands the commit by push and stops; the shipper discovers it.
- **`dual-pushed` deleted.** The Duty TM1 completion formula ended with a verb that existed in exactly one place in the whole corpus and was defined nowhere — an invented requirement a lane could not satisfy or even check. Replaced with *committed and PUSHED*, defined the way the rest of the tree defines it: **the sha is on the remote's own ref** (`git ls-remote origin refs/heads/main`), never "`git push` exited 0".
- **Triage was a relay in two places and a non-relay in a third.** Line 63 routed HQ-authored skill text "via the TRIAGE lane's intake" and line 128 routed daemon/carrier defects "via TRIAGE if that's the faster path", while line 145 declares Triage an auditor that must never be a relay hub. Both relays are now direct dispatches: skill text from HQ directly, carrier defects to the SHIPPER directly.
- **A missing carve-out.** The file said skill markdown is "strictly HQ" with no exception, while `fleet-directives.md` §EXCEPTION 5 delegates a promoted instrument's own law file to that instrument's owner. Named in place rather than left for a lane to discover by being told it may not do the thing it was ordered to do.

**`hq.md` — three seams:**

- **A self-contradiction in one file.** Line 14 reads "the HQ NEVER dispatches builds"; the upstream-sync bullet read "Ensure carrier proof-dispatch runs clean" — an instruction to dispatch the thing the same document forbids. It now reads the run's conclusion and never dispatches one.
- **The retired-verb guard is gone.** The PROCESS-TOOL OWNERSHIP guard still described the build cycle as `oc-build` ship / `oc-status` poll / `oc-swap` swap-execute "running the cycle themselves" — three verbs, none of which any lane runs that way since the carve-out. Replaced with the current division: the SHIPPER runs `oc-ship --from-main`, an EDITOR runs `oc-gate` on its own branch, HQ runs neither and owns the invariant set.
- **STRICT ROUTING did not name the owner.** It said orders are "routed to the owning worker session" without saying who that is, which is how a routed order bounces between lanes. It now names all three: EDITOR for code and branch gates, SHIPPER from a landed sha onward, TOOLSMITH for `tools/` code.

**`SKILL.md`** follows: the TOOLSMITH role row and NEVER row both now state that the lane authors the chain's code and never runs it.

**Why this is one version and not seven commits:** every seam is the same defect — a role file asserting an authority the 2026-11-30 carve-out moved. Split across versions they would read as seven unrelated tidyings; together they are one correction of one boundary.

## v0.4.364 — the shipper gets a watchdog, the sync learns containment, and the battery gets 4× faster

**Bundled commits:** 79 since v0.4.363 (the bump commit `e56ff4da1`), 10 of them touching law files.
This bump exists because the law moved and nobody published a version: `check-version` reported
UNBUMPED-LAW at 2026-12-02T08:38:13Z. **There is no split bump to finish and no version to revert** —
measured: no commit on any ref ever wrote `version: 0.4.364` or `version: 0.4.365`, and no
`## v0.4.364` heading existed anywhere. The `v0.4.364`/`v0.4.365` strings in the receipt commit
subjects (`1ac0c5b45`, `6c43d5e49`, `3b67e636b`) are battery labels a lane chose while running the
suite, not published versions — neither tag exists, locally or on the remote.

**The shipper gets a watchdog — `oc-ship-watch` (new tool, `d3af52fda`).** A ship chain that stops
mid-flight used to be indistinguishable from one still working. The watchdog reads the chain's own
journal and stamps a verdict, and everything since has been making it honest: `--probe` is exactly
one self-sufficient line (`d29bc8ade`, `20c99812b`); the repair ceiling matches the plan and counts
the permitted write (`c316bb10d`, pinned to a strict subset at `a9bab9cfb`); the wake is rationed one
per chain per window, escalating at 24 h (`62791bde6`), with `--no-stamp` separating the wake write
from that ceiling (`fceed56e9`); fleet-default wake targets, a real age unit and a live-ledger
sentinel (`1c99ce9af`); `--help` exits 0 on stdout, not 2 on stderr (`db6c3f2dc`, #306); a row that
cannot name a real commit must not page a human (`ae714c084`); the stamp is legible to the reader
that consumes it (`81d4809a7`, #304); and **never stamp a ship verdict the watchdog did not
observe** — terminal-ness is history minus later activity (`493942242`). The wake discipline and its
rc-2 refusals are documented (`d42f968c5`).

**A cancelled trunk-gate run is not a verdict (`1a2d47331`)** — the concurrency rule was holding
every swap; the ship now waits for an in-flight trunk gate instead of refusing on it (`8420230d8`,
#1162). `oc-ship --dry-run` writes nothing and reports the LEG4 adoption decision (`0a9f95399`);
a green push run is adopted in LEG1 instead of dispatching a second (`bb27023ad`, `786d0d6c5`);
the trunk and the tools resolve as the two trees they are (`d4c66a958`); `--from-main` lets a landed
sha enter at LEG4 (`82ddd63b7`, `c2da0b8eb`); the fork-cycle bump is committed after a successful
publish (`c142b0f50`) and `fork_version`'s cycle is read from the tree, not this host (`90d609b1c`);
`oc-ship-discover` lands as the trunk-delta discovery loop, one tick note row per run (`fec8271be`,
`aa98f763e`); `--in-flight` honours `--n` and drops the dead `--full` (`9f84bf0b6`, #305).

**The sync learns containment (#302).** `oc-ledger sync` refused a receipt that merely named a tree;
it now refuses one that does not **CONTAIN** the bump — the gap `head_sha..HEAD` may hold only
documentation, the receipt itself, and commits touching no code, and containment is decided by the
DIFF, never the message (`988029b75`). `hq.md` names the real exemption set rather than a
subject-keyed one (`777aa1177`). The same hole one verb over: `oc-issue-close` guard 2 must prove the
graded tree contains the fix (`48255d405`, #301), with rc 5 documented to cover containment
(`b8c966e74`).

**The battery got 4× faster without losing a leg.** `-n 4` is the default — 175.9 s warm against
294.7 s at `-n 2`, 798+2S with zero EAGAIN (`74be974f3`); the wrappers' selftest serialiser became a
real semaphore, default 1 (`3c2c37d6d`), clamped by the LIVE pids cap rather than the requested count
(`ba3d82bda`); `oc-health`'s per-worktree git-status fan-out is parallelised — 8.7× cold, parity warm
(`7e203229e`) — and its sweep leg now runs on a hermetic fixture corpus, 3.28 s against 323.20 s,
red arm proven (`bf9a28856`); `branch_sweep` builds its 120-branch fixture with `commit-tree` instead
of a merge loop (`55ccf74a5`); the default-slot control is hermetic (`80025a040`); `test_gate_identity`
pins `OC_CARRIER_GH`/`OC_CARRIER_REPO` instead of making a live `gh api` call (`ed4e227ea`).

**Process hot paths stopped forking.** The flood guard reads a bounded journal window instead of the
whole 24 MB file — 1.50 s to 0.23 s median, interleaved A/B (`7de5db359`); `oc-ledger`'s path
builtins are bash, not 5,988 `execve` forks, with the dirname no-slash arm as the fix (`11a08d395`,
`8a1e3db05`); file-mode changes, division and one-field re-parses stop spawning `python3`
(`e9b2e07fc`); the census engine is an importable module, not a 3,327-line stdin heredoc
(`448982a73`), with four byte-identical helpers shared between census and dispatch (`971a4d04d`) and
`oc_priority_apply` lifted into `lib/oc-priority.sh` (`cea2e26a6`).

**Correctness and contract fixes.** `oc-fanout`'s jobs list gained three arms so zero-job runs stop
mailing the range (`e88c5e710`, #303); the SIGTERM bound is re-measured once instead of trusting one
sample — #300's red was a stale bound, not a lost journal (`0453c8641`); the receipt-artifact case
gets a 300 s bound because it hashes a 108 MB binary (`f9efb7b48`); the layout law is under test and
its enumeration corrected — a stray tool at `tools/` root now reddens the battery (`104b83caf`), and
one definition per shared helper is pinned with a negative control so a blind scanner cannot pass
(`019cbf898`); `instruments/` is populated, not empty (`684c09ebd`), the rc-contract register scanner
no longer hides it (`5c333f2d2`), and ontology-coverage takes a script-relative `--doc`, an honest
absence message and skips on a fresh clone (`e5a552320`, `37b742033`).

**New role card.** The SHIPPER is a role now, routed from STEP ZERO (`0e1330306`, `shipper.md`), and
a delta carries SEVERAL editors, so attribution is a SET (`c9ef4b8e0`).

**Battery receipts bundled (evidence only, no code):** `8afdb01c7`, `922aa491a`, `ce5f86032`,
`3b1d44097`, `0dcbf8f28`, `fa80047d1`, `83fadbdb7`, `64708d6fd`, `2db8ce8ae` — the PASS rows the
fast-battery work left in its wake. Each names the tree it graded; none changes behaviour.

**Docs corrected.** `environment.md`'s SQL routing rules — which table gets which access, with the
measured cost of getting it wrong (#309) — plus the earlier trunk-gate correction ride this bump
(`8420230d8`).

## v0.4.363 — the ship ontology lands, and the skill finally documents what shipped

**Bundled commits:** 19 since v0.4.362 (the v0.4.362 bump commit `35d0607dd`).
The CODE landed across them; **this bump is the DOCUMENTATION**, which had fallen 8 hours
behind: every law file was last touched 2026-11-29 or 2026-11-30 22:52, before any of the
work below existed. Measured before writing: `FAILED_TRUNK_RED` 0 files, `FAILED_GATE_RED` 0,
`FAILED_DEPLOY_LOST` 0, `ACCUMULATING` 0, `fork-trunk-gate` 0, `"trunk gate"` 0 across the
whole skill tree.

**The trunk verdict exists and nothing said so** (`265b75259` Phase 4, `04aa3f84c` Phase 2,
their merges `b865f43bf` / `5665734bc`, plus `7911a57ea`). `fork-trunk-gate.yml` runs on every
push to fork `main` — lint + the shipped feature set — and `oc-swap`'s `trunk_gate_read()`
(`tools/ship/oc-swap:230`) queries a COMPLETED run of it, setting `TG_VERDICT=green|red|absent`
under a 60 s bound. A non-green verdict HOLDS THE SWAP (`:493`). **`environment.md` said the
opposite**, in as many words: *"fork `main`'s post-merge net is ONE fmt check, nothing more"* —
false since 2026-11-30, and the reason an editor lane could believe a red trunk was unobservable.
Corrected there, and the one-line summary in `SKILL.md §Shared environment facts` with it.

**The ontology vocabulary is now in the glossary** (`05d36ac09` Phase 1 typed state + manifest
rows, `895b4f4b3` the coverage instrument, `8b54bde3c` `COVERED`, `0f29e841c` `BUILT` +
`FAILED_GATE_RED`, `9b4619689` the six remaining producers, `e610f7a23` the "no producer by
design" fix). `reference-glossary.md § Ship ontology` carries the objects (Manifest, Order,
Commit, GateVerdict, TrunkVerdict, Deployment), the six terminals, and the owner's five rulings.
**`CLEARED` is the term, not `GATED`** — the owner's own correction (*"when we land, then the CI
gate starts working"*) named the defect: `GATED` recorded the BRANCH verdict, and the gate that
starts at landing is the TRUNK gate, which gets no state at all.

**Process law that was only in chat** (`4ac454035` Phase 3, `66146d747`/`c72122f6d` #282,
`b8de37cdf`/`c90320f9a` #281). The merge-method ruling — squash and merge-commit off, rebase-merge
the sole survivor, ff-push the only landing path, and the residual that a rebase-button landing
re-mints SHAs — lived in a topic message. It is now
`fleet-directives.md § Landing & the trunk verdict`, together with editor passivity (no lane polls
GitHub), who owns a manifest to terminal, and repair-is-a-new-manifest.

**The reconciler that produced the 15 false gaps** (`a31696b78`, its fixture cleanup
`958be820f`, battery `114d7de0a`). `oc-ship-reconcile` compares what LANDED against what was
DEPLOYED and reports the difference; it is report-only, and it is the tool whose `GAP` verdict
turned out to be right at the sha level and wrong at the content level (Q3's patch-id finding).

**The instrument is registered in both rc homes** — `reference-tools.md` (invocation + purpose)
and `tools/docs/RC-CONTRACT.md` (the sole rc register). **STRICT IS ITS DEFAULT and there is no
`--strict` flag:** `--allow-scheduled` is the sole opt-out. Reading rc through a pipe to `tail`
returns tail's status, which is how a false `STRICT_RC=0` got recorded mid-build.

**Battery:** 783 passed, 0 failed (`tools/tests/battery-last.json`, `ts 2026-12-01T03:41:03Z`,
`tree_changed: false`) — the receipt committed here. Two receipts that had been cited earlier were
stale and are withdrawn: a "783 passed" log that actually read 4 failed from a mid-edit tree, and
the committed battery artifact recording those same phantom failures (`5067c27d7` replaced it).

**Two facts stated because they are load-bearing and easy to get wrong:** the ontology DESIGN doc
lives at `reports/ship-ontology-20261130.md` in this skill repo, and `reports/` is **not a git
repo** — it persists on disk only. And `tools/instruments/` is where a corpus-agnostic analysis
tool belongs, not the `oc-*` fleet namespace.

## v0.4.362 — two gates judging the wrong baseline, a 4% flaky leg that was a real defect, and a CHANGELOG that fits in memory

**Bundled commits:** 12 since v0.4.361 — three factory issues
([#274](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/274),
[#275](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/275),
[#278](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/278)),
their merges, the CHANGELOG rotation
([#276](https://github.com/leshchenko1979/opencrabs-dev-factory/pull/276)), a
glossary correction
([#279](https://github.com/leshchenko1979/opencrabs-dev-factory/pull/279)) and
the gate receipt.

**`oc-gate`'s C-F2 same-ref dedup was dead whenever `OC_TOOLS_LOG` was unset**
(#274, `2393c25ab`). The reader tested `[ -f "${OC_TOOLS_LOG:-/nonexistent}" ]`
while the writer (`tools/lib/oc-log.sh`) resolves a default path — so in every
flow that did not export the variable, which is most of them, the reader looked
at `/nonexistent`, found nothing and deduplicated nothing. The guard was green
because every existing selftest leg exported the variable: the test fixture was
the only thing keeping the arm alive. The fix resolves the journal path **once**
through `oc_tools_log_path` and scans the file whole, replacing a `tail -n 300`
lookback that silently truncated any journal past its window; an unreadable
journal now fails loudly instead of degrading to "no dedup". Selftest 135 → 143
across eight `#274` legs, each carrying an inline neuter control so the leg
proves itself rather than asserting itself; a new pytest module adds 9 more, of
which **8 of 9 redden on the pre-fix library** (the ninth is the pre-existing
`OC_TOOLS_LOG` override leg, correctly unaffected).

**`oc-rebase-safety` computed both patch-ids against the OLD base** (#275,
`6239664fc`). Comparing one range diff against the old base and one against the
new tip means that when main interleaves into a file the branch touched, the
branch's *unchanged* patch reads CHANGED — a lossless rebase reports `LOSSES
FOUND — full re-gate required`, and the carry-forward NOTE is unreachable. The
audit now compares **sets of per-commit patch-ids**: each commit is diffed
against its own parent. Two details are load-bearing. `-U0`, because after a
rebase the parent *is* the new main, so an adjacent line main inserted becomes
diff context and changes the id of a patch nobody altered. `--no-merges`,
because a merge commit's first-parent diff carries main's ingress rather than the
branch's patch — such a file now reads `ERROR` rc 1, fail closed, rather than
silently borrowing main's content as evidence. Selftest 23 → 33, a new pytest
module adds 3 legs (48 passed across the three touched modules), and the claim
is mutation-verified in both suites: force `SAME` reddens 3 legs, revert to the
range diff reddens **5**, drop `-U0` reddens 2.

**`oc-review-persist`'s selftest leg was SIGPIPE-flaky, and it was a real
defect** (#278, `ee40e7030`). The leg ran `--help | grep -qF` under the tool's
own `set -o pipefail`. `--help` is eight separate `echo` calls; `grep -q` exits
the moment it matches the **fourth**, closing the pipe, so echoes five through
eight take SIGPIPE and `pipefail` promotes the status to 141 — the `&&` branch
never runs. Measured on the real tool: **17 of 400** runs failed the old shape
and **0 of 400** the new one. The third measurement is what identifies the
mechanism rather than merely describing it — the same old shape without
`pipefail` fails **0 of 200**, because then the status is `grep`'s and the same
141 is invisible. This is the [#268](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/268)
class at a second site, filed the same day; line 530 was the only pipe-fed
`grep -q` in the file. It was filed rather than added to `LOAD_SENSITIVE`
because that list's own doctrine requires a documented recurrence per member,
and a leg that fails twice still fails — masking a genuine 4% flake behind a
retry would have hidden exactly the class #267 exists to catch.

**The CHANGELOG rotated 877,926 B → 28,254 B** (#276, `858f528ec`). 291 version
headers moved to `tools/docs/archive/CHANGELOG-pre-v0.4.354.md`, declared by a
rotation header at the top of the live file rather than by a filename exemption
— the mechanism #270's FILE-OVERSIZE rule asks for, and the one the v0.4.361
note said the file needed. History is preserved in full; the live file keeps
every version from v0.4.354 up.

**`single-flight` holds LANDINGS, not gate dispatches** (#279, `6e6da8ff1`) — a
glossary correction, no behaviour change.

**Gate:** full battery **767 passed, 0 failed** at `ee40e7030`,
`tree_dirty=False`, `retried=[]`, `pids_max=64`, 2026-11-30T14:58:22Z. Baseline
at v0.4.361 was 755.

## v0.4.361 — four gate defects that were green while broken, and a lint that can finally see its own corpus

**Bundled commits:** 11 since v0.4.360 — four factory issues
([#270](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/270),
[#271](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/271),
[#272](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/272),
[#273](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/273)),
their merges, a corpus expansion and the gate receipt.

**`oc-verify-order` no longer refuses every merge-of-merge** (#271, `947fdc23c`).
The SIGNATURE leg excluded only the head from the merged-in set, so every
intermediate merge inside a shipped range counted as unsigned — a 2-parent
commit held to a single-parent trailer rule its own shape forbids it from
satisfying. Consequence: `main` accumulates merges, so the first lane to merge
passes and every lane after it inherits the earlier merges and is refused. The
probe `8952a1fba` returned rc 3 `1 of 3 of them carry none` before and rc 0
`attribution: merge` after. The jq row now carries `.parents|length` and judges
each member by its own shape; non-merge members still require a valid trailer,
so this is not a blanket exemption.

**The same tool's parent-count probe reports a BOX fault, not a verdict**
(`90d682449`). LEG B of #271, left unfixed by the shape change: the probe's rc
was swallowed (`2>/dev/null || true`) and a non-numeric result defaulted to
`NPAR=0` — this code's encoding of "not a merge". The merge arm was then skipped
and the single-commit arm pronounced on a commit it had never read, sending the
operator to hunt a trailer on a correctly signed commit. Measured with one
variable and an offline PATH stub: probe fails (TLS timeout) → before rc 3
`UNSIGNED`, after rc 5 `UNKNOWN-REF-INSTRUMENT`; probe answers 2 → unchanged.
The selftest could not see it because its stub always answers — which is why the
arm was green while broken in production.

**`oc-lint-laws` gains FILE-OVERSIZE — 500 lines AND 32 KiB** (#270, `5d11c68e7`).
Neither unit alone flags this corpus: five files pass the line cap and fail only
bytes, three pass bytes and fail only lines. Both caps ship together and the
empirical list is the argument. Exemption is a declared rotation header, never a
filename — strict on shape, permissive on position, because a missed declaration
would be a false accusation against a legal file, the one failure this linter
cannot afford. Lines counted with `awk NR`, not `wc -l`, so a file without a
trailing newline cannot under-report past the cap. Selftest 35 → 46 legs.

**DIRECT-LEDGER-READ no longer counts a prose warning ABOUT a direct read as
one** (#273, `91413959c`). `oc-ship:1929`'s STALE-TOOLS `printf` was flagged as
the offence it warns about: `jq` sat inside the printf's quoted literal and the
scanner counted the span as an invocation. A false positive held the corpus
verdict at rc 1 permanently, training every consumer to ignore rc 1. Suppression
now requires all three — an emitter in CODE context (quote-stack mask, so
`$( )` and backticks return to code), no read verb in code context, and a narrow
descriptive marker. A bare "raw jq" is deliberately not a marker, so the
prescription "use raw jq on events.jsonl" still reports.

**The RC-CONTRACT `oc-ship` row names `oc-build`, not the retired `oc-deploy`**
(#272, `bea074486`). The dispatcher was renamed by #168; two affirmative spans
still cited the dead name. The remaining 11 occurrences in the file are
historical subjects or real paths (`tools/lib/oc-deploy-lib.sh`) and were left
alone.

**The lint now scans the law files it governs** (`29bcbe3cd`). `DEFAULT_CORPUS`
18 → 23: `reference-backstops.md`, `reference-upstream-refs.md`,
`tools/docs/HEALTH-CHECKS.md`, `HEALTH-CLASSES.md`, `TRACKER-ROUTING.md`.
`CHANGELOG.md` is deliberately excluded — it scans with 20 findings, all true
and all historical (tools named in release notes from when they existed), so
adding it would hold the gate permanently red on correct data; it needs the
rotation-header mechanism, not a filename exemption.

**The live corpus is red on arrival, by design.** Seven files exceed the caps —
`fleet-directives.md` 659 L / 129,764 B is the worst, `RC-CONTRACT.md` 232 L /
343,286 B fails bytes only. Nothing gates on the lint's rc (verified: no
`oc-ship`/`oc-swap`/`oc-gate`/`oc-commit`/hook/cron/workflow invokes it), so
this reddens no pipeline — it is a signal for the rotation campaign, and the
files are HQ-owned, so they are reported rather than trimmed.

**Gate:** full battery **755 passed, 0 failed** on the merged tree at
`29bcbe3cd`, `tree_dirty=False`, `retried=[]`. Baseline at v0.4.360 was 734.

## v0.4.360 — the battery drives real tools end-to-end, and a trap that only reaped what it could see

**Bundled commits:** 9 since v0.4.359 — the #1132 trap fix, five pytest-surface
commits, the gate receipt, and three docs commits that landed after the v0.4.359
section was cut and were recorded nowhere until now. One fork issue,
[#1132](https://github.com/leshchenko1979/opencrabs/issues/1132).

**oc-questions no longer leaks its process tree on TERM** (#1132, `7067cfb2f`).
The selftest's trap killed only the tracked Popens: every bare `subprocess.run`
probe and the node `render.mjs` grandchild escaped and kept writing `render.mjs`
into the store after the rmtree. The fix puts the whole tree in one process group
(`setsid` at selftest entry), so the handler sweeps every same-pgid pid except
itself — TERM wave, 0.3s grace, KILL wave — then rmtree's the root and `_exit`s
without unwinding through selftest frames. Both directions proven with a
deterministic PROOF-HOOK child: 3/3 leak with the sweep neutered, 3/3 clean
armed. Full selftest after the fix: 530 ok, 0 FAIL, rc 0, 16m22s.

**The pytest battery gained a real-surface tier:**

- **First named module for `oc-swap`** (`tools/test_swap.py`, 30 legs,
  `db4cadae6`): every rung of the refusal ladder is pinned by its DOCUMENTED rc
  and the journal row that rung writes — rc 2 alone cannot distinguish
  already-deployed from stale-build from seal-fail, and those need three
  different operator responses. Two of the module's own assumptions were
  corrected against the tool before measuring (--drill marker present with a
  prev sha, not absent; stage gate rc 2, not 4). Mutation proof: three guard
  families neutered (double-execution, features-drop, swap-target containment) —
  the specific legs red, tool + lib.
- **`ids=` everywhere** (`e8b0cb87b`): the AST census of 23 bare `parametrize`
  decorators across 14 files is now 0 (51 decorated across 22 files); failure
  reports read as case names (`s48-oc-watcher-audit`), not opaque `[0]`. Also
  fixes the falsified `serial_box` docstring claiming "pytest.ini does not set
  --dist" while pytest.ini sets `--dist loadgroup`.
- **conftest hardening** (`dcfc6e782`): `module_env_guard` (module-scoped
  autouse) closes the hole where module fixtures that spawn processes ran with
  the LIVE state because the function-scoped `env_guard` was not yet
  instantiated — one shared sink list, two scopes, or a new sink added to one
  guard re-opens the hole in the other. `git_repo` hands out a FRESH directory
  per call (a fixed name let the second `git init` silently succeed in a
  populated tree); the lazy `lib.cache` import kills the
  `PytestAssertRewriteWarning`; `filterwarnings` pinned in pytest.ini.
- **`oc-vendor-drift` selftest leg routes through `run_selftest`**
  (`d8f5c217e`), buying the per-call throwaway `OC_DEPLOY_STATE_DIR` and the
  fail-closed `OC_GH=/bin/false` (#240) that the fixture path gets for free —
  calling `vd.check("--selftest")` directly got neither.

**Battery receipt:** full gate at `dcfc6e782` — 734 passed, 0 failed, 5m48s,
`tree_dirty=False`, `retried=[]` (run `local-20261130T103302Z-2258669`).

**Docs commits riding the window** (`60306ffee`, `2389cb229`, `535dab0a6`): the
instruction-file deslop — 500-line AND 32 KiB caps enforced by `oc-lint-laws
FILE-OVERSIZE`, gate first; the MODE-resolver paragraph tightened from three
restatements of one invocation to one (SKILL.md under both caps); the dedupe
sweep (16 genuine duplicates over 50 instruction files, 2 warranted the same
CODE.md pointer edit, 1,062 B recovered) plus the pytest-canon audit whose
findings became this release's work.

## v0.4.359 — the merge arm that judged the merge it said could never be signed

**Bundled commits:** 2 since v0.4.358 — the fix (`1ec8b74cc`) and its gate receipt
(`1406e05dc`). One factory issue, [#269](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/269).

`oc-verify-order`'s SIGNATURE gate (leg 4) refused **every** real PR merge tip, so the
remedy #191 added for GitHub-authored merges had never worked in production. The
merged-in set is built as `compare/<first-parent>...<merge>`, and a `...` compare is
**inclusive of its head** — so the merge commit was always a member of the very set it
was being judged by, and it can never carry a `Session-Id` because GitHub authors it.
`_nbad` was therefore ≥ 1 on every merge that brought in any commit at all: rc 3,
forever, telling the editor to "fix the merge" — an act that cannot be performed.

Measured on the tip the Plan-tool lane cited: `2e64c11d2` refused, *"1 of 2 of them
carry none"*, where the branch work `ae98cd124` **is** signed (`a5b34466`) and the merge
is what failed. That same invocation now returns `valid: true`, `attribution: "merge"`,
`attribution_set: ["a5b34466-1c14-441f-b2c6-6eaf4f316dde"]`, rc 0.

The fix excludes the head **by identity** (`_msha = $SHA`), never by position in the
stream. `TOTAL` counts the head too, so the truncation guard adds it back before
comparing — it must compare like with like or it would fire on every healthy merge. A
merge bringing in nothing but itself now refuses cleanly instead of dying on an unbound
`SID_SET[0]` under `set -u`, which would have been a crash wearing a gate's clothes.

**Why it went unnoticed, and the part worth keeping.** The selftest's `STUB_MERGED` was
hand-built from **branch commits only** — a shape the compare API can never return — so
it reported `17/17` while the arm was dead in production. Two sides written by the same
act, the same shape as #267's vacuous guard and #268's pipefail arm one layer up. The
stub now emits the real shape (head included), case 17 pins the head-only merge, and
**three pytest legs drive the real tool** through a `gh` that emits the production
shape, so the tool no longer grades its own homework.

Both directions proven, on both layers: neutering the head-skip reds the selftest to
`15/18` and all three pytest legs; restoring it returns `18/18` and 3 passed. Full
battery **701 passed, 0 failed** (`retried=[]`, `tree_dirty=False`, 22 receipt fields),
baseline 698 — the delta is exactly these three legs.

## v0.4.358 — the campaign close: 60 factory issues, and the closer that could not close

**Bundled commits:** 80 commits since v0.4.357 (measured at `ca5ed0731`), closing
**60 factory issues** whose `closedAt` falls after the v0.4.357 tag instant
(2026-11-29T15:12:14Z). The window is the TAG, not the calendar day, and the derivation
is stated so it can be re-run rather than recalled: 71 issues closed during
2026-11-29, **16** of those at or before the tag (they belong to the previous window),
leaving **55** after it that day, plus **5** more on 2026-11-30 — 55 + 5 = 60. Read at
2026-11-30T01:37Z, after #267, the last open issue, closed and left the tracker empty.

Issue refs, for the naming check and for a reader who wants the receipt — 49 of the 60
appear in the commit subjects of the range; the other 11 (#136, #150, #166, #171, #226,
#227, #229, #245, #259, #263, #264) were closed by the campaign's own sweeps rather
than by a commit of their own:
#134, #136, #149, #150, #158, #159, #160, #161, #162, #163, #166, #167, #171, #177, #178, #183, #184, #185, #188, #190, #191, #196, #201, #211, #213, #221, #222, #223, #226, #227, #228, #229, #230, #231, #232, #236, #237, #245, #246, #247, #248, #249, #250, #251, #252, #253, #254, #255, #256, #257, #258, #259, #261, #262, #263, #264, #265, #266, #267, #268

### What this version is

The c30 review cycle plus the campaign that followed it: every routed tool defect
filed, fixed, gated and closed. Three clusters landed through lane worktrees, each
merged by the parent lane after a full battery.

**The ship receipt (#158).** LEG1 already bound the gate verdict to a SUBJECT, but
nothing bound the build and the artifact to the sha actually shipped. `oc-verify-job`
now runs after LEG4 GREEN and before the swap; `oc-verify-artifact` runs after the
swap and before `DONE SWAPPED`. No new verifier — both already existed. #258's
finding stands as filed (2026-11-29T17:25, against the then-current log): across
98,108 logged rows, `oc-verify-job` had **zero invocations from the ship chain**, so
a binding can be present in code and absent in practice. Re-measured now, at 99,178
rows, it has 12 rows — 5 `--help`, 5 usage errors, and 2 probes against a synthetic
sha — and **still zero from a real chain**, which is the shape this change closes.
The figures differ because the log grew; the predicate (a ship-chain invocation) is
the one that matters and it was 0 then and 0 until this lands. Twelve-row neuter
matrix, each deleting exactly one guard, every row measured rather than remembered.

**The receipt's own classes (#158).** "No job evidence" was ONE exit code covering
two different repairs: a corrupt writer (the receipt carries no job at all) and a
workflow that stopped running its gate (a job ran and was SKIPPED). They send a lane
to different places, and a single code let a deletion of either guard pass unnoticed.
Split to rc 5 / rc 9 / rc 10, all funnelling into the chain's existing `die 4` — no
new `oc-ship` exit code.

**The ledger's hot path (#177).** `oc-ledger stamp` did ~10 full-file passes over the
JSONL per 200-byte append. Now one, with the JSON view off the append path. Measured
2626.0 ms → 597.5 ms median, **4.39×**, outputs byte-identical (20,011 rows /
4,594,547 B, zero duplicates, zero gaps).

Regime, because a latency figure without one is not evidence: the live ledger
store (20,011 rows / 4.4 MB), 15 `jq` calls per append, single process, no
concurrent battery on the box, same tree both sides. This is a small-payload
class — a figure from a 100k-row store would not transfer to it and vice versa. The neuter that mattered: disabling the
tail gate left all 918 legacy arms green, which is how the untested JSONL branch
surfaced.

**The battery's load-sensitive legs (#267).** Two defects in one, both about a
receipt that could not tell a busy box from a broken tool. `test_branch_sweep` ran
`timeout -s TERM 2` regardless of the machine, so under sibling load the interrupt
fired *before* any deletion and the run reported a #257 journaling regression that did
not exist; the bound is now measured per run — one uninterrupted sweep stamps
time-to-first-deletion off the live stream and `_calibrated_bound` sizes the window at
`max(2·t_first, t_first + 25% of the rest)`, one term per control the constant stood
in for, printed every run (`first deletion 0.297s, full sweep 6.960s -> SIGTERM at
1.96s`; under load 26 it measured 2.39s to first deletion, past the old 2s). And a leg
that passed only on retry was invisible: `retried` is now receipt field 22 — sorted,
de-duplicated, `[]` on a clean run — with `LOAD_SENSITIVE` widened to the measured
`{oc-ledger, oc-attrib, oc-features}`; only a *second-attempt pass* is recorded, so a
leg that fails twice records nothing and reds the run. Full battery `698 passed, 0
failed` (baseline 678; the 20 extra legs are this issue's own), and every guard was
proven red before it was kept — including the first static "no hard-coded second"
check, which was vacuous (it passed with `bound_s=2` in the file because its regex
matched only one shape) and was rewritten to check both.

### The defect worth naming

`oc-issue-close` guard 4 refused **every** close, including issues whose fixing
commit was the tip commit. `git log | grep -q` under `set -o pipefail` returns 141 —
grep exits at the first match, git takes SIGPIPE, the pipeline's status is the
failure, and the `if !` inverted it into "no match". The selftest could not have
caught it: its fixture holds two commits, so git finishes before grep exits. The arm
that does catch it needs a 302-commit log with the naming commit at the TIP — the
position is the whole discriminator, since an OLDEST-position naming commit returns
0 even when the buggy shape is in place (measured 0 0 0 0 0 buggy vs 141 141 141 141
141 at the tip). Filed #268, fixed, and then used to close #158, #265, #266 and
itself.

Same class as #266 one layer down: `oc_session_trailer` swallowed
`git interpret-trailers`' exit status, so under fork pressure (this box's
`pids.max=64`) a starved fork made git exit 128, the trailer degraded to empty, and
`oc-attrib` reported the commit as unsigned — failing at its first MAPPING assertion,
which describes a mapping bug when the cause is external and transient. The
extraction moved inside the function so no caller's shell options can mask it, and
the doc-comment's promised grep fallback was deleted rather than implemented: the
fallback does not exist and could not work (last-wins over an ordered trailer stack
is precisely what a grep cannot express).

### The measurement that was wrong three times

#263 asked whether every register row must document every code its tool emits. The
first answer was "49 of 54 rows omit one" — and it was an artifact of splitting
markdown table rows on `|` when the cells contain **escaped** pipes
(`monotonic\|rewritten`), so every column after the first `\|` was garbage. The
honest figure, with cells split on unescaped pipes only and selftest bodies,
heredoc gh-stubs and comments excluded, is a handful — and of those, `oc-audit-ship`
rc 3 and `oc-ship` rc 1 were real and are fixed here; the rest were instrument noise.

Two lessons are in MEMORY.md rather than here, because they are about measuring, not
about shipping: split on `(?<!\\)\|`, and track the ENCLOSING FUNCTION when
excluding selftest bodies — grepping for the word `selftest` on a single line catches
helper definitions and misses blocks.

### One upstream fix rode along

`fix(harvest)`: the MODE usage block's `--help` executed phantom commands (#618,
fork tracker). Separate from the factory campaign; named here so the version record
is complete rather than nearly complete.

### Not in this version

#267 (load-sensitive gate legs) is filed and has its own lane. Three batteries at one
clean tree failed on three DIFFERENT legs, each passing standalone — the battery is
the version-bump gate, so a load flake blocks shipping in a way that looks like a
code defect. The fix is a mechanism, not another point fix, and it ships next.

## v0.4.357 — the locator v0.4.356 named does not reach the row

**Bundled commits:** this bump (single change).

v0.4.356 replaced a row-number citation with "located by `oc-ledger events` and its
own text". That locator is WRONG, and the check that catches it is the one the
correction was supposed to satisfy: `oc-ledger events` defaults to a 20-row window,
and the row is 8,000-odd rows back — `oc-ledger events | grep -c '^17127'` → **0**.
What `events` does return are two skill-bump rows that merely MENTION the token,
which is the worse failure: a reader who greps gets hits and no reason to doubt them.

The locator that works is already in the same sentence: `oc-ledger mode --factory
<key>` prints a NOTE listing exactly the unscoped `MODE:` rows it declines to count,
and that NOTE names this one. Verified three ways before writing it —
`events --all | grep -c 'MODE: FACTORY-PAUSED'` → 1, `mode --factory opencrabs-dev |
grep -c 17127` → 1, and default `events` → 0. The law now names the working form and
states the failure mode of the broken one, so the next reader does not have to
rediscover it.

### The shape worth keeping

A citation is a claim that it RESOLVES, and "the tool mentions this" is not the test —
the test is running the reader's exact command from a cold start. v0.4.356 passed a
grep over the ledger FILE and failed the command it told readers to type. Same class
as a summary asserting an action was not taken: the check and the claim were made by
different instruments.

## v0.4.356 — a row cites its SUBJECT, never its number (v0.4.355's citation repaired)

**Bundled commits:** this bump (single change).

v0.4.355 added the `FACTORY-PAUSED` clause to §CONSENT REGISTER and cited the row as
`n=17127`. That is the one thing AGENTS.md rule 8 forbids in a durable record: a row's
`n` is assigned at APPEND and MOVES on every re-mint, so a number can never be a
pointer. The citation was survivable only because the same sentence names the subject
("the meta-factory's `MODE: FACTORY-PAUSED`, a CRON-PAUSE order, owner 2026-11-17") —
the law resolved without the number, so nothing was broken, but the number was a
liability the next re-mint would silently convert into a wrong reference.

The law line now cites the subject and the LOCATOR instead: "the meta-factory's
`MODE: FACTORY-PAUSED` row (a CRON-PAUSE order, owner 2026-11-17, located by
`oc-ledger events` and its own text)". Verified resolvable before writing it:
`oc-ledger events | grep -c FACTORY-PAUSED` → 1, and that row is still the newest
`MODE:`-bearing declaration on the ledger (the four later `MODE` hits are prose
MENTIONS, not declarations — `mode --factory opencrabs-dev` counts neither them nor
the two unscoped rows).

The three CHANGELOG occurrences of `n=17127` are left alone deliberately: a dated
version entry is a historical record, not a live pointer, and rewriting history to
match a later convention would destroy the provenance the number provides there.

## v0.4.355 — MODE register: `FACTORY-PAUSED` is a cron order, not a filing state (#185 leg 2)

**Bundled commits:** this bump (single change) + `e14062110` (#184's doc half —
`commit-pending` and `roster-repair` registered in the RC-CONTRACT verb row, plus a
leg that catches the NEXT unregistered verb; landed by another lane before this bump)
+ `46707d80b` (#209 — a valueless flag must not spin: `shift 2` with one argument
left fails rc 1 and consumes nothing, so a `while [ $# -gt 0 ]` around it never
terminates. Four parsers had that shape — `oc-ledger ack --at`, and `claim --by`,
`--issue`, `--what`, plus `oc-review-persist --dir` — each now guarded with
`[ $# -ge 2 ] || die 2 "<verb>: <flag> needs a value"`. Selftest 792 → 796, the four
new arms running under `timeout 5` so rc 124 is itself the failure).

### The question, and why it is not a third state

#185 leg 2 asks whether `MODE: FACTORY-PAUSED` (ledger n=17127) is a legal third
filing state or a row to re-stamp. Read from the row's own text it is neither: the
owner order it records is *"This project (meta factory) is being put on pause.
Disable its crons"* — an OPERATIONAL pause, executed by setting 11 `factory-*` jobs
`enabled=0`. It says nothing about whether anything may be filed upstream, and it
was stamped with a `MODE:` prefix because that is the ledger's declaration
vocabulary, not because it declared a mode.

Making it a third filing state would conflate two axes: a paused factory still has
a filing mode, and that mode is whatever its own `MODE:` row says. So the register
now names it as a **non-filing declaration** on the MODE axis — it resolves the
filing gate to FORK-STANDING (nothing filed), which is also the fail-closed default,
so the explicit reading and the default agree. The append-only row is NAMED and
left unaltered; nothing is re-stamped to fit a grammar it was not written in.

### The stale premise this corrects

#185 measured `grep -rn 'FACTORY-PAUSED'` over the skill tree as **0 hits**. That is
no longer true and was not true at filing either — `harvest.md:28,34` name the token,
and `CHANGELOG.md:606,608,684` document the incident. What was missing was not a hit
but a RULING: the token appeared only as a historical hazard, never as a value a
reader could resolve. That is now in §CONSENT REGISTER.

### The scoped read is law, not just procedure

The register said *"the newest `MODE:` row is the authority"* while the shipped verb
REFUSES an unscoped read (rc 2, the #220 fix). Law and procedure disagreed, and the
law's version was the unsafe one: on a shared ledger a foreign factory's row outranks
yours on recency alone — which is exactly how n=17127 was returned as opencrabs-dev's
ruling. §CONSENT REGISTER now names `oc-ledger mode --factory <key>` as the read.

## v0.4.354 — `roster repair`: a voided enrollment is not a missing one (#233)

**Bundled commits:** this bump (single change).

### The work order, and why it was built backwards

#233 asked for a verb that reconciles every `roster-enroll` event against
`.workers[]` and rewrites the missing rows. Built literally, that resurrects four
rows the ledger **deliberately voided**: the ops lane the owner ruled is not an
opencrabs-dev editor, two phantoms retired in the 42744 succession, and one row
enrolled under the wrong uuid. Event-presence is an **attempt**, not membership.

`oc-ledger roster repair [--check|--repair] [--json] [--why TEXT]` therefore
carries a three-part void predicate. A row is VOIDED only when a reversal row
satisfies **all** of:

1. **void-capable kind** — `amendment`, `ruling`, `roster-hygiene`, `roster-retire`, `incident`, `note`;
2. **a void VERB in its text** — `VOID|RETIRED|RETIRE|invalid|phantom|WRONG uuid|NOT a dev-team member|mis-stamp`;
3. **an EXACT reference** — the full uuid, or the enroll event's own `n`.

Each leg is discriminating and each has an arm that fails without it:

| leg omitted | arm that goes red | the live row that proves it |
|---|---|---|
| (1) kind filter | `rr-voided-is-named` | a `note` row voids n=1666 |
| (2) void verb | `rr-confirm-not-void` | n=1674 is a `ruling` that **CONFIRMS** e14ea3a3 |
| (3) exact reference | `rr-prefix-not-void` | n=5146 prunes two uuids sharing prefix `776a1fe5` |

Leg (2) is not decoration: kind + reference alone reads a ratification as a
revocation. Leg (3) is the same trap one surface over — the voiding rows name
8-char **prefixes**, and two of the eleven rows n=5146 pruned are different
sessions sharing `776a1fe5`.

Because the reversals all predate `retire`, no structured signal exists — the void
lives in the row's text. That is stated in the verb, not worked around.

### Measured on the live store

```
VOIDED   n=1567  776a1fe5-…  <- n=1570 amendment
VOIDED   n=1666  53322531-…  <- n=1679 note, n=1681 ruling, n=1697 ruling
VOIDED   n=1669  e14ea3a3-…  <- n=1700 ruling
VOIDED   n=2457  359fe71b-…  <- n=2705 incident
GENUINE  n=20361 f82b4383-…
roster repair: 1 genuine orphan(s) of 5; 4 voided by a recorded reversal
```

The single genuine orphan is `f82b4383`, enrolled 14:16:40Z on 2026-11-29 by the
#193 fast path that wrote `events.jsonl` and skipped `workers.json`; #193's fix
(`08b9c90ea`) landed 20:00:28Z the same day, so the window is closed.

### rc contract

`0` nothing to repair (or `--repair` completed) · `1` GENUINE orphans exist (a
**verdict**, like `roster`'s NO-MATCH) · `2` usage · `3` ledger unreadable.
`--check` is the read-only form and writes nothing.

### Fixture defect found by the arms themselves

The first run was 10/10 red at rc 3 — not the verb, the fixture: `rrfix()` wrote
`events.jsonl` as **one line containing an array**, and `ledger_load`'s `jq -s`
slurped it into `[[…]]`, so every `.kind` index died. `events.jsonl` is JSONL —
one event per object line — and the fixture now emits exactly that. The arms were
wrong, the verb was not; fixed in the arms, and the ten arms have never been red
since.