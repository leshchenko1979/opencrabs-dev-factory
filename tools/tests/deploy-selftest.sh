#!/usr/bin/env bash
# =============================================================================
# deploy-selftest.sh — the BODY of the deploy suite, moved VERBATIM.
#
# SOURCED, never executed: `selftest()` (tools/lib/oc-deploy-lib.sh) is a thin
# wrapper that `.`-sources this file. It must stay SOURCED because the body
# declares `local T pass=0 fail=0` and defines check_rc/check_has as NESTED
# functions that close over those locals — an exec or a subprocess breaks both.
#
# T5-bis (four-way split): the suite is ONE suite and it still covers all four
# stages, so `selftest()` first loads the four tools' functions into this shell
# (oc_deploy_load_funcs) and every child below invokes the tool that OWNS its
# verb — `oc-build` (ship/features), `oc-swap` (swap-execute), `oc-fanout`
# (fanout), `oc-status` (poll/status/watch). Until factory #168 cut 5 those
# children went through the `oc-deploy` dispatcher; it is deleted, so the suite
# names the owner directly. Entry point: `oc-build --selftest` (any stage tool
# answers it, since `selftest()` lives in the shared library).
#
# Nothing about the CHECKS changed — only the paths that pin SOURCE SHAPE
# (SRC_*) and the sandbox tree in 10f-ter.
#
# WHY IT LIVES HERE: the tool was 5,011 lines, 2,186 of them selftest fixture.
# Extraction is verifiable by PASS COUNT: the battery's deploy-selftest section
# must report the same number of passing arms before and after.
# =============================================================================
# =============================================================================
# STANDALONE EXECUTION IS REFUSED (#167) — and this guard is the reason.
#
# The header above says SOURCED-ONLY, and it was true; but a file named and
# shaped like a suite invites `bash tools/tests/deploy-selftest.sh`, and doing so
# used to burn a full diagnosis cycle on a ghost: the body runs with NO function
# defined, so the first `post_verify` call dies "command not found" (rc 127,
# non-fatal — the suite has no `set -e`), and the next read of `$PV_MATCH` then
# dies under `set -u` with `PV_MATCH: unbound variable`. The red described the
# INVOCATION, never the code: the same 2,500-line body passes 537/0 through
# `tools/ship/oc-deploy --selftest`.
#
# `[ "$0" = "$BASH_SOURCE" ]` is the discriminator: under `.`-source $0 stays the
# SOURCING script while BASH_SOURCE is this file, so the two differ; executed
# directly they are equal. `return 3` is the sourced form (it would be a syntax
# error at top level, hence the `2>/dev/null ||` fallback to `exit 3`) — the same
# shape `tools/lib/oc-deploy-lib.sh` uses. rc 3, not 1: a REFUSED invocation is
# not a test verdict, and the exit code has to say so.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  printf '%s\n' "deploy-selftest.sh is SOURCED-ONLY — run via: tools/ship/oc-build --selftest (or any stage tool: oc-swap/oc-fanout/oc-status --selftest)." >&2
  return 3 2>/dev/null || exit 3
fi
  # M2-21 (2026-09-12): hermetic by construction, NOT by argv shape. The fixture
  # children below (`ship --sha <temp-repo HEAD> --execute`) inherit this and stay
  # out of the production tools.log even if the shared predicate regresses.
  export OC_TOOLS_NOLOG=1
  local T pass=0 fail=0 skipn=0 rc out
  T="$(mktemp -d)" || return 1
  export OC_DEPLOY_NO_WATCH=1  # piggyback OFF in selftest (explicit watch tests below run it for real)
  export OC_SWAP_IN_UNIT_CGROUP=0 # selftest sandboxes everything — do not systemd-run re-exec
  # (#623) hermetic: the fan-out's bounded re-send must never SLEEP inside a
  # selftest. The legs below set their own budget explicitly to exercise it.
  export OC_DEPLOY_NOTIFY_RETRY_BUDGET=0
  # (#315) hermetic: the a2a boot-readiness probe must never SLEEP inside a
  # selftest, and it must never add a transport call to an arm that counts them.
  # The #315 arms below opt back in with explicit OC_A2A_BOOT_WAIT/POLL values.
  export OC_A2A_BOOT_WAIT=0
  # #766: the fork-release publish tail is OFF for every selftest fixture —
  # publish-leg cases below opt back in with OC_DEPLOY_NOPUBLISH=0. This is
  # a SAFETY floor, not convenience: a fixture that forgot OC_DEPLOY_GH would
  # otherwise reach REAL GitHub (the same class the notify stub closes).
  export OC_DEPLOY_NOPUBLISH=1
  # v0.4.153: hermetic cgroup. The battery itself runs INSIDE opencrabs-ops.service,
  # so auto-detection would make every nested swap-execute re-exec via systemd-run.
  # Forced OFF here; section 22 sets it per-invocation to exercise the detach path.
  export OC_SWAP_IN_UNIT_CGROUP=0
  local SD="$T/state"
  mkdir -p "$SD/tools" "$SD/backups" "$T/bin"
  # (#345) HERMETIC sidecar fan-out — a SAFETY floor, not tidiness.
  #
  # A green swap reaches sidecar_sync, and the tool's production defaults are
  # LIVE: `systemctl --user list-units --all 'opencrabs*.service'` on this box's
  # real units, then `systemctl --user restart` on each one whose MainPID exe
  # sha differs from the fixture artifact's — which it always does, the artifact
  # being a few bytes. Since factory#405 the fan-out is OPT-IN again (unset/0 =
  # skip), so an unarmed fixture would not reach it anyway; the floor is kept as
  # defence in depth for any leg that opts in without arming its own lister.
  # Without it, an opted-in FIXTURE would bounce the operator's
  # opencrabs.service and opencrabs-family.service from inside a test run.
  #
  # The floor is the tool's own documented seam: an EMPTY lister means no
  # candidates, so the loop body — the only code that reads a MainPID or
  # restarts a unit — never runs. Nothing else is redirected, so every other
  # leg's behaviour is unchanged. Legs that want the fan-out opt in explicitly
  # with OC_SWAP_SIDECARS=2 and clear the lister: 17n exercises the REAL
  # `systemctl` branch through a PATH shim, 17o/17o-bis assert the DEFAULT
  # skip (unset/0/1-on-sandbox) through those same seams.
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD/tools/no-sidecars"; chmod +x "$SD/tools/no-sidecars"
  export OC_SWAP_SIDECAR_LISTER="$SD/tools/no-sidecars"
  # (#192) HERMETIC session store for the fan-out's child->lane resolution. The
  # fan-out now asks the SESSION STORE what a commit trailer names, and every leg
  # below runs it as a CHILD PROCESS — so without this export the suite would
  # read the LIVE ops DB. That is the same non-hermeticity the notify stub and the
  # gh stub exist to prevent, one layer down, and it fails BOTH ways: it reddens
  # on a box whose profile differs, and it PASSES on a box whose DB happens to
  # hold the fixture uuids.
  #   aaaaaaaa/cccccccc/dddddddd/99999999  lanes — the uuids the pre-existing
  #       legs already notify, so their counts are UNCHANGED by this feature. That
  #       is deliberate: those legs must keep measuring what they were written to
  #       measure, and a resolver that rewrote a lane would redden them.
  #   e1111111  child WITH a parent lane (aaaaaaaa) — the #192 fix path
  #   e2222222  child with NO parent — the unresolvable path
  #   bbbbbbbb  deliberately ABSENT: the dead-uuid legs assert the TRANSPORT's
  #       rc 2 `no_route`, and a row here would mask it as a resolution.
  SDB="$SD/sessions.db"
  "$OC_TOOLS_DIR/lib/oc_sqlite" "$SDB" "
CREATE TABLE sessions (id TEXT PRIMARY KEY NOT NULL, title TEXT, model TEXT, created_at INTEGER NOT NULL, parent_session_id TEXT);
INSERT INTO sessions VALUES ('aaaaaaaa-1111-2222-3333-444444444444','lane fixture A','m',0,NULL);
INSERT INTO sessions VALUES ('cccccccc-1111-2222-3333-444444444444','lane fixture C','m',0,NULL);
INSERT INTO sessions VALUES ('dddddddd-1111-2222-3333-444444444444','lane fixture D','m',0,NULL);
INSERT INTO sessions VALUES ('99999999-8888-7777-6666-555555555555','lane fixture 9','m',0,NULL);
INSERT INTO sessions VALUES ('e1111111-1111-4111-8111-111111111111','subagent: fanout-child','m',0,'aaaaaaaa-1111-2222-3333-444444444444');
INSERT INTO sessions VALUES ('e2222222-2222-4222-8222-222222222222','subagent: fanout-orphan','m',0,NULL);" >/dev/null 2>&1 \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 could not plant the fan-out session store"; }
  export OC_SESSIONS_DB="$SDB"
  # #168 cut 5: the DISPATCHER is gone, so the children below name the tool that
  # OWNS each verb. This is deliberately NOT a router function: a leg that called
  # a shim could pass while the file that owns the behaviour was broken, which is
  # the defect the earlier cuts removed from the 21a-21e and recover-receipt legs.
  # `selftest()` therefore receives NO argv (the `--selftest` arm calls it bare),
  # so nothing here may read `$1` — the old `${1:-...}` default silently took the
  # FLAG as the binary path and reddened 378 legs the moment a stage tool ran the
  # suite (measured: oc-build --selftest -> 142 pass / 378 fail before this fix).
  # Absolute, so a re-exec after cd into tmp can still resolve them.
  local BUILD_BIN="$OC_TOOLS_DIR/ship/oc-build" SWAP_BIN="$OC_TOOLS_DIR/ship/oc-swap" \
        FANOUT_BIN="$OC_TOOLS_DIR/ship/oc-fanout" STATUS_BIN="$OC_TOOLS_DIR/ship/oc-status"
  # #168 cut 5: `lineage-check` left the library for its own tool, so the 21a-21e
  # legs go to it DIRECTLY. They used to run through the dispatcher, which made
  # them pass on a shim while the tool they claimed to cover could be broken —
  # the leg must name the file that owns the verdict.
  local LV_BIN="$OC_TOOLS_DIR/ship/oc-verify-lineage"
  # #168 cut 5: `recover-receipt` left the library for a MODE of oc-status, so
  # its legs name that tool directly. Reached through the dispatcher they would
  # pass on the shim and prove nothing about the file that owns the repair.
  local RR_BIN="$OC_TOOLS_DIR/ship/oc-status"
  # T5-bis: the split moved code out of the one file the source-shape guards
  # below used to grep. Each such guard reads the file that OWNS what it pins.
  local SRC_LIB="$OC_TOOLS_DIR/lib/oc-deploy-lib.sh" SRC_BUILD="$OC_TOOLS_DIR/ship/oc-build"
  local SRC_SWAP="$OC_TOOLS_DIR/ship/oc-swap" SRC_FANOUT="$OC_TOOLS_DIR/ship/oc-fanout"
  # (#343) `resolve_lane` moved OUT of oc-fanout into the shared library, so the
  # source-shape guards that pin its internals must read the file that OWNS them
  # now. Keeping them pointed at SRC_FANOUT would go red on a correct change and,
  # worse, could be "fixed" later by copying the guard text back into the caller.
  local SRC_SESSIONS="$OC_TOOLS_DIR/lib/oc-sessions.sh"
  local SRC_STATUS="$OC_TOOLS_DIR/ship/oc-status" SRC_SEAL="$OC_TOOLS_DIR/ship/oc-seal"
  check_rc() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: $1 rc=$2 want=$3"; fi; }
  check_has() { case "$2" in *"$3"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "SELFTEST FAIL: $1 missing: $3" ;; esac; }
  check_not_has() { case "$2" in *"$3"*) fail=$((fail+1)); echo "SELFTEST FAIL: $1 must NOT contain: $3" ;; *) pass=$((pass+1)) ;; esac; }
  check_lacks() { case "$2" in *"$3"*) fail=$((fail+1)); echo "SELFTEST FAIL: $1 must NOT contain: $3" ;; *) pass=$((pass+1)) ;; esac; }
  # factory #455: SKIP is a THIRD verdict, never folded into PASS (same shape as
  # ship-selftest's skip). Used ONLY where the host genuinely cannot run an arm
  # (no systemd user bus). A missing SEAM — an empty argv capture, an absent
  # function — is a FAIL, never a skip: a mutant must not pass vacuously.
  skip() { skipn=$((skipn+1)); echo "skip $1"; }
  # stubs
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD/tools/val-ok";       chmod +x "$SD/tools/val-ok"
  printf '#!/usr/bin/env bash\nexit 2\n' > "$SD/tools/val-fail";     chmod +x "$SD/tools/val-fail"
  # KERNEL D2: carrier features stubs (resolution aborts on read failure)
  printf '#!/usr/bin/env bash\necho telegram\n' > "$SD/tools/carrier";      chmod +x "$SD/tools/carrier"
  printf '#!/usr/bin/env bash\nexit 3\n'        > "$SD/tools/carrier-fail"; chmod +x "$SD/tools/carrier-fail"
  # consent stubs retired 2026-08-28 (consent process eliminated)
  printf '#!/usr/bin/env bash\necho "launch $*" >> "%s"; exit 0\n' "$T/launch.log" > "$SD/launch"; chmod +x "$SD/launch"
  # notify shim (verb stub): logs every call; dead uuid bbbb -> rc 2. Created
  # early so the swap-execute DRILL case (11) can assert zero verb calls.
  cat > "$SD/notify" <<'NSTUB'
#!/usr/bin/env bash
echo "$*" >> "${NOTIFY_LOG:?}"
# (#192) The ADDRESS, on its own stream. `$*` carries --title/--text too, and the
# TEXT quotes commit bodies -- which contain the very Session-Id trailer these
# legs are about. Grepping the full argv for a uuid therefore answers with the
# QUOTE, not the address: a leg asserting "the child was not woken" reddens on
# the text that describes the child, and a leg asserting "the phantom WAS sent"
# passes even when nothing was addressed to it. That is a disarmed control, so
# the address gets its own line and the legs read THIS.
for last; do :; done
printf '%s\n' "$last" >> "${NOTIFY_LOG:?}.addr"
[ "$last" = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb" ] && exit 2
exit 0
NSTUB
  chmod +x "$SD/notify"
  export NOTIFY_LOG="$T/notify.log"; : > "$NOTIFY_LOG"
  cat > "$SD/gh" <<'STUB'
#!/usr/bin/env bash
[ -n "${GH_LOG:-}" ] && echo "$*" >> "$GH_LOG"
# 6b-6e (F-1 fusion v0.4.97): ship-wait stub arm PREEMPTS the main case when
# OC_TEST_SHIPWAIT_HEAD is set — run 555's head_sha tracks the shipped sha.
if [ -n "${OC_TEST_SHIPWAIT_HEAD:-}" ]; then
  case "$*" in
    *actions/runs/555/jobs*)
      echo "{\"jobs\":[{\"name\":\"ORDER gates\"},{\"name\":\"Linux amd64 ($OC_TEST_SHIPWAIT_HEAD, telegram)\"}]}" ;;
    *actions/runs/555*)
      case "${OC_TEST_SHIPWAIT_CONCL:-}" in
        completed-success) echo "{\"status\":\"completed\",\"conclusion\":\"success\",\"head_sha\":\"$OC_TEST_SHIPWAIT_HEAD\"}" ;;
        completed-failure) echo "{\"status\":\"completed\",\"conclusion\":\"failure\",\"head_sha\":\"$OC_TEST_SHIPWAIT_HEAD\"}" ;;
        *)                 echo "{\"status\":\"in_progress\",\"conclusion\":null,\"head_sha\":\"$OC_TEST_SHIPWAIT_HEAD\"}" ;;
      esac ;;
    *workflows/ship-linux.yml/runs*) echo '{"workflow_runs":[{"id":555}]}' ;;
    *) echo '{}' ;;
  esac
  exit 0
fi
# factory #312: THE DESCENDANT TEMPTATION, as a PRE-EMPT block in the same shape
# as the #6b-6e one above. oc-build's ship-wait poll re-derives its run from the
# WORKFLOW LISTING whenever it holds no adopted id, and that scan ADMITS a run
# building a DESCENDANT of the shipped sha (a coalesced carrier run). #312 was
# that scan being reached when an id HAD been adopted, so the tip's newer run
# won. Two knobs let a leg put a newer, descendant-building run in front of it:
#   OC_TEST_CAND_ROWS  the id the LISTING answers with, and the run id whose
#                      metadata/jobs arms answer below. UNSET => this block is
#                      skipped entirely and the main case answers exactly as it
#                      always did (the listing stays `[{"id":111}]`), so no
#                      pre-existing leg can change meaning.
#   OC_TEST_CAND_SHA   that run's head_sha — a DESCENDANT of the shipped sha, so
#                      `merge-base --is-ancestor` ADMITS it into the scan.
# The id is read from the ENV rather than baked into a case pattern, so the arm
# cannot collide with a specific `actions/runs/<id>` arm below; the pre-empt is
# what keeps this id from being swallowed by the generic `*actions/runs/777*`.
if [ -n "${OC_TEST_CAND_ROWS:-}" ]; then
  case "$*" in
    *actions/runs/"$OC_TEST_CAND_ROWS"/jobs*)
      echo "{\"jobs\":[{\"name\":\"ORDER gates\"},{\"name\":\"Linux amd64 ($OC_TEST_CAND_SHA, telegram)\"}]}"; exit 0 ;;
    *actions/runs/"$OC_TEST_CAND_ROWS"*)
      echo "{\"status\":\"completed\",\"conclusion\":\"success\",\"head_sha\":\"$OC_TEST_CAND_SHA\"}"; exit 0 ;;
    *workflows/ship-linux.yml/runs*)
      echo '{"workflow_runs":[{"id":'"$OC_TEST_CAND_ROWS"'}]}'; exit 0 ;;
  esac
  # NO catch-all here ON PURPOSE: every URL this block does not own must FALL
  # THROUGH to the main case below. A `*) echo '{}'; exit 0` would swallow the
  # ADOPTION PROBE (`actions/runs?head_sha=<sha>`) into an empty answer, and the
  # leg would then measure "no adoptable run" instead of the adoption it is
  # about — a fixture that quietly disarms the very arm under test.
fi
# factory #331: THE DISPATCHED RUN'S OWN IDENTITY, as a PRE-EMPT block in the
# same shape as #312's above. oc-build's dispatch arm now PINS the id of the
# run `gh workflow run` just created, and the poll must bind to THAT id rather
# than re-derive a run from a listing. This block puts a PEER LANE's newer run
# at the top of every candidate listing, so a poll that re-derives will name it.
#   OC_TEST_PIN_OWN        the run id this ship "created" (must win)
#   OC_TEST_PIN_PEER       a NEWER peer run (must lose)
#   OC_TEST_PIN_SHA        the sha the OWN run's job names decode to
#   OC_TEST_PIN_PEER_SHA   the sha the PEER run built. Two peer flavours:
#                            set   -> a coalesced descendant: it decodes to a
#                                     real sha that CONTAINS ours, so the
#                                     ancestry test admits it (the tempting
#                                     peer — only the pin can outrank it)
#                            unset -> a PRE-BUILD FAILURE: its only job is
#                                     ORDER gates, no name decodes. This is the
#                                     measured #331 peer (`GATE SHAPE FAIL:
#                                     source_ref must be a full 40-hex sha`),
#                                     admitted ONLY by the removed head_sha
#                                     fallback, since head_sha is the carrier
#                                     branch tip and contains every landed sha.
#   OC_TEST_PIN_TIP        both runs' head_sha = the carrier branch TIP (a
#                          DESCENDANT of OC_TEST_PIN_SHA, as a real carrier run's
#                          is). This is what makes the head_sha fallback deadly
#                          rather than merely useless.
#   OC_TEST_PIN_STAMP      created_at for both rows (default 2099 — always at or
#                          after the dispatch instant, so the instant filter is
#                          never the thing that decides these legs)
if [ -n "${OC_TEST_PIN_OWN:-}" ]; then
  case "$*" in
    # factory #412: THE COMMIT-COMPARISON ARM. `oc-status` no longer ASSERTS
    # that a fallback run contains the requested sha — it asks GitHub
    # (`compare/<want>...<built>`, projected by --jq to bare `.status`), so the
    # stub has to answer that shape. UNSET => `diverged`: the fallback run is
    # NOT proven to contain anything, which is the honest default for a fixture
    # that has no git ancestry to compare. Legs that want the coalesced-carrier
    # case set `ahead`.
    #   OC_TEST_PIN_COMPARE       the status to answer (ahead|identical|behind|diverged)
    #   OC_TEST_PIN_COMPARE_FAIL  1 => the read itself fails (rc 1, no answer)
    #   OC_TEST_PIN_COMPARE_LOG   append one line per call, so a leg can count
    #                             them (the once-per-run cache is an assertion,
    #                             not a comment)
    *'compare/'*)
      [ -n "${OC_TEST_PIN_COMPARE_LOG:-}" ] && echo "$*" >> "$OC_TEST_PIN_COMPARE_LOG"
      [ -n "${OC_TEST_PIN_COMPARE_FAIL:-}" ] && { echo "HTTP 502: Bad Gateway" >&2; exit 1; }
      printf '%s\n' "${OC_TEST_PIN_COMPARE:-diverged}"; exit 0 ;;
    *runs?status=success*)
      # oc-status's poll listing: peer FIRST (newest), own second. A poll that
      # ranks by RECENCY names the peer; one that ranks by IDENTITY names own.
      #   OC_TEST_PIN_OMIT_OWN  1 => drop the OWN run from the listing entirely.
      #     That is the #412 production shape, not a convenience: after the
      #     carrier workflow rename the run that BUILT the requested sha was
      #     STRUCTURALLY INVISIBLE to the listing (it lived under a filename
      #     resolved at a different ref), so pass 1 had nothing to find and pass
      #     2 substituted an unrelated run. With #331's full listing the own run
      #     is always present, pass 1 always finds an exact build, and a leg
      #     built on it asserts the gate by never reaching it — vacuous.
      if [ -n "${OC_TEST_PIN_OMIT_OWN:-}" ]; then
        printf '{"workflow_runs":[{"id":%s}]}\n' \
          "${OC_TEST_PIN_PEER:?OC_TEST_PIN_PEER unset with OC_TEST_PIN_OWN}"
      else
        printf '{"workflow_runs":[{"id":%s},{"id":%s}]}\n' \
          "${OC_TEST_PIN_PEER:?OC_TEST_PIN_PEER unset with OC_TEST_PIN_OWN}" \
          "$OC_TEST_PIN_OWN"
      fi; exit 0 ;;
    *workflows/ship-linux.yml/runs*event=workflow_dispatch*)
      printf '{"workflow_runs":[{"id":%s,"created_at":"%s"},{"id":%s,"created_at":"%s"}]}\n' \
        "${OC_TEST_PIN_PEER:?OC_TEST_PIN_PEER unset with OC_TEST_PIN_OWN}" \
        "${OC_TEST_PIN_STAMP:-2099-01-01T00:00:00Z}" \
        "$OC_TEST_PIN_OWN" "${OC_TEST_PIN_STAMP:-2099-01-01T00:00:00Z}"; exit 0 ;;
    *actions/runs/"${OC_TEST_PIN_PEER}"/jobs*)
      if [ -n "${OC_TEST_PIN_PEER_SHA:-}" ]; then
        echo '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 ('"$OC_TEST_PIN_PEER_SHA"', telegram)"}]}'
      else
        echo '{"jobs":[{"name":"ORDER gates"}]}'
      fi; exit 0 ;;
    *actions/runs/"${OC_TEST_PIN_PEER}"*)
      echo '{"status":"completed","conclusion":"failure","created_at":"'"${OC_TEST_PIN_STAMP:-2099-01-01T00:00:00Z}"'","head_sha":"'"${OC_TEST_PIN_TIP:-}"'"}'; exit 0 ;;
    *actions/runs/"${OC_TEST_PIN_OWN}"/jobs*)
      echo '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 ('"$OC_TEST_PIN_SHA"', telegram)"}]}'; exit 0 ;;
    *actions/runs/"${OC_TEST_PIN_OWN}"*)
      echo '{"status":"completed","conclusion":"success","created_at":"'"${OC_TEST_PIN_STAMP:-2099-01-01T00:00:00Z}"'","head_sha":"'"${OC_TEST_PIN_TIP:-}"'"}'; exit 0 ;;
  esac
fi
# factory #344: THE SUPERSEDER LISTING, as a PRE-EMPT block in the same shape as
# #312's and #331's above. When a carrier run concludes `cancelled`, oc-build
# asks this listing whether a LATER push run built a DESCENDANT of the shipped
# sha — that run is the one that superseded us, and its presence is what turns
# "CARRIER-RED, fix your tree" into "CARRIER-SUPERSEDED, re-arm".
#   OC_TEST_SUP_ROWS   the run id the listing answers with
#   OC_TEST_SUP_SHA    that run's head_sha. A DESCENDANT of the shipped sha
#                      => superseded; EQUAL to it => not a newer tree (skipped);
#                      unset => a row with no readable head_sha (skipped)
#   OC_TEST_SUP_EVENT  that run's event (default push — the only event the
#                      concurrency group can cancel). Set to workflow_dispatch
#                      to prove a dispatch run is never taken as a superseder.
# Every URL this block does not own FALLS THROUGH to the main case below, for
# the reason #312's comment gives: a catch-all would swallow the adoption probe.
if [ -n "${OC_TEST_SUP_ROWS:-}" ]; then
  case "$*" in
    *workflows/ship-linux.yml/runs*branch=main*)
      printf '{"workflow_runs":[{"id":%s,"head_sha":"%s","event":"%s"}]}\n' \
        "$OC_TEST_SUP_ROWS" "${OC_TEST_SUP_SHA:-}" "${OC_TEST_SUP_EVENT:-push}"; exit 0 ;;
  esac
fi
# factory #416: THE RUN-METADATA FETCH THAT FAILS. oc-fanout's rc-3 arm (it
# dies `gh api run fetch failed`) is one of the three deaths that used to be
# journaled under the run-start step name, so a leg needs a run whose metadata
# read is a 502 to observe the step name the tool writes for that death.
#   OC_TEST_FANOUT_APIFAIL  run id whose `actions/runs/<id>` read fails (exit 1)
# UNSET => this block is skipped and every pre-existing leg answers exactly as
# it did. A PRE-EMPT rather than a run-id arm in the main case below, because
# `*actions/runs/777*` and `*actions/runs/88*` are globs that would swallow a
# new id if it happened to share a prefix with one of them.
if [ -n "${OC_TEST_FANOUT_APIFAIL:-}" ]; then
  case "$*" in
    *actions/runs/"$OC_TEST_FANOUT_APIFAIL"*) echo "HTTP 502: Bad Gateway" >&2; exit 1 ;;
  esac
fi
case "$*" in
  # ---- factory #290 / task 15: THE EXACT-SHA PUSH-RUN PROBE ----------------
  # oc-build's dispatch leg now asks whether the push that just landed the sha
  # already started the carrier build, and ADOPTS that run instead of cutting a
  # duplicate. The query is the fleet's existing identity query
  # (`actions/runs?head_sha=<40hex>`) filtered to completed-success and
  # projected to `id<TAB>head_sha<TAB>path` — so this arm answers in EXACTLY
  # that projected shape, the same way oc-ship's push-arm stub does. A stub that
  # echoed raw JSON would answer a question the probe never asked (gh applies
  # --jq before the caller sees anything) and every adopt leg would fail for a
  # fixture reason instead of a tool reason.
  #
  # DEFAULTS ARE EMPTY ON PURPOSE: `{"workflow_runs":[]}` projected is NO ROWS,
  # i.e. "read OK, nothing adoptable", so every pre-existing execute leg keeps
  # dispatching exactly as it did and never sees a fail-closed notice.
  #   OC_TEST_PUSH_ROWS     run id to report (absent => no rows at all)
  #   OC_TEST_PUSH_SHA      that row's head_sha (default: the sha IN THE QUERY —
  #                         never a hard-coded one: a leg that ships a different
  #                         commit would otherwise get "no run for this sha" from
  #                         the fixture rather than from the tool)
  #   OC_TEST_PUSH_PATH     that row's workflow path (default: the carrier)
  #   OC_TEST_PUSH_STATUS   that row's status (default: completed)
  #   OC_TEST_PUSH_CONCL    that row's conclusion (default: success). Status
  #                         other than completed with any conclusion = #1167's
  #                         in-flight shape (queued/in_progress => rc 3, wait).
  #   OC_TEST_PUSH_API_FAIL exit 1 — the read itself failed
  #   OC_TEST_PUSH_GARBAGE  print a non-row line — the answer is unparseable
  # `?` is a ONE-CHARACTER GLOB in a case pattern, hence the single quotes.
  *'runs?head_sha='*)
    [ -n "${OC_TEST_PUSH_API_FAIL:-}" ] && { echo "HTTP 502: Bad Gateway" >&2; exit 1; }
    [ -n "${OC_TEST_PUSH_GARBAGE:-}" ] && { printf 'not a run row at all\n'; exit 0; }
    if [ -n "${OC_TEST_PUSH_ROWS:-}" ]; then
      _all="$*"; _q="${_all##*head_sha=}"; _q="${_q%%&*}"
      printf '%s\t%s\t%s\t%s\t%s\n' "${OC_TEST_PUSH_ROWS}" "${OC_TEST_PUSH_SHA:-$_q}" \
        "${OC_TEST_PUSH_STATUS:-completed}" "${OC_TEST_PUSH_CONCL:-success}" \
        "${OC_TEST_PUSH_PATH:-.github/workflows/ship-linux.yml}"
    fi
    exit 0 ;;
  # #1167: the poll leg's `actions/runs/<id>` metadata read for an IN-FLIGHT
  # run that must CONCLUDE during the wait (OC_TEST_PUSH_ROWS=<id> +
  # OC_TEST_PUSH_STATUS=in_progress). OC_TEST_PUSH_COUNTER (per-leg, the same
  # seam the #85 flaky stub and the #1162 trunk legs use) flips the answer from
  # in_progress to completed/success after OC_TEST_PUSH_FLIP reads, so a leg can
  # observe "waited, then GREEN" rather than a static answer. Without the
  # counter a stub that always says in_progress would hang the leg to its
  # timeout and prove nothing about the flip.
  *actions/runs/777001*)
    if [ -n "${OC_TEST_PUSH_FLIP:-}" ]; then
      _cf="${OC_TEST_PUSH_COUNTER:?OC_TEST_PUSH_COUNTER unset with OC_TEST_PUSH_FLIP}"
      _n=0; [ -f "$_cf" ] && _n="$(cat "$_cf" 2>/dev/null || echo 0)"
      case "$_n" in ''|*[!0-9]*) _n=0 ;; esac
      _n=$((_n + 1)); echo "$_n" > "$_cf"
      if [ "$_n" -le "$OC_TEST_PUSH_FLIP" ]; then
        echo '{"status":"in_progress","conclusion":null,"head_sha":"'"${OC_TEST_PUSH_SHA:-}"'"}'
      else
        echo '{"status":"completed","conclusion":"success","head_sha":"'"${OC_TEST_PUSH_SHA:-}"'"}'
      fi
      exit 0
    else
      # #312: a COMPLETED-SUCCESS adoption (OC_TEST_PUSH_ROWS=777001 with the
      # default status/conclusion) is polled BY ID by the ship-wait leg, and
      # that poll asks this arm for the run's metadata. Without this else the
      # arm fell through to the generic `*)` -> `{}` -> empty `status` -> "odd
      # run status '' — keep polling" until the deadline, so a completed
      # adoption could never be observed GREEN without a flip. The flip path
      # above stays intact: 6s depends on it to prove a run CONCLUDES.
      echo '{"status":"completed","conclusion":"success","head_sha":"'"${OC_TEST_PUSH_SHA:-}"'"}'
      exit 0
    fi ;;
  *actions/runs/777005*)
    echo '{"status":"completed","conclusion":"failure","head_sha":"'"${OC_TEST_PUSH_SHA:-}"'"}'
    exit 0 ;;
  # Factory #258: `gh run view` — oc-build's GATE-BEFORE-LAND now asks
  # oc-verify-job to bind a GREEN gated run to the sha being landed, and that
  # tool reads the run twice: metadata, then the jobs list whose NAME carries
  # the identity embed. Both shapes are answered here from ONE env knob, so a
  # leg can present a run that pins the shipped sha or a DIFFERENT one.
  # Without these arms the generic `*)` below answers `{}`, and oc-verify-job
  # would refuse every landing with rc 5 (run-not-found) — a fixture gap that
  # reads as a tool defect.
  "run view"*)
    # #387: THE UNREADABLE INSTRUMENT. `oc-verify-job` returns rc 6 when the box
    # could not ASK (transport/auth/rate-limit/5xx) and only claims ABSENCE
    # (rc 5) on gh's own 404 wording. This knob makes the IDENTITY read fail the
    # way a transport fault fails — the exact stderr pattern in the tool's
    # narrow retry list, and NO 404 wording — so leg 7e can drive rc 6 through
    # oc-build's gate. UNSET (every other leg): the arm answers as it always has.
    if [ -n "${OC_TEST_GATED_UNREADABLE:-}" ]; then
      printf '%s\n' 'Post "https://api.github.com/repos/leshchenko1979/opencrabs/actions/runs/777": net/http: TLS handshake timeout' >&2
      exit 1
    fi
    case "$*" in
      *"--json jobs"*)
        printf '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (%s, telegram)"}]}\n' "${OC_TEST_GATED_SHA:-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb}" ;;
      *)
        printf '{"status":"completed","conclusion":"success","displayTitle":"pr-checks","headSha":"%s","name":"pr-checks"}\n' "${OC_TEST_GATED_SHA:-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb}" ;;
    esac ;;
  # #766 publish-leg controls: release view/create/upload + the tag-move PATCH.
  #   OC_TEST_REL_EXISTS : space-list of tags that already exist (view -> rc 0)
  #   OC_TEST_REL_FAIL   : non-empty => create/upload/PATCH fail (tolerance case)
  #   OC_TEST_REL_CAPTURE: dir to copy the passed asset files into (content proof)
  "release view"*)
    _tag=""; for _w in $*; do case "$_w" in fork-*) _tag="$_w"; break;; esac; done
    case " ${OC_TEST_REL_EXISTS:-} " in *" $_tag "*) exit 0;; esac
    exit 1 ;;
  "release create"*|"release upload"*)
    [ -n "${OC_TEST_REL_FAIL:-}" ] && exit 1
    if [ -n "${OC_TEST_REL_CAPTURE:-}" ]; then
      for _a in "$@"; do case "$_a" in *.tar.gz|*SHA256SUMS|*build-flags.txt) cp -f "$_a" "$OC_TEST_REL_CAPTURE/" 2>/dev/null || true;; esac; done
    fi
    exit 0 ;;
  "release edit"*) exit 0 ;;
  "api -X PATCH"*refs/tags*)
    [ -n "${OC_TEST_REL_FAIL:-}" ] && exit 1
    exit 0 ;;
  *runs?status=failure*) echo '{"workflow_runs":[{"id":888,"status":"completed","conclusion":"failure"}]}' ;;
  *actions/runs/777/jobs*) echo '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb, telegram)","conclusion":"success"}]}' ;;
  *actions/runs/777*) echo '{"status":"completed","conclusion":"success"}' ;;
  *actions/runs/888/jobs*) echo '{"jobs":[{"name":"ORDER gates","conclusion":"success"},{"name":"Linux amd64 (eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee, telegram)","conclusion":"failure","check_run_url":"https://api.github.com/repos/leshchenko1979/opencrabs/check-runs/9001"}]}' ;;
  *runs?status=success*)
    if [ -n "${OC_TEST_GATES_FIRST:-}" ]; then echo '{"workflow_runs":[{"id":334}]}'
    elif [ -n "${OC_TEST_STALE_FIRST:-}" ]; then echo '{"workflow_runs":[{"id":999},{"id":111}]}'; else echo '{"workflow_runs":[{"id":111}]}'; fi ;;
  *actions/runs/334/jobs*) echo '{"jobs":[{"name":"ORDER gates (dddddddddddddddddddddddddddddddddddddddd)","conclusion":"success"},{"name":"Linux amd64 (dddddddddddddddddddddddddddddddddddddddd, telegram)","conclusion":"success"}]}' ;;
  *actions/runs/999/jobs*) echo '{"jobs":[{"name":"ORDER gates (2f604e56...)"}]}' ;;
  *actions/runs/998/jobs*) echo '{"jobs":[{"name":"ORDER gates (2f604e56...)"}]}' ;;
  # #68 TASK 2: run 995 DOES carry a decodable sha, so the only thing that can
  # stop it decoding is the decoder library being absent. It is a separate id from
  # 998 because 10f has already marked 998 done, and the idempotence guard would
  # answer before the decode path ran.
  *actions/runs/995/jobs*) echo '{"jobs":[{"name":"Linux amd64 (aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, telegram)"}]}' ;;
  *actions/runs/995*) echo '{"status":"completed","conclusion":"success"}' ;;
  *actions/runs/998*) echo '{"status":"completed","conclusion":"success"}' ;;
  # #84: run 997's JOB-LIST read FAILS (HTTP 500) while its metadata read
  # succeeds — the exact shape measured on run 44420005606 (run fetch OK, jobs
  # fetch dead in the same gh blip). Paired with 998, which was READ fine and
  # carries no decodable sha, so the two arms differ ONLY in whether the read
  # succeeded. That difference is the whole fix.
  *actions/runs/997/jobs*) echo "HTTP 500: Server Error" >&2; exit 1 ;;
  *actions/runs/997*) echo '{"status":"completed","conclusion":"success"}' ;;
  *workflows/ship-linux.yml/runs*) echo '{"workflow_runs":[{"id":111}]}' ;;
  *actions/runs/222/jobs*|*actions/runs/555/jobs*|*actions/runs/789/jobs*|*actions/runs/790/jobs*|*actions/runs/791/jobs*|*actions/runs/774/jobs*|*actions/runs/821/jobs*|*actions/runs/822/jobs*|*actions/runs/823/jobs*|*actions/runs/824/jobs*|*actions/runs/825/jobs*) echo '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (cccccccccccccccccccccccccccccccccccccccc, telegram)"}]}' ;;
  *actions/runs/333/jobs*) echo '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (dddddddddddddddddddddddddddddddddddddddd, telegram)"}]}' ;;
  *actions/runs/668/jobs*) echo '{"jobs":[{"name":"Linux amd64 (ffffffffffffffffffffffffffffffffffffffff, telegram)","conclusion":"failure","check_run_url":"https://api.github.com/repos/leshchenko1979/opencrabs/check-runs/9002"}]}' ;;
  *check-runs/9002/annotations*) echo '[]' ;;
  # --- factory #303 — THE ZERO-JOB / UNREADABLE-JOBS ARMS. A workflow file with
  # no `jobs:` key (or unparseable YAML) makes GitHub CREATE a run, FAIL it, and
  # dispatch NOTHING: `total_count: 0`, `jobs: []`. Measured on runs 46719281843 /
  # 46719414501, which mailed seven lanes each for a tree with no Rust change.
  #   680 = the jobs READ FAILS on a RED run  -> INSTRUMENT FAULT (rc 3, unmarked)
  #   681 = zero jobs, head HAS a trailer     -> the ACTOR arm (exactly one notify)
  #   682 = zero jobs, head has NO trailer    -> the no-actor arm (nobody mailed)
  #   683 = jobs read, >0, NO annotations     -> arm 2 UNCHANGED (the range sweep)
  # 683 is the NEGATIVE CONTROL: a "fix" that suppressed every RED notification
  # would pass 680/681/682 while destroying the tool's core behaviour.
  *actions/runs/680/jobs*) echo "HTTP 500: Server Error" >&2; exit 1 ;;
  *actions/runs/681/jobs*|*actions/runs/682/jobs*|*actions/runs/685/jobs*|*actions/runs/686/jobs*) echo '{"total_count":0,"jobs":[]}' ;;
  *actions/runs/683/jobs*) echo '{"total_count":1,"jobs":[{"name":"Linux amd64 (build)","conclusion":"failure","check_run_url":"https://api.github.com/repos/leshchenko1979/opencrabs/check-runs/9002"}]}' ;;
  *actions/runs/680*|*actions/runs/681*|*actions/runs/682*|*actions/runs/683*|*actions/runs/685*|*actions/runs/686*)
    if [ -f "${OC_DEPLOY_STATE_DIR:-}/red-head-303" ]; then
      echo "{\"status\":\"completed\",\"conclusion\":\"failure\",\"head_sha\":\"$(cat "${OC_DEPLOY_STATE_DIR}/red-head-303")\"}"
    else
      echo '{"status":"completed","conclusion":"failure"}'
    fi ;;
  *actions/runs/672/jobs*|*actions/runs/673/jobs*|*actions/runs/674/jobs*|*actions/runs/666/jobs*|*actions/runs/667/jobs*|*actions/runs/669/jobs*|*actions/runs/670/jobs*|*actions/runs/676/jobs*) echo '{"jobs":[{"name":"ORDER gates","conclusion":"success"},{"name":"Linux amd64 (eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee, telegram)","conclusion":"failure","check_run_url":"https://api.github.com/repos/leshchenko1979/opencrabs/check-runs/9001"}]}' ;;
  *check-runs/9001/annotations*) echo '[{"path":"bad.txt","start_line":3}]' ;;
  *actions/runs/444*) echo '{"status":"in_progress","conclusion":null}' ;;
  *actions/runs/222*|*actions/runs/333*|*actions/runs/555*|*actions/runs/789*|*actions/runs/790*|*actions/runs/791*|*actions/runs/774*|*actions/runs/821*|*actions/runs/822*|*actions/runs/823*|*actions/runs/824*|*actions/runs/825*) echo '{"status":"completed","conclusion":"success"}' ;;
  *actions/runs/66*|*actions/runs/67*|*actions/runs/77*|*actions/runs/88*)
    RED=""
    case "$*" in *actions/runs/66*|*actions/runs/67*|*actions/runs/77*|*actions/runs/88*) RED=1 ;; esac
    if [ -n "$RED" ] && [ -f "${OC_DEPLOY_STATE_DIR:-}/red-head" ]; then
      echo "{\"status\":\"completed\",\"conclusion\":\"failure\",\"head_sha\":\"$(cat "${OC_DEPLOY_STATE_DIR}/red-head")\"}"
    else
      echo '{"status":"completed","conclusion":"failure"}'
    fi ;;
  *runs/111/jobs*) echo '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, telegram)"}]}' ;;
  # #72: the carrier's OWN declaration — the dispatch leg probes this before
  # passing -f fork_version, because an undeclared dispatch input is a hard 422
  # from the API (it would break EVERY ship, not just this one).
  #   OC_TEST_CARRIER_FORK_VERSION=1 => the input IS declared (post-transition)
  #   unset                          => transition carrier, input absent
  *contents/.github/workflows/*)
    # OC_TEST_CARRIER_YML_FAIL=1 => the read itself FAILS (rc 1). This is NOT the
    # same state as "declared nothing": an unreadable contract must refuse, not
    # be read as a negative answer (#72).
    if [ -n "${OC_TEST_CARRIER_YML_FAIL:-}" ]; then exit 1; fi
    if [ -n "${OC_TEST_CARRIER_FORK_VERSION:-}" ]; then
      printf 'on:\n  workflow_dispatch:\n    inputs:\n      source_repository:\n        required: false\n      fork_version:\n        required: false\n'
    else
      printf 'on:\n  workflow_dispatch:\n    inputs:\n      source_repository:\n        required: false\n'
    fi ;;
  # Ship ontology Phase 4 (2026-11-30): the TRUNK GATE arm. `oc-swap` now reads
  # the post-merge verdict for the sha it is about to deploy, and REFUSES (rc 4)
  # unless a completed run of the CARRIER workflow (quick-build-linux.yml) names
  # that very sha and concluded success. This arm has to answer GREEN BY DEFAULT, or every
  # pre-existing swap-execute leg below would stop at the new gate and measure
  # it instead of the behaviour it was written to measure (the same fixture-gap
  # class the `run view` arm above documents).
  #   The headSha echoed back is the --commit value the CALLER passed, so the
  #   arm answers for whatever sha the leg under test is deploying — a fixed
  #   sha would green-light only one leg and refuse the rest.
  #   OC_TEST_TRUNK_CONCL: success (default) | failure | in_progress
  #     #292 (2026-12-01) added three more answers, because `cancelled` is the
  #     conclusion the workflow's own `cancel-in-progress: true` manufactures on
  #     every push to main and it used to read as RED:
  #       cancelled           -> ONE completed run, conclusion=cancelled, nothing
  #                              in flight (the sha was superseded and its gate
  #                              never finished). MUST be absent, NOT red.
  #       cancelled_inflight  -> that cancelled run PLUS a newer in_progress run
  #                              for the same sha (the measured tip shape).
  #       cancelled_failure   -> a NEWEST cancelled run beside an OLDER failure
  #                              run: the failure is a real verdict about the
  #                              tree, so the answer MUST stay red naming it.
  #     Without `cancelled_failure` a fix that answered "absent for any run list
  #     containing a cancel" would pass every other leg here.
  #   OC_TEST_TRUNK_EMPTY=1 : no run names the sha at all (the ABSENT case)
  #   OC_TEST_TRUNK_GARBAGE=1: the read returns non-JSON (parse-fail case)
  #   OC_TEST_TRUNK_FAIL=1 : the read itself fails (rc 1, network case)
  #   OC_TEST_TRUNK_WRONGSUBJ=1: a GREEN run for a DIFFERENT sha (the case the
  #     client-side headSha re-check exists to catch).
  #   OC_TEST_TRUNK_SLEEP=n  : the read SLEEPS n seconds (the timeout case)
  #   OC_TEST_TRUNK_FLIP=n   : #1162 — answer `in_progress` for the first n reads
  #     and `completed success` from read n+1 on, i.e. a gate that is STILL
  #     RUNNING and then CONCLUDES GREEN. Requires OC_TEST_TRUNK_COUNTER=<path>
  #     (the per-leg read counter). This is the knob the wait legs need: without
  #     an answer that CHANGES, "waited and then proceeded" and "never waited"
  #     are the same observation. OC_TEST_TRUNK_FLIP_RED=1 makes that concluding
  #     read a FAILURE instead of a success (the wait -> red path).
  #
  #   The pattern is `*--commit*` ON PURPOSE: only the trunk read passes
  #   --commit, so every OTHER `gh run list` call in the suite keeps the old
  #   `{}` answer from the `*)` arm below and no pre-existing leg changes
  #   meaning. Broadening this to a bare `"run list"*)` would silently rewrite
  #   the answers oc-ship's gate-resume reads.
  "run list"*--commit*)
    [ -n "${OC_TEST_TRUNK_SLEEP:-}" ] && sleep "$OC_TEST_TRUNK_SLEEP"
    [ -n "${OC_TEST_TRUNK_FAIL:-}" ] && { echo "HTTP 502: Bad Gateway" >&2; exit 1; }
    [ -n "${OC_TEST_TRUNK_GARBAGE:-}" ] && { echo "not json at all"; exit 0; }
    [ -n "${OC_TEST_TRUNK_EMPTY:-}" ] && { echo '[]'; exit 0; }
    # #327: A READ THAT FAILS ONCE AND THEN SUCCEEDS — the measured 2026-12-06
    # shape (the gate was in flight and healthy; ONE re-read hit `net/http: TLS
    # handshake timeout` and ended a 2700 s wait at 540 s). Two knobs, both
    # requiring OC_TEST_TRUNK_FAILCOUNTER — a PER-LEG counter, exactly like
    # FLIP's, because a shared path would let one leg's read index decide
    # another leg's answer:
    #   OC_TEST_TRUNK_FAIL_AT=<n>   -> read n, and only read n, fails rc 1
    #   OC_TEST_TRUNK_FAIL_FROM=<n> -> read n and EVERY later read fails rc 1
    # They count independently of OC_TEST_TRUNK_FLIP's counter, but both advance
    # exactly once per read, so index n is the same read in each and the two can
    # be combined: FLIP=1 + FAIL_AT=2 is "read 1 in flight, read 2 fails, read 3
    # green" — the production sequence.
    if [ -n "${OC_TEST_TRUNK_FAIL_AT:-}" ] || [ -n "${OC_TEST_TRUNK_FAIL_FROM:-}" ]; then
      _ff="${OC_TEST_TRUNK_FAILCOUNTER:?OC_TEST_TRUNK_FAILCOUNTER unset with OC_TEST_TRUNK_FAIL_AT/FAIL_FROM}"
      _fn=0; [ -f "$_ff" ] && _fn="$(cat "$_ff" 2>/dev/null || echo 0)"
      case "$_fn" in ''|*[!0-9]*) _fn=0 ;; esac
      _fn=$((_fn + 1)); echo "$_fn" > "$_ff"
      _ffail=0
      [ -n "${OC_TEST_TRUNK_FAIL_AT:-}" ] && [ "$_fn" = "$OC_TEST_TRUNK_FAIL_AT" ] && _ffail=1
      [ -n "${OC_TEST_TRUNK_FAIL_FROM:-}" ] && [ "$_fn" -ge "$OC_TEST_TRUNK_FAIL_FROM" ] && _ffail=1
      [ "$_ffail" = 1 ] && { echo "net/http: TLS handshake timeout" >&2; exit 1; }
    fi
    # the sha the CALLER asked about, taken from --commit
    _tsha=""; _prev=""
    for _w in "$@"; do
      [ "$_prev" = "--commit" ] && { _tsha="$_w"; _prev=""; continue; }
      [ "$_w" = "--commit" ] && _prev="--commit"
    done
    [ -n "${OC_TEST_TRUNK_WRONGSUBJ:-}" ] && _tsha="eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
    # #1162: a gate that is IN FLIGHT and then CONCLUDES. The measured defect was
    # a swap that refused while the run was still going, and the fix WAITS for it
    # — so the fixture has to be able to CHANGE ITS ANSWER between reads, which
    # no other knob here does. `OC_TEST_TRUNK_FLIP=n` answers `in_progress` for
    # the first n reads and `completed success` from read n+1 on. The read count
    # lives in OC_TEST_TRUNK_COUNTER (per-leg, exactly like the #85 flaky stub's
    # counter): a shared path would let one leg's reads conclude another leg's
    # run, and the leg that "passed" would be measuring the wrong read.
    if [ -n "${OC_TEST_TRUNK_FLIP:-}" ]; then
      _cf="${OC_TEST_TRUNK_COUNTER:?OC_TEST_TRUNK_COUNTER unset with OC_TEST_TRUNK_FLIP}"
      _n=0; [ -f "$_cf" ] && _n="$(cat "$_cf" 2>/dev/null || echo 0)"
      case "$_n" in ''|*[!0-9]*) _n=0 ;; esac
      _n=$((_n + 1)); echo "$_n" > "$_cf"
      if [ "$_n" -le "$OC_TEST_TRUNK_FLIP" ]; then
        printf '[{"databaseId":997,"headSha":"%s","status":"in_progress","conclusion":null}]\n' "$_tsha"
      elif [ -n "${OC_TEST_TRUNK_FLIP_RED:-}" ]; then
        # the run concludes RED instead of green: the wait must hand off to the
        # ordinary red path (stamp FAILED_TRUNK_RED, refuse), not to a refusal
        # that pretends the measurement never happened.
        printf '[{"databaseId":997,"headSha":"%s","status":"completed","conclusion":"failure"}]\n' "$_tsha"
      else
        printf '[{"databaseId":997,"headSha":"%s","status":"completed","conclusion":"success"}]\n' "$_tsha"
      fi
      exit 0
    fi
    case "${OC_TEST_TRUNK_CONCL:-success}" in
      in_progress) printf '[{"databaseId":991,"headSha":"%s","status":"in_progress","conclusion":null}]\n' "$_tsha" ;;
      failure)     printf '[{"databaseId":992,"headSha":"%s","status":"completed","conclusion":"failure"}]\n' "$_tsha" ;;
      # #292: the concurrency-cancel shapes. `cancelled` alone is the sha whose
      # gate was superseded and never re-ran; `cancelled_inflight` is the same
      # sha with a newer run already going; `cancelled_failure` keeps a REAL
      # failure in the list so a blanket "any cancel => absent" fix reddens here.
      cancelled)          printf '[{"databaseId":994,"headSha":"%s","status":"completed","conclusion":"cancelled"}]\n' "$_tsha" ;;
      cancelled_inflight) printf '[{"databaseId":995,"headSha":"%s","status":"in_progress","conclusion":null},{"databaseId":994,"headSha":"%s","status":"completed","conclusion":"cancelled"}]\n' "$_tsha" "$_tsha" ;;
      cancelled_failure)  printf '[{"databaseId":996,"headSha":"%s","status":"completed","conclusion":"cancelled"},{"databaseId":992,"headSha":"%s","status":"completed","conclusion":"failure"}]\n' "$_tsha" "$_tsha" ;;
      *)           printf '[{"databaseId":993,"headSha":"%s","status":"completed","conclusion":"success"}]\n' "$_tsha" ;;
    esac ;;
  *) echo '{}' ;;
esac
STUB
  chmod +x "$SD/gh"
  # #85: a SEPARATE gh stub whose API read can be made to fail, so the main
  # stub's semantics stay untouched. OC_TEST_API_FAIL_N = number of leading
  # failures on `runs?status=success`; UNSET = every call fails (the genuine-RED
  # control). The counter file is per-leg so legs cannot leak state into each
  # other — the failure that would hide is "leg 2 passes because leg 1 already
  # consumed the failures".
  cat > "$SD/gh-api-flaky" <<'FSTUB'
#!/usr/bin/env bash
[ -n "${GH_LOG:-}" ] && echo "$*" >> "$GH_LOG"
case "$*" in
  *runs?status=success*)
    _cf="${OC_TEST_API_COUNTER:?OC_TEST_API_COUNTER unset}"
    _n=0; [ -f "$_cf" ] && _n="$(cat "$_cf" 2>/dev/null || echo 0)"
    _n=$((_n + 1)); echo "$_n" > "$_cf"
    if [ -z "${OC_TEST_API_FAIL_N:-}" ] || [ "$_n" -le "$OC_TEST_API_FAIL_N" ]; then
      echo "HTTP 502: Bad Gateway (https://api.github.com/repos/x/actions/workflows/y/runs)" >&2
      exit 1
    fi
    echo '{"workflow_runs":[{"id":111}]}' ;;
  *actions/runs/111/jobs*) echo '{"jobs":[{"name":"ORDER gates"},{"name":"Linux amd64 (aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, telegram)","conclusion":"success"}]}' ;;
  *actions/runs/111*) echo '{"status":"completed","conclusion":"success"}' ;;
  *runs?status=failure*) echo '{"workflow_runs":[]}' ;;
  *) echo '{}' ;;
esac
exit 0
FSTUB
  chmod +x "$SD/gh-api-flaky"
  # sandbox git: bare remote at c1, repo ahead at c2 (FF-able)
  git init -q --bare -b main "$T/remote.git"
  git init -q -b main "$T/repo"
  git -C "$T/repo" config user.email t@t; git -C "$T/repo" config user.name t
  echo one > "$T/repo/f1"; git -C "$T/repo" add f1; git -C "$T/repo" commit -qm one
  echo two > "$T/repo/f2"; git -C "$T/repo" add f2; git -C "$T/repo" commit -qm two
  local SHA2; SHA2="$(git -C "$T/repo" rev-parse HEAD)"
  git -C "$T/repo" push -q "$T/remote.git" HEAD~1:refs/heads/main   # remote main = c1
  export GH_LOG="$T/gh.log"; : > "$GH_LOG"
  # #73: a FOREIGN repo (own history, does NOT contain SHA2) and a plain
  # non-repo dir — the two wrong-directory shapes the ship guard must name.
  git init -q -b main "$T/foreign"
  git -C "$T/foreign" config user.email t@t; git -C "$T/foreign" config user.name t
  echo x > "$T/foreign/g1"; git -C "$T/foreign" add g1; git -C "$T/foreign" commit -qm foreign-one
  mkdir -p "$T/plain"
  # #166 hermetic carrier: the redscan/renice arms resolve deployed features
  # through the REAL oc-features, whose default REPO is $HOME/opencrabs — a
  # LIVE `git fetch` to GitHub per arm (~7 s each here, the #105 stall class on
  # a network hiccup, non-hermetic by construction). The fixture below carries
  # the live yml's features default, and oc-features' env-pinned defaults
  # (OC_CARRIER_REPO) point resolution at it. Production callers pass nothing
  # and keep $HOME/opencrabs; --repo/--ref still override everything.
  #
  # #168 cut 2: the read is REMOTE now, so a local bare remote cannot serve it
  # any more — the fixture's origin is a GITHUB-SHAPED slug and the read itself
  # is served by a `gh` stub through oc-features' OC_CARRIER_GH seam. That is
  # strictly more hermetic than the local fetch it replaces: no network, no
  # git object store to keep in sync, and the same yml bytes.
  local _carrier_src="$T/carrier"
  git init -q -b main "$_carrier_src" || return 1
  git -C "$_carrier_src" config user.email t@t; git -C "$_carrier_src" config user.name t
  mkdir -p "$_carrier_src/.github/workflows"
  cat > "$_carrier_src/.github/workflows/ship-linux.yml" <<'CYML'
name: ship-linux
on:
  workflow_dispatch:
    inputs:
      source_ref:
        description: full 40-char sha
        required: true
      features:
        description: 'Cargo feature set passed to --features (comma-separated)'
        required: false
        default: 'telegram,code-graph,browser,eval'
      fork_version:
        description: fork version
        required: false
        default: 'main'
jobs:
  build:
    runs-on: ubuntu-latest
CYML
  git -C "$_carrier_src" add -A; git -C "$_carrier_src" commit -qm carrier
  git -C "$_carrier_src" remote add origin git@github.com:fixture/carrier.git
  printf '#!/usr/bin/env bash\ncat "%s/.github/workflows/ship-linux.yml"\n' "$_carrier_src" > "$T/bin/gh-carrier"
  chmod +x "$T/bin/gh-carrier"
  export OC_CARRIER_REPO="$_carrier_src" OC_CARRIER_GH="$T/bin/gh-carrier"

  # 1. usage (no verb) -> exit 1. This was the dispatcher's contract; with the
  #    dispatcher gone the rc-1 usage shape is asserted on the tool that carries
  #    it (oc-status), NOT on a router that no longer exists. oc-build answers
  #    rc 2 here by design (a bare `oc-build` is a ship attempt missing --sha),
  #    so naming it would assert the wrong contract.
  "$STATUS_BIN" >/dev/null 2>&1; check_rc "usage-no-mode" $? 1
  # 2. unknown arg -> exit 1
  "$BUILD_BIN" ship --bogus >/dev/null 2>&1; check_rc "unknown-arg" $? 1
  # 3. kill file -> exit 9 even for valid mode
  mkdir -p "$T/kills"; printf x > "$T/kills/oc-deploy.kill"
  OC_DEPLOY_STATE_DIR="$T/kills" "$STATUS_BIN" poll >/dev/null 2>&1; check_rc "kill-file" $? 9
  # 3b. the `contributors` verb is DELETED, not retired (#168 cut 5). The three
  #     legs that used to live here asserted the deprecation NOTICE — a test that
  #     keeps a verb alive to print a message about itself. `oc-attrib
  #     --contributors` is the one shape and has its own legs. The last survivor
  #     of the old arm was this rc-1 leg, which passed only because an unknown
  #     verb is usage — i.e. it asserted the ABSENCE of a verb it named, on a
  #     router. Nothing left to name.
  # 4. ship PLAN mode: no mutation, PLAN lines, shadow entry, carrier-default features
  # 4-no-sha (Duty-6 lens F task 3): ship WITHOUT --sha must refuse rc2 —
  # no implicit CWD-HEAD adoption (wrong-directory ship pushes unintended sha).
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship 2>&1)"; check_rc "ship-no-sha-refused" $? 2
  check_has "ship-no-sha-msg" "$out" "ship requires --sha"
  check_has "ship-no-sha-gate-token" "$out" "OC_DEPLOY_GATE=missing-sha"   # C-A2
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; rc=$?
  check_rc "ship-plan-rc" $rc 0
  local SHIP_PLAN_OUT="$out"   # keep for 4b's plan-complete check (phantom cases clobber $out)
  check_has "ship-plan-lines" "$out" "would: git push"
  check_has "ship-plan-ff" "$out" "FF ok"
  check_has "ship-plan-carrier-features" "$out" "features=telegram"
  # 4a-phantom (n=1878): format-valid sha that does not EXIST -> refuse rc1,
  # before any plan/rebase output (fabricated-sha incident guard).
  local PHANTOM="4c0115ba9aa052f5cfeda01383c0d20be9e2392e"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$PHANTOM" 2>&1)"; check_rc "ship-phantom-sha" $? 1
  check_has "ship-phantom-msg" "$out" "sha not found in this repo"
  grep -q "PLAN: ship" <<<"$out" && { fail=$((fail+1)); echo "SELFTEST FAIL: phantom sha produced plan lines"; } || pass=$((pass+1))
  # 4a-wrong-cwd (#73): a REAL sha absent from the CWD repo is a DIRECTORY
  # mistake, not a phantom — the old message sent the operator hunting a
  # fabricated sha that had existed in the fork checkout all along. Refused rc 2
  # (a gate, not a data verdict) naming both directories. The probe stays
  # CWD-scoped on purpose: the push sends objects out of the CWD repo, so
  # accepting the sha here would ship from a foreign checkout and write
  # refs/oc-deploy/main into it.
  out="$(cd "$T/foreign" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; rc=$?
  check_rc "ship-wrong-cwd-rc" $rc 2
  check_has "ship-wrong-cwd-gate" "$out" "OC_DEPLOY_GATE=wrong-checkout"
  check_has "ship-wrong-cwd-names-cwd" "$out" "$T/foreign"
  check_has "ship-wrong-cwd-names-fork" "$out" "$T/repo"
  case "$out" in *"phantom?"*) fail=$((fail+1)); echo "SELFTEST FAIL: ship-wrong-cwd calls a real sha phantom";; *) pass=$((pass+1));; esac
  grep -q "PLAN: ship" <<<"$out" && { fail=$((fail+1)); echo "SELFTEST FAIL: wrong-cwd produced plan lines"; } || pass=$((pass+1))
  # 4a-wrong-cwd-CONTROL (#73): the SAME sha and the SAME OC_DEPLOY_REPO, run
  # from the repo that actually holds it, must be ADMITTED. Without this control
  # the arm above passes on a tool that refuses every ship from anywhere.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; rc=$?
  check_rc "ship-wrong-cwd-control-rc" $rc 0
  check_has "ship-wrong-cwd-control-plan" "$out" "would: git push"
  # 4a-no-repo (#73): a cwd with no git at all gets its own refusal — "not found
  # in this repo" is a lie when there is no repo.
  out="$(cd "$T/plain" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; rc=$?
  check_rc "ship-no-repo-rc" $rc 2
  check_has "ship-no-repo-gate" "$out" "not inside a git repository"
  # F-1 fusion (v0.4.97): plan-mode ship with --wait refuses (nothing to poll);
  # non-integer --wait dies 1 at validation.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git"     OC_DEPLOY_CARRIER="$SD/tools/carrier"     "$BUILD_BIN" ship --sha "$SHA2" --wait 30 2>&1)"; check_rc "ship-wait-refused" $? 2
  check_has "ship-wait-msg" "$out" "--wait on ship requires --execute"
  # C-A2 (lens C2 A2): rc-2 gate deaths carry machine-readable OC_DEPLOY_GATE
  # tokens — the retry loop branches on the token, not prose (>=10 manual
  # ship->validate->ship cycles in tools.log motivated this).
  check_has "ship-wait-gate-token" "$out" "OC_DEPLOY_GATE=wait-plan-mode"
  # ---- #176: the wait default is EXECUTE-ONLY -------------------------------
  # The regression this leg exists to catch: applying the 2700s default to EVERY
  # ship would make a bare `ship --sha S` (PLAN mode — the way every lane
  # rehearses a landing) die 2 wait-plan-mode on a flag nobody passed. Plan mode
  # must stay silent: rc 0, a plan, no default note, no poll. The refusal above
  # is what makes this leg FAST rather than hanging: a leaked default would die
  # at the gate instead of polling 2700s inside the suite.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; rc=$?
  check_rc "shipwait-plan-bare-rc" $rc 0
  check_has "shipwait-plan-bare-plan" "$out" "would: git push"
  case "$out" in
    *"defaulting to"*|*SHIP-WAIT*) fail=$((fail+1)); echo "SELFTEST FAIL: #176 wait default LEAKED into plan mode (a bare plan ship must never wait): $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)" ;;
    *) pass=$((pass+1)) ;;
  esac
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git"     OC_DEPLOY_CARRIER="$SD/tools/carrier"     "$BUILD_BIN" ship --sha "$SHA2" --notify-session aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa 2>&1)"; check_rc "ship-notify-refused" $? 2
  check_has "ship-notify-msg" "$out" "--notify-session is poll-mode only"
  check_has "ship-notify-gate-token" "$out" "OC_DEPLOY_GATE=notify-poll-only"
  # 4b. carrier read FAIL -> ship aborts (KERNEL D2: no silent fallback set)
  (cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_CARRIER="$SD/tools/carrier-fail" \
    "$BUILD_BIN" ship --sha "$SHA2" >/dev/null 2>&1); check_rc "carrier-fail-aborts" $? 2
  check_has "ship-plan-complete" "$SHIP_PLAN_OUT" "plan complete"
  if [ "$(git -C "$T/remote.git" rev-parse main)" != "$SHA2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: plan mode mutated remote"; fi
  grep -q "ship-plan" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no ship-plan shadow row"; }
  # 4c. FEATURE-DEFAULT (HQ 2026-09-07, incident #125/d5863180): ship without
  # --features adopts deployed.meta.json features when the carrier default
  # disagrees; explicit mismatching --features refuses pre-dispatch rc 2.
  printf '{"prev_sha":"0000000000000000000000000000000000000000","features":"telegram,code-graph"}' > "$SD/deployed.meta.json"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; check_rc "featdef-adopt-rc" $? 0
  check_has "featdef-adopt-line" "$out" "adopting deployed set (FEATURE-DEFAULT)"
  check_has "featdef-adopt-features" "$out" "features=telegram,code-graph"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --features telegram 2>&1)"; check_rc "featdef-mismatch-rc" $? 2
  check_has "featdef-mismatch-msg" "$out" "refusing pre-dispatch"
  grep -q "features-mismatch-refused" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no features-mismatch-refused shadow row"; }
  grep -q "PLAN: ship" <<<"$out" && { fail=$((fail+1)); echo "SELFTEST FAIL: mismatch reached plan lines"; } || pass=$((pass+1))
  # matching explicit set passes the gate (order-insensitive compare)
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --features code-graph,telegram 2>&1)"; check_rc "featdef-match-reorder-rc" $? 0
  # 4d. #108 (2026-11-20, toolsmith): the pre-dispatch gate is DROP-ONLY,
  # mirroring the features-compat gate in swap_execute() that it precedes.
  # A carrier default or an explicit --features that ADDS a feature over the
  # deployed set must proceed; only a DROP is the failure class. The three 4c
  # arms above stay DROP cases (carrier stub 'telegram' vs deployed
  # 'telegram,code-graph') and must keep failing — this block adds the
  # ADDITION direction, which the old symmetric compare refused outright.
  printf '#!/usr/bin/env bash\necho telegram,code-graph,eval\n' > "$SD/tools/carrier-superset"; chmod +x "$SD/tools/carrier-superset"
  # (a) POSITIVE CONTROL: an explicit superset proceeds and reaches the plan
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier-superset" \
    "$BUILD_BIN" ship --sha "$SHA2" --features telegram,code-graph,eval 2>&1)"; check_rc "featadd-explicit-rc" $? 0
  check_has "featadd-explicit-line" "$out" "adding feature(s) eval"
  check_has "featadd-explicit-features" "$out" "features=telegram,code-graph,eval"
  grep -q "features-add-adopted:eval" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no features-add-adopted shadow row"; }
  # (b) an explicit SUBSET still refuses pre-dispatch (the drop direction is not
  # weakened by the addition fix)
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_CARRIER="$SD/tools/carrier-superset" \
    "$BUILD_BIN" ship --sha "$SHA2" --features telegram 2>&1)"; check_rc "featadd-subset-rc" $? 2
  check_has "featadd-subset-msg" "$out" "DROPS deployed feature(s): code-graph"
  # (c) --allow-features-drop is honoured PRE-DISPATCH, not only at the swap gate
  # — a deliberate drop must not be refused one stage before the stage permitting it
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier-superset" \
    "$BUILD_BIN" ship --sha "$SHA2" --features telegram --allow-features-drop 2>&1)"; check_rc "featdrop-allowed-rc" $? 0
  check_has "featdrop-allowed-line" "$out" "dropping deployed feature(s) code-graph deliberately"
  # (d) OMITTED --features adopts the carrier SUPERSET — NOT rewritten back to
  # the deployed set. That rewrite was the defect: it made the carrier default
  # structurally unable to add a feature, so `eval` could never reach the binary.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier-superset" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; check_rc "featadd-default-rc" $? 0
  check_has "featadd-default-features" "$out" "features=telegram,code-graph,eval"
  rm -f "$SD/tools/carrier-superset"   # restore pre-case state for later sections
  rm -f "$SD/deployed.meta.json"   # restore pre-case state for later sections

  # 5a. ship plan non-FF -> exit 2 (plan mode does not auto-rebase)
  git -C "$T/repo" checkout -qb div5a HEAD~1
  echo div > "$T/repo/f3"; git -C "$T/repo" add f3; git -C "$T/repo" commit -qm div
  git -C "$T/repo" push -q -f "$T/remote.git" HEAD:refs/heads/main
  (cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" >/dev/null 2>&1); check_rc "ship-plan-nonff" $? 2

  # 5b. ship execute non-FF with conflict -> exit 5 (rebase-conflict)
  git -C "$T/repo" checkout -qb div5b HEAD~1
  echo "conflict-f2" > "$T/repo/f2"; git -C "$T/repo" add f2; git -C "$T/repo" commit -qm conflict5b
  git -C "$T/repo" push -q -f "$T/remote.git" HEAD:refs/heads/main
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "ship-nonff-conflict-rc" $rc 5
  check_has "ship-nonff-conflict-token" "$out" "OC_DEPLOY_GATE=rebase-conflict"

  # 5c. ship execute non-FF clean -> auto-rebase + audit + push
  git -C "$T/repo" checkout -qb div5c HEAD~1
  echo "clean-side" > "$T/repo/f_clean"; git -C "$T/repo" add f_clean; git -C "$T/repo" commit -qm clean5c
  git -C "$T/repo" push -q -f "$T/remote.git" HEAD:refs/heads/main
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "ship-nonff-autorebase-rc" $rc 0
  check_has "ship-nonff-autorebase-msg" "$out" "auto-rebased"

  # 5d-f. #704: the fork-main tip is read from refs/oc-deploy/main — the DEDICATED
  #   ref this tool's own fetch writes — NEVER from FETCH_HEAD, which is ONE shared
  #   mutable file per repo that ANY concurrent fetch rewrites (oc-gate fetches
  #   the carrier ref — `ci/quick-build-linux` when this was measured 2026-09-29;
  #   `main` since the carrier was retired 2026-12-17, #410 — harvest lanes fetch
  #   upstream). Measured 2026-09-29
  #   08:33Z, chain oc-ship-702-082945: FETCH_HEAD held ci/quick-build-linux, the
  #   tip read was upstream main, and a clean FF was auto-rebased onto the wrong
  #   base (four files the commit never touched conflicted; rc 5 was the GOOD
  #   outcome — a completed replay would have pushed upstream history to fork main).
  git init -q --bare -b main "$T/r704.git"
  git init -q -b main "$T/r704"
  git -C "$T/r704" config user.email t@t; git -C "$T/r704" config user.name t
  echo a > "$T/r704/a"; git -C "$T/r704" add a; git -C "$T/r704" commit -qm a
  echo b > "$T/r704/b"; git -C "$T/r704" add b; git -C "$T/r704" commit -qm b
  echo c > "$T/r704/c"; git -C "$T/r704" add c; git -C "$T/r704" commit -qm c
  TIP_C="$(git -C "$T/r704" rev-parse HEAD)"; TIP_B="$(git -C "$T/r704" rev-parse HEAD~1)"
  git -C "$T/r704" push -q "$T/r704.git" HEAD:refs/heads/main          # remote main = TIP_C
  # a divergent, NON-ancestor tip (criterion b's foreign tip)
  git -C "$T/r704" checkout -q -b diverged "$TIP_B"
  echo d > "$T/r704/d"; git -C "$T/r704" add d; git -C "$T/r704" commit -qm d
  TIP_D="$(git -C "$T/r704" rev-parse HEAD)"
  git -C "$T/r704" checkout -q main
  git -C "$T/r704" fetch -q "$T/r704.git" "+$TIP_D:refs/heads/diverged" 2>/dev/null || true
  # (c) the resolved tip is the dedicated ref, NOT the clobbered FETCH_HEAD
  git -C "$T/r704" update-ref refs/oc-deploy/main "$TIP_C"
  git -C "$T/r704" fetch -q "$T/r704.git" "+$TIP_B:refs/heads/clobber1" 2>/dev/null || true   # FETCH_HEAD = TIP_B
  RESOLVED="$(cd "$T/r704" && resolve_main_tip)"
  [ "$RESOLVED" = "$TIP_C" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #704 resolve_main_tip read FETCH_HEAD ($RESOLVED), not refs/oc-deploy/main ($TIP_C)"; }
  # positive control: the fixture really did clobber FETCH_HEAD (else the leg is vacuous)
  [ "$(git -C "$T/r704" rev-parse FETCH_HEAD)" = "$TIP_B" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #704 fixture did not clobber FETCH_HEAD"; }
  # fallback: with the dedicated ref absent, FETCH_HEAD is still used
  git -C "$T/r704" update-ref -d refs/oc-deploy/main
  [ "$(cd "$T/r704" && resolve_main_tip)" = "$TIP_B" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #704 resolve_main_tip did not fall back to FETCH_HEAD"; }
  # containment predicate — the REMOTE's own declaration is the authority
  ( cd "$T/r704" && tip_is_fork_main "$TIP_C" "$T/r704.git" ) && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #704 tip_is_fork_main rejected the remote's own main"; }
  ( cd "$T/r704" && tip_is_fork_main "$TIP_D" "$T/r704.git" ) && { fail=$((fail+1)); echo "SELFTEST FAIL: #704 tip_is_fork_main accepted a foreign tip"; } || pass=$((pass+1))
  # (a) with FETCH_HEAD clobbered by a foreign fetch, a clean-FF ship reports FF ok
  #     and does NOT rebase. The fetch is FROZEN (OC_DEPLOY_FETCH stub) to reproduce
  #     the post-fetch/pre-read race deterministically: a live fetch would rewrite
  #     FETCH_HEAD and the window cannot be won on purpose from a test.
  git -C "$T/r704" update-ref refs/oc-deploy/main "$TIP_C"
  git -C "$T/r704" fetch -q "$T/r704.git" "+$TIP_B:refs/heads/clobber2" 2>/dev/null || true   # FETCH_HEAD = TIP_B
  out="$(cd "$T/r704" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/r704.git" \
    OC_DEPLOY_FETCH=/bin/true OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$TIP_C" 2>&1)"; rc=$?
  check_rc "704-ffok-under-clobber-rc" $rc 0
  check_has "704-tip-from-ref" "$out" "fork main tip = $TIP_C"
  check_has "704-ffok-under-clobber-msg" "$out" "FF ok"
  grep -q "auto-rebase" <<<"$out" && { fail=$((fail+1)); echo "SELFTEST FAIL: #704 rebased under a clobbered FETCH_HEAD"; } || pass=$((pass+1))
  # (b) refs/oc-deploy/main AND FETCH_HEAD both at a NON-ancestor -> resolution-class
  #     refusal BEFORE git rebase (without the containment leg this reached
  #     rebase-needed, i.e. the tool would have started a rebase onto a foreign tip)
  git -C "$T/r704" update-ref refs/oc-deploy/main "$TIP_D"
  out="$(cd "$T/r704" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/r704.git" \
    OC_DEPLOY_FETCH=/bin/true OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$TIP_C" 2>&1)"; rc=$?
  check_rc "704-foreign-tip-refused-rc" $rc 2
  check_has "704-foreign-tip-gate-token" "$out" "OC_DEPLOY_GATE=tip-not-fork-main"
  grep -q "auto-rebase\|rebase-needed" <<<"$out" && { fail=$((fail+1)); echo "SELFTEST FAIL: #704 reached the rebase path with a foreign tip"; } || pass=$((pass+1))

  # ---- #363: A PUSH FAILURE IS READ, NOT ASSUMED -------------------------
  # The push used to run with `2>/dev/null` and its retry branch printed "push
  # failed (concurrent update)" for EVERY failure, then performed fetch +
  # auto-rebase — the right remedy for exactly ONE class (non-fast-forward) and
  # the wrong one for auth, hook, protected-ref and transport refusals. These
  # legs pin BOTH arms, because a leg that is green under either classifier
  # pins nothing:
  #   5e  the classifier itself, against REAL git stderr text (both directions
  #       plus the unreadable case);
  #   5f  a refusal whose stderr does NOT say non-fast-forward must DIE naming
  #       git's own line, must not retry, and must not say "concurrent update";
  #   5g  a genuine non-fast-forward must still take the retry and land.
  # 5e. CLASSIFIER UNIT LEGS — pure functions, real wording.
  _pe="$T/p363-err-nonff"
  printf '%s\n' "To ../r.git" \
    " ! [rejected]        HEAD -> main (non-fast-forward)" \
    "error: failed to push some refs to '../r.git'" \
    "hint: Updates were rejected because the tip of your current branch is behind" > "$_pe"
  push_refusal_is_nonff "$_pe" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 a REAL non-fast-forward stderr was not classified as non-FF — the retry arm is unreachable"; }
  [ "$(push_refusal_line "$_pe")" = " ! [rejected]        HEAD -> main (non-fast-forward)" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 the quoted cause is '$(push_refusal_line "$_pe")', not git's rejection line"; }
  # the second spelling git uses when a ref was updated by someone else
  _pe2="$T/p363-err-fetchfirst"
  printf '%s\n' "To ../r.git" " ! [rejected]        main -> main (fetch first)" \
    "error: failed to push some refs to '../r.git'" > "$_pe2"
  push_refusal_is_nonff "$_pe2" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 git's '(fetch first)' wording was not classified as non-FF"; }
  # a hook/auth refusal: git's own text, NO non-fast-forward wording anywhere
  _pe3="$T/p363-err-hook"
  printf '%s\n' "remote: Permission to fixture/repo.git denied to lane        " \
    "To ../r.git" " ! [remote rejected] HEAD -> main (pre-receive hook declined)" \
    "error: failed to push some refs to '../r.git'" > "$_pe3"
  push_refusal_is_nonff "$_pe3" && { fail=$((fail+1)); echo "SELFTEST FAIL: #363 a hook/auth refusal was classified as non-FF — it would fetch+rebase for a credential problem"; } || pass=$((pass+1))
  [ "$(push_refusal_line "$_pe3")" = "remote: Permission to fixture/repo.git denied to lane        " ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 the quoted cause is '$(push_refusal_line "$_pe3")', not the remote's own refusal line (a 'To <remote>' header is not a cause)"; }
  # UNREADABLE is not a verdict: an EMPTY capture must not read as non-FF
  # (otherwise a push that failed for a reason git never printed would be
  # silently retried and re-rebased, the same defect one layer down).
  _pe4="$T/p363-err-empty"; : > "$_pe4"
  push_refusal_is_nonff "$_pe4" && { fail=$((fail+1)); echo "SELFTEST FAIL: #363 an EMPTY stderr read as non-fast-forward"; } || pass=$((pass+1))
  [ "$(push_refusal_line "$_pe4")" = "(git push wrote no diagnostic line)" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 an empty capture was quoted as '$(push_refusal_line "$_pe4")' instead of saying it was empty"; }

  # 5f. REFUSAL ARM: the remote's pre-receive hook declines the push (the
  #     shape of a credential / protected-branch refusal). rc 5, the token,
  #     git's OWN line in the message, no retry, no rebase, and the remote tip
  #     untouched.
  git init -q --bare -b main "$T/p363deny.git"
  git init -q -b main "$T/p363deny"
  git -C "$T/p363deny" config user.email t@t; git -C "$T/p363deny" config user.name t
  echo base > "$T/p363deny/f1"; git -C "$T/p363deny" add f1; git -C "$T/p363deny" commit -q -m c1
  git -C "$T/p363deny" push -q "$T/p363deny.git" HEAD:refs/heads/main   # main = c1 (no hook yet)
  _DENY_C1="$(git -C "$T/p363deny" rev-parse HEAD)"
  echo lane > "$T/p363deny/f2"; git -C "$T/p363deny" add f2; git -C "$T/p363deny" commit -q -m c2
  _DENY_SHA="$(git -C "$T/p363deny" rev-parse HEAD)"
  printf '#!/usr/bin/env bash\necho "Permission to fixture/p363deny.git denied to lane" >&2\nexit 1\n' \
    > "$T/p363deny.git/hooks/pre-receive"; chmod +x "$T/p363deny.git/hooks/pre-receive"
  out="$(cd "$T/p363deny" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/p363deny.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$_DENY_SHA" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "363-refusal-rc" $rc 5
  check_has "363-refusal-gate-token" "$out" "OC_DEPLOY_GATE=push-refused"
  check_has "363-refusal-names-git-line" "$out" "Permission to fixture/p363deny.git denied to lane"
  check_has "363-refusal-says-not-a-race" "$out" "NOT a race on fork main"
  check_lacks "363-refusal-no-false-cause" "$out" "concurrent update"
  check_lacks "363-refusal-no-retry" "$out" "auto-rebase"
  [ "$(git -C "$T/p363deny.git" rev-parse main)" = "$_DENY_C1" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 a REFUSED push still moved fork main"; }
  grep -q "push-refused" "$SD/oc-deploy-shadow.log" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 the refusal was not journaled as push-refused"; }

  # 5g. NON-FF ARM: the first push is genuinely rejected as non-fast-forward,
  #     so the tool must fetch, auto-rebase and land. The window (main moves
  #     AFTER the tool's own FF check, BEFORE its push lands) cannot be won
  #     deterministically from a test — a pre-push hook that moves the ref
  #     mid-flight makes git report `cannot lock ref ... is at X but expected Y`
  #     (a CAS conflict), not a non-fast-forward — so this leg uses the SAME
  #     instrument section 5d already established: a stub in place of the real
  #     operation, replaying the exact stderr bytes real git emits (captured
  #     from `git push` against a divergent tip, see the fixture file below).
  #     What the leg proves is the CONTRACT: stderr says non-fast-forward => the
  #     retry runs and the ship lands.
  git init -q --bare -b main "$T/p363ff.git"
  git init -q -b main "$T/p363ff"
  git -C "$T/p363ff" config user.email t@t; git -C "$T/p363ff" config user.name t
  echo base > "$T/p363ff/f1"; git -C "$T/p363ff" add f1; git -C "$T/p363ff" commit -q -m c1
  git -C "$T/p363ff" push -q "$T/p363ff.git" HEAD:refs/heads/main
  echo lane > "$T/p363ff/f2"; git -C "$T/p363ff" add f2; git -C "$T/p363ff" commit -q -m c2
  _FF_SHA="$(git -C "$T/p363ff" rev-parse HEAD)"
  git -C "$T/p363ff" checkout -q -b racer HEAD~1
  echo racer > "$T/p363ff/f_racer"; git -C "$T/p363ff" add f_racer; git -C "$T/p363ff" commit -q -m racer
  _RACER="$(git -C "$T/p363ff" rev-parse HEAD)"
  git -C "$T/p363ff" push -q "$T/p363ff.git" "$_RACER:refs/heads/racer"   # the object must exist remotely
  git -C "$T/p363ff" checkout -q main
  # git's own wording for a divergent-tip push, byte-for-byte:
  printf '%s\n' "To $T/p363ff.git" \
    " ! [rejected]        $_FF_SHA -> main (non-fast-forward)" \
    "error: failed to push some refs to '$T/p363ff.git'" \
    "hint: Updates were rejected because the tip of your current branch is behind" \
    "hint: its remote counterpart. If you want to integrate the remote changes," \
    "hint: use 'git pull' before pushing again." \
    "hint: See the 'Note about fast-forwards' in 'git push --help' for details." \
    > "$T/p363ff-nonff.txt"
  mkdir -p "$T/bin363"
  # QUOTED heredoc: the stub must expand NOTHING at write time — every value it
  # needs arrives in its own environment, so a `$` that belongs to the stub
  # cannot be eaten by the suite and leave a silently empty script (the first
  # cut of this leg did exactly that and the leg failed for a fixture reason).
  cat > "$T/bin363/git" <<'P363GIT'
#!/usr/bin/env bash
# FIRST `push` only: move fork main to the divergent racer tip (the concurrent
# update the tool could not have seen) and report it the way real git does.
# Every other invocation — and every later push — is the real git.
case " $* " in
  *" push "*)
    if [ ! -f "$P363_T/p363ff.fired" ]; then
      : > "$P363_T/p363ff.fired"
      "$P363_REAL_GIT" --git-dir="$P363_T/p363ff.git" update-ref refs/heads/main "$P363_RACER"
      cat "$P363_T/p363ff-nonff.txt" >&2
      exit 1
    fi ;;
esac
exec "$P363_REAL_GIT" "$@"
P363GIT
  chmod +x "$T/bin363/git"
  _REAL_GIT="$(command -v git)"
  out="$(cd "$T/p363ff" && P363_T="$T" P363_RACER="$_RACER" P363_REAL_GIT="$_REAL_GIT" \
    PATH="$T/bin363:$PATH" \
    OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/p363ff.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$_FF_SHA" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "363-nonff-retries-rc" $rc 0
  check_has "363-nonff-says-nonff" "$out" "NON-FAST-FORWARD"
  check_has "363-nonff-rebased" "$out" "auto-rebased"
  check_has "363-nonff-quotes-git" "$out" "[rejected]"
  check_lacks "363-nonff-no-false-cause" "$out" "concurrent update"
  # positive control: the fixture really DID reject the first push (else this
  # leg measured a plain fast-forward and asserts nothing).
  [ -f "$T/p363ff.fired" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 the non-FF fixture never rejected a push"; }
  # and the landing is real: fork main moved off the racer tip and carries the
  # shipped file — the rebase moved the commit, it did not replace the tree.
  [ "$(git -C "$T/p363ff.git" rev-parse main)" != "$_RACER" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 fork main is still the racer tip — nothing landed"; }
  git -C "$T/p363ff.git" cat-file -e "$(git -C "$T/p363ff.git" rev-parse main):f2" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #363 the landed tip lost the shipped file f2"; }

  # 6. ship execute end-to-end: restore FF remote, fake gh + stub validate
  git -C "$T/repo" checkout -q -B main "$SHA2"
  git -C "$T/repo" push -q -f "$T/remote.git" HEAD~1:refs/heads/main   # back to c1
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "ship-exec-rc" $rc 0
  check_has "ship-exec-gates" "$out" "4/4 PASS"
  check_has "ship-exec-dispatch" "$out" "dispatched carrier run"
  if [ "$(git -C "$T/remote.git" rev-parse main)" = "$SHA2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: main not pushed"; fi
  grep -q "workflow run" "$GH_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: gh dispatch not called"; }
  grep -q "dispatched" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no dispatched shadow row"; }
  # 6j-6l. #219 — a GREEN build is NOT a deployed box, and the gap must be on
  #     the record. Leg 6 above IS the measured failure shape: an --execute ship
  #     with --wait 0 dispatched, the box kept its old binary, and the only
  #     thing any caller saw was exit 0. Before #219 the tool said "swap chain
  #     ready"; it now writes $STATE_DIR/swap-pending.json and says NOT
  #     DEPLOYED on stderr.
  #
  #     The assertions read the FILE, not the wording: a receipt nobody can
  #     parse is not a receipt, and the reason token is what tells the next ship
  #     WHY the box is behind.
  check_has "ship-ff-not-deployed-on-stderr" "$out" "NOT DEPLOYED"
  if [ -f "$SD/swap-pending.json" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: #219 fire-and-forget ship wrote no swap-pending.json"; fi
  _sp_why="$(jq -r '.reason // ""' "$SD/swap-pending.json" 2>/dev/null || true)"
  [ "$_sp_why" = "fire-and-forget" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #219 swap-pending reason='$_sp_why' want 'fire-and-forget'"; }
  _sp_sha="$(jq -r '.sha // ""' "$SD/swap-pending.json" 2>/dev/null || true)"
  [ "$_sp_sha" = "$SHA2" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #219 swap-pending names '$_sp_sha' not the shipped $SHA2"; }
  # 6k. the NEXT ship REPORTS it. A receipt nobody reads is the same silent gap
  #     it was written to end, so this leg re-runs a PLAN ship (cheap, no
  #     dispatch) and asserts the pending sha is named on stderr.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; rc=$?
  check_rc "ship-pending-report-plan-rc" $rc 0
  check_has "ship-pending-report-names-sha" "$out" "swap-pending: sha=$SHA2"
  check_has "ship-pending-report-names-reason" "$out" "reason=fire-and-forget"
  [ -f "$SD/swap-pending.json" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #219 the report DELETED the receipt it reported"; }
  # 6l. the ONLY thing that clears it silently is the box actually running that
  #     sha — i.e. deployed.sha naming it. Then the receipt is stale bookkeeping
  #     and must be dropped, with the resolution stated rather than assumed.
  printf '%s\n' "$SHA2" > "$SD/deployed.sha"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" 2>&1)"; rc=$?
  check_has "ship-pending-resolved-stated" "$out" "swap-pending RESOLVED"
  [ -f "$SD/swap-pending.json" ] && { fail=$((fail+1)); echo "SELFTEST FAIL: #219 receipt survived a resolved swap"; } || pass=$((pass+1))
  rm -f "$SD/deployed.sha"

  # ---------------------------------------------------------------------
  # 6m-6r. factory #290 / task 15 — ADOPT THE PUSH-TRIGGERED CARRIER RUN.
  #
  # The carrier workflow now also carries `on: push: branches: [main]`, so the
  # landing itself starts the build. oc-build must therefore ASK before it
  # dispatches, and adopt a completed-success run of THAT workflow on EXACTLY
  # that sha. Every leg here asserts on the fake gh's ARGV LOG, not only on the
  # tool's stdout: an output-only assertion is satisfied by a build that prints
  # "adopted" and dispatches anyway — precisely the duplicate run this task
  # exists to prevent.
  #
  # The arms are a SET: one leg per refusal reason, the fail-closed arm, and a
  # positive control that the probe was actually ISSUED. Without the control,
  # every "no workflow run" assertion below would pass on a tree where the probe
  # had been deleted and the dispatch line simply moved.
  #
  # The env is written INLINE on each invocation (the suite's own style) rather
  # than as `VAR=... helper_function`: bash does not restore a prefix assignment
  # after a FUNCTION call in non-POSIX mode, so a knob set for one leg would leak
  # into every leg after it — the same class of fixture bleed the API-counter
  # file above is per-leg for.
  local _OTHER_SHA
  _OTHER_SHA="$(git -C "$T/repo" rev-parse HEAD~1)"

  # 6m. ADOPT: a completed-success push run of the CARRIER on EXACTLY this sha.
  #     The stub answers the sha IT WAS ASKED ABOUT (never a hard-coded one), so
  #     a matching row proves the tool asked with $SHA2.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777001 \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "290-adopt-rc" "$rc" 0
  check_has "290-adopt-line" "$out" "ADOPTED push-triggered carrier run 777001"
  check_has "290-adopt-line-names-sha" "$out" "for $SHA2"
  check_has "290-adopt-line-says-no-dispatch" "$out" "no gh workflow run issued"
  grep -q "adopted-push-run:777001" "$SD/oc-deploy-shadow.log" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 the adoption was not journaled (no adopted-push-run:777001 row)"; }
  # POSITIVE CONTROL on the seam itself: the probe must have BEEN ISSUED, with
  # the shipped sha. A tree that never queries cannot adopt, and every
  # "no workflow run" assertion below would then pass for the wrong reason.
  grep -q "runs?head_sha=$SHA2" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 the exact-sha push-run probe was NEVER issued: $(tr '\n' ' ' < "$GH_LOG")"; }
  # THE POINT OF THE TASK: no dispatch when the run already exists.
  if grep -q "workflow run" "$GH_LOG"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 290 ADOPTED a run and STILL dispatched (duplicate build): $(grep 'workflow run' "$GH_LOG")"
  else pass=$((pass+1)); fi

  # 6n. DISPATCH WHEN ABSENT (the negative control): the same ship with NO rows
  #     returned must dispatch exactly as before. Without this leg an "always
  #     adopt" build would satisfy 6m and cut no build at all.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "290-dispatch-absent-rc" "$rc" 0
  check_has "290-dispatch-absent-line" "$out" "dispatched carrier run"
  grep -q "workflow run" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 with no push run the tool did NOT dispatch: $(tr '\n' ' ' < "$GH_LOG")"; }
  case "$out" in
    *ADOPTED*) fail=$((fail+1)); echo "SELFTEST FAIL: 290 adopted a run when the query returned none" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 6o. REFUSE A DIFFERENT WORKFLOW: a completed-success run on EXACTLY this sha,
  #     but of pr-checks. A green GATE is not a green BUILD; adopting it would
  #     bind the ship to a binary nobody produced.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777002 OC_TEST_PUSH_PATH=.github/workflows/gate.yml \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "290-refuse-wrong-workflow-rc" "$rc" 0
  case "$out" in
    *ADOPTED*) fail=$((fail+1)); echo "SELFTEST FAIL: 290 adopted a run of a DIFFERENT workflow (pr-checks) as this build" ;;
    *) pass=$((pass+1)) ;;
  esac
  grep -q "workflow run" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 a foreign workflow's run suppressed the dispatch: $(tr '\n' ' ' < "$GH_LOG")"; }

  # 6p. REFUSE A DIFFERENT SHA: the carrier's completed-success run names a
  #     NEIGHBOURING commit. head_sha is compared as a FULL 40-hex string, so a
  #     prefix/loose match would adopt a build of the wrong tree.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777003 OC_TEST_PUSH_SHA="$_OTHER_SHA" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "290-refuse-wrong-sha-rc" "$rc" 0
  case "$out" in
    *ADOPTED*) fail=$((fail+1)); echo "SELFTEST FAIL: 290 adopted a carrier run for a DIFFERENT sha ($_OTHER_SHA, shipped $SHA2)" ;;
    *) pass=$((pass+1)) ;;
  esac
  grep -q "workflow run" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 a wrong-sha run suppressed the dispatch"; }

  # 6q. FAIL-CLOSED: the API read FAILS. That is "could not verify", never "no
  #     run exists" — the ship must still dispatch (as before) AND say on stderr
  #     that it could not check. Silence here is how a duplicate build becomes
  #     invisible; adopting here would bind to an unmeasured run.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_API_FAIL=1 \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "290-unreadable-api-rc" "$rc" 0
  check_has "290-unreadable-api-dispatch" "$out" "dispatched carrier run"
  check_has "290-unreadable-api-notice" "$out" "could not check for an existing push-triggered carrier run"
  check_has "290-unreadable-api-notice-token" "$out" "NOT 'no run exists'"
  grep -q "workflow run" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 an unreadable probe BLOCKED the dispatch (fail-closed means dispatch, not refuse)"; }
  # and a NON-ROW answer is the same class: read OK, answer unparseable.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_GARBAGE=1 \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "290-garbage-api-rc" "$rc" 0
  grep -q "workflow run" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 a non-row probe answer BLOCKED the dispatch"; }

  # 6r. DRY-RUN: the rehearsal must REPORT the adoption and issue NO dispatch.
  #     This is the leg the acceptance criterion names — a plan that printed the
  #     dispatch line would tell a lane a run is about to be created when none
  #     will be.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777004 \
    "$BUILD_BIN" ship --sha "$SHA2" --dry-run 2>&1)"; rc=$?
  check_rc "290-dryrun-rc" "$rc" 0
  check_has "290-dryrun-adopt-line" "$out" "would: adopt existing push-triggered carrier run 777004 for $SHA2"
  check_has "290-dryrun-adopt-line-no-dispatch" "$out" "no gh workflow run issued"
  case "$out" in
    *"would: $SD/gh workflow run"*) fail=$((fail+1)); echo "SELFTEST FAIL: 290 dry-run printed the DISPATCH line while an adoptable run existed" ;;
    *) pass=$((pass+1)) ;;
  esac
  if grep -q "workflow run" "$GH_LOG"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 290 dry-run ISSUED a dispatch (a plan must execute nothing)"
  else pass=$((pass+1)); fi
  # CONTROL: with NO adoptable run the dry-run must still print the dispatch
  # line, so the arm above cannot pass on a plan that stopped planning.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --dry-run 2>&1)"; rc=$?
  check_rc "290-dryrun-no-run-rc" "$rc" 0
  check_has "290-dryrun-no-run-dispatch-line" "$out" "would: $SD/gh workflow run"
  case "$out" in
    *"would: adopt existing"*) fail=$((fail+1)); echo "SELFTEST FAIL: 290 dry-run claimed an adoption when no run existed" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 6s-6t. #1167 — THE IN-FLIGHT ADOPTION HOLE. The probe used to filter to
  #     completed-success, so a push build still QUEUED/IN_PROGRESS read as "no
  #     run exists" and the dispatch arm cut a SECOND run of the same tree.
  #     Now the probe reports an in-flight run (rc 3, id in ADOPT_RID) and the
  #     caller WAITS on it. Both legs assert on $GH_LOG, not only on stdout —
  #     the duplicate-build the tool must NOT cut is a `workflow run` call.
  #
  # 6s. WAIT, then GREEN: the in-flight run 777001 concludes success inside the
  #     --wait window (stub flips after OC_TEST_PUSH_FLIP reads). The ship must
  #     print the WAITING line, issue NO dispatch, and exit green having
  #     observed the flip — a static in_progress stub would just hang to the
  #     timeout, so the flip is what makes "waited" an observation.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_PUSH_ROWS=777001 OC_TEST_PUSH_STATUS=in_progress \
    OC_TEST_PUSH_FLIP=2 OC_TEST_PUSH_COUNTER="$T/pushflip1" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 10 2>&1)"; rc=$?
  check_rc "290-inflight-wait-green-rc" "$rc" 0
  check_has "290-inflight-wait-line" "$out" "WAITING on in-flight push-triggered carrier run 777001"
  check_has "290-inflight-wait-green" "$out" "SHIP-WAIT: run 777001 GREEN"
  if grep -q "workflow run" "$GH_LOG"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 290 waited on an in-flight run and STILL dispatched (duplicate build): $(grep 'workflow run' "$GH_LOG")"
  else pass=$((pass+1)); fi
  grep -q "inflight-push-run:777001" "$SD/oc-deploy-shadow.log" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290 the in-flight adoption was not journaled (no inflight-push-run:777001 row)"; }
  # The probe itself must have been issued with the shipped sha (the seam's
  # positive control, same as 6m's).
  grep -q "runs?head_sha=$SHA2" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290-inflight the exact-sha probe was NEVER issued"; }
  # 6t. NEUTER CONTROL: with the rc-3 arm removed, the same fixture must
  #     DISPATCH (the hole's original behaviour) — proving 6s tests the new arm
  #     and not some accident of the fixture. Built as a sed-neutered copy in
  #     the same style as the 295 neuter control in ship-selftest.sh.
  #
  #     THE COPY MUST LIVE IN THE REAL TOOLS TREE. A copy under $T resolves its
  #     own root by walking UP from itself (lib/oc-root.sh), finds nothing, and
  #     falls back to dirname($0) — where tools/lib/oc-deploy-lib.sh is absent,
  #     so it dies 2 BEFORE any ship arm runs. The control then asserted "did
  #     not dispatch" against a binary that never started, which is exactly the
  #     vacuous control this leg exists to prevent (measured 2026-12-02: rc 2
  #     "broken LOCAL TOOL TREE", zero `workflow run` calls).
  #     Dot-prefixed and $$-suffixed so it is hidden from the placement sweep
  #     and cannot collide with a concurrent battery; removed in this leg.
  _neuter="$OC_TOOLS_DIR/ship/.oc-build-neuter-$$"
  sed 's/elif \[ "\$ADOPT_RC" -eq 3 \] && \[ -n "\$ADOPT_RID" \]; then/elif false; then/' \
    "$BUILD_BIN" > "$_neuter" 2>/dev/null || true
  chmod +x "$_neuter"
  if cmp -s "$BUILD_BIN" "$_neuter"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 290-inflight the sed matched NOTHING (the neuter control is vacuous)"
  else
    : > "$GH_LOG"
    out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
      OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
      OC_TEST_PUSH_ROWS=777001 OC_TEST_PUSH_STATUS=in_progress \
      "$_neuter" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
    case "$out" in
      *WAITING*) fail=$((fail+1)); echo "SELFTEST FAIL: 290-inflight NEUTERED copy still waited (6s is vacuous)" ;;
      *) pass=$((pass+1)) ;;
    esac
    grep -q "workflow run" "$GH_LOG" \
      && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 290-inflight the NEUTERED copy did not dispatch (the control's expected old behaviour)"; }
  fi
  rm -f "$_neuter"

  # 6u. #1167 row 2: a push run that already TERMINATED unsuccessful is a
  #     broken landing, not an absence — the execute arm REFUSES (rc 6,
  #     CARRIER-RED) and issues NO dispatch. Before this it dispatched "a
  #     fresh attempt", rebuilding a tree the carrier had already rejected.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777005 OC_TEST_PUSH_STATUS=completed OC_TEST_PUSH_CONCL=failure \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "290-red-refuse-rc" "$rc" 6
  check_has "290-red-refuse-token" "$out" "CARRIER-RED"
  check_has "290-red-refuse-names-sha" "$out" "$SHA2"
  grep -q "workflow run" "$GH_LOG" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: 290-red a TERMINAL-FAILURE push run was refused AND STILL dispatched (duplicate build of a rejected tree): $(grep 'workflow run' "$GH_LOG")"; } \
    || pass=$((pass+1))

  # 6v. DRY-RUN of the same refusal: the rehearsal must REPORT the refusal and
  #     print NO dispatch line — a plan that says "fresh attempt" would tell
  #     the lane the opposite of what --execute does.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777005 OC_TEST_PUSH_STATUS=completed OC_TEST_PUSH_CONCL=failure \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --dry-run 2>&1)"; rc=$?
  check_rc "290-red-dryrun-rc" "$rc" 0
  check_has "290-red-dryrun-refuse" "$out" "would: REFUSE — the push-triggered carrier run for $SHA2 already concluded failure"
  case "$out" in
    *"would: $SD/gh workflow run"*) fail=$((fail+1)); echo "SELFTEST FAIL: 290-red dry-run printed the DISPATCH line for a tree the carrier already rejected" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 6v-344a..e. factory #344 — `cancelled` IS NOT A REJECTION.
  #     A push run cancelled by the concurrency group means a LATER push
  #     superseded it: the tree is fine and a build of a descendant is already
  #     running. The old code called that CARRIER-RED with the remedy "fix,
  #     push, re-run", sending a lane to repair a tree that already landed.
  #     The classifier asks the run listing whether a descendant push run
  #     exists; only its answer separates SUPERSEDED from CANCELLED-UNKNOWN.
  _desc344="$(git -C "$T/repo" commit-tree "$SHA2^{tree}" -p "$SHA2" -m "fixture: descendant of the shipped sha (the push that superseded it)")"

  # 6v-344a. cancelled + a DESCENDANT push run => CARRIER-SUPERSEDED, no dispatch.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777006 OC_TEST_PUSH_STATUS=completed OC_TEST_PUSH_CONCL=cancelled \
    OC_TEST_SUP_ROWS=777007 OC_TEST_SUP_SHA="$_desc344" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "344-superseded-rc" "$rc" 6
  check_has "344-superseded-token" "$out" "CARRIER-SUPERSEDED"
  check_has "344-superseded-names-superseder" "$out" "run 777007"
  case "$out" in
    *CARRIER-RED*) fail=$((fail+1)); echo "SELFTEST FAIL: 344-superseded a CANCELLED-and-superseded carrier was still reported CARRIER-RED (#344)" ;;
    *) pass=$((pass+1)) ;;
  esac
  grep -q "workflow run" "$GH_LOG" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: 344-superseded a superseded tree STILL dispatched a duplicate build: $(grep 'workflow run' "$GH_LOG")"; } \
    || pass=$((pass+1))

  # 6v-344b. cancelled with NO descendant push run => CANCELLED-UNKNOWN: the
  #     canceller is not established, so the message must not claim a supersede.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777006 OC_TEST_PUSH_STATUS=completed OC_TEST_PUSH_CONCL=cancelled \
    OC_TEST_SUP_ROWS=777008 OC_TEST_SUP_SHA="$SHA2" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "344-unknown-rc" "$rc" 6
  check_has "344-unknown-token" "$out" "CARRIER-CANCELLED-UNKNOWN"
  case "$out" in
    *CARRIER-SUPERSEDED*) fail=$((fail+1)); echo "SELFTEST FAIL: 344-unknown claimed a SUPERSEDE from a run on the SAME sha (not a newer tree)" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 6v-344c. THE DISPATCH-EVENT CONTROL. A run of the same workflow on a
  #     descendant, but triggered by workflow_dispatch, CANNOT be a superseder:
  #     dispatch runs get their own concurrency group and never cancel a peer.
  #     Only the push scoping makes this arm answer CANCELLED-UNKNOWN.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777006 OC_TEST_PUSH_STATUS=completed OC_TEST_PUSH_CONCL=cancelled \
    OC_TEST_SUP_ROWS=777009 OC_TEST_SUP_SHA="$_desc344" OC_TEST_SUP_EVENT=workflow_dispatch \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "344-dispatch-event-rc" "$rc" 6
  check_has "344-dispatch-event-token" "$out" "CARRIER-CANCELLED-UNKNOWN"

  # 6v-344d. THE OTHER DIRECTION: a `failure` conclusion with a descendant run
  #     present must STILL be CARRIER-RED. This is what keeps the classifier
  #     from becoming a blanket "carrier said no, but never mind".
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777005 OC_TEST_PUSH_STATUS=completed OC_TEST_PUSH_CONCL=failure \
    OC_TEST_SUP_ROWS=777007 OC_TEST_SUP_SHA="$_desc344" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "344-failure-stays-red-rc" "$rc" 6
  check_has "344-failure-stays-red-token" "$out" "CARRIER-RED"
  case "$out" in
    *CARRIER-SUPERSEDED*|*CARRIER-CANCELLED-UNKNOWN*)
      fail=$((fail+1)); echo "SELFTEST FAIL: 344-failure a FAILED carrier run was excused as cancelled/superseded" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 6v-344e. THE REHEARSAL must describe the SAME death the execute arm takes:
  #     SUPERSEDED wording, and NO dispatch line.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PUSH_ROWS=777006 OC_TEST_PUSH_STATUS=completed OC_TEST_PUSH_CONCL=cancelled \
    OC_TEST_SUP_ROWS=777007 OC_TEST_SUP_SHA="$_desc344" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --dry-run 2>&1)"; rc=$?
  check_rc "344-plan-rc" "$rc" 0
  check_has "344-plan-superseded" "$out" "would: SUPERSEDED"
  case "$out" in
    *"would: REFUSE"*) fail=$((fail+1)); echo "SELFTEST FAIL: 344-plan the rehearsal said REFUSE for a CANCELLED run the execute arm calls SUPERSEDED" ;;
    *"would: $SD/gh workflow run"*) fail=$((fail+1)); echo "SELFTEST FAIL: 344-plan the rehearsal printed the DISPATCH line for a superseded tree" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 6w-6x. factory #312 — A COMPLETED-SUCCESS ADOPTION IS POLLED BY ID, NEVER
  #     RE-DERIVED. The rc-0 (completed-success) arm set RID but left
  #     ADOPT_WAIT_RID empty, and the poll loop opens with
  #     `RID="${ADOPT_WAIT_RID:-}"` — so the id the probe had just VERIFIED was
  #     overwritten with "" and the code fell through to the descendant-tolerant
  #     candidate scan, which prefers the tip's NEWER run. `oc-ship --from-main
  #     <non-tip sha>` then died REF-MISMATCH rc 4 on a build of a DIFFERENT
  #     commit, deterministically, for every intermediate ship.
  #
  #     The fixture TEMPTS the scan rather than merely permitting it: the push
  #     probe answers a completed-success run (777001) AND the workflow listing
  #     answers a DIFFERENT, NEWER run (777031) whose head_sha is a real
  #     DESCENDANT of $SHA2 — exactly the candidate the scan would prefer. With
  #     the fix the scan never runs and the GREEN names 777001; under 6x's
  #     neuter control the same fixture names 777031. The gap between those two
  #     observations is the whole leg.
  #
  #     The descendant is a real object in $T/repo, cut with `commit-tree` — an
  #     unreferenced commit parented on $SHA2. A plain `git commit` would MOVE
  #     $T/repo's HEAD, which IS $SHA2, and hand every later leg a different
  #     tip; commit-tree leaves HEAD and the index untouched and still satisfies
  #     `merge-base --is-ancestor $SHA2 <desc>`, the scan's own admission test.
  #     OC_DEPLOY_REPO is pointed at $T/repo for the same reason: the scan runs
  #     that ancestry check in THIS repo, and left to its $HOME/opencrabs default
  #     no candidate could ever be admitted — 6x would then redden on a TIMEOUT
  #     instead of on the descendant winning, a fixture fault wearing the
  #     defect's clothes.
  local _desc312
  _desc312="$(git -C "$T/repo" commit-tree "$SHA2^{tree}" -p "$SHA2" -m "fixture: descendant of the shipped sha (a coalesced carrier run)")"
  if [ -z "$_desc312" ] || ! git -C "$T/repo" merge-base --is-ancestor "$SHA2" "$_desc312" 2>/dev/null; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 312 the fixture could not cut a DESCENDANT of $SHA2 (got '$_desc312') — the temptation below would be inert"
  else pass=$((pass+1)); fi
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_PUSH_ROWS=777001 OC_TEST_PUSH_SHA="$SHA2" \
    OC_TEST_CAND_ROWS=777031 OC_TEST_CAND_SHA="$_desc312" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 20 2>&1)"; rc=$?
  check_rc "312-adopt-poll-by-id-rc" "$rc" 0
  check_has "312-adopt-poll-by-id-adopted" "$out" "ADOPTED push-triggered carrier run 777001"
  check_has "312-adopt-poll-by-id-green" "$out" "SHIP-WAIT: run 777001 GREEN"
  # The descendant must NOT be the run that went green: naming it is the #312
  # regression itself (the ship reports a GREEN for a commit it never shipped).
  case "$out" in
    *"SHIP-WAIT: run 777031 GREEN"*|*"SHIP-WAIT: run 777031 "*)
      fail=$((fail+1)); echo "SELFTEST FAIL: 312 the poll RE-DERIVED candidate run 777031 (descendant $_desc312) instead of the ADOPTED run 777001 — the #312 hole is back" ;;
    *) pass=$((pass+1)) ;;
  esac
  # The listing is the ONLY door a newer run can come through, so an adopted id
  # must mean it is never opened. This is the assertion that fails FIRST when the
  # id is blanked — before any GREEN text differs.
  grep -q "workflows/ship-linux.yml/runs" "$GH_LOG" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: 312 an ADOPTED completed run still triggered the candidate scan (re-derivation door): $(grep 'workflows/ship-linux.yml/runs' "$GH_LOG")"; } \
    || pass=$((pass+1))
  grep -q "workflow run" "$GH_LOG" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: 312 a completed-success adoption STILL dispatched (duplicate build): $(grep 'workflow run' "$GH_LOG")"; } \
    || pass=$((pass+1))

  # 6x. NEUTER CONTROL, same style as 6t: the same fixture against a copy with
  #     the rc-0 arm's assignment removed must hand the GREEN to the DESCENDANT
  #     (the pre-fix behaviour), proving 6w tests that assignment and not some
  #     accident of the fixture.
  #
  #     `ADOPT_WAIT_RID="$ADOPT_RID"` now appears on BOTH adoption arms, so the
  #     sed is scoped to the FIRST occurrence (`0,/re/`). An unscoped
  #     substitution would also neuter the rc-3 arm and 6s/6t would redden
  #     instead, pointing at a fix that is not the one under test.
  #
  #     THE COPY MUST LIVE IN THE REAL TOOLS TREE — 6t's comment gives the full
  #     reason: a copy under $T resolves its root by walking UP from itself,
  #     finds nothing, falls back to dirname($0) where tools/lib/oc-deploy-lib.sh
  #     is absent, and dies 2 BEFORE any ship arm runs. The control would then
  #     assert against a binary that never started. Dot-prefixed and $$-suffixed
  #     so it is hidden from the placement sweep and cannot collide with a
  #     concurrent battery; removed in this leg.
  _neuter312="$OC_TOOLS_DIR/ship/.oc-build-neuter312-$$"
  sed '0,/^[[:space:]]*ADOPT_WAIT_RID="\$ADOPT_RID"[[:space:]]*$/s/^[[:space:]]*ADOPT_WAIT_RID="\$ADOPT_RID"[[:space:]]*$/        : # #312 NEUTERED: the rc-0 arm no longer hands the poll loop its id/' \
    "$BUILD_BIN" > "$_neuter312" 2>/dev/null || true
  chmod +x "$_neuter312"
  if cmp -s "$BUILD_BIN" "$_neuter312"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 312 the sed matched NOTHING (the neuter control is vacuous)"
  else
    : > "$GH_LOG"
    out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_REMOTE="$T/remote.git" \
      OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
      OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_PUSH_ROWS=777001 OC_TEST_PUSH_SHA="$SHA2" \
      OC_TEST_CAND_ROWS=777031 OC_TEST_CAND_SHA="$_desc312" \
      "$_neuter312" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 20 2>&1)"; rc=$?
    check_rc "312-neuter-rc" "$rc" 0
    check_has "312-neuter-descendant-wins" "$out" "SHIP-WAIT: run 777031 GREEN"
    case "$out" in
      *"SHIP-WAIT: run 777001 GREEN"*) fail=$((fail+1)); echo "SELFTEST FAIL: 312 the NEUTERED copy STILL polled the adopted 777001 (the assignment was not removed)" ;;
      *) pass=$((pass+1)) ;;
    esac
  fi
  rm -f "$_neuter312"

  # ---- factory #331: THE DISPATCHED RUN'S OWN IDENTITY ---------------------
  # `gh workflow run` returns NO id, so the id of the run a ship just created
  # must be RESOLVED at dispatch time. It used to be resolved by not resolving
  # it at all: the poll re-derived "its" run from `runs?per_page=5` — no branch,
  # no event, no identity — and took the first row that decoded to $SHA or to a
  # DESCENDANT of it. Measured 2026-12-06: a peer lane's newer run 47654544626
  # (source_ref=ci/forge-migration, dead `GATE SHAPE FAIL: source_ref must be a
  # full 40-hex sha`, having built NOTHING) outranked this ship's own
  # 47654042689, and the ship reported on a tree it never shipped.
  #
  # The fixture puts that peer FIRST in every listing. $SHA2's descendant is a
  # real object cut with commit-tree (HEAD untouched), and it is also the
  # CARRIER BRANCH TIP these runs carry as head_sha — which is what made the
  # old head_sha fallback admit a run that built nothing.
  local _tip331
  _tip331="$(git -C "$T/repo" commit-tree "$SHA2^{tree}" -p "$SHA2" -m "fixture: carrier branch tip / coalesced peer (#331)")"
  if [ -z "$_tip331" ] || ! git -C "$T/repo" merge-base --is-ancestor "$SHA2" "$_tip331" 2>/dev/null; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 331 the fixture could not cut a carrier tip descendant of $SHA2 — the peer temptation would be inert"
  else pass=$((pass+1)); fi

  # 331a. THE PIN. A dispatched run is pinned by id; the poll binds to it and
  #      never opens a listing to re-derive one.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 \
    OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" OC_TEST_PIN_TIP="$_tip331" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 20 2>&1)"; rc=$?
  check_rc "331-pin-rc" "$rc" 0
  check_has "331-pin-names-own-run" "$out" "PINNED dispatched carrier run 331002"
  check_has "331-pin-green-names-own" "$out" "SHIP-WAIT: run 331002 GREEN"
  grep -q "pinned-dispatched-run:331002" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 331 no pinned-dispatched-run shadow row — the pin is not journaled"; }
  case "$out" in
    *"SHIP-WAIT: run 331001"*)
      fail=$((fail+1)); echo "SELFTEST FAIL: 331 the poll RE-DERIVED peer run 331001 instead of the PINNED run 331002 — the #331 hole is back" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 331b. THE FALLBACK SCAN, when no pin could be made (OC_DEPLOY_PIN_TRIES=0).
  #      The scan still has to GUESS, so it must refuse the peer on the only
  #      honest ground: its job names decode to NO sha. A run that died before
  #      building anything cannot be the build of $SHA2.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_DEPLOY_PIN_TRIES=0 \
    OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" OC_TEST_PIN_TIP="$_tip331" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 20 2>&1)"; rc=$?
  check_rc "331-scan-rc" "$rc" 0
  check_has "331-scan-warns-unpinned" "$out" "could not resolve its id"
  check_has "331-scan-refuses-undecodable-peer" "$out" "candidate run 331001 decodes to no built sha"
  check_has "331-scan-green-names-own" "$out" "SHIP-WAIT: run 331002 GREEN"
  case "$out" in
    *"SHIP-WAIT: run 331001"*)
      fail=$((fail+1)); echo "SELFTEST FAIL: 331 the SCOPED scan still adopted peer run 331001 — a run that built nothing was taken as the build of $SHA2" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 331c. NEUTER CONTROL for 331b: restore the REMOVED head_sha fallback and the
  #      same fixture must hand the ship to the peer (rc 6, RED, naming 331001)
  #      — the pre-fix behaviour. That is what proves 331b tests the decode
  #      filter and not some accident of the fixture. The sed targets the scan's
  #      ONE call site, so it cannot disturb the pin's copy of the helper.
  _neuter331="$OC_TOOLS_DIR/ship/.oc-build-neuter331-$$"
  # `@` is the sed delimiter ON PURPOSE: the pattern and the replacement both
  # contain `||` and `|` (shell OR, a jq pipe), and a `|` delimiter would split
  # the script at the first one — the sed would match nothing and the control
  # would quietly become vacuous (the cmp below catches it, but only after a
  # confusing red).
  sed 's@^\( *\)CAND_SHA="$(shipwait_candidate_built_sha "$CANDID" || true)"$@\1CAND_SHA="$(shipwait_candidate_built_sha "$CANDID" || true)"; [ -n "$CAND_SHA" ] || CAND_SHA="$("$GH" api "repos/$FORK/actions/runs/$CANDID" 2>/dev/null | jq -r ".head_sha // empty" 2>/dev/null)"   # NEUTERED 331@' \
    "$BUILD_BIN" > "$_neuter331" 2>/dev/null || true
  chmod +x "$_neuter331"
  if cmp -s "$BUILD_BIN" "$_neuter331"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 331c the sed matched NOTHING (the neuter control is vacuous)"
  else
    : > "$GH_LOG"
    out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REPO="$T/repo" OC_DEPLOY_REMOTE="$T/remote.git" \
      OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
      OC_DEPLOY_POLL_INTERVAL=1 OC_DEPLOY_PIN_TRIES=0 \
      OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" OC_TEST_PIN_TIP="$_tip331" \
      "$_neuter331" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 20 2>&1)"; rc=$?
    check_rc "331-neuter-rc" "$rc" 6
    check_has "331-neuter-peer-wins" "$out" "SHIP-WAIT: run 331001"
    case "$out" in
      *"SHIP-WAIT: run 331002 GREEN"*) fail=$((fail+1)); echo "SELFTEST FAIL: 331 the NEUTERED copy STILL polled the own run 331002 (the fallback was not restored)" ;;
      *) pass=$((pass+1)) ;;
    esac
  fi
  rm -f "$_neuter331"

  # 331d. oc-status POLL, the same defect one stage later. With --sha the poll
  #      knows which commit this chain shipped, so a run that BUILT that sha
  #      must outrank a newer run that merely built a descendant — otherwise
  #      B_SHA becomes the peer's sha and the swap leg arms
  #      `swap-execute --sha $B_SHA`, installing an artifact from a tree this
  #      chain never shipped. The listing answers peer-first, and here the peer
  #      IS decodable (a coalesced descendant), so RECENCY picks it and only
  #      IDENTITY can pick right.
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" \
    OC_TEST_PIN_PEER_SHA="$_tip331" OC_TEST_PIN_TIP="$_tip331" \
    OC_TEST_PIN_COMPARE=ahead \
    "$STATUS_BIN" poll --sha "$SHA2" --wait 0 2>&1)"; rc=$?
  check_rc "331-status-poll-rc" "$rc" 0
  check_has "331-status-poll-names-own-sha" "$out" "built sha=$SHA2"
  case "$out" in
    *"built sha=$_tip331"*)
      fail=$((fail+1)); echo "SELFTEST FAIL: 331 the poll reported the PEER's built sha $_tip331 instead of the shipped $SHA2 — the swap leg would install the wrong artifact" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 331e. NEUTER CONTROL for 331d: drop the expected-sha argument, leaving the
  #      old pure-recency rule, and the same fixture must report the peer.
  _neuter331s="$OC_TOOLS_DIR/ship/.oc-status-neuter331-$$"
  sed 's|^\( *\)poll_select_run "$RUNS_JSON" "${SHA:-}"$|\1poll_select_run "$RUNS_JSON" ""   # #331 NEUTERED: identity dropped, recency only|' \
    "$STATUS_BIN" > "$_neuter331s" 2>/dev/null || true
  chmod +x "$_neuter331s"
  if cmp -s "$STATUS_BIN" "$_neuter331s"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 331e the sed matched NOTHING (the neuter control is vacuous)"
  else
    out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
      OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" \
      OC_TEST_PIN_PEER_SHA="$_tip331" OC_TEST_PIN_TIP="$_tip331" \
      OC_TEST_PIN_COMPARE=ahead \
      "$_neuter331s" poll --sha "$SHA2" --wait 0 2>&1)"; rc=$?
    check_rc "331-neuter-status-rc" "$rc" 0
    check_has "331-neuter-status-peer-wins" "$out" "built sha=$_tip331"
    case "$out" in
      *"built sha=$SHA2"*) fail=$((fail+1)); echo "SELFTEST FAIL: 331 the NEUTERED status copy STILL preferred the shipped sha (identity was not dropped)" ;;
      *) pass=$((pass+1)) ;;
    esac
  fi
  rm -f "$_neuter331s"

  # 412a. A FALLBACK SELECTION IS NOT A VERDICT (factory #412). The production
  #      shape, reproduced EXACTLY: the listing has LOST the run that built our
  #      sha (a carrier workflow rename made it structurally invisible), so pass
  #      2 substitutes a newer run — and that run is ALREADY DEPLOYED. Before
  #      the fix the poll printed "nothing to do: <not-ours> already deployed"
  #      rc 0: a success claim for a build nobody ever observed. That is what
  #      burned 12 LEG5 re-arms in 1h12m.
  #
  #      OC_TEST_PIN_OMIT_OWN=1 is what makes this leg mean anything: with the
  #      own run present pass 1 finds an exact build, the gate never runs, and
  #      the leg would pass on a poll with no containment check at all.
  _412_prev_dep="$(cat "$SD/deployed.sha" 2>/dev/null || true)"
  printf '%s\n' "$_tip331" > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" \
    OC_TEST_PIN_PEER_SHA="$_tip331" OC_TEST_PIN_TIP="$_tip331" OC_TEST_PIN_OMIT_OWN=1 \
    OC_TEST_PIN_COMPARE=diverged \
    "$STATUS_BIN" poll --sha "$SHA2" --wait 0 2>&1)"; rc=$?
  check_rc "412-fallback-unverified-rc" "$rc" 5
  check_has "412-fallback-unverified-names-no-run" "$out" "no run built"
  check_lacks "412-fallback-unverified-not-already-deployed" "$out" "already deployed"

  # 412a-neuter. THE CONTROL: drop the containment gate (SELECT_EXACT ignored)
  #      and the SAME fixture must relapse to rc 0 + "already deployed". Without
  #      this, 412a could be passing because of the fixture rather than the gate.
  _neuter412="$OC_TOOLS_DIR/ship/.oc-status-neuter412-$$"
  sed 's@\[ "${SELECT_EXACT:-0}" != 1 \]@[ "${SELECT_EXACT:-0}" = 9 ]@' \
    "$STATUS_BIN" > "$_neuter412" 2>/dev/null || true
  chmod +x "$_neuter412"
  if cmp -s "$STATUS_BIN" "$_neuter412"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 412a-neuter the sed matched NOTHING (the neuter control is vacuous)"
  else
    out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
      OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" \
      OC_TEST_PIN_PEER_SHA="$_tip331" OC_TEST_PIN_TIP="$_tip331" OC_TEST_PIN_OMIT_OWN=1 \
      OC_TEST_PIN_COMPARE=diverged \
      "$_neuter412" poll --sha "$SHA2" --wait 0 2>&1)"; rc=$?
    check_rc "412-neuter-rc" "$rc" 0
    check_has "412-neuter-relapses" "$out" "already deployed"
  fi
  rm -f "$_neuter412"

  # 412b. THE LEGITIMATE COALESCED CASE STILL WINS (#331 must not regress). The
  #      substituted run DOES contain our commit (compare says `ahead`), so the
  #      poll may take it — verified containment, not an assumption. Same
  #      production shape (own run absent), only the comparison differs.
  #      `deployed.sha` is an OLDER sha here, NOT the substituted run's own: on
  #      the real coalesced path the substituted tip has not been swapped yet,
  #      which is exactly why the poll may proceed to the swap decision. (An
  #      earlier version of this leg wrote $_tip331 into deployed.sha, making
  #      "already deployed" the CORRECT verdict and the leg unreachable.)
  printf '%s\n' "$SHA2" > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" \
    OC_TEST_PIN_PEER_SHA="$_tip331" OC_TEST_PIN_TIP="$_tip331" OC_TEST_PIN_OMIT_OWN=1 \
    OC_TEST_PIN_COMPARE=ahead \
    "$STATUS_BIN" poll --sha "$SHA2" --wait 0 2>&1)"; rc=$?
  check_rc "412-coalesced-verified-rc" "$rc" 0
  check_has "412-coalesced-verified-names-run" "$out" "built sha=$_tip331"
  # The verdict is about the SUBSTITUTED run, not the deployed marker: the poll
  # must never claim the requested sha is already deployed when it is not.
  check_not_has "412-coalesced-verified-not-already-deployed" "$out" "already deployed"

  # 412c. AN UNREADABLE COMPARISON IS NEVER A NEGATIVE (#84/#932). The compare
  #      call fails outright; the poll must refuse (rc 5) rather than fall back
  #      to either "ok" or the old substitution verdict — and the log proves the
  #      gate actually ASKED, so this leg cannot pass on a path that never runs.
  : > "$T/412-compare.log"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_PIN_OWN=331002 OC_TEST_PIN_PEER=331001 OC_TEST_PIN_SHA="$SHA2" \
    OC_TEST_PIN_PEER_SHA="$_tip331" OC_TEST_PIN_TIP="$_tip331" OC_TEST_PIN_OMIT_OWN=1 \
    OC_TEST_PIN_COMPARE_FAIL=1 OC_TEST_PIN_COMPARE_LOG="$T/412-compare.log" \
    "$STATUS_BIN" poll --sha "$SHA2" --wait 0 2>&1)"; rc=$?
  check_rc "412-unreadable-rc" "$rc" 5
  check_has "412-unreadable-says-unreadable" "$out" "NOT verified"
  if [ -s "$T/412-compare.log" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: 412 the containment gate never CALLED compare (leg would be vacuous — it would pass on a poll that never checks)"; fi
  if [ -n "$_412_prev_dep" ]; then printf '%s\n' "$_412_prev_dep" > "$SD/deployed.sha"; else rm -f "$SD/deployed.sha"; fi
  rm -f "$T/412-compare.log"


  # 6b. F-1 fusion (v0.4.97): ship --execute --wait N bounded-polls the run we
  #     just dispatched. Stub env: OC_TEST_SHIPWAIT_HEAD=the shipped sha (run
  #     555 head matches), OC_TEST_SHIPWAIT_CONCL=completed/success -> GREEN
  #     rc 0. Interval override keeps the loop tight.
  printf 'zzz\n' > "$T/shipwait-flag"   # marker: flag file present = fusion active
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="$SHA2" OC_TEST_SHIPWAIT_CONCL=completed-success \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 5 2>&1)"; rc=$?
  check_rc "shipwait-green-rc" $rc 0
  check_has "shipwait-green-line" "$out" "SHIP-WAIT: run 555 GREEN"
  # #371: the heartbeat belongs to the KEEP-POLLING arm ONLY. A run that is
  # already terminal on the first poll must never emit it — otherwise the
  # terminal arms would start reporting through a progress line as well.
  check_lacks "shipwait-green-no-heartbeat" "$out" "ship-wait: run 555 in_progress"
  grep -q "ship-wait-green:555" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no ship-wait-green shadow row"; }
  # 6c. RED within the window: terminal failure -> rc 6, no swap leg.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="$SHA2" OC_TEST_SHIPWAIT_CONCL=completed-failure \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 5 2>&1)"; rc=$?
  check_rc "shipwait-red-rc" $rc 6
  check_has "shipwait-red-line" "$out" "terminal-failure"
  # #344: the classifier journals the same RED under its own class token
  # (carrier-red:555:failure); the old ship-wait-red token is retired.
  grep -q "carrier-red:555:failure" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no carrier-red shadow row (#344 retired ship-wait-red)"; }
  # 6d. timeout: run never terminal within --wait 2 -> rc 5.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="$SHA2" OC_TEST_SHIPWAIT_CONCL=in_progress \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 2 2>&1)"; rc=$?
  check_rc "shipwait-timeout-rc" $rc 5
  check_has "shipwait-timeout-line" "$out" "never reached a terminal state"
  grep -q "ship-wait-timeout" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no ship-wait-timeout shadow row"; }
  # 6d-hb (#371). THE HEARTBEAT: an IN-FLIGHT wait must say so. The keep-polling
  #     arm used to emit nothing, so a healthy 13-minute build and a dead runner
  #     were indistinguishable and the operator re-polled the API by hand. Same
  #     stub fixture as 6d (OC_TEST_SHIPWAIT_CONCL=in_progress -> run 555 never
  #     terminal), so the poll arm is exercised for real and the run id comes
  #     from the stub, not from the assertion.
  #     TWO things are measured here, deliberately:
  #       (a) the line EXISTS and names run id + status + elapsed + the --wait
  #           budget — the fact #371 says was missing;
  #       (b) it appears EXACTLY ONCE. The poll interval is 1s and the whole
  #           wait is 2s, so a heartbeat on every iteration would print 2-3
  #           lines: the 30s rate limit is what keeps this at one. Asserting the
  #           count is what makes the rate limit testable at all — a presence-only
  #           check passes for a tool that spams every second.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="$SHA2" OC_TEST_SHIPWAIT_CONCL=in_progress \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 2 2>&1)"; rc=$?
  check_rc "shipwait-hb-rc" $rc 5
  check_has "shipwait-hb-names-run-and-status" "$out" "ship-wait: run 555 in_progress"
  check_has "shipwait-hb-names-budget" "$out" "of --wait 2s"
  check_has "shipwait-hb-prefix" "$out" "oc-build ship-wait:"
  _hb_n="$(printf '%s\n' "$out" | grep -c 'ship-wait: run 555 in_progress' || true)"
  if [ "${_hb_n:-0}" = 1 ]; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: #371 heartbeat fired ${_hb_n:-0}× in a 2s wait at a 1s poll interval (want exactly 1 — the 30s rate limit is not holding): $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)"
  fi
  # The heartbeat must NEVER replace the terminal reporting: the same wait still
  # ends in the timeout death, not in a silent exit.
  check_has "shipwait-hb-still-dies" "$out" "never reached a terminal state"
  # 6e. wrong-sha run ignored: run head is a DIFFERENT sha -> our run never
  #     "exists" -> rc 5 timeout even though a completed run is visible.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="9999999999999999999999999999999999999999" OC_TEST_SHIPWAIT_CONCL=completed-success \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 2 2>&1)"; check_rc "shipwait-wrongsha-rc" $? 5
  rm -f "$T/shipwait-flag"
  # ---- #176: THE EXECUTE-ONLY WAIT DEFAULT (HQ ruling 2026-11-25) ----------
  # The role files restated `--wait 2700` on every ship because the parser had
  # no default: an --execute ship returned the instant it dispatched, so a lane
  # that forgot the flag left the run unwatched. The default now lives in
  # oc-build, under --execute ONLY.
  # 6f is the DISCRIMINATOR: no --wait, no env escape -> the ship must POLL.
  # Pre-#176 this leg sees no SHIP-WAIT line and reddens.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="$SHA2" OC_TEST_SHIPWAIT_CONCL=completed-success \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute 2>&1)"; rc=$?
  check_rc "shipwait-default-rc" $rc 0
  check_has "shipwait-default-line" "$out" "SHIP-WAIT: run 555 GREEN"
  check_has "shipwait-default-note" "$out" "defaulting to 3600s"
  check_has "shipwait-default-names-escape" "$out" "OC_BUILD_WAIT=0"
  # 6g. THE ESCAPE: OC_BUILD_WAIT=0 on the same bare --execute ship dispatches
  #     and RETURNS. Without this leg the default could be made UNESCAPABLE and
  #     every other leg here would still pass.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_BUILD_WAIT=0 OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="$SHA2" OC_TEST_SHIPWAIT_CONCL=completed-success \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute 2>&1)"; rc=$?
  check_rc "shipwait-env0-rc" $rc 0
  check_has "shipwait-env0-note" "$out" "OC_BUILD_WAIT=0 applies"
  check_has "shipwait-env0-dispatched" "$out" "dispatched carrier run"
  case "$out" in
    *SHIP-WAIT*) fail=$((fail+1)); echo "SELFTEST FAIL: OC_BUILD_WAIT=0 did NOT restore fire-and-forget (ship still polled)" ;;
    *) pass=$((pass+1)) ;;
  esac
  # 6h. EXPLICIT --wait BEATS the env escape: --wait 5 with OC_BUILD_WAIT=0 must
  #     still poll (the escape names the DEFAULT, never the operator's flag).
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_BUILD_WAIT=0 OC_DEPLOY_POLL_INTERVAL=1 OC_TEST_SHIPWAIT_HEAD="$SHA2" OC_TEST_SHIPWAIT_CONCL=completed-success \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 5 2>&1)"; rc=$?
  check_rc "shipwait-explicit-beats-env-rc" $rc 0
  check_has "shipwait-explicit-beats-env-line" "$out" "SHIP-WAIT: run 555 GREEN"
  # 6i. a non-integer OC_BUILD_WAIT dies 1 AT THE BOUNDARY, before any dispatch
  #     (a typo must not reach the wait loop as an arithmetic error).
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_BUILD_WAIT=abc "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute 2>&1)"; rc=$?
  check_rc "shipwait-env-bad-rc" $rc 1
  check_has "shipwait-env-bad-msg" "$out" "OC_BUILD_WAIT needs an integer"
  case "$out" in
    *"dispatched carrier run"*) fail=$((fail+1)); echo "SELFTEST FAIL: a bad OC_BUILD_WAIT still DISPATCHED (validation must precede the push/dispatch)" ;;
    *) pass=$((pass+1)) ;;
  esac
  # 7. ship execute gate-fail -> exit 2 (validator stub exits 2; push is no-op)
  (cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-fail" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 >/dev/null 2>&1); check_rc "ship-gate-fail" $? 2
  grep -q "gate-fail" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no gate-fail shadow row"; }

  # 7b. #355 GATE-BEFORE-LAND: the push leg refuses an ungated landing.
  #     The remote is first moved BEHIND the sha, so "did not push" can
  #     actually FAIL — a guard arm whose negative cannot redden is vacuous.
  R_TIP_ORIG="$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null || echo none)"
  git -C "$T/repo" push -q -f "$T/remote.git" "$SHA2~1:refs/heads/main"
  R_TIP_BEFORE="$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)"
  rm -f "$SD/oc-deploy-shadow.log"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 2>&1)"; rc=$?
  check_rc "gate-missing-refused-rc" $rc 2
  check_has "gate-missing-refused-token" "$out" "OC_DEPLOY_GATE=gate-missing"
  [ "$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)" = "$R_TIP_BEFORE"  ]\
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: gate-missing-did-not-push: remote main MOVED on a refused landing"; }

  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 --gated-run 444 2>&1)"; rc=$?
  check_rc "gate-inflight-refused-rc" $rc 2
  check_has "gate-inflight-refused-token" "$out" "OC_DEPLOY_GATE=gate-inflight"
  [ "$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)" = "$R_TIP_BEFORE"  ]\
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: gate-inflight-did-not-push: remote main MOVED on an in-flight gate"; }

  (cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 --gated-run 888 >/dev/null 2>&1); check_rc "gate-red-refused-rc" $? 2

  # 7b-quater. factory #436 — A BARE `Issue-Ref: #N` MUST NOT LAND, on THIS push
  #     path too. oc-land refuses one rc 4 BARE-ISSUE-REF; oc-build's ship leg
  #     pushes the SAME refs/heads/main, so a lane that hands a sha straight to
  #     ship (oc-ship LEG4, --allow-ungated-push, a hand-run ship) would land
  #     the mislinked citation otherwise. An isolated fixture: the range is
  #     MAIN_TIP..SHA, and the shared $T/repo's commits carry no trailers at
  #     all (they would pass this check vacuously).
  git init -q --bare -b main "$T/bare-remote.git"
  git init -q -b main "$T/bare-repo"
  git -C "$T/bare-repo" config user.email t@t; git -C "$T/bare-repo" config user.name t
  echo a > "$T/bare-repo/a"; git -C "$T/bare-repo" add a; git -C "$T/bare-repo" commit -qm base
  git -C "$T/bare-repo" push -q "$T/bare-remote.git" HEAD:refs/heads/main
  echo b > "$T/bare-repo/b"; git -C "$T/bare-repo" add b
  git -C "$T/bare-repo" commit -qm "feat: bare citation

Session-Id: 00000000-0000-4000-8000-000000000009
Issue-Ref: #428"
  _BARE_SHA="$(git -C "$T/bare-repo" rev-parse HEAD)"
  _BARE_TIP_BEFORE="$(git -C "$T/bare-remote.git" rev-parse refs/heads/main)"
  out="$(cd "$T/bare-repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/bare-remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$_BARE_SHA" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "bare-issue-ref-refused-rc" $rc 2
  check_has "bare-issue-ref-refused-token" "$out" "OC_DEPLOY_GATE=bare-issue-ref"
  check_has "bare-issue-ref-quotes-trailer" "$out" "Issue-Ref: #428"
  [ "$(git -C "$T/bare-remote.git" rev-parse refs/heads/main)" = "$_BARE_TIP_BEFORE" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: bare-issue-ref-did-not-push: remote main MOVED on a refused landing"; }

  # ...and the NEUTER control: with OC_DEPLOY_NEUTER_BARE=1 the SAME sha lands,
  # which is what proves the refusal above came from this check and not from
  # the fixture being broken in some other way.
  out="$(cd "$T/bare-repo" && OC_DEPLOY_NEUTER_BARE=1 OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/bare-remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$_BARE_SHA" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "bare-issue-ref-neutered-rc" $rc 0
  [ "$(git -C "$T/bare-remote.git" rev-parse refs/heads/main)" = "$_BARE_SHA" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: bare-issue-ref-neutered: the neutered ship did not land"; }

  # ...and the POSITIVE CONTROL: a QUALIFIED ref lands rc 0, so the check
  # refuses the mangled citation and not every citation.
  git init -q --bare -b main "$T/qual-remote.git"
  git init -q -b main "$T/qual-repo"
  git -C "$T/qual-repo" config user.email t@t; git -C "$T/qual-repo" config user.name t
  echo a > "$T/qual-repo/a"; git -C "$T/qual-repo" add a; git -C "$T/qual-repo" commit -qm base
  git -C "$T/qual-repo" push -q "$T/qual-remote.git" HEAD:refs/heads/main
  echo b > "$T/qual-repo/b"; git -C "$T/qual-repo" add b
  git -C "$T/qual-repo" commit -qm "feat: qualified citation

Session-Id: 00000000-0000-4000-8000-00000000000a
Issue-Ref: leshchenko1979/opencrabs#1295"
  _QUAL_SHA="$(git -C "$T/qual-repo" rev-parse HEAD)"
  out="$(cd "$T/qual-repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/qual-remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$_QUAL_SHA" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "qualified-issue-ref-lands-rc" $rc 0
  [ "$(git -C "$T/qual-remote.git" rev-parse refs/heads/main)" = "$_QUAL_SHA" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: qualified-issue-ref-did-not-land: a QUALIFIED ref was refused"; }

  # 7c. #258 — A GREEN RUN IS NOT ENOUGH; IT MUST BE GREEN *FOR THIS SHA*.
  #     gate_verdict_for_run reads `conclusion` and nothing else, so before this
  #     leg existed a run dispatched for somebody else's commit authorised this
  #     landing. The stub now presents run 777 as a success whose job name pins
  #     a DIFFERENT sha (the default OC_TEST_GATED_SHA), and the landing must be
  #     REFUSED. The remote is held behind the sha first, so "did not push" can
  #     actually redden.
  git -C "$T/repo" push -q -f "$T/remote.git" "$SHA2~1:refs/heads/main"
  R_TIP_BEFORE="$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 --gated-run 777 2>&1)"; rc=$?
  check_rc "gate-identity-mismatch-refused-rc" $rc 2
  check_has "gate-identity-mismatch-token" "$out" "OC_DEPLOY_GATE=gate-identity-mismatch"
  [ "$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)" = "$R_TIP_BEFORE" ]\
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: gate-identity-did-not-push: remote main MOVED although the green run pinned a DIFFERENT sha"; }

  # 7c-bis. #387 — AN UNREADABLE INSTRUMENT IS NOT A MISMATCH.
  #     `oc-verify-job` answers rc 6 when the box could not ASK (transport,
  #     auth, rate limit, 5xx) and rc 5/4 only when the API ANSWERED. oc-build
  #     splits those into two tokens because the remedies are OPPOSITE:
  #     `gate-identity-mismatch` says "that run built another commit — re-gate",
  #     `gate-identity-unreadable` says "the instrument failed — RETRY the read
  #     and dispatch nothing". Collapsing rc 6 back into the mismatch branch is
  #     the #383 defect itself: a TLS blip told a lane its already-GREEN build
  #     did not exist and cost a ~25 min re-dispatch. 7c above stays green under
  #     that collapse, which is exactly why this leg exists — it is the only
  #     assertion that reddens.
  #     The stub knob fails ONLY the identity read (`gh run view`), and its
  #     stderr is a transport fault with NO 404 wording, so this drives rc 6 and
  #     not the rc 5 arm #383 already split off. OC_VERIFY_JOB_RETRY_DELAY=0
  #     keeps the tool's internal retries (#383) from adding seconds.
  git -C "$T/repo" push -q -f "$T/remote.git" "$SHA2~1:refs/heads/main"
  R_TIP_BEFORE="$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_GATED_UNREADABLE=1 OC_VERIFY_JOB_RETRY_DELAY=0 \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 --gated-run 777 2>&1)"; rc=$?
  check_rc "gate-identity-unreadable-refused-rc" $rc 2
  check_has "gate-identity-unreadable-token" "$out" "OC_DEPLOY_GATE=gate-identity-unreadable"
  check_lacks "gate-identity-unreadable-not-a-mismatch" "$out" "OC_DEPLOY_GATE=gate-identity-mismatch"
  [ "$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)" = "$R_TIP_BEFORE" ]\
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: gate-identity-unreadable-did-not-push: remote main MOVED although the identity was NEVER checked"; }

  # 7d. THE POSITIVE CONTROL for 7c: the SAME green run, now pinning the sha
  #     being landed, must pass and push. Without this leg 7c would also be
  #     satisfied by a gate that refuses every run it is shown.
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_GATED_SHA="$SHA2" \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 --gated-run 777 2>&1)"; rc=$?
  check_rc "gate-green-allowed-rc" $rc 0
  [ "$(git -C "$T/remote.git" rev-parse refs/heads/main 2>/dev/null)" = "$SHA2"  ]\
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: gate-green-did-push: a GREEN-gated landing did NOT reach remote main"; }

  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 --allow-ungated-push "selftest: exercising the audited escape hatch" 2>&1)"; rc=$?
  check_rc "gate-override-allowed-rc" $rc 0
  check_has "gate-override-is-loud" "$out" "UNGATED PUSH OVERRIDE"
  (cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_VALIDATE="$SD/tools/val-ok" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --execute --wait 0 --allow-ungated-push "" >/dev/null 2>&1); check_rc "gate-override-needs-justification-rc" $? 2

  if [ "$R_TIP_ORIG" != "none" ]; then
    git -C "$T/repo" push -q -f "$T/remote.git" "$R_TIP_ORIG:refs/heads/main" 2>/dev/null || true
  fi
  rm -f "$SD/oc-deploy-shadow.log"
  # 8. poll plan mode at S0: swap LOCKED, sha decoded from the build job name
  #    (jobs[0] here is an ORDER gates job with NO sha at all — nothing decodes)
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" "$STATUS_BIN" poll 2>&1)"; rc=$?
  check_rc "poll-plan-rc" $rc 0
  check_has "poll-decodes-sha" "$out" "built sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  check_has "poll-swap-locked" "$out" "swap LOCKED"
  # 8b. #85: inside the poll WINDOW an unreadable API is "not yet", not a
  #     verdict. The defect: ONE `gh api` blip on poll #1 killed a chain whose
  #     swap had already completed (measured run 44420005606 — rc=2 while
  #     deployed.sha AND the installed binary were both the verified sha), so
  #     LEG5's 12 polls of tolerance bought nothing. Fixture fails twice then
  #     answers; with TRIES=3 the SAME iteration must recover.
  : > "$T/api-counter-a"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh-api-flaky" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_API_COUNTER="$T/api-counter-a" OC_TEST_API_FAIL_N=2 \
    OC_DEPLOY_POLL_API_TRIES=3 OC_DEPLOY_POLL_API_BACKOFF=0 \
    "$STATUS_BIN" poll --wait 60 2>&1)"; rc=$?
  check_rc "poll-api-blip-tolerated-rc" $rc 0
  check_has "poll-api-blip-recovers" "$out" "built sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  # 8c. NEGATIVE CONTROL — and the reason this fix is not a silent green. An
  #     API that NEVER answers must still be RED: rc 0 here would mean the
  #     tolerance had converted a genuine failure into a pass.
  : > "$T/api-counter-b"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh-api-flaky" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_API_COUNTER="$T/api-counter-b" \
    OC_DEPLOY_POLL_API_TRIES=3 OC_DEPLOY_POLL_API_BACKOFF=0 \
    "$STATUS_BIN" poll --wait 0 2>&1)"; rc=$?
  check_rc "poll-api-dead-still-red-rc" $rc 2
  # 8d. gh's own words survive. The old `2>/dev/null` discarded them, so the
  #     message named a cause nobody had measured.
  check_has "poll-api-dead-keeps-stderr" "$out" "HTTP 502"
  check_has "poll-api-dead-counts-tries" "$out" "after 3 tries"
  # 8e. and LOCAL host state rides along, so a reader can tell "the swap never
  #     happened" from "the swap happened and the poll could not see it".
  check_has "poll-api-dead-carries-host-state" "$out" "host: deployed.sha="
  # 9. poll at S2: stage fixture (consent gate retired 2026-08-28 — GREEN run
  #    + artifact verify is the authorization now)
  printf '{"meta":{"oc_deploy_stage":"S2"}}' > "$SD/workers-ledger.json"
  # 10. poll at S2, --execute -> HANDOFF to launch stub (Phase A
  #     exits pre-bounce); backup listed explicitly in the plan line
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_SWAP_INFLIGHT_LISTER=/bin/true OC_SWAP_LAUNCH="$SD/launch" "$STATUS_BIN" poll --execute 2>&1)"; rc=$?
  check_rc "poll-handoff-rc" $rc 0
  check_has "poll-handoff" "$out" "HANDOFF"
  check_has "poll-plan-backup" "$out" "backup"
  grep -q "swap-execute --sha aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "$T/launch.log" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: launch stub not called with swap-execute"; }
  grep -q -- "--features telegram" "$T/launch.log" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: carrier-resolved features not handed to swap"; }
  # 10-bin. factory#145: the handoff must launch the RECEIVER, not $SELF. The stub
  #     records its whole argv (`launch $*`), so the collected path was always
  #     right there in the log -- and until this arm existed NOTHING asserted it.
  #     `oc-deploy` execs into oc-status, the lib's SELF resolves to oc-status, so
  #     12 units were launched as `oc-status swap-execute` (dying on oc-status's own
  #     `unknown arg` arm) and this selftest stayed green because it grepped the
  #     ARGS and never the binary.
  grep -qE -- '--collect [^ ]*/oc-swap swap-execute' "$T/launch.log" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: handoff launched the WRONG binary (want .../ship/oc-swap, got: $(grep -o -- '--collect [^ ]*' "$T/launch.log" 2>/dev/null | head -1))"; }
  grep -q "handed-off" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no handed-off shadow row"; }
  # 10a. #729: in-flight guard — a LIVE oc-swap unit for THIS sha must stop a
  #      duplicate handoff (LEG5 loops faster than deployed.sha flips; the
  #      measured defect armed 3 units for ONE run). Control below: a live unit
  #      for a DIFFERENT sha must NOT block — the guard keys on the sha.
  printf '#!/usr/bin/env bash\necho oc-swap-aaaaaaaa-1790817190.service\n' > "$SD/inflight-live"; chmod +x "$SD/inflight-live"
  L_BEFORE="$(grep -c 'swap-execute' "$T/launch.log" 2>/dev/null || true)"; L_BEFORE="${L_BEFORE:-0}"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_SWAP_INFLIGHT_LISTER="$SD/inflight-live" OC_SWAP_LAUNCH="$SD/launch" \
    "$STATUS_BIN" poll --execute 2>&1)"; rc=$?
  check_rc "poll-inflight-rc" $rc 0
  check_has "poll-inflight-msg" "$out" "already in flight"
  L_AFTER="$(grep -c 'swap-execute' "$T/launch.log" 2>/dev/null || true)"; L_AFTER="${L_AFTER:-0}"
  [ "$L_AFTER" = "$L_BEFORE" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #729 in-flight guard still armed a duplicate (launch swap-execute calls $L_BEFORE -> $L_AFTER)"; }
  grep -q "inflight" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #729 no inflight shadow row"; }
  # 10a-neg: a live unit for ANOTHER sha must NOT block this handoff (control)
  printf '#!/usr/bin/env bash\necho oc-swap-bbbbbbbb-1790817190.service\n' > "$SD/inflight-other"; chmod +x "$SD/inflight-other"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_SWAP_INFLIGHT_LISTER="$SD/inflight-other" OC_SWAP_LAUNCH="$SD/launch" \
    "$STATUS_BIN" poll --execute 2>&1)"; rc=$?
  check_rc "poll-inflight-other-rc" $rc 0
  check_has "poll-inflight-other-handoff" "$out" "HANDOFF"
  # 10a-bus. #48 defect 3: the handoff PROBES the user bus BEFORE arming.
  #      The discriminating pair differs in ONE variable -- the launcher's exit
  #      code -- so a leg that passes on a broken probe cannot hide behind a
  #      different fixture. The probe is the launcher's own bus path, and the
  #      fake records argv so "nothing was armed" is a receipt, not a claim.
  mkdir -p "$T/busbin"; : > "$T/bus.log"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s"\nexit 1\n' "$T/bus.log" > "$T/busbin/systemd-run"; chmod +x "$T/busbin/systemd-run"
  out="$(PATH="$T/busbin:$PATH" OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_SWAP_INFLIGHT_LISTER=/bin/true "$STATUS_BIN" poll --execute 2>&1)"; rc=$?
  check_rc "poll-bus-unreachable-rc" $rc 4
  check_has "poll-bus-unreachable-names-bus" "$out" "user bus unreachable"
  check_has "poll-bus-unreachable-says-nothing-touched" "$out" "nothing was touched"
  # #314: the refusal must name the BOUNCE as the reason the bus is required, and
  # must NOT offer OC_SWAP_LAUNCH as the remedy. OC_SWAP_LAUNCH sets only the
  # detach launcher (oc-deploy-lib.sh:134) while the bounce is a separate
  # `systemctl --user restart` (oc-swap step 8, $RESTART_CMD), so a busless chain
  # following that advice would hand off, swap the binary, and die at the restart
  # with deployed.sha already claiming the new sha -- strictly worse than this
  # refusal. Measured 2026-12-06: the old text ended "(or set OC_SWAP_LAUNCH to a
  # launcher that does not need it)".
  check_has "poll-bus-unreachable-names-bounce" "$out" "REQUIRED BY THE BOUNCE"
  check_has "poll-bus-unreachable-names-restart-override" "$out" "OC_SWAP_RESTART_CMD"
  check_lacks "poll-bus-unreachable-no-launch-remedy" "$out" "set OC_SWAP_LAUNCH to a launcher that does not need it"
  grep -q -- "--unit=" "$T/bus.log" && { fail=$((fail+1)); echo "SELFTEST FAIL: #48 bus refusal still ARMED a unit"; } || pass=$((pass+1))
  grep -q -- "--scope --collect /bin/true" "$T/bus.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #48 no probe invocation recorded"; }
  grep -q "launch-preflight-no-user-bus" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #48 no bus-preflight shadow row"; }
  # 10a-bus-ok. POSITIVE CONTROL: same fixture, launcher exits 0 -> the handoff
  #      must proceed and arm a unit. Without this the refusal leg above would
  #      pass against a tool that refused EVERY handoff.
  : > "$T/bus.log"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s"\nexit 0\n' "$T/bus.log" > "$T/busbin/systemd-run"; chmod +x "$T/busbin/systemd-run"
  out="$(PATH="$T/busbin:$PATH" OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_SWAP_INFLIGHT_LISTER=/bin/true "$STATUS_BIN" poll --execute 2>&1)"; rc=$?
  check_rc "poll-bus-reachable-rc" $rc 0
  check_has "poll-bus-reachable-handoff" "$out" "HANDOFF"
  grep -q -- "--unit=" "$T/bus.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #48 probe passed but no handoff unit was armed"; }
  # 10a-bus-override. An EXPLICIT OC_SWAP_LAUNCH is the operator's own choice and
  #      is NOT probed -- the fake systemd-run below is dead, and the handoff
  #      must still proceed through the named stub.
  printf '#!/usr/bin/env bash\nexit 1\n' > "$T/busbin/systemd-run"; chmod +x "$T/busbin/systemd-run"
  out="$(PATH="$T/busbin:$PATH" OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_SWAP_INFLIGHT_LISTER=/bin/true OC_SWAP_LAUNCH="$SD/launch" "$STATUS_BIN" poll --execute 2>&1)"; rc=$?
  check_rc "poll-bus-probe-skipped-on-override-rc" $rc 0
  check_has "poll-bus-probe-skipped-on-override-handoff" "$out" "HANDOFF"

  # 10b. C-#2: poll --wait with nothing new -> timeout rc 5 + notify wake
  printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' > "$SD/deployed.sha"
  : > "$T/notify.log"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_NOFANOUT=1 OC_DEPLOY_POLL_INTERVAL=0 OC_DEPLOY_NOTIFY="$SD/notify" \
    "$STATUS_BIN" poll --wait 1 --notify-session aaaaaaaa-1111-2222-3333-444444444444 2>&1)"; rc=$?
  check_rc "poll-wait-timeout-rc" $rc 5
  check_has "poll-wait-timeout-msg" "$out" "timed out"
  grep -q "timed out" "$T/notify.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: poll --wait timeout did not notify session"; }
  # 10b-bis (#74 FM-2): deferred wake refused (rc 2, mid-turn target) -> retry
  # ONCE with --interrupt inside notify_session; wake must land, no "wake
  # FAILED" stderr, exactly 2 verb calls with --interrupt on the second.
  cat > "$SD/notify-flaky" <<'NSTUB2'
#!/usr/bin/env bash
echo "$*" >> "${FLAKY_LOG:?}"
if [ -f "${FLAKY_LOG}.count" ]; then N="$(cat "${FLAKY_LOG}.count")"; else N=0; fi
N=$((N+1)); printf '%s' "$N" > "${FLAKY_LOG}.count"
[ "$N" -le 1 ] && exit 3
exit 0
NSTUB2
  chmod +x "$SD/notify-flaky"
  export FLAKY_LOG="$T/notify-flaky.log"; : > "$FLAKY_LOG"; rm -f "$FLAKY_LOG.count"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_NOFANOUT=1 OC_DEPLOY_POLL_INTERVAL=0 OC_DEPLOY_NOTIFY="$SD/notify-flaky" \
    "$STATUS_BIN" poll --wait 1 --notify-session aaaaaaaa-1111-2222-3333-444444444444 2>&1)"; rc=$?
  check_rc "poll-flaky-wake-rc" $rc 5
  case "$out" in *"wake FAILED"*) fail=$((fail+1)); echo "SELFTEST FAIL: refused wake not recovered by --interrupt retry";; *) pass=$((pass+1));; esac
  [ "$(wc -l < "$FLAKY_LOG")" -eq 2 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: expected exactly 2 verb calls (refusal + interrupt retry), got $(wc -l < "$FLAKY_LOG")"; }
  [ "$(sed -n 2p "$FLAKY_LOG" | grep -c -- '--interrupt')" -eq 1 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: second verb call lacks --interrupt"; }
  # 10c. C-#2: --wait 0 keeps the classic single-pass "nothing to do" rc 0
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_NOFANOUT=1 "$STATUS_BIN" poll --wait 0 2>&1)"; rc=$?
  check_rc "poll-wait0-rc" $rc 0
  check_has "poll-wait0-noop" "$out" "nothing to do"
  # 10e. #63 (v0.4.79): stale FIRST run skipped, older decodable run wins
  out="$(OC_TEST_STALE_FIRST=1 OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_NOFANOUT=1 "$STATUS_BIN" poll --wait 0 2>&1)"; rc=$?
  check_rc "poll-stale-first-rc" $rc 0
  check_has "poll-stale-skip-note" "$out" "skip run 999"
  check_has "poll-stale-picks-111" "$out" "nothing to do: aaaaaaaa"
  # 10f. #63 family (v0.4.79): fanout decode-fail -> rc 3, marked, idempotent on retry
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$FANOUT_BIN" fanout --run 998 2>&1)"; rc=$?
  check_rc "fanout-decode-fail-rc" $rc 3
  # (#932 criterion 2, half A) The GENUINELY-undecodable run must read as a fact
  # about the RUN: rc 3, marked, and the text must NOT mention the decoder library
  # (10f-ter is the other half — a missing library is rc 2 and says so). Asserting
  # the absence of the library token here is what makes the pair discriminate: if
  # a future edit let the rc-3 arm mention oc-embed.sh again, an operator could no
  # longer tell "restore your checkout" from "this run carries no sha".
  check_has "fanout-decode-fail-says-run" "$out" "no job name decodes"
  case "$out" in *oc-embed.sh*) fail=$((fail+1)); echo "SELFTEST FAIL: #932 criterion 2 -- the undecodable-RUN arm names the decoder library, so its text no longer differs from the missing-library arm";; *) pass=$((pass+1));; esac
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$FANOUT_BIN" fanout --run 998 2>&1)"; rc=$?
  check_rc "fanout-998-retry-rc" $rc 0
  check_has "fanout-998-retry-idempotent" "$out" "reason=done"
  # 10f-bis. #84: an UNREADABLE jobs list is TRANSIENT — rc 3 unchanged (the
  # contract's fan-out-infrastructure code) but NOT marked, so the next scan
  # retries instead of the range's attribution being buried forever.
  # The pair with 10f IS the assertion: 998 was READ and carries no sha
  # (permanent -> marked); 997 could not be READ (transient -> unmarked).
  # Without 10f still passing, "never marks" would pass vacuously.
  : > "$T/gh84.log"
  out="$(GH_LOG="$T/gh84.log" OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$FANOUT_BIN" fanout --run 997 2>&1)"; rc=$?
  check_rc "fanout-unreadable-rc" $rc 3
  check_has "fanout-unreadable-note" "$out" "cannot READ the jobs list"
  if jq -e '.runs["997"]' "$SD/fanout.state" >/dev/null 2>&1; then
    fail=$((fail+1)); echo "SELFTEST FAIL: #84 an unreadable jobs list was MARKED done — a gh blip became a permanent, silent loss of attribution"
  else
    pass=$((pass+1))
  fi
  n1="$(grep -c 'actions/runs/997/jobs' "$T/gh84.log" 2>/dev/null || true)"
  out="$(GH_LOG="$T/gh84.log" OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$FANOUT_BIN" fanout --run 997 2>&1)"; rc=$?
  check_rc "fanout-unreadable-retry-rc" $rc 3
  n2="$(grep -c 'actions/runs/997/jobs' "$T/gh84.log" 2>/dev/null || true)"
  [ "${n2:-0}" -gt "${n1:-0}" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #84 the retry did not re-read the jobs list (n1=${n1:-0} n2=${n2:-0}) — it was answered idempotent"; }
  # 10f-ter. (#932 criterion 1 + criterion 2 half B) A MISSING lib/oc-embed.sh is
  # a fault of THIS BOX, not a statement about the run. Before the guard, the bare
  # `[ -f ] && source` left oc_decode_job_sha_any UNDEFINED, the `|| continue` at
  # the decode loop ate the rc 127, and run_built_sha returned 3 — PERMANENT "the
  # jobs list was READ and carries no sha" — so fanout MARKED the run and its
  # attribution was lost with no diagnostic naming the library.
  # The pair with 10f IS the assertion (criterion 2): 998 was READ and carries no
  # sha -> rc 3, marked, text about the RUN; a missing decoder -> rc 2, NOT marked,
  # text naming the CHECKOUT. Different rc AND different text, asserted from both
  # sides. Run 995 is used, not 998, because 10f already marked 998 and the
  # idempotence guard would answer first.
  local ND="$T/noembed"
  mkdir -p "$ND/tools/lib" "$ND/tools/ship"
  # #168 cut 5: the sandbox needs the stage tools and the shared body, not a
  # dispatcher — the child below IS oc-fanout, the tool that owns the decoder
  # call. oc-embed.sh is the ONE library deliberately left out of this tree, so
  # a missing decoder stays the only difference between it and the real tree.
  cp "$OC_TOOLS_DIR"/ship/oc-build "$OC_TOOLS_DIR"/ship/oc-swap \
     "$OC_TOOLS_DIR"/ship/oc-fanout "$OC_TOOLS_DIR"/ship/oc-status "$ND/tools/ship/"
  cp "$OC_TOOLS_DIR/lib/oc-deploy-lib.sh" "$ND/tools/lib/" 2>/dev/null || true
  # #284: oc-deploy-lib.sh now sources this for oc_priority_apply, so the
  # sandbox must carry it or the stage tools would die at source time. Copied
  # explicitly rather than by glob: this fixture is a deliberate SUBSET of the
  # real tree (oc-embed.sh is left out on purpose), and a glob would silently
  # widen it and weaken the #932 legs that depend on the subset.
  cp "$OC_TOOLS_DIR/lib/oc-priority.sh" "$ND/tools/lib/" 2>/dev/null || true
  cp "$OC_TOOLS_DIR/lib/oc-log.sh" "$ND/tools/lib/" 2>/dev/null || true
  cp "$OC_TOOLS_DIR/lib/oc-notify.sh" "$ND/tools/lib/" 2>/dev/null || true
  # The GH_LOG assertion below is what pins the ORDERING: the guard must answer
  # BEFORE any DECODER-NEEDING call, so a network blip cannot be reported as the
  # cause while the broken checkout goes unnamed. The run-metadata fetch is allowed
  # (it is what tells us success-vs-red, and red needs no decoder); the /jobs fetch
  # is not, because that is the first call oc_decode_job_sha_any is needed for.
  : > "$T/gh995.log"
  out="$(GH_LOG="$T/gh995.log" OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$ND/tools/ship/oc-fanout" fanout --run 995 2>&1)"; rc=$?
  check_rc "fanout-noembed-rc" $rc 2
  check_has "fanout-noembed-names-lib" "$out" "oc-embed.sh"
  check_has "fanout-noembed-not-an-absent-sha" "$out" "NOT marked done"
  check_has "fanout-noembed-names-checkout" "$out" "broken LOCAL TOOL TREE"
  check_has "fanout-noembed-escape-hatch" "$out" "OC_DEPLOY_ENV=missing-embed-lib"
  if grep -q '/jobs' "$T/gh995.log" 2>/dev/null; then
    fail=$((fail+1)); echo "SELFTEST FAIL: #932 the missing-library guard ran AFTER the jobs fetch — a network blip would be reported as the cause and the broken checkout would go unnamed"
  else
    pass=$((pass+1))
  fi
  case "$out" in *"no job name decodes"*) fail=$((fail+1)); echo "SELFTEST FAIL: #932 criterion 2 -- the missing-library arm uses the undecodable-RUN phrasing, so rc 2 and rc 3 no longer differ in text";; *) pass=$((pass+1));; esac
  if jq -e '.runs["995"]' "$SD/fanout.state" >/dev/null 2>&1; then
    fail=$((fail+1)); echo "SELFTEST FAIL: #932 a missing decoder MARKED the run done — a box fault became a permanent loss of attribution"
  else
    pass=$((pass+1))
  fi
  # 10f-quater. (#932 criterion 3) A MISSING oc-notify.sh is the SAME defect one
  # line below the embed lib, and the worse half: notify_session returned the
  # shell's rc 127 for an undefined command, `_notify_reason` had no arm for 127 so
  # the journal carried `reason:"unknown", verb_rc:127` -- an UNDECLARED code in a
  # durable record -- and `_notify_retryable 127` answered RETRYABLE, so the fan-out
  # spent its ENTIRE NOTIFY_RETRY_BUDGET (180 s default) re-sending through a library
  # that cannot appear mid-run. The guard is asserted IN-PROCESS because that is
  # where it lives; the child-process sourcing path is covered by 10f-ter above.
  # Control: assert the library IS resolvable in this environment, so rc 4 can only
  # have come from the _OC_NOTIFY_MISSING flag and not from a genuinely absent lib
  # (a call with the flag clear is NOT the control -- NOTIFY_CMD defaults to the real
  # `opencrabs` CLI, so that call would fire an actual notify).
  local _saved_nm="${_OC_NOTIFY_MISSING:-0}" _saved_dry="${DRYRUN:-0}"
  DRYRUN=0; _OC_NOTIFY_MISSING=1
  out="$(notify_session aaaaaaaa-1111-2222-3333-444444444444 "selftest title" "selftest body" 2>&1)"; rc=$?
  _OC_NOTIFY_MISSING="$_saved_nm"; DRYRUN="$_saved_dry"
  check_rc "notify-nolib-rc" $rc 4
  check_has "notify-nolib-names-lib" "$out" "oc-notify.sh"
  # VACUITY CONTROL for the line above (the prose promised one; without it the arm
  # passes for the WRONG reason when the library is genuinely absent, since rc 4
  # would then come from the `! command -v` clause rather than the flag).
  command -v oc_notify_session >/dev/null 2>&1 && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #932 vacuity control -- oc_notify_session ABSENT here, so notify-nolib-rc cannot discriminate a missing library from a missing flag"; }
  # The glob must be ANCHORED to a token. A bare `*127*` matched a digit run inside
  # a mktemp path ($OC_TOOLS_DIR is e.g. /tmp/criterion-tree-65j127zo, and
  # _OC_NOTIFY_LIB embeds it), so the arm failed for a reason that has nothing to
  # do with the defect it names -- a test that lies in the SAFE direction still lies.
  case "$out" in
    *"rc 127"*|*"rc=127"*|*"verb_rc:127"*) fail=$((fail+1)); echo "SELFTEST FAIL: #932 the missing-notify diagnostic leaked rc 127 -- an undeclared code in a durable record";;
    *) pass=$((pass+1));;
  esac
  # the retry loop must not run for this cause: assert the budget gate names it
  grep -q '_OC_NOTIFY_MISSING:-0}" != 1' "$SRC_FANOUT" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #932 notify_one can still burn the retry budget on a missing library"; }
  # 10g. #72: gates-FIRST job ordering with the bare-sha gates name
  #      (`ORDER gates (<40-hex>)`, no comma) at jobs[0] and the build job at
  #      jobs[1] — the GREEN run is FOUND (built sha decoded), never skipped
  out="$(OC_TEST_GATES_FIRST=1 OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_NOFANOUT=1 "$STATUS_BIN" poll --wait 0 2>&1)"; rc=$?
  check_rc "poll-gates-first-rc" $rc 0
  check_has "poll-gates-first-found" "$out" "built sha=dddddddddddddddddddddddddddddddddddddddd"
  check_has "poll-gates-first-run-id" "$out" "run=334"
  case "$out" in *"skip run 334"*) fail=$((fail+1)); echo "SELFTEST FAIL: poll-gates-first wrongly skipped run 334";; *) pass=$((pass+1));; esac
  # 10d. C-#2: handoff wakes --notify-session
  rm -f "$SD/deployed.sha"
  : > "$T/notify.log"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_DEPLOY_NOFANOUT=1 OC_SWAP_INFLIGHT_LISTER=/bin/true OC_SWAP_LAUNCH="$SD/launch" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$STATUS_BIN" poll --execute --notify-session aaaaaaaa-1111-2222-3333-444444444444 2>&1)"; rc=$?
  check_rc "poll-wait-handoff-rc" $rc 0
  grep -q "HANDOFF" "$T/notify.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: handoff did not notify session"; }
  : > "$T/notify.log"   # drill case 11 asserts a CLEAN notify log — restore it
  # 11. swap-execute DRILL in sandbox: full auto-swap->backup->install->marker->
  #     restart->post-verify-FAIL->rollback->re-verify->stamp chain, no bounce
  printf 'v1-fake-binary' > "$T/bin/oc-fake"; chmod +x "$T/bin/oc-fake"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD/workers-ledger.json"
  echo prev > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_TARGET="$T/bin/oc-fake" \
    OC_SWAP_BACKUP_DIR="$SD/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_A2A_URL="" \
    OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_DEPLOY_NOTIFY="$SD/notify" \
    "$SWAP_BIN" swap-execute --sha aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
    --run 111 --features telegram --drill 2>&1)"; rc=$?
  check_rc "drill-rc" $rc 0
  check_has "drill-verdict" "$out" "DRILL COMPLETE"
  [ ! -s "$NOTIFY_LOG" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: drill performed verb calls"; }
  local JFILES; JFILES="$(ls "$SD/oc-deploy/journal/" 2>/dev/null | grep -c '^swap-')"
  [ "$JFILES" -ge 1 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no drill journal file"; }
  local JL; JL="$(ls "$SD/oc-deploy/journal/"swap-* | head -1)"
  local st; for st in auto-swap backup verify install seal marker-write restart post-verify rollback receipt; do
    grep -q "\"step\":\"$st\"" "$JL" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: journal missing step $st"; }
  done
  [ "$(cat "$SD/deployed.sha")" = "prev" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: deployed.sha not restored after rollback"; }
  jq -e '[.events[] | select(.kind=="swap-result")] | length == 1' "$SD/workers-ledger.json" >/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no swap-result ledger stamp"; }
  grep -lq "v1-fake-binary" "$SD/backups/"* 2>/dev/null && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: backup file missing/wrong content"; }
  # 11b. F-H1: forced failed-restore branch — journal records rollback rc=1
  #      with restore_failed:true, ledger stamps ROLLBACK-FAILED (never a
  #      false ROLLED_BACK). OC_SWAP_ROLLBACK_FAIL=1 is a test-only hook.
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD/workers-ledger.json"
  echo prev > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_TARGET="$T/bin/oc-fake" \
    OC_SWAP_BACKUP_DIR="$SD/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_A2A_URL="" \
    OC_SWAP_ROLLBACK_FAIL=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_DEPLOY_NOTIFY="$SD/notify" \
    "$SWAP_BIN" swap-execute --sha aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
    --run 113 --features telegram --drill 2>&1)"; rc=$?
  check_rc "drill-rollbackfail-rc" $rc 0
  check_has "drill-rollbackfail-echo" "$out" "MANUAL RECOVERY REQUIRED"
  local JLB; JLB="$(ls -t "$SD/oc-deploy/journal/"swap-* | head -1)"
  grep -q '"step":"rollback","exit":1' "$JLB" && grep -q 'restore_failed' "$JLB" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: failed restore not journaled truthfully (rc=1 + restore_failed)"; }
  grep -q 'ROLLBACK-FAILED' "$SD/workers-ledger.json" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: ledger did not stamp ROLLBACK-FAILED"; }
  # 11c. BACKUP RETENTION (#497) — asserted at the FUNCTION level here and by a
  #      real drill below. The RULES live with prune_binary_backups(); what is
  #      test-specific: the fixture gives the NEWEST name the OLDEST mtime,
  #      which is the live shape `cp -p` produces.
  #      MUTATION KILL: swap `sort -r` for `ls -1t` (mtime order) and the
  #      "fresh backup survived" assertion fails; drop the grep and the foreign
  #      file is deleted.
  local SD7="$T/state7"; mkdir -p "$SD7/backups"
  local _n
  for _n in 01 02 03 04; do
    echo "old$_n" > "$SD7/backups/opencrabs-2026090${_n:1}-1200${_n}-pre-aaaaaa$_n"
  done
  # newest NAME, oldest mtime -> the trap
  touch -t 202001010000 "$SD7/backups/opencrabs-20260904-120004-pre-aaaaaa04"
  touch -t 202601010000 "$SD7/backups/opencrabs-20260901-120001-pre-aaaaaa01"
  echo keep > "$SD7/backups/hand-made-copy"
  local _JF7="$T/state7/journal.jsonl"; : > "$_JF7"
  (
    BACKUP_DIR="$SD7/backups" BAK_KEEP=2 JF="$_JF7" SEQ=0
    prune_binary_backups "$SD7/backups/opencrabs-20260904-120004-pre-aaaaaa04"
  ) >/dev/null 2>&1
  local _survivors; _survivors="$(ls -1 "$SD7/backups" | sort | tr '\n' ' ')"
  case "$_survivors" in
    *"pre-aaaaaa01"*) fail=$((fail+1)); echo "SELFTEST FAIL: prune kept the OLDEST name (mtime ordering?): $_survivors" ;;
    *) pass=$((pass+1)) ;;
  esac
  case "$_survivors" in
    *"pre-aaaaaa04"*) pass=$((pass+1)) ;;   # the live rollback point (oldest mtime!)
    *) fail=$((fail+1)); echo "SELFTEST FAIL: prune deleted the NEWEST-NAME backup: $_survivors" ;;
  esac
  case "$_survivors" in
    *"hand-made-copy"*) pass=$((pass+1)) ;;
    *) fail=$((fail+1)); echo "SELFTEST FAIL: prune deleted a FOREIGN file: $_survivors" ;;
  esac
  [ "$(ls -1 "$SD7/backups" | grep -cE '^opencrabs-[0-9]{8}-[0-9]{6}-pre-')" = "2" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: prune did not land on exactly 2 kept: $_survivors"; }
  grep -q '"step":"backup-prune"' "$_JF7" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: prune not journaled"; }
  # A no-op must stay SILENT: at or below the keep count nothing is removed and
  # nothing is journalled (a prune that reports on every healthy swap is noise).
  local _JF7b="$T/state7/journal2.jsonl"; : > "$_JF7b"
  ( BACKUP_DIR="$SD7/backups" BAK_KEEP=9 JF="$_JF7b" SEQ=0 prune_binary_backups "" ) >/dev/null 2>&1
  [ -s "$_JF7b" ] && { fail=$((fail+1)); echo "SELFTEST FAIL: prune journalled a no-op"; } || pass=$((pass+1))
  # A BAD KEEP VALUE must not read as "prune everything".
  local _JF7c="$T/state7/journal3.jsonl"; : > "$_JF7c"
  ( BACKUP_DIR="$SD7/backups" BAK_KEEP="abc" JF="$_JF7c" SEQ=0 prune_binary_backups "" ) >/dev/null 2>&1
  [ "$(ls -1 "$SD7/backups" | grep -cE '^opencrabs-[0-9]{8}-[0-9]{6}-pre-')" = "2" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: a non-numeric BAK_KEEP pruned anyway"; }

  # 13. swap-execute below S2 -> exit 4 (stage gate)
  printf '{"meta":{"oc_deploy_stage":"S1"}}' > "$SD/workers-ledger.json"
  OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_TARGET="$T/bin/oc-fake" \
    "$SWAP_BIN" swap-execute --sha bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb \
    --run 111 --drill >/dev/null 2>&1; check_rc "swap-stage-gate" $? 4
  # 13b. double-execution guard: deployed.sha == --sha -> exit 2, no install
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD/workers-ledger.json"
  printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' > "$SD/deployed.sha"
  printf 'v1-fake-binary' > "$T/bin/oc-fake"
  OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_TARGET="$T/bin/oc-fake" \
    OC_SWAP_BACKUP_DIR="$SD/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_A2A_URL="" \
    "$SWAP_BIN" swap-execute --sha aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
    --run 112 --features telegram --drill >/dev/null 2>&1
  check_rc "swap-double-guard" $? 2
  [ "$(cat "$SD/deployed.sha")" = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: guard ran past marker read"; }
  [ "$(cat "$T/bin/oc-fake")" = "v1-fake-binary" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: guard did not prevent install"; }
  # 14. watchdog: CLEAN when fork main tip == deployed.sha
  local WTIP; WTIP="$(git -C "$T/remote.git" rev-parse main)"
  printf '%s\n' "$WTIP" > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" "$STATUS_BIN" watch 2>&1)"; rc=$?
  check_rc "watch-clean-rc" $rc 0
  check_has "watch-clean-line" "$out" "WATCH-CLEAN"
  # 15. watchdog: ALERT on a stray commit pushed outside the pipeline
  git -C "$T/repo" fetch -q "$T/remote.git" main
  git -C "$T/repo" checkout -qB watchtest FETCH_HEAD
  echo stray > "$T/repo/f-stray"; git -C "$T/repo" add f-stray; git -C "$T/repo" commit -qm stray
  git -C "$T/repo" push -q "$T/remote.git" HEAD:refs/heads/main
  # 20. status subcommand: read-only deployment / daemon summary
  # #404: the fixture is the REAL writer schema — oc-swap's seq-7 marker write
  # (tools/ship/oc-swap:961-967) emits exactly {sha, run_id, artifact_sha256,
  # features, swapped_at, auth, prev_sha}. The old fixture here was a schema the
  # writer NEVER produces (`ts`, `stage`, `target_host`), so it agreed with the
  # reader's identical mistakes and the pair stayed green while a real meta
  # rendered "Timestamp: unknown" and two invented fields.
  _st_meta="$(printf '{"sha":"1111111111111111111111111111111111111111","run_id":999,"artifact_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","features":"telegram,code-graph","swapped_at":"2026-09-11T12:00:00Z","auth":"auto-swap","prev_sha":"none"}\n')"
  printf '%s' "$_st_meta" > "$SD/deployed.meta.json"
  printf '1111111111111111111111111111111111111111\n' > "$SD/deployed.sha"
  # the swap journal the LAST SWAP block reads (jline schema {ts,seq,step,exit},
  # tools/lib/oc-deploy-lib.sh:374-381). status_run picks the newest swap-*.jsonl.
  mkdir -p "$SD/oc-deploy/journal"
  _st_jf="$SD/oc-deploy/journal/swap-1111-1757592000-4242.jsonl"
  printf '%s\n' '{"ts":"2026-09-11T11:59:00Z","seq":16,"step":"seal","exit":0}' \
                '{"ts":"2026-09-11T12:00:00Z","seq":17,"step":"publish","exit":0}' > "$_st_jf"
  # `ls -t` picks the newest mtime: the drill legs above wrote their own swap-*
  # journals in this same second, so pin this one into the future to make the
  # selection deterministic instead of a same-second tie.
  touch -t 203001010000 "$_st_jf"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-text-rc" $rc 0
  check_has "status-text-sha" "$out" "Deployed SHA:    1111111111111111111111111111111111111111"

  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_rc "status-json-rc" $rc 0
  check_has "status-json-sha" "$out" '"sha": "1111111111111111111111111111111111111111"'
  check_has "status-json-features" "$out" '"features": "telegram,code-graph"'
  # #470: the status daemon PID must come from the ops unit, never from
  # `pgrep | head -1` — three daemons share this box and head -1 picks by PID
  # order, so the tool reported another profile's daemon and its uptime.
  # A stub PID_CMD makes the assertion deterministic on any host: whatever the
  # stub prints is what `status` must report, regardless of what is running.
  # The stub PID must be ALIVE (this shell) — the emitter only prints the PID
  # line when the process exists, and a dead stub would read as "stopped".
  _st_live_pid=$$
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_PID_CMD="echo $_st_live_pid" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-pid-source-rc" $rc 0
  check_has "status-pid-from-unit" "$out" "  PID:             $_st_live_pid"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_PID_CMD="echo $_st_live_pid" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_rc "status-json-pid-source-rc" $rc 0
  check_has "status-json-pid-from-unit" "$out" "\"pid\": $_st_live_pid"
  # An inactive unit reports MainPID=0, and `kill -0 0` SUCCEEDS (it targets
  # the caller's own process group) — so an unguarded PID 0 would render as
  # "running" with a garbage uptime. This must read as stopped/null.
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_PID_CMD="echo 0" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-pid-zero-rc" $rc 0
  check_has "status-pid-zero-stopped" "$out" "  Status:          stopped"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_SWAP_PID_CMD="echo 0" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_has "status-json-pid-zero-null" "$out" '"pid": null'

  # 20c. #404 — the reader must match the REAL writer schema, not a schema
  # nobody writes. Three arms, each pinning one field the old reader got wrong:
  #   B1 the timestamp: the writer emits `swapped_at` (oc-swap:961-967); the
  #      reader asked for `.ts` and printed "Timestamp: unknown" for a value it
  #      had. The fixture meta above is the real shape, so this is the real path.
  #   B2 the journal verdict: jline emits {ts,seq,step,exit} (oc-deploy-lib:374);
  #      the reader asked for `.status`, which no journal line ever carries, so
  #      the verdict column was blank on every real journal.
  #   B3 no invented fields: `target_host` has ZERO writers in tools/ and `stage`
  #      is never written to the meta (the stage column comes from stage()), so
  #      both must be gone from the JSON and the human block.
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-b1-rc" $rc 0
  check_has "status-b1-timestamp-swapped_at" "$out" "Timestamp:       2026-09-11T12:00:00Z"
  check_lacks "status-b1-timestamp-not-unknown" "$out" "Timestamp:       unknown"
  check_has "status-b1-verdict-ok" "$out" "publish / ok"
  check_lacks "status-b1-verdict-not-blank" "$out" "publish / unknown"
  check_lacks "status-b3-no-target-host-human" "$out" "Target Host"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_rc "status-b1-json-rc" $rc 0
  check_has "status-b1-json-swapped_at" "$out" '"swapped_at": "2026-09-11T12:00:00Z"'
  check_lacks "status-b1-json-no-ts-key" "$out" '"ts": "2026-09-11T12:00:00Z"'
  check_has "status-b2-json-verdict-ok" "$out" '"verdict": "ok"'
  check_lacks "status-b3-no-target-host-json" "$out" '"target_host"'
  # B2b: a NON-ZERO journal exit must read as `exit=<n>`, not as `ok` — a
  # verdict that collapses both to one word is the confident-zero shape.
  _st_jf_bad="$SD/oc-deploy/journal/swap-1111-1757592001-4243.jsonl"
  printf '%s\n' '{"ts":"2026-09-11T12:05:00Z","seq":18,"step":"post-verify","exit":7}' > "$_st_jf_bad"
  touch -t 203001020000 "$_st_jf_bad"   # newer than $_st_jf — status_run picks via `ls -t`
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-b2b-rc" $rc 0
  check_has "status-b2b-verdict-exit" "$out" "post-verify / exit=7"
  check_lacks "status-b2b-not-ok" "$out" "post-verify / ok"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_has "status-b2b-json-verdict-exit" "$out" '"verdict": "exit=7"'
  rm -f "$_st_jf_bad"

  # 20d. MUTATION CONTROLS for B1 and B2. A green arm that no plausible
  # regression can redden is decoration: these two copies of the reader revert
  # exactly ONE read each, and the arm it targets must go red.
  #   M1: `swapped_at` -> `.ts` (the pre-#404 read) => Timestamp: unknown again.
  #   M2: the `.exit` read -> `.status` (the pre-#404 read) => verdict unknown.
  _neuter404a="$OC_TOOLS_DIR/ship/.oc-status-neuter404a-$$"
  sed 's|\.swapped_at // empty|.ts // empty|' "$STATUS_BIN" > "$_neuter404a" 2>/dev/null || true
  chmod +x "$_neuter404a"
  if cmp -s "$STATUS_BIN" "$_neuter404a"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 404-m1 the sed matched NOTHING (the B1 mutation control is vacuous)"
  else
    out="$(OC_DEPLOY_STATE_DIR="$SD" "$_neuter404a" status 2>&1)"; rc=$?
    check_rc "404-m1-rc" $rc 0
    check_has "404-m1-B1-reddens" "$out" "Timestamp:       unknown"
    check_lacks "404-m1-timestamp-gone" "$out" "Timestamp:       2026-09-11T12:00:00Z"
  fi
  rm -f "$_neuter404a"

  _neuter404b="$OC_TOOLS_DIR/ship/.oc-status-neuter404b-$$"
  sed 's@if has("exit") and \.exit != null then (\.exit|tostring) else empty end@.status // empty@' \
    "$STATUS_BIN" > "$_neuter404b" 2>/dev/null || true
  chmod +x "$_neuter404b"
  if cmp -s "$STATUS_BIN" "$_neuter404b"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 404-m2 the sed matched NOTHING (the B2 mutation control is vacuous)"
  else
    out="$(OC_DEPLOY_STATE_DIR="$SD" "$_neuter404b" status 2>&1)"; rc=$?
    check_rc "404-m2-rc" $rc 0
    check_has "404-m2-B2-reddens" "$out" "publish / unknown"
    check_lacks "404-m2-verdict-gone" "$out" "publish / ok"
  fi
  rm -f "$_neuter404b"

  # 20e. #404 defect A — the `verified` STATE ON THE MARKER. The seq-7 write
  # (oc-swap:961-974) now records `"verified":false`, because the marker is
  # written BEFORE post-verify can run (deliberate: it closes the 03:11Z crash
  # gap). The non-drill GREEN path flips it to true after post-verify. Three
  # reader states, and each has an arm here because they are three DIFFERENT
  # facts a reader must not collapse:
  #   A1 verified:false -> the human line SAYS UNVERIFIED, JSON is false. A
  #      reader that prints the sha alone reports a swap in flight as done.
  #   A4 key ABSENT (a pre-#404 meta) -> true: legacy metas were only ever
  #      written complete, and reading them as unverified would strand every
  #      deployment that predates the field.
  #   meta absent -> null: the sha fell back to deployed.sha, so there is no
  #      verified state to report (and rc 1, the unswapped contract).
  _st_meta_unv="$(printf '{"sha":"1111111111111111111111111111111111111111","run_id":999,"artifact_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","features":"telegram,code-graph","swapped_at":"2026-09-11T12:00:00Z","auth":"auto-swap","prev_sha":"none","verified":false}\n')"
  printf '%s' "$_st_meta_unv" > "$SD/deployed.meta.json"
  printf '1111111111111111111111111111111111111111\n' > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "404-a1-human-rc" $rc 0
  check_has "404-a1-human-says-unverified" "$out" "UNVERIFIED — swap in flight, post-verify pending"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_rc "404-a1-json-rc" $rc 0
  check_has "404-a1-json-verified-false" "$out" '"verified": false'
  check_lacks "404-a1-json-not-true" "$out" '"verified": true'
  # A4: the LEGACY meta (no `verified` key) must read TRUE — a compat rule, not
  # a guess: no pre-#404 writer ever emitted a half-state.
  printf '%s' "$_st_meta" > "$SD/deployed.meta.json"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "404-a4-human-rc" $rc 0
  check_lacks "404-a4-legacy-not-unverified" "$out" "UNVERIFIED"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_rc "404-a4-json-rc" $rc 0
  check_has "404-a4-legacy-reads-true" "$out" '"verified": true'
  # meta absent: the sha comes off deployed.sha alone, so no verified state
  # exists — null, never a fabricated true.
  rm -f "$SD/deployed.meta.json"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status --json 2>&1)"; rc=$?
  check_rc "404-a4b-meta-absent-rc" $rc 1
  check_has "404-a4b-meta-absent-null" "$out" '"verified": null'
  # MUTATION CONTROL: neuter the verified read (always "true") => A1 reddens.
  _neuter404c="$OC_TOOLS_DIR/ship/.oc-status-neuter404c-$$"
  sed 's@if has("verified") and \.verified != null then (\.verified|tostring) else "true" end@"true"@' \
    "$STATUS_BIN" > "$_neuter404c" 2>/dev/null || true
  chmod +x "$_neuter404c"
  printf '%s' "$_st_meta_unv" > "$SD/deployed.meta.json"
  printf '1111111111111111111111111111111111111111\n' > "$SD/deployed.sha"
  if cmp -s "$STATUS_BIN" "$_neuter404c"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 404-m3 the sed matched NOTHING (the A1 mutation control is vacuous)"
  else
    out="$(OC_DEPLOY_STATE_DIR="$SD" "$_neuter404c" status 2>&1)"; rc=$?
    check_rc "404-m3-rc" $rc 0
    check_lacks "404-m3-A1-reddens" "$out" "UNVERIFIED"
  fi
  rm -f "$_neuter404c"
  # restore the matching pair the later legs read
  printf '%s' "$_st_meta" > "$SD/deployed.meta.json"
  printf '1111111111111111111111111111111111111111\n' > "$SD/deployed.sha"

  # 20f. #404 A3 — a DRILL never flips the marker. The drill path dies at the
  # drill-anomaly arm / rolls back, and the rollback restores the PRE-swap meta
  # from state-backup (oc-swap:1215-1216), so a planted pre-swap meta must come
  # out BYTE-IDENTICAL: not flipped, not rewritten, and still naming the
  # previous sha. Without this arm a flip placed above the drill branch would
  # leave a drill claiming it verified a swap it deliberately undid.
  local SD404A3="$T/state404a3"
  rm -rf "$SD404A3"; mkdir -p "$SD404A3/backups"
  printf 'v1-fake-binary' > "$T/bin/oc-fake"; chmod +x "$T/bin/oc-fake"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD404A3/workers-ledger.json"
  printf 'prev\n' > "$SD404A3/deployed.sha"
  printf '{"sha":"prev","run_id":41,"artifact_sha256":"aa","features":"telegram","swapped_at":"2026-09-01T00:00:00Z","auth":"auto-swap","prev_sha":"old","verified":true,"verified_at":"2026-09-01T00:00:05Z"}\n' \
    > "$SD404A3/deployed.meta.json"
  cp -p "$SD404A3/deployed.meta.json" "$T/state404a3-meta-before"
  out="$(OC_DEPLOY_STATE_DIR="$SD404A3" OC_SWAP_TARGET="$T/bin/oc-fake" \
    OC_SWAP_BACKUP_DIR="$SD404A3/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_A2A_URL="" \
    OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_DEPLOY_NOTIFY="$SD/notify" \
    "$SWAP_BIN" swap-execute --sha aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
    --run 114 --features telegram --drill 2>&1)"; rc=$?
  check_rc "404-a3-drill-rc" $rc 0
  check_has "404-a3-drill-complete" "$out" "DRILL COMPLETE"
  if cmp -s "$T/state404a3-meta-before" "$SD404A3/deployed.meta.json"; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: 404-a3 drill did NOT restore the pre-swap meta byte-for-byte (flipped or rewritten?): $(cat "$SD404A3/deployed.meta.json" 2>/dev/null)"
  fi
  jq -e '.sha == "prev" and .verified == true and (.verified_at == "2026-09-01T00:00:05Z")' \
    "$SD404A3/deployed.meta.json" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 404-a3 drill left a meta that is not the pre-swap one (sha/verified/verified_at drifted)"; }
  # the drill's own journal must carry NO verify-flip row: the flip belongs to
  # the non-drill GREEN path alone.
  local _jf404a3; _jf404a3="$(ls -t "$SD404A3/oc-deploy/journal/"swap-*.jsonl 2>/dev/null | head -1 || true)"
  if [ -n "$_jf404a3" ] && grep -q '"step":"marker-verify-flip"' "$_jf404a3" 2>/dev/null; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 404-a3 a DRILL journaled marker-verify-flip — the flip must never run on a drill"
  else
    pass=$((pass+1))
  fi

  # 20b. #746: the documented rc 1 was UNREACHABLE — status_run() ended in an
  # unconditional `return 0`, so `oc-deploy status || handle-mismatch` could
  # never fire. Four discriminating legs: a marker/meta sha DISAGREEMENT (a
  # half-written swap), a record that exists ALONE in either direction (a
  # deployment no swap ever completed), NEITHER (nothing deployed -> nothing
  # to contradict -> rc 0), and the usage error (rc 2). The rc-0 MATCHING pair
  # is the section-20 control above, so a leg that always returned 1 would
  # redden there.
  # #404: real writer shape (oc-swap:961-967) — no `ts`, no `stage`, no
  # `target_host`; the sha is the only field this leg needs.
  printf '{"sha":"2222222222222222222222222222222222222222","run_id":998,"artifact_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","features":"telegram","swapped_at":"2026-09-11T12:30:00Z","auth":"auto-swap","prev_sha":"none"}\n' > "$SD/deployed.meta.json"
  printf '3333333333333333333333333333333333333333\n' > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-mismatch-rc" $rc 1
  rm -f "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-unswapped-meta-only-rc" $rc 1
  rm -f "$SD/deployed.meta.json"
  printf '3333333333333333333333333333333333333333\n' > "$SD/deployed.sha"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-unswapped-marker-only-rc" $rc 1
  rm -f "$SD/deployed.sha" "$SD/deployed.meta.json"
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status 2>&1)"; rc=$?
  check_rc "status-nothing-deployed-rc" $rc 0
  out="$(OC_DEPLOY_STATE_DIR="$SD" "$STATUS_BIN" status --bogus 2>&1)"; rc=$?
  check_rc "status-unknown-arg-rc" $rc 2
  # restore the matching pair the later watch legs read
  printf '%s' "$_st_meta" > "$SD/deployed.meta.json"
  printf '1111111111111111111111111111111111111111\n' > "$SD/deployed.sha"

  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" OC_DEPLOY_GH="$SD/gh" "$STATUS_BIN" watch 2>&1)"; rc=$?
  check_rc "watch-alert-rc" $rc 2
  check_has "watch-alert-line" "$out" "WATCH-ALERT"
  grep -q "ALERT:stray" "$SD/oc-deploy-shadow.log" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no watch alert shadow row"; }
  # 16. watchdog: a sha this tool dispatched IS covered (shadow log)
  printf '2026-01-01T00:00:00Z\tship\t%s\ttelegram\tdispatched\tstage=S3\n' "$(git -C "$T/remote.git" rev-parse main)" >> "$SD/oc-deploy-shadow.log"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" "$STATUS_BIN" watch 2>&1)"; rc=$?
  check_rc "watch-covered-rc" $rc 0
  check_has "watch-covered-line" "$out" "WATCH-CLEAN"

  # 16b. `watch --with-delta` is RETIRED (#353) — and this leg is the reason the
  # retirement is not a silent no-op. The flag used to select `oc-upstream-delta`,
  # which did fork-vs-upstream set arithmetic against remote `adolfousier`: that
  # remote was REMOVED from /root/opencrabs/.git/config, so every production run
  # exited rc 3 with a WARN. The four stub legs here stayed GREEN through all of
  # it, because they injected `OC_DEPLOY_DELTA_TOOL` — a seam the production
  # default went around. A green suite over a dead leg is worse than no suite.
  #
  # The flag is therefore REFUSED, not ignored: accepting it and running a bare
  # tripwire would report "no delta" for a delta nobody measured, which is the
  # confident-zero shape. This is the ONLY leg: it fails the moment the refusal
  # is deleted, demoted to a no-op, or made to exit 0.
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" "$STATUS_BIN" watch --with-delta 2>&1)"; rc=$?
  check_rc "watch-with-delta-refused-rc" $rc 2
  check_has "watch-with-delta-refused-says-retired" "$out" "--with-delta is RETIRED (#353)"

  # 19. tripwire severity, now that `watch` is the tripwire ALONE (#353): a
  # SECOND stray commit on top of the covered tip still reads rc 2 and still
  # prints WATCH-ALERT. The delta assertions that used to live here went with
  # the leg — the tool they read is archived, and §16b above asserts the flag
  # is refused rather than run.
  git -C "$T/repo" fetch -q "$T/remote.git" main
  git -C "$T/repo" checkout -qB watchtest2 FETCH_HEAD
  git -C "$T/repo" commit -q --allow-empty -m "stray again"
  git -C "$T/repo" push -q "$T/remote.git" HEAD:refs/heads/main
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_REMOTE="$T/remote.git" OC_DEPLOY_GH="$SD/gh" "$STATUS_BIN" watch 2>&1)"; rc=$?
  check_rc "watch-trip-stray-rc" $rc 2
  check_has "watch-trip-stray-alert" "$out" "WATCH-ALERT"
  # 17. fanout GREEN leg (issue #24): deployed run -> one notify per session,
  #     dead uuid -> skip journal line; idempotent re-run is a no-op
  printf 'cccccccccccccccccccccccccccccccccccccccc\n' > "$SD/deployed.sha"
  printf '{"prev_sha":"0000000000000000000000000000000000000000","features":"telegram"}' > "$SD/deployed.meta.json"
  printf '#!/usr/bin/env bash\nprintf "aaaaaaaa-1111-2222-3333-444444444444\\t#99\\tabc1234\\nbbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb\\t-\\tdef5678\\n(unsigned)\\t-\\t9999999\\n"\n' > "$SD/tools/attrib-stub"
  chmod +x "$SD/tools/attrib-stub"
  : > "$NOTIFY_LOG"  # shim created in stubs section; cleared per-case
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 222 2>&1)"; rc=$?
  check_rc "fanout-green-rc" $rc 0
  check_has "fanout-green-counts" "$out" "notified=1 skipped=1"
  grep -q "aaaaaaaa-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: live uuid not notified"; }
  grep -q "bbbbbbbb-bbbb" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: dead uuid attempt missing"; }
  grep -q "(unsigned)" "$NOTIFY_LOG" && { fail=$((fail+1)); echo "SELFTEST FAIL: unsigned row notified"; } || pass=$((pass+1))
  # 17e-bis. (#375) THE GREEN BODY CARRIES ONLY WHAT THE LANE ACTS ON. Owner
  #      order 2026-12-11: deslop the fanout notifications. The prose had NO
  #      test, which is why it re-bloated with run ids, ranges, sender prefixes
  #      and `(issue #NN mechanical notify)` provenance tags the reader cannot
  #      use. These arms are the guard: a future re-bloat reds here.
  check_lacks "375-green-body-no-issue-tag" "$(cat "$NOTIFY_LOG")" "mechanical notify"
  check_lacks "375-green-body-no-run-id" "$(cat "$NOTIFY_LOG")" "run 222"
  check_lacks "375-green-body-no-sender-prefix" "$(cat "$NOTIFY_LOG")" "oc-fanout:"
  check_lacks "375-green-body-no-range" "$(cat "$NOTIFY_LOG")" "range "
  check_has "375-green-body-says-smoke" "$(cat "$NOTIFY_LOG")" "smoke-test your part"
  local FJ; FJ="$(ls "$SD/oc-deploy/journal/"fanout-222-*.jsonl 2>/dev/null | head -1)"
  [ -n "$FJ" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no fanout journal file"; }
  if [ -n "$FJ" ]; then
    # (#416) `fanout-start` is asserted HERE as the positive control for the
    # rename's other half: the run-start row KEEPS that name (rc 0), while the
    # three pre-terminal deaths moved to `fanout-warn`/`fanout-fail` — see 17e4.
    for st in fanout-start contributors notified skip fanout-end; do
      grep -q "\"step\":\"$st\"" "$FJ" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: fanout journal missing step $st"; }
    done
    grep -q '"reason":"dead"' "$FJ" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no skip reason=dead line"; }
  fi
  jq -e '.runs["222"].notified == 1' "$SD/fanout.state" >/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: fanout.state not marked"; }
  # 17b. idempotent re-run: no new notify calls
  local NL1; NL1="$(wc -l < "$NOTIFY_LOG")"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 222 2>&1)"; rc=$?
  check_rc "fanout-idempotent-rc" $rc 0
  check_has "fanout-idempotent-line" "$out" "reason=done"
  [ "$(wc -l < "$NOTIFY_LOG")" = "$NL1" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: re-run sent new notifies"; }
  # 17c. GREEN run not yet deployed -> noop, NOT marked done
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 333 2>&1)"; rc=$?
  check_rc "fanout-notdeployed-rc" $rc 0
  check_has "fanout-notdeployed-line" "$out" "not deployed yet"
  jq -e '.runs["333"]' "$SD/fanout.state" >/dev/null 2>&1 && { fail=$((fail+1)); echo "SELFTEST FAIL: not-deployed run marked done"; } || pass=$((pass+1))
  # 17d. non-terminal run -> rc 4
  OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" \
    "$FANOUT_BIN" fanout --run 444 >/dev/null 2>&1; check_rc "fanout-noterminal" $? 4
  # 17e. dry-run: counts but never calls the verb, never marks done
  local NL2; NL2="$(wc -l < "$NOTIFY_LOG")"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 555 --dry-run 2>&1)"; rc=$?
  check_rc "fanout-dry-rc" $rc 0
  check_has "fanout-dry-counts" "$out" "notified=2 skipped=0"   # verb never consulted in dry-run: dead uuids count as notified
  [ "$(wc -l < "$NOTIFY_LOG")" = "$NL2" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: dry-run called the verb"; }
  jq -e '.runs["555"]' "$SD/fanout.state" >/dev/null 2>&1 && { fail=$((fail+1)); echo "SELFTEST FAIL: dry-run marked done"; } || pass=$((pass+1))
  # 17e2. #407: an oc-attrib FAILURE (rc != 0) still dies rc 3 and names the real
  #       rc — the new empty-result tolerance must not swallow a broken backend.
  printf '#!/usr/bin/env bash\necho "oc-attrib: bad range" >&2\nexit 5\n' > "$SD/tools/attrib-stub-fail"
  chmod +x "$SD/tools/attrib-stub-fail"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub-fail" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 790 2>&1)"; rc=$?
  check_rc "fanout-attrib-fail-rc" $rc 3
  check_has "fanout-attrib-fail-names-rc" "$out" "rc=5"
  FJAF="$(ls -t "$SD/oc-deploy/journal/"fanout-790-*.jsonl 2>/dev/null | head -1)"
  grep -q '"step":"contributors"' "$FJAF" 2>/dev/null && grep -q '"rc":5' "$FJAF" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: attrib-fail journal lacks rc=5 contributors row"; }
  jq -e '.runs["790"]' "$SD/fanout.state" >/dev/null 2>&1 && { fail=$((fail+1)); echo "SELFTEST FAIL: attrib-fail marked done"; } || pass=$((pass+1))
  # 17e3. #407: rc 0 with ZERO rows is GREEN (all-replayed / all-empty range after
  #       the novelty filter), never rc 3. The filter summary must land in the
  #       journal so "no rows" is legible as "nothing novel".
  printf '#!/usr/bin/env bash\necho "oc-attrib: novelty filter 0000000..ccccccc: 310 raw, 276 replayed, 34 empty, 0 contributing" >&2\nexit 0\n' > "$SD/tools/attrib-stub-empty"
  chmod +x "$SD/tools/attrib-stub-empty"
  local NL3; NL3="$(wc -l < "$NOTIFY_LOG")"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub-empty" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 791 2>&1)"; rc=$?
  check_rc "fanout-empty-attrib-rc" $rc 0
  check_has "fanout-empty-attrib-line" "$out" "no novel commits in range"
  check_has "fanout-empty-attrib-end" "$out" "notified=0 skipped=0"
  [ "$(wc -l < "$NOTIFY_LOG")" = "$NL3" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: empty-attrib case still notified"; }
  FJE="$(ls -t "$SD/oc-deploy/journal/"fanout-791-*.jsonl 2>/dev/null | head -1)"
  grep -q '"novel":0' "$FJE" 2>/dev/null && grep -q '276 replayed' "$FJE" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: empty-attrib journal lacks the filter summary"; }
  jq -e '.runs["791"].notified == 0' "$SD/fanout.state" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: legitimately-empty fan-out not marked done"; }
  # 17e4. (#416) THE PRODUCER'S STEP VOCABULARY. oc-fanout used to write ALL
  #       FOUR of its pre-terminal rows — the run STARTING (rc 0), the missing
  #       decoder WARNING (rc 2), the failed `gh api` run fetch (rc 3) and the
  #       non-terminal run (rc 4) — under the ONE step name `fanout-start`, so a
  #       journal row named `fanout-start` meant either a birth or a death and
  #       every reader had to pair it with the rc. The rc SURFACE IS UNCHANGED
  #       (2/3/4 keep their meanings, asserted below); only the step name is now
  #       distinct. Each arm here drives ONE death and reads the journal the tool
  #       itself wrote — the fixture is the producer's output, not a hand-rolled
  #       line, so a rename that drifted from what the reader accepts reds HERE.
  #       Every absence assertion carries a POSITIVE CONTROL from the same file
  #       (`lock-acquired`, which every arm writes before any of this), so an
  #       empty or unreadable journal cannot make the leg pass hollow.
  out="$(OC_TEST_FANOUT_APIFAIL=812 OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 812 2>&1)"; rc=$?
  check_rc "416-apifail-rc-unchanged" $rc 3
  check_has "416-apifail-die-text-verbatim" "$out" "fanout: gh api run fetch failed for 812"
  FJ4="$(ls -t "$SD/oc-deploy/journal/"fanout-812-*.jsonl 2>/dev/null | head -1)"
  grep -q '"step":"fanout-fail","exit":3' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 the rc-3 gh-api-fail death is not journaled as fanout-fail rc 3 (got: $(tr '\n' ' ' < "$FJ4" 2>/dev/null | cut -c1-300))"; }
  grep -q '"error":"gh-api-fail"' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 the rc-3 row lost its gh-api-fail cause"; }
  # the positive control FIRST, then the absence — an empty file reds on the control.
  grep -q '"step":"lock-acquired"' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 control: the 812 journal has no lock-acquired row — the absence assertion below would prove nothing"; }
  check_lacks "416-apifail-not-journaled-as-fanout-start" "$(cat "$FJ4" 2>/dev/null)" "\"step\":\"fanout-start\""
  # the non-terminal arm (rc 4): run 444 answers status=in_progress
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$FANOUT_BIN" fanout --run 444 2>&1)"; rc=$?
  check_rc "416-noterminal-rc-unchanged" $rc 4
  check_has "416-noterminal-die-text-verbatim" "$out" "fanout: run 444 not terminal (status=in_progress)"
  FJ4="$(ls -t "$SD/oc-deploy/journal/"fanout-444-*.jsonl 2>/dev/null | head -1)"
  grep -q '"step":"fanout-fail","exit":4' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 the rc-4 not-terminal death is not journaled as fanout-fail rc 4 (got: $(tr '\n' ' ' < "$FJ4" 2>/dev/null | cut -c1-300))"; }
  grep -q '"status":"in_progress"' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 the rc-4 row lost the status field"; }
  grep -q '"step":"lock-acquired"' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 control: the 444 journal has no lock-acquired row"; }
  check_lacks "416-noterminal-not-journaled-as-fanout-start" "$(cat "$FJ4" 2>/dev/null)" "\"step\":\"fanout-start\""
  # the WARN arm (rc 2): a checkout with no decoder lib. Driven on the success
  # run 995 against the $ND sandbox 10f-ter built (the library is the ONLY thing
  # missing from that tree). The journal is the whole story of that invocation
  # and it is the shape the rename exists for: `lock-acquired`, then
  # `fanout-warn` rc 2 at entry, then `fanout-start` rc 0 (the run DOES start —
  # this is the row that stays the run-start name), then `fanout-end` rc 2 on the
  # success arm. The absence assertion below is the LEGACY rc-2 spelling: a
  # `fanout-start` carrying rc 2 would mean the rename missed an arm.
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_NOTIFY="$SD/notify" \
    "$ND/tools/ship/oc-fanout" fanout --run 995 2>&1)"; rc=$?
  check_rc "416-warn-rc-unchanged" $rc 2
  FJ4="$(ls -t "$SD/oc-deploy/journal/"fanout-995-*.jsonl 2>/dev/null | head -1)"
  grep -q '"step":"fanout-warn","exit":2' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 the missing-decoder warning is not journaled as fanout-warn rc 2 (got: $(tr '\n' ' ' < "$FJ4" 2>/dev/null | cut -c1-300))"; }
  grep -q '"warning":"built-sha-no-embed-lib"' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 the warn row lost its built-sha-no-embed-lib cause"; }
  grep -q '"step":"fanout-end","exit":2' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 the terminal fanout-end rc-2 refusal is gone"; }
  grep -q '"step":"lock-acquired"' "$FJ4" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #416 control: the 995 journal has no lock-acquired row"; }
  # THE LEGACY SPELLING WITH RC 2 IS GONE FROM THE PRODUCER — the reason the
  # reader carries a fold at all. A row `fanout-start` rc 2 in a FRESH journal
  # would mean the rename missed an arm.
  check_lacks "416-warn-not-journaled-as-fanout-start-rc2" "$(cat "$FJ4" 2>/dev/null)" '"step":"fanout-start","exit":2'
  # ...AND THE START ROW IS STILL `fanout-start` (positive control on the same
  # producer, other arm): the green run 222 above wrote it, asserted at 17/2782.
  # 17g. factory #465 — A PUBLISH-LEG `fork-cycle` BUMP IS NOT LANE WORK.
  #      The publish leg (lib/oc-deploy-lib.sh `_publish_session_id`) writes its
  #      own commit whose ONLY path is `fork-cycle` with a bare-integer body, and
  #      stamps it with the Session-Id of the sha it published. The bump therefore
  #      arrives in the deployed range WEARING a real lane's uuid, and the green
  #      leg used to wake that lane for a counter going up — indistinguishable,
  #      from the lane's side, from "your feature is live" (the measured
  #      a75c47053 "chore(fork-cycle): bump to 568").
  #
  #      The predicate has ONE home, tools/lib/oc-cycle.sh, shared with
  #      oc-ship-discover and oc-ship-watch. These arms pin the DIRECTION that
  #      matters: a session whose EVERY sha is a bump is dropped and journalled,
  #      and ANY DOUBT still notifies — a real commit beside the bump, a
  #      non-integer counter, a second path in the diff, an unresolvable sha.
  #      A fixture sha that resolves in no repo is a STUB token: it must count as
  #      real work, which is why 17/17b above (abc1234/def5678) keep notifying.
  git init -q -b main "$T/cyc"
  git -C "$T/cyc" config user.email t@t; git -C "$T/cyc" config user.name t
  # A BASE COMMIT FIRST: the bump legs below read `diff-tree` on a non-root
  # commit, which is the shape the predicate was written for (a bump is a
  # publish-leg commit ON TOP of something, never a repo's first commit).
  printf 'base\n' > "$T/cyc/base.txt"; git -C "$T/cyc" add base.txt
  git -C "$T/cyc" commit -qm "base"
  printf '1\n' > "$T/cyc/fork-cycle"; git -C "$T/cyc" add fork-cycle
  git -C "$T/cyc" commit -qm "chore(fork-cycle): bump to 1"
  local CYC_BUMP; CYC_BUMP="$(git -C "$T/cyc" rev-parse --short=7 HEAD)"
  printf 'code\n' > "$T/cyc/code.txt"; git -C "$T/cyc" add code.txt
  git -C "$T/cyc" commit -qm "feat: real work"
  local CYC_REAL; CYC_REAL="$(git -C "$T/cyc" rev-parse --short=7 HEAD)"
  printf 'abc\n' > "$T/cyc/fork-cycle"; git -C "$T/cyc" add fork-cycle
  git -C "$T/cyc" commit -qm "chore(fork-cycle): not a bare integer"
  local CYC_NOTINT; CYC_NOTINT="$(git -C "$T/cyc" rev-parse --short=7 HEAD)"
  printf '2\n' > "$T/cyc/fork-cycle"; printf 'more\n' > "$T/cyc/code.txt"
  git -C "$T/cyc" add fork-cycle code.txt
  git -C "$T/cyc" commit -qm "feat: bump beside code"
  local CYC_MIXED; CYC_MIXED="$(git -C "$T/cyc" rev-parse --short=7 HEAD)"
  local CYC_UNRES="fffffff"   # no such object: doubt => REAL WORK
  # The attrib shim: one session, its comma-separated sha list taken verbatim.
  _cyc_attrib_stub() { # $1=path $2=sha-list
    printf '#!/usr/bin/env bash\nprintf "aaaaaaaa-1111-2222-3333-444444444444\\t#465\\t%%s\\n" "%s"\n' "$2" > "$1"
    chmod +x "$1"
  }
  # (a) the lane's ONLY sha is a cycle bump -> NOTHING to notify, rc 0, journaled
  _cyc_attrib_stub "$SD/tools/attrib-stub-cycle" "$CYC_BUMP"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub-cycle" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_REPO="$T/cyc" "$FANOUT_BIN" fanout --run 821 2>&1)"; rc=$?
  check_rc "465-cycle-only-rc" $rc 0
  check_has "465-cycle-only-line" "$out" "no session-attributed commits"
  check_has "465-cycle-only-counts" "$out" "notified=0 skipped=0"
  [ -s "$NOTIFY_LOG" ] && { fail=$((fail+1)); echo "SELFTEST FAIL: #465 a lane was woken for its OWN fork-cycle bump"; } || pass=$((pass+1))
  FJC="$(ls -t "$SD/oc-deploy/journal/"fanout-821-*.jsonl 2>/dev/null | head -1)"
  grep -q '"cycle_only":\["aaaaaaaa-1111-2222-3333-444444444444"\]' "$FJC" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 the suppressed session is not journalled under cycle_only (got: $(tr '\n' ' ' < "$FJC" 2>/dev/null | cut -c1-400))"; }
  grep -q '"step":"contributors"' "$FJC" 2>/dev/null && grep -q '"sessions":\[\]' "$FJC" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 the cycle-only session is still listed among the contributors"; }
  jq -e '.runs["821"].notified == 0' "$SD/fanout.state" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 the cycle-only run was not marked done (rc 0 is a verdict, not a retry)"; }
  # (b) bump AND a real commit for the SAME session -> STILL notified. The
  #     filter is per SESSION OVER ALL ITS SHAS, so a bump must not swallow the
  #     lane's real work sitting in the same deployed range.
  _cyc_attrib_stub "$SD/tools/attrib-stub-cycle2" "$CYC_BUMP,$CYC_REAL"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub-cycle2" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_REPO="$T/cyc" "$FANOUT_BIN" fanout --run 822 2>&1)"; rc=$?
  check_rc "465-bump-plus-work-rc" $rc 0
  check_has "465-bump-plus-work-counts" "$out" "notified=1"
  grep -q "aaaaaaaa-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 a lane with a REAL commit beside its bump was NOT notified"; }
  FJC="$(ls -t "$SD/oc-deploy/journal/"fanout-822-*.jsonl 2>/dev/null | head -1)"
  grep -q '"cycle_only":\[\]' "$FJC" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 the mixed session was still counted as cycle-only"; }
  # (c) NON-INTEGER counter content -> not a bump -> REAL WORK
  _cyc_attrib_stub "$SD/tools/attrib-stub-cycle3" "$CYC_NOTINT"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub-cycle3" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_REPO="$T/cyc" "$FANOUT_BIN" fanout --run 823 2>&1)"; rc=$?
  check_rc "465-noninteger-rc" $rc 0
  check_has "465-noninteger-counts" "$out" "notified=1"
  grep -q "aaaaaaaa-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 a fork-cycle whose content is not a bare integer was suppressed as a bump"; }
  # (d) a commit touching `fork-cycle` AND another path -> REAL WORK
  _cyc_attrib_stub "$SD/tools/attrib-stub-cycle4" "$CYC_MIXED"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub-cycle4" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_REPO="$T/cyc" "$FANOUT_BIN" fanout --run 824 2>&1)"; rc=$?
  check_rc "465-two-paths-rc" $rc 0
  check_has "465-two-paths-counts" "$out" "notified=1"
  grep -q "aaaaaaaa-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 a commit touching fork-cycle AND code.txt was suppressed as a bump"; }
  # (e) POSITIVE CONTROL, the DIRECTION of the predicate: a sha that resolves
  #     in NO repo is a doubt, and doubt is REAL WORK. This is also what keeps
  #     every stub-shaped leg above (abc1234/def5678) notifying.
  _cyc_attrib_stub "$SD/tools/attrib-stub-cycle5" "$CYC_UNRES"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub-cycle5" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_REPO="$T/cyc" "$FANOUT_BIN" fanout --run 825 2>&1)"; rc=$?
  check_rc "465-unresolvable-rc" $rc 0
  check_has "465-unresolvable-counts" "$out" "notified=1"
  grep -q "aaaaaaaa-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 an UNRESOLVABLE sha was suppressed — doubt must count as real work"; }
  # and the predicate itself is ONE function, read from the shared lib: the two
  # ship tools must not have re-grown private copies of the diff-tree walk.
  [ "$(grep -c 'diff-tree' "$SRC_FANOUT" 2>/dev/null)" = 0 ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 oc-fanout grew its own diff-tree copy of the fork-cycle predicate"; }
  . "$OC_TOOLS_DIR/lib/oc-cycle.sh" 2>/dev/null
  oc_cycle_only "$T/cyc" "$(git -C "$T/cyc" rev-parse HEAD~3)" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 oc_cycle_only does not answer 0 for the fixture bump commit"; }
  oc_cycle_only "$T/cyc" "$(git -C "$T/cyc" rev-parse HEAD~2)" && { fail=$((fail+1)); echo "SELFTEST FAIL: #465 oc_cycle_only answered 0 for a commit that touched code.txt"; } || pass=$((pass+1))
  # 17f. RED leg fixture 1 — culprit blamed, innocent run owner untouched, suspect cc
  git init -q --bare -b main "$T/red1.git"
  git init -q -b main "$T/redc1"; git -C "$T/redc1" remote add origin "$T/red1.git"; git -C "$T/redc1" config user.email t@t; git -C "$T/redc1" config user.name t
  printf 'l1\nl2\nv1\nl4\nl5\nl6\nl7\n' > "$T/redc1/bad.txt"
  git -C "$T/redc1" add bad.txt; git -C "$T/redc1" commit -qm base
  git -C "$T/redc1" push -q "$T/red1.git" HEAD
  git clone -q "$T/red1.git" "$T/redw1"; git -C "$T/redw1" config user.email t@t; git -C "$T/redw1" config user.name t
  sed -i 's/^v1$/v2/' "$T/redw1/bad.txt"
  git -C "$T/redw1" add bad.txt
  git -C "$T/redw1" commit -qm "feat: culprit change

Session-Id: cccccccc-1111-2222-3333-444444444444
Issue-Ref: #101"
  git -C "$T/redw1" push -q origin HEAD
  local RHEAD1; RHEAD1="$(git -C "$T/redw1" rev-parse HEAD)"
  printf '%s\n' "$RHEAD1" > "$SD/red-head"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc1" OC_DEPLOY_REMOTE="$T/red1.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 666 2>&1)"; rc=$?
  check_rc "fanout-red-rc" $rc 0
  check_has "fanout-red-counts" "$out" "notified=1 skipped=0 unowned=0"
  grep -q "cccccccc-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: culprit not notified"; }
  grep -q "bbbbbbbb-bbbb" "$NOTIFY_LOG" && { fail=$((fail+1)); echo "SELFTEST FAIL: innocent owner notified"; } || pass=$((pass+1))
  local FJ2; FJ2="$(ls "$SD/oc-deploy/journal/"fanout-666-*.jsonl 2>/dev/null | head -1)"
  grep -q '"step":"attributed"' "$FJ2" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no attributed line"; }
  grep '"step":"attributed"' "$FJ2" | grep -q "cccccccc-1111" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: attributed missing blamed uuid"; }
  grep '"step":"attributed"' "$FJ2" | grep -q '"suspect":\[\]' && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: suspect set not empty in fixture 1"; }
  grep '"step":"notified"' "$FJ2" | grep -q '"role":"blamed"' && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no blamed-role notify line"; }
  jq -e '.runs["666"].notified == 1' "$SD/fanout.state" >/dev/null && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: red run not marked done"; }
  # 17g. RED fixture 2 — suspect cc: innocent earlier toucher of the blamed file
  git init -q --bare -b main "$T/red2.git"
  git init -q -b main "$T/redc2"; git -C "$T/redc2" remote add origin "$T/red2.git"; git -C "$T/redc2" config user.email t@t; git -C "$T/redc2" config user.name t
  printf 'l1\nl2\nv1\nl4\nl5\nl6\nl7\n' > "$T/redc2/bad.txt"
  git -C "$T/redc2" add bad.txt; git -C "$T/redc2" commit -qm base
  git -C "$T/redc2" push -q "$T/red2.git" HEAD
  git clone -q "$T/red2.git" "$T/redw2"; git -C "$T/redw2" config user.email t@t; git -C "$T/redw2" config user.name t
  sed -i 's/^v1$/v1a/' "$T/redw2/bad.txt"; git -C "$T/redw2" add bad.txt
  git -C "$T/redw2" commit -qm "chore: suspect touches file

Session-Id: dddddddd-1111-2222-3333-444444444444"
  sed -i 's/^v1a$/v2/' "$T/redw2/bad.txt"; git -C "$T/redw2" add bad.txt
  git -C "$T/redw2" commit -qm "feat: culprit change

Session-Id: cccccccc-1111-2222-3333-444444444444"
  git -C "$T/redw2" push -q origin HEAD
  printf '%s\n' "$(git -C "$T/redw2" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc2" OC_DEPLOY_REMOTE="$T/red2.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 670 2>&1)"; rc=$?
  check_rc "fanout-suspect-rc" $rc 0
  check_has "fanout-suspect-counts" "$out" "notified=2 skipped=0 unowned=0"
  grep -q "suspect cc" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no suspect-role notify"; }
  # 17h-bis. (#375) Neither blamed nor suspect bodies carry operator internals.
  check_lacks "375-blame-no-issue-tag" "$(cat "$NOTIFY_LOG")" "mechanical notify"
  check_lacks "375-blame-no-sender-prefix" "$(cat "$NOTIFY_LOG")" "oc-fanout:"
  check_lacks "375-blame-no-respond-in-lane" "$(cat "$NOTIFY_LOG")" "respond in your lane"
  grep '"step":"attributed"' "$(ls "$SD/oc-deploy/journal/"fanout-670-*.jsonl | head -1)" | grep -q "dddddddd-1111" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: suspect uuid missing from attributed line"; }
  # 17h. RED fixture 3 — blamed commit has NO trailer: unowned, nothing notified
  git init -q --bare -b main "$T/red3.git"
  git init -q -b main "$T/redc3"; git -C "$T/redc3" remote add origin "$T/red3.git"; git -C "$T/redc3" config user.email t@t; git -C "$T/redc3" config user.name t
  printf 'l1\nl2\nv1\nl4\nl5\nl6\nl7\n' > "$T/redc3/bad.txt"
  git -C "$T/redc3" add bad.txt; git -C "$T/redc3" commit -qm base
  git -C "$T/redc3" push -q "$T/red3.git" HEAD
  git clone -q "$T/red3.git" "$T/redw3"; git -C "$T/redw3" config user.email t@t; git -C "$T/redw3" config user.name t
  sed -i 's/^v1$/v2/' "$T/redw3/bad.txt"; git -C "$T/redw3" add bad.txt
  git -C "$T/redw3" commit -qm "chore: change without trailer"
  git -C "$T/redw3" push -q origin HEAD
  printf '%s\n' "$(git -C "$T/redw3" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc3" OC_DEPLOY_REMOTE="$T/red3.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 667 2>&1)"; rc=$?
  check_rc "fanout-unowned-rc" $rc 0
  check_has "fanout-unowned-counts" "$out" "notified=0 skipped=0 unowned=1"
  [ ! -s "$NOTIFY_LOG" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: unowned commit notified someone"; }
  grep '"step":"unowned"' "$(ls "$SD/oc-deploy/journal/"fanout-667-*.jsonl | head -1)" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: no unowned journal line"; }
  # 17i. RED fixture 4 — zero annotations: range fallback + HUMAN-FLAG
  git init -q --bare -b main "$T/red4.git"
  git init -q -b main "$T/redc4"; git -C "$T/redc4" remote add origin "$T/red4.git"; git -C "$T/redc4" config user.email t@t; git -C "$T/redc4" config user.name t
  echo x > "$T/redc4/f.txt"; git -C "$T/redc4" add f.txt; git -C "$T/redc4" commit -qm base
  git -C "$T/redc4" commit -q --allow-empty -m "feat: trailer commit

Session-Id: 99999999-8888-7777-6666-555555555555"
  git -C "$T/redc4" push -q "$T/red4.git" HEAD
  printf '%s\n' "$(git -C "$T/redc4" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc4" OC_DEPLOY_REMOTE="$T/red4.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 668 2>&1)"; rc=$?
  check_rc "fanout-nosite-rc" $rc 0
  grep -q "99999999-8888" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: fallback did not notify range session"; }
  grep -q "HUMAN-FLAG" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: fallback text missing HUMAN-FLAG"; }
  # 17i-bis. (#375) The HUMAN-FLAG body no longer dumps every session uuid in
  #      the range. It keeps the contract token (asserted above, matched against
  #      argv which carries the TITLE) and points at the journal instead: a list
  #      of strangers is noise to the lane that receives it, and cannot be acted
  #      on. The ADDRESS still reaches the range session — the stub records it on
  #      .addr, which is the leg above.
  check_lacks "375-humanflag-no-uuid-dump" "$(cat "$NOTIFY_LOG")" "Sessions active in range"
  check_lacks "375-humanflag-no-issue-tag" "$(cat "$NOTIFY_LOG")" "mechanical notify"
  check_lacks "375-humanflag-no-sender-prefix" "$(cat "$NOTIFY_LOG")" "oc-fanout:"
  # 17i-bis. (#303) THE THREE STATES OF THE JOBS LIST, told apart. Before this,
  #      `red_leg` built its site list with `gh api ... 2>/dev/null | jq ...` and
  #      never read `$?`, so a FAILED read and a genuinely EMPTY list produced
  #      byte-identical output — and both fell into the zero-site fallback that
  #      mails every Session-Id in the commit range. Measured: runs 46719281843
  #      and 46719414501 (a workflow with no `jobs:` key) mailed SEVEN lanes each
  #      for a tree containing no Rust change.
  #
  #      The arms below are the three facts and they must NOT be confusable:
  #        681 zero jobs + head trailer      -> ONE notify, to the ACTOR
  #        682 zero jobs + head NO trailer   -> ZERO notifies, journalled, still marked
  #        680 jobs read FAILS               -> ZERO notifies, rc 3, NOT marked
  #        683 jobs read, >0, no annotations -> the RANGE fallback, UNCHANGED
  #
  #      683 is the NEGATIVE CONTROL and it is the leg that makes the other three
  #      mean anything: a "fix" that simply stopped mailing on any RED run would
  #      satisfy 680/682 (and could be made to satisfy 681) while destroying the
  #      one behaviour this tool exists for. It also pins arm 2 to today's shape.
  #
  #      FIXTURE. `f303` is a repo whose HEAD carries a trailer and whose parent
  #      carries a DIFFERENT one, so "notified the actor" and "notified the range"
  #      are distinguishable by ADDRESS: the actor is the HEAD uuid, the range
  #      contains both. The zero-job run's head_sha is written per-run so 681 and
  #      682 can share the repo and differ only in the head commit.
  git init -q --bare -b main "$T/f303.git"
  git init -q -b main "$T/f303c"; git -C "$T/f303c" remote add origin "$T/f303.git"; git -C "$T/f303c" config user.email t@t; git -C "$T/f303c" config user.name t
  printf 'x\n' > "$T/f303c/f.txt"; git -C "$T/f303c" add f.txt
  # The BASE commit exists only to sit outside the derived range: red_leg takes
  # `rev-list --first-parent -n 21 <head> | tail -1` as the range's EXCLUSIVE
  # lower bound, so the oldest commit never appears in it. Without this base the
  # parent WAS the oldest and the range held the head alone, which silently
  # emptied the negative control below.
  git -C "$T/f303c" commit -qm "chore: base (outside the derived range)"
  git -C "$T/f303c" commit -q --allow-empty -m "feat: range parent

Session-Id: dddddddd-1111-2222-3333-444444444444"
  local F303_PARENT; F303_PARENT="$(git -C "$T/f303c" rev-parse HEAD)"
  git -C "$T/f303c" commit -q --allow-empty -m "ci: workflow with no jobs key

Session-Id: aaaaaaaa-1111-2222-3333-444444444444"
  local F303_HEAD; F303_HEAD="$(git -C "$T/f303c" rev-parse HEAD)"
  git -C "$T/f303c" push -q "$T/f303.git" HEAD
  # 681 — ZERO JOBS, head carries a trailer: the ACTOR only.
  printf '%s\n' "$F303_HEAD" > "$SD/red-head-303"
  rm -f "$SD/oc-deploy/journal/"fanout-681-*.jsonl
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/f303c" OC_DEPLOY_REMOTE="$T/f303.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 681 2>&1)"; rc=$?
  check_rc "303-zerojobs-actor-rc" $rc 0
  grep -qx "aaaaaaaa-1111-2222-3333-444444444444" "$NOTIFY_LOG.addr" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 a zero-job run did not notify its ACTOR (addressed: $(tr '\n' ' ' < "$NOTIFY_LOG.addr" 2>/dev/null))"; }
  grep -qx "dddddddd-1111-2222-3333-444444444444" "$NOTIFY_LOG.addr" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: #303 a zero-job run SWEPT THE RANGE — the parent commit's lane was woken although no code ran"; } || pass=$((pass+1))
  [ "$(grep -c . "$NOTIFY_LOG.addr" 2>/dev/null || echo 0)" = 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 a zero-job run sent $(grep -c . "$NOTIFY_LOG.addr" 2>/dev/null || echo 0) notifications, want exactly 1 (the actor)"; }
  FJ303="$(ls "$SD/oc-deploy/journal/"fanout-681-*.jsonl 2>/dev/null | head -1)"
  grep -q '"fallback":"workflow-level"' "$FJ303" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 the zero-job arm is not distinguishable in the journal (want fallback=workflow-level)"; }
  jq -e '.runs["681"].notified == 1' "$SD/fanout.state" >/dev/null 2>&1 && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 zero-job actor run not marked done"; }
  # 682 — ZERO JOBS, head carries NO trailer: nobody is notified, and it is SAID.
  git -C "$T/f303c" commit -q --allow-empty -m "ci: untrailered workflow with no jobs key"
  local F303_BARE; F303_BARE="$(git -C "$T/f303c" rev-parse HEAD)"
  git -C "$T/f303c" push -q "$T/f303.git" HEAD
  printf '%s\n' "$F303_BARE" > "$SD/red-head-303"
  rm -f "$SD/oc-deploy/journal/"fanout-682-*.jsonl
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/f303c" OC_DEPLOY_REMOTE="$T/f303.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 682 2>&1)"; rc=$?
  check_rc "303-zerojobs-noactor-rc" $rc 0
  [ ! -s "$NOTIFY_LOG.addr" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 a zero-job run with an untrailered head still mailed $(tr '\n' ' ' < "$NOTIFY_LOG.addr" 2>/dev/null) — the honest fallback is to name the fact, not to sweep the range"; }
  check_has "303-zerojobs-noactor-says-so" "$out" "workflow-level failure (HUMAN-FLAG)"
  FJ303B="$(ls "$SD/oc-deploy/journal/"fanout-682-*.jsonl 2>/dev/null | head -1)"
  grep -q '"fallback":"workflow-level-no-actor"' "$FJ303B" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 the no-actor arm is not distinguishable in the journal (want fallback=workflow-level-no-actor)"; }
  jq -e '.runs["682"]' "$SD/fanout.state" >/dev/null 2>&1 && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 a zero-job run is a PERMANENT fact about the run and must be marked done, else every scan re-derives it"; }
  # 680 — THE JOBS READ FAILS on a RED run: an INSTRUMENT fault, not a run fact.
  #       rc 3, nobody mailed, and NOT marked — the next scan must retry (#84).
  rm -f "$SD/oc-deploy/journal/"fanout-680-*.jsonl
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/f303c" OC_DEPLOY_REMOTE="$T/f303.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 680 2>&1)"; rc=$?
  check_rc "303-jobs-unreadable-rc" $rc 3
  [ ! -s "$NOTIFY_LOG.addr" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 an UNREADABLE jobs list still mailed $(tr '\n' ' ' < "$NOTIFY_LOG.addr" 2>/dev/null) — an unreadable predicate read as a negative answer (#84 class)"; }
  jq -e '.runs["680"]' "$SD/fanout.state" >/dev/null 2>&1 \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: #303 an unreadable jobs list was MARKED done — a gh blip became a permanent, silent loss of attribution"; } || pass=$((pass+1))
  FJ303C="$(ls "$SD/oc-deploy/journal/"fanout-680-*.jsonl 2>/dev/null | head -1)"
  grep -q '"fallback":"jobs-unreadable"' "$FJ303C" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 the instrument-fault arm is not distinguishable in the journal (want fallback=jobs-unreadable)"; }
  # 683 — NEGATIVE CONTROL: jobs READ, >0 jobs, NO annotations => the range
  #       fallback MUST still fire, unchanged. Without this leg a fix that
  #       suppressed every RED notification would pass all three arms above.
  printf '%s\n' "$F303_HEAD" > "$SD/red-head-303"
  rm -f "$SD/oc-deploy/journal/"fanout-683-*.jsonl
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/f303c" OC_DEPLOY_REMOTE="$T/f303.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 683 2>&1)"; rc=$?
  check_rc "303-realcode-nosites-rc" $rc 0
  grep -qx "dddddddd-1111-2222-3333-444444444444" "$NOTIFY_LOG.addr" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 NEGATIVE CONTROL — a real code failure with no annotations stopped mailing the range (the whole-range fallback is arm 2 and must stay)"; }
  grep -q "HUMAN-FLAG" "$NOTIFY_LOG" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 NEGATIVE CONTROL — arm 2 lost its HUMAN-FLAG text"; }
  FJ303D="$(ls "$SD/oc-deploy/journal/"fanout-683-*.jsonl 2>/dev/null | head -1)"
  grep -q '"fallback":"no-sites"' "$FJ303D" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 arm 2 no longer journals fallback=no-sites"; }
  # and the three tokens must be DISTINCT — a reader has to tell them apart
  _t303="$(cat "$FJ303" "$FJ303B" "$FJ303C" "$FJ303D" 2>/dev/null | grep -o '"fallback":"[^"]*"' | LC_ALL=C sort -u | paste -sd' ' -)"
  [ "$_t303" = '"fallback":"jobs-unreadable" "fallback":"no-sites" "fallback":"workflow-level" "fallback":"workflow-level-no-actor"' ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #303 the four arms do not carry four distinct journal tokens (got: $_t303)"; }
  # 17i-ter. factory #465 — THE SINGLE-COMMIT RECIPIENT PATH IS BUMP-EXEMPT TOO.
  #      ARM A above derives ONE address from the HEAD commit's Session-Id
  #      trailer (`$_act`). When that head IS the publish leg's own fork-cycle
  #      bump, the trailer was copied off the sha it published, so the lane
  #      named is exactly the lane that never wrote it — the #465 recipient one
  #      arm over from the GREEN leg. It must fall into the no-actor arm: nobody
  #      mailed, the fact on the HUMAN-FLAG surface, the run still marked done,
  #      under its OWN journal token so a reader can tell it from "no trailer".
  #
  #      (685 = the bump as HEAD -> NOBODY; 686 = CONTROL, an ordinary head with
  #      a trailer -> the actor IS notified, so a guard that silenced arm A
  #      outright reddens here.)
  git init -q --bare -b main "$T/f465.git"
  git init -q -b main "$T/f465c"; git -C "$T/f465c" remote add origin "$T/f465.git"
  git -C "$T/f465c" config user.email t@t; git -C "$T/f465c" config user.name t
  printf 'base\n' > "$T/f465c/base.txt"; git -C "$T/f465c" add base.txt; git -C "$T/f465c" commit -qm "chore: base"
  git -C "$T/f465c" commit -q --allow-empty -m "feat: real lane work

Session-Id: dddddddd-1111-2222-3333-444444444444"
  git -C "$T/f465c" push -q "$T/f465.git" HEAD
  printf '1\n' > "$T/f465c/fork-cycle"; git -C "$T/f465c" add fork-cycle
  git -C "$T/f465c" commit -qm "chore(fork-cycle): bump to 1

Session-Id: aaaaaaaa-1111-2222-3333-444444444444"
  local F465_BUMP; F465_BUMP="$(git -C "$T/f465c" rev-parse HEAD)"
  git -C "$T/f465c" push -q "$T/f465.git" HEAD
  printf '%s\n' "$F465_BUMP" > "$SD/red-head-303"
  rm -f "$SD/oc-deploy/journal/"fanout-685-*.jsonl
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/f465c" OC_DEPLOY_REMOTE="$T/f465.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 685 2>&1)"; rc=$?
  check_rc "465-red-bumpactor-rc" $rc 0
  [ ! -s "$NOTIFY_LOG.addr" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 a zero-job run whose HEAD is a fork-cycle bump mailed $(tr '\n' ' ' < "$NOTIFY_LOG.addr" 2>/dev/null) — the bump's copied trailer is not an actor"; }
  check_has "465-red-bumpactor-says-so" "$out" "workflow-level failure (HUMAN-FLAG)"
  FJ465="$(ls "$SD/oc-deploy/journal/"fanout-685-*.jsonl 2>/dev/null | head -1)"
  grep -q '"fallback":"workflow-level-cycle-actor"' "$FJ465" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 the bump-actor arm has no journal token of its own (got: $(tr '\n' ' ' < "$FJ465" 2>/dev/null | cut -c1-300))"; }
  # CONTROL: the same shape with an ORDINARY head carrying a trailer — the
  # actor IS notified (arm A unchanged). Without this, deleting the whole
  # actor-notify block would pass the leg above.
  git -C "$T/f465c" commit -q --allow-empty -m "ci: drain worker

Session-Id: 99999999-8888-7777-6666-555555555555"
  local F465_ACTOR; F465_ACTOR="$(git -C "$T/f465c" rev-parse HEAD)"
  git -C "$T/f465c" push -q "$T/f465.git" HEAD
  printf '%s\n' "$F465_ACTOR" > "$SD/red-head-303"
  rm -f "$SD/oc-deploy/journal/"fanout-686-*.jsonl
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/f465c" OC_DEPLOY_REMOTE="$T/f465.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 686 2>&1)"; rc=$?
  check_rc "465-red-actorcontrol-rc" $rc 0
  grep -qx "99999999-8888-7777-6666-555555555555" "$NOTIFY_LOG.addr" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #465 CONTROL — an ordinary head with a trailer stopped notifying its actor (addressed: $(tr '\n' ' ' < "$NOTIFY_LOG.addr" 2>/dev/null))"; }
  # 17j. RED fixture 5 — culprit session DEAD: skip journal, run still completes
  git init -q --bare -b main "$T/red5.git"
  git init -q -b main "$T/redc5"; git -C "$T/redc5" remote add origin "$T/red5.git"; git -C "$T/redc5" config user.email t@t; git -C "$T/redc5" config user.name t
  printf 'l1\nl2\nv1\nl4\nl5\nl6\nl7\n' > "$T/redc5/bad.txt"
  git -C "$T/redc5" add bad.txt; git -C "$T/redc5" commit -qm base
  git -C "$T/redc5" push -q "$T/red5.git" HEAD
  git clone -q "$T/red5.git" "$T/redw5"; git -C "$T/redw5" config user.email t@t; git -C "$T/redw5" config user.name t
  sed -i 's/^v1$/v2/' "$T/redw5/bad.txt"; git -C "$T/redw5" add bad.txt
  git -C "$T/redw5" commit -qm "feat: dead-session change

Session-Id: bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
  git -C "$T/redw5" push -q origin HEAD
  printf '%s\n' "$(git -C "$T/redw5" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc5" OC_DEPLOY_REMOTE="$T/red5.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 669 2>&1)"; rc=$?
  check_rc "fanout-deadculprit-rc" $rc 0
  check_has "fanout-deadculprit-counts" "$out" "notified=0 skipped=1 unowned=0"
  grep '"step":"skip"' "$(ls "$SD/oc-deploy/journal/"fanout-669-*.jsonl | head -1)" | grep -q '"reason":"dead"' \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: dead culprit not skip-journaled"; }
  # ---- (#623) the reason must NAME the contract code, and rc 2 must NOT retry.
  # The `$SD/notify` stub exits 2 for bbbb... (= no_route, PERMANENT), so this is
  # the exact case where a re-send cannot help: the journal must read `dead` and
  # the stub must have been called EXACTLY ONCE. Asserting the attempt COUNT is
  # what discriminates -- a reason-only assertion passes even if it retried.
  _n623_rc="$(grep -o '"verb_rc":[0-9]*' "$(ls "$SD/oc-deploy/journal/"fanout-669-*.jsonl | head -1)" | head -1)"
  [ "$_n623_rc" = '"verb_rc":2' ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: skip row does not carry verb_rc:2 (got '$_n623_rc')"; }
  grep -q '"retries":0' "$(ls "$SD/oc-deploy/journal/"fanout-669-*.jsonl | head -1)" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: rc 2 (no_route) RETRIED -- it is permanent, a re-send cannot help"; }

  # 17w. (#192) A CHILD TRAILER IS WALKED TO ITS LANE. Before this, the fan-out
  #      handed every trailer uuid to notify_one verbatim, so a commit stamped by
  #      a sub-agent woke a session no lane reads — and journalled `notified`,
  #      which is a durable claim of success. The fixture's culprit carries
  #      `Session-Id: e1111111…`, a `subagent:` row whose parent is lane
  #      `aaaaaaaa…`: the wake must go to the LANE, the child must appear nowhere
  #      in the notify log, and the delivery row must record `resolved_from` so a
  #      rewritten address is auditable rather than inferred.
  git init -q --bare -b main "$T/red6.git"
  git init -q -b main "$T/redc6"; git -C "$T/redc6" remote add origin "$T/red6.git"; git -C "$T/redc6" config user.email t@t; git -C "$T/redc6" config user.name t
  printf 'l1\nl2\nv1\nl4\nl5\nl6\nl7\n' > "$T/redc6/bad.txt"
  git -C "$T/redc6" add bad.txt; git -C "$T/redc6" commit -qm base
  git -C "$T/redc6" push -q "$T/red6.git" HEAD
  git clone -q "$T/red6.git" "$T/redw6"; git -C "$T/redw6" config user.email t@t; git -C "$T/redw6" config user.name t
  sed -i 's/^v1$/v2/' "$T/redw6/bad.txt"; git -C "$T/redw6" add bad.txt
  git -C "$T/redw6" commit -qm "feat: sub-agent authored change

Session-Id: e1111111-1111-4111-8111-111111111111"
  git -C "$T/redw6" push -q origin HEAD
  printf '%s\n' "$(git -C "$T/redw6" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc6" OC_DEPLOY_REMOTE="$T/red6.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 672 2>&1)"; rc=$?
  check_rc "fanout-child-resolve-rc" $rc 0
  # The blame path must actually have run: a zero-site fallback quotes commit
  # bodies in the TEXT, and the bodies carry the very trailer under test — so a
  # leg that reaches the fallback is asserting on prose. Assert the path.
  check_has "fanout-child-resolve-blame-path" "$(ls "$SD/oc-deploy/journal/"fanout-672-*.jsonl 2>/dev/null | head -1 | xargs -r cat)" '"step":"attributed"' 
  check_has "fanout-child-resolve-counts" "$out" "notified=1 skipped=0 unowned=0 unresolved=0"
  grep -qx "aaaaaaaa-1111-2222-3333-444444444444" "$NOTIFY_LOG.addr" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 the child's LANE was not notified (addressed: $(tr '\n' ' ' < "$NOTIFY_LOG.addr" 2>/dev/null))"; }
  grep -qx "e1111111-1111-4111-8111-111111111111" "$NOTIFY_LOG.addr" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: #192 the CHILD session was notified (the bug this fixes)"; } || pass=$((pass+1))
  FJ6="$(ls "$SD/oc-deploy/journal/"fanout-672-*.jsonl 2>/dev/null | head -1)"
  grep '"step":"notified"' "$FJ6" 2>/dev/null | grep -q '"resolved_from":"e1111111-1111-4111-8111-111111111111"' \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 the delivery row does not record resolved_from"; }
  jq -e '.runs["672"].notified == 1' "$SD/fanout.state" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 resolved run not marked done"; }
  # 17x. (#192) A CHILD WITH NO PARENT RECORDED — the pre-ship row shape (240 of
  #      them on the live box) — is UNRESOLVABLE: no lane exists to walk to, and
  #      waking the child is a guaranteed no-op. So it is NOT sent, it is counted
  #      in its OWN tally (`unresolved`, never folded into `skipped`, which is the
  #      transport's verdict about a lane), and it is journalled with the reason.
  #      The run still completes rc 0 — an unattributable trailer is a defect in
  #      the COMMIT, not a reason to abandon a ship's notifications.
  git init -q --bare -b main "$T/red7.git"
  git init -q -b main "$T/redc7"; git -C "$T/redc7" remote add origin "$T/red7.git"; git -C "$T/redc7" config user.email t@t; git -C "$T/redc7" config user.name t
  printf 'l1\nl2\nv1\nl4\nl5\nl6\nl7\n' > "$T/redc7/bad.txt"
  git -C "$T/redc7" add bad.txt; git -C "$T/redc7" commit -qm base
  git -C "$T/redc7" push -q "$T/red7.git" HEAD
  git clone -q "$T/red7.git" "$T/redw7"; git -C "$T/redw7" config user.email t@t; git -C "$T/redw7" config user.name t
  sed -i 's/^v1$/v2/' "$T/redw7/bad.txt"; git -C "$T/redw7" add bad.txt
  git -C "$T/redw7" commit -qm "feat: orphan sub-agent change

Session-Id: e2222222-2222-4222-8222-222222222222"
  git -C "$T/redw7" push -q origin HEAD
  printf '%s\n' "$(git -C "$T/redw7" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc7" OC_DEPLOY_REMOTE="$T/red7.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 673 2>&1)"; rc=$?
  check_rc "fanout-child-orphan-rc" $rc 0
  check_has "fanout-child-orphan-counts" "$out" "notified=0 skipped=0 unowned=0 unresolved=1"
  [ ! -s "$NOTIFY_LOG" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 an orphan child was NOTIFIED (a wake nobody can read)"; }
  FJ7="$(ls "$SD/oc-deploy/journal/"fanout-673-*.jsonl 2>/dev/null | head -1)"
  grep '"step":"unresolved"' "$FJ7" 2>/dev/null | grep -q '"reason":"no-parent"' \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 no unresolved/no-parent journal line"; }
  grep '"step":"unresolved"' "$FJ7" 2>/dev/null | grep -q '"notified":false' \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 the unresolved row must state it did NOT notify"; }
  jq -e '.runs["673"].unresolved == 1' "$SD/fanout.state" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 the unresolvable count is not in fanout.state"; }
  # 17y. (#192) A PHANTOM TRAILER (a uuid in NO store row — issue #192's own
  #      measured case: an external agent invented one) is COUNTED but STILL SENT.
  #      That asymmetry is the contract, not an oversight: `unknown` is a fact
  #      about the store that has innocent causes (another profile, a rotated DB),
  #      while the transport owns the verdict on a dead address (rc 2 no_route,
  #      #623). Pre-empting it here would re-label a transport verdict as a store
  #      verdict — so it is reported and delivered, and the tally is where a ship
  #      says "one trailer in this range names no session".
  #      Its OWN fixture and its OWN uuid (77777777…), deliberately NOT any uuid a
  #      previous leg uses: reusing one would silently test a lane.
  git init -q --bare -b main "$T/red8.git"
  git init -q -b main "$T/redc8"; git -C "$T/redc8" remote add origin "$T/red8.git"; git -C "$T/redc8" config user.email t@t; git -C "$T/redc8" config user.name t
  printf 'l1\nl2\nv1\nl4\nl5\nl6\nl7\n' > "$T/redc8/bad.txt"
  git -C "$T/redc8" add bad.txt; git -C "$T/redc8" commit -qm base
  git -C "$T/redc8" push -q "$T/red8.git" HEAD
  git clone -q "$T/red8.git" "$T/redw8"; git -C "$T/redw8" config user.email t@t; git -C "$T/redw8" config user.name t
  sed -i 's/^v1$/v2/' "$T/redw8/bad.txt"; git -C "$T/redw8" add bad.txt
  git -C "$T/redw8" commit -qm "feat: phantom-session change

Session-Id: 77777777-1111-2222-3333-444444444444"
  git -C "$T/redw8" push -q origin HEAD
  printf '%s\n' "$(git -C "$T/redw8" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"; : > "$NOTIFY_LOG.addr"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc8" OC_DEPLOY_REMOTE="$T/red8.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" "$FANOUT_BIN" fanout --run 674 2>&1)"; rc=$?
  check_rc "fanout-phantom-rc" $rc 0
  check_has "fanout-phantom-counts" "$out" "unresolved=1"
  grep -qx "77777777-1111-2222-3333-444444444444" "$NOTIFY_LOG.addr" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 an UNKNOWN trailer was suppressed — the transport owns that verdict, not the store (addressed: $(tr '\n' ' ' < "$NOTIFY_LOG.addr" 2>/dev/null))"; }
  FJ8="$(ls "$SD/oc-deploy/journal/"fanout-674-*.jsonl 2>/dev/null | head -1)"
  grep '"step":"unresolved"' "$FJ8" 2>/dev/null | grep -q '"reason":"not-in-store"' \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 no unresolved/not-in-store journal line"; }
  grep '"step":"unresolved"' "$FJ8" 2>/dev/null | grep -q '"notified":true' \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 the not-in-store row must state it WAS still sent"; }
  # 17z. (#192) THE DEGRADATION IS LOUD, and it is the OLD behaviour — a missing
  #      session library must not read as a clean resolution. Asserted on the
  #      SOURCE rather than by deleting the library from a live tree: the leg
  #      proves the guard exists AND names the consequence, and the negative
  #      control is that the guard text is absent from the resolve step's happy
  #      path (so the warning cannot fire on every run and become noise).
  grep -q '_OC_SESSIONS_MISSING' "$SRC_SESSIONS" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 resolve_lane has no missing-library guard (a broken tree would read as a clean resolution)"; }
  grep -q 'child->lane resolution (#192) did NOT run' "$SRC_SESSIONS" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #192 the degradation does not NAME what did not run"; }
  # (#343) and the fan-out must REACH that library rather than re-implement it —
  # a private copy in the caller is the #738/#754 fork this lift exists to close.
  grep -q 'lib/oc-sessions.sh' "$SRC_FANOUT" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #343 oc-fanout no longer sources the shared resolver"; }
  grep -q '^resolve_lane() {' "$SRC_FANOUT" && { fail=$((fail+1)); echo "SELFTEST FAIL: #343 oc-fanout re-grew a PRIVATE resolve_lane — the lib owns it"; } || pass=$((pass+1))

  # 17e2. (#623) a TRANSIENT code RETRIES and the recovery is journaled. The stub
  #      exits 4 (transport) once, then 0 -- so this leg proves the re-send both
  #      FIRES and is VISIBLE, which is the whole point (a silent recovery would
  #      leave an auditor unable to tell it from a first-attempt success).
  # rc 3, deliberately. rc 4 is re-routed to the A2A fallback inside
  # oc_notify_session, which reads its port from config.toml and so reaches the
  # LIVE daemon gateway -- answering no_route (rc 2) for this fixture's fake
  # uuid and masking the stub entirely (measured 2026-09-27: stub-calls=2 against
  # a journal reading verb_rc:2). rc 3 is EXCLUDED from that fallback by
  # construction, so it passes through and the retry loop is what gets tested.
  cat > "$SD/notify-transient" <<'NSTUB3'
#!/usr/bin/env bash
echo "$*" >> "${TRANSIENT_LOG:?}"
if [ -f "${TRANSIENT_LOG}.count" ]; then N="$(cat "${TRANSIENT_LOG}.count")"; else N=0; fi
N=$((N+1)); printf '%s' "$N" > "${TRANSIENT_LOG}.count"
[ "$N" -le 3 ] && exit 3
exit 0
NSTUB3
  chmod +x "$SD/notify-transient"
  export TRANSIENT_LOG="$T/notify-transient.log"; : > "$TRANSIENT_LOG"; rm -f "$TRANSIENT_LOG.count"
  # HERMETIC: OC_A2A_URL="" is load-bearing, not decoration. Without it
  # oc_notify_session's A2A fallback reaches the LIVE daemon gateway, which
  # answers `no_route` (rc 2) for the fixture's fake uuids -- so rc 2, not the
  # stub's rc 4, was what reached notify_one, and the leg measured the live
  # gateway instead of the retry logic (diagnosed 2026-09-27 from a stub-call
  # count of 2 against a journal reading rc 2). Other legs pass it for the same
  # reason (see the 17k wiring leg).
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    OC_DEPLOY_NOTIFY="$SD/notify-transient" OC_DEPLOY_NOTIFY_RETRY_BUDGET=20 OC_DEPLOY_NOTIFY_RETRY_INTERVAL=0 \
    "$FANOUT_BIN" fanout --run 774 2>&1)"; rc=$?
  check_rc "fanout-transient-retry-rc" $rc 0
  _tjl="$(ls "$SD/oc-deploy/journal/"fanout-774-*.jsonl 2>/dev/null | head -1)"
  if grep -qE '"retried":[12]' "$_tjl"; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: a recovered wake was not journaled as retried (auditor cannot tell it from a first-attempt success)"
    echo "  diagnostic: journal=$_tjl stub-calls=$(wc -l < "$TRANSIENT_LOG" 2>/dev/null || echo 0)"
    sed -n '1,8p' "$_tjl" 2>/dev/null | sed 's/^/  | /'
  fi
  # The recovery must be journaled as NOTIFIED, not merely absent from skips.
  grep -q '"step":"notified"' "$_tjl" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: retried wake not journaled as notified"; }
  # (#623) The rc -> reason MAPPING, asserted DIRECTLY. This is the load-bearing
  # half of the contract: before the fix every non-zero rc journalled as `dead`,
  # so a transport failure asserted an ABSENT LANE. Asserting the mapping rather
  # than grepping a journal avoids the vacuous-leg trap -- a recovered wake emits
  # no skip row at all, so a journal grep here would pass on the mutant too.
  # `dead` is reserved for rc 2 (no_route, the ONLY permanent outcome).
  _map_ok=1
  for _pair in "2:dead" "3:refused_in_flight" "4:transport" "124:timeout"; do
    _rc="${_pair%%:*}"; _want="${_pair##*:}"
    _got="$(_notify_reason "$_rc")"
    [ "$_got" = "$_want" ] || { _map_ok=0; echo "SELFTEST FAIL: rc $_rc -> '$_got', want '$_want'"; }
  done
  [ "$_map_ok" = 1 ] && pass=$((pass+1)) || fail=$((fail+1))
  # ...and rc 2 must NOT be retryable while the transient codes must be. A retry
  # to a dead uuid cannot help; a retry to a booting daemon is the whole fix.
  _rt_ok=1
  if _notify_retryable 2; then _rt_ok=0; echo "SELFTEST FAIL: rc 2 (no_route) is PERMANENT but reads retryable"; fi
  for _rc in 3 4 124; do
    _notify_retryable "$_rc" || { _rt_ok=0; echo "SELFTEST FAIL: rc $_rc is transient but reads non-retryable"; }
  done
  [ "$_rt_ok" = 1 ] && pass=$((pass+1)) || fail=$((fail+1))
  # 17k. wiring GREEN tail (issue #24): non-drill swap driven to GREEN
  #      completion in sandbox -> fanout fired EXACTLY ONCE, fanout-end
  #      journaled BEFORE the swap-result ledger stamp.
  local SD2="$T/state2" FJ2 N_FJ2 FETS LETS
  mkdir -p "$SD2/tools/ship" "$SD2/backups" "$T/art"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD2/tools/ship/oc-verify-artifact"; chmod +x "$SD2/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD2/tools/ship/oc-seal";     chmod +x "$SD2/tools/ship/oc-seal"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD2/workers-ledger.json"
  echo prev > "$SD2/deployed.sha"
  printf 'v1-artifact' > "$T/art/opencrabs"; chmod +x "$T/art/opencrabs"
  printf 'v0-current' > "$T/bin/oc-fake2"; chmod +x "$T/bin/oc-fake2"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD2" OC_SWAP_TARGET="$T/bin/oc-fake2" \
    OC_SWAP_BACKUP_DIR="$SD2/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_REPO="$T/crepo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_SEAL="$SD2/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD2/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb \
    --run 777 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "wire-green-rc" $rc 0
  check_has "wire-green-complete" "$out" "SWAP COMPLETE"
  N_FJ2="$(ls "$SD2/oc-deploy/journal/"fanout-777-*.jsonl 2>/dev/null | wc -l)"
  [ "$N_FJ2" = "1" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: fanout not invoked exactly once (journals=$N_FJ2)"; }
  FJ2="$(ls "$SD2/oc-deploy/journal/"fanout-777-*.jsonl 2>/dev/null | head -1)"
  grep -q '"step":"fanout-end"' "$FJ2" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: wiring fanout no fanout-end"; }
  FETS="$(grep '"step":"fanout-end"' "$FJ2" 2>/dev/null | tail -1 | jq -r '.ts' 2>/dev/null)"
  LETS="$(jq -r '[.events[] | select(.kind=="swap-result")][-1].t' "$SD2/workers-ledger.json" 2>/dev/null)"
  if [ -n "$FETS" ] && [ -n "$LETS" ] && { [ "$FETS" \< "$LETS" ] || [ "$FETS" = "$LETS" ]; }; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: fanout-end not before ledger stamp (FETS=$FETS LETS=$LETS)"
  fi
  grep -q "aaaaaaaa-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: wiring fanout did not notify live uuid"; }
  jq -e '.runs["777"]' "$SD2/fanout.state" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: wiring fanout.state unmarked"; }
  # 17k-bis. THE FAN-OUT GAP RIDES THE SWAP'S RECORD (plan step 5). `unowned`
  # and `unresolved` contributors leave work live and their lane silent while
  # the fan-out still exits 0 -- so the counts must be readable from the swap's
  # own journal, not only from the fanout journal a human has to open.
  #
  # A SYNTHETIC JOURNAL, because the real fan-out path attributes against a live
  # range and cannot be made to produce an unowned site on demand. The helper is
  # the unit under test; the wiring leg above already proves the real fan-out
  # runs at the right moment.
  local GJ="$T/gapjournal"; mkdir -p "$GJ"
  # (#416) the first row is `fanout-start` with rc 0 — a START, which is exactly
  # what that name means after the rename, so this fixture is left as it is.
  printf '%s\n' \
    '{"ts":"t","seq":1,"step":"fanout-start","exit":0,"run":"888"}' \
    '{"ts":"t","seq":2,"step":"unowned","exit":0,"site":"a.rs:1","run":"888","commit":"deadbeefcafe"}' \
    '{"ts":"t","seq":3,"step":"unresolved","exit":0,"uuid":"99999999-8888-7777-6666-555555555555","run":"888","reason":"not-in-store","notified":true}' \
    '{"ts":"t","seq":4,"step":"fanout-end","exit":0,"run":"888","notified":1,"skipped":0,"unowned":1,"unresolved":1}' \
    > "$GJ/fanout-888-1-1.jsonl"
  local _save_jd="$JOURNAL_DIR"; JOURNAL_DIR="$GJ"
  swap_fanout_gap 888
  check_rc "swap-gap-unowned" "${SW_FG_UNOWNED:-x}" "1"
  check_rc "swap-gap-unresolved" "${SW_FG_UNRESOLVED:-x}" "1"
  case "${SW_FG_NAMES:-}" in
    *deadbeefcafe*99999999-8888-7777-6666-555555555555*|*99999999-8888-7777-6666-555555555555*deadbeefcafe*)
      pass=$((pass+1)) ;;
    *) fail=$((fail+1)); echo "SELFTEST FAIL: swap-gap-names-commits (got '${SW_FG_NAMES:-<empty>}'; a count with no commit is unactionable)" ;;
  esac
  # A CLEAN RUN READS 0/0 AND NAMES NOBODY -- the control: the leg above cannot
  # be passing on a helper that always reports a gap.
  printf '%s\n' '{"ts":"t","seq":1,"step":"fanout-end","exit":0,"run":"889","notified":3,"skipped":0,"unowned":0,"unresolved":0}' \
    > "$GJ/fanout-889-1-1.jsonl"
  swap_fanout_gap 889
  check_rc "swap-gap-clean-unowned" "${SW_FG_UNOWNED:-x}" "0"
  check_rc "swap-gap-clean-unresolved" "${SW_FG_UNRESOLVED:-x}" "0"
  check_rc "swap-gap-clean-no-names" "${SW_FG_NAMES:-<none>}" "<none>"
  # AN ABSENT JOURNAL IS 0/0, NOT AN ERROR: this leg reports a gap, it never
  # creates one, and a swap that already stands must not fail over bookkeeping.
  swap_fanout_gap 890
  check_rc "swap-gap-absent-journal" "${SW_FG_UNOWNED:-x}${SW_FG_UNRESOLVED:-x}" "00"
  JOURNAL_DIR="$_save_jd"

  # 17l. NOFANOUT guard: swap completes, fan-out suppressed entirely.
  local SD3="$T/state3"
  mkdir -p "$SD3/tools/ship" "$SD3/backups"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD3/tools/ship/oc-verify-artifact"; chmod +x "$SD3/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD3/tools/ship/oc-seal";     chmod +x "$SD3/tools/ship/oc-seal"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD3/workers-ledger.json"
  echo prev > "$SD3/deployed.sha"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD3" OC_SWAP_TARGET="$T/bin/oc-fake2" \
    OC_SWAP_BACKUP_DIR="$SD3/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_SEAL="$SD3/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD3/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb \
    --run 777 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "wire-nofanout-rc" $rc 0
  check_has "wire-nofanout-complete" "$out" "SWAP COMPLETE"
  [ -z "$(ls "$SD3/oc-deploy/journal/"fanout-777-*.jsonl 2>/dev/null)" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: NOFANOUT still ran fanout"; }
  [ ! -f "$SD3/fanout.state" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: NOFANOUT marked state"; }
  [ ! -s "$NOTIFY_LOG" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: NOFANOUT notified"; }
  # 17p. features-compat gate (HQ law 2026-09-04): swap whose features DROP a
  #      deployed feature is refused rc 4 with markers untouched; the same call
  #      with --allow-features-drop proceeds to SWAP COMPLETE.
  local SD5="$T/state5"
  mkdir -p "$SD5/tools/ship" "$SD5/backups"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD5/tools/ship/oc-verify-artifact"; chmod +x "$SD5/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD5/tools/ship/oc-seal";     chmod +x "$SD5/tools/ship/oc-seal"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD5/workers-ledger.json"
  echo prev > "$SD5/deployed.sha"
  printf '{"sha":"prevprevprevprevprevprevprevprevprevprevprevprevprevprev","run_id":42,"artifact_sha256":"aa","features":"telegram,code-graph","swapped_at":"2026-09-04T06:36:06Z","auth":"auto-swap","prev_sha":"old"}' > "$SD5/deployed.meta.json"
  printf 'v1-artifact' > "$T/art/opencrabs"; chmod +x "$T/art/opencrabs"
  printf 'v0-current' > "$T/bin/oc-fake5"; chmod +x "$T/bin/oc-fake5"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD5" OC_SWAP_TARGET="$T/bin/oc-fake5" \
    OC_SWAP_BACKUP_DIR="$SD5/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_SEAL="$SD5/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD5/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha cccccccccccccccccccccccccccccccccccccccc \
    --run 881 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "featdrop-refused-rc" $rc 4
  check_has "featdrop-refused-msg" "$out" "features-compat gate"
  check_has "featdrop-names-lost" "$out" "code-graph"
  grep -q 'code-graph' "$SD5/deployed.meta.json" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: featdrop refusal mutated meta"; }
  [ ! -f "$SD5/oc-deploy/journal/swap-cccccccc-*.jsonl" ] && [ -z "$(ls "$SD5/oc-deploy/journal/" 2>/dev/null)" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: featdrop refusal wrote a swap journal"; }
  out="$(OC_DEPLOY_STATE_DIR="$SD5" OC_SWAP_TARGET="$T/bin/oc-fake5" \
    OC_SWAP_BACKUP_DIR="$SD5/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_SEAL="$SD5/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD5/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha cccccccccccccccccccccccccccccccccccccccc \
    --run 882 --features telegram --allow-features-drop --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "featdrop-allowed-rc" $rc 0
  check_has "featdrop-allowed-complete" "$out" "SWAP COMPLETE"
  grep -q '"features":"telegram"' "$SD5/deployed.meta.json" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: featdrop allowed did not write meta"; }
  # 17q. additions are NOT drops: same deployed set, wider request passes the gate.
  printf '{"sha":"prevprevprevprevprevprevprevprevprevprevprevprevprevprev","run_id":42,"artifact_sha256":"aa","features":"telegram,code-graph","swapped_at":"2026-09-04T06:36:06Z","auth":"auto-swap","prev_sha":"old"}' > "$SD5/deployed.meta.json"
  out="$(OC_DEPLOY_STATE_DIR="$SD5" OC_SWAP_TARGET="$T/bin/oc-fake5" \
    OC_SWAP_BACKUP_DIR="$SD5/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_SEAL="$SD5/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD5/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha dddddddddddddddddddddddddddddddddddddddd \
    --run 883 --features telegram,code-graph,voice --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "featadd-passes-rc" $rc 0




  # 17t1-17t9. TRUNK VERDICT — "no green trunk, no swap" (ship ontology Phase 4,
  #   2026-11-30; repointed at the CARRIER 2026-12-07). `oc-swap` reads the
  #   post-merge verdict of `.github/workflows/ship-linux.yml` for the VERY
  #   sha it is about to deploy and refuses (rc 4) unless a COMPLETED run names
  #   that sha and concluded success. The point is that the host KEEPS THE LAST GOOD SHA, so
  #   every refusal leg below asserts the marker did NOT advance and the target
  #   binary was NOT replaced — not merely that the exit code was 4.
  #
  #   POSITIVE CONTROLS: 17t1 (green) proves the gate does not block the happy
  #   path, and 17t7 (the audited override) proves the escape hatch works. A
  #   check that can never pass is as broken as one that never fires.
  #   NEGATIVE CONTROLS: 17t2 red, 17t3 absent, 17t4 still-running, 17t5
  #   WRONG-SUBJECT (a GREEN run for a DIFFERENT sha — the leg the whole gate
  #   rests on, because fork main is shared by every lane), 17t6 unreadable
  #   (parse fail, then a failed read), 17t8 TIMEOUT, 17t9 the bare flag.
  local SDTG="$T/state-tg"
  mkdir -p "$SDTG/tools/ship" "$SDTG/backups"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SDTG/tools/ship/oc-verify-artifact"; chmod +x "$SDTG/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SDTG/tools/ship/oc-seal";          chmod +x "$SDTG/tools/ship/oc-seal"
  printf 'v0-current' > "$T/bin/oc-tg"; chmod +x "$T/bin/oc-tg"
  printf 'v1-artifact' > "$T/art/opencrabs"; chmod +x "$T/art/opencrabs"
  local TGSHA="9999999999999999999999999999999999999999"
  local TGPREV="8888888888888888888888888888888888888888"
  # One helper, so every leg below differs ONLY in the gh answer it drives or the
  # flag it passes. It RESETS the state dir each time: a leg that inherited the
  # previous leg's marker would "pass" on state it never produced.
  tg_swap() { # [extra swap-execute args...]
    printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SDTG/workers-ledger.json"
    printf '%s\n' "$TGPREV" > "$SDTG/deployed.sha"
    printf '{"sha":"%s","run_id":42,"artifact_sha256":"aa","features":"telegram","swapped_at":"2026-09-04T06:36:06Z","auth":"auto-swap","prev_sha":"old"}' "$TGPREV" > "$SDTG/deployed.meta.json"
    printf 'v0-current' > "$T/bin/oc-tg"
    rm -rf "$SDTG/oc-deploy/journal" "$SDTG/oc-deploy-shadow.log"
    TGOUT="$(OC_DEPLOY_STATE_DIR="$SDTG" OC_SWAP_TARGET="$T/bin/oc-tg" \
      OC_SWAP_BACKUP_DIR="$SDTG/backups" OC_SWAP_RESTART_CMD=true \
      OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
      OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
      OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
      OC_DEPLOY_SEAL="$SDTG/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SDTG/tools/ship/oc-verify-artifact" \
      "$SWAP_BIN" swap-execute --sha "$TGSHA" --run 886 --features telegram \
      --artifact-dir "$T/art" "$@" 2>"$T/tg.err")"
    TGRC=$?; TGERR="$(cat "$T/tg.err")"
  }
  # 17t1. POSITIVE CONTROL — a completed, successful trunk run for THIS sha lets
  #       the swap through and the marker ADVANCES.
  tg_swap
  check_rc "trunkgate-green-rc" $TGRC 0
  check_has "trunkgate-green-complete" "$TGOUT" "SWAP COMPLETE"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGSHA" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: green trunk did not advance deployed.sha"; }
  # 17t1b. factory #324 — THE SWAP STAMPS ITS OWN DEPLOYED TERMINAL.
  #        Until this existed the only writer of a ship's DEPLOYED row was
  #        oc-ship's LEG5 success path, so a chain killed between dispatch and
  #        confirmation left the manifest at whatever its EXIT trap chose. Both
  #        measured incidents (CHAIN-8aa0bad5/9cf9febe -> CANCELLED,
  #        CHAIN-7d82e63b/7d82e63b -> ABANDONED) ran REAL swaps that this path
  #        completed. The row is read back through oc-ledger's own view, not
  #        through a grep of our stdout: the claim is "a reader selecting
  #        state==DEPLOYED finds exactly one row for this tip", and only the
  #        ledger can answer that.
  TG_EV="$(OC_LEDGER="$SDTG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" \
            events --kind manifest --json 2>/dev/null || echo '[]')"
  _tg_dep_n="$(printf '%s' "$TG_EV" | jq -r --arg s "$TGSHA" \
    '[.[] | select(.state=="DEPLOYED" and .tip==$s)] | length' 2>/dev/null || echo 0)"
  [ "${_tg_dep_n:-0}" = "1" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: the verified-GREEN swap did not stamp exactly one DEPLOYED manifest row for $TGSHA (got ${_tg_dep_n:-none}; manifest: $(printf '%s' "$TG_EV" | jq -c '[.[]|{state,tip}]' 2>/dev/null | cut -c1-240))"; }
  # The row must be the SWAP's, naming the run and features it actually
  # performed — an anonymous DEPLOYED row is not evidence of anything.
  printf '%s' "$TG_EV" | jq -e --arg s "$TGSHA" \
    '[.[] | select(.state=="DEPLOYED" and .tip==$s)][0]
     | (.by | test("oc-swap")) and (.what | test("run=886")) and (.what | test("features=telegram"))' >/dev/null 2>&1 \
    && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: the DEPLOYED row does not name the swap's own run/features/tool (row: $(printf '%s' "$TG_EV" | jq -c --arg s "$TGSHA" '[.[]|select(.state=="DEPLOYED" and .tip==$s)][0]' 2>/dev/null | cut -c1-300))"; }
  # The measured facts the row claims must be in it: this is the sentence a
  # later reader quotes when asked "did the markers get written?".
  printf '%s' "$TG_EV" | jq -e --arg s "$TGSHA" \
    '[.[] | select(.state=="DEPLOYED" and .tip==$s)][0]
     | (.what | test("deployed.sha")) and (.what | test("deployed.meta.json"))' >/dev/null 2>&1 \
    && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: the DEPLOYED row does not name the markers that were written"; }
  # 17t2. RED trunk -> rc 4, marker UNMOVED, binary UNREPLACED, and the message
  #       names the verdict, the run, the workflow, the sha and the remedy.
  export OC_TEST_TRUNK_CONCL=failure
  tg_swap
  unset OC_TEST_TRUNK_CONCL
  check_rc "trunkgate-red-rc" $TGRC 4
  check_has "trunkgate-red-msg" "$TGERR" "trunk gate (ship ontology Phase 4)"
  check_has "trunkgate-red-names-run" "$TGERR" "run 992"
  check_has "trunkgate-red-names-workflow" "$TGERR" "ship-linux.yml"
  check_has "trunkgate-red-names-sha" "$TGERR" "$TGSHA"
  check_has "trunkgate-red-names-remedy" "$TGERR" "--allow-red-trunk"
  check_has "trunkgate-red-token" "$TGERR" "OC_DEPLOY_GATE=red-trunk"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: red-trunk refusal MOVED deployed.sha"; }
  [ "$(cat "$T/bin/oc-tg")" = "v0-current" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: red-trunk refusal replaced the binary"; }
  grep -q 'trunk-gate-red' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: red-trunk refusal left no shadow row"; }
  [ -z "$(ls "$SDTG/oc-deploy/journal/" 2>/dev/null)" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: red-trunk refusal wrote a swap journal"; }
  # 17t2b. THE ONTOLOGY TERMINAL, RED ONLY. A red verdict is a MEASUREMENT (a
  #        completed run named this sha and said not-success), so the manifest
  #        terminal FAILED_TRUNK_RED must be stamped. Read back through the
  #        ledger itself, not through a grep of our own stdout: the claim is
  #        "a reader selecting state==FAILED_TRUNK_RED finds this row", and only
  #        the ledger's own view can answer that.
  TG_EV="$(OC_LEDGER="$SDTG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" \
            events --kind manifest --json 2>/dev/null || echo '[]')"
  _tg_red_n="$(printf '%s' "$TG_EV" | jq -r '[.[] | select(.state=="FAILED_TRUNK_RED")] | length' 2>/dev/null || echo 0)"
  [ "${_tg_red_n:-0}" = "1" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: red-trunk refusal did not stamp exactly one FAILED_TRUNK_RED manifest row (got ${_tg_red_n:-none})"; }
  printf '%s' "$TG_EV" | jq -e '[.[] | select(.state=="FAILED_TRUNK_RED")][0]
      | (.what | test("run=992")) and (.what | test("'"$TGSHA"'")) and (.by | test("oc-swap"))' >/dev/null 2>&1 \
    && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: FAILED_TRUNK_RED row does not name the run, the sha and the tool (row: $(printf '%s' "$TG_EV" | jq -c '[.[]|select(.state=="FAILED_TRUNK_RED")][0]' 2>/dev/null))"; }
  # 17t3. ABSENT — no run names this sha at all (the gate never ran on it).
  export OC_TEST_TRUNK_EMPTY=1
  tg_swap
  unset OC_TEST_TRUNK_EMPTY
  check_rc "trunkgate-absent-rc" $TGRC 4
  check_has "trunkgate-absent-msg" "$TGERR" "NO completed run"
  check_has "trunkgate-absent-verdict" "$TGERR" "is absent"
  # 17t3b. ABSENT MUST NOT STAMP THE RED TERMINAL. This is the whole point of
  #        the distinction: "the gate never ran" is a MISSING measurement, and
  #        recording it as FAILED_TRUNK_RED would tell every downstream reader
  #        that this sha was proven red when in fact nobody ever looked. tg_swap
  #        resets the ledger each leg, so zero rows here means THIS leg wrote none.
  TG_EV="$(OC_LEDGER="$SDTG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" \
            events --kind manifest --json 2>/dev/null || echo '[]')"
  _tg_abs_n="$(printf '%s' "$TG_EV" | jq -r '[.[] | select(.state=="FAILED_TRUNK_RED")] | length' 2>/dev/null || echo 0)"
  [ "${_tg_abs_n:-1}" = "0" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: an ABSENT trunk verdict stamped FAILED_TRUNK_RED (${_tg_abs_n:-?} rows) — 'never measured' was recorded as 'measured red'"; }
  # ---- factory #403: THE ABSENCE THAT IS FINAL SAYS SO ----------------------
  #
  # MEASURED (issue #403, 2026-12-14, PID 773383, CHAIN-900a753e): 144 swap
  # hand-offs in 56 minutes on ONE sha, 74 of them this `absent` refusal, on a
  # sha that had become an ANCESTOR of trunk and could never be the tip again.
  # The refusal itself is right (rc 4, deployed.sha does not advance) — what was
  # missing is the DISCRIMINATOR. `absent` covers two different facts:
  #   (1) the read SUCCEEDED and the API answered that no run names this sha
  #       with nothing in flight -> FINAL. Waiting cannot change it, and a
  #       caller that re-arms re-measures the same answer forever.
  #   (2) the read failed, timed out, returned garbage, or a run is still in
  #       flight -> a MISSING measurement (#327/#1162). Waiting CAN change it
  #       and the caller must keep retrying.
  # The shadow reason is now the discriminator: `trunk-gate-absent-terminal` for
  # (1), the plain `trunk-gate-absent` for (2). These legs assert BOTH halves —
  # a fixture that wrote the terminal token on every absent path would pass the
  # positive arms below and turn every legitimate retry into a dead end, so the
  # negative arms are the ones that make the positive arms mean anything.
  grep -q 'trunk-gate-absent-terminal' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: a FINAL absent trunk verdict wrote no trunk-gate-absent-terminal row (shadow: $(tail -2 "$SDTG/oc-deploy-shadow.log" 2>/dev/null | tr '\n' '|'))"; }
  check_has "trunkgate-absent-terminal-says-final" "$TGERR" "this absence is FINAL"
  # 17t3d. THE MEASUREMENT IS IN THE MESSAGE, NOT ASSUMED. The sha above is not
  #        in any repo, so the behind-tip note must be ABSENT — the tool may only
  #        claim "can never be the tip" when git proves it. An unconditional
  #        "behind trunk" sentence in the refusal would be a lie for every sha
  #        that is simply not the tip yet, so this arm is the anti-vacuity
  #        control for the arm that follows.
  case "$TGERR" in *"is an ANCESTOR of origin/main"*) { fail=$((fail+1)); echo "SELFTEST FAIL: the refusal claimed the sha is behind the trunk tip with no repo to measure it in"; } ;;
                  *) pass=$((pass+1)) ;; esac
  # 17t3e. CANCELLED-ONLY IS FINAL TOO. Same absence, other shape: every run
  #        this sha ever had was cancelled by the concurrency rule and nothing is
  #        in flight. That is decided, not pending — a caller that re-arms it
  #        spins exactly as #403 measured.
  export OC_TEST_TRUNK_CONCL=cancelled
  tg_swap
  unset OC_TEST_TRUNK_CONCL
  check_rc "trunkgate-cancelled-terminal-rc" $TGRC 4
  grep -q 'trunk-gate-absent-terminal' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: a cancelled-only absent verdict (measured, nothing in flight) wrote no trunk-gate-absent-terminal row"; }
  check_has "trunkgate-cancelled-terminal-says-final" "$TGERR" "this absence is FINAL"
  # 17t3f. NOT FINAL: a run STILL IN FLIGHT. This is #1162's class and the whole
  #        reason the token exists — the sha's gate is going, so waiting WILL
  #        change the answer and the caller must keep retrying. The plain token
  #        must be written and the terminal one must NOT.
  export OC_TEST_TRUNK_CONCL=in_progress OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=2
  tg_swap
  unset OC_TEST_TRUNK_CONCL OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-inflight-not-terminal-rc" $TGRC 4
  grep -q 'trunk-gate-absent-terminal' "$SDTG/oc-deploy-shadow.log" 2>/dev/null \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: a run STILL IN FLIGHT was recorded as a FINAL absence — every retry for a live gate would now be refused as decided"; } \
    || pass=$((pass+1))
  grep -q 'trunk-gate-absent' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: the in-flight absence wrote no shadow row at all"; }
  # 17t3g. NOT FINAL: the READ ITSELF FAILED (#327's class). "I could not ask"
  #        is a missing measurement, never a decided one.
  export OC_TEST_TRUNK_FAIL=1
  tg_swap
  unset OC_TEST_TRUNK_FAIL
  grep -q 'trunk-gate-absent-terminal' "$SDTG/oc-deploy-shadow.log" 2>/dev/null \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: a FAILED trunk-gate read was recorded as a FINAL absence"; } \
    || pass=$((pass+1))
  # 17t3h. NOT FINAL: the read returned garbage (parse fail). Same rule.
  export OC_TEST_TRUNK_GARBAGE=1
  tg_swap
  unset OC_TEST_TRUNK_GARBAGE
  grep -q 'trunk-gate-absent-terminal' "$SDTG/oc-deploy-shadow.log" 2>/dev/null \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: an unparseable trunk-gate read was recorded as a FINAL absence"; } \
    || pass=$((pass+1))
  # 17t3i. THE BEHIND-TIP MEASUREMENT, POSITIVE CONTROL. #403's own case: the sha
  #        is an ANCESTOR of origin/main, so it can never be the tip again. The
  #        refusal must SAY SO — and say so only on git's proof (a positive
  #        `merge-base --is-ancestor`), which is what the control above pins.
  #        Fixture: a real two-commit repo, the sha under test is the FIRST
  #        commit and origin/main is the second.
  if command -v git >/dev/null 2>&1; then
    _tg_repo="$T/tg-behind-repo"
    rm -rf "$_tg_repo"; mkdir -p "$_tg_repo"
    git init -q "$_tg_repo"
    git -C "$_tg_repo" config user.email t@t; git -C "$_tg_repo" config user.name t
    echo one > "$_tg_repo/f.txt"; git -C "$_tg_repo" add -A
    git -C "$_tg_repo" commit -qm 'behind'
    _tg_behind_sha="$(git -C "$_tg_repo" rev-parse HEAD)"
    echo two >> "$_tg_repo/f.txt"; git -C "$_tg_repo" add -A
    git -C "$_tg_repo" commit -qm 'tip'
    git -C "$_tg_repo" update-ref refs/remotes/origin/main "$(git -C "$_tg_repo" rev-parse HEAD)"
    _tg_sha_save="$TGSHA"; TGSHA="$_tg_behind_sha"
    export OC_TEST_TRUNK_EMPTY=1 OC_DEPLOY_REPO="$_tg_repo"
    tg_swap
    unset OC_TEST_TRUNK_EMPTY OC_DEPLOY_REPO
    TGSHA="$_tg_sha_save"
    check_has "trunkgate-terminal-names-behind-tip" "$TGERR" "is an ANCESTOR of origin/main"
    check_has "trunkgate-terminal-names-remedy" "$TGERR" "land and ship the newer trunk tip"
    grep -q 'trunk-gate-absent-terminal' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: the behind-tip refusal wrote no trunk-gate-absent-terminal row"; }
  fi

  # 17t4. STILL RUNNING is NOT green — an in-flight trunk run must not ship.
  #       #1162 changed only WHEN this answer arrives: the gate now WAITS for a
  #       run that is still in flight (bounded by OC_SWAP_TRUNK_WAIT) instead of
  #       refusing on the first read, so this leg pins the wait to 2 s and the
  #       refusal still lands — rc 4, marker unmoved, message naming the run.
  export OC_TEST_TRUNK_CONCL=in_progress OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=2
  tg_swap
  unset OC_TEST_TRUNK_CONCL OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-pending-rc" $TGRC 4
  check_has "trunkgate-pending-msg" "$TGERR" "in flight"
  check_has "trunkgate-pending-names-run" "$TGERR" "run 991"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: an in-flight trunk run let deployed.sha advance"; }
  # 17t4e-17t4g. #1162 — AN UNFINISHED MEASUREMENT IS NOT A FINAL ONE
  #       (2026-12-02). Measured: a ship chain died 2026-12-02T01:22:25Z after 12
  #       swap polls refusing `trunk-gate-absent`, while run 46784506389 for that
  #       very sha concluded SUCCESS at 01:48:55Z — the gate was still RUNNING
  #       (~42 min) when the poll window closed. The reader was already honest
  #       (absent + a message naming the in-flight run); the CALLER collapsed
  #       "not measured yet" into "refused", so the chain died on an unfinished
  #       measurement.
  #        17t4e in flight, then GREEN          -> the swap PROCEEDS
  #        17t4f in flight, deadline expires    -> rc 4 naming the run + elapsed
  #        17t4g cancelled, NOTHING in flight   -> rc 4 IMMEDIATELY (#292 guard)
  #       17t4g is the NEUTER CONTROL's counterpart: it must stay green in BOTH
  #       arms of the fix, because #292's cancelled-run semantics may not move.
  #
  # 17t4e. IN FLIGHT, THEN GREEN. `OC_TEST_TRUNK_FLIP=1` answers in_progress on
  #        the first read and success on the second, so "the swap proceeded" is
  #        only reachable by actually RE-READING after the wait — the one thing
  #        the old code could not do. The counter file proves the second read
  #        happened, so this leg cannot pass on a single lucky green.
  : > "$T/tg.flip.counter"
  export OC_TEST_TRUNK_FLIP=1 OC_TEST_TRUNK_COUNTER="$T/tg.flip.counter" \
         OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=30
  tg_swap
  unset OC_TEST_TRUNK_FLIP OC_TEST_TRUNK_COUNTER OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-inflight-green-rc" $TGRC 0
  check_has "trunkgate-inflight-green-complete" "$TGOUT" "SWAP COMPLETE"
  check_has "trunkgate-inflight-green-waited" "$TGERR" "is still in flight; waiting"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGSHA" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a trunk run that went in-flight -> green did not advance deployed.sha"; }
  _tg_reads="$(cat "$T/tg.flip.counter" 2>/dev/null || echo 0)"
  [ "${_tg_reads:-0}" -ge 2 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 the swap proceeded without RE-READING the trunk gate (reads=${_tg_reads:-0}) — it cannot have seen the run conclude"; }
  # 17t4e2. IN FLIGHT, THEN RED. The wait must hand the verdict to the ORDINARY
  #         red path — FAILED_TRUNK_RED stamped, rc 4, marker unmoved — because a
  #         run that concludes red IS a measurement about the tree. A wait that
  #         swallowed the red (e.g. by re-labelling it `absent`) would let a
  #         genuinely red trunk through on a retry, which is worse than the
  #         defect being fixed.
  : > "$T/tg.flipred.counter"
  export OC_TEST_TRUNK_FLIP=1 OC_TEST_TRUNK_FLIP_RED=1 OC_TEST_TRUNK_COUNTER="$T/tg.flipred.counter" \
         OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=30
  tg_swap
  unset OC_TEST_TRUNK_FLIP OC_TEST_TRUNK_FLIP_RED OC_TEST_TRUNK_COUNTER OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-inflight-red-rc" $TGRC 4
  check_has "trunkgate-inflight-red-verdict" "$TGERR" "is red"
  check_has "trunkgate-inflight-red-names-run" "$TGERR" "run 997"
  check_has "trunkgate-inflight-red-concl" "$TGERR" "concluded 'failure'"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a trunk run that went in-flight -> red MOVED deployed.sha"; }
  TG_EV="$(OC_LEDGER="$SDTG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" \
            events --kind manifest --json 2>/dev/null || echo '[]')"
  _tg_fr_n="$(printf '%s' "$TG_EV" | jq -r '[.[] | select(.state=="FAILED_TRUNK_RED")] | length' 2>/dev/null || echo 0)"
  [ "${_tg_fr_n:-0}" = "1" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a trunk run that concluded RED after the wait did not stamp exactly one FAILED_TRUNK_RED row (got ${_tg_fr_n:-none})"; }
  # 17t4f. IN FLIGHT FOREVER, DEADLINE EXPIRES. The refusal must name the RUN,
  #        the ELAPSED wait and the RE-READ command: an operator reading this
  #        needs to know it was an unfinished measurement, not a red tree, and
  #        how to answer the question later. It must NOT stamp
  #        FAILED_TRUNK_RED — nothing was measured red.
  export OC_TEST_TRUNK_CONCL=in_progress OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=2
  tg_swap
  unset OC_TEST_TRUNK_CONCL OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-inflight-expire-rc" $TGRC 4
  check_has "trunkgate-inflight-expire-not-decided" "$TGERR" "is absent — STILL NOT DECIDED"
  check_has "trunkgate-inflight-expire-names-run" "$TGERR" "run 991"
  check_has "trunkgate-inflight-expire-names-elapsed" "$TGERR" "still in flight after waiting 2s"
  check_has "trunkgate-inflight-expire-names-budget" "$TGERR" "OC_SWAP_TRUNK_WAIT=2"
  check_has "trunkgate-inflight-expire-names-reread" "$TGERR" "Re-read it with: gh run list"
  check_has "trunkgate-inflight-expire-token" "$TGERR" "OC_DEPLOY_GATE=red-trunk"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a wait-expiry refusal MOVED deployed.sha"; }
  [ "$(cat "$T/bin/oc-tg")" = "v0-current" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a wait-expiry refusal replaced the binary"; }
  grep -q 'trunk-gate-absent-wait-expired' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a wait-expiry refusal left no shadow row"; }
  TG_EV="$(OC_LEDGER="$SDTG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" \
            events --kind manifest --json 2>/dev/null || echo '[]')"
  _tg_exp_n="$(printf '%s' "$TG_EV" | jq -r '[.[] | select(.state=="FAILED_TRUNK_RED")] | length' 2>/dev/null || echo 0)"
  [ "${_tg_exp_n:-1}" = "0" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a WAIT EXPIRY stamped FAILED_TRUNK_RED (${_tg_exp_n:-?} rows) — an unfinished measurement was recorded as 'measured red'"; }
  # 17t4h. #327 — A READ THAT FAILS ONCE, THEN SUCCEEDS (2026-12-06).
  #        The measured shape: the gate was IN FLIGHT and healthy, ONE re-read
  #        hit `net/http: TLS handshake timeout`, and the wait ended 2160 s short
  #        of its own 2700 s budget while `die 4` claimed the verdict was absent.
  #        Read sequence here: read 1 = in flight (run 997, so the wait engages),
  #        read 2 = FAILS rc 1, read 3 = success. The leg can only pass if the
  #        loop RETRIES past the failure: the pre-#327 `[ -n TG_PENDING_ID ] ||
  #        break` ends the wait at read 2 and refuses. The FAIL counter proves a
  #        read happened AFTER the failed one, so this cannot pass on a lucky
  #        single green — and the verdict reached is the gate's REAL one.
  : > "$T/tg.flaky.counter"; : > "$T/tg.flaky.failcounter"
  export OC_TEST_TRUNK_FLIP=1 OC_TEST_TRUNK_COUNTER="$T/tg.flaky.counter" \
         OC_TEST_TRUNK_FAIL_AT=2 OC_TEST_TRUNK_FAILCOUNTER="$T/tg.flaky.failcounter" \
         OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=30
  tg_swap
  unset OC_TEST_TRUNK_FLIP OC_TEST_TRUNK_COUNTER OC_TEST_TRUNK_FAIL_AT \
        OC_TEST_TRUNK_FAILCOUNTER OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-readflaky-rc" $TGRC 0
  check_has "trunkgate-readflaky-complete" "$TGOUT" "SWAP COMPLETE"
  check_has "trunkgate-readflaky-retried" "$TGERR" "the re-read FAILED"
  check_has "trunkgate-readflaky-names-cause" "$TGERR" "TLS handshake timeout"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGSHA" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #327 a trunk read that failed once then succeeded did not advance deployed.sha"; }
  _tg_flaky_n="$(cat "$T/tg.flaky.failcounter" 2>/dev/null || echo 0)"
  [ "${_tg_flaky_n:-0}" -ge 2 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #327 the wait did not RE-READ after the failed read (reads=${_tg_flaky_n:-0}, want >=2) — one transient failure still ends it"; }
  # 17t4i. #327 — A READ THAT FAILS FOR THE WHOLE BUDGET. The gate is in flight
  #        (read 1 = 991), then EVERY later read fails. The wait must burn its
  #        budget and die rc 4 naming the READ FAILURE — not claiming the verdict
  #        is absent, which is the lie measured on 2026-12-06. It must also NOT
  #        stamp FAILED_TRUNK_RED: nothing was measured red.
  : > "$T/tg.readdead.failcounter"
  export OC_TEST_TRUNK_CONCL=in_progress OC_TEST_TRUNK_FAIL_FROM=2 \
         OC_TEST_TRUNK_FAILCOUNTER="$T/tg.readdead.failcounter" \
         OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=2
  tg_swap
  unset OC_TEST_TRUNK_CONCL OC_TEST_TRUNK_FAIL_FROM OC_TEST_TRUNK_FAILCOUNTER \
        OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-readdead-rc" $TGRC 4
  check_has "trunkgate-readdead-names-read" "$TGERR" "the trunk-gate READ for $TGSHA FAILED"
  check_has "trunkgate-readdead-names-cause" "$TGERR" "TLS handshake timeout"
  check_has "trunkgate-readdead-names-elapsed" "$TGERR" "after waiting 2s"
  check_has "trunkgate-readdead-names-budget" "$TGERR" "OC_SWAP_TRUNK_WAIT=2"
  check_has "trunkgate-readdead-names-run" "$TGERR" "run 991"
  check_has "trunkgate-readdead-token" "$TGERR" "OC_DEPLOY_GATE=red-trunk"
  # the message must NOT read as a verdict about the tree: no "absent — STILL
  # NOT DECIDED" (the in-flight wording) and no "is absent —" at all.
  case "$TGERR" in
    *"is absent — STILL NOT DECIDED"*)
      fail=$((fail+1)); echo "SELFTEST FAIL: #327 a read-failure expiry claimed the verdict was ABSENT — that blames the trunk for a network fault";;
    *) pass=$((pass+1));;
  esac
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #327 a read-failure expiry MOVED deployed.sha"; }
  grep -q 'trunk-gate-read-failed-wait-expired' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #327 a read-failure expiry left no shadow row of its own"; }
  TG_EV="$(OC_LEDGER="$SDTG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" \
            events --kind manifest --json 2>/dev/null || echo '[]')"
  _tg_rd_n="$(printf '%s' "$TG_EV" | jq -r '[.[] | select(.state=="FAILED_TRUNK_RED")] | length' 2>/dev/null || echo 0)"
  [ "${_tg_rd_n:-1}" = "0" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #327 a READ FAILURE stamped FAILED_TRUNK_RED (${_tg_rd_n:-?} rows) — an unreadable gate was recorded as 'measured red'"; }
  # 17t4g. #292 REGRESSION GUARD — CANCELLED, NOTHING IN FLIGHT. There is no run
  #        left to wait for, so this must refuse IMMEDIATELY: the budget below is
  #        600 s and the poll 30 s, so a wait that wrongly engaged would take at
  #        least 30 s. Ten seconds of headroom separates "refused at once" from
  #        "entered the wait". This leg MUST stay green in the neutered arm.
  export OC_TEST_TRUNK_CONCL=cancelled OC_SWAP_TRUNK_POLL=30 OC_SWAP_TRUNK_WAIT=600
  _tg_t0="$(date +%s)"
  tg_swap
  _tg_dt=$(( $(date +%s) - _tg_t0 ))
  unset OC_TEST_TRUNK_CONCL OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-cancelled-nowait-rc" $TGRC 4
  check_has "trunkgate-cancelled-nowait-absent" "$TGERR" "is absent"
  check_has "trunkgate-cancelled-nowait-names-run" "$TGERR" "cancelled run(s) 994"
  [ "$_tg_dt" -lt 10 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a cancelled run with NOTHING in flight WAITED ${_tg_dt}s instead of refusing immediately — the #292 semantics moved"; }
  grep -q 'trunk-gate-absent-wait-expired' "$SDTG/oc-deploy-shadow.log" 2>/dev/null \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: #1162 a cancelled-with-nothing-in-flight refusal entered the WAIT path"; } \
    || pass=$((pass+1))
  # 17t4b-17t4d. #292 — A CANCELLED RUN IS NOT A VERDICT (2026-12-01).
  #       `quick-build-linux.yml` declares `concurrency: {group:
  #       quick-build-linux-${{ github.event_name == 'push' && 'push' ||
  #       github.run_id }}, cancel-in-progress: ${{ github.event_name == 'push' }}`,
  #       so every push to main CANCELS the in-flight run for the previous tip. That run
  #       is `status=completed, conclusion=cancelled` — an artifact of the
  #       concurrency rule, not a statement about the tree — and the pre-#292
  #       selector (`select(.status == "completed")`) took it as the verdict.
  #       Measured: deployed.sha stuck at 86ca1932 while origin/main reached
  #       f1373864 (14 commits undeployed, five chains dead at LEG5/LEG4 between
  #       10:48Z and 14:10Z), every refusal quoting a cancelled run.
  #
  #       THREE legs, because one direction is not a proof:
  #        17t4b cancelled only, nothing in flight  -> ABSENT (was: red)
  #        17t4c cancelled + newer run in flight    -> ABSENT, names the cancel
  #        17t4d cancelled NEWEST + failure older   -> still RED on the failure
  #       17t4d is the GUARD: it is what reddens a "blanket any-cancel => absent"
  #       fix, which would hang the swap in the opposite direction. It sits
  #       beside 17t2 (a lone failure) so the failure arm is pinned twice.
  export OC_TEST_TRUNK_CONCL=cancelled
  tg_swap
  unset OC_TEST_TRUNK_CONCL
  check_rc "trunkgate-cancelled-rc" $TGRC 4
  check_has "trunkgate-cancelled-not-red" "$TGERR" "is absent"
  check_has "trunkgate-cancelled-names-class" "$TGERR" "CANCELLED by the workflow's concurrency rule"
  check_has "trunkgate-cancelled-names-run" "$TGERR" "cancelled run(s) 994"
  check_has "trunkgate-cancelled-no-inflight" "$TGERR" "NO run for this sha is in flight"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cancelled-run refusal MOVED deployed.sha"; }
  # the cancelled arm must NOT stamp the red terminal: nothing was measured.
  TG_EV="$(OC_LEDGER="$SDTG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" \
            events --kind manifest --json 2>/dev/null || echo '[]')"
  _tg_can_n="$(printf '%s' "$TG_EV" | jq -r '[.[] | select(.state=="FAILED_TRUNK_RED")] | length' 2>/dev/null || echo 0)"
  [ "${_tg_can_n:-1}" = "0" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: a CANCELLED-only trunk verdict stamped FAILED_TRUNK_RED (${_tg_can_n:-?} rows) — a superseded run was recorded as 'measured red'"; }
  # #1162: this shape HAS a run in flight (995), so the gate now WAITS on it
  # before refusing. The budget is pinned here so the leg stays fast; the
  # refusal it asserts is unchanged, and 17t4g above pins the no-run shape to
  # refuse IMMEDIATELY.
  export OC_TEST_TRUNK_CONCL=cancelled_inflight OC_SWAP_TRUNK_POLL=1 OC_SWAP_TRUNK_WAIT=2
  tg_swap
  unset OC_TEST_TRUNK_CONCL OC_SWAP_TRUNK_POLL OC_SWAP_TRUNK_WAIT
  check_rc "trunkgate-cancelled-inflight-rc" $TGRC 4
  check_has "trunkgate-cancelled-inflight-verdict" "$TGERR" "is absent"
  check_has "trunkgate-cancelled-inflight-names-run" "$TGERR" "cancelled run(s) 994"
  check_has "trunkgate-cancelled-inflight-names-pending" "$TGERR" "Run 995 in_progress is in flight"
  export OC_TEST_TRUNK_CONCL=cancelled_failure
  tg_swap
  unset OC_TEST_TRUNK_CONCL
  check_rc "trunkgate-cancelled-failure-rc" $TGRC 4
  check_has "trunkgate-cancelled-failure-verdict" "$TGERR" "is red"
  check_has "trunkgate-cancelled-failure-names-run" "$TGERR" "run 992"
  check_has "trunkgate-cancelled-failure-names-concl" "$TGERR" "concluded 'failure'"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cancelled+failure refusal MOVED deployed.sha"; }
  # 17t5. WRONG SUBJECT — a GREEN run for a DIFFERENT sha must not speak for this
  #       one. Without the client-side headSha re-check this leg SHIPS (rc 0): it
  #       is the difference between "the trunk is green" and "SOME commit's trunk
  #       is green", and fork main is shared by every lane.
  export OC_TEST_TRUNK_WRONGSUBJ=1
  tg_swap
  unset OC_TEST_TRUNK_WRONGSUBJ
  check_rc "trunkgate-wrongsubject-rc" $TGRC 4
  check_has "trunkgate-wrongsubject-msg" "$TGERR" "NO completed run"
  # 17t6. UNREADABLE — a non-array read and a FAILED read are both ABSENT. Never a
  #       silent pass, and gh's own words survive into the message.
  export OC_TEST_TRUNK_GARBAGE=1
  tg_swap
  unset OC_TEST_TRUNK_GARBAGE
  check_rc "trunkgate-garbage-rc" $TGRC 4
  check_has "trunkgate-garbage-msg" "$TGERR" "not a JSON array"
  export OC_TEST_TRUNK_FAIL=1
  tg_swap
  unset OC_TEST_TRUNK_FAIL
  check_rc "trunkgate-readfail-rc" $TGRC 4
  check_has "trunkgate-readfail-msg" "$TGERR" "HTTP 502"
  # 17t8. TIMEOUT — bounded by OC_SWAP_TRUNK_TIMEOUT, and a timeout is an ABSENT
  #       verdict with its own message; an unbounded read would HANG the ship.
  export OC_SWAP_TRUNK_TIMEOUT=1 OC_TEST_TRUNK_SLEEP=10
  tg_swap
  unset OC_SWAP_TRUNK_TIMEOUT OC_TEST_TRUNK_SLEEP
  check_rc "trunkgate-timeout-rc" $TGRC 4
  check_has "trunkgate-timeout-msg" "$TGERR" "TIMED OUT"
  [ "$(cat "$SDTG/deployed.sha")" = "$TGPREV" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: timeout refusal moved deployed.sha"; }
  # 17t7. POSITIVE CONTROL for the escape hatch — the same red trunk with
  #       --allow-red-trunk "<justification>" ships anyway, LOUDLY, with the
  #       actor, and the shadow row says OVERRIDE rather than plain refusal.
  export OC_TEST_TRUNK_CONCL=failure
  tg_swap --allow-red-trunk "selftest: gate itself is broken" --actor selftest
  unset OC_TEST_TRUNK_CONCL
  check_rc "trunkgate-override-rc" $TGRC 0
  check_has "trunkgate-override-complete" "$TGOUT" "SWAP COMPLETE"
  check_has "trunkgate-override-warning" "$TGERR" "OVERRIDDEN"
  check_has "trunkgate-override-justification" "$TGERR" "gate itself is broken"
  check_has "trunkgate-override-actor" "$TGERR" "actor=selftest"
  grep -q 'trunk-gate-red-override' "$SDTG/oc-deploy-shadow.log" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: override not journaled as an override"; }
  # 17t9. the override cannot be used BARE — rc 2 at the arg boundary, so there
  #       is no silent bypass and no justification-less override on the record.
  tg_swap --allow-red-trunk
  check_rc "trunkgate-override-nojust-rc" $TGRC 2
  check_has "trunkgate-override-nojust-token" "$TGERR" "TRUNK-GATE=override-needs-justification"
  # 17t0. DRILL skips the gate exactly as the features-compat gate is skipped: a
  #       drill installs a byte-copy of the running binary and needs no verdict.
  #       Driven with a RED stub, so a gate that ran anyway would die here.
  export OC_TEST_TRUNK_CONCL=failure
  tg_swap --drill
  unset OC_TEST_TRUNK_CONCL
  check_rc "trunkgate-drill-rc" $TGRC 0

  # 17r-17u. #766 fork-release publish tail (design fork#766, owner-approved
  #      2026-10-04T21:14:29Z). The swap path publishes the ALREADY-VERIFIED
  #      binary as fork release assets and is NON-FATAL by contract.
  #        17r create path (both tags new)
  #        17s idempotent republish (immutable SKIPPED, rolling clobbered)
  #        17t publish FAILURE tolerated — ship still GREEN, rc 0
  #        17u negative control — guard ON => zero gh release calls
  local SD7="$T/state7" RELCAP="$T/relcap"
  mkdir -p "$SD7/tools/ship" "$SD7/backups" "$RELCAP/in" "$RELCAP/x" "$T/crepo"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD7/tools/ship/oc-verify-artifact"; chmod +x "$SD7/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD7/tools/ship/oc-seal";     chmod +x "$SD7/tools/ship/oc-seal"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD7/workers-ledger.json"
  echo prev > "$SD7/deployed.sha"
  printf '{"sha":"prevprevprevprevprevprevprevprevprevprevprevprevprevprev","run_id":42,"artifact_sha256":"aa","features":"telegram","swapped_at":"2026-09-04T06:36:06Z","auth":"auto-swap","prev_sha":"old"}' > "$SD7/deployed.meta.json"
  printf '{"cycle":352,"deployed_sha":"prevprevprevprevprevprevprevprevprevprevprevprevprevprev"}' > "$SD7/baseline.json"
  printf 'version = "0.5.4"\n' > "$T/crepo/Cargo.toml"   # release name source
  printf 'v1-artifact' > "$T/art/opencrabs"; chmod +x "$T/art/opencrabs"
  printf 'v0-current'  > "$T/bin/oc-fake7";  chmod +x "$T/bin/oc-fake7"
  _oc766_pub() { # $1=sha $2=run $3=rel-exists $4=rel-fail $5=nopublish
    OC_DEPLOY_STATE_DIR="$SD7" OC_SWAP_TARGET="$T/bin/oc-fake7" \
    OC_SWAP_BACKUP_DIR="$SD7/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_SEAL="$SD7/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD7/tools/ship/oc-verify-artifact" \
    OC_DEPLOY_REPO="$T/crepo" OC_DEPLOY_NOPUBLISH="${5:-0}" \
    OC_TEST_REL_EXISTS="${3:-}" OC_TEST_REL_FAIL="${4:-}" OC_TEST_REL_CAPTURE="$RELCAP/in" \
    "$SWAP_BIN" swap-execute --sha "$1" --run "$2" --features telegram --artifact-dir "$T/art" 2>&1
  }
  # 17r. create path: neither tag exists -> BOTH releases created; name carries
  #      <upstream-version>+fork.<cycle+1> (0.5.4 from Cargo.toml, 352 from
  #      baseline -> 353; ONE derivation, #434).
  : > "$GH_LOG"; : > "$NOTIFY_LOG"; rm -f "$RELCAP/in"/*
  out="$(_oc766_pub e111111111111111111111111111111111111111 901 "" "")"; rc=$?
  check_rc "publish-create-rc" $rc 0
  check_has "publish-create-complete" "$out" "SWAP COMPLETE"
  grep -q "release create fork-e111111" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: publish did not create the immutable tag"; }
  grep -q "release create fork-latest" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: publish did not create the rolling tag"; }
  grep -q "0.5.4+fork.353" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: release name is not <version>+fork.<cycle+1> (got: $(grep -o '0\.[0-9.]*+fork\.[0-9]*' "$GH_LOG" | head -1))"; }
  grep -q "publish=rc=0" "$SD7/workers-ledger.json" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: swap-result stamp does not carry publish=rc=0"; }
  # 17r-bis. the published tarball IS the verified binary (D1: build nothing).
  if tar -xzf "$RELCAP/in/opencrabs-fork-linux-amd64.tar.gz" -C "$RELCAP/x" 2>/dev/null; then
    [ "$(sha256sum "$RELCAP/x/opencrabs" | cut -d' ' -f1)" = "$(sha256sum "$T/art/opencrabs" | cut -d' ' -f1)" ] \
      && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: published tarball != verified binary"; }
  else fail=$((fail+1)); echo "SELFTEST FAIL: published asset is not a readable tar.gz"; fi
  grep -q "$(sha256sum "$RELCAP/in/opencrabs-fork-linux-amd64.tar.gz" | cut -d' ' -f1)" "$RELCAP/in/SHA256SUMS" 2>/dev/null \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: SHA256SUMS does not cover the tarball"; }
  [ -s "$RELCAP/in/build-flags.txt" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: build-flags.txt asset missing/empty"; }
  # 17s. idempotent republish: both tags exist -> immutable SKIPPED, rolling clobbered.
  : > "$GH_LOG"
  out="$(_oc766_pub e222222222222222222222222222222222222222 902 "fork-latest fork-e222222" "")"; rc=$?
  check_rc "publish-idem-rc" $rc 0
  grep -q "release create fork-e222222" "$GH_LOG" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: immutable tag re-created on republish"; } || pass=$((pass+1))
  grep -q "release upload fork-latest" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: rolling tag not re-uploaded"; }
  # 17s-bis. #362 — the EDIT path must RE-POINT target_commitish. `gh release
  #      edit` is the only call that writes the release OBJECT's target field;
  #      the tag-ref PATCH above moves the REF and leaves the object naming the
  #      sha it was CREATED at (measured live 2026-12-10: target_commitish
  #      b7470b56 from October under assets minutes old). Because the field is
  #      written at creation only, --target must be passed on EVERY re-publish.
  #
  #      The pattern is anchored on `release edit fork-latest` on purpose: the
  #      tag-move PATCH line ALREADY carries `sha=e2222…`, so a bare
  #      `grep e2222 "$GH_LOG"` would pass with the flag missing and the defect
  #      intact. This leg reds if --target is dropped from the edit (verified by
  #      the mutation control: removing it from a copy of the tree fails here).
  grep -q 'release edit fork-latest .*--target e222222222222222222222222222222222222222' "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #362 release edit fork-latest did not carry --target <deployed sha> — target_commitish stays frozen at creation"; }
  # 17t. FAILURE TOLERATED (operative rule): gh release fails -> ship STILL rc 0,
  #      the failure is RECORDED, and the swap is NOT rolled back.
  : > "$GH_LOG"
  out="$(_oc766_pub e333333333333333333333333333333333333333 903 "" 1)"; rc=$?
  check_rc "publish-fail-tolerated-rc" $rc 0
  check_has "publish-fail-complete" "$out" "SWAP COMPLETE"
  grep -q "publish=rc=1" "$SD7/workers-ledger.json" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: tolerated publish failure not recorded"; }
  [ "$(cat "$SD7/deployed.sha")" = "e333333333333333333333333333333333333333" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: publish failure rolled back the swap"; }
  # 17u. NEGATIVE CONTROL: guard ON -> ZERO gh release calls (proves 17r's hits
  #      are the publish leg's, not ambient). publish=skipped in the stamp.
  : > "$GH_LOG"
  out="$(_oc766_pub e444444444444444444444444444444444444444 904 "" "" 1)"; rc=$?
  check_rc "publish-guard-rc" $rc 0
  check_has "publish-guard-complete" "$out" "SWAP COMPLETE"
  if grep -qE 'release (create|upload)' "$GH_LOG"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: NOPUBLISH=1 still called gh release"
  else pass=$((pass+1)); fi
  grep -q "publish=skipped" "$SD7/workers-ledger.json" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: guard run did not record publish=skipped"; }
  # 17w. TASK 15 + #434 — the publish leg writes the cycle bump into the TREE.
  #      The counter moved into the tree (`fork-cycle`), so the publish leg is
  #      its only writer: after a successful publish the tree must hold the
  #      cycle the release was named with (N), so the NEXT build of a descendant
  #      derives N+1 from the tree the runner also sees. A publish that releases
  #      +fork.N without writing N would make the next publish name N again — a
  #      collision is_newer_release reports forever — so the bump is retried
  #      every publish until it lands.
  #      #434: it is built ON the fetched origin/main tip in the object store and
  #      pushed by sha, NOT committed on this checkout and pushed HEAD:main —
  #      see 17w-e.
  local BREPO="$T/brepo" BREMOTE="$T/bremote.git" BSHA=""
  rm -rf "$BREPO" "$BREMOTE"
  git init -q --bare "$BREMOTE" 2>/dev/null
  git init -q "$BREPO" 2>/dev/null
  _bc() { git -C "$BREPO" -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }
  printf 'version = "0.5.4"\n' > "$BREPO/Cargo.toml"
  printf '352\n' > "$BREPO/fork-cycle"
  _bc add -A >/dev/null 2>&1; _bc commit -qm seed >/dev/null 2>&1
  BSHA="$(_bc rev-parse HEAD)"
  case "$BSHA" in *[!0-9a-f]*|"") fail=$((fail+1)); echo "SELFTEST FAIL: 17w fixture sha missing"; ;; esac
  _bc remote add origin "$BREMOTE" >/dev/null 2>&1
  _bc push -q origin HEAD:main >/dev/null 2>&1
  _pub2() { # $1=sha $2=run $3=nopublish $4=nobump $5=state-dir (default SD7; a fresh dir per leg, since a swap writes deployed.sha into it)
    local _SD="${5:-$SD7}"
    OC_DEPLOY_STATE_DIR="$_SD" OC_SWAP_TARGET="$T/bin/oc-fake7" \
    OC_SWAP_BACKUP_DIR="$SD7/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_SEAL="$SD7/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD7/tools/ship/oc-verify-artifact" \
    OC_DEPLOY_REPO="$BREPO" OC_DEPLOY_NOPUBLISH="${3:-0}" OC_DEPLOY_NOBUMP="${4:-0}" \
    OC_TEST_REL_EXISTS="" OC_TEST_REL_FAIL="" OC_TEST_REL_CAPTURE="$RELCAP/in" \
    "$SWAP_BIN" swap-execute --sha "$1" --run "$2" --features telegram --artifact-dir "$T/art" 2>&1
  }
  # POSITIVE CONTROL: the fixture tree really carries 352, or every assertion
  # below could pass against a repo that never had the counter.
  [ "$(cat "$BREPO/fork-cycle")" = "352" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w positive control - fixture fork-cycle is not 352"; }
  # 17w-a. publish of a tree at 352 -> release named 0.5.4+fork.353 (offset 1),
  #        THEN the bump commit puts 353 in origin/main's tree. The bump is NOT
  #        committed on this checkout: HEAD and the worktree file stay put — the
  #        tree on the remote is the counter's truth (#434).
  : > "$GH_LOG"; rm -f "$RELCAP/in"/*
  mkdir -p "$T/state7a/tools/ship" "$T/state7a/backups"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$T/state7a/workers-ledger.json"
  echo prev > "$T/state7a/deployed.sha"
  printf 'v1-artifact' > "$T/art/opencrabs"
  out="$(_pub2 "$BSHA" 911 "" "" "$T/state7a")"; rc=$?
  check_rc "17w-a publish rc" $rc 0
  grep -q "0.5.4+fork.353" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-a release not named from the pre-bump tree counter (got: $(grep -o '0\.[0-9.]*+fork\.[0-9]*' "$GH_LOG" | head -1))"; }
  _bc fetch -q origin >/dev/null 2>&1
  [ "$(_bc show origin/main:fork-cycle 2>/dev/null | tr -dc '0-9')" = "353" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-a bump commit not pushed to origin/main"; }
  [ "$(cat "$BREPO/fork-cycle")" = "352" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-a the bump wrote the LOCAL worktree file (got '$(cat "$BREPO/fork-cycle"') — the counter's truth is the tree, not this checkout)"; }
  grep -q "publish: fork-cycle bumped to 353" <<<"$out" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-a bump not announced: $(grep -i 'fork-cycle' <<<"$out" | head -2 | tr '\n' ' ')"; }
  # 17w-b. idempotent re-publish of the SAME sha: the tree now names 353 and the
  #        release for this sha exists -> the bump must SKIP, not double-commit.
  local B_HEAD1; B_HEAD1="$(_bc rev-parse HEAD)"
  mkdir -p "$T/state7b/tools/ship" "$T/state7b/backups"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$T/state7b/workers-ledger.json"
  echo prev > "$T/state7b/deployed.sha"
  printf 'v1-artifact' > "$T/art/opencrabs"
  out="$(_pub2 "$BSHA" 912 "" "" "$T/state7b")"; rc=$?
  check_rc "17w-b republish rc" $rc 0
  [ "$(_bc rev-parse HEAD)" = "$B_HEAD1" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-b idempotent republish moved HEAD"; }
  _bc fetch -q origin >/dev/null 2>&1
  [ "$(_bc show origin/main:fork-cycle 2>/dev/null | tr -dc '0-9')" = "353" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-b origin/main:fork-cycle moved on the idempotent republish (got '$(_bc show origin/main:fork-cycle 2>/dev/null | tr -dc '0-9')')"; }
  grep -q "publish: fork-cycle already names 353" <<<"$out" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-b the idempotent skip was silent: $(grep -i 'fork-cycle' <<<"$out" | head -2 | tr '\n' ' ')"; }
  # 17w-c. OC_DEPLOY_NOBUMP=1 -> no bump commit: the release still publishes.
  _bc reset -q --hard "$BSHA" >/dev/null 2>&1   # tree back to 352
  _bc push -q -f origin HEAD:main >/dev/null 2>&1
  : > "$GH_LOG"
  mkdir -p "$T/state7c/tools/ship" "$T/state7c/backups"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$T/state7c/workers-ledger.json"
  echo prev > "$T/state7c/deployed.sha"
  printf 'v1-artifact' > "$T/art/opencrabs"
  out="$(_pub2 "$BSHA" 913 0 1 "$T/state7c")"; rc=$?
  check_rc "17w-c nobump rc" $rc 0
  [ "$(cat "$BREPO/fork-cycle")" = "352" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-c NOBUMP bumped anyway"; }
  grep -q "release create fork-$(_bc rev-parse --short=7 HEAD 2>/dev/null || echo none)" "$GH_LOG" \
    || grep -q "0.5.4+fork.353" "$GH_LOG" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-c NOBUMP suppressed the release itself"; }
  # 17w-e. #434 — THE DEFECT ITSELF: a checkout BEHIND origin/main. That is the
  #        NORMAL state of the live box after any landing (measured: 49 commits
  #        behind). The old leg wrote the local file, committed on HEAD and
  #        pushed HEAD:main ff-only — rejected BY CONSTRUCTION, warned, returned
  #        0, so the counter froze at 553 across 49 commits and 27 releases
  #        shared one name. The bump is now built on the FETCHED origin/main tip
  #        in the object store and pushed by sha. Asserted: it LANDS, it lands ON
  #        the advanced tip (so it cannot race the next landing), and this
  #        checkout's HEAD does NOT move.
  local BREPO2="$T/brepo2" ADV_TIP="" B_HEAD2=""
  rm -rf "$BREPO2"
  # Deterministic, not `git clone`: $BREMOTE was `git init --bare`'d so its HEAD
  # may name a branch that does not exist, and a clone of that leaves an unborn
  # checkout whose commit would be an ORPHAN — the ancestry assertion below
  # would then be measuring the wrong thing.
  git init -q -b main "$BREPO2" 2>/dev/null
  git -C "$BREPO2" remote add origin "$BREMOTE" 2>/dev/null
  git -C "$BREPO2" fetch -q origin main 2>/dev/null
  git -C "$BREPO2" reset -q --hard origin/main 2>/dev/null
  printf 'advance\n' > "$BREPO2/landing.txt"
  git -C "$BREPO2" -c user.email=t@t -c user.name=t -c commit.gpgsign=false \
      add -A >/dev/null 2>&1
  git -C "$BREPO2" -c user.email=t@t -c user.name=t -c commit.gpgsign=false \
      commit -q -m "another landing" >/dev/null 2>&1
  ADV_TIP="$(git -C "$BREPO2" rev-parse HEAD 2>/dev/null)"
  git -C "$BREPO2" push -q origin HEAD:main >/dev/null 2>&1
  B_HEAD2="$(_bc rev-parse HEAD)"
  # $BREPO must have SEEN the new tip, without merging it: that is the live box
  # after a landing (it fetched, its HEAD is behind). Without this fetch the
  # object does not exist here and the ancestry assertion below dies with rc 128
  # ("Not a valid commit name") instead of measuring anything.
  _bc fetch -q origin main >/dev/null 2>&1
  # POSITIVE CONTROL: the fixture really IS behind its remote. Without it the
  # leg could pass against a checkout that was up to date all along.
  if [ -n "$ADV_TIP" ] && [ "$B_HEAD2" != "$ADV_TIP" ] \
     && _bc merge-base --is-ancestor "$B_HEAD2" "$ADV_TIP" >/dev/null 2>&1; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: 17w-e fixture is not behind origin/main (HEAD=$B_HEAD2 tip=$ADV_TIP)"
  fi
  : > "$GH_LOG"
  mkdir -p "$T/state7e/tools/ship" "$T/state7e/backups"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$T/state7e/workers-ledger.json"
  echo prev > "$T/state7e/deployed.sha"
  printf 'v1-artifact' > "$T/art/opencrabs"
  out="$(_pub2 "$BSHA" 915 "" "" "$T/state7e")"; rc=$?
  check_rc "17w-e behind-checkout publish rc" $rc 0
  _bc fetch -q origin >/dev/null 2>&1
  [ "$(_bc show origin/main:fork-cycle 2>/dev/null | tr -dc '0-9')" = "353" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-e the bump did NOT land from a behind checkout (origin/main:fork-cycle='$(_bc show origin/main:fork-cycle 2>/dev/null | tr -dc '0-9')') — the counter is frozen"; }
  [ "$(_bc rev-parse origin/main^ 2>/dev/null)" = "$ADV_TIP" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-e the bump was not built ON the remote tip (parent=$(_bc rev-parse origin/main^ 2>/dev/null) tip=$ADV_TIP) — it would race a concurrent landing"; }
  [ "$(_bc rev-parse HEAD 2>/dev/null)" = "$B_HEAD2" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-e the bump moved this checkout's HEAD"; }
  # 17w-d. NEGATIVE CONTROL for the whole family: the OLD legs' repo (no
  #        fork-cycle file) must still publish and still SKIP the bump quietly,
  #        which is what makes 17r pass unchanged.
  # Own sha AND own state dir: the #72 leg below re-uses e555 against SD7, and a
  # swap writes deployed.sha into the state dir it is given -- consuming e555
  # here (or in SD7) would make the later leg's pre-flight refuse with rc 2.
  mkdir -p "$T/state7d/tools/ship" "$T/state7d/backups"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$T/state7d/workers-ledger.json"
  echo prev > "$T/state7d/deployed.sha"
  printf 'v1-artifact' > "$T/art/opencrabs"
  # The sha must EXIST in $T/crepo: `git show <sha>:Cargo.toml` and the bump
  # leg's `git show <sha>:fork-cycle` both read $REPO's object store, and a
  # fabricated hash falls through to the baseline fallback NOTE instead of
  # the branch this leg asserts (the fork-cycle-missing WARNING). $T/crepo is
  # a plain dir for every other leg (they all use fake shas), so init it HERE
  # only. Later legs keep using fake shas, which still fall back the same way.
  git -C "$T/crepo" rev-parse --git-dir >/dev/null 2>&1 || git -C "$T/crepo" init -q
  git -C "$T/crepo" add Cargo.toml 2>/dev/null || true
  git -C "$T/crepo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false \
      commit -q --allow-empty -m "17w-d legacy tree" || true
  local DSHA; DSHA="$(git -C "$T/crepo" rev-parse HEAD)"
  out="$(OC_DEPLOY_STATE_DIR="$T/state7d" OC_SWAP_TARGET="$T/bin/oc-fake7" \
    OC_SWAP_BACKUP_DIR="$T/state7d/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_SEAL="$SD7/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD7/tools/ship/oc-verify-artifact" \
    OC_DEPLOY_REPO="$T/crepo" OC_DEPLOY_NOPUBLISH=0 \
    "$SWAP_BIN" swap-execute --sha "$DSHA" --run 914 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "17w-d legacy-repo publish rc" $rc 0
  [ -f "$T/crepo/fork-cycle" ] \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-d bump created a fork-cycle in a repo that had none"; } || pass=$((pass+1))
  grep -q "fork-cycle missing" <<<"$out" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 17w-d the no-counter skip was silent: publish-tail=[$(grep -i 'publish\|fork-cycle\|bump\|WARNING\|missing' <<<"$out" | tail -4 | tr '\n' '|')]"; }
  # 17v. #72 — the carrier dispatch carries the fork release identity, and it is
  #      the SAME string the publish leg names the release with. Both legs are
  #      driven from ONE fixture ($SD7: version 0.5.4, cycle 352), so "same by
  #      construction" is MEASURED rather than agreed. Both legs now name 353
  #      (352 + the ONE _FORK_CYCLE_OFFSET) from the same untouched fixture;
  #      the seal simulation that used to sit between them is GONE (#434)
  #      because it only existed to paper over the two legs disagreeing.
  #      The
  #      flag is gated on the
  #      carrier's own declaration: an undeclared input is a hard 422 that would
  #      break EVERY ship, so a transition carrier must get the OLD form + a NOTE.
  local FV72="" PN72=""
  # Positive control: the fixture's pre-seal counter is 352. Without this the
  # dispatch expectation below could pass against a fixture that never read it.
  local CYC72
  CYC72="$(jq -r .cycle "$SD7/baseline.json")"
  [ "$CYC72" = "352" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #72 fixture baseline cycle is '$CYC72', expected 352 (positive control)"; }
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD7" OC_DEPLOY_REPO="$T/crepo" \
    OC_DEPLOY_REMOTE="$T/remote.git" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" \
    OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_CARRIER_FORK_VERSION=1 \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "72-dispatch-rc" $rc 0
  # Dispatch runs BEFORE the seal, so it must inject the cycle the seal WILL write (352+1).
  check_has "72-dispatch-echo" "$out" "carrier fork_version=0.5.4+fork.353"
  FV72="$(grep -o 'fork_version=[^ ]*' "$GH_LOG" | head -1 | sed 's/^fork_version=//')"
  [ "$FV72" = "0.5.4+fork.353" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #72 dispatch did not carry -f fork_version=0.5.4+fork.353 (got '${FV72:-<none>}')"; }
  # NO seal simulation here any more (#434). It existed ONLY because the two
  # legs disagreed by construction: dispatch applied the +1, publish applied 0,
  # so the fixture had to move the counter between them to make the two strings
  # meet. With ONE offset, both legs read the SAME counter and name the SAME
  # string — a simulation would now BUY a mismatch rather than hide one.
  # publish leg, SAME fixture, same counter: the release title must be the identical string
  out="$(_oc766_pub e555555555555555555555555555555555555555 905 "" "")"; rc=$?
  check_rc "72-publish-rc" $rc 0
  PN72="$(grep 'release create fork-latest' "$GH_LOG" | sed -n 's/.*--title \([^ ]*\) .*/\1/p' | head -1)"
  [ -n "$PN72" ] && [ "$PN72" = "$FV72" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #72 release name '$PN72' != dispatched fork_version '$FV72' (ONE derivation, two consumers)"; }
  # transition carrier (input NOT declared): ship still succeeds, passes NO flag,
  # and says why — this is the state the carrier is in right now.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD7" OC_DEPLOY_REPO="$T/crepo" \
    OC_DEPLOY_REMOTE="$T/remote.git" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" \
    OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "72-transition-rc" $rc 0
  grep -q 'fork_version=' "$GH_LOG" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: #72 passed fork_version to a carrier that does not declare it (422 on every ship)"; } || pass=$((pass+1))
  check_has "72-transition-note" "$out" "declares no fork_version input"
  # undecidable contract: the carrier yml read FAILS. Refusing is the only
  # honest answer — passing blind is a 422 on every ship, omitting blind ships a
  # binary whose version never matches its release name. Must NOT dispatch.
  : > "$GH_LOG"
  out="$(cd "$T/repo" && OC_DEPLOY_STATE_DIR="$SD7" OC_DEPLOY_REPO="$T/crepo" \
    OC_DEPLOY_REMOTE="$T/remote.git" OC_DEPLOY_VALIDATE="$SD/tools/val-ok" \
    OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_CARRIER="$SD/tools/carrier" \
    OC_TEST_CARRIER_YML_FAIL=1 \
    "$BUILD_BIN" ship --sha "$SHA2" --allow-ungated-push "selftest fixture: local temp repo, no live gate exists" --execute --wait 0 2>&1)"; rc=$?
  check_rc "72-undecidable-rc" $rc 2
  check_has "72-undecidable-msg" "$out" "refusing to dispatch blind"
  grep -q 'workflow run' "$GH_LOG" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: #72 dispatched despite an UNREADABLE carrier contract (blind guess either way)"; } || pass=$((pass+1))
  # 17n. sidecar sync (#47): OPT-IN fan-out (OC_SWAP_SIDECARS=2, owner order
  #      2026-12-15 / factory#405 — the gate is back; the #345 glob widening is
  #      KEPT). Two things are pinned here, and the SECOND is the defect the
  #      battery used to be blind to:
  #        (i)  a STALE non-primary unit is restarted and re-verified, an
  #             in-sync unit is left alone, the PRIMARY unit is never touched;
  #        (ii) the HYPHEN-LESS `opencrabs.service` is a CANDIDATE at all.
  #      (ii) is why the shim below is a real `systemctl` on PATH rather than a
  #      fixed lister: it is handed the tool's OWN pattern and applies GLOB
  #      semantics to it. The pre-#345 pattern `opencrabs-*.service` cannot
  #      match `opencrabs.service`, so this leg reddens on it (restarted=0) and
  #      greens only on a pattern that matches both shapes. A fixed-output
  #      lister would pass either way — that was the blindness.
  #      `=2` (force) is what opts a sandbox target in; unset/0/1 are asserted
  #      to SKIP in 17o/17o-bis below.
  local SD4="$T/state4" SCJ P345
  mkdir -p "$SD4/tools/ship" "$SD4/backups" "$SD4/proc/111" "$SD4/proc/222" "$SD4/bin"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD4/tools/ship/oc-verify-artifact"; chmod +x "$SD4/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD4/tools/ship/oc-seal";     chmod +x "$SD4/tools/ship/oc-seal"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD4/workers-ledger.json"
  echo prev > "$SD4/deployed.sha"
  printf 'v1-artifact' > "$T/art/opencrabs"          # restamp: 17l consumed prior artifact
  printf 'v0-current'  > "$T/bin/oc-fake2"; chmod +x "$T/bin/oc-fake2"
  printf 'v1-artifact' > "$SD4/bin/fresh"            # sidecar binary after its restart == deployed content
  printf 'v0-stale'    > "$SD4/bin/stale"
  ln -sf "$SD4/bin/stale"  "$SD4/proc/111/exe"       # opencrabs.service        -> STALE
  ln -sf "$T/bin/oc-fake2" "$SD4/proc/222/exe"       # opencrabs-family.service -> in-sync AFTER install
  # The `systemctl` this leg puts on PATH. It answers exactly the four verbs
  # sidecar_sync issues, and the LISTER arm applies the pattern it was GIVEN —
  # `case` on an unquoted pattern IS shell glob matching, i.e. the same
  # semantics `systemctl list-units <glob>` has.
  cat > "$SD4/bin/systemctl" <<'SCTL'
#!/usr/bin/env bash
units="opencrabs.service opencrabs-family.service opencrabs-ops.service"
case "${2:-}" in
  list-units)
    for a; do pat="$a"; done
    printf '%s\n' "$pat" > "${SC_PATTERN:?}"
    for u in $units; do case "$u" in $pat) echo "$u";; esac; done
    exit 0 ;;
  is-active)  echo active; exit 0 ;;
  show|restart)
    unit=""; for a; do unit="$a"; done     # the unit is always the LAST argv
    if [ "${2:-}" = "show" ]; then
      case "$unit" in
        opencrabs.service) echo 111 ;;
        opencrabs-family.service) echo 222 ;;
        *) echo 0 ;;
      esac
      exit 0
    fi
    echo "$unit" >> "${SC_RESTARTS:?}"
    [ "$unit" = opencrabs.service ] && ln -sf "${SC_FRESH:?}" "${SC_PROC:?}/111/exe"
    exit 0 ;;
esac
exit 1
SCTL
  chmod +x "$SD4/bin/systemctl"
  : > "$SD4/sc-restarts.log"; : > "$SD4/sc-pattern"
  : > "$NOTIFY_LOG"
  out="$(PATH="$SD4/bin:$PATH" OC_DEPLOY_STATE_DIR="$SD4" OC_SWAP_TARGET="$T/bin/oc-fake2" \
    OC_SWAP_BACKUP_DIR="$SD4/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_PID_CMD="echo 222" OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_SWAP_SIDECARS=2 OC_SWAP_SIDECAR_LISTER= \
    SC_PATTERN="$SD4/sc-pattern" SC_RESTARTS="$SD4/sc-restarts.log" \
    SC_FRESH="$SD4/bin/fresh" SC_PROC="$SD4/proc" \
    OC_SWAP_PRIMARY_UNIT=opencrabs-ops.service \
    OC_SWAP_PROC_PREFIX="$SD4/proc" \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_REPO="$T/crepo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_SEAL="$SD4/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD4/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha cccccccccccccccccccccccccccccccccccccccc \
    --run 778 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "sidecar-green-rc" $rc 0
  check_has "sidecar-complete" "$out" "SWAP COMPLETE"
  # (ii) THE GLOB, asserted on the pattern the tool actually passed: it must be
  # able to match the hyphen-less unit. This is the discriminator for #345 —
  # `opencrabs-*.service` fails it, `opencrabs*.service` passes.
  P345="$(cat "$SD4/sc-pattern" 2>/dev/null)"
  if [ -n "$P345" ]; then
    case opencrabs.service in $P345) pass=$((pass+1)) ;; \
      *) fail=$((fail+1)); echo "SELFTEST FAIL: sidecar lister pattern '$P345' cannot match the hyphen-less default-profile unit opencrabs.service (#345)" ;; esac
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: sidecar lister never ran — the real systemctl branch is not covered"
  fi
  # (i) the counts: exactly one stale unit bounced, one in-sync left alone, and
  # the primary (opencrabs-ops.service) excluded — it would be a third candidate
  # if the exclusion were dropped.
  check_has "sidecar-summary" "$out" "SIDECAR SYNC: restarted=1 in_sync=1 failed=0"
  grep -qx "opencrabs.service" "$SD4/sc-restarts.log" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: stale sidecar (opencrabs.service) not restarted"; }
  grep -q "opencrabs-family.service" "$SD4/sc-restarts.log" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: in-sync sidecar was restarted"; } || pass=$((pass+1))
  grep -q "opencrabs-ops.service" "$SD4/sc-restarts.log" \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: the PRIMARY unit was treated as a sidecar"; } || pass=$((pass+1))
  SCJ="$(grep -l '"step":"sidecar-sync"' "$SD4"/oc-deploy/journal/*.jsonl 2>/dev/null | head -1)"
  [ -n "$SCJ" ] && grep -q '"action":"restarted"' "$SCJ" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: sidecar-sync journal line missing"; }
  # 17o. sidecar guard: sandbox default (SIDECARS unset) => sidecars SKIPPED,
  #      zero restarts even though units would look stale. The lister is CLEARED
  #      so a missing gate would really restart (the harness floor would
  #      otherwise mask it as "no candidates") — the gate is the discriminator.
  printf 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\n' > "$SD4/deployed.sha"  # reset: guard (13b) rejects same-sha re-swap
  ln -sf "$SD4/bin/stale" "$SD4/proc/111/exe"        # opencrabs.service STALE again
  out="$(PATH="$SD4/bin:$PATH" OC_DEPLOY_STATE_DIR="$SD4" OC_SWAP_TARGET="$T/bin/oc-fake2" \
    OC_SWAP_BACKUP_DIR="$SD4/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_SWAP_SIDECAR_LISTER= \
    SC_PATTERN="$SD4/sc-pattern" SC_RESTARTS="$SD4/sc-restarts.log" \
    SC_FRESH="$SD4/bin/fresh" SC_PROC="$SD4/proc" \
    OC_SWAP_PRIMARY_UNIT=opencrabs-ops.service OC_SWAP_PROC_PREFIX="$SD4/proc" \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_REPO="$T/crepo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_SEAL="$SD4/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD4/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha cccccccccccccccccccccccccccccccccccccccc \
    --run 779 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "sidecar-guard-rc" $rc 0
  N_SC="$(grep -h '"step":"sidecar-sync"' "$SD4"/oc-deploy/journal/*.jsonl 2>/dev/null | grep -c 'drill-or-sandbox-or-disabled')"
  [ "$N_SC" -ge 1 ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: sandbox sidecar guard did not skip"; }
  [ "$(wc -l < "$SD4/sc-restarts.log")" = "1" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: guard run performed sidecar restarts"; }
  # 17o-bis. opt-in gate default: unset/0 skip on ANY target, and =1 skips when
  #      the target is not the prod binary (only =2 forces). The retired ruling's
  #      shape (owner order 2026-12-15, factory#405): with the fan-out off the
  #      siblings sit stale until an explicit restart.
  #
  #      A literal prod `SWAP_TARGET` is deliberately NOT used: a swap installs
  #      over its target, so naming /usr/local/bin/opencrabs would replace the
  #      live binary from inside a test. The source guard below is the part a
  #      fixture cannot fake: the switch must exist in the tool.
  printf 'cccccccccccccccccccccccccccccccccccccccc\n' > "$SD4/deployed.sha"  # reset same-sha guard
  ln -sf "$SD4/bin/stale" "$SD4/proc/111/exe"        # STALE again
  out="$(PATH="$SD4/bin:$PATH" OC_DEPLOY_STATE_DIR="$SD4" OC_SWAP_TARGET="$T/bin/oc-fake2" \
    OC_SWAP_BACKUP_DIR="$SD4/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_SWAP_SIDECARS=0 OC_SWAP_SIDECAR_LISTER= \
    SC_PATTERN="$SD4/sc-pattern" SC_RESTARTS="$SD4/sc-restarts.log" \
    SC_FRESH="$SD4/bin/fresh" SC_PROC="$SD4/proc" \
    OC_SWAP_PRIMARY_UNIT=opencrabs-ops.service OC_SWAP_PROC_PREFIX="$SD4/proc" \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_REPO="$T/crepo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_SEAL="$SD4/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD4/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha dddddddddddddddddddddddddddddddddddddddd \
    --run 780 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "sidecar-gate-inert-rc" $rc 0
  N_SC2="$(grep -h '"step":"sidecar-sync"' "$SD4"/oc-deploy/journal/*.jsonl 2>/dev/null | grep -c 'drill-or-sandbox-or-disabled')"
  [ "$N_SC2" -ge 2 ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: OC_SWAP_SIDECARS=0 did not skip the fan-out"; }
  [ "$(wc -l < "$SD4/sc-restarts.log")" = "1" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: OC_SWAP_SIDECARS=0 run restarted a sidecar"; }
  # =1 is "prod target only" — on a sandbox target it must skip too.
  printf 'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee\n' > "$SD4/deployed.sha"
  ln -sf "$SD4/bin/stale" "$SD4/proc/111/exe"
  out="$(PATH="$SD4/bin:$PATH" OC_DEPLOY_STATE_DIR="$SD4" OC_SWAP_TARGET="$T/bin/oc-fake2" \
    OC_SWAP_BACKUP_DIR="$SD4/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_SWAP_SIDECARS=1 OC_SWAP_SIDECAR_LISTER= \
    SC_PATTERN="$SD4/sc-pattern" SC_RESTARTS="$SD4/sc-restarts.log" \
    SC_FRESH="$SD4/bin/fresh" SC_PROC="$SD4/proc" \
    OC_SWAP_PRIMARY_UNIT=opencrabs-ops.service OC_SWAP_PROC_PREFIX="$SD4/proc" \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_REPO="$T/crepo" OC_DEPLOY_REMOTE="$T/remote.git" \
    OC_DEPLOY_SEAL="$SD4/tools/ship/oc-seal" OC_DEPLOY_ARTVERIFY="$SD4/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha ffffffffffffffffffffffffffffffffffffffff \
    --run 781 --features telegram --artifact-dir "$T/art" 2>&1)"; rc=$?
  check_rc "sidecar-gate-prodonly-rc" $rc 0
  N_SC3="$(grep -h '"step":"sidecar-sync"' "$SD4"/oc-deploy/journal/*.jsonl 2>/dev/null | grep -c 'drill-or-sandbox-or-disabled')"
  [ "$N_SC3" -ge 3 ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: OC_SWAP_SIDECARS=1 on a sandbox target did not skip the fan-out (prod-only carve-out missing)"; }
  [ "$(wc -l < "$SD4/sc-restarts.log")" = "1" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: OC_SWAP_SIDECARS=1 run restarted a sidecar on a sandbox target"; }
  # the switch itself must exist in the tool: the arms above can only see the
  # values they happen to pass, while this sees every value.
  [ "$(grep -c 'OC_SWAP_SIDECARS' "$SRC_SWAP" 2>/dev/null || true)" -ge 1 ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: oc-swap does not reference OC_SWAP_SIDECARS — the opt-in gate is gone (#405)"; }
  # 17m. poll RED scan (issue #24 wiring): latest failed carrier run fans out
  #      (blame path via 9001 annotations); second poll is idempotent no-op.
  rm -f "$SD/oc-deploy/journal/"fanout-888-*.jsonl   # clear piggyback noise from earlier poll cases
  printf '%s\n' "$(git -C "$T/redw1" rev-parse HEAD)" > "$SD/red-head"
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc1" OC_DEPLOY_REMOTE="$T/red1.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" "$STATUS_BIN" poll 2>&1)"; rc=$?
  check_rc "poll-redscan-rc" $rc 0
  check_has "poll-redscan-line" "$out" "RED scan: run=888"
  check_has "poll-redscan-notified" "$out" "notified=1"
  grep -q "cccccccc-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: RED scan did not notify culprit"; }
  jq -e '.runs["888"]' "$SD/fanout.state" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: RED scan state unmarked"; }
  # 17m-bis. (#932 REGRESSION CONTROL) A MISSING decoder must NOT refuse a RED run.
  # red_leg needs no decoder at all (it reads the jobs list and runs git blame), so
  # the entry guard is deliberately loud-but-not-fatal: refusing at entry would take
  # away a path that works. 10f-ter alone cannot see that regression -- it passes
  # whether the guard fires at entry or on the success arm -- so this arm is the one
  # that discriminates, and it uses the SAME noembed tree 10f-ter built ($ND).
  : > "$NOTIFY_LOG"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc1" OC_DEPLOY_REMOTE="$T/red1.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    "$ND/tools/ship/oc-fanout" fanout --run 676 2>&1)"; rc=$?
  check_rc "noembed-red-attrs-rc" $rc 0
  check_has "noembed-red-warns" "$out" "oc-embed.sh"
  case "$out" in
    *"broken LOCAL TOOL TREE"*) fail=$((fail+1)); echo "SELFTEST FAIL: #932 a missing decoder REFUSED a red run — red_leg needs no decoder, so the guard narrowed a path that works";;
    *) pass=$((pass+1));;
  esac
  grep -q "cccccccc-1111" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #932 a missing decoder suppressed RED blame attribution (no culprit notified)"; }
  jq -e '.runs["676"]' "$SD/fanout.state" >/dev/null 2>&1 && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #932 a missing decoder left the red run UNMARKED — attribution would repeat forever"; }
  local NJ1 NJ2 NEWJ
  NJ1="$(ls "$SD/oc-deploy/journal/"fanout-888-*.jsonl 2>/dev/null | wc -l)"
  out="$(OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_REPO="$T/redc1" OC_DEPLOY_REMOTE="$T/red1.git" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" "$STATUS_BIN" poll 2>&1)"; rc=$?
  check_rc "poll-redscan-idem-rc" $rc 0
  check_has "poll-redscan-idem" "$out" "reason=done"
  # issue #42: every invocation journals its outcome — the no-op re-run writes
  # exactly ONE new journal (the skip line), never a duplicate sweep
  NJ2="$(ls "$SD/oc-deploy/journal/"fanout-888-*.jsonl 2>/dev/null | wc -l)"
  NEWJ="$(ls -t "$SD/oc-deploy/journal/"fanout-888-*.jsonl 2>/dev/null | head -1)"
  { [ "$NJ2" = "$((NJ1+1))" ] && grep -q '"reason":"done"' "$NEWJ"; } \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: idempotent RED scan journal wrong (before=$NJ1 after=$NJ2 skipline=$(grep -c '"reason":"done"' "$NEWJ" 2>/dev/null || echo na))"; }
  # 17m-ter (TRUNK GATE RED SCAN) was DELETED with the block it tested (owner order
  # 2026-12-07): the post-merge verdict moved to the CARRIER workflow, whose RED scan
  # is the carrier block above (already covered by 17m/17m-bis), so there is no
  # second workflow to scan and no second fanout path to assert.
  # 17g. concurrent fanouts (issue #42 flock): two sweeps on the same run
  #      -> exactly one delivery set; the loser exits 0 reason=inflight.
  #      notify-slow sleeps 1s per call so the winner's lock hold (~2s)
  #      overlaps the loser's flock attempt.
  : > "$NOTIFY_LOG"
  cat > "$SD/notify-slow" <<'NSTUB'
#!/usr/bin/env bash
echo "$*" >> "${NOTIFY_LOG:?}"
sleep 1
for last; do :; done
[ "$last" = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb" ] && exit 2
exit 0
NSTUB
  chmod +x "$SD/notify-slow"
  local FOUTA FOUTB PA PB RCA RCB
  OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    OC_DEPLOY_NOTIFY="$SD/notify-slow" "$FANOUT_BIN" fanout --run 789 >"$T/fanout-a.out" 2>&1 & PA=$!
  OC_DEPLOY_STATE_DIR="$SD" OC_DEPLOY_GH="$SD/gh" OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" \
    OC_DEPLOY_NOTIFY="$SD/notify-slow" "$FANOUT_BIN" fanout --run 789 >"$T/fanout-b.out" 2>&1 & PB=$!
  wait "$PA"; RCA=$?
  wait "$PB"; RCB=$?
  FOUTA="$T/fanout-a.out"; FOUTB="$T/fanout-b.out"
  if [ "$RCA" = 0 ] && [ "$RCB" = 0 ] \
     && [ "$(grep -l 'reason=inflight' "$FOUTA" "$FOUTB" | wc -l)" = 1 ] \
     && [ "$(wc -l < "$NOTIFY_LOG")" = 2 ] \
     && jq -e '.runs["789"].notified == 1' "$SD/fanout.state" >/dev/null 2>&1 \
     && [ "$(ls "$SD/oc-deploy/journal/"fanout-789-*.jsonl 2>/dev/null | wc -l)" = 2 ] \
     && grep -lq '"step":"lock-busy"' "$SD/oc-deploy/journal/"fanout-789-*.jsonl; then
    pass=$((pass+1))
  else
    fail=$((fail+1)) \
      ; echo "SELFTEST FAIL: concurrent fanouts not single-flight (rcA=$RCA rcB=$RCB inflight=$(grep -l 'reason=inflight' "$FOUTA" "$FOUTB" | wc -l) notifylines=$(wc -l < "$NOTIFY_LOG"))"
  fi
  # =========================================================================
  # 21. lineage guard (v0.4.148; rebase-aware v0.4.151) — REAL fixture repo.
  #     The pre-v0.4.151 guard tested ancestry ONLY, so a fork-main rebase —
  #     which rewrites shas and orphans the currently deployed commit — made it
  #     refuse EVERY legitimate forward swap: fleet-blocking, reported
  #     2026-09-12 by lane 2fbfb2f8 (10 refusals; a second lane stamped the
  #     same blocker at n=3508). Patch-id equivalence over merge-base..SHA is
  #     the fix; the negative control below is what keeps it honest.
  #     NOTE: the guard no-ops when the shas are not real objects (cat-file -e
  #     fails -> verdict "unknown"), so these cases MUST use real commits. The
  #     aaaa…/bbbb… fixtures elsewhere exercise the SKIP path, not the guard.
  local LREPO="$T/lrepo" LC0 LDEP LREW LNEW LSTALE LNEG
  git init -q -b main "$LREPO"
  git -C "$LREPO" config user.email t@t; git -C "$LREPO" config user.name t
  echo a > "$LREPO/fa"; git -C "$LREPO" add fa; git -C "$LREPO" commit -qm base
  LC0="$(git -C "$LREPO" rev-parse HEAD)"
  # pre-rewrite deployed lineage: c0 -> "deployed change" (this was LIVE)
  git -C "$LREPO" checkout -q -b old "$LC0"
  echo b > "$LREPO/fb"; git -C "$LREPO" add fb; git -C "$LREPO" commit -qm "deployed change"
  LDEP="$(git -C "$LREPO" rev-parse HEAD)"
  # rewritten fork main: upstream moved, the deployed change was REPLAYED on it
  # -> different parent, different sha, IDENTICAL patch = the rebase twin
  git -C "$LREPO" checkout -q -b rwmain "$LC0"
  echo z > "$LREPO/fz"; git -C "$LREPO" add fz; git -C "$LREPO" commit -qm "upstream change"
  git -C "$LREPO" cherry-pick "$LDEP" >/dev/null 2>&1
  LREW="$(git -C "$LREPO" rev-parse HEAD)"
  echo c > "$LREPO/fc"; git -C "$LREPO" add fc; git -C "$LREPO" commit -qm "incoming change"
  LNEW="$(git -C "$LREPO" rev-parse HEAD)"
  # a genuinely stale/delayed build off the OLD base, unrelated content
  git -C "$LREPO" checkout -q -b stale "$LC0"
  echo s > "$LREPO/fs"; git -C "$LREPO" add fs; git -C "$LREPO" commit -qm "stale build"
  LSTALE="$(git -C "$LREPO" rev-parse HEAD)"
  # negative control: looks like the twin but its CONTENT changed -> patch-id differs
  git -C "$LREPO" checkout -q -b neg "$LC0"
  echo z > "$LREPO/fz"; git -C "$LREPO" add fz; git -C "$LREPO" commit -qm "upstream change"
  git -C "$LREPO" cherry-pick "$LDEP" >/dev/null 2>&1
  echo tampered >> "$LREPO/fb"; git -C "$LREPO" add fb; git -C "$LREPO" commit -q --amend --no-edit
  LNEG="$(git -C "$LREPO" rev-parse HEAD)"
  git -C "$LREPO" checkout -q main
  # 21-pre. the fixture itself must hold: LDEP orphaned AND LREW a true twin
  git -C "$LREPO" merge-base --is-ancestor "$LDEP" "$LNEW" 2>/dev/null \
    && { fail=$((fail+1)); echo "SELFTEST FAIL: lineage fixture broken — LDEP still an ancestor of LNEW"; } \
    || pass=$((pass+1))
  [ "$(git -C "$LREPO" show "$LDEP" | git patch-id --stable | awk '{print $1}')" \
    = "$(git -C "$LREPO" show "$LREW" | git patch-id --stable | awk '{print $1}')" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: lineage fixture broken — twin patch-ids differ"; }
  # 21a. oc-verify-lineage: monotonic accept (fast path)
  out="$("$LV_BIN" --repo "$LREPO" --prev "$LREW" --sha "$LNEW" 2>&1)"; rc=$?
  check_rc "lineage-check-monotonic-rc" $rc 0
  grep -qE '^verdict: +monotonic$' <<< "$out" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: lineage-check monotonic verdict wrong: $out"; }
  # 21b. oc-verify-lineage: rewritten accept, twin named
  out="$("$LV_BIN" --repo "$LREPO" --prev "$LDEP" --sha "$LNEW" 2>&1)"; rc=$?
  check_rc "lineage-check-rewritten-rc" $rc 0
  grep -qE '^verdict: +rewritten$' <<< "$out" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: lineage-check rewritten verdict wrong: $out"; }
  check_has "lineage-check-rewritten-twin" "$out" "rewritten_twin:    $LREW"
  # 21b-json. machine-readable shape (reporters/lanes key on this)
  out="$("$LV_BIN" --repo "$LREPO" --prev "$LDEP" --sha "$LNEW" --json 2>&1)"; rc=$?
  check_rc "lineage-check-json-rc" $rc 0
  printf '%s' "$out" | jq -e --arg t "$LREW" '.verdict=="rewritten" and .rewritten_twin==$t' >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: lineage-check --json wrong: $out"; }
  # 21c. oc-verify-lineage: genuinely absent change -> rc 2
  out="$("$LV_BIN" --repo "$LREPO" --prev "$LSTALE" --sha "$LNEW" 2>&1)"; rc=$?
  check_rc "lineage-check-absent-rc" $rc 2
  grep -qE '^verdict: +absent$' <<< "$out" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: lineage-check absent verdict wrong: $out"; }
  # 21d. NEGATIVE CONTROL: a rewrite whose content CHANGED is still refused —
  #      this is what proves acceptance keys on patch CONTENT, not on "some
  #      commit exists in the range"
  out="$("$LV_BIN" --repo "$LREPO" --prev "$LDEP" --sha "$LNEG" 2>&1)"; rc=$?
  check_rc "lineage-check-negctrl-rc" $rc 2
  grep -qE '^verdict: +absent$' <<< "$out" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: tampered rewrite NOT refused (patch-id not content-sensitive): $out"; }
  # 21e. unknown (object not in this repo) is SKIPPED, not refused — preserves
  #      the pre-v0.4.151 "if both exist" behaviour
  out="$("$LV_BIN" --repo "$LREPO" --prev deadbeefdeadbeefdeadbeefdeadbeefdeadbeef --sha "$LNEW" 2>&1)"; rc=$?
  check_rc "lineage-check-unknown-rc" $rc 2
  grep -qE '^verdict: +unknown$' <<< "$out" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: lineage-check unknown verdict wrong: $out"; }
  # 21f-21j. swap-execute E2E on the real fixture. NON-drill on purpose: the
  #          guard is skipped under --drill, so a drill case would assert nothing.
  local SD6="$T/state6" LOUT LERR LRC LJF
  mkdir -p "$SD6/tools/ship" "$SD6/backups"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD6/tools/ship/oc-verify-artifact"; chmod +x "$SD6/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD6/tools/ship/oc-seal";     chmod +x "$SD6/tools/ship/oc-seal"
  # (#223) hermetic A2A transport for the receipt legs: the receipt TEXT is the
  # payload under test ("the receipt names its contributors"), and with
  # OC_A2A_URL="" it goes nowhere observable. This stub CAPTURES the payload the
  # way the #124 legs' transport stub does — session/notify params, no live DB
  # (OC_DEPLOY_RECEIPT_SESSION short-circuits receipt_target_session), no
  # network — and answers delivered, so no retry loop runs.
  cat > "$SD6/a2a-stub" <<'A2ASTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${A2A_LOG:?}"
printf '{"jsonrpc":"2.0","id":1,"result":{"outcome":"delivered"}}'
exit 0
A2ASTUB
  chmod +x "$SD6/a2a-stub"
  export A2A_LOG="$SD6/a2a-calls.log"
  printf 'v1-artifact' > "$T/art/opencrabs"; chmod +x "$T/art/opencrabs"
  printf 'v0-current' > "$T/bin/oc-lin-target"; chmod +x "$T/bin/oc-lin-target"
  : > "$NOTIFY_LOG"
  lin_swap() { # <prev> <sha> [extra...] -> LOUT/LERR/LRC/LJF
    local prev="$1" sha="$2"; shift 2
    printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD6/workers-ledger.json"
    printf '%s\n' "$prev" > "$SD6/deployed.sha"
    printf 'v0-current' > "$T/bin/oc-lin-target"
    LOUT="$(OC_DEPLOY_STATE_DIR="$SD6" OC_SWAP_TARGET="$T/bin/oc-lin-target" \
      OC_SWAP_BACKUP_DIR="$SD6/backups" OC_SWAP_RESTART_CMD=true \
      OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
      OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
      OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
      OC_DEPLOY_REPO="$LREPO" OC_DEPLOY_SEAL="$SD6/tools/ship/oc-seal" \
      OC_DEPLOY_ARTVERIFY="$SD6/tools/ship/oc-verify-artifact" \
      "$SWAP_BIN" swap-execute --sha "$sha" --run 777 --features telegram \
      --artifact-dir "$T/art" "$@" 2>"$T/lin.err")"
    LRC=$?
    LERR="$(cat "$T/lin.err")"
    LJF="$(ls -t "$SD6/oc-deploy/journal/"swap-"${sha:0:8}"-*.jsonl 2>/dev/null | head -1)"
  }
  # 21f. monotonic fast path UNCHANGED: swap proceeds and writes NO guard row
  #      (the common case still costs exactly one --is-ancestor)
  lin_swap "$LREW" "$LNEW"
  check_rc "swap-lineage-monotonic-rc" $LRC 0
  check_has "swap-lineage-monotonic-complete" "$LOUT" "SWAP COMPLETE"
  [ -z "$(grep '"step":"guard"' "$LJF" 2>/dev/null)" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: monotonic fast path wrote a guard journal row"; }
  # 21f-404. #404 A2 — the NON-DRILL GREEN path flips the marker's `verified`
  #   from the seq-7 false to true, and records WHEN. This is the ONLY place the
  #   flag is earned: the seq-7 write says "installed, not yet confirmed", the
  #   post-verify match says "confirmed", and the flip joins them. The legs
  #   above ran a real non-drill swap through the real oc-swap, so the meta on
  #   disk is the writer's own output — no fixture.
  jq -e '.verified == true' "$SD6/deployed.meta.json" >/dev/null 2>&1 \
    && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 404-a2 green swap left verified != true: $(cat "$SD6/deployed.meta.json" 2>/dev/null)"; }
  jq -e '.verified_at | type == "string" and length > 0' "$SD6/deployed.meta.json" >/dev/null 2>&1 \
    && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 404-a2 green swap left no verified_at stamp: $(cat "$SD6/deployed.meta.json" 2>/dev/null)"; }
  # ...and the flip is JOURNALED, so the moment the flag was earned is on the
  # record beside the post-verify row it follows.
  grep -q '"step":"marker-verify-flip","exit":0' "$LJF" 2>/dev/null \
    && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 404-a2 green swap did not journal marker-verify-flip exit=0"; }
  # the flip must come AFTER the post-verify row: flipping first would claim a
  # confirmation that had not been measured yet.
  _v404order="$(jq -r 'select(.step=="post-verify" or .step=="marker-verify-flip") | .step' "$LJF" 2>/dev/null | tr '\n' ' ')"
  case "$_v404order" in
    "post-verify marker-verify-flip"*) pass=$((pass+1)) ;;
    *) fail=$((fail+1)); echo "SELFTEST FAIL: 404-a2 flip order wrong (post-verify must precede the flip): $_v404order" ;;
  esac
  # MUTATION CONTROL (A2): neuter the flip write in a COPY of the tool and the
  # same non-drill swap must leave verified:false — i.e. A2's assertion above is
  # not vacuous. The copy is the real tool with ONE jq filter replaced.
  _neuter404d="$OC_TOOLS_DIR/ship/.oc-swap-neuter404d-$$"
  sed "s@'\\.verified=true | \\.verified_at=\$t'@'.noop=true'@" "$SWAP_BIN" > "$_neuter404d" 2>/dev/null || true
  chmod +x "$_neuter404d"
  if cmp -s "$SWAP_BIN" "$_neuter404d"; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 404-m4 the sed matched NOTHING (the A2 mutation control is vacuous)"
  else
    local SD404M4="$T/state404m4"
    rm -rf "$SD404M4"; mkdir -p "$SD404M4/backups" "$SD404M4/tools/ship"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$SD404M4/tools/ship/oc-verify-artifact"; chmod +x "$SD404M4/tools/ship/oc-verify-artifact"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$SD404M4/tools/ship/oc-seal";     chmod +x "$SD404M4/tools/ship/oc-seal"
    printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD404M4/workers-ledger.json"
    printf '%s\n' "$LREW" > "$SD404M4/deployed.sha"
    printf 'v0-current' > "$T/bin/oc-lin-target"
    printf 'v1-artifact' > "$T/art/opencrabs"; chmod +x "$T/art/opencrabs"
    OC_DEPLOY_STATE_DIR="$SD404M4" OC_SWAP_TARGET="$T/bin/oc-lin-target" \
      OC_SWAP_BACKUP_DIR="$SD404M4/backups" OC_SWAP_RESTART_CMD=true \
      OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
      OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
      OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
      OC_DEPLOY_REPO="$LREPO" OC_DEPLOY_SEAL="$SD404M4/tools/ship/oc-seal" \
      OC_DEPLOY_ARTVERIFY="$SD404M4/tools/ship/oc-verify-artifact" \
      "$_neuter404d" swap-execute --sha "$LNEW" --run 780 --features telegram \
      --artifact-dir "$T/art" >/dev/null 2>&1 || true
    jq -e '.verified == false' "$SD404M4/deployed.meta.json" >/dev/null 2>&1 \
      && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 404-m4 neutered flip did NOT leave verified=false — the A2 arm cannot redden: $(cat "$SD404M4/deployed.meta.json" 2>/dev/null)"; }
    rm -rf "$SD404M4"
  fi
  rm -f "$_neuter404d"
  # 21g. post-rewrite ACCEPT: deployed sha orphaned, its change preserved under
  #      a new sha in the incoming lineage -> swap proceeds, equivalence journaled
  lin_swap "$LDEP" "$LNEW"
  check_rc "swap-lineage-rewritten-rc" $LRC 0
  check_has "swap-lineage-rewritten-complete" "$LOUT" "SWAP COMPLETE"
  grep -q '"reason":"rewrite-equivalent-swap"' "$LJF" 2>/dev/null \
    && grep -q "\"rewritten_twin\":\"$LREW\"" "$LJF" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: rewrite-equivalent-swap not journaled with the twin"; }
  check_has "swap-lineage-rewritten-note" "$LERR" "preserved as $LREW"
  # 21h. genuine STALE build refused: rc 2 + distinct gate token, and neither
  #      the target binary nor the deployed marker moved
  lin_swap "$LSTALE" "$LNEW"
  check_rc "swap-lineage-stale-rc" $LRC 2
  check_has "swap-lineage-stale-token" "$LERR" "OC_DEPLOY_SWAP_GUARD=stale-build"
  grep -q '"reason":"non-monotonic-swap"' "$LJF" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: stale refusal not journaled as non-monotonic-swap"; }
  [ "$(cat "$T/bin/oc-lin-target")" = "v0-current" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: stale refusal still installed the binary"; }
  [ "$(cat "$SD6/deployed.sha")" = "$LSTALE" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: stale refusal moved the deployed marker"; }
  # 21i. audited override: the same refusal with --allow-rewritten-lineage
  #      proceeds and journals justification + actor (never a silent bypass)
  lin_swap "$LSTALE" "$LNEW" --allow-rewritten-lineage "selftest: audited override" --actor selftest
  check_rc "swap-lineage-override-rc" $LRC 0
  check_has "swap-lineage-override-complete" "$LOUT" "SWAP COMPLETE"
  grep -q '"reason":"rewritten-lineage-override"' "$LJF" 2>/dev/null \
    && grep -q '"justification":"selftest: audited override"' "$LJF" \
    && grep -q '"actor":"selftest"' "$LJF" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: override not journaled with justification+actor"; }
  check_has "swap-lineage-override-warning" "$LERR" "OVERRIDDEN"
  # 21j. the override flag cannot be used bare — a missing justification dies rc 2
  OC_DEPLOY_STATE_DIR="$SD6" "$SWAP_BIN" swap-execute --sha "$LNEW" --run 778 \
    --allow-rewritten-lineage >/dev/null 2>"$T/lin.err"; rc=$?
  check_rc "swap-lineage-override-nojust-rc" $rc 2
  check_has "swap-lineage-override-nojust-token" "$(cat "$T/lin.err")" "OC_DEPLOY_GATE=override-needs-justification"

  # ---------------------------------------------------------------------
  # 21k-21n. (#223) ATTRIBUTION PRECEDES THE RECEIPT, and the receipt NAMES its
  #     contributors. The old ordering rendered the receipt (seq 12) before the
  #     fan-out's attribution (seq 13), so the announcement of a landed swap
  #     could never say who contributed. Measured live 2026-11-29 over 80 swap
  #     journals: 76 receipt-before-fanout, 0 the reverse, 14 of the receipts
  #     exited 1.
  #
  #     The legs below run a NON-drill swap against the 21f lineage fixture
  #     repo (LREPO) with a REAL oc-attrib (state/oc-attrib, not a stub), so
  #     contributors are computed from actual Session-Id trailers in the range
  #     PREV_SHA..SHA. Each swap signs its incoming commit with a DIFFERENT
  #     trailer, so the receipt text must name exactly that lane.
  #
  #     NOTHING HERE MAY SUPPRESS THE RECEIPT: the receipt is the only record
  #     the swap landed, so a leg that fails attribution must still produce it.
  # ---------------------------------------------------------------------
  local _a_prev="" _a_rcpt=""
  # a session-row attrib TSV looks like: <uuid>\t<topic>\t<feature>\t<issues>\t<shas>
  # The swap's own journal is the ordering surface; the receipt text is the payload.
  attrib_swap() { # $1=prev $2=base-sha $3=session-uuid -> LJF; sets _a_sha
    local prev="$1" base="$2" suid="$3"
    # a NEW child commit on main, signed with the session's trailer: amending
    # would move $LNEW out from under the swap's --sha argument (measured rc 2
    # "bad range": the amended sha and the swap's sha diverged). LNEW is one
    # commit ahead of its parent here, so a child of it extends the SAME range.
    git -C "$LREPO" checkout -q main
    echo x >> "$LREPO/fx"
    git -C "$LREPO" add fx
    git -C "$LREPO" commit -q -m "incoming change

Session-Id: $suid"
    local sha; sha="$(git -C "$LREPO" rev-parse HEAD)"
    printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD6/workers-ledger.json"
    printf '%s\n' "$prev" > "$SD6/deployed.sha"
    printf 'v0-current' > "$T/bin/oc-lin-target"
    : > "$A2A_LOG"
    LOUT="$(OC_DEPLOY_STATE_DIR="$SD6" OC_SWAP_TARGET="$T/bin/oc-lin-target" \
      OC_SWAP_BACKUP_DIR="$SD6/backups" OC_SWAP_RESTART_CMD=true \
      OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
      OC_A2A_URL="http://127.0.0.1:1/a2a/v1" OC_A2A_CURL="$SD6/a2a-stub" \
      OC_DEPLOY_RECEIPT_SESSION="11111111-2222-3333-4444-555555555555" \
      OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
      OC_DEPLOY_ATTRIB="$TOOLS_DIR/state/oc-attrib" OC_DEPLOY_NOFANOUT=1 \
      OC_DEPLOY_REPO="$LREPO" OC_DEPLOY_SEAL="$SD6/tools/ship/oc-seal" \
      OC_DEPLOY_ARTVERIFY="$SD6/tools/ship/oc-verify-artifact" \
      OC_LEDGER="$SD6/workers-ledger.json" \
      "$SWAP_BIN" swap-execute --sha "$sha" --run 779 --features telegram \
      --artifact-dir "$T/art" 2>"$T/lin.err")"
    LJF="$(ls -t "$SD6/oc-deploy/journal/"swap-*.jsonl 2>/dev/null | head -1)"
    _a_prev="$prev"; _a_rcpt="$LOUT"; _a_sha="$sha"
  }
  _attrib_order() { # -> "contributors receipt" style order of the two steps
    jq -r 'select(.step=="receipt" or .step=="contributors") | .step' "$LJF" 2>/dev/null | tr '\n' ' '
  }
  # 21k. THE ORDERING LEG: contributors row is journaled BEFORE the receipt row,
  #      with the real range PREV..SHA on it.
  attrib_swap "$LC0" "$LNEW" "aaaaaaaa-1111-2222-3333-444444444444"
  check_rc "attrib-precedes-receipt-rc" "$LRC" 0
  case "$(_attrib_order)" in
    "contributors receipt"*) pass=$((pass+1)) || true ;;
    *) fail=$((fail+1)); echo "SELFTEST FAIL: #223 contributors did NOT precede receipt (order: $(_attrib_order))" ;;
  esac
  jq -e --arg r "$_a_prev..$_a_sha" 'select(.step=="contributors") | .range == $r' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #223 contributors row does not name range $_a_prev..$_a_sha"; }
  jq -e 'select(.step=="contributors") | .pre_receipt == true' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #223 contributors row not marked pre_receipt"; }
  # 21l. THE RECEIPT NAMES ITS CONTRIBUTORS — the whole point of the ordering.
  jq -e 'select(.step=="receipt") | .contributors == 1' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #223 receipt does not carry contributors=1"; }
  # (#372) THE SEND IS GONE, and this is where it is pinned with a REAL
  # oc-attrib and a REAL contributor: a clean, fully-attributed swap addresses
  # NOBODY. Before the fix this leg's transport log held exactly one POST, to the
  # fixed receipt topic, carrying the lane uuid and operator internals — the
  # defect. The contributor is reached by the fan-out's green_leg (21p below
  # counts those wakes); the operator hears nothing because nothing is owed.
  # These two arms replace the pre-#372 ones that asserted the deleted payload:
  # they pinned a SEND, and the send is what the issue removed.
  [ ! -s "$A2A_LOG" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 a clean attributed swap still posted to the fixed receipt topic: $(head -c 300 "$A2A_LOG")"; }
  jq -e 'select(.step=="receipt") | .notify == "conditional"' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 receipt row does not mark its send conditional"; }
  # 21m. A FAN-OUT-CLASS FAILURE MUST NOT SUPPRESS THE RECEIPT. The attrib
  #      invocation is made to fail (rc 5, the shape oc-attrib uses for a bad
  #      range); the receipt still fires and SAYS attribution was unavailable —
  #      the receipt is the only record the swap landed.
  printf '#!/usr/bin/env bash\necho "oc-attrib: bad range" >&2\nexit 5\n' > "$SD6/tools/attrib-fail"
  chmod +x "$SD6/tools/attrib-fail"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD6/workers-ledger.json"
  printf '%s\n' "$LC0" > "$SD6/deployed.sha"
  printf 'v0-current' > "$T/bin/oc-lin-target"
  : > "$A2A_LOG"
  LOUT="$(OC_DEPLOY_STATE_DIR="$SD6" OC_SWAP_TARGET="$T/bin/oc-lin-target" \
    OC_SWAP_BACKUP_DIR="$SD6/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="http://127.0.0.1:1/a2a/v1" OC_A2A_CURL="$SD6/a2a-stub" \
    OC_DEPLOY_RECEIPT_SESSION="11111111-2222-3333-4444-555555555555" \
    OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$SD6/tools/attrib-fail" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_REPO="$LREPO" OC_DEPLOY_SEAL="$SD6/tools/ship/oc-seal" \
    OC_DEPLOY_ARTVERIFY="$SD6/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha "$LNEW" --run 780 --features telegram \
    --artifact-dir "$T/art" 2>"$T/lin.err")"; LRC=$?
  LJF="$(ls -t "$SD6/oc-deploy/journal/"swap-*.jsonl 2>/dev/null | head -1)"
  check_rc "attrib-failure-receipt-still-fires-rc" "$LRC" 0
  jq -e 'select(.step=="receipt")' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #223 attrib failure SUPPRESSED the receipt"; }
  jq -e 'select(.step=="receipt") | .attribution == "attribution-unavailable(rc=5)"' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #223 receipt does not say attribution was unavailable"; }
  # 21n. NO PREV SHA: first-swap shape (deployed.sha absent). Attribution is
  #      skipped gracefully — the receipt still fires, marked no-prev-sha.
  rm -f "$SD6/deployed.sha"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD6/workers-ledger.json"
  printf 'v0-current' > "$T/bin/oc-lin-target"
  LOUT="$(OC_DEPLOY_STATE_DIR="$SD6" OC_SWAP_TARGET="$T/bin/oc-lin-target" \
    OC_SWAP_BACKUP_DIR="$SD6/backups" OC_SWAP_RESTART_CMD=true \
    OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
    OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
    OC_DEPLOY_ATTRIB="$TOOLS_DIR/state/oc-attrib" OC_DEPLOY_NOFANOUT=1 \
    OC_DEPLOY_REPO="$LREPO" OC_DEPLOY_SEAL="$SD6/tools/ship/oc-seal" \
    OC_DEPLOY_ARTVERIFY="$SD6/tools/ship/oc-verify-artifact" \
    "$SWAP_BIN" swap-execute --sha "$LNEW" --run 781 --features telegram \
    --artifact-dir "$T/art" 2>"$T/lin.err")"; LRC=$?
  LJF="$(ls -t "$SD6/oc-deploy/journal/"swap-*.jsonl 2>/dev/null | head -1)"
  check_rc "attrib-no-prev-rc" "$LRC" 0
  jq -e 'select(.step=="receipt")' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #223 no-prev-sha suppressed the receipt"; }
  jq -e 'select(.step=="receipt") | .attribution == "attribution-unavailable(no-prev-sha)"' "$LJF" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #223 no-prev-sha receipt not marked attribution-unavailable(no-prev-sha)"; }
  # restore the fixture: main back at LNEW (the 21k child commits were the
  # attribution range), so the 22 section sees the repo it has always seen.
  git -C "$LREPO" checkout -q main
  git -C "$LREPO" reset -q --hard "$LNEW"
  # ---------------------------------------------------------------------
  # 21o-21t. (#372) WHO A GREEN SWAP ADDRESSES, AND WITH WHAT.
  #
  #     DEFECT (owner report 2026-12-10). The PHASE B receipt posted to a FIXED
  #     topic — RECEIPT_TOPIC, 30220 — on EVERY swap, whoever contributed. On
  #     swap-1525033f-… the journal read seq14 contributors=3
  #     [4b4463d5, 63d775f9, bc383b27], seq15 receipt topics:[30220] delivered,
  #     and the topic's holder 0117dd29 appears ZERO times in the deployed range.
  #     The text it received was operator internals: raw uuids, sha, run id,
  #     backup path, journal path.
  #
  #     THE FIX, and what these arms pin: the receipt ROW is unconditional (it is
  #     the durable record), the SEND is not. Contributors are told by the
  #     fan-out's green_leg, in their own lane, about their own work; the
  #     operator is told ONLY when one must act — contributors=0,
  #     attribution-unavailable*, unowned>0, unresolved>0, or a ROLLBACK.
  #
  #     COUNT SENDS THROUGH THE TRANSPORT STUB, NEVER ASSERT ON PROSE. The
  #     operator leg and the old receipt leg both POST through a2a_notify, so a
  #     fixed-topic send is one line in $OPLOG and a contributor wake is one line
  #     in $NOTIFY_LOG — two different streams, two different questions, neither
  #     answerable by grepping a sentence.
  # ---------------------------------------------------------------------
  local SD9="$T/state9" OPLOG="$T/op372-a2a.log" O372 ORC372 OFJ
  mkdir -p "$SD9/tools/ship" "$SD9/backups" "$T/art372" "$T/crepo372"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD9/tools/ship/oc-verify-artifact"; chmod +x "$SD9/tools/ship/oc-verify-artifact"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$SD9/tools/ship/oc-seal";     chmod +x "$SD9/tools/ship/oc-seal"
  printf 'v1-artifact-372' > "$T/art372/opencrabs"; chmod +x "$T/art372/opencrabs"
  printf 'v0-current' > "$T/bin/oc-fake9"; chmod +x "$T/bin/oc-fake9"
  # The operator transport. It answers `delivered` so no retry loop runs, and it
  # records EVERY POST: this log IS the "how many fixed-topic sends" counter.
  cat > "$T/op372-a2a-stub" <<'OP372STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${OPLOG:?}"
printf '%s\n' '{"jsonrpc":"2.0","id":1,"result":{"outcome":"delivered"}}'
OP372STUB
  chmod +x "$T/op372-a2a-stub"
  export OPLOG
  # Attribution fixtures. attrib372_3 names THREE lanes that all exist in the
  # fixture session store, so the fan-out really wakes three; attrib372_0 exits 0
  # with NO rows (the contributors=0 shape, which #407 makes a legitimate green);
  # attrib372_ghost names a uuid the store has never heard of (unresolved).
  printf '#!/usr/bin/env bash\nprintf "aaaaaaaa-1111-2222-3333-444444444444\\t#99\\tabc1234\\ncccccccc-1111-2222-3333-444444444444\\t-\\tdef5678\\ndddddddd-1111-2222-3333-444444444444\\t-\\taaa9999\\n"\n' > "$T/attrib372_3"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$T/attrib372_0"
  printf '#!/usr/bin/env bash\nprintf "12345678-1234-4234-8234-123456789abc\\t#99\\tabc1234\\n"\n' > "$T/attrib372_ghost"
  chmod +x "$T/attrib372_3" "$T/attrib372_0" "$T/attrib372_ghost"
  # The HQ uuid the fixed-topic send used to address — the one that was woken by
  # a range it contributed nothing to.
  local HQ372="0117dd29-5f4b-4184-9bf4-d19dc74ac266" SHA372="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  _372_swap() { # $1=sdir $2=prev $3=sha $4=run $5=attrib [extra...] -> O372/ORC372/OFJ
    local sdir="$1" prev="$2" sha="$3" run="$4" attrib="$5"; shift 5
    printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$sdir/workers-ledger.json"
    printf '%s\n' "$prev" > "$sdir/deployed.sha"
    printf 'v0-current' > "$T/bin/oc-fake9"
    # EVERY ARM MUST RE-DRIVE THE FAN-OUT. fanout.state is keyed by RUN ID and
    # this fixture reuses 777, so without this the second arm onwards is skipped
    # as `done` — and swap_fanout_gap would then read the FIRST arm's journal and
    # report its 0/0 as this arm's answer. That is exactly how 21s read
    # unresolved=0 from a clean run: a stale journal disarming the very leg.
    rm -f "$sdir/fanout.state"
    : > "$OPLOG"; : > "$NOTIFY_LOG"
    O372="$(OC_DEPLOY_STATE_DIR="$sdir" OC_SWAP_TARGET="$T/bin/oc-fake9" \
      OC_SWAP_BACKUP_DIR="$sdir/backups" OC_SWAP_RESTART_CMD=true \
      OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
      OC_A2A_URL="http://127.0.0.1:1/a2a/v1" OC_A2A_CURL="$T/op372-a2a-stub" \
      OC_A2A_BOOT_WAIT=0 OC_A2A_TRIES=1 OC_A2A_RETRY_SLEEP=0 \
      OC_DEPLOY_RECEIPT_SESSION="$HQ372" \
      OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
      OC_DEPLOY_ATTRIB="$attrib" OC_DEPLOY_REPO="$T/crepo372" \
      OC_DEPLOY_SEAL="$sdir/tools/ship/oc-seal" \
      OC_DEPLOY_ARTVERIFY="$sdir/tools/ship/oc-verify-artifact" \
      "$SWAP_BIN" swap-execute --sha "$sha" --run "$run" --features telegram \
      --artifact-dir "$T/art372" "$@" 2>&1)"
    ORC372=$?
    OFJ="$(ls -t "$sdir/oc-deploy/journal/"swap-"${sha:0:8}"-*.jsonl 2>/dev/null | head -1)"
  }
  _op_count() { wc -l < "$OPLOG" 2>/dev/null | tr -dc '0-9'; }
  _wake_count() { wc -l < "$NOTIFY_LOG" 2>/dev/null | tr -dc '0-9'; }

  # 21o. THE TRIGGER SET ITSELF, asserted directly with synthetic counts. The
  #      behavioural legs below drive real swaps, but a trigger is a PREDICATE
  #      and its negative case (a clean swap) is the one that matters most; a
  #      function-level leg states all five answers in one place instead of
  #      needing five contrived swaps.
  local _tr_ok=1
  swap_op_trigger "contributors=3" 0 0; [ -z "${OP_WHY:-}" ] || { _tr_ok=0; echo "SELFTEST FAIL: #372 a CLEAN swap owes the operator a message ('${OP_WHY}')"; }
  swap_op_trigger "contributors=0" 0 0; case "${OP_WHY:-}" in *contributors=0*) ;; *) _tr_ok=0; echo "SELFTEST FAIL: #372 contributors=0 did not fire ('${OP_WHY:-}')";; esac
  swap_op_trigger "attribution-unavailable(rc=5)" 0 0; case "${OP_WHY:-}" in *attribution-unavailable*) ;; *) _tr_ok=0; echo "SELFTEST FAIL: #372 attribution-unavailable did not fire ('${OP_WHY:-}')";; esac
  swap_op_trigger "contributors=3" 2 0; case "${OP_WHY:-}" in *unowned=2*) ;; *) _tr_ok=0; echo "SELFTEST FAIL: #372 unowned>0 did not fire ('${OP_WHY:-}')";; esac
  swap_op_trigger "contributors=3" 0 1; case "${OP_WHY:-}" in *unresolved=1*) ;; *) _tr_ok=0; echo "SELFTEST FAIL: #372 unresolved>0 did not fire ('${OP_WHY:-}')";; esac
  [ "$_tr_ok" = 1 ] && pass=$((pass+1)) || fail=$((fail+1))

  # 21p. A CLEAN 3-CONTRIBUTOR SWAP SENDS THE OPERATOR NOTHING, and wakes all
  #      three lanes. This is the arm the defect is about: pre-fix, $OPLOG held
  #      exactly one line addressed to $HQ372.
  _372_swap "$SD9" "oldprev372" "$SHA372" 777 "$T/attrib372_3"
  check_rc "372-clean-swap-rc" "$ORC372" 0
  check_has "372-clean-complete" "$O372" "SWAP COMPLETE"
  check_rc "372-clean-operator-sends" "$(_op_count)" 0
  check_rc "372-clean-contributor-wakes" "$(_wake_count)" 3
  for _u in aaaaaaaa-1111-2222-3333-444444444444 cccccccc-1111-2222-3333-444444444444 dddddddd-1111-2222-3333-444444444444; do
    grep -q "$_u" "$NOTIFY_LOG" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 lane $_u was not woken by a clean swap"; }
  done
  # THE ROW IS STILL UNCONDITIONAL — that is the guarantee the change must not
  # break — and it now SAYS it made no delivery claim.
  jq -e 'select(.step=="receipt") | .contributors == 3' "$OFJ" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 the receipt row is not unconditional (missing contributors=3)"; }
  jq -e 'select(.step=="receipt") | .notify == "conditional"' "$OFJ" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 receipt row does not mark its send conditional"; }
  jq -e 'select(.step=="receipt") | has("a2a_accepted") | not' "$OFJ" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 receipt row still claims a delivery (a2a_accepted) it never attempted"; }

  # 21q. contributors=0 -> EXACTLY ONE operator send, and it NAMES the trigger.
  _372_swap "$SD9" "oldprev372" "$SHA372" 777 "$T/attrib372_0"
  check_rc "372-contrib0-rc" "$ORC372" 0
  check_rc "372-contrib0-sends" "$(_op_count)" 1
  case "$(cat "$OPLOG")" in *"contributors=0"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "SELFTEST FAIL: #372 contributors=0 message does not name its trigger" ;; esac
  # (#375) the operator body carries the trigger and the journal path — not the
  # sha, the run id, or the sender prefix. The lane acts on the trigger.
  check_lacks "375-opgap-no-sha" "$(cat "$OPLOG")" "sha="
  check_lacks "375-opgap-no-run-id" "$(cat "$OPLOG")" "run="
  check_lacks "375-opgap-no-prefix" "$(cat "$OPLOG")" "[oc-swap "
  check_has "375-opgap-names-journal" "$(cat "$OPLOG")" "Journal: "
  grep -q '"step":"fanout-gap"' "$OFJ" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 the operator send was not journaled as fanout-gap"; }
  jq -e 'select(.step=="fanout-gap") | (.triggers|test("contributors=0"))' "$OFJ" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #372 fanout-gap row does not record WHY it fired"; }

  # 21r. attribution-unavailable -> EXACTLY ONE operator send. "Nobody
  #      contributed" and "we could not find out" are different facts, and the
  #      fan-out's silence must not be readable as safe in the second.
  _372_swap "$SD9" "oldprev372" "$SHA372" 777 "$SD6/tools/attrib-fail"
  check_rc "372-attribfail-rc" "$ORC372" 0
  check_rc "372-attribfail-sends" "$(_op_count)" 1
  case "$(cat "$OPLOG")" in *"attribution-unavailable(rc=5)"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "SELFTEST FAIL: #372 attribution-unavailable message does not name the cause" ;; esac

  # 21s. unresolved>0 -> EXACTLY ONE operator send. A trailer naming no session
  #      on this box leaves real work live with nobody woken; the fan-out still
  #      exits 0, so this send is the only place a human can learn of it.
  _372_swap "$SD9" "oldprev372" "$SHA372" 777 "$T/attrib372_ghost"
  check_rc "372-unresolved-rc" "$ORC372" 0
  check_rc "372-unresolved-sends" "$(_op_count)" 1
  case "$(cat "$OPLOG")" in *"unresolved=1"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "SELFTEST FAIL: #372 unresolved>0 message does not name the gap" ;; esac

  # 21t. A ROLLBACK ALWAYS OWNS A MESSAGE (its own send site, untouched by this
  #      change): prod was just put back, which no contributor can infer.
  _372_swap "$SD9" "oldprev372" "$SHA372" 777 "$T/attrib372_3" --drill
  check_rc "372-rollback-rc" "$ORC372" 0
  check_has "372-rollback-complete" "$O372" "DRILL COMPLETE"
  check_rc "372-rollback-sends" "$(_op_count)" 1
  case "$(cat "$OPLOG")" in *"ROLLBACK"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "SELFTEST FAIL: #372 rollback message missing" ;; esac

  # ---------------------------------------------------------------------
  # 22. cgroup-kill survival + receipt recovery (v0.4.153)
  #     DEFECT: a DIRECT swap-execute launched from a session hosted by
  #     opencrabs-ops.service lives in that unit's cgroup, so its OWN step-8
  #     restart tears the cgroup down and SIGKILLs it at the restart line.
  #     Steps 9-12 (post-verify, sidecar-sync, receipt, fanout) never run, so
  #     NO swap-result row is written: the host is swapped, the ledger is
  #     silent (journal swap-acb8e205-… stops at seq 7 marker-write, 2026-09-12).
  #     Every other case in this file shims the restart with `true`, so none of
  #     them can observe it — that is the testing gap this section closes.
  #
  #     The restart shim here KILLS the swap's own process group, which is what
  #     a cgroup teardown does. The swap is launched under its own `setsid`, so
  #     that kill cannot reach this selftest.
  #       (a) DETACHED: swap_ensure_detached re-execs via setsid into a NEW
  #           session; the kill lands on the abandoned original group and the
  #           swap runs to completion (receipt step + ledger row + rc 0).
  #       (b) NEGATIVE CONTROL: OC_SWAP_DETACHED=1 suppresses the detach, so the
  #           swap IS the original group; the kill truncates it at marker-write
  #           and NO row is written. Proves the test can SEE the defect.
  #       (c) recover-receipt repairs (b): exactly one row, then a no-op re-run.
  #       (d) recover-receipt REFUSES (rc 2) a journal whose marker-write sha
  #           does not match the current deployed.sha; --historical records it.
  #     NOTE: fanout is suppressed (OC_DEPLOY_NOFANOUT=1 — no network in the
  #     battery). The proof rests on receipt + the ledger stamp, both of which
  #     land strictly AFTER the kill point, so they cannot run unless the swap
  #     survived it.
  # ---------------------------------------------------------------------
  local SD7="$T/state7" SD8="$T/state8" KPG="$T/cgpgid" COUT CERR CRC CJF NEG_JF DET_JF
  mkdir -p "$SD7/tools/ship" "$SD7/backups" "$SD8/tools/ship" "$SD8/backups"
  local d
  for d in "$SD7" "$SD8"; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$d/tools/ship/oc-verify-artifact"; chmod +x "$d/tools/ship/oc-verify-artifact"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$d/tools/ship/oc-seal";     chmod +x "$d/tools/ship/oc-seal"
  done
  # restart shim: kill the ORIGINAL process group (what a unit teardown does)
  cat > "$T/cgkill.sh" <<'EOS'
#!/bin/sh
pg="$(cat "$OC_SWAP_KILL_PGID_FILE" 2>/dev/null)"
[ -n "$pg" ] && kill -TERM -"$pg" 2>/dev/null
exit 0
EOS
  chmod +x "$T/cgkill.sh"
  # launcher wrapper: records its own pgid — under setsid it IS the session leader
  cat > "$T/cgwrap.sh" <<'EOS'
#!/bin/sh
echo "$$" > "$OC_SWAP_KILL_PGID_FILE"
exec "$@"
EOS
  chmod +x "$T/cgwrap.sh"
  cg_swap() { # <sdir> <prev> <sha> <detached 0|1> [extra...] -> COUT/CERR/CRC/CJF
    local sdir="$1" prev="$2" sha="$3" det="$4"; shift 4
    printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$sdir/workers-ledger.json"
    printf '%s\n' "$prev" > "$sdir/deployed.sha"
    printf 'v0-current' > "$T/bin/oc-cg-target"
    : > "$KPG"
    COUT="$(OC_DEPLOY_STATE_DIR="$sdir" OC_SWAP_TARGET="$T/bin/oc-cg-target" \
      OC_SWAP_BACKUP_DIR="$sdir/backups" \
      OC_SWAP_RESTART_CMD="$T/cgkill.sh" OC_SWAP_KILL_PGID_FILE="$KPG" \
      OC_SWAP_ACTIVE_CMD="echo active" OC_SWAP_SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
      OC_A2A_URL="" OC_DEPLOY_NOTIFY="$SD/notify" OC_DEPLOY_GH="$SD/gh" \
      OC_DEPLOY_ATTRIB="$SD/tools/attrib-stub" OC_DEPLOY_NOFANOUT=1 \
      OC_DEPLOY_REPO="$LREPO" OC_DEPLOY_SEAL="$sdir/tools/ship/oc-seal" \
      OC_DEPLOY_ARTVERIFY="$sdir/tools/ship/oc-verify-artifact" \
      OC_SWAP_IN_UNIT_CGROUP=1 OC_SWAP_DETACH_CMD="setsid -w" OC_SWAP_DETACHED="$det" \
      setsid "$T/cgwrap.sh" "$SWAP_BIN" swap-execute --sha "$sha" --run 790 \
      --features telegram --artifact-dir "$T/art" "$@" 2>"$T/cg.err" )"
    CRC=$?
    CERR="$(cat "$T/cg.err" 2>/dev/null)"
    CJF="$(ls -t "$sdir/oc-deploy/journal/"swap-"${sha:0:8}"-*.jsonl 2>/dev/null | head -1)"
  }
  # 22a. DETACHED: the swap survives the group kill that a unit teardown performs
  cg_swap "$SD7" "$LREW" "$LNEW" 0
  DET_JF="$CJF"
  # The WAITER (the setsid/systemd-run client) still lives in the doomed cgroup,
  # so it dies with it and reports 143 — NOT the swap's exit code. That is
  # expected, and is exactly why the swap's bookkeeping must never depend on its
  # caller. So assert (i) the kill WAS delivered (waiter rc != 0 — else the test
  # is not exercising the kill path at all) and (ii) the swap SURVIVED it, via
  # the journal + ledger assertions below, which only land after the kill point.
  [ "$CRC" != 0 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cg detached waiter exited 0 — the group kill was never delivered"; }
  check_has "cg-detached-complete" "$COUT" "SWAP COMPLETE"
  grep -q '"step":"receipt"' "$DET_JF" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cg detached run lost the receipt step"; }
  grep -q '"step":"post-verify"' "$DET_JF" 2>/dev/null && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cg detached run lost post-verify (killed at the bounce)"; }
  [ "$(jq '[.events[]|select(.kind=="swap-result")]|length' "$SD7/workers-ledger.json" 2>/dev/null)" = 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cg detached run wrote no swap-result ledger row"; }
  # 22b. NEGATIVE CONTROL: no detach -> the kill lands -> truncated, ledger silent
  cg_swap "$SD7" "$LREW" "$LNEW" 1
  NEG_JF="$CJF"
  [ -z "$(grep '"step":"receipt"' "$NEG_JF" 2>/dev/null)" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cg negative control was NOT truncated (receipt present)"; }
  [ "$(jq -rs '.[-1].step' "$NEG_JF" 2>/dev/null)" = "marker-write" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cg negative control did not stop at marker-write"; }
  [ "$(jq '[.events[]|select(.kind=="swap-result")]|length' "$SD7/workers-ledger.json" 2>/dev/null)" = 0 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: cg negative control stamped a row despite truncation"; }
  # 22c. recover-receipt repairs the truncated swap: exactly one row, idempotent
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD7/workers-ledger.json"
  printf '%s\n' "$LNEW" > "$SD7/deployed.sha"
  COUT="$(OC_DEPLOY_STATE_DIR="$SD7" "$RR_BIN" recover-receipt --journal "$NEG_JF" 2>&1)"; CRC=$?
  check_rc "recover-rc" $CRC 0
  check_has "recover-verdict" "$COUT" "row stamped"
  [ "$(jq '[.events[]|select(.kind=="swap-result")]|length' "$SD7/workers-ledger.json" 2>/dev/null)" = 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: recover-receipt did not stamp exactly one row"; }
  COUT="$(OC_DEPLOY_STATE_DIR="$SD7" "$RR_BIN" recover-receipt --journal "$NEG_JF" 2>&1)"; CRC=$?
  check_rc "recover-idempotent-rc" $CRC 0
  check_has "recover-idempotent-msg" "$COUT" "idempotent no-op"
  [ "$(jq '[.events[]|select(.kind=="swap-result")]|length' "$SD7/workers-ledger.json" 2>/dev/null)" = 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: recover-receipt double-stamped on re-run"; }
  # 22d. REFUSAL: journal sha != current deployed.sha -> rc 2, nothing written
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD8/workers-ledger.json"
  printf 'deadbeefdeadbeefdeadbeefdeadbeefdeadbeef\n' > "$SD8/deployed.sha"
  COUT="$(OC_DEPLOY_STATE_DIR="$SD8" "$RR_BIN" recover-receipt --journal "$NEG_JF" 2>&1)"; CRC=$?
  check_rc "recover-refuse-rc" $CRC 2
  check_has "recover-refuse-msg" "$COUT" "superseded"
  [ "$(jq '[.events[]|select(.kind=="swap-result")]|length' "$SD8/workers-ledger.json" 2>/dev/null)" = 0 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: recover-receipt stamped despite the sha mismatch"; }
  # 22e. --historical records the superseded swap rather than refusing outright
  COUT="$(OC_DEPLOY_STATE_DIR="$SD8" "$RR_BIN" recover-receipt --journal "$NEG_JF" --historical 2>&1)"; CRC=$?
  check_rc "recover-historical-rc" $CRC 0
  check_has "recover-historical-kw" "$COUT" "SUPERSEDED"
  [ "$(jq '[.events[]|select(.kind=="swap-result")]|length' "$SD8/workers-ledger.json" 2>/dev/null)" = 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: --historical did not stamp the superseded row"; }
  # 22f. rc PROPAGATION through the detach. A non-blocking launcher (bare
  #      `setsid`) returns 0 the moment it forks, so the swap's own exit code
  #      is lost — a guard refusal (rc 2) would read as success to every caller,
  #      including oc-ship, which branches on it. The detach command must
  #      BLOCK and pass the child's rc through (`systemd-run --scope`, `setsid -w`).
  cg_swap "$SD7" "$LSTALE" "$LNEW" 0
  check_rc "cg-detached-rc-propagation" $CRC 2
  check_has "cg-detached-rc-token" "$CERR" "OC_DEPLOY_SWAP_GUARD=stale-build"
  # 22g. SELECTOR SEMANTICS (v0.4.157). Pre-v0.4.157 --run/--sha were parsed and
  #      then silently DROPPED whenever --journal was absent: the code fell
  #      through to the default branch, took the NEWEST truncated journal, and
  #      echoed the caller's --run beside a journal belonging to a different run.
  #      Live repro 2026-09-12 (lane 2fbfb2f8): `--run 34685906807` resolved to a
  #      4-seq journal of run 34683445854 and answered rc 0 "the swap never
  #      installed" for a swap that had COMPLETED and was deployed - a false
  #      negative whose only sane reader reaction is to re-run a live swap.
  #      (i)  a selector matching NOTHING refuses (rc 2) and never falls back
  #      (ii) a selector matching several journals prefers one carrying a receipt
  #           step, because that PROVES the run completed - the honest verdict is
  #           "nothing to recover", not "never installed"
  COUT="$(OC_DEPLOY_STATE_DIR="$SD7" "$RR_BIN" recover-receipt --run 999999999 --dry-run 2>&1)"; CRC=$?
  check_rc "recover-selector-nomatch-rc" $CRC 2
  check_has "recover-selector-nomatch-msg" "$COUT" "NO journal"
  case "$COUT" in *".jsonl"*) fail=$((fail+1)); echo "SELFTEST FAIL: recover-selector-nomatch fell back to a journal" ;; *) pass=$((pass+1)) ;; esac
  COUT="$(OC_DEPLOY_STATE_DIR="$SD7" "$RR_BIN" recover-receipt --sha deadbeefdeadbeefdeadbeefdeadbeefdeadbeef --dry-run 2>&1)"; CRC=$?
  check_rc "recover-selector-nomatch-sha-rc" $CRC 2
  # several journals share run 790 here (one complete, two truncated): the complete
  # one must win, so the verdict is the honest "swap completed" - the exact
  # inversion of the reported false negative.
  COUT="$(OC_DEPLOY_STATE_DIR="$SD7" "$RR_BIN" recover-receipt --run 790 --dry-run 2>&1)"; CRC=$?
  check_rc "recover-selector-prefers-complete-rc" $CRC 0
  check_has "recover-selector-prefers-complete-msg" "$COUT" "already carries a receipt step"
  # ---------------------------------------------------------------------
  # 22h. factory #455 — THE SWAP DETACH MUST PUT THE SWAP IN ITS OWN PROCESS
  #      GROUP, AND MUST KEEP `--scope`.
  #
  #      THE DEFECT: the shipped default was `systemd-run --user --scope
  #      --collect`. A bare `--scope` runs the payload in the LAUNCHER'S own
  #      process group (measured on this box: child pgid == launcher pgid), so
  #      the step-8 bounce — which signals the launcher's group — reaches the
  #      swap itself. THE FIX adds `setsid -w`: its own session/group for the
  #      swap, and it still BLOCKS to return the child's rc.
  #
  #      WHY `--scope` IS KEPT HERE while factory#454 replaced the SHIP CHAIN's
  #      scope with a transient SERVICE. The two sites have opposite
  #      constraints; copying #454's shape into oc-swap is a regression.
  #        (1) #454's defect is a scope being collected WITH its launcher. A
  #            scope's GRANDCHILD survives that teardown (measured on this box:
  #            a marker written at t+8 s after `systemctl --user stop` of the
  #            launcher scope, while a positive control in a plain unit died),
  #            so #454's deadline problem does not reach this site at all — and
  #            oc-swap's caller is normally the ALREADY-detached chain.
  #        (2) a transient SERVICE starts with the caller's exported env AND
  #            cwd DROPPED (measured: CWD=/root, guard var unset), while oc-swap
  #            honours SEVEN caller-exported OC_* vars (OC_SWAP_SIDECARS,
  #            OC_SWAP_TRUNK_WORKFLOW, OC_SWAP_UNIT, OC_SWAP_IN_UNIT_CGROUP,
  #            OC_DEPLOY_NOPUBLISH, OC_SWAP_DETACH_CMD, OC_SWAP_DETACHED) and
  #            sets the loop guard as an ENV PREFIX on the exec line, i.e.
  #            inherited-only by construction. Under a service `OC_SWAP_SIDECARS`
  #            would vanish SILENTLY: the swap would still complete GREEN with
  #            the sibling profiles quietly NOT restarted.
  #
  #      NO COPY OF THE DEFAULT STRING LIVES IN THIS FILE. `exec` is a bash
  #      builtin a function may shadow, so $T/d455-argv.sh lifts the SHIPPED
  #      swap_in_bounce_cgroup/swap_ensure_detached out of oc-swap, RUNS them,
  #      and dumps the argv the shipped code actually builds; every arm below
  #      asserts on THAT array. An arm that grepped the source for
  #      `--expand-environment=no` could not catch the FLAG-ORDER bug: the exec
  #      line is UNQUOTED, so the string word-splits and the order IS argv
  #      order — put `--expand-environment=no` AFTER the command word `setsid`
  #      and systemd-run executes `setsid --expand-environment=no …`, which
  #      answers `setsid: unrecognized option` rc=1 and the payload NEVER RUNS
  #      (measured). The index-order arm catches that; the end-to-end run proves
  #      the payload really ran.
  #
  #      HERMETICITY: the argv-shape arms need no bus and ALWAYS run. The arms
  #      that exec the default ask the user bus first and `skip` — loudly,
  #      through this suite's SKIP counter, never a silent green. A missing
  #      SEAM (an empty argv capture) is a FAIL, never a skip: a mutant must not
  #      pass vacuously.
  # ---------------------------------------------------------------------
  _d455_has_bus() { [ -n "${XDG_RUNTIME_DIR:-}" ] || return 1; systemd-run --user --scope --collect /bin/true >/dev/null 2>&1; }
  cat > "$T/d455-launch.sh" <<'D455L'
#!/usr/bin/env bash
# Records its OWN pgid — it IS the launcher the shipped detach runs under, and
# execs (same pid, same pgid) so the recorded value is the launcher's.
sed 's/.*) //' /proc/self/stat 2>/dev/null | awk '{print $3}' > "${LAUNCH_PGID_DUMP:?}"
exec "$@"
D455L
  cat > "$T/d455-argv.sh" <<'D455A'
#!/usr/bin/env bash
# $1 = the shipped oc-swap under test ; $2 = SELF ; $3 = MODE ; rest = ORIG_ARGS
# Lifts the two shipped functions VERBATIM (awk range on the file itself, the
# same lift the #359 arms use) and runs the shipped swap_ensure_detached with
# `exec` SHADOWED by a function, so the argv recorded in ARGV_DUMP is the argv
# the SHIPPED code builds — never a copy a harness could drift from.
set -u
_UNDER="$1"; SELF="$2"; MODE="$3"; shift 3
ORIG_ARGS=("$@")
OC_DEPLOY_PROG=d455-probe
eval "$(awk '/^swap_in_bounce_cgroup\(\)/,/^}/' "$_UNDER")"
eval "$(awk '/^swap_ensure_detached\(\)/,/^}/' "$_UNDER")"
exec() {
  printf '%s\0' "$@" > "${ARGV_DUMP:?}"
  printf '%s\n' "${OC_SWAP_DETACHED-<unset>}" > "${PREFIX_DUMP:?}"
  [ "${OC455_REAL_EXEC:-0}" = "1" ] || return 0
  command "$@"      # the real run: the real rc comes back, never a canned one
}
swap_ensure_detached; _rc=$?
printf '%s\n' "$_rc" > "${RC_DUMP:?}"
exit "$_rc"
D455A
  cat > "$T/d455-self.sh" <<'D455S'
#!/usr/bin/env bash
# $1 = MODE (swap-execute) ; $2 = submode ; $3 = marker/payload file ;
# $4 = shipped oc-swap (for the verbatim guard lift). Later args are ORIG_ARGS
# and are ignored here.
set -u
SUB="${2:-zero}"; M="${3:-/dev/null}"; SHIP="${4:-}"
case "$SUB" in
  rc7)  exit 7 ;;
  zero) exit 0 ;;
  term) sleep 1; kill -TERM $$ ;;
  kill) sleep 1; kill -KILL $$ ;;
esac
{
  printf 'PID=%s\n' "$$"
  printf 'PGID=%s\n' "$(sed 's/.*) //' /proc/self/stat 2>/dev/null | awk '{print $3}')"
  printf 'CWD=%s\n' "$(pwd)"
  printf 'DET=%s\n' "${OC_SWAP_DETACHED-<unset>}"
  printf 'SIDE=%s\n' "${OC_SWAP_SIDECARS-<unset>}"
  printf 'TRUNK=%s\n' "${OC_SWAP_TRUNK_WORKFLOW-<unset>}"
  printf 'CGROUP=%s\n' "$(tr '\n' ';' < /proc/self/cgroup 2>/dev/null)"
} > "$M"
[ -n "$SHIP" ] || exit 0
# The `:88` guard, lifted VERBATIM from the shipped tool and run HERE, inside
# the unit the real default just put us in. `swap_in_bounce_cgroup || return 0`
# is the ONLY thing standing between a dropped caller env and a detach LOOP, so
# it gets its own arm plus the negative control below.
_self_unit="$(sed -n 's#.*/\([^/][^/]*\)$#\1#p' /proc/self/cgroup 2>/dev/null | head -1)"
(
  unset OC_SWAP_DETACHED OC_SWAP_IN_UNIT_CGROUP OC_SWAP_UNIT
  OC_DEPLOY_PROG=d455-child; SELF=/bin/true; MODE=swap-execute; ORIG_ARGS=()
  eval "$(awk '/^swap_in_bounce_cgroup\(\)/,/^}/' "$SHIP")"
  eval "$(awk '/^swap_ensure_detached\(\)/,/^}/' "$SHIP")"
  exec() { _e=1; return 0; }
  _e=0; OC_SWAP_IN_UNIT_CGROUP=auto; swap_in_bounce_cgroup
  printf 'PRED_DEFAULT_RC=%s\n' "$?"
  _e=0; OC_SWAP_IN_UNIT_CGROUP=auto; swap_ensure_detached
  printf 'ENSURE_DEFAULT_RC=%s\n' "$?"; printf 'ENSURE_DEFAULT_EXEC=%s\n' "$_e"
  # NEGATIVE CONTROL: name THIS unit, so the simulated inside-bounce case fires.
  # It must return non-zero from the predicate AND proceed to exec — a guard
  # that returned 0 unconditionally would green the arm above while being
  # exactly the infinite-detach-regression it exists to catch.
  _e=0; OC_SWAP_UNIT="$_self_unit"; OC_SWAP_IN_UNIT_CGROUP=auto; swap_in_bounce_cgroup
  printf 'PRED_SELFUNIT_RC=%s\n' "$?"
  _e=0; OC_SWAP_UNIT="$_self_unit"; OC_SWAP_IN_UNIT_CGROUP=auto; swap_ensure_detached
  printf 'ENSURE_SELFUNIT_RC=%s\n' "$?"; printf 'ENSURE_SELFUNIT_EXEC=%s\n' "$_e"
  # and the loop guard's env half, forced inside: no exec at all.
  _e=0; OC_SWAP_UNIT="$_self_unit"; OC_SWAP_IN_UNIT_CGROUP=1; OC_SWAP_DETACHED=1
  swap_ensure_detached
  printf 'ENSURE_LOOPGUARD_RC=%s\n' "$?"; printf 'ENSURE_LOOPGUARD_EXEC=%s\n' "$_e"
) >> "$M" 2>/dev/null
exit 0
D455S
  chmod +x "$T/d455-launch.sh" "$T/d455-argv.sh" "$T/d455-self.sh"
  mkdir -p "$T/d455-cwd"
  # ---- the argv the SHIPPED default builds — NO bus needed, never skipped ----
  _d455_capture() { # $1 = OC_SWAP_DETACH_CMD override ("" = the shipped default)
    local cmdo="$1"; local -a e
    e=(env -u OC_SWAP_DETACHED -u OC_SWAP_UNIT OC_SWAP_IN_UNIT_CGROUP=1
          ARGV_DUMP="$T/d455-cap.bin" PREFIX_DUMP="$T/d455-cap.env"
          RC_DUMP="$T/d455-cap.rc")
    [ -n "$cmdo" ] && e+=(OC_SWAP_DETACH_CMD="$cmdo")
    rm -f "$T/d455-cap.bin" "$T/d455-cap.env" "$T/d455-cap.rc"
    "${e[@]}" bash "$T/d455-argv.sh" "$SRC_SWAP" "$T/d455-self.sh" swap-execute \
      witness "$T/d455-cap-marker" "$SRC_SWAP" >/dev/null 2>&1
    printf '%s' "$?" > "$T/d455-cap.sh_rc"
  }
  local -a _D455A=()
  _d455_capture ""
  if [ -s "$T/d455-cap.bin" ]; then mapfile -d '' -t _D455A < "$T/d455-cap.bin"; fi
  if [ "${#_D455A[@]}" -eq 0 ]; then
    fail=$((fail+1))
    echo "SELFTEST FAIL: 455-default-detach-argv-captured — the shipped swap_ensure_detached exec'd NOTHING (a missing seam is a FAIL, never a skip; the argv arms below cannot run)"
  else
    pass=$((pass+1))
    _d455_idx() { # $1 = exact argv word -> 0-based index, or -1
      local i
      for i in "${!_D455A[@]}"; do [ "${_D455A[$i]}" = "$1" ] && { printf '%s\n' "$i"; return 0; }; done
      printf '%s\n' -1
    }
    local _d455_i_setsid _d455_i_exp _d455_i_w _d455_i_scope
    _d455_i_setsid="$(_d455_idx setsid)"
    _d455_i_exp="$(_d455_idx --expand-environment=no)"
    _d455_i_w="$(_d455_idx -w)"
    _d455_i_scope="$(_d455_idx --scope)"
    [ "${_D455A[0]}" = "systemd-run" ] && [ "${_D455A[1]}" = "--user" ] && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 455-default-detach-runs-under-user-manager (argv[0..1] = '${_D455A[0]:-} ${_D455A[1]:-}', want systemd-run --user)"; }
    # KEEPS the scope. This is the deliberate DIVERGENCE from #454 (whose fix
    # was a transient service): a scope is what preserves the caller's env+cwd
    # here, and a scope grandchild outlives its launcher's teardown.
    [ "$_d455_i_scope" -ge 0 ] && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 455-default-detach-keeps-scope (argv: ${_D455A[*]})"; }
    [ "$(_d455_idx --collect)" -ge 0 ] && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 455-default-detach-collect"; }
    # `setsid -w`: its own session AND it blocks for the child's rc.
    [ "$_d455_i_setsid" -ge 0 ] && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 455-default-detach-moves-pgid (no setsid in argv: ${_D455A[*]} — bare --scope leaves the swap in the LAUNCHER's pgid)"; }
    if [ "$_d455_i_setsid" -ge 0 ] && [ "$_d455_i_w" = "$((_d455_i_setsid+1))" ]; then pass=$((pass+1))
    else fail=$((fail+1)); echo "SELFTEST FAIL: 455-default-detach-blocks (setsid at $_d455_i_setsid, -w at $_d455_i_w — bare setsid returns the moment it forks and the swap's rc is LOST)"; fi
    # FLAG ORDER: `--expand-environment=no` MUST precede the command word.
    # Measured: reversed, systemd-run hands `--expand-environment=no` to setsid,
    # which answers `unrecognized option` rc=1 and the payload never runs.
    if [ "$_d455_i_exp" -ge 0 ] && [ "$_d455_i_setsid" -ge 0 ] && [ "$_d455_i_exp" -lt "$_d455_i_setsid" ]; then pass=$((pass+1))
    else fail=$((fail+1)); echo "SELFTEST FAIL: 455-default-detach-flag-before-command-word (--expand-environment=no at $_d455_i_exp, setsid at $_d455_i_setsid — after the command word setsid rejects it and the swap NEVER RUNS)"; fi
    # the payload follows the flag block: <cmd words> SELF MODE ORIG_ARGS...
    local _d455_i_self="$(_d455_idx "$T/d455-self.sh")"
    [ "$_d455_i_self" -gt 0 ] && [ "${_D455A[$((_d455_i_self+1))]}" = "swap-execute" ] && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 455-default-detach-reexecs-self-and-mode (SELF at $_d455_i_self in: ${_D455A[*]})"; }
    # the loop-guard env PREFIX on the exec line (`OC_SWAP_DETACHED=1 exec …`).
    [ "$(cat "$T/d455-cap.env" 2>/dev/null)" = "1" ] && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 455-detach-sets-loop-guard-in-child (prefix env = '$(cat "$T/d455-cap.env" 2>/dev/null)', want 1)"; }
  fi
  # ---- the live arms: the REAL default end to end -------------------------
  # $1 = OC_SWAP_DETACH_CMD override ("" = shipped default) ; $2 = submode ;
  # $3 = marker. Reads the child's witness back out of the marker file.
  _d455_live() {
    local cmdo="$1" sub="$2" marker="$3" _rc=0; local -a e
    e=(env -u OC_SWAP_DETACHED -u OC_SWAP_UNIT OC_SWAP_IN_UNIT_CGROUP=1
          OC_SWAP_SIDECARS=1 OC_SWAP_TRUNK_WORKFLOW="$_d455_sent" OC455_REAL_EXEC=1
          ARGV_DUMP="$T/d455-live.bin" PREFIX_DUMP="$T/d455-live.env"
          RC_DUMP="$T/d455-live.rc" LAUNCH_PGID_DUMP="$T/d455-live.pgid")
    [ -n "$cmdo" ] && e+=(OC_SWAP_DETACH_CMD="$cmdo")
    rm -f "$T/d455-live.pgid" "$T/d455-live.rc" "$marker"
    ( cd "$T/d455-cwd" && "${e[@]}" setsid -w bash "$T/d455-launch.sh" \
        bash "$T/d455-argv.sh" "$SRC_SWAP" "$T/d455-self.sh" swap-execute \
        "$sub" "$marker" "$SRC_SWAP" ) >/dev/null 2>"$T/d455-live.err" || _rc=$?
    _D455RC=$_rc
  }
  _d455_f() { sed -n "s/^$2=//p" "$1" 2>/dev/null | head -1; }
  local _d455_sent="d455-trunk-sentinel-$$"
  if ! _d455_has_bus; then
    skip "455-detach-live-default-e2e (no systemd user bus on this box)"
    skip "455-detach-live-pgid-and-rc (no systemd user bus on this box)"
    skip "455-detach-live-env-cwd (no systemd user bus on this box)"
    skip "455-detach-live-guard-and-pgid-control (no systemd user bus on this box)"
  else
    # (a) THE DEFAULT, END TO END. This is the arm a flag-order mutant reds:
    #     reversed, the payload never runs and there is no marker at all.
    _d455_live "" witness "$T/d455-w.marker"
    if [ -f "$T/d455-w.marker" ]; then pass=$((pass+1))
    else fail=$((fail+1)); echo "SELFTEST FAIL: 455-detach-default-e2e-payload-ran (no marker; launcher rc=$_D455RC, stderr: $(tr '\n' '|' < "$T/d455-live.err" 2>/dev/null | head -c 300))"; fi
    check_rc "455-detach-default-e2e-rc0" "$_D455RC" 0
    local _d455_pid _d455_pgid _d455_lpg
    _d455_pid="$(_d455_f "$T/d455-w.marker" PID)"
    _d455_pgid="$(_d455_f "$T/d455-w.marker" PGID)"
    _d455_lpg="$(cat "$T/d455-live.pgid" 2>/dev/null)"
    # (b) ITS OWN PROCESS GROUP. Bare `--scope` (the defect) leaves the child in
    #     the launcher's pgid — measured child pgid == launcher pgid — so the
    #     step-8 group signal reaches the swap itself.
    if [ -n "$_d455_pgid" ] && [ "$_d455_pgid" = "$_d455_pid" ]; then pass=$((pass+1))
    else fail=$((fail+1)); echo "SELFTEST FAIL: 455-detach-child-leads-own-group (child pgid=$_d455_pgid pid=$_d455_pid — under bare --scope the child inherits the launcher's group)"; fi
    if [ -n "$_d455_pgid" ] && [ -n "$_d455_lpg" ] && [ "$_d455_pgid" != "$_d455_lpg" ]; then pass=$((pass+1))
    else fail=$((fail+1)); echo "SELFTEST FAIL: 455-detach-child-pgid-differs-from-launcher (child pgid=$_d455_pgid launcher pgid=$_d455_lpg)"; fi
    check_has "455-detach-child-runs-in-a-systemd-scope" "$(_d455_f "$T/d455-w.marker" CGROUP)" "run-"
    check_has "455-detach-child-scope-is-collectable" "$(_d455_f "$T/d455-w.marker" CGROUP)" ".scope"
    # (c) ENV + CWD INHERITANCE — the arm that reds #454's SERVICE shape here.
    #     Losing this is SILENT: OC_SWAP_SIDECARS vanishes and the swap still
    #     completes GREEN with the siblings not restarted. The sentinel is
    #     compared by VALUE (a wrong-but-non-empty value is the failure mode
    #     that reads as success).
    check_rc "455-detach-child-sees-guard-var" "$(_d455_f "$T/d455-w.marker" DET)" "1"
    check_rc "455-detach-child-sees-sidecars-var" "$(_d455_f "$T/d455-w.marker" SIDE)" "1"
    check_rc "455-detach-child-sees-env-sentinel" "$(_d455_f "$T/d455-w.marker" TRUNK)" "$_d455_sent"
    check_rc "455-detach-child-sees-cwd" "$(_d455_f "$T/d455-w.marker" CWD)" "$T/d455-cwd"
    # (d) RC FIDELITY through the detach. NOTE: bare `setsid` DOES propagate the
    #     rc on util-linux 2.39.3 (measured 7/143/137 both ways), so these arms
    #     do NOT discriminate bare from `-w` — the `-w` arm above does. They pin
    #     the contract: the swap's exit code reaches its caller.
    _d455_live "" term "$T/d455-w.term";  check_rc "455-detach-rc-sigterm-143" "$_D455RC" 143
    _d455_live "" kill "$T/d455-w.kill";  check_rc "455-detach-rc-sigkill-137" "$_D455RC" 137
    _d455_live "" rc7  "$T/d455-w.rc7";   check_rc "455-detach-rc-exit7-7"      "$_D455RC" 7
    _d455_live "" zero "$T/d455-w.zero";  check_rc "455-detach-rc-zero-control"  "$_D455RC" 0
    # (e) THE `:88` GUARD, RUN INSIDE THE UNIT THE REAL DEFAULT CREATED. Lifted
    #     verbatim and evaluated in the child (see d455-self.sh): with the
    #     DEFAULT OC_SWAP_UNIT the predicate must not match the run-*.scope, so
    #     `swap_in_bounce_cgroup || return 0` returns 0 and NO re-exec happens —
    #     that is the only thing between a dropped var and a detach loop.
    _d455_live "" witness "$T/d455-guard.marker"
    check_rc "455-guard-returns-0-inside-the-new-unit" "$(_d455_f "$T/d455-guard.marker" ENSURE_DEFAULT_RC)" "0"
    check_rc "455-guard-does-not-reenter-on-its-own-scope" "$(_d455_f "$T/d455-guard.marker" ENSURE_DEFAULT_EXEC)" "0"
    # NEGATIVE CONTROL 1: name that very scope as OC_SWAP_UNIT and the predicate
    # fires (rc 0) and the guard proceeds to exec — so the arm above cannot be
    # passing because the guard returns 0 unconditionally.
    check_rc "455-guard-inside-bounce-predicate-fires" "$(_d455_f "$T/d455-guard.marker" PRED_SELFUNIT_RC)" "0"
    check_rc "455-guard-inside-bounce-does-exec" "$(_d455_f "$T/d455-guard.marker" ENSURE_SELFUNIT_EXEC)" "1"
    # NEGATIVE CONTROL 2: the loop guard's env half suppresses the re-exec even
    # when forced inside — without it the first detach would detach forever.
    check_rc "455-guard-loop-var-suppresses-reexec" "$(_d455_f "$T/d455-guard.marker" ENSURE_LOOPGUARD_EXEC)" "0"
    # (f) MUTATION CONTROL for the pgid arms: the PRE-#455 default string,
    #     supplied through the tool's own OC_SWAP_DETACH_CMD seam, must leave
    #     the child in the LAUNCHER's group — proving the two pgid arms above
    #     can actually SEE the defect. (The scope still inherits env, so the
    #     env arms stay green: the two defects are independent.)
    _d455_live "systemd-run --user --scope --collect" witness "$T/d455-w-old.marker"
    local _d455_opid _d455_opgid _d455_olpg
    _d455_opid="$(_d455_f "$T/d455-w-old.marker" PID)"
    _d455_opgid="$(_d455_f "$T/d455-w-old.marker" PGID)"
    _d455_olpg="$(cat "$T/d455-live.pgid" 2>/dev/null)"
    if [ -n "$_d455_opgid" ] && [ -n "$_d455_olpg" ] && [ "$_d455_opgid" = "$_d455_olpg" ] && [ "$_d455_opgid" != "$_d455_opid" ]; then pass=$((pass+1))
    else fail=$((fail+1)); echo "SELFTEST FAIL: 455-pgid-mutation-control (pre-#455 default: child pgid=$_d455_opgid pid=$_d455_opid launcher pgid=$_d455_olpg — the pgid arms are vacuous if this does not match the launcher)"; fi
    check_rc "455-pgid-mutation-control-env-still-inherited" "$(_d455_f "$T/d455-w-old.marker" SIDE)" "1"
  fi
  # 18. structural guard: the fanout lock NAME must be ignorable by the repo.
  #     Defect class (HQ dispatch 2026-09-13): `fanout.lock.<runid>` ENDS in the
  #     run id, so the state repo's only rule (`*.lock`) CANNOT match it and 12
  #     such locks ended up TRACKED. Every other lock here ends in .lock
  #     (LEDGER.lock, host-swap.lock, run/wave-*.lock) - this one was the outlier.
  LOCKLINE="$(grep -m1 '^  local lockfile=' "$SRC_FANOUT" 2>/dev/null)"
  case "$LOCKLINE" in
    *'"$STATE_DIR/fanout.'*'.lock"'*) pass=$((pass+1)) ;;
    *) fail=$((fail+1)); echo "SELFTEST FAIL: fanout lockfile does not END in .lock (ignorable-name invariant): ${LOCKLINE:-<line not found>}" ;;
  esac
  # 18b. the state repo's own ignore rule must actually match the new name.
  if [ -f "${OC_DEV_STATE:-/nonexistent}/.gitignore" ]; then
    if python3 - "${OC_DEV_STATE:-/nonexistent}" <<'OCPY' 2>/dev/null; then pass=$((pass+1))

import fnmatch, sys
pats = [l.strip() for l in open(sys.argv[1] + '/.gitignore') if l.strip() and not l.startswith('#')]
sys.exit(0 if any(fnmatch.fnmatch('fanout.4242.lock', p) for p in pats) else 1)
OCPY
    else fail=$((fail+1)); echo "SELFTEST FAIL: state repo .gitignore does not ignore fanout.<run>.lock"; fi
  else
    pass=$((pass+1))   # state repo absent in this environment; the suffix arm above stands
  fi
  # ---- #77: scheduling class. Deploys are BACKGROUND work: `low` is the
  # default, and the class is read back off the kernel rather than echoed from
  # the flag just parsed.
  #
  # Each probe forces niceness 0 inside its own subshell first. The battery
  # renices itself to 19 (#76), so without that baseline a child which lowers
  # NOTHING inherits 19 -- a `nice=0` assertion then fails for the wrong reason
  # and, worse, a `nice=19` assertion passes for the wrong reason. #76 measured
  # exactly that failure: a mutant that never renices read 19 and the control
  # called it success.
  rc=0; out="$(bash -c 'renice -n 0 -p $$ >/dev/null 2>&1 || :; exec "$0" ship --resolve-priority' "$BUILD_BIN" 2>&1)" || rc=$?
  check_rc "priority-default-rc0" "$rc" 0
  check_has "priority-default-class-low" "$out" "priority=low"
  check_has "priority-default-nice-19" "$out" "nice=19"
  # #77 req 2: the BUILD CHILD, not just this process. The probe forks a real
  # child after the renice; if the apply moved below the child spawn this leg
  # reads child_nice=0 while the parent still reads 19, so it discriminates
  # ORDERING rather than merely restating the parent arm.
  check_has "priority-default-child-nice-19" "$out" "child_nice=19"
  check_has "priority-default-applied-names-renice" "$out" "renice"

  # `normal` must really leave the process alone, asserted from a 0 baseline so
  # "did nothing" is distinguishable from "inherited 0".
  rc=0; out="$(bash -c 'renice -n 0 -p $$ >/dev/null 2>&1 || :; exec "$0" ship --priority normal --resolve-priority' "$BUILD_BIN" 2>&1)" || rc=$?
  check_rc "priority-normal-rc0" "$rc" 0
  check_has "priority-normal-class" "$out" "priority=normal"
  check_has "priority-normal-nice-0" "$out" "nice=0"
  check_has "priority-normal-child-nice-0" "$out" "child_nice=0"
  check_has "priority-normal-applied-none" "$out" "applied=none"

  # A typo is refused, never silently treated as `normal`: an accepted-but-inert
  # flag is indistinguishable from an honoured one.
  rc=0; out="$("$BUILD_BIN" ship --priority hig --resolve-priority 2>&1)" || rc=$?
  check_rc "priority-bad-value-rc2" "$rc" 2
  # The rc alone is NOT sufficient here: an unvalidated `--priority` also exits 2,
  # downstream, on the missing-`--sha` usage die. Measured: the neutered mutant
  # returns rc 2 for that unrelated reason, so an rc-only leg passes on a tool
  # with no validation at all. The diagnostic is the discriminator.
  rc=0; out="$("$BUILD_BIN" ship --priority 2>&1)" || rc=$?
  check_rc "priority-missing-value-rc2" "$rc" 2
  check_has "priority-missing-value-names-the-flag" "$out" "--priority needs"

  # The class must reach the OPERATOR: the stderr line prints on every non-probe
  # invocation, so a lane reading a deploy log can classify the run without
  # re-deriving it from argv.
  rc=0; out="$(renice -n 0 -p $$ >/dev/null 2>&1 || :; "$BUILD_BIN" ship 2>&1)" || rc=$?
  check_has "priority-stderr-names-class" "$out" "priority=low (nice=19"

  # T-5: `oc-deploy features` is the DOCUMENTED entry; the standalone helper is
  #     internal. The leg that matters is the ONE VALUE: the verb and the
  #     helper must print the SAME set — that is the whole defect (two
  #     commands, one value, and a lane asking the helper directly could get a
  #     value the ship path disagreed with).
  printf '#!/usr/bin/env bash\necho telegram,browser\n' > "$SD/tools/carrier-multi"; chmod +x "$SD/tools/carrier-multi"
  out="$(OC_DEPLOY_CARRIER="$SD/tools/carrier-multi" "$BUILD_BIN" features 2>&1)"; rc=$?
  check_rc "features-rc0" "$rc" 0
  check_has "features-prints-the-set" "$out" "telegram,browser"
  # same value as the helper itself, read in the same run with the SAME argv
  # (empty: the helper takes no fetch flag since #168 cut 2)
  helper_out="$("$SD/tools/carrier-multi" 2>/dev/null)"
  if [ "$out" = "$helper_out" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: features value != helper value"; fi

  # an arg-echoing stub: it REPORTS what the verb forwarded, so the
  # transparency of the wrapper is asserted, not assumed
  printf '#!/usr/bin/env bash\nprintf "args:[%%s]\\n" "$*"\necho telegram\n' > "$SD/tools/carrier-args"; chmod +x "$SD/tools/carrier-args"

  # #168 cut 2: there is NO fetch flag any more — the carrier yml is read
  # REMOTELY, one code path, so there is no freshness choice left to forward.
  # The verb must add NOTHING it was not given: an EMPTY argv is asserted
  # EXACTLY, so a reintroduced implicit flag reddens here rather than shipping.
  out="$(OC_DEPLOY_CARRIER="$SD/tools/carrier-args" "$BUILD_BIN" features 2>&1)"
  check_has "features-forwards-no-implicit-flag" "$out" "args:[]"

  # --repo is forwarded (the verb is a transparent wrapper, not a second reader)
  out="$(OC_DEPLOY_CARRIER="$SD/tools/carrier-args" "$BUILD_BIN" features --repo /tmp/somewhere 2>&1)"
  check_has "features-forwards-repo" "$out" "--repo /tmp/somewhere"

  # The DELETED flags are refused, never silently accepted: a caller still
  # passing --fetch/--no-fetch gets a loud rc 1 naming the flag, so a stale
  # invocation fails visibly instead of quietly doing nothing.
  for _dead in --fetch --no-fetch; do
    out="$(OC_DEPLOY_CARRIER="$SD/tools/carrier-args" "$BUILD_BIN" features "$_dead" 2>&1)"; rc=$?
    check_rc "features-refuses${_dead//-/}" "$rc" 1
    check_has "features-refuses${_dead//-}-names-flag" "$out" "unknown arg"
  done

  # A carrier read FAILURE aborts loudly — never a silent fallback set.
  out="$(OC_DEPLOY_CARRIER="$SD/tools/carrier-fail" "$BUILD_BIN" features 2>&1)"; rc=$?
  check_rc "features-carrier-fail-rc" "$rc" 3
  check_has "features-carrier-fail-names-tool" "$out" "carrier features read FAILED"

  # An unknown flag is refused (rc 1), never ignored.
  out="$("$BUILD_BIN" features --zzz-bogus 2>&1)"; rc=$?
  check_rc "features-unknown-arg-rc1" "$rc" 1
  check_has "features-unknown-arg-names-flag" "$out" "unknown arg"

  # The usage line lists the verb (a verb nobody can discover is not a verb).
  out="$("$BUILD_BIN" --help 2>&1)"
  check_has "features-in-usage" "$out" "features [--repo P]"

  # T-5 ONE-READER guard. The behavioural legs above prove the VERB works; they
  #     cannot prove the SHIP PATH reads through the SAME reader, because the
  #     direct-call mutant produces byte-identical output (measured: MUT B
  #     reddens NOTHING). So the invariant is asserted STRUCTURALLY: the
  #     carrier tool is invoked from EXACTLY ONE place in this file — the
  #     shared reader — and the ship path calls THAT reader. A second call
  #     site is a second reader, and two readers are the defect this verb
  #     exists to remove.
  # the [c] bracket keeps the guard's OWN pattern from matching itself
  # T5-bis: "this file" is now the SPLIT (lib + four tools), so the guard counts
  # over all five — a second reader anywhere in the split is still a second reader.
  # #168 cut 2: the guard counted a FLAG SPELLING (`--fetch`), so deleting the
  # flag would have made it vacuous — it now counts INVOCATIONS, which survive
  # any flag change: the helper is EXECUTED on exactly one line (the reader's)
  # and `carrier_features` is CALLED from exactly two (the features_run wrapper
  # and the ship path's default resolution). Both are structural, not textual.
  # #228: the guard's scope was wrong TWICE, and each half hid the other.
  #   (a) BY FILE LIST — it named five files; oc-seal was not one of them, and
  #       oc-seal:211 executed the helper to fill `--order-features` on the
  #       WRITE side of the order ledger (the value later compared against what
  #       actually shipped, so a divergent read there is not cosmetic).
  #   (b) BY SPELLING — `_cf_exec` grepped only the lib's own `"$tool" "${args…`
  #       form, which oc-seal's `"$OC_TOOLS_DIR/ship/oc-features"` cannot match.
  #       Adding the file alone would STILL have read green.
  # The invariant the guard declares ("the carrier helper is EXECUTED on exactly
  # one line") was false while the guard read green, which is worse than no
  # guard: a future lane believes a guarantee that does not hold. Both halves
  # are widened, and the count is asserted at ZERO for the second site because
  # the site was ROUTED AWAY (oc-seal now calls `oc-build features`) rather
  # than taught to the guard — the fix removes the second reader instead of
  # declaring it.
  _SPLIT_FILES="$SRC_LIB $SRC_BUILD $SRC_SWAP $SRC_FANOUT $SRC_STATUS $SRC_SEAL"
  _cf_calls() { grep -h 'carrier_features' "$@" 2>/dev/null | grep -v '^[[:space:]]*#' | grep -v 'carrier_features() {' | wc -l | tr -d ' '; }
  # ANY execution of the helper path, in ANY spelling: the lib's
  # `"$tool" "${args…`, a `$(…/oc-features …)` command substitution, a bare
  # `/oc-features` call, or an assignment from one. Written as a path-shaped
  # pattern so a rename of the variable cannot blind it the way `$tool` did.
  _cf_exec()  { grep -hE '"\$tool" "\$\{args|ship/oc-features' "$@" 2>/dev/null \
                  | grep -v '^[[:space:]]*#' | wc -l | tr -d ' '; }
  n_reader="$(_cf_calls $_SPLIT_FILES)"
  n_exec="$(_cf_exec $_SPLIT_FILES)"
  if [ "$n_reader" -eq 2 ] && [ "$n_exec" -eq 1 ]; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: one-reader guard broken (carrier_features calls=$n_reader want 2, helper exec sites=$n_exec want 1 — a NON-ONE count here means a second reader exists in the split, e.g. a tool calling ship/oc-features directly instead of \`oc-build features\`)"
  fi
  # The oc-seal half must be LOAD-BEARING, not merely included: assert that the
  # widened predicate actually SEES a helper execution in oc-seal when one is
  # present, and sees NONE now that it is routed away. Without this pair the
  # file could be dropped from _SPLIT_FILES again and nothing would redden.
  printf 'X="$(\"$OC_TOOLS_DIR/ship/oc-features\" 2>/dev/null)"\n' > "$T/seal-mutant.sh"
  if [ "$(_cf_exec "$T/seal-mutant.sh")" -eq 1 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: #228 the widened _cf_exec cannot SEE a direct helper execution (the spelling half is still blind)"; fi
  rm -f "$T/seal-mutant.sh"
  # membership is ITSELF pinned: the pre-fix defect was that oc-seal was not in
  # the list, so dropping it again must redden here rather than pass silently
  # (with the site routed away, every other leg stays green without it).
  case " $_SPLIT_FILES " in
    *" $SRC_SEAL "*) pass=$((pass+1)) ;;
    *) fail=$((fail+1)); echo "SELFTEST FAIL: #228 oc-seal is NOT in _SPLIT_FILES — the guard cannot watch the file the second reader lived in" ;;
  esac
  if [ "$(_cf_exec "$SRC_SEAL")" -eq 0 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: #228 oc-seal still EXECUTES the carrier helper directly ($(_cf_exec "$SRC_SEAL") site(s)) — it must call oc-build features"; fi
  grep -q 'ship/oc-build" features' "$SRC_SEAL" && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: #228 oc-seal does not route its feature default through oc-build features"; }
  # POSITIVE CONTROL (AGENTS rule 7): a guard that reads 0 because its pattern
  # matches nothing is indistinguishable from a clean tree. A synthetic second
  # reader appended to a COPY must move BOTH counts, else the guard is dead.
  printf 'x="$(carrier_features)"\n' > "$T/extra-reader.sh"
  if [ "$(_cf_calls $_SPLIT_FILES "$T/extra-reader.sh")" -eq 3 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: one-reader guard control did not move (a second reader would pass unnoticed)"; fi
  rm -f "$T/extra-reader.sh"

  # ---------------------------------------------------------------- #124 --
  # 23. THE RECEIPT LEG'S FALSE POSITIVE (#124). The pre-fix leg posted
  #     `message/send` with `role:"ROLE_USER"`. The gateway answers HTTP 200
  #     with a JSON-RPC ERROR body (-32602 unknown variant ROLE_USER), so
  #     curl's rc was 0, the journal recorded `a2a_accepted:true`, and nothing
  #     was ever delivered. 242 of 473 receipt rows in the live journal carry
  #     that false `true`. A `message/send` ALSO mints a real task server-side,
  #     so fixing only the role would have re-armed the same false positive one
  #     layer down: the leg must speak `session/notify` and gate on the parsed
  #     outcome. These arms are a SET — the error body must FAIL and a real
  #     delivery must still PASS, because an arm that only proves "errors fail"
  #     also passes on a leg that delivers nothing at all.
  local A2A_URL_SAVE="$A2A_URL" A2A_CURL_SAVE="$A2A_CURL" SESS_SAVE="${OC_DEPLOY_RECEIPT_SESSION:-}"
  local stub="$T/stub-a2a" stublog="$T/stub-a2a.calls"
  cat > "$stub" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_LOG"
printf '%s\n' "$STUB_BODY"
exit "${STUB_RC:-0}"
STUB
  chmod +x "$stub"
  export STUB_LOG="$stublog"
  A2A_CURL="$stub"; A2A_URL="http://stub.invalid/a2a/v1"
  OC_DEPLOY_RECEIPT_SESSION="11111111-2222-3333-4444-555555555555"

  # 23a. POSITIVE CONTROL — a delivered outcome still passes, and the request
  #      is a session/notify carrying the resolved uuid. Without this arm every
  #      "error fails" assertion below would pass on a leg that never sends.
  : > "$stublog"
  export STUB_RC=0 STUB_BODY='{"jsonrpc":"2.0","id":1,"result":{"outcome":"delivered"}}'
  if a2a_notify "selftest #124 control"; then rc=0; else rc=$?; fi
  check_rc "a2a124-delivered-rc" "$rc" 0
  if [ "${A2A_OUTCOME:-}" = "delivered" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a124 delivered outcome not parsed (got '${A2A_OUTCOME:-}')"; fi
  check_has "a2a124-method" "$(cat "$stublog")" "session/notify"
  check_has "a2a124-uuid" "$(cat "$stublog")" "11111111-2222-3333-4444-555555555555"
  case "$(cat "$stublog")" in
    *"message/send"*) fail=$((fail+1)); echo "SELFTEST FAIL: a2a124 leg still posts message/send (it MINTS a task)" ;;
    *) pass=$((pass+1)) ;;
  esac

  # 23b. THE INCIDENT — HTTP 200 carrying a JSON-RPC error. curl rc is 0, so
  #      only body parsing can catch it. This is the exact shape the gateway
  #      answered while the journal recorded `true`.
  : > "$stublog"
  export STUB_RC=0
  export STUB_BODY='{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"Invalid params: unknown variant `ROLE_USER`, expected `user` or `agent`"}}'
  if a2a_notify "selftest #124 incident"; then rc=0; else rc=$?; fi
  check_rc "a2a124-jsonrpc-error-rc" "$rc" 1
  check_has "a2a124-jsonrpc-error-why" "${A2A_WHY:-}" "jsonrpc error"
  check_has "a2a124-jsonrpc-error-code" "${A2A_WHY:-}" "-32602"

  # 23c. A 200 with no result.outcome is not a delivery either (silent success).
  export STUB_BODY='{"jsonrpc":"2.0","id":1,"result":{}}'
  if a2a_notify "selftest #124 no outcome"; then rc=0; else rc=$?; fi
  check_rc "a2a124-no-outcome-rc" "$rc" 1
  check_has "a2a124-no-outcome-why" "${A2A_WHY:-}" "no result.outcome"

  # 23d. No addressee -> refuse BEFORE any transport call. OC_RECEIPT_DB points
  #      at a path that cannot exist so the real daemon DB is never read.
  : > "$stublog"
  unset OC_DEPLOY_RECEIPT_SESSION
  OC_RECEIPT_DB="$T/no-such.db" RECEIPT_TOPIC=99999
  if a2a_notify "selftest #124 no addressee"; then rc=0; else rc=$?; fi
  check_rc "a2a124-no-addressee-rc" "$rc" 1
  check_has "a2a124-no-addressee-why" "${A2A_WHY:-}" "no addressee"
  if [ ! -s "$stublog" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a124 called the transport with no addressee resolved"; fi

  # 23e. no_route is PERMANENT — the retry must not burn its budget on it.
  : > "$stublog"
  OC_DEPLOY_RECEIPT_SESSION="11111111-2222-3333-4444-555555555555"
  export STUB_BODY='{"jsonrpc":"2.0","id":1,"result":{"outcome":"no_route"}}'
  OC_A2A_TRIES=3 OC_A2A_RETRY_SLEEP=0
  if a2a_notify_retry "selftest #124 no_route"; then rc=0; else rc=$?; fi
  check_rc "a2a124-no-route-rc" "$rc" 1
  if [ "$(wc -l < "$stublog")" -eq 1 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a124 retried a permanent no_route ($(wc -l < "$stublog") calls, want 1)"; fi

  # 23f. A transport failure IS retried (the post-swap gateway gap this loop
  #      exists for).
  : > "$stublog"
  export STUB_RC=7 STUB_BODY="curl: (7) Failed to connect"
  OC_A2A_TRIES=2 OC_A2A_RETRY_SLEEP=0
  if a2a_notify_retry "selftest #124 transport"; then rc=0; else rc=$?; fi
  check_rc "a2a124-transport-rc" "$rc" 1
  if [ "$(wc -l < "$stublog")" -eq 2 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a124 transport failure not retried ($(wc -l < "$stublog") calls, want 2)"; fi
  check_has "a2a124-transport-why" "${A2A_WHY:-}" "transport rc=7"

  # 23g. #315 — WAIT FOR THE SOCKET; do not guess a duration. Measured
  #      boot-to-bind 140s (2026-12-03 swap-5c1d0f6c) against the 60s retry
  #      budget, so 16 of 16 receipts since 2026-12-01 gave up BEFORE the port
  #      existed. The probe keys on readiness. Four arms, and the set matters:
  #      (i) ready-at-once must cost exactly ONE probe and no sleep — otherwise
  #      every healthy swap pays the probe; (ii) not-ready-then-ready must still
  #      DELIVER — this is the incident, and pre-fix the POST hit a dead port and
  #      died; (iii) wait=0 skips the probe entirely, so hermetic callers and the
  #      arms above are untouched; (iv) never-ready is BOUNDED by wall clock and
  #      gives up — a probe that can hang the swap's tail is a worse bug than the
  #      one it fixes. The stub dispatches on `-w`: the probe passes it, the POST
  #      does not, so one stub serves both roles without conflating them.
  local pstub="$T/stub-a2a-probe"
  cat > "$pstub" <<'PROBE'
#!/usr/bin/env bash
# One stub, two roles, and the state is SHARED on purpose: the POST must fail
# exactly while the socket is unbound, or the arms cannot distinguish "waited
# for the port" from "POSTed into the void and got lucky". PROBE_FAILS is how
# many probes see a closed port; once the probe count exceeds it, the socket is
# bound and POSTs are answered. That is the real-world coupling the defect is
# about: 127.0.0.1:18791 refuses until the daemon binds it.
if printf '%s' "$*" | grep -q -- '-w'; then
  n=0; [ -f "$PROBE_LOG" ] && n=$(wc -l < "$PROBE_LOG")
  printf '%s\n' "$*" >> "$PROBE_LOG"
  if [ "$n" -lt "${PROBE_FAILS:-0}" ]; then printf '%s' "000"; exit 7; fi
  printf '%s' "${PROBE_CODE:-404}"; exit 0
fi
n=0; [ -f "$PROBE_LOG" ] && n=$(wc -l < "$PROBE_LOG")
printf '%s\n' "$*" >> "$STUB_LOG"
if [ "$n" -lt "${PROBE_FAILS:-0}" ]; then
  printf '%s\n' "curl: (7) Failed to connect to 127.0.0.1 port 18791: Couldn't connect to server"
  exit 7
fi
printf '%s\n' "$STUB_BODY"
exit "${STUB_RC:-0}"
PROBE
  chmod +x "$pstub"
  export PROBE_LOG="$T/stub-a2a-probe.calls"
  A2A_CURL="$pstub"
  OC_DEPLOY_RECEIPT_SESSION="11111111-2222-3333-4444-555555555555"
  export STUB_LOG="$stublog" STUB_RC=0
  export STUB_BODY='{"jsonrpc":"2.0","id":1,"result":{"outcome":"delivered"}}'

  # 23g-i. Ready on the first probe: one probe, no sleep, one delivery.
  : > "$PROBE_LOG"; : > "$stublog"
  export PROBE_FAILS=0 PROBE_CODE=404
  OC_A2A_BOOT_WAIT=180 OC_A2A_BOOT_POLL=0 OC_A2A_TRIES=2 OC_A2A_RETRY_SLEEP=0
  if a2a_notify_retry "selftest #315 ready"; then rc=0; else rc=$?; fi
  check_rc "a2a315-ready-rc" "$rc" 0
  if [ "$(wc -l < "$PROBE_LOG")" -eq 1 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a315 a ready gateway cost $(wc -l < "$PROBE_LOG") probes (want 1)"; fi

  # 23g-ii. THE INCIDENT: the port is not bound yet, then binds. Pre-fix the
  #         receipt POSTed immediately into a closed socket and died; now it
  #         waits for the socket and DELIVERS. The stub couples the two: while
  #         unbound, POSTs fail with curl rc 7 exactly as the gateway does.
  : > "$PROBE_LOG"; : > "$stublog"
  export PROBE_FAILS=2 PROBE_CODE=404
  if a2a_notify_retry "selftest #315 boot"; then rc=0; else rc=$?; fi
  check_rc "a2a315-boot-wait-rc" "$rc" 0
  if [ "$(wc -l < "$PROBE_LOG")" -eq 3 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a315 boot wait probed $(wc -l < "$PROBE_LOG") times (want 3 = 2 refused + 1 ready)"; fi
  check_has "a2a315-boot-wait-delivered" "$(cat "$stublog")" "session/notify"
  # THE DISCRIMINATOR: a socket that was waited for costs exactly ONE POST.
  # The stub's POST fails while the port is unbound (curl rc 7, the real
  # incident), so with the probe neutered attempt #1 dies and the retry budget
  # carries it to a second POST — the old code looked adequate and still lost
  # the owner's announcement whenever the boot outlasted the budget.
  # NOTE: assert on the POST COUNT, not on the stub's output. The stub logs its
  # argv to STUB_LOG and prints the curl error to stdout (which a2a_notify
  # captures into $body), so grepping STUB_LOG for "Failed to connect" is a
  # guaranteed zero that would pass on any code at all.
  if [ "$(wc -l < "$stublog")" -eq 1 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a315 POSTed $(wc -l < "$stublog") times (want 1 — a waited-for socket must not be POSTed into)"; fi

  # 23g-iii. wait=0 disables the probe — the hermetic escape hatch the other
  #          arms depend on. Zero probes, and the POST still happens.
  : > "$PROBE_LOG"; : > "$stublog"
  export PROBE_FAILS=0
  OC_A2A_BOOT_WAIT=0
  if a2a_notify_retry "selftest #315 off"; then rc=0; else rc=$?; fi
  check_rc "a2a315-off-rc" "$rc" 0
  if [ ! -s "$PROBE_LOG" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a315 probed with OC_A2A_BOOT_WAIT=0 ($(wc -l < "$PROBE_LOG") probes)"; fi

  # 23g-iv. Never ready AND the POST fails: BOUNDED. The swap's tail may not
  #         hang on a probe. The probe is an optimisation, never a gate — it
  #         cannot make the receipt succeed or fail on its own — so this arm
  #         fails the POST too and asserts the whole call gives up inside its
  #         wall-clock budget rather than hanging.
  : > "$PROBE_LOG"; : > "$stublog"
  export PROBE_FAILS=999999 STUB_RC=7 STUB_BODY="curl: (7) Failed to connect"
  local t0=$SECONDS
  OC_A2A_BOOT_WAIT=1 OC_A2A_BOOT_POLL=1 OC_A2A_TRIES=2 OC_A2A_RETRY_SLEEP=0
  if a2a_notify_retry "selftest #315 bounded"; then rc=0; else rc=$?; fi
  check_rc "a2a315-bounded-rc" "$rc" 1
  if [ $(( SECONDS - t0 )) -le 6 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a315 never-ready probe ran $(( SECONDS - t0 ))s past a 1s budget"; fi
  # And the probe must not swallow the retry: the POST is still attempted the
  # full OC_A2A_TRIES times once the probe gives up.
  if [ "$(wc -l < "$stublog")" -eq 2 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "SELFTEST FAIL: a2a315 bounded arm POSTed $(wc -l < "$stublog") times (want 2 retries after the probe)"; fi
  export STUB_RC=0 STUB_BODY='{"jsonrpc":"2.0","id":1,"result":{"outcome":"delivered"}}'

  A2A_URL="$A2A_URL_SAVE"; A2A_CURL="$A2A_CURL_SAVE"
  if [ -n "$SESS_SAVE" ]; then OC_DEPLOY_RECEIPT_SESSION="$SESS_SAVE"; else unset OC_DEPLOY_RECEIPT_SESSION; fi
  # Restore the suite-wide hermetic default rather than unsetting it: an unset
  # OC_A2A_BOOT_WAIT falls back to 180s, and every later arm would then sleep.
  OC_A2A_BOOT_WAIT=0; export OC_A2A_BOOT_WAIT
  unset OC_RECEIPT_DB STUB_LOG STUB_BODY STUB_RC PROBE_LOG PROBE_FAILS PROBE_CODE OC_A2A_BOOT_POLL

  # --- #142: post_verify has NO coverage, and the harness could not give it any.
  # The `return 0` at oc-swap:503 fires BEFORE `set -uo pipefail`, so every arm
  # above this one runs with nounset OFF. These arms re-enable `set -u` locally
  # and are the only place in this suite where an unset-variable read in a
  # sourced deploy function can actually abort. post_verify was never called by
  # ANY arm before this block (grep 'post_verify' over this file was empty),
  # which is how a fabricated "PV_MAT" defect survived three weeks of green runs.
  local _ns_was _ns_ctl _pv_sha _pv_abort
  case $- in *u*) _ns_was=1 ;; *) _ns_was=0 ;; esac
  set -u
  # CONTROL FIRST: prove nounset is live in this block. Without this, an arm
  # that "passes under set -u" passes identically when set -u silently failed.
  if ( unset _ns_probe142; : "$_ns_probe142" ) 2>/dev/null; then _ns_ctl=0; else _ns_ctl=1; fi
  check_rc "142-nounset-is-live-in-this-block" "$_ns_ctl" 1
  # Fixture: a real file to hash, a marker holding that hash, an `active` stub,
  # and a meta path that must stay absent (expect_meta=0).
  printf 'binary-payload\n' > "$T/pv-target"
  _pv_sha="$(sha256sum "$T/pv-target" | cut -d' ' -f1)"
  printf '%s' "$_pv_sha" > "$T/pv-marker"
  printf '#!/usr/bin/env bash\necho active\n' > "$T/pv-active"; chmod +x "$T/pv-active"
  # (a) MATCH: every precondition satisfied -> PV_MATCH=1, and it survives nounset.
  ACTIVE_CMD="$T/pv-active" SWAP_TARGET="$T/pv-target" DEPLOYED="$T/pv-marker" \
  DEPLOYED_META="$T/pv-meta-absent" SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
  post_verify "$_pv_sha" "$_pv_sha" 0
  check_rc "142-post_verify-match-nounset" "$PV_MATCH" 1
  check_has "142-post_verify-detail-nounset" "$PV_DETAIL" '"match":true'
  # (b) NO MATCH: marker differs -> PV_MATCH=0, still no unset read.
  ACTIVE_CMD="$T/pv-active" SWAP_TARGET="$T/pv-target" DEPLOYED="$T/pv-marker" \
  DEPLOYED_META="$T/pv-meta-absent" SKIP_PROC=1 OC_SWAP_SETTLE=0 OC_SWAP_TRIES=1 \
  post_verify "$_pv_sha" "0000000000000000000000000000000000000000000000000000000000000000" 0
  check_rc "142-post_verify-nomatch-nounset" "$PV_MATCH" 0
  # (c) The MEASURED contract, not an assumed one. ACTIVE_CMD is read inside a
  # command substitution (oc-swap:173); under nounset that aborts only the
  # SUBSHELL, so post_verify continues, ACTIVE stays empty and PV_MATCH stays 0.
  # That is fail-closed: an unset dependency can never yield a false PASS. The
  # first version of this arm asserted an ABORT and went red on green code —
  # assert the behaviour that exists, and that the bare read is disclosed.
  # SETTLE=0 TRIES=2: this arm asserts ONE disclosed subshell abort and a
  # fail-closed PV_MATCH=0 — the 30-try cadence is not what it measures (#166).
  { unset ACTIVE_CMD; OC_SWAP_SETTLE=0 OC_SWAP_TRIES=2 post_verify "$_pv_sha" "$_pv_sha" 0; } 2>"$T/pv-unset.err" >/dev/null
  check_rc "142-post_verify-unset-dep-no-false-pass" "$PV_MATCH" 0
  check_has "142-post_verify-unset-dep-disclosed" "$(cat "$T/pv-unset.err")" "unbound variable"
  [ "$_ns_was" = 1 ] || set +u

  # ---------------------------------------------------------------------
  # (156) the swap-result write is DELEGATED to tools/state/oc-ledger
  # ---------------------------------------------------------------------
  # The pre-#156 body jq-appended to $LEDGER (the legacy view name) under a
  # deploy-lib-held flock. In JSONL mode that name is neither the record
  # (events.jsonl) nor the view (workers.json): a row could land on a file
  # the ledger no longer tracks, with an ordinal derived from a stale view.
  # Arms run ledger_stamp in a CHILD that sources the lib with its own
  # OC_DEPLOY_STATE_DIR — never in this shell, whose $LEDGER still resolves
  # the ambient (production) path.
  local _u156="$T/u156-child.sh"
  cat > "$_u156" <<'U156EOF'
set -u
export OC_TOOLS_NOLOG=1
. "$OC_TOOLS_DIR/lib/oc-deploy-lib.sh"
case "$1" in
  stamp) ledger_stamp "$2" "$3" "$4" ;;
  stage) stage ;;
esac
U156EOF
  # 156a — JSONL mode: the row lands on the RECORD, ordinal from the record,
  #        and the stage read off the view SURVIVES the stamp.
  local SD156="$T/state156"; mkdir -p "$SD156/tools" "$SD156/backups"
  printf '{"n":7,"t":"2026-11-01T00:00:00Z","by":"seed","what":"seed row","kind":"note"}\n' > "$SD156/events.jsonl"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SD156/workers.json"
  out="$(OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SD156" bash "$_u156" stamp toolsmith-156 "swap-result probe row" swap-result 2>&1)"; rc=$?
  check_rc "156a-stamp-rc" "$rc" 0
  jq -e 'select(.kind=="swap-result" and .n==8)' "$SD156/events.jsonl" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156a row not on the RECORD (events.jsonl) at n=8"; }
  check_has "156a-stage-survives" "$(OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SD156" bash "$_u156" stage 2>/dev/null)" "S2"
  # 156b — ordinal from the RECORD, never from a stale view: record carries
  #        n=1..3, the legacy-name file (what the old body read) lies at n=99.
  local SDB="$T/state156b"; mkdir -p "$SDB/tools" "$SDB/backups"
  printf '{"n":1,"t":"t","by":"s","what":"a","kind":"note"}\n{"n":2,"t":"t","by":"s","what":"b","kind":"note"}\n{"n":3,"t":"t","by":"s","what":"c","kind":"note"}\n' > "$SDB/events.jsonl"
  printf '{"meta":{},"events":[{"n":97,"t":"t","by":"s","what":"x","kind":"note"},{"n":98,"t":"t","by":"s","what":"y","kind":"note"},{"n":99,"t":"t","by":"s","what":"z","kind":"note"}]}' > "$SDB/workers-ledger.json"
  OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SDB" bash "$_u156" stamp toolsmith-156 "swap-result ordinal probe" swap-result >/dev/null 2>&1
  jq -e 'select(.n==4 and .kind=="swap-result")' "$SDB/events.jsonl" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156b ordinal not derived from the RECORD (expected n=4)"; }
  # 156c — stage reads the JSONL VIEW: workers.json says S2, the legacy-name
  #        file (what the pre-#156 reader consulted) says S0.
  local SDC="$T/state156c"; mkdir -p "$SDC/tools" "$SDC/backups"
  printf '{"n":1,"t":"t","by":"s","what":"a","kind":"note"}\n' > "$SDC/events.jsonl"
  printf '{"meta":{"oc_deploy_stage":"S0"},"events":[]}' > "$SDC/workers-ledger.json"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}' > "$SDC/workers.json"
  check_has "156c-stage-reads-jsonl-view" "$(OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SDC" bash "$_u156" stage 2>/dev/null)" "S2"
  # 156d — LEGACY mode unchanged: record==view==workers-ledger.json, no
  #        events.jsonl is created, the row still lands (positive control for
  #        the delegation serving the mode it must not break).
  local SDD="$T/state156d"; mkdir -p "$SDD/tools" "$SDD/backups"
  printf '{"meta":{"oc_deploy_stage":"S1"},"events":[]}' > "$SDD/workers-ledger.json"
  OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SDD" bash "$_u156" stamp toolsmith-156 "swap-result legacy probe" swap-result >/dev/null 2>&1
  jq -e '[.events[] | select(.kind=="swap-result")] | length == 1' "$SDD/workers-ledger.json" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156d legacy-mode row missing from workers-ledger.json"; }
  [ ! -f "$SDD/events.jsonl" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156d created events.jsonl in legacy mode"; }
  # 156e — the enum guard and the empty-what guard hold on THIS side; the
  #        empty-actor branch stamps an EXPLICIT unattributed row (rc 0), not
  #        a silent by:"" — positive control is 156a itself.
  OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SD156" bash "$_u156" stamp toolsmith-156 "x probe" note >/dev/null 2>&1
  check_rc "156e-foreign-kind-rc2" "$?" 2
  OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SD156" bash "$_u156" stamp toolsmith-156 "" swap-result >/dev/null 2>&1
  check_rc "156e-empty-what-rc2" "$?" 2
  OC_TOOLS_DIR="$OC_TOOLS_DIR" OC_DEPLOY_STATE_DIR="$SD156" bash "$_u156" stamp "" "swap-result empty-actor probe" swap-result >/dev/null 2>&1
  check_rc "156e-empty-actor-rc0" "$?" 0
  grep -q '(unattributed)' "$SD156/events.jsonl" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156e empty actor did not stamp an explicit unattributed row"; }
  # 156f — the row is visible to the LEDGER's own reader (the acceptance
  #        shape: `oc-ledger events` sees what deploy stamped).
  local EV156; EV156="$(OC_LEDGER="$SD156/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" events --json 2>/dev/null \
    | jq '[.[] | select(.kind=="swap-result")] | length' 2>/dev/null)"
  [ "${EV156:-0}" -ge 1 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156f oc-ledger events does not see the deploy-stamped row"; }

  # 156g — the FULL SEQUENCE on a state dir that HAS the record and NO legacy
  #        blob (plan task-2 Done-when). Every pre-existing fixture in this file
  #        writes a workers-ledger.json blob, so none of them could exercise the
  #        shape a cut-over state dir actually has: events.jsonl + workers.json
  #        with the legacy name ABSENT until a write regenerates it as a view.
  #        The sequence proves the three surfaces agree about which file the
  #        ledger IS — a live reader's projection, recover-receipt's existence
  #        read, and a later stamp — because each one used to raw-read $LEDGER
  #        and would answer "missing"/"no row" against the absent legacy name.
  #        The reader here was `oc-ledger mode` until #358 removed that verb
  #        with the retired MODE register; `events` is the substitute, and it
  #        exercises the SAME `ledger_load` seam (the one reader both verbs
  #        share), so the #156 coverage is not lost with the verb.
  #        It also pins that the swap-result row SURVIVES the later stamp: a row
  #        written to the view is erased by the next view rebuild, which is the
  #        original #156 defect seen from the reader side.
  local SDG="$T/state156g" GEV GOUT GRC
  mkdir -p "$SDG/tools" "$SDG/backups"
  printf '{"n":1,"t":"2026-11-01T00:00:00Z","by":"seed","kind":"note","what":"seed row"}\n' > "$SDG/events.jsonl"
  printf '{"meta":{"oc_deploy_stage":"S2"},"workers":[]}\n' > "$SDG/workers.json"
  [ ! -f "$SDG/workers-ledger.json" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 156g fixture is not record-only (legacy blob present)"; }
  # (1) a live reader: a record-only dir is READABLE (rc 0, the seed row comes
  #     back), never "ledger unreadable" (rc 3). Pre-fix the raw-jq readers died
  #     rc 3 "projection failed on .../workers-ledger.json" — the file that is
  #     ABSENT here. `events` routes through `ledger_load` (#156), the same ONE
  #     reader `mode` used, so this leg still pins the seam the issue was about.
  GOUT="$(OC_LEDGER="$SDG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" events --n 5 --all 2>&1)"; GRC=$?
  check_rc "156g-record-only-events-rc0-not-rc3" "$GRC" 0
  check_has "156g-record-only-reads-the-seed" "$GOUT" "seed row"
  case "$GOUT" in *"projection failed"*|*"ledger missing"*) fail=$((fail+1)); echo "SELFTEST FAIL: 156g the reader still resolves the absent legacy view" ;; *) pass=$((pass+1)) ;; esac
  # (2) a WRITE lands on the RECORD and is read back through the same seam.
  #     Uses `stamp --factory` (the writer real lanes use) rather than `fixture`:
  #     the fixture verb forces --n/--t, and this leg needs only that a row
  #     carrying the factory field lands on the RECORD and reads back.
  OC_LEDGER="$SDG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" stamp \
    --factory opencrabs-dev note "156g record probe" >/dev/null 2>&1
  GOUT="$(OC_LEDGER="$SDG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" events --n 5 --all 2>&1)"; GRC=$?
  check_rc "156g-stamp-on-record-read-back" "$GRC" 0
  check_has "156g-stamp-on-record-visible" "$GOUT" "156g record probe"
  # (3) recover-receipt into that dir. The truncated journal is the one the
  #     cgroup negative control produced ($NEG_JF, stops at marker-write with
  #     deployed_sha=$LNEW), so the row is a REAL reconstruction.
  printf '%s\n' "$LNEW" > "$SDG/deployed.sha"
  GOUT="$(OC_DEPLOY_STATE_DIR="$SDG" "$RR_BIN" recover-receipt --journal "$NEG_JF" 2>&1)"; GRC=$?
  check_rc "156g-recover-rc" "$GRC" 0
  check_has "156g-recover-verdict" "$GOUT" "row stamped"
  jq -e --arg s "sha=$LNEW" 'select(.kind=="swap-result" and (.what|contains($s)))' "$SDG/events.jsonl" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156g swap-result row is not on the RECORD (events.jsonl)"; }
  # (4) idempotence is read off the RECORD too: a re-run must be a no-op, and
  #     pre-fix the raw-jq read against the absent legacy view answered 0 rows,
  #     so the second run stamped a DUPLICATE.
  GOUT="$(OC_DEPLOY_STATE_DIR="$SDG" "$RR_BIN" recover-receipt --journal "$NEG_JF" 2>&1)"; GRC=$?
  check_rc "156g-recover-idempotent-rc" "$GRC" 0
  check_has "156g-recover-idempotent-msg" "$GOUT" "idempotent no-op"
  [ "$(jq -s '[.[]|select(.kind=="swap-result")]|length' "$SDG/events.jsonl" 2>/dev/null)" = 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 156g recover-receipt double-stamped on the record"; }
  # (5) a LATER unrelated stamp still exits 0 and does not disturb the row.
  GOUT="$(OC_LEDGER="$SDG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" stamp note "156g later note" --by hq 2>&1)"; GRC=$?
  check_rc "156g-later-stamp-rc" "$GRC" 0
  GEV="$(OC_LEDGER="$SDG/workers-ledger.json" "$OC_TOOLS_DIR/state/oc-ledger" events --kind swap-result --json 2>/dev/null)"; GRC=$?
  check_rc "156g-events-after-stamp-rc" "$GRC" 0
  [ "$(printf '%s' "$GEV" | jq 'length' 2>/dev/null)" = 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 156g the swap-result row did not survive the later stamp"; }
  jq -e --arg s "sha=$LNEW" 'select(.kind=="swap-result" and (.what|contains($s)))' "$SDG/events.jsonl" >/dev/null 2>&1 \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "SELFTEST FAIL: 156g swap-result row vanished from the RECORD after the later stamp"; }

  # 156h — NO DEPLOY PATH APPENDS TO THE RETIRED BLOB DIRECTLY (#152 acceptance,
  #        second half). 156g proves the row LANDS on the record; this proves the
  #        blob is not a SECOND write target. The invariant is a SUBSET relation:
  #        every swap-result row in the legacy blob must also exist on the record.
  #        A direct append puts a row in the blob the record never saw, and the
  #        next view rebuild erases it — the #152 defect, stated as a measurement.
  local SDH="$T/state156h" HBLB HREC _orph=0 _row
  mkdir -p "$SDH/tools" "$SDH/backups"
  printf '{"n":1,"t":"2026-11-01T00:00:00Z","by":"seed","kind":"note","what":"seed row"}\n' > "$SDH/events.jsonl"
  printf '{"meta":{"oc_deploy_stage":"S2"},"events":[]}\n' > "$SDH/workers-ledger.json"
  printf '%s\n' "$LNEW" > "$SDH/deployed.sha"
  GOUT="$(OC_DEPLOY_STATE_DIR="$SDH" "$RR_BIN" recover-receipt --journal "$NEG_JF" 2>&1)"; GRC=$?
  check_rc "156h-recover-rc" "$GRC" 0
  # POSITIVE CONTROL: the row must exist SOMEWHERE. Without it the subset test
  # below passes vacuously on a path that wrote nothing anywhere at all.
  HREC="$(jq -s '[.[]|select(.kind=="swap-result")]|length' "$SDH/events.jsonl" 2>/dev/null)"
  [ "${HREC:-0}" -ge 1 ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "SELFTEST FAIL: 156h positive control — no swap-result row reached the RECORD"; }
  # THE INVARIANT: count swap-result rows in the blob that the record does not
  # carry. Any non-zero answer is a direct append to the retired artifact.
  HBLB="$(jq -r '[.events[]? | select(.kind=="swap-result") | .t + "|" + (.what // "")] | .[]' "$SDH/workers-ledger.json" 2>/dev/null)"
  if [ -n "$HBLB" ]; then
    while IFS= read -r _row; do
      [ -n "$_row" ] || continue
      jq -s -e --arg r "$_row" '[.[]|select(.kind=="swap-result")|.t + "|" + (.what // "")] | index($r)' "$SDH/events.jsonl" >/dev/null 2>&1 \
        || _orph=$((_orph+1))
    done <<< "$HBLB"
    [ "$_orph" = 0 ] && pass=$((pass+1)) \
      || { fail=$((fail+1)); echo "SELFTEST FAIL: 156h $_orph swap-result row(s) in the legacy blob that the RECORD never saw (direct append)"; }
  else
    pass=$((pass+1))
  fi

  # ---------------------------------------------------------------------
  # 23a. (#223 review) THE RECEIPT BLOCK MUST NOT ENABLE ERREXIT. oc-swap's head
  #     sets only `set -uo pipefail`; a `set +e … set -e` pair inside
  #     swap_execute ENABLES errexit and never restores it, so the receipt,
  #     fan-out, ledger stamp and cleanup would all run under errexit — the
  #     opposite of the block's own documented guarantee ("nothing here may
  #     suppress the receipt"). The trigger is real and latent:
  #     `[ -n "$_attr_err" ] && rm -f "$_attr_err"` returns 1 when the var is
  #     EMPTY, which under errexit kills the script BEFORE the receipt fires.
  #     Measured by reinstating the pair: 589/0 -> 587/2, the two arms below.
  #     The BEHAVIOURAL legs did NOT redden, and that is the honest result: the
  #     `[ -n ] && rm` returns 1 only when mktemp FAILED, so no happy-path fixture
  #     reaches it. Hence a STATIC leg — it reads the source, so it cannot pass
  #     merely because no fixture exercises the failing branch.
  # ---------------------------------------------------------------------
  _swap_src="$TOOLS_DIR/ship/oc-swap"
  _err_toggles="$(grep -cE '^[[:space:]]*set -e([[:space:]]|$)' "$_swap_src" 2>/dev/null || true)"
  if [ "${_err_toggles:-1}" = 0 ]; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: 23a oc-swap enables errexit mid-script ($_err_toggles 'set -e' line(s)) — it must capture rc inline instead"
  fi
  # and the guarantee itself: the rc capture must survive a NON-ZERO attrib.
  if grep -qE '\|\| _attr_rc=\$\?' "$_swap_src" 2>/dev/null; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "SELFTEST FAIL: 23a oc-swap does not capture the attrib rc inline — a failing attribution would abort under errexit"
  fi

  # ---------------------------------------------------------------------
  # 24. factory #359 — the chain's NON-SIGNAL terminal arm re-measures before
  #     it stamps. The trap used to write `FAIL ... FAILED` on ONE fact ("rc is
  #     non-zero"), so CHAIN-90d08db1 recorded FAIL rc=6 at 18:24:45Z for a sha
  #     that DEPLOYED at 18:28:43Z. The arm now runs a ladder — marker carries
  #     the sha / a swap for it is still in flight / neither — exactly as the
  #     SIGNAL arm beside it already did.
  #
  #     These legs drive the REAL `_chain_exit_handler` text and the REAL
  #     `leg5_swap_inflight`, both extracted from the owning tool, with the two
  #     writers stubbed to RECORD their argv; the in-flight answer comes through
  #     the tool's own hermetic shim OC_SWAP_INFLIGHT_LISTER. A re-implemented
  #     stub here would test the stub. The suite's own check_* helpers are used
  #     so the pass/fail accounting stays this file's.
  # ---------------------------------------------------------------------
  _SHIP_SRC="$TOOLS_DIR/ship/oc-ship"
  sed -n '/^_chain_exit_handler()/,/^}/p' "$_SHIP_SRC" > "$T/d359-ceh.sh"
  sed -n '/^leg5_swap_inflight()/,/^}/p' "$_SHIP_SRC" > "$T/d359-l5.sh"
  if [ ! -s "$T/d359-ceh.sh" ] || [ ! -s "$T/d359-l5.sh" ]; then
    fail=$((fail+1)); echo "SELFTEST FAIL: 359-extract — _chain_exit_handler and/or leg5_swap_inflight not found in $(_SHIP_SRC)"
  else
    cat > "$T/d359-probe.sh" <<'D359PROBE'
#!/usr/bin/env bash
# $1=handler $2=lister $3=SWAP_DISPATCHED $4=rc $5=state dir $6=sha $7=lister path
set -u
. "$1"; . "$2"
journal()        { printf 'JOURNAL|%s|%s\n' "${2:-}" "$1"; }
manifest_stamp() { printf 'MANIFEST|%s|%s|%s|%s\n' "$1" "$2" "${4:-}" "${5:-}"
                   printf 'WHAT|%s\n' "${3:-}"; }
release_ship_lock() { :; }; journal_summary() { :; }
_chain_rearm_supervise() { :; }; _chain_wake_arming_lane() { :; }
chain_refusal_class() { printf ''; }; chain_cancel_class() { printf ''; }
oc_log_finish() { :; }; oc_log_extra() { :; }
CHAIN="CHAIN-359-deploy-probe"; JOURNAL_FAILS=0; CHAIN_DIE_MSG=""
CHAIN_SIGNALLED=0; CHAIN_SIGNAL_NAME=""; CHAIN_TERMINAL=0
SWAP_DISPATCHED="$3"; SWAPPED=0
SHA="$6"; BRANCH="feat"; STATE_DIR="$5"
OC_SWAP_INFLIGHT_LISTER="$7"
( exit "$4" )
_chain_exit_handler
printf 'TERMINAL|%s\n' "${CHAIN_TERMINAL:-0}"
D359PROBE
    _d359sha="0123456789abcdef0123456789abcdef01234567"
    _d359other="fedcba9876543210fedcba9876543210fedcba98"
    _d359s8="$(printf '%s' "$_d359sha" | cut -c1-8)"
    _d359() { # <arm> <dispatched> <rc> <marker sha|""> <lister body|"">
      local arm="$1" sd="$T/d359-$1" L=""
      rm -rf "$sd"; mkdir -p "$sd"
      [ -n "${4:-}" ] && printf '%s\n' "$4" > "$sd/deployed.sha"
      if [ -n "${5:-}" ]; then
        printf '%s\n' "$5" > "$T/d359-lister-$arm"; chmod +x "$T/d359-lister-$arm"
        L="$T/d359-lister-$arm"
      fi
      bash "$T/d359-probe.sh" "$T/d359-ceh.sh" "$T/d359-l5.sh" "$2" "$3" "$sd" \
        "$_d359sha" "$L" > "$T/d359-$arm.out" 2>&1
    }
    _d359mst() { sed -n 's/^MANIFEST|\([A-Z_]*\)|.*/\1/p' "$T/d359-$1.out" | tr '\n' ' '; }
    _d359mwh() { sed -n 's/^WHAT|//p' "$T/d359-$1.out"; }
    _d359jwh() { sed -n 's/^JOURNAL|[A-Z_]*|//p' "$T/d359-$1.out"; }

    # (a) deployed.sha == sha, non-zero exit -> DEPLOYED, row names the shape.
    _d359 a 1 6 "$_d359sha" ""
    check_has "359a-journal-names-the-shape" "$(_d359jwh a)" "SWAPPED-THEN-FAILED"
    check_has "359a-manifest-state-DEPLOYED" "$(_d359mst a)" "DEPLOYED"
    check_lacks "359a-not-FAILED" "$(_d359mst a)" "FAILED"
    # (b) marker does NOT carry the sha + a unit for it is live -> ABANDONED,
    #     and the prose NAMES the unit so a reader re-reads instead of re-running.
    _d359 b 1 6 "$_d359other" "echo oc-swap-${_d359s8}-abcdef.service"
    check_has "359b-manifest-state-ABANDONED" "$(_d359mst b)" "ABANDONED"
    check_has "359b-prose-names-the-unit" "$(_d359mwh b)" "oc-swap-${_d359s8}-abcdef.service"
    check_lacks "359b-not-FAILED" "$(_d359mst b)" "FAILED"
    # (c) marker does NOT carry the sha + nothing in flight -> the OLD behaviour
    #     must survive: FAILED, and no DEPLOYED/ABANDONED manifest minted.
    _d359 c 1 6 "$_d359other" "exit 0"
    check_has "359c-journal-still-FAILED" "$(_d359jwh c)" "FAIL rc=6"
    check_lacks "359c-no-manifest-terminal" "$(_d359mst c)" "DEPLOYED"
    check_lacks "359c-no-ABANDONED" "$(_d359mst c)" "ABANDONED"
    # (d) lister rc 2 (unreadable) -> the row SAYS unreadable and does NOT claim
    #     "nothing in flight". Collapsing that is the false-absence class.
    _d359 d 1 6 "$_d359other" "exit 3"
    check_has "359d-says-unreadable" "$(_d359jwh d)" "UNREADABLE"
    check_lacks "359d-does-not-claim-absence" "$(_d359jwh d)" "in flight"
    # ...and (c) and (d) must be DISTINGUISHABLE rows: they differ only in the
    # lister's rc, so a collapse would make them byte-identical.
    if [ "$(_d359jwh c)" != "$(_d359jwh d)" ]; then
      pass=$((pass+1))
    else
      fail=$((fail+1)); echo "SELFTEST FAIL: 359d-unreadable-indistinguishable-from-absence — rc 2 produced the same row as an empty list"
    fi
    # (e) CONTROL: not dispatched + marker carries this sha -> NOT DEPLOYED.
    #     deployed.sha is a GLOBAL marker, so without the SWAP_DISPATCHED half a
    #     chain killed in pre-flight would claim an earlier chain's deploy.
    _d359 e 0 6 "$_d359sha" "exit 0"
    check_lacks "359e-not-dispatched-is-not-DEPLOYED" "$(_d359mst e)" "DEPLOYED"
  fi

  if [ "$skipn" -gt 0 ]; then
    echo "deploy selftest: $pass pass, $fail fail, $skipn skipped"
  else
    echo "deploy selftest: $pass pass, $fail fail"
  fi
  rm -rf "$T"
  [ "$fail" = 0 ]