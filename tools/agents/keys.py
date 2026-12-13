"""读取外部模型 API key（与 game/tools/card_art/generate_art.py 同源：opencode 的 auth.json）。不打印 key。"""
from __future__ import annotations

import json
from pathlib import Path

AUTH = Path.home() / ".local" / "share" / "opencode" / "auth.json"

_ORDER = {
    "deepseek": ("deepseek",),
    "minimax": ("minimax-cn", "minimax", "minimax-cn-coding-plan", "minimax-coding-plan"),
    "opencode-go": ("opencode-go",),
}


def key(provider: str) -> str:
    d = json.loads(AUTH.read_text(encoding="utf-8"))
    for name in _ORDER.get(provider, (provider,)):
        k = (d.get(name) or {}).get("key")
        if k:
            return k
    raise SystemExit(f"auth.json 里找不到 {provider} 的 key（{AUTH}）")
