#!/usr/bin/env bash
# Append one decision row to the figure-it-out audit trail.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="${LOG_PATH:-$ROOT/.audit/figure-it-out-code-verifier.tsv}"
phase="${1:?phase}"
decision="${2:?decision}"
why="${3:?why}"
evidence="${4:?evidence}"
result="${5:?result}"
ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
sanitize() { printf '%s' "$1" | tr '\t\n\r' '   '; }
if [[ ! -f "$LOG" ]]; then
  printf 'ts\tphase\tdecision\twhy\tevidence\tresult\n' >"$LOG"
fi
printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$ts" \
  "$(sanitize "$phase")" \
  "$(sanitize "$decision")" \
  "$(sanitize "$why")" \
  "$(sanitize "$evidence")" \
  "$(sanitize "$result")" >>"$LOG"
