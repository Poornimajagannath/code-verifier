#!/usr/bin/env bash
# Rerunnable verification for Code Verifier (handoff checklist).
# Exit 0 only when all predicates hold against a live API + local build.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API_BASE="${API_BASE:-http://127.0.0.1:8000}"
PASS=0
FAIL=0

log() { printf '%s\n' "$*"; }
ok() { PASS=$((PASS + 1)); log "PASS: $*"; }
bad() { FAIL=$((FAIL + 1)); log "FAIL: $*"; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    log "missing required command: $1"
    exit 2
  }
}

require_cmd curl
require_cmd python3

# --- health ---
if curl -sf "$API_BASE/health" | python3 -c 'import sys,json; assert json.load(sys.stdin).get("status")=="ok"'; then
  ok "GET /health"
else
  bad "GET /health (is uvicorn running on $API_BASE?)"
fi

verify_json() {
  local code="$1"
  local language="${2:-python}"
  curl -sf -X POST "$API_BASE/api/v1/verify" \
    -H 'Content-Type: application/json' \
    -H 'Origin: http://localhost:3000' \
    -d "$(python3 -c 'import json,sys; print(json.dumps({"code":sys.argv[1],"language":sys.argv[2]}))' "$code" "$language")"
}

check_contract_keys() {
  python3 - "$1" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
assert data.get("success") is True, data
assert isinstance(data.get("request_id"), str) and data["request_id"], data
result = data.get("result") or {}
required = [
    "status_code", "response_body", "schema_valid", "security_score",
    "latency_ms", "error_message", "pass_status", "report",
]
missing = [k for k in required if k not in result]
assert not missing, f"missing keys: {missing}"
assert result["pass_status"] in ("pass", "warn", "fail"), result
assert isinstance(result["security_score"], int), result
assert isinstance(result["latency_ms"], (int, float)), result
assert isinstance(result["report"], str) and result["report"], result
print("ok")
PY
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# --- safe python ---
verify_json 'print("hello")' python >"$TMP/safe.json"
if check_contract_keys "$TMP/safe.json" >/dev/null; then
  ok "contract keys present (safe)"
else
  bad "contract keys missing (safe)"
fi

python3 - "$TMP/safe.json" <<'PY' && ok 'safe code => pass / score>=60' || bad 'safe code => pass / score>=60'
import json,sys
d=json.load(open(sys.argv[1]))
r=d["result"]
assert r["pass_status"]=="pass", r
assert r["security_score"]>=60, r
assert "validated successfully" in r["report"].lower() or "no unsafe" in r["report"].lower(), r
PY

# --- unsafe eval ---
verify_json 'eval("1+1")' python >"$TMP/eval.json"
python3 - "$TMP/eval.json" <<'PY' && ok 'eval => fail / score<30' || bad 'eval => fail / score<30'
import json,sys
d=json.load(open(sys.argv[1]))
r=d["result"]
assert r["pass_status"]=="fail", r
assert r["security_score"]<30, r
assert r.get("issues"), r
PY

# --- double-quote open().read() ---
verify_json 'data = open("secrets.txt").read()' python >"$TMP/open.json"
python3 - "$TMP/open.json" <<'PY' && ok 'open("..").read() detected' || bad 'open("..").read() detected'
import json,sys
d=json.load(open(sys.argv[1]))
r=d["result"]
assert r["pass_status"] in ("warn","fail"), r
assert r["security_score"]<60, r
assert any("open" in i.lower() or "file" in i.lower() for i in (r.get("issues") or [])), r
PY

# --- CORS ---
CORS_HDR="$(curl -si -X OPTIONS "$API_BASE/api/v1/verify" \
  -H 'Origin: http://localhost:3000' \
  -H 'Access-Control-Request-Method: POST' \
  -H 'Access-Control-Request-Headers: content-type' | tr -d '\r')"
if printf '%s' "$CORS_HDR" | grep -qi 'access-control-allow-origin: http://localhost:3000'; then
  ok "CORS allows localhost:3000"
else
  bad "CORS missing for localhost:3000"
fi

# --- security unit tests ---
if [[ -x "$ROOT/backend/.venv/bin/python" ]]; then
  PYBIN="$ROOT/backend/.venv/bin/python"
else
  PYBIN="python3"
fi
if (cd "$ROOT/backend" && "$PYBIN" -m pytest -q tests >/dev/null 2>&1) || \
   (cd "$ROOT/backend" && "$PYBIN" -m pytest -q tests); then
  ok "pytest security/unit tests"
else
  # install pytest once if missing, then retry
  if "$PYBIN" -m pip install -q pytest >/dev/null 2>&1 && \
     (cd "$ROOT/backend" && "$PYBIN" -m pytest -q tests); then
    ok "pytest security/unit tests (after installing pytest)"
  else
    bad "pytest security/unit tests"
  fi
fi

# --- frontend build ---
if [[ "${SKIP_FRONTEND_BUILD:-0}" == "1" ]]; then
  log "SKIP: frontend build (SKIP_FRONTEND_BUILD=1)"
else
  if (cd "$ROOT/frontend" && npm run build >/tmp/cv-frontend-build.log 2>&1); then
    ok "frontend npm run build"
  else
    bad "frontend npm run build (see /tmp/cv-frontend-build.log)"
    tail -n 40 /tmp/cv-frontend-build.log || true
  fi
fi

log ""
log "Result: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
