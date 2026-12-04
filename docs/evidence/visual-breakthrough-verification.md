# 《小动物自走棋》视觉保真突破与双候选发版验收证据（Wave 1–3）

> **设计版本**：`v3.0.0`（指纹 `3441feb99b80b6fec788630ab68a3dcc233b29f502acbc4f76696db275888751`，冻结 `v2.0.0` 树未改动）
> **关联任务**：`TASK-58`（Wave 1）、`TASK-59`（Wave 2）、`TASK-60`（Wave 3） · **长期活文档**：[`docs/specs/visual-fidelity-and-ux.md`](../specs/visual-fidelity-and-ux.md)
> **对比基线（BEFORE）**：`5742623a6064657658dccd672fcb456a113c1094`（Wave 1 前 `develop` 基线）
> **实测构建提交（AFTER）**：`25f483f925c57df33ed35047c7a3c4bbf87e38af`（本文件由紧随其后的纯文档提交合入，`git diff 25f483f HEAD -- platform/ src/ tests/ scripts/` 为空，代码、布局、Lua 与节点图 100% 字节一致）
> **安全红线**：全程严格执行 `MILIASTRA_ALLOW_LIVE_WRITE=0`，零触碰任何官方/实时存档。

---

## 1. BEFORE vs AFTER 实测预算对照（`--delivery` 与 `--formal`）

### 1.1 `--delivery`（3 模式诊断候选：`friendDuel: true`，`1..2` 人，`arena + solo_room + friend_duel`）

| 指标 | 官方 / 工程红线 | BEFORE (`5742623`) | AFTER (`25f483f`) | 变化与结论 |
| --- | ---: | ---: | ---: | --- |
| **单组控件数** | `<= 996`（官方硬限 `1,000`） | `958` | **`996`** | `+38`（含独立 44L `PreviewPortrait` + `ScrimHit`，经 6 项 `-22` 零损回收后严守 `< 1,000`） |
| **单容器最大直属子控件** | `<= 48`（MCP 硬限 `60`） | `45` | **`45`** | `+0`（`44L + 1 FlashOverlay`） |
| **`turtle_art_pkg`** | `<= 320,000 B` | `231,274 B` | **`231,954 B`** | `+680 B` |
| **`turtle_engine_pkg`** | `<= 320,000 B` | `264,979 B` | **`270,502 B`** | `+5,523 B`（106 项 `tip.preview` SSOT） |
| **`turtle_client_pkg`** | `<= 320,000 B` | `211,915 B` | **`237,532 B`** | `+25,617 B`（R1–R8 全部视觉与瞄准/遮罩逻辑） |
| **`auto_pets_turtle_v3`** | `<= 320,000 B` | `58,185 B` | **`49,822 B`** | **`-8,363 B`**（`stripLuaCommentsAndIndent` 释放余量） |
| **Lua 脚本总字节** | `<= 800,000 B`（警戒 `<= 792,000 B`） | `766,353 B` | **`789,810 B`** | `+23,457 B`（低于 `792 KB` 警戒线，余量 `10,190 B`） |
| **GIL 包体大小** | `<= 5 MiB`（官方硬限 `20 MiB`） | `2,715,840 B` (`2.59 MiB`) | **`2,768,420 B` (`2.64 MiB`)** | `+52,580 B`（占 `5 MiB` 红线 `52.8%`） |
| **GIL SHA-256** | 严格一致 | `5a6cc1c796e92ece3b089bb1bcfa7cdd658dea7904ac26fc8d15b83644551929` | **`67925e1f267e84354822b2de98534168549fc66b73b0eedbc350e24efc37cde9`** | `SHA256SUMS` 5/5 `OK` |
| **Beyond Simulator 回执** | `ok: true`, `textDefects: []`, `0` 警告 | `ok: true`, `textDefects: []`, `0` 警告 | **`ok: true`, `textDefects: []`, `26` 截图 `assetWarnings: 0`** | `arena` / `solo_room` / `friend_duel` 全通过 |

### 1.2 `--formal`（单人正式生产候选：`friendDuel: false`，`1..1` 人，`arena + solo_room`）

| 指标 | 官方 / 工程红线 | BEFORE (`5742623` 静态估算) | AFTER (`25f483f` 实测构建) | 变化与结论 |
| --- | ---: | ---: | ---: | --- |
| **单组控件数** | `<= 996`（官方硬限 `1,000`） | `956` | **`994`** | `+38`（剔除 `BtnDuel*`，距 `1,000` 硬限留 `6` 余量） |
| **单容器最大直属子控件** | `<= 48`（MCP 硬限 `60`） | `45` | **`45`** | `+0` |
| **`turtle_art_pkg`** | `<= 320,000 B` | `231,235 B` | **`231,954 B`** | `+719 B` |
| **`turtle_engine_pkg`** | `<= 320,000 B` | `262,024 B` | **`267,980 B`** | `+5,956 B` |
| **`turtle_client_pkg`** | `<= 320,000 B` | `149,163 B` | **`174,904 B`** | `+25,741 B` |
| **`auto_pets_turtle_v3`** | `<= 320,000 B` | `53,711 B` | **`46,186 B`** | **`-7,525 B`** |
| **Lua 脚本总字节** | `<= 800,000 B` | `696,133 B` | **`721,024 B`** | `+24,891 B`（余量 `78,976 B`） |
| **GIL 包体大小** | `<= 5 MiB`（官方硬限 `20 MiB`） | `N/A`（基线未单建 `--formal` GIL） | **`1,548,833 B` (`1.48 MiB`)** | 占 `5 MiB` 红线 `29.5%` |
| **GIL SHA-256** | 严格一致 | `N/A` | **`030457f5b607285cb4c8eb865d19b957c402d96f5f8025de0838acaf15e573d8`** | `SHA256SUMS` 5/5 `OK` |
| **Beyond Simulator 回执** | `ok: true`, `textDefects: []`, `0` 警告 | `N/A` | **`ok: true`, `textDefects: []`, `26` 截图 `assetWarnings: 0`** | `arena` / `solo_room` 全通过（`BtnDuel` 已裁剪） |

---

## 2. 四层验收实证记录

### Tier 1：源码、治理守卫与全量 64 种子双版本 Lua 自动回归

| 校验项 | 执行命令 | 实测结果 | 状态 |
| --- | --- | --- | --- |
| 冻结设计守卫 | `sh scripts/check-frozen-design.sh` | `Frozen v2.0.0 design tree verified` | **PASS** |
| 生效设计契约 | `node scripts/check-design.mjs implementation $(git rev-parse origin/develop)` | `designVersion=v3.0.0`, `designStatus=Active`, `gameVersion=0.6.0` | **PASS** |
| 空白/格式守卫 | `git diff --check origin/develop HEAD` | 0 输出，退出码 `0` | **PASS** |
| Backlog 完整性 | `backlog doctor`（CLI `1.53.0`） | `No duplicate IDs, self-referential dependencies, or dependency cycles found.` | **PASS** |
| 全量 64 种子回归 | `MILIASTRA_ALLOW_LIVE_WRITE=0 MILIASTRA_MCP_CHECKOUT="<scratch>/tools/mcp" sh scripts/check.sh` | 全部 15 个历史 `tests/*.lua` + 35 个 `tests/turtle/*.lua`（含 `test_wave1_visual_preview_and_fidelity.lua`、`test_wave2_aim_battle_scrims.lua`、`test_juice.lua`、`500` 场组合模糊测试与 `106/106` 节点矩阵 `424/424`）在 Lua 5.4 与 Lua 5.3 双版本全通过；`Native juice runtime passed`；原生布局/大厅 `13/13` 全通过；**`Turtle audit: 64 seeds, canonical state byte-identical on Lua 5.4 and 5.3`**（`digest=447316b8`）→ `SAP_TURTLE_RESULT=passed` & `SAP_RULES_RESULT=passed` | **PASS** |

### Tier 2：Beyond Simulator 全链路视觉与交互实跑验收（双构建）

| 候选 | 执行命令 | 实测回执关键字段 | 状态 |
| --- | --- | --- | --- |
| **`--delivery`（3 模式）** | `MILIASTRA_ALLOW_LIVE_WRITE=0 MILIASTRA_MCP_ROOT="<scratch>/tools/mcp" MILIASTRA_SIM_ROOT="<scratch>/tools/sim" MILIASTRA_SIM_SCRATCH="<scratch>/final-release/sim-delivery-scratch" QXQY_IMAGE_CACHE_DIR="<scratch>/tools/image-cache" node scripts/verify-turtle-v4-sim.mjs --delivery --gil "<scratch>/final-release/delivery-out/super-auto-pets.gil" --out "<scratch>/final-release/sim-delivery-out"` | `ok: true`, `status: "executed"`, `friendDuel: true`, `controlCount: 996`, `sourceRevision: 25f483f9...`, `buildId: 25f483f925c5-df5401495a1aed51c1aaa501148b9235`, `gilSha256: 67925e1f...`, `textDefects: []`, `26` 张双分辨率（`1600×900` & `1280×720`）截图全部 `assetWarnings: 0`, `modes: { arena: ok, solo_room: ok, friend_duel: ok }` | **PASS** |
| **`--formal`（单人正式）** | `MILIASTRA_ALLOW_LIVE_WRITE=0 MILIASTRA_MCP_ROOT="<scratch>/tools/mcp" MILIASTRA_SIM_ROOT="<scratch>/tools/sim" MILIASTRA_SIM_SCRATCH="<scratch>/final-release/sim-formal-scratch" QXQY_IMAGE_CACHE_DIR="<scratch>/tools/image-cache" node scripts/verify-turtle-v4-sim.mjs --formal --gil "<scratch>/final-release/formal-out/super-auto-pets.gil" --out "<scratch>/final-release/sim-formal-out"` | `ok: true`, `status: "executed"`, `friendDuel: false`, `controlCount: 994`, `sourceRevision: 25f483f9...`, `buildId: 25f483f925c5-d8c63abb90eb960399198de0441db3c6`, `gilSha256: 030457f5...`, `textDefects: []`, `26` 张双分辨率截图全部 `assetWarnings: 0`, `modes: { arena: ok, solo_room: ok }` | **PASS** |

### Tier 3：双生产候选 GIL 构建与原生回读（`MILIASTRA_ALLOW_LIVE_WRITE=0`）

| 候选 | 执行命令 | 产出与回读结果 | 状态 |
| --- | --- | --- | --- |
| **`--delivery`** | `MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs "<scratch>/tools/mcp" "<scratch>/final-release/delivery-work" lua5.3 "<scratch>/final-release/delivery-out" --delivery` | `buildId: 25f483f925c5-df5401495a1aed51c1aaa501148b9235`；`stageGuid=1094713345`；3 张节点图（`_GSTS_AP_GameLobby` 1276n/1634w、`_GSTS_AP_DuelProbe` 1582n/2382w、`_GSTS_AP_DuelBattle` 2212n/2941w）+ 15 信号；`TURTLE_READBACK_OK friendDuel=true modules=26 client=15 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106`；`SHA256SUMS` 5/5 `OK`；`achievementRegistration: graph_wired_pending_official_5slot_base_gil` | **PASS** |
| **`--formal`** | `MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs "<scratch>/tools/mcp" "<scratch>/final-release/formal-work" lua5.3 "<scratch>/final-release/formal-out" --formal` | `buildId: 25f483f925c5-d8c63abb90eb960399198de0441db3c6`；`stageGuid=1094713345`；1 张节点图（`_GSTS_AP_GameLobby` 236n/318w）+ 3 信号（`AP_AchievementUnlock`/`AP_AudioBgm`/`AP_StageExit`）；`TURTLE_READBACK_OK friendDuel=false modules=26 client=13 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106`；`SHA256SUMS` 5/5 `OK`；`achievementRegistration: graph_wired_pending_official_5slot_base_gil` | **PASS** |

### Tier 4：官方千星奇域客户端真机验收（`PENDING_OFFICIAL_CLIENT`）

> 严守项目原则：**不得以模拟器冒充官方真机验收，正式发布由 Owner 人工确认并操作**。以下为官方客户端最小人工验收清单（参见 [`platform/GAME.md#官方客户端验收`](../../platform/GAME.md#官方客户端验收)）：

| 编号 | 真机核验项 | 验收要点 | 当前状态 |
| --- | --- | --- | --- |
| **OC-1** | **导入与启动指纹核对** | 导入正式候选 `--formal`（SHA-256 `030457f5...`）或诊断候选 `--delivery`（SHA-256 `67925e1f...`），无报错保存并在日志核对 `AUTO_PETS_BUILD` 与 `BUILD.json` 的 `buildId` 一致 | `PENDING_OFFICIAL_CLIENT` |
| **OC-2** | **PC 与手机端商店视觉与交互** | 核对晴空/草边/原木底栏、原生 3D 按钮、44 层浮层实体预览（满编 13/13 不截断）、选中己方宠无右上角重复售币、3D 冰块包裹、`BtnCtxAction` 冻结/出售 | `PENDING_OFFICIAL_CLIENT` |
| **OC-3** | **原版食物投喂瞄准实操** | 触屏/鼠标拖拽单体指向食物出现白色 10 点抛物线与十字准星，悬停合法友军锁黑放大，自动目标食物（沙拉/罐头等）不现单体准星 | `PENDING_OFFICIAL_CLIENT` |
| **OC-4** | **战斗 1x 节奏、纯图形演出与遮罩** | 确认非新手战斗无机械战报横幅、1x 节奏与 2x/3x 倍速流畅、三生态轮换无震屏边缘漏缝；起名器无黑遮罩、点设置/榜单外侧关闭、确认/退出弹窗不误关 | `PENDING_OFFICIAL_CLIENT` |
| **OC-5** | **成就 5 槽真机底图与多控件组状态** | 正式带成就发布需使用官方 `CNRELWin7.2.0` 5 槽基准底图加 `--base-gil --apply-achievements` 构建；多控件组（`> 1,000`）仍保持 `PENDING_OFFICIAL_CLIENT` 未启用 | `PENDING_OFFICIAL_CLIENT` |
