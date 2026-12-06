# 正式单人包逐控件验收表

基线 `eca79a4d7e07c174e747002d9674586f3110bae2`。通过基线 `buildTurtleLayout`、`buildTurtleOverlayLayout` 枚举 `cursorArea`，结合 `turtleSoloControlPath` 验证各角色映射并读取生产输入绑定。本表 80 行，一行对应一个真实逻辑命中角色。`BtnDuelHit` 在 `friendDuel: false` 下不构建，正式验收 `N/A`。

尺寸是源码声明的父节点局部位置与逻辑宽高。共享原生控件在每个页面和状态会重新定位，使声明矩形和可见画面可能有别。动态候选应交付最终视觉矩形、命中矩形和命中回执，注明对应 `sourceRevision`、`buildId`、原始 GIL SHA-256、画幅及输入路径。一个角色担任多种用途时分别证实。Wave 1 复验记录区分已核实的状态与其余待验状态。每项的终候选仍需复验。

控件通常检查普通、按下和真实命中；适用时还需 PC 悬停／触屏对等、选中、可操作但反馈失败、真正禁用和隐藏。单击动作没有单选态时以角色说明判定，悬停能力受原生设备输入支持。层级适用性包含父链、前景状态和动作拦截。商店没有展示食品续页时，使用隔离合法的多食品夹具触发，保留正文动作语义。 [页面、事件和证据矩阵](video-presentation-audit.md)

Wave 1 after 使用 `13e067a` 正式 GIL `33136436…`，证据根 `/workspace/work/sap-native/wave1-contrast/`。六词槽的独立命中和实际几何在 `/workspace/work/sap-spec-update/six-name-roles/receipt.json`。复用 `058cf42` 的 `wave1-final/button-states/receipt.json` 与 `opening/` 时，在相应行注明等价范围与阶段候选，身份见覆盖账本。

| ID | 角色 | 基线局部位置/尺寸 | 逐状态检查 | After / 判定 |
| --- | --- | --- | --- | --- |
| R03/R12 | `Stage/TopHud/BtnCodexHit` | `(355,-3) 48×48` | 商店图鉴；战斗中未露出的状态按真实父链核查 | — / BLOCKED |
| R03/R14 | `Stage/TopHud/BtnStandingsHit` | `(449,-3) 126×48` | 八席实时排行；竞技场没有真实八人榜 | — / BLOCKED |
| R03/R14 | `Stage/TopHud/BtnSettingsHit` | `(540,-3) 48×48` | 设置；关闭恢复原页与适用的播放状态 | — / BLOCKED |
| R03/R09/R14 | `Stage/TopHud/BtnLobbyHit` | `(596,-3) 48×48` | 经营返回大厅确认；战斗切换重播与离开菜单 | — / BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnArenaHit` | `(0,-39) 340×60` | 开单人竞技场；无可续玩时出现，选中进入后可操作 | `name-check/` 启动命中可见；R01 全状态 BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnRoomHit` | `(0,-114) 340×56` | 开本地八席；无可续玩时出现，选中进入后可操作 | `name-check/` 启动命中可见；R01 全状态 BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnContinueHit` | `(-74,-34) 340×62` | 仅可续玩时出现，恢复到会话当前阶段 | — / BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnAbandonHit` | `(182,-34) 144×50` | 仅可续玩时出现，确认或取消分别验证 | — / BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnCodexHit` | `(-89,-186) 162×54` | 图鉴入口，关闭后回大厅 | — / BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnSettingsHit` | `(90,-186) 162×54` | 设置主层，关闭后可重新操作 | — / BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnGuideHit` | `(186,-255) 128×50` | 玩法指引，关闭后可重新操作 | — / BLOCKED |
| R01/R03 | `Stage/LobbyFront/BtnExitHit` | `(0,-255) 230×50` | 退出确认，取消可回大厅；确认需记录真实退出回执 | — / BLOCKED |
| R04/R05 | `Stage/TeamFront/Team1/Hit` | `(0,0) 104×152` | 队伍槽 1。选中、互换、合并、投喂、出售；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/TeamFront/Team2/Hit` | `(0,0) 104×152` | 队伍槽 2。选中、互换、合并、投喂、出售；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/TeamFront/Team3/Hit` | `(0,0) 104×152` | 队伍槽 3。选中、互换、合并、投喂、出售；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/TeamFront/Team4/Hit` | `(0,0) 104×152` | 队伍槽 4。选中、互换、合并、投喂、出售；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/TeamFront/Team5/Hit` | `(0,0) 104×152` | 队伍槽 5。选中、互换、合并、投喂、出售；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Offer1/Hit` | `(0,0) 100×152` | 宠物货架位 1。购买、冻结或解冻、详情；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Offer2/Hit` | `(0,0) 100×152` | 宠物货架位 2。购买、冻结或解冻、详情；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Offer3/Hit` | `(0,0) 100×152` | 宠物货架位 3。购买、冻结或解冻、详情；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Offer4/Hit` | `(0,0) 100×152` | 宠物货架位 4。购买、冻结或解冻、详情；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Offer5/Hit` | `(0,0) 100×152` | 宠物货架位 5。购买、冻结或解冻、详情；战斗详情复用目标待验证 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Food1/Hit` | `(0,0) 100×152` | 食物位 1。单体/自动投喂、冻结或解冻、详情 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Food2/Hit` | `(0,0) 100×152` | 食物位 2。单体/自动投喂、冻结或解冻、详情 | — / BLOCKED |
| R04/R05 | `Stage/OfferFront/Reward1/Hit` | `(0,0) 100×152` | 奖励位。真实奖励在场才可领用、冻结/解冻或详情 | — / BLOCKED |
| R03/R04 | `Stage/ShopFront/BtnFoodNextHit` | `(454,-44) 116×34` | 仅超两食品时切换有效商品；隐藏时旧 hit 不可命中 | — / BLOCKED |
| R03/R04 | `Stage/ShopFront/BtnRerollHit` | `(-479,-296) 275×90` | 金币足够时刷新商店一次；经济受限给真实反馈 | 13e `context/` 命中，058 `button-states/` 复用悬停/按下/回落矩形；Wave 1 PASS |
| R03/R04 | `Stage/ShopFront/BtnCtxPrimaryHit` | `(-116,-296) 216×60` | 购买、自动食物使用、奖励领取；不可绕过单体目标，验证资金不足与满编 | 13e `context/` 正常购买、资金不足；Wave 1 PASS，R04 其他动作待验 |
| R03/R04 | `Stage/ShopFront/BtnCtxActionHit` | `(0,-296) 220×60` | 自己队伍出售、商品冻结或解冻；同一命令也可由真实拖放执行 | 13e `context/` 冻、解冻、出售按下和结果；Wave 1 PASS，R04 拖放待验 |
| R03/R04 | `Stage/ShopFront/BtnCoachSkipHit` | `(322,254) 104×48` | 教学期间跳过当前引导，状态复位，隐藏时旧 hit 不可命中 | — / BLOCKED |
| R03/R04 | `Stage/ShopFront/BtnBattleHit` | `(456,-296) 322×90` | 正常结束回合；首战先命名，空队给真实原因；已准备不可双提交 | 13e `name-check/` 有效出战与取消；Wave 1 PASS，终包非法状态待复验 |
| R03/R09 | `Stage/BattleFront/BtnPrevHit` | `(-232,303) 80×78` | 回上一完整事件边界、显示暂停 | — / BLOCKED |
| R03/R09 | `Stage/BattleFront/BtnPauseHit` | `(-116,303) 80×78` | 暂停、恢复；手动模式推进一完整事件后停住 | — / BLOCKED |
| R03/R09 | `Stage/BattleFront/BtnNextHit` | `(0,303) 80×78` | 自动开关；关闭自动在完整事件边界停止 | — / BLOCKED |
| R03/R09 | `Stage/BattleFront/BtnSpeedHit` | `(116,303) 80×78` | 循环 1×、2×、3×，每次改变一次 | — / BLOCKED |
| R03/R09 | `Stage/BattleFront/BtnSkipHit` | `(232,303) 80×78` | 清理途中反馈，用相同战果进入结算 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/BtnCloseHit` | `(448,276) 84×48` | 关图鉴并返回来源，重置图鉴共享角色 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TabAllHit` | `(-428,212) 110×48` | 全部 106 条目；筛选后可继续浏览 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TabPetsHit` | `(-310,212) 110×48` | 60 个常规宠物；筛选后可继续浏览 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TabRareHit` | `(-198,212) 98×48` | 1 个稀有树懒；筛选后可继续浏览 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TabTokensHit` | `(-92,212) 98×48` | 7 个召唤物；筛选后可继续浏览 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TabFoodsHit` | `(18,212) 106×48` | 27 个食物；筛选后可继续浏览 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TabPerksHit` | `(130,212) 106×48` | 11 个装备；筛选后可继续浏览 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TierDie1Hit` | `(-446,144) 56×48` | 筛到第 1 阶 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TierDie2Hit` | `(-446,92) 56×48` | 筛到第 2 阶 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TierDie3Hit` | `(-446,40) 56×48` | 筛到第 3 阶 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TierDie4Hit` | `(-446,-12) 56×48` | 筛到第 4 阶 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TierDie5Hit` | `(-446,-64) 56×48` | 筛到第 5 阶 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TierDie6Hit` | `(-446,-116) 56×48` | 筛到第 6 阶 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexTabs/TierDie0Hit` | `(-446,-168) 56×48` | 非阶分组 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/Lv1Hit` | `(259,-43) 78×48` | 查看等级 1 的真实技能与可见说明 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/Lv2Hit` | `(346,-43) 78×48` | 查看等级 2 的真实技能与可见说明 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/Lv3Hit` | `(433,-43) 78×48` | 查看等级 3 的真实技能与可见说明 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/BtnPrevPageHit` | `(-266,-256) 116×48` | 上一页；到边界时禁用 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/BtnNextPageHit` | `(10,-256) 116×48` | 下一页；到边界时禁用 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit1` | `(-270,136) 110×84` | 当前页第 1 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit2` | `(-149,136) 110×84` | 当前页第 2 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit3` | `(-28,136) 110×84` | 当前页第 3 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit4` | `(93,136) 110×84` | 当前页第 4 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit5` | `(-270,38) 110×84` | 当前页第 5 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit6` | `(-149,38) 110×84` | 当前页第 6 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit7` | `(-28,38) 110×84` | 当前页第 7 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R12 | `Stage2/PetpediaFront/CodexGrid/CardHit8` | `(93,38) 110×84` | 当前页第 8 个条目；空位隐藏，不串选旧条目 | — / BLOCKED |
| R03/R10/R11 | `Stage2/SettlementFront/BtnReplayHit` | `(-244,-220) 166×56` | 可回放时回看同记录；真实轮空不出现 | — / BLOCKED |
| R03/R10/R11 | `Stage2/SettlementFront/BtnNextRoundHit` | `(0,-220) 282×58` | 继续下一轮或终局再来；淘汰者不显示继续经营 | — / BLOCKED |
| R03/R10/R11 | `Stage2/SettlementFront/BtnFastForwardHit` | `(0,-144) 268×48` | 按真实房间状态快进查看最终榜，不再为已淘汰玩家推进经营 | — / BLOCKED |
| R03/R10/R11 | `Stage2/SettlementFront/BtnToLobbyHit` | `(244,-220) 166×56` | 战后返回大厅；仍可恢复适用会话 | — / BLOCKED |
| R03/R09 | `Stage2/BattleMenu/BtnBattleReplayHit` | `(0,28) 224×48` | 菜单内重播同战果，清除上次临时演出 | — / BLOCKED |
| R03/R09 | `Stage2/BattleMenu/BtnBattleLobbyHit` | `(0,-28) 224×48` | 返回大厅确认；撤销还原播放状态 | — / BLOCKED |
| R06/R14/R15 | `Stage2/Overlays/ScrimHit` | `(0,0) 1280×720` | 输入拦截，无独立按钮样式；决策态外侧点击不取消，信息页按现有契约关闭 | 13e 双 Lua 拦截与缺节点恢复；R06 PASS，R14/R15 待验 |
| R06 | `Stage2/Overlays/BtnCycleComboHit` | `(176,182) 118×48` | 现有九组合内循环；忙时不可用，不推进生产 RNG | 058 `opening/` 真实换组合，与 13e 命名版本等价；Wave 1 PASS |
| R06/R14 | `Stage2/Overlays/BtnCloseHit` | `(0,-168) 186×50` | 命名取消、设置/指引/榜单关闭、确认页留在本页 | 13e `name-check/` 命名取消；R06 PASS，R14 待验 |
| R14 | `Stage2/Overlays/BtnConfirmHit` | `(118,-168) 186×50` | 确认弃局、回大厅或退出；设置中作为返回。在命名用于标题的角色没有活跃 hit | 13e 商店命名标签只作后缀标题；命名检查 PASS，R14 按键待验 |
| R06 | `Stage2/Overlays/NameCommitHit` | `(86,-160) 224×52` | 具备完整两词时确认，失败可重试同请求，忙时无效 | 13e `name-check/` 和 `six-name-roles/`，未选满禁用且提交后退场；Wave 1 PASS |
| R06/R14 | `Stage2/Overlays/SettingsBody/ToggleSoundHit` | `(0,104) 430×42` | 第 1 个前缀、基础 1× 或音频三态 | 13e `six-name-roles/` 实际点击、预览及矩形；R06 PASS，R14 待验 |
| R06/R14 | `Stage2/Overlays/SettingsBody/ToggleShakeHit` | `(0,52) 430×42` | 第 1 个后缀、基础 2× 或震屏开关 | 13e `six-name-roles/` 实际点击、预览及矩形；R06 PASS，R14 待验 |
| R06/R14 | `Stage2/Overlays/SettingsBody/ToggleFlashHit` | `(0,0) 430×42` | 第 3 个前缀或护眼弱闪开关 | 13e `six-name-roles/` 实际点击、预览及矩形；R06 PASS，R14 待验 |
| R06/R14 | `Stage2/Overlays/SettingsBody/ToggleSpeedHit` | `(0,-52) 430×42` | 第 2 个前缀或基础 3× | 13e `six-name-roles/` 实际点击、预览及矩形；R06 PASS，R14 待验 |
| R06/R14 | `Stage2/Overlays/SettingsBody/ToggleTipsHit` | `(0,-104) 430×42` | 第 2 个后缀或新手引导开关 | 13e `six-name-roles/` 实际点击、预览及矩形；R06 PASS，R14 待验 |
| R06/R14 | `Stage2/Overlays/SettingsBody/ToggleExtraHit` | `(0,-152) 204×46` | 第 3 个后缀或更多设置↔基础设置 | 13e `six-name-roles/` 实际点击、预览及矩形；R06 PASS，R14 待验 |
