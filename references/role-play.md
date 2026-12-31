# 连续角色扮演

一次 Start 对应整篇对话。开始前备齐本人每个气泡的全文和音频，进行中只接话，结束后才看解析。这里的**轮次**是从 1 开始的全篇气泡序号，包含所有发言人。同一人连续说两个气泡仍算两轮，一个气泡有四句话仍是一轮。

## 1. 按当页识别角色

沿用 [Windows 现场核验](windows.md) 的课程、权限和音频要求。以下为 PowerShell 7 片段。`$skill` 指向本技能目录，`$work` 指向已核实的本机工作目录，`$Python310` 指向本机合成环境，`$goal` 是本次最低整数分。先从当前页面取得实际 `$page`，为当前单元、题目和计划新建独立的 `$folder`。不把其他页的角色、行号或当前成绩复制过来。

若进入页面时已经在录音或播放，先核实归属，不能从中途接入。如果只查进度，保持只读，不改变页面状态。

**先查整页的提交状态，包括视口外的页尾。** 出现 `Retry`、最后一次作答记录或已确认完成的标记时，保留原结果，哪怕低于本次目标也不重开。右栏空白、没有“选择角色”按钮或暂时看不到成绩均不能证明未做。若状态有冲突，暂停本页并复核。不要用 `Retry` 打开选角弹窗。

只有确认本题未提交且未录过，或未提交的草稿经第 4 节复核后获准重录，才从“选择角色”进入弹窗。若已自动弹出，直接核对弹窗，先不要点 Start。

```powershell
$scripts = Join-Path $skill 'scripts'
$planner = Join-Path $scripts 'role_plan.py'
$runner = Join-Path $scripts 'role_run.ps1'
$review = Join-Path $scripts 'role_review.py'
$planPath = Join-Path $folder 'plan.json'
. (Join-Path $scripts 'role_view.ps1')
$scene = Get-EltDialogue -Page $page
$scene.selectable
$scene.turns | Format-Table role,text -Wrap
```

核对弹窗所有可选姓名及灰色禁用项，再从第一个气泡核对到页尾，注意旁白、多角色、同一人连续发言、姓名中有空格或数字、重复短句。按署名和内容定位，不按头像外貌、列表次序或奇偶轮判断。若弹窗挡住正文、UIA 只暴露部分内容或布局不匹配，先记下真实选项，在未开始的前提下查看正文，逐屏重叠核对首尾和总轮次，自行整理相同结构。仍有歧义就保留当前页，不猜。

以下只展示数据结构，例子中第 1 轮发言人不可选，第 2、3 轮由同一人发言。实际文件从现场生成。

```json
{
  "page": "8/20",
  "selectable": ["Guide", "Visitor 2"],
  "turns": [
    {"role": "Narrator", "text": "At the station."},
    {"role": "Visitor 2", "text": "Excuse me."},
    {"role": "Visitor 2", "text": "Where is the exit?"},
    {"role": "Guide", "text": "Over there."}
  ]
}
```

核对后将 `$scene | ConvertTo-Json -Depth 6` 以 UTF-8 保存到本题目录的 `dialogue.json`。已有文件先复核，一致可沿用，异页另建目录。实际选角务必提供 `selectable`，避免把不可选发言人纳入排名。

## 2. 自动选角和备音

自动比较每个可选角色的总词数、最长一轮、长词和缺乏达标历史候选的轮数，优先负担小的角色。用户有指定则原样传入 `--role`。同一篇重录优先保持原角色。找不到用户指定的角色就报告实际可选项，不能暗换。

```powershell
$options = @('--goal', $goal)
if ($source) { $options += @('--source', $source) }
if ($requestedRole) { $options += @('--role', $requestedRole) }
& $Python310 -B -X utf8 $planner $folder @options --save
if ($LASTEXITCODE -notin 0,1) { throw '计划生成失败，先核实输入' }
$plan = Get-Content -Raw -Encoding utf8 -LiteralPath $planPath | ConvertFrom-Json
```

- `$source` 可选，指向经核实的逐句跟读目录，含 `text.json`、标准四列 `attempts.txt` 和 WAV。按**整段文字**匹配，不依赖相同行号。核对文件确为历史样式所生成。只复用音频，不能把历史分数当角色扮演得分。没有可靠来源时省略。
- 预览去掉 `--save`。保存时 `text.json` 记录所有气泡，`plan.json` 只给本人轮次绑定文件。退出码 1 表示缺音，`ready=false` 时不能开始。其他错误先消除，不沿用失效计划。
- 缺音时只给本角色缺失的全局轮次生成候选。下例用经核对的 `clarity.py` 和首读样式。若上轮解析有更明确线索，用相应候选。脚本会跳过同名文件，须核实已有文件的内容与来源。

```powershell
$missing = @($plan.turns | Where-Object { $_.role -ceq $plan.role -and !$_.wav })
if ($missing.Count) {
    $style = 'K86'
    & $Python310 -B -X utf8 (Join-Path $work 'clarity.py') $folder ($missing.turn -join ',') $style
    if ($LASTEXITCODE) { throw '候选生成失败' }
    $use = foreach ($t in $missing) { '--use'; "$($t.turn)=$style" }
    & $Python310 -B -X utf8 $planner $folder --keep @use --save
    if ($LASTEXITCODE) { throw '备音仍未完成' }
}
$plan = Get-Content -Raw -Encoding utf8 -LiteralPath $planPath | ConvertFrom-Json
& $runner -PlanPath $planPath
```

最后一条只预检，不访问网页、不播放。核对所有本人轮次的文本、音色、时长、首尾及长段完整性。若已明确有倒计时，先确认能在窗口内自然读完。所用格式为 22050 Hz 单声道 16 位 PCM。预检会比对原文、文件校验值、时长并将音频读入 SAPI 内存流，进程结束时释放。实录进程会在开始前再次预加载。

## 3. 整篇连续接话

先确认教师许可、用户授权、页面未完成、没有活动录音、Edge 已选 CABLE Output，示范音不外放且不会回灌，端点无冲突。不要改变系统默认设备。审阅本机 `mix.cs` 后才用实录模式。未提交草稿已有分数时，先按第 4 节核实目标和解析。

| 运行模式 | 行为 |
| --- | --- |
| 默认 | 只做本地预检，无任何网页操作 |
| `-Replay $eventsPath` | 读 JSON 数组模拟时序，不访问 Edge 或播放。每项含 `ms`、`state`、`turn`，可附 `signal`。状态为 waiting、partner、own、ended，等待和结束的 turn 为 0。时间按本轮开始后的毫秒数递增。 |
| `-Observe` | 只观察 UIA 提示变化并记日志，不点击或发送音频。用于观察已经获准进行的练习，不为观察另开一轮。 |
| `-Live -Work $work` | 显式实录模式。只在已确认开场前的选角弹窗上启动，等待现场提示并仅向虚拟线送音。 |

由执行者在一个独立的 PowerShell 会话运行以下命令，保持该进程运行，使用短时间返回的命令会话取得就绪信息。**不要同步等到它退出才点 Start**。执行者在另一个会话操作同一已登录窗口。不要让用户逐句发指令。

```powershell
& $runner -PlanPath $planPath -Live -Work $work
```

1. 等出现“音频已备好”并记下本次日志路径。用最新页面在选角弹窗内定位 `$plan.role` 对应的选项，确认其可用后选中并核验选中标志。只操作弹窗里的角色，不能误点遮罩后的同名署名。复查进程仍在等候，确认 Start 仍可用才单击一次。若选择本身已触发对话，不再点 Start。
2. 脚本读取当前页面、右栏实际角色、当前气泡完整台词及录音状态。对方说话或仅有蓝字、麦克风图标、静音时都不送音。只有同一轮明确出现“停止”“停止录音”“录音中”等信号、当前角色与预计轮次一致且 Edge 的虚拟输入活跃时，才发送一次。无需看到对方的播放信号，下一轮仍以本人的录音提示为准。
3. [role_audio.ps1](../scripts/role_audio.ps1) 用预加载的 SAPI 流定向到 CABLE Input，检查 Edge 没有使用其他输入或把示范音送进虚拟线。全程不主动暂停、停止录音、点击逐句按钮或检查评分。超时为失效保护，不能用作开口计时器。默认总时限 240 秒，长篇在开始前按全篇长度设置 `-TimeoutSec`，包含等待选角的时间。
4. 发生错页、错角色、漏轮、倒退、重叠或路由异常时中止本地发送，不在下一轮补播，不提交。脚本只管自己的音频，不代点页面停止。检查页面是否仍在录音，按 [Windows 异常处理](windows.md) 处理。

**长对话的屏外提示。** [role_view.ps1](../scripts/role_view.ps1) 可以读取视口下方的“停止”图标。该图标须唯一、已启用、位置和尺寸有效，且全篇署名、每轮全文和顺序都能与计划逐一核对。提示须对应当前选定角色的下一轮，发送前再次检查提示与路由。重复台词同样要用全篇消歧。缺少任一证据便不发送。此时只读图标，不点击它，不按纵坐标、蓝色像素或固定秒数推断轮次。

### 结束与提交

如果本人最后一段后面还有台词，等对方说完。核对本次日志中本人各轮依序都有 `cue → play → done`，对照网页确认最后一轮已结束，页面已退出对话状态，无活动录音、播放、待评分或报错。单独出现 `Submit`、静默、超时或 `await-end` 都不能证明整篇已结束。遇到漏轮或无法确认结束，保留草稿。

| 当前页面和授权 | 操作 |
| --- | --- |
| 提交前可见本轮有效成绩 | 按第 4 节核对。达到目标且已获提交授权，才提交。 |
| 已确认本题只有提交后才出整篇分，用户授权完成未做题并提交评分 | 核实所有本人轮次已完成、尚未提交、用户未要求先验分，才可提交一次取得实分。事前无法保证达标。 |
| 仅预览成绩、只录草稿、要求先看到达标分再提交，或无法确认本题何时出分 | 不提交。若页面只在提交后评分，说明当前无法预览实分。 |

提交前复核课程、单元、页码、所选角色与提交状态。长页先滚动到页尾，再重新读取同页唯一、可见且启用的 `Submit`，单击一次。等候本次作答记录，核对角色、作答次数、最后一次作答记录、回放和实际分数。若跳页或未见回执，先查页面及目录，不重复提交。Edge 的虚拟输入会话可能在提交后保持活跃，应结合页面录音状态判断。已提交且未达标时据实报告，保留本次结果，不点击 `Retry`。

## 4. 整篇复盘与重读

从实录进程取得本次 `$log`，不要按“目录内最新文件”猜测。默认文件名形如 `role-live-<运行标识>.jsonl`。每轮记录检测到录音提示、开始发送、检测到播放完成的时间。实际录音窗口以网页为准。接手时没有对应实录日志，跳过下方 Python 命令，仍须按相同顺序看本次解析、核对问题和停止条件，不借用旧日志。

```powershell
& $Python310 -B -X utf8 $review $log
```

确认整篇结束、出现本次有效成绩，即使与上次同分也须有新回执。每次重新设置 `$endArgs = @()`。若日志为 `await-end`，另行核实最后一个角色已结束及本轮实分来源，才将其设为 `$endArgs = @('--confirm-end')`。异常、缺轮、观察或演练记录不能保存为实评。只分析时去掉 `--save`，给出建议后停止。

- 按用户指定的整篇或逐轮口径判断。`$score` 传入网页显示的数字，支持整数及一、两位小数，不带“分”，不取整。目标 ≥97 时，96.99 未达标，97、97.33、98.5 均达标。整篇达标用 `& $Python310 -B -X utf8 $review $log --goal $goal --score $score @endArgs --save` 记录并停止重录。零分先排查收音和回执。按逐轮分判断时单独记录各轮，逐个查看未达标轮次的解析，不把逐轮分输入整篇脚本，也不平均出总分。平台只显示整篇分时，不能据此声称每轮达标。
- **每次未达标都要先查本次解析**，包括最后一次调整。下方命令只列出当前页面可见元素。核对页码、角色、台词和分数。已展开就直接读，否则只打开对应结果旁的“解析”，再重新取页面。检查该轮实际画面中的分项、词色和词序，记录上轮改动的效果。不要点全页首个同名按钮或套用逐行麦克风工具。找不到控件时先检查遮挡、滚动及页面截图，不能把读取失败当成平台只给总分。

```powershell
$scripts = Join-Path $skill 'scripts'
$analysis = $detail = $focus = $issue = $word = $null
. (Join-Path $scripts 'role_view.ps1')
Get-EltRoleNodes | Where-Object Visible | Format-Table Name,Kind,Box -Wrap
```

整篇低分时，`role_review.py` 只核对传入的证据，不代点网页。`$analysis` 填 `panel` 表示已核对解析。确认平台只给总分才检查本次回放和时序，有确切回放证据填 `replay`，仍只有总分填 `total-only` 并暂停。`$detail` 写实际分项、词色位置或回放缺失处，注明上轮改动及效果。仅有本地时序不能推断错音或缺词。

每次从空的 `$target` 开始。有明确证据才指定本人全局轮次 `$focus` 和一项 `$issue`，可选 `late` 接话晚、`cut` 截断、`pronunciation` 发音、`fluency` 流利度、`rhythm` 韵律或 `missed` 漏接。发音问题须从解析中选一个橙词，`$word` 从该气泡首词按 1 起算。无法定位时保持空数组，记录后暂停。

```powershell
$target = @()
if ($focus -and $issue) {
    $target = @('--focus', $focus, '--issue', $issue)
    if ($issue -eq 'pronunciation') { $target += @('--word', $word) }
}
& $Python310 -B -X utf8 $review $log --goal $goal --score $score --analysis $analysis --detail $detail @target @endArgs --save
if ($LASTEXITCODE -ne 0 -or $score -le 0 -or $score -ge $goal) { return }
```

退出码 1 表示暂停，2 表示输入或核验失败，均不得开始下一次。**已提交时到此停止，即使脚本给出调整建议也不重开。** 仅对允许重录的未提交草稿，且调整目标与本次证据一致时，才做一项调整。起句或结尾缺失先检查时机和静音。明确词音问题时参照[定向修改](score-feedback.md)生成一个新样式，保持其余音素。改过音频时，用下方命令绑定本页的 `NN_新样式.wav`，`--keep` 会检查旧计划和文件，保留其余所有轮次。只改接话时机时无需更换文件。

```powershell
& $Python310 -B -X utf8 $planner $folder --keep --goal $goal --use "$focus=$nextStyle" --save
if ($LASTEXITCODE) { throw '替换未通过核验' }
& $runner -PlanPath $planPath
```

只在页面仍未提交、允许重录且用户授权覆盖时，才按同一角色完整重来一次。回到第 4 节，换用本次日志、现分和新解析，比较总分、分项、标橙词或回放效果。不得点击已提交页面的 Retry，不得把之前的高分当成当前成绩。连续两次调整未提分时暂停。回报角色、完成轮次、实际成绩、扣分证据、实际改动及提交核验状态。

## 5. 实测记录与适用范围

| 页面 | 核实的操作与结果 |
| --- | --- |
| 2026-12-25，Unit 6 Where We Live，Conversation I，10/43 | 选 Tom，仅在第 1、3、5 轮出现“停止”时分别发送一次。第 6 轮由 Julia 说完。日志为 `await-end`，另行核实结束后提交一次。平台显示第 1 次作答、最后一次作答记录、Tom 回放及 **97.33 分**。本项目 `work/u6ai43/` 的 `role-live-1.jsonl`、`after.png`、`result.png` 和 `role-feedback.jsonl` 可供复核。 |
| 2026-12-24，Unit 7，Conversation J，11/48 | 选 Ellen，仅发送第 1、3、5、7 轮，历史结果为 **98.5 分**。原机 `work/p11/v2-run.log` 和 `work/p11_v2_score.png` 记录了末轮提示及已提交成绩。 |
| 2026-12-24，Unit 8 Changing Planet，Conversation J，11/47 | 选 Kenzo，第一次仅发送本人台词得 64.67 分。第二次额外发送了部分对方台词，未发送第 4 轮，结果为 97.67 分。原机 `work/rolej/attempts.txt` 记录了两次结果，无法单独确定分差原因。 |

Unit 6、7 都在仅发送本人台词时达到 97 分以上。Unit 8 的两次总分无法证明平台按全部气泡计分。按本页本人录音提示接话，不发送对方台词，不回灌示范音。旧版 `roleplay.ps1` 和 `rolep11_v2.ps1` 依赖特定页面布局或可能自动点击 `Retry`，仅作历史排查参考。
