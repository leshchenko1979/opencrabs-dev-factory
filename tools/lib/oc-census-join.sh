#!/usr/bin/env bash
# oc-census-join — tools.log usage census, JOINED through the retired-name table.
#
# WHY THIS EXISTS (#242): `tools.log` is append-only, so a tool that was later
# renamed keeps every row it ever wrote under its OLD name. The naive census
#     jq -Rr 'fromjson? | .tool' tools.log | sort | uniq -c | sort -rn
# therefore reports retired names as if they were live tools. Measured on the
# live log 2026-11-29: 14,523 of 98,076 rows (14.81%) carried a retired name,
# with `oc-prchecks` at 5,891 against its live successor `oc-gate` at 369 — a
# 16x error in the direction that HIDES the tool actually running.
#
# The mapping is NOT duplicated here. It is read from the single source of
# truth, the "RETIRED & ALIASED tool names" table in tools/docs/RC-CONTRACT.md,
# so a rename is recorded in ONE place and this script follows.
#
# Output: one line per TOOL, `<count> <name>`, sorted descending by count.
#   - a RENAMED name is folded into its successor (`oc-prchecks` -> `oc-gate`)
#   - a name with NO single successor is bucketed as `<retired> <name>`, never
#     merged into a live tool (oc-deploy SPLIT into four; claiming one would lie)
#   - `questions` is NOT in the table and NOT folded: it is the log-key the
#     meta-factory's register writes (PROG = "questions"), while the copy this
#     factory vendored until 2026-12-30 pinned LOG_TOOL = "oc-questions" — so
#     the SAME register appears under two keys (RC-CONTRACT §LOG-KEY VIOLATION).
#     It is left under its own key so the split stays visible instead of being
#     silently attributed to `oc-questions`.
#
# Usage: bash tools/lib/oc-census-join.sh [path/to/tools.log]
#        (default: $OC_TOOLS_LOG, else the profile's tools.log)
# rc: 0 ok; 2 table not found; 3 log not found.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOC="$SCRIPT_DIR/../docs/RC-CONTRACT.md"
LOG="${1:-${OC_TOOLS_LOG:-${OC_DEV_STATE:-$HOME/.opencrabs/profiles/ops/opencrabs-dev}/tools.log}}"

[ -r "$DOC" ] || { echo "oc-census-join: table not found: $DOC" >&2; exit 2; }
[ -r "$LOG" ] || { echo "oc-census-join: log not found: $LOG" >&2; exit 3; }

# Pass 1 (the doc) builds the map from the table rows only. The rows are
# backtick-wrapped and start `| \`oc-`, which is what keeps this section
# invisible to the two battery scanners that key on a bare `| oc-` prefix
# (RC-CONTRACT explains why). A row's 6th field is the disposition; a `→`
# there means RENAMED, anything else means no single successor.
#
# Pass 2 reads tool names from STDIN, parsed by jq — NOT by a regex over the
# raw line. Two rows in the log are written `"tool": "note"` (space after the
# colon, a different writer) and a regex keyed on the compact form silently
# drops them; `fromjson?` also skips the 2 non-JSON prose lines by design, which
# is exactly the documented reading of this file.
jq -Rr 'fromjson? | .tool // empty' "$LOG" \
  | awk -F'|' '
      NR == FNR {
        if ($0 ~ /^\| `oc-/) {
          n = $2; d = $6
          gsub(/[` ]/, "", n)
          if (match(d, /→ *`[a-z0-9-]+`/)) {
            s = substr(d, RSTART, RLENGTH); gsub(/[`→ ]/, "", s)
            map[n] = s
          } else {
            map[n] = "<retired> " n
          }
        }
        next
      }
      {
        t = $0
        if (t == "") next
        if (t in map) t = map[t]
        c[t]++
      }
      END { for (t in c) printf "%7d %s\n", c[t], t }
    ' "$DOC" - | sort -rn
