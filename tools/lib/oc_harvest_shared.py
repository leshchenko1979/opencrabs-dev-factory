"""oc_harvest_shared — the Python helpers the harvest PAIR must not fork (#284).

`tools/harvest/oc-harvest-census` and `tools/harvest/oc-harvest-dispatch` each
embed a Python engine in a heredoc. 101 lines of those engines were identical:
four functions — plus the registry set one of them reads — byte-for-byte,
differing in nothing but the file they lived in. This module is now their ONE
home.

Resolution is NOT new machinery: both engines already put `tools/lib` on
`sys.path` and import `oc_claims` / `oc_base_red` from there, failing LOUD (rc 3)
on an ImportError rather than guessing. These imports follow that same contract.

WHAT IS HERE, AND WHY EACH ONE

``get_issue_smoke_pass_ts`` — the load-bearing one: it decides whether an issue
    has a smoke PASS, and that verdict gates ``oc-issue-close``. Two
    implementations of the predicate can disagree, and nothing compared them. Its
    #415 anchoring rules (on a TAB row the structured ``issue=`` field is
    AUTHORITATIVE; the prose regex is a LEGACY FALLBACK only) are the most
    expensive text in either tool, and they were maintained twice.

``parse_iso_ts`` — ``get_issue_smoke_pass_ts``'s only dependency, and also used
    by both swap-history readers.

``SHARED_DECLARATION_REGISTRIES`` + ``filter_substantive_overlap`` — the 3-line
    filter is trivial because the SUBSTANCE is the set it reads, and that set was
    duplicated verbatim beside it in both files. It moves here WITH the function:
    a filter reading a set that still lived in two places would be a second
    drift, not a fix. Gate 2c (``HELD_DEPENDENT_SOAK``) is the caller.

``swap_suffix_start_cached`` — the #276 memoizer. It takes the caller's OWN
    ``_swap_suffix_start`` as its third argument, because the WALKER is one of
    the 12 same-named functions that genuinely differ between the two tools (they
    reach the ancestor probe through different helpers, and their bodies are not
    byte-equal). The CACHE is the duplicated thing; the walker is not. Injecting
    it keeps this module free of either tool's internals and leaves each tool's
    ``check_ancestor`` exactly where the measurement put it.

WHAT IS DELIBERATELY NOT HERE

    The other 12 same-named functions stay per-tool, by measurement and not by
    taste: ``check_fork_path_provenance`` is 66 lines in census and 21 in
    dispatch, and ``check_ancestor`` shells out through ``subprocess.run`` in one
    and ``run_cmd`` in the other. Sharing those would mean inventing a
    lowest-common-denominator signature and silently changing one caller's
    behaviour. Partial duplication is what #284 measured; a shared module in
    disguise would be a worse lie than the copy.
"""
import datetime
import os
import re

# ---------------------------------------------------------------------------
# parse_iso_ts — ISO-8601 (trailing Z) to epoch seconds; 0 when unparseable.
# ---------------------------------------------------------------------------
def parse_iso_ts(ts_str):
    if not ts_str: return 0
    try:
        if ts_str.endswith('Z'):
            ts_str = ts_str[:-1] + '+00:00'
        return int(datetime.datetime.fromisoformat(ts_str).timestamp())
    except Exception:
        return 0

# ---------------------------------------------------------------------------
# swap_suffix_start_cached — memoized contiguous-lineage index (#276).
# ---------------------------------------------------------------------------
_SWAP_LINEAGE_CACHE = {}

def swap_suffix_start_cached(repo_path, swaps, suffix_start):
    """Memoize ``suffix_start(repo_path, swaps)`` under the lineage's sha tuple.

    ``suffix_start`` is the CALLER's own ``_swap_suffix_start`` — see the module
    docstring for why the walker is not shared.
    """
    key = (repo_path, tuple(s for s, _ in swaps))
    if key not in _SWAP_LINEAGE_CACHE:
        _SWAP_LINEAGE_CACHE[key] = suffix_start(repo_path, swaps)
    return _SWAP_LINEAGE_CACHE[key]

# ---------------------------------------------------------------------------
# SHARED_DECLARATION_REGISTRIES + filter_substantive_overlap — gate 2c's filter.
# ---------------------------------------------------------------------------
SHARED_DECLARATION_REGISTRIES = {
    'src/tests/mod.rs',
    'src/brain/tools/mod.rs',
    'src/channels/telegram/mod.rs',
    'src/channels/telegram/rich/mod.rs',
    'src/db/repository/mod.rs',
    'src/memory/mod.rs',
    'src/services/mod.rs',
    'src/utils/mod.rs',
    'src/brain/mod.rs',
    'src/cron/mod.rs',
}

def filter_substantive_overlap(overlap_set):
    return {f for f in overlap_set if f not in SHARED_DECLARATION_REGISTRIES}

# ---------------------------------------------------------------------------
# get_issue_smoke_pass_ts — the smoke-PASS predicate (#415 anchoring).
# ---------------------------------------------------------------------------
def get_issue_smoke_pass_ts(issue_num, state_dir=None):
    if not issue_num:
        return 0
    smoke_file = None
    if state_dir:
        cand = os.path.join(state_dir, 'smoke-verdicts.log')
        if os.path.isfile(cand):
            smoke_file = cand
    if not smoke_file:
        cands = [
            os.path.expanduser('~/.opencrabs/profiles/ops/opencrabs-dev/smoke-verdicts.log'),
            '/root/.opencrabs/profiles/ops/opencrabs-dev/smoke-verdicts.log',
        ]
        for c in cands:
            if os.path.isfile(c):
                smoke_file = c
                break
    if not smoke_file:
        return 0

    earliest_ts = 0
    target_pattern = re.compile(rf'(?:issue=#?|#|\bissue\s+){issue_num}\b', re.IGNORECASE)
    pattern_ts = re.compile(r'^\[?(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?Z)\]?')
    try:
        with open(smoke_file, 'r', encoding='utf-8', errors='ignore') as f:
            for line in f:
                line_str = line.strip()
                if not line_str:
                    continue
                if 'PASS' not in line_str and 'PARKED-OWNER-EYE' not in line_str:
                    continue
                prefix = line_str.split('evidence=')[0] if 'evidence=' in line_str else line_str
                if any(k in prefix for k in ('FAIL', 'DOWNGRADED', 'SUPERSEDED', 'CORRECTION', 'RETRACTED')):
                    continue
                parts = line_str.split('\t')
                # #415 (Design B defect 2): on a TAB row the structured issue=
                # field is AUTHORITATIVE -- it alone decides the anchor. The
                # prose regex below is a LEGACY FALLBACK only, because it cannot
                # tell a verdict's own issue from one its evidence merely
                # CROSS-REFERENCES: measured over the live 1358-row log, 92 of
                # the 254 field-carrying rows name a second issue in prose
                # ('the SAME leg already parked under issue #155', 'already on
                # record for #175 ... and #188', 'that is F3, tracked under
                # #138'), so a row whose field reads issue=#402 would anchor
                # #341 merely for citing it.
                #
                # The field is a SET, never a scalar: 15 live rows carry comma
                # lists (issue=#92,#69, issue=#35,#234,#238,#253,#258) and every
                # member must still anchor -- a scalar == here silently drops
                # all 15. Non-numeric fields (issue=-, issue=cutover-sync-...) and
                # empty ones yield the empty set and match NOTHING, which is the
                # fail-closed direction.
                #
                # Structured fields live before evidence=, which is free prose
                # and may itself contain tabs.
                issue_field = None
                for p in parts:
                    if p.startswith('evidence='):
                        break
                    if p.startswith('issue='):
                        issue_field = {t.lstrip('#').strip()
                                       for t in p.split('=', 1)[1].split(',')
                                       if t.lstrip('#').strip().isdigit()}
                        break
                matched = False
                if issue_field is not None:
                    matched = str(issue_num) in issue_field
                elif len(parts) >= 2 and (parts[1] == str(issue_num) or (len(parts) >= 3 and parts[2] == str(issue_num))):
                    matched = True
                elif target_pattern.search(line_str):
                    matched = True
                if not matched:
                    continue
                m = pattern_ts.match(line_str)
                if m:
                    ts = parse_iso_ts(m.group(1))
                    if ts > 0 and (earliest_ts == 0 or ts < earliest_ts):
                        earliest_ts = ts
    except Exception:
        pass
    return earliest_ts
