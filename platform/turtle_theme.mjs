// Direction B (Warm Wood Tabletop Storybook) unified Miliastra 2D design tokens.
// Every button across all 5 screens shares ONE cohesive rounded plate family (107370)
// tinted across 4 harmonious storybook wood-and-parchment semantic roles.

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

  // Verified storybook scene props
  cloudA: 105102,
  cloudB: 105103,
  bushA: 105135,
  bushB: 105136,
};

export const PALETTE = {
  // Sky & atmosphere
  skyTop: '#7CCCE6',
  sunCore: '#FFF5C4',
  sunGlow: '#FFEFA8',
  cloud: '#FFFDF5',

  // Meadow & rolling storybook hills
  hillFar: '#72B86A',
  hillNear: '#5DA658',
  bushDark: '#3E7C4E',
  bushMid: '#4E9454',
  meadowBase: '#7AC454',
  meadowLight: '#B2E47A',

  // Battle right-half low-saturation dusk terracotta mesa
  mesaSkyTop: '#B56B57',
  mesaSunCore: '#FFE7B5',
  mesaHillNear: '#A96E58',
  mesaGround: '#C58B65',
  mesaLane: '#D8A67D',

  // Warm walnut & honey oak tabletop
  woodWalnut: '#4B2814',
  woodDock: '#5B3118',
  woodDockLip: '#3A1D0D',
  woodOak: '#C98245',
  woodOakDark: '#B36F37',
  slotFrame: '#6A391C',
  slotSelected: '#F5BC38',
  slotFrozen: '#5BA9C7',
  slotReward: '#D89128',

  // Parchment & cards
  parchment: '#FFF8E6',
  parchmentWarm: '#F5DFB0',
  parchmentFrozen: '#D6F3FF',
  parchmentGreen: '#E1F4C9',
  padStone: '#D4CEB8',
  padShadow: '#4A6E38',
  padMesaShadow: '#7A4A33',

  // Typography & stat badges
  inkOutline: '#3B1E0E',
  inkText: '#3A2010',
  inkMuted: '#6A4B35',
  creamText: '#FFFDF5',
  woodText: '#FFF6E0',
  hpCrimson: '#E03A4A',
  heartLost: '#B5A594',
  perkGreen: '#4C9346',
  perkBg: '#FFF8E4',
  priceGold: '#F5DFB0',
  priceInk: '#3A2010',
  freezeTint: '#8EE4FF',
  lvBg: '#462512',

  // Unified 4-role CTA hierarchy (all on IMG.whitePlate 107370)
  ctaPrimary: '#4C9346',      // Warm Meadow-Green (Hero Play / Battle / Next / Resume)
  ctaHoney: '#D89128',        // Warm Honey-Gold (Continue Match / Bot-fill highlight)
  ctaWalnut: '#6F4020',       // Warm Walnut Wood (Nav / Bottom shelf / Replay)
  ctaWalnutLight: '#7C4825',  // Warm Walnut Wood Light (Secondary Mode cards)
  ctaParchment: '#F5DFB0',    // Warm Cream Parchment (Reroll / Freeze / Tabs / Utility)
  ctaDanger: '#A84436',       // Warm Muted Terracotta (Exit / Sell / Back to Lobby / Cancel)
  ctaDisabled: '#8A7869',     // Warm Muted Taupe (Disabled state)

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
  const labelH = Math.min(size[1] - 4, textHeight(safeFont, 1));
  const lx = opts.labelX ?? position[0];
  const lw = opts.labelW ?? (size[0] - 12);
  return [
    img(`${name}Bg`, position, size, plateTint, plateId, opts.bgOpts),
    txt(`${name}Label`, [lx, position[1] + 1], [lw, labelH], label, safeFont, textColour, {
      outline: opts.outline !== false,
      outlineColour: PALETTE.inkOutline,
      outlineOpacity: 0.72,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Flat compact pill button (2 controls: Label + Hit) for tabs/playback/toggles
export function pillFlat(name, position, size, label, bg, textColour = PALETTE.woodText, fontSize = 16, opts = {}) {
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
