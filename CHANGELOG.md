# 更新日志

本项目遵循语义化版本；当前为预览版本（`0.1.0-preview`），接口与文档仍可能调整。

## 0.1.0-preview（0.1.0 预览版）— 2026-12-31

首个公开预览版本。

### 包含

- `SKILL.md`：逐句跟读（Listen and repeat / Pronunciation）与连续角色扮演（Role play）主流程。
- `references/`：`windows.md`、`score-feedback.md`、`role-play.md`、`voice-tuning.md`、`handoff.md`。
- `scripts/`：UI Automation 视图与解析读取（`reading_analysis.psm1`）、解析复盘（`reading_feedback.ps1`、`review_score.py`）、单条录音（`reading_once.ps1`、`reading_session.ps1`）、角色扮演（`role_view.ps1`、`role_plan.py`、`role_run.ps1`、`role_audio.ps1`、`role_review.py`）、音素单点修改（`word_variant.py`）、日志汇总与目标分解析（`summarize_attempts.py`）。
- `tests/`：离线 Python 单测 `test_review.py`、`test_role_score.py`；离线 PowerShell 测试 `reading.ps1`、`role_view.ps1`（需 PowerShell 7）。
- 文档：`README.md`、`docs/workflow.md`、`docs/origin-notes.md`、`docs/handoff-prompt.md`。

### 说明

- 默认目标分 `default_goal = 95`（`settings.json`），可通过任务指令或参数覆盖。
- 仅提供 Skill 本体；`work/` 运行数据、TTS 模型、VB-CABLE 驱动与旧版本机脚本不在仓库内。
- 许可：**仅供学习和分享，严禁任何形式的商业行为**，详见 [`LICENSE`](LICENSE)。
