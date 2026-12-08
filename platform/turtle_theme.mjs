// Baton 2 unified Miliastra 2D design tokens (Frozen Prototype Native-Constraint Visual System).
// Single runtime token SSOT shared by layout generation and Lua UI modules:
//   - Bright sunlit sky (#4CAEF8 -> #78C7FF) & lush green meadow (#449621 / #52A828)
//   - Warm ochre organic dirt roads (#DCAE2E / #C2901E / #E6BD42)
//   - Bright orange CTAs (#FF7C18) with bold peach (#FFC29A) labels and white rims
//   - Crisp cream panels (#FFF8E8 / #F5ECD7), light HUD pills (#F4F4F1), and clear graphic indicators

export const IMG = {
  // Basic 6 primitives (NOTE: NEVER write .imageType on 100002..100006!)
  rect: 100001,
  circle: 100002,
  triangle: 100003,
  star4: 100004,
  star5: 100005,
  ring: 100006,

  // Soft disc & radial glows
  disc: 106025,
  roundedPlateXs: 106001,
  smallRoundedSquare: 106003,
  roundedPlateMd: 106005,
  roundedRingMd: 106006,
  roundedRingLg: 106008,
  glowSm: 106055,
  glowMd: 106056,
  glowLg: 106057,
  gradStrip: 106091,
  skyGrad: 106096,

  // Cohesive 9-slice parchment, timber & native 3D beveled button plate family
  parchment: 107102,
  parchmentSoft: 107103,
  parchmentBright: 107104,
  woodPlate: 107089,
  woodTimber: 107187,
  roundedPlate: 106007,
  btnGreen: 107360,
  btnGreenBanner: 107151,
  btnTeal: 107175,
  btnBlue: 107176,
  btnDeepBlue: 107178,
  btnIvory: 107315,
  btnIvoryRect: 107251,
  btnCrimson: 107341,
  btnRedRect: 107181,

  // Verified global graphic semantic icons
  atkFist: 110018,
  heart: 103102,
  heartMono: 100186,
  iceCube: 105020,
  snowflake: 102004,
  iceFlake: 105274,
  coin: 105077,
  hourglass: 103139,
  winMark: 105114,
  crossedSwords: 102035,
  exitArrow: 100166,
  returnArrow: 100172,
  diePips: 100193,
  crown: 102024,
  shopStall: 102025,
  starIcon: 100188,
  reticle: 106026,
  vsGlyph: 109030,
  rerollIcon: 100126,
  replayIcon: 100127,
  gearIcon: 100161,
  closeIcon: 100101,

  // Verified playback & top-bar icons
  prevIcon: 100104,
  pauseIcon: 101019,
  playIcon: 101018,
  repeatIcon: 100174,
  fastForwardIcon: 101017,
  skipIcon: 101045,
  codexIcon: 100201,
  settingsIcon: 100161,
  aliveIcon: 100146,

  // Verified 11 Turtle Pack single-widget food perk icons
  perkHoney: 111047,
  perkGarlic: 111019,
  perkMeatBone: 111015,
  perkMelon: 103069,
  perkChili: 103068,
  perkSteak: 105205,
  perkMushroom: 111003,
  perkPeanut: 111029,
  perkCoconut: 103070,
  perkCake: 105070,
  perkBread: 111023,

  // Verified meadow & storybook scene props
  cloudA: 105102,
  cloudB: 105103,
  cloudTall: 105101,
  bushA: 105135,
  bushB: 105136,
  grassTuft: 105137,
  pineTree: 105098,
  fence: 105099,
  boulder: 105071,
  flower: 105134,
  flowerOrange: 105174,
  flowerPurple: 105175,
  bunting: 105124,
  pawMedallion: 105193,
};

export const PALETTE = {
  // Sky & clouds (1080p SAP vivid azure sky + clean puffy 105101 clouds)
  skyTop: '#3EAEF4',
  skyHorizon: '#8CE2FC',
  skyBright: '#8DD0F8',
  skyMist: '#B9E6FF',
  sunCore: '#FFF5C4',
  sunGlow: '#FFEFA8',
  cloud: '#ACECFF',
  cloudHighlight: '#DCF5FF',

  // Faceted cyan-teal mountains, 3-tier forest canopy & sunlit mowed meadow
  mtnLight: '#58C6DE',
  mtnMid: '#47A8D0',
  mtnShadow: '#3B94BD',
  forestBack: '#169171',
  forestMid: '#0E7C36',
  forestShadow: '#06572E',
  forestBackTint: '#24CDFB',
  forestMidTint: '#17B078',
  forestShadowTint: '#0A7B66',
  forestFarTuftTint: '#24CDFB',
  forestFarBushTint: '#1FBCF6',
  forestFarPineTint: '#21BCC5',
  forestMidBushTint: '#14A176',
  forestMidTuftTint: '#17B67E',
  forestMidBushATint: '#16B47E',
  forestNearTuftTint: '#0A7B66',
  forestNearBushATint: '#097E6C',
  meadowBase: '#44940A',
  meadowLight: '#53A30C',
  meadowDeep: '#368105',
  meadowShadowLip: '#346604',
  darkGrass: '#192E0E',
  darkGrassTuftTint: '#29411F',
  bushDark: '#06572E',
  bushMid: '#0E7C36',

  // Organic ochre dirt roads (Shop dual roads + Battle single continuous road)
  dirtRoadMain: '#D5BA2F',
  dirtRoadHighlight: '#E3CA46',
  dirtRoadEdge: '#BF9E24',
  dirtRoadPebble: '#B58118',

  // Stone pads, ground highlights & wooden sign
  padStone: '#BEB59C',
  padShadow: '#8C6B1A',
  slotSelected: '#FFE234',
  slotFrozen: '#9BE3FF',
  slotReward: '#FBE39A',
  woodSignFill: '#E08C38',
  woodSignPost: '#7B431E',
  woodSignInk: '#261206',

  // Primary orange buttons, secondary cream buttons & top-right icon buttons
  orangePrimary: '#FF7C18',
  orangeFlat: '#FF6900',
  battleStrokeBlack: '#080000',
  battleInk: '#521800',
  modeBadge: '#8E3B09',
  orangeBevel: '#D45806',
  orangeHighlight: '#FFAA4C',
  orangeIcon: '#FF7C18',
  orangeInk: '#632708',
  primaryInk: '#FFC29A',
  shopActionInk: '#381E0A',
  lobbyButtonInk: '#622A08',
  homeExit: '#28220E',
  secondaryCream: '#EFE0BC',
  shopToastFill: '#FFF4DA',
  shopCoachFill: '#FFE8A3',
  shopToastErrorFill: '#FFE2E7',
  shopCoachSkipFill: '#E8C987',
  shopCoachSkipInk: '#56361F',
  secondaryBevel: '#D4BC8B',

  // Light HUD badges, cream panels & modal headers
  heartOn: '#E53535',
  hudBadgeBg: '#F4F4F1',
  hudBadgeBevel: '#D4D4D0',
  hudPillFill: '#FFFFFF',
  hudPillBorder: '#080000',
  hudTierBg: '#1C2B20',
  tierOneBadge: '#41783D',
  modalHeader: '#FF9E2C',
  parchment: '#FFF8E8',
  parchmentWarm: '#F5ECD7',
  parchmentCard: '#FFFCF3',
  parchmentInset: '#F3E7CB',
  parchmentFrozen: '#9BE3FF',
  parchmentGreen: '#EAF6E0',
  parchmentTeal: '#E1F2F8',
  parchmentGold: '#FFE8A3',
  parchmentRose: '#FFF5F3',

  // Semantic action buttons (Shop context bar & dialogs)
  actionGreen: '#46A826',
  actionBlue: '#3DAEE8',
  actionRed: '#E53935',
  actionGold: '#FFB81C',

  // Battle chrome & nameplates
  floatDark: '#22344A',
  battleChromeActive: '#DA5C10',
  battleChromeManual: '#375680',
  battleNameplate: '#142C12',
  lvDarkBg: '#1A1410',
  lvGold: '#FFD34E',

  // Novice coach highlights
  padCoach: '#FFB830',
  padCoachHi: '#FFE27A',
  priceCoach: '#FFD45C',
  ctaBattleCoach: '#FF9E2C',
  ctaBattleCoachLip: '#D45806',

  // Typography & stat badges
  inkOutline: '#111111',
  inkText: '#26170B',
  inkMuted: '#5C452D',
  creamText: '#FFFDF7',
  titleGold: '#FFBF24',
  hpCrimson: '#E53535',
  heartLost: '#9E9386',
  atkShield: '#7F8894',
  perkGreen: '#46A826',
  perkBg: '#FFFDF4',
  priceGold: '#FFE7AE',
  priceInk: '#6E3400',
  freezeTint: '#9BE3FF',
  lvBg: '#2E5230',

  // Compatibility CTA aliases (mapped to Baton 2 palette)
  plateNative: '#FFFFFF',
  ctaPrimary: '#46A826',
  ctaPrimaryLip: '#2C7514',
  ctaTeal: '#3DAEE8',
  ctaTealLip: '#207CB0',
  ctaHoney: '#FFB81C',
  ctaHoneyLip: '#C98408',
  ctaWalnut: '#F5ECD7',
  ctaWalnutLight: '#FFF4DA',
  ctaParchment: '#FFF4DA',
  ctaParchmentLip: '#D9C296',
  ctaDanger: '#E53935',
  ctaDangerLip: '#A61F1C',
  ctaExitSoft: '#E53935',
  ctaExitInk: '#FFFDF7',
  ctaDisabled: '#A09A92',
  ctaDisabledLip: '#8A847C',
  ctaDisabledInk: '#DCD6CC',
  namePrefix: '#0036A0',
  namePrefixSelected: '#7E99CE',
  nameSuffix: '#008433',
  nameSuffixSelected: '#7FC99B',
  nameSelectedBorder: '#7E8082',

  // R08 Battle VS pills, R10/R11 dark-navy settlement & standings, R13 tier unlock
  battleVsLeftInk: '#007CC4',
  battleVsRightInk: '#DC4A0A',
  settleScrim: '#07131E',
  settleNavy: '#0E2638',
  settleDrawer: '#0B1F32',
  settleHeader: '#123A5C',
  settlePill: '#173A56',
  settleSlotEmpty: '#0B1D2E',
  settleBtnSec: '#1B4970',
  settleBtnAzure: '#176BA9',
  settleSubText: '#B8D6EE',
  rowSelfSap: '#FF6900',
  rowSelfBadge: '#C44B00',
  rowAliveSap: '#1B8AE6',
  rowAliveBadge: '#12538C',
  rowOutSap: '#455463',
  rowOutBadge: '#2F3B47',
  rowOutInk: '#C8D4E0',
  tierUnlockGlow: '#00E5FF',
  tierUnlockScrim: '#060D14',

  // R12 6-tier horizontal Dex (deep ocean navy #002639 & midnight detail header #000C1B)
  dexScrim: '#05131E',
  dexRim: '#041522',
  dexNavy: '#002639',
  dexHeader: '#000C1B',
  dexDivider: '#0E5A82',
  dexTile: '#073046',
  dexStage: '#092438',
  dexTab: '#0D344D',
  dexTabInk: '#D8EEF8',
  dexSkillBg: '#061B2B',
  dexTriggerBg: '#0F3A58',
  dexPageBtn: '#134160',
  dexPageDis: '#0B2233',
  dexPageDisInk: '#5A7A91',

  // Stage A2 1080p pure-white sticker Tooltip palette
  tipTitleCoral: '#B64C35',
  tipBodyInk: '#1A1A1A',
  tipMutedInk: '#6B7280',
  tipDivider: '#D5DCE4',
  tipTierBg: '#EEF2F6',
  tipPreviewName: '#B64C35',
  tipPreviewDesc: '#374151',

  // VFX & floating popups (R09 1080p high-contrast SAP combat palette)
  vfxGold: '#FFE135',
  vfxGlow: '#FFE85C',
  vfxWhite: '#FFFFFF',
  vfxOrange: '#FF8C1A',
  vfxCrimson: '#FF2E1F',
  vfxRim: '#160505',
  vfxSlash: '#FFF7E0',
  vfxDust: '#FFFFFF',
  popDamage: '#FF1C1C',
  popBuff: '#3CE865',
  popShield: '#4CD4FF',
  popNeutral: '#FFE14D',
  scrim: '#122A14',
};

export const textHeight = (fontSize, lines = 1) => Math.ceil(1.5 * fontSize * lines) + 10;

export function cupParts(name, x, y) {
  return [
    img(name + 'Handles', [x, y + 3], [28, 12], '#C77D00', IMG.ring),
    img(name + 'Foot', [x, y - 7], [15, 10], '#C77D00', IMG.triangle),
    img(name, [x, y + 9], [20, 26], '#EFA312', IMG.circle, { bottomFill: 0.5 }),
  ];
}

export function shelfDie(name, position = [-30, 54], scale = 0.25, opts = {}) {
  return {
    ...txt(name, position, [144, 144], '●', 28, PALETTE.inkText, {
      background: '#FFFFFF', minFontSize: 28, autoSize: false, ...opts,
    }),
    scale: [scale, scale],
  };
}

export function shopShelfSign() {
  return [
    img('ShelfPost', [-490, -137], [11, 55], PALETTE.woodSignPost, IMG.rect),
    img('ShelfArrow', [-451, -106], [31, 24], PALETTE.woodSignFill, IMG.triangle, { rotation: -90 }),
    txt('ShelfSign', [-492, -106], [70, 31], '3金币', 17, PALETTE.woodSignInk, { bold: true, background: PALETTE.woodSignFill }),
  ];
}

export function container(name, position, size, children = [], opts = {}) {
  return { name, kind: 'container', position, size, children, ...opts };
}

export function img(name, position, size, colour, image = IMG.rect, opts = {}) {
  return { name, kind: 'image', position, size, image, colour, ...opts };
}

export function txt(name, position, size, content = '', fontSize = 18, colour = PALETTE.inkText, opts = {}) {
  const safeFont = Math.max(opts.minFontSize ?? 16, fontSize);
  const safeH = opts.exactHeight ? size[1] : Math.max(size[1], textHeight(safeFont, opts.lines ?? 1));
  const {
    align = 'centre',
    valign = 'middle',
    outline = false,
    outlineColour = PALETTE.inkOutline,
    outlineOpacity = 0.90,
    background,
    backgroundOpacity = 1,
    autoSize = true,
    minFontSize = 16,
    bold = false,
    visible,
    active,
  } = opts;
  return {
    name,
    kind: 'text',
    position,
    size: [size[0], safeH],
    ...(visible !== undefined ? { visible } : {}),
    ...(active !== undefined ? { active } : {}),
    text: {
      content: bold && content ? `<b>${content}</b>` : content,
      fontSize: safeFont,
      colour,
      align,
      valign,
      outline,
      ...(outline ? { outlineColour, outlineOpacity } : {}),
      autoSize,
      minFontSize: Math.min(safeFont, minFontSize),
      ...(background ? { background, backgroundOpacity } : {}),
    },
  };
}

export function hit(name, position, size, opts = {}) {
  return { name, kind: 'cursorArea', position, size, ...opts };
}

// 106007 is a neutral white mask with a verified 12 px slice. Keeping the hit box
// at the outer bounds lets the plates animate without moving input targets.
export function primaryPlate(name, position, size, opts = {}) {
  const [x, y] = position;
  const [w, h] = size;
  const bg = opts.bgOpts;
  if (opts.flatDouble) {
    const rimPlate = opts.rimImage ?? opts.plateImage ?? IMG.roundedPlateMd;
    const lipPlate = opts.lipImage ?? opts.plateImage ?? IMG.smallRoundedSquare;
    const bgPlate = opts.bgImage ?? opts.plateImage ?? IMG.roundedPlateXs;
    const pad = opts.spriteMargin ?? 2;
    const whiteW = opts.whiteBorder ?? 4;
    const blackW = opts.blackBorder ?? 4;
    const rimW = w + pad;
    const rimH = h + pad;
    const lipW = Math.round(rimW - whiteW * 2);
    const lipH = Math.round(rimH - whiteW * 2);
    const faceW = Math.round(lipW - blackW * 2);
    const faceH = Math.round(lipH - blackW * 2);
    return [
      img(`${name}Rim`, position, [rimW, rimH], PALETTE.plateNative, rimPlate, bg),
      img(`${name}Lip`, position, [lipW, lipH], PALETTE.battleStrokeBlack, lipPlate, bg),
      img(`${name}Bg`, position, [faceW, faceH], opts.plateTint ?? PALETTE.orangeFlat, bgPlate, bg),
    ];
  }
  return [
    img(`${name}Rim`, position, size, PALETTE.plateNative, IMG.roundedPlate, bg),
    img(`${name}Lip`, position, [w - 6, h - 6], PALETTE.orangeBevel, IMG.roundedPlate, bg),
    img(`${name}Bg`, [x, y + 2], [w - 8, h - 13], PALETTE.orangePrimary, IMG.roundedPlate, bg),
    ...(opts.highlight ? [img(`${name}Shine`, [x, y + Math.floor(h / 2) - 9], [Math.max(14, w - 34), 3], PALETTE.orangeHighlight, IMG.rect, bg)] : []),
  ];
}

function labelButton(name, position, size, label, fontSize, textColour, plates, opts) {
  const safeFont = Math.max(opts.txtOpts?.minFontSize ?? 16, fontSize);
  const lines = opts.lines ?? 1;
  const labelH = Math.min(size[1] - 4, textHeight(safeFont, lines));
  const lx = opts.labelX ?? position[0];
  const ly = opts.labelY ?? (position[1] + 1);
  const lw = opts.labelW ?? (size[0] - 16);
  return [
    ...plates,
    txt(`${name}Label`, [lx, ly], [lw, labelH], label, safeFont, textColour, {
      lines,
      bold: true,
      outline: opts.outline === true,
      ...opts.txtOpts,
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

export function btnOrange(name, position, size, label, fontSize = 22, opts = {}) {
  return labelButton(name, position, size, label, fontSize, opts.textColour ?? PALETTE.primaryInk, primaryPlate(name, position, size, opts), opts);
}

export function btnSecondary(name, position, size, label, fontSize = 18, opts = {}) {
  return labelButton(name, position, size, label, fontSize, opts.textColour ?? PALETTE.orangeInk,
    opts.flatDouble ? primaryPlate(name, position, size, { plateTint: PALETTE.secondaryCream, ...opts })
      : [img(`${name}Bg`, position, size, opts.plateTint ?? PALETTE.secondaryCream, IMG.roundedPlate, opts.bgOpts)], opts);
}

// Top-right orange icon button. The same materials are used on the wide CTA.
export function btnIconOrange(name, position, size, iconId, opts = {}) {
  const iconSize = opts.iconSize ?? [24, 24];
  const iconTint = opts.iconTint ?? PALETTE.primaryInk;
  return [
    ...primaryPlate(name, position, size, opts),
    img(`${name}Icon`, position, iconSize, iconTint, iconId, opts.iconOpts),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Battle playback key (80x78) with its caption above the playback symbol.
export function btnBattleKey(name, position, size, iconId, label, opts = {}) {
  const [x, y] = position;
  const iconSize = opts.iconSize ?? [24, 24];
  const plateTint = opts.plateTint ?? PALETTE.floatDark;
  const plateOpacity = opts.plateOpacity ?? 0.72;
  const iconTint = opts.iconTint ?? PALETTE.creamText;
  return [
    img(`${name}Bg`, position, size, plateTint, opts.plateImage ?? IMG.roundedPlate, { opacity: plateOpacity, ...opts.bgOpts }),
    img(`${name}Icon`, [x, y - 12], iconSize, iconTint, iconId, opts.iconOpts),
    txt(`${name}Label`, [x, y + 18], [size[0] - 4, 34], label, 13, PALETTE.creamText, {
      minFontSize: 13,
      bold: true,
      ...opts.txtOpts,
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

export function btnFlat(name, position, size, label, plateId, plateTint, textColour = PALETTE.creamText, fontSize = 20, opts = {}) {
  return labelButton(name, position, size, label, fontSize, textColour,
    [img(`${name}Bg`, position, size, plateTint, plateId, opts.bgOpts)], opts);
}

// Translucent dark floating icon button (Bg + Icon + Hit).
export function btnIconFloat(name, position, size, iconId, opts = {}) {
  const iconSize = opts.iconSize ?? [24, 24];
  const plateTint = opts.plateTint ?? PALETTE.floatDark;
  const plateOpacity = opts.plateOpacity ?? 0.72;
  const iconTint = opts.iconTint ?? PALETTE.creamText;
  return [
    img(`${name}Bg`, position, size, plateTint, IMG.roundedPlate, { opacity: plateOpacity, ...opts.bgOpts }),
    img(`${name}Icon`, position, iconSize, iconTint, iconId, opts.iconOpts),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Native single-sprite 3D beveled button (3 controls: Bg + Label + Hit)
export function btn3D(name, position, size, label, plateId, plateTint = PALETTE.plateNative, textColour = PALETTE.creamText, fontSize = 20, opts = {}) {
  return btnFlat(name, position, size, label, plateId, plateTint, textColour, fontSize, {
    labelW: size[0] - 20,
    outline: textColour === PALETTE.creamText,
    ...opts,
  });
}

// Flat compact pill button (2 controls: Label + Hit) for tabs/toggles/secondary actions
export function pillFlat(name, position, size, label, bg, textColour = PALETTE.orangeInk, fontSize = 16, opts = {}) {
  const primary = bg === PALETTE.orangePrimary;
  return [
    txt(`${name}Label`, position, [size[0], Math.max(size[1], textHeight(fontSize, 1))], label, fontSize,
      primary ? PALETTE.primaryInk : textColour, {
      background: bg,
      backgroundOpacity: opts.bgOpacity ?? 0.96,
      outline: opts.outline ?? false,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}
