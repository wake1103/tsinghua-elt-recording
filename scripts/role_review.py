"""复核 Role play 整篇运行时序和网页总分。只在 --save 时写本地复盘记录。"""

import argparse
import json
import re
from pathlib import Path

from summarize_attempts import resolve_goal


ADJUST = {
    "late": "核对录音开启时机，只缩短确认开启后到发送的延迟，不能抢在提示前播放。",
    "cut": "核实被截断的位置，只修正这一段的时长，复查句尾是否完整。",
    "pronunciation": "只调整解析明确标出的一个词位，保留语速及其余词的读法。",
    "fluency": "只调整一处已确认的多余停顿，复查流利度和完整度。",
    "rhythm": "只调整一个意群的重音，复查韵律。",
    "missed": "先核对该轮角色和提示，只修正漏接的触发条件，不在下一轮补播。",
}


def parse_score(raw):
    """保留平台整篇分数的小数部分，不取整或四舍五入后判断达标。"""
    if not re.fullmatch(r"[0-9]{1,3}(?:\.[0-9]{1,2})?", raw):
        raise argparse.ArgumentTypeError("请输入整篇实分，如 97、98.5 或 97.67")
    return float(raw) if "." in raw else int(raw)


def records(path):
    with path.open(encoding="utf-8-sig") as stream:
        for line in stream:
            if line.strip():
                data = json.loads(line)
                if not isinstance(data, dict):
                    raise ValueError("日志行应为 JSON 对象")
                yield data


def timing(events, own):
    """按全局轮次验收本人发送顺序，保留观测时间，不推断平台实际收音时长。"""
    expected = [(n, action) for n in own for action in ("cue", "play", "done")]
    observed = []
    times = {n: {} for n in own}
    last = 0
    for event in events:
        action, ms, n = event["event"], event["ms"], event["turn"]
        if type(ms) is not int or ms < last or type(n) is not int:
            raise ValueError("轮次或毫秒时间无效，须按时间顺序核对日志")
        last = ms
        if action in ("cue", "play", "done"):
            observed.append((n, action))
            if n in own:
                times[n][action] = ms
    print("全局轮次　样式　检测提示→发送(ms)　发送→检测完成(ms)　WAV(ms)")
    for n, turn in own.items():
        t = times[n]
        lag = t["play"] - t["cue"] if "play" in t and "cue" in t else "—"
        elapsed = t["done"] - t["play"] if "done" in t and "play" in t else "—"
        print(f"{n}\t{turn['style']}\t{lag}\t{elapsed}\t{turn['duration_ms']}")
        if isinstance(elapsed, int) and elapsed < turn["duration_ms"] * 0.8:
            print(f"第 {n} 轮发送时间明显短于文件时长，请核对实际回放有无缺失。")
    print("以上为本地时序，实录含轮询与页面读取延迟，不能据此推断平台收音时长、逐句分数或错音。")
    return observed == expected


def check_feedback(args, own, goal):
    """整篇复盘由执行者核对网页。仅凭运行日志无法判断发音或词色。"""
    if 0 < args.score < goal and (not args.analysis or not (args.detail or "").strip()):
        raise ValueError("未达标，先查看本次整篇解析并传 --analysis panel --detail 实际证据。"
                         "确认页面仅给总分时，有回放证据用 replay，否则用 total-only 并说明核查结果")
    if args.focus is None and not args.issue and args.word is None:
        return None
    if args.analysis == "total-only":
        raise ValueError("只有总分，不能指定扣分轮次或推断问题，保留草稿并暂停")
    if args.focus not in own or not args.issue or not (args.detail or "").strip():
        raise ValueError("请同时提供本人的全局轮次、单项问题和证据说明")
    print(f"第 {args.focus} 轮　{own[args.focus]['text']}")
    if args.issue != "pronunciation":
        if args.word is not None:
            raise ValueError("--word 仅用于本轮解析的发音标橙词")
        return None
    if args.analysis != "panel":
        raise ValueError("只有整篇总分不能确定标橙词，暂停发音调整")
    words = re.findall(r"(?:January|February|March|April|May|June|July|August|September|October|November|December) +[0-9]{1,2}(?:st|nd|rd|th)\b|(?:[a-zA-Z]\.){2,}|[a-zA-Z0-9]+(?:['’‘-][a-zA-Z0-9]+)*", own[args.focus]["text"])
    if args.word is None or not 1 <= args.word <= len(words):
        raise ValueError(f"请用 --word 指明该轮解析中一个标橙词的位置，范围 1 至 {len(words)}")
    token = words[args.word - 1]
    print(f"第 {args.word} 词 {token}　上下文 {' '.join(words[max(0, args.word-2):args.word+1])}")
    return token


def advise(now, history):
    if now["score"] == 0:
        return "pause", "零分，先复核评分回执、设备路由和整篇收音，暂停重录。"
    if now["score"] >= now["goal"]:
        return "met", "整篇达标，保留当前结果，停止重录。"
    if (len(history) >= 2 and history[-2]["goal"] == history[-1]["goal"] == now["goal"]
            and history[-2]["score"] >= history[-1]["score"] >= now["score"]):
        return "pause", "连续两次整篇调整未提分，暂停重录，保留草稿并复核解析和轮次时序。"
    if not now["issue"]:
        return "pause", "未达标，尚未定位本人具体轮次和问题，保留草稿并暂停重录。"
    target = f"第 {now['focus']} 轮"
    if now["word"] is not None:
        target += f"第 {now['word']} 词 {now['token']}"
    return "adjust", f"仅调整{target}，其他轮次保持原样。{ADJUST[now['issue']]}"


def review(args):
    header, *events = records(args.log)
    if header["event"] != "plan" or not header["run_id"]:
        raise ValueError("日志首行缺少计划或运行标识")
    plan = header["plan"]
    role = plan["role"]
    dialogue = [[t["role"], t["text"]] for t in plan["turns"]]
    if any(t["turn"] != i for i, t in enumerate(plan["turns"], 1)):
        raise ValueError("计划全局轮次不连续")
    own = {t["turn"]: t for t in plan["turns"] if t["role"] == role}
    if not own or plan["ready"] is not True:
        raise ValueError("计划未就绪或缺少所选角色的台词")
    print(f"{plan['page']}　{role}　{header['mode']}　{header['run_id']}")
    complete = timing(events, own)
    actions = [e["event"] for e in events]
    if args.score is None:
        if (args.save or args.focus is not None or args.issue or args.detail or args.confirm_end
                or args.analysis or args.word is not None):
            raise ValueError("先核实并提供本次网页整篇分数 --score")
        if "abort" in actions:
            print("运行已中止，保留本次日志排查，不能记整篇成绩。")
        elif not complete:
            print("未核对到本人全部轮次按顺序完成发送。")
        elif actions[-1] == "await-end":
            print("本人台词已发送完，仍须核对对方最后一轮及页面结束状态。")
        print("仅查看时序，未核实完成状态和成绩。")
        return
    if header["mode"] != "live":
        raise ValueError("演练或观察日志不能作为真实成绩")
    if "abort" in actions or "plan" in actions:
        raise ValueError("运行异常或混入其他计划，不能认定本次完整")
    if not complete:
        raise ValueError("本人轮次缺失、重复或顺序异常，不能认定本次完整")
    if actions[-1] not in ("end", "await-end") or any(x in ("end", "await-end") for x in actions[:-1]):
        raise ValueError("缺少有效的整篇结束记录")
    if actions[-1] == "await-end" and not args.confirm_end:
        raise ValueError("未检测到整篇结束，须在网页核实结束和本次成绩后才能使用 --confirm-end")
    if not 0 <= args.score <= 100:
        raise ValueError("整篇总分须在 0 到 100 之间")
    goal = resolve_goal(args.goal if args.goal is not None else plan["goal"])
    print(f"整篇 {args.score} 分，目标 ≥ {goal} 分")
    token = check_feedback(args, own, goal)
    current = dict(run_id=header["run_id"], page=plan["page"], role=role, dialogue=dialogue,
                   score=args.score, goal=goal, focus=args.focus, issue=args.issue, detail=args.detail,
                   analysis=args.analysis, word=args.word, token=token,
                   end="manual" if actions[-1] == "await-end" else "detected", log=args.log.name)
    output = args.log.with_name("role-feedback.jsonl")
    history = []
    duplicate = False
    if output.exists():
        for prior in records(output):
            same = all(prior[k] == current[k] for k in ("page", "role", "dialogue"))
            if duplicate and same:
                raise ValueError("该日志之后已有同篇同角色的新记录，请复核本次运行标识")
            if prior["run_id"] == current["run_id"]:
                if not same or prior["score"] != args.score:
                    raise ValueError("相同运行标识已有不同的成绩或对话，请复核")
                duplicate = True
            elif same:
                history.append(prior)
    if history:
        previous = history[-1]
        print(f"相比上次整篇 {previous['score']} 分，本次 {args.score - previous['score']:+.2f} 分")
        if previous.get("detail"):
            print(f"上次证据　{previous['detail']}")
    if args.detail:
        print(f"本次证据　{args.detail}")
    current["decision"], current["next"] = advise(current, history)
    print(current["next"])
    if args.save and duplicate:
        print("本次运行已有复盘记录，未重复写入。")
    elif args.save:
        with output.open("a", encoding="utf-8") as stream:
            stream.write(json.dumps(current, ensure_ascii=False) + "\n")
    return 1 if current["decision"] == "pause" else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="本次运行 JSONL 日志")
    parser.add_argument("--score", type=parse_score, help="已核实的整篇总分，最多两位小数，省略时只查看时序")
    parser.add_argument("--goal", help="用户最新的目标分，默认采用计划目标")
    parser.add_argument("--analysis", choices=("panel", "replay", "total-only"),
                        help="已核对本次解析选 panel，平台只给总分时有回放证据选 replay，否则选 total-only")
    parser.add_argument("--focus", type=int, help="目标台词的全局轮次，从 1 起算")
    parser.add_argument("--issue", choices=ADJUST)
    parser.add_argument("--word", type=int, help="发音问题对应的本轮标橙词序，从 1 起算")
    parser.add_argument("--detail", help="本次实际解析或回放证据及上轮改动效果")
    parser.add_argument("--confirm-end", action="store_true", help="已在网页核实 await-end 后整篇确实结束")
    parser.add_argument("--save", action="store_true", help="追加至同目录 role-feedback.jsonl")
    args = parser.parse_args()
    try:
        return review(args)
    except (OSError, ValueError, TypeError, KeyError, IndexError) as error:
        parser.error(f"暂停复盘，{error}")


if __name__ == "__main__":
    raise SystemExit(main())
