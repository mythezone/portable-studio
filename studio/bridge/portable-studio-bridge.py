#!/usr/bin/env python3
"""
Portable Studio Local Companion Bridge (`portable-studio-bridge.py`)

Runs on 127.0.0.1:18420 so the sandboxed Mac App Store build (or future Windows client)
can execute typed local Harness CLI tasks, LÖVE 11.5 previews, and simulator fault tests
without violating App Sandbox restrictions. Rejects non-loopback Origin headers and
never exposes an arbitrary shell exec API.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import pathlib
import queue
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
HOME = pathlib.Path.home()

CLI_SEARCH_PATHS = {
    "codex": [str(HOME / ".local/bin/codex"), "/opt/homebrew/bin/codex", "/usr/local/bin/codex"],
    "claude": [str(HOME / ".local/bin/claude"), "/opt/homebrew/bin/claude", "/usr/local/bin/claude"],
    "agy": [str(HOME / ".local/bin/agy"), "/opt/homebrew/bin/agy", "/usr/local/bin/agy"],
    "grok": [str(HOME / ".grok/bin/grok"), str(HOME / ".local/bin/grok"), "/opt/homebrew/bin/grok"],
    "kimi": [str(HOME / ".kimi-code/bin/kimi"), str(HOME / ".local/bin/kimi"), "/opt/homebrew/bin/kimi"],
    "codexhost": ["/Applications/codexhost.app/Contents/MacOS/codexhost"],
}

JOBS: dict[str, dict] = {}
JOBS_LOCK = threading.Lock()


def find_executable(name: str) -> str | None:
    for candidate in CLI_SEARCH_PATHS.get(name, []):
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return shutil.which(name)


def probe_tools() -> list[dict]:
    out = []
    for name in ["codex", "claude", "agy", "grok", "kimi", "codexhost"]:
        exe = find_executable(name)
        if not exe:
            out.append({"runner": name, "status": "missing"})
            continue
        ver = "installed"
        try:
            res = subprocess.run([exe, "--version"], capture_output=True, text=True, timeout=3)
            line = (res.stdout or res.stderr or "").strip().splitlines()
            if line:
                ver = line[0][:80]
        except Exception:
            pass
        out.append({"runner": name, "version": ver, "status": "ready"})
    return out


def build_cli_invocation(runner: str, exe: str, workspace: pathlib.Path, prompt: str) -> tuple[list[str], bytes | None]:
    if runner == "codex":
        return [exe, "exec", "-C", str(workspace), "--sandbox", "workspace-write", "--skip-git-repo-check", "--json", "-"], prompt.encode("utf-8")
    if runner == "claude":
        return [exe, "-p", "--verbose", "--output-format", "stream-json", "--include-partial-messages"], prompt.encode("utf-8")
    if runner == "agy":
        return [exe, "-p", prompt, "--sandbox", "--output-format", "stream-json"], None
    if runner == "grok":
        return [exe, "--cwd", str(workspace), "--output-format", "stream-json", "--include-partial-messages", "-p", prompt], None
    if runner == "kimi":
        return [exe, "-p", prompt, "--output-format", "stream-json"], None
    if runner == "codexhost":
        req_id = f"studio_{uuid.uuid4().hex[:12]}"
        return [exe, "delegate", "start", "--harness", "codex", "--cwd", str(workspace), "--task-file", "-", "--request-id", req_id, "--format", "json"], prompt.encode("utf-8")
    raise ValueError(f"Unsupported runner: {runner}")


def run_generate_job(job_id: str, runner: str, workspace: pathlib.Path, prompt: str) -> None:
    exe = find_executable(runner)
    if not exe:
        with JOBS_LOCK:
            JOBS[job_id]["phase"] = "failed"
            JOBS[job_id]["error"] = {"code": "UNAVAILABLE", "message": f"CLI '{runner}' not installed", "retryable": False}
            JOBS[job_id]["events"].put({"stage": "verify", "text": f"CLI '{runner}' not found on host"})
        return

    cmd, stdin_bytes = build_cli_invocation(runner, exe, workspace, prompt)
    with JOBS_LOCK:
        JOBS[job_id]["phase"] = "running"
        JOBS[job_id]["events"].put({"stage": "prepare", "text": f"Starting {runner} in {workspace.name}..."})

    try:
        proc = subprocess.Popen(
            cmd,
            cwd=str(workspace),
            stdin=subprocess.PIPE if stdin_bytes is not None else subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
        with JOBS_LOCK:
            JOBS[job_id]["proc"] = proc

        if stdin_bytes is not None and proc.stdin is not None:
            proc.stdin.write(stdin_bytes.decode("utf-8"))
            proc.stdin.close()

        assert proc.stdout is not None
        for line in proc.stdout:
            clean = line.rstrip("\r\n")[:1024]
            if clean:
                with JOBS_LOCK:
                    JOBS[job_id]["events"].put({"stage": "generate", "text": clean})

        rc = proc.wait()
        with JOBS_LOCK:
            JOBS[job_id]["phase"] = "succeeded" if rc == 0 else "failed"
            if rc != 0:
                JOBS[job_id]["error"] = {"code": "EXEC_FAILED", "message": f"Process exited {rc}", "retryable": True}
            JOBS[job_id]["events"].put({"stage": "verify", "text": f"Completed with exit code {rc}"})
    except Exception as exc:
        with JOBS_LOCK:
            JOBS[job_id]["phase"] = "failed"
            JOBS[job_id]["error"] = {"code": "INTERNAL", "message": str(exc), "retryable": False}


def make_handler() -> type[BaseHTTPRequestHandler]:
    class Handler(BaseHTTPRequestHandler):
        def _is_origin_allowed(self) -> bool:
            origin = self.headers.get("Origin")
            if not origin:
                return True
            parsed = urllib.parse.urlsplit(origin)
            return parsed.hostname in {"127.0.0.1", "localhost"}

        def _send_json(self, code: int, payload: dict) -> None:
            raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def do_GET(self) -> None:  # noqa: N802
            if not self._is_origin_allowed():
                self._send_json(403, {"error": "forbidden origin"})
                return
            if self.path == "/health" or self.path == "/v1/hello":
                self._send_json(200, {
                    "v": 1,
                    "id": "hello_ok",
                    "msg": {
                        "hello.ok": {
                            "backend": "bridge",
                            "tools": probe_tools(),
                            "ops": ["generate", "preview", "package"],
                            "profiles": ["p480x320", "p640x480", "p960x720", "p720x720", "p1280x720", "p1920x1080"],
                            "previews": ["viewport", "rg351p-twin"],
                            "formats": ["love", "h5"],
                        }
                    },
                })
                return

            if self.path.startswith("/v1/jobs/") and self.path.endswith("/events"):
                job_id = self.path.split("/")[3]
                with JOBS_LOCK:
                    job = JOBS.get(job_id)
                if not job:
                    self._send_json(404, {"error": "job not found"})
                    return
                self.send_response(200)
                self.send_header("Content-Type", "text/event-stream")
                self.send_header("Cache-Control", "no-cache")
                self.end_headers()
                seq = 0
                while True:
                    try:
                        ev = job["events"].get(timeout=0.5)
                        seq += 1
                        payload = json.dumps({"v": 1, "id": job_id, "msg": {"job.progress": {"job": job_id, "seq": seq, **ev}}})
                        self.wfile.write(f"id: {seq}\ndata: {payload}\n\n".encode("utf-8"))
                        self.wfile.flush()
                    except queue.Empty:
                        with JOBS_LOCK:
                            phase = job["phase"]
                            err = job.get("error")
                        if phase in {"succeeded", "failed", "cancelled"} and job["events"].empty():
                            seq += 1
                            state_obj = {"job": job_id, "seq": seq, "phase": phase, "outputs": []}
                            if err:
                                state_obj["error"] = err
                            payload = json.dumps({"v": 1, "id": job_id, "msg": {"job.state": state_obj}})
                            self.wfile.write(f"id: {seq}\ndata: {payload}\n\n".encode("utf-8"))
                            self.wfile.flush()
                            break
                return

            self._send_json(404, {"error": "not found"})

        def do_POST(self) -> None:  # noqa: N802
            if not self._is_origin_allowed():
                self._send_json(403, {"error": "forbidden origin"})
                return
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(min(length, 1024 * 1024))
            try:
                body = json.loads(raw.decode("utf-8"))
            except Exception as exc:
                self._send_json(400, {"error": str(exc)})
                return

            if self.path == "/v1/jobs/generate":
                runner = body.get("runner", "codex")
                ws_str = body.get("workspace", str(REPO_ROOT))
                prompt = body.get("prompt", "")
                ws = pathlib.Path(ws_str).expanduser().resolve()
                if not ws.is_dir():
                    self._send_json(400, {"error": f"Workspace not found: {ws}"})
                    return
                if not prompt.strip():
                    self._send_json(400, {"error": "Prompt cannot be empty"})
                    return
                job_id = f"job_{uuid.uuid4().hex[:10]}"
                with JOBS_LOCK:
                    JOBS[job_id] = {"phase": "queued", "events": queue.Queue(), "error": None, "proc": None}
                threading.Thread(target=run_generate_job, args=(job_id, runner, ws, prompt), daemon=True).start()
                self._send_json(202, {"jobId": job_id, "phase": "queued"})
                return

            if self.path == "/v1/jobs/cancel":
                job_id = body.get("jobId", "")
                with JOBS_LOCK:
                    job = JOBS.get(job_id)
                    if job and job.get("proc") is not None:
                        job["proc"].terminate()
                        job["phase"] = "cancelled"
                self._send_json(200, {"ok": True, "jobId": job_id})
                return

            self._send_json(404, {"error": "not found"})

        def log_message(self, format: str, *args: object) -> None:
            return

    return Handler


def main() -> int:
    parser = argparse.ArgumentParser(description="Portable Studio Local Companion Bridge")
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18420)
    parser.add_argument("--check", action="store_true", help="Probe installed Harness CLIs and print JSON")
    args = parser.parse_args()

    if args.check:
        tools = probe_tools()
        print(json.dumps({"bridge": "ok", "bind": f"{args.bind}:{args.port}", "tools": tools}, indent=2))
        return 0

    if args.bind not in {"127.0.0.1", "localhost", "::1"}:
        print("SECURITY REFUSAL: bridge may only bind to loopback (127.0.0.1).", file=sys.stderr)
        return 2

    server = ThreadingHTTPServer((args.bind, args.port), make_handler())
    print(f"Portable Studio Bridge listening on http://{args.bind}:{args.port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
