# R01–R16 视频与原生候选覆盖账本

## 证据身份

源码基线 `eca79a4d7e07c174e747002d9674586f3110bae2`。历史 before 是 [Game delivery 47623731272](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/actions/runs/47623731272) 的 `v0.6.0`，实际源 `395a731d9a1b3fde48d216888e8f9fae3ceef3ff`，`buildId` `395a731d9a1b-2f9665dbd3633740a762a81bb0c74415`。下载后复算原始 GIL SHA-256 `7c54fba79d42e7662f8958d809257dac78dabec8a4ee0323b9558fd27a02fa72`；GIL 大小 `1,604,947 B`，1 根、992 控件、最大 48 直属子节点；全包 Lua `784,689 B`、最大单脚本 `259,476 B`。原始包、`BUILD.json`、`DOWNLOAD.json` 及模拟器 `receipt.json` 在本工作区 `/workspace/work/sap-native/before/`，记录永久来源的 Actions 运行，可在 `delivery/evidence/simulator/` 查找下文截图。旧包测试输出与最新源码身份各自追踪。

当前源码已独立构建 `buildId` `eca79a4d7e07-ff4fa8998eab340649c70a0bcb918f1c`，原始 GIL SHA-256 `2424d100e754d1c1750ecbd44f0af2f7554954b5fa0216a62808baf1237bfb47`。同样 1 根、992 控件、最大 48 直属子节点、`1,604,947 B` GIL、`784,689 B` 总 Lua、`259,476 B` 最大单 Lua。当前双模式 `1600×900` 和 `1280×720` 验证回执 `/workspace/work/sap-native/current/sim/receipt.json`，Beyond `1560×720` 实跑回执 `/workspace/work/sap-native/current/wide/receipt.json`；历史同画幅回执 `/workspace/work/sap-native/before/wide/receipt.json`。本地确定性基线夹具 `/workspace/work/sap-native/current/dense/receipt.json` 在现有生产 Lua 和未改造的当前 GIL 上，使用真实领域动作将两模式经营到第 9 轮 5 阶，显示 5 队伍、5 宠、2 食物、1 奖励、50/50 Lv3 瓜、Lv2 经验 4 蒜。`dense/` 有双模式三画幅的静态证据。实跑命名与交易使用原有输入路径的 `sim/`/`wide/` 另取证。

两个基线 GIL 的身份各自保留；相同固定模拟器、相同场景和输入下，可比较的 42 张 `16:9` 及 21 张 `19.5:9` 检查点 PNG 字节一致。启动入口日志内的候选身份不同，打包美术、客户端和引擎模块脚本散列一致。

指定原始文件 23:37.740、1920×1080、30 fps 未取得。现有同剪辑的公开全长可播放副本 `build/evidence/ref_video/BV1aN4y1A7GN-public-480p.mp4`，852×480、30 fps、H.264 与 AAC 双声道，实际时长 1417.740340 s，SHA-256 `997c5316bff32df400e86c804aad606d6093db1e8da77256e335954c0ac1283a`。公开预览 `public-anchor-contact.jpg` 中命名、图鉴、双环境、左榜终局与附件锚点吻合。动态采样与完整时间轴在该已解码的连续副本进行。逐帧微小描边、字体光栅和原始高质量音轨受 480p 采样限制；实际测值须列可见画面矩形、时间、分辨率与容差。 [参考来源](../design/references/v4.1.0/video-source.md)

## 页面、状态和事件

表中「历史图」指已观察到的同包 `1280×720` 实图。「源码」指按基线查到的实现行为，仍需运行验证。表中 `BLOCKED` 表示本轮证据未完成，不能据此得出候选通过结论。`—` 表示本轮 after 尚无记录，后续填写 `source SHA + buildId + GIL SHA-256 + 实际画幅 + 模式 + 倍速 + 输入 + 复现入口`。产品目标的几何、可读性和逻辑阈值见 [v4.1.0 规格](../design/revisions/v4.1.0/SPECIFICATION.md)。

| ID / 波次 | 参考定位 | 当前证据或待核 | 产品规格与实际输入 | 代码入口 | After / 判定 |
| --- | --- | --- | --- | --- | --- |
| R01 W3 | [Owner 首页文字](../design/references/v4.0.0/owner-home-target-text.md) | 历史首页与源码已有标题、两模式、辅助入口及继续/放弃；每个状态需同候选运行。 | Owner 明确的颜色按内部 token 逐值核对，标题和 10胜/1+7 AI 徽章清楚，两模式、继续/弃局、图鉴/设置/指引/退出均真实可达，PC 点击与触控。 | `turtle_layout.mjs` `buildLobbyFront`；`turtle_ui_overlays.lua` `render_lobby`；`turtle_client_state.lua` | — / BLOCKED |
| R02 W1 | 00:30–00:42、07:20、后期商店 | `sim-solo_room-shop-1280x720.png` 显示旧小字号和低对比按钮，教学仅有 2 个队伍单位和 1 货架单位。源码 `shop.tier` 已有真实字段，TopHud 无全局阶位角色。 | 复现 5 队伍、5 宠、2 食物与真实奖励；高数值到规则上限 50、Lv1/2/3、经验及装备、冻结同时可辨。不挤压真实金币、生命、轮次、胜场/席次和阶位。 | `turtle_layout.mjs` `LAYOUT_COORDS/buildTopHud/makeTeamSlot/makeOfferSlot`；`turtle_ui_shop.lua` `render_hud/render`；`turtle_shop_viewmodel.lua` | Wave 1 PASS，见双模式三画幅满编夹具及等价依据；最终候选待重拍 |
| R03 W1 | 全片 | 历史商店刷新、结束回合是浅桃字；布局使用真 hit。源码灰显的刷新/出战/购买可能仍响应并给真实失败说明，待测各状态，`Btn*Hit` 确实禁用时不可操作。 | 用项目自身材质提高文字、图标与边缘可辨性；跨页角色样式一致，首页 Owner 配色保留；确认普通、按压、实际 hover、选中、灰显可解释与真正禁用，见逐控件表。 | `turtle_theme.mjs`、`turtle_layout.mjs`；`turtle_ui_common.lua` `apply_btn_style/get_button_parts`；`turtle_ui.lua` `on_click` | Wave 1 商店、命名角色 PASS，跨页逐控件终验 BLOCKED |
| R04 W3 | 02:25–02:45、04:15–04:35、16:15 | 历史有 `food-aim`；源码已有交易、源校验、合法落点与取消路径，现候选 PC/触屏完整组合待核。 | 买、卖、换位、合并升级、单体和自动食物、冻结/解冻、刷新、奖励、0 金/满编/非法/取消/重复点击；记录金币、阵容、物品、hit 的唯一真实变化。 | `turtle_ui.lua` `hit_test_drop`；`turtle_ui_shop.lua` `render_drag_preview`；`turtle_shop_controller.lua`；`turtle_session_adapter.lua` | — / BLOCKED |
| R05 W3 | 00:35、00:50、06:25、17:35 | 源码商店有 Tooltip 与共享关联预览，支持 hover、触屏选择和拖拽隐藏。正式战斗投影排除单位 hit，现有生产路径没有可点击的单位详情。 | PC hover、点击和触屏打开及关闭；不改交易选中；锚点适配屏边与相邻动作，递增等级、装备及召唤信息完整，无旧 UID。 | `turtle_ui_shop.lua` `refresh_tooltip`；`turtle_ui_battle.lua`；`turtle_battle_controller.lua`；`turtle_petpedia.lua` | — / BLOCKED |
| R06 W1 | 00:41–00:46 | `sim-solo_room-name-1280x720.png` 的 500×430 淡色纸卡、暗层、两列三行。源码 `sync_backdrop(...,true,true)` 和 `render_team_name` 与目标冲突。 | 明亮场景内上蓝下绿 2 行×3，控件和命中按规格；每组单选、实时预览、换组、取消、可重开、只有可提交时确认；双模式每局确认一次，底层 HUD 不穿透。 | `turtle_ui_overlays.lua` `render_team_name/render_overlays`；`turtle_team_name.lua`；`turtle_client_state.lua` 命名；`turtle_ui.lua` overlay wire | Wave 1 PASS，`name-check/` + 独立双 Lua 命中拦截；最终候选待重拍 |
| R07 W1 | 00:46–00:48、03:45 附近 | 源码本地 `submit_turn` 直接加载权威战斗或轮空结算。旧截图不覆盖瞬时准备。 | 准备与命名/入场/战斗不同，真实等待发生才提示，无虚假人数、倒计时和等待；`arena` 与 `solo_room` 独立核对首轮及后续；轮空无等待与回放。 | `turtle_client_state.lua` `request_battle/submit_turn`；`turtle_session_adapter.lua` `submit_ready` | Wave 1 本地路径 PASS，`name-check/` + `opening/`；外部 43 人统计 N/A |
| R08 W2 | 07:05、16:36–16:42、19:20 | `sim-solo_room-battle-1280x720.png` 拍到少量动物入场与单连续牧场。源码已有 520ms 陆续入场和 420ms 后续停留，开场技先于交锋；`frontAlpha` 已采样但生产渲染未读，队名仅底 HUD，无独立 VS 标识，所有战斗场景用连续牧场。 | 可读双队名及 VS，双方从同场权威快照以正确阵容和装备到位；同景、异景分区且基线一致；1v1、5v5、开场技和轮空。 | `turtle_client_state.lua`；`turtle_battle_controller.lua` `load/view_model`；`turtle_ui_battle.lua` `render`；`turtle_ui_common.lua` 场景模式；`juice.lua` | Wave 2 PASS，初帧、到位及标志交接见阶段回执；最终重拍 |
| R09 W2 | 16:40–17:23、23:13–23:33 | 历史静图可查五键、底 HUD 和部分反馈，无法确认动态因果与音画节奏。 | 轻击、重击、致死、远程、多人技能；起手、接触、停顿、反冲、伤血、破盾、加益、弹道、烟迹、阵亡、补位、召唤、连锁、收尾和音效；切倍速、暂停、手动、步退、跳过、回看后结局一致。 | `src/autopets/juice.lua` `compile/sample/player`；`turtle_battle_controller.lua`；`turtle_ui_battle.lua`；`audio_catalog.lua` | Wave 2 动态与交互 PASS；原片绝对倍率与独立游戏音轨仍 BLOCKED |
| R10 W2 | 00:55–00:57、13:59–14:00、16:34 | `sim-solo_room-settlement-1280x720.png` 中央卡显示生命 -1 与当前生命，八席不在同屏；源码 `render_standings_table(…, {visible = false, populate_only = …})`。 | 八席结果、本人的生命变化、席位名单和真实状态同屏；本人最近输赢与实际淘汰分离。竞技场按实际血/胜场；回看、下一轮、大厅明确，重复动作不重复结算。 | `turtle_ui_overlays.lua` `render_settlement/render_standings_table`；`turtle_session_adapter.lua` `build_settlement` | Wave 2 PASS，独立复审正常胜负平和轮空，最终重拍 |
| R11 W2 | 23:34–23:37 | `sim-solo_room-finale-1280x720.png` 有最终阵容、成绩和后续动作，`sim-solo_room-final-standings-1280x720.png` 属另态。 | 同屏可读最终阵容、结果、八席名次。未结束名次保持真实未知；区分本人先淘汰、全房结束和冠军，保留回看、再来、大厅、快速查看终局，已淘汰不可继续经营。 | `turtle_ui_overlays.lua` `render_settlement/render_standings_table`；`turtle_session_adapter.lua` `build_settlement/capture_lineup_snapshot` | Wave 2 PASS，先淘汰、轮次上限和实际冠军分开，最终重拍 |
| R12 W3 | 01:26、03:05 等 | `sim-solo_room-petpedia-1280x720.png` 为米色、分页、右详情、左阶位，源码可浏览 106 项。 | 项目深蓝主体、六阶横排、骰子与真实解锁轮次，宠物食物同行，非阶保留。全部 106 项可达，技能与 Lv1–3 完整，维持装备/召唤解释。成就验证实际可用能力后再确定入口。 | `turtle_layout.mjs` `buildPetpediaFront`；`turtle_ui_overlays.lua` `render_petpedia`；`turtle_petpedia.lua`；`turtle_achievements.lua` | — / BLOCKED |
| R13 W3 | 01:23.4、03:02.2、05:05、07:14–07:15、09:37.7 | `shop.lua` 真实阶位随 `start_run`/`advance_round` 更新，商店与 HUD 快照含阶位。当前无独立过渡。 | 按真实 tier 提升显示回合、骰子、环绕单位及可运行效果，拦截底层输入，一次过渡后可经营，回放/恢复不重复。 | `turtle_client_state.lua`；`turtle_ui.lua`；`turtle_ui_overlays.lua`；现有商店快照 | — / BLOCKED |
| R14 W3 | 项目既有规格 | 历史有 `settings` 及 `standings`，源码存在主次设置、指引、回大厅确认与会话续玩。 | 两层设置即时生效；实时八席使用结算同一房间事实且能返回原经营；帮助、弹层、模式恢复、取消和重开尝试后无旧 hit、文本、选择或特效。 | `turtle_ui_overlays.lua` `render_overlays/wire_overlay_hits`；`turtle_ui.lua`；`turtle_client_state.lua` | — / BLOCKED |
| R15 W3 | 01:23.2、02:08.9、05:04.8–05:05、06:18.7–06:19.7 | 当前源码直接转换页面投影，结算和图鉴有静态 Scrim。由原片逐帧区分编辑切口和游戏遮幕，候选时序待核。 | 产品内切场按旧页停输入、遮幕、状态切换、展开、开新输入，正常进入、跳过、返回均无混显与重复。 | `turtle_ui.lua` 页面投影/输入入口；`turtle_ui_overlays.lua`；`turtle_client_state.lua` | — / BLOCKED；证实的视频剪辑 N/A |
| R16 W3 | 16:15、10:25.3–10:28.9 | 本地代码已有领域失败回执，需实拍资金不足、非法目标和输入失效；公开在线范围已停用。 | 错误信息指明真实失败原因，可重新操作；每次取消、快速/失效输入不误扣费或残留。 | `turtle_client_state.lua` `fail`；`turtle_shop_controller.lua`；`turtle_ui_shop.lua` `ingest_feedback` | — / BLOCKED；网络专属错误 N/A |

## 控件与真实命中

下表每个名称对应独立命中或显示角色。[逐控件表](video-presentation-controls.md) 枚举正式单人基线全部 80 个实际输入角色及其声明几何，最终复审对每项填入适用状态、实际输入、屏幕矩形、证据与结论。`P` 表示普通/按压，`H` 表示 PC hover 或触屏对等路径，`S` 表示选中，`D` 表示实际禁用、隐藏或有意允许反馈的错误状态。其中页面状态本身不可达的组合可记 N/A 并说明。下表 after 均等待同候选。

| ID / 原生角色 | 每个名称的用途 | 状态与动作 | After / 判定 |
| --- | --- | --- | --- |
| R01 `LobbyFront` | `BtnArena` 单人竞技场、`BtnRoom` 本地八席吃鸡、`BtnContinue` 继续、`BtnAbandon` 放弃、`BtnCodex` 图鉴、`BtnSettings` 设置、`BtnGuide` 玩法指引、`BtnExit` 退出 | P、D；两种模式、有效续玩、确认与取消。`BtnDuel` 在正式配置 N/A。 | — / BLOCKED |
| R02 `TopHud` / 商店投影 | `GoldVal` 金币、`Heart1..5` 生命、`WinsVal` 胜场、`RoundVal` 轮次、真实阶位、`BtnStandingsRankIcon/Label/AliveIcon` 名次及存活；每槽 `AtkVal/HpVal`、等级经验、装备、冻结和价格 | 显示对应实时值，检查错位、遮盖、边界、暂无货品或未知值，满编并覆盖两种模式。 | — / BLOCKED |
| R03/R04 `ShopFront` 主控 | `BtnReroll` 刷新、`BtnBattle` 结束回合、`BtnCtxPrimary` 购买/使用/领奖、`BtnCtxAction` 出售/冻结/解冻、`BtnCoachSkip` 跳引导、`BtnFoodNext` 切食品 | P、适用 H/S/D；拖拽与点击，不同上下文独立检验。`BtnFoodNext` 未出现时核实当前配置后记状态。 | — / BLOCKED |
| R03/R14 `TopHud` | `BtnCodex` 图鉴、`BtnStandings` 实时榜、`BtnSettings` 设置、`BtnLobby` 大厅/战斗菜单 | P、D；开/关、点击不穿透。 | — / BLOCKED |
| R04/R05 `TeamFront`、`OfferFront` | `Team1..5/Hit` 阵容目标、`Offer1..5/Hit` 宠物、`Food1..2/Hit` 食物、`Reward1/Hit` 奖励、`ShopFront/Tooltip` 展示 | 每源 H/S/D，买/卖/换位/合并/投喂/冻结/取消；提示不会错误抢 hit。 | — / BLOCKED |
| R06 `Overlays` | `SettingsBody` 六个物理 `ToggleSound/ToggleShake/ToggleFlash/ToggleSpeed/ToggleTips/ToggleExtra` 词槽；`BtnCycleCombo` 换组合、`NamePreviewText` 预览、`BtnClose` 取消、`NameCommit` 确认、`ScrimHit` 拦截 | 每词 P/S/D，组合循环、只有两个正组选中后可提交，未选/忙/取消重进，按词不触发原设置动作。 | — / BLOCKED |
| R09 `BattleFront` | `BtnPrev` 后退、`BtnPause` 暂停/恢复及手动步进、`BtnNext` 自动/手动、`BtnSpeed` 倍率、`BtnSkip` 跳过 | 每键 P/S/D、PC/触屏，菜单开关时状态正确。 | — / BLOCKED |
| R05/R09 `BattleMenu` 及单位 | `BtnBattleReplay` 重播、`BtnBattleLobby` 回大厅、双方可用的 `Team1..5/Hit` 及 `Offer1..5/Hit` 战斗详情 | P/H/S/D，长说明/装备、无重复记账、单位离场后详情正确清理。 | — / BLOCKED |
| R10/R11 `SettlementFront` | `BtnReplay` 回看、`BtnNextRound` 下一轮/再来、`BtnToLobby` 大厅、`BtnFastForward` 查看房间终局；`StandingsTable` 8 行含名次/队名/生命/胜场 | P/D；回合、终局、当前淘汰、冠军、轮空对应正确入口和真实席位状态。 | — / BLOCKED |
| R12 `PetpediaFront` | `TabAll/TabPets/TabRare/TabTokens/TabFoods/TabPerks` 分类，`TierDie1..6/TierDie0` 阶，`CardHit1..8` 详情，`Lv1/Lv2/Lv3`，`BtnPrevPage/BtnNextPage`，`BtnClose` | 每个实际露出的控件 P/H/S/D，全部 106 个条目可达，Lv/分页边界、返回和跨页重用。 | — / BLOCKED |
| R14 `SettingsBody` / `Overlays` | `ToggleSound` 音频、`ToggleShake` 震屏、`ToggleFlash` 弱闪、`ToggleTips` 教学、基础层三个倍速角色、`ToggleExtra` 更多/基础、`BtnClose` 关闭、`BtnConfirm` 返回或确认 | P/S/D；进入与关闭分别实跑；验证原页面回落与真实即时设置。 | — / BLOCKED |
| R14/R16 通用叠层 | `BtnClose` 关闭或保留、`BtnConfirm` 确认、`ScrimHit` 外侧输入、`ToastBg/ToastBar` 反馈显示 | P/D；实时排行、教学、弃局、大厅、退出、错误恢复；分享复用时无重叠及旧监听。 | — / BLOCKED |

## 连续片段与测量

原片证据目录 `build/evidence/ref_video/`，`frames/` 文件名为绝对秒。联系图 `wave1-shop-naming.jpg`、`wave2-vs-finale.jpg` 和 `wave3-page-states.jpg` 可用于找到对应实帧，动态节拍以连续解码为准。[分段覆盖索引](video-presentation-timeline.md) 的 56 个相邻区间覆盖 `00:00.000` 至 `23:37.740`，主播画面、视频编辑、遮挡、不可确定倍率和黑边独立登记。2 Hz 半秒采样用于标记区间，30 fps 关键样本用来复核顺序。其余短暂状态或精确帧差仍以独立原片复审结果为准。

### 实见样本和判据

公开 480p 版在下列稳定段的游戏渲染区域约为 `x=42..809, y=13..479`，左右黑边与上方窗标题不计入。表中坐标以左上角为原点，几何读数手工取 ±3 像素，可见覆盖区域只取露出的内外板。当前游戏风格、按钮图元与原生舞台比例采用 [项目几何和可读性判据](../design/revisions/v4.1.0/SPECIFICATION.md#wave-1-商店通用控件命名与准备)。原片样本用于说明相对关系，与不同画幅 GIL 按各自舞台归一化比较。交互判据只依据相应模式和真实输入行为。

| 项 | 实见来源和测量 | 候选独立判据 |
| --- | --- | --- |
| R02 | `000975.000.png`，16:15 满编：队伍与货架单行分离，队伍单位中心 x 约 238–488，足底基线相距约 126 px（视口高 27%）。5 个队伍、5 宠与 2 食物可见，50/50 高数值齐排。球队名称与直播悬浮区等外部叠层排除。 | 满编原生同状态下，两行队伍与商品、攻前血后及等级可以连续读出。商店阶位、金币、生命与轮次在 HUD 各自可辨；奖励和装备按生产现有行为出现。两位数及设备缩放下无邻列字段混读。 |
| R03 | `000030.000.png`、`000975.000.png`，底部刷新与结束回合均在独立区域，后者的最后一帧可见边界约 `[572,411,232,65]`，有粗深色文字与图形、黑色内边和浅边分离。 | 真实 hit 与可见 plate 同源；保持功能分组与自主主题，标签图标对比、可达性、角色态与视觉一致。原片透明边缘微色及字体锯齿留待更高质量源。 |
| R06 | `000041.500.png` 首见两行选项入场，`000045.000.png` 稳定选中。上排蓝、下排绿，左下实时预览、右下确认。各行首选项左边 x 约 83、333、583，同行宽约 187，高约 63；视口归一化左边约 `[.053,.379,.705]`，宽 `.244`，上下起始 y 约 154/282，高约视口 `.135`。最外侧个别选项与直播遮挡重叠。 | 舞台内亮度保持商店可见、两行分别清晰，长字可读，点击/触控状态同步，具体原生间距与热区以已登记的最小值为准。左下预览和底部动作独立。真实取消、换组合与确认均可达。 |
| R07 | `000046.000.png` 至 `000048.500.png`，等待态复用商店场景、底部实际动作隐去并有中心底部真实进度文案，00:49 已入场。参考人数 13/43 起随事件更新。 | 本地没有真实队列等待，已受理在当前快照下直接切入对阵或轮空。两种模式跑到该点后无额外等待，也无仍可执行的商店旧命令。 |
| R08 | `000425.000.png` 是同景左 5 右 4，`001160.000.png` 同景。`000996.000.png` 至 `001003.000.png` 异景，左队先入场，16:37 见 VS，16:38 见右队进入，16:39 双队列满员，16:41 队名与 VS 离开并显示播放控件，16:42 见开场反馈，16:43 红色受击数字。16:39 中缝 x≈427，在视口 `.50`。队名与中心标志相互独立。 | 一个可辨的双方身份及 VS 状态，清楚先于第一个开场技能，技能先于常规交锋。两边身份区域在分界两侧，保持相同地面基线，1 对 1 与 5 对 5 可读。采用公开视频实见顺序，因播放速度不明，时值仅供相对节拍对照。 |
| R09 | `000427.000.png` 至 `000428.000.png` 和 `001411.000.png` 至 `001414.000.png`，见冲击高亮、红字和白烟轨迹、退场及下一单位。`R08-R09-R15-SEQUENCES.md` 记录 00:50–00:54 和 07:06–07:13，每 100 ms 采样。伤害出现在接触附近，浮字约 0.5–0.6 秒可见；上抛、烟迹及外沿星光次第发生。原片倍率未证，混合音轨未能隔离游戏听感。 | 独立读出冲锋→接触→受击→反冲/退场→补位。击中目标以真实 UID 校对。控制切换不会残留或重复效果，静音与暂停要有实际音轨或 Host cue 证据，标清两者。逐项关停不把可见时长当作 1× 基准。 |
| R10 | `000055.500.png` 自己 19 血行仍在榜并显示心上小骷髅，而 00:58 已回到下一轮。`000056.000.png` 同屏有左侧名单、右侧结果及生命状态。 | 当前规则下本人生命变化和个位席次清楚。依权威状态判断存活与淘汰，最近输赢可独立显示。场景内结果和真实八行都可读。 |
| R11 | `001416.000.png` 自己 0 血、骷髅、左侧名单、画面居中偏右的五只最终经营单位、右侧结局同时可见；其余对手仍有生命，所以仅据该段无法把本人淘汰当作全房冠军。 | `solo_room` 对未完房间、最终榜与冠军用真实房间状态判断。结果、阵容、名单及可用动作同屏，保持 `arena` 语义。 |
| R12/R13/R15/R16 | `000086.000.png`、`000185.000.png` 为深蓝六行图鉴；`000083.400.png`、`000182.200.png`、`000305.000.png` 等为阶段展示；`R08-R09-R15-SEQUENCES.md` 记录 02:07.667–02:09.000 的产品内完整闭幕、全遮、展开。01:23 与 05:05 新商店展开后接独立解锁，06:19 仅能确定展开。00:48.6 与 07:03.3 直切无法确认为产品转场。`000975.000.png` 见资金不足，`000625.300.png` 见网络找不到对局。 | 画幅及事件实际采样分开复核。六阶/非阶与生产条目及规则一致，阶段过渡期间输入全拦截，无错误遮挡或重复；真实本地失败可见。 |

## 构建和独立评审

### Wave 1 布局预算

`buildTurtleSoloLayout` 的 Step 2 设计回读为单根 `992` 个控件，直属子节点最大 `48`（`OverlayChrome/ShopDetail`）。物理分配共有 7 个复用区，`PageBank3` 分配 46 个直属节点，底层 `PageUnderlays` 分配 13 个图像节点，独立 Tooltip 和模态使用同根实际节点。表中每个分配区按图像/文本/命中排列，数值为页面逻辑需求。`TierVal` 使用商店 `PageBank1/Text2` 现有余位，商店由 `3/1/0` 到 `3/2/0`，其余分配不变。命名使用设置六个按钮的物理节点及现有 `ScrimHit`，无新增物理控件。

| 页面 | Bank 1 | Bank 2 | Bank 3 | Bank 4 | Bank 5 | Bank 6 | Bank 7 | Underlays |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 已分配容量 | 3/2/0 | 23/5/4 | 18/20/8 | 12/11/3 | 7/5/3 | 4/6/5 | 15/6/6 | 13 |
| 大厅 | 3/2/0 | 12/5/4 | 14/5/4 | 0/0/0 | 0/0/0 | 0/0/0 | 0/0/0 | 0 |
| 商店 | 3/2/0 | 23/4/4 | 18/20/6 | 12/11/3 | 7/5/2 | 4/5/3 | 15/6/5 | 13 |
| 战斗 | 3/1/0 | 22/3/4 | 18/19/0 | 12/11/0 | 7/3/3 | 4/6/2 | 10/6/0 | 10 |
| 结算 | 3/2/0 | 5/5/0 | 18/16/4 | 0/0/0 | 0/0/0 | 0/0/0 | 0/0/0 | 13 |
| 图鉴 | 2/2/0 | 0/5/3 | 0/9/8 | 1/11/3 | 0/4/3 | 0/6/5 | 0/4/5 | 7 |

Step 2 脚本预打包合计 `787,010 B`（未加构建身份标记），最大单 Lua `259,476 B`。每波正式候选的真实构建指标绑定其回读并另行填入，不以预打包口径代替。设计 `v4.1.0 Proposed` 指纹 `882ac49e247772444cca9143558653a3b0bfef8f44889673690a71de2ddb17be`。`check-design` implementation、`check-design` PR（`TASK-76`）、冻结 v2.0.0 设计树均已核验。

### Wave 1 阶段回执

最新 Wave 1 源码 `13e067a85f288c9df7a76d501b9eea972ea2ab2a`，源码树 `9aa6fd47f6656c80ebf2392b2c4fde078203309a`。正式配置 `friendDuel=false`，构建 `13e067a85f28-e00d0b0ea85dc3a636d7132b99293ebe`，GIL SHA-256 `33136436b81f8b5f2d031226d75fc6453b33944b91148bb00ccd8adbaafb1c22`。重新散列原始 GIL 与 `BUILD.json` 匹配。单根 992/996、最大直属 48/48、总 Lua `787,332 B`、最大单 Lua `259,476 B`、GIL `1,607,638 B`。同提交好友诊断构建 `13e067a85f28-09f2bab9fe12b2a745c5a1ed1b5bdef2`、GIL `64244c626702d8f25173fddef06790cb946fccc4311635b41737b45b45bd374d`，Lua `799,633 B`，最大单 Lua `261,859 B`，GIL `2,936,174 B`。好友配置仍有 367 B Lua 余量，双组 1200 的诊断上限独立于正式单根。

最新证据根 `/workspace/work/sap-native/wave1-contrast/`。`candidate/BUILD.json`、`native.log` 和隔离 GIL 回读日志证明生产 Lua、单根和资源指标。`context/receipt.json` 收录两模式 × 三画幅 × 七状态共 42 张图及输入记录，覆盖购买、冻结、解冻、合并瞄准与结果、出售、资金不足样式及反馈。记录买入 `10→7`，冻结／解冻和换位保持 `7`，出售 `7→8`，资金不足仍是 `2`。`name-check/receipt.json` 每个模式和画幅分别确认取消回经营、真实成功一次后直接进战，记录名称角色、同根路径及实际命中。

阶段保留上一提交 `058cf42a1e5d68b3c4c4a89e7abf7c4358e2b9df` 的隔离取证，构建 `058cf42a1e5d-2c3ac8cceed3b59f585dbdc1ad8830a9`，GIL `5132858cc334c7c645b1ef557318f5d4af94c3bf112554d326b00571c8e3b5e1`。证据在 `/workspace/work/sap-native/wave1-final/`。最新 `13e067a` 只改商店件的中央交易按钮颜色和描边，命名布局、基线满编夹具未选中时的 HUD 和单位、准备和战斗提交代码均无改动。这两次对应的六张命名 PNG 逐文件字节相等。该证据按以下范围复用，录屏和旧 GIL 身份仍显示前一提交。最后一次影响页面的变化由最新候选的原生证据覆盖，不用未更新样式作为最新 after。

| 项 | 阶段证据 | 判定与边界 |
| --- | --- | --- |
| R02 满编与 HUD | `wave1-final/dense/receipt.json`，双模式 `1600×900`、`1280×720`、`1560×720`，第 9 轮、5 阶、5 队伍、5 宠、2 食物、1 奖励、50/50 Lv3、装备；`wave1-final/dense-frozen/receipt.json` 单独收录两个模式 `1560×720` 的满编冻结证据。`wave1-contrast/context/` 复核最新候选的基本 HUD 和按钮。 | PASS，原生画幅和项目产品判据。适用最新候选的静态等价限于未选中密集场景中的 HUD、装备、徽标与布置。 |
| R03 商店与先导控件 | `wave1-contrast/context/receipt.json` 复验中心购买、冻／解冻、出售、合并与灰显商店。`1600×900` 两个上下文 plate 与 hit 均约 `270×75`，同中心且不相交。`wave1-final/button-states/receipt.json` 实测刷新标签宽度 `252.5→258.8125→242.4→252.5 px`，对应普通、悬停、按下、移出，命中不改且一次扣 1 金。 | PASS，首次 `058cf42` 见上下文字缘拥挤和绿色板融入地面，`13e067a` 修复后逐样复看。跨页角色由其波次继续核对，`R03` 整体终验 BLOCKED。 |
| R06 两行命名 | `wave1-contrast/name-check/receipt.json` 和六张原生图为最新证据。`/workspace/work/sap-spec-update/six-name-roles/receipt.json` 复用同一精确 GIL，在双模式和三种画幅各点击全部六词并记录选中图与每次预览，确认后同名进入对阵。逻辑中心 x `−300/0/300`，上/下 y `72/−112`，词槽布局 `240×64`，相邻行边缘间距 `120` 逻辑 px。`1280×720` 可见色面约 `236×61`，色面行间约 `123 px`。`wave1-final/opening/{arena,solo_room}` 记录换组合、取消/重进、实时预览和确认过程。 | PASS，场景正常亮度，蓝前缀与绿后缀两行，标题、预览、取消、确认可区分。无可见暗层时由原生 `ScrimHit` 阻断底层输入；可提交才命中确认。 |
| R07 真实本地就绪 | 最新命名命中证据同一回执抵达战斗。`wave1-final/opening/arena/arena-opening-1x.mp4` 对应 `1600×900`，`wave1-final/opening/solo_room/solo_room-opening-1x.mp4` 对应 `1560×720`，两段均为真实 1× 连续输入，确认在 5.300 秒，战斗在下一次记录到的 5.400 秒检查点。 | PASS，两模式立即进入真实对阵，无伪造等待。时间是模拟录屏检查点，轮空以定向规则回归核实。旧短片只含运行时音频命令记录，没有音轨，R09 仍需声音实测。 |

独立视觉复审以公开原片样本及以上真实截图检查范围内目标。原始评审在 `/workspace/work/sap-reference/wave1-independent-visual-review.md`。`13e067a` 的最新原生交互另由独立复审者在 Lua 5.3 和 5.4 的同 GIL 严格 Host 通过实际悬停与回落、命名遮幕输入拦截、取消和缺失拦截控件的恢复，日志在 `/workspace/work/sap-native/review-wave1-contrast-friend/formal-hover-lua5.{3,4}.log`。阶段双 Lua 定向快测通过并包含 16 种子相同状态与轮空回归，`wave1-fast-candidate.log`。终验以最终源码运行 64 种子。

R05/R14 发现阶段遗留：`wave1-contrast/context/sim-solo_room-shop-context-sell-1280x720.png` 的右侧「跳过引导」覆盖队伍 Tooltip 右上金额与部分长说明。Wave 3 需要保留引导可达性，同时消除覆盖、三画幅重拍并实测触点。当前公开参考 480p 可判定结构与连续顺序，指定 1080p 原片和精细音轨未验证。官方 PC、手机原生设备仍等待同最终候选实机回执。

### Wave 2 阶段回执

阶段源码 `88df8bccf1c8c721d358541a3751992cb5d287a5`，源码树 `f4203cbc0b8b25e6a7d1ae5761e75945a546283b`。正式构建 `88df8bccf1c8-4a3212ae3932cc0c9e1d5c691a60126b`，原始 GIL `13f4dc182aa92afe17b46159bc3c23efab1e77b09dbd596edb0b47457727c69e`。`/workspace/work/sap-native/wave2-dynamic-spacing/` 含真实 GIL 回读、双模式两种 `16:9` 和 `1560×720` 实际模拟流程，并重拍满编反馈。单根 992/996、直属最大 48/48、总 Lua `795,842 B`、GIL `1,616,148 B`。同提交好友诊断构建 `88df8bccf1c8-9f850212f605cb2a705c87216e92e879`，原始 GIL `dafd3719736e947f1627d59d57ca22f4580a091b5a81b2f330f2f9c25610ce40`，Lua `799,648 B`，候选在 `/workspace/work/sap-native/review-wave2/phase-final-friend/`。

独立评审记录为 `/workspace/work/sap-reference/wave2-static-review-grid.md`、`/workspace/work/sap-reference/wave2-r09-independent-review.md` 和 `/workspace/work/sap-native/review-wave2/phase-final-{dynamic,spacing}-lua5.{3,4}.log`。阶段先通过静态。后续闭合空槽串侧、浮字叠压两项实拍 FAIL。下表单分别列明复拍范围及前序证据身份。

| 项 | 原生阶段证据 | 阶段判定 |
| --- | --- | --- |
| R08 双队与入场 | 静态关 `b14f98a` 的 `wave2-gate/arena-light-melee-pc-16-9/` 和 `solo_room-five-versus-five-mobile-19.5-9/`。首帧正确从侧面入场，33 和 200 ms 连续同向，933 ms 标志淡出无实黑描边，966.7 ms 标志已退，底 HUD 和首开场效果可见。阶段末 `88df8bc` 的 `dense-visual-{pc,wide}/` 验证真实满编，`sim/`、`wide/` 有两模式源包路径。 | PASS。稀疏、满编与两种环境有实际快照支撑，公共视频倍率未确认，检查相对关系。 |
| R09 招式与控制 | `f8bfee9` 的 `wave2-dynamic-fixed/r09-after-reciprocal-{arena,room}/` 各有持续 112 帧、30 fps、3.733 秒的真实夹具 1× 片段。正常回合与回看跳过的胜场和生命一致。`88df8bc` 在同一 5v5、4033/4067/4100 ms 的两个画幅复拍，蓝 `盾 2` 与橙 `西瓜甲` 分开对应真实 UID7。暂停、步进、后退、倍率、跳过及回看分别有标准输入回执。 | PASS。前序 `7e8f99a` 空位错误已在 `f8bfee9` 重拍修正。`88df8bc` 调整浮字垂直槽距，连续夹具旧片和末次修订后的受影响密集帧各自标明身份。 |
| R09 声音见证 | `/workspace/work/sap-reference/88df8bc-browser-sync/browser-arena-synchronous.webm`，对应正式 GIL `13f4dc18…`，画布和浏览器混音同录，1600×900 VP8、双声道 Opus、平均电平 −30.7 dBFS，SHA-256 `df8111e99f487ad406f263c1574bc9025485ddab2282d032b9749ea451dab25b`，严格解码通过。运行回执有实际启动的非静音 `40113`。 | 可听运行样本 PASS。浏览器云机器节流，无法用墙钟估算产品精确音画延迟。原片节目声与游戏声未隔离，官方端听感另待测。 |
| R10 八席与独立竞技场 | `b14f98a` 的 `wave2-gate/room-results-{pc,wide}/` 对应真实正常胜/负/平及 bye，`arena-results-pc/` 寻径到 10 胜或 0 血。己方真实生命变化与全部八席同屏，近期战果独立，轮空无假战斗/回看。`88df8bc` 三画幅 `sim-*-settlement-*.png` 与实际复验。 | PASS，场景中后续动作真实可用。相较 `b14f98a` 的报告，最新结算样式差异是本人行的文字对比提升，最新普通与终局画面已重拍，专用结果分支的旧证据仍标其身份。 |
| R11 真实名次与房间结局 | `b14f98a` 的 `wave2-gate/room-results-{pc,wide}/` 有提前淘汰、回合上限仍存活非冠军、冠军和最终榜。提前淘汰实定 #8，其余七席未知位次保留破折号，继续进行与五槽队伍同屏；仍有 4 血的非冠军以中性超时样式呈现。`88df8bc` 三画幅结局和重开由同候选标准输入证实。 | PASS，依据权威房间结果、最终阵容和真实入口。前候选夹具证据按未改变的名次、数据和动作语义保留，不能当最终候选实拍。 |

静态关 `b14f98a04f7bf476731bd74e9fc4448bbc131acd` 的 `buildId` `b14f98a04f7b-4e141f3c6608479ba2fe91a10240e1db`，原始 GIL `0ab1cf85c0165d521fe6e7f47beab4c9116a07b5f035890cda79b67aad3a9324`。动态中间验证 `f8bfee97b455957781e123adedf4c9d8fe0a9b5b` 的 `buildId` `f8bfee97b455-cda766c618373dead88b8cf1c945d1c0`，原始 GIL `38bf9bcd3b1686d68b9bf7b8060d42b7e2fdc23c885f17d41cb88a5199f87bed`。阶段评审的证据不作为 Wave 3 同包终验。适用的闭环、终局录屏与官方端仍待最终候选。

### Wave 3 正式脚本余量

`09462774c12419ed66446c8db35327ea00111dc1` 仅从正式分包裁剪旧 `autopets.battle`、`autopets.battle_receipt` 工厂。好友仍按原顺序加载两个工厂。原生 GIL 回读验证正式释放 `10,812 B`，在 Wave 2 后的同时期 `c4f5f04` 已新增 `353 B`，因此正式由阶段 `795,842 B` 到本核验点 `785,383 B`。正式构建 `09462774c124-89be587c48e3f07b52c51d576d981361`，GIL `b8fbc58cb85b3758886cd8b52ba279b640e44b1e84bba3701e053761f18a9dc2`。好友构建 `09462774c124-d27e55b7fc9f405c01571678d0427e3a`，GIL `0eaf69ac1d78eb2aedc78f1b45dba11d353a9a975054722639f12a6885c6db58`，总 Lua 维持 `799,648 B`。

在 `/workspace/work/sap-native/wave3-budget/` 两个配置均完成真实构建和双 Lua 回读。正式实际 GIL 在严格 Host 执行两种本地模式，单根 992/48，零辅助挂载和跨根调用。真实好友 GIL 的 18 项大厅和好友握手回归通过，配置与原有 1200 控件／48 直属节点标准一致。此处记录 Wave 3 预算施工入口，最终包另取完整证据。

`f3d4c8a7ccd3f4c5ea530f2d35046d8ed6cee323` 从正式分包裁剪仅好友使用的旧图鉴后台索引，释放 `8,576 B`。原生回读保留全部 106 个本地条目、等级说明、召唤及装备。正式 GIL `3607a499ca57d13b0c2ac8c81395e9ca6564e4e48f91b7fca150b221fe234611`，总 Lua `791,201 B`。好友引擎脚本与上一核验点逐字节相同，`--with-friend` 的 `799,937 B` GIL 完成独立双 Lua 回读及 18 项大厅/握手测试。证据在 `/workspace/work/sap-native/wave3-codex-slice/`。

### Wave 3 功能关与终验入口

第 5 步候选 `78345d35f2a1af1d98d43c9cef6ef2f5d6e14c36`，构建 `78345d35f2a1-4b93ad7b308ff1b615cfae89d9541c59`，原始 GIL `2751b26833f6a4dd42bcb8f0b2288310d2d74a0bd5d22f17a55ab5266da8f7fc`。正式单根 996/996，直属最大 48/48，总 Lua `797,213 B`，最大单 Lua `256,866 B`，GIL `1,620,388 B`。下列是已验阶段证据。

| 项 | 阶段回执 |
| --- | --- |
| R01/R04/R05/R16 | Owner 文字首页、真实续玩、买卖和换位提示、满槽与 0 金失败、非法投喂、商店和战斗详情在 Wave 3 实拍专项通过。商店详情与跳过引导已避让。战斗详情跟随当前 UID，旧触摸不会迁到新召唤。详细前后候选身份见 `/workspace/work/sap-reference/wave3-independent-visual-review.md`。 |
| R12 | `783-codex-{pc,wide}/receipt.json` 在 `/workspace/work/sap-reference/` 各记录 14 页、106 个实际命中、22 张检查点。第一页、补充页及长文本均复拍。补充页不再把旧骰面绘到固定解锁标签上。 |
| R13/R14/R15 | 专项实跑确认真实解锁及输入封锁，旧命名浮层不会在普通商店闭幕时复活，切回牧场还原实际原生节点。最新版两个模式的 `wave3-fallback/fast-closure/{arena,solo_room}/sequence.json` 证明通过第 3、5 轮阶级提示，第 6 轮终局，返回续玩、重开与八席最终榜复原。该轨迹使用实际输入和连续模拟，但未编码录像。 |
| 独立工程复核 | `/workspace/work/sap-native/review-wave3/78345d35f2a1af1d98d43c9cef6ef2f5d6e14c36/negative-summary.log` 在双 Lua 的 7 种隔离破坏下实际复红，分别覆盖命名输入拦截、切场监听、空槽串侧、唯一结算、原生背景恢复、旧浮层和图鉴补充行。正式源码与 GIL 正常路径另有日志。 |

最终候选固定后，从同一 SHA 取全量 64 种子、原生回读、两个 16:9 与实际手机宽屏、两模式连续录屏及独立逐项评审。终验参考回执必须与候选同一身份和原始 GIL 哈希。`record-acceptance.mjs` 的可选 `--reference-dir` 收录 `source-trajectory.json`、`design-review.json` 和其引用证据。`acceptance-gate.mjs <package> --delivery --require-reference` 同时执行既有工程交付门禁及任务逐项参考检查。官方设备仍按既有各自入口收录。

| 证据层 | 历史 before | 本轮 |
| --- | --- | --- |
| 规则、真实 GIL 与模拟器 | 历史同包收录 PASS；与当前源码分列 | 三波阶段回执已记录。最终候选 64 种子及同包完整流程待收录 |
| 静态与动态参考 | 历史 reference 为 N/A | BLOCKED，公开副本身份与全段索引已登记，候选对照及逐项独立评审待收录 |
| 官方 PC / 手机 | 两端待测 | BLOCKED，同包原始日志和实际命中待测 |
| 独立视觉、交互状态、工程资源 | 此次尚无 | BLOCKED，三路独立证据复审待执行 |

### Stage A · Tooltip 官服复验

基线 `460da7f` 在 13 个商店悬停入口中，模拟宿主缺少可选 `utf8` 库时，首次详情绘制在写入名称及正文前中止。复现入口为 `lua5.3 -E tests/turtle/test_shop_drag_and_ux.lua`。该异常可离线复现；官服设备是否触发同一路径仍待采证。候选按 UTF-8 首字节估算行宽，名称、价格与效果使用原生纯文本，同时给透明文本框保留完整一行的高度。

| 证据层 | 状态 | 操作及预期 |
| --- | --- | --- |
| Lua 双版本，13 个商店入口，图鉴往返及战斗 | PASS | 商店逐项核对 VM 中的名称、适用价格、触发及说明。图鉴蟋蟀借用预览后返回，重新选择公鸡，核对恢复的字段。战斗公鸡详情显示名称、等级、效果与装备。 |
| 官服，同一候选 PC 与手机 | BLOCKED | 记录 GIL 哈希、buildId、客户端版本、设备与文字权限。分别悬停或点选商店蟋蟀、已购蟋蟀、苹果、战斗双方，打开图鉴蟋蟀再返回商店。记录名称、应有的购买价或售价、触发、效果的实拍，战斗详情价格应隐藏。若有空白，保存同一画面的阶级、金币图标和缺失字段，并附启动及首次悬停日志。 |

Owner 补充的两张官服截图均为第 3 轮、商店 2 阶，分别悬停己方马与蚂蚁，二者均为 1 级。宠物缩略图、白卡、分隔线、★1 Lv1、金币图标可见，名称、售价数字、触发与效果空白。截图未附 buildId。动态等级的赋值在标题之后；此次画面单凭缺失 utf8 无法解释。候选将三个关键原生文本框底色设为与白卡一致的不透明白色，沿用阶级标签实际使用的原生底板路径。回验时请先在同一候选第 3 轮分别核对马和蚂蚁的名称、售价、触发、效果及原有正常元素，附同屏照片与候选身份。鸽子关联面包屑的第二行另由模拟器实际读回检出了裁剪，候选按关联说明长度分配文本与卡片高度。

### Stage A · 正式单人按钮家族与回收预算

基线 `460da7f` 的所有权图给出 996 个物理控件、直属峰值 46。六组 PageBank 的 image / text / hit 在各页取最大后无可整组移除的槽。改用同一物理槽在不同页面投影不同逻辑控件；大厅／结算／图鉴的逻辑图像用量从 29／25／12 变为 32／31／18。商店新增 4 个图像槽（购买内外缘、两个辅助按钮面），正式单根共 1000 个控件、直属峰值 46；两层产品表现延用原固定热区。战斗菜单使用已有互斥弹窗底板 1–6，并在切换时恢复各自逻辑样式。

| 实际使用者与状态 | 总数 | 已符合声明契约 | 合理豁免 | 待其他批次 |
|---|---:|---:|---:|---:|
| 大厅：竞技场、本地八席、继续、放弃、图鉴、设置、指引、退出（含恢复存档） | 8 | 8 | 0 | 0 |
| TopHud：图鉴、排名、设置、大厅／战斗菜单（同一入口） | 4 | 4 | 0 | 0 |
| 商店：刷新、结束回合、冻结／解冻／卖出；购买／使用／领奖、食物翻页、跳引导 | 6 | 6 | 0 | 0 |
| 战斗：后退、暂停、自动、速度、跳过；菜单内重播、返回大厅 | 7 | 7 | 0 | 0 |
| 结算：回放、下一轮／再来一局、快进／最终排行、大厅 | 4 | 4 | 0 | 0 |
| 图鉴：关闭、前后翻页；分类 6、阶级 7、预览等级 3 | 19 | 3 | 16 | 0 |
| 弹窗：换词、返回／继续经营、确认、命名提交、6 个选项／命名词位 | 10 | 4 | 6 | 0 |
| 合计（每个逻辑交互路径计一次） | 58 | 36 | 22 | 0 |

这里的声明契约衡量布局数据，候选视觉与交互验收分别绑定 GIL。商店已有 89 个图像槽；购买／使用／领奖保留语义面色，使用双描边。切食品和跳引导使用单面奶油色紧凑按钮，辅助动作与主 CTA 区分。5 个战斗播控也用母版内面 106001；静止时为半透明深色，保留战场对比，暂停/加速态为明橙色、深色标签，手动态沿用蓝底黄字。16 个图鉴筛选与预览选择器保留选中高亮、阶级骰子和相邻键的分组关系。另有 13 个宠物、货架与奖励热区、12 个图鉴卡片和 1 个遮罩拦截区，均有独立交互语义。与 58 个使用者合计 84 个正式逻辑热区。

`tests/native/art-bible-layout.test.mjs` 核对各页面全部命令按钮名、对应三层图形、中心与相对尺寸，拒绝未登记动作或退回旧单层风格。回退大厅指引按钮为旧单层样式的负向试验得到非零退出，恢复后通过。工具链与模拟器不构成官服验收。


**入口与共享热区复核。** 58 是布局命令路径数。相同热区会随状态换用不同图标、文案和动作。商店右上角及结算的返回采用向左折返图标 100172，战斗右上角打开菜单采用 101061；大厅的退出游戏另用 100166。取消返回保留当前回合和金币，确认后可从大厅继续同局。强制恢复旧返回图标时，两模式共用的原生流程在首个商店入口报错。

模拟器入口 `scripts/verify-turtle-v4-sim.mjs --solo` 在两个正式模式各自执行 1600×900、1280×720 两条真实输入链。教练三步分别在首次购买前、购买后、喂食后截图。独立的商店操作链按种子 7 购入并合成三只鸽子，第二轮得到奖励。选择奖励时竞技场余额 0、八席余额 7，可以分别检查买不起和可购买的面色；购买、冻结和解冻均核对实际金币变化。出售二级鸽子生成两份面包屑，原始普通食物仍占一格，使货架翻页真正出现。基线 `abdd3f7` 在竞技场 PC 重现奖励与翻页热区交叠 125×6 像素；正式版将翻页完整上移 12 个逻辑单位。另从大厅按正常规则打到第五轮，通过绿色主按钮直接使用沙拉碗，核对扣除 3 金和两名队员攻击合计增加 2。正式两模式的升级奖励固定为 3 金；“免费领取”仅当显式传入其他规则的零价奖励时显示，属于 N/A。普通结算与终局均从各自的返回热区打开确认，分别检查取消按钮“继续游玩”和“留在结算”。每张新状态图在导出时检查实际渲染的文本与所有活动热区，截图与包的身份见该次 simulator receipt。

### 商店原版交互复核

正式包 `d1e804b` 的 `shop-freeze` 和 `shop-reward` 在选中货物后显示并排的购买、冻结。官方 Steam 宣传片保留帧 `4.0s` 显示悬停详情；`5.0s` 拿起动物时底部出现一个冻结按钮；`5.5s` 放入队伍后金币从 10 变为 7，冻结按钮消失；`9.5s` 苹果指向队员时同样只有冻结。1280×720 的 `5.0s` 帧在 y=613 处量得冻结橙面 x=524–879，结束回合橙面 x=906–1260。正式商店的上下文按钮采用原橙色母版、372×102 逻辑尺寸与 x=62 中心偏移，拖放边界直接取自可见按钮。[原版保留帧](../design/references/v2.0.0/steam-trailer/)

点选或拿起货物显示冻结／解冻，点选队员显示出售；纯悬停只开详情。宠物和升级奖励通过点选后点合法队位、或拖放至该位来购买或合并。单体食物指定队员，群体食物可再次点该食物或拖入场中使用；空队的罐头仍可直接使用。冻结奖励时复用其已有金币图像槽显示冰块，解冻还原金币图标。上述触屏点按为原版拖放的等价入口。商店保留五条命令热区，去掉冗余购买热区后见当次正式回执的动态清单。

### Stage A · 弹窗、卡片与动态按钮

确认、放弃、退出、指引、基础及更多设置共用纸色内底与 4 单位墨色边框；榜单保留对应结算的深蓝表头。命名页保持牧场不压暗，标题、预览及分组标签使用纸色底和深色字。返回大厅保留进度，确认用橙色；放弃或结束当前关卡用红色。命名的换词及取消为奶油色辅助按钮，命名提交和阶级「继续经营」为主动作。6 个 Toggle 的豁免限于设置选项或三选一词卡，使用填色指示当前值；命名词卡另有双描边。排行弹窗的 × 沿用标题内图标位。

双模式原生流程 `tests/native/turtle-native-flow.lua` 对返回确认的六个图层、命名辅助描边、阶级骰子旁按钮的图层与按下复色逐项断言；在独立副本把其中 106001 圆角面改成 100001 矩形时，流程拒绝该候选。命名、设置、切场与战斗菜单沿用原有热区。视觉验收需使用相同 GIL 的模拟器截图，官服实测另记。

### HUD、徽章与文字覆盖

源码核对 `dc47a0984bc4`，比较基线 `460da7ffd218`。计数单位为正式单根布局的**逻辑使用者**，按完整路径去重。两个模式共用的角色只计一次；弹窗、战斗和图鉴借用同一物理文字槽时保留各自的逻辑角色。

| 家族及口径 | 总数 | 已接入 | 待接入 | 豁免 |
| --- | ---: | ---: | ---: | ---: |
| Typography，全部文本声明 | 189 | 185（23 项改动文字声明或几何，162 项沿用共享 `txt`） | 0 | 4，图鉴 `RowHead1..4` 在单人六阶布局及筛选布局收起，阶位由可交互阶位行显示 |
| HUD/Badge，有独立文字的状态读数，是上行的子集 | 89 | 89（7 项声明或几何变化，82 项复用） | 0 | 0 |
| HUD/Badge，独立纯图形状态槽 | 18 | 18（沿用 5 个生命心、5 个己方装备槽、5 个货架冻品/战斗敌方装备复用槽、2 个食物冻结槽、1 个榜首皇冠） | 0 | 0 |

**使用者对账。** Typography 的 189 项依次分属顶栏 5、大厅 12、己方队伍 15、货架/食物/奖励 25、经营面板含共享 Tooltip 16、战斗面板 15、共享 `WinVal/Summary` 2、图鉴 43、结算 9、战斗菜单 2、弹层含设置 13、八席榜 32。涵盖标题、说明与技能正文、按钮与选择器、牌名、数值、排行和飘字。投影后共用 108 个物理文字槽。

**徽章对账。** 顶栏 5 项为金币、回合、阶位、胜场和席次/存活标签；大厅 2 个模式标签；己方五槽各含等级、攻、命（15）；五个宠物报价各含阶位、价格、攻、命，另有两种食价和奖励标签/攻/命（25）。Tooltip 的阶位、价格及预览攻命共 4 项；战斗双方队名牌与敌方命、胜、轮次共 5 项，另有共享的 2 个己方分组生命读数；图鉴的目录计数、详情阶位/价格/属性及页码共 5 项；结算的模式与生命 2 项；八席每行的名次、命、胜共 24 项。纯图形徽记见上表。金币图标、攻击/生命图案、回合沙漏以及榜单行的心与奖杯随对应数值验收。图鉴分类、阶位、等级筛选及回放控件归按钮家族，文字仍纳入 Typography 总数。

**实际视觉与复用。** 经营使用亮面深字，金币/胜场 22px、回合 20px、阶位 18px；战斗复用底板与读数时切为深底亮字，回到经营恢复。等级与价格按阶色/金色区分，数值配拳头/心形，冻结、装备和榜首保留形状语义。组合包 `0e40c7ff33fb` 两模式两画幅的模拟器回执记录零文本缺陷，双模式 HUD 独立目视通过。表中“已接入”表示共享组件与运行时角色归属，逐状态视觉、Tooltip 官服 P0 及最终候选身份分别见各自回执。

可重跑总清单及物理映射。在待验 SHA 的仓库根目录执行以下命令。文本清单输出全部逻辑路径、字号和各页对应的物理槽；固定路径的跨页映射需结合 Lua 的显隐条件判断。

```sh
node --input-type=module <<'JS'
import {buildTurtleLayout, buildTurtleOverlayLayout, buildTurtleSoloLayout, turtleSoloControlPath} from './platform/turtle_layout.mjs';
const {projection} = buildTurtleSoloLayout('UI', 'entry');
const main = buildTurtleLayout('UI', 'entry', {friendDuel:false, soloPresentation:true});
const overlays = buildTurtleOverlayLayout('UI2', {inlineResults:true, soloPresentation:true});
function walk(nodes, prefix = '') {
  for (const n of nodes) {
    const key = prefix + n.name;
    if (n.kind === 'text') console.log(key, n.text.fontSize, Object.fromEntries(Object.keys(projection.views).map(v => [v, turtleSoloControlPath(projection, v, key)])));
    if (n.children) walk(n.children, key + '/');
  }
}
walk([...main.controls, ...overlays.controls]);
JS
node scripts/extract-widget-ownership.mjs --out build/ownership.json --build-json "$PACKAGE/BUILD.json"
```

### Stage A · 弹窗与卡片调用者

计数单位为正式单人两模式中拥有独立呈现职责的一种面板。返回时是否终局、退出警示、榜单是否最终、阶级数、复用行数、设备和模式都属于状态维度，不重复增加面板数。面板内按钮另按逻辑热区计数。

| 可达调用者或布局 | 总数 | 符合或已迁移 | 有名豁免 | 待迁移 |
|---|---:|---:|---:|---:|
| 返回大厅确认、放弃确认、退出确认、基础设置、更多设置、玩法指引。均使用内收纸面、墨边和标题字阶 | 6 | 6 | 0 | 0 |
| 战队命名、阶级解锁、战斗菜单。命名使用纸色标题与预览；阶级庆祝保留骰面，主动作「继续经营」使用同心描边；战斗菜单复用纸面与两枚紧凑动作 | 3 | 3 | 0 | 0 |
| 排行弹窗。实时与最终共用深蓝表头、8 行排名及名次／存活色，与结算保持一致 | 1 | 0 | 1 | 0 |
| 结算结果卡、八席内嵌排行抽屉。分别保留结果绶带和与排名面板一致的深蓝表格 | 2 | 0 | 2 | 0 |
| 图鉴详情卡、图鉴条目卡。保留深蓝图册、选中高亮和阶级分组；条目卡由同一生成循环复用 12 个可点击槽，双模式原生流程遍历全部 106 项 | 2 | 0 | 2 | 0 |
| 合计 | **14** | **9** | **5** | **0** |

弹窗下有 **10 个独立操作热区**，即换词、返回、确认、命名提交与 6 个设置／命名复用词位。全屏输入遮罩独立计为拦截区；战斗菜单的重播、大厅两键已经计入战斗家族。商店／战斗详情归 Tooltip，转场幕布仅遮挡输入。

| 命名词位 | 未选中（底／字） | 选中（底／字） |
|---|---|---|
| 前缀 3 个 | #0036A0 / #FFFFFF，10.32:1 | #7E99CE / #26170B，6.06:1 |
| 后缀 3 个 | #008433 / #FFFFFF，4.83:1 | #7FC99B / #26170B，8.87:1 |

`tests/native/turtle-native-flow.lua` 在两模式按 6 个位置逐项换词，每次从实际投影读取全部 6 个面色及字色，断言不透明且对比度 ≥4.5:1。分别恢复旧选中白字时，两次独立注入在前缀 2.86:1 和后缀 1.96:1 拒绝。渲染与设备结论以对应候选 GIL 的截图和实测为准。

在候选检出目录执行以下枚举，再跑 `node tests/native/run-turtle-runtime.mjs lua5.3 --flows`。第一条定位动态分支和静态卡片；第二条从正式声明列出热区、卡片槽与共享板。

```sh
rg -n 'style_modal_box\(ov|show_abandon then|elseif show_confirm then|show_solo_exit then|show_settings then|settings_more == true then|elseif show_(standings|guide) then|render_(team_name|tier_unlock|battle_menu|standings_table|settlement|petpedia)\(|"CardPaper"|"DetailStage"|"CardHit" \.\. i|"OfferFrame5"' platform/turtle_ui_overlays.lua
node --input-type=module - <<'JS'
import { buildTurtleOverlayLayout } from './platform/turtle_layout.mjs';
const ui = buildTurtleOverlayLayout(undefined, { inlineResults: true, soloPresentation: true });
function list(node, parent) {
  const path = parent + '/' + node.name;
  if ((path.includes('/Overlays/') || path.includes('/BattleMenu/')) && node.name.endsWith('Hit')
      || /^CardHit\d+$/.test(node.name) || /^OverlayPlate\d+$/.test(node.name)) console.log(path);
  for (const child of node.children ?? []) list(child, path);
}
for (const root of ui.controls) list(root, '');
JS
```

### 图鉴蘑菇长文与共享悬浮卡

在 `462e7ff` 的单人 GIL 打开图鉴、依次选食物、六阶、蘑菇。相关效果共三行，原 212×48 文本框只显示两行，最末的消耗条件被截断。修后相关说明框为 212×60。模拟器在竞技场和单人房间各自的两种画幅检查整段文字与可见行数，并保存 `petpedia-mushroom` 原帧。商店与战斗标题、阶数和正文的白底矩形之间各留 1 个设计单位，动态标题与白底的对比度由原来的 3.58:1 提高至 4.5:1 以上。

在配置固定版本模拟器、Lua 5.3 和原生工具的环境运行 `node scripts/verify-turtle-v4-sim.mjs --solo --gil <GIL> --out <目录>`。收据中的 `tooltipCorpus` 另记载基于产品数据和渲染函数的文本检查。106 条图鉴记录拓展到 5,695 个场景，覆盖所有动物等级、每个装备选项、有关联与无关联对象、触发计数及鹦鹉复制。30,446 个可见文本字段形成 1,831 组不同的文字、字体配置及矩形尺寸。相同布局复用固定模拟器测量结果。上述计数是文本布局检查，四个蘑菇截图另由 GIL 的实际输入路径生成。

### 正式单人全产品路由复查

以 `abdd3f7` 的 GIL 为起点，重新走经营、战斗、结算、图鉴及大厅所有逻辑输入。两个正式模式合并统计 58 个操作按钮和 25 个内容槽；每个热区须通过真实射线命中、指针按下及释放，收据的 `soloClickedRoles` 保存角色路径、物理控件 ID 与投影视图。命名遮罩独立于 83 项操作，在两模式实际点击角落并确认底层未接收。商店升级奖励与食物翻页同时出现时，旧热区交叠 100×5；修后两者分开，两个画幅都可独立操作。

指引、两层设置的返回复用原有三枚底板，复验移入、按下、移出、关闭及切页复位。八席亮面姓名与数据、存活计数、各结算色带、商店及图鉴阶位分开检查。旧候选的本人姓名仅 2.89∶1，一阶小字仅 4.05∶1，被新增回归分别拒绝。全图鉴 106 条实际点击，六类、七个阶位、全部卡位、等级切换、空筛选及返回来源均有断言。真实对局走到竞技场第 15 轮十胜和本地八席第 16 轮冠军，覆盖轮空及冠军最终榜。固定战斗碰撞的连续八帧以 6/60 秒间隔留作动态短片。

现有组件清单分别记录按钮使用者与语义豁免、14 种卡片/面板、189 个逻辑文字角色。输入命中只是视觉契约的一项证据，文本可读性另以相应字色、底板、可见行、画面与故障注入核验。官方 PC 和手机设备回执继续独立记录。

### 单人商店原版对照

本轮改前取自正式 GIL `d1e804be850c`。图像参考取自 Team Wood 的 Steam 商店宣传图，以及预告片第 4.0、5.0、5.5、9.5 秒。原版静帧可见写着 Shop 的共用木牌、各商品的白底黑点骰面，以及持起动物时的源位剪影、可落位白箭头与单个上下文操作。3 金来自本作商品规则，优惠及免费商品按实际价格呈现。 [原版图与来源](../design/references/v2.0.0/sources.json) · [预告片取帧记录](../design/references/v2.0.0/steam-trailer/trace.json)

单人商店的购买由宠物或食物及其目标共同完成。可以依次点商品和目标，或直接拖放；群体食物可再次点按确认。加上真实投放、取消、无效目标、冻结、解冻和出售，原生回读覆盖使用同一位置的多种状态。移除白底购买按钮后，正式布局提供 57 个命令和 25 个内容入口，两个模式各自另验声明的遮罩拦截。

首发商店后续将木牌本地化为「3金币」。上述已归档的宣传图与预告片均保留其画面中的「Shop」字样，供木牌造型、骰面和摆位对照。货架验收从候选 GIL 的模拟器截图读取骰点，并与商品详情阶位交叉核对。官服截图中低阶骰只露出一点的底层原因，以及修复后的设备表现，待同包真机确认。

货架说明卡以被查看的商品作为锚点。双栏长卡保护已占用的队友位置，奖励和第三份食物同显时保护翻页热区。固定模拟器以真实指针落点、控件矩形、交易前后金币和新一轮的实际报价核对。原版、改前与改后截图分别标注输入阶段；实包收据以 sourceRevision、buildId 和 gilSha256 绑定 PNG。正式设备记录另存。
