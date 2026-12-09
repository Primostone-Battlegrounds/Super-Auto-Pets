# 产品路线图

《小动物自走棋》是千星奇域的轻量 2D 自走棋。玩家在完整 Turtle Pack 图鉴（60 常规动物 + 1 稀有树懒 + 7 召唤物 + 27 食物 + 11 装备，共 106 项）中经营商店、培养五格阵容，每轮配对进行自动战斗。

| 阶段 | 产品版本 | 方向 |
| --- | --- | --- |
| NOW | v0.6.0 单人首发 | 单人竞技场（`arena`）、本地 1+7 AI 八席吃鸡（`solo_room`）、完整 106 项 Turtle 图鉴、玩法机制与数值、全流程视觉成品化及正式交付。 |
| NEXT | v0.7.0 单人体验深化 | 提升美术品质与构筑丰富度，继续数值平衡并处理玩家反馈。 |
| LATER | v1.0.0 与长期扩展机会 | 逐步评估成长、复玩与动物扩展。实时多人联机、在线房间匹配与实时好友对战无承诺版本或日期。 |

当前只细化 v0.6.0。两个单人模式共用完整 Turtle 图鉴及玩法机制。公共八人在线匹配已停用，由本地 1 人与 7 AI 实际经营、自动配对和完整淘汰排名承接八席体验。单人共用能力与异步镜像规划保留。实时联机实现、开关和诊断记录保留为历史资料。

本版任务、剩余验收和证据见 [Backlog v0.6.0 里程碑](../backlog/milestones/m-5%20-%20v0.6.0.md)。正式候选沿用 [单人构建清单](../platform/product-release.json) 和 [QA 验收要求](QA.md#持续交付验收)，核对完整流程、双模式和同包官方 PC／手机证据。

## 产品、设计和工程版本

- **产品**由本路线图与正式构建清单绑定。实现是代码具备能力，合并是变更进入目标分支，启用由正式构建范围决定，发布须经项目负责人按独立授权执行。CI 工件属于隔离候选。
- **设计**由[设计清单](design/manifest.json)记录生效范围、独立批准的实现版本及历史。v0.6.0 继承 Active v2.0.0 在当前产品范围内的共用参照。清单内原有产品版本标明设计获批时的基线。新的设计通过既有 Draft、Proposed、Active 流程及独立评审生效，已批准的设计资产保留原 SHA。设计来源和未证实的原作版本沿用其既有证据记录。
- **工程**由仓库维护者管理，工作项记录在 Backlog.md，变更和 CI 记录在 GitHub PR。候选由固定工具链隔离构建，并以源码提交、GIL SHA-256 和对应层级的证据追溯。 [QA](QA.md) · [工具链](../platform/toolchain-lock.json)

## 历史

早期单人提案见 [PR #5](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/5)。G0–M4 和三模式 v0.5.0 交付目标保留在历史里程碑与提交，本路线图接续其产品范围。最后一个旧范围候选由 develop 精确提交生成。 [M1–M4 与旧范围](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/d250191f94797356c4bc60c0b492cf91f007b464/docs/PRODUCT.md) · [v0.5.0 基线候选](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/45825304763)
