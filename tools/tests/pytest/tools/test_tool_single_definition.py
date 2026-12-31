"""ONE definition per shared helper -- the #284 anti-fork guard.

WHAT IT PINS
    #284 measured two real copy-paste forks in ``tools/``: ``oc_priority_apply``
    (29 lines, twice) and four Python helpers duplicated verbatim between
    ``oc-harvest-census`` and ``oc-harvest-dispatch`` (101 lines). Both were
    fixed by extraction -- to ``tools/lib/oc-priority.sh`` and
    ``tools/lib/oc_harvest_shared.py``. This module is the part that keeps the
    fork from growing BACK: without it the next edit can re-inline a copy and
    every test stays green, which is exactly how the first fork survived.

WHY THE SCANNER IS TESTED AND NOT JUST RUN
    "exactly one definition" is trivially true of a scanner that reads nothing.
    The #269 lesson (a self-graded stub) is why the negative control below
    injects a duplicate into a temp tree and asserts the scanner FINDS it. A leg
    that only ever reports "1" cannot tell a clean tree from a blind instrument.

WHY ``.bak`` FILES ARE FILTERED
    The same trap #284's own measurement hit: 27 gitignored ``.bak`` copies sit
    inside group dirs, so a naive walk reports 5 copies of ``oc-ledger`` and 6
    of ``oc-questions`` (since removed from this tree, 2026-12-30). Grading a
    stale backup as a live definition would redden
    this guard permanently, and the tempting repair would be to delete the guard.
"""

from __future__ import annotations

import os
import re

import pytest

import conftest as cf

TOOLS_DIR = cf.TOOLS_DIR

EXCLUDED_SUFFIXES = (".bak", ".pyc", ".pyo", ".orig", ".rej", ".swp", "~")
EXCLUDED_DIRS = {"__pycache__", ".pytest_cache", "node_modules"}

# The shared helpers, and the ONE file each is allowed to be defined in.
SINGLE_DEFINITION = {
    # shell: the #77 priority ladder
    "oc_priority_apply": ("tools/lib/oc-priority.sh", r"^oc_priority_apply\(\)"),
    # shell: factory #436 — is an `Issue-Ref:` trailer BARE (`#N`, no
    # owner/repo prefix)? ONE predicate for every lane: oc-land refuses on it
    # (rc 4 BARE-ISSUE-REF). A second copy is exactly the fork #284 closed, and
    # the three commits that landed mislinked prove a wrapper-only check is not
    # enough — the refusal has to read the same answer everywhere.
    "oc_issue_ref_bare": ("tools/lib/oc-log.sh", r"^oc_issue_ref_bare\(\)"),
    # shell: factory #436 — the RANGE walker built on that predicate. It was
    # first written inside tools/ship/oc-land and moved to the lib the moment a
    # SECOND pusher called it: tools/ship/oc-build's ship leg lands on
    # refs/heads/main too (reached through oc-ship), so one loop answers for
    # both refusals rather than two scanners that can drift.
    "oc_issue_ref_bare_range": (
        "tools/lib/oc-log.sh",
        r"^oc_issue_ref_bare_range\(\)",
    ),
    # shell: what a carrier run BUILT (#72/#331; ONE copy for oc-status +
    # oc-build, moved to the lib by the 2026-12-21 DRY pass)
    "shipwait_candidate_built_sha": (
        "tools/lib/oc-deploy-lib.sh",
        r"^shipwait_candidate_built_sha\(\)",
    ),
    # shell: factory #465 — the publish leg's `fork-cycle` BUMP predicate. It lived
    # in oc-ship-discover (shipchain_cycle_only), was ported to oc-ship-watch
    # (ship_watch_cycle_only + its delta form), and oc-fanout had no reading of it
    # at all — that was #465. Three copies is how a predicate drifts (the issue
    # asks for one shared copy), so both former copies are now thin wrappers that
    # delegate here, and the consumers keep their own wrapper names.
    "oc_cycle_only": ("tools/lib/oc-cycle.sh", r"^oc_cycle_only\(\)"),
    "oc_cycle_only_range": ("tools/lib/oc-cycle.sh", r"^oc_cycle_only_range\(\)"),
    # python: the four verbatim-duplicated harvest helpers
    "parse_iso_ts": ("tools/lib/oc_harvest_shared.py", r"^def parse_iso_ts\("),
    "get_issue_smoke_pass_ts": (
        "tools/lib/oc_harvest_shared.py",
        r"^def get_issue_smoke_pass_ts\(",
    ),
    "filter_substantive_overlap": (
        "tools/lib/oc_harvest_shared.py",
        r"^def filter_substantive_overlap\(",
    ),
    "swap_suffix_start_cached": (
        "tools/lib/oc_harvest_shared.py",
        r"^def swap_suffix_start_cached\(",
    ),
    "SHARED_DECLARATION_REGISTRIES": (
        "tools/lib/oc_harvest_shared.py",
        r"^SHARED_DECLARATION_REGISTRIES\s*=",
    ),
    # python: the four pure chain-exit predicates lifted out of
    # tools/ship/oc-ship by factory #419 (option B). The shell functions in
    # oc-ship are THIN shims that route into this ONE module; a `case` table
    # growing back into a shim is the fork these four entries close.
    "chain_remedy": (
        "tools/lib/oc_chain_predicates.py",
        r"^def chain_remedy\(",
    ),
    "chain_rearm_action": (
        "tools/lib/oc_chain_predicates.py",
        r"^def chain_rearm_action\(",
    ),
    "chain_refusal_class": (
        "tools/lib/oc_chain_predicates.py",
        r"^def chain_refusal_class\(",
    ),
    "chain_cancel_class": (
        "tools/lib/oc_chain_predicates.py",
        r"^def chain_cancel_class\(",
    ),
}


def _live_files(root):
    """Every live (non-.bak, non-bytecode) file under ``root``, as rel paths."""
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in EXCLUDED_DIRS]
        for name in filenames:
            if name.endswith(EXCLUDED_SUFFIXES):
                continue
            full = os.path.join(dirpath, name)
            yield os.path.relpath(full, os.path.dirname(root))


def _find_definitions(root, pattern):
    """``[(relpath, lineno)]`` for every line in a live file matching ``pattern``.

    ``root`` is the ``tools/`` dir; returned paths are relative to its PARENT, so
    they read as ``tools/lib/oc-priority.sh`` and compare directly to
    ``SINGLE_DEFINITION``.
    """
    rx = re.compile(pattern)
    hits = []
    for rel in _live_files(root):
        try:
            with open(os.path.join(os.path.dirname(root), rel), encoding="utf-8",
                      errors="ignore") as f:
                for i, line in enumerate(f, 1):
                    if rx.match(line):
                        hits.append((rel, i))
        except OSError:
            continue
    return sorted(hits)


@pytest.mark.parametrize("symbol", sorted(SINGLE_DEFINITION))
def test_symbol_has_exactly_one_definition(symbol):
    """Each extracted helper is defined ONCE, in its declared home (#284)."""
    home, pattern = SINGLE_DEFINITION[symbol]
    hits = _find_definitions(TOOLS_DIR, pattern)
    where = ", ".join("%s:%d" % h for h in hits) or "(none)"
    assert len(hits) == 1, (
        "%s must have exactly ONE definition in tools/ (found %d: %s).\n"
        "It lives in %s -- a second copy is the fork #284 closed; import or "
        "source the shared definition instead of re-inlining it."
        % (symbol, len(hits), where, home)
    )
    assert hits[0][0] == home, (
        "%s is defined in %s, but its ONE home is %s"
        % (symbol, hits[0][0], home)
    )


def test_harvest_engines_define_none_of_the_shared_helpers():
    """The two heredoc engines carry NO local copy of the shared four.

    Checked against the ENGINES rather than the whole file: the import block at
    the top legitimately names each symbol, so a whole-file substring search
    would pass for the wrong reason.
    """
    # #294: oc-harvest-census's engine moved OUT of its heredoc into
    # tools/lib/oc_harvest_census_engine.py, so the engine to scan is that
    # module. Scanning the tool now would find the small record-writer heredoc
    # and pass for the wrong reason — the same defect this test exists to catch,
    # one layer up.
    #
    # #348: oc-harvest-dispatch was retired to tools/archive/, so its heredoc is
    # no longer a live engine and dropped out of this list. The census ENGINE
    # stays: it is a lib module (#294), still in tools/lib/, and remains the
    # place a re-inlined copy of the shared four would land.
    engines = [
        TOOLS_DIR / "lib" / "oc_harvest_census_engine.py",
    ]
    forbidden = [
        "def parse_iso_ts(",
        "def get_issue_smoke_pass_ts(",
        "def filter_substantive_overlap(",
        "def swap_suffix_start_cached(",
        "SHARED_DECLARATION_REGISTRIES = {",
    ]
    for path in engines:
        text = path.read_text(encoding="utf-8", errors="ignore")
        lines = text.split("\n")
        # Isolate the <<'OCPY' heredoc: the shell wrapper is not Python and must
        # not be scanned as if it were.
        if path.suffix == ".py":
            # Already a module (#294) — the whole file IS the engine.
            engine = text
        else:
            try:
                start = next(
                    i for i, l in enumerate(lines)
                    if l.strip().endswith("<<'OCPY'") and "python3" in l
                ) + 1
                end = next(j for j in range(start, len(lines)) if lines[j].rstrip() == "OCPY")
            except StopIteration:  # pragma: no cover - the heredoc is the tool's spine
                pytest.fail("%s: could not locate the <<'OCPY' heredoc" % path.name)
            engine = "\n".join(lines[start:end])
        for needle in forbidden:
            assert needle not in engine, (
                "%s re-inlined %r into its engine; the shared module "
                "(tools/lib/oc_harvest_shared.py) is the ONE home (#284)."
                % (path.name, needle)
            )
        # ...and it must actually IMPORT the shared module, or the removal above
        # would have left a NameError at runtime instead of a passing guard.
        assert "from oc_harvest_shared import" in engine, (
            "%s does not import tools/lib/oc_harvest_shared.py" % path.name
        )


def test_scanner_finds_an_injected_duplicate(tmp_path):
    """NEGATIVE CONTROL -- the scanner is not blind (#269).

    Without this, every assertion above passes just as happily against a scanner
    that returns nothing. A duplicate is planted in a throwaway tree and the SAME
    function must report two hits, including the injected one.
    """
    tools = tmp_path / "tools"
    (tools / "lib").mkdir(parents=True)
    (tools / "ship").mkdir()
    real = tools / "lib" / "oc-priority.sh"
    real.write_text("oc_priority_apply() {\n  :\n}\n", encoding="utf-8")
    # A stale backup beside it must NOT count...
    (tools / "lib" / "oc-priority.sh.bak").write_text(
        "oc_priority_apply() {\n  :\n}\n", encoding="utf-8")
    assert len(_find_definitions(tools, r"^oc_priority_apply\(\)")) == 1

    # ...but a live duplicate MUST.
    dup = tools / "ship" / "oc-ship"
    dup.write_text("oc_priority_apply() {\n  :\n}\n", encoding="utf-8")
    hits = _find_definitions(tools, r"^oc_priority_apply\(\)")
    assert len(hits) == 2, "scanner missed the injected duplicate: %s" % (hits,)
    assert any(h[0].endswith("ship/oc-ship") for h in hits)
