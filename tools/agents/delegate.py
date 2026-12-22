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

记账: 每次调用追加一行到 <cycle>/usage.jsonl；<cycle> 取 --cycle 或环境变量 SHENTREE_CYCLE，
默认 docs/cycles/_adhoc。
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
ANSI = re.compile(r"\x1b\[[0-9;]*m")
THINK = re.compile(r"<think>.*?</think>\s*", re.S)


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
         max_tokens: int = 4096, cycle: str | None = None, tag: str = "", retries: int = 5) -> str:
    """调用一次模型，返回文本（已去掉 <think>）。"""
    prov, model = parse_target(target)
    cyc = cycle_dir(cycle)
    t0 = time.time()
    if prov == "opencode":
        is_pt = tag.startswith(("play:", "survey:"))
        cap = OPENCODE_PLAYTEST_CAP if is_pt else OPENCODE_CAP
        used = _opencode_used(cyc, is_pt)
        if used >= cap:
            raise RuntimeError(f"opencode 本轮{'试玩' if is_pt else ''}已用 {used} 次，达到上限 {cap}"
                               f"（设 {'OPENCODE_PLAYTEST_CAP' if is_pt else 'OPENCODE_CAP'} 可调）")
        prompt = "\n\n".join(f"[{m['role']}]\n{m['content']}" for m in messages)
        pf = cyc / f"_opencode_prompt_{int(t0)}_{os.getpid()}_{uuid.uuid4().hex[:6]}.md"
        pf.write_text(prompt, encoding="utf-8")
        exe = shutil.which("opencode") or "opencode"
        r = subprocess.run([exe, "run", "-m", model, "-f", str(pf), "--",
                            "按附件里的任务执行，直接给出结果。"],
                           capture_output=True, text=True, encoding="utf-8", stdin=subprocess.DEVNULL,
                           cwd=ROOT, timeout=1800)
        pf.unlink(missing_ok=True)
        if r.returncode != 0:
            raise RuntimeError(f"opencode 失败: {r.stderr[-800:]}")
        r = subprocess.CompletedProcess(r.args, 0, "\n".join(
            ln for ln in ANSI.sub("", r.stdout).splitlines() if not ln.startswith("> ")), "")
        text, usage = r.stdout, {}
    else:
        url, _ = ENDPOINTS[prov]
        body = {"model": model, "messages": messages, "temperature": temperature, "max_tokens": max_tokens}
        if json_mode:
            body["response_format"] = {"type": "json_object"}
        data = json.dumps(body).encode("utf-8")
        last = None
        for i in range(retries):
            try:
                req = urllib.request.Request(url, data=data, method="POST", headers={
                    "Authorization": f"Bearer {key(prov)}", "Content-Type": "application/json"})
                with urllib.request.urlopen(req, timeout=600) as resp:
                    r = json.loads(resp.read().decode("utf-8"))
                if "choices" not in r:
                    raise RuntimeError(f"返回异常: {str(r)[:400]}")
                text = r["choices"][0]["message"].get("content") or ""
                usage = r.get("usage", {})
                break
            except (urllib.error.URLError, RuntimeError, OSError, json.JSONDecodeError) as e:
                last = e
                time.sleep(min(30, 2 ** i))
        else:
            raise RuntimeError(f"{prov} 调用失败: {last}")
    text = THINK.sub("", text).strip()
    _log(cyc, {"t": time.strftime("%Y-%m-%dT%H:%M:%S"), "provider": prov, "model": model, "tag": tag,
               "secs": round(time.time() - t0, 1), "prompt_tokens": usage.get("prompt_tokens"),
               "completion_tokens": usage.get("completion_tokens")})
    return text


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
