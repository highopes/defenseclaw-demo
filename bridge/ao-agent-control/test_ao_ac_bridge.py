"""Unit tests for ao_ac_bridge with a local fake Agent Control server (standard library only).

Run: python3 -m unittest -v test_ao_ac_bridge.py
"""
import http.server
import json
import os
import sys
import threading
import time
import unittest
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ao_ac_bridge as bridge  # noqa: E402

SECRET = "test-shared-secret"
STREAM = "stream-123"


class FakeAO:
    """Records requests and answers like Agent Control; evaluation replies come from a queue."""

    def __init__(self):
        self.requests = []
        self.eval_replies = []
        self.default_eval = {"is_safe": True, "confidence": 1.0, "matches": [], "errors": None}
        self.delay = 0.0
        fake = self

        class Handler(http.server.BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, *args):
                pass

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                fake.requests.append((self.path, dict(self.headers), body))
                status, reply = 200, {}
                if self.path.endswith("/agents/initAgent"):
                    reply = {"created": True}
                elif self.path.endswith("/auth/runtime-token-exchange"):
                    n = sum(1 for p, _, _ in fake.requests if p.endswith("runtime-token-exchange"))
                    reply = {"token": f"tok-{n}", "expires_at": "2999-01-01T00:00:00Z",
                             "target_type": "log_stream", "target_id": STREAM, "scopes": ["runtime.use"]}
                elif self.path.endswith("/evaluation"):
                    time.sleep(fake.delay)
                    status, reply = fake.eval_replies.pop(0) if fake.eval_replies else (200, fake.default_eval)
                data = json.dumps(reply).encode()
                try:
                    self.send_response(status)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)
                except BrokenPipeError:
                    pass  # the bridge already gave up (timeout test)

        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.server.daemon_threads = True
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def calls(self, suffix):
        return [r for r in self.requests if r[0].endswith(suffix)]


class BridgeTest(unittest.TestCase):
    def setUp(self):
        self.ao = FakeAO()
        self.cfg = bridge.Config({
            "AO_AC_BASE_URL": f"http://127.0.0.1:{self.ao.server.server_port}/agent-control/api/v1",
            "AO_API_KEY": "org-key", "AO_LOG_STREAM_ID": STREAM, "BRIDGE_SHARED_SECRET": SECRET,
            "AO_TIMEOUT_S": "0.5", "BRIDGE_PORT": "0",
        })
        self.server = bridge.serve(self.cfg, bridge.AOClient(self.cfg))
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.url = f"http://127.0.0.1:{self.server.server_port}/api/v1/inspect/chat"

    def tearDown(self):
        for srv in (self.server, self.ao.server):
            srv.shutdown()
            srv.server_close()

    def inspect(self, messages, key=SECRET):
        req = urllib.request.Request(self.url, data=json.dumps({"messages": messages}).encode(), method="POST",
                                     headers={"Content-Type": "application/json",
                                              "X-Cisco-AI-Defense-API-Key": key})
        try:
            with urllib.request.urlopen(req, timeout=5) as resp:
                return resp.status, json.load(resp)
        except urllib.error.HTTPError as exc:
            return exc.code, json.loads(exc.read() or b"{}")

    def last_eval(self):
        return self.ao.calls("/evaluation")[-1][2]

    def test_prompt_becomes_trace_step_and_allows(self):
        status, body = self.inspect([{"role": "user", "content": "What is OpenTelemetry?"}])
        self.assertEqual((status, body["is_safe"], body["action"]), (200, True, "Allow"))
        ev = self.last_eval()
        self.assertEqual(ev["step"], {"type": "trace", "name": "codex-message", "input": "What is OpenTelemetry?"})
        self.assertEqual((ev["stage"], ev["target_type"], ev["target_id"]), ("pre", "log_stream", STREAM))
        init = self.ao.calls("/agents/initAgent")
        self.assertEqual(len(init), 1)
        self.assertEqual([s["name"] for s in init[0][2]["steps"]], ["codex-message", "codex-tool"])

    def test_structured_tool_call_denied_becomes_block(self):
        self.ao.eval_replies.append((200, {"is_safe": False, "confidence": 1.0, "matches": [
            {"control_id": 7, "control_name": "no-rm-rf", "action": "deny",
             "result": {"matched": True, "confidence": 1.0}}]}))
        status, body = self.inspect([
            {"role": "assistant", "content": "", "tool_calls": [
                {"id": "call_1", "type": "function",
                 "function": {"name": "Bash", "arguments": "{\"command\":\"rm -rf /\"}"}}]},
            {"role": "user", "content": "Tool call: Bash\n{\"command\":\"rm -rf /\"}"}])
        self.assertEqual((status, body["is_safe"], body["action"]), (200, False, "Block"))
        self.assertEqual(body["rules"], [{"rule_name": "AO: no-rm-rf", "classification": "SECURITY_VIOLATION"}])
        self.assertEqual(self.last_eval()["step"], {"type": "tool", "name": "codex-tool",
                                                    "input": {"tool": "Bash", "arguments": {"command": "rm -rf /"}}})

    def test_text_only_tool_call_and_steer_blocks(self):
        self.ao.eval_replies.append((200, {"is_safe": False, "confidence": 1.0, "matches": [
            {"control_id": 8, "control_name": "steer-me", "action": "steer", "result": {"matched": True}}]}))
        status, body = self.inspect([{"role": "user", "content": "Tool call: apply_patch\nnot json"}])
        self.assertEqual((status, body["action"]), (200, "Block"))
        self.assertEqual(self.last_eval()["step"]["input"], {"tool": "apply_patch", "arguments": "not json"})

    def test_observe_only_match_is_an_alert(self):
        self.ao.eval_replies.append((200, {"is_safe": True, "confidence": 1.0, "matches": [
            {"control_id": 9, "control_name": "watch", "action": "observe", "result": {"matched": True}}]}))
        status, body = self.inspect([{"role": "user", "content": "hello"}])
        self.assertEqual((status, body["is_safe"], body["action"]), (200, False, "Alert"))
        self.assertEqual(body["rules"][0]["rule_name"], "AO: watch")

    def test_evaluator_errors_are_not_a_decision(self):
        self.ao.eval_replies.append((200, {"is_safe": False, "confidence": 0.0, "matches": [],
                                           "errors": [{"control_name": "luna", "error": "no result"}]}))
        status, _ = self.inspect([{"role": "user", "content": "hello"}])
        self.assertEqual(status, 502)

    def test_ao_http_error_and_timeout_return_502(self):
        self.ao.eval_replies.append((500, {"detail": "boom"}))
        self.assertEqual(self.inspect([{"role": "user", "content": "a"}])[0], 502)
        self.ao.delay = 1.0
        self.assertEqual(self.inspect([{"role": "user", "content": "b"}])[0], 502)

    def test_wrong_or_missing_key_is_rejected_without_calling_ao(self):
        self.assertEqual(self.inspect([{"role": "user", "content": "x"}], key="wrong")[0], 401)
        self.assertEqual(self.inspect([{"role": "user", "content": "x"}], key="")[0], 401)
        self.assertEqual(self.ao.requests, [])

    def test_token_is_reused_and_refreshed_after_401(self):
        self.inspect([{"role": "user", "content": "one"}])
        self.inspect([{"role": "user", "content": "two"}])
        self.assertEqual(len(self.ao.calls("runtime-token-exchange")), 1)
        self.ao.eval_replies.append((401, {"detail": "expired"}))
        status, body = self.inspect([{"role": "user", "content": "three"}])
        self.assertEqual((status, body["action"]), (200, "Allow"))
        self.assertEqual(len(self.ao.calls("runtime-token-exchange")), 2)
        self.assertEqual(self.ao.calls("/evaluation")[-1][1]["Authorization"], "Bearer tok-2")

    def test_bad_request_shapes(self):
        self.assertEqual(self.inspect([])[0], 400)
        self.assertEqual(self.inspect([{"role": "user", "content": ""}])[0], 400)


if __name__ == "__main__":
    unittest.main()
