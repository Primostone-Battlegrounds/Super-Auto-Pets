---
id: TASK-69
title: 战斗听感与叠音长尾调优
status: Done
assignee: []
created_date: '2026-12-04'
updated_date: '2026-12-04 18:28'
labels:
  - audio
  - ux
  - battle
  - p1
dependencies:
  - TASK-68
ordinal: 53000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

SPDD · REASONS Canvas Lite（PR-2：战斗听感与叠音长尾调优，同时收口并发合入 PR #143 引起的 `TASK-67 -> TASK-68` 编号冲突）：
- **R**：保留清脆短促的碰撞主音（`impact` `40113`），排除同一交锋中冗余或刺耳的受击/阵亡叠音与长尾；保留独立技能伤害、护盾、召唤等有实际信息价值的反馈，使 1x/2x/3x 连续交锋无听觉疲劳。
- **E**：`src/autopets/audio_catalog.lua` 唯一管理音效资源与参数，`src/autopets/juice.lua` 负责演出时序，`platform/turtle_ui_common.lua` 负责公共音频仲裁，`platform/turtle_ui.lua` 负责暂停/跳过/静音生命周期。
- **A**：先以同一战斗回放输出普攻、重击、单杀、双杀、连战（1x/2x/3x）事件触发时序表定位根因，再最小化调整触发语义、长尾资源配置与同帧战斗仲裁策略；不新建音频框架，不做离线波形/FFT 分析。
- **S**：改动限定于音效注册表、战斗演出调度、公共音频仲裁、播放控制生命周期、Living Spec 规范沉淀及对应回归测试；保持领域引擎、确定性战斗结算与美术资产零影响。
- **O**：定位根因 → 最小化修复 → 输出修复前后时序表并回归 1x/2x/3x、暂停、跳过、静音 → 独立只读 Agent 复审通过后合入 `develop`。
- **N**：战斗打击感来自清晰瞬间反馈而非叠加堆砌；增量写回 `docs/specs/visual-fidelity-and-ux.md`。
- **S**：严守单组控件 `<= 996`（`+0` 净增）、Lua 预算（单 `<= 320,000 B`、总 `<= 800,000 B`）、GIL `<= 5 MiB`、严禁恢复已淘汰音效（`50055`/`50867`/`50622`）及以模拟器/测试冒充官方客户端真实听感验收。
<!-- SECTION:DESCRIPTION:END -->
