# SHIPPER finding — a superseded trunk-gate run is CANCELLED, so the sha it gated can never be swapped

Discovered 2026-12-01 by the SHIPPER lane (Ship: Chain Owner) while doing Duty S1.

## Symptom

`deployed.sha` = `86ca19329d0e734c82ce9b88b70699f370290b66` (swapped 2026-12-01T10:19:07Z).
`origin/main` = `f1373864499aae2196efdb2dfa6dd1190deea034` — **14 commits ahead, undeployed**.

Five chains failed on 2026-12-01 between 10:48Z and 14:10Z, all of them in the
deploy half of the chain, never in the gate:

| chain | sha | terminal row |
|---|---|---|
| CHAIN-552659eb-20261201T104711Z | 552659eb | FAIL |
| CHAIN-f17e119a-20261201T122347Z | f17e119a | FAIL |
| CHAIN-5dff0c16-20261201T134141Z | 5dff0c16 | `LEG5 swap NOT confirmed after 12 polls (deployed=86ca1932 expected=5dff0c16)` → `FAIL rc=6` |
| CHAIN-d562e1f0-20261201T134337Z | d562e1f0 | `LEG4 ship INFRA rc=2` → `FAIL rc=6` |
| CHAIN-6bbc5d70-20261201T060358Z | 6bbc5d70 | `FAIL` |

## Mechanism

`fork-trunk-gate.yml` on fork `main` declares:

```yaml
concurrency:
  group: fork-trunk-gate-${{ github.ref }}
  cancel-in-progress: true
```

Every push to `main` therefore **cancels the in-flight trunk-gate run** for the
previous tip. A sha can only obtain a trunk verdict if it stays the tip for a full
gate (~15 min). Measured — `gh run list --workflow=436295842 --branch=main`:

| run | sha | conclusion |
|---|---|---|
| 46677765334 | f13738644 | in_progress (fmt success, clippy+nextest running) |
| 46672578587 | 6c0ee0c7 | **cancelled** |
| 46668163948 | 8ea3f74b | **cancelled** |
| 46667148150 | 3f72e8a3 | **cancelled** |
| 46659906257 | 5dff0c16 | **cancelled** |
| 46646734898 | f17e119a | **cancelled** |

The swap leg requires a trunk verdict **for the sha being swapped**, and the shadow
journal shows exactly the two refusals that follow
(`~/.opencrabs/profiles/ops/opencrabs-dev/oc-deploy-shadow.log`):

```
2026-12-01T13:58:36Z swap 5dff0c16 ... trunk-gate-absent stage=S3
2026-12-01T14:37:29Z swap 3f72e8a3 ... trunk-gate-red    stage=S3
```

So: the trunk gate is a *tip* verdict, the swap demands a *sha* verdict, and
`cancel-in-progress: true` guarantees a non-tip sha has neither. With editors landing
every 10–20 min (as they did all afternoon), **no sha survives long enough to be
swappable**, and every chain dies at LEG5 with rc 6.

## Second gap, independently confirmed

`shipper.md` records that **`oc-ship --from-main` does not exist yet** — verified: `grep
-n 'from-main\|from_main' tools/ship/oc-ship` returns no hits. Consequence: for a sha
already contained in `origin/main`, `oc-ship --sha <sha> --branch <branch>` dies
`ALREADY-LANDED (rc 5): ... Do NOT re-gate` (oc-ship:3068-3069). **There is no tool
entry point that takes an already-landed main tip to DEPLOYED.** That is the gap the
2026-11-30 landing ruling names and has not yet closed.

## Why this is a FACTORY issue, not a binary issue

The defect is CI/process automation (`fork-trunk-gate.yml` concurrency semantics plus a
missing `oc-ship` entry point). Per SKILL.md § ISSUE ROUTING that is
`leshchenko1979/opencrabs-dev-factory`, not the binary tracker.

## Not proposed here

No fix is designed in this note. The shipper lane never edits code. Two candidate
shapes exist (drop `cancel-in-progress` for this workflow; or let the swap accept the
verdict of the NEXT run that contains the sha as an ancestor; or build `--from-main`) —
choosing one is a design decision for the owning lane.
