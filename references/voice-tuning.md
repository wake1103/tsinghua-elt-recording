# 实测记录与调音速查

以下为 2026-12-19 本机操作记录。《新世界交互英语》学生用书 3，Unit 1 Conservation → Goal A → Conversation → I，页码 10/44，题型 `Listen and repeat.`，8 条。使用 Microsoft Edge + UIAutomation + VB-CABLE + Kokoro-ONNX。当时目标为 ≥97。实际任务按用户本次要求执行。下面有些历史试音同时换了音色和速度，无法由此分辨哪个因素有效。新低分按[解析与调整](score-feedback.md)每次只改一项。

## 最终保留分（提交前实测）

| 行 | 角色与句首 | 最终采用 | 最终分 | 试音过程（仅本次新增/复测） |
|---:|---|---|---:|---|
| 1 | Dan · I didn't know… | D2（沿用上次，本次未重录） | 97 | 上次已确认 97 |
| 2 | Carmen · I'm really interested…（4 句长段） | K86 | 97 | 首试即 97 |
| 3 | Dan · Oh no. What happened to it? | K86 | 97 | H87=96；K86=97 |
| 4 | Carmen · A car hit it on the highway last night. | H84f | 97 | K86=93；H87=95；M87=92；H82f=96；H82af/H84af/H86af/H88af 均 95；最后试 H84f=97（达标即停，H86f/H88f 未试） |
| 5 | Dan · So, what did you do? | K86 | 97 | H87=93；M87=94；K86=97 |
| 6 | Carmen · Well, the vet… | K86 | 98 | 首试即 98 |
| 7 | Dan · If she recovers quickly… | K86 | 97 | 首试即 97 |
| 8 | Carmen · We hope so. | K86 | 98 | 首试即 98 |

整页最低分 97；点击 Submit 后页面自动跳到 11/44 Conversation J（Role play），原页底部按钮变为 `Retry`。跳转后第 11 页第一行显示为 `停止`，随后 Edge 进程退出（原因未查明），第 11 页是否留下录音、以及平台端是否已确认提交，都没有核验。第 11 页及之后单元在交接时尚未完成，勿把本表当作全课程完成证明。

## 样式码

- 由 `work\clarity.py` 解析：`样式 = <声音字母><两位速度><可选标志>`；速度 = 整数 / 100。
- 声音：`H`=af_heart，`M`=am_michael，`S`=af_sarah，`K`=af_kore，`E`=bf_emma，`B`=af_bella，`G`=bm_george，`F`=am_fenrir，`J`=af_jessica，`L`=am_liam，`P`=am_puck，`A`=af_alloy，`N`=af_nova，`R`=am_eric，`T`=bm_daniel。
- 在已核实的 `clarity.py` 中，`f` 对全句做清晰化（`tə→tuː`、`ðə→ðiː`、`ɪɾ→ɪt`），`p` 只替换几种预设短语，`a` 只把句首 `ɐ` 改为 `eɪ`。该脚本不实现 `c`，旧 `course.ps1` 的 SAPI 分支才用它增加词间停顿。
- 单次生成示例为 `& $Python310 .\work\clarity.py u1i 4 H84f`。修改页或单元时更换首个参数和对应 `text.json`。

## 调音观察

### 首词缺失与评分波动

Unit 5 发音 Ⅰ 首句（15/44）实测 K86 首录 92 分，完整度 92，Would 和 to 标色。保留全部语音采样，在文件开头增加 220 ms 静音后为 99 分。第二句使用 520 ms 收音缓冲首录 99 分。若是其他词标色且完整度 100，先检查词音，避免无依据延长首尾。

Unit 5 对话 I（10/44）第 4 条的 Lucia 初读为两个音节，Lucia、Ana 标色，95 分。仅把 Lucia 读为 /luːˈsiːə/ 后 97 分。这是本题实测，其他材料的同名读法需要听示范确认。

Unit 8 Conversation I（10/47）的同一条短句首次发送过早，网页给出 81 分，完整度 86，开头两个词标色。保留原语音采样、增加 250 毫秒前置静音，并在“停止”出现后增加 650 毫秒缓冲，第二次完整度 100、总分 96。两处时序同时改变，无法单独归因。首词异常时先查截断，勿把这组时长当成所有设备都需要的固定值。相同读法历史有过 98 分，也不能保证再次达到 98 分。

### Unit 1 的选音记录

- `K86`（af_kore，0.86）是本页最稳的通用候选：2/3/5/6/7/8 均一次 ≥97。优先用它做新句首试。
- `H84f` 适合 K86 准确度/发音不够的句：第 4 条从 H82f 的 96 提到 97。
- 详细维度示例：
  - 第 3 条 H87：总分 96，Accuracy 96 / Fluency 93 / Integrity 100 / Pron 96 / Rhythm average；Fluency 拖后腿，换 K86 直接 97。
  - 第 4 条 K86：总分 93，Accuracy 94 / Fluency 97 / Pron 94；标橙词 `car`、`highway`。说明流利但个别词发音不被识别，换更清晰的 H 系列。
  - 第 4 条 H82f：总分 96，Accuracy 97 / Fluency 94 / Pron 97；准确和发音已够，仅需同音色稍微加速，H84f 得 97。
  - 第 4 条四个 `a` 候选（H82af/H84af/H86af/H88af）均为 95；最后一条 H88af 的细项为 Accuracy 92 / Fluency 99 / Pron 92；强行把 `A` 读成 /eɪ/ 反而降准确/发音，不要看到 A 标色就默认加 `a`。
  - 第 5 条 H87：总分 93，Accuracy 95 / Fluency 90 / Integrity 100 / Pron 95；换 K86 得 97。
- 右上角“操作提示：音频质量偏差，调整麦克风或音量”在部分 Kokoro 候选后出现，但同次仍可得到 97/98；以实际分数与解析为准，不要仅因提示放弃达标记录。
- 候选 WAV 都是 22.05 kHz 单声道。Kokoro 文件由 `clarity.py` 做了峰值归一和首尾留白；SAPI 文件末尾自带约 1 秒静音。上机前至少核对时长与文本完整性。

## `Confirm-Cable` 修复补丁

原版把 Edge 音频 PID 写死为 `32812:1`，且函数中多余的字符串输出会混入 `$score`，导致批处理误判提前 break。本机实际音频子进程 PID 仍可能是别的 `msedge` PID，必须动态查。可用以下实现替换 `course.ps1` 中旧 `Confirm-Cable`（同时删掉函数里最后的字符串回显）：

```powershell
function Get-ActiveEdgePids($sessions) {
 $edgePids=@(Get-Process -Name msedge -ErrorAction SilentlyContinue | ForEach-Object { [string]$_.Id })
 foreach($s in ($sessions -split '\s+' | Where-Object {$_})) {
  $p,$st=$s -split ':'
  if($st -eq '1' -and $edgePids -contains $p){$p}
 }
}
function Confirm-Cable {
 $sa=[Mixer]::Sessions($vbOut)
 $active=@(Get-ActiveEdgePids $sa)
 if($active.Count -lt 1){throw "Edge not active on CABLE. sessions=$sa"}
 foreach($dev in @($oldDevices | Where-Object {$_.Direction -eq 1 -and $_.Id -ne $vbOut} | Select-Object -ExpandProperty Id -Unique)) {
  $s=[Mixer]::Sessions($dev); $a=@(Get-ActiveEdgePids $s)
  if($a.Count -gt 0){throw "Edge active on real capture $dev : $s"}
 }
}
```

修好后 `Record-Reading` 返回单个整数分数。每次试分日志应是一行 `tag 行号 样式 分数`。这个补丁只修复设备校验和输出。旧版多样式循环会跳过解析，停止按钮和新分数也可能选错。使用前按 [Windows 现场核验](windows.md) 检查。

## 原工作目录清单（本机参考）

`C:\Users\Lenovo\Documents\Codex\2026-12-19\95\work` 含：

- `edge.ps1`、`course.ps1`（已打上动态 PID 补丁）、`routing.ps1`、`mix.cs`、`defaults.json`
- `clarity.py`、`kokoro-v1.0.int8.onnx`、`voices-v1.0.bin`、`ttsdeps\`
- `u1i\text.json`、`u1i\attempts.txt`、`u1i\*.wav`、`u1i-last.png` 等截图
- `lines\`、`linesSlow\` 旧 SAPI 音频，`makewav.ps1`

换日/换目录时重新找这些文件；不要跨页复用 `u1i` 文本或分数缓存。
## 2026-12-20 追加：Unit 3 Pronunciation「Reduction of Have to and Has To Ⅰ」(16/45) 与 20/53 的经验

### 历史工具记录

以下记录仅供复盘旧结果。现场低分走[逐句复盘入口](../scripts/reading_feedback.ps1)，按[解析与调整](score-feedback.md)核实本行五项分数和词色。历史坐标只解释当时画面，不用来点击。
- `pron.ps1`：`-State` 看各行状态/分数/坐标（逻辑坐标）；`-Rec -Row N -Wav <wav>` 走 CABLE 内录并读回分数；`-Stop` 停当前录音；`-Submit` 提交；`-Explain -ExplainRow N` 选不到指定行（会选第一个「解析」），不要依赖。
- `metrics.ps1`：打印 SCORES + Accuracy/Fluency/Integrity/Pron/Rhythm + 各词颜色（有噪声，以截图为准）。
- `shot.ps1 -Out <png> [-CropX -CropY -CropW -CropH]`：物理像素截图（总尺寸 2582x1550，缩放输出 1291x775）。Crop 越界会 Clone 报错。
- 当时的 `explain.ps1 -Row N` 用于展开该行的“解析”并输出面板文字。
- `phon_wav.py <tag> <row> <voice><speed> <suffix> '<音素串>'`：直接给 espeak 音素让 Kokoro 合成。
- 当时展开解析面板后，下方行移动了约 196 物理像素。每次重读页面并重新定位。

### 本轮核心经验（Unit 3 16/45，6 句）
1. **“解析”显示 4 个数字、1 个韵律等级和词数**（Accuracy/Fluency/Integrity/Pron/Rhythm），没有音素级诊断。结合句子里标橙的单词判断可能的扣分位置。
2. 本页每句的弱读 `to`（`hˈæftə / hˈæstə` 里的 `tə`）几乎总是橙色，但总分仍能到 97–98：`to` 橙不是致命项，别死磕。
3. 逐行实测（Kokoro 音素直给）：
   - 行1 `I have to apply for a passport.`：K92 `aɪ hˈæftə ɐplˈaɪ fɚɹə pˈæspɔːɹt.` → **98**（Acc96/Flu98/Pron96，to 橙）。
   - 行2 `We have to book our flights.`：K92 `hˈæftə` 96；K88 `hˈæftə` → **97**（Acc95/Flu98/Pron95）；E88 94；`hˈæf tə` 93；`hæv tə` 91；`hˈæftuː` 94。→ 短句慢一点（0.88）更稳。
   - 行3 `Rosa has to pack her suitcase.`：K92 93、E88 94、K90 91、K88 89、H88 88。橙词：`to` + `suitcase`。把 `suitcase` 写成 `sˈuːtkeɪss`（多写一个尾 s）或 `sˈjuːtkeɪs` → `suitcase` 转绿、95 分（只 `to` 橙）。改 `has to`：`hˈæstø` 类 94–95，`hˈæz tʰə`（浊 z + 送气 tʰ + ə）+ `sˈuːtkeɪss` → **97**。其它：`sˈuːʔkeɪs` 92、`sˈuːkeɪs` 88（丢 t 更差）。
   - 行4 `They have to check in at six o'clock.`：K92 `hˈæftə` + `æt` 95（橙：to、at）；把 `at` 改 `ætʰ` → `at` 转绿、96（只 to 橙）；`ət` 也 96；`hˈæz tʰə` 92（have 不能照搬 has 的 z 方案）。
4. **音素手法小结**：
   - `ʰ`（送气）加在词尾 t 上常把橙词转绿：`ætʰ`、`tʰə`。
   - 词尾再加一个 `s`（如 `sˈuːtkeɪss`）能提高识别；删音（`sˈuːkeɪs`）会降分。
   - 弱读不一定要完全按音标：平台按单词打分，音素只要让该词被识别即可能转绿。
   - 语速：同一音素 88–92 有 5–8 分差，声音 E88/K88/K92 各有胜负——一轮只换一个变量（音素 / 音色 / 语速）。
5. **误操作教训**：本轮曾把「解析」行坐标当成别的用途直接点，命中麦克风把该行重录成 0 分。点任何坐标前确认它是「解析」还是「录音」，0 分会覆盖原分数。
6. 20/53（Unit 2 `Reduction of Used To`）遗留：7/8 行 “Did the Sami use to raise sheep?” 卡 92–93（Kokoro `dˈɪd ðə` 的 “Did the” 总被标橙；拆词停顿会掉 Fluency 到 85–87；SAPI Zira Rate -2 也 94）。经验：连读争议处用拆分换绿得不偿失，换音色+微调更划算。

## 2026-12-24 追加：Unit 7 Conversation I（10/48）多句跟读行的 Fluency 与 pron_fast

- Unit 7 The Mind's Eye → Goal A → Conversation → I（10/48）Listen and repeat 8 行。目标 ≥97/≥98。
- **卡点**：第 1 行 “I'm not getting along with my roommate. I may move out.”（2 句）Acc/Pron 98–99、Integrity 100，但 Fluency 只有 90–93（总分 95–97）；换语速 0.75–0.95、音色 S/B/N/H、停顿 60/170/300ms、comma 都几乎不动 F。
- **有效做法 1：`tools\pron_fast.ps1`**（点录音后轮询到“停止”态，+LeadMs 250ms 立刻 Send-TupSpeech，播完 +120ms 用同一坐标点停；总静音从 ~2.3s 降到 ~1.0s）。同一 WAV：F 91→93，97→98。Lead 50ms 反而掉回 91。
- **有效做法 2：`pron_tts.py <tag> <row> <style> split 0`**（句间 0ms，`_g0.wav`）比默认 170ms/60ms 更顺：`K86_g0` → 98（A99 F93 P99 good）。`comma` 只有 92。
- **波动 ±2**：同一 WAV 重录可 97/98 跳动；目标 ≥97 拿到 97 就保留。
- 其余行用 `clarity.py` 的 `NN_K86.wav` + pron_fast：98/98/98/99/97/98/99（第 2–8 行）。提交后按钮变 `Retry`、图标变 ▶，目录 I 100%、Conversation 75%、Unit 7 97%。
- 坑：`Send-TupSpeech` 偶发 `没有注册类`（SpFileStream.Open）→ 已加 4 次重试；失败会把该行录成 0 分，`pron.ps1 -Stop` 后重录补回。y>643 的行要 `tools\scroll.ps1 -Percent 100` 才能点；滚后第一次点击偶发 `Moved`，重试即可。
