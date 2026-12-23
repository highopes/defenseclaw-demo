#!/usr/bin/env python3
"""Cisco AI Defense inspect API (v1) on loopback, backed by Splunk AO Agent Control.

DefenseClaw's Cisco AI Defense lane sends every Codex prompt, tool call and tool result to
``POST <endpoint>/api/v1/inspect/chat``. This bridge answers that request by evaluating the
content against the Agent Control controls attached to one AO log stream, so controls created
in the AO console can block Codex through DefenseClaw.

Python 3 standard library only. Configuration comes from environment variables (see
ao-ac-bridge.env.example). Logs never contain prompt text, tool arguments, results or keys.
"""
from __future__ import annotations

import hmac
import http.server
import json
import logging
import os
import ssl
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timezone

LOG = logging.getLogger("ao-ac-bridge")

INSPECT_PATH = "/api/v1/inspect/chat"
HEALTH_PATH = "/healthz"
AUTH_HEADER = "X-Cisco-AI-Defense-API-Key"
MAX_BODY = 10 << 20
TOOL_TEXT_PREFIX = "Tool call: "
BLOCKING_ACTIONS = {"deny", "steer"}


class AOError(Exception):
    """AO gave no decision: transport error, non-2xx, malformed reply or evaluator errors."""

    def __init__(self, message: str, status: int = 0):
        super().__init__(message)
        self.status = status


class Config:
    def __init__(self, env: dict[str, str]):
        def need(name: str) -> str:
            value = env.get(name, "").strip()
            if not value:
                raise SystemExit(f"missing required setting {name}")
            return value

        self.base_url = need("AO_AC_BASE_URL").rstrip("/")
        self.api_key = need("AO_API_KEY")
        self.log_stream_id = need("AO_LOG_STREAM_ID")
        self.shared_secret = need("BRIDGE_SHARED_SECRET")
        self.ca_file = env.get("AO_CA_FILE", "").strip()
        self.agent_name = env.get("AO_AGENT_NAME", "defenseclaw-codex").strip()
        self.message_step = env.get("AO_MESSAGE_STEP", "codex-message").strip()
        self.tool_step = env.get("AO_TOOL_STEP", "codex-tool").strip()
        self.timeout = float(env.get("AO_TIMEOUT_S", "2.0"))
        self.host = env.get("BRIDGE_HOST", "127.0.0.1").strip()
        self.port = int(env.get("BRIDGE_PORT", "18990"))


class AOClient:
    """Agent Control REST client: registration, runtime token cache and evaluation."""

    TOKEN_MARGIN_S = 60

    def __init__(self, cfg: Config):
        self.cfg = cfg
        self._lock = threading.Lock()
        self._token = ""
        self._token_expiry = 0.0
        self._registered = False
        ctx = ssl.create_default_context(cafile=cfg.ca_file or None)
        self._opener = urllib.request.build_opener(urllib.request.HTTPSHandler(context=ctx))

    def _post(self, path: str, body: dict, headers: dict[str, str]) -> dict:
        req = urllib.request.Request(
            self.cfg.base_url + path,
            data=json.dumps(body).encode(),
            method="POST",
            headers={"Content-Type": "application/json", "Accept": "application/json", **headers},
        )
        try:
            with self._opener.open(req, timeout=self.cfg.timeout) as resp:
                data = json.loads(resp.read() or b"{}")
        except urllib.error.HTTPError as exc:
            raise AOError(f"{path} HTTP {exc.code}", exc.code) from None
        except (urllib.error.URLError, OSError) as exc:
            raise AOError(f"{path} {type(exc).__name__}") from None
        except ValueError:
            raise AOError(f"{path} returned invalid JSON") from None
        if not isinstance(data, dict):
            raise AOError(f"{path} returned a non-object")
        return data

    def register(self) -> None:
        """initAgent: Agent Control refuses evaluations for unregistered agents."""
        self._post(
            "/agents/initAgent",
            {
                "agent": {"agent_name": self.cfg.agent_name,
                          "agent_description": "DefenseClaw-guarded Codex CLI (Cisco AI Defense bridge)"},
                "steps": [{"type": "trace", "name": self.cfg.message_step},
                          {"type": "tool", "name": self.cfg.tool_step}],
                "conflict_mode": "overwrite",
            },
            {"Splunk-AO-API-Key": self.cfg.api_key},
        )
        self._registered = True

    def _runtime_token(self, force: bool = False) -> str:
        with self._lock:
            if not self._registered:
                self.register()
            if force or not self._token or time.time() > self._token_expiry - self.TOKEN_MARGIN_S:
                data = self._post(
                    "/auth/runtime-token-exchange",
                    {"target_type": "log_stream", "target_id": self.cfg.log_stream_id},
                    {"Splunk-AO-API-Key": self.cfg.api_key},
                )
                if not data.get("token"):
                    raise AOError("runtime-token-exchange returned no token")
                self._token = data["token"]
                self._token_expiry = _parse_expiry(data.get("expires_at"))
            return self._token

    def evaluate(self, step: dict, stage: str = "pre") -> dict:
        body = {"agent_name": self.cfg.agent_name, "step": step, "stage": stage,
                "target_type": "log_stream", "target_id": self.cfg.log_stream_id}
        token = self._runtime_token()
        try:
            return self._post("/evaluation", body, {"Authorization": "Bearer " + token})
        except AOError as exc:
            if exc.status != 401:
                raise
        # The cached token was revoked or expired early: exchange once more and retry.
        return self._post("/evaluation", body, {"Authorization": "Bearer " + self._runtime_token(force=True)})


def _parse_expiry(value) -> float:
    try:
        return datetime.fromisoformat(str(value).replace("Z", "+00:00")).astimezone(timezone.utc).timestamp()
    except ValueError:
        return time.time() + 120


def to_step(payload: dict, cfg: Config) -> tuple[str, dict]:
    """Map one AI Defense chat request to an Agent Control step.

    DefenseClaw sends a tool call as an assistant ``tool_calls`` entry (plus a text copy), or as
    text alone ("Tool call: <name>\\n<arguments>"). A prompt and a tool result are both a single
    user message and cannot be told apart, so both become the trace step.
    """
    messages = payload.get("messages") if isinstance(payload, dict) else None
    if not isinstance(messages, list) or not messages:
        raise ValueError("messages must be a non-empty list")
    for msg in messages:
        calls = msg.get("tool_calls") if isinstance(msg, dict) else None
        if isinstance(calls, list) and calls and isinstance(calls[0], dict):
            fn = calls[0].get("function") or {}
            return "tool", _tool_step(cfg, str(fn.get("name") or ""), fn.get("arguments"))
    content = next((m["content"] for m in reversed(messages)
                    if isinstance(m, dict) and isinstance(m.get("content"), str) and m["content"]), "")
    if not content:
        raise ValueError("no message content")
    if content.startswith(TOOL_TEXT_PREFIX):
        name, _, args = content[len(TOOL_TEXT_PREFIX):].partition("\n")
        return "tool", _tool_step(cfg, name.strip(), args)
    return "message", {"type": "trace", "name": cfg.message_step, "input": content}


def _tool_step(cfg: Config, name: str, arguments) -> dict:
    if isinstance(arguments, str):
        try:
            arguments = json.loads(arguments)
        except ValueError:
            pass
    return {"type": "tool", "name": cfg.tool_step, "input": {"tool": name, "arguments": arguments}}


def to_verdict(result: dict) -> tuple[dict, str, list[str]]:
    """Map an Agent Control evaluation to the AI Defense response DefenseClaw parses.

    deny/steer -> Block (DefenseClaw blocks in action mode); observe-only matches -> Alert;
    no match -> Allow (``is_safe: true`` is required, otherwise DefenseClaw records an alert).
    """
    if result.get("errors"):
        raise AOError(f"evaluation returned {len(result['errors'])} error(s)")
    matches = [m for m in (result.get("matches") or []) if isinstance(m, dict)]
    blocking = [m for m in matches if str(m.get("action", "")).lower() in BLOCKING_ACTIONS]
    names = [f"AO: {m.get('control_name') or m.get('control_id')}" for m in (blocking or matches)]
    if blocking or (result.get("is_safe") is False and not matches):
        names = names or ["AO: is_safe=false"]
        rules = [{"rule_name": n, "classification": "SECURITY_VIOLATION"} for n in names]
        return ({"is_safe": False, "action": "Block", "classifications": ["SECURITY_VIOLATION"], "rules": rules},
                "block", names)
    if matches:
        rules = [{"rule_name": n, "classification": "SECURITY_VIOLATION"} for n in names]
        return ({"is_safe": False, "action": "Alert", "classifications": ["SECURITY_VIOLATION"], "rules": rules},
                "alert", names)
    return {"is_safe": True, "action": "Allow", "classifications": []}, "allow", []


def make_handler(cfg: Config, client: AOClient):
    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        server_version = "ao-ac-bridge"

        def log_message(self, fmt, *args):
            pass  # one structured line per request is written below instead

        def _send(self, status: int, body: dict) -> None:
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            if self.path == HEALTH_PATH:
                self._send(200, {"status": "ok"})
            else:
                self._send(404, {"error": "not found"})

        def do_POST(self):
            rid = uuid.uuid4().hex[:12]
            started = time.monotonic()
            try:
                length = int(self.headers.get("Content-Length") or 0)
            except ValueError:
                length = -1
            if length < 0 or length > MAX_BODY:
                self.close_connection = True
                self._send(413 if length > MAX_BODY else 400, {"error": "bad request size"})
                return
            # Read the body before any early reply so a kept-alive connection stays in sync.
            raw = self.rfile.read(length) if length else b""
            if self.path.rstrip("/") != INSPECT_PATH:
                self._send(404, {"error": "not found"})
                return
            if not hmac.compare_digest(self.headers.get(AUTH_HEADER, "").encode(), cfg.shared_secret.encode()):
                LOG.warning("rid=%s outcome=unauthorized", rid)
                self._send(401, {"error": "unauthorized"})
                return
            try:
                kind, step = to_step(json.loads(raw), cfg)
            except ValueError as exc:
                LOG.warning("rid=%s outcome=bad_request reason=%s", rid, exc)
                self._send(400, {"error": "bad request"})
                return
            tool = step["input"]["tool"] if kind == "tool" else "-"
            try:
                body, outcome, names = to_verdict(client.evaluate(step))
            except AOError as exc:
                # Not a decision: DefenseClaw treats a non-200 reply as "no verdict" (fails open).
                LOG.error("rid=%s kind=%s step=%s tool=%s outcome=error reason=%s ms=%.0f",
                          rid, kind, step["name"], tool, exc, (time.monotonic() - started) * 1000)
                self._send(502, {"error": "agent control unavailable"})
                return
            LOG.info("rid=%s kind=%s step=%s tool=%s outcome=%s controls=%s ms=%.0f",
                     rid, kind, step["name"], tool, outcome, ",".join(names) or "-",
                     (time.monotonic() - started) * 1000)
            self._send(200, body)

    return Handler


def serve(cfg: Config, client: AOClient) -> http.server.ThreadingHTTPServer:
    server = http.server.ThreadingHTTPServer((cfg.host, cfg.port), make_handler(cfg, client))
    server.daemon_threads = True
    return server


def main() -> None:
    logging.basicConfig(level=os.environ.get("LOG_LEVEL", "INFO"), stream=sys.stderr,
                        format="%(levelname)s %(message)s")
    cfg = Config(dict(os.environ))
    client = AOClient(cfg)
    try:
        client.register()
        LOG.info("registered agent=%s steps=%s,%s", cfg.agent_name, cfg.message_step, cfg.tool_step)
    except AOError as exc:
        LOG.warning("initAgent failed (%s); will retry on the first request", exc)
    server = serve(cfg, client)
    LOG.info("listening on http://%s:%d%s", cfg.host, cfg.port, INSPECT_PATH)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
