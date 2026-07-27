from __future__ import annotations

import shutil
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Optional


@dataclass
class SandboxRunResult:
    status_code: Optional[int]
    response_body: Optional[str]
    latency_ms: float
    error_message: Optional[str]
    used_docker: bool


LANGUAGE_IMAGES = {
    "python": "python:3.11-slim",
    "bash": "bash:5.2",
    "javascript": "node:20-slim",
}

LANGUAGE_COMMANDS = {
    "python": ["python", "/code/snippet.py"],
    "bash": ["bash", "/code/snippet.sh"],
    "javascript": ["node", "/code/snippet.js"],
}

LANGUAGE_EXTENSIONS = {
    "python": ".py",
    "bash": ".sh",
    "javascript": ".js",
}


def _docker_available() -> bool:
    if shutil.which("docker") is None:
        return False
    try:
        import docker  # type: ignore

        client = docker.from_env()
        client.ping()
        return True
    except Exception:
        return False


def run_in_sandbox(code: str, language: str = "python", timeout_sec: int = 5) -> SandboxRunResult:
    """Execute code in Docker when available; otherwise skip execution (static-only)."""
    started = time.perf_counter()

    if not _docker_available():
        latency = (time.perf_counter() - started) * 1000
        return SandboxRunResult(
            status_code=None,
            response_body=None,
            latency_ms=round(latency, 2),
            error_message="Docker unavailable; skipped execution (static analysis only).",
            used_docker=False,
        )

    import docker  # type: ignore

    ext = LANGUAGE_EXTENSIONS.get(language, ".txt")
    image = LANGUAGE_IMAGES.get(language, LANGUAGE_IMAGES["python"])
    command = LANGUAGE_COMMANDS.get(language, LANGUAGE_COMMANDS["python"])

    tmp_dir = Path(tempfile.mkdtemp(prefix="code-verifier-"))
    snippet_path = tmp_dir / f"snippet{ext}"
    try:
        snippet_path.write_text(code, encoding="utf-8")
        client = docker.from_env()
        try:
            client.images.get(image)
        except Exception:
            client.images.pull(image)

        container = client.containers.run(
            image=image,
            command=command,
            volumes={str(tmp_dir): {"bind": "/code", "mode": "ro"}},
            network_disabled=True,
            mem_limit="128m",
            nano_cpus=500_000_000,
            detach=True,
            remove=False,
            stdout=True,
            stderr=True,
        )
        try:
            result = container.wait(timeout=timeout_sec)
            logs = container.logs(stdout=True, stderr=True).decode("utf-8", errors="replace")
            status_code = int(result.get("StatusCode", 1))
            latency = (time.perf_counter() - started) * 1000
            return SandboxRunResult(
                status_code=status_code,
                response_body=logs[:4000] if logs else "",
                latency_ms=round(latency, 2),
                error_message=None if status_code == 0 else "Sandbox process exited with non-zero status.",
                used_docker=True,
            )
        finally:
            try:
                container.remove(force=True)
            except Exception:
                pass
    except Exception as exc:
        latency = (time.perf_counter() - started) * 1000
        return SandboxRunResult(
            status_code=None,
            response_body=None,
            latency_ms=round(latency, 2),
            error_message=f"Sandbox execution failed: {exc}",
            used_docker=True,
        )
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)
