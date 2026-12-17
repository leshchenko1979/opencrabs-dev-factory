"""`oc-build` gate refusals must reach the tools.log `extra{}` (factory #256).

THE DEFECT: `oc-build` carries 15 gate-refusal `die` sites that set
`OC_DEPLOY_GATE=<cause>`, and `RC-CONTRACT.md` promises each refusal carries
that machine-readable token — but NOTHING wrote it into the journal row. Every
refusal landed as `extra:{}`, so a census could not count refusals at all.
Measured on the live log: 41 `oc-build` exit=2 rows, 0 of them naming a gate.

THE FIX: `die()` — the ONE shared refusal helper in `lib/oc-deploy-lib.sh`,
which all 15 sites call — now extracts the token and writes it as
`extra.gate`. A `die` with no token writes nothing, so a plain usage error keeps
its row shape.

EVERY LEG IS A REAL PROCESS that dies on argument validation in about a second:
no carrier read, no network, no git. The `OC_TOOLS_LOG` is pinned into the
scratch tree, and `OC_TOOLS_NOLOG` is UNSET (the battery exports it as 1
globally, which would suppress the journal and let every assertion here pass on
a missing file).

#291 — THE CARRIER SEAM. That "no network" claim was FALSE, and the legs were
green by luck. `oc-build ship` resolves an omitted `--features` through
`oc-features`, whose defaults are `OC_CARRIER_REPO` and `OC_CARRIER_GH`
(tools/ship/oc-features:74, :137) — neither of which this module pinned, so
`ship` (no `--sha`) reached the real `gh api` against the fork ref — then the
carrier branch `leshchenko1979/opencrabs@ci/quick-build-linux`, `main` since
#410 retired the carrier (2026-12-17) — BEFORE the missing-sha gate could
fire::

    oc-features: carrier yml unreadable at leshchenko1979/opencrabs@ci/quick-build-linux
                 (gh api rc=1) — no fallback read (rc 3)

Measured 2026-12-01: this leg took 88.6 s inside a full battery (a live API
round trip that failed) and asserted `missing-sha` on a carrier error, while
passing in 6 s standalone. Same sink as #291's `_ship()`; both seams are pinned
here in the shape `oc-features`' own selftest uses (a fixture repo with a
GITHUB-SHAPED origin, plus a stub `gh` serving the pinned yml).
"""

from __future__ import annotations

import json
import os

import pytest

import conftest as cf

BUILD = cf.tool_path("oc-build")
LIB = cf.TOOLS_DIR / "lib" / "oc-deploy-lib.sh"


def _rows(log_path):
    if not log_path.exists():
        return []
    out = []
    for line in log_path.read_text(errors="replace").splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            out.append(json.loads(line))
        except ValueError:
            continue
    return out


# The carrier yml the fixture repo serves: a `features:` input with a
# `default:`, which is all `oc-features` extracts. Held here, not read from the
# checkout, so the leg cannot go red because somebody edited the workflow.
CARRIER_YML = """name: quick-build-linux
on:
  workflow_dispatch:
    inputs:
      source_ref:
        description: full 40-char sha
        required: true
      features:
        description: 'Cargo feature set passed to --features (comma-separated)'
        required: false
        default: 'telegram,code-graph,browser,eval'
jobs:
  build:
    runs-on: ubuntu-latest
"""

# The carrier `gh` stub: answers the ONE read `oc-features` makes and fails
# LOUDLY on anything else, so a seam that regresses to the live `gh` cannot
# pass quietly.
CARRIER_GH_STUB = """#!/usr/bin/env bash
for a in "$@"; do
  case "$a" in
    repos/*/contents/*) cat "$OC_CARRIER_FX"; exit 0 ;;
  esac
done
echo "carrier-gh stub: unexpected args: $*" >&2
exit 1
"""


@pytest.fixture
def env(state_dir, scratch, git_repo):
    log = scratch.path / "tools256.log"
    # #291: `ship` with no `--sha` reaches oc-features BEFORE the missing-sha
    # gate, so an unpinned carrier seam turns these legs into live network
    # calls. The origin is a GITHUB-SHAPED slug because the read is remote by
    # construction — a local bare remote cannot serve it.
    carrier = git_repo(name="token-carrier")
    carrier.git("remote", "add", "origin", "git@github.com:fixture/carrier.git")
    yml = scratch.path / "token-carrier.yml"
    yml.write_text(CARRIER_YML)
    gh = scratch.path / "token-carrier-gh"
    gh.write_text(CARRIER_GH_STUB)
    os.chmod(gh, 0o755)
    return {"OC_DEPLOY_STATE_DIR": str(state_dir),
            "OC_TOOLS_LOG": str(log),
            "OC_TOOLS_NOLOG": "0",
            "OC_CARRIER_REPO": str(carrier.path),
            "OC_CARRIER_GH": str(gh),
            "OC_CARRIER_FX": str(yml)}, log


def test_gate_refusal_reaches_the_journal_extra(run_tool, env):
    """THE #256 LEG: `ship` with no `--sha` refuses with a token, and the row
    says which gate. Before the fix this row was `extra:{}`."""
    e, log = env
    res = run_tool([str(BUILD), "ship"], timeout=180, env=e)
    assert res.rc == 2, "rc=%s, want 2 (gate refusal); err=%r" % (res.rc, res.err[-400:])
    assert "OC_DEPLOY_GATE=missing-sha" in res.err, res.err[-400:]
    rows = [r for r in _rows(log) if r.get("tool") == "oc-build"]
    assert rows, "no oc-build row was journaled at %s" % log
    row = rows[-1]
    assert row.get("exit") == 2, row
    assert row.get("extra", {}).get("gate") == "missing-sha", (
        "the gate token never reached extra{}: %r" % (row.get("extra"),))


def test_a_second_gate_cause_is_also_named(run_tool, env):
    """A different refusal must name ITS OWN cause — not a constant.

    `--wait` without `--execute` is a distinct site (wait-plan-mode) that fires
    BEFORE the sha check, so this leg cannot be satisfied by one hardcoded
    token.
    """
    e, log = env
    res = run_tool([str(BUILD), "ship", "--wait", "60"], timeout=180, env=e)
    assert res.rc == 2, "rc=%s; err=%r" % (res.rc, res.err[-400:])
    rows = [r for r in _rows(log) if r.get("tool") == "oc-build"]
    assert rows, "no oc-build row journaled"
    assert rows[-1].get("extra", {}).get("gate") == "wait-plan-mode", (
        "wrong or missing cause: %r" % (rows[-1].get("extra"),))


def test_control_a_non_gate_die_leaves_extra_empty(run_tool, env):
    """NEGATIVE control: a usage error carrying NO token must not invent one.

    Without this, a helper that wrote a constant would pass the legs above.
    """
    e, log = env
    res = run_tool([str(BUILD), "--bogus-verb"], timeout=180, env=e)
    assert res.rc != 0, "unknown verb should refuse; rc=%s" % res.rc
    assert "OC_DEPLOY_GATE=" not in res.err, res.err[-400:]
    rows = [r for r in _rows(log) if r.get("tool") == "oc-build"]
    if rows:
        assert not rows[-1].get("extra"), (
            "a tokenless refusal grew an extra{}: %r" % (rows[-1].get("extra"),))


@pytest.mark.parametrize("cause", [
    "missing-sha", "wait-plan-mode", "notify-poll-only", "wrong-checkout",
    "fetch-fail", "tip-not-fork-main", "rebase-needed", "rebase-conflict",
    "rebase-audit-failed", "order-gate-failed", "gate-arg-empty",
    "gate-inflight", "gate-missing", "gate-red", "gate-mismatch",
    "feature-mismatch", "override-needs-justification",
], ids=[
    "missing-sha", "wait-plan-mode", "notify-poll-only", "wrong-checkout",
    "fetch-fail", "tip-not-fork-main", "rebase-needed", "rebase-conflict",
    "rebase-audit-failed", "order-gate-failed", "gate-arg-empty",
    "gate-inflight", "gate-missing", "gate-red", "gate-mismatch",
    "feature-mismatch", "override-needs-justification",
])
def test_the_extractor_handles_every_real_cause(cause, run_tool, scratch):
    """Every cause the tree actually emits is extracted intact, end to end.

    The list is not invented: it is the union of `OC_DEPLOY_GATE=<cause>` in
    oc-build, oc-ship and the shared lib. A cause the extractor mangles is a
    cause the census would miscount.

    Behavioural, not a re-run of the sed: the lib is sourced exactly as a stage
    tool sources it, `die` is called, and the ROW it journals is read back.
    """
    log = scratch.path / ("gate-%s.log" % cause.replace(".", "_"))
    script = (
        '. "$1"; oc_log_init "oc-build" ship --sha x; '
        'trap \'oc_log_finish $?\' EXIT; '
        '. "$2"; '
        'die 2 "OC_DEPLOY_GATE=%s: some refusal text"' % cause)
    res = run_tool(["bash", "-c", script, "_",
                    str(cf.TOOLS_DIR / "lib" / "oc-log.sh"), str(LIB)],
                   timeout=60,
                   env={"OC_TOOLS_NOLOG": "0", "OC_TOOLS_LOG": str(log)})
    assert res.rc == 2, "die should exit 2; rc=%s err=%r" % (res.rc, res.err[-300:])
    rows = [r for r in _rows(log) if r.get("tool") == "oc-build"]
    assert rows, "no row journaled for %r (log=%s)" % (cause, log)
    assert rows[-1].get("extra", {}).get("gate") == cause, (
        "extractor mangled %r -> %r" % (cause, rows[-1].get("extra")))


def test_the_helper_is_the_single_shared_die(run_tool):
    """`die` calls `oc_gate_token` — the fix must live at the ONE shared helper.

    Pinned structurally: a second private copy of the extraction in a stage tool
    would drift, and the next gate site added to `oc-build` would be invisible.
    """
    text = LIB.read_text()
    die_line = [ln for ln in text.splitlines() if ln.startswith("die()")]
    assert die_line, "no die() in %s" % LIB
    assert "oc_gate_token" in die_line[0], (
        "die() does not route through oc_gate_token: %r" % die_line[0])
    assert "oc_gate_token()" in text, "the helper itself is missing"
