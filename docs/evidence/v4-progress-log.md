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

## Gate 2：黄金样板实现与独立盲审（进行中）
- 并行启动 T04（5 代表动物 + 1 食物 + 1 装备高精 2D 样板）、T03（原生千星 GIL 商店/战斗/大厅黄金界面落地与 Beyond Simulator 收敛）、T05（Game Feel 打击感/顿帧/音频白名单映射与 4 段真实动态 GIF/连续帧证据）。
