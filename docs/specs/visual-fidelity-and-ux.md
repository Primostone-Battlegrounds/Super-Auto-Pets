# 《小动物自走棋》视觉保真与交互体验 Living Spec（SPDD）

> **生效设计基线**：[`v3.0.0`](../design/revisions/v3.0.0/SPECIFICATION.md)（见 [`docs/design/manifest.json`](../design/manifest.json)） · **设计总纲**：[`DESIGN.md`](../../DESIGN.md) · **验证证据**：[`docs/evidence/visual-breakthrough-verification.md`](../evidence/visual-breakthrough-verification.md)
> **适用范围**：Turtle Pack v4 原生千星 UI（[`platform/turtle_layout.mjs`](../../platform/turtle_layout.mjs)、[`platform/turtle_theme.mjs`](../../platform/turtle_theme.mjs)、`platform/turtle_ui*.lua`、[`platform/turtle_petpedia.lua`](../../platform/turtle_petpedia.lua) 与 [`src/autopets/juice.lua`](../../src/autopets/juice.lua)）。
> **定位**：沉淀 Wave 1（`TASK-64`）、Wave 2（`TASK-65`）与 Wave 3（`TASK-66`）已稳定落地的 8 项视觉与交互契约，作为后续迭代与回归的长期权威规范。

---

## 1. 全局图形化信息体系与结构化实体预览

- **全局语义图标 SSOT**（[`platform/turtle_theme.mjs`](../../platform/turtle_theme.mjs) `IMG` 与 [`platform/turtle_ui_common.lua`](../../platform/turtle_ui_common.lua) `M.ICON_ID`）：
  - 攻击力：`110018`（拳头）；生命值：`103102`（描边红心）与 `100186`（可着色灰心，经 `common.apply_heart_sprite(node, filled)` 统一控制）；金币：`105077`（免费显示 `免费`，禁用 `0 金币`）；阶位星标：`100188`；回合沙漏：`103139`；胜场奖杯：`105115`；排名皇冠：`102024`；冰冻：`105020`（3D 冰块）/ `105274` & `102004`（雪花状态图标）；准星：`106026`。
  - 攻血与增益文本统一经 `turtle_petpedia.normalize_stat_text` 与 `strip_leading_trigger`（`turtle_ui_common.lua` 单一代理，零重复正则）规范为「攻在前、命在后」，清除 `Tier N` 与重复触发前缀。
- **结构化 `tip.preview` 与 44 层实体预览**：
  - [`platform/turtle_petpedia.lua`](../../platform/turtle_petpedia.lua) 为全目录 106 项（60 普通动物 + 1 稀有 `sloth` + 7 召唤物 + 27 食物 + 11 装备）生成结构化 `tip.preview`：覆盖 7 种召唤宠精确等级/实时公式、3 种衍生食物宠、4 种装备宠、9 种装备食物，以及动态鹦鹉（复制前排能力）与已持装备动物。
  - `ShopFront/Tooltip` 拥有独立 44 层 `PreviewPortrait` 容器（独立于 13 槽共享 `PortraitPool`），满编 13/13 商店（5 队 + 5 宠 + 2 食物 + 1 奖励）展开浮层预览时零截断、零丢图、零抢占池槽。
  - **全局语义图标全入口覆盖（长期产品规范）**：商店、战斗、浮层预览和图鉴的基础攻血数值统一采用攻击拳头 `110018`、生命爱心 `103102` 和「攻前血后」顺序。图鉴详情按宠物、食物及装备、特殊单位显示各自适用的属性与效果。普通宠物同时显示三级技能。食物和装备只显示适用的费用、阶位及效果。
  - **单人图鉴**：左栏使用描边圆角按钮，深蓝为常态，橙色为选中态。导航、列表标题和详情共用商店的一至六点骰面。导航在骰面下方依次标明第 1、3、5、7、9、11 轮起解锁，技能触发条件使用圆角标签。每阶两行共十只商店宠物，复用全局共享立绘池。下排五个轻量食物槽承载本阶商店食物和孤立装备，关联装备在对应食物详情中展示，衍生食物在来源宠物详情中可查。「召唤与特殊」显示七只召唤物与树懒。未使用的槽位同时隐藏并停用输入。切回其他页面时完整复位共享控件的位置、显隐和热区。
  - 启用图形化预览时，正文隐藏冗余 `注：…` 解释长文，仅保留核心技能与动态提示。
  - **共享 Tooltip 确定性 CJK 换行与边界钳制**：[`platform/turtle_ui_shop_tooltip.lua`](../../platform/turtle_ui_shop_tooltip.lua) 统一负责 `Body`（`280px @ 16px`，显式换行上限 `15.8` 全角列、行高 `23px + 10px`）与 `PreviewDesc`（`210–212px @ 14px`，显式换行上限 `12.5` 全角列、行高 `21px + 10px`；单人图鉴预览同口径自适应高度）的确定性断行、数字/数值原子串保护（`+1`、`12/12`、`Lv1`、`★1`、`攻+1`、`命+2` 等不劈开）与中文避头尾标点，避免官服 Unity 文本组件按 ASCII 空格二次折行造成截断。常规卡片保持 `300px` 固定宽，按目标/内容/几何签名缓存避免每帧重复测量刷新；`1280×720` 下超出队伍下方净空的极端多行组合自动回落至右侧安全停靠区，零 `no room`、零屏外溢出且不遮挡底部 Coach Toast。

---

## 2. 统一单贴图 3D 立体按钮系统

> [v4.0.0 隔离候选](../design/revisions/v4.0.0/SPECIFICATION.md)逐条覆盖此节中主操作及通用操作钮的旧绿、青、金底板样式，以及 `107370` 作为通用干净白板的旧映射。新版按钮材质及首页退出按 [Owner 文字参照](../design/references/v4.0.0/owner-home-target-text.md)。`107370` 含花角和浅青圆心，`107268` 含装饰。其他语义色、九宫格安全约束及按钮状态契约仍适用。

- **原生 9-slice / 3-slice 立体底板取代 `Lip + Bg` 双板与扁平色块**：
  - 主绿 CTA：`107360`（`btnGreen`）/ 横幅绿 `107151`（`btnGreenBanner`）
  - 金琥珀高光 / 教练引导 / 冠军：`107268`（`btnGold`）
  - 青蓝 / 冰蓝 / 深蓝（刷新、冻结/解冻、锦标赛等）：`107175`（`btnTeal`）/ `107176`（`btnBlue`）/ `107178`（`btnDeepBlue`）
  - 暖象牙实用钮：`107315`（`btnIvory`）/ `107251`（`btnIvoryRect`）
  - 危险/出售深红：`107341`（`btnCrimson`）/ `107181`（`btnRedRect`）
  - 暖羊皮纸与原木底座：`107102` / `107103` / `107104`（`parchment*`）、`107089`（`woodPlate`）、`107370`（`whitePlate`）
- **`STRETCH_PLATES` 同步与安全约束**：
  - 全部静态 9-slice 节点登记于 `common.STRETCH_PLATES`，启动时由 `common.apply_9slice_plates(stage)` 设置 `Enum.ImageType.Stretch`；动态换板一律经 `common.set_plate_image(node, image_id, color)`，内置 `id == 100001 or id > 100006` 守卫（严禁对基础图元 `100002..100006` 写 `.imageType`）。
- **按压与禁用态**：
  - 所有操作钮具备统一悬停/按压缩放反馈与高对比禁用态（`C.plate_dis` `#A09A92` α=255 + `C.btn_dis_ink` `#DCD6CC`），禁用态文本清晰可辨且与活跃态区分明显。
  - `ShopFront/ToastBg` 采用暖羊皮纸圆角 9-slice 胶囊，`ToastBar` 保持双行防裁切高度（`54–58px`）；`BtnCoachSkip` 在商店态零新增控件复用空闲 `Stage/ModalScrim` 呈现原生 3D 暖象牙底板（`107315`）。

---

## 3. 牧场大厅/商店与三生态战斗场景基准

> [v4.0.0 隔离候选](../design/revisions/v4.0.0/SPECIFICATION.md)覆盖此节的旧稀疏云山轮廓、锯齿草边与原木操作底座，以及战斗右半屏三生态分割。候选采用连续牧场云山森林及自然土路，并按新背景几何验证震屏过扫。战斗按钮标签约 `13px`，作为下文通用 `16px` 下限的角色级例外，需通过原生回读和运行验证。

- **牧场晴空与商店层级（`SceneBg`）**：
  - 天空渐变 `SkyGrad`（`106096`，`#D8F5FF` α=0.72，`rotation: 180`）+ 暖阳 `SunCore`（`106025`）+ 蓬松双云 `CloudL`/`CloudR`（`105102`/`105101`）+ 远山 `MtnFarL`（`105137`）+ 滚动丘陵 `HillFarL`（`100002`）+ 牧场草坪 `MeadowBase`（`#78C257`）。
  - 草地与暖沙台面交界铺设锯齿草边 `ShopGrassFringeL/R`（`105137`，`#8FD668`）；底部铺设 9-slice 原木操作底座 `WoodShelfBg/DockSurface`（`107089`，`#F2DFC4`）；双侧前景野花 `FgFlower`/`FgFlowerR`（`105174`/`105175`）于大厅与战斗边缘构图。
- **战斗右半屏三生态轮换（`BattleRightBg` & `apply_battle_biome`）**：
  - 按回合模 3 零逐帧写入（`last_biome_by_stage` 缓存）切换三套和谐生态，均配备独立 `BiomeSkyGrad`（α=115/255 ≈ 0.45）与柔化中缝 `BiomeSeam`（`106091`）：
    1. **Dusk Terracotta Canyon（赤陶暮峡，第 1/4/7…轮）**：天空 `#C4806B` + 渐变 `#FFE2C2`，岩峰 `#A6624D`/`#965440`，地面 `#D09976`，巨石 `105071`。
    2. **Twilight Pine Valley（暮色松谷，第 2/5/8…轮）**：天空 `#6D93B0` + 渐变 `#C8E4F8`，远峰 `#53768C`/`#47687D`，地面 `#7AA384`，松树 `105098`。
    3. **Amethyst Storybook Cavern（紫晶绘本洞窟，第 3/6/9…轮）**：天空 `#7A6B99` + 渐变 `#CFC2EB`，岩峰 `#635482`/`#574875`，地面 `#9B8CB3`，巨石 `105071`。
- **震屏过扫与手机安全区**：
  - `ensure_shake_overscan(stage)` 在首次进入战斗时将 `HillFarL`、`MeadowBase` 与 `BattleRightBg` 外缘扩展 `+36px`（保持 `x=0` 中缝与 `y=144` 地平线不变，`+0` 控件），杜绝 `±16px` 强震屏边缘漏缝。
  - 静态布局全部锚点在 `1600×900`（PC）与 `1280×720`（手机）画布下满足 `offPhoneCanvas === undefined`、零热区重叠、最小字号 `>= 16px` 与 `textHeight(f, lines) = ceil(1.5 * f * lines) + 10`。

---

## 4. 原版出售与冰冻语义契约

- **单一显式上下文操作钮 `ShopFront/BtnCtxAction`**：
  - 选中己方队伍宠物时：**隐藏** `Tooltip` 右上角重复出售金币图标与数值（`tip.kind == "team"` 不渲染 `TipCoinIcon`/`TipCoinVal`），底部 `BtnCtxAction` 切为深红 `107341` + 金币图标 `105077` + `出售 +N`（含猪等卖出加成实时估值），作为唯一显式出售 CTA；同时支持拖拽队伍宠物至该按钮区出售。
  - 选中可冻结商品（商店宠物、食物或本地奖励位）时：`BtnCtxAction` 切为冰蓝 `107176`（未冻结：`105274` + `冻结`）或深蓝 `107178`（已冻结：`102004` + `解冻`）；支持拖拽至按钮区冻结/解冻。
  - 无选中对象时：`BtnCtxAction` 严格隐藏且禁用点击热区。
- **3D 冰块包裹与战斗装备图标对称隔离**：
  - 冻结的商店宠物与食物以半透明 3D 多面冰块 `105020`（`C.ice_cube_tint` `#CBEFFF` α=185）直接覆盖商品对象。
  - 战斗阶段敌方单位肩侧单控件食物装备图标零新增控件复用空闲的 `OfferFront/Offer{1..5}/FreezeIcon`；切回商店或进入战斗时分别重置图片 ID、位置、尺寸、色值与缩放，确保商店冰块与战斗装备图标 100% 隔离、零串色串图。

---

## 5. 原版风格食物投喂瞄准契约

- **零新增控件复用空闲 `BattleFront` 图像池（15 节点）**：
  - [`platform/turtle_ui_common.lua`](../../platform/turtle_ui_common.lua) 提供状态机 `set_battle_front_mode(stage, "shop_aim" | "battle" | "off")` 与脏标记 `bf_aim_dirty`：
    - 5 个准星节点（`AIM_RETICLE_NAMES`：`SkillGlow1/2`、`ImpactOuter/Inner`、`ProjTrail`）承载 `IMG.reticle`（`106026`）。
    - 10 个抛物线圆点节点（`AIM_DOT_NAMES`：`ProjCore`、`Dust1/2`、`EnemyHeart/Win/RoundIcon`、`BtnPrev/Pause/Next/SkipIcon`）承载 `IMG.circle`（`100002`，严禁写 `.imageType`）。
    - 进入 `"shop_aim"` 时隐藏全部战斗顶底交互热区与文本，避免抢占商店点击；进入 `"battle"` 时若脏标记为真，一次性完整还原 15 个节点的原始精灵 ID、坐标、尺寸、色值、缩放、旋转与显隐，战斗逐帧零额外开销。
- **选中与拖拽瞄准表现**：
  - 选中可负担的单体指向食物（`not item.auto_target` 且金币足够）时，在所有合法己方目标宠物中心显示白色空心圆环（`#FFFFFF` α=255，`88×88`）。
  - 拖拽该食物时，食物立绘稳固留在原石台不随手指漂移；从食物石台中心到光标绘制 10 颗弧长均匀采样的白色二次贝塞尔抛物线圆点（拱高 `clamp(dist * 0.28, 70, 145)`，中段直径微增 `12..15px`）。
  - 悬停合法目标宠物时，弧线终点磁吸锁定至目标宠物中心，全部 10 颗圆点与目标准星同步切换为实心深黑 `#1E1814`（α=255），黑白圆环均为 88px，锁定圆环内沿带四枚短刻度，其余合法位保留不透明白圈。
- **单一权威判定与自动目标防误导**：
  - 瞄准合法性与投放落点严格共用 `turtle_ui.lua` `hit_test_drop` + `turtle_ui_shop.lua` `is_legal_drag_pad` 单一真源，零重复判定逻辑。
  - 随机/全队自动食物（沙拉、寿司、披萨、罐头等 `auto_target == true`）绝不渲染单体准星与单体瞄准弧；支持垂直上拖进入 `board`（`lx ∈ [-600, 440]`）平滑生效，且修复起手 `6px` 纵跳。

---

## 6. 战斗去日志与 1x 正常速度校准

- **战斗去机械日志、纯图形演出**：
  - `turtle_ui_battle.lua` `format_event_banner(bvm)` 彻底静默普通攻击、属性增益、技能发动、装备触发、战果结束等机械战报文本，交由冲锋动画、碰撞星芒、径向语义光晕、弹道/抛弧与无边框飘字承载。
  - `BattleFront/EventText` 仅保留新手观战引导（`vm.coach.active`）与真实系统提示（`system_prompt`），两者均为空时隐藏该文本框。
- **1x `comfortable` 节拍校准（[`src/autopets/juice.lua`](../../src/autopets/juice.lua)）**：
  - 对照 Steam/WebGL 原版 1x 节拍校准 `PACES.comfortable`：
    - 核心事件时长：`start = 520ms`、`attack = 780ms`（`windup 175 / lungeEnd 335 / hitstopEnd 445 / recoilEnd 565 / settleEnd 680`，`normalHitstopEnd = 405ms`）、`damage = 260ms`、`buff = 400ms`、`perk/shield = 340ms`、`summon = 480ms`、`faint = 440ms`、`skill/knock_out = 360ms`、`snipe = 460ms`、`swallow/transform = 340ms`、`result = 440ms`。
    - 移位与飘字：`shiftDur = 300ms`、`popupDur = 620ms`、`kbAtkDur / kbSlotDur = 520ms`；收尾等待压缩冗余留白至 `tailMs = 420ms`，空板终局保持 `emptyTailMs = 180ms`。
  - **时间推进与音频纪律（长期产品规范）**：战斗回放严格执行单次 `dt * speed` 乘法推进（1x / 2x / 3x 等比线性缩放）；**战斗打击感来自清晰瞬间反馈而非音效叠加堆砌**：保留既有清脆短促的碰撞主音 `impact` / `heavy_impact`（`40113`，总长 501ms / 有效发声 210ms），近战致死交锋不再于 70–110ms 后叠加冗长阵亡/受击叠音；`faint` 仅服务独立非近战阵亡与商店药丸并采用短促轻折音（`50945`，314ms），`splash` 改用柔和短闷击（`30004`，有效 300ms）取代 1400ms 长尾；`turtle_ui_common.lua` 2 声道自然尾音仲裁器在同一帧战斗批次内仅派发单条最高优语义打击音（`shield_break` > `shield_block` > `impact`），完整保留独立技能伤害、护盾、召唤等有效反馈，并在暂停、跳过、静音与切后台时立即停止活跃尾音；确定性战斗结算与 64 种子跨 Lua 5.3/5.4 回放结果完全不变。

---

## 7. 半透明遮罩对齐与 `ScrimHit` 点击拦截

- **全场景遮罩语义矩阵**：
  - 启用深色半透明遮罩：结算（`Settlement`）、图鉴（`Petpedia`）、设置（`Settings`）、确认弹窗（放弃本局/返回大厅/退出游戏）、玩法指引（`Guide`）、实时榜单（`Standings`）。
  - 禁用遮罩：`TeamNamePicker`（起名器）通过 `sync_backdrop(stage, ov, vm, true, false)` 隐藏 `Overlays/Scrim`，直接浮于明亮牧场实景之上。
  - 杜绝双重叠加：在 `settlement` 或 `petpedia` 之上打开任意 `Overlays` 时，`sync_backdrop` 自动隐藏 `Stage/ModalScrim`；关闭 `Overlays` 时立即无损恢复 `Stage/ModalScrim`（`100001`，`#161412` α=133，`1280×720`）。
- **`Overlays/ScrimHit` 拦截与几何重置**：
  - 任意 `Overlays` 打开时激活全屏 `Overlays/ScrimHit` 消费底层点击，杜绝穿透误触商店/战斗按钮；打开非战斗弹窗时同步关闭 `BattleFront` 瞄准态。
  - 点击弹窗卡片外侧（`|lx| > 380` 或 `|ly| > 222`）：
    - **信息/配置类（设置、玩法指引、实时榜单）**：取消在途商店输入并优雅关闭弹窗。
    - **强制决策类（放弃本局确认、返回大厅确认、退出确认、队伍起名器）**：消费点击但不关闭，防止误操作。
  - 每次切换或关闭弹窗均执行 `reset_overlay_geometry(ov)`，完整复位 `SettingsBody`、`BtnClose`、`BtnConfirm` 与 `ModalPaper` 坐标和尺寸，杜绝跨弹窗布局残留。

---

## 8. 控件组预算与动态渲染红线

| 维度 | 官方 / 工具链硬上限 | 项目生效红线 | 强制守卫与说明 |
| --- | ---: | ---: | --- |
| **单人正式原生控件组** | 官方单组 `≤ 1,000` | **`≤ 996`**（`SOLO_WIDGET_BUDGET_CAP`） | 布局、GIL 回读、下载复验及同包模拟器均核验，图鉴、设置、命名、战斗和结算共用一个根 |
| **好友隔离诊断包** | 历史双组配置 | **Group 1 `<= 956`、Group 2 `<= 244`、合计 `<= 1,200`** | `friendDuel: false` 为正式配置 |
| **单容器直属子节点** | `60`（MCP schema） | **`<= 48`**（`MAX_DIRECT_CHILDREN`） | 原生布局及 GIL 构建核验 |
| **Lua 脚本总体积** | 受加载与包体约束 | **`<= 800,000 B`**（建议警戒 `<= 792,000 B`） | 4 模块原生 `require` 拆分，入口 `turtle_ui.lua` 启用 `stripLuaCommentsAndIndent` |
| **单 Lua 脚本体积** | `400,000 B`（MCP schema） | **`<= 320,000 B`** | 全部库脚本（`controlId: null`）与根挂载入口脚本逐一校验 |
| **GIL 包体大小** | `20 MiB` | **`<= 5 MiB`**（`GIL_BUDGET_BYTES`） | 实测约 `2.7–2.9 MiB`（占官方上限 `< 15%`） |
| **动态渲染纪律** | 60fps 流畅运行 | 父容器变换 + 差分更新 + 静帧零背景写 | 共享 13 槽 `PortraitPool`（11×44L + 2×20L）+ 独立 44L `PreviewPortrait`；`100002..100006` 严禁写 `.imageType` |

## 9. 原生交互生命周期

- Session 保存权威业务状态。页面可继续操作需要目标根已挂载、当前控件实例有有效监听、投影父链有效，以及实际命中路径。渲染重试沿用已应用状态，业务命令只提交一次。
- 命名、确认和共享页面进入前检查所需控件与退出路径。绑定或投影失败须保留可用页面、撤销失败的模态投影或提供可点击的恢复路径。共享控件切页复位文字、可见性、布局和有效监听，图鉴退出后恢复商店，账面扣费仍按原业务规则执行。诊断走限频单行日志。
- 单人客户端从原生入口的 `script.object` 发现唯一根下的控件。官方日志曾记录历史包第二组不可用，底层原因尚无独立实证。现行同源 Host 的正常流程拒绝补挂与跨根发现，分离注入缺节点、错绑和失效实例等测试。高风险变更通过缺控件、错绑、共享页面残留的反向验证，以及同包正式设备验收。 [工程验收](../QA.md#pr-集成)

## 10. v4.1.0 候选增量

[v4.1.0](../design/revisions/v4.1.0/SPECIFICATION.md) 为本轮隔离施工与评审版本。首战命名采用场景内两行三列，关闭可见暗层并保留输入拦截；这替代 v4.0.0 命名两列的几何。商店和共用动作按自身角色验收可读性，首页仍依据 Owner 授权文字。录像时序按当前实际快照、事件顺序、倍率和依据逐项验证，历史时长表作为旧参考。对阵支持原有连续同景与确需归属的不同环境，结果与八席使用同屏复用投影。正式单根采用上表的有效上限，隔离双组预算适用于对应历史配置。是否进入 Active 以及逐项通过情况分别由设计清单与覆盖账本记录。 [设计清单](../design/manifest.json) · [覆盖账本](../evidence/video-presentation-audit.md)

## 正式单人大厅与挂起对局

正常大厅以同一中轴布置四行六个按钮。单人竞技场、本地八席吃鸡各占一行。图鉴与设置、退出游戏与玩法指引各占等宽双列。两种挂起状态沿用相同热区，当前模式保留橙色主按钮，另一模式使用既有奶油次级样式。正式退出与重试沿用关卡退出保护。

点击当前模式续接原 Session 与实际阶段，包含商店、选队名、战斗和未结束的单轮结算。终局返回恢复无进行中对局的显示。切换模式的确认提示当前模式及回合，建立目标会话与控制器后提交。初始化失败时原对局可继续操作。商店与未结束结算通过返回图标或按钮打开局内菜单，战斗沿用已有菜单入口。确认放弃后回到无对局大厅，可重开同模式。

对本次更新的物理预算，从实际基线 Solo GIL 和候选 GIL 回读，候选净新增不得大于零。双画幅的三态几何、真实命中、切换、放弃和同模式重开通过同包模拟器及严格 Host 取证。证据与 PR HEAD、buildId 和 GIL SHA-256 绑定，官方真机状态单列。

## 牧场、交易与交锋的画面层次

- 牧场使用冷青远山、灰绿草甸与暖沙土路。云团大小错落，原生围栏和野花落在路沿，保持站位和交锋中心清楚。
- 单人商店的商品与队伍共用原生石台材质。交易动作同时使用文字、图标与色面。购买用浅薄荷色，冻结用冰蓝，解冻用深蓝，出售用珊瑚色。刷新和结束回合沿用橙色。
- 战斗双方以冷蓝和暖褐角标区分。角色抬高时脚影收缩，撞击的色形、位置与衰减来自当前战斗事件。结算时用脚影承托存活角色，平局显示等号，轮空切回自己的图标。
- 老虎和豹子各有 44 层基础立绘。单人包复用三个界面控件，让一个共享站位可容纳 47 层，补画虎的肩胯条纹、前腿纹或豹的三处斑点。图鉴详情优先使用这个站位，同时在场的其他单位仍能完整绘制。
