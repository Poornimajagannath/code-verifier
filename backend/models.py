from __future__ import annotations

from typing import Any, Literal, Optional

from pydantic import BaseModel, Field


PassStatus = Literal["pass", "warn", "fail"]


class VerifyRequest(BaseModel):
    code: str = Field(..., min_length=1, description="Code snippet to verify")
    language: Literal["python", "bash", "javascript"] = "python"


class VerificationResult(BaseModel):
    status_code: Optional[int] = None
    response_body: Optional[Any] = None
    schema_valid: Optional[bool] = None
    security_score: int
    latency_ms: float
    error_message: Optional[str] = None
    pass_status: PassStatus
    report: str
    issues: list[str] = Field(default_factory=list)


class VerifyResponse(BaseModel):
    success: bool
    request_id: str
    result: VerificationResult
