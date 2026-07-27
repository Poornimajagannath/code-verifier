"use client";

import Editor from "@monaco-editor/react";
import type { Language } from "@/lib/api";

const MONACO_LANGUAGE: Record<Language, string> = {
  python: "python",
  bash: "shell",
  javascript: "javascript",
};

interface CodeEditorProps {
  value: string;
  language: Language;
  onChange: (value: string) => void;
}

export default function CodeEditor({
  value,
  language,
  onChange,
}: CodeEditorProps) {
  return (
    <div className="overflow-hidden rounded-lg border border-border">
      <Editor
        height="600px"
        theme="vs-dark"
        language={MONACO_LANGUAGE[language]}
        value={value}
        onChange={(next) => onChange(next ?? "")}
        options={{
          fontSize: 14,
          minimap: { enabled: false },
          scrollBeyondLastLine: false,
          wordWrap: "on",
          automaticLayout: true,
          padding: { top: 16 },
        }}
      />
    </div>
  );
}
