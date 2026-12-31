# 按行看解析和调整朗读

## 1. 低分后立即查看本行解析

用 [reading_feedback.ps1](../scripts/reading_feedback.ps1) 处理**每次已核实的结果**。首次接手低分也走此流程。[单条录音入口](../scripts/reading_once.ps1) 在出分后自动追加一次 `attempts.txt` 并调用本入口。已返回本行面板时直接进入第 2 节，沿用本次真实参数。接手时不补造试录记录。只查进度时不运行此入口。有待核验文件时先读[中断与同分复核](windows.md#中断与同分复核)。

下例取自 Unit 4 的历史画面，演示目标为 97。实际使用当前页和本次目标，不能把样例数字复制到别的结果。`$skill` 指向技能目录，`$work` 是已核实的工作目录。命令在 PowerShell 7 中执行，若每次运行都是新会话，要重建本轮参数。

```powershell
$feedback = Join-Path $skill 'scripts\reading_feedback.ps1'
$review = Join-Path $skill 'scripts\review_score.py'
$Python310 = "$HOME\AppData\Local\Programs\Python\Python310\python.exe"
$folder = Join-Path $work 'u4ak'
$tag = Split-Path $folder -Leaf
$row = 1
$goal = 97
$query = @{
    Folder = $folder
    Page = '12/53'
    Title = 'Listen and repeat.'
    Row = $row
    Score = 94
    Goal = $goal
    Style = 'unknown'
    Change = '接手时的已有录音'
    Python = $Python310
}
$panel = & $feedback @query
$panel | Format-List
```

- 仅在 `0 < Score < Goal` 时，入口调用 [Get-EltAnalysis](../scripts/reading_analysis.psm1) 的 `-Open`。面板已展开就读，明确收起才点本行分数右侧的“解析”一次。达标直接停止，零分先核查回执、路由、时长与截断。
- 若允许保存本地截图，把上面的 `$panel = ...` 一行换成下方两行，再用图像查看工具打开 `$png`。不保存时核实当前可见画面。截图文件名包含 `panel`、看见“解析”字样或只见彩色原文，都不能证明面板已展开。

```powershell
$png = Join-Path $folder ("review-{0:d2}-{1}.png" -f $row, (Get-Date -Format 'yyyyMMdd-HHmmssfff'))
$panel = & $feedback @query -Evidence $png
```

**核实五项和归属。** `ready` 时读 Accuracy 准确度、Fluency 流利度、Integrity 完整度、Pron 发音、Rhythm 韵律及显示的词数。对照同次画面、原文和 `Words`，撇号连接的 `I'll` 算一个词，分段符 `|` 不计。`OrangeHint` 仅供参考，空值表示未知。

**读取失败先补查。** 检查页面、加载状态、遮挡和滚动位置，重新定位本行。已展开则等内容稳定后重读，不连续点开关。若辅助功能树不匹配，在当前页面按完整原文、实分、同行唯一“解析”确认控件，必要时用 InvokePattern 展开。只读该行分数下方、下一条原文之前的解析。不能用旧 `pron.ps1 -Explain` 或整页第一个同名链接。若界面五项均清晰且词序可靠，可人工读取后按第 2 节录入。仍无法确认、全零、词数冲突或无对应解析时暂停，说明缺失项和已做的检查，不试点麦克风。

## 2. 确认词序并比较前后两轮

例句 *What do you want to do when you finish school?* 的第 2、5、6 词是 `do`、`to` 和第二个 `do`。对照本次实际画面填入 `$positions`，确认全句无橙词时才用 `@('none')`。`-Orange` 会重读同一行已展开的五项，不再点击。确认画面和本轮未变，核对输出的分项和词序。仅分析时去掉 `-Save`，到此停止。

```powershell
$positions = @(2, 5, 6)
& $feedback @query -Orange $positions -Save
```

仅当自动读取失败且**已从本轮面板人工核实所有分项**，改用下方命令。`$metrics` 依次填准确度、流利度、完整度、发音和韵律。不能用旧值或零补缺。

```powershell
& $Python310 -B -X utf8 $review $folder $row --goal $goal --page $query.Page --title $query.Title `
    --score $query.Score --style $query.Style --metrics @metrics --orange @positions --change $query.Change --save
if ($LASTEXITCODE -ne 0) { throw '暂停重录，核实复盘结果' }
```

[review_score.py](../scripts/review_score.py) 对比同页、同题型、同行、同原文的总分、分项和橙词变化。`-Save` 写入 `feedback.jsonl`。同次试录修订词色或目标会保留修改记录，仅取末版计算连续未提分次数。即使同分，新试录也必须重新复盘。分数或样式与末条日志不符时核实工作目录和实际回执，不拿旧记录替代现分。音频来源未知填 `unknown`。某词转绿但总分下降时，核对是否牺牲了流利度或造成别处漏读。

## 3. 把一项调整做进 WAV

优先修正确认的漏读、截断或多余音。其余分项只用于选择试验方向，没有逐音素判错或扣分权重。下面每次只选一项。

| 证据 | 下一次如何读 | 复核什么 |
| --- | --- | --- |
| 完整度不足 | 对照原文、完整音素和 WAV 首尾。补齐漏读，或只修正首尾截断 | 完整度和词数 |
| 准确度或发音较弱，有橙词 | 选一个位置，核实该处的重音、词尾或弱读，只改这一处。重复词带左右文定位 | 该位置颜色、准确度和发音 |
| 流利度最低且准确度、发音稳定 | 有多余停顿就只缩短一处。确认偏慢时保持音色和标志，加速 0.02。若本来太快，改为小幅放慢 | 流利度上升且准确度不降 |
| 韵律为 average 或 poor | 只调一处意群边界或重音，保持其余读法 | 韵律等级及流利度 |
| 准确度或发音偏低，确认无橙词 | 先对照原音与回放查明差异，未定位时暂停 | 核对词色和读音差异 |

**调速示例**。历史记录中 `H82f` 总分 96，准确度和发音均 97、流利度 94。保留 H 和 f，只调到 `H84f` 后总分 97。这是一次实测，不能推断别的句子也会提分。在已核实使用 `clarity.py` 的页面，按实际页和行运行。

```powershell
$nextStyle = 'H84f'
& $Python310 (Join-Path $work 'clarity.py') $tag $row $nextStyle
$wav = Join-Path $folder ('{0:d2}_{1}.wav' -f $row, $nextStyle)
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $wav)) { throw '候选生成失败' }
```

**只改一个词**。用 [word_variant.py](../scripts/word_variant.py) 在上一版实际完整音素串中只替换一个片段。它会校验词序范围、片段唯一性和文件名，词与音素的对应关系需要结合前后文确认。连读不能按空格机械对齐。脚本不会推断发音错误。

下面用一组**模拟音素**演示如何区分两个 `do`。实际执行时使用已核实的上一版样式、完整音素和目标区间。第一次从生成日志取得包含所有调音效果的完整音素。默认只预览，核对无误且已审阅本机 `phon_wav.py`、`pron_tts.py` 和 `clarity.py` 后才加 `--render-with`。

```powershell
$make = Join-Path $skill 'scripts\word_variant.py'
$engine = Join-Path $work 'phon_wav.py'
$original = 'wˈʌt də juː wˈɑːnt tə də wɛn juː fˈɪnɪʃ skˈuːl?'
$edit = @($folder, $row, 'K86', 'w02v1', '--phonemes', $original, '--edit', 'wˈʌt də', 'wˈʌt duː')
& $Python310 -B -X utf8 $make @edit
```

预览的片段保留了前一个词，只有第 2 词改变。实际生成时会校验模型词表，保存 WAV 和同名 `.ph.txt` 音素记录，不播放或录音。

```powershell
& $Python310 -B -X utf8 $make @edit --render-with $engine
$nextStyle = 'K86_w02v1'
$wav = Join-Path $folder ('{0:d2}_{1}.wav' -f $row, $nextStyle)
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $wav)) { throw '定向候选生成失败' }
```

仅在**第 2 词已改善、总分仍未达标且新解析明确指向第 6 词**时，再从 `K86_w02v1` 的音素记录继续。示例预览为 `& $Python310 -B -X utf8 $make $folder $row K86_w02v1 w06v1 --edit 'tə də' 'tə duː'`。这样会保留前一次对第 2 词的改动。核对后按上面方式只生成本轮候选，更新 `$nextStyle` 和 `$wav`。

`clarity.py` 会跳过已有路径，`phon_wav.py` 会覆盖同名文件。先核实生成器、文本和音素确有预期差异。若缺少定向工具或不能可靠对齐，只采用有证据支持的语速或停顿调整，并如实记录范围。不得把全句的 `f` 当作单词修改。多个橙词逐个验证，不因某个弱读词反复标橙就破坏整句节奏。

## 4. 重录前检查，再核实新结果

低分后只选一个符合本轮建议的候选。确认用户仍允许重录、次数未用完，重新核实当前页面、行号、分数及对应样式。`$query.Style` 是当前已评分的样式，`$nextStyle` 是准备试的样式。**只有检查成功且实际改动符合解析，才能按 [主流程第 4 节](../SKILL.md) 重录一次。**

```powershell
& $feedback @query -CheckNext $nextStyle
```

该检查只读本地记录。缺少匹配复盘、同一行新增试录、目标或现分已变、候选已试、无明确依据或连续两次调整未提分时会报错。定向改词沿用 `_w词序v版本号` 后缀，如 `K86_w06v1`。脚本检查目标词序及已知 Kokoro 音色、速度代号，无法从名称证明实际音素有何变化。须对照音素记录与 WAV，不能靠重命名通过检查。检查本身不点击录音。

下例只用于手工录制后已有新回执且已记录一次 `attempts.txt` 的情况。单条入口已自动分流，无需重复运行。更新分数、样式和实际改动，达标只保存成绩。未达标就重新读取解析，回到第 1、2 节对照本次画面重新填词序，不能沿用上一轮的 `$positions`、截图或分项。

```powershell
$query.Score = $newScore
$query.Style = $nextStyle
$query.Change = $actualChange
$positions = $metrics = $null
if ($newScore -ge $goal -and $newScore -gt 0) {
    & $feedback @query -Save
} else {
    $panel = & $feedback @query
    $panel | Format-List
}
```

连续两次调整未提分、无法确定下一项改动或用户次数已用完时，仍核实这次低分的解析，报告卡点并停止，不为补回历史高分循环重录。

## 暂停后的复核

先保留当前结果，检查这条的真实录音和课程示范。只有在确有新的读音依据时才继续。保留本轮总分、分项、词序和候选记录，重新核对同一面板。完整度为 100、同一词连续标橙、已有本轮暂停记录，而且听到了具体差异时，可以用 `reading_feedback.ps1` 的 `-ReferenceWord` 指定该词序，用 `-ReferenceNote` 写清听到的差异。与 `-Orange` 及 `-Save` 同用，检查通过后照常执行 `-CheckNext`。该依据仅用于本轮的一次新调整。不得复用旧说明、删除暂停记录或把示范音送入评分。

数字序号、带点缩写和连字符词须对照平台显示。Unit 5 发音练习中 `U.S.` 与 `O-Bon` 各占一词。可在合成输入中分别读成字母 U、S 和两个音节 Oh Bon，保留 `text.json` 的页面原文。若分词与平台仍不一致，先核对实际词块，不能直接忽略词数校验。
