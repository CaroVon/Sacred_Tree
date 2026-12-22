"""体验官：让便宜模型扮演不同类型的人类玩家，通过 game/tools/play_harness.gd 真实地玩完一局，并填写体验问卷。

用法（仓库根目录）:
  python tools/agents/playtest.py --runs 4 --out docs/cycles/<轮次>/playtest
  python tools/agents/playtest.py --personas newbie,optimizer --max-steps 150 --model deepseek
  python tools/agents/playtest.py --runs 1 --max-steps 30 --out docs/cycles/_selftest/playtest   # 冒烟
  python tools/agents/playtest.py --runs 1 --max-steps 30 --mock-bad-json --out <临时目录>      # 离线验收重试/降级

每局产出 <out>/<人设>_<种子>.json（逐步日志 + 问卷），最后写 <out>/summary.md（汇总给 playtester agent / 总调度）。
--max-steps 控制成本：到上限就让玩家“放下手柄”，按目前体验填问卷。
单步回复解析失败：带错误提示重试 2 次 → 正则抽 pick → 仍失败就跳过该步（选最后一项），不丢整局。
问卷解析失败同样重试，仍失败降级为原文。call_failures（被跳过的步数）≥3 的局记 invalid:true，
汇总里剔除并注明原因；summary.md 无论如何都会写出。

额度预检：开跑前先发一个最小请求（tag play:preflight，计入试玩上限 OPENCODE_PLAYTEST_CAP / 记进 usage.jsonl）。
碰到 402/401/余额不足或上限已满，立即以退出码 2 退出并提示充值或换 --model；其他预检失败退出码 3。
连接重置/超时每次调用最多重试 CONN_RETRIES 次（指数退避）。对局中途碰到额度问题，所有局立即停下并记为无效。
"""
from __future__ import annotations

import argparse
import concurrent.futures as cf
import json
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from delegate import ROOT, QuotaError, chat  # noqa: E402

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


INVALID_FAILURES = 3      # 一局里有这么多步最终没拿到模型的选择（只能跳过），整局记为无效，不进汇总
STEP_RETRIES = 2          # 单步解析失败后，带错误提示再问几次
CONN_RETRIES = 2          # 连接重置/超时：每次调用再试几次（指数退避）
PREFLIGHT_TIMEOUT = 120   # 预检单次请求的超时（秒）；opencode 冷启动要几秒
STOP = threading.Event()  # 任何一局碰到额度问题就置位，其余局在下一步停下

RETRY_HINT = ("你上一条回复无法解析：{err}。请只输出一个 JSON 对象，不要任何多余文字、不要代码块，"
              "形如 {{\"pick\": 0, \"thought\": \"…\"}}，pick 必须是 0 到 {n_max} 之间的整数。")
SURVEY_RETRY_HINT = "你上一条回复无法解析：{err}。请只输出一个完整的 JSON 对象，不要任何多余文字。"


def _json_from(text: str) -> dict:
    """从回复里抠出第一个 { 到最后一个 } 解析成 dict；失败抛 ValueError（带原因）。"""
    a, b = text.find("{"), text.rfind("}")
    if a < 0 or b <= a:
        raise ValueError("回复里没有完整的 JSON 对象")
    try:
        v = json.loads(text[a:b + 1])
    except json.JSONDecodeError as e:
        raise ValueError(f"JSON 语法错误：{e.msg}（第 {e.pos} 个字符）") from None
    if not isinstance(v, dict):
        raise ValueError("顶层不是 JSON 对象")
    return v


def _pick_from(text: str, n: int) -> tuple[int, str]:
    r = _json_from(text)
    if "pick" not in r:
        raise ValueError("缺少 pick 字段")
    try:
        pick = int(r["pick"])
    except (TypeError, ValueError):
        raise ValueError(f"pick 不是整数：{r['pick']!r}") from None
    if not 0 <= pick < n:
        raise ValueError(f"pick={pick} 超出范围 0..{n - 1}")
    return pick, str(r.get("thought", ""))


_RE_PICK = re.compile(r"""["']?pick["']?\s*[:：=]\s*["']?(-?\d+)""", re.I)
_RE_THOUGHT = re.compile(r"""["']?thought["']?\s*[:：=]\s*["“]([^"”\n]*)""", re.I)


def _regex_pick(texts: list[str], n: int) -> tuple[int, str] | None:
    """JSON 解析全失败时的降级：用正则在各次回复里找 "pick": N（越新的回复越优先）。"""
    for t in reversed(texts):
        m = _RE_PICK.search(t or "")
        if m and 0 <= int(m.group(1)) < n:
            th = _RE_THOUGHT.search(t)
            return int(m.group(1)), (th.group(1).strip() if th else "")
    return None


class MockBadJson:
    """--mock-bad-json：用固定的坏回复替换模型输出，离线验收重试/降级路径，不消耗额度。
    每步按「第几次被问」%3 轮换三种情形：
      1：先回截断的 JSON，重试时回合法 JSON  → 走「带提示重试」成功
      2：三次都回坏 JSON，但里面能看到 "pick": 0  → 走「正则降级」
      0：三次都回乱码  → 跳过该步（计 call_failures，局数够长就会被记为无效局）
    问卷：先回坏 JSON，重试时回合法 JSON。"""

    def __init__(self) -> None:
        self.calls = 0

    def __call__(self, model: str, messages: list[dict], **kw) -> str:
        retry = messages[-1]["content"].startswith("你上一条回复无法解析")
        if kw.get("tag", "").startswith("survey:"):
            return ('{"rating": 5, "one_line": "离线 mock 问卷", "difficulty": "合适", "would_play_again": true}'
                    if retry else '好的，这是我的问卷：{"rating": 5, "one_line": "没写完')
        if not retry:
            self.calls += 1
        case = self.calls % 3
        if case == 1:
            return '{"pick": 0, "thought": "mock：重试后给出了合法 JSON"}' if retry else '{"pick": 0, "thought": "mock：截断'
        if case == 2:
            return '我选这个吧 "pick": 0, "thought": "mock：正则降级抽出的 pick" ……（忘了括号）'
        return "嗯……让我想想，这一步好难选。"


def _ask_pick(chat_fn, model: str, sys_prompt: str, user: str, n: int, cycle: str | None, tag: str,
              say) -> tuple[int | None, str, str, int]:
    """问一步。返回 (pick 或 None, thought, 解析方式 ok/retry/regex/skipped, 回复条数)。"""
    msgs = [{"role": "system", "content": sys_prompt}, {"role": "user", "content": user}]
    replies: list[str] = []
    for attempt in range(STEP_RETRIES + 1):
        try:
            text = chat_fn(model, msgs, json_mode=not model.startswith("opencode"), temperature=0.8, max_tokens=800,
                           cycle=cycle, tag=tag, retries=CONN_RETRIES + 1)
        except QuotaError:
            raise  # 没额度了：整局（以及其他局）都停下，别一步步空转
        except Exception as e:  # noqa: BLE001  调用本身失败（chat 内部已重试过网络错误），不再追问
            say(f"模型调用失败（{type(e).__name__}: {str(e)[:120]}）")
            break
        replies.append(text or "")
        try:
            pick, thought = _pick_from(text or "", n)
            if attempt:
                say(f"第 {attempt} 次重试后解析成功")
            return pick, thought, ("retry" if attempt else "ok"), attempt + 1
        except ValueError as e:
            if attempt < STEP_RETRIES:
                say(f"解析失败（{e}），带错误提示重试 {attempt + 1}/{STEP_RETRIES}")
                msgs = msgs[:2] + [{"role": "assistant", "content": (text or "")[:1500]},
                                   {"role": "user", "content": RETRY_HINT.format(err=e, n_max=n - 1)}]
            else:
                say(f"解析失败（{e}），重试已用完")
    rp = _regex_pick(replies, n)
    if rp is not None:
        say(f"正则降级：抽到 pick={rp[0]}")
        return rp[0], rp[1], "regex", len(replies)
    say("正则也抽不到 pick，跳过该步（选最后一项：结束回合/跳过/离开）")
    return None, "", "skipped", len(replies)


def _ask_survey(chat_fn, model: str, prompt: str, cycle: str | None, tag: str, say) -> tuple[dict, str]:
    """问卷：解析失败带提示重试，仍失败降级为只含原文的问卷，绝不抛异常。返回 (问卷, 解析方式)。"""
    msgs = [{"role": "user", "content": prompt}]
    text = ""
    for attempt in range(STEP_RETRIES + 1):
        try:
            text = chat_fn(model, msgs, json_mode=not model.startswith("opencode"), temperature=0.6, max_tokens=2000,
                           cycle=cycle, tag=tag, retries=CONN_RETRIES + 1) or ""
        except Exception as e:  # noqa: BLE001
            say(f"问卷调用失败（{type(e).__name__}: {str(e)[:120]}）")
            break
        try:
            v = _json_from(text)
            if attempt:
                say(f"问卷第 {attempt} 次重试后解析成功")
            return v, ("retry" if attempt else "ok")
        except ValueError as e:
            if attempt < STEP_RETRIES:
                say(f"问卷解析失败（{e}），带错误提示重试 {attempt + 1}/{STEP_RETRIES}")
                msgs = [msgs[0], {"role": "assistant", "content": text[:3000]},
                        {"role": "user", "content": SURVEY_RETRY_HINT.format(err=e)}]
            else:
                say(f"问卷解析失败（{e}），重试已用完，降级为原文")
    m = re.search(r'"rating"\s*:\s*(\d+)', text)
    return {"rating": int(m.group(1)) if m else None, "one_line": "（问卷解析失败，见 raw 原文节选）",
            "raw": text[:2000]}, "degraded"


def play_one(persona: str, seed: int, model: str, max_steps: int, out: Path, cycle: str | None,
             mock: bool = False) -> dict:
    """玩一局。任何情况下都写出 <人设>_<种子>.json（出异常也写，记为无效局）。"""
    try:
        return _play_one(persona, seed, model, max_steps, out, cycle, mock)
    except QuotaError as e:
        STOP.set()
        rec = {"persona": persona, "seed": seed, "model": model, "steps": 0, "call_failures": None,
               "ending": f"额度/鉴权问题，中止：{e}", "end": None, "survey": {}, "log": [], "invalid": True,
               "invalid_reason": f"额度/鉴权问题，中止：{str(e)[:300]}"}
        (out / f"{persona}_{seed}.json").write_text(json.dumps(rec, ensure_ascii=False, indent=1), encoding="utf-8")
        return rec
    except Exception as e:  # noqa: BLE001
        rec = {"persona": persona, "seed": seed, "model": "mock-bad-json" if mock else model, "steps": 0,
               "call_failures": None, "ending": f"工具异常：{type(e).__name__}: {e}", "end": None, "survey": {},
               "log": [], "invalid": True, "invalid_reason": f"工具异常：{type(e).__name__}: {str(e)[:300]}"}
        (out / f"{persona}_{seed}.json").write_text(json.dumps(rec, ensure_ascii=False, indent=1), encoding="utf-8")
        return rec


def _play_one(persona: str, seed: int, model: str, max_steps: int, out: Path, cycle: str | None, mock: bool) -> dict:
    chat_fn = MockBadJson() if mock else chat
    proc = subprocess.Popen([str(GODOT), "--headless", "--path", str(ROOT / "game"), "-s", "tools/play_harness.gd",
                             "--", str(seed), "stdin"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, text=True, encoding="utf-8", bufsize=1)
    rules, log, thoughts, end = "", [], [], None
    sys_prompt = None
    recent: list[str] = []
    steps = 0
    bad = 0
    stats = {"ok": 0, "retry": 0, "regex": 0, "skipped": 0}
    who = f"{persona}#{seed}"
    try:
        for line in proc.stdout:
            if line.startswith("@@RULES "):
                rules = json.loads(line[8:])["text"]
                sys_prompt = PLAYER_SYS.format(persona=PERSONAS[persona], rules=rules)
                continue
            if line.startswith("@@END "):
                end = json.loads(line[6:])
                print(f"[{who}] @@END（{steps} 步）", flush=True)
                break
            if not line.startswith("@@STATE "):
                continue
            st = json.loads(line[8:])
            opts = st["options"]
            if STOP.is_set():
                raise QuotaError("另一局碰到额度/鉴权问题，本局随之停下")
            if steps >= max_steps:
                proc.stdin.write("quit\n")
                proc.stdin.flush()
                continue
            steps += 1
            user = ("最近你的想法：\n" + "\n".join(recent[-6:]) + "\n\n" if recent else "") + \
                f"刚刚发生：{json.dumps(st['events'], ensure_ascii=False)}\n\n当前局面：{json.dumps(st['state'], ensure_ascii=False)}\n\n可选操作：\n" + \
                "\n".join(f"{i}. {o}" for i, o in enumerate(opts))
            step_no = st["step"]
            pick, thought, how, n_calls = _ask_pick(
                chat_fn, model, sys_prompt, user, len(opts), cycle, f"play:{persona}",
                lambda msg: print(f"[{who}] 第{step_no}步 {msg}", flush=True))
            stats[how] += 1
            ok = pick is not None
            if not ok:
                bad += 1  # 不写进独白，免得玩家把调用失败当成游戏 bug
                pick = len(opts) - 1
            proc.stdin.write(f"{pick}\n")
            proc.stdin.flush()
            stage = st["state"].get("season", st["state"].get("phase", ""))
            if ok and thought:
                recent.append(f"[{stage}] {thought}")
                thoughts.append(f"[{stage}] 选「{opts[pick][:60]}」— {thought}")
            log.append({"step": step_no, "state": st["state"], "events": st["events"], "n_options": len(opts),
                        "pick": pick, "picked": opts[pick], "thought": thought, "parse": how, "replies": n_calls})
    finally:
        try:
            proc.stdin.close()
        except OSError:
            pass
        try:
            proc.wait(timeout=60)
        except subprocess.TimeoutExpired:
            proc.kill()

    if end is None:
        ending = "游戏进程异常退出（可能是 bug！）"
    elif end.get("quit"):
        ending = f"玩到第{end['year']}年第{end['season']}季时到达体验步数上限，放下手柄"
    elif end.get("won"):
        ending = "三年全部通关，胜利"
    else:
        ending = f"第{end['year']}年第{end['season']}季失败：{end.get('loss_reason', '')}"
    sample = thoughts if len(thoughts) <= 80 else thoughts[:30] + ["……"] + thoughts[-50:]
    survey, survey_parse = _ask_survey(chat_fn, model, SURVEY.format(
        persona=PERSONAS[persona], ending=ending, thoughts="\n".join(sample)), cycle, f"survey:{persona}",
        lambda msg: print(f"[{who}] {msg}", flush=True))
    reasons = []
    if bad >= INVALID_FAILURES:
        reasons.append(f"call_failures={bad}（≥{INVALID_FAILURES}：有 {bad} 步没拿到模型的选择，被跳过）")
    if end is None:
        reasons.append("游戏进程没有输出 @@END")
    rec = {"persona": persona, "seed": seed, "model": "mock-bad-json" if mock else model, "steps": steps,
           "call_failures": bad, "parse_stats": stats, "survey_parse": survey_parse,
           "invalid": bool(reasons), "invalid_reason": "；".join(reasons),
           "ending": ending, "end": end, "survey": survey, "log": log}
    (out / f"{persona}_{seed}.json").write_text(json.dumps(rec, ensure_ascii=False, indent=1), encoding="utf-8")
    return rec


def _survey(r: dict) -> dict:
    return r["survey"] if isinstance(r.get("survey"), dict) else {}


def summarize(recs: list[dict], out: Path, expected: list[tuple[str, int]] | None = None) -> None:
    """无论有效局多少都写出 summary.md；无效局不进统计，单列并注明原因。"""
    got = {(r.get("persona"), r.get("seed")) for r in recs}
    missing = [(p, sd) for p, sd in (expected or []) if (p, sd) not in got]
    valid = [r for r in recs if not r.get("invalid")]
    invalid = [r for r in recs if r.get("invalid")]
    L = ["# 模拟试玩汇总", "",
         f"共 {len(recs) + len(missing)} 局：有效 {len(valid)} 局，无效 {len(invalid) + len(missing)} 局。"
         f"无效局不计入下面的统计与反馈，不能当作平衡证据。", ""]
    if invalid or missing:
        L += ["## 无效局（已剔除）", "", "| 人设 | 种子 | 步数 | call_failures | 原因 |", "|---|---|---|---|---|"]
        for r in invalid:
            L.append(f"| {r.get('persona')} | {r.get('seed')} | {r.get('steps')} | {r.get('call_failures')} | "
                     f"{str(r.get('invalid_reason', '')).replace('|', '/')} |")
        for p, sd in missing:
            L.append(f"| {p} | {sd} | - | - | 没有产出记录（进程中断？） |")
        L.append("")
    L += ["## 有效局", ""]
    if not valid:
        L += ["**没有有效局。**"]
    else:
        L += ["| 人设 | 种子 | 步数 | 结局 | 评分 | 一句话 | 解析：正常/重试/正则/跳过 |", "|---|---|---|---|---|---|---|"]
        for r in valid:
            s, ps = _survey(r), r.get("parse_stats", {})
            L.append(f"| {r['persona']} | {r['seed']} | {r['steps']} | {r['ending'][:40]} | {s.get('rating', '?')} | "
                     f"{s.get('one_line', '')} | {ps.get('ok', 0)}/{ps.get('retry', 0)}/{ps.get('regex', 0)}/{ps.get('skipped', 0)} |")
    for key, title in [("fun_moments", "爽点"), ("boring_moments", "无聊/拖沓"), ("confusions", "困惑"),
                       ("balance_suspicions", "平衡疑点"), ("bug_suspicions", "疑似 bug"), ("top_suggestion", "最想改的一件事"),
                       ("difficulty", "难度感受")]:
        L += ["", f"## {title}"]
        for r in valid:
            v = _survey(r).get(key)
            for item in (v if isinstance(v, list) else [v] if v else []):
                L.append(f"- [{r['persona']}] {item}")
    (out / "summary.md").write_text("\n".join(L) + "\n", encoding="utf-8")


QUOTA_HINT = ("模型没有额度或鉴权失败：{err}\n"
              "  - DeepSeek / MiniMax 返回 402 说明欠费，需要充值；\n"
              "  - 或用 --model 换一个有额度的模型（默认 opencode:opencode-go/deepseek-v4.1-flash）；\n"
              "  - opencode 试玩上限已满时，可设环境变量 OPENCODE_PLAYTEST_CAP 调高（先确认确实要花这些调用）。")


def preflight(chat_fn, model: str, cycle: str | None) -> tuple[int, str]:
    """开跑前发一个最小请求。返回 (退出码, 提示)：0 表示可以开跑，2 额度/鉴权问题，3 其他失败。
    预检本身记账（tag play:preflight，计入试玩上限）。"""
    try:
        chat_fn(model, [{"role": "user", "content": "只回复两个字：在线"}], temperature=0.0, max_tokens=16,
                cycle=cycle, tag="play:preflight", retries=CONN_RETRIES + 1, timeout=PREFLIGHT_TIMEOUT)
    except QuotaError as e:
        return 2, QUOTA_HINT.format(err=str(e)[:300])
    except Exception as e:  # noqa: BLE001
        return 3, f"预检失败（{type(e).__name__}: {str(e)[:300]}），没有开跑。检查网络或换 --model 再试。"
    return 0, ""


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--personas", default=",".join(PERSONAS))
    ap.add_argument("--runs", type=int, default=0, help="总局数（默认每个人设一局）")
    ap.add_argument("--seed", type=int, default=int(time.time()) % 100000)
    ap.add_argument("--model", default="opencode:opencode-go/deepseek-v4.1-flash", help="默认 opencode-go（2026-12：DeepSeek/MiniMax 欠费，用户同意改用 opencode，单独上限 OPENCODE_PLAYTEST_CAP）；可选 deepseek / deepseek:deepseek-v4-pro / minimax / opencode:<model>")
    ap.add_argument("--max-steps", type=int, default=250)
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--out", default=str(ROOT / "docs" / "cycles" / "_adhoc" / "playtest"))
    ap.add_argument("--cycle")
    ap.add_argument("--no-preflight", action="store_true", help="跳过开跑前的额度预检")
    ap.add_argument("--mock-bad-json", action="store_true",
                    help="离线测试钩子：用固定的坏回复替换模型输出，验收重试/正则降级/无效局，不消耗额度")
    a = ap.parse_args()
    ps = [p for p in a.personas.split(",") if p in PERSONAS]
    n = a.runs or len(ps)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    jobs = [(ps[i % len(ps)], a.seed + i) for i in range(n)]
    if not (a.mock_bad_json or a.no_preflight):
        t0 = time.time()
        code, msg = preflight(chat, a.model, a.cycle)
        if code:
            (out / "summary.md").write_text(f"# 模拟试玩汇总\n\n**没有开跑：预检失败（{a.model}）。**\n\n```\n{msg}\n```\n",
                                            encoding="utf-8")
            print(f"[预检] {a.model} 失败（{time.time() - t0:.1f} 秒）\n{msg}", file=sys.stderr, flush=True)
            sys.exit(code)
        print(f"[预检] {a.model} 可用（{time.time() - t0:.1f} 秒）", flush=True)
    recs = []
    try:
        with cf.ThreadPoolExecutor(a.jobs) as ex:
            futs = {ex.submit(play_one, p, sd, a.model, a.max_steps, out, a.cycle, a.mock_bad_json): (p, sd)
                    for p, sd in jobs}
            for f in cf.as_completed(futs):
                p, sd = futs[f]
                try:
                    r = f.result()
                    recs.append(r)
                    tail = f"【无效：{r['invalid_reason']}】" if r.get("invalid") else ""
                    print(f"{p}#{sd}: {r['steps']} 步，{r['ending']}，评分 {_survey(r).get('rating')}{tail}", flush=True)
                except Exception as e:  # noqa: BLE001
                    print(f"{p}#{sd}: 失败 {e}", flush=True)
    finally:
        summarize(recs, out, jobs)
        print(f"汇总：{out / 'summary.md'}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
