# TRACKER ROUTING — which GitHub repo each `tools/**` site targets

**Owns:** the per-site tracker decision for the **two-stream** issue-routing law
(`SKILL.md` §Hard rules — ISSUE ROUTING; owner order **2026-10-09**, superseding the
2026-10-03 21:17Z three-stream law and its 2026-10-08 14:59Z fork-only re-scope; amended
**2026-12-09** — the factory is standalone, so there are TWO streams and no third).
Records WHAT each tool targets and WHY, so a later reader does not have to re-derive it.

**Law (verbatim, SKILL.md §Hard rules — ISSUE ROUTING):**

| stream | tracker | what belongs there |
|---|---|---|
| **BINARY** | `leshchenko1979/opencrabs` (the FORK) | runtime behaviour, channels, providers, TUI, memory, tools — **EVERY** opencrabs binary issue |
| **FACTORY** | `leshchenko1979/opencrabs-dev-factory` | tooling, CI, release automation, process |

`opencrabs/opencrabs` is **NOT a stream**: nothing files issues there and nothing opens
pull requests there since 2026-12-09 (see the retirement note below).

**Two things were bundled on 2026-10-08. BOTH are now retired.**

**(a) The ISSUE-ROUTING discriminator — RETIRED (2026-10-09).** The notion that the fork
takes only `FORK-ONLY defects` no longer routes anything: the fork takes EVERY binary
issue, so no such split exists and nothing routes on a fork-only test.

**(b) The HARVEST machinery — RETIRED (owner order 2026-12-09).** This paragraph used to
say the machinery SURVIVED, because the boundary register
([#761](https://github.com/leshchenko1979/opencrabs/issues/761) — `harvest-registry.json`
→ `manual_records`, the `not-upstreamable` rows) and the census `FORK_ONLY_SURFACE`
predicate (`tools/archive/oc-harvest-census`, archived 2026-12-09 by #348) decided whether a COMMIT could be ported
upstream — a hunk whose body depends on a declaration absent upstream was REFUSED
fail-closed. That lane no longer exists: the factory is STANDALONE, HARVEST is a
**RETIRED role**, nothing ports upstream, and neither the boundary register nor the
`FORK_ONLY_SURFACE` predicate gates any live lane. The 2026-10-09 quote that kept the
lane alive (*"the harvesting process will still open PRs at upstream repo"*) is
superseded by the 2026-12-09 order, and the three law files that governed it —
`harvest.md`, `upstream-merge-runbook.md`, `reference-upstream-refs.md` — were deleted in
`9f035a604`. **The historical fact that the machinery existed is kept here, dated; no
live rule routes an issue on `FORK_ONLY_SURFACE` or on a `not-upstreamable` row.**

**RENAME (2026-10-04) — historical, and BOTH upstream slugs are now LEGACY ANCHORS:**
upstream `adolfousier/opencrabs` was renamed to **`opencrabs/opencrabs`**. Neither slug is
a tracker any more (standalone, 2026-12-09), and nothing files on either. Both stay in the
claim-ownership SET — and only there — because `Issue-Ref` trailers written before the
retirement name them, and dropping either would turn every such ref into a #379
foreign-ref refusal. They are **NOT** trackers and NOT a second number space.

`Closes #N` is **VALID same-repo** (a fork binary issue, closed by the fork commit that
fixes it), **FORBIDDEN across trackers** (a fork or factory issue has no number space in
the other tracker). *Retired with the standalone corpus (2026-12-09):* the old carve-out
"the upstream PR body ends `Original issue: <full URL>`" — there is no upstream PR body
any more, because no lane opens one. Claiming = assignment on the tracker, **ATTEMPTED
AND VERIFIED**; the ledger `claim` row + `Issue-Ref` trailer then carry the claim. A
mandatory duplicate sweep (open+closed, issues+PRs) runs BEFORE filing.

## The assignment leg — VERIFIED on both live trackers

**Owner order 2026-10-03:** claiming is the tracker ASSIGNMENT (the public
signal) **plus** the internal `Issue-Ref` trailer + workers-ledger `claim` row.

- **BINARY tracker — the FORK `leshchenko1979/opencrabs`:** we hold `admin`, so the
  assignment WRITE succeeds (`gh issue edit <N> --add-assignee @me` → rc 0). **The
  assignable set is exactly ONE login** — `gh api repos/leshchenko1979/opencrabs/assignees`
  returns `leshchenko1979` and nothing else (measured 2026-10-10) — so the creation gate's
  `--assignee` value is `leshchenko1979`. **The pre-2026-10-09 `adolfousier` constant is
  RETIRED:** he is not a collaborator on the fork (`collaborators/adolfousier` → 404) and
  `--add-assignee adolfousier` **silently no-ops** (rc 0, assignees unchanged — the failure
  reads as success). It was calibrated when the binary tracker WAS upstream.
- **FACTORY tracker `leshchenko1979/opencrabs-dev-factory`:** we hold `admin`; the
  assignment has always worked — its assignable set is the same single login
  `leshchenko1979` (measured 2026-10-10).
- **The upstream TRIAGE grant (2026-10-04) is HISTORICAL** — `opencrabs/opencrabs`
  receives neither issues nor pull requests from us (standalone, 2026-12-09), so no claim
  and no assignment happens there.
- **Where a platform STILL denies the assignment**, **record the denial, never silently
  skip it** — a silent skip is indistinguishable from a permission limit — and let the
  ledger `claim` row + `Issue-Ref` trailer **BE** the claim.

In the BINARY row, **`tools` means `src/brain/tools/**`** — the runtime tool
registry compiled into the binary — **not** the CLI `tools/**` directory this
document is about. `oc-issue-scope` already encodes exactly this split:
`tools/**` = IN (factory), `src/brain/tools/**` = OUT (binary).

**Topology, verified live:**

| slug | role | evidence |
|---|---|---|
| `leshchenko1979/opencrabs` | **BINARY tracker** + CI host + PR target | PUBLIC, issues enabled; we hold `admin` |
| `leshchenko1979/opencrabs-dev-factory` | FACTORY tracker | PUBLIC, issues enabled; we hold `admin` |
| `opencrabs/opencrabs` | **LEGACY ANCHOR only** — not a tracker, not a PR target since 2026-12-09 | PUBLIC, `hasIssuesEnabled: true` (historical issues readable); renamed from `adolfousier/opencrabs`; retained in the claim-ownership set so pre-retirement `Issue-Ref` trailers still anchor |
| `adolfousier/opencrabs` | **LEGACY ANCHOR** — pre-rename alias of the row above (GitHub redirects it) | retained in the claim-ownership set only; not a separate number space |

**"PRs still land upstream" is RETIRED (2026-12-09).** The HARVEST lane used to port
mature fork work upstream as PULL REQUESTS whose bodies carried
`Original issue: <fork issue URL>`, never `Closes #N`. Nothing ports now; the fork is the
whole world, and no lane opens a PR against `opencrabs/opencrabs`.

## The `Issue-Ref` trailer under two trackers

`tools/lib/oc_claims.py` parses a commit trailer's issue number against a
**HOME-SLUG SET**: the TWO live trackers (fork + factory) **plus both upstream slugs
as LEGACY ANCHORS**. The set is retained — not the upstream trackers — so a
pre-rename or pre-retirement `Issue-Ref` trailer still anchors, and so a foreign slug
is still refused (#379). **Nothing files on either upstream slug since 2026-12-09**;
they are anchors in a lookup table, not trackers.

```python
HOME_REPO_SLUGS = (
    "leshchenko1979/opencrabs",              # BINARY tracker (the fork)
    "opencrabs/opencrabs",                   # LEGACY ANCHOR — upstream slug; nothing files there since 2026-12-09
    "adolfousier/opencrabs",                 # LEGACY ANCHOR — pre-rename upstream slug (redirects)
    "leshchenko1979/opencrabs-dev-factory",  # FACTORY tracker
)
```

The four VALUES are load-bearing and must not be pruned: dropping either upstream slug
turns every ref written before the rename or the retirement into a #379 refusal. A slug
outside the set is **still refused** — that refusal is the #379 protection, and it keeps
its discriminating control (a non-tracker slug such as `acme/widgets#7`).

**Resolution ambiguity is the hazard, and it is real:** the number spaces overlap, so a
bare `#N` names an issue in whichever tracker happens to carry it. `sweep-closed-claims`
must therefore **not** report a claim CLOSED on a single-repo hit: a token is CLOSED only
when it is closed in **every** home repo where it exists **and open in none**. Anything
else is OPEN — the ambiguity can only ever resolve toward "still open".

## Per-site decisions (the HQ-named sites)

| # | site | refs found | decision | why |
|---|---|---|---|---|
| 1 | `tools/issue/oc-issue-create` | `:76` `UPSTREAM_SLUG`; `--root upstream:` normaliser | **`--tracker binary\|factory`** (default factory); `binary` resolves to the FORK; legacy `fork` accepted as an alias of `binary`; print the resolved target. `--root upstream:<sha\|PR\|path>` still RESOLVES its object against `opencrabs/opencrabs` **read-only** (`:761-766`, `:863`) — a provenance check on a declared inherited surface, never a write | the creation-time intake tool — the stream split IS its job; `binary` lands on the fork, and nothing is FILED upstream |
| 2 | `tools/issue/oc-issue-sweep` | `:49` `FACTORY`/`FORK`; usage; shim; assertions | **`--factory`** and **`--fork`**; **RESIDUAL CLOSED by [#349](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/349) (2026-12-09): the tool runs FOUR searches — fork + factory, open AND closed each (`:182`)** — and never touches `opencrabs/opencrabs`. `--upstream` is now REFUSED (rc 2) instead of accepted-and-ignored, because ignoring it would have let its value be parsed as the QUERY — a sweep for the literal string `opencrabs/opencrabs`, which is the silent-wrong-answer shape. Pinned by selftest legs that RECORD the search set: exactly those 4 specs, and zero hits for the retired slug | it IS the mandatory duplicate-sweep tool; a sweep that misses a live tracker cannot satisfy the law — and the retired pair was over-coverage, not coverage |
| 3 | `tools/issue/oc-issue-scope` | `FORK_REPO`; `-R "$REPO"` | **default → the FORK** | body-surface classifier over a *population* of issues; the binary population now lives on the fork |
| 4 | `tools/issue/oc-issue-dispatch` | list/view/landed-filter/envelope/fixtures; `TRACKERS["binary"]` | **`--tracker binary\|factory`** (default factory); `binary` → fork | the issue-reader; envelope URL and list/view slug must follow the tracker |
| 5 | `state/oc-questions` — **LEFT THIS TREE 2026-12-30** | `FORK_REPO`; probe | **default → factory tracker** | files factory questions; the tracker is already framed as a factory parameter (`OC_QUESTIONS_TRACKER` env kept). The tool itself is now the meta-factory's (`TEMPLATE/tools/questions`), so this row records the decision that was made while it lived here |
| 6 | `tools/lib/oc_claims.py` | `HOME_REPO_SLUGS`; `_is_foreign_ref`; `parse_issue_ref_value` | **home-slug SET** — the two live trackers (fork + factory) **plus both upstream slugs as LEGACY ANCHORS** | "our space" is the union of the two trackers and the pre-retirement refs that still sit in the ledger; a legacy upstream ref must keep anchoring and a foreign slug must still be refused (#379). The two upstream values are retained deliberately — dropping either turns every pre-rename binary ref into a #379 refusal |
| 7 | `tools/state/oc-ledger` | `HOME_REPOS` (shell `:260`, python `:8642`); confirm view; sweep probe; texts | **RESIDUAL CLOSED by [#349](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/349) (2026-12-09): `HOME_REPOS` names EXACTLY the TWO live trackers** — `leshchenko1979/opencrabs` and `leshchenko1979/opencrabs-dev-factory` — in BOTH declarations (the shell list `confirm` walks and the python tuple the sweep probe walks), so neither `confirm` (`:8367`) nor the sweep probe (`:8657`) asks upstream any more. Pre-retirement claims still resolve through `Issue-Ref` anchoring (`tools/lib/oc_claims.py` `HOME_REPO_SLUGS`, deliberately untouched), which answers a different question from "does this issue exist live" | a confirm satisfied by a lookup on a DEAD tracker is a false pass: it proves the claim exists somewhere that no longer accepts anything. The anchor set, not this list, is what keeps pre-retirement refs resolving |
| 8 | `tools/audit/oc-watcher-audit` | fixtures; fallbacks | **NO CHANGE** | those refs are **CI-run** refs, not issue-tracker refs: the fork still runs `PR-lane gates`; the two fallbacks fire only when a checkpoint names no repo |
| 9 | `tools/state/tools.toml.example` | no tracker slug at all — the two placeholder paths at `:16` | **already carries `opencrabs-dev-factory`** (`grep -c 'opencrabs-skill'` → 0); no further edit needed | the stale repo NAME is gone: the example points a new install at the factory tree, and it names no upstream path |

**Sites deliberately NOT changed:** `oc-issue-dispatch:3136` `--repo` is a
**PATH to the opencrabs checkout**, not a slug — rewriting it to a slug would
break the tool. It is untouched.

## Verification

- per-tool `--selftest` for every edited tool, and the #379 refusal leg's
  control re-armed with a discriminating non-tracker slug;
- `cd tools/tests/pytest && python3 -m pytest` (the battery) — must exit 0;
- `tools/docs/RC-CONTRACT.md` gains a routing stanza on each edited row;
- `oc-vendor-drift` reads `IN_SYNC` — a reworded routing comment inside a vendored tool
  must move `vendor-manifest.json`'s `match`/`match_upstream` pair with it, or the drift
  audit reads the rewording as drift;
- the tracker permissions that gate the assignment leg are read live, never
  assumed — `gh api repos/<slug> --jq .permissions`.
