#!/usr/bin/env bash
# Rerunnable verification for Code Verifier (handoff checklist).
# By default starts uvicorn from THIS checkout on VERIFY_PORT so a stale
# server on :8000 cannot fake a green run.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERIFY_PORT="${VERIFY_PORT:-18000}"
MANAGE_SERVER="${MANAGE_SERVER:-1}"
API_BASE="${API_BASE:-http://127.0.0.1:${VERIFY_PORT}}"
PASS=0
FAIL=0
SERVER_PID=""

log() { printf '%s\n' "$*"; }
ok() { PASS=$((PASS + 1)); log "PASS: $*"; }
bad() { FAIL=$((FAIL + 1)); log "FAIL: $*"; }

cleanup() {
  if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    log "missing required command: $1"
    exit 2
  }
}

require_cmd curl
require_cmd python3

if [[ -x "$ROOT/backend/.venv/bin/python" ]]; then
  PYBIN="$ROOT/backend/.venv/bin/python"
else
  PYBIN="python3"
fi

if ! "$PYBIN" -c 'import pytest' 2>/dev/null; then
  log "pytest not installed in $PYBIN. Run: $PYBIN -m pip install -r $ROOT/backend/requirements.txt"
  exit 2
fi

if [[ "$MANAGE_SERVER" == "1" ]]; then
  if [[ ! -x "$ROOT/backend/.venv/bin/uvicorn" ]] && ! command -v uvicorn >/dev/null 2>&1; then
    log "uvicorn missing. Install backend requirements in backend/.venv first."
    exit 2
  fi
  UVICORN_BIN="$ROOT/backend/.venv/bin/uvicorn"
  [[ -x "$UVICORN_BIN" ]] || UVICORN_BIN="uvicorn"
  (
    cd "$ROOT/backend"
    "$UVICORN_BIN" app:app --host 127.0.0.1 --port "$VERIFY_PORT"
  ) >/tmp/cv-verify-uvicorn.log 2>&1 &
  SERVER_PID=$!
  for _ in $(seq 1 40); do
    if curl -sf "$API_BASE/health" >/dev/null; then
      break
    fi
    sleep 0.25
  done
fi

# --- health ---
if curl -sf "$API_BASE/health" | python3 -c 'import sys,json; assert json.load(sys.stdin).get("status")=="ok"'; then
  ok "GET /health (checkout-bound server)"
else
  bad "GET /health (see /tmp/cv-verify-uvicorn.log)"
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
trap 'rm -rf "$TMP"; cleanup' EXIT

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

# Documented Docker-absent behavior (do not pretend sandbox ran)
if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  python3 - "$TMP/safe.json" <<'PY' && ok 'docker-absent fallback message present' || bad 'docker-absent fallback message present'
import json,sys
d=json.load(open(sys.argv[1]))
r=d["result"]
assert r["status_code"] is None, r
msg=(r.get("error_message") or "") + " " + (r.get("report") or "")
assert "docker" in msg.lower(), r
PY
fi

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

# --- CORS allow + deny ---
CORS_HDR="$(curl -si -X OPTIONS "$API_BASE/api/v1/verify" \
  -H 'Origin: http://localhost:3000' \
  -H 'Access-Control-Request-Method: POST' \
  -H 'Access-Control-Request-Headers: content-type' | tr -d '\r')"
if printf '%s' "$CORS_HDR" | grep -qi 'access-control-allow-origin: http://localhost:3000'; then
  ok "CORS allows localhost:3000"
else
  bad "CORS missing for localhost:3000"
fi

CORS_BAD="$(curl -si -X OPTIONS "$API_BASE/api/v1/verify" \
  -H 'Origin: http://evil.example' \
  -H 'Access-Control-Request-Method: POST' | tr -d '\r')"
if printf '%s' "$CORS_BAD" | grep -qi 'access-control-allow-origin: http://evil.example'; then
  bad "CORS incorrectly allows evil.example"
else
  ok "CORS rejects evil.example"
fi

# --- security unit tests (no network installs) ---
if (cd "$ROOT/backend" && "$PYBIN" -m pytest -q tests); then
  ok "pytest security/unit tests"
else
  bad "pytest security/unit tests"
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
