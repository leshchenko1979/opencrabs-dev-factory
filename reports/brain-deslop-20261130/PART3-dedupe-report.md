# Part 3 — dedupe by owner: the report

Measured 2026-11-30 ~07:45–07:58Z, skill tree at `2389cb229`, brain dir
`/root/.opencrabs/profiles/ops`. Method and every figure below are re-runnable;
the extractor is `/tmp/dedupe/dedupe.py` (rule sentences → token-Jaccard +
SequenceMatcher ≥0.85 → clusters spanning ≥2 files).

## What was measured

| | |
|---|---|
| instruction files scanned | **50** (24 brain + 20 skill + 6 `tools/docs`) |
| rule sentences extracted (`never\|must\|only\|always`) | **4,585** |
| clusters spanning ≥2 files | **56** |
| of those, GENUINE live-rule duplicates | **16** |

The 40-cluster difference is the finding, and it is worth stating plainly:
**most "duplication" in this tree is not duplication.**

## The three classes that are NOT duplicates

1. **`CHANGELOG.md` restating the rule it introduced — 30 of 56 clusters.**
   Every one of these is a release note quoting the law it landed. History is
   append-only: it is rotated (PROCESS.md §2), never deduped. A pointer here would
   destroy the record of *when* a rule changed.
2. **`war-stories.md` carrying a rule's receipt — the declared home.**
   `war-stories.md` holding a section head that also exists in `SKILL.md` is the
   rotation working as designed, not a second copy of the rule.
3. **The role-header template — 5 clusters.**
   "Load only after SKILL.md confirmed the role is HQ/TRIAGE/TOOLSMITH/EDITOR/HARVEST"
   is one template instantiated per role file. Each copy is correct in its own file;
   there is no canonical home to point at.

## The 16 genuine duplicates and their disposition

| # | files | rule | disposition |
|---|---|---|---|
| C06 | CODE.md ↔ fleet-directives.md | LLM ergonomics: tool schema/hint/error priority | **FIXED** — pointer |
| C07 | CODE.md ↔ fleet-directives.md | never emit bare rejections | **FIXED** — same section |
| C00 | INTEGRATIONS.md ↔ MEMORY.md | LOAD-only host-diag = fleet self-load | keep both — MEMORY is passive (memory_search only), costs no context |
| C01 | MEMORY.md ↔ fleet-directives ↔ session-notify | `no wake observed` means mid-turn | keep — law vs mechanics, different load surfaces |
| C02 | reference-backstops ↔ triage | patrol reports, never closes | keep — triage is the actor, backstops is the why |
| C08 | INTEGRATIONS ↔ TOOLS | never launch local chromium | **candidate** — 277 B, TOOLS.md needs 130 KB not 277 B |
| C09 | MEMORY ↔ TELEGRAM | `messages` read cannot see undelivered push | keep — MEMORY passive |
| C10 | MEMORY ↔ TELEGRAM | notify_queue 72 h reaper caveat | keep — MEMORY passive |
| C11 | MEMORY ↔ environment.md | EAGAIN = box saturation | keep — MEMORY passive |
| C12 | TELEGRAM ↔ fleet-directives | read the delivered artifact when absent | keep — near-duplicate, different detail |
| C13 | TELEGRAM ↔ fleet-directives | `oc-ledger ack` only when drift-check ran without `--ack` | keep — TELEGRAM is the ack-procedure surface |
| C50 | SKILL.md ↔ TRACKER-ROUTING.md | upstream = PRs only, never an issue home | keep — frontmatter reference vs routing table |
| C51 | editor.md ↔ editor-smoke.md | CODE TESTS are CI-only | keep — both files are open at smoke time |
| C53 | fleet-directives ↔ triage | owner verbatim: fix belongs to the fix's author | keep — owner quote, verbatim, two audiences |
| C54 | fleet-directives ↔ triage | owner alone may order urgent fork-only fix | keep — same |
| C55 | harvest.md ↔ upstream-merge-runbook | native sub-issue pre-flight gate | keep — Phase 7 vs runbook step |

**Verdict: 2 of 16 warranted a change, and they were the same edit.** The other 14
are either passive-store copies (zero context cost), or a law/mechanics pair where
both files are genuinely loaded by different roles at different times. Collapsing
those would cost a reader a file open to save bytes nobody pays for.

## The one change, and its arithmetic

`CODE.md` §LLM Ergonomics & Efficiency Standards restated
`fleet-directives.md` §LLM Ergonomics & Efficiency Law items 1–4 **verbatim in
substance** — and CODE.md's own L144 already declares the correct pattern for its
Rust rules ("Do not restate them here — a second copy is where a sharpening silently
fails to land"). The file was violating its own doctrine.

Replaced with a pointer naming the canon section and its four item titles.

| | before | after |
|---|---|---|
| CODE.md | 247 L / **34,429 B** | 242 L / **33,367 B** |
| recovered | — | **1,062 B** |
| cap | 500 L / 32,768 B | **still 599 B over** |

**Stated plainly: this does not clear the cap.** CODE.md is 599 B over 32 KiB after
the dedupe. The remaining oversize is not duplication — it is eight standalone hard
rules (rendered-literal corruption, citation position, contract-before-call, spike
the assumption, guard on the success branch, selftest count assertion, leg passes
without exercising behaviour) totalling ~20 KB, each of which is a rule that must not
be cut. Clearing CODE.md needs a **rotation decision** (which of those rules moves to
a reference file), not a dedupe decision. Filed as the next step, not silently done.

## Why the rest of the tree is not a dedupe problem

| file | bytes | what dedupe could recover |
|---|---|---|
| TOOLS.md | 162,254 | ~277 B (C08) — 0.17 % of the oversize |
| fleet-directives.md | 129,764 | ~0 — it is the canonical home |
| upstream-merge-runbook.md | 95,193 | ~0 |
| triage.md | 70,208 | ~0 |
| editor/harvest/hq | 48/42/37 KB | ~0 |

The oversize is **volume of distinct rules**, not repetition of the same rule. Part 3
is therefore a *confirmation* pass: the tree does not have a duplication problem at
the scale of its size problem. That is a useful negative result — it rules out the
cheapest hoped-for fix and points the remaining work at rotation (Part 5) and the
gate (Part 1), which is where PROCESS.md already put it.

## Consequence for the process

PROCESS.md §4 Part 3 predicted "the expected duplication is the same rule restated
across AGENTS.md, a skill file, and MEMORY.md". **Measured: 2 real instances, both in
one file.** The prediction was wrong, and the reason is structural: the routing law
already assigns each kind of rule to exactly one owner, and the tree largely honours
it. The one file that drifted was the one whose `Owns:` header is broadest (CODE.md).

That is the durable lesson and it belongs in the gate, not in a campaign: **a file
whose `Owns:` is broad is where duplication accumulates** — worth watching when the
`FILE-OVERSIZE` gate lands (factory #270).
