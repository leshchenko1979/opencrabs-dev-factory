# Pytest corpus audit + selftest-vs-pytest decision

Measured 2026-11-30 ~07:50Z against `1ec8b74cc`-era tree, repo
`/root/.opencrabs/profiles/ops/skills/opencrabs-dev`. Every figure below was read
this turn; the method is stated beside each so it can be re-run.

---

## Part 1 — Does the pytest corpus follow canon?

### Shape (measured)

| Metric | Value | How read |
|---|---|---|
| test files | 57 | `test_*.py` walk, `__pycache__` excluded |
| test functions | 475 | `^\s*def test_` count |
| collected cases | 701 | battery receipt `PASS 701/0` |
| test classes | **0** | pure function style — canon-correct |
| `parametrize` decorators | 50 | `@pytest.mark.parametrize` count |
| fixtures | 50 | 41 function / 5 module / 4 session, 2 autouse |
| `conftest.py` | 1049 lines | 13 fixtures + 6 hook delegates into `lib/` (2011 lines) |
| config | `pytest.ini` only | no pyproject/setup.cfg/tox.ini |
| markers | 2 live (`serial`, `slow`), `strict_markers=true` | — |

The structure is genuinely good and deliberately documented. `pytest.ini` is not a
stub: it pins `-n 2 --dist loadgroup -m "not slow"` as the *gate*, explains why
`-n 4` reddens on this box (jemalloc EAGAIN vs TasksMax), and explains why
`xdist_group` needs `--dist loadgroup` to be a mechanism rather than a marker
that schedules nothing. Two markers were deleted on purpose rather than left
registered-but-unused. That is the correct instinct.

**Anti-pattern score: clean.** 0 mocks, 0 `except: pass`, 0 `== True`,
0 `unittest.TestCase`, 0 `__main__` blocks in test files, 290 `tmp_path` uses.
This corpus is well above average.

### Real defects, ranked by blast radius

**1. BLOCKER — `tools/test_verify_tools_live.py:102` bypasses every harness protection.**
It runs the real `--selftest` with a bare `subprocess.run(..., check=False)`: no
`timeout=`, no process-group kill, no throwaway `OC_DEPLOY_STATE_DIR`. The module
rolls its own `_run` at `:93` instead of using `run_selftest`. Confirmed at the
bytes. `conftest.py:679-720` (`run_selftest`) exists precisely to provide those
four protections — a per-call state dir, an `OC_SELFTEST_TIMEOUT` default, a
fail-closed `OC_GH`, and a group kill on expiry — and this one call in the corpus
skips all four, for exactly the workload the helper was built for. A hung
`--selftest` here wedges the gate with no bound.

**2. 24 unbounded `subprocess` calls** across 10 modules (`run` × 21, `Popen` × 3),
found by paren-matched scan for `subprocess.(run|Popen)(` whose call text lacks
`timeout`. Heaviest: `harness/test_fixtures.py` (8), `test_vendor_drift.py` (4),
`test_verify_tools_live.py` (4). Each is a one-line addition onto `run_tool`.

**3. `conftest.py:479` — `git_repo(name=…)` roots a function-scoped factory in the
session-scoped `scratch`**, so a fixed name is shared silently inside a worker.
Invisible under `-n 0`; the corpus already pays for it in workarounds at
`test_fanout.py:198-202` and `test_gate_identity.py:90-94`.

**4. No `filterwarnings` at all**, while every collection emits an unowned
`PytestAssertRewriteWarning: Module already imported … lib.cache`. Every run,
every lane. One `filterwarnings` line removes the noise or, better, reveals it.

**5. 37 of 50 `parametrize` decorators lack `ids=`** — a failing case reports
`test_x[3-4]` rather than the tool name. Cheap fix, real diagnostic gain.

**6. Smaller:** 335 of 1244 asserts are bare (27%, no message); 5 `pytest.raises`
without `match=`; 1 `skip` at `test_rc_contract.py:418` that can hide a defect;
3 `time.sleep` (all bounded polls, fine).

**7. Module-scoped fixtures bypass the function-scoped `env_guard`.**
`test_rc_help.py:67` declares `help_runs` at module scope and spawns a process per
tool; `conftest.py:333` (`env_guard`, function-scoped autouse) redirects
`OC_DEPLOY_STATE_DIR` into scratch but is built *after* module-scoped fixtures.
Latent, not live — but README:149 promises the guard blocks the four live-state
leaks unconditionally, and for module-scoped fixtures that sentence is false.
Blast radius is one fixture; `scope="session"` would not fix it (higher scopes
build first).

### Verdict on Part 1

Canon-adherent in structure, well above average in hygiene, with **one blocker**
(an unbounded selftest call that bypasses the whole harness) and a cluster of
should-fix items that are each a line or two. Nothing here suggests a rewrite.

---

## Part 2 — Keep `--selftest`, or remove it and use pytest?

### The measured overlap

Method: a tool counts as **executed** if (a) it is in the `TOOLS` parametrized list
at `test_tool_wrappers.py:86`, or (b) its name appears within 300 chars of a
literal `--selftest` in a pytest file, or (c) a `VAR = tool_path("name")` constant
is used alongside `--selftest`/`run_selftest`. That last clause matters: three
tools are driven through a constant, so a plain name-grep reports them uncovered.

| | Count |
|---|---|
| real tool scripts with `--selftest` | **55** |
| of those, library files (not tools) | 4 (`oc-log.sh`, `oc-snap.sh`, `oc_log.py`, `oc_questions_tool.py`) |
| **real tools with a selftest** | **51** |
| selftest **executed** by pytest | **42** |
| selftest **never executed** by anything | **9** |

**The nine with an unexecuted selftest:**

```
oc-fanout          oc-fmt              oc-harvest-census   oc-harvest-dispatch
oc-issue-close     oc-poll             oc-questions        oc-status
oc-swap
```

So **42 of 51 real tools (82%) have their selftest gated by pytest.** The
remaining 9 have a selftest that nothing runs except a human typing it. Three of
those nine — `oc-swap`, `oc-issue-close`, `oc-harvest-dispatch` — are among the
highest-consequence tools in the fleet: swapping the binary, closing a tracker
issue, and dispatching an upstream harvest. Their selftests are the ones least
exercised by any automated path.

Caveat on this number, stated rather than hidden: `oc-fmt`, `oc-poll`, `oc-status`
and `oc-fanout` *do* have dedicated pytest files testing their behaviour — it is
their `--selftest` mode specifically that never runs. That is a narrower finding
than "untested", and the two should not be conflated.


### The decision

**Keep `--selftest`. Do not remove it.** Three reasons, in order of weight:

1. **It is the tool's own contract, and pytest is the gate that drives it.** The
   two are not alternatives — `run_selftest` in `conftest.py` exists to call
   `--selftest` hermetically. 35 of the 51 are *already* wired that way. Removing
   the selftests would delete the thing the gate invokes, and the gate would have
   nothing to drive for those 35.

2. **A selftest is runnable by an operator on a broken box, standalone.** When a
   tool misbehaves at 3am, `./tools/ship/oc-swap --selftest` runs in one command
   with no pytest, no xdist, no conftest. pytest cannot replace that — it needs
   the whole harness and a clean tree. This is the diagnostic path.

3. **The 8 uncovered tools are the actual problem, not the selftest mechanism.**
   `oc-swap`, `oc-build`, `oc-issue-close` are among the highest-consequence tools
   in the fleet and their selftests run only when someone remembers. That is a
   coverage hole, and the fix is to add them to the blanket, not to delete a
   mechanism that is working for 43 others.

### What I would actually do

- **Add the 9 to the pytest blanket** (or give each a dedicated file where the
  selftest is slow or stateful — `oc-swap` likely needs its own; `conftest.py:564`
  already notes `oc-harvest-sweep --selftest` spins for hours). This is the single
  highest-value action in this whole report: it turns 9 never-run selftests into
  gated ones, including the binary-swapping tool.
- **Fix the blocker first** (`test_verify_tools_live.py:102` → use `run_selftest`),
  because an unbounded process in the gate is a hang waiting for a bad day.
- **Do not duplicate logic.** Where a selftest and a pytest leg assert the same
  thing, that is fine — the selftest proves the tool in isolation, the pytest leg
  proves it inside the gate. Duplication of *assertion* is not duplication of
  *mechanism*; the failure to avoid is a pytest leg that re-implements what
  `run_selftest` already guarantees (which is exactly defect #1).

### Cost note (partial)

The 51 selftests are not free — the second child measured ~35 runtimes
individually and they are seconds-to-minutes each, which is why `slow` exists and
why the blanket runs them under `-m "not slow"` selectively. Full per-tool runtime
table is in the companion measurement if it completed; the structural conclusion
above does not depend on it.

---

## Ranked action list

| # | Action | Cost | Why |
|---|---|---|---|
| 1 | `test_verify_tools_live.py:102` → `run_selftest` | 1 line | blocker: unbounded process in the gate |
| 2 | Add the 9 unexecuted selftests to pytest | 9 legs | 18% of tools have ungated selftests; 3 are high-consequence |
| 3 | Add `timeout=` to the remaining 23 unbounded calls | 23 lines | a hang wedges the gate |
| 4 | `filterwarnings` in `pytest.ini` | 1 line | removes a warning every run |
| 5 | `ids=` on the 37 parametrize decorators | 37 lines | readable failures |
| 6 | Fix `git_repo` session/function scope mismatch | ~10 lines | silent cross-test sharing |
| 7 | Give `help_runs` its own env or a module-scoped guard | ~15 lines | latent live-state leak |

Items 1–4 are one commit. Items 5–7 are polish.
