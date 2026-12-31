# tsinghua-elt-recording

**版本：`0.1.0-preview`（0.1.0 预览版）** ｜ **许可：仅供学习和分享交流，严禁任何形式的商业行为**

> ⚠️ **重要声明**：本项目仅作为个人学习与技术交流使用，**严禁进行任何商业行为**——不得出售、出租、付费分发、用于收费课程 / 培训 / 社群、代做代录、引流变现，或集成进任何商业产品或营利服务。分享时请保留作者署名与本许可声明。完整条款见 [`LICENSE`](LICENSE)。

一个面向「清华社英语在线」（新世界交互英语 / Unipus）录音题的 **Agent Skill**：在已登录的 Microsoft Edge 中核对课程进度，用本地离线语音合成（Kokoro-ONNX / Windows SAPI）配合 VB-CABLE 虚拟音频线完成逐句跟读（Listen and repeat / Pronunciation）和连续角色扮演（Role play），并以网页真实评分与「解析」面板为依据做定向调音。

> 本仓库只包含 Skill 本体（提示词、参考文档、PowerShell / Python 脚本与离线测试），**不包含**任何账号凭据、浏览器配置、模型权重、录音或学习记录。

## 特性

- **只读优先**：核对进度、读分、看解析都可以在不点击录音的前提下完成；所有会发声或点击的入口默认处于预检模式，必须显式传入 `-Live` 才会执行。
- **达标即停**：沿用用户本次目标分（默认 95，见 [`settings.json`](settings.json)），达到目标立即保留，不为满分重录，不覆盖已达标记录。
- **低分先看解析**：每次有效正分低于目标时，先展开本行「解析」，核对准确度、流利度、完整度、发音、韵律与标橙词，按证据只改一处（漏读 / 截断 / 单个词 / 语速 / 停顿 / 意群），连续两次未提分即暂停。
- **逐句单条流程**：`reading_once.ps1` 一次只处理一行、一个 WAV，录音结束后自动记录真实得分并生成回执；低分自动进入复盘。
- **连续角色扮演**：按当页实际气泡识别角色与发言顺序，预先生成所选角色的全部台词 WAV，一次 `Start` 内按严格时序连续接话，整篇结束后再复盘。
- **可追溯、可恢复**：`attempts.txt`、`feedback.jsonl`、`receipt-*.json`、`pending-<行号>.json` 记录每次尝试；中断或同分时有明确的核验规则，证据不足即暂停而不是重录。
- **纯离线测试**：Python 单测与 PowerShell 离线测试不打开浏览器、不触发音频。

## 适用范围与合规边界

- **仅限学习与分享**：本项目仅供个人学习、技术研究与非商业分享交流，**严禁任何商业用途**。
- 仅在**教师允许使用合成语音**、且你本人已登录并授权处理的课程与题目范围内使用。
- 只处理未完成或经授权的录音题；不修改分数、进度、计时或请求数据，不读取、保存登录凭据。
- 全程走 `CABLE Input → VB-CABLE → CABLE Output` 内部音频通道，不外放、不使用实体麦克风、不改动系统默认设备。
- 提交必须在用户授权范围内，提交前后都要核验；脚本本身**不会**绕过用户确认自动提交。
- 本项目与清华大学出版社、Unipus / 新世界交互英语平台无任何关联；因使用产生的账号或学业风险由使用者自行承担。

## 环境要求

| 组件 | 说明 |
| --- | --- |
| Windows 10/11 | 依赖 UI Automation、SAPI 与 VB-CABLE |
| PowerShell 7 (`pwsh`) | 所有 `.ps1` / `.psm1` 脚本 |
| Microsoft Edge | 已登录「清华社英语在线」；需先在 `edge://settings/content/microphone` 中把课程站点麦克风设为 `CABLE Output (VB-Audio Virtual Cable)` |
| VB-CABLE Virtual Audio Device | 官网安装；发送端固定为 `CABLE Input (VB-Audio Virtual Cable)` |
| Python 3.10+ | 标准库即可运行 `scripts/*.py` 与测试 |
| 本地 TTS（可选） | 复用已有 WAV 时不需要；自行合成需要本机 `work/` 下的 Kokoro-ONNX 模型、voices、ttsdeps（NumPy、ONNX Runtime、eSpeak NG），或直接用 Windows `SAPI.SpVoice` |

### 浏览器兼容性（重要）

| 浏览器通道 | 只读核对 | 录音 / 出分 / 提交 |
| --- | --- | --- |
| 本机已登录的 **Microsoft Edge** | 支持 | **支持（唯一受支持通道）** |
| Agent 的 **内置浏览器**（如 WorkBuddy Browser / IAB，Electron） | 仅可人工查看，不作为依据 | **不支持**：独立会话需重新登录、无按站点选 `CABLE Output` 的能力（会用系统默认麦克风）、UIA 脚本按 Edge 窗口与 `msedge` 音频会话定位，找不到它 |
| **Edge 扩展通道**（连接用户的 Edge） | 可辅助读 DOM / 滚动 | 录音仍必须走脚本 `-Live`；扩展直接点「录音 / 停止 / Submit」会绕过互斥锁与回执校验，禁止 |

因此，**内置浏览器可以打开页面看进度，但不能代替 Edge 完成录音和提交**；详细原因、只读用法与若要支持 IAB 所需的改造见 [`references/browser-compat.md`](references/browser-compat.md)。

## 安装

把整个目录放到 Agent 的 skills 目录，并保留目录名 `tsinghua-elt-recording`：

```powershell
# WorkBuddy（用户级 skills）
git clone https://github.com/wake1103/tsinghua-elt-recording.git "$HOME\.workbuddy\skills\tsinghua-elt-recording"
```

其他支持 Agent Skills 规范（`SKILL.md` 含 `name` / `description`）的客户端，放入其对应的 skills 目录即可；`agents/openai.yaml` 提供 Codex 风格的展示名与默认提示。

## 使用方法

### 1. 使用前要设置什么（首次配置清单）

按顺序完成下面几项，之后每次使用只需要保持 Edge 页面已登录并打开：

| 步骤 | 要设置的内容 | 要求 / 注意 |
| --- | --- | --- |
| 1 | **安装 VB-CABLE** | 装好后系统会出现 `CABLE Input (VB-Audio Virtual Cable)` 和 `CABLE Output (VB-Audio Virtual Cable)`。不要在 Windows 里把它们设为全局默认设备 |
| 2 | **在 Edge 登录课程** | 用你平时使用的 Microsoft Edge 登录「清华社英语在线」并停留在要做的课程页；保持标签页打开。不要用 Agent 内置浏览器替代 |
| 3 | **设置 Edge 的站点麦克风** | 打开 `edge://settings/content/microphone`，找到清华社课程站点，把麦克风改为 `CABLE Output (VB-Audio Virtual Cable)`（优先选不带“系统默认”的那一项）。只需给 Edge / 该站点设置，**不要改 Windows 的默认播放或默认录音设备** |
| 4 | **允许 Agent 操作本机桌面** | Agent 需要能在你的 Windows 交互桌面运行 PowerShell 7 并读取 Edge 的 UI Automation 节点。按你所用客户端（如 WorkBuddy）的规则授予终端 / 桌面控制权限；如果 Agent 看不到 Edge 窗口，先确认 Edge 没有被最小化或被其他窗口完全遮挡 |
| 5 | **准备 `work/` 工作目录** | 在磁盘任意位置新建 `work/`，每个页面单独建子目录 `work/<tag>/`（如 `work/u5ai44/`），把本页完整原文存成 `text.json`（按录音行顺序的字符串数组），把候选音频按 `NN_<样式>.wav` 放入（如 `04_K86.wav`）。脚本通常在 `work/` 的上一级目录运行 |
| 6 | **准备语音（可选）** | 已有 WAV 可直接复用；需要本地合成时，本机要有 Python 3.10+ 及 `work/` 下的 Kokoro-ONNX 模型、voices、ttsdeps（NumPy、ONNX Runtime、eSpeak NG），或改用 Windows 自带的 `SAPI.SpVoice`（如 David / Zira）。仓库不包含模型和旧版 `work/clarity.py` 等脚本 |
| 7 | **确认目标分** | 默认目标分是 [`settings.json`](settings.json) 里的 `default_goal`（当前 `95`）。只在本次任务没有特别说明时生效；每次任务里直接说“目标 97 分”即可覆盖，不必改文件 |
| 8 | **确认课程已获允许** | 只对**教师允许使用合成语音**、且你本人有权处理的课程与题目使用；不处理其他课程、不修改任何成绩或进度 |

> 核对设置是否正确的只读方式：让 Agent 运行 [references/windows.md](references/windows.md) 里的 `Get-EltView` / `Get-EltReadingRow` 或 `summarize_attempts.py`，能看到当前页、行号、原文和分数即可，不需要点击录音。

### 2. 在对话里怎么调用

安装后，直接描述任务即可（提到 Skill 名称或说“用清华社录音 skill”更明确）。常见用法：

| 你想做什么 | 可以这样对 Agent 说 | Skill 会怎么做 |
| --- | --- | --- |
| 只查进度 | “用 `$tsinghua-elt-recording` 只读核对当前页的录音进度，不要点任何按钮。” | 用 UI Automation 读当前页（必要时结合 `work/` 日志），列出页码、题型、各行当前分与未完成项；**不点击** |
| 分析某行为什么低分 | “第 4 行只有 92 分，先读这一行的解析，告诉我分项和标橙词，给下次读法建议，不要录音。” | 展开本行「解析」，读取准确度 / 流利度 / 完整度 / 发音 / 韵律与词色，给出**只改一处**的建议后停止 |
| 逐句跟读（Listen and repeat / Pronunciation） | “老师允许用合成语音。我授权你用 CABLE 对本页未达标的行逐条录音，目标 95，已达标的不要重录。” | 先预检原文、当前分和音频；确认路由后每次只对一行 `-Live` 录一个 WAV，出分后达标即停，低分自动进入解析复盘 |
| 连续角色扮演（Role play） | “这页是 Role play，我的角色是 Carmen，请先核对全篇气泡和我的台词，准备好后等我确认再开始。” | 先只读识别弹窗、角色和全篇台词顺序；备齐所选角色每段 WAV 并预加载；你说开始后一次 `Start` 连续接话，整篇结束再复盘 |
| 提交整页 | “本页每一行都已达到 95 分，确认后再点 Submit，并核对回执。” | 逐行复核所有必录行当前有效分 ≥ 目标、无活动录音，确认后在授权范围内点一次 `Submit` 并核验回执；状态不明不重复提交 |

**第一次使用建议**：先做一次“只读核对” → 再做一条“只预检不录音”（`reading_once.ps1` 不带 `-Live`）→ 再做**一行** `-Live` 试录，确认页面出现真实新分且没有走实体麦克风 → 再继续整页。角色扮演请另外从 `references/role-play.md` 开始。

### 3. 关键设置与参数说明

| 设置 / 参数 | 在哪里 | 说明与注意 |
| --- | --- | --- |
| `default_goal` | [`settings.json`](settings.json) | 默认最低整数分，当前 `95`。只在用户未指定目标时使用；说“97 分以上”按 97、“超过 97 分”按 98 解析（`summarize_attempts.py` 的 `resolve_goal`） |
| `-Goal` | 各录音 / 复盘脚本参数 | 本次任务的目标分；复盘、录音、重录前检查必须使用同一个目标值 |
| `-Live` | `reading_once.ps1`、`role_run.ps1` | **唯一会真正发声 / 点击录音的开关**。不带它时全部为只读预检；只有在你明确授权、当前路由核对无误、且预检通过后才能加 |
| `-ExpectedScore` | `reading_once.ps1` | 启动前该行应该显示的分数：确认空白 / 未录用 `-1`；重录时填当前实分。防止在页面状态与预期不符时误录 |
| `-CheckNext` | `reading_feedback.ps1` | 低分重录前检查候选是否满足“只改一处且有依据”；`reading_once.ps1` 重录时会自动执行，不要绕过 |
| `-Save` / `--save` | `reading_feedback.ps1`、`role_plan.py`、`role_review.py` 等 | 把本次分项 / 计划 / 复盘写入 `feedback.jsonl`、`plan.json` 等；仅在确有本轮记录时使用 |
| `-Orange` | `reading_feedback.ps1` | 按原文词序传入本轮确认的标橙词位置（从 1 开始，重复词用位置区分） |
| `-Work` / `-Folder` | 录音脚本 | `-Work` 是包含 `mix.cs` 等设备适配文件的工作目录，`-Folder` 是当前页的 `work/<tag>/`；建议都传绝对路径，每个页面的记录不要混用 |
| `-WarmupMs` | `reading_once.ps1` | 确认「停止」出现后的收音缓冲，默认约 650 ms；不要用它来猜“录音已开始” |
| Edge 站点麦克风 | `edge://settings/content/microphone` | 必须设为 `CABLE Output (VB-Audio Virtual Cable)`；不要只在 Windows 里把默认录音设备改成虚拟线 |
| 语音样式码 | 文件名 `NN_<样式>.wav` | 如 `K86` = `af_kore`、速度 0.86；样式码含义与实测见 [`references/voice-tuning.md`](references/voice-tuning.md) |

### 4. 使用时的注意事项

- **浏览器**：只使用本机已登录的 **Edge**。WorkBuddy 内置浏览器（IAB）只能人工只读查看，不能用于录音、出分或提交，原因见 [`references/browser-compat.md`](references/browser-compat.md)。
- **设备**：不要改 Windows 全局默认播放 / 录音设备，不要外放、不要用实体麦克风、不要选 Realtek 或远程音频设备；发现路由不符立即暂停。
- **页面操作**：不要刷新草稿、不要点 `Retry`、不要在页面状态不明时重新登录或切到报错 `-90009` 的微信小程序；每次展开、滚动或切页后都要重新定位控件。
- **分数**：只认当前页面显示的有效分和本轮回执；历史最高分、旧文件名、目录完成率都不能当作当前成绩。达标（≥ 目标）立即保留，不为满分重录。
- **授权**：录音、提交、保存截图、写本地记录都要在你明确授权的范围内；你说停止时立即停止，不留下录音、播放或循环进程。
- **许可**：仅供学习和分享交流，**严禁任何商业行为**（详见 [`LICENSE`](LICENSE)）。

## 仓库结构

```text
tsinghua-elt-recording/
├── SKILL.md                    # Skill 入口：主流程与硬性约束
├── settings.json               # 默认目标分 default_goal
├── agents/openai.yaml          # Agent 界面元数据（展示名 / 默认提示）
├── references/                 # 现场操作手册（按需加载）
│   ├── handoff.md              # 接手旧任务、比较原机与 ZIP 日志
│   ├── windows.md              # Windows UIA 只读核验、设备检查、授权后操作、中断复核
│   ├── score-feedback.md       # 低分 → 解析 → 定位橙词 → 一次只改一处 → 重录前检查
│   ├── voice-tuning.md         # 实测音色/样式码与调音记录
│   ├── role-play.md            # 连续角色扮演全流程
│   └── browser-compat.md       # Edge / Agent 内置浏览器 / 扩展通道兼容性说明
├── scripts/                    # 可执行脚本（见下表）
├── tests/                      # 纯离线测试
├── docs/                       # 项目说明与历史资料
├── CHANGELOG.md                # 版本变更记录
├── README.md
└── LICENSE                     # 非商业学习分享许可（严禁商业用途）
```

### 脚本速查

| 脚本 | 作用 | 是否只读 |
| --- | --- | --- |
| `scripts/reading_analysis.psm1` | 读取 UIA 视图（`Get-EltView`）、把当前行与原文/分数关联（`Get-EltReadingRow`）、定位并读取「解析」面板与词色、保存取证截图 | 只有 `-Open` 会展开本行解析 |
| `scripts/reading_feedback.ps1` | 逐句复盘入口：读分项与橙词、写 `feedback.jsonl`（`-Save`）、重录前 `-CheckNext` 检查 | 不点击录音 |
| `scripts/reading_once.ps1` | 单条跟读：校验原文/当前分/音频 → 定位本行按钮 → 预检；`-Live` 时录音、定向发送、停止、读真实新分并写回执 | 默认只读 |
| `scripts/reading_session.ps1` | 单条跟读的状态机与断言（离线测试用），不连接桌面 | 是 |
| `scripts/role_view.ps1` | 只读抓取角色扮演页面的角色弹窗、全篇气泡、角色列表与可发言信号 | 是 |
| `scripts/role_plan.py` | 离线比较本页可选角色、复用已核对音频、生成本页 `text.json` / `plan.json`（`--save`） | 是 |
| `scripts/role_run.ps1` | 角色扮演连续运行：默认核验与预加载，`-Replay` 离线演练，`-Observe` 只读，仅 `-Live` 发声 | 默认只读 |
| `scripts/role_audio.ps1` | 角色音频流校验（SHA-256、PCM 格式）、设备检查、CABLE 路由与发送 | 仅 `-Live` 发声 |
| `scripts/role_review.py` | 复盘角色扮演整篇总分与轮次时序，写 `feedback.jsonl`（`--save`） | 是 |
| `scripts/review_score.py` | 比较同页同行多轮总分、分项与橙词，给出下一轮单项调整建议 | 是 |
| `scripts/word_variant.py` | 在已核实的完整音素串中只替换一处；默认预览，`--render-with` 才生成 WAV | 默认只读 |
| `scripts/summarize_attempts.py` | 读取并汇总 `work/<tag>/` 或交接 ZIP 的日志与进度；统一解析目标分 | 是 |

> 说明：`references/` 中提到的 `work/clarity.py`、`work/routing.ps1`、`work/course.ps1` 等属于**操作者本机工作目录**中的文件（模型、设备适配、旧版脚本），不在本仓库内，需要自备并按文档先审阅后使用。

## 工作目录约定（`work/`）

`work/` 是运行期数据目录，默认不纳入版本库。Skill 约定每个页面使用独立目录 `work/<tag>/`（如 `u1i`、`u5ai44`），且多以「工作目录的上一级」为当前目录运行：

```text
work/<tag>/
├── text.json          # 本页完整原文，按录音行顺序的字符串数组（角色扮演页含角色与逐轮台词）
├── attempts.txt       # 追加式试音日志：页面代号 行号 样式 分数
├── feedback.jsonl     # 每轮复盘：分项、橙词、改动、连续未提分计数
├── receipt-*.json     # 单次录音的出分回执（行号、时间、依据、分数）
├── pending-<行号>.json# 启动前写入、结束后归档的待核验记录（用于中断恢复）
├── plan.json          # 角色扮演：选定角色、轮次、每轮 WAV 路径与哈希
├── review-*.png       # 解析面板 / 结果取证截图（可选）
└── NN_<样式>.wav      # 第 NN 行对应样式码的候选音频
```

样式码格式为 `<声音字母><两位速度><可选标志>`，例如 `K86` 表示 Kokoro `af_kore`、速度 0.86；`H84f` 在 `H84` 基础上叠加清晰化处理。完整对照见 [`references/voice-tuning.md`](references/voice-tuning.md)。

## 测试

```bash
# 离线 Python 单测（10 + 3 项）
python tests/test_review.py
python tests/test_role_score.py
```

```powershell
# 离线 PowerShell 测试（需 PowerShell 7；不打开 Edge、不发声）
pwsh -File tests/reading.ps1
pwsh -File tests/role_view.ps1
```

## 文档索引

- [`SKILL.md`](SKILL.md) — 主流程与强制规则（Agent 首先阅读）
- [`references/windows.md`](references/windows.md) — 现场核验、音频设备、授权后逐条操作、中断与同分复核、异常处理
- [`references/score-feedback.md`](references/score-feedback.md) — 解析面板读数、词序定位、单项调整、重录前检查
- [`references/role-play.md`](references/role-play.md) — 连续角色扮演：选角、备音、接话、复盘
- [`references/voice-tuning.md`](references/voice-tuning.md) — 实测分项、样式码、历次经验
- [`references/handoff.md`](references/handoff.md) — 接手旧任务与日志对照
- [`references/browser-compat.md`](references/browser-compat.md) — 浏览器兼容性：为何内置浏览器不能用于录音，只读与 Edge 扩展通道的正确用法
- [`docs/workflow.md`](docs/workflow.md) — 工作流程与设计说明：总流程图、行状态机、单条录音时序、复盘闭环、角色扮演流水线
- [`docs/origin-notes.md`](docs/origin-notes.md) — 最初的录音任务交接笔记（由原始 txt 整理，含个人工作目录路径，仅作历史参考）
- [`docs/handoff-prompt.md`](docs/handoff-prompt.md) — 给下一位操作者的完整交接提示词（历史资料）

## 已知限制

- **不支持 Agent 内置浏览器录音 / 提交**：IAB 是独立会话的 Electron 浏览器，无法沿用 Edge 的登录态与 `CABLE Output` 站点麦克风设置，现有 UIA / 音频会话脚本也定位不到它；只读核对可人工查看，但录音与提交必须使用已登录的 Edge。详见 [`references/browser-compat.md`](references/browser-compat.md)。
- UI Automation 定位依赖真实浏览器窗口与页面布局；目录自动收起、页面滚动、弹窗遮挡后必须重新定位控件，不能复用旧坐标或旧节点。
- 不同单元/题型的页面结构可能不同；进入新页要先核对课程、单元、页码、题型与原文，不能沿用旧页的缓存、行号或角色。
- 角色扮演一次 `Start` 对应整篇对话，无法在中途验证的异常（漏轮、错位、路由冲突）一律暂停而不是补播。
- 调音记录来自特定课程与机器的实测，不代表对其他题目或账号的分数保证。
- 本仓库不包含浏览器驱动、VB-CABLE 安装包或 TTS 模型；设备编号、PID、模型路径均需按现场重新核实。

## 版本与许可

- 当前版本：`0.1.0-preview`（0.1.0 预览版），为早期预览版本，接口与文档仍可能调整；变更记录见 [`CHANGELOG.md`](CHANGELOG.md)。
- 许可：[非商业学习分享许可](LICENSE) —— **仅供学习和分享，严禁任何形式的商业行为**。允许非商业的下载、学习、修改与分享（需保留署名与许可声明）；禁止出售、付费分发、收费培训 / 社群、代做代录、引流变现或任何直接、间接获利的使用。
- 当前为预览版，功能与文档可能随时调整；版本号见 `SKILL.md` 与 `settings.json` 的 `version` 字段。
- 本项目不是 OSI 认可的开源许可项目；除 [`LICENSE`](LICENSE) 明确允许的非商业行为外，不授予其他权利。
- 本项目与清华大学出版社、Unipus / 新世界交互英语平台无任何关联。
