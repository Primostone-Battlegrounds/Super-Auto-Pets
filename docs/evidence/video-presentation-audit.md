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
| R02 W1 | 00:30–00:42、07:20、后期商店 | `sim-solo_room-shop-1280x720.png` 显示旧小字号和低对比按钮，教学仅有 2 个队伍单位和 1 货架单位。源码 `shop.tier` 已有真实字段，TopHud 无全局阶位角色。 | 复现 5 队伍、5 宠、2 食物与真实奖励；高数值到规则上限 50、Lv1/2/3、经验及装备、冻结同时可辨。不挤压真实金币、生命、轮次、胜场/席次和阶位。 | `turtle_layout.mjs` `LAYOUT_COORDS/buildTopHud/makeTeamSlot/makeOfferSlot`；`turtle_ui_shop.lua` `render_hud/render`；`turtle_shop_viewmodel.lua` | — / BLOCKED |
| R03 W1 | 全片 | 历史商店刷新、结束回合是浅桃字；布局使用真 hit。源码灰显的刷新/出战/购买可能仍响应并给真实失败说明，待测各状态，`Btn*Hit` 确实禁用时不可操作。 | 用项目自身材质提高文字、图标与边缘可辨性；跨页角色样式一致，首页 Owner 配色保留；确认普通、按压、实际 hover、选中、灰显可解释与真正禁用，见逐控件表。 | `turtle_theme.mjs`、`turtle_layout.mjs`；`turtle_ui_common.lua` `apply_btn_style/get_button_parts`；`turtle_ui.lua` `on_click` | — / BLOCKED |
| R04 W3 | 02:25–02:45、04:15–04:35、16:15 | 历史有 `food-aim`；源码已有交易、源校验、合法落点与取消路径，现候选 PC/触屏完整组合待核。 | 买、卖、换位、合并升级、单体和自动食物、冻结/解冻、刷新、奖励、0 金/满编/非法/取消/重复点击；记录金币、阵容、物品、hit 的唯一真实变化。 | `turtle_ui.lua` `hit_test_drop`；`turtle_ui_shop.lua` `render_drag_preview`；`turtle_shop_controller.lua`；`turtle_session_adapter.lua` | — / BLOCKED |
| R05 W3 | 00:35、00:50、06:25、17:35 | 源码商店有 Tooltip 与共享关联预览，支持 hover、触屏选择和拖拽隐藏。正式战斗投影排除单位 hit，现有生产路径没有可点击的单位详情。 | PC hover、点击和触屏打开及关闭；不改交易选中；锚点适配屏边与相邻动作，递增等级、装备及召唤信息完整，无旧 UID。 | `turtle_ui_shop.lua` `refresh_tooltip`；`turtle_ui_battle.lua`；`turtle_battle_controller.lua`；`turtle_petpedia.lua` | — / BLOCKED |
| R06 W1 | 00:41–00:46 | `sim-solo_room-name-1280x720.png` 的 500×430 淡色纸卡、暗层、两列三行。源码 `sync_backdrop(...,true,true)` 和 `render_team_name` 与目标冲突。 | 明亮场景内上蓝下绿 2 行×3，控件和命中按规格；每组单选、实时预览、换组、取消、可重开、只有可提交时确认；双模式每局确认一次，底层 HUD 不穿透。 | `turtle_ui_overlays.lua` `render_team_name/render_overlays`；`turtle_team_name.lua`；`turtle_client_state.lua` 命名；`turtle_ui.lua` overlay wire | — / BLOCKED |
| R07 W1 | 00:46–00:48、03:45 附近 | 源码本地 `submit_turn` 直接加载权威战斗或轮空结算。旧截图不覆盖瞬时准备。 | 准备与命名/入场/战斗不同，真实等待发生才提示，无虚假人数、倒计时和等待；`arena` 与 `solo_room` 独立核对首轮及后续；轮空无等待与回放。 | `turtle_client_state.lua` `request_battle/submit_turn`；`turtle_session_adapter.lua` `submit_ready` | — / BLOCKED；外部 43 人统计 N/A |
| R08 W2 | 07:05、16:36–16:42、19:20 | `sim-solo_room-battle-1280x720.png` 拍到少量动物入场与单连续牧场。源码已有 520ms 陆续入场和 420ms 后续停留，开场技先于交锋；`frontAlpha` 已采样但生产渲染未读，队名仅底 HUD，无独立 VS 标识，所有战斗场景用连续牧场。 | 可读双队名及 VS，双方从同场权威快照以正确阵容和装备到位；同景、异景分区且基线一致；1v1、5v5、开场技和轮空。 | `turtle_client_state.lua`；`turtle_battle_controller.lua` `load/view_model`；`turtle_ui_battle.lua` `render`；`turtle_ui_common.lua` 场景模式；`juice.lua` | — / BLOCKED |
| R09 W2 | 16:40–17:23、23:13–23:33 | 历史静图可查五键、底 HUD 和部分反馈，无法确认动态因果与音画节奏。 | 轻击、重击、致死、远程、多人技能；起手、接触、停顿、反冲、伤血、破盾、加益、弹道、烟迹、阵亡、补位、召唤、连锁、收尾和音效；切倍速、暂停、手动、步退、跳过、回看后结局一致。 | `src/autopets/juice.lua` `compile/sample/player`；`turtle_battle_controller.lua`；`turtle_ui_battle.lua`；`audio_catalog.lua` | — / BLOCKED |
| R10 W2 | 00:55–00:57、13:59–14:00、16:34 | `sim-solo_room-settlement-1280x720.png` 中央卡显示生命 -1 与当前生命，八席不在同屏；源码 `render_standings_table(…, {visible = false, populate_only = …})`。 | 八席结果、本人的生命变化、席位名单和真实状态同屏；本人最近输赢与实际淘汰分离。竞技场按实际血/胜场；回看、下一轮、大厅明确，重复动作不重复结算。 | `turtle_ui_overlays.lua` `render_settlement/render_standings_table`；`turtle_session_adapter.lua` `build_settlement` | — / BLOCKED |
| R11 W2 | 23:34–23:37 | `sim-solo_room-finale-1280x720.png` 有最终阵容、成绩和后续动作，`sim-solo_room-final-standings-1280x720.png` 属另态。 | 同屏可读最终阵容、结果、八席名次。未结束名次保持真实未知；区分本人先淘汰、全房结束和冠军，保留回看、再来、大厅、快速查看终局，已淘汰不可继续经营。 | `turtle_ui_overlays.lua` `render_settlement/render_standings_table`；`turtle_session_adapter.lua` `build_settlement/capture_lineup_snapshot` | — / BLOCKED |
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
| R08 | `000425.000.png` 与 `001160.000.png` 双方同景，`000996.000.png` 至 `001003.000.png` 异景。左队先入场，16:37 见 VS，16:38 见右队进入，16:39 双队列满员，16:41 队名与 VS 离开并显示播放控件，16:42 见开场反馈，16:43 红色受击数字。16:39 中缝 x≈427，在视口 `.50`。队名与中心标志相互独立。 | 一个可辨的双方身份及 VS 状态，清楚先于第一个开场技能，技能先于常规交锋。两边身份区域在分界两侧，保持相同地面基线，1 对 1 与 5 对 5 可读。测到的公开视频顺序成立，当地速度不明，时间只作参照。 |
| R09 | `000427.000.png` 至 `000428.000.png` 和 `001411.000.png` 至 `001414.000.png`，见冲击高亮、红字和白烟轨迹、必要退场及下一单位。连续播放和音轨识别待独立复审。 | 独立读出冲锋→接触→受击→反冲/退场→补位。击中目标以真实 UID 校对。控制切换不会残留或重复效果，静音与暂停要有实际音轨或 Host cue 证据，标清两者。 |
| R10 | `000055.500.png` 自己 19 血行仍在榜并显示心上小骷髅，而 00:58 已回到下一轮。`000056.000.png` 同屏有左侧名单、右侧结果及生命状态。 | 当前规则下本人生命变化和个位席次清楚。依权威状态判断存活与淘汰，最近输赢可独立显示。场景内结果和真实八行都可读。 |
| R11 | `001416.000.png` 自己 0 血、骷髅、左侧名单、画面居中偏右的五只最终经营单位、右侧结局同时可见；其余对手仍有生命，所以仅据该段无法把本人淘汰当作全房冠军。 | `solo_room` 对未完房间、最终榜与冠军用真实房间状态判断。结果、阵容、名单及可用动作同屏，保持 `arena` 语义。 |
| R12/R13/R15/R16 | `000086.000.png`、`000185.000.png` 为深蓝六行图鉴；`000083.400.png`、`000182.200.png`、`000305.000.png` 等为阶段展示；`000083.200.png`、`000304.800.png`、`000379.700.png` 见游戏画面被上下截取，同时外部悬浮区和字幕可见；`000975.000.png` 见资金不足，`000625.300.png` 见网络找不到对局。 | 画幅及事件实际采样分开复核。六阶/非阶与生产条目及规则一致，阶段过渡期间输入全拦截，无错误遮挡或重复；真实本地失败可见。 |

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

| 证据层 | 历史 before | 本轮 |
| --- | --- | --- |
| 规则、真实 GIL 与模拟器 | 历史同包收录 PASS；与当前源码分列 | BLOCKED，候选尚未记录 |
| 静态与动态参考 | 历史 reference 为 N/A | BLOCKED，公开副本身份与全段索引已登记，候选对照及逐项独立评审待收录 |
| 官方 PC / 手机 | 两端待测 | BLOCKED，同包原始日志和实际命中待测 |
| 独立视觉、交互状态、工程资源 | 此次尚无 | BLOCKED，三路独立证据复审待执行 |
