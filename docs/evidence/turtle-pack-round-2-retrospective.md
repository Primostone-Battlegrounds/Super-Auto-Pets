# Turtle Pack 第二轮成品化复盘

这次「许愿式编程」从一套已有的 Turtle Pack 规则、素材、商店状态机和多人底座出发，目标是把示例验证入口推进成完整的千星原生体验。玩家能从大厅开局、买宠布阵、看完战斗、结算并再开一局，过程中觉得画面精致、动物可爱、操作舒服。项目原有规则和正式版本契约照常适用，新的交付放在隔离候选中。[当轮提示词原文](archive/sap-round2-master-prompt-v2.md)

## 值得复用的决策

1. **把质量愿望落到玩家动作。** 用完整的局内流程验收可玩性，在实际尺寸看动物和图标，在连续帧或录屏看冲撞、技能、顿帧和操作反馈。自动化验证规则正确性与容量，视觉盲审分别判断改动是否有提升，以及成品是否达到预先选定的质量参照。
2. **先做代表样板，再铺开。** 开局阶段并行验证全流程骨架、平台预算和视觉方向。等预算和渲染接口可用后，用商店、战斗、少量动物和代表性动效定标。先允许调整构图，选定目标后再让原生实现与目标按同一场景比较。
3. **把常规决策交给主控，同时规定何时停。** 提示词授权主控找够用的参考、明确共享文件的唯一写入者并自行调度。每轮集中解决最显眼的问题，连续迭代缺乏实质提升就重新审视方向。样板未过时停止推广，继续无依赖的专项，并如实交付候选完成度。
4. **用同一份候选交接。** 冻结源码提交与包体 SHA-256，把三模式流程、实绘、动态反馈、规则与容量记录关联到同一包。交付账本还记录了 Owner 首次真机试玩后的反馈与相应改动，方便后续对照复验。

## 候选做到哪里

交付账本记录了冻结源码 `6986c8d`、单一隔离 GIL、三种模式的模拟器交互闭环、12 张实绘及 6 个商店动作的动态证据。单人 Arena 使用完整 106 项内容。联机受千星服务端节点预算约束，使用 18 宠、12 食和 5 种召唤物的核心池。这是对原愿望的覆盖范围收缩。模拟器通过同源信号夹具覆盖双客户端交互，服务端节点图执行留给官方环境实测。官方客户端复验、真人联机和正式发布仍按各自的验收条件推进。愿不愿意再玩一局仍是玩家体验目标，账本未提供玩家复玩数据。[冻结交付账本](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/v4-final-delivery-summary.md)

## 深度归因

**最能解释这次成效的组合**是成熟规则底座、可实玩的样板和能让候选退回修改的反馈。提示词把这些条件组织成一次交付。下面的事实可以追溯到提交、专项产出和评审回执。只有一次案例，各因素的独立增益和排序仍是判断。

| 因素 | 已核实的贡献与归因边界 |
| --- | --- |
| 提示词 | 把「精致、可爱、想再玩」落到可操作流程、实际画面、动态片段和同包证据，明确了哪些决策可自主做、哪些边界要保留。从产物能看到要求落地，无法由此判断整份长提示词的每条指令都有效。[原文](archive/sap-round2-master-prompt-v2.md) |
| 模型能力 | 产出覆盖 2D 构图、Lua 与原生适配、协议排查和跨阶段集成，说明这套模型与工具的组合完成了跨域工作。现有记录缺少逐代理模型与运行日志，也没有同基线换模或单代理对照，无法量化具体模型、异构评审或并行的独立收益。[阶段账本](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/v4-progress-log.md) |
| 工程底座 | `c7931ee` 已有目录、商店、战斗引擎、多人领域及回归测试。从基线到最终冻结提交，Turtle 规则目录、正式版配置和冻结设计在 Git 中无差异。T02 实测后提供共享渲染与预算，父容器方案在指定基准中将动态写入减少 98.74%。已有规则和可测的容量让团队把投入集中到平台接通与体验，基准数据只覆盖该测试场景。[Git 演进](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/compare/c7931ee...6986c8d) · [预算账本](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/turtle-v4-budget-ledger.md) |
| 视觉 Skills | 账本记录两个指定 Skill 均未安装，实际使用 `frontend-design`、`design-iterator` 和 `design-implementation-reviewer`。T03 复用仓库已有的原版参考、旧版实绘和原生图元做三方向实渲染，选择暖木绘本并吸收另两案的攻血徽章和贴纸白边。T04 用 7 个样板经三轮精修，比较不同尺寸、背景和原生实绘。可迁移的是探索、选样、实绘和复验的方法，指定工具名称的贡献无从验证。[实际加载记录](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/v4-progress-log.md) · [选优报告](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t07-gate1-design-selection.md) · [样板迭代](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t04-golden-art-loop.md) · [参考取用](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/design/v4-visual-direction.md) |
| 主控调度 | T01 的可玩骨架、T02 的预算与渲染、T03 的目标图在 `b08258a` 汇合。随后 `2420e2e` 接入全量素材和演出，`6e0c0f0` 补接原生动效与联机，`6986c8d` 吸收 Owner 真机反馈再冻结。产出印证了先对齐共享依赖再扩面的顺序，现有记录无法证明七个固定角色或固定轮数有必要，也无法估算并行节省的时间。[阶段账本](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/v4-progress-log.md) · [提交历史](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/compare/c7931ee...6986c8d) |
| 独立评审 | 全量图鉴在相对旧版明显改善后，仍因牛排装备破边、僵尸蟋蟀与活体难区分被退回，定点修改后才放行。补缺复审用服务端引擎的 20 场样例复现了 7 场战报被客户端误拒，促成统一联机目录与解算器。视觉评审退回缺陷，源码复审核对协议，两者各有用途。部分视觉报告列了带版本的文件名，UI 两组样本数量也不同。缺少原始送审包，无法核实评前匿名和随机顺序，分数仅用于当轮判断。[图鉴退回](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t07-full106-art-review.md) · [图鉴复审](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t07-full106-art-reverify.md) · [协议复审](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t07-gap-closure-review.md) · [UI 评审样本](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t07-gate2-native-ui-review.md) |

**暴露过的失败路径。** 早期候选的模拟器三模式通过。后续接入原生商店动效和服务端联机时，独立复审复现了协议错位、结算卡死和切页后陈旧动效。错位之所以漏过当时的模拟器检查，是因为夹具沿用了客户端规则，打包的节点图却走另一套目录和解算器。Owner 首测又发现动物「独眼」同时来自立绘本身和满负载时的槽位截断。下次可在扩大素材前，抽测原生满槽，让夹具和实际编译输入共用权威规则，并尽早让 Owner 在目标环境跑一次最短回执往返。最终回执覆盖离线实绘和同源信号夹具，官方真机、真人联机、玩家复玩仍各需对应证据。[协议与集成复审](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t07-gap-closure-review.md) · [视觉缺陷分析](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/final-polish-visual-audit.md) · [最终回执](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/v4-final-delivery-summary.md)

**还要分清体验证据的层级。** 早期四段动效由真实 Lua 事件驱动，画面由 Pillow 离线绘制。冻结包记录了 6 个商店动作的原生连拍，以及战斗播放和首撞的模拟器证据。归档材料里未找到同包原生战斗连拍。音频 ID 通过白名单检查，Owner 首测仍指出刺耳，调整后的真机听感待验。T06 的 2,049 场自动战斗结合视图核查找到了四项客户端问题和机器人策略盲区，阶段账本记录了相应 UI 修复。自动对局能发现这些问题，玩家是否愿意重玩仍需观察玩家。[动效取证](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t05-audio-and-juice.md) · [同包回执](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/v4-final-delivery-summary.md) · [音频反馈](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/final-polish-audio-bgm-audit.md) · [对局审计](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/t06-gameplay-balance-report.md) · [阶段账本](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/aa1b2b80a982a6a5fc2f695046c7573ae87c5c84/docs/evidence/v4-progress-log.md)

**下轮最值得保留的部分。** 用一段话写清体验、已有底座和不可动的边界，把最可能推翻方案的假设交给小样先验证。涉及动态体验时，用候选原生连拍。做视觉对比时，给独立评审去掉版本名、状态和尺寸一致的成对样本。能从仓库读到的模块清单、固定角色编号、重复交付清单可以缩掉。Skill 品牌、轮数和展开规模按当时条件选。若要判断提示词或模型的真实增益，可以在同一基线上用同一个小样只换一个变量，比较首次通过时间、返工和独立评审发现的缺陷。这样能积累下一次判断所需的证据。

## 下次许愿的起点

> 我希望用户在完成【关键流程】后感到【具体体验】，并愿意【下一步行动】。当前已有【成熟底座】，最大的缺口是【体验落差】。请先用真实运行的代表性样板验证体验和平台预算，评审通过后再推广。常规实现和设计选择由主控决定，涉及【重大变更或硬约束】时找 Owner。用同一份冻结候选给出功能、体验和性能证据，把未完成范围和真实环境待验项写清楚。

当轮任务编号、迭代上限、数值预算和 Canvas 写法见原文。后续任务使用 [Owner 原始 REASONS 七维与分级](../QA.md#reasons-canvas)。项目长期事实以产品文档、设计、源码和验收证据为准。

该轮治理背景见[历史 SPDD 治理规约](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/6c6c953f879892ed952ba2812934354eb2dbbe2e/docs/specs/workflow/spdd-governance.md)。具体产品契约以适用的已批准设计为准。

## v3 研发底座与工具依赖

`c7931ee` 的交付记录显示，纯 Lua 目录与模块注册、商店和战斗事件、权威多人状态以及固定种子回放能分别验证，再通过 GIL 回读和 Beyond Simulator 核对原生装配。该基线已有 106 项矩阵、500 场组合回归、双 Lua 64 种子逐字节比对和原生 Juice 验证。后续共用了这套底座，先做原生样板和容量测量，再扩大视觉与交互覆盖。具体轮数、角色编排及 Skill 品牌只记录为当轮做法。 [v3 交付索引](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/c7931ee/docs/evidence/v3-delivery-summary.md)

历史 OpenHarness cooperative 配置只指向 `check.sh`，此入口当时只跑顶层 Lua 用例的 5.4 版本及少量 Node 检查。Turtle 套件与原生回读由仓库脚本直接执行，GitHub Actions 直接调用现有工具链。这些配置与回执能确认项目测试和构建的实际执行路径。历史记录没有完整的会话工具日志，OpenHarness 在个别会话是否被调用无法逐一核实。 [历史配置](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/c7931ee/.harness/config.json) · [历史 CI](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/c7931ee/.github/workflows/project-checks.yml)
