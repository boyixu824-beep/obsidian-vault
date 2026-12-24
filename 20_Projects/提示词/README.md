# 第一性原理对话提示词库（全局插件）

本目录是 Antigravity 全局插件 `first-principles-prompts` 的单一真实源（通过全局 `~/.gemini/config/plugins.json` 直接挂载），确保在**所有工作区与未来对话**中自动生效且免手动同步。

## 包含内容

- **全局常驻规则（`rules/AGENTS.md`）**：每次回答自动执行 5 条底层基准（忠于事实反迎合、明确知识边界、结论先行、先对齐关键变量、面向行动）、项目开发前的 GitHub 同类项目对标规范，并授权默认读取使用 `E:\ObsidianVault\20_Projects\提示词` 下的提示词。
- **6 个按需触发的专项技能（`skills/`）**：
  - `first-principles-thinking`：第一性原理深度拆解
  - `critical-review-redteam`：批判性审视与红队挑刺
  - `structured-learning-feynman`：费曼学习与心智模型构建
  - `writing-and-expression`：高密度写作与去 AI 味改写
  - `meta-prompt-optimizer`：提示词诊断与重构器
  - `system-diagnosis-and-safety`：工程排障、中断恢复与安全审查
- **提示词归档源（`prompts/`）**：可跨平台复制的独立提示词源文件，也是新增 `.md` 提示词的默认存放区。

## 新增提示词用法

1. **想让系统自动发现并按场景路由**：在 `skills/<技能名>/SKILL.md` 新建技能文件（含 YAML `name` 与 `description`）。
2. **随手归档或临时启用**：直接把 `.md` 文件放入 `prompts/`，全局规则已默认授权所有项目直接读取并使用。

## 管理方式

在 Antigravity 的 Customizations 页面中可随时一键开启或关闭本插件；所有更改即时生效，无需重启。
