"""``oc-lint-laws`` FILE-OVERSIZE — the instruction-file size caps (#270).

THE CLAIM
    No instruction file exceeds 500 lines OR 32 KiB. Both units, because either
    alone has a measured hole: a line cap alone passes ``AGENTS.md`` at 125 lines
    / 39,109 B (the most expensive file in the system, injected into every turn),
    and a byte cap alone passes a 3,000-line file of short lines. A file over
    either cap is a finding — exit 1, like every other class.

    Exemption is a DECLARED ROTATION HEADER, never a filename::

        <!-- rotation: entries older than 2026-10 are in memory/archive/2026-09.md -->

    A filename list ("CHANGELOG.md is always exempt") re-creates the defect the
    rule exists to catch — the file is exempt forever and grows forever.

WHY EVERY LEG HERE IS HERMETIC
    The live corpus is over cap BY DESIGN until the HQ rotation campaign, and
    those files are HQ authorship. A leg pointed at the live tree would be red
    for a reason unrelated to this rule, and the tempting repair is to mute it —
    which is how a size gate becomes decoration. So every fixture below is built
    in ``tmp_path`` and named with ``--file``, and the tool is driven as a
    subprocess exactly as a lane would drive it.

WHY THE SIZES ARE GENERATED
    A hand-written 501-line fixture drifts the moment an editor reflows it, and a
    size leg that quietly stops being about an oversized file asserts nothing.
    ``_lines`` / ``_wide`` build the exact shape each leg needs, so the number in
    a failure message is the number the tool measured.

THE NEGATIVE CONTROLS ARE THE LOAD-BEARING HALF
    ``test_a_small_file_is_not_flagged`` makes the class falsifiable: without it,
    a predicate that flagged EVERYTHING would pass every positive leg above.
    ``test_a_malformed_rotation_header_exempts_nothing`` is the same move one
    layer in — a header predicate loosened to "contains the word rotation" passes
    the valid-header leg and fails exactly this one.
"""

from __future__ import annotations

import pytest

import conftest as cf

TOOL = cf.TOOLS_DIR / "audit" / "oc-lint-laws"

# The caps, restated here so a change to the tool's numbers reddens this module
# instead of silently moving the contract the fixtures are built against.
LINES_CAP = 500
BYTES_CAP = 32768

ROTATION = ("<!-- rotation: entries older than 2026-10 are in "
            "memory/archive/2026-09.md -->")

# The CHANGELOG.md shape: a rotation that needed TWO archives. The live header at
# ``CHANGELOG.md:1`` has read like this since v0.4.379, and the predicate used to
# admit exactly one path — so a lawful, declared rotation scored FILE-OVERSIZE.
# A declared rotation is declared however many archives it took.
ROTATION_TWO = ("<!-- rotation: entries older than v0.4.379 are in "
                "tools/docs/archive/CHANGELOG-v0.4.354-v0.4.378.md and "
                "tools/docs/archive/CHANGELOG-pre-v0.4.354.md -->")


def _lines(path, n):
    """A file of exactly ``n`` SHORT lines (~12 B each) — the LINE-cap shape."""
    path.write_text("".join("short rule line %d\n" % i for i in range(1, n + 1)))
    return path


def _wide(path, n, width):
    """A file of ``n`` lines of ``width`` chars — the BYTE-cap shape.

    Deliberately FEW lines: a fixture that tripped both caps at once could not
    tell which half of the predicate fired, and the two halves have separate
    mutation receipts.
    """
    row = "x" * width + "\n"
    path.write_text(row * n)
    return path


def _with_header(path, body_path, header=ROTATION):
    """``body_path`` prefixed with ``header`` — one line is the only difference."""
    path.write_text(header + "\n" + body_path.read_text())
    return path


@pytest.fixture
def lint(tmp_path, run_tool):
    """``lint(file, *args)`` -> Result, driving the real tool via ``--file``.

    ``OC_LINT_LAWS_TOOLS_DIR`` points the TOOL WALK at an empty fixture ``tools/``
    — the same test hook the shell selftest uses, and it is not optional here.
    Left unset, the tool resolves ``$OC_TOOLS_DIR`` (the live tree) and the
    unrelated DIRECT-LEDGER-READ class fires on a live ``oc-*`` source file, so a
    leg asserting "this fixture is clean" reads rc 1 for a reason that has
    nothing to do with size. Measured before the hook was added: 4 of 12 legs
    red, every one of them the live ledger scan and none of them this rule.
    """
    fake_tools = tmp_path / "tools"
    fake_tools.mkdir()

    def _call(path, *extra):
        return run_tool([str(TOOL), "--file", str(path), *extra], timeout=180,
                        env={"OC_LINT_LAWS_TOOLS_DIR": str(fake_tools)})
    return _call


@pytest.fixture
def corpus(tmp_path):
    """The fixture corpus: every shape a size leg needs, built once per test."""
    d = tmp_path / "corpus"
    d.mkdir()
    body = _lines(d / "body-600.md", 600)          # oversized body, ~9 KB
    return {
        "lines_501": _lines(d / "lines-501.md", LINES_CAP + 1),
        "lines_500": _lines(d / "lines-500.md", LINES_CAP),
        "bytes_33k": _wide(d / "bytes-33k.md", 33, 1023),   # 33,792 B, 33 lines
        "bytes_exact": _wide(d / "bytes-exact.md", 32, 1023),  # 32,768 B
        "small": _lines(d / "small.md", 20),
        "rotated": _with_header(d / "rotated.md", body),
        "rot_two": _with_header(d / "rot-two.md", body, ROTATION_TWO),
        "rot_nodate": _with_header(
            d / "rot-nodate.md", body,
            "<!-- rotation: entries older than are in memory/archive/2026-09.md -->"),
        "rot_nopath": _with_header(
            d / "rot-nopath.md", body,
            "<!-- rotation: entries older than 2026-10 are in -->"),
        "rot_filename": _with_header(
            d / "rot-filename.md", body,
            "<!-- rotation: this file is exempt -->"),
    }


# --- the two caps, one leg each: a file over EITHER is a finding -------------

def test_over_the_line_cap_is_flagged(lint, corpus):
    """501 short lines (~10 KB) — fails the LINE cap alone."""
    res = lint(corpus["lines_501"])
    assert res.rc == 1, "501 lines read rc=%d, want 1\n%s" % (
        res.rc, res.combined[-1200:])
    assert "FILE-OVERSIZE" in res.out, res.combined[-1200:]


def test_over_the_byte_cap_is_flagged(lint, corpus):
    """33 lines / 33,792 B — fails the BYTE cap alone, the AGENTS.md shape.

    This is the leg a line cap alone cannot have: the fixture is nowhere near
    500 lines, and it is the most expensive shape in the system.
    """
    res = lint(corpus["bytes_33k"])
    assert res.rc == 1, "33,792 B in 33 lines read rc=%d, want 1\n%s" % (
        res.rc, res.combined[-1200:])
    assert "FILE-OVERSIZE" in res.out, res.combined[-1200:]


# --- the cap is INCLUSIVE: at the number is legal ----------------------------

@pytest.mark.parametrize("key,what", [("lines_500", "500 lines"),
                                      ("bytes_exact", "32,768 B")],
                         ids=["lines-500", "bytes-32768"])
def test_exactly_at_the_cap_is_clean(lint, corpus, key, what):
    """A file AT the cap is legal — an off-by-one here reddens every legal file.

    Both directions are asserted: the same fixture shape one unit OVER is
    ``test_over_*`` above, so a predicate that accepted everything fails there
    and a predicate that rejected everything fails here.
    """
    res = lint(corpus[key])
    assert res.rc == 0, "%s read rc=%d, want 0\n%s" % (
        what, res.rc, res.combined[-1200:])
    assert "FILE-OVERSIZE" not in res.out, res.combined[-1200:]


# --- the exemption: a DECLARED rotation header, and nothing else -------------

def test_a_declared_rotation_header_exempts(lint, corpus):
    """The same oversized body with the header line: rc 0.

    One line is the only difference from ``lines_501``/``rotated``'s body, so the
    header is isolated as the discriminator rather than inferred from a corpus.
    """
    res = lint(corpus["rotated"])
    assert res.rc == 0, (
        "an oversized file WITH a declared rotation header read rc=%d, want 0 — "
        "the exemption is the only thing that makes the append-only files legal\n%s"
        % (res.rc, res.combined[-1200:]))
    assert "FILE-OVERSIZE" not in res.out, res.combined[-1200:]


def test_a_two_path_rotation_header_exempts(lint, corpus):
    """c32 D-6: a rotation split across TWO archives is still a rotation.

    The same oversized body as ``test_a_declared_rotation_header_exempts``, with
    the header naming two archive paths — the shape ``CHANGELOG.md:1`` carries
    live. The pre-fix predicate admitted exactly ONE ``[^[:space:]]+`` path, so
    this fixture read ``FILE-OVERSIZE`` and rc 1: a lawful, DECLARED rotation
    accused of being an undeclared oversize, which is the false-accusation
    failure the rule's own doc block says it cannot afford.

    The discriminator is the path COUNT, not the header's presence: the one-path
    leg above stays green under the same predicate, so a leg asserting only
    "a header exempts" could never have caught this.
    """
    res = lint(corpus["rot_two"])
    assert res.rc == 0, (
        "an oversized file whose rotation header names TWO archives read rc=%d, "
        "want 0 — a declared rotation is declared however many archives it "
        "took\n%s" % (res.rc, res.combined[-1200:]))
    assert "FILE-OVERSIZE" not in res.out, res.combined[-1200:]

@pytest.mark.parametrize("key,what", [
    ("rot_nodate", "no <date>"),
    ("rot_nopath", "no <archive-path>"),
    ("rot_filename", "a filename-style exemption claim"),
], ids=["no-date", "no-archive-path", "filename-exemption"])
def test_a_malformed_rotation_header_exempts_nothing(lint, corpus, key, what):
    """Three plausible half-fixes, each must still be a finding.

    This is the leg that keeps the exemption honest: a predicate loosened to
    "the file mentions rotation" passes ``test_a_declared_rotation_header_exempts``
    and fails exactly these three.
    """
    res = lint(corpus[key])
    assert res.rc == 1, "%s read rc=%d, want 1\n%s" % (
        what, res.rc, res.combined[-1200:])
    assert "FILE-OVERSIZE" in res.out, res.combined[-1200:]


# --- the finding is usable: a measurement, and --json ------------------------

def test_the_finding_carries_the_measurement(lint, corpus):
    """``<lines>L/<bytes>B`` — the rotation campaign's work order.

    "Too big" without a number cannot be scheduled, and the issue's verification
    table IS this measurement per file.
    """
    res = lint(corpus["lines_501"])
    assert "501L/" in res.out, (
        "the finding does not name the file's line count:\n%s" % res.combined[-800:])
    nbytes = corpus["lines_501"].stat().st_size
    assert "%dB" % nbytes in res.out, (
        "the finding does not name the file's byte count (%d):\n%s"
        % (nbytes, res.combined[-800:]))


def test_the_finding_survives_json(lint, corpus):
    """A consumer reads findings as JSON; the class must be in it, rc still 1."""
    res = lint(corpus["bytes_33k"], "--json")
    assert res.rc == 1, "rc=%d, want 1\n%s" % (res.rc, res.combined[-800:])
    assert '"class":"FILE-OVERSIZE"' in res.out, res.combined[-800:]


# --- THE NEGATIVE CONTROL for the whole class -------------------------------

def test_a_small_file_is_not_flagged(lint, corpus):
    """20 short lines: no size finding.

    Without this, a predicate that flagged every file would pass every positive
    leg in this module and read green.
    """
    res = lint(corpus["small"])
    assert res.rc == 0, "a 20-line file read rc=%d, want 0\n%s" % (
        res.rc, res.combined[-800:])
    assert "FILE-OVERSIZE" not in res.out, res.combined[-800:]


# --- the caps themselves are the declared ones ------------------------------

def test_the_caps_are_the_owner_order():
    """500 lines and 32 KiB, read from the tool's OWN source.

    A leg that restated the numbers without checking them would keep passing
    after the tool moved to a different cap, which is the drift this pins.
    """
    src = TOOL.read_text(encoding="utf-8")
    assert "LINES_CAP=%d" % LINES_CAP in src, (
        "the tool no longer declares LINES_CAP=%d" % LINES_CAP)
    assert "BYTES_CAP=%d" % BYTES_CAP in src, (
        "the tool no longer declares BYTES_CAP=%d" % BYTES_CAP)
