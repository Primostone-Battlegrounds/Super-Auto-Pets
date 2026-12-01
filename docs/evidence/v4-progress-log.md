# 《小动物自走棋》独立游戏级成品化工程 · 阶段进度账本

- **目标分支**：`feat/turtle-v3-miliastra`（起跑基线 `c7931ee`）
- **隔离红线**：`MILIASTRA_ALLOW_LIVE_WRITE=0`；严守 `docs/design/revisions/v2.0.0/` 与 `v0.6.0` 正式产品契约只读不破。

## Gate 0：摸底、Skills 核实与契约锁定（已完成）
- **仓库与工具链核对**：确认 `Super-Auto-Pets` 位于 `c7931ee`；锁定 `F:\super auto pets\.tools\bin`（Lua 5.3.6 & 5.4.6）、MCP `59c576e4`、Beyond Simulator `9ef69004`。
- **Skills 诚实核查记录**：穷举扫描本机 `.agents/skills`、`.codex/skills`、`.codex2/skills`、`.claude`、`.cursor`、`.gemini`、`.hermes`、`agent-skills`，确认本机**未安装** `$distinctive-ai-design` 与 `dream-loop` 的独立 `SKILL.md`。按项目规范如实记录，并显式加载本机已安装的 `frontend-design`、`design-iterator` 与 `design-implementation-reviewer`，严格执行等效的“多方向高区分度设计选优 + 锁定目标图纯 2D 原生渲染收敛”双阶段闭环。

## Gate 1：预算红线、客户端逻辑骨架与视觉方向冻结（已通过 T07 独立盲审）
- **T01 · 客户端全流程状态机**：交付 6 个 `<= 400` 行纯 Lua 模块（`platform/turtle_client_state.lua` 等），完整接通单人 Arena、好友 1v1、八人吃鸡、106 项图鉴、设置与商店/战斗操作；`tests/turtle/test_client_state.lua` 7/7 套件在 Lua 5.3.6 与 5.4.6 双运行时全通过。
- **T02 · 性能与渲染预算冻结**：交付 `docs/evidence/turtle-v4-budget-ledger.md`、`platform/turtle_portrait_renderer.lua` 与 `scripts/bench-turtle-budget.mjs`。实测验证多脚本 `require()` 突破 400KB 上限（489KB 5 脚本 0 错 0 警）、单界面硬限 1,000 控件（冻结预算 `≤ 850`，共享 13 槽分层池 `16–40L`）、父容器 `SetLocalScale`/`SetLocalRotation` 减少 **98.74%** 动态写入（提速 **4.96×**）、规避 `100002..100006` `imageType` 运行时异常、纠偏旧版 `106053`/`107012`/`101033` 错用图元、100% 校验 23 个原生音频白名单 ID。
- **T03 · 三方向目标图探索**：产出 `docs/design/v4-visual-direction.md` 与 19 张真实 Chromium 渲染目标图（Direction A/B/C，覆盖 1600×900 与 1280×720）。
- **T07 · 独立设计选优盲审**：`docs/evidence/t07-gate1-design-selection.md` 给出 **`APPROVE_FOR_GATE2`**，选定 **Direction B（暖木绘本手作风，49.2/60 · 8.20/10）** 为冻结主基线，强制融合 **方案 A 金盾/红心攻血徽章** 与 **方案 C 暖白贴纸外描边**，并列出 Gate 2 必解的 3 项视觉精修点。

## Gate 2：黄金样板实现、体验闭环与独立盲审（已全部通过）
- **T04 · 黄金 7 项纯 2D 美术样板**：产出 `docs/evidence/t04-golden-art-loop.md` 与 3 轮迭代对比图 + Beyond Simulator 实绘验证图（`golden-sim-native.png`），确立零外链原生矢量图元（`100001..100006` + `rotZ` + `alpha`）+ 底置 `#FFFDF5` 暖白贴纸外描边 + 暖可可粗描边母规范。
- **T07 · Gate 2 黄金美术独立盲审**：`docs/evidence/t07-gate2-art-review.md` 综合 **8.76 / 10**，给出 **`APPROVE_FOR_106_ROLLOUT`**，放行推广至全量 106 项并点名推广期微调 `perk.melon` 底部尖突。
- **T05 · 动态演出、打击感与 23 项音频白名单**：升级 `src/autopets/juice.lua`（5 段近战弧线 + 40ms Hitstop + 3 档加权微震屏 + 切线抛物线狙击 + 旋缩阵亡/尘团召唤）与 `platform/turtle_shop_juice.lua`（12 类商店微动效），30 个音频钩子 100% 绑定经核验的 23 个原生音频 ID；产出 `docs/evidence/t05-audio-and-juice.md` 及 4 段真实引擎驱动动态 GIF / 8 帧分镜图。
- **T07 · Gate 2 动态演出独立盲审与收口**：`docs/evidence/t07-gate2-juice-review.md` 综合 **8.25 / 10**（Clip 03 `8.8/10`），给出 **`APPROVE_JUICE_GATE2`**；随后 100% 完成全部 P0/P1/P2 收口抛光（11 项装备飘字全中文化、辣椒溅射火弧、白烟后置半透、飘字弹出上浮、受增益鼓胀脉冲、商店购买弹性相位修正与刷新波幅放大）并重录动态证据。
- **T06 · 游戏性与生态平衡深度审计**：交付只读审计脚本 `scripts/audit-turtle-balance.lua` 与报告 `docs/evidence/t06-gameplay-balance-report.md`（2,049 场战斗 / 3,489 回合 / 15,272 合法操作，`digest=cd8ee33a`，Lua 5.3/5.4 逐字节一致，0 熔断 0 非法 0 越界），确认底层规则 100% 忠于锁定规格，并定位 4 项客户端 P1/P2 体验缺口（已全部在 T03 原生 UI 收口中闭环修复）与后续可独立评估的 `bot.lua` 换阵策略优化建议。
- **T03 · 原生千星 UI 黄金样板与 3 轮 Dream-Loop 收敛**：落地 4 脚本多模块架构与 849 控件共享分层池布局（`platform/turtle_layout.mjs`、`turtle_theme.mjs`、`turtle_ui*.lua`），经 3 轮 Beyond Simulator 实绘收敛（`docs/evidence/t03-golden-ui-loop.md`），并同步闭环 T06 全部 4 项客户端 UX 修复（`FOOD_TAG` / `PERK_SHORT` 对齐、`foods[3+]` 衍生食物翻页与多奖励 `×N`、`ToastBar` 4s TTL + 新手提示回显、1v1 等待态、八人房快进终局、图鉴分阶筛选、战斗 `rotZ` 倾角传递）。
- **T07 · Gate 2 原生 UI 实绘独立盲审与抛光**：`docs/evidence/t07-gate2-native-ui-review.md` 综合 **8.3 / 10**（匿名对比压倒性击败旧版 `2.8 / 10`），给出 **`APPROVE_NATIVE_UI`**；随后完成 3 项非阻塞 P2 抛光（战斗左右攻血徽章/足影/底栏完全对称、全站次级按钮圆角统一、结算玩家行暖黄高亮 + 补齐结算/图鉴 `1280×720` 双端 10 图矩阵）。

## 全量 106 项美术推广与 P1 复审终核（已获 9.1/10 终审放行）
- **T04 · 106 项全量推广**：按冻结母规范完成全部 60 常规宠 + 1 稀有树懒 + 7 召唤物 + 18 常规食物 + 9 衍生食物 + 11 装备徽章的纯 2D 绘本贴纸升级，同步修复 `perk.melon` 底部尖突，生成全量图鉴 `docs/media/turtle-v4-atlas.png` 及三张放大核验表（`docs/evidence/rollout-art/batch-*.png`）。
- **T07 · 全量 106 项初审（第 5 轮初审）**：`docs/evidence/t07-full106-art-review.md` 给出 `8.6 / 10`（vs v3 `5.1 / 10`）与 `REJECT_WITH_DEFECT_LIST`，精准拦截 2 项 P1（`perk.steak` 破边、`token.zombie_cricket` 与活体撞脸）及 3 项 P2 观察项。
- **T04 定点精修 + T07 复审终核（第 5 轮终核）**：完成 `perk.steak`、`token.zombie_cricket` 与 4 项容器/物品微调后，全新隔离上下文 T07 复审报告 `docs/evidence/t07-full106-art-reverify.md` 给出 **`9.1 / 10`** 与 **`APPROVE_FULL_106_ART`**（0 P0 / 0 P1 / 0 P2 阻塞项）。

## Gate 3：单一冻结 GIL 构建与全量验收交付（已完成）
- **单一冻结隔离 GIL 构建**（源码冻结提交 `2420e2e`，`MILIASTRA_ALLOW_LIVE_WRITE=0`）：
  - 产物路径：`F:\super auto pets\.tools\sim-scratch\turtle-v4-final-2420e2e\super-auto-pets-turtle-v3.gil`
  - 体积与哈希：`1,146,856 B`（`1,120.0 KB`），SHA-256 `96de86b9391a8bc160a595261ccf1ee92623edfdc9a02e8d0962af17e502b625`（`sha256sum --strict -c SHA256SUMS` 3/3 `OK`）
  - 结构与诊断：`849/850` 控件（`maxChildren=41/48`）、4 脚本合计 `476,641 B`、`scene_check_client` `0 errors / 0 problems`、`offPhoneCanvas=undefined`、Lua 5.3.6 & 5.4.6 双引擎回读一致通过（`TURTLE_READBACK_OK modules=25 client=10 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106 outcome=loss events=14 endMs=1980`）。
- **同包 Beyond Simulator 全端三模式验收**：直接以 `--gil` 加载同一冻结 GIL，生成 `docs/evidence/v4-sim-3modes-receipt.json` 与全部 10 张双分辨率 PNG（`docs/evidence/golden-ui/sim-*.png`），**0 运行异常 / 0 截断文本 / 0 按钮重叠 / 0 资源警告**，八人吃鸡 / 单人 Arena / 好友 1v1 三模式全 `PASS`。
- **全量 CI 与双运行时回归门禁**：
  - `sh scripts/check-turtle.sh`（**全量 64 种子** Lua 5.4.6 vs 5.3.6 规范化状态流逐字节一致 + 20 套 `tests/turtle/*.lua` 双运行时共 40 次运行 + `juice-runtime.lua` + 4 套 Node 测试 20/20 + 冻结 `v2.0.0` 树校验 + 纯净依赖检查）→ **`SAP_TURTLE_RESULT=passed`**。
  - `scripts/bench-turtle-budget.mjs` 复核通过（写入 `-98.74%` / `-99.23%`，23/23 原生音频 ID 100% 通过）；`scripts/audit-turtle-balance.lua` 复核通过（2,049 战，`digest=cd8ee33a`）；历史 `scripts/check.sh` 与全部 `tests/*.lua`（Lua 5.4/5.3）全通过；`.github/workflows/project-checks.yml` 核对 100% 兼容 `ubuntu-latest` CI。
- **最终交付总账本**：已生成权威总账本 [`docs/evidence/v4-final-delivery-summary.md`](v4-final-delivery-summary.md)（含完整证据索引与官方客户端/真机/真人联机待验收清单，等待主控终审统一提交与后续真机签收）。

- **T07 Gate 3 最终成品独立盲审终核**：`docs/evidence/t07-gate3-final-delivery-review.md` 给出 **`APPROVE_FINAL_DELIVERY`**（综合 **9.1 / 10**：原生五屏 UI 8.8、全量 106 美术 9.3、动态手感 9.2、整体独游质感 9.0），准予推送远端并创建指向 `develop` 的 PR（正式发布保留 Owner 授权门禁）。

## Wave 4：三项缺口补齐闭环与最终冻结 GIL 权威交付（已完成）
- **三项缺口补齐与三轮独立复审（冻结源码提交 `6e0c0f0348565b4c82c8528b017b231c104c0aac` / `6e0c0f0`）**：
  - **T01 · 原生 GIL 6 动作商店微动效接通**：将 `turtle_shop_juice` 打入 `turtle_client_pkg`，通过 `OnUpdate(dt)` 驱动父容器 `set_pose`、闪光高亮、卖宠离场幽灵槽与去重节流音频，补齐跨页防泄漏与联机 `release` 宠卖宠 `RELEASE_ART_MAP` 兜底；`tests/turtle/test_shop_juice_wiring.lua`（11 项）双 Lua 通过。
  - **T02 · 千星原生 5 服务端节点图 / 14 信号 / 8 自定义变量联机接入**：在 GIL 内完整编译并验证 5 张服务端节点图（`_GSTS_AP_GameLobby` `151n/201w`、`_GSTS_AP_EightRoom` `2108n/2965w`、`_GSTS_AP_EightFight` `2052n/2679w`、`_GSTS_AP_DuelProbe` `1323n/1980w`、`_GSTS_AP_DuelBattle` `2087n/2780w`，全员 `<3000` 且列表 `≤72/100`）、14 信号与 8 变量；客户端 `turtle_online_bridge.lua` 采用 `release_exact_parity` 对齐服务端核心池，补齐大厅未同步拒开、机器人补位二次确认、中局同步/终局返回大厅防卡死与 `tests/turtle/test_online_bridge.lua` 9/9（含 20/20 `release` 真实对拍）。
  - **T03 · Hosted CI 红项定点修复与历史零回归**：修复 `tests/native/verify-m1.mjs`、`m1-input.lua`、`m3-room-input.lua`，零触碰 `v2.0.0` 冻结设计与 `v0.6.0` 正式产品契约。
  - **T07 · 三轮独立复审签章**：`docs/evidence/t07-gap-closure-review.md` 经一轮（拦截 `[P0-1]`/`[P1-1]`/`[P1-2]`/`[P2-1]`）、二轮（拦截 `[P1-3]`）、三轮终核后正式签发 **`APPROVE_FOR_FREEZE`**。
- **单一最终权威冻结 GIL 构建（`MILIASTRA_ALLOW_LIVE_WRITE=0`，源码零改动）**：
  - 产物路径：`F:\super auto pets\.tools\sim-scratch\turtle-v4-final-6e0c0f0\super-auto-pets-turtle-v3.gil`
  - 体积与哈希：`3,252,811 B`（`3,176.6 KB`），SHA-256 `657323d7b326544144f880a6d5983e4a88be443e67bb611a1dfb18365196d3ce`（`sha256sum --strict -c SHA256SUMS` 3/3 `OK`）
  - 结构与回读：`849/850` 控件（`maxChildren=41/48`）、4 脚本合计 `579,556 B`（`turtle_art_pkg` `168,481 B`、`turtle_engine_pkg` `306,539 B`、`turtle_client_pkg` `88,233 B`、`auto_pets_turtle_v3` `16,303 B`）、5 服务端图 / 14 信号 / 8 变量、`scene_check_client` `0 errors / 0 problems`、双 Lua 回读一致通过（`TURTLE_READBACK_OK modules=25 client=13 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106 outcome=loss events=14 endMs=1980`）。
- **同包 Beyond Simulator 全端三模式 + 原生 6 动作商店微动效动态复验**：
  - `verify-turtle-v4-sim.mjs --gil` 刷新 `docs/evidence/v4-sim-3modes-receipt.json` 与 10 张双分辨率 PNG（`ok=true`，0 异常 / 0 截断 / 0 重叠 / 0 资源警告，Arena + 1v1 + 8 人房双客户端信号闭环全通过）。
  - `capture-sim-shop-juice.mjs --gil` 刷新 `docs/evidence/sim-shop-juice/sim-shop-juice-receipt.json`、`shop-juice-showcase.gif`（81 帧）及 6 组动作长条图/GIF（`buy`/`freeze`/`reroll`/`feed`/`swap`/`sell`，末帧复位误差全落于 `EPS_SCALE=0.001 / EPS_ROT=0.05°` 内）。
- **全量双运行时回归门禁**：
  - `sh scripts/check-turtle.sh`（全量 **64 种子**双 Lua 逐字节一致 + **22 套** `tests/turtle/*.lua` × 2 运行时 + `juice-runtime.lua` + 4 套 Node 20/20 + `v2.0.0` 冻结树校验）→ **`SAP_TURTLE_RESULT=passed`**。
  - `sh scripts/check-rules.sh`（于洁净 `6e0c0f0` worktree 实跑，含 `backlog doctor`、`design-contract`、`product-release` 9/9 及全部 15 套 `tests/*.lua` × Lua 5.4/5.3）→ **`SAP_RULES_RESULT=passed`**；工作区 `*.gil` 数量为 **`0`**。
  - 最终总账本 [`docs/evidence/v4-final-delivery-summary.md`](v4-final-delivery-summary.md) 已同步更新完毕，等待主控收口提交与推送。

## Wave 5：最终独游级抛光轮（Owner 真机 10 项痛点全闭环）与单一权威冻结发布（已完成）
- **冻结源码提交（Commit A）**：`6986c8d0c626e1dfdcde4209d4def6f20417b1e7`（`6986c8d`）— 零改动 `docs/design/revisions/v2.0.0/`、`platform/product-release.json`、`platform/game-native.mjs`、`platform/game_lobby.ts`、`platform/m1-ui.mjs`、`platform/m3-room-ui.mjs`，工作区 0 个 `.gil`。
- **10 项 Owner 真机试玩痛点全闭环**：
  1. 真机 `AP_GameLobby` 入口脚本直通信号传输、心跳重试、`EnableUpdate(true)`/`xpcall` 与 `Color.FromRGBA` 兼容修复（[`final-polish-code-pace-audit.md`](final-polish-code-pace-audit.md)）。
  2. 全量 106 项 3/4 双眼去“独眼怪”与暗脸提亮重制 + `PortraitPool 11×35L + 2×24L` Best-Fit 槽位池（`maxChildren=37/48`，0% 截断瞎眼，[`final-polish-visual-audit.md`](final-polish-visual-audit.md)）。
  3. 舒适 1× 战斗节奏（`pace="comfortable"`，首撞 `battleFramesToClash=119`）。
  4. 服务端原生 BGM `10006`《畅舒的行歌》+ `AP_AudioBgm` 信号 + `AP_BgmState` 变量 + FFT 听感校验温暖 2-voice SFX 音效池 + 3 态音频开关（[`final-polish-audio-bgm-audit.md`](final-polish-audio-bgm-audit.md)）。
  5. 全站统一暖木/羊皮纸绘本 UI 视觉去缝合升级。
  6. 琥珀攻击拳套 `110018` 与金色星币 `105077` 图标体系。
  7. 结算图形化皇冠、5 颗红心与回合沙漏徽章。
  8. 大厅 `退出游戏` 引导弹窗与隐藏无效 `暂无对局` 按钮。
  9. 对局内 `大厅` 暂停确认弹窗与安全无损 `继续对局` 恢复。
  10. 衍生召唤物/食物/装备关键词新手提示条（含鸽子 `面包屑`）。
- **独立隔离盲审终裁**：Isolated Visual & Release Blind Reviewer 正式签发 **`9.5 / 10`（`APPROVE_FOR_FINAL_FREEZE`，零阻塞/零抛光缺陷）**。
- **单一权威最终冻结 GIL（`MILIASTRA_ALLOW_LIVE_WRITE=0`，临时 `turtle-v4-rc` 已清除）**：
  - 产物路径：`F:\super auto pets\.tools\sim-scratch\turtle-v4-final-6986c8d\super-auto-pets-turtle-v3.gil`
  - 体积与哈希：`3,285,323 B`（`3,208.3 KB / 3.13 MB ≤ 4 MiB`），SHA-256 `c493121d64624f9586998056f2e8c888909c768e9fbbf589716dfdb0e676b620`（`sha256sum --strict -c SHA256SUMS` 3/3 `OK`）。
  - 结构与回读：`849/850` 控件（`maxChildren=37/48`）、4 脚本合计 `606,345 B`（`turtle_art_pkg` `167,517 B`、`turtle_engine_pkg` `317,840 B`、`turtle_client_pkg` `100,495 B`、`auto_pets_turtle_v3` `20,493 B`）、5 服务端图（全 `<3000`）/ 15 信号（含 `AP_AudioBgm`）/ 9 变量、`scene_check_client` **0 errors / 0 warnings**、双 Lua 5.3.6 & 5.4.6 回读逐字节一致。
- **同包全量验证通过**：
  - `verify-turtle-v4-sim.mjs --gil`：12 张实拍图 0 异常 / 0 截断 / 0 重叠 / 0 警告，三模式 + 暂停/退出弹窗 + 3 态音频 + `AP_AudioBgm` + 未同步重试全 `PASS`。
  - `capture-sim-shop-juice.mjs --gil`：81 帧总集锦（`1,369,726 B`）与 6 动作微动效全部 `PASS`。
  - `bash scripts/check-turtle.sh`（全量 64 种子 + 22×2=44 套 Lua + 20/20 Node）→ **`SAP_TURTLE_RESULT=passed`**。
  - `bash scripts/check-rules.sh`（洁净冻结树与文档提交 HEAD）→ **`SAP_RULES_RESULT=passed`**。

## Wave 6：成熟独立游戏终版冻结发布（Owner 亲选 12 项 SFX / 自启 BGM / 全局图形与确认统一 / 3 模式轻量引导，已完成）
- **冻结源码提交（Commit A）**：`b06e5dc3181c5011f9c69e4594b43d84ced70d3e`（`b06e5dc`）— 零改动 `docs/design/revisions/v2.0.0/`、`platform/product-release.json`、`platform/game-native.mjs`、`platform/game_lobby.ts`、`platform/m1-ui.mjs`、`platform/m3-room-ui.mjs`，工作区 0 个 `.gil`。
- **5 项成熟独游级终版升级**：
  1. **Owner 亲选 12 项精确 SFX 实装**：全面采用 Owner 试听工作台（`audio-picker` 保留未删）最终选定的 12 项原生音频 ID：`50884, 10034, 50899, 50017, 50871, 50222, 40113, 50867, 40320, 50622, 50920, 50055`。
  2. **服务端入场自动启动 BGM `10006`《畅舒的行歌》**：`_GSTS_AP_GameLobby`（`193n/281w`）通过 `whenEntityIsCreated` + `AP_BGM_BOOT`（`[2, 5, 10]`，音量 `70n` + `startPausePlayerBackgroundMusic(player, true)`）实现进场自启与 `AP_AudioBgm` 同步。
  3. **全局图形化统一**：TopHud 回合沙漏 `103139` + `第N轮`；商店提示与图鉴详情采用分阶着色 `★N` 徽章 + 金色星币 `105077`；攻击拳套放大至 `44×44` `#DE7A14` 与生命红心 `1:1` 视觉平衡。
  4. **100% 全局统一 `返回大厅` 确认弹窗**：商店、战斗、中局结算与终局结算全部收口至统一确认模态框（三模式 `pauseLobbyConfirmVerified` & `settlementLobbyConfirmVerified` 全项 `PASS`）。
  5. **Steam 原版风格轻量三模式新手引导（0 额外控件）**：每模式首次入场 3 行核心目标卡片（`sim-mode-intro-1600x900.png`）+ 不阻塞操作的第 1 轮商店轻提示，总控件降至 `847/850`。
- **独立隔离视觉与代码盲审终裁**：Isolated Visual & Code Blind Reviewer 签发 **`9.6 / 10`（`APPROVE_FOR_FINAL_FREEZE`，零阻塞问题）**。
- **单一权威最终冻结 GIL（`MILIASTRA_ALLOW_LIVE_WRITE=0`，临时 `turtle-v4-p9-rc` 已清除）**：
  - 产物路径：`F:\super auto pets\.tools\sim-scratch\turtle-v4-final-b06e5dc\super-auto-pets-turtle-v3.gil`
  - 体积与哈希：`3,295,913 B`（`3,218.7 KB / 3.14 MB ≤ 4 MiB`），SHA-256 `fa53e6779c58cfd0b70277ca4535645b6f962084cba521a3ef39d236daec42f5`（`sha256sum --strict -c SHA256SUMS` 3/3 `OK`）。
  - 结构与回读：`847/850` 控件（`maxChildren=41/48`）、4 脚本合计 `611,504 B`（`turtle_art_pkg` `167,517 B`、`turtle_engine_pkg` `318,126 B`、`turtle_client_pkg` `104,990 B`、`auto_pets_turtle_v3` `20,871 B`）、5 服务端图（全 `<3000`）/ 15 信号 / 9 变量、`scene_check_client` **0 errors / 0 warnings**、双 Lua 5.3.6 & 5.4.6 回读逐字节一致。
- **同包全量验证通过**：
  - `verify-turtle-v4-sim.mjs --gil`：13 张实拍图（新增 `sim-mode-intro-1600x900.png`）0 异常 / 0 截断 / 0 重叠 / 0 警告，三模式（含 `modeIntroOnceVerified`、`graphicalTierCoinHourglassVerified`、`settlementLobbyConfirmVerified`、`pauseLobbyConfirmVerified`、`threeStateAudioAndBgmSignalVerified`）全 `PASS`。
  - `capture-sim-shop-juice.mjs --gil`：81 帧总集锦（`1,177,961 B`）与 6 动作微动效全部 `PASS`。
  - `bash scripts/check-turtle.sh`（全量 64 种子 + 22×2=44 套 Lua 含 `test_client_state.lua` 10/10 & `test_online_bridge.lua` 13/13 + 20/20 Node）→ **`SAP_TURTLE_RESULT=passed`**。
  - `bash scripts/check-rules.sh`（洁净提交 HEAD）→ **`SAP_RULES_RESULT=passed`**。

## Wave 6.1（P10）：千星官方 `AP_StageExit` → `f.settleStage()` 退出关卡直连与最终冻结发布（已完成）
- **冻结源码提交（Commit A）**：`49aab93d83a127ae7e6efa94f778e46dd240e858`（`49aab93`）— 零改动 `docs/design/revisions/v2.0.0/`、`platform/product-release.json`、`platform/game-native.mjs`、`platform/game_lobby.ts`、`platform/m1-ui.mjs`、`platform/m3-room-ui.mjs`，工作区 0 个 `.gil`。
- **官方退出关卡接口闭环（0 额外控件，全部修改 Lua 文件严格 `≤ 400` 行）**：
  - 服务端 `_GSTS_AP_GameLobby`（`210n / 317w`，`platform/turtle_online_graphs.mjs`）新增第 16 信号 `AP_StageExit`（0 参数）及监听逻辑：当在场玩家 `> 1n` 时安全阻断（`AUTO_PETS_EXIT blocked_multiplayer`）防误炸多人房；单人场景（`≤ 1n`）校验信号来源后停止 BGM、设置 `SettlementStatus.Undefined` 并调用官方 `f.settleStage()`。
  - 客户端 `turtle_online_bridge.lua`（399 行）、`turtle_ui_online.lua`（224 行）、`turtle_ui.lua`（399 行）与 `turtle_ui_overlays.lua`（375 行）完成全链路直连：单人场景展示双按钮确认弹窗（绿色 `留在这里` + 赭红 `确认退出` → 发送 `AP_StageExit`）；多人场景（`present > 1`）保持单按钮 `知道了` ESC/左上角菜单安全引导。
- **单一权威最终冻结 GIL（`MILIASTRA_ALLOW_LIVE_WRITE=0`，Owner `audio-picker` 完整保留）**：
  - 产物路径：`F:\super auto pets\.tools\sim-scratch\turtle-v4-final-49aab93\super-auto-pets-turtle-v3.gil`
  - 体积与哈希：`3,301,112 B`（`3,223.7 KB / 3.15 MB ≤ 4 MiB`），SHA-256 `9cf1a11a5d9b9290f0b209a574152f58643c9db4877bc2b740db3e4c30ac9234`（`sha256sum --strict -c SHA256SUMS` 3/3 `OK`）。
  - 结构与回读：`847/850` 控件（`maxChildren=41/48`）、4 脚本合计 `613,124 B`（`turtle_art_pkg` `167,517 B`、`turtle_engine_pkg` `318,360 B`、`turtle_client_pkg` `106,016 B`、`auto_pets_turtle_v3` `21,231 B`）、5 服务端图（全 `<3000`）/ **16 信号**（含 `AP_StageExit`）/ 9 变量、`scene_check_client` **0 errors / 0 warnings**、双 Lua 5.3.6 & 5.4.6 回读逐字节一致。
- **同包全量验证通过**：
  - `verify-turtle-v4-sim.mjs --gil`：13 张实拍图 0 异常 / 0 截断 / 0 重叠 / 0 警告，新增 `exitStageSignalVerified`（单人确认发送 `AP_StageExit`）与 `multiplayerExitSafeGuardVerified`（多人隐藏确认按钮且零发送）全 `PASS`。
  - `capture-sim-shop-juice.mjs --gil`：81 帧总集锦（`1,177,961 B`）与 6 动作微动效全部 `PASS`。
  - `bash scripts/check-turtle.sh`（全量 64 种子 + 22×2=44 套 Lua 含 `test_online_bridge.lua` 13/13 含 `request_exit_stage` 断言 + 20/20 Node）→ **`SAP_TURTLE_RESULT=passed`**。
  - `bash scripts/check-rules.sh`（洁净提交 HEAD）→ **`SAP_RULES_RESULT=passed`**。
