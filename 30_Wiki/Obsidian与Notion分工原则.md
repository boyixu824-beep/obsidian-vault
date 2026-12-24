---
title: Obsidian 与 Notion 分工原则
created: 2026-12-23
updated: 2026-12-23
tags:
  - pkm
  - workflow
  - notion
  - obsidian
status: evergreen
---

# Obsidian 与 Notion 分工原则

## 核心铁律：单一事实源（SSOT）

任何一类信息只能有一个**唯一写入与维护主家**，另一侧最多只放链接或由 AI 单向提炼的快照，绝不两边同时手改。

## 切分标准

| 维度          | Obsidian（本地优先）                | Notion（云端协同）                               |
| :---------- | :---------------------------- | :----------------------------------------- |
| **内容形态**    | 纯文本 Markdown + 轻量 WebP 截图     | 关系型数据库、看板、大体积附件                            |
| **典型场景**    | 技术原理、排障复盘、提示词、LLM Wiki、私密思考   | 任务排期、采购/资产台账、PDF 手册、对外分享页                  |
| **AI 协同方式** | Antigravity 直接读写编译 + Git 回滚护盾 | 通过 Antigravity Notion MCP 单向提取精华入库，或单向对外发布 |

## 防呆口诀

- **要看板、大附件、发给别人看 → 放 Notion**
- **要沉淀、AI 反复读写编译、绝对数据主权 → 放 Obsidian**

## 关联
- 返回 [[README]]
