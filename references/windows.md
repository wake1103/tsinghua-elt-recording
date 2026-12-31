# Windows 现场核验

> 浏览器通道说明：本页命令与脚本针对**本机已登录的 Edge 窗口**。WorkBuddy 内置浏览器（IAB）不能作为录音端或提交端，原因与只读用法见 [浏览器兼容性](browser-compat.md)。

## 查看进度

在已登录的 Edge 中用 PowerShell 7 和 .NET `UIAutomationClient` 读取辅助功能树。通过 `msedge` 的非零主窗口句柄、窗口标题及 `Document`“清华社英语在线”确定课程窗口。多个候选时核实目标，登录失效就让用户自行登录。看不到桌面时按环境规则处理权限，不另建浏览器配置或改用曾报 `-90009` 的微信小程序。

- 核对单元、栏目、页码和题型。按行关联角色、整段原文、图标状态和“数字＋分”。已评分文本可能拆成单词，按阅读顺序拼回整段。扬声器为原音，麦克风为录音。不要把解析百分比或目录完成率当分数。
- 角色扮演按本页角色列表和实际台词顺序运行[连续对话流程](role-play.md)。只处理所选角色，不套用下方“授权后逐条操作”。发音题也要重新核对控件与评分方式。
- 目录收起或滚动后重新找元素。优先使用实际支持的 `ScrollItemPattern` 和 `InvokePattern`。旧版 `edge.ps1` 的点击逻辑依赖原机窗口尺寸 2582 × 1550、特定位置和缩放比例。不要为适配旧坐标盲目移动窗口或试点。

**只读方式优先直接查看辅助功能树。** 原工作目录中 `course.ps1 -List` 会列出页面元素，`-Menu` 列当前可见目录。两者都可能覆盖 `currentview.png` 和 `<Tag>-last.png`，不要在只读检查中使用。若任务允许保存截图，先审阅实际脚本并保护已有证据。

[reading_analysis.psm1](../scripts/reading_analysis.psm1) 提供只读的 `Get-EltView` 和 `Get-EltReadingRow`。加载 UIAutomationClient、UIAutomationTypes 并导入模块后，传入已确认的课程窗口句柄、页码、题型和本页原文。

```powershell
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
Import-Module "$skill\scripts\reading_analysis.psm1" -Force
$lines = @(Get-Content -Raw -LiteralPath "$folder\text.json" | ConvertFrom-Json)
$view = @(Get-EltView $handle)
foreach ($row in 1..$lines.Count) {
    $state = Get-EltReadingRow $view $page $title $lines $row
    $state | Select-Object @{Name='Row';Expression={$row}},Matched,Blank,Score,HasResult,Busy,Stops
}
```

屏外麦克风保留行号。只用可见的原文与同一行的分数、解析作判断。只有 `Matched` 且 `Blank` 才能考虑未录，`Score=-1` 单独出现可能只是无法读分。视口不足时先滚动重定位。课程页可能在收起解析后仍保留隐藏分项，页面右侧的 W、A+ 及隐藏下载提示也会混入相同高度，不能只按纵坐标拼原文。

## 音频设备

只在设备排查或授权录音时检查。发送端须为 **CABLE Input (VB-Audio Virtual Cable)**，Edge 的接收端须为 **CABLE Output (VB-Audio Virtual Cable)**。核对 `edge://settings/content/microphone` 和课程站点权限。不要切换 Windows 默认设备、调用 `Set-TupCable`、安装驱动或改变其他站点权限。

在已核实的 `work` 上一级目录中，先审阅 `routing.ps1`、`mix.cs` 和 `defaults.json`。设备标识仅对当时的机器有效。以下命令查询会话，不播放音频。

```powershell
. .\work\routing.ps1
[Mixer]::Sessions($vbOut)
Get-Process -Name msedge | Select-Object Id, ProcessName
```

会话为以空白分隔的 `进程号:状态`。按冒号分开，精确匹配当前全部 Edge 进程号和状态 `1`，包括音频子进程。确认实际虚拟接收端有活跃 Edge 会话，同时核对当前实体输入端点没有被 Edge 使用。旧设备清单可能不全。单个活跃进程无法证明是哪一页在录音，还需核对目标页和同一行的控件。无法确认路由、已有其他录音或存在冲突时暂停。

## 授权后逐条操作

[reading_once.ps1](../scripts/reading_once.ps1) 适用于能同时定位逐行麦克风、同行分数与“解析”，且文档中存在 Submit 按钮的跟读页。新页先核对课程、单元、页码、原文与未提交状态。只操作用户指定范围。角色扮演另走[连续流程](role-play.md)。

`$work` 是已审阅的本机模型、`mix.cs` 所在目录，`$folder` 是本次可写的页目录。二者可以分开。网页已重置为空白、旧页仍有日志时新建一份页目录，核对原文后仅复用相符的 WAV，不把旧日志并入新一轮。以下沿用 Unit 8 的示例，实际调用替换相应参数。

```powershell
$skill = (Resolve-Path .\tsinghua-elt-recording).Path
$work = "$HOME\Documents\Codex\2026-12-19\95\work"
$folder = (Resolve-Path .\work\u8ai47).Path
$once = Join-Path $skill 'scripts/reading_once.ps1'
$one = @{
    Work=$work; Folder=$folder; Page='10/47'; Title='Listen and repeat.'
    Row=4; Goal=97; ExpectedScore=-1; Style='H95_link'
    Change='首读，已核对本行全文和音频'
}
& $once @one
```

1. **默认只读。** `-ExpectedScore -1` 表示确认本页该行未录。脚本检查完整原文、活动录音、当前分和 `04_H95_link.wav` 等对应文件的格式与时长，不点击、不播放、不记录尝试。真实 0 分、待核验、已达标或文件缺失会中止。听感、音素与首尾留白仍须核对。
2. **重录前**先[复盘当前结果](score-feedback.md)。将 `$one.ExpectedScore` 设为现分，`$one.PreviousStyle` 设为上一版代号，`$one.Style` 与 `$one.Change` 分别换为唯一的新候选和改动。预检会执行 `-CheckNext`。实录前再次核对五项和可识别的词色。当前分或分项变了先复核。
3. **获得录音授权并核实路由后**执行一次 `& $once @one -Live`。仅当允许保存本地行截图时加 `-SaveEvidence`。逐句入口要求录前已能确认 Edge 的 CABLE Output 活跃会话，且没有其他输入或虚拟线冲突。若设备只在点击后初始化，先检查浏览器选定的输入和站点权限，勿以试录代替检查。
4. 入口与角色扮演共用发送互斥锁，借助 [role_audio.ps1](../scripts/role_audio.ps1) 检查路由。只调用本行的 InvokePattern。确认同一行出现“停止”后默认留出 650 毫秒缓冲，再次核实状态并同步向 CABLE Input 发送这一个 WAV。参数 `-WarmupMs` 只控制缓冲时间。首词标色且完整度偏低时先查录音首尾。不要只靠延时判断录音已经开始。
5. 入口只对本次同一行点一次停止并复查。连续三次读到稳定结果且有新回执后，自动追加一条 `attempts.txt`，并将待核验文件改名为 `receipt-行号-时间-依据-分数.json`。低分自动查解析，确认本次橙词后用 `reading_feedback.ps1 -Orange … -Save` 完成复盘。已达标时自动保存成绩。此入口没有提交和翻页功能。

## 中断与同分复核

- 启动前写入 `pending-行号.json`，记录页码、原文、旧分、样式、音频摘要及可核实的旧分项与词色。遇到中断，先核实是否有仍在运行的进程、播放或“停止”。只处理确认属于这次的活动录音。强制结束进程时清理代码可能没有运行。
- 同分只有两类自动证据。第一类是在本行观察到评分中并结束。第二类是同页、同行、同原文且总分相同的两次完整解析中，五项至少一项有变化。全页提示、节点 ID 更新、短暂空白和等待时长均不构成回执。词色变化会提示人工对照，未知颜色不能当作全绿。
- 恢复时核对待核验文件、现有日志末条与本轮新回执。确有新分且尚未写入时按 `页面代号 行号 样式 分数` 补一次，已写过不再追加。确认已经停止和本轮结果后，把该待核验文件更名归档，再按本轮实分复盘。已证明根本未启动的尝试单独归档，不写分。无法核实则保留待核验文件，暂停该行，禁止为通过检查而清除记录。
- 若已有 `receipt-*.json` 且本轮低分解析因遮挡、滚动或权限出错，复查同行分数后只重新运行 [reading_feedback.ps1](../scripts/reading_feedback.ps1)，不要再次执行 `-Live`。

## 异常处理

| 现象 | 处理 |
| --- | --- |
| `Edge covered`、`Moved`、`Recorder did not start`、发送失败 | 停止播放，复查该行是否延迟启动。仅结束本次可确定归属的录音。无法确认停止时立即提醒用户检查，不连续点击。 |
| `No scoring result`、旧分仍在、质量报错 | 重读目标行及解析，区分一般提示与结果失效。保留已达标记录，不能确认有效分就暂停。 |
| Submit 后自动跳页 | 先查新页是否正在录音，确认仍走虚拟线。若本次跳转意外启动了录音，安全结束它，不继续播放或作答。若归属不明，先提醒用户。 |
| Edge 退出或页面消失 | 不假定已保存。仅在原任务范围内恢复同一配置的 Edge，核对原页回执、Retry、保留分和目录状态，不重复提交。 |

完成后不留播放或循环任务。需要恢复浏览器输入时，先确认用户意愿，并确认课程页不会采集实体麦克风。

## 审阅旧脚本时的检查点

- **设备与返回值。** ZIP 版 `course.ps1` 和 `edge.ps1` 的旧试录分支把 PID 写死。原机较新 `course.ps1` 的 `Get-ActiveEdgePids` 和 `Confirm-Cable` 可供对照。校验函数成功时不要向 PowerShell 成功输出流写字符串，异常用 `throw`，诊断用 `Write-Verbose`。`Record-Reading` 的成功结果应为单个整数，避免比较数组时误判。
- **试录。** `-Rows` 不带 `-Send` 也会实际录音，默认可能连续重录。旧版取全页第一个“停止”，把任意正分视为新结果。不要直接用这一分支完成录音。
- **低分。** 原机 `tools/try.ps1` 录完只筛选 `metrics.ps1` 的 Accuracy 行，未负责展开本行面板。`pron.ps1 -ExplainRow` 也可能点到全页第一个“解析”。这些命令不能作为复盘结果，禁止用它们循环试音。
- **提交。** 旧版 `-Send` 固定按 95 分判断，即便设置 `-Goal 97` 也可能放行 95 分。未检查待评分、活动录音或回执，不要用它代替逐项核验。`-Next`、`-Pick` 和 `-Retry` 也不是已验证的导航功能。
