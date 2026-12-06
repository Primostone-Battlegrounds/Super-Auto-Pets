---
id: TASK-44
title: 集成 · 暂存候选的默认关闭预览
status: In Progress
assignee:
  - '@codex'
created_date: '2026-11-29 14:02'
updated_date: '2026-11-30 16:30'
labels: []
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/58'
  - >-
    https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/commit/7626203cbd6844d36f9878064e7e0c9ed5a768a0
type: chore
ordinal: 36000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

收拢旧界面与扩充目录候选，把可独立验证的入口提前集成到 develop。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 命令行显式选择六阶 60 只动物目录，保留兼容和 18 只动物入口。
- [x] #2 原生内部构建可显式预览大厅玩法说明，现有正式构建不包含该入口。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
沿现有 CLI 和原生内部构建入口移植隔离切片，保留候选原始提交，验证双版本 Lua 和原生回读。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
种子 7 在 Lua 5.3 和 5.4 分别从兼容、`--release` 和 `--expanded` 入口完成购买、战斗和结算并进入第 2 轮。各入口在两版 Lua 的输出逐字节一致。目录回归验证首发 18 只、扩充 60 只动物。

隔离回读覆盖内部默认、内部 `--preview-lobby-guide` 和正式构建。Beyond Simulator 通过实际指针点击核对五种画布上的说明开关、三行文字和默认提示恢复，并检查两个默认关闭的构建均无说明控件。官方客户端验收待单独进行。
<!-- SECTION:NOTES:END -->
