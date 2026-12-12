# QA

`sh scripts/check.sh` 是本地回归入口，运行 Backlog、Node 合同测试和 Lua 5.3/5.4 套件。含 Turtle Pack 的分支还运行完整 Turtle 套件和固定种子对拍，默认 64 种子，`--fast` 为 16 种子。Turtle 的原生布局与大厅用例需要将 `MILIASTRA_MCP_CHECKOUT` 指向已准备的固定 MCP。可通过 `sh scripts/check-turtle.sh` 单独运行该分支的 Turtle 回归。依赖 Node.js 22、Lua 5.3/5.4 和 Backlog.md 1.53.0。 [设计清单](design/manifest.json) · [工具链](../platform/TOOLCHAIN.md)

| 验收层 | 证据 |
| --- | --- |
| 规则与源码 | 精确分支 SHA、两版 Lua 运行日志和确定性回放。 |
| 严格 Host | 同源单根布局树、Lua 5.3/5.4 各自的 `arena`、`solo_room` 玩家流程、FI-01 至 FI-12 恢复或降级观察，以及空闲投影和监听生命周期。 |
| Simulator | 固定 Beyond Simulator 实际执行同包回读 Lua。单人包从唯一原生根加载，在两模式各画幅记录实际控件路径、命中和绘制 ID、可见文本、流程检查点及抓图，辅助挂载次数为零。 |
| 原生 GIL | 工具版本、隔离样本、真实容器与根 ID、控件上限、回读 Lua 的实际交互观察、布局与脚本绑定。 |
| 官方客户端 | PC、手机按同包记录设备、客户端版本、输入、画面、日志和结果。仅在正式配置启用好友 1v1 时记录对应多人对局。 |

旧离线绘图用于调试 GIL 控件树。每个候选包的 `ACCEPTANCE.json` 标注各层证据和待验项。成品验收使用 `node scripts/acceptance-gate.mjs <package> --require-go`。

## 工作流与任务入口（Lightweight Harness Engineering）

原 SPDD 分级（Lite / Standard / Full）、REASONS Canvas 强制模板、主控禁止读写代码、强制委派及阶段性汇报流程已正式退役。历史文档（`docs/design/REASONS-v*.md`、`docs/specs/platform/requests/`、`backlog/archive/` 与既有任务中的历史 Canvas 记录）保留为只读归档，退出活跃工作流。

- **意图入口**：后续任务统一接受「目标、边界、验收」三项意图或自然语言口述，直接进入调查、设计、读写实现与机械验收；无须补填七维模板或请求 Owner 选施工模式。
- **自主与风控**：Agent 自主执行并在通过验收后立即停手（Pass-Once-Stop）；同一根因或命令连续失败 2–3 次即熔断报告阻塞。低风险文档/小修过门禁即可；中高风险改动（规则、原生 UI/GIL、构建与门禁脚本、授权修改受保护路径）由独立只读会话审查实际候选 diff 与证据，评审修复循环限定 2–3 轮。
- **Harness 防篡改与容量门禁**：`scripts/check-harness.mjs` 随 `sh scripts/check.sh` 自动执行 `AGENTS.md` 容量校验（目标 80–100 行，超过 120 行警告，超过 200 行阻断）与受保护路径防篡改检查（开工自动锁定 `merge-base`，禁止施工 Agent 覆盖或重置，覆盖累计提交、暂存区、工作区及未跟踪文件）。主干同步或变基后，须通过 `git show origin/develop:scripts/verify-integration.sh | sh` 从可信基线提取脚本复验最终候选。`.githooks/pre-commit`（`git config core.hooksPath .githooks`）仅作本地辅助防线。
- **项目管理闭环**：沿用 `docs/PRODUCT.md`、`backlog/tasks/`（Backlog CLI 1.53.0）、`CHANGELOG.md` 与 GitHub Releases，依据真实合并与验收证据自主更新状态与已验证勾选，不新增重复台账，不擅改 Owner 既定优先级与版本范围。长期架构与产品契约按需沉淀至 [现有设计](design/README.md)、[规格活文档](specs/) 或 [架构文档](ARCHITECTURE.md)。

## PR 集成

沿用主仓 `develop` 隔离短分支与同仓 PR 集成流程（以线上 `Core branch protection` Ruleset 为准：保留 PR 集成、防强推与防删除，`develop` 无强制 CI 状态检查）：

1. 从最新 `origin/develop` 切标准命名短分支（`feat/*`、`fix/*`、`docs/*`、`chore/*`、`refactor/*`、`exp/*`），在隔离环境按三时机执行本地门禁：施工期跑 `node scripts/check-harness.mjs check` 与 `sh scripts/check-turtle.sh --fast`（或定向单测）；关键检查点与合入 `develop` 前跑 `git diff --check <BASE> HEAD`、`git show origin/develop:scripts/verify-integration.sh | sh`、`SAP_PR_BODY="<PR正文>" node scripts/check-design.mjs pr <BASE>`、`sh scripts/check.sh`（按需补跑 `node scripts/check-quality.mjs pr <BASE>`），UI/原生改动补跑隔离 GIL 回读与 Beyond Simulator 复验。
2. PR 正文附 `Work-Item: TASK-…` 与 `Design-Version: v…`，记录精确 `HEAD`、`BASE`、候选树、真实执行命令、退出码、统计结果与未验项；所有验收证据必须与最终候选提交 SHA 一致。中高风险改动由独立只读会话审查实际候选 diff 与证据。
3. **日常 `develop` PR 无需等待 GitHub Actions 状态或 Full CI**（`PR metadata` 与 `Project checks` 仅对 `main` / `release/*` 的 PR 自动触发，`Project checks` 保留手动 `workflow_dispatch` 诊断入口）。核对身份与复审后使用 `gh pr merge <PR> --squash --match-head-commit <HEAD> --delete-branch` 正常合并，合后核对实际源码树并清理干净短分支。缺必要验证记 BLOCKED，不适用记 N/A。
4. 合后通过 Backlog CLI 回填原工作项的 PR、实际合入 SHA、验收证据与待验项。仅勾选有对应证据的验收项，全部适用验收完成后标记 Done。

高风险原生交互变更遵守以下验证规则。

- 测试 Host 按 GIL 或同源布局创建控件。缺失查询返回空值。单人正常流程使用唯一原生根，无法通过辅助挂载、跨根 API 或旧路径回退补齐功能。失效实例和 ID 复用继续按可重复实测的生命周期约束验证。
- 核心 UI 变更须证明目标页面及父链有效、关键控件可命中、每次有效点击产生唯一预期结果，玩家随即可以继续操作。
- 严重逃逸缺陷保留永久预防回归。记录旧代码首个失败的功能断言、修复代码正常流程与注入故障的恢复结果。
- 高风险运行时变更合入前，独立审查者在临时 worktree 故意破坏关键保护并看到对应断言复红。交付门禁也用候选指纹正确、语义失败或漏项的证据单独验证拒绝。

## 持续交付验收

> **范围说明**：原公共 8 人在线匹配（`AP_EightRoom` / `AP_EightBot` / `AP_EightFight`）已停用并在所有构建中裁剪。`Game delivery` 现与 [`platform/product-release.json`](../platform/product-release.json) 的单一编译期开关 `friendDuel` 保持完全一致（默认 `friendDuel: false` -> `--solo` 1–1 人候选，仅 `arena` + `solo_room`；需验证可选好友 1v1 时切换 `friendDuel: true` 或通过 `workflow_dispatch` 传入 `friend_duel=true` 构建 `--with-friend` 1–2 人候选），手动覆盖与正式配置不一致时，Summary 标记诊断包，正式门禁拒绝封板。

`Game delivery` 在推送到 `develop` 且涉及 [工作流 `paths-ignore`](../.github/workflows/game-delivery.yml) 之外的路径时，按 `platform/product-release.json` 自动构建一次隔离 GIL，使用同一份文件做原生回读与下载校验。`CHANGELOG.md`、Backlog 与交付说明的纯文档变更跳过自动出包。有效的 Proposed 或 Active 实建设计均可出包，清单绑定和设计指纹随包记录。工作流以 `super-auto-pets-v<版本>-<buildId>.gil` 上传原始 GIL，并用同次工件 ID 回下载。Summary 提供下载链接、Git SHA、GIL SHA-256、`buildId` 和登录要求。同次运行的 `game-evidence-<buildId>` 工件保留 `BUILD.json`、`ACCEPTANCE.json`、`SHA256SUMS`、下载回执 `DOWNLOAD.json`、各层验证记录和夹具许可。工程全量校验时，将同次下载的 GIL 复制为工程证据目录根部的 `super-auto-pets.gil`，再运行 `sha256sum --strict -c SHA256SUMS`。[固定下载入口](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/workflows/game-delivery.yml?query=branch%3Adevelop)

交付回执需包含该源码完整 64 种子双 Lua 对拍、两版严格 Host 的两模式流程与全部 FI 观察、同包原生回读和 Beyond 双画幅命中与投影。单人 GIL 的原生回读证明唯一控件组、控件总数符合官方单组上限 1,000，并且不含 Stage2 探针。图鉴从商店切回、食品瞄准与实时榜切换、从大厅重开的实跑记录随包核验。独立复核在临时 worktree 分别破坏必要控件、输入绑定和共享页面复位，失败必须能定位到实际功能断言。

`record-acceptance.mjs` 核验原始结果后收录，`acceptance-gate.mjs --delivery` 在传输前重新校验包内同一证据。工程验证完成后，使用同包官方试玩。`--require-go` 读取 PC 和手机的原始 `AUTO_PETS_BUILD` 行以及 `device-review` 的逐项观察。Agent 记录 `candidate`（源码 SHA、buildId、GIL SHA-256）、`runId` 与 `observations`，各项记录可见、真实命中、后续可操作和对应包内 `official-capture`。[当前脚本门禁](../scripts/acceptance-gate.mjs#L59-L62)要求 PC 和手机各记录同样七项：图鉴开关、设置开关、竞技场首战选词确认、竞技场战斗结算、1+7 首战选词确认、1+7 最终榜、回大厅重开。Owner 收到最小操作清单并回传原始日志和短片即可。

Stage2 历史故障在已交付双组 GIL 存在时仍于官方客户端出现，记录显示第二组不可用，官服底层原因仍未证实。单人正式路线撤销跨组依赖。隔离探针的身份与原始官服日志独立归档，正式候选使用自己的同包 PC、手机验收及 Owner 裁决。

在隔离环境可分别构建并回读校验两档配置（共享同一关卡 GUID）：
- 单人正式候选（`friendDuel: false`，`1..1` 人，`arena` + `solo_room`）：`MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs <MCP> <隔离工作目录> lua5.3 <新候选目录> --solo`（兼容别名 `--formal`）。
- 含好友 1v1 候选（`friendDuel: true`，`1..2` 人，`arena` + `solo_room` + `friend_duel`）：`MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs <MCP> <隔离工作目录> lua5.3 <新候选目录> --with-friend`（兼容别名 `--delivery`）。

发布 PR 的 [`Project checks`](../.github/workflows/project-checks.yml) 在 Full 档仍构建并校验候选，回下载步骤只匹配目标为 `develop` 的同仓 PR，因此发布 PR 和手动 `workflow_dispatch` 均会跳过该步骤。GitHub 上传与回下载由 `develop` 上符合触发条件的 `Game delivery` 运行验证。已有同次工件时，可按上述方法校验 SHA-256，或用 `node scripts/verify-delivery.mjs <MCP> <下载的GIL> <同次BUILD.json> <工件ID> <工件SHA-256>` 复验下载的包。

项目最早采用 ZIP 托管交付。合入提交 `a23f1bef22a5595528ce7333c852892e77547cc9` 的工件回下载后校验了 GitHub 归档散列、五项根目录文件、包内四项校验和与 `BUILD.json` 的 Git SHA。[首次成功运行](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/45324002378)

有 Actions 写权限的维护者可从已有运行手动重跑，按原始提交构建并以新工件替换同名旧工件。当前默认分支为 `main`，网页新建 `workflow_dispatch` 运行需要在默认分支注册工作流。[历史 ZIP 重跑记录](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/45324002378/attempts/2) · [GitHub 触发说明](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#workflow_dispatch)

## 双轨版本与玩家更新日志

### 版本与发布记录

[`platform/product-release.json`](../platform/product-release.json) 的 `gameVersion` 是当前工程三位 SemVer，并与正式产品配置绑定。兼容修复升 PATCH，兼容功能升 MINOR，不兼容变更升 MAJOR，同一批次取最高级别。MAJOR 递增时后两位归零，MINOR 递增时 PATCH 归零；0.x 保留项目测试期约定。技术版本、设计 revision 和候选交付各保留原身份。

千星产品两位号独立提案。0.x 可用于测试或抢先体验，首次正式发布优先提案 1.0，新章节、新职业、新核心玩法可提案大版本，内容、体验、平衡及热修可提案常规更新。以目标作品当次可选操作和成功公开后实际显示编号为准，原样保留零和平台标点。

[GitHub Releases](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/releases) 是正式映射的唯一事实源，每个工程版本一条主 Release。记录工程版本、实际 Git Tag、完整构建 SHA、GIL SHA-256、buildId、已有工件 ID、目标作品 ID、实际平台版本、上线日期、成功凭证和同包 GIL 附件。按目标作品最近一次有凭证的公开事件判断线上版本。配置版本、最新 Tag、构建或 Release 时间只提供各自的工程身份。

同一工程版本的已核实上传、审核和公开事件按状态追加到原 Release，记录目标作品与候选身份，已确认的发布事件保留原值。Alpha 凭证仅用于对应作品。历史快筛只核对现有 Tag、Release、版本文档、PR 与验收回执，明确区分测试候选、废弃候选、重试和公开，缺证项留在治理 PR 待确认。正式新发布须完整取证。

### 准备封版

1. 选定成功的 `Game delivery` 运行，下载同次 GIL 和工程证据。按[持续交付验收](#持续交付验收)校验并保留原始 `BUILD.json`、`DOWNLOAD.json` 和校验和。以该包的工程版本、源码 SHA、`buildId` 和 GIL SHA-256 为发布身份。
2. Owner 用同一包完成[官方客户端验收](../platform/GAME.md#官方客户端验收)，在包外侧记录中确认形如 `{"owner":"姓名","approved":true,"candidate":{"sourceRevision":"完整源码 SHA","buildId":"实际 buildId","sha256":"GIL SHA-256"}}` 的 `OWNER.json`，并补齐 `ACCEPTANCE.json` 的设备记录及其证据。单人包的多人项为 `N/A`，正式配置开启好友 1v1 时须通过对应多人项。设计状态和历史原版对照留作追溯。
3. 因设备记录会补写 `ACCEPTANCE.json`，将原始工程证据另存，并只在包副本更新其对应校验行（例如 `sed -i '/  ACCEPTANCE.json$/d' SHA256SUMS && sha256sum ACCEPTANCE.json >> SHA256SUMS`）。保留原始 `BUILD.json`、GIL 和下载回执字节，SHA-256 与 Actions 记录一致。发布文案和平台版本字段按实际公开证据填写，公开发布由 Owner 授权。
4. 在精确构建提交的干净 worktree 执行 `bash scripts/freeze-game.sh <包的绝对路径>`，由获 Owner 授权的 GitHub 身份创建或复用草稿。脚本校验正式范围、各必验层和 Owner 指纹，把原始 GIL 与 `BUILD.json` 上传到针对该提交的工程版本草稿，并回下载逐字节比较。若已有标签或附件与候选不一致，停止并报告。补审批、打标签或写发布文案时复用原包；改动游戏代码、资产或配置后，新内容须使用自己的构建与验收。

### 正式上线后归档

1. 校验成功凭证中的目标作品、公开状态、实际显示版本号和上线日期，回对正式候选。仅上传成功、送审或审核通过时维持平台映射待确认。公开事件只追加一次，重复执行复用已核实记录；发生身份冲突时停止覆盖。
2. 回填对应 Release，下载已验收且实际交付的同一份 GIL，按 `BUILD.json` 和 `SHA256SUMS` 核验字节后添加为 Release 附件。附件已在时先读回比较 SHA-256，相同则复用，不同则停止并报告。上传后回下载核对附件 SHA-256、Tag 和构建身份。工件 ID 和 Actions 证据保留为来源，正式包以 Release 附件长期留存。产物缺失时保持工程归档待完成，禁止重建替代包。
3. 按 Owner 授权发布 GitHub Release 或交付最终确认入口，沿用现有生产分支和必要的 `develop` 回流。回执记录 Release、目标作品、实际版本、上线日期、源码 SHA、附件摘要及剩余门禁。工程归档阻塞时仍保留已证明的公开状态。元数据回填写原 Release，CHANGELOG 随封版一次落盘，正常发布回流 PR 继续执行。

正式 Tag 创建前可用 buildId 和 SHA 区分迭代。正式 Tag 建立绑定后保留 Tag、正式产物和验收证据。重送审和重复上传原包先核对 SHA-256，可复用原工程版本。修改正式候选源码、换包或上线后热修必须分配合法新工程版本，重新冻结并补齐受影响验收。测试候选沿用现有工件留存策略。

### 玩家日志格式

仓库新条目标题采用 `## vX.Y.Z`，正文按以下模板维护。封版时一次落盘，保留历史标题、日期和原文。事后有证据补录时注明补录，平台映射和上线日期见 Release。开发期可选在顶部 `## Unreleased` 记录待发布内容，各 PR 无需填写日志。

按【新增】、【调整与优化】、【问题修复】排序，略去空组，通常控制在 8～12 条以内。只写玩家可感知且已核实的结果，跳过工程重构、文档、测试、CI 和未启用内容。性能表述以实测为准。封版回执直接给出以下纯文本正文，顶部省略平台自己的版本标题。临时致谢或活动寄语由 Owner 填写平台时按需手添。

```text
【新增】
- 新增……

【调整与优化】
- 优化……

【问题修复】
- 修复……

（内部版本：vX.Y.Z）
```

### Owner 口令

**准备封版**

> 准备封版。本次为千星常规更新，按现有双轨版本规范和发布 SOP 执行，自动整理本次实际交付内容、提出版本号、更新 CHANGELOG、完成必要候选验证，并给我可直接复制到千星后台的玩家更新日志。沿用已有发布门禁，准备对应 GitHub Release 草稿，等待我的正式发布确认。

常规更新可替换为正式首发、大版本更新或独立热修。

**上线归档**

> 已正式上线：工程版本 vX.Y.Z，千星实际版本 M.N，上线日期 YYYY-MM-DD。发布凭证见附件。请核对对应作品及正式候选身份，按现有 SOP 完成 GitHub Release 映射回填、同包 GIL 归档、SHA-256 校验及发布结项。不重复修改 CHANGELOG。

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

[目录图鉴](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/m1-animal-art.webp) 从同一份 Lua 图元数据绘制。动物、召唤物与食物图标均由项目原创几何构成。千星使用原生实色色块和圆点，图鉴分别以 66 和 44 像素检查造型。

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

以下样例图为历史 PR #7 的 `4149416`。当前提交用候选中的 `frames.json` 及对应生成画面验收。[移动画布商店、召唤、战斗和结算](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/m1-visual-proof.webp) · [PC 画布五对五](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/m1-desktop-battle.webp)
