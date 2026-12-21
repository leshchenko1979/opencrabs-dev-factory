# S2 swap-leg journal spec — for the swap-leg wiring (live since v0.4.62; title "(proposal)" retired lens A13 v0.4.89)

## Law being satisfied

Canonical: `reference-fleet-ops.md §Tool logging rule` — every state-changing step writes a
timestamped, append-only journal line (input, action, outcome, exit code) to durable
storage BEFORE the next step begins. Applied here: a swap unreconstructable from journal
+ markers alone is NOT DONE; chat-scroll archaeology is failure.

## Journal location

`STATE_DIR/oc-deploy/journal/swap-<short-sha>-<epoch>.jsonl` — one file per swap attempt,
append-only, every line fsync'd before the next step starts. (Live `oc-swap`
writes the 8-char short sha + an epoch suffix — the epoch disambiguates repeat
swaps of the same sha.) STATE_DIR = the state
dir the deploy stage tools already own for `deployed.sha`.

## Line shape (one JSON object per line)

```json
{"ts":"<RFC3339Z>","step":"<name>","seq":<n>,"exit":<int|null>, ...step fields...}
```

`seq` monotonic per file. A missing line after a crash pinpoints the crash step:
last present line = last completed step.

## Required swap-leg line vocabulary (extends existing `dispatch`)

| # | step | fields | when |
|---|------|--------|------|
| 1 | `dispatch` | (existing) order sha, run_id | dispatch lands |
| 2 | `auto-swap` | sha, run_id, reason=green-run, consent=eliminated-owner-2026-08-28 | first line after journal init — GREEN run + artifact verify IS the authorization. (`consent` is RETIRED 2026-08-28 18:50Z; older journals may carry it) |
| 3 | `backup` | backup_path, backup_sha256, bytes | immediately after backup created. Skip → exit≠0 + skipped_reason; prod swap MUST NOT proceed |
| 4 | `verify` | run_id, source_ref, artifact_sha256, features, verify_exit, provenance | after oc-verify-artifact; verify_exit≠0 HALTS |
| 5 | `install` | old_sha256, new_sha256, bytes, method=install+mv | after atomic mv |
| 6 | `seal` | baseline_path, cycle, seal_exit | after oc-seal; seal_exit≠0 HALTS before restart |
| 7 | `restart` | unit, systemd_run_exit | chained unit accepted |
| 8 | `post-verify` | is_active, disk_sha256, expected_sha256, marker_sha, marker_meta, meta_expect, match | post-bounce leg, from the chained unit's output; any mismatch → exit=1 |
| 9 | `marker-write` | deployed_sha_path, deployed_sha, wrote | after marker write (below) |
| 10 | `receipt` | topics[], a2a_accepted, a2a_outcome, a2a_why, note (rollback legs add `result:"rolled-back"`) | after receipts posted |
| 11 | `rollback` | restored_backup, restored_sha256, reason, also_restored | conditional; restart+post-verify lines repeat after it |

The same journal also carries these step types, emitted by `oc-swap` but outside the
eleven-step minimum above (they are why a reader should never assume the vocabulary is
exhaustive):

| step | fields | when |
|---|---|---|
| `priority` | class, nice, ioprio, applied | immediately after journal init — the scheduling class the swap ran under |
| `guard` | reason + per-reason fields (`deployed_sha`/`deployed_features`/`requested_features`, `current_deployed`/`incoming_sha`/`rewritten_twin`, `justification`/`actor`) | same-sha / already-deployed / lineage guards; exit=2 rows are refusals |
| `sidecar-unit` | unit, action, old_sha256, new_sha256 (or restart_exit) | per-sidecar bounce, only on a GREEN swap that opted the fan-out in (`OC_SWAP_SIDECARS`, owner order 2026-12-15 — default OFF) |
| `sidecar-sync` | restarted, in_sync, failed, detail[] | after the sidecar pass; the DEFAULT row is the skip `{"skipped":"drill-or-sandbox-or-disabled"}` (opt-in off, sandbox target, or DRILL) |
| `fanout` | run | after the notify fan-out fires |
| `publish` | rc, issue, nonfatal, rolling_tag | rolling-tag publish; non-fatal by design |

## Marker writes (the 03:11Z gap — HQ had to hand-restore)

The swap tooling itself writes, between `seal` and `restart` (so markers reflect
intent even if the restart crashes):

- `STATE_DIR/deployed.sha` — the full 40-char source sha + newline
- `STATE_DIR/deployed.meta.json` — `{sha, run_id, artifact_sha256, features, swapped_at, auth:"auto-swap", prev_sha}` (live marker shape — no `consent_msgid`, consent eliminated 2026-08-28)

`post-verify` re-reads both; any mismatch or absence → its journal line carries
exit=1 and the swap is reported UNSEALED even if the binary answers health.

## Mandatory ledger stamp

Every swap attempt (success OR rollback) ends with a workers-ledger stamp:
`kind="swap-result"`, lane, sha-bound, body quoting journal lines 5+8+9
(install + post-verify + marker-write). Ledger stamp failure ⇒ swap reported
UNSEALED regardless of binary health; the next cron/human check treats UNSEALED
as an incident. No receipt post before the stamp lands.

## Acceptance criteria

**(1) PRIMARY — behaviour after the swap:** the running unit answers as the target
build (`oc-status status` matches disk) AND a live probe of the swapped feature's
own path passes. A swap is not accepted on journal completeness alone.

**(2) SECONDARY — reconstruction:** `kill -9` a staging swap mid-flight; from
journal + deployed.* markers ALONE an operator must answer which binary is on
disk, which step crashed, and whether auth (auto-swap) covered the attempt. Any
answer requiring chat history = the reconstruction leg is not met.

## Fan-out legs (re-homed from SKILL.md §Session-notify loop, v0.4.80 — lens B F4)

- After a healthy swap `oc-fanout fanout --run <id>` extracts contributors over
  the range `oc-fanout` reads as `bsha` (`tools/ship/oc-fanout`, the
  `range="${prev:-?}..${bsha}"` assignment — cite the symbol, never a line number;
  right edge = that built sha, never the run
  object's `headSha` and never "current main" — a merge landing mid-build leaves
  main ahead of the binary), notifies each contributing editor's session
  about the new binary, then records `{sha, run_id, contributors}` to the
  baseline state file (`oc-seal`; canonical:
  `/root/.opencrabs/profiles/ops/opencrabs-dev/baseline.json`) — its `sha` is
  the left edge of the next attribution range. LIVE since v0.4.37: `oc-fanout
  fanout --run <id>` ([#24](https://github.com/leshchenko1979/opencrabs/issues/24),
  on top of the [#23](https://github.com/leshchenko1979/opencrabs/issues/23)
  session-notify verb `49125f8c`). GREEN leg: git-range → trailers →
  `opencrabs session notify --profile ops`, dead uuid = journal `skip` + note;
  auto-fired at the `swap_execute` tail, idempotent via `fanout.state`;
  `--dry-run` journals but never notifies or marks done. RED leg (`poll` scans
  the latest FAILED run): gh annotations → `git blame` → culprit `Session-Id`
  trailer notified (`role=blamed`), suspect cc on same-file later touchers,
  zero-sites fallback HUMAN-FLAGs all range sessions. Both legs suppressed by
  `OC_DEPLOY_NOFANOUT=1` (drills), subshell-isolated. Journal:
  `/root/.opencrabs/profiles/ops/opencrabs-dev/oc-deploy/journal/fanout-<run>-*.jsonl` (state dir since v0.4.60), steps `fanout-start /
  fanout-warn / fanout-fail / contributors / attributed / notified / skip / unowned / fanout-end`.
  **#416 (2026-12-21):** `fanout-start` (rc 0) is the run STARTING and nothing else;
  the three pre-terminal deaths carry their own names — `fanout-warn` rc 2 (no embed
  decoder library; a SUCCESS run is then refused as `fanout-end` rc 2) and
  `fanout-fail` rc 3 (`gh api` run fetch failed) / rc 4 (run not terminal). Before
  this, all four rows were `fanout-start` and a reader had to pair the name with the
  rc. Journals are NEVER rewritten, so readers accept BOTH spellings
  (`oc-ship-watch`'s `fanout-orphan` arm folds `fanout-start` + rc 2/3/4 onto the
  new names).

**The notified sha may not be the RUNNING sha — resolve by IDENTITY, then smoke the running binary (v0.4.218, filed by lane c10cd97b; its `target=` clause amended per the HQ ruling below).** A fan-out names the sha whose range attributed your commits, and the box swaps on its own cadence — so by the time a lane reaches its smoke phase the notified sha is frequently superseded. The swap interval is shorter than a typical lane's design→ship→smoke cycle, which makes "the notified sha is no longer live" the NORMAL case, not an edge. Resolve the collision from LIVE STATE, never from the notice:

1. Read the running identity (`oc-smoke-evidence`, bare) and the notified sha.
2. **Still live** — smoke it; row `PASS`, `sha=` = that sha.
3. **Not live** — verify LINEAGE first: `git merge-base --is-ancestor <notified-sha> <live-sha>`, rc 0. A live sha that DESCENDS from the notified sha contains the notified work, so the smoke is owed against the LIVE binary and the row cites `sha=` = the LIVE sha. If rc ≠ 0 the tree was rewritten — that is the `CORRECTION` case (post-lineage-rewrite re-verification), not this one.
4. **Never cite a sha you did not drive.** A row whose `sha=` names the notified sha while the probe ran against a newer binary is a FALSE receipt.

**`target=` in such a row is NOT the discharged sha — it is the unit, and the discharge goes in `evidence=`.** `target=` carries the DEPLOYMENT UNIT (`live-ops` by default). A lane that writes the notified sha into `target=` while `sha=` names the live binary splits one key into two meanings, and a consumer reading by key cannot tell which convention a row follows. Write `sha=` = the LIVE binary driven, `target=` = the unit, and carry the link the fan-out exists to create in `evidence=discharged-notified-sha=<sha>`.

## Post-swap notify (LIVE — mechanical fan-out since 2026-08-29)

Mechanics canonical: `oc-fanout fanout` — §Fan-out legs above. No manual notify steps anywhere. Ledger record path is canonical `opencrabs-dev/events.jsonl` (+ `workers.json`) — the skill-dir duplicate was deleted 2026-08-29 (v0.4.38); fix shipped FIRST, deletion second.

**Fanout commit sweep excludes merge ancestry (Duty-4 P-01, v0.4.133):** `oc-attrib --contributors --first-parent` strictly sweeps `--first-parent` for deployed commit attribution, preventing traversal into foreign merge ancestry. Merge commits (e.g. `8870bd40`) will NOT falsely wake completed historical editor lanes whose Session-Ids appeared in merged PRs.

**Second, independent exclusion on the SAME sweep — the novelty filter (issue #407, v0.4.212):** `--deployed` now IMPLIES `--novel`, so the sweep additionally drops (a) commits whose change is ALREADY in the baseline (patch-id equivalence via `git cherry <baseline> <tip>` — i.e. every re-sha'd twin a rebase or sync produces) and (b) EMPTY commits (non-merge, no changed paths — no patch-id, so `git cherry` can never match them). Merges pass through UNFILTERED (`git cherry` omits them, so a membership test would silently drop every one). This is the exclusion that covers the REBASE case the `--first-parent` rule above does not mention; the two are independent and both apply. A deployed range that yields ZERO contributing rows after the filter is **rc 0 GREEN** with `no novel commits in range` — never an attribution failure and never rc 3. `--no-novel` is the escape hatch that restores the raw range.
