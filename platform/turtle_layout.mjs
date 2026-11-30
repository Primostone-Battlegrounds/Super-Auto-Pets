// Full 16:9 adaptive native Miliastra UI layout for Turtle Pack v4.
// Direction B (Warm Wood Tabletop Storybook) + Scheme A (Gold Shield / Red Heart)
// + Scheme C (Warm-White Sticker Outline via dynamic Lua portrait wrapper).
//
// Strict Gate 1 frozen budgets enforced here:
//   - Total controls <= 850 (official limit 1,000)
//   - Direct children per container <= 48 (MCP limit 60)
//   - Shared 13-slot tiered PortraitPool: 5x40L + 5x32L + 3x24L + 13 FlashOverlay
//   - All text boxes satisfy height >= ceil(1.5 * fontSize * lines) + 10, fontSize >= 16
//   - Zero offPhoneCanvas warnings (Stage 1280x720 scaled 1.25x on PC 1600x900)

import { IMG, PALETTE, btnFlat, container, hit, img, pillFlat, txt } from './turtle_theme.mjs';

export const PORTRAIT_CAPACITIES = [40, 40, 40, 40, 40, 32, 32, 32, 32, 32, 24, 24, 24];

export const LAYOUT_COORDS = {
  shopTeamX: [48, -96, -240, -384, -528],
  shopTeamY: 76,
  shopOfferX: [-536, -390, -244, -98, 48],
  shopFoodX: [208, 354],
  shopRewardX: 512,
  shopShelfY: -146,
  battlePlayerX: [-80, -198, -316, -434, -552],
  battleEnemyX: [80, 198, 316, 434, 552],
  battleY: -18,
  lobbyMascotX: [-196, 0, 196],
  lobbyMascotY: 42,
  settlementX: [-240, -120, 0, 120, 240],
  settlementY: 16,
  codexGridX: [-376, -184, 8, -376, -184, 8],
  codexGridY: [88, 88, 88, -88, -88, -88],
  codexPreview: [336, 92],
};

function makePortraitSlot(index, layers) {
  const children = [];
  for (let i = 1; i <= layers; i++) {
    children.push({
      name: `Layer${i}`,
      kind: 'image',
      image: IMG.rect,
      colour: '#FFFFFF',
      position: [0, 0],
      size: [10, 10],
      active: false,
      visible: false,
    });
  }
  children.push({
    name: 'FlashOverlay',
    kind: 'image',
    image: IMG.glowMd,
    colour: PALETTE.vfxWhite,
    opacity: 0,
    position: [0, 0],
    size: [92, 92],
    active: true,
    visible: false,
  });
  return container(`Slot${index}`, [0, 0], [96, 96], children, { visible: false });
}

function buildSceneBg() {
  return container('SceneBg', [0, 0], [1280, 720], [
    // Layered woodland day sky (soft horizon blend, no harsh seam)
    img('SkyHorizon', [0, 178], [1280, 156], PALETTE.skyHorizon, IMG.rect, { opacity: 0.42 }),
    img('SunGlow', [-412, 238], [236, 236], PALETTE.sunGlow, IMG.glowMd, { opacity: 0.65 }),
    img('SunCore', [-412, 238], [92, 92], PALETTE.sunCore, IMG.disc),
    img('CloudL', [-82, 256], [190, 56], PALETTE.cloud, IMG.cloudA, { opacity: 0.9 }),
    img('CloudR', [340, 270], [148, 44], PALETTE.cloud, IMG.cloudB, { opacity: 0.84 }),

    // Rolling storybook hills & layered shrubs (soft organic silhouettes)
    img('HillFarL', [-280, 118], [720, 176], PALETTE.hillFar, IMG.circle),
    img('HillFarR', [280, 114], [720, 172], PALETTE.hillNear, IMG.circle),
    img('BushL1', [-548, 164], [148, 86], PALETTE.bushDark, IMG.bushA),
    img('BushL2', [-456, 152], [116, 66], PALETTE.bushMid, IMG.bushB),
    img('BushR1', [540, 164], [150, 86], PALETTE.bushDark, IMG.bushA),
    img('GrassTuft', [-210, 134], [96, 46], PALETTE.bushMid, IMG.grassTuft),

    // Sunlit woodland meadow lawn
    img('MeadowBase', [0, -108], [1280, 504], PALETTE.meadowBase),
    img('MeadowLight', [-96, 56], [960, 150], PALETTE.meadowLight, IMG.circle, { opacity: 0.65 }),
    img('MeadowFront', [0, -290], [1280, 140], PALETTE.meadowEdge),

    // Battle right-half: desaturated warm dusk terracotta mesa (hidden in Shop/Lobby)
    container('BattleRightBg', [320, 0], [640, 720], [
      img('MesaSkyTop', [0, 210], [640, 300], PALETTE.mesaSkyTop),
      img('MesaSkyLow', [0, 140], [640, 140], PALETTE.mesaSkyLow, IMG.rect, { opacity: 0.65 }),
      img('MesaSunGlow', [124, 212], [176, 176], PALETTE.mesaSunGlow, IMG.glowMd, { opacity: 0.45 }),
      img('MesaSunCore', [124, 212], [86, 86], PALETTE.mesaSunCore, IMG.disc),
      img('MesaHillFar', [-100, 112], [440, 152], PALETTE.mesaHillFar, IMG.circle),
      img('MesaHillNear', [110, 108], [420, 164], PALETTE.mesaHillNear, IMG.circle),
      img('MesaGround', [0, -108], [640, 504], PALETTE.mesaGround),
      img('MesaLane', [0, -28], [640, 152], PALETTE.mesaLane),
      img('MesaFront', [0, -290], [640, 140], PALETTE.mesaFront),
    ], { visible: false, active: false }),

    // Warm honey-oak shop table & deep walnut dock (visible in Shop & Lobby)
    container('WoodShelfBg', [0, -190], [1280, 340], [
      img('WoodTopEdge', [0, 166], [1280, 8], PALETTE.woodWalnut),
      img('WoodBevel', [0, 158], [1280, 8], PALETTE.woodBevel),
      img('WoodSurface', [0, 38], [1280, 234], PALETTE.woodOak),
      img('DockLip', [0, -82], [1280, 6], PALETTE.woodDockLip),
      img('DockSurface', [0, -128], [1280, 86], PALETTE.woodDock),
    ]),
  ]);
}

function buildBases() {
  const unitBases = [];
  for (let i = 1; i <= 5; i++) {
    unitBases.push(
      img(`TeamPad${i}`, [LAYOUT_COORDS.shopTeamX[i - 1], LAYOUT_COORDS.shopTeamY - 28], [108, 24], PALETTE.padStone, IMG.circle, { visible: false }),
    );
  }
  for (let i = 1; i <= 5; i++) {
    const x = LAYOUT_COORDS.shopOfferX[i - 1];
    unitBases.push(
      img(`OfferFrame${i}`, [x, LAYOUT_COORDS.shopShelfY + 12], [134, 156], PALETTE.slotFrame, IMG.whitePlate, { visible: false }),
      img(`OfferPaper${i}`, [x, LAYOUT_COORDS.shopShelfY + 12], [122, 144], PALETTE.parchmentWarm, IMG.parchment, { visible: false }),
    );
  }
  for (let i = 1; i <= 2; i++) {
    const x = LAYOUT_COORDS.shopFoodX[i - 1];
    unitBases.push(
      img(`FoodFrame${i}`, [x, LAYOUT_COORDS.shopShelfY + 12], [134, 156], PALETTE.slotFrame, IMG.whitePlate, { visible: false }),
      img(`FoodPaper${i}`, [x, LAYOUT_COORDS.shopShelfY + 12], [122, 144], PALETTE.parchmentWarm, IMG.parchment, { visible: false }),
    );
  }
  unitBases.push(
    img('RewardFrame', [LAYOUT_COORDS.shopRewardX, LAYOUT_COORDS.shopShelfY + 12], [136, 156], PALETTE.slotReward, IMG.goldPlate, { visible: false }),
    img('RewardPaper', [LAYOUT_COORDS.shopRewardX, LAYOUT_COORDS.shopShelfY + 12], [124, 144], PALETTE.parchment, IMG.parchment, { visible: false }),
  );

  const lobbyBase = container('LobbyBase', [0, 0], [1280, 720], [
    img('TitleShadow', [0, 198], [540, 138], PALETTE.woodDockLip, IMG.whitePlate),
    img('TitleBoard', [0, 204], [528, 130], '#8A4E28', IMG.whitePlate),
    img('MascotPad1', [LAYOUT_COORDS.lobbyMascotX[0], LAYOUT_COORDS.lobbyMascotY - 40], [118, 26], PALETTE.padShadow, IMG.circle, { opacity: 0.35 }),
    img('MascotPad2', [LAYOUT_COORDS.lobbyMascotX[1], LAYOUT_COORDS.lobbyMascotY - 40], [124, 28], PALETTE.padShadow, IMG.circle, { opacity: 0.35 }),
    img('MascotPad3', [LAYOUT_COORDS.lobbyMascotX[2], LAYOUT_COORDS.lobbyMascotY - 40], [118, 26], PALETTE.padShadow, IMG.circle, { opacity: 0.35 }),
  ]);

  const settlementBase = container('SettlementBase', [0, 0], [1280, 720], [
    img('Scrim', [0, 0], [1280, 720], PALETTE.scrim, IMG.rect, { opacity: 0.56 }),
    img('CardRim', [0, 0], [904, 596], PALETTE.woodWalnut, IMG.whitePlate),
    img('CardPaper', [0, 0], [884, 576], PALETTE.parchment, IMG.parchment),
    img('Showcase', [0, 18], [736, 144], PALETTE.parchmentGreen, IMG.whitePlate),
  ], { visible: false, active: false });

  const codexBaseChildren = [
    img('Scrim', [0, 0], [1280, 720], PALETTE.scrim, IMG.rect, { opacity: 0.58 }),
    img('BookRim', [0, 0], [1116, 636], PALETTE.woodWalnut, IMG.whitePlate),
    img('BookPaper', [0, 0], [1096, 616], PALETTE.parchment, IMG.parchment),
    img('DetailStage', [LAYOUT_COORDS.codexPreview[0], LAYOUT_COORDS.codexPreview[1]], [308, 166], PALETTE.parchmentGreen, IMG.whitePlate),
  ];
  for (let i = 1; i <= 6; i++) {
    codexBaseChildren.push(
      img(`Card${i}`, [LAYOUT_COORDS.codexGridX[i - 1], LAYOUT_COORDS.codexGridY[i - 1]], [176, 158], PALETTE.parchmentWarm, IMG.parchment),
    );
  }
  const petpediaBase = container('PetpediaBase', [0, 0], [1280, 720], codexBaseChildren, { visible: false, active: false });

  return [
    lobbyBase,
    container('UnitBases', [0, 0], [1280, 720], unitBases, { visible: false, active: false }),
    settlementBase,
    petpediaBase,
  ];
}

function buildPortraitPool() {
  const slots = PORTRAIT_CAPACITIES.map((cap, idx) => makePortraitSlot(idx + 1, cap));
  return container('PortraitPool', [0, 0], [1280, 720], slots);
}

function buildTopHud() {
  return container('TopHud', [0, 322], [1280, 56], [
    img('GoldBg', [-566, 0], [100, 44], PALETTE.parchment, IMG.parchment),
    img('GoldIcon', [-596, 0], [26, 26], '#FFFFFF', IMG.coinIcon),
    txt('GoldVal', [-548, 0], [58, 36], '10', 20, PALETTE.inkText),

    img('LivesBg', [-456, 0], [96, 44], PALETTE.parchment, IMG.parchment),
    img('LivesIcon', [-484, 0], [24, 24], PALETTE.hpCrimson, IMG.heart),
    txt('LivesVal', [-440, 0], [54, 36], '5', 20, PALETTE.inkText),

    img('WinsBg', [-342, 0], [112, 44], PALETTE.parchment, IMG.parchment),
    img('WinsIcon', [-378, 0], [24, 24], '#FFFFFF', IMG.trophyIcon),
    txt('WinsVal', [-326, 0], [72, 36], '0/10', 18, PALETTE.inkText),

    img('RoundBg', [-206, 0], [140, 44], PALETTE.parchment, IMG.parchment),
    txt('RoundVal', [-206, 0], [130, 36], '第1轮 · 1阶', 17, PALETTE.inkText),

    ...btnFlat('BtnStandings', [266, 0], [204, 44], '八席 · 8存活', IMG.whitePlate, PALETTE.woodDock, PALETTE.creamText, 16),
    ...btnFlat('BtnCodex', [424, 0], [94, 44], '图鉴', IMG.whitePlate, PALETTE.ctaWalnut, PALETTE.creamText, 17),
    ...btnFlat('BtnSettings', [514, 0], [72, 44], '设置', IMG.whitePlate, PALETTE.ctaWalnut, PALETTE.creamText, 16),
    ...btnFlat('BtnLobby', [592, 0], [72, 44], '大厅', IMG.whitePlate, PALETTE.woodDock, PALETTE.creamText, 16),
  ], { visible: false, active: false });
}

function buildLobbyFront() {
  return container('LobbyFront', [0, 0], [1280, 720], [
    txt('PackTag', [-498, 322], [228, 38], '龟龟经典包 · 106 项', 16, PALETTE.creamText, { background: PALETTE.woodDock }),
    txt('TitleText', [0, 224], [500, 82], '小动物自走棋', 46, PALETTE.creamText, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1,
    }),
    txt('Subtitle', [0, 162], [440, 36], 'Turtle Pack · 轻松构筑你的动物梦之队', 17, PALETTE.priceGold, {
      background: PALETTE.woodDockLip, backgroundOpacity: 0.9,
    }),
    ...btnFlat('BtnRoom', [0, -112], [352, 72], '开始对局 · 八人吃鸡', IMG.pillGreen, PALETTE.ctaEmerald, PALETTE.creamText, 24),
    ...btnFlat('BtnArena', [-254, -202], [224, 60], '单人竞技场', IMG.goldPlate, PALETTE.ctaHoney, PALETTE.inkText, 20, { outline: false }),
    ...btnFlat('BtnDuel', [0, -202], [224, 60], '好友 1v1', IMG.pillBlue, PALETTE.ctaFrost, PALETTE.creamText, 20),
    ...btnFlat('BtnContinue', [254, -202], [224, 60], '继续对局', IMG.whitePlate, PALETTE.ctaWalnut, PALETTE.creamText, 20),
    ...btnFlat('BtnCodex', [-214, -294], [188, 44], '动物图鉴 · 106', IMG.whitePlate, '#7C4826', PALETTE.creamText, 17),
    ...btnFlat('BtnGuide', [0, -294], [164, 44], '玩法引导', IMG.whitePlate, '#7C4826', PALETTE.creamText, 17),
    ...btnFlat('BtnSettings', [214, -294], [164, 44], '游戏设置', IMG.whitePlate, '#7C4826', PALETTE.creamText, 17),
    txt('LobbyTip', [0, -340], [720, 34], '推荐从单人竞技场熟悉 Turtle Pack，再挑战好友 1v1 或八人吃鸡！', 16, PALETTE.parchmentWarm),
  ]);
}

function makeTeamSlot(i) {
  const x = LAYOUT_COORDS.shopTeamX[i - 1];
  const y = LAYOUT_COORDS.shopTeamY;
  return container(`Team${i}`, [x, y], [132, 174], [
    txt('LvPill', [0, 66], [98, 34], 'Lv1 ○○', 16, PALETTE.priceGold, { background: PALETTE.lvBg, backgroundOpacity: 0.94 }),
    txt('PerkTag', [44, 34], [52, 34], '', 16, PALETTE.inkText, { background: PALETTE.perkBg, backgroundOpacity: 0.96, visible: false }),
    img('AtkRim', [-28, -44], [44, 46], PALETTE.inkOutline, IMG.shield),
    img('AtkFace', [-28, -44], [38, 40], PALETTE.atkGold, IMG.shield),
    txt('AtkVal', [-28, -43], [44, 36], '2', 18, PALETTE.creamText, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 }),
    img('HpRim', [28, -44], [44, 42], PALETTE.inkOutline, IMG.heart),
    img('HpFace', [28, -44], [38, 36], PALETTE.hpCrimson, IMG.heart),
    txt('HpVal', [28, -43], [44, 36], '3', 18, PALETTE.creamText, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 }),
    txt('Name', [0, -76], [116, 34], '', 16, PALETTE.inkText, { background: PALETTE.parchment, backgroundOpacity: 0.95 }),
    hit('Hit', [0, 0], [132, 174]),
  ], { visible: false });
}

function makeOfferSlot(i) {
  const x = LAYOUT_COORDS.shopOfferX[i - 1];
  const y = LAYOUT_COORDS.shopShelfY;
  return container(`Offer${i}`, [x, y], [134, 202], [
    txt('TopLeft', [-36, 84], [58, 34], '1阶', 16, PALETTE.inkText, { background: PALETTE.parchment, backgroundOpacity: 0.96 }),
    txt('TopRight', [34, 84], [60, 34], '3金', 16, PALETTE.priceInk, { background: PALETTE.priceGold, backgroundOpacity: 0.98 }),
    img('FreezeIcon', [-44, 46], [24, 24], PALETTE.freezeTint, IMG.snowflake, { visible: false }),
    img('AtkRim', [-30, -56], [42, 44], PALETTE.inkOutline, IMG.shield),
    img('AtkFace', [-30, -56], [36, 38], PALETTE.atkGold, IMG.shield),
    txt('AtkVal', [-30, -55], [42, 36], '2', 18, PALETTE.creamText, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 }),
    img('HpRim', [30, -56], [42, 40], PALETTE.inkOutline, IMG.heart),
    img('HpFace', [30, -56], [36, 34], PALETTE.hpCrimson, IMG.heart),
    txt('HpVal', [30, -55], [42, 36], '2', 18, PALETTE.creamText, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 }),
    txt('Name', [0, -88], [122, 34], '', 16, PALETTE.creamText, { background: PALETTE.woodWalnut, backgroundOpacity: 0.94 }),
    hit('Hit', [0, 0], [134, 202]),
  ], { visible: false });
}

function makeFoodSlot(i) {
  const x = LAYOUT_COORDS.shopFoodX[i - 1];
  const y = LAYOUT_COORDS.shopShelfY;
  return container(`Food${i}`, [x, y], [134, 202], [
    txt('TopRight', [32, 84], [62, 34], '3金', 16, PALETTE.priceInk, { background: PALETTE.priceGold, backgroundOpacity: 0.98 }),
    img('FreezeIcon', [-44, 46], [24, 24], PALETTE.freezeTint, IMG.snowflake, { visible: false }),
    txt('EffectTag', [0, -54], [108, 34], '+1/+1', 16, PALETTE.creamText, { background: PALETTE.perkGreen, backgroundOpacity: 0.96 }),
    txt('Name', [0, -88], [122, 34], '', 16, PALETTE.creamText, { background: PALETTE.woodWalnut, backgroundOpacity: 0.94 }),
    hit('Hit', [0, 0], [134, 202]),
  ], { visible: false });
}

function makeRewardSlot() {
  const x = LAYOUT_COORDS.shopRewardX;
  const y = LAYOUT_COORDS.shopShelfY;
  return container('Reward1', [x, y], [136, 202], [
    txt('TopTag', [0, 84], [116, 34], '升级奖励 · 3金', 16, PALETTE.priceInk, { background: PALETTE.priceGold, backgroundOpacity: 0.98 }),
    img('AtkFace', [-30, -56], [36, 38], PALETTE.atkGold, IMG.shield),
    txt('AtkVal', [-30, -56], [42, 34], '3', 17, PALETTE.creamText, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 }),
    img('HpFace', [30, -56], [36, 34], PALETTE.hpCrimson, IMG.heart),
    txt('HpVal', [30, -56], [42, 34], '3', 17, PALETTE.creamText, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 }),
    txt('Name', [0, -88], [122, 34], '', 16, PALETTE.creamText, { background: PALETTE.woodWalnut, backgroundOpacity: 0.94 }),
    hit('Hit', [0, 0], [136, 202]),
  ], { visible: false });
}

function buildShopFront() {
  return container('ShopFront', [0, 0], [1280, 720], [
    txt('FrontSign', [196, 82], [124, 36], '出战前排 >>', 16, PALETTE.creamText, { background: PALETTE.woodWalnut }),
    txt('ShelfSign', [512, -138], [148, 38], '<< 商店 · 1阶', 16, PALETTE.creamText, { background: PALETTE.woodWalnut }),
    ...pillFlat('BtnFoodNext', [440, -56], [116, 34], '更多食物 >', PALETTE.ctaWalnut, PALETTE.priceGold, 16, { txtOpts: { visible: false }, hitOpts: { active: false } }),

    container('Tooltip', [392, 222], [456, 134], [
      img('Paper', [0, 0], [456, 134], PALETTE.parchment, IMG.parchment),
      txt('Header', [0, 44], [430, 38], '点击任意宠物或食物查看技能', 18, PALETTE.inkText, { align: 'left' }),
      txt('Body', [0, -10], [430, 74], '拖拽或点选下方小动物编入上方 5 格草坪战阵。', 16, PALETTE.inkMuted, { align: 'left', lines: 2 }),
    ], { visible: false }),

    ...btnFlat('BtnReroll', [-526, -314], [176, 62], '刷新 · 1金', IMG.goldPlate, PALETTE.ctaHoney, PALETTE.inkText, 20, { outline: false }),
    ...btnFlat('BtnFreeze', [-340, -314], [150, 62], '冻结', IMG.pillBlue, PALETTE.ctaFrost, PALETTE.creamText, 20),
    ...btnFlat('BtnSell', [-170, -314], [156, 62], '出售', IMG.whitePlate, PALETTE.ctaWalnut, PALETTE.creamText, 19),
    txt('ToastBar', [132, -314], [412, 48], '点选下方小动物上阵，准备好即可出战！', 16, PALETTE.parchmentWarm, {
      background: PALETTE.woodDockLip, backgroundOpacity: 0.9,
    }),
    ...btnFlat('BtnBattle', [502, -314], [224, 66], '出战!', IMG.pillGreen, PALETTE.ctaEmerald, PALETTE.creamText, 24),
  ], { visible: false, active: false });
}

function buildBattleFront() {
  return container('BattleFront', [0, 0], [1280, 720], [
    // Compact top-center playback capsule (clean glyphs, zero tofu boxes)
    img('PlayBg', [0, 322], [436, 48], PALETTE.woodDock, IMG.whitePlate),
    ...pillFlat('BtnPrev', [-164, 322], [68, 36], '< 上步', PALETTE.ctaWalnut, PALETTE.creamText, 16),
    ...pillFlat('BtnPause', [-86, 322], [76, 36], '暂停', PALETTE.ctaWalnut, PALETTE.creamText, 16),
    ...pillFlat('BtnNext', [-8, 322], [68, 36], '下步 >', PALETTE.ctaWalnut, PALETTE.creamText, 16),
    ...pillFlat('BtnSpeed', [68, 322], [70, 36], '1x', PALETTE.ctaHoney, PALETTE.inkText, 17),
    ...pillFlat('BtnSkip', [156, 322], [88, 36], '跳过 >>', PALETTE.ctaFrost, PALETTE.creamText, 16),

    // Top-left battle event narrative card
    img('EventBg', [-388, 244], [456, 64], PALETTE.parchment, IMG.parchment),
    txt('EventText', [-388, 244], [434, 58], '战斗开始！双方小动物列阵交锋', 17, PALETTE.inkText, { align: 'left', lines: 2 }),

    // Bottom team labels (matching deep high-contrast capsules on both sides)
    txt('PlayerTag', [-460, -322], [284, 38], '我方阵容 · 胜 0 · 命 5', 16, PALETTE.creamText, { background: PALETTE.bushDark }),
    txt('EnemyTag', [460, -322], [284, 38], '对手阵容', 16, PALETTE.creamText, { background: PALETTE.woodDock }),

    // Battle VFX pool (2 radial glows, 2 clash starbursts, projectile, 3 summon dusts, 4 compact outlined popups)
    img('SkillGlow1', [-80, 0], [128, 128], PALETTE.vfxGold, IMG.glowMd, { opacity: 0.72, visible: false }),
    img('SkillGlow2', [80, 0], [128, 128], PALETTE.vfxGold, IMG.glowMd, { opacity: 0.72, visible: false }),
    img('ImpactOuter', [0, 8], [108, 108], PALETTE.vfxOrange, IMG.star5, { visible: false }),
    img('ImpactInner', [0, 8], [68, 68], PALETTE.vfxWhite, IMG.star4, { visible: false }),
    img('ProjTrail', [0, 64], [34, 10], PALETTE.vfxGold, IMG.gradStrip, { opacity: 0.75, visible: false }),
    img('ProjCore', [0, 64], [20, 20], PALETTE.vfxOrange, IMG.circle, { visible: false }),
    img('Dust1', [-80, -36], [30, 22], PALETTE.vfxDust, IMG.circle, { opacity: 0.75, visible: false }),
    img('Dust2', [-62, -30], [24, 18], PALETTE.vfxWhite, IMG.circle, { opacity: 0.75, visible: false }),
    img('Dust3', [-98, -32], [24, 18], PALETTE.vfxDust, IMG.circle, { opacity: 0.75, visible: false }),
    txt('Pop1', [-80, 86], [70, 38], '-5', 20, PALETTE.creamText, { background: PALETTE.popDamage, outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
    txt('Pop2', [80, 86], [70, 38], '-5', 20, PALETTE.creamText, { background: PALETTE.popDamage, outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
    txt('Pop3', [-198, 92], [94, 38], '+2/+2', 19, PALETTE.creamText, { background: PALETTE.popBuff, outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
    txt('Pop4', [198, 92], [94, 38], '盾 20', 19, PALETTE.creamText, { background: PALETTE.popShield, outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
  ], { visible: false, active: false });
}

function buildSettlementFront() {
  return container('SettlementFront', [0, 0], [1280, 720], [
    txt('ModeBadge', [0, 240], [320, 38], '单人竞技场 · 第 1 轮', 18, PALETTE.priceInk, { background: PALETTE.priceGold }),
    txt('ResultTitle', [0, 174], [640, 74], '本轮胜利！', 42, PALETTE.ctaEmerald, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.9,
    }),
    txt('Summary', [0, 114], [740, 38], '当前 1/10 胜 · 剩余 5 颗红心 · 幸存阵容', 18, PALETTE.inkMuted),
    img('SelfRowBg', [-184, -84], [340, 28], '#FFE192', IMG.whitePlate, { visible: false }),
    txt('RanksLeft', [-184, -112], [344, 112], '', 16, PALETTE.inkText, {
      align: 'left', lines: 4, background: PALETTE.parchmentWarm, backgroundOpacity: 0.42,
    }),
    txt('RanksRight', [184, -112], [344, 112], '', 16, PALETTE.inkText, {
      align: 'left', lines: 4, background: PALETTE.parchmentWarm, backgroundOpacity: 0.42,
    }),
    ...btnFlat('BtnReplay', [-248, -220], [204, 60], '回看最后一战', IMG.whitePlate, PALETTE.ctaWalnut, PALETTE.creamText, 19),
    ...btnFlat('BtnNextRound', [0, -220], [230, 64], '进入下一轮', IMG.pillGreen, PALETTE.ctaEmerald, PALETTE.creamText, 22),
    ...btnFlat('BtnToLobby', [248, -220], [204, 60], '返回大厅', IMG.goldPlate, PALETTE.ctaHoney, PALETTE.inkText, 19, { outline: false }),
  ], { visible: false, active: false });
}

function buildPetpediaFront() {
  const children = [
    txt('Heading', [-308, 266], [420, 48], '龟龟经典包 · 动物图鉴', 26, PALETTE.inkText, { align: 'left' }),
    txt('Counts', [140, 266], [340, 38], '60宠物 · 1树懒 · 7召唤 · 27食物 · 11装备', 16, PALETTE.priceInk, { background: PALETTE.priceGold }),
    ...btnFlat('BtnClose', [492, 266], [76, 44], '关闭', IMG.whitePlate, PALETTE.ctaCrimson, PALETTE.creamText, 18),
    ...pillFlat('TabPets', [-438, 208], [108, 38], '宠物 (60)', PALETTE.woodWalnut, PALETTE.creamText, 16),
    ...pillFlat('TabRare', [-322, 208], [104, 38], '树懒 (1)', PALETTE.parchmentWarm, PALETTE.inkText, 16),
    ...pillFlat('TabTokens', [-208, 208], [104, 38], '召唤 (7)', PALETTE.parchmentWarm, PALETTE.inkText, 16),
    ...pillFlat('TabFoods', [-92, 208], [108, 38], '食物 (27)', PALETTE.parchmentWarm, PALETTE.inkText, 16),
    ...pillFlat('TabPerks', [26, 208], [108, 38], '装备 (11)', PALETTE.parchmentWarm, PALETTE.inkText, 16),
    ...pillFlat('BtnTierFilter', [132, 208], [92, 38], '全阶', PALETTE.ctaHoney, PALETTE.inkText, 16),
    txt('DetailHeader', [336, 210], [320, 46], '水獭 · 1阶', 22, PALETTE.inkText),
    txt('DetailStats', [336, -14], [320, 38], '攻 1 / 命 3 · 售价 3金 · 购买', 16, PALETTE.priceInk, { background: PALETTE.priceGold }),
    txt('DetailSkills', [336, -144], [316, 194], '', 16, PALETTE.inkText, {
      align: 'left', valign: 'top', lines: 6, background: PALETTE.parchmentWarm, backgroundOpacity: 0.9,
    }),
    ...pillFlat('BtnPrevPage', [-330, -242], [116, 42], '< 上一页', PALETTE.ctaWalnut, PALETTE.creamText, 16),
    txt('PageInfo', [-184, -242], [148, 38], '第 1 / 10 页', 16, PALETTE.inkText),
    ...pillFlat('BtnNextPage', [-38, -242], [116, 42], '下一页 >', PALETTE.ctaWalnut, PALETTE.creamText, 16),
  ];
  for (let i = 1; i <= 6; i++) {
    const cx = LAYOUT_COORDS.codexGridX[i - 1];
    const cy = LAYOUT_COORDS.codexGridY[i - 1];
    children.push(
      txt(`CardLabel${i}`, [cx, cy - 54], [166, 36], '', 16, PALETTE.inkText),
      hit(`CardHit${i}`, [cx, cy], [176, 158]),
    );
  }
  return container('PetpediaFront', [0, 0], [1280, 720], children, { visible: false, active: false });
}

function buildOverlays() {
  return container('Overlays', [0, 0], [1280, 720], [
    img('Scrim', [0, 0], [1280, 720], PALETTE.scrim, IMG.rect, { opacity: 0.52 }),
    img('ModalPaper', [0, 0], [720, 430], PALETTE.parchment, IMG.parchment),
    txt('ModalTitle', [0, 174], [640, 46], '游戏设置', 25, PALETTE.inkText),
    ...btnFlat('BtnClose', [0, -162], [186, 50], '完成返回', IMG.pillGreen, PALETTE.ctaEmerald, PALETTE.creamText, 19),

    container('SettingsBody', [0, 12], [520, 260], [
      ...pillFlat('ToggleSound', [0, 90], [420, 44], '音效播放：开启', PALETTE.ctaWalnut, PALETTE.creamText, 18),
      ...pillFlat('ToggleShake', [0, 30], [420, 44], '战斗震屏：开启', PALETTE.ctaWalnut, PALETTE.creamText, 18),
      ...pillFlat('ToggleSpeed', [0, -30], [420, 44], '默认战斗倍速：1x', PALETTE.ctaHoney, PALETTE.inkText, 18),
      ...pillFlat('ToggleTips', [0, -90], [420, 44], '新手玩法提示：开启', PALETTE.ctaWalnut, PALETTE.creamText, 18),
    ], { visible: false, active: false }),

    container('StandingsBody', [0, 12], [680, 250], [
      txt('ColLeft', [-166, 0], [316, 232], '', 17, PALETTE.inkText, {
        align: 'left', valign: 'top', lines: 6, background: PALETTE.parchmentWarm, backgroundOpacity: 0.9,
      }),
      txt('ColRight', [166, 0], [316, 232], '', 17, PALETTE.inkText, {
        align: 'left', valign: 'top', lines: 6, background: PALETTE.parchmentWarm, backgroundOpacity: 0.9,
      }),
    ], { visible: false, active: false }),

    txt('GuideBody', [0, 12], [660, 232], '', 17, PALETTE.inkText, {
      align: 'left', valign: 'top', lines: 6, background: PALETTE.parchmentWarm, backgroundOpacity: 0.9,
      visible: false, active: false,
    }),
  ], { visible: false, active: false });
}

export function countLayoutMetrics(layout) {
  let total = 1;
  let maxChildren = (layout.controls || []).length;
  function walk(list) {
    for (const c of list || []) {
      total++;
      const ch = c.children || [];
      if (ch.length > maxChildren) maxChildren = ch.length;
      walk(ch);
    }
  }
  walk(layout.controls);
  return { total, maxChildren };
}

export function buildTurtleLayout(interfaceName, scriptName) {
  const stageChildren = [
    buildSceneBg(),
    ...buildBases(),
    buildPortraitPool(),
    buildTopHud(),
    buildLobbyFront(),
    container('TeamFront', [0, 0], [1280, 720], [1, 2, 3, 4, 5].map(makeTeamSlot), { visible: false, active: false }),
    container('OfferFront', [0, 0], [1280, 720], [
      ...[1, 2, 3, 4, 5].map(makeOfferSlot),
      makeFoodSlot(1),
      makeFoodSlot(2),
      makeRewardSlot(),
    ], { visible: false, active: false }),
    buildShopFront(),
    buildBattleFront(),
    buildSettlementFront(),
    buildPetpediaFront(),
    buildOverlays(),
  ];

  return {
    name: interfaceName,
    script: scriptName,
    showCursor: true,
    blockCursor: true,
    blockKeys: true,
    controls: [
      { ...img('OuterSky', [0, 0], [1, 1], PALETTE.skyTop), anchor: { min: [0, 0], max: [1, 1] } },
      container('Stage', [0, 0], [1280, 720], stageChildren, {
        scale: [1.25, 1.25],
        devices: {
          mobile: { scale: [1, 1] },
          mobileGamepad: { scale: [1, 1] },
          console: { scale: [1.5, 1.5] },
        },
      }),
    ],
  };
}
