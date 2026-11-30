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
