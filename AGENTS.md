# 小动物自走棋

- [产品范围](docs/PRODUCT.md) · [Backlog.md 任务](backlog/tasks/)（CLI 1.53.0） · [架构](docs/ARCHITECTURE.md)
- [规则与设计](docs/design/README.md) · [生效设计清单](docs/design/manifest.json) · [美术管线](docs/ART_PIPELINE.md)
- **SPDD**：Lite 直接实现。Standard / Full 涉及需长期保留的设计知识时，沿用[现有设计](docs/design/README.md)或[规格](docs/specs/)维护活规格（Living Spec），记录设计意图、契约和验收条件。已冻结设计及证据按既有流程保留，任务沿用 Backlog.md。
- [Lua 领域引擎](src/autopets/) · [千星适配](platform/) · [本地试玩](README.md#开发入口)
- [源码回归](scripts/check.sh) · [QA 与验收](docs/QA.md) · [PR 检查](.github/workflows/project-checks.yml)
- [隔离构建与回读](platform/TOOLCHAIN.md) · [GIL 交付](.github/workflows/game-delivery.yml) · [官方客户端验收](platform/GAME.md#官方客户端验收)
