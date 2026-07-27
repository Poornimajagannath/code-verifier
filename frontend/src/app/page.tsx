"use client";

import { useState } from "react";
import CodeEditor from "./components/CodeEditor";
import VerificationReport from "./components/VerificationReport";
import {
  type Language,
  type VerifyResponse,
  verifyCode,
} from "@/lib/api";

const DEFAULT_CODE = `print("hello")
`;

const SAMPLES: Record<Language, string> = {
  python: `print("hello")
`,
  bash: `echo "hello"
`,
  javascript: `console.log("hello");
`,
};

export default function HomePage() {
  const [code, setCode] = useState(DEFAULT_CODE);
  const [language, setLanguage] = useState<Language>("python");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [response, setResponse] = useState<VerifyResponse | null>(null);

  async function handleVerify() {
    setLoading(true);
    setError(null);
    setResponse(null);

    try {
      if (!code.trim()) {
        throw new Error("Paste some code before verifying.");
      }
      const result = await verifyCode(code, language);
      setResponse(result);
    } catch (err) {
      const message =
        err instanceof Error
          ? err.message
          : "Unexpected error while verifying code.";
      if (
        message.includes("Failed to fetch") ||
        message.includes("NetworkError")
      ) {
        setError(
          "Cannot reach the backend at http://localhost:8000. Is uvicorn running?"
        );
      } else {
        setError(message);
      }
    } finally {
      setLoading(false);
    }
  }

  function handleLanguageChange(next: Language) {
    setLanguage(next);
    if (!code.trim() || Object.values(SAMPLES).includes(code)) {
      setCode(SAMPLES[next]);
    }
  }

  return (
    <main className="mx-auto min-h-screen w-full max-w-5xl px-4 py-10 sm:px-6">
      <header className="mb-8 space-y-2">
        <p className="text-sm font-medium uppercase tracking-[0.2em] text-accent">
          Code Verifier
        </p>
        <h1 className="text-3xl font-semibold tracking-tight sm:text-4xl">
          Verify AI-generated code before production use
        </h1>
        <p className="max-w-2xl text-sm text-white/60 sm:text-base">
          The Agent Writes Code. The CLI Verifies Reality. Paste a snippet,
          scan for unsafe patterns, and optionally execute it in a sandbox.
        </p>
      </header>

      <section className="space-y-4">
        <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
          <label className="flex items-center gap-3 text-sm text-white/70">
            Language
            <select
              value={language}
              onChange={(e) =>
                handleLanguageChange(e.target.value as Language)
              }
              className="rounded-md border border-border bg-panel px-3 py-2 text-sm text-white outline-none focus:border-accent"
            >
              <option value="python">Python</option>
              <option value="bash">Bash</option>
              <option value="javascript">JavaScript</option>
            </select>
          </label>
        </div>

        <CodeEditor value={code} language={language} onChange={setCode} />

        <button
          type="button"
          onClick={handleVerify}
          disabled={loading}
          className="w-full rounded-md bg-accent px-4 py-3 text-sm font-semibold text-white transition hover:bg-blue-500 disabled:cursor-not-allowed disabled:opacity-60"
        >
          {loading ? "Verifying…" : "Verify"}
        </button>
      </section>

      {error && (
        <div className="mt-6 rounded-md border border-fail/40 bg-fail/10 px-4 py-3 text-sm text-fail">
          {error}
        </div>
      )}

      {response && (
        <VerificationReport
          result={response.result}
          requestId={response.request_id}
        />
      )}
    </main>
  );
}
