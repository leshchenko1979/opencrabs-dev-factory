# Landing pipeline: can the editor push straight through? (2026-12-04)

Measured on `leshchenko1979/opencrabs` at `origin/main` `4c921431c`.

## Numbers

| Quantity | Value | Source |
|---|---|---|
| Branch gate (`pr-checks.yml`) last 60 | 42 success / 10 failure / 7 cancelled | `gh run list` |
| Branch gate wall (success+failure) | median **21.1 min**, p90 30.7, max 56.1 | same, n=52 |
| Trunk gate last 42 | 23 success / 18 cancelled | `gh run list` |
| Trunk gate wall (success only) | median **36.5 min**, max 45.6 | same, n=23 |
| Trunk gate concurrency | `fork-trunk-gate-${{ github.ref }}`, `cancel-in-progress: true` | workflow `:55-57` |
| Trunk gate job wall | 65 min (was 45; #311) | workflow `:130` |
| Distinct branch-gate heads, last 40 runs | 29 | `gh run list --json headSha` |
| ...green AND still live branch tip AND not on main | **1** | cross-ref against 905 remote branches |
| ...and that one was already landed | `git cherry` shows `-`; patch-id `63176db8…` identical on branch tip and landed sha | `git cherry`, `git patch-id` |
| Remote branches | 905 | `git for-each-ref` |

## Verdicts

1. **Editor pushes straight to main: strictly worse.** The trunk gate fires on push anyway, so the
   verdict just arrives later — 36.5 min median instead of 21.1 — and a red stops being "branch
   rejected" and becomes "trunk red, `oc-swap` refuses, production frozen". The branch gate is the
   filter that keeps trunk red at 0 in 32 completed runs. Removing it converts a rare event into a
   routine one, for 15.4 minutes of feedback.

2. **A branch-CI monitor has no queue to drain.** Landable green tips that are not already on trunk:
   1 of 29 recently gated heads, and that one was already landed (patch present in main, branch just
   never deleted). A monitor keyed on "green tip not an ancestor of main" would re-land it forever —
   patch-id dedupe is mandatory, and `oc-land` already has it (`NOTHING-TO-LAND`).

3. **The real bottleneck is not landing, it is the trunk gate's 43% cancellation.** The gate is
   ref-keyed with `cancel-in-progress`, so every landing cancels the in-flight trunk run; a cancelled
   run yields no verdict, and `oc-swap` refuses a tree with no verdict. Landing more often therefore
   ships *less*. This is the constraint that argues for batching landings, not for firing one per
   green tip.

4. **One monitor, and it already exists.** `oc-ship --from-main` discovers the delta and ships it.
   The only missing link is that nothing lands automatically — and that link does not need a monitor:
   the gate's own completion event is the trigger.

## Recommended shape

```
push -> branch gate (21 min) --red--> notify editor, done
                             --green-> land (oc-land, seconds) -> trunk gate -> oc-ship
```

One new moving part at most: a final job in `pr-checks.yml` on success that invokes the landing verb.
No polling monitor, no cron, no second daemon. If that job is judged too much trust in CI, the
editor's own turn does the same thing in one call — which is what happened on 2026-12-03 22:04Z.
