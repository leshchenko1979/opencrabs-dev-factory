# How to tell a cancelled job's cause apart — research, 2026-12-07

**Question.** A CI job ends with conclusion `cancelled`. Was it cancelled from
OUTSIDE, or did it burn its own `timeout-minutes` wall? `oc-gate` must name which,
because the two demand opposite responses: a wall-burn is a RED-class gate problem,
a supersede is churn that must NOT be reported as failure.

## The population measured

**241 cancelled jobs**, annotation stream captured from the fork's Actions runs
(raw capture `/tmp/jobann.txt`, 241 rows, one per cancelled job). Every row is the
job's full check-run annotation stream, tab-separated from its job id.

## Every signal GitHub exposes, and what each can actually decide

| Signal | Where | Decides cause? | Why / why not |
|---|---|---|---|
| `conclusion` | run + job | **No** | `cancelled` is one value for every cause. |
| `startedAt` / `completedAt` | job | **No** | Measured both directions: 55m elapsed against a 45m wall (supersede that started long before), and 45m elapsed for BOTH a genuine TIMEOUT and a SUPERSEDED. Elapsed neither bounds nor implies the wall. |
| `canceling_actor` | run | **No** | `null` on every one of the sampled runs. |
| `triggering_actor` | run | **No** | Names who STARTED the run, never who cancelled it. |
| job **log** | `gh run view --log` | **No** | Every cause prints the identical line `##[error]The operation was canceled.` Verified on runs 44575574209 (deliberate cancel) and 44552738378 (supersede) — byte-identical. |
| `timeout-minutes` in the yml | workflow file | **No, as used** | It is per-JOB. A flat maximum over the file pairs a job with a wall it does not have. |
| **check-run annotations** | `repos/{repo}/check-runs/{job}/annotations` | **YES** | GitHub STATES the cause in words, and for a timeout states the wall itself. |

## The annotation vocabulary — measured, not assumed

Classified all 241 jobs by first match over the annotation text:

| Class | Jobs | Message shape |
|---|---|---|
| `SUPERSEDED` (group named) | **118** | `Canceling since a higher priority waiting request for prchecks-<sha> exists` |
| `SELF_CANCEL` (actor named) | **64** | `The run was canceled by @<actor>` |
| `TIMEOUT` (wall named) | **47** | `The job has exceeded the maximum execution time of 45m0s` |
| no annotation at all | **12** | empty stream — honest `NOT-ESTABLISHED` |

**241 of 241 explained. Zero TIMEOUT × SUPERSEDED co-occurrence**, so first-match
is sound and no precedence puzzle exists between those two.

Two structural facts fall out:

- **The TIMEOUT message carries the wall.** `… of 45m0s` — no yml fetch, no parse,
  no pairing problem. The figure is quoted from GitHub, not inferred.
- **The SUPERSEDE message carries the concurrency GROUP** (`prchecks-<sha>`), which
  `gh run list` cannot expose. The old sha-pin probe was a proxy for exactly this.

## Why the old rule was wrong, in numbers

The deleted rule was: `TIMEOUT iff elapsed >= (flat max timeout-minutes over the whole file) * 60`.

On this population every one of the 47 genuine timeouts burned a **45m** wall, so
elapsed ≥ 2700s. The flat maximum was 60m before HQ's `linux-amd64` raise and 90m after:

| Rule | 45m jobs judged | Verdict |
|---|---|---|
| flat max **60m** (pre-`361a60a46`) | 47 | threshold 3600s > 2700s → **all 47 MISS → NOT-ESTABLISHED** |
| flat max **90m** (post) | 47 | threshold 5400s > 2700s → **all 47 MISS → NOT-ESTABLISHED** |
| annotation rule | 47 | **all 47 TIMEOUT** |

**47 of 47 real timeouts were misdiagnosed as "cause not established"** — every one
would have sent a lane hunting a concurrency collision that never existed. This is
the exact failure issue #5 was filed to remove, and the tool got its own founding
case wrong.

A second, independent defect: `_c_job_id` read `.id`, but `gh run view --json jobs`
exposes **`databaseId`**. So the id was empty on every real run, the annotation
lookup was skipped entirely, and #93's self-cancel probe was dead code. Its selftest
arm passed because the fixture emitted `"id"` — the arm agreed with the bug.

## Retraction of an earlier claim

An earlier answer in this session said "zero genuine timeouts, so the gain is zero".
That was measured on a 24-job sample where the maximum elapsed was 15.5m. On the
241-job population the answer is **47**. The earlier figure was a small-sample
artifact and is withdrawn.

## The design that shipped

1. `TIMEOUT` — from the annotation alone, wall quoted from the message. Needs no
   probe, no yml fetch, no elapsed arithmetic.
2. Same-group superseder **proven by the sha-pin probe** — outranks a human
   annotation, because GitHub credits a concurrency cancel to whoever triggered the
   superseding run, so an actor line cannot distinguish the two. The probe can.
3. Residual, from the annotation's own words: group line → `SUPERSEDED` (with the
   group), actor line → `SELF_CANCEL` (bot attribution names no class).
4. Nothing named → `NOT-ESTABLISHED`, disclosed as such. A guessed cause is worse
   than an honest gap.

Deleted with the old rule: the yml content fetch, the reusable-callee follow, and
the `sort -n | tail -1` flat maximum.
