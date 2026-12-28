#!/usr/bin/env bash
# Prints the "- RETRY-AFTER: YYYY-MM-DD | task | reason" lines that are due.
#
# usage: bash tooling/ci/retry_due.sh [log-file] [today YYYY-MM-DD]
set -Eeuo pipefail

log="${1:-docs/checkpoints/session-log.md}"
today="${2:-$(TZ=Asia/Riyadh date +%F)}"
[ -f "$log" ] || { echo "missing log: $log" >&2; exit 2; }

awk -v today="$today" '
  /^- RETRY-AFTER: [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] \|/ {
    if ($3 <= today) print
  }
' "$log"
