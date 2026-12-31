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

## 下载与安装

Skill 不需要安装依赖包，下载后放进 Agent 的 skills 目录即可。

**方式一：直接下载 ZIP（推荐）**

1. 打开 [Releases](https://github.com/wake1103/tsinghua-elt-recording/releases/latest)，在 `v0.1.0-preview` 下点击 **Source code (zip)** 下载并解压。
2. 把解压出的文件夹放到 Agent 的 skills 目录，文件夹名保持 `tsinghua-elt-recording`：

| 客户端 | 放置位置 |
| --- | --- |
| WorkBuddy | `C:\Users\<你的用户名>\.workbuddy\skills\tsinghua-elt-recording` |
| 其他支持 Agent Skills 的客户端 | 其对应的 skills 目录 |

确认目标目录下能直接看到 `SKILL.md` 即安装完成。

**方式二：git clone**

```powershell
# WorkBuddy（用户级 skills）
git clone https://github.com/wake1103/tsinghua-elt-recording.git "$HOME\.workbuddy\skills\tsinghua-elt-recording"
```

之后更新执行 `git pull`（或重新下载覆盖）即可。装好后可以对新对话说“用 `$tsinghua-elt-recording` 只读核对当前页录音进度”来确认已生效。

> 仓库只含 Skill 本体；VB-CABLE、本地 TTS 模型和你的 `work/` 数据需要自备。录音前请先按下一节完成设置。

## 使用方法

### 首次设置

1. 安装 **VB-CABLE**；在 `edge://settings/content/microphone` 中把课程站点的麦克风设为 `CABLE Output (VB-Audio Virtual Cable)`。**不要**改 Windows 全局默认设备。
2. 用 **Microsoft Edge** 登录并打开课程页，保持标签页打开。内置浏览器不能用于录音和提交（见[浏览器兼容性](references/browser-compat.md)）。
3. 准备 `work/<tag>/` 目录：本页原文存为 `text.json`（按录音行顺序的字符串数组），候选音频存为 `NN_<样式>.wav`。脚本在 `work/` 的上一级目录运行。
4. 本机需有 PowerShell 7；目标分默认读 [`settings.json`](settings.json) 的 `default_goal`（当前 95），在任务里直接说目标分即可覆盖。
5. 仅用于教师允许合成语音、且你本人有权处理的课程。

### 怎么用

在对话中直接描述任务即可，例如：

- 查进度：“用 `$tsinghua-elt-recording` 只读核对当前页进度，不要点任何按钮。”
- 分析低分：“第 4 行 92 分，先读解析给建议，不要录音。”
- 逐句录音：“老师允许合成语音，我授权你录本页未达标的行，目标 95，已达标的不要重录。”
- 角色扮演：“这页是 Role play，我的角色是 Carmen，先核对全篇台词，等我确认再开始。”
- 提交：“本页每行都达到 95 分后再提交并核验回执。”

第一次建议按「只读核对 → 只预检（不带 `-Live`）→ 单行 `-Live` 试录」逐步确认，再继续整页。

### 常用参数

| 参数 / 设置 | 说明 |
| --- | --- |
| `-Live` | 唯一真正发声、录音的开关；默认只做只读预检 |
| `-Goal` | 本次目标分；`default_goal` 只是未指定时的默认值 |
| `-ExpectedScore` | 确认空白/未录填 `-1`；重录填当前实分 |
| `-Work` / `-Folder` | 工作目录 / 当前页目录 `work/<tag>/` |

其他参数与完整步骤见 [`SKILL.md`](SKILL.md) 和 `references/`。

### 注意

不改全局默认音频设备，不刷新草稿，不点 `Retry`，不为满分重录；达标即停，只认当前页有效分，你说停就停。仅供学习和分享，严禁商业用途。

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
