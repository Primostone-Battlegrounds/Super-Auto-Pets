# 小动物自走棋

面向千星奇域的轻量 2D 多人自走棋。八人吃鸡支持至少一名真人与机器人补位。当前候选的路线图、启用模式和内部测试入口见产品范围。真人与机器人使用同一套商店、队伍和战斗规则。[产品范围](docs/PRODUCT.md)

## 隔离候选下载

在最新成功的 `develop` 运行的 Summary 中下载 `super-auto-pets-v<版本>-<buildId>.gil`。核对 GIL SHA-256 后导入获授权的隔离存档。启动后核对客户端与服务端的 `AUTO_PETS_BUILD` 日志与 Summary 一致。Summary 会注明下载是否需要 GitHub 登录。候选保留 30 天。[Game delivery（三模式隔离候选）](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/workflows/game-delivery.yml?query=branch%3Adevelop)

独立八人试测包以随包的 `BUILD.json` 为准：`buildProfile` 为 `turtle-v4-formal`，且 `modes` 仅含 `eight-player`。默认下载不是这个八人单模式包。

有 Actions 写权限的维护者可在运行页面选择「Re-run all jobs」，按该次运行的原始提交手动重新交付。

运行 Summary 标明成品验收状态。同次运行的工程证据保留精确版本、各层验收结果和夹具许可。官方 PC、手机与多人联机按同一个 GIL 分别验收。[导入与验收](platform/GAME.md)

## 开发入口

- 从仓库根目录运行 `lua5.4 scripts/play.lua 7 --release --beginner` 进入六阶练习，输入 `help` 查看操作。省略选项可进入兼容目录和默认难度。
- 运行 `lua5.4 scripts/play.lua 7 --expanded` 体验六阶 60 只动物的命令行预览。
- 按 QA 准备当前分支的依赖后，运行 `sh scripts/check.sh`。Turtle 候选还需要固定版 Miliastra MCP。 [回归依赖与命令](docs/QA.md)
- 用 `lua5.4 -E scripts/audit-room.lua 32 release host` 复验八席六阶权威宿主。覆盖 1 至 8 个真人席位，按输出报告核对排名、回放和消息数。[八席负载记录](docs/design/ROOM-LOAD.md)

## 千星内部验证候选

- [兼容单人练习](platform/M1.md) · [六阶单人练习](platform/M4.md)
- [双人 Lua 权威宿主](platform/M2-host.md) · [双人千星候选](platform/M2.md)
- [八席 Lua 权威宿主](platform/M3-host.md) · [八席千星对局候选](platform/M3-native-room.md) · [平台能力样本](platform/M3.md)
- [原生商店样本](platform/VERSUS-SHOP.md) · [原生战斗样本](platform/M3-collision.md)

隔离 GIL 从对应 PR 提交的 `Project checks` 产物下载，设备实测按包内步骤记录。[CI 构建和候选包](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/workflows/project-checks.yml)

设计版本从唯一清单查询。构建、测试和验收证据均关联对应设计及精确构建。 [设计清单](docs/design/manifest.json) · [QA](docs/QA.md) · [整改复盘](docs/evidence/no-go-retrospective.md)
