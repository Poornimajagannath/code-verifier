from __future__ import annotations

import re
from dataclasses import dataclass


@dataclass
class SecurityScanResult:
    score: int
    issues: list[str]
    pass_status: str
    report: str


# Aggressive scoring: a single critical hit must FAIL (< 30).
CRITICAL_PENALTY = 80
WARNING_PENALTY = 45
BASE_SCORE = 100

# (pattern, message, severity) where severity is "critical" | "warning"
DANGEROUS_PATTERNS: dict[str, list[tuple[str, str, str]]] = {
    "python": [
        (r"os\.system\s*\(", "Uses os.system() — arbitrary command execution", "critical"),
        (r"subprocess\.(?:call|run|Popen)\s*\([^)]*shell\s*=\s*True", "subprocess with shell=True", "critical"),
        (r"\beval\s*\(", "Uses eval() — arbitrary code execution", "critical"),
        (r"\bexec\s*\(", "Uses exec() — arbitrary code execution", "critical"),
        (r"__import__\s*\(", "Dynamic __import__ is unsafe", "critical"),
        (r"\bcompile\s*\(", "Uses compile() for dynamic code", "warning"),
        (r"open\s*\(.*\.(?:read|write|load|readlines)", "Unsafe file open/read/write pattern", "warning"),
        (r"""open\s*\(\s*['"][^'"]*['"]\s*\+""", "String-concatenated open() path", "warning"),
        (r"requests?\.(?:get|post|put|delete)\s*\(", "Outbound HTTP request", "warning"),
        (r"pickle\.(?:loads?|Unpickler)", "Unsafe pickle deserialization", "critical"),
        (r"os\.environ", "Reads process environment", "warning"),
        (r"socket\.", "Raw socket usage", "warning"),
    ],
    "bash": [
        (r"\brm\s+-rf\s+/", "Destructive rm -rf /", "critical"),
        (r"\bapt-get\s+install\b", "Package install via apt-get", "warning"),
        (r"\bwget\b.+\|\s*(?:ba)?sh\b", "wget piped to shell", "critical"),
        (r"\bcurl\b.+\|\s*(?:ba)?sh\b", "curl piped to shell", "critical"),
        (r"\bchmod\s+777\b", "World-writable chmod 777", "warning"),
        (r"\beval\s+", "Uses eval in shell", "critical"),
        (r">\s*/etc/", "Writes under /etc", "critical"),
        (r"\bmkfs\b", "Filesystem format command", "critical"),
        (r"\bdd\s+if=", "Raw dd disk operation", "critical"),
    ],
    "javascript": [
        (r"\beval\s*\(", "Uses eval() — arbitrary code execution", "critical"),
        (r"new\s+Function\s*\(", "Dynamic Function constructor", "critical"),
        (r"innerHTML\s*=", "innerHTML assignment (XSS risk)", "warning"),
        (r"__proto__", "Prototype pollution via __proto__", "critical"),
        (r"require\s*\(\s*['\"][^'\"]*\.\./", "Path-traversing require()", "warning"),
        (r"child_process\.exec", "child_process.exec command execution", "critical"),
        (r"fs\.(?:readFile|writeFile|unlink|rm)", "Filesystem access via fs", "warning"),
        (r"process\.env", "Reads process environment", "warning"),
        (r"document\.write\s*\(", "document.write (XSS risk)", "warning"),
    ],
}


def _status_for_score(score: int) -> str:
    if score < 30:
        return "fail"
    if score < 60:
        return "warn"
    return "pass"


def _report_for(status: str, issues: list[str], score: int) -> str:
    if status == "pass":
        return "Code validated successfully. No unsafe patterns detected."
    if status == "warn":
        joined = "; ".join(issues) if issues else "mild risk signals"
        return (
            f"Code passed with warnings (score {score}). "
            f"Review recommended: {joined}."
        )
    joined = "; ".join(issues) if issues else "critical unsafe patterns"
    return f"Verification failed (score {score}). Unsafe patterns detected: {joined}."


def scan_code(code: str, language: str = "python") -> SecurityScanResult:
    patterns = DANGEROUS_PATTERNS.get(language, DANGEROUS_PATTERNS["python"])
    issues: list[str] = []
    critical_hits = 0
    warning_hits = 0

    for pattern, message, severity in patterns:
        if re.search(pattern, code, flags=re.IGNORECASE | re.MULTILINE):
            if message not in issues:
                issues.append(message)
                if severity == "critical":
                    critical_hits += 1
                else:
                    warning_hits += 1

    score = BASE_SCORE
    score -= critical_hits * CRITICAL_PENALTY
    score -= warning_hits * WARNING_PENALTY
    score = max(0, score)

    # Two or more warning-level hits alone must not remain a pass.
    if critical_hits == 0 and warning_hits >= 2:
        score = min(score, 25)
    elif critical_hits == 0 and warning_hits == 1:
        score = min(score, 55)

    pass_status = _status_for_score(score)
    report = _report_for(pass_status, issues, score)
    return SecurityScanResult(
        score=score,
        issues=issues,
        pass_status=pass_status,
        report=report,
    )
