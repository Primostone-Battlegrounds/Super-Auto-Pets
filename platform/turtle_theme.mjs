// Candidate A (Soft Storybook Pasture 60-30-10) unified Miliastra 2D design tokens.
// Single runtime token SSOT shared by layout generation and Lua UI modules:
//   - 60% dominant: airy sunlit sky (#90D8F4) & pastel pasture meadow (#95D270)
//   - 30% secondary: warm oatmeal-sand tabletop (#F1E4C6) & biscuit-linen dock (#E4D4B0)
//   - 10% accent: tactile 3D beveled CTAs (>= 6:1 WCAG contrast) & crisp stat badges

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

  // Cohesive 9-slice parchment & rounded plate family
  parchment: 107102,
  parchmentSoft: 107103,
  parchmentBright: 107104,
  woodPlate: 107089,
  whitePlate: 107370,

  // Verified functional icons
  atkFist: 110018,
  heart: 102018,
  snowflake: 102004,
  coin: 105077,
  hourglass: 103139,
  trophyIcon: 105115,
  crown: 102024,
  shopStall: 102025,
  starIcon: 100138,
  rerollIcon: 100126,
  gearIcon: 100161,
  closeIcon: 100101,

  // Verified playback & top-bar circular icons (v3.0.0)
  prevIcon: 100104,
  pauseIcon: 101019,
  playIcon: 101018,
  nextIcon: 100103,
  skipIcon: 101045,
  codexIcon: 101062,
  settingsIcon: 101063,
  lobbyIcon: 101061,
  aliveIcon: 100146,

  // Verified 11 Turtle Pack single-widget food perk icons (v3.0.0)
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

  // Verified storybook scene props
  cloudA: 105102,
  cloudB: 105103,
  bushA: 105135,
  bushB: 105136,
  pineTree: 105098,
  fence: 105099,
  boulder: 105071,
  flower: 105134,
  bunting: 105124,
  pawMedallion: 105193,
};

export const PALETTE = {
  // Sky & atmosphere (Soft Storybook Pasture 60%)
  skyTop: '#90D8F4',
  sunCore: '#FFF4BF',
  sunGlow: '#FFEFA8',
  cloud: '#FFFDF7',

  // Meadow & rolling storybook hills
  mtnFarL: '#72BA8A',
  hillFar: '#84CA7A',
  hillNear: '#74BD68',
  bushDark: '#4D8E52',
  bushMid: '#63A85E',
  fenceWood: '#D8BE94',
  flowerCream: '#FFF6D6',
  meadowBase: '#95D270',
  meadowLight: '#BCE88E',

  // Battle right-half biome 1 default: dusk terracotta canyon (rotates with Twilight Pine & Amethyst Cavern at runtime)
  mesaSkyTop: '#C4806B',
  mesaSunCore: '#FFE8B8',
  mesaPeakL: '#A6624D',
  mesaPeakR: '#965440',
  mesaHillNear: '#B67D66',
  mesaGround: '#D09976',
  mesaProp: '#8E5A44',
  mesaLane: '#E0B28C',

  // Warm sunlit pasture sand lane & grounded timber action dock (30% secondary, zero heavy dark slabs)
  woodWalnut: '#7A5B3E',
  woodDock: '#D9C398',
  woodDockLip: '#F7EBD0',
  woodOak: '#EBDAB6',
  woodOakDark: '#DFCAA0',
  shopSignBg: '#EFE0BE',
  slotFrame: '#CBB68C',
  slotSelected: '#FFE28A',
  slotFrozen: '#D8F3FF',
  slotReward: '#FFF3CC',

  // Storybook ivory cards, warm parchment & pads
  parchment: '#FFFDF6',
  parchmentWarm: '#F8EED6',
  parchmentCard: '#FFFDF4',
  parchmentFrozen: '#D8F3FF',
  parchmentGreen: '#EBF6DC',
  parchmentTeal: '#E1F2F8',
  parchmentGold: '#FFF3D1',
  parchmentRose: '#FBE2DC',
  padStone: '#EDE2C6',
  padShadow: '#5C8A47',
  padMesaShadow: '#7A4A33',

  // Translucent dark floating controls & HUD (v3.0.0 dual-material layer)
  floatDark: '#1A1410',
  lvDarkBg: '#1A1410',
  lvGold: '#FFD966',

  // Novice coach high-contrast highlights (v3.0.0)
  padCoach: '#FFB830',
  padCoachHi: '#FFE27A',
  priceCoach: '#FFD45C',
  ctaBattleCoach: '#D98814',
  ctaBattleCoachLip: '#945806',

  // Typography & stat badges
  inkOutline: '#4A2E1A',
  inkText: '#3B2618',
  inkMuted: '#664D3B',
  creamText: '#FFFDF7',
  woodText: '#3B2618',
  hpCrimson: '#E03A4A',
  heartLost: '#C5B6A2',
  perkGreen: '#448B44',
  perkBg: '#FFFDF4',
  priceGold: '#F7E8BE',
  priceInk: '#3B2618',
  freezeTint: '#6ACCF2',
  lvBg: '#2E5230',

  // Tactile 3D beveled button roles (>= 6:1 WCAG contrast on all primary CTAs)
  ctaPrimary: '#236D35',        // Rich Meadow Green (6.24:1 vs #FFFDF7)
  ctaPrimaryLip: '#174B24',     // 3D bottom lip
  ctaTeal: '#1F627E',           // Storybook Teal-Blue for 8P mode (6.65:1 vs #FFFDF7)
  ctaTealLip: '#134156',        // 3D bottom lip
  ctaHoney: '#884E06',          // Deep Honey-Amber for Active-Run Continue (6.58:1 vs #FFFDF7)
  ctaHoneyLip: '#5C3304',       // 3D bottom lip
  ctaWalnut: '#F7EBD0',         // Airy Warm Cream Nav pill (12.8:1 vs #3B2618)
  ctaWalnutLight: '#FFF9EB',    // Airy Cream Utility pill (13.5:1 vs #3B2618)
  ctaParchment: '#FFF8E6',      // Tactile Ivory Utility button (13.4:1 vs #3B2618)
  ctaParchmentLip: '#CBB68C',   // 3D bottom lip
  ctaDanger: '#9E372D',         // Warm Terracotta Sell/Confirm (6.80:1 vs #FFFDF7)
  ctaDangerLip: '#6D221B',      // 3D bottom lip
  ctaExitSoft: '#F6DDD8',       // Soft Blush Exit/Abandon pill (6.64:1 vs #8A2B22)
  ctaExitInk: '#8A2B22',
  ctaDisabled: '#C9BEA9',       // Soft Muted Stone
  ctaDisabledLip: '#A69B87',
  ctaDisabledInk: '#665A4C',

  // VFX & borderless floating popups
  vfxGold: '#FFD65E',
  vfxWhite: '#FFFDF5',
  vfxOrange: '#FF7D2E',
  vfxDust: '#F7E3BA',
  popDamage: '#FF4D5E',
  popBuff: '#5CE676',
  popShield: '#5AC8FF',
  popNeutral: '#FFE084',
  scrim: '#1E140E',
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
    outlineOpacity = 0.85,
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
      outlineOpacity: 0.65,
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

// Tactile 3D beveled button (4 controls: Lip shadow plate shifted y-6 + Face Bg + Label + Hit)
export function btn3D(name, position, size, label, plateId, plateTint, lipTint, textColour = PALETTE.creamText, fontSize = 20, opts = {}) {
  const safeFont = Math.max(16, fontSize);
  const lines = opts.lines ?? 1;
  const lipOffset = opts.lipOffset ?? 6;
  const labelH = Math.min(size[1] - 4, textHeight(safeFont, lines));
  const lx = opts.labelX ?? position[0];
  const lw = opts.labelW ?? (size[0] - 16);
  return [
    img(`${name}Lip`, [position[0], position[1] - lipOffset], size, lipTint, plateId, opts.bgOpts),
    img(`${name}Bg`, position, size, plateTint, plateId, opts.bgOpts),
    txt(`${name}Label`, [lx, position[1] + 1], [lw, labelH], label, safeFont, textColour, {
      lines,
      outline: opts.outline === true,
      outlineColour: PALETTE.inkOutline,
      outlineOpacity: 0.65,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Flat compact pill button (2 controls: Label + Hit) for tabs/playback/toggles
export function pillFlat(name, position, size, label, bg, textColour = PALETTE.inkText, fontSize = 16, opts = {}) {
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
