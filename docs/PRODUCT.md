# 产品路线图

《小动物自走棋》是千星奇域的轻量 2D 自走棋。玩家在完整 Turtle Pack 图鉴（60 常规动物 + 1 稀有树懒 + 7 召唤物 + 27 食物 + 11 装备，共 106 项）中经营商店、培养五格阵容，每轮配对进行自动战斗。

| 阶段 | 产品版本 | 方向 |
| --- | --- | --- |
| Now | v0.6.0 单人首发版 | 主菜单、商店与阵容、战斗表现、结算、单人竞技场（`arena`）与单人 1+7 AI 八席吃鸡（`solo_room`），完整 106 项 Turtle 图鉴。好友 1v1（`friend_duel`）由单一编译期开关控制。 |
| Next | v0.7.0 体验深化与可选好友联机 | 美术与构筑丰富度、玩家内测与数值平衡；按需打开 `friendDuel=true` 交付 1–2 人好友 1v1。 |
| Next | v1.0.0 正式首发 | 内测反馈整改、正式上线。 |
| Later | 产品机会池 | 成长与留存、重复游玩价值、动物扩展包、竞技与社交。 |

> **范围变更决议（已生效）**：原公共 8 人在线匹配（`AP_EightRoom` / `AP_EightBot` / `AP_EightFight`）已**正式停用并从所有构建中移除**。八人吃鸡体验由本地 1 人 + 7 AI 真实经营（`solo_room`）承接，与 `arena` 共享完整 106 项 Turtle 图鉴且完全解耦联机。

当前只细化 v0.6.0。随着证据和反馈积累，再滚动细化后续版本。

## v0.6.0 Backlog

| 工作项 | 验收范围 |
| --- | --- |
| TASK-41 · 界面与交互 | 核对主菜单、商店与阵容、战斗反馈、图鉴和结算。沿用已批准的项目设计、项目原创美术及千星原生控件。 |
| TASK-34 · 八人吃鸡（已转为本地 `solo_room`） | 公共 8 人在线匹配已停用；现验收本地 1 人 + 7 AI 真实经营、完整 8 席淘汰排名、无倒计时立即开战、连打重启稳定性与单人隔离。 |
| TASK-35 · 内容可玩性 | 在完整 106 项 Turtle 图鉴范围内核对商店、技能、数值、构筑和美术（可选好友 1v1 服务端核心仍沿用清单中的 18 宠 / 12 食 / 5 衍生物核对表）。 |

[正式构建清单](../platform/product-release.json)通过单一编译期开关 `friendDuel` 统一驱动功能与关卡人数：`friendDuel: false`（默认，`--solo` / `--formal`）生成 `1..1` 人关卡，启用 `arena` + `solo_room` 并完整裁剪好友 1v1 UI/协议/节点图；`friendDuel: true`（`--with-friend` / `--delivery`）在同一关卡 GUID 上生成 `1..2` 人关卡，额外启用 `friend_duel`（显式选择 + 双人实名确认 + 双方准备）。公共 8 人在线节点图在**所有构建中均关闭并裁剪**。[隔离候选验收](../platform/GAME.md)

## 产品、设计和工程版本

- **产品**由本路线图与正式构建清单绑定。实现是代码具备能力，合并是变更进入目标分支，启用由正式构建范围决定，发布须经项目负责人按独立授权执行。CI 工件属于隔离候选。
- **设计**由[设计清单](design/manifest.json)记录生效范围、独立批准的实现版本及历史。v0.6.0 继承 Active v2.0.0 在当前产品范围内的共用参照。清单内原有产品版本标明设计获批时的基线。新的设计通过既有 Draft、Proposed、Active 流程及独立评审生效，已批准的设计资产保留原 SHA。设计来源和未证实的原作版本沿用其既有证据记录。
- **工程**由仓库维护者管理，工作项记录在 Backlog.md，变更和 CI 记录在 GitHub PR。候选由固定工具链隔离构建，并以源码提交、GIL SHA-256 和对应层级的证据追溯。 [QA](QA.md) · [工具链](../platform/toolchain-lock.json)

## 历史

早期单人提案见 [PR #5](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/5)。M1–M4 和三模式 v0.5.0 交付目标保留在各自里程碑与历史提交，本路线图接续其产品范围。最后一个旧范围候选由 develop 精确提交生成。 [M1–M4 与旧范围](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/d250191f94797356c4bc60c0b492cf91f007b464/docs/PRODUCT.md) · [v0.5.0 基线候选](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/45825304763)
