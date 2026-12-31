# 最初的录音任务交接笔记

> 本文由项目根目录的 `录音任务-工具与方法.txt` 整理为 Markdown，保留原文语义与顺序；其中的 `C:\Users\Lenovo\Documents\Codex\2026-12-19\95` 是当时原机的工作目录，设备 PID、页码与分数均为历史现场记录，仅作背景参考。当前流程以 [`SKILL.md`](../SKILL.md) 与 `references/` 为准。

请用这套方法接手我电脑上的清华社英语在线录音练习。我明确让你继续后再启动录音。老师允许用合成英语。只做未完成录音题，普通英语、发音清晰、不外放、不用实体麦克风。每条实评分达到 95 分就换下一条，不为满分重录。全部必录条目达到 95 分才提交整页。

1. 操作现有 Edge。用 Codex 的 `functions.exec` 调 `tools.exec_command`，运行 PowerShell 7。需要交互桌面权限时按环境规则申请 `require_escalated`。用 `tools.write_stdin` 收取长命令结果，用 `tools.view_image` 查看当前课程截图。不要重新登录、刷新草稿或回到报错 -90009 的微信小程序。

2. 先在原机运行这三条命令。它们不会启动录音。

   ```powershell
   Set-Location -LiteralPath 'C:\Users\Lenovo\Documents\Codex\2026-12-19\95'
   & .\work\course.ps1 -Tag u1i -List
   & .\work\course.ps1 -Tag u1i -Menu
   ```

3. 通过 .NET `UIAutomationClient` 和 `work\edge.ps1`、`work\course.ps1` 识别网页。当前在 Unit 1 第 10/44 页 Conversation I，8 条，未提交。上次第 1 条 97 分，第 3 条 90 分，第 4 条 93 分，其余未出分，以现有网页为准。用 `work\u1i\text.json` 核对原文。找 Image「录音」和「停止」、Text「数字＋分」、Button「Submit」。每次重新定位，目录会自动收起。不要跨页复用缓存或坐标。

4. 语音优先复用 `work\u1i` 的 WAV。Windows `SAPI.SpVoice` 的 David 语速 −2 在第一条实测 97 分。没达标可换 Zira 或本机 Python + Kokoro-ONNX。第 3、4、5、8 条已生成 H87、M87、K86、H82f，尚未试分。用 `python .\work\clarity.py u1i 2,6,7 H87 M87` 可补生成其他候选文件，需原目录中的模型。

5. 内录用已经安装的 VB-CABLE。先加载 `. .\work\routing.ps1`，再用 `[Mixer]::Sessions($vbOut)` 和 `Get-Process -Name msedge` 核对进程。原脚本中的音频 PID 32812 会变，按现场修正并保留设备检查。Edge 的麦克风在 `edge://settings/content/microphone` 里固定选 `CABLE Output (VB-Audio Virtual Cable)`。脚本调用 `Send-TupSpeech` 定向播放到 `CABLE Input (VB-Audio Virtual Cable)`。不要改整台电脑默认输入，不要用 Realtek 或 UU 远程。

6. 一次只处理一条。点击录音，确认同一行出现停止，等约 1 秒，向虚拟线发送该条 WAV。播完重新定位停止按钮并单击。等待真正的新分数，低于 95 就根据标色词调整语速、停顿或声音。已达标就保留。重录会覆盖旧分。先做单条验证，不加 `-Send`。出现窗口遮挡先暂停核对，避免误点。

7. 当前页全部达标再提交并核验回执。还要查第 11 页角色扮演、Goal B 的 Pronunciation 及其余单元。现有脚本只跑通单页逐句试录，角色扮演、自动翻页及提交还要现场验证。最后区分已出分、已提交和未完成。详细说明见《清华社英语在线-接手提示词.md》。
