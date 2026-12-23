"""把任务外包给非 Claude 模型，并记账。

用法（仓库根目录）:
  python tools/agents/delegate.py --to deepseek --task task.md --files game/core/rules.gd --out out.md
  python tools/agents/delegate.py --to deepseek:deepseek-v4-pro --task "一句话任务"
  python tools/agents/delegate.py --to minimax:MiniMax-M4 --task task.md
  python tools/agents/delegate.py --to opencode:opencode-go/kimi-k3 --task task.md   # 受每轮次数上限约束
  python tools/agents/delegate.py --ping                                            # 三家各打一次招呼

提供方与默认模型:
  deepseek  -> deepseek-flash（打补丁/轻推理）；重一点用 deepseek-v4-pro
  minimax   -> MiniMax-M4（主要用于生图，文本作补充）
  opencode  -> 走 `opencode run`，默认 opencode-go/kimi-k3；每轮上限 OPENCODE_CAP（默认 15 次）

记账: 每次真实请求（含重试、含失败）追加一行到 <cycle>/usage.jsonl（字段 ok/error 标明成败）；
<cycle> 取 --cycle 或环境变量 SHENTREE_CYCLE，默认 docs/cycles/_adhoc。opencode 上限按行数计，失败的请求也算。
出错分两类: 402/401/余额不足/上限已满 抛 QuotaError（不重试，调用方应立即停下）；
连接重置/超时/5xx 按 retries 有限次重试，指数退避（BACKOFF_BASE * 2^i 秒）。
也可作库使用: from delegate import chat
"""
from __future__ import annotations

import argparse
import json
import os
import uuid
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from http.client import HTTPException
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from keys import key  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ENDPOINTS = {
    "deepseek": ("https://api.deepseek.com/chat/completions", "deepseek-flash"),
    "minimax": ("https://api.minimaxi.com/v1/chat/completions", "MiniMax-M4"),
}
OPENCODE_DEFAULT = "opencode-go/kimi-k3"
OPENCODE_CAP = int(os.environ.get("OPENCODE_CAP", "15"))
# 模拟试玩（tag 以 play:/survey: 开头）单独计数：一局要上百次调用，不占第二意见的 15 次（2026-12 用户同意试玩改用 opencode）
OPENCODE_PLAYTEST_CAP = int(os.environ.get("OPENCODE_PLAYTEST_CAP", "800"))
PLAYTEST_TAGS = ('"tag": "play:', '"tag": "survey:')
BACKOFF_BASE = 1.0       # 重试退避基数（秒），测试里调小
# opencode 失败时 stderr 里的关键词：额度/鉴权类不重试，连接类有限次重试
QUOTA_RE = re.compile(r"insufficient[ _]balance|payment required|unauthorized|invalid[ _]api[ _]key|"
                      r"quota|余额不足|欠费|\b40[12]\b", re.I)
TRANSIENT_RE = re.compile(r"econnreset|connection reset|socket hang up|etimedout|timed out|fetch failed|"
                          r"econnrefused|\b50[234]\b|\b429\b", re.I)
ANSI = re.compile(r"\x1b\[[0-9;]*m")
THINK = re.compile(r"<think>.*?</think>\s*", re.S)


class QuotaError(RuntimeError):
    """没有额度或鉴权失败（402/401/余额不足），或本轮调用上限已满：重试没用，调用方应立即停下并提示。"""


class TransientError(RuntimeError):
    """连接重置、超时、5xx 这类可以重试的错误。"""


def cycle_dir(explicit: str | None = None) -> Path:
    d = Path(explicit or os.environ.get("SHENTREE_CYCLE") or ROOT / "docs" / "cycles" / "_adhoc")
    if not d.is_absolute():
        d = ROOT / d
    d.mkdir(parents=True, exist_ok=True)
    return d


def _log(cycle: Path, rec: dict) -> None:
    with (cycle / "usage.jsonl").open("a", encoding="utf-8") as f:
        f.write(json.dumps(rec, ensure_ascii=False) + "\n")


def _opencode_used(cycle: Path, playtest: bool = False) -> int:
    p = cycle / "usage.jsonl"
    if not p.exists():
        return 0
    return sum(1 for line in p.read_text(encoding="utf-8").splitlines()
               if '"provider": "opencode"' in line and any(t in line for t in PLAYTEST_TAGS) == playtest)


def parse_target(t: str) -> tuple[str, str]:
    prov, _, model = t.partition(":")
    if prov == "opencode":
        return prov, model or OPENCODE_DEFAULT
    if prov not in ENDPOINTS:
        raise SystemExit(f"未知提供方 {prov}（deepseek / minimax / opencode）")
    return prov, model or ENDPOINTS[prov][1]


def chat(target: str, messages: list[dict], *, json_mode: bool = False, temperature: float = 0.7,
         max_tokens: int = 4096, cycle: str | None = None, tag: str = "", retries: int = 5,
         timeout: float | None = None) -> str:
    """调用一次模型，返回文本（已去掉 <think>）。retries 是总尝试次数（含第一次）；
    额度/鉴权问题抛 QuotaError（不重试），其余重试用完抛 RuntimeError。"""
    prov, model = parse_target(target)
    cyc = cycle_dir(cycle)
    is_pt = tag.startswith(("play:", "survey:"))
    last: Exception | None = None
    for i in range(max(1, retries)):
        if i:
            time.sleep(min(30.0, BACKOFF_BASE * 2 ** (i - 1)))
        if prov == "opencode":
            cap = OPENCODE_PLAYTEST_CAP if is_pt else OPENCODE_CAP
            used = _opencode_used(cyc, is_pt)
            if used >= cap:
                raise QuotaError(f"opencode 本轮{'试玩' if is_pt else ''}已用 {used} 次，达到上限 {cap}"
                                 f"（设 {'OPENCODE_PLAYTEST_CAP' if is_pt else 'OPENCODE_CAP'} 可调）")
        t0 = time.time()
        rec = {"t": time.strftime("%Y-%m-%dT%H:%M:%S"), "provider": prov, "model": model, "tag": tag}
        try:
            if prov == "opencode":
                text, usage = _opencode_once(model, messages, cyc, timeout or 1800)
            else:
                text, usage = _http_once(prov, model, messages, json_mode, temperature, max_tokens, timeout or 600)
        except RuntimeError as e:  # 失败的请求也记账（opencode 上限按行数计，防止悄悄吃额度）
            last = e
            _log(cyc, {**rec, "secs": round(time.time() - t0, 1), "prompt_tokens": None,
                       "completion_tokens": None, "ok": False, "error": str(e)[:200]})
            if isinstance(e, TransientError):
                continue
            raise
        _log(cyc, {**rec, "secs": round(time.time() - t0, 1), "prompt_tokens": usage.get("prompt_tokens"),
                   "completion_tokens": usage.get("completion_tokens"), "ok": True})
        break
    else:
        raise RuntimeError(f"{prov} 调用失败（试了 {max(1, retries)} 次）: {last}")
    return THINK.sub("", text).strip()


def _opencode_once(model: str, messages: list[dict], cyc: Path, timeout: float) -> tuple[str, dict]:
    prompt = "\n\n".join(f"[{m['role']}]\n{m['content']}" for m in messages)
    pf = cyc / f"_opencode_prompt_{int(time.time())}_{os.getpid()}_{uuid.uuid4().hex[:6]}.md"
    pf.write_text(prompt, encoding="utf-8")
    exe = os.environ.get("SHENTREE_OPENCODE_BIN") or shutil.which("opencode") or "opencode"
    try:
        r = subprocess.run([exe, "run", "-m", model, "-f", str(pf), "--", "按附件里的任务执行，直接给出结果。"],
                           capture_output=True, text=True, encoding="utf-8", errors="replace",
                           stdin=subprocess.DEVNULL, cwd=ROOT, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise TransientError(f"opencode 超时（{timeout:.0f} 秒）") from None
    finally:
        pf.unlink(missing_ok=True)
    if r.returncode != 0:
        err = ANSI.sub("", (r.stderr or "") + "\n" + (r.stdout or "")).strip()[-800:]
        if QUOTA_RE.search(err):
            raise QuotaError(f"opencode {model} 额度/鉴权失败: {err[-300:]}")
        if TRANSIENT_RE.search(err):
            raise TransientError(f"opencode 连接错误: {err[-300:]}")
        raise RuntimeError(f"opencode 失败: {err}")
    text = "\n".join(ln for ln in ANSI.sub("", r.stdout).splitlines() if not ln.startswith("> "))
    return text, {}


def _http_once(prov: str, model: str, messages: list[dict], json_mode: bool, temperature: float,
               max_tokens: int, timeout: float) -> tuple[str, dict]:
    url, _ = ENDPOINTS[prov]
    body = {"model": model, "messages": messages, "temperature": temperature, "max_tokens": max_tokens}
    if json_mode:
        body["response_format"] = {"type": "json_object"}
    req = urllib.request.Request(url, data=json.dumps(body).encode("utf-8"), method="POST", headers={
        "Authorization": f"Bearer {key(prov)}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            r = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        detail = ""
        try:
            detail = e.read().decode("utf-8", "replace")[:300]
        except Exception:  # noqa: BLE001
            pass
        if e.code in (401, 402, 403):
            raise QuotaError(f"{prov} HTTP {e.code}（{'余额不足' if e.code == 402 else '鉴权失败'}）: {detail}") from None
        raise TransientError(f"{prov} HTTP {e.code}: {detail}") from None
    except (urllib.error.URLError, HTTPException, OSError, json.JSONDecodeError) as e:
        raise TransientError(f"{prov} 连接错误: {type(e).__name__}: {e}") from None
    if "choices" not in r:
        raise TransientError(f"{prov} 返回异常: {str(r)[:400]}")
    return r["choices"][0]["message"].get("content") or "", r.get("usage", {})


def _read_task(s: str) -> str:
    p = Path(s)
    return p.read_text(encoding="utf-8") if p.exists() else s


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--to", default="deepseek")
    ap.add_argument("--task", help="任务文件路径或直接文本")
    ap.add_argument("--system", help="系统提示文件或文本")
    ap.add_argument("--files", nargs="*", default=[], help="附带的上下文文件")
    ap.add_argument("--out", help="输出文件（默认打印）")
    ap.add_argument("--json", action="store_true", help="要求 JSON 输出（deepseek/minimax）")
    ap.add_argument("--cycle")
    ap.add_argument("--tag", default="")
    ap.add_argument("--ping", action="store_true")
    a = ap.parse_args()

    if a.ping:
        for t in ("deepseek", "minimax", "opencode:opencode-go/deepseek-v4.1-flash"):
            try:
                out = chat(t, [{"role": "user", "content": "只回复两个字：在线"}], max_tokens=4000, cycle=a.cycle, tag="ping")
                print(f"{t}: OK {out[:40]!r}")
            except Exception as e:  # noqa: BLE001
                print(f"{t}: FAIL {e}")
        return
    if not a.task:
        ap.error("需要 --task")
    sys_prompt = _read_task(a.system) if a.system else (
        "你是神树（Godot 4 GDScript 卡牌肉鸽）项目的助手。严格按任务要求输出；改代码时输出统一 diff 或完整替换片段，不要多余解释。")
    ctx = []
    for f in a.files:
        p = ROOT / f if not Path(f).is_absolute() else Path(f)
        ctx.append(f"=== {f} ===\n{p.read_text(encoding='utf-8')}")
    user = _read_task(a.task) + ("\n\n# 上下文文件\n" + "\n\n".join(ctx) if ctx else "")
    out = chat(a.to, [{"role": "system", "content": sys_prompt}, {"role": "user", "content": user}],
               json_mode=a.json, cycle=a.cycle, tag=a.tag)
    if a.out:
        Path(a.out).parent.mkdir(parents=True, exist_ok=True)
        Path(a.out).write_text(out, encoding="utf-8")
        print(f"已写入 {a.out}（{len(out)} 字）")
    else:
        sys.stdout.reconfigure(encoding="utf-8")
        print(out)


if __name__ == "__main__":
    main()
