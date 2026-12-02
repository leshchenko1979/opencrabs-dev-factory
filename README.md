# opencrabs-dev

Operational skill for **OpenCrabs source work** on `~/opencrabs`: the fork
(`leshchenko1979/opencrabs`), upstream contact (`opencrabs/opencrabs`, PRs only),
CI carrier lanes, artifact builds, and binary swaps to `/usr/local/bin/opencrabs`.

Skill entry point: `SKILL.md` — invoked as `/opencrabs-dev`.
This README is the repo map; **SKILL.md is the law.** Where they disagree, SKILL.md wins.

## Layout

| Path | What it is |
|---|---|
| `SKILL.md` | Main entry: roles, hard rules, tool register, ship path, glossary |
| `editor.md` | EDITOR role procedure — Phases 0–6b (Phase 5 is four beats, in place; Phase 6 body in `editor-smoke.md`): claim → worktree → edit → gate → commit → push → watch → land → **stop** → smoke + a Phase-7 pointer; the obligation ends at a PASS demonstrated on the running binary |
| `shipper.md` | SHIPPER role procedure — the trunk: tick the delta, arm `oc-ship --from-main <sha>`, read a red, return code-caused reds to the contributing editors, stamp `COVERED`. Never edits code |
| `reference-ship-traps.md` | REFERENCE — the ship chain's rc/failure-mode trap stack, loaded on demand by the shipper or an editor reading a hand-back |
| `harvest.md` | HARVEST role procedure — Phases 7 / 7b / 7c (feature complete → owner-ordered upstream PR, if any → PR lifecycle → mechanized harvest) |
| `hq.md` | HQ role — worker roster, duty cadence, review lenses, issue triage |
| `triage.md` | TRIAGE role procedure — intake & assignment, dispatch hygiene, hygiene patrols, upstream lifecycle tracking |
| `toolsmith.md` | TOOLSMITH role procedure — owns `tools/` code, battery stewardship, tool-problem reports |
| `review-lenses.md` | Full Duty-6 lens briefs (A–J) — split from hq.md v0.4.78 |
| `war-stories.md` | Incident histories behind the hard rules — **lives in the BRAIN dir (`~/.opencrabs/profiles/ops/`), NOT in this tree**; load with `load_brain_file` (disclosed from SKILL.md, v0.4.80) |
| `reference-tools.md` | Tool inventory — one row per `oc-*` tool: invocation shape and the slot it fills (rc semantics live in `tools/docs/RC-CONTRACT.md`) |
| `reference-glossary.md` | Official term definitions and locator definitions — load it when a term is unfamiliar, or before naming a new concept |
| `fleet-directives.md` | Binding owner directives that apply to EVERY lane — the `[LANE]` cross-role law + a residual of cross-cutting rulings, with a pointer table to the role/topic file that owns scoped law. Re-homed from ops AGENTS.md/MEMORY.md, 2026-09-02; split 2026-09-18 |
| `upstream-merge-runbook.md` | Procedure for the REBASE sync model: gates, roles, conflict classes, migration-union rule |
| `s2-swap-journal-spec.md` | Journal vocabulary spec for the `oc-swap` swap leg |
| `session-notify.md` | `session_notify` TOOL mechanics — split from SKILL.md v0.4.262 (the delivery LAW stays in fleet-directives) |
| `environment.md` | Shared environment facts for `~/opencrabs` — split from SKILL.md v0.4.262 |
| `CHANGELOG.md` | Version history, **newest entry FIRST** |
| `tools/` | The `oc-*` tool fleet, grouped one level per function — group list: `SKILL.md §Directory layout` |
| `tools/instruments/` | Corpus-agnostic analysis instruments — NOT fleet tools, so they carry no `oc-*` name |
| `tools/lib/` | Shared shell libs: `oc-log.sh` (journal + rc register + flood guard), `oc-embed.sh` (job-embed decoder) |
| `tools/docs/RC-CONTRACT.md` | SOLE per-tool rc register: fleet conventions + verdict codes (v0.4.78) |
| `tools/docs/HEALTH-CHECKS.md` | Systematic health checks registry for the tool fleet |
| `tools/docs/HEALTH-CLASSES.md` | Health classification taxonomy and remediations |
| `tools/tests/pytest/` | Battery: full selftest suite. Receipt → `tools/tests/battery-last.json` |
| `tools/archive/compiler.md` | ARCHIVED runbook for the retired COMPILER role (re-enable = load this file) |
| `evidence/` | **FROZEN EVIDENCE, never swept, never a home for new files.** One-off lane evidence records, tracked. The **LIVE** `evidence/` root is the STATE repo's (`$OC_DEV_STATE/evidence/`) — same two-root split as `reviews/`, see `hq.md` §two-roots. A path written as `evidence/…` in a tool doc resolves against the STATE root |
| `reviews/` | **FROZEN EVIDENCE, never swept, never written into.** Historical review trees from before the STATE-repo move; the live root is `$OC_DEV_STATE/reviews/` |
| `tools/reports/` | One-off patrol reports, frozen — **not a home for new reports**; write those to the cycle dir under `$OC_DEV_STATE/reviews/` |

## Roles

| Role | State | Runs |
|---|---|---|
| **EDITOR** | live | Fork issues, per-task worktrees, CI gates, signed commits, push + land, smoke on notify |
| **SHIPPER** | live | The trunk: landing → `DEPLOYED` — `oc-ship --from-main`, red triage, `COVERED` stamping |
| **HQ** | live | Worker ledger, duty cadence, multi-lens code/structure reviews, direct directive proposals |
| **TRIAGE** | live (v0.4.86 carve-out) | Issue assignment, repo hygiene patrols, rebase/merge execution, upstream lifecycle tracking (folded from Harvester v0.4.176) |
| **TOOLSMITH** | live (v0.4.87 carve-out) | Owns `tools/` CODE — makes and fixes the CLI tools every other role uses, direct recipient of tool quirks/defects (v0.4.176) |
| **COMPILER** | **RETIRED 2026-08-28** (S3 cutover) | duties absorbed by `tools/ship/oc-build` (ship) + `oc-status` (poll) + `oc-swap` (swap-execute) |

## Tool fleet (quick index)

Full register with rc codes lives in **`tools/docs/RC-CONTRACT.md`** — that file is the source of truth (v0.4.79; SKILL.md carries purpose rows only).
Highlights:

- `oc-build` — ship; `oc-status` — poll (fused `--wait N` bounded poll, v0.4.100) / status / watch / recover-receipt; `oc-swap` — swap-execute; `oc-fanout` — fanout (the old `oc-deploy` dispatcher is DELETED, #168 cut 5)
- `oc-ledger` — worker ledger: claims, `claims` verb, sync, version stamps, cadence
- `oc-gate` — CI-wait on `pr-checks.yml` (poll, resume-before-dispatch, lane gates; `--notify` is RETIRED)
- `oc-notify.sh` (tools/lib) — shared wake/notify contract (sourced by the deploy stage tools; also an executable CLI wrapper for cross-session chaining)
- `oc-attrib` — Session-Id attribution; `--contributors` is the single contributors shape (the old `oc-deploy contributors` verb was retired v0.4.90 and deleted #168 cut 5)
- `oc-commit` / `oc-issue-log` — signed commits + tracked-issue receipts
- `oc-seal` — order rows (QUEUED…VOID lifecycle)
- `tests/pytest/` — run everything: `cd tools/tests/pytest && python3 -m pytest`

## Ship discipline (per version bump)

1. Edit → verify → commit (one logical change per commit, `Issue-Ref:` trailer).
2. Battery GREEN: `cd tools/tests/pytest && python3 -m pytest` → receipt reads `PASS`.
3. Bump `version:` in `SKILL.md` and write the `## vX.Y.Z` entry in `CHANGELOG.md`
   (prepended, newest-first) in the **SAME commit** — the release note rides the bump
   it documents, never a second commit of its own. Then tag `vX.Y.Z`.
4. `tools/state/oc-ledger sync --version X.Y.Z --why "..."` (gates on the battery receipt + changelog entry).
5. Push skill mirror (main + tag); state mirror parity sweep.

## Conventions

- **Bare `#N` is fork-issue space.** On any upstream surface, qualify: `leshchenko1979/opencrabs#N`.
- **CHANGELOG is newest-FIRST.**
- **Every tool journals** (`fleet-directives.md §Tool logging rule`): state changes write timestamped lines to `tools.log` via `oc-log.sh` before the next step — being fully journaled is not the same as being done.
- `battery-last.json` is committed on purpose — it is the durable ship receipt.

## Repo status

Mirrored to `leshchenko1979/opencrabs-dev-factory` (renamed from `opencrabs-skill` 2026-10-03; pushed on owner word; state repo `leshchenko1979/opencrabs-dev-state`).
Current version: **`SKILL.md` frontmatter `version:`** — single source of truth, never stale (lens A M2, v0.4.79). Tag history: `git tag --list 'v0.4.*'`.
