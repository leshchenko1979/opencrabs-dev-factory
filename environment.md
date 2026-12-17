# Environment facts (split out of SKILL.md, v0.4.262)

**Owns:** the shared environment facts every role needs when working in `~/opencrabs` —
repo topology, the `gh` repo-resolution trap, the skill glob gate, branch namespaces, the
build/carrier surface, and the daemon facts.

**The hard rules among them — the local-cargo ban and `gh -R` — are stated in
`SKILL.md §Shared environment facts (all roles)` and bind regardless.**

## Environment facts (all roles)

## Never run find / on this box

- **Never run `find /` on this box** (2026-11-19, Duty-4 4b4463d5 P1). A recursive scan of the root
  filesystem — from more than one lane at a time especially — drives the shared disk into an I/O
  stampede and wedges every ledger write (`oc-ledger` then returns rc 4 for everyone). Locate a file
  by its known path, `command -v <tool>`, or a scoped `find` under a single repo root. A
  filesystem-wide scan is never the instrument for a lookup whose path you can read from the skill.
  Same rule for `du -a /`, `grep -r /` and any unrooted recursive read.
  **Box-load census discipline: use `git grep`, never a tree walk.** Under load this box's tree
  walks (`find`, `ls -R`, `git status` over a big tree, recursive `grep`) hang and die `exit 124`,
  while `git grep` reads the index and returns immediately. And **never read a count from a truncated
  run** — a walk killed by `timeout` returns a smaller number, which reads as an absence rather than
  as an incomplete read.
  **And put `timeout` on every scan you do scope** — an unbounded recursive scan run by an agent
  session (`find / -name …`, `grep -rn … /root/<big-tree>`, `hygiene.py --clean`) is the cause of the
  saturation, not merely a symptom: all such scans land under one daemon, each in D state on
  directory reads. Measured 2026-11-19: a stuck `flock` on the ledger froze state writes fleet-wide
  for ~25 minutes, and the holder's own scans were the load.
## Stuck flock — read it in this order

- **A stuck `flock` is not proof of an un-releasable deadlock — read it in this order (measured
  2026-11-19: fleet state writes timed out ~25 min; two lanes called it "circular wait, will never
  drain" and it drained by itself when host I/O freed).** Before declaring deadlock:
  1. `cat /proc/pressure/io` and `ps -eo stat | grep -c '^D'` — a saturated disk makes every lock
     look stuck (measured: io `some avg300` 91–95%, load 26, 11 processes in D).
  2. Read the holder's **descendants**, not just the holder: `/proc/<pid>/wchan` + `ps --ppid`. The
     chain here terminated in `git status`/`git commit` in D on `__wait_on_buffer → ext4_readdir →
     getdents64` for 800+ s.
  3. `FLOCK ADVISORY WRITE <pid>` in `/proc/locks` with `<pid>` absent means **inherited file
     description**, not an orphaned lock — it does not distinguish "un-releasable" from "inherited by
     a slow live chain". Check whether descendants are still alive.
  4. `dmesg` for ext4/IO errors separates a **failing** disk from a **saturated** one.
  **Never conclude "the holder will never release" from a probe shorter than the actual drain** —
  Toolsmith probed 240 s and 75 s and the real drain was **~7 min**; a longer `OC_LEDGER_LOCK_WAIT`
  was the correct lever and did work. **The discriminator that decides the whole diagnosis: a chain
  ending in a blocked `readdir` RELEASES when the disk frees; a cycle does not.** So a holder making
  progress on directory reads is not deadlocked and killing it is the wrong move.
## Actor attribution via ambient session id

- **Actor attribution is automatic via ambient `OPENCRABS_SESSION_ID` (v0.4.176):**
  `lib/oc-log.sh`, `oc-commit`, `oc-ledger`, and tool scripts derive `actor:` directly
  from `$OPENCRABS_SESSION_ID` (commit `978fe5fe`). Manual `export OC_ACTOR` is retired.
  **If it is exported anyway it must be the BARE uuid** — a `<role> <uuid>` value
  passes `oc-commit`'s presence-only guard and lands the role word in the
  `Session-Id` trailer, which `oc-verify-order` gate 4 reads as UNSIGNED
  (measured 2026-09-26: ship rc 2, main stranded undeployed).
## A commit author proves nothing

- **A commit's AUTHOR is this box's git config and proves nothing about who wrote it.** Every lane on
  this box commits as the same identity, so the author field cannot attribute work — the `Session-Id`
  trailer is the attribution, and it is the only field the ledger can join on. An attribution claim
  that cites the author rather than the trailer attributes every commit to the box.
## A tool deriving its path from __file__ cannot run from a copy

- **A tool whose import path is derived from `__file__` cannot be run from a copy outside its tree.**
  Copy one to `/tmp` and the import resolves under `/tmp/...` and fails with no hint that the
  location is the problem. Run it from a checkout — with the skill dir as cwd.
- Checkout `~/opencrabs`: ONE remote — **`origin`** = fork `leshchenko1979/opencrabs`, the
  push target AND the binary issue tracker. The factory is **STANDALONE** (owner order
  2026-12-09): it does not sync with, rebase onto, or file PRs against any other repo, and
  the former `adolfousier` remote (which pointed at the old upstream) is REMOVED — nothing
  binds a second remote any more.
## gh — always pass -R

- **`gh` — ALWAYS pass `-R <owner/repo>` (2026-09-22).** gh resolves the repo from the
  checkout's git config, and a `gh-resolved` key left behind by a removed or repointed
  remote can still send a command to the WRONG repo — a silent false negative on a read
  (`gh issue list` returning 0) or, worse, a write (`gh issue close` / `comment` / `edit`)
  landing where no lane meant it to. Name the repo on every call:
  `-R leshchenko1979/opencrabs` for the binary tracker,
  `-R leshchenko1979/opencrabs-dev-factory` for the factory. Every prescribed `gh` command
  in this corpus already carries `-R` — this bullet states the RULE they follow. The
  environment fix (`gh repo set-default`) rewrites shared repo config and is the OWNER's
  call, never a lane's.
## Branch filter and headSha scan are blind to a PR-lane sha

- **A `--branch` filter and a `headSha` scan are BLIND to a PR-lane sha BY
  CONSTRUCTION (editor lane 95bec69b + triage, 2026-09-27 — three lanes, one day,
  two of them reaching the same false "never gated").** `pr-checks.yml` is
  `workflow_dispatch`, so on EVERY run `headBranch` is the DISPATCHED ref (the carrier
  branch historically; `main` once the 2026-12-17 rewire lands) and `headSha` is that
  ref's head — never the `-f ref=` input. The gated sha lives in the **JOB NAME ONLY**:
  `gh run view <id> --json jobs --jq '.jobs[].name'` →
  `gate / PR-lane gates (64b906b274aecfeba6803564f3a49740cbf883f1)`.
  **A zero from either blind query is NOT evidence the ref was never gated** — it is
  an instrument that cannot register the class. Read the job name. `oc-gate`
  self-documents the caveat (`headSha is the carrier head, not the dispatch input`),
  so the tool is not the defect — **believing the blind zero is.**
## Counter receipts must state the mechanism

- **Before quoting ANY counter as a clearing receipt, state the mechanism by which
  the alleged event would REACH it.** A `workflow_dispatch` run's `headSha` cannot
  carry a PR-lane sha at all, so its zero is structural, not exculpatory — the same
  trap as the `gh` repo-resolution bullet above.
## The skill glob gate matches paths

- **The skill glob GATE matches PATHS, not intent (v0.4.243, cycle
  `20260922-c22`).** A skill whose `SKILL.md` declares a `globs:` frontmatter key
  guards its own topic: any tool call whose harvested path tokens match one of
  those globs — matched against the NORMALIZED ABSOLUTE path — is REJECTED while
  the skill body has not been seen in this session. Harvested keys are `path` /
  `file_path` / `filePath`, plus path-like tokens inside a `bash` command;
  `grep`'s and `glob`'s own `pattern` key is deliberately NOT harvested ("a glob
  pattern string is not a path"). Five consequences a lane must know before
  reading a rejection: **(a)** it is a glob verdict about a PATH, never a verdict
  about intent — an unrelated call that merely names a matching path is gated all
  the same; **(b)** it re-arms after EVERY compaction (owner decision 2026-09-10),
  so post-compaction the skill is unseen again even if you loaded it earlier the
  same session; **(c)** recovery is `load_brain_file '<slug>'` or `read_file` on
  the skill's own source path — BOTH are exempt, and `load_brain_file` marks the
  skill seen exactly as the gate's own bookkeeping does — then re-issue the
  IDENTICAL call (the retry is armed before the rejection returns); **(d)** the
  body appended to a rejection is NOT a complete read, because tool output is
  capped and a long skill arrives as a head/tail preview — read it with an
  explicit `max_output_bytes`, or via `load_brain_file`; **(e)** the gate FAILS
  OPEN, so a rejection you did NOT receive proves nothing about the path — it
  means no globs were declared, the skill was already seen, or an internal error
  passed the call. Source of these semantics: `src/brain/tools/skill_gate.rs`
  (issue #150).
- BUILD SOURCE = fork `main`. Editors fast-forward their signed commits into
  `leshchenko1979/opencrabs@main`; `oc-build ship` dispatches THAT ref — every
  artifact compiles all editors' merged changes TOGETHER (decision 2026-08-25).
- Branch NAMESPACES (decision 2026-08-25): `<type>/<slug>` with type ∈
  `feat|fix|ci|chore` = DEVELOPMENT — fork-only, ff-merged into fork `main`
  by the editor's own landing (`git push origin <sha>:main`, `editor.md` Phase 5); the editor does
  not ship and never invokes `oc-ship` — the SHIPPER discovers the landed delta and runs
  `oc-ship --from-main <sha>`), archived after merge. The former `leshchenko1979/<slug>`
  upstream-PR-head namespace is RETIRED (2026-12-09, standalone) — nothing creates it.
- This box has **no sanctioned Rust toolchain** — CI is the only sanctioned
  compile/test executor (Compiler role RETIRED 2026-08-28). No cargo/rustc/clippy in ANY form —
  install, PATH-prepend, explicit path, even an invocation that exits 0 is a
  violation. **Canonical full law (ban list, fmt/lint evidence): `editor.md §Box law — no local cargo, ever`**
  (Duty-6 c25 A-8: one home, pointers everywhere else). `/root/.rustup` is gone, but
  **`rustfmt` is back as the ONE sanctioned local tool (v0.4.315)**: pinned to the gate's
  own release (Rust 1.100.1 / `20ddd01716`, repinned from 1.100.0 at v0.4.406), installed under `/opt` with no compiler, and
  driven through **`oc-fmt`** (`--check` reports, plain applies, scoped to your changed
  files) — see `editor.md §Box law`. **A `pre-commit` hook auto-formats the `.rs` files a
  commit stages and restages them** (v0.4.316, source of record `hooks/pre-commit`); it
  refuses partial staging and otherwise fails open — full terms in
  `editor.md §Phase 4`. Compiling/testing remains CI-only; `pr-checks.yml`
  runs fmt as a **soft-fail** leg whose step reads `success` while printing diffs, so
  never cite it as proof; **cosmetic diffs it reports on
  CI-green code are KEPT AS-IS, not applied — fix only formatting artifacts you
  introduced yourself**. modum RETIRED 2026-08-28.
- Daemons run as systemd **user** units (`systemctl --user`) — system-scope queries
  (`systemctl`, `/etc/systemd`) find nothing. (Binary path: `which opencrabs`.)
- Daemon PID identity (v0.4.15): NEVER `pgrep | head -1` — three daemons share
  this box (family, default, ops) and pgrep can grab the wrong one. The ops unit's
  PID comes only from `systemctl --user show opencrabs-ops -p MainPID --value`.
## App emitters write to the profile app log

- **App-level emitters write to the profile app log, never to journald.** A lane that greps
  `journalctl` for an application message finds nothing and concludes the code never ran, while the
  message sits in the profile's own log file. journald carries the DAEMON's output; the application's
  emitters are in `~/.opencrabs/profiles/<profile>/logs/`. State which log you read before declaring an
  emitter silent.
## A PID is an identity only while alive

- **A PID is an identity only while the process holding it is alive.** A recorded PID can be recycled
  by any later process, so a liveness read that compares the number alone confirms a process exists,
  never that it is the daemon. Read the process's own identity (start time, or the unit's
  `ActiveEnterTimestamp`) beside the PID, and treat a PID whose start time postdates the recorded
  launch as a DIFFERENT process.
- Builds are MINIMAL-FEATURE by design: `cargo build --locked --profile ci
  --no-default-features --features "<set>"` *(profile ci = thin LTO /
codegen-units=16 — carrier yml since fork 8994be14)*. Feature subsets compile clean.
- The feature set is PARAMETRIZED (`ebf44f69`, 2026-08-25): a workflow_dispatch
  input `features` (comma-separated). Its **`default:` in the workflow yml on `main` is the
  SINGLE SOURCE OF TRUTH** for what we ship — these skill files NEVER copy the set (drift killed 2026-08-25). Read it
  live with `oc-build features` (the documented verb — `tools/ship/oc-features` is
  its INTERNAL helper, never a lane entry point). Changing the pick later = one-line Editor commit to that yml's `default:` —
  skills untouched.
- Dispatch ALWAYS passes the set explicitly: `-f features=<set>` (decision
  2026-08-25), even though a safe default exists. Artifact name carries the set:
  `opencrabs-linux-amd64-<set>`; job: `Linux amd64 (<ref>, <set>)`. The binary
  FILENAME stays `opencrabs-linux-amd64` (swap scripts depend on it). Anything
  outside the set (local-stt/local-tts voice, whatsapp/discord/slack/trello,
  pdfium…) is absent from the swapped binary — missing-feature behavior afterward
  is expected, not a bug.
- ORDER and dispatch carry sha AND feature set (v0.4.15, proposals P7+P8): a bare
  sha cannot identify WHICH build is meant under single-flight. The carrier yml has
  NO `--all-features` path — the build step hardwires `--no-default-features --features "$features"`
  — optional features order ONLY as `features=<comma-set>`, and a different-set build
  of the SAME sha is a DISTINCT build, serialized by the single-flight invariant.
- `source_ref` accepts a branch NAME (`main`) or the FULL 40-char commit sha —
  NEVER an 8-char short form: actions/checkout treats it as a glob and fetches a
  branch literally named `<sha>*`). PASS THE FULL SHA ALWAYS —
  see next rule for why it is now the only auditable record of what was built.
## Carrier ORDER gate 3 — containment

- **Carrier ORDER gate 3 (CONTAINMENT) builds only shas already on `main`** —
  `ci-lane-impl.yml` runs `git merge-base --is-ancestor
  <source_ref> refs/remotes/origin/main` and FAILS the run otherwise (carrier copy `:260`).
  So the carrier CAN gate `main` content (a full sha is a valid `source_ref`), but it can
  never build a feature-branch sha before that sha lands on `main`. Gates in dispatch order:
  SHAPE (40-hex) · EXISTENCE (`rev-parse --verify`) · CONTAINMENT
  (`git merge-base --is-ancestor … refs/remotes/origin/main`) · SIGNATURE (`^Session-Id:`
  trailer). A dispatch build is green-capable on hosted runners, unlike `main`'s `ci.yml`
  (see below).
- **`ci-lane-impl.yml` exists on TWO refs today, and they are NOT interchangeable** (measured
  2026-12-17). It moved onto fork `main` at `ee0b037ac` (2026-12-01, "move pr-checks onto
  main and gate every feature-branch push") and stayed on `ci/quick-build-linux`
  (moved OFF `main` 2026-08-26, Alexey's call). `quick-build-linux.yml` is
  `uses: ./.github/workflows/ci-lane-impl.yml`, so **a dispatch resolves the LOCAL copy on
  the ref it runs on** — there is no shared body.
  **Measured 2026-12-17 against `origin/`: `main`'s copy is 2155 lines with 10 `forge test`
  invocations; the carrier copy is 1526 lines with ZERO.** The carrier copy predates the
  Forge migration (`dbdbb4987`) and builds with plain `cargo build --locked --profile ci`,
  and the branch itself is **2879 commits behind `origin/main`**. So a dispatch build
  (`--ref ci/quick-build-linux`) compiles with cargo and tests nothing, while a
  push-triggered run on `main` ships the Forge build — **same sha, two different build
  paths.** Never read one copy's pins, jobs or steps as evidence about the other; read the
  copy on the ref that will run.
  **RETIREMENT IN FLIGHT (owner order 2026-12-17, "standalone fork, simplify all CI"):** the
  carrier ref is being collapsed to `main`, which DISSOLVES this split rather than merging it
  — main has already absorbed every carrier-only CI commit, and both of main's shells
  (`quick-build-linux.yml`, `pr-checks.yml`) already carry `workflow_dispatch` plus their full
  input set, so `--ref main` is a complete replacement. Until the branch is deleted, the
  divergence above is LIVE and this bullet binds. On a dispatch the run object's
  `headSha` reports the DISPATCHED ref's tip, and the built commit is verified via the JOB
  NAME, which embeds `(source_ref, features)`. Carrier branches NEVER merge to `main`.
## Fork CI — ONE ref, `main`

- **The "only on the carrier" rule is DEAD, and so is the carrier (owner order 2026-12-17,
  "standalone fork, simplify all CI"; measured 2026-12-17).** Fork CI is `main`'s alone.
  `origin/main`'s tree carries **seven** workflow files today: `auto-assign.yml`,
  `cache-sweep.yml`, `ci-lane-impl.yml`, `pr-checks.yml`, `prerelease.yml`,
  `quick-build-linux.yml`, `release.yml` — of which the fork-own, live set is
  `quick-build-linux.yml` (build), `pr-checks.yml` (PR-lane gate), `ci-lane-impl.yml` (the
  shared body both call) and `cache-sweep.yml`. `ci/quick-build-linux` carries the same three
  lane names at an older revision and is **2879 commits behind `origin/main`**; it is being
  RETIRED, and the ref every dispatch uses is **`main`**.
  **`auto-assign.yml`, `prerelease.yml` and `release.yml` are being DELETED** — all three are
  `disabled_manually`, `prerelease.yml` and `release.yml` have **zero runs on record**, and
  fork releases come from `publish_fork_release()` in `oc-deploy-lib.sh` as `fork-<sha7>`
  tags, never from `release.yml`. `auto-assign.yml` assigns to `adolfousier`, who is not an
  assignable member. **Until that PR merges, the tree still shows seven files — read the tree,
  not this sentence, and never read a pending deletion as a live gate.**
  Live workflow states (`gh api repos/…/actions/workflows`, 2026-12-17): `ci.yml` 279870630
  **active**, `pr-checks.yml` 344154562 active, `quick-build-linux.yml` 341600970 active,
  `ci-lane-impl.yml` 423766783 active, `cache-sweep.yml` 446666605 active,
  `x-pr-checks.yml` ("X probe gates") active; `auto-assign.yml` 279870629, `release.yml`
  279870631, `prerelease.yml` 340793217, `lock-regen.yml` 344261038, `verify-anchor.yml`
  406520527 all `disabled_manually`. **`fork-fmt-net.yml` no longer exists in the workflow list
  at all** — a path in the tree is not an active workflow.
  **DISABLE, never EDIT, a main-resident workflow you are not changing on purpose:** disabling
  leaves the blob untouched and adds no divergence to absorb; editing one does.
  **`main`'s `ci.yml` no longer exists** — it was DELETED at `8ea3f74b6` (2026-12-01,
  "delete the retired ci.yml and fold fork-fmt-net into the trunk gate"), the same commit that
  removed `fork-fmt-net.yml`. Its workflow OBJECT (279870630) still reads `active` in the API,
  which is exactly the trap: **a workflow object with no file is a residue, not a running gate**
  — trust the tree (`git ls-tree origin/main .github/workflows/`) over the API's `active` flag.
  The trunk gate that briefly absorbed fork-fmt-net was itself RETIRED at `e8b0c7d4b`
  (2026-12-07), so today `main` has no audit/fmt net of its own.
  **RESIDUE IS PERMANENT, NOT CLEARABLE (measured 2026-12-17):** `DELETE
  /repos/<owner>/<repo>/actions/workflows/<id>` returns **404** for a workflow object whose file
  is gone from the tree, so the 16 leftover objects (`v1`–`v8`, `t-*`, `x-*`, `ci`,
  `lock-regen`, `verify-anchor`) **cannot** be removed with that call even with `repo` +
  `workflow` scopes. An object only clears when a file of that name exists again and is then
  deleted through a normal git deletion. **`git ls-tree` stays the only trustworthy inventory.**
  While `ci.yml` DID run (fork-edited blob `628b6957e`, edited at `2cc9f9123` 2026-11-02 to run
  lint/test/audit on `ubuntu-latest` because the fork has **0 registered self-hosted runners** —
  every `self-hosted` job sat `queued` until `concurrency` cancelled it) its red was Cargo Audit,
  never a compile failure: measured 2026-11-17 over the last 300 runs (2026-09-16 → 2026-11-17)
  — **0 success · 233 cancelled · 67 failed**, 292 of the 300 firing on `main` pushes
  (~5 merges/day, each run cancelling the previous via `concurrency`).
  **CONSEQUENCE — fork `main`'s post-merge net is the CARRIER'S OWN RUN (owner order 2026-12-07):**
  `quick-build-linux.yml` fires on `push: branches: [main]` as well as on dispatch, so a landing
  triggers a run that BUILDS AND TESTS the landed sha (`linux-amd64`'s blocking forge-test step).
  That run's conclusion IS the post-merge verdict. The separate `fork-trunk-gate.yml` (2026-11-30,
  ship-ontology Phase 0) was RETIRED with it: it re-ran lint + the shipped feature set over a tree
  the carrier had just built, i.e. a second read where the carrier gives a strictly stronger one.
  Main's clippy/fmt coverage is not lost — `pr-checks.yml`'s `lint` job runs
  `cargo fmt --all -- --check` and `cargo clippy … -D warnings` on the PR head, and `oc-land`
  carries that verdict across a content-neutral rebase (a per-commit patch-id RANGE audit), so
  the merged content is exactly the linted content.
  **The post-merge verdict is read, not remembered.** `oc-swap`'s `trunk_gate_read()`
  (`tools/ship/oc-swap:295`) queries a COMPLETED run of `quick-build-linux.yml` at the sha and
  sets `TG_VERDICT=green|red|absent` — bounded by `OC_SWAP_TRUNK_TIMEOUT` (60 s default), so it
  never hangs. It also exports `TG_PENDING_ID` (the in-flight run id, empty when nothing is
  running), because `absent` has two shapes: **a FINAL absent** (no run ever finished for this
  sha — including the #292 cancelled-only case, which refuses IMMEDIATELY) and an
  **UNFINISHED measurement** (a run is still in flight). #1162 (2026-12-02): the second shape
  is WAITED on — re-reading every `OC_SWAP_TRUNK_POLL` (30 s) for up to `OC_SWAP_TRUNK_WAIT`
  (2700 s) — instead of refused, because a chain once died on 12 `trunk-gate-absent` polls
  while run 46784506389 concluded green for that same sha 26 min later. Expiry is still rc 4
  and still holds the swap. A non-green verdict holds the SWAP (`:660`), and the `red` arm stamps the
  ship-ontology terminal `FAILED_TRUNK_RED`; `absent` stamps nothing, because "never measured"
  is not "measured red". The PRE-merge PR-lane gate (`oc-ship` LEG1) remains the substantive
  gate on the way IN; the carrier's run for the landed sha is what proves the MERGED tree.
  **Never read `main`'s workflow files as evidence about the fork's CI** — and never read the
  carrier's push-run green as "main is healthy" in general: it proves the shipped feature set
  compiles and its tests pass on that one tree, nothing about the carrier matrix as a whole.
  **AND `ci.yml` was never that gate:** `ci-lane-impl.yml` has four jobs — `order-gates`,
  `linux-amd64`, `lint`, `pr-gates-nextest` — and **no audit job at all** (the only `audit`
  strings in it name the `oc-audit-ship` TOOL). So a red Cargo Audit in `ci.yml` never blocked a
  lane's merge; asserting otherwise is a measured error.

## EAGAIN in a gate is box saturation

- **`EAGAIN` / `Errno 11` / `can't start new thread` in a gate is BOX SATURATION, never a gate
  defect (c29 brain-scrub-2, from the 2026-10-30 incident).** A failure where the INSTRUMENT
  cannot start is not a finding about the SUBJECT (rule 7, one surface over). The diagnosis is
  a SAME-TURN read of the leaf cgroup's own `pids.current` / `pids.max` at the cgroup the
  process actually runs in (`/proc/self/cgroup`), walked UPWARD — the leaf is not always the
  binding one, and `systemctl show` can be answering confidently about a unit that does not
  exist. **Treat a runtime `pids.max` raise as SESSION-LIFETIME, never durable:** re-read
  before trusting any earlier raise, and re-apply it when the symptom returns. Measured
  2026-11-01: the cap silently came back at **`pids.max` 192** (with `pids.current` at 31) on a
  re-created cgroup, after having produced **twelve** phantom `can't start new thread` gate
  failures that read as a tooling regression. A lane that hits this again will file a gate
  defect and hold a ship — the stall class this bullet exists to prevent. **Open obligation:**
  whoever owns the daemon's launch path should make `TasksMax` real, so the raise stops being
  per-session folklore.

## tool_executions is 1.1 GB — assume no index

- **`tool_executions` is a 1.1 GB table, and an index is not something you may assume.**
  `session_id` and `created_at` are indexed; **`tool_name` has NONE**. The index is
  OPERATIONAL only — a rebuilt or replaced store starts bare, and a hand-built index is not a
  migration. **Check the plan before trusting the speed:** without a matching index,
  `WHERE session_id = …`, `WHERE tool_name = …` and `WHERE created_at > …` are full scans.
  `EXPLAIN QUERY PLAN` on
  `SELECT count(*) FROM tool_executions WHERE tool_name='bash'` returns `SCAN tool_executions`;
  unguarded that ran 1 m 40 s and a `timeout 45` guard turned it into `rc=124` with **empty
  stdout** (sqlite3 buffers its whole result, so a kill yields nothing). Use a **rowid-bounded
  window** — `WHERE rowid > ((SELECT max(rowid) FROM tool_executions) - 20000)` — which answers
  the same aggregates in under a second, and always pass `-readonly` (or
  `file:<db>?mode=ro`) so a stray write cannot take the daemon's lock. Two more traps measured
  in the same poll: `PRAGMA busy_timeout=N` **ECHOES `N` to stdout**, so
  `n=$(sqlite3 "$DB" "PRAGMA busy_timeout=30000; SELECT COUNT(*) …")` yields `30000\n98933` and
  the numeric test silently fails — use `sqlite3 -cmd ".timeout 30000" … | tail -1` instead; and
  a wrong column name (`no such column: success`) returns exit 1 as ordinary output, so read the
  shell's own `$?` rather than assuming a printed line means the query worked.
  **And a rate off this table is worth only its denominator**: `duration_ms` and `exit_code` are
  NULL on a substantial share of rows, so a latency percentile or an exit-code census describes
  a subset of the table, never all of it. State the denominator's completeness beside every
  rate, or the figure is a claim about an unstated subset.
  **Read the PROFILE store, not the root one** — `~/.opencrabs/profiles/<profile>/opencrabs.db`
  is the daemon's live database; `~/.opencrabs/opencrabs.db` is the DEFAULT-profile store, a
  different database with a different row population. A
  query that parses, resolves and returns plausible counts from the wrong file is the failure
  this bullet exists to prevent.
## SQL routing rules

- **SQL routing rules — which table gets which access (HQ amendment, factory #309, 2026-12-02).**
  Measured cost of getting this wrong, factory #309: a `LIKE '%…%'` over `messages.content`
  across all sessions ran **>170 s** in one lane and was killed unfinished; a census
  `LIKE` in another sat **27 m 38 s**; two more were killed or timed out. The same
  question through the right surface answers in milliseconds.
  1. **Never `LIKE '%term%'` on `messages.content` cross-session.** Cross-session text search
     → `session_search` `session='all'` — it is **FTS-backed since 2026-12-02** (#855: ops
     store `messages_fts` built; MATCH 9.3 ms warm / 3.6 s cold per the Database lane; the
     tool REFUSES with an error rather than fall back to `LIKE` when the index is missing —
     verified at deployed sha `00b3b441d`). Substring within one session → pass `session=<id>`
     (the scoped arm is a bounded LIKE — fast by construction). FTS MATCH is blind to partial
     words and camelCase: an empty hit on a term you know exists is a tokenizer miss, not
     absence — fall back to a scoped `session=` LIKE before concluding anything.
  2. **`tool_executions` has no FTS and needs none** — its census queries take the
     rowid-bounded window above (this bullet) and **state the window** beside the number.
  3. **`EXPLAIN QUERY PLAN` before trusting a timing.** A `SCAN` over a >100k-row table
     measures the box, not the query — the plan, not the stopwatch, is the verdict.
  4. **Scope before scanning**: a leading `session_id`/`chat_id`/rowid bound turns a table scan
     into an indexed probe. The 2026-12-02 box regime (load 36 on 4 cores, greps in D-state
     27–32 min) turned even innocent counts into minutes — see the load-regime rule in
     `TOOLS.md §session_search`, which governs every number this file quotes.
  5. **Every performance number carries its regime** — cold/warm AND the box load at the
     instant. The same query measured 3.6 s and 9.3 ms on this box within minutes
     (factory #309); a timing taken at load ≥ cores×2 is a box reading, not a query reading.
## A second grep --include voids the filter

- **A second `--include` on `grep -r` VOIDS the filter — the patterns are OR-additive.** Measured
  2026-11-20 (tool poll, lane `a38499fc`): `grep -rn "X" . --include=*.md --include=*` scans
  **every** file in the tree, because `--include=*` matches everything and ORs with the first, at
  5 m 35 s per run. One `--include` plus a bounded path is the only correct shape; `--exclude` is
  subtractive and composes safely, `--include` does not. Verify with `--include` alone before
  adding a second.
