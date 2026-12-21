"""The ``negctl-*`` assertion pair has ONE home: ``lib/oc-harness.sh`` (#419 C).

THE DEFECT THIS PINS
    Factory #419 measured the hand-rolled bash harness at 2.14x the production
    code it tests and chose option C: one shared harness lib, no new dependency.
    The duplicated core was the assertion pair every ``negctl-*`` guard carried::

        ok()  { echo "  ok   - $1"; }
        bad() { echo "  FAIL - $1"; fails=$((fails + 1)); }

    Measured 2026-12-21 at ``604e692bf``: the two lines were byte-identical
    (sha256 ``c67cff6d7ae495b3...``) in 16 guards. A guard family that
    re-declares its scaffold in every member cannot be fixed in one place — a
    change to the output shape or the counter would have to land 16 times, and
    the copy someone forgot would print a different ``FAIL`` line against the
    ``[ "$fails" -eq 0 ]`` tail every guard runs.

WHAT IS ASSERTED
    1. No ``negctl-*`` guard re-declares ``ok()``/``bad()`` — except the two
       NAMED exceptions whose shapes genuinely differ, each with its reason
       (``negctl-36`` prints ``  !! `` and counts ``FAILS``; ``negctl-307-
       anchored-fence`` has neither and does its checks inside a python
       heredoc).
    2. Every other guard SOURCES ``lib/oc-harness.sh`` relative to its OWN file
       (``BASH_SOURCE``), because these guards ``cd`` into mktemp trees and are
       invoked from any cwd — a cwd-relative path would resolve against the
       wrong tree.
    3. The lib defines the pair exactly once, byte-identical to the copies it
       replaces, and sourcing is INERT (no output, no variable touched).
    4. Behaviour: the lib's stdout text, counter variable and increment are what
       the old copies produced.

WHY THERE IS A POSITIVE CONTROL
    A detector that matches nothing reports every guard clean — the same false
    green one layer in. ``test_the_detector_finds_a_planted_definition`` plants
    the pair in a temp file and asserts the SAME scan function flags it, and
    ``test_the_detector_ignores_a_commented_legacy_line`` pins the one trap that
    is real in this family: ``negctl-38`` keeps a commented-out legacy
    ``#   bad() { F=... }`` above its live pair, so a naive substring match
    would either double-count or keep reading the comment after the live pair
    moved out. The detector keys on a definition at the START of the line.
"""

from __future__ import annotations

import re

import pytest

import conftest as cf

TESTS_DIR = cf.TOOLS_DIR / "tests"
LIB = cf.TOOLS_DIR / "lib" / "oc-harness.sh"

# A definition: ``ok()`` / ``bad()`` at the start of a line, optional spaces
# before the brace. Anchored at column 0 so a commented-out legacy line (there
# is one in negctl-38) is never read as a definition.
DEF_RE = re.compile(r"^(ok|bad)\(\)")

# The sourcing line each guard carries: `. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}" \
# && pwd)/../lib/oc-harness.sh"`. Deliberately loose past the leading `.` — the
# expression nests double quotes, so a `"[^"]*lib..."` shape would stop at the
# first inner quote and never match the real line.
SOURCE_RE = re.compile(
    r'^[ \t]*(?:\.[ \t]+|source[ \t]+)\S[^\n]*\blib/oc-harness\.sh\b',
    re.MULTILINE)

# The pair exactly as it was before extraction (the two lines the 16 copies
# carried). Kept here so a silent rewrite of the output shape or the counter
# reddens this module instead of every guard's tail failing at 3am.
OK_LINE = 'ok()  { echo "  ok   - $1"; }'
BAD_LINE = 'bad() { echo "  FAIL - $1"; fails=$((fails + 1)); }'

# Guards whose assertion helper is genuinely a DIFFERENT shape. Not forced to
# uniformity: changing what a guard prints would change its contract.
EXEMPT = {
    "negctl-36-mutation-guard.sh": (
        "prints `  !! ` and counts FAILS; it also defines a `fails()` grep "
        "helper of its own — left unchanged so its output is identical"
    ),
    "negctl-307-anchored-fence.sh": (
        "carries neither ok() nor bad(); its checks live in the embedded "
        "python heredoc"
    ),
}

# The exact sourcing idiom the guards carry. Used by the resolution leg below
# so a fixture that passes proves THIS idiom, not a hand-typed copy.
SOURCE_LINE = (
    '. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)'
    '/../lib/oc-harness.sh" || { echo "cannot source lib/oc-harness.sh" >&2; '
    "exit 2; }"
)


# A sweep that found no guards would pass every per-file leg vacuously. 18
# negctl-* files exist today; the floor sits below so ordinary churn is fine
# while a broken enumerator is not.
GUARD_FLOOR = 16


def guards() -> list:
    """Every ``negctl-*`` guard, excluding generated ``.bak`` sidecars.

    Same exclusion as ``test_negctl_paths.controls`` — a pre-image sidecar
    carries the OLD pair and would redden on a file that is not a guard.
    """
    return sorted(
        p for p in TESTS_DIR.glob("negctl-*.sh")
        if p.is_file() and ".bak" not in p.name
    )


def definitions(text: str) -> list[str]:
    """Every ``ok()``/``bad()`` definition line in ``text`` (column-0 anchored)."""
    return [ln for ln in text.splitlines() if DEF_RE.match(ln)]


# =============================================================================
# enumeration + controls
# =============================================================================
def test_the_scan_found_the_guards():
    """The enumeration is non-empty — an empty list passes every leg below."""
    found = guards()
    assert len(found) >= GUARD_FLOOR, (
        "only %d negctl-* guard(s) found under %s (want >= %d) — the glob or "
        "the tree moved, and every per-file leg would pass vacuously"
        % (len(found), TESTS_DIR, GUARD_FLOOR))


def test_the_detector_finds_a_planted_definition(tmp_path):
    """POSITIVE CONTROL: the detector MUST flag a planted definition.

    Without this, a regex that never fires reports the whole family clean.
    """
    planted = tmp_path / "negctl-999-mutation-guard.sh"
    planted.write_text(
        "#!/usr/bin/env bash\n"
        "fails=0\n"
        + OK_LINE + "\n" + BAD_LINE + "\n"
        + 'echo "=== #999 mutation guard ==="\n'
    )
    hits = definitions(planted.read_text())
    assert hits == [OK_LINE, BAD_LINE], (
        "the detector did not flag the planted definition pair: %r — a "
        "detector that matches nothing reports every guard clean" % (hits,))
    # And the guard family really is exempt-aware: the planted name is NOT in
    # EXEMPT, so it would be reported by the per-file leg below.
    assert planted.name not in EXEMPT


def test_the_detector_ignores_a_commented_legacy_line(tmp_path):
    """The negctl-38 trap: a commented-out legacy ``bad()`` is NOT a definition.

    negctl-38 carries ``#   bad() { F=$((F+1)); ...`` above its live pair. If
    the detector matched substrings, that comment would read as a definition
    and the file would be red for the wrong reason.
    """
    leg = tmp_path / "negctl-38-shaped.sh"
    leg.write_text(
        "#!/usr/bin/env bash\n"
        "# legacy, replaced by the shared pair:\n"
        '#   bad() { F=$((F+1)); echo "  FAIL selftest - $*" >&2; }\n'
        "fails=0\n"
        + SOURCE_LINE + "\n"
    )
    assert definitions(leg.read_text()) == [], (
        "a commented-out legacy line was read as a live definition")


# =============================================================================
# the family: one definition site
# =============================================================================
@pytest.mark.parametrize("path", guards(), ids=lambda p: p.name)
def test_no_guard_redefines_the_assertion_pair(path):
    """No ``negctl-*`` guard declares its own ``ok()``/``bad()`` except EXEMPT."""
    hits = definitions(path.read_text(encoding="utf-8", errors="replace"))
    if path.name in EXEMPT:
        pytest.skip("declared exception: %s" % EXEMPT[path.name])
    assert not hits, (
        "%s re-declares the shared assertion pair:\n  %s\n"
        "The ONE home is lib/oc-harness.sh (factory #419 option C). Source it "
        "relative to BASH_SOURCE instead of copying the two lines back in."
        % (path.name, "\n  ".join(hits[:4])))


@pytest.mark.parametrize("path", guards(), ids=lambda p: p.name)
def test_every_guard_sources_the_shared_lib(path):
    """Every non-exempt guard SOURCES ``lib/oc-harness.sh`` (not a copy)."""
    if path.name in EXEMPT:
        pytest.skip("declared exception: %s" % EXEMPT[path.name])
    text = path.read_text(encoding="utf-8", errors="replace")
    assert SOURCE_RE.search(text), (
        "%s carries no `. \".../lib/oc-harness.sh\"` sourcing line — either "
        "its assertion helper was deleted or the source expression changed "
        "shape and this guard would die at the first ok/bad call" % path.name)
    # And the `fails` counter it increments is the one its own tail reads.
    assert re.search(r'\[ "\$fails" -eq 0 \]', text) or \
        'failures=$fails' in text, (
        "%s sources the shared pair but no longer reads `fails` in its tail — "
        "the counter variable name is part of the contract" % path.name)


def test_the_exemptions_are_real_and_still_present():
    """Every EXEMPT entry names a real guard, and its reason still applies.

    An exemption for a file that no longer exists (or no longer differs) would
    silently widen the exemption set if someone deleted a guard.
    """
    names = {p.name for p in guards()}
    for name in sorted(EXEMPT):
        assert name in names, "EXEMPT names a missing guard: %s" % name
        assert EXEMPT[name].strip(), "EXEMPT %s has no stated reason" % name
    # negctl-36 must still carry its own `!!`/FAILS shape (the reason for the
    # exemption); if it ever adopts the shared pair it belongs back in scope.
    t36 = (TESTS_DIR / "negctl-36-mutation-guard.sh").read_text(errors="replace")
    assert 'echo "  !! $*"' in t36 and "FAILS=$((FAILS + 1))" in t36, (
        "negctl-36 no longer carries the `!!`/FAILS shape its exemption "
        "names — re-evaluate the exemption")


# =============================================================================
# the lib itself
# =============================================================================
def test_the_lib_defines_the_pair_once_and_verbatim():
    """One definition site, and the definitions are the copies they replaced."""
    text = LIB.read_text(encoding="utf-8")
    hits = definitions(text)
    assert hits == [OK_LINE, BAD_LINE], (
        "lib/oc-harness.sh must define the pair EXACTLY as the 16 guards did "
        "(the stdout text and the `fails` counter are the contract): %r" % (hits,))


def test_sourcing_the_lib_is_inert(run_tool):
    """Sourcing prints nothing, defines ONLY ok/bad, and touches no variable."""
    script = (
        'before="$(compgen -A function | sort | tr \'\\n\' \',\')"\n'
        '. "$1"\n'
        'after="$(compgen -A function | sort | tr \'\\n\' \',\')"\n'
        'printf \'BEFORE:%s\\nAFTER:%s\\n\' "$before" "$after"\n'
        'echo "FAILS:[${fails-unset}]"\n'
    )
    res = run_tool(["/bin/bash", "-c", script, "_", str(LIB)], timeout=30)
    assert res.rc == 0, res.combined
    assert res.err == "", "sourcing wrote to stderr: %r" % res.err
    lines = res.out.splitlines()
    assert lines[0].startswith("BEFORE:") and lines[1].startswith("AFTER:") \
        and lines[2] == "FAILS:[unset]", (
            "sourcing lib/oc-harness.sh printed something of its own: %r"
            % res.out)
    before = {n for n in lines[0][len("BEFORE:"):].split(",") if n}
    after = {n for n in lines[1][len("AFTER:"):].split(",") if n}
    assert after - before == {"ok", "bad"}, (
        "sourcing defined the wrong function set: added %r (want ok/bad only)"
        % sorted(after - before))
    assert not (before - after), (
        "sourcing removed functions: %r" % sorted(before - after))


def test_the_pair_preserves_output_and_counter(run_tool):
    """Behaviour: the same stdout text, and `bad()` counts on the caller's `fails`."""
    script = (
        "fails=0\n"
        '. "$1"\n'
        'ok "alpha"\n'
        'bad "beta"\n'
        'echo "fails=$fails"\n'
    )
    res = run_tool(["/bin/bash", "-c", script, "_", str(LIB)], timeout=30)
    assert res.rc == 0, res.combined
    assert res.out == "  ok   - alpha\n  FAIL - beta\nfails=1\n", (
        "the shared pair changed the output or the counter: %r" % res.out)


def test_the_sourcing_idiom_resolves_from_any_cwd(tmp_path, run_tool):
    """The trap: the guards cd into mktemp trees, so the path must key on BASH_SOURCE.

    A fixture tree mirrors the real layout (``tools/tests/probe.sh`` beside
    ``tools/lib/oc-harness.sh``) and the probe is run from an UNRELATED cwd.
    """
    tools = tmp_path / "tools"
    (tools / "tests").mkdir(parents=True)
    (tools / "lib").mkdir(parents=True)
    (tools / "lib" / "oc-harness.sh").write_text(
        LIB.read_text(encoding="utf-8"), encoding="utf-8")
    probe = tools / "tests" / "probe.sh"
    probe.write_text(
        "#!/usr/bin/env bash\nset -u\nfails=0\n"
        + SOURCE_LINE + "\n"
        + 'ok "from $(pwd)"\n'
        + 'echo "fails=$fails"\n'
    )
    probe.chmod(0o755)

    elsewhere = tmp_path / "elsewhere"
    elsewhere.mkdir()
    res = run_tool([str(probe)], timeout=30, cwd=elsewhere)
    assert res.rc == 0, res.combined
    assert res.out.startswith("  ok   - from ") and "fails=0" in res.out, res.combined
    # The sourcing subshell must NOT have moved the caller's cwd.
    assert str(elsewhere) in res.out, (
        "sourcing the lib changed the caller's cwd: %r" % res.out)

    # And a probe whose lib is MISSING dies loudly (rc 2), never reaching the
    # first ok call as a `command not found`.
    (tools / "lib" / "oc-harness.sh").unlink()
    res2 = run_tool([str(probe)], timeout=30, cwd=elsewhere)
    assert res2.rc == 2, "a missing lib must exit 2, got rc=%s: %s" % (
        res2.rc, res2.combined)
