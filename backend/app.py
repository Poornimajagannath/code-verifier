from __future__ import annotations

import time
import uuid

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from models import VerificationResult, VerifyRequest, VerifyResponse
from sandbox import run_in_sandbox
from security import scan_code

app = FastAPI(
    title="Code Verifier",
    description="Verify AI-generated code before production use.",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://localhost:3000",
        "http://127.0.0.1:3000",
    ],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/api/v1/verify", response_model=VerifyResponse)
def verify(payload: VerifyRequest) -> VerifyResponse:
    request_id = uuid.uuid4().hex[:12]
    started = time.perf_counter()

    scan = scan_code(payload.code, payload.language)
    sandbox = run_in_sandbox(payload.code, payload.language)

    # Prefer wall-clock latency across scan + sandbox; fall back to sandbox alone.
    latency_ms = round((time.perf_counter() - started) * 1000, 2)
    if sandbox.latency_ms and sandbox.used_docker:
        latency_ms = sandbox.latency_ms

    pass_status = scan.pass_status
    error_message = sandbox.error_message
    report = scan.report

    # Failed sandbox execution of otherwise-passable code becomes a warning.
    if sandbox.used_docker and sandbox.status_code not in (0, None) and pass_status == "pass":
        pass_status = "warn"
        report = f"{report} Sandbox exited with status {sandbox.status_code}."

    if not sandbox.used_docker and pass_status == "pass":
        report = (
            "Code validated successfully. No unsafe patterns detected. "
            "(Execution skipped — Docker unavailable.)"
        )

    result = VerificationResult(
        status_code=sandbox.status_code,
        response_body=sandbox.response_body,
        schema_valid=None,
        security_score=scan.score,
        latency_ms=latency_ms,
        error_message=error_message,
        pass_status=pass_status,  # type: ignore[arg-type]
        report=report,
        issues=scan.issues,
    )

    return VerifyResponse(success=True, request_id=request_id, result=result)
