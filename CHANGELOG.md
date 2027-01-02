## v0.4.462 — cycle c36 closes: the batch that unblocked its own cap

Landed cycle `20270101-c36` under EXCEPTION 3 (accepted findings land in their entirety, no
owner gate). **61 findings returned, 61 dispositioned, 16 landed.**

### The structural result

Six of the 24 Duty-4 asks were **cap-blocked before they were content-blocked** — `SKILL.md`
had 108 B free and `editor-smoke.md` had 10. So the batch's first act was B-2: the pytest/xdist
mechanics left the always-loaded router for `tools/tests/pytest/README.md`, where the
enforcement actually lives, and the router kept a two-line rule plus a pointer. That is the
#469 doctrine applied to itself — L1 carries the rule, L3 carries the mechanics.

`SKILL.md` **32,660 → 31,936 B**; `review-lenses.md` **31,866 → 31,824 B**. Neither is
FILE-OVERSIZE any more, and the freed headroom is what let three further asks land in the same
batch.

### Law corrections worth naming

- **G-3 (HIGH) — the router told lanes to read a log that is empty.** `SKILL.md:210` said "read
  the daemon log for `sub-agent worktree:` — never the receipt". The binary does the opposite:
  `receipt_line` renders `Worktree: none — <cause> — …` with a distinct cause and one remedy per
  `NoTree` variant (`worktree.rs:199,251`), while the `NotARepo` arm — the one a lane actually
  hits — returns at `:278` with **no tracing call at all**. Nine lanes carried a rule that
  pointed them away from the only diagnostic that exists.
- **A-1 / D-1 / F-2 — three lenses, one dead line.** `triage.md:62` cited `state/oc-questions`,
  deleted 2026-12-30, with a stale 8-verb list; the register's own RETIRED row names ten verbs.
  The line now points at the meta-factory path and at that row instead of restating a verb set
  that moves.
- **G-1 (HIGH) — `hq.md` lost its `§EXCEPTION 3` pointer** in `f4da85a99`, which read a
  duplicated bullet as noise. That pointer is the only home of the no-owner-gate authority, so
  the carve-out had landed in a file the carved-out role never opens — the same class c34
  recorded.
- **TM-2fae-P1 — `toolsmith.md`'s DONE formula was unsatisfiable.** It demanded "zero failed or
  skipped"; the receipt has no skip key (the skip branch increments nothing and writes no
  field), and three consecutive receipts read `6 skipped`. A formula that cannot be met on a
  healthy run teaches lanes to ignore formulas.
- **TM-2fae-P3 — the closer could not find a worktree receipt.** `oc-issue-close --receipt`
  defaults against the SKILL tools dir, not the tree that ran the battery.
- **ED-4b44-P3 — `README.md` presented `$OC_DEV_STATE` as a live root.** It is unset in a normal
  shell; the literal path is now written and the variable named as the trap it is.

### Against the reviewers (3 REFUTED)

A-2, D-2 and F-3 were false claims, each killed with a positive control: `SKILL.md` has zero
`question` mentions at HEAD **and** at the subject (`worktree` → 11 at both); the install doc
already reconciles its own example entry in the same paragraph; and `oc-smoke --help` prints
the unbounded-probe warning three lines below the line the lens quoted.

### Routed, not dropped (13)

Eight lens and five Duty-4 findings are tools/ code — TOOLSMITH's surface: the `oc_snap_guard`
deferral has no test leg, `oc-smoke`'s rc-137 branch is unarmed, `oc-cycle.sh` is loaded five
ways, `oc-land:498` and `oc-commit:799-803` state the same gate-2c differently, and `oc-ship:2458`
still prints an unset session id in its skip message. Plus **HQ-P1**: the review carrier has no
close leg — it can open a cycle and dispatch children, and nothing persists or closes, which is
why this cycle sat open for 24h while all eleven reports existed in the children's records.

### The cap work is not done

`triage.md` (54,830), `hq.md` (48,446) and `editor.md` (67,682) remain OVER and need a **split**,
not a trim — the doctrine's own open case from #469.

## v0.4.461 — state-gc arm (b) asks whether the actuator declined over the gate, not whether the repo is over it

Found by the `oc-version-heartbeat` cron on 2027-01-02T02:14:56Z: all four version fields agreed
at `0.4.460` — SKILL.md frontmatter, the newest CHANGELOG heading, the `v0.4.460` tag on
`4a852e15a`, and the ledger row — so nothing contradicted itself. What moved was the **law
digest**: `00889c63…` on the tree against `292858e2…` on the newest skill-bump stamp, `CAUSE
UNBUMPED-LAW`. One declared LAW_FILE changed after the stamp: `tools/docs/HEALTH-CHECKS.md`
(+15, carried in `e933d4704`) — the oc-health card that records the #471 predicate. This entry is
that bump; it adds no law text of its own.

**The fix it publishes (#471).** `tools/state/oc-health`'s state-gc arm (b) compared the state
repo's loose bytes against the SAME 64 MiB gate the actuator fires on (`oc-ship:3118`) and against
no baseline, so it re-fired forever on accumulation that only a ship can clear — measured live, the
repo grows 22.4 MiB/h (gate crossed in 2.9 h) while the actuator runs only inside a ship (median
gap 5.2 h, max 85.2 h). It now asks the question it can answer: **did the actuator decline while
over the gate**, with its baseline taken from the actuator's own receipt, whose `loose A -> B KiB`
is the only record of what it did.

- loose ≥ gate AND the newest receipt is a skip that itself recorded loose ≥ gate →
  `state-gc-loose` fires (a genuine under-fire);
- loose ≥ gate with a fresh `ok` receipt (loose back at ~0) → accumulation since a ship: a clean
  line naming it, and the 48 h cadence arm keeps the no-ship window, so one condition is never
  reported by two arms;
- `FAILED` stays `state-gc-failed`; an absent or unparseable receipt stays a NOTE.

Arm (a) is fixed in the same commit because the two arms contradicted each other in one run: a
below-threshold skip was reported as `state-gc: ran 2h ago`, i.e. a deliberate no-op stamped as
housekeeping that happened. A skip now says it is a skip, and one parse of the newest receipt
feeds both arms.

**What it cannot reach, stated rather than left to discover.** The firing branch needs a receipt
the shipped actuator cannot currently produce, so the leg pinning it is constructed and its
reachability condition is spelled out in the card. The battery receipt is `1284 passed, 6 skipped,
0 failed` at `e933d4704` (run `local-20270101T184243Z-1486745`), re-run in this lane at HEAD
`e67a849fd` (`local-20270102T022414Z-2488744`) for the sync gate.

### Bundled in this range

- `9ae730208` fix(tools) — state-gc arm (b) judges reclamation, not level (#471).
- `1ec0c7ad6` test(tools) — pin both directions of the #471 predicate and mutate it.
- `e933d4704` docs(contract) — record the #471 rule in `tools/docs/HEALTH-CHECKS.md` and move the
  oc-health selftest count to 232.
- `e67a849fd` chore(receipt) — battery PASS 1284/0 for `e933d470`.
- `c6f462328`, `e267d183a` docs(release) — v0.4.460's own C8 addenda, landed after that sync and
  carried here.

## v0.4.460 — the routing gap was a measurement error: case WITHDRAWN, lesson kept

v0.4.459 shipped a doctrine with a case in it that was wrong. Owner annotation on
`research/law-placement-doctrine.md` §Applied to the two open cases: *"Remove this link, the sessions
find other methods just fine."*

The case claimed `tg_session` was an unreachable routing hop — a Telegram link arrives, no lane knows
the way to a session id, so the rule belongs in L3 with an L1 one-liner naming the script. The
evidence was that **`tg_session` is named in zero law files**. That is a measurement of the CORPUS.
The claim was about the CAPABILITY, and the two are not the same object. Lanes reach their own
methods; a tool nobody cites is unfashionable, not unavailable. This is the absence law (
`SKILL.md` §Hard rules, EVERY ABSENCE ASSERTION NAMES A POSITIVE CONTROL) turned on its own author:
the citation count was a correct zero, correctly instrumented, and
**vacuous** — it described the documentation, not the runtime.

The claim had propagated past the doctrine into three law surfaces, so the withdrawal is four cuts:

- **`research/law-placement-doctrine.md`** — the case is marked **WITHDRAWN**, not softened, and the
  space it freed carries the lesson: an uncited tool measures the corpus, never the capability.
- **`SKILL.md`** — the L1 bullet loses the `tg_session(link=…)` clause. It now says `--situations`
  lists the situation recipes, and stops naming one.
- **`tools/audit/oc-law-point`** — `tg-link` is kept as a **convenience, not a gap-fix**: a
  three-number `t.me/c/` link carries a forum topic and a two-number one does not, so the recipe
  saves a wrong guess. It no longer claims to repair a missing route. The tool's own header is
  corrected with it — 6 dead citations had accumulated, not "11 of 162".
- **`tools/docs/RC-CONTRACT.md`** — the tool's register row drops the routing-gap framing.

**Two rotted figures went with it**, because a doctrine about measurement discipline carrying stale
numbers refutes itself. The L5 row said "4 of 11 section citations dangle"; the honest count is
**6 genuinely dead, with no gate ever reddening on one**. The L1 headroom line quoted 1,324 B, a
figure the v0.4.459 bullet then spent: `SKILL.md` stands at **32,660 of 32,768 B, 108 B free**, and
the doctrine now says to MEASURE that number with `oc-lint-laws` rather than trust prose that was
true one commit ago.

**A separate find, disclosed not fixed.** `oc-lint-laws` reports 2 `SECTION-CITATION` findings that
are false: its matcher over-captures trailing prose, so `hq.md §Duty 4 reaches for` and
`reference-fleet-reload.md §Post-compaction) in full` are read as section NAMES. Both anchors exist —
positive control: `## Duty 4 —` at `hq.md:171`, the `[LANE]` heading in `reference-fleet-reload.md`.
Same over-capture class that once made `oc-law-point --verify` report 45 phantom dead citations in a
single pass. Pre-existing, non-fatal, and TOOLSMITH's surface — filed rather than patched from here:
[#470](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/470), parented to #398, which
bounded only the comma and left the word boundary (#398 fixed a span ending at `, and 17 (build
triggers) in`; neither finding here carries a comma).

### Bundled in this range

- `920fdefb9` fix(skill) — the withdrawal across the three law surfaces, plus the tool-header
  correction.
- `2c517c032` chore(receipt) — battery PASS at `920fdefb9`, clean tree: 1284 passed, 0 failed,
  6 skipped.
- `4a852e15a` chore(release) — this bump.
- `2ed64cd10` docs(release) — v0.4.459's own C8 addendum, landed after that sync and carried here.
## v0.4.459 — law is placed by its LOADER: `oc-law-point` is the L3 mechanism, and it can no longer lie

Owner order 2027-01-01: *"we need to be aware of the mechanisms that load the files that we create …
we need to place the important and ever used info into the well working mechanisms while the flaky
loading should work with less important information. And … use our scripts to give out pointers to
skill files for special situations."*

That order follows a measurement, not a hunch. `reference-fleet-delivery.md`, cited as canonical from
four files and named in the reload mandate, was **opened zero times in four days** — and the one lane
to load it on 12-28 drafted *removal* of the citations pointing at it. My answer to that had been
"put the fix in `editor.md`", and then "split `editor.md` into three" — both wrong in the same way:
neither asked **which mechanism delivers the file**, and a split moves law from a file the agent is
handed into files it must remember to open. 30.7% of `editor.md` behind a pointer decays the day it
moves.

**The five loaders, and what each one is worth.** `SKILL.md`'s body is injected when the skill
activates (guaranteed). `globs:` frontmatter makes the gate REJECT a tool call on a matching path
(forced). A tool's own output is in context because the call produced it (high — no pointer to
follow). Aux section recall fires only when the words match (probabilistic). Pointer prose decays
hardest. Every `.md` beside `SKILL.md` is **auxiliary**: `discover_aux_files()` catalogues it at load
and injects nothing — **catalogued is not loaded**, and that one sentence is the whole correction.

L1 also has a ceiling, and it is nearly reached: `SKILL.md` carries **1,324 bytes** of headroom under
the 32 KiB cap. "Put it in the main file" is right, and cannot scale. That is what L3 is for.

**`tools/audit/oc-law-point`** (591 lines) is the L3 mechanism. Verbs: `<term>…` ranks corpus
sections and prints `path<TAB>§Heading`; `<situation>` prints a curated recipe (`--situations` lists
them; `tg-link` is the first — a Telegram link resolves through `tg_session(link=…)` instead of
asking the owner for a thread id); `--verify` checks every citation in the corpus; `--placement`
prints the loader table. It refuses to print a pointer it has not proved resolves, and an empty
corpus is rc 3, never a vacuous zero.

**The instrument shipped lying, and that is the part worth recording.** Its first `--verify` printed
`VERIFY OK`. It had examined **zero** citations: `python3 - <<'HEREDOC'` reads the *program* from
stdin, so the piped file list was consumed by the parser and `sys.stdin` was empty inside the script.
A second draft knew only the `` `file.md §X` `` form (closing backtick *after* the section) and was
blind to the `` `` `file.md` §X `` `` form — **16 citations never examined**, clean again. A third
indexed only `#` headings, so `§Restart scope` (a bold bullet label), `§ISSUE ROUTING` (a bullet) and
`§disk absorption` / `§GENERATED-IGNORED` (bold glossary entries) read **DEAD** — five false absences
manufactured by the checker. Each was caught by a control, not by review: the injected-dead-citation
control went green when it should have gone red.

Resolution is now one embedded Python pass (0.24 s over 25 files; a bash draft took minutes):
word-boundary prefix match in **both** directions — a heading may prefix the citation tail
(`§Duty T5 owns the duty…`) or the tail may prefix a longer heading (`§Post-compaction` →
`Post-compaction skill reload & context manifest curation`) — headings **and** bold labels indexed,
trailing punctuation stripped. A missing file and a present-but-anchorless file are **different
verdicts**: collapsing them emitted `DEAD-FILE` for a file that is on disk, a false statement about
the filesystem.

Two new selftest arms (8 → 10) pin the two forms that fooled the earlier matchers, and each arm
**resets its own fixture** — the first drafts inherited a stale dead citation from an earlier arm and
stayed green under mutation, a vacuous arm one level in. Three mutation controls: removing label
indexing reddens arm 10, reverting the citation form reddens arm 9, collapsing the two verdicts
reddens arm 9.

**What the honest instrument found on its first real run:** six dangling citations across
`README.md`, `editor-smoke.md`, `reference-glossary.md` and `triage.md`, all repointed to sections
that exist. The count itself is the finding: the corpus had been citing sections nobody could
follow, and nothing reddened.

**One line of L1.** `SKILL.md` gains the loader law as a bullet, because "law is placed by its
loader" is the rule that decides where every future rule goes — and the bullet sits there at 32,746
of 32,768 bytes, which is why it points at `oc-law-point` for the procedure and the doctrine for the
reasoning rather than restating either.

`tools/docs/RC-CONTRACT.md` gains the tool's register row (its absence was red in
`test_rc_contract`), and `test_tool_wrappers`'s hardcoded `TOOLS` gains the sweep entry at a 120 s
bound.

### Bundled in this range

- `d487e17d9` feat(factory) — the doctrine's first landing: `oc-law-point` created (selftest 8 arms), the `SKILL.md` L1 loader bullet added, four dangling citations repointed, the `test_tool_wrappers` sweep entry.
- `ba49c8db7` fix(factory) — the verifier rewrite that made the tool honest: embedded Python pass, both citation forms, headings **and** bold labels as anchors, `DEAD-FILE` split from `DEAD-SECTION`, two new selftest arms (8 → 10) with their own fixture resets, the `RC-CONTRACT` register row (its absence was red in `test_rc_contract`), and `triage.md:53` repointed.
- `208d32c69` chore(receipt) — battery PASS at `ba49c8db7`: 1284 passed, 0 failed, 6 skipped, 258.49 s.
- `478dd2777` docs(release) — v0.4.458's own C8 addendum, landed after that sync and carried here.

Nothing else. This release is the doctrine and its mechanism.

## v0.4.458 — check 2 stops inventing orphans: it asks each candidate which repo owns it

`oc-health --class git_vcs` check 2 compared "worktrees on disk" against "worktrees registered" —
but the registered half was **two hardcoded repos** (`$FORK`, `$SKILL_CHECK`) while the on-disk half
scanned `WT_PATTERNS`, whose profile root is **shared across eight repositories**. Every tree the
other seven repos owned was therefore "not registered": the finding text of the day reads **12
dir(s) on disk are NOT registered worktrees**, and each of them carried the remedy line
`remove via tools/git/oc-wt, never rm -rf` — an instruction that, obeyed, would have deleted another
factory's live, clean, registered tree.

This was the same failure class as the worktree sweep written up in AGENTS.md rule 12: **a directory
listing is not the population.** The check enumerated the trees it expected to find and called
everything else residue.

### #468 — the owner set is discovered from the candidates, not declared

`worktree_owner()` resolves each on-disk candidate to the repo that actually owns it, by reading that
candidate's own `.git`:

- **`.git` is a FILE** → a linked worktree. Its `gitdir:` pointer is
  `<owner>/.git/worktrees/<name>`, so the **`worktrees` path component is the discriminator** — which
  is what keeps a SUBMODULE pointer (`<super>/.git/modules/<name>`) from being mistaken for a
  worktree of the superproject. A relative `gitdir:` is resolved against the tree itself.
- **`.git` is a DIRECTORY** → a standalone clone that merely LIVES under a `WT_PATTERN`
  (`~/opencrabs-wt/1138-notify-churn` is still one). Its owner is **itself**, which is what makes it
  registered rather than leftover. `is_git_checkout` still gates it, so an EMPTY `.git` directory
  keeps counting as the leftover it is.
- The owner is normalised to the repo's **toplevel** so the set dedupes against `$FORK` and
  `$SKILL_CHECK` — without it one repo enters twice (`<repo>` and `<repo>/.git`) and pays two
  `git worktree list` calls for one answer. A bare repo keeps its `.git`-named directory, since only
  a real admin dir matches the `*/.git` suffix.

Then **one `git -C <owner> worktree list --porcelain` per DISTINCT owner**, not per candidate: the
measured box resolved **6 owners across 67 candidates**. The old `tail -n +2 | awk '{print $1}'` also
silently parsed the **main worktree away** from each listing, so a repo's own checkout was invisible to
the comparison; that is fixed with it.

The shortcut was considered and rejected **in a code comment**, which is the part worth keeping:
globbing `$HOME/*/.git/worktrees` for owner names is the same defect one level up — it assumes where
repos live instead of asking the trees that are actually on disk.

### The selftest proves the discriminator, not just the fix

Three arms, and the middle one is the one that makes the other two mean anything (selftest 208 → 217):

| Arm | Asserts |
|---|---|
| third-repo worktree is NOT an orphan | the DISCRIMINATOR — a live tree owned by a repo that is neither `$FORK` nor `$SKILL_CHECK` must read clean |
| a GENUINE orphan in the same directory still `rc 1`, **exactly 1** named | POSITIVE CONTROL — the check still finds real residue, and the count distinguishes a working diff from a check that flags everything |
| mutation control reverts the discovery to the two hardcoded repos | arm (a) **reddens**, so the arm is not vacuous |

Verified on the landed head, not taken from the hand-off: `oc-health --selftest` →
**PASS=217 FAIL=0**. On the live box the check now reports **98 registered, 66 on disk, 0 orphans**,
where the pre-fix read mode of the same directory produced the false-orphan findings.

**Still open, stated deliberately:** the DESTRUCTIVE REMEDY PROSE is unlanded. The code can no longer
mint a false orphan, but the wording `remove via tools/git/oc-wt, never rm -rf` still sits on the
genuine-orphan finding for the next real one, and a reader who trusts it inherits the hazard the code
half just removed. That is the prose half of #468 (proposal P4, cycle 20270101-c36) and it ships
separately.

Refs #468 · #286 · #288

### Bundled in this range

- `16d5f94c9` — HEALTH-CHECKS check 2's `Where:` line names the discovered population and records the
  two-hardcoded-repos era; RC-CONTRACT's `oc-health` selftest count goes 208 → 217.
- `2e615216b` — the bump commit: `SKILL.md` version line and this entry. Named here because the
  version record is the only place a bundled change's ship date exists.
- `25961bd51` — this release's battery receipt (`1283 passed, 0 failed, 6 skipped` at `16d5f94c9`,
  `tree_dirty: false`, `gate_base: 409f00693…`, `slow_awoken: []`), committed alone so the graded
  tree and the version bump stay separate commits and the #302 containment gate reads the gap as
  exempt. First bump whose receipt can re-derive its own count from the artifact — v0.4.457's fix
  earning its keep on the next release.

## v0.4.457 — the receipt records its own gate selection, so its number can be re-derived from the artifact

A battery receipt carried `pass` and `head_sha` and nothing else about WHY that many tests ran. The
same tree could report two different counts, both green, both clean, with no field saying why — so
"why 1272 here and 1268 there?" had no answer inside the artifact. It had one in the environment,
and this release records it.

### #467 — the executed count was a function of three inputs, and the receipt named one

Measured: two receipts, **same commit** `1c8345002`, both clean, both PASS, differing by four.

| Run | `gate_base` | SLOW legs | `pass` |
|---|---|---|---|
| worktree, 11:14Z | `8ebef0880` — started before the ff-merge landed | 4 woken | **1272** |
| main, 11:42Z | `1c8345002` — base == HEAD, empty diff | 4 deselected | **1268** |

`tools/tests/pytest/tools/test_tool_wrappers.py` computed the conditional SLOW tier **at import**,
i.e. at collection: `_touched_paths(REPO_ROOT)` diffed from `merge-base origin/main HEAD`, and the
marks were applied at collection — so `pytest.ini`'s `-m "not slow"` **deselected those legs at
collection**. Nothing failed; they were never selected. The four in play: `test_tool_selftest[oc-ship]`,
`[oc-swap]`, `[oc-fanout]`, `[oc-gate]`.

So `pass` was a function of **the tree**, **the gate base** and **`OC_GATE_ALL_SLOW`**, and the
receipt recorded only the first.

`tools/tests/pytest/lib/gate_select.py` (283 lines) is now the ONE selector, consumed by both
`test_tool_wrappers` and `conftest`; `test_tool_wrappers` defines nothing itself. `receipt.FIELDS`
goes 23 → 25:

- **`gate_base`** — the sha the selection diffed from, or `null`.
- **`slow_awoken`** — the sorted tool names whose SLOW legs the gate woke, or `null`.

`[]` and `null` are **distinct and mandatory**: `[]` means *the range resolved and nothing woke*;
`null` means *the range could not be resolved, so nothing waking is the fallback rather than a
finding*. Pinned by opposite tests. A determined zero must never be able to look like a failure to
look (#354).

**The controller recomputes, it does not read the worker.** `SLOW_AWOKEN` is a module global in a
collection module the controller does not hold under `-n 4`, so `record_gate_selection` calls the
same selector over the same inputs instead — the recorded value therefore cannot describe a selection
other than the one the marks were decided by. `OC_GATE_BASE` is in the environment and inherited by
the controller, so the recomputation sees the worker's range.

**It instruments the gate, it does not alter it** — the check that matters, reproduced here on the
landed tree:

- `test_tool_wrappers` collected **61/70** (base == HEAD) and **65/70** (`OC_GATE_BASE=8ebef0880`) —
  identical to the pre-change numbers measured on `main` before a line was touched.
- Whole-suite node ids: **1289 vs 1293**, and the difference is exactly the four legs named above,
  nothing else.
- `OC_GATE_ALL_SLOW=1` collects all **70**, unchanged.

The fix is diagnostic only: no threshold moved, no leg renamed, no selection changed. It made an
existing selection legible.

Refs #467 · parent #406

### Bundled in this range

This sync also carries three commits that are documentation and evidence rather than code:

- `8daf892c1` — the v0.4.456 correction: that entry's recorded cause (staleness, singular) was wrong;
  the count gap is the SLOW-tier selection, and the release above is its fix.
- `b86aeceb3` — names the commits v0.4.456 bundled.
- `fd4fd045d` — this release's own battery receipt (`1283 passed, 0 failed, 6 skipped` at
  `dda37cee3`, `tree_dirty: false`), committed alone so the graded tree and the version bump stay
  separate commits and the #302 containment gate can read the gap as exempt.

## v0.4.456 — four tool defects publish: two false smoke verdicts, a mirror paid by `--help`, and a wake nobody asked for

Published on the battery receipt that TOOLSMITH's four fixes landed on. `oc-ledger check-version`
read `UNPUBLISHED-TOOLS` against v0.4.455: fifteen `tools/` paths were on `main` naming no version,
so they were un-publishable while the version stood still. This bump is the only thing that could
heal it, and only the HQ lane publishes — hence the release, not a fifth fix.

### #462 — a probe the shell could never start was recorded as a BEHAVIOURAL FAIL

`--probe` is EXECUTED by `bash -c`, never described, but a probe the shell could not START was
compiled by the generic non-zero branch into `VERDICT=FAIL` + `behavioral=failed` + a FAIL row in
the canonical `smoke-verdicts.log` **attributed to the issue**. Measured blast radius: 5 such rows
across #317 (rc 126), #1140 (rc 2 parse failure AND rc 127 — two rows, one run), #1307 and #1323
(rc 127 each), every one a FAIL followed within a minute by a PASS of the same sha from the same run.

Nothing was measured, so no statement about the issue exists: on rc 126/127 `oc-smoke` now writes
**no verdict row at all** and exits **3** (the already-documented precondition code, no new rc),
before the append — so no done row is stamped and the issue is never closed. rc 2 is ambiguous
ALONE and is deliberately NOT swept in: `bash -c` returns 2 both for a shell PARSE failure and for
the wrapped command's own rc 2 (`grep` exits 2 on a bad regex, 1 on no-match), and laundering a real
rc-2 failure into "never ran" would be a FALSE GREEN — strictly worse than the bug it fixes. rc 2 is
disambiguated by `bash -n -c` on the same text. The predicate is NUMERIC ONLY, no text arm: a probe
that RAN and exited 1 while printing `Permission denied` is a genuine failing assertion and must not
be laundered. **A pipeline does not fix this, it hides it** — a pipeline reports its LAST stage's
status, so a false PASS would leave no trace for a reader to adjudicate. Selftest 54 → 62.

### #463 — `--probe` had no wall-clock bound

`PROBE_OUT="$(bash -c "$PROBE_CMD" 2>&1)"` ran until the probe returned, so a probe that never
returned (a `sleep`, a `read` on a tty, a hung `docker run`, a `tail -f`) hung oc-smoke FOREVER with
no rc, no diagnostic and no row — the last line printed being the probe command itself, which reads
like progress rather than the point of failure. The probe now runs under
`timeout --kill-after=5 --signal=TERM <bound>`, bound = `--probe-timeout` / `OC_SMOKE_PROBE_TIMEOUT`,
DEFAULT 120 (the bound the battery already imposes), `0` = unbounded as the explicit opt-out.

**Classification is ELAPSED-VS-BOUND, not rc, and that is the whole design:** measured on GNU
coreutils 9.4, `timeout` returns rc 124 for a probe that sleeps past the bound, rc 137 for one that
IGNORES TERM, and rc 124 at 0 s for a probe that runs `exit 124` ITSELF — the same rc for two
opposite meanings. So the bound is said to have fired only when `elapsed >= bound` AND rc is in
`124|137`; a probe exiting 124 on its own inside the bound is a REAL failing assertion and falls
through to the generic branch unchanged. Widening this to "any rc 124" would launder a genuine
failure into "unmeasured" — #462's error class in the opposite direction. On the bound firing: no
row, rc 3, and a diagnostic naming bound, elapsed, the process-group kill, the clipped probe text
and the remedies. Known collision, stated not hidden: with integer-second elapsed a probe exiting
124 in the exact second the bound fires reads as "timed out"; that probe is being killed that second
anyway, and the comparison errs toward UNMEASURED rather than toward a false claim. Selftest 62 → 68
including the DISCRIMINATOR positive control (`exit 124` with a 60 s bound must still FAIL with a row).

### #464 — a usage path paid for a ~9.7 MB mirror it provably could not use

`oc_snap_guard` protects a running tool from the in-place rewrite hazard (fork #167) by re-execing it
from an immutable copy of `tools/`. The guard was called immediately under the shebang, so
`oc-gate --help`, or any unknown argument, mirrored the whole tree before discovering there was no
work to do. The guard call is now DEFERRED past argument parsing across **9 carriers / 21 call
sites**: `--help` and unknown-arg pay **zero** mirrors (was 1 and 2), real runs still pay exactly 1.
The lib is still sourced near the top — it is DEFINITIONS ONLY, zero top-level statements, so
sourcing costs nothing — and the guard reads the ORIGINAL argv captured into `_OC_ARGV` before any
parse site drains `"$@"`. The lib header previously prescribed the retired one-liner
(`. oc-snap.sh; oc_snap_guard "$0" "$@"` under the shebang); it now documents the source-early,
capture-argue, call-at-execution idiom, because the old form teaches exactly the trap this fixes.

### #465 — `oc-fanout` woke a lane for the publish leg's own bump

The publish leg's `fork-cycle` bump reached the fan-out as a contributing commit, so the lane that
owns the cycle was woken to smoke-test a version line nobody had asked it to test. The predicate now
lives ONCE in the new `tools/lib/oc-cycle.sh` and three copies that had drifted in `oc-fanout`,
`oc-ship` and `oc-ship-discover` are collapsed onto it — one definition, one behaviour, no third
copy to go stale.

### Reference

`tools/docs/RC-CONTRACT.md` carries both new rc-3 causes on the `oc-smoke` row (#462 and #463
sub-rows); the rc surface is documented per tool, never as a shared enumeration, so a new cause is
added to the row of the tool that emits it.

**Bundled in this version, this lane's own acts.** `1bd1750ef` — `chore(battery): receipt — 1268
passed, 0 failed, 6 skipped @ 1c8345002`, the receipt this version publishes on, and `44dc51c2b` —
this version's own bump commit. Neither carries a ship date of its own; the entry above is the only
place it exists.

### Correction — the 1272-vs-1268 gap is SLOW-tier SELECTION, not receipt staleness

This entry first recorded the count gap between the TOOLSMITH worktree battery (1272) and this
lane's main-checkout battery (1268) as staleness. **That cause is wrong, and there were two.** The
staleness was real and was a genuine trigger — `battery-last.json` is per-worktree, so the main
checkout graded `3672bc27f` while fifteen `tools/` paths sat above it — but it does not explain the
delta. TOOLSMITH measured the mechanism; reproduced here on one commit, one checkout, `--collect-only`
(writes no receipt): `b86aeceb3` collects **61/70 (9 deselected)** with no `OC_GATE_BASE`, and
**65/70 (5 deselected)** with `OC_GATE_BASE=8ebef0880`. Delta 4, same tree.

**The mechanism.** `tools/tests/pytest/tools/test_tool_wrappers.py` computes the conditional SLOW
tier AT IMPORT — `_GATE_TOUCHED = _touched_paths(cf.REPO_ROOT)` (the #437 fallback returns EMPTY on
an empty touched set), then `SLOW_AWOKEN = _woken_slow_tools(...)`, then `marks=_leg_marks(tool,
SLOW_AWOKEN)`. `pytest.ini`'s `-m "not slow"` therefore deselects at COLLECTION, and `_touched_paths`
diffs from `merge-base origin/main HEAD` or `$OC_GATE_BASE`. So the executed count is a function of
three inputs — the tree, the gate base, and `OC_GATE_ALL_SLOW` — and **only the first is in the
receipt**. The four legs that appear or vanish are `test_tool_selftest[oc-ship]`, `[oc-swap]`,
`[oc-fanout]`, `[oc-gate]`.

The two runs sit either side of `1c8345002` reaching `origin/main`: the worktree run started 11:14Z
and based on `8ebef0880`, whose diff touches those four closure members, so the SLOW legs woke and
ran (which is also why it took 24.7 min against 3.7). The main run started 11:42Z with base == HEAD,
empty diff, the same four deselected.

**Receipt-quality defect, filed as factory #467 (TOOLSMITH's fix):** a receipt whose headline number
cannot be re-derived from its own `head_sha` is not a receipt of the tree it claims. `FIELDS` carries
neither `gate_base` nor `slow_awoken` (nor the deselected delta), so two agents grading the same
commit legitimately disagree by 4 and neither number is wrong. The fix persists those fields plus
their population in `build()` and `test_receipt_parity`. One related gap, stated as scope rather than
defect: `selection_problem()` (#214) returns empty for BOTH runs — each carries the gate's own `-m` —
so the scoped-receipt refusal is blind to a count that moves on an axis it does not cover.

**One refusal code corrected too.** `UNPUBLISHED-TOOLS` is `oc-ledger check-version`'s **rc 1** cause
(factory #452, "a `tools/` path on HEAD is absent from the tag that shipped"). It is NOT the battery
gate's refusal, which is **rc 5**. #437's tier works as designed and no closure decision was affected:
`oc-issue-close` reads verdict / fail_rows / head_sha, never `pass` against a floor.

## v0.4.455 — the AGENTS.md roster splits: lint keeps every brain, the digest keeps ours

`tools/lib/oc-law-corpus.sh` published ONE roster of AGENTS.md files read by TWO consumers that
want different populations, so a foreign agent editing its own brain moved this skill's version
digest and minted a release naming no law change here. That is the v0.4.403 shape one layer up.

### The measurement that decided it

Three members, and two of them are not this skill's files. `~/.opencrabs/AGENTS.md` — 16,947 B,
edited four times in the fortnight before the ruling. `profiles/family/AGENTS.md` — 34,097 B, owned
by another agent. `profiles/ops/AGENTS.md` — 9,223 B, ours. The version act was answering to edits
in a file this skill neither owns nor governs.

### The split — one resolver, two lists

`_oc_law_agents_paths()` takes `home` (prepend the root file) followed by profile names, so the
shared prefix is expressed once. Above it, two declarations:

- `OC_LAW_AGENTS_PROFILES=(ops family)` — the **lint** population.
- `OC_LAW_AGENTS_DIGEST_PROFILES=(ops)` — the **digest** population.

`oc_law_agents_files()` resolves the first (home + both profiles, 3 paths); `oc_law_agents_digest_files()`
resolves the second (1 path). Enrolling a profile in lint and in the digest are now two separate
edits, and the header says so instead of leaving the coupling implicit — the whole failure was a
coupling nobody had written down.

### What deliberately did NOT change

`oc-lint-laws --corpus` keeps the full population. The 32 KiB size cap and the citation sweep must
catch an oversize or a stale citation wherever a brain lives, so its behaviour is byte-identical and
only its ~1617 comment changed (it read "the ONE list both rosters read", which this ruling made
false). `README.md` narrowed its version-act paragraph to the honest set: home and family are
lint-corpus members and no longer move the version stamp.

### The mutation proof, and the count that had already rotted

The selftest arm asserting the removed behaviour was **inverted, not deleted**:
`law-digest-ignores-home-AGENTS-md` requires an edit to the home file to leave the digest
byte-identical, and `law-digest-ignores-other-profile-AGENTS-md` adds the family member. The
surviving positive arm is controlled against the OTHER member's digest so a stale value cannot pass
it. Pointing `law_digest()` back at the lint list reddens exactly those two arms (1132/0 → 1132/2);
restored, **1134/0**.

`law-digest-enrols-a-rostered-profile` asserted a member COUNT, `"3"`, and reddened the moment the
family fixture landed (PASS=1133 FAIL=1) for a change that was correct. It is now a name test
(`grep -q "/profiles/scratch/AGENTS\.md$"`). A count is a coordinate that rots, and this one had
already rotted once.

### Process note — #302 refused the first attempt, correctly

The first bump fused this code with its own version line in one commit. `oc-ledger sync`'s #302
containment gate walks `receipt.head_sha..HEAD` and refuses any commit landing non-exempt paths
above the graded tree, so it refused: the pass count would have certified 1267 green over a tree
that never contained this code. The prescribed repair — code commit, battery at that HEAD, then
exempt receipt and bump commits — is the shape this release ships in, and the gate's own error text
named it. Two earlier battery runs also died to an ops-daemon restart that SIGTERM'd their process
group; the third ran in a `systemd-run` transient scope, outside that cgroup.

Battery: **1267 passed, 0 failed, 6 skipped** @ `3672bc27f`, `tree_dirty: false`.

### Commits this bump bundles (C8)

The range also carries two other lanes' landings that published no bump of their own, so their
ship date exists only here:

- `607a23f75` · `380776c43` — fix(oc-smoke): a `--probe` that never ran is rc 3 with no verdict row
  (#462). The row is the record; a probe that never executed must not leave one behind.
- `f56af6ec8` — fix(docs): #462's blast radius is 5 rows, not 6 — the count had no classifier
  behind it, which is the same defect the row was about.
- `445757477` · `2e8570b6c` — fix(oc-smoke)/docs(rc-contract): `--probe` gets a wall-clock bound, so a
  hung probe is rc 3 with no row (#463).
- `a94773ca4` — feat(tools): `oc-skill` rule 7, a 200-char description budget (soft, ERROR under
  `--strict`). 25 of 35 live descriptions exceeded 200 and the coverage curve flattens exactly there.
- `3672bc27f` — the roster split this entry documents.
- `85b5eb0a8` — the battery receipt.
- `279909852` — this bump.

## v0.4.454 — a sub-agent's worktree is cut from the parent SESSION's cwd

Owner report: *the editor lanes fail to produce worktrees on subagent spawn because of their
incorrect cwd.* True, and the cause is narrower than "cwd" — no repository lookup exists anywhere in
the path, so the check fails on the SESSION regardless of which repo the lane believes it is in.

### The chain, measured at the bytes
`worktree::create(&context.working_dir(), agent_id)` — `src/brain/tools/subagent_host/spawn.rs:386`
→ `is_git_repo(parent_dir)` — `src/brain/tools/subagent/worktree.rs:141` → **not a work tree ⇒
`None` ⇒ the child silently shares the parent's directory.** A lane rooted at `~` or `/` gets no
tree and no error, however many repositories sit under `/root`.

### Why it hid
`working_directory` is **not a config key** — `src/config/startup_checks.rs` refuses it by name and
serde drops it silently — so `None` means the session never set one and the launch cwd (`/`, not a
work tree) applies. The counter-fact that made it look like a default: an explicit
`set_working_directory` **does** stick (`sessions.working_directory` is non-null from then on), so a
path sitting in a lane's prompt reads as the box default when it was a one-time edit.

### Measured live (2026-12-31)
- **1** detached tree in `~/.opencrabs/profiles/ops/worktrees/` for **11** children spawned that day.
- `grep 'sub-agent worktree:'` on the day's log: one created, **zero** `git refused` — the non-repo
  signature, not a git failure. With a non-repo parent `git worktree add` is never attempted, so no
  stderr can reach the log.
- Lane cwds in the same window: `/root` and `/tmp`; `git rev-parse` on `/tmp` is rc 128.

### What landed
The fact in `SKILL.md §Shared environment facts` — **always-loaded, so a cold session cannot miss
it** — carrying the remedy: root the lane in a repository before spawning
(`set_working_directory` absolute, or `/cd <path>`), and the tree lands at
`~/.opencrabs/profiles/ops/worktrees/<agent-id>` on branch `subagent/<agent-id>`.

`environment.md` is deliberately left **byte-identical**. It was already 87 B over the 32 KiB cap
(32,855 B) before this change, and a new section there would have paid fresh debt on a file that
cannot take it; the fact belongs in the router anyway, which every role loads and this file is
reached from on demand.

### Related
- [opencrabs#1333](https://github.com/leshchenko1979/opencrabs/issues/1333) — `receipt_line` renders
  **one** sentence for five distinct causes (including "git binary missing"), so the transcript could
  never have told the owner which one he hit. Open, editor territory.
- No battery re-run is owed: this bump touches no `tools/**`, and `oc-ledger`'s own selftest arm (e)
  pins that a docs-only commit above the receipt stays green.

This bump's own commits: `65139120e` (the law) · `da4e212f2` (bump).

## v0.4.453 — the brain scrub lands, and #460's tool drop is published with it

Two unrelated causes in one bump, both named so the next reader can tell them apart.

**`check-version` reported both at once, and the split matters.** `UNPUBLISHED-TOOLS` named 23
tool paths from #460's merge (`449d37285`) — a landing that shipped no bump of its own. The
`law_digest` DRIFT was *not* from those commits: it came from `profiles/ops/AGENTS.md`, a roster
member read straight off disk, which this session edited under owner approval. One is a code
landing nobody published; the other is law edited outside every repo (factory #406). Same red,
two different failures, and only one of them is a discipline problem.

### Owner-approved brain scrub (BS-4, BS-9, BS-10/12)

Approval was for three shrinks; execution found that two of the prescribed destinations did not
hold what the findings assumed, so each was routed by KIND instead of by the report's suggestion.

- **BS-4a — the artifact rule moved to `AGENTS.md` rule 16.** It read: a peer's claim to have
  disarmed a surface is a claim about an artifact. Rewritten around the part that actually bites:
  the check covers the **POPULATION**, not one copy — "copied and verified" is a claim about the
  file you looked at, never the seventeen you did not. `MEMORY.md` keeps the incident and a
  pointer. It was inert there: `MEMORY.md` is reached only by a search whose terms you must
  already know.
- **BS-4b — the foreign-clone commit rule moved to `CODE.md`.** A commit convention is code
  discipline, not workspace process. Rewritten around the deciding fact: **ownership, not
  locality** — a repo of ours under `/root` keeps the factory conventions, a clone of someone
  else's upstream does not.
- **BS-9 — `SECURITY.md`'s stale tail.** It said changes "should be logged in memory"; that
  memory no longer exists. Now points at `SECURITY-EXPOSURES.md`, which is where a record goes.
- **BS-10/12 — `TELEGRAM.md §Mermaid` cut 2,305 B to 964 B.** The six syntax bullets and the
  styling law are now single-homed at `editor.md §Diagrams` and `USER.md §Diagrams`, and the
  section points instead of restating. **Two facts were kept because their canonical home does
  not exist yet:** the label lexer limits are channel-capability facts pending in the binary as
  opencrabs#1321, and the no-Kroki rule is an owner order with no other copy. A pointer to a
  home that does not exist is a deletion, so those stayed.
- **`USER.md` absorbed the owner's diagram styling orders** (numbered nodes, styling carries
  meaning) rather than losing them with `TELEGRAM.md`'s block.

### #460 — the vendored questions CLI is dropped (`449d37285`)

`8d2f0066c` removes the vendored CLI and renderer from this factory; `7fd2155c7` retires its
`RC-CONTRACT.md` row rather than leaving it as a register row pointing at nothing; `cf6317245`
and `e580b8d23` repoint INSTALL/ARCHITECTURE and the remaining references at the meta-factory;
`26bb38f98` moves the #271 leak guard with them. `af9e48ff0` fixes the discovery this exposed:
an **empty** vendor list is a declaration, not a bad manifest.

### The lesson worth carrying

Three of this scrub's four deviations were the finding mis-stating its own destination:
`USER.md §Diagrams` held owner *preferences*, not syntax rules; `AGENTS.md` had no
"positive control" bullet to sit beside; `TOOLS.md` had no `oc-commit` section for BS-4b. The
scan that produced them read a file's **presence**, and a presence check cannot tell you what
kind of content a file holds. Verify the KIND before moving a law into it.

## v0.4.452 — #461 lands, and a collection defect gets a rule

Publishes three tool paths that `v0.4.451` did not contain — `check-version` named them as
`UNPUBLISHED-TOOLS` on its own, with no law drift to mask the report (#452 working as designed).

- `89b3fb5f3` — `oc-health`'s header no longer restates a class count; it names `ALL_CLASSES`,
  the declared roster. The prose said "8-class" and the roster has held **9** since `probe_homes`
  landed. `RC-CONTRACT.md`'s two rotted `oc-health:NNNN` citations were replaced by named
  targets, not re-pinned — the numeral is the part that rots.
- `4b0e3439d` — a battery BLOCKER nobody owned: `test_ship_watch_unarmed_ration.py` built its
  parametrize ids from `int(time.time())`, and `pytest-xdist` collects per worker, so two workers
  a second apart derived different ids and the whole battery aborted at collection with
  `Different tests were collected between gw0 and gw2`. Serial runs never see it.
- `4879e78c9` — battery receipt at `4b0e3439d`, 1263 passed / 0 failed / 6 skipped.

**New rule in `SKILL.md` §Test ontology:** a parametrize id must not read a live clock, a pid or
any per-process value. Recorded with the half that is easy to get wrong — a MODULE-LEVEL CONSTANT
does not fix it (each worker imports the module itself; measured: three processes, three ids), so
the ids must be literals while the bodies keep the live clock.

**Bundled (other lanes' work, shipped in this bump):** `b17b290bc` names the bump's own commit in
the v0.4.451 entry (C8).

**Ruling recorded, not tracked:** the same batch's first full run reddened
`test_swap.py::test_features_addition_is_not_refused` at load average 8.55. That test is a bare
`rc == 0` on an ADDITION (#108: additions are never refused) with no retry seam, and the harness
shrinks `OC_LEDGER_LOCK_WAIT` to 1 s, so a contended swap refuses before the feature logic is
reached. Not a regression and not a `LOAD_SENSITIVE` candidate — that set is tool names for
`--selftest` retry, a different mechanism. No issue filed: nothing acts on a row for a flake.

## v0.4.451 — cycle c35: the batch (11 lenses + 5 Duty-4 lanes, 21 findings)

Cycle `20261231-c35` over `v0.4.443..v0.4.450` (30 commits, 29 files, +2205/-135).
Brief committed BEFORE dispatch; `check-cycle` OK (11 persisted, 0 waived, 0 unreceipted).

**21 findings adjudicated, 13 accepted, 5 refuted, 3 routed.** The refutation rate held at
roughly one in three, and every refuted one was a lane that could not run the tool reading
structure and labelling it.

**Three of the accepted were defects I authored:**
- `editor.md` said `oc-skill validate` "enumerates nothing". It names every skill it reports on
  (`WARN <root>/<skill>`). A false absence inside the bullet written to prevent false absences.
- v0.4.444 renamed `Item 2`'s heading (`Design gate` → `Design approval`) while landing a
  promise that "every heading is carried unchanged". The rename was right; the promise was the lie.
- The post-compaction reload anchor named the file it sat inside, and `fleet-directives.md:5`
  denied a rename that `:37` documented — a contradiction my own fix created.

**The systemic finding is hand-maintained coordinates in prose.** Three classes, one root: a
`file:FUNCTION:LINE` numeral, a prose class census (8 vs `ALL_CLASSES` 9), and a heading-set
claim. All three restate a fact the system already knows, and **no gate reads any of them**:
`oc-lint-laws` resolves `§` headings only, `doc-lint literal` validates a path's existence and
not an offset inside it. `shipper.md`'s `oc-ship` numeral has now held three different wrong
values in two days. The v0.4.446 rule ("cite the function beside the line") did NOT work — the
function name stayed correct while the numeral rotted beside it. Standing rule now: name the
target, omit the numeral.

**Duty 4 — 5 of 5 lanes answered, 14 proposals, three defects found by running the verb itself:**
- **W8 pager guard** — no pager on a non-interactive stream: it blocks, not fails, so the command
  looks alive. A bare `git log` held a landing chain 13 minutes; **0 of 84** `oc-*` tools guarded it.
- **Three ways an absence control gets defeated** — a correctly-instrumented zero is still
  unproven; the control must run through the SAME instrument as the zero; and a fixture must
  reproduce the real failure **rc included** (`oc-smoke`'s fake `gh` returns rc 0 for a missing
  issue, making the ABSENT branch unreachable in production while arm 14 passes).
- **A linter must render-check, not byte-check** — two measured false-reds, three checks still raw.
- **A guard must be able to say why it cannot pass** — `oc-issue-close` guard 7 is unsatisfiable
  for a shared-tier fix and its prescribed `--depth` remedy cannot reach another repo.
- `oc-poll intake` documents `<cycle>` but resolves a PATH, and exits **rc 0** while doing it.
- `delta` **subtracts lanes from files**: `targeted=5 filed=0 answered=5 delta=5` — every lane
  answered and the verb reported five gone missing.

**Routed, not written here:** `oc-issue-close` rc 7's remedy text · `law-digest` persists no
per-file sha, so the ledger cannot answer "which law file moved?" · the `oc-smoke` fake `gh` rc.

**Also recorded — an HQ self-finding against my own c34 close:** that manifest dispositioned
**8 of 37** returned findings (`grep -c 'I-'` → 0 against a control of 4), and its own heading
claimed 12 accepted while 8 distinct ids appeared. Root cause: `check-cycle` counts REPORTS,
never FINDINGS, so a cycle passes its gate with every report present and every finding unread.

Landed in this batch: `f4da85a99` · `02fb09899` · `963695fa0` · `f73d14355` (lens + Duty-4 law), then this entry's own commit `ef43dbe8d`.

## v0.4.450 — the opt-in note is not silent, and not always printed

v0.4.449 described `doc-lint`'s `literal` opt-in as making a default run *silent* on dead path literals. Measured at the bytes, that word was wrong in **both** directions, so the clause is now the measured shape:

| Probe | Result |
|---|---|
| clean default run, one dead literal | `0 findings`, rc 0, **stderr note printed** |
| default run already carrying a `pointers` finding | rc 1, **no note at all** |

So the trap is real — a default rc 0 still says nothing about literals — but the tool discloses it on a clean verdict only, and never beside another check's finding. `review-lenses.md` item (c) now says exactly that (`3eda2c99d`).

The failure this records is not a stale flag: it is that a one-word characterisation of tool behaviour went into law **without a probe of the edge case**. The clean-verdict probe passed and the both-checks probe was never run, so a claim that was 50% true shipped as if it were whole. Any statement about what a tool prints, returns or suppresses is a measurement, and its edges are the part worth measuring.

Battery: 1266 passed, 0 failed at `565af1754`; every commit above that tree is `.md` or the receipt, so the §302 containment arm exempts them.


## v0.4.449 — item (c) stops naming half a sweep

The churn-drift path sweep said *"TWO disjoint halves, and no single call covers both"* and then named only the `pointers` command. That was accurate when written: `doc-lint`'s `literal` check did not exist. It exists now ([factory #459](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/459)), so a lane reading item (c) was told the sweep cannot be run as a call — the false-absence shape the item itself exists to catch.

- `review-lenses.md` item (c) now names **two** calls that both must run: `pointers` (dangling markdown links only, so its rc 0 says nothing about literals) and `literal --fail-on warn` (opt-in, and it warns — a default run is silent on it). A finding is either a dead reference (fix the doc) or a dated citation of a closed issue's surface (allowlist it — rewriting falsifies the record), never bulk-fixed. The copyable invocation and every WHY sit in `TOOLS.md` §The literal path sweep; the item points there rather than duplicating a command that would drift (`cd24c808b`).
- Same edit set carries doc-lint's own `mask_code` fix: `check_pointers` scanned raw text, so the law text *describing* the check at `review-lenses.md:39` matched its own `](x.md)` regex and reddened a correct document. Fenced blocks and inline code spans are now masked (whole line blanked, line numbers stay true); control still reds a real dangling link alone.

Battery: 1266 passed, 0 failed at `565af1754`; every commit above that tree is `.md` or the receipt, so the §302 containment arm exempts them.


## v0.4.448 — the gate that names an unpublishable tools landing catches one: its own

Four tool fixes and one law line reached `main` with no bump, and [factory #452](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/452) — the gate that landed inside the same batch — is what named them. The recursion is the finding: until this cycle `check-version` read `ok` while tool code shipped unpublished, because `LAW_FILES` digests law `.md` and never one tool script.

- `oc-ledger check-version` prints `UNPUBLISHED-TOOLS` with the offending paths when a version's named tree does not carry tool files that sit on HEAD, beside the existing `MISMATCH` digest arm ([factory #452](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/452), `d42520060`).
- `oc-ship` refuses an editor's ship-chain arm **at arm time** and names the hand-back, instead of letting the chain succeed and leaving a completion notify indistinguishable from the shipper's own ([factory #457](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/457), `565af1754`).
- `oc-ship`'s unarmed-delta ration is keyed to the tip it rationed and cleared on a verified swap, so re-running the same tip no longer consumes a second ration (`c582d270b`, [factory #450](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/450)).
- `oc-opt-refresh` splits `OPT-DEPLOYED` from `OPT-ALREADY` by first token and sizes `bin_sha=<64>` against `source_sha=<40>` by width (`e10af2e64`, [factory #438](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/438)).
- `toolsmith.md:126` cites `tools/lib/oc-log.sh` — the helper's actual home, and the path its own next sentence already implies — rather than the bare `lib/oc-log.sh` (`b457c4901`).
- `tools/docs/RC-CONTRACT.md` rows synced for `oc-ship-watch`'s ration and `oc-ship`'s rc-3, and for `oc-opt-refresh` and `oc-ledger`'s new arm (`3ec9ae458`, `1e7c3b1ce`).

Battery: **1266 passed, 0 failed** at `565af1754`, receipt `83e4f473f`; every commit above the graded tree is documentation or the receipt itself, so the #302 containment leg holds without a re-run.

Worth recording, because the cause is easy to misread: the `MISMATCH` did **not** come from the two `RC-CONTRACT` commits — `tools/docs/` sits deliberately outside `LAW_FILES` (`oc-ledger:2453-2524`). It came from the one-line `toolsmith.md` edit, because `toolsmith.md` **is** a `LAW_FILE` (`oc-ledger:2530`). A path correction in role markdown moved the law digest; a register sync under `tools/docs/` did not.

Commit roster: `c582d270b` · `e10af2e64` · `b457c4901` · `d42520060` · `565af1754` · `83e4f473f` (receipt) · `8511c4cc2` (merge) · `3ec9ae458` · `1e7c3b1ce` · `82e1ba629` (the v0.4.447 entry's own C8 fix, landed after that tag).

## v0.4.447 — the post-migration sweep names both halves, and the tool that cannot see one of them

Factory [#456](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/456) proposed replacing Reviewer A's hand-grepped churn-drift item (c) with a `doc-lint` call. The tool is real and the `--cap 32768` half is correct (its default is 40000, `doc-lint:391`). The substitution is not: item (c)'s target is a **bare path literal in prose**, and `check_pointers` regexes markdown link syntax only (`re.finditer(r"\]\(([^)#]+\.md)\)")`, `doc-lint:156`). Probe: one dangling link beside two stale literals returned **the link alone** — and on the live corpus the call returns 0 findings / rc 0, a clean verdict that asserts nothing about what the sweep exists to find.

- `review-lenses.md` §A item (c) — splits into TWO disjoint halves and says no single call covers both: `doc-lint --check pointers --cap 32768 --exclude reviews/,tools/reports/,archive` for dangling links, the literal sweep for paths. Its rc 0 never counts as the sweep having run.
- Same block — `--exclude` is a **substring** test (`doc-lint:68`), so a `reviews/*` glob silently excludes nothing; measured with the oversize findings still reporting.
- Filed [factory #459](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/459) for the tool gap (a `literal` check, or a no-op guard on a glob-shaped exclude), rather than papering over it in law.

This bump's own commits: `4c4e931e0` (the doc edit) and `5742670c3` (the bump).

Bundled, not this lane's: `a9a14e39f` — factory [#455](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/455) (`oc-swap` detach gets its own process group, keeping the scope) — and `dcf6243b4`, its battery receipt (1242 passed, 0 failed).

## v0.4.446 — shipper.md stops teaching the retired `--scope` detach

Factory [#454](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/454). `oc-ship`'s dedup default is no longer `systemd-run --user --scope --collect`; it is a transient systemd **service**. The law said otherwise, and the old text was the DANGEROUS reading: a `--scope` lives in the launcher's cgroup and is collected with it, so the chain is SIGKILLed at the launcher's own deadline (measured field case `CHAIN-c39e1223-20261230T145712Z`, SIGTERMed at 118 s with its marker absent).

- `shipper.md:117` — the parenthetical default now names the service, the reason, and #454. `shipchain_ensure_detached` is re-derived at THIS tree: **`oc-ship:2473`**, not the `:2470` this doc carried for a day nor the `:2273` it carried for a year. The `#454` arm inserted lines above the function, which is exactly why the citation names the FUNCTION beside the number.
- `shipper.md:119` — the `rc=143` note said a chain dies *"even inside its own user scope"*; the service default makes that false. It is a scope **of the launcher's** that kills it.
- No law edit is owed for #455: `oc-swap`'s detach is described in **no** law `.md` (`shipper.md:63` mentions the verb only to forbid invoking it directly; the `OC_SWAP_*` hits are trunk-gate timeouts, a different mechanism).

This bump's own commits: `766bfede5` (the doc edit, so C8 can name it) and `14afbf333` (the bump).

Bundled, not this lane's: `577b7dbff` — the #454 battery receipt (1240 passed, 0 failed) — and
`2f83b975e`, factory [#458](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/458)
(`oc-swap` joins `LOAD_SENSITIVE`, the costliest leg had no retry), which landed on `main` without a
bump. That is the THIRD unpublishable tool landing today after #446/#448 and #449/#451: tool code is
in no digested population, so nothing reddens until a law edit happens to ride the same bump
(factory [#452](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/452)).

## v0.4.445 — c34 Duty-4 half: six worker findings c33 polled and never triaged

Cycle `20261230-c34`. c33 polled three worker lanes, collected two proposal files, and its triage table covered **67 Duty-6 findings only** — the word `proposal` appears zero times in its close manifest (positive control armed). Eight evidenced P1 items came out of those files and ride here; two are routed, not written.

1. **`opencrabs eval skills` is a SCORECARD, not a lister** (`editor.md` §Box law, `reference-tools.md` row). It prints `C1@k` / `C2` / `C3` / `C4` plus an index count and names **no skill**, so grepping it for a skill name is a false absence — three such assertions were filed at rc 0. Presence goes to the tier directories or `session_seen_skills`. `oc-skill validate` is no better: it validates frontmatter and enumerates nothing.
2. **`rustfmt` / `oc-fmt` exit 0 proves PARSE, never name resolution** (`editor.md` §Red-run triage). A lane shipped a commit containing `E0428` reading formatter success as a build check. A diff that adds or removes an item is unproven until a gate run stays green on it.
3. **`jobs[].started_at` is `null` on a job that HAS started.** QUEUED and IN-PROGRESS both report null; liveness is `status` with `steps[]`, and a null `conclusion` is absence, never a negative verdict.
4. **A watcher keys on the tracing SOURCE PREFIX, never message text.** The watched log carries the lane's own command echoes — `grep -c '<phrase>'` counted 9 "fires" where 4 happened. **Placed in `editor.md` §Red-run triage, not `editor-smoke.md` §L2 where it belongs:** that file sat **3 bytes** under the 32 KiB cap (32765/32768) and adding the rule minted a fresh FILE-OVERSIZE finding. The first placement was reverted rather than left as a lint regression.
5. **An rc-3 `FIX:` line names the DEFECT, not the lane that may repair it** (`reference-ship-traps.md`) — an editor clears what it can and hands the sha back; it never answers an rc-3 wake by running `oc-ship --from-main`.
6. **CRASH-ARTIFACT class** in `reference-glossary.md` §GENERATED-IGNORED: `core`, `core.<pid>`, `*.core`, `vgcore.*` — delete on sight, never commit; a dirty-checkout rc 3 with no lane edit behind it means check for a core first.

**Not landed, on purpose.** D4-2 needs `oc-skill list --tiers`, which does not exist. D4-8 is the significant one: an editor ran `oc-ship --from-main` after an rc-3 wake — the precise `§Phase 5` violation — and **nothing flagged it**; the chain succeeded, so its completion notify is indistinguishable from a legitimate shipper chain. That is a mechanisation hole, not a text defect: it needs `oc-ship` to check the actor's role against the verb. Routed to TOOLSMITH.

Lint: 11 findings before and after — no new ones. The three `§L2`-style citation tokens this batch first introduced were caught and removed in the same pass.

## v0.4.444 — c34 Duty-4/6 batch: two false-absence claims in `hq.md`, my own move's byte-identity promise, and the reload anchor that pointed at itself

Cycle `20261230-c34`, subject `f20d98f88`, delta `v0.4.435..f20d98f88`. Eleven lenses returned ~40 findings; twelve survived adjudication at the bytes and land here, five were refuted and dropped. EXCEPTION 3: one batch, no design gate, no owner approval.

1. **`hq.md` carried two false-absence claims, and both told a lane NOT to do something that already worked.** The 2026-11-19 "tool half" paragraph said `grep -cniE 'proposal|channel|declared' tools/state/oc-review-persist` returns **0**; it returns **77**, and the carrier it denied exists at `:274` / `:385` with three selftest arms (`:1157`, `:1164`, `:1169`). Delivered, it read as *declaring a manual duty to hand-run a refusal the tool already enforces* — load paid for nothing. Same class one bullet down: "the FILE channel's delivery receipt has no writer the law names" is half true (`oc-poll` only reads) and the conclusion false — `oc-notify-fanout` law 8 writes `run/wave-<id>.sent` at `:1272`/`:1733` with the dedupe read at `:1624`. Both corrected to name the carrier.
2. **My own v0.4.439 move promised byte-identity it did not deliver, at three sites.** `fleet-directives.md:5`/`:37` and `editor.md:58` asserted every heading AND the wording were byte-identical to the retired companion. Headings were; Items 2 and 3 were rewritten to cite `editor.md §Diagrams` instead of restating the rendering law. That is the right edit and the wrong promise: **a byte-identity claim is an audit exemption — a reader who trusts it will not compare.** All three now say headings carried unchanged, wording preserved except where a moved item cites a section that itself moved.
3. **The post-compaction reload anchor pointed at the file it was inside.** `reference-fleet-reload.md` named *its own section* as the always-loaded anchor — a compacted lane had to already hold the file to find the file — and no always-injected surface named it at all (`SKILL.md` `reload` → 0 hits, against a live control). The SKILL.md bullet that carried it was deleted in the v0.4.433 trim. Restored as a bullet under `SKILL.md §Hard rules`, which every role loads; the anchor now names that bullet.
4. **Role carve-outs landed only in a file the carved-out role never opens.** The gate moved whole into `editor.md`, but `toolsmith.md` / `triage.md` / `hq.md` load only their own file plus the `[LANE]` companions — so a toolsmith holding EXCEPTION 1 autonomy would have stopped and waited for an approval it already had. One pointer line each: `§EXCEPTION 1` / `§EXCEPTION 2` / `§EXCEPTION 3`.
5. **`Item 4` was never minted, and my pointer advertised "Items 1-7".** A-2/D-1/H-1 converged here: the gate runs Item 1, 2, 3, 5, 6, 7, the unnumbered `Issue references in commits` section sits in Item 4's slot, and `Item 4` appears in no commit of the file's history (positive control: `Item 5` returns two). The pointer and CHANGELOG now read "Items 1-3 and 5-7 (Item 4 was never minted)" and the slot carries a warning saying so.
6. **`Item 2`'s heading repeated the wrapper's title ten lines above it**, so `§Design gate` resolved ambiguously against `§Item 2`. Item 2's heading renamed to "Design approval" — the item text and the owner-order date are untouched.
7. **Brain files (outside this repo, owner-approved under the c33 scrub carry-over):** `TOOLS.md`'s Mermaid paragraph — the fourth home of a rule whose single home is `USER.md §Diagrams` — reduced to a pointer (BS-10). `BOOT.md:102`'s `(not /srv/rs/opencrabs)` template residue removed (BS-11): it defended against a path the reader has no reason to hold, in a file the same scrub had shortened.

**Refuted and NOT landed, because a reviewer without a shell reads structure and labels it:** C-2 claimed the `.bak` exclusion is written `*.bak.md` (`bak\.md` → 0 hits; the guard at `oc-lint-laws:1832` is `*.bak|*.bak-*`); J-2 claimed the prescribed census glob `reference-fleet-*.md` silently reads `.bak` ghosts (it matches **0** of 7 such files — the `.bak` names carry a timestamp suffix); H-1/H-2 claimed the Item 2 heading sits above the SCOPE split (its body is at `:65-74`); F-1 claimed `verify-schema` is absent from RC-CONTRACT (it is documented at length; only rc `1` is missing from the rc-code column). Two of four headline claims collapsing on contact with bytes is the rate to expect from lanes that cannot run the tool.

**Verified clean, not filed, by the reviewers:** `environment.md`'s `oc-land IS BINARY-ONLY` bullet against the 2026-12-30 ruling; `fleet-directives.md:13`'s `[LANE]` census wording; the pointer file's twelve moved headings all resolving.

## v0.4.443 — `shipper.md` cited a line number into `tools/`, and the code it described was still the OLD one

Toolsmith lane 2fae1230 sent a hunk for `shipper.md:117` after a child lane wrote skill text it does not own (single-writer law) and the hunk was stripped from `f5d73df97` — branch `fix/454-chain-detach-pgid`, never pushed.

1. **Half of the hunk was true, half was not, and the difference matters.** The cited line number had drifted: the doc read `oc-ship:2273`, the live default sits at `oc-ship:2470` inside `shipchain_ensure_detached` (one site, `grep -n 'OC_SHIPCHAIN_DETACH_CMD:-'` → `2470:` only). Fixed. The hunk ALSO carried a replacement default — a transient systemd **service** instead of `--scope --collect` — and that is **not** on `main`: #454 is OPEN, its branch was never pushed, and `43e23cfb6` still reads `local cmd="${OC_SHIPCHAIN_DETACH_CMD:-systemd-run --user --scope --collect}"`. Writing it now would have introduced the exact drift the hunk came to repair, one direction reversed: a doc describing code the tree does not have. It lands when #454 does.
2. **The rule added, because the same defect will recur.** A bare `oc-ship:<line>` into `tools/` drifts silently and nothing reddens: this citation read `:2273` for a year and pointed at a comment block about the retired landing verb. The doc now cites the FUNCTION (`shipchain_ensure_detached`) beside the line, so a reader who finds the number stale can still locate the site — and so a future editor has something stable to re-anchor on.

No code changed. No battery was re-run: the receipt at `0c2f779b6` (PASS, 1248 passed / 0 failed, `tree_dirty: false`, 66 min old in the same 6 h window) is the graded tree, and every commit above it — the #453 code fix's receipt plus this bump — is docs-only under `_sync_docs_or_receipt_only` (§302 exemption), so re-use is legitimate rather than assumed.

This entry publishes no prior landing: the only commits above the graded tree are #453's own receipt and this bump, both publishable at `v0.4.442`. This bump's own commit: `748622383` (the `shipper.md` re-anchor plus the `SKILL.md` version field).

## v0.4.442 — fork `main` gains a pre-push gate, and a brain scrub moves the digest from outside the repo

Factory [#453](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/453) landed by an editor lane between the `v0.4.441` tag and `0c2f779b6`, with no bump of its own — fourth occurrence in the record. This entry publishes it, and names the second thing the same hour proved.

1. **#453: nothing on fork `main` refused an ungated sha.** `0c2f779b6` adds `hooks/pre-push` (118 lines) plus the `tools/lib/oc-deploy-lib.sh` / `oc-build` / `oc-land` wiring and a 342-line `test_pre_push_gate.py`. A direct push to `main` walked past `oc-land` entirely; measured on `71181fb55`, six commits held. The hook is the enforcement `oc-land` could never be for a caller that never invoked it.
2. **The brain scrub, and the digest it moved from outside the repo.** BS-2/BS-3/BS-6/BS-7 applied under owner approval: `BOOT.md` 161 → 121 lines, `SECURITY.md` 36,186 → 19,515 B (17,151 B of exposure records moved verbatim to `SECURITY-EXPOSURES.md`, `cmp` identical), `AGENTS.md` rule 14 4 lines → 2 with every numeric threshold preserved. Immediately afterwards `check-version` read `MISMATCH` with **no repo edit at all** — because `oc_law_agents_files` puts each profile's `AGENTS.md` into the digest from disk, outside this repo, and `ops/AGENTS.md` is one of them. That is the half factory [#406](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/406) recorded as still open in `law_digest`'s own comment, and it fired on the first brain-file edit since. The scrub is correct and the digest is behaving as designed; the design is what is not finished.

Receipt: `tools/tests/battery-last.json` at `0c2f779b6`, verdict PASS, **1248 passed / 0 failed**, `tree_dirty: false`, 1325 s, parallel `jobs=4`. No code rides above the graded tree — the only commit above it is that receipt — so this bump re-uses it.

This entry adds no repo law text of its own; the law it publishes lives in the three brain files named above.

Bundled with this bump: `0c2f779b6` (the #453 fix) and `854054291` (its receipt).

## v0.4.441 — `oc-gate`'s blind-guard sandbox, a dispatch race, and the backstop nobody wrote

Factory [#449](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/449) and [#451](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/451), both landed by editor lane `2fae1230` between the `v0.4.440` tag and `09cf86fc8` — and again with **no version bump**, one landing after the bump that existed to publish exactly this. Third occurrence in the record, second today, so the count is now evidence rather than an anecdote.

1. **#449: the `#274c` blind-guard leg builds its own sandbox.** `ade47e195` — the mirror sat in a root-only `0700` pytest basetemp, so the `setpriv`'d `nobody` child died `rc 126` and the leg reddened under the harness while passing alone. The selftest now `mktemp -d`s a `0755` copy of the tree **and** moves the mode-`622` journal into it: the journal was still under the `0700` chain, so the child died `rc 1` with no `cf2_unavailable` row, a second wall behind the first. Non-vacuity added in both directions — a pre-flight `setpriv … test -r`, plus a blind arm that reds on `rc 126/127` before the "guard went silent" assertion, so a child that never ran can no longer read as a guard that said nothing. Measured: `1 failed in 374.85 s` before, `1 passed in 192-218 s` after.
2. **#451: a test raced its own detached child.** `67890738b` — `test_ship_watch_dead_stderr`'s tick arm read `arm.log` on the next instruction while the dispatcher writes it from a `setsid` child behind a 2 s `OC_WATCH_ARM_VERIFY_SECS` budget. Reproduced deterministically with a 3 s stub child (`rc=0 dispatch_now=0 dispatch_after_wait=1`); fixed with a poll to a 30 s deadline plus a settle window, non-vacuous both ways — a dispatcher that never writes still fails.
3. **The gap this entry cannot close by bumping.** `check-version` reads `rc 0` on this landing, because it compares version fields and digests the declared `LAW_FILES` — and `tools/**` is not among them. So a tool change that skips its bump is invisible to the one instrument built to catch an unpublishable tree. Filed as factory [#452](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/452); the disposition (`oc-ledger check-version` reads a tools-vs-bump delta vs an `oc-issue-close` landing guard) is the Toolsmith's call, not pre-empted here.

Receipt: `tools/tests/battery-last.json` at `67890738b`, verdict PASS, **1232 passed / 0 failed / 6 skipped**, `tree_dirty: false`, 1651.54 s, standard tier. No code rides above the graded tree — the only commit above it is that receipt — so this bump re-uses it.

This entry adds no law text of its own; it publishes two landings that shipped without one.

Bundled with this bump: `ecbeeacd7` (docs) — the C8 naming fix for the v0.4.440 entry.

## v0.4.440 — `oc-ledger verify-schema`: every journal row judged, and the bump that was never published

Factory [#446](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/446) and [#448](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/448). Four tool commits landed on `main` between the `v0.4.439` tag and `c3f132080` with **no version bump** — so the version register still named `0.4.439`, a tree that never saw them, and the next sync would have bundled them behind a C8 WARN. This entry publishes them.

1. **`verify-schema` exists, and it judges every row.** `2db06c14b` adds the verb: per-row validation against the declared field set (`n t by kind what` required; `state issues tip law_digest law_files chains factory` optional), a legacy allowance for pre-schema rows, and bump monotonicity.
2. **`kind` is judged, not assumed.** `c8b230cf6` compares each row's `kind` against the declared `KINDS` vocabulary PLUS the three extras the live record carries that the enum never admitted, and prints the declared extras rather than silently widening the set.
3. **`WATCHDOG` is a chain terminal.** `f0e788402` — the validator reported five healthy chains as unpaired because the terminal state was not declared.
4. **#448: the fixture arms must clear the variable that OUTRANKS `$HOME`.** `3773dd3f2` — `OC_DEV_STATE` beats `$HOME`, so the pytest harness's scratch value walked past the relocated-home guard and `oc-ledger --selftest` reddened under the harness while passing alone.
5. **RC-CONTRACT carried the new verb's rc surface in the same landing** (`tools/docs/RC-CONTRACT.md`), per the tool-surface sync duty.

Receipt: `tools/tests/battery-last.json` at `3773dd3f2`, verdict PASS, **1223 passed / 0 failed**, `tree_dirty: false`, standard tier. No code rides above the graded tree, so this bump re-uses that receipt.

Filed, not fixed: [#449](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/449) — the SLOW tier (`OC_GATE_ALL_SLOW=1`) reds `test_tool_selftest[oc-gate]` because the #274c blind-guard's mirror sits in a root-only 0700 pytest basetemp, so the `setpriv`'d `nobody` child dies rc 126. Measured identically at `db24cdada`, so it is pre-existing and not this landing's.

Bundled with this bump: `8d4639845` (docs) — the C8 naming fix for the v0.4.439 entry.

## v0.4.439 — the design gate moves into editor.md

Owner annotations on `editor.md` (2026-12-30): five notes, all applied. Law edit `19817e003`.

1. The UNATTENDED-session "MUST NOT open a plan" bullet is deleted from `editor.md`.
2. `reference-fleet-design-gate.md` moved WHOLE into `editor.md` §Design gate — Items 1-3 and 5-7 (Item 4 was never minted), the
   SCOPE split, the five EXCEPTIONS, stage-entry consent, the presentation rule. Every heading
   kept byte-identical so existing `§` citations resolve at the new home; the companion is now a
   three-line pointer.
3. The top-down layout preference (`flowchart TD`, never wide `LR`) moves to `USER.md` — it is
   the owner's reading preference, not agent law.
4. The Mermaid label-character rule leaves the skill: the binary already states it in
   `prompts/channel_capabilities.default.md` and `src/utils/mermaid.rs` `unified_mermaid_rules`.
5. The "replies auto-route to YOUR topic" bullet leaves `editor.md` — that is the binary's
   channel surface, not skill law.

Inbound citations repointed at the new home: `toolsmith.md`, `hq.md`, `reference-fleet-reload.md`,
`fleet-directives.md`, `README.md`.

This bump's own commits: `19817e003` (the law move + five owner edits), `d1d94c2c9` (bump),
receipt `7c1c4beef`; `db24cdada` is the prior entry's C8 naming fix, bundled by the range.

## v0.4.438 — the Duty-4 intake read is a verb, not a hand-built join

This bump's own three commits: `b43717008` (the `oc-poll intake` law edits + bump),
`a692c5370` (skill-rename repoint), `15f0e4d6d` (the mermaid rendering move), receipt `c79b5301c`.

The law was teaching a manual recipe that the tool stopped needing. `oc-poll intake <cycle>` now
prints `targeted=N filed=M answered=K backed_up=B delta=N-M` and that single line IS the intake
receipt, so `hq.md`'s four-part hand count (`targeted = |poll/targets.txt|`,
`filed = |proposals/*.md \u2216 *.bak sidecars|`, the subtraction) is deleted, not amended — it was
arithmetic over two directories and every cycle recomputed it differently.

The legs are stated from the tool's own header, and the one that mattered was not the one the brief
predicted: `answered=` counts **`index.log` receipts fenced on the frozen target list**, NOT answer
files (selftest arm `2j-intake-counts-receipts-not-files`); a proposal file with no receipt row is
not an answer. `filed` excludes `*.bak` sidecars; `delta` = targeted − filed.

Both stale claims about the verb's own behaviour are corrected: `status <cycle>` is no longer a
wrong-directory refusal — `_require_poll_dir` resolves `<cycle>` -> `<cycle>/poll`, announces
`using <dir>/poll` on STDERR, and dies 2 only when NEITHER resolves. `reference-tools.md`'s
`oc-poll` row gains `answer-all` and `intake` and drops the "No single invocation joins both halves
of a cycle" paragraph, which the #444 verb falsified.

Bundled from the trunk (TOOLSMITH's, all landed before this bump and none of them mine):
`d866fdc1f` + `88fe49b3c` — `oc-land` refuses a zero-workflow repo as `rc 2 SCOPE-BINARY-ONLY` in a
new P1, before P2, naming plain ff-merge + push as the factory's sanctioned path (#447); the same
fix corrects a comment that said `rc 7` where the code refused `rc 2`.
`56ad7f8f1` — `oc-poll`: same-inode `open`, rc 6 for an unreadable target list, one poll-dir
predicate, one `poll_id` (#442, #443, #444).
`26835b8d4` + `d806c896a` + `aafc48f89` + `b4e30593b` + `b728409e0` — `oc-health --disposable`
owns the class: one age bound, dry-run default, tracked guard no longer compares a basename against
`ls-files`, walk root resolved, and `--apply` no longer exits 1 after a sweep that succeeded (#445).
`c7b350d9f`, `09a488a39`, `36223d02c`, `e6229402b`, `b60d69b60` — their battery receipts.

Also in this bump (owner-ordered skill rename, 2026-12-30): `review-lenses.md` cited the shared-tier
skill by its pre-rename path on four lines (30, 54, 175, 258). `writing-for-agents` is now
**`agent-doc-authoring`**; the two sections those lines point at (`§When the rule should be a tool`,
`§One right way`) both still exist in the renamed skill, so the fix is the path alone.

Also in this bump (owner order 2026-12-30, voice: *"Move the mermaid guidance to editor.md"*):
the diagram RENDERING rules had no owner. `reference-fleet-design-gate.md` Item 2 and Item 3 each
restated part of them (vertical Mermaid, `sequenceDiagram` when several actors, the label
character rules) while `reference-fleet-routing.md` item 7 restated another part, so the same rules
lived in three files and drifted. They now live in ONE place — a new `editor.md` §Diagrams — the
rendering law — and the two other files point at it and keep only WHAT a design must carry
(the gate requirement, the multi-actor requirement). Deleted, not amended: the duplicated rule text
in all three. A rendering bug now has exactly one file to fix.

## v0.4.437 — oc-land is binary-only: a workaround reclassified as law

Owner ruling 2026-12-30, verbatim across three messages: *"OC land is for binary only"* ·
*"And should be for binary only"* · *"No, the factory is in another repo - you can merge
however you want there"*.

The skill taught the factory landing path — a plain `git merge --ff-only` then
`git push origin main` — as a **workaround forced by a tool gap**, in `environment.md` and in
`MEMORY.md §2026-12-13` (*"`oc-land` cannot land it either … no gate run can exist"*). That framing
now teaches a future lane to wait for a verb that is never coming. Reclassified to SANCTIONED LAW
in three homes, one copy each:

- **`environment.md` §Environment facts (all roles)** — new bullet, the fleet-wide home every role
  reads: `oc-land` lands a tip on a carried GitHub branch-gate verdict; the factory defines no
  workflows, so no such verdict can exist and its refusal is CORRECT SCOPE, not a gap to close.
  The plain ff-merge + push IS the factory path, no lane waits on a landing tool, and no factory
  landing verb is owed by anyone.
- **`reference-fleet-build-ship.md`** — its opening "ONE landing path. `oc-ship`'s ff-push is the
  only way a gated commit reaches `main`" read as fleet-wide and contradicted the ruling; scoped to
  the BINARY repo with the factory path named inline.
- **ops brain `MEMORY.md §2026-12-13`** — the "cannot land it either / no gate run can exist" bullet
  rewritten as binary-only-by-design, so the brain copy stops describing a permanent gap.

Folded in TOOLSMITH's sharpening of the same ruling: when nothing else is expected to arrive, a
**tip-bound** battery receipt with `tree_dirty=false` at the landed sha is the only landing evidence
the factory has — an ancestor receipt is not evidence, and that defect has cost the factory a
battery on #434, #436 and #439. No `Closes`/`Fixes` keyword: #447 is re-scoped on its own tracker to
the remaining real defect (the refusal misdescribes its own scope), and stays TOOLSMITH's.

Everything in this range, named (C8):

- `a24d47a66` — law: `oc-land` is binary-only by design; the factory owes no landing verb.
- `0806c2479` — law: the landing-path section scoped to the BINARY repo, factory path named inline.
- `c4ccde0ba` — bump: SKILL.md 0.4.436 -> 0.4.437 plus this entry.
- `b1631a20f` — receipt at the bump tip: 1223 passed / 0 failed, `tree_dirty false` (07:03:00Z).

Bundled from other lanes, landed before this bump on the same trunk:

- `e670e9555` — C8 close for the previous entry (the four v0.4.436 commits named).
- `09b8cae3e`, `acedc0428`, `29b2b83f7` — factory **#437**, TOOLSMITH's: the gate's SLOW tier was a
  silent no-op (`_touched_paths` returned `None` behind a `NameError` dressed as "range
  unavailable"), so no leg ever woke. The tier is now path-scoped — a touched tool ships its leg
  unmarked — with nine `loaded=` tokens measured and `oc-swap`'s bound resized 600 -> 900 on the
  gate's own `-n 4` regime (409.15 s, 2.53x headroom).
- `a8aeb5073` — the battery receipt for that landing (1223 passed, `head_sha == tip`).
- `12e3024c5` — the `agents-md-renumber` citation repoint (5 skill files), landed by the
  `agents-md-renumber` lane while this batch was in flight.
## v0.4.436 — c33 Duty-6 review batch: the LAW half lands (lenses A, B, G, I, J-3)

Cycle `20261230-c33` (Duty 4 poll + Duty 6 review, 11 lenses, 67 findings). This bump publishes
the closed-out LAW half — markdown only, 9 files, no tool code. The tools-surface half (C, D, E,
F, H, J-1/J-2/J-4) is TOOLSMITH's and was routed there; #441 (no cadence carrier), #442 (`oc-poll
open` in-dir collision) and #447 (`oc-land` P2 on a workflow-less repo) stand on the factory
tracker.

What the batch changed:

- **Redundancy + ontology (lens A).** Provenance sediment stripped from live rule text — reviewer /
  cycle / lane attributions and measurement narrations move to this file, not the bullet:
  "lens A H1/B F1, v0.4.79" (SKILL.md), "re-homed v0.4.80, lens B F4" (SKILL.md), "c29 lens G"
  (SKILL.md), "Duty-4 aff7ff41 P1 / 4b4463d5 P3" (editor.md), "v0.4.267, lane 42a44908"
  (editor.md). `fleet-directives.md` no longer states a `[LANE]` section count while telling the
  reader never to keep one. `triage.md`'s Decision Rollcall body is now a pointer at
  `reference-fleet-routing.md §Decision Rollcall` (it was a duplicate and carried no `[LANE]` tag).
  The dangling "the enumeration below" clause left by the v0.4.433 SKILL.md trim is gone.
- **LLM efficiency (lens B).** Duplicated tables and restated law cut — the `reference-tools.md`
  rows that `shipper.md` re-typed now point at it; the `[LANE]` reload-set members are named once;
  `reference-fleet-reload.md`'s manifest anchor points at its own section rather than the
  `SKILL.md` heading the v0.4.433 trim removed.
- **Review catalog (lens I + J-3).** `review-lenses.md` rewritten to match the contract that
  actually exists: the reviewer brief carries `--dir <cycle>/reports` (the omission that minted
  18 receipts for 11 reports in c32), the `§FAMILY: META` ship-time fold points at a section
  that has the text, and the read-only guard is described as **live** — `oc-ledger` refuses
  writes rc 7 under `OC_LEDGER_READONLY=1` (override `=0`) instead of the hand-kept rule it
  used to prescribe.
- **Structure labels.** `README.md`: `editor.md` is Phases 0–6 (Phase 6 body in
  `editor-smoke.md`), not "0–6b / a Phase-7 pointer"; the `tools/` group list reads `ls tools/`
  rather than a copied enumeration (the real groups had already drifted from the copy).
- **Missing formula.** `shipper.md` gains the `Checkable Completion Formula` every other role
  file carries (delta ticked → `oc-ship --from-main <sha>` armed → reds routed → `COVERED`
  stamped).

Declined in triage: B-5 and B-7 (no concrete fix text), G-4 ("30220 is stale" — a false
contradiction, the two lines have different referents).

Bundled in this range as well: `9ab1cc1be` fix(ship) a diagnostic must not kill the tick before it
stamps + `8c4ad4b48` its battery receipt (factory #439, 
https://github.com/leshchenko1979/opencrabs-dev-factory/issues/439 — the TOOLSMITH lane landed it
while this batch was in flight); `de9ea21ff` this bump and `22c7912a1` its battery receipt.

## v0.4.435 — two law inputs moved after the v0.4.434 stamp: a committed `reference-tools.md` row and the out-of-repo root `AGENTS.md`

Found by the `oc-version-heartbeat` cron on 2026-12-30T02:14:19Z: `oc-ledger check-version` rc 1,
`CAUSE UNBUMPED-LAW` — all four version fields agreeing at `0.4.434` (SKILL.md frontmatter, the
newest CHANGELOG heading, the `v0.4.434` tag on `742aa5114`, the ledger), so no bump was attempted
while the declared law digest had moved `7c431701b2e0` → `865a89eb6076`.

**What moved — two inputs, both reproduced exactly.** Recomputing the digest over the pre-edit
bytes of each candidate reproduces the stamped `7c431701b2e0` (and the pair reproduces it only
together — neither alone does):

- `reference-tools.md`, a declared LAW_FILES member, gained the `./tools/audit/oc-skill validate`
  row in `e21f6cec0` (the `oc-skill` frontmatter guard, six `skills-ref` checks, stdlib-only).
  Committed, but no bump published it.
- `~/.opencrabs/AGENTS.md`, the always-a-member out-of-repo corpus file (#406's documented open
  half), gained a `## Mac CDP браузер` section (the headed Mac browser on `localhost:9222`,
  `browser_exit_node` before geo-blocked sites) at 2026-12-29 08:05:33Z. Each alone leaves the
  digest off the stamp; the stamp is reproduced only with BOTH pre-edit payloads.

**What this bump does.** Publishes the two law edits that already landed; adds no law text of its
own.

| | |
|---|---|
| range | `a9d286f0b..e21f6cec0` |
| non-merge commits | 3 (`742aa5114` receipt, `772035387` C8 naming, `e21f6cec0` the tool + its row) |
| law (declared) | 1 skill-repo file — `reference-tools.md`, +1 row; 1 out-of-repo corpus member — root `AGENTS.md`, +5 lines |
| battery | 1207 passed, 6 skipped, 0 failed — run `local-20261230T021849Z-2841963` at `e21f6cec0`, tree_dirty=false |
| digest | `7c431701b2e0` → `865a89eb6076` |

The 2026-12-29 battery receipt on disk was RED (1206 passed / 1 failed —
`e2e/test_entry_preamble.py::test_relative_invocation_returns`); a re-run at `e21f6cec0` on
2026-12-30 takes the full battery to 1207 passed, 0 failed, so the receipt this sync reads is
green.


## v0.4.434 — editor.md trimmed per the owner's 10 review notes (441 → 368 lines)

The owner read `editor.md` on the annotatable page and left 10 notes: nine "Remove" and one
question (note 9: does a zero-match `grep -c` exit 1 and cancel an `&&` chain). Nine blocks went;
note 9 was spiked against the live shell and **kept**, because the claim reproduces: a zero-match
`grep -c` exits 1 and the next command in the `&&` chain did not run, while the positive control
(with a match) ran it.

Removed: Box law's rustfmt provenance chain (the 1.100.0→1.100.1 history, the 2015-file
measurement, the incident tail on the `#[cfg(test)]` boundary); the **Execution isolation — the
cgroup boundary** section; items 3 and 7 of the direct-dispatch list (Run identity check, PR-state
claims), renumbered; the **Mid-cycle skill drift — pull-check on every detached resume** section;
the **Decision Rollcall duty** section; the `Rules that outlive any table` paragraph; the
measured-checkout anecdote under the Phase 3 CHECKOUT BOUND; and the local-fmt paragraph with the
`pre-commit` hook description and the 45-minute-dispatch provenance.

Three inbound citations were repaired where their target left: `triage.md` (no longer cites
`§Mid-cycle skill drift` or `§Decision Rollcall duty`), `reference-tools.md` (`oc-drift-check` row
points at the editor tool table), and `environment.md` (the `pre-commit` pointer to `§Phase 4`
trimmed with the paragraph). The PATH-anchoring rule from the deleted drift section survives as
one line above the tool table; the `oc-drift-check` table row was re-worded.

The version bundles four commits: `6ed20cc9f` (the trim itself), `a9d286f0b` (this bump),
`742aa5114` (the battery receipt at `a9d286f0b` — 1193 passed, 0 failed) and `bbbad72f2`
(the v0.4.433 CHANGELOG C8 commit, landed just before this sync).

## v0.4.433 — SKILL.md trimmed per the owner's 8 review notes (313 → 273 lines)

The owner read `SKILL.md` on an annotatable page and left 8 notes: one "seems outdated", seven
"Remove". All eight are applied, nothing added — the router got 46 lines shorter (6 insertions,
46 deletions) by dropping what already lives elsewhere:

- **Binding owner directives** (note 1) no longer enumerates a parenthetical that drifted: it now
  says the file is an INDEX whose law sits in the seven `reference-fleet-*.md` companions.
- STEP ZERO's compaction-ritual prose (note 2) and its `mark_aux_seen` explanation (note 3) are
  gone — the step now just says to load the role file and follow it.
- The `TOPIC NAMES … <= 22 characters` bullet (note 4) is gone.
- The `### session_notify mechanics — see session-notify.md` pointer block (note 5) is gone; the
  mechanics stayed where they always lived.
- **Context Manifest Curation** (note 6) shrinks to a one-line pointer at
  `reference-fleet-reload.md`.
- The `war-stories.md is HQ-owned too …` census paragraph (note 7) is gone.
- The CONSENT REGISTER bullet and its MODE-register sub-bullet (note 8) are gone — the register
  was retired 2026-12-09.

Every section cited from another file (`§Telegram surface law` at `editor.md:46,48` and
`triage.md:76`, `STEP ZERO` at `reference-fleet-reload.md:12,62`) still exists, so no inbound
citation broke.

The version bundles four commits: `27def9e7a` (the trim itself), `a768270d9` (this bump),
`71cc7cc39` (the battery receipt at `27def9e7a` — 1193 passed, 0 failed) and `12e3024c5`
(another lane's `chore(skill): repoint citations after AGENTS.md renumber to 1-15` — 5 files,
7 insertions / 6 deletions, the `AGENTS.md` hard-rule renumber's citation sweep; it landed in
this tree while the bump was in flight and is named here because it rides this sync).

## v0.4.432 — the fork-cycle bump commit carries the `Session-Id` trailer Gate 4 demands (factory #440)

Every published release ends with a write-back bump: `publish_fork_release` mints a commit that
raises `fork-cycle` and pushes it straight to `refs/heads/main`. That commit was built with one
bare `-m` and no trailer — Gate 4 (`ci-shared.yml:275`, `:1043`) requires a `Session-Id`, so every
publish redded the trunk the moment #434 let the bump land again (measured: `03e11c347` and
`99b7301b0` carry zero trailers).

`_publish_session_id` derives a REAL in-scope uuid, in order: `$OC_DEPLOY_SESSION_ID` (explicit
override and fixture seam) -> `$OPENCRABS_SESSION_ID` -> `$OC_ACTOR` -> **the `Session-Id` trailer
of the sha being published**. The fourth arm is the one that resolves in production: `oc-swap`
runs in a transient systemd unit whose own rows read `actor=unknown` (324 of 354 `swap-execute`
rows), so the environment carries no uuid into `publish_fork_release` — the commit being published
is the source of truth. Only a shape-valid uuid is accepted, and when none of the four resolves
the bump still lands and logs a loud WARNING naming Gate 4: a frozen counter is the #434 defect,
and an invented uuid would be a lie in the record.

## v0.4.431 — a bare `Issue-Ref: #N` can no longer reach `main` (factory #436)

A trailer of the form `Issue-Ref: #428` names nothing on the fork: GitHub autolinks it to the
FORK's #428, a closed and unrelated issue. Three commits in one 60-commit window carried that form
(`0c499562b`, `a926d4d38`, `2faa5a962`; control in the same run: 52 of 60 carried the qualified
`leshchenko1979/opencrabs#N` form) and nothing downstream checked. The fleet's only fork-ref
enforcement lived in `tools/archive/oc-harvest-sweep`, retired and on no live path, so the law in
`oc-commit` was convention alone.

The check now sits on the two paths that actually push to `refs/heads/main`, so a commit that
carries a bare ref cannot land whether or not it went through `oc-commit`:

- `tools/lib/oc-log.sh` — `oc_issue_ref_bare` (predicate) and `oc_issue_ref_bare_range` (walker),
  one definition, `#284` single-definition row.
- `tools/ship/oc-land` — P4 refuses rc 4 `BARE-ISSUE-REF` over the WHOLE landing range
  `origin/main..<rebased tip>`, before the push, because a branch lands several commits at once.
  `--scan-range <rev-range>` is the read-only measurement entry (rc 0 found / 1 clean / 3
  instrument fault, and it says "NOT clean" on a fault so a broken walker never reads as a pass).
- `tools/ship/oc-build` — the second pusher refuses rc 2 `OC_DEPLOY_GATE=bare-issue-ref` over
  `MAIN_TIP..SHA`; a walker fault maps to rc 6, never to a clean citation.

The predicate is exactly `^#[0-9]+$`. Measured over all 6,686 fork `origin/main` commits: 653
qualified, 1,106 bare `#N`, 22 bare-integer (`Issue-Ref: 1300`), 0 other. The bare-integer sibling
class is deliberately NOT refused — that is a separate disposition, one line if wanted.

An absent `Issue-Ref` is still accepted: only a mangled citation is refused.

## v0.4.430 — one cycle derivation for every leg, and the publish bump is idempotent (factory #434)

`fork-cycle` disagreed with the binary for a whole cycle, and the disagreement was structural, not a
typo. The publish leg named at offset 0 while the carrier's compile (`FV="${VER}+fork.$((CYC + 1))"`)
and the dispatch injection both named at offset 1, so a release whose binary said `fork.554` was
published as `fork.553` and every chain that compared the two reported `UNSHIPPED` forever.

The offset is no longer a per-leg argument. `_fork_release_name` derives from the sha alone
(`_FORK_CYCLE_OFFSET=1`, one constant, one line to change), and every caller now gets the same
answer: a build at sha S names `fork.(counter(S) + 1)`, which is what the counter means — a build
SEALS the next cycle, it does not consume the current one. Verified on the live box before landing:
the fixed derivation names binary `origin/main` (`702871af8`, counter `553`) as `0.5.4+fork.554`,
exactly the binary already running.

The write-back bump is idempotent and commits from a detached worktree (`NEW_CYC="$CYC"`, fetch
`origin/main` up to 3 attempts, raw-sha push). The old form re-bumped `CYC + 1` and had to compare
against the live file to decide whether it had already run, which is the shape that leaves a staged
half-written counter behind and reds every later chain with `fork checkout dirty`.

Nothing here rewrites history: the misnamed releases already published keep their names.

## v0.4.429 — a ship-chain wake you can read: STATE / CAUSE / HANDLES on their own lines, and the dirty-checkout die names the SHAPE of the dirt (factory #434)

The rc-3 wake is read on a **chat card**, and that surface collapses consecutive spaces. The
wake was one paragraph carrying three different things — the state sentence (which has its own
` -- ` separator and em-dashes inside it), the chain's own die text, and the boilerplate — so they
arrived fused:

```
...the work may be landed but UNSHIPPED -- deployed.sha carries 07774a9c…, NOT 5d9bedda… --
fork checkout dirty — clean before chaining: M fork-cycle This wake exists because a settled
lane is not resumed by the boot classifier.
```

The cause was buried mid-line with no handle on it, and the dirt it complained about could not be
read at all: `git status --porcelain` carries the state in its first two **columns**, so `M  f`
(staged, worktree clean) and ` M f` (unstaged) and `MM f` (both) all render as `M f` once the card
collapses the spaces. The lane could not tell that a half-finished bump was sitting intact in its
index. The remedy the text offered — "clean before chaining" — was wrong for that shape in both
directions: `git checkout -- <path>` **discards** the change that should have been committed, and
committing it in `/root/opencrabs` is refused by the main-checkout pre-commit guard.

| Site | Before | After |
|---|---|---|
| wake body (`oc-ship`, `_chain_wake_arming_lane`) | one paragraph, `state` + `cause` + boilerplate fused by ` -- ` | four lines: `STATE:` / `CAUSE:` / `HANDLES: CHAIN=… FORK_REPO=… journal=…` / the settled-lane sentence |
| dirty die (`oc-ship`, pre-flight rc 3) | `clean before chaining: <head -5 of porcelain>` — rows echoed raw, count silently truncated | `fork checkout dirty — SHAPE in WORDS`, one labelled clause per class: `STAGED-ONLY:` / `UNSTAGED-ONLY:` / `BOTH:` / `UNTRACKED:` / `UNREADABLE:`, an explicit `(+N more not listed)`, a per-class FIX clause, and the linked-worktree route for a staged change |

**Nothing pinned was reworded.** The die text stays ONE line, because `die()` takes one string and
`journal()` writes one line — a newline there splits the journal row and every reader that keys on
the prefix. Line breaks live only in the wake template. `fork checkout dirty` still opens the
message, so `chain_refusal_class` still returns `PRECONDITION` for rc 3 and `test_chain_predicates.py`
and `ship-selftest.sh` keep consuming that substring as **input**, unedited. `journal=` is
**derived** through the writer's own precedence (`$OC_SHIPCHAIN_LEDGER` → `$OC_LEDGER` →
`$OC_DEPLOY_STATE_DIR`/`$OC_DEV_STATE`/`$STATE_DIR`), not guessed.

**Tests:** a new module drives the real helpers (awk-extracted, the way `ship-selftest` does), and
the mixed-checkout case asserts one clause per class. Battery **1171 passed / 0 failed, 6 skipped**
on a clean tree (`tree_dirty false`, receipt in `tools/tests/battery-last.json`). The 633-leg
`oc-ship --selftest`, which pins 55 `wake-*` legs, was run standalone: **633/633**.

**Found, not fixed (filed separately):** `oc-ship` is a member of the battery's `SLOW` set, and the
gate runs `-m "not slow"` — so the 633 legs that pin this wake never run in the gate that a landing
depends on. A green battery proves nothing about a wake regression.

## v0.4.428 — `tools/harvest/` is gone: the gate tools live in `tools/gate/`, the ship tools in `tools/ship/` (factory #435)

`tools/harvest/` was a fossil of the retired HARVEST role — archived 2026-12-09 by #348/#353 —
and none of the four tools still sitting in it harvested anything. The busiest of them is the CI
gate every landing and every ship chain runs (`oc-gate`, 891 rows in the 90-day window). The name
outlived the role that earned it.

| From | To | Why |
|---|---|---|
| `tools/harvest/oc-gate`, `oc-pr-atomicity`, `oc-pr-fault-scope` | **`tools/gate/`** (new group) | all three are CI/PR gate logic |
| `tools/harvest/oc-verify-lineage` | `tools/ship/` | it is the swap precondition (`lib/oc-deploy-lib.sh`) |
| `tools/audit/oc-ship-reconcile` | `tools/ship/` | the reconciler behind `oc-ship-discover` — 1525 rows/90 d, the busiest tool in the tree outside `tools/ship/`, filed as an *audit* |

`tools/harvest/` is deleted. All five moved by `git mv`, so history follows each file.

**The move needed literal paths and nothing structural.** Resolution is depth-independent
(`tools/lib/oc-root.sh` walks up; `oc-ship` resolves its tools dir at any depth) and the battery is
path-transparent (`lib/receipt.py` iterates `TOOLS_DIR.iterdir()`), so the edits were the path
strings that actually name a tool: `oc-gate`'s `OC_PRCHECKS_FAULT_SCOPE` default,
`oc-ship`'s `OC_PRCHECKS_BIN` and its reconciler sibling, `oc-ship-watch` and `oc-ship-discover`'s
reconciler cmd, `lib/oc-deploy-lib.sh` / `lib/oc-base-red` / `lib/oc_base_red.py` /
`lib/oc-snap.sh` comments, `oc-ontology-coverage`'s DEFINED/EMITTED anchors,
`oc-issue-dispatch`'s `AFFINITY_KEYWORDS`, and the law/register rows in `reference-tools.md`,
`reference-fleet-routing.md`, `editor.md`, `shipper.md`, `tools/docs/RC-CONTRACT.md`.

**Enforced, not stated.** `test_tool_placement.py` `ALLOWED_GROUPS` learns `gate` and drops
`harvest` (the group rule asserts both directions, so an undeclared directory reddens the battery);
`test_negctl_paths.py` `KIND_DIR` learns `gate`; the `SKILL.md` group enumeration — its SOLE home —
reads `audit/ gate/ git/ issue/ notify/ ship/ smoke/ state/`; and the four test path literals
(`test_entry_preamble`, `test_flood_guard`, `test_negctl_paths`, `negctl-33`) follow.

Historic mentions are deliberately untouched: `tools/archive/**`, `tools/docs/archive/**`,
`evidence/**`, `reports/**`, CHANGELOG history, and the archived harvest-tool names
(`oc-harvest-census` / `-dispatch` / `-sweep`, `oc-upstream-delta`) that comments still quote.

| | |
|---|---|
| battery | full run at `19f07bd0b`: **1143 passed, 0 failed**, receipt committed (`tree_dirty: false`) |
| resolution (issue Done-when) | `oc-gate --selftest` 147/147 · `oc-ship --status` · `oc-ship-discover --dry-run` · `oc-verify-lineage --help` — all rc 0 |
| lint | `oc-lint-laws` findings unchanged against main's (7 pre-existing, byte-identical) |

## v0.4.427 — ownership follows the surface: TOOLSMITH owns the workflows, the factory queue and the shipping process

Owner order 2026-12-28, verbatim: *"let the toolsmith own the workflows, factory issues and the
shipping process."* Four passages had made a workflow defect look like editor work, so the shipper
kept routing factory repairs to a lane that only touches `src/**`:

- `editor.md:18` granted editors "CI/workflow config on the fork" wholesale.
- `shipper.md:36` sent "a red whose cause is CODE" to an editor — and a workflow *is* code.
- `shipper.md:71` forbade the shipper from editing what it operated, leaving the red with no owner.
- `toolsmith.md:15,20` claimed only `tools/**` and noted the workflows live in the binary repo, so
  nobody owned `.github/workflows/**` at all.

Ownership is now a function of the **surface a defect lives on**, not of lane identity:

| Surface / object | Owner |
|---|---|
| `src/**` | EDITOR |
| `.github/workflows/**` (6 files) | **TOOLSMITH** |
| all `tools/**`, `tools/ship/**` included | **TOOLSMITH** |
| every factory-surface issue | **TOOLSMITH** |
| the shipping process itself | **TOOLSMITH** |
| Manifest, arming, verdict reading, per-site attribution, fan-out, `COVERED`, re-arm budget | SHIPPER |

The shipper's scope is now pure operation — it decides *when* to ship and *what state a landing is
in*, never *what the code says* — which finally makes "Never edits code" literally true instead of
contradicted by the hand-off that told it to send code reds onward.

**The rule a self-testing gate cannot carry (owner decision 2026-12-28): a tool cannot be the test
of itself.** A change to the gate's own body or `on:` block takes effect only on the NEXT chain. A
step/body edit is verified by the branch push carrying it; a **trigger-block** edit, or any workflow
that only runs on `main`, is verified by the **first post-landing carrier run**, and the landing note
records that green as **self-validating**. The asymmetry against a `src/**` fix is deliberate and is
stated where the workflow change is made.

| | |
|---|---|
| file | `toolsmith.md`, `shipper.md`, `editor.md`, `SKILL.md`, `triage.md` |
| law (declared) | 5 skill-repo files, one version batch |
| `toolsmith.md` | scope bullet names all six workflows; red-by-failing-site; the self-validating rule; "THE TWO REPOS SHIP DIFFERENTLY" |
| `shipper.md` | hand-off and phase tables re-keyed on the failing SITE (`.github/**`/`tools/**` → TOOLSMITH, `src/**` → EDITOR); "Never edits code — any code"; `oc-ship-reconcile` = consumed, TOOLSMITH-owned; escalation set test "no owning lane answers" |
| `editor.md` | one thing in CI: `ship-linux.yml`'s `features:` `default:` — a product decision; every other `.github/**` defect reported, not fixed |
| `SKILL.md` | the `tools/**` CODE carve-out gains `.github/workflows/**`; the ISSUE ROUTING first row names the factory-surface class and states no factory fix is ever routed to an editor |
| `triage.md` | §Pre-Dispatch Vetting gains the RECIPIENT gate: FACTORY surface → TOOLSMITH, BINARY → EDITOR, read off `oc-issue-scope`'s `resolved` |
| battery | post-edit run, `1143 passed, 6 skipped`, receipt committed |
| bundled | `b3d23c4b0` fix(oc-ledger): check-version reads the CHANGELOG top heading (factory #430) · `bc296b1f9` its battery receipt — this batch's check-version output is read through that fix |

Filed as the next lane's work rather than done here: **factory #435** — retire the `tools/harvest/`
folder name. It holds `oc-gate` (891 rows in 90 days, the CI gate every landing runs), not a harvest;
the HARVEST role that named it was archived 2026-12-09 and the surviving verification tools kept the
label. The issue proposes `tools/gate/` for the three gate tools and `tools/ship/` for
`oc-verify-lineage` and `oc-ship-reconcile` (1525 rows/90 d, the busiest tool outside `tools/ship/`,
filed under `audit/`).
## v0.4.426 — Duty 1 says PREPEND the CHANGELOG entry: the C8 gate reads EXISTENCE, not position

The 2026-12-26 version heartbeat found `## v0.4.425` sitting at line 25, under
`## v0.4.424`: the bump commit appended instead of prepending, and **every field
check passed anyway** — `oc-ledger sync` grep `-Eq` for the entry's existence
(hq.md, C8 gate) and `oc-ledger check-version` compares the version string, so
neither reads WHERE the heading sits. A newest-first reader's `head` then saw the
previous version. The heartbeat reordered the block (moving it to line 1, no bump,
no new tag) and suggested a position gate at the bump.

The law half is this entry: `hq.md` Duty 1 now says **PREPEND** at the TOP of
`CHANGELOG.md`, with the 2026-12-26 measurement named inline. A mechanical
position check would be a `tools/**` change — TOOLSMITH's authorship, not law —
and is not written here.

## v0.4.425 — the `cargo test --doc` leg is gone from the gate verdict (#427)

TOOLSMITH's #427 (`3ba4b24b5`) deleted both `Doctests` steps from `ci-shared.yml`; the 3 runnable
doc examples are unit tests and the illustrative fences are `text`. Two skill files still described
the deleted leg: `triage.md` §F1 named `plus a separate cargo test --doc` in the blocking-verdict
parenthetical, and `reference-glossary.md` §CI gate listed it as a fourth gate step ("because nextest
never runs doctests"). Both now read the step as DELETED 2026-12-25 (#427), so nextest is the whole
test verdict. `opt-linux.yml:35,185` still name the step — that file is TOOLSMITH's (#426).

| | |
|---|---|
| file | `triage.md` (1 line), `reference-glossary.md` (CI gate bullet), `CHANGELOG.md` (v0.4.424 bundled-commit line) |
| law (declared) | 2 skill-repo files |
| commit | `1f48ba2c8` (both files, one commit) |
| battery | see the bump commit's receipt |

## v0.4.424 — crate extraction gate (`§Coding & Testing Standards`)

TOOLSMITH rule proposal, owner-approved 2026-12-25 after a workspace/crates review. A module becomes
a workspace crate only when its outbound `crate::` edges are zero or invertible behind a `Host` trait
— precedent `crates/subagent-core`, the only workspace member (`Cargo.toml` `[workspace] members`).
The gate is a READ: `git grep -n 'crate::' <sha> -- 'src/<module>/**'`. Inbound edges are irrelevant;
LOC and compile time are never a motive (the forge store dedupes the dependency graph). Never promote
`pub(crate)` → `pub` to make an extraction compile — that is the extraction failing, not the
visibility being wrong. Tests move with the module. Extract a seam that is already there,
opportunistically, never as a dedicated campaign.

Measured basis: TOOLSMITH's review counted 17 of `src`'s top-level modules in one strongly connected
component (357k of 359k prod LOC). Re-measured at `origin/main` 2026-12-25 for this bump: 27
top-level directories under `src/`; outbound `crate::` edges `relevance` 0 lines / `error` 0 lines /
`rtk` 2 lines (control armed — `rtk` non-zero, so the same `git grep` reads the zeros); 3,611 lines
carrying `pub(crate)`. `rtk` is the one live candidate, two refs from a seam.

| | |
|---|---|
| file | `reference-fleet-build-ship.md`, +6 lines in `§Coding & Testing Standards [LANE]` (102 → 108 lines, 15,889 → 16,616 B) |
| law (declared) | 1 skill-repo file |
| commits | `75ba572c0` (the rule), `6f5b5f224` (battery receipt at `75ba572c0`) |
| bundled, other lanes | `c1ffd5c26` (v0.4.423 C8 naming), `d9f4cd0f8` + `e218cf5f9` (#426 `oc-opt-refresh`) |
| battery | 1140 passed, 6 skipped, 0 failed — run `local-20261225T201912Z-383980`, tree_changed=false |

## v0.4.423 — the undeclared session-notify law edit is committed and published

`session-notify.md` carried an 80-line uncommitted hunk (mtime 2026-12-24 21:23:38Z, same window as the
#1301 smoke PASS at 21:20:05Z and the issue close at 21:20:09Z) documenting the #1301 wire shape and the
cross-profile target grammar. A declared LAW_FILES member, so its uncommitted bytes moved the law digest
off the v0.4.422 stamp (`1be2171a51ac` → `ef06beba2f27`) while SKILL.md, CHANGELOG and the newest tag
still agreed at 0.4.422 — the heartbeat's UNBUMPED-LAW cause. The hunk was committed verbatim, then one
row was corrected against main's bytes: the ambient target is the bare `here` token (`here`, no scheme);
`oc://here` is a PARSE ERROR and was never served (`src/channels/target_resolver.rs:24`, the
`TARGET_URL_GRAMMAR` list, `src/tests/target_grammar_served_test.rs:51`).

The committed law now states: the three-line notify frame owned by
`src/brain/agent/service/notify_header.rs` (`notify_frame`/`parse_notify_header`) — line 1 address only,
line 2 `reply=no|sender|owner` + `name=` (max 64 chars, never derived from the address), line 3 the
obligation sentence; `reply=sender` refused for a `cli:<label>` sender; the `oc://` grammar subset
`session_notify` accepts (`oc://session/<uuid>`, `oc://profile/<name>/session/<uuid>`, FULL uuid only);
any OTHER profile dialled over that profile's A2A `session/notify` gateway (`cross_profile.rs`,
`[a2a] enabled`), with `confirm: true` refused cross-profile and a bare `oc://profile/<name>` refused;
`bake_delivery_target` refusing a cross-profile cron target.

| | |
|---|---|
| range | `579c29a8f..83400fe6e` |
| law (declared) | 1 skill-repo file, +81 / −0 (`session-notify.md`) |
| bundled commits | `5b960b189` (the wire shape + cross-profile targets), `c623cefe8` (the `here` correction), `83400fe6e` (battery receipt at `c623cefe8` — 1139 passed, 0 failed, 02:34:51Z), `0ee4c89a5` (v0.4.422 C8 naming) |
| battery | 1139 passed, 6 skipped, 0 failed — run `local-20261225T022957Z-1813034`, tree_dirty=false |

## v0.4.422 — the pre-commit hook now REFUSES a commit in the main checkout or on main

Owner order 2026-12-24 ("how can we enforce that all editors work in their worktrees and no one touches main
before landing?"). Nothing mechanical enforced it: the remote's only rule is the Ff-only ruleset (a plain
ff-push to main from any lane passes), `pre-commit` was rustfmt only, `pre-push` is an inert freeze switch,
and neither `oc-commit` nor `oc-land` looked at the checkout.

`hooks/pre-commit` gains a MAIN-CHECKOUT GUARD that refuses (exit 1) when `git rev-parse --git-dir` equals
`--git-common-dir` (the shared checkout, not a linked worktree) or when HEAD is on branch `main`/`master` in
any tree. Hard gate: it runs BEFORE the `OC_PRECOMMIT_SKIP` escape and before the rebase/merge skip, so
neither disarms it. The only bypass is deliberate and HQ-only: `git commit --no-verify` or
`OC_MAIN_COMMIT_OK=1`.

Installed at `/root/opencrabs/.git/hooks/pre-commit` (identical to source; every worktree resolves to it).

Bundled commits in this window: `3ae1bec5c` (the guard + `editor.md` §Phase 2 text), `f11a1907d` (battery receipt
at `3ae1bec5c` — 1139 passed, 0 failed, 17:16:42Z), plus other lanes' landings in the same range: `331d0aa3b`
+ `e4b66525f` (#424 — the phantom `oc-commit` actor refuses), `6ec2af0af` + `e6a98964e` (#422 — `oc-verify-artifact`
does not read a transient gh failure as an absent job list), `8ff9e877a` (v0.4.421 C8 naming).
Driven in a scratch repo before install: main checkout refused rc 1; `OC_PRECOMMIT_SKIP=1` still refused;
`--no-verify` allowed; `OC_MAIN_COMMIT_OK=1` allowed; linked worktree on a feature branch allowed; linked
worktree on main refused; a rebase replay does not fire pre-commit (so `oc-land`'s detached temp worktree at
`oc-land:253` is untouched). `editor.md` §Phase 2 carries the guard, and "the one blocking path is partial
staging" is corrected to two.

## v0.4.421 — §A1bis gets the NEGATIVE half: a child brief must not delete the ambient

TOOLSMITH's measurement of the #424 child's own spawn prompt (a `messages` row, 8460 chars) shows the brief itself
defeated the ambient route: it carries **zero uuids**, and pairs `env -u OPENCRABS_SESSION_ID OC_ACTOR=<your own
session uuid> … oc-commit` with *"Your session uuid is in your runtime prompt/session context — read it from there."*
`OPENCRABS_SESSION_ID` (`bash.rs:188`) is the only carrier of that uuid, so the brief removed the identity and then
pointed at an empty place; the child found nothing and padded its 8-char `agent_id` into a phantom 36-char trailer.

`reference-fleet-attribution.md` §A1bis now states the three rules for a lane briefing a child: do not write
`env -u OPENCRABS_SESSION_ID`, do not say the uuid is in the runtime prompt, and do write
`OC_ACTOR="$(oc_sessions_lane "$OPENCRABS_SESSION_ID")" oc-commit -m "…"`.

Bundled: `4dfafd313` (§A1bis negative half — the brief rules and the measured prompt).

## v0.4.420 — §A1bis names the upstream spawn gap (#1299) and the ambient route around it

The child prompt is assembled by two functions in `src/brain/tools/subagent_host/brain.rs` — `child_prompt()` (the
read-only capability note / the lean-brain note) and `stack_child_prompt()` (notes + headless preamble +
answer-channel line + task) — and **neither carries a session id**, so the child's only self-id was the 8-char
`agent_id` that `generate_id()` (`src/brain/tools/subagent/manager.rs`) mints as a uuid prefix. That is the id
that got padded into a phantom 36-char trailer. Filed as fork#1299 (spawn-side: name the routable id first, label
the agent id NOT a session id).

Until it lands, the ambient is the route and it is already correct: `bash.rs:188` writes
`context.session_id`, so `oc_sessions_lane "$OPENCRABS_SESSION_ID"` resolves child -> lane in one lookup
(verified 2026-12-24 on the #424 child `3b6b7e5b-...` -> `a38499fc-76a4-4aff-8953-fa5931ad0e5c`, rc 0; the
same call on a lane returns it unchanged).

Bundled: `c043a91da` (§A1bis gap + ambient route), `cd141371f` (cites moved to main's bytes —
`subagent_host/brain.rs`, `create_child_session`), `91147cd2d` (v0.4.419 C8 naming).

## v0.4.419 — a child can READ its lane off its own ambient; it does not have to be told it

`reference-fleet-attribution.md` §A1bis said a child must pass the parent lane uuid, but gave it no way to
learn that uuid. It can: `oc_sessions_lane $OPENCRABS_SESSION_ID` walks `child -> lane`
(`tools/lib/oc-sessions.sh:217`) and returns the lane; verified this turn on the #424 child —
`3b6b7e5b-…` → `a38499fc-76a4-4aff-8953-fa5931ad0e5c`, rc 0. The input is returned unchanged when it is
already a lane, so one line is correct for a lane and a child alike.

    OC_ACTOR="$(oc_sessions_lane "$OPENCRABS_SESSION_ID")" oc-commit -m "…"

Closes the guess the phantom came from: the child's ambient is its own `subagent:` session uuid, never an
`agent_id`, and never a uuid assembled by hand (AGENTS.md rule 8).

Bundled: `bf0a54c49` (this law edit), `567ee78db` (C8 naming of the v0.4.418 receipt commit),
`749350bfc` (battery receipt, 1138 pass / 0 fail at `72eeddf01`).

## v0.4.418 — LEG5 carries the measured wait budget, not a handed-down figure

`reference-ship-traps.md` still described the LEG5 ship-wait as **2700 s**, the pre-#418 value, and
carried no worst-case figure at all. Both are now the measured numbers.

`#418` was already CLOSED (`closedAt 2026-12-21T13:17:41Z`) and its constants are live:
`oc-ship:1318` `WAIT="${OC_SHIPCHAIN_SHIP_WAIT:-3600}"`, `oc-ship:3652` `SWAP_WAIT="$((WAIT + 600))"`,
`oc-build:648` `WAIT_SECS="${OC_BUILD_WAIT:-3600}"`, and `oc-ship:3396` passes `--wait "$WAIT"`
explicitly, so both constants agree on every chain path. The GATE wait is a **separate** constant
(`oc-ship:1276` `GATE_WAIT="${OC_SHIPCHAIN_GATE_WAIT:-2700}"`) and did not move — restating one as the
other is the defect this entry closes.

**The peer figure of 2994 s / 606 s spare does NOT survive its own census.** It rested on "only three
success runs exist", from a `--limit 3` read. Measured over **22 success runs** of `ship-linux.yml`
(`--limit 100`, this turn): durations run 1252–**2040 s**, median 1354 s. The max is `50809092125`
(2026-12-21): 12 m queue wait + 21 m 38 s build. So the worst case is **2 × 2040 = 4080 s against
3600 s — 480 s OVER, 606 s spare is wrong by 1086 s.** Both outliers were verified as real carrier
builds, not queue artifacts, by reading their `Linux amd64` job spans.

Law now reads 3600 s with the 4080 s / 480 s-over measurement, the two-constant split, and the
`rc 8`-means-still-building note attached to the negative margin. `reference-ship-traps.md:74` (Exit 8)
carried the same stale 2700 s and is corrected to 3600 s. The battery receipt is refreshed in
`749350bfc` (1138 pass / 0 fail, `head_sha` 72eeddf01, `tree_changed` false — the prior receipt was
stale at the sync gate).

`environment.md:311`'s 2700 s is `OC_SWAP_TRUNK_WAIT` (`oc-swap:738`), a different bounded wait that
did not move — left as written.

## v0.4.417 — a child commits as its PARENT LANE; the sub-agent id is not a session id (#424)

The gap was on this surface, not in the trailer emitter. `reference-fleet-attribution.md` governed who
acts and who is acted upon, but had **no rule at all** for a sub-agent's commit — so a child had to
invent one, and the invented shape was a hand-assembled uuid.

Measured today, on a live child's commit (`57474ed6`, fork main):
- the child's session row `3b6b7e5b` (title `subagent: edit-diff-1296-r2`, parent `a38499fc`) EXISTS —
  `spawn.rs:481` calls `create_session` for every child, so sub-agents are in the store after all
- the trailer named `014cbc8a-0f6b-…` instead: `generate_id()` yields 8 hex chars, a compaction note
  recorded that, and the next turn padded it to 36. That uuid is in **no row of any of the nine
  profile stores** (`oc_sessions_kind` → `unknown`)
- `oc_sessions_lane 3b6b7e5b` resolves the parent lane, rc 0 — child→parent resolution was never broken

Two proposed fixes were driven and BOTH are wrong, recorded here so neither is retried:
- **"carry the child session id in the trailer"** — that is `child <lane>`, and gate 2c REFUSES it at
  rc 6. The child session id is the one value that looks right and is guaranteed rejected.
- **"wire the child's context session id"** — already correct. `bash.rs:188` writes
  `context.session_id`, the child's own `subagent:` row. The child `env -u`'d it per its own note.

The admissible actor for a child's commit is the **parent lane uuid**, passed explicitly. Written as
§A1bis in `reference-fleet-attribution.md`.

The backwards arm that let it through is TOOLSMITH's: `oc-commit:794` refuses a RECOVERABLE child at
rc 6, while the `unknown` arm only WARNS and commits — measured in the child's transcript, the warning
printed and the commit landed 3.4 s later. Filed as #424 with a real-lane control arm. Until it flips,
an `unknown` gate warning is a refusal in effect: the commit lands and no lane is told.

Bundled in this sync: `3bfc5ce7c` (README: an out-of-repo AGENTS.md edit owes a named bump, #422),
`74f740045` + `5356290de` (the stale-chain veto counts only chains NOT already deployed, #423).

<!-- rotation: entries older than v0.4.379 are in tools/docs/archive/CHANGELOG-v0.4.354-v0.4.378.md and tools/docs/archive/CHANGELOG-pre-v0.4.354.md -->

## v0.4.416 — the out-of-repo AGENTS.md moved after the v0.4.415 stamp (rule 7 Controls bullet)

Found by the `oc-version-heartbeat` cron on 2026-12-23T02:15:04Z: `oc-ledger check-version`
`CAUSE UNBUMPED-LAW`, all four version fields agreeing at `0.4.415` — SKILL.md frontmatter, the
newest CHANGELOG heading, the `v0.4.415` tag on `c8ac42d4b`, and the ledger.

**What moved.** No declared LAW_FILES member inside this repo changed — every skill-tree law file
is byte-identical to the v0.4.415 stamp. The mover is the one corpus member that lives OUTSIDE the
repo: `~/.opencrabs/profiles/ops/AGENTS.md` (in the declared #406 roster) was edited on
2026-12-22 10:53:09Z and gained one sentence in rule 7's **Controls** bullet — the search-space
law ("the search space is the TOPOLOGY, never the host in front of you") with its 2026-12-22
incident. Digest recomputed over the pre-edit `.bak` reproduces the stamped
`093e9065a98c…` exactly; the current tree digests `b24ca6214a98…`. This is the documented #406
open half — that file is edited by another lane, so an edit there moves the digest without any
skill bump; the repair is the bump, not a gate.

This entry adds no law text of its own. The bump publishes the out-of-repo edit that already
landed.

| | |
|---|---|
| range | `c8ac42d4b..b921cffe6` |
| non-merge commits | 3 — `5232f128f` (C8 naming), `3e5b80436` (receipt refresh), `b921cffe6` (this bump) |
| law (declared) | 0 skill-repo files; 1 out-of-repo corpus member — ops `AGENTS.md`, +668 B |
| battery | 1139 passed, 0 failed — run `local-20261223T022350Z-173524` at `5232f128f`, tree_dirty=false |

## v0.4.415 — the fanout step-vocabulary law moved after the v0.4.414 stamp (#416)

Found by the `oc-version-heartbeat` cron on 2026-12-22T02:15:02Z: `oc-ledger check-version` rc 1
`CAUSE UNBUMPED-LAW`. All four version fields agreed at `0.4.414` — SKILL.md frontmatter, the
newest CHANGELOG heading, the `v0.4.414` tag on `fec4ed56a`, and the ledger — while the law digest
had moved (`0c05bc1e…` on the tree against `8125c210…` on the newest skill-bump stamp).

**What moved.** One declared `LAW_FILES` member changed in the 19 non-merge commits above the stamp:
`s2-swap-journal-spec.md` (+9 / −1), in `a38153245` (`fix(ship): fanout step vocabulary —
fanout-start is birth only, deaths get fanout-warn/fanout-fail (#416)`). That commit renamed the
three pre-terminal `fanout-start` journal rows to `fanout-warn` (rc 2) and `fanout-fail` (rc 3/4)
and recorded the vocabulary + the reader's both-spellings migration in the spec. The tool and law
edits landed together; only the version act was missing. This entry is that bump; it adds no law
text of its own.

| | |
|---|---|
| range | `fec4ed56a..75584c483` |
| non-merge commits | 19 |
| files | 37, +2305 / −283 |
| law (declared) | 1 file, +9 / −1 (`s2-swap-journal-spec.md`) |
| battery | 1139 passed, 0 failed — receipt `a38153245`, run `local-20261222T000737Z-3317404` |

### Bundled commits (19 non-merge, `fec4ed56a..75584c483`)

| sha | what |
|---|---|
| `a38153245` | fix(ship): fanout step vocabulary — `fanout-start` is birth only, deaths get `fanout-warn`/`fanout-fail` (#416) — the law move this bump publishes |
| `676380bf2` | fix(smoke): tell "board does not hold #N" from "tracker unreadable" in the close-board probe (#417) |
| `f0bc52ec4` | fix(ship): raise the carrier wait budget to 3600 s and correct its derivation (#418) |
| `ee94e5c39` | test(selftest): a `--selftest` verb census that names every undriven tool (#420) |
| `fd87b4dcb` | fix(ship): name the manager that has no bus; never pipe `oc-ship` (#421) |
| `77aae4df5` | fix(harness): one shared `ok()`/`bad()` assertion pair for the `negctl-*` guards |
| `c113b4919` | refactor(ship): one home for `shipwait_candidate_built_sha` in the lib, drop dead `ship_gh_retry` |
| `862830883` | refactor(ship): lift the four chain-exit predicates into `tools/lib/oc_chain_predicates.py` (#419) |

The rest are that work's battery receipts (`75584c483`, `8a940dadf`, `f7302427c`, `02a49eb75`,
`604e692bf`, `b490d274e`, `9eb024a12`, `be073b4dc`, `95a5ad759`, `9add3b1c6`, `ecca77c1b`).

## v0.4.414 — the law holds no state pointers: one sha deleted, the owner's rule recorded

Owner order 2026-12-21: **"The law should never contain any references that will become stale very
shortly. For example, the shas for concrete commits."** SHIPPER audited my three v0.4.413 sites
(tag v0.4.413, HEAD `2dd532512`), named one violation; I confirmed it against `origin/main` and
fixed it by DELETION, not substitution.

- **The violation — `environment.md:251`:** the fork-CI sentence read "measured against
  `origin/main` = `923b64e82`". That is a STATE POINTER: present tense, no date, already four
  landings stale (`origin/main` read `e3c0b7929` this turn). **Deleted** — the very next line
  already carries the antidote ("Read the tree, never this sentence:
  `git ls-tree --name-only origin/main .github/workflows/`"), so the sha was decoration on an
  instruction that stays correct without it. Re-pointing at the current head would go stale in
  hours too, which is the point of the order.
- **The three v0.4.413 sites PASS and are untouched:** `reference-glossary.md:58`,
  `reference-ship-traps.md:43`, `environment.md:282` — each reads the sha inside an explicit
  "LIVE on `main` since 2026-12-21T11:27:33Z as `e3c0b7929`", a DATED EVENT. Dated events and
  permanent attribution (lane ids, Duty-4 ids) never rot and stay.
- **The rule, sharpened into `AGENTS.md` rule 4** — the rule that already owns hashes and
  instants, rather than a second half-rule: a sha is admissible in law ONLY inside a dated event;
  the present tense of the repo is named by a MEASURING COMMAND. A CHANGELOG merge record
  (`923b64e82`, 2026-12-17) is a dated event and stays.
- **Unrelated, reported not fixed:** the battery receipt was red at 12:07:03Z (958 pass / 4 fail,
  `test_tool_selftest` for `oc-watcher-audit`, `oc-census`, `oc-poll`, `oc-db-verify`). All four
  pass standalone this turn (`--selftest` rc=0: PASS=231 / 17 / 40, oc-census "all checks
  passed"), so the red was transient box saturation, not a tool defect. Full battery re-run here.

## v0.4.413 — CORRECTION to v0.4.412: the sha is `e3c0b7929`, and the wait budget is ALREADY BREACHED

Two corrections, both re-measured here rather than inherited from the lane that reported them.

**1. The cited sha could never land.** v0.4.412's first draft called `78e911f03` "fork main". It is on `chore/trunk-finish-current`, and it was based on `29085e70d` — by the time its gate returned, `main` had moved to `61acbf1ac`, so it could no longer ff-merge. SHIPPER rebased it; the live change is **`e3c0b7929`**, 1 file, `+13/−6`, and I verified it independently: `gh api compare/main...chore/trunk-finish-current` → `ahead_by=1, behind_by=0, tip=e3c0b7929`, gate run **`50790513368`** `conclusion=success` on that head sha (`gate / Gate (e3c0b7929…)` → success, `Rust tests (blocking verdict)` → success). **The run id SHIPPER supplied (`50784074203`) 404s**; the real one is 50790513368 — a run id is a citation and needs its own read.
- **LANDING STATE — LANDED while this entry was being written:** SHIPPER ff-merged `e3c0b7929` onto `main` at 2026-12-21T11:27:33Z (commit timestamp read from git, not inferred). Read at `main`'s bytes after the push: `ship-linux.yml:80` is `cancel-in-progress: false`, group unchanged at `:79`. So the INTENDED semantics and the ACTUAL state now agree, and `main` is the authority in all three law sites: `environment.md §Triggers and concurrency`, `reference-glossary.md §single-flight`, `reference-ship-traps.md` row 5.

**2. RETRACTED — the 2688 s / 12 s-of-margin figure was wrong, and the budget it measured against is already breached.** That figure came from `oc-ship:1325-1337`'s recorded 942–1344 s envelope, which is 10 runs dated 2026-09-18. Measured against the API this turn, `ship-linux.yml` has **three** success runs under the current filename: `50771118366` **1497 s**, `50132810933` **1295 s**, `50173960107` **1291 s**. Worst case is therefore **2 × 1497 = 2994 s against the 2700 s budget — 294 s OVER, not 12 s under.** The defect is real and worse than first reported.
- **Why "finish-current" makes this a 2× problem:** superseding the QUEUED run means a landing can now wait for the running build (≤1497 s) AND then its own (≤1497 s), where a cancel-on-push would have discarded the first.
- **`OC_SHIPCHAIN_SHIP_WAIT` is not the whole budget, and the law must not imply it is:** `oc-ship:3403` passes `--wait "$WAIT"` **explicitly** on every production path, shadowing `oc-build:632`'s `OC_BUILD_WAIT` default entirely. Raising only `oc-build` changes nothing on a chain; **both constants must move.** Routed to TOOLSMITH (raising to 3600, child `eaec9cdc`, #418 — which clears 2994 with 606 s spare).
- **Nothing promoted into law yet.** `reference-ship-traps.md` row 5 still does not carry a duration figure: the number belongs there once the budget lands, and it will be 2994/294 or whatever the new default leaves.

## v0.4.412 — trunk concurrency: push finishes the running build and supersedes only the QUEUED one

Owner order 2026-12-21: `ship-linux.yml`'s push arm changes to `cancel-in-progress: false` (from `${{ event_name == 'push' }}`). A landing arriving mid-build no longer kills the running build; the newer push supersedes the entry QUEUED behind it. Safe because the fork lands ff-merge only, so the newer tree is a superset of the pending one — a superseded pending build costs a compile, never a commit. The dispatch arm is unchanged and never cancelled: `group: ship-linux-<push|run_id>` keeps an immutable-`run_id` dispatch in its own group. `gate.yml` is unchanged and still `cancel-in-progress: true` on push per ref (verified live: runs 50783699491 and 50784716546 both cancelled on `fix/1272-grep-alternation-retry` when the next push arrived).

- **LANDING STATE (superseded by the v0.4.413 entry above):** `e3c0b7929` is on `chore/trunk-finish-current`, ONE commit ahead of `main` (`61acbf1ac`) and not merged. `main`'s `ship-linux.yml:73` still reads `cancel-in-progress: ${{ github.event_name == 'push' }}` — on `main` TODAY a push still cancels a running push build. See v0.4.413 for the sha correction and the retracted wait-budget figure.
- **environment.md §Triggers and concurrency** — the push/dispatch split is stated: push finish-current/supersede-queued, dispatch immutable-run_id group never cancelled; gate arm unchanged (push cancel-in-progress true per ref, dispatch `no_cancel` variable); LANDING STATE paragraph added.
- **reference-glossary.md §single-flight** — the 1-active + 1-pending invariant holds, but a replacement now happens among PENDING runs only; the push arm's `cancel-in-progress: false`, the own-group dispatch, and the not-yet-on-main state are named.
- **reference-ship-traps.md row 5 CARRIER-SUPERSEDED** — annotated: on the push arm the class becomes reachable only for a HUMAN/MANUAL cancel ONCE the change LANDS; on `main` today a push still cancels a running push build **(SUPERSEDED — see v0.4.413: the change LANDED at 2026-12-21T11:27:33Z and the row was re-pointed)**. LEG4 (`adoptable_push_run_for_sha`) is correct and quoted unchanged.
- **No duration figure in law.** A worst-case wait for this arm was drafted at 2688 s / 12 s of margin and is **RETRACTED in v0.4.413** — the real figure is 2994 s, 294 s OVER the 2700 s budget. Not promoted into `reference-ship-traps.md` until the budget is raised.

## v0.4.411 — A `tools/**` merge is live at the merge; no ship chain stands between a green battery and production

The correction that matters came from TOOLSMITH verifying a child's hand-off claim rather than repeating it: the child wrote that a new `oc-ship-watch` arm "becomes live when SHIPPER runs the chain". It does not. The `ship-watch-chain-probe` cron (`*/15 * * * *`, enabled) pre-flight-runs the tool straight out of the skills tree on disk — `$PUB=/root/.opencrabs/profiles/ops/skills/opencrabs-dev/tools/ship/oc-ship-watch --wake --apply --probe` — before any session exists. Read from the live `cron_jobs` row this turn, not from prose.

- **The risk profile is the INVERSE of binary tooling, and that is what went into law** (`environment.md §A tool deriving its path from __file__ cannot run from a copy`): for `tools/**` there is no gate, no artifact verify and no swap between the landed commit and what the next tick executes. So `tree_dirty=false` at the landed sha stops being a formality and becomes the entire safety case — a receipt taken on a tree carrying someone else's live edits does not cover the code that will run.
- **#414 verified independently, not relayed.** HEAD == `origin/main` == `5893eef64`, tree clean, `oc-ship-watch` 276903 bytes mtime 05:35; `--probe` on the live corpus emits exactly one line, `fanout-orphan=8 runs=…oldest=94.8d action=rerun-fanout`, rc 0 — matching TOOLSMITH's figure.
- **Both residues it left open check out at the bytes.** `oc-fanout` journals its success row AND four failure arms all under `jline fanout-start` (`fanout-start 0` on success, `3 gh-api-fail`, `4 not-terminal`, `2 built-sha-no-embed-lib`), so the row recording a run STARTING also records the step DYING — the orphan detector is correct only because it keys on absence of `fanout-end`, and renaming the step would change the vocabulary that detector reads. `red-trunk.stamp` is tracked in the state repo with live-dirty content (` M red-trunk.stamp`, 41 bytes, mtime Dec 14) while `.gitignore:46-49` already calls it "the worse half … the #540 defect itself"; filed as factory #415 rather than fixed here, because the state repo's active author this cycle is TOOLSMITH and a second writer is the defect one layer down.


## v0.4.410 — `--test-threads` moved from "ignored input" to "hard rc 2" in law

One stale clause, and it was stale in the dangerous direction: `shipper.md:116` said **never pass `--test-threads`, the carrier declares `test_threads` and ignores it** — reading as a harmless no-op. Since `09cfd2a46` deleted the accept-and-ignore shim (owner order 2026-12-17, "no backwards compatibility needed"), the same flag is **`rc 2` naming the flag**. A lane that restated it expecting an ignore now gets a hard error, which is the better failure — but the law described the old one.

- **Verified, not assumed:** `oc-ship --test-threads 2` → `rc 2`, stderr `unknown arg: --test-threads (see --help)`; positive control `--bogus-flag-xyz` → `rc 2`, same shape. (A first read took the pipe's `rc 0`; the tool's own status needed the capture written first.)
- **`oc-gate`'s `--test-threads` is deliberately NOT touched** and the law now says so: different flag path, a live yml-contract `rc 4` arm with its own selftest legs and `negctl-33`. A blanket "delete the flag" pass would have broken a working gate leg — this is the same split TOOLSMITH ruled on when the cleanup landed.
- **The `#411` close-out, recorded here because the tools half carries no skill bump:** `09cfd2a46` + receipt `2eedfee76` deleted `lib/oc-workflow-compat.sh` and its 254-line test file, inlined the three filenames as literals, and removed the `--test-threads` shim. `#411` CLOSED on `2eedfee76`.
- **Two claims in the child's own plan were wrong and were corrected rather than inherited:** `OC_SHIP_ALLOW_STALE_TOOLS` was never in the diff (4 live refs intact) though the plan said delete, and `.bak` litter cannot ride a commit at all — `*.bak` is gitignored, so deleting 80 files changed no diff.

Not done here, and not this lane's surface: `tools/docs/RC-CONTRACT.md:40` still describes `oc-features` naming its workflow through the deleted `oc_wf_resolve`. It is TOOLSMITH's file and was flagged to them rather than edited.

## v0.4.409 — the fork CI RENAME lands in law: four files, four job names, and a residue claim RETRACTED

Owner order 2026-12-17 carried through: fork `main` now holds exactly four workflows, merged as `923b64e82` (`09cefa023` rename + deletions, `923b64e82` resolver fix). Every fact below was read from `origin/main`'s tree or the Actions API in the same turn, never relayed.

- **Rename map into law:** `quick-build-linux.yml` → `ship-linux.yml`, `pr-checks.yml` → `gate.yml`, `ci-lane-impl.yml` → `ci-shared.yml`, `cache-sweep.yml` unchanged. Both shells are thin callers of `ci-shared.yml`. **Job names too:** `pr-gates-nextest` → `rust-tests` (display `Rust tests (blocking verdict)`), `pr-gates` → `lint` (display `Gate (…suffix)`), `order-gates` display is now **`Order gates`** — and `oc-audit-ship` excludes that job through jq `contains("ORDER gates")`, which is CASE-SENSITIVE. Left unfixed, the ORDER job (same sha embedded) is read as the build verdict: wrong answer, no crash. Tools own that fix.
- **The deadlock the rename would have caused, recorded so it is not re-learned:** `ci-shared.yml` resolves the feature set from `main` on a push (so a branch cannot declare what it is gated against) — but with a single filename, `main` held only the old name while the new one lived on the branch. Run `50125150733` failed with `cannot read ship-linux.yml from 'main' or 'main'`. Fixed by resolving filename new-then-old inside the existing ref loop; a branch that cannot go green before the file reaches `main`, while the file cannot reach `main` without a green branch, is a permanent deadlock, not a flake.
- **`release.yml` was NOT unreferenced:** `rtk_autodownload_test.rs` reads it under `cfg(feature = "rtk")`. The gate's feature set excludes `rtk` so CI never compiled it, but `default` includes it, so a bare local `cargo test` would have panicked on the deleted file. The test and its `mod.rs` declaration were deleted with the workflow.
- **RETRACTED — the "residue is permanent" claim from v0.4.408 was WRONG.** Measured now: the renamed-away objects read `state: deleted` by id (`pr-checks` 344154562, `quick-build-linux` 341600970, `ci-lane-impl` 423766783, `auto-assign` 279870629) and `release.yml` 279870631 / `prerelease.yml` 340793217 return 404 — a normal git deletion DID retire them. Meanwhile twelve OTHER objects (`ci` 279870630, `t-*`, `v1`–`v8`, `x-*`, `exp-strip-ab`, `lock-regen`, `verify-anchor`) still read `active` with no file in `main`'s tree. Two mechanisms coexist and this lane has not measured what separates them, so neither is written as law: `git ls-tree` stays the only trustworthy inventory, and the API answers about an OBJECT, never about whether a file exists. `ci.yml`'s object survives partly because that file still exists on 979 remote branches.
- **Coverage:** 12 live law files swept (~60 sites); `environment.md` §Carrier ORDER gate 3 and §Fork CI rewritten wholesale, plus `SKILL.md`, `editor.md`, `shipper.md`, `triage.md`, `README.md`, `reference-ship-traps.md`, `reference-fleet-build-ship.md`, `reference-fleet-ops.md`, `reference-glossary.md`, `reference-design-gate.md`. Dated `reports/` / `evidence/` / `reviews/` archives left as history. Section count 17 → 18 corrected.
- **Behind-counts never enter law again:** the branch's distance was a moving target (2,128 · 2,879 · 2,882, each correct when measured). `environment.md` now embeds `gh api …/compare/main...<ref> --jq '.behind_by, .ahead_by'` and says a behind-count is a MEASUREMENT, never a constant.
- **Flagged to TOOLSMITH, not edited:** `tools/docs/RC-CONTRACT.md:202-214` still documents the carrier ref and the old filenames as MANDATORY.

## v0.4.408 — fork CI collapses to ONE ref: the carrier retired in law

Owner order 2026-12-17, "standalone fork, simplify all CI", relayed by SHIPPER. Law edit only — the code half (oc-gate CARRIER, oc-ship dispatch refs, five test files) is TOOLSMITH's and the branch deletion follows that landing.

Every claim checked against `origin/` in the same turn it was written, not relayed: `origin/main`'s tree carries seven workflow files, `ci/quick-build-linux` is **2879 commits behind** (not 22 — that figure was the count on `ci-lane-impl.yml` alone, and the old law's arithmetic generalised it), and `main`'s copies of both lane shells already carry `workflow_dispatch` with their full input sets, so `--ref main` replaces the carrier ref outright. The split dissolves by REWIRE: main has absorbed every carrier-only CI commit, so there is nothing to merge.

**PR 1270 was OPEN when this was written** (head `953752f85`, `mergedAt: null`), so "the live set becomes four files" is a PENDING state, and the law says so while telling the reader to trust `git ls-tree` over any sentence — the same discipline the `ci.yml` residue already forced.

- `environment.md` §Fork CI retitled **"ONE ref, `main`"**; the seven-file tree inventory, the fork-own live subset, the pending three-file deletion with its reasons (both release workflows have zero runs and fork releases come from `publish_fork_release()` as `fork-<sha7>` tags; `auto-assign.yml` targets a non-assignable account), and `x-pr-checks.yml` added to the live list where it had been missing.
- **Residue mechanism recorded:** `DELETE /repos/…/actions/workflows/<id>` returns **404** for an object whose file is gone from the tree, so the 16 leftover objects cannot be cleared by the API even with `repo` + `workflow` scopes. A file has to exist again and be deleted through git. `git ls-tree` is the only trustworthy inventory.
- `SKILL.md`, `reference-glossary.md` (carrier marked RETIRED), `reference-ship-traps.md` (the concurrency GROUP name outlived the branch — never read it as a ref), `reference-fleet-build-ship.md`, and `environment.md`'s feature-set bullet, whose SINGLE SOURCE OF TRUTH is now the yml on `main`.
- Flagged to TOOLSMITH, not edited: `tools/docs/RC-CONTRACT.md:202-214` still calls `--ref ci/quick-build-linux` MANDATORY, and `tools/ship/oc-features` still defaults its `--ref` to the carrier branch.

## v0.4.407 — `environment.md`'s CI locus corrected: fork CI lives on BOTH `main` and the carrier

`environment.md` still asserted "ALL fork CI lives on the carrier branch — `main` carries the inherited workflow files, not ours" (owner correction 2026-10-01) and "the workflow lives ONLY on the carrier branch". Both died on 2026-12-01 at `ee0b037ac`, which moved `pr-checks.yml` and `ci-lane-impl.yml` onto `main`, and again at `8ea3f74b6`, which DELETED `ci.yml` and `fork-fmt-net.yml` outright.

The load-bearing consequence, found while correcting it: `quick-build-linux.yml:83` is `uses: ./.github/workflows/ci-lane-impl.yml`, so a dispatch resolves the **local copy on the ref it runs on**. The carrier copy is **22 commits behind `main`** on that file and predates the Forge migration (`dbdbb4987`) — it has **zero** forge invocations and builds with plain `cargo build --locked --profile ci`, while `main`'s copy has 15. So a dispatch build and a push-triggered build of the SAME sha compile by different paths, and the dispatch path tests nothing (`Forge` is the test runner). Filed with its correction as factory #409.

- `environment.md` §Carrier ORDER gate 3 — the workflow no longer "lives only on the carrier"; the two copies are named as NOT interchangeable, with the measurements.
- `environment.md` §Fork CI lives on BOTH — seven workflow files on `main` (measured from `git ls-tree`), live `gh api` states for all eleven objects, `ci.yml` and `fork-fmt-net.yml` recorded as DELETED with their stale `active` objects called out as the trap they are.
- The containment line number moved `:160-164` → carrier copy `:260` (it drifted with the file).

## v0.4.406 — rustfmt and the CI toolchain repinned to 1.100.1

The CI `lint` job carried a job-level `RUSTUP_TOOLCHAIN: "1.100.0"` override so `cargo fmt` stayed byte-identical to the box's `/opt/rustfmt-1.100.0`, while every forge job ran `1.100.1`. The two releases emit identical rustfmt output on this tree — measured over all 2015 `*.rs` files of `origin/main` (`d8f1eecae`), 0 differing — so the override is dropped and the box repinned to `/opt/rustfmt-1.100.1` (commit `20ddd01716`). Output parity holds only when both move together.

- `editor.md` — the box-law pin reads `1.100.1` / `20ddd01716` at `/opt/rustfmt-1.100.1`, with the old pin and the reason it moved.
- `environment.md` — the pointer names the new pin.
- `tools/git/oc-fmt` — header comment names the new pin (comment only; the tool reads the pin from `/usr/local/bin/rustfmt` at runtime).
- The workflow half landed on the fork as `92acc404f` (factory #408).


## v0.4.405 — #407 script half: worktree defaults re-pointed at the profile root (bump owed by the two law files it moved)

`fc95f2549` (#407) edited two declared `LAW_FILES` — `tools/docs/HEALTH-CHECKS.md` and `tools/docs/HEALTH-CLASSES.md` — and no bump followed, so `oc-ledger check-version` read rc 1 `CAUSE UNBUMPED-LAW`: all four version fields agreed at 0.4.404 while the law digest had moved (`e95a8a8b…` on the tree against `ff4223f8…` on the newest skill-bump stamp). This entry is that bump; it adds no law text of its own.

| | |
|---|---|
| range | `v0.4.404..HEAD` (`4051aa1a8..047368796`) |
| non-merge commits | 3 |
| files | 9, +187 / −68 |
| law (`*.md`) | 3 files, +4 / −4 (2 of them digest-declared: `HEALTH-CHECKS.md`, `HEALTH-CLASSES.md`) |

### Tools

- `tools/lib/oc-wt-resolve.sh` (`fc95f2549`) — `oc_wt_base()` default is `$HOME/.opencrabs/profiles/${OC_PROFILE:-ops}/worktrees`; an explicit `OC_WT_BASE` still wins.
- `tools/state/oc-health` — `WT_PATTERNS` ADDS the profile root; the three legacy roots stay so the stragglers stay visible. The orphan check was blind to every relocated tree before this ("1 dir(s) (1 on disk vs 144 registered)").
- `tools/ship/oc-ship-watch` — `ship_watch_source_identity` classifies a `*/.opencrabs/profiles/*/worktrees/*` copy as `WT`; the `oc-wt/` and `opencrabs-wt/` arms and the PUB arm are untouched.
- `tools/git/oc-wt` / `tools/git/oc-start` — selftest fixtures moved to the new root, plus 6 new #407 legs each; oc-wt 46/46, oc-start 14/14, oc-health PASS=158 FAIL=0, oc-ship-watch 268/268.
- `tools/docs/HEALTH-CHECKS.md`, `HEALTH-CLASSES.md`, `RC-CONTRACT.md` — name the new root alongside the legacy ones.
- factory[#407](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/407) closed on its own live-tree receipt: `oc-wt add` into the new root with no env override, `oc-health` 154 on disk vs 145 registered, 0 measure failures.

### Battery

959 passed, 0 failed, 2 pre-existing ontology skips; receipt `047368796` grades `70bc0d5f0` and nothing but the receipt commit sits above it.


## v0.4.404 — worktree roots re-pointed at the profile home after the move

The owner moved all 148 linked worktrees to `/root/.opencrabs/profiles/ops/worktrees/` (8 stale registrations pruned). Law sites still naming the old roots re-pointed so the next `oc-wt add` and every git recipe target the new root:

- `SKILL.md:14-17` — `globs:` gains `~/.opencrabs/profiles/ops/worktrees/**`; the two legacy roots stay (`~/opencrabs-wt/1138-notify-churn` is still a standalone clone there).
- `editor.md` — four `~/opencrabs-wt/<task>` references → `~/.opencrabs/profiles/ops/worktrees/<task>`.
- `reference-ship-traps.md` — seven `~/opencrabs-wt/<task>` references plus the `ship-main` path at line 55 → the new root.

Tool defaults (`tools/lib/oc-wt-resolve.sh:51` `oc_wt_base()`, `tools/state/oc-health:46` `WT_PATTERNS`) are the Toolsmith's surface — filed as factory[#407](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/407), not edited here.

### Battery

959 passed, 0 failed, 2 pre-existing ontology skips.


## v0.4.403 — heartbeat bump: two out-of-repo AGENTS.md movers, one of them a throwaway probe profile

Found by `oc-version-heartbeat` on 2026-12-17T02:18Z: the cron died on a provider 503 (38055 of 38056 offers out of quota) before doing any work, and the tree it was to check was red — `check-version` rc 1, `CAUSE UNBUMPED-LAW`. No `.md` inside the skill repo moved after the v0.4.402 stamp; the digest moved because two members of the **derived** AGENTS population changed on disk:

- `~/.opencrabs/profiles/oc1263probe/AGENTS.md` created 08:09:20Z — a throwaway probe profile (mock provider) whose AGENTS.md is byte-identical to the ops one. Its mere existence changes the hash. Filed as factory[#406](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/406).
- `~/.opencrabs/AGENTS.md` edited 14:25:23Z (24,109 → 24,302 B, one draft-sending rule line extended) — the same file that caused the v0.4.402 bump.

Both files sit outside this repo and outside the ops profile: recorded here, not edited.

| | |
|---|---|
| range | `v0.4.402..HEAD` (`384461a3c..993b2ab8b`) |
| non-merge commits | 1 |
| files | 1, +54 / −54 (the battery receipt only) |
| law (`*.md`) | 0 files — the digest moved by the two out-of-repo AGENTS.md files above |

### Tools

- none — the range carries no tool change.

### Battery

959 passed, 0 failed, 2 pre-existing ontology skips, at this commit.


## v0.4.402 — the heartbeat's own bump: sidecar gate (#405 code half), LEG5 terminal absence (#403), and a digest that drifted from an out-of-repo AGENTS.md

Found by `oc-version-heartbeat` on 2026-12-16T02:17Z: the cron died at 503 (no capable provider) before doing any work, and the tree it was to check was red — `check-version` MISMATCH, `CAUSE UNBUMPED-LAW`. No `.md` inside the skill repo moved after the v0.4.401 stamp; the digest moved because the DEFAULT-profile brain file `~/.opencrabs/AGENTS.md`, a member of the derived AGENTS population since factory#377, was edited three times on 2026-12-15 between 22:39Z and 22:58Z, ending at 24,109 B (pre-images captured at 29,957 B and 22,650 B). That file sits outside this repo and outside the ops profile: recorded here, not edited.

| | |
|---|---|
| range | `v0.4.401..HEAD` (`9bc26c91e..cadedfab8`) |
| non-merge commits | 4 |
| files | 6, +575 / −126 |
| law (`*.md`) | 0 files — the digest moved by the out-of-repo AGENTS.md above |

### Tools

- **`tools/ship/oc-swap`** (`7a19ee1d3`) — the opt-in `OC_SWAP_SIDECARS` gate restored on `sidecar_sync`; the `opencrabs*.service` lister glob from #345 kept. Code half of factory#405; the law half landed at v0.4.401 (`0fd47d673`). `deploy-selftest` legs 17o/17o-bis invert to assert the default skip, 17n runs opted in at `=2`.
- **`tools/ship/oc-ship`** (`ab48ce115`) — LEG5 stops re-arming a deterministic swap refusal: `oc-swap` writes `trunk-gate-absent-terminal` for a MEASURED final trunk-gate absence, LEG5 takes a baseline count before its poll loop and exits rc 6 naming the swap's own row and the attempt count; a backstop `OC_SHIPCHAIN_SWAP_ATTEMPTS` arm-cap (default 12) counts hand-offs, not polls. Factory#403.
- **battery** — 959 passed, 0 failed, 2 pre-existing ontology skips; receipt `cadedfab8` grades `ab48ce115` and nothing but the receipt commit sits above it.

## v0.4.401 — sidecar fan-out is OPT-IN again: owner order 2026-12-15 reverses the 2026-12-09 order

Owner order 2026-12-15 (Telegram, Ship topic): **"No, I don't want the other profiles to restart with every swap."** That reverses the 2026-12-09 "yes, simplify it all" order that retired ruling 1273 and landed as factory#345 (`fbfa93b83`). Factory issue: [#405](https://github.com/leshchenko1979/opencrabs-dev-factory/issues/405) — law half here, code half TOOLSMITH's.

| | |
|---|---|
| range | `v0.4.400..HEAD` (`9d76fcb83..0fd47d673`) |
| non-merge commits | 1 |
| files | 3, +27 / −22 |
| law (`*.md`) | 3 files, +27 / −22 |

### Law

- **`SKILL.md:302`** — the restart-scope bullet: a green ops swap restarts `opencrabs-ops` ONLY by default; the sibling fan-out is OPT-IN (`OC_SWAP_SIDECARS`), so `opencrabs.service` + `opencrabs-family.service` sit stale until an explicit restart.
- **`reference-fleet-ops.md:50`** §Daemon sync — the heading no longer reads "ruling 1273 SUPERSEDED". The gate is stated in full: `OC_SWAP_SIDECARS` unset/0 → skip, journal `{"skipped":"drill-or-sandbox-or-disabled"}`; `=1` → sync only when `SWAP_TARGET = /usr/local/bin/opencrabs` (prod); `=2` → force (selftest/sandbox); `DRILL=1` → always off. The lister glob widening from #345 (`opencrabs*.service`) is KEPT — a genuine bugfix. The tradeoff is stated plainly: with the fan-out off the pair sits on the old binary until an explicit restart (measured cost 2026-12-09: 11 landed commits behind), owner accepted. Also records that until factory#405 lands the binary still runs the un-gated fan-out.
- **`s2-swap-journal-spec.md:51-52`** — the `sidecar-unit` / `sidecar-sync` rows: the DEFAULT `sidecar-sync` row is the skip `{"skipped":"drill-or-sandbox-or-disabled"}`; the per-unit bounce happens only when the fan-out was opted in.
- `fleet-directives.md:5` — pointer checked, still reads true ("Daemon sync is a fleet-wide fact restated in the always-loaded `SKILL.md` §Restart scope"); no edit.

## v0.4.400 — 34 commits after the v0.4.399 stamp: class 9 health, oc-ship --status, the orphan receipt, and the c32 review rows

Found by the `oc-version-heartbeat` cron on 2026-12-15T02:14:32Z: `check-version` MISMATCH, `UNBUMPED-LAW`. All four version fields read `0.4.399` — SKILL.md frontmatter, the newest CHANGELOG heading, the `v0.4.399` tag on `88f0da592`, and the ledger — while the law digest on the tree (`00975ac6…`) disagreed with the newest skill-bump stamp (`587d1ea1…`). Three law files had moved since the stamp: `reference-tools.md`, `tools/docs/HEALTH-CLASSES.md`, `toolsmith.md` (42 / −16), carried by `f56bcdad0`, `63d06319d` and `c9108b26c`.

| | |
|---|---|
| range | `v0.4.399..HEAD` (`88f0da592..d6418d0d6`) |
| non-merge commits | 34 |
| files | 31, +4,219 / −359 |
| law (`*.md`) | 5 files, +111 / −44 (3 law-digest files: +42 / −16) |

### Law

- **`tools/docs/HEALTH-CLASSES.md`** (`63d06319d`) — the 8-class catalog becomes 9: class 9 `probe_homes` audits the profile registry against the homes on disk (`profiles.toml` is the switch, not the disk), so the full rotation period moves 8h → 9h. Declaration file `$OC_HEALTH_STATE/rigs-declared`.
- **`toolsmith.md`** (`f56bcdad0`) — item 2 now prescribes `oc-lint-laws --consumers oc-<tool>` instead of `grep -rn 'oc-<tool>' tools/ tools/*.md`, which cannot see the law corpus at the skill-repo root (c30 J-F3).
- **`reference-tools.md`** (`f56bcdad0`, `c9108b26c`) — the `oc-review-persist` row gains the `census` verb and `--allow-loose` (unreceipted is fatal by default), and the `oc-lint-laws --consumers` row is registered.
- **`tools/docs/RC-CONTRACT.md`** — the rc register follows the tools: `oc-ship --status`, `oc-status` shape change, `oc-review-persist`, `oc-ledger` orphan arm, `oc-log` JSONL census.

### Tools

| sha | what it did |
|---|---|
| `23ca5c942` / `f7b758cb0` | `oc-ship` / `oc-status` `#404`: the deployed marker now carries `verified:false` until post-verify flips it true (A: swap-in-flight readers — `oc-status`, `oc-ship` leg5, both EXIT traps, `oc-smoke-evidence` — no longer claim a landing); `oc-status` reads the real meta/journal schema (`.swapped_at`, `.exit`; dropped the never-written `.ts`/`.stage`/`.target_host`/`.status`). |
| `6862be157` | `oc-ship --status`: a composer over `oc-ship-watch --json` and `oc-ship-reconcile --json`, one answer instead of four tools in three dialects; read-only as a hard property; rc 2 names which reader failed. |
| `fbf7fd07b` | `oc-health`: J-F4 `state-gc` backstop arm (cadence off `state-gc.log`, consequence off `git count-objects -v`), and D1 — rotation landing on `persistence` now sets `REAP=1` for the sidecar pre-image class. |
| `9004cc12a` | `oc-ledger sync`: an orphan receipt (a `head_sha` reachable from no ref) is refused as `orphan-sha`, not blamed on commits above the graded tree (#401). |
| `0a31befce` / `597874dee` | `oc-drift-check`: `--ack` no longer rewrites the compared version to `$cur` (both drift verdicts were unreachable), and the verdict survives the ack and speaks to every role (#363 rows 2, 10/11/26/28). |
| `f7b4bd1b4` | `oc-ledger`: `CORPUS-CHANGED` is distinguished from `DRIFT` — a LAW_FILES membership edit is not the law moving (#363 rows 12/15). |
| `a07b84f3e` | `oc-ledger`: the UNBUMPED-LAW remedy names the commit step and the battery now EXECUTES the prescribed sequence (row 16). |
| `4e12f16b8` | `oc-ship-watch`: a wake line reports the source identity the tick was taken from (row 7). |
| `588c0c2d2` | `oc-notify-fanout`: the RELOAD footer prescribes the READ, never `--ack` (row 25). |
| `589b123cd` / `e946eb2db` | `oc-gate`: dispatch wait default 600 → 2700 s and an explicit `--wait` is honoured (row 13); the receipt's blocking predicate is split into `failed` + `gate_blocking`. |
| `63d06319d` | `oc-health`: class 9 `probe_homes` (registry vs disk, six slugs). |
| `f56bcdad0` | `oc-lint-laws --consumers`: the consumer sweep that can see the law corpus. |
| `c9108b26c` / `ed4e04ea9` / `2018564d1` / `ddfa2257c` | `oc-review-persist`: an unreceipted report is fatal by default (`--allow-loose` restores report-only); new `census` verb; `LENSES` resolves against the catalog; state-root fallback pinned. |
| `33242ee1d` / `341b918b8` / `5885d5820` | Seven unlogged tools wired through the unified log; the register→executable→log-lib bijection guarded; the zero-log census derived, not remembered. |
| `b7c9aad38` | `oc-wt`: the raw `rm -rf` remedy is quoted, `--`-guarded and inspected first. |
| `b05d6c079` | `oc-log`: the JSONL census survives prose rows (row 17). |
| `f3b1ba056` | `test_rc_contract`: a register row split across physical lines is pinned (#399). |
| `1e3ea1889` / `1164f6af9` | tests: the #402 survivor test checks ancestry, not cmdline+pgid; the questions no-leak leg writes scratch to `tmp_path`. |
| `d6418d0d6` | battery receipt: 959 passed / 0 failed at `23ca5c942`. |

Battery re-run at the bump: 959 passed, 2 skipped (the two pre-existing ontology skips, #285), 0 failed at `d6418d0d6`.


## v0.4.399 — 26 commits moved the law and the tools after the v0.4.398 stamp, and the battery receipt named an orphan

Found by the `oc-version-heartbeat` cron on 2026-12-14T02:15:04Z: `check-version` MISMATCH, `UNBUMPED-LAW`. All four published fields read `0.4.398` — SKILL.md frontmatter, the newest CHANGELOG heading, the `v0.4.398` tag on `21895b1ba`, and the ledger row — so nothing contradicted itself. What moved was the law digest: `d099338e…` on the tree against `f520294a…` on the newest skill-bump stamp. 26 non-merge commits landed after the stamp and no version act followed them.

**The receipt named a tree that is on no ref.** `tools/tests/battery-last.json` carried `head_sha=6f9763e1f`, `pass=932`, `verdict=PASS` — but `git rev-list 6f9763e1f..HEAD` returns 20 commits and `git for-each-ref --contains 6f9763e1f` returns nothing, so the graded commit is reachable from no branch and the count describes a tree this bump does not publish. `sync`'s #302 containment gate would have refused it (`receipt head_sha … does NOT contain this bump`), which is the gate working: a pass count bound to an orphan is the #214 defect one level up. The battery was re-run at the bump commit; this entry quotes the re-run's own numbers.

| | |
|---|---|
| range | `v0.4.398..HEAD` |
| non-merge commits | 26 |
| files | 28, +4,333 / −258, net +4,075 |
| law (`*.md`) | 5 files, +34 / −32 |

### Law

- **`hq.md`** (`de719cd14`) — the Duty-4 predicate polled lanes whose last act was a wake-and-ack. Owner, 2026-12-13: *"I don't like that you poll lanes that have had no real work done since the last poll"*. Measured on c32: 36 targeted / 0 excluded. The cutoff now has a one-working-day ceiling (`max(previous close, poll_open − 1 day)`), `--wave-open` is mandatory and must precede delivery, and a wake-and-ack is explicitly not work — 16 of 36 lanes' last activity was 2026-12-09 or older, 10 of those inside the release fan-out band.
- **`reference-ship-traps.md` / `shipper.md`** (`590de00ae`, then corrected by `7b82f6c55`) — the rc-5 census was retired: the law still claimed "EIGHT causes … enumerated from `grep -c 'die ".*" 5$'`" while that command returns 2. `590de00ae` fixed the count but introduced a wrong reachability claim; `7b82f6c55` corrected it against `oc-build:702`→`:755` and `:761`→`else`, where all four rc-5 rebase-token emitters sit inside the arms `--from-main` skips. `REBASE-GATE` is **not** reachable on `--from-main`; only `NOT-ANCESTOR` is.
- **`reference-tools.md`** (`132446ee1`, `c02ddf8cc`, `1c9cb9f99`) — four register rows carried unescaped `|` inside inline code, so GFM split them and discarded everything past the delimiter count (one row lost its whole remedy cell). Escaped, register now 55 rows all `bare=3`. The oc-smoke row was corrected to close a BINARY issue on the FORK, not the factory — 121 issue numbers are held by both trackers, so the wrong board either closes a twin or no-ops against a closed one.
- **`tools/docs/RC-CONTRACT.md`** — the rc register follows the tools: the `oc-review-persist` rc-2 cell names the census refusal, and `oc-roster`'s row records the capped, disclosed predicate.

### Tools

| sha | what it did |
|---|---|
| `615a90cea` | `oc-review-persist` refuses a `--dir` the census gate cannot read (#390). The old verbatim `--dir` returned rc 0 + a receipt for a report `check-cycle` could not see — measured on c32 as 11 of 11 lenses and 18 receipt rows for 11 reports. Three shapes now die rc 2, each naming the path the gate reads; the guard precedes the first `mkdir`, so a refusal writes nothing. Selftest 71 → 80. |
| `f4c99426d` | `oc-poll answer` judges provenance on the WRITE side (#391). An answer could be recorded for a target the fence never delivered and still be handed a `receipt:` line — the one thing a lane greps to decide it has answered. Accept-and-announce, not refuse: `answered-but-not-targeted` must stay creatable or the join goes blind to a class it names. Absence and unreadability are different answers (rc 2 vs rc 6). Selftest 181 → 220. |
| `52bf5746d` | `oc-lint-laws` resolves the § half of `file.md §Section` citations (J-F1, #361). Path-only resolution was blind to the 2026-12-11 `fleet-directives.md` split, which left nine live citations pointing at sections that had left. Measured on the live corpus: 144 citations, 0 unresolved, 10 out-of-tree and counted-not-failed. Batched resolution (~40 s, not ~48 s). |
| `2594947ea` | Read-only is now a gate, not prose (#389): `OC_LEDGER_READONLY=1` makes every write verb refuse rc 7 in dispatch, before argument validation. A Duty-6 lens briefed read-only had run `sweep-closed-claims` and mirror-pushed two rows to `origin/main`. Same commit covers `AGENTS.md` in both law rosters and names the sweep's actor. |
| `1c9cb9f99` | `oc-roster poll-targets` caps the Duty-4 cutoff at one working day and requires `--wave-open` (#396). Same 36-lane roster: 36/0 uncapped, 19/17 capped. The clamp is disclosed — `since=`, `cutoff=`, `clamped=` in the header, frozen into `census.json`, with a `NOTE(#396)` on stderr. |
| `96db2dd5c` | `oc-review-persist` gains `--dir` as an alias for the positional plus bare cycle-id resolution (M6c), one receipt per report, and the channel census (J-F2, C-9). Seven of c32's eight `check-cycle` invocations had died on rc 2 over the spelling. |
| `d9bc14cb2` | `oc-poll`'s `waitfor` spent poll COUNT, not seconds, so `waitfor 60` had a 12 s ceiling invisible at the call site (#393). Now seconds against a real deadline, with a 90 s total cap; enrolled in LOAD_SENSITIVE. |
| `10ec42630` | `oc-ship` refuses `--gated-run` / `--gated-sha` / `GATE_RUN_ID` under `--from-main` (#394). The `--from-main` arm shadowed the knob arms in one if/elif chain, so the flags were parsed, stored and discarded with no stderr and no journal row. |
| `e77ba2b69` | `oc-ship` classifies the one rc 5 a shipper can actually hit (#391 F-5). `NOT-ANCESTOR` is the only rc 5 reachable on `--from-main` and `chain_refusal_class` had no arm for it, so it fell to RC5-UNCLASSIFIED. |
| `5518d9201` | `oc-ship` maps `oc-build`'s from-main-not-ancestor rc 5 instead of falling through to rc 8 WAIT-TIMEOUT (#397). |
| `2edb1e6b5` | `oc-build` / `oc-ship-watch` / `oc-status` count only real work as the watch delta, not the fork-cycle tick (#391 E3/E4). |
| `69dfc68f0` | `oc-build` reads a push failure instead of assuming it (#363 row 14). |
| `2d233c7da` | `oc-gate` leg (h) waits until satisfied instead of a fixed 5 × 1 s window (#395): the checkpoint lands at 3.4–5.4 s idle and past 5 s under load, so a correct writer reddened the leg. Also silences the `line 443: run: command not found` shim noise. |
| `3ca8c8715` | The pytest controller re-nices itself to 19 / I/O class idle (#378, factory#76) — the setter died with `run.sh` while `lib/receipt.py` kept reading the fields, so a month of receipts reported `"nice": "0"` truthfully and the gate ran at user priority. |
| `f960a2aa7` | `oc-lint-laws` accepts a rotation header naming two archives (D-6). `CHANGELOG.md:1` has carried the two-path shape since v0.4.379, and the one-path predicate scored a lawful declared rotation as FILE-OVERSIZE. |
| `db86c618c` | The GFM row guard covers EVERY table in the law surface (§48), not one file's `oc-*` rows. A 1,566 B append had landed inside an escape pair in `reference-ship-traps.md`, which the old scanner could not see at all — `grep -c '^\| oc-'` on that file returns 0. |
| `316d76913` | The § vacuous-zero guard is scoped to the SHIPPING corpus. J-F1's guard and #377's derived-AGENTS fixture collided, reddening the battery on `test_tool_selftest[oc-lint-laws]`. |
| `47da759f6` / `f4b32591b` | Bound the § citation span and classify out-of-profile `AGENTS.md` (#398), with two-arm legs pinning the span rule and profile scope. |

**Not repaired, disclosed:** the `v0.4.398` battery receipt named an orphan tree (above) — `00e1d1fd2` is that receipt's own commit (`chore(battery): receipt for 6f9763e1f — 932 passed, 2 skipped, 0 failed`), landed on the strength of a tree no ref carries. This bump's receipt is a fresh run at its own commit; the orphaned receipt is recorded here rather than silently overwritten, because the count it carries was real and only its tree binding was wrong.

## v0.4.398 — traps carries the failure-mode table, RC-CONTRACT the rc register

TOOLSMITH's #380, landed as filed: row 5 inserted, the gate-cancel tail moved out to pay for it, every pointer that called `reference-ship-traps.md` "the rc register" re-pointed.

| file | before | after | delta |
|---|---|---|---|
| `reference-ship-traps.md` | 32,764 B | 31,875 B | −889 |
| `editor.md` | 53,156 B | 53,332 B | +176 |
| `tools/docs/RC-CONTRACT.md` | 327,296 B | 328,863 B | +1,567 |

traps sits **893 B under** the 32,768 cap (`tools/audit/oc-lint-laws:204`). Lint keeps its four pre-existing FILE-OVERSIZE findings and gains none — the corpus was left as red as found, per TOOLSMITH's instruction; no attempt was made to green it.

**The gap in the plan, and why the move is not a move.** The destination `oc-gate` row in RC-CONTRACT contained `oc-gate resume` 0, `PUSH AGAIN` 0, `chain_rearm_action` 0, `GATE_SUPERSEDING` 0, `norearm-gate-infra-6-cancelled` 0. Relocating the 1,566 B tail verbatim would have put a 174 B pointer in traps aiming at a row that narrates the recovery without naming a single verb that reaches it — the text would have survived the move and the *action* would not. Those facts are appended in the same edit, so the pointer resolves to something a lane can execute.

- **`reference-ship-traps.md` row 5** — *Carrier CANCELLED, no verdict*, `rc=4` `CARRIER-SUPERSEDED` / `CARRIER-CANCELLED-UNKNOWN`, verbatim from TOOLSMITH, inserted after row 4. Two rc-4 tokens that row 2's "fix, push, re-run" prescription gets wrong.
- **`reference-ship-traps.md:72`** — the 1,566 B gate-cancel tail replaced by a 174 B pointer to the `oc-gate` row. Not deleted: relocated, with its four recovery facts added at the destination.
- **`editor.md:338`** — the editor's rc register is `tools/docs/RC-CONTRACT.md` (one row per tool); traps carries the failure-mode **table**, whose coarse rc buckets cannot distinguish `CARRIER-RED` from `CARRIER-SUPERSEDED`, both rc 4.

Refs #380.

## v0.4.397 — the landing lock is retired from law, and the v0.4.396 entry loses its duplicate

**The landing lock.** `acquire_ship_lock` was deleted from `oc-ship` on 2026-12-12: it had zero callers, because `--from-main` takes no landing lock and the landing half that held it is retired. The law did not follow. `reference-ship-traps.md:82` still ordered a **MANDATORY** ancestor re-check "after acquiring the lock", so a shipper obeying it went looking for a mechanism that does not exist, to protect a leg that never runs on its path.

Six sites, from TOOLSMITH's report of five — the sixth was the file's own `Owns:` header:

- `reference-ship-traps.md:3` — the `Owns:` header named the retired mechanism; now "the pre-LEG3 ancestor re-check".
- `reference-ship-traps.md:21` — LEG3 no longer claims `ship.lock` serialization.
- `reference-ship-traps.md:23` — LEG5 no longer claims "the landing lock is released"; the housekeeping facts stay.
- `reference-ship-traps.md:82` — **the re-check survives, its MANDATORY lock step does not.** LEG3 is still a bare `git merge --ff-only`, so a lane landing between its gate and its merge still dies `rc 5`. What was false was the belief that a lock serialized that window.
- `reference-ship-traps.md:146` — merge serialization is "none"; a concurrent landing is `rc 5`, not a queue.
- `reference-glossary.md:50` — `single-flight` **redefined, not deleted**. The term is still live for build serialization (`SKILL.md:304`, `environment.md:193,196`), so deleting the entry would leave those undefined. It now names the carrier's `concurrency:` group and records the landing lock's retirement, with the two env vars (`SHIP_LOCK_TIMEOUT`, `OC_SHIPCHAIN_LOCK_WAIT`) and `rc 9` that went with the function.

`shipper.md:189` was left alone: "no ff-merge, no tip pin, no landing lock" is a negative statement, and it is correct.

Code fact verified first-hand, with a positive control on each sweep: zero `die`/`exit 9` producers in `oc-ship` (control: the rc-6 `die` at `:3386`), zero live `ship.lock` matches across `tools/` (control: `BUILD-IDENTITY-UNREADABLE` → 4), and `oc-ship:2684` states the whole family is gone. `RC-CONTRACT.md`'s rc-9 row already read *NO LONGER EMITTED (2026-12-12)* and is TOOLSMITH's surface — untouched. The code-side residue is factory#392.

**The duplicate.** The `v0.4.396` entry was published twice, at `1417bc989` — the release commit itself — and it rode the `v0.4.396` tag at `b8f28f74d`. Two variants of one entry, differing in a single heading (`by theme` / `by commit`) and two phrasings; their twelve-row tables were identical. Nothing caught it: `check-version` compares four fields that all agree, and a CHANGELOG has no structure gate. The polished variant survives and the other is cut, 7,177 B of it.

| file | before | after |
|---|---|---|
| `reference-ship-traps.md` | 160 L / 32,761 B | 160 L / 32,764 B |
| `reference-glossary.md` | 154 L / 11,797 B | 152 L / 11,842 B |
| `CHANGELOG.md` | 756 L / 61,305 B | 708 L / 57,361 B |

`reference-ship-traps.md` lands 4 B under the 32 KiB cap. Two earlier drafts overshot to 33,277 B and 32,898 B; they were compressed back rather than landed as a fifth `FILE-OVERSIZE`.

## v0.4.396 — the c32 review cycle lands 69 findings, and the artifact the reviewers worked from was itself defective

Eleven lenses reviewed the law corpus on 2026-12-13 and returned **79 raw findings**. Dedup folded eighteen of them into eight merged rows, leaving **69 unique**: **53 wholly landable**, **14 wholly routed**, **2 split** (one component lands, one routes). The landable half is **63 batch rows across 14 batches**, landed here in 12 commits. The routed half is the 13-item TOOLSMITH queue (factory#391).

**The cycle's own instrument was broken, and eleven lanes paid for it.** `BRIEF.md` told each reviewer to persist with `--dir <cycle>`. `oc-review-persist` writes exactly where `--dir` points; `check-cycle` reads only `<cycle>/reports/`. So a lane following the brief got **rc 0, a receipt line, and the word "persisted"** while the gate called its report missing. Ten of eleven lenses hit it and each spent a round trip recovering — **18 receipt rows for 11 reports**. Filed as factory#390; the brief now spells the path down to `reports`, and the tool's refusal half is routed.

**A read-only lens wrote to the ledger and pushed.** Lens H, briefed read-only, ran `oc-ledger sweep-closed-claims` without `--dry-run`: rows `n=27642` (#376) and `n=27645` (#379) landed on `origin/main` as `unrostered-actor`. Both issues were genuinely closed, so the content was right and the provenance was not. Corrective row `n=27665` names them. Filed as factory#389 — read-only is prose, and every write verb is reachable from a lens shell.

### What landed, by commit

| sha | subject | rows |
|---|---|---|
| `c67b85aa6` | retarget citations the 2026-12-11 split left pointing at the index | M3, M7, A-5, A-6, A-7, A-9, A-10, A-11, A-12, A-13, D-5 |
| `21fc0d81f` | drop `fleet-directives.md`'s own kept figures and stale line pin | M1, A-15, M2, A-3 |
| `5094761b5` | describe the tree as the split left it, not as it was | A-8, M8 |
| `bd960ee9e` | correct the frozen-root facts in `hq.md` | M4, D-3, D-4 |
| `570144fc7` | a cycle brief must name the dir the gate reads | M6 (a) |
| `2202c9833` | `oc-poll`'s row catches up with the six-verb tool | C-3, C-11, C-4 |
| `d56c94c64` | ship chain's tick, armer and journals match the tools | M5, E1, F-2, F-3, F-4 |
| `f064d3d6d` | lens H runs with the ledger read-only, write verbs named | H-5 (catalog half) |
| `bcf72edf2` | five `hq.md` procedural claims the tools do not support | G-1, G-2, G-3, G-6, G-7 |
| `bb8075c8d` | the reload anchor points at the call; `environment.md` navigable | B-F4, B-F5 |
| `3a9179465` | class (e) closure names the tool that already performs it | J-F1 |
| `0c1d2133a` | the review catalog's own measurements are re-derived | I-1, I-3, I-4, I-5, I-8, I-9 |

The state repo carries one further commit, `fa48944af` (I-6, `BRIEF.md`).

### The defect class this cycle named

The 2026-12-11 split (`c171a5faf`) moved `fleet-directives.md`'s law byte-exact into seven `reference-fleet-*.md` companions and left a 113-line index. **The headings survived; the citations did not follow them** — and because the old file still opens, none of the pointers read as broken. That is the whole class: a `file §section` pair that resolves to a file with three headings and none of them. Eleven rows in `c67b85aa6` are that class.

Three findings falsified law outright:

- **I-1** — `review-lenses.md` declared `case_insensitive` INERT on the ledger surface, "measured 2026-11-28, two controlled pairs (35/35, 71/71)". Re-measured against the live `events.jsonl`: `withdrawn` **23 exact vs 39 insensitive**, `CORRECTION` **256 vs 317**, four-token set **284 vs 373**. The flag works; the law's stated reason was false, with a verification date on it.
- **D-1** — `hq.md:415` calls the `evidence/` root FROZEN. `git log --name-status` shows **six `A`-status commits** creating new files inside it. The rule had no carrier.
- **G-9** — the cadence carrier does not exist. 98 cron jobs in the ops DB, 32 enabled, **zero** whose trigger runs `oc-ledger cadence`; the single `%cadence%` match is `roadmap.py --cadence`, a different tool, disabled. The counter reads `50/5 FIRE` and nothing on this box fires it. Recorded as a close-out fact, not repaired here.

**Nine of eleven lenses could not state a severity**, because `BRIEF.md §4` asks for Site/Evidence/Why/Remedy and never asks for one — 54 of 69 rows read `—`. A format that cannot produce a field is the defect, not nine careless lanes.

### LOC delta, per file

Baseline `28bed5715` → `0c1d2133a`. 18 files, **+181 / −90, net +91**; zero non-markdown files touched.

| file | before | after |
|---|---|---|
| `review-lenses.md` | 396 L / 29,946 B | 421 L / 32,142 B |
| `hq.md` | 537 L / 47,572 B | 551 L / 48,829 B |
| `environment.md` | 318 L / 26,142 B | 352 L / 26,864 B |
| `triage.md` | 430 L / 53,835 B | 438 L / 54,516 B |
| `reference-tools.md` | 67 L / 18,093 B | 67 L / 18,754 B |
| `shipper.md` | 198 L / 14,856 B | 205 L / 15,389 B |
| `README.md` | 87 L / 7,573 B | 89 L / 8,035 B |
| `SKILL.md` | 307 L / 32,556 B | 309 L / 32,354 B |
| `editor.md` | 437 L / 53,045 B | 437 L / 53,156 B |
| `s2-swap-journal-spec.md` | 126 L / 10,423 B | 126 L / 10,509 B |
| `reference-fleet-reload.md` | 62 L / 17,241 B | 62 L / 17,315 B |
| `reference-fleet-delivery.md` | 73 L / 15,112 B | 73 L / 15,069 B |
| `reference-fleet-routing.md` | 173 L / 20,516 B | 172 L / 20,480 B |
| `toolsmith.md` | 173 L / 19,426 B | 173 L / 19,445 B |
| `fleet-directives.md` | 37 L / 5,552 B | 37 L / 5,569 B |
| `reference-ship-traps.md` | 160 L / 32,748 B | 160 L / 32,761 B |
| `reference-fleet-attribution.md` | 74 L / 11,822 B | 74 L / 11,813 B |
| `session-notify.md` | 43 L / 3,361 B | 43 L / 3,369 B |

`SKILL.md` is the one file that **shrank** in bytes while gaining lines: 560 B of restated act-scoped law left it (B-F1) and 337 B of navigable replacement came back. `reference-ship-traps.md` sat at 32,761 B against the 32 KiB cap throughout — `bb8075c8d` pulled it back down after a mid-batch overshoot to 33,098 B.

Lint after the batch: **rc 1, four `FILE-OVERSIZE`** — `editor.md`, `hq.md`, `triage.md`, `RC-CONTRACT.md`. All four were already over cap at baseline (53,045 / 47,572 / 53,835 / 327,696 B), so this is not a regression; `hq.md` grew 1,257 B and `triage.md` 681 B within a band they already occupied.

**Battery at `0c1d2133a`:** 922 passed, 2 skipped, 0 failed (379.22 s). The two skips are #285's absent live ontology document.

### Not repaired here

- **H-2** — the `v0.4.395` tag at `f0e789f8e` predates its own CHANGELOG correction `5d846d695` by 21 s, so the tag lacks three rows. Force-pushing a published tag diverges every clone that already fetched it, and `5d846d695` is an ancestor of `origin/main`, so the branch record is complete. Divergence note stamped `n=27692`. `check-version` reads rc 0 either way, which is the finding: it compares four fields that all agree and cannot see tag-versus-tree content drift.
- **G-9** — the cadence carrier. Building it is a scheduled job that fans out to 36 lanes when it reads FIRE; that blast radius is not created unasked.

## v0.4.395 — five commits moved the fleet law after the v0.4.394 stamp and left the digest behind

Found by the `oc-version-heartbeat` cron on 2026-12-13T02:14:14Z: `check-version` rc 1, `UNBUMPED-LAW`. The four published fields all read `0.4.394` — SKILL.md frontmatter, the newest CHANGELOG heading, the `v0.4.394` tag on `eb8c4dc61`, and the ledger row — so nothing disagreed with itself. What disagreed was the **law digest**: `c689d29fb6fc…` on the tree against `9b57477576b5…` on the newest skill-bump stamp (n=27266). Law changed, no bump was attempted, and the fields stayed in agreement because a self-report that is never updated never contradicts itself.

**What moved.** Three of the five commits are law-only, and they are a net **−92 lines** of prose across three files:

| sha | file | delta |
|---|---|---|
| `94d9a561f` | `reference-fleet-attribution.md`, `reference-fleet-reload.md` | −45 / +20 |
| `10c4b6c6a` | `fleet-directives.md` | −81 / +5 |
| `c1d8dca96` | `fleet-directives.md` | −1 / +1 |

The other two carry law *and* code in the same commit — `45dd28399` (the ambient session id wins at every actor site: `reference-fleet-attribution.md` plus `oc-commit`, `oc-gate`, `oc-log.sh`, `oc-notify.sh`, `oc-notify-fanout`) and `1e262b73e` (the same rule at the last four actor sites: `reference-fleet-attribution.md` plus `oc-ledger` and `conftest.py`). A law edit bundled with its code is the shape this digest exists to catch: the law moved, and no version act followed it.

**Bundled code since the `v0.4.394` tag** — named here because the version record is the only place a bundled commit's ship date exists:

| sha | what it did |
|---|---|
| `973f1c0a8` / `3465fd42f` | `oc-poll` gains a detached per-poll watcher, then sizes itself on the loaded wall rather than the pre-rewrite quiet one (#382) |
| `f51eaabdf` / `f16abe292` | `oc-db-verify` / `oc-db-vacuum` bounds sized on the LOADED figure, plus the law guard |
| `3bfb8f6c8` / `1f3a6afe5` | `oc-verify-job` stops reporting a transient `gh` failure as "run not found", and the rc 6 UNREADABLE arm is carried through both consumers (#383) |
| `8858400b7` | a declared dispatch scope DECIDES; prose is the fallback only for the prefix-less case |
| `095656823` | `core(...)` scope qualifier, real role in the dispatch stamp, routing basis in the envelope (#386) |
| `8601ff6fa` | an UNREADABLE dispatch row is not an ABSENT one (#388) |
| `02fca5d97` / `444860e0d` | LEG4's verify-job rc 6 arm pinned, and `oc-build`'s gate arm with it (#387) |
| `d6441af59` | reverted in `739524158` — `oc-skill-lint` never shipped |
| `fa388c879` | LEG4's remedies prescribe the live verb; two phantom commands retired |
| `4d6cbe9a3` | `oc-ship-watch` renders the remedy hint; the ceiling guard caught its own prose |
| `46aa02b06` / `a31853d8c` | battery receipts for `3465fd42f` and `1f3a6afe5` — 921 passed, 2 skipped, 0 failed each |

**No tag gap to repair.** `v0.4.391`–`v0.4.393` have no tags by design: ledger row n=27266 is a `--catch-up` from 0.4.390 that names them as skipped, so the absence is recorded, not lost. `v0.4.394` is present and points at a tree whose SKILL.md says `0.4.394`.

## v0.4.394 — `oc-gate` was listed as pure plumbing while three other lines told the editor to call it

Raised by the Compaction visibility editor lane after a live owner probe ("what skill tells you to use `oc-gate` and not `oc-land`?"). The report was **partially valid**: one real defect accepted, two claims rejected on measurement.

**The defect.** `editor.md:157` listed `oc-gate` among the plumbing "orchestrated internally", with no carve-out. Read alone, that line says the editor never calls it — while three other sites authorize exactly that:

| site | what it says |
|---|---|
| `editor.md:77` | the editor's own `oc-gate` **dispatch** survives in ONE case: same sha, nothing live on the ref |
| `editor.md:426` | same rule, spelled as recovery: a `cancelled` run is re-gated on the identical sha |
| `hq.md:32` | "an **EDITOR** lands commits and runs `oc-gate` on its own branch" |

A lane reading only `:157` would not know `oc-gate resume <id>` exists — and `reference-ship-traps.md:71` names it **the only dispatch-free verb**, so a lane that does not know it reaches for `oc-gate wait <ref>`, which dispatches and therefore CANCELS the run it meant to rejoin.

**The fix is a qualifier, not a deletion.** `:157` keeps its list (in the normal push → watch flow `oc-gate` genuinely IS plumbing) and gains the two direct-call shapes plus the `wait`-dispatches warning. Phase 5 beat 2 — which named only `gh run list` / `gh run watch` and left a wait longer than the inline 600 s cap with no verb — now names the detached form.

**Rejected, with the measurement.** The report asked to remove `oc-gate` from `:157` entirely and to rewrite `:77`. `:77` is a claim about a **dispatch**; the lane's own receipt (`adopted run=48971947370`, `adoption pin ok`) is the resume/adopt path, which dispatches nothing, so it cannot implicate a rule about dispatching. And its locator `reference-tools.md:60` is wrong: `grep -n oc-gate reference-tools.md` returns exactly one hit, **`:52`**, whose row also carries `find --sha <40hex>` — the subcommand that answers "was this sha ever gated" without burning a cycle, which the report's paraphrase dropped.

`editor.md`: **437 L / 52,197 B → 437 L / 53,045 B** (+848 B, two lines extended, none added).

**Also in this release** — three commits from other lanes that landed after the v0.4.390 stamp and are bundled by this sync, named here because the version record is the only place a bundled commit's ship date exists:

| sha | what it did |
|---|---|
| `dd27c8d29` | #379 — the skill gate's `globs:` covered the skill's own body (12.2% of the before-population) and missed `~/oc-wt/**` (25.0% of the after-population); the registration census was worse still, 35 of 39 worktrees under `~/oc-wt` |
| `c6c4cf24a` | `SKILL.md:289` told every lane `oc-ledger mode --factory` still existed as dead code; the verb had been removed 91.8 min after that sentence was written, so the line taught the backwards reading |
| `60632a441` | the two surfaces a compaction actually leaves — `prompt_builder.rs:21` and `tool_loop.rs:1493` — still named a bare `fleet-directives.md`; both now name the `reference-fleet-*` companions |

## v0.4.393 — the always-loaded anchor stopped carrying one factory's procedure

Owner order: *"ops agents.md should not contain any knowledge that pertains to the opencrabs dev factory"* — and the file condemned itself, at its own `:57` and `:77`: *"a factory's own rule → that factory's skill, never this file."* It then carried 6,889 B of exactly that.

`profiles/ops/AGENTS.md`: **126 L / 32,678 B → 112 L / 25,789 B** (−6,889 B, −21.1%). Fourteen spans, classified by census (`projects/fleet-directives-budget/files/agents-ops-factory-strip.md`): ten FACTORY-only units (5,375 B) and four MIXED clause excisions inside surviving rules (1,514 B). Arithmetic asserted, not performed: `5,375 + 1,514 = 6,889`; `32,678 − 6,889 = 25,789`, and the installed file measures exactly 25,789 B (`cmp` identical to the reviewed proposal).

**Nothing was deleted — the relocations landed first, in this same change**, per "one procedure per outcome → migrate callers in the same change". The table below is the full census: **12 spans, of which 8 were newly written** (R10, L62, L81, L98, R24, R25, R8.a/b/c, R23 — five companions, +42 lines) **and 4 were already present** in a companion and needed only the pointer kept (R17, L85, L95, L104). `8 + 4 = 12`.

| span | destination |
|---|---|
| R10 plan mode + diagram | `reference-fleet-design-gate.md` |
| R17 build triggers | `SKILL.md:302` (already present) |
| L62 `#1960` reload caveat | `reference-fleet-reload.md` |
| L81 agent-factories landing route | `reference-fleet-attribution.md` |
| L85 report-don't-patch | `reference-fleet-routing.md` (already present) |
| L95 6 h floor | `reference-fleet-ops.md` (already present) |
| L98 `tools/*/oc-*` scoping | `reference-fleet-routing.md` |
| L104 downstream handlers | `reference-fleet-delivery.md` (already present) |
| R24 shared-tree INDEX | `reference-fleet-ops.md` |
| R25 ledger row `ts` | `reference-fleet-ops.md` |
| R8.a/b/c row `n`, three ledgers, `verify` custody | `reference-fleet-ops.md` |
| R23 worktree-scoped kills | `reference-fleet-ops.md` |

**Two blockers the census raised, both resolved rather than ignored.** (R1) L81's own subject line said it was always-loaded *"because a compaction discards the skill that owns it"* — that rationale is **falsified**: the skill body is re-injected every turn (`tool_loop.rs:1493`, 93.2% measured), so the companion is a safe home. Its canonical home, `skills/meta-factory/SKILL.md` §Landing work, is a symlink into `/root/agent-factories` — another factory's tree, report-don't-patch — so the three operative facts (`--apply` only, `factory-publish` runs against the MAIN worktree so a detached commit is invisible, `held` is not failure) live in the companion with the canonical home named. (R2) R24 and R25 had no destination at all; both are now in `reference-fleet-ops.md`, and the two `war-stories.md` receipts that cited them by number (`:316`, `:318`) now name the new home.

**No renumbering.** Gaps at 10, 17, 24, 25 cost nothing; a dangling receipt costs the audit trail. The hard-rules block reads `1–9, 11–16, 18–23, 26, 27` = 23 rules, and the foot bridge now says `rules 26–27`.

**Kept whole, deliberately** (owner carve-out + boundary law): the entire `## Member factories` roster (Miidas, avito-realty-bot, pageplate, Outreach) — these are pointer entries to law that lives in each factory's own skill, not that law restated; `## Cron` namespacing, whose second half ("never disable another factory's cron") binds every lane; `## Follow-up prompts`, the profile-wide parked-decision protocol.

**Verified**: 23 hard rules + 3 follow-up items, 8 sections, roster 4/4, factory-term sweep on the installed file → `opencrabs-dev` 0, `oc-build` 0, `oc-ship` 0, `oc-fanout` 0, `oc-ledger` 0, `reference-fleet` 0, `editor.md` 0, `triage.md` 0, `shipper` 0, `harvest` 0, `factory-publish` 0 (survivors are rule 23's general `pkill` recipe and rule 26's sub-agent law, both box-wide). Every one of the twelve relocations resolves in its destination by exact phrase.

**Also in this release:** `dd27c8d29` (#379) — the glob gate now covers `~/oc-wt/**` and drops the two self-directory patterns; it landed untagged, so this bump names it.

## v0.4.392 — the skill gate covered its own body and missed a quarter of the worktree population

`SKILL.md`'s `globs:` decide when the skill gate fires. Measured against the live tree, they were
inverted: `~/.opencrabs/profiles/*/skills/opencrabs-dev/**` and `.../opencrabs-dev/**` are the skill's
OWN body and state directories — 1,830 and 11,125 paths, **12.2% of the whole before-population** —
so reading the skill triggered the notice telling the agent to read the skill it had just read. And
`~/oc-wt/**` was absent entirely: **31,266 paths, 25.0% of the after-population**.

**The registration census is worse than the path census.** `oc-wt list` reports 39 live worktrees:
**35 under `~/oc-wt` (89.7%) and 4 under `~/opencrabs-wt` (10.3%)**. The filing called `oc-wt` "the
narrower of the two worktree roots" from `ls /root/opencrabs-wt | wc -l` → 43, but most of those 43
are stale directories, not registered trees — by registration `oc-wt` is the wider root by 8.75×. So
the gate was not missing "24% of real work"; it was missing the base where ~90% of live worktrees sit,
while firing on reads of its own body.

Both self-directory patterns are removed; `~/oc-wt/**` is added. `~/opencrabs/**`,
`~/opencrabs-wt/**` and `~/.opencrabs/profiles/*/projects/opencrabs-dev/**` stay — the projects root
holds per-project artifacts, not the skill's body.

`~/oc-work` holds 19 trees and is deliberately NOT folded in: `oc-wt list` returns **zero** rows under
it, so those are legacy trees outside the registry, and covering them would re-introduce the false
positives this issue exists to remove. `lib/oc-wt-resolve.sh` reaches foreign bases through the
registry, so the glob set tracks registration rather than a hardcoded path list.

Census is entries-per-root over the live tree, `find <root> -mindepth 1 | wc -l`, one instant. The
percentages are of two DIFFERENT totals (before 106,615 / after 124,926) because the change moves both
halves — stating one number for both would be arithmetic that does not close. The filing's "roughly
72% of all glob hits" for the self-directories does NOT reproduce under this basis (they measure 12.2%
of it); the conclusion it drew is unaffected, since the two patterns are the skill's own body either
way, but the figure is basis-dependent and is not carried forward here.

| glob | before | after |
|---|---|---|
| `~/opencrabs/**` | 5,616 | 5,616 |
| `~/opencrabs-wt/**` | 87,998 | 87,998 |
| `~/oc-wt/**` | — | 31,266 |
| `.../skills/opencrabs-dev/**` | 1,830 | REMOVED |
| `.../opencrabs-dev/**` | 11,125 | REMOVED |
| `.../projects/opencrabs-dev/**` | 46 | 46 |

`SKILL.md` 32,746 B → 32,664 B (104 B under the 32,768 B cap); `oc-lint-laws` findings unchanged at
the 4 pre-existing FILE-OVERSIZE rows.

## v0.4.391 — the reload demand's fix reached the file that points, not the surfaces that matter

An EDITOR lane reported that v0.4.388's fix landed in `reference-fleet-reload.md` and stopped there.
`SKILL.md:252` (Context Manifest Curation) still named bare `fleet-directives.md` in the retain list —
`grep -c "reference-fleet-" SKILL.md` returned 0 — and ops `AGENTS.md:62` (the always-loaded reload
anchor) still said "`SKILL.md` + your role file + `fleet-directives.md`".

Why this outranks the defect it fixed: those two are the ONLY surfaces a compacted lane still has
(`prompt_builder.rs:21` ALWAYS_LOADED_FILES; `tool_loop.rs:1493` re-injects the skill body every turn).
`reference-fleet-reload.md` is itself only opened by a lane that already knows to open it. So a lane
following the always-loaded text literally reloads the INDEX and believes it complied — "a list
satisfied is indistinguishable from the right list", inside the fix for that exact trap.

Both now name `fleet-directives.md` as an INDEX and point at the `reference-fleet-*` companions.

| file | before | after |
|---|---|---|
| `SKILL.md` | 308L / 32,650 B | 308L / 32,746 B |
| ops `AGENTS.md` | 126L / 32,623 B | 126L / 32,678 B |

No count is stated: "the six companions" was written first and removed from `SKILL.md` in favour of
the derived phrase, because a prose count is a copy of an enumeration and this register's own law
already forbids it.

## v0.4.390 — two law commits landed after the v0.4.389 stamp; published as a version

The daily heartbeat's law-digest leg fired: every version field agreed at 0.4.389 while the law corpus
had moved, because two docs commits landed after the bump's stamp and neither was ever published. That
is the one case the frontmatter cannot see — a law edit that never reaches a bump leaves the digest
drifted and the version string self-consistent.

`21e3b2f85` — owner order 2026-12-11 ("Rotate CHANGELOG + delete retired blocks"): 25 entries
(v0.4.354..v0.4.378) moved verbatim to `tools/docs/archive/CHANGELOG-v0.4.354-v0.4.378.md`; four
retired blocks compressed, not deleted, because three carried live law; 24 stale `fleet-directives.md §X`
pointers repaired after the 2026-12-11 split moved those sections. CHANGELOG 113,166 B → 30,824 B; lint
findings 5 → 4, all pre-existing.

`444bf18a2` — two vocabulary-home pointers in `review-lenses.md`: Reviewer J ↔ `§When the rule should be
a tool` (with the gate carve-out), Reviewer E ↔ `§One right way` as a third case it does not own.

Battery: the last PASS receipt (903 passed / 2 skipped / 0 failed) is graded at `1473a0132`; every
commit above it is documentation, which the sync's containment gate exempts.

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
