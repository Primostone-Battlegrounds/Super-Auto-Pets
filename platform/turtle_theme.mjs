// Baton 2 unified Miliastra 2D design tokens (Frozen Prototype Native-Constraint Visual System).
// Single runtime token SSOT shared by layout generation and Lua UI modules:
//   - Bright sunlit sky (#4CAEF8 -> #78C7FF) & lush green meadow (#449621 / #52A828)
//   - Warm ochre organic dirt roads (#DCAE2E / #C2901E / #E6BD42)
//   - Bright orange CTAs (#FF7C18) with deep brown (#632708) bold unstroked labels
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
  whitePlate: 107370,
  btnGreen: 107360,
  btnGreenBanner: 107151,
  btnGold: 107268,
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
  trophyIcon: 105115,
  crown: 102024,
  shopStall: 102025,
  starIcon: 100188,
  reticle: 100203,
  vsGlyph: 109030,
  rerollIcon: 100126,
  gearIcon: 100161,
  closeIcon: 100101,

  // Verified playback & top-bar icons
  prevIcon: 100104,
  pauseIcon: 101019,
  playIcon: 101018,
  nextIcon: 100103,
  skipIcon: 101045,
  codexIcon: 101062,
  settingsIcon: 101063,
  lobbyIcon: 101061,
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
  // Sky & clouds (frozen prototype Native-constraint MeadowBackdrop)
  skyTop: '#4CAEF8',
  skyHorizon: '#78C7FF',
  skyBright: '#8DD0F8',
  skyMist: '#B9E6FF',
  sunCore: '#FFF5C4',
  sunGlow: '#FFEFA8',
  cloud: '#C0EAFF',
  cloudHighlight: '#DCF5FF',

  // Faceted mountains, forest canopy & vibrant meadow
  mtnLight: '#5DB0D6',
  mtnMid: '#4899C1',
  mtnShadow: '#357EA6',
  forestBack: '#1B6F38',
  forestMid: '#238641',
  forestShadow: '#12532A',
  meadowBase: '#449621',
  meadowLight: '#52A828',
  meadowDeep: '#3A821B',
  bushDark: '#1B6F38',
  bushMid: '#238641',

  // Organic ochre dirt roads (Shop dual roads + Battle single continuous road)
  dirtRoadMain: '#DCAE2E',
  dirtRoadHighlight: '#E6BD42',
  dirtRoadEdge: '#C2901E',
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
  titleRibbonBg: '#DE8937',

  // Primary orange buttons, secondary cream buttons & top-right icon buttons
  orangePrimary: '#FF7C18',
  orangeBevel: '#D45806',
  orangeHighlight: '#FFAA4C',
  orangeIcon: '#F67C18',
  orangeInk: '#632708',
  secondaryCream: '#EFE0BC',
  secondaryBevel: '#D4BC8B',

  // Light HUD badges, cream panels & modal headers
  hudBadgeBg: '#F4F4F1',
  hudBadgeBevel: '#D4D4D0',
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

  // VFX & floating popups
  vfxGold: '#FFE234',
  vfxGlow: '#FFE85C',
  vfxWhite: '#FFFDF5',
  vfxOrange: '#FF9F1C',
  vfxDust: '#F7E3BA',
  popDamage: '#FF2424',
  popBuff: '#4ADE80',
  popShield: '#5AC8FF',
  popNeutral: '#FFE084',
  scrim: '#122A14',
};

export const textHeight = (fontSize, lines = 1) => Math.ceil(1.5 * fontSize * lines) + 10;

export function container(name, position, size, children = [], opts = {}) {
  return { name, kind: 'container', position, size, children, ...opts };
}

export function img(name, position, size, colour, image = IMG.rect, opts = {}) {
  return { name, kind: 'image', position, size, image, colour, ...opts };
}

export function txt(name, position, size, content = '', fontSize = 18, colour = PALETTE.inkText, opts = {}) {
  const safeFont = Math.max(16, fontSize);
  const safeH = Math.max(size[1], textHeight(safeFont, opts.lines ?? 1));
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
      content,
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

// Primary bright orange button: #FF7C18 plate + deep brown #632708 bold label with ZERO stroke/outline.
export function btnOrange(name, position, size, label, fontSize = 22, opts = {}) {
  const safeFont = Math.max(16, fontSize);
  const lines = opts.lines ?? 1;
  const labelH = Math.min(size[1] - 4, textHeight(safeFont, lines));
  const lx = opts.labelX ?? position[0];
  const lw = opts.labelW ?? (size[0] - 16);
  return [
    img(`${name}Bg`, position, size, opts.plateTint ?? PALETTE.orangePrimary, opts.plateId ?? IMG.whitePlate, opts.bgOpts),
    txt(`${name}Label`, [lx, position[1] + 1], [lw, labelH], label, safeFont, opts.textColour ?? PALETTE.orangeInk, {
      lines,
      outline: false,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Secondary warm cream button: #FFF4DA plate + deep brown #632708 bold label with ZERO stroke/outline.
export function btnSecondary(name, position, size, label, fontSize = 18, opts = {}) {
  return btnOrange(name, position, size, label, fontSize, {
    plateTint: PALETTE.secondaryCream,
    textColour: PALETTE.orangeInk,
    ...opts,
  });
}

// Top-right 48x48 orange icon button (.sap-icon-btn): #F67C18 plate + #632708 icon + Hit.
export function btnIconOrange(name, position, size, iconId, opts = {}) {
  const iconSize = opts.iconSize ?? [24, 24];
  const plateTint = opts.plateTint ?? PALETTE.orangeIcon;
  const iconTint = opts.iconTint ?? PALETTE.orangeInk;
  return [
    img(`${name}Bg`, position, size, plateTint, IMG.whitePlate, opts.bgOpts),
    img(`${name}Icon`, position, iconSize, iconTint, iconId, opts.iconOpts),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Battle 5-key playback button (80x78): translucent dark blue-slate Bg + top Icon + bottom Label + Hit (4 controls).
export function btnBattleKey(name, position, size, iconId, label, opts = {}) {
  const [x, y] = position;
  const iconSize = opts.iconSize ?? [26, 26];
  const plateTint = opts.plateTint ?? PALETTE.floatDark;
  const plateOpacity = opts.plateOpacity ?? 0.72;
  const iconTint = opts.iconTint ?? PALETTE.creamText;
  return [
    img(`${name}Bg`, position, size, plateTint, IMG.whitePlate, { opacity: plateOpacity, ...(opts.bgOpts || {}) }),
    img(`${name}Icon`, [x, y + 12], iconSize, iconTint, iconId, opts.iconOpts),
    txt(`${name}Label`, [x, y - 21], [Math.max(64, size[0] - 4), 34], label, 16, PALETTE.creamText, {
      outline: false,
      minFontSize: 16,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Flat rounded button (3 controls, unified IMG.whitePlate 107370 family)
export function btnFlat(name, position, size, label, plateId, plateTint, textColour = PALETTE.creamText, fontSize = 20, opts = {}) {
  const safeFont = Math.max(16, fontSize);
  const lines = opts.lines ?? 1;
  const labelH = Math.min(size[1] - 4, textHeight(safeFont, lines));
  const lx = opts.labelX ?? position[0];
  const lw = opts.labelW ?? (size[0] - 12);
  return [
    img(`${name}Bg`, position, size, plateTint, plateId, opts.bgOpts),
    txt(`${name}Label`, [lx, position[1] + 1], [lw, labelH], label, safeFont, textColour, {
      lines,
      outline: opts.outline === true,
      outlineColour: PALETTE.inkOutline,
      outlineOpacity: 0.85,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Translucent dark floating icon button (3 controls: Bg 107370 @ 0.72 + light official Icon + Hit)
export function btnIconFloat(name, position, size, iconId, opts = {}) {
  const iconSize = opts.iconSize ?? [24, 24];
  const plateTint = opts.plateTint ?? PALETTE.floatDark;
  const plateOpacity = opts.plateOpacity ?? 0.72;
  const iconTint = opts.iconTint ?? PALETTE.creamText;
  return [
    img(`${name}Bg`, position, size, plateTint, IMG.whitePlate, { opacity: plateOpacity, ...(opts.bgOpts || {}) }),
    img(`${name}Icon`, position, iconSize, iconTint, iconId, opts.iconOpts),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Native single-sprite 3D beveled button (3 controls: Bg + Label + Hit)
export function btn3D(name, position, size, label, plateId, plateTint = PALETTE.plateNative, textColour = PALETTE.creamText, fontSize = 20, opts = {}) {
  const safeFont = Math.max(16, fontSize);
  const lines = opts.lines ?? 1;
  const labelH = Math.min(size[1] - 4, textHeight(safeFont, lines));
  const lx = opts.labelX ?? position[0];
  const lw = opts.labelW ?? (size[0] - 20);
  const wantOutline = opts.outline !== undefined ? opts.outline === true : textColour === PALETTE.creamText;
  return [
    img(`${name}Bg`, position, size, plateTint, plateId, opts.bgOpts),
    txt(`${name}Label`, [lx, position[1] + 1], [lw, labelH], label, safeFont, textColour, {
      lines,
      outline: wantOutline,
      outlineColour: PALETTE.inkOutline,
      outlineOpacity: 0.90,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Flat compact pill button (2 controls: Label + Hit) for tabs/toggles/secondary actions
export function pillFlat(name, position, size, label, bg, textColour = PALETTE.orangeInk, fontSize = 16, opts = {}) {
  return [
    txt(`${name}Label`, position, [size[0], Math.max(size[1], textHeight(fontSize, 1))], label, fontSize, textColour, {
      background: bg,
      backgroundOpacity: opts.bgOpacity ?? 0.96,
      outline: opts.outline ?? false,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}
