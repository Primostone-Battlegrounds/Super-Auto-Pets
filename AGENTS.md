# 项目协作

《小动物自走棋》是原神千星奇域 UGC。日常从主仓最新 `origin/develop` 切隔离短分支（统一使用 `feat/*`、`fix/*`、`docs/*`、`chore/*`、`refactor/*`、`exp/*`），通过同仓 PR 集成。`main` 与按需 `release/*` 仅承接发布（历史裸 `release` 与复数 `releases/**` 已归档至 `archive/*` Tag 并清理）。先核对用户目标、目标分支、在途 PR 与任务，保护他人工作树、唯一证据和已有成果。

**Owner 交付。** 在当前对话交付精简、可直接阅读的结果，优先放结论、待 Owner 确认的事项和少量手机可读的低流量预览图。图片内嵌或提供可直接点开的链接，原图按需提供，默认无需下载 ZIP、解压或运行本地脚本。

**工程留档。** Agent 在隔离环境完成制作、验证和归档。源文件、脚本、日志、哈希及详细验收记录留在对应工程或资产归档入口，Owner 需要时提供链接。

**资产归档。** 新截图和录屏在 `build/evidence/` 等忽略目录生成。核查内容与权利后，Agent 按[归档命令说明](https://drive.usercontent.google.com/download?id=1ODz6mKL_rYGSFgshpCpLrDhr9NU-0wSl&export=download&confirm=t)执行 `Drive 归档 <文件绝对路径> 到 https://drive.google.com/drive/folders/1cz4qr5cwqO43WlqjeldMwNqsvkeINCQE`。查阅型证据及宣传源稿归入 [Furinya Studio Public](https://drive.google.com/drive/folders/1ezZQ-7lUO2OQuU8PPqvXYrmAXFV0Mgcb)，生产和机器验收依赖留 Git。归档及恢复见[资产索引](ASSET_INDEX.md)。

- [产品范围](docs/PRODUCT.md) · [Backlog.md 任务](backlog/tasks/)（CLI 1.53.0） · [架构](docs/ARCHITECTURE.md)
- [规则与设计](docs/design/README.md) · [生效设计清单](docs/design/manifest.json) · [美术管线](docs/ART_PIPELINE.md)
- **SPDD**：Backlog.md 任务 Canvas 遵循 [Owner 原始 REASONS 七维与分级](docs/QA.md#reasons-canvas)。Lite 可直接实现。Standard / Full 有长期设计知识时，沿用[现有设计](docs/design/README.md)或[规格](docs/specs/)维护 Living Spec。已冻结设计及证据按既有流程保留。
- [Lua 领域引擎](src/autopets/) · [千星适配](platform/) · [本地试玩](README.md#开发入口) · [QA 与验收](docs/QA.md)

## 隔离环境验证

| 需要验证 | 现有入口 |
| --- | --- |
| 工具与环境 | Node.js 22、Lua 5.3/5.4、Backlog.md 1.53.0；固定 MCP 与模拟器准备见[工具链](platform/TOOLCHAIN.md)。 |
| 文档、配置、设计绑定 | `git diff --check <BASE> HEAD`、`SAP_PR_BODY="<PR正文>" node scripts/check-design.mjs pr <BASE>`（或 `node scripts/check-design.mjs implementation <BASE>`）、`sh scripts/check-frozen-design.sh`。 |
| 规则与 Turtle 定向回归 | `sh scripts/check-turtle.sh --fast`（16 种子双版本 Lua + 原生布局）或 `sh scripts/check.sh`（全量 64 种子）。 |
| 单人图鉴 | `lua5.3 -E tests/turtle/test_compendium.lua` 与 `lua5.4 -E tests/turtle/test_compendium.lua`。同候选的双模式双画幅七态截图由 `scripts/verify-turtle-v4-sim.mjs` 生成并纳入交付门禁。 |
| 原生 GIL 构建与模拟器复验 | `MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs <MCP> <隔离目录> lua5.3 <新候选目录> --solo` 与 `node scripts/verify-turtle-v4-sim.mjs --gil <GIL> --out <输出目录>`。添加 `--compare-ui-gil <旧 Solo GIL>` 可输出两次 GIL 回读的物理控件和最大直属子节点数。 |

### 可选质量检查

需要检查复杂度、依赖和切片时，运行 `npm ci --prefix scripts/quality --no-audit --no-fund`，再以实际目标分支 SHA 执行 `SAP_PR_BODY="<PR正文>" node scripts/check-quality.mjs pr <BASE>`。维护质量工具时执行 `node --test tests/quality/*.test.mjs`。原生预算可对现有隔离候选运行 `node scripts/check-quality.mjs native <候选目录>`。用法和范围见[工程质量契约](docs/ARCHITECTURE.md#工程质量契约)。

## 合入与发布

- 在 Codex Cloud、Dot VM 等隔离环境按影响验证。在 PR 正文附 `Work-Item: TASK-…` 与 `Design-Version: v…`，记录 PR HEAD、实际 BASE、合并树、执行命令、结果与未验项。由独立只读会话审查实际候选。等价验证复用一次，身份或影响变化时补验受影响部分。
- 按[PR 集成](docs/QA.md#pr-集成)核对身份和独立评审后正常 Squash Merge（如 `gh pr merge <PR> --squash --match-head-commit <HEAD> --delete-branch`）。**日常 `develop` PR 无需等待 GitHub Actions 状态或 Full CI**。合后核对实际提交与源码树，确认源分支无新增工作再清理短分支。缺必要验证记 BLOCKED，不适用记 N/A。
- [Game delivery](.github/workflows/game-delivery.yml) 默认从 `platform/product-release.json` 读取正式配置，当前以 `--solo` 构建单人双模式 GIL，见[持续交付验收](docs/QA.md#持续交付验收)。官方客户端验收见 [官方客户端验收](platform/GAME.md#官方客户端验收)。千星 MCP 保持 `MILIASTRA_ALLOW_LIVE_WRITE=0`，只写副本；不得以模拟器冒充官方真机验收，正式发布由 Owner 人工确认并操作。

## 视觉与原生能力速查

完整跨项目能力目录与合规边界见 [能力目录](docs/CAPABILITIES.md)。

- **V7 原生美术拟合与导出**：`scripts/art_fit/`（`anchors.py`/`preprocess.py`/`fitter.py`/`qa_gate.py`/`batch_fit.py`）与 `scripts/emit-v5-lua.py` 提供锚点配对描边拟合与 13 项硬门禁（未过 QA 禁导出）。
- **17 原生图元、缓存与官方资产目录**：`src/autopets/art_palette.lua` 与 `platform/turtle_portrait_renderer.lua` 维护 17 个已验图元（`100001..100006` + 11 白底染色精灵，严守 `supports_image_type_write` 护栏）；`scripts/art_fit/primitives.py` 1:1 复现精灵缓存与 OSS 拉取，全量官方图库查固定版 Beyond Simulator `studio/assets/catalog.js`。
- **按钮与通用原生 UI**：`platform/turtle_theme.mjs`、`platform/turtle_layout.mjs`、`platform/turtle_ui_common.lua` 管理 9 宫格与交互样式；纯平双描边按钮模式（`flatDouble`，同心 `106005/106003/106001`、回收 `*Shine` 控件、纯垂直悬停上浮与统一按下压暗）已在 `BtnBattle` 实装。
- **原生 GIL 构建、模拟器与质量门禁**：严守 `MILIASTRA_ALLOW_LIVE_WRITE=0` 与 `platform/TOOLCHAIN.md`，经 `sh scripts/check-turtle.sh --fast`、`tests/native/verify-turtle-native.mjs --solo`、`scripts/verify-turtle-v4-sim.mjs` 与 `scripts/check-quality.mjs` 复验（模拟器与离线测试不得替代官方真机验收）。
- **双轴视觉闭环与控件所有权**：`scripts/extract-widget-ownership.mjs`（单根物理控件所有权与多视图 Bank 容量仿真）与 `scripts/visual-gate/`（`sim-capture.mjs`、`visual-gate.py`、`reference-bridge.mjs` + `docs/specs/visual-targets/btn-battle-1080p.json`，标定 `STAGE0_POC_GATE`，与全量 `TASK-76` 验收严格区分）。
- **稳定能力与动态指标分离**：上述入口为长期稳定能力；控件总数、单容器直系子项、Lua 字节与 GIL 体积属易变运行态，禁止硬编码依赖，一律以当次隔离构建产出的 `BUILD.json` 与 `verify-turtle-native.mjs` 实时回读为准。
