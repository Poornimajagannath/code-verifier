export type Language = "python" | "bash" | "javascript";

export type PassStatus = "pass" | "warn" | "fail";

export interface VerificationResult {
  status_code: number | null;
  response_body: string | null;
  schema_valid: boolean | null;
  security_score: number;
  latency_ms: number;
  error_message: string | null;
  pass_status: PassStatus;
  report: string;
  issues?: string[];
}

export interface VerifyResponse {
  success: boolean;
  request_id: string;
  result: VerificationResult;
}

const API_BASE =
  process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, "") ||
  "http://localhost:8000";

export async function verifyCode(
  code: string,
  language: Language
): Promise<VerifyResponse> {
  const response = await fetch(`${API_BASE}/api/v1/verify`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ code, language }),
  });

  if (!response.ok) {
    const text = await response.text().catch(() => "");
    throw new Error(
      text || `Backend returned ${response.status} ${response.statusText}`
    );
  }

  return response.json() as Promise<VerifyResponse>;
}
