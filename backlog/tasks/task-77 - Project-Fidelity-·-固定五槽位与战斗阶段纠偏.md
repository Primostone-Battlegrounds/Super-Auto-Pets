---
id: TASK-77
title: Project Fidelity · 固定五槽位与战斗阶段纠偏
status: Done
assignee:
  - '@codex'
created_date: '2026-12-07 12:48'
updated_date: '2026-12-09 05:40'
labels:
  - turtle
  - gameplay
  - spdd
  - epic-core-play
milestone: m-5
dependencies: []
priority: high
type: bug
ordinal: 60000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.1.0

REASONS Canvas · Standard。Owner 在 Project Fidelity 中确认，自由落位及移除后站位保留属于首发规则。施工基线为 `460da7ffd218ab15161c630e47da219a0e726860`；首发覆盖 `arena` 与 1 真人 + 7 AI 的 `solo_room`。

- **R · Requirements**　五个可独立落位的固定槽。购买、移动、交换、合并和驱逐按显式槽位事务提交，失败零副作用。开场技能及连锁稳定后才允许全体前移。
- **E · Entities**　商店队伍保存绝对槽位；战斗快照独立复制。实例 UID、事件中的位置和原槽锚点供规则选择与回看消费。
- **A · Approach**　固定索引显式遍历公共队伍；按事件契约区分登记时锁定和执行时选择；复用现有 UI、载入、回放及目标选择入口。
- **S · Structure**　Lua 领域由商店、队伍、战斗与事件模块持有规则，AI、存档、原生控制器与回放按同一槽位契约消费。规则更新沉淀在现有龟包规范。
- **O · Operations**　先复现错误，再分路修复并集成；从准确候选验证两版 Lua、反向变异、现有原生回读与独立复审，合并后核对实际源码树。
- **N · Norms**　单卡历史数值冻结。满级合并、装备、经验及限次边界只按可靠同版本证据纠正；证据不足时保留现有规则并登记。每项候选验收记录命令、实际源码和包身份。
- **S · Safeguards**　新增 Widget 为零，单根 ≤996，Lua 总量 ≤800,000 B，单 Lua ≤320,000 B。遵循既有更严格门禁；只在隔离目录构建 GIL，真机结果单独记录。

[龟包规则规范](../../docs/design/TURTLE_PACK_SPEC.md) · [研究覆盖表](../../docs/design/TURTLE-COVERAGE-v1.md) · [PR 集成](../../docs/QA.md#pr-集成)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 32 种队形的计数、遍历、复制、序列化往返保留身份、槽位和属性；合法前移保持相对顺序。
- [x] #2 五槽指定购买和全部源目标拖放正确；售出、队内合并及吃药保留其他槽位，失败保存交易和随机状态。
- [x] #3 开战连锁及待处理复活先结清；稳定胜负、合法前移、位置索敌和亡语召唤均通过回归。
- [x] #4 两个首发模式保留 AI、存档、对手快照、回看与实际输入链路，全部五槽可用。
- [x] #5 隔离注入强制首槽落位、出售压缩、开战提前压缩三项故障时，对应断言复红。
- [x] #6 精确候选提交通过两版 Lua、严格 Host 和资源门禁；短片、GIL 构建标识、SHA-256 及待真机项可追溯。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
商店与事务、开战与索敌、AI 与原生数据链路分别实现；集成后独立复核固定槽、事件边界、回放和变异，复用现有工具链构建正式单人候选。
<!-- SECTION:PLAN:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
PR #172 已合入 a1c136b172af16f0c51220c9159d1e0ad3c23a32，合入树与独立复审一致。双 Lua、严格 Host、三项反向变异、原生和 GitHub Full 均通过；同包指针短片保留。Steam 原版细节及千星官方双端仍按交付流程核实。[PR #172](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/172) · [Full 验证](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47825972236)
<!-- SECTION:FINAL_SUMMARY:END -->
