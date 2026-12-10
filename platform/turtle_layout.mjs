// Full 16:9 adaptive two-group native Miliastra UI layout for SAP Baton 2.
//   - Group 1 (AutoPetsTurtleV3) mounts the entry script; Group 2 paints above it and is scriptless.
//   - Combined Group 1 + Group 2 <= 1,200 physical controls; maxDirectChildren <= 48 in every container
//   - Unified MeadowBackdrop (bright sky, clouds, faceted mountains, forest, meadow, organic ochre dirt roads)
//   - Dedicated 13-slot PortraitPool (11x44L + 2x20L) + 44L Tooltip PreviewPortrait + 15 cross-page shared nodes in Group 1

import {
  IMG,
  PALETTE,
  btnBattleKey,
  btnFlat,
  btnIconOrange,
  btnOrange,
  btnSecondary,
  container, cupParts, shelfDie, shopShelfSign,
  hit,
  img,
  pillFlat,
  primaryPlate,
  txt,
} from './turtle_theme.mjs';
import { composeTurtleSoloLayout } from './turtle_solo_layout.mjs';
export { SOLO_WIDGET_BUDGET_CAP, serializeTurtleSoloProjection, turtleSoloControlPath } from './turtle_solo_layout.mjs';

export const PORTRAIT_CAPACITIES = [44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 20, 20];
export const WIDGET_BUDGET_CAP = 956;
export const OVERLAY_WIDGET_BUDGET_CAP = 244;
export const TOTAL_WIDGET_BUDGET_CAP = 1200;
export const MAX_DIRECT_CHILDREN = 48;
export const GIL_BUDGET_BYTES = 5 * 1024 * 1024;

// Unified Geometry SSOT (1280x720 Logical -> Miliastra Stage center-origin Y-up, Math.round).
// Mirrored identically in platform/turtle_ui_common.lua (M.COORDS).
export const LAYOUT_COORDS = {
  // Shop Team slots (business slot 1 = rightmost frontline, matching prototype teamSlots[4..0])
  shopTeamX: [96, 0, -96, -192, -288],
  shopTeamY: 83,
  shopTeamHitSize: [92, 152],
  // Shop Offer / Food / Reward slots (non-overlapping on 108.8px pitch)
  shopOfferX: [-365, -256, -147, -38, 70],
  shopFoodX: [224, 333],
  shopRewardX: 454,
  shopShelfY: -132,
  shopOfferHitSize: [100, 152],
  shopTier: { x: -70, y: -1, w: 100, h: 48 },
  shopStats: { x: 27, y: -44, faceSize: [40, 38], valueSize: [48, 44] },
  // Legacy dual-group (--with-friend) tooltip geometry (360px) and --solo 1080p white sticker tooltip (300px).
  shopTooltip: { x: 0, y: 0, w: 360, h: 144, subjectX: -137, subjectFromTop: 36 },
  shopTooltipSolo: { x: 0, y: 0, w: 300, h: 144, subjectX: -118, subjectFromTop: 22 },
  // Shop bottom bar & centered context action / drop zone
  shopReroll: { x: -491, y: -304, w: 276, h: 102 },
  shopBattle: { x: 440, y: -304, w: 378, h: 102 },
  shopCtxSingle: { x: 62, y: -304, w: 372, h: 102 },
  shopCtxLeft: { x: -116, y: -304, w: 216, h: 88 },
  shopCtxRight: { x: 116, y: -304, w: 216, h: 102 },
  shopToast: {
    y: -225, innerHeight: 40, rimInset: 3, textInset: 12, maxLift: 4,
    singleWidth: 560, splitWidth: 580, splitTextX: -55, splitTextWidth: 438,
    skipX: 223, skipFace: [96, 32], skipHit: [104, 44], shelfBottom: -198,
  },
  namePicker: {
    wordsX: [-384, 0, 384], wordsY: [96, -101], wordSize: [288, 94],
    title: [0, 319, 540, 64],
    preview: [-306, -307, 550, 70], commit: [491, -304, 238, 86],
    shadow: [0, -43, 144, 50],
  },
  // Battle 5v5 slots (business slot 1 = frontline near center, pitch 102.4px)
  battlePlayerX: [-109, -211, -314, -416, -518],
  battleEnemyX: [109, 211, 314, 416, 518],
  battleY: -120,
  // Battle 5-key playback bar: 80x78, gap 36, top 18 -> Stage Y = +303
  battleKeysX: [-232, -116, 0, 116, 232],
  battleKeysY: 303,
  battleKeySize: [80, 78],
  // Battle fixed bottom HUD (Left: -620..-124, Right: +124..+620, Y = -322, H = 46)
  battleHudY: -322,
  battleHudH: 46,
  battleHudLeft: { x: -372, w: 496 },
  battleHudRight: { x: 372, w: 496 },
  // Home idle parade mascots (clear of center buttons)
  lobbyMascotX: [-516, -400, -285, 285, 400, 516],
  lobbyMascotY: -237,
  // Settlement 5-slot business lineup strip
  settlementX: [-280, -140, 0, 140, 280],
  settlementY: 16,
  // Almanac compact tier strips + fixed detail pane
  codexGridX: [-270, -149, -28, 93],
  codexGridY: [136, 38, -60, -158],
  codexTierRowsY: [110, 38, -34, -106, -178, -250],
  codexPageSize: 8,
  codexPreview: [346, 136],
  // Leaderboard 8 single-column rows
  standingsRowY: [207, 146, 85, 24, -37, -98, -159, -220],
};
const legacyTeam = { shopTeamX: [160, 38, -83, -205, -326], shopTeamY: 56, shopTeamHitSize: [104, 152] };
export const soloCodex = {
  columnsX: [-298, -119, 60, 239, 418],
  petRowsY: [91, -70],
  specialPetRowsY: [62, -154],
  petPanel: [60, 5, 888, 310],
  specialPetPanel: [60, -84, 888, 488],
  foodY: -246,
  preview: [-451, 270],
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

// Staggered edge lobes break the horizon of a compact native road strip.
// All static dimensions stay strictly inside 1280x720 (offPhoneCanvas === undefined); runtime widens for battle shake overscan.
function buildOrganicRoad(name, y, height, opts = {}, meadowVerge = false) {
  const edgeY = Math.round(height / 2) - 5;
  const includeRim = name === 'RoadLower';
  return container(name, [0, y], [1280, height], [
    ...(includeRim ? [img('Rim', [0, -2], [1280, height], PALETTE.dirtRoadEdge, IMG.rect)] : []),
    img('Fill', [0, 0], [1280, height - 4], PALETTE.dirtRoadMain, IMG.rect),
    img('Lobe1', [-455, edgeY], [250, 22], PALETTE.dirtRoadMain, IMG.circle),
    img('Lobe2', [-40, edgeY + 2], [290, 20], PALETTE.dirtRoadMain, IMG.circle),
    img('Lobe3', [410, edgeY], [270, 22], PALETTE.dirtRoadMain, IMG.circle),
    img('Lobe4', [-385, -edgeY], [260, 20], PALETTE.dirtRoadMain, IMG.circle),
    img('Lobe5', [45, -edgeY - 2], [285, 22], PALETTE.dirtRoadMain, IMG.circle),
    img('Lobe6', [460, -edgeY], [245, 20], PALETTE.dirtRoadMain, IMG.circle),
    ...(meadowVerge ? [
      img('PastureFence', [-377, edgeY + 8], [104, 40], '#EFDCB1', IMG.fence),
      img('VergeDaisies', [-388, edgeY + 6], [30, 21], '#FFF2C9', IMG.flower),
      img('VergeBloom', [348, -edgeY - 3], [24, 17], '#FFEAC4', IMG.flowerOrange),
    ] : []),
  ], opts);
}

function buildSceneBg(soloPresentation = false) {
  return container('SceneBg', [0, 0], [1280, 720], [
    img('SkyGrad', [0, 150], [1280, 420], PALETTE.skyHorizon, IMG.skyGrad, { rotation: 180 }),
    container('Clouds', [0, 0], [1280, 720], [
      ...(soloPresentation ? [
        img('Sun', [104, 239], [54, 74], PALETTE.sunCore, IMG.circle, { opacity: 0.92 }),
      ] : []),
      img('CloudL', [-344, 222], [208, 88], PALETTE.cloud, IMG.cloudTall, { opacity: 0.96 }),
      img('CloudM', [-44, 244], [170, 68], PALETTE.cloud, IMG.cloudTall, { opacity: 0.96 }),
      img('CloudR', [309, 219], [310, 110], PALETTE.cloud, IMG.cloudTall, { opacity: 0.96 }),
    ]),

    container('MountainRidge', [0, 0], [1280, 720], [
      img('PeakL', [-395, 132], [398, 134], PALETTE.mtnMid, IMG.triangle),
      img('PeakML', [-195, 157], [341, 178], PALETTE.mtnMid, IMG.triangle),
      img('PeakMR', [144, 147], [454, 154], PALETTE.mtnMid, IMG.triangle),
      img('PeakR', [391, 139], [380, 141], PALETTE.mtnMid, IMG.triangle),
      img('FacetML', [-207, 161], [145, 140], PALETTE.mtnLight, IMG.triangle),
      img('FacetMR', [167, 144], [221, 129], PALETTE.mtnShadow, IMG.triangle),
    ]),

    // 3-tier mixed-sprite forest canopy (105136 asymmetric crown, 105098 slender pine spire, 105137 jagged tufts, 105135 double-hump)
    // Cooler crowns recede behind the warmer middle foliage and darker foreground.
    container('ForestBack', [0, 0], [1280, 720], [
      img('FarL', [-320, 194], [400, 134], PALETTE.forestFarBushTint, IMG.bushB),
      img('FarM', [-145, 192], [74, 134], PALETTE.forestFarPineTint, IMG.pineTree),
      img('FarR', [300, 194], [420, 136], PALETTE.forestFarBushTint, IMG.bushB),
      img('MidL', [-345, 174], [410, 118], PALETTE.forestMidTuftTint, IMG.grassTuft),
      img('MidM', [10, 186], [460, 130], PALETTE.forestMidTuftTint, IMG.grassTuft),
      img('MidR', [345, 174], [410, 118], PALETTE.forestMidBushATint, IMG.bushA),
      img('NearL', [-345, 156], [410, 92], PALETTE.forestNearTuftTint, IMG.grassTuft),
      img('NearM', [0, 154], [450, 94], PALETTE.forestNearBushATint, IMG.bushA),
      img('NearR', [345, 156], [410, 92], PALETTE.forestNearTuftTint, IMG.grassTuft),
    ]),

    // Unified sunlit meadow, horizon shadow lip & alternating mowed grass stripes across Home, Shop, and Battle
    img('MeadowBase', [0, -105], [1280, 510], PALETTE.meadowBase, IMG.rect),
    img('MeadowShadowLip', [0, 143], [1280, 14], PALETTE.meadowShadowLip, IMG.rect, { opacity: 0.9 }),
    img('GrassStripe1', [0, -32], [1280, 30], PALETTE.meadowLight, IMG.rect, { opacity: 0.84 }),
    img('GrassStripe2', [0, -76], [1280, 26], PALETTE.meadowDeep, IMG.rect, { opacity: 0.72 }),
    ...(soloPresentation ? [img('MeadowStripe3', [0, -214], [1280, 28], PALETTE.meadowLight, IMG.rect, { opacity: 0.82 })] : []),

    // Organic ochre dirt roads: RoadUpper (Home parade / Shop team / Battle track) + RoadLower (Shop shelf / Solo split-biome right)
    buildOrganicRoad('RoadUpper', 50, 108, {}, soloPresentation),
    buildOrganicRoad('RoadLower', -138, 108, { visible: false, active: false }),

    // Organic jagged #192E0E foreground bush silhouettes in Shop; repurposed as mowed battle meadow stripes in Battle
    img('BottomBushL', [-400, -252], [476, 72], PALETTE.darkGrassTuftTint, IMG.grassTuft, { visible: false }),
    img('BottomBushM', [0, -254], [476, 68], PALETTE.darkGrassTuftTint, IMG.grassTuft, { visible: false }),
    img('BottomBushR', [400, -252], [476, 72], PALETTE.darkGrassTuftTint, IMG.grassTuft, { visible: false }),

    // Decorative Shop battle wooden sign (repurposed in Battle & restored cleanly on Shop/Lobby return).
    img('SignBattlePost', [282, 106], [14, 46], PALETTE.woodSignPost, IMG.rect, { visible: false }),
    img('SignBattleBoard', [282, 137], [94, 36], PALETTE.woodSignFill, IMG.rect, { rotation: -6, visible: false }),
  ]);
}

function buildBases(soloPresentation) {
  const team = soloPresentation ? LAYOUT_COORDS : legacyTeam;
  const unitBases = [];
  for (let i = 1; i <= 5; i++) {
    unitBases.push(
      img(`TeamPad${i}`, [team.shopTeamX[i - 1], team.shopTeamY - 22], soloPresentation ? [88, 50] : [86, 48], PALETTE.padStone, soloPresentation ? IMG.formationStone : IMG.circle, { visible: false }),
    );
  }
  // Each shelf offer sits on the same carved stone as the team, in a shallower profile.
  const shelfSprite = soloPresentation ? IMG.formationStone : IMG.circle;
  const shelfSize = soloPresentation ? [90, 38] : [84, 48];
  for (let i = 1; i <= 5; i++) {
    const x = LAYOUT_COORDS.shopOfferX[i - 1];
    unitBases.push(
      img(`OfferFrame${i}`, [x, LAYOUT_COORDS.shopShelfY - 22], shelfSize, PALETTE.padStone, shelfSprite, { visible: false }),
    );
  }
  for (let i = 1; i <= 2; i++) {
    const x = LAYOUT_COORDS.shopFoodX[i - 1];
    unitBases.push(
      img(`FoodFrame${i}`, [x, LAYOUT_COORDS.shopShelfY - 22], shelfSize, PALETTE.padStone, shelfSprite, { visible: false }),
    );
  }
  unitBases.push(
    img('RewardFrame', [LAYOUT_COORDS.shopRewardX, LAYOUT_COORDS.shopShelfY - 22], shelfSize, PALETTE.slotReward, shelfSprite, { visible: false }),
  );
  const modalScrim = img('ModalScrim', [0, 0], [1280, 720], PALETTE.scrim, IMG.rect, { opacity: 0.44, visible: false, active: false });
  // SettlementBase sits in Group 1 BELOW PortraitPool so 44L/20L lineup animals render cleanly ON TOP of card paper!
  const settlementBase = container('SettlementBase', [0, 0], [1280, 720], [
    img('CardPaper', [0, 0], [820, 562], PALETTE.settleNavy, IMG.roundedPlate),
    img('HeaderRibbon', [0, 280], [380, 58], PALETTE.actionGold, IMG.roundedPlate),
    img('EmblemIcon', [0, 168], [64, 64], '#FFFFFF', IMG.winMark),
  ], { visible: false, active: false });

  // Paint tier strips below the shared catalog portraits.
  const [panelX, panelY, panelW, panelH] = soloCodex.petPanel;
  const codexBaseChildren = soloPresentation ? [
    img('BookRim', [0, 0], [1048, 720], PALETTE.dexRim, IMG.roundedPlateMd),
    img('BookPaper', [0, 0], [1040, 720], PALETTE.dexNavy, IMG.roundedPlateMd),
    img('HeaderBg', [0, 265], [1038, 190], PALETTE.dexHeader, IMG.rect),
    img('HeaderDivider', [0, 170], [1038, 3], PALETTE.dexDivider, IMG.rect),
    img('DetailStage', soloCodex.preview, [104, 150], PALETTE.dexStage, IMG.roundedPlate),
    img('NavRail', [-444, -89], [134, 504], PALETTE.dexStage, IMG.roundedPlateMd),
    img('PetPanel', [panelX, panelY], [panelW, panelH], PALETTE.dexStage, IMG.roundedPlateMd),
    img('FoodsPanel', [60, -246], [888, 164], PALETTE.dexStage, IMG.roundedPlateMd),
    img('SelectedTileBg', [soloCodex.columnsX[0], soloCodex.petRowsY[0] - 36], [150, 36],
      PALETTE.orangeFlat, IMG.roundedPlateMd, { visible: false, active: false }),
  ] : [
    img('BookPaper', [0, 0], [1000, 624], PALETTE.parchment, IMG.parchment),
    img('HeaderBg', [0, 276], [1000, 68], PALETTE.modalHeader, IMG.rect),
    img('DetailStage', [346, -24], [278, 520], PALETTE.parchmentWarm, IMG.roundedPlate),
    ...LAYOUT_COORDS.codexGridY.map((y, i) =>
      img(`RowDieBg${i + 1}`, [-106, y], [620, 86], PALETTE.parchmentWarm, IMG.roundedPlate, { visible: false })),
  ];
  const petpediaBase = container('PetpediaBase', [0, 0], [1280, 720], codexBaseChildren, { visible: false, active: false });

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

// Native flat-double master; compact labels and icon actions use 3 px seams.
const compactAction = { flatDouble: true, whiteBorder: 3, blackBorder: 3 };

function buildTopHud(projectShopTier) {
  // Parent at (0, +322); child local y = StageY - 322
  const tier = LAYOUT_COORDS.shopTier;
  const pillFill = projectShopTier ? PALETTE.hudPillFill : PALETTE.hudBadgeBg;
  const pillPlate = projectShopTier ? IMG.smallRoundedSquare : IMG.roundedPlate;
  const pillH = projectShopTier ? 50 : 52;
  const pillRimH = 56;
  return container('TopHud', [0, 322], [1280, 56], [
    // Paint the extended round/tier plate before either value.
    ...(projectShopTier ? [img('GoldRim', [-570, -1], [106, pillRimH], PALETTE.hudPillBorder, IMG.roundedPlateMd)] : []),
    img('GoldBg', [-570, -1], [projectShopTier ? 100 : 104, pillH], pillFill, pillPlate),
    img('GoldIcon', [-600, -1], [30, 30], '#FFFFFF', IMG.coin),
    txt('GoldVal', [-550, -1], [58, 46], '10', projectShopTier ? 22 : 26, PALETTE.inkText),

    ...(projectShopTier ? [img('RoundRim', [-128, -1], [238, pillRimH], PALETTE.hudPillBorder, IMG.roundedPlateMd)] : []),
    img('RoundBg', [projectShopTier ? -128 : -190, -1], [projectShopTier ? 232 : 114, pillH], pillFill, pillPlate),
    ...(projectShopTier ? [txt('TierVal', [tier.x, tier.y], [tier.w, tier.h], '', 18, PALETTE.inkText, {
      visible: false,
    })] : []),

    ...(projectShopTier ? [img('WinsRim', [-317, -1], [120, pillRimH], PALETTE.hudPillBorder, IMG.roundedPlateMd)] : []),
    img('WinsBg', [-317, -1], [projectShopTier ? 114 : 122, pillH], pillFill, pillPlate),
    ...(projectShopTier ? cupParts('WinsIcon', -355, -1) : [img('WinsIcon', [-355, -1], [26, 26], '#FFFFFF', IMG.winMark)]),
    txt('WinsVal', [-300, -1], [76, 44], '0/10', projectShopTier ? 22 : 23, PALETTE.inkText),

    ...(projectShopTier ? [img('LivesRim', [-447, -1], [120, pillRimH], PALETTE.hudPillBorder, IMG.roundedPlateMd)] : []),
    img('LivesBg', [-447, -1], [114, pillH], pillFill, pillPlate),
    img('RoundIcon', [-225, -1], [26, 26], '#FFFFFF', IMG.hourglass),
    txt('RoundVal', [-172, -1], [74, 42], '第1轮', 20, PALETTE.inkText, { align: 'left' }),

    // Top-right 4 flat double-bordered orange icon buttons (BtnCodexShine reclaimed)
    ...btnIconOrange('BtnCodex', [424, -1], [50, 50], IMG.codexIcon, { ...compactAction, iconSize: [26, 26], iconTint: PALETTE.battleInk }),

    ...btnIconOrange('BtnStandings', [482, -1], [50, 50], IMG.aliveIcon, { ...compactAction, iconSize: [26, 26], iconTint: PALETTE.battleInk }),
    // The solo battle projection reuses this logical text slot for EnemySide.
    ...(projectShopTier ? [txt('BtnStandingsLabel', [482, -1], [40, 36], '', 18, PALETTE.battleInk, { visible: false })] : []),

    ...btnIconOrange('BtnSettings', [540, -1], [50, 50], IMG.settingsIcon, { ...compactAction, iconSize: [26, 26], iconTint: PALETTE.battleInk }),
    ...btnIconOrange('BtnLobby', [598, -1], [50, 50], IMG.returnArrow, { ...compactAction, iconSize: [26, 26], iconTint: PALETTE.battleInk }),
  ], { visible: false, active: false });
}

function buildLobbyFront(friendDuel, formalPresentation) {
  const plates = formalPresentation ? compactAction : {};
  const ink = formalPresentation ? PALETTE.shopActionInk : PALETTE.primaryInk;
  const orangeLabel = {
    ...plates,
    textColour: formalPresentation ? ink : PALETTE.lobbyButtonInk,
    outline: false,
  };
  return container('LobbyFront', [0, 0], [1280, 720], [
    txt('TitleText', [0, 224], [640, 116], '小动物自走棋', 64, PALETTE.titleGold, {
      bold: true, outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1,
    }),

    // Vertical primary mode stack.
    ...btnOrange('BtnArena', [0, -39], [340, 60], '单人竞技场', 22, { ...orangeLabel,
      labelX: formalPresentation ? -76 : -81, labelW: formalPresentation ? 156 : 144 }),
    img('BtnArenaIcon', [128, -39], [27, 27], ink, IMG.crossedSwords),
    txt('BtnArenaBadge', [24, -39], [54, 24], '10胜', 14, PALETTE.creamText, {
      background: PALETTE.modeBadge, minFontSize: 14, bold: true,
    }),
    ...btnOrange('BtnRoom', [0, -114], [340, formalPresentation ? 60 : 56], '本地八席吃鸡', 21, { ...orangeLabel,
      labelX: formalPresentation ? -76 : -74, labelW: 156, highlight: true }),
    txt('BtnRoomBadge', [43, -114], [66, 24], '1+7 AI', 14, PALETTE.creamText, {
      background: PALETTE.modeBadge, minFontSize: 14, bold: true,
    }),
    ...(friendDuel ? btnOrange('BtnContinue', [-74, -34], [340, 62], '继续对局', 22, { ...orangeLabel,
      bgOpts: { visible: false, active: false },
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }) : []),
    ...(friendDuel ? pillFlat('BtnAbandon', [182, -34], [144, 50], '放弃本局', PALETTE.actionRed, PALETTE.creamText, 17, {
      outline: true,
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }) : []),
    ...(friendDuel ? [
      ...pillFlat('BtnDuel', [-248, -186], [128, 48], '好友 1v1', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
    ] : []),

    // Secondary row: Almanac / Settings / Guide + bottom Exit
    ...btnOrange('BtnCodex', [-89, -186], [162, 54], '图鉴', 20, { ...orangeLabel, labelX: -75, highlight: true }),
    ...btnOrange('BtnSettings', [formalPresentation ? 89 : 90, -186], [162, 54], '设置', 20, { ...orangeLabel, labelX: formalPresentation ? 103 : 104, highlight: true }),
    img('BtnSettingsIcon', [formalPresentation ? 57 : 58, -186], [22, 22], ink, IMG.gearIcon),
    ...btnSecondary('BtnGuide', [formalPresentation ? 89 : 186, -255], [formalPresentation ? 162 : 128, 50], '玩法指引', 18, plates),
    ...btnSecondary('BtnExit', [formalPresentation ? -89 : 0, -255], [formalPresentation ? 162 : 230, 50], '退出游戏', 18, {
      ...plates, labelX: formalPresentation ? -77 : 12, plateTint: formalPresentation ? PALETTE.secondaryCream : PALETTE.homeExit, textColour: ink,
    }),
    img('BtnExitIcon', [formalPresentation ? -141 : -52, -255], [22, 22], ink, IMG.exitArrow),
    txt('LobbyTip', [0, -323], [760, 34], '选择模式即可开玩，对局进度自动保存', 16, PALETTE.creamText, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.85,
    }),
    // Paint over both faces so Continue can borrow this inactive shine when Arena is cream.
    ...(formalPresentation ? [] : [img('BtnArenaShine', [0, -18], [306, 3], PALETTE.orangeHighlight, IMG.rect)]),
    container('LobbyIcons', [0, 0], [1280, 720], [
      img('BtnRoomIconBack', [128, -110], [25, 10], ink, IMG.ring),
      img('BtnRoomIconFoot', [128, -119.5], [13, 11], ink, IMG.triangle),
      img('BtnRoomIcon', [128, -110], [17, 11], ink, IMG.smallRoundedSquare),
      img('BtnCodexIconMirror', [-125.1, -186], [13, 18], ink, IMG.codexIcon, { scale: [-1, 1] }),
      img('BtnCodexIcon', [-114.9, -186], [13, 18], ink, IMG.codexIcon),
    ]),
  ]);
}

function shopStatBadges(attack, health) {
  const { x, y, faceSize, valueSize } = LAYOUT_COORDS.shopStats;
  const valueStyle = { bold: true, outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 };
  return [
    img('AtkFace', [-x, y], faceSize, PALETTE.atkShield, IMG.atkFist),
    txt('AtkVal', [-x, y + 1], valueSize, attack, 22, PALETTE.creamText, valueStyle),
    img('HpFace', [x, y], faceSize, '#FFFFFF', IMG.heart),
    txt('HpVal', [x, y + 1], valueSize, health, 22, PALETTE.creamText, valueStyle),
  ];
}

function makeTeamSlot(i, soloPresentation) {
  const team = soloPresentation ? LAYOUT_COORDS : legacyTeam;
  const x = team.shopTeamX[i - 1];
  const y = team.shopTeamY;
  const [hw, hh] = team.shopTeamHitSize;
  return container(`Team${i}`, [x, y], [hw, hh], [
    txt('LvPill', [0, 62], [104, 40], 'Lv1 ○○', 18, PALETTE.lvGold, {
      background: PALETTE.lvDarkBg, backgroundOpacity: 0.82,
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.95,
    }),
    img('PerkIcon', [-38, 32], [26, 26], '#FFFFFF', IMG.rect, { visible: false }),
    ...shopStatBadges('2', '3'),
    hit('Hit', [0, 0], [hw, hh]),
  ], { visible: false });
}

function makeOfferSlot(i, soloPresentation) {
  const x = LAYOUT_COORDS.shopOfferX[i - 1];
  const y = LAYOUT_COORDS.shopShelfY;
  const [hw, hh] = LAYOUT_COORDS.shopOfferHitSize;
  return container(`Offer${i}`, [x, y], [hw, hh], [
    txt('TopRight', [28, 58], [48, 34], '3 ', 16, PALETTE.priceInk, { align: 'right', background: PALETTE.priceGold, backgroundOpacity: 0.96 }),
    ...(soloPresentation ? [shelfDie('TierDie')] : []),
    txt('TopLeft', [-32, 58], [36, 34], '★1', 16, PALETTE.creamText, {
      background: PALETTE.tierOneBadge, backgroundOpacity: 0.94,
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.9,
    }),
    ...(soloPresentation ? [] : [img('CoinIcon', [14, 58], [18, 18], '#FFFFFF', IMG.coin)]),
    img('FreezeIcon', [0, 8], [96, 96], PALETTE.freezeTint, IMG.iceCube, { opacity: 0.72, visible: false }),
    ...shopStatBadges('2', '2'),
    hit('Hit', [0, 0], [hw, hh]),
  ], { visible: false });
}

function makeFoodSlot(i, soloPresentation) {
  const x = LAYOUT_COORDS.shopFoodX[i - 1];
  const y = LAYOUT_COORDS.shopShelfY;
  const [hw, hh] = LAYOUT_COORDS.shopOfferHitSize;
  return container(`Food${i}`, [x, y], [hw, hh], [
    img('FreezeIcon', [0, 10], [88, 88], PALETTE.freezeTint, IMG.iceCube, { opacity: 0.72, visible: false }),
    txt('TopRight', [28, 58], [48, 34], '3 ', 16, PALETTE.priceInk, { align: 'right', background: PALETTE.priceGold, backgroundOpacity: 0.96 }),
    soloPresentation ? shelfDie('TierDie') : img('CoinIcon', [14, 58], [18, 18], '#FFFFFF', IMG.coin),
    hit('Hit', [0, 0], [hw, hh]),
  ], { visible: false });
}

function makeRewardSlot() {
  const x = LAYOUT_COORDS.shopRewardX;
  const y = LAYOUT_COORDS.shopShelfY;
  const [hw, hh] = LAYOUT_COORDS.shopOfferHitSize;
  return container('Reward1', [x, y], [hw, hh], [
    txt('TopTag', [-10, 58], [76, 34], ' 奖励 3', 16, PALETTE.priceInk, { align: 'left', background: PALETTE.priceGold, backgroundOpacity: 0.96 }),
    img('CoinIcon', [38, 58], [18, 18], '#FFFFFF', IMG.coin),
    ...shopStatBadges('3', '3'),
    hit('Hit', [0, 0], [hw, hh]),
  ], { visible: false });
}

function shopToast() {
  const dock = LAYOUT_COORDS.shopToast;
  const center = [0, dock.y];
  const skip = [dock.skipX, dock.y];
  const hidden = { visible: false, active: false };
  return [
    img('ToastRim', center, [dock.singleWidth + 2 * dock.rimInset, dock.innerHeight + 2 * dock.rimInset],
      PALETTE.hudPillBorder, IMG.roundedPlateMd, hidden),
    img('ToastBg', center, [dock.singleWidth, dock.innerHeight], PALETTE.shopToastFill, IMG.smallRoundedSquare, hidden),
    txt('ToastBar', center, [dock.singleWidth - 2 * dock.textInset, dock.innerHeight], '', 17, PALETTE.inkText, hidden),
    img('BtnCoachSkipBg', skip, dock.skipFace, PALETTE.shopCoachSkipFill, IMG.roundedPlateXs, hidden),
    txt('BtnCoachSkipLabel', skip, dock.skipFace, '跳过引导', 16, PALETTE.shopCoachSkipInk, { ...hidden, minFontSize: 14 }),
    hit('BtnCoachSkipHit', skip, dock.skipHit, hidden),
  ];
}

function buildShopFront(soloPresentation = false) {
  const tip = soloPresentation ? LAYOUT_COORDS.shopTooltipSolo : LAYOUT_COORDS.shopTooltip;
  const rr = LAYOUT_COORDS.shopReroll;
  const bt = LAYOUT_COORDS.shopBattle;
  const cL = LAYOUT_COORDS.shopCtxLeft;
  const cS = LAYOUT_COORDS.shopCtxSingle;
  const flatDouble = { flatDouble: true, whiteBorder: 4, blackBorder: 4 };
  // The official client paints the tier on an opaque field. Use the same native path
  // for critical text, matching the sticker face so the field blends into the card.
  const tooltipField = { background: PALETTE.plateNative, backgroundOpacity: 1 };
  const tooltipChildren = soloPresentation ? [
    img('TipRim', [0, 0], [tip.w + 6, tip.h + 6], PALETTE.plateNative, IMG.roundedPlateMd),
    img('Paper', [0, 0], [tip.w, tip.h], PALETTE.battleStrokeBlack, IMG.smallRoundedSquare),
    img('PreviewBg', [0, 0], [tip.w - 6, tip.h - 6], PALETTE.plateNative, IMG.roundedPlateXs),
    img('TipDivider', [0, 24], [tip.w - 32, 2], PALETTE.tipDivider, IMG.rect),
    txt('Header', [-4, 53], [168, 32], '', 19, PALETTE.tipTitleCoral, { ...tooltipField, align: 'centre', minFontSize: 15, exactHeight: true }),
    txt('TipTierVal', [0, 24], [64, 24], '★1', 12, PALETTE.tipBodyInk, {
      minFontSize: 11, exactHeight: true,
      background: PALETTE.tipTierBg, backgroundOpacity: 1,
    }),
    img('TipCoinIcon', [94, 53], [16, 16], '#FFFFFF', IMG.coin),
    txt('TipCoinVal', [125, 53], [40, 26], '3', 15, PALETTE.battleInk, { ...tooltipField, align: 'left', minFontSize: 13, exactHeight: true }),
    txt('Body', [0, -10], [280, 46], '', 16, PALETTE.tipBodyInk, { ...tooltipField, align: 'centre', valign: 'top', lines: 3, minFontSize: 14 }),
    container('PreviewPortrait', [-104, -48], [68, 68], makePortraitLayers(44), { visible: false }),
    img('PreviewPerkIcon', [-80, -28], [24, 24], '#FFFFFF', IMG.rect, { visible: false }),
    img('PreviewAtkFace', [-122, -82], [24, 24], PALETTE.atkShield, IMG.atkFist, { visible: false }),
    txt('PreviewAtkVal', [-122, -81], [34, 34], '1', 16, '#FFFDF5', {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false,
    }),
    img('PreviewHpFace', [-86, -82], [24, 22], '#FFFFFF', IMG.heart, { visible: false }),
    txt('PreviewHpVal', [-86, -81], [34, 34], '1', 16, PALETTE.creamText, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false,
    }),
    txt('PreviewName', [34, -32], [210, 26], '', 15, PALETTE.tipPreviewName, { align: 'left', minFontSize: 13, exactHeight: true, visible: false }),
    txt('PreviewDesc', [34, -64], [210, 48], '', 14, PALETTE.tipPreviewDesc, { align: 'left', valign: 'top', lines: 2, minFontSize: 13, visible: false }),
  ] : [
    img('Paper', [0, 0], [tip.w, tip.h], PALETTE.inkOutline, IMG.roundedPlate),
    img('PreviewBg', [0, 0], [tip.w - 6, tip.h - 6], PALETTE.parchment, IMG.roundedPlate),
    txt('Header', [-42, 51], [124, 26], '', 19, PALETTE.inkText, { align: 'left', minFontSize: 14, exactHeight: true }),
    txt('TipTierVal', [52, 51], [64, 26], '★1', 14, PALETTE.creamText, {
      minFontSize: 13, exactHeight: true,
      background: PALETTE.tierOneBadge, backgroundOpacity: 0.94,
    }),
    img('TipCoinIcon', [97, 51], [16, 16], '#FFFFFF', IMG.coin),
    txt('TipCoinVal', [138, 51], [66, 26], '3', 14, PALETTE.inkText, { align: 'left', minFontSize: 13, exactHeight: true }),
    txt('Body', [28, 10], [278, 46], '', 16, PALETTE.inkMuted, { align: 'left', valign: 'top', lines: 3, minFontSize: 14 }),
    container('PreviewPortrait', [-140, -48], [68, 68], makePortraitLayers(44), { visible: false }),
    img('PreviewPerkIcon', [-110, -28], [24, 24], '#FFFFFF', IMG.rect, { visible: false }),
    img('PreviewAtkFace', [-160, -82], [24, 24], PALETTE.atkShield, IMG.atkFist, { visible: false }),
    txt('PreviewAtkVal', [-160, -81], [34, 34], '1', 16, '#FFFDF5', {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false,
    }),
    img('PreviewHpFace', [-118, -82], [24, 22], '#FFFFFF', IMG.heart, { visible: false }),
    txt('PreviewHpVal', [-118, -81], [34, 34], '1', 16, PALETTE.creamText, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1, visible: false,
    }),
    txt('PreviewName', [42, -32], [268, 34], '', 17, PALETTE.inkText, { align: 'left', minFontSize: 13, visible: false }),
    txt('PreviewDesc', [42, -70], [268, 56], '', 16, PALETTE.inkMuted, { align: 'left', valign: 'top', lines: 2, minFontSize: 14, visible: false }),
  ];

  // Compact text commands have a single rounded face; primary economic actions have the full rim.
  const auxiliary = (name, position, size, label, opts) => soloPresentation
    ? btnFlat(name, position, size, label, IMG.roundedPlateXs, PALETTE.secondaryCream, PALETTE.orangeInk, 16, {
      ...opts, bgOpts: { visible: false, active: false },
    })
    : pillFlat(name, position, size, label, PALETTE.secondaryCream, PALETTE.orangeInk, 16, opts);
  return container('ShopFront', [0, 0], [1280, 720], [
    ...(soloPresentation ? shopShelfSign() : []),
    txt('FrontSign', [282, 137], [84, 34], '战斗', 16, PALETTE.woodSignInk),
    ...auxiliary('BtnFoodNext', [454, soloPresentation ? -32 : -44], [116, 34], '切换食物 ›', {
      txtOpts: { visible: false },
      hitOpts: { active: false },
    }),

    // Contextual detail card shared by all 13 shop sources and the Almanac preview.
    container('Tooltip', [tip.x, tip.y], [tip.w, tip.h], tooltipChildren, { visible: false }),

    // Bottom-left Reroll (flat double-bordered concentric plates, authentic 1080p '刷新' + oversized die).
    ...btnOrange('BtnReroll', [rr.x, rr.y], [rr.w, rr.h], '刷新', 46, {
      ...flatDouble,
      labelX: rr.x - 49,
      labelY: rr.y - 1,
      labelW: 148,
      textColour: PALETTE.battleInk,
      txtOpts: { align: 'left', valign: 'middle' },
    }),
    img('BtnRerollIcon', [rr.x + 84, rr.y], [68, 68], PALETTE.battleInk, IMG.smallRoundedSquare),
    img('BtnRerollCoin', [rr.x + 84, rr.y], [50, 50], PALETTE.orangeFlat, IMG.diePips),

    // Solo purchases use the chosen team slot. Only the freeze/sell action belongs in the dock.
    ...(!soloPresentation ? btnSecondary('BtnCtxPrimary', [cL.x, cL.y], [cL.w, cL.h], '购买', 24, {
      plateTint: PALETTE.purchaseFace, textColour: PALETTE.shopActionInk,
      bgOpts: { visible: false, active: false },
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }) : []),
    ...btnOrange('BtnCtxAction', [cS.x, cS.y], [cS.w, cS.h], '冻结', 36, {
      ...flatDouble,
      labelX: cS.x - 31,
      labelY: cS.y - 1,
      labelW: 182,
      textColour: PALETTE.shopActionInk,
      bgOpts: { visible: false, active: false },
      txtOpts: { align: 'left', valign: 'middle', visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    img('BtnSellCoin', [cS.x + 96, cS.y], [56, 56], PALETTE.shopActionInk, IMG.coin, { visible: false }),

    // Feedback and its optional secondary action share one outlined capsule.
    ...shopToast(),

    // Bottom-right End Turn (flat double-bordered concentric plates, -1 shine widget reclaimed).
    ...btnOrange('BtnBattle', [bt.x, bt.y], [bt.w, bt.h], '结束回合', 46, {
      ...flatDouble,
      labelX: bt.x - 58,
      labelY: bt.y - 1,
      labelW: 240,
      textColour: PALETTE.shopActionInk,
      txtOpts: { align: 'left', valign: 'middle' },
    }),
    img('BtnBattleIcon', [bt.x + 135, bt.y], [77, 77], PALETTE.shopActionInk, IMG.crossedSwords),
  ], { visible: false, active: false });
}

function buildBattleFront(soloPresentation = false) {
  const kx = LAYOUT_COORDS.battleKeysX;
  const ky = LAYOUT_COORDS.battleKeysY;
  const ksz = LAYOUT_COORDS.battleKeySize;
  const playback = soloPresentation ? { plateImage: IMG.roundedPlateXs } : {};
  const hy = LAYOUT_COORDS.battleHudY;
  const by = LAYOUT_COORDS.battleY;

  return container('BattleFront', [0, 0], [1280, 720], [
    // Top-center 5-key playback bar (80x78, gap 36, Y = +303; BtnNext repurposed as AUTOPLAY)
    ...btnBattleKey('BtnPrev', [kx[0], ky], ksz, IMG.prevIcon, '后退', playback),
    ...btnBattleKey('BtnPause', [kx[1], ky], ksz, IMG.pauseIcon, '暂停', playback),
    ...btnBattleKey('BtnNext', [kx[2], ky], ksz, IMG.repeatIcon, '自动开', playback),
    ...btnBattleKey('BtnSpeed', [kx[3], ky], ksz, IMG.fastForwardIcon, '1x 速', playback),
    ...btnBattleKey('BtnSkip', [kx[4], ky], ksz, IMG.skipIcon, '跳过', playback),

    // Compact narrative / coach banner (hidden on routine combat)
    txt('EventText', [0, 232], [420, 62], '', 17, PALETTE.creamText, {
      align: 'centre', lines: 2, background: PALETTE.floatDark, backgroundOpacity: 0.74, visible: false,
    }),

    // Fixed bottom-left / bottom-right Battle HUD (independent aligned columns, ZERO space-padding)
    txt('PlayerTag', [-218, hy], [176, 36], '我方阵容', 16, PALETTE.creamText, { align: 'right' }),
    txt('EnemyTag', [232, hy], [196, 36], '镜像战队', 16, PALETTE.creamText, { align: 'left' }),
    img('EnemyHeartIcon', [358, hy], [18, 18], PALETTE.heartOn, IMG.heartMono, { visible: false }),
    txt('EnemyHeartVal', [394, hy], [44, 34], '', 17, PALETTE.creamText, { align: 'left', visible: false }),
    ...(soloPresentation ? cupParts('EnemyWinIcon', 444, hy) : [img('EnemyWinIcon', [444, hy], [22, 22], '#FFFFFF', IMG.winMark, { visible: false })]),
    txt('EnemyWinVal', [482, hy], [50, 34], '', 17, PALETTE.creamText, { align: 'left', visible: false }),
    img('EnemyRoundIcon', [538, hy], [22, 22], '#FFFFFF', IMG.hourglass, { visible: false }),
    txt('EnemyRoundVal', [578, hy], [54, 34], '', 17, PALETTE.creamText, { align: 'left', visible: false }),

    // Battle VFX pool (all 15 cross-page shared nodes stay in Group 1 BattleFront!)
    img('SkillGlow1', [-109, by + 8], [169, 135], PALETTE.vfxGlow, IMG.glowMd, { opacity: 0.85, visible: false }),
    img('SkillGlow2', [109, by + 8], [169, 135], PALETTE.vfxGlow, IMG.glowMd, { opacity: 0.85, visible: false }),
    ...(soloPresentation ? [img('ImpactRim', [0, by + 12], [128, 128], PALETTE.vfxRim, IMG.star5, { visible: false })] : []),
    img('ImpactOuter', [0, by + 12], [108, 108], PALETTE.vfxOrange, IMG.star5, { visible: false }),
    img('ImpactInner', [0, by + 12], [68, 68], PALETTE.vfxWhite, IMG.star4, { visible: false }),
    ...(soloPresentation ? [img('ImpactSlash', [0, by + 12], [96, 18], PALETTE.vfxSlash, IMG.roundedPlateXs, { visible: false })] : []),
    img('ProjTrail', [0, by + 56], [54, 16], PALETTE.vfxGold, IMG.gradStrip, { opacity: 0.92, visible: false }),
    img('ProjCore', [0, by + 56], [28, 28], PALETTE.vfxWhite, IMG.circle, { visible: false }),
    img('Dust1', [-109, by - 38], [36, 26], PALETTE.vfxDust, IMG.circle, { opacity: 0.90, visible: false }),
    img('Dust2', [-91, by - 32], [28, 22], PALETTE.vfxWhite, IMG.circle, { opacity: 0.90, visible: false }),
    ...(soloPresentation ? [img('FaintStar', [0, by + 20], [56, 56], PALETTE.vfxGold, IMG.star5, { visible: false })] : []),
    ...Array.from({ length: 4 }, (_, index) =>
      txt(`Pop${index + 1}`, [0, by + 86], [246, 96], '', 54, PALETTE.popDamage, {
        autoSize: false, outline: true, outlineColour: PALETTE.battleStrokeBlack, outlineOpacity: 1, visible: false,
      })),
  ], { visible: false, active: false });
}

// =========================================================================
// Group 2 (AutoPetsTurtleV3Overlay) builders — 0 scripts, paints OVER Group 1
// =========================================================================

function buildShopDetail(soloPresentation = false) {
  const tip = soloPresentation ? LAYOUT_COORDS.shopTooltipSolo : LAYOUT_COORDS.shopTooltip;
  const valueStyle = { outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 1 };
  const statBadges = soloPresentation ? [] : [
    img('AtkFace', [-18, -30], [26, 26], PALETTE.atkShield, IMG.atkFist),
    txt('AtkVal', [-18, -29], [32, 34], '', 16, PALETTE.creamText, valueStyle),
    img('HpFace', [18, -30], [25, 24], '#FFFFFF', IMG.heart),
    txt('HpVal', [18, -29], [32, 34], '', 16, PALETTE.creamText, valueStyle),
  ];
  return container('ShopDetail', [tip.x + tip.subjectX, tip.y + tip.h / 2 - tip.subjectFromTop], [72, 72], [
    ...makePortraitLayers(44),
    ...statBadges,
  ], { visible: false });
}

function buildSettlementFront(inlineResults) {
  return container('SettlementFront', [0, 0], [1280, 720], [
    txt('ModeBadge', [0, 214], [360, 38], '单人竞技场 第 1 轮', 18, PALETTE.creamText, {
      outline: false,
    }),
    txt('ResultTitle', [0, 280], [640, 68], '本轮胜利！', 36, PALETTE.titleGold, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.95,
    }),
    txt('SubtitleText', [0, 148], [560, 34], '', 16, PALETTE.settleSubText),
    txt('LifeCount', [0, 102], [94, 34], '', 17, PALETTE.creamText, { visible: false }),
    ...(inlineResults ? [...cupParts('VictoryCup', 0, 0), txt('StandingsHeading', [-385, 244], [390, 48], '', 22, PALETTE.creamText,
      { visible: false, bold: true })] : []),

    ...(inlineResults ? cupParts('WinIcon', -212, 136) : [img('WinIcon', [-212, 136], [28, 28], '#FFFFFF', IMG.winMark)]),
    img('RoundIcon', [104, 136], [24, 24], '#FFFFFF', IMG.hourglass),

    ...btnSecondary('BtnReplay', [-244, -220], [166, 56], '回看战斗', 18, {
      ...(inlineResults ? compactAction : {}), plateTint: PALETTE.settleBtnSec, textColour: PALETTE.creamText,
    }),
    img('BtnReplayIcon', [-297, -220], [20, 20], PALETTE.creamText, IMG.replayIcon),
    ...btnOrange('BtnNextRound', [0, -220], [282, 58], '下一轮', 24, {
      ...compactAction, textColour: PALETTE.shopActionInk,
    }),
    ...btnSecondary('BtnFastForward', [0, -144], [268, 48], '快进查看房间最终排行', 16, {
      ...(inlineResults ? compactAction : {}), plateTint: PALETTE.settleBtnAzure, textColour: PALETTE.creamText,
      bgOpts: { visible: false, active: false },
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    ...btnSecondary('BtnToLobby', [244, -220], [166, 56], '返回大厅', 18, {
      ...(inlineResults ? compactAction : {}), plateTint: PALETTE.settleBtnSec, textColour: PALETTE.creamText,
    }),
    img('BtnToLobbyIcon', [191, -220], [20, 20], PALETTE.creamText, IMG.returnArrow),
  ], { visible: false, active: false });
}

function buildSoloPetpediaFront() {
  const { columnsX, petRowsY, foodY } = soloCodex;
  const hidden = { visible: false, active: false };
  const tabChildren = [
    // The heading marks the foreground bank boundary above shared detail badges.
    txt('Heading', [346, 326], [122, 34], '乌龟包图鉴', 18, '#9FD4F5', { align: 'right', bold: true }),
    img('BtnCloseRim', [460, 326], [96, 42], PALETTE.plateNative, IMG.roundedPlateMd),
    img('BtnCloseLip', [460, 326], [90, 36], PALETTE.battleStrokeBlack, IMG.smallRoundedSquare),
    img('BtnCloseBg', [460, 326], [84, 30], PALETTE.orangeFlat, IMG.roundedPlateXs),
    ...pillFlat('BtnClose', [460, 326], [92, 38], '返回', PALETTE.orangeFlat, PALETTE.battleInk, 18, {
      bgOpacity: 0,
      txtOpts: { bold: true },
    }),
  ];

  for (let i = 0; i < 7; i++) {
    const selected = i === 0;
    const tier = i < 6;
    const y = 119 - i * 70;
    const name = `Section${i + 1}`;
    const position = [-444, y];
    const size = [124, 54];
    tabChildren.push(
      img(`${name}Rim`, position, size, PALETTE.battleStrokeBlack, IMG.roundedPlateMd),
      ...btnFlat(name, position, size,
        tier ? `第${2 * i + 1}轮起解锁` : '召唤与特殊', IMG.roundedPlateMd,
        selected ? PALETTE.orangeFlat : PALETTE.dexTab, selected ? PALETTE.battleInk : PALETTE.dexTabInk,
        tier ? 14 : 16, {
          bgOpts: { size: [120, 50] },
          labelY: tier ? y - 13 : y, labelW: size[0],
          txtOpts: { minFontSize: 13 },
        }),
    );
    if (tier) tabChildren.push(shelfDie(`${name}Dice`, [-444, y + 11], 0.16, hidden));
  }

  const gridChildren = [
    txt('DetailHeader', [-318, 326], [156, 38], '', 22, PALETTE.plateNative, { align: 'left', bold: true }),
    txt('DetailBaseStats', [-217, 326], [48, 34], '', 15, PALETTE.dexTabInk, { minFontSize: 14, bold: true }),
    shelfDie('DetailTierVal', [-112, 326], 0.20, hidden),
    img('DetailCoinIcon', [-74, 326], [20, 20], '#FFFFFF', IMG.coin, hidden),
    txt('DetailCoinVal', [-44, 326], [40, 34], '', 17, PALETTE.plateNative, { align: 'left', bold: true }),
    img('DetailStatsBg', [62, 326], [164, 34], PALETTE.dexTriggerBg, IMG.roundedPlateMd, hidden),
    txt('DetailStats', [62, 326], [156, 34], '', 16, '#FFD666', { bold: true }),
    txt('DetailSkills', [60, 267], [914, 82], '', 16, PALETTE.creamText, {
      align: 'left', valign: 'top', lines: 3, autoSize: true, minFontSize: 13,
    }),
    txt('DetailRelated', [60, 199], [914, 53], '', 14, PALETTE.dexTabInk, {
      align: 'left', valign: 'top', lines: 3, autoSize: true, minFontSize: 12, exactHeight: true,
    }),
    shelfDie('TierHeadingDice', [-358, 148], 0.16, hidden),
    txt('PetHeading', [76, 148], [830, 30], '', 18, PALETTE.dexTabInk, { align: 'left', bold: true }),
    txt('FoodHeading', [60, -182], [866, 30], '本阶食物', 18, PALETTE.dexTabInk, { align: 'left', bold: true }),
  ];
  for (const [row, y] of petRowsY.entries()) {
    for (const [col, x] of columnsX.entries()) {
      const i = row * columnsX.length + col + 1;
      gridChildren.push(
        txt(`CardLabel${i}`, [x, y - 36], [158, 30], '', 17, PALETTE.creamText, { ...hidden, bold: true }),
        hit(`CardHit${i}`, [x, y], [158, 112], hidden),
      );
    }
  }
  for (const [col, x] of columnsX.entries()) {
    const i = col + 1;
    gridChildren.push(
      txt(`FoodLabel${i}`, [x, foodY - 30], [158, 30], '', 17, PALETTE.creamText, { ...hidden, bold: true }),
      hit(`FoodHit${i}`, [x, foodY], [158, 98], hidden),
    );
  }

  return container('PetpediaFront', [0, 0], [1280, 720], [
    container('CodexTabs', [0, 0], [1280, 720], tabChildren),
    container('CodexGrid', [0, 0], [1280, 720], gridChildren),
  ], hidden);
}

function buildPetpediaFront(soloPresentation) {
  if (soloPresentation) return buildSoloPetpediaFront();
  // Split the category rail and catalog contents to stay under the 48-child cap.
  const tabChildren = [
    txt('Heading', [-348, 276], [260, 44], '乌龟包图鉴', 24, PALETTE.creamText, {
      align: 'left', outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.95,
    }),
    txt('CountBadge', [-40, 276], [310, 34], '5 类 · 106 项', 16, PALETTE.orangeInk, {
      background: PALETTE.parchmentGold, backgroundOpacity: 0.96,
    }),
    ...pillFlat('BtnClose', [448, 276], [84, 48], '返回', PALETTE.secondaryCream, PALETTE.orangeInk, 18),

    // 6 category tabs (All 106 + 5 real categories)
    ...pillFlat('TabAll', [-428, 212], [110, 48], '全部 106', PALETTE.orangePrimary, PALETTE.orangeInk, 16),
    ...pillFlat('TabPets', [-310, 212], [110, 48], '宠物 60', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
    ...pillFlat('TabRare', [-198, 212], [98, 48], '树懒 1', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
    ...pillFlat('TabTokens', [-92, 212], [98, 48], '召唤 7', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
    ...pillFlat('TabFoods', [18, 212], [106, 48], '食物 27', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
    ...pillFlat('TabPerks', [130, 212], [106, 48], '装备 11', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
  ];

  // 7 clickable Tier-Die rail buttons (1..6 + 0 = 非阶位 for tier=0 entries)
  const dieY = [144, 92, 40, -12, -64, -116, -168];
  const dieX = -446;
  const dieSize = [56, 48];
  for (let t = 1; t <= 6; t++) {
    tabChildren.push(
      ...pillFlat(`TierDie${t}`, [dieX, dieY[t - 1]], dieSize, `★${t}`, PALETTE.secondaryCream, PALETTE.orangeInk, 16),
    );
  }
  tabChildren.push(
    ...pillFlat('TierDie0', [dieX, dieY[6]], dieSize, '非阶', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
  );

  const gridChildren = [
    ...LAYOUT_COORDS.codexGridY.map((y, i) =>
      txt(`RowHead${i + 1}`, [-367, y], [58, 58], '', 13, PALETTE.inkText, {
        visible: false, autoSize: false, minFontSize: 13, background: PALETTE.hudBadgeBg,
      })),
    txt('DetailHeader', [280, 46], [132, 38], '', 19, PALETTE.inkText, { align: 'left' }),
    txt('DetailTierVal', [376, 46], [52, 34], '★1', 16, PALETTE.creamText, {
      background: PALETTE.tierOneBadge, backgroundOpacity: 0.94,
    }),
    img('DetailCoinIcon', [418, 46], [20, 20], '#FFFFFF', IMG.coin),
    txt('DetailCoinVal', [454, 46], [48, 34], '3', 17, PALETTE.inkText, { align: 'left' }),
    txt('DetailStats', [346, 6], [264, 36], '', 16, PALETTE.priceInk, { background: PALETTE.priceGold }),
    txt('DetailSkills', [346, -127], [250, 112], '', 16, PALETTE.inkText, {
      align: 'left', valign: 'top', lines: 5, autoSize: false,
      background: PALETTE.parchment, backgroundOpacity: 0.96,
    }),
    ...[1, 2, 3].flatMap(lv => pillFlat(`Lv${lv}`, [346 + (lv - 2) * 87, -43], [78, 48], `Lv${lv}`, PALETTE.secondaryCream, PALETTE.orangeInk)),
    ...pillFlat('BtnPrevPage', [-266, -256], [116, 48], '‹ 上一页', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
    txt('PageInfo', [-128, -256], [140, 38], '', 16, PALETTE.inkText),
    ...pillFlat('BtnNextPage', [10, -256], [116, 48], '下一页 ›', PALETTE.secondaryCream, PALETTE.orangeInk, 16),
  ];
  const catalogCards = LAYOUT_COORDS.codexPageSize;
  for (let i = 1; i <= catalogCards; i++) {
    const cx = LAYOUT_COORDS.codexGridX[(i - 1) % LAYOUT_COORDS.codexGridX.length];
    const cy = LAYOUT_COORDS.codexGridY[Math.floor((i - 1) / LAYOUT_COORDS.codexGridX.length)];
    gridChildren.push(
      txt(`CardLabel${i}`, [cx, cy - 27], [120, 25], '', 16, PALETTE.inkText),
      hit(`CardHit${i}`, [cx, cy], [110, 84]),
    );
  }

  return container('PetpediaFront', [0, 0], [1280, 720], [
    container('CodexTabs', [0, 0], [1280, 720], tabChildren),
    container('CodexGrid', [0, 0], [1280, 720], gridChildren),
  ], { visible: false, active: false });
}

function buildBattleMenu(soloPresentation) {
  const plates = soloPresentation ? compactAction : {};
  const menuHeight = soloPresentation ? 192 : 136;
  return container('BattleMenu', [489, 202], [256, menuHeight], [
    img('MenuBg', [0, 0], [256, menuHeight], PALETTE.parchment, IMG.roundedPlate),
    ...btnSecondary('BtnBattleReplay', [0, 28], [224, 48], '重播战斗', 19, {
      ...plates, plateTint: PALETTE.actionGreen, textColour: PALETTE.shopActionInk, labelX: 13,
    }),
    img('BtnBattleReplayIcon', [-55, 28], [20, 20], PALETTE.shopActionInk, IMG.replayIcon),
    ...btnSecondary('BtnBattleLobby', [0, -28], [224, 48], '返回大厅', 19, { ...plates, labelX: 13, plateTint: PALETTE.hudBadgeBg, textColour: PALETTE.inkText }),
    img('BtnBattleLobbyIcon', [-55, -28], [20, 20], PALETTE.inkText, IMG.returnArrow),
    ...(soloPresentation ? btnSecondary('BtnMatchAbandon', [0, -56], [224, 48], '放弃本局', 19, {
      ...plates, plateTint: PALETTE.ctaDangerLip, textColour: PALETTE.creamText,
    }) : []),
  ], { visible: false, active: false });
}

function buildOverlays(soloPresentation) {
  const { preview, commit } = LAYOUT_COORDS.namePicker;
  const plates = [];
  for (let i = 1; i <= 8; i++) {
    plates.push(img(`OverlayPlate${i}`, [0, -168], [186, 48], PALETTE.plateNative, IMG.roundedPlate, { visible: false }));
  }
  return container('Overlays', [0, 0], [1280, 720], [
    img('Scrim', [0, 0], [1280, 720], PALETTE.scrim, IMG.rect, { opacity: 0.44 }),
    hit('ScrimHit', [0, 0], [1280, 720], { active: false }),
    img('ModalPaper', [0, 0], [500, 430], PALETTE.parchment, IMG.roundedPlate),
    img('ModalHeaderBg', [0, 182], [500, 62], PALETTE.modalHeader, IMG.roundedPlate),
    ...plates,
    txt('ModalTitle', [0, 182], [420, 44], '设置', 24, PALETTE.creamText, {
      outline: true, outlineColour: PALETTE.inkOutline, outlineOpacity: 0.95,
    }),
    txt('NamePreviewText', preview.slice(0, 2), preview.slice(2), '', 42, '#FFFFFF', {
      outline: false, visible: false,
    }),
    img('OverlayActionRim', [0, -168], [186, 50], PALETTE.plateNative, IMG.roundedRingLg, { visible: false }),
    ...pillFlat('BtnClose', [0, -168], [186, 50], '返回', PALETTE.orangeFlat, PALETTE.shopActionInk, 19),
    ...pillFlat('BtnConfirm', [118, -168], [186, 50], '确认', PALETTE.ctaDangerLip, PALETTE.creamText, 17, {
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    ...pillFlat('NameCommit', commit.slice(0, 2), commit.slice(2), '确认', PALETTE.orangeFlat, PALETTE.battleInk, 40, {
      txtOpts: { visible: false, active: false },
      hitOpts: { visible: false, active: false },
    }),
    img('OverlayActionLip', [0, -168], [180, 44], PALETTE.hudPillBorder, IMG.roundedRingMd, { visible: false }),

    // 6 dedicated toggle/word slots (hosts 2x3 TeamName words cleanly with ZERO BtnClose/BtnConfirm overload,
    // plus 2-layer Settings: primary 1x/2x/3x + "更多设置" -> secondary Audio/Shake/Flash/Tips).
    container('SettingsBody', [0, 10], [460, 286], [
      ...pillFlat('ToggleSound', [0, 104], [430, 42], '音频：全开（音乐+音效）', PALETTE.parchmentWarm, PALETTE.inkText, 17),
      ...pillFlat('ToggleShake', [0, 52], [430, 42], '战斗震屏：开启', PALETTE.parchmentWarm, PALETTE.inkText, 17),
      ...pillFlat('ToggleFlash', [0, 0], [430, 42], '护眼弱闪：关闭', PALETTE.parchmentWarm, PALETTE.inkText, 17),
      ...pillFlat('ToggleSpeed', [0, -52], [430, 42], '默认战斗倍速：1x', PALETTE.parchmentWarm, PALETTE.inkText, 17),
      ...pillFlat('ToggleTips', [0, -104], [430, 42], '新手引导：开启', PALETTE.parchmentWarm, PALETTE.inkText, 17),
      ...pillFlat('ToggleExtra', [0, -152], [204, 46], '更多设置', PALETTE.secondaryCream, PALETTE.orangeInk, 17, {
        txtOpts: { visible: false, active: false },
        hitOpts: { visible: false, active: false },
      }),
    ], { visible: false, active: false }),

    txt('GuideBody', [0, 12], [560, 220], '', 17, PALETTE.inkText, {
      align: 'left', valign: 'top', lines: 6, background: PALETTE.parchmentWarm, backgroundOpacity: 0.92,
      visible: false, active: false,
    }),
    ...(soloPresentation ? ['CurtainTop', 'CurtainBottom'].map(name =>
      img(name, [0, 0], [1, 1], PALETTE.inkText, IMG.rect, { visible: false, active: false })) : []),
  ], { visible: false, active: false });
}

// Exactly 48 children. The shared modal plates underlay the eight foreground rows.
function buildStandingsTable() {
  const rowY = LAYOUT_COORDS.standingsRowY;
  const children = [];
  for (let i = 1; i <= 8; i++) {
    const ry = rowY[i - 1];
    children.push(
      txt(`Row${i}Rank`, [-247, ry], [39, 38], '', 16, PALETTE.inkText, {
        background: PALETTE.hudBadgeBg, backgroundOpacity: 1, visible: false,
      }),
      txt(`Row${i}Text`, [-122, ry], [190, 44], '', 18, PALETTE.inkText, { align: 'left', visible: false }),
      img(`Row${i}Heart`, [198, ry], [22, 22], PALETTE.heartOn, IMG.heartMono, { visible: false }),
      txt(`Row${i}Life`, [250, ry], [74, 34], '', 16, PALETTE.inkText, { align: 'left', visible: false }),
      img(`Row${i}Trophy`, [111, ry], [22, 22], '#FFFFFF', IMG.winMark, { visible: false }),
      txt(`Row${i}Wins`, [143, ry], [40, 34], '', 16, PALETTE.inkText, { visible: false }),
    );
  }
  return container('StandingsTable', [0, 0], [620, 580], children, { visible: false, active: false });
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

export function buildTurtleLayout(interfaceName, scriptName, { friendDuel, formal, soloPresentation = false } = {}) {
  const enableFriendDuel = typeof friendDuel === 'boolean' ? friendDuel : (formal === undefined ? false : !formal);
  const stageChildren = [
    buildSceneBg(soloPresentation),
    ...buildBases(soloPresentation),
    buildPortraitPool(),
    buildTopHud(soloPresentation),
    buildLobbyFront(enableFriendDuel, soloPresentation),
    container('TeamFront', [0, 0], [1280, 720], [1, 2, 3, 4, 5].map(i => makeTeamSlot(i, soloPresentation)), { visible: false, active: false }),
    container('OfferFront', [0, 0], [1280, 720], [
      ...[1, 2, 3, 4, 5].map(i => makeOfferSlot(i, soloPresentation)),
      makeFoodSlot(1, soloPresentation),
      makeFoodSlot(2, soloPresentation),
      makeRewardSlot(),
    ], { visible: false, active: false }),
    buildShopFront(soloPresentation),
    buildBattleFront(soloPresentation),
    // Shared cross-page life/summary nodes in Group 1
    txt('WinVal', [-196, 122], [78, 36], '0/10', 19, PALETTE.inkText, { align: 'left', visible: false }),
    img('Heart1', [-64, 122], [26, 26], PALETTE.heartOn, IMG.heartMono, { visible: false }),
    img('Heart2', [-32, 122], [26, 26], PALETTE.heartOn, IMG.heartMono, { visible: false }),
    img('Heart3', [0, 122], [26, 26], PALETTE.heartOn, IMG.heartMono, { visible: false }),
    img('Heart4', [32, 122], [26, 26], PALETTE.heartOn, IMG.heartMono, { visible: false }),
    img('Heart5', [64, 122], [26, 26], PALETTE.heartOn, IMG.heartMono, { visible: false }),
    txt('Summary', [236, 122], [182, 36], '第 1 轮 本轮阵容', 17, PALETTE.inkMuted, { align: 'left', visible: false }),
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

export function buildTurtleOverlayLayout(interfaceName = 'AutoPetsTurtleV3Overlay', { inlineResults = false, soloPresentation = false } = {}) {
  const stage2Children = [
    buildShopDetail(soloPresentation),
    buildPetpediaFront(soloPresentation),
    buildSettlementFront(inlineResults),
    buildBattleMenu(soloPresentation),
    buildOverlays(soloPresentation),
    buildStandingsTable(),
    img('StandingsCrown', [-247, LAYOUT_COORDS.standingsRowY[0]], [24, 24], PALETTE.inkText, IMG.crown, {
      visible: false, active: false,
    }),
  ];

  return {
    name: interfaceName,
    showCursor: true,
    blockCursor: false,
    blockKeys: false,
    controls: [
      container('Stage2', [0, 0], [1280, 720], stage2Children, {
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

export function buildTurtleSoloLayout(interfaceName, scriptName) {
  const primary = buildTurtleLayout(interfaceName, scriptName, { friendDuel: false, soloPresentation: true });
  const secondary = buildTurtleOverlayLayout(undefined, { inlineResults: true, soloPresentation: true });
  return composeTurtleSoloLayout(primary, secondary, soloCodex);
}
