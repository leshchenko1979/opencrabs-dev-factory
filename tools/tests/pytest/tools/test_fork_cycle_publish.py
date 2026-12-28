"""``publish_fork_release`` — the fork-cycle bump and the ONE naming offset (#434).

THE DEFECT THIS PINS
    ``fork-cycle`` is the single counter read by BOTH sides from the same sha's
    tree: the carrier workflow computes ``${VER}+fork.$((CYC + 1))`` and this
    library derives the release name through one ``_fork_release_name``. Its only
    WRITER is the publish leg. That leg used to write ``$REPO/fork-cycle``,
    commit it on HEAD and push ``HEAD:main`` ff-only — and HEAD is BEHIND
    ``origin/main`` on any box that has not pulled since the last landing, which
    is the normal state. The push was rejected BY CONSTRUCTION, the leg printed a
    warning and returned 0, and the counter froze at 553 across 49 commits while
    27 releases shared the name ``0.5.4+fork.553``. ``is_newer_release`` cannot
    sequence identical names, so the self-update path could not tell new from old.

    Second defect, same function: the publish leg named the release at offset 0
    while the dispatch leg injected offset 1, so even with a healthy counter the
    release name and the binary version were one cycle apart (the recurrence of
    #162). Both are one derivation now: ``_FORK_CYCLE_OFFSET``.

WHY THIS MODULE EXISTS AT ALL
    The publish leg's only assertions lived in ``tools/tests/deploy-selftest.sh``,
    which runs behind ``oc-swap --selftest`` — a SLOW-tier row of
    ``test_tool_wrappers`` (excluded by the gate's ``-m "not slow"``). So the
    DEFAULT tier had no leg that would have gone red when the counter froze. This
    module sources the library directly: no tool, no carrier, no network, no
    swap — a fixture git repo and a recording ``gh``.

EVERY LEG IS FALSIFIABLE
    ``test_behind_fixture_is_really_behind`` is the positive control for the
    #434 arm: without it the "lands from a behind checkout" assertion would pass
    against a repo that was up to date all along (which is exactly why the bug
    survived — a clone of an up-to-date clone is never behind).
    ``test_bump_failure_is_loud_and_nonzero`` is the negative control for the
    failure path: the pre-fix leg warned and returned 0.
"""

from __future__ import annotations

import re
import subprocess

import pytest

import conftest as cf

VERSION = "0.5.4"
SEED_CYCLE = "352"


def _git(cwd, *args, check=True):
    return subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@t",
         "-c", "commit.gpgsign=false", "-C", str(cwd), *args],
        capture_output=True, text=True, check=check)


def _commit(cwd, msg, files=None, trailers=()):
    for name, body in (files or {}).items():
        (cwd / name).write_text(body)
    _git(cwd, "add", "-A")
    # A second -m is how git writes a trailer paragraph: the blank line it
    # inserts separates the trailers from the subject, so %(trailers) reads
    # them back the way Gate 4 (ci-shared.yml:277) reads them.
    args = ["-m", msg]
    for t in trailers:
        args += ["-m", t]
    _git(cwd, "commit", "-q", *args)


class Fixture:
    """A bare remote, a work repo BEHIND it, and the sha that repo names."""

    def __init__(self, root, seed_cycle=SEED_CYCLE, version=VERSION,
                 seed_trailers=()):
        self.root = root
        self.remote = root / "remote.git"
        self.work = root / "work"
        self.adv = root / "adv"
        for d in (self.remote, self.work, self.adv):
            d.mkdir(parents=True)
        _git(self.remote, "init", "-q", "--bare", "-b", "main")
        _git(self.work, "init", "-q", "-b", "main")
        files = {"Cargo.toml": 'version = "%s"\n' % version}
        if seed_cycle is not None:
            files["fork-cycle"] = "%s\n" % seed_cycle
        _commit(self.work, "seed", files, trailers=seed_trailers)
        self.seed = _git(self.work, "rev-parse", "HEAD").stdout.strip()
        _git(self.work, "remote", "add", "origin", str(self.remote))
        _git(self.work, "push", "-q", "origin", "HEAD:main")
        # A SECOND checkout advances the remote, so `work` is BEHIND it — the
        # normal state of a live box after a landing.
        _git(self.adv, "init", "-q", "-b", "main")
        _git(self.adv, "remote", "add", "origin", str(self.remote))
        _git(self.adv, "fetch", "-q", "origin", "main")
        _git(self.adv, "reset", "-q", "--hard", "origin/main")
        _commit(self.adv, "another landing", {"landing.txt": "another landing\n"})
        _git(self.adv, "push", "-q", "origin", "HEAD:main")
        self.tip = _git(self.adv, "rev-parse", "HEAD").stdout.strip()
        # `work` FETCHES but does not merge: that is the live box's state after a
        # landing (it has origin/main locally, its HEAD is behind it). Without the
        # fetch the tip object does not exist here, so the "is behind" assertion
        # could not be made at all -- and `git push HEAD:main` would still be
        # rejected, so the defect reproduces either way.
        _git(self.work, "fetch", "-q", "origin", "main")

    def remote_counter(self):
        return _git(self.remote, "show", "main:fork-cycle").stdout.strip()

    def remote_main(self):
        return _git(self.remote, "rev-parse", "main").stdout.strip()


# The bash harness: source the library and call the ONE function under test.
# OC_TOOLS_DIR is pinned to THIS tree's tools/ — the library's source-time
# probes resolve the optional sibling libs against it.
_RUNNER = r"""
set -u
. "$OC_TOOLS_DIR/lib/oc-deploy-lib.sh"
publish_fork_release "$1" "$2" telegram "$3" "$4"
echo "PUBLISH_RC=$?"
"""


@pytest.fixture
def publish_leg(state_dir, scratch, gh_stub, tmp_path, run_tool):
    """Callable: ``publish_leg(repo, sha, extra_env=None)`` -> Result.

    The leg is driven ALONE, as ``oc-swap`` drives it (in a subshell, with its
    rc captured): no swap, no seal, no carrier. ``state_dir`` is the pytest
    fixture, so the journal and ledger stay inside this worker's scratch.

    ``gh_stub`` is a FACTORY (conftest:1400) wired into OC_DEPLOY_GH — it must be
    CALLED to exist. Leaving it uncalled leaves the real ``gh`` on PATH, which is
    how this module first went red: the leg published to the live repo instead.
    The stub answers ``release view`` with rc 1, i.e. "neither tag exists yet", the
    first-publish-of-this-sha path, so both release objects are CREATED with
    ``--title`` (the string the naming assertion reads).
    """
    gh = gh_stub(rules=[("release view", "", 1)])
    art = tmp_path / "art"
    art.mkdir()
    (art / "opencrabs").write_bytes(b"v1-artifact")
    (art / "opencrabs").chmod(0o755)
    script = tmp_path / "publish.sh"
    script.write_text(_RUNNER)

    def _call(repo, sha, extra_env=None):
        env = {
            "OC_TOOLS_DIR": str(cf.TOOLS_DIR),
            "OC_DEPLOY_REPO": str(repo),
            "OC_DEPLOY_STATE_DIR": str(state_dir),
            "OC_DEPLOY_FORK": "leshchenko1979/opencrabs",
            "OC_DEPLOY_GH": str(gh),
        }
        env.update(extra_env or {})
        return run_tool(["bash", str(script), sha, "77",
                         str(art / "opencrabs"), str(art)],
                        timeout=120, env=env)

    _call.gh = gh          # the recording stub, for the assertions on argv
    return _call


def _gh_argv_text(gh):
    """Every recorded gh invocation, flattened to one text blob."""
    return "\n".join(" ".join(row) for row in gh.calls())


# ---------------------------------------------------------------------------
# 0. the fixture itself — a control for every arm below
# ---------------------------------------------------------------------------
def test_behind_fixture_is_really_behind(scratch):
    """POSITIVE CONTROL: the work checkout is BEHIND the remote, not up to date.

    The pre-#434 battery never asserted this, so every "the bump landed" leg ran
    against a checkout whose push could succeed — the one condition the defect
    needs was never in the fixture.
    """
    fx = Fixture(scratch.path / "fx-control")
    head = _git(fx.work, "rev-parse", "HEAD").stdout.strip()
    assert head == fx.seed
    assert head != fx.tip, "fixture is not behind: HEAD == remote tip"
    anc = _git(fx.work, "merge-base", "--is-ancestor", head, fx.tip, check=False)
    assert anc.returncode == 0, "fixture HEAD is not an ancestor of the remote tip"
    assert fx.remote_counter() == SEED_CYCLE


# ---------------------------------------------------------------------------
# 1. the naming offset — the second defect of #434
# ---------------------------------------------------------------------------
def test_release_name_uses_the_one_offset(scratch, publish_leg):
    """A tree whose fork-cycle is 352 publishes as ``0.5.4+fork.353``.

    ONE derivation: the dispatch leg injects ``counter+1`` and the publish leg
    must name the release the same number. Pre-fix this leg passed offset 0 and
    the release was ``0.5.4+fork.352`` — one cycle behind the binary it shipped.
    """
    fx = Fixture(scratch.path / "fx-name")
    res = publish_leg(fx.work, fx.seed)
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    text = _gh_argv_text(publish_leg.gh)
    assert ("--title %s+fork.353" % VERSION) in text, \
        "release name is not <version>+fork.<counter+1>:\n%s" % text[:800]
    assert ("%s+fork.352" % VERSION) not in text, \
        "release named at offset 0 (the #162/#434 off-by-one):\n%s" % text[:800]


# ---------------------------------------------------------------------------
# 2. the frozen counter — the first defect of #434
# ---------------------------------------------------------------------------
def test_bump_lands_from_a_behind_checkout(scratch, publish_leg):
    """#434: the bump lands on the remote FROM a behind checkout.

    Pre-fix the leg wrote the file, committed on HEAD and pushed HEAD:main
    ff-only — rejected by construction from a behind checkout — warned and
    returned 0. ``origin/main:fork-cycle`` stayed at 352 forever.
    """
    fx = Fixture(scratch.path / "fx-lands")
    res = publish_leg(fx.work, fx.seed)
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]

    assert fx.remote_counter() == "353", \
        "the bump did NOT land: origin/main:fork-cycle is %r (pre-#434: frozen)" \
        % fx.remote_counter()

    # It must be built ON the remote tip — otherwise it races the next landing.
    parent = _git(fx.remote, "rev-parse", "main^").stdout.strip()
    assert parent == fx.tip, \
        "the bump commit is not a child of the remote tip (parent=%s tip=%s)" \
        % (parent, fx.tip)

    # And this checkout is neither moved nor edited: the TREE is the truth.
    assert _git(fx.work, "rev-parse", "HEAD").stdout.strip() == fx.seed, \
        "the bump moved this checkout's HEAD"
    assert (fx.work / "fork-cycle").read_text().strip() == SEED_CYCLE, \
        "the bump wrote this checkout's worktree fork-cycle (%r) — the counter's " \
        "truth is the tree on origin/main, not a local file" \
        % (fx.work / "fork-cycle").read_text().strip()

    # The commit shape the ship-watch / snap predicates rely on: the bump touches
    # ONLY fork-cycle and its content is a bare integer.
    names = _git(fx.remote, "diff-tree", "--no-commit-id", "--name-only", "-r",
                 "main").stdout.split()
    assert names == ["fork-cycle"], "bump commit touches more than fork-cycle: %r" % names
    assert fx.remote_counter().isdigit()


def test_bump_is_idempotent_on_republish(scratch, publish_leg):
    """A second publish of the same sha must not move the counter again."""
    fx = Fixture(scratch.path / "fx-idem")
    assert "PUBLISH_RC=0" in publish_leg(fx.work, fx.seed).out
    first = fx.remote_main()
    res = publish_leg(fx.work, fx.seed)
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    assert fx.remote_main() == first, "the idempotent republish moved origin/main"
    assert fx.remote_counter() == "353"
    assert "already names 353" in res.combined, \
        "the idempotent skip was silent: %s" % res.combined[-400:]


def test_bump_never_regresses_a_higher_counter(scratch, publish_leg):
    """A remote already AHEAD of this release's cycle must be left alone.

    Nothing in the write path is a force: a bump rebuilt on the tip from a stale
    reading would REGRESS the counter for every release in between. The tip's
    own value is the authority.
    """
    fx = Fixture(scratch.path / "fx-ahead")
    (fx.adv / "fork-cycle").write_text("400\n")
    _git(fx.adv, "add", "-A")
    _git(fx.adv, "commit", "-q", "-m", "a later release bumped the counter")
    _git(fx.adv, "push", "-q", "origin", "HEAD:main")
    res = publish_leg(fx.work, fx.seed)
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    assert fx.remote_counter() == "400", \
        "the bump REGRESSED the counter to %r" % fx.remote_counter()


# ---------------------------------------------------------------------------
# 3. the failure path must be LOUD and non-zero (pre-fix: warn + rc 0)
# ---------------------------------------------------------------------------
def test_bump_failure_is_loud_and_nonzero(scratch, publish_leg):
    """A bump that cannot land says so on stderr and returns non-zero.

    Pre-fix the leg printed ``publish: WARNING -- fork-cycle push rc=1 (commit
    stands locally; next publish will retry)`` and returned 0, so the counter
    froze silently for 49 commits. oc-swap journals the rc as ``publish=rc=N``
    and prints it — a silence there is invisible.
    """
    fx = Fixture(scratch.path / "fx-fail")
    _git(fx.work, "remote", "set-url", "origin", str(scratch.path / "nope.git"))
    res = publish_leg(fx.work, fx.seed)
    assert "publish: ERROR -- fork-cycle bump" in res.combined, \
        "a bump that could not land was not loud: %s" % res.combined[-400:]
    assert "PUBLISH_RC=1" in res.out, \
        "a bump that could not land returned 0 (pre-#434 behaviour): %s" % res.out[-400:]


def test_bump_suppressed_by_nobump(scratch, publish_leg):
    """OC_DEPLOY_NOBUMP=1 leaves the counter alone but still publishes."""
    fx = Fixture(scratch.path / "fx-nobump")
    res = publish_leg(fx.work, fx.seed, extra_env={"OC_DEPLOY_NOBUMP": "1"})
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    assert fx.remote_counter() == SEED_CYCLE, "NOBUMP still bumped the counter"
    assert "cycle bump suppressed" in res.combined


def test_legacy_tree_without_a_counter_skips_the_bump(scratch, publish_leg):
    """A pre-migration tree (no fork-cycle) publishes and skips the bump loudly."""
    fx = Fixture(scratch.path / "fx-legacy", seed_cycle=None)
    res = publish_leg(fx.work, fx.seed)
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    assert "fork-cycle missing" in res.combined, \
        "the no-counter skip was silent: %s" % res.combined[-400:]
    # Nothing was created on the remote: there was no counter to advance.
    assert _git(fx.remote, "show", "main:fork-cycle", check=False).returncode != 0, \
        "the bump created a fork-cycle in a tree that had none"


# ---------------------------------------------------------------------------
# 4. the bump commit's ATTRIBUTION — factory #440 (Gate 4)
# ---------------------------------------------------------------------------
# Gate 4 (ci-shared.yml:277 order-gates, :1043 pre-merge) demands a trailer on
# EVERY commit that lands on main:
#
#     git log -1 --format=%B <sha> | grep -Eq '^Session-Id:[[:space:]]*[0-9a-fA-F-]{36}'
#
# The publish leg's fork-cycle bump IS such a commit (it is pushed straight to
# refs/heads/main) and it was minted with ONE bare `-m`, so EVERY publish redded
# the trunk gate once #434 made the bump land again. The identity is DERIVED --
# never hardcoded, never invented -- by _publish_session_id(): an explicit
# OC_DEPLOY_SESSION_ID, else the ambient OPENCRABS_SESSION_ID, else OC_ACTOR
# (A1b precedence, oc-ship:644-667), else the `Session-Id` trailer of the sha
# being published (the derivation oc-ship:2814 already makes, and the ONLY arm
# that resolves on the fleet: oc-swap runs in a transient systemd unit whose own
# tools.log rows read actor=unknown).
# NOTE: the gate's own predicate is a `grep -E` on the message body and spells
# the whitespace class as `[[:space:]]`; Python's `re` has no POSIX classes and
# reads `[[:space:]]` as a NESTED set, so the same expression is written `\s`
# here. The character set and the {36} quantifier are otherwise identical.
GATE_TRAILER_RE = r"^Session-Id:\s*[0-9a-fA-F-]{36}"
PUB_UUID = "0117dd29-5f4b-4184-9bf4-d19dc74ac266"
ACTOR_UUID = "b6b1f1c0-3d28-4f6e-9a11-7c0e5d2a9f38"


def _bump_body(repo):
    """The message body of the commit now sitting on the remote's main."""
    return _git(repo, "log", "-1", "--format=%B", "main").stdout


def test_bump_carries_the_published_shas_session_id(scratch, publish_leg):
    """#440, the PRODUCTION arm: the trailer is derived from the published sha.

    No session env is set (as on the box), so the only identity in scope is the
    published sha's own trailer. The bump must carry it, in a shape Gate 4
    accepts, without disturbing the bump's diff (oc-ship-watch classifies the
    bump by "diff is exactly fork-cycle, content a bare integer").
    """
    fx = Fixture(scratch.path / "fx-trailer-sha",
                 seed_trailers=("Session-Id: %s" % PUB_UUID,))
    res = publish_leg(fx.work, fx.seed, extra_env={
        "OC_DEPLOY_SESSION_ID": "", "OPENCRABS_SESSION_ID": "", "OC_ACTOR": ""})
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    assert fx.remote_counter() == "353", \
        "the bump did not land: origin/main:fork-cycle is %r" % fx.remote_counter()

    body = _bump_body(fx.remote)
    assert re.search(GATE_TRAILER_RE, body, re.M), \
        "the bump commit carries no Gate-4 Session-Id trailer:\n%s" % body
    assert ("Session-Id: %s" % PUB_UUID) in body, \
        "the trailer is not the published sha's own session (invented?):\n%s" % body
    # A real TRAILER, not merely a line the gate's grep would match.
    trailers = _git(fx.remote, "log", "-1", "--format=%(trailers)", "main").stdout
    assert PUB_UUID in trailers, "git does not read it back as a trailer: %r" % trailers
    # The bump's diff is unchanged: exactly fork-cycle, a bare integer.
    names = _git(fx.remote, "diff-tree", "--no-commit-id", "--name-only", "-r",
                 "main").stdout.split()
    assert names == ["fork-cycle"], "the trailer edit disturbed the bump's diff: %r" % names
    assert fx.remote_counter().isdigit()


def test_bump_trailer_falls_back_to_the_actor_env(scratch, publish_leg):
    """The sha carries no trailer, but OC_ACTOR is in scope -> it is used."""
    fx = Fixture(scratch.path / "fx-trailer-actor")
    res = publish_leg(fx.work, fx.seed,
                      extra_env={"OC_ACTOR": ACTOR_UUID,
                                 "OPENCRABS_SESSION_ID": "",
                                 "OC_DEPLOY_SESSION_ID": ""})
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    assert fx.remote_counter() == "353"
    body = _bump_body(fx.remote)
    assert re.search(GATE_TRAILER_RE, body, re.M), "no trailer:\n%s" % body
    assert ("Session-Id: %s" % ACTOR_UUID) in body, body


def test_bump_trailer_prefers_the_ambient_session_over_the_actor(scratch, publish_leg):
    """A1b precedence: OPENCRABS_SESSION_ID wins over OC_ACTOR (oc-ship:644-667)."""
    fx = Fixture(scratch.path / "fx-trailer-prec")
    res = publish_leg(fx.work, fx.seed,
                      extra_env={"OC_ACTOR": ACTOR_UUID,
                                 "OPENCRABS_SESSION_ID": PUB_UUID,
                                 "OC_DEPLOY_SESSION_ID": ""})
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    body = _bump_body(fx.remote)
    assert ("Session-Id: %s" % PUB_UUID) in body, \
        "the ambient session did not outrank OC_ACTOR:\n%s" % body
    assert ACTOR_UUID not in body, \
        "both identities were written into the trailer block:\n%s" % body


def test_bump_without_any_identity_is_loud_and_still_lands(scratch, publish_leg):
    """NEGATIVE CONTROL: nothing reachable -> WARNING, and the bump STILL lands.

    A frozen counter is the #434 defect and is strictly worse than an
    unattributed commit; and inventing a uuid would be a lie in the record. The
    leg therefore keeps the bump, prints exactly what Gate 4 will say, and
    writes NO Session-Id line.
    """
    fx = Fixture(scratch.path / "fx-trailer-none")
    res = publish_leg(fx.work, fx.seed, extra_env={
        "OC_DEPLOY_SESSION_ID": "", "OPENCRABS_SESSION_ID": "", "OC_ACTOR": ""})
    assert "PUBLISH_RC=0" in res.out, res.combined[-800:]
    assert fx.remote_counter() == "353", \
        "an unresolvable identity froze the counter: %r" % fx.remote_counter()
    assert "publish: WARNING -- fork-cycle bump" in res.err, \
        "the unattributed bump was silent on stderr:\n%s" % res.err[-600:]
    assert "NO Session-Id trailer" in res.err, res.err[-600:]
    assert "Gate 4" in res.err, res.err[-600:]
    body = _bump_body(fx.remote)
    assert not re.search(GATE_TRAILER_RE, body, re.M), \
        "a uuid was INVENTED where none was reachable:\n%s" % body
