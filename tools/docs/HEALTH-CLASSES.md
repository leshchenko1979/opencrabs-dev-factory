# HEALTH-CLASSES.md — 9-Class Rotating System Health & Cleanliness Architecture

**Owner order 2026-09-11.** Toolsmith owns the cleanup/health process.
This document defines the 9-class rotating system object health catalog,
mechanized by `tools/state/oc-health`.

---

## 1. Architecture: Base Invariants vs. Rotating Classes

A monolithic sweep inspecting every fleet subsystem every hour creates
unnecessary I/O pressure and API churn. The 9-class rotation divides checks
into two tiers:

1. **Base Invariants (Every Run):**
   Fast, critical measurements executed on every invocation:
   - Root filesystem headroom (`df -P /` warn at 85%, urgent at 89%)
   - Critical deadlock locks (`fanout.*.lock`, legacy `fanout.lock.*`, `run/wave-*.lock` >24h with dead owner PID)
   - Snapshot mirror and stale `/tmp/oc-*` cleanup (when `--reap` is passed)

2. **Rotating Class (1 Class per Hourly Run or `--class <name>`):**
   One class from the 9-class ring is selected per run (advancing round-robin
   in `health-rotation.json`). A full deep audit across all 9 classes completes
   every 9 hours. Running `oc-health --all` or `oc-health --class all` executes
   all 9 classes in a single pass. **Class 9 `probe_homes` (c32 J-F4) was added
   2026-12-14: the ring lengthened, so the full-audit period moved 8h -> 9h.**

---

## 2. The 9 System Object Classes

```
                   ┌──────────────────────────────────┐
                   │    Base Critical Invariants      │
                   │ (Disk Headroom / Deadlock Locks) │
                   └────────────────┬─────────────────┘
                                    │
    ┌───────────────┬───────────────┼───────────────┬───────────────┐
    ▼               ▼               ▼               ▼               ▼
1. filesystem  2. runtime_procs 3. persistence    4. git_vcs   5. schedulers
    │                                                               │
    └───────────────┬───────────────────────────────┬───────────────┘
                    ▼                               ▼
              6. fleet_lanes                     7. logs
                    │
                    ▼
            8. issue_portfolio
                    │
                    ▼
            9. probe_homes
```

### Class 1: `filesystem`
- **Objects Audited:** `/tmp`, `$OC_DEV_STATE`, worktrees, logs.
- **Invariants Checked:**
  - Inode usage and disk headroom (`df -P /`).
  - Stale fanout/wave locks (`fanout.*.lock`, legacy `fanout.lock.*`, `run/wave-*.lock`, `run/wave-*.sent`).
  - Stale temporary scratch directories (`/tmp/oc-*` >48h) and dead PID snapshot mirrors (`oc-snap-*-<pid>`).
  - State directory bloat (`$OC_DEV_STATE` >200MB).
- **Remediation:** Under `--reap`, prune dead locks, dead mirrors, and tmp >48h.

### Class 2: `runtime_procs`
- **Objects Audited:** Live processes, detached jobs (`tmp/detached/*.json`), background watchers.
- **Window:** `OC_HEALTH_WATCHER_WINDOW_H` — rolling audit window in hours (default 24, `0` = all history).
- **Invariants Checked:**
  - `gh run watch` with no `--interval` (forbidden 3s default) → `UNTHROTTLED_WATCH`.
  - `gh run watch` at an interval other than 30/60 → `OFF_SPEC_INTERVAL`.
  - Banned `nohup` subshell launches → `NOHUP_SPAWN`.
  - Handrolled sleep/polling loops → `HANDROLLED_SLEEP_LOOP`.
  - Zombie/orphan background worker processes.
- **Count semantics:** real count, per-type breakdown, still-`Running` count; an unparseable payload is a measurement failure (rc 3), never a fabricated count.
- **Remediation:** Report via `WARN`; notify owning lanes if processes are orphaned.

### Class 3: `persistence`
- **Objects Audited:** `opencrabs.db`, `workers-ledger.json`, backup artifacts, generated sidecars.
- **Invariants Checked:**
  - Session SQLite DB size (>1GB).
  - Ledger backup retention (keep 3 newest; never delete <24h).
  - Ledger JSON schema integrity and JSON syntax validity.
  - Backup file bloat and corruption markers (`*.corrupt-*.bak`).
  - **3b `sidecar-retention` — SAFE:** generated `*.bak` / `*.bak-*` sidecars **profile-wide** (walk root = the profile the state dir lives in, #251 — the state-dir-only root left 132 sidecars one level below the walked top, 81 of them in `reviews/`); keep newest N **per source**, prune beyond that only past the age floor; sources not tracked in the repo that encloses the sidecar are reported and never reaped.
- **Remediation:** Under `--reap`, prune ledger backups beyond keep count and sidecars beyond their per-source keep-window and age floor (per-source vs global, and the prefix exclusion, are specified in `tools/docs/HEALTH-CHECKS.md` §3b). `OC_HEALTH_SIDECAR_KEEP` and `OC_HEALTH_SIDECAR_MAX_AGE_H` tune the sidecar check.

### Class 4: `git_vcs`
- **Objects Audited:** Skill repo (`opencrabs-dev`), fork repo (`~/opencrabs`), worktree directories.
- **Invariants Checked:**
  - Orphaned / unregistered worktree directories on disk (`/root/.opencrabs/profiles/ops/worktrees/*`, legacy `/root/opencrabs-wt/*`, `/root/oc-work/*`, `/root/oc-wt-*` vs `git worktree list`).
  - Shared skill checkout cleanliness — `git status --porcelain` **AND** a residue census (check 6).
  - Remote tracking divergence (`HEAD` vs `origin/main`).
  - Version/ledger consistency (`oc-ledger check-version`).
  - Unstaged tracked-file deletion inside a registered worktree (porcelain ` D` — check 18).
- **Count semantics (check 6, #226):** `git status --porcelain` is **not** a cleanliness measurement. It is structurally blind to two classes — **directories** (git does not track them, so an empty dir never appears) and **ignored paths** (omitted unless `--ignored` is asked for) — and every residue class this factory accumulates (empty dirs, generated `*.bak` sidecars, `.targets` manifests, `.pytest_cache`) is of exactly those two kinds. Measured live 2026-11-29 on the shared skill checkout: porcelain **0** — the class printed `checkout: clean` — beside **5** empty dirs, **86** ignored paths and **70** sidecars. The clean line therefore carries both numbers (`checkout: porcelain clean; census: N empty dir(s), N ignored path(s), N sidecar(s)`), and it is only printed when porcelain is 0. Empty dirs, ignored paths and sidecars are raised as **notes** (`add_note`, #426), never findings: an ignored path is legitimate by design, and a permanently red hourly check is a check nobody reads. The explicit measurement is `oc-health --class git_vcs --census` (TSV: class, count, sample; rc 0 measured, 2 wrong class, **3 target is not a checkout at all** — a census that cannot measure must never read as "nothing there").
- **Remediation:** Report only. Worktree removal must use `oc-wt remove` (dirty-tree safety gate). Residue named by the census is removed by hand or by the owning writer; the check names it, it does not reap it.

### Class 5: `schedulers`
- **Objects Audited:** `cron_jobs` table in `opencrabs.db`.
- **Invariants Checked:**
  - Law-carrying dev crons enabled (`oc-harvest-dispatch-4h`, `oc-roster-detached-sweep`, `oc-health-hourly`, `oc-upstream-delta-watch`).
    - **NAME CORRECTION (2026-09-19):** the harvest patrol was listed as `harvest-watch-4h` until this date. **No such job has ever existed in `cron_jobs`** — the live name is `oc-harvest-dispatch-4h` (id `73158e43-3b04-4464-bf82-8d9065a191bb`), and a query matching the stale name can never fire on the real job. **FIXED in `tools/state/oc-health` class 5 (Toolsmith, issue #339, 2026-09-19):** the query no longer names jobs; it matches a **stem** per patrol (`_LAWCARRY` — `oc-harvest-dispatch%`, `oc-roster-detached-sweep%`, `oc-health-hourly%`, `oc-upstream-delta-watch%`), so a rename under the cron-cadence law cannot blind the check again. The same pass added `oc-upstream-delta-watch`, which had been **absent from the list entirely** (a fourth law-carrying patrol, never audited), and replaced the hardcoded "disabled = finding" direction with a read of `$STATE/pacemakers-off` that **inverts** the check: with the marker present it flags `cron-enabled-against-order` for a patrol that is ENABLED, and reports clean (`crons: pacemakers-off order honoured, zero DM leaks`) when all four are off as ordered. Selftest legs `schedulers-lawcron` (the exact #339 regression), `schedulers-rename-proof`, `schedulers-against-order` and `schedulers-offorder-*` cover both directions; all four redden under mutation.
    - **OWNER-ORDERED OFF (2026-09-18 20:53Z, still standing):** the owner ordered every ops-profile pacemaker switched off (*"Turn off all of your pacemakers for now"*). Executed and read back the same evening: **11 ops-owned crons, 0 enabled** — all four above included. **A disabled state is therefore the EXPECTED reading, not a finding, for as long as that order stands.** A class-5 report flagging these crons as "disabled" is re-reporting the owner's own order back to him; treat it as a stale invariant, not a discovery. **MARKER LIFECYCLE (2026-09-19):** the `<state dir>/pacemakers-off` marker this check reads MUST exist for as long as the order stands and MUST be removed the moment the owner lifts it -- an absent marker flips the check back to the stale direction and it re-reports the order as a finding on every run (measured 2026-09-19: `oc-health --class schedulers` -> `8 QUIRK cron-disabled`). The invariant's live purpose inverts until he lifts it: it must fail loudly if one of these crons is **enabled** against the order, and resume flagging disabled ones only after the order is lifted.
  - Dev cron delivery routing: zero leaks to private DMs (positive Telegram chat ID or hardcoded owner ID).
  - Blank `deliver_to` allowed when cron delivers internally via `session_notify`.
- **Remediation:** Flag via `QUIRK` — `cron-disabled` (order NOT standing) or `cron-enabled-against-order` (order standing), plus DM leaks.

### Class 6: `fleet_lanes`
- **Objects Audited:** Roster records in `workers-ledger.json`, active session bindings.
- **Invariants Checked:**
  - Roster integrity: valid JSON, duplicate session UUIDs, missing role tags.
  - Dead session IDs registered as active/live workers.
  - Unclaimed/orphaned work claims or unclosed task markers.
- **Remediation:** Report via `REPORT` / `QUIRK`; update roster via `oc-ledger roster-retire` if authorized.

### Class 7: `logs`
- **Objects Audited:** `$OC_DEV_STATE/tools.log`, `opencrabs.YYYY-MM-DD`, channel attachments.
- **Invariants Checked:**
  - `tools.log` JSONL syntax integrity (0 malformed lines; name historical non-JSON lines without modifying evidence).
  - Anomaly spikes in daemon log (recurring `ERROR` or malformed skill frontmatter warnings).
  - Tool execution failure rate: flag any `oc-*` tool with >15% non-zero exit rate in the last 24h.
  - Execution jitter: flag tool invocations taking >10s (e.g. heavy worktree scans).
- **Remediation:** Report only. Never delete or rewrite log evidence.

### Class 8: `issue_portfolio`
- **Objects Audited:** the LEDGER's `claim` events — `events.jsonl` in the class's state dir `$OC_HEALTH_STATE` (default `$HOME/.opencrabs/profiles/$PROFILE/opencrabs-dev`; fallback `workers-ledger.json`), read via `oc-ledger events --json --all` and resolved through `tools/lib/oc_claims.py`. **No GitHub query is made:** the class issues no `gh` call at all (`grep -c 'opencrabs/opencrabs' tools/state/oc-health` → 0), so no issue list is fetched from the fork, the factory, or upstream. It audits claim STRUCTURE in the ledger, not tracker state.
- **Invariants Checked:**
  - Unassigned open issues on the fork lacking a worker claim in `workers-ledger.json`.
  - Stale / abandoned claims: issues claimed in ledger where lane has had 0 commits >48h.
  - Ghost claims: issues closed on GitHub but still listed as active claims in ledger.
  - Branch linkage drift: claimed issue branch deleted from git remotes.
- **Remediation:** Report via `REPORT` / `QUIRK` for Triage/HQ assignment.

### Class 9: `probe_homes`
- **Objects Audited:** `profiles.toml` (the profile REGISTRY) joined against the enabled `cron_jobs` rows of each registered profile's home, plus the directories present under the profiles root. Added c32 J-F4, because `reference-fleet-ops.md` routed a pure predicate here and this catalog had no class to receive it.
- **The load-bearing fact it encodes:** *the REGISTRY is the switch, not the disk.* A profile still listed in `profiles.toml` stays ADOPTED by the default daemon (`daemon.adopt_profiles` defaults true), which runs a cron-only scheduler for it and holds its lock and DB fds open however far away the data sits — so "registered" and "on disk" are different states and are reported apart.
- **Invariants Checked:**
  - `probe-home-registered-absent` (QUIRK, FINDING): registered but its home directory is gone. The daemon adopts a home that does not exist, and `opencrabs profile delete` bails when the dir is already absent (#452), so the orphan is un-unregisterable without the empty-placeholder workaround.
  - `probe-home-orphan` (QUIRK, FINDING): registered, home present, ZERO enabled crons, not declared — an adopted home firing nothing.
  - `probe-home-declared` (note): registered and named in `$OC_HEALTH_STATE/rigs-declared` as intentional. A DECLARATION is a file, never a name list, for the same reason the size rule uses a rotation header: a list exempts forever.
  - `probe-home-live-undeclared` (note): registered with ≥1 enabled cron — a live rig, adopted on purpose. Named so it can be declared, never failed; the reap-or-declare call belongs to the rig's owner.
  - `probe-home-unregistered` (note): on disk but absent from the registry — inert residue (nothing adopts it), so disk space only.
  - `probe-home-registry-unreadable` (MEASUREMENT FAILURE, rc 3): the registry could not be read. "Could not read the switch" is not "the switch says nothing", and only one of those is clean.
- **Declaration format:** one `<profile-name> — <why>` per line in `$OC_HEALTH_STATE/rigs-declared`.
- **Remediation:** Unregister the home (`opencrabs profile delete <name> --force`) or declare it. Test hooks `OC_HEALTH_PROFILES_TOML` / `OC_HEALTH_HOMES_DIR` keep the selftest off the live registry.

---

## 3. Rotation State Schema (`health-rotation.json`)

Location: `$STATE/health-rotation.json` (overridden by `OC_HEALTH_ROTATION_FILE`).

```json
{
  "version": 1,
  "current_class": "logs",
  "next_class": "issue_portfolio",
  "last_rotated_at": "2026-09-11T22:00:00Z",
  "cycle_count": 42,
  "history": {
    "filesystem": { "last_run": "2026-09-11T16:00:00Z", "findings": 1, "reaped": 72 },
    "runtime_procs": { "last_run": "2026-09-11T17:00:00Z", "findings": 0, "reaped": 0 },
    "persistence": { "last_run": "2026-09-11T18:00:00Z", "findings": 0, "reaped": 0 },
    "git_vcs": { "last_run": "2026-09-11T19:00:00Z", "findings": 0, "reaped": 0 },
    "schedulers": { "last_run": "2026-09-11T20:00:00Z", "findings": 0, "reaped": 0 },
    "fleet_lanes": { "last_run": "2026-09-11T21:00:00Z", "findings": 0, "reaped": 0 },
    "logs": { "last_run": "2026-09-11T22:00:00Z", "findings": 1, "reaped": 0 },
    "issue_portfolio": { "last_run": "2026-09-11T15:00:00Z", "findings": 0, "reaped": 0 }
  }
}
```

---

## 4. CLI Contract & Flags

```bash
oc-health [--class <name>|--all] [--rotate] [--status] [--reap] [--json] [--quiet] [--selftest]
```

- `--class <name>`: Explicitly execute a specific class (`filesystem`, `runtime_procs`, `persistence`, `git_vcs`, `schedulers`, `fleet_lanes`, `logs`, `issue_portfolio`, `probe_homes`, or `all`).
- `--all`: Execute all 9 classes in a single pass.
- `--rotate`: (Default when `--class` is omitted) Execute base invariants + the next rotating class, advancing `health-rotation.json`.
- `--status`: Display current rotation state, last execution time per class, and next class up.
- `--reap`: Apply safe remediations (stale locks, backups > keep, dead mirrors, tmp > 48h).
- `--json`: Output machine-readable JSON matching the cron delivery contract.
- `--quiet`: Print only findings, suppressing clean lines.
- `--selftest`: Hermetic offline test suite verifying all 9 classes and rotation engine (133 assertions).

**Environment overrides (hermetic testing / tuning):** `OC_HEALTH_STATE`, `OC_HEALTH_FORK`, `OC_HEALTH_DB`, `OC_HEALTH_TMP_GLOB`, `OC_HEALTH_TMP2_GLOB`, `OC_HEALTH_TMP2_MAX_AGE_H`, `OC_HEALTH_SKILL_DIR`, `OC_HEALTH_WT_PATTERNS`, `OC_HEALTH_SKIP_VERSION`, `OC_HEALTH_LOG`, `OC_HEALTH_ROTATION_FILE`, `OC_HEALTH_DETACHED_DIR`, `OC_HEALTH_WATCHER_WINDOW_H`.

---

## 5. Exit Code Conventions

- `0`: Clean (no findings in active class or base invariants).
- `1`: Findings present (`WARN`, `QUIRK`, `REPORT`, or `URGENT`).
- `2`: CLI usage / argument syntax error.
- `3`: Measurement failure (a required subsystem or check failed to measure).
