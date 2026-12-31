"""根据同一录音行已核实的网页分数和解析，选择下一轮的一项调整。"""

import argparse
import json
import re
from pathlib import Path

from summarize_attempts import resolve_goal


def score(value):
    if not re.fullmatch(r"100|[0-9]{1,2}", value):
        raise ValueError(f"分数应为 0 至 100 的整数，收到 {value!r}")
    return int(value)


def read_row(args):
    goal = resolve_goal(args.goal)
    lines = json.loads((args.folder / "text.json").read_text(encoding="utf-8-sig"))
    if isinstance(lines, str):
        lines = [lines]
    if not isinstance(lines, list) or not 1 <= args.row <= len(lines):
        raise ValueError("请核实 text.json 和行号")
    text = lines[args.row - 1]
    if not isinstance(text, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", args.style):
        raise ValueError("请核实原文与语音代号，代号使用字母、数字、下划线或连字符")
    words = re.findall(r"(?:January|February|March|April|May|June|July|August|September|October|November|December) +[0-9]{1,2}(?:st|nd|rd|th)\b|(?:[a-zA-Z]\.){2,}|[a-zA-Z0-9]+(?:['’‘-][a-zA-Z0-9]+)*", text)
    if not words:
        raise ValueError("该行无可核对的英文原文")
    if args.score == 0:
        raise ValueError("零分无法定位扣分词，先核查新评分、设备、录音时长及截断")
    if bool(args.page) != bool(args.title):
        raise ValueError("请同时提供当前页码和题型")
    result = dict(tag=args.folder.resolve().name, row=args.row, text=text, goal=goal,
                  page=args.page, title=args.title,
                  score=args.score, style=args.style, change=args.change, metrics=None, orange=None)
    return result, words


def add_analysis(args, result, words):
    if not args.metrics or not args.orange:
        raise ValueError("先打开该行解析，核实五个分项和橙词位置，确认无橙词才用 --orange none")
    values = [score(x) for x in args.metrics[:4]]
    rhythm = args.metrics[4].lower()
    if not any(values) or rhythm not in ("excellent", "good", "average", "poor"):
        raise ValueError("分项全零或韵律未知，请重新核对该行解析")
    orange = [] if args.orange == ["none"] else [int(x) for x in args.orange]
    if len(set(orange)) != len(orange) or any(i < 1 or i > len(words) for i in orange):
        raise ValueError(f"橙词序号应在 1 至 {len(words)} 之间且不重复")
    result.update(metrics=[*values, rhythm], orange=sorted(orange))


def labels(indices, words):
    return "、".join(f"{i}={words[i - 1]}" for i in sorted(indices)) or "无"


def target_word(now, history, words):
    if now.get("reference") and now.get("focus") in now["orange"]:
        return now["focus"]
    # 优先新出现的位置，避免连续几次只试同一处弱读。
    prior = history[-1] if history else {}
    old = prior.get("orange") or []
    return min(now["orange"], key=lambda i: (
        words[i - 1].lower() == "to", i == prior.get("focus"), i in old, i
    ))


def recommend(now, history, words, attempts):
    if now["score"] >= now["goal"]:
        return "reached", "达标，保留当前分数并停止本行重录。"
    if (len(history) >= 2 and history[-2]["attempt"] + 2 == history[-1]["attempt"] + 1 == now["attempt"]
            and history[-2]["goal"] == history[-1]["goal"] == now["goal"]
            and history[-2]["score"] >= history[-1]["score"] >= now["score"]):
        if not now.get("reference"):
            return "hold", "连续两次调整未提分，暂停本行并复核原音、词序及录音质量，勿提交。"
    acc, flu, integrity, pron, rhythm = now["metrics"]
    if integrity < 100:
        return "integrity", "先逐词检查原文、音素和 WAV 首尾，只修正确认的漏读或截断，其他参数不变。"
    style = now["style"]
    used = {r["style"].casefold() for r in history} | {style.casefold()} | {s.casefold() for s, _ in attempts}
    clarity = min(acc, pron)
    # 两项相近且有明确标色时，先定位单个词，避免把人名读音差异当成全句语速问题。
    localized = now["orange"] and clarity < now["goal"] and flu >= clarity - 2
    if not localized and flu < now["goal"] and (flu <= clarity - 2 or clarity >= now["goal"]):
        match = re.fullmatch(r"([A-Z])([0-9]{2})([fpa]*)", style)
        prev = history[-1] if history else None
        if prev and prev["metrics"] and prev["score"] > now["score"] and prev["metrics"][1] >= flu:
            return "fluency", (f"上轮改动未改善流利度且总分下降。以 {prev['style']} 为基准，"
                    "仅缩短一处已核实的多余停顿。若没有多余停顿，先暂停复核。")
        if match and int(match[2]) <= 97:
            faster = f"{match[1]}{int(match[2]) + 2:02}{match[3]}"
            if faster.casefold() not in used:
                return "fluency", f"流利度偏低，若确认读得偏慢，只将 {style} 加速 0.02 至 {faster}，复查流利度及准确度。"
        return "fluency", "流利度偏低，仅缩短一处已确认的多余停顿，复查流利度，不重复旧候选。"
    if now["orange"] and (clarity < now["goal"] or len(now["orange"]) == 1):
        target = target_word(now, history, words)
        context = " ".join(words[max(0, target-2):target+1])
        reason = "准确度或发音偏低" if clarity < now["goal"] else "总分未达标，只有一处标橙"
        return "word", (f"{reason}，只调整第 {target} 词 {words[target-1]}（{context}）的读音，"
                "保留音色、语速和其余词，用未试变体复查词色及准确度、发音。")
    if rhythm in ("average", "poor"):
        return "rhythm", "韵律偏弱，只修正一处不自然的意群停顿，复查韵律与流利度。"
    if clarity < now["goal"]:
        return "hold", "准确度或发音偏低但未定位橙词。先对照原音与回放定位差异，暂停盲换音色。"
    return "hold", "分项未显示明确短板，暂停重录，复核该行总分、解析及音频。"


def row_attempts(folder, now, *, verify=False):
    """同一行追加一次试录即使同分也使旧解析失效。日志不能作为网页分数来源。"""
    path = folder / "attempts.txt"
    if not path.exists():
        return []
    tag, row = re.escape(now["tag"]), now["row"]
    pattern = re.compile(
        rf"(?:{tag}\s+0*{row}|(?:\d+:\d+:\d+\s+)?row0*{row})(?:\s+(\S+)(?:\s+(.*))?)?"
    )
    attempts = []
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        match = pattern.fullmatch(line.strip())
        if match:
            style = (match[1] or "").removesuffix(".wav").removeprefix(f"{row:02}_")
            result = match[2] or ""
            attempts.append((style, line.strip()))
    if verify and attempts:
        final = re.fullmatch(r"(?:=>\s+)?([0-9]{1,3})分?(?:\s+KEPT)?", result)
        if not style or not final or int(final[1]) != now["score"]:
            raise ValueError("本行末次日志缺失有效分数或与网页不符，核实本轮回执及工作目录")
        if now["style"].casefold() != "unknown" and style.casefold() != now["style"].casefold():
            raise ValueError("本行末次日志与复盘的语音代号不符，核实实际 WAV 和本轮日志")
    return attempts


def read_history(path, now, attempts):
    """同一次试录可多次核对词色或调整目标。保留文件里的修订，只用每轮末版比较。"""
    if not path.exists():
        return []
    history = []
    with path.open(encoding="utf-8-sig") as stream:
        for line in stream:
            item = json.loads(line)
            if not all(item.get(k) == now[k] for k in ("tag", "row", "text", "page", "title")):
                continue
            n = item.get("attempt")
            if (not isinstance(n, int) or not 0 <= n <= len(attempts)
                    or item.get("last_log") != (attempts[n - 1][1] if n else None)):
                # 试录日志已被替换或截短，不能回退到旧轮次继续重录。
                history.clear()
                continue
            if history and history[-1]["attempt"] == n:
                history[-1] = item
            else:
                history.append(item)
    return history


def check_next(candidate, now, history, words, attempts):
    if now["score"] >= now["goal"]:
        raise ValueError("本行已达标")
    if not history:
        raise ValueError("没有本行复盘，先打开当前解析并保存")
    last = history[-1]
    if any(last.get(k) != now[k] for k in ("page", "title", "goal", "style", "score", "attempt", "last_log")):
        raise ValueError("上次复盘与当前页、目标、样式、分数或试录次数不符，重新读取本轮解析")
    if not last.get("metrics") or last.get("orange") is None:
        raise ValueError("缺少本轮分项或橙词核对结果")
    action, advice = recommend(last, history[:-1], words, attempts)
    if action == "hold" or last.get("action") != action:
        raise ValueError(advice if action == "hold" else "复盘状态不一致，请重新核实")
    used = {item["style"].casefold() for item in history} | {s.casefold() for s, _ in attempts}
    if not re.fullmatch(r"[A-Za-z0-9_-]+", candidate) or candidate.casefold() in used | {"unknown"}:
        raise ValueError("请使用未试过的新候选代号，不能重放同一文件")
    if action == "word":
        focus = target_word(last, history[:-1], words)
        label = re.fullmatch(r"(.+)_w([0-9]+)v[0-9]+", candidate)
        if not label or int(label[2]) != focus:
            raise ValueError(f"本轮只改第 {focus} 词 {words[focus-1]}，请核实音素并使用 _w{focus:02}v版本号 后缀")
        base = re.match(r"[A-Z][0-9]{2}", last["style"])
        if base and not label[1].startswith(base[0]):
            raise ValueError(f"单词修改须保留基准音色和速度 {base[0]}，请核对实际 WAV 来源")
    print(f"本轮解析已核对，候选 {candidate}。{advice}")


def review(args):
    now, words = read_row(args)
    if (args.save or args.check_next is not None) and (args.folder / f"pending-{args.row}.json").exists():
        raise ValueError("本行有未核实的尝试，请核对停止状态和独立回执后再保存或重录")
    attempts = row_attempts(args.folder, now, verify=args.save or args.check_next is not None)
    now.update(attempt=len(attempts), last_log=attempts[-1][1] if attempts else None)
    path = args.folder / "feedback.jsonl"
    history = read_history(path, now, attempts)
    if args.check_next is not None:
        if args.save or args.metrics or args.orange:
            raise ValueError("重录前检查只读取已保存的复盘，不能同时写入")
        check_next(args.check_next, now, history, words, attempts)
        return
    if now["score"] < now["goal"]:
        add_analysis(args, now, words)
    same_round = history.pop() if history and history[-1]["attempt"] == now["attempt"] else None
    duplicate = same_round is not None and all(same_round.get(k) == now[k] for k in
                                               ("goal", "style", "score", "metrics", "orange"))
    if same_round and (duplicate or now["change"] == "未注明"):
        now["change"] = same_round["change"]
    print(f"{now['tag']} 第 {args.row} 行，{args.style} 得 {args.score} 分，目标 ≥ {now['goal']} 分")
    print(f"本轮改动　{now['change']}")
    if now["metrics"]:
        print("准确度、流利度、完整度、发音、韵律　", *now["metrics"])
        print("橙词　" + labels(now["orange"], words))
    if history:
        prev = history[-1]
        print(f"相比上次 {prev['style']}（{prev['score']} 分），总分 {args.score - prev['score']:+d}")
        if now["metrics"] and prev["metrics"]:
            names = ("准确度", "流利度", "完整度", "发音")
            print("，".join(f"{k} {a-b:+d}" for k, a, b in zip(names, now["metrics"], prev["metrics"])),
                  f"韵律 {prev['metrics'][4]} → {now['metrics'][4]}")
            before, after = set(prev["orange"]), set(now["orange"])
            print("不再标橙　" + labels(before - after, words), "新增橙词　" + labels(after - before, words),
                  "仍标橙　" + labels(before & after, words))
    if getattr(args, "reference", None):
        number, note = args.reference
        pos = int(number)
        if not args.save or not same_round or same_round.get("action") != "hold" or not duplicate:
            raise ValueError("仅在本轮暂停后，复核同一份解析并保存新的原音对照依据")
        if not now["metrics"] or now["metrics"][2] != 100 or pos not in now["orange"]:
            raise ValueError("需核实完整度和本轮标橙位置")
        if not history or pos not in (history[-1].get("orange") or []):
            raise ValueError("需先核实连续标橙的同一词位")
        if not note.strip() or any(h.get("reference") == note.strip() for h in history):
            raise ValueError("缺少新的原音对照依据")
        now.update(reference=note.strip(), focus=pos)
    elif duplicate and same_round.get("reference"):
        now.update(reference=same_round["reference"], focus=same_round["focus"])
    now["action"], now["next"] = recommend(now, history, words, attempts)
    if now["action"] == "word":
        now["focus"] = target_word(now, history, words)
    print("下一步　" + now["next"])
    if args.save and (not duplicate or same_round.get("action") != now["action"]):
        with path.open("a", encoding="utf-8") as stream:
            stream.write(json.dumps(now, ensure_ascii=False) + "\n")
    return 1 if now["action"] == "hold" else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="本页目录 work/<tag>")
    parser.add_argument("row", type=int, help="从 1 起算的行号")
    parser.add_argument("--score", type=score, required=True)
    parser.add_argument("--goal", help="省略时读取 settings.json")
    parser.add_argument("--page", help="已核实的当前页码")
    parser.add_argument("--title", help="已核实的当前题型")
    parser.add_argument("--style", required=True, help="本轮实际 WAV 代号")
    parser.add_argument("--metrics", nargs=5, metavar=("Accuracy", "Fluency", "Integrity", "Pron", "Rhythm"))
    parser.add_argument("--orange", nargs="+", help="从 1 起算的橙词位置，无橙词填 none")
    parser.add_argument("--change", default="未注明", help="本轮相对上一轮的实际改动")
    parser.add_argument("--save", action="store_true", help="将本次核实结果追加至 feedback.jsonl")
    parser.add_argument("--check-next", metavar="候选代号", help="只读核验重录前是否有匹配的本轮解析及调整依据")
    parser.add_argument("--reference", nargs=2, metavar=("词序","原音对照"), help="暂停后复核连续标橙词的读音差异")
    args = parser.parse_args()
    try:
        return review(args)
    except (OSError, ValueError, TypeError, KeyError, IndexError) as error:
        parser.error(f"暂停重录，{error}")


if __name__ == "__main__":
    raise SystemExit(main())
