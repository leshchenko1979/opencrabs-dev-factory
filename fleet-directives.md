# Fleet directives — opencrabs-dev cross-role law (INDEX)

**Owns:** the binding owner directives that apply to EVERY opencrabs-dev lane, and the map to where each one lives. This file is an INDEX, not the law itself.

**Shape after the 2026-12-11 budget split.** The 2026-10-02 q44 exemption was REVOKED by owner order 2026-12-11: this register is bound by the 500-line / 32 KiB budget like every other law file. It could not meet it by relocation. Of its 57 sections, each candidate for relocation turned out on reading to bind two or more roles as well: the design gate says *"ANY design — fix, feature, tool, refactor, process change, any size"*; the Decision Rollcall addresses *"each lane"*; EXCEPTION 5 splits authority between HQ and instrument owners; Daemon sync is a fleet-wide fact restated in the always-loaded `SKILL.md` §Restart scope. **So no section was relocatable** and the law moved into seven companion files, grouped by subject, each under both caps. **No heading was renamed**, so every section keeps the name it had and every inbound `§` citation resolves; the FILE each citation names had to be retargeted to its companion. Wording below a heading was preserved **except** where a moved item cites a section that itself moved — see CHANGELOG.

**The split test is BINDING SCOPE, never a citation tag and never a section's name.** The 2026-09-18 split by `[LANE]` citation was REVERTED for exactly that reason (CHANGELOG.md v0.4.206, 2026-09-19: *"citation is not scope"*). `[LANE]` is the must-read-at-reload marker, not a role marker. Law that LOOKS role-specific but binds every lane stays in the cross-role set.

## Reload law

**`[LANE]` means SILENT-FAILURE LAW, not "important law".** Narrowed by owner order 2026-12-11. The test a section must pass to carry the tag: **if a lane never reads it, does the lane break something with no error, no red gate, and no other lane noticing?** Only then does it belong in every worker's reload set. A section that is important but *self-announcing* — a gate that reddens, a tool that refuses, a reviewer that rejects — does not need to be preloaded; the lane meets it at the moment it acts, and the act-scoped companion is the right home.

- **[LANE] sections MUST be read IN FULL** at spawn and at compaction reload by every worker (`editor.md` / `triage.md` / `toolsmith.md` / `hq.md` RELOAD LAW).
- **Everything untagged is ACT-SCOPED: read the section before you act in its area, never preloaded.** The companion list below is the map of subjects; the section itself is opened on approach. Untagged is **not** "optional" and **not** "weaker" — it is law that announces itself. A lane that skips an act-scoped section gets refused, reddened or corrected; a lane that skips a `[LANE]` section ships a silent defect.
- **HQ re-reads the WHOLE register IN FULL** — every companion below — because it owns and rules on the directives.
- A companion is opened by its own path. Find a rule by its heading: `grep -n '^## ' reference-fleet-*.md` — the list below names each file's subject, and the file names its own sections.
- **The `[LANE]` set is measured from the companions** (`grep -n '^## .*\[LANE\]' reference-fleet-*.md`), never kept as a figure here. Before the 2026-12-11 narrowing it was 33 sections: a third of it law a lane meets by doing its job. The 2026-12-11 CHANGELOG rotation (`v0.4.389`) moved the incident narrative out of the delivery section to `war-stories.md`, with no rule demoted.

**Why the survivors carry it:** each is a trap that leaves no trace when missed — delivery modes that silently mis-route, attribution that stamps the wrong actor, evidence rules where a plausible answer is a false one, dispatch and claim rules whose violation surfaces only as duplicated work, and the reload law itself.

## Role-scoped law lives in the role files, not here

| Kind of law | Canonical file |
|---|---|
| editor phases, smoke procedure, carrier concurrency & coalescence, features-compat gate, no auto-rollback, docs-only LEG1 gate skip, owner-dependent smoke legs, post-rewrite swap recovery, autonomous editor goal | `editor.md` core; Phase 6 smoke material in `editor-smoke.md`; the chain trap stack (rc register, failure modes) in `reference-ship-traps.md` |
| trunk Manifest: tick the delta, arm `oc-ship --from-main`, read a red, stamp `COVERED`, fan-out | `shipper.md` |
| intake & assignment, dispatch hygiene, dispatch eligibility (the 4-bucket predicate), out-of-feature-set issues, parked issues, creating new editors, night-shift cadence | `triage.md` |
| tool-problem reports | `toolsmith.md` |
| HQ duties, cadence boundary, rule-text provenance | `hq.md` |
| Duty-6 lens briefs (A–J families + brain-scrub) | `review-lenses.md` |
| post-swap notify / fan-out vocabulary | `s2-swap-journal-spec.md` |

## Companion files — the cross-role law

Seven companions, `reference-fleet-*.md`, one per subject: attribution, build-ship, delivery, design-gate, ops, reload, routing. `reference-fleet-design-gate.md` is a POINTER since v0.4.439 — the design gate moved whole into `editor.md` §Design gate. **Each opens with its own `## ` heading list, so the map is a READ of the file, never a census kept here** — `grep -n '^## ' reference-fleet-*.md`. A hand-maintained index of headings is a copy of a lookup the environment already answers, and this one had drifted: five of its seven per-file counts were wrong.

Every heading is carried unchanged **except `Item 2`, whose heading was renamed to `Design approval` so that `§Design gate` and `§Item 2` resolve to distinct sections** — no inbound `§` citation names that heading, so every citation resolves. The wording below a heading was preserved except where a moved item cites a section that itself moved.
