#!/usr/bin/env python3
"""Chain-exit predicates lifted out of tools/ship/oc-ship (factory #419, option B).

WHY THIS IS A MODULE AND NOT BASH
    Four pure classifiers lived inside ``tools/ship/oc-ship`` as nested ``case``
    statements over an exit code and a message:

      * ``chain_remedy``          arc -> one-line remedy prose (the wake legend)
      * ``chain_rearm_action``    rc + die message -> re-arm action (or none)
      * ``chain_refusal_class``   rc + die message -> the structured class key
      * ``chain_cancel_class``    signalled flag -> the CANCELLED key

    None of the four touches the filesystem, a process, a lock or the network:
    every input is an argument and the only output is stdout. They were
    unreadable as bash arms and their tables were asserted by hand-rolled
    selftest legs that ``awk``-extracted the function text out of the tool.
    Factory #419 asked for a pure-function family to move to Python with the
    assertions in pytest; this is that family. The shell functions in
    ``tools/ship/oc-ship`` are now THIN shims that call this module and emit
    the returned string unchanged.

CONTRACT (stdout bytes, never a trailing newline)
    The bash originals used ``printf '%s'`` — no newline. Python's ``print``
    would add one, and callers capture the value in ``$( ... )`` and compare
    it with ``=``. So every function returns a plain ``str`` and the CLI
    writes UTF-8 BYTES via ``sys.stdout.buffer`` — the prose below carries
    em-dashes, and stdout's locale encoding must not be allowed to decide
    whether they survive.

    Exit status is ALWAYS 0: the bash originals ended in a ``case`` statement
    (or ``:`` in the empty arm) and therefore returned 0 for every input,
    including the unlisted ones. A non-zero status would replace the chain's
    own rc inside the EXIT trap (the ERR-EXIT SAFETY the call sites document).

    State that the bash version read from shell variables is ARGV here, never
    the environment: ``chain_rearm_action`` takes ``CHAIN_DIE_MSG``,
    ``GATE_RUN_ID`` and ``GATE_SUPERSEDING`` as positional arguments, because
    an env read would leak between selftest arms and a caller in a subshell
    could not pass them at all.

USAGE
    oc_chain_predicates.py <fn> [args...]

      chain_remedy <rc>
      chain_rearm_action <rc> <die_msg> <gate_run_id> <gate_superseding>
      chain_refusal_class <rc> <msg>
      chain_cancel_class <signalled> <signal_name>

    Missing arguments default to "" exactly as the bash ``${1:-}`` forms did.
    Unknown function name -> rc 2 with a usage line on stderr (never reached
    from a shell shim, which knows its own name).
"""
from __future__ import annotations

import sys

# ---------------------------------------------------------------------------
# chain_remedy: rc -> the wake legend prose (used only when the chain died
# without a die text; a recorded CHAIN_DIE_MSG always wins).
# ---------------------------------------------------------------------------
REMEDY_BY_RC = {
    "3": (
        "a PRECONDITION refused before any gate ran, so no gate name can satisfy "
        "it -- fix the condition the journal line names (checkout not main, dirty "
        "tree, branch not pushed, missing Session-Id signature), then re-arm. Do "
        "NOT pass --gated-run: there is no gate to carry."
    ),
    "4": (
        "a GATE or ORDER verdict, not infra -- read the run/validator output. If "
        "the branch was rebased since the gate, re-gate. A run id binds a LANDING, "
        "so it belongs on the verb that lands: oc-land --sha <sha> --run <id> (it "
        "refuses unless that run names the sha, oc-land:240). On oc-ship "
        "--from-main there is no landing left, so --gated-run is REFUSED there by "
        "name (#394) -- never a fix for a gate verdict on this path."
    ),
    "5": (
        "an rc 5 the chain did not classify, so its own message is unavailable -- "
        "and rc 5's vocabulary covers causes with OPPOSITE remedies "
        "(ALREADY-LANDED says do NOT re-gate; STALE-LOCAL-MAIN, LOCAL-MAIN-AHEAD "
        "and LOCAL-MAIN-DIVERGED say do NOT rebase; NON-FF says rebase). Read the "
        "journal line that names the LEG3 cause before acting; a blind rebase "
        "here rewrites a possibly correct gated tip and burns the gate."
    ),
    "6": (
        "INFRASTRUCTURE, not a gate -- the wrapped tool's own message is in the "
        "journal, so read THAT line; naming a gate cannot fix a dead user bus, a "
        "failed handoff or a refused swap. Fix the cause, then resume the leg the "
        "journal names. The chain re-arms this class ONLY by MESSAGE: a "
        "pre-dispatch prchecks code (4/7/8) with no gate run witnessed, or #92 "
        "resuming a named superseder -- never a generic rc 6, so a LEG4 "
        "verify-job UNREADABLE (#383) stops here rather than re-dispatching a "
        "build for a run that already exists. Either way do NOT re-dispatch a "
        "gate that already ran; for an UNREADABLE identity the remedy is to "
        "RETRY THE READ."
    ),
    "8": (
        "the carrier build did not reach a terminal state inside the LEG4 --wait "
        "budget -- do NOT re-dispatch it; wait, then resume with: oc-status poll "
        "--sha <sha> --execute --wait <sec>."
    ),
}

REMEDY_FALLBACK = (
    "re-read the chain journal for the failing leg -- the cause is in its last "
    "lines, not in a flag."
)


def chain_remedy(rc: str) -> str:
    """rc -> remedy prose. Unlisted codes get the journal-pointing fallback."""
    return REMEDY_BY_RC.get(str(rc), REMEDY_FALLBACK)


# ---------------------------------------------------------------------------
# chain_rearm_action: (rc, die_msg, gate_run_id, gate_superseding) -> action.
#
# #78: WHICH exits may be re-armed in-tool, and which keep today's wake. The
# discriminator is NOT the exit code and NOT which leg it came from. It is
# whether the process died BEFORE any external side effect: a re-exec from
# line 1 is only safe while nothing outside this process is live. An rc that
# can mean "a gate run exists" must never restart, because a fresh dispatch
# onto the same gated ref CANCELS the in-flight run (gate.yml keys its
# concurrency group on `prchecks-${{ inputs.ref }}`), so a careless re-arm
# destroys the very verdict it was waiting for.
#
# Only "gate infra rc=" with prchecks' own pre-dispatch codes (4 / 7 / 8) is
# re-armable -- and only while GATE_RUN_ID is empty, which is the one state
# that proves nothing was dispatched. rc 6 with "gate infra rc=6" is
# CANCELLED-superseded: a run DID exist, so #92 RESUMES the superseder
# prchecks named (a wholly numeric GATE_SUPERSEDING); anything else is not an
# action. rc 9 is the general transient-retry class, matched on the code alone.
# Everything unlisted returns "" and keeps the current wake exactly as it is.
# Class B (rc 7 / rc 8) is deliberately absent -- owner decision 2026-11-18.
# ---------------------------------------------------------------------------
def _all_digits(value: str) -> bool:
    """True for a non-empty ASCII digit string (bash case ``*[!0-9]*``)."""
    return bool(value) and value.isascii() and value.isdigit()


def chain_rearm_action(rc: str, die_msg: str = "", gate_run_id: str = "",
                       gate_superseding: str = "") -> str:
    rc = str(rc)
    die_msg = die_msg or ""
    gate_run_id = gate_run_id or ""
    gate_superseding = gate_superseding or ""
    if rc == "9":
        return "transient-retry"
    if rc != "6":
        return ""
    # A WITNESSED run is the disqualifier, not the code. prchecks' pre-dispatch
    # codes are safe only while no run was ever named: the rc=5 resume loop sets
    # GATE_RUN_ID and can then die rc 4 on its own "run view failed" / "jobs
    # fetch failed" sites, where the run very much exists. Re-dispatching there
    # cancels the verdict we waited for. Empty GATE_RUN_ID is the only state
    # that proves nothing was dispatched, so code class AND guard are required.
    if (die_msg.startswith("gate infra rc=4")
            or die_msg.startswith("gate infra rc=7")
            or die_msg.startswith("gate infra rc=8")):
        return "gate-redispatch" if not gate_run_id else ""
    if die_msg.startswith("gate infra rc=6"):
        # #92: CANCELLED-superseded. A run DID exist here -- that is the whole
        # point -- so this arm must NOT inherit the empty-GATE_RUN_ID guard
        # above. Resume the superseder prchecks named; re-dispatching onto the
        # same gated ref would cancel it a second time. A non-numeric value
        # means prchecks said `none found` (the TIMEOUT-cancel class), and
        # resuming nothing is not an action.
        if _all_digits(gate_superseding):
            return "gate-resume:%s" % gate_superseding
        return ""
    return ""


# ---------------------------------------------------------------------------
# chain_refusal_class: (rc, die message) -> the structured class key ("" if
# none). factory #161. The register is DERIVED from the die sites oc-ship
# actually carries, so an unlisted message falls back to RC5-UNCLASSIFIED for
# rc 5 and to "" for an rc that names no class at all.
# ---------------------------------------------------------------------------
REFUSAL_RC_CLASS = {
    "3": "PRECONDITION",
    "4": "GATE-RED",
    "6": "INFRA",
    "7": "GATE-IN-FLIGHT",
    "8": "SHIP-WAIT-TIMEOUT",
    "9": "TRANSIENT-RETRY",
}

# Order is load-bearing: first prefix match wins, exactly as the bash case arms
# were ordered. The last arm is the #391 F-5 NOT-ANCESTOR token match.
REFUSAL_RC5_PREFIXES = (
    ("ALREADY-LANDED", "ALREADY-LANDED"),
    ("STALE-BASE", "STALE-BASE"),
    ("REBASE-GATE", "REBASE-GATE"),
    ("LOCAL-MAIN-AHEAD", "LOCAL-MAIN-AHEAD"),
    ("LOCAL-MAIN-DIVERGED", "LOCAL-MAIN-DIVERGED"),
    ("STALE-LOCAL-MAIN", "STALE-LOCAL-MAIN"),
    ("branch tip moved under the chain", "TIP-MOVED"),
    ("NON-FF", "NON-FF"),
)

REFUSAL_RC5_FALLBACK = "RC5-UNCLASSIFIED"


def chain_refusal_class(rc: str, msg: str = "") -> str:
    rc = str(rc)
    msg = msg or ""
    if rc == "5":
        for prefix, label in REFUSAL_RC5_PREFIXES:
            if msg.startswith(prefix):
                return label
        # #391 F-5: the ONE rc 5 reachable on the surviving --from-main path.
        # Matched on the token, not the prose: the message opens with
        # "--from-main: <sha> is NOT an ancestor of origin/main".
        if msg.startswith("--from-main:") and "NOT an ancestor" in msg:
            return "NOT-ANCESTOR"
        return REFUSAL_RC5_FALLBACK
    return REFUSAL_RC_CLASS.get(rc, "")


# ---------------------------------------------------------------------------
# chain_cancel_class: CHAIN_SIGNALLED flag -> the CANCELLED key ("" if not a
# signal). factory #161: the chain's own cancel class is the SIGNAL one.
# ---------------------------------------------------------------------------
def chain_cancel_class(signalled: str = "0", signal_name: str = "") -> str:
    # The bash form was `case "${1:-0}" in 1) ...`, so an empty flag reads "0".
    return "CANCELLED" if str(signalled or "0") == "1" else ""


CLI = {
    "chain_remedy": (chain_remedy, 1),
    "chain_rearm_action": (chain_rearm_action, 4),
    "chain_refusal_class": (chain_refusal_class, 2),
    "chain_cancel_class": (chain_cancel_class, 2),
}


def main(argv) -> int:
    if len(argv) < 2 or argv[1] not in CLI:
        sys.stderr.write(
            "usage: oc_chain_predicates.py <%s> [args...]\n"
            % "|".join(sorted(CLI))
        )
        return 2
    fn, arity = CLI[argv[1]]
    args = list(argv[2:2 + arity])
    while len(args) < arity:
        args.append("")
    out = fn(*args)
    sys.stdout.buffer.write(out.encode("utf-8"))
    sys.stdout.buffer.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
