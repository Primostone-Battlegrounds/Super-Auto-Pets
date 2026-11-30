// Direction B (Warm Wood Tabletop Storybook) + Scheme A (Gold Shield / Red Heart)
// + Scheme C (Warm-White Sticker Outline) verified Miliastra 2D design tokens.

export const IMG = {
  // Basic 6 primitives (NOTE: NEVER write .imageType on 100002..100006!)
  rect: 100001,
  circle: 100002,
  triangle: 100003,
  star4: 100004,
  star5: 100005,
  ring: 100006,

  // Soft disc & radial glows (replaces broken 107012!)
  disc: 106025,
  glowSm: 106055,
  glowMd: 106056,
  glowLg: 106057,
  gradStrip: 106091,

  // Clean 9-slice / rounded plates (replaces notched 106053!)
  parchment: 107102,
  parchmentSoft: 107103,
  parchmentBright: 107104,
  woodPlate: 107089,
  goldPlate: 107015,
  neutralPlate: 107011,
  whitePlate: 107370,
  pillCream: 107174,
  pillGreen: 107175,
  pillBlue: 107177,

  // Verified functional icons (replaces wrong 101033!)
  sword: 102035,
  heart: 102018,
  shield: 102014,
  snowflake: 102004,
  priceTag: 102040,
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
  grassTuft: 105137,
  coinIcon: 105077,
  trophyIcon: 105115,
};

export const PALETTE = {
  // Sky & atmosphere
  skyTop: '#7CCCE6',
  skyHorizon: '#BCEBF7',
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
  meadowEdge: '#4F923B',

  // Battle right-half low-saturation dusk terracotta mesa (Gate 1 blind-review tuned)
  mesaSkyTop: '#B56B57',
  mesaSkyLow: '#DFAD87',
  mesaSunCore: '#FFE7B5',
  mesaSunGlow: '#F5C487',
  mesaHillFar: '#945B4B',
  mesaHillNear: '#A96E58',
  mesaGround: '#C58B65',
  mesaLane: '#D8A67D',
  mesaFront: '#8F583E',

  // Warm walnut & honey oak tabletop
  woodWalnut: '#4B2814',
  woodDock: '#5B3118',
  woodDockLip: '#3A1D0D',
  woodOak: '#C98245',
  woodOakDark: '#B36F37',
  woodBevel: '#F0BE78',
  slotFrame: '#6A391C',
  slotSelected: '#F5BC38',
  slotFrozen: '#3FB5EA',
  slotReward: '#E8A829',

  // Parchment & cards
  parchment: '#FFF8E6',
  parchmentWarm: '#FBE7BF',
  parchmentFrozen: '#D6F3FF',
  parchmentGreen: '#E1F4C9',
  padStone: '#D4CEB8',
  padShadow: '#4A6E38',
  padMesaShadow: '#7A4A33',

  // Scheme A badges (Gold Shield ATK + Crimson Heart HP + Walnut Outline)
  inkOutline: '#3B1E0E',
  inkText: '#331D10',
  inkMuted: '#6A4B35',
  creamText: '#FFFDF5',
  atkGold: '#FFB938',
  hpCrimson: '#DC2F4A',
  perkGreen: '#2E8A4E',
  perkBg: '#FFF8E4',
  priceGold: '#FFE084',
  priceInk: '#4A260D',
  freezeTint: '#8EE4FF',
  lvBg: '#462512',

  // CTA hierarchy (Emerald primary / Honey gold / Frost blue / Warm walnut)
  ctaEmerald: '#39AD4B',
  ctaHoney: '#EBB036',
  ctaFrost: '#3CA4C4',
  ctaWalnut: '#7A4624',
  ctaDisabled: '#7A685C',
  ctaCrimson: '#C83B4B',

  // VFX & popups
  vfxGold: '#FFD65E',
  vfxWhite: '#FFFDF5',
  vfxOrange: '#FF7D2E',
  vfxDust: '#F7E3BA',
  popDamage: '#D92B44',
  popBuff: '#2E9646',
  popShield: '#2C7CC4',
  popNeutral: '#6B4226',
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

// Flat rounded button (3 controls, no wrapper container) for lean control budget
export function btnFlat(name, position, size, label, plateId, plateTint, textColour = PALETTE.creamText, fontSize = 20, opts = {}) {
  const safeFont = Math.max(16, fontSize);
  const labelH = Math.min(size[1] - 4, textHeight(safeFont, 1));
  return [
    img(`${name}Bg`, position, size, plateTint, plateId, opts.bgOpts),
    txt(`${name}Label`, [position[0], position[1] + 1], [size[0] - 12, labelH], label, safeFont, textColour, {
      outline: opts.outline !== false,
      outlineColour: PALETTE.inkOutline,
      outlineOpacity: 0.72,
      ...(opts.txtOpts || {}),
    }),
    hit(`${name}Hit`, position, size, opts.hitOpts),
  ];
}

// Flat compact pill button (2 controls: Label + Hit) for tabs/playback/toggles
export function pillFlat(name, position, size, label, bg, textColour = PALETTE.creamText, fontSize = 16, opts = {}) {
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
