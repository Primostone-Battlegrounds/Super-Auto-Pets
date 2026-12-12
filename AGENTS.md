# 项目协作索引（Lightweight Harness Engineering）

《小动物自走棋》是原神千星奇域 UGC。日常从最新 `origin/develop` 切隔离短分支，通过同仓 PR 集成；`main` 与 `release/*` 仅承接发布。保持 Local-First，日常 `develop` PR 不等待云端 CI。

- 分支命名：`feat/*`、`fix/*`、`docs/*`、`chore/*`、`refactor/*`、`exp/*`
- 目标分支：日常合入 `develop`；正式发布才经 `release/*` 或 `main`
- Owner 交付：对话直接给精简结论、机械验收证据与待确认项；查阅型资产按 [资产索引](ASSET_INDEX.md) 归档至 Google Drive，过程截图写入忽略目录 `build/evidence/`

## 研发工作流与自主原则

- **任务入口**：统一接受「目标、边界、验收」三项意图或自然语言口述，直接进入调查与施工。
- **SPDD / REASONS 退役**：原 SPDD 分级（Lite/Standard/Full）、REASONS Canvas 强制模板、主控禁止读写代码与阶段审批均已退役；历史文档（`docs/design/REASONS-v*.md`、`backlog/archive/` 等）保留只读归档。
- **自主执行**：Agent 自主调查、设计、直接读写代码、按需并行并完成机械验收；不要求 Owner 选模式、手敲 Git 命令或逐阶段审批，仅在实质性产品取舍或不可替代人工操作（真机验收、正式发布授权）时询问。
- **按风险独立评审**：
  - 低风险（纯文档、局部小修）：通过本地门禁即可集成。
  - 中高风险（玩法规则、原生 UI/GIL、构建与门禁脚本、授权变更受保护路径）：须由独立只读会话审查实际候选 diff 与验收证据。
- **有界循环与失败熔断**：
  - 评审修复最多 2–3 轮，只修真实缺陷，通过即停（Pass-Once-Stop）。
  - 同一命令或根因连续失败 2–3 次即熔断，停止盲目重试，输出根因诊断与最小阻塞项。
- **零信任机械验收**：
  - 通过声明必须附真实执行命令、`exit 0`、关键统计与最终候选 commit SHA。
  - 缺必要验证记 `BLOCKED`，不适用记 `N/A`；严禁以模拟器/MockHost 冒充官方真机验收。
- **自主维护项目闭环**：
  - 复用既有 [产品路线图](docs/PRODUCT.md)、[Backlog 任务](backlog/tasks/)（CLI 1.53.0）、[更新日志](CHANGELOG.md) 与 GitHub Releases。
  - 按真实合并与验收证据更新状态和已验证勾选；不新增重复台账，不擅改 Owner 既定优先级与版本范围。

## 本地门禁三时机（证据必须绑定最终候选 SHA）

| 时机 | 适用场景 | 复用的本地命令 |
| --- | --- | --- |
| **1. 施工定向快测** | 日常迭代、局部规则或布局修复 | `node scripts/check-harness.mjs check` + `sh scripts/check-turtle.sh --fast` 或定向单测（如 `node --test tests/harness-gate.test.mjs`、`lua5.3 -E tests/turtle/test_compendium.lua`） |
| **2. 检查点与合入 `develop` 前完整门禁** | 长程里程碑检查点、所有 PR 合入 `develop` 前 | `git diff --check <BASE> HEAD` + `git show origin/develop:scripts/verify-integration.sh \| sh` + `SAP_PR_BODY="…" node scripts/check-design.mjs pr <BASE>` + `sh scripts/check.sh`；按需跑 `node scripts/check-quality.mjs pr <BASE>`；原生/UI 改动补跑隔离 GIL 回读与 Beyond Simulator |
| **3. 正式发布候选产品验收** | 封版发版、切 `release/*` / `main` | 隔离 GIL 构建（`verify-turtle-native.mjs … --solo`）+ `check-quality.mjs native` + `verify-turtle-v4-sim.mjs` + `record-acceptance.mjs` + 官方 PC/手机实机与 `OWNER.json` + `acceptance-gate.mjs --require-go` + `freeze-game.sh` |

### Harness 容量与受保护路径防篡改

- **容量红线**：`AGENTS.md` 常态目标 80–100 行，详细知识按需加载，严禁把长规则转存进另一个“每次必读”文档。`scripts/check-harness.mjs` 自动执行容量检查：`>120` 行警告、`>200` 行阻断。
- **自动锁基线**：开工首次运行自动获取并锁定 `merge-base(origin/develop, HEAD)`，禁止施工 Agent 传参覆盖或重置。
- **可信基线集成复验**：主干同步或变基后，仅由可信集成入口 `git show origin/develop:scripts/verify-integration.sh | sh` 从可信基线读取脚本对最终候选复验，不依赖施工侧改动后的脚本。
- **四面全覆盖阻断**：同时检查累计提交、暂存区、工作区与未跟踪文件；未经授权改动门禁脚本、核心不变量测试、冻结设计或基线夹具时自动阻断并输出具体路径。
- **客户端 Hook（辅助）**：按环境支持执行 `git config core.hooksPath .githooks` 启用 `.githooks/pre-commit`，仅作辅助防线。

## 已有硬工程护栏（完整继承，严禁削弱）

- **架构边界与质量棘轮**：
  - `scripts/check-turtle.sh` 守卫纯 Lua 领域零平台依赖与 16/64 种子双版本 Lua 确定性对拍。
  - `scripts/check-quality.mjs` + `scripts/quality/rules.json` 守卫模块 `<=1000` 行、新函数圈复杂度 `<=15`、分层依赖方向、零新增环、零 LFS、PR 生产切片 `<=400行/<=10文件` 与 `docs/architecture-baseline.json` 不可变。
  - 质量依赖按需 `npm ci --prefix scripts/quality --no-audit --no-fund`，单测 `node --test tests/quality/*.test.mjs`。
- **SSOT 与冻结契约**：
  - 产品范围与版本：`platform/product-release.json`（`scripts/product-release.mjs`、`tests/product-release.test.mjs`）。
  - 设计版本与 PR 绑定：`docs/design/manifest.json`（`scripts/check-design.mjs`）、冻结 `v2.0.0` 树（`scripts/check-frozen-design.sh`）。
  - 工具链版本锁：`platform/toolchain-lock.json`（固定 Miliastra MCP 与 Beyond Simulator）。
- **原生安全与 UI/GIL 预算**：
  - 始终保持 `MILIASTRA_ALLOW_LIVE_WRITE=0`，只写隔离副本，严禁触碰正式存档根。
  - 单根控件 `<=996`（官服单组上限 1,000）、单容器直属子节点 `<=48`、单 Lua `<=320KB`、总 Lua `<=800KB`、GIL `<=4 MiB`。
  - 动态运行态指标禁止硬编码，一律以当次隔离构建 `BUILD.json` 与 `verify-turtle-native.mjs` 实时回读为准。
- **美术与视觉样板**：
  - 17 原生图元（`src/autopets/art_palette.lua`，严禁对 `100002..100006` 写 `.imageType`）。
  - V7 拟合 13 项 QA 硬门禁（`scripts/art_fit/qa_gate.py`、`scripts/emit-v5-lua.py`）与宠物守卫（`tests/art/check_pet_art_guard.py`）。
  - 单根控件所有权（`scripts/extract-widget-ownership.mjs`）与 `STAGE0_POC_GATE`（`scripts/visual-gate/` + `docs/specs/visual-targets/btn-battle-1080p.json`，与全量 `TASK-76` 严格区分）。
- **PR 合入与发布机制**：
  - PR 正文附 `Work-Item: TASK-…` 与 `Design-Version: v…`，记录 `HEAD`、`BASE`、验证命令与结果。
  - 复核后以 `gh pr merge <PR> --squash --match-head-commit <HEAD> --delete-branch` 合并并核对源码树；正式发布由 Owner 人工确认并操作。

## 按需文档导航

- 产品与路线：[产品路线图](docs/PRODUCT.md) · [Backlog 任务](backlog/tasks/) · [更新日志](CHANGELOG.md)
- 架构与能力：[架构与质量契约](docs/ARCHITECTURE.md) · [跨项目能力目录](docs/CAPABILITIES.md) · [视觉设计总纲](DESIGN.md)
- 设计与美术：[设计版本说明](docs/design/README.md) · [生效设计清单](docs/design/manifest.json) · [规则与图鉴](docs/design/TURTLE_PACK_SPEC.md) · [美术圣经](docs/design/ART_BIBLE.md) · [视觉活文档](docs/specs/visual-fidelity-and-ux.md) · [美术管线](docs/ART_PIPELINE.md)
- 验证与工具：[QA 与发布 SOP](docs/QA.md) · [工具链与模拟器](platform/TOOLCHAIN.md) · [官方客户端验收](platform/GAME.md) · [本地试玩](README.md#开发入口)
- 源码与脚本：[Lua 领域引擎](src/autopets/) · [千星适配](platform/) · [门禁与构建脚本](scripts/) · [测试套件](tests/)
