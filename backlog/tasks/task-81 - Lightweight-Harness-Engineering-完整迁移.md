---
id: TASK-81
title: Lightweight Harness Engineering 完整迁移
status: Done
assignee: []
created_date: '2026-12-12 15:30'
updated_date: '2026-12-12 15:40'
labels:
  - chore
  - harness
  - qa
milestone: m-5
dependencies: []
type: chore
ordinal: 64000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.1.0

### 目标
- 将仓库研发工作流一次性完整迁移至 Lightweight Harness Engineering，正式退役 SPDD 分级与 REASONS Canvas 强制模板。
- 将根目录 `AGENTS.md` 收敛为精简导航索引，补齐容量门禁（`>120` 警告、`>200` 阻断）与受保护路径防篡改检查（自动锁基线、禁止覆盖重置、覆盖提交/暂存/工作区/未跟踪、可信基线集成执行、客户端 Hook 辅助防线）。
- 完整继承既有硬工程护栏，固化三时机本地门禁、自主执行与项目管理闭环。

### 边界
- 最小侵入式迁移，复用现有本地门禁与工程脚本；不重构游戏业务、不重写测试框架、不新增云端 CI。
- 保留历史归档目录与只读文档；严禁削弱已有测试断言、性能红线、玩法契约或引入永久性绕过机制。

### 验收
- `AGENTS.md` 收敛完成，容量检查正常/警告/阻断三种场景具备真实实测输出。
- 受保护路径检查通过对抗性测试（已提交、已暂存、未暂存、未跟踪、基线覆盖/变基、篡改门禁脚本等）。
- 活跃规则不再残留旧 SPDD / REASONS Canvas 强制要求；已有硬工程护栏逐项核对无遗漏。
- 通过独立复审与完整本地门禁，合入 `develop` 并回填任务状态。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 活跃规则与指引清除 SPDD / REASONS Canvas 强制要求，保留历史只读归档。
- [x] #2 `AGENTS.md` 精简为导航索引，容量检查覆盖正常、警告（>120 行）与阻断（>200 行）三场景实测。
- [x] #3 受保护路径防篡改检查通过全部对抗性测试（含已提交、已暂存、未暂存、未跟踪、禁覆盖/禁重置、变基阻断与可信基线执行）。
- [x] #4 完整继承既有硬工程护栏并通过本地门禁与独立复审，合入 `develop` 后更新任务闭环。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-12 PR #261 已合入 develop（merged SHA e7067e5428396161b6e9988f148c99eb3cc1da94，独立复审 Round 2 APPROVED，Node 30/30、Lua 5.3/5.4 根套件各 15/15、Native lobby 1/1、check-quality 317/400 生产行全过）。
<!-- SECTION:NOTES:END -->
