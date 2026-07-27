# Code Verifier

Public-facing DevX demo: paste AI-generated code, scan it for unsafe patterns, and optionally execute it in a Docker sandbox before production use.

**Thesis:** *The Agent Writes Code. The CLI Verifies Reality.*

## Stack

- **Backend:** FastAPI + Uvicorn (`backend/`)
- **Frontend:** Next.js 14 + Tailwind + Monaco Editor (`frontend/`)
- **Sandbox:** Docker when available; static analysis fallback otherwise

## Quick start

### Backend

```bash
cd backend
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
uvicorn app:app --host 0.0.0.0 --port 8000
```

Health: `http://localhost:8000/health`  
Docs: `http://localhost:8000/docs`

### Frontend

```bash
cd frontend
cp ../.env.example .env.local   # optional
npm install
npm run dev
```

Open `http://localhost:3000`.

### Docker (backend)

```bash
cd backend
docker build -t code-verifier-api .
docker run --rm -p 8000:8000 code-verifier-api
```

For nested sandbox execution, mount the Docker socket (demo only):

```bash
docker run --rm -p 8000:8000 -v /var/run/docker.sock:/var/run/docker.sock code-verifier-api
```

## API contract

`POST /api/v1/verify`

```json
{
  "code": "print(\"hello\")",
  "language": "python"
}
```

Response shape:

```json
{
  "success": true,
  "request_id": "abc123",
  "result": {
    "status_code": null,
    "response_body": null,
    "schema_valid": null,
    "security_score": 80,
    "latency_ms": 45.2,
    "error_message": null,
    "pass_status": "pass",
    "report": "Code validated successfully. No unsafe patterns detected."
  }
}
```

### Pass thresholds

| Score   | Status |
|---------|--------|
| 60–100  | `pass` |
| 30–59   | `warn` |
| &lt; 30   | `fail` |

## Verification harness

With dependencies installed:

```bash
./scripts/verify.sh
```

By default this starts uvicorn from the current checkout on port `18000` (so a stale `:8000` process cannot fake green), then checks API contract fields, scoring thresholds (safe / `eval` / `open("..").read()`), Docker-absent fallback messaging, CORS allow+deny, pytest, and the frontend production build.

Unit tests only:

```bash
cd backend && source .venv/bin/activate && pytest -q
```

## Manual checks

1. Safe code: `print("hello")` → **PASS**
2. Unsafe code: `eval("...")` → **FAIL** or strong warning with low score
3. Backend down → frontend shows a clear network error
4. UI is dark, responsive, and readable

## Notes

- Without a Docker daemon, execution is skipped and only static analysis runs.
- CORS allows `http://localhost:3000`.
- Never treat static pattern matching as a complete security boundary.
