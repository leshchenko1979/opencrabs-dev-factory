"""oc_harvest_census_engine — the oc-harvest-census engine, as an importable MODULE (#294).

WHY THIS FILE EXISTS
    The engine used to be a heredoc inside ``run_engine()``::

        run_engine() { python3 - "$@" <<'OCPY'
          ... 3,327 lines ...
        OCPY
        }

    Two costs, and only the second is the real one.

    1. CPython cannot write a ``.pyc`` for a stdin script, so all 3,327 lines
       were re-compiled on EVERY call. Measured 167-201 ms/call as a heredoc vs
       150-181 ms/call as a ``.py`` file: ~19 ms/call, ~2.3 s over the selftest.

    2. The engine was a SCRIPT, not a module: ~50 top-level executable
       statements and no ``if __name__ == "__main__"`` guard, so importing it
       RAN the tool and died ``SystemExit(3)`` at the argv parse. That is what
       made one interpreter fork per call unavoidable instead of one import
       plus N in-process calls. THIS is the prize; (1) is a side effect.

WHAT IS WHERE
    * module level — imports, regex/constant tables, and EVERY function. The
      four functions that used to sit below the driver
      (``get_main_resident_commits``, ``member_commits``, ``member_ready``,
      ``cycle_note``) are hoisted here, because module-level callers reach them:
      ``set_soak_clock`` -> ``member_commits`` -> ``get_main_resident_commits``.
    * ``main(argv=None)`` — the driver: argv parse, fixture/mock env reads, the
      PR-list fetch, and the ``check``/``clusters``/``walk``/``scan``/``sync``
      dispatch. Bodies are byte-identical to the heredoc's.
    * ``_MAIN_COMMITS_CACHE`` and ``issue_map`` are MODULE state. Both were
      driver locals while the engine was a script; the hoisted functions read
      them, so ``main()`` rebinds them via ``global``.

EXIT CODES ARE UNCHANGED
    ``main`` still calls ``sys.exit(N)`` on every refusal path, exactly as the
    script did — a process exit IS how those paths report, so nothing was
    rewritten into a return code. ``if __name__ == "__main__"`` keeps
    ``python3 <this file>`` and ``python3 -m`` behaving as the heredoc did.

THE THREE EDITS, AND NOTHING ELSE
    This is a REFACTOR. The bodies are byte-for-byte the heredoc's; the only
    differences are mechanical:
      * ``sys.argv`` -> ``argv`` inside the driver (it is a parameter now);
      * ``_TOOLS_DIR`` resolves from ``__file__`` instead of ``sys.argv[0]``
        (a module HAS a ``__file__``; a stdin script does not);
      * the driver is indented into ``main``.
    Behaviour is pinned by the tool's own 117-case selftest and by
    ``tools/tests/pytest/tools/test_census_engine_import.py``, which drives this
    module IN-PROCESS and asserts it does not raise at import.
"""

# --- imports, sys.path setup, shared-lib imports (verbatim) ---
import sys, os, json, re, subprocess, argparse, time, glob  # #284: datetime moved to oc_harvest_shared

# The claim-CLOSURE and claim-FOOTPRINT predicates are NOT local to this tool
# (#307). `tools/lib/oc_claims.py` owns both; a copy here is a drift, and this
# file had accumulated two of them — a pre-#305 closure form that closed a
# claim on a mere prose mention of `#N` by an unrelated actor, and an
# unanchored `git log -n 10 --grep=#N` that read upstream commit prose as work.
_TOOLS_DIR = os.environ.get('OC_TOOLS_DIR') or \
    os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(_TOOLS_DIR, 'lib'))
try:
    import oc_claims
except ImportError as _oc_err:  # pragma: no cover - fail loud, never guess
    sys.stderr.write('oc-harvest-census: cannot import tools/lib/oc_claims.py (%s)\n' % _oc_err)
    sys.exit(3)

# #630: the BASE-RED marker store. `oc-pr-fault-scope` DECIDES BASE-FAULT -- the
# failure sits in the base the unit is cut from, not in the unit -- and until
# #630 that decision was only PRINTED, so no later run could read it. Sharing
# ONE module with the writer is what keeps the key from drifting between the
# two ends.
try:
    import oc_base_red
except ImportError as _oc_err:  # pragma: no cover
    sys.stderr.write('oc-harvest-census: cannot import tools/lib/oc_base_red.py (%s)\n' % _oc_err)
    sys.exit(3)

# #284: the four helpers this engine shared verbatim with its sibling are now
# ONE module (tools/lib/oc_harvest_shared.py), imported exactly the way oc_claims
# and oc_base_red above are -- same sys.path entry, same loud rc-3 on failure.
try:
    from oc_harvest_shared import (
        parse_iso_ts, get_issue_smoke_pass_ts, filter_substantive_overlap,
        swap_suffix_start_cached as _shared_swap_suffix_start_cached,
        SHARED_DECLARATION_REGISTRIES,
    )
except ImportError as _oc_err:  # pragma: no cover - fail loud, never guess
    sys.stderr.write('oc-harvest-census: cannot import tools/lib/oc_harvest_shared.py (%s)\n' % _oc_err)
    sys.exit(3)


def load_swap_history(state_dir):
    swaps = []
    if not state_dir or not os.path.exists(state_dir):
        return swaps
    journals = glob.glob(os.path.join(state_dir, 'oc-deploy', 'journal', 'swap-*.jsonl'))
    for jf in journals:
        try:
            with open(jf) as f:
                for line in f:
                    if not line.strip(): continue
                    data = json.loads(line)
                    if data.get('step') == 'auto-swap' and data.get('sha') and data.get('ts'):
                        ts_val = parse_iso_ts(data['ts'])
                        if ts_val > 0:
                            swaps.append((data['sha'], ts_val))
                        break
        except Exception:
            pass
    meta_path = os.path.join(state_dir, 'deployed.meta.json')
    if os.path.exists(meta_path):
        try:
            with open(meta_path) as f:
                data = json.load(f)
                ts_str = data.get('swapped_at') or data.get('ts')
                sha = data.get('sha')
                ts_val = parse_iso_ts(ts_str)
                if sha and ts_val > 0:
                    swaps.append((sha, ts_val))
        except Exception:
            pass
    swaps.sort(key=lambda x: x[1])
    dedup = {}
    for s_sha, s_ts in swaps:
        if s_sha not in dedup or s_ts < dedup[s_sha]:
            dedup[s_sha] = s_ts
    return sorted(dedup.items(), key=lambda x: x[1])

_TWIN_SCAN_CACHE = {}

def check_ancestor(commit, base_ref, repo_path):
    rc = subprocess.run(['git', '-C', repo_path, 'merge-base', '--is-ancestor', commit, base_ref], capture_output=True).returncode
    return rc == 0

def _swap_suffix_start(repo_path, swaps):
    if len(swaps) < 2:
        return 0
    newest = swaps[-1][0]
    i = len(swaps) - 1
    while i > 0 and check_ancestor(swaps[i - 1][0], newest, repo_path):
        i -= 1
    return i

# #284: the memoizer is shared; the WALKER is not (it differs between the pair),
# so every call passes THIS tool's `_swap_suffix_start` in explicitly.
swap_suffix_start_cached = _shared_swap_suffix_start_cached

def _patch_ids_streaming(producer_cmd):
    """#363: STREAM a patch producer into `git patch-id --stable`.

    The pre-#363 shape captured BOTH sides in RAM -- the whole `git log -p`
    text as ONE Python string (26.6 MB on this repo, 61.7 MB on the binary
    fork) and then the patch-id output on top of it. On a 961 MiB host that is
    a swap trigger. A pipe holds neither: the producer is throttled by the
    consumer, so the peak is a pipe buffer, not a history.
    """
    prod = subprocess.Popen(producer_cmd, stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL)
    pid = subprocess.Popen(['git', 'patch-id', '--stable'],
                           stdin=prod.stdout, stdout=subprocess.PIPE, text=True)
    prod.stdout.close()  # the consumer owns the read end now; ours is surplus
    try:
        for line in pid.stdout:
            parts = line.split()
            if len(parts) >= 2:
                yield parts[0], parts[1]
    finally:
        # The twin walk RETURNS the moment it holds the target, abandoning this
        # generator. Close the consumer so the producer takes EPIPE and exits,
        # then reap both -- otherwise a full scan leaks a git pair per range.
        pid.stdout.close()
        pid.wait()
        prod.wait()

def get_patch_id(commit, repo_path):
    for pid, _sha in _patch_ids_streaming(['git', '-C', repo_path, 'show', commit]):
        return pid
    return None

def range_patch_ids(repo_path, base_sha, tip_sha):
    cmd = ['git', '-C', repo_path, 'log', '-p', '--no-merges', '--format=commit %H']
    if base_sha:
        cmd.append(f'{base_sha}..{tip_sha}')
    else:
        # #363: with no base the old range collapsed to the bare tip, which git
        # reads as THE WHOLE HISTORY reachable from it -- 61.7 MB of patch text
        # and a 211 MB git peak on the binary fork, walked once per full twin
        # scan. What that bought was the coarsest attribution there is: EVERY
        # pre-first-swap patch-id -> the OLDEST swap ts, and an earlier anchor
        # only ever shortens the remaining soak -- the permissive direction.
        # Bound it to the swap's OWN commit: that change IS attributable to
        # swaps[0]; anything older belongs to no swap this journal can name, and
        # leaving it unresolved (-> REFUSE) is the conservative direction.
        cmd += ['--max-count', '1', tip_sha]
    yield from _patch_ids_streaming(cmd)

def twin_deploy_ts(commit_sha, repo_path, swaps, before_idx):
    if before_idx <= 0:
        return 0
    target = get_patch_id(commit_sha, repo_path)
    if not target:
        return 0
    key = (repo_path, tuple(s for s, _ in swaps))
    state = _TWIN_SCAN_CACHE.setdefault(key, {'next_idx': 0, 'pid_ts': {}})
    pid_ts = state['pid_ts']
    if target in pid_ts:
        return pid_ts[target]
    while state['next_idx'] < before_idx:
        i = state['next_idx']
        state['next_idx'] += 1
        base = swaps[i - 1][0] if i > 0 else None
        for pid, _sha in range_patch_ids(repo_path, base, swaps[i][0]):
            pid_ts.setdefault(pid, swaps[i][1])
        if target in pid_ts:
            return pid_ts[target]
    return pid_ts.get(target, 0)

def get_issue_from_commit(commit_sha, repo_path):
    cmd = ['git', '-C', repo_path, 'log', '-1', '--format=%s%x09%(trailers:key=Issue-Ref,valueonly)%x09%(trailers:key=Session-Id,valueonly)', commit_sha]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 or not res.stdout.strip():
        return None
    parts = res.stdout.strip().split('\t')
    subject = parts[0]
    issue_ref = parts[1] if len(parts) > 1 else ''
    # #369: the canonical parse, never a local `#?(\d+)` copy — the optional
    # hash reads a slug-form trailer as the owner handle's 1979.
    refs = oc_claims.commit_issue_refs(issue_ref, subject)
    return refs[0] if refs else None


def get_commit_deploy_ts(commit_sha, repo_path, swaps, mock_deployed_ts=None, state_dir=None):
    if mock_deployed_ts is not None and int(mock_deployed_ts) > 0:
        return int(mock_deployed_ts)
    mock_env = os.environ.get('OC_HARVEST_MOCK_DEPLOYED_TS')
    if mock_env and mock_env.isdigit() and int(mock_env) > 0:
        return int(mock_env)
    if not swaps:
        return 0
    for s_sha, s_ts in swaps:
        if commit_sha == s_sha or commit_sha.startswith(s_sha) or s_sha.startswith(commit_sha):
            return s_ts
    if not os.path.isdir(repo_path):
        return 0
    latest_sha = swaps[-1][0]
    suffix_start = swap_suffix_start_cached(repo_path, swaps, _swap_suffix_start)
    ts = 0
    if check_ancestor(commit_sha, latest_sha, repo_path):
        low = suffix_start
        high = len(swaps) - 1
        earliest_idx = high
        while low <= high:
            mid = (low + high) // 2
            mid_sha = swaps[mid][0]
            if check_ancestor(commit_sha, mid_sha, repo_path):
                earliest_idx = mid
                high = mid - 1
            else:
                low = mid + 1
        ts = swaps[earliest_idx][1]
    if suffix_start > 0:
        twin_ts = twin_deploy_ts(commit_sha, repo_path, swaps, suffix_start)
        if twin_ts and (ts == 0 or twin_ts < ts):
            ts = twin_ts
    # #292: minor context shifts during conflict resolution change the patch-id,
    # defeating twin searches. Fall back to smoke-verdicts.log issue-ref anchoring
    # ONLY when the swap path yielded nothing (Design B defect 1, #415): a smoke
    # row is a weaker anchor than a resolved swap, and the fallback can only ever
    # move the anchor EARLIER, so letting it override a correct swap value can
    # only ever shorten a soak: a one-directional failure toward a false APPROVE.
    if ts == 0:
        st_dir_use = state_dir or os.environ.get('STATE_DIR', '')
        iss_num = get_issue_from_commit(commit_sha, repo_path)
        if iss_num:
            smoke_ts = get_issue_smoke_pass_ts(iss_num, st_dir_use)
            if smoke_ts:
                ts = smoke_ts
    return ts

def _pr_list_limit():
    """The `gh pr list` window. `gh pr list` returns the NEWEST N PRs, so this
    is a MOVING window, not a filter: a landing older than it is invisible to
    every leg below, and the gate then reads the unit as ELIGIBLE (#19).
    Env-overridable so the saturation guard below is testable hermetically."""
    try:
        return max(1, int(os.environ.get('OC_HARVEST_PR_LIMIT', '1000')))
    except ValueError:
        return 1000

def get_prs(upstream_repo, mock_prs_file=None):
    limit = _pr_list_limit()
    if mock_prs_file and os.path.exists(mock_prs_file):
        with open(mock_prs_file) as f:
            rows = json.load(f)
    else:
        cmd = [
            'gh', 'pr', 'list', '--repo', upstream_repo,
            '--state', 'all', '--limit', str(limit),
            # `files` feeds the #416 IDENTITY leg: a title's `(#N)` or a head branch
            # is an ATTRIBUTION, and the cited PR's own changed files must intersect
            # the issue's surface before a MERGED/IN_FLIGHT inference may refuse.
            '--json', 'number,title,state,headRefName,mergedAt,body,files'
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(f'gh pr list failed: {res.stderr.strip()}')
        rows = json.loads(res.stdout)
    # #19 FAIL-CLOSED SATURATION GUARD: a window that came back FULL may be
    # TRUNCATED, and a truncated window cannot prove a PR is ABSENT -- so an
    # ELIGIBLE verdict drawn from it would be a false allow (the duplicate-PR
    # risk). Refuse with a named remedy instead. Measured 2026-10-06: the fixed
    # 150 window covered only PRs 1589..1956 of 381, hiding PR #1556 -> issue
    # #133, which then read ELIGIBLE rc=0.
    if len(rows) >= limit:
        raise RuntimeError(
            'gh pr list returned %d row(s), the full requested window of %d -- the '
            'window may be TRUNCATED, so a PR outside it cannot be read as absent. '
            'REMEDY: raise OC_HARVEST_PR_LIMIT above the upstream PR count '
            '(currently ~381). Refusing rather than returning a possibly-false '
            'ELIGIBLE (#19).' % (len(rows), limit))
    return rows

def get_issue_live_state(issue_num, fork_repo='leshchenko1979/opencrabs', mock_file=None):
    # #415: the target's OWN state on the fork. A merge inference is drawn from
    # upstream PRs and branch names, and either can name an issue that was later
    # REOPENED -- so the live state is the authority, never the inference. A
    # REOPENED issue means the merged work did not actually land it.
    # #416: `title`/`body` ride along so the SAME read supplies the issue's own
    # surface for the identity leg -- one fork-issue read, two consumers.
    # Returns None when the state cannot be read: absence of evidence is not a
    # REOPENED verdict, so the caller keeps the refusal.
    if mock_file and os.path.exists(mock_file):
        try:
            with open(mock_file) as f:
                loaded = json.load(f)
        except Exception:
            return None
        rec = loaded.get(str(issue_num))
        return dict(rec) if isinstance(rec, dict) else None
    res = subprocess.run(
        ['gh', 'issue', 'view', str(issue_num), '--repo', fork_repo,
         '--json', 'state,stateReason,title,body'],
        capture_output=True, text=True)
    if res.returncode != 0:
        return None
    try:
        return json.loads(res.stdout)
    except Exception:
        return None

# ---- #20: the CONDITIONAL row's prerequisite ---------------------------------
# A `conditionally-upstreamable` row's `condition` is a PREREQUISITE-CHAIN state
# -- has the named prerequisite landed? -- and NOT a portability claim, so it is
# an ISSUE/PR-STATE question, never a SURFACE question. Measured 2026-10-06:
# the SURFACE premise already reads CHANGED on units 556/580 while both remain
# gated, so a surface diff reports "matured" on a row that is still not portable
# and would false-alarm the widened leg. Hence a separate reader.
_PREREQ_QUALIFIED_RE = re.compile(r'(?<![A-Za-z0-9_./-])([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#(\d+)')
_PREREQ_BARE_RE = re.compile(r'(?<![A-Za-z0-9_#/-])#(\d+)')

def prerequisite_refs(record, default_repo='opencrabs/opencrabs'):
    """The prerequisite refs a CONDITIONAL row names, as `owner/repo#N`.

    `prerequisite` is the structured field and is read FIRST; `condition` is
    free prose and is the fallback (the law's own wording: conditional rows
    "carry `prerequisite` / `condition`"). A BARE `#N` -- no owner/repo -- is
    qualified with `default_repo`, since a prerequisite is by construction
    upstream-side. Order is preserved and de-duplicated.
    """
    out, seen = [], set()
    for _src in (record.get('prerequisite'), record.get('condition')):
        if not _src:
            continue
        _text = str(_src)
        _found = [('%s#%s' % (m.group(1), m.group(2))) for m in _PREREQ_QUALIFIED_RE.finditer(_text)]
        if not _found:
            _found = ['%s#%s' % (default_repo, m.group(1)) for m in _PREREQ_BARE_RE.finditer(_text)]
        for _ref in _found:
            if _ref not in seen:
                seen.add(_ref)
                out.append(_ref)
    return out

def get_prerequisite_state(ref, mock_file=None):
    """The live state of ONE prerequisite ref (`owner/repo#N`), or None.

    `gh api repos/<repo>/issues/<n>` is used rather than `gh issue view` /
    `gh pr view` because a PR and an issue share one number space: the single
    endpoint answers for both and its `pull_request` key names which it is.
    Returns None when the state cannot be read -- absence of evidence is not a
    "landed" verdict, so the caller reports UNVERIFIED rather than a clean bill.
    """
    _m = re.match(r'^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#(\d+)$', str(ref or '').strip())
    if not _m:
        return None
    repo, num = _m.group(1), _m.group(2)
    if mock_file and os.path.exists(mock_file):
        try:
            with open(mock_file) as f:
                loaded = json.load(f)
        except Exception:
            return None
        rec = loaded.get('%s#%s' % (repo, num))
        return dict(rec) if isinstance(rec, dict) else None
    res = subprocess.run(
        ['gh', 'api', 'repos/%s/issues/%s' % (repo, num)],
        capture_output=True, text=True)
    if res.returncode != 0:
        return None
    try:
        _d = json.loads(res.stdout)
    except Exception:
        return None
    return {'state': str(_d.get('state') or '').lower(),
            'state_reason': _d.get('state_reason'),
            'kind': 'pr' if _d.get('pull_request') else 'issue',
            'title': _d.get('title') or ''}

def upstream_ref(repo_path):
    """The ref the upstream-commit arms read. ONE home (#301): the squash map
    and the CLOSED-PR ancestry leg must resolve the SAME ref, or they classify
    against different histories."""
    cmd = ['git', '-C', repo_path, 'rev-parse', '--verify', 'adolfousier/main']
    return 'adolfousier/main' if subprocess.run(cmd, capture_output=True).returncode == 0 else 'HEAD'

def get_squashed_upstream_prs(repo_path, mock_squashed_file=None):
    if mock_squashed_file and os.path.exists(mock_squashed_file):
        try:
            with open(mock_squashed_file) as f:
                loaded = json.load(f)
                return {int(k): v for k, v in loaded.items()}
        except Exception:
            return {}
    if not os.path.isdir(repo_path):
        return {}
    ref = upstream_ref(repo_path)
    # #301: FULL history (a `-n 1000` window against 4991 upstream commits
    # silently hid the older landings this leg exists to find -- census
    # `clusters` trap (c): never page silently), and the arms live in ONE home,
    # `oc_claims.squash_signature`: subject `(#N)` / `Merge PR #N` / body
    # `Squashed from PR #N`. The BODY arm is load-bearing -- 55 landings exist
    # ONLY in a body (#288: PR #1556 -> issue #133), so a shape-only pass
    # re-opens the false allow #288 closed. Full pass 4.0 MB / 0.42 s.
    # Records split on \x1e, NOT newlines: a body is multi-line.
    cmd = ['git', '-C', repo_path, 'log', '--format=%H%x1f%s%x1f%P%x1f%b%x1e', ref]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        return {}
    squashed = {}
    for pr_num, sha in oc_claims.squash_signature(res.stdout.split('\x1e')).items():
        squashed[pr_num] = {
            'sha': sha,
            'short_sha': sha[:12],
            'subject': '',
        }
    return squashed

def get_ahead_commits(repo_path, mock_commits_file=None):
    if mock_commits_file and os.path.exists(mock_commits_file):
        with open(mock_commits_file) as f:
            return json.load(f)
    if not os.path.isdir(repo_path):
        return []
    cmd = [
        'git', '-C', repo_path, 'log', 'adolfousier/main..origin/main',
        # #369: an EMPTY separator CONCATENATES multiple Issue-Ref values
        # ('#217leshchenko1979/opencrabs#217' on 4692f3ef2), so a two-trailer
        # commit hands the parser garbage. `%x2c` is the comma
        # oc_claims.parse_issue_ref_value already splits on.
        '--format=%H%x1f%h%x1f%s%x1f%(trailers:key=Issue-Ref,valueonly,separator=%x2c)%x1f%ct'
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        return []
    commits = []
    for line in res.stdout.strip().split('\n'):
        if not line: continue
        parts = line.split('\x1f')
        if len(parts) < 5: continue
        full_sha = parts[0]
        short_sha = parts[1] if len(parts) > 1 else full_sha[:7]
        subject = parts[2] if len(parts) > 2 else ''
        trailer = parts[3].strip() if len(parts) > 3 else ''
        commit_ts = int(parts[4]) if len(parts) > 4 and parts[4].strip().isdigit() else 0
        commits.append({
            'sha': full_sha, 'short_sha': short_sha,
            'subject': subject, 'trailer': trailer,
            'commit_ts': commit_ts
        })
    return commits

def parse_issue_map(prs):
    issue_map = {}
    pr_entries = []
    for p in prs:
        num = p['number']
        state = p['state']
        title = p.get('title', '')
        body = p.get('body', '') or ''
        head = p.get('headRefName', '') or ''
        merged_at = p.get('mergedAt')
        
        issues = set()
        # factory#12: a whole-body scan cannot tell an IMPLEMENTATION from a
        # MENTION. A PR that DECLARES its issue -- a labelled `Original issue:`
        # / `Fork issue:` / `Originating fork issue:` line -- is authoritative:
        # key the declaration's refs PLUS any STRUCTURED claim line (a markdown
        # table row, or a line that is only the link). A prose mention is
        # context, not a claim, and must not key IN_FLIGHT (measured: PR #1922
        # named fork #580/#697 in prose while implementing #721 only, so
        # `check 580` / `check 697` refused IN_FLIGHT falsely).
        # A PR with NO declaration line keeps the permissive arms: the corpus
        # carries older conventions (`Originating fork issue:`, `Fork issue:`,
        # bare bullet lists) whose mappings must not be lost -- dropping a
        # MERGED mapping is the DANGEROUS direction (a false release).
        _DECL_RE = re.compile(
            r'^\s*[>\-*]?\s*(?:original\s+issue|originating\s+fork\s+issue|fork\s+issue)\s*:', re.I)
        _FULL_REF_RE = re.compile(
            r'(?:https?://github\.com/)?leshchenko1979/opencrabs(?:/issues/|#(?:issues/)?)(\d+)')
        _body_lines = body.split('\n')
        if any(_DECL_RE.search(_ln) for _ln in _body_lines):
            for _ln in _body_lines:
                _claim = bool(_DECL_RE.search(_ln)) or _ln.lstrip().startswith('|')
                if not _claim:
                    _rest = _FULL_REF_RE.sub('', _ln)
                    _claim = bool(_FULL_REF_RE.search(_ln)) and not re.sub(
                        r'[\s|*>\-.,;:()\[\]]', '', _rest)
                if _claim:
                    for m in _FULL_REF_RE.finditer(_ln):
                        issues.add(int(m.group(1)))
        else:
            for m in re.finditer(r'leshchenko1979/opencrabs#(?:issues/)?(\d+)', body):
                issues.add(int(m.group(1)))
            for m in re.finditer(r'leshchenko1979/opencrabs/issues/(\d+)', body):
                issues.add(int(m.group(1)))
        for m in re.finditer(r'(?:fix|feat|up|harvest)[/-](\d+)', head):
            issues.add(int(m.group(1)))
        for m in re.finditer(r'/(\d+)-', head):
            issues.add(int(m.group(1)))
        # #415: a title's trailing `(#N)` is PR-NUMBER space (GitHub appends the
        # PR number to a squashed subject), so it must never key the fork-issue
        # map. The old arm was guarded by the bare string `leshchenko1979`
        # appearing anywhere in the body or head -- a heuristic, not a
        # reference -- so an upstream PR titled `... (#199)` mapped into fork
        # issue 199 and made `check 199` refuse a unit that has no PR at all.
        # The fork-qualified arm below is the only title route in; the two head
        # arms are fork space by the branch-namespace law.
        for m in re.finditer(r'leshchenko1979/opencrabs#(\d+)', title):
            issues.add(int(m.group(1)))
        
        entry = {
            'pr': num,
            'state': state,
            'title': title,
            'head': head,
            'merged_at': merged_at,
            # #416: the cited PR's own changed files, the F of the identity leg
            # `F ∩ issue-surface`. Absent from a fixture (or from an older mock)
            # this stays empty and the leg FAILS OPEN -- it can only ever REMOVE
            # a refusal, never invent one.
            'files': p.get('files') or [],
            'issues': sorted(list(issues))
        }
        pr_entries.append(entry)
        
        for iss in issues:
            cur = issue_map.get(iss)
            if not cur:
                issue_map[iss] = entry
            elif state == 'MERGED':
                issue_map[iss] = entry
            elif state == 'OPEN' and cur['state'] == 'CLOSED':
                issue_map[iss] = entry

    return issue_map, pr_entries


def get_affected_files_for_commits(commits_list, repo_path):
    files = set()
    for c in commits_list:
        if isinstance(c, dict):
            if 'files' in c and isinstance(c['files'], list):
                for f in c['files']:
                    if f.strip(): files.add(f.strip())
                continue
            sha = c.get('sha', '')
        else:
            sha = str(c)
        if sha and os.path.isdir(repo_path):
            res = subprocess.run(['git', '-C', repo_path, 'diff-tree', '--no-commit-id', '--name-only', '-r', sha], capture_output=True, text=True)
            if res.returncode == 0 and res.stdout.strip():
                for f in res.stdout.strip().split('\n'):
                    if f.strip(): files.add(f.strip())
    return sorted(list(files))

def get_affected_file_actions_for_commits(commits_list, repo_path):
    file_actions = {}
    for c in commits_list:
        sha = c.get('sha', '') if isinstance(c, dict) else str(c)
        if sha and os.path.isdir(repo_path):
            res = subprocess.run(['git', '-C', repo_path, 'diff-tree', '--no-commit-id', '--name-status', '-r', sha], capture_output=True, text=True)
            if res.returncode == 0 and res.stdout.strip():
                for line in res.stdout.strip().split('\n'):
                    if not line.strip(): continue
                    parts = line.split('\t')
                    action = parts[0][0] if parts[0] else 'M'
                    f_path = parts[-1].strip()
                    if f_path:
                        file_actions.setdefault(f_path, set()).add(action)
    return file_actions

def check_upstream_file_existence(path, base_ref, repo_path):
    res = subprocess.run(['git', '-C', repo_path, 'cat-file', '-e', f'{base_ref}:{path}'], capture_output=True, text=True)
    return res.returncode == 0

def ref_exists(base_ref, repo_path):
    # Gate-4 RUNNABILITY, not a verdict. The upstream comparison is only
    # meaningful against a resolvable base ref in a real git repo; the offline
    # selftest drives the engine against a plain temp dir with synthetic commit
    # dicts, where every git call fails and "no subject derived" would be a
    # FALSE refusal (#365 — caught by the selftest itself on the unharvested
    # case). Absent a base ref the gate is not exercisable, so it is skipped
    # exactly as the file test skipped it before; a real repo always has the ref.
    if not repo_path or not os.path.isdir(repo_path):
        return False
    return subprocess.run(['git', '-C', repo_path, 'rev-parse', '--verify', '--quiet', base_ref],
                          capture_output=True).returncode == 0

def resolve_upstream_refspec(repo_path, refspec, branch):
    """Does a clearance's named UPSTREAM OBJECT resolve at `branch`? (#49)

    Returns `(status, detail)`:
      `resolved`    -- the path exists at `branch` and, when a line range was
                       named, the range is inside the file's length
      `absent`      -- the path does not exist at `branch`
      `range-stale` -- the path exists but the named range runs past EOF
      `unparseable` -- the refspec is not `<path>[:<line>[-<end>]]`
      `unreadable`  -- git itself could not answer (no repo, missing ref)

    This is the whole point of the class: a flag would SUPPRESS the refusal leg,
    while a named object that must RESOLVE turns the lane's assertion into
    something a reviewer re-checks and the tool re-tests on every run. It mirrors
    `--root`'s resolution requirement (upstream-merge-runbook.md), and it never
    builds: `git cat-file` reads a blob, so the census stays build-free.
    """
    parsed = oc_claims.parse_upstream_refspec(refspec)
    if parsed is None:
        return ('unparseable', 'refspec %r is not <path>[:<line>[-<end>]]' % (refspec,))
    path, start, end = parsed
    if not repo_path or not os.path.isdir(repo_path):
        return ('unreadable', 'no checkout at %s' % (repo_path or 'the repo path'))
    if not branch or not ref_exists(branch, repo_path):
        return ('unreadable', 'upstream ref %s does not resolve' % (branch or '(unset)'))
    spec = '%s:%s' % (branch, path)
    if subprocess.run(['git', '-C', repo_path, 'cat-file', '-e', spec],
                      capture_output=True).returncode != 0:
        return ('absent', '%s does not exist at %s' % (path, branch))
    if start is None:
        return ('resolved', '%s resolves at %s' % (path, branch))
    r = subprocess.run(['git', '-C', repo_path, 'show', spec],
                       capture_output=True, text=True)
    if r.returncode != 0:
        return ('unreadable', 'git could not read %s' % spec)
    n_lines = len((r.stdout or '').splitlines())
    if end > n_lines:
        return ('range-stale', '%s has %d line(s) at %s, so %d-%d no longer exists'
                % (path, n_lines, branch, start, end))
    return ('resolved', '%s:%d-%d resolves at %s (%d lines)'
            % (path, start, end, branch, n_lines))

def commits_present(commits_list, repo_path):
    # The fix's own commits must be IN the repo for its diff to be derivable.
    # Synthetic/mocked commit dicts (selftest) name shas that do not exist, so
    # nothing is derivable and the subject test cannot speak — skip, don't refuse.
    for c in commits_list or []:
        sha = c.get('sha', '') if isinstance(c, dict) else str(c)
        if not sha or not repo_path:
            continue
        if subprocess.run(['git', '-C', repo_path, 'cat-file', '-e', sha + '^{commit}'],
                          capture_output=True).returncode == 0:
            return True
    return False

def check_fork_path_provenance(path, repo_path):
    range_arg = 'adolfousier/main..origin/main'
    rc_rev = subprocess.run(['git', '-C', repo_path, 'rev-parse', '--verify', 'origin/main'], capture_output=True).returncode
    if rc_rev != 0:
        range_arg = 'adolfousier/main..HEAD'
    res = subprocess.run([
        'git', '-C', repo_path, 'log', '--diff-filter=A',
        '--format=%H%x09%s%x09%(trailers:key=Issue-Ref,valueonly)',
        '-1', range_arg, '--', path
    ], capture_output=True, text=True)
    if res.returncode == 0 and res.stdout.strip():
        parts = res.stdout.strip().split('\t')
        intro_sha = parts[0]
        intro_subj = parts[1] if len(parts) > 1 else ''
        intro_tr = parts[2] if len(parts) > 2 else ''
        # #369: canonical trailer parse (fork space only) with the
        # explicit-`#N` subject fallback — never a bare digit run.
        _refs = oc_claims.commit_issue_refs(intro_tr, intro_subj)
        intro_iss = _refs[0] if _refs else None
        return intro_sha, intro_iss, intro_subj
    return None, None, None

# --- #365: SUBJECT derivation (symbol-level gate-4 predicate) ----------------
# Gate 4 historically decided on the FILE test: any touched path absent from
# `adolfousier/main` -> UPSTREAM_VOID. The codified law (HQ ruling 2026-09-18,
# v0.4.201, triage.md "Closure predicate for fork-only base-fault fixes") makes
# the operative question the fix's SUBJECT, and names the file test as the wrong
# one. The derivation below reads the subject out of the fix's OWN diff, so it
# needs no declared metadata and cannot be gamed by naming an unrelated symbol.
#
# The derivation is heuristic and its limits are MEASURED, not assumed. On the
# #341 fix (commits 6a83afd4e + 1ddf5f7d1): 25 hunks at -U0, 12 resolved from
# the hunk header, 12 by backward-scan, 1 unresolved (a module-level `use`).
# Two known hazards, both tolerated because the gate's job is to stop
# UNHARVESTABLE units, never to certify that a diff ports cleanly:
#   * a hunk header may name a NEARBY item rather than the edited one (git
#     headed a CONFIG_TYPO_WARNINGS doc-comment hunk `FIRST_LOAD_STATUS`);
#   * a bare `impl` header forces a backward scan that can land on a
#     function-local `static` (a naive scan returned `CHECKED`), so the scan
#     prefers the nearest `fn` and falls back to a static name only if none.
#   * a hunk header may name a CONTAINER (struct/enum/trait/union/mod/impl)
#     rather than a `fn` (#7). The header test and the backward scan must
#     recognise those kinds too, or a hunk inside an upstream-present struct is
#     attributed to the nearest preceding `fn` -- which can be an unrelated
#     fork-only helper far above -- and reads as a false "fork-only symbol".
#     Measured (#674): a doc-comment hunk inside `struct StreamingState`
#     (present upstream) was attributed to `clean_tool_entry` (0 upstream).
# Anything unresolved falls through to the declared-subject path (fail-closed).

# #10: the OLD-side start (`-N`) AND the NEW-side start (`+N`) are both captured.
# The old side indexes the pre-image (the backward enclosing-symbol scan); the
# new side indexes the POST-image, which is the only file a FORWARD resolution
# can read -- the item a doc comment documents sits BELOW it, and in the
# pre-image that line is the hunk's own rewritten comment.
_HUNK_RE = re.compile(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@(.*)$')
_FN_DECL_RE = re.compile(r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:const\s+)?(?:async\s+)?(?:unsafe\s+)?fn\s+([A-Za-z_][A-Za-z0-9_]*)')
_STATIC_DECL_RE = re.compile(r'^\s*(?:pub(?:\([^)]*\))?\s+)?static\s+([A-Za-z_][A-Za-z0-9_]*)')
# #7: CONTAINER declarations a hunk may sit inside. `impl` is deliberately NOT
# listed here -- _ADDED_IMPL_RE (defined below, alongside the #633 added-decl
# scan) already matches `impl <Type>`, and reusing it keeps one spelling of
# "the type an impl introduces". Python resolves that global at CALL time, so
# the later definition is in scope by the time this is used.
_CONTAINER_DECL_RE = re.compile(
    r'^\s*(?:pub(?:\s*\([^)]*\))?\s+)?(?:unsafe\s+)?'
    r'(?:struct|enum|trait|union|mod)\s+([A-Za-z_][A-Za-z0-9_]*)')

def _show_at_rev(sha, path, repo_path, rev=None):
    spec = ('%s:%s' % (rev, path)) if rev else ('%s^:%s' % (sha, path))
    res = subprocess.run(['git', '-C', repo_path, 'show', spec], capture_output=True, text=True)
    return res.stdout if res.returncode == 0 else ''

def _nearest_enclosing_symbol(lines, start_idx):
    # #7: recognise CONTAINER declarations (struct/enum/trait/union/mod/impl)
    # as well as `fn`. A hunk whose header names a container must resolve to
    # that container, never to the nearest preceding `fn` -- which may be an
    # unrelated fork-only helper far above the edit. The `static` fallback is
    # unchanged: it is tried only when NO named declaration encloses the line,
    # preserving the documented preference for the nearest `fn` over a
    # function-local `static`.
    fallback_static = None
    for i in range(min(start_idx, len(lines) - 1), -1, -1):
        line = lines[i]
        for _rx in (_FN_DECL_RE, _CONTAINER_DECL_RE, _ADDED_IMPL_RE):
            m = _rx.match(line)
            if m:
                return m.group(1)
        s = _STATIC_DECL_RE.match(line)
        if s and fallback_static is None:
            fallback_static = s.group(1)
    return fallback_static

def _hunk_is_doc_only(body_lines):
    # #10: True when EVERY changed line in the hunk (`+` or `-`) is a Rust DOC
    # COMMENT -- `///`, `//!`, or a line inside a `/** ... */` / `/*! ... */`
    # block. Context lines (` `) are ignored; a hunk with no changed line at all
    # is NOT doc-only (it carries no evidence either way).
    #
    # DOC-COMMENT-ONLY on purpose, never `#[...]` attributes: an attribute line
    # inside a fn body is already attributed CORRECTLY by git's hunk header to
    # its enclosing item (measured on a `#[allow(unused)]` probe), so
    # forward-resolving one would invent a new false class rather than fix one.
    changed = False
    in_block = False
    for raw in body_lines:
        if not raw or raw[0] not in '+-':
            continue
        changed = True
        text = raw[1:].strip()
        if in_block:
            if '*/' in text:
                in_block = False
            continue
        if text.startswith('///') or text.startswith('//!'):
            continue
        if text.startswith('/**') or text.startswith('/*!'):
            if '*/' not in text:
                in_block = True
            continue
        return False
    return changed

def _forward_decl_symbol(new_lines, start_idx):
    # #10: the first DECLARATION at or below `start_idx`, skipping blank lines,
    # doc comments and attributes. Used ONLY for a doc-comment-only hunk, whose
    # real owner is the item the comment documents. Fail-closed: the first
    # non-skippable line that is NOT a declaration returns None, so the caller
    # falls back to the header/backward path rather than guessing.
    i = max(start_idx, 0)
    n = len(new_lines)
    while i < n:
        line = new_lines[i]
        st = line.strip()
        if not st or st.startswith('///') or st.startswith('//!') or st.startswith('#['):
            i += 1
            continue
        if st.startswith('/**') or st.startswith('/*!'):
            if '*/' in st:
                i += 1
                continue
            i += 1
            while i < n and '*/' not in new_lines[i]:
                i += 1
            i += 1
            continue
        for _rx in (_FN_DECL_RE, _CONTAINER_DECL_RE, _ADDED_IMPL_RE):
            m = _rx.match(line)
            if m:
                return m.group(1)
        return None
    return None

def derive_symbols(commits_list, repo_path):
    # Symbols touched by the fix, read from the fix's own diff.
    # Takes the same commits_list shape as get_affected_files_for_commits (the
    # sibling helper in this file) rather than a raw range string: the callers
    # hold matching_commits already, and re-deriving a range would duplicate the
    # #323 target-resolution logic that built it.
    pairs = []
    stats = {'hunks': 0, 'header': 0, 'backscan': 0, 'docfwd': 0, 'unresolved': 0}
    for c in commits_list:
        sha = c.get('sha', '') if isinstance(c, dict) else str(c)
        if not sha or not os.path.isdir(repo_path):
            continue
        res = subprocess.run(['git', '-C', repo_path, 'show', '--format=', '--unified=0', sha],
                             capture_output=True, text=True)
        if res.returncode != 0 or not res.stdout:
            continue
        cur_file = None
        old_lines = None
        new_lines = None
        dlines = res.stdout.split('\n')
        di = 0
        while di < len(dlines):
            line = dlines[di]
            if line.startswith('+++ b/'):
                cur_file = line[6:].strip()
                old_lines = None
                new_lines = None
                di += 1
                continue
            if not line.startswith('@@'):
                di += 1
                continue
            m = _HUNK_RE.match(line)
            if not m:
                di += 1
                continue
            stats['hunks'] += 1
            # The hunk BODY -- everything up to the next hunk or file header.
            # The pre-#10 loop read only the `@@` line, so it could not tell WHAT
            # was changed, which is the whole question #10 turns on.
            dj = di + 1
            body = []
            while dj < len(dlines) and not dlines[dj].startswith(('@@', '+++ b/', 'diff --git ')):
                body.append(dlines[dj])
                dj += 1
            di = dj
            # #10: a hunk that rewrites ONLY doc comments documents the item
            # BELOW it, but git's hunk header names the PRECEDING item (its
            # context runs backward). Resolve such a hunk FORWARD, in the
            # POST-commit file, to the declaration the comment documents --
            # otherwise a doc rewrite above an upstream-present fn is attributed
            # to the fork-only fn above it and reads as a false "dropped at
            # packaging" advisory (#674). Fail-closed: no following declaration
            # found -> fall through to the header/backward path.
            if cur_file and _hunk_is_doc_only(body):
                if new_lines is None:
                    new_lines = _show_at_rev(None, cur_file, repo_path, rev=sha).split('\n')
                fsym = _forward_decl_symbol(new_lines, int(m.group(2)) - 1)
                if fsym:
                    stats['docfwd'] += 1
                    pairs.append((cur_file, fsym))
                    continue
            # #7: the header may name a container (struct/enum/trait/impl/mod),
            # not only a `fn`. Testing only for `fn` sent such a hunk to the
            # backward scan, which could land on an unrelated fork-only fn.
            hdr = m.group(3).strip()
            fm = None
            for _rx in (_FN_DECL_RE, _CONTAINER_DECL_RE, _ADDED_IMPL_RE):
                fm = _rx.search(hdr)
                if fm:
                    break
            if fm:
                stats['header'] += 1
                pairs.append((cur_file, fm.group(1)))
                continue
            if old_lines is None and cur_file:
                old_lines = _show_at_rev(sha, cur_file, repo_path).split('\n')
            sym = _nearest_enclosing_symbol(old_lines or [], int(m.group(1)) - 1)
            if sym:
                stats['backscan'] += 1
            else:
                stats['unresolved'] += 1
            pairs.append((cur_file, sym))
    return pairs, stats

# #633: the `+`-side DECLARATION a diff introduces -- the parent's OWN surface.
# One declaration per added line; a line that declares nothing is not a hit.
_ADDED_DECL_RE = re.compile(
    r'^\s*(?:pub(?:\s*\([^)]*\))?\s+)?(?:default\s+)?(?:const\s+)?(?:async\s+)?'
    r'(?:unsafe\s+)?(?:extern\s+"[^"]*"\s+)?'
    r'(?:fn|static|struct|enum|trait|union|type|mod|const)\s+([A-Za-z_][A-Za-z0-9_]*)')
_ADDED_IMPL_RE = re.compile(r'^\s*(?:unsafe\s+)?impl\b[^A-Za-z_]*([A-Za-z_][A-Za-z0-9_]*)')

def derive_added_declarations(commits_list, repo_path):
    # #633: the symbols a parent ADDED, read from the `+` side of its own diff.
    #
    # `derive_symbols` answers a DIFFERENT question -- the nearest ENCLOSING fn
    # of each hunk -- so a parent whose work sits inside a shared container
    # (`AgentService`, `BrainLoader`, `main`) resolves every symbol against
    # upstream boilerplate and reads "already harvested" while its own feature
    # is entirely absent upstream. #295 is the measured instance: the derived
    # symbols were AgentService / BrainLoader / main (all present upstream)
    # while TELEGRAM_CHANNEL_CAPABILITIES_BODY and
    # inject_telegram_channel_capabilities were absent -- and the tool's OWN
    # `check 295` refused the same unit, so the predicate contradicted the
    # target check.
    #
    # A declaration introduced on the `+` side IS the parent's own surface, so
    # testing presence for THOSE is what separates "the parent's work landed"
    # from "the file still exists".
    #
    # Returns (file, name) pairs in first-seen order, de-duplicated; [] when the
    # parent introduced no declaration at all -- which the caller reads as
    # inconclusive and answers with the enclosing-symbol derivation.
    #
    # #6: `_ADDED_IMPL_RE` is deliberately NOT consulted HERE. An `impl` block
    # declares no symbol of its own -- its MEMBERS are the surface, and
    # `_ADDED_DECL_RE` reads each of them off the same `+` side. Reading the
    # target instead let a fork-only `impl RateLimiterConfig` match upstream's
    # `struct RateLimiterConfig` by NAME; `_decl_header_for_symbol` then returned
    # the first declaration of that name (the struct) and the normalised headers
    # compared equal, so premise (a) read the fork's work as already-arrived.
    # `_decl_names_in` keeps the impl match on purpose: it answers a different
    # question ("which names does this body treat as its own").
    pairs = []
    seen = set()
    for c in commits_list:
        sha = c.get('sha', '') if isinstance(c, dict) else str(c)
        if not sha or not os.path.isdir(repo_path):
            continue
        res = subprocess.run(['git', '-C', repo_path, 'show', '--format=', '--unified=0', sha],
                             capture_output=True, text=True)
        if res.returncode != 0 or not res.stdout:
            continue
        cur_file = None
        for line in res.stdout.split('\n'):
            if line.startswith('+++ b/'):
                cur_file = line[6:].strip()
                continue
            if not cur_file or line.startswith('+++') or not line.startswith('+'):
                continue
            # #6: an `impl` line is deliberately NOT read as an added
            # declaration. Its capture is a TYPE name, and a type of that name
            # may already exist upstream under a DIFFERENT kind -- a unit adding
            # `impl RateLimiterConfig` matched upstream's `struct
            # RateLimiterConfig` by name, `_decl_header_for_symbol` returned the
            # FIRST declaration of that name (the struct) and the normalised
            # comparison read equal, so premise (a) called a fork-only impl
            # CHANGED. An impl introduces no symbol of its own: its MEMBERS do,
            # and `_ADDED_DECL_RE` reads each of them off the same `+` side, so
            # the surface is not lost. Trait impls are worse still --
            # `impl Display for Foo` captures the TRAIT, never the type.
            m = _ADDED_DECL_RE.match(line[1:])
            if not m:
                continue
            key = (cur_file, m.group(1))
            if key not in seen:
                seen.add(key)
                pairs.append(key)
    return pairs

def subject_present_upstream(pairs, repo_path, base_ref='adolfousier/main'):
    # FILE-SCOPED subject test: a symbol counts only when it resolves in the
    # UPSTREAM copy of the SAME file. A global `git grep -c S <base_ref> -- src/`
    # is satisfied by generic names (initialize, create_job, update_job and the
    # function-local CHECKED all match upstream trivially), so a fix whose real
    # subject is fork-only could ride one of them into eligibility. Scoping to
    # the same file removes every cross-file match; a generic name that also
    # exists in the same upstream file remains the residual risk, which is why
    # the orphan paths are still reported as ADVISORY for the harvester to read.
    cache = {}
    present, absent = [], []
    for f_path, sym in pairs:
        if not sym or not f_path:
            continue
        if f_path not in cache:
            res = subprocess.run(['git', '-C', repo_path, 'show', '%s:%s' % (base_ref, f_path)],
                                 capture_output=True, text=True)
            cache[f_path] = res.stdout if res.returncode == 0 else None
        body = cache[f_path]
        if body is not None and re.search(r'(?<![A-Za-z0-9_])' + re.escape(sym) + r'(?![A-Za-z0-9_])', body):
            present.append((f_path, sym))
        else:
            absent.append((f_path, sym))
    return present, absent

def _decl_header_for_symbol(body, sym):
    # #758: the DECLARATION HEADER of `sym` inside `body`, normalised so two
    # spellings of the SAME declaration compare equal. The header runs from the
    # declaration's own line(s) to the first `{` or `;`; comments are stripped
    # and whitespace collapsed (including the spaces around punctuation), which
    # makes the comparison LINE-COUNT AGNOSTIC on purpose -- the fork spreads
    # `pace_rich`'s signature over five lines where upstream keeps one, and a
    # formatter's line breaks are not a divergence.
    if not body or not sym:
        return None
    name_re = re.compile(r'(?<![A-Za-z0-9_])' + re.escape(sym) + r'(?![A-Za-z0-9_])')
    kw_re = re.compile(r'\b(?:fn|static|const|struct|enum|trait|impl|type|mod|union)\b')
    lines = body.split('\n')
    for i, line in enumerate(lines):
        stripped = line.strip()
        if stripped.startswith('//') or stripped.startswith('*') or stripped.startswith('/*'):
            continue
        if not name_re.search(line) or not kw_re.search(line):
            continue
        acc = []
        for j in range(i, min(i + 16, len(lines))):
            part = lines[j]
            if '//' in part:
                part = part[:part.index('//')]
            acc.append(part)
            joined_probe = ' '.join(acc)
            if '{' in joined_probe or ';' in joined_probe:
                break
        joined = ' '.join(acc)
        joined = re.sub(r'/\*.*?\*/', ' ', joined)
        for stop in ('{', ';'):
            if stop in joined:
                joined = joined[:joined.index(stop)]
        joined = re.sub(r'\s+', ' ', joined).strip()
        joined = re.sub(r'\s*([(),:])\s*', r'\1', joined)
        # A trailing comma before the close paren is a rustfmt artifact of a
        # MULTI-LINE signature, not a divergence: the fork spreads a long
        # signature over lines and rustfmt adds one, while upstream's one-line
        # form has none. Without this, every reformatted-but-unchanged
        # signature would raise a spurious NOTE.
        joined = re.sub(r',\)', ')', joined)
        return joined
    return None

def symbol_header_diverged(f_path, sym, repo_path, base_ref, cache):
    # #758: NAME presence is not DEFINITION presence. `subject_present_upstream`
    # asks only whether `sym`'s NAME occurs in upstream's copy of the same file,
    # so a symbol whose fork definition has ALREADY DIVERGED reads PRESENT, its
    # hunk is never flagged, and the port cannot resolve. #757 is the live
    # instance: upstream declares `pace_rich(chat, thread_id)` while the fork
    # declares `pace_rich(chat, thread_id, class) -> RichAdmission`, so
    # `git apply --check` of the unit patch onto the upstream tip failed on BOTH
    # files while `check 757` still printed ELIGIBLE.
    #
    # Compares the normalised DECLARATION HEADER of `sym` between upstream and
    # the FORK TIP (`origin/main`, the definition the unit actually carries).
    # Returns (fork_header, upstream_header) on a POSITIVE, readable mismatch;
    # None when they agree, when the symbol is not declared on either side, or
    # when either body cannot be read -- fail-closed on missing evidence, the
    # same shape as `ref_exists` / `commits_present`. A BODY-ONLY upstream
    # change (identical signature) is NOT caught: this converts a silent false
    # green into a disclosed NOTE, it does not become a compiler.
    def _body(rev):
        key = (rev, f_path)
        if key not in cache:
            cache[key] = _show_at_rev(None, f_path, repo_path, rev=rev)
        return cache[key]
    upstream_body = _body(base_ref)
    fork_body = _body('origin/main')
    if not upstream_body or not fork_body:
        return None
    upstream_hdr = _decl_header_for_symbol(upstream_body, sym)
    fork_hdr = _decl_header_for_symbol(fork_body, sym)
    if upstream_hdr is None or fork_hdr is None or upstream_hdr == fork_hdr:
        return None
    return fork_hdr, upstream_hdr

def _divergence_pair(fork_hdr, upstream_hdr, ctx=28, tail=96):
    # #765: rendering each header as a FIXED-LENGTH PREFIX makes a divergence
    # whose first differing byte lies past that offset print as two IDENTICAL
    # strings -- the NOTE then reads as a tool artifact rather than a signal, and
    # the disclosure is lost exactly where signatures are longest (many-parameter
    # builders). Measured on `src/db/repository/tool_execution.rs :: record`:
    # fork 193 chars vs upstream 171, first difference at char 157 -- past a
    # 140-char prefix, so both sides printed identically.
    #
    # Show the DIFFERING REGION instead: a short shared context, then each side
    # from the first differing byte. DISPLAY ONLY -- the comparison in
    # `symbol_header_diverged` reads the full headers and is unchanged.
    i, n = 0, min(len(fork_hdr), len(upstream_hdr))
    while i < n and fork_hdr[i] == upstream_hdr[i]:
        i += 1
    head = ('...' if i > ctx else '') + fork_hdr[max(0, i - ctx):i]
    return i, head, fork_hdr[i:i + tail], upstream_hdr[i:i + tail]

# #761 step 2b: tokens that can NEVER constitute a fork-only DEPENDENCY -- Rust
# keywords, primitive/derivable type names, and the ubiquitous prelude/std
# surface. Skipped before the declaration lookup so a hunk's incidental
# vocabulary (`u8`, `Vec`, `clone`) is not read as a dependency. Deliberately
# generous: a miss here only costs a refusal the DECLARATION test below would
# have rejected anyway, because membership in the fork's declared names is the
# real predicate.
_NON_DECL_TOKENS = frozenset((
    'as', 'async', 'await', 'break', 'const', 'continue', 'crate', 'dyn', 'else', 'enum',
    'extern', 'false', 'fn', 'for', 'if', 'impl', 'in', 'let', 'loop', 'match', 'mod', 'move',
    'mut', 'pub', 'ref', 'return', 'self', 'Self', 'static', 'struct', 'super', 'trait',
    'true', 'type', 'unsafe', 'use', 'where', 'while', 'union', 'default', 'box', 'macro',
    'try', 'yield', 'abstract', 'become', 'do', 'final', 'override', 'typeof', 'unsized',
    'virtual', 'u8', 'u16', 'u32', 'u64', 'u128', 'usize', 'i8', 'i16', 'i32', 'i64', 'i128',
    'isize', 'f32', 'f64', 'bool', 'char', 'str', 'String', 'Vec', 'Option', 'Result', 'Some',
    'None', 'Ok', 'Err', 'Box', 'Arc', 'Rc', 'HashMap', 'HashSet', 'BTreeMap', 'fmt', 'Debug',
    'Clone', 'Display', 'Iterator', 'Into', 'From', 'Default', 'PartialEq', 'Eq', 'Ord',
    'PartialOrd', 'to_string', 'to_owned', 'to_vec', 'new', 'iter', 'into_iter', 'len', 'push',
    'unwrap', 'unwrap_or', 'unwrap_or_else', 'expect', 'map', 'map_err', 'filter', 'collect',
    'is_empty', 'as_str', 'as_ref', 'clone', 'write', 'writeln', 'format', 'print', 'println',
    'eprintln', 'panic', 'vec', 'assert', 'assert_eq', 'assert_ne', 'derive', 'cfg', 'test',
    'allow', 'warn', 'deny', 'inline', 'main',
))

_IDENT_RE = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')

# #764: the declaration-dependency test must read CODE, not prose. Its added
# lines carry `//!` / `///` doc comments and string literals, and every
# identifier-shaped token in them scored as a REFERENCE -- so `check 763` was
# REFUSED because three symbols occur inside a `//!` module-doc block
# (`heal_project_repo_remote`, `heal_session_seen_skills_loaded_mtime`,
# `reconcile_before_migrations`), none of which the unit calls.
#
# Deliberately a SCANNER, not a parser, and deliberately FAIL-OPEN: text it
# cannot classify is KEPT. A kept token must still pass the declaration
# predicate to matter, so keeping too much costs a false positive that
# predicate then rejects, while STRIPPING too much costs a MISSED dependency --
# a false green on portability, the one direction this test exists to prevent.
# Strings are consumed BEFORE comment detection: a `//` inside a string literal
# (`"https://..."`) would otherwise truncate the line and drop whatever real
# code followed it.
_RAW_STR_RE = re.compile(r'(?<![A-Za-z0-9_])(?:b?r)(#*)"')

def _end_of_quoted(text, i):
    # text[i] == '"' -> index PAST the closing quote (len when unterminated).
    j, n = i + 1, len(text)
    while j < n:
        if text[j] == '\\':
            j += 2
            continue
        if text[j] == '"':
            return j + 1
        j += 1
    return n

def _end_of_char(text, i):
    # text[i] == "'" -> index PAST a CHAR LITERAL, or None when this is a
    # LIFETIME (`'a`) or anything else we must KEEP. The distinction matters:
    # eating a lifetime's identifier would drop a real reference.
    n = len(text)
    j = i + 1
    if j >= n:
        return None
    if text[j] == '\\':
        k = j + 2
        while k < n:
            if text[k] == "'":
                return k + 1
            k += 1
        return None
    if j + 1 < n and text[j + 1] == "'":
        return j + 2
    return None

def _strip_rust_noncode(text):
    out = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c == '/' and text.startswith('//', i):
            j = text.find('\n', i)
            if j < 0:
                break
            i = j
            continue
        if c == '/' and text.startswith('/*', i):
            j = text.find('*/', i + 2)
            if j < 0:
                break
            i = j + 2
            out.append(' ')
            continue
        m = _RAW_STR_RE.match(text, i)
        if m:
            close = '"' + m.group(1)
            j = text.find(close, m.end())
            if j < 0:
                break
            i = j + len(close)
            out.append(' ')
            continue
        if c == '"':
            i = _end_of_quoted(text, i)
            out.append(' ')
            continue
        if c == "'":
            k = _end_of_char(text, i)
            if k is not None:
                i = k
                out.append(' ')
                continue
        out.append(c)
        i += 1
    return ''.join(out)

def _decl_names_in(body):
    # The names a body DECLARES. `_ADDED_DECL_RE` is shared with
    # `derive_added_declarations`, so both halves of the #633/#761 comparison
    # speak one language for real declarations. `_ADDED_IMPL_RE` is kept HERE
    # and dropped THERE on purpose (#6): this function asks which names the body
    # treats as its own -- for an impl the target IS such a name, and
    # subtracting it is the conservative choice -- while the other asks which
    # declarations the parent ADDED, where an impl target is a mis-capture.
    # Parameters and locals are deliberately NOT declarations: a renamed
    # parameter is a divergence, not a fork-only surface.
    names = set()
    for line in body.split('\n'):
        m = _ADDED_DECL_RE.match(line) or _ADDED_IMPL_RE.match(line)
        if m:
            names.add(m.group(1))
    return names

def _is_test_path(f_path):
    # A hunk in a test path is DROPPED at packaging -- the per-hunk advisory's
    # own wording -- so it cannot block a port and must never drive a refusal.
    p = '/' + f_path.replace('\\', '/').lstrip('/')
    return '/tests/' in p or p.startswith('/tests/') or '/test_' in p or p.endswith('_test.rs')

def fork_only_surface_references(commits_list, repo_path, base_ref='adolfousier/main'):
    # #761 step 2b (#758): the DECLARATION-LEVEL dependency test -- "does the
    # surface the fix repairs exist upstream?", not "does the symbol's NAME
    # occur upstream?".
    #
    # #758's measured case is #757: its source hunk sits inside `pace_rich`,
    # which upstream carries BY NAME under a diverged signature, so the by-name
    # advisory saw nothing -- while the hunk's body references
    # `spacing_floor_ms` / `spacing_wait` / `spacing_ok` / `RichAdmission`, all
    # introduced by the landed-but-unharvested #676 and carrying 0 occurrences
    # upstream. `git apply --check` of the unit patch onto the upstream tip
    # failed on BOTH files, yet `check 757` printed ELIGIBLE. That is a false
    # green on PORTABILITY: a lane branches and ports, then eats a RED build.
    #
    # The test is declaration-level and file-scoped, so it costs a pair of blob
    # reads per touched file and needs NO build -- the universal case stays the
    # CI gate's job, exactly as this file's own comment says.
    #
    # SCOPE IS THE UNIT, NOT THE COMMIT. A unit is many commits, and a
    # declaration one of them ADDS is available to all the others: the first cut
    # of this test computed the declared set per COMMIT, so a unit that added
    # `mod tests` in one commit and referenced it in another read as depending
    # on fork-only substance -- measured live on #150, where commit `82abe39a`
    # adds `mod tests {` and later commits reference it. The port carries the
    # whole unit, so the whole unit's additions are what a reference is measured
    # against.
    #
    # Distinct from the signature divergence NOTE (#758's own landed half): that
    # discloses a DEFINITION mismatch and must never refuse, because a fix can
    # legitimately apply to a diverged-but-compatible symbol. This refuses on
    # something else entirely -- the fix's dependency on declarations upstream
    # does not carry.
    #
    # Returns {f_path: [ident, ...]}, empty files omitted; {} when nothing is
    # derivable (fail-closed: no evidence, no refusal).
    unit_added = {}
    unit_touch_sha = {}
    for c in commits_list:
        sha = c.get('sha', '') if isinstance(c, dict) else str(c)
        if not sha or not os.path.isdir(repo_path):
            continue
        res = subprocess.run(['git', '-C', repo_path, 'show', '--format=', '--unified=0', sha],
                             capture_output=True, text=True)
        if res.returncode != 0 or not res.stdout:
            continue
        cur_file = None
        for line in res.stdout.split('\n'):
            if line.startswith('+++ b/'):
                cur_file = line[6:].strip()
                continue
            if not cur_file or line.startswith('+++') or not line.startswith('+'):
                continue
            unit_added.setdefault(cur_file, []).append(line[1:])
            unit_touch_sha[cur_file] = sha
    out = {}
    for f_path, lines in unit_added.items():
        if _is_test_path(f_path):
            continue
        # A file upstream does not carry is class 2's business (orphan path /
        # held parent), not a declaration-level dependency.
        if not check_upstream_file_existence(f_path, base_ref, repo_path):
            continue
        u_res = subprocess.run(['git', '-C', repo_path, 'show', '%s:%s' % (base_ref, f_path)],
                               capture_output=True, text=True)
        if u_res.returncode != 0:
            continue
        # The fork's declarations for this file, read at the unit's own tip so
        # the comparison is unit-state against upstream-state.
        f_res = subprocess.run(['git', '-C', repo_path, 'show', '%s:%s' % (unit_touch_sha[f_path], f_path)],
                               capture_output=True, text=True)
        if f_res.returncode != 0:
            continue
        fork_decls = _decl_names_in(f_res.stdout)
        up_decls = _decl_names_in(u_res.stdout)
        declared_here = set()
        referenced = set()
        for ln in lines:
            # #764: read CODE, never prose -- a `//!` doc mention or a string
            # literal is not a reference, so the reference scan runs on the
            # stripped line. The DECLARATION match stays on the RAW line
            # deliberately: `_ADDED_DECL_RE` is `^\s*`-anchored so a comment can
            # never match it anyway, while stripping would LOSE a real
            # declaration whose syntax carries a literal -- `extern "C" fn foo`
            # becomes `extern  fn foo` and matches nothing, which would re-list
            # `foo` as a reference to itself.
            m = _ADDED_DECL_RE.match(ln) or _ADDED_IMPL_RE.match(ln)
            if m:
                declared_here.add(m.group(1))
            referenced |= set(_IDENT_RE.findall(_strip_rust_noncode(ln)))
        # A declaration the UNIT itself introduces is not a dependency on
        # fork-only substance -- the port brings it along.
        referenced -= declared_here
        referenced -= _NON_DECL_TOKENS
        fo = sorted(i for i in referenced if i in fork_decls and i not in up_decls)
        if fo:
            out[f_path] = fo
    return out

def issue_subject_upstream(iss, repo_path, base_ref='adolfousier/main'):
    # Class-2 SUB-RULE (#365): the provenance lookup answers "which fork issue
    # introduced this path?" — never "is that issue's work upstream yet?".
    #
    # #341 is the live instance. Its one orphan path carries an introducing
    # issue (#148), and #148's subsystem IS upstream: the validator was deleted
    # there deliberately (5a1cedb2e, Issue-Ref: #148) and the replacement landed
    # upstream via PR #1497 (merged 2026-09-10). A path left behind by an
    # ALREADY-HARVESTED parent is not a held child. Refusing it as
    # HELD_PARENT_UNHARVESTED blocks a standalone fix outright AND owes an
    # --add-blocked-by link to a parent that has already landed — the link the
    # issue-linking law would then demand for no reason.
    #
    # Reuses the fix's own derivation on the introducing issue's commits, so
    # both classes share ONE definition of "subject present" (DRY): the
    # mechanism that decides the fix's own subject decides the parent's.
    #
    # True = parent harvested (fall through to the class-3 subject test)
    # False = parent still fork-only (refuse HELD_PARENT_UNHARVESTED)
    # None = undeterminable, no anchored commits (callers read as unharvested:
    #        the gate never loosens on missing evidence)
    try:
        shas = oc_claims.resolve_issue_commits(repo_path, iss)
    except Exception:
        return None
    if not shas:
        return None
    # #633: ask about the declarations the parent ADDED, never the enclosing fn
    # of its hunks. A parent whose work sits inside a shared container resolves
    # every enclosing symbol against upstream boilerplate and reads "harvested"
    # while its own feature is absent upstream (#295: AgentService /
    # BrainLoader / main present upstream, TELEGRAM_CHANNEL_CAPABILITIES_BODY
    # absent).
    #
    # Only declarations in files upstream actually CARRIES are testable here. A
    # file absent upstream is class 2's business (orphan path / held parent),
    # and #341's live shape turns on exactly that: its parent #148 added a
    # validator that upstream then DELETED deliberately, so testing that added
    # declaration would flip an already-harvested parent to unharvested and
    # block a standalone fix. With no testable declaration the enclosing-symbol
    # derivation answers instead -- the pre-#633 behaviour, preserved so this
    # fix narrows the predicate without moving the shapes it already got right.
    testable = [(f, n) for f, n in derive_added_declarations(shas, repo_path)
                if check_upstream_file_existence(f, base_ref, repo_path)]
    if testable:
        present, _absent = subject_present_upstream(testable, repo_path, base_ref)
        return bool([1 for _f, sym in present if sym])
    pairs, _stats = derive_symbols(shas, repo_path)
    present, _absent = subject_present_upstream(pairs, repo_path, base_ref)
    return bool([1 for _f, sym in present if sym])

def declared_subject_from_commits(commits_list, repo_path):
    # #365 FALLBACK source: a `Subject:` trailer on the fix's OWN commits.
    #
    # git-native by construction -- the value travels with the commit, so it
    # needs no external metadata store and cannot be edited without rewriting
    # history. Read only from the commits that matched the target, so a
    # declaration can only ever describe the unit actually under test.
    #
    # Comma-separated (separator=%x2c) for the same reason Issue-Ref is: two
    # Subject: lines must not concatenate into one garbage value.
    for c in commits_list or []:
        sha = c.get('sha', '') if isinstance(c, dict) else str(c)
        if not sha or not repo_path:
            continue
        res = subprocess.run(['git', '-C', repo_path, 'log', '-1',
                              '--format=%(trailers:key=Subject,valueonly,separator=%x2c)', sha],
                             capture_output=True, text=True)
        if res.returncode == 0 and res.stdout.strip():
            return res.stdout.strip()
    return ''

def declared_subject_present(declared, repo_path, base_ref='adolfousier/main'):
    # Is the DECLARED subject present upstream? FAIL-CLOSED on everything else.
    #
    # The declared value is free text, not a derived symbol, so it is tested by a
    # literal fixed-string grep over the upstream tree rather than the
    # file-scoped symbol predicate. Every other outcome -- an empty declaration,
    # an unresolvable base ref, a grep error -- returns False: the fallback may
    # only LOOSEN a refusal when presence is positively established, never by
    # default.
    if not declared or not repo_path or not os.path.isdir(repo_path):
        return False
    if not ref_exists(base_ref, repo_path):
        return False
    res = subprocess.run(['git', '-C', repo_path, 'grep', '-q', '-F', '-e', declared, base_ref],
                         capture_output=True)
    return res.returncode == 0


# ---- clusters: the CLUSTER SURFACER -----------------------------------------
# The soak gate holds a CLUSTER while OPEN FIX-TYPE issues are linked to its
# population, so clusters have to be DERIVED. Hand-building them in a chat turn
# is what produced three different published numbers (46 -> 41 -> 35) for the
# same tree, through three separate manual errors: a commit-prefix classifier
# used where the owner said fix-type ISSUES, an OPEN/open case bug, and a
# silent head truncation. This verb removes all three by construction.

# Trap (a): the owner's unit is fix-type ISSUES, so the filter is the ISSUE
# TITLE. A commit-prefix classifier is a different population -- measured at 90
# clusters against the title filter's 41, the largest single error source.
FIX_TITLE_RE = re.compile(r'^\s*fix\b', re.I)
FEAT_SUBJECT_RE = re.compile(r'^\s*feat\b', re.I)


def get_fork_issues(fork_repo='leshchenko1979/opencrabs', mock_file=None):
    """ONE call for every fork issue: number -> {title, state}.

    Batched deliberately -- a per-issue `gh issue view` is ~110 calls for a
    cluster run. Trap (b): gh returns `state` LOWERCASE ('open'), so every
    comparison against 'OPEN' returns zero silently. Lowercasing happens here,
    once, so no caller can reintroduce it.
    """
    if mock_file and os.path.exists(mock_file):
        try:
            with open(mock_file) as f:
                loaded = json.load(f)
        except Exception:
            return None
        recs = loaded if isinstance(loaded, list) else loaded.get('issues', [])
        out = {}
        for rec in recs:
            try:
                out[int(rec['number'])] = {
                    'title': rec.get('title', ''),
                    'state': str(rec.get('state', '')).lower(),
                }
            except (KeyError, TypeError, ValueError):
                continue
        return out
    res = subprocess.run(
        ['gh', 'issue', 'list', '--repo', fork_repo, '--state', 'all',
         '--limit', '1000', '--json', 'number,title,state'],
        capture_output=True, text=True)
    if res.returncode != 0:
        return None
    try:
        recs = json.loads(res.stdout)
    except Exception:
        return None
    out = {}
    for rec in recs:
        try:
            out[int(rec['number'])] = {
                'title': rec.get('title', ''),
                'state': str(rec.get('state', '')).lower(),
            }
        except (KeyError, TypeError, ValueError):
            continue
    return out


def cluster_ahead_commits(commits):
    """Group fork-only commits by their canonical issue ref.

    Predicate is `oc_claims.commit_issue_refs` -- the SAME canonical parse
    `scan` already uses: the machine-readable Issue-Ref TRAILER first, the
    subject's explicit `#N` only as a fallback. Clustering on the subject's
    first `#NNN` alone would file a prose mention ("law: name the four #547
    commits bundled in v0.4.249") as that issue's work -- the false-credit the
    C8 gate was corrected for (#565).
    """
    clusters = {}
    unclustered = []
    for c in commits:
        refs = oc_claims.commit_issue_refs(c.get('trailer', ''), c.get('subject', ''))
        if not refs:
            unclustered.append(c)
            continue
        iss = min(refs)
        entry = clusters.setdefault(iss, {'issue': iss, 'commits': []})
        entry['commits'].append(c)
    return clusters, unclustered


def cluster_is_mixed(commits):
    """Trap (d): a fix-TITLED cluster can still carry feat(...) commits.

    Flagged, never counted as pure -- a cluster whose issue reads fix but whose
    history adds a feature is not a fix cluster, and the soak gate keys on the
    cluster's population.
    """
    return any(FEAT_SUBJECT_RE.match(c.get('subject', '') or '') for c in commits)


def cluster_files(commits, repo_path):
    return set(get_affected_files_for_commits(commits, repo_path))


def cluster_links(files_by_cluster):
    """The dependency leg, from the COMMIT/FILE graph.

    Deliberately NOT the gh blockedBy link: a live dependent (#218) passed the
    vet CLEAN with no link at all and only flipped to REJECTED after the lane
    declared it by hand. A link nobody wrote cannot be the gate's input, so the
    graph is the input and the link is at best a corroboration.
    """
    links = {}
    for iss, files in files_by_cluster.items():
        linked = set()
        for other, other_files in files_by_cluster.items():
            if other == iss:
                continue
            if filter_substantive_overlap(files & other_files):
                linked.add(other)
        links[iss] = sorted(linked)
    return links

# --- Cluster-set readiness (#607) ------------------------------------------
# The owner's rule (2026-09-26): a cluster's set is READY only when every
# member is swapped+smoked+CLOSED and the NEWEST member's swap is >24h old.
# Two graph legs feed it, and neither alone works:
#   * the FILE leg (cluster_links, 1-hop) is degenerate as a set former --
#     weakly-connected closure puts 55 of 58 open fix clusters in one knot;
#   * the GH leg is the "relationship graph" the runbook already names
#     (upstream-merge-runbook.md:294): the issue itself, its parent, its
#     sub-issues, its blocker/blocked dependencies -- DIRECT only. Transitive
#     closure of either graph collapses the delta into 3 mega-components.
# So the base unit stays the ISSUE CLUSTER and the union is of the HOLD
# VERDICTS, never of the edge sets.

_REL_CACHE = {}
# #675: the PARSED relation parts, so the blocker leg can read the DECLARED
# dependency edge alone -- the union loses which edge an issue came from.
_REL_PARTS_CACHE = {}

def get_issue_relations(issue_num, fork_repo, mock_file=None):
    """DIRECT gh relatives of an issue: parent, sub-issues, blockedBy, blocking.

    Returns a set of ints (never includes the issue itself). Returns None when
    the relations cannot be read -- absence of evidence is not "no relatives",
    and a hold predicate that treats an unreadable graph as empty would report
    a held cluster as free. The caller must disclose a None.
    """
    key = int(issue_num)
    if key in _REL_CACHE:
        return _REL_CACHE[key]
    rels = None
    if mock_file and os.path.exists(mock_file):
        try:
            with open(mock_file) as f:
                loaded = json.load(f)
            rec = loaded.get(str(key), loaded.get(key))
            # #675: `parts` must be BOUND on every path -- the list form below
            # cannot name which edge an issue came from, so its blockedBy edge is
            # genuinely UNKNOWN (None), never silently empty. Leaving it unbound
            # would be the NameError class this file has already been bitten by.
            parts = None
            if isinstance(rec, dict):
                rels = set()
                par = rec.get('parent')
                if isinstance(par, int):
                    rels.add(par)
                for k in ('subIssues', 'blockedBy', 'blocking'):
                    for n in (rec.get(k) or []):
                        if isinstance(n, int):
                            rels.add(n)
                parts = {'blockedBy': [x for x in (rec.get('blockedBy') or []) if isinstance(x, int)]}
            elif isinstance(rec, list):
                rels = {int(n) for n in rec if str(n).isdigit()}
        except Exception:
            rels = None
    else:
        res = subprocess.run(
            ['gh', 'issue', 'view', str(key), '--repo', fork_repo, '--json',
             'parent,subIssues,blockedBy,blocking'],
            capture_output=True, text=True)
        if res.returncode == 0:
            try:
                d = json.loads(res.stdout)
                rels = set()
                par = d.get('parent')
                if isinstance(par, dict) and isinstance(par.get('number'), int):
                    rels.add(par['number'])
                for k in ('subIssues', 'blockedBy', 'blocking'):
                    for n in ((d.get(k) or {}).get('nodes') or []):
                        if isinstance(n.get('number'), int):
                            rels.add(n['number'])
                parts = {'blockedBy': [x['number'] for x in ((d.get('blockedBy') or {}).get('nodes') or [])
                                       if isinstance(x.get('number'), int)]}
            except Exception:
                rels = None
        # rc != 0 -> rels stays None (unreadable, NOT empty)
    rels = None if rels is None else {n for n in rels if n != key}
    _REL_CACHE[key] = rels
    # #675: the PARSED parts, kept beside the union. `None if rels is None`
    # because an unreadable graph has no parts either -- absence of evidence.
    _REL_PARTS_CACHE[key] = None if rels is None else parts
    return rels

def get_blocked_by(issue_num, fork_repo, mock_file=None):
    """The issue's DECLARED blockedBy edges alone (#675), or None unreadable.

    Scoped to blockedBy deliberately: a blocker is a dependency the unit cannot
    be completed without, whereas a sibling in the same cluster may legitimately
    be fork-only. Returns None (never []) when the graph could not be read.
    """
    key = int(issue_num)
    get_issue_relations(key, fork_repo, mock_file)
    parts = _REL_PARTS_CACHE.get(key)
    if parts is None:
        return None
    return sorted(parts.get('blockedBy') or [])


def cluster_set(iss, fork_repo, mock_file=None):
    """The cluster's set: its own issue UNION its DIRECT gh relatives.

    Includes the issue ITSELF. The previous view subtracted it
    (`- {r['cluster']}`), which contradicted the owner's rule: readiness needs
    every member CLOSED, so an open own-issue is an unready member of its own
    set. Returns (members, relations_readable).
    """
    rels = get_issue_relations(iss, fork_repo, mock_file)
    if rels is None:
        return ({int(iss)}, False)
    return ({int(iss)} | rels, True)


def build_commits_by_issue(commits):
    """issue number -> [commit dicts], by the canonical ref parse."""
    out = {}
    for c in commits:
        for n in oc_claims.commit_issue_refs(c.get('trailer', ''), c.get('subject', '')):
            out.setdefault(int(n), []).append(c)
    return out


def set_soak_clock(member_issues, commits_by_issue, repo_path, swaps, now_ts,
                   mock_deployed_ts=None, state_dir=None):
    """The set's soak anchor: the YOUNGEST member swap (max deploy ts).

    Clock direction is deliberate and stated because the sources disagree: the
    original spec's formula read `min over members of swap_ts` (= the OLDEST
    swap) while its own prose and the owner's rule both say the anchor is the
    NEWEST member's swap. max() matches the prose and the owner's wording.

    Returns (anchor_ts, age_hours, scanned_commits, anchor_sha). anchor_ts == 0
    with age_hours None means the clock is UNRESOLVABLE -- the caller must print
    a NOTE, never read it as fresh and never as clean. anchor_sha is the commit
    the anchor came from, so the refusal can name it rather than print a blank
    anchor_commit= field.
    """
    anchor = 0
    anchor_sha = ''
    scanned = 0
    for iss in sorted(member_issues):
        # #625: a harvested member's commits are not in the fork-only delta, so
        # the clock must read the widened index too or it silently ignores the
        # very members the readiness predicate now accepts.
        _mcs, _ = member_commits(iss, commits_by_issue, repo_path)
        for c in _mcs:
            scanned += 1
            sha = c.get('sha', '')
            # The commit's OWN deployed_ts is the first source, exactly as the
            # per-unit soak legs read it. Without this the fixture/mock path is
            # invisible here and every set reads UNRESOLVABLE.
            d_ts = c.get('deployed_ts') or get_commit_deploy_ts(
                sha, repo_path, swaps, mock_deployed_ts, state_dir)
            if not d_ts and not swaps and not os.environ.get('OC_HARVEST_MOCK_DEPLOYED_TS'):
                d_ts = c.get('commit_ts', 0)
            if d_ts and d_ts > anchor:
                anchor = d_ts
                anchor_sha = sha
    if not anchor:
        return (0, None, scanned, '')
    return (anchor, (now_ts - anchor) / 3600.0, scanned, anchor_sha)



# --- module state shared between main() and the hoisted functions (#294) ---
# Both were driver locals while the engine was a script. They are module-level
# so the functions hoisted out of the driver can read them.
_MAIN_COMMITS_CACHE = {}
issue_map = None


def get_main_resident_commits(repo_path):
    """Every commit resident on origin/main, as commit dicts -- the FULL history,
    not the fork-only delta.

    #625. A HARVESTED member's commits leave the fork-only range
    (`adolfousier/main..origin/main`) because harvesting moves them into
    `adolfousier/main`. member_ready() derived `swapped_ts` only from that range,
    so once a member was harvested its anchor became unreachable and the swapped
    leg refused it PERMANENTLY -- unresolvable by any legitimate action, since
    the very act of harvesting is what broke it. Measured on #119: upstream PR
    opencrabs/opencrabs#1481 MERGED, fork merge a0f581752 an ancestor of main,
    and `git log adolfousier/main..origin/main` carries 0 commits for it while
    full history carries 5.

    The swap-journal path cannot substitute: measured at the same instant, 293
    distinct auto-swap shas exist and only 44 intersect origin/main, and #119's
    own journal sha (64bca902) is NOT on main -- it was squashed by the very
    harvest that deployed it.

    Walked once per repo and memoised, and consulted ONLY when the fork-only
    index holds nothing for the member, so the common path is unchanged. Cost
    measured: one full walk is 2455 commits.

    Keyed on the Issue-Ref TRAILER via the same oc_claims.parse the delta walk
    uses -- never `--grep`, which matches prose mentions (measured: `--grep=#119`
    returns 0e74d6bf, a commit that only names #119 in text).
    """
    mock = os.environ.get("OC_HARVEST_MOCK_MAIN_COMMITS", "")
    if mock and os.path.exists(mock):
        with open(mock) as f:
            return json.load(f)
    key = os.path.abspath(repo_path or "")
    if key in _MAIN_COMMITS_CACHE:
        return _MAIN_COMMITS_CACHE[key]
    commits = []
    if repo_path and os.path.isdir(repo_path):
        cmd = [
            "git", "-C", repo_path, "log", "origin/main",
            "--format=%H%x1f%h%x1f%s%x1f%(trailers:key=Issue-Ref,valueonly,separator=%x2c)%x1f%ct",
        ]
        try:
            res = subprocess.run(cmd, capture_output=True, text=True)
        except Exception:
            res = None
        if res is not None and res.returncode == 0:
            for line in res.stdout.strip().split("\n"):
                if not line:
                    continue
                parts = line.split("\x1f")
                if len(parts) < 5:
                    continue
                try:
                    cts = int(parts[4]) if parts[4].strip().isdigit() else 0
                except Exception:
                    cts = 0
                commits.append({
                    "sha": parts[0], "short_sha": parts[1],
                    "subject": parts[2], "trailer": parts[3].strip(),
                    "commit_ts": cts,
                })
    _MAIN_COMMITS_CACHE[key] = commits
    return commits


def member_commits(iss, commits_by_issue, repo_path):
    """A member's commits, and whether the FULL-history widening decided.

    Returns (commits, widened). `widened` is True only when the fork-only delta
    held nothing and the main-resident index supplied the commits -- so a caller
    can disclose WHICH evidence made the member ready. The two are not the same
    claim: a swap-journal anchor says the content shipped in a deployed binary;
    main residency says the content landed on main. For a harvested member the
    second is the reachable one, and a reader must be able to tell them apart.
    """
    try:
        n = int(iss)
    except Exception:
        return [], False
    cs = commits_by_issue.get(n, [])
    if cs:
        return cs, False
    idx = build_commits_by_issue(get_main_resident_commits(repo_path))
    got = idx.get(n, [])
    return (got, True) if got else ([], False)


def member_ready(iss, commits_by_issue, repo_path, swaps, st_dir,
                 mock_deployed_ts=None):
    """Is this set member READY? ready = swapped AND smoked.

    `closed` is deliberately NOT required (owner order 2026-09-26, verbatim:
    "the closed+swapped+smoked rule should exclude closed"). Under the closure
    law a standalone src/** issue closes only AFTER its own upstream PR files,
    and the PR files only through the harvest lane whose pre-flight gate IS this
    census -- so requiring `closed` made closure a precondition of the act that
    produces it. Measured at the ruling instant: HELD 58 of 58 open fix-titled,
    zero harvestable.

    BOTH halves are required and neither is redundant -- measured on the live
    set (89 members): 10 are swapped-but-unsmoked and 2 are
    smoked-but-unswapped, so neither implies the other. `swapped` is also the
    only source of the soak clock's anchor, so it cannot be dropped for that
    reason alone.

    Returns (ready: bool, why: str); `why` names the MISSING half so a refusal
    can say which condition failed rather than print a bare GH state.
    """
    swapped_ts = 0
    _cs, _widened = member_commits(iss, commits_by_issue, repo_path)
    for c in _cs:
        t = c.get('deployed_ts') or get_commit_deploy_ts(
            c.get('sha', ''), repo_path, swaps, mock_deployed_ts, st_dir)
        if not t and _widened:
            # The widened path supplies main residency, not a swap anchor: the
            # member's own commits are on origin/main, so the content landed.
            # Anchor on the newest such commit, matching the max() the delta
            # path already uses for the soak clock.
            t = c.get('commit_ts') or 0
        if t and t > swapped_ts:
            swapped_ts = t
    smoke_ts = get_issue_smoke_pass_ts(int(iss), st_dir)
    # #654: a HARVESTED member can never satisfy the smoke leg. Its fork smoke
    # row was never owed -- the harvest IS the completion -- so demanding one
    # held the whole cluster forever, and no legitimate action could clear it.
    # Measured: #119 CLOSED, upstream PR opencrabs/opencrabs#1481 MERGED, fork
    # merge a0f581752 an ancestor of main, and ZERO rows carry `issue=#119` in
    # smoke-verdicts.log (read by the structured field, not a substring -- the
    # prose form false-positives on cross-references, per #415). The harvest is
    # the acceptance evidence for such a member, and the verdict SAYS so rather
    # than dropping the member from the set, which would hide it.
    _harvest_pr = None
    try:
        _hit = issue_map.get(int(iss)) if issue_map else None
        if _hit and _hit.get('state') == 'MERGED':
            _harvest_pr = _hit.get('pr')
    except (TypeError, ValueError, NameError):
        _harvest_pr = None
    missing = []
    if not swapped_ts:
        missing.append('not swapped')
    if not smoke_ts and not _harvest_pr:
        missing.append('not smoked')
    if not missing and _harvest_pr:
        # Disclosure, not a bare verdict: the reader can see that the smoke leg
        # was satisfied by the HARVEST, not by a fork smoke row.
        return True, 'swapped+smoked(harvested:PR #%s)' % _harvest_pr
    if not missing and _widened:
        # Disclosure, not a bare verdict: the reader can see WHICH evidence made
        # this member ready, so a main-resident anchor is never mistaken for a
        # deployed-binary one.
        return True, 'swapped+smoked(main-resident)'
    return (not missing), ('+'.join(missing) if missing else 'swapped+smoked')


def cycle_note(active_claims, target_iss):
    """Name mutual substantive overlaps; older filed claim keeps precedence."""
    own = [c for c in active_claims if c.get('issue') == target_iss]
    if not own:
        return []
    notes = []
    for claim in active_claims:
        if claim.get('issue') == target_iss:
            continue
        overlap = set().union(*(set(c.get('files', [])) for c in own)).intersection(claim.get('files', []))
        overlap = filter_substantive_overlap(overlap)
        if overlap:
            older = min(own + [claim], key=lambda c: c.get('filed_ts', 0) or 0)
            notes.append('NOTE: mutual in-flight cycle #%s <-> #%s on %s; precedence: older claim #%s keeps, newer yields' % (target_iss, claim.get('issue') or '?', ', '.join(sorted(overlap)[:3]), older.get('issue') or '?'))
    return notes


def main(argv=None):
    """The engine driver — argv parse, fixture reads, subcommand dispatch.

    Returns nothing: every path exits through ``sys.exit`` exactly as the
    script did, so a caller that wants the status catches ``SystemExit``.
    """
    if argv is None:
        argv = sys.argv
    # Both are read by the hoisted functions; assigning them here rebinds the
    # module globals, which is why the declaration is required.
    global issue_map, _MAIN_COMMITS_CACHE
    _MAIN_COMMITS_CACHE = {}
    action = argv[1]
    upstream_repo = argv[2]
    repo_path = argv[3]
    registry_file = argv[4]
    target = argv[5] if len(argv) > 5 else ''
    # #365: argv[6] = a declared subject (cmd_check --subject). Empty when not given.
    declared_subject = argv[6] if len(argv) > 6 else ''
    # #630: argv[7] = the cut-base PIN (cmd_check --base). Empty = resolve the base
    # the unit would be cut from, which is `oc-wt add`'s documented default.
    base_pin = argv[7] if len(argv) > 7 else ''
    # #15: argv[8] = the ref whose CARRY of the base fault is read (cmd_check
    # --carry-ref). Empty = HEAD, which is the unit's own branch whenever `--repo`
    # names its worktree (the harvest repro path). Named explicitly when the branch
    # is not checked out.
    carry_ref = argv[8] if len(argv) > 8 else ''
    mock_prs = os.environ.get('OC_HARVEST_MOCK_PRS')
    mock_commits = os.environ.get('OC_HARVEST_MOCK_COMMITS')
    mock_ledger = os.environ.get('OC_HARVEST_MOCK_LEDGER')
    mock_squashed = os.environ.get('OC_HARVEST_MOCK_SQUASHED')
    # #415: fixture override for the target's own fork-side state (state/stateReason).
    mock_issue_state = os.environ.get('OC_HARVEST_MOCK_ISSUE_STATE')
    # #20: fixture override for a CONDITIONAL row's named prerequisite, keyed by
    # `owner/repo#N`. The prerequisite lives on ANOTHER repo than the fork, so the
    # fork-side mock above cannot serve it -- a separate map, read by the same shape.
    mock_prereq = os.environ.get('OC_HARVEST_MOCK_PREREQ')

    try:
        prs = get_prs(upstream_repo, mock_prs)
    except Exception as e:
        # #761 step 3: `walk` reads the registry and the git DAG, never the upstream
        # PR list, so an unreachable upstream must not kill it with rc=3.
        if os.path.exists(registry_file) and action in ('check', 'walk'):
            with open(registry_file) as f:
                cached = json.load(f)
            prs = cached.get('prs', [])
        else:
            sys.stderr.write(f'oc-harvest-census error: {e}\n')
            sys.exit(3)

    squashed_prs = get_squashed_upstream_prs(repo_path, mock_squashed)
    for p in prs:
        num = p.get('number')
        if p.get('state') == 'CLOSED' and num in squashed_prs:
            p['state'] = 'MERGED'
            p['squashed_commit'] = squashed_prs[num]

    issue_map, pr_entries = parse_issue_map(prs)

    if action == 'check':
        m_iss = re.fullmatch(r'#?(\d+)', target) or re.fullmatch(r'issue-?(\d+)', target, re.IGNORECASE)
        target_iss = int(m_iss.group(1)) if m_iss else None

        # #493: every refusal leg is EVALUATED and its refusal COLLECTED, instead of
        # the first hit calling sys.exit(1). The legs are independent read-only
        # predicates over the same three inputs (matching_commits, target_files,
        # active_claims), so exiting at the first one merely hides the rest — and
        # hides them permanently, since `check` exposes no --explain/--verbose/--all
        # route. The damage is the eligible_at field: it is emitted by the SOAK legs
        # only, so a lane that comes back at the printed instant is refused again by
        # a masked leg carrying no clock at all (the #344 <-> #318 circular fence is
        # exactly that shape). One refusal per leg, every leg reported, rc unchanged.
        refusals = []

        def refuse(msg):
            """Record + print ONE refusal leg. Never exits (see #493 note above)."""
            print(msg)
            refusals.append(msg)

        match = None
        if target_iss and target_iss in issue_map:
            match = issue_map[target_iss]
        elif not target_iss:
            for p in pr_entries:
                if target.lower() in p['head'].lower() or target.lower() in p['title'].lower():
                    match = p
                    break

        closed_match = None
        if match:
            st = match['state']
            num = match['pr']
            ti = match['title']
            # #415: a merge inference is drawn from upstream PRs and branch names;
            # neither is the fork issue's OWN state. When the issue reads REOPENED,
            # the inference is stale -- the merged PR did not actually land it -- so
            # the refusal is overridden and the remaining gates decide.
            reopened = False
            live = None
            if target_iss is not None:
                # ONE fork-issue read supplies BOTH the #415 live state and the #416
                # surface. A fixture (or an unreadable issue) without title/body
                # yields an empty surface, which fails OPEN -- see the leg below.
                live = get_issue_live_state(target_iss, mock_file=mock_issue_state)
            if target_iss is not None and st == 'MERGED':
                reopened = bool(live) and str(live.get('stateReason') or '').upper() == 'REOPENED'
                if reopened:
                    print(f'NOTE: Target {target} infers MERGED upstream in PR #{num}, but fork issue {target_iss} reads REOPENED -- merge refusal overridden')
            # #416 IDENTITY LEG. A title's trailing `(#N)` and a head branch are
            # ATTRIBUTIONS, not identity (triage.md §Close identity guard, v0.4.216).
            # The cited PR's changed files must INTERSECT the fork issue's OWN
            # surface -- the repo paths its title+body name -- before the
            # MERGED/IN_FLIGHT inference may refuse. Measured: PR 1557 (files under
            # src/brain/ + src/config/) was read as issue 199 (surface src/a2a/), an
            # EMPTY intersection, and the refusal could never expire because its
            # evidence is a squash commit permanent on adolfousier/main. Tri-state:
            # None (no files, or no surface) KEEPS the refusal -- absence of evidence
            # must never turn a refusal into an approval.
            ident = oc_claims.identity_leg_passes(
                match.get('files'), oc_claims.issue_surface(live) if live else set())
            if ident is False:
                print(f'NOTE: Target {target} is cited by PR #{num} but that PR\'s changed files do not intersect the issue\'s own surface -- the MERGED/IN_FLIGHT refusal is WITHDRAWN (#416)')
            if st == 'MERGED' and not reopened and ident is not False:
                refuse(f'REFUSED: Target {target} is already MERGED upstream in PR #{num}: {ti}')
            elif st == 'OPEN' and ident is not False:
                refuse(f'REFUSED: Target {target} is currently IN_FLIGHT upstream in PR #{num}: {ti}')
            elif st == 'CLOSED':
                # #301: a CLOSED PR is NOT a rejection. GitHub records `mergedAt`
                # only for a merge-button landing, so a maintainer who applies the
                # work by hand (squash / rebase / cherry-pick) leaves the PR CLOSED
                # with mergedAt null -- and reading that as "rejected" re-offers
                # work that is ALREADY upstream. The rework is the duplicate PR.
                # The SIGNATURE route is the promotion above (`squash_signature`
                # over the upstream commits); a CLOSED PR whose number it yields is
                # already MERGED by the time this branch is reached, so it never
                # arrives here. This branch is the RESIDUAL: a CLOSED PR the
                # signature did not account for, classified from the ancestry of
                # its own head ref WHERE THAT REF IS LOCAL. Tri-state: `present`
                # refuses, `absent` is the ONLY route to ELIGIBLE_REWORK, and
                # UNCLASSIFIABLE refuses loudly with a named remedy -- absence of
                # evidence must never become an approval (#416, and the #301 defect
                # itself: the unclassifiable case fell straight through to the
                # allow).
                _head_ref = match.get('head') or ''
                _uref = upstream_ref(repo_path)
                _readable = False
                _ancestor = False
                if _head_ref:
                    _r = subprocess.run(
                        ['git', '-C', repo_path, 'rev-parse', '--verify', '-q',
                         'refs/remotes/origin/%s^{commit}' % _head_ref],
                        capture_output=True, text=True)
                    _rc_sha = (_r.stdout or '').strip()
                    if _r.returncode == 0 and _rc_sha:
                        _readable = True
                        _ancestor = check_ancestor(_rc_sha, _uref, repo_path)
                _verdict = oc_claims.classify_closed_pr_landing(_readable, _ancestor)
                if _verdict == 'present':
                    refuse('REFUSED: Target %s had PR #%s CLOSED without a merge, but that PR\'s own head commit is an ANCESTOR of %s -- its work is ALREADY UPSTREAM, so rework would file a duplicate PR (#301)'
                           % (target, num, _uref))
                elif _verdict is None:
                    refuse('REFUSED: Target %s had PR #%s CLOSED without a merge and its landing CANNOT BE CLASSIFIED (head ref %r is not local, and no upstream commit carries its squash signature) -- REMEDY: fetch the PR head, or re-run after a registry refresh; an unclassifiable CLOSED PR must never be read as reworkable (#301)'
                           % (target, num, _head_ref))
                else:
                    closed_match = match
    
        manual = []
        if os.path.exists(registry_file):
            try:
                with open(registry_file) as f:
                    manual = json.load(f).get('manual_records', []) or []
            except Exception:
                manual = []
        # #564: the match predicate AND the wording now live in tools/lib/oc_claims.py,
        # because oc-harvest-dispatch needs the SAME predicate (it had none, so a unit
        # a prior lane settled was re-proposed every wave) and the wording has to agree
        # with the dispatcher's. Three arms now: filed / not-upstreamable / no PR
        # recorded -- the last because a `pr` field cannot be trusted to hold a PR
        # number (four live rows carry one that names nothing: 1510 is an upstream
        # ISSUE, three carry 0, and the old emission rendered those as fact).
        for r in manual:
            if oc_claims.manual_record_matches(r, target, target_iss):
                refuse('REFUSED: ' + oc_claims.manual_record_claim(r, target))

        commits = get_ahead_commits(repo_path, mock_commits)
        matching_commits = []
        other_commits = []
        # #323 (defect report): an issue number is NOT a commit identity. A bare
        # 3-digit target like 262 was read as a SHA PREFIX, so commit 262193f67 — a
        # real issue-249 commit — matched a query for issue 262 and produced a bogus
        # HELD_DEPENDENT_SOAK refusal. The discriminator is LENGTH, not "is this a
        # number": a digits-only target is ambiguous (a 7-char all-hex string is
        # both a legal issue number and a legal git abbreviation — the sha-lookup
        # fixtures below are exactly that shape), so the sha path now requires at
        # least 7 hex chars, git's own minimum abbreviation. Below that the target
        # cannot be a sha, so the two spaces stop colliding. False matches here
        # refuse rather than approve, so the residual ambiguity is the safe side.
        sha_target = bool(re.fullmatch(r'[0-9a-fA-F]{7,40}', target))
        for c in commits:
            # #369: the commit's issues are a SET, not a scalar. The previous
            # `re.search(r'#?(\d+)', tr)` made the `#` OPTIONAL, so a slug-form
            # trailer read as 1979 (the owner handle) and the real issue number was
            # never seen: matching_commits came out EMPTY, and every gate keyed off
            # it — gate 4 included — was skipped in silence, straight to ELIGIBLE.
            #
            # The subject is consulted only when the trailer yields nothing, and
            # then only for an EXPLICIT #<n>: the previous subject pattern took the
            # FIRST number anywhere, so the repo's own swap-marker convention (a
            # subject carrying an 8-hex fragment) attributed that commit to a
            # two-digit issue, and a date stamp like sync/upstream-20260917-2 to
            # issue 20260917 — both feeding matches_iss, the path behind the
            # manual-records gate and the 24h soak gate.
            iss_set = set(oc_claims.commit_issue_refs(c.get('trailer', ''), c.get('subject', '')))
            c_sha = c.get('sha', '')
            c_short = c.get('short_sha', '')
            matches_sha = bool(sha_target and (c_sha.lower().startswith(target.lower()) or c_short.lower().startswith(target.lower())))
            matches_iss = bool(target_iss is not None and target_iss in iss_set)
            # Subject matching: an issue-number query requires an explicit #<n>
            # citation, never an unanchored substring — the repo's swap-marker
            # convention puts an 8-hex fragment into every lane's subject, so a bare
            # substring test fires on sha fragments (target 192 matching a subject
            # that embeds 24c192a5), on date stamps (20260917 matching 202/609/917)
            # and on prose numerals (target 429 matching a global cooldown note).
            # Measured by the reporter over 210 commits: 15 false positives across
            # 9 commits for 3-digit targets, ~4.3% of the window. Non-issue targets
            # (branch/slug) keep the substring test, which is their lookup.
            if target_iss is not None:
                matches_subj = bool(re.search(r'#' + str(target_iss) + r'(?!\d)', c.get('subject', '')))
            else:
                matches_subj = bool(target.lower() in c.get('subject', '').lower())
            if matches_iss or matches_subj or matches_sha:
                matching_commits.append(c)
            else:
                other_commits.append(c)

        now_ts = int(os.environ.get('OC_HARVEST_NOW_TS') or time.time())
        st_dir = os.path.dirname(registry_file) if registry_file else os.environ.get('STATE_DIR', '')
        swaps = load_swap_history(st_dir)
    
        # 1. 24H FEATURE SOAK GATE FOR TARGET ITSELF
        for mc in matching_commits:
            subj = mc.get('subject', '')
            c_sha = mc.get('sha', '')
            is_feat = subj.startswith('feat') or 'feat/' in target.lower()
            if is_feat:
                # #413: THREE states, not two. 'unresolved' must never be reported
                # as a fresh commit with age 0.0h -- that asserted a false age and
                # carried no schedule (#415's triple). Shared predicate, one home
                # in tools/lib/oc_claims.py, so this tool and oc-harvest-dispatch
                # (the #563 fix) cannot drift.
                _state, _age, _fields = oc_claims.classify_soak_anchor(
                    c_sha, mc.get('commit_ts', 0),
                    lambda sha, ts: get_commit_deploy_ts(sha, repo_path, swaps, mc.get('deployed_ts')),
                    swaps, now_ts)
                if _state == 'unresolved':
                    refuse('REFUSED: Target %s is within the 24h feature soak window [SOAK_ANCHOR_UNRESOLVED] (commit %s: %s) %s; %s' % (target, mc.get('short_sha', '')[:7], subj[:50], _fields, oc_claims.soak_unresolved_note(mc.get('commit_ts', 0), now_ts)))
                    break
                if _state == 'fresh':
                    refuse('REFUSED: Target %s is within 24h feature soak window (age: %.1fh < 24h, commit %s: %s) %s' % (target, _age, mc.get('short_sha', '')[:7], subj[:50], _fields))
                    break

        # 2. SUBSYSTEM COHESION & DEPENDENT SOAK CHECK (HELD_DEPENDENT_SOAK)
        # Check if target touches files of an unharvested feat/* currently in soak window
        target_files = set(get_affected_files_for_commits(matching_commits, repo_path))
        if target_files:
            for oc in other_commits:
                oc_subj = oc.get('subject', '')
                oc_sha = oc.get('sha', '')
                if oc_subj.startswith('feat'):
                    # Check if this other feat is in soak window
                    # #413: same three-state predicate as site 1 (shared home).
                    _ostate, _oage, _ofields = oc_claims.classify_soak_anchor(
                        oc_sha, oc.get('commit_ts', 0),
                        lambda sha, ts: get_commit_deploy_ts(sha, repo_path, swaps, oc.get('deployed_ts')),
                        swaps, now_ts)
                    if _ostate != 'soaked':
                        # Check file overlap
                        oc_files = set(get_affected_files_for_commits([oc], repo_path))
                        overlap = target_files.intersection(oc_files)
                        substantive_overlap = filter_substantive_overlap(overlap)
                        if substantive_overlap:
                            overlap_sample = ', '.join(sorted(list(substantive_overlap))[:3])
                            if _ostate == 'unresolved':
                                refuse('REFUSED: Target %s touches files of soaking feature %s [HELD_DEPENDENT_SOAK: %s] [DEPENDENT_SOAK_ANCHOR_UNRESOLVED] %s; %s' % (target, oc.get('short_sha', '')[:7], overlap_sample, _ofields, oc_claims.soak_unresolved_note(oc.get('commit_ts', 0), now_ts)))
                            else:
                                refuse('REFUSED: Target %s touches files of soaking feature %s (age: %.1fh < 24h) [HELD_DEPENDENT_SOAK: %s] %s' % (target, oc.get('short_sha', '')[:7], _oage, overlap_sample, _ofields))
                            # Keep evaluating every overlapping feature; refuse() aggregates
                            # this leg and the caller retains rc=1.


        # 3. IN-FLIGHT LANE FENCING (HELD_IN_FLIGHT_LANE) -- REMOVED.
        #
        # Owner ruling 2026-10-02 (open question q51 -> option B). The q46 ruling
        # that dropped the DISPATCH fence named that enforcement point only; q51
        # put the census point in front of the owner and he extended the ruling to
        # it. The fence held a unit while an active editor lane worked the
        # subsystem, releasing only on COMPLETION, and the busy set it read was
        # EVERY still-OPEN claim (tools/lib/oc_claims.py) -- so a quiet or dead
        # lane's unclosed claim held a harvest INDEFINITELY. That is the defect q46
        # was raised on.
        #
        # Disclosed residual -- the portability predicate and this fence guard
        # DIFFERENT AXES: the predicate asks whether upstream carries the surface
        # this repairs; the fence asked whether a lane is still moving this
        # subsystem. A harvest may now run against a subsystem an active lane is
        # still changing. The owner accepted that trade; his answer named the
        # portability predicate as the replacement. Re-introduction requires a
        # FRESH owner ruling, never a lane's judgment. Canon: harvest.md Phase 7c;
        # upstream-merge-runbook.md, Upstream-merge cadence, HARVEST LAW, NO-HOLD.
        #
        # CAPABILITIES THAT DIE WITH THIS GATE -- named, not silently dropped:
        #   - holder liveness / dormancy disclosure (#534): holder_age + DORMANT
        #   - phantom-holder skip (#404 / #653): a claim author the session DB has
        #     never seen was skipped with a remedy note instead of fencing forever
        #   - blocker re-validation advisory (leg v, #536): the fencing claim's own
        #     recorded blocker was re-read and printed beside the fence
        #   - fence row dedup (#459 / #653): the fence unit was (lane, issue), not
        #     the ledger ROW, so one lane fenced once per issue, not once per row
        # Each is a property OF the fence. None has a surviving vehicle, so each
        # went with it rather than being re-vehicled onto a leg it does not fit.
        #
        # NOT retired with this gate: the SHARED resolver get_active_claims /
        # resolve_issue_commits in tools/lib/oc_claims.py, which stays LIVE for
        # oc-ledger, oc-health, oc-roster and oc-issue-dispatch; and
        # filter_substantive_overlap, which serves the sibling soak gate (2),
        # cycle_note and cluster_links. The #307 anchored-footprint fix and its
        # mutation guard stay LIVE.
        #
        # cycle_note (leg iv, below) SURVIVES. It is a DIFFERENT guard -- a MUTUAL
        # cycle between the target's OWN claim and a foreign claim, with a
        # deterministic precedence rule -- and this ruling did not name it.
        #
        # The ledger is still read here because cycle_note consumes it.
        ledger_path = mock_ledger or os.path.join(st_dir, 'events.jsonl')
        active_claims = oc_claims.get_active_claims(ledger_path, repo_path)

        for cycle in cycle_note(active_claims, target_iss):
            refuse(cycle)

        # 4. UPSTREAM SUBJECT EXISTENCE & FORK PROVENANCE
        #
        # The operative question is whether the fix's SUBJECT exists upstream, not
        # whether every touched FILE does (#365; HQ ruling 2026-09-18, v0.4.201,
        # triage.md "Closure predicate for fork-only base-fault fixes"). The old
        # file test refused any unit touching a path absent from adolfousier/main,
        # which hard-stopped #341 — a standalone fix whose one absent file is a test
        # it merely extends — and could never be cleared, because the provenance
        # lookup reads the path's ADD commit and the fork-main synthesis commit
        # carries no issue reference.
        #
        # The FILE test survives only as the provenance lookup that separates a
        # genuine fork-only child (HELD_PARENT_UNHARVESTED) from an orphan path
        # (ADVISORY, non-blocking). Fail-closed: nothing loosens unless the subject
        # is positively established from the fix's own diff.
        if matching_commits and repo_path and os.path.isdir(repo_path) and ref_exists('adolfousier/main', repo_path) and commits_present(matching_commits, repo_path):
            base_ref = 'adolfousier/main'
            subject_pairs, subject_stats = derive_symbols(matching_commits, repo_path)
            present_pairs, absent_pairs = subject_present_upstream(subject_pairs, repo_path, base_ref)
            present_syms = sorted({s for _, s in present_pairs if s})
            absent_syms = sorted({s for _, s in absent_pairs if s})

            if not present_syms:
                # No subject symbol resolves upstream. Two DIFFERENT cases:
                #
                #   (a) symbols WERE derived and every one is absent upstream -- the
                #       fix's substance is fork-only. Positive evidence: refuse, and
                #       do NOT consult the declared-subject fallback.
                #   (b) NOTHING was derivable -- the derivation is inconclusive, not a
                #       verdict, so a DECLARED subject may resolve the unit:
                #       --subject, else a `Subject:` trailer on the fix's own
                #       commits. It must still grep present upstream.
                #
                # (b) is tested by absent_syms, NOT by subject_pairs: derive_symbols
                # appends a pair for every hunk even when the symbol resolved to
                # None, so subject_pairs is non-empty in precisely the case this
                # branch exists for. Nothing partitioned (both lists empty) IS
                # "nothing derivable".
                #
                # Fail-closed either way: an absent or unverifiable declaration
                # refuses exactly as it did before the fallback existed.
                tested = ', '.join(absent_syms[:6]) or 'none derived'
                derivation_empty = not absent_syms
                declared = ''
                resolved = False
                if derivation_empty:
                    declared = declared_subject or declared_subject_from_commits(matching_commits, repo_path)
                    resolved = bool(declared) and declared_subject_present(declared, repo_path, base_ref)
                if resolved:
                    print('ADVISORY: no symbol derivable from the fix diff; DECLARED subject %r is present in %s' % (declared, base_ref))
                else:
                    why = ''
                    if derivation_empty:
                        why = '; no declared subject' if not declared else ('; declared subject %r not present in %s' % (declared, base_ref))
                    refuse('REFUSED: Target %s has no subject symbol present in %s [UPSTREAM_VOID: tested %s%s]' % (target, base_ref, tested, why))

            # Per-hunk packaging advisory: a hunk whose symbol does not resolve
            # upstream has no target there and is dropped at packaging — an
            # informational outcome, never a gate failure.
            for f_path, sym in sorted(set(absent_pairs)):
                print('ADVISORY: hunk inside fork-only symbol — dropped at packaging (%s :: %s)' % (f_path, sym))

            # #758: NAME presence is not DEFINITION presence. The advisory above
            # fires only for symbols ABSENT upstream by name, so a hunk inside a
            # symbol upstream DOES carry -- under a diverged definition -- is never
            # flagged at all, and the unit reads ELIGIBLE while the port cannot
            # resolve (#757: `pace_rich` upstream `(chat, thread_id)`, fork
            # `(chat, thread_id, class) -> RichAdmission`; `git apply --check`
            # against the upstream tip failed on BOTH files). Disclose the
            # divergence as a NOTE: a signature change is NOT necessarily a port
            # blocker -- a fix can legitimately apply to a diverged-but-compatible
            # symbol -- so this must never refuse.
            diverged_cache = {}
            for f_path, sym in sorted(set(present_pairs)):
                diverged = symbol_header_diverged(f_path, sym, repo_path, base_ref, diverged_cache)
                if diverged:
                    fork_hdr, upstream_hdr = diverged
                    _at, _head, _ft, _ut = _divergence_pair(fork_hdr, upstream_hdr)
                    print('NOTE(HUNK_SYMBOL_DIVERGED): %s :: %s resolves in %s by NAME but its definition has DIVERGED -- shared prefix %r (%d chars); fork continues %r vs upstream %r; the hunk may not apply, verify before packaging' % (f_path, sym, base_ref, _head, _at, _ft, _ut))

            # #761 step 2b (#758): the DECLARATION-LEVEL dependency test.
            #
            # The two legs above ask about the hunk's enclosing SYMBOL -- is it
            # present by name, has its definition diverged -- and neither catches a
            # hunk whose enclosing symbol is upstream-present AND identically signed
            # while its BODY depends on a declaration upstream does not carry. That
            # is #757 exactly: `pace_rich` exists upstream under a compatible
            # signature, while the hunk's body reaches `spacing_floor_ms` /
            # `spacing_wait` / `spacing_ok` / `RichAdmission`, all introduced by the
            # landed-but-unharvested #676 and carrying 0 occurrences upstream. The
            # unit read ELIGIBLE while `git apply --check` of its patch against the
            # upstream tip failed on BOTH files.
            #
            # This REFUSES, and it refuses on the DEPENDENCY -- not on the signature
            # divergence the NOTE above discloses. #758's own landed half stands
            # untouched: a diverged-but-compatible symbol is not a port blocker and
            # must never refuse; a dependency on declarations upstream does not
            # carry IS one, because the lane would branch, port, and eat a RED
            # build. Refusal is the fail-closed direction -- holding a harvest costs
            # nothing.
            #
            # Fail-closed in the other direction too: an empty derivation ({}) raises
            # nothing. Absence of evidence is not evidence, and this leg refuses only
            # on a positively-identified fork-only declaration.
            dep_refs = fork_only_surface_references(matching_commits, repo_path, base_ref)
            if dep_refs:
                _dep_shown = '; '.join('%s :: %s' % (f, ', '.join(ns[:4])) for f, ns in sorted(dep_refs.items()))
                refuse('REFUSED: Target %s depends on declarations absent from %s [FORK_ONLY_SURFACE: %s]' % (target, base_ref, _dep_shown))

            file_actions = get_affected_file_actions_for_commits(matching_commits, repo_path)
            for f_path, actions in file_actions.items():
                if any(a in ('D', 'M') for a in actions):
                    exists_upstream = check_upstream_file_existence(f_path, base_ref, repo_path)
                    if not exists_upstream:
                        intro_sha, intro_iss, intro_subj = check_fork_path_provenance(f_path, repo_path)
                        if intro_iss and target_iss is not None and intro_iss != target_iss:
                            # Class-2 SUB-RULE (#365): the refusal needs the
                            # introducing issue to be STILL unharvested. A path left
                            # behind by an already-harvested parent is not a held
                            # child — it falls through to the class-3 subject test
                            # (which already passed for this unit, or we would not
                            # be here) and reports as an advisory instead.
                            parent_harvested = issue_subject_upstream(intro_iss, repo_path, base_ref)
                            if parent_harvested is not True:
                                refuse('REFUSED: Target %s path %s was introduced by unharvested fork issue #%s (%s) and does not exist in %s [HELD_PARENT_UNHARVESTED]' % (target, f_path, intro_iss, intro_sha[:8] if intro_sha else '?', base_ref))
                                continue
                            print('ADVISORY: orphan path %s (absent upstream) — parent #%s already harvested; port decision required' % (f_path, intro_iss))
                            continue
                        print('ADVISORY: orphan path %s (absent upstream) — port decision required' % f_path)

        # 5. CLUSTER-SET READINESS (#607) -- HELD_SET / HELD_SET_SOAK
        #
        # The owner's rule (2026-09-26, verbatim): "the set must be decided in its
        # entirety -- either ready to harvest or not", where ready means every
        # member is swapped+smoked+CLOSED and the NEWEST member's swap is >24h old.
        #
        # Before this leg the rule was a VIEW: `held` was computed only in the
        # `clusters` arm, so a lane could harvest a cluster the tool itself flagged
        # held=true and nothing refused it. The per-unit legs (soak, in-flight lane,
        # unharvested parent) are each about ONE unit and none of them reads a
        # cluster's membership.
        #
        # The set is the issue UNION its DIRECT gh relatives (parent, sub-issues,
        # blockedBy, blocking) -- the "relationship graph" the runbook already names.
        # It is NOT a transitive closure: closure over either graph collapses the
        # delta into 3 mega-components (159+1+1), which is a set former that freezes
        # everything and admits nothing.
        #
        # rc is unchanged: a refusal here collects like every other leg and the
        # shared block below still exits 1.
        if target_iss is not None:
            _set_members, _rel_ok = cluster_set(
                target_iss, 'leshchenko1979/opencrabs',
                os.environ.get('OC_HARVEST_MOCK_RELATIONS'))
            if not _rel_ok:
                # Absence of evidence is not a free set: an unreadable graph means
                # the leg DID NOT RUN, and saying so is the only honest output.
                print('NOTE(HELD_SET): the gh relationship graph for #%d is UNREADABLE '
                      '-- the set could not be enumerated, so this leg did NOT run. '
                      'A set verdict is NOT claimed.' % target_iss)
            else:
                _by_iss = build_commits_by_issue(commits)
                _unready, _unreadable, _harvest_notes = [], [], []
                for _m in sorted(_set_members):
                    if _m == target_iss:
                        # HQ ruling 2026-09-26 (n=11674): THE TARGET IS EXCLUDED FROM
                        # ITS OWN READINESS SET. It is the unit being harvested and the
                        # per-unit legs above gate it; a set verdict is about the SET.
                        continue
                    _st = get_issue_live_state(_m, mock_file=mock_issue_state)
                    if _st is None:
                        _unreadable.append(_m)
                        continue
                    _rdy, _why = member_ready(_m, _by_iss, repo_path, swaps, st_dir)
                    if not _rdy:
                        _unready.append((_m, (_st.get('state') or '?').lower(), _why))
                    elif _why and 'harvested:' in _why:
                        # #654: DISCLOSE, never a bare verdict. This member's
                        # smoke leg was satisfied by its HARVEST, not by a fork
                        # smoke row -- and a ready member prints no `_why`
                        # anywhere else, so without this line the disclosure
                        # would be unreachable dead code.
                        _harvest_notes.append('#%d (%s)' % (_m, _why))
                if _unready:
                    _detail = ', '.join('#%d(%s, %s)' % (m, st, why) for m, st, why in _unready)
                    refuse('REFUSED: Target %s cluster set {%s} has %d UNREADY member(s) '
                           '[HELD_SET: %s] -- a member is ready when it is swapped+smoked; '
                           'CLOSED is NOT required because closure is this harvest\'s '
                           'OUTPUT, so requiring it made the set unharvestable by '
                           'construction' % (
                               target, ', '.join('#%d' % m for m in sorted(_set_members)),
                               len(_unready), _detail))
                if _unreadable:
                    print('NOTE(HELD_SET): %d set member(s) could not be read (%s) -- the '
                          'set verdict above is INCOMPLETE, never a clean one.'
                          % (len(_unreadable), ', '.join('#%d' % m for m in _unreadable)))
                if _harvest_notes:
                    print('NOTE(HELD_SET): %d member(s) are ready VIA THEIR HARVEST, not '
                          'via a fork smoke row: %s. The harvest is the acceptance '
                          'evidence for such a member (#654).'
                          % (len(_harvest_notes), ', '.join(_harvest_notes)))
                # The clock walks the SET, not the target: the target's own 24h
                # soak is leg 1 above, and including it here would make a fresh
                # target block the very set it is the subject of. A RELATIVE
                # deployed 2h ago still resets the clock -- that is the owner's
                # stated intent ("a fix deployed 2h ago resets its parent's clock").
                _set_for_clock = [m for m in _set_members if m != target_iss]
                _anchor, _age, _scanned, _anchor_sha = set_soak_clock(
                    _set_for_clock, _by_iss, repo_path, swaps, now_ts, state_dir=st_dir)
                if _age is None:
                    # #634: an EMPTY set and an UNRESOLVABLE one are DIFFERENT states
                    # and must not share one output. With no members besides the
                    # target, nothing CAN reset the clock -- the leg is vacuously
                    # clear -- yet the hold-flavoured wording made a clean unit read
                    # as held (measured: #348/#155/#459/#526 all ELIGIBLE rc=0 with
                    # every gh relationship empty). Still disclosed, never silent
                    # (#563 discipline), but no longer a hold.
                    if not _set_for_clock:
                        print('NOTE(HELD_SET_SOAK): the set has no members besides the '
                              'target -- nothing can reset the set clock. VACUOUSLY '
                              'CLEAR, not a hold; the target soak is leg 1 above.')
                    else:
                        print('NOTE(HELD_SET_SOAK): set soak clock UNRESOLVABLE -- no member '
                              'commit of the set carries a deploy anchor (%d commit(s) '
                              'scanned), so the 24h window cannot be shown to have started. '
                              'This is NOT "fresh" and NOT clearance.' % _scanned)
                elif _age < oc_claims.SOAK_HOURS:
                    refuse('REFUSED: Target %s cluster set {%s} youngest member swap is '
                           '%.1fh old (< 24h) [HELD_SET_SOAK: anchor %s] -- a member '
                           'deployed recently resets the whole set\'s clock' % (
                               target, ', '.join('#%d' % m for m in sorted(_set_members)),
                               max(0.0, _age), oc_claims.soak_anchor_fields(_anchor_sha, _anchor)))
                else:
                    print('NOTE(HELD_SET_SOAK): set soak clock clear -- youngest member '
                          'swap is %.1fh old (>= 24h).' % _age)
        else:
            print('NOTE(HELD_SET): the target is not an issue (sha/slug), so no cluster '
                  'set exists to evaluate -- this leg did NOT run.')

        # #630: BASE-RED -- read the CONTEXT the unit is cut from, not only the unit.
        # Every leg above reads the UNIT; none reads the base tip's lint state, so a
        # unit could be certified "clean to branch and gate" while the base under it
        # fails the gate on content the unit does not touch. Measured by Triage
        # 2026-09-27 on #458/#513: upstream #1726 added a macOS-only symbol whose
        # dead-code lint is a hard error under the Linux fork gate, so two lanes were
        # told "clean to branch and gate" and two ~30 min gates were avoided BY HAND.
        # `oc-pr-fault-scope` already decides that case (BASE-FAULT); #630 gives the
        # decision a store and this leg answers from it.
        #
        # EXACT sha match, never ancestor-or-equal: a marker recorded for a base the
        # fork has since advanced past says nothing about the CURRENT base, and
        # refusing on it would block a clean unit (acceptance criterion 4). An
        # advanced base is therefore a MISS -- deliberately fail-open, because the
        # cost of a miss is a re-run while the cost of a false refusal is a blocked,
        # clean harvest. Placed ABOVE the `if refusals:` block below, which is the
        # ONLY exit that enforces a collected refusal (#493).
        # ONE resolver (tools/lib/oc_base_red.resolve_base). A private copy of this
        # ladder here would be the drift defect the store exists to keep out: if the
        # two ends disagree on WHICH sha a unit is cut from, the reader silently
        # never matches the writer.
        _cr_base = oc_base_red.resolve_base(
            repo_path, (base_pin or '').strip() or os.environ.get('OC_CENSUS_BASE', '').strip())
        _cr_rec = oc_base_red.lookup(st_dir, _cr_base) if _cr_base else None
        # #15: the marker says the BASE is red -- it says nothing about whether THIS
        # unit already CLEARED that fault by carrying the sweep commit in its own PR
        # (the sanctioned path; harvest.md base CI gate pre-claim). Without this read
        # a carried unit is indistinguishable from an uncarried one and reads REFUSED,
        # which is the false negative: the marker stays TRUE for the base generally,
        # so only the unit's OWN diff can settle the carry.
        _cr_carried = (oc_base_red.carries_failing_files(repo_path, _cr_rec, _cr_base, carry_ref)
                       if _cr_rec else [])
        if _cr_rec and _cr_carried:
            print('NOTE(HELD_BASE_RED): cut-base %s carries a BASE-RED marker [%s], but this '
                  'unit CARRIES the sweep -- %s touches %s -- so the base fault is cleared '
                  'IN the PR. Refusal SUPPRESSED (#15).'
                  % (_cr_base[:12], oc_base_red.describe(_cr_rec), _cr_carried[0][:12],
                     ', '.join((_cr_rec.get('failing_files') or [])[:3]) or '?'))
        elif _cr_rec:
            refuse('REFUSED: Target %s is cut from base %s, which carries a BASE-RED marker '
                   '[HELD_BASE_RED: %s] -- the gate fails there on content OUTSIDE this '
                   "unit's own diff, so branching and gating it would spend a gate run on "
                   'a base fault. Wait for the base to advance (or for the base fault to '
                   'be fixed) and re-check.' % (target, _cr_base[:12], oc_base_red.describe(_cr_rec)))
        elif not _cr_base:
            # Disclosed, never silent (#563 discipline): a leg that did NOT run must
            # say so, or a reader cannot tell a clean base from an unread one.
            print('NOTE(HELD_BASE_RED): cut-base UNRESOLVED (no --base pin, and no '
                  'origin/main or main in %s), so the base lint state was NOT read.'
                  % (repo_path or 'the repo path'))
        else:
            print('NOTE(HELD_BASE_RED): cut-base %s carries no BASE-RED marker.' % _cr_base[:12])

        # 6. DECLARED BLOCKER NOT UPSTREAM (#675) -- HELD_DEPENDENCY_NOT_UPSTREAM
        #
        # HELD_SET above asks the WRONG QUESTION of a relative: member_ready tests
        # swapped+smoked, i.e. "has it LANDED on fork origin/main?". It never asks
        # whether the relative's SUBSTANCE exists UPSTREAM. A relative that landed
        # fork-only therefore reads READY, HELD_SET passes, and ELIGIBLE is a false
        # green on PORTABILITY -- measured live: #458 reads ELIGIBLE while its
        # dependency #226 introduced DEFAULT_MAX_INLINE_TOOL_BYTES and
        # resolve_skill_path, neither of which exists on adolfousier/main, so the
        # port went RED on clippy (run 36401057836); #513 needs #295 and #645 needs
        # #487, the same shape.
        #
        # ELIGIBLE is an UNHARVESTED claim, never a portability claim. This leg
        # narrows the gap for the ONE edge that decides portability without a build
        # -- a DECLARED blocker. The universal case ("does this fix compile
        # upstream") stays the CI gate's job, because the census must not build.
        #
        # The upstream ref is named literally: `base_ref` is bound ONLY inside the
        # gate-4 block above, so reaching for it here would be the NameError this
        # file has already been bitten by (see the `clusters --clock` note).
        _dep_branch = 'adolfousier/main'
        if target_iss is not None:
            _blockers = get_blocked_by(target_iss, 'leshchenko1979/opencrabs',
                                       os.environ.get('OC_HARVEST_MOCK_RELATIONS'))
            _up_mock = os.environ.get('OC_HARVEST_MOCK_UPSTREAM_ISSUES')
            _up_set = None
            if _up_mock is not None:
                try:
                    _up_set = {int(x) for x in json.loads(_up_mock)}
                except Exception:
                    _up_set = None
            if _blockers is None:
                print('NOTE(HELD_DEPENDENCY_NOT_UPSTREAM): the declared-blocker graph for '
                      '#%d is UNREADABLE -- this leg did NOT run, and no portability '
                      'verdict is claimed beyond the UNHARVESTED one.' % target_iss)
            elif _up_set is None and not ref_exists(_dep_branch, repo_path):
                # Fail-open, disclosed: without the upstream ref the leg cannot
                # decide, and an undecidable leg must never refuse (the cost of a
                # false refusal is a blocked clean harvest).
                print('NOTE(HELD_DEPENDENCY_NOT_UPSTREAM): upstream ref %s is ABSENT from '
                      '%s, so each declared blocker\'s upstream presence could NOT be '
                      'read -- this leg did NOT run.' % (_dep_branch, repo_path or 'the repo path'))
            elif _blockers:
                _by_iss_dep = build_commits_by_issue(commits)
                _dep_unup, _dep_unreadable = [], []
                for _b in _blockers:
                    _bst = get_issue_live_state(_b, mock_file=mock_issue_state)
                    if _bst is None:
                        _dep_unreadable.append(_b)
                        continue
                    _brdy, _bwhy = member_ready(_b, _by_iss_dep, repo_path, swaps, st_dir)
                    if not _brdy:
                        # Not landed at all -- HELD_SET and the per-unit legs own that.
                        continue
                    if _up_set is not None:
                        _b_up = _b in _up_set
                    else:
                        _bcs, _ = member_commits(_b, _by_iss_dep, repo_path)
                        _b_up = any(check_ancestor(c.get('sha', ''), _dep_branch, repo_path)
                                    for c in _bcs if c.get('sha')) if _bcs else False
                    if not _b_up:
                        _dep_unup.append(_b)
                if _dep_unup:
                    # #49: a DECLARED edge is not a PORT dependency. This leg reads
                    # the tracker's blocker graph, but a declaration cannot describe
                    # the port's shape -- when upstream already guarantees the
                    # blocker's substance natively, the fork predicate is incidental
                    # and there is nothing to satisfy. Before #49 the only escape was
                    # editing the unit's own blocker edge on the tracker, i.e.
                    # rewriting the world to satisfy a tool.
                    #
                    # The clearance is an ASSERTION THAT MUST RESOLVE, never a flag:
                    # the row names the upstream object, and this leg re-reads it on
                    # every run. A row whose object is absent, stale or unparseable
                    # leaves the hold STANDING and says why -- the fail-closed
                    # direction, because a clearance that cannot be re-checked is a
                    # suppression wearing a record's clothes.
                    _clr_rows = [r for r in manual
                                 if oc_claims.manual_clearance_matches(r, target, target_iss)]
                    _still, _cleared, _clr_bad = [], [], []
                    for _b in _dep_unup:
                        _rows = [r for r in _clr_rows
                                 if oc_claims.manual_record_clearance(r)[0] == _b]
                        if not _rows:
                            _still.append(_b)
                            continue
                        # Last row wins: `record` upserts on unit, so a re-record
                        # replaces rather than appends, and a fixture or a manual
                        # edit can only ever leave one live row per unit.
                        _dep_n, _ref = oc_claims.manual_record_clearance(_rows[-1])
                        _clr_st, _clr_det = resolve_upstream_refspec(repo_path, _ref, _dep_branch)
                        if _clr_st == 'unreadable':
                            # #49: the object a clearance names lives in the UPSTREAM
                            # tree, which is not necessarily the unit's own checkout.
                            # When the unit repo cannot answer, resolve against the
                            # declared upstream tree before calling the premise
                            # unreadable -- a lane holding both trees must not be told
                            # its assertion is unreadable while the object sits in the
                            # one it named. This is a second READ, never a bypass: a
                            # clearance still clears ONLY on `resolved`, so the
                            # fail-closed direction is unchanged.
                            _alt_tree = os.environ.get('OC_HARVEST_UPSTREAM_TREE', '')
                            if _alt_tree:
                                _clr_st, _clr_det = resolve_upstream_refspec(
                                    _alt_tree, _ref, _dep_branch)
                        if _clr_st == 'resolved':
                            _cleared.append((_b, _clr_det))
                        else:
                            _clr_bad.append((_b, _clr_st, _clr_det))
                            _still.append(_b)
                    for _b, _clr_det in _cleared:
                        print('NOTE(HELD_DEPENDENCY_NOT_UPSTREAM): declared blocker #%d is '
                              'CLEARED for this unit -- re-expressed upstream and RESOLVED: '
                              '%s. The edge still exists on the tracker; the clearance says '
                              'the PORT does not need it (#49).' % (_b, _clr_det))
                    for _b, _clr_st, _clr_det in _clr_bad:
                        print('NOTE(HELD_DEPENDENCY_NOT_UPSTREAM): declared blocker #%d '
                              'carries a clearance that DID NOT RESOLVE (%s): %s -- the '
                              'hold STANDS.' % (_b, _clr_st, _clr_det))
                    if _still:
                        refuse('REFUSED: Target %s declares blocker(s) %s that have LANDED '
                               'fork-only and are NOT present in %s [HELD_DEPENDENCY_NOT_UPSTREAM] '
                               '-- the unit is UNHARVESTED but NOT PORTABLE: its fix depends on '
                               'substance upstream does not carry, so the port cannot resolve '
                               'there. This verdict is about PORTABILITY; the UNHARVESTED claim '
                               'is separate and unchanged. REMEDY (#49): if the port re-expresses '
                               'the dependency against upstream structure, record a clearance -- '
                               '`record --unit <u> --status dependency-re-expressed '
                               '--clears-dependency <N> --re-expressed-at <path[:line[-end]]>` -- '
                               'which clears the blocker only while that upstream object resolves.'
                               % (target, ', '.join('#%d' % b for b in _still), _dep_branch))
                if _dep_unreadable:
                    print('NOTE(HELD_DEPENDENCY_NOT_UPSTREAM): %d declared blocker(s) could '
                          'not be read (%s) -- the verdict above is INCOMPLETE, never a '
                          'clean one.' % (len(_dep_unreadable),
                                          ', '.join('#%d' % b for b in _dep_unreadable)))


        # #493: EVERY leg has now been evaluated, so the full applying set is printed
        # above rather than the first one to fire. rc is unchanged (1 on any
        # refusal), and the ELIGIBLE arms below stay unreachable when a refusal
        # fired — which is the precedence the pre-#493 code got by exiting early.
        if refusals:
            if len(refusals) > 1:
                soak_legs = [r for r in refusals if 'soak' in r.lower()]
                print('NOTE: %d refusal legs apply (all listed above).' % len(refusals))
                if soak_legs:
                    print('NOTE: eligible_at, where printed, binds the SOAK leg ONLY (anchor + 24h) — it is NOT total clearance. %d other leg(s) are also refusing and carry no eligible_at clock, so returning at that instant will be refused again.' % (len(refusals) - len(soak_legs)))
                else:
                    print('NOTE: no soak leg applies, so no eligible_at is printed — none of the refusals above carries a clearance clock.')
            sys.exit(1)

        if closed_match:
            num = closed_match['pr']
            ti = closed_match['title']
            print(f'ELIGIBLE_REWORK: Target {target} had PR #{num} CLOSED without merge: {ti}')
            sys.exit(0)

        print(f'ELIGIBLE: Target {target} is confirmed UNHARVESTED (clean to branch and gate)')
        sys.exit(0)

    elif action == 'clusters':
        # Trap (c): NEVER page silently. Every cluster is emitted; if a bound is
        # ever added it must print what it withheld. A `head -80` on this output is
        # how a tail group vanished from a published count with no warning.
        as_json = '--json' in argv
        open_fix_only = '--open-fix' in argv
        # The set soak clock walks git ancestry per member commit, so it is OPT-IN
        # and its absence is DISCLOSED rather than rendered as a clean set.
        clock_on = '--clock' in argv
        # The same three names the `check` arm loads, with the SAME derivation.
        # They were MISSING from this arm entirely, so `clusters --clock` died with
        # `NameError: name 'swaps' is not defined` on every invocation -- and the
        # readiness leg below needs them unconditionally, not only under --clock.
        # No leg covered it: the #607 legs exercised `check` and the non-clock
        # `clusters` path, so the flag was broken from the day it shipped.
        now_ts = int(os.environ.get('OC_HARVEST_NOW_TS') or time.time())
        st_dir = os.path.dirname(registry_file) if registry_file else os.environ.get('STATE_DIR', '')
        swaps = load_swap_history(st_dir)

        commits = get_ahead_commits(repo_path, mock_commits)
        clusters, unclustered = cluster_ahead_commits(commits)
        issues = get_fork_issues(mock_file=os.environ.get('OC_HARVEST_MOCK_ISSUES'))
        if issues is None:
            sys.stderr.write('oc-harvest-census clusters: cannot read the fork issue list '
                             '(gh failed) -- refusing to classify against an empty map\n')
            sys.exit(3)

        files_by_cluster = {}
        for iss, entry in clusters.items():
            files_by_cluster[iss] = cluster_files(entry['commits'], repo_path)
        links = cluster_links(files_by_cluster)

        rows = []
        for iss, entry in sorted(clusters.items()):
            meta = issues.get(iss) or {}
            title = meta.get('title', '')
            state = meta.get('state', '')
            mixed = cluster_is_mixed(entry['commits'])
            rows.append({
                'cluster': iss,
                'title': title,
                'state': state,
                'fix_titled': bool(FIX_TITLE_RE.match(title or '')),
                'kind': 'MIXED' if mixed else 'PURE',
                'commits': len(entry['commits']),
                'files': len(files_by_cluster.get(iss, ())),
                'linked': links.get(iss, []),
                'shas': [c.get('short_sha', '') for c in entry['commits']],
            })

        # The gate's view (owner rule 2026-09-26): the set is the issue UNION its
        # DIRECT gh relatives, and the file leg stays 1-hop.
        #
        # CORRECTION to the report that prompted this: the old `- {r['cluster']}`
        # removed NOTHING -- `cluster_links` skips self, and 0 of 167 rows carried
        # the cluster in its own `linked`. The real gap was that `held` never
        # consulted the OWN issue's state, so an open own-issue with no open
        # file-linked sibling read as FREE (measured: #458, #513, #593).
        # BOTH legs key on READINESS (owner order 2026-09-26). Measured: fixing
        # only the gh leg leaves 56 of 58 held, because the FILE leg is the dominant
        # hold (55 of 58) -- so a one-leg change would have looked like a fix while
        # the deadlock stood.
        open_fix = {r['cluster'] for r in rows if r['state'] == 'open' and r['fix_titled']}
        _mock_rel = os.environ.get('OC_HARVEST_MOCK_RELATIONS')
        _by_iss = build_commits_by_issue(commits)
        for r in rows:
            r['linked_open_fix'] = sorted(set(r['linked']) & open_fix)
            r['linked_unready'] = sorted(
                m for m in r['linked_open_fix']
                if not member_ready(m, _by_iss, repo_path, swaps, st_dir)[0])
            r['own_open'] = (r['state'] == 'open')
            r['own_ready'] = member_ready(r['cluster'], _by_iss, repo_path, swaps, st_dir)[0]
            r['set_members'] = None
            r['set_open_relatives'] = []
            r['set_unreadable'] = False
            r['set_clock_age_h'] = None
            r['set_clock_state'] = 'not computed (--clock not passed)' if not clock_on else None
            r['held'] = bool(r['linked_unready'])

        # The gh leg of the union -- evaluated for the CANDIDATES only, so the cost
        # is bounded by the open fix-titled population rather than every cluster.
        # A relative whose state is not in the batched fork map is UNREADABLE, never
        # assumed open: on a hold predicate an unknown silently inflates the count.
        for r in rows:
            if r['cluster'] not in open_fix:
                continue
            _members, _ok = cluster_set(r['cluster'], 'leshchenko1979/opencrabs', _mock_rel)
            r['set_members'] = sorted(_members)
            if not _ok:
                r['set_unreadable'] = True
                continue
            _unreadyrel = []
            for _m in sorted(_members):
                if _m == r['cluster']:
                    continue  # the target never gates its own set (HQ n=11674)
                _meta = issues.get(_m)
                if _meta is None:
                    r['set_unreadable'] = True
                    continue
                _rdy, _why = member_ready(_m, _by_iss, repo_path, swaps, st_dir)
                if not _rdy:
                    _unreadyrel.append({'issue': _m, 'state': _meta.get('state') or '?',
                                        'why': _why})
            r['set_open_relatives'] = [d['issue'] for d in _unreadyrel]
            r['set_unready_relatives'] = _unreadyrel
            if _unreadyrel:
                r['held'] = True

        if clock_on:
            for r in rows:
                if r['set_members'] is None:
                    r['set_clock_state'] = 'not evaluated (not an open fix-titled candidate)'
                    continue
                _anchor, _age, _scanned, _asha = set_soak_clock(
                    [m for m in r['set_members'] if m != r['cluster']],
                    _by_iss, repo_path, swaps, now_ts, state_dir=st_dir)
                if _age is None:
                    r['set_clock_state'] = ('UNRESOLVABLE (%d commit(s) scanned, no deploy '
                                            'anchor) -- not "fresh", not clearance' % _scanned)
                else:
                    r['set_clock_age_h'] = round(_age, 1)
                    r['set_clock_state'] = ('ready (youngest swap %.1fh >= 24h)' % _age
                                            if _age >= oc_claims.SOAK_HOURS
                                            else 'HELD_SET_SOAK (youngest swap %.1fh < 24h, anchor %s)'
                                                 % (_age, _asha[:9]))

        summary = {
            'clusters': len(rows),
            'open_fix_titled': sum(1 for r in rows if r['state'] == 'open' and r['fix_titled']),
            'pure': sum(1 for r in rows if r['kind'] == 'PURE'),
            'mixed': sum(1 for r in rows if r['kind'] == 'MIXED'),
            'unclustered_commits': len(unclustered),
            'ahead_commits': len(commits),
            'issues_unresolved': sum(1 for r in rows if not r['title']),
            'held': sum(1 for r in rows if r['held']),
            # The number the GATE acts on: held among the open fix-titled candidates.
            'held_open_fix_titled': sum(1 for r in rows
                                        if r['held'] and r['state'] == 'open' and r['fix_titled']),
            'held_by_own_issue': sum(1 for r in rows if r['own_open'] and not r['linked_unready']),
            'own_ready': sum(1 for r in rows if r.get('own_ready')),
            'linked_unready_total': sum(1 for r in rows if r['linked_unready']),
            'held_by_gh_relative': sum(1 for r in rows if r['set_open_relatives']),
            'set_relations_unreadable': sum(1 for r in rows if r['set_unreadable']),
            'set_clock': ('computed' if clock_on else 'NOT computed (--clock not passed)'),
        }

        shown = [r for r in rows if r['state'] == 'open' and r['fix_titled']] if open_fix_only else rows

        if as_json:
            print(json.dumps({
                'summary': summary,
                'clusters': shown,
                'unclustered': [c.get('short_sha', '') for c in unclustered],
            }, indent=2))
        else:
            print('=== Issue Clusters ===')
            print('  ahead commits: %d   clusters: %d   unclustered commits: %d'
                  % (summary['ahead_commits'], summary['clusters'], summary['unclustered_commits']))
            print('  open fix-titled: %d   PURE: %d   MIXED: %d   issue lookup missed: %d'
                  % (summary['open_fix_titled'], summary['pure'], summary['mixed'],
                     summary['issues_unresolved']))
            print('  HELD: %d of %d open fix-titled  (file-linked unready: %d, unready gh relative: %d)   set clock: %s'
                  % (summary['held_open_fix_titled'], summary['open_fix_titled'],
                     summary['linked_unready_total'],
                     summary['held_by_gh_relative'], summary['set_clock']))
            if open_fix_only:
                print('  (--open-fix: showing only open fix-titled clusters)')
            print('')
            for r in shown:
                mark = ' [open fix]' if (r['state'] == 'open' and r['fix_titled']) else ''
                print('CLUSTER #%-4d%s %s  commits=%d files=%d' % (
                    r['cluster'], mark, r['kind'], r['commits'], r['files']))
                print('  %s' % (r['title'] or '(issue not resolvable on the fork)'))
                if r['held']:
                    _why = []
                    if r['own_open']:
                        _why.append('own issue OPEN')
                    if r['linked_open_fix']:
                        _why.append('file-linked open fix: %s'
                                    % ', '.join('#%d' % n for n in r['linked_open_fix']))
                    if r['set_open_relatives']:
                        _why.append('open gh relative: %s'
                                    % ', '.join('#%d' % n for n in r['set_open_relatives']))
                    print('  HELD: %s' % '; '.join(_why))
                if r['set_unreadable']:
                    print('  set relations UNREADABLE for a member -- the set verdict is '
                          'INCOMPLETE, never a clean one')
                if r['set_clock_state']:
                    print('  set soak clock: %s' % r['set_clock_state'])
                if r['linked_open_fix']:
                    print('  linked open fix-type (file graph): %s'
                          % ', '.join('#%d' % n for n in r['linked_open_fix']))
                elif r['linked']:
                    print('  linked (file graph, not open fix-type): %s'
                          % ', '.join('#%d' % n for n in r['linked']))
        sys.exit(0)

    elif action == 'walk':
        # #761 step 3 (law: upstream-merge-runbook.md, sync step 12) -- the
        # fork-only SYNC RE-VERIFICATION LEG.
        #
        # A force-push rewrites `origin/main`, so the one fact a fork-only
        # declaration asserts -- upstream lacks the surface this repairs -- is
        # exactly the fact a sync can change. A declaration never re-read is a
        # note, not a control.
        #
        # Per OPEN `not-upstreamable` row, three premises:
        #   (a) SURFACE    -- does upstream still lack the surface the row names?
        #                     DECLARATION-LEVEL (#633/#758): the declarations the
        #                     row's own unit ADDED are derived from the `+` side of
        #                     its commits and tested against upstream; a name
        #                     carried upstream under an EQUAL normalised declaration
        #                     header is the signal. NEVER a by-name symbol match --
        #                     a name present upstream under a DIVERGED signature is
        #                     the fork's own substance and is reported as such.
        #                     TEST-path declarations are excluded from the signal:
        #                     a test the unit added is not the PRODUCT surface the
        #                     row names (the sibling `fork_only_surface_references`
        #                     drops them for the same reason). The count excluded is
        #                     disclosed, never silent.
        #   (b) BRANCH SET -- does the row's `branches` set still resolve on the fork?
        #                     A row carrying NO `branches` cannot have this premise
        #                     verified at all -- reported UNCOVERED (a
        #                     declaration-completeness gap, disclosed once per run),
        #                     NEVER as a premise that moved. Measured 2026-10-02:
        #                     all 9 live rows carry none, so a naive walk would
        #                     report 9/9 moved on its first run -- noise
        #                     indistinguishable from a real finding.
        #   (c) REASON     -- do the fork commits the recorded `reason`/`revert`
        #                     cite still resolve? A FULL 40-hex sha that no longer
        #                     resolves is unambiguous and CHANGED. A SHORTER token
        #                     that does not resolve is ambiguous -- a short
        #                     abbreviation, or the 8-hex display form of a LANE
        #                     SESSION ID (the live 725 rows cite `lane 42a44908`
        #                     and two peers) -- so it is reported UNVERIFIED, never
        #                     as a moved premise.
        #
        # REMOVAL IS FORBIDDEN (harvest.md Phase 7c): this arm REPORTS a stale row,
        # it never deletes one. SILENCE IS NOT RETENTION: a premise that no longer
        # holds is a FINDING printed by the row's `unit` (the register's upsert key;
        # rows carry no separate id), never a quiet skip -- and a premise the
        # register does not let us check is printed as UNVERIFIED, because an
        # unverifiable check that reports clean is the #485 defect in a new costume.
        #
        # Dry-run by default: the ONLY write is `verified_at` on rows whose premises
        # ALL held AND were all checkable -- an UNCOVERED row is never stamped, that
        # would assert a check that never happened. `--no-write` suppresses even
        # that. Exit 1 when a premise moved, 0 otherwise -- an UNVERIFIED or
        # UNCOVERED premise is reported, never silent, but neither is a change:
        # there is nothing to dispose of until the register carries it.
        as_json = '--json' in argv
        no_write = '--no-write' in argv
        walk_base = 'adolfousier/main'
        now_ts = int(os.environ.get('OC_HARVEST_NOW_TS') or time.time())
        walk_stamp = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime(now_ts))

        if not registry_file or not os.path.exists(registry_file):
            sys.stderr.write('oc-harvest-census walk: registry not found (%s)\n' % registry_file)
            sys.exit(3)
        with open(registry_file) as f:
            wdata = json.load(f)
        wrecords = wdata.get('manual_records', []) or []
        # #20: the walked set is widened to BOTH arms, and they are kept APART. The
        # two answer different questions -- a `not-upstreamable` row is re-verified
        # against the SURFACE / BRANCH / REASON premises, while a
        # `conditionally-upstreamable` row is re-verified against its named
        # PREREQUISITE's live state -- and the premises do NOT transfer: a surface
        # diff reads CHANGED on a row that is still gated (measured 2026-10-06 on
        # units 556/580), so running the surface premises over a conditional row
        # would false-alarm. Law: upstream-merge-runbook.md step 12, v0.4.289.
        open_rows = [r for r in wrecords
                     if isinstance(r, dict)
                     and oc_claims.manual_record_status(r) == oc_claims.MANUAL_STATUS_NOT_UPSTREAMABLE]
        cond_rows = [r for r in wrecords
                     if isinstance(r, dict)
                     and oc_claims.manual_record_status(r) == oc_claims.MANUAL_STATUS_CONDITIONALLY_UPSTREAMABLE]

        wcommits = get_ahead_commits(repo_path, mock_commits)
        wby_issue = build_commits_by_issue(wcommits)
        # #761 step 3: a unit's declarations are read from ITS OWN commits, resolved
        # by the #307-anchored `Issue-Ref` index over ALL refs -- NOT from the
        # `adolfousier/main..origin/main` delta. The delta is the right set for the
        # harvest gates, but the walk re-reads declarations of rows whose work may
        # already have been synced, so an ahead-only source would silently drop the
        # very units it is meant to re-verify (measured 2026-10-02: 7 of 9 live rows
        # derived no declaration from the ahead set).
        try:
            widx = oc_claims.issue_ref_index(repo_path, '--all')
        except Exception:
            widx = None

        def _walk_row_issues(r):
            # The row's own issue set. A NUMERIC `unit` is a fallback, used only
            # when the row carries no issue at all -- the live duplicate 725 row
            # has `issue: null` while its unit names the issue.
            s = set()
            for _v in ([r.get('issue')] + list(r.get('issues') or [])):
                try:
                    if _v is not None and str(_v).strip():
                        s.add(int(_v))
                except (TypeError, ValueError):
                    pass
            if not s and str(r.get('unit') or '').strip().isdigit():
                s.add(int(str(r['unit']).strip()))
            return s

        def _walk_sha_tokens(text):
            return sorted(set(re.findall(r'(?<![0-9a-fA-F])[0-9a-f]{7,40}(?![0-9a-fA-F])', text or '')))

        changed, unverified, uncov, verified = [], [], [], []
        for r in open_rows:
            issues = _walk_row_issues(r)
            prem = {}

            # ---- (a) SURFACE ----------------------------------------------------
            unit_commits = []
            for _iss in sorted(issues):
                try:
                    _shas = oc_claims.resolve_issue_commits(repo_path, _iss, index=widx)
                except Exception:
                    _shas = []
                for _sha in _shas:
                    unit_commits.append({'sha': _sha})
            if not unit_commits:
                # No anchored commit at all: fall back to the ahead delta so a
                # trailer-less unit still has a chance to derive (and if it cannot,
                # the UNVERIFIED arm below says so by name).
                for _iss in sorted(issues):
                    unit_commits.extend(wby_issue.get(_iss, []))
            added = derive_added_declarations(unit_commits, repo_path)
            if not added:
                prem['a'] = ('UNVERIFIED',
                             'no added declaration derivable from the unit (%d anchored commit(s) for issue(s) %s)'
                             % (len(unit_commits), sorted(issues) or 'none'))
            else:
                # Test-path declarations are not the PRODUCT surface the row names
                # (the sibling `fork_only_surface_references` drops them too). A
                # unit whose only added declarations are tests has no product
                # surface derivable -> UNVERIFIED, not a silent pass.
                _prod = [(f, s) for (f, s) in added if not _is_test_path(f)]
                _test_only = len(added) - len(_prod)
                if not _prod:
                    prem['a'] = ('UNVERIFIED',
                                 'only %d test-path declaration(s) added -- no product surface derivable' % _test_only)
                else:
                    present, _absent = subject_present_upstream(_prod, repo_path, walk_base)
                    arrived, diverged, weak = [], [], []
                    _bodies = {}
                    for f_path, sym in present:
                        for _tag, _spec in (('up', '%s:%s' % (walk_base, f_path)),
                                            ('fork', 'origin/main:%s' % f_path)):
                            _k = (_tag, f_path)
                            if _k not in _bodies:
                                _rr = subprocess.run(['git', '-C', repo_path, 'show', _spec],
                                                     capture_output=True, text=True)
                                _bodies[_k] = _rr.stdout if _rr.returncode == 0 else ''
                        _uh = _decl_header_for_symbol(_bodies[('up', f_path)], sym)
                        _fh = _decl_header_for_symbol(_bodies[('fork', f_path)], sym)
                        _lbl = '%s::%s' % (f_path, sym)
                        if _fh and _uh:
                            (arrived if _fh == _uh else diverged).append(_lbl)
                        else:
                            weak.append(_lbl)
                    _detail = 'upstream carries %d of %d product declaration(s): %s' % (
                        len(arrived), len(_prod), ', '.join(arrived) if arrived else '(none)')
                    if _test_only:
                        _detail += ' | %d test-path declaration(s) excluded from the SURFACE signal' % _test_only
                    if diverged:
                        _detail += ' | %d present by name under a DIVERGED declaration (fork-only substance survives): %s' % (
                            len(diverged), ', '.join(diverged))
                    if weak:
                        _detail += ' | %d present by name with no readable declaration header on one side -- disclosed, not judged: %s' % (
                            len(weak), ', '.join(weak))
                    prem['a'] = ('CHANGED' if arrived else 'HOLDS', _detail)

            # ---- (b) BRANCH SET -------------------------------------------------
            # A row carrying no `branches` has nothing recorded that a rewrite
            # could have dropped, so the premise is UNCOVERED -- a
            # declaration-completeness gap, NOT a moved premise (measured
            # 2026-10-02: all 9 live rows carry none).
            branches = [str(b).strip() for b in (r.get('branches') or []) if str(b).strip()]
            if not branches:
                prem['b'] = ('UNCOVERED',
                             'row carries no `branches` set -- premise (b) cannot be verified at all '
                             '(declaration-completeness gap, not a change)')
            else:
                _gone = [b for b in branches
                         if not any(ref_exists(_cand, repo_path) for _cand in
                                    ('refs/heads/%s' % b, 'refs/remotes/origin/%s' % b,
                                     'origin/%s' % b, b))]
                prem['b'] = ('CHANGED' if _gone else 'HOLDS',
                             ('branch(es) no longer on the fork: %s' % ', '.join(_gone)) if _gone
                             else ('all %d recorded branch(es) resolve' % len(branches)))

            # ---- (c) REASON -----------------------------------------------------
            _cites = sorted(set(_walk_sha_tokens(r.get('reason')) + _walk_sha_tokens(r.get('revert'))))
            if not _cites:
                prem['c'] = ('UNCOVERED',
                             'the recorded reason/revert cites no commit sha (prose judgment stays a lane decision, not mechanized here)')
            else:
                _dead, _ambig = [], []
                for s in _cites:
                    if subprocess.run(['git', '-C', repo_path, 'cat-file', '-e', s + '^{commit}'],
                                      capture_output=True).returncode == 0:
                        continue
                    # A FULL 40-hex sha that no longer resolves is unambiguous: the
                    # commit the reason cites is gone from the fork. A SHORTER token
                    # is ambiguous -- a short abbreviation that may have been
                    # rewritten away, or the 8-hex display form of a LANE SESSION ID
                    # (the live 725 rows cite `lane 42a44908` and two peers, none of
                    # which is a commit). The ambiguous class is UNVERIFIED, so a
                    # lane id is never reported as a moved premise.
                    (_dead if len(s) == 40 else _ambig).append(s)
                _parts = []
                if _dead:
                    _parts.append('cited commit sha(s) no longer resolve in the fork: %s' % ', '.join(_dead))
                if _ambig:
                    _parts.append('%d short token(s) do not resolve as commits -- ambiguous (a short abbreviation, or a lane session id), not judged: %s'
                                  % (len(_ambig), ', '.join(_ambig)))
                if not _parts:
                    _parts.append('all %d cited commit sha(s) resolve' % len(_cites))
                prem['c'] = ('CHANGED' if _dead else ('UNVERIFIED' if _ambig else 'HOLDS'),
                             ' | '.join(_parts))

            entry = {'unit': str(r.get('unit')), 'issue': r.get('issue'), 'pr': r.get('pr'),
                     'reason': str(r.get('reason') or ''),
                     'premises': {k: {'verdict': v[0], 'detail': v[1]} for k, v in sorted(prem.items())}}
            moved = [k for k, v in sorted(prem.items()) if v[0] == 'CHANGED']
            unsolved = [k for k, v in sorted(prem.items()) if v[0] == 'UNVERIFIED']
            missing = [k for k, v in sorted(prem.items()) if v[0] == 'UNCOVERED']
            if moved:
                entry['moved'] = moved
                changed.append(entry)
            elif unsolved or missing:
                # An UNCOVERED premise is a declaration-completeness gap, NOT a
                # change -- but the row is also NOT attested: verified_at asserts a
                # check that never happened, so it is withheld. Disclosed here.
                if unsolved:
                    entry['unverified'] = unsolved
                if missing:
                    entry['uncovered'] = missing
                uncov.append(entry)
            else:
                verified.append(entry)
                r['verified_at'] = walk_stamp

        # ---- #20: the CONDITIONAL arm -----------------------------------------
        # A `conditionally-upstreamable` row's `condition` is a PREREQUISITE-CHAIN
        # state, so this arm reads the named prerequisite's OWN live issue/PR state
        # and NEVER a surface diff (the reader's header carries the measurement).
        # A prerequisite that has LANDED is the invisible event this arm exists to
        # catch: the row's condition has moved and a LANE owes it a re-declaration.
        for r in cond_rows:
            _refs = prerequisite_refs(r)
            prem = {}
            if not _refs:
                prem['p'] = ('UNCOVERED',
                             'row names no parseable prerequisite ref in `prerequisite`/`condition` '
                             '-- premise (p) cannot be verified at all (declaration gap, not a change)')
            else:
                _landed, _gating, _unread, _parts = [], [], [], []
                for _ref in _refs:
                    _st = get_prerequisite_state(_ref, mock_prereq)
                    if not _st:
                        _unread.append(_ref)
                        _parts.append('%s: state UNREADABLE' % _ref)
                        continue
                    _state = str(_st.get('state') or '').lower()
                    _kind = _st.get('kind') or 'issue'
                    if _state == 'closed':
                        _landed.append(_ref)
                        _parts.append('%s (%s): CLOSED -- prerequisite LANDED' % (_ref, _kind))
                    elif _state == 'open':
                        _gating.append(_ref)
                        _parts.append('%s (%s): OPEN -- still gating' % (_ref, _kind))
                    else:
                        _unread.append(_ref)
                        _parts.append('%s (%s): state=%r not interpretable' % (_ref, _kind, _state))
                _detail = ' | '.join(_parts)
                if _landed:
                    # ANY landed prerequisite surfaces the row. A met SUB-condition
                    # does not make the row portable (the remaining gates may still
                    # hold), so the detail names every ref and its state -- the lane
                    # decides re-declare / re-scope, and the row's own `condition`
                    # may need re-wording to lead with what still gates.
                    prem['p'] = ('CHANGED', 'prerequisite LANDED: ' + _detail)
                elif _unread:
                    prem['p'] = ('UNVERIFIED', 'no readable prerequisite state: ' + _detail)
                else:
                    prem['p'] = ('HOLDS', 'every named prerequisite still OPEN: ' + _detail)

            entry = {'unit': str(r.get('unit')), 'issue': r.get('issue'), 'pr': r.get('pr'),
                     'reason': str(r.get('reason') or ''),
                     'conditional': True,
                     'premises': {k: {'verdict': v[0], 'detail': v[1]} for k, v in sorted(prem.items())}}
            moved = [k for k, v in sorted(prem.items()) if v[0] == 'CHANGED']
            unsolved = [k for k, v in sorted(prem.items()) if v[0] == 'UNVERIFIED']
            missing = [k for k, v in sorted(prem.items()) if v[0] == 'UNCOVERED']
            if moved:
                entry['moved'] = moved
                changed.append(entry)
            elif unsolved or missing:
                if unsolved:
                    entry['unverified'] = unsolved
                if missing:
                    entry['uncovered'] = missing
                uncov.append(entry)
            else:
                verified.append(entry)
                r['verified_at'] = walk_stamp

        # ---- #49: the CLEARANCE arm -------------------------------------------
        # A `dependency-re-expressed` row is neither a disposition nor a surface
        # claim: it asserts that ONE declared blocker is incidental to the port
        # because upstream already implements its substance. Its single premise is
        # that the named upstream object STILL RESOLVES -- the same test the
        # HELD_DEPENDENCY_NOT_UPSTREAM leg applies at check time, re-run here so a
        # clearance that went stale during a sync is REPORTED rather than waiting
        # for whoever happens to check that unit next. A stale clearance is
        # fail-closed by construction (the leg refuses again), so this arm exists
        # for DISCOVERY, not for enforcement.
        clr_rows = [r for r in wrecords
                    if isinstance(r, dict)
                    and oc_claims.manual_record_status(r) == oc_claims.MANUAL_STATUS_DEPENDENCY_RE_EXPRESSED]
        for r in clr_rows:
            _dep, _ref = oc_claims.manual_record_clearance(r)
            prem = {}
            if _dep is None or not _ref:
                prem['d'] = ('UNCOVERED',
                             'row names no parseable blocker/upstream object (%r / %r) -- premise (d) '
                             'cannot be verified, and the leg will NOT clear anything on it'
                             % (r.get('clears_dependency'), r.get('re_expressed_at')))
            else:
                _st, _det = resolve_upstream_refspec(repo_path, _ref, walk_base)
                if _st == 'resolved':
                    prem['d'] = ('HOLDS', 'declared blocker #%d is still re-expressed upstream: %s'
                                 % (_dep, _det))
                elif _st == 'unreadable':
                    prem['d'] = ('UNVERIFIED', 'upstream object could not be read: %s' % _det)
                else:
                    prem['d'] = ('CHANGED', 'the clearance NO LONGER RESOLVES (%s): %s -- the '
                                 'HELD_DEPENDENCY_NOT_UPSTREAM leg refuses this unit again until the '
                                 'row is re-recorded against the moved premise' % (_st, _det))

            entry = {'unit': str(r.get('unit')), 'issue': r.get('issue'), 'pr': r.get('pr'),
                     'reason': str(r.get('reason') or ''),
                     'clearance': {'dependency': _dep, 're_expressed_at': _ref},
                     'premises': {k: {'verdict': v[0], 'detail': v[1]} for k, v in sorted(prem.items())}}
            moved = [k for k, v in sorted(prem.items()) if v[0] == 'CHANGED']
            unsolved = [k for k, v in sorted(prem.items()) if v[0] == 'UNVERIFIED']
            missing = [k for k, v in sorted(prem.items()) if v[0] == 'UNCOVERED']
            if moved:
                entry['moved'] = moved
                changed.append(entry)
            elif unsolved or missing:
                if unsolved:
                    entry['unverified'] = unsolved
                if missing:
                    entry['uncovered'] = missing
                uncov.append(entry)
            else:
                verified.append(entry)
                r['verified_at'] = walk_stamp

        if not no_write and verified:
            with open(registry_file, 'w') as f:
                json.dump(wdata, f, indent=2)

        wsummary = {'open_rows': len(open_rows), 'conditional_rows': len(cond_rows),
                    'clearance_rows': len(clr_rows),
                    'changed': len(changed),
                    'unverified_or_uncovered': len(uncov), 'verified': len(verified),
                    'stamp': walk_stamp, 'wrote': bool(not no_write and verified)}

        if as_json:
            print(json.dumps({'registry': registry_file, 'base': walk_base,
                              'changed': changed, 'unverified_or_uncovered': uncov,
                              'verified': verified, 'summary': wsummary}, indent=2))
        else:
            print('=== #761 step-3 walk: fork-only sync re-verification (%s) ==='
                  % ('dry run; verified_at stamped' if not no_write else 'READ-ONLY (--no-write)'))
            print('registry: %s' % registry_file)
            print('base: %s   OPEN `not-upstreamable` rows: %d' % (walk_base, len(open_rows)))
            if cond_rows:
                print('      + %d `conditionally-upstreamable` row(s) (#20) -- re-verified on their '
                      'named PREREQUISITE\'s live state, never a surface diff' % len(cond_rows))
            if clr_rows:
                print('      + %d `dependency-re-expressed` clearance(s) (#49) -- re-verified by '
                      'RESOLVING the named upstream object, never by re-reading the declaration'
                      % len(clr_rows))
            print('')
            print('CHANGED -- premise moved (%d)' % len(changed))
            for e in changed:
                print('  - unit=%s issue=%s pr=%s%s  premise(s) moved: %s'
                      % (e['unit'], e['issue'], e['pr'],
                         ' [conditional]' if e.get('conditional') else '',
                         ', '.join(e['moved'])))
                for _k in sorted(e['premises']):
                    if e['premises'][_k]['verdict'] == 'CHANGED':
                        print('      (%s) %s' % (_k, e['premises'][_k]['detail']))
                if e['reason']:
                    print('      reason on file: %s' % e['reason'][:200])
                print('      -> disposition (re-declare / re-scope / close) is a LANE decision; this leg never deletes.')
            print('')
            print('UNVERIFIED / UNCOVERED -- not derivable, NOT attested (%d)' % len(uncov))
            for e in uncov:
                print('  - unit=%s issue=%s  unverified: %s'
                      % (e['unit'], e['issue'],
                         ', '.join(e.get('unverified') or e.get('uncovered') or [])))
                for _k in sorted(e['premises']):
                    _v = e['premises'][_k]['verdict']
                    if _v in ('UNVERIFIED', 'UNCOVERED'):
                        print('      (%s) %s' % (_k, e['premises'][_k]['detail']))
            print('')
            print('VERIFIED -- all premises held (%d)%s'
                  % (len(verified), '' if no_write else ' -- verified_at=%s' % walk_stamp))
            for e in verified:
                print('  - unit=%s issue=%s%s' % (e['unit'], e['issue'],
                                                  ' [conditional]' if e.get('conditional') else ''))
                for _k in sorted(e['premises']):
                    print('      (%s) %s' % (_k, e['premises'][_k]['detail']))
            print('')
            print('summary: %d row(s) -- %d CHANGED, %d UNVERIFIED/UNCOVERED, %d VERIFIED%s'
                  % (len(open_rows) + len(cond_rows) + len(clr_rows), len(changed), len(uncov),
                     len(verified), '' if no_write else ' (stamped %s)' % walk_stamp))
            print('         population: %d terminal (`not-upstreamable`) + %d conditional '
                  '(`conditionally-upstreamable`, #20) + %d clearance '
                  '(`dependency-re-expressed`, #49)'
                  % (len(open_rows), len(cond_rows), len(clr_rows)))
            print('         no row deleted: REMOVAL IS FORBIDDEN (harvest.md Phase 7c) -- a reported row is a FINDING, not a deletion.')

        sys.exit(1 if changed else 0)

    elif action in ('scan', 'sync'):
        as_json = '--json' in argv
        commits = get_ahead_commits(repo_path, mock_commits)
    
        unharvested = []
        covered = []
        for c in commits:
            # #369: canonical parse (fork space only, comma multi-refs, explicit
            # `#N` subject fallback). The PR map is keyed by ONE issue, so the
            # pick is deterministic: the lowest number the commit anchors to.
            _refs = oc_claims.commit_issue_refs(c.get('trailer', ''), c.get('subject', ''))
            iss = min(_refs) if _refs else None
        
            pr_info = issue_map.get(iss) if iss else None
            if pr_info:
                c['upstream_pr'] = pr_info['pr']
                c['upstream_state'] = pr_info['state']
                covered.append(c)
            else:
                unharvested.append(c)
            
        summary = {
            'upstream_open_prs': [p for p in pr_entries if p['state'] == 'OPEN'],
            'upstream_merged_prs': [p for p in pr_entries if p['state'] == 'MERGED'],
            'unharvested_commits': unharvested,
            'covered_commits': covered,
            'mapped_issues': len(issue_map)
        }

        if action == 'sync' or (action == 'scan' and registry_file):
            os.makedirs(os.path.dirname(os.path.abspath(registry_file)), exist_ok=True)
            merged = {}
            if os.path.exists(registry_file):
                try:
                    with open(registry_file) as f:
                        loaded = json.load(f)
                    if isinstance(loaded, dict):
                        merged = loaded
                except Exception:
                    merged = {}
            merged['prs'] = prs
            merged['summary'] = summary
            with open(registry_file, 'w') as f:
                json.dump(merged, f, indent=2)

        if as_json:
            print(json.dumps(summary, indent=2))
        else:
            open_prs = summary['upstream_open_prs']
            print(f'=== Upstream In-Flight PRs ({len(open_prs)} open) ===')
            for p in open_prs:
                iss_first = p['issues'][0] if p['issues'] else None
                issues_str = f' [#{iss_first}]' if iss_first is not None else ''
                pr_num = p['pr']
                head_ref = p['head']
                title_part = p['title'][:50]
                print(f'  PR #{pr_num:<4d} {head_ref:<40s}{issues_str} - {title_part}')
        
            print(f'\n=== Ahead Commits Classification ===')
            print(f'  Total Ahead: {len(commits)} commits')
            print(f'  Covered by PRs: {len(covered)} commits')
            print(f'  Unharvested: {len(unharvested)} commits')
        
            if unharvested:
                print('\n=== Unharvested Ahead Candidates (sample) ===')
                for c in unharvested[:10]:
                    c_sha = c['short_sha']
                    c_sub = c['subject'][:65]
                    print(f'  {c_sha} {c_sub}')
        sys.exit(0)


if __name__ == '__main__':
    main()
