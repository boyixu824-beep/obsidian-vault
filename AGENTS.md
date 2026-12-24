# Obsidian Vault AI Agent 操作宪章

本文件是所有 AI 智能体（Antigravity、Claude Code、Gemini CLI、Copilot 等）操作本知识库时必须遵守的底层规则。

## 1. 安全红线（强制执行）
- **严禁静默删档**：未经用户明确确认，严禁永久删除 `20_Projects/` 与 `30_Wiki/` 下的非草稿笔记。
- **护链移动与改名**：重命名或移动已有笔记时，优先使用 `obsidian rename` / `obsidian move` 让 Obsidian 自动更新全库双向链接，避免裸用文件系统 `mv` 破坏引用。
- **大文本与特殊字符防损坏**：若写入内容超过 4 KB 或包含反斜杠（如 Windows 路径、LaTeX 公式），直接写入目标 `.md` 文件而非通过 `obsidian create content=` 传参，避免 `\n` / `\t` 被转义损坏。
- **批量操作前先留回滚点**：执行大规模归档、批量改 Frontmatter 或重构目录前，先检查 `git status` 并提示/建立一次干净的 Git Commit。

## 2. 目录归档规范
- `00_Inbox/`：待消化的原始剪藏、临时灵感与 Android 手机端速记。
- `10_Daily/`：每日笔记与 AI 对话压缩记录（命名格式 `YYYY-MM-DD.md`）。
- `20_Projects/`：活跃项目、工程技术设计、代码工作区、个人提示词库与排障复盘记录。
- `30_Wiki/`：经过提炼、去重与结构化编译的常青知识卡（LLM Wiki 主区）。
- `90_Templates/`：标准笔记模板，不存放正文内容。

## 3. 已迁入项目约定与按需附件边界
- `20_Projects/提示词/`：个人第一性原理提示词与全局技能库（`rules/`、`skills/`、`prompts/`）。
- `20_Projects/螺丝机/`：锁螺丝机/下板机工程与分析目录。**注意**：`附件/` 与 `附件说明书/`（及 `附件说明书.7z`）为按需大附件，默认**严禁主动扫描、遍历或读取**，仅当用户明确点名或 `@` 提及时按需读取；同时已由 `.gitignore` 与 Obsidian `userIgnoreFilters` 排除，不入 Git 同步。
- `20_Projects/项目2/`：CODESYS 3 轴 CNC 圆弧程序源码与指南。
- 受系统 Hook 保护的本地桌面控制器仍保留在原路径 `E:\Gemini\ai电脑控制器`，仅限调用，严禁在此工作区修改。

## 4. Frontmatter、双链与图像规范
- 新建或编译写入 `20_Projects/`（纯笔记）与 `30_Wiki/` 的笔记必须包含 YAML Frontmatter：
  - `title`、`created` (`YYYY-MM-DD`)、`updated` (`YYYY-MM-DD`)、`tags`（≤ 5 个）、`status` (`seed` | `growing` | `evergreen`)、`source`（可选）。
- 笔记正文互链使用 `[[笔记名]]` 双向链接；图片附件统一使用相对路径 `![](assets/xxx.webp)`。
- 每次沉淀新笔记到 `30_Wiki/` 时，主动检索并补充 2~5 条与已有笔记的合理双链，避免制造孤儿笔记。

## 5. Notion 与 Obsidian 并存边界（SSOT）
- **Obsidian（本库）只管**：纯文本知识资产、深度思考、项目代码与工程文档、提示词、AI 对话编译沉淀与轻量 WebP 截图。
- **Notion 负责**：任务看板、多维数据库台账、大体积附件共享以及对外分享与多人协作页面。
- **严禁两边同步维护同一份内容**：需要跨工具关联时，只放链接或通过 Antigravity 做单向提炼归档。
