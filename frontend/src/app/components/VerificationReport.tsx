"use client";

import type { VerificationResult } from "@/lib/api";

interface VerificationReportProps {
  result: VerificationResult;
  requestId: string;
}

function statusStyles(status: string) {
  if (status === "pass") {
    return "bg-pass/15 text-pass border-pass/40";
  }
  if (status === "warn") {
    return "bg-warn/15 text-warn border-warn/40";
  }
  return "bg-fail/15 text-fail border-fail/40";
}

function scoreColor(score: number) {
  if (score >= 60) return "text-pass";
  if (score >= 30) return "text-warn";
  return "text-fail";
}

export default function VerificationReport({
  result,
  requestId,
}: VerificationReportProps) {
  const issues = result.issues ?? [];

  return (
    <section className="mt-8 space-y-4 rounded-lg border border-border bg-panel p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 className="text-lg font-semibold">Verification Report</h2>
        <span
          className={`rounded border px-3 py-1 text-xs font-semibold uppercase tracking-wide ${statusStyles(
            result.pass_status
          )}`}
        >
          {result.pass_status}
        </span>
      </div>

      <p className="text-sm text-white/70">{result.report}</p>

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
        <div className="rounded-md border border-border bg-background/60 p-4">
          <p className="text-xs uppercase tracking-wide text-white/50">
            Security score
          </p>
          <p className={`mt-1 text-2xl font-semibold ${scoreColor(result.security_score)}`}>
            {result.security_score}
            <span className="text-sm text-white/40"> / 100</span>
          </p>
        </div>
        <div className="rounded-md border border-border bg-background/60 p-4">
          <p className="text-xs uppercase tracking-wide text-white/50">Latency</p>
          <p className="mt-1 text-2xl font-semibold">
            {result.latency_ms.toFixed(1)}
            <span className="text-sm text-white/40"> ms</span>
          </p>
        </div>
        <div className="rounded-md border border-border bg-background/60 p-4">
          <p className="text-xs uppercase tracking-wide text-white/50">
            Request ID
          </p>
          <p className="mt-1 font-mono text-sm text-white/80">{requestId}</p>
        </div>
      </div>

      {issues.length > 0 && (
        <div>
          <h3 className="mb-2 text-sm font-medium text-white/80">
            Detected issues
          </h3>
          <ul className="list-disc space-y-1 pl-5 text-sm text-fail">
            {issues.map((issue) => (
              <li key={issue}>{issue}</li>
            ))}
          </ul>
        </div>
      )}

      {result.error_message && (
        <div className="rounded-md border border-warn/30 bg-warn/10 px-4 py-3 text-sm text-warn">
          {result.error_message}
        </div>
      )}

      {result.response_body != null && result.response_body !== "" && (
        <div>
          <h3 className="mb-2 text-sm font-medium text-white/80">
            Sandbox output
          </h3>
          <pre className="overflow-x-auto rounded-md border border-border bg-background p-3 text-xs text-white/70">
            {result.response_body}
          </pre>
        </div>
      )}
    </section>
  );
}
