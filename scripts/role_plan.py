"""离线比较角色，按完整台词复用音频。只在 --save 时生成本页 text.json 和 plan.json。"""

import argparse
import hashlib
import json
import re
import tempfile
import unicodedata
import wave
from collections import defaultdict
from pathlib import Path

from summarize_attempts import resolve_goal


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def publish(path, data):
    # 整份替换，避免读到尚未写完的播放计划。
    with tempfile.NamedTemporaryFile("w", dir=path.parent, encoding="utf-8", delete=False) as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    Path(f.name).replace(path)


def text_key(text):
    # 保留词边界、否定、数字、小数点及问号等影响读法的标点。
    text = unicodedata.normalize("NFKC", text).casefold()
    text = text.translate(str.maketrans("’‘“”–", "''\"\"-"))
    return re.sub(r"\s+([,.;:?!])", r"\1", " ".join(text.split()))


def dialogue(folder):
    data = read_json(folder / "dialogue.json")
    if not isinstance(data, dict) or not isinstance(data.get("turns"), list):
        raise ValueError("dialogue.json 需要 page 和按完整对话排列的 turns 数组")
    page = data.get("page")
    if not isinstance(page, str) or not re.fullmatch(r"[1-9]\d*/[1-9]\d*", page):
        raise ValueError("请填写实际页码，如 11/44")
    current_page, total = map(int, page.split("/"))
    if current_page > total:
        raise ValueError("当前页码超过总页数")
    turns = []
    for n, item in enumerate(data["turns"], 1):
        if (not isinstance(item, dict) or item.get("turn", n) != n or
                not all(isinstance(item.get(k), str) and item[k].strip() for k in ("role", "text"))):
            raise ValueError(f"请核对第 {n} 轮顺序、角色和台词")
        turns.append(dict(turn=n, role=item["role"].strip(), text=item["text"].strip()))
    roles = list(dict.fromkeys(t["role"] for t in turns))
    if len(roles) < 2 or len({r.casefold() for r in roles}) != len(roles):
        raise ValueError("需有至少两个名称明确的角色，大小写保持一致")
    selectable = data.get("selectable")
    if (not isinstance(selectable, list) or not selectable or
            not all(isinstance(r, str) and r.strip() in roles for r in selectable)):
        raise ValueError("selectable 应为从选角窗口核实的非空角色名数组，每个名字都须有台词")
    selectable = [r.strip() for r in selectable]
    if len(set(selectable)) != len(selectable):
        raise ValueError("selectable 中的角色名重复，请核实选角窗口")
    current = folder / "text.json"
    if current.exists() and read_json(current) != [t["text"] for t in turns]:
        raise ValueError("本页 text.json 与完整对话顺序或原文冲突，请分开建档")
    return page, turns, selectable


def inspect_audio(folder, row, style, score=None):
    path = folder / f"{row:02}_{style}.wav"
    if path.is_symlink() or not path.is_file() or path.resolve().parent != folder:
        raise ValueError(f"未找到可用的本地文件 {path.name}")
    with path.open("rb") as stream:
        digest = hashlib.sha256()
        for chunk in iter(lambda: stream.read(65536), b""):
            digest.update(chunk)
        stream.seek(0)
        with wave.open(stream, "rb") as audio:
            if (audio.getnchannels(), audio.getsampwidth(), audio.getframerate(),
                    audio.getcomptype()) != (1, 2, 22050, "NONE"):
                raise ValueError("请转换为 22050 Hz、单声道、16 位 PCM WAV")
            count = audio.getnframes()
            size, sound = 0, False
            for chunk in iter(lambda: audio.readframes(32768), b""):
                size += len(chunk)
                sound = sound or any(chunk)
            duration_ms = round(count * 1000 / 22050)
            if size != count * 2 or duration_ms < 1 or not sound:
                raise ValueError("音频为空、截断或全静音")
    return dict(wav=str(path), style=style, duration_ms=duration_ms,
                sha256=digest.hexdigest(), source_score=score)


def history(source, wanted):
    if not source:
        return {}
    lines = read_json(source / "text.json")
    if isinstance(lines, str):
        lines = [lines]
    if not isinstance(lines, list) or not lines or not all(isinstance(s, str) and s.strip() for s in lines):
        raise ValueError("来源 text.json 缺少完整台词")
    scores = defaultdict(list)
    log = (source / "attempts.txt").read_text(encoding="utf-8-sig")
    for i, raw in enumerate(log.splitlines(), 1):
        if not raw.strip():
            continue
        m = re.fullmatch(rf"{re.escape(source.name)}\s+(\d+)\s+([a-zA-Z0-9_-]+)\s+(\d+)", raw.strip())
        if not m or not 1 <= int(m[1]) <= len(lines) or not 0 <= int(m[3]) <= 100:
            raise ValueError(f"来源 attempts.txt 第 {i} 行格式或范围异常，请先核实或不传 --source")
        row = int(m[1])
        key = text_key(lines[row - 1])
        if key in wanted:
            scores[key, row, m[2]].append(int(m[3]))
    # 同一 WAV 有多次实测时，先看最低分，再比较均分、次数和末次分。
    def rank(item):
        values = item[1]
        return min(values), sum(values) / len(values), len(values), values[-1]

    best = {}
    for (key, row, style), values in sorted(scores.items(), key=rank, reverse=True):
        if key in best or not values[-1]:
            continue
        try:
            best[key] = inspect_audio(source, row, style, values[-1])
        except (OSError, ValueError, EOFError, wave.Error) as error:
            print(f"跳过来源第 {row} 行 {style}，{error}")
    return best


def choose(turns, selectable, matches, goal):
    costs = {}
    for role in selectable:
        rows = [t for t in turns if t["role"] == role]
        tokens = [re.findall(r"(?:[a-zA-Z]\.){2,}|[a-zA-Z0-9]+(?:['’‘-][a-zA-Z0-9]+)*", t["text"]) for t in rows]
        total = sum(map(len, tokens))
        peak = max(map(len, tokens))
        long = sum(len(w) >= 8 for row in tokens for w in row)
        candidates = (matches.get(text_key(t["text"])) for t in rows)
        covered = sum(c["source_score"] >= goal for c in candidates if c)
        costs[role] = total + peak + long + len(rows) - covered
        print(f"{role}　{len(rows)} 轮，{total} 词，最长 {peak} 词，长词 {long}，"
              f"历史候选末次达目标 {covered}/{len(rows)}")
    return min(costs, key=costs.get)


def retained_audio(old, page, turns, role):
    if old.get("page") != page or old.get("role") != role or len(old["turns"]) != len(turns):
        raise ValueError("--keep 仅适用于同页、同角色、同一篇对话")
    retained = {}
    for original, turn in zip(old["turns"], turns):
        n = turn["turn"]
        if not isinstance(original, dict) or any(original.get(k) != v for k, v in turn.items()):
            raise ValueError(f"旧计划第 {n} 轮角色、原文或顺序不同")
        if turn["role"] != role:
            if "wav" in original:
                raise ValueError(f"旧计划第 {n} 轮不应绑定对方音频")
            continue
        if not old["ready"] and set(original) == set(turn):
            continue  # 初次备音尚未补齐的轮次
        # 历史候选文件名中的行号可能与对话全局轮次不同，逐个核实原路径和校验值。
        path = Path(str(original.get("wav", "")))
        m = re.fullmatch(r"([0-9]+)_([A-Za-z0-9_-]+)\.wav", path.name)
        if not path.is_absolute() or not m or m[2] != original.get("style"):
            raise ValueError(f"旧计划第 {n} 轮的音频路径或样式无效")
        try:
            meta = inspect_audio(path.parent, int(m[1]), m[2], original.get("source_score"))
        except (OSError, ValueError, EOFError, wave.Error) as error:
            raise ValueError(f"旧计划第 {n} 轮音频不可用，{error}") from error
        if any(original.get(k) != v for k, v in meta.items()):
            raise ValueError(f"旧计划第 {n} 轮的音频内容、路径或时长已改变")
        retained[n] = meta
    return retained


def make_plan(args, folder, old):
    page, turns, selectable = dialogue(folder)
    matches, retained = {}, {}
    if args.keep:
        if not old:
            raise ValueError("--keep 需要本页已有 plan.json")
        role = args.role or old.get("role")
        goal = resolve_goal(args.goal if args.goal is not None else old.get("goal"))
        retained = retained_audio(old, page, turns, role)
        if args.source:
            print("--keep 沿用旧计划，忽略 --source，不重新选音。")
    else:
        goal = resolve_goal(args.goal)
        source = args.source.resolve(strict=True) if args.source else None
        if source == folder:
            raise ValueError("--source 应指向单独的已核实跟读页")
        matches = history(source, {text_key(t["text"]) for t in turns if t["role"] in selectable})
        suggested = choose(turns, selectable, matches, goal)
        print(f"建议 {suggested}。")
        role = args.role or suggested
    if role not in selectable:
        raise ValueError(f"指定角色不在可选名单中，当前可选 {'、'.join(selectable)}")
    own = {t["turn"]: t for t in turns if t["role"] == role}
    overrides = {}
    for value in args.use:
        m = re.fullmatch(r"([0-9]+)=([a-zA-Z0-9_-]+)", value)
        if not m or int(m[1]) not in own or int(m[1]) in overrides:
            raise ValueError(f"--use {value} 须指向本人未重复指定的全局轮次，如 3=K86")
        overrides[int(m[1])] = m[2]

    print(f"计划使用 {role}。历史分仅供选音，不能证明本页得分。")
    missing = []
    for n, turn in own.items():
        meta = retained.get(n) if args.keep else matches.get(text_key(turn["text"]))
        if n in overrides:
            try:
                meta = inspect_audio(folder, n, overrides[n])
            except (OSError, ValueError, EOFError, wave.Error) as error:
                if args.keep:
                    raise ValueError(f"第 {n} 轮替换失败，{error}") from error
                print(f"第 {n} 轮指定文件不可用，{error}")
                meta = None  # 显式替换失败时不能退回旧音频。
        if not meta:
            missing.append(str(n))
            print(f"待补第 {n} 轮　{turn['text']}")
            continue
        turn.update(meta)
        score = meta["source_score"]
        origin = "本页指定" if score is None else f"来源末次 {score} 分" + ("，低于目标" if score < goal else "")
        print(f"第 {n} 轮　{meta['style']}　{meta['duration_ms']} ms　{origin}　{meta['wav']}")
    if missing:
        print(f"尚未就绪。请按全局轮次 {','.join(missing)} 补齐本页 WAV，再用 --use 逐个指定。")
    return dict(page=page, role=role, goal=goal, ready=not missing, turns=turns)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="含 dialogue.json 的角色扮演页目录")
    parser.add_argument("--source", type=Path, help="已核实的跟读页目录")
    parser.add_argument("--goal", help="例如 97 或 '>97'，省略时读取 settings.json")
    parser.add_argument("--role", help="使用指定角色，省略时选建议角色")
    parser.add_argument("--use", action="append", default=[], help="本页全局轮次=样式，可重复")
    parser.add_argument("--keep", action="store_true", help="复核旧计划并保留已绑定的音频，只替换 --use 指定的轮次")
    parser.add_argument("--save", action="store_true", help="写入 text.json 并更新 plan.json")
    args = parser.parse_args()
    try:
        folder = args.folder.resolve(strict=True)
        output = folder / "plan.json"
        old = None
        if (args.save or args.keep) and output.exists():
            old = read_json(output)
            if not isinstance(old, dict) or type(old.get("ready")) is not bool or not isinstance(old.get("turns"), list):
                raise ValueError("已有 plan.json 不是角色扮演计划，请另建本题目录")
            if args.save and old["ready"]:
                # 失败时禁止误用旧计划，保留原音频绑定以便修复后重新核验。
                publish(output, dict(old, ready=False))
        plan = make_plan(args, folder, old)
        if args.save:
            texts = folder / "text.json"
            if not texts.exists():
                publish(texts, [t["text"] for t in plan["turns"]])
            publish(output, plan)
            print(f"已保存 {output}，ready={plan['ready']}")
        else:
            print(f"预览完成，ready={plan['ready']}，未写入文件。")
        return 0 if plan["ready"] else 1
    except (OSError, ValueError, RuntimeError) as error:
        parser.error(f"无法生成计划，{error}")


if __name__ == "__main__":
    raise SystemExit(main())
