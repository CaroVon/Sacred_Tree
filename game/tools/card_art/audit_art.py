#!/usr/bin/env python3
"""自动审图：查图里的文字 + 跟基准图比画风，输出 markdown 报告。

三道检查：
  1. 文字检测：本机装了 easyocr 或 pytesseract 就先用 OCR；否则（以及 OCR 没查出时）
     用 MiniMax-M4 的看图接口问「图里有没有字 / 伪文字」。
  2. 颜色直方图：跟基准图比 HSV 直方图（Bhattacharyya 系数，0–1）。
     牌面基准 berry.png，立牌基准 standee_gear_cog.png。
  3. 画风打分：同一次看图请求里，把基准图和候选图一起给模型，打 0–10 的画风相似分，
     并标出东方风格 / 写实厚涂 / 异类媒材。

判定（阈值见下方常量）：
  有文字 → 不合格；东方风格 → 不合格；
  综合分 = 0.6 × 画风分/10 + 0.4 × 直方图分，低于 PASS_SCORE → 不合格；
  否则合格。直方图分只占权重不单独判死：各流派本来就有自己的配色（见 generate_family_art.STYLE）。

用法（在仓库根目录）：
    python game/tools/card_art/audit_art.py                          # 审全部牌面 + 立牌
    python game/tools/card_art/audit_art.py --only gear_hub,standee_forge_phoenix
    python game/tools/card_art/audit_art.py --kind standees --out docs/cycles/<轮>/art_audit_auto.md
    python game/tools/card_art/audit_art.py --no-vision              # 只算直方图（不花额度，文字不检查）
    python game/tools/card_art/audit_art.py --write-redo             # 把不合格的写进 generate_family_art.py 的 REDO

看图结果按「文件内容哈希 + 提示词版本」缓存在 %TEMP%/opencode/artgen/audit_cache.json，
图没变就不会重复花额度；--fresh 忽略缓存。
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import io
import json
import re
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
GAME = ROOT / "game"
ART = GAME / "assets" / "art"
CARDS_DIR = GAME / "data" / "cards"
FAMILY_SCRIPT = HERE / "generate_family_art.py"
CACHE_FILE = Path.home() / "AppData" / "Local" / "Temp" / "opencode" / "artgen" / "audit_cache.json"

REF = {"cards": "berry", "standees": "standee_gear_cog"}
PASS_SCORE = 0.45      # 综合分及格线
W_STYLE, W_HIST = 0.6, 0.4
HIST_LOW = 0.25        # 直方图分低于此值在报告里标「配色偏离」（只提示，不单独判死）
VISION_MODEL = "minimax:MiniMax-M4"
PROMPT_VERSION = "v1"

KIND_HINT = {
    "cards": "These are full-bleed card illustrations (plates).",
    "standees": "These are cut-out standee figures shown on a neutral grey background; ignore the grey background "
                "and the white cut-out outline.",
}

PROMPT = """You are an art director auditing art for a Western classical "antique illustrated atlas" style card game.
{hint}
Image 1 is the STYLE REFERENCE. Image 2 is the CANDIDATE.
Answer strictly as one JSON object with keys:
"text": true if the CANDIDATE shows any letters, words, numbers, CJK characters, signatures or pseudo-text glyphs anywhere (even tiny, cropped, at the edges or embossed on objects), else false,
"text_where": short location of the text, or "",
"photoreal": true if the candidate looks photorealistic, 3D-rendered or realistically thick-painted,
"east_asian": true if it uses East Asian aesthetics (gold-leaf screens, Japanese clouds or waves, ink-wash landscape, Chinese/Japanese motifs),
"off_medium": short name of the medium if it clearly differs from the reference (stained glass, anime/Ghibli scenery, watercolor landscape, neon, ...), else "",
"style_match": integer 0-10, how well the candidate's rendering style (linework, shading, texture, finish) matches the reference; ignore subject matter and colour palette,
"style": one sentence describing the candidate's style."""


# ---------------------------------------------------------------- 图像工具

def load_rgb(path: Path, max_side: int = 640) -> Image.Image:
    """读图；带透明通道的立牌铺到中灰底上。"""
    im = Image.open(path)
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        bg = Image.new("RGB", im.size, (128, 128, 128))
        bg.paste(im, mask=im.split()[3])
        im = bg
    im = im.convert("RGB")
    im.thumbnail((max_side, max_side))
    return im


def data_url(path: Path) -> str:
    buf = io.BytesIO()
    load_rgb(path).save(buf, "JPEG", quality=85)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()


def hsv_hist(path: Path) -> np.ndarray:
    """不透明像素的 HSV 直方图（12×4×4，归一化）。"""
    im = Image.open(path).convert("RGBA")
    im.thumbnail((256, 256))
    a = np.asarray(im)
    rgb = a[..., :3][a[..., 3] > 128]
    if rgb.size == 0:
        return np.full(12 * 4 * 4, 1.0 / (12 * 4 * 4))
    hsv = np.asarray(Image.fromarray(rgb.reshape(-1, 1, 3)).convert("HSV")).reshape(-1, 3) / 255.0
    h = np.histogramdd(hsv, bins=(12, 4, 4), range=((0, 1),) * 3)[0].ravel()
    return h / h.sum()


def hist_score(a: np.ndarray, b: np.ndarray) -> float:
    return float(np.sqrt(a * b).sum())


# ---------------------------------------------------------------- OCR（可选）

def make_ocr():
    """返回 (名字, 函数 path->识别出的文字) ；本机没有 OCR 库就返回 (None, None)。不擅自安装。"""
    try:
        import easyocr  # type: ignore
        reader = easyocr.Reader(["en", "ch_sim"], gpu=False, verbose=False)

        def run(p: Path) -> str:
            res = reader.readtext(np.asarray(load_rgb(p, 1024)))
            return " ".join(t for _, t, conf in res if conf > 0.4 and len(t.strip()) >= 2)
        return "easyocr", run
    except Exception:  # noqa: BLE001
        pass
    try:
        import pytesseract  # type: ignore
        pytesseract.get_tesseract_version()

        def run(p: Path) -> str:
            txt = pytesseract.image_to_string(load_rgb(p, 1024))
            return " ".join(w for w in txt.split() if re.fullmatch(r"[A-Za-z]{3,}", w))
        return "pytesseract", run
    except Exception:  # noqa: BLE001
        pass
    return None, None


# ---------------------------------------------------------------- 看图

_cache_lock = threading.Lock()


def load_cache() -> dict:
    try:
        return json.loads(CACHE_FILE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}


def save_cache(cache: dict) -> None:
    CACHE_FILE.parent.mkdir(parents=True, exist_ok=True)
    CACHE_FILE.write_text(json.dumps(cache, ensure_ascii=False, indent=1), encoding="utf-8")


def file_hash(p: Path) -> str:
    return hashlib.sha1(p.read_bytes()).hexdigest()[:16]


def parse_json(text: str) -> dict:
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        raise ValueError(f"看图返回不是 JSON: {text[:200]!r}")
    d = json.loads(m.group(0))
    d["text"] = bool(d.get("text"))
    d["east_asian"] = bool(d.get("east_asian"))
    d["photoreal"] = bool(d.get("photoreal"))
    d["style_match"] = max(0, min(10, int(d.get("style_match", 0))))
    return d


def vision(kind: str, ref: Path, cand: Path, cycle: str | None) -> dict:
    sys.path.insert(0, str(ROOT / "tools" / "agents"))
    from delegate import chat  # noqa: E402

    msgs = [{"role": "user", "content": [
        {"type": "text", "text": PROMPT.format(hint=KIND_HINT[kind])},
        {"type": "image_url", "image_url": {"url": data_url(ref)}},
        {"type": "image_url", "image_url": {"url": data_url(cand)}},
    ]}]
    last = None
    for _ in range(3):
        try:
            out = chat(VISION_MODEL, msgs, max_tokens=4000, temperature=0.1, cycle=cycle,
                       tag=f"audit_art:{cand.stem}", retries=3)
            return parse_json(out)
        except (ValueError, RuntimeError) as e:
            last = e
            time.sleep(2)
    raise RuntimeError(f"{cand.stem} 看图失败: {last}")


# ---------------------------------------------------------------- 主流程

def targets(kinds: set[str], only: set[str]) -> list[tuple[str, str]]:
    """(图 id, 种类)。牌面 = <牌id>.png，立牌 = standee_<牌id>.png。"""
    ids = sorted(p.stem for p in CARDS_DIR.glob("*.tres"))
    out = []
    for cid in ids:
        if "cards" in kinds:
            out.append((cid, "cards"))
        if "standees" in kinds:
            out.append((f"standee_{cid}", "standees"))
    if only:
        known = {t[0] for t in out}
        out = [t for t in out if t[0] in only]
        for o in sorted(only - known):  # 不在牌表里的图（孤图等）也允许点名审
            if (ART / f"{o}.png").exists():
                out.append((o, "standees" if o.startswith("standee_") else "cards"))
    return [t for t in out if (ART / f"{t[0]}.png").exists()]


def judge(r: dict) -> None:
    reasons = []
    if r.get("ocr_text"):
        reasons.append(f"OCR 识别到文字「{r['ocr_text'][:40]}」")
    v = r.get("vision")
    if v:
        if v["text"]:
            reasons.append(f"有文字/伪文字（{v.get('text_where') or '位置未说明'}）")
        if v["east_asian"]:
            reasons.append("东方风格")
        r["score"] = round(W_STYLE * v["style_match"] / 10 + W_HIST * r["hist"], 3)
        if r["score"] < PASS_SCORE:
            extra = "、".join(x for x in (v.get("off_medium") or "", "写实/3D" if v["photoreal"] else "") if x)
            reasons.append(f"综合分 {r['score']:.2f} < {PASS_SCORE}" + (f"（{extra}）" if extra else ""))
    else:
        r["score"] = None
    r["reasons"] = reasons
    if reasons:
        r["verdict"] = "不合格"
    elif v is None:
        r["verdict"] = "未审"  # --no-vision：只有直方图，不下结论
    else:
        r["verdict"] = "合格"


def family_ids() -> set[str]:
    sys.path.insert(0, str(HERE))
    import generate_family_art as gfa  # noqa: E402
    return {j[0] for j in gfa.jobs()}


def write_redo(fail_ids: list[str]) -> tuple[list[str], list[str]]:
    """把不合格且属于 generate_family_art 的图追加进 REDO；返回 (新加入的, 不归它管的)。"""
    fam = family_ids()
    src = FAMILY_SCRIPT.read_text(encoding="utf-8")
    m = re.search(r"^REDO = \[\n(.*?)^\]", src, re.S | re.M)
    if not m:
        raise SystemExit("generate_family_art.py 里找不到 REDO = [ ... ]")
    existing = set(re.findall(r'"([^"]+)"', m.group(1)))
    add = [i for i in fail_ids if i in fam and i not in existing]
    other = [i for i in fail_ids if i not in fam]
    if add:
        lines = [f"    # audit_art.py 自动加入（{time.strftime('%Y-%m-%d')}）\n"]
        for k in range(0, len(add), 6):
            lines.append("    " + " ".join(f'"{i}",' for i in add[k:k + 6]) + "\n")
        src = src[:m.end(1)] + "".join(lines) + src[m.end(1):]
        FAMILY_SCRIPT.write_text(src, encoding="utf-8")
    return add, other


def report(rows: list[dict], args, ocr_name: str | None, redo: tuple[list[str], list[str]] | None) -> str:
    n = len(rows)
    bad = [r for r in rows if r["verdict"] == "不合格"]
    ok = [r for r in rows if r["verdict"] == "合格"]
    L = [f"# 自动审图报告（audit_art.py，{time.strftime('%Y-%m-%d %H:%M')}）", ""]
    L.append(f"- 范围：{', '.join(sorted(args.kinds))}" + (f"，点名 {args.only}" if args.only else "") + f"，共 {n} 张")
    L.append(f"- 文字检测：OCR={ocr_name or '本机未装（easyocr / pytesseract 均无）'}；"
             f"看图={'关闭' if args.no_vision else VISION_MODEL}")
    L.append(f"- 基准：牌面 `{REF['cards']}.png`，立牌 `{REF['standees']}.png`")
    L.append(f"- 判定：有文字或东方风格 → 不合格；综合分 = {W_STYLE}×画风分/10 + {W_HIST}×直方图分，"
             f"< {PASS_SCORE} → 不合格。直方图分 < {HIST_LOW} 只标「配色偏离」不单独判死。")
    L.append(f"- 结果：**不合格 {len(bad)}**，合格 {len(ok)}，未审 {n - len(bad) - len(ok)}")
    if bad:
        has_text = sum(1 for r in bad if any("文字" in s for s in r["reasons"]))
        east = sum(1 for r in bad if "东方风格" in r["reasons"])
        only_score = sum(1 for r in bad if all(s.startswith("综合分") for s in r["reasons"]))
        L.append(f"- 不合格原因分布：有文字 {has_text}，东方风格 {east}，仅综合分不及格 {only_score}（可重叠）")
        for k in sorted(args.kinds):
            kb = sum(1 for r in bad if r["kind"] == k)
            kn = sum(1 for r in rows if r["kind"] == k)
            L.append(f"  - {k}：不合格 {kb} / {kn}")
    L.append("")
    if redo is not None:
        add, other = redo
        L.append("## --write-redo")
        L.append(f"- 新加入 generate_family_art.py REDO：{', '.join(add) or '（无，已全部在列表里）'}")
        if other:
            L.append(f"- 不归 generate_family_art.py 管（基础牌，需 `generate_art.py --only ... --force`）：{', '.join(other)}")
        L.append("")
    if bad:
        L.append("## 不合格")
        L.append("")
        L.append("| 图 | 种类 | 综合分 | 画风分 | 直方图 | 原因 | 模型描述 |")
        L.append("|---|---|---|---|---|---|---|")
        for r in sorted(bad, key=lambda r: (r["score"] if r["score"] is not None else 0)):
            L.append(_row(r, reasons=True))
        L.append("")
    L.append("## 全部明细")
    L.append("")
    L.append("| 图 | 种类 | 结论 | 综合分 | 画风分 | 直方图 | 备注 |")
    L.append("|---|---|---|---|---|---|---|")
    for r in sorted(rows, key=lambda r: (r["kind"], r["id"])):
        v = r.get("vision") or {}
        note = []
        if r["hist"] < HIST_LOW:
            note.append("配色偏离")
        if v.get("off_medium"):
            note.append(v["off_medium"])
        if r.get("error"):
            note.append("看图失败：" + r["error"][:60])
        sm = v.get("style_match", "")
        sc = f"{r['score']:.2f}" if r["score"] is not None else "–"
        L.append(f"| {r['id']} | {r['kind']} | {r['verdict']} | {sc} | {sm} | {r['hist']:.2f} | {'；'.join(note)} |")
    L.append("")
    return "\n".join(L)


def _row(r: dict, reasons: bool) -> str:
    v = r.get("vision") or {}
    sc = f"{r['score']:.2f}" if r["score"] is not None else "–"
    desc = (v.get("style") or "").replace("|", "/")
    return (f"| {r['id']} | {r['kind']} | {sc} | {v.get('style_match', '')} | {r['hist']:.2f} | "
            f"{'；'.join(r['reasons'])} | {desc} |")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", default="", help="逗号分隔的图 id（如 gear_hub,standee_forge_phoenix）")
    ap.add_argument("--kind", default="cards,standees", help="cards / standees（逗号分隔）")
    ap.add_argument("--out", default="", help="报告路径（默认打印到终端）")
    ap.add_argument("--jobs", type=int, default=4, help="并行看图请求数")
    ap.add_argument("--no-vision", action="store_true", help="不调用看图模型（只算直方图，不下结论）")
    ap.add_argument("--fresh", action="store_true", help="忽略看图缓存")
    ap.add_argument("--write-redo", action="store_true", help="把不合格的图写进 generate_family_art.py 的 REDO（默认只报告）")
    ap.add_argument("--cycle", default=None, help="记账目录（同 delegate.py，默认 SHENTREE_CYCLE）")
    args = ap.parse_args()
    args.kinds = {s for s in args.kind.split(",") if s} & set(REF)
    only = {s for s in args.only.split(",") if s}
    todo = targets(args.kinds | ({"cards", "standees"} if only else set()), only)
    if not todo:
        print("没有要审的图", file=sys.stderr)
        return 1
    if only:
        args.kinds = {k for _, k in todo}

    ref_hist = {k: hsv_hist(ART / f"{REF[k]}.png") for k in REF}
    ocr_name, ocr = make_ocr()
    cache = {} if args.fresh else load_cache()
    rows: list[dict] = []
    done = [0]

    def one(t: tuple[str, str]) -> dict:
        cid, kind = t
        p = ART / f"{cid}.png"
        r = {"id": cid, "kind": kind, "hist": round(hist_score(hsv_hist(p), ref_hist[kind]), 3)}
        if ocr:
            try:
                r["ocr_text"] = ocr(p)
            except Exception as e:  # noqa: BLE001
                r["ocr_text"] = ""
                r["error"] = f"OCR: {e}"
        if not args.no_vision:
            ck = f"{PROMPT_VERSION}:{kind}:{cid}:{file_hash(p)}"
            with _cache_lock:
                hit = cache.get(ck)
            if hit is None:
                try:
                    hit = vision(kind, ART / f"{REF[kind]}.png", p, args.cycle)
                    with _cache_lock:
                        cache[ck] = hit
                        save_cache(cache)
                except RuntimeError as e:
                    r["error"] = str(e)
            r["vision"] = hit
        judge(r)
        with _cache_lock:
            done[0] += 1
            print(f"[{done[0]}/{len(todo)}] {cid}: {r['verdict']} {'；'.join(r['reasons'])}", flush=True)
        return r

    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as ex:
        rows = list(ex.map(one, todo))

    redo = None
    if args.write_redo:
        redo = write_redo([r["id"] for r in rows if r["verdict"] == "不合格"])
    md = report(rows, args, ocr_name, redo)
    if args.out:
        out = Path(args.out)
        if not out.is_absolute():
            out = ROOT / out
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(md, encoding="utf-8")
        print(f"报告已写入 {out}")
    else:
        sys.stdout.reconfigure(encoding="utf-8")
        print(md)
    return 0


if __name__ == "__main__":
    sys.exit(main())
