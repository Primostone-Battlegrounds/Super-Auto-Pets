// Full 16:9 adaptive native Miliastra UI layout for Turtle Pack v4 (Wave 1).
// Unified across all 5 screens:
//   - Luminous storybook pasture sky/horizon gradient, grass-to-sand fringe & warm wood timber dock
//   - Native single-sprite 3D beveled CTAs (107360/107175/107176/107178/107268/107315/107341)
//   - Global graphical info system (110018 fist, 103102/100186 hearts, 105077 coin, 105020 3D ice cube)
//   - Dedicated 44-layer Tooltip PreviewPortrait (independent of 13-slot PortraitPool, reused by Petpedia)
//   - Single contextual Shop BtnCtxAction (Freeze/Unfreeze/Sell) + 9-slice warm parchment ToastBg
//   - Total controls <= 996 (< 1,000 official single-group limit; maxChildren 45 <= 48)

import { IMG, PALETTE, btn3D, btnFlat, btnIconFloat, container, hit, img, pillFlat, txt } from './turtle_theme.mjs';

export const PORTRAIT_CAPACITIES = [44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 20, 20];
export const WIDGET_BUDGET_CAP = 996;
export const MAX_DIRECT_CHILDREN = 48;
export const GIL_BUDGET_BYTES = 5 * 1024 * 1024;

export const LAYOUT_COORDS = {
  shopTeamX: [48, -96, -240, -384, -528],
  shopTeamY: 58,
  shopOfferX: [-536, -390, -244, -98, 48],
  shopFoodX: [208, 354],
  shopRewardX: 512,
  shopShelfY: -146,
  battlePlayerX: [-80, -198, -316, -434, -552],
  battleEnemyX: [80, 198, 316, 434, 552],
  battleY: -18,
  lobbyMascotX: [-210, 0, 210],
  lobbyMascotY: 58,
  settlementX: [-240, -120, 0, 120, 240],
  settlementY: 26,
  codexGridX: [-376, -184, 8, -376, -184, 8],
  codexGridY: [88, 88, 88, -88, -88, -88],
  codexPreview: [336, 92],
};

function makePortraitLayers(layers) {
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
  return children;
}

function makePortraitSlot(index, layers) {
  const children = makePortraitLayers(layers);
  // Frontline Slot1..4 keep 1-layer FlashOverlay; Slot5..13 use renderer's built-in silhouette layer-tint hit-flash.
  if (index <= 4 && layers > 20) {
    children.push({
      name: 'FlashOverlay',
      kind: 'image',
      image: IMG.glowMd,
      colour: PALETTE.vfxWhite,
      opacity: 0,
      position: [0, 0],
      size: [94, 94],
      active: true,
      visible: false,
    });
  }
  return container(`Slot${index}`, [0, 0], [108, 108], children, { visible: false });
}

function buildSceneBg() {
  return container('SceneBg', [0, 0], [1280, 720], [
    // Far layer: luminous sky-to-horizon gradient, sun far-left, fluffy storybook clouds & rolling distant crest
    img('SkyGrad', [0, 212], [1280, 296], PALETTE.skyHorizon, IMG.skyGrad, { opacity: 0.72, rotation: 180 }),
    img('SunCore', [-512, 238], [96, 96], PALETTE.sunCore, IMG.disc),
    img('CloudL', [328, 250], [210, 62], PALETTE.cloud, IMG.cloudA, { opacity: 0.92 }),
    img('CloudR', [-304, 254], [156, 78], PALETTE.cloud, IMG.cloudTall, { opacity: 0.88 }),
    img('MtnFarL', [-410, 178], [420, 118], PALETTE.mtnFarL, IMG.grassTuft, { opacity: 0.54 }),

    // Rolling storybook hill & vibrant pastel pasture lawn
    img('HillFarL', [0, 118], [1280, 184], PALETTE.hillFar, IMG.circle),
    img('MeadowBase', [0, -108], [1280, 504], PALETTE.meadowBase),

    // Midground pasture props anchored cleanly along the y=144 horizon
    img('TreeL', [-576, 178], [98, 122], PALETTE.bushDark, IMG.pineTree, { opacity: 0.92 }),
    img('BushMidL', [-498, 148], [114, 46], PALETTE.bushMid, IMG.bushA, { opacity: 0.94 }),
    img('FenceProp', [556, 148], [116, 50], PALETTE.fenceWood, IMG.fence, { opacity: 0.92 }),

    // Battle right-half: reusable biome pool (Dusk Canyon / Twilight Pine / Amethyst Cavern, hidden in Shop/Lobby)
    container('BattleRightBg', [320, 0], [640, 720], [
      img('MesaSkyTop', [0, 210], [640, 300], PALETTE.mesaSkyTop),
      img('BiomeSkyGrad', [0, 210], [640, 300], PALETTE.mesaSkyHorizon, IMG.skyGrad, { opacity: 0.45, rotation: 180 }),
      img('BiomePeakL', [-118, 178], [248, 132], PALETTE.mesaPeakL, IMG.triangle, { opacity: 0.84 }),
      img('BiomePeakR', [174, 186], [272, 146], PALETTE.mesaPeakR, IMG.triangle, { opacity: 0.80 }),
      img('MesaHillNear', [40, 108], [560, 172], PALETTE.mesaHillNear, IMG.circle),
      img('MesaGround', [0, -108], [640, 504], PALETTE.mesaGround),
      img('BiomePropA', [236, 168], [98, 108], PALETTE.mesaProp, IMG.boulder, { opacity: 0.94 }),
      img('BiomeSeam', [-318, 0], [18, 720], PALETTE.vfxWhite, IMG.gradStrip, { opacity: 0.36 }),
    ], { visible: false, active: false }),

    // Warm sunlit sandy-ochre shop ground & grounded 9-slice wood timber action dock (visible in Shop & Lobby)
    container('WoodShelfBg', [0, -196], [1280, 328], [
      img('WoodSurface', [0, 42], [1280, 244], PALETTE.woodOak),
      img('DockSurface', [0, -122], [1280, 84], PALETTE.woodDock, IMG.woodPlate),
    ]),

    // Tufted meadow grass fringe bridging the lawn (#78C257) and sandy shop ground (#E2CFA8)
    img('ShopGrassFringeL', [-312, -28], [656, 40], PALETTE.grassFringe, IMG.grassTuft, { opacity: 0.96 }),
    img('ShopGrassFringeR', [312, -28], [656, 40], PALETTE.grassFringe, IMG.grassTuft, { opacity: 0.96 }),

    // Foreground meadow wildflower clusters framing left & right edges (visible in Lobby & Battle)
    img('FgFlower', [-566, 14], [56, 52], '#FFFFFF', IMG.flowerOrange, { opacity: 0.96 }),
    img('FgFlowerR', [566, 14], [56, 52], '#FFFFFF', IMG.flowerPurple, { opacity: 0.96 }),
  ]);
}

function buildBases() {
  const unitBases = [];
  for (let i = 1; i <= 5; i++) {
    unitBases.push(
      img(`TeamPad${i}`, [LAYOUT_COORDS.shopTeamX[i - 1], LAYOUT_COORDS.shopTeamY - 34], [116, 22], PALETTE.padStone, IMG.circle, { visible: false }),
    );
  }
  // Cardless shop: pets, foods & rewards stand directly on grounded stone stepping pads (IMG.circle, never .imageType!)
  for (let i = 1; i <= 5; i++) {
    const x = LAYOUT_COORDS.shopOfferX[i - 1];
    unitBases.push(
      img(`OfferFrame${i}`, [x, LAYOUT_COORDS.shopShelfY - 34], [116, 22], PALETTE.padStone, IMG.circle, { visible: false }),
    );
  }
  for (let i = 1; i <= 2; i++) {
    const x = LAYOUT_COORDS.shopFoodX[i - 1];
    unitBases.push(
      img(`FoodFrame${i}`, [x, LAYOUT_COORDS.shopShelfY - 34], [116, 22], PALETTE.padStone, IMG.circle, { visible: false }),
    );
  }
  unitBases.push(
    img('RewardFrame', [LAYOUT_COORDS.shopRewardX, LAYOUT_COORDS.shopShelfY - 34], [116, 22], PALETTE.slotReward, IMG.circle, { visible: false }),
  );

  const modalScrim = img('ModalScrim', [0, 0], [1280, 720], PALETTE.scrim, IMG.rect, { opacity: 0.52, visible: false, active: false });

  const settlementBase = container('SettlementBase', [0, 0], [1280, 720], [
    img('CardPaper', [0, 0], [892, 584], PALETTE.parchment, IMG.parchment),
    img('Showcase', [0, 26], [736, 132], PALETTE.parchmentGreen, IMG.whitePlate),
  ], { visible: false, active: false });

  const codexBaseChildren = [
    img('BookPaper', [0, 0], [1104, 624], PALETTE.parchment, IMG.parchment),
    img('DetailStage', [LAYOUT_COORDS.codexPreview[0], LAYOUT_COORDS.codexPreview[1]], [308, 166], PALETTE.parchmentGreen, IMG.whitePlate),
  ];
  for (let i = 1; i <= 6; i++) {
    codexBaseChildren.push(
      img(`Card${i}`, [LAYOUT_COORDS.codexGridX[i - 1], LAYOUT_COORDS.codexGridY[i - 1]], [176, 158], PALETTE.parchmentWarm, IMG.parchment),
    );
  }
  const petpediaBase = container('PetpediaBase', [0, 0], [1280, 720], codexBaseChildren, { visible: false, active: false });

  // Z-order: ModalScrim -> SettlementBase/PetpediaBase -> UnitBases so UnitBases can back Settlement & Petpedia 3D buttons at +0 widgets.
  return [
    modalScrim,
    settlementBase,
    petpediaBase,
    container('UnitBases', [0, 0], [1280, 720], unitBases, { visible: false, active: false }),
  ];
}

function buildPortraitPool() {
  const slots = PORTRAIT_CAPACITIES.map((cap, idx) => makePortraitSlot(idx + 1, cap));
  return container('PortraitPool', [0, 0], [1280, 720], slots);
}

function buildTopHud() {
  return container('TopHud', [0, 322], [1280, 56], [
    img('GoldBg', [-566, 0], [100, 44], PALETTE.floatDark, IMG.whitePlate, { opacity: 0.72 }),
    img('GoldIcon', [-596, 0], [26, 26], '#FFFFFF', IMG.coin),
    txt('GoldVal', [-548, 0], [58, 36], '10', 20, PALETTE.creamText),

    img('LivesBg', [-454, 0], [114, 44], PALETTE.floatDark, IMG.whitePlate, { opacity: 0.72 }),

    img('WinsBg', [-338, 0], [108, 44], PALETTE.floatDark, IMG.whitePlate, { opacity: 0.72 }),
    img('WinsIcon', [-372, 0], [24, 24], '#FFFFFF', IMG.trophyIcon),
    txt('WinsVal', [-322, 0], [68, 36], '0/10', 18, PALETTE.creamText),

    img('RoundBg', [-218, 0], [116, 44], PALETTE.floatDark, IMG.whitePlate, { opacity: 0.72 }),
    img('RoundIcon', [-252, 0], [22, 22], '#FFFFFF', IMG.hourglass),
    txt('RoundVal', [-202, 0], [72, 36], '第1轮', 18, PALETTE.creamText, { align: 'left' }),

    img('BtnStandingsBg', [344, 0], [160, 44], PALETTE.floatDark, IMG.whitePlate, { opacity: 0.72 }),
    img('BtnStandingsAliveIcon', [286, 0], [22, 22], PALETTE.creamText, IMG.aliveIcon),
    img('BtnStandingsRankIcon', [336, 0], [22, 22], '#FFD966', IMG.crown),
    txt('BtnStandingsLabel', [364, 0], [124, 36], '8          #1', 17, PALETTE.creamText, { align: 'left' }),
    hit('BtnStandingsHit', [344, 0], [160, 44]),

    ...btnIconFloat('BtnCodex', [464, 0], [48, 44], IMG.codexIcon),
    ...btnIconFloat('BtnSettings', [524, 0], [48, 44], IMG.settingsIcon),
    ...btnIconFloat('BtnLobby', [584, 0], [48, 44], IMG.lobbyIcon),
  ], { visible: false, active: false });
}

function buildLobbyFront(friendDuel) {
  return container('LobbyFront', [0, 0], [1280, 720], [
    img('BrandBunting', [0, 326], [640, 56], '#FFF8E6', IMG.bunting, { opacity: 0.92 }),
    img('BrandMedallion', [-198, 250], [56, 56], PALETTE.lvGold, IMG.pawMedallion, { opacity: 0.96 }),
    txt('TitleText', [0, 250], [520, 88], '小动物自走棋', 50, PALETTE.creamText, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.95,
    }),
    txt('Subtitle', [0, 188], [420, 36], '收集可爱小动物，轻松搭阵自动对战', 17, PALETTE.inkText, {
      background: PALETTE.parchmentWarm, backgroundOpacity: 0.88,
    }),
    // Equal-weight side-by-side native single-sprite 3D beveled mode cards (BtnRoom precedes BtnArena).
    ...btn3D('BtnRoom', [212, -114], [380, 96], '八人锦标赛\n1真人 + 7 AI 同场混战', IMG.btnTeal, PALETTE.plateNative, PALETTE.creamText, 20, { lines: 2 }),
    ...pillFlat('BtnAbandon', [286, -104], [142, 48], '放弃本局', PALETTE.ctaDanger, PALETTE.creamText, 16, {
      outline: true,
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    ...btn3D('BtnArena', [-212, -114], [380, 96], '单人竞技场\n十胜闯关 自由配队', IMG.btnGreen, PALETTE.plateNative, PALETTE.creamText, 20, { lines: 2 }),
    ...(friendDuel ? [
      ...pillFlat('BtnDuel', [0, -214], [220, 48], '好友 1v1', PALETTE.ctaWalnutLight, PALETTE.inkText, 18),
    ] : []),
    ...btn3D('BtnContinue', [-56, -104], [488, 76], '继续对局', IMG.btnGold, PALETTE.plateNative, PALETTE.creamText, 21, {
      bgOpts: { visible: false, active: false },
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    ...pillFlat('BtnCodex', [-300, -288], [176, 46], '动物图鉴', PALETTE.ctaWalnutLight, PALETTE.inkText, 17),
    ...pillFlat('BtnGuide', [-100, -288], [176, 46], '玩法指引', PALETTE.ctaWalnutLight, PALETTE.inkText, 17),
    ...pillFlat('BtnSettings', [100, -288], [176, 46], '游戏设置', PALETTE.ctaWalnutLight, PALETTE.inkText, 17),
    ...pillFlat('BtnExit', [300, -288], [176, 46], '退出游戏', PALETTE.ctaDanger, PALETTE.creamText, 17, { outline: true }),
    txt('LobbyTip', [0, -338], [760, 34], '选择模式即可开玩，对局进度自动保存', 16, PALETTE.creamText, {
      outline: true, outlineColour: '#3A1F0E', outlineOpacity: 0.78,
    }),
  ]);
}

function makeTeamSlot(i) {
  const x = LAYOUT_COORDS.shopTeamX[i - 1];
  const y = LAYOUT_COORDS.shopTeamY;
  return container(`Team${i}`, [x, y], [132, 180], [
    txt('LvPill', [0, 68], [78, 34], 'Lv1 ○○', 16, PALETTE.lvGold, {
      background: PALETTE.lvDarkBg, backgroundOpacity: 0.78,
      outline: true, outlineColour: '#181008', outlineOpacity: 0.9,
    }),
    img('PerkIcon', [-42, 34], [28, 28], '#FFFFFF', IMG.perkHoney, { visible: false }),
    img('AtkFace', [-36, -44], [38, 38], '#F2A824', IMG.atkFist),
    txt('AtkVal', [-36, -43], [40, 36], '2', 17, '#FFFDF5', { outline: true, outlineColour: '#281408', outlineOpacity: 1 }),
    img('HpFace', [36, -44], [36, 34], '#FFFFFF', IMG.heart),
    txt('HpVal', [36, -43], [40, 36], '3', 17, PALETTE.creamText, { outline: true, outlineColour: '#3A1216', outlineOpacity: 1 }),
    hit('Hit', [0, 0], [132, 174]),
  ], { visible: false });
}

function makeOfferSlot(i) {
  const x = LAYOUT_COORDS.shopOfferX[i - 1];
  const y = LAYOUT_COORDS.shopShelfY;
  return container(`Offer${i}`, [x, y], [136, 180], [
    txt('TopLeft', [-34, 66], [48, 34], '★1', 16, PALETTE.creamText, {
      background: '#4C8B48', backgroundOpacity: 0.94,
      outline: true, outlineColour: '#1C361A', outlineOpacity: 0.9,
    }),
    txt('TopRight', [32, 66], [56, 34], '3 ', 16, PALETTE.priceInk, { align: 'right', background: PALETTE.priceGold, backgroundOpacity: 0.96 }),
    img('CoinIcon', [16, 66], [18, 18], '#FFFFFF', IMG.coin),
    img('FreezeIcon', [0, 8], [106, 106], PALETTE.freezeTint, IMG.iceCube, { opacity: 0.72, visible: false }),
    img('AtkFace', [-36, -44], [38, 38], '#F2A824', IMG.atkFist),
    txt('AtkVal', [-36, -43], [40, 36], '2', 17, '#FFFDF5', { outline: true, outlineColour: '#281408', outlineOpacity: 1 }),
    img('HpFace', [36, -44], [36, 34], '#FFFFFF', IMG.heart),
    txt('HpVal', [36, -43], [40, 36], '2', 17, PALETTE.creamText, { outline: true, outlineColour: '#3A1216', outlineOpacity: 1 }),
    hit('Hit', [0, 0], [132, 174]),
  ], { visible: false });
}

function makeFoodSlot(i) {
  const x = LAYOUT_COORDS.shopFoodX[i - 1];
  const y = LAYOUT_COORDS.shopShelfY;
  return container(`Food${i}`, [x, y], [136, 180], [
    img('FreezeIcon', [0, 10], [92, 92], PALETTE.freezeTint, IMG.iceCube, { opacity: 0.72, visible: false }),
    txt('TopRight', [32, 66], [56, 34], '3 ', 16, PALETTE.priceInk, { align: 'right', background: PALETTE.priceGold, backgroundOpacity: 0.96 }),
    img('CoinIcon', [16, 66], [18, 18], '#FFFFFF', IMG.coin),
    hit('Hit', [0, 0], [132, 174]),
  ], { visible: false });
}

function makeRewardSlot() {
  const x = LAYOUT_COORDS.shopRewardX;
  const y = LAYOUT_COORDS.shopShelfY;
  return container('Reward1', [x, y], [138, 180], [
    txt('TopTag', [0, 66], [118, 34], ' 奖励      3', 16, PALETTE.priceInk, { align: 'left', background: PALETTE.priceGold, backgroundOpacity: 0.96 }),
    img('CoinIcon', [26, 66], [18, 18], '#FFFFFF', IMG.coin),
    img('AtkFace', [-36, -44], [38, 38], '#F2A824', IMG.atkFist),
    txt('AtkVal', [-36, -43], [40, 36], '3', 17, '#FFFDF5', { outline: true, outlineColour: '#281408', outlineOpacity: 1 }),
    img('HpFace', [36, -44], [36, 34], '#FFFFFF', IMG.heart),
    txt('HpVal', [36, -43], [40, 36], '3', 17, PALETTE.creamText, { outline: true, outlineColour: '#3A1216', outlineOpacity: 1 }),
    hit('Hit', [0, 0], [132, 174]),
  ], { visible: false });
}

function buildShopFront(solo) {
  return container('ShopFront', [0, 0], [1280, 720], [
    txt('FrontSign', [194, 108], [136, 34], '我方前排', 16, PALETTE.inkOutline, { background: PALETTE.shopSignBg, backgroundOpacity: 0.94 }),
    ...pillFlat('BtnFoodNext', [440, -56], [116, 34], '更多食物 ›', PALETTE.ctaParchment, PALETTE.inkText, 16, { txtOpts: { visible: false }, hitOpts: { active: false } }),

    // Global graphical Tooltip with dedicated 44-layer PreviewPortrait (+53 controls, reused by Petpedia at +0)
    container('Tooltip', [-240, 12], [388, 128], [
      img('Paper', [0, 0], [388, 128], PALETTE.parchment, IMG.parchment),
      txt('Header', [-58, 42], [244, 34], '点击任意宠物或食物查看技能', 17, PALETTE.inkText, { align: 'left' }),
      txt('TipTierVal', [92, 42], [54, 34], '★1', 16, PALETTE.creamText, {
        background: '#4C8B48', backgroundOpacity: 0.94,
      }),
      img('TipCoinIcon', [134, 42], [20, 20], '#FFFFFF', IMG.coin),
      txt('TipCoinVal', [166, 42], [44, 34], '3', 17, PALETTE.inkText, { align: 'left' }),
      txt('Body', [0, -16], [360, 82], '拖拽或点选下方小动物编入上方草坪战阵。', 16, PALETTE.inkMuted, { align: 'left', valign: 'top', lines: 3 }),
      img('PreviewBg', [0, -56], [364, 94], PALETTE.parchmentInset, IMG.parchmentSoft, { visible: false }),
      container('PreviewPortrait', [-132, -52], [76, 76], makePortraitLayers(44), { visible: false }),
      img('PreviewPerkIcon', [-102, -32], [24, 24], '#FFFFFF', IMG.perkChili, { visible: false }),
      img('PreviewAtkFace', [-156, -84], [26, 26], '#F2A824', IMG.atkFist, { visible: false }),
      txt('PreviewAtkVal', [-156, -83], [34, 34], '1', 16, '#FFFDF5', {
        outline: true, outlineColour: '#281408', outlineOpacity: 1, visible: false,
      }),
      img('PreviewHpFace', [-108, -84], [26, 24], '#FFFFFF', IMG.heart, { visible: false }),
      txt('PreviewHpVal', [-108, -83], [34, 34], '1', 16, PALETTE.creamText, {
        outline: true, outlineColour: '#3A1216', outlineOpacity: 1, visible: false,
      }),
      txt('PreviewName', [46, -32], [248, 34], '', 17, PALETTE.inkText, { align: 'left', visible: false }),
      txt('PreviewDesc', [46, -72], [248, 52], '', 16, PALETTE.inkMuted, { align: 'left', valign: 'top', lines: 2, visible: false }),
    ], { visible: false }),

    ...btn3D('BtnReroll', [-526, -314], [176, 58], '刷新 1', IMG.btnBlue, PALETTE.plateNative, PALETTE.creamText, 20, { labelX: -512, labelW: 124 }),
    img('BtnRerollCoin', [-576, -314], [24, 24], '#FFFFFF', IMG.coin),

    // R-C unified strictly-contextual Freeze / Unfreeze / Sell 3D beveled button + shared icon (snowflake / coin)
    ...btn3D('BtnCtxAction', [-332, -314], [168, 58], '冻结', IMG.btnBlue, PALETTE.plateNative, PALETTE.creamText, 20, {
      labelX: -314,
      labelW: 118,
      bgOpts: { visible: false, active: false },
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    img('BtnSellCoin', [-384, -314], [24, 24], '#FFFFFF', IMG.coin, { visible: false }),

    // Warm 9-slice parchment pill behind ToastBar (hidden cleanly when empty)
    img('ToastBg', [12, -314], [480, 54], PALETTE.parchmentWarm, IMG.parchmentSoft, { opacity: 0.90, visible: false }),
    txt('ToastBar', [12, -314], [456, 54], '', 16, PALETTE.inkText, { lines: 2, visible: false }),
    ...pillFlat('BtnCoachSkip', [322, -314], [104, 42], '跳过引导', PALETTE.ctaWalnutLight, PALETTE.inkMuted, 16, {
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    ...btn3D('BtnBattle', [502, -314], [224, 62], '出战！', IMG.btnGreen, PALETTE.plateNative, PALETTE.creamText, 24, {
      hitOpts: solo ? { size: [224, 82] } : undefined,
    }),
  ], { visible: false, active: false });
}

function buildBattleFront() {
  return container('BattleFront', [0, 0], [1280, 720], [
    // Translucent dark floating playback icon controls (v3.0.0)
    ...btnIconFloat('BtnPrev', [-128, 322], [54, 42], IMG.prevIcon),
    ...btnIconFloat('BtnPause', [-64, 322], [54, 42], IMG.pauseIcon),
    ...btnIconFloat('BtnNext', [0, 322], [54, 42], IMG.nextIcon),
    ...btnFlat('BtnSpeed', [64, 322], [58, 42], '1x', IMG.whitePlate, PALETTE.floatDark, PALETTE.creamText, 18, {
      bgOpts: { opacity: 0.72 },
    }),
    ...btnIconFloat('BtnSkip', [128, 322], [54, 42], IMG.skipIcon),

    // Compact translucent dark narrative / coach banner (hidden on plain melee attack/damage)
    txt('EventText', [0, 246], [420, 62], '', 17, PALETTE.creamText, {
      align: 'centre', lines: 2, background: PALETTE.floatDark, backgroundOpacity: 0.74, visible: false,
    }),

    // Both-sides bottom Battle HUD labels & Enemy real stats (R-E: single EnemyHeartVal spans all 3 icons)
    txt('PlayerTag', [-218, -322], [176, 36], '我方阵容', 16, PALETTE.creamText, { align: 'right' }),
    txt('EnemyTag', [226, -322], [188, 36], '镜像战队', 16, PALETTE.creamText, { align: 'left' }),
    img('EnemyHeartIcon', [362, -322], [22, 22], '#FFFFFF', IMG.heart, { visible: false }),
    img('EnemyWinIcon', [450, -322], [22, 22], '#FFFFFF', IMG.trophyIcon, { visible: false }),
    img('EnemyRoundIcon', [538, -322], [22, 22], '#FFFFFF', IMG.hourglass, { visible: false }),
    txt('EnemyHeartVal', [496, -322], [236, 34], '', 17, PALETTE.creamText, { align: 'left', visible: false }),

    // Battle VFX pool (2 glows, clash starburst, projectile/arc, 2 summon dusts, 4 borderless wide outlined popups)
    img('SkillGlow1', [-80, 0], [128, 128], PALETTE.vfxGold, IMG.glowMd, { opacity: 0.72, visible: false }),
    img('SkillGlow2', [80, 0], [128, 128], PALETTE.vfxGold, IMG.glowMd, { opacity: 0.72, visible: false }),
    img('ImpactOuter', [0, 8], [108, 108], PALETTE.vfxOrange, IMG.star5, { visible: false }),
    img('ImpactInner', [0, 8], [68, 68], PALETTE.vfxWhite, IMG.star4, { visible: false }),
    img('ProjTrail', [0, 64], [34, 10], PALETTE.vfxGold, IMG.gradStrip, { opacity: 0.75, visible: false }),
    img('ProjCore', [0, 64], [20, 20], PALETTE.vfxOrange, IMG.circle, { visible: false }),
    img('Dust1', [-80, -36], [30, 22], PALETTE.vfxDust, IMG.circle, { opacity: 0.75, visible: false }),
    img('Dust2', [-62, -30], [24, 18], PALETTE.vfxWhite, IMG.circle, { opacity: 0.75, visible: false }),
    txt('Pop1', [-80, 86], [126, 40], '-5', 24, PALETTE.popDamage, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
    txt('Pop2', [80, 86], [126, 40], '-5', 24, PALETTE.popDamage, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
    txt('Pop3', [-198, 92], [136, 40], '攻+2 命+2', 20, PALETTE.popBuff, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
    txt('Pop4', [198, 92], [126, 40], '盾 20', 22, PALETTE.popShield, { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false }),
  ], { visible: false, active: false });
}

function buildSettlementFront(solo) {
  return container('SettlementFront', [0, 0], [1280, 720], [
    txt('ModeBadge', [0, 244], [320, 38], '单人竞技场 第 1 轮', 18, PALETTE.priceInk, { background: PALETTE.priceGold }),
    txt('ResultTitle', [0, 184], [640, 74], '本轮胜利！', 42, PALETTE.ctaPrimary, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.85,
    }),

    // Graphical Stats Ribbon: Trophy + Wins | 5 Dynamic Hearts | Hourglass + Round/Showcase heading
    img('WinIcon', [-252, 122], [28, 28], '#FFFFFF', IMG.trophyIcon),
    img('RoundIcon', [132, 122], [24, 24], '#FFFFFF', IMG.hourglass),

    ...pillFlat('BtnReplay', [-248, -226], [204, 58], '回看最后一战', PALETTE.ctaTeal, PALETTE.creamText, 19, { outline: true }),
    ...btn3D('BtnNextRound', [0, -226], [236, 62], '进入下一轮', IMG.btnGreen, PALETTE.plateNative, PALETTE.creamText, 22),
    ...pillFlat('BtnToLobby', [248, -226], [204, 58], '返回大厅', PALETTE.ctaWalnut, PALETTE.inkText, 19, {
      // Keep the enlarged hit clear of the return confirmation button.
      hitOpts: solo ? { size: [204, 82], pivot: [0.5, 0.625] } : undefined,
    }),
  ], { visible: false, active: false });
}

function buildPetpediaFront() {
  const children = [
    txt('Heading', [-308, 266], [420, 48], '动物图鉴', 26, PALETTE.inkText, { align: 'left' }),
    ...pillFlat('BtnClose', [492, 266], [76, 44], '返回', PALETTE.ctaWalnut, PALETTE.inkText, 18),
    ...pillFlat('TabPets', [-466, 208], [102, 38], '宠物 (60)', PALETTE.ctaPrimary, PALETTE.creamText, 16),
    ...pillFlat('TabRare', [-359, 208], [96, 38], '树懒 (1)', PALETTE.ctaWalnut, PALETTE.inkText, 16),
    ...pillFlat('TabTokens', [-255, 208], [96, 38], '召唤 (7)', PALETTE.ctaWalnut, PALETTE.inkText, 16),
    ...pillFlat('TabFoods', [-148, 208], [102, 38], '食物 (27)', PALETTE.ctaWalnut, PALETTE.inkText, 16),
    ...pillFlat('TabPerks', [-38, 208], [102, 38], '装备 (11)', PALETTE.ctaWalnut, PALETTE.inkText, 16),
    ...pillFlat('BtnTierFilter', [69, 208], [96, 38], '全部阶位', PALETTE.ctaParchment, PALETTE.inkText, 16),
    txt('DetailHeader', [262, 208], [160, 44], '水獭', 22, PALETTE.inkText, { align: 'left' }),
    txt('DetailTierVal', [378, 208], [58, 34], '★1', 16, PALETTE.creamText, {
      background: '#4C8B48', backgroundOpacity: 0.94,
    }),
    img('DetailCoinIcon', [430, 208], [22, 22], '#FFFFFF', IMG.coin),
    txt('DetailCoinVal', [466, 208], [44, 34], '3', 18, PALETTE.inkText, { align: 'left' }),
    txt('DetailStats', [336, -14], [308, 38], '攻 1 命 3 购买触发', 16, PALETTE.priceInk, { background: PALETTE.priceGold }),
    txt('DetailSkills', [340, -144], [304, 194], '', 16, PALETTE.inkText, {
      align: 'left', valign: 'top', lines: 6, background: PALETTE.parchmentWarm, backgroundOpacity: 0.92,
    }),
    ...pillFlat('BtnPrevPage', [-330, -242], [116, 42], '‹ 上一页', PALETTE.ctaWalnut, PALETTE.inkText, 16),
    txt('PageInfo', [-184, -242], [148, 38], '第 1 / 10 页', 16, PALETTE.inkText),
    ...pillFlat('BtnNextPage', [-38, -242], [116, 42], '下一页 ›', PALETTE.ctaWalnut, PALETTE.inkText, 16),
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
  const plates = [];
  for (let i = 1; i <= 7; i++) {
    plates.push(img(`OverlayPlate${i}`, [0, -168], [186, 48], PALETTE.plateNative, IMG.btnIvory, { visible: false }));
  }
  return container('Overlays', [0, 0], [1280, 720], [
    img('Scrim', [0, 0], [1280, 720], PALETTE.scrim, IMG.rect, { opacity: 0.52 }),
    hit('ScrimHit', [0, 0], [1280, 720], { active: false }),
    img('ModalPaper', [0, 0], [760, 444], PALETTE.parchment, IMG.parchment),
    ...plates,
    txt('ModalTitle', [0, 180], [640, 46], '游戏设置', 25, PALETTE.inkText),
    ...pillFlat('BtnClose', [0, -168], [186, 48], '返回', PALETTE.ctaPrimary, PALETTE.creamText, 19),
    ...pillFlat('BtnConfirm', [118, -168], [186, 48], '返回大厅', PALETTE.ctaDanger, PALETTE.creamText, 19, {
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    ...pillFlat('NameCommit', [0, -168], [224, 48], '确认并出战', PALETTE.ctaPrimary, PALETTE.creamText, 20, {
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),

    container('SettingsBody', [0, 10], [520, 286], [
      ...pillFlat('ToggleSound', [0, 104], [430, 42], '音频：全开（音乐+音效）', PALETTE.ctaWalnut, PALETTE.inkText, 17),
      ...pillFlat('ToggleShake', [0, 52], [430, 42], '战斗震屏：开启', PALETTE.ctaWalnut, PALETTE.inkText, 17),
      ...pillFlat('ToggleFlash', [0, 0], [430, 42], '护眼弱闪：关闭', PALETTE.ctaWalnut, PALETTE.inkText, 17),
      ...pillFlat('ToggleSpeed', [0, -52], [430, 42], '默认战斗倍速：1x', PALETTE.ctaWalnut, PALETTE.inkText, 17),
      ...pillFlat('ToggleTips', [0, -104], [430, 42], '新手引导：开启', PALETTE.ctaWalnut, PALETTE.inkText, 17),
    ], { visible: false, active: false }),

    txt('GuideBody', [0, 12], [660, 240], '', 17, PALETTE.inkText, {
      align: 'left', valign: 'top', lines: 6, background: PALETTE.parchmentWarm, backgroundOpacity: 0.92,
      visible: false, active: false,
    }),
  ], { visible: false, active: false });
}

// Shared mutually-exclusive 8-row structured standings table (reused by Live Standings Drawer & Settlement).
// R-D: Flat 32-child container (<= 48 maxChildren): 8 rows x (RowText + Heart + Trophy + Life).
function buildStandingsTable() {
  const rowY = [57, 19, -19, -57];
  const children = [];
  for (let i = 1; i <= 8; i++) {
    const cx = i <= 4 ? -176 : 176;
    const ry = rowY[i <= 4 ? i - 1 : i - 5];
    children.push(
      txt(`Row${i}Text`, [cx, ry], [338, 34], '', 16, PALETTE.inkText, {
        align: 'left', background: PALETTE.parchmentWarm, backgroundOpacity: 0.94, visible: false,
      }),
      img(`Row${i}Heart`, [cx + 46, ry], [18, 18], '#FFFFFF', IMG.heart, { visible: false }),
      img(`Row${i}Trophy`, [cx + 118, ry], [18, 18], '#FFFFFF', IMG.trophyIcon, { visible: false }),
      txt(`Row${i}Life`, [cx + 114, ry], [110, 34], '', 16, PALETTE.inkText, { align: 'left', visible: false }),
    );
  }
  return container('StandingsTable', [0, -118], [720, 152], children, { visible: false, active: false });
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

export function buildTurtleLayout(interfaceName, scriptName, { friendDuel, formal } = {}) {
  const enableFriendDuel = typeof friendDuel === 'boolean' ? friendDuel : (formal === undefined ? false : !formal);
  const stageChildren = [
    buildSceneBg(),
    ...buildBases(),
    buildPortraitPool(),
    buildTopHud(),
    buildLobbyFront(enableFriendDuel),
    container('TeamFront', [0, 0], [1280, 720], [1, 2, 3, 4, 5].map(makeTeamSlot), { visible: false, active: false }),
    container('OfferFront', [0, 0], [1280, 720], [
      ...[1, 2, 3, 4, 5].map(makeOfferSlot),
      makeFoodSlot(1),
      makeFoodSlot(2),
      makeRewardSlot(),
    ], { visible: false, active: false }),
    buildShopFront(!enableFriendDuel),
    buildBattleFront(),
    buildSettlementFront(!enableFriendDuel),
    buildPetpediaFront(),
    // Battle and settlement share these controls within the native control budget.
    txt('WinVal', [-196, 122], [78, 36], '0/10', 19, PALETTE.inkText, { align: 'left', visible: false }),
    img('Heart1', [-64, 122], [26, 26], '#FFFFFF', IMG.heart, { visible: false }),
    img('Heart2', [-32, 122], [26, 26], '#FFFFFF', IMG.heart, { visible: false }),
    img('Heart3', [0, 122], [26, 26], '#FFFFFF', IMG.heart, { visible: false }),
    img('Heart4', [32, 122], [26, 26], '#FFFFFF', IMG.heart, { visible: false }),
    img('Heart5', [64, 122], [26, 26], '#FFFFFF', IMG.heart, { visible: false }),
    txt('Summary', [236, 122], [182, 36], '第 1 轮 本轮阵容', 17, PALETTE.inkMuted, { align: 'left', visible: false }),
    buildOverlays(),
    buildStandingsTable(),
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
