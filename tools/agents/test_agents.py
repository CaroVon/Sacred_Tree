"""tools/agents 的离线测试：模拟 402/401/连接重置/上限已满，不依赖真实欠费、不花额度。

用法（仓库根目录）: python tools/agents/test_agents.py
"""
from __future__ import annotations

import io
import json
import os
import socket
import struct
import sys
import tempfile
import threading
import time
import unittest
from contextlib import redirect_stderr, redirect_stdout
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import delegate  # noqa: E402
import playtest  # noqa: E402

OK_BODY = json.dumps({"choices": [{"message": {"content": "在线"}}],
                      "usage": {"prompt_tokens": 7, "completion_tokens": 2}}).encode("utf-8")


class FakeApi:
    """本地假 API：按脚本依次回应（数字=HTTP 状态码，"reset"=直接 RST 断开，"ok"=正常回答）。"""

    def __init__(self, script: list):
        self.script = list(script)
        self.hits = 0
        api = self

        class H(BaseHTTPRequestHandler):
            def log_message(self, *a):  # noqa: D401
                pass

            def do_POST(self):  # noqa: N802
                self.rfile.read(int(self.headers.get("Content-Length", 0)))
                api.hits += 1
                act = api.script.pop(0) if api.script else "ok"
                if act == "reset":
                    self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
                    self.connection.close()
                    self.close_connection = True
                    return
                code, body = (200, OK_BODY) if act == "ok" else (act, json.dumps(
                    {"error": {"message": "Insufficient Balance", "type": "insufficient_balance_error"}}).encode())
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def finish(self):
                try:
                    super().finish()
                except OSError:
                    pass

        self.srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.url = f"http://127.0.0.1:{self.srv.server_address[1]}/chat/completions"
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()

    def close(self):
        self.srv.shutdown()
        self.srv.server_close()


def _usage(cyc: Path) -> list[dict]:
    p = cyc / "usage.jsonl"
    return [json.loads(x) for x in p.read_text(encoding="utf-8").splitlines()] if p.exists() else []


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.cyc = self.dir / "cycle"
        self.out = self.dir / "playtest"
        self.patches = [mock.patch.object(delegate, "key", lambda prov: "test-key"),
                        mock.patch.object(delegate, "BACKOFF_BASE", 0.05)]
        for p in self.patches:
            p.start()
        playtest.STOP.clear()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def use_api(self, script: list) -> FakeApi:
        api = FakeApi(script)
        self.addCleanup(api.close)
        p = mock.patch.dict(delegate.ENDPOINTS, {"deepseek": (api.url, "deepseek-flash")})
        p.start()
        self.addCleanup(p.stop)
        return api

    def fake_opencode(self, stderr_line: str, rc: int = 1) -> Path:
        """假 opencode：每次被调用往 calls.txt 记一行，然后输出给定错误。"""
        d = self.dir / "oc"
        d.mkdir(exist_ok=True)
        if os.name == "nt":
            exe = d / "opencode.cmd"
            exe.write_text(f'@echo off\r\necho x>>"%~dp0calls.txt"\r\necho Error: {stderr_line} 1>&2\r\nexit /b {rc}\r\n',
                           encoding="utf-8")
        else:
            exe = d / "opencode"
            exe.write_text(f'#!/bin/sh\necho x >> "$(dirname "$0")/calls.txt"\necho "Error: {stderr_line}" >&2\nexit {rc}\n')
            exe.chmod(0o755)
        p = mock.patch.dict(os.environ, {"SHENTREE_OPENCODE_BIN": str(exe)})
        p.start()
        self.addCleanup(p.stop)
        return d / "calls.txt"

    def run_playtest(self, *args: str) -> tuple[int, float, str]:
        argv = ["playtest.py", "--runs", "1", "--out", str(self.out), "--cycle", str(self.cyc), *args]
        err, t0 = io.StringIO(), time.time()
        with mock.patch.object(sys, "argv", argv), redirect_stderr(err), redirect_stdout(io.StringIO()):
            with self.assertRaises(SystemExit) as cm:
                playtest.main()
        return cm.exception.code, time.time() - t0, err.getvalue()


class TestPreflight(Base):
    def test_http_402_exits_fast_nonzero(self):
        api = self.use_api([402])
        code, secs, err = self.run_playtest("--model", "deepseek")
        self.assertEqual(code, 2)
        self.assertLess(secs, 10)
        self.assertIn("402", err)
        self.assertIn("充值", err)
        self.assertEqual(api.hits, 1, "402 不应重试")
        u = _usage(self.cyc)
        self.assertEqual(len(u), 1)
        self.assertEqual((u[0]["provider"], u[0]["tag"], u[0]["ok"]), ("deepseek", "play:preflight", False))
        self.assertIn("402", u[0]["error"])
        self.assertIn("预检失败", (self.out / "summary.md").read_text(encoding="utf-8"))
        self.assertEqual(list(self.out.glob("*_*.json")), [], "预检失败时不应开局")

    def test_http_401_exits_nonzero(self):
        api = self.use_api([401])
        code, secs, _ = self.run_playtest("--model", "deepseek")
        self.assertEqual(code, 2)
        self.assertEqual(api.hits, 1)

    def test_opencode_insufficient_balance_counts_toward_playtest_cap(self):
        calls = self.fake_opencode("Insufficient Balance (request_id: 5d925e7e-fcca)")
        code, secs, err = self.run_playtest("--model", "opencode:opencode-go/deepseek-v4.1-flash")
        self.assertEqual(code, 2)
        self.assertLess(secs, 10)
        self.assertIn("Insufficient Balance", err)
        self.assertEqual(len(calls.read_text().splitlines()), 1)
        u = _usage(self.cyc)
        self.assertEqual(len(u), 1)
        self.assertEqual((u[0]["provider"], u[0]["tag"], u[0]["ok"]), ("opencode", "play:preflight", False))
        self.assertEqual(delegate._opencode_used(self.cyc, True), 1, "预检计入试玩上限")
        self.assertEqual(delegate._opencode_used(self.cyc, False), 0, "不占第二意见的上限")

    def test_opencode_cap_full_exits_without_calling(self):
        calls = self.fake_opencode("should not run")
        self.cyc.mkdir(parents=True)
        line = json.dumps({"provider": "opencode", "model": "m", "tag": "play:newbie"}, ensure_ascii=False)
        (self.cyc / "usage.jsonl").write_text((line + "\n") * 3, encoding="utf-8")
        with mock.patch.object(delegate, "OPENCODE_PLAYTEST_CAP", 3):
            code, secs, err = self.run_playtest("--model", "opencode:opencode-go/deepseek-v4.1-flash")
        self.assertEqual(code, 2)
        self.assertLess(secs, 10)
        self.assertIn("上限", err)
        self.assertFalse(calls.exists(), "上限已满时不应再调用 opencode")
        self.assertEqual(len(_usage(self.cyc)), 3, "没发出的请求不记账")

    def test_second_opinion_cap_does_not_block_playtest(self):
        """非试玩的 15 次上限已满，不影响试玩预检（单独计数）。"""
        calls = self.fake_opencode("Insufficient Balance")
        self.cyc.mkdir(parents=True)
        line = json.dumps({"provider": "opencode", "model": "m", "tag": "critique"}, ensure_ascii=False)
        (self.cyc / "usage.jsonl").write_text((line + "\n") * 15, encoding="utf-8")
        code, _, err = self.run_playtest("--model", "opencode:x/y")
        self.assertEqual(code, 2)
        self.assertTrue(calls.exists(), "第二意见上限满了，试玩预检仍应真正发出请求")
        self.assertNotIn("达到上限", err)


class TestRetry(Base):
    def test_connection_reset_retries_then_succeeds(self):
        api = self.use_api(["reset", "reset", "ok"])
        out = delegate.chat("deepseek", [{"role": "user", "content": "hi"}], cycle=str(self.cyc), tag="play:t",
                            retries=playtest.CONN_RETRIES + 1)
        self.assertEqual(out, "在线")
        self.assertEqual(api.hits, 3)
        u = _usage(self.cyc)
        self.assertEqual([r["ok"] for r in u], [False, False, True])
        self.assertEqual(u[-1]["prompt_tokens"], 7)

    def test_connection_reset_gives_up_after_limited_retries(self):
        api = self.use_api(["reset"] * 10)
        with self.assertRaises(RuntimeError) as cm:
            delegate.chat("deepseek", [{"role": "user", "content": "hi"}], cycle=str(self.cyc), retries=3)
        self.assertNotIsInstance(cm.exception, delegate.QuotaError)
        self.assertEqual(api.hits, 3)

    def test_backoff_is_exponential(self):
        self.use_api(["reset"] * 10)
        sleeps = []
        with mock.patch.object(delegate.time, "sleep", sleeps.append), self.assertRaises(RuntimeError):
            delegate.chat("deepseek", [{"role": "user", "content": "hi"}], cycle=str(self.cyc), retries=4)
        self.assertEqual(sleeps, [0.05, 0.1, 0.2])

    def test_opencode_reset_retries_and_logs_each_attempt(self):
        calls = self.fake_opencode("read ECONNRESET")
        with self.assertRaises(RuntimeError):
            delegate.chat("opencode:x/y", [{"role": "user", "content": "hi"}], cycle=str(self.cyc), tag="play:t",
                          retries=3)
        self.assertEqual(len(calls.read_text().splitlines()), 3)
        self.assertEqual(delegate._opencode_used(self.cyc, True), 3, "每次真实请求都计入上限")

    def test_request_id_digits_not_mistaken_for_402(self):
        self.assertIsNone(delegate.QUOTA_RE.search("Unexpected server error ref err_db437578 id 14025"))
        self.assertIsNotNone(delegate.QUOTA_RE.search("HTTP 402 Payment"))


class TestMidRun(Base):
    def test_quota_error_mid_run_is_not_swallowed(self):
        def boom(*a, **kw):
            raise delegate.QuotaError("HTTP 402")
        with self.assertRaises(delegate.QuotaError):
            playtest._ask_pick(boom, "deepseek", "sys", "user", 3, None, "play:t", lambda m: None)

    def test_other_errors_still_skip_the_step(self):
        def boom(*a, **kw):
            raise RuntimeError("网络抖了")
        pick, _, how, _ = playtest._ask_pick(boom, "deepseek", "sys", "user", 3, None, "play:t", lambda m: None)
        self.assertIsNone(pick)
        self.assertEqual(how, "skipped")


if __name__ == "__main__":
    unittest.main(verbosity=2)
