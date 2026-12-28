"""factory #434 (part 3) — the SHIP-CHAIN wake must be LEGIBLE on a chat card.

THE MEASURED DEFECT (2026-12-28 12:01:40Z, read off the Telegram card)
    ::

        SHIP-CHAIN : EXITED rc=3
        The chain armed by this lane has STOPPED with rc=3. the work may be landed
        but UNSHIPPED -- deployed.sha carries 07774a9c…, NOT 5d9bedda… -- fork
        checkout dirty — clean before chaining: M fork-cycle This wake exists
        because a settled lane is not resumed by the boot classifier.

    Three things are wrong in that paragraph, and each has a leg below:

    1. ``git status --porcelain`` carries the state in its first TWO COLUMNS
       (``M␠␠fork-cycle`` = index modified, worktree clean). **The card collapses
       consecutive spaces**, so the lane reads ``M fork-cycle`` — byte-identical
       to ``␠M`` (unstaged) and to ``MM`` (both). The columns therefore CANNOT be
       the message: the shape is NAMED in words and the raw rows are not echoed.
       This is why the assertions here collapse whitespace runs BEFORE matching
       (and why one leg forbids the raw row outright): a test that grepped
       ``M  fork-cycle`` would pass while the wake stayed unreadable.
    2. "clean before chaining" is the WRONG remedy for a staged entry: the two
       motions it invites are ``git checkout -- f`` (which DISCARDS the bump)
       and a commit in ``/root/opencrabs`` (REFUSED by the main-checkout
       pre-commit guard — the #434 blocker). The text names the shape and the
       worktree route.
    3. "the chain journal" had no path, "fork checkout" no path, no chain id.
       The wake now carries a HANDLES line: CHAIN, FORK_REPO, journal.

    Line breaks belong at the WAKE TEMPLATE, never inside the die text:
    ``die()`` takes ONE string and ``journal()`` writes ONE line, so a
    multi-line die text would corrupt every journal reader. Two legs assert
    that (``test_die_text_is_one_line`` and the wake's line layout).

    The wake is driven through the REAL ``_chain_wake_arming_lane``, awk-extracted
    from ``tools/ship/oc-ship`` exactly as ``tools/tests/ship-selftest.sh`` does
    and fed a stub notify binary, so the assertions are on the text a LANE
    RECEIVES — not on a copy of the template.
"""

from __future__ import annotations

import os
import re
import subprocess
import sys

import pytest

import conftest as cf

SHIP = cf.TOOLS_DIR / "ship" / "oc-ship"

sys.dont_write_bytecode = True

# A uuid of the shape the wake guard accepts (it refuses a label: a wake
# addressed to nobody is worse than no wake).
LANE_UUID = "11111111-2222-3333-4444-555555555555"


def _collapse(text):
    """What the chat card does to a wake: runs of whitespace become one space."""
    return re.sub(r"\s+", " ", text or "").strip()


def _extract(name):
    """The awk extractor ship-selftest uses: the definition to the first line
    that is exactly ``}``. An empty extract is a FAILURE, never a skip."""
    r = subprocess.run(
        ["awk", "/^%s\\(\\) \\{/{f=1} f{print} f && /^\\}$/{exit}" % name,
         str(SHIP)],
        capture_output=True, text=True, timeout=60)
    body = r.stdout
    assert body, (
        "awk extracted NOTHING for %s — renamed, or its opening line no longer "
        "matches `^%s() {`" % (name, name))
    return body


def _run_extracted(name, args, env_extra=None, stdin_text=None, needs=()):
    """eval the extracted function in a ``set -u`` bash (as ship-selftest does)
    and CALL it.

    ``needs`` extracts and evals OTHER top-level helpers first: awk pulls out
    exactly one function, so a caller that reaches a second one (the die text
    calls ``fork_dirty_shape``) would run with it UNBOUND and silently classify
    every row as ``other``. That is a fixture bug that reads like a tool bug.
    """
    body = "\n".join([_extract(d) for d in needs] + [_extract(name)])
    env = dict(os.environ)
    env["TOOLS_DIR"] = str(cf.TOOLS_DIR)
    if env_extra:
        env.update({k: str(v) for k, v in env_extra.items()})
    return subprocess.run(
        ["bash", "-us", "-c",
         'eval "$1"; shift; %s "$@"' % name, "_", body, *args],
        capture_output=True, text=True, timeout=120, env=env,
        input=stdin_text)


def _die_text(rows, **kw):
    """Drive the REAL die-text formatter over ``rows`` (shaper bound too)."""
    return _run_extracted("fork_dirty_die_text", [rows],
                          needs=("fork_dirty_shape",), **kw)


# =============================================================================
# 1. fork_dirty_shape — the two porcelain columns, in WORDS
# =============================================================================
SHAPE_CASES = [
    # (porcelain row, expected class)
    ("M  fork-cycle", "staged-only"),    # X=M, Y=' ' — index modified
    ("A  added.txt", "staged-only"),     # a staged add is the same half-commit
    ("D  gone.txt", "staged-only"),      # a staged delete too
    ("R  old.txt -> new.txt", "staged-only"),
    (" M base.txt", "unstaged-only"),    # X=' ', Y=M — worktree edit only
    (" D base.txt", "unstaged-only"),
    ("MM both.txt", "both"),             # each column carries a change
    ("AM both.txt", "both"),
    ("UU conflict.txt", "both"),         # unmerged: both index and worktree
    ("?? untracked.txt", "untracked"),   # nothing tracked yet
    ("", "other"),                       # no row at all
    ("M", "other"),                      # truncated: no second column to read
]


@pytest.mark.parametrize("row,want", SHAPE_CASES,
                         ids=["%s" % (c[0] or "empty") for c in SHAPE_CASES])
def test_dirty_shape_labels_the_porcelain_columns(row, want):
    """The four classes the brief names, plus the edges.

    MUTANT KILLED: key the class on the row's SPACES (e.g. ``*"  "*``) or on the
    first letter alone — ``MM f`` and ``M  f`` both start with M, and the second
    case turns RED. A reader that looked at the collapsed text instead of the
    columns cannot tell ``M  f`` from `` M f`` at all.
    """
    r = _run_extracted("fork_dirty_shape", [row])
    assert r.returncode == 0, r.stderr[-500:]
    assert r.stdout == want, (
        "row %r classified as %r, want %r — the two columns are X=%r Y=%r"
        % (row, r.stdout, want, row[:1], row[1:2]))


# =============================================================================
# 2. fork_dirty_die_text — the message a lane actually reads
# =============================================================================
def test_die_text_still_carries_the_pinned_substring():
    """The CONTROL that keeps the two pinned predicates honest.

    ``tools/tests/pytest/infra/test_chain_predicates.py:255`` and
    ``tools/tests/ship-selftest.sh:1064`` both feed the string
    ``fork checkout dirty`` IN and expect ``PRECONDITION``. Neither may be
    edited (the brief says so), so the die text must still contain it.
    """
    r = _die_text("M  fork-cycle")
    assert r.returncode == 0, r.stderr[-500:]
    assert "fork checkout dirty" in r.stdout
    # ...and it is the class the classifier names, rc 3 = precondition.
    cls = subprocess.run(
        [sys.executable, str(cf.TOOLS_DIR / "lib" / "oc_chain_predicates.py"),
         "chain_refusal_class", "3", r.stdout],
        capture_output=True, text=True, timeout=60)
    assert cls.stdout == "PRECONDITION", cls.stdout


def test_die_text_is_one_line():
    """`die()` takes ONE string and `journal()` writes ONE line.

    MUTANT KILLED: put the state and the cause on separate lines INSIDE the die
    text — the journal row is then split across two rows, corrupting all four
    journal readers.
    """
    rows = "M  fork-cycle\n M base.txt\nMM both.txt\n?? new.txt"
    r = _die_text(rows)
    assert r.returncode == 0, r.stderr[-500:]
    assert "\n" not in r.stdout, (
        "the die text carries a newline — journal() writes ONE line:\n%s"
        % r.stdout)


STAGED_ONLY = "M  fork-cycle"


def test_die_text_names_the_shape_in_words_and_not_the_columns():
    """THE BUG. The card collapses space runs, so the raw row cannot be the
    message: ``M  fork-cycle`` renders as ``M fork-cycle``, byte-identical to
    what `` M fork-cycle`` and ``MM fork-cycle`` would render as.

    Asserted BOTH ways:
      * the LABEL WORDS survive a whitespace collapse (that is all the lane
        actually receives);
      * the raw row is NOT in the text at all (a message that echoed it is the
        one this issue measured, and it stays unreadable).
    """
    r = _die_text(STAGED_ONLY)
    assert r.returncode == 0, r.stderr[-500:]
    msg = r.stdout
    collapsed = _collapse(msg)
    assert "STAGED-ONLY" in collapsed, (
        "after the card's whitespace collapse the lane cannot read the shape:\n"
        "%s" % collapsed)
    assert "fork-cycle" in collapsed, (
        "the entry's PATH went missing — the lane cannot tell WHICH file:\n%s"
        % collapsed)
    assert "M  fork-cycle" not in msg, (
        "the raw porcelain row is echoed — it collapses to `M fork-cycle` on "
        "the card and is indistinguishable from ` M` / `MM`:\n%s" % msg)
    # the misdiagnosis that would pass on an unstaged-only row is forbidden
    assert "UNSTAGED-ONLY" not in collapsed, (
        "a staged-only entry was ALSO called unstaged-only:\n%s" % collapsed)


def test_die_text_labels_each_class_distinctly():
    """One row per class at once: each label present, and each carrying its own
    path — so a reader can act per entry instead of guessing at one blob."""
    rows = "M  staged.txt\n M unstaged.txt\nMM both.txt\n?? new.txt"
    r = _die_text(rows)
    assert r.returncode == 0, r.stderr[-500:]
    c = _collapse(r.stdout)
    for label, path in (("STAGED-ONLY", "staged.txt"),
                        ("UNSTAGED-ONLY", "unstaged.txt"),
                        ("BOTH", "both.txt"),
                        ("UNTRACKED", "new.txt")):
        assert label in c, "class %s not named in:\n%s" % (label, c)
        assert path in c, "path %s not named in:\n%s" % (path, c)
    # and the classes are told APART — the label must sit beside its own path,
    # not four labels in one list. `STAGED-ONLY: staged.txt` reads either way
    # after collapse; the ORDER is the contract here.
    assert re.search(r"STAGED-ONLY: staged\.txt", c), c
    assert re.search(r"BOTH: both\.txt", c), c


def test_die_text_no_longer_says_clean_before_chaining():
    """The WRONG remedy, forbidden by name.

    MUTANT KILLED: keep the old sentence and merely append a label — the text
    still invites ``git checkout -- fork-cycle``, which DISCARDS the staged
    bump the whole issue is about.
    """
    r = _die_text(STAGED_ONLY)
    msg = r.stdout
    assert "clean before chaining" not in msg, msg
    assert "git checkout --" in msg, (
        "the staged-only remedy must NAME the discard it forbids:\n%s" % msg)
    assert "DISCARD" in _collapse(msg), (
        "the `git checkout -- <path>` remedy must say it DISCARDS:\n%s" % msg)
    assert "worktree" in _collapse(msg), (
        "the text must name the worktree route — the main checkout refuses a "
        "commit (pre-commit guard, #434):\n%s" % msg)


def test_die_text_untracked_only_does_not_claim_a_staged_change():
    """The remedy is PER CLASS: an untracked row never mentions a staged bump,
    and never asks for the worktree route that exists for a staged one."""
    r = _die_text("?? scratch.txt")
    assert r.returncode == 0, r.stderr[-500:]
    c = _collapse(r.stdout)
    assert "UNTRACKED" in c, c
    assert "STAGED-ONLY" not in c, c
    assert "worktree add" not in c, (
        "an untracked file needs no worktree commit route:\n%s" % c)


def test_die_text_stops_at_five_rows_but_says_how_many_more():
    """`head -5` of the rows was the old shape; the count must not lie about the
    rest. A silent truncation reads as "the checkout has five dirty files"."""
    rows = "\n".join("M  f%d" % i for i in range(1, 9))
    r = _die_text(rows)
    assert r.returncode == 0, r.stderr[-500:]
    c = _collapse(r.stdout)
    assert "f5" in c and "f6" not in c, (
        "the five-row cap moved:\n%s" % c)
    assert "+3 more" in c, (
        "the text must SAY how many entries it did not list:\n%s" % c)


def test_die_text_handles_an_empty_porcelain_read():
    """Defense: an empty read reaching the formatter is UNREADABLE, never
    "clean" — a message that said clean while the caller refused would make the
    lane hunt a phantom."""
    r = _die_text("")
    assert r.returncode == 0, r.stderr[-500:]
    c = _collapse(r.stdout)
    assert "fork checkout dirty" in c, c
    assert "UNREADABLE" in c, c
    assert "clean before chaining" not in c, c


# =============================================================================
# 3. THE WIRE: oc-ship's rc-3 pre-flight, end to end
# =============================================================================
def _run_ship_preflight(run_tool, fork, state, **extra):
    """Drive the real oc-ship to its dirty-checkout pre-flight.

    ``OC_SHIPCHAIN_DETACHED=1`` is REQUIRED (without it the chain re-execs under
    systemd-run and the die text never reaches this process). Same seam as
    ``tools/tests/pytest/tools/test_verify_trio.py``'s STALE-TOOLS legs.
    """
    env = {
        "OC_SHIPCHAIN_DETACHED": "1",
        "OC_DEV_STATE": str(state),
        "OC_DEPLOY_STATE_DIR": str(state),
        "OC_LEDGER": "",
        "OC_FORK_REPO": str(fork),
        "OC_SHIPCHAIN_FREEZE_OVERRIDE": "1",
    }
    env.update(extra)
    return run_tool(
        ["bash", str(cf.tool_path("oc-ship")),
         "--sha", "a" * 40, "--branch", "feat", "--dry-run"],
        timeout=120, env=env)


def test_dirty_checkout_dies_rc3_with_the_label_words(run_tool, git_repo,
                                                      tmp_path):
    """The whole path: a real staged change in a real checkout → rc 3 → the text
    the lane reads names STAGED-ONLY, after a whitespace collapse.

    MUTANT KILLED: the pre-flight back at `die "fork checkout dirty — clean
    before chaining: $(… | head -5)"` — the label words vanish and this reddens.
    """
    fork = git_repo(name="forkdirty")
    (fork.path / "fork-cycle").write_text("554\n")
    fork.git("add", "-A")
    state = tmp_path / "state"
    state.mkdir()

    res = _run_ship_preflight(run_tool, fork.path, state)

    assert res.rc == 3, "want rc 3 (PRECONDITION), got %s:\n%s" % (
        res.rc, res.combined[-1500:])
    combined = _collapse(res.combined)
    assert "fork checkout dirty" in combined, combined[-1500:]
    assert "STAGED-ONLY" in combined, (
        "the pre-flight text does not name the shape in words:\n%s"
        % combined[-1500:])
    assert "fork-cycle" in combined, combined[-1500:]
    assert "M  fork-cycle" not in res.combined, (
        "the raw porcelain row is echoed and collapses to `M fork-cycle` — "
        "indistinguishable from an unstaged edit on the card")


def test_clean_checkout_is_not_refused(run_tool, git_repo, tmp_path):
    """NEGATIVE CONTROL: the same fixture, clean, must NOT emit the dirty text.
    Without this a check that refused every checkout would pass the leg above."""
    fork = git_repo(name="forkclean")
    state = tmp_path / "state2"
    state.mkdir()
    res = _run_ship_preflight(run_tool, fork.path, state)
    assert "fork checkout dirty" not in res.combined, (
        "a clean checkout was called dirty:\n%s" % res.combined[-1500:])


# =============================================================================
# 4. The wake template — STATE / CAUSE / HANDLES on their own lines
# =============================================================================
def _wake(state_dir, tmp_path, wake_log, needs=("chain_remedy",), **extra):
    """Run the REAL `_chain_wake_arming_lane` with a stub notify binary.

    ``needs`` binds ``chain_remedy`` — the rc legend the wake falls back to
    when the chain died without a die text. Without it the template's own last
    resort fires instead, and a leg that meant to exercise the LEGEND would be
    exercising the fallback (tests that want the fallback pass ``needs=()``).

    Every state-dir variable the journal handle can key on is pinned to the same
    scratch dir: the harness's own autouse ``state_dir`` fixture exports
    OC_DEPLOY_STATE_DIR, which OUTRANKS a bare STATE_DIR in the writer's
    precedence — so a fixture that set only STATE_DIR would assert a path the
    wake was right not to name.
    """
    stub = tmp_path / "bin" / "opencrabs"
    stub.parent.mkdir(parents=True, exist_ok=True)
    stub.write_text('#!/usr/bin/env bash\n'
                    'echo "NOTIFY-CALLED: $*" >> "${WAKELOG:-/dev/null}"\n'
                    'exit 0\n')
    stub.chmod(0o755)
    env = {
        "TOOLS_DIR": str(cf.TOOLS_DIR),
        "STATE_DIR": str(state_dir),
        "OC_DEV_STATE": str(state_dir),
        "OC_DEPLOY_STATE_DIR": str(state_dir),
        "OC_LEDGER": "",
        "OC_SHIPCHAIN_LEDGER": "",
        "SHA": "5d9bedda00000000000000000000000000000000",
        "CHAIN": "CHAIN-434-wake",
        "FORK_REPO": "/root/opencrabs",
        "OPENCRABS_SESSION_ID": LANE_UUID,
        "OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST": "1",
        "OC_SHIPCHAIN_SELFTEST": "0",
        "OC_NOTIFY_BIN": str(stub),
        "WAKELOG": str(wake_log),
        "CHAIN_INTENT": "1",
    }
    env.update({k: str(v) for k, v in extra.items()})
    body = "\n".join([_extract(n) for n in needs]
                      + [_extract("_chain_wake_arming_lane")])
    rc = subprocess.run(
        ["bash", "-us", "-c",
         'eval "$1"; shift; CHAIN_INTENT=1 _chain_wake_arming_lane 3',
         "_", body],
        capture_output=True, text=True, timeout=120, env={**os.environ, **env})
    log = wake_log.read_text() if wake_log.exists() else ""
    return rc, log


def _body_of(log):
    """The notify stub writes one `NOTIFY-CALLED: <argv…>` blob; the body is
    everything after the `--text ` option."""
    assert "NOTIFY-CALLED:" in log, "the wake never fired:\n%s" % log
    idx = log.index("--text ") + len("--text ")
    return log[idx:]


def test_wake_puts_state_cause_and_handles_on_their_own_lines(tmp_path):
    """The wake is READ on a card that collapses spaces; the em-dash inside the
    STATE sentence and the ` -- ` that used to separate state from cause cannot
    be told apart once they share a line. Each field gets its own line, with
    its label at column 0.

    MUTANT KILLED: back to the single paragraph — no `\nCAUSE: ` and this
    reddens.
    """
    state = tmp_path / "state"
    state.mkdir()
    _rc, log = _wake(state, tmp_path, tmp_path / "wake.log",
                     CHAIN_DIE_MSG="fork checkout dirty — STAGED-ONLY: fork-cycle")
    body = _body_of(log)
    lines = body.split("\n")
    assert lines[0].startswith("STATE: "), (
        "the first line is not the STATE field:\n%s" % body)
    assert any(ln.startswith("CAUSE: ") for ln in lines), (
        "no CAUSE line at column 0:\n%s" % body)
    assert any(ln.startswith("HANDLES: ") for ln in lines), (
        "no HANDLES line at column 0:\n%s" % body)
    # the die text IS the cause — #55: the chain's own words beat the legend
    cause = [ln for ln in lines if ln.startswith("CAUSE: ")][0]
    assert "fork checkout dirty — STAGED-ONLY: fork-cycle" in cause, cause
    assert "the chain armed by this lane has STOPPED" not in body, (
        "the old single-paragraph preamble is back:\n%s" % body)


def test_wake_handles_line_names_chain_fork_repo_and_journal(tmp_path):
    """Defect 3: "the chain journal" with no path, "fork checkout" with no path.
    The HANDLES line carries all three addresses."""
    state = tmp_path / "state"
    state.mkdir()
    _rc, log = _wake(state, tmp_path, tmp_path / "wake.log",
                     CHAIN="CHAIN-434-handles",
                     FORK_REPO="/tmp/some-fork-checkout")
    body = _body_of(log)
    handles = [ln for ln in body.split("\n") if ln.startswith("HANDLES: ")][0]
    c = _collapse(handles)
    assert "CHAIN=CHAIN-434-handles" in c, handles
    assert "FORK_REPO=/tmp/some-fork-checkout" in c, handles
    assert "journal=" in c, handles
    assert str(state / "events.jsonl") in c, (
        "journal= must resolve to the file journal() writes, and here that is "
        "the state dir's events.jsonl:\n%s" % handles)


def test_wake_journal_handle_follows_the_writer_precedence(tmp_path):
    """`journal()` writes to $OC_SHIPCHAIN_LEDGER when set, else stamps through
    oc-ledger, whose parse_global resolves $OC_LEDGER first. A wake that named
    a different file than the writer used would send the lane to a dead end."""
    state = tmp_path / "state"
    state.mkdir()
    pinned = tmp_path / "pinned-ledger.jsonl"
    _rc, log = _wake(state, tmp_path, tmp_path / "wake.log",
                     OC_SHIPCHAIN_LEDGER=str(pinned))
    handles = [ln for ln in _body_of(log).split("\n")
               if ln.startswith("HANDLES: ")][0]
    assert "journal=%s" % pinned in _collapse(handles), handles

    # OC_LEDGER is the oc-ledger layer's own first precedence
    ledger = tmp_path / "oc-ledger.jsonl"
    _rc2, log2 = _wake(state, tmp_path, tmp_path / "wake2.log",
                       OC_LEDGER=str(ledger))
    handles2 = [ln for ln in _body_of(log2).split("\n")
                if ln.startswith("HANDLES: ")][0]
    assert "journal=%s" % ledger in _collapse(handles2), handles2


def test_wake_collapsed_text_still_reads_as_three_labelled_fields(tmp_path):
    """The card's OWN transformation applied to the whole wake: after collapsing
    whitespace runs the three labels must still be present and each beside its
    own content — that is the only form a lane ever sees."""
    state = tmp_path / "state"
    state.mkdir()
    _rc, log = _wake(state, tmp_path, tmp_path / "wake.log",
                     CHAIN_DIE_MSG="fork checkout dirty — STAGED-ONLY: fork-cycle")
    body = _body_of(log)
    # collapse line-wise: the collapse is per line on a card, and the newlines
    # are the one thing it preserves
    collapsed = " ".join(_collapse(ln) for ln in body.split("\n"))
    for needle in ("STATE: the work may be landed but UNSHIPPED",
                   "CAUSE: fork checkout dirty",
                   "HANDLES: CHAIN=CHAIN-434-wake"):
        assert needle in collapsed, (
            "after collapse %r is not readable:\n%s" % (needle, collapsed))


def test_wake_still_carries_the_settled_lane_sentence_and_rearm_note(tmp_path):
    """The reflow must not drop the two sentences the selftest pins by
    substring (``This wake exists because a settled lane …`` and the #78
    spent-budget note), nor the legend fallback when no die text exists."""
    state = tmp_path / "state"
    state.mkdir()
    _rc, log = _wake(state, tmp_path, tmp_path / "wake.log",
                     CHAIN_DIE_MSG="sentinel-die-text",
                     OC_SHIPCHAIN_REARM_ATTEMPT="1",
                     OC_SHIPCHAIN_REARM_MAX="1")
    body = _body_of(log)
    assert "This wake exists because a settled lane is not resumed by the boot " \
           "classifier." in body, body
    assert "already RE-ARMED 1 time(s) in-tool (budget 1)" in body, body
    assert "the cause is NOT transient" in body, body
    # #55: the die text wins over the legend, and the legend's own marker is
    # absent when a die text exists
    assert "its own message is unavailable" not in body, body

    # ...and with NO die text the LEGEND is the fallback, on the CAUSE line
    _rc2, log2 = _wake(state, tmp_path, tmp_path / "wake2.log")
    body2 = _body_of(log2)
    cause2 = [ln for ln in body2.split("\n") if ln.startswith("CAUSE: ")][0]
    assert "a PRECONDITION refused before any gate ran" in cause2, (
        "rc 3 with no die text must carry the rc-3 legend on CAUSE:\n%s"
        % cause2)

    # ...and when even the legend is unavailable (chain_remedy unbound: the
    # module failed to load), the template's own last resort keeps the lane
    # pointed at the journal rather than emitting an EMPTY `CAUSE: `.
    _rc3, log3 = _wake(state, tmp_path, tmp_path / "wake3.log", needs=())
    cause3 = [ln for ln in _body_of(log3).split("\n")
              if ln.startswith("CAUSE: ")][0]
    assert "chain journal" in cause3 and "re-arming" in cause3, cause3


def test_preflight_rc3_wake_still_says_nothing_was_dispatched(tmp_path):
    """The #138 arm the selftest pins: rc 3 is PRE-FLIGHT, so the STATE line
    must carry the "nothing was dispatched" half when the marker already held
    this sha — and must not call it POST-SWAP."""
    state = tmp_path / "state"
    state.mkdir()
    (state / "deployed.sha").write_text("5d9bedda0000000000000000000000000000"
                                        "0000\n")
    _rc, log = _wake(state, tmp_path, tmp_path / "wake.log")
    body = _body_of(log)
    state_line = [ln for ln in body.split("\n")
                  if ln.startswith("STATE: ")][0]
    assert "PRE-FLIGHT refused" in state_line, state_line
    assert "nothing was dispatched" in state_line, state_line
    assert "POST-SWAP" not in state_line, state_line
