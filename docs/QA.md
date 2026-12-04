# QA

`sh scripts/check.sh` 是本地回归入口，运行 Backlog、Node 合同测试和 Lua 5.3/5.4 套件。含 Turtle Pack 的分支还运行完整 Turtle 套件和固定种子对拍，默认 64 种子，`--fast` 为 16 种子。Turtle 的原生布局与大厅用例需要将 `MILIASTRA_MCP_CHECKOUT` 指向已准备的固定 MCP。可通过 `sh scripts/check-turtle.sh` 单独运行该分支的 Turtle 回归。依赖 Node.js 22、Lua 5.3/5.4 和 Backlog.md 1.53.0。 [设计清单](design/manifest.json) · [工具链](../platform/TOOLCHAIN.md)

| 验收层 | 证据 |
| --- | --- |
| 规则与源码 | 精确分支 SHA、两版 Lua 运行日志和确定性回放。 |
| 原版设计及交互 | 固定原版、轨迹、项目取舍和独立对照评审。 |
| Simulator | 固定 Beyond Simulator 实际执行回读 Lua、命中、绘制、关键文本、回放与独立画面评审。 |
| 原生 GIL | 工具版本、隔离样本、构建结果和读回的 Lua/布局绑定。 |
| 官方客户端 | PC、手机、多人分别记录设备、客户端版本、输入、画面、日志和结果。 |

旧离线绘图用于调试 GIL 控件树。每个候选包的 `ACCEPTANCE.json` 标注各层证据和待验项。成品验收使用 `node scripts/acceptance-gate.mjs <package> --require-go`。

## REASONS Canvas

REASONS Canvas 的七维及分级以 Owner 原始模板为唯一权威，按以下顺序使用。

- R — Requirements：需求边界与验收标准。
- E — Entities：核心领域实体与状态归属。
- A — Approach：技术选型与设计策略。
- S — Structure：目录结构与依赖方向。
- O — Operations：可执行的实现步骤。
- N — Norms：跨模块通用规范。
- S — Safeguards：不可逾越的架构红线。

- **Lite**：七维各一句话。
- **Standard**：使用完整七维。
- **Full**：使用完整规约及详细评审。

任务 Canvas 记录本次实施与验收。Lite 默认不另建仓库规约。Living Spec 维护长期有效的已批准设计意图、契约和验收条件，普通 Living Spec 按内容组织即可。历史原始提示词保留当轮授权及原有写法。知识沉淀、独立评审及主控调度沿用 SPDD 工作流。

## PR 集成

沿用主仓 `develop` 隔离短分支与同仓 PR 集成流程（以线上 `Core branch protection` Ruleset 为准：保留 PR 集成、防强推与防删除，`develop` 无强制 CI 状态检查）：

1. 从最新 `origin/develop` 切标准命名短分支（`feat/*`、`fix/*`、`docs/*`、`chore/*`、`refactor/*`、`exp/*`），在隔离环境按影响范围运行必要验证（文档/配置跑 `git diff --check`、`SAP_PR_BODY="<PR正文>" node scripts/check-design.mjs pr <BASE>` 或 `node scripts/check-design.mjs implementation <BASE>`、`sh scripts/check-frozen-design.sh`；规则与原生改动跑 `sh scripts/check-turtle.sh --fast` 或 `sh scripts/check.sh`，高风险/交付改动补跑隔离 GIL 回读与 Beyond Simulator 复验）。
2. PR 正文附 `Work-Item: TASK-…` 与 `Design-Version: v…`，记录精确 `HEAD`、`BASE`、候选树、执行命令、结果与未验项，并由独立只读会话审查实际组合及证据。
3. **日常 `develop` PR 无需等待 GitHub Actions 状态或 Full CI**（`PR metadata` 与 `Project checks` 仅对 `main` / `release/*` 的 PR 自动触发，`Project checks` 保留手动 `workflow_dispatch` 诊断入口）。核对身份与独立评审后使用 `gh pr merge <PR> --squash --match-head-commit <HEAD> --delete-branch` 正常合并，合后核对实际源码树并清理干净短分支。缺必要验证记 BLOCKED，不适用记 N/A。

## 持续交付验收

> **范围说明**：原公共 8 人在线匹配（`AP_EightRoom` / `AP_EightBot` / `AP_EightFight`）已停用并在所有构建中裁剪。`Game delivery` 现与 [`platform/product-release.json`](../platform/product-release.json) 的单一编译期开关 `friendDuel` 保持完全一致（默认 `friendDuel: false` -> `--solo` 1–1 人候选，仅 `arena` + `solo_room`；需验证可选好友 1v1 时切换 `friendDuel: true` 或通过 `workflow_dispatch` 传入 `friend_duel=true` 构建 `--with-friend` 1–2 人候选），避免默认交付与正式候选分叉。

`Game delivery` 在 `develop` 合入实际代码或资产变更后按 `platform/product-release.json` 自动构建一次隔离 GIL（纯文档与治理配置变更通过 `paths-ignore` 跳过冗余构建），使用同一份文件做原生回读与下载校验。工作流以 `super-auto-pets-v<版本>-<buildId>.gil` 上传原始 GIL，并用同次工件 ID 回下载。Summary 提供下载链接、Git SHA、GIL SHA-256、`buildId` 和登录要求。同次运行的 `game-evidence-<buildId>` 工件保留 `BUILD.json`、`ACCEPTANCE.json`、`SHA256SUMS`、下载回执 `DOWNLOAD.json`、各层验证记录和夹具许可。工程全量校验时，将同次下载的 GIL 复制为工程证据目录根部的 `super-auto-pets.gil`，再运行 `sha256sum --strict -c SHA256SUMS`。[固定下载入口](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/workflows/game-delivery.yml?query=branch%3Adevelop)

在隔离环境可分别构建并回读校验两档配置（共享同一关卡 GUID）：
- 单人正式候选（`friendDuel: false`，`1..1` 人，`arena` + `solo_room`）：`MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs <MCP> <隔离工作目录> lua5.3 <新候选目录> --solo`（兼容别名 `--formal`）。
- 含好友 1v1 候选（`friendDuel: true`，`1..2` 人，`arena` + `solo_room` + `friend_duel`）：`MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs <MCP> <隔离工作目录> lua5.3 <新候选目录> --with-friend`（兼容别名 `--delivery`）。

发布 PR 的 [`Project checks`](../.github/workflows/project-checks.yml) 在 Full 档仍构建并校验候选，回下载步骤只匹配目标为 `develop` 的同仓 PR，因此发布 PR 和手动 `workflow_dispatch` 均会跳过该步骤。GitHub 上传与回下载由 `develop` 上符合触发条件的 `Game delivery` 运行验证。已有同次工件时，可按上述方法校验 SHA-256，或用 `node scripts/verify-delivery.mjs <MCP> <下载的GIL> <同次BUILD.json> <工件ID> <工件SHA-256>` 复验下载的包。

项目最早采用 ZIP 托管交付。合入提交 `a23f1bef22a5595528ce7333c852892e77547cc9` 的工件回下载后校验了 GitHub 归档散列、五项根目录文件、包内四项校验和与 `BUILD.json` 的 Git SHA。[首次成功运行](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/45324002378)

有 Actions 写权限的维护者可从已有运行手动重跑，按原始提交构建并以新工件替换同名旧工件。当前默认分支为 `main`，网页新建 `workflow_dispatch` 运行需要在默认分支注册工作流。[历史 ZIP 重跑记录](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/45324002378/attempts/2) · [GitHub 触发说明](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#workflow_dispatch)

## 单人八席性能与好友 1v1 复验

- 本地 1 人 + 7 AI 八席吃鸡（`solo_room`）由 `tests/turtle/test_solo_room_perf.lua` 在 Lua 5.3 / 5.4 双版本连跑 10 局完整对局，核对真实 8 队经济、配对、淘汰、最终 1–8 名次、完整 106 项 Turtle 目录、每轮 AI 耗时与 Lua 峰值内存零泄漏。
- 单人隔离与防抢占由 `tests/turtle/test_solo_isolation.lua` 核对：`arena` / `solo_room` 启动先于任何联机桥，且在运行期注入 `present == 2`、好友请求、`STARTING`/`ENDING`、鉴权失败、超时与迟到联机包均不得切换或阻塞单人会话。
- 历史 M1–M4 八席在线节点图记录归档在 [八席负载记录](design/ROOM-LOAD.md) · [双人复验](../platform/M2-host.md) · [八席复验](../platform/M3-host.md)（公共 8 人在线匹配已停用，仅作历史参照）。

千星原生证据在各包内记录图的挂载、节点数量、信号来源与接收者、读取的控件和模拟轨迹。实机分别记录客户端版本、设备、GIL SHA-256、账号权限、日志和实测耗时。[双人验收](../platform/M2.md) · [六阶 PC 与手机验收](../platform/M4.md)

## 项目负责人验收顺序

用同次下载的 GIL 完成官方验证并核对实际运行的 `buildId`（以及 `players: 1..1` 或 `1..2`）。 [验收步骤](../platform/GAME.md#官方客户端验收)

`MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs <MCP> <隔离工作目录> lua5.3 <新候选目录> --solo`（或 `--with-friend`）从干净提交构建完整隔离候选。构建在两版 Lua 核对内容 ID 与完整 106 项 Turtle 图鉴，回读挂载图、信号、UI、玩家数、关卡 GUID、嵌入脚本和两端启动构建标识。`tests/native/verify-game.mjs` 保留早期历史技术构建入口。 [产品范围](../docs/PRODUCT.md) · [内部技术构建](../platform/INTERNAL-GAME.md)

## 单局成品复核

独立实跑与美术复核使用同一成品候选。覆盖首轮操作能否发现、胜负和平局、低金币恢复、成长反馈、玩家策略差异与设备候选包。两项均通过且只剩官方导入、输入和画面核验时，在 PR 记录结论、完整 SHA 与证据。设备验收仍按 [PC 和手机步骤](../platform/M1.md#官方客户端待验) 记录。

用 `lua5.4 scripts/audit-balance.lua` 在种子 1 至 64 检查五种玩家策略、训练回放和编队多样性。候选胜线可用 `lua5.4 scripts/audit-balance.lua carry 1 | lua5.4 scripts/play.lua 1` 复现。用 `lua5.4 scripts/audit-balance.lua trace 1 4 swarm` 导出固定的四轮养成轨迹。轨迹从两支空队重算商店、训练战斗和各轮状态。用 Lua 5.3 执行相同命令可核对跨版本输出。

用 `lua5.4 scripts/audit-balance.lua versus-random 128` 复验三种 AI 策略。双方以相同商店种子从空队经营至第 12 轮，交换战斗双方位置各跑一次。随机购物会优先补充阵容，按合法选项购买、合成、喂食和刷新。输出平局计半分的得分率、第 12 轮阵容组合数和最常见组合的占比。

## 原生画面复验

[目录图鉴](media/m1-animal-art.webp) 从同一份 Lua 图元数据绘制。动物、召唤物与食物图标均由项目原创几何构成。千星使用原生实色色块和圆点，图鉴分别以 66 和 44 像素检查造型。

运行 [M1 验证](../platform/M1.md) 生成 `frames.json`。可用 Python 3、Pillow 和已安装的中文字体将游戏从 GIL 读回后的模拟帧输出为 PNG。

```sh
python3 scripts/render-native-previews.py /path/to/frames.json /tmp/auto-pets-mobile
python3 scripts/render-native-previews.py /path/to/frames.json /tmp/auto-pets-pc --desktop
```

### 画面对照与独立评审

以 [Steam 官方参照](REFERENCE_MATRIX.md#steam-官方参照) 和当前提交的运行结果核对商店、阵容、交战与结算。后续变更在对应任务或 PR 记录具体官方来源、核实的行为、项目取舍和复验命令。历史稿保留 Git 提交，并在原入口标明停用。

独立美术复核对照 Steam 截图能支持的视觉要点，确认动物是画面焦点、轮廓可辨且朝向一致、技能提示靠近选中对象、双方前排相向，以及攻血和受击反馈容易扫读。直接检查 PC、手机和缩小后的手机帧。用 GIL 回放实际检查出击与受击时序，并记录参考证据和任何访问缺口。

| 场景 | 通过条件 |
| --- | --- |
| 动物图鉴 | 商店和己方都使用右向姿态。同种资产在头像尺寸仍有清楚的头、眼和重心。按当前运行目录逐一核对 9 种动物、3 种召唤物与 6 种食物的小尺寸轮廓。Turtle 的研究节点和原版金样见 [覆盖表](design/TURTLE-COVERAGE-v1.md)。 |
| 本地电脑对手 | 同种子、同一轮的阵容不随玩家刷新或购买变化。准备和战斗能识别电脑对手。 |
| 商店 | 先看到己方五格和动物，再看到下方货架。动物头像约 64 像素或更大，攻、命、等级、价格和冻结状态易读，选中动物可看到技能。金币、胜场、生命、轮次固定在顶部。拖放购买、喂食、合并或调位，拖到阵容外取消。点击操作也能完成。 |
| 战斗 | 双方分区，前排靠近交战中心，左右动物朝向对手。受击、格挡、退场和召唤由战斗状态驱动，实际扣血同时体现在数字和血条上。自动、暂停、逐条和跳过控件保持可用。 |
| 结算 | 胜利与落败各有清楚的结算，大字可读。核对菜单继续、取消与确认放弃。终局保留同种种子和新种子入口。 |
| 画布 | 在 1600×900 和 1280×720 的回读模拟帧分别检查文字、图标和命中区域，无跨区遮挡或出界。 |

独立评审者用同一候选的图鉴、商店、有效伤害、胜利和落败画面逐项给出结论，并附对应帧、提交 SHA 与完整单局日志。官方设备的输入和实际渲染另行验收。

以下样例图为历史 PR #7 的 `4149416`。当前提交用候选中的 `frames.json` 及对应生成画面验收。[移动画布商店、召唤、战斗和结算](media/m1-visual-proof.webp) · [PC 画布五对五](media/m1-desktop-battle.webp)
