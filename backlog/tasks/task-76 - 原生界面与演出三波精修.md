---
id: TASK-76
title: 原生界面与演出三波精修
status: In Progress
assignee: []
created_date: '2026-12-06'
labels:
  - visual-fidelity
  - native
  - spdd
dependencies:
  - TASK-70
ordinal: 59000
---

## 任务说明

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.1.0

REASONS Canvas · Standard。范围为 v0.6.0 正式单人 `arena`、`solo_room` 的经营、对阵、战斗、结算及附属页表现精修。基线 `eca79a4d7e07c174e747002d9674586f3110bae2`，before 是 [Game delivery 47623731272](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47623731272)。源码、旧包与每轮新候选的身份分别登记。

- **R · Requirements**　R01–R16 覆盖项目原生画面、控件、事件和全部经营闭环。两个模式从大厅经多轮到真实终局，再返回及重开。每项按同状态的截图、真实输入、连续片段或权威文本验收。正式范围与 [发布配置](../../platform/product-release.json) 一致，保持玩法、规则数值和现有成就/进度语义。
- **E · Entities**　Session、run、room 持有唯一事实；真实快照与 BattleResult 事件驱动 VM、控制器与原生单根投影。命名和就绪使用既有提交点。最近战果与当前存活分离，回看只读战果。
- **A · Approach**　核实原片及旧包，先定静态可读性、结构和测法，再调演出并实跑。参考片只用于研究和验收，项目资产和授权原生资源用于运行时。实测缺失的目标记录阻塞，独立工程继续推进。
- **S · Structure**　沿用 theme/layout/solo projection、现有 Lua UI、现有 juice/controller 和验收脚本。规格与 R01–R16 证据索引单独维护，媒体进入忽略的 `build/evidence/`。冻结版本和历史资产保留。
- **O · Operations**　Wave 1 依次完成基线覆盖、组件布局、经营与前导；Wave 2 完成对阵、战斗及结果；Wave 3 完成附属页和闭环、同包终验。每波做构建、目视、交互和干净提交，最后独立复核视觉覆盖、交互规则、工程证据。
- **N · Norms**　所有证据绑定源码 SHA、buildId、原始 GIL SHA-256、模式、画幅、倍速、输入和复现入口。记录确证、源码推断及待测；实测 PASS/FAIL/BLOCKED/N/A，不做整体相似度替代。PR 附实际提交、BASE、合并树、命令和未验状态。
- **S · Safeguards**　正式单根按官方单组上限 `≤1,000` 计数，单容器直属 `≤48`，总 Lua `≤800,000 B`，单 Lua `≤320,000 B`，GIL `≤5 MiB`。沿能力与资源原生回读门禁，保持 `MILIASTRA_ALLOW_LIVE_WRITE=0`。同包官方 PC、手机证据分别收录，Owner 决定正式发布。

Stage A 预算核对：基线 `460da7ffd218` 的 996 个物理控件、直属最大 46 是候选实测值。正式单根按锁定版官方指南执行单组 1,000 上限。该基线余量为 4 个控件，按组件复用、回收、实测漂移的顺序施工。CI、真实 GIL 回读、下载复验及模拟器沿用同一有效门槛。 [官方指南，编辑项范围限制](https://github.com/FurinyaWorks/genshin-miliastra-mcp/blob/67772f2dc0150afc0925442c796beea9a9f89b87/knowledge/official/guide/mh74ae9fsg8i.md#L130)

Stage A 施工按 P0、按钮、弹窗、HUD 四个 PR 分批。P0 的两次复查分别补足鸽子关联说明的第二行和第 3 轮己方马、蚂蚁的实指针样本。按钮复查修复重复按压后未复色和图鉴返回时食物翻页标签状态错误。详见 [家族覆盖与官服复验表](../../docs/evidence/video-presentation-audit.md)。

| 实测阶段 | 原生构建与截图 | 返回结果 |
| --- | --- | --- |
| P0 首轮 → 加入两例实机报告 | 三次隔离 CI，耗时分别为 6 分 47 秒、6 分 48 秒、6 分 56 秒。最后一次绑定 66 张原图。 | 测宽、文本框、关联预览与真实指针回归通过，待 Owner 官服复验。 [最终 P0 记录](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47828625215) |
| Batch 1 按钮 | PR 完整工程回归 1 次，6 分 59 秒。 | 记录三项返工：连续按压复原、图鉴返回后的翻页状态、大厅对比度。 [验证](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47832455575) |
| Batch 2 弹窗 | PR 完整工程回归 1 次，5 分 11 秒。 | 记录一项视觉返工：命名词卡的选中及未选中对比度。 [验证](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47833140364) |
| Batch 3 HUD 与全家族复查 | 最后一轮合成回归 1 次，7 分 17 秒，同包截图 106 张。 | 独立检查涵盖两个模式、两个画幅，补拍母版同相位与已选命名词卡。各批次额外局部构建和截图没有统一计时。 [验证](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47833086406) |
| 三批组件合成 | 合并前在同一 GIL 上跑一次完整工程回归，输出模拟器两模式、两画幅共 98 张。 | 还原失败时保留原门禁。隔离环境无法抓取精灵，转用既有 GitHub runner 后取得零素材告警的同包证据。 [合成候选运行](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47829451445) |

[设计规格](../../docs/design/revisions/v4.1.0/SPECIFICATION.md) · [Living Spec](../../docs/specs/visual-fidelity-and-ux.md) · [覆盖账本](../../docs/evidence/video-presentation-audit.md)
<!-- SECTION:DESCRIPTION:END -->

## 验收条件

<!-- AC:BEGIN -->
- [ ] #1 固定源码、before 及原片身份，登记 R01–R16、完整时间轴、实测项和逐控件状态。
- [x] #2 Wave 1 实跑商店、共享控件、命名与实际就绪，验证布局、单次提交和遮罩拦截。
- [x] #3 Wave 2 两模式实跑对阵、战斗、回看、跳过、回合及终局；适用的八席在结果同屏。
- [x] #4 Wave 3 完成附属页、交互反馈、切场、恢复、图鉴与双模式连续闭环。
- [ ] #5 同候选回验原生 GIL 和工程日志，独立复审三路；双 16:9 与真实手机宽屏有证据，官方端如实记录。
<!-- AC:END -->

Wave 1 阶段验证已在 `13e067a85f288c9df7a76d501b9eea972ea2ab2a` 的 GIL 完成。适用的 480p 连续参考、三画幅原生模拟器和逐控件结果已入覆盖账本。Owner 指定 1080p 文件、终候选及官方双端仍留对应证据项。

Wave 2 最新阶段候选为 `88df8bccf1c8c721d358541a3751992cb5d287a5`，已确认入场和同屏结算、复核单边空位及密集浮字修正。生产可听录音和原片倍率/独立游戏音轨的限制分别记录。Wave 3 继续走正式工程和同包终验。

Wave 3 附属页及两模式连续实跑阶段候选为 `78345d35f2a1af1d98d43c9cef6ef2f5d6e14c36`。图鉴 106 项、切场和两模式第 6 轮终局后返回重开均有原生回执。阶段实跑的动态轨迹与最终同包录屏分别记账。

Stage 0 视觉闭环与 `BtnBattle`（结束回合）纯平双描边精修已落地正式工程入口（`scripts/extract-widget-ownership.mjs`、`scripts/visual-gate/`、`docs/specs/visual-targets/btn-battle-1080p.json`、`docs/CAPABILITIES.md`），回收 `-1` 物理控件（`995/996`），`STAGE0_POC_GATE`（20/20 目标项 + 2/2 保护非目标 `MAE=0.0` + 1/1 资源预算 + 5/5 真实点击探针）与四路故障注入/回滚复验通过；`STAGE0_POC_GATE` 严格独立于全量 `TASK-76 --require-reference`，AC #1/#5 及官方 PC/移动端真机验收仍保持待办。

2026-12-08 Owner 裁决的正式单人大厅收口采用固定四行六按钮。当前模式续局、跨模式确认、三阶段局内放弃及失败恢复按 [Living Spec](../../docs/specs/visual-fidelity-and-ux.md#正式单人大厅与挂起对局) 验收。实际基线为 `d97a5adb3f284fd57d27d3ab2a3336018e714730`，Solo GIL 回读 1 根、992 个物理控件、最大直属 45。合并前以 PR HEAD 的同包双画幅和原生回读记录真实差值，官方 PC 和手机保持待验。
