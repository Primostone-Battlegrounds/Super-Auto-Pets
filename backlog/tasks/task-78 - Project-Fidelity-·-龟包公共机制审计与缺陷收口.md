---
id: TASK-78
title: Project Fidelity · 龟包公共机制审计与缺陷收口
status: In Progress
assignee:
  - '@codex'
created_date: '2026-12-07 13:10'
updated_date: '2026-12-09 05:40'
labels:
  - turtle
  - gameplay
  - spdd
  - delivery-verify
  - epic-content-rules
milestone: m-5
dependencies:
  - TASK-77
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/177'
priority: high
type: bug
ordinal: 61000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.1.0

REASONS Canvas · Standard。Project Fidelity 的第二个独立 PR。第一阶段已合入 `a1c136b172af16f0c51220c9159d1e0ad3c23a32`；第二阶段审计余下公共机制，首发继续覆盖竞技场和本地八席双模式。

- **R · Requirements**　逐项审阅 106 个历史内容节点及共用交易、调度、战斗、召唤、属性、回放路径。修复已确认 P0/P1，登记 P2 与证据不足的版本差异。
- **E · Entities**　规则由商店、战斗状态、事件队列及领域实例承载。内容节点按目录类型和 ID 区分。原版来源、项目契约、提交及候选身份分别入账。
- **A · Approach**　先复用已有规则金样和双 Lua 回归，再针对已发现缺陷注入独立反例。保持单卡数值版本，优先修改公共规则。
- **S · Structure**　沿用现有领域、技能、测试及两个龟包设计文件。审计行复用既有覆盖表的历史来源和 ID。
- **O · Operations**　分路核对目录和共同机制，归并优先级与证据；从精确候选复验全量、严格 Host、原生回读及独立复审。
- **N · Norms**　固定候选 SHA、合并树、测试和 GIL 指纹。项目回归、Steam 公开资料与真机证据分别记录。原版证据不足的事项列入跟踪。
- **S · Safeguards**　单卡平衡和同期美术保留。正式配置仅双单人模式，零新增 Widget，资源按既有原生门禁回读。正式发布留待同包真机验证。

[覆盖表](../../docs/design/TURTLE-COVERAGE-v1.md) · [龟包规则规范](../../docs/design/TURTLE_PACK_SPEC.md) · [PR 集成](../../docs/QA.md#pr-集成)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 覆盖表包含 106 个唯一历史节点，逐项记录当前行为、来源、判定、优先级、测试和修复状态。
- [x] #2 同攻确定性、召唤容量与锚点、冻结货架与奖励、永久和临时属性生命周期均有可核查代码与回归。
- [x] #3 已确认 P0/P1 得到处理且新增根因有独立负向测试；P2、保留差异和证据不足事项可追溯。
- [x] #4 双 Lua、两个首发模式、现有无头及可靠性门禁、原生回读及预算通过。
- [ ] #5 独立审查及精确 GIL 候选指纹可追溯；官方双端结果和 Owner 复验步骤单独记录。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
按常规动物、稀有动物、召唤、食物、装备和状态逐项并行审计；统一公共机制缺陷等级和回归依据后实施修复，精确候选执行两模式验收并独立复审。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#177 82f8031 106 项历史复合 ID 相等、冻结货架/属性/优先级等逐项证据、四项变异、两 Lua 64 种子与双模式 Host/回读独审通过。Full 47830779309，本地 buildId 3b9b7d5e67bf-530db4beda56477495c5f86ede743152，GIL d1f28c61f82769324d3d201312defdb4451d7786a58923c7b47ca8d5030f0cba。保留 AC5，实际官方 PC/手机结果及同版 Steam 细节未验。
<!-- SECTION:NOTES:END -->
