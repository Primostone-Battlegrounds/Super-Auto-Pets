# 项目协作

《小动物自走棋》是原神千星奇域 UGC。日常从主仓最新 `origin/develop` 切隔离短分支（统一使用 `feat/*`、`fix/*`、`docs/*`、`chore/*`、`refactor/*`、`exp/*`），通过同仓 PR 集成。`main` 与按需 `release/*` 仅承接发布（历史裸 `release` 与复数 `releases/**` 已归档至 `archive/*` Tag 并清理）。先核对用户目标、目标分支、在途 PR 与任务，保护他人工作树、唯一证据和已有成果。

- [产品范围](docs/PRODUCT.md) · [Backlog.md 任务](backlog/tasks/)（CLI 1.53.0） · [架构](docs/ARCHITECTURE.md)
- [规则与设计](docs/design/README.md) · [生效设计清单](docs/design/manifest.json) · [美术管线](docs/ART_PIPELINE.md)
- **SPDD**：Lite 直接实现。Standard / Full 涉及需长期保留的设计知识时，沿用[现有设计](docs/design/README.md)或[规格](docs/specs/)维护活规格（Living Spec），记录设计意图、契约和验收条件。已冻结设计及证据按既有流程保留，任务沿用 Backlog.md。
- [Lua 领域引擎](src/autopets/) · [千星适配](platform/) · [本地试玩](README.md#开发入口) · [QA 与验收](docs/QA.md)

## 按 PR 影响验证

在仓库根目录执行。先 `git fetch origin develop`，以实际目标分支完整 SHA 为 `<BASE>`，在包含该提交的候选上验证。Node.js 22 最新补丁版本、Lua 5.3/5.4、Backlog.md 1.53.0 及[固定原生工具链](platform/TOOLCHAIN.md)按需准备。

| PR 影响 | 最小验证 |
| --- | --- |
| 文档 / 纯设计 | `git diff --check <BASE> HEAD`、`node scripts/check-design.mjs implementation <BASE>`、`sh scripts/check-frozen-design.sh`。 |
| 生产 Lua | `node scripts/check-quality.mjs pr <BASE>`，并运行相关 Lua 5.3/5.4 用例。Turtle 跨职责修改跑 `sh scripts/check-turtle.sh --fast`。 |
| 跨模块 / 边界 / 构建逻辑 | 增量质量入口及受影响行为回归。质量入口或规则调整另跑 `node --test tests/quality/*.test.mjs`。 |
| 千星运行时 | 增量质量入口、双 Lua 回归、受影响档隔离 GIL 构建、`node scripts/check-quality.mjs native <候选目录>` 与模拟器。模式共用代码分别验证 `--solo` 与 `--with-friend`。 |
| 美术 / 数据 / 生成资产 | 核对零 LFS 和差异预算，按资产消费者运行引用与资源预算检查。包含 Turtle 内容或布局时运行定向回归与受影响档原生验证。 |
| 超预算 PR | 优先拆分。原子交付、机械迁移或生成资产确需例外时，PR 正文独立一行写 `Quality-Exception: atomic - <具体理由>`，类型也可用 `mechanical` 或 `generated`。独立审查理由及实际生产范围，例外只影响切片预算。 |

质量入口首次使用执行 `npm ci --prefix scripts/quality --no-audit --no-fund`。生产代码默认增删合计 ≤400 行和 ≤10 文件，测试、文档、美术与生成资产另计。将 PR 正文原样传给 `SAP_PR_BODY`，以同一正文执行质量入口及 `node scripts/check-design.mjs pr <BASE>`。纯文档 PR 可按需运行预算与零 LFS 检查，工具跳过 Lua 与 JS AST。详情见[工程质量契约](docs/ARCHITECTURE.md#工程质量契约)。

原生复验执行 `MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs <MCP> <隔离目录> lua5.3 <新候选目录> --solo` 或 `--with-friend`，再执行 `node scripts/verify-turtle-v4-sim.mjs --gil <GIL> --out <隔离输出目录>`。全量双 Lua 入口为 `sh scripts/check.sh`。

## 合入与发布

- 在 Codex Cloud、Dot VM 等隔离环境按影响验证。在 PR 正文附 `Work-Item: TASK-…` 与 `Design-Version: v…`，记录 PR HEAD、实际 BASE、合并树、执行命令、结果与未验项。由独立只读会话审查实际候选。等价验证复用一次，身份或影响变化时补验受影响部分。
- 按[PR 集成](docs/QA.md#pr-集成)核对身份和独立评审后正常 Squash Merge（如 `gh pr merge <PR> --squash --match-head-commit <HEAD> --delete-branch`）。**日常 `develop` PR 无需等待 GitHub Actions 状态或 Full CI**。合后核对实际提交与源码树，确认源分支无新增工作再清理短分支。缺必要验证记 BLOCKED，不适用记 N/A。
- [Game delivery](.github/workflows/game-delivery.yml) 默认用 `--solo` 构建两个单人入口。好友开关启用时用 `--with-friend` 额外交付好友 1v1，两档共用关卡 GUID。见[持续交付验收](docs/QA.md#持续交付验收)。官方客户端验收见 [官方客户端验收](platform/GAME.md#官方客户端验收)。千星 MCP 保持 `MILIASTRA_ALLOW_LIVE_WRITE=0`，只写副本；不得以模拟器冒充官方真机验收，正式发布由 Owner 人工确认并操作。
