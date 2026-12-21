"""`lib/oc_chain_predicates.py` — the four pure chain-exit predicates from oc-ship.

Moved out of ``tools/ship/oc-ship`` under factory #419 option B (pure logic in
Python, bash orchestration kept as a thin shim):

    chain_remedy          rc -> the wake legend prose
    chain_rearm_action    rc + die msg + gate state -> the #78 re-arm action
    chain_refusal_class   rc + die msg -> the #161 structured refusal key
    chain_cancel_class    signalled flag -> the #161 CANCELLED key

EVERY case below is the bash arm as it stood in oc-ship — the tables the
ship-selftest legs at :1026-1076 and :4118-4195 pinned — plus the
empty/absent-argument edges they did not cover.

The bash call sites are proven behaviourally unchanged by THREE kinds of leg:

  1. the SHIM legs — awk-extract each function body from the real oc-ship and
     run it the way ship-selftest does, so the extractor still finds a flat
     function and the shim routes into this module;
  2. the PARITY legs — shim output is byte-identical to the module's;
  3. ship-selftest's own battery (``oc-ship --selftest``), where the 21
     extractor-dependent pins and the rc-4 legend arm still pass.
"""

from __future__ import annotations

import ast
import os
import subprocess
import sys

import pytest

import conftest as cf

MOD = cf.TOOLS_DIR / "lib" / "oc_chain_predicates.py"
SHIP = cf.TOOLS_DIR / "ship" / "oc-ship"

sys.dont_write_bytecode = True


@pytest.fixture(scope="module")
def pred():
    """The module itself, imported from tools/lib (the ONE home)."""
    lib = str(cf.TOOLS_DIR / "lib")
    sys.path.insert(0, lib)
    try:
        import oc_chain_predicates
    finally:
        sys.path.remove(lib)
    return oc_chain_predicates


def _cli(fn, *args):
    """Module CLI -> CompletedProcess. Bytes, not str: the contract is
    byte-exact stdout with NO trailing newline."""
    return subprocess.run([sys.executable, str(MOD), fn, *args],
                          capture_output=True, timeout=60)


def test_module_parses():
    """ast.parse, not py_compile: never leave a __pycache__ in tools/lib."""
    ast.parse(MOD.read_text(encoding="utf-8"))


def test_cli_rejects_unknown_fn():
    r = _cli("no_such_fn")
    assert r.returncode == 2
    assert b"usage:" in r.stderr


def test_cli_rejects_a_bare_invocation():
    r = subprocess.run([sys.executable, str(MOD)], capture_output=True,
                       timeout=60)
    assert r.returncode == 2
    assert r.stdout == b"", "a refusal must not write to stdout"


# =============================================================================
# chain_remedy  (ship-selftest.sh:2807 pins the rc-4 legend's own prose)
# =============================================================================
REMEDY_LINES = [
    # rc 3 — precondition: names the fix and forbids --gated-run
    ("3", ["a PRECONDITION refused before any gate ran",
           "no gate name can satisfy it", "--gated-run",
           "missing Session-Id signature"]),
    # rc 4 — gate/order verdict; must state the #394 REFUSAL by name
    ("4", ["a GATE or ORDER verdict, not infra",
           "oc-land --sha <sha> --run <id>",
           "--gated-run is REFUSED there by name (#394)"]),
    # rc 5 — the unclassified class; names the OPPOSITE remedies and forbids
    # the blind rebase
    ("5", ["its own message is unavailable", "OPPOSITE remedies",
           "do NOT rebase", "ALREADY-LANDED"]),
    # rc 6 — infra; re-armed ONLY by MESSAGE, never a generic rc 6
    ("6", ["INFRASTRUCTURE, not a gate", "ONLY by MESSAGE",
           "RETRY THE READ", "never a generic rc 6"]),
    # rc 8 — build did not reach terminal; wait, do not re-dispatch
    ("8", ["carrier build did not reach a terminal state",
           "do NOT re-dispatch it", "oc-status poll --sha <sha> --execute"]),
]


@pytest.mark.parametrize("rc,needles", REMEDY_LINES,
                         ids=["rc%s" % c[0] for c in REMEDY_LINES])
def test_chain_remedy_arm(pred, rc, needles):
    out = pred.chain_remedy(rc)
    for needle in needles:
        assert needle in out, "rc=%s remedy lost %r in: %r" % (rc, needle, out)


def test_chain_remedy_rc4_states_the_refusal(pred):
    """#394: the legend says --gated-run is REFUSED on --from-main, and the
    dropped unchecked promise did not come back."""
    out = pred.chain_remedy("4")
    assert "REFUSED" in out
    assert "--from-main there is no landing left" in out
    assert "correct ONLY when that run still names" not in out


@pytest.mark.parametrize("rc", ["0", "1", "2", "7", "9", "10", "", "abc"])
def test_chain_remedy_unlisted_falls_back(pred, rc):
    """An rc outside the tool's own vocabulary points at the journal — it
    never invents a confidence the code does not carry."""
    out = pred.chain_remedy(rc)
    assert out == pred.REMEDY_FALLBACK
    assert out.startswith("re-read the chain journal for the failing leg")
    assert "not in a flag" in out


def test_chain_remedy_bytes_have_no_trailing_newline():
    """The bash arm used ``printf '%s'``. Callers capture the value in
    ``$( ... )``; a newline would be invisible in shell but breaks an exact
    byte compare."""
    for rc in ("3", "4", "5", "6", "8", "7"):
        r = _cli("chain_remedy", rc)
        assert r.returncode == 0, r.stderr.decode("utf-8", "replace")[-300:]
        assert r.stdout, "rc=%s produced nothing" % rc
        assert not r.stdout.endswith(b"\n"), (
            "printf '%%s' contract broken for rc=%s" % rc)
        r.stdout.decode("utf-8")  # must be valid UTF-8


# =============================================================================
# chain_rearm_action  (ship-selftest.sh:4118-4195, asserted in BOTH directions)
# =============================================================================
# (label, rc, die_msg, gate_run_id, gate_superseding, want)
REARM_CASES = [
    ("rearm-rc9-transient-retry", "9", "child returned 9", "", "",
     "transient-retry"),
    ("rearm-gate-infra-4", "6", "gate infra rc=4", "", "", "gate-redispatch"),
    ("rearm-gate-infra-7", "6", "gate infra rc=7", "", "", "gate-redispatch"),
    ("rearm-gate-infra-8", "6", "gate infra rc=8", "", "", "gate-redispatch"),
    ("norearm-gate-infra-4-witnessed-run", "6", "gate infra rc=4",
     "43652761485", "", ""),
    ("norearm-gate-infra-7-witnessed-run", "6", "gate infra rc=7",
     "43652761485", "", ""),
    ("norearm-gate-infra-8-witnessed-run", "6", "gate infra rc=8",
     "43652761485", "", ""),
    ("norearm-gate-infra-6-cancelled", "6", "gate infra rc=6", "", "", ""),
    ("rearm-rc6-resumes-named-superseder", "6", "gate infra rc=6", "", "222",
     "gate-resume:222"),
    ("norearm-rc6-none-found-refuses", "6", "gate infra rc=6", "", "none", ""),
    ("norearm-rc6-empty-superseder", "6", "gate infra rc=6", "", "", ""),
    ("norearm-gate-resume-failed", "6", "gate resume failed", "", "", ""),
    ("norearm-gate-rc5-no-run-id", "6", "gate rc=5 but no run id on stdout",
     "", "", ""),
    ("norearm-swap-poll-failed", "6", "swap poll failed rc=1", "", "", ""),
    ("norearm-swap-still-in-flight", "6",
     "swap STILL IN FLIGHT after 120s (OC_SHIPCHAIN_SWAP_WAIT=3300) — this is "
     "an UNFINISHED measurement, not a failed swap: unit "
     "oc-swap-08c3236e-x.service still owns sha=08c3236e", "", "", ""),
    ("norearm-swap-not-confirmed", "6",
     "swap not confirmed after 120s (OC_SHIPCHAIN_SWAP_WAIT=3300) — NOTHING is "
     "in flight for 08c3236e, so this is a FINAL answer", "", "", ""),
    ("norearm-swap-unreadable", "6",
     "swap state UNREADABLE at the 120s deadline "
     "(OC_SHIPCHAIN_SWAP_WAIT=3300) — the swap-unit list could not be read",
     "", "", ""),
    ("norearm-rc7-class-b", "7", "carrier head unresolvable", "", "", ""),
    ("norearm-rc8-class-b", "8", "gate ambiguous", "", "", ""),
    ("norearm-rc5", "5", "gate timed out in flight", "", "", ""),
    ("norearm-rc3-frozen", "3", "freeze active", "", "", ""),
    ("norearm-rc4", "4", "runner killed", "", "", ""),
    ("norearm-rc0", "0", "", "", "", ""),
    ("norearm-rc6-bare-infra", "6", "gate infra", "", "", ""),
    ("norearm-rc6-empty-msg", "6", "", "", "", ""),
    # edges the bash case form carried but the selftest arms did not spell out
    ("norearm-rc6-non-numeric-superseder", "6", "gate infra rc=6", "", "-1",
     ""),
    ("rearm-rc6-superseder-kept-verbatim", "6", "gate infra rc=6", "", "007",
     "gate-resume:007"),
    ("rearm-rc6-superseder-with-a-space-is-not-numeric", "6",
     "gate infra rc=6", "", " 222", ""),
    ("rearm-rc9-ignores-the-message", "9", "anything at all", "999", "none",
     "transient-retry"),
    ("rearm-rc6-witnessed-run-still-resumes-superseder", "6",
     "gate infra rc=6", "999", "222", "gate-resume:222"),
]


@pytest.mark.parametrize("label,rc,msg,run_id,sup,want", REARM_CASES,
                         ids=[c[0] for c in REARM_CASES])
def test_chain_rearm_action(pred, label, rc, msg, run_id, sup, want):
    got = pred.chain_rearm_action(rc, msg, run_id, sup)
    assert got == want, "%s: want %r, got %r" % (label, want, got)


def test_chain_rearm_action_empty_prints_nothing():
    """An unlisted case prints NOTHING and exits 0 — the bash arm's `: `."""
    r = _cli("chain_rearm_action", "6", "swap poll failed rc=1", "", "")
    assert r.returncode == 0
    assert r.stdout == b"", "want empty stdout, got %r" % r.stdout


def test_chain_rearm_action_state_is_argv_not_env(monkeypatch):
    """CHAIN_DIE_MSG / GATE_RUN_ID / GATE_SUPERSEDING are ARGV, never env:
    setting them in the environment must not change the decision."""
    monkeypatch.setenv("CHAIN_DIE_MSG", "gate infra rc=4")
    monkeypatch.setenv("GATE_RUN_ID", "43652761485")
    monkeypatch.setenv("GATE_SUPERSEDING", "222")
    r = _cli("chain_rearm_action", "6", "", "", "")
    assert r.returncode == 0 and r.stdout == b""


# =============================================================================
# chain_refusal_class  (ship-selftest.sh:1026-1076 unit pins)
# =============================================================================
# (label, rc, msg, want)
REFUSAL_CASES = [
    ("already-landed", "5", "ALREADY-LANDED (rc 5): contained",
     "ALREADY-LANDED"),
    ("non-ff", "5", "NON-FF: rebase", "NON-FF"),
    ("stale-base", "5",
     "STALE-BASE (rc 5, caught BEFORE the merge attempt): ...", "STALE-BASE"),
    ("local-main-ahead", "5",
     "LOCAL-MAIN-AHEAD (rc 5, NOT a rebase problem): ...", "LOCAL-MAIN-AHEAD"),
    ("local-main-diverged", "5",
     "LOCAL-MAIN-DIVERGED (rc 5, NOT a rebase problem): ...",
     "LOCAL-MAIN-DIVERGED"),
    ("stale-local-main", "5",
     "STALE-LOCAL-MAIN (rc 5, NOT a rebase problem): ...", "STALE-LOCAL-MAIN"),
    ("tip-moved", "5", "branch tip moved under the chain: ...", "TIP-MOVED"),
    ("rebase-gate", "5", "REBASE-GATE (something): ...", "REBASE-GATE"),
    ("rc5-fallback-names-itself", "5", "some future message",
     "RC5-UNCLASSIFIED"),
    ("not-ancestor", "5",
     "--from-main: 1a2b3c4 is NOT an ancestor of origin/main (5d6e7f8) — the "
     "flag asserts the commit already LANDED", "NOT-ANCESTOR"),
    # a --from-main line WITHOUT the token is still the fallback: the arm is
    # matched on the token, not on any --from-main message.
    ("from-main-without-the-token", "5",
     "--from-main: 1a2b3c4 is an ancestor of origin/main", "RC5-UNCLASSIFIED"),
    ("rc5-empty-message", "5", "", "RC5-UNCLASSIFIED"),
    ("precondition", "3", "fork checkout dirty", "PRECONDITION"),
    ("gate-red", "4", "GATE-RED", "GATE-RED"),
    ("infra", "6", "gate infra rc=6", "INFRA"),
    ("gate-in-flight", "7", "gate still in flight", "GATE-IN-FLIGHT"),
    ("ship-wait-timeout", "8", "SHIP-WAIT-TIMEOUT", "SHIP-WAIT-TIMEOUT"),
    ("transient-retry", "9", "SHIP-LOCK-TIMEOUT", "TRANSIENT-RETRY"),
    ("none-on-success", "0", "", ""),
    ("none-on-usage", "2", "unknown arg", ""),
    ("none-on-empty-rc", "", "", ""),
    ("none-on-unknown-rc", "10", "x", ""),
]


@pytest.mark.parametrize("label,rc,msg,want", REFUSAL_CASES,
                         ids=[c[0] for c in REFUSAL_CASES])
def test_chain_refusal_class(pred, label, rc, msg, want):
    got = pred.chain_refusal_class(rc, msg)
    assert got == want, "%s: want %r, got %r" % (label, want, got)


def test_chain_refusal_class_empty_prints_nothing():
    r = _cli("chain_refusal_class", "0", "")
    assert r.returncode == 0 and r.stdout == b""

    r2 = _cli("chain_refusal_class", "2", "unknown arg")
    assert r2.returncode == 0 and r2.stdout == b""


# =============================================================================
# chain_cancel_class  (factory #161 signal class)
# =============================================================================
@pytest.mark.parametrize("label,sig,name,want", [
    ("signalled-term", "1", "TERM", "CANCELLED"),
    ("not-signalled", "0", "", ""),
    ("empty-flag-reads-as-0", "", "", ""),
    ("other-flag", "2", "INT", ""),
    ("non-numeric-flag", "foo", "HUP", ""),
], ids=["signalled-term", "not-signalled", "empty-flag-reads-as-0",
        "other-flag", "non-numeric-flag"])
def test_chain_cancel_class(pred, label, sig, name, want):
    assert pred.chain_cancel_class(sig, name) == want, label


# =============================================================================
# THE SHIMS.
#
# ship-selftest awk-EXTRACTS each of these four functions from $SELF and
# evals the text in a subshell, so the shim must stay
#   * ONE flat function whose closing `}` sits at column 0,
#   * resolving its library through $TOOLS_DIR (oc-ship:336), never
#     $BASH_SOURCE and never the dead OC_TOOLS_DIR env override,
#   * defaulting every expansion, because `set -u` is live inside that eval.
# =============================================================================
SHIM_NAMES = ["chain_remedy", "chain_rearm_action",
              "chain_refusal_class", "chain_cancel_class"]


def _extract(name):
    """Reproduce ship-selftest's awk extractor: from the definition to the
    first line that is exactly `}`."""
    r = subprocess.run(
        ["awk", "/^%s\\(\\) \\{/{f=1} f{print} f && /^\\}$/{exit}" % name,
         str(SHIP)],
        capture_output=True, text=True, timeout=60)
    body = r.stdout
    assert body, (
        "awk extracted NOTHING for %s — the shim was renamed or its opening "
        "line no longer matches `^%s() {`" % (name, name))
    return body


def _shim_env():
    env = dict(os.environ)
    env["TOOLS_DIR"] = str(cf.TOOLS_DIR)
    return env


@pytest.mark.parametrize("name", SHIM_NAMES)
def test_shim_extracts_as_one_flat_function(name):
    body = _extract(name)
    lines = body.rstrip("\n").split("\n")
    assert lines[0].startswith(name + "() {"), lines[0]
    assert lines[-1] == "}", (
        "%s must close with `}` at column 0 — the extractor stops on the "
        "first such line" % name)
    for ln in lines[1:-1]:
        assert ln.strip() != "}", (
            "nested closing brace inside %s truncates the extract" % name)
        assert ln.rstrip() not in ("fi", "done", "esac", "OCPY", "EOF"), (
            "control/heredoc terminator at column 0 inside %s: %r" % (name, ln))


@pytest.mark.parametrize("name", SHIM_NAMES)
def test_shim_routes_through_tools_dir(name):
    body = _extract(name)
    # CODE lines only: a shim's comment is allowed to NAME the two wrong
    # sources, but no code line may use them.
    code = "\n".join(ln.split("#", 1)[0] for ln in body.split("\n"))
    assert "oc_chain_predicates.py" in code, (
        "%s does not route to the module — the table is still in bash" % name)
    assert '"$TOOLS_DIR/lib/oc_chain_predicates.py"' in code, (
        "%s must resolve the lib through $TOOLS_DIR (oc-ship:336); "
        "BASH_SOURCE and the OC_TOOLS_DIR env are both wrong here" % name)
    assert "BASH_SOURCE" not in code
    assert "OC_TOOLS_DIR" not in code


@pytest.mark.parametrize("name", SHIM_NAMES)
def test_shim_carries_no_decision_table(name):
    """ONE HOME: the literal vocabulary must live in the module only."""
    body = _extract(name)
    assert "case " not in body, "%s still carries a bash case table" % name
    for literal in ("gate-redispatch", "gate-resume:", "RC5-UNCLASSIFIED",
                    "NOT-ANCESTOR", "transient-retry", "PRECONDITION",
                    "not in a flag", "REFUSED"):
        assert literal not in body, (
            "%s re-inlined the decision literal %r — the module is the ONE "
            "home" % (name, literal))


def _run_shim(name, args, env_extra=None):
    """Extract the shim from the real oc-ship, ``eval`` it in a subshell the
    way ship-selftest does (``set -u`` live) and CALL it with ``args``.

    ``env_extra`` models the chain's own exported globals — CHAIN_DIE_MSG,
    GATE_RUN_ID and GATE_SUPERSEDING are read BY THE SHIM and forwarded as
    ARGV, exactly as at the real call site ``chain_rearm_action "$rc"``. No
    test may rely on the module reading the environment; that is pinned
    separately in test_chain_rearm_action_state_is_argv_not_env."""
    body = _extract(name)
    env = _shim_env()
    if env_extra:
        env.update(env_extra)
    return subprocess.run(
        ["bash", "-us", "-c",
         'eval "$1"; shift; %s "$@"' % name, "shim", body, *args],
        capture_output=True, timeout=60, env=env)


# (name, positional argv, exported chain globals, expected stdout bytes)
SHIM_ROUTES = [
    ("chain_refusal_class", ["5", "ALREADY-LANDED (x)"], {},
     b"ALREADY-LANDED"),
    ("chain_refusal_class",
     ["5", "--from-main: abc is NOT an ancestor of x"], {}, b"NOT-ANCESTOR"),
    ("chain_refusal_class", ["5", "some future message"], {},
     b"RC5-UNCLASSIFIED"),
    ("chain_refusal_class", ["0", ""], {}, b""),
    ("chain_refusal_class", ["2", "unknown arg"], {}, b""),
    ("chain_refusal_class", ["3", "dirty"], {}, b"PRECONDITION"),
    ("chain_rearm_action", ["6"], {"CHAIN_DIE_MSG": "gate infra rc=4"},
     b"gate-redispatch"),
    ("chain_rearm_action", ["6"],
     {"CHAIN_DIE_MSG": "gate infra rc=4", "GATE_RUN_ID": "123"}, b""),
    ("chain_rearm_action", ["6"],
     {"CHAIN_DIE_MSG": "gate infra rc=6", "GATE_SUPERSEDING": "222"},
     b"gate-resume:222"),
    ("chain_rearm_action", ["6"],
     {"CHAIN_DIE_MSG": "gate infra rc=6", "GATE_SUPERSEDING": "none"}, b""),
    ("chain_rearm_action", ["9"], {"CHAIN_DIE_MSG": "child returned 9"},
     b"transient-retry"),
    ("chain_rearm_action", ["5"], {"CHAIN_DIE_MSG": "gate timed out"}, b""),
    ("chain_cancel_class", ["1", "TERM"], {}, b"CANCELLED"),
    ("chain_cancel_class", ["0", ""], {}, b""),
]


@pytest.mark.parametrize("name,args,env_extra,want", SHIM_ROUTES,
                         ids=["%s-%s" % (c[0], "+".join(c[1]) + "".join(
                             ":%s" % k for k in sorted(c[2])))
                              for c in SHIM_ROUTES])
def test_shim_routes_to_module(name, args, env_extra, want):
    r = _run_shim(name, args, env_extra)
    assert r.returncode == 0, r.stderr.decode("utf-8", "replace")[-400:]
    assert r.stdout == want, "want %r, got %r" % (want, r.stdout)


def test_shim_chain_remedy_routes_rc4_legend():
    """The rc-4 legend: the SHIM (not just the module) must still produce the
    prose ship-selftest.sh:2807 checks, with no trailing newline."""
    body = _extract("chain_remedy")
    r = subprocess.run(["bash", "-c", 'eval "$1"; chain_remedy 4', "shim",
                        body],
                       capture_output=True, timeout=60, env=_shim_env())
    assert r.returncode == 0, r.stderr.decode("utf-8", "replace")[-400:]
    out = r.stdout.decode("utf-8")
    assert "oc-land --sha <sha> --run <id>" in out
    assert "REFUSED" in out
    assert "correct ONLY when that run still names" not in out
    assert not r.stdout.endswith(b"\n")


@pytest.mark.parametrize("name", SHIM_NAMES)
def test_shim_survives_a_bare_call_under_set_u(name):
    """`set -u` is live inside ship-selftest's eval. A shim called with FEWER
    args than it names must default every expansion, not die."""
    body = _extract(name)
    r = subprocess.run(["bash", "-us", "-c", 'eval "$1"; %s' % name, "shim",
                        body],
                       capture_output=True, timeout=60, env=_shim_env())
    assert r.returncode == 0, (
        "%s died with no args under set -u: %s"
        % (name, r.stderr.decode("utf-8", "replace")[-400:]))


# =============================================================================
# SHIM == MODULE — the shim is a transport, not a second implementation.
# =============================================================================
PARITY = [
    ("chain_remedy", ["3"], {}),
    ("chain_remedy", ["4"], {}),
    ("chain_remedy", ["5"], {}),
    ("chain_remedy", ["6"], {}),
    ("chain_remedy", ["8"], {}),
    ("chain_remedy", ["7"], {}),
    ("chain_rearm_action", ["9"], {"CHAIN_DIE_MSG": "child returned 9"}),
    ("chain_rearm_action", ["6"], {"CHAIN_DIE_MSG": "gate infra rc=7"}),
    ("chain_rearm_action", ["6"],
     {"CHAIN_DIE_MSG": "gate infra rc=8", "GATE_RUN_ID": "123"}),
    ("chain_rearm_action", ["6"],
     {"CHAIN_DIE_MSG": "gate infra rc=6", "GATE_SUPERSEDING": "222"}),
    ("chain_rearm_action", ["6"], {"CHAIN_DIE_MSG": "swap poll failed rc=1"}),
    ("chain_refusal_class", ["5", "NON-FF: rebase"], {}),
    ("chain_refusal_class", ["5", "branch tip moved under the chain: ..."], {}),
    ("chain_refusal_class", ["5",
                             "STALE-LOCAL-MAIN (rc 5, NOT a rebase problem)"],
     {}),
    ("chain_refusal_class", ["6", "gate infra rc=6"], {}),
    ("chain_refusal_class", ["9", "SHIP-LOCK-TIMEOUT"], {}),
    ("chain_refusal_class", ["0", ""], {}),
    ("chain_cancel_class", ["1", "TERM"], {}),
    ("chain_cancel_class", ["0", ""], {}),
]


def _module_args(name, args, env_extra):
    """The argv the shim is expected to hand the module: ``rc`` positional and,
    for chain_rearm_action, the three chain globals as ARGV (that is the whole
    point of the transport — the module never reads the environment)."""
    if name == "chain_rearm_action":
        return [args[0],
                env_extra.get("CHAIN_DIE_MSG", ""),
                env_extra.get("GATE_RUN_ID", ""),
                env_extra.get("GATE_SUPERSEDING", "")]
    return list(args)


@pytest.mark.parametrize("name,args,env_extra", PARITY,
                         ids=["%s-%s" % (c[0], "+".join(a or "_" for a in c[1]))
                              for c in PARITY])
def test_shim_stdout_is_byte_identical_to_the_module(name, args, env_extra):
    want = _cli(name, *_module_args(name, args, env_extra)).stdout
    got = _run_shim(name, args, env_extra).stdout
    assert got == want, (
        "%s %s: shim %r != module %r" % (name, args, got, want))
