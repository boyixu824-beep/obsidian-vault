---
title: ObsidianVault 使用主页
created: 2026-12-23
updated: 2026-12-23
tags:
  - meta
  - index
status: evergreen
---

# 欢迎来到 ObsidianVault

本仓库采用 **Local-First + GitHub 免费同步 + 混合双轨 AI（0 元方案）** 架构，与 **Notion** 长期并存分工。

## 目录导航

- `00_Inbox/` — 临时收件箱（手机随手记、网页剪藏，优先写新文件避免 Git 冲突）
- `10_Daily/` — 每日笔记与 AI 对话压缩归档
- `20_Projects/` — 工程/项目技术文档、排障复盘与架构决策
- `30_Wiki/` — 经 AI 编译沉淀的常青知识卡（参见 [[Obsidian与Notion分工原则]]）
- `90_Templates/` — 日记、项目卡、知识卡标准模板

## 工具边界速查（单一事实源）

- **放这里（Obsidian）**：长期知识复利、技术排障与架构笔记、私密思考、AI 高频编译文档、轻量 WebP 截图。
- **放 Notion**：任务看板与多维数据库、大体积附件（PDF/原图/视频）、对外展示与多人协作文档。

## 首次启用剩余检查清单

- [ ] 在桌面版 Obsidian（`E:\Apps\Obsidian`）以「打开本地文件夹」方式挂载 `E:\ObsidianVault`
- [ ] **设置 → 常规 → 命令行界面（CLI）**：打开开关并注册到 PATH（终端执行 `obsidian help` 验证）
- [ ] 在 GitHub 创建私有仓库并执行 `git remote add origin <URL>` + `git push -u origin main`
- [ ] Windows 端安装 4 个极简插件：`Obsidian Git`、`Image Converter`（WebP 质量 75~80，限宽 1600px）、`Smart Connections`（免费本地嵌入）、`Copilot`（免费基础版 + Google AI Studio 免费 Key，可选）
- [ ] Android 手机安装 `Obsidian` + `GitSync`（用 Fine-grained PAT 克隆到 `Documents/ObsidianVault`，手机端不装 `Obsidian Git`）
