import { IMG, PALETTE, container, img } from './turtle_theme.mjs';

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

export function buildSceneBg(soloPresentation = false) {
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
