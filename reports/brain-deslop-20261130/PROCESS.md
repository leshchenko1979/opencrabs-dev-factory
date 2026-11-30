# Brain/instruction-file deslop — process design

Owner order 2026-11-30: **no instruction file exceeds 500 lines**, plus a **KB cap**.
This document is the process that keeps that true, not the campaign that makes it
true once.

---

## 1. Why the last scrub failed

The brain scrub landed at **v0.4.347**. Measured today, six days later:

| | bytes |
|---|---|
| instruction files total | **1,103,404** |
| AGENTS.md (always-loaded) | 39,109 |
| SKILL.md (always-loaded in this role) | 32,797 |

Nothing in the runtime can tell when a file has grown past the point where it stops
paying for itself. A campaign trims once; the growth resumes the same day, because
the *incentive* is unchanged — every incident teaches a lesson, and the cheapest place
to record it is the rule that was violated.

**The defect is the absence of a gate, not the size.** Any process without a red
build reproduces the same outcome on the same schedule.

---

## 2. Measured inventory (2026-11-30, skill tree v0.4.359)

41 instruction files, **1,103,404 bytes**. Against a 500-line cap and a 32 KiB cap:

### Fails both caps

| file | lines | bytes | surface |
|---|---|---|---|
| `fleet-directives.md` | 659 | 129,764 | skill (HQ) |
| `triage.md` | 570 | 70,208 | skill (HQ) |
| `upstream-merge-runbook.md` | 511 | 95,193 | skill (HQ) |
| `TOOLS.md` | 1,062 | 162,254 | brain (ops) |

### Passes 500 lines but fails 32 KiB — the dangerous class

| file | lines | bytes | note |
|---|---|---|---|
| `AGENTS.md` | **125** | **39,109** | **always-loaded** — 125 lines, 39 KB |
| `editor.md` | 401 | 48,189 | |
| `harvest.md` | 443 | 41,806 | |
| `hq.md` | 417 | 36,507 | |
| `BASH.md` | 272 | 38,853 | |
| `INTEGRATIONS.md` | 282 | 38,561 | |
| `SECURITY.md` | 317 | 36,186 | |
| `TELEGRAM.md` | 324 | 35,195 | |
| `CODE.md` | 247 | 34,429 | |
| `SKILL.md` | 295 | 32,797 | **always-loaded** |

**This is why a line cap alone is the wrong instrument.** AGENTS.md is 125 lines and
39 KB — it passes a line cap while being the single most expensive file in the system,
because it is injected into *every turn of every session*. Its density is the problem:
table rows and nested rule clauses, not line count.

### Over cap but append-only history

| file | lines | bytes | treatment |
|---|---|---|---|
| `CHANGELOG.md` | 6,446 | 897,434 | split by major version |
| `MEMORY.md` | 4,276 | 799,769 | rotate by month |
| `war-stories.md` | 348 | 27,631 | **passes** — the correct home for prose |

These cannot be trimmed by editing; deleting entries destroys the record. They must be
**rotated** — which is a different operation and belongs in the same process.

---

## 3. The cap

Two units, both enforced, because either alone has a hole:

```
LINES_CAP = 500
BYTES_CAP = 32768   # 32 KiB
```

**Exemption is a declared rotation, never a filename.** A file over cap is legal only if
it names its own archive rule in a header line, e.g.:

```
<!-- rotation: entries older than 2026-10 are in memory/archive/2026-09.md -->
```

A filename-based exemption (`CHANGELOG.md` is always exempt) re-creates the problem:
the file is exempt forever and grows forever.

---

## 4. The four parts

### Part 1 — the gate (the only part that matters)

A new class in `tools/audit/oc-lint-laws`, alongside `PHANTOM-FLAG` / `PHANTOM-VERB` /
`DIRECT-LEDGER-READ`:

```
FILE-OVERSIZE  <file> <lines>L/<bytes>B — exceeds 500L/32KiB; archive or split
```

It reuses the existing `add()` API and the `DEFAULT_CORPUS` walk, so it costs ~30 lines
and needs no new plumbing. Exit 1, same as every other finding class.

**This is Toolsmith's surface** (`tools/**`). HQ files it; Toolsmith implements it.
Without this, parts 2–4 are one more campaign.

### Part 2 — move incident prose off the hot path

AGENTS.md's always-loaded rule block splits as:

| | bytes | share |
|---|---|---|
| operative rules | 6,343 | **29.9 %** |
| dated incident prose | **14,824** | **70.1 %** |

Every clause matching `measured 20\d\d-\d\d-\d\d` is a receipt, not a rule. The receipt
belongs in `war-stories.md` — which already exists (27,631 B), already passes the cap,
and is already the declared home for exactly this material.

Mechanical, reversible, scriptable:

```
for each clause matching /measured 20\d\d-\d\d-\d\d/:
    cut from AGENTS.md
    append to war-stories.md under "## Rule N"
    leave "→ war-stories §Rule N" in AGENTS.md
```

The rule keeps its authority. The receipt keeps its home. AGENTS.md drops ~15 KB
(39,109 → ~24,000) and becomes a rule sheet a reader can actually hold.

**Caveat, stated plainly:** that prose is load-bearing in the sense that it is what
stops the same mistake being made twice. It stays *available* — `war-stories.md` is
`load_brain_file`-able and is already loaded on demand. What changes is that it stops
being paid for on every turn.

### Part 3 — deduplicate by owner, not by eye

The brain files declare their own ownership in `**Owns:**` headers, and the routing law
already says where a rule belongs. The expected duplication is the *same rule restated*
across AGENTS.md, a skill file, and MEMORY.md.

Greppable, no judgment needed for the finding:

```
extract every sentence containing never|must|only|always
normalize (lowercase, strip punctuation, collapse whitespace)
cluster by similarity >= 0.85
report clusters spanning >= 2 files, with all locations
```

One report. HQ then picks the canonical home per cluster — the routing law already
specifies which file owns which kind, so this is a lookup, not a debate.

### Part 4 — staleness is a different tool

"Outdated" != "too big". `oc-lint-laws` already does the staleness half for free: it
resolves every `oc-*` invocation in the law corpus against the tool's actual flags and
verbs. It found `oc-ship --resume` and `oc-ledger stamp proposal` this way.

The gap is **coverage** — `DEFAULT_CORPUS` names 18 files, while the tree holds 20 `.md`
plus `tools/docs/*.md`. Extending the corpus is a one-line change and is the cheapest
staleness win available.

---

## 5. Order of operations

1. **Part 1 first, alone.** A budget with a number in it, failing a gate. Filed to
   Toolsmith.
2. **Rotate the three append-only files** (CHANGELOG by major, MEMORY by month) with the
   header line the exemption requires. Without this, the gate is red on day one and gets
   muted.
3. **Run Part 2** on AGENTS.md. Mechanical, reversible, ~15 KB recovered on the hot path.
4. **Run Part 3** and act on its report.
5. **Extend the corpus** in Part 4.

Steps 2–3 are HQ/brain work and can proceed in parallel with step 1. Steps 4–5 follow.

---

## 6. What NOT to do

- **Do not spend effort on MEMORY.md's size as a context problem.** It is passive —
  reached through `memory_search`, never injected. Its 4,276 lines cost disk and search
  time, not window. Rotate it for tidiness, not for context.
- **Do not use a line cap alone.** AGENTS.md proves the hole.
- **Do not trim by deleting rules.** The cap is on *form*, not on coverage. A rule that
  is cut is a mistake that returns.
- **Do not exempt by filename.** Declared rotation only.
- **Do not run this as a campaign again.** If it is not gated, it is not fixed.

---

## 7. The one number

**Always-loaded set today: 78,754 bytes** (AGENTS 39,109 + SOUL 1,237 + USER 5,611 +
SKILL.md 32,797) ~ **20,000 tokens before the first user word**, on every turn. Part 2
alone takes that to ~64,000 bytes. The gate is what stops it climbing back.
