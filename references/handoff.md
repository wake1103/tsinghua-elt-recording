# 在这台电脑上接手

## 选择资料来源

优先使用用户指定的来源。未指定时，查找项目里的 `TUP-Agent-Handoff.zip`、已解压的 `work` 目录，或这次交接注明的原机目录 `$HOME\Documents\Codex\2026-12-19\95\work`。后者可能保留打包之后的记录和模型。不同副本分别核对，不把旧包解压覆盖到现有目录。

读取 `work/<页面代号>/text.json` 和 `attempts.txt` 时，可用随 Skill 提供的 [summarize_attempts.py](../scripts/summarize_attempts.py)。脚本只用 Python 3 标准库，直接读取目录或 ZIP，不解压文件，不执行附件。以下 PowerShell 示例从同时包含 Skill 文件夹和交接 ZIP 的项目目录运行。如果 Skill 已安装到其他位置，改用本次实际加载的目录。

```powershell
$skill = Resolve-Path -LiteralPath '.\tsinghua-elt-recording'
$reader = Join-Path $skill 'scripts\summarize_attempts.py'
python -X utf8 $reader '.\TUP-Agent-Handoff.zip' u1i
python -X utf8 $reader "$HOME\Documents\Codex\2026-12-19\95\work" u1i --goal 97
```

只运行与指定来源对应的命令。`--goal 97` 包含 97 分，`--goal '>97'` 要求至少 98 分。已指定任务目标时显式传入，省略时读取 [settings.json](../settings.json) 中的默认值。上例第二条复核的是历史目标 97。比较两个来源时使用相同目标。

日志按写入顺序记录页面代号、行号、语音代号、分数。日志可能漏掉手工操作，也可能留下旧分。无记录不等于零分或未录。缺文件或数据异常时，报告来源和缺口，不用另一个副本静默补齐。

## 2026 年 12 月 19 日的资料对照

本次课程为《新世界交互英语》学生用书 3，Unit 1 Conservation，Goal A。用户在原交接中说明该课程的老师允许合成语音。这个说明仅适用于对应课程。

| 来源 | 当时观察到的内容 |
| --- | --- |
| 交接 ZIP，22 时 40 分 | Conversation I，10/44，Listen and repeat，代号 `u1i`，8 条。第 1、3、4 条日志末次为 97、90、93，其余无记录。当时尚未提交。 |
| 原机 `u1i/attempts.txt`，22 时 54 分 | 同页第 1 至 8 条末次依次为 97、97、97、97、97、98、97、98。第 2 条的四个句子共用一个录音按钮。 |
| 原机 `beforeSubmit.png` 和 `afterSubmit.png` | 同一页底部从 Submit 变为 Retry，已显示的分数保留。这是当时提交后的画面，无法证明当前账号状态。 |
| 原机 `u1i-last.png`，22 时 55 分 | 实际已是 Conversation J，11/44，Role play，显示 Dan 和麦克风图标。文件名沿用了前一页的代号。ZIP 中的同名图更早。 |
| 后续交接说明 | 曾在第 11 页第一行观察到“停止”，随后 Edge 退出。截图和文字可能记录不同瞬间。第 11 页是否留有录音及第 10 页平台端最终状态都要重新核实。 |

用户要求接续这次课程时，优先看现有页面是否正在录音，不要按旧包直接去录第 3 条。只有授权范围包含后续页面时，才核对角色扮演、Goal B 下的 Pronunciation 或其他单元。角色扮演和跟读可能使用相同对话，分别建档，不沿用录音行号。
