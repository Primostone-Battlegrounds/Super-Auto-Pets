# T03 · Gate 2 原生千星 UI 黄金样板工程与纯 2D Dream-Loop 收敛报告

> **角色**：T03 · 原生千星 UI 黄金样板工程师（Gate 2）  
> **视觉基线**：Gate 1 冻结方案 **Direction B（暖木绘本手作风）+ 方案 A（深描边金盾攻/绯红心血徽章）+ 方案 C（暖白贴纸外描边）**  
> **安全红线**：全程 `MILIASTRA_ALLOW_LIVE_WRITE=0`，测试 `.gil` 仅生成于隔离临时目录 `F:\super auto pets\.tools\sim-scratch`

---

## 1. 最终交付工程指标与硬红线核验

| 核验维度 | Gate 1 冻结红线 | 实测最终结果 | 判定 |
| --- | ---: | ---: | :---: |
| **单界面总控件数**（`AutoPetsTurtleV3`） | `<= 850`（官方上限 `1,000`） | **`843`**（余量 `157`） | PASS |
| **单容器直属子控件数** | `<= 48`（MCP 上限 `60`） | **`41`**（Tier-C `40L + 1 FlashOverlay`） | PASS |
| **共享 13 槽分层肖像池** | `5×40L + 5×32L + 3×24L + 13 FlashOverlay` | **`432L + 13 FlashOverlay`（跨 5 屏复用定位）** | PASS |
| **GIL 整包体积** | `<= 4.0 MB`（官方上限 `20 MB`） | **`1,111.3 KB`（`1.09 MB`，占 20MB 的 `5.4%`）** | PASS |
| **多脚本原生 `require()` 拆分** | 单文件 `<= 320 KB`，总量 `<= 800 KB` | **4 脚本合计 `472,541 B`**：<br>- `turtle_art_pkg`: `167,481 B`<br>- `turtle_engine_pkg`: `239,782 B`<br>- `turtle_client_pkg`: `50,191 B`<br>- `auto_pets_turtle_v3`（仅此入口挂根容器）: `15,087 B` | PASS |
| **MCP `scene_check_client`** | `0 errors / 0 warnings` | **`0 errors / 0 warnings`** | PASS |
| **`offPhoneCanvas` 检查** | `undefined`（零越界） | **`undefined`**（`1280×720` 安全基准 + PC `1600×900` `1.25×` 全出血） | PASS |
| **双 Lua 5.3 / 5.4 GIL 回读** | 25 核心 + 10 客户端模块 + 106 项全通 | **`Lua 5.3.6` 与 `Lua 5.4.6` 输出逐字节一致**（`106` 图鉴项、`<= 40` 层） | PASS |
| **Beyond Simulator 实绘验收** | 0 运行异常、0 截断文本、0 按钮重叠、0 资源警告 | **8 张高清实绘 PNG 全部通过**（`0 errors`, `0 clipped texts`, `0 button overlaps`, `0 asset warnings`） | PASS |

---

## 2. 纯 2D Dream-Loop 三轮实绘收敛记录（目标图 → 原生 GIL → Simulator 实绘 → 肉眼核对 → 精修）

### Round 1（首版全量跑通与问题诊断）
- **实绘产物**：`sim-lobby/shop/battle/settlement/petpedia` 覆盖 `1600×900` 与 `1280×720` 共 8 张 PNG（`843` 控件，首轮即达 0 异常 / 0 截断 / 0 重叠）。
- **逐图 `read_file` 对照 `docs/design/targets/dir-b-*.png` 发现的 8 项视觉落差**：
  1. **缺字豆腐块（`□`）**：模拟器字体缺失 `➔ ⬅ ◀ ▶ ⏸ ⏭ ✕ ▾ ▸`，在商店路牌、战斗播控条、图鉴关闭/翻页/阶数筛上显示为空框。
  2. **战斗顶栏碰撞**：`TopHud/RoundBg`（`x=-206`）与居中 `BattleFront/PlayBg`（左沿 `-218`）发生半重叠。
  3. **战斗敌方样式不统一**：敌方复用 `Offer` 的 `TopLeft`（白底左偏）与 `OfferFrame`（方木框），未对齐己方居中深木 `Lv` 胶囊与柔和椭圆足影。
  4. **商店草坪站台纹理瑕疵**：`107174` 右侧自带蓝点图案，作为草地石台显突兀；`107089` 为直角硬边木板，使大厅标题牌与出售/回看按钮显生硬。
  5. **大图未启 9-Slice `Stretch`**：结算主卡与图鉴书本拉大后边缘发软。
  6. **天空地平线硬接缝**：`SkyHorizon` 透明度 `0.72` 与基色天空形成横向切线。
  7. **商店演示态金币归零**：买 3 宠 + 刷新后金币为 `0`，导致 `刷新·1金` 置灰且灰底黑字对比偏低。
  8. **战斗截帧停在技能前摇**：未展示前排冲撞星芒与伤害飘字。

### Round 2（结构与材质跃迁）
- **定点精修**：
  1. 全面替换全部缺字图标为稳定字符/中文（`出战前排 >>`、`<< 商店 · 1阶`、`< 上步`、`暂停`、`下步 >`、`跳过 >>`、`关闭`、`全阶`、`< 上一页`、`下一页 >`），彻底清零豆腐块。
  2. 战斗阶段将 `TopHud/RoundBg` 与 `RoundVal` 动态移至左上角 `x = -542`，与居中播控条彻底分离。
  3. 战斗阶段将敌方 `TopLeft` 居中（`x=0, y=66, w=98`）并统一为深胡桃木底 + 暖金字，同时将双方足影切为柔和圆盘 `100002`（商店石台同改干净灰米椭圆）。
  4. 按钮与标题板统一替换直角 `107089` 为带圆角倒角的 `107370` 染色板，并在 `OnStart()` 中统一设置 `Enum.ImageType.Stretch` 启用锐利 9-Slice 边角；加大攻血金盾/红心尺寸与 18px 粗描边字。
  5. 柔和化天空地平过渡（`#BCEBF7`, `opacity: 0.42`），大厅底部三胶囊提亮为暖焦糖木 `#7C4826` 以区分底栏。
  6. 优化商店演示流（买 2 宠 + 刷新留 3 金，展现亮蜜金 `刷新·1金` + 冻结马 + 选中鸽子技能卡）与禁用态亮字对比。
- **Round 2 复查发现的最后 3 处细微打磨点**：
  1. `107370` 贴图自带轻微浅青底色，用于结算卡、图鉴书、悬浮提示卡时整体偏淡薄荷绿，不如 `107102` 暖羊皮纸温润。
  2. 战斗 `-1` 飘字底沿轻触 `Lv1 ○○` 上沿，且截帧尚在蚊子狙击而非前排碰撞星芒帧。
  3. 结算界面 2 只幸存宠在展示绿框内略偏左，未按实际数量对称居中。

### Round 3（终版 Steam 成品级收口）
- **定点精修**：
  1. 将 `SettlementBase/CardPaper`、`PetpediaBase/BookPaper`、`PetpediaBase/Card1..6`、`ShopFront/Tooltip/Paper`、`BattleFront/EventBg` 切回启用 9-Slice `Stretch` 后的 **`107102` 暖羊皮纸**——兼具锐利圆角与温润奶油纸色！
  2. 将战斗飘字 `Pop1..Pop4` 抬高 `+20px`（`+24` 偏移），彻底拉开与 `Lv` 胶囊的呼吸间距；模拟器截帧等待真正前排冲撞星芒 `ImpactOuter` 触发瞬间。
  3. 结算幸存阵容改用对称公式 `slot_x = (i - (n + 1) / 2) * 124`，1–5 只幸存动物永远严格视觉居中。
- **Round 3 `read_file` 终审结论**：
  - 全部 8 张实绘 PNG（`1600×900` & `1280×720`）达成**零豆腐块、零截断、零重叠、零杂点、暖白贴纸动物轮廓清晰跳脱、金盾红心攻血一目了然、双生态分屏冲撞星芒与 `-1`/`-2` 飘字张力拉满**。

---

## 3. 顺手闭环的 T06 审计体验修复清单

1. **`platform/turtle_ui_common.lua`**：
   - `FOOD_TAG` 逐项对齐 `src/autopets/turtle/foods.lua` 真实数值（`meat_bone = "+3攻"`、`canned_food = "商店+1/+1"`、`bread_crumbs = "+1攻"`、`chocolate_milk` 三档 `+1/+2/+3攻`，补全 `cake = "售+1金"`、`bread = "开战+1/+1"`）。
   - `PERK_SHORT` 键名 100% 对齐真实 11 项装备 ID（`honey`, `meat_bone`, `cake`, `garlic`, `bread`, `chili`, `melon`, `mushroom`, `steak`, `peanut`, `coconut`）。
2. **`platform/turtle_ui_shop.lua` & `platform/turtle_ui.lua`**：
   - 新增 `BtnFoodNext` 翻页槽支持展示与操作 `foods[3+]` 衍生食物（如蠕虫苹果/鸽子面包屑）；多升级奖励显示 `奖励×N · 3金`。
   - `ToastBar` 引入 `4.0s` 反馈 TTL，到期自动回落显示 `beginner_tip`；1v1 等待态显示等待对手横幅并置灰出战按钮。
   - 结算主按钮接入八人房淘汰后 `fast_forward_room()`（`快进终局`）。
3. **`platform/turtle_ui_overlays.lua`**：
   - 图鉴宠物页新增 `BtnTierFilter`（`全阶 / 1阶..6阶` 循环筛选），直接对接 `turtle_petpedia`。
4. **`platform/turtle_ui_battle.lua`**：
   - 父容器 `set_pose` 已完整传递 `pose.rotZ`（冲撞/受击/阵亡倾角即时生效）。

---

## 4. 全部最终黄金实绘 PNG 产物清单

- `docs/evidence/golden-ui/sim-lobby-1600x900.png`
- `docs/evidence/golden-ui/sim-lobby-1280x720.png`
- `docs/evidence/golden-ui/sim-shop-1600x900.png`
- `docs/evidence/golden-ui/sim-shop-1280x720.png`
- `docs/evidence/golden-ui/sim-battle-1600x900.png`
- `docs/evidence/golden-ui/sim-battle-1280x720.png`
- `docs/evidence/golden-ui/sim-settlement-1600x900.png`
- `docs/evidence/golden-ui/sim-petpedia-1600x900.png`
