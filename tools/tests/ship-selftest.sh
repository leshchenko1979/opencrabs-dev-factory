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
     --arg carrier_ref "${FAKE_GATE_RCPT_CARRIER-ci/quick-build-linux}" \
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
   --arg carrier_ref "${3:-ci/quick-build-linux}" \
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
  echo "oc-verify-artifact: SHA-MISMATCH: artifact ${FAKE_VA_SHA:-deadbeef} != expected ${exp:-?} (fake)" >&2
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
  status) # read-only marker view — the same surface the real tool exposes
        d="${OC_DEPLOY_STATE_DIR:-/tmp}"
        printf '{\n  "deployed": {\n    "sha": "%s"\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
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
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "full-chain-green" "$RC" 0
  case "$OUT" in *SWAPPED*) ok "swapped-marker" ;; *) bad "swapped-marker: $OUT" ;; esac
  # Gate-mode marker (Design E, #415 step 11). The default gate is FAST and the
  # all-features test leg does NOT run, so the mode must be STATED on the ship
  # surface, journalled, AND carried on the final line — otherwise a lane cites
  # a run as CI-gate evidence while the test leg skipped (run 35449400784:
  # step 8 fmt success, step 9 clippy success, step 11 "Run tests" SKIPPED).
  case "$OUT" in *"GATE MODE = FAST"*) ok "gate-mode-stated-fast" ;; *) bad "gate-mode-stated-fast: $OUT" ;; esac
  case "$OUT" in *"does NOT run"*) ok "gate-mode-fast-names-the-skip" ;; *) bad "gate-mode-fast-names-the-skip: $OUT" ;; esac
  grep -q "GATE MODE FAST" "$T/journal.log" && ok "gate-mode-journal-fast" || bad "gate-mode-journal-fast"
  case "$OUT" in *"SWAPPED sha=$FSHA gate=FAST"*) ok "gate-mode-on-final-line" ;; *) bad "gate-mode-on-final-line: $OUT" ;; esac
  # The chain's own final line is now the ONLY SWAPPED token in this test:
  # the stub no longer prints one, so a regression to a stdout-token
  # predicate dies here instead of passing on a fixture that lies.
  grep -q "LEG5 swap poll start" "$T/journal.log" && ok "leg5-ran" || bad "leg5-ran"
  grep -q "LEG4 ship GREEN" "$T/journal.log" && ok "journal-ship-leg" || bad "journal-ship-leg"
  grep -q "DONE SWAPPED" "$T/journal.log" && ok "journal-done" || bad "journal-done"
  # #177: SHIP-LOCK is released BEFORE the background state-gc is launched,
  # so a later ship is not queued behind the gc (ship #1, 28 minutes).
  grep -q "SHIP-LOCK released" "$T/journal.log" && ok "journal-ship-lock-released-on-swap" || bad "journal-ship-lock-released-on-swap"
  grep -q "state-gc launched (bg)" "$T/journal.log" && ok "journal-state-gc-launched-bg" || bad "journal-state-gc-launched-bg"
  _rel="$(grep -n "SHIP-LOCK released" "$T/journal.log" | head -1 | cut -d: -f1)"
  _lnch="$(grep -n "state-gc launched (bg)" "$T/journal.log" | head -1 | cut -d: -f1)"
  if [ -n "$_rel" ] && [ -n "$_lnch" ] && [ "$_rel" -lt "$_lnch" ]; then
    ok "state-gc-after-lock-release"
  else
    bad "state-gc-after-lock-release (released=${_rel:-none} launched=${_lnch:-none})"
  fi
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

  grep -q -e "--fast" "$T/prchecks.log" && ok "default-gate-is-fast" || bad "default-gate-is-fast"
  grep -F "LEG1 gate start (resolved argv:" "$T/journal.log" | grep -q -- "--fast"     && ok "journal-leg1-resolved-argv-fast" || bad "journal-leg1-resolved-argv-fast"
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
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$1" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SWAP_TARGET="$T/fake-swapped" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --sha "$FSHA" --branch feat --wait 5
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

  # 1b. full GREEN chain with --full (opts out of --fast)
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --issue 42 --wait 5 --full 2>&1)" || RC=$?
  check_rc "full-chain-fast" "$RC" 0
  case "$OUT" in *"GATE MODE = FULL"*) ok "gate-mode-stated-full" ;; *) bad "gate-mode-stated-full: $OUT" ;; esac
  case "$OUT" in *"satisfies the CI-gate leg"*) ok "gate-mode-full-claims-test-leg" ;; *) bad "gate-mode-full-claims-test-leg: $OUT" ;; esac
  case "$OUT" in *"does NOT run"*) bad "gate-mode-full-claims-skip" ;; *) ok "gate-mode-full-no-skip-claim" ;; esac
  grep -q "GATE MODE FULL" "$T/journal.log" && ok "gate-mode-journal-full" || bad "gate-mode-journal-full"
  case "$OUT" in *"SWAPPED sha=$FSHA gate=FULL"*) ok "gate-mode-full-on-final-line" ;; *) bad "gate-mode-full-on-final-line: $OUT" ;; esac
  grep -q -e "--fast" "$T/prchecks.log" && bad "full-opt-in-passed-fast" || ok "full-opt-in-omits-fast"
  grep "LEG1 gate start" "$T/journal.log" | grep -q -- "--fast" && bad "journal-leg1-argv-truth-full-claims-fast" || ok "journal-leg1-argv-truth-full-omits-fast"
  grep -F "LEG1 gate start (resolved argv:" "$T/journal.log" | grep -qF "$FSHA"     && ok "journal-leg1-argv-names-sha" || bad "journal-leg1-argv-names-sha"

  # 1b-tt. RETIRED (factory #181; was factory #39): the carrier declares
  # test_threads and IGNORES it, so --test-threads is ACCEPTED, NOT FORWARDED.
  # Three legs: the dispatch carries NO such input, the journal's resolved argv
  # is free of it, and the retirement note is loud on stderr. The absence
  # control below stays load-bearing: without it a mutant that forwards the
  # flag for every call could hide behind these legs.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --issue 42 --wait 5 --test-threads 2 2>&1)" || RC=$?
  check_rc "test-threads/chain-green" "$RC" 0
  grep -q -e "--test-threads" "$T/prchecks.log" && bad "test-threads/not-forwarded: --test-threads 2 must NOT reach the LEG1 dispatch (retired 2026-11-20, #181)" || ok "test-threads/not-forwarded: --test-threads 2 does NOT reach the LEG1 dispatch (retired, accepted-not-forwarded)"
  grep -F "LEG1 gate start (resolved argv:" "$T/journal.log" | grep -q -- "--test-threads" && bad "test-threads/journal-resolved-argv: the resolved argv must NOT carry --test-threads" || ok "test-threads/journal-resolved-argv: the resolved argv carries NO --test-threads (retired, #181)"
  case "$OUT" in *"retired 2026-11-20"*) ok "test-threads/retired-note-on-fresh-path" ;; *) bad "test-threads/retired-note-on-fresh-path: $OUT" ;; esac

  # 1b-tt-absence. NEGATIVE CONTROL: the same chain WITHOUT the flag (and
  # without the env) must carry NO --test-threads at all.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "test-threads/absent-chain-green" "$RC" 0
  grep -q -e "--test-threads" "$T/prchecks.log" && bad "test-threads/absent: no flag -> dispatch carries NO --test-threads" || ok "test-threads/absent: no flag -> dispatch carries NO --test-threads (absence control)"

  # 1b-tt-env. OC_SHIPCHAIN_TEST_THREADS is the env form — RETIRED like the
  # flag (#181): accepted, noted, never forwarded. Scoped to the command
  # substitution's own subshell so it cannot leak into later legs.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_TEST_THREADS=3 FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "test-threads/env-chain-green" "$RC" 0
  grep -q -e "--test-threads" "$T/prchecks.log" && bad "test-threads/env: OC_SHIPCHAIN_TEST_THREADS=3 must NOT reach the dispatch (retired 2026-11-20, #181)" || ok "test-threads/env: OC_SHIPCHAIN_TEST_THREADS=3 does NOT reach the dispatch (retired, accepted-not-forwarded)"
  case "$OUT" in *"retired 2026-11-20"*) ok "test-threads/env-retired-note" ;; *) bad "test-threads/env-retired-note: $OUT" ;; esac

  # 1b-tt-shape. A non-integer is a usage error (rc 2) and NOTHING dispatches.
  rm -f "$T/prchecks.log"
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --issue 42 --wait 5 --test-threads abc 2>&1)" || RC=$?
  check_rc "test-threads/shape-usage" "$RC" 2
  [ -s "$T/prchecks.log" ] && bad "test-threads/shape-dispatched-nothing" || ok "test-threads/shape: rc 2 and NO dispatch"
  case "$OUT" in *"non-negative integer"*) ok "test-threads/shape-names-the-contract" ;; *) bad "test-threads/shape-names-the-contract: $OUT" ;; esac

  # 1c. LEG2 issue-log FAILURE must ABORT the chain (defect fix 2026-09-19,
  #     fork #361, lane d18ce16a report). Before the fix this leg journalled
  #     "non-fatal" and the chain carried on regardless, so the MANDATORY
  #     one-comment-per-commit step (owner 2026-08-28 22:54Z) failed OPEN on
  #     every chain — #373 reached its ff-merge with 0 comments. The stub is
  #     the ONLY failure injected here, so a chain that still reaches SWAPPED
  #     reddens this case. Invoked explicitly rather than through run_chain:
  #     run_chain pins OC_ISSUELOG_BIN internally, so a pre-set override would
  #     be silently ignored and the test would pass on the GOOD stub.
  printf '#!/usr/bin/env bash\necho "stub: issue-log refuses" >&2\nexit 3\n' > "$T/fake-issuelog-fail"
  chmod +x "$T/fake-issuelog-fail"
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog-fail" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "leg2-fail-aborts" "$RC" 3
  case "$OUT" in *SWAPPED*) bad "leg2-fail-no-swap (chain continued past a failed mandatory leg)" ;; *) ok "leg2-fail-no-swap" ;; esac
  grep -q "LEG2 issue-log FAILED" "$T/journal.log" && ok "leg2-fail-journaled" || bad "leg2-fail-journaled"
  case "$OUT" in *"mandatory per-commit implementation comment did not post"*) ok "leg2-fail-names-the-step" ;; *) bad "leg2-fail-names-the-step: $OUT" ;; esac
  git -C "$T/clone" merge-base --is-ancestor "$FSHA" main 2>/dev/null \
    && bad "leg2-fail-no-merge" || ok "leg2-fail-no-merge"

  # 1d. #395: LEG2's journal must carry the guard's VERDICT. tools.log is
  #     suppressed on this path, so the journal line is the only durable record
  #     — and it used to read a bare "LEG2 issue-log done" whether the comment
  #     posted or the guard skipped it. Two stubs: one emitting the token, one
  #     silent (an older tool version), which must read `unknown`, not nothing.
  printf '#!/usr/bin/env bash\necho "idem=skip"\nexit 0\n' > "$T/fake-issuelog-skip"
  chmod +x "$T/fake-issuelog-skip"
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog-skip" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  grep -q "LEG2 issue-log done (idem=skip)" "$T/journal.log" && ok "leg2-idem-journaled" || bad "leg2-idem-journaled"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$T/fake-issuelog-notoken"
  chmod +x "$T/fake-issuelog-notoken"
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog-notoken" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  grep -q "LEG2 issue-log done (idem=unknown)" "$T/journal.log" && ok "leg2-idem-unknown" || bad "leg2-idem-unknown"

  # 1e. #11 LEG2 TRACKER RESOLUTION. Before this fix the leg passed
  #     oc-issue-log NO --repo at all, so the tool silently fell back to its
  #     own default -- the fork. Two measured consequences: a binary-tracker
  #     ship died rc 3 (CHAIN-725ad527, issue #1916, branch
  #     feat/telegram-local-file-links), and a number <= 766 -- which exists
  #     on BOTH trackers -- posted the note to the fork's same-numbered
  #     UNRELATED issue and exited 0. The chain now resolves the tracker and
  #     passes it EXPLICITLY. The stub LOGS ITS ARGV, so each assertion reads
  #     what the chain actually handed the tool rather than what it printed.
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >> "$ILOG_ARGV"\nexit 0\n' > "$T/fake-issuelog-argv"
  chmod +x "$T/fake-issuelog-argv"
  # A fake gh answering `issue view <n> --repo <slug> --json state -q .state`
  # from a flat "<slug> <n> <state>" table, so the probe never reaches the
  # network (the real chain's probe is the only network touch in LEG2).
  cat > "$T/fake-gh" <<'FGHEOF'
#!/usr/bin/env bash
slug=""; n=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) slug="$2"; shift 2 ;;
    view) shift; n="${1:-}"; shift ;;
    *) shift ;;
  esac
done
line="$(awk -v s="$slug" -v n="$n" '$1==s && $2==n {print $3}' "${T_PROBE_TABLE:-/dev/null}" 2>/dev/null)"
[ -n "$line" ] || exit 1
printf '%s\n' "$line"
FGHEOF
  chmod +x "$T/fake-gh"
  # Runs the chain with the probe ON and the argv-logging stub. The probe
  # table is always $T/probe.tbl, which each case writes first.
  run_chain_probe() {
    rm -f "$T/journal.log"; : > "$T/ilog.argv"
    git -C "$T/clone" reset -q --hard origin/main
    RC=0
    OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog-argv" OC_FORK_REPO="$T/clone" ILOG_ARGV="$T/ilog.argv" \
      OC_SHIPCHAIN_PROBE_GH="$T/fake-gh" T_PROBE_TABLE="$T/probe.tbl" \
      OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
      OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
      OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
        bash "$SELF" --sha "$FSHA" --branch feat --issue 42 --wait 5 "$@" 2>&1)" || RC=$?
  }

  # The stub writes ONE ARG PER LINE, so a tracker assertion must read the
  # `--repo` line and the slug line as a PAIR -- grepping for the two joined by
  # a space can never match a newline-separated argv.
  argv_has() {
    awk -v a="$1" -v b="$2" 'prev==a && $0==b {found=1} {prev=$0} END{exit !found}' "$T/ilog.argv"
  }

  # (a) binary-tracker-only number -> resolves to the binary tracker and is
  #     passed EXPLICITLY. This is the #1916 regression: with no --repo the
  #     stub would show the tool's own default and the chain would still die
  #     on the real binary-tracker issue.
  printf 'opencrabs/opencrabs 42 OPEN\n' > "$T/probe.tbl"
  run_chain_probe
  check_rc "leg2-probe-binary-rc" "$RC" 0
  argv_has --repo opencrabs/opencrabs && ok "leg2-probe-binary-passes-slug" || bad "leg2-probe-binary-passes-slug: $(tr '\n' ' ' < "$T/ilog.argv")"
  grep -q "LEG2 tracker resolved: opencrabs/opencrabs" "$T/journal.log" && ok "leg2-probe-binary-journaled" || bad "leg2-probe-binary-journaled"

  # (b) the #11 SILENT-MIS-POST class, disambiguated by state: the same number
  #     exists on the fork (CLOSED) and on the binary tracker (OPEN). A lane
  #     ships an issue it is still working, so the uniquely-OPEN copy owns the
  #     ship and the chain must pick the binary tracker, NOT the fork.
  printf 'leshchenko1979/opencrabs 42 CLOSED\nopencrabs/opencrabs 42 OPEN\n' > "$T/probe.tbl"
  run_chain_probe
  check_rc "leg2-probe-collision-rc" "$RC" 0
  argv_has --repo opencrabs/opencrabs && ok "leg2-probe-collision-picks-open" || bad "leg2-probe-collision-picks-open: $(tr '\n' ' ' < "$T/ilog.argv")"

  # (c) BOTH copies open -- the probe CANNOT decide, and this is the one case
  #     where a wrong guess posts a comment onto an unrelated issue. The chain
  #     must FAIL OPEN to the fork (refusing would break every fork ship whose
  #     number collides with an upstream issue) AND say so LOUDLY, so the
  #     default is visible rather than silent.
  printf 'leshchenko1979/opencrabs 42 OPEN\nopencrabs/opencrabs 42 OPEN\n' > "$T/probe.tbl"
  run_chain_probe
  check_rc "leg2-probe-ambiguous-rc" "$RC" 0
  argv_has --repo leshchenko1979/opencrabs && ok "leg2-probe-ambiguous-fails-open-to-fork" || bad "leg2-probe-ambiguous-fails-open-to-fork: $(tr '\n' ' ' < "$T/ilog.argv")"
  case "$OUT" in *"WARNING — issue #42 resolves on MORE THAN ONE tracker"*) ok "leg2-probe-ambiguous-warns" ;; *) bad "leg2-probe-ambiguous-warns: $OUT" ;; esac
  grep -q "LEG2 tracker resolved: leshchenko1979/opencrabs (fork default (AMBIGUOUS:" "$T/journal.log" && ok "leg2-probe-ambiguous-journaled" || bad "leg2-probe-ambiguous-journaled"

  # (d) --issue-repo is AUTHORITATIVE: it bypasses the probe entirely, so a
  #     lane can name the tracker without depending on gh at all. The probe
  #     table here deliberately holds a DIFFERENT answer, which the chain must
  #     ignore -- a resolution that consulted gh anyway would pick it.
  printf 'opencrabs/opencrabs 42 OPEN\n' > "$T/probe.tbl"
  run_chain_probe --issue-repo leshchenko1979/opencrabs-dev-factory
  check_rc "leg2-flag-authoritative-rc" "$RC" 0
  argv_has --repo leshchenko1979/opencrabs-dev-factory && ok "leg2-flag-authoritative" || bad "leg2-flag-authoritative: $(tr '\n' ' ' < "$T/ilog.argv")"
  grep -q "LEG2 tracker resolved: leshchenko1979/opencrabs-dev-factory (--issue-repo (explicit))" "$T/journal.log" && ok "leg2-flag-journaled" || bad "leg2-flag-journaled"

  # 2. gate RED → exit 4, merge must NOT happen
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_GATE=red run_chain --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "gate-red" "$RC" 4
  git -C "$T/clone" merge-base --is-ancestor "$FSHA" main 2>/dev/null \
    && bad "gate-red-no-merge" || ok "gate-red-no-merge"

  # 3. carrier RED -> exit 4. ship rc 6 IS the real carrier-RED signal; the
  #    fixture used to return rc 3, a code no oc-deploy ship path emits, and
  #    the chain's dead rc-3 arm translated it into "carrier RED" (#336).
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_CARRIER=red run_chain --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "carrier-red" "$RC" 4
  grep -q "LEG4 carrier RED" "$T/journal.log" && ok "journal-carrier-red" || bad "journal-carrier-red"

  # 3b. LEG4 WAIT-TIMEOUT (ship rc 5, no rebase-gate token) -> rc 8, its own
  #     journal line, and NOT the INFRA branch: "the build is slow" and "the
  #     build is broken" must not share an exit code (#336).
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_SHIP_RC=5 run_chain --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "ship-wait-timeout" "$RC" 8
  grep -q "LEG4 ship WAIT-TIMEOUT" "$T/journal.log" && ok "journal-ship-wait-timeout" || bad "journal-ship-wait-timeout"
  case "$OUT" in *SHIP-WAIT-TIMEOUT*) ok "ship-wait-timeout-msg" ;; *) bad "ship-wait-timeout-msg: $OUT" ;; esac
  grep -q "LEG4 ship INFRA" "$T/journal.log" && bad "ship-wait-timeout-not-infra" || ok "ship-wait-timeout-not-infra"

  # 3c. ship rc 5 WITH a rebase-gate token is the OTHER rc-5 cause: a lane
  #     rebase problem, not a timeout. It must keep rc 5 (NON-FF class) and
  #     must NOT be reported as WAIT-TIMEOUT — the discrimination is the
  #     OC_DEPLOY_GATE= token oc-deploy writes on stderr.
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_SHIP_RC=5 FAKE_SHIP_STDERR='OC_DEPLOY_GATE=rebase-conflict: manual conflict resolution required' run_chain --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "ship-rebase-gate" "$RC" 5
  grep -q "LEG4 ship REBASE-GATE rebase-conflict" "$T/journal.log" && ok "journal-ship-rebase-gate" || bad "journal-ship-rebase-gate"
  case "$OUT" in *SHIP-WAIT-TIMEOUT*) bad "rebase-gate-not-timeout" ;; *) ok "rebase-gate-not-timeout" ;; esac

  # 3d. an unexpected ship rc still lands in the INFRA branch (rc 6) — the
  #     catch-all must stay reachable, or a future oc-deploy rc would be
  #     silently swallowed as a success.
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_SHIP_RC=4 run_chain --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "ship-infra-other-rc" "$RC" 6
  grep -q "LEG4 ship INFRA rc=4" "$T/journal.log" && ok "journal-ship-infra" || bad "journal-ship-infra"

  # 3d-bis. #756: oc-deploy's post-push ORDER-validator death (die 2) now
  #     carries OC_DEPLOY_GATE=order-gate-failed, so the chain names it as a
  #     gate fault (rc 4) instead of the INFRA bucket (rc 6). Before the fix
  #     the producer emitted no token and the catch-all mislabelled it INFRA.
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_SHIP_RC=2 FAKE_SHIP_STDERR='OC_DEPLOY_GATE=order-gate-failed: ORDER gates failed post-push (see validator exit code)' run_chain --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "ship-order-gate-failed" "$RC" 4
  grep -q "LEG4 ship ORDER-GATE-FAILED" "$T/journal.log" && ok "journal-ship-order-gate-failed" || bad "journal-ship-order-gate-failed"
  grep -q "LEG4 ship INFRA" "$T/journal.log" && bad "order-gate-not-infra" || ok "order-gate-not-infra"

  # 3e. the LEG4 --wait DEFAULT is the other half of the fix: with no --wait
  #     flag the chain must hand ship a budget that outlasts a real carrier
  #     build. The old 900 s default expired on every one of the 10 most
  #     recent healthy builds and was reported as INFRA (#336). The fake ship
  #     records its own argv, so this asserts the DEFAULT and not a flag the
  #     test passed.
  rm -f "$T/journal.log" "$T/ship-argv.log"
  RC=0; OUT="$(FAKE_SHIP_LOG="$T/ship-argv.log" run_chain --sha "$FSHA" --branch feat 2>&1)" || RC=$?
  check_rc "default-wait-green" "$RC" 0
  grep -q -- "--wait 2700" "$T/ship-argv.log" 2>/dev/null \
    && ok "default-ship-wait-2700" || bad "default-ship-wait-2700: $(cat "$T/ship-argv.log" 2>/dev/null)"

  # 3f. (#755) SIGNATURE pre-check: a tip whose Session-Id trailer is ABSENT is
  #     refused rc 3 BEFORE the ff-merge, so main is never stranded at an
  #     unattributable tip. Before the fix the ORDER validator ran at LEG4
  #     (AFTER the merge) and main was left ungated — measured 2026-10-01,
  #     chain CHAIN-541119b2.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" checkout -qb feat-unsigned
  echo us > "$T/clone/us.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "unsigned tip"   # NO Session-Id trailer
  USHA2="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q origin feat-unsigned
  git -C "$T/clone" checkout -q main
  MB="$(git -C "$T/clone" rev-parse main)"
  RC=0; OUT="$(run_chain --sha "$USHA2" --branch feat-unsigned --issue 42 2>&1)" || RC=$?
  check_rc "leg3-unsigned-pre-check" "$RC" 3
  case "$OUT" in *"UNSIGNED (rc 3, caught BEFORE the merge)"*) ok "leg3-unsigned-names-cause" ;; *) bad "leg3-unsigned-names-cause: $OUT" ;; esac
  grep -q "LEG3 PRE-SIGNATURE FAIL" "$T/journal.log" && ok "journal-leg3-pre-signature" || bad "journal-leg3-pre-signature"
  MA="$(git -C "$T/clone" rev-parse main)"
  [ "$MB" = "$MA" ] && ok "leg3-unsigned-main-not-advanced" || bad "leg3-unsigned-main-not-advanced (main moved $MB -> $MA)"

  # 3f-bis. (factory #218) ROSTER MEMBERSHIP pre-check: the SAME gate-4 arm one
  #     step further — the trailer is SHAPE-VALID but the uuid was never
  #     enrolled. Measured 2026-11-28, three lanes in one day: gate 4 refused at
  #     LEG4, AFTER the ff-merge, leaving the sha on fork main ungated with
  #     ledger surgery as the only repair. The chain must refuse rc 3 pre-merge.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" checkout -qb feat-unenrolled
  echo ue > "$T/clone/ue.txt"
  git -C "$T/clone" add -A
  git -C "$T/clone" commit -qm "unenrolled lane tip" \
    --trailer "Session-Id: 99999999-9999-4999-8999-999999999999"
  USHA3="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q origin feat-unenrolled
  git -C "$T/clone" checkout -q main
  MB="$(git -C "$T/clone" rev-parse main)"
  RC=0; OUT="$(run_chain --sha "$USHA3" --branch feat-unenrolled --issue 42 2>&1)" || RC=$?
  check_rc "leg3-unenrolled-pre-check" "$RC" 3
  case "$OUT" in *"UNSIGNED (rc 3, caught BEFORE the merge)"*) ok "leg3-unenrolled-names-cause" ;; *) bad "leg3-unenrolled-names-cause: $OUT" ;; esac
  case "$OUT" in *"not in the workers ledger"*) ok "leg3-unenrolled-names-the-miss" ;; *) bad "leg3-unenrolled-names-the-miss: $OUT" ;; esac
  # The refusal must say WHAT TO DO. "Re-sign the commit" is the SHAPE arm's
  # remedy and is WRONG here — the trailer is fine, the roster is not.
  case "$OUT" in *"oc-ledger enroll"*) ok "leg3-unenrolled-prescribes-enroll" ;; *) bad "leg3-unenrolled-prescribes-enroll: $OUT" ;; esac
  grep -q "LEG3 PRE-ROSTER FAIL" "$T/journal.log" && ok "journal-leg3-pre-roster" || bad "journal-leg3-pre-roster"
  MA="$(git -C "$T/clone" rev-parse main)"
  [ "$MB" = "$MA" ] && ok "leg3-unenrolled-main-not-advanced" || bad "leg3-unenrolled-main-not-advanced (main moved $MB -> $MA)"
  # 3f-ter. POSITIVE CONTROL for 3f-bis. A guard that refuses EVERY tip would
  #     satisfy the leg above and block the whole fleet, so the ENROLLED lane
  #     must pass the SAME arm. The tip has to be a FRESH commit: $FSHA was
  #     merged into origin/main by leg 1, so shipping it again dies ALREADY-
  #     LANDED rc 5 at the ancestry pre-check and would never reach the roster
  #     arm — the control would then pass by never running. Built here, from
  #     whatever origin/main has become, carrying the fixture uuid.
  _mk_enrolled_tip() {   # $1 = branch, $2 = file marker
    git -C "$T/clone" checkout -q main
    git -C "$T/clone" reset -q --hard origin/main
    git -C "$T/clone" checkout -qB "$1"
    echo "$2" > "$T/clone/$2.txt"
    git -C "$T/clone" add -A
    git -C "$T/clone" commit -qm "enrolled lane tip ($1)" --trailer "Session-Id: $FIXTURE_SESSION"
    git -C "$T/clone" rev-parse HEAD
  }
  OKSHA="$(_mk_enrolled_tip feat-ok ok)"
  git -C "$T/clone" push -q origin feat-ok
  git -C "$T/clone" checkout -q main
  rm -f "$T/journal.log"
  RC=0; OUT="$(run_chain --sha "$OKSHA" --branch feat-ok --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "leg3-enrolled-chain-rc" "$RC" 0
  grep -q "LEG3 PRE-ROSTER OK" "$T/journal.log" && ok "journal-leg3-pre-roster-ok" || bad "journal-leg3-pre-roster-ok"
  # 3f-quater. FAIL-OPEN: a ledger read that cannot ANSWER must WARN, never
  #     refuse. #218 asks for a refusal before the merge, explicitly NOT a new
  #     way for the chain to die — so rc 3/127 carries on and LEG4 keeps the
  #     final call. The fixture makes the record UNPARSEABLE rather than absent:
  #     run_chain pins OC_DEPLOY_STATE_DIR itself (an outer override is silently
  #     discarded), and DELETING events.jsonl would make the resolver name the
  #     retired workers-ledger.json, which reddens the #217 stale-tools guard
  #     rc 3 instead — the leg would then prove the wrong guard fired. Garbage
  #     in workers.json keeps the resolver on events.jsonl and makes the roster
  #     read die 3 (`jq: parse error` -> oc-ledger rc 3). Verified by hand on a
  #     temp state dir before this leg was written.
  OKSHA2="$(_mk_enrolled_tip feat-ok2 ok2)"
  git -C "$T/clone" push -q origin feat-ok2
  git -C "$T/clone" checkout -q main
  rm -f "$T/journal.log"
  printf 'not json at all\n' > "$T/state/workers.json"
  RC=0; OUT="$(run_chain --sha "$OKSHA2" --branch feat-ok2 --issue 42 --wait 5 2>&1)" || RC=$?
  case "$RC" in
    3) bad "leg3-roster-unprobeable-fails-open (refused rc 3 on an unreadable ledger)" ;;
    *) ok "leg3-roster-unprobeable-fails-open (rc=$RC)" ;;
  esac
  case "$OUT" in *"PRE-ROSTER UNPROBEABLE"*) ok "leg3-roster-unprobeable-warns" ;; *) bad "leg3-roster-unprobeable-warns: $OUT" ;; esac
  grep -q "LEG3 PRE-ROSTER UNPROBEABLE" "$T/journal.log" && ok "journal-leg3-roster-unprobeable" || bad "journal-leg3-roster-unprobeable"
  # restore the ledger the remaining legs read
  : > "$T/state/events.jsonl"
  printf '{"workers":[{"uuid":"%s","role":"editor","state":"ACTIVE"}]}\n' "$FIXTURE_SESSION" \
    > "$T/state/workers.json"

  # 3f-octies. (factory #343) A SUB-AGENT trailer RESOLVES to its owning LANE
  #     before the pre-roster probe. Same defect as #343's three trailer-reading
  #     gates, one leg earlier: a child never has a roster row, so a correctly
  #     attributable tip was refused UNSIGNED pre-merge though the store knew the
  #     lane exactly. The fixture is a REAL (tiny) session store — a stub of the
  #     resolver would prove nothing about the thing under test.
  _mk_sessions_db() { # $1=path $2=child-uuid $3=lane-uuid|"" (empty = NO parent)
    python3 - "$1" "$2" "$3" <<'PYSQL'
import sqlite3, sys
db, child, lane = sys.argv[1], sys.argv[2], sys.argv[3]
c = sqlite3.connect(db)
c.execute("CREATE TABLE sessions (id TEXT PRIMARY KEY NOT NULL, title TEXT, created_at INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL DEFAULT 0, parent_session_id TEXT)")
c.execute("INSERT INTO sessions (id,title,parent_session_id) VALUES (?,?,?)",
          (child, "subagent: fixture child", lane or None))
if lane:
    c.execute("INSERT INTO sessions (id,title,parent_session_id) VALUES (?,?,?)",
              (lane, "lane fixture", None))
c.commit(); c.close()
PYSQL
  }
  _mk_child_tip() { # $1=branch $2=marker $3=trailer-uuid -> sha on stdout
    git -C "$T/clone" checkout -q main
    git -C "$T/clone" reset -q --hard origin/main
    git -C "$T/clone" checkout -qB "$1"
    echo "$2" > "$T/clone/$2.txt"
    git -C "$T/clone" add -A
    git -C "$T/clone" commit -qm "child trailer tip ($1)" --trailer "Session-Id: $3"
    git -C "$T/clone" rev-parse HEAD
  }
  # The LANE is enrolled; the CHILD never is — exactly the live shape.
  CL343="00000000-0000-4000-8000-000000003343"
  LN343="00000000-0000-4000-8000-00000000a343"
  _mk_sessions_db "$T/sessions-343.db" "$CL343" "$LN343"
  printf '{"workers":[{"uuid":"%s","role":"editor","state":"ACTIVE"},{"uuid":"%s","role":"editor","state":"ACTIVE"}]}\n' \
    "$FIXTURE_SESSION" "$LN343" > "$T/state/workers.json"
  CSHA="$(_mk_child_tip feat-child343 child343 "$CL343")"
  git -C "$T/clone" push -q origin feat-child343
  git -C "$T/clone" checkout -q main
  rm -f "$T/journal.log"
  RC=0; OUT="$(OC_SESSIONS_DB="$T/sessions-343.db" run_chain --sha "$CSHA" --branch feat-child343 --issue 42 --wait 5 2>&1)" || RC=$?
  # THE FIX: the chain is NOT refused on a child that has no roster row.
  case "$RC" in
    3) bad "leg3-child-resolves-to-lane (refused rc 3 on a resolvable child: $OUT)" ;;
    *) ok "leg3-child-resolves-to-lane (rc=$RC)" ;;
  esac
  # and the resolution is RECORDED, so a rewritten address is auditable.
  grep -q "LEG3 PRE-ROSTER RESOLVED child=$CL343 lane=$LN343" "$T/journal.log" \
    && ok "journal-leg3-child-resolved" || bad "journal-leg3-child-resolved: $(grep -c . "$T/journal.log" 2>/dev/null) journal line(s)"
  # 3f-nonies. A CHILD WITH NO PARENT still REFUSES — there is no lane to name,
  #     and falling back to the child uuid is the hole #192 closed.
  CLNP="00000000-0000-4000-8000-000000003344"
  _mk_sessions_db "$T/sessions-343n.db" "$CLNP" ""
  NSHA="$(_mk_child_tip feat-nop343 nop343 "$CLNP")"
  git -C "$T/clone" push -q origin feat-nop343
  git -C "$T/clone" checkout -q main
  rm -f "$T/journal.log"
  RC=0; OUT="$(OC_SESSIONS_DB="$T/sessions-343n.db" run_chain --sha "$NSHA" --branch feat-nop343 --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "leg3-child-no-parent-refuses" "$RC" 3
  case "$OUT" in *"NO parent recorded"*) ok "leg3-child-no-parent-names-cause" ;; *) bad "leg3-child-no-parent-names-cause: $OUT" ;; esac
  case "$OUT" in *"no-parent"*) ok "leg3-child-no-parent-names-skip" ;; *) bad "leg3-child-no-parent-names-skip: $OUT" ;; esac
  # 3f-decies. AN UNKNOWN uuid still REFUSES exactly as before — the resolution
  #     must not become a way to launder a trailer the store never heard of.
  UKSHA="$(_mk_child_tip feat-unk343 unk343 "00000000-0000-4000-8000-000000003345")"
  git -C "$T/clone" push -q origin feat-unk343
  git -C "$T/clone" checkout -q main
  rm -f "$T/journal.log"
  RC=0; OUT="$(OC_SESSIONS_DB="$T/sessions-343.db" run_chain --sha "$UKSHA" --branch feat-unk343 --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "leg3-unknown-uuid-still-refuses" "$RC" 3
  case "$OUT" in *"not in the workers ledger"*) ok "leg3-unknown-uuid-names-the-miss" ;; *) bad "leg3-unknown-uuid-names-the-miss: $OUT" ;; esac
  # restore the roster the remaining legs read (child lane must not linger)
  printf '{"workers":[{"uuid":"%s","role":"editor","state":"ACTIVE"}]}\n' "$FIXTURE_SESSION" \
    > "$T/state/workers.json"

  # 3f-quinquies. (factory #191) A MERGE COMMIT AS THE BRANCH TIP — the shape a
  #     GitHub PR landing produces. The merge commit is authored by GitHub and
  #     can NEVER carry a Session-Id, so the pre-signature arm used to refuse a
  #     perfectly attributable tip and print a remedy ("re-sign the commit's
  #     trailer") that cannot be performed on it. Measured 2026-11-26,
  #     CHAIN-8526e41e: fork main's tip was `Merge pull request #1036 from …`,
  #     tree byte-identical to a GREEN gate at 11146/11146, and the only way
  #     forward was minting an unrelated commit on main for attribution alone.
  #     The rule now: the merge is attributable when EVERY merged-in commit
  #     carries a valid Session-Id.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb feat-merge-a
  echo ma > "$T/clone/ma.txt"; git -C "$T/clone" add -A
  git -C "$T/clone" commit -qm "merge leg A" --trailer "Session-Id: $FIXTURE_SESSION"
  git -C "$T/clone" checkout -qb feat-merge-b
  echo mb > "$T/clone/mb.txt"; git -C "$T/clone" add -A
  git -C "$T/clone" commit -qm "merge leg B" --trailer "Session-Id: $FIXTURE_SESSION"
  git -C "$T/clone" checkout -q feat-merge-a
  git -C "$T/clone" merge -q --no-ff feat-merge-b -m "Merge branch feat-merge-b (PR-shaped landing)"
  MSHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q origin feat-merge-a
  git -C "$T/clone" checkout -q main
  MB="$(git -C "$T/clone" rev-parse main)"
  # The fixture must actually BE a merge whose own message has no trailer, or
  # this leg would pass against the OLD code for the wrong reason.
  [ "$(git -C "$T/clone" rev-list --parents -n1 "$MSHA" | wc -w)" -ge 3 ] \
    && ok "merge-tip-fixture-is-a-merge" || bad "merge-tip-fixture-is-a-merge"
  [ -z "$(git -C "$T/clone" log -1 --format='%(trailers:key=Session-Id,valueonly)' "$MSHA" | tr -d '[:space:]')" ] \
    && ok "merge-tip-fixture-merge-itself-unsigned" || bad "merge-tip-fixture-merge-itself-unsigned"
  RC=0; OUT="$(run_chain --sha "$MSHA" --branch feat-merge-a --issue 42 --wait 5 2>&1)" || RC=$?
  check_rc "leg3-merge-tip-chain-rc" "$RC" 0
  grep -q "LEG3 PRE-SIGNATURE OK" "$T/journal.log" && ok "journal-leg3-merge-attributed" || bad "journal-leg3-merge-attributed"
  grep -q "merged-in commit(s) carry a Session-Id" "$T/journal.log" && ok "journal-leg3-merge-names-the-set" || bad "journal-leg3-merge-names-the-set"

  # 3f-sexies. NEGATIVE CONTROL for the leg above: a merge is NOT exempt. One
  #     untrailered commit inside it must still refuse rc 3 BEFORE the merge,
  #     or the fix would trade a stranded main for an unattributable one.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb feat-merge-c
  echo mc > "$T/clone/mc.txt"; git -C "$T/clone" add -A
  git -C "$T/clone" commit -qm "merge leg C" --trailer "Session-Id: $FIXTURE_SESSION"
  git -C "$T/clone" checkout -qb feat-merge-d
  echo md > "$T/clone/md.txt"; git -C "$T/clone" add -A
  git -C "$T/clone" commit -qm "merge leg D with NO trailer"   # deliberately unsigned
  git -C "$T/clone" checkout -q feat-merge-c
  git -C "$T/clone" merge -q --no-ff feat-merge-d -m "Merge branch feat-merge-d (one unsigned)"
  MSHA2="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q origin feat-merge-c
  git -C "$T/clone" checkout -q main
  MB="$(git -C "$T/clone" rev-parse main)"
  RC=0; OUT="$(run_chain --sha "$MSHA2" --branch feat-merge-c --issue 42 2>&1)" || RC=$?
  check_rc "leg3-merge-unsigned-inside-rc" "$RC" 3
  case "$OUT" in *"is a MERGE COMMIT"*) ok "leg3-merge-refusal-names-merge" ;; *) bad "leg3-merge-refusal-names-merge: $OUT" ;; esac
  case "$OUT" in *"Re-sign the commit"*) bad "leg3-merge-refusal-does-not-prescribe-resign: $OUT" ;; *) ok "leg3-merge-refusal-does-not-prescribe-resign" ;; esac
  MA="$(git -C "$T/clone" rev-parse main)"
  [ "$MB" = "$MA" ] && ok "leg3-merge-unsigned-main-not-advanced" || bad "leg3-merge-unsigned-main-not-advanced (main moved $MB -> $MA)"

  # 4. STALE-BASE RECOVERY (T10, plan #68) -- POSITIVE CONTROL for the new arm.
  #    The leg here used to be `non-ff` and asserted ONLY rc 5, a code EIGHT
  #    causes share; worse, its fixture never reached NON-FF at all. J-1
  #    converts a non-descendant tip into STALE-BASE before the ff-merge runs,
  #    and nothing between J-1 and that merge touches the network, so ancestry
  #    cannot change in between -- NON-FF (oc-ship, residual arm) is
  #    unreachable within one run and has NO leg, deliberately: a leg for a
  #    state the fixture cannot build would be decoration (CODE.md item 3).
  #    This fixture -- divergent but NON-CONFLICTING -- is exactly the state
  #    the recovery exists for: the work is sound, only the parent is stale.
  rm -f "$T/journal.log"
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb diverge
  echo diverge > "$T/clone/diverge.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm diverge
  git -C "$T/clone" push -q origin diverge:main   # origin main now has diverge
  DIV="$(git -C "$T/clone" rev-parse origin/main)"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -q feat
  echo more > "$T/clone/more.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm more --trailer "Session-Id: $FIXTURE_SESSION"
  FSHA2="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main   # main = diverged tip; feat diverged from it
  RC=0; OUT="$(run_chain --sha "$FSHA2" --branch feat 2>&1)" || RC=$?
  check_rc "stale-base-recovered" "$RC" 0
  case "$OUT" in *"STALE-BASE recovered"*) ok "stale-base-recovered-names-cause" ;; *) bad "stale-base-recovered-names-cause: $OUT" ;; esac
  grep -q "LEG3 STALE-BASE RECOVERED" "$T/journal.log" && ok "journal-stale-base-recovered" || bad "journal-stale-base-recovered"
  grep -q "patch-ids SAME" "$T/journal.log" && ok "journal-recovery-carried-gate" || bad "journal-recovery-carried-gate"
  LANDED="$(git -C "$T/clone" rev-parse main)"
  # the landing is a ff-merge of the REBASED tip: no merge commit, ever
  [ "$(git -C "$T/clone" rev-list --count --merges "$DIV..$LANDED")" = "0" ] && ok "stale-base-recovered-no-merge-commit" || bad "stale-base-recovered-no-merge-commit"
  # the rebased history sits ON TOP of the new main, and holds exactly the two
  # commits the branch carried -- nothing lost, nothing invented
  git -C "$T/clone" merge-base --is-ancestor "$DIV" "$LANDED" && ok "stale-base-recovered-parented-on-new-main" || bad "stale-base-recovered-parented-on-new-main"
  [ "$(git -C "$T/clone" rev-list --count "$DIV..$LANDED")" = "2" ] && ok "stale-base-recovered-commit-count" || bad "stale-base-recovered-commit-count (want 2 got $(git -C "$T/clone" rev-list --count "$DIV..$LANDED"))"
  # the work survived, and the rebase brought the new main's file with it
  for f in diverge.txt feat.txt more.txt; do
    git -C "$T/clone" cat-file -e "$LANDED:$f" 2>/dev/null && ok "stale-base-recovered-kept-$f" || bad "stale-base-recovered-kept-$f"
  done
  # the recovery pin is dropped once the landing is done (no ref litter)
  [ -z "$(git -C "$T/clone" for-each-ref --format='%(refname)' refs/oc-chain-recovery/)" ] && ok "stale-base-recovered-pin-dropped" || bad "stale-base-recovered-pin-dropped"
  # origin/main is advanced only by oc-deploy (faked here): the chain lands
  # LOCAL main and must not push
  [ "$(git -C "$T/clone" rev-parse origin/main)" = "$DIV" ] && ok "stale-base-recovered-did-not-push" || bad "stale-base-recovered-did-not-push"

  # 4b. STALE-BASE REFUSED when the gate cannot carry -- T10 NEGATIVE CONTROL.
  #     A rebase that CONFLICTS is the cleanest proof: the tip cannot be moved
  #     onto the new main, so the gate validated text that will never land.
  #     The fixture is reused by 4c, so the two messages discriminate on
  #     IDENTICAL state -- "conflicted" vs "disabled" is the whole difference.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb cfeat
  echo theirs > "$T/clone/diverge.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm cfeat --trailer "Session-Id: $FIXTURE_SESSION"
  CSHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q origin cfeat   # the branch pre-flight needs it on the fork remote
  git -C "$T/clone" checkout -q main
  echo ours > "$T/clone/diverge.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm cmain
  git -C "$T/clone" push -q origin main
  git -C "$T/clone" reset -q --hard origin/main
  MAINBEFORE="$(git -C "$T/clone" rev-parse main)"
  RC=0; OUT="$(run_chain --sha "$CSHA" --branch cfeat 2>&1)" || RC=$?
  check_rc "stale-base-conflict-refused" "$RC" 5
  case "$OUT" in *"AUTOMATIC RECOVERY DID NOT CARRY THE GATE"*) ok "stale-base-conflict-names-void-gate" ;; *) bad "stale-base-conflict-names-void-gate: $OUT" ;; esac
  case "$OUT" in *"conflicted"*) ok "stale-base-conflict-names-cause" ;; *) bad "stale-base-conflict-names-cause: $OUT" ;; esac
  [ "$(git -C "$T/clone" rev-parse main)" = "$MAINBEFORE" ] && ok "stale-base-conflict-main-untouched" || bad "stale-base-conflict-main-untouched"
  [ -z "$(git -C "$T/clone" for-each-ref --format='%(refname)' refs/oc-chain-recovery/)" ] && ok "stale-base-conflict-no-pin-litter" || bad "stale-base-conflict-no-pin-litter"

  # 4c. the escape hatch, on the SAME conflicting state. The message must say
  #     DISABLED rather than CONFLICTED: that is what proves the knob
  #     suppressed the attempt instead of the attempt merely failing.
  export OC_CHAIN_NO_STALE_RECOVER=1
  RC=0; OUT="$(run_chain --sha "$CSHA" --branch cfeat 2>&1)" || RC=$?
  unset OC_CHAIN_NO_STALE_RECOVER
  check_rc "stale-base-killswitch" "$RC" 5
  case "$OUT" in *"disabled by OC_CHAIN_NO_STALE_RECOVER=1"*) ok "stale-base-killswitch-names-knob" ;; *) bad "stale-base-killswitch-names-knob: $OUT" ;; esac
  case "$OUT" in *"conflicted"*) bad "stale-base-killswitch-did-not-rebase" ;; *) ok "stale-base-killswitch-did-not-rebase" ;; esac

  # RESTORE: origin/main and main back to the diverge tip, feat back to FSHA.
  # 4b advanced origin/main past DIV, and FSHA is not an ancestor of it, so the
  # later legs (`--sha $FSHA --branch feat`) would read as stale otherwise.
  git -C "$T/clone" push -q -f origin "$DIV":main
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" branch -f feat "$FSHA"

  # RESTORE the fixture precondition: tests 5..19 ship `--sha $FSHA --branch
  # feat`, and LEG3 now REQUIRES the branch tip to EQUAL the gated sha (a tip
  # that moved under the chain is the defect). Test 4 left feat at FSHA2.
  git -C "$T/clone" branch -f feat "$FSHA"

  # 4b. TIP MOVED under the chain (defect fix 2026-09-12, lane c6b1a539).
  #     LEG3 merged the branch BY NAME, so a rebase + force-push while the
  #     gate ran would land a tip NO GATE VALIDATED while LEG4 shipped the
  #     ORIGINAL $SHA. The pin must refuse rc 5 AND leave main untouched —
  #     a refusal that still moved main would be the same defect with a
  #     louder message.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -q feat
  git -C "$T/clone" reset -q --hard origin/main
  echo "tip-a" > "$T/clone/tip.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm tip-a
  TSHA="$(git -C "$T/clone" rev-parse HEAD)"
  # the lane rebases + force-pushes AFTER the gate pinned TSHA
  echo "tip-b" >> "$T/clone/tip.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm tip-b
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  MAIN_BEFORE="$(git -C "$T/clone" rev-parse HEAD)"
  RC=0; OUT="$(run_chain --sha "$TSHA" --branch feat 2>&1)" || RC=$?
  check_rc "tip-moved-rc5" "$RC" 5
  case "$OUT" in *"branch tip moved under the chain"*) ok "tip-moved-message" ;; *) bad "tip-moved-message: $OUT" ;; esac
  case "$OUT" in *"oc-ship --sha "*"--branch feat"*) ok "tip-moved-resume-command" ;; *) bad "tip-moved-resume-command: $OUT" ;; esac
  grep -q "LEG3 TIP-MOVED" "$T/journal.log" && ok "tip-moved-journal" || bad "tip-moved-journal"
  [ "$(git -C "$T/clone" rev-parse HEAD)" = "$MAIN_BEFORE" ] && ok "tip-moved-main-untouched" || bad "tip-moved-main-untouched"
  git -C "$T/clone" branch -f feat "$FSHA"   # restore for the tests that follow

  # 4c. THE CHECKOUT-STATE ARMS (#55): the SAME rc 5 as NON-FF but the
  #     OPPOSITE remedy — the branch is correctly based and the LOCAL checkout
  #     is the problem, so a rebase would rewrite a good gated tip and burn the
  #     gate for nothing.
  #
  #     WHY THIS SECTION EXISTS AT ALL. Pre-#55 the arm presumed the checkout
  #     was "simply behind" and prescribed `git merge --ff-only origin/main`.
  #     This fixture then built ahead=1/behind=0 and ASSERTED that remedy —
  #     i.e. the leg encoded a command that provably cannot help in the state
  #     it was given. Measured in a scratch repo and on the live box
  #     (2026-10-25, ledger n=15480): `merge --ff-only origin/main` with main
  #     AHEAD prints "Already up to date.", exits 0, moves nothing, and the
  #     re-run reproduces the identical rc 5. A leg asserting a no-op is a leg
  #     that can never go red on "the remedy reconciles the state", which is the
  #     only property that matters. The assertions below therefore demand the
  #     no-op's ABSENCE, and each arm names the mutant that kills it.
  #
  #     SELF-CONTAINED ON PURPOSE: test 4 force-pushed `diverge` to origin/main
  #     and never restored it, so `feat` is genuinely NOT based on origin/main
  #     by the time this runs — a fixture reusing `feat` would be a TRUE NON-FF
  #     and would assert the wrong branch of the discriminator. Restore
  #     origin/main first, then base a dedicated branch on it.

  # ---- 4c-i. LOCAL-MAIN-AHEAD: the live shape that motivated #55 ----------
  #     ahead=1, behind=0. The remedy must NOT be the ff-merge (it is a no-op
  #     here), must forbid the rebase, and must say the wait is on the owning
  #     lane. MUTANT KILLED: the pre-#55 text — it carried
  #     "merge --ff-only origin/main", so the absence leg goes RED against it.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" push -q -f origin "$FSHA:main"
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb ahead-feat origin/main
  echo ahead > "$T/clone/ahead.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "ahead-feat on current origin/main" --trailer "Session-Id: $FIXTURE_SESSION"
  git -C "$T/clone" push -q origin ahead-feat
  AHEAD_TIP="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  echo "local-only" > "$T/clone/local-only.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "local-only (unpushed peer commit)"
  AHEAD_MAIN="$(git -C "$T/clone" rev-parse HEAD)"
  # sanity: this fixture must BE the ahead=1/behind=0 state, or it tests nothing
  [ "$(git -C "$T/clone" rev-list --count origin/main..main)" = "1" ] && ok "ahead-fixture-is-ahead-1" || bad "ahead-fixture-is-ahead-1"
  [ "$(git -C "$T/clone" rev-list --count main..origin/main)" = "0" ] && ok "ahead-fixture-is-behind-0" || bad "ahead-fixture-is-behind-0"
  RC=0; OUT="$(run_chain --sha "$AHEAD_TIP" --branch ahead-feat 2>&1)" || RC=$?
  check_rc "local-main-ahead-rc5" "$RC" 5
  case "$OUT" in *"LOCAL-MAIN-AHEAD (rc 5, NOT a rebase problem"*) ok "local-main-ahead-message" ;; *) bad "local-main-ahead-message: $OUT" ;; esac
  case "$OUT" in *"Do NOT rebase"*) ok "local-main-ahead-forbids-rebase" ;; *) bad "local-main-ahead-forbids-rebase: $OUT" ;; esac
  # THE #55 LEG: the no-op remedy must be GONE. This is the assertion the old
  # fixture inverted, and the one that goes RED if the no-op ever returns.
  case "$OUT" in *"merge --ff-only origin/main"*) bad "local-main-ahead-must-not-prescribe-the-noop-ff-merge" ;; *) ok "local-main-ahead-no-noop-remedy" ;; esac
  # and it must SAY the reconcile is a no-op, so a lane is not left guessing
  # why the obvious command did nothing
  case "$OUT" in *"NO-OP"*) ok "local-main-ahead-names-the-noop" ;; *) bad "local-main-ahead-names-the-noop: $OUT" ;; esac
  case "$OUT" in *"NON-FF: rebase"*) bad "local-main-ahead-misclassified-as-non-ff" ;; *) ok "local-main-ahead-not-non-ff" ;; esac
  grep -q "LEG3 LOCAL-MAIN-AHEAD" "$T/journal.log" && ok "local-main-ahead-journal" || bad "local-main-ahead-journal"
  # the journal line must carry the COUNTS, because the counts are the evidence
  grep -q "ahead=1" "$T/journal.log" && ok "local-main-ahead-journal-carries-counts" || bad "local-main-ahead-journal-carries-counts"
  [ "$(git -C "$T/clone" rev-parse HEAD)" = "$AHEAD_MAIN" ] && ok "local-main-ahead-main-untouched" || bad "local-main-ahead-main-untouched"

  # ---- 4c-ii. LOCAL-MAIN-DIVERGED: both sides moved -----------------------
  #     ahead=1, behind=1. Neither a wait nor a no-op settles it; the text must
  #     say so and must not send the lane at a rebase of the BRANCH.
  #     MUTANT KILLED: an arm that only tests ahead>0 would call this AHEAD and
  #     claim "main already contains origin/main", which is false here.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb div-feat origin/main
  echo div > "$T/clone/div.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "div-feat on current origin/main" --trailer "Session-Id: $FIXTURE_SESSION"
  git -C "$T/clone" push -q origin div-feat
  DIV_TIP="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  echo "div-local" > "$T/clone/div-local.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "div-local (main moves independently)"
  DIV_MAIN="$(git -C "$T/clone" rev-parse HEAD)"
  # move origin/main to the tip, so main is ahead 1 AND behind 1
  git -C "$T/clone" push -q origin div-feat:main
  [ "$(git -C "$T/clone" rev-list --count origin/main..main)" = "1" ] && ok "diverged-fixture-is-ahead-1" || bad "diverged-fixture-is-ahead-1"
  [ "$(git -C "$T/clone" rev-list --count main..origin/main)" = "1" ] && ok "diverged-fixture-is-behind-1" || bad "diverged-fixture-is-behind-1"
  RC=0; OUT="$(run_chain --sha "$DIV_TIP" --branch div-feat 2>&1)" || RC=$?
  check_rc "local-main-diverged-rc5" "$RC" 5
  case "$OUT" in *"LOCAL-MAIN-DIVERGED (rc 5, NOT a rebase problem"*) ok "local-main-diverged-message" ;; *) bad "local-main-diverged-message: $OUT" ;; esac
  case "$OUT" in *"Do NOT rebase"*) ok "local-main-diverged-forbids-rebase" ;; *) bad "local-main-diverged-forbids-rebase: $OUT" ;; esac
  case "$OUT" in *"NO-OP"*) bad "local-main-diverged-must-not-claim-a-noop-wait" ;; *) ok "local-main-diverged-not-a-noop-wait" ;; esac
  case "$OUT" in *"merge --ff-only origin/main"*) bad "local-main-diverged-must-not-prescribe-the-noop-ff-merge" ;; *) ok "local-main-diverged-no-noop-remedy" ;; esac
  grep -q "LEG3 LOCAL-MAIN-DIVERGED" "$T/journal.log" && ok "local-main-diverged-journal" || bad "local-main-diverged-journal"
  grep -q "behind=1" "$T/journal.log" && ok "local-main-diverged-journal-carries-counts" || bad "local-main-diverged-journal-carries-counts"
  [ "$(git -C "$T/clone" rev-parse HEAD)" = "$DIV_MAIN" ] && ok "local-main-diverged-main-untouched" || bad "local-main-diverged-main-untouched"
  # restore for the tests that follow
  git -C "$T/clone" push -q -f origin "$FSHA:main"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main

  # ---- J-1 (c23): PRE-LEG3 ANCESTRY RE-CHECK ------------------------------
  # The gate runs BEFORE the landing lock, so origin/main can move while the
  # chain waits in the queue and the ff-merge performs no rebase of its own.
  # This fixture makes the branch's base genuinely superseded: base a branch on
  # origin/main, then advance origin/main PAST it. The pre-check must name the
  # cause BEFORE attempting the merge, so the operator is never left reading a
  # generic NON-FF whose remedy (rebase) is one of two opposite answers.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" push -q -f origin "$FSHA:main"
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb preanc-feat origin/main
  echo preanc > "$T/clone/preanc.txt"
  echo preanc-side > "$T/clone/base.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "preanc-feat on a base that will be superseded" --trailer "Session-Id: $FIXTURE_SESSION"
  git -C "$T/clone" push -q origin preanc-feat
  PREANC_TIP="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  echo later > "$T/clone/later.txt"
  echo main-side > "$T/clone/base.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "main advances past preanc-feat's base"
  git -C "$T/clone" push -q origin main
  RC=0; OUT="$(run_chain --sha "$PREANC_TIP" --branch preanc-feat 2>&1)" || RC=$?
  check_rc "pre-ancestry-rc5" "$RC" 5
  case "$OUT" in *"STALE-BASE (rc 5, caught BEFORE the merge attempt)"*) ok "pre-ancestry-message" ;; *) bad "pre-ancestry-message: $OUT" ;; esac
  case "$OUT" in *"oc-rebase-safety"*) ok "pre-ancestry-names-the-remedy" ;; *) bad "pre-ancestry-names-the-remedy: $OUT" ;; esac
  # the carry-forward is what makes the remedy affordable rather than a fresh
  # ~25-min gate for identical bytes (Duty-4 n=2520) -- the message must name it
  case "$OUT" in *"--gated-run"*) ok "pre-ancestry-names-the-carry-forward" ;; *) bad "pre-ancestry-names-the-carry-forward: $OUT" ;; esac
  grep -q "LEG3 PRE-ANCESTRY MISS" "$T/journal.log" && ok "pre-ancestry-journal" || bad "pre-ancestry-journal"
  # the whole point of a PRE-check: the generic NON-FF text must NOT be what
  # the operator reads, because it cannot distinguish the two opposite causes
  case "$OUT" in *"NON-FF"*) bad "pre-ancestry-must-not-read-as-non-ff" ;; *) ok "pre-ancestry-not-non-ff" ;; esac
  # the ALREADY-LANDED arm: a tip already contained in origin/main is not a
  # rebase problem either, and must say so rather than advise a rebase
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" checkout -qb landed-feat origin/main
  echo landed > "$T/clone/landed.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "landed-feat"
  git -C "$T/clone" push -q origin landed-feat
  LANDED_TIP="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" merge -q --ff-only landed-feat
  # main must advance PAST the landed tip, or TIP == origin/main and the
  # pre-check correctly falls through as a harmless no-op merge (rc 0) --
  # the ALREADY-LANDED arm is for a tip CONTAINED in a main that moved on.
  echo after > "$T/clone/after.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "main advances past the landed tip"
  git -C "$T/clone" push -q origin main
  RC=0; OUT="$(run_chain --sha "$LANDED_TIP" --branch landed-feat 2>&1)" || RC=$?
  check_rc "pre-ancestry-already-landed-rc5" "$RC" 5
  case "$OUT" in *"ALREADY-LANDED"*) ok "pre-ancestry-already-landed-message" ;; *) bad "pre-ancestry-already-landed-message: $OUT" ;; esac
  case "$OUT" in *"Do NOT re-gate"*) ok "pre-ancestry-already-landed-forbids-regate" ;; *) bad "pre-ancestry-already-landed-forbids-regate: $OUT" ;; esac

  # ---- factory #161: the refusal as a STRUCTURED KEY, not prose ------------
  # The corpus measured in #161 holds 3 structured refusal markers and 37
  # prose ones, and every consumer hand-writes the same substring match
  # against CHAIN_DIE_MSG. The chain now stamps extra.refusal_class on its
  # own tools.log row (exit trap), so a reader filters on a key. The legs
  # below read the row the ALREADY-LANDED chain above just wrote — but
  # run_chain suppresses logging, so this leg re-runs the same fixture with
  # the log ENABLED and a dedicated OC_TOOLS_LOG.
  #
  # THE INVARIANT UNDER TEST, and why the message is asserted too: the key
  # must equal the class the prose names (the #161 corpus-level demand), so
  # the prose leg above and the key leg below are pinned TOGETHER — a fix
  # that changes one without the other reddens here.
  _rl="$T/tools-refusal.log"; : > "$_rl"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$_rl" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --sha "$LANDED_TIP" --branch landed-feat 2>&1)" || RC=$?
  check_rc "refusal-class-chain-rc5" "$RC" 5
  _rl_row="$(grep '"exit":5' "$_rl" 2>/dev/null | tail -1)"
  if [ -n "$_rl_row" ] && jq -e '.extra.refusal_class == "ALREADY-LANDED"' >/dev/null 2>&1 <<<"$_rl_row"; then
    ok "refusal-class-key-on-row"
  else bad "refusal-class-key-on-row: row=$(printf '%s' "$_rl_row" | cut -c1-200)"; fi
  # ... and the key must AGREE with the prose the same run printed
  case "$OUT" in *"ALREADY-LANDED"*) ok "refusal-class-matches-prose" ;; *) bad "refusal-class-matches-prose: $OUT" ;; esac
  # SUPPRESSION ARM: a SUCCESS row must carry NO refusal_class — a field
  # present-but-empty lies about being present.
  _rl2="$T/tools-refusal-ok.log"; : > "$_rl2"
  # The fixture cannot reuse $FSHA: the ALREADY-LANDED leg above advanced
  # origin/main and a re-ship of it is a TRUE rc 5 about the FIXTURE, not about
  # this leg. Same shape as the START-row leg: a fresh branch off the CURRENT
  # origin/main, pushed, then shipped.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  git -C "$T/clone" checkout -qb refusal-ok
  echo refusalclean > "$T/clone/refusal-ok.txt"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm 'refusal-ok fixture' --trailer "Session-Id: $FIXTURE_SESSION"
  _ROSHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q origin refusal-ok
  git -C "$T/clone" checkout -q main
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$_rl2" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
      bash "$SELF" --sha "$_ROSHA" --branch refusal-ok --wait 5 2>&1)" || RC=$?
  check_rc "refusal-class-success-rc" "$RC" 0
  if grep '"exit":0' "$_rl2" 2>/dev/null | tail -1 | jq -e '.extra.refusal_class == null' >/dev/null 2>&1; then
    ok "refusal-class-absent-on-success"
  else bad "refusal-class-absent-on-success: $(grep '"exit":0' "$_rl2" 2>/dev/null | tail -1 | cut -c1-200)"; fi
  # UNIT PINS on the register itself: every rc-5 vocabulary word the header
  # promises, one message-shape each, read off the die sites (not invented).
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
  # rc 3/4/6/7/8/9 map to their code classes
  [ "$(_crc 3 "fork checkout dirty")" = "PRECONDITION" ] && ok "refusal-class-precondition" || bad "refusal-class-precondition"
  [ "$(_crc 4 "GATE-RED")" = "GATE-RED" ] && ok "refusal-class-gate-red" || bad "refusal-class-gate-red"
  [ "$(_crc 6 "gate infra rc=6")" = "INFRA" ] && ok "refusal-class-infra" || bad "refusal-class-infra"
  [ "$(_crc 7 "gate still in flight")" = "GATE-IN-FLIGHT" ] && ok "refusal-class-gate-in-flight" || bad "refusal-class-gate-in-flight"
  [ "$(_crc 8 "SHIP-WAIT-TIMEOUT")" = "SHIP-WAIT-TIMEOUT" ] && ok "refusal-class-ship-wait-timeout" || bad "refusal-class-ship-wait-timeout"
  [ "$(_crc 9 "SHIP-LOCK-TIMEOUT")" = "SHIP-LOCK-TIMEOUT" ] && ok "refusal-class-ship-lock-timeout" || bad "refusal-class-ship-lock-timeout"
  # rc 0 and rc 2 carry NO class: success and usage are not refusals
  [ -z "$(_crc 0 "")" ] && ok "refusal-class-none-on-success" || bad "refusal-class-none-on-success"
  [ -z "$(_crc 2 "unknown arg")" ] && ok "refusal-class-none-on-usage" || bad "refusal-class-none-on-usage"
  # restore for the tests that follow
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # NOTE (#55): the stale-feat branch cleanup that used to live here is GONE with
  # the leg that created it. The old 4c fixture built an AHEAD main on `stale-feat`
  # and then asserted the ff-merge no-op as its remedy; 4c-i/4c-ii now build
  # ahead-feat / div-feat and assert the no-op's ABSENCE. Deleting a branch that
  # no longer exists aborts the whole battery under `set -e` -- which is exactly
  # how this was found (battery died at 109 legs, not on an assertion).

  # 5. gated-sha with fake gh shim
  # #153: IDENTITY IS A TOKEN, NOT A SUBSTRING. oc-ship no longer reads the
  # gated ref off a run's name or headSha (GitHub exposes neither: dispatch
  # inputs are `inputs: null`, and headSha names the CARRIER). It reads the
  # run's event+headBranch, then extracts the 40-hex token from the JOB NAME
  # and compares it EXACTLY. This shim answers THAT contract, parameterised so
  # a leg can vary the single field under test:
  #   FAKE_GH_REF         event+branch of run 11111 (default: carrier dispatch)
  #   FAKE_GH_JOB_SHA     the 40-hex token in the job name (default $FSHA)
  #   FAKE_GH_JOB_SUFFIX  text appended AFTER the token (the substring trap)
  #   FAKE_GH_JOB_CONC    that job's conclusion (default success)
  # Run 22222 is permanently a `push` run on refs/heads/main: it must always be
  # SKIPPED by the DISPATCH arm, which is what makes the positive control prove
  # that arm DISCRIMINATES rather than merely returning the first run it sees.
  #
  # PUSH ARM (factory #295): pr-checks.yml now lives on fork main with
  # `on: push`, so a branch-head push gates itself with no dispatch. The scan
  # queries `api repos/<slug>/actions/runs?head_sha=<40hex>` and adopts a green
  # run on EXACTLY the sha being shipped. Parameterised so each leg varies one
  # field:
  #   FAKE_GH_PUSH_ROWS   rows the api arm returns (id<TAB>head_sha<TAB>path);
  #                       EMPTY by default, so every pre-#295 leg keeps reading
  #                       a scan with no push run in it at all
  #   FAKE_GH_PUSH_JOB_SHA  the 40-hex token in the PUSH run's job name
  #   FAKE_GH_PUSH_JOB_CONC that job's conclusion (default success)
  # Run 33333 is permanently a push run for a DIFFERENT sha: it exists so a leg
  # can prove head_sha discrimination cannot be bought by a matching job name.
  # A 40-hex that is NOT $FSHA, for the "push run on a different sha" control.
  # Computed by flipping FSHA's FIRST character so it stays a well-formed sha
  # without claiming to name a commit that exists: the scan must refuse it on
  # the head_sha comparison, which happens BEFORE any git lookup.
  if [ "${FSHA:0:1}" = "a" ]; then OTHER_SHA_AT_FIXTURE="b${FSHA:1}"; else OTHER_SHA_AT_FIXTURE="a${FSHA:1}"; fi
  cat > "$T/fake-gh" <<EOF
#!/usr/bin/env bash
case "\$*" in
  *"run list"*)
    printf '%s\n' 11111 22222
    ;;
  *"run view 11111"*"event,headBranch"*)
    printf '%s\n' "\${FAKE_GH_REF:-workflow_dispatch ci/quick-build-linux}"
    ;;
  *"run view 11111"*"--json jobs"*)
    printf 'PR-lane gates (%s)%s\t%s\n' "\${FAKE_GH_JOB_SHA:-$FSHA}" "\${FAKE_GH_JOB_SUFFIX:-}" "\${FAKE_GH_JOB_CONC:-success}"
    ;;
  *"run view 22222"*"event,headBranch"*)
    printf '%s\n' "push refs/heads/main"
    ;;
  # PUSH ARM (#295): the exact-sha query. Default EMPTY so no pre-#295 leg
  # suddenly finds a push run it never expected.
  #
  # THE SHA IS READ FROM THE QUERY, never restated by the fixture. An earlier
  # leg rewrites the clone's branch, so $FSHA (the fixture's original HEAD) is
  # NOT the sha a later leg ships — a fixture that hard-coded $FSHA into the
  # rows answered "no push run for this sha" and the positive arm went red for
  # a reason that had nothing to do with the scan. FAKE_GH_PUSH_ROWS carries NO
  # sha: the row's head_sha is taken from the URL, so the answer always agrees
  # with the question. FAKE_GH_PUSH_SHA overrides it, for the negative control
  # that must return a run for a DIFFERENT commit than the one queried.
  # NOTE: `?` is a ONE-CHARACTER GLOB in a case pattern, so it must live in
  # single quotes. Written in double quotes this arm never matched the literal
  # `runs?head_sha=` URL and the push arm silently saw zero rows.
  *"api repos/"*'actions/runs?head_sha='*)
    if [ -n "\${FAKE_GH_PUSH_ROWS:-}" ]; then
      # EVERY `$` here is `\$` on purpose: this heredoc delimiter is UNQUOTED,
      # so the parent shell expands what it sees while WRITING the shim. A bare
      # `$*` was expanded to the selftest's own (empty) argv, baking `_all=""`
      # into the shim — so the row's head_sha came out empty, the caller dropped
      # it on the 40-hex test, and the push arm reported zero rows for a reason
      # that lived entirely in the fixture. Escaping is what makes the body the
      # CHILD's code rather than the parent's.
      # Also: `\${*##pat}` strips from EACH positional parameter and re-joins
      # them, yielding "api <sha>" — a non-sha. Capture into a SCALAR first.
      _all="\$*"; _q="\${_all##*head_sha=}"; _q="\${_q%%&*}"
      printf '%s\t%s\t%s\n' "\${FAKE_GH_PUSH_ROWS}" "\${FAKE_GH_PUSH_SHA:-\$_q}" "\${FAKE_GH_PUSH_PATH:-.github/workflows/pr-checks.yml}"
    fi
    ;;
  *"run view 44444"*"--json jobs"*)
    printf 'PR-lane gates (%s)\t%s\n' "\${FAKE_GH_PUSH_JOB_SHA:-$FSHA}" "\${FAKE_GH_PUSH_JOB_CONC:-success}"
    ;;
  *"run view 33333"*"--json jobs"*)
    printf 'PR-lane gates (%s)\t%s\n' "\${FAKE_GH_PUSH_JOB_SHA_OTHER:-$OTHER_SHA_AT_FIXTURE}" "\${FAKE_GH_PUSH_JOB_CONC:-success}"
    ;;
  *)
    exit 1
    ;;
esac
exit 0
EOF
  chmod +x "$T/fake-gh"

  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # reset origin/main back to the commit before diverge so feat is fast-forwardable
  git -C "$T/clone" push -q -f origin "$FSHA:main"
  git -C "$T/clone" reset -q --hard origin/main
  # #158 fixture: a contract-faithful gate receipt for the --gated-sha path,
  # where NO stub runs (the run is resolved from `gh run view`). One field per
  # arm is corruptible; `${V-x}` rather than `:-` so an arm can force an EMPTY
  # field and prove the check REFUSES it instead of silently defaulting it.
  gate_receipt() { # $1=run_id $2=tested_sha
    local d="$T/state/oc-deploy/journal"
    mkdir -p "$d"
    jq -n --arg schema "oc-gate-receipt/1" \
      --arg requested_sha "$2" --arg tested_sha "${RCPT_SHA-$2}" \
      --arg carrier_ref "${RCPT_CARRIER-ci/quick-build-linux}" \
      --arg carrier_head "$2" --arg run_id "$1" --arg run_url "" \
      --arg verdict "${RCPT_VERDICT-GREEN}" --arg reason "" \
      --arg ts "${RCPT_TS-$(date -u +%Y-%m-%dT%H:%M:%SZ)}" \
      --arg jobname "PR-lane gates (${RCPT_JOB_SHA-$2})" \
      --arg jobconc "${RCPT_JOB_CONC-success}" \
      '{schema:$schema, requested_sha:$requested_sha, tested_sha:$tested_sha,
        carrier_ref:$carrier_ref, carrier_head:$carrier_head, run_id:$run_id,
        run_url:$run_url, jobs:[{name:$jobname, conclusion:$jobconc}],
        verdict:$verdict, reason:$reason, ts:$ts}' > "$d/gate-$1.json"
  }
  gate_receipt 11111 "$FSHA"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "gated-sha-green" "$RC" 0
  grep -q "LEG1 gate pre-verified GREEN (gh run 11111" "$T/journal.log" && ok "journal-gated-sha" || bad "journal-gated-sha"
  # (#672) THE BANNER MUST NOT CLAIM A MODE THAT NEVER RAN. NO gate leg runs on
  # the --gated-sha path, so the mode is CARRIED-FORWARD. Before #672 the banner
  # was computed from FAST_GATE alone and printed "GATE MODE = FAST ... the
  # all-features TEST leg does NOT run" over a gate BORROWED from an earlier
  # run whose test leg may well have run (measured 2026-09-28, lane c2ba4ef2:
  # --gated-sha printed FAST while carrying run 36401057885 forward, whose "Run
  # tests" step ran 9970 passed / 0 failed). The detached log this prints to is
  # exactly what a lane cites as its LEG3 receipt, so the false mode was a false
  # evidence claim rather than a cosmetic one.
  case "$OUT" in *"GATE MODE = CARRIED-FORWARD"*) ok "gate-mode-gated-sha-carried-forward" ;; *) bad "gate-mode-gated-sha-carried-forward: $OUT" ;; esac
  case "$OUT" in *"GATE MODE = FAST"*) bad "gate-mode-gated-sha-claims-fast (no leg ran)" ;; *) ok "gate-mode-gated-sha-does-not-claim-fast" ;; esac
  grep -q "GATE MODE CARRIED-FORWARD" "$T/journal.log" && ok "gate-mode-journal-carried-forward" || bad "gate-mode-journal-carried-forward"
  # ---- #158: LEG1 CONSUMES THE GATE RECEIPT -------------------------------
  # Before this, LEG1 adopted a run on IDENTITY alone (a green run whose job
  # name carried our sha) and LEG2 bound an artifact to it: nothing proved the
  # GREEN was ABOUT the sha being shipped. Every arm below corrupts exactly ONE
  # binding, so a leg that reddens on all of them cannot be told from one that
  # reddens on any — the discriminator discipline the #85 stubs also use.
  # (a) POSITIVE CONTROL: a well-formed receipt naming this sha SHIPS and the
  #     journal names it. Without this, every refusal arm would pass on a check
  #     that never executed at all.
  grep -q "LEG1 gate receipt OK — run 11111 tested $FSHA GREEN" "$T/journal.log" \
    && ok "receipt-consumed-positive-control" || bad "receipt-consumed-positive-control"
  # (b) ABSENT: the run resolved, but nothing on disk says what it verified.
  rm -f "$T/state/oc-deploy/journal/gate-11111.json"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-absent-refused" "$RC" 4
  case "$OUT" in *"rc 1"*) ok "receipt-absent-names-its-class" ;; *) bad "receipt-absent-names-its-class: $OUT" ;; esac
  # ...and it must say WHICH absence. Without the `-f` guard the check still
  # refuses — jq reads a missing file, returns an empty schema, and the class
  # becomes rc 2 "malformed" — so a leg asserting only rc 4 would stay green
  # over a check that had lost the ability to tell "nothing on disk" from
  # "something corrupt on disk". Those are different repairs (re-run the gate
  # to WRITE a receipt vs. investigate a corrupt one), so the message is
  # asserted, not just the code.
  case "$OUT" in *"no receipt at"*) ok "receipt-absent-says-nothing-on-disk" ;;
                 *) bad "receipt-absent-says-nothing-on-disk: $OUT" ;; esac
  # (c) SHA MISMATCH — and the carried-forward-rebase case with it: a patch-id
  #     carry-forward rewrites the sha, so a receipt naming the old one cannot
  #     authorize the new one BY DESIGN. Both refuse rc 3; do not loosen it.
  RCPT_SHA="1111111111111111111111111111111111111111"; gate_receipt 11111 "$FSHA"; unset RCPT_SHA
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-sha-mismatch-refused" "$RC" 4
  case "$OUT" in *"rc 3"*) ok "receipt-sha-mismatch-names-its-class" ;; *) bad "receipt-sha-mismatch-names-its-class: $OUT" ;; esac
  # (d) WRONG CARRIER: right sha, wrong INSTRUMENT. The receipt proves a green
  #     about a workflow this chain will never run, and nothing above
  #     discriminates it because the sha matches.
  RCPT_CARRIER="ci/some-other-lane"; gate_receipt 11111 "$FSHA"; unset RCPT_CARRIER
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-wrong-carrier-refused" "$RC" 4
  case "$OUT" in *"rc 8"*) ok "receipt-wrong-carrier-names-its-class" ;; *) bad "receipt-wrong-carrier-names-its-class: $OUT" ;; esac
  # (e) NO CARRIER DECLARED: an unnameable instrument is refused, never assumed.
  RCPT_CARRIER=""; gate_receipt 11111 "$FSHA"; unset RCPT_CARRIER
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-no-carrier-refused" "$RC" 4
  case "$OUT" in *"rc 2"*) ok "receipt-no-carrier-names-its-class" ;; *) bad "receipt-no-carrier-names-its-class: $OUT" ;; esac
  # (f) STALE: age cannot make the verdict WRONG about an immutable commit, but
  #     it erodes "the tree still looks the way it did". An unreadable ts is
  #     refused too — "cannot bound the age" must never read as "fresh enough".
  RCPT_TS="2020-01-01T00:00:00Z"; gate_receipt 11111 "$FSHA"; unset RCPT_TS
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-stale-refused" "$RC" 4
  case "$OUT" in *"rc 6"*) ok "receipt-stale-names-its-class" ;; *) bad "receipt-stale-names-its-class: $OUT" ;; esac
  # (f2) UNREADABLE ts: same rc 6 as stale, DIFFERENT reason — and it must be a
  #      separate arm, because "age beyond budget" and "cannot compute the age"
  #      are answered by two different branches of the check. Without this arm
  #      the unreadable branch had NO test at all: deleting it (letting an
  #      unparseable ts fall through to the carrier check and pass) reddened
  #      zero legs, so the "cannot bound the age is not fresh enough" invariant
  #      was asserted only in a comment.
  RCPT_TS="not-a-timestamp"; gate_receipt 11111 "$FSHA"; unset RCPT_TS
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-ts-unreadable-refused" "$RC" 4
  case "$OUT" in *"rc 6"*) ok "receipt-ts-unreadable-names-its-class" ;; *) bad "receipt-ts-unreadable-names-its-class: $OUT" ;; esac
  case "$OUT" in *"unreadable"*) ok "receipt-ts-unreadable-says-why" ;; *) bad "receipt-ts-unreadable-says-why: $OUT" ;; esac
  # (g) NOT GREEN: nothing to carry forward.
  RCPT_VERDICT="RED"; gate_receipt 11111 "$FSHA"; unset RCPT_VERDICT
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-not-green-refused" "$RC" 4
  case "$OUT" in *"rc 4"*) ok "receipt-not-green-names-its-class" ;; *) bad "receipt-not-green-names-its-class: $OUT" ;; esac
  # (g2) #205 P1: AN ADOPTED RECEIPT IS REFUSED — the fact that makes writing a
  #      receipt at ADOPTION time safe. The gate now persists the identity the
  #      moment the pin is known (state:"adopted", NO `verdict` key), so a
  #      watcher killed mid-wait leaves an artifact `oc-gate resume` can recover
  #      from instead of a hole. The whole design rests on this consumer refusing
  #      that artifact: if an adopted receipt shipped, a gate that had merely
  #      STARTED would authorize a deploy.
  #      Written DIRECTLY rather than through gate_receipt(), because the point is
  #      the ABSENT KEY: a fixture that emitted verdict:"" would prove only that
  #      the empty string is refused, and the writer's own `+ {}` branch (which
  #      omits the key) would go untested.
  jq -n --arg schema "oc-gate-receipt/1" --arg sha "$FSHA" \
    '{schema:$schema, state:"adopted", requested_sha:$sha, tested_sha:$sha,
      carrier_ref:"ci/quick-build-linux", carrier_head:$sha, run_id:"11111",
      run_url:"", jobs:[], ts:"2026-11-28T00:00:00Z"}' \
    > "$T/state/oc-deploy/journal/gate-11111.json"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-adopted-refused" "$RC" 4
  case "$OUT" in *"not GREEN"*) ok "receipt-adopted-says-not-green" ;; *) bad "receipt-adopted-says-not-green: $OUT" ;; esac
  #      POSITIVE CONTROL, and it must come AFTER the refusal: the SAME sha, the
  #      SAME run id, only the state/verdict differing. Without it, an arm that
  #      refuses every receipt would pass (g2) while the consumer was broken in
  #      the other direction.
  gate_receipt 11111 "$FSHA"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-adopted-control-green-ships" "$RC" 0
  # (h) A SKIPPED JOB IS NOT EVIDENCE: GREEN whose only job never actually ran.
  RCPT_JOB_CONC="skipped"; gate_receipt 11111 "$FSHA"; unset RCPT_JOB_CONC
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-no-success-job-refused" "$RC" 4
  case "$OUT" in *"rc 10"*) ok "receipt-no-success-job-names-its-class" ;; *) bad "receipt-no-success-job-names-its-class: $OUT" ;; esac
  case "$OUT" in *"not one of them concluded success"*) ok "receipt-no-success-job-says-why" ;;
                 *) bad "receipt-no-success-job-says-why: $OUT" ;; esac
  # (h2) MISSING BLOCKING JOB: the receipt carries NO job at all. This is a
  #      DIFFERENT state from (h) — there a job existed and was skipped; here
  #      nothing in the receipt attests that any job ran, so the GREEN has no
  #      job behind it. It shares rc 5 with (h) because both mean "no job
  #      evidence", but the message must NAME which one, or a lane cannot tell
  #      a corrupt receipt from a skipped gate job.
  jq 'del(.jobs)' "$T/state/oc-deploy/journal/gate-11111.json" > "$T/rcpt-nojobs.json" \
    && mv "$T/rcpt-nojobs.json" "$T/state/oc-deploy/journal/gate-11111.json"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-missing-blocking-job-refused" "$RC" 4
  case "$OUT" in *"rc 5"*) ok "receipt-missing-blocking-job-names-its-class" ;; *) bad "receipt-missing-blocking-job-names-its-class: $OUT" ;; esac
  case "$OUT" in *"NO job at all"*) ok "receipt-missing-blocking-job-says-which-state" ;;
                 *) bad "receipt-missing-blocking-job-says-which-state: $OUT" ;; esac
  # (h3) SELF-CONTRADICTORY RECEIPT: verdict says GREEN, and a job inside it
  #      says failure. The writer derives both fields from the same job list, so
  #      oc-gate cannot produce this — it is a corrupt/hand-assembled receipt,
  #      and a green over a failed job is exactly the false green the check
  #      exists to refuse. DISTINCT code (rc 9), because the remedy is "re-run
  #      the gate", not "the gate job was skipped".
  gate_receipt 11111 "$FSHA"
  jq '.jobs += [{"name":"PR-lane gates ('"$FSHA"')","conclusion":"failure"}]' \
    "$T/state/oc-deploy/journal/gate-11111.json" > "$T/rcpt-failed.json" \
    && mv "$T/rcpt-failed.json" "$T/state/oc-deploy/journal/gate-11111.json"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-non-success-conclusion-refused" "$RC" 4
  case "$OUT" in *"rc 9"*) ok "receipt-non-success-conclusion-names-its-class" ;; *) bad "receipt-non-success-conclusion-names-its-class: $OUT" ;; esac
  case "$OUT" in *"non-success conclusion"*) ok "receipt-non-success-conclusion-says-why" ;;
                 *) bad "receipt-non-success-conclusion-says-why: $OUT" ;; esac
  # CONTROL: an ADVISORY job (conclusion neutral) beside a successful gate job
  # is NOT a contradiction — the carrier adds non-blocking jobs by design. If
  # this arm reddened, the rc-9 guard would be refusing every real receipt.
  gate_receipt 11111 "$FSHA"
  jq '.jobs += [{"name":"PR-lane all-features tests (non-blocking)","conclusion":"neutral"}]' \
    "$T/state/oc-deploy/journal/gate-11111.json" > "$T/rcpt-neutral.json" \
    && mv "$T/rcpt-neutral.json" "$T/state/oc-deploy/journal/gate-11111.json"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-advisory-neutral-job-control" "$RC" 0
  gate_receipt 11111 "$FSHA"
  # (i) THE PASSING JOB MUST NAME THE SHA: a success for some other commit is
  #     not evidence about this one (#631 measured what a loose name match costs).
  RCPT_JOB_SHA="2222222222222222222222222222222222222222"; gate_receipt 11111 "$FSHA"; unset RCPT_JOB_SHA
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-job-names-other-sha-refused" "$RC" 4
  case "$OUT" in *"rc 7"*) ok "receipt-job-names-other-sha-names-its-class" ;; *) bad "receipt-job-names-other-sha-names-its-class: $OUT" ;; esac
  # (j) MALFORMED: a corrupt receipt is a DEFECT, not an absent one — rc 2 says
  #     re-gate, rc 1 would say the writer never ran.
  jq -n --arg s "$FSHA" '{schema:"something-else/2", tested_sha:$s}' \
    > "$T/state/oc-deploy/journal/gate-11111.json"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-malformed-refused" "$RC" 4
  case "$OUT" in *"rc 2"*) ok "receipt-malformed-names-its-class" ;; *) bad "receipt-malformed-names-its-class: $OUT" ;; esac
  # Leave a GOOD receipt behind: later arms and tests share $T/state, and a
  # corrupt one left here would redden an unrelated leg for the wrong reason.
  gate_receipt 11111 "$FSHA"
  # (k) ARTIFACT-STAGE SHA BINDING (reviewer gap). A receipt that proves a GREEN
  #     about $FSHA is worth nothing if the sha LEG4 hands to `oc-deploy ship`
  #     is some other commit: the receipt would be evidence about a subject the
  #     deploy never receives. LEG4 builds the ship argv from $SHA and the fake
  #     deploy records that argv VERBATIM (it logged --wait for the 3e arm), so
  #     the binding is assertable at the stage where it exists. The mutation
  #     that must redden this leg is a one-line LEG4 edit handing `ship`
  #     anything but $SHA ($GATED_SHA is empty on a fresh dispatch).
  #     SCOPE: this arm binds the receipt's subject to the deploy's --sha — the
  #     stage that hands the sha over. What it does NOT cover is whether the run
  #     that went GREEN actually built that sha, or whether the bytes on disk are
  #     the verified artifact; those two verdicts are consumed by LEG4b/LEG5b and
  #     asserted in the "#158: LEG4b/LEG5b CONSUME THE TWO VERIFIER VERDICTS"
  #     block below (it used to say here that `oc-ship` never invoked the two
  #     verifiers, which was true then and is false now).
  rm -f "$T/journal.log" "$T/deploy-argv.log"
  RC=0; OUT="$(FAKE_SHIP_LOG="$T/deploy-argv.log" OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "artifact-stage-chain-green" "$RC" 0
  grep -q "LEG1 gate receipt OK" "$T/journal.log" \
    && ok "artifact-stage-receipt-consumed" || bad "artifact-stage-receipt-consumed"
  grep -qE -- "--sha $FSHA( |$)" "$T/deploy-argv.log" 2>/dev/null \
    && ok "artifact-stage-sha-bound" \
    || bad "artifact-stage-sha-bound: $(cat "$T/deploy-argv.log" 2>/dev/null || echo '<no ship call recorded>')"
  # (l) CARRIER ABSENT vs EMPTY: the SAME class, deliberately, and this arm pins
  #     that they are not distinguished. An empty carrier_ref (arm e) and a
  #     receipt with NO carrier_ref key both mean "this verdict cannot be bound
  #     to an instrument", so both refuse rc 2. The distinction that would be
  #     wrong is the asymmetric one: reading a MISSING key as "no opinion,
  #     therefore allow" is the loosest possible reading of an absent field, and
  #     it is exactly the reading a corrupt writer produces.
  jq 'del(.carrier_ref)' "$T/state/oc-deploy/journal/gate-11111.json" > "$T/rcpt-nocarrier.json" \
    && mv "$T/rcpt-nocarrier.json" "$T/state/oc-deploy/journal/gate-11111.json"
  RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "receipt-carrier-absent-refused" "$RC" 4
  case "$OUT" in *"rc 2"*) ok "receipt-carrier-absent-same-class-as-empty" ;; *) bad "receipt-carrier-absent-same-class-as-empty: $OUT" ;; esac
  # restore the good receipt for 5b and everything after it
  gate_receipt 11111 "$FSHA"
  # ---- #158: LEG4b/LEG5b CONSUME THE TWO VERIFIER VERDICTS ----------------
  # The receipt legs above prove the GREEN was ABOUT $FSHA. They do not prove
  # the carrier RUN that produced the GREEN built $FSHA, nor that the bytes on
  # disk are the artifact whose identity gates passed — and "this run is
  # evidence about this sha" is a claim about BOTH. oc-ship therefore asks the
  # two tools that own those questions, through their own CLIs, and refuses on
  # their verdict (rc 4 reused: a chain bookkeeping fault, no new rc class).
  # Every arm below removes exactly ONE binding, so a leg that reddens on all
  # of them cannot be told from one that reddens on any.
  # The verifiers are STUBBED for the whole suite (OC_VERIFY_JOB_BIN /
  # OC_VERIFY_ARTIFACT_BIN exported at fixture setup): a real oc-verify-job
  # shells out to gh, i.e. network inside a selftest, and a real
  # oc-verify-artifact would read the box's installed binary.
  # POSITIVE CONTROL: both verdicts consumed, the chain ships, and BOTH argv
  # lines name $FSHA — without this, every refusal arm below would pass on a
  # stage that never executed at all.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "bind-positive-control" "$RC" 0
  grep -q "LEG4 verify-job OK run=4242 sha=$FSHA" "$T/journal.log" \
    && ok "bind-positive-journal-build" || bad "bind-positive-journal-build: $(grep -c . "$T/journal.log" 2>/dev/null) journal lines"
  grep -q "LEG5 verify-artifact OK sha=$FSHA run=4242" "$T/journal.log" \
    && ok "bind-positive-journal-artifact" || bad "bind-positive-journal-artifact"
  # WHAT was asked, not just that something was asked: the build verdict must be
  # about the run oc-deploy polled AND the sha being shipped.
  grep -qF "4242 $FSHA" "$T/vj.log" 2>/dev/null \
    && ok "bind-positive-job-asked-about-run-and-sha" \
    || bad "bind-positive-job-asked-about-run-and-sha: $(cat "$T/vj.log" 2>/dev/null || echo '<verifier never called>')"
  # The artifact verdict must name the sha as its --source AND pin the bytes it
  # expects to the identity oc-swap recorded — an unpinned artifact check would
  # verify "some binary".
  ART_SHA="$(sha256sum "$T/fake-swapped" | awk '{print $1}')"
  grep -qF -- "--source $FSHA" "$T/va.log" 2>/dev/null \
    && ok "bind-positive-artifact-asked-about-sha" \
    || bad "bind-positive-artifact-asked-about-sha: $(cat "$T/va.log" 2>/dev/null || echo '<verifier never called>')"
  grep -qF -- "--run-id 4242" "$T/va.log" 2>/dev/null \
    && ok "bind-positive-artifact-asked-about-run" || bad "bind-positive-artifact-asked-about-run"
  grep -qF -- "--expect-sha $ART_SHA" "$T/va.log" 2>/dev/null \
    && ok "bind-positive-artifact-pins-installed-bytes" \
    || bad "bind-positive-artifact-pins-installed-bytes: expected --expect-sha $ART_SHA"
  # THE ACCEPTANCE LEG ITSELF (#158): the SAME SHA seen at all THREE stages.
  # The three legs above each prove their own stage ran and named *a* sha; none
  # of them proves the three stages named the SAME one, which is the whole
  # claim ("the GREEN was about the commit whose build is the bytes on disk").
  # Read off the ONE journal of the ONE chain above, so the three readings
  # cannot come from three different runs. A leg that grepped only the journal
  # for "$FSHA" would pass on a chain whose stages each named a DIFFERENT sha,
  # so the stage prefix is part of every pattern.
  _3_gate="$(grep -c "LEG1 gate receipt OK — run 11111 tested $FSHA GREEN" "$T/journal.log" 2>/dev/null || true)"
  _3_build="$(grep -c "LEG4 verify-job OK run=4242 sha=$FSHA" "$T/journal.log" 2>/dev/null || true)"
  _3_art="$(grep -c "LEG5 verify-artifact OK sha=$FSHA run=4242" "$T/journal.log" 2>/dev/null || true)"
  if [ "${_3_gate:-0}" -ge 1 ] && [ "${_3_build:-0}" -ge 1 ] && [ "${_3_art:-0}" -ge 1 ]; then
    ok "receipt-consumed-same-sha-at-all-three-stages"
  else
    bad "receipt-consumed-same-sha-at-all-three-stages: gate=$_3_gate build=$_3_build artifact=$_3_art (each must be >=1 in ONE journal)"
  fi
  # ...and the three NAMED the sha the receipt itself pins, not merely the
  # string the chain was told to ship: read the receipt the gate consumed and
  # compare it to the sha both verifiers were asked about.
  _3_rcpt_sha="$(jq -r '.tested_sha // ""' "$T/state/oc-deploy/journal/gate-11111.json" 2>/dev/null || true)"
  if [ "$_3_rcpt_sha" = "$FSHA" ] \
     && grep -qF "4242 $FSHA" "$T/vj.log" 2>/dev/null \
     && grep -qF -- "--source $FSHA" "$T/va.log" 2>/dev/null; then
    ok "receipt-subject-equals-build-and-artifact-subject"
  else
    bad "receipt-subject-equals-build-and-artifact-subject: receipt=$_3_rcpt_sha vj=$(tail -n 1 "$T/vj.log" 2>/dev/null) va=$(tail -n 1 "$T/va.log" 2>/dev/null)"
  fi
  # CONTROL for the leg above: the same three greps must FAIL on a sha that is
  # not the shipped one, so the pattern set is not satisfied by any 40-hex.
  _3_other="1111111111111111111111111111111111111111"
  if grep -q "LEG4 verify-job OK run=4242 sha=$_3_other" "$T/journal.log" 2>/dev/null \
     || grep -qF -- "--source $_3_other" "$T/va.log" 2>/dev/null; then
    bad "three-stage-same-sha-control: an unrelated sha matched the stage patterns"
  else
    ok "three-stage-same-sha-control"
  fi
  # BUILD REFUSAL (verifier rc 4 = REF-MISMATCH): the carrier run is GREEN but
  # it built another commit. rc 4, the verifier's own diagnosis surfaced, and
  # the chain must NOT reach the swap — the message claims "nothing was
  # swapped", so this arm MEASURES that claim instead of trusting it.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  RC=0; OUT="$(FAKE_VJ_RC=4 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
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
  RC=0; OUT="$(FAKE_VA_RC=4 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "bind-artifact-mismatch-refused" "$RC" 4
  case "$OUT" in *"ARTIFACT-IDENTITY-UNBOUND"*) ok "bind-artifact-mismatch-names-binding" ;;
                 *) bad "bind-artifact-mismatch-names-binding: $OUT" ;; esac
  case "$OUT" in *"SHA-MISMATCH"*) ok "bind-artifact-mismatch-surfaces-verifier-diagnosis" ;;
                 *) bad "bind-artifact-mismatch-surfaces-verifier-diagnosis: $OUT" ;; esac
  [ "$(cat "$T/state/deployed.sha" 2>/dev/null)" = "$FSHA" ] \
    && ok "bind-artifact-mismatch-swap-did-happen" \
    || bad "bind-artifact-mismatch-swap-did-happen: marker=$(cat "$T/state/deployed.sha" 2>/dev/null || echo '<absent>')"
  grep -q "DONE SWAPPED" "$T/journal.log" \
    && bad "bind-artifact-mismatch-claimed-done: a refused artifact still printed the DONE/SWAPPED claim" \
    || ok "bind-artifact-mismatch-no-done-claim"
  # RUN IDENTITY, not just the sha: an artifact built by ANOTHER run is not the
  # build this chain verified, however green that other run was. The swap
  # records a different run in deployed.meta.json; nothing else differs.
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  RC=0; OUT="$(FAKE_META_RUN_ID=9999 FAKE_VJ_LOG="$T/vj.log" FAKE_VA_LOG="$T/va.log" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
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
  RC=0; OUT="$(OC_VERIFY_JOB_BIN="$T/no-such-verifier" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "bind-job-verifier-absent-refused" "$RC" 4
  case "$OUT" in *"BUILD-IDENTITY-UNBOUND"*) ok "bind-job-verifier-absent-names-binding" ;;
                 *) bad "bind-job-verifier-absent-names-binding: $OUT" ;; esac
  case "$OUT" in *"never produced is not a verdict"*) ok "bind-job-verifier-absent-says-why" ;;
                 *) bad "bind-job-verifier-absent-says-why: $OUT" ;; esac
  rm -f "$T/journal.log" "$T/vj.log" "$T/va.log" "$T/state/deployed.sha"
  RC=0; OUT="$(OC_VERIFY_ARTIFACT_BIN="$T/no-such-verifier" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "bind-artifact-verifier-absent-refused" "$RC" 4
  case "$OUT" in *"ARTIFACT-IDENTITY-UNBOUND"*) ok "bind-artifact-verifier-absent-names-binding" ;;
                 *) bad "bind-artifact-verifier-absent-names-binding: $OUT" ;; esac
  case "$OUT" in *"never produced is not a verdict"*) ok "bind-artifact-verifier-absent-says-why" ;;
                 *) bad "bind-artifact-verifier-absent-says-why: $OUT" ;; esac
  # 5b. Duty-4 n=2520: a METADATA-ONLY rebase rewrites the sha while the patch
  # is unchanged, so strict sha equality voided a GREEN gate by construction
  # (measured 2026-09-25: ONE patch, THREE shas, THREE full ~25-min gates). The
  # twin below is built by amending only the commit DATE: same tree, same
  # parent, same diff -> same patch-id, different sha.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q --detach "$FSHA"
  GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" git -C "$T/clone" commit -q --amend --no-edit --date="2020-01-01T00:00:00Z"
  TWIN="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" tag -f rebasetwin "$TWIN" >/dev/null 2>&1 || true
  if [ "$TWIN" = "$FSHA" ]; then
    bad "gated-sha-rebase-twin: fixture failed to build a distinct sha"
  else
    ok "gated-sha-rebase-twin: ${FSHA:0:8} -> ${TWIN:0:8}"
    if oc_same_patch "$T/clone" "$FSHA" "$TWIN"; then
      ok "gated-sha-rebase-patchid-equal"
    else
      bad "gated-sha-rebase-patchid-equal: twin is NOT content-identical (fixture broken)"
    fi
    git -C "$T/clone" checkout -q main
    git -C "$T/clone" reset -q --hard origin/main
    # #153: a content-identical rebase is visible on the tracker ONLY as a job
    # name carrying the PRE-rebase sha, which is exactly the SECOND probe the
    # exact-token scan makes ($SHA first, $GATED_SHA second). Without this the
    # job name carries $FSHA, probe 1 matches, and the leg silently stops
    # exercising the carry-forward path at all.
    RC=0; OUT="$(FAKE_GH_JOB_SHA="$TWIN" OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$TWIN" 2>&1)" || RC=$?
    check_rc "gated-sha-rebase-carried" "$RC" 0
    case "$OUT" in *"LEG1 gate MATCHED by patch-id"*) ok "gated-sha-rebase-loud" ;; *) bad "gated-sha-rebase-loud: $OUT" ;; esac
  fi

  # 5b-rcpt. #158 REVIEWER GAP: the carry-forward and the receipt TOGETHER.
  # 5b proves a content-identical rebase CARRIES the gate forward, but it ships
  # $FSHA while the receipt ALSO names $FSHA — so the receipt check passes on
  # that leg and the refusal it exists for is never exercised. The state that
  # actually happens in production is the one below: the gate ran BEFORE the
  # rebase, so the receipt names the OLD commit by design, and the chain ships
  # the NEW one. rc 3 must fire there, and the carry-forward line must ALREADY
  # be on stderr — otherwise this leg would pass on a chain that refused before
  # it ever compared patch-ids, which is a different check answering a different
  # question ("is this sha the gated sha?", not "may this rebase carry it?").
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q --detach "$FSHA"
  GIT_COMMITTER_DATE="2020-03-03T00:00:00Z" git -C "$T/clone" commit -q --amend --no-edit --date="2020-03-03T00:00:00Z"
  TWIN_RCPT="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  if [ "$TWIN_RCPT" = "$FSHA" ]; then
    bad "carried-forward-rebase-refused-no-receipt: fixture failed to move the sha"
  else
    # the receipt the gate wrote BEFORE the rebase: it names $FSHA, and the
    # chain below ships $TWIN_RCPT.
    gate_receipt 11111 "$FSHA"
    RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$TWIN_RCPT" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
    check_rc "carried-forward-rebase-refused-no-receipt" "$RC" 4
    case "$OUT" in *"rc 3"*) ok "carried-forward-rebase-refusal-names-its-class" ;; *) bad "carried-forward-rebase-refusal-names-its-class: $OUT" ;; esac
    case "$OUT" in *"MATCHED by patch-id"*) ok "carried-forward-rebase-reached-the-carry-forward" ;; *) bad "carried-forward-rebase-reached-the-carry-forward (refused before the patch-id comparison): $OUT" ;; esac
    # ---- #325: THE JOURNAL MUST NOT PROMISE A CARRY THE NEXT CHECK REVOKES.
    # This leg IS the #1190 incident: the receipt names the PRE-rebase sha, so the
    # unconditional receipt check refuses rc 3 by design. Before #325 the LEG1 line
    # read "carrying the gate forward", so a lane reading the journal was told the
    # carry was GRANTED and then got a refusal naming the opposite conclusion --
    # it cost three re-arms and a misdiagnosis. Two negative asserts (a re-added
    # promise reddens them) plus the positive one above.
    case "$OUT" in *"carrying the gate forward"*) bad "325-no-promised-carry: LEG1 still claims a carry the receipt check revokes" ;; *) ok "325-no-promised-carry" ;; esac
    grep -q "carrying the gate forward" "$T/journal.log" && bad "325-journal-no-promised-carry: the journal still records a granted carry" || ok "325-journal-no-promised-carry"
    # ...and the refusal must name BOTH remedies: a re-gate, and oc-land, which
    # exists precisely to land a patch-identical rebase on the gate it earned.
    case "$OUT" in *"oc-land"*) ok "325-refusal-names-oc-land" ;; *) bad "325-refusal-names-oc-land (the cheaper remedy is not offered): $OUT" ;; esac
    case "$OUT" in *"--gated-run <new id>"*) ok "325-refusal-names-regate" ;; *) bad "325-refusal-names-regate: $OUT" ;; esac
    # MUTATION GUARD: the match line must still SAY it is a match, or the leg above
    # would pass on a chain that never compared patch-ids at all.
    case "$OUT" in *"the carry is NOT granted here"*) ok "325-match-says-carry-not-granted" ;; *) bad "325-match-says-carry-not-granted: $OUT" ;; esac
    # CONTROL, MEASURED 2026-12-06: the FIRST version of the negative assert above
    # grepped $OUT for "carrying the gate forward" -- a string that only ever
    # appeared in the JOURNAL. The stderr line said "carried forward" instead, so
    # restoring the old printf left the suite 674/0 GREEN (mutation B, run
    # 6561744c-f35f-405a-8165-28ac3b20be4e): the assert tested a phrasing the
    # output could never contain. Both surfaces are now asserted with the string
    # their own site actually emitted, and mutation B reddens this leg.
    case "$OUT" in *"carried forward"*) bad "325-no-carried-forward-on-stderr: stderr still claims a granted carry" ;; *) ok "325-no-carried-forward-on-stderr" ;; esac
  fi
  # restore the good receipt: 5c and the sections after it share $T/state.
  gate_receipt 11111 "$FSHA"

  # 5c. CONTROL: a gated-sha whose CONTENT genuinely differs must still die rc 2.
  # Without this arm the content leg could silently degrade into a blanket
  # acceptance of any mismatched sha, which is worse than the defect it fixes.
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # NOTE: `main` is NOT usable here — an earlier leg force-pushed it to $FSHA,
  # so rev-parse main == SHA and the equality check passes trivially (this leg
  # failed that way on first run). Build a twin with a REAL tree change instead.
  git -C "$T/clone" checkout -q --detach "$FSHA"
  printf 'control\n' >> "$T/clone/README.md"
  git -C "$T/clone" add README.md
  GIT_COMMITTER_DATE="2020-01-02T00:00:00Z" git -C "$T/clone" commit -q --amend --no-edit --date="2020-01-02T00:00:00Z"
  OTHER="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  if [ "$OTHER" = "$FSHA" ] || oc_same_patch "$T/clone" "$FSHA" "$OTHER"; then
    bad "gated-sha-different-content: fixture built a CONTENT-IDENTICAL twin (control is vacuous)"
  else
    RC=0; OUT="$(OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$OTHER" 2>&1)" || RC=$?
    # #249: this leg asserted the DEFECTIVE rc 2 (it was the only leg pinning
    # the mismatch path, and it pinned it at the wrong code). rc 4 is the class
    # every sibling --gated-* pre-verify refusal uses and the one editor-ship.md
    # documents; re-verified that the sibling arms at oc-ship:2042-2046 and the
    # :2138 gated-sha verification all die 4 before flipping this.
    check_rc "gated-sha-different-content" "$RC" 4
    case "$OUT" in *"LEG1 gate MATCHED by patch-id"*) bad "gated-sha-different-content-no-carry: carried a gate across DIFFERENT content" ;; *) ok "gated-sha-different-content-no-carry" ;; esac
  fi

  # 5d. #153: IDENTITY IS A TOKEN, NOT A SUBSTRING.
  # The pre-#153 scan matched `select(.name | contains($SHA))` on the RUN name.
  # That is not proof of identity: it accepts an ABBREVIATED sha and it accepts
  # any name that merely CONTAINS those bytes. GitHub exposes no dispatch inputs
  # (`inputs: null`, measured 2026-11-23 on run 45183001870) and headSha names
  # the CARRIER, so the job name is the sole identity carrier -- and only TOKEN
  # EQUALITY establishes it. Leg 5 above is the POSITIVE CONTROL for this block:
  # it keeps these three from passing on a scan that never matches anything.
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main

  # (a) CONTAINS != IDENTITY. The job name carries a DIFFERENT 40-hex as its own
  # token and $FSHA only as trailing text. `contains($SHA)` adopts this; exact
  # token equality must refuse it.
  _f1="${FSHA:0:1}"
  if [ "$_f1" = "a" ]; then _nf=b; else _nf=a; fi
  SUBSHA="$_nf${FSHA:1}"
  if [ "$SUBSHA" = "$FSHA" ]; then
    bad "153-substring: fixture built an identical sha"
  else
    rm -f "$T/journal.log"
    RC=0; OUT="$(FAKE_GH_JOB_SHA="$SUBSHA" FAKE_GH_JOB_SUFFIX=" for $FSHA" OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
    check_rc "153-substring-is-not-identity" "$RC" 4
    # Read the JOURNAL, not $OUT: the pre-verified line is journalled, never
    # printed, so an $OUT grep here could never go red (found by mutation:
    # this check stayed green while M1 adopted the substituted run).
    if grep -q "LEG1 gate pre-verified GREEN" "$T/journal.log" 2>/dev/null; then
      bad "153-substring-was-adopted (contains() would have passed this)"
    else
      ok "153-substring-not-adopted"
    fi
  fi

  # (b) AN ABBREVIATED sha is not the sha. oc_job_sha returns EMPTY for a short
  # token, and an empty token must never compare equal to anything.
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_GH_JOB_SHA="${FSHA:0:12}" OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "153-abbreviated-sha-refused" "$RC" 4
  grep -q "1 job name(s) carried no 40-hex token" "$T/journal.log" && ok "153-abbreviated-counted-as-unpinned" || bad "153-abbreviated-counted-as-unpinned"

  # (c) A RUN OF ANOTHER EVENT is not this gate at all. Reading one as the gate
  # would verify a tree nobody asked about, so it is skipped and COUNTED.
  rm -f "$T/journal.log"
  # THE FOREIGN EVENT MOVED WITH #295: a `push` run is now a legitimate gate
  # receipt, so pinning this leg to `push` would assert the PRE-widening reading
  # and go red for the widening working. `pull_request` is still nobody's gate:
  # pr-checks.yml has no pull_request trigger, so such a run cannot be evidence.
  RC=0; OUT="$(FAKE_GH_REF="pull_request refs/pull/1/merge" OC_GH="$T/fake-gh" run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "153-non-carrier-event-refused" "$RC" 4
  # FAIL-CLOSED VISIBILITY (#153): an unestablished identity must never read as
  # "no run exists" when the real cause is "none of these runs were this gate".
  grep -q "LEG1 identity scan:" "$T/journal.log" && ok "153-population-journalled" || bad "153-population-journalled"
  # THE COUNT MOVED WITH THE WIDENING (#295). Run 22222 is a push run, so it is
  # now COUNTED BY THE PUSH ARM ("1 push run(s) considered") instead of being
  # skipped as a non-dispatch — the old "2 not a carrier workflow_dispatch"
  # assertion pinned the pre-#295 reading, and keeping it would have made the
  # widening look like a regression. Both halves are asserted: the dispatch arm
  # must see ONE skip (run 11111, whose FAKE_GH_REF is overridden to push here)
  # and the push arm must see ONE considered run.
  # THE PRECISE CLAIM OF THE WIDENING: a push run is no longer filed under
  # "not a carrier workflow_dispatch". Both fixture runs are push here, so that
  # counter must be ZERO — before #295 it read 2. Asserting a specific push-arm
  # count is left to its own leg below, because how many runs the chain scans in
  # a given pass is incidental; what MUST hold is that push runs stopped being
  # counted as non-dispatches.
  # (c) overrode run 11111's event to a foreign one, so the dispatch arm sees
  # ONE skip here (22222 is the push run, counted by the push arm).
  grep -q "1 not a carrier workflow_dispatch" "$T/journal.log" && ok "153-population-counts-dispatch-skip" || bad "153-population-counts-dispatch-skip: $(grep -o 'LEG1 identity scan:.*' "$T/journal.log" | tail -1)"
  grep -q "push run(s) considered" "$T/journal.log" && ok "153-population-counts-push-arm" || bad "153-population-counts-push-arm: $(grep -o 'LEG1 identity scan:.*' "$T/journal.log" | tail -1)"

  # 5e. PUSH-ARM ADOPTION (factory #295). A green push run on EXACTLY the sha
  # being shipped is a valid gate: pr-checks.yml runs on every feature-branch
  # push now, so re-dispatching over an existing verdict is the #210 failure
  # shape one layer up. This is the POSITIVE arm; 5f/5g are its controls.
  rm -f "$T/journal.log"
  # DISARM THE DISPATCH ARM: run 11111 is permanently green for $FSHA, so
  # without this the dispatch arm adopts it first and the push arm is never
  # reached — the leg would pass while testing nothing. Pointing that run's job
  # token at another sha leaves the push rows as the only possible source.
  RC=0; OUT="$(FAKE_GH_JOB_SHA="$OTHER_SHA_AT_FIXTURE" FAKE_GH_PUSH_ROWS="44444" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "295-push-adopt-rc" "$RC" 0
  [ "$RC" = 0 ] || { printf 'DIAG 5e journal:\n'; sed -n '/LEG1/,$p' "$T/journal.log" | head -20; printf 'DIAG 5e out:\n%.600s\n' "$OUT"; }
  grep -q "LEG1 gate pre-verified GREEN (gh run 44444" "$T/journal.log" && ok "295-push-adopt-journalled" || bad "295-push-adopt-journalled: $(grep -o 'LEG1 gate.*' "$T/journal.log" | tail -2)"
  # No second gate may be dispatched on an adopted run — the whole point.
  grep -q "LEG1 gate start" "$T/journal.log" && bad "295-push-adopt-no-redispatch (a gate was dispatched over an existing verdict)" || ok "295-push-adopt-no-redispatch"
  # ...and the banner must say CARRIED-FORWARD, not FAST (same law as #672).
  case "$OUT" in *"GATE MODE = CARRIED-FORWARD"*) ok "295-push-adopt-banner-carried-forward" ;; *) bad "295-push-adopt-banner-carried-forward: $OUT" ;; esac

  # 5f. NEGATIVE CONTROL — the SAME green job name on a run whose head_sha is a
  # DIFFERENT commit must be REFUSED. Without this leg, "adopt any green job
  # whose name matches" would pass 5e and verify a tree nobody shipped.
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_GH_JOB_SHA="$OTHER_SHA_AT_FIXTURE" FAKE_GH_PUSH_ROWS="33333" FAKE_GH_PUSH_SHA="$OTHER_SHA_AT_FIXTURE" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "295-push-other-sha-refused" "$RC" 4
  if grep -q "LEG1 gate pre-verified GREEN" "$T/journal.log" 2>/dev/null; then
    bad "295-push-other-sha-not-adopted (adopted a run whose head_sha is another commit)"
  else
    ok "295-push-other-sha-not-adopted"
  fi
  grep -q "1 push run(s) on another sha" "$T/journal.log" && ok "295-push-other-sha-counted" || bad "295-push-other-sha-counted: $(grep -o 'LEG1 identity scan:.*' "$T/journal.log" | tail -1)"

  # 5g. NEGATIVE CONTROL — a green run on the RIGHT sha but from ANOTHER workflow
  # is not the gate. head_sha alone says which commit ran, never which workflow
  # produced the verdict.
  rm -f "$T/journal.log"
  RC=0; OUT="$(FAKE_GH_JOB_SHA="$OTHER_SHA_AT_FIXTURE" FAKE_GH_PUSH_ROWS="44444" FAKE_GH_PUSH_PATH=".github/workflows/release.yml" OC_GH="$T/fake-gh" \
    run_chain --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
  check_rc "295-push-other-workflow-refused" "$RC" 4
  if grep -q "LEG1 gate pre-verified GREEN" "$T/journal.log" 2>/dev/null; then
    bad "295-push-other-workflow-not-adopted (adopted a non-gate workflow's run)"
  else
    ok "295-push-other-workflow-not-adopted"
  fi

  # 5h. NEUTER CONTROL for the push arm: with the adoption write removed the
  # positive arm 5e MUST go red. A leg that passes on a scan with the feature
  # deleted is not testing the feature.
  _neuter="$T/oc-ship-neutered-push"
  sed 's/^          MATCHED_RUN="\$_prid"$/          : # NEUTERED/' "$SELF" > "$_neuter"
  chmod +x "$_neuter"
  if cmp -s "$SELF" "$_neuter"; then
    bad "295-push-neuter-control: sed matched nothing (the control is vacuous)"
  else
    rm -f "$T/journal.log"
    RC=0; OUT="$(FAKE_GH_JOB_SHA="$OTHER_SHA_AT_FIXTURE" FAKE_GH_PUSH_ROWS="44444" OC_GH="$T/fake-gh" \
      OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
      OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$_rl2" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
      OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
        bash "$_neuter" --sha "$FSHA" --branch feat --gated-sha "$FSHA" 2>&1)" || RC=$?
    if grep -q "LEG1 gate pre-verified GREEN (gh run 44444" "$T/journal.log" 2>/dev/null; then
      bad "295-push-neuter-control: the NEUTERED copy still adopted run 44444 (5e is vacuous)"
    else
      ok "295-push-neuter-control: neutered copy does NOT adopt (5e is not vacuous)"
    fi
  fi
  rm -f "$_neuter"


  # 6. gated-run with fake gh shim
  cat > "$T/fake-gh-run" <<'EOF'
#!/usr/bin/env bash
echo "completed success success"
exit 0
EOF
  chmod +x "$T/fake-gh-run"

  # 1f. #92 THE WHOLE POINT, ASSERTED END TO END. A CANCELLED-superseded gate
  # must RE-ARM AS A RESUME: the child waits on the superseder, and NO second
  # gate is dispatched. Both halves are load-bearing -- a re-arm that merely
  # avoids re-dispatching but waits on nothing is a silent no-op, and a resume
  # that also re-dispatches cancels the very run it resumed.
  cat > "$T/fake-gh-resume" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "${FAKE_GH_LOG:-/dev/null}"
# #158: oc-gate resume ADOPTS the superseding run and persists its receipt
# (#157). Without one LEG1 has nothing to bind and a green chain is refused.
# The sha is SELF-DERIVED from the fork checkout the chain was handed, so this
# stub needs no write-time interpolation and cannot go stale.
_rid=""
for a in "$@"; do case "$a" in ''|*[!0-9]*) ;; *) _rid="$a"; break ;; esac; done
[ -n "$_rid" ] && "$(dirname "$0")/write-receipt" "$_rid"
echo "completed success success"
exit 0
EOF
  chmod +x "$T/fake-gh-resume"
  rm -f "$T/journal.log" "$T/prchecks.log" "$T/gh.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-resume" FAKE_GH_LOG="$T/gh.log" \
      FAKE_PRCHECKS_LOG="$T/prchecks.log" FAKE_GATE=infra6 \
      OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
      run_chain --sha "$FSHA" --branch feat --issue 42 2>&1)" || RC=$?
  check_rc "rearm-rc6-resume-ships" "$RC" 0
  grep -q "gate-resume:222" "$T/journal.log" \
    && ok "rearm-rc6-resume-journalled" \
    || bad "rearm-rc6-resume-journalled: [$(grep 'RE-ARM' "$T/journal.log" 2>/dev/null | tr '\n' ' ')]"
  grep -q "run view 222" "$T/gh.log" \
    && ok "rearm-rc6-child-waits-on-superseder" \
    || bad "rearm-rc6-child-waits-on-superseder: [$(cat "$T/gh.log" 2>/dev/null | tr '\n' ' ')]"
  _pd="$(grep -c . "$T/prchecks.log" 2>/dev/null || true)"
  [ "${_pd:-0}" = 1 ] && ok "rearm-rc6-dispatches-exactly-once" \
    || bad "rearm-rc6-dispatches-exactly-once (got ${_pd:-0}: a resume must start nothing)"

  # 1g. #92 GUARD 3 -- the operator opt-out still wins over a NAMED superseder.
  # Without this arm the resume class can be wired in a way that bypasses
  # --no-rearm, and every other arm still passes: the positive control only
  # proves the class fires, never that it can be switched off.
  rm -f "$T/journal.log" "$T/prchecks.log" "$T/gh.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-resume" FAKE_GH_LOG="$T/gh.log" \
      FAKE_PRCHECKS_LOG="$T/prchecks.log" FAKE_GATE=infra6 \
      OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
      run_chain --sha "$FSHA" --branch feat --issue 42 --no-rearm 2>&1)" || RC=$?
  check_rc "norearm-rc6-resume-flag-exit-unchanged" "$RC" 6
  grep -q "RE-ARM" "$T/journal.log" \
    && bad "norearm-rc6-resume-flag-suppresses-restart" \
    || ok "norearm-rc6-resume-flag-suppresses-restart"

  # 1h. #92 GUARD 4 -- the budget bounds a resume exactly as it bounds any other
  # re-arm. MAX=0 is the sharpest form: the class fires but no attempt is spent.
  rm -f "$T/journal.log" "$T/prchecks.log" "$T/gh.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-resume" FAKE_GH_LOG="$T/gh.log" \
      FAKE_PRCHECKS_LOG="$T/prchecks.log" FAKE_GATE=infra6 \
      OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 OC_SHIPCHAIN_REARM_MAX=0 \
      run_chain --sha "$FSHA" --branch feat --issue 42 2>&1)" || RC=$?
  check_rc "norearm-rc6-resume-max0-exit-unchanged" "$RC" 6
  grep -q "RE-ARM" "$T/journal.log" \
    && bad "norearm-rc6-resume-max0-suppresses-restart" \
    || ok "norearm-rc6-resume-max0-suppresses-restart"

  # 1i. #92 GUARD 5 -- REPLACEMENT, NOT APPEND. A pre-existing --gated-run must
  # not survive beside the new one: two flags are last-wins at best and a silent
  # misparse at worst, and a surviving --gated-sha would describe a DIFFERENT
  # gate than the run actually waited on. Asserted against the real function
  # text, extracted from this file, so the arm cannot drift from production.
  sed -n '/^_chain_rearm_argv()/,/^}/p' "$SELF" > "$T/rearm-argv.sh"
  if [ -s "$T/rearm-argv.sh" ]; then
    _av="$(bash -c 'source "$1"; CHAIN_ARGV=(--sha abc --branch feat --gated-run 111 --test-threads 2); _chain_rearm_argv 222' _ "$T/rearm-argv.sh" 2>/dev/null | tr '\n' ' ')"
    _gn="$(grep -o -- '--gated-run' <<< "$_av" | wc -l | tr -d ' ')"
    [ "$_gn" = 1 ] && ok "rearm-rc6-argv-has-one-gated-run" \
      || bad "rearm-rc6-argv-has-one-gated-run (got $_gn): [$_av]"
    case "$_av" in
      *"222"*) ok "rearm-rc6-argv-carries-superseder" ;;
      *) bad "rearm-rc6-argv-carries-superseder: [$_av]" ;;
    esac
    case "$_av" in
      *"111"*) bad "rearm-rc6-argv-drops-stale-gated-run: [$_av]" ;;
      *) ok "rearm-rc6-argv-drops-stale-gated-run" ;;
    esac
  else
    bad "rearm-rc6-argv-extract: _chain_rearm_argv not found in \$SELF"
  fi

  # 1j. #210 -- THE RE-ARM GUARD MUST SEE THE RUN IT WITNESSED. oc-gate names
  # the run it ADOPTED on stderr, which 2>&1 folds into GATE_OUT, so an rc=4
  # death AFTER adoption still carries a run id. Before this fix GATE_RUN_ID was
  # populated only inside the rc=5 loop, so the guard read "nothing dispatched"
  # and re-armed a fresh gate onto a sha whose verdict already existed (measured
  # 2026-11-28: `adopted run=46081853162 ... pin ok` then TLS timeout then rc=4,
  # which bought four gate runs for two shas in 40 minutes).
  #
  # BOTH DIRECTIONS are asserted against the REAL function text. A guard that
  # never fires lets the storm through; a guard that always fires strands every
  # genuine pre-dispatch infra failure, which is the class it exists for.
  sed -n '/^chain_rearm_action()/,/^}/p' "$SELF" > "$T/rearm-action.sh"
  if [ -s "$T/rearm-action.sh" ]; then
    _unwitnessed="$(bash -c 'source "$1"; GATE_RUN_ID=""; CHAIN_DIE_MSG="gate infra rc=4"; chain_rearm_action 6 || true' _ "$T/rearm-action.sh" 2>/dev/null)"
    [ "$_unwitnessed" = "gate-redispatch" ] \
      && ok "rearm-210-unwitnessed-rc4-redispatches" \
      || bad "rearm-210-unwitnessed-rc4-redispatches (got '$_unwitnessed'): an rc=4 naming NO run is exactly the class this guard exists for"
    _witnessed="$(bash -c 'source "$1"; GATE_RUN_ID="46081853162"; CHAIN_DIE_MSG="gate infra rc=4"; chain_rearm_action 6 || true' _ "$T/rearm-action.sh" 2>/dev/null)"
    [ -z "$_witnessed" ] \
      && ok "rearm-210-witnessed-rc4-refuses-redispatch" \
      || bad "rearm-210-witnessed-rc4-refuses-redispatch (got '$_witnessed'): a WITNESSED run must never be re-dispatched"
  else
    bad "rearm-210-extract: chain_rearm_action not found in \$SELF"
  fi

  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-run" run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "gated-run-green" "$RC" 0
  grep -q "LEG1 gate pre-verified GREEN (gh run: 11111 completed success" "$T/journal.log" && ok "journal-gated-run" || bad "journal-gated-run"

  # 6-tt. RETIRED (factory #181; was factory #39's INERT warning): on a
  # CARRY-FORWARD path no gate leg dispatches HERE at all, and the flag is not
  # forwarded on ANY path — the chain must SAY SO. The empty fake-prchecks log
  # stays the control that no second gate was fired.
  rm -f "$T/prchecks.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-run" FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$FSHA" --branch feat --gated-run 11111 --test-threads 2 2>&1)" || RC=$?
  check_rc "test-threads/inert-carry-green" "$RC" 0
  case "$OUT" in *"NOT forwarded on any path"*) ok "test-threads/inert-declared-on-stderr" ;; *) bad "test-threads/inert-declared-on-stderr: $OUT" ;; esac
  grep -q "retired (#181) + INERT" "$T/journal.log" && ok "test-threads/inert-journalled" || bad "test-threads/inert-journalled"
  [ -s "$T/prchecks.log" ] && bad "test-threads/inert-dispatched-nothing" || ok "test-threads/inert: no dispatch on the carry-forward path"

  # 6a. Duty-4 n=2520, the arm the editor lane ACTUALLY hit: --gated-run whose
  # job name carries the PRE-rebase sha. The job match is by `contains($SHA)`,
  # so a metadata-only rebase reads "no-job" and dies rc 4 by construction —
  # exactly what voided #459's GREEN gate and forced a third full 25-min gate.
  # The shim keys on which sha the query names: the twin is content-identical
  # (leg 5b proved the patch-ids match), so the carry must fire.
  # The shim models a REAL carrier run: its job NAME carries the pre-rebase sha
  # ($TWIN), so the first job-match query (contains($SHA)) answers no-job while
  # the jobs[]? | .name query returns the twin's job line.
  cat > "$T/fake-gh-run-rebase" <<EOF
#!/usr/bin/env bash
case "\$*" in
  *"jobs[]? | .name"*) printf 'ship / Linux amd64 (%s, telegram)\n' "$TWIN" ;;
  *"$TWIN"*) echo "completed success success" ;;
  *) echo "completed success no-job" ;;
esac
exit 0
EOF
  chmod +x "$T/fake-gh-run-rebase"
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-run-rebase" run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "gated-run-rebase-carried" "$RC" 0
  case "$OUT" in *"LEG1 gate MATCHED by patch-id"*) ok "gated-run-rebase-loud" ;; *) bad "gated-run-rebase-loud: $OUT" ;; esac

  # 6b-CONTROL: a --gated-run whose job sha is NOT content-identical must still
  # die rc 4. Without this arm the carry could degrade into accepting any run.
  rm -f "$T/journal.log"
  cat > "$T/fake-gh-run-unrelated" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *"jobs[]? | .name"*) echo "ship / Linux amd64 (1111111111111111111111111111111111111111, telegram)" ;;
  *) echo "completed success no-job" ;;
esac
exit 0
EOF
  chmod +x "$T/fake-gh-run-unrelated"
  RC=0; OUT="$(OC_GH="$T/fake-gh-run-unrelated" run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "gated-run-unrelated-content" "$RC" 4
  case "$OUT" in *"LEG1 gate MATCHED by patch-id"*) bad "gated-run-unrelated-no-carry: carried a gate across UNRELATED content" ;; *) ok "gated-run-unrelated-no-carry" ;; esac

  # 6b-repo. factory #90: --repo is a gh SLUG, never a checkout path. A path
  # used to reach `gh -R` verbatim, gh refused it, the refusal went to
  # /dev/null, and the chain died rc 4 reporting a phantom status mismatch on
  # a run that was actually green. Refuse at the arg boundary, naming the knob
  # that DOES take a path.
  RC=0; OUT="$(OC_GH="$T/fake-gh-run" run_chain --sha "$FSHA" --branch feat --gated-run 11111 --repo /root/opencrabs-wt/857-notify-transport-cause 2>&1)" || RC=$?
  check_rc "repo-path-refused" "$RC" 2
  case "$OUT" in
    *"OC_FORK_REPO"*) ok "repo-path-names-checkout-knob" ;;
    *) bad "repo-path-names-checkout-knob: $OUT" ;;
  esac
  # CONTROL: the same invocation with a real slug must NOT be refused here.
  # Without it the arm passes on a guard that rejects every --repo.
  RC=0; OUT="$(OC_GH="$T/fake-gh-run" run_chain --sha "$FSHA" --branch feat --gated-run 11111 --repo leshchenko1979/opencrabs 2>&1)" || RC=$?
  check_rc "repo-slug-accepted" "$RC" 0

  # 6b-ghfail. When gh CANNOT ANSWER, the chain must say so and must not read
  # the empty answer as a RED gate. Before #90 both cases reached the same die
  # and printed `run status '' != 'completed success success'`.
  cat > "$T/fake-gh-run-broken" <<'EOF'
#!/usr/bin/env bash
echo "failed to determine base repo: expected the \"[HOST/]OWNER/REPO\" format" >&2
exit 1
EOF
  chmod +x "$T/fake-gh-run-broken"
  RC=0; OUT="$(OC_GH="$T/fake-gh-run-broken" run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "gated-run-gh-failure-rc4" "$RC" 4
  case "$OUT" in
    *"could not be read"*) ok "gated-run-gh-failure-named" ;;
    *) bad "gated-run-gh-failure-named: $OUT" ;;
  esac
  case "$OUT" in
    *"expected the"*) ok "gated-run-gh-failure-carries-stderr" ;;
    *) bad "gated-run-gh-failure-carries-stderr: gh's own message was swallowed — $OUT" ;;
  esac
  case "$OUT" in
    *"!= 'completed success success'"*) bad "gated-run-gh-failure-no-phantom-verdict: still reported a status mismatch for a run it never read" ;;
    *) ok "gated-run-gh-failure-no-phantom-verdict" ;;
  esac

  # 6b. gated-run with in_progress status triggers oc-gate resume
  cat > "$T/fake-gh-run-inprogress" <<'EOF'
#!/usr/bin/env bash
# #158: the resumed run's receipt must exist for LEG1 to bind it.
"$(dirname "$0")/write-receipt" 11111
echo "in_progress null in_progress"
exit 0
EOF
  chmod +x "$T/fake-gh-run-inprogress"
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-run-inprogress" run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "gated-run-inprogress" "$RC" 0
  grep -q "LEG1 gate GREEN (resumed run 11111)" "$T/journal.log" && ok "journal-gated-run-inprogress" || bad "journal-gated-run-inprogress"

  # 6c. TRANSPORT RETRY ON THE LEG1 PRE-VERIFY READ (factory #317).
  # `oc-gate resume` owns the WAIT and has its own gh_retry; the FIRST read —
  # the `gh run view` that decides whether to attach at all — was a bare $GH_BIN
  # call. One `net/http: TLS handshake timeout` therefore reached the *) arm and
  # died rc 4 with "the run was NEVER inspected", losing a gate that went on to
  # GREEN (measured 2026-12-03, run 47053883613). The retry belongs on that read.
  # The shim fails twice on transport wording, then answers a real verdict, so a
  # green chain here can ONLY come from the retry loop doing its job.
  cat > "$T/fake-gh-run-tls2" <<'EOF'
#!/usr/bin/env bash
_cnt="${FAKE_TLS_COUNT:-$(dirname "$0")/tls.count}"
_n=0; [ -f "$_cnt" ] && _n="$(cat "$_cnt")"
_n=$((_n+1)); echo "$_n" > "$_cnt"
echo "attempt $_n" >> "${FAKE_GH_ATTEMPT_LOG:-/dev/null}"
if [ "$_n" -le 2 ]; then
  echo 'failed to get run: Post "https://api.github.com/graphql": net/http: TLS handshake timeout' >&2
  exit 1
fi
echo "completed success success"
exit 0
EOF
  chmod +x "$T/fake-gh-run-tls2"
  rm -f "$T/journal.log" "$T/tls.count" "$T/tls-attempts.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-run-tls2" OC_SHIPCHAIN_GH_RETRY_DELAY=0 \
      FAKE_GH_ATTEMPT_LOG="$T/tls-attempts.log" \
      run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "317-transient-read-retries" "$RC" 0
  _at="$(grep -c . "$T/tls-attempts.log" 2>/dev/null || true)"
  [ "${_at:-0}" -ge 3 ] && ok "317-transient-read-three-attempts (got $_at)" \
    || bad "317-transient-read-three-attempts: the read was not retried (attempts=${_at:-0})"
  grep -q "LEG1 gate pre-verified GREEN" "$T/journal.log" \
    && ok "317-transient-read-reaches-verdict" \
    || bad "317-transient-read-reaches-verdict: retried but never used the answer"

  # 6c-CONTROL. The predicate must stay NARROW: a GENUINE refusal is not a blip.
  # Same shim shape, a 404 on every attempt — the chain must fail on the FIRST
  # read and report "could not be read", never retry four times and then pretend
  # it saw a verdict.
  cat > "$T/fake-gh-run-404" <<'EOF'
#!/usr/bin/env bash
echo "attempt" >> "${FAKE_GH_ATTEMPT_LOG:-/dev/null}"
echo "HTTP 404: Not Found (https://api.github.com/repos/x/y/actions/runs/11111)" >&2
exit 1
EOF
  chmod +x "$T/fake-gh-run-404"
  rm -f "$T/journal.log" "$T/tls-attempts.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-run-404" OC_SHIPCHAIN_GH_RETRY_DELAY=0 \
      FAKE_GH_ATTEMPT_LOG="$T/tls-attempts.log" \
      run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "317-nontransient-refusal-rc4" "$RC" 4
  _at="$(grep -c . "$T/tls-attempts.log" 2>/dev/null || true)"
  [ "${_at:-0}" = 1 ] && ok "317-nontransient-not-retried (1 attempt)" \
    || bad "317-nontransient-not-retried: a 404 was retried ${_at:-0}x — the predicate widened"
  case "$OUT" in
    *"could not be read"*) ok "317-nontransient-names-the-read" ;;
    *) bad "317-nontransient-names-the-read: $OUT" ;;
  esac

  # 6c-EXHAUSTED. A transport fault that never clears must still refuse — with
  # the retry budget spent, so the lane knows a retry is not the remedy.
  cat > "$T/fake-gh-run-tls-always" <<'EOF'
#!/usr/bin/env bash
echo "attempt" >> "${FAKE_GH_ATTEMPT_LOG:-/dev/null}"
echo 'failed to get run: Post "https://api.github.com/graphql": net/http: TLS handshake timeout' >&2
exit 1
EOF
  chmod +x "$T/fake-gh-run-tls-always"
  rm -f "$T/journal.log" "$T/tls-attempts.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_GH="$T/fake-gh-run-tls-always" OC_SHIPCHAIN_GH_RETRY_DELAY=0 \
      OC_SHIPCHAIN_GH_TRANSPORT_RETRIES=2 \
      FAKE_GH_ATTEMPT_LOG="$T/tls-attempts.log" \
      run_chain --sha "$FSHA" --branch feat --gated-run 11111 2>&1)" || RC=$?
  check_rc "317-transient-exhausted-rc4" "$RC" 4
  _at="$(grep -c . "$T/tls-attempts.log" 2>/dev/null || true)"
  [ "${_at:-0}" = 3 ] && ok "317-transient-exhausted-budget (1+2 attempts)" \
    || bad "317-transient-exhausted-budget: expected 3 attempts (1 try + 2 retries), got ${_at:-0}"
  case "$OUT" in
    *"could not be read"*) ok "317-transient-exhausted-names-the-read" ;;
    *) bad "317-transient-exhausted-names-the-read: $OUT" ;;
  esac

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
  RC=0; OUT="$(run_chain_plain --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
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
  RC=0; OUT="$(run_chain_plain --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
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
  RC=0; OUT="$(run_chain_plain --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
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
  RC=0; OUT="$(run_chain_plain --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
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
  RC=0; OUT="$(run_chain_plain --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  case "$OUT" in *"cause: not established for rc=9"*) ok "journal-rc9-cause-neutral" ;;
    *) bad "journal-rc9-cause-neutral: $OUT" ;; esac
  case "$OUT" in *"must accept kind 'shipchain'"*) bad "journal-rc9-no-kinds-advice" ;;
    *) ok "journal-rc9-no-kinds-advice" ;; esac
  case "$OUT" in *"cause: rc=4"*) bad "journal-rc9-not-rc4" ;;
    *) ok "journal-rc9-not-rc4" ;; esac

  # 9-11. LEG1 gate rc 5 is NON-TERMINAL, never infra (defect fix 2026-09-11,
  # lane 4b4463d5). oc-gate rc 5 = "still in flight after --wait" with the
  # live run id on stdout; the old `*)` arm made it fatal, so a FRESH chain
  # killed itself while its own gate was still building — ledger n=2595 / n=2609
  # / n=2611: three chains, three identical rc-5 deaths, ZERO SWAPPED rows ever.
  # rc 5 must RESUME-POLL; only a genuinely exhausted budget may give up, and
  # that gives up as rc 7 (in flight), distinct from rc 6 (infra).
  cat > "$T/fake-prchecks-inflight" <<'EOF'
#!/usr/bin/env bash
# #158: both the in-flight run (888) and the default (11111) need receipts —
# which one LEG1 binds depends on how the resume reports the run id.
"$(dirname "$0")/write-receipt" 888
"$(dirname "$0")/write-receipt" 11111
if [ "${1:-}" = "resume" ]; then
  case "${GATE_MODE:-green}" in
    green)  echo "VERDICT GREEN"; exit 0 ;;
    always) echo "IN-FLIGHT run=888 https://x/runs/888 (still in_progress)"; exit 5 ;;
  esac
fi
[ "${GATE_MODE:-green}" = "norunid" ] && { echo "IN-FLIGHT (still in_progress)"; exit 5; }
echo "IN-FLIGHT run=888 https://x/runs/888 (still in_progress)"; exit 5
EOF
  chmod +x "$T/fake-prchecks-inflight"
  run_chain_inflight() {
    OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks-inflight" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
      bash "$SELF" "$@"
  }

  # 9. rc 5 then a GREEN resume → the chain completes (the whole point of the fix)
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(GATE_MODE=green run_chain_inflight --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "gate-rc5-resumes-to-green" "$RC" 0
  case "$OUT" in *SWAPPED*) ok "gate-rc5-chain-completed" ;; *) bad "gate-rc5-chain-completed: $OUT" ;; esac
  grep -q "LEG1 gate in flight (run=888) — resume-poll 1/" "$T/journal.log" && ok "gate-rc5-journaled-resume" || bad "gate-rc5-journaled-resume"
  grep -q "LEG1 gate GREEN" "$T/journal.log" && ok "gate-rc5-journaled-green" || bad "gate-rc5-journaled-green"

  # 10. an ALWAYS-timing-out gate gives up as rc 7 (in flight), never rc 6 (infra)
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(GATE_MODE=always OC_SHIPCHAIN_GATE_RESUMES=2 run_chain_inflight --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "gate-rc5-exhausted-rc7" "$RC" 7
  case "$OUT" in *"still in flight (run=888)"*) ok "gate-rc5-exhausted-names-run" ;; *) bad "gate-rc5-exhausted-names-run: $OUT" ;; esac
  case "$OUT" in *"re-run with --gated-run 888"*) ok "gate-rc5-exhausted-resume-command" ;; *) bad "gate-rc5-exhausted-resume-command: $OUT" ;; esac
  case "$OUT" in *"resume-poll 2/2"*) ok "gate-rc5-exhausted-resume-count" ;; *) bad "gate-rc5-exhausted-resume-count" ;; esac
  grep -q "LEG1 gate STILL IN FLIGHT run=888" "$T/journal.log" && ok "gate-rc5-exhausted-journaled" || bad "gate-rc5-exhausted-journaled"

  # 11. rc 5 with NO run id cannot resume → rc 6 infra (the honest dead end)
  rm -f "$T/journal.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(GATE_MODE=norunid run_chain_inflight --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "gate-rc5-no-runid-rc6" "$RC" 6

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
  RC=0; OUT="$(GATE_MODE=always OC_SHIPCHAIN_GATE_RESUMES=2 \
    OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    run_chain_inflight --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "wake-rc7-exit-code" "$RC" 7
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"EXITED rc=7"*) ok "wake-rc7-fires" ;;
    *) bad "wake-rc7-fires: [$(cat "$T/wake.log" 2>/dev/null)]" ;; esac
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"--sender oc-ship"*) ok "wake-rc7-sender" ;;
    *) bad "wake-rc7-sender" ;; esac
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"$LEG_UUID"*) ok "wake-rc7-targets-env-lane" ;;
    *) bad "wake-rc7-targets-env-lane" ;; esac

  # 11d. the opt-out suppresses, and the chain's own rc is UNCHANGED either way --
  # a wake is a notification, never a verdict, and rc is the audit surface.
  rm -f "$T/wake.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(GATE_MODE=always OC_SHIPCHAIN_GATE_RESUMES=2 OC_SHIPCHAIN_NO_WAKE=1 \
    OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    run_chain_inflight --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "wake-nowake-exit-code-unchanged" "$RC" 7
  [ -s "$T/wake.log" ] && bad "wake-nowake-suppressed" || ok "wake-nowake-suppressed"

  # 11d1. #55: the wake must carry the chain's OWN die text, not the rc legend.
  # The legend is keyed on the CODE, and rc 5 covers EIGHT causes with opposite
  # remedies, so a legend can contradict the very run that armed it. Measured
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
  # must go RED. It forbids the LEGEND's own marker ("EIGHT causes"), not the
  # pre-#55 wording "rebase onto fork main": that string no longer exists in the
  # legend at all, so forbidding it could never fail and the leg would have been
  # decoration (CODE.md item 3). Caught by running the mutant, not by reading.
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"EIGHT causes"*) bad "wake-must-not-carry-the-legend-when-a-die-text-exists" ;;
    *) ok "wake-prefers-die-text-over-legend" ;; esac
  # ...and with NO die text (a signal, or a wrapped tool's own rc) the legend is
  # still the fallback: the disclosure must not become a silence.
  rm -f "$T/wake.log"
  ( SHA="$FSHA" STATE_DIR="$T/state" CHAIN="c-55b" \
    OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" CHAIN_INTENT=1 \
    _chain_wake_arming_lane 5 ) >/dev/null 2>&1 || true
  case "$(cat "$T/wake.log" 2>/dev/null)" in *"EIGHT causes"*) ok "wake-falls-back-to-legend-without-a-die-text" ;;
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
  # chain ALREADY armed with --gated-run. Three codes whose remedies must
  # DIFFER, each asserting the blanket line's ABSENCE -- a table that repeated
  # it everywhere would otherwise pass a "names the cause" leg on rc 7 alone.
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
  case "$_WAKE_7" in *"--gated-run <id>"*) ok "wake-remedy-rc7-names-gated-run" ;;
    *) bad "wake-remedy-rc7-names-gated-run: [$_WAKE_7]" ;; esac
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
  RC=0; OUT="$(GATE_MODE=green \
    OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    run_chain_inflight --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "wake-green-rc0" "$RC" 0
  [ -s "$T/wake.log" ] && bad "wake-green-no-wake" || ok "wake-green-no-wake"

  # 11f. HERMETICITY, and it is DISCRIMINATING: a selftest that forgets the
  # allow-flag must fire NOTHING. Were the guard absent, this leg would reach the
  # real /usr/local/bin/opencrabs and notify this lane for real -- which is why
  # the assertion is on the flag and not on a stub's absence.
  rm -f "$T/wake.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(GATE_MODE=always OC_SHIPCHAIN_GATE_RESUMES=2 \
    OPENCRABS_SESSION_ID="$LEG_UUID" \
    OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
    run_chain_inflight --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "wake-hermetic-exit-code" "$RC" 7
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
  # oc-gate rc 2 is its documented USAGE/PRECONDITION class ("usage /
  # sha-shape / unknown ref / repo-path-no-origin"), never infra — the rc-6
  # contract lists only prchecks 4/7/8 as infra. It must not be funnelled into
  # "gate infra" rc 6 (the reporter's second finding).
  cat > "$T/fake-prchecks-rc2" <<'EOF2'
#!/usr/bin/env bash
echo "oc-gate: sha deadbeef not found on leshchenko1979/opencrabs" >&2
exit 2
EOF2
  chmod +x "$T/fake-prchecks-rc2"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks-rc2" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "gate-precondition-rc2-not-infra" "$RC" 3
  case "$OUT" in
    *"NOT an infrastructure fault"*) ok "gate-precondition-message" ;;
    *) bad "gate-precondition-message: $OUT" ;;
  esac
  case "$OUT" in
    *"gate infra"*) bad "gate-precondition-not-labelled-infra" ;;
    *) ok "gate-precondition-not-labelled-infra" ;;
  esac

  # #495 (lane 2fbfb2f8 report): an ABBREVIATED --sha must converge. Pre-fix the
  # abbreviation reached oc-gate, which refused it as "short sha refused
  # (carrier inputs are FULL-sha-bound; got N chars)" — correctly — and the
  # chain then died rc 2 telling the lane to "push it and re-run" with the SAME
  # abbreviation. The branch and sha were on the remote and matched exactly, so
  # the message sent the lane to inspect state that was already correct, and the
  # printed command could not succeed for ANY input.
  #
  # The stub below is a faithful model of that refusal: it fails rc 2 on a
  # non-40-char hex argument, exactly as tools/harvest/oc-gate:811 does. So this
  # leg asserts the NORMALISATION (the chain must hand it 40 chars), not merely
  # that some chain ran.
  # MUTATION KILL: delete the entry normalisation block and this leg reddens —
  # the chain passes $SHORT_SHA through, the stub refuses, and the rc-2 arm
  # reports the abbreviation. Conversely the MESSAGE split is proven separately
  # below, since with normalisation in place the rc-2 arm is unreachable by this
  # route.
  cat > "$T/fake-prchecks-sha-bound" <<'EOF2'
#!/usr/bin/env bash
# Model oc-gate's OWN refusal (tools/harvest/oc-gate:811): carrier inputs are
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
  # The rc-2 MESSAGE split (#495 defect 1). Normalisation makes this arm
  # unreachable by the --sha route, so drive it directly: a stub that refuses rc
  # 2 while the chain still holds a NON-40 sha. OC_SHIPCHAIN_SHA_AS_IS=1 is the
  # documented bypass that models "the abbreviation survived" — without it the
  # assertion would be about a state the fix removed, which is not a control.
  cat > "$T/fake-prchecks-short-refuse" <<'EOF2'
#!/usr/bin/env bash
echo "oc-gate: short sha refused (carrier inputs are FULL-sha-bound; got 9 chars)" >&2
exit 2
EOF2
  chmod +x "$T/fake-prchecks-short-refuse"
  RC=0; OUT="$(OC_SHIPCHAIN_SHA_AS_IS=1 OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks-short-refuse" \
      OC_DEPLOY_BIN="$T/fake-deploy" OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
      OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_DEPLOY_STATE_DIR="$T/state" \
      bash "$SELF" --sha "$SHORT_SHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "short-sha-rc2-arm-still-rc3" "$RC" 3
  # THE DEFECT: the old text blamed the remote and told the lane to push.
  case "$OUT" in
    *"push it and re-run"*) bad "short-sha-message-does-not-blame-the-remote" ;;
    *) ok "short-sha-message-does-not-blame-the-remote" ;;
  esac
  case "$OUT" in
    *"ABBREVIATION"*"FULL-sha-bound"*) ok "short-sha-message-names-the-real-cause" ;;
    *) bad "short-sha-message-names-the-real-cause: $OUT" ;;
  esac
  # ...and the remediation CONVERGES: it prints the full sha, not the
  # abbreviation it was handed.
  case "$OUT" in
    *"oc-ship --sha $FSHA --branch feat"*) ok "short-sha-remediation-converges" ;;
    *) bad "short-sha-remediation-converges (want --sha $FSHA): $OUT" ;;
  esac
  # Control: the NON-short rc-2 shape keeps the push instruction, so the split
  # is discriminating rather than a blanket rewrite.
  case "$OUT" in
    *"NOT an infrastructure fault"*) ok "short-sha-keeps-the-not-infra-clause" ;;
    *) bad "short-sha-keeps-the-not-infra-clause: $OUT" ;;
  esac

  # Ship Lock contention selftest:
  # Hold lock in background -> chain wait -> release lock -> chain completes
  #
  # The holder releases on the chain's OWN "contended" row instead of a fixed
  # `sleep 1`. That fixed window was load-sensitive and flaked: `acquire_ship_lock`
  # is called at :1505, i.e. AFTER preflight, sha resolution and the issue probe,
  # so on a loaded box (measured 2026-11-18: load avg 19.4 with five peer chains
  # running) the chain reached the lock more than a second after launch, found it
  # already free, journalled "acquired immediately" and failed THIS arm for a
  # reason that has nothing to do with contention -- while `...-resolved` and
  # `...-released` still passed, which is the signature of a timing flake rather
  # than a lock defect.
  #
  # Waiting for the contention row does not weaken what the arm asserts (the
  # chain must still WAIT for the lock); it makes the observation deterministic.
  # The 600-iteration bound (30s) keeps a chain that dies before reaching the
  # lock from hanging the battery.
  mkdir -p "$T/state"
  # (#78) A BACKGROUNDED `flock ... sleep N` IS NOT RELEASED BY KILLING ITS
  # WRAPPER. `flock file cmd` forks, so $SUBPID is the flock and the `sleep N`
  # child INHERITS the lock fd: `kill $SUBPID` leaves the lock HELD until the
  # sleep expires. Measured 2026-11-15 — the 12s holder in the re-arm budget
  # arm was still holding two arms later, where `rearm-heals-then-ships` wants
  # rc 0 and got rc 9 (SHIP-LOCK-TIMEOUT). It passed in one run and failed in
  # the next with no code change between them, which is the definition of a
  # flaky arm. Kill the CHILD first (that closes the fd), then the wrapper,
  # then verify the lock is genuinely acquirable before the next arm starts.
  #
  # AND ONE LEVEL OF "CHILD" IS NOT ENOUGH (measured 2026-11-18, the #78 arms):
  # the marker-held holder is bash(script) -> flock -> bash -c, so the lock fd
  # lives in the GRANDCHILD. Killing the flock + the script left `bash -c`
  # running with the fd, the lock stayed held for the holder's full 300s bound,
  # and EVERY later arm contended — `rearm-heals-then-ships` read rc 9 after two
  # re-arms, which looks exactly like a supervisor defect and is not one. So the
  # whole descendant tree is killed, deepest first, and a lock that outlives the
  # drop is a RED: it makes the FOLLOWING arm contend, and a leak that reads as
  # a subject failure is worse than no fixture at all.
  _drop_ship_lock() {
    local _i=0 _pids _p
    _drop_tree() {
      local _c
      for _c in $(pgrep -P "$1" 2>/dev/null); do _drop_tree "$_c"; done
      printf '%s\n' "$1"
    }
    _pids="$(_drop_tree "$SUBPID" 2>/dev/null || true)"
    for _p in $_pids; do kill -TERM "$_p" 2>/dev/null || true; done
    kill "$SUBPID" 2>/dev/null || true
    wait "$SUBPID" 2>/dev/null || true
    while [ "$_i" -lt 200 ]; do
      flock -n "$T/state/ship.lock" true 2>/dev/null && return 0
      _i=$((_i+1)); sleep 0.05
    done
    bad "fixture-lock-not-dropped (the holder outlived _drop_ship_lock, so every later arm contends — this is a FIXTURE leak, not a chain defect)"
    return 0
  }
  cat > "$T/hold-lock.sh" <<'HOLD'
#!/usr/bin/env bash
# $1 = fixture root (state/ lives under it), $2 = chain journal,
# $3 = the journal row that RELEASES the lock (default: the contention row).
# A marker, never a stopwatch. A blind `sleep N` races the chain's startup and
# the race has two failure shapes, both measured 2026-11-15: holder too SHORT
# and attempt 1 never sees contention, so an arm asserting a re-arm gets rc 0
# with NO `RE-ARM` row (`rearm-healed-attempt-journalled` read an empty journal);
# holder too LONG and the RE-ARMED attempt times out too, so the arm that wants
# rc 0 gets rc 9 instead (`rearm-heals-then-ships`, the pre-#78 flake).
T="$1"; J="$2"; M="${3:-SHIP-LOCK contended}"
flock -x "$T/state/ship.lock" bash -c '
  # (#78) 6000 iterations x 0.05s = 300s. The bound exists only so a holder that
  # is never dropped cannot hang the battery; it must OUTLAST a full chain run,
  # because the arms that hold "for the whole run" release on no marker at all
  # and are stopped by _drop_ship_lock.
  i=0
  while [ "$i" -lt 6000 ]; do
    grep -qF "$1" "$0" 2>/dev/null && exit 0
    i=$((i+1)); sleep 0.05
  done
  exit 0
' "$J" "$M"
HOLD
  chmod +x "$T/hold-lock.sh"
  # (#78) HOLD THE LOCK ON A MARKER, NEVER ON A STOPWATCH. A fixed `sleep N`
  # cannot express "held for the whole run": the chain's startup varies with
  # fixture state, and once the holder expires the chain reaches a FREE lock,
  # acquires it and SHIPS. Measured 2026-11-18 on the #78 arms: under 12s
  # holds, `rearm-max1-exits-9` and two of the three opt-out forms shipped
  # (rc 0, no RE-ARM row) while the FIRST opt-out form passed on the very same
  # hold -- the arms were asserting the clock, not the supervisor, and the
  # failure looked like a code defect in the thing being tested.
  # The marker below never appears in the journal, so only `_drop_ship_lock`
  # releases it; and the lock is VERIFIED held before the chain starts, because
  # an arm whose fixture never armed is indistinguishable from one whose
  # subject misbehaved -- both read as a legitimate red.
  _hold_lock_until_dropped() {
    bash "$T/hold-lock.sh" "$T" "$T/journal.log" "__never_released__" &
    SUBPID=$!
    local _i=0
    while [ "$_i" -lt 200 ]; do
      flock -n "$T/state/ship.lock" true 2>/dev/null || return 0
      _i=$((_i+1)); sleep 0.05
    done
    bad "fixture-lock-never-armed (the holder did not take the lock, so this arm asserts nothing)"
    return 1
  }
  # The journal is cleared BEFORE the holder starts: it polls that file for the
  # contention row, so a leftover row from an earlier arm would release the lock
  # before this chain ever ran -- the same flake wearing a different hat.
  rm -f "$T/journal.log"
  bash "$T/hold-lock.sh" "$T" "$T/journal.log" &
  SUBPID=$!
  sleep 0.1
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  wait $SUBPID 2>/dev/null || true
  check_rc "ship-lock-contention-resolved" "$RC" 0
  grep -q "SHIP-LOCK acquired after" "$T/journal.log" && ok "journal-ship-lock-waited" || bad "journal-ship-lock-waited"
  # The contended row is the OTHER half of the same event: without it the chain
  # took the lock first-try and "acquired after" would be a lie about a queue
  # that never existed. Asserted separately so a broken contended-row is a red,
  # not a slow pass.
  grep -q "SHIP-LOCK contended" "$T/journal.log" && ok "journal-ship-lock-contended" || bad "journal-ship-lock-contended"
  grep -q "SHIP-LOCK released" "$T/journal.log" && ok "journal-ship-lock-released" || bad "journal-ship-lock-released"

  # Ship Lock TIMEOUT is rc 9, NOT rc 6 (defect fix 2026-09-19, fork #391;
  # reported independently by lanes 61161247 and c78e78e0). The old timeout died
  # rc 6 — the INFRA branch — so a lane reading the exit table went hunting a
  # broken component and re-dispatched the gate, burning a full gate cycle for a
  # queue condition. Contention is NOT infra: the same reasoning that split rc 7
  # (gate in flight) and rc 8 (ship wait) out of rc 6.
  rm -f "$T/journal.log"
  _hold_lock_until_dropped || true
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      SHIP_LOCK_TIMEOUT=1 OC_SHIPCHAIN_NO_REARM=1 \
      bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  _drop_ship_lock
  # (#78) NO_REARM is LOAD-BEARING here, not tidiness. This arm asserts the
  # exit CONTRACT (a timeout is rc 9 and is labelled non-infra), and it holds
  # the lock for 5s against a 1s budget. Once #78 taught the chain to re-arm
  # rc 9, a re-armed attempt reaching the lock AFTER the holder released
  # legitimately ACQUIRED it and shipped -- rc 0, measured. So the arm was
  # racing the holder rather than testing the verdict, and it HUNG the suite:
  # the re-armed child carried the identical argv and ran the full chain
  # inside a fixture built only for the timeout path. The supervisor has its
  # own arms (1c/1c1/1c2); this one pins the contract with it out of the way.
  check_rc "ship-lock-timeout-is-rc9-not-infra" "$RC" 9
  case "$OUT" in
    *"SHIP-LOCK-TIMEOUT"*) ok "ship-lock-timeout-names-itself" ;;
    *) bad "ship-lock-timeout-names-itself" ;;
  esac
  case "$OUT" in
    *"gate infra"*|*"ship infra"*) bad "ship-lock-timeout-not-labelled-infra" ;;
    *) ok "ship-lock-timeout-not-labelled-infra" ;;
  esac
  grep -q "SHIP-LOCK timeout" "$T/journal.log" && ok "journal-ship-lock-timeout" || bad "journal-ship-lock-timeout"

  # The queue budget must OUTLAST the hold it serializes (LEG4's WAIT). The old
  # literal 600 was structurally shorter than the ~3300s hold, so every chain
  # that queued behind a real ship expired by construction. Assert the DERIVED
  # relation rather than a pinned number, so a future edit to WAIT carries the
  # budget with it instead of silently re-introducing the shortfall.
  _lwait="$( ( unset OC_SHIPCHAIN_SHIP_WAIT; eval "$(grep -m1 '^WAIT=' "$SELF")"; printf '%s' "$WAIT" ) 2>/dev/null)"
  _lbudg="$( ( unset OC_SHIPCHAIN_LOCK_WAIT; eval "$(grep -m1 '^WAIT=' "$SELF")"; eval "$(grep -m1 '^SHIP_LOCK_WAIT=' "$SELF")"; printf '%s' "$SHIP_LOCK_WAIT" ) 2>/dev/null)"
  if [ "${_lbudg:-0}" -ge "$(( ${_lwait:-0} + 600 ))" ]; then
    ok "ship-lock-budget-outlasts-leg4-hold"
  else
    bad "ship-lock-budget-outlasts-leg4-hold (WAIT=${_lwait:-?} budget=${_lbudg:-?})"
  fi

  # 1c. #78 RE-ARM SUPERVISOR — Class A. rc 9 (lock timeout) is the only class
  # that provably touched nothing outside this process: no gate run was
  # dispatched, no swap started, so a restart costs one queue wait and nothing
  # else. Measured over 213 real re-arms: 70 were this shape (lock timeout, plus
  # pre-dispatch gate rc 4/7/8), i.e. a human was woken to be told a queue
  # condition had already cleared itself.
  #
  # The DEFAULT budget is asserted here rather than pinned as a constant: this
  # arm runs with no OC_SHIPCHAIN_REARM_MAX in the environment, so "exactly two
  # RE-ARM rows" IS the default. An edit that raises the ceiling silently turns
  # this red, which is the point — a bound nobody can see is not a bound.
  #
  # The wake count is the arm that matters most. The supervisor `exec`s BEFORE
  # _chain_wake_arming_lane runs, so attempts 1 and 2 are suppressed by
  # construction and only the exhausted attempt notifies. A regression that
  # woke per attempt would send a lane three notifies for one chain — the exact
  # storm the pre-#78 wake was already famous for.
  cat > "$T/bin/opencrabs" <<'EOF'
#!/usr/bin/env bash
echo "NOTIFY-CALLED: $*" >> "${WAKELOG:-/dev/null}"
exit 0
EOF
  chmod +x "$T/bin/opencrabs"
  rm -f "$T/journal.log" "$T/wake.log"
  _hold_lock_until_dropped || true
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      SHIP_LOCK_TIMEOUT=1 OPENCRABS_SESSION_ID="$LEG_UUID" \
      OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
      OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
      bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "rearm-exhausted-budget-still-exits-9" "$RC" 9
  grep -q "RE-ARM attempt 1/2 after rc=9" "$T/journal.log" \
    && ok "rearm-first-attempt-journalled" \
    || bad "rearm-first-attempt-journalled: [$(grep 'RE-ARM' "$T/journal.log" 2>/dev/null | tr '\n' ' ')]"
  grep -q "RE-ARM attempt 2/2 after rc=9" "$T/journal.log" \
    && ok "rearm-second-attempt-journalled" || bad "rearm-second-attempt-journalled"
  _rn="$(grep -c 'RE-ARM attempt' "$T/journal.log" 2>/dev/null || true)"
  [ "${_rn:-0}" = 2 ] && ok "rearm-default-budget-is-two" || bad "rearm-default-budget-is-two (got ${_rn:-0})"
  _wn="$(grep -c 'NOTIFY-CALLED' "$T/wake.log" 2>/dev/null || true)"
  [ "${_wn:-0}" = 1 ] && ok "rearm-wakes-once-not-per-attempt" || bad "rearm-wakes-once-not-per-attempt (got ${_wn:-0})"
  case "$(cat "$T/wake.log" 2>/dev/null)" in
    *"rc=9"*) ok "rearm-exhausted-wake-carries-rc" ;;
    *) bad "rearm-exhausted-wake-carries-rc: [$(cat "$T/wake.log" 2>/dev/null)]" ;;
  esac
  # 1c3. #78 BUDGET CARRIED ACROSS *TWO* EXECS, asserted where it is OBSERVABLE.
  # An arm that stops at "attempt 2/2" CANNOT prove carry: a reset-to-1 mutant
  # writes 1 at the end of attempt 1 and the correct code writes 1 too, so
  # attempt 2 reads 2/2 either way. Measured 2026-11-18 -- the mutant left
  # `rearm-second-attempt-journalled` GREEN while the chain re-armed 155 times.
  # Attempt 3 is the first step where the two diverge: correct code reads 3/3
  # and then exhausts, a reset mutant re-reads 2/3 forever and never exhausts.
  # `timeout` bounds that mutant case (it would otherwise run to the fixture
  # holder's own bound); the correct case finishes in seconds.
  # The lock is re-armed for THIS arm rather than inherited from the block
  # above: under a reset mutant that block loops until the fixture holder's own
  # bound expires, so an inherited lock reads FREE here and the arm ships rc 0
  # with no RE-ARM rows -- measured 2026-11-18 (`got 0` where the honest
  # mutant answer is a non-zero count of repeated 2/3). A red for the wrong
  # reason is not a test.
  _drop_ship_lock
  _hold_lock_until_dropped || true
  rm -f "$T/journal.log" "$T/wake.log"
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      SHIP_LOCK_TIMEOUT=1 OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_REARM_MAX=3 \
      OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
      OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
      timeout 150 bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "rearm-budget3-still-exits-9" "$RC" 9
  grep -q "RE-ARM attempt 3/3 after rc=9" "$T/journal.log" \
    && ok "rearm-third-attempt-proves-carry" \
    || bad "rearm-third-attempt-proves-carry: [$(grep -o 'RE-ARM attempt [0-9]*/[0-9]*' "$T/journal.log" 2>/dev/null | tr '\n' ' ')]"
  _rn3="$(grep -c 'RE-ARM attempt' "$T/journal.log" 2>/dev/null || true)"
  [ "${_rn3:-0}" = 3 ] && ok "rearm-budget3-arms-exactly-three" || bad "rearm-budget3-arms-exactly-three (got ${_rn3:-0})"
  _drop_ship_lock

  # 1d. #78 A RE-ARM THAT HEALS MUST NOT WAKE THE LANE -- and the control comes
  # FIRST, because "wake.log is empty" is the single most vacuous assertion this
  # suite could carry: it passes on a fixture that could never wake at all, on a
  # uuid-less env, on a stub binary that was never invoked. So the same fixture
  # is run twice, changing exactly ONE thing (the supervisor):
  #   control : --no-rearm  -> rc 9 and EXACTLY ONE wake (the path is live)
  #   subject : re-arm ON   -> rc 0 and ZERO wakes (the path was suppressed)
  # The holder releases on the chain's OWN `SHIP-LOCK timeout` journal row, not
  # on a stopwatch: attempt 1 must time out against the 2s budget, and only then
  # does the re-armed attempt reach a free lock and ship.
  #
  # BOTH ARMS OPT IN TO RE-ARMING, so the pair differs in EXACTLY ONE variable
  # (the opt-out) and the comparison attributes something. Until 2026-11-18 the
  # control alone carried NO_REARM while the subject alone carried
  # REARM_ALLOW_SELFTEST: two variables moved, so a control that passed proved
  # nothing about the opt-out -- it was passing because hermeticity had already
  # blocked the restart. A control that differs from its subject in two places
  # is not a control. That is the owner-order
  # shape: a queue condition that cleared itself, healed in-tool, with the lane
  # left asleep. Release-on-timeout is what makes the arm deterministic -- a
  # fixed hold made attempt 1's failure depend on how long the chain took to
  # reach the lock, which is exactly what flaked.
  rm -f "$T/wake.log"
  # Journal cleared BEFORE the holder starts: the holder polls that file for the
  # timeout row, so a leftover row from an earlier arm would release the lock
  # before this chain ever ran.
  rm -f "$T/journal.log"
  bash "$T/hold-lock.sh" "$T" "$T/journal.log" "SHIP-LOCK timeout" &
  SUBPID=$!
  sleep 0.1
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
      SHIP_LOCK_TIMEOUT=2 OC_SHIPCHAIN_NO_REARM=1 OPENCRABS_SESSION_ID="$LEG_UUID" \
      OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
      OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
      bash "$SELF" --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  _drop_ship_lock
  check_rc "rearm-control-without-supervisor-is-rc9" "$RC" 9
  _wn="$(grep -c 'NOTIFY-CALLED' "$T/wake.log" 2>/dev/null || true)"
  [ "${_wn:-0}" = 1 ] && ok "rearm-control-wake-path-is-live" \
    || bad "rearm-control-wake-path-is-live (got ${_wn:-0}): the suppression arm below would be vacuous"

  rm -f "$T/wake.log"
  # Journal cleared BEFORE the holder starts: the holder polls that file for the
  # timeout row, so a leftover row from an earlier arm would release the lock
  # before this chain ever ran.
  rm -f "$T/journal.log"
  bash "$T/hold-lock.sh" "$T" "$T/journal.log" "SHIP-LOCK timeout" &
  SUBPID=$!
  sleep 0.1
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
      SHIP_LOCK_TIMEOUT=2 OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 OPENCRABS_SESSION_ID="$LEG_UUID" \
      OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
      bash "$SELF" --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  _drop_ship_lock
  check_rc "rearm-heals-then-ships" "$RC" 0
  grep -q "RE-ARM attempt 1/" "$T/journal.log" \
    && ok "rearm-healed-attempt-journalled" \
    || bad "rearm-healed-attempt-journalled: [$(grep 'RE-ARM' "$T/journal.log" 2>/dev/null | tr '\n' ' ')]"
  _wn="$(grep -c 'NOTIFY-CALLED' "$T/wake.log" 2>/dev/null || true)"
  [ "${_wn:-0}" = 0 ] && ok "rearm-healed-does-not-wake" \
    || bad "rearm-healed-does-not-wake (got ${_wn:-0}): [$(cat "$T/wake.log" 2>/dev/null | head -2 | tr '\n' ' ')]"

  # 1e. #78 THE EXHAUSTED WAKE MUST NAME THE ATTEMPT COUNT. A wake that reads
  # identically to a first-try failure withholds the one fact the lane needs:
  # every in-tool restart was already spent, so the cause is not transient and
  # re-running by hand will not clear it. Budget 1 is asserted here so the count
  # is unambiguous (1/1), and the wake text must carry it.
  rm -f "$T/wake.log"
  rm -f "$T/journal.log"
  _hold_lock_until_dropped || true
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
      OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
      OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
      OC_SHIPCHAIN_IN_UNIT_CGROUP=0 OC_SHIPCHAIN_NO_ISSUE_PROBE=1 \
      SHIP_LOCK_TIMEOUT=1 OC_SHIPCHAIN_REARM_MAX=1 OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
      OPENCRABS_SESSION_ID="$LEG_UUID" \
      OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
      bash "$SELF" --sha "$FSHA" --branch feat --issue 42 --wait 5 2>&1)" || RC=$?
  _drop_ship_lock
  check_rc "rearm-max1-exits-9" "$RC" 9
  grep -q "RE-ARM attempt 1/1" "$T/journal.log" \
    && ok "rearm-max1-journals-1-of-1" || bad "rearm-max1-journals-1-of-1"
  grep -q "RE-ARM attempt 2/" "$T/journal.log" \
    && bad "rearm-max1-budget-is-honoured (a 2nd attempt ran under a 1 budget)" \
    || ok "rearm-max1-budget-is-honoured"
  _wn="$(grep -c 'NOTIFY-CALLED' "$T/wake.log" 2>/dev/null || true)"
  [ "${_wn:-0}" = 1 ] && ok "rearm-max1-wakes-exactly-once" || bad "rearm-max1-wakes-exactly-once (got ${_wn:-0})"
  case "$(cat "$T/wake.log" 2>/dev/null)" in
    *"already RE-ARMED 1 time(s) in-tool (budget 1)"*) ok "rearm-max1-wake-names-attempt-count" ;;
    *) bad "rearm-max1-wake-names-attempt-count: [$(cat "$T/wake.log" 2>/dev/null | head -2 | tr '\n' ' ')]" ;;
  esac

  # 1c1. THE OPT-OUTS, both forms, on one lock hold. An opt-out must suppress
  # the RESTART without also suppressing the NOTIFY: turning a self-healing
  # chain into a silent stall is a strictly worse failure than the wake it
  # replaces, and the rc must be identical either way (a wake is never a
  # verdict). ONE hold across all three forms, released only by
  # _drop_ship_lock after the loop: the hold must outlast all three runs, which
  # is exactly what a fixed sleep cannot promise (see _hold_lock_until_dropped).
  #
  # THE FLAG AND ENV LEGS MUST OPT IN TO RE-ARMING (OC_SHIPCHAIN_REARM_ALLOW_SELFTEST),
  # and that is not tidiness. Without it the HERMETICITY guard blocks the restart
  # before the opt-out is ever consulted, so both legs pass on a build with no
  # opt-out code at all -- measured 2026-11-18: a mutant with the
  # `[ -z "$NO_REARM" ] || return 1` line deleted still scored 347 passed /
  # 0 failed, i.e. the two arms were decoration. With the opt-in the ONLY thing
  # suppressing the restart is the opt-out, and the same mutant reddens both.
  # The `selftest` leg deliberately does NOT opt in: it asserts hermeticity on
  # its own, which is the other guard and must stay separately proven.
  rm -f "$T/journal.log"
  _hold_lock_until_dropped || true
  for _opt in flag env selftest; do
    rm -f "$T/journal.log" "$T/wake.log"
    RC=0
    if [ "$_opt" = "flag" ]; then
      OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
        OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
        OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
        SHIP_LOCK_TIMEOUT=1 OPENCRABS_SESSION_ID="$LEG_UUID" \
        OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
        OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
        bash "$SELF" --sha "$FSHA" --branch feat --wait 5 --no-rearm 2>&1)" || RC=$?
    elif [ "$_opt" = "env" ]; then
      OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
        OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
        OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
        SHIP_LOCK_TIMEOUT=1 OPENCRABS_SESSION_ID="$LEG_UUID" OC_SHIPCHAIN_NO_REARM=1 \
        OC_SHIPCHAIN_REARM_ALLOW_SELFTEST=1 \
        OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
        bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
    else
      # 1c1-selftest. NEITHER opt-out is set, so the restart must be suppressed
      # by the HERMETICITY guard alone (OC_SHIPCHAIN_SELFTEST is inherited from
      # the suite and this leg does not pass the re-arm opt-in). Without this
      # leg the guard is only tested by the suite not hanging, and a hang is a
      # worthless detector: it reports nothing and costs a full re-run.
      OUT="$(OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
        OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" OC_TOOLS_NOLOG=1 \
        OC_SHIPCHAIN_LEDGER="$T/journal.log" OC_SHIPCHAIN_FREEZE_OVERRIDE=1 \
        SHIP_LOCK_TIMEOUT=1 OPENCRABS_SESSION_ID="$LEG_UUID" \
        OC_SHIPCHAIN_WAKE_ALLOW_SELFTEST=1 OC_NOTIFY_BIN="$T/bin/opencrabs" WAKELOG="$T/wake.log" \
        bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
    fi
    check_rc "no-rearm-$_opt-exit-code-unchanged" "$RC" 9
    grep -q 'RE-ARM attempt' "$T/journal.log" \
      && bad "no-rearm-$_opt-suppresses-restart" || ok "no-rearm-$_opt-suppresses-restart"
    _wn="$(grep -c 'NOTIFY-CALLED' "$T/wake.log" 2>/dev/null || true)"
    [ "${_wn:-0}" = 1 ] && ok "no-rearm-$_opt-still-wakes" || bad "no-rearm-$_opt-still-wakes (got ${_wn:-0})"
  done
  _drop_ship_lock

  # 1c2. The env twin is validated AT THE ARG BOUNDARY, so a typo is a usage
  # error and never a silently-inert knob. #63 class: an accepted-but-ignored
  # setting is indistinguishable from an honoured one, and this one guards a
  # restart loop — the failure mode is a chain that either storms or never
  # heals, with no evidence either way in the log.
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
    bash "$SELF" --sha "$FSHA" --branch feat --wait 5 2>&1)" || RC=$?
  check_rc "no-rearm-env-typo-is-rc2" "$RC" 2
  case "$OUT" in
    *"OC_SHIPCHAIN_NO_REARM needs 0 or 1"*) ok "no-rearm-env-typo-names-itself" ;;
    *) bad "no-rearm-env-typo-names-itself: [$OUT]" ;;
  esac

  # 12. ACTOR DEFAULTING (v0.4.152 §Attribution & Goal Hygiene A1; defect fix
  # 2026-09-12, toolsmith). A tool that ALREADY KNOWS the owning session MUST
  # default the actor to it — an `(unattributed — pass --by or export OC_ACTOR)`
  # row is a TOOL defect, not lane sloppiness. The chain is handed the commit it
  # ships (--sha) and every editor commit carries a `Session-Id: <uuid>`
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
        printf '{\n  "deployed": {\n    "sha": "%s"\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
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
  rm -f "$T/journal.log" "$T/actor.seen"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # (a) OC_ACTOR unset in the caller's env -> the --sha trailer supplies it
  RC=0; OUT="$( unset OC_ACTOR; actor_probe "$T/actor.seen" --sha "$FSHA" --branch feat --wait 5 2>&1 )" || RC=$?
  check_rc "actor-default-rc" "$RC" 0
  SEEN="$(cat "$T/actor.seen" 2>/dev/null || true)"
  [ "$SEEN" = "$FIXTURE_SESSION" ] && ok "actor-default-from-sha-trailer" \
    || bad "actor-default-from-sha-trailer (want $FIXTURE_SESSION got '$SEEN')"
  grep -q "actor defaulted to $FIXTURE_SESSION" "$T/journal.log" \
    && ok "actor-default-journaled" || bad "actor-default-journaled"
  # (b) an explicit OC_ACTOR WINS over the trailer (the caller knows better)
  rm -f "$T/journal.log" "$T/actor.seen"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$( export OC_ACTOR="11111111-2222-3333-4444-555555555555"; actor_probe "$T/actor.seen" --sha "$FSHA" --branch feat --wait 5 2>&1 )" || RC=$?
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
  git -C "$T/clone" branch -f feat HEAD
  git -C "$T/clone" push -q -f origin feat
  git -C "$T/clone" reset -q --hard origin/main
  rm -f "$T/journal.log" "$T/actor.seen"
  RC=0; OUT="$( unset OC_ACTOR; actor_probe "$T/actor.seen" --sha "$NTSHA" --branch feat --wait 5 2>&1 )" || RC=$?
  # (c) #755 re-aim: an untrailered tip is now refused by the LEG3 SIGNATURE
  # pre-check (rc 3) BEFORE the merge, so the deploy leg never runs. The
  # 'never invent an actor' invariant still holds, asserted two ways: the fake
  # deploy wrote no actor, and the chain journaled no 'actor defaulted' row.
  # (Before #755 the chain proceeded with the actor unset — same invariant,
  # reached one leg later; gate 4 refused the tip at LEG4 and stranded main.)
  check_rc "actor-no-trailer-rc" "$RC" 3
  SEEN="$(cat "$T/actor.seen" 2>/dev/null || true)"
  [ -z "$SEEN" ] && ok "actor-never-invented" \
    || bad "actor-never-invented (want '' got '$SEEN')"
  grep -q "actor defaulted" "$T/journal.log" && bad "actor-no-trailer-no-fabrication" \
    || ok "actor-no-trailer-no-fabrication"

  # 20. DOCS-ONLY GATE SKIP (owner ruling 2026-09-12 11:04Z). A commit whose
  #     every changed path is markdown NOT compiled into the binary must skip
  #     LEG1 — journaled + visible, never a silent absence of a gate.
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
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$DOCS_SHA" --branch docs-fixture --wait 5 2>&1)" || RC=$?
  check_rc "docs-only-chain-green" "$RC" 0
  grep -q "GATE-SKIPPED-DOCS sha=$DOCS_SHA" "$T/journal.log" && ok "docs-only-skip-journaled" || bad "docs-only-skip-journaled"
  grep -q "reason=" "$T/journal.log" && ok "docs-only-skip-names-reason" || bad "docs-only-skip-names-reason"
  grep -q "ONTOLOGY.md" "$T/journal.log" && ok "docs-only-skip-names-paths" || bad "docs-only-skip-names-paths"
  [ -s "$T/prchecks.log" ] && bad "docs-only-dispatched-no-gate" || ok "docs-only-dispatched-no-gate"
  grep -q "LEG1 gate start" "$T/journal.log" && bad "docs-only-no-gate-start" || ok "docs-only-no-gate-start"
  # #158 REVIEWER GAP: the docs-only path SKIPS the receipt check, and "skipped"
  # must not be readable as "claimed". Two assertions, because either alone is
  # satisfied by the wrong implementation: the journal must SAY no receipt is
  # required (a silently absent check is not evidence of a decision), and it
  # must NOT say one was consumed (a check that ran and passed here would be
  # claiming evidence for a gate that never ran in this chain).
  # Positive control: `receipt-consumed-positive-control` above proves the OK
  # line IS emitted when a real receipt exists — without it, "not claimed" would
  # pass on a chain that never emits the line under any condition.
  grep -q "gate receipt NOT REQUIRED (docs-only skip" "$T/journal.log" \
    && ok "docs-only-no-receipt-claimed" || bad "docs-only-no-receipt-claimed"
  grep -q "LEG1 gate receipt OK" "$T/journal.log" \
    && bad "docs-only-must-not-claim-a-consumed-receipt" || ok "docs-only-claims-no-consumed-receipt"
  case "$OUT" in *SWAPPED*) ok "docs-only-chain-completed" ;; *) bad "docs-only-chain-completed: $OUT" ;; esac
  case "$OUT" in *"GATE SKIPPED"*) ok "docs-only-skip-visible-on-stderr" ;; *) bad "docs-only-skip-visible-on-stderr" ;; esac

  # 20b. NEGATIVE CASE: README.md IS include_str!'d from src/lib.rs, so a commit
  #      touching it changes compiled output and MUST still gate. If this ever
  #      skips, the skip predicate has become an extension check.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$CMDSHA" --branch compiled-md-fixture --wait 5 2>&1)" || RC=$?
  check_rc "compiled-md-chain-green" "$RC" 0
  grep -q "GATE-SKIPPED-DOCS" "$T/journal.log" && bad "compiled-md-not-skipped" || ok "compiled-md-not-skipped"
  grep -q "$CMDSHA" "$T/prchecks.log" && ok "compiled-md-gate-dispatched" || bad "compiled-md-gate-dispatched"

  # 20c. the escape hatch: OC_SHIPCHAIN_NO_DOCS_SKIP=1 forces the gate even for a
  #      docs-only sha (a gate that can vanish needs a way to summon it back).
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(OC_SHIPCHAIN_NO_DOCS_SKIP=1 FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$DOCS_SHA" --branch docs-fixture --wait 5 2>&1)" || RC=$?
  check_rc "docs-skip-override-chain-green" "$RC" 0
  grep -q "GATE-SKIPPED-DOCS" "$T/journal.log" && bad "docs-skip-override-disables" || ok "docs-skip-override-disables"
  grep -q "$DOCS_SHA" "$T/prchecks.log" && ok "docs-skip-override-gates" || bad "docs-skip-override-gates"

  # 20e. THE RELEASE-NOTE SHAPE (#155). The issue's claim is that the mandatory
  #      changelog commit re-enters the full CI gate for prose the gate does not
  #      enforce. That claim was AUDITED before it was implemented, and the
  #      predicate already answers correctly: CHANGELOG.md is not in the derived
  #      compiled-md set, so a range that contains ONLY the release note is
  #      docs-only and skips. What the suite lacked was any arm proving it for
  #      THIS path, on the shape #975 actually hit — the note committed AFTER the
  #      code it documents has already landed on main.
  #
  #      Two halves, because "skips" alone is satisfied by a predicate that skips
  #      everything:
  #        (1) changelog-only on top of landed code -> ZERO dispatches, and the
  #            journal carries the auditable link (sha + the path that earned it)
  #        (2) the same note bundled WITH code -> EXACTLY ONE dispatch. The count
  #            is the assertion, not the presence: #155 is a claim about a
  #            REDUNDANT cycle, so "a gate ran" cannot discriminate it.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  # (1) the release note alone, on top of the landed tree.
  git -C "$T/clone" checkout -qB changelog-fixture main
  printf '\n## v0.4.999\n- release prose only\n' >> "$T/clone/CHANGELOG.md"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "docs: changelog for the shipped range" --trailer "Session-Id: $FIXTURE_SESSION"
  CL_SHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q -f origin changelog-fixture
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$CL_SHA" --branch changelog-fixture --wait 5 2>&1)" || RC=$?
  check_rc "changelog-only-chain-green" "$RC" 0
  grep -q "GATE-SKIPPED-DOCS sha=$CL_SHA" "$T/journal.log" \
    && ok "changelog-only-skip-journaled" || bad "changelog-only-skip-journaled"
  grep -q "CHANGELOG.md" "$T/journal.log" \
    && ok "changelog-only-skip-names-the-path" || bad "changelog-only-skip-names-the-path"
  [ -s "$T/prchecks.log" ] && bad "changelog-only-dispatch-count (want 0 got $(wc -l < "$T/prchecks.log"))" \
    || ok "changelog-only-dispatch-count"
  # (2) the same note bundled with code: exactly ONE dispatch, never two.
  rm -f "$T/journal.log" "$T/prchecks.log"
  git -C "$T/clone" checkout -qB changelog-code-fixture main
  printf '\n## v0.4.998\n- note\n' >> "$T/clone/CHANGELOG.md"
  printf 'pub fn x() {}\n' >> "$T/clone/src/lib.rs"
  git -C "$T/clone" add -A && git -C "$T/clone" commit -qm "feat: code plus its changelog" --trailer "Session-Id: $FIXTURE_SESSION"
  CC_SHA="$(git -C "$T/clone" rev-parse HEAD)"
  git -C "$T/clone" push -q -f origin changelog-code-fixture
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  RC=0; OUT="$(FAKE_PRCHECKS_LOG="$T/prchecks.log" run_chain --sha "$CC_SHA" --branch changelog-code-fixture --wait 5 2>&1)" || RC=$?
  check_rc "changelog-code-chain-green" "$RC" 0
  grep -q "GATE-SKIPPED-DOCS" "$T/journal.log" && bad "changelog-code-not-skipped" || ok "changelog-code-not-skipped"
  _cc_disp="$(grep -c "$CC_SHA" "$T/prchecks.log" 2>/dev/null || echo 0)"
  [ "$_cc_disp" -eq 1 ] && ok "changelog-code-gate-exactly-once" \
    || bad "changelog-code-gate-exactly-once (want 1 got $_cc_disp)"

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
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main

  # 21a. INSIDE the cgroup -> the detach MUST fire, and the re-exec'd chain
  #      must still carry the SAME argv (a drained "$@" would die rc 2 with
  #      "--sha required" — the failure mode ORIG_ARGS exists to prevent).
  rm -f "$T/journal.log" "$T/detach-a.log" "$T/detach-stdio.log"
  RC=0; OUT="$(OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
    OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
    OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
    OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
    OC_SHIPCHAIN_IN_UNIT_CGROUP=1 OC_SHIPCHAIN_DETACH_CMD="$T/fake-detach" \
    OC_SHIPCHAIN_LOG="$T/detach-stdio.log" \
    FAKE_DETACH_LOG="$T/detach-a.log" FAKE_PRCHECKS_LOG="$T/prchecks.log" \
      bash "$SELF" --sha "$DSHA" --branch detach-fixture --wait 5 2>&1)" || RC=$?
  check_rc "detach-inside-cgroup-rc" "$RC" 0
  [ -s "$T/detach-a.log" ] && ok "detach-fired" || bad "detach-fired"
  grep -q -- "--sha $DSHA" "$T/detach-a.log" && ok "detach-preserves-argv" || bad "detach-preserves-argv"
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
      bash "$SELF" --sha "$DSHA" --branch detach-fixture --wait 5 2>&1)" || RC=$?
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
      bash "$SELF" --sha "$DSHA" --branch detach-fixture --wait 5 2>&1)" || RC=$?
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
  FAKE_SLOW_GATE=3 \
  OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
  OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
  OC_TOOLS_NOLOG=1 OC_SHIPCHAIN_LEDGER="$J" \
  OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" \
  bash "$SELF" --sha "$SHA" --branch detach-fixture --wait 5 > "$T/surv.out" 2>&1 &
CHAIN_PID=$!
i=0
while [ "$i" -lt 300 ]; do
  grep -q "LEG1 gate start" "$J" 2>/dev/null && break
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
        bash "$SELF" --sha "$DSHA" --branch detach-fixture --wait 5 2>&1)" || _rc=$?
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
      bash "$SELF" --sha "$DSHA" --branch detach-fixture --wait 5 2>&1)" || RC=$?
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
      bash "$SELF" --sha "$DSHA" --branch detach-fixture --wait 5 2>&1)" || RC=$?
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
  # while LEG1's gate child is still running, so a chain that resumes goes on to
  # print the completion marker -- and its ABSENCE is what proves termination
  # rather than a late exit.
  rm -f "$T/journal.log" "$T/prchecks-sig.log" "$T/sig.out"
  git -C "$T/clone" checkout -q main
  git -C "$T/clone" reset -q --hard origin/main
  cat > "$T/sig-driver.sh" <<'DRIVER'
#!/usr/bin/env bash
T="$1"; SELF="$2"; SHA="$3"
FAKE_SLOW_GATE=2 FAKE_PRCHECKS_LOG="$T/prchecks-sig.log" \
OC_SHIPCHAIN_IMPL=0 OC_PRCHECKS_BIN="$T/fake-prchecks" OC_DEPLOY_BIN="$T/fake-deploy" \
OC_ISSUELOG_BIN="$T/fake-issuelog" OC_FORK_REPO="$T/clone" \
OC_TOOLS_NOLOG=0 OC_TOOLS_LOG="$T/tools-sig.log" OC_SHIPCHAIN_NO_ISSUE_PROBE=1 OC_SHIPCHAIN_LEDGER="$T/journal.log" \
OC_SHIPCHAIN_FREEZE_OVERRIDE=1 OC_DEPLOY_STATE_DIR="$T/state" OC_SHIPCHAIN_IN_UNIT_CGROUP=0 \
  bash "$SELF" --sha "$SHA" --branch feat --wait 5 >"$T/sig.out" 2>&1 &
pid=$!
i=0
while [ "$i" -lt 400 ]; do [ -s "$T/prchecks-sig.log" ] && break; i=$((i+1)); sleep 0.02; done
kill -TERM "$pid" 2>/dev/null
wait "$pid"
echo "rc=$?"
DRIVER
  chmod +x "$T/sig-driver.sh"
  SIGLINE="$(bash "$T/sig-driver.sh" "$T" "$SELF" "$FSHA" 2>/dev/null | tail -1)"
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
release_ship_lock() { :; }; journal_summary() { :; }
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
    printf '{\n  "deployed": {\n    "sha": "%s"\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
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
release_ship_lock() { :; }; journal_summary() { :; }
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
  # rc 9 = SHIP-LOCK-TIMEOUT: never got past the landing lock, nothing external.
  _ra_ck "rearm-rc9-lock-retry" "lock-retry" "ship lock timeout" 9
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
  status) printf '{\n  "deployed": {\n    "sha": "%s"\n  }\n}\n' "$(cat "${OC_DEPLOY_STATE_DIR:-/tmp}/deployed.sha" 2>/dev/null)" ;;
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
    *'$((WAIT + 600))'*) ok "323-budget-derives-from-WAIT (WAIT+600 = 3300s > trunk 2700s)" ;;
    '')                  bad "323-budget-derives-from-WAIT: no SWAP_WAIT seam in \$SELF -- a poll count was restored, the #323 defect" ;;
    *)                   bad "323-budget-derives-from-WAIT: seam is not the WAIT+600 derivation: $_sw_line" ;;
  esac
  # The malformed-seam guard must be present beside it: a non-integer (or 0)
  # falls back to the default rather than becoming a broken `-lt`, which under
  # set -e aborts with a COMPARISON error and reads as a swap failure.
  grep -qF "case \"\$SWAP_WAIT\" in ''|*[!0-9]*|0) SWAP_WAIT=\$((WAIT + 600)) ;; esac" "$SELF" 2>/dev/null \
    && ok "323-budget-malformed-seam-guarded" \
    || bad "323-budget-malformed-seam-guarded: no ''|*[!0-9]*|0 fallback beside the seam"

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
    printf '{\n  "deployed": {\n    "sha": "%s"\n  }\n}\n' "$(cat "$d/deployed.sha" 2>/dev/null)" ;;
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