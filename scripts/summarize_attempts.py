"""只读汇总清华社录音日志。支持 work 目录及包含 work/ 的交接 ZIP。"""

import argparse
import json
import re
from pathlib import Path
from zipfile import BadZipFile, ZipFile


def resolve_goal(value):
    """将用户输入转换为网页上最低可接受的整数分。"""
    if value is None:
        settings = Path(__file__).resolve().parents[1] / "settings.json"
        config = json.loads(settings.read_text(encoding="utf-8-sig"))
        value = config.get("default_goal") if isinstance(config, dict) else None
        if type(value) is not int:
            raise ValueError("settings.json 的 default_goal 应为整数")
    raw = re.sub(r"\s+", "", str(value))
    match = re.fullmatch(
        r"(?:分数|得分|成绩)?(>=|≥|至少|不低于|大于等于|大于或等于|>|超过|高于|大于)?([0-9]{1,3})分?(以上)?",
        raw,
    )
    if not match:
        raise ValueError("请指定整数目标，如 97、至少97分、97分以上或超过97分")
    op, number, suffix = match.groups()
    strict = op in (">", "超过", "高于", "大于")
    if strict and suffix:
        raise ValueError("请明确是否包含目标分")
    minimum = int(number) + int(strict)
    if minimum > 100:
        raise ValueError("最低达标分须为 0 至 100 的整数")
    return minimum


def read_page(source, tag):
    if not re.fullmatch(r"[A-Za-z0-9_-]+", tag):
        raise ValueError("页面代号只允许英文字母、数字、下划线和连字符")

    def read(open_file):
        result = []
        for name in ("text.json", "attempts.txt"):
            with open_file(name) as stream:
                data = stream.read(2_000_001)
            if len(data) > 2_000_000:
                raise ValueError(f"{name} 超过 2 MB，请先核实来源")
            result.append(data.decode("utf-8-sig"))
        return result

    if source.is_dir():
        return read(lambda name: (source / tag / name).open("rb"))
    with ZipFile(source) as archive:
        def open_member(name):
            path = f"work/{tag}/{name}"
            if archive.namelist().count(path) != 1:
                raise ValueError(f"压缩包中缺少或重复包含 {path}")
            return archive.open(path)

        return read(open_member)


def pending_rows(source, tag):
    """只查本页未决标记的文件名，不把未确认的成绩写进历史。"""
    if source.is_dir():
        names = [p.name for p in (source / tag).glob("pending-*.json")]
    else:
        prefix = f"work/{tag}/"
        with ZipFile(source) as archive:
            names = [n[len(prefix):] for n in archive.namelist() if n.startswith(prefix)]
    return {int(m[1]) for name in names if (m := re.fullmatch(r"pending-(\d+)\.json", name))}


def summarize(tag, texts, log, goal, pending=()):
    lines = json.loads(texts)
    if isinstance(lines, str):  # PowerShell 将只有一行的原文序列化为字符串
        lines = [lines]
    if not isinstance(lines, list) or not lines or not all(
        isinstance(line, str) and line.strip() for line in lines
    ):
        raise ValueError("text.json 应包含非空的逐行原文")
    rows = [[] for _ in lines]
    for index, line in enumerate(log.splitlines(), 1):
        if not line.strip():
            continue
        match = re.fullmatch(
            rf"{re.escape(tag)}\s+([0-9]+)\s+([A-Za-z0-9_-]+)\s+([0-9]+)", line.strip()
        )
        if not match:
            raise ValueError(f"attempts.txt 第 {index} 行格式或页面代号错误")
        number, style, score = match.groups()
        if not 1 <= int(number) <= len(rows) or not 0 <= int(score) <= 100:
            raise ValueError(f"attempts.txt 第 {index} 行的行号或分数越界")
        rows[int(number) - 1].append((int(score), style))

    output = [f"目标 ≥ {goal} 分，按每行末次记录判断。", "行号\t末次分\t最高分\t末次音色\t尝试次数\t结果"]
    latest = []
    for number, row in enumerate(rows, 1):
        if number in pending:
            output.append(f"{number}\t待核实\t—\t—\t\t{len(row)}\t\t有未决录音，不沿用旧分")
            continue
        if not row:
            output.append(f"{number}\t无记录\t—\t—\t\t0\t\t待核实")
            continue
        score, style = row[-1]
        latest.append(score)
        result = "达标" if score >= goal else "未达标"
        output.append(f"{number}\t{score}\t{max(row)[0]}\t{style}\t\t{len(row)}\t\t{result}")
    output.append(f"可核对末次记录的有 {len(latest)}/{len(rows)} 行，日志共 {sum(map(len, rows))} 次尝试。")
    if latest:
        passed = sum(score >= goal for score in latest)
        output.append(f"有记录行的末次最低分为 {min(latest)}，其中 {passed} 行达到 {goal} 分。")
    output.append("仅反映本地日志的写入顺序，无法据此确认网页当前成绩或提交状态。")
    return "\n".join(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, metavar="work目录或ZIP")
    parser.add_argument("tag", metavar="页面代号", help="例如 u1i")
    parser.add_argument("--goal", metavar="目标分", help="如 97、'>97' 或 '超过97分'，省略时读 settings.json")
    args = parser.parse_args()
    try:
        goal = resolve_goal(args.goal)
        texts, log = read_page(args.source, args.tag)
        report = summarize(args.tag, texts, log, goal, pending_rows(args.source, args.tag))
    except (OSError, BadZipFile, ValueError, RuntimeError) as error:
        parser.error(f"无法可靠汇总，{error}")
    print(f"来源 {args.source}　页面 {args.tag}")
    print(report)


if __name__ == "__main__":
    main()
