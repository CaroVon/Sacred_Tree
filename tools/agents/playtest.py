"""体验官：让便宜模型扮演不同类型的人类玩家，通过 game/tools/play_harness.gd 真实地玩完一局，并填写体验问卷。

用法（仓库根目录）:
  python tools/agents/playtest.py --runs 4 --out docs/cycles/<轮次>/playtest
  python tools/agents/playtest.py --personas newbie,optimizer --max-steps 150 --model deepseek
  python tools/agents/playtest.py --runs 1 --max-steps 30 --out docs/cycles/_selftest/playtest   # 冒烟

每局产出 <out>/<人设>_<种子>.json（逐步日志 + 问卷），最后写 <out>/summary.md（汇总给 playtester agent / 总调度）。
--max-steps 控制成本：到上限就让玩家“放下手柄”，按目前体验填问卷。
"""
from __future__ import annotations

import argparse
import concurrent.futures as cf
import json
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from delegate import ROOT, chat  # noqa: E402

GODOT = ROOT / "tools" / "godot" / "Godot_v4.7.2-stable_win64_console.exe"

PERSONAS = {
    "newbie": "第一次玩卡牌肉鸽的休闲玩家。不爱读长说明，看到复杂的数字会犹豫；凭直觉和画面描述做选择，容易困惑，困惑时会直说。",
    "casual": "玩过《杀戮尖塔》《小丑牌》的普通玩家。追求爽感和成长感，讨厌重复无聊的操作，喜欢看到分数大爆发。",
    "optimizer": "数值党硬核玩家。会仔细比较每个选项的收益，试图找到最强流派和破坏平衡的组合；对不合理的数值、明显的最优解或陷阱选项非常敏感。",
    "explorer": "喜欢尝试新东西的玩家。会故意选没见过的牌、器物和事件选项，看机制有没有惊喜，关心多样性和重玩价值。",
    "impatient": "很没耐心的玩家。希望快速推进，讨厌每回合要思考太多选项；会记录哪些步骤让他觉得拖沓。",
}

PLAYER_SYS = """你在扮演一位真实的人类玩家，正在玩卡牌肉鸽游戏《神树》。你的玩家画像：{persona}

游戏规则（游戏内「规则」页原文）：
{rules}

每一步你会看到当前局面（JSON）、上一步发生的事件、可选操作列表。按你的画像真实地做选择——不要假装全知，也不要刻意乱选。
只输出一个 JSON 对象：{{"pick": 选项编号(从0开始的整数), "thought": "一两句第一人称内心独白：为什么这么选、此刻的感受（困惑/兴奋/无聊/紧张等）"}}"""

SURVEY = """你刚玩完（或中途放下）一局《神树》。你的玩家画像：{persona}
结局：{ending}
你一路上的内心独白（按时间顺序，节选）：
{thoughts}

请以这位玩家的身份写体验问卷，只输出 JSON：
{{"rating": 1到10的整数, "one_line": "一句话总评",
 "fun_moments": ["爽点…"], "boring_moments": ["无聊/拖沓的地方…"], "confusions": ["看不懂/不知道该怎么做的地方…"],
 "difficulty": "难度感受（太简单/合适/太难，以及在哪里卡住）",
 "balance_suspicions": ["觉得过强、过弱或数值不合理的牌/器物/机制…"],
 "bug_suspicions": ["疑似 bug 或文字描述与实际不符…"],
 "would_play_again": true/false, "top_suggestion": "最想让开发者改的一件事"}}"""


def _json_from(text: str) -> dict:
    a, b = text.find("{"), text.rfind("}")
    return json.loads(text[a:b + 1]) if a >= 0 and b > a else {}


def play_one(persona: str, seed: int, model: str, max_steps: int, out: Path, cycle: str | None) -> dict:
    proc = subprocess.Popen([str(GODOT), "--headless", "--path", str(ROOT / "game"), "-s", "tools/play_harness.gd",
                             "--", str(seed), "stdin"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, text=True, encoding="utf-8", bufsize=1)
    rules, log, thoughts, end = "", [], [], None
    sys_prompt = None
    recent: list[str] = []
    steps = 0
    bad = 0
    try:
        for line in proc.stdout:
            if line.startswith("@@RULES "):
                rules = json.loads(line[8:])["text"]
                sys_prompt = PLAYER_SYS.format(persona=PERSONAS[persona], rules=rules)
                continue
            if line.startswith("@@END "):
                end = json.loads(line[6:])
                break
            if not line.startswith("@@STATE "):
                continue
            st = json.loads(line[8:])
            opts = st["options"]
            if steps >= max_steps:
                proc.stdin.write("quit\n")
                proc.stdin.flush()
                continue
            steps += 1
            user = ("最近你的想法：\n" + "\n".join(recent[-6:]) + "\n\n" if recent else "") + \
                f"刚刚发生：{json.dumps(st['events'], ensure_ascii=False)}\n\n当前局面：{json.dumps(st['state'], ensure_ascii=False)}\n\n可选操作：\n" + \
                "\n".join(f"{i}. {o}" for i, o in enumerate(opts))
            pick, thought, ok = len(opts) - 1, "", False
            for attempt in range(3):
                try:
                    r = _json_from(chat(model, [{"role": "system", "content": sys_prompt}, {"role": "user", "content": user}],
                                        json_mode=not model.startswith("opencode"), temperature=0.8, max_tokens=800,
                                        cycle=cycle, tag=f"play:{persona}"))
                    pick = max(0, min(int(r["pick"]), len(opts) - 1))
                    thought = str(r.get("thought", ""))
                    ok = True
                    break
                except Exception:  # noqa: BLE001
                    continue
            if not ok:
                bad += 1  # 不写进独白，免得玩家把调用失败当成游戏 bug
            proc.stdin.write(f"{pick}\n")
            proc.stdin.flush()
            stage = st["state"].get("season", st["state"].get("phase", ""))
            if ok:
                recent.append(f"[{stage}] {thought}")
                thoughts.append(f"[{stage}] 选「{opts[pick][:60]}」— {thought}")
            log.append({"step": st["step"], "state": st["state"], "events": st["events"], "n_options": len(opts),
                        "pick": pick, "picked": opts[pick], "thought": thought})
    finally:
        try:
            proc.stdin.close()
        except OSError:
            pass
        proc.wait(timeout=60)

    if end is None:
        ending = "游戏进程异常退出（可能是 bug！）"
    elif end.get("quit"):
        ending = f"玩到第{end['year']}年第{end['season']}季时到达体验步数上限，放下手柄"
    elif end.get("won"):
        ending = "三年全部通关，胜利"
    else:
        ending = f"第{end['year']}年第{end['season']}季失败：{end.get('loss_reason', '')}"
    sample = thoughts if len(thoughts) <= 80 else thoughts[:30] + ["……"] + thoughts[-50:]
    survey = _json_from(chat(model, [{"role": "user", "content": SURVEY.format(
        persona=PERSONAS[persona], ending=ending, thoughts="\n".join(sample))}],
        json_mode=not model.startswith("opencode"), temperature=0.6, max_tokens=2000, cycle=cycle, tag=f"survey:{persona}"))
    rec = {"persona": persona, "seed": seed, "model": model, "steps": steps, "call_failures": bad,
           "ending": ending, "end": end, "survey": survey, "log": log}
    (out / f"{persona}_{seed}.json").write_text(json.dumps(rec, ensure_ascii=False, indent=1), encoding="utf-8")
    return rec


def summarize(recs: list[dict], out: Path) -> None:
    L = ["# 模拟试玩汇总", "", f"共 {len(recs)} 局。", "", "| 人设 | 种子 | 步数 | 结局 | 评分 | 一句话 |", "|---|---|---|---|---|---|"]
    for r in recs:
        s = r["survey"]
        L.append(f"| {r['persona']} | {r['seed']} | {r['steps']} | {r['ending'][:40]} | {s.get('rating', '?')} | {s.get('one_line', '')} |")
    for key, title in [("fun_moments", "爽点"), ("boring_moments", "无聊/拖沓"), ("confusions", "困惑"),
                       ("balance_suspicions", "平衡疑点"), ("bug_suspicions", "疑似 bug"), ("top_suggestion", "最想改的一件事"),
                       ("difficulty", "难度感受")]:
        L += ["", f"## {title}"]
        for r in recs:
            v = r["survey"].get(key)
            for item in (v if isinstance(v, list) else [v] if v else []):
                L.append(f"- [{r['persona']}] {item}")
    (out / "summary.md").write_text("\n".join(L) + "\n", encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--personas", default=",".join(PERSONAS))
    ap.add_argument("--runs", type=int, default=0, help="总局数（默认每个人设一局）")
    ap.add_argument("--seed", type=int, default=int(time.time()) % 100000)
    ap.add_argument("--model", default="deepseek", help="deepseek / deepseek:deepseek-v4-pro / minimax / opencode:<model>")
    ap.add_argument("--max-steps", type=int, default=250)
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--out", default=str(ROOT / "docs" / "cycles" / "_adhoc" / "playtest"))
    ap.add_argument("--cycle")
    a = ap.parse_args()
    ps = [p for p in a.personas.split(",") if p in PERSONAS]
    n = a.runs or len(ps)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    jobs = [(ps[i % len(ps)], a.seed + i) for i in range(n)]
    recs = []
    with cf.ThreadPoolExecutor(a.jobs) as ex:
        futs = {ex.submit(play_one, p, sd, a.model, a.max_steps, out, a.cycle): (p, sd) for p, sd in jobs}
        for f in cf.as_completed(futs):
            p, sd = futs[f]
            try:
                r = f.result()
                recs.append(r)
                print(f"{p}#{sd}: {r['steps']} 步，{r['ending']}，评分 {r['survey'].get('rating')}", flush=True)
            except Exception as e:  # noqa: BLE001
                print(f"{p}#{sd}: 失败 {e}", flush=True)
    summarize(recs, out)
    print(f"汇总：{out / 'summary.md'}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
