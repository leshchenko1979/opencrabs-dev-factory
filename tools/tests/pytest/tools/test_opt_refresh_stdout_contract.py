"""The ``oc-opt-refresh`` STDOUT CONTRACT (factory #438).

THE DEFECT
    Both rc-0 paths of ``tools/ship/oc-opt-refresh`` printed the SAME first
    token — ``OPT-DEPLOYED sha=<64hex> units=<n>`` — for a real install AND for
    a clean no-op, and the only discriminator ("clean no-op: … nothing was
    installed, nothing was restarted") sat on STDERR. The ``opt-nightly-deploy``
    cron prompt reads the one STDOUT line and reported the no-op night to the
    owner as "deployed … restarted" — an assertion about an action the tool did
    not take (the same failure class as the #434 rc=3 wake that misdescribed
    its own state).

    The second half of the same line: ``sha=`` carried the sha256 of the
    INSTALLED FILE while reading like a git sha, so the cron report printed a
    64-hex file digest where a 40-hex source sha was expected.

THE CONTRACT PINNED HERE
    exactly one STDOUT line per success, chosen by its FIRST TOKEN:

        OPT-DEPLOYED bin_sha=<64 hex> source_sha=<40 hex> units=<n>
        OPT-ALREADY  bin_sha=<64 hex> source_sha=<40 hex> units=<n>

    * the two rc-0 paths must NOT share a first token;
    * ``units=`` is the LAST field;
    * ``bin_sha=`` is 64 hex (the installed file's sha256), ``source_sha=`` is
      40 hex (the GIT sha of the release's ``SHA`` asset) — the widths are the
      cheap identity check, so the two can never be swapped back;
    * the bare ``sha=`` key is GONE from both rc-0 lines;
    * ``source_sha`` is provenance, never a gate: an unreadable release ``SHA``
      asset yields ``source_sha=unknown`` and the install still succeeds.

WHY A TEXT SCANNER ON TOP OF THE SHELL ARMS
    The behavioural arms live in the tool's own hermetic ``--selftest``
    (``438-first-token-splits-the-paths``, ``438-sha-fields-are-typed-and-wide``,
    ``438-source-sha-unknown-is-not-a-gate``), driven by the blanket in
    ``test_tool_wrappers.py``. This module is the cheap, always-on tripwire: a
    revert that re-merges the two tokens or reintroduces the bare key reddens
    here in milliseconds, and it carries its OWN positive + negative control so
    a scanner that cannot fire does not read as a clean tree.
"""

from __future__ import annotations

import re
from pathlib import Path

import conftest as cf

TOOL = cf.TOOLS_DIR / "ship" / "oc-opt-refresh"

# A rc-0 machine line: the first token plus the bare `sha=` key that #438
# removed. Interpolated from parts so this file never contains the literal it
# scans for (the same move the rc-contract canary makes).
_BARE_KEY = re.compile(r"printf[^\n]*['\"]OPT-(?:DEPLOYED|ALREADY)\s+sha=")
_PRINTF = re.compile(r"printf\s+'OPT-(DEPLOYED|ALREADY) ([^']*)'")
_SRC = TOOL.read_text()


def _rc0_line_sites(text):
    """Every RUNTIME rc-0 print site: (token, fields).

    The selftest fixture lines assert the same shape as a literal
    (``units=2``, no source-sha call); those are expectations and are already
    exercised by the hermetic arms. The sites that actually SHIP the contract
    are the ones that resolve the source sha, so that is the discriminator.
    """
    out = []
    for ln in text.splitlines():
        m = _PRINTF.search(ln)
        if m and "resolve_source_sha" in ln:
            fields = m.group(2).split()
            # the trailing \n escape is part of the format string, not a field
            fields = [f for f in fields if f.strip() not in ("\\n", "")]
            fields = [f[:-2] if f.endswith("\\n") else f for f in fields]
            out.append((m.group(1), fields))
    return out


def test_no_rc0_line_carries_the_bare_sha_key():
    """FLOOR: the bare `sha=` key is gone from BOTH rc-0 print sites."""
    assert not _BARE_KEY.search(_SRC), (
        "a rc-0 line still prints the bare `sha=` key (#438): it names a "
        "sha256 of the installed file with a word that reads like a git sha")


def test_the_scanner_can_fire():
    """NEGATIVE control: a synthetic old-shape site IS flagged by the same
    regex, so the floor above is an assertion and not a blind spot."""
    canary = "    printf 'OPT-DEPLOYED " + "sha=%s units=%s\\n' \"$BINSHA\" \"$UNIT_N\"\n"
    assert _BARE_KEY.search(canary), (
        "the bare-sha scanner cannot fire — the floor is vacuous")
    # and the current shape must NOT be flagged by it (POSITIVE control)
    good = "    printf 'OPT-ALREADY bin_sha=%s source_sha=%s units=%s\\n' a b c\n"
    assert not _BARE_KEY.search(good), (
        "the bare-sha scanner flags the CORRECT shape — control broken")


def test_the_two_rc0_paths_carry_different_first_tokens():
    """The whole point of #438: a caller that parses ONLY the first token must
    be able to tell a real install from a clean no-op."""
    sites = _rc0_line_sites(_SRC)
    tokens = sorted(t for t, _ in sites)
    assert tokens == ["ALREADY", "DEPLOYED"], (
        "expected exactly one OPT-ALREADY and one OPT-DEPLOYED print site, "
        "got %r" % (tokens,))


def test_each_rc0_line_has_both_shas_typed_and_units_last():
    """bin_sha= then source_sha= then units= last, on BOTH sites."""
    sites = _rc0_line_sites(_SRC)
    assert len(sites) == 2, "expected 2 rc-0 print sites, got %d" % len(sites)
    for token, fields in sites:
        assert len(fields) == 3, (
            "OPT-%s carries %d fields, want 3 (%r)" % (token, len(fields), fields))
        assert fields[0].startswith("bin_sha="), (
            "OPT-%s field 1 is %r, want bin_sha=" % (token, fields[0]))
        assert fields[1].startswith("source_sha="), (
            "OPT-%s field 2 is %r, want source_sha=" % (token, fields[1]))
        assert fields[2] == "units=%s", (
            "OPT-%s must end with units= (got %r)" % (token, fields[2]))
        assert "units=" in fields[2] and fields[2].startswith("units="), (
            "OPT-%s does not end with units=" % token)


def test_source_sha_is_resolved_once_and_length_gated():
    """The 40-hex width is ENFORCED where source_sha is read, so a 64-hex
    binary digest (or a git sha pasted with a newline) cannot leak through
    and be reported as the source."""
    src = _SRC
    assert "resolve_source_sha()" in src, "resolve_source_sha() is gone"
    body = src.split("resolve_source_sha()", 1)[1]
    body = body.split("\n}\n", 1)[0]
    assert '[ "${#s}" = 40 ]' in body, (
        "the source_sha width gate (40 hex) is missing — a swapped bin_sha "
        "would pass through unchecked")
    assert "unknown" in body, (
        "source_sha does not degrade to `unknown` when the asset is absent")


def test_usage_documents_both_tokens():
    """usage() is a defect site too (#438 point 2): it documented the old
    one-token contract, so a reader of `--help` learned the wrong thing."""
    help_text = __import__("subprocess").run(
        [str(TOOL), "--help"], capture_output=True, text=True).stdout
    assert "OPT-DEPLOYED bin_sha=<64 hex> source_sha=<40 hex> units=2" in help_text, (
        "usage() does not document the OPT-DEPLOYED line")
    assert "OPT-ALREADY  bin_sha=<64 hex> source_sha=<40 hex> units=2" in help_text, (
        "usage() does not document the OPT-ALREADY line")
    assert "OPT-DEPLOYED sha=" not in help_text, (
        "usage() still documents the old bare-sha OPT-DEPLOYED line")


def test_the_header_contract_names_the_split():
    """The header comment is the third defect site: it stated the contract in
    prose and must describe the same two tokens."""
    head = "\n".join(_SRC.splitlines()[:80])
    assert "OPT-DEPLOYED bin_sha=<64 hex> source_sha=<40 hex> units=<n>" in head, (
        "the header contract no longer states the OPT-DEPLOYED line")
    assert "OPT-ALREADY" in head, (
        "the header contract no longer names OPT-ALREADY as the no-op token")
