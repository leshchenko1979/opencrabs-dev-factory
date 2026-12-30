#!/usr/bin/env bash
# =============================================================================
# ship-selftest.sh — the BODY of `oc-ship --selftest`, moved VERBATIM
# (one assertion adapted, see below).
#
# SOURCED at top level by the SELFTEST_MODE=2 arm of tools/ship/oc-ship.
# It used to be `eval "$(sed -n '/^selftest_impl()/,/^}$/p' "$SELF")"` — a
# function text-scraped out of its own file, which CANNOT work once the body
# lives elsewhere: the scrape matches nothing and the suite silently runs ZERO
# arms while exiting 0. A source is the honest form of the same thing.
#
# Globals (T, PASS, FAIL) and ok()/bad() are top-level here exactly as they were
# top-level inside the eval'd function, so semantics are unchanged.
#
# THE ONE ADAPTED ASSERTION: arm `wt69-no-gitdir-proxy` computed a `prod_end`
# line by grepping `^selftest_impl()` in $SELF, to scan production code while
# skipping the selftest body. The body is no longer in $SELF, so $SELF is now
# entirely production code and prod_end is the whole file. The NEGATIVE CONTROL
# beside it is unchanged, so the scanner is still shown able to fire.
# =============================================================================
  set -u
  T="$(mktemp -d)"
  # ---- #196 Leg 1: A HELD LOCK IS NOT A DEFECT IN THE TREE UNDER TEST ------
  # Two arms in this suite assert on $T/state/state-gc.lock, the lock the
  # background `git gc --auto` (#177) inherits. Both used to answer their
  # question with a FIXED, SHORT bound -- `flock -w 5` for the reaper, and a
  # 2 s window for the fixture's own holder to acquire. That is a claim about
  # HOST SPEED, not about the code: the live state-gc.log records a 26 s gc on
  # this box (2026-11-26T15:03:51Z) against 0-3 s idle, so a concurrent battery
  # or any load spike reddened a CORRECT tree. Reproduced deterministically
  # 2026-11-29 by shimming `git gc` to sleep 8 s: the same tree, 497 passed /
  # 0 failed, becomes `FAIL state-gc-bg-reaped (still holding state-gc.lock)` --
  # the gc HAD launched correctly and would have finished.
  #
  # The bound now WAITS ON THE EVENT instead of on the clock, and the wait is
  # ATTRIBUTED instead of silent. The background gc stamps its own pid at
  # $T/state/state-gc.pid and removes it on exit, so "still running" is
  # observable rather than guessed:
  #   * lock free                          -> ok   (the gc reaped it)
  #   * our gc child still alive at budget -> SKIP (host-bound; named, never a pass)
  #   * lock held, our gc child GONE       -> FAIL (a leaked fd: a real defect)
  # A foreign holder is likewise a FAIL, not a skip: this fixture pins
  # OC_DEPLOY_STATE_DIR="$T/state", so nothing outside the suite owns that lock,
  # and an unexplained holder is exactly the leak the arm exists to catch.
  SKIP=0
  skip() { SKIP=$((SKIP+1)); echo "skip $1"; }
  _gc_child_pid() {   # the background gc THIS fixture launched, "" when none
    local p=""
    [ -f "$T/state/state-gc.pid" ] && p="$(tr -dc '0-9' < "$T/state/state-gc.pid" 2>/dev/null)"
    case "${p:-}" in ''|*[!0-9]*) printf '%s' "" ;; *) printf '%s' "$p" ;; esac
  }
  # _gc_reaped_wait <budget-secs> [<pid captured at launch>]
  #   0 the lock is FREE (the gc reaped it)
  #   3 our OWN gc child is still running at the budget (HOST-BOUND -> SKIP)
  #   4 the lock is held and our child is GONE (a leak -> FAIL)
  # The budget is sized on the LOADED figure (26 s measured), never the quiet
  # one. A healthy run pays nothing: the first probe succeeds and returns.
  _gc_reaped_wait() {
    local budget="${1:-90}" known="${2:-}" start now pid
    start="$(date +%s)"
    while :; do
      if flock -w 1 "$T/state/state-gc.lock" true 2>/dev/null; then return 0; fi
      now="$(date +%s)"
      [ $((now - start)) -ge "$budget" ] && break
      sleep 0.5
    done
    pid="$(_gc_child_pid)"
    [ -z "$pid" ] && [ -n "$known" ] && kill -0 "$known" 2>/dev/null && pid="$known"
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      printf 'state-gc child pid %s still running after %ss (host-bound)' \
        "$pid" "$(( $(date +%s) - start ))"
      return 3
    fi
    printf 'state-gc.lock held by a process this selftest did not launch (our gc child pid=%s is gone)' \
      "${pid:-none}"
    return 4
  }
  _reap_state_gc() {
    # #177/#196: a background `git gc --auto` in $T/state must finish before the
    # suite deletes the fixture tree. The fixed 5 s bound truncated silently and
    # then deleted the repo out from under a live gc on a loaded box; wait on
    # the child's own exit instead, and never delete a repo a live gc is using.
    [ -d "$T/state" ] || return 0
    local pid; pid="$(_gc_child_pid)"
    if [ -n "$pid" ]; then
      local _w=0
      while [ "$_w" -lt 120 ] && kill -0 "$pid" 2>/dev/null; do sleep 0.5; _w=$((_w+1)); done
      kill -0 "$pid" 2>/dev/null && return 0   # still running: leave the tree alone
    fi
    flock -w 10 "$T/state/state-gc.lock" true 2>/dev/null || true
    return 0
  }
  trap '_reap_state_gc; rm -rf "$T"' EXIT
  export OC_SHIPCHAIN_LOG="$T/detach-default.log"
  PASS=0; FAIL=0
  # The owning session the fixture commits declare via a Session-Id trailer —
  # the same trailer every editor commit carries (SKILL.md §Session-notify
  # loop). Test 12 proves oc-ship defaults OC_ACTOR from it.
  FIXTURE_SESSION="aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
  # The identity the WAKE fixture lends the chain through the ENVIRONMENT. A
  # selftest must never read the CALLER's identity: the retired shell battery
  # exported OC_ACTOR="test-runner" (label-shaped by design) and no
  # OPENCRABS_SESSION_ID, so an ambient read made the wake legs assert the
  # LAUNCHER rather than the mechanism -- and a BARE ambient expansion under
  # set -u aborted the whole selftest, dropping 84 of 194 legs behind one
  # unbound-variable line (#667). The legs lend their own uuid and assert THAT.
  LEG_UUID="11111111-2222-3333-4444-555555555555"
  ok()   { PASS=$((PASS+1)); echo "ok $1"; }
  bad()  { FAIL=$((FAIL+1)); echo "FAIL $1"; }
  check_rc() { [ "$2" = "$3" ] && ok "$1 (rc=$2)" || bad "$1 (want rc=$3 got $2)"; }

  # fixture fork repo: bare origin + clone with main
  git init -q --bare "$T/origin.git"
  git init -q "$T/clone"
  git -C "$T/clone" config user.email t@t; git -C "$T/clone" config user.name t
  echo base > "$T/clone/base.txt"
  # #20 fixtures: README.md IS include_str!'d from src/lib.rs (so a commit
  # touching it changes compiled output and MUST gate), while ONTOLOGY.md is
  # reached by nothing (so a commit touching only it may skip). The skip
  # predicate must separate these two; that separation is the whole point.
  mkdir -p "$T/clone/src/docs/reference/templates"
  printf 'pub const A: &str = include_str!("../README.md");\npub const B: &str = include_str!("docs/reference/templates/AGENTS.md");\n' > "$T/clone/src/lib.rs"
  printf '# agents\n' > "$T/clone/src/docs/reference/templates/AGENTS.md"
  printf '# readme\n' > "$T/clone/README.md"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm base
  git -C "$T/clone" branch -M main
  git -C "$T/clone" remote add origin "$T/origin.git"
  git -C "$T/clone" push -q origin main
  git -C "$T/clone" checkout -qb feat
  echo feat > "$T/clone/feat.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm feat --trailer "Session-Id: $FIXTURE_SESSION"
  FSHA="$(git -C "$T/clone" rev-parse HEAD)"
  # #158: the sha under test, for fake gates that must write a receipt naming
  # what the chain ships rather than whatever the fixture clone's HEAD is.
  printf '%s\n' "$FSHA" > "$T/ship-sha"
  # The remote-branch pre-flight (defect fix 2026-09-11) requires $BRANCH to
  # exist on the fork remote, because LEG1's gate needs it there. Every test
  # below chains --branch feat, so feat MUST be pushed or they all die rc 3 at
  # pre-flight. Without this push the pre-flight had no fixture and test 1's
  # unguarded `OUT="$(run_chain ...)"` made `set -e` abort the entire selftest
  # silently — rc 3, ZERO output, not one assertion printed. Fixture push and
  # the pre-flight assertions at the end of this function land together for
  # exactly that reason.
  git -C "$T/clone" push -q origin feat
  # A deliberately UNPUSHED branch: the pre-flight's own fixture.
  git -C "$T/clone" checkout -qb unpushed-fixture
  echo u > "$T/clone/u.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm u
  USHA="$(git -C "$T/clone" rev-parse HEAD)"
  # #20 fixtures (the docs-only ONTOLOGY.md branch and the compiled README.md
  # branch) are built INSIDE test 20, not here. An earlier test force-pushes
  # onto origin/main (diverge, then feat), so a branch cut from the ORIGINAL
  # main stops being a descendant of the clone's main and LEG3 dies rc 5 NON-FF
  # before a single gate assertion can run — the first run of this block failed
  # exactly that way. Building them at the point of use keeps them
  # fast-forwardable against whatever origin/main has become by then.
  # fixture "fork checkout" = clone back on main
  git -C "$T/clone" checkout -q main

  # fake binaries
  cat > "$T/fake-prchecks" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "${FAKE_PRCHECKS_LOG:-/dev/null}"
# #21: optional gate latency, so the cgroup-detach survival test has a window
# to kill inside. Unset for every other test -> byte-identical behaviour.
[ -n "${FAKE_SLOW_GATE:-}" ] && sleep "$FAKE_SLOW_GATE"
# #92: CANCELLED-superseded, emitted in prchecks' OWN line shape
# (oc-gate:2134) so the capture is exercised against the real format
# rather than a convenient one -- including the REARM_HINT appended to the
# SAME line, which is where the phrase `superseding run:` occurs a second
# time. That second occurrence is `resume superseding run: oc-gate
# resume <id>`: non-digit text sits between the colon and the number, so it
# cannot match the capture pattern. The fixture therefore reproduces the
# real shape and does NOT claim to exercise `head -1`, which is defensive
# (see the capture site's comment).
if [ "${FAKE_GATE:-green}" = "infra6" ]; then
  printf 'oc-gate: VERDICT RED (infra) -- the gate run was cancelled by a superseding run\n'
  printf '  superseding run: 222 -- https://example.invalid/runs/222 (re-arm: oc-gate abc --wait 600 — or resume superseding run: oc-gate resume 222 --wait 600)\n'
  exit 6
fi
# green unless FAKE_GATE=red
[ "${FAKE_GATE:-green}" = "red" ] && exit 3
# #158: the REAL gate announces the run it adopted (`oc-gate: adopted run=<id>`)
# and persists a receipt naming what it verified (#157). oc-ship's LEG1 now
# CONSUMES that receipt, so a stub doing neither is not contract-faithful: it
# would redden every green arm for a reason the real tool never produces — the
# same class of fixture dishonesty the rc-3 and poll comments above record.
# Every field is env-corruptible so an arm can break exactly ONE binding.
_RID="${FAKE_GATE_RUN_ID:-11111}"
printf 'oc-gate: adopted run=%s (fake)\n' "$_RID"
# #158: a RESUME re-attaches to a run that already has a receipt; its first
# positional is the literal word `resume`, not a sha. Writing one here would
# stamp tested_sha="resume" over the good receipt and refuse the very run the
# resume just reported GREEN — a fixture artefact, since oc-gate resume
# re-reads the run rather than inventing a sha.
if [ "${FAKE_GATE_NO_RECEIPT:-0}" != "1" ] && [ "${1:-}" != "resume" ]; then
  _d="${OC_DEPLOY_STATE_DIR:-/tmp}/oc-deploy/journal"; mkdir -p "$_d" 2>/dev/null || true
  jq -n --arg schema "oc-gate-receipt/1" \
     --arg requested_sha "$1" --arg tested_sha "${FAKE_GATE_RCPT_SHA:-$1}" \
     --arg carrier_ref "${FAKE_GATE_RCPT_CARRIER-main}" \
     --arg carrier_head "$1" --arg run_id "$_RID" --arg run_url "" \
     --arg verdict "${FAKE_GATE_RCPT_VERDICT:-GREEN}" --arg reason "" \
     --arg ts "${FAKE_GATE_RCPT_TS:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}" \
     --arg jobname "PR-lane gates (${FAKE_GATE_RCPT_JOB_SHA:-$1})" \
     --arg jobconc "${FAKE_GATE_RCPT_JOB_CONC:-success}" \
     '{schema:$schema, requested_sha:$requested_sha, tested_sha:$tested_sha,
       carrier_ref:$carrier_ref, carrier_head:$carrier_head, run_id:$run_id,
       run_url:$run_url, jobs:[{name:$jobname, conclusion:$jobconc}],
       verdict:$verdict, reason:$reason, ts:$ts}' > "$_d/gate-$_RID.json" 2>/dev/null || true
fi
exit 0
EOF

  # #158: ONE receipt writer for every OTHER fake gate. Each stub below stands
  # in for oc-gate on a path where the real tool would have written a receipt
  # (#157), so a stub that writes none is not contract-faithful: it reddens a
  # green arm for a reason production never produces. Same shape as the real
  # writer, same env-corruptible fields, so an arm can still break exactly one
  # binding. Writing a superset of run ids is harmless — the check reads only
  # the file named by the run it resolved.
  cat > "$T/write-receipt" <<'EOF'
#!/usr/bin/env bash
# $1=run_id $2=tested_sha ; optional $3=carrier $4=verdict $5=jobconc $6=jobsha
# The sha DEFAULTS to $T/ship-sha: several arms reset the fixture clone to
# main before invoking the chain, so a stub that self-derived HEAD would name
# main's commit while the chain ships FSHA — a mismatch that reddens a green
# arm for a fixture reason. $T/ship-sha is the single source of "the sha under
# test", written once beside FSHA.
[ -n "${2:-}" ] || set -- "$1" "$(cat "$(dirname "$0")/ship-sha" 2>/dev/null || true)"
_d="${OC_DEPLOY_STATE_DIR:-/tmp}/oc-deploy/journal"; mkdir -p "$_d" 2>/dev/null || true
jq -n --arg schema "oc-gate-receipt/1" \
   --arg requested_sha "$2" --arg tested_sha "${RCPT_SHA-$2}" \
   --arg carrier_ref "${3:-main}" \
   --arg carrier_head "$2" --arg run_id "$1" --arg run_url "" \
   --arg verdict "${4:-GREEN}" --arg reason "" \
   --arg ts "${RCPT_TS-$(date -u +%Y-%m-%dT%H:%M:%SZ)}" \
   --arg jobname "PR-lane gates (${6:-$2})" --arg jobconc "${5:-success}" \
   '{schema:$schema, requested_sha:$requested_sha, tested_sha:$tested_sha,
     carrier_ref:$carrier_ref, carrier_head:$carrier_head, run_id:$run_id,
     run_url:$run_url, jobs:[{name:$jobname, conclusion:$jobconc}],
     verdict:$verdict, reason:$reason, ts:$ts}' > "$_d/gate-$1.json" 2>/dev/null || true
exit 0
EOF
  chmod +x "$T/write-receipt"
  # #158: marker-write is ONE step in the real swap (oc-swap:461-463 writes
  # deployed.sha AND deployed.meta.json together), and the meta is the artifact
  # IDENTITY the chain's artifact stage binds. A stub that writes only the sha
  # models a swap the real tool cannot produce — the fixture-dishonesty class
  # the rc-3 and poll comments above already record.
  cat > "$T/write-marker" <<'EOF'
#!/usr/bin/env bash
# $1 = state dir. Copies pending.sha -> deployed.sha and writes the meta the
# real swap records beside it. FAKE_META_RUN_ID (default FAKE_SHIP_RUN_ID) lets
# an arm make the swapped artifact name a DIFFERENT run than the verified build.
d="$1"; mkdir -p "$d" 2>/dev/null || true
[ -f "$d/pending.sha" ] || exit 0
cp "$d/pending.sha" "$d/deployed.sha" 2>/dev/null || true
_sha="$(cat "$d/pending.sha" 2>/dev/null || true)"
_art="$(sha256sum "${OC_SWAP_TARGET:-/usr/local/bin/opencrabs}" 2>/dev/null | awk '{print $1}')"
jq -n --arg s "$_sha" --arg r "${FAKE_META_RUN_ID:-${FAKE_SHIP_RUN_ID:-4242}}" \
   --arg a "${_art:-none}" --arg t "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
   '{sha:$s, run_id:$r, artifact_sha256:$a, features:"telegram", swapped_at:$t, auth:"auto-swap", prev_sha:"none"}' \
   > "$d/deployed.meta.json" 2>/dev/null || true
exit 0
EOF
  chmod +x "$T/write-marker"
  # #158 BUILD + ARTIFACT verifier stubs. The chain CONSUMES both verdicts, so a
  # suite that let it reach the REAL tools would call gh (network) and read the
  # box. Each stub records its argv — so a leg can assert WHICH sha the chain
  # asked about — and answers from env, so an arm can remove exactly ONE
  # binding. Same discipline as the gate-receipt stub above.
  cat > "$T/fake-verify-job" <<'EOF'
#!/usr/bin/env bash
# oc-verify-job stub: <run-id> <sha> [--features F] [--repo R] [--json]
printf '%s\n' "$*" >> "${FAKE_VJ_LOG:-/dev/null}"
json=0
for a in "$@"; do [ "$a" = "--json" ] && json=1; done
if [ "${FAKE_VJ_RC:-0}" != 0 ]; then
  # #387: the DIAGNOSIS must match the CLASS, because the chain prints the
  # verifier's own last stderr line as its "why". The real tool speaks one
  # sentence per class (oc-verify-job:134 / :130): rc 5 is a VERDICT ("run not
  # found"), rc 6 is a BLINDNESS ("could not ASK"). A stub that answered every
  # non-zero rc with the REF-MISMATCH wording would let a leg pass while the
  # chain quoted a mismatch for a run it never read — fixture dishonesty of the
  # same class the rc-3 and poll comments above record.
  case "${FAKE_VJ_RC}" in
    6) echo "oc-verify-job: UNREADABLE: could not ASK for the job list of run ${1:-?} — gh exited 6 with: TLS handshake timeout (fake)" >&2 ;;
    5) echo "oc-verify-job: RUN-NOT-FOUND: run ${1:-?} is not on the API — the API answered 404 while reading the job list (fake)" >&2 ;;
    *) echo "oc-verify-job: REF-MISMATCH: job embed sha ${FAKE_VJ_EMBED_SHA:-9999999999999999999999999999999999999999} != expected ${2:-?} (run ${1:-?}) (fake)" >&2 ;;
  esac
  exit "$FAKE_VJ_RC"
fi
if [ "$json" = 1 ]; then
  printf '{"verified":true,"run_id":"%s","status":"completed","conclusion":"%s","job_name":"ship / Linux amd64 (%s, telegram)","embed_sha":"%s","embed_features":"telegram","source_ref":"%s","head_sha_carrier_tip":"ffffffffffffffffffffffffffffffffffffffff"}\n' \
    "${1:-}" "${FAKE_VJ_CONCL:-success}" "${2:-}" "${FAKE_VJ_EMBED_SHA:-${2:-}}" "${2:-}"
fi
exit 0
EOF
  cat > "$T/fake-verify-artifact" <<'EOF'
#!/usr/bin/env bash
# oc-verify-artifact stub: <artifact> [--source S] [--run-id R] [--markers M]
#   [--expect-sha H] [--expect-version V] [--repo X] [--json]
printf '%s\n' "$*" >> "${FAKE_VA_LOG:-/dev/null}"
json=0; exp=""
while [ $# -gt 0 ]; do
  case "$1" in
    --json) json=1; shift ;;
    --expect-sha) exp="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done
if [ "${FAKE_VA_RC:-0}" != 0 ]; then
  # #422: rc 6 is UNREADABLE (could not ask), rc 4 is a real provenance verdict.
  # The stub must speak BOTH — a stub that answered every non-zero rc with
  # SHA-MISMATCH wording would let the chain arm pass while quoting a mismatch
  # for a read it never made (the same fixture-honesty rule the verify-job stub
  # above records).
  case "${FAKE_VA_RC}" in
    6) echo "oc-verify-artifact: UNREADABLE: could not ASK for the job list of run 4242 on github.com — gh exited 1 with: net/http: TLS handshake timeout (fake)" >&2 ;;
    *) echo "oc-verify-artifact: SHA-MISMATCH: artifact ${FAKE_VA_SHA:-deadbeef} != expected ${exp:-?} (fake)" >&2 ;;
  esac
  exit "$FAKE_VA_RC"
fi
if [ "$json" = 1 ]; then
  printf '{"pass":true,"artifact":"fake","elf64":true,"sha256":"%s","version":"%s","source_match":"%s","markers":{}}\n' \
    "${FAKE_VA_SHA:-${exp:-none}}" "${FAKE_VA_VER:-opencrabs 0.0.0 (fake)}" "${FAKE_VA_SRC:-verified}"
fi
exit 0
EOF
  chmod +x "$T/fake-verify-job" "$T/fake-verify-artifact"
  # #158: BOTH verifier children are stubs for the WHOLE suite, EXPORTED rather
  # than threaded through run_chain: the arms that build their own env (the #85
  # stubs, actor_probe, the env-boundary legs) would otherwise reach a real
  # verifier by omission — the same hole the receipt stub had to close. The
  # swap target is fixture-local for the same reason the #85 legs already
  # override it: an arm must never read the box's installed binary.
  printf 'fixture-swapped-binary\n' > "$T/fake-swapped"
  export OC_VERIFY_JOB_BIN="$T/fake-verify-job" OC_VERIFY_ARTIFACT_BIN="$T/fake-verify-artifact"
  export OC_SWAP_TARGET="$T/fake-swapped"
  cat > "$T/fake-deploy" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  ship) [ -n "${FAKE_SHIP_LOG:-}" ] && echo "$*" >> "$FAKE_SHIP_LOG"
        # §21d/21e MIGRATED: the survival driver needs a window to SIGTERM
        # inside, and FAKE_SLOW_GATE is a GATE latency — unreachable on
        # --from-main, which dispatches no gate. The slow leg on the live path
        # is the carrier ship, so the knob lives here.
        [ -n "${FAKE_SLOW_SHIP:-}" ] && sleep "$FAKE_SLOW_SHIP"
        # Contract-faithful rc (defect #336): the real `oc-deploy ship
        # --execute --wait` exits 6 on a terminal-RED carrier build and 5 on
        # a wait-timeout / rebase-gate refusal — it NEVER exits 3 from the
        # ship verb. The old fixture returned 3, which the chain's dead
        # rc-3 arm translated into "carrier RED", so the fixture kept a
        # wrong mapping green. FAKE_SHIP_RC forces any ship rc; the
        # FAKE_SHIP_STDERR hook carries the OC_DEPLOY_GATE=<cause> token
        # the real tool writes on stderr.
        if [ -n "${FAKE_SHIP_RC:-}" ]; then
          [ -n "${FAKE_SHIP_STDERR:-}" ] && echo "$FAKE_SHIP_STDERR" >&2
          exit "$FAKE_SHIP_RC"
        fi
        [ "${FAKE_CARRIER:-green}" = "red" ] && exit 6
        # record WHAT was shipped and RESET the poll counter: the marker is
        # written by the SWAP, not by the ship call (real oc-deploy writes it
        # during the Phase B bounce, after the handoff).
        s=""; shift; while [ $# -gt 0 ]; do case "$1" in --sha) s="$2"; shift 2 ;; *) shift ;; esac; done
        d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
        printf '%s\n' "$s" > "$d/pending.sha" 2>/dev/null || true
        rm -f "$d/deployed.sha" "$d/polls" 2>/dev/null || true
        # #158: the real `oc-deploy ship --execute --wait` announces the run it
        # polled (`SHIP-WAIT: run <id> GREEN`, oc-build:420) and oc-ship
        # consumes that id for its build-identity stage. A stub printing none
        # is not contract-faithful — it would make every green arm refuse.
        echo "SHIP-WAIT: run ${FAKE_SHIP_RUN_ID:-4242} GREEN (sha=$s) within --wait 5s — swap chain ready: poll --execute (fake)"; exit 0 ;;
  poll) # CONTRACT-FAITHFUL (defect fix 2026-09-12): the real `poll --execute`
        # exits 0 PRE-bounce and prints a HANDOFF line, NEVER a completion
        # token. Printing `SWAPPED (fake)` here is exactly how the rc-6 defect
        # stayed invisible — the fixture was more permissive than the tool.
        # Completion is modelled by the MARKER; FAKE_POLL_ROUNDS is now a REAL
        # counter (the old env decrement never persisted across processes), so
        # it can delay the marker to exercise the wait loop.
        d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
        n=0; [ -f "$d/polls" ] && n="$(cat "$d/polls" 2>/dev/null || echo 0)"
        n=$((n+1)); printf '%s\n' "$n" > "$d/polls" 2>/dev/null || true
        if [ "$n" -lt "${FAKE_POLL_ROUNDS:-1}" ]; then
          echo "S2 pending (fake)"; exit 0
        fi
        "$(dirname "$0")/write-marker" "$d" || true
        echo "HANDOFF: Phase B transient unit owns the swap (fake) — poll exits pre-bounce by design"
        exit 0 ;;
  status) # read-only marker view — the same surface the real tool exposes.
        # #404: the real oc-status emits `deployed.verified` and LEG5 confirms
        # ONLY on verified==true, so a stub that omits the key models a response
        # the real tool cannot produce (and every green LEG5 arm would silently
        # stop confirming). The fixture's swap is complete — write-marker wrote
        # the meta and nothing here is mid-flight — so the faithful value is
        # true. The unverified case has its own stub (fake-deploy-unverified).
        d="${OC_DEPLOY_STATE_DIR:-/tmp}"
        printf '{\n  "deployed": {\n    "sha": "%s",\n    "verified": true\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
esac
exit 9
EOF
  chmod +x "$T/fake-prchecks" "$T/fake-deploy"
  # #85 fixtures: two stubs that fail ONLY at the poll verb, so the chain still
  # reaches LEG5. One reports oc-status's rc=2 "gh api" verdict; the other the
  # rc=2 user-bus precondition. Both exist because the arm that matters is the
  # DISCRIMINATION: a case statement that always chose one branch would pass a
  # one-stub test either way.
  # A THIRD stub for the #85 residual (HQ, 2026-11-19): a run that reports a
  # WARNING first and the real cause second. `oc-status: ` prefixes WARNINGs
  # too (the lib's priority probe), so a first-line reader took the warning — which names
  # no cause — defaulted the hint to "user bus", and never displayed line two.
  for _v in api bus warn; do
    cat > "$T/fake-deploy-$_v" <<EOF
#!/usr/bin/env bash
if [ "\$1" = "poll" ]; then
  case "$_v" in
    api)
    echo "oc-status: gh api runs query failed after 3 tries within --wait 600s: HTTP 502: Bad Gateway — host: deployed.sha=\$(cat "\${OC_DEPLOY_STATE_DIR:-/tmp}/deployed.sha" 2>/dev/null || echo '<absent>') binary=/usr/local/bin/opencrabs sha256=<unreadable> (binary unreadable at /usr/local/bin/opencrabs)" >&2 ;;
    bus)
    echo "oc-status: user bus unreachable — 'systemd-run --user' cannot reach the systemd user manager" >&2 ;;
    warn)
    echo "oc-status: WARNING: renice -n 0 failed: Operation not permitted (fake)" >&2
    echo "oc-status: gh api runs query failed after 3 tries within --wait 600s: HTTP 502: Bad Gateway — host: deployed.sha=<absent> binary=$T/fake-swapped sha256=<unreadable>" >&2 ;;
  esac
  exit 2
fi
exec "$T/fake-deploy" "\$@"
EOF
    chmod +x "$T/fake-deploy-$_v"
  done
  printf '#!/usr/bin/env bash\nexit 0\n' > "$T/fake-issuelog"
  chmod +x "$T/fake-issuelog"

  # Fixtures are NOT real chains: they run against a temp clone with fake
  # prchecks/deploy and touch no fork state, so they carry the sanctioned
  # freeze override. Without it the guard blocks the selftest's own fixtures
  # and --selftest dies rc 3 during the fork-rebase window.
  run_chain() {
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" "$@"
  }

  # ---- --from-main harness (ship ontology Phase 4) -------------------------
  # The landing half of `oc-ship` (the `if [ "$FROM_MAIN" != "1" ]` block that
  # dispatched the gate, posted the issue comment and ff-merged) is RETIRED:
  # `--sha/--branch` dies rc 2 at the retirement fence, and `--from-main` is the
  # only blessed acting form. Every LEG4/LEG5 arm below therefore drives the
  # LIVE verb. `--from-main` asserts the commit already LANDED and verifies the
  # assertion against origin/main, so a leg must land its sha first — that
  # landing is the harness, not the assertion.
  # It COMMITS its own subject rather than landing $FSHA: the landing-half
  # sections still in this suite assert `--sha $FSHA` did NOT reach main, and a
  # harness that put FSHA there would turn those refusals green for a reason
  # that lives in the fixture. A from-main chain needs a sha that is ALREADY
  # landed and nothing else, so it gets one of its own.
  fm_land() {  # [sha]; no arg = commit a fresh subject on main. Prints the tip.
    local sha="${1:-}"
    git -C "$T/clone" checkout -q main 2>/dev/null || true
    git -C "$T/clone" reset -q --hard origin/main
    if [ -z "$sha" ]; then
      printf 'landed %s\n' "$(date +%s%N)" >> "$T/clone/fm.txt"
      git -C "$T/clone" add -A
      git -C "$T/clone" commit -qm "feat: landed by the editor lane (--from-main fixture)" \
        --trailer "Session-Id: $FIXTURE_SESSION"
      sha="$(git -C "$T/clone" rev-parse HEAD)"
    else
      git -C "$T/clone" push -q -f origin "$sha:main"
    fi
    git -C "$T/clone" reset -q --hard origin/main
    git -C "$T/clone" rev-parse origin/main
  }

  # 1. full GREEN chain (default --fast)
  # GUARDED (2026-09-12): `set -e` + a bare `OUT="$(...)"` aborts the WHOLE
  # selftest on the first failing chain — rc 6, zero output, no assertion
  # printed. A harness that cannot report a failure cannot be trusted green.
  # #177: STATE_DIR must be a git repo or the chain skips the background gc
  # (and the lock-vs-gc-order arms below would be vacuously untested).
  mkdir -p "$T/state"
  git init -q "$T/state"
  git -C "$T/state" config user.email t@t
  git -C "$T/state" config user.name t
  # ---- factory #218 fixture: THE ROSTER -----------------------------------
  # The chain now checks gate 4's SECOND arm (the Session-Id uuid present in the
  # workers ledger roster) BEFORE the ff-merge, so every chain leg in this suite
  # needs the fixture lane ENROLLED or it dies rc 3 at that guard — the fixture's
  # commits all carry `Session-Id: $FIXTURE_SESSION`. Planting it here is what
  # keeps the pre-existing legs measuring what they were written to measure.
  # The shape is the #177 record's: events.jsonl marks JSONL mode, workers.json
  # carries the roster dict that `oc-ledger worker --uuid` reads.
  : > "$T/state/events.jsonl"
  printf '{"workers":[{"uuid":"%s","role":"editor","state":"ACTIVE"}]}\n' "$FIXTURE_SESSION" \
    > "$T/state/workers.json"
  FM_LANDED="$(fm_land)"
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --from-main "$FM_LANDED" --wait 5 2>&1)" || RC=$?
  check_rc "full-chain-green" "$RC" 0
  case "$OUT" in *SWAPPED*) ok "swapped-marker" ;; *) bad "swapped-marker: $OUT" ;; esac
  # Gate-mode marker (Design E, #415 step 11). CORRECTED 2026-12-12: these four
  # arms run on a `--from-main` chain (`:485`), where NO gate leg runs at all --
  # the chain enters at LEG4. They used to assert `GATE MODE = FAST`, i.e. that a
  # FAST gate had run, which is the exact lie D1/D3 report: FAST_GATE only says
  # what the gate WOULD have been, and no prchecks dispatch exists to confirm it
  # (`from-main-dispatches-no-gate` below measures that absence). So this is the
  # ONE sanctioned case of changing a test's expectation -- the production claim
  # was false and the oracle had been written to match it. This CORRECTS the
  # oracle; it does not loosen a check. The arms keep their SHAPE (banner stated,
  # skip named, journalled, carried on the final line) and gain a negative
  # control, so coverage is preserved and the old token cannot come back.
  case "$OUT" in *"GATE MODE = NO-GATE-LEG"*) ok "gate-mode-stated-no-gate-leg" ;; *) bad "gate-mode-stated-no-gate-leg: $OUT" ;; esac
  case "$OUT" in *"does NOT run"*) ok "gate-mode-no-gate-leg-names-the-skip" ;; *) bad "gate-mode-no-gate-leg-names-the-skip: $OUT" ;; esac
  grep -q "GATE MODE NO-GATE-LEG" "$T/journal.log" && ok "gate-mode-journal-no-gate-leg" || bad "gate-mode-journal-no-gate-leg"
  case "$OUT" in *"SWAPPED sha=$FM_LANDED gate=NO-GATE-LEG"*) ok "gate-mode-on-final-line" ;; *) bad "gate-mode-on-final-line: $OUT" ;; esac
  # Negative control for the correction above: the pre-fix claim must be GONE
  # from both surfaces, not merely joined by a truthful one. Without this an
  # implementation that printed BOTH would pass every arm above.
  case "$OUT" in *"gate=FAST"*) bad "gate-mode-does-not-claim-fast: the from-main final line still claims a FAST gate" ;; *) ok "gate-mode-does-not-claim-fast" ;; esac
  grep -q "GATE MODE FAST" "$T/journal.log" \
    && bad "gate-mode-journal-does-not-claim-fast: the journal still records a FAST gate on a chain that ran none" \
    || ok "gate-mode-journal-does-not-claim-fast"
  # D2: the justification carried into LEG4 must describe THIS chain. On
  # --from-main no LEG1 runs, so the old text ("LEG1 returned GREEN but this
  # chain could not resolve the gate run id from prchecks stdout") asserted a
  # bookkeeping failure on a leg that was never dispatched and a stdout that
  # was never read -- and it was journalled as if it were true. Assert both
  # directions: the from-main reason is present AND the LEG1 fiction is gone.
  grep -q "LEG4 gate carried into ship: .*FROM-MAIN: no gate leg runs in this chain" "$T/journal.log" \
    && ok "leg4-from-main-justification-is-truthful" \
    || bad "leg4-from-main-justification-is-truthful: the LEG4 row does not declare the from-main arrangement"
  grep -q "LEG1 returned GREEN but this chain could not resolve the gate run id" "$T/journal.log" \
    && bad "leg4-from-main-justification-does-not-claim-leg1: the journal claims a LEG1 verdict on a chain that dispatched no gate" \
    || ok "leg4-from-main-justification-does-not-claim-leg1"
  # the stub no longer prints one, so a regression to a stdout-token
  # predicate dies here instead of passing on a fixture that lies.
  grep -q "LEG5 swap poll start" "$T/journal.log" && ok "leg5-ran" || bad "leg5-ran"
  grep -q "LEG4 ship GREEN" "$T/journal.log" && ok "journal-ship-leg" || bad "journal-ship-leg"
  grep -q "DONE SWAPPED" "$T/journal.log" && ok "journal-done" || bad "journal-done"
  # #177: SHIP-LOCK is released BEFORE the background state-gc is launched,
  # so a later ship is not queued behind the gc (ship #1, 28 minutes).
  grep -q "state-gc launched (bg)" "$T/journal.log" && ok "journal-state-gc-launched-bg" || bad "journal-state-gc-launched-bg"
  # ---- #196 Leg 1: WAIT ON THE GC, NOT ON A STOPWATCH ---------------------
  # Assert the background `git gc --auto` has RELEASED state-gc.lock. The old
  # form allowed a flat 5 s, which measures the HOST, not the tree (see the
  # header). `_gc_reaped_wait` waits on the gc's own lifecycle -- its pid file,
  # which the runner writes on start and removes on exit -- with a budget sized
  # on the measured LOADED figure. A slow box now reports SKIP (host-bound) and
  # is named in the summary; a leaked fd or a foreign holder is still RED.
  _gc_rc=0
  _gc_why="$(_gc_reaped_wait 90)" || _gc_rc=$?
  case "$_gc_rc" in
    0) ok "state-gc-bg-reaped" ;;
    3) skip "state-gc-bg-reaped (host-bound: $_gc_why)" ;;
    *) bad "state-gc-bg-reaped (leaked fd: $_gc_why)" ;;
  esac

  # RETIRED with the landing half: `default-gate-is-fast` and
  # `journal-leg1-resolved-argv-fast` asserted the LEG1 dispatch argv, and a
  # --from-main chain dispatches no gate at all. The absence is the assertion
  # now — it is the flag's whole claim ("no second gate").
  [ -s "$T/prchecks.log" ] && bad "from-main-dispatches-no-gate" || ok "from-main-dispatches-no-gate"
  # SHIP-LOCK belongs to the LANDING (it serialized ff-merges, and its only
  # holder was the ff-merge inside the retired landing half). --from-main lands
  # nothing, so it neither acquires nor releases the lock.
  #
  # THE WHOLE FAMILY IS NOW DELETED, so this arm's old subject is gone: it used
  # to assert that the tail's `release_ship_lock` "safety net" stayed SILENT.
  # That was true and vacuous — with `acquire_ship_lock` deleted NOTHING could
  # set LOCK_HELD=1, so the function could never print. An arm asserting the
  # silence of a function that cannot speak is a green light over nothing, and
  # it read to the next reader as a live safety net.
  #
  # So the assertion is restated on the subject that CAN still fail: the lock
  # family must not come BACK. This is a STATIC guard (the same shape as the
  # `_producers` dead-code guard) and it is instrumented — the positive control
  # below runs the identical pattern against `journal_summary`, which IS present,
  # so a broken pattern reddens the control instead of passing the guard
  # vacuously. Comments are stripped first: the header keeps prose naming these
  # functions to explain their retirement, and a naive grep would count that.
  _lockrefs() { grep -vE '^[[:space:]]*#' "$SELF" | grep -cE '(acquire|release)_ship_lock'; }
  [ "$(grep -vE '^[[:space:]]*#' "$SELF" | grep -cE 'journal_summary')" -ge 1 ] \
    && ok "lock-family-guard-positive-control: the comment-stripping pattern still sees a live call" \
    || bad "lock-family-guard-positive-control: the pattern sees nothing at all — the guard below would be vacuous"
  [ "$(_lockrefs)" -eq 0 ] \
    && ok "lock-family-stays-deleted: no acquire/release_ship_lock in code (--from-main takes no landing lock; re-introducing one needs its own receipt, not a no-op)" \
    || bad "lock-family-stays-deleted: a landing-lock function is back in executable code — it had zero callers and its release was a permanent no-op"
  grep -q "SHIP-LOCK released" "$T/journal.log" \
    && bad "journal-ship-lock-released-on-swap: --from-main holds no ship lock, so a release row here is a phantom (the landing half that acquired it is retired)" \
    || ok "journal-ship-lock-released-on-swap: no phantom release row (--from-main takes no landing lock)"
  grep -q "SHIP-LOCK acquired" "$T/journal.log" \
    && bad "from-main-takes-no-landing-lock: the landing lock's only holder was the ff-merge" \
    || ok "from-main-takes-no-landing-lock"
  # 1a-#85. LEG5 MUST SURVIVE AN UNREADABLE API, and must say WHICH failure it
  #     hit. Measured 2026-11-18, run 44420005606: a single gh-api blip on poll
  #     #1 killed the chain with rc=2 while deployed.sha AND the installed
  #     binary were both the verified sha, and the message offered the "user
  #     bus" hint — a cause nobody had measured. rc 6 is PRESERVED here: the
  #     fix is a better message plus oc-deploy's own window tolerance, never a
  #     green.
  # run_chain hardcodes OC_DEPLOY_BIN, so an env prefix on it is silently
  # overridden — these two legs carry their own invocation.
  chain_with_deploy() {
    local _fm; _fm="$(fm_land)"
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$1" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SWAP_TARGET="$T/fake-swapped" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --from-main "$_fm" --wait 5
  }
  # The host-state line must be read from THIS fixture, never from the box: an
  # arm that stats /usr/local/bin/opencrabs passes or fails on whatever the
  # host happens to be running, which is a fixture reading live state. Note
  # deployed.sha is deliberately NOT pre-written here — the fake `ship` verb
  # clears the marker and only the SWAP restores it, so at LEG5 it is legitimately
  # absent and asserting a sha there would test the fixture's bookkeeping.
  mkdir -p "$T/state"
  printf 'fixture-swapped-binary\n' > "$T/fake-swapped"
  printf '{"artifact_sha256":"%s"}\n' "$(sha256sum "$T/fake-swapped" | awk '{print $1}')" \
    > "$T/state/deployed.meta.json"
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(chain_with_deploy "$T/fake-deploy-api" 2>&1)" || RC=$?
  check_rc "leg5-api-failure-still-rc6" "$RC" 6
  case "$OUT" in *"user bus"*) bad "leg5-api-failure-no-bus-blame: message blames a user bus it did not measure" ;;
                 *) ok "leg5-api-failure-no-bus-blame" ;; esac
  case "$OUT" in *"the API was unreadable"*) ok "leg5-api-failure-names-api" ;;
                 *) bad "leg5-api-failure-names-api: $OUT" ;; esac
  # Two arms, because "carries host state" is not one fact: the line must be
  # present at all, AND it must report the CONFIGURED target — a hardcoded
  # /usr/local/bin/opencrabs would satisfy presence while reading the box.
  case "$OUT" in *"host: deployed.sha="*) ok "leg5-api-failure-carries-host-state" ;;
                 *) bad "leg5-api-failure-carries-host-state: $OUT" ;; esac
  case "$OUT" in *"binary=$T/fake-swapped"*) ok "leg5-api-failure-reads-configured-target" ;;
                 *) bad "leg5-api-failure-reads-configured-target: $OUT" ;; esac
  # POSITIVE CONTROL for the discrimination above: a NON-API rc=2 poll failure
  # must still get the bus hint. Without this arm, a `case` collapsed to the API
  # branch would satisfy all three arms above and mislabel every bus failure.
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(chain_with_deploy "$T/fake-deploy-bus" 2>&1)" || RC=$?
  check_rc "leg5-bus-failure-still-rc6" "$RC" 6
  # The hint itself, not the substring "user bus": the fixture's own cause text is
  # echoed into the message, so a loose grep passes on a `case` that never chose
  # the bus branch (measured: mutant 353/2 left this arm green until tightened).
  case "$OUT" in *"from a shell that HAS the user bus"*) ok "leg5-bus-failure-keeps-bus-hint" ;;
                 *) bad "leg5-bus-failure-keeps-bus-hint: $OUT" ;; esac
  # and it must NOT wear the API label: the discrimination has to point both ways
  case "$OUT" in *"the API was unreadable"*) bad "leg5-bus-failure-no-api-mislabel: a bus failure was labelled an API failure" ;;
                 *) ok "leg5-bus-failure-no-api-mislabel" ;; esac

  # 1a-ter. #85 RESIDUAL (HQ, 2026-11-19): the reader took only the FIRST
  #   `oc-status: `-prefixed line. That prefix is shared with WARNINGs, so a
  #   warning printed before the fatal line occupied the slot, matched neither
  #   API pattern, defaulted the hint to "user bus", and — worse — the real
  #   cause on line two was never displayed at all. Three arms, because the fix
  #   makes three separate promises: the cause must be VISIBLE, the hint must
  #   follow the SET rather than its first element, and the warning itself must
  #   not be swallowed either. The positive control for "single cause still
  #   reaches the API hint" is leg5-api-failure-names-api above, which runs
  #   unchanged against the one-cause fixture.
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(chain_with_deploy "$T/fake-deploy-warn" 2>&1)" || RC=$?
  check_rc "leg5-warn-before-fatal-still-rc6" "$RC" 6
  case "$OUT" in *"gh api runs query failed"*) ok "leg5-warn-before-fatal-shows-cause" ;;
                 *) bad "leg5-warn-before-fatal-shows-cause: the fatal line behind a warning was never displayed: $OUT" ;; esac
  case "$OUT" in *"the API was unreadable"*) ok "leg5-warn-before-fatal-picks-api-hint" ;;
                 *) bad "leg5-warn-before-fatal-picks-api-hint: hint chosen off the warning, not the set: $OUT" ;; esac
  case "$OUT" in *"WARNING: renice"*) ok "leg5-warn-before-fatal-keeps-warning" ;;
                 *) bad "leg5-warn-before-fatal-keeps-warning: the warning was dropped from the displayed set: $OUT" ;; esac

  # 1b-tt-removed. `--test-threads` is GONE (2026-12-17 cleanup), not merely
  # inert: its input was retired by the fork CI rename, so the flag could only
  # accept-and-ignore. It is now an ordinary `unknown arg` rc 2 at the arg
  # boundary, and NOTHING dispatches. This leg is the regression guard for the
  # inert knob coming back — a re-added accept-and-ignore arm would take this
  # call past the parse loop and out of rc 2.
  # Retired with the dispatch are §1b (the --full gate-mode disclosure and its
  # resolved-argv legs) and §1b-tt / §1b-tt-absence / §1b-tt-env: every one of
  # those measured what LEG1 SENT to oc-gate, and a --from-main chain sends
  # nothing.
  rm -f "$T/prchecks.log"
  _fm="$(fm_land)"
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --from-main "$_fm" --wait 5 --test-threads 4 2>&1)" || RC=$?
  check_rc "test-threads/flag-removed-rc2" "$RC" 2
  [ -s "$T/prchecks.log" ] && bad "test-threads/flag-removed-dispatched-nothing" || ok "test-threads/flag-removed: rc 2 and NO dispatch"
  case "$OUT" in *"unknown arg"*"--test-threads"*) ok "test-threads/flag-removed-unknown-arg" ;;
                 *) bad "test-threads/flag-removed-unknown-arg: the removed flag was not refused as an unknown arg: $OUT" ;; esac
  # The ENV form must have no READER — a static leg, because running a whole
  # chain to prove an ignored variable is ignored would cost a ship for a grep.
  # The doc comment may still NAME the retired variable (it says it is read by
  # nothing); what must not exist is code that reads it. A knob that is DELETED
  # leaves no reader behind; one re-added as an accept-and-ignore shim reddens
  # here before it can reach a dispatch.
  _tt_src="$TOOLS_DIR/ship/oc-ship"
  if [ -f "$_tt_src" ] && grep -qE 'OC_SHIPCHAIN_TEST_THREADS(:-|\}|=)|TEST_THREADS=' "$_tt_src"; then
    bad "test-threads/env-still-read: oc-ship still assigns/reads OC_SHIPCHAIN_TEST_THREADS"
  else
    ok "test-threads/env-ignored: OC_SHIPCHAIN_TEST_THREADS is read by nothing"
  fi

  # 3. LEG4 rc map — LIVE on the --from-main path.
  #    Every arm below asserts a branch of the `case "$SHIP_RC"` that follows
  #    the LEG4 ship call at :4324, which is OUTSIDE the retired landing half:
  #    a from-main chain runs it. What changed is only the ENTRY — these legs
  #    used to arrive via the gate dispatch (`--sha/--branch`), and now land
  #    their own sha and enter at LEG4. The rc mapping, the journal lines and
  #    the INFRA/carrier-RED/WAIT-TIMEOUT discrimination are untouched, so
  #    they are migrated rather than retired: deleting them would drop the only
  #    coverage of the rc register on the path that still runs.
  #
  # 3. carrier RED -> exit 4. ship rc 6 IS the real carrier-RED signal; the
  #    fixture used to return rc 3, a code no oc-deploy ship path emits, and
  #    the chain's dead rc-3 arm translated it into "carrier RED" (#336).
  rm -f "$T/journal.log"
  _fm="$(fm_land)"
  RC=0; OUT="$(FAKE_CARRIER=red run_chain --from-main "$_fm" 2>&1)" || RC=$?
  check_rc "carrier-red" "$RC" 4
  grep -q "LEG4 carrier RED" "$T/journal.log" && ok "journal-carrier-red" || bad "journal-carrier-red"

  # 3b. LEG4 WAIT-TIMEOUT (ship rc 5, no rebase-gate token) -> rc 8, its own
  #     journal line, and NOT the INFRA branch: "the build is slow" and "the
  #     build is broken" must not share an exit code (#336).
  rm -f "$T/journal.log"
  _fm="$(fm_land)"
  RC=0; OUT="$(FAKE_SHIP_RC=5 run_chain --from-main "$_fm" 2>&1)" || RC=$?
  check_rc "ship-wait-timeout" "$RC" 8
  grep -q "LEG4 ship WAIT-TIMEOUT" "$T/journal.log" && ok "journal-ship-wait-timeout" || bad "journal-ship-wait-timeout"
  case "$OUT" in *SHIP-WAIT-TIMEOUT*) ok "ship-wait-timeout-msg" ;; *) bad "ship-wait-timeout-msg: $OUT" ;; esac
  grep -q "LEG4 ship INFRA" "$T/journal.log" && bad "ship-wait-timeout-not-infra" || ok "ship-wait-timeout-not-infra"

  # 3c. ship rc 5 WITH a rebase-gate token is the OTHER rc-5 cause: a lane
  #     rebase problem, not a timeout. It must keep rc 5 (NON-FF class) and
  #     must NOT be reported as WAIT-TIMEOUT — the discrimination is the
  #     OC_DEPLOY_GATE= token oc-deploy writes on stderr.
  rm -f "$T/journal.log"
  _fm="$(fm_land)"
  RC=0; OUT="$(FAKE_SHIP_RC=5 FAKE_SHIP_STDERR='OC_DEPLOY_GATE=rebase-conflict: manual conflict resolution required' run_chain --from-main "$_fm" 2>&1)" || RC=$?
  check_rc "ship-rebase-gate" "$RC" 5
  grep -q "LEG4 ship REBASE-GATE rebase-conflict" "$T/journal.log" && ok "journal-ship-rebase-gate" || bad "journal-ship-rebase-gate"
  case "$OUT" in *SHIP-WAIT-TIMEOUT*) bad "rebase-gate-not-timeout" ;; *) ok "rebase-gate-not-timeout" ;; esac

  # 3d. an unexpected ship rc still lands in the INFRA branch (rc 6) — the
  #     catch-all must stay reachable, or a future oc-deploy rc would be
  #     silently swallowed as a success.
  rm -f "$T/journal.log"
  _fm="$(fm_land)"
  RC=0; OUT="$(FAKE_SHIP_RC=4 run_chain --from-main "$_fm" 2>&1)" || RC=$?
  check_rc "ship-infra-other-rc" "$RC" 6
  grep -q "LEG4 ship INFRA rc=4" "$T/journal.log" && ok "journal-ship-infra" || bad "journal-ship-infra"

  # 3d-bis. #756: oc-deploy's post-push ORDER-validator death (die 2) now
  #     carries OC_DEPLOY_GATE=order-gate-failed, so the chain names it as a
  #     gate fault (rc 4) instead of the INFRA bucket (rc 6). Before the fix
  #     the producer emitted no token and the catch-all mislabelled it INFRA.
  rm -f "$T/journal.log"
  _fm="$(fm_land)"
  RC=0; OUT="$(FAKE_SHIP_RC=2 FAKE_SHIP_STDERR='OC_DEPLOY_GATE=order-gate-failed: ORDER gates failed post-push (see validator exit code)' run_chain --from-main "$_fm" 2>&1)" || RC=$?
  check_rc "ship-order-gate-failed" "$RC" 4
  grep -q "LEG4 ship ORDER-GATE-FAILED" "$T/journal.log" && ok "journal-ship-order-gate-failed" || bad "journal-ship-order-gate-failed"
  grep -q "LEG4 ship INFRA" "$T/journal.log" && bad "order-gate-not-infra" || ok "order-gate-not-infra"

  # 3d-ter. #397: THE ANCESTRY REFUSAL A **REAL** --from-main CHAIN PRODUCES.
  #
  # THE DEFECT THIS PINS. `oc-ship:3279-3281` matched only the two rebase-*
  # tokens. But `oc-build` branches on --from-main FIRST (oc-build:702) and all
  # four rebase-* rc-5 emitters (oc-build:737/750/911/922) sit in the
  # `elif`/`else` half that arm SKIPS (closed oc-build:945). The rc 5 a
  # --from-main chain ACTUALLY produces is oc-build:709's
  # `OC_DEPLOY_GATE=from-main-not-ancestor`, which matched neither pattern, so
  # REBASE_CAUSE stayed empty and control fell to the rc 8 arm -- reporting
  # "SHIP-WAIT-TIMEOUT ... do NOT re-dispatch it" for a chain that dispatched
  # NOTHING, whose real remedy is to land the sha.
  #
  # WHY §3c ABOVE CANNOT CATCH IT, and why this leg is not a duplicate of it:
  # §3c and §3d inject the token through `FAKE_SHIP_STDERR` on a stub deploy
  # binary. That proves the MAPPING works; it proves nothing about whether a
  # real chain can DELIVER the token. Fixture-injected is not produced -- the
  # exact selftest hole #397 records. So this leg drives the REAL
  # `tools/ship/oc-build` (OC_DEPLOY_BIN points at it) and asserts the token
  # appears in the output as something oc-build WROTE, not something the
  # fixture handed the chain.
  #
  # THE INTERLEAVING IS REAL, not a stub: the chain's own ancestry check
  # (:3024) reads origin/main and PASSES; then the fork-rebase window rewrites
  # main's history (same tree, new sha) BEFORE oc-build's own fetch, so the
  # sha it was told had landed is genuinely no longer an ancestor. That is the
  # race the issue names. The hook is OC_DEPLOY_FETCH (oc-build:686), the seam
  # built for exactly this post-fetch/pre-read window.
  #
  # HERMETIC: its own bare origin + clone (never $T/clone, which earlier legs
  # force-push), OC_DEPLOY_REMOTE at the local bare repo, OC_DEPLOY_GH at a
  # RECORDING stub, OC_DEPLOY_CARRIER at a stub. The gh stub is what makes
  # "nothing was dispatched" a MEASUREMENT: on this path oc-build dies before
  # the dispatch, so an empty gh log is the positive evidence that no carrier
  # run was cut -- the claim the rc 8 message got exactly backwards.
  mkdir -p "$T/state-397"
  git init -q --bare "$T/origin-397.git"
  git init -q "$T/clone-397"
  git -C "$T/clone-397" config user.email t@t
  git -C "$T/clone-397" config user.name t
  echo base > "$T/clone-397/base.txt"
  git -C "$T/clone-397" add -A && git -C "$T/clone-397" commit -qm base
  git -C "$T/clone-397" branch -M main
  git -C "$T/clone-397" remote add origin "$T/origin-397.git"
  git -C "$T/clone-397" push -q origin main
  printf '#!/usr/bin/env bash\necho telegram\n' > "$T/fake-carrier-397"
  # THE NETWORK STUB IS A TRIPWIRE, NOT A RECORDER (#397 review). This leg runs
  # the REAL oc-build, which is the only leg in the suite that does -- so a
  # future edit that reaches the dispatch path would spend REAL CI minutes and
  # open a REAL run against a sha that does not exist (measured once during
  # development of this very leg: run 49186262616, conclusion=failure, on a
  # headSha absent from the repo). A stub that records and exits 0 makes that
  # leak invisible: oc-build would treat it as a successful dispatch and carry
  # on. So the stub APPENDS a line and then FAILS LOUDLY, and the leg asserts
  # the log is EMPTY -- both the count and the exit status are evidence.
  #
  # The count is the guard that survives a rewrite: GH_CALLS_397 is compared
  # against an expected 0 below, so any new call path reddens even if it
  # swallows the stub's non-zero status.
  cat > "$T/fake-gh-397" <<'EOF397'
#!/usr/bin/env bash
printf 'GH-CALLED: %s\n' "$*" >> "$GHLOG397"
echo "gh-397 STUB REFUSED: this leg must never reach the network (argv: $*)" >&2
exit 97
EOF397
  chmod +x "$T/fake-carrier-397" "$T/fake-gh-397"
  # PATH-SCOPED belt-and-braces: a bare `gh` anywhere in the tree resolves to
  # the same tripwire, so a path that forgets OC_DEPLOY_GH still cannot dial out.
  mkdir -p "$T/bin397"
  cat > "$T/bin397/gh" <<'EOF397'
#!/usr/bin/env bash
printf 'GH-CALLED(bare): %s\n' "$*" >> "$GHLOG397"
echo "bare gh STUB REFUSED: this leg must never reach the network (argv: $*)" >&2
exit 97
EOF397
  chmod +x "$T/bin397/gh"
  # Land a commit (the editor-lane landing the flag asserts), then remember it.
  git -C "$T/clone-397" checkout -q main
  printf 'landed\n' >> "$T/clone-397/fm.txt"
  git -C "$T/clone-397" add -A
  git -C "$T/clone-397" commit -qm "feat: landed by the editor lane (#397 fixture)" \
    --trailer "Session-Id: $FIXTURE_SESSION"
  SHA397="$(git -C "$T/clone-397" rev-parse HEAD)"
  git -C "$T/clone-397" push -q origin "$SHA397:main"
  git -C "$T/clone-397" reset -q --hard origin/main
  # THE FORK-REBASE WINDOW: rewrite main's history to the same TREE under a new
  # sha, force-push it, and only THEN do the real fetch the tool asked for. The
  # landed sha stops being an ancestor; nothing about the tree changed, which is
  # why the remedy is "land it", not "fix the tree".
  cat > "$T/rebased-fetch-397" <<EOF
#!/usr/bin/env bash
git -C "$T/clone-397" checkout -qB rebased-397 $SHA397
git -C "$T/clone-397" commit -q --amend -m "feat: landed (rewritten by the fork-rebase window)" --trailer "Session-Id: $FIXTURE_SESSION" || exit 9
git -C "$T/clone-397" push -q -f origin rebased-397:main
git -C "$T/clone-397" checkout -q main
exec git "\$@"
EOF
  chmod +x "$T/rebased-fetch-397"
  # THE STUB MUST BE SHOWN ABLE TO REFUSE before it is trusted as a witness: a
  # stub that silently exits 0 would make "zero calls" indistinguishable from
  # "calls that were swallowed". Arm 3d-ter-z below drives it on purpose and
  # requires BOTH a non-zero exit and a recorded line.
  GHLOG397="$T/gh-397.log"
  export GHLOG397
  _stub_rc=0; _stub_out="$(GHLOG397="$GHLOG397" "$T/fake-gh-397" workflow run x 2>&1)" || _stub_rc=$?
  [ "$_stub_rc" -ne 0 ] && grep -q 'STUB REFUSED' <<< "$_stub_out" \
    && ok "from-main-not-ancestor-gh-stub-refuses" \
    || bad "from-main-not-ancestor-gh-stub-refuses: the tripwire answered rc=$_stub_rc and said '$_stub_out' — a stub that does not refuse cannot witness a leak"
  grep -q 'GH-CALLED: workflow run x' "$GHLOG397" 2>/dev/null \
    && ok "from-main-not-ancestor-gh-stub-records" \
    || bad "from-main-not-ancestor-gh-stub-records: the tripwire did not log its own call, so the count guard below would read a false zero"
  # Reset the log AFTER the positive control, so the count below measures only
  # the chain under test.
  rm -f "$GHLOG397" "$T/journal.log"
  RC=0; OUT="$(cd "$T/clone-397" && PATH="$T/bin397:$PATH" OC_SHIPCHAIN_IMPL=0 \
    OC_PRCHECKS_BIN="$T/fake-prchecks" OC_ISSUELOG_BIN="$T/fake-issuelog" \
    OC_DEPLOY_BIN="$(cd "$(dirname "$SELF")" && pwd)/oc-build" \
    OC_FORK_REPO="$T/clone-397" OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
    OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
    OC_DEPLOY_STATE_DIR="$T/state-397" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
    OC_DEPLOY_REMOTE="$T/origin-397.git" OC_DEPLOY_FETCH="$T/rebased-fetch-397" \
    OC_DEPLOY_CARRIER="$T/fake-carrier-397" OC_DEPLOY_GH="$T/fake-gh-397" \
    GHLOG397="$GHLOG397" \
    bash "$SELF" --from-main "$SHA397" --wait 5 2>&1)" || RC=$?
  # THE ORACLE IS rc 5, NOT rc 8: this is a lane fix, not a budget expiry.
  check_rc "from-main-not-ancestor-real-chain-rc5" "$RC" 5
  # THE TOKEN MUST BE IN THE OUTPUT AS oc-build's OWN LINE. This is the arm a
  # fixture-injected leg cannot write: if a future edit re-shadows the
  # --from-main arm or renames the emitter, the real tool stops saying this and
  # the leg reddens even though every FAKE_SHIP_STDERR arm above stays green.
  case "$OUT" in *"OC_DEPLOY_GATE=from-main-not-ancestor"*) ok "from-main-not-ancestor-real-chain-produces-token" ;;
                 *) bad "from-main-not-ancestor-real-chain-produces-token: the REAL oc-build did not emit the token: $OUT" ;; esac
  # THE DEFECT ITSELF, asserted in the negative: the misdiagnosis must be GONE.
  # Without this arm the leg would pass on a fix that printed the ancestry line
  # AND still fell through to the timeout verdict.
  case "$OUT" in *"SHIP-WAIT-TIMEOUT"*) bad "from-main-not-ancestor-real-chain-not-wait-timeout: rc 5 was reported as SHIP-WAIT-TIMEOUT 'do NOT re-dispatch it' for a chain that dispatched nothing (#397)" ;;
                 *) ok "from-main-not-ancestor-real-chain-not-wait-timeout" ;; esac
  case "$OUT" in *"NOT an ancestor of fork main"*) ok "from-main-not-ancestor-real-chain-names-the-cause" ;;
                 *) bad "from-main-not-ancestor-real-chain-names-the-cause: $OUT" ;; esac
  # THE REMEDY: land the sha. A message that says "rebase" here would send the
  # lane to fix a branch that is not the problem.
  case "$OUT" in *"Land it first"*) ok "from-main-not-ancestor-real-chain-prescribes-landing" ;;
                 *) bad "from-main-not-ancestor-real-chain-prescribes-landing: $OUT" ;; esac
  grep -q "LEG4 ship NOT-ANCESTOR" "$T/journal.log" \
    && ok "from-main-not-ancestor-real-chain-journal" \
    || bad "from-main-not-ancestor-real-chain-journal"
  grep -q "LEG4 ship WAIT-TIMEOUT" "$T/journal.log" \
    && bad "from-main-not-ancestor-real-chain-journal-not-wait-timeout" \
    || ok "from-main-not-ancestor-real-chain-journal-not-wait-timeout"
  # NOTHING WAS DISPATCHED -- asserted as a COUNT, not as an absence of
  # symptoms. The rc 8 message said "do NOT re-dispatch it", which presumes a
  # run exists; this leg's whole point is that none does. The expected count is
  # 0: on this path oc-build dies at :709, before any carrier call. A future
  # edit that re-opens a network path cannot pass this even if it swallows the
  # stub's exit status, because the stub APPENDS before it fails.
  GH_CALLS_397=0
  [ -f "$GHLOG397" ] && GH_CALLS_397="$(wc -l < "$GHLOG397" | tr -d ' ')"
  [ "${GH_CALLS_397:-0}" = "0" ] \
    && ok "from-main-not-ancestor-real-chain-dispatched-nothing (gh calls: 0)" \
    || bad "from-main-not-ancestor-real-chain-dispatched-nothing: expected 0 gh calls, got ${GH_CALLS_397:-?}: $(cat "$GHLOG397" 2>/dev/null)"
  # The refusal must also be the ANCESTRY one, so a chain that refused EARLIER
  # for an unrelated reason cannot satisfy the count above.
  case "$OUT" in *"STUB REFUSED"*) bad "from-main-not-ancestor-real-chain-no-stub-refusal-in-output: the chain reached the network tripwire: $OUT" ;;
                 *) ok "from-main-not-ancestor-real-chain-no-stub-refusal-in-output" ;; esac
  # POSITIVE CONTROL for the refusal's CAUSE: the fixture must really have
  # broken the ancestry, or "the tool refused" could be a fixture accident.
  git -C "$T/clone-397" merge-base --is-ancestor "$SHA397" origin/main \
    && bad "from-main-not-ancestor-real-chain-fixture-broke-ancestry: the sha is still an ancestor, so the refusal above came from something else" \
    || ok "from-main-not-ancestor-real-chain-fixture-broke-ancestry"

  # 3e. the LEG4 --wait DEFAULT is the other half of the fix: with no --wait
  #     flag the chain must hand ship a budget that outlasts a real carrier
  #     build. The old 900 s default expired on every one of the 10 most
  #     recent healthy builds and was reported as INFRA (#336). The fake ship
  #     records its own argv, so this asserts the DEFAULT and not a flag the
  #     test passed.
  rm -f "$T/journal.log" "$T/ship-argv.log"
  _fm="$(fm_land)"
  RC=0; OUT="$(FAKE_SHIP_LOG="$T/ship-argv.log" run_chain --from-main "$_fm" 2>&1)" || RC=$?
  check_rc "default-wait-green" "$RC" 0
  # 2026-12-21 (factory #418): the default is 3600 s — 2 x 1497 s max measured
  # build (2026-12-21 census) = 2994 s + 606 s shim = 3600 — because
  # `cancel-in-progress: false` on the push arm makes a push QUEUE behind a
  # peer push build instead of cancelling it. An edit back to 2700 reddens here.
  grep -q -- "--wait 3600" "$T/ship-argv.log" 2>/dev/null \
    && ok "default-ship-wait-3600" || bad "default-ship-wait-3600: $(cat "$T/ship-argv.log" 2>/dev/null)"

  # 3f..3f-sexies RETIRED (--from-main). Nine sections asserted the two
  # pre-merge attribution guards: the #755 SIGNATURE pre-check (:3938-3957), the
  # factory #191 merge-commit attribution (:3959-4018) and the factory #218
  # ROSTER MEMBERSHIP pre-check (:4020-4124). All three live INSIDE the retired
  # landing half and exist to stop a bad trailer reaching LEG3's ff-merge — and
  # a --from-main chain has no ff-merge to stop: the commit is already on
  # origin/main, which is the precondition the verb asserts before it starts.
  # There is no tip to refuse, so there is no refusal to assert.
  # The roster FIXTURE (the workers.json planted above) stays: it is inert on
  # this path but names the ledger shape the remaining legs would need if the
  # guards ever come back.

  # 4..4c-ii, TIP-MOVED and J-1 PRE-ANCESTRY RETIRED (--from-main).
  # Nine sections asserted the landing-half's ancestry and checkout-state
  # refusals: STALE-BASE recovery and its negative controls (:3885-3935), the
  # TIP-MOVED pin (:3863), the #55 checkout-state discriminator
  # (LOCAL-MAIN-AHEAD / LOCAL-MAIN-DIVERGED / STALE-LOCAL-MAIN, :4161-4196) and
  # the J-1 pre-leg3 ancestry re-check. Every one of those `die` sites is inside
  # the retired block, and every one guards the SAME step: the ff-merge of a
  # branch tip into fork main.
  # A --from-main chain performs no ff-merge. It asserts the commit is ALREADY
  # on origin/main and verifies that assertion against origin/main before doing
  # anything — so there is no branch tip to move, no local checkout to be ahead
  # or diverged, and no base to be stale. The states these arms build cannot
  # arise on the surviving path, which is why they are retired rather than
  # re-pointed: a leg for a state the verb cannot reach is decoration.
  # The rc-5 VOCABULARY those refusals contributed is still pinned, one message
  # shape each, in the #161 unit pins below — those read `chain_refusal_class`
  # out of the script (:1128, outside the block) rather than driving a chain, so
  # they survive the retirement intact.

  # ---- factory #161: the refusal as a STRUCTURED KEY, not prose ------------
  # The corpus measured in #161 holds 3 structured refusal markers and 37
  # prose ones, and every consumer hand-writes the same substring match
  # against CHAIN_DIE_MSG. The chain now stamps extra.refusal_class on its
  # own tools.log row (exit trap), so a reader filters on a key.
  #
  # THE INVARIANT UNDER TEST, and why the message is asserted too: the key
  # must equal the class the prose names (the #161 corpus-level demand), so
  # the prose leg and the key leg are pinned TOGETHER — a fix that changes one
  # without the other reddens here.
  #
  # RE-POINTED (--from-main): this used to read the row an ALREADY-LANDED
  # chain had just written, but ALREADY-LANDED is a landing-half refusal and
  # that fixture is retired with it. REBASE-GATE is the rc-5 refusal that
  # SURVIVES on this path (oc-build refuses the push, :4349), so it carries the
  # same invariant with a live producer: rc 5, prose "REBASE-GATE", key
  # "REBASE-GATE". A hardcoded key or a prose/key drift reddens here.
  _rl="$T/tools-refusal.log"; : > "$_rl"
  _fm="$(fm_land)"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$_rl" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
    FAKE_SHIP_RC=5 FAKE_SHIP_STDERR='OC_DEPLOY_GATE=rebase-conflict: manual conflict resolution required' \
      bash "$SELF" --from-main "$_fm" 2>&1)" || RC=$?
  check_rc "refusal-class-chain-rc5" "$RC" 5
  _rl_row="$(grep '"exit":5' "$_rl" 2>/dev/null | tail -1)"
  if [ -n "$_rl_row" ] && jq -e '.extra.refusal_class == "REBASE-GATE"' >/dev/null 2>&1 <<<"$_rl_row"; then
    ok "refusal-class-key-on-row"
  else bad "refusal-class-key-on-row: row=$(printf '%s' "$_rl_row" | cut -c1-200)"; fi
  # ... and the key must AGREE with the prose the same run printed
  case "$OUT" in *"REBASE-GATE"*) ok "refusal-class-matches-prose" ;; *) bad "refusal-class-matches-prose: $OUT" ;; esac
  # SUPPRESSION ARM: a SUCCESS row must carry NO refusal_class — a field
  # present-but-empty lies about being present.
  _rl2="$T/tools-refusal-ok.log"; : > "$_rl2"
  _fm="$(fm_land)"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$_rl2" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --from-main "$_fm" --wait 5 2>&1)" || RC=$?
  check_rc "refusal-class-success-rc" "$RC" 0
  if grep '"exit":0' "$_rl2" 2>/dev/null | tail -1 | jq -e '.extra.refusal_class == null' >/dev/null 2>&1; then
    ok "refusal-class-absent-on-success"
  else bad "refusal-class-absent-on-success: $(grep '"exit":0' "$_rl2" 2>/dev/null | tail -1 | cut -c1-200)"; fi
  # UNIT PINS on the register itself: every rc-5 vocabulary word the header
  # promises, one message-shape each, read off the die sites (not invented).
  # These do not drive a chain — they eval `chain_refusal_class` (:1128, which
  # is OUTSIDE the retired block) — so the whole rc-5 vocabulary stays pinned
  # even though the landing-half refusals that produce half of it are retired.
  _crc() { # $1=rc $2=msg — awk-EXTRACT chain_refusal_class from $SELF and eval it
    local _body; _body="$(awk '/^chain_refusal_class\(\) \{/{f=1} f{print} f && /^\}$/{exit}' "$SELF")"
    [ -n "$_body" ] || { echo "NO-FUNCTION"; return; }
    ( eval "$_body"; chain_refusal_class "$1" "$2" )
  }
  [ "$(_crc 5 "ALREADY-LANDED (rc 5): contained")" = "ALREADY-LANDED" ] && ok "refusal-class-already-landed" || bad "refusal-class-already-landed"
  [ "$(_crc 5 "NON-FF: rebase")" = "NON-FF" ] && ok "refusal-class-non-ff" || bad "refusal-class-non-ff"
  [ "$(_crc 5 "STALE-BASE (rc 5, caught BEFORE the merge attempt): ...")" = "STALE-BASE" ] && ok "refusal-class-stale-base" || bad "refusal-class-stale-base"
  [ "$(_crc 5 "LOCAL-MAIN-AHEAD (rc 5, NOT a rebase problem): ...")" = "LOCAL-MAIN-AHEAD" ] && ok "refusal-class-local-main-ahead" || bad "refusal-class-local-main-ahead"
  [ "$(_crc 5 "LOCAL-MAIN-DIVERGED (rc 5, NOT a rebase problem): ...")" = "LOCAL-MAIN-DIVERGED" ] && ok "refusal-class-local-main-diverged" || bad "refusal-class-local-main-diverged"
  [ "$(_crc 5 "STALE-LOCAL-MAIN (rc 5, NOT a rebase problem): ...")" = "STALE-LOCAL-MAIN" ] && ok "refusal-class-stale-local-main" || bad "refusal-class-stale-local-main"
  [ "$(_crc 5 "branch tip moved under the chain: ...")" = "TIP-MOVED" ] && ok "refusal-class-tip-moved" || bad "refusal-class-tip-moved"
  [ "$(_crc 5 "REBASE-GATE (something): ...")" = "REBASE-GATE" ] && ok "refusal-class-rebase-gate" || bad "refusal-class-rebase-gate"
  # the fallback: an rc-5 message the register does not know is NAMED as
  # unclassified, never guessed
  [ "$(_crc 5 "some future message")" = "RC5-UNCLASSIFIED" ] && ok "refusal-class-rc5-fallback-names-itself" || bad "refusal-class-rc5-fallback-names-itself"
  # #391 F-5: NOT-ANCESTOR is the ONE rc 5 reachable on the surviving --from-main
  # path, and it used to fall to RC5-UNCLASSIFIED -- so the only refusal a
  # shipper can actually hit had no remedy where it was needed. Driven with the
  # die message's own opening shape, not a token copied from the arm. MUTANT
  # KILLED: deleting the arm turns this RED (verified by running it, not by
  # reading); the RC5-UNCLASSIFIED leg directly above stays green, so the pair
  # discriminates rather than both merely existing.
  [ "$(_crc 5 "--from-main: 1a2b3c4 is NOT an ancestor of origin/main (5d6e7f8) — the flag asserts the commit already LANDED")" = "NOT-ANCESTOR" ] && ok "refusal-class-not-ancestor" || bad "refusal-class-not-ancestor"
  # rc 3/4/6/7/8/9 map to their code classes. NOTE (2026-12-12): rc 7 and rc 9
  # no longer have a PRODUCER in oc-ship (D5 + orphan cleanup removed their only
  # die sites), but `chain_refusal_class` is a live pure function and these two
  # arms still pin its label mapping — the same way the register keeps a label
  # for a code a wrapped tool could surface. The producer absence is asserted
  # separately below, with a positive control.
  [ "$(_crc 3 "fork checkout dirty")" = "PRECONDITION" ] && ok "refusal-class-precondition" || bad "refusal-class-precondition"
  [ "$(_crc 4 "GATE-RED")" = "GATE-RED" ] && ok "refusal-class-gate-red" || bad "refusal-class-gate-red"
  [ "$(_crc 6 "gate infra rc=6")" = "INFRA" ] && ok "refusal-class-infra" || bad "refusal-class-infra"
  [ "$(_crc 7 "gate still in flight")" = "GATE-IN-FLIGHT" ] && ok "refusal-class-gate-in-flight" || bad "refusal-class-gate-in-flight"
  [ "$(_crc 8 "SHIP-WAIT-TIMEOUT")" = "SHIP-WAIT-TIMEOUT" ] && ok "refusal-class-ship-wait-timeout" || bad "refusal-class-ship-wait-timeout"
  [ "$(_crc 9 "SHIP-LOCK-TIMEOUT")" = "TRANSIENT-RETRY" ] && ok "refusal-class-transient-retry" || bad "refusal-class-transient-retry"
  # DEAD-CODE GUARD for D5 and the lock orphan: rc 7 and rc 9 must have NO
  # producer left, and the guard is INSTRUMENTED so a zero is never mistaken for
  # a broken grep. The positive control is the identical pattern against rc 8,
  # which IS still emitted — if the pattern were wrong, the control reddens
  # instead of the guard passing vacuously.
  _producers() { grep -cE "(^|[^a-zA-Z0-9_])die \"[^\"]*\" $1([^0-9]|$)" "$SELF"; }
  [ "$(_producers 8)" -ge 1 ] && ok "dead-rc-guard-positive-control: rc 8 still has a producer" \
    || bad "dead-rc-guard-positive-control: rc 8 has no producer — the guard below would be vacuous"
  [ "$(_producers 7)" -eq 0 ] && ok "dead-rc-7-has-no-producer" \
    || bad "dead-rc-7-has-no-producer: a die 7 survives, so rc 7 is LIVE and its remedy arm must not have been deleted"
  [ "$(_producers 9)" -eq 0 ] && ok "dead-rc-9-has-no-producer" \
    || bad "dead-rc-9-has-no-producer: a die 9 survives, so rc 9 is LIVE and its remedy arm must not have been deleted"
  # rc 0 and rc 2 carry NO class: success and usage are not refusals
  [ -z "$(_crc 0 "")" ] && ok "refusal-class-none-on-success" || bad "refusal-class-none-on-success"
  [ -z "$(_crc 2 "unknown arg")" ] && ok "refusal-class-none-on-usage" || bad "refusal-class-none-on-usage"
  # restore for the tests that follow
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main

  # §5 (gated-sha) RETIRED (--from-main), and with it the `$T/fake-gh` shim,
  # the `gate_receipt()` writer and the #672 CARRIED-FORWARD banner legs.
  # Every arm here drove `--sha/--branch --gated-sha` to exercise LEG1's gate
  # ADOPTION inside the retired landing half (tools/ship/oc-ship :3239–:4220):
  # `gh run view` on a named run, the receipt it reads, and the #672 mode
  # banner that had to say CARRIED-FORWARD because no leg ran. A --from-main
  # chain dispatches no gate, adopts no run and reads no receipt — measured:
  # it completes to SWAPPED with OC_GH pointed at a nonexistent binary — so
  # there is no gate leg here to measure and no gh to shim.
  # WHAT REPLACED IT: §1's `from-main-dispatches-no-gate` asserts the absence
  # directly (empty fake-prchecks log), and §3–§3e assert the LEG4 rc map the
  # from-main path really does traverse.

  # ---- #158: LEG1 CONSUMES THE GATE RECEIPT -- RETIRED (--from-main) --------
  # Arms (a)–(l) each corrupted ONE field of a gate receipt and asserted the
  # rc-1/2/3/4/7 refusal classes raised by the receipt check in the landing
  # half (oc-ship :3708), plus the `artifact-stage-sha-bound` leg on the LEG4
  # ship argv. A --from-main chain runs no LEG1 and consumes no receipt, so
  # none of those classes is reachable. The SURVIVING #158 coverage is the
  # LEG4b/LEG5b verifier block below, which this path does run.

  # ---- #158: LEG4b/LEG5b CONSUME THE TWO VERIFIER VERDICTS ----------------
  # MIGRATED to --from-main (this was a landing-half section). The stages it
  # asserts are oc-ship :4393 (LEG4 verify-job OK) and :4662 (LEG5
  # verify-artifact OK) — both AFTER the retired landing half ends at :4220, so
  # a from-main chain runs them exactly as the landing chain did. The carrier
  # run id is read off the deploy's own `SHIP-WAIT: run 4242` line (:4386), not
  # off a gate, so nothing here needs LEG1.
  # WHAT THIS CAN AND CANNOT CLAIM NOW: the receipt legs that used to precede
  # this block proved the GREEN was ABOUT the shipped sha. They are retired
  # above with the landing half, so this block proves the surviving half of the
  # claim — that the carrier RUN built the sha, and that the bytes on disk are
  # the artifact whose identity gates passed. "This run is evidence about this
  # sha" is a claim about BOTH; the second half is what a from-main chain can
  # still be held to. oc-ship asks the two tools that own those questions,
  # through their own CLIs, and refuses on their verdict (rc 4 reused: a chain
  # bookkeeping fault, no new rc class).
  # Every arm below removes exactly ONE binding, so a leg that reddens on all
  # of them cannot be told from one that reddens on any.
  # The verifiers are STUBBED for the whole suite (OC_VERIFY_JOB_BIN /
  # OC_VERIFY_ARTIFACT_BIN exported at fixture setup): a real oc-verify-job
  # shells out to gh, i.e. network inside a selftest, and a real
  # oc-verify-artifact would read the box's installed binary.
  # POSITIVE CONTROL: both verdicts consumed, the chain ships, and BOTH argv
  # lines name the landed sha — without this, every refusal arm below would
  # pass on a stage that never executed at all.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  _b="$(fm_land)"
  RC=0; OUT="$(FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" \
    run_chain --from-main "$_b" --wait 5 2>&1)" || RC=$?
  check_rc "bind-positive-control" "$RC" 0
  grep -q "LEG4 verify-job OK run=4242 sha=$_b" "$T/journal.log" \
    && ok "bind-positive-journal-build" || bad "bind-positive-journal-build: $(grep -c . "$T/journal.log" 2>/dev/null) journal lines"
  grep -q "LEG5 verify-artifact OK sha=$_b run=4242" "$T/journal.log" \
    && ok "bind-positive-journal-artifact" || bad "bind-positive-journal-artifact"
  # WHAT was asked, not just that something was asked: the build verdict must be
  # about the run oc-deploy polled AND the sha being shipped.
  grep -qF "4242 $_b" "$T/vj.log" 2>/dev/null \
    && ok "bind-positive-job-asked-about-run-and-sha" \
    || bad "bind-positive-job-asked-about-run-and-sha: $(cat "$T/vj.log" 2>/dev/null || echo '<verifier never called>')"
  # The artifact verdict must name the sha as its --source AND pin the bytes it
  # expects to the identity oc-swap recorded — an unpinned artifact check would
  # verify "some binary".
  ART_SHA="$(sha256sum "$T/fake-swapped" | awk '{print $1}')"
  grep -qF -- "--source $_b" "$T/va.log" 2>/dev/null \
    && ok "bind-positive-artifact-asked-about-sha" \
    || bad "bind-positive-artifact-asked-about-sha: $(cat "$T/va.log" 2>/dev/null || echo '<verifier never called>')"
  grep -qF -- "--run-id 4242" "$T/va.log" 2>/dev/null \
    && ok "bind-positive-artifact-asked-about-run" || bad "bind-positive-artifact-asked-about-run"
  grep -qF -- "--expect-sha $ART_SHA" "$T/va.log" 2>/dev/null \
    && ok "bind-positive-artifact-pins-installed-bytes" \
    || bad "bind-positive-artifact-pins-installed-bytes: expected --expect-sha $ART_SHA"
  # THE ACCEPTANCE LEG ITSELF (#158): the SAME SHA seen at BOTH surviving
  # verifier stages. The legs above each prove their own stage ran and named *a*
  # sha; neither proves they named the SAME one, which is the claim ("the build
  # whose verdict LEG4 consumed is the artifact LEG5 checked"). Read off the ONE
  # journal of the ONE chain above, so the two readings cannot come from two
  # different runs, and the stage prefix is part of every pattern — a leg that
  # grepped only for "$_b" would pass on a chain whose stages each named a
  # DIFFERENT sha.
  # (The third stage this leg used to include was LEG1's gate receipt. It is
  # retired with the landing half, so the leg now asserts the two stages this
  # verb still runs — a narrower claim, stated rather than quietly dropped.)
  _3_build="$(grep -c "LEG4 verify-job OK run=4242 sha=$_b" "$T/journal.log" 2>/dev/null || true)"
  _3_art="$(grep -c "LEG5 verify-artifact OK sha=$_b run=4242" "$T/journal.log" 2>/dev/null || true)"
  if [ "${_3_build:-0}" -ge 1 ] && [ "${_3_art:-0}" -ge 1 ]; then
    ok "verifier-stages-name-the-same-sha"
  else
    bad "verifier-stages-name-the-same-sha: build=$_3_build artifact=$_3_art (each must be >=1 in ONE journal)"
  fi
  # ...and both verifiers were ASKED about the same subject the swap recorded,
  # not merely about the string the chain was told to ship.
  if [ "$(cat "$T/state/deployed.sha" 2>/dev/null)" = "$_b" ] \
     && grep -qF "4242 $_b" "$T/vj.log" 2>/dev/null \
     && grep -qF -- "--source $_b" "$T/va.log" 2>/dev/null; then
    ok "verifier-subject-equals-swapped-subject"
  else
    bad "verifier-subject-equals-swapped-subject: marker=$(cat "$T/state/deployed.sha" 2>/dev/null || echo '<absent>') vj=$(tail -n 1 "$T/vj.log" 2>/dev/null) va=$(tail -n 1 "$T/va.log" 2>/dev/null)"
  fi
  # CONTROL for the leg above: the same greps must FAIL on a sha that is not
  # the shipped one, so the pattern set is not satisfied by any 40-hex.
  _3_other="1111111111111111111111111111111111111111"
  if grep -q "LEG4 verify-job OK run=4242 sha=$_3_other" "$T/journal.log" 2>/dev/null \
     || grep -qF -- "--source $_3_other" "$T/va.log" 2>/dev/null; then
    bad "two-stage-same-sha-control: an unrelated sha matched the stage patterns"
  else
    ok "two-stage-same-sha-control"
  fi
  # BUILD REFUSAL (verifier rc 4 = REF-MISMATCH): the carrier run is GREEN but
  # it built another commit. rc 4, the verifier's own diagnosis surfaced, and
  # the chain must NOT reach the swap — the message claims "nothing was
  # swapped", so this arm MEASURES that claim instead of trusting it.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  _b="$(fm_land)"
  RC=0; OUT="$(FAKE_VJ_RC=4 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" \
    run_chain --from-main "$_b" --wait 5 2>&1)" || RC=$?
  check_rc "bind-job-ref-mismatch-refused" "$RC" 4
  case "$OUT" in *"BUILD-IDENTITY-UNBOUND"*) ok "bind-job-ref-mismatch-names-binding" ;;
                 *) bad "bind-job-ref-mismatch-names-binding: $OUT" ;; esac
  case "$OUT" in *"REF-MISMATCH"*) ok "bind-job-ref-mismatch-surfaces-verifier-diagnosis" ;;
                 *) bad "bind-job-ref-mismatch-surfaces-verifier-diagnosis: $OUT" ;; esac
  grep -q "LEG4 verify-job REFUSED rc=4" "$T/journal.log" \
    && ok "bind-job-ref-mismatch-journal-refused" || bad "bind-job-ref-mismatch-journal-refused"
  grep -q "LEG5 swap poll start" "$T/journal.log" \
    && bad "bind-job-ref-mismatch-swapped-anyway: chain reached LEG5 after refusing the build" \
    || ok "bind-job-ref-mismatch-stopped-before-swap"
  [ -f "$T/state/deployed.sha" ] \
    && bad "bind-job-ref-mismatch-marker-written: $(cat "$T/state/deployed.sha")" \
    || ok "bind-job-ref-mismatch-marker-absent"
  [ -s "$T/va.log" ] && bad "bind-job-ref-mismatch-artifact-verifier-ran (a refused build must not reach the artifact stage)" \
    || ok "bind-job-ref-mismatch-artifact-stage-unreached"
  # ---- #387: rc 6 UNREADABLE IS NOT rc 3/4/5 UNBOUND ----------------------
  # #383 split the verifier's rc 5 (NOT-FOUND — the API ANSWERED 404) from rc 6
  # (UNREADABLE — the box could not ASK), because the two carry OPPOSITE
  # remedies: rc 3/4/5 are verdicts ("this run is not the evidence you need"),
  # rc 6 is a blindness ("the instrument failed — retry the LOOKUP, and never
  # re-dispatch a build that may already be GREEN"). LEG4 is the only consumer
  # of that split on the ship side, and its pass-through is a verbatim
  # `return "$rc"` (shipchain_verify_job_binding), so nothing but an END-TO-END
  # leg pins the arm: a refactor that folded rc 6 back into the unbound arm
  # would restore the exact #383 defect — measured 2026-12-12, a TLS blip told
  # a lane its four-minute-GREEN build did not exist and cost a ~25 min
  # re-dispatch — with every other leg in this file still green.
  #
  # The two arms below are asserted as a PAIR and that pairing is the point:
  # either one alone is satisfied by a chain that treats both codes the same
  # way (both refused, both die non-zero, both say "identity"). Only the pair
  # proves the codes land in DISTINCT arms, which is what #383 bought.
  # rc 6 -> die 6, BUILD-IDENTITY-UNREADABLE, and the unbound token ABSENT.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  RC=0; OUT="$(FAKE_VJ_RC=6 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "bind-job-unreadable-dies-6" "$RC" 6
  case "$OUT" in *"BUILD-IDENTITY-UNREADABLE"*) ok "bind-job-unreadable-names-unreadable" ;;
                 *) bad "bind-job-unreadable-names-unreadable: $OUT" ;; esac
  # THE COLLAPSE DETECTOR: the token this arm must NOT speak. On the #383
  # regression the chain prints UNBOUND for rc 6, and every other assertion in
  # this block (a non-zero rc, a refusal, "identity" in the message, no swap)
  # still holds — which is precisely why the absence assert is the one that
  # carries the issue.
  case "$OUT" in *"BUILD-IDENTITY-UNBOUND"*) bad "bind-job-unreadable-not-unbound: rc 6 fell into the rc 3/4/5 arm (the #383 collapse)" ;;
                 *) ok "bind-job-unreadable-not-unbound" ;; esac
  # The remedy is the half that makes the split worth having: rc 6 must tell
  # the lane to retry the READ and explicitly forbid the re-dispatch.
  case "$OUT" in *"Retry the LOOKUP, not the build"*) ok "bind-job-unreadable-names-the-remedy" ;;
                 *) bad "bind-job-unreadable-names-the-remedy: $OUT" ;; esac
  case "$OUT" in *"do NOT re-dispatch a build"*) ok "bind-job-unreadable-forbids-redispatch" ;;
                 *) bad "bind-job-unreadable-forbids-redispatch: $OUT" ;; esac
  # ...and the OPPOSITE instruction must not appear, or the two arms share text
  # and the leg above passes on the wrong one.
  case "$OUT" in *"the verdict-with-no-subject"*) bad "bind-job-unreadable-not-the-unbound-wording: the rc 3/4/5 arm's text was emitted for rc 6" ;;
                 *) ok "bind-job-unreadable-not-the-unbound-wording" ;; esac
  case "$OUT" in *"UNREADABLE"*) ok "bind-job-unreadable-surfaces-verifier-diagnosis" ;;
                 *) bad "bind-job-unreadable-surfaces-verifier-diagnosis: $OUT" ;; esac
  grep -q "LEG4 verify-job UNREADABLE rc=6" "$T/journal.log" \
    && ok "bind-job-unreadable-journal-class" || bad "bind-job-unreadable-journal-class: $(grep -c . "$T/journal.log" 2>/dev/null) journal lines"
  grep -q "LEG4 verify-job REFUSED" "$T/journal.log" \
    && bad "bind-job-unreadable-journal-not-refused: rc 6 was journalled as a refusal" \
    || ok "bind-job-unreadable-journal-not-refused"
  grep -q "LEG5 swap poll start" "$T/journal.log" \
    && bad "bind-job-unreadable-swapped-anyway: chain reached LEG5 after an unreadable identity" \
    || ok "bind-job-unreadable-stopped-before-swap"
  [ -f "$T/state/deployed.sha" ] \
    && bad "bind-job-unreadable-marker-written: $(cat "$T/state/deployed.sha")" \
    || ok "bind-job-unreadable-marker-absent"
  # COMPANION, and the discriminator for the leg above: rc 5 (NOT-FOUND, a real
  # verdict) must keep dying 4 with BUILD-IDENTITY-UNBOUND. Without this, a
  # chain that answered EVERY verifier failure with the rc-6 arm would satisfy
  # the block above while making a genuinely missing run look like a transport
  # fault — the inverse defect, equally expensive.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  RC=0; OUT="$(FAKE_VJ_RC=5 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "bind-job-not-found-dies-4" "$RC" 4
  case "$OUT" in *"BUILD-IDENTITY-UNBOUND"*) ok "bind-job-not-found-names-unbound" ;;
                 *) bad "bind-job-not-found-names-unbound: $OUT" ;; esac
  case "$OUT" in *"BUILD-IDENTITY-UNREADABLE"*) bad "bind-job-not-found-not-unreadable: rc 5 was folded into the rc-6 arm" ;;
                 *) ok "bind-job-not-found-not-unreadable" ;; esac
  # The rc the arm NAMES is part of the contract: a reader triaging the failure
  # needs to know which verifier class refused it.
  case "$OUT" in *"BUILD-IDENTITY-UNBOUND (verify-job rc 5)"*) ok "bind-job-not-found-names-its-class" ;;
                 *) bad "bind-job-not-found-names-its-class: $OUT" ;; esac
  grep -q "LEG4 verify-job REFUSED rc=5" "$T/journal.log" \
    && ok "bind-job-not-found-journal-refused" || bad "bind-job-not-found-journal-refused"
  [ -f "$T/state/deployed.sha" ] \
    && bad "bind-job-not-found-marker-written: $(cat "$T/state/deployed.sha")" \
    || ok "bind-job-not-found-marker-absent"
  # ARTIFACT REFUSAL (verifier rc 4): the host IS swapped to $FSHA, so this arm
  # also pins the discriminator against the arm above — the marker must be
  # PRESENT here. Without that, "refused" and "never got there" are the same
  # observation.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  _b="$(fm_land)"
  RC=0; OUT="$(FAKE_VA_RC=4 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" \
    run_chain --from-main "$_b" --wait 5 2>&1)" || RC=$?
  check_rc "bind-artifact-mismatch-refused" "$RC" 4
  case "$OUT" in *"ARTIFACT-IDENTITY-UNBOUND"*) ok "bind-artifact-mismatch-names-binding" ;;
                 *) bad "bind-artifact-mismatch-names-binding: $OUT" ;; esac
  case "$OUT" in *"SHA-MISMATCH"*) ok "bind-artifact-mismatch-surfaces-verifier-diagnosis" ;;
                 *) bad "bind-artifact-mismatch-surfaces-verifier-diagnosis: $OUT" ;; esac
  [ "$(cat "$T/state/deployed.sha" 2>/dev/null)" = "$_b" ] \
    && ok "bind-artifact-mismatch-swap-did-happen" \
    || bad "bind-artifact-mismatch-swap-did-happen: marker=$(cat "$T/state/deployed.sha" 2>/dev/null || echo '<absent>')"
  grep -q "DONE SWAPPED" "$T/journal.log" \
    && bad "bind-artifact-mismatch-claimed-done: a refused artifact still printed the DONE/SWAPPED claim" \
    || ok "bind-artifact-mismatch-no-done-claim"
  # #422 ARTIFACT UNREADABLE (verifier rc 6): the verifier could not ASK, so
  # this is NOT a verdict on the bytes. The chain must die 6 (its existing
  # cannot-tell / INFRA code, the same one LEG4 uses for verify-job rc 6) — NOT
  # 4 — because chain_remedy[4] sends the lane to re-gate, which is exactly the
  # wasted cycle: the swap had already landed and the build was green.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  _b="$(fm_land)"
  RC=0; OUT="$(FAKE_VA_RC=6 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" \
    run_chain --from-main "$_b" --wait 5 2>&1)" || RC=$?
  check_rc "bind-artifact-unreadable-dies-6" "$RC" 6
  case "$OUT" in *"ARTIFACT-IDENTITY-UNREADABLE"*) ok "bind-artifact-unreadable-names-itself" ;;
                 *) bad "bind-artifact-unreadable-names-itself: $OUT" ;; esac
  case "$OUT" in *"ARTIFACT-IDENTITY-UNBOUND"*) bad "bind-artifact-unreadable-not-stamped-as-unbound: an unreadable READ was stamped as the rc-4 gate verdict" ;;
                 *) ok "bind-artifact-unreadable-not-stamped-as-unbound" ;; esac
  case "$OUT" in *"UNPROVEN"*) ok "bind-artifact-unreadable-says-unproven-not-disproven" ;;
                 *) bad "bind-artifact-unreadable-says-unproven-not-disproven: $OUT" ;; esac
  case "$OUT" in *"do NOT re-dispatch a build"*) ok "bind-artifact-unreadable-says-do-not-redispatch" ;;
                 *) bad "bind-artifact-unreadable-says-do-not-redispatch: $OUT" ;; esac
  case "$OUT" in *"verify-artifact rc 6"*) ok "bind-artifact-unreadable-names-its-class" ;;
                 *) bad "bind-artifact-unreadable-names-its-class: $OUT" ;; esac
  grep -q "LEG5 verify-artifact UNREADABLE rc=6" "$T/journal.log" \
    && ok "bind-artifact-unreadable-journal-line" || bad "bind-artifact-unreadable-journal-line"
  [ "$(cat "$T/state/deployed.sha" 2>/dev/null)" = "$_b" ] \
    && ok "bind-artifact-unreadable-swap-did-happen" \
    || bad "bind-artifact-unreadable-swap-did-happen: marker=$(cat "$T/state/deployed.sha" 2>/dev/null || echo '<absent>')"
  grep -q "DONE SWAPPED" "$T/journal.log" \
    && bad "bind-artifact-unreadable-claimed-done: an UNREADABLE artifact verdict still printed the DONE/SWAPPED claim" \
    || ok "bind-artifact-unreadable-no-done-claim"
  # The refusal-class the ledger files this under must be the INFRA class, not
  # the gate verdict: chain_refusal_class(6) reads REFUSAL_RC_CLASS["6"]="INFRA"
  # — no new class key. Pinned so a future re-code cannot silently re-file it.
  _rcls="$(python3 "$TOOLS_DIR/lib/oc_chain_predicates.py" chain_refusal_class 6 "ARTIFACT-IDENTITY-UNREADABLE (verify-artifact rc 6)" 2>/dev/null || true)"
  [ "$_rcls" = "INFRA" ] && ok "bind-artifact-unreadable-refusal-class-infra" \
    || bad "bind-artifact-unreadable-refusal-class-infra: got '$_rcls'"
  # RUN IDENTITY, not just the sha: an artifact built by ANOTHER run is not the
  # build this chain verified, however green that other run was. The swap
  # records a different run in deployed.meta.json; nothing else differs.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  _b="$(fm_land)"
  RC=0; OUT="$(FAKE_META_RUN_ID=9999 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" \
    run_chain --from-main "$_b" --wait 5 2>&1)" || RC=$?
  check_rc "bind-artifact-run-mismatch-refused" "$RC" 4
  case "$OUT" in *"ARTIFACT-IDENTITY-UNBOUND"*) ok "bind-artifact-run-mismatch-names-binding" ;;
                 *) bad "bind-artifact-run-mismatch-names-binding: $OUT" ;; esac
  case "$OUT" in *"run 9999"*) ok "bind-artifact-run-mismatch-names-the-artifact-run" ;;
                 *) bad "bind-artifact-run-mismatch-names-the-artifact-run: $OUT" ;; esac
  case "$OUT" in *"run was 4242"*) ok "bind-artifact-run-mismatch-names-the-verified-run" ;;
                 *) bad "bind-artifact-run-mismatch-names-the-verified-run: $OUT" ;; esac
  [ -s "$T/va.log" ] && bad "bind-artifact-run-mismatch-verifier-ran (the run ids differ before any verifier call)" \
    || ok "bind-artifact-run-mismatch-refused-without-asking"
  # A VERIFIER THAT NEVER RAN IS NOT A VERDICT. Both stages must refuse when
  # their tool is absent, because the alternative reading — "no verdict, no
  # complaint" — is the fail-open class this whole stage exists to close. The
  # two stages are separated on purpose: the artifact function returns 1 for
  # BOTH "no deployed.meta.json" and "verifier absent", so a leg that only
  # covered the first would not notice the second being collapsed.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  _b="$(fm_land)"
  RC=0; OUT="$(OC_VERIFY_JOB_BIN="$T/no-such-verifier" \
    run_chain --from-main "$_b" --wait 5 2>&1)" || RC=$?
  check_rc "bind-job-verifier-absent-refused" "$RC" 4
  case "$OUT" in *"BUILD-IDENTITY-UNBOUND"*) ok "bind-job-verifier-absent-names-binding" ;;
                 *) bad "bind-job-verifier-absent-names-binding: $OUT" ;; esac
  case "$OUT" in *"never produced is not a verdict"*) ok "bind-job-verifier-absent-says-why" ;;
                 *) bad "bind-job-verifier-absent-says-why: $OUT" ;; esac
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  _b="$(fm_land)"
  RC=0; OUT="$(OC_VERIFY_ARTIFACT_BIN="$T/no-such-verifier" \
    run_chain --from-main "$_b" --wait 5 2>&1)" || RC=$?
  check_rc "bind-artifact-verifier-absent-refused" "$RC" 4
  case "$OUT" in *"ARTIFACT-IDENTITY-UNBOUND"*) ok "bind-artifact-verifier-absent-names-binding" ;;
                 *) bad "bind-artifact-verifier-absent-names-binding: $OUT" ;; esac
  case "$OUT" in *"never produced is not a verdict"*) ok "bind-artifact-verifier-absent-says-why" ;;
                 *) bad "bind-artifact-verifier-absent-says-why: $OUT" ;; esac

  # §5b–§5h RETIRED (--from-main). The patch-id carry-forward (#2520/#158),
  # its #325 journal-honesty control, the content-differs control, the #153
  # identity-token family and the #295/#90/#317 push-arm adoption controls all
  # measure LEG1's decision to ADOPT or CARRY a gate run — code that exists
  # only inside the retired landing half (:3239–:4220). A --from-main chain
  # neither dispatches nor adopts, so every arm here was unreachable.

  # §6 (gated-run), §1f–§1j and §6a–§6c-EXHAUSTED RETIRED (--from-main).
  # This was the largest gate family: the #92 superseder end-to-end, its three
  # guards, the #210 re-arm witness, the patch-id job match, the #90 slug
  # validation and the #317 transport retry with its narrow/exhausted controls.
  # All of it drives `--gated-run <id>` so LEG1 attaches to a named run inside
  # the retired landing half (:3239–:4220). A --from-main chain attaches to
  # nothing.
  # §1j's #210 half is NOT lost: `chain_rearm_action()` (:385) is a free
  # function OUTSIDE the block, and §1c/§1c1–§1c3 below still drive it.

  # 7. journaling failure is LOUD and NEVER FATAL (2026-09-11, defect fix lane
  # 4b4463d5). A journal write that could never succeed (stamping a kind absent
  # from oc-ledger's enum -> permanent rc 2) was swallowed by `|| true`, making
  # it byte-identical to success: 216/216 real stamps died and no chain ever had
  # a ledger trail. Copy the tool beside a fake oc-ledger that rejects the kind
  # (exactly what the real one did) and assert the chain still completes AND
  # says so on stderr.
  # NOTE: OC_TOOLS_NOLOG must be forced OFF here — it routes journal() to stderr
  # and would bypass the ledger path under test. The battery exports it =1
  # globally, so neutralize it explicitly and redirect the tool log instead.
  mkdir -p "$T/bin"
  cp "$SELF" "$T/bin/oc-ship"
  # #158: the LEG1 receipt check calls oc_job_sha, sourced from
  # tools/lib/oc-patch.sh by RELATIVE path. A bare copy of the tool resolves
  # TOOLS_DIR to $T/bin, so without lib/ the check refuses rc 7 (helper
  # unavailable) and reddens every journal arm for a fixture reason.
  cp -r "$(cd "$(dirname "$SELF")/.." && pwd)/lib" "$T/bin/lib"
  mkdir -p "$T/bin/state"
  cat > "$T/bin/state/oc-ledger" <<'EOF'
#!/usr/bin/env bash
echo "oc-ledger: stamp: unknown kind 'shipchain' (v1.2 vocabulary — see header)" >&2
exit 2
EOF
  chmod +x "$T/bin/state/oc-ledger"
  run_chain_plain() { # as run_chain, but the LEDGER path (no OC_SHIPCHAIN_LEDGER)
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$T/tools.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
      bash "$T/bin/oc-ship" "$@"
  }
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(run_chain_plain --from-main "$(fm_land)" --wait 5 2>&1)" || RC=$?
  check_rc "journal-fail-nonfatal" "$RC" 0
  case "$OUT" in *"WARNING — ledger journaling FAILED (rc=2)"*) ok "journal-fail-loud" ;; *) bad "journal-fail-loud: $OUT" ;; esac
  case "$OUT" in *"unknown kind 'shipchain'"*) ok "journal-fail-shows-stderr" ;; *) bad "journal-fail-shows-stderr" ;; esac
  case "$OUT" in *"journal line(s) lost"*) ok "journal-fail-summary" ;; *) bad "journal-fail-summary" ;; esac
  case "$OUT" in *SWAPPED*) ok "journal-fail-chain-completed" ;; *) bad "journal-fail-chain-completed" ;; esac

  # 8. a WORKING ledger path stays quiet — no false alarm, and the summary stays
  # silent (the counter only speaks when lines were actually lost).
  printf '#!/usr/bin/env bash\nexit 0\n' > "$T/bin/state/oc-ledger"; chmod +x "$T/bin/state/oc-ledger"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(run_chain_plain --from-main "$(fm_land)" --wait 5 2>&1)" || RC=$?
  check_rc "journal-ok-rc" "$RC" 0
  case "$OUT" in *"journaling FAILED"*) bad "journal-ok-no-false-alarm" ;; *) ok "journal-ok-no-false-alarm" ;; esac
  case "$OUT" in *"line(s) lost"*) bad "journal-ok-no-false-summary" ;; *) ok "journal-ok-no-false-summary" ;; esac

  # 8b. (#664) the remedy must name the cause it can ESTABLISH, and no other.
  # The #21 fix branched 143|137 correctly but left the KINDS hypothesis as the
  # catch-all, so rc=4 — with_lock's lock timeout, where the stamp was never
  # attempted — was answered with "oc-ledger must accept kind 'shipchain'", and a
  # lane following it edits KINDS for nothing while the contention stays. Two
  # lanes reported this against the same live rows (40427d4f, 462181e9).
  cat > "$T/bin/state/oc-ledger" <<'EOF'
#!/usr/bin/env bash
printf 'oc-ledger: lock timeout on workers-ledger.json.lock after 90s\n' >&2
exit 4
EOF
  chmod +x "$T/bin/state/oc-ledger"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(run_chain_plain --from-main "$(fm_land)" --wait 5 2>&1)" || RC=$?
  check_rc "journal-rc4-nonfatal" "$RC" 0
  case "$OUT" in *"cause: rc=4"*) ok "journal-rc4-names-lock" ;;
    *) bad "journal-rc4-names-lock: $OUT" ;; esac
  case "$OUT" in *"stamp was never attempted"*) ok "journal-rc4-says-never-attempted" ;;
    *) bad "journal-rc4-says-never-attempted" ;; esac
  # the discriminating negative: rc 4 must NOT print the KINDS remedy
  case "$OUT" in *"must accept kind 'shipchain'"*) bad "journal-rc4-no-kinds-advice" ;;
    *) ok "journal-rc4-no-kinds-advice" ;; esac

  # 8c. rc 2 KEEPS the KINDS advice — the split must not throw away the case the
  # advice is right for (oc-ledger:858 dies 2 on an unknown kind).
  cat > "$T/bin/state/oc-ledger" <<'EOF'
#!/usr/bin/env bash
printf "oc-ledger: stamp: unknown kind 'shipchain' (v1.2 vocabulary — see header)\n" >&2
exit 2
EOF
  chmod +x "$T/bin/state/oc-ledger"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(run_chain_plain --from-main "$(fm_land)" --wait 5 2>&1)" || RC=$?
  case "$OUT" in *"must accept kind 'shipchain'"*) ok "journal-rc2-keeps-kinds-advice" ;;
    *) bad "journal-rc2-keeps-kinds-advice: $OUT" ;; esac
  case "$OUT" in *"cause: not established"*) bad "journal-rc2-not-neutral" ;;
    *) ok "journal-rc2-not-neutral" ;; esac

  # 8d. an UNEXPECTED rc gets no asserted cause at all.
  cat > "$T/bin/state/oc-ledger" <<'EOF'
#!/usr/bin/env bash
printf 'oc-ledger: something unrecognised\n' >&2
exit 9
EOF
  chmod +x "$T/bin/state/oc-ledger"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(run_chain_plain --from-main "$(fm_land)" --wait 5 2>&1)" || RC=$?
  case "$OUT" in *"cause: not established for rc=9"*) ok "journal-rc9-cause-neutral" ;;
    *) bad "journal-rc9-cause-neutral: $OUT" ;; esac
  case "$OUT" in *"must accept kind 'shipchain'"*) bad "journal-rc9-no-kinds-advice" ;;
    *) ok "journal-rc9-no-kinds-advice" ;; esac
  case "$OUT" in *"cause: rc=4"*) bad "journal-rc9-not-rc4" ;;
    *) ok "journal-rc9-not-rc4" ;; esac

  # §9–§11 RETIRED (--from-main). The rc-5 resume-poll contract — "a gate
  # still in flight is NON-TERMINAL, never infra" — is a property of LEG1's
  # gate poll inside the retired landing half (:3239–:4220). A --from-main
  # chain polls no gate, so it can neither resume one to green (9), exhaust
  # one to rc 7 (10), nor hit rc 5 with no run id (11). The producer,
  # `run_chain_inflight` + `$T/fake-prchecks-inflight`, existed only for them.
  # THE WAKE CONTRACT THEY FED IS STILL COVERED: §11c–§11f and §14 drive
  # `_chain_wake_arming_lane` (:430, outside the block), re-pointed below to
  # an rc 5 that a from-main chain CAN reach.

  # THE rc-5 PRODUCER for every wake leg below. §9-11 used to make the gate
  # resume-poll die rc 5 (and rc 7 when exhausted) through run_chain_inflight.
  # A --from-main chain polls no gate, so the equivalent LIVE rc-5 death is the
  # REBASE-GATE refusal: oc-build refuses the push (rc 5, token
  # OC_DEPLOY_GATE=<cause>) and oc-ship maps it to the same rc 5 the wake
  # predicate keys on. Measured on this path: rc 5, journal
  # "LEG4 ship REBASE-GATE rebase-conflict", wake fires carrying EXITED rc=5.
  # rc 7 has NO from-main source — the only rc-7 die is "gate still in flight
  # after N resume-polls" (:3571), inside the retired landing half — so the
  # rc-7-specific arms below assert the rc-5 wake instead. The rc-7 wake itself
  # is REPORTED as untestable from the blessed verb rather than propped up by a
  # fixture that cannot reach it.
  wake_rc5() {  # [extra env assignments...] -- a from-main chain that dies rc 5
    local _fmw; _fmw="$(fm_land)"
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
    FAKE_SHIP_RC=5 FAKE_SHIP_STDERR='OC_DEPLOY_GATE=rebase-conflict: manual conflict resolution required' \
      bash "$SELF" --from-main "$_fmw" --wait 5 "$@"
  }
  wake_green() {  # a from-main chain that SHIPS cleanly (rc 0)
    local _fmw; _fmw="$(fm_land)"
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --from-main "$_fmw" --wait 5 "$@"
  }

  # 11c. A structured NON-ZERO exit wakes the arming lane (#662). The header
  # promises the daemon resumes on a structured exit, but that resume is a BOOT-
  # TIME in-flight classifier: a lane that armed a chain and settled is logged
  # completed_before_kill and never woken, so landed-but-unshipped work stalls
  # until a human re-reads the chain. Measured: 21 PRE-ANCESTRY MISS rows;
  # specimen 151d06227 / chain oc-ship-626-104449, unlanded 7h20m. The wake is on
  # the TOOL side, so it holds whatever the daemon's classifier does or does not
  # do. Stub binary records the call instead of notifying anything real.
  cat > "$T/bin/opencrabs" <<'EOF'
#!/usr/bin/env bash
echo "NOTIFY-CALLED: $*" >> "${WAKELOG:-/dev/null}"
exit 0
EOF
  chmod +x "$T/bin/opencrabs"
  rm -f "$T/journal.log" "$T/wake.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    wake_rc5 2>&1)" || RC=$?
  check_rc "wake-rc5-exit-code" "$RC" 5
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"EXITED rc=5"*) ok "wake-rc5-fires" ;;
    *) bad "wake-rc5-fires: [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"--sender oc-ship"*) ok "wake-rc5-sender" ;;
    *) bad "wake-rc5-sender" ;; esac
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"$LEG_UUID"*) ok "wake-rc5-targets-env-lane" ;;
    *) bad "wake-rc5-targets-env-lane" ;; esac

  # 11d. the opt-out suppresses, and the chain's own rc is UNCHANGED either way --
  # a wake is a notification, never a verdict, and rc is the audit surface.
  rm -f "$T/wake.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_NO_WAKE=1 \
    OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    wake_rc5 2>&1)" || RC=$?
  check_rc "wake-nowake-exit-code-unchanged" "$RC" 5
  [ -s "$T/wake.log" ] && bad "wake-nowake-suppressed" || ok "wake-nowake-suppressed"

  # 11d1. #55: the wake must carry the chain's OWN die text, not the rc legend.
  # The legend is keyed on the CODE, and rc 5's vocabulary covers causes with
  # opposite remedies, so a legend can contradict the very run that armed it. Measured
  # 2026-10-25 (ledger n=15480): the wake said "rebase onto fork main and
  # re-gate" while the same run's journal said "Do NOT rebase" -- following the
  # wake would have rewritten a correctly-based gated tip and burned a ~26-min
  # gate. MUTANT KILLED: reverting _rem to chain_remedy-only turns the first
  # leg RED, because the legend has no die text to carry.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-55" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" CHAIN_INTENT=1 \
    CHAIN_DIE_MSG="LOCAL-MAIN-AHEAD (rc 5): sentinel-die-text" \
    _chain_wake_arming_lane 5 ) >/dev/null 2>&1 || true
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"sentinel-die-text"*) ok "wake-carries-the-die-text" ;;
    *) bad "wake-carries-the-die-text: [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac
  # #55 MUTANT: make _rem fall back to chain_remedy unconditionally -> this leg
  # must go RED. It forbids the LEGEND's own marker ("its own message is
  # unavailable"), not the pre-#55 wording "rebase onto fork main": that string
  # no longer exists in the legend at all, so forbidding it could never fail and
  # the leg would have been decoration (CODE.md item 3). Caught by running the
  # mutant, not by reading. NOTE: the marker moved here from "EIGHT causes" when
  # #391 F-5 retired that count -- the two legs below are a PAIR (one forbids,
  # one requires) and a marker rename must move BOTH, or the forbid-leg passes
  # vacuously while the require-leg reddens.
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"its own message is unavailable"*) bad "wake-must-not-carry-the-legend-when-a-die-text-exists" ;;
    *) ok "wake-prefers-die-text-over-legend" ;; esac
  # ...and with NO die text (a signal, or a wrapped tool's own rc) the legend is
  # still the fallback: the disclosure must not become a silence.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-55b" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" CHAIN_INTENT=1 \
    _chain_wake_arming_lane 5 ) >/dev/null 2>&1 || true
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"its own message is unavailable"*) ok "wake-falls-back-to-legend-without-a-die-text" ;;
    *) bad "wake-falls-back-to-legend-without-a-die-text: [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac

  # 11d2. #695 + #137/#138: the wake's STATE CLAIM must be READ, not asserted.
  # rc is not the swap verdict, and the deployed.sha MARKER is not this run's
  # receipt either -- it is a global host marker an EARLIER chain wrote. #137
  # measured 2026-11-22: a --dry-run against an already-deployed sha, dying at a
  # pre-flight guard with ZERO journal rows for that sha, woke claiming the ship
  # had LANDED and the failure was POST-SWAP. Four arms; the POSITIVE CONTROL is
  # what stops a "fix" that simply deletes the LANDED branch.
  mkdir -p "$T/state"
  printf '%s\n' "$FSHA" > "$T/state/deployed.sha"
  # (a) POSITIVE CONTROL: THIS chain's own LEG5 poll confirmed the swap and then
  # it died (the #695 shape: swap confirmed, rc 141 after). SWAPPED=1 is the
  # run-scoped receipt, so the LANDED claim is EARNED here.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-695" SWAPPED=1 \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  _W_SWAPPED="$(cat "$T/wake.log" 2>/dev/null)"
  case "$_W_SWAPPED" in *"LANDED for this sha IN THIS CHAIN"*) ok "wake-swapped-in-chain-claims-landed" ;;
    *) bad "wake-swapped-in-chain-claims-landed: [$_W_SWAPPED]" ;; esac
  case "$_W_SWAPPED" in *"UNSHIPPED"*) bad "wake-swapped-in-chain-claims-unshipped" ;;
    *) ok "wake-swapped-in-chain-claims-unshipped" ;; esac
  # (b) #137 NEGATIVE: the same marker, but THIS chain recorded no swap. The
  # pre-fix code asserted LANDED/POST-SWAP here. BOTH strings must be absent --
  # forbidding the pair is what catches a fix that renames the state but keeps
  # the claim.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-137" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  _W_PREEXIST="$(cat "$T/wake.log" 2>/dev/null)"
  case "$_W_PREEXIST" in *"POST-SWAP"*) bad "wake-preexisting-marker-must-not-claim-post-swap" ;;
    *) ok "wake-preexisting-marker-must-not-claim-post-swap" ;; esac
  case "$_W_PREEXIST" in *"ALREADY swapped"*) bad "wake-preexisting-marker-must-not-claim-already-swapped" ;;
    *) ok "wake-preexisting-marker-must-not-claim-already-swapped" ;; esac
  case "$_W_PREEXIST" in *"THIS chain recorded NO swap"*) ok "wake-preexisting-marker-names-the-real-state" ;;
    *) bad "wake-preexisting-marker-names-the-real-state: [$_W_PREEXIST]" ;; esac
  # (c) #138: rc 3 is PRE-FLIGHT (the legend's own class), so the message must
  # carry the "nothing was dispatched" half AND must not be the post-swap text.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-138" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 3 ) >/dev/null 2>&1 || true
  _W_PREFLIGHT="$(cat "$T/wake.log" 2>/dev/null)"
  case "$_W_PREFLIGHT" in *"PRE-FLIGHT refused"*"nothing was dispatched"*) ok "wake-preflight-rc3-says-nothing-dispatched" ;;
    *) bad "wake-preflight-rc3-says-nothing-dispatched: [$_W_PREFLIGHT]" ;; esac
  case "$_W_PREFLIGHT" in *"POST-SWAP"*) bad "wake-preflight-rc3-must-not-claim-post-swap" ;;
    *) ok "wake-preflight-rc3-must-not-claim-post-swap" ;; esac
  # (d) SWAPPED=1 is a receipt about the sha THIS chain swapped, so it cannot
  # license a LANDED claim when the marker carries a DIFFERENT sha. Without this
  # arm the predicate could be `SWAPPED=1` alone and every arm above would pass.
  printf '%s\n' "1111111111111111111111111111111111111111" > "$T/state/deployed.sha"
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-137c" SWAPPED=1 \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  _W_OTHERSHA="$(cat "$T/wake.log" 2>/dev/null)"
  case "$_W_OTHERSHA" in *"LANDED for this sha"*) bad "wake-swapped-other-sha-must-not-claim-landed" ;;
    *) ok "wake-swapped-other-sha-must-not-claim-landed" ;; esac
  case "$_W_OTHERSHA" in *"UNSHIPPED"*) ok "wake-swapped-other-sha-reads-the-marker" ;;
    *) bad "wake-swapped-other-sha-reads-the-marker: [$_W_OTHERSHA]" ;; esac
  printf '%s\n' "$FSHA" > "$T/state/deployed.sha"
  rm -f "$T/state/deployed.sha" "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-695" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"deployed.sha is ABSENT"*) ok "wake-reads-marker-no-swap" ;;
    *) bad "wake-reads-marker-no-swap: [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac

  # 11d2g. factory #370: THE TRAP'S MEASUREMENT MUST REACH THE WAKE.
  # The #695/#137 arms above all drive the wake with SWAPPED / SWAP_DISPATCHED
  # only -- i.e. they model a chain that has NOT re-read the marker post-mortem.
  # #370's shape is the one they cannot see: the EXIT trap DID re-read it, found
  # THIS sha, journalled DEPLOYED and stamped the manifest DEPLOYED, and set no
  # wake-visible discriminator -- so the wake fell through to the
  # SWAP_DISPATCHED arm and told the arming lane "POST-SWAP failure" over a row
  # that said DEPLOYED. Two surfaces, one event, opposite verdicts, and the wake
  # is the one a lane acts on.
  #
  # These arms drive the REAL wake function against the REAL marker, exactly as
  # the #695 arms do, so the assertion is on the sentence the lane RECEIVES.
  mkdir -p "$T/state"
  printf '%s\n' "$FSHA" > "$T/state/deployed.sha"
  # (a) THE FIX: the trap measured the landing, the poll never confirmed it.
  # This is the exact receipt pair the fixed trap leaves behind on a signal exit
  # (SWAP_DISPATCHED=1 from the dispatch, SWAPPED=0 because the chain died before
  # LEG5 could confirm, SWAPPED_LANDED=1 from the trap's own re-read).
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-370" SWAPPED=0 \
    SWAP_DISPATCHED=1 SWAPPED_LANDED=1 \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 143 ) >/dev/null 2>&1 || true
  _W_370="$(cat "$T/wake.log" 2>/dev/null)"
  # POSITIVE CONTROL: the wake must have FIRED, or every MUST-NOT below passes
  # vacuously on an empty log.
  [ -s "$T/wake.log" ] && ok "wake-370-fired" || bad "wake-370-fired: no wake log"
  case "$_W_370" in *"AFTER this chain stopped"*) ok "wake-370-says-the-swap-landed-after-the-stop" ;;
    *) bad "wake-370-says-the-swap-landed-after-the-stop: [$_W_370]" ;; esac
  case "$_W_370" in *"ALREADY swapped"*) ok "wake-370-says-the-host-is-already-swapped" ;;
    *) bad "wake-370-says-the-host-is-already-swapped: [$_W_370]" ;; esac
  case "$_W_370" in *"Do NOT re-run the swap"*) ok "wake-370-tells-the-lane-not-to-re-run" ;;
    *) bad "wake-370-tells-the-lane-not-to-re-run: [$_W_370]" ;; esac
  # THE DEFECT ITSELF, asserted as a MUST-NOT: this is the exact string the
  # measured incident delivered over a DEPLOYED row.
  case "$_W_370" in *"POST-SWAP failure"*) bad "wake-370-must-not-call-it-a-post-swap-failure: [$_W_370]" ;;
    *) ok "wake-370-must-not-call-it-a-post-swap-failure" ;; esac
  # ...and it must not claim a POLL confirmation, which never happened. Both the
  # poll's own marker phrase and the SWAP_DISPATCHED arm's wording are forbidden.
  case "$_W_370" in *"LEG5 poll confirmed"*|*"SWAP_DISPATCHED=1"*)
      bad "wake-370-must-not-claim-a-poll-confirmation: [$_W_370]" ;;
    *) ok "wake-370-must-not-claim-a-poll-confirmation" ;; esac
  case "$_W_370" in *"did NOT poll-confirm it"*|*"did NOT confirm it"*)
      ok "wake-370-states-the-poll-did-not-confirm" ;;
    *) bad "wake-370-states-the-poll-did-not-confirm: [$_W_370]" ;; esac
  # (b) THE POSITIVE CONTROL FOR THE OLD MEANING: a chain whose own LEG5 poll
  # DID confirm (SWAPPED=1) must keep the #695 text BYTE-IDENTICAL, including
  # when the trap also measured the landing (both receipts held). This is the
  # leg that proves #370 did not overwrite SWAPPED's meaning -- if the fix had
  # been the obvious `SWAPPED=1` in the trap, or if the new branch did not
  # exclude SWAPPED=1, this arm would go red.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-370b" SWAPPED=1 \
    SWAP_DISPATCHED=1 SWAPPED_LANDED=1 \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  _W_370B="$(cat "$T/wake.log" 2>/dev/null)"
  case "$_W_370B" in *"LANDED for this sha IN THIS CHAIN"*) ok "wake-370-poll-confirmed-keeps-its-own-text" ;;
    *) bad "wake-370-poll-confirmed-keeps-its-own-text: [$_W_370B]" ;; esac
  case "$_W_370B" in *"LEG5 poll confirmed the swap (SWAPPED=1)"*)
      ok "wake-370-poll-confirmed-keeps-the-swapped-1-receipt-text" ;;
    *) bad "wake-370-poll-confirmed-keeps-the-swapped-1-receipt-text: [$_W_370B]" ;; esac
  case "$_W_370B" in *"AFTER this chain stopped"*)
      bad "wake-370-poll-confirmed-must-not-take-the-post-mortem-branch: [$_W_370B]" ;;
    *) ok "wake-370-poll-confirmed-must-not-take-the-post-mortem-branch" ;; esac
  # (c) NEGATIVE: the receipt ALONE cannot license a landing when the marker
  # carries a DIFFERENT sha. Same guard as arm (d) above, one receipt over: the
  # new branch sits INSIDE the `_dep = $SHA` predicate, so it must be.
  printf '%s\n' "1111111111111111111111111111111111111111" > "$T/state/deployed.sha"
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-370c" SWAPPED=0 \
    SWAP_DISPATCHED=1 SWAPPED_LANDED=1 \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 143 ) >/dev/null 2>&1 || true
  _W_370C="$(cat "$T/wake.log" 2>/dev/null)"
  case "$_W_370C" in *"ALREADY swapped"*|*"AFTER this chain stopped"*)
      bad "wake-370-receipt-cannot-outrun-the-marker: [$_W_370C]" ;;
    *) ok "wake-370-receipt-cannot-outrun-the-marker" ;; esac
  case "$_W_370C" in *"UNSHIPPED"*) ok "wake-370-receipt-other-sha-reads-the-marker" ;;
    *) bad "wake-370-receipt-other-sha-reads-the-marker: [$_W_370C]" ;; esac
  printf '%s\n' "$FSHA" > "$T/state/deployed.sha"
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-370d" SWAPPED=0 \
    SWAP_DISPATCHED=0 SWAPPED_LANDED=0 \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  # (d) NEGATIVE: the receipt is UNSET (a chain that measured nothing) -> the
  # pre-#370 text. Without this arm a branch that fired on the MARKER ALONE --
  # ignoring the receipt -- would pass (a) and re-create the #137 defect.
  _W_370D="$(cat "$T/wake.log" 2>/dev/null)"
  case "$_W_370D" in *"ALREADY swapped"*|*"AFTER this chain stopped"*)
      bad "wake-370-unset-receipt-must-not-claim-a-landing: [$_W_370D]" ;;
    *) ok "wake-370-unset-receipt-must-not-claim-a-landing" ;; esac
  case "$_W_370D" in *"THIS chain recorded NO swap"*) ok "wake-370-unset-receipt-names-the-real-state" ;;
    *) bad "wake-370-unset-receipt-names-the-real-state: [$_W_370D]" ;; esac
  rm -f "$T/state/deployed.sha" "$T/wake.log"

  # 11d2f. #336: HERMETICITY IS NOT OPT-IN. Every arm above opts in with
  # OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 AND supplies a stub binary, so all of them
  # pass whether the guard keys on the marker or on the state dir. These four
  # arms are the ones that can tell the two apart -- a fix that only remembers to
  # look at the marker leaves arm 1 firing a live notify.
  #
  # A fixture state dir is any state dir that is not this profile's own, which
  # is exactly the harness shape that leaked 5 live wakes on 2026-12-07.
  #
  # TWO HARNESS FACTS these arms must respect, both measured the hard way:
  #
  # (a) OC_SHIPCHAIN_SELFTEST=1 is EXPORTED GLOBALLY by this suite (oc-ship:1071
  #     re-execs itself with it). An arm that leaves it at 1 never reaches the
  #     state-dir guard at all: the OLDER marker guard returns 0 first. So every
  #     arm below pins OC_SHIPCHAIN_SELFTEST=0 to model the PRODUCTION shape --
  #     which is the only shape in which the state-dir guard is the thing under
  #     test. Without this pin arm (1) passes VACUOUSLY (pre-fix code returns 0
  #     on the marker too) and arm (4) can never fire.
  #
  # (b) journal() is defined at oc-ship:2141, AFTER the selftest dispatch at
  #     :1072 -- in suite context it DOES NOT EXIST, so _wake_note's
  #     `command -v journal` fails and no suppression trace is written. The
  #     arms that assert a trace therefore install a journal stub that records
  #     the same line journal would have appended.
  _W_FIXTURE="$T/state-fixture"
  # Declared HERE (not at its use site below): `set -u` makes the 11d2f cleanup
  # reference it before arm (6) would assign it.
  _W_FIXTURE2="$T/state-fixture-env"
  mkdir -p "$_W_FIXTURE"
  printf '%s\n' "$FSHA" > "$_W_FIXTURE/deployed.sha"

  # (1) NEGATIVE, the defect itself: fixture state dir, NO opt-in, PRODUCTION
  # marker state. Pre-fix this calls the notify path; the stub records it and
  # the arm goes RED by name.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$_W_FIXTURE" CHAIN="c-336a" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_SELFTEST=0 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  [ -s "$T/wake.log" ] && bad "wake-fixture-state-dir-without-optin-is-silent: [$(cat "$T/wake.log")]" \
    || ok "wake-fixture-state-dir-without-optin-is-silent"

  # (2) NEGATIVE, the opt-in cannot smuggle the host binary back in: allowed,
  # but NO notify binary pinned. The discriminator is the SUPPRESSION TRACE, not
  # a silent log -- "assert the notify log stayed empty" passes on any code,
  # including code that deleted the wake outright. journal is stubbed because it
  # does not exist in suite context (fact (b) above).
  rm -f "$T/wake.log" "$T/wake-journal.log"
  ( journal() { printf '%s\n' "$*" >> "$T/wake-journal.log"; }
    SHA="$FSHA" STATE_DIR="$_W_FIXTURE" CHAIN="c-336b" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_SHIPCHAIN_SELFTEST=0 WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  if [ -s "$T/wake.log" ]; then
    bad "wake-fixture-optin-without-stub-is-silent: [$(cat "$T/wake.log")]"
  else
    case "$(cat "$T/wake-journal.log" 2>/dev/null)" in
      *"wake SUPPRESSED"*"no stub binary supplied"*) ok "wake-fixture-optin-without-stub-is-silent" ;;
      *) bad "wake-fixture-optin-without-stub-is-silent: no suppression trace [$(cat "$T/wake-journal.log" 2>/dev/null)]" ;;
    esac
  fi

  # (3) POSITIVE CONTROL: the same fixture dir WITH opt-in and stub fires and
  # carries the real text. Without this a fix that deleted the wake entirely
  # would pass both negatives above.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$_W_FIXTURE" CHAIN="c-336c" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_SHIPCHAIN_SELFTEST=0 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"EXITED rc=141"*) ok "wake-fixture-optin-with-stub-fires" ;;
    *) bad "wake-fixture-optin-with-stub-fires: [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac

  # (4) POSITIVE CONTROL, the host side: the profile's OWN state dir must still
  # wake with no opt-in at all -- that is production. OC_HOST_STATE_DIR pins it
  # to a temp path so the arm is hermetic and still exercises the comparison's
  # equal branch. OC_SHIPCHAIN_SELFTEST=0 is REQUIRED here: the suite exports 1
  # and the marker guard would otherwise swallow the wake (fact (a) above).
  rm -f "$T/wake.log"
  mkdir -p "$T/state-host"
  printf '%s\n' "$FSHA" > "$T/state-host/deployed.sha"
  ( SHA="$FSHA" STATE_DIR="$T/state-host" CHAIN="c-336d" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_HOST_STATE_DIR="$T/state-host" \
    OC_SHIPCHAIN_SELFTEST=0 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"EXITED rc=141"*) ok "wake-host-state-dir-needs-no-optin" ;;
    *) bad "wake-host-state-dir-needs-no-optin: [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac
  rm -rf "$_W_FIXTURE" "$_W_FIXTURE2" "$T/state-host"

  # 11d2g. #336 REGRESSION ARMS (Toolsmith, 2026-12-07). The first version of
  # this guard compared `${STATE_DIR:-}` directly. STATE_DIR is not assigned
  # until oc-ship:2458 while this function is called from the EXIT trap at
  # :790-791, so EVERY real chain exiting in 2017..2458 -- the pre-flight window
  # where :2038 FREEZE rc 3 and :2424 STALE-TOOLS rc 3 live -- compared an EMPTY
  # left side, took the fixture branch, and suppressed a wake the lane needed.
  # The direction is QUIET, so no arm above reddens and no lane complains: these
  # two are the only surface that can see it.
  #
  # The fix resolves the chain's precedence (OC_DEPLOY_STATE_DIR then
  # OC_DEV_STATE) on the LEFT and keeps a HOST CONSTANT on the right. BOTH arms
  # are required, because either one alone passes a broken fix:
  #   * (5) fails a fix that keeps reading bare STATE_DIR   -> the silent death
  #   * (6) fails a fix that resolves the SAME chain on BOTH -> tautology, the
  #         comparison is always equal and every fixture wakes live (#336 again)
  #
  # (5) POSITIVE CONTROL for the early-exit window: STATE_DIR unset and NO env
  # override -- the real production shape for the first 441 lines. Must wake.
  # NOTE: the unset must happen INSIDE the subshell. `env -u X func` cannot
  # invoke a shell function at all -- env execs a BINARY, so the call would be
  # a no-op and the arm would read an empty log as "suppressed". Measured here:
  # the first draft of this arm failed for exactly that reason, not for the
  # guard's.
  rm -f "$T/wake.log"
  ( unset STATE_DIR OC_DEPLOY_STATE_DIR OC_DEV_STATE
    SHA="$FSHA" CHAIN="c-336e" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_SELFTEST=0 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 3 ) >/dev/null 2>&1 || true
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"EXITED rc=3"*) ok "wake-early-exit-pre-2458-still-wakes" ;;
    *) bad "wake-early-exit-pre-2458-still-wakes: a real chain dying in the pre-flight window was suppressed [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac

  # (6) NEGATIVE, the tautology kill: a fixture that exports ONLY
  # OC_DEPLOY_STATE_DIR, leaving STATE_DIR unset exactly as it is pre-2458.
  # A fix whose two sides both resolve this chain compares the temp dir to
  # ITSELF, returns equal, and fires -- so this arm goes RED on it.
  mkdir -p "$_W_FIXTURE2"
  printf '%s\n' "$FSHA" > "$_W_FIXTURE2/deployed.sha"
  rm -f "$T/wake.log"
  ( unset STATE_DIR OC_DEV_STATE
    OC_DEPLOY_STATE_DIR="$_W_FIXTURE2" \
    SHA="$FSHA" CHAIN="c-336f" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_SELFTEST=0 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    CHAIN_INTENT=1 _chain_wake_arming_lane 3 ) >/dev/null 2>&1 || true
  [ -s "$T/wake.log" ] && bad "wake-fixture-via-env-only-is-silent: [$(cat "$T/wake.log")]" \
    || ok "wake-fixture-via-env-only-is-silent"

  # 11d3. #48 defect 1: the wake's REMEDY is derived from rc, not hardcoded.
  # Both real stops of one chain falsified the old single sentence: rc=3 was a
  # checkout precondition no gate name can satisfy, rc=6 a dead user bus on a
  # chain ALREADY armed with --gated-run. Two codes whose remedies must DIFFER,
  # each asserting the blanket line's ABSENCE -- a table that repeated it
  # everywhere would otherwise pass a "names the cause" leg on one code alone.
  #
  # rc 7 DROPPED from this loop (2026-12-12, D5): its remedy arm named
  # --gated-run <id>, and rc 7 has no surviving producer, so the arm described a
  # restart the chain cannot reach. The arm below asserts the fallback instead.
  for _rc in 3 6 7; do
    rm -f "$T/wake.log"
    ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-48" \
      OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
      OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
      CHAIN_INTENT=1 _chain_wake_arming_lane "$_rc" ) >/dev/null 2>&1 || true
    case "$_rc" in
      3) _WAKE_3="$(cat "$T/wake.log" 2>/dev/null)" ;;
      6) _WAKE_6="$(cat "$T/wake.log" 2>/dev/null)" ;;
      7) _WAKE_7="$(cat "$T/wake.log" 2>/dev/null)" ;;
    esac
  done
  case "$_WAKE_3" in *"PRECONDITION refused"*) ok "wake-remedy-rc3-is-precondition" ;;
    *) bad "wake-remedy-rc3-is-precondition: [$_WAKE_3]" ;; esac
  case "$_WAKE_6" in *"INFRASTRUCTURE, not a gate"*) ok "wake-remedy-rc6-is-infra" ;;
    *) bad "wake-remedy-rc6-is-infra: [$_WAKE_6]" ;; esac
  # rc 7 has NO producer in oc-ship any more (D5), so its remedy must be the
  # GENERIC fallback, not a gate-name instruction that implies a re-arm path
  # exists. This arm pins the deletion: re-adding an rc-7 remedy arm without an
  # rc-7 producer reddens here, and the assertion is on the generic wording so
  # it cannot pass on an empty wake.
  case "$_WAKE_7" in *"re-read the chain journal for the failing leg"*) ok "wake-remedy-rc7-falls-back-to-generic" ;;
    *) bad "wake-remedy-rc7-falls-back-to-generic: rc 7 has no producer, so no rc-7-specific remedy should exist: [$_WAKE_7]" ;; esac
  case "$_WAKE_7" in *"--gated-run <id>"*) bad "wake-remedy-rc7-does-not-name-a-gate: rc 7 has no producer, so naming a gate re-arm is a phantom instruction" ;;
    *) ok "wake-remedy-rc7-does-not-name-a-gate" ;; esac
  case "$_WAKE_3$_WAKE_6" in *"often needs only --gated-run"*) bad "wake-remedy-drops-the-blanket-line" ;;
    *) ok "wake-remedy-drops-the-blanket-line" ;; esac
  case "$_WAKE_6" in *"--gated-run"*) bad "wake-remedy-rc6-does-not-name-a-gate" ;;
    *) ok "wake-remedy-rc6-does-not-name-a-gate" ;; esac
  case "$_WAKE_3" in *"--gated-run: there is no gate"*) ok "wake-remedy-rc3-warns-against-the-gate" ;;
    *) bad "wake-remedy-rc3-warns-against-the-gate: [$_WAKE_3]" ;; esac

  # 11d4. #48 defect 2: the checkout precondition is read BEFORE the gate. The
  # cost being fixed is TIME-TO-VERDICT, so "rc 3" alone is not the assertion --
  # the prchecks stub logs every call, and an EMPTY log is the receipt that the
  # expensive leg never ran. A mutant that only moved the check after LEG1 would
  # still exit 3 and be caught here.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" checkout -q -b feat-precondition
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "preflight-checkout-rc3" "$RC" 3
  case "$OUT" in *"not main"*) ok "preflight-checkout-names-condition" ;;
    *) bad "preflight-checkout-names-condition: $OUT" ;; esac
  [ -s "$T/prchecks.log" ] && bad "preflight-checkout-gate-not-dispatched: [$(cat "$T/prchecks.log")]" \
    || ok "preflight-checkout-gate-not-dispatched"
  git -C "$T/clone" checkout -q main

  # 11d4-bis. #137: the run-scoped swap receipt must be DECLARED, not merely
  # absent. The arm above is the #137 shape end-to-end -- a REAL chain that dies
  # rc 3 at a precondition having dispatched nothing -- and by the point it dies
  # STATE_DIR is set (:1218) while deployed.sha carries $FSHA (an earlier chain
  # deployed it), so the LANDED branch is REACHABLE. That reachability is what
  # makes this leg non-vacuous; the freeze arm cannot serve here because it dies
  # at :1017, BEFORE STATE_DIR exists, so `_dep` is empty and LANDED is
  # unreachable however the wake is written.
  # Inherit SWAPPED=1 from the environment. The declaration must overwrite it,
  # or a chain that swapped nothing claims the ship LANDED on an inherited
  # variable -- the same defect class as reading the global marker as a receipt.
  printf '%s\n' "$FSHA" > "$T/state/deployed.sha"
  git -C "$T/clone" checkout -q -b feat-envswapped
  rm -f "$T/wake.log"
  RC=0; OUT="$(SWAPPED=1 \
      OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      OC_DEPLOY_STATE_DIR="$T/state" OC_SWAP_TARGET="$T/fake-swapped" \
      OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
      OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
      OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
      bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "preflight-env-swapped-rc3" "$RC" 3
  _W_ENVSW="$(cat "$T/wake.log" 2>/dev/null)"
  # POSITIVE CONTROL: the wake must have FIRED. Without this, a chain that never
  # reached the wake would satisfy the refusal assertion below for the wrong
  # reason -- the exact vacuity this leg exists to avoid.
  [ -s "$T/wake.log" ] && ok "wake-env-swapped-fired" || bad "wake-env-swapped-fired: no wake log"
  case "$_W_ENVSW" in *"LANDED for this sha"*) bad "wake-env-inherited-swapped-must-not-claim-landed: [$_W_ENVSW]" ;;
    *) ok "wake-env-inherited-swapped-must-not-claim-landed" ;; esac
  git -C "$T/clone" checkout -q main
  rm -f "$T/state/deployed.sha"

  # 11e. SWAPPED (rc 0) must NOT wake -- the lane already sees the verdict, and a
  # wake on every success would be the noise this tool's own fan-out was filed for.
  rm -f "$T/wake.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    wake_green 2>&1)" || RC=$?
  check_rc "wake-green-rc0" "$RC" 0
  [ -s "$T/wake.log" ] && bad "wake-green-no-wake" || ok "wake-green-no-wake"

  # 11f. HERMETICITY, and it is DISCRIMINATING: a selftest that forgets the
  # allow-flag must fire NOTHING. Were the guard absent, this leg would reach the
  # real /usr/local/bin/opencrabs and notify this lane for real -- which is why
  # the assertion is on the flag and not on a stub's absence.
  rm -f "$T/wake.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    wake_rc5 2>&1)" || RC=$?
  check_rc "wake-hermetic-exit-code" "$RC" 5
  [ -s "$T/wake.log" ] && bad "wake-hermetic-no-allow-flag" || ok "wake-hermetic-no-allow-flag"

  # 14. #14: a NON-chain invocation must never wake the arming lane. Measured
  #     2026-10-05: `oc-ship --help` piped into a short reader raised
  #     SIGPIPE (awk, rc 141) which, under set -e, aborted BEFORE `exit 0` and
  #     fired the EXIT-trap wake with SHA and STATE_DIR BOTH unset -- so
  #     "${STATE_DIR:-}/deployed.sha" resolved to the ROOT path, was absent, and
  #     the delivered message read "deployed.sha is ABSENT" with the sha rendered
  #     "?". Five occurrences, four lanes, 2026-09-30..10-05. `--eval-docs-skip`
  #     (exit 1/3) is the same class AND is a MANDATED lane invocation
  #     (editor.md:691), so the routine query path woke the querying lane too.
  #     The discriminator is CHAIN_INTENT (set only after the --sha/--branch
  #     checks). These legs are the NEGATIVE half; the wake-rc7-fires and
  #     wake-reads-marker-* legs above are the positive control (they set
  #     CHAIN_INTENT=1).
  # 14a. the pipe itself: rc 0, not 141 (usage() tolerates EPIPE).
  RC=0; ( set -o pipefail; OC_SHIPCHAIN_IMPL=0 bash "$SELF" --help 2>/dev/null | head -2 >/dev/null ) || RC=$?
  check_rc "help-short-pipe-rc0" "$RC" 0
  # 14b. --help does not wake even with the stub armed.
  rm -f "$T/wake.log"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    bash "$SELF" --help 2>&1)" || RC=$?
  check_rc "help-no-wake-rc0" "$RC" 0
  [ -s "$T/wake.log" ] && bad "help-no-wake" || ok "help-no-wake"
  # 14b-bis. #246: `--in-flight` was implemented and selftested while appearing
  #     in NEITHER `--help` nor the RC-CONTRACT row. A flag nobody can discover
  #     does not exist for its users, so the help block is a TESTED SURFACE, not
  #     prose. Two legs: the synopsis line AND the flag's own block -- a tool can
  #     grow a bare synopsis mention while the flag stays undocumented, and that
  #     is exactly the half-measure this pins.
  HELPTXT="$(OC_SHIPCHAIN_IMPL=0 bash "$SELF" --help 2>/dev/null)"
  case "$HELPTXT" in *"oc-ship --in-flight"*) ok "help-lists-in-flight-synopsis" ;;
                   *) bad "help-lists-in-flight-synopsis" ;; esac
  case "$HELPTXT" in *"--in-flight [--n <rows>] Report what is shipping RIGHT NOW"*)
                     ok "help-documents-in-flight-flag" ;;
                   *) bad "help-documents-in-flight-flag" ;; esac
  # factory #457: the arm-time role refusal is a CONTRACT, not an incident
  # note. A reader who is about to arm the chain must be able to find in --help
  # that an editor lane is refused and what the hand-back is. Both halves are
  # asserted: the refusal exists, and the hand-back names the verb the lane MAY
  # call — a help that only says "refused" converts a violation into a stall.
  case "$HELPTXT" in *"REFUSED rc 3 at arm"*) ok "help-457-documents-the-editor-refusal" ;;
                   *) bad "help-457-documents-the-editor-refusal" ;; esac
  case "$HELPTXT" in *"land with oc-land"*) ok "help-457-names-the-hand-back" ;;
                   *) bad "help-457-names-the-hand-back" ;; esac
  case "$HELPTXT" in *"OPENCRABS_SESSION_ID, not"*) ok "help-457-names-the-identity-source" ;;
                   *) bad "help-457-names-the-identity-source" ;; esac
  # And the rc surface the help promises must match the implementation: the verb
  # is READ-ONLY, so it must never reach a chain leg. A fixture ledger that is
  # absent exercises the rc-2 arm -- which must NOT be dressed as "nothing is
  # shipping" (the conflation the verb exists to kill).
  RC=0; INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_LEDGER="$T/nonexistent-ledger" \
    bash "$SELF" --in-flight 2>&1)" || RC=$?
  check_rc "in-flight-no-ledger-rc2" "$RC" 2
  case "$INFL_OUT" in *"nothing shipping"*) bad "in-flight-missing-ledger-not-an-answer" ;;
                     *) ok "in-flight-missing-ledger-not-an-answer" ;; esac

  # 14c. THE DISCRIMINATING LEG: rc 1 -- non-zero, so the pre-#14 predicate WOULD
  #      wake -- yet no chain was attempted. Fixture feat.txt is code, so
  #      --eval-docs-skip answers GATE-REQUIRED rc 1.
  rm -f "$T/wake.log"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" OC_FORK_REPO="$T/clone" \
    bash "$SELF" --eval-docs-skip "$FSHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-rc1" "$RC" 1
  [ -s "$T/wake.log" ] && bad "eval-docs-skip-no-wake" || ok "eval-docs-skip-no-wake"
  # 14d. the predicate directly, intent unset -> suppressed. Positive twin is the
  #      wake-reads-marker-* pair above (same call with CHAIN_INTENT=1).
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-14" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    _chain_wake_arming_lane 141 ) >/dev/null 2>&1 || true
  [ -s "$T/wake.log" ] && bad "wake-no-intent-suppressed" || ok "wake-no-intent-suppressed"


  # 11. FREEZE GUARD (contract fix 2026-09-11, owner word via HQ): a REAL chain
  #     is blocked rc 3 while the freeze file is present, and the sanctioned
  #     override lifts it. OC_SHIPCHAIN_FREEZE_FILE makes this hermetic — the
  #     case never depends on the live .fork-freeze existing.
  printf 'freeze\n' > "$T/freeze"
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_FILE="$T/freeze" \
      bash "$SELF" --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "freeze-blocks-real-chain-rc3" "$RC" 3
  case "$OUT" in *FREEZE*) ok "freeze-message" ;; *) bad "freeze-message: $OUT" ;; esac

  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_FILE="$T/freeze" \
      OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "freeze-override-lifts-block" "$RC" 0

  # Remote-branch pre-flight + the rc-2 precondition split (defect fix
  # 2026-09-11, lane facd50af report). An unpushed branch used to clear
  # pre-flight, burn a gate dispatch and come back "sha not found", which the
  # gate arm then classified INFRA rc=6 — a phantom infra hunt for a missing
  # precondition. The fixture carries a deliberately unpushed branch
  # (`unpushed-fixture`) so both halves are testable.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  RC=0; OUT="$(run_chain --sha "$USHA" --branch unpushed-fixture --dry-run 2>&1)" || RC=$?
  check_rc "branch-preflight-unpushed-rc3" "$RC" 3
  case "$OUT" in
    *unpushed-fixture*) ok "branch-preflight-names-branch" ;;
    *) bad "branch-preflight-names-branch: $OUT" ;;
  esac
  # The pre-flight must fire BEFORE the DRY-RUN success line. Pre-fix this
  # emitted "pre-flight ok ... branch=unpushed-fixture" and exited 0, so
  # asserting the absence of that line is what makes this non-vacuous: the rc
  # assertion alone would pass on any unrelated rc-3 death.
  case "$OUT" in
    *"pre-flight ok"*) bad "branch-preflight-blocks-dispatch: emitted pre-flight ok" ;;
    *) ok "branch-preflight-blocks-dispatch" ;;
  esac
  # The pushed branch must still pass — the pre-flight is not a blanket block.
  RC=0; OUT="$(run_chain --sha "$FSHA" --branch feat --dry-run 2>&1)" || RC=$?
  check_rc "branch-preflight-pushed-passes" "$RC" 0
  # RETIRED with the landing half: `gate-precondition-rc2-not-infra`,
  # `gate-precondition-message` and `gate-precondition-not-labelled-infra`
  # asserted how a LEG1 gate dispatch translated an oc-gate rc 2 (usage /
  # sha-shape / unknown ref) into the chain's rc 3 precondition class, and that
  # the prose said "NOT an infrastructure fault". That translation lived in the
  # LEG1 arm of the deleted block (:3239-4220) and NO gate is dispatched on any
  # surviving path, so an oc-gate rc 2 can no longer be produced -- the state is
  # unreachable, not merely unasserted. The fixture (`fake-prchecks-rc2`) went
  # with it: its only caller was the leg above.

  # #495 (lane 2fbfb2f8 report): an ABBREVIATED --sha must converge. Pre-fix the
  # abbreviation reached oc-gate, which refused it as "short sha refused
  # (carrier inputs are FULL-sha-bound; got N chars)" — correctly — and the
  # chain then died rc 2 telling the lane to "push it and re-run" with the SAME
  # abbreviation. The branch and sha were on the remote and matched exactly, so
  # the message sent the lane to inspect state that was already correct, and the
  # printed command could not succeed for ANY input.
  #
  # The stub below is a faithful model of that refusal: it fails rc 2 on a
  # non-40-char hex argument, exactly as tools/gate/oc-gate:811 does. So this
  # leg asserts the NORMALISATION (the chain must hand it 40 chars), not merely
  # that some chain ran.
  # MUTATION KILL: delete the entry normalisation block and this leg reddens —
  # the chain passes $SHORT_SHA through, the stub refuses, and the rc-2 arm
  # reports the abbreviation. Conversely the MESSAGE split is proven separately
  # below, since with normalisation in place the rc-2 arm is unreachable by this
  # route.
  cat > "$T/fake-prchecks-sha-bound" <<'EOF2'
#!/usr/bin/env bash
# Model oc-gate's OWN refusal (tools/gate/oc-gate:811): carrier inputs are
# FULL-sha-bound. ONLY the first positional argument is the ref — the invocation
# is `<bin> <ref> [--repo R] --wait N [--fast]`, and a blanket "every all-hex
# argument" test misfires on a wait value like 2700;  `--wait` numbers and the
# branch name are not refs.
a="${1:-}"
case "$a" in
  *[!0-9a-f]*|'') exit 0 ;;          # not hex (or empty) -> not a ref
esac
if [ "${#a}" -ne 40 ]; then
  echo "oc-gate: short sha refused (carrier inputs are FULL-sha-bound; got ${#a} chars)" >&2
  exit 2
fi
echo "$*" >> "${FAKE_PRCHECKS_LOG:-/dev/null}"
# #158: the real gate writes a receipt naming what it verified (#157) AND
# prints `run=<id>` on stdout (oc-ship:1725 reads exactly that). A stub that
# omits either half is not contract-faithful: with no run id on stdout the
# chain has nothing to name the receipt by, and a green arm reddens for a
# fixture reason production never produces.
"$(dirname "$0")/write-receipt" 11111 "$a"
echo "run=11111"
exit 0
EOF2
  chmod +x "$T/fake-prchecks-sha-bound"
  SHORT_SHA="$(printf '%s' "$FSHA" | cut -c1-9)"
  [ "${#SHORT_SHA}" -eq 9 ] || bad "short-sha-fixture: abbreviation is ${#SHORT_SHA} chars, want 9"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks-sha-bound" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_DEPLOY_STATE_DIR="$T/state" \
      bash "$SELF" --sha "$SHORT_SHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "short-sha-resolved-to-full: the chain converges" "$RC" 0
  case "$OUT" in
    *"is a 9-char abbreviation; resolved to the full 40-char $FSHA"*) ok "short-sha-resolution-announced" ;;
    *) bad "short-sha-resolution-announced: $OUT" ;;
  esac
  case "$OUT" in
    *"short sha refused"*) bad "short-sha-never-reaches-prchecks" ;;
    *) ok "short-sha-never-reaches-prchecks" ;;
  esac
  # ...and the normalised sha is what the DOWNSTREAM legs saw too, not just the
  # gate: the final line names the full sha, so the whole chain works from ONE
  # canonical value (a partially-normalised chain would journal both).
  case "$OUT" in
    *"SWAPPED sha=$FSHA"*) ok "short-sha-every-leg-uses-the-full-sha" ;;
    *) bad "short-sha-every-leg-uses-the-full-sha: $OUT" ;;
  esac
  # RETIRED with the landing half: `short-sha-rc2-arm-still-rc3`,
  # `short-sha-message-does-not-blame-the-remote`, `short-sha-message-names-the-
  # real-cause`, `short-sha-remediation-converges` and
  # `short-sha-keeps-the-not-infra-clause` all asserted the rc-2 MESSAGE SPLIT
  # that lived in the LEG1 gate-dispatch arm of the deleted block: an oc-gate
  # rc 2 on a 9-char ref became "ABBREVIATION ... FULL-sha-bound ... re-run with
  # the full 40-char sha" (rc 3) rather than the generic "push it and re-run".
  # No gate is dispatched on any surviving path, so that split cannot run.
  # The five arms ABOVE are untouched and still LIVE: entry NORMALISATION
  # (:3006) happens before the block, so an abbreviated --sha still converges to
  # the full sha on --from-main and every downstream leg sees one canonical
  # value. That is the half of #495 this verb can still produce.

  # 1c. #78 RE-ARM SUPERVISOR -- tested DIRECTLY, because on `--from-main` its
  # trigger is UNREACHABLE.
  #
  # WHAT WAS HERE: 30 arms (1c/1c3/1d/1e/1c1) that drove a `--sha --branch feat`
  # chain into a HELD ship lock and asserted rc 9, the RE-ARM journal rows, the
  # wake counts and the opt-outs. Every one of them routed through
  # `acquire_ship_lock`, which WAS called only at oc-ship:3845 -- inside
  # `if [ "$FROM_MAIN" != "1" ]` (:3239-4220), the landing half that --from-main
  # skips entirely. BOTH of those spans are HISTORY, not coordinates to grep: the
  # function and the whole landing half were DELETED (2026-12-12), so oc-ship is
  # ~1300 lines shorter and neither number points at anything today.
  #
  # The ONLY other re-armable class WAS rc 6 with a `gate infra rc=4|7|8` die
  # message, and its only such die was :3651, also in-block -- deleted with the
  # block as well. So there is now NO producer for ANY re-armable class on the
  # blessed verb: `chain_rearm_action` returns EMPTY for every reachable rc and
  # the supervisor never fires. Those 30 arms asserted a state the tool can no
  # longer enter.
  #
  # WHY THEY ARE NOT JUST DELETED: the supervisor is LIVE CODE, not dead code.
  # `_chain_exit_handler` (:759) calls `_chain_rearm_supervise` (:707) on EVERY
  # exit, and that calls `chain_rearm_action` (:394) and `_chain_rearm_argv`
  # (:685) -- all defined before :3239. The defect is in the TRIGGER, not the
  # decision logic, so the decision logic must stay covered. These arms extract
  # the three functions out of $SELF with awk and drive them in isolation,
  # exactly as `_cg_verdict` does for shipchain_in_bounce_cgroup (see 21c-1).
  # That way a rewrite of the supervisor is caught here without a fixture that
  # can no longer reach it.
  #
  # REPORTED, NOT FIXED (owner carries the call): the supervisor is DEAD on
  # `--from-main`. A from-main chain can never re-arm, so a lock-timeout class
  # the supervisor was built to heal silently wakes the lane instead. This is a
  # consequence of retiring the landing half, not of these arms.
  #
  # The exec target is a dump script, so an `exec` is observed as its ARGV
  # rather than as a real chain run. journal()/oc_log_* are stubs for the same
  # reason: the supervisor writes through them from an EXIT trap.
  _rearm_fns="$(awk '/^chain_rearm_action\(\)/,/^}/' "$SELF"
                awk '/^_chain_rearm_argv\(\)/,/^}/' "$SELF"
                awk '/^_chain_rearm_supervise\(\)/,/^}/' "$SELF")"
  if [ -z "$_rearm_fns" ]; then
    bad "rearm-supervisor-functions-present (awk extracted NOTHING from \$SELF — the supervisor was renamed or deleted, so every arm below would be vacuous)"
  else
    ok "rearm-supervisor-functions-present"
  fi
  cat > "$T/rearm-exec-dump.sh" <<'RD'
#!/usr/bin/env bash
# The supervisor's exec target. Records the argv it was re-exec'd with so the
# arms can assert WHAT would have restarted, not merely THAT something did.
printf 'EXECED:'; printf ' %s' "$@"; printf '\n'
RD
  chmod +x "$T/rearm-exec-dump.sh"
  # _sup <rc> <argv...>: run the supervisor body with SELF pointed at the dump
  # script. Prints the RE-ARM journal row (if any) then either the EXECED line
  # or RETURNED-1. Runs in a subshell so NO_REARM/attempt state cannot leak
  # between arms -- the supervisor exports OC_SHIPCHAIN_REARM_ATTEMPT itself.
  _sup() {
    local _rc="$1"; shift
    (
      SELF="$T/rearm-exec-dump.sh"
      CHAIN_ARGV=("$@")
      # MODEL A REAL CHAIN. The suite execs at oc-ship:1265 with
      # OC_SHIPCHAIN_SELFTEST=1 EXPORTED, so an arm that inherits it hits the
      # supervisor's own hermeticity guard (:717-719) and returns 1 before the
      # decision table is ever consulted -- every negative arm below would then
      # pass VACUOUSLY, on the guard rather than on the logic under test. That
      # is the exact defect the retired lock arms' comments warn about, and it
      # bit this rewrite on the first run (7 FAILs, all RETURNED-1). A real
      # chain does not have the marker, so neither does this.
      unset OC_SHIPCHAIN_SELFTEST
      journal() { printf 'JOURNAL: %s\n' "$*"; }
      oc_log_extra() { :; }
      oc_log_finish() { :; }
      eval "$_rearm_fns"
      _chain_rearm_supervise "$_rc" || printf 'RETURNED-1\n'
    )
  }
  # _sup_st <optin 0|1> <rc> <argv...>: the SAME body but with the selftest
  # marker KEPT, for the two arms that assert the hermeticity guard itself.
  _sup_st() {
    local _optin="$1" _rc="$2"; shift 2
    (
      SELF="$T/rearm-exec-dump.sh"
      CHAIN_ARGV=("$@")
      OC_SHIPCHAIN_SELFTEST=1
      [ "$_optin" = 1 ] && OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1
      journal() { printf 'JOURNAL: %s\n' "$*"; }
      oc_log_extra() { :; }
      oc_log_finish() { :; }
      eval "$_rearm_fns"
      _chain_rearm_supervise "$_rc" || printf 'RETURNED-1\n'
    )
  }
  # _argv <run-id> <argv...>: the gate-resume rewrite of CHAIN_ARGV.
  _argv() {
    local _id="$1"; shift
    (
      SELF="$T/rearm-exec-dump.sh"
      CHAIN_ARGV=("$@")
      eval "$_rearm_fns"
      printf '%s\n' "$(_chain_rearm_argv "$_id")" | tr '\n' ' '
    )
  }
  _sup_has() { # $1=arm $2=want-substring $3=rc $4..=argv
    local _n="$1" _w="$2" _rc="$3"; shift 3
    local _got; _got="$(_sup "$_rc" "$@")"
    case "$_got" in
      *"$_w"*) ok "$_n" ;;
      *) bad "$_n (want '$_w' in: [$_got])" ;;
    esac
  }
  _sup_lacks() { # $1=arm $2=unwanted $3=rc $4..=argv
    local _n="$1" _u="$2" _rc="$3"; shift 3
    local _got; _got="$(_sup "$_rc" "$@")"
    case "$_got" in
      *"$_u"*) bad "$_n (found '$_u' in: [$_got])" ;;
      *) ok "$_n" ;;
    esac
  }

  # -- the trigger table (chain_rearm_action, asserted in full by the #78
  #    classifier block below; here we assert the SUPERVISOR honours it) --
  # rc 9 (lock timeout) is the only rc that re-arms on this path, and the
  # restart must carry the SAME argv so the healed attempt runs the same ship.
  _sup_has "rearm-rc9-restarts-with-same-argv" "EXECED: --from-main deadbeef --wait 5" 9 --from-main deadbeef --wait 5
  _sup_has "rearm-rc9-journals-attempt-1-of-default-2" "RE-ARM attempt 1/2 after rc=9" 9 --from-main deadbeef
  # A NON-re-armable rc must not restart. rc 5 is the most expensive false
  # positive: eight opposite remedies, so a mechanical restart is never right.
  _sup_lacks "rearm-rc5-does-not-restart" "EXECED" 5 --from-main deadbeef
  _sup_lacks "rearm-rc4-does-not-restart" "EXECED" 4 --from-main deadbeef

  # -- the BUDGET, asserted where it is OBSERVABLE. A reset-to-1 mutant writes
  #    "1" at the end of attempt 1 and so does the correct code, so only the
  #    THIRD attempt distinguishes them (measured 2026-11-18: the mutant left
  #    `rearm-second-attempt-journalled` GREEN while the chain re-armed 155
  #    times). Attempt 3 is asserted here directly instead of via three chained
  #    processes: the carried counter IS OC_SHIPCHAIN_REARM_ATTEMPT, and the
  #    supervisor reads it from the environment, so setting it models exactly
  #    the state a third exec would see.
  #    ATTEMPT=2 / MAX=3 is the ONLY state that distinguishes carry from a
  #    reset-to-1 mutant: correct code reads 3/3 and then exhausts; a reset
  #    mutant re-reads 2/3 forever and never exhausts.
  OC_SHIPCHAIN_REARM_ATTEMPT=2 OC_SHIPCHAIN_REARM_MAX=3 \
    _sup_has "rearm-third-attempt-proves-carry" "RE-ARM attempt 3/3 after rc=9" 9 --from-main deadbeef
  # ...and the bound is honoured: at attempt == max there is NO restart and NO
  # row. Without this the budget could be unbounded and every arm above passes.
  OC_SHIPCHAIN_REARM_ATTEMPT=2 OC_SHIPCHAIN_REARM_MAX=2 \
    _sup_lacks "rearm-budget-exhausted-does-not-restart" "EXECED" 9 --from-main deadbeef
  OC_SHIPCHAIN_REARM_ATTEMPT=1 OC_SHIPCHAIN_REARM_MAX=1 \
    _sup_lacks "rearm-max1-budget-is-honoured" "EXECED" 9 --from-main deadbeef
  # A non-numeric budget must not silently DISABLE the bound: `-lt` on "abc"
  # errors, and an error inside an EXIT trap replaces the chain's rc. The
  # fallback is the documented default (2), so attempt 1 must still restart.
  OC_SHIPCHAIN_REARM_MAX=abc \
    _sup_has "rearm-nonnumeric-max-falls-back-to-default" "RE-ARM attempt 1/2" 9 --from-main deadbeef
  OC_SHIPCHAIN_REARM_ATTEMPT=abc \
    _sup_has "rearm-nonnumeric-attempt-reads-as-zero" "RE-ARM attempt 1/2" 9 --from-main deadbeef

  # -- the OPT-OUTS. An opt-out must suppress the RESTART without suppressing
  #    the NOTIFY: a self-healing chain turned into a silent stall is strictly
  #    worse than the wake it replaces. (The wake half is asserted by the rc-5
  #    wake legs above, which is why only the restart half is pinned here.)
  NO_REARM=1      _sup_lacks "rearm-no-rearm-env-suppresses-restart" "EXECED" 9 --from-main deadbeef
  CHAIN_SIGNALLED=1 _sup_lacks "rearm-signal-never-rearms" "EXECED" 9 --from-main deadbeef
  # HERMETICITY: a fixture child is launched as `bash $SELF --from-main ...`,
  # whose argv carries NO --selftest token, so the argv loop cannot see it. The
  # environment marker is what stops a suite fixture from forking a second full
  # chain -- measured 2026-11-18: the suite HUNG for minutes with no output.
  # These three use _sup_st, which KEEPS the marker: _sup unsets it precisely
  # so the other arms are not answered by this guard (see its comment).
  _sup_lacks "rearm-selftest-argv-never-rearms" "EXECED" 9 --selftest
  _sup_st_lacks() { # $1=arm $2=unwanted $3=optin $4=rc $5..=argv
    local _n="$1" _u="$2" _o="$3" _rc="$4"; shift 4
    local _got; _got="$(_sup_st "$_o" "$_rc" "$@")"
    case "$_got" in
      *"$_u"*) bad "$_n (found '$_u' in: [$_got])" ;;
      *) ok "$_n" ;;
    esac
  }
  _sup_st_has() { # $1=arm $2=want $3=optin $4=rc $5..=argv
    local _n="$1" _w="$2" _o="$3" _rc="$4"; shift 4
    local _got; _got="$(_sup_st "$_o" "$_rc" "$@")"
    case "$_got" in
      *"$_w"*) ok "$_n" ;;
      *) bad "$_n (want '$_w' in: [$_got])" ;;
    esac
  }
  _sup_st_lacks "rearm-selftest-env-without-optin-never-rearms" "EXECED" 0 9 --from-main deadbeef
  _sup_st_has "rearm-selftest-env-with-optin-rearms" "EXECED" 1 9 --from-main deadbeef

  # -- #92 gate-resume: rc 6 re-arms ONLY as a RESUME of the superseder
  #    prchecks named, and the argv REWRITE is the whole action. A re-dispatch
  #    onto the same gated ref would cancel the run a second time, so the
  #    stale --gated-run/--gated-sha must be STRIPPED and replaced, never
  #    appended (appending leaves two --gated-run tokens and the last wins by
  #    accident, which is the shape this pins against).
  CHAIN_DIE_MSG="gate infra rc=6" GATE_SUPERSEDING=222 \
    _sup_has "rearm-rc6-resume-names-the-superseder" "EXECED: --sha abc --branch feat --gated-run 222" 6 --sha abc --branch feat --gated-run 111
  _argv_ck() { # $1=arm $2=want $3=run-id $4..=argv
    local _n="$1" _w="$2" _id="$3"; shift 3
    local _got; _got="$(_argv "$_id" "$@")"
    [ "$_got" = "$_w" ] && ok "$_n" || bad "$_n (want '$_w' got '$_got')"
  }
  _argv_ck "rearm-argv-strips-spaced-gated-run-and-sha" \
    "--sha abc --branch feat --wait 5 --gated-run 222 " 222 \
    --sha abc --branch feat --gated-run 111 --gated-sha xyz --wait 5
  _argv_ck "rearm-argv-strips-equals-form" \
    "--sha abc --branch feat --gated-run 333 " 333 \
    --sha abc --branch feat --gated-run=111 --gated-sha=xyz
  _argv_ck "rearm-argv-preserves-from-main-and-other-tokens" \
    "--from-main deadbeef --wait 5 --gated-run 444 " 444 \
    --from-main deadbeef --wait 5
  _argv_ck "rearm-argv-keeps-every-unrelated-token" \
    "--sha abc --branch feat --issue 42 --wait 5 --gated-run 555 " 555 \
    --sha abc --branch feat --issue 42 --wait 5

  # -- the WAKE must name the spent budget. A wake that reads identically to a
  #    first-try failure withholds the one fact the lane needs: every in-tool
  #    restart was already spent, so the cause is not transient and re-running
  #    by hand will not clear it. _rearm_note (:650-655) is LIVE CODE and the
  #    wake IS reached on --from-main for every non-zero rc, so this is
  #    migrated end-to-end rather than re-implemented: the supervisor can no
  #    longer PRODUCE an exhausted attempt on this path, but the note reads
  #    OC_SHIPCHAIN_REARM_ATTEMPT from the environment, which a leg can set.
  #    Asserting the note through the real wake (not a copied case block) means
  #    a reworded note in oc-ship reddens this instead of silently drifting.
  rm -f "$T/wake.log"
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    OC_SHIPCHAIN_REARM_ATTEMPT=1 OC_SHIPCHAIN_REARM_MAX=1 \
    wake_rc5 2>&1)" || RC=$?
  case "$(cat "$T/wake.log" 2>/dev/null)" in
    *"already RE-ARMED 1 time(s) in-tool (budget 1)"*"the cause is NOT transient"*)
      ok "wake-names-the-spent-budget" ;;
    *) bad "wake-names-the-spent-budget: [$(cat "$T/wake.log" 2>/dev/null | tr '\n' ' ')]" ;;
  esac
  # Negative control: a FIRST-try failure must NOT claim a restart happened.
  # Without this the note could be printed unconditionally and the arm above
  # would still pass -- and every lane would be told its chain had self-healed
  # when it had not.
  rm -f "$T/wake.log"
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    wake_rc5 2>&1)" || RC=$?
  case "$(cat "$T/wake.log" 2>/dev/null)" in
    *"RE-ARMED"*) bad "wake-omits-note-on-first-try: [$(cat "$T/wake.log" 2>/dev/null | tr '\n' ' ')]" ;;
    *"EXITED rc=5"*) ok "wake-omits-note-on-first-try" ;;
    *) bad "wake-omits-note-on-first-try: the wake did not fire at all: [$(cat "$T/wake.log" 2>/dev/null | tr '\n' ' ')]" ;;
  esac

  # 1c2. The env twin is validated AT THE ARG BOUNDARY, so a typo is a usage
  # error and never a silently-inert knob. #63 class: an accepted-but-ignored
  # setting is indistinguishable from an honoured one, and this one guards a
  # restart loop — the failure mode is a chain that either storms or never
  # heals, with no evidence either way in the log.
  # THIS SECTION IS LIVE ON --from-main: the validation is at :1727-1732, well
  # BEFORE the landing half opens at :3239, so it still fires on the blessed
  # verb. Only the LOCK was retired out from under it, which is why the call
  # below no longer holds a lock — it does not need one to die rc 2.
  # HERMETICITY (#78): OC_SHIPCHAIN_IMPL=0 is MANDATORY on this call, for the
  # same reason the --eval-docs-skip legs state it: the suite runs INSIDE
  # `selftest_impl`, so a child that inherits OC_SHIPCHAIN_IMPL=1 takes the
  # SELFTEST_MODE=2 branch (:587) and re-enters the WHOLE suite at :692.
  # Measured 2026-11-15: without it this arm recursed instead of dying rc 2,
  # one nested suite per level at ~8 min each, and the outer run never
  # returned — 242 ok printed, then a hang with no summary line. `timeout`
  # alone would have masked that: the arm would go red without ever naming
  # the cause, and a hang is a worthless detector (it reports nothing and
  # costs a full re-run). The bound is kept as a second line of defence.
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 \
    OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
    OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
    OC_SHIPCHAIN_NO_REARM=abc timeout 120 \
    bash "$SELF" --from-main "$(fm_land)" --wait 5 2>&1)" || RC=$?
  check_rc "no-rearm-env-typo-is-rc2" "$RC" 2
  case "$OUT" in
    *"OC_SHIPCHAIN_NO_REARM needs 0 or 1"*) ok "no-rearm-env-typo-names-itself" ;;
    *) bad "no-rearm-env-typo-names-itself: [$OUT]" ;;
  esac

  # 12. ACTOR DEFAULTING (v0.4.152 §Attribution & Goal Hygiene A1; defect fix
  # 2026-09-12, toolsmith). A tool that ALREADY KNOWS the owning session MUST
  # default the actor to it — an `(unattributed — pass --by or export OC_ACTOR)`
  # row is a TOOL defect, not lane sloppiness. The chain is handed the commit it
  # ships and every editor commit carries a `Session-Id: <uuid>`
  # trailer, so the owning session is ON DISK inside a sha the chain already
  # holds. 34 unattributed rows landed in the 2026-09-12 night shift (n=3515
  # class) with that trailer sitting in the very commit shipped.
  # The probe reads ${OC_ACTOR} out of the CHILD's environment (the fake deploy
  # runs as a child of the chain), so it proves what the chain actually
  # EXPORTED — not what a later log line merely claims.
  cat > "$T/fake-deploy-actor" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  ship) printf '%s\n' "${OC_ACTOR:-<unset>}" > "${FAKE_ACTOR_FILE:-/dev/null}"
        s=""; shift; while [ $# -gt 0 ]; do case "$1" in --sha) s="$2"; shift 2 ;; *) shift ;; esac; done
        d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
        printf '%s\n' "$s" > "$d/pending.sha" 2>/dev/null || true
        rm -f "$d/deployed.sha" "$d/polls" 2>/dev/null || true
        echo "SHIP-WAIT: run ${FAKE_SHIP_RUN_ID:-4242} GREEN (sha=$s) within --wait 5s — swap chain ready: poll --execute (fake)"; exit 0 ;;
  poll) # no completion token — the MARKER is the completion signal
        d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
        "$(dirname "$0")/write-marker" "$d" || true
        echo "HANDOFF: Phase B transient unit owns the swap (fake) — poll exits pre-bounce by design"
        exit 0 ;;
  status) d="${OC_DEPLOY_STATE_DIR:-/tmp}"
        # #404: oc-status emits `deployed.verified`; LEG5 confirms only on true.
        printf '{\n  "deployed": {\n    "sha": "%s",\n    "verified": true\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
esac
exit 9
EOF
  chmod +x "$T/fake-deploy-actor"
  actor_probe() { # $1 = file the child writes its OC_ACTOR into; rest = chain args
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy-actor" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    FAKE_ACTOR_FILE="$1" \
      bash "$SELF" "${@:2}"
  }
  # §12 needs a sha that is BOTH on origin/main and carrying a Session-Id
  # trailer, because that is what ship_chain_default_actor reads (:2691). The
  # no-arg fm_land form commits locally and does not push (it only promises an
  # ANCESTOR of origin/main), so it cannot serve here: an unpushed commit is
  # discarded by the reset and the landed tip carries no trailer. Land an
  # explicit one — `fm_land <sha>` pushes, which is exactly the landing.
  _afm_land() {  # commit a trailer-carrying subject on main, land it, print the tip
    git -C "$T/clone" checkout -q main
    git -C "$T/clone" reset -q --hard origin/main
    printf 'landed %s\n' "$(date +%s%N)" >> "$T/clone/fm.txt"
    git -C "$T/clone" add -A
    git -C "$T/clone" commit -qm "feat: landed by the editor lane (--from-main fixture)" \
      --trailer "Session-Id: $FIXTURE_SESSION"
    fm_land "$(git -C "$T/clone" rev-parse HEAD)"
  }
  rm -f "$T/journal.log" "$T/actor.seen"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # (a) OC_ACTOR unset in the caller's env -> the SHIPPED sha's Session-Id
  #     trailer supplies it. `--from-main` is the only acting verb (the landing
  #     half is dead), and ship_chain_default_actor runs at oc-ship:2698, BEFORE
  #     that block, so this precedence is live on the surviving path.
  _afm="$(_afm_land)"
  RC=0; OUT="$( unset OC_ACTOR; actor_probe "$T/actor.seen" --from-main "$_afm" --wait 5 2>&1 )" || RC=$?
  check_rc "actor-default-rc" "$RC" 0
  SEEN="$(cat "$T/actor.seen" 2>/dev/null || true)"
  [ "$SEEN" = "$FIXTURE_SESSION" ] && ok "actor-default-from-sha-trailer" \
    || bad "actor-default-from-sha-trailer (want $FIXTURE_SESSION got '$SEEN')"
  grep -q "actor defaulted to $FIXTURE_SESSION" "$T/journal.log" \
    && ok "actor-default-journaled" || bad "actor-default-journaled"
  # (b) an explicit OC_ACTOR WINS over the trailer (the caller knows better)
  rm -f "$T/journal.log" "$T/actor.seen"
  # (fm_land also resets the clone onto origin/main; keep the rm above.)
  git -C "$T/clone" reset -q --hard origin/main
  _afm="$(_afm_land)"
  RC=0; OUT="$( export OC_ACTOR="11111111-2222-3333-4444-555555555555"; actor_probe "$T/actor.seen" --from-main "$_afm" --wait 5 2>&1 )" || RC=$?
  check_rc "actor-env-wins-rc" "$RC" 0
  SEEN="$(cat "$T/actor.seen" 2>/dev/null || true)"
  [ "$SEEN" = "11111111-2222-3333-4444-555555555555" ] && ok "actor-env-wins-over-trailer" \
    || bad "actor-env-wins-over-trailer (got '$SEEN')"
  grep -q "actor defaulted" "$T/journal.log" && bad "actor-env-no-default-row" || ok "actor-env-no-default-row"
  # (c) NO trailer on the sha and no env -> NOTHING INVENTED. The old loud
  # unattributed path must survive: a fabricated actor is worse than none.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  echo notrailer > "$T/clone/nt.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm notrailer
  NTSHA="$(git -C "$T/clone" rev-parse HEAD)"
  # land the untrailered commit: --from-main only accepts an ANCESTOR of origin/main
  fm_land "$NTSHA" >/dev/null
  rm -f "$T/journal.log" "$T/actor.seen"
  RC=0; OUT="$( unset OC_ACTOR; actor_probe "$T/actor.seen" --from-main "$NTSHA" --wait 5 2>&1 )" || RC=$?
  # (c) MIGRATED (--from-main): the LEG3 SIGNATURE pre-check that used to refuse
  # an untrailered tip (rc 3) lived inside the dead landing half, so this arm no
  # longer has that refusal to assert. The INVARIANT it protected is unchanged and
  # is what is asserted here: the chain invents nothing. The deploy child sees
  # <unset> (the probe's own marker for 'the chain exported no OC_ACTOR'), and no
  # 'actor defaulted' row is journalled for a sha that carries no trailer.
  check_rc "actor-no-trailer-rc" "$RC" 0
  SEEN="$(cat "$T/actor.seen" 2>/dev/null || true)"
  [ "$SEEN" = "<unset>" ] && ok "actor-never-invented" \
    || bad "actor-never-invented (want '<unset>' got '$SEEN')"
  grep -q "actor defaulted" "$T/journal.log" && bad "actor-no-trailer-no-fabrication" \
    || ok "actor-no-trailer-no-fabrication"

  # 20/20b/20c/20e RETIRED (--from-main). The docs-only SKIP is decided at
  # `oc-ship:3243` and announced at `:3250-3252` with GATE_SKIPPED_DOCS set at
  # `:3251` — all INSIDE the dead landing half (:3239-:4220). A `--from-main`
  # chain never enters that block, so it can neither skip a gate nor journal a
  # skip; the arms asserting GATE-SKIPPED-DOCS / 'gate receipt NOT REQUIRED' /
  # 'GATE SKIPPED' stderr were asserting a branch the live verb cannot reach.
  # The PREDICATE itself (shipchain_docs_only, :1325) and the standalone
  # inspector (--eval-docs-skip, :2159) are both LIVE, and §20d below is where
  # that coverage now lives: it exercises the same fixtures against the verb
  # that survives. The fixtures are still built here because §20d reads them.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # Built here, from the CURRENT origin/main (see the note in the fixture block
  # above). docs-fixture touches only ONTOLOGY.md, which nothing compiles;
  # compiled-md-fixture touches README.md, which src/lib.rs include_str!'s.
  git -C "$T/clone" checkout -qB docs-fixture main
  printf '# ontology\n' > "$T/clone/ONTOLOGY.md"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "docs only" --trailer "Session-Id: $FIXTURE_SESSION"
  DOCS_SHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q -f origin docs-fixture
  git -C "$T/clone" checkout -qB compiled-md-fixture main
  printf '# readme v2\n' > "$T/clone/README.md"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "readme bump" --trailer "Session-Id: $FIXTURE_SESSION"
  CMDSHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q -f origin compiled-md-fixture
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # §20/20b/20c/20e chain arms RETIRED here (--from-main): the skip branch they
  # drove lives at oc-ship:3243-3252 inside the dead landing half, so no live
  # verb can reach it. The FIXTURES above are kept because §20d reads DOCS_SHA
  # and CMDSHA; the skip PREDICATE keeps its coverage through the standalone
  # --eval-docs-skip verb asserted below.

  # 20d. --eval-docs-skip standalone inspection verb (Defect #20 / Reviewer J-7).
  #      rc 0 = docs-only (prints paths); rc 1 = gate-required; rc 2 = missing sha;
  #      rc 3 = bad ref or git error.
  # Note: OC_SHIPCHAIN_IMPL=0 is mandatory when calling $SELF as a standalone command
  # from inside selftest_impl to prevent inheriting SELFTEST_MODE=2 (re-entering selftest).
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip 2>&1)" || RC=$?
  check_rc "eval-docs-skip-no-sha-rc2" "$RC" 2
  case "$OUT" in *"--sha or commit argument required"*) ok "eval-docs-skip-no-sha-msg" ;; *) bad "eval-docs-skip-no-sha-msg: $OUT" ;; esac

  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip deadbeef1234 2>&1)" || RC=$?
  check_rc "eval-docs-skip-bad-sha-rc3" "$RC" 3
  case "$OUT" in *"bad commit or unknown ref"*) ok "eval-docs-skip-bad-sha-msg" ;; *) bad "eval-docs-skip-bad-sha-msg: $OUT" ;; esac

  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip "$DOCS_SHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-docs-rc0" "$RC" 0
  case "$OUT" in *"ONTOLOGY.md"*) ok "eval-docs-skip-docs-paths" ;; *) bad "eval-docs-skip-docs-paths: $OUT" ;; esac
  case "$OUT" in *"DOCS-ONLY gate skip permitted"*) ok "eval-docs-skip-docs-msg" ;; *) bad "eval-docs-skip-docs-msg: $OUT" ;; esac

  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip --sha "$DOCS_SHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-flag-docs-rc0" "$RC" 0

  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip "$CMDSHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-compiled-rc1" "$RC" 1
  case "$OUT" in *"GATE-REQUIRED"*) ok "eval-docs-skip-compiled-msg" ;; *) bad "eval-docs-skip-compiled-msg: $OUT" ;; esac

  # 20f. --from-main (ship ontology Phase 4): the EDITOR-LANDED entry point.
  #      Two arms, and the NEGATIVE one is the point of the flag: it asserts a
  #      fact and does NOT waive the check, so a sha that is not in origin/main
  #      must be refused rc 5 rather than quietly entering LEG4. Without this
  #      arm the flag would be an unverified assertion, which is exactly how a
  #      chain ships a commit that never reached the trunk.
  #
  #      Dry-run on the positive arm on purpose: the fixtures' fake deploy bin
  #      would otherwise carry the chain into LEG4's carrier dispatch, and what
  #      this arm is asserting is WHERE the chain enters — the "would enter at
  #      LEG4" line names that, and names the three skipped legs with it.
  # CLEARED first: prchecks.log is APPENDED to by every earlier arm in this
  # suite, so a presence test on a shared file asserts nothing. Measured: this
  # arm failed on its first run reading a dispatch an earlier leg had logged.
  rm -f "$T/prchecks.log" "$T/journal.log"
  FM_MAIN_SHA="$(git -C "$T/clone" rev-parse origin/main)"
  RM=0; OUT="$(run_chain --from-main "$FM_MAIN_SHA" --dry-run 2>&1)" || RM=$?
  check_rc "from-main-ancestor-dryrun-rc0" "$RM" 0
  case "$OUT" in *"would enter at LEG4"*) ok "from-main-enters-at-leg4" ;; *) bad "from-main-enters-at-leg4: $OUT" ;; esac
  case "$OUT" in *"LEG1/2/3 skipped"*) ok "from-main-names-skipped-legs" ;; *) bad "from-main-names-skipped-legs: $OUT" ;; esac
  # No --branch on either arm: --from-main must not demand one (the commit is
  # already on main and its branch may be gone), so a branch-required die here
  # would make the flag unusable for its own use case.
  case "$OUT" in *"--branch required"*) bad "from-main-demands-branch" ;; *) ok "from-main-demands-branch" ;; esac
  # The gate must NOT have fired: entering at LEG4 means no dispatch at all.
  [ -s "$T/prchecks.log" ] && bad "from-main-dispatched-gate" || ok "from-main-dispatched-gate"
  # #1163: the rehearsal WRITES NOTHING. journal.log was cleared a few lines
  # above, so any content here is a dry-run write and the arm is a positive
  # control in the other direction too — the same file is asserted NON-empty by
  # the non-dry-run arms above, so a guard that swallowed every write would
  # redden those instead.
  [ -s "$T/journal.log" ] && bad "from-main-dryrun-wrote-journal ($(wc -l < "$T/journal.log") rows: $(head -2 "$T/journal.log" | tr '\n' '|'))" \
    || ok "from-main-dryrun-wrote-journal"

  # The negative arm: a commit that exists locally but is NOT in origin/main.
  # Built as a fixture so the assertion cannot pass or fail with the box.
  git -C "$T/clone" checkout -qB unlanded-fixture origin/main
  printf 'pub fn unlanded() {}\n' >> "$T/clone/src/lib.rs"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "feat: never landed" --trailer "Session-Id: $FIXTURE_SESSION"
  UNLANDED_SHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RM=0; OUT="$(run_chain --from-main "$UNLANDED_SHA" --dry-run 2>&1)" || RM=$?
  check_rc "from-main-non-ancestor-rc5" "$RM" 5
  case "$OUT" in *"NOT an ancestor of origin/main"*) ok "from-main-non-ancestor-msg" ;; *) bad "from-main-non-ancestor-msg: $OUT" ;; esac
  # #1163: a --dry-run WRITES NOTHING, so this row must appear on the DRY-RUN
  # stderr channel and NOT in the journal. Asserting the journal row here is
  # what the defect WAS: the rehearsal's refusal text landed as durable state.
  case "$OUT" in *"LEG3 SKIPPED (--from-main) NOT-ANCESTOR"*) ok "from-main-non-ancestor-reported" ;; *) bad "from-main-non-ancestor-reported: $OUT" ;; esac
  grep -q "LEG3 SKIPPED (--from-main) NOT-ANCESTOR" "$T/journal.log" \
    && bad "from-main-non-ancestor-dryrun-wrote-journal" || ok "from-main-non-ancestor-dryrun-wrote-journal"

  # ---- factory #394: A GATE ID CANNOT ACCOMPANY --from-main ----------------
  # THE DEFECT: `--from-main` and the gate knobs (`--gated-run`, `--gated-sha`,
  # $GATE_RUN_ID) shared ONE if/elif chain at LEG4, so the --from-main arm
  # SHADOWED them. The flag was parsed (:1905), stored (:1204) and then
  # DISCARDED -- no stderr, no journal row -- while the GATE-NOT-GREEN remedy
  # prescribed `oc-ship --from-main <sha> --gated-run <id>`, the exact command
  # where it died. The chosen behaviour is a rc-2 REFUSAL at the arg boundary,
  # and the arms below pin each half of it: the code, the named flag, the verb
  # that DOES consume a run id, the absence of any dispatch, and the rehearsal.
  #
  # MUTATION CONTROL: restore the pre-#394 production file and every `-rc2` arm
  # here goes RED on rc=0 -- the chain proceeds and the flag vanishes, which is
  # the defect itself. A leg that only asserted "a message was printed" would
  # stay green on that mutant; these assert the CODE and the ABSENCE of the old
  # prescription, so they cannot.
  rm -f "$T/prchecks.log" "$T/journal.log"
  FM_MAIN_SHA="$(git -C "$T/clone" rev-parse origin/main)"
  RC=0; OUT="$(run_chain --from-main "$FM_MAIN_SHA" --gated-run 999999 2>&1)" || RC=$?
  check_rc "394-gated-run-with-from-main-rc2" "$RC" 2
  # The refusal must NAME the knob it refused: "unknown arg" or a bare usage
  # line would leave the caller hunting the wrong flag (the #63 class).
  case "$OUT" in *"--gated-run 999999"*) ok "394-refusal-names-the-flag" ;;
                 *) bad "394-refusal-names-the-flag: [$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-240)]" ;; esac
  # ...and name what to do INSTEAD. `oc-land --sha ... --run ...` is the verb
  # that actually reads a run id and binds it to the sha (oc-land:240); without
  # this the refusal is a wall, not a remedy.
  case "$OUT" in *"oc-land --sha"*) ok "394-refusal-names-oc-land" ;;
                 *) bad "394-refusal-names-oc-land: the refusal prescribes no verb that consumes a run id" ;; esac
  # The refusal must say WHY it is not merely ignored -- the shape the issue is
  # about. An "accepted, not forwarded" notice (the #181 --test-threads form)
  # would be the wrong answer here and would match this absence arm.
  case "$OUT" in *"REFUSED rather than dropped"*) ok "394-refusal-names-the-dropped-flag-class" ;;
                 *) bad "394-refusal-names-the-dropped-flag-class: [$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-240)]" ;; esac
  # NOTHING was dispatched and nothing was journalled: the refusal is a
  # pre-flight usage error, and a "no gate leg runs" journal row would mean the
  # chain had started believing it was shipping.
  [ -s "$T/prchecks.log" ] && bad "394-refusal-dispatched-nothing (prchecks was called: $(cat "$T/prchecks.log" 2>/dev/null | head -2))" \
    || ok "394-refusal-dispatched-nothing"
  [ -s "$T/journal.log" ] && bad "394-refusal-wrote-journal ($(wc -l < "$T/journal.log") rows)" \
    || ok "394-refusal-wrote-journal"

  # The SIBLING knobs take the same road: --gated-sha, and $GATE_RUN_ID (the
  # env-carried form the re-arm/resume path sets). One arm each, because a
  # guard written only against $GATED_RUN leaves the other two dropping
  # silently -- exactly the defect, one variable over.
  RC=0; OUT="$(run_chain --from-main "$FM_MAIN_SHA" --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "394-gated-sha-with-from-main-rc2" "$RC" 2
  case "$OUT" in *"--gated-sha $FSHA"*) ok "394-refusal-names-gated-sha" ;;
                 *) bad "394-refusal-names-gated-sha: [$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-240)]" ;; esac
  RC=0; OUT="$(GATE_RUN_ID=777 run_chain --from-main "$FM_MAIN_SHA" 2>&1)" || RC=$?
  check_rc "394-gate-run-id-env-with-from-main-rc2" "$RC" 2
  case "$OUT" in *"--gated-run 777"*) ok "394-refusal-names-the-env-run-id" ;;
                 *) bad "394-refusal-names-the-env-run-id: a GATE_RUN_ID reached a --from-main chain unrefused" ;; esac

  # THE REHEARSAL REFUSES TOO. `--dry-run` exits at :2999, far above the LEG4
  # drop site, so a guard placed where the defect lived would leave every
  # rehearsal silent about the flag the real run discards -- and the rehearsal
  # is the ONE invocation a lane uses to check its command line. This arm is
  # why the guard sits in pre-flight.
  RC=0; OUT="$(run_chain --from-main "$FM_MAIN_SHA" --dry-run --gated-run 999999 2>&1)" || RC=$?
  check_rc "394-dryrun-refuses-too-rc2" "$RC" 2
  # POSITIVE CONTROL, and it is load-bearing: the SAME verb with no gate knob
  # must still pass. Without it, a guard that refused every --from-main
  # invocation would satisfy every arm above while breaking the fleet's only
  # acting form.
  RC=0; OUT="$(run_chain --from-main "$FM_MAIN_SHA" --dry-run 2>&1)" || RC=$?
  check_rc "394-from-main-without-a-gate-knob-still-ok" "$RC" 0
  case "$OUT" in *"would enter at LEG4"*) ok "394-positive-control-enters-at-leg4" ;;
                 *) bad "394-positive-control-enters-at-leg4: [$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-240)]" ;; esac

  # ---- the TWO LIVE REMEDIES (#394 requirement 2) --------------------------
  # A refusal is only half a fix: the surfaces that TOLD a lane to pass the
  # dropped flag must stop telling it. Both are asserted from their real
  # production text -- the GATE-NOT-GREEN die by driving the arm that emits it,
  # the rc-4 legend by extracting chain_remedy and calling it -- so a reworded
  # remedy reddens here instead of drifting back.
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_SHIP_RC=2 FAKE_SHIP_STDERR='OC_DEPLOY_GATE=gate-missing: no gate for this sha (fake)' \
    run_chain --from-main "$FM_MAIN_SHA" 2>&1)" || RC=$?
  check_rc "394-gate-not-green-still-rc4" "$RC" 4
  case "$OUT" in *"oc-land --sha"*) ok "394-gate-not-green-remedy-names-oc-land" ;;
                 *) bad "394-gate-not-green-remedy-names-oc-land: the GATE-NOT-GREEN arm prescribes no verb that binds a run id" ;; esac
  # The OLD prescription, verbatim: the flag after --from-main. Its absence is
  # the assertion -- the wording may change, the dead instruction may not
  # return.
  case "$OUT" in *"--from-main $FM_MAIN_SHA --gated-run"*) bad "394-gate-not-green-does-not-prescribe-the-dropped-form: the remedy still says '--from-main <sha> --gated-run <id>'" ;;
                 *) ok "394-gate-not-green-does-not-prescribe-the-dropped-form" ;; esac
  # The rc-4 LEGEND (chain_remedy :344), read from the function itself: the
  # wake falls back to it whenever a chain exits without a die text, so it is a
  # live surface even though this file's own dies usually win.
  _legend4="$( (eval "$(awk '/^chain_remedy\(\)/,/^}/' "$SELF")"; chain_remedy 4) 2>/dev/null )"
  case "$_legend4" in *"oc-land --sha"*) ok "394-legend-rc4-names-oc-land" ;;
                      *) bad "394-legend-rc4-names-oc-land: [$_legend4]" ;; esac
  case "$_legend4" in *"correct ONLY when that run still names"*) bad "394-legend-rc4-drops-the-unchecked-promise: the legend still promises a check no reachable path performs" ;;
                      *) ok "394-legend-rc4-drops-the-unchecked-promise" ;; esac
  # ...and it must state the REFUSAL, not leave a reader to infer that the flag
  # is still the fix on this path. The old sentence ("--gated-run <id> is
  # correct ONLY when that run still names the sha being landed") promised a
  # check no reachable path performs; the new one says the flag is refused.
  case "$_legend4" in *"REFUSED"*) ok "394-legend-rc4-states-the-refusal" ;;
                      *) bad "394-legend-rc4-states-the-refusal: [$_legend4]" ;; esac

  # 20d-ter (#69). "Is this a git checkout?" must be answered by GIT's predicate,
  # not by a proxy. A LINKED WORKTREE has a `.git` FILE (a gitdir pointer), so the
  # old `[ -d "$FORK_REPO/.git" ]` pre-flight refused a valid checkout as "not
  # found" and never dispatched a gate — measured live on
  # /root/opencrabs-wt/1930-compaction-budget, 62-byte ASCII `.git`.
  # The worktree is a FIXTURE created here: a live path would make the arm pass or
  # fail with the box, and the predicate is what is under test.
  # `--detach` on purpose: a branch already checked out in $T/clone cannot be
  # added again, and a fixture that silently fails to materialise would leave the
  # arm asserting nothing.
  git -C "$T/clone" worktree add -q --detach "$T/wt-linked" main 2>/dev/null || true
  [ -f "$T/wt-linked/.git" ] && ok "wt69-fixture-is-a-gitdir-file" \
    || bad "wt69-fixture-is-a-gitdir-file (fixture did not materialise as a linked worktree — the arms below would be vacuous)"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/wt-linked" bash "$SELF" --eval-docs-skip "$DOCS_SHA" 2>&1)" || RC=$?
  case "$OUT" in
    *"fork checkout not found"*) bad "eval-docs-skip-linked-worktree-accepted: refused a valid worktree: $OUT" ;;
    *) ok "eval-docs-skip-linked-worktree-accepted" ;;
  esac
  check_rc "eval-docs-skip-linked-worktree-rc0" "$RC" 0

  # Positive control for the refusal direction: a directory that EXISTS but is not
  # a checkout must still refuse rc 3. Without this, a predicate that accepts
  # everything (e.g. `true`) would pass the worktree arm above.
  mkdir -p "$T/not-a-checkout"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/not-a-checkout" bash "$SELF" --eval-docs-skip "$DOCS_SHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-not-a-checkout-rc3" "$RC" 3
  case "$OUT" in *"path exists but is not a git checkout"*) ok "eval-docs-skip-not-a-checkout-msg" ;; *) bad "eval-docs-skip-not-a-checkout-msg: $OUT" ;; esac

  # An ABSENT path gets a distinct message. One message for two causes is half of
  # what #69 reports: "not found" sent the lane looking at paths when the path was
  # fine and the TEST was wrong.
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/absent-path-xyz" bash "$SELF" --eval-docs-skip "$DOCS_SHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-absent-path-rc3" "$RC" 3
  case "$OUT" in *"path does not exist"*) ok "eval-docs-skip-absent-path-msg" ;; *) bad "eval-docs-skip-absent-path-msg: $OUT" ;; esac

  # And the ordinary shape still passes: a plain clone. This one stayed green
  # while the worktree died, so it cannot stand in for the worktree arm — but it
  # must not go red either, or the fix would have broken the normal case.
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip "$DOCS_SHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-plain-clone-rc0" "$RC" 0

  # SINGLE SOURCE (#69). The comment above require_fork_checkout claims "both call
  # sites share this one implementation so they cannot drift back apart" — and a
  # claim in a comment is not a check. The original defect was the SAME wrong test
  # duplicated at two sites, and only ONE of them is reachable from the arms above
  # (the other needs a full --sha/--branch chain). So assert the shape directly:
  # exactly one definition, and no surviving `-d .../.git` proxy anywhere.
  # This arm is what makes the "cannot drift" sentence true rather than hopeful.
  [ "$(grep -c '^require_fork_checkout()' "$SELF")" = "1" ] \
    && ok "wt69-single-source-definition" \
    || bad "wt69-single-source-definition: require_fork_checkout is defined $(grep -c '^require_fork_checkout()' "$SELF") times — the two call sites can drift apart again"
  # The scanner reads PRODUCTION CODE, never prose and never the selftest body:
  # this file's own comment block quotes the old test to explain the defect, and
  # the fixture below must contain the shape to prove the scanner fires. A scanner
  # that reads all three reddens on the explanation and on its own test data.
  # Same law as #47's negative control, which went inert by asserting a POSITION
  # in a sorted list: an instrument must be shown able to fire on its target.
  _wt69_scan() { # $1 = file, $2 = last production line; prints offending lines
    sed -n "1,${2}p" "$1" | grep -vE '^[[:space:]]*#' \
      | grep -E '\[[[:space:]]+-d[[:space:]]+"?\$[A-Za-z_]*FORK[A-Za-z_]*/\.git' || true
  }
  _wt69_prod_end="$(grep -c '' "$SELF")"   # body now lives in tests/ship-selftest.sh, so $SELF is ALL production code
  if [ -n "$(_wt69_scan "$SELF" "$_wt69_prod_end")" ]; then
    bad "wt69-no-gitdir-proxy: a \`-d .../.git\` test survives in the CODE — it refuses every linked worktree: $(_wt69_scan "$SELF" "$_wt69_prod_end" | head -1)"
  else
    ok "wt69-no-gitdir-proxy"
  fi
  # NEGATIVE CONTROL: the same scanner must FLAG the shape when it is real code.
  printf '%s\n' 'x=1' '[ -d "$FORK_REPO/.git" ] || die nope 3' > "$T/wt69-proxy-fixture.sh"
  [ -n "$(_wt69_scan "$T/wt69-proxy-fixture.sh" 99)" ] \
    && ok "wt69-no-gitdir-proxy NEGATIVE CONTROL: the scanner flags the shape (the leg can fail)" \
    || bad "wt69-no-gitdir-proxy NEGATIVE CONTROL: scanner missed the injected proxy — the coverage leg is inert"

  # 20d-bis (#537). The compiled-md set is derived by cd'ing into the fork repo
  # and grepping src/ for include_str!/include_bytes! of markdown. Its failure
  # path used to print NOTHING, which is indistinguishable from a legitimate
  # "this repo compiles in no markdown" — so a failed derivation made every
  # markdown path look non-compiled and the gate was SKIPPED. The sentinel makes
  # the two cases separable, and shipchain_docs_only fails CLOSED on it.
  # The function must be EXTRACTED, not called in place: this selftest body is
  # eval'd at line 229, before the script reaches the definition, so no function
  # defined later in the file exists here.
  sed -n '/^shipchain_compiled_md_set()/,/^}$/p' "$SELF" > "$T/set_fn.sh"
  if [ -s "$T/set_fn.sh" ]; then
    _sent="$(FORK_REPO="$T/oc-537-does-not-exist" bash -c '. '"$T"'/set_fn.sh; shipchain_compiled_md_set' 2>/dev/null)"
    case "$_sent" in
      *__OC_DERIVE_FAILED__*) ok "compiled-md-set: unenterable repo -> sentinel (fail-closed signal)" ;;
      *) bad "compiled-md-set: unenterable repo gave '$_sent' (empty reads as no-compiled-md)" ;;
    esac
    mkdir -p "$T/oc-537-emptysrc/src"
    _sent2="$(FORK_REPO="$T/oc-537-emptysrc" bash -c '. '"$T"'/set_fn.sh; shipchain_compiled_md_set' 2>/dev/null)"
    case "$_sent2" in
      *__OC_DERIVE_FAILED__*) bad "compiled-md-set: sentinel on a LEGITIMATELY empty set" ;;
      *) ok "compiled-md-set: enterable repo with no compiled md -> empty, no sentinel" ;;
    esac
  else
    bad "compiled-md-set: extraction from \$SELF produced nothing (leg cannot run)"
  fi

  # 20e. RANGE vs TIP (defect #322, editor lane #286 report). The skip must
  #      judge the WHOLE range the chain fast-forwards into main, not the tip
  #      commit. Every #20 fixture above is a SINGLE commit, where tip and range
  #      are the same diff by construction — which is exactly why the tip-based
  #      predicate looked correct and the defect survived the battery. The
  #      negative fixture below is the shape that broke it: a code commit UNDER
  #      a docs-only tip. The positive control (both commits markdown) proves
  #      the range judgement still skips a genuinely docs-only branch, so the
  #      new assertion cannot be satisfied by simply gating everything.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qB range-code-fixture main
  printf 'pub fn f() {}\n' > "$T/clone/src/code_322.rs"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "code under a docs tip" --trailer "Session-Id: $FIXTURE_SESSION"
  printf '# notes\n' > "$T/clone/NOTES_322.md"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "docs tip" --trailer "Session-Id: $FIXTURE_SESSION"
  RANGE_CODE_SHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -qB range-docs-fixture main
  printf '# one\n' > "$T/clone/ONE_322.md"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "docs one" --trailer "Session-Id: $FIXTURE_SESSION"
  printf '# two\n' > "$T/clone/TWO_322.md"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "docs two" --trailer "Session-Id: $FIXTURE_SESSION"
  RANGE_DOCS_SHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main

  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip "$RANGE_CODE_SHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-range-code-rc1" "$RC" 1
  case "$OUT" in *"GATE-REQUIRED"*) ok "eval-docs-skip-range-code-msg" ;; *) bad "eval-docs-skip-range-code-msg: $OUT" ;; esac

  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_FORK_REPO="$T/clone" bash "$SELF" --eval-docs-skip "$RANGE_DOCS_SHA" 2>&1)" || RC=$?
  check_rc "eval-docs-skip-range-docs-rc0" "$RC" 0
  case "$OUT" in *"DOCS-ONLY gate skip permitted"*) ok "eval-docs-skip-range-docs-msg" ;; *) bad "eval-docs-skip-range-docs-msg: $OUT" ;; esac

  # 21. CGROUP DETACH (LAW 17, defect #21). A chain launched from a session is
  #     a child of the daemon and sits INSIDE the unit cgroup a swap's
  #     `systemctl --user restart` tears down, so it is SIGTERM'd mid-leg and
  #     simply stops. The fix re-execs outside that cgroup before the ship lock
  #     is taken. A fixture cannot build cgroups, so the proxy is a NEW SESSION
  #     (`setsid`): exactly what `systemd-run --scope` hands the payload — a
  #     process group the unit's teardown cannot reach. The assertions below
  #     therefore test the property that matters (the payload is unreachable
  #     from the launcher's group), not the systemd call itself.
  cat > "$T/fake-detach" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "${FAKE_DETACH_LOG:-/dev/null}"
# stdio-binding probe: this runs AS the child of the redirected re-exec, so the
# marker reaches a file only if the redirect exists.
echo "FAKE-DETACH-STDIO-BOUND" >&2
exec setsid -w "$@"
EOF
  chmod +x "$T/fake-detach"
  # fresh branch cut at the point of use (earlier tests move origin/main)
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb detach-fixture
  echo d > "$T/clone/d.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm detach --trailer "Session-Id: $FIXTURE_SESSION"
  DSHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q -f origin detach-fixture
  # §21 MIGRATED (--from-main): the detach (oc-ship:2382), the loop guard and the
  # cgroup predicate all sit BEFORE the dead block (:3239), so they are live on the
  # only blessed acting verb. The fixture sha is landed first because --from-main
  # verifies the commit is an ancestor of origin/main (:3129) before it re-execs.
  _DFM="$(fm_land "$DSHA")"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main

  # 21a. INSIDE the cgroup -> the detach MUST fire, and the re-exec'd chain
  #      must still carry the SAME argv (a drained "$@" would die rc 2 with
  #      "--from-main required" — the failure mode ORIG_ARGS exists to prevent).
  rm -f "$T/journal.log" "$T/detach-a.log" "$T/detach-stdio.log"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=1 OC_SHIPCHAIN_DETACH_CMD="$T/fake-detach" \
    OC_SHIPCHAIN_LOG="$T/detach-stdio.log" \
    FAKE_DETACH_LOG="$T/detach-a.log" FAKE_PRCHECKS_LOG="$T/prchecks.log" \
      bash "$SELF" --from-main "$_DFM" --wait 5 2>&1)" || RC=$?
  check_rc "detach-inside-cgroup-rc" "$RC" 0
  [ -s "$T/detach-a.log" ] && ok "detach-fired" || bad "detach-fired"
  grep -q -- "--from-main $DSHA" "$T/detach-a.log" && ok "detach-preserves-argv" || bad "detach-preserves-argv"
  # LAW 17 residual: the re-exec must bind stdio to a FILE. The marker is
  # written by the fixture's own stderr, which is inherited from the redirected
  # re-exec — so it can reach a file only when the redirect exists. Without
  # this, the scope survives the cgroup teardown and then dies EPIPE on its
  # first stderr write, silently (field case: 26 minutes in, 0-byte log).
  grep -q "FAKE-DETACH-STDIO-BOUND" "$T/detach-stdio.log" \
    && ok "detach-stdio-bound-to-file" || bad "detach-stdio-bound-to-file"
  grep -q "DONE SWAPPED" "$T/journal.log" && ok "detach-chain-completed" || bad "detach-chain-completed"
  # HQ order 2026-11-21: the detach must SAY where the log went, and the path must
  # reach the ledger row. Both assertions ride this arm deliberately: 21a is the
  # only place a detach actually FIRES, so they cannot pass on a chain that never
  # detached. `detach-fired` above is their positive control.
  grep -qF "oc-ship: detached log: $T/detach-stdio.log" <<< "$OUT" \
    && ok "detach-prints-log-path" || bad "detach-prints-log-path (stderr lacked the path; got: $(head -c 300 <<< "$OUT"))"
  grep -qF "detached log: $T/detach-stdio.log" "$T/journal.log" 2>/dev/null \
    && ok "detach-journals-log-path" || bad "detach-journals-log-path (journal has no path row: $(head -c 300 "$T/journal.log" 2>/dev/null))"

  # 21b. LOOP GUARD: a re-entered chain (OC_SHIPCHAIN_DETACHED=1) must NOT
  #      re-exec — otherwise the detach recurses forever.
  rm -f "$T/journal.log" "$T/detach-b.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=1 OC_SHIPCHAIN_DETACHED=1 OC_SHIPCHAIN_DETACH_CMD="$T/fake-detach" \
    FAKE_DETACH_LOG="$T/detach-b.log" FAKE_PRCHECKS_LOG="$T/prchecks.log" \
      bash "$SELF" --from-main "$_DFM" --wait 5 2>&1)" || RC=$?
  check_rc "detach-loopguard-rc" "$RC" 0
  [ -s "$T/detach-b.log" ] && bad "detach-loopguard-no-reexec" || ok "detach-loopguard-no-reexec"

  # 21c. NOT in the cgroup -> no detach at all. The detach must be a response
  #      to the environment, never an unconditional re-exec (every ordinary
  #      chain would otherwise pay a scope creation it does not need).
  rm -f "$T/journal.log" "$T/detach-c.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_DETACH_CMD="$T/fake-detach" \
    FAKE_DETACH_LOG="$T/detach-c.log" FAKE_PRCHECKS_LOG="$T/prchecks.log" \
      bash "$SELF" --from-main "$_DFM" --wait 5 2>&1)" || RC=$?
  check_rc "detach-outside-cgroup-rc" "$RC" 0
  [ -s "$T/detach-c.log" ] && bad "detach-not-taken-outside-cgroup" || ok "detach-not-taken-outside-cgroup"

  # 21c-1..21c-4 (#211). THE PREDICATE MUST SEE EVERY CGROUP THAT CAN COLLECT US.
  #     It used to answer 0 for the daemon's unit ALONE, so a chain launched from
  #     a tool call's own `run-<uuid>.scope` — the common case for an agent-driven
  #     ship — declined to detach, stayed in the launcher's group, and was
  #     SIGTERMed rc=143 with its commit already on main (CHAIN-07b4649f,
  #     2026-11-28). The fixture writes real cgroup LINES through the
  #     OC_SHIPCHAIN_CGROUP_FILE seam and asserts the verdict of
  #     shipchain_in_bounce_cgroup, with a positive control (21a) already proving
  #     the detach itself fires.
  #
  #     Under OC_SHIPCHAIN_SELFTEST=1 `auto` short-circuits to 0, so each leg
  #     passes the explicit verdict through the hook it is testing by using
  #     `auto` PLUS a cgroup file: the hook has to be UNSET for the file to be
  #     read, which is why these run with OC_SHIPCHAIN_IN_UNIT_CGROUP removed.
  # The predicate is a FUNCTION inside oc-ship, so extract and evaluate it in
  # isolation instead of invoking the tool: a chain invocation would need a whole
  # fixture repo per leg and would answer a different question (whether the chain
  # RUNS, not what the predicate SAW). awk pulls the function body out of the
  # script UNDER TEST, so these legs cannot drift from the shipped predicate.
  _cg_verdict() { # $1 = cgroup-file content -> "detach" | "stay"
    printf '%s\n' "$1" > "$T/cg-probe.txt"
    local _body
    _body="$(awk '/^shipchain_in_bounce_cgroup\(\)/,/^}/' "$SELF")"
    [ -n "$_body" ] || { echo "NO-FUNCTION"; return 0; }
    env -u OC_SHIPCHAIN_IN_UNIT_CGROUP -u OC_SHIPCHAIN_SELFTEST \
        OC_SHIPCHAIN_CGROUP_FILE="$T/cg-probe.txt" \
        bash -c "$_body"'
shipchain_in_bounce_cgroup && echo detach || echo stay' 2>/dev/null
  }
  _cg_case() { # $1=name $2=content $3=want
    local _got; _got="$(_cg_verdict "$2")"
    [ "$_got" = "$3" ] && ok "detach-predicate-$1" \
      || bad "detach-predicate-$1 (want $3, got '$_got' for cgroup '$2')"
  }
  # the daemon's own unit — the case the predicate already covered
  _cg_case "daemon-unit" "0::/user.slice/user-1000.slice/user@1000.service/app.slice/opencrabs-ops.service" detach
  # THE #211 CASE: a tool call's transient scope. Pre-fix this answered "stay".
  _cg_case "transient-run-scope" "0::/user.slice/user-1000.slice/user@1000.service/app.slice/run-r4224bed401344e19b5307b92f27a5272.scope" detach
  # negative control: an ordinary interactive session slice is NOT a launcher
  # cgroup. Without this leg the predicate could be "detach always" and pass both
  # arms above — and every plain chain would pay a scope creation it does not need.
  _cg_case "plain-session-slice-stays" "0::/user.slice/user-1000.slice/session-3.scope" stay
  # negative control 2: a unit whose NAME merely ends in `-run-foo.scope` inside
  # another slice must not be read as a transient run scope (the match is on the
  # path segment, not a substring).
  _cg_case "lookalike-name-stays" "0::/user.slice/user-1000.slice/user@1000.service/app.slice/my-run-foo.scope" stay

  # 21d/21e. SURVIVAL + its NEGATIVE CONTROL, both in-selftest. The driver
  #     launches the chain in its OWN session, waits for it to be inside the
  #     gate, then SIGTERMs that session's process group — the closest a
  #     fixture gets to the swap's cgroup teardown. HOOK=1 must SURVIVE;
  #     HOOK=0 (detach disabled) must TRUNCATE. Without 21e, 21d would only
  #     prove the fixture is slow — the detach, not luck, has to be what saves
  #     the run.
  cat > "$T/survive-driver.sh" <<'DRIVER'
#!/usr/bin/env bash
# $1=T  $2=SELF  $3=SHA  $4=HOOK (1 = detach on, 0 = detach off)
T="$1"; SELF="$2"; SHA="$3"; HOOK="$4"
J="$T/surv-journal.log"; D="$T/detach-surv.log"
rm -f "$J" "$D"
setsid env \
  OC_SHIPCHAIN_IMPL=0 OC_SHIPCHAIN_IN_UNIT_CGROUP="$HOOK" \
  OC_SHIPCHAIN_DETACH_CMD="$T/fake-detach" FAKE_DETACH_LOG="$D" \
  OC_SHIPCHAIN_LOG="$T/detach-surv-stdio.log" \
  FAKE_SLOW_SHIP=3 \
  OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
  OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
  OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$J" \
  OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
  bash "$SELF" --from-main "$SHA" --wait 5 > "$T/surv.out" 2>&1 &
CHAIN_PID=$!
i=0
while [ "$i" -lt 300 ]; do
  grep -q "LEG4 ship start" "$J" 2>/dev/null && break
  i=$((i+1)); sleep 0.05
done
kill -TERM -"$CHAIN_PID" 2>/dev/null
wait "$CHAIN_PID" 2>/dev/null
i=0
while [ "$i" -lt 400 ]; do
  grep -q "DONE SWAPPED" "$J" 2>/dev/null && break
  i=$((i+1)); sleep 0.05
done
grep -q "DONE SWAPPED" "$J" && echo SURVIVED || echo TRUNCATED
DRIVER
  chmod +x "$T/survive-driver.sh"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  SURV="$(bash "$T/survive-driver.sh" "$T" "$SELF" "$DSHA" 1 2>/dev/null | tail -1)"
  [ "$SURV" = "SURVIVED" ] && ok "detach-survives-group-kill" || bad "detach-survives-group-kill (got '$SURV')"
  grep -q "FAKE-DETACH-STDIO-BOUND" "$T/detach-surv-stdio.log" \
    && ok "detach-surv-stdio-bound-to-fixture" || bad "detach-surv-stdio-bound-to-fixture"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  TRUNC="$(bash "$T/survive-driver.sh" "$T" "$SELF" "$DSHA" 0 2>/dev/null | tail -1)"
  [ "$TRUNC" = "TRUNCATED" ] && ok "no-detach-truncates-on-kill" || bad "no-detach-truncates-on-kill (got '$TRUNC')"

  # ---- #369: THE ARM-TIME USER-BUS REFUSAL, AND THE DETACH ADVICE ----------
  # Facet A: a chain with no systemd user bus can NEVER pass LEG5, so it must be
  # refused at ARM (before a gate is spent) rather than at the end. Facet B: the
  # detach's "Re-executing outside it via: systemd-run --user ..." advice is
  # unrunnable from such a process, so it must not be printed there.
  #
  # THE SEAM IS OC_SHIPCHAIN_BUS_PROBE_CMD: under OC_SHIPCHAIN_SELFTEST the
  # probe answers PASS without touching the host (hermeticity), so these legs
  # override it explicitly. `false` is a busless process; `true` is a busful one.
  # Both directions are asserted — a refusal that fires always is as wrong as one
  # that never fires, and only the pair can tell the two apart.
  _bus_case() { # $1=probe-cmd $2=want-rc  (asserts the refusal ONLY when busless)
    local _probe="$1" _want="$2" _rc=0 _o=""
    git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
    rm -f "$T/journal.log"
    _o="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
      OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
      OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
      OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      OC_SHIPCHAIN_BUS_PROBE_CMD="$_probe" \
        bash "$SELF" --from-main "$_DFM" --wait 5 2>&1)" || _rc=$?
    printf '%s' "$_o" > "$T/bus-out.log"
    printf '%s' "$_rc"
  }
  _brc="$(_bus_case false 3)"
  check_rc "369-busless-refused-at-arm" "$_brc" 3
  OUT="$(cat "$T/bus-out.log")"
  # The refusal must name the REAL cause. A lane told "infra" hunts a phantom
  # (that was the 90-second burn), so the diagnostic is the assertion.
  case "$OUT" in *"no systemd user bus"*) ok "369-refusal-names-the-bus" ;; *) bad "369-refusal-names-the-bus (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # ...and it must state that nothing was spent, or a lane cannot tell this
  # precondition apart from a gate failure.
  case "$OUT" in *"REFUSED AT ARM"*) ok "369-refusal-says-nothing-dispatched" ;; *) bad "369-refusal-says-nothing-dispatched (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # THE RESUME THE READER NEEDS: the same verb, from a shell that has the bus.
  case "$OUT" in *"oc-ship --from-main"*) ok "369-refusal-names-the-resume" ;; *) bad "369-refusal-names-the-resume (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # It must NOT be dressed as infrastructure: rc 6 would send the lane to
  # re-dispatch a gate that never ran.
  case "$OUT" in *"rc 6"*|*"infrastructure fault"*) bad "369-refusal-not-labelled-infra (the message calls it infra)" ;; *) ok "369-refusal-not-labelled-infra" ;; esac
  # The refusal must be JOURNALED, or the fleet's record of the class is empty.
  grep -q "ARM REFUSED: no systemd user bus" "$T/journal.log" 2>/dev/null \
    && ok "369-refusal-journaled" || bad "369-refusal-journaled (journal: $(head -c 300 "$T/journal.log" 2>/dev/null))"
  # NEGATIVE CONTROL / POSITIVE CONTROL IN ONE: a BUSFUL probe must NOT refuse.
  # Without this, "always refuse" passes every leg above — and every real chain
  # would die at arm on a healthy box.
  _brc="$(_bus_case true 0)"
  check_rc "369-busful-not-refused" "$_brc" 0
  OUT="$(cat "$T/bus-out.log")"
  case "$OUT" in *"no systemd user bus"*) bad "369-busful-no-refusal-text (a busful chain printed the refusal)" ;; *) ok "369-busful-no-refusal-text" ;; esac
  grep -q "ARM REFUSED" "$T/journal.log" 2>/dev/null \
    && bad "369-busful-not-journaled-as-refused" || ok "369-busful-not-journaled-as-refused"

  # FACET B — the detach advice, tested where the detach actually FIRES (21a's
  # fixture, re-run with a busless probe). The re-exec must NOT be promised and
  # must NOT be attempted: exec'ing `systemd-run --user` from a busless process
  # is the silent truncation LAW 17 exists to prevent.
  rm -f "$T/journal.log" "$T/detach-369.log" "$T/detach-369-stdio.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=1 OC_SHIPCHAIN_DETACH_CMD="$T/fake-detach" \
    OC_SHIPCHAIN_BUS_PROBE_CMD=false \
    OC_SHIPCHAIN_LOG="$T/detach-369-stdio.log" \
    FAKE_DETACH_LOG="$T/detach-369.log" FAKE_PRCHECKS_LOG="$T/prchecks.log" \
      bash "$SELF" --from-main "$_DFM" --wait 5 2>&1)" || RC=$?
  # The detach could not run, so the chain proceeds in place and the ARM GUARD
  # is what stops it — rc 3, the precondition class.
  check_rc "369-busless-detach-refused" "$RC" 3
  # THE DEFECT ITSELF: no promise of a recovery this process cannot perform.
  case "$OUT" in *"Re-executing outside it via"*) bad "369-detach-no-reexec-promise (promised an unrunnable re-exec)" ;; *) ok "369-detach-no-reexec-promise" ;; esac
  # ...and it must SAY why, naming the bus, not the cgroup.
  case "$OUT" in *"The detach CANNOT be performed"*) ok "369-detach-names-the-impossibility" ;; *) bad "369-detach-names-the-impossibility (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # No exec happened: the fake launcher was never invoked.
  [ -s "$T/detach-369.log" ] && bad "369-detach-not-attempted (exec'd a launcher that cannot exist)" || ok "369-detach-not-attempted"
  # POSITIVE CONTROL: with a busful probe the SAME fixture detaches and DOES
  # print the promise — so the legs above are not asserting on a detach that
  # never fires for unrelated reasons (21a's guard, re-established here).
  rm -f "$T/journal.log" "$T/detach-369b.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=1 OC_SHIPCHAIN_DETACH_CMD="$T/fake-detach" \
    OC_SHIPCHAIN_BUS_PROBE_CMD=true \
    OC_SHIPCHAIN_LOG="$T/detach-369b-stdio.log" \
    FAKE_DETACH_LOG="$T/detach-369b.log" FAKE_PRCHECKS_LOG="$T/prchecks.log" \
      bash "$SELF" --from-main "$_DFM" --wait 5 2>&1)" || RC=$?
  check_rc "369-busful-detach-rc0" "$RC" 0
  case "$OUT" in *"Re-executing outside it via"*) ok "369-busful-advice-unchanged" ;; *) bad "369-busful-advice-unchanged (the promise is gone on a healthy bus: $(head -c 300 <<< "$OUT"))" ;; esac
  [ -s "$T/detach-369b.log" ] && ok "369-busful-detach-fired" || bad "369-busful-detach-fired"

  # THE FORM THAT ACTUALLY ACTS. The legs above drive `--sha S --branch B`,
  # which the retirement guard exempts under OC_SHIPCHAIN_SELFTEST -- so on
  # their own they would prove the refusal fires on a path no operator uses.
  # The guard's real subject is `--from-main <sha>`, the ONE blessed acting
  # verb, and it must refuse there too: that chain is the one that burns a gate
  # before discovering it cannot swap. Asserted on the REAL entry point, with a
  # fixture commit already on origin/main so LEG1/2/3 skip and the guard is the
  # first thing that can stop it.
  _fm_sha="$(git -C "$T/clone" rev-parse origin/main)"
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_BUS_PROBE_CMD=false \
      bash "$SELF" --from-main "$_fm_sha" --wait 5 2>&1)" || RC=$?
  check_rc "369-from-main-busless-refused" "$RC" 3
  case "$OUT" in *"no systemd user bus"*) ok "369-from-main-names-the-bus" ;; *) bad "369-from-main-names-the-bus (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # THE SPEND THIS PREVENTS: the gate must NOT have been dispatched. A refusal
  # that still launched the carrier has saved nothing, and that is the exact
  # cost (#369: ~90 s, one gate) the guard exists to remove.
  [ -s "$T/prchecks.log" ] && bad "369-from-main-dispatched-a-gate ($(head -c 200 "$T/prchecks.log"))" || ok "369-from-main-dispatched-a-gate"
  # POSITIVE CONTROL: the SAME verb with a bus must not refuse -- otherwise
  # "always refuse" satisfies every leg here and breaks the fleet's only
  # acting form on a healthy box.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_BUS_PROBE_CMD=true \
      bash "$SELF" --from-main "$_fm_sha" --wait 5 2>&1)" || RC=$?
  case "$OUT" in *"no systemd user bus"*) bad "369-from-main-busful-not-refused (refused a busful chain)" ;; *) ok "369-from-main-busful-not-refused" ;; esac
  grep -q "ARM REFUSED" "$T/journal.log" 2>/dev/null \
    && bad "369-from-main-busful-not-journaled-refused" || ok "369-from-main-busful-not-journaled-refused"

  # A BUSLESS REHEARSAL IS STILL LEGAL. `--dry-run` is a blessed form and it
  # exits before the guard by design: it dispatches nothing, so the bus is not
  # a precondition it can violate. Pinned so a future "move the guard earlier"
  # does not silently make the rehearsal unrunnable on a busless box.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_BUS_PROBE_CMD=false \
      bash "$SELF" --from-main "$_fm_sha" --dry-run 2>&1)" || RC=$?
  check_rc "369-busless-dryrun-still-allowed" "$RC" 0
  case "$OUT" in *"would enter at LEG4"*) ok "369-busless-dryrun-reports-leg4" ;; *) bad "369-busless-dryrun-reports-leg4 (got: $(head -c 300 <<< "$OUT"))" ;; esac

  # ---- #421: THE REFUSAL MUST NAME THE MANAGER THAT ACTUALLY HAS NO BUS -----
  # THE DEFECT (#369 shipped a single text). It sent every busless reader to "a
  # shell that HAS the user bus" — which is the HEALTHY half of the setup when
  # the lane had wrapped ITSELF in a system-manager unit (`systemd-run` WITHOUT
  # `--user`). Measured 2026-12-21, lane a38499fc, CHAIN-0d7b4ec0-20261221T163657Z:
  # the agent shell had 2 of 2 vars, the unit systemd[1] created had 0 of 2,
  # `systemd-run --user` had 2 of 2 — so the diagnosis pointed at the one part
  # that was working, and the burn was a hunt for a phantom downed bus.
  #
  # The classifier reads /proc/self/cgroup through the SAME seam
  # shipchain_in_bounce_cgroup uses (OC_SHIPCHAIN_CGROUP_FILE — no second env
  # var for the same file). ONE chain per slice: the two slices are the two
  # texts. The third class ("unknown") is a PURE FUNCTION call below — no
  # clone, no chain, no gate.
  _bus_case_cg() { # $1=cgroup-file content -> echoes the rc
    local _cgc="$1" _rc=0 _o=""
    printf '%s\n' "$_cgc" > "$T/cg-bus.txt"
    git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
    rm -f "$T/journal.log"
    _o="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
      OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
      OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
      OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      OC_SHIPCHAIN_BUS_PROBE_CMD=false OC_SHIPCHAIN_CGROUP_FILE="$T/cg-bus.txt" \
        bash "$SELF" --from-main "$_DFM" --wait 5 2>&1)" || _rc=$?
    printf '%s' "$_o" > "$T/bus-out.log"
    printf '%s' "$_rc"
  }
  # ARM 1/3 — THE SYSTEM SLICE. This is the incident's shape: `systemd[1]` made
  # the unit, so the env is clean BY CONSTRUCTION and the user manager is not
  # the suspect. The die must SAY so and must name BOTH measured remedies.
  _brc="$(_bus_case_cg "0::/system.slice/oc-ship-chain-20261221T163657Z.service")"
  check_rc "421-system-slice-refused-rc3" "$_brc" 3
  OUT="$(cat "$T/bus-out.log")"
  case "$OUT" in *"SYSTEM manager"*|*"system.slice"*) ok "421-system-slice-names-the-manager" ;; *) bad "421-system-slice-names-the-manager (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # Remedy 1: add --user, so the USER manager creates the unit.
  case "$OUT" in *"systemd-run --user"*) ok "421-system-slice-names-remedy-user-flag" ;; *) bad "421-system-slice-names-remedy-user-flag (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # Remedy 2: keep the system unit and INJECT the vars with --setenv ...
  case "$OUT" in *"--setenv"*) ok "421-system-slice-names-remedy-setenv" ;; *) bad "421-system-slice-names-remedy-setenv (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # ... and it must name the VARIABLE, not just the flag: --setenv with the
  # wrong name is the same clean env bought twice.
  case "$OUT" in *"XDG_RUNTIME_DIR="*) ok "421-system-slice-setenv-names-the-var" ;; *) bad "421-system-slice-setenv-names-the-var (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # THE #369 PINS STILL HOLD IN THIS BRANCH. A sharper suspect must not cost the
  # reader the three facts the refusal was built to carry.
  case "$OUT" in *"no systemd user bus"*) ok "421-system-slice-keeps-bus-pin" ;; *) bad "421-system-slice-keeps-bus-pin (got: $(head -c 300 <<< "$OUT"))" ;; esac
  case "$OUT" in *"REFUSED AT ARM"*) ok "421-system-slice-keeps-refused-pin" ;; *) bad "421-system-slice-keeps-refused-pin (got: $(head -c 300 <<< "$OUT"))" ;; esac
  case "$OUT" in *"oc-ship --from-main"*) ok "421-system-slice-keeps-resume-pin" ;; *) bad "421-system-slice-keeps-resume-pin (got: $(head -c 300 <<< "$OUT"))" ;; esac
  case "$OUT" in *"rc 6"*|*"infrastructure fault"*) bad "421-system-slice-not-labelled-infra (the message calls it infra)" ;; *) ok "421-system-slice-not-labelled-infra" ;; esac
  grep -q "ARM REFUSED: no systemd user bus" "$T/journal.log" 2>/dev/null \
    && ok "421-system-slice-journaled" || bad "421-system-slice-journaled (journal: $(head -c 300 "$T/journal.log" 2>/dev/null))"
  # ARM 2/3 — THE USER SLICE. Here the system manager is NOT the suspect: the
  # lane is in the user manager's own slice, so the two-remedies text would be
  # advice to fix something that is not broken. The discrimination is the
  # assertion — without it, "print the system text always" passes arm 1.
  _brc="$(_bus_case_cg "0::/user.slice/user-0.slice/user@0.service/app.slice/opencrabs-ops.service")"
  check_rc "421-user-slice-refused-rc3" "$_brc" 3
  OUT="$(cat "$T/bus-out.log")"
  case "$OUT" in *"SYSTEM manager"*|*"system.slice"*) bad "421-user-slice-does-not-blame-the-system-manager (it blames the system manager from a user slice)" ;; *) ok "421-user-slice-does-not-blame-the-system-manager" ;; esac
  # ...and it still REFUSES: the slice classification must only change the
  # PROSE, never whether the refusal fires (rc 3, no rc change anywhere).
  case "$OUT" in *"no systemd user bus"*) ok "421-user-slice-still-refuses" ;; *) bad "421-user-slice-still-refuses (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # Its #369 advice is where the bus actually is for this reader: the shell.
  case "$OUT" in *"a shell that HAS the user bus"*) ok "421-user-slice-keeps-advice" ;; *) bad "421-user-slice-keeps-advice (got: $(head -c 300 <<< "$OUT"))" ;; esac
  # ARM 3/3 — THE UNKNOWN CLASS, as a PURE FUNCTION: an unrecognised (or
  # unreadable) cgroup must land on the ORIGINAL #369 text, never a guess. This
  # is the default that keeps every pre-#421 reader working, so it costs no
  # chain to assert: lift the function out of $SELF and call it.
  _fn="$(awk '/^shipchain_bus_manager\(\)/,/^}/' "$SELF")"
  printf '0::/init.scope\n' > "$T/cg-bus.txt"
  _mgr="$(OC_SHIPCHAIN_CGROUP_FILE="$T/cg-bus.txt" bash -c "$_fn
shipchain_bus_manager" 2>/dev/null)"
  [ "$_mgr" = "unknown" ] && ok "421-unknown-cgroup-does-not-guess" || bad "421-unknown-cgroup-does-not-guess (got '$_mgr')"
  # and the classifier's other two answers are asserted the same cheap way, so
  # a helper that always says "unknown" cannot pass the two chain arms above by
  # accident of a text that never changed.
  printf '0::/system.slice/oc-ship-chain-20261221T163657Z.service\n' > "$T/cg-bus.txt"
  _mgr="$(OC_SHIPCHAIN_CGROUP_FILE="$T/cg-bus.txt" bash -c "$_fn
shipchain_bus_manager" 2>/dev/null)"
  [ "$_mgr" = "system" ] && ok "421-classifier-says-system" || bad "421-classifier-says-system (got '$_mgr')"
  printf '0::/user.slice/user-0.slice/user@0.service/app.slice/opencrabs-ops.service\n' > "$T/cg-bus.txt"
  _mgr="$(OC_SHIPCHAIN_CGROUP_FILE="$T/cg-bus.txt" bash -c "$_fn
shipchain_bus_manager" 2>/dev/null)"
  [ "$_mgr" = "user" ] && ok "421-classifier-says-user" || bad "421-classifier-says-user (got '$_mgr')"


  # ---- #454: THE DETACH MUST OUTLIVE ITS LAUNCHER ---------------------------
  # THE DEFECT: `shipchain_ensure_detached` re-exec'd under `systemd-run --user
  # --scope --collect`. A `--scope` is a transient SCOPE IN THE LAUNCHER'S OWN
  # CGROUP, so when the launcher's unit is collected the chain is collected with
  # it — the scope's own pgid buys nothing (measured on this box: `--scope …
  # setsid -w` gives the chain a NEW pgid and it dies at the launcher's
  # deadline anyway, terminal marker ABSENT after 9 s). FIELD CASE
  # CHAIN-c39e1223-20261230T145712Z: SIGTERM at 118 s against a 120 s launcher
  # deadline, commit already ff-merged onto main — a landed-but-unshipped tip
  # and nothing announcing it.
  #
  # THE FIX: a transient SERVICE in its own cgroup (`…/app.slice/<unit>.service`)
  # which the launcher's teardown does not reach.
  #
  # WHY THIS IS A LIVE ARM AND NOT A FAKE ONE: §21 above drives a FIXTURE
  # (`OC_SHIPCHAIN_DETACH_CMD=$T/fake-detach`) because a fixture cannot build
  # cgroups. That seam STAYS, but it means every arm above answers "does the
  # chain detach", never "does the DEFAULT construct survive the launcher". The
  # arms below exercise the REAL default end to end. The argv is not copied
  # here: `exec` is shadowed by a function and the shipped
  # `shipchain_ensure_detached` body is lifted out of $SELF and RUN, so the
  # words asserted on are the words the tool actually execs (a copy would drift
  # silently and the assertion would prove nothing about what ships).
  #
  # HERMETICITY (#454 req): the battery also runs on boxes with NO systemd user
  # bus. `systemd-run --user` cannot run there at all, so these arms ask the bus
  # first and SKIP — loudly, through the suite's SKIP counter, never a silent
  # green. `systemd-run --user --scope --collect /bin/true` is the SAME probe
  # shipchain_user_bus_probe already uses, so the arm and the tool cannot
  # disagree about whether the bus is there.
  _has_user_bus() { [ -n "${XDG_RUNTIME_DIR:-}" ] || return 1; systemd-run --user --scope --collect /bin/true >/dev/null 2>&1; }

  # The payload the detached service runs. Writes its terminal marker LAST, and
  # logs over 6 s while the launcher dies at 2 s.
  cat > "$T/d454-payload.sh" <<'P454'
#!/usr/bin/env bash
M="$1"; N="${2:-6}"; i=0
while [ "$i" -lt "$N" ]; do i=$((i+1)); sleep 1; echo "d454 tick $i"; done
printf 'D454 COMPLETED\n' >> "$M"
P454
  # rc payloads.
  printf '#!/usr/bin/env bash\nexit 7\n'                      > "$T/d454-exit7.sh"
  printf '#!/usr/bin/env bash\nsleep 1; kill -TERM $$\n'      > "$T/d454-term.sh"
  printf '#!/usr/bin/env bash\nsleep 1; kill -KILL $$\n'      > "$T/d454-kill.sh"
  printf '#!/usr/bin/env bash\necho "D454 CWD=$(pwd)"; echo "D454 DET=${OC_SHIPCHAIN_DETACHED:-<unset>}"; echo "D454 LOG=${OC_SHIPCHAIN_LOG:-<unset>}"\n' > "$T/d454-env.sh"
  chmod +x "$T/d454-payload.sh" "$T/d454-exit7.sh" "$T/d454-term.sh" "$T/d454-kill.sh" "$T/d454-env.sh"

  # Dumps the argv the SHIPPED default builds. `exec` is a bash builtin a
  # function may shadow (POSIX sh has no such hook), so the exec's own arguments
  # are captured verbatim — the array, not a word-split echo of it.
  cat > "$T/d454-argv.sh" <<'A454'
#!/usr/bin/env bash
_SELF_UNDER="$1"; SELF="$2"; shift 2
ORIG_ARGS=("$@")
SHA="${OC_PROBE_SHA:-4cc236bc7deadbeef0000000000000000000000}"
OC_SHIPCHAIN_IN_UNIT_CGROUP=1
OC_SHIPCHAIN_SELFTEST=1
eval "$(awk '/^shipchain_in_bounce_cgroup\(\)/,/^}/' "$_SELF_UNDER")"
eval "$(awk '/^shipchain_user_bus_probe\(\)/,/^}/' "$_SELF_UNDER")"
eval "$(awk '/^shipchain_ensure_detached\(\)/,/^}/' "$_SELF_UNDER")"
exec() { printf '%s\0' "$@" > "$ARGV_DUMP"; }
shipchain_ensure_detached
A454
  chmod +x "$T/d454-argv.sh"

  ARGV_DUMP="$T/d454-argv.bin" OC_SHIPCHAIN_LOG="$T/d454-argv-dlog.log" \
    bash "$T/d454-argv.sh" "$SELF" "$SELF" /bin/true 2>/dev/null
  if [ -s "$T/d454-argv.bin" ]; then
    mapfile -d '' -t _D454A < "$T/d454-argv.bin"
  else
    _D454A=()
  fi
  if [ "${#_D454A[@]}" -eq 0 ]; then
    bad "454-default-detach-argv-modified"
  else
    ok "454-default-detach-argv-modified"
    case " ${_D454A[*]} " in
      *" --scope "*|*" --scope") bad "454-default-detach-is-not-a-scope (the scope shape is the #454 defect)" ;;
      *) ok "454-default-detach-is-not-a-scope" ;;
    esac
    case " ${_D454A[*]} " in
      *" --collect "*|*" --collect") ok "454-default-detach-collects" ;;
      *) bad "454-default-detach-collects" ;;
    esac
    case " ${_D454A[*]} " in
      *" --wait "*|*" --wait") ok "454-default-detach-waits" ;;
      *) bad "454-default-detach-waits" ;;
    esac
    case " ${_D454A[*]} " in
      *" --pipe "*|*" --pipe") ok "454-default-detach-pipes-stdio" ;;
      *) bad "454-default-detach-pipes-stdio" ;;
    esac
    case " ${_D454A[*]} " in
      *" --same-dir "*|*" --same-dir") ok "454-default-detach-same-dir" ;;
      *) bad "454-default-detach-same-dir" ;;
    esac
    case " ${_D454A[*]} " in
      *" --expand-environment=no "*|*" --expand-environment=no") ok "454-default-detach-pins-expand-environment" ;;
      *) bad "454-default-detach-pins-expand-environment" ;;
    esac
    case " ${_D454A[*]} " in
      *" --unit=oc-ship-chain-"*) ok "454-default-detach-names-a-unit" ;;
      *) bad "454-default-detach-names-a-unit" ;;
    esac
    case " ${_D454A[*]} " in
      *" --setenv=OC_SHIPCHAIN_DETACHED=1 "*) ok "454-default-detach-sets-the-guard-var" ;;
      *) bad "454-default-detach-sets-the-guard-var (the service starts with the caller's exported env DROPPED, so the loop guard var has to be passed with --setenv or the child re-detaches forever)" ;;
    esac
    case " ${_D454A[*]} " in
      *" --setenv=OC_SHIPCHAIN_LOG=$T/d454-argv-dlog.log "*) ok "454-default-detach-sets-the-log-var" ;;
      *) bad "454-default-detach-sets-the-log-var (without it the child re-derives /tmp/oc-ship-detached-<its own pid>.log — the #211 defect)" ;;
    esac
    # the rc wrapper, asserted as an EXACT argv word — a substring test would
    # match a comment or a quoted mention, and the word has to be the whole
    # argument systemd hands to `bash -c`.
    _d454_wrap=0
    for _d454_w in "${_D454A[@]}"; do
      [ "$_d454_w" = '"$@"; exit $?' ] && { _d454_wrap=1; break; }
    done
    if [ "$_d454_wrap" = "1" ]; then
      ok "454-default-detach-wraps-rc"
    else
      bad "454-default-detach-wraps-rc (the wrapper restores 143/137; without it a signal death reads 0 or 1, so a chain killed mid-leg reports success)"
    fi
  fi

  if ! _has_user_bus; then
    skip "454-detach-deadline-survives (no systemd user bus on this box)"
    skip "454-detach-rc-passthrough (no systemd user bus on this box)"
    skip "454-detach-env-and-cwd-survive (no systemd user bus on this box)"
  else
    # The array prefix UP TO AND INCLUDING the `_` argument placeholder. The
    # payload + its args are appended by each arm, exactly as the shipped
    # `exec "${_args[@]}" "$SELF" "${ORIG_ARGS[@]}"` appends them.
    _D454P=(); _d454_i=0; _d454_found=0
    for _d454_w in "${_D454A[@]}"; do
      _D454P+=("$_d454_w"); _d454_i=$((_d454_i+1))
      if [ "$_d454_w" = "_" ]; then _d454_found=1; break; fi
    done
    # NO PLACEHOLDER = NO WRAPPER. This is a FAIL, never a skip: the arms below
    # then run the WHOLE argv with the payload appended, which is the honest
    # thing to do with an implementation that hands systemd no `bash -c` at all —
    # and it is what makes the mutation control (the pre-#454 `--scope` default)
    # redden instead of quietly skipping itself green.
    if [ "$_d454_found" != "1" ]; then
      _D454P=("${_D454A[@]}")
      bad "454-detach-wrapper-placeholder-present (the argv has no `_` argument: the rc wrapper is gone, so a signal death reads 0 or 1)"
    fi

    # (a) DEADLINE. THIS IS THE ARM THAT REDS CANDIDATE A. The launcher is
    #     `timeout 2` and the payload needs 6 s, so the launcher is dead long
    #     before the payload finishes: an unterminated `--scope` takes the chain
    #     down with it, and the marker is never written. A pgid-difference arm
    #     would have GREENED THIS — measured: `--scope … setsid -w` gives the
    #     chain its own pgid and the marker is still ABSENT.
    #
    #     `|| _d454_lrc=$?` IS LOAD-BEARING: this suite is sourced into oc-ship,
    #     which runs under `set -e` (:326), and `timeout` reports 124 BY DESIGN
    #     here — an unguarded call aborts the WHOLE suite at this line with no
    #     summary and no FAIL, which is what the first draft of this arm did.
    rm -f "$T/d454-marker.sh" "$T/d454-deadline.log"
    _d454_lrc=0
    setsid timeout -k 2 2 "${_D454P[@]}" "$T/d454-payload.sh" "$T/d454-marker.sh" 6 \
      </dev/null >>"$T/d454-deadline.log" 2>&1 || _d454_lrc=$?
    _d454_w=0
    while [ "$_d454_w" -lt 120 ] && [ ! -f "$T/d454-marker.sh" ]; do
      _d454_w=$((_d454_w+1)); sleep 0.25
    done
    if [ -f "$T/d454-marker.sh" ]; then
      ok "454-detach-deadline-survives"
      # POSITIVE CONTROL for the arm above: the payload really did outlive the
      # launcher (a payload that had already finished before the deadline would
      # green the arm with NO detach at all). The launcher is reported 124 by
      # `timeout` and the log must show the payload's own tick lines.
      [ "$_d454_lrc" = "124" ] && ok "454-detach-deadline-really-fired" \
        || bad "454-detach-deadline-really-fired (launcher rc=$_d454_lrc, want 124 from timeout — the payload may have finished before the deadline)"
      grep -q 'd454 tick 1' "$T/d454-deadline.log" \
        && ok "454-detach-deadline-payload-ran" || bad "454-detach-deadline-payload-ran"
    else
      bad "454-detach-deadline-survives (no marker after 30 s — the chain did not outlive its launcher)"
    fi

    # (b) RC FIDELITY — THE SIGNAL CARRIES THE DISCRIMINATION. `exit 7` alone is
    #     GREEN WITH NO WRAPPER AT ALL, so it cannot be the rc arm: the two that
    #     can are a self-SIGTERM (-> 143) and a self-SIGKILL (-> 137). A bare
    #     service reports those as 0 on one payload and 1 on another (both
    #     measured) — never 143/137 — so an implementation that dropped the
    #     wrapper reds HERE and only here.
    _d454_rc() { # $1=payload $2=want-rc $3=label
      local _got=0
      "${_D454P[@]}" "$T/$1" </dev/null >/dev/null 2>&1 || _got=$?
      [ "$_got" = "$2" ] && ok "$3" || bad "$3 (want rc=$2 got $_got)"
    }
    _d454_rc d454-term.sh  143 "454-detach-rc-sigterm-143"
    _d454_rc d454-kill.sh  137 "454-detach-rc-sigkill-137"
    _d454_rc d454-exit7.sh   7 "454-detach-rc-exit7-7"
    # POSITIVE CONTROL for the whole rc group: a plain success must read 0, or an
    # implementation that reported 143/137 unconditionally would pass above.
    /bin/true 2>/dev/null; _d454_zero=0
    "${_D454P[@]}" /bin/true </dev/null >/dev/null 2>&1 || _d454_zero=$?
    [ "$_d454_zero" = "0" ] && ok "454-detach-rc-zero-control" \
      || bad "454-detach-rc-zero-control (want rc=0 got $_d454_zero)"

    # (c) ENV + CWD. THE ARM THAT REDS A PLAIN SERVICE while (a) and (b) stay
    #     green: a transient service starts with the caller's exported env and
    #     cwd DROPPED (measured: CWD=/root, DET/LOG unset). Losing the guard var
    #     weakens the loop guard; losing the log var sends the child to
    #     re-derive /tmp/oc-ship-detached-$$.log from its OWN pid — the #211
    #     defect the HQ order of 2026-11-21 exists to prevent.
    mkdir -p "$T/d454-cwd"
    ( cd "$T/d454-cwd" && "${_D454P[@]}" "$T/d454-env.sh" </dev/null >"$T/d454-env.out" 2>&1 ) \
      || bad "454-detach-env-probe-rc (the env probe did not exit 0)"
    grep -qF "D454 CWD=$T/d454-cwd" "$T/d454-env.out" \
      && ok "454-detach-preserves-cwd" || bad "454-detach-preserves-cwd (got: $(tr '\n' '|' < "$T/d454-env.out"))"
    grep -qF "D454 DET=1" "$T/d454-env.out" \
      && ok "454-detach-preserves-guard-var" || bad "454-detach-preserves-guard-var (got: $(tr '\n' '|' < "$T/d454-env.out"))"
    grep -qF "D454 LOG=$T/d454-argv-dlog.log" "$T/d454-env.out" \
      && ok "454-detach-preserves-log-var" || bad "454-detach-preserves-log-var (got: $(tr '\n' '|' < "$T/d454-env.out"))"

    # (d) THE LOOP GUARD MUST NOT RE-ENTER ON THE SERVICE'S OWN CGROUP. A
    #     `.service` unit must not match the bounce predicate, or the chain
    #     re-execs forever. Asserted through the SAME seam the #211 legs use, on
    #     the REAL cgroup a transient service lands in.
    _cg3="$(_cg_verdict "0::/user.slice/user-0.slice/user@0.service/app.slice/oc-ship-chain-4cc236bc-12345-1798644612.service")"
    [ "$_cg3" = "stay" ] && ok "454-detach-service-cgroup-does-not-reenter" \
      || bad "454-detach-service-cgroup-does-not-reenter (the transient service's own cgroup matched the bounce predicate: '$_cg3' — the chain would re-exec forever)"
  fi

  # ---- #77: scheduling class. A chain is BACKGROUND work and must not compete
  # with the daemon, so `low` is the DEFAULT -- and the class is read back off
  # the kernel, never echoed from the flag we just parsed.
  #
  # Every probe runs inside a subshell whose niceness is first forced to 0.
  # That is not decoration: the battery renices itself to 19 (#76), so a child
  # that lowers nothing inherits 19 -- a naive `nice=0` assertion then fails for
  # the wrong reason, and a naive `nice=19` assertion PASSES for the wrong
  # reason. #76 measured exactly that: a mutant that never renices read 19 and
  # the control reported success.
  RC=0; OUT="$(bash -c 'renice -n 0 -p $$ >/dev/null 2>&1 || :; OC_SHIPCHAIN_IMPL=0 exec bash "$0" --resolve-priority' "$SELF" 2>&1)" || RC=$?
  check_rc "priority-default-rc0" "$RC" 0
  grep -qx 'priority=low' <<< "$OUT" \
    && ok "priority-default-class-low" || bad "priority-default-class-low (got: $OUT)"
  grep -qx 'nice=19' <<< "$OUT" \
    && ok "priority-default-nice-19" || bad "priority-default-nice-19 (got: $OUT)"
  # #77 req 2: the CHILD, not just this process. The probe forks a real child
  # after the renice; if the apply moved below that spawn this reads 0 while the
  # parent still reads 19, so it discriminates ORDERING.
  grep -qx 'child_nice=19' <<< "$OUT" \
    && ok "priority-default-child-nice-19" || bad "priority-default-child-nice-19 (got: $OUT)"
  grep -q '^applied=.*renice' <<< "$OUT" \
    && ok "priority-default-applied-names-renice" || bad "priority-default-applied-names-renice (got: $OUT)"

  # 15b. `normal` must really leave the process alone. Asserted from a 0
  #      baseline so "did nothing" is distinguishable from "inherited 0".
  RC=0; OUT="$(bash -c 'renice -n 0 -p $$ >/dev/null 2>&1 || :; OC_SHIPCHAIN_IMPL=0 exec bash "$0" --priority normal --resolve-priority' "$SELF" 2>&1)" || RC=$?
  check_rc "priority-normal-rc0" "$RC" 0
  grep -qx 'priority=normal' <<< "$OUT" \
    && ok "priority-normal-class" || bad "priority-normal-class (got: $OUT)"
  grep -qx 'nice=0' <<< "$OUT" \
    && ok "priority-normal-nice-0" || bad "priority-normal-nice-0 (got: $OUT)"
  grep -qx 'child_nice=0' <<< "$OUT" \
    && ok "priority-normal-child-nice-0" || bad "priority-normal-child-nice-0 (got: $OUT)"
  grep -qx 'applied=none' <<< "$OUT" \
    && ok "priority-normal-applied-none" || bad "priority-normal-applied-none (got: $OUT)"

  # 15c. a typo must be refused, not silently treated as `normal` -- an accepted
  #      but ignored flag is indistinguishable from an honoured one.
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 bash "$SELF" --priority hig --resolve-priority 2>&1)" || RC=$?
  check_rc "priority-bad-value-rc2" "$RC" 2
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 bash "$SELF" --priority 2>&1)" || RC=$?
  check_rc "priority-missing-value-rc2" "$RC" 2
  # rc alone is not sufficient: see the twin leg in oc-deploy -- an unvalidated
  # flag can exit 2 downstream for an unrelated reason, so the diagnostic is
  # what discriminates validation from a later usage error.
  grep -q -- '--priority needs' <<< "$OUT" \
    && ok "priority-missing-value-names-the-flag" || bad "priority-missing-value-names-the-flag (got: $OUT)"

  # 15d. the class must reach the OPERATOR, not just the probe. The stderr line
  #      prints on every non-probe invocation, so a lane reading a chain's log
  #      can tell what class it ran at without re-deriving it from argv.
  RC=0; OUT="$(renice -n 0 -p $$ >/dev/null 2>&1 || :; OC_SHIPCHAIN_IMPL=0 OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" OC_FORK_REPO="$T/clone" \
    bash "$SELF" --eval-docs-skip "$FSHA" 2>&1)" || RC=$?
  check_rc "priority-stderr-line-rc1" "$RC" 1
  grep -q 'oc-ship: priority=low (nice=19' <<< "$OUT" \
    && ok "priority-stderr-names-class" || bad "priority-stderr-names-class (got: $OUT)"

  # ---- #79: a SIGNAL must terminate the chain, and must be LABELLED so a
  # supervisor can refuse to re-arm it.
  #
  # Before the fix `_chain_exit_handler` was trapped on `EXIT INT TERM` and
  # never called `exit`, so SIGTERM released the landing lock, journalled, woke
  # the arming lane, finished the log row -- and then RESUMED execution,
  # unlocked, mid-leg, with a wake already sent. A kill read as a clean stop.
  #
  # The arm is built as a PAIR, because rc alone cannot discriminate: a chain
  # that exits 143 AFTER completing its work also reads 143. The signal is sent
  # while the CARRIER SHIP is still running (the only slow leg left on
  # --from-main), so a chain that resumes goes on to print the completion marker
  # -- and its ABSENCE is what proves termination rather than a late exit.
  #
  # THE SHA MUST BE FRESHLY LANDED, not the long-lived $FSHA: earlier fixture
  # legs force-push onto origin/main, so $FSHA stops being an ancestor and the
  # --from-main ancestry check dies rc 5 before the carrier is ever dispatched
  # (measured: rc 5 in 0.5s, no signal sent). The suite's own recipe is a fresh
  # branch cut at the point of use; fm_land commits one on main.
  rm -f "$T/journal.log" "$T/prchecks-sig.log" "$T/sig.out"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  _SIGSHA="$(fm_land)"
  cat > "$T/sig-driver.sh" <<'DRIVER'
#!/usr/bin/env bash
T="$1"; SELF="$2"; SHA="$3"
# MIGRATED (--from-main): FAKE_SLOW_GATE was a GATE latency, and this verb
# dispatches no gate -- the window to SIGTERM inside is the CARRIER SHIP, so
# the knob is FAKE_SLOW_SHIP and the marker is the LEG4 start row. Without both
# moves the driver killed an ALREADY-EXITED chain (rc 0, no signal at all),
# which is how this arm first reddened after the landing half was deleted.
FAKE_SLOW_SHIP=3 \
OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$T/tools-sig.log" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
  bash "$SELF" --from-main "$SHA" --wait 5 >"$T/sig.out" 2>&1 &
pid=$!
i=0
while [ "$i" -lt 400 ]; do grep -q "LEG4 ship start" "$T/journal.log" 2>/dev/null && break; i=$((i+1)); sleep 0.02; done
kill -TERM "$pid" 2>/dev/null
wait "$pid"
echo "rc=$?"
DRIVER
  chmod +x "$T/sig-driver.sh"
  SIGLINE="$(bash "$T/sig-driver.sh" "$T" "$SELF" "$_SIGSHA" 2>/dev/null | tail -1)"
  check_rc "signal-term-exit-code" "${SIGLINE#rc=}" 143
  # The completion marker is the journal's, matching the detach arms' convention:
  # a chain that RESUMED after the signal runs LEG2 to the end and writes it.
  grep -q "DONE SWAPPED" "$T/journal.log" 2>/dev/null && bad "signal-term-did-not-continue" || ok "signal-term-did-not-continue"
  # #74 preservation: the log row must still NAME the signal. Without this arm
  # the annotation can be dropped by any future trap reordering and every other
  # #79 arm still passes -- the exit code is right, the label is gone.
  grep -q '"signal":"TERM"' "$T/tools-sig.log" 2>/dev/null && ok "signal-term-labelled-in-log" || bad "signal-term-labelled-in-log: $(tail -2 "$T/tools-sig.log" 2>/dev/null | tr '\n' ' ')"
  # factory #161: the SAME row must carry the structured cancel_class beside
  # the prose (this file exists HERE, not earlier — the leg first lived ~2300
  # lines up and read the log before the signal fixture wrote it).
  if jq -e 'select(.extra.cancel_class != null) | .extra.cancel_class == "CANCELLED"' "$T/tools-sig.log" >/dev/null 2>&1; then
    ok "cancel-class-on-signaled-row"
  else bad "cancel-class-on-signaled-row: $(tail -1 "$T/tools-sig.log" 2>/dev/null | cut -c1-200)"; fi
  # ... and the signal NAME beside it, so the class is actionable without the prose
  if jq -e 'select(.extra.cancel_signal != null) | .extra.cancel_signal == "TERM"' "$T/tools-sig.log" >/dev/null 2>&1; then
    ok "cancel-signal-on-signaled-row"
  else bad "cancel-signal-on-signaled-row: $(tail -1 "$T/tools-sig.log" 2>/dev/null | cut -c1-200)"; fi
  # ======================================================================
  # factory #324 — A SIGNAL IS NOT AN OUTCOME.
  #
  # THE DEFECT. `_chain_exit_handler` decided a signalled chain's manifest
  # state from ONE fact — "a signal arrived" — and stamped ABANDONED over it,
  # in prose that said "the author closed it" and with `--by "oc-ship (author
  # close)"`. Measured TWICE in one night, both over a REAL deploy:
  #   CHAIN-8aa0bad5 / sha 9cf9febe: chain CANCELLED 02:47:06Z, swap completed
  #     02:47:03Z -> manifest CANCELLED
  #   CHAIN-7d82e63b / sha 7d82e63b: chain CANCELLED rc=143 23:34:04Z, swap
  #     completed 23:34:40Z (36 s AFTER the chain stopped) -> manifest ABANDONED
  # In both the host ran the new binary while the record said the work was
  # dropped. Two separate defects, and this block pins both:
  #   (1) STATE: the arm must be chosen by MEASUREMENT (did THIS chain dispatch
  #       the swap, and does deployed.sha carry THIS sha?), not by the signal.
  #   (2) PROSE: a chain cannot observe who sent its signal, so it may not name
  #       one. The old row asserted an attribution it had not measured.
  #
  # TWO HARNESSES, deliberately. The arms below drive the REAL handler text,
  # extracted from $SELF, with journal()/manifest_stamp() stubbed to RECORD
  # their argv — deterministic, and it can set the two facts independently.
  # Then `324-real-signal-*` runs an ACTUAL chain and kills it with SIGTERM in
  # the window, because a probe that never sends a signal cannot prove the trap
  # wiring still delivers one. Same pairing as the re-arm arms (text) beside the
  # #79 legs (real kill).
  sed -n '/^_chain_exit_handler()/,/^}/p' "$SELF" > "$T/ceh.sh"
  if [ ! -s "$T/ceh.sh" ]; then
    bad "324-handler-extract: _chain_exit_handler not found in \$SELF"
  else
    cat > "$T/ceh-probe.sh" <<'PROBE'
#!/usr/bin/env bash
# $1=handler text $2=SWAP_DISPATCHED $3=CHAIN_SIGNALLED $4=rc $5=state dir $6=sha
set -u
. "$1"
# The two writers the handler calls, stubbed to RECORD. The leg asserts on the
# ARGUMENTS the real handler passes, which no later rewording of its prose can
# silently satisfy.
journal()         { printf 'JOURNAL|%s|%s\n' "${2:-}" "$1"; }
manifest_stamp()  { printf 'MANIFEST|%s|%s|%s|%s\n' "$1" "$2" "${4:-}" "${5:-}"
                    printf 'WHAT|%s\n' "${3:-}"; }
# Everything else the trap touches by `command -v`, so the guards no-op.
# `release_ship_lock` is deliberately NOT stubbed: the landing-lock family
# is deleted from oc-ship, and the lock-family guard asserts it stays that
# way -- a stub here would both be dead weight and name a function the
# tool no longer has.
journal_summary() { :; }
_chain_rearm_supervise() { :; }; _chain_wake_arming_lane() { :; }
chain_refusal_class() { printf ''; }; chain_cancel_class() { printf ''; }
oc_log_finish() { :; }; oc_log_extra() { :; }
CHAIN="CHAIN-324-probe"; JOURNAL_FAILS=0; CHAIN_DIE_MSG=""
CHAIN_SIGNALLED="$3"; CHAIN_SIGNAL_NAME="TERM"; CHAIN_TERMINAL=0
SWAP_DISPATCHED="$2"; SWAPPED=0
SHA="$6"; BRANCH="feat"; STATE_DIR="$5"
( exit "$4" )          # the handler reads $? on entry — that IS its rc argument
_chain_exit_handler
printf 'TERMINAL|%s\n' "${CHAIN_TERMINAL:-0}"
# factory #370: the WAKE-VISIBLE receipt the arm left behind. Read with an
# `unset` default and NEVER pre-declared in this probe, so an arm proves the
# TRAP assigned it rather than the harness having supplied it.
printf 'LANDED|%s\n' "${SWAPPED_LANDED:-unset}"
PROBE
    _324sha="0123456789abcdef0123456789abcdef01234567"
    _324other="fedcba9876543210fedcba9876543210fedcba98"
    # _ceh <arm> <dispatched> <signalled> <rc> <marker sha|"">
    _ceh() {
      local arm="$1" sd="$T/324-$1"
      rm -rf "$sd"; mkdir -p "$sd"
      [ -n "${5:-}" ] && printf '%s\n' "$5" > "$sd/deployed.sha"
      bash "$T/ceh-probe.sh" "$T/ceh.sh" "$2" "$3" "$4" "$sd" "$_324sha" \
        > "$T/324-$arm.out" 2>"$T/324-$arm.err"
      _ceh_rc=$?
    }
    _mstate() { sed -n 's/^MANIFEST|\([A-Z_]*\)|.*/\1/p' "$T/324-$1.out" | tr '\n' ' '; }
    _mwhat()  { sed -n 's/^WHAT|//p' "$T/324-$1.out"; }
    _mby()    { sed -n 's/^MANIFEST|[A-Z_]*|[^|]*|[^|]*|//p' "$T/324-$1.out"; }
    _jstate() { sed -n 's/^JOURNAL|\([A-Z_]*\)|.*/\1/p' "$T/324-$1.out" | tr '\n' ' '; }
    _jwhat()  { sed -n 's/^JOURNAL|[A-Z_]*|//p' "$T/324-$1.out"; }
    _nterm()  { sed -n 's/^TERMINAL|//p' "$T/324-$1.out"; }
    _nland()  { sed -n 's/^LANDED|//p' "$T/324-$1.out"; }

    # ---- A. THE FIX: dispatched + marker carries THIS sha -> DEPLOYED ------
    # This is the exact shape of both measured incidents. The row must say the
    # ship LANDED, must still NAME the signal (the signal is real and the
    # supervisor needs it), and must leave the chain with ONE terminal row.
    _ceh swapped-then-signalled 1 1 143 "$_324sha"
    check_rc "324-swapped-then-signalled-probe-rc" "$_ceh_rc" 0
    [ "$(_mstate swapped-then-signalled)" = "DEPLOYED " ] \
      && ok "324-swapped-then-signalled-stamps-DEPLOYED" \
      || bad "324-swapped-then-signalled-stamps-DEPLOYED (got '$(_mstate swapped-then-signalled)')"
    [ "$(_nterm swapped-then-signalled)" = "1" ] \
      && ok "324-swapped-then-signalled-one-terminal-row" \
      || bad "324-swapped-then-signalled-one-terminal-row (CHAIN_TERMINAL=$(_nterm swapped-then-signalled))"
    grep -q 'SWAPPED-THEN-SIGNALLED' "$T/324-swapped-then-signalled.out" \
      && ok "324-swapped-then-signalled-journal-names-the-shape" \
      || bad "324-swapped-then-signalled-journal-names-the-shape (got: $(_jwhat swapped-then-signalled | cut -c1-120))"
    [ "$(_jstate swapped-then-signalled)" = "DEPLOYED " ] \
      && ok "324-swapped-then-signalled-journal-state-DEPLOYED" \
      || bad "324-swapped-then-signalled-journal-state-DEPLOYED (got '$(_jstate swapped-then-signalled)')"
    # the signal is PRESERVED, not swallowed: a supervisor refusing to re-arm a
    # signalled chain still needs to see it.
    grep -q 'signal=TERM' "$T/324-swapped-then-signalled.out" \
      && ok "324-swapped-then-signalled-preserves-signal" \
      || bad "324-swapped-then-signalled-preserves-signal"
    grep -q "$_324sha" "$T/324-swapped-then-signalled.out" \
      && ok "324-swapped-then-signalled-names-sha" \
      || bad "324-swapped-then-signalled-names-sha"
    # factory #370: the row above is the DURABLE surface; the wake is the one a
    # lane ACTS on. This arm must leave the wake-visible receipt SET, or the
    # wake falls through to SWAP_DISPATCHED and reports a "POST-SWAP failure"
    # over a row that says DEPLOYED -- the two-surfaces-one-event defect #370
    # filed. The assertion is on the VARIABLE, not on any prose, so a reworded
    # journal row cannot satisfy it.
    [ "$(_nland swapped-then-signalled)" = "1" ] \
      && ok "324-swapped-then-signalled-sets-the-wake-receipt" \
      || bad "324-swapped-then-signalled-sets-the-wake-receipt (SWAPPED_LANDED='$(_nland swapped-then-signalled)'; the wake would fall through to the POST-SWAP-failure text over a DEPLOYED row)"

    # ---- B. NEGATIVE CONTROL 1: dispatched, marker carries ANOTHER sha -----
    # The swap this chain asked for did NOT land (someone else's did). ABANDONED
    # is the right answer here and the marker must not be read as a receipt.
    _ceh dispatched-other-sha 1 1 143 "$_324other"
    [ "$(_mstate dispatched-other-sha)" = "ABANDONED " ] \
      && ok "324-dispatched-marker-other-sha-ABANDONED" \
      || bad "324-dispatched-marker-other-sha-ABANDONED (got '$(_mstate dispatched-other-sha)')"
    grep -q "$_324other" "$T/324-dispatched-other-sha.out" \
      && ok "324-abandoned-row-reports-the-marker-it-read" \
      || bad "324-abandoned-row-reports-the-marker-it-read"

    # ---- C. NEGATIVE CONTROL 2: NOT dispatched, marker carries THIS sha ----
    # The #137/#138 trap, one layer down: deployed.sha is a GLOBAL host marker,
    # so it equals $SHA for any chain handed a sha an EARLIER chain deployed —
    # including one killed in pre-flight that swapped nothing. Without the
    # SWAP_DISPATCHED half of the predicate this arm reads DEPLOYED and the
    # chain claims credit for someone else's deploy.
    _ceh not-dispatched-marker-sha 0 1 143 "$_324sha"
    [ "$(_mstate not-dispatched-marker-sha)" = "ABANDONED " ] \
      && ok "324-not-dispatched-marker-sha-ABANDONED" \
      || bad "324-not-dispatched-marker-sha-ABANDONED (got '$(_mstate not-dispatched-marker-sha)'): an earlier chain's deploy was claimed as this run's"

    # ---- D. NEGATIVE CONTROL 3: no marker at all --------------------------
    # A pre-flight kill leaves no marker. The read must not error under `set -u`
    # (an unguarded read in an EXIT trap REPLACES the chain's rc — measured 3 ->
    # 1) and the answer is still ABANDONED.
    _ceh no-marker 1 1 143 ""
    [ "$(_mstate no-marker)" = "ABANDONED " ] \
      && ok "324-no-marker-ABANDONED" \
      || bad "324-no-marker-ABANDONED (got '$(_mstate no-marker)')"
    [ ! -s "$T/324-no-marker.err" ] \
      && ok "324-no-marker-no-error" \
      || bad "324-no-marker-no-error (stderr: $(tr '\n' ' ' < "$T/324-no-marker.err" | cut -c1-200))"

    # ---- D2. #370 MUST-NOT: NO ABANDONED arm may claim a landing ----------
    # The receipt added in #370 is the wake's licence to say "the host is
    # ALREADY swapped". An arm that stamps ABANDONED is a chain that measured
    # NO landing, so it must leave the receipt UNSET -- otherwise the wake
    # would tell the lane "do NOT re-run the swap" over a row that says the
    # ship was never measured to have landed. Asserted over every ABANDONED
    # arm, because the assignment can be misplaced onto any one of them.
    _landed_claim=""
    for _a in dispatched-other-sha not-dispatched-marker-sha no-marker; do
      [ "$(_nland "$_a")" = "1" ] && _landed_claim="$_a"
    done
    [ -z "$_landed_claim" ] \
      && ok "324-abandoned-arms-set-no-wake-receipt" \
      || bad "324-abandoned-arms-set-no-wake-receipt (arm '$_landed_claim' set SWAPPED_LANDED=1 while stamping ABANDONED: the wake would claim a landing this arm did not measure)"

    # ---- E. THE PROSE MAY NOT NAME A SENDER IT CANNOT SEE -----------------
    # The old row said "the author closed it" and stamped `--by "oc-ship
    # (author close)"`. A chain cannot observe who sent its signal: an owner
    # reaping a stuck chain, a supervisor's timeout and a lane closing its own
    # work are indistinguishable from inside the trap. Asserted as a MUST-NOT
    # over every ABANDONED arm above, because the sentence can reappear on any
    # one of them.
    _author_claim=""
    for _a in dispatched-other-sha not-dispatched-marker-sha no-marker; do
      case "$(_mwhat "$_a")$(_mby "$_a")" in
        *"the author"*|*"author close"*) _author_claim="$_a" ;;
      esac
    done
    [ -z "$_author_claim" ] \
      && ok "324-abandoned-prose-names-no-author" \
      || bad "324-abandoned-prose-names-no-author (arm '$_author_claim' still claims authorship: $(_mwhat "$_author_claim" | cut -c1-160))"
    # ...and the positive half: it must SAY the origin is not recorded, or a
    # reader is left to infer one from the silence.
    grep -qi 'not recorded' <<< "$(_mwhat no-marker)" \
      && ok "324-abandoned-prose-says-origin-not-recorded" \
      || bad "324-abandoned-prose-says-origin-not-recorded (got: $(_mwhat no-marker | cut -c1-200))"
    # the ABANDONED arm keeps its CANCELLED journal prose (a reader greps it).
    grep -q 'CANCELLED rc=143' "$T/324-no-marker.out" \
      && ok "324-abandoned-keeps-cancelled-journal" \
      || bad "324-abandoned-keeps-cancelled-journal (got: $(_jwhat no-marker | cut -c1-120))"

    # ---- F. THE REAL THING: an actual chain, killed by an actual SIGTERM ---
    # The probe above proves the DECISION; only a live kill proves the trap
    # wiring still delivers it. The chain is killed while its LEG5 poll loop is
    # inside `status` — i.e. AFTER the swap wrote deployed.sha and BEFORE the
    # loop could read it back and set SWAPPED=1. That window is not synthetic:
    # it is precisely where CHAIN-7d82e63b died, and the stub holds it open
    # deterministically instead of hoping for a race.
    #
    # THIS LEG USES A REAL LEDGER, UNLIKE EVERY OTHER FULL-CHAIN ARM HERE, and
    # that is the whole point: the claim under test is "a reader selecting
    # state==DEPLOYED from the manifest finds this ship", and a journal FILE
    # (OC_SHIPCHAIN_LEDGER) records shipchain prose only — manifest_stamp is
    # SILENT under it by design (oc-ship:2131). So the leg has to pay the real
    # ledger's preconditions, and each one is a fixture obligation, not a
    # weakening: a valid first row (oc-ledger refuses a zero-byte record), and
    # an ENROLLED lane (LEG3's UNSIGNED guard, rc 3, refuses a commit whose
    # Session-Id is not on the roster). Both are seeded below.
    cat > "$T/fake-deploy-swapwin" <<'SWAPWIN'
#!/usr/bin/env bash
case "$1" in
  ship) s=""; shift; while [ $# -gt 0 ]; do case "$1" in --sha) s="$2"; shift 2 ;; *) shift ;; esac; done
        d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
        printf '%s\n' "$s" > "$d/pending.sha" 2>/dev/null || true
        rm -f "$d/deployed.sha" "$d/polls" 2>/dev/null || true
        echo "SHIP-WAIT: run 4242 GREEN (sha=$s) within --wait 5s — swap chain ready: poll --execute (fake)"; exit 0 ;;
  poll)
    # The swap "completes": the marker now carries the sha, exactly as a real
    # Phase B unit leaves it. The chain has NOT yet observed this.
    d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
    "$(dirname "$0")/write-marker" "$d" || true
    echo "HANDOFF: Phase B transient unit owns the swap (fake) — poll exits pre-bounce by design"
    exit 0 ;;
  status)
    # ...and here the chain sits, mid-loop, for long enough to be killed in the
    # window. Real oc-status makes a gh API round trip here; 5 s is conservative.
    sleep 5
    d="${OC_DEPLOY_STATE_DIR:-/tmp}"
    # #404: the swap this stub models has COMPLETED (write-marker ran in poll),
    # so the faithful answer is verified:true — LEG5 confirms only on true.
    printf '{\n  "deployed": {\n    "sha": "%s",\n    "verified": true\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
  *) exec "$(dirname "$0")/fake-deploy" "$@" ;;
esac
SWAPWIN
    chmod +x "$T/fake-deploy-swapwin"
    cat > "$T/swapwin-driver.sh" <<'SWDRIVER'
#!/usr/bin/env bash
# $1=T $2=SELF $3=SHA $4=THE LEDGER TOOL (an absolute path to oc-ledger)
# $5=WAKE STUB BINARY $6=WAKELOG $7=the lane uuid the wake must target
T="$1"; SELF="$2"; SHA="$3"; LEDGER_TOOL="$4"
WAKE_BIN="$5"; WAKE_LOG="$6"; LANE_UUID="$7"
SD="$T/state-swapwin"
rm -rf "$SD"; mkdir -p "$SD"
# A VALID first row: oc-ledger REFUSES a zero-byte or unparseable record
# (rc 3 "ledger missing or unparseable"), and every journal() in this chain
# goes through the real tool — this leg reads the REAL manifest back, so the
# ledger has to be real. Seeding it is the fixture.
printf '{"n":1,"t":"2026-12-05T00:00:00Z","by":"seed","kind":"note","what":"seed"}\n' > "$SD/events.jsonl"
# LEG3's UNSIGNED pre-flight refuses a commit whose Session-Id trailer is not
# on the roster, BEFORE the merge (so nothing lands ungated). Real-ledger mode
# enforces it; enroll the fixture lane the way an operator would.
# NOT `|| true`: a silent enroll failure makes LEG3 die UNSIGNED (rc 3) and the
# leg then reports "the signal did not work" for a reason that has nothing to do
# with signals. Measured on the first run of this leg — the path was wrong by
# one segment and the swallow turned it into seven misleading failures. The
# driver REPORTS the roster state; the assertions below read it.
OC_LEDGER="$SD/events.jsonl" "$LEDGER_TOOL" enroll \
  aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee editor >/dev/null 2>&1
echo "enrolled=$?"
grep -q 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' "$SD/workers.json" 2>/dev/null \
  && echo "roster=ok" || echo "roster=missing"
env -u OC_LEDGER -u OC_SHIPCHAIN_LEDGER \
  OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" \
  OC_DEPLOY_BIN="$T/fake-deploy-swapwin" OC_ISSUELOG_BIN="$T/fake-issuelog" \
  OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$T/tools-swapwin.log" \
  OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
  OC_DEPLOY_STATE_DIR="$SD" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
  OPENCRABS_SESSION_ID="$LANE_UUID" \
  OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$WAKE_BIN" WAKELOG="$WAKE_LOG" \
  bash "$SELF" --sha "$SHA" --branch swapwin-fixture --wait 5 >"$T/swapwin.out" 2>&1 &
pid=$!
# Wait for the WINDOW ITSELF, not for a guess: deployed.sha appearing means the
# swap completed while the chain is still in its poll loop.
i=0
while [ "$i" -lt 3000 ]; do [ -s "$SD/deployed.sha" ] && break; i=$((i+1)); sleep 0.02; done
kill -TERM "$pid" 2>/dev/null
wait "$pid" 2>/dev/null
echo "rc=$?"
SWDRIVER
    chmod +x "$T/swapwin-driver.sh"
    # A FRESH BRANCH CUT AT THE POINT OF USE (the suite's own recipe, see the
    # detach fixture above): earlier tests force-push onto origin/main, so the
    # long-lived $FSHA is no longer a descendant of it and LEG3 would die rc 5
    # NON-FF before LEG5 — which is exactly how this leg first failed (rc 5, no
    # marker, nothing to read). $FSHA is NOT usable here.
    git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
    git -C "$T/clone" checkout -qb swapwin-fixture
    echo w > "$T/clone/w.txt"
    git -C "$T/clone" add -A
    git -C "$T/clone" commit -qm swapwin --trailer "Session-Id: $FIXTURE_SESSION"
    WINSHA="$(git -C "$T/clone" rev-parse HEAD)"
    git -C "$T/clone" push -q -f origin swapwin-fixture
    git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
    rm -f "$T/wake-swapwin.log"
    _swall="$(bash "$T/swapwin-driver.sh" "$T" "$SELF" "$WINSHA" "$TOOLS_DIR/state/oc-ledger" \
                "$T/bin/opencrabs" "$T/wake-swapwin.log" "$LEG_UUID" 2>/dev/null)"
    _swline="$(printf '%s\n' "$_swall" | tail -1)"
    # THE FIXTURE'S OWN PRECONDITION, asserted before anything is concluded from
    # the chain's rc. Without this a broken roster reads as a broken signal.
    grep -q '^roster=ok' <<< "$_swall" \
      && ok "324-real-signal-fixture-lane-enrolled" \
      || bad "324-real-signal-fixture-lane-enrolled (enroll: $(printf '%s' "$_swall" | grep '^enrolled=' | tail -1); the chain will die UNSIGNED rc 3 before LEG5)"
    check_rc "324-real-signal-exit-code" "${_swline#rc=}" 143
    # POSITIVE CONTROL ON THE FIXTURE ITSELF: the chain must have REACHED LEG5.
    # Without this the leg could pass on a chain killed in pre-flight — and rc
    # 143 alone cannot tell those apart (the first run of this leg died rc 5 at
    # LEG3 and would have read as "the signal worked" under a looser assertion).
    # ...and read it from the LEDGER, not from stdout. With OC_TOOLS_NOLOG=0 the
    # chain journals through `oc-ledger stamp shipchain` (oc-ship journal(): the
    # else-branch), which writes the ROW and nothing to stderr — so this line is
    # absent from swapwin.out BY DESIGN and grepping it there asserts a stream
    # the tool does not produce. Measured on the run that left this leg red while
    # the marker, the DEPLOYED row and the signal were all correct: the swap had
    # plainly happened, only the assertion was reading the wrong artifact.
    grep -q 'LEG5 swap poll start' "$T/state-swapwin/events.jsonl" 2>/dev/null \
      && ok "324-real-signal-reached-LEG5" \
      || bad "324-real-signal-reached-LEG5 (chain never dispatched a swap; shipchain rows: $(grep -o '"what":"[^"]*"' "$T/state-swapwin/events.jsonl" 2>/dev/null | tail -3 | tr '\n' ' ' | cut -c1-260))"
    # The marker IS this sha — i.e. the kill really landed in the window.
    [ "$(cat "$T/state-swapwin/deployed.sha" 2>/dev/null)" = "$WINSHA" ] \
      && ok "324-real-signal-killed-in-the-window" \
      || bad "324-real-signal-killed-in-the-window (deployed.sha=$(cat "$T/state-swapwin/deployed.sha" 2>/dev/null || echo '<absent>'))"
    # THE MEASUREMENT THAT MATTERS: the manifest must read DEPLOYED for this
    # tip. This is the exact assertion the two measured incidents failed — both
    # shipped a real binary and both read CANCELLED/ABANDONED.
    _swev="$(OC_LEDGER="$T/state-swapwin/events.jsonl" "$TOOLS_DIR/state/oc-ledger" \
               events --kind manifest --json 2>/dev/null || echo '[]')"
    _swdep="$(printf '%s' "$_swev" | jq -r --arg s "$WINSHA" \
      '[.[] | select(.state=="DEPLOYED" and .tip==$s)] | length' 2>/dev/null || echo 0)"
    [ "${_swdep:-0}" = "1" ] \
      && ok "324-real-signal-manifest-reads-DEPLOYED" \
      || bad "324-real-signal-manifest-reads-DEPLOYED (got ${_swdep:-none} DEPLOYED rows for $WINSHA; manifest: $(printf '%s' "$_swev" | jq -c '[.[]|{state,tip}]' 2>/dev/null | cut -c1-240))"
    _swaband="$(printf '%s' "$_swev" | jq -r --arg s "$WINSHA" \
      '[.[] | select(.state=="ABANDONED" and .tip==$s)] | length' 2>/dev/null || echo 0)"
    [ "${_swaband:-1}" = "0" ] \
      && ok "324-real-signal-manifest-not-ABANDONED" \
      || bad "324-real-signal-manifest-not-ABANDONED (got ${_swaband:-?} ABANDONED rows — the record contradicts a host that IS swapped)"
    # ONE terminal row, not two: the DEPLOYED arm sets CHAIN_TERMINAL=1 exactly
    # as the success path does, so a reader keying on the NEWEST row and a reader
    # counting endings agree.
    _swterm="$(printf '%s' "$_swev" | jq -r --arg s "$WINSHA" \
      '[.[] | select(.tip==$s and (.state=="DEPLOYED" or .state=="ABANDONED" or .state=="CANCELLED" or .state=="FAILED" or (.state|startswith("FAILED_"))))] | length' 2>/dev/null || echo 0)"
    [ "${_swterm:-0}" = "1" ] \
      && ok "324-real-signal-exactly-one-terminal-row" \
      || bad "324-real-signal-exactly-one-terminal-row (got ${_swterm:-none})"
    printf '%s' "$_swev" | jq -e --arg s "$WINSHA" \
      '[.[] | select(.state=="DEPLOYED" and .tip==$s)][0] | (.by | test("oc-ship"))' >/dev/null 2>&1 \
      && ok "324-real-signal-DEPLOYED-row-names-oc-ship" \
      || bad "324-real-signal-DEPLOYED-row-names-oc-ship (row: $(printf '%s' "$_swev" | jq -c --arg s "$WINSHA" '[.[]|select(.state=="DEPLOYED" and .tip==$s)][0]' 2>/dev/null | cut -c1-240))"
    # ...and the row must carry the signal, so a supervisor refusing to re-arm a
    # signalled chain still sees it: DEPLOYED must not mean "the signal vanished".
    printf '%s' "$_swev" | jq -e --arg s "$WINSHA" \
      '[.[] | select(.state=="DEPLOYED" and .tip==$s)][0] | (.what | test("TERM"))' >/dev/null 2>&1 \
      && ok "324-real-signal-DEPLOYED-row-preserves-signal" \
      || bad "324-real-signal-DEPLOYED-row-preserves-signal"
    # ---- factory #370: THE WAKE THIS REAL KILL DELIVERED -------------------
    # Everything above asserts the DURABLE row. #370 is about the OTHER surface:
    # the wake the arming lane actually received. On the measured incident the
    # row said "SWAPPED-THEN-SIGNALLED … DEPLOYED" and the wake said
    # "SWAP_DISPATCHED=1 … POST-SWAP failure" -- two verdicts, one event, and
    # the wake is the one a lane acts on.
    #
    # This is the leg the issue body demanded and no probe can substitute for:
    # the signal arm is reachable ONLY through a real SIGTERM, so the wake is
    # read from a real kill-after-swap chain. The stub binary records the
    # delivered text; the chain is the production one.
    _swwake="$(cat "$T/wake-swapwin.log" 2>/dev/null)"
    # POSITIVE CONTROL: the wake FIRED at all. Without it every MUST-NOT below
    # would pass on an empty log -- the vacuity this suite keeps paying for.
    [ -s "$T/wake-swapwin.log" ] \
      && ok "370-real-signal-wake-fired" \
      || bad "370-real-signal-wake-fired (no wake recorded; the kill may have landed outside the window or the wake guard suppressed it)"
    case "$_swwake" in *"AFTER this chain stopped"*)
        ok "370-real-signal-wake-says-the-swap-landed-after-the-stop" ;;
      *) bad "370-real-signal-wake-says-the-swap-landed-after-the-stop: [$_swwake]" ;; esac
    case "$_swwake" in *"ALREADY swapped"*)
        ok "370-real-signal-wake-says-the-host-is-already-swapped" ;;
      *) bad "370-real-signal-wake-says-the-host-is-already-swapped: [$_swwake]" ;; esac
    # THE DEFECT, verbatim: this is the exact string the incident delivered over
    # a DEPLOYED row. A fix that only fixed the row leaves this leg red.
    case "$_swwake" in *"POST-SWAP failure"*)
        bad "370-real-signal-wake-must-not-call-it-a-post-swap-failure: [$_swwake]" ;;
      *) ok "370-real-signal-wake-must-not-call-it-a-post-swap-failure" ;; esac
    # ...and it may not claim the poll confirmed it: the chain was killed in the
    # window BEFORE the loop could read the marker back.
    case "$_swwake" in *"LEG5 poll confirmed"*)
        bad "370-real-signal-wake-must-not-claim-a-poll-confirmation: [$_swwake]" ;;
      *) ok "370-real-signal-wake-must-not-claim-a-poll-confirmation" ;; esac
    case "$_swwake" in *"did NOT poll-confirm it"*)
        ok "370-real-signal-wake-states-the-poll-did-not-confirm" ;;
      *) bad "370-real-signal-wake-states-the-poll-did-not-confirm: [$_swwake]" ;; esac
    git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  fi


  # ======================================================================
  # factory #359 — A NON-ZERO EXIT IS NOT YET AN OUTCOME.
  #
  # The EXIT trap's non-signal arm stamped FAILED on ONE fact — "rc is non-zero"
  # — without re-reading the marker the chain had itself dispatched. Measured:
  # CHAIN-90d08db1-20261209T182305Z recorded FAIL rc=6 at 18:24:45Z for a sha
  # whose swap-result row read DEPLOYED and whose deployed.sha carried
  # 90d08db1… at 18:28:43Z. The record contradicted the host.
  #
  # These arms drive the REAL handler text (extracted from $SELF, exactly as the
  # #324 block above does) with journal()/manifest_stamp() stubbed to RECORD
  # their argv, so the assertions are on the DECISION the handler makes, not on a
  # re-implementation of it. The in-flight question is answered by the PRODUCTION
  # leg5_swap_inflight — also extracted from $SELF, driven through its hermetic
  # shim OC_SWAP_INFLIGHT_LISTER (the idiom oc-status and oc-ship-watch share) —
  # so the discriminator under test is the tool's, never the fixture's.
  # ======================================================================
  sed -n '/^leg5_swap_inflight()/,/^}/p' "$SELF" > "$T/l5-inflight.sh"
  if [ ! -s "$T/ceh.sh" ] || [ ! -s "$T/l5-inflight.sh" ]; then
    bad "359-fixture-extract: the handler or leg5_swap_inflight is missing from \$SELF (ceh=$(wc -c <"$T/ceh.sh" 2>/dev/null || echo 0)B l5=$(wc -c <"$T/l5-inflight.sh" 2>/dev/null || echo 0)B)"
  else
    cat > "$T/ceh359-probe.sh" <<'PROBE359'
#!/usr/bin/env bash
# $1=handler text $2=leg5_swap_inflight text $3=SWAP_DISPATCHED $4=rc
# $5=state dir $6=sha $7=OC_SWAP_INFLIGHT_LISTER (empty = unset)
set -u
. "$1"
. "$2"
# The two writers the handler calls, stubbed to RECORD. The arms assert on the
# ARGUMENTS the real handler passes, which no later rewording can satisfy.
journal()        { printf 'JOURNAL|%s|%s\n' "${2:-}" "$1"; }
manifest_stamp() { printf 'MANIFEST|%s|%s|%s|%s\n' "$1" "$2" "${4:-}" "${5:-}"
                   printf 'WHAT|%s\n' "${3:-}"; }
# Everything else the trap reaches by `command -v`, so its guards no-op.
# `release_ship_lock` is not stubbed -- it no longer exists (see the
# lock-family guard).
journal_summary() { :; }
_chain_rearm_supervise() { :; }; _chain_wake_arming_lane() { :; }
chain_refusal_class() { printf ''; }; chain_cancel_class() { printf ''; }
oc_log_finish() { :; }; oc_log_extra() { :; }
CHAIN="CHAIN-359-probe"; JOURNAL_FAILS=0; CHAIN_DIE_MSG=""
# NOT a signal: the non-signal arm is the one under test here.
CHAIN_SIGNALLED=0; CHAIN_SIGNAL_NAME=""; CHAIN_TERMINAL=0
SWAP_DISPATCHED="$3"; SWAPPED=0
SHA="$6"; BRANCH="feat"; STATE_DIR="$5"
OC_SWAP_INFLIGHT_LISTER="$7"
( exit "$4" )          # the handler reads $? on entry — that IS its rc argument
_chain_exit_handler
printf 'TERMINAL|%s\n' "${CHAIN_TERMINAL:-0}"
# factory #370: same receipt read-out as the #324 probe, for the SAME reason --
# this is the NON-SIGNAL measured arm (#359), the second surface of one event.
printf 'LANDED|%s\n' "${SWAPPED_LANDED:-unset}"
PROBE359
    _359sha="0123456789abcdef0123456789abcdef01234567"
    _359other="fedcba9876543210fedcba9876543210fedcba98"
    _359s8="$(printf '%s' "$_359sha" | cut -c1-8)"
    # _c359 <arm> <dispatched> <rc> <marker sha|""> <lister body|"">
    _c359() {
      local arm="$1" sd="$T/359-$1" lister=""
      rm -rf "$sd"; mkdir -p "$sd"
      [ -n "${4:-}" ] && printf '%s\n' "$4" > "$sd/deployed.sha"
      if [ -n "${5:-}" ]; then
        printf '%s\n' "$5" > "$T/359-lister-$arm"; chmod +x "$T/359-lister-$arm"
        lister="$T/359-lister-$arm"
      fi
      bash "$T/ceh359-probe.sh" "$T/ceh.sh" "$T/l5-inflight.sh" "$2" "$3" "$sd" \
        "$_359sha" "$lister" > "$T/359-$arm.out" 2>"$T/359-$arm.err"
      _c359_rc=$?
    }
    _359mstate() { sed -n 's/^MANIFEST|\([A-Z_]*\)|.*/\1/p' "$T/359-$1.out" | tr '\n' ' '; }
    _359mwhat()  { sed -n 's/^WHAT|//p' "$T/359-$1.out"; }
    _359jstate() { sed -n 's/^JOURNAL|\([A-Z_]*\)|.*/\1/p' "$T/359-$1.out" | tr '\n' ' '; }
    _359jwhat()  { sed -n 's/^JOURNAL|[A-Z_]*|//p' "$T/359-$1.out"; }
    _359term()   { sed -n 's/^TERMINAL|//p' "$T/359-$1.out"; }
    _359land()   { sed -n 's/^LANDED|//p' "$T/359-$1.out"; }

    # ---- A. THE FIX: dispatched + marker carries THIS sha + non-zero rc -----
    # The exact shape of the measured incident. The state must be the MEASURED
    # one (DEPLOYED), the row must still carry the non-zero rc (a reader needs
    # to know the chain exited badly), and the chain keeps ONE terminal row.
    _c359 swapped-then-failed 1 6 "$_359sha" ""
    check_rc "359-swapped-then-failed-probe-rc" "$_c359_rc" 0
    [ "$(_359mstate swapped-then-failed)" = "DEPLOYED " ] \
      && ok "359-swapped-then-failed-stamps-DEPLOYED" \
      || bad "359-swapped-then-failed-stamps-DEPLOYED (got '$(_359mstate swapped-then-failed)')"
    [ "$(_359jstate swapped-then-failed)" = "DEPLOYED " ] \
      && ok "359-swapped-then-failed-journal-state-DEPLOYED" \
      || bad "359-swapped-then-failed-journal-state-DEPLOYED (got '$(_359jstate swapped-then-failed)')"
    grep -q 'SWAPPED-THEN-FAILED' "$T/359-swapped-then-failed.out" \
      && ok "359-swapped-then-failed-journal-names-the-shape" \
      || bad "359-swapped-then-failed-journal-names-the-shape (got: $(_359jwhat swapped-then-failed | cut -c1-140))"
    grep -q 'rc=6' "$T/359-swapped-then-failed.out" \
      && ok "359-swapped-then-failed-preserves-the-rc" \
      || bad "359-swapped-then-failed-preserves-the-rc (the non-zero rc must survive in the row)"
    [ "$(_359term swapped-then-failed)" = "1" ] \
      && ok "359-swapped-then-failed-one-terminal-row" \
      || bad "359-swapped-then-failed-one-terminal-row (CHAIN_TERMINAL=$(_359term swapped-then-failed))"
    # factory #370: #359's arm is the NON-SIGNAL surface of the SAME event, and
    # it had the identical gap -- DEPLOYED in the ledger, no wake-visible
    # discriminator, so the wake reported a "POST-SWAP failure". A fix covering
    # only the signal arm would leave this one half-blind, which is precisely
    # the asymmetry #370 is about.
    [ "$(_359land swapped-then-failed)" = "1" ] \
      && ok "359-swapped-then-failed-sets-the-wake-receipt" \
      || bad "359-swapped-then-failed-sets-the-wake-receipt (SWAPPED_LANDED='$(_359land swapped-then-failed)'; the wake would fall through to the POST-SWAP-failure text over a DEPLOYED row)"

    # ---- B. UNFINISHED: marker does NOT carry the sha, a swap for it RUNS ---
    # Neither a failure nor an absence: the honest state is "no outcome yet".
    # The unit must be NAMED, in the prose and in the row, so a reader re-reads
    # the host instead of re-running the chain (a re-run would double-swap).
    _c359 in-flight 1 6 "$_359other" "echo oc-swap-${_359s8}-abcdef.service"
    [ "$(_359mstate in-flight)" = "ABANDONED " ] \
      && ok "359-in-flight-stamps-ABANDONED" \
      || bad "359-in-flight-stamps-ABANDONED (got '$(_359mstate in-flight)')"
    case "$(_359mwhat in-flight)" in
      *"oc-swap-${_359s8}-abcdef.service"*) ok "359-in-flight-prose-names-the-unit" ;;
      *) bad "359-in-flight-prose-names-the-unit (got: $(_359mwhat in-flight | cut -c1-200))" ;;
    esac
    grep -q "oc-swap-${_359s8}-abcdef.service" "$T/359-in-flight.out" \
      && ok "359-in-flight-row-names-the-unit" \
      || bad "359-in-flight-row-names-the-unit (got: $(_359jwhat in-flight | cut -c1-160))"
    case "$(_359mwhat in-flight)" in
      *"nothing REFUSED"*) ok "359-in-flight-says-nothing-refused" ;;
      *) bad "359-in-flight-says-nothing-refused (got: $(_359mwhat in-flight | cut -c1-200))" ;;
    esac
    [ "$(_359term in-flight)" = "1" ] \
      && ok "359-in-flight-one-terminal-row" \
      || bad "359-in-flight-one-terminal-row (CHAIN_TERMINAL=$(_359term in-flight))"
    # ...and the marker it DID read is reported, so the row is not silent about
    # the measurement that failed to match.
    grep -q "$_359other" "$T/359-in-flight.out" \
      && ok "359-in-flight-reports-the-marker-it-read" \
      || bad "359-in-flight-reports-the-marker-it-read"

    # ---- C. THE OLD BEHAVIOUR MUST SURVIVE: nothing in flight, no marker ----
    # A genuinely-refused chain still gets the plain FAILED stamp. Without this
    # arm a fix that stamped DEPLOYED/ABANDONED unconditionally would pass A+B.
    #
    # NOTE ON WHAT "UNCHANGED" MEANS HERE: the old arm wrote a JOURNAL row and
    # NO manifest row at all, and this arm keeps that exactly. So the assertion
    # is not "the manifest says FAILED" (it was never written) but the stronger
    # pair: the journal says FAILED, and NO manifest terminal was minted — in
    # particular no DEPLOYED/ABANDONED one, which is the contradiction under fix.
    _c359 nothing-in-flight 1 6 "$_359other" "exit 0"
    [ -z "$(_359mstate nothing-in-flight)" ] \
      && ok "359-nothing-in-flight-writes-no-manifest-row" \
      || bad "359-nothing-in-flight-writes-no-manifest-row (got '$(_359mstate nothing-in-flight)'): the pre-existing FAILED arm stamps no manifest, and a DEPLOYED/ABANDONED row here would be the contradiction under fix"
    [ "$(_359jstate nothing-in-flight)" = "FAILED " ] \
      && ok "359-nothing-in-flight-journal-state-FAILED" \
      || bad "359-nothing-in-flight-journal-state-FAILED (got '$(_359jstate nothing-in-flight)')"
    case "$(_359mwhat nothing-in-flight)$(_359jwhat nothing-in-flight)" in
      *"IN FLIGHT"*|*"SWAPPED-THEN"*) bad "359-nothing-in-flight-is-not-unfinished: nothing was running yet the row read as live" ;;
      *) ok "359-nothing-in-flight-is-not-unfinished" ;;
    esac
    [ "$(_359term nothing-in-flight)" = "0" ] \
      && ok "359-nothing-in-flight-no-extra-terminal" \
      || bad "359-nothing-in-flight-no-extra-terminal (CHAIN_TERMINAL=$(_359term nothing-in-flight) must stay 0)"
    # factory #370 MUST-NOT: none of the non-DEPLOYED arms may set the wake
    # receipt. Same reasoning as the #324 D2 arm -- the receipt is the wake's
    # licence to say "ALREADY swapped, do NOT re-run", and an arm that measured
    # no landing must not hand out that licence.
    _359landed_claim=""
    for _a359l in in-flight nothing-in-flight unreadable not-dispatched; do
      [ "$(_359land "$_a359l")" = "1" ] && _359landed_claim="$_a359l"
    done
    [ -z "$_359landed_claim" ] \
      && ok "359-non-deployed-arms-set-no-wake-receipt" \
      || bad "359-non-deployed-arms-set-no-wake-receipt (arm '$_359landed_claim' set SWAPPED_LANDED=1 without stamping DEPLOYED)"

    # ---- D. UNREADABLE: the lister FAILED — neither verdict is honest ------
    # rc 2 must NOT collapse into "nothing in flight" (the false-absence bug
    # #323 fixed one layer down). The FAIL stamp stays, and the row SAYS the
    # state was unreadable so no reader infers an absence nobody observed.
    _c359 unreadable 1 6 "$_359other" "exit 3"
    [ -z "$(_359mstate unreadable)" ] \
      && ok "359-unreadable-writes-no-manifest-row" \
      || bad "359-unreadable-writes-no-manifest-row (got '$(_359mstate unreadable)')"
    [ "$(_359jstate unreadable)" = "FAILED " ] \
      && ok "359-unreadable-still-journals-FAILED" \
      || bad "359-unreadable-still-journals-FAILED (got '$(_359jstate unreadable)')"
    case "$(_359jwhat unreadable)" in
      *UNREADABLE*) ok "359-unreadable-says-so-in-the-row" ;;
      *) bad "359-unreadable-says-so-in-the-row (got: $(_359jwhat unreadable | cut -c1-200))" ;;
    esac
    case "$(_359jwhat unreadable)" in
      *"in flight"*|*"IN FLIGHT"*) bad "359-unreadable-does-not-claim-absence: an unreadable list was reported as a verdict about the swap" ;;
      *) ok "359-unreadable-does-not-claim-absence" ;;
    esac
    # THE DISCRIMINATOR: this arm differs from C only in the lister's rc, so if
    # rc 2 were collapsed into "nothing in flight" the two rows would be BYTE-
    # IDENTICAL and the prose assertion above would be the only thing standing.
    [ "$(_359jwhat unreadable)" != "$(_359jwhat nothing-in-flight)" ] \
      && ok "359-unreadable-is-distinguishable-from-absence" \
      || bad "359-unreadable-is-distinguishable-from-absence: an unreadable list produced the same row as an empty one"

    # ---- E. CONTROL: NOT dispatched + marker carries this sha ---------------
    # deployed.sha is a GLOBAL host marker, so it equals $SHA for any chain
    # handed a sha an EARLIER chain deployed. Without the SWAP_DISPATCHED half of
    # the predicate this arm reads DEPLOYED and the chain claims credit for
    # someone else's deploy — the #137/#138 trap, one layer down.
    _c359 not-dispatched 0 6 "$_359sha" "exit 0"
    [ -z "$(_359mstate not-dispatched)" ] \
      && ok "359-not-dispatched-marker-sha-is-not-DEPLOYED" \
      || bad "359-not-dispatched-marker-sha-is-not-DEPLOYED (got '$(_359mstate not-dispatched)'): an earlier chain's deploy was claimed as this run's"

    # ---- F. The trap contract: no arm may write to stderr or change rc -----
    # This block runs INSIDE an EXIT trap, where an unguarded failure REPLACES
    # the chain's own rc. A probe that errors is a probe whose verdict is noise.
    _359_noisy=""
    for _a359 in swapped-then-failed in-flight nothing-in-flight unreadable not-dispatched; do
      [ -s "$T/359-$_a359.err" ] && _359_noisy="$_359_noisy $_a359"
    done
    [ -z "$_359_noisy" ] \
      && ok "359-ladder-is-silent-on-every-arm" \
      || bad "359-ladder-is-silent-on-every-arm (stderr from:$_359_noisy)"
    # EXACTLY ONE journal row per arm: two endings in one trap run is the
    # duplicate-terminal defect the #324 arms count against.
    for _a359 in swapped-then-failed in-flight nothing-in-flight unreadable; do
      _n359="$(grep -c '^JOURNAL|' "$T/359-$_a359.out" 2>/dev/null || echo 0)"
      [ "$_n359" = "1" ] && ok "359-one-journal-row-$_a359" \
        || bad "359-one-journal-row-$_a359 (got $_n359 journal rows)"
    done
  fi

  # ---- #78: the re-arm classifier.
  #
  # The predicate under test is "did anything external happen", NOT "which leg
  # died" -- the table above chain_rearm_action() carries the reasoning. Every
  # vertex is asserted in BOTH directions, because the two failure modes are
  # opposite and both silent: an over-broad arm dispatches a fresh gate onto a
  # gated ref and CANCELS the run it was waiting for, while an over-narrow one
  # leaves a mechanical exit waking a human for nothing. A one-directional arm
  # would pass while the classifier drifted to either extreme.
  _ra() { CHAIN_DIE_MSG="${1:-}"; GATE_RUN_ID="${2:-}"; chain_rearm_action "${3:-}"; }
  _ra_ck() { # $1 = arm name, $2 = want, $3 = message, $4 = rc, $5 = gate run id
    local got; got="$(_ra "$3" "${5:-}" "$4")"
    [ "$got" = "$2" ] && ok "$1" || bad "$1: want '$2', got '$got' (msg='$3' rc=$4 run='${5:-}')"
  }
  # rc 9 = the GENERAL transient-retry class. Its explicit producer
  # (`acquire_ship_lock`) is DELETED, but the arm is NOT dead code: under
  # `set -e` an unguarded child that exits 9 reaches the exit trap as rc 9, and
  # the supervisor legs below drive this arm directly as their re-arm vehicle.
  # This pin holds the mapping, exactly as `refusal-class-transient-retry` pins
  # `chain_refusal_class`'s. The producer absence is asserted separately by
  # `dead-rc-9-has-no-producer`.
  _ra_ck "rearm-rc9-transient-retry" "transient-retry" "child returned 9" 9
  # The three prchecks codes that provably dispatch NOTHING. These are the only
  # rc-6 exits that may restart.
  _ra_ck "rearm-gate-infra-4" "gate-redispatch" "gate infra rc=4" 6
  _ra_ck "rearm-gate-infra-7" "gate-redispatch" "gate infra rc=7" 6
  _ra_ck "rearm-gate-infra-8" "gate-redispatch" "gate infra rc=8" 6
  # THE GUARD: the SAME pre-dispatch codes with a witnessed run must NOT
  # re-arm. prchecks rc 4 is also reachable from the rc=5 resume loop's own
  # "run view failed" / "jobs fetch failed" sites, where a live run exists --
  # re-dispatching there cancels the verdict. Without these three arms the code
  # class alone would look correct and the cancel hazard would be unmeasured.
  _ra_ck "norearm-gate-infra-4-witnessed-run" "" "gate infra rc=4" 6 "43652761485"
  _ra_ck "norearm-gate-infra-7-witnessed-run" "" "gate infra rc=7" 6 "43652761485"
  _ra_ck "norearm-gate-infra-8-witnessed-run" "" "gate infra rc=8" 6 "43652761485"
  # rc-6 exits where a run DID exist: restarting cancels the live verdict.
  _ra_ck "norearm-gate-infra-6-cancelled" "" "gate infra rc=6" 6
  # #92: rc 6 becomes re-armable ONLY as a RESUME of the superseder prchecks
  # named. The arm directly above is the control -- an UNNAMED rc 6 must still
  # refuse -- and these pin the named cases in both directions. `none` is what
  # prchecks prints for the TIMEOUT-cancel class, and resuming nothing is not
  # an action.
  _ra_ck6() { # $1 = arm name, $2 = want, $3 = superseder, $4 = message
    local got; GATE_SUPERSEDING="$3"
    got="$(_ra "$4" "" 6)"
    [ "$got" = "$2" ] && ok "$1" || bad "$1: want '$2', got '$got' (sup='$3')"
    GATE_SUPERSEDING=""
  }
  _ra_ck6 "rearm-rc6-resumes-named-superseder" "gate-resume:222" "222" "gate infra rc=6"
  _ra_ck6 "norearm-rc6-none-found-refuses"     ""                "none" "gate infra rc=6"
  _ra_ck6 "norearm-rc6-empty-superseder"       ""                ""     "gate infra rc=6"
  _ra_ck "norearm-gate-resume-failed" "" "gate resume failed" 6
  _ra_ck "norearm-gate-rc5-no-run-id" "" "gate rc=5 but no run id on stdout" 6
  # The swap sites: LEG3/LEG4 already touched the world.
  _ra_ck "norearm-swap-poll-failed" "" "swap poll failed rc=1" 6
  # factory #323: LEG5's deadline now has THREE message shapes (still-in-flight
  # / not-confirmed / unreadable), not the single "not confirmed after 12 polls"
  # literal this arm used to pin. That literal is GONE, so pinning it tested a
  # string the tool no longer emits. The PROPERTY that must survive is that a
  # swap-deadline exit is NEVER re-armable in any of its three shapes -- the
  # classifier only re-arms on `gate infra rc=4|7|8`, so a `swap ...` prefix is
  # already safe, and these arms ASSERT that rather than trust it. Each shape is
  # taken from the production `die` line verbatim (a shape reworded without its
  # arm would silently drop out of coverage, which is the drift this replaces).
  _ra_ck "norearm-swap-still-in-flight" "" \
    "swap STILL IN FLIGHT after 120s (OC_SHIPCHAIN_SWAP_WAIT=3300) — this is an UNFINISHED measurement, not a failed swap: unit oc-swap-08c3236e-x.service still owns sha=08c3236e" 6
  _ra_ck "norearm-swap-not-confirmed" "" \
    "swap not confirmed after 120s (OC_SHIPCHAIN_SWAP_WAIT=3300) — NOTHING is in flight for 08c3236e, so this is a FINAL answer" 6
  _ra_ck "norearm-swap-unreadable" "" \
    "swap state UNREADABLE at the 120s deadline (OC_SHIPCHAIN_SWAP_WAIT=3300) — the swap-unit list could not be read" 6
  # Class B (rc 7 / rc 8) is DROPPED by owner decision 2026-11-18: 0 of 213
  # measured re-arms. These arms pin that boundary so a later "symmetry" edit
  # cannot quietly wire them back in.
  _ra_ck "norearm-rc7-class-b" "" "carrier head unresolvable" 7
  _ra_ck "norearm-rc8-class-b" "" "gate ambiguous" 8
  # rc 5 is ONE code with eight opposite remedies -- never mechanically mapped.
  _ra_ck "norearm-rc5" "" "gate timed out in flight" 5
  # The default wake classes keep today's behaviour exactly.
  _ra_ck "norearm-rc3-frozen" "" "freeze active" 3
  _ra_ck "norearm-rc4" "" "runner killed" 4
  _ra_ck "norearm-rc0" "" "" 0
  # An rc-6 whose message names no prchecks code is NOT a dispatch failure: the
  # classifier must fall through rather than treat "infra" as sufficient.
  _ra_ck "norearm-rc6-bare-infra" "" "gate infra" 6
  _ra_ck "norearm-rc6-empty-msg" "" "" 6
  CHAIN_DIE_MSG=""

  # ---- factory #323: LEG5's THREE deadline shapes are DISTINGUISHED ----------
  #
  # The three classifier arms above prove a swap-deadline exit is never
  # re-armable. They do NOT prove the leg EMITS the right one of the three, and
  # a `case` collapsed to a single branch would keep all three of them green
  # while reporting a live swap as a failure -- the exact defect #323 is about.
  # So these arms DRIVE the real LEG5 block end-to-end (not a re-implemented
  # stub: a stub tests the stub), one arm per shape, and assert BOTH the message
  # text and the journal row that carries it. The in-flight question is answered
  # through the PRODUCTION `leg5_swap_inflight` via its own hermetic shim
  # (OC_SWAP_INFLIGHT_LISTER, the idiom oc-status and oc-ship-watch share), so
  # the discriminator under test is the tool's, not the fixture's.
  #
  # The chain is made to reach the deadline deterministically: OC_SHIPCHAIN_SWAP_WAIT=1
  # bounds the poll loop to ONE iteration (SWAP_WAITED 0 -> 10 crosses 1), and a
  # fake-deploy whose `poll` verb never writes the marker leaves the swap
  # unconfirmed. No real sleep beyond the single 10 s cadence, and no box state
  # is read (OC_DEPLOY_BIN/OC_DEPLOY_STATE_DIR are fixture-local as everywhere).
  _swap_lister() { # $1 = body; writes a stub lister at $T/swap-lister and echoes its path
    printf '%s\n' "$1" > "$T/swap-lister"; chmod +x "$T/swap-lister"; printf '%s' "$T/swap-lister"
  }
  _swap_chain() { # $1 = OC_SWAP_INFLIGHT_LISTER path ('' = unset)
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy-nomark" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SWAP_TARGET="$T/fake-swapped" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
    OC_SHIPCHAIN_SWAP_WAIT=1 OC_SWAP_INFLIGHT_LISTER="$1" \
      bash "$SELF" --sha "$_S323SHA" --branch "$_S323BR" --wait 5
  }
  # A poll that always hands off PRE-bounce and never moves the marker: the
  # swap stays unconfirmed so the leg reaches its deadline branch every time.
  cat > "$T/fake-deploy-nomark" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  poll)   echo "HANDOFF: Phase B transient unit owns the swap (fake) — poll exits pre-bounce by design"; exit 0 ;;
  # #404: this stub never moves the marker, so the leg's subject is the sha not
  # matching; verified:true keeps the response contract-faithful so the arm still
  # tests the DEADLINE branch rather than silently falling out on the flag.
  status) printf '{\n  "deployed": {\n    "sha": "%s",\n    "verified": true\n  }\n}\n' "$(cat "${OC_DEPLOY_STATE_DIR:-/tmp}/deployed.sha" 2>/dev/null)" ;;
  *)      exec "$(dirname "$0")/fake-deploy" "$@" ;;
esac
exit 9
EOF
  chmod +x "$T/fake-deploy-nomark"
  # The branch is CUT AT POINT OF USE from whatever origin/main is NOW: earlier
  # arms force-push onto origin/main (the diverge/feat legs), so a branch built
  # on the ORIGINAL main is no longer a descendant and LEG3 dies rc 5 NON-FF
  # before LEG5 is reached -- the same fixture trap the #20 and #177 blocks
  # document. Cut, push, and return the checkout to main.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb feat-swap323
  echo swap323 > "$T/clone/swap323.txt"
  git -C "$T/clone" add -A
  git -C "$T/clone" commit -qm 'swap323' --trailer "Session-Id: $FIXTURE_SESSION"
  _S323SHA="$(git -C "$T/clone" rev-parse HEAD)"
  _S323BR="feat-swap323"
  printf '%s\n' "$_S323SHA" > "$T/ship-sha"
  git -C "$T/clone" push -q origin feat-swap323
  git -C "$T/clone" checkout -q main
  _s8="$(printf '%s' "$_S323SHA" | cut -c1-8)"
  rm -f "$T/state/deployed.sha"

  # (a) STILL IN FLIGHT: a live unit for THIS sha. The unit name must be named
  #     back to the operator, and the verdict must be "unfinished", never "not
  #     confirmed" -- the whole point of the fix.
  _L="$(_swap_lister "echo oc-swap-${_s8}-abcdef.service")"
  rm -f "$T/journal.log"; rm -f "$T/state/deployed.sha"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(_swap_chain "$_L" 2>&1)" || RC=$?
  check_rc "323-still-in-flight-rc6" "$RC" 6
  case "$OUT" in *"swap STILL IN FLIGHT after"*) ok "323-still-in-flight-emits-unfinished" ;;
                 *) bad "323-still-in-flight-emits-unfinished: $OUT" ;; esac
  case "$OUT" in *"oc-swap-${_s8}-abcdef.service"*) ok "323-still-in-flight-names-unit" ;;
                 *) bad "323-still-in-flight-names-unit: the live unit was not named: $OUT" ;; esac
  case "$OUT" in *"not confirmed"*) bad "323-still-in-flight-is-not-a-failure: a live swap was called 'not confirmed'" ;;
                 *) ok "323-still-in-flight-is-not-a-failure" ;; esac
  grep -q "LEG5 swap STILL IN FLIGHT after" "$T/journal.log" && ok "323-still-in-flight-journaled" \
    || bad "323-still-in-flight-journaled"

  # (b) NOTHING IN FLIGHT: the lister returns no unit -> a FINAL answer, and the
  #     ONLY shape in which "not confirmed" is honest.
  _L="$(_swap_lister "exit 0")"   # rc 0, empty list => nothing in flight
  rm -f "$T/journal.log"; rm -f "$T/state/deployed.sha"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(_swap_chain "$_L" 2>&1)" || RC=$?
  check_rc "323-not-confirmed-rc6" "$RC" 6
  case "$OUT" in *"swap not confirmed after"*) ok "323-not-confirmed-emits-final" ;;
                 *) bad "323-not-confirmed-emits-final: $OUT" ;; esac
  case "$OUT" in *"STILL IN FLIGHT"*) bad "323-not-confirmed-mislabels-live: nothing was in flight yet it read as live" ;;
                 *) ok "323-not-confirmed-mislabels-live" ;; esac
  grep -q "LEG5 swap NOT confirmed after" "$T/journal.log" && ok "323-not-confirmed-journaled" \
    || bad "323-not-confirmed-journaled"

  # (c) UNREADABLE: the lister itself fails. That is NEITHER verdict, and
  #     collapsing it to "nothing in flight" is the false-absence bug this issue
  #     is about -- so the arm asserts the third shape by name.
  _L="$(_swap_lister "exit 3")"
  rm -f "$T/journal.log"; rm -f "$T/state/deployed.sha"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(_swap_chain "$_L" 2>&1)" || RC=$?
  check_rc "323-unreadable-rc6" "$RC" 6
  case "$OUT" in *"swap state UNREADABLE at the"*) ok "323-unreadable-emits-cannot-tell" ;;
                 *) bad "323-unreadable-emits-cannot-tell: $OUT" ;; esac
  case "$OUT" in *"swap not confirmed after"*) bad "323-unreadable-collapsed-to-absence: a failed read was reported as 'not confirmed'" ;;
                 *) ok "323-unreadable-not-collapsed-to-absence" ;; esac
  grep -q "LEG5 swap state UNREADABLE at deadline" "$T/journal.log" && ok "323-unreadable-journaled" \
    || bad "323-unreadable-journaled"

  # (d) SHA-SCOPE CONTROL: a live unit for a DIFFERENT sha is NOT evidence about
  #     this one. Without this arm, a lister that ignored the sha8 prefix would
  #     pass all three arms above and misreport every concurrent swap as ours.
  _L="$(_swap_lister "echo oc-swap-deadbeef-abcdef.service")"
  rm -f "$T/journal.log"; rm -f "$T/state/deployed.sha"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(_swap_chain "$_L" 2>&1)" || RC=$?
  check_rc "323-sha-scope-rc6" "$RC" 6
  case "$OUT" in *"swap not confirmed after"*) ok "323-sha-scope-other-sha-is-not-ours" ;;
                 *) bad "323-sha-scope-other-sha-is-not-ours: a foreign-sha unit was read as ours: $OUT" ;; esac

  # (e) BUDGET, NOT A POLL COUNT: the default seam must OUTLAST the trunk gate it
  #     serializes (oc-swap's OC_SWAP_TRUNK_WAIT default 2700 s). This is the
  #     structural assertion the whole issue turns on -- a fixed 120 s window was
  #     shorter than the hold, so it expired on every healthy swap. It reads the
  #     seam out of the file under test, so an edit that reverts to a poll count
  #     reddens here.
  #     Read the seam LITERALLY out of the file under test: the default is the
  #     `WAIT + 600` derivation, and the guard below refuses a poll count (there
  #     is no SWAP_WAIT assignment at all in the old loop). Sourcing is avoided
  #     on purpose -- an assertion that evaluates production code to test
  #     production code can be made green by the very edit it is meant to catch.
  _sw_line="$(grep -m1 '^SWAP_WAIT="\${OC_SHIPCHAIN_SWAP_WAIT:-' "$SELF" 2>/dev/null || true)"
  case "$_sw_line" in
    *'$((WAIT + 600))'*) ok "323-budget-derives-from-WAIT (WAIT+600 = 4200s > trunk 2700s)" ;;
    '')                  bad "323-budget-derives-from-WAIT: no SWAP_WAIT seam in \$SELF -- a poll count was restored, the #323 defect" ;;
    *)                   bad "323-budget-derives-from-WAIT: seam is not the WAIT+600 derivation: $_sw_line" ;;
  esac
  # The malformed-seam guard must be present beside it: a non-integer (or 0)
  # falls back to the default rather than becoming a broken `-lt`, which under
  # set -e aborts with a COMPARISON error and reads as a swap failure.
  grep -qF "case \"\$SWAP_WAIT\" in ''|*[!0-9]*|0) SWAP_WAIT=\$((WAIT + 600)) ;; esac" "$SELF" 2>/dev/null \
    && ok "323-budget-malformed-seam-guarded" \
    || bad "323-budget-malformed-seam-guarded: no ''|*[!0-9]*|0 fallback beside the seam"

  # ---- factory #403: LEG5 MUST NOT RE-ARM A DETERMINISTIC REFUSAL ----------
  #
  # MEASURED (issue #403, 2026-12-14, PID 773383, CHAIN-900a753e): 144 swap
  # hand-offs in 56 minutes on ONE sha, 74 of them refusing `trunk-gate-absent`,
  # on a sha that had become an ANCESTOR of trunk and could never be the tip
  # again. The loop above runs `oc-status poll --execute --sha $SHA` every 10 s;
  # each call arms a FRESH oc-swap unit when none is in flight, and the swap
  # answers the same way every time. The leg could not end: it re-measured the
  # same absence until SWAP_WAIT ran out.
  #
  # THE SIGNAL UNDER TEST IS THE SWAP'S OWN WRITE. oc-swap now records
  # `trunk-gate-absent-terminal` in the shadow log on its FINAL-absence arm (and
  # only there — the plain `trunk-gate-absent` of a failed/unknown read keeps
  # retrying, which is #327's class). These arms drive the real LEG5 block: the
  # fixture's `poll` stub WRITES THAT ROW, the way the real oc-swap does, and the
  # chain must stop on the FIRST poll that produces one, name the attempt count
  # and quote the swap's own row — without sleeping out the budget.
  #
  # The row shape is the production one (oc-deploy-lib.sh:325):
  #   <ts>TAB<op>TAB<sha>TAB<features>TAB<result>TABstage=<stage>
  # so $3 is the sha and $5 is the reason. A fixture that wrote the reason in the
  # wrong field would pass a sloppy grep and prove nothing; the arms below assert
  # the sha-scoped read the tool actually performs.
  cat > "$T/fake-deploy-terminal" <<'EOF'
#!/usr/bin/env bash
# #403 fixture: `poll` behaves like the real oc-swap on a FINAL-absent trunk
# gate — it records `trunk-gate-absent-terminal` in the shadow log for the sha
# it was asked about and never moves the marker.
case "$1" in
  poll)
    d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
    want=""
    shift
    while [ $# -gt 0 ]; do
      case "$1" in --sha) want="${2:-}"; shift 2 ;; *) shift ;; esac
    done
    printf '%s\t%s\t%s\t%s\t%s\tstage=S3\n' \
      "$(date -u +%FT%TZ)" swap "${want:--}" "-" "trunk-gate-absent-terminal" \
      >> "$d/oc-deploy-shadow.log" 2>/dev/null || true
    echo "HANDOFF: Phase B transient unit owns the swap (fake #403 terminal)"
    exit 0 ;;
  status) printf '{\n  "deployed": {\n    "sha": "%s",\n    "verified": true\n  }\n}\n' "$(cat "${OC_DEPLOY_STATE_DIR:-/tmp}/deployed.sha" 2>/dev/null)" ;;
  *)      exec "$(dirname "$0")/fake-deploy" "$@" ;;
esac
exit 9
EOF
  chmod +x "$T/fake-deploy-terminal"
  # A #403 chain: same fixture as _swap_chain but the poll writes the terminal
  # row. The budget is deliberately LARGE (600 s = 60 polls): if the leg still
  # slept out its budget the arm would take ten minutes, so the wall clock is
  # part of the assertion — a leg that re-arms forever is a leg that hangs.
  _swap_chain_terminal() { # $1 = OC_SWAP_INFLIGHT_LISTER path ('' = unset)
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy-terminal" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SWAP_TARGET="$T/fake-swapped" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
    OC_SHIPCHAIN_SWAP_WAIT=600 OC_SWAP_INFLIGHT_LISTER="$1" \
      bash "$SELF" --sha "$_S323SHA" --branch "$_S323BR" --wait 5
  }
  # (a) THE BUG ITSELF: nothing in flight, the swap writes the terminal row, and
  #     the chain must END on that evidence. rc 6 (unchanged vocabulary), the
  #     message names the poll it stopped on, the swap's own row, and the fact
  #     that re-arming cannot help. Wall clock < 30 s proves it did not sleep out
  #     the 600 s budget (the old behaviour: 60 polls, ~10 min).
  _L="$(_swap_lister "exit 0")"          # rc 0, empty list => nothing in flight
  rm -f "$T/journal.log" "$T/state/deployed.sha" "$T/state/oc-deploy-shadow.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  _t0="$(date +%s)"
  RC=0; OUT="$(_swap_chain_terminal "$_L" 2>&1)" || RC=$?
  _t1="$(date +%s)"
  check_rc "403-terminal-absent-rc6" "$RC" 6
  case "$OUT" in *"swap REFUSED DETERMINISTICALLY for"*) ok "403-terminal-absent-emits-deterministic" ;;
                 *) bad "403-terminal-absent-emits-deterministic: $OUT" ;; esac
  case "$OUT" in *"on poll 1 of this chain"*) ok "403-terminal-absent-names-the-poll" ;;
                 *) bad "403-terminal-absent-names-the-poll: the message does not say which poll ended the loop: $OUT" ;; esac
  case "$OUT" in *"trunk-gate-absent-terminal"*) ok "403-terminal-absent-quotes-the-swaps-own-row" ;;
                 *) bad "403-terminal-absent-quotes-the-swaps-own-row: the swap's own shadow row was not quoted: $OUT" ;; esac
  case "$OUT" in *"swap not confirmed after"*) bad "403-terminal-absent-collapsed-to-not-confirmed: a decided refusal was reported as an undecided deadline" ;;
                 *) ok "403-terminal-absent-is-not-a-deadline-verdict" ;; esac
  [ "$((_t1 - _t0))" -lt 30 ] && ok "403-terminal-absent-does-not-sleep-out-the-budget ($((_t1 - _t0))s of a 600s budget)" \
    || bad "403-terminal-absent-does-not-sleep-out-the-budget: took $((_t1 - _t0))s — the loop is still re-arming"
  grep -q "LEG5 swap REFUSED DETERMINISTICALLY on poll" "$T/journal.log" && ok "403-terminal-absent-journaled" \
    || bad "403-terminal-absent-journaled"

  # (b) ANTI-VACUITY / TRANSIENT CONTROL: the same chain with a poll that writes
  #     NO terminal row (the plain `trunk-gate-absent` of a failed read — #327's
  #     class) must NOT take the deterministic exit. Without this arm, an edit
  #     that made LEG5 die on ANY absent shadow row would pass (a) while breaking
  #     every legitimate retry.
  rm -f "$T/journal.log" "$T/state/deployed.sha" "$T/state/oc-deploy-shadow.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  _L="$(_swap_lister "exit 0")"
  RC=0; OUT="$(_swap_chain "$_L" 2>&1)" || RC=$?
  check_rc "403-transient-still-reaches-the-deadline-rc6" "$RC" 6
  case "$OUT" in *"swap REFUSED DETERMINISTICALLY"*) bad "403-transient-not-classified-deterministic: a poll that wrote NO terminal row was still called deterministic" ;;
                 *) ok "403-transient-not-classified-deterministic" ;; esac
  case "$OUT" in *"swap not confirmed after"*) ok "403-transient-keeps-its-deadline-verdict" ;;
                 *) bad "403-transient-keeps-its-deadline-verdict: $OUT" ;; esac

  # (c) SHA SCOPE: a terminal row for a DIFFERENT sha is not evidence about this
  #     one. The read is sha8-scoped in the tool ($3 starts with the sha8), so a
  #     fixture row for another sha must leave the loop alone.
  rm -f "$T/journal.log" "$T/state/deployed.sha"
  printf '%s\t%s\t%s\t%s\t%s\tstage=S3\n' "$(date -u +%FT%TZ)" swap \
    0000000000000000000000000000000000000000 "-" "trunk-gate-absent-terminal" \
    > "$T/state/oc-deploy-shadow.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  _L="$(_swap_lister "exit 0")"
  RC=0; OUT="$(_swap_chain "$_L" 2>&1)" || RC=$?
  case "$OUT" in *"swap REFUSED DETERMINISTICALLY"*) bad "403-terminal-row-for-another-sha-is-not-ours: a foreign sha's refusal ended this chain" ;;
                 *) ok "403-terminal-row-for-another-sha-is-not-ours" ;; esac

  # (d) BASELINE: a terminal row that was ALREADY in the log before this chain
  #     started (an earlier chain's refusal for the same sha) must not end this
  #     run on poll 1 with a claim it produced. The baseline is taken before the
  #     loop, so only refusals THIS chain's polls wrote count. Asserted by the
  #     count arithmetic in the message: 0 rows above baseline is not > baseline.
  rm -f "$T/journal.log" "$T/state/deployed.sha"
  printf '%s\t%s\t%s\t%s\t%s\tstage=S3\n' "$(date -u +%FT%TZ)" swap \
    "$_S323SHA" "-" "trunk-gate-absent-terminal" > "$T/state/oc-deploy-shadow.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  _L="$(_swap_lister "exit 0")"
  RC=0; OUT="$(_swap_chain "$_L" 2>&1)" || RC=$?
  case "$OUT" in *"swap not confirmed after"*) ok "403-pre-existing-row-is-a-baseline-not-a-verdict" ;;
                 *) bad "403-pre-existing-row-is-a-baseline-not-a-verdict: an old row for this sha was counted as this chain's evidence: $OUT" ;; esac

  # (e) THE ARM COUNTER COUNTS ARMS, NOT POLLS. A healthy swap spends up to
  #     OC_SWAP_TRUNK_WAIT (default 2700 s) inside its own trunk gate with its
  #     unit ACTIVE the whole time, so counting every iteration would cap a
  #     healthy ship at 12 x 10 s and re-create the #323 defect this loop exists
  #     to fix. Asserted on the production text: the increment lives in the
  #     `1) ` arm of the inflight `case` (nothing in flight), NOT beside the
  #     sleep where it would count waits.
  _sw403_inc="$(grep -n 'SWAP_ATTEMPTS=$((SWAP_ATTEMPTS + 1))' "$SELF" 2>/dev/null | head -1)"
  case "$_sw403_inc" in
    '') bad "403-attempts-count-arms-not-polls: no SWAP_ATTEMPTS increment in \$SELF" ;;
    *)  _sw403_line="${_sw403_inc%%:*}"
        if sed -n "$((_sw403_line - 3)),$((_sw403_line))p" "$SELF" 2>/dev/null | grep -q '1) SWAP_ATTEMPTS='; then
          ok "403-attempts-count-arms-not-polls"
        else
          bad "403-attempts-count-arms-not-polls: the increment is not in the 'nothing in flight' (rc 1) arm: $(sed -n "${_sw403_line}p" "$SELF")"
        fi ;;
  esac
  # (f) THE BACKSTOP NAMES THE COUNT AND THE LAST REASON. #403's complaint was a
  #     loop that never said how many times it had tried; a cap that dies silently
  #     would repeat that defect one layer down.
  grep -qF 'OC_SHIPCHAIN_SWAP_ATTEMPTS' "$SELF" 2>/dev/null \
    && ok "403-attempt-cap-seam-exists" \
    || bad "403-attempt-cap-seam-exists: no OC_SHIPCHAIN_SWAP_ATTEMPTS backstop in \$SELF"
  grep -qF 'swap re-armed ${SWAP_ATTEMPTS} time(s)' "$SELF" 2>/dev/null \
    && ok "403-attempt-cap-names-the-count" \
    || bad "403-attempt-cap-names-the-count: the cap's message does not name how many times it re-armed"

  # ---- factory #413: A VERIFIED MARKER IS TERMINAL — READ BEFORE POLLING ----
  #
  # MEASURED (issue #413, 2026-12-17, chain START 20:39:16Z -> exit 21:06:30Z):
  # LEG5 spent 8.2 min (20:57:57 -> 21:06:11) and the chain's own marker already
  # said the swap had landed AND verified. The loop polled
  # `oc-status poll --execute --sha $SHA` BEFORE reading that marker, so every
  # iteration re-armed a fresh swap unit for a build the host was ALREADY
  # running: unit oc-swap-923b64e8-1797541104 took host-swap.lock for 137 s and
  # then died rc 2 "already deployed" — work that could only ever reproduce the
  # fact the chain had written down. The loop counted each hand-off as an arm.
  #
  # THE FIXTURE MAKES THE POLL DETECTABLE, NOT JUST UNNECESSARY. `poll` writes a
  # line to a log the arm then asserts EMPTY; a stub whose poll is a harmless
  # no-op would let the old code pass every assertion above (the old loop ALSO
  # ended SWAPPED after its poll, one iteration later). So the discriminating
  # claims are: zero polls issued, and the journal row that names the terminal
  # observation. The unverified arm below is the anti-vacuity control — a marker
  # whose `verified` is false is NOT terminal, so the poll must still happen
  # (the #404 rule: the marker is written before post-verify runs).
  cat > "$T/fake-deploy-413" <<'EOF'
#!/usr/bin/env bash
# #413 fixture: the swap has ALREADY landed+verified. `status` reports the
# marker with whatever `verified` the arm set (default true, as the real
# oc-status reports for a completed swap — #404); `poll` RECORDS that it was
# called, because the subject under test is that a verified marker makes the
# poll unreachable. If it IS called the chain still has to reach its deadline,
# so an arm cannot pass by accident on rc 0.
d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
case "$1" in
  ship)
    # The real ship verb records the pending identity and — in THIS fixture —
    # must NOT clear the marker: the whole premise of #413 is that the host
    # already runs this sha (an earlier chain's swap wrote deployed.sha and
    # verified it), so the chain starts its LEG5 with a terminal marker in
    # place. fake-deploy's `rm -f deployed.sha` would delete the premise.
    s=""; shift; while [ $# -gt 0 ]; do case "$1" in --sha) s="$2"; shift 2 ;; *) shift ;; esac; done
    printf '%s\n' "$s" > "$d/pending.sha" 2>/dev/null || true
    echo "SHIP-WAIT: run ${FAKE_SHIP_RUN_ID:-4242} GREEN (sha=$s) within --wait 5s — swap chain ready: poll --execute (fake #413)"; exit 0 ;;
  poll)
    printf 'poll %s\n' "$*" >> "${FAKE_413_POLL_LOG:-$d/poll413.log}" 2>/dev/null || true
    echo "HANDOFF: Phase B transient unit owns the swap (fake #413) — poll exits pre-bounce by design"
    exit 0 ;;
  status)
    _v=true
    [ -f "$d/verified" ] && _v="$(cat "$d/verified" 2>/dev/null || echo true)"
    printf '{\n  "deployed": {\n    "sha": "%s",\n    "verified": %s\n  }\n}\n' \
      "$(cat "$d/deployed.sha" 2>/dev/null)" "$_v" ;;
  *) exec "$(dirname "$0")/fake-deploy" "$@" ;;
esac
exit 9
EOF
  chmod +x "$T/fake-deploy-413"
  _swap_chain_413() { # the #413 chain: same fixture as the #323/#403 arms, the
                      # deploy stub is the one whose poll is observable.
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy-413" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SWAP_TARGET="$T/fake-swapped" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
    OC_SHIPCHAIN_SWAP_WAIT=1 OC_SWAP_INFLIGHT_LISTER="$(_swap_lister "exit 0")" \
    FAKE_413_POLL_LOG="$T/state/poll413.log" \
      bash "$SELF" --sha "$_S323SHA" --branch "$_S323BR" --wait 5
  }
  # (a) THE BUG ITSELF: the host already runs this sha, verified. The chain must
  #     treat its OWN marker as terminal: no poll, SWAPPED, rc 0, journaled.
  rm -f "$T/journal.log" "$T/state/deployed.sha" "$T/state/deployed.meta.json" \
        "$T/state/poll413.log" "$T/state/verified"
  printf '%s\n' "$_S323SHA" > "$T/state/pending.sha"
  "$T/write-marker" "$T/state" || true
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(_swap_chain_413 2>&1)" || RC=$?
  check_rc "413-verified-marker-is-terminal-rc0" "$RC" 0
  case "$OUT" in *"SWAPPED sha=$_S323SHA"*) ok "413-verified-marker-ends-swapped" ;;
                 *) bad "413-verified-marker-ends-swapped: $OUT" ;; esac
  if [ -s "$T/state/poll413.log" ]; then
    bad "413-verified-marker-does-not-poll: the chain issued $(wc -l < "$T/state/poll413.log" 2>/dev/null | tr -d ' ') poll(s) AFTER its own marker already said deployed+verified — that poll re-arms a swap for a build the host runs: $(head -1 "$T/state/poll413.log" 2>/dev/null)"
  else
    ok "413-verified-marker-does-not-poll"
  fi
  grep -q "LEG5 swap ALREADY DEPLOYED+VERIFIED" "$T/journal.log" && ok "413-verified-marker-journaled" \
    || bad "413-verified-marker-journaled: the journal carries no row naming the terminal observation"
  case "$OUT" in *"swap not confirmed after"*) bad "413-verified-marker-is-not-a-deadline: a verified marker was reported as unconfirmed" ;;
                 *) ok "413-verified-marker-is-not-a-deadline-verdict" ;; esac

  # (b) ANTI-VACUITY / UNVERIFIED CONTROL: the SAME marker, with `verified:false`.
  #     A swap whose post-verify has not matched is still in flight (#404), so the
  #     marker is NOT terminal and the poll MUST still happen — the arm proves
  #     the early exit keys on the verified flag and not merely on the sha string.
  rm -f "$T/journal.log" "$T/state/deployed.sha" "$T/state/deployed.meta.json" \
        "$T/state/poll413.log"
  printf '%s\n' "$_S323SHA" > "$T/state/pending.sha"
  "$T/write-marker" "$T/state" || true
  printf 'false\n' > "$T/state/verified"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(_swap_chain_413 2>&1)" || RC=$?
  check_rc "413-unverified-marker-is-not-terminal-rc6" "$RC" 6
  if [ -s "$T/state/poll413.log" ]; then
    ok "413-unverified-marker-still-polls"
  else
    bad "413-unverified-marker-still-polls: an UNVERIFIED marker ended the loop — the swap it describes is still in flight (#404)"
  fi
  case "$OUT" in *"swap not confirmed after"*) ok "413-unverified-marker-reaches-the-deadline" ;;
                 *) bad "413-unverified-marker-reaches-the-deadline: $OUT" ;; esac
  rm -f "$T/state/verified"

  # (c) ORDER, ASSERTED ON THE PRODUCTION TEXT. The behaviour above could also
  #     be reached by an implementation that polled first and then re-read the
  #     marker (that IS the defect: the poll has already re-armed the unit). So
  #     the read must appear BEFORE the poll inside the loop body. Line numbers,
  #     not evaluation: sourcing production code to test production code can be
  #     made green by the very edit it is meant to catch.
  _sw413_rd="$(grep -nF 'CUR_DEPLOYED="$(leg5_read_deployed_sha)"' "$SELF" 2>/dev/null | head -1 | cut -d: -f1)"
  _sw413_pl="$(grep -nF '"$STATUS_BIN" poll --execute --sha "$SHA"' "$SELF" 2>/dev/null | head -1 | cut -d: -f1)"
  case "${_sw413_rd:-x}:${_sw413_pl:-y}" in
    *[!0-9:]*|x:*|*:y) bad "413-marker-read-precedes-poll: cannot locate the read (${_sw413_rd:-none}) or the poll (${_sw413_pl:-none}) in \$SELF" ;;
    *) if [ "$_sw413_rd" -lt "$_sw413_pl" ]; then
         ok "413-marker-read-precedes-poll (read at line $_sw413_rd, poll at $_sw413_pl)"
       else
         bad "413-marker-read-precedes-poll: the marker is read at line $_sw413_rd, AFTER the poll at $_sw413_pl — the poll re-arms the swap before the chain ever looks at its own marker"
       fi ;;
  esac

  # ---- factory #332: LEG5 POLLS BY IDENTITY --------------------------------
  #
  # LEG5 is the leg that INSTALLS a binary, and it used to hand the swap leg a
  # poll with NO identity:
  #
  #   "$STATUS_BIN" poll --execute
  #
  # With no --sha, `oc-status` skips the identity ranking #331 added
  # (poll_select_run, oc-status:534) and falls to pass 2 — first run in the
  # listing whose job names decode to ANY 40-hex sha. So a peer lane holding a
  # NEWER green build took the swap: B_SHA became the peer's sha,
  # `oc-swap swap-execute --sha "$B_SHA"` installed an artifact cut from a tree
  # this chain never verified, and the chain stamped a receipt naming a sha it
  # did not build. Meanwhile LEG4 had just verified the identity of ONE specific
  # run — the chain contradicted itself one leg later.
  #
  # THE FIXTURE IS A LISTING, NOT AN ASSERTION ABOUT ONE. `$T/fake-deploy-peer`
  # models the real selection rule against a listing where the peer is newer and
  # green and built a DIFFERENT sha: given --sha it picks the run that built that
  # sha (identity), and without --sha it picks the newest decodable one (recency,
  # the peer). It then writes the marker for whatever it picked, so the sha that
  # would be INSTALLED is observable as file state — the same marker the chain
  # itself reads back. A stub that ignored its argv could not tell the two rules
  # apart, and that is exactly what a stub-only test of a stub would prove.
  cat > "$T/fake-deploy-peer" <<'EOF'
#!/usr/bin/env bash
# #332 fixture: `poll` ranks by IDENTITY when given --sha and by RECENCY when
# not, against a listing where the peer lane's run is newer, green, and built a
# different sha. Contract-faithful to poll_select_run (oc-status:534): pass 1
# takes the run that BUILT the requested sha; pass 2 takes the newest decodable.
case "$1" in
  poll)
    printf '%s\n' "$*" >> "${FAKE_POLL_ARGV_LOG:-/dev/null}"
    d="${OC_DEPLOY_STATE_DIR:-/tmp}"; mkdir -p "$d" 2>/dev/null || true
    own="$(cat "$d/pending.sha" 2>/dev/null || true)"
    want=""
    shift
    while [ $# -gt 0 ]; do
      case "$1" in --sha) want="${2:-}"; shift 2 ;; *) shift ;; esac
    done
    if [ -n "$want" ] && [ -n "$own" ] && [ "$want" = "$own" ]; then
      pick="$own"                        # identity: the run that built OUR sha
    else
      pick="${FAKE_PEER_SHA:-}"          # recency: the peer's newer green run
      echo "poll: no identity given — recency picks the peer run (fake)" >&2
    fi
    printf '%s\n' "$pick" > "$d/pending.sha" 2>/dev/null || true
    "$(dirname "$0")/write-marker" "$d" || true
    echo "HANDOFF: Phase B transient unit owns the swap (fake) — poll exits pre-bounce by design"
    exit 0 ;;
  status)
    d="${OC_DEPLOY_STATE_DIR:-/tmp}"
    # #404: verified:true keeps the response contract-faithful (LEG5 confirms
    # only on true); what this leg asserts is WHICH sha got installed.
    printf '{\n  "deployed": {\n    "sha": "%s",\n    "verified": true\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
  *) exec "$(dirname "$0")/fake-deploy" "$@" ;;
esac
exit 9
EOF
  chmod +x "$T/fake-deploy-peer"
  # A 40-hex PEER sha, deliberately not any fixture commit: nothing in this leg
  # may be able to resolve it as $SHA, so "the peer won" cannot be confused with
  # "our sha was swapped".
  _S332PEER="$(printf 'beef%.0s' 1 2 3 4 5 6 7 8 9 10)"
  [ "${#_S332PEER}" -eq 40 ] || bad "332-fixture: peer sha is ${#_S332PEER} chars, want 40"
  # Branch cut AT POINT OF USE (the #20/#177/#323 lesson): earlier arms force-push
  # onto origin/main, so a branch built on the ORIGINAL main is no longer a
  # descendant and LEG3 dies rc 5 NON-FF before LEG5 is reached.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb feat-swap332
  echo swap332 > "$T/clone/swap332.txt"
  git -C "$T/clone" add -A
  git -C "$T/clone" commit -qm 'swap332' --trailer "Session-Id: $FIXTURE_SESSION"
  _S332SHA="$(git -C "$T/clone" rev-parse HEAD)"
  _S332BR="feat-swap332"
  printf '%s\n' "$_S332SHA" > "$T/ship-sha"
  git -C "$T/clone" push -q origin feat-swap332
  git -C "$T/clone" checkout -q main
  # One poll iteration (SWAP_WAITED 0 -> 10 crosses 1) and a lister that reports
  # NOTHING in flight, so the deadline branch is the deterministic "not
  # confirmed" shape and no real swap state is read.
  _s332_lister="$( _swap_lister "exit 0" )"
  _s332_chain() { # $1 = deploy bin, $2 = self to drive
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$1" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SWAP_TARGET="$T/fake-swapped" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
    OC_SHIPCHAIN_SWAP_WAIT=1 OC_SWAP_INFLIGHT_LISTER="$_s332_lister" \
    FAKE_POLL_ARGV_LOG="$T/poll-argv.log" FAKE_PEER_SHA="$_S332PEER" \
      bash "$2" --sha "$_S332SHA" --branch "$_S332BR" --wait 5
  }

  # (a) POSITIVE: a peer run is NEWER, GREEN, and built a different sha. The
  #     chain must still swap ITS OWN sha, and it must have said so to the poll.
  rm -f "$T/state/deployed.sha" "$T/state/pending.sha" "$T/poll-argv.log"
  git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(_s332_chain "$T/fake-deploy-peer" "$SELF" 2>&1)" || RC=$?
  check_rc "332-leg5-polls-its-own-sha-rc0" "$RC" 0
  case "$OUT" in
    *"SWAPPED sha=$_S332SHA"*) ok "332-swap-targets-our-sha-not-the-peers" ;;
    *) bad "332-swap-targets-our-sha-not-the-peers: the chain did not swap $_S332SHA: $(printf '%s' "$OUT" | tail -3)" ;;
  esac
  # The INSTALLED sha, read as state rather than as prose: this is the file the
  # swap leg writes and the chain reads back, so it is what "the swap installed
  # X" means. The peer's sha here would be a binary cut from another tree.
  _s332_dep="$(cat "$T/state/deployed.sha" 2>/dev/null || true)"
  [ "$_s332_dep" = "$_S332SHA" ] && ok "332-marker-carries-our-sha" \
    || bad "332-marker-carries-our-sha: deployed.sha is '${_s332_dep:-absent}', want $_S332SHA"
  # ...and the identity was actually PASSED, not merely implied by the fixture:
  # the recorded argv is the only evidence of what the chain asked for.
  grep -q "poll --execute --sha $_S332SHA" "$T/poll-argv.log" 2>/dev/null \
    && ok "332-poll-argv-carries-the-sha" \
    || bad "332-poll-argv-carries-the-sha: the chain did not pass --sha to the poll ($(cat "$T/poll-argv.log" 2>/dev/null | tr '\n' ';'))"

  # (b) MUTATION CONTROL — the assertion above must be able to RED. Remove
  #     `--sha "$SHA"` from the call site and the SAME fixture must install the
  #     PEER's sha: the pre-fix behaviour, and the defect this issue is about.
  #     `cmp -s` proves the sed matched, so a control that silently neutered
  #     nothing cannot pass as evidence.
  _neuter332="$(dirname "$SELF")/.oc-ship-neuter332-$$"
  sed 's@poll --execute --sha "\$SHA"@poll --execute@' "$SELF" > "$_neuter332" 2>/dev/null || true
  chmod +x "$_neuter332"
  if cmp -s "$SELF" "$_neuter332"; then
    bad "332-neuter-control: the sed matched NOTHING (the control is vacuous)"
  else
    rm -f "$T/state/deployed.sha" "$T/state/pending.sha" "$T/poll-argv.log"
    git -C "$T/clone" checkout -q main; git -C "$T/clone" reset -q --hard origin/main
    RC=0; OUT="$(_s332_chain "$T/fake-deploy-peer" "$_neuter332" 2>&1)" || RC=$?
    # The peer's build is green but it is NOT our sha, so the chain never sees
    # its own sha deployed and reaches the deadline. Either shape reddens the
    # positive arm above; asserting the failure AND the wrong marker names both
    # halves of the defect (no swap of our sha; a swap of somebody else's).
    check_rc "332-neuter-no-longer-swaps-our-sha" "$RC" 6
    case "$OUT" in
      *"SWAPPED sha=$_S332SHA"*)
        bad "332-neuter-still-swaps-our-sha: the NEUTERED copy swapped our sha anyway — the identity flag was not what made (a) pass" ;;
      *) ok "332-neuter-still-swaps-our-sha" ;;
    esac
    _s332_dep="$(cat "$T/state/deployed.sha" 2>/dev/null || true)"
    [ "$_s332_dep" = "$_S332PEER" ] && ok "332-neuter-installs-the-peers-sha" \
      || bad "332-neuter-installs-the-peers-sha: deployed.sha is '${_s332_dep:-absent}', want the peer's $_S332PEER (the recency rule was not restored)"
    grep -q -- "--sha" "$T/poll-argv.log" 2>/dev/null \
      && bad "332-neuter-poll-still-passes-a-sha: $(cat "$T/poll-argv.log" 2>/dev/null | tr '\n' ';')" \
      || ok "332-neuter-poll-carries-no-sha"
    # ANTI-VACUITY for the static seam below: the same grep, on an input known
    # to lack the flag, must answer NOTHING. That is what makes seam 1 an
    # instrument rather than a string that happens to be in the file.
    _s332_seam="$(grep -m1 '^[^#]*"\$STATUS_BIN" poll --execute' "$_neuter332" 2>/dev/null || true)"
    case "$_s332_seam" in
      *"--sha"*) bad "332-seam-grep-is-discriminating: the seam grep matched a call site with NO --sha ('$_s332_seam')" ;;
      *) ok "332-seam-grep-is-discriminating" ;;
    esac
  fi
  rm -f "$_neuter332"

  # (c) THE CALL SITE ITSELF. The behavioural arms above drive a fixture; this
  #     reads the production line so an edit that reverts the flag reddens even
  #     if a future fixture learns to tolerate it. Comment lines are excluded by
  #     the pattern (`^[^#]*`), because the file documents the OLD form in the
  #     #332 comment block and that prose must not satisfy the check.
  _s332_seam="$(grep -m1 '^[^#]*"\$STATUS_BIN" poll --execute' "$SELF" 2>/dev/null || true)"
  case "$_s332_seam" in
    *'poll --execute --sha "$SHA"'*) ok "332-leg5-call-site-carries-the-identity" ;;
    '') bad "332-leg5-call-site-carries-the-identity: no non-comment \"\$STATUS_BIN\" poll call site found in \$SELF" ;;
    *) bad "332-leg5-call-site-carries-the-identity: the poll call site does not pass --sha \"\$SHA\": $_s332_seam" ;;
  esac
  # ...and the BELT beside the braces: the guard that refuses to poll without a
  # full 40-hex identity at all, so a future edit that drops the flag again dies
  # loudly instead of silently re-arming the recency rule.
  grep -qF 'LEG5 cannot poll without a build identity' "$SELF" 2>/dev/null \
    && ok "332-leg5-refuses-an-identity-less-poll" \
    || bad "332-leg5-refuses-an-identity-less-poll: no #332 guard refusing a --sha-less poll"
  grep -qF 'LEG5 REFUSED: sha is empty or not lowercase hex' "$SELF" 2>/dev/null \
    && ok "332-guard-journals-the-refusal" \
    || bad "332-guard-journals-the-refusal: the refusal is not journalled, so a refusal would leave no evidence"

  unset OC_SWAP_INFLIGHT_LISTER 2>/dev/null || true
  CHAIN_DIE_MSG=""

  # ---- #177: a second state-gc launch is skipped while one is running ----
  # Placed at the end so the extra ff-merge does not move fixture main under
  # earlier arms. $T/ship-sha is restored afterwards.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" checkout -qb feat-gc-skip
  echo gc-skip > "$T/clone/gc-skip.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm 'gc-skip' --trailer "Session-Id: $FIXTURE_SESSION"
  _GCSHA="$(git -C "$T/clone" rev-parse HEAD)"
  printf '%s\n' "$_GCSHA" > "$T/ship-sha"
  git -C "$T/clone" push -q origin feat-gc-skip
  git -C "$T/clone" checkout -q main
  mkdir -p "$T/state"
  git init -q "$T/state"
  git -C "$T/state" config user.email t@t
  git -C "$T/state" config user.name t
  # Hold state-gc.lock the way a live background gc would (inherited flock).
  # #196 Leg 1: this used to allow the holder 2 s (40 x 0.05) to win the lock,
  # which is a HOST-SPEED SENSOR -- under load a fork+exec alone can exceed it,
  # and the timeout then reddened three arms (this one plus the two below, which
  # would see the chain launch its OWN gc). Wait on the lock EVENT instead, and
  # when the budget expires say SKIP (host-bound) rather than calling the tree
  # broken: with the holder never acquiring, the three arms have nothing to
  # measure, and a vacuous pass would be worse than an honest skip.
  flock -x "$T/state/state-gc.lock" sleep 30 &
  _GC_HOLD=$!
  _gc_held=0
  _i=0
  while flock -n "$T/state/state-gc.lock" true 2>/dev/null; do
    sleep 0.05
    _i=$((_i+1))
    if [ "$_i" -gt 1200 ]; then break; fi   # 60 s: 30x the quiet figure
  done
  flock -n "$T/state/state-gc.lock" true 2>/dev/null || _gc_held=1
  if [ "$_gc_held" != "1" ]; then
    skip "state-gc-skipped-if-running (host-bound: fixture holder pid $_GC_HOLD did not acquire state-gc.lock within 60s)"
    skip "state-gc-skip-if-running-chain (host-bound: no holder, nothing to skip)"
    skip "state-gc-skip-did-not-launch (host-bound: no holder, nothing to skip)"
  else
    rm -f "$T/journal.log"
    RC=0; OUT="$(run_chain --sha "$_GCSHA" --branch feat-gc-skip --issue 42 --wait 5 2>&1)" || RC=$?
    check_rc "state-gc-skip-if-running-chain" "$RC" 0
    grep -q "state-gc skipped (already running)" "$T/journal.log" && ok "state-gc-skipped-if-running" || bad "state-gc-skipped-if-running: $(grep -E 'state-gc|SHIP-LOCK released' "$T/journal.log" | tr '\n' ' ')"
    if grep -q "state-gc launched (bg)" "$T/journal.log"; then
      bad "state-gc-skip-did-not-launch"
    else
      ok "state-gc-skip-did-not-launch"
    fi
  fi
  kill "$_GC_HOLD" 2>/dev/null || true
  wait "$_GC_HOLD" 2>/dev/null || true
  rm -rf "$T/state/.git"
  printf '%s\n' "$FSHA" > "$T/ship-sha"

  # ---- #149: the state-gc trigger must be BYTE-aware, not count-only --------
  # THE DEFECT this arm exists for: `oc_ship_state_gc` ran a bare
  # `git gc --auto --quiet` and stamped "ok" on its rc 0. `--auto` is gated on
  # the LOOSE OBJECT COUNT (gc.auto, default 6700) and never on bytes, so a repo
  # that grows by a few LARGE blobs per commit never reaches the gate while .git
  # grows without bound — and rc 0 from --auto means "decided there was nothing
  # to do", so "ok" was indistinguishable from "did not run". The live ledger
  # state repo is exactly that shape (measured 2026-11-29: 1,875 loose objects
  # holding 421 MiB, 21 consecutive "ok (0s)" receipts while .git hit 531 MB).
  #
  # The fixture below is the same shape at 1/1000 the size: a handful of LARGE
  # blobs, so loose COUNT stays far below gc.auto while loose BYTES are over the
  # threshold. Under the old code this arm reclaims nothing; the negative control
  # right beside it proves that by running the old primitive on an identical tree.
  _GC149="$T/gc149"
  mkdir -p "$_GC149/repo"
  git init -q "$_GC149/repo"
  git -C "$_GC149/repo" config user.email t@t
  git -C "$_GC149/repo" config user.name t
  git -C "$_GC149/repo" config gc.autoDetach false
  # 8 x ~400 KB blobs = ~3 MiB loose in ~10 objects: bytes over, count under.
  python3 - "$_GC149/repo" <<'PY149' 2>/dev/null || true
import os, sys
d = sys.argv[1]
for i in range(8):
    with open(os.path.join(d, "blob%d" % i), "wb") as fh:
        fh.write(os.urandom(400000))
PY149
  git -C "$_GC149/repo" add . >/dev/null 2>&1
  git -C "$_GC149/repo" commit -qm base >/dev/null 2>&1
  _n0="$(git -C "$_GC149/repo" count-objects -v 2>/dev/null | awk '/^count:/{print $2}')"
  _k0="$(git -C "$_GC149/repo" count-objects -v 2>/dev/null | awk '/^size:/{print $2}')"
  # The fixture must actually have the shape the arm claims, or the arm is vacuous.
  if [ -n "$_k0" ] && [ "$_k0" -ge 2048 ] && [ -n "$_n0" ] && [ "$_n0" -lt 6700 ]; then
    ok "gc149-fixture-shape ($_n0 objs / $_k0 KiB: bytes over, count under)"
  else
    bad "gc149-fixture-shape (need >=2048 KiB and <6700 objs, got ${_n0:-none} objs / ${_k0:-none} KiB)"
  fi

  # NEGATIVE CONTROL: the OLD primitive on an identical tree must NOT reclaim.
  # Without this, the arm below could pass on any gc at all and prove nothing.
  cp -a "$_GC149/repo" "$_GC149/ctl"
  git -C "$_GC149/ctl" gc --auto --quiet >/dev/null 2>&1
  _kctl="$(git -C "$_GC149/ctl" count-objects -v 2>/dev/null | awk '/^size:/{print $2}')"
  if [ -n "$_kctl" ] && [ "$_kctl" -ge 2048 ]; then
    ok "gc149-control: bare 'gc --auto' reclaims NOTHING here ($_kctl KiB unchanged)"
  else
    bad "gc149-control: 'gc --auto' reclaimed on this fixture (${_kctl:-none} KiB), so the arm cannot discriminate"
  fi

  # THE ARM: the runner as shipped, with the byte threshold lowered to 1 MiB.
  awk '/cat > "\$runner" <<.EOS./{f=1;next} /^EOS$/{f=0} f' "$SELF" > "$_GC149/runner.sh"
  chmod +x "$_GC149/runner.sh"
  if [ -s "$_GC149/runner.sh" ]; then
    OC_SHIP_STATE_GC_STATE="$_GC149/repo" \
    OC_SHIP_STATE_GC_LOG="$_GC149/gc.log" \
    OC_SHIP_STATE_GC_MIN_MIB=1 \
    OC_SHIPCHAIN_LEDGER="$_GC149/chain.log" \
      bash "$_GC149/runner.sh" >/dev/null 2>&1
    _k1="$(git -C "$_GC149/repo" count-objects -v 2>/dev/null | awk '/^size:/{print $2}')"
    _r1="$(grep -o 'state-gc ok (.*' "$_GC149/gc.log" 2>/dev/null | head -1)"
    if [ -n "$_k1" ] && [ "$_k1" -lt 512 ] && [ -n "$_k0" ] && [ "$_k0" -ge 2048 ]; then
      ok "gc149-reclaims-on-bytes ($_k0 -> $_k1 KiB)"
    else
      bad "gc149-reclaims-on-bytes (want ${_k0:-?} -> <512 KiB, got ${_k1:-none} KiB; receipt: ${_r1:-none})"
    fi
    # The receipt must NAME what it reclaimed — a bare "ok (Ns)" is the vacuous
    # form this change removes, and it must never come back through this door.
    case "$_r1" in
      *reclaimed*) ok "gc149-receipt-names-the-reclaim" ;;
      *) bad "gc149-receipt-names-the-reclaim (got: ${_r1:-none})" ;;
    esac
  else
    bad "gc149-runner-extracted (awk found no runner heredoc in \$SELF)"
  fi

  # A below-threshold repo must say SKIPPED with its numbers, never "ok".
  mkdir -p "$_GC149/tiny"
  git init -q "$_GC149/tiny"
  git -C "$_GC149/tiny" config user.email t@t
  git -C "$_GC149/tiny" config user.name t
  echo tiny > "$_GC149/tiny/f"
  git -C "$_GC149/tiny" add f >/dev/null 2>&1
  git -C "$_GC149/tiny" commit -qm base >/dev/null 2>&1
  OC_SHIP_STATE_GC_STATE="$_GC149/tiny" \
  OC_SHIP_STATE_GC_LOG="$_GC149/tiny.log" \
  OC_SHIP_STATE_GC_MIN_MIB=64 \
  OC_SHIPCHAIN_LEDGER="$_GC149/tiny-chain.log" \
    bash "$_GC149/runner.sh" >/dev/null 2>&1
  _rt="$(cat "$_GC149/tiny.log" 2>/dev/null | head -1)"
  case "$_rt" in
    *"state-gc skipped (below threshold"*) ok "gc149-below-threshold-says-skipped" ;;
    *"state-gc ok"*) bad "gc149-below-threshold-says-skipped (said ok while doing nothing: $_rt)" ;;
    *) bad "gc149-below-threshold-says-skipped (got: ${_rt:-none})" ;;
  esac
  rm -rf "$_GC149"

  # ---- #205 P3: `--in-flight` --------------------------------------------------
  # The defect: nothing answered "what is shipping right now". Chains are
  # transient systemd units (gc'd on exit) or bare process trees, so
  # `list-units --all 'oc-ship-*'` returns ZERO rows for a chain that finished an
  # hour ago, and that zero was read as "nothing is shipping". The registry is
  # the fleet ledger that already exists; LIVENESS is `kill -0` on the stamped
  # pid, and a chain with NO pid must read UNKNOWN — never "running", because
  # "no evidence of death" is not evidence of life, and that direction is the one
  # that costs a lane hours (#1064 was reported chainless 29 minutes into a ship).
  #
  # The ledger tool is reached through TOOLS_DIR, which the oc-root bootstrap
  # resolves from the SCRIPT'S OWN PATH — never from an env override. An
  # `OC_TOOLS_DIR=…` handed to a real copy of this tool is therefore DEAD on
  # arrival: the bootstrap reassigns it by design (tools/lib/oc-root.sh, case 2
  # — a fixture copy must keep its OWN tree), and `--in-flight` then reads the
  # REAL fleet ledger from inside a fixture that believes itself hermetic.
  # Measured here: 17 real chains came back through a stub ledger holding one
  # row, and every fixture assertion read as a product defect. `OC_SHIP_LEDGER`
  # is the seam that exists for this, and it is the ONLY one a test may use.
  mkdir -p "$T/faketools/state"
  cat > "$T/faketools/state/oc-ledger" <<'EOF'
#!/usr/bin/env bash
# oc-ledger events --kind shipchain --n N --json  ->  canned tail.
# The fixture is selected by FAKE_LEDGER_FIXTURE so one stub serves every leg.
# IT RECORDS ITS OWN ARGV (#305), because a stub that ignores its arguments
# cannot tell "the caller passed --n 7" from "the caller passed nothing" — which
# is exactly how the dead --full and the never-parsed --n survived a green
# battery. Every leg below that cares reads $FAKE_LEDGER_ARGV.
[ -n "${FAKE_LEDGER_ARGV:-}" ] && printf '%s\n' "$*" >> "$FAKE_LEDGER_ARGV"
case "${FAKE_LEDGER_FIXTURE:-mixed}" in
  empty) exit 1 ;;                       # the events verb's NO-MATCH verdict
  broken) echo 'ledger unreadable' >&2; exit 3 ;;
  *)
    # A live pid ($$ of the shell that runs the stub would be gone by read time,
    # so use a long-lived one: the fixture shell itself is not reliable, so the
    # caller injects LIVE_PID). Rows oldest -> newest per chain.
    cat <<JSON
[{"n":1,"t":"2026-11-28T01:00:00Z","kind":"shipchain","what":"[CHAIN-live-1] START sha=aaaa branch=feat priority=low issue=205 pid=${FAKE_LIVE_PID:-0}"},
 {"n":2,"t":"2026-11-28T01:01:00Z","kind":"shipchain","what":"[CHAIN-live-1] LEG1 gate dispatched"},
 {"n":3,"t":"2026-11-28T01:00:00Z","kind":"shipchain","what":"[CHAIN-dead-1] START sha=bbbb branch=feat issue=77 pid=999999"},
 {"n":4,"t":"2026-11-28T01:02:00Z","kind":"shipchain","what":"[CHAIN-dead-1] LEG4 ship started"},
 {"n":5,"t":"2026-11-28T01:00:00Z","kind":"shipchain","what":"[CHAIN-old-1] START sha=cccc branch=feat"},
 {"n":6,"t":"2026-11-28T01:03:00Z","kind":"shipchain","what":"[CHAIN-old-1] LEG2 issue-log done"},
 {"n":7,"t":"2026-11-28T01:00:00Z","kind":"shipchain","what":"[CHAIN-done-1] START sha=dddd branch=feat issue=9 pid=${FAKE_LIVE_PID:-0}"},
 {"n":8,"t":"2026-11-28T01:04:00Z","kind":"shipchain","what":"[CHAIN-done-1] DONE SWAPPED sha=dddd"}]
JSON
    ;;
esac
EOF
  chmod +x "$T/faketools/state/oc-ledger"
  # a live pid for the RUNNING leg: a sleeping child of this shell
  sleep 60 & _live=$!
  INFL_RC=0
  INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_LEDGER="$T/faketools/state/oc-ledger" FAKE_LIVE_PID="$_live" FAKE_LEDGER_FIXTURE=mixed \
    timeout 60 bash "$SELF" --in-flight 2>&1)" || INFL_RC=$?
  check_rc "in-flight-exit" "$INFL_RC" 0
  # POSITIVE CONTROL FOR HERMETICITY: the fleet ledger holds hundreds of real
  # chains, the stub holds four. If the fixture leaked to the fleet, a chain id
  # that exists ONLY in the stub cannot appear — and a real one would. Assert
  # the stub's chain is present AND that the row count matches the stub, so a
  # leak cannot pass by accident on a fleet that happens to contain it.
  _infl_rows="$(printf '%s\n' "$INFL_OUT" | grep -c '^CHAIN-')"
  if [ "$_infl_rows" = "4" ]; then
    ok "in-flight: reads the FIXTURE ledger (4 stub chains), not the fleet"
  else
    bad "in-flight-hermetic: got $_infl_rows chain rows, expected the stub's 4 (a fleet leak shows hundreds)"
  fi
  case "$INFL_OUT" in
    *"CHAIN-live-1"*"RUNNING"*) ok "in-flight: a chain with a LIVE pid reads RUNNING" ;;
    *) bad "in-flight-live-running: $(printf '%s' "$INFL_OUT" | tr '\n' ' ')" ;;
  esac
  case "$INFL_OUT" in
    *"CHAIN-dead-1"*"DEAD"*) ok "in-flight: a chain whose stamped pid is GONE reads DEAD" ;;
    *) bad "in-flight-dead: $(printf '%s' "$INFL_OUT" | tr '\n' ' ')" ;;
  esac
  case "$INFL_OUT" in
    *"CHAIN-old-1"*"UNKNOWN"*) ok "in-flight: a chain with NO pid reads UNKNOWN, never RUNNING" ;;
    *) bad "in-flight-unknown: $(printf '%s' "$INFL_OUT" | tr '\n' ' ')" ;;
  esac
  # A chain whose newest row is DONE is ENDED even though its pid is alive: the
  # terminal event outranks liveness, or a swapped chain would report RUNNING
  # until the process happened to exit.
  case "$INFL_OUT" in
    *"CHAIN-done-1"*"ENDED"*) ok "in-flight: a DONE chain reads ENDED even with a live pid" ;;
    *) bad "in-flight-ended: $(printf '%s' "$INFL_OUT" | tr '\n' ' ')" ;;
  esac
  # The issue= and pid= facts must reach the output, not just the ledger.
  case "$INFL_OUT" in
    *"CHAIN-live-1"*"205"*) ok "in-flight: the issue number travels from the START row to the table" ;;
    *) bad "in-flight-issue-column: $(printf '%s' "$INFL_OUT" | tr '\n' ' ')" ;;
  esac
  # THE IDENTITY IS CARRIED FORWARD, NOT READ OFF THE NEWEST ROW. CHAIN-live-1's
  # newest row is a LEG1 line that carries no pid and no issue; only its START
  # row has them. `map(last)` over every field therefore reported a chain 29
  # minutes into a ship as `-` / UNKNOWN — the exact false absence #1064 hit.
  # This asserts BOTH halves on the same chain: liveness from the carried pid,
  # identity from the carried issue, state from the newest row's event.
  _live_row="$(printf '%s\n' "$INFL_OUT" | grep '^CHAIN-live-1')"
  case "$_live_row" in
    *"RUNNING"*) ok "in-flight: a LEG row's chain still reads RUNNING from its START pid" ;;
    *) bad "in-flight-carry-pid: a running chain read '$_live_row' — the START pid did not survive the LEG row" ;;
  esac
  case "$_live_row" in
    *"	205	"*) ok "in-flight: the issue survives a newer row that does not carry it" ;;
    *) bad "in-flight-carry-issue: a running chain read '$_live_row' — the START issue was dropped" ;;
  esac
  kill "$_live" 2>/dev/null || true; wait "$_live" 2>/dev/null || true
  # NO-MATCH is a clean answer (nothing shipping); a READ FAILURE is NOT, and the
  # two must not share an rc — that conflation is the defect class itself.
  INFL_RC=0
  INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_LEDGER="$T/faketools/state/oc-ledger" FAKE_LEDGER_FIXTURE=empty timeout 60 bash "$SELF" --in-flight 2>&1)" || INFL_RC=$?
  check_rc "in-flight-empty-is-clean" "$INFL_RC" 0
  case "$INFL_OUT" in *"nothing shipping"*) ok "in-flight: an empty tail SAYS nothing is shipping" ;; *) bad "in-flight-empty-message: $INFL_OUT" ;; esac
  INFL_RC=0
  INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_LEDGER="$T/faketools/state/oc-ledger" FAKE_LEDGER_FIXTURE=broken timeout 60 bash "$SELF" --in-flight 2>&1)" || INFL_RC=$?
  check_rc "in-flight-read-failure-is-loud" "$INFL_RC" 2
  case "$INFL_OUT" in *"NOT \"nothing is shipping\""*) ok "in-flight: a read failure refuses to be read as an empty answer" ;; *) bad "in-flight-read-failure-message: $INFL_OUT" ;; esac

  # ---- #305: the CALLER'S WINDOW MUST REACH THE LEDGER ----------------------
  # THE DEFECT: `--n` was documented twice in `--help` (:24, :42) and had NO case
  # in the arg loop, and `--in-flight` exited the loop on sight — so
  # `oc-ship --in-flight --n 2000` (the exact form oc-ship-watch:115 and
  # oc-ship-discover:544 emit) printed a BYTE-IDENTICAL table to `--in-flight`
  # alone (measured md5 a1c6d0374b2b2e4a34e267a8292797fb), and `--n BOGUS`
  # printed the table rc 0. The watchdog asked for a 2000-row tail to avoid a
  # false "nothing shipping" and silently got 400.
  #
  # WHY THESE ASSERT ON THE STUB'S ARGV AND NOT ON THE TABLE: the table is the
  # SAME for both windows, so any output-only assertion is satisfied by the bug.
  # The only observable that discriminates is the argument that reached the
  # ledger tool, which the stub above now records.
  _argv="$T/ledger-argv.log"
  _infl_with_argv() { # <expected-rc> <argv...> — runs --in-flight with a fresh argv log
    : > "$_argv"
    INFL_RC=0
    INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_LEDGER="$T/faketools/state/oc-ledger" \
      FAKE_LIVE_PID="${_live:-0}" FAKE_LEDGER_FIXTURE=mixed FAKE_LEDGER_ARGV="$_argv" \
      timeout 60 bash "$SELF" "$@" 2>&1)" || INFL_RC=$?
  }

  # (a) `--n 7` must ARRIVE as `--n 7`. Position matters: the documented form
  # puts --n AFTER the verb, i.e. after the arm that used to `exit`.
  _infl_with_argv --in-flight --n 7
  check_rc "in-flight-n7-exit" "$INFL_RC" 0
  _rec="$(cat "$_argv" 2>/dev/null)"
  case " $_rec " in
    *" --n 7 "*) ok "in-flight: --n 7 reaches the ledger invocation as '--n 7'" ;;
    *) bad "in-flight-n-reaches-ledger: the ledger was invoked as '${_rec:-<never>}' — the caller's --n 7 did not arrive (#305)" ;;
  esac
  # (b) ...and `--full` must NOT be passed. It is DEAD on the --json arm:
  # oc-ledger:8691 returns the JSON before :8708 computes trunc from --full, so
  # the flag only ever lifted the HUMAN renderer's 160->300-char cap. Measured
  # byte-identical output with and without it at n=400 (103,501 B, cmp clean).
  case " $_rec " in
    *" --full "*) bad "in-flight-drops-dead-full: the ledger was invoked as '$_rec' — --full is unreachable on the --json arm (#305)" ;;
    *) ok "in-flight: the --json call carries NO dead --full" ;;
  esac
  # (c) THE FLAG BEATS THE ENV. Both knobs set to different values; the flag's
  # value must be the one that arrives. Without this leg a `--n` arm that read
  # the env first would pass (a) and (b) on any box whose env happened to be 7.
  _argv="$T/ledger-argv.log"
  : > "$_argv"
  INFL_RC=0
  INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIPCHAIN_INFLIGHT_N=1234 OC_SHIP_LEDGER="$T/faketools/state/oc-ledger" \
    FAKE_LIVE_PID="${_live:-0}" FAKE_LEDGER_FIXTURE=mixed FAKE_LEDGER_ARGV="$_argv" \
    timeout 60 bash "$SELF" --in-flight --n 7 2>&1)" || INFL_RC=$?
  _rec="$(cat "$_argv" 2>/dev/null)"
  case " $_rec " in
    *" --n 7 "*) ok "in-flight: --n 7 overrides OC_SHIPCHAIN_INFLIGHT_N=1234" ;;
    *) bad "in-flight-flag-beats-env: the ledger was invoked as '${_rec:-<never>}' — the env won over the flag (#305)" ;;
  esac
  # (d) THE ENV FALLBACK STILL WORKS when no --n is given — the flag must ADD a
  # source of truth, not replace the one every existing caller may be using.
  _infl_with_argv_env() { : > "$_argv"; INFL_RC=0
    INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIPCHAIN_INFLIGHT_N=1234 OC_SHIP_LEDGER="$T/faketools/state/oc-ledger" \
      FAKE_LIVE_PID="${_live:-0}" FAKE_LEDGER_FIXTURE=mixed FAKE_LEDGER_ARGV="$_argv" \
      timeout 60 bash "$SELF" --in-flight 2>&1)" || INFL_RC=$?; }
  _infl_with_argv_env
  _rec="$(cat "$_argv" 2>/dev/null)"
  case " $_rec " in
    *" --n 1234 "*) ok "in-flight: with no --n, OC_SHIPCHAIN_INFLIGHT_N still sets the window" ;;
    *) bad "in-flight-env-fallback: the ledger was invoked as '${_rec:-<never>}' — the env window was dropped (#305)" ;;
  esac
  # ...and the documented 400-row default still applies when NEITHER is set, so
  # the fix did not quietly widen (or zero) the window every caller inherits.
  : > "$_argv"
  INFL_RC=0
  INFL_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_LEDGER="$T/faketools/state/oc-ledger" \
    FAKE_LIVE_PID="${_live:-0}" FAKE_LEDGER_FIXTURE=mixed FAKE_LEDGER_ARGV="$_argv" \
    timeout 60 bash "$SELF" --in-flight 2>&1)" || INFL_RC=$?
  _rec="$(cat "$_argv" 2>/dev/null)"
  case " $_rec " in
    *" --n 400 "*) ok "in-flight: with neither --n nor the env, the window is the documented 400" ;;
    *) bad "in-flight-default-400: the ledger was invoked as '${_rec:-<never>}' — the default window changed (#305)" ;;
  esac
  # (e) A BOGUS --n IS REFUSED, not silently ignored. The old arm printed the
  # table rc 0, so a caller who typo'd the window got an answer about a DIFFERENT
  # window and no way to tell. rc 2 is the usage contract, and the ledger must
  # not have been reached at all.
  _infl_with_argv --in-flight --n BOGUS
  check_rc "in-flight-n-bogus-rejected" "$INFL_RC" 2
  case "$INFL_OUT" in
    *"positive integer"*) ok "in-flight: a bogus --n names itself and the expected shape" ;;
    *) bad "in-flight-n-bogus-message: got '$INFL_OUT'" ;;
  esac
  if [ -s "$_argv" ]; then bad "in-flight-n-bogus-never-reaches-ledger: the ledger was invoked as '$(cat "$_argv")' despite a bogus window"; else ok "in-flight: a bogus --n never reaches the ledger"; fi
  _infl_with_argv --in-flight --n 0
  check_rc "in-flight-n-zero-rejected" "$INFL_RC" 2
  _infl_with_argv --in-flight --n
  check_rc "in-flight-n-missing-value-rejected" "$INFL_RC" 2
  # (f) --n WITHOUT its verb is refused rather than accepted-and-ignored: an
  # inert knob is indistinguishable from an honoured one (the #63 class).
  # THE MESSAGE IS THE ASSERTION, not the rc: a bare `--n 7` also exits 2 from
  # `--sha required`, so an rc-only leg stays GREEN when the orphan-`--n` guard
  # is deleted (measured: mutant D — guard removed — passed 618/618). Assert the
  # refusal NAMES the flag, which only the guard can do.
  _infl_with_argv --n 7
  check_rc "in-flight-n-without-verb-rejected" "$INFL_RC" 2
  case "$INFL_OUT" in
    *"--n"*"only applies to --in-flight"*) ok "in-flight: --n without --in-flight is REFUSED BY NAME, not by an unrelated missing-arg die" ;;
    *) bad "in-flight-n-without-verb-message: got '$INFL_OUT' — the orphan --n was not refused by the guard (an rc 2 from '--sha required' would look identical)" ;;
  esac
  if [ -s "$_argv" ]; then bad "in-flight-n-without-verb-never-reaches-ledger: the ledger was invoked as '$(cat "$_argv")'"; else ok "in-flight: an orphan --n never reaches the ledger"; fi
  # POSITIVE CONTROL for (a)-(f): the same scan must FIRE on a line that carries
  # --full and a wrong window, or "no --full found" above is vacuous.
  _rec="events --kind shipchain --n 400 --full --json"
  case " $_rec " in *" --full "*) ok "in-flight-argv-scan-control: the scan DOES see a --full when one is present" ;; *) bad "in-flight-argv-scan-control: the scan cannot see --full, so (b) proves nothing" ;; esac
  case " $_rec " in *" --n 7 "*) bad "in-flight-argv-window-control: the window scan matched 7 in a 400-row line" ;; *) ok "in-flight-argv-window-control: the window scan does NOT match 7 in a 400-row line" ;; esac
  # ==== #361 E1: `oc-ship --status`, the ONE-COMMAND facade ==================
  # The defect: answering "what is the ship journal state" took four commands
  # from three tools in three dialects, two of which describe the SAME chains in
  # DIFFERENT words. These legs pin the facade as a COMPOSER over the two readers
  # that already own the reading, and pin the three properties that make it safe
  # to hand an operator: it reads the FIXTURE not the fleet, it WRITES NOTHING,
  # and a reader failure is never dressed as a clean answer.
  #
  # HELP IS A TESTED SURFACE (#246's lesson, applied here): a verb nobody can
  # discover does not exist for its users. Two legs, synopsis AND flag block --
  # a tool can grow a bare synopsis mention while the flag stays undocumented.
  _st_help="$(OC_SHIPCHAIN_IMPL=0 bash "$SELF" --help 2>/dev/null)"
  case "$_st_help" in *"oc-ship --status"*) ok "help-lists-status-synopsis" ;;
                       *) bad "help-lists-status-synopsis" ;; esac
  case "$_st_help" in *"--status [--n <rows>]  ONE answer"*)
                        ok "help-documents-status-flag" ;;
                       *) bad "help-documents-status-flag" ;; esac

  # THE STUB READERS. Both record their own ARGV, because a stub that ignores
  # its arguments cannot tell "the facade passed --apply" from "the facade passed
  # nothing" -- and the READ-ONLY property is precisely an argv claim. That is
  # the same reasoning the ledger stub above records FAKE_LEDGER_ARGV for.
  mkdir -p "$T/statustools"
  cat > "$T/statustools/watch" <<'EOF'
#!/usr/bin/env bash
[ -n "${STUB_ARGV:-}" ] && printf '%s\n' "$*" >> "$STUB_ARGV"
case "${STUB_WATCH_MODE:-ok}" in
  fail) echo 'watch exploded' >&2; exit 2 ;;
  noshape) printf '{"chains":[]}\n'; exit 0 ;;   # no "summary" -> stale reader
  *)
    cat <<JSON
{"summary":"watch: chains=3 running=1 stale=1 terminal=1 unknown=0 gaps=2 inflight=1",
 "gaps":2,"in_flight":1,
 "counts":{"chains":3,"running":1,"stale":1,"terminal":1,"unknown":0},
 "chains":[
  {"chain":"CHAIN-run-1","issue":"42","sha":"aaaa1111","pid":"424242","last":"LEG4","at":"2026-12-14T01:00:00Z","state":"RUNNING","why":"-"},
  {"chain":"CHAIN-stale-1","issue":"7","sha":"bbbb2222","pid":"999999","last":"LEG2","at":"2026-12-14T00:10:00Z","state":"STALE","why":"pid-dead"},
  {"chain":"CHAIN-term-1","issue":"-","sha":"cccc3333","pid":"-","last":"DONE","at":"2026-12-13T20:00:00Z","state":"TERMINAL","why":"-"}]}
JSON
    ;;
esac
EOF
  cat > "$T/statustools/reconcile" <<'EOF'
#!/usr/bin/env bash
[ -n "${STUB_ARGV:-}" ] && printf '%s\n' "$*" >> "$STUB_ARGV"
case "${STUB_REC_MODE:-ok}" in
  fail) echo 'reconciler exploded' >&2; exit 1 ;;
  noshape) printf '{"journal":"x"}\n'; exit 0 ;;   # no chains_total -> stale
  *)
    cat <<JSON
{"journal":"/fixture/events.jsonl","deployed_marker":"deadbeef","chains_total":11,
 "chains_landed":9,"counts":{"GAP":1,"OK_OWN_SWAP":8},
 "gaps":[{"chain":"CHAIN-gap-1","landed":"eeee4444","detail":"NOT on fork main -- landed, then dropped by a later rewrite","verdict":"GAP"}],
 "terminal_row_rate":0.9091,"coverage_write":null}
JSON
    ;;
esac
EOF
  chmod +x "$T/statustools/watch" "$T/statustools/reconcile"
  _st_argv="$T/status-argv.log"

  _st_run() { # <watch-mode> <rec-mode> [extra args...] -> ST_RC, ST_OUT
    : > "$_st_argv"
    ST_RC=0
    ST_OUT="$(OC_SHIPCHAIN_IMPL=0 \
      OC_SHIP_STATUS_WATCH="$T/statustools/watch" \
      OC_SHIP_STATUS_RECONCILE="$T/statustools/reconcile" \
      STUB_ARGV="$_st_argv" STUB_WATCH_MODE="$1" STUB_REC_MODE="$2" \
      timeout 60 bash "$SELF" --status "${@:3}" 2>&1)" || ST_RC=$?
  }

  _st_run ok ok
  check_rc "status-exit" "$ST_RC" 0
  # THE CENSUS IS VERBATIM. Not re-counted, not re-worded: the facade prints the
  # reader's own summary string, which is what keeps the liveness rule (`kill -0`,
  # no pid -> UNKNOWN never RUNNING) in the ONE place it is implemented. A facade
  # that recomputed it would be the fourth dialect this issue names.
  case "$ST_OUT" in
    *"watch: chains=3 running=1 stale=1 terminal=1 unknown=0 gaps=2 inflight=1"*)
      ok "status-prints-the-census-summary-verbatim" ;;
    *) bad "status-census-verbatim: got '$(printf '%s' "$ST_OUT" | head -2 | tr '\n' ' ')'" ;;
  esac
  # THE JOURNAL IDENTITY, from the OTHER reader, on its own line.
  case "$ST_OUT" in
    *"events=11"*"landed=9"*) ok "status-prints-journal-events-and-landed" ;;
    *) bad "status-journal-line: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  case "$ST_OUT" in
    *"terminal-row-rate=0.9091"*) ok "status-prints-the-terminal-row-rate" ;;
    *) bad "status-terminal-row-rate: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  # A GAP IS PRINTED AS A ROW, not folded into a count. It is the one verdict in
  # this whole surface meaning a chain reported success and production does not
  # have it; burying it in `gaps=1` is the false-clean this file exists to kill.
  case "$ST_OUT" in
    *"CHAIN-gap-1"*"dropped by a later rewrite"*) ok "status-names-each-gap-and-why" ;;
    *) bad "status-gap-row: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  # ...and the ACTIONABLE chains are listed while the terminal one is NOT: 47
  # historical rows under a one-line verdict is how the verdict stops being read.
  case "$ST_OUT" in
    *"CHAIN-run-1"*) ok "status-lists-a-RUNNING-chain" ;;
    *) bad "status-running-row: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  case "$ST_OUT" in
    *"CHAIN-stale-1"*) ok "status-lists-a-STALE-chain (a class --in-flight has no word for)" ;;
    *) bad "status-stale-row: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  case "$ST_OUT" in
    *"CHAIN-term-1"*) bad "status-omits-terminal-rows: a TERMINAL chain was listed as needing attention" ;;
    *) ok "status-omits-terminal-rows: terminal chains are not listed as actionable" ;;
  esac
  # POSITIVE CONTROL FOR HERMETICITY: the live census holds 47 chains and the
  # stub holds 3. If the fixture leaked to the fleet, `chains=3` cannot appear.
  case "$ST_OUT" in
    *"chains=47"*) bad "status-hermetic: the facade read the LIVE fleet census, not the stub" ;;
    *) ok "status-hermetic: reads the fixture readers, not the fleet" ;;
  esac

  # READ-ONLY IS AN ARGV CLAIM, and it is the property an operator's trust rests
  # on: a status verb that stamps, wakes or writes is a status verb that changes
  # the thing it reports. `--apply` is what makes oc-ship-watch write, and
  # `--write-coverage` is what makes the reconciler write; the facade must pass
  # NEITHER, and must pass no other write-ish flag either.
  _st_wa="$(grep -c -- '--apply' "$_st_argv" 2>/dev/null || true)"
  _st_wc="$(grep -c -- '--write-coverage' "$_st_argv" 2>/dev/null || true)"
  if [ "${_st_wa:-0}" = "0" ] && [ "${_st_wc:-0}" = "0" ]; then
    ok "status-writes-nothing: neither --apply nor --write-coverage reaches a reader"
  else
    bad "status-writes-nothing: argv was '$(tr '\n' ';' < "$_st_argv")' — the facade armed a write"
  fi
  # ...and the CENSUS was asked for its JSON, which is the only mode the facade
  # can parse. Scoped to the census reader's OWN line: an unscoped grep over the
  # whole argv log is VACUOUS here, because the reconciler's line always carries
  # --json -- measured, mutant A (census --json dropped) left an unscoped leg
  # green and only the --n leg caught it. A leg that cannot fail is not a leg.
  _st_cjson="$(head -1 "$_st_argv" 2>/dev/null)"
  case "$_st_cjson" in
    *"--json"*) ok "status-asks-the-census-for-json" ;;
    *) bad "status-census-json: the census reader was invoked as '${_st_cjson:-<never>}' — a human table would reach a machine path" ;;
  esac

  # `--n` RIDES THROUGH. The facade answers the same windowed question as
  # `--in-flight`; a status verb that dropped the caller's window would be the
  # #305 inert-knob defect rebuilt in a new verb.
  _st_run ok ok --n 7
  check_rc "status-n-exit" "$ST_RC" 0
  # GREP THE FILE, not a " $rec " scan: this log holds TWO lines (the census
  # reader's and the reconciler's), so a scan wrapped in spaces spans the newline
  # and can never match — measured, it reddened on a facade that DID pass --n.
  if grep -q -- '--n 7' "$_st_argv" 2>/dev/null; then
    ok "status: --n 7 reaches the census reader"
  else
    bad "status-n-passthrough: readers were invoked as '$(tr '\n' ';' < "$_st_argv" 2>/dev/null)' — the caller's window was dropped"
  fi
  # ...and it must reach the CENSUS reader specifically: the reconciler takes no
  # --n, so a facade that forwarded it there would be handing a flag to a tool
  # that will refuse it.
  _st_wline="$(grep -- '--json' "$_st_argv" 2>/dev/null | head -1)"
  case "$_st_wline" in
    *"--n 7"*) ok "status: the window goes to the CENSUS reader, which is the one that windows" ;;
    *) bad "status-n-wrong-reader: the census reader was invoked as '${_st_wline:-<never>}'" ;;
  esac

  # A READER THAT FAILS IS NEVER DRESSED AS AN ANSWER. rc 2 in both directions,
  # and each message NAMES which reader died: "the census is unavailable" and
  # "the journal is unavailable" send an operator to different places, so a
  # shared message would be a diagnosis that fits neither.
  _st_run fail ok
  check_rc "status-census-fail-rc2" "$ST_RC" 2
  case "$ST_OUT" in
    *"census"*"UNAVAILABLE"*) ok "status-census-failure-names-the-census" ;;
    *) bad "status-census-failure-message: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  # THE DISCLAIMER IS THE ASSERTION. A bare "does not contain 'nothing is
  # shipping'" leg is wrong in both directions: the phrase legitimately appears
  # inside the tool's own `this is NOT "nothing is shipping"` refusal, and a
  # message that said nothing at all would pass it vacuously. What must hold is
  # that the conflation is REFUSED BY NAME, so the negation is what is pinned.
  case "$ST_OUT" in
    *'this is NOT "nothing is shipping"'*) ok "status-census-fail-refuses-the-conflation-by-name" ;;
    *) bad "status-census-fail-not-an-answer: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')' — a read failure was not explicitly distinguished from an empty census" ;;
  esac
  _st_run ok fail
  check_rc "status-journal-fail-rc2" "$ST_RC" 2
  case "$ST_OUT" in
    *"journal"*"UNAVAILABLE"*) ok "status-journal-failure-names-the-journal" ;;
    *) bad "status-journal-failure-message: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  case "$ST_OUT" in
    *'this is NOT "nothing landed"'*) ok "status-journal-fail-refuses-the-conflation-by-name" ;;
    *) bad "status-journal-fail-not-an-answer: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')' — a read failure was not explicitly distinguished from an empty journal" ;;
  esac
  # AN ABSENT READER IS ALSO rc 2, and is distinguishable from a failing one:
  # "not found" means the install is broken, "failed rc=N" means it ran and
  # refused. Both are refusals, neither is an answer.
  ST_RC=0
  ST_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_STATUS_WATCH="$T/no-such-watch" \
    OC_SHIP_STATUS_RECONCILE="$T/statustools/reconcile" \
    timeout 60 bash "$SELF" --status 2>&1)" || ST_RC=$?
  check_rc "status-absent-census-rc2" "$ST_RC" 2
  case "$ST_OUT" in *"NOT FOUND"*) ok "status-absent-census-says-not-found" ;; *) bad "status-absent-census-message: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;; esac
  ST_RC=0
  ST_OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIP_STATUS_WATCH="$T/statustools/watch" \
    OC_SHIP_STATUS_RECONCILE="$T/no-such-rec" \
    timeout 60 bash "$SELF" --status 2>&1)" || ST_RC=$?
  check_rc "status-absent-journal-rc2" "$ST_RC" 2
  case "$ST_OUT" in *"NOT FOUND"*) ok "status-absent-journal-says-not-found" ;; *) bad "status-absent-journal-message: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;; esac
  # A SHAPE CHANGE IS A REFUSAL, not "no chains". Every tool in this surface was
  # built because a shape change read as absence costs a lane hours; the facade
  # inherits that rule rather than re-learning it.
  _st_run noshape ok
  check_rc "status-census-shape-change-rc2" "$ST_RC" 2
  case "$ST_OUT" in
    *"no \"summary\""*|*"no summary"*) ok "status-census-shape-change-names-the-missing-key" ;;
    *) bad "status-census-shape-message: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac
  _st_run ok noshape
  check_rc "status-journal-shape-change-rc2" "$ST_RC" 2
  case "$ST_OUT" in
    *"chains_total"*) ok "status-journal-shape-change-names-the-missing-key" ;;
    *) bad "status-journal-shape-message: got '$(printf '%s' "$ST_OUT" | tr '\n' ' ')'" ;;
  esac

  # THE ORPHAN `--n` NOW NAMES BOTH VERBS. Pre-E1 it named only --in-flight, and
  # the refusal is asserted by MESSAGE because a bare `--n 7` also exits 2 from
  # `--sha required` — an rc-only leg stays green when the guard is deleted.
  ST_RC=0
  ST_OUT="$(OC_SHIPCHAIN_IMPL=0 timeout 60 bash "$SELF" --n 7 2>&1)" || ST_RC=$?
  check_rc "status-orphan-n-rejected" "$ST_RC" 2
  case "$ST_OUT" in
    *"--status"*) ok "status: an orphan --n names --status as a verb that accepts it" ;;
    *) bad "status-orphan-n-message: got '$ST_OUT' — the guard still names only --in-flight" ;;
  esac
  # THE START ROW must carry issue= and pid= — the fixture above can only prove
  # the READER works; this proves the WRITER stamps them, and it reads the real
  # chain's own journal rather than the tool's text.
  # A FRESH commit on its own branch, not $FSHA. $FSHA was shipped by the
  # full-chain arm at the top of this battery, so re-shipping it dies rc 5
  # ALREADY-LANDED at LEG3 — a true verdict about the FIXTURE, not about the
  # START row this leg exists to inspect. START is stamped before LEG1, so the
  # row is there either way; the fresh sha just lets the chain reach a normal
  # end instead of failing on a fixture already in origin/main.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" checkout -qb feat-inflight
  echo inflight > "$T/clone/inflight.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm 'inflight-start-row' --trailer "Session-Id: $FIXTURE_SESSION"
  _IFSHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q origin feat-inflight
  git -C "$T/clone" checkout -q main
  rm -f "$T/journal.log"
  RC=0; OUT="$(run_chain --sha "$_IFSHA" --branch feat-inflight --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "in-flight-start-row-chain" "$RC" 0
  if [ "$RC" -ne 0 ]; then
    printf '  in-flight-start-row-chain rc=%s: %s\n' "$RC" "$(printf '%s' "$OUT" | tail -3 | tr '\n' ' ')"
  fi
  if grep -qE 'START .*issue=42( |$)' "$T/journal.log" 2>/dev/null \
     && grep -qE 'START .*pid=[0-9]+( |$)' "$T/journal.log" 2>/dev/null; then
    ok "in-flight: the START row carries issue= and pid="
  else bad "in-flight-start-row-fields: $(grep 'START' "$T/journal.log" 2>/dev/null | head -1)"; fi
  # NEGATIVE CONTROL for the two greps above: a row WITHOUT them must not match,
  # or the assertion would pass on any row at all (e.g. a regex matching empty).
  if printf '[CHAIN-x] START sha=aaaa branch=feat priority=low\n' \
     | grep -qE 'START .*issue=42( |$)'; then
    bad "in-flight-start-row-control: the issue grep matches a row with no issue="
  else ok "in-flight-start-row-control: the issue grep does NOT match a row without it"; fi

  # ---- THE RETIRED LANDING VERB (owner order 2026-12-06) --------------------
  # `--sha S --branch B` without --dry-run ran the whole landing chain. It is
  # now REFUSED rc 2, and the refusal must be proven in BOTH directions: the
  # acting form refuses, and the blessed survivors (the --dry-run rehearsal and
  # the fixture children this whole suite drives) still run. A leg that only
  # asserted the refusal would pass on a guard that refused EVERYTHING, which
  # is how a fence turns into an outage.
  #
  # HERMETICITY, AND IT BIT THIS LEG ON ITS FIRST RUN: the guard exempts
  # OC_SHIPCHAIN_SELFTEST=1 (that is how the suite's 151 fixture children keep
  # driving the real chain), and the suite EXPORTS it — so a child inherits the
  # exemption and the "must refuse" arm ran a REAL CHAIN instead, hanging the
  # suite past its 600s window. The arm therefore clears the marker EXPLICITLY
  # for this child only, and points OC_FORK_REPO at a path that does not exist:
  # if the guard ever disappears, the child dies rc 3 at pre-flight instead of
  # shipping, so the leg reddens without touching production.
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIPCHAIN_SELFTEST=0 OC_FORK_REPO="$T/no-such-fork" \
      OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
      OC_DEPLOY_STATE_DIR="$T/state" \
      bash "$SELF" --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "retired-landing-verb-refused" "$RC" 2
  case "$OUT" in
    *"THE LANDING VERB IS RETIRED"*) ok "retired-landing-verb-names-the-replacement" ;;
    *) bad "retired-landing-verb-names-the-replacement: $(printf '%s' "$OUT" | head -1)" ;;
  esac
  # The message must name the verb to USE, not only the one that died: a fence
  # that leaves the caller with no next step converts a defect into a stall.
  case "$OUT" in
    *"--from-main"*) ok "retired-landing-verb-points-at-from-main" ;;
    *) bad "retired-landing-verb-points-at-from-main" ;;
  esac
  # D6: the fence must name the SANCTIONED landing verb, not a bare ff-push.
  # `oc-land` has been THE landing verb since 23b75b5de (2026-12-03), three
  # days BEFORE this fence was written (92651b0b1, 2026-12-06), yet the die
  # prescribed `git push origin <sha>:main` -- a path with no patch-identity
  # audit, no carried gate verdict and no TRUNK-MOVED re-run affordance. A
  # lane obeying it lands ungated, which is the exact failure oc-land exists
  # to prevent. Both directions are asserted: oc-land is NAMED, and the bare
  # push is GONE (an implementation naming both would still mislead).
  case "$OUT" in
    *"oc-land --sha"*) ok "retired-landing-verb-names-oc-land" ;;
    *) bad "retired-landing-verb-names-oc-land: the fence does not prescribe oc-land" ;;
  esac
  case "$OUT" in
    *"git push origin"*) bad "retired-landing-verb-does-not-prescribe-bare-push: the fence still tells the caller to ff-push by hand" ;;
    *) ok "retired-landing-verb-does-not-prescribe-bare-push" ;;
  esac
  # NEGATIVE CONTROL: the SAME invocation with --dry-run must PASS THE FENCE.
  # The assertion is deliberately about the FENCE, not about the rehearsal's
  # own exit code: the dry path still runs the real pre-flights (fork checkout
  # on main, branch on the remote, sha resolvable), so its rc depends on
  # whatever branch state earlier fixture legs left the clone in — asserting a
  # code there tests the fixture's bookkeeping, not the guard. Measured on the
  # first run: the arm failed with rc 2/3 for exactly that reason while the
  # fence was working. What must be true is that the refusal did NOT fire.
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_SHIPCHAIN_SELFTEST=0 OC_FORK_REPO="$T/clone" \
      OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
      OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      OC_SHIPCHAIN_NO_WAKE=1 \
      bash "$SELF" --sha "$FSHA" --branch feat --dry-run 2>&1)" || RC=$?
  case "$OUT" in
    *"THE LANDING VERB IS RETIRED"*)
      bad "retired-landing-verb-dry-run-exempt: the fence caught the blessed --dry-run rehearsal" ;;
    *) ok "retired-landing-verb-dry-run-exempt: --dry-run passes the fence (rc=$RC)" ;;
  esac

  # ---------------------------------------------------------------------
  # 404. DEFECT A ON THE CONSUMER SIDE: LEG5 must not confirm a swap the marker
  #      has not verified, and the legacy-compat promise must hold END TO END.
  #
  #      The product edits are: oc-swap writes `"verified":false` at seq 7 and
  #      flips it true after post-verify (non-drill GREEN); oc-status reports
  #      `deployed.verified`; leg5_read_deployed_sha returns the sha ONLY when
  #      that bool is true. The three states a reader can meet are DIFFERENT
  #      FACTS and each has an arm here:
  #        (a) verified:false -> leg5 prints NOTHING (the swap is in flight: the
  #            sha is installed but post-verify has not confirmed it, which is
  #            the whole window #404 is about)
  #        (b) legacy meta, NO `verified` key -> leg5 DOES confirm. oc-status
  #            reads a keyless meta as true (no pre-#404 writer ever emitted a
  #            half-state), and that compat rule is only worth anything if it
  #            survives the consumer — a reader-side promise leg5 ignores is
  #            decoration.
  #        (c) verified:true -> confirms (the positive control: without it, an
  #            arm that never returns a sha for any input would pass (a)+(b)).
  #
  #      This drives the REAL oc-status binary and the REAL leg5_read_deployed_sha
  #      extracted from the file under test — no re-implemented reader, so a
  #      regression in either half reddens here. OC_DEPLOY_STATE_DIR is
  #      fixture-local, so no box state is read.
  # ---------------------------------------------------------------------
  sed -n '/^leg5_read_deployed_sha()/,/^}/p' "$SELF" > "$T/d404-l5.sh"
  if [ ! -s "$T/d404-l5.sh" ]; then
    bad "404-extract: leg5_read_deployed_sha not found in \$SELF"
  else
    cat > "$T/d404-probe.sh" <<'D404PROBE'
#!/usr/bin/env bash
# $1 = extracted leg5_read_deployed_sha; reads the fixture state dir from env.
set -u
. "$1"
FORK_REPO="$D404_FORK_REPO"
STATUS_BIN="$D404_STATUS_BIN"
leg5_read_deployed_sha
D404PROBE
    _d404sha="1111111111111111111111111111111111111111"
    _d404() { # <arm> <meta-json|""> -> stdout of the real leg5 reader
      local arm="$1" meta="${2:-}" sd="$T/d404-$1"
      rm -rf "$sd"; mkdir -p "$sd"
      printf '%s\n' "$_d404sha" > "$sd/deployed.sha"
      [ -n "$meta" ] && printf '%s\n' "$meta" > "$sd/deployed.meta.json"
      D404_FORK_REPO="$T/clone" D404_STATUS_BIN="$TOOLS_DIR/ship/oc-status" \
        OC_DEPLOY_STATE_DIR="$sd" OC_TOOLS_NOLOG=1 NOTIFY_SESSION= \
        bash "$T/d404-probe.sh" "$T/d404-l5.sh" 2>/dev/null
    }
    _d404_unv='{"sha":"1111111111111111111111111111111111111111","run_id":999,"artifact_sha256":"aa","features":"telegram","swapped_at":"2026-09-11T12:00:00Z","auth":"auto-swap","prev_sha":"none","verified":false}'
    _d404_legacy='{"sha":"1111111111111111111111111111111111111111","run_id":999,"artifact_sha256":"aa","features":"telegram","swapped_at":"2026-09-11T12:00:00Z","auth":"auto-swap","prev_sha":"none"}'
    _d404_ver='{"sha":"1111111111111111111111111111111111111111","run_id":999,"artifact_sha256":"aa","features":"telegram","swapped_at":"2026-09-11T12:00:00Z","auth":"auto-swap","prev_sha":"none","verified":true}'

    # (a) unverified: LEG5 must NOT confirm.
    _got="$(_d404 unv "$_d404_unv")"
    [ -z "$_got" ] && ok "404-a1-leg5-does-not-confirm-unverified" \
      || bad "404-a1-leg5-does-not-confirm-unverified: leg5 returned '$_got' for a verified:false meta — the swap is still in flight"
    # (b) legacy (no `verified` key): the compat rule must survive the consumer.
    _got="$(_d404 legacy "$_d404_legacy")"
    [ "$_got" = "$_d404sha" ] && ok "404-a4-legacy-meta-still-confirms-through-leg5" \
      || bad "404-a4-legacy-meta-still-confirms-through-leg5: got '$_got' — a pre-#404 meta no longer confirms, which strands every existing deployment"
    # (c) POSITIVE CONTROL: a verified meta confirms. Without this, (a) and (b)
    #     would both pass on a reader that never returns anything.
    _got="$(_d404 ver "$_d404_ver")"
    [ "$_got" = "$_d404sha" ] && ok "404-a2-verified-meta-confirms" \
      || bad "404-a2-verified-meta-confirms: got '$_got' — the verified path does not confirm, so (a)/(b) prove nothing"
    # MUTATION CONTROL: neuter the verified gate in a copy of the reader (accept
    # any sha, as the pre-#404 read did) and (a) must redden — i.e. the arm
    # above is not vacuous.
    sed 's@if (\.deployed\.verified == true) then (\.deployed\.sha // empty) else empty end@.deployed.sha // empty@' \
      "$T/d404-l5.sh" > "$T/d404-l5-neuter.sh" 2>/dev/null || true
    if cmp -s "$T/d404-l5.sh" "$T/d404-l5-neuter.sh"; then
      bad "404-m5: the sed matched NOTHING (the leg5 mutation control is vacuous)"
    else
      _got="$(D404_FORK_REPO="$T/clone" D404_STATUS_BIN="$TOOLS_DIR/ship/oc-status" \
        OC_DEPLOY_STATE_DIR="$T/d404-unv" OC_TOOLS_NOLOG=1 NOTIFY_SESSION= \
        bash "$T/d404-probe.sh" "$T/d404-l5-neuter.sh" 2>/dev/null)"
      [ "$_got" = "$_d404sha" ] && ok "404-m5-neutered-gate-confirms-unverified (arm (a) reddens)" \
        || bad "404-m5: neutering the gate did NOT make the reader confirm an unverified meta — arm (a) cannot redden"
    fi
    # the fixture must be REACHED: if oc-status emitted no `verified` key at all
    # the (c) control would already fail, but assert the JSON shape directly so
    # a reader-side regression names itself instead of surfacing as a leg5 miss.
    _js="$(OC_DEPLOY_STATE_DIR="$T/d404-unv" OC_TOOLS_NOLOG=1 "$TOOLS_DIR/ship/oc-status" status --json 2>/dev/null)"
    printf '%s' "$_js" | jq -e '.deployed.verified == false' >/dev/null 2>&1 \
      && ok "404-a1-oc-status-json-carries-verified-false" \
      || bad "404-a1-oc-status-json-carries-verified-false: $_js"
  fi
  # ---- factory #457: AN EDITOR MAY NOT ARM A SHIP CHAIN --------------------
  # The guard sits BEFORE the cgroup detach (oc-ship :23xx) because that
  # re-exec's systemd service drops the caller's exported env — a guard after
  # it would read OPENCRABS_SESSION_ID as unset in the exact production shape
  # it exists to police. It keys on OPENCRABS_SESSION_ID (the ARMING process),
  # NEVER on OC_ACTOR, which ship_chain_default_actor derives from the shipped
  # sha's Session-Id trailer — the AUTHORING EDITOR, on 393 measured chains.
  #
  # Every leg hands the role lookup its OWN fixture roster through the seam
  # OC_SHIPCHAIN_ROSTER_TOOLS, so the verdict cannot depend on the host's live
  # roster. The suite also exports OC_SHIPCHAIN_SELFTEST=1 globally, which is
  # the second hermeticity seam: with no fixture the answer is `unknown`
  # (disclosed, never refused), which is what keeps the other ~139
  # `--from-main` fixture chains green.
  _r457="$(mktemp -d)"
  # a two-line TSV stub in the shape `oc-ledger roster` prints (uuid TAB role
  # TAB topic TAB feature TAB ack). The seam takes an EXECUTABLE PATH, so the
  # guard's real call is exercised verbatim — only the roster behind it is a
  # fixture.
  printf '%s\teditor\t-\t-\t-\n%s\tshipper\t-\t-\t-\n' "$FIXTURE_SESSION" "$LEG_UUID" > "$_r457/rows.tsv"
  {
    printf '#!/usr/bin/env bash\n'
    printf '[ "${1:-}" = "roster" ] || exit 0\n'
    printf 'cat %s\n' "$_r457/rows.tsv"
  } > "$_r457/led-roster"
  chmod +x "$_r457/led-roster"
  _R457="$(fm_land)"
  # (1) POSITIVE CONTROL: the SHIPPER arms and the chain RUNS. Without this a
  #     guard that refused EVERY arm would pass the editor leg below.
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_ROSTER_TOOLS="$_r457/led-roster" \
    run_chain --from-main "$_R457" --dry-run 2>&1)" || RC=$?
  check_rc "457-shipper-arm-is-allowed" "$RC" 0
  case "$OUT" in *"role check skipped"*) bad "457-shipper-arm-does-not-disclose-a-skip: the fixture roster named this lane, so a skip is a broken lookup" ;; *) ok "457-shipper-arm-does-not-disclose-a-skip" ;; esac
  # (2) THE DEFECT: the EDITOR arms and is refused rc 3 BEFORE any dispatch.
  rm -f "$T/prchecks.log"
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$FIXTURE_SESSION" OC_SHIPCHAIN_ROSTER_TOOLS="$_r457/led-roster" \
    run_chain --from-main "$_R457" --dry-run 2>&1)" || RC=$?
  check_rc "457-editor-arm-is-refused" "$RC" 3
  case "$OUT" in *"ARM REFUSED"*) ok "457-refusal-names-itself" ;; *) bad "457-refusal-names-itself: $OUT" ;; esac
  # The refusal must name the HAND-BACK, not merely deny: the remedy is a verb
  # the lane may call. Both halves asserted — the editor's own verb, and the
  # fact that the ship belongs to someone else.
  case "$OUT" in *"oc-land"*) ok "457-refusal-names-the-land-verb" ;; *) bad "457-refusal-names-the-land-verb: $OUT" ;; esac
  case "$OUT" in *"SHIPPER"*) ok "457-refusal-names-the-shipper" ;; *) bad "457-refusal-names-the-shipper: $OUT" ;; esac
  case "$OUT" in *"Phase 5"*) ok "457-refusal-cites-phase-5" ;; *) bad "457-refusal-cites-phase-5: $OUT" ;; esac
  # DISCRIMINATION: this is a NEW cause inside the EXISTING rc-3 precondition
  # class, not one of the two rc-3 guards already here wearing a different hat.
  case "$OUT" in *"FREEZE"*) bad "457-refusal-is-not-the-freeze-guard" ;; *) ok "457-refusal-is-not-the-freeze-guard" ;; esac
  case "$OUT" in *"systemd user bus"*) bad "457-refusal-is-not-the-bus-guard" ;; *) ok "457-refusal-is-not-the-bus-guard" ;; esac
  # Nothing was dispatched: the refusal is an ARM-TIME precondition, so the
  # gate must never have been asked (same shape as the freeze arms).
  [ -s "$T/prchecks.log" ] && bad "457-refusal-dispatched-nothing" || ok "457-refusal-dispatched-nothing"
  # (3) UNMEASURABLE IS NOT CLEAN: a roster that cannot name the lane — the
  #     guard answers `unknown`, the arm PROCEEDS, and the skip is DISCLOSED.
  #     A lane the roster cannot name must NOT be refused: every cron-armed
  #     chain on this box is unrostered, and refusing them would take out the
  #     whole ship cadence.
  RC=0; OUT="$(OC_SHIPCHAIN_ROSTER_TOOLS="/nonexistent-ledger-for-457" \
    OPENCRABS_SESSION_ID="$FIXTURE_SESSION" \
    run_chain --from-main "$_R457" --dry-run 2>&1)" || RC=$?
  check_rc "457-unrostered-lane-is-not-refused" "$RC" 0
  case "$OUT" in *"unmeasurable, not clean"*) ok "457-unrostered-arm-discloses-the-skip" ;; *) bad "457-unrostered-arm-discloses-the-skip: $OUT" ;; esac
  # (4) NO AMBIENT READ: with OPENCRABS_SESSION_ID unset the check cannot know
  #     who armed it, so it discloses rather than guessing from OC_ACTOR (the
  #     AUTHOR, not the armer) or from the sha's Session-Id trailer.
  #     NOTE the unset happens INSIDE a subshell, never via `env -u`: env execs
  #     a BINARY, so `env -u X run_chain` would be a no-op rather than a
  #     function call (measured — the suite's own note at :1917).
  RC=0; OUT="$( unset OPENCRABS_SESSION_ID; export OC_SHIPCHAIN_ROSTER_TOOLS="$_r457/led-roster"; \
    run_chain --from-main "$_R457" --dry-run 2>&1 )" || RC=$?
  check_rc "457-no-session-id-is-not-refused" "$RC" 0
  case "$OUT" in *"<unset>"*) ok "457-no-session-id-names-it-unset" ;; *) bad "457-no-session-id-names-it-unset: $OUT" ;; esac
  # (5) THE CASE-INSENSITIVE ROLE: the live roster carries a row whose role is
  #     `EDITOR` in caps (measured: 47 editor + 1 EDITOR). A guard comparing the
  #     raw string would let that lane arm a chain.
  printf '%s\tEDITOR\t-\t-\t-\n' "$FIXTURE_SESSION" > "$_r457/rows.tsv"
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$FIXTURE_SESSION" OC_SHIPCHAIN_ROSTER_TOOLS="$_r457/led-roster" \
    run_chain --from-main "$_R457" --dry-run 2>&1)" || RC=$?
  check_rc "457-caps-EDITOR-is-refused-too" "$RC" 3
  # (6) THE REAL PROVIDER, not only the stub. Legs (1)-(5) hand the guard a
  #     two-line TSV, so they prove the SEAM wires up but say nothing about
  #     whether the shipped `oc-ledger roster` is genuinely readable at the
  #     moment the guard asks. This leg points the seam at the REAL
  #     $TOOLS_DIR/state/oc-ledger over a FIXTURE ledger (a parseable
  #     events.jsonl + a workers.json enrolling an editor) — hermetic, because
  #     the ledger under the real tool is ours, and it still reads the host
  #     only in the way production does.
  #     A first draft pointed this at the LIVE roster and failed rc 0: the
  #     chain's OC_DEPLOY_STATE_DIR is the fixture state, so the live uuid was
  #     simply not on the ledger the real tool was handed — the guard answered
  #     `unknown` and disclosed, exactly as designed. The leg was wrong, not
  #     the guard, and the fix was to give the real tool a ledger that HAS
  #     the row.
  _r457_st="$_r457/state"
  mkdir -p "$_r457_st"
  printf '{"n":1,"t":"2026-12-30T00:00:00Z","by":"seed","kind":"note","what":"seed"}\n' > "$_r457_st/events.jsonl"
  printf '{"workers":[{"uuid":"%s","role":"editor","state":"ACTIVE"}]}\n' "$FIXTURE_SESSION" > "$_r457_st/workers.json"
  # the real tool answers directly, before the chain runs: if this is not rc 0
  # with our row, the arm below cannot mean what it claims.
  _r457_row="$(OC_NO_FLOODGUARD=1 OC_DEPLOY_STATE_DIR="$_r457_st" \
    "$TOOLS_DIR/state/oc-ledger" roster 2>/dev/null | awk -v u="$FIXTURE_SESSION" '$1==u{print $2}')" || _r457_row=""
  if [ "$_r457_row" = "editor" ]; then
    ok "457-real-roster-fixture-enrolled"
  else
    bad "457-real-roster-fixture-enrolled (got '$_r457_row' — the arm below would prove nothing)"
  fi
  RC=0; OUT="$(OPENCRABS_SESSION_ID="$FIXTURE_SESSION" \
    OC_SHIPCHAIN_ROSTER_TOOLS="$TOOLS_DIR/state/oc-ledger" \
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$_r457_st" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --from-main "$_R457" --dry-run 2>&1)" || RC=$?
  check_rc "457-real-roster-editor-is-refused" "$RC" 3
  case "$OUT" in *"ARM REFUSED"*) ok "457-real-roster-refusal-names-itself" ;; *) bad "457-real-roster-refusal-names-itself: $OUT" ;; esac
  rm -rf "$_r457"

  # #196 Leg 1: SKIP is a THIRD verdict, never folded into PASS. A host-bound
  # truncation must be visible on the summary line so a reader cannot mistake a
  # skipped arm for an asserted one. The suffix is appended (not inserted), so
  # `selftest: N passed, M failed` remains the prefix every existing parser
  # matches -- `sed -n 's/^selftest: \([0-9]*\) passed.*/\1/p'` still works.
  if [ "$SKIP" -gt 0 ]; then
    echo "selftest: $PASS passed, $FAIL failed, $SKIP skipped"
  else
    echo "selftest: $PASS passed, $FAIL failed"
  fi
  # Contract fix 2026-09-11: was `return $?`, which returned ECHO's status (0),
  # so a broken selftest still exited 0 and the battery's run_selftest gate
  # could never see it fail. rc now reflects the failure count.
  [ "$FAIL" -eq 0 ]