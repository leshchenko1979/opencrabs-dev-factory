# ship/CI desugaring — cleanup pass 2026-12-17

Owner order: "Clean up and simplify the shipping process. No backwards compatibility needed, clean up accretion."
Fork CI is now four workflows on origin/main (`cache-sweep.yml`, `ci-shared.yml`, `gate.yml`, `ship-linux.yml`); the
carrier branch `ci/quick-build-linux` is deleted (tag `archive/ci-quick-build-linux-20261217`). Anything that exists
only to bridge the 2026-12-17 rename, or to accept-and-ignore a retired flag, is dead weight.

| item | size / lines | callers | verdict |
|---|---|---|---|
| `tools/lib/oc-workflow-compat.sh` (`oc_wf_resolve` / `oc_wf_family` / `oc_wf_same`) | 100 ln | `harvest/oc-gate:122,2772-2776`; `lib/oc-deploy-lib.sh:103-118` (`oc_deploy_wf`, used by `oc-build:309,363,1052,1123,1276`, `oc-status:790,821,888`, `oc-swap:317`); `ship/oc-audit-ship:39,278-279`; `ship/oc-build:176-179`; `ship/oc-features:61,163-164`; `ship/oc-ship:339,3251-3256`; `ship/oc-ship-watch:178,1339-1343` | **DELETE.** Inline the new-only names (`ship-linux.yml`, `gate.yml`, `ci-shared.yml`) at every site; drop the `oc_deploy_wf` wrapper and use `$WF` |
| `tools/tests/pytest/tools/test_workflow_compat.py` | 254 ln / 24 legs | the battery | **DELETE** with the lib it pins |
| old-name literals in live code/tests (`quick-build-linux`, `pr-checks.yml`, `ci-lane-impl`) | ~98 hits in 20 files | see above + `deploy-selftest.sh`, `oc-swap:779,788,843,851` (message defaults), `oc-ship:3269-3272` (dry-run echo), test stubs | **REPOINT** to the current names; historical comments kept where they explain a retirement |
| `tools/ship/oc-ship-watch.2026-12-14T034932.bak` | 244 KB, untracked | none | **DELETE** |
| `oc-ship --test-threads` / `OC_SHIPCHAIN_TEST_THREADS` accept-and-ignore shim | ~40 ln across 5 sites (`:115`, `:1675-1695`, `:2119-2128`, `:3375-3387`) | no live caller; 4 selftest legs + `negctl-39` | **DELETE**: flag becomes an ordinary `unknown flag` rc 2; env var ignored |
| `oc-ship` `OC_SHIP_ALLOW_STALE_TOOLS=1` escape hatch | `:2715`, `:2760-2761`, `:2774` | operator, on purpose (escape hatch) | **KEEP — brief corrected 2026-12-18.** Not an accept-and-ignore shim: a 3-line override in front of a `die 3` whose purpose is to stop a lane spending a ~25-min gate and a push to reach `oc-verify-order 'ledger not found'`. "none in tests" is true of most escape hatches and is the point of one. **Untouched by this cleanup: zero added/removed lines.** |
| `oc-ship` landing-verb fence (`--sha S --branch B`) + `legs 1-3 RETIRED` prose | `:2312-2343`, `:3322-3335` | selftest legs 5255/5294; `--dry-run` rehearsal | **KEEP** (fence is a live refusal, not an accept-and-ignore; `--dry-run` rehearsal is blessed in `shipper.md`) |
| `oc-gate --test-threads` accept-and-ignore | `oc-gate:2544-2549`, `:3038-3056` | selftest legs 2151-2202, `negctl-33`, `negctl-39` | **KEEP this pass** (owner brief named the oc-ship shims; oc-gate's has a yml-contract rc-4 arm) |
| `oc-gate` `ci-lane-impl.yml` stub arm | `oc-gate:551-572` | selftest fixture only | **REPOINT** to `ci-shared.yml` |

Also updated to match: `tools/docs/RC-CONTRACT.md` (§tool refs/filenames paragraph; oc-ship flag notes),
`shipper.md` (`--test-threads` warning → the flag no longer exists), `reference-ship-traps.md`/`reference-glossary.md`
where they still name `quick-build-linux.yml` as live.
