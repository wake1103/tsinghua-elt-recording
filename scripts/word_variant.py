"""在已核对的完整音素中只替换一处。默认预览，显式指定本机合成脚本才生成 WAV。"""

import argparse
import json
import re
import subprocess
import sys
import wave
from pathlib import Path


def prepare(args):
    if args.row < 1 or not re.fullmatch(r"[A-Z][0-9]{2}[a-zA-Z0-9_-]*", args.base):
        raise ValueError("请核对行号和原 Kokoro 样式，如 K86 或 K86_w02v1")
    label = re.fullmatch(r"w([0-9]+)v[0-9]+", args.variant)
    if not label:
        raise ValueError("变体请用词序和版本号命名，如 w06v1")
    folder = args.folder.resolve(strict=True)
    lines = json.loads((folder / "text.json").read_text(encoding="utf-8-sig"))
    if isinstance(lines, str):
        lines = [lines]
    if not isinstance(lines, list) or args.row > len(lines) or not isinstance(lines[args.row-1], str):
        raise ValueError("原文与行号不符")
    words = re.findall(r"(?:January|February|March|April|May|June|July|August|September|October|November|December) +[0-9]{1,2}(?:st|nd|rd|th)\b|(?:[a-zA-Z]\.){2,}|[a-zA-Z0-9]+(?:['’‘-][a-zA-Z0-9]+)*", lines[args.row-1])
    position = int(label[1])
    if not 1 <= position <= len(words):
        raise ValueError("目标词序超出原文范围")
    prior = folder / f"{args.row:02}_{args.base}.ph.txt"
    original = args.phonemes
    if prior.exists():
        saved = prior.read_text(encoding="utf-8-sig").strip()
        if original is not None and original != saved:
            raise ValueError("输入和上一版保存的音素不符，请核实基准")
        original = saved
    if not original or not original.strip():
        raise ValueError("首次请用 --phonemes 提供上一版完整音素串")
    old, new = args.edit
    if not old.strip() or not new.strip() or old == new or old not in original or original.find(old) != original.rfind(old):
        raise ValueError("替换片段需唯一且有变化，请带上左右文以区分重复词")
    revised = original.replace(old, new, 1)
    style = args.base[:3]
    target = folder / f"{args.row:02}_{style}_{args.variant}.wav"
    record = target.with_suffix(".ph.txt")
    if target.exists() or record.exists():
        raise ValueError("变体名已被使用，不覆盖原文件")
    print(f"第 {position} 词 {words[position-1]}    {args.base} → {target.stem}    {old} → {new}")
    print(revised, flush=True)
    if not args.render_with:
        return

    engine = args.render_with.resolve(strict=True)
    if engine.name != "phon_wav.py":
        raise ValueError("请指定已核对的本机 phon_wav.py")
    config = engine.parent / "ttsdeps/kokoro_onnx/config.json"
    vocab = json.loads(config.read_text(encoding="utf-8-sig"))["vocab"]
    unknown = set(revised).difference(vocab)
    if unknown or not 0 < len(revised) < 510:
        raise ValueError(f"检查音素长度或模型不支持的字符 {sorted(unknown)}")
    # 已核对的 phon_wav.py 接受绝对页目录，保留上一版标志已产生的实际音素。
    subprocess.run([sys.executable, "-B", "-X", "utf8", str(engine), str(folder),
                    str(args.row), style, args.variant, revised], check=True)
    with wave.open(str(target), "rb") as audio:
        if audio.getnframes() <= 0:
            raise ValueError("生成的 WAV 没有音频帧")
    with record.open("x", encoding="utf-8") as stream:
        stream.write(revised + "\n")
    print(f"已保存 {target} 和 {record.name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="本页目录 work/<tag>")
    parser.add_argument("row", type=int)
    parser.add_argument("base", help="核实过的上一版样式")
    parser.add_argument("variant", help="本轮唯一后缀，如 w06v1")
    parser.add_argument("--phonemes", help="完整音素串，默认读取上一版 .ph.txt")
    parser.add_argument("--edit", nargs=2, required=True, metavar=("原片段", "新片段"))
    parser.add_argument("--render-with", type=Path, help="显式调用已审阅的本机 phon_wav.py")
    try:
        prepare(parser.parse_args())
    except (ValueError, KeyError, OSError, wave.Error, EOFError, subprocess.CalledProcessError) as error:
        parser.error(f"停止生成，{error}")


if __name__ == "__main__":
    main()
