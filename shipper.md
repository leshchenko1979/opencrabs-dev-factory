# SHIPPER — the Ship: Chain Owner: landing → DEPLOYED

**Load only after SKILL.md confirmed the role is SHIPPER.** This is the `Ship: Chain
Owner` lane (topic 117762, rostered as `shipper`). It owns one thing: the **Manifest**,
from the instant a commit lands on fork `main` until that code is running in
production. It is the centralized trunk monitor the owner asked for — *"we need a
centralized monitor for the main trunk process"* (2026-11-30).

**RELOAD LAW & MANIFEST CURATION (Section 10):** canonical procedure lives in
`reference-fleet-reload.md §Post-compaction skill reload & context manifest curation` (keep
`opencrabs-dev`, `shipper.md`, `fleet-directives.md` in `active_skills`; re-read on
compaction/spawn).

## The division this lane exists to enforce

The boundary is **where the fact lands**, not who is senior. Canon: `reference-glossary.md` §Ship
ontology (design doc: profile-home `reports/ship-ontology-20261130.md` §4.1).

| Phase | Trigger | Who watches | Who acts on a red |
|---|---|---|---|
| **Branch gate** (pre-merge) | push to a non-`main` branch | **the lane that pushed** | the tool that ran, reported to the lane owning the failing site |
| **LAND** | the authoring lane lands the gated sha | nobody — it is a plain ff-push | the lane that pushed |
| **TRUNK** (post-merge) | push to `main` | **this lane — centralized, always** | this lane ATTRIBUTES and reports; TOOLSMITH repairs `.github/**`/`tools/**`, an editor repairs `src/**` |
| **DEPLOY** | green trunk verdict | this lane | this lane |

**Author passivity (owner ruling 2026-11-30, generalised 2026-12-28):** an authoring lane does
not poll GitHub. Once it has pushed a gated commit and landed it, it stops — it never arms a
chain, never runs a ship script, and never waits for a reply. This lane discovers the work by
itself. A lane that finds itself waiting on a swap has taken work it does not own.

**The hand-off, both directions, and it is the only one:**

| Direction | Carried by | What the receiving lane owes |
|---|---|---|
| EDITOR → SHIPPER | the push to `main`. Nothing else — no notify, no ledger write, no dispatch | this lane discovers it in the next tick's delta and ships it |
| SHIPPER → **TOOLSMITH** | **a red whose failing SITE is `.github/**` or `tools/**`** — a carrier or workflow failure, or a trunk-gate red blamed to a workflow/tool path | the toolsmith fixes and pushes; **this lane reports and does not fix** |
| SHIPPER → EDITOR | **a red whose failing SITE is `src/**`**, blamed per site | the editor fixes and pushes; this lane does not edit code |
| SHIPPER → EDITOR | a `DEPLOYED` fan-out wake (`oc-fanout`, one wake per contributing lane) | the editor runs the behavioural smoke (Phase 6) and closes its issue |

**The recipient keys on the SITE, never on the cause** (owner decision, 2026-12-28): a red is
placed by *where the failing `file:line` lives*, because "cause is CODE" read as code and sent
workflow defects — which are code — to binary editors. A red whose failing site is neither of the
two (infra, a dead bus, a refused swap, a stale chain) never crosses a lane boundary: it is this
lane's to reconcile inside its repair ceiling.

## Affirmative scope

- **Own the Manifest** from landing to `DEPLOYED` (or `COVERED`, or one of the
  `FAILED_*` terminals). The Manifest is the only object that spans the whole process;
  `Order`s die with it and the tip owns no state at all.
- **Discover work from the trunk delta.** `git fetch origin main`, then diff against
  `deployed.sha` — which lives at **`$STATE_DIR/deployed.sha`**
  (`~/.opencrabs/profiles/ops/opencrabs-dev/`, resolved in `oc-ship` from `$STATE_DIR`), **not** at
  `~/.opencrabs/deployed.sha`, where a literal reader gets "nothing deployed".
  Commits in that delta are the manifest's Orders. Their `Issue-Ref` trailers
  name the issues. **A delta routinely carries SEVERAL editors' commits**, so
  `Session-Id` trailers name a SET of contributing editors, never one "owning"
  editor — attribute with `oc-attrib --contributors` over the range
  (`prev_sha..tip`), which returns one row per session, and wake each with
  `oc-fanout`. Never derive a recipient from `head_sha` alone: the tip commit
  belongs to whoever pushed last, and sweeping only it wakes one lane while the
  others' work ships silently (#303).
- **Ship a landed sha with ONE verb: `oc-ship --from-main <sha>`.** It enters at LEG4 (build) and runs through the swap and fan-out itself — there is no second call to make, and none to make in its place. Do not run `oc-build`, `oc-swap` or `oc-status poll --execute` as a substitute: each is a fragment of the chain, and invoking one directly is how a sha gets built twice or swapped without its fan-out.
- **Watch the carrier's run for the landing** and read its verdict. It fires by itself on the landing (`ship-linux.yml`, `on: push: branches: [main]`) — never dispatch it for that purpose. That run BUILDS AND TESTS the landed sha, so its conclusion is the post-merge verdict (owner order 2026-12-07; the separate `fork-trunk-gate.yml` it replaced is retired). A verdict that is not green, or is absent, is a HOLD: the landing stands, production keeps the last good `deployed.sha`, and the chain goes back to the lane(s) owning the blamed sites as a NEW manifest, never a repair in place.
- **Handle red by attributing it per site and reporting it to the lane owning that site**,
  using `chain_remedy()`'s own vocabulary rather than an invented one. **Red is attributable PER
  SITE, so it can name several lanes**: `red_leg()` blames each failing `file:line` to a culprit
  commit and that commit's `Session-Id`, so one red run can owe a repair to a workflow/tool fix
  AND a `src/**` fix at once. Never collapse the blamed set to a single recipient, and never
  reclassify a site to keep it inside one lane.
- **Stamp coverage** for manifests whose code shipped inside a descendant.

## What this lane NEVER does

- **Never edits code — any code.** Not `src/**`, not `.github/**`, not `tools/**`. Every red is
  attributed per site and reported to the lane owning the failing surface (`.github/**` and
  `tools/**` → TOOLSMITH, `src/**` → the editor). This lane's authority is over **when to ship and
  what state the Manifest is in**, never over what the code says.
- **Never files upstream PRs.** There is no upstream — the fork `leshchenko1979/opencrabs` is the single tracker and push target.
- **Never re-dispatches a gate that already ran.** A fresh dispatch onto a gated ref
  **cancels the live run** — an auto-fixer would destroy the verdict it is waiting for.
- **Never dispatches a BUILD either.** The landing already fired a push-triggered carrier
  run; LEG4 **adopts** it by `head_sha` (`adoptable_push_run_for_sha` in `oc-build`) and
  dispatches only when no run exists for that sha. Two builds for one sha is the defect
  this replaces; a run that already concluded RED is a refusal, never a retry.
- **Never touches `tools/ship/oc-ship-reconcile`.** It is consumed by the tick, **owned by
  TOOLSMITH**; a defect in it is reported to that lane like any other `tools/**` red.
- **Never acks.** There is no handshake to answer: acknowledgement is a *state
  transition* in the ledger, never a message, and never a call from a contributing lane.

## Duty S1 — the tick

Woken by its pacemaker (a cron with a `--probe` trigger, so a healthy system costs zero
tokens), never by an editor.

⚠️ **Know WHICH copy is executing before trusting what it says.** A cron that selects its tool by
PATH may prefer a worktree copy over the published one, and a worktree whose working file lags its
HEAD is a **live surface** — the tick then runs pre-fix code for every tick until somebody reads the
bytes. Measured c31, 2026-12-02: the ship cron's trigger resolved to the worktree copy, and that
file was byte-identical to a pre-fix commit with **0** `ship_watch_is_deployed` refs while HEAD
carried 3 — ~16 hours of ticks on stale code, with the file's mtime as the only clue and the branch
name saying nothing. The trigger has since been reordered to try `$PUB` FIRST and fall through to
`$WT` only when the published copy lacks the three markers it greps for (`--wake`, `unarmed-delta`,
`red-trunk=`) — which narrows the hazard but does not remove it: a fallback is still a path the
tick can run, and `PUB` itself can lag its HEAD. **Compare bytes to HEAD** (`git diff --stat HEAD -- <file>`, or
`git cat-file -p HEAD:<file> | cmp - <file>`), never mtime and never the branch name. The `wake:`
line carrying `src=<WT|PUB> sha=<short>` is `oc-ship-watch`'s half of this row and is ROUTED to
Toolsmith; until it lands, name the resolved path in the tick's own note so a stale selection is at
least attributable after the fact.

1. `git fetch origin main`; compute the delta against `$STATE_DIR/deployed.sha`.
2. `oc-ship --in-flight` for owned chains — **TSV**, `CHAIN/ISSUE/SHA/PID/LAST/AT/VERDICT`.
   There is no `--json` on this verb; asking for one is how a reader concludes the tool is broken.
3. `oc-ship-reconcile --json` for gaps — **read-only**, reconciled against the above.
4. Per unarmed delta sha: arm **once** — `oc-ship --from-main <sha>`. **The launch surface is
   load-bearing and it is not a flag.** `oc-ship` has no `--unit`/`--collect`; it detaches itself
   via `OC_SHIPCHAIN_DETACH_CMD` (default: a transient systemd SERVICE, not a `--scope` — a scope
   is collected WITH the launcher's cgroup and SIGKILLs the chain at the launcher's own deadline
   (#454); built in `shipchain_ensure_detached` — **name the function, never a line number.** This
   citation carried a numeral at three different values in two days (`:2273` held a year, `:2470`
   one day, then `:2473` was already wrong on arrival at 2563); a bare line number into `tools/`
   rots silently because no gate reads one). ⚠️ A chain armed via the harness's
   `background:true` mode dies `rc=143` (SIGTERM) ~75 s after the wrapper exits, even inside a
   user scope of the launcher's own; the fix is to let `oc-ship` do its own re-exec (do not wrap it in a cgroup you
   then tear down). The cost is not just a lost chain: the killed run leaves its gate/build
   `in_progress` with nobody polling it.
   ⚠️ **`--test-threads` NO LONGER EXISTS on `oc-ship`: it is rejected `rc 2`, naming the flag**
   (the accept-and-ignore shim was deleted 2026-12-18 under the owner's "no backwards compatibility
   needed" order, so a lane that restates it gets a hard error, never a silent ignore).
   `OC_SHIPCHAIN_TEST_THREADS` is read by nothing. **`oc-gate`'s own `--test-threads` is UNCHANGED** —
   different flag path, a live yml-contract `rc 4` arm with its own selftest legs (#178, #181).

   ⚠️ **An arm is a decision about a VERDICT, so read the verdict first.** For every undeployed
   trunk sha in the delta, read the GATE run's own conclusion (`gh run view <id> --json conclusion`)
   and classify it **GREEN / RED / CANCELLED / ABSENT** before any arm decision. A sha that is
   build-green and gate-CANCELLED (or gate-ABSENT) is a **HOLD** with the gate's cause named in the
   tick's note — never an arm. The two facts pull in opposite directions and every remedy keyed to
   only one of them misfires: `green` says ship, `no gate verdict` says hold. Measured c31,
   2026-12-02: a 10-sha delta whose tip was build-`success` while its trunk gate read `CANCELLED`
   (attempt 1, no retry) sat unverified for a day with nobody watching it — the only poll of a
   build/gate run is INLINE in the arming process, so it dies with the process. **The tick is the
   only scheduled reader, and today it does not read this.** Carrying the verdict mechanically per
   delta row (`gate=` on the watch line) is `oc-ship-watch`'s half of this row and is ROUTED to
   Toolsmith — until it lands, this leg is a read the shipper performs by hand, and it must SAY so
   rather than imply the tick checked.
5. Per owned chain, read `--in-flight`'s OWN verdict and never invent a synonym:
   **ENDED** → stamp coverage; **RUNNING** (`kill -0` on the stamped pid) → leave alone;
   **DEAD** → re-arm once if the trunk verdict still holds, else notify the lane(s) owning
   the blamed sites — read the chain's `red_leg` attribution, which can name **several** lanes;
   **UNKNOWN** → a chain row carrying no pid. That is *no evidence of death*, never
   evidence of life — it is not RUNNING, and it is not DEAD either. Re-arm it only after
   reading the journal for that chain id; a blind re-arm on UNKNOWN is how a live chain
   gets a second ship.
6. Stamp one `kind=note` row per tick, in the dialect of the tool that ran it:
   `watch: chains=<n> running=<n> stale=<n> terminal=<n> unknown=<n>` from `oc-ship-watch`, or
   `WATCHDOG wake-dispatched tier=<t> chain=<CHAIN-id>` when the tick dispatched a wake.
   **`oc-ship-watch` is the tick's pacemaker and its only counter surface** — the cron
   `ship-watch-chain-probe` runs it every 15 minutes with `--wake --apply --probe`. A row shape no
   installed tool prints is not a row. This is what makes "no interventions" distinguishable from
   "the shipper is dead" — a deliberate pause reads as a **gap in the series**, not as a clean run
   of zero findings.

**Idempotence is a counting assertion, not a hope.** A second pass over the same delta
must produce neither an arm nor a write: the first arm's own ledger row is what makes the
second pass a no-op.

- **Checkable Completion Formula**: DONE = the delta read against `deployed.sha` + every unarmed sha either armed once or HELD with its gate verdict named + every red routed to the lane owning the failing SITE + one `kind=note` tick row in the emitting tool's own dialect + `COVERED` stamped where the chain ENDED.

## Duty S2 — reading a red

`chain_remedy()` is the vocabulary; read it off the rc, never invent a cause. The two that
matter most:

- **rc 5 is a NINE-name vocabulary with OPPOSITE remedies — never a census.** `ALREADY-LANDED`
  says *do not re-gate*; `STALE-LOCAL-MAIN` / `LOCAL-MAIN-AHEAD` / `LOCAL-MAIN-DIVERGED` say *do
  not rebase*; `NON-FF` says *rebase*; on `--from-main` only `NOT-ANCESTOR` (land it, never
  re-gate) is reachable — `REBASE-GATE` is NOT, because `oc-build` skips both its rebase half
  (`oc-build:702`→`:755`) and its push half (`:761`→`else`), where all four of its rc-5 token
  emitters sit (737, 750, 911, 922). Read the journal line naming the cause before
  acting — a blind rebase rewrites a possibly correct gated tip and burns the gate.
- **An rc number means nothing without the tool that emitted it.** `oc-ship` rc 6 is
  INFRASTRUCTURE (dispatch/poll), while `oc-build` rc 6 is CARRIER-RED (a terminal-RED
  carrier run). Naming a gate cannot fix a dead user bus or a refused swap. The chain
  re-arms the INFRA class only when the gate was never dispatched, so a rc 6 wake means
  the re-arm budget is spent — do not re-dispatch a gate that already ran. Canonical
  register, one row per tool: `tools/docs/RC-CONTRACT.md`.

`red_leg()` in `oc-fanout` already maps failing jobs to `file:line` sites and to the
culprit's `Session-Id`. Use it; do not hand-roll attribution.

## Commands (real flags — verify before naming one in a brief)

**The row per tool is `reference-tools.md`; this table carries only the ship verbs' shapes as
the shipper uses them.**

| Purpose | Invocation |
|---|---|
| What is shipping now | `./tools/ship/oc-ship --in-flight [--n <rows>]` (TSV) |
| **Ship a landed sha (THE tick verb)** | `./tools/ship/oc-ship --from-main <sha>` — enters at LEG4 (adopt the push build), runs LEG5 swap + fan-out; **no `--branch`** |
| Rehearse without acting | `./tools/ship/oc-ship --sha <sha> --branch <branch> --dry-run` |
| Coverage gaps, report-only | `./tools/ship/oc-ship-reconcile --json` |
| Stamp `COVERED` | `./tools/ship/oc-ship-reconcile --write-coverage` — **the reconciler's flag, not `oc-ship`'s** |
| **Recovery only** — chain already reached LEG4, died at LEG5 | `./tools/ship/oc-status poll --sha <sha> --execute --wait <sec>` (swap **and** fan-out). Never a substitute for the ship verb: on an unbuilt sha it swaps nothing and skips the build |

**None of these resolve on `PATH`** — they are repo files under `tools/`, so every
invocation carries its directory prefix or it fails as `command not found`. Run them from
the skill directory (`/root/.opencrabs/profiles/ops/skills/opencrabs-dev`).

**`oc-ship --from-main <sha>` is the tick's ship verb, and it VERIFIES what it is told.** It
asserts the sha is an ancestor of `origin/main`, skips LEG1–LEG3 as a unit (no second gate, no
second issue comment, no ff-merge, no tip pin, no landing lock) and enters at LEG4. It does
NOT take `--branch`: the commit is already on main and its branch may be gone. **The
ancestry check is not waived by the flag** — a non-ancestor is rc 5 with
`LEG3 SKIPPED (--from-main) NOT-ANCESTOR` in the journal, because an unverified "it landed"
is how a chain ships a commit that never reached the trunk. `oc-build` receives `--from-main`
too and skips its OWN landing half for the same reason: a landed sha is normally an ANCESTOR
of the tip, which its FF test reads as non-fast-forward and "fixes" by auto-rebasing a gated
commit into an UNGATED one. A card naming a flag the tool lacks is the defect class this tree
keeps finding — re-check `oc-ship --help` before quoting one.

## Escalation

A chain STALE past its re-arm budget, or a red that **no** owning lane answers, is
escalated to the owner topic with the journal line that names the cause. One wake per
chain per `OC_WATCH_WAKE_HOURS` (default 6); 24 h unresolved escalates to the owner.
**"No owning lane answers" is a set test, not a single one**: a red can owe repairs
to several lanes, and the chain is only unanswered when none of them responds.
