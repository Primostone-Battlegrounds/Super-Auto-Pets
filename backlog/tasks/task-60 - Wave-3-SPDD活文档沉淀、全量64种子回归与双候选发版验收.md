---
id: TASK-60
title: Wave 3：SPDD 活文档沉淀、全量 64 种子回归与双候选发版验收
status: In Progress
assignee: []
created_date: '2026-12-04'
updated_date: '2026-12-04 11:45'
labels:
  - docs
  - spdd
  - qa
  - release
  - wave3
dependencies:
  - TASK-58
  - TASK-59
ordinal: 51000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

Turtle Pack v4 成品化突破 **Wave 3**（收尾精修、SPDD 活文档沉淀与双生产候选发版验收）：
1. **Wave 2 P2 轻量收尾（`+0` 控件）**：清理 `platform/turtle_ui_battle.lua` 中 `format_event_banner(bvm, pet_index)` 未使用的第二参数；复核三套战斗生态 `BATTLE_BIOMES` 的 `BiomeSkyGrad` 区分度与和谐度。
2. **SPDD 活文档与权威规范同步**：
   - 新建长期权威 Living Spec [`docs/specs/visual-fidelity-and-ux.md`](../../docs/specs/visual-fidelity-and-ux.md)，完整沉淀 8 项已稳定视觉与交互契约。
   - 同步 [`DESIGN.md`](../../DESIGN.md)（修正过时的 `960` 单组预算与按钮/瞄准/去日志描述，对齐当前 `<= 996 < 1,000` 单组红线与多组 `PENDING_OFFICIAL_CLIENT` 策略），核对 [`docs/QA.md`](../../docs/QA.md)。
   - 新建 [`docs/evidence/visual-breakthrough-verification.md`](../../docs/evidence/visual-breakthrough-verification.md)，记录基线 `5742623` 与当前版本在 `--delivery` / `--formal` 双构建下的实测预算对照、全量 64 种子回归、双候选 GIL 构建与 Beyond Simulator 实跑验收及官方客户端待验清单。
3. **全量验证与双生产候选 GIL 构建（`MILIASTRA_ALLOW_LIVE_WRITE=0`）**：
   - 冻结设计守卫（`check-frozen-design.sh`）、设计契约（`check-design.mjs implementation`）、`git diff --check`。
   - 全量 64 种子双版本 Lua 5.3/5.4 回归（`sh scripts/check.sh`）。
   - 隔离构建并校验 `--delivery`（3 模式诊断候选）与 `--formal`（单人正式生产候选）两份 GIL，并分别完成 Beyond Simulator 全链路视觉与交互验收。

[设计总纲](../../DESIGN.md) · [视觉与交互活文档](../../docs/specs/visual-fidelity-and-ux.md) · [验收证据](../../docs/evidence/visual-breakthrough-verification.md)
<!-- SECTION:DESCRIPTION:END -->
