---
id: TASK-75
title: 外迁历史媒体并保留归档入口
status: Done
assignee: []
created_date: '2026-12-06 05:05'
updated_date: '2026-12-06 05:06'
labels:
  - docs
  - spdd
dependencies: []
ordinal: 57000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.0.0

- R — 历史验收媒体独立归档，减少当前工作树体积。
- E — 查阅型截图、动图、视觉对照图及对应基线。
- A — 盘点引用后使用公开只读 Drive，复验匿名内容并保留独立恢复入口。
- S — Git 保留生产资源、冻结设计与机器校验依赖，轻量索引连接 Drive。
- O — 验证逐项 SHA-256，处理原有链接，执行无 Drive 全量回归及原生构建。
- N — 新证据默认生成于忽略目录，由 Agent 归档。
- S — 正常短分支和 PR 集成，保护历史及既有交付。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 65 项历史媒体的归档可匿名恢复并逐项匹配 SHA-256。
- [x] #2 常规开发、测试与原生构建可在无 Drive 环境运行。
<!-- AC:END -->
