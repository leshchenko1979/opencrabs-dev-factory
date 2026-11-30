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
"""

from __future__ import annotations

import json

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


@pytest.fixture
def env(state_dir, scratch):
    log = scratch.path / "tools256.log"
    return {"OC_DEPLOY_STATE_DIR": str(state_dir),
            "OC_TOOLS_LOG": str(log),
            "OC_TOOLS_NOLOG": "0"}, log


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
