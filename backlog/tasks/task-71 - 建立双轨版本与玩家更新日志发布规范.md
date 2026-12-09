---
id: TASK-71
title: 建立双轨版本与玩家更新日志发布规范
status: Done
assignee: []
created_date: '2026-12-05 13:26'
updated_date: '2026-12-09 05:40'
labels:
  - epic-release
milestone: m-5
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/149'
ordinal: 55000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.0.0
Builder: Codex
WriteScope: docs/QA.md, CHANGELOG.md

## REASONS Canvas · Standard

### R — Requirements
从最新 develop 提交治理 PR。完成历史技术版本、候选与实际公开上线的轻量对账，交付封版和上线归档两条口令。

### E — Entities
product-release.json 表示当前工程版本与正式配置，GitHub Releases 保存实际平台映射与同包归档，CHANGELOG 保存玩家文案。

### A — Approach
工程 SemVer 与千星显示版本独立决策。复用 BUILD.json、ACCEPTANCE.json、buildId、源码 SHA、GIL 摘要和回下载回执。

### S — Structure
在 QA 原地增补现行 SOP，在根目录建立玩家日志。设计修订、正式配置和运行时保持现有契约。

### O — Operations
核对分支、历史 Tag 与交付运行。用现有候选演练首发、功能开关、重试和归档，独立只读评审后交付 develop PR。

### N — Norms
玩家日志只写正式配置已启用的实际交付。正式映射须有目标作品的实际公开凭证，历史缺证在 PR 标记。

### S — Safeguards
保留作品、历史 Tag、候选身份及现有验收门禁，本轮禁止实际发版和构建。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 QA 与 CHANGELOG 提供统一模板、双轨版本决策、幂等封版和同包归档流程。
- [x] #2 PR 记录历史快筛、真实演练范围、验证结果和独立评审。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#149 bb8fca6 提供 docs/QA.md 和 CHANGELOG 规范、历史快筛、真实范围演练、测试结果和独立通过。直接下载 403、正式平台凭证未知按 PR 留证；不影响此规范卡 AC。
<!-- SECTION:NOTES:END -->
