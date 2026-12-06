const plane = 100001;
const disc = 106025;
const fadedTeal = 107012;
const ticket = 106053;
const attackIcon = 102035;
const lifeIcon = 102018;
const priceIcon = 102040;
const levelIcon = 101033;
export const portraitLayers = 16;
export const pigment = {
  edge: '#1e1512', canvas: '#fff5da', ink: '#33221a', muted: '#634737', cream: '#fffcf0',
  field: '#8adcf7', rail: '#bde9a1', opposingRail: '#ffd29c', rule: '#56b64f',
  shelf: '#e9ae66', shelfRule: '#a65327', chip: '#fff0ca', primary: '#ffc450', primaryEdge: '#b95a27', secondaryEdge: '#af7751',
  primaryFace: '#ffdf70', primaryInk: '#1a0e08',
  player: '#bde9a1', enemy: '#ffd29c', market: '#f9d08c', gold: '#634012', ice: '#235a91', iceBright: '#71d9ff',
  sky: '#8adcf7', horizon: '#ddf6ff', cloud: '#fff9e8', sunCore: '#fff1a5', sunGlow: '#ffe89e',
  farSlope: '#b3e695', nearSlope: '#8dd566', lawn: '#a9e36c', lawnEdge: '#56b64f', foliage: '#d7f5a9',
  playerMark: '#285b32', enemyMark: '#823d21', woodFace: '#e9ae66', woodHighlight: '#ffd690', woodEdge: '#a65327', woodRecess: '#754021',
  attackFace: '#ffc04a', attackSword: '#914010', attackInk: '#49200d', lifeFace: '#be3151', lifeInk: '#fff8ef',
  lifeBar: '#e74b67', lifeTrack: '#4b2733', shieldFace: '#235c9f', priceFace: '#ffe192', selected: '#ffcf48', validDrop: '#239356',
};
export const textHeight = (fontSize, lines = 1) => Math.ceil(1.5 * fontSize * lines) + 10;

export function image(name, position, size, colour, options = {}) {
  return { name, kind: 'image', position, size, image: plane, colour, ...options };
}

export function roundedPlate(name, position, size, imageId, colour = '#ffffff') {
  return image(name, position, size, colour, { image: imageId });
}

function ellipse(name, position, size, colour, options = {}) {
  return image(name, position, size, colour, { image: disc, ...options });
}

export function terrain(name, position, size, colour, options = {}) {
  return image(name, position, size, colour, { image: 100002, ...options });
}

export function label(name, position, size, content = '', fontSize = 20, colour = pigment.ink, align = 'centre', background) {
  return {
    name, kind: 'text', position, size,
    text: { content, fontSize, colour, align, valign: 'middle', outline: false, autoSize: true, minFontSize: Math.min(fontSize, 16),
      ...(background && { background, backgroundOpacity: 1 }) },
  };
}

export function group(name, position, size, children, visible = true) {
  return { name, kind: 'container', position, size, children, visible };
}

export function portrait() {
  const layers = Array.from({ length: portraitLayers }, (_, index) =>
    image(`Layer${index + 1}`, [0, 0], [1, 1], pigment.cream, { visible: false }));
  return group('Portrait', [0, 27], [84, 84], layers);
}

function card(name, position, width, type, interactive = true, visible = true, front = false) {
  const size = [front ? width + 22 : width, 154];
  const market = type === 'market';
  const badgeWidth = market ? 60 : 49;
  const badgeX = market ? 35 : 26;
  const children = [
    ...(type === 'player' ? [image('DropTarget', [0, 6], [104, 54], pigment.validDrop, { image: fadedTeal, visible: false })] : []),
    ...(interactive && !market ? [image('Selected', [0, 6], [102, 47], pigment.selected, { image: 107015, visible: false })] : []),
    roundedPlate('Rim', [0, 5], [90, 34], ticket, pigment.edge),
    roundedPlate('Face', [0, 9], [90, 34], ticket, pigment[type]),
    ...(front ? [image('Front', [type === 'enemy' ? -52 : 52, 7], [22, 22], type === 'enemy' ? pigment.enemyMark : pigment.playerMark,
      { image: type === 'enemy' ? 100104 : 100103 })] : []),
    portrait(),
    label('Name', [0, -18], [width - 4, 34], '', 16),
    image('StatsPaper', [-badgeX - 12, -49], [20, 20], pigment.attackSword, { image: attackIcon }),
    image('LifePaper', [badgeX - 12, -49], [20, 20], pigment.lifeFace, { image: lifeIcon }),
    label('Detail', [-badgeX + 10, -49], [badgeWidth - 14, 38], '', 18, pigment.attackInk, 'centre', pigment.attackFace),
    label('LifeValue', [badgeX + 9, -49], [badgeWidth - 14, 38], '', 18, pigment.lifeInk, 'centre', pigment.lifeFace),
    label('Tag', [0, 58], [Math.min(width - 4, 90), 34], '', 16, market ? pigment.ice : pigment.enemyMark),
  ];
  if (market) {
    children.push(
      label('Price', [64, 46], [40, 34], '', 16, pigment.gold, 'centre', pigment.priceFace),
      image('PriceIcon', [39, 46], [21, 21], pigment.gold, { image: priceIcon, visible: false }),
      image('Frozen', [-39, 61], [19, 19], pigment.iceBright, { image: 102004, visible: false }),
    );
  } else {
    children.push(
      image('HealthTrack', [0, -71], [88, 4], pigment.lifeTrack, { visible: false }),
      image('Health', [0, -71], [88, 4], pigment.lifeBar, { visible: false }),
    );
  }
  if (type === 'player') {
    children.push(
      image('XPPaper', [-45, 39], [16, 16], pigment.selected, { image: levelIcon }),
      label('XP', [0, 59], [width, 34], '', 16),
      label('DropLabel', [0, -18], [width - 4, 34], '', 16, pigment.playerMark),
    );
  }
  if (interactive) {
    children.push({ name: 'Hit', kind: 'cursorArea', size: [width, size[1]] });
  }
  return group(name, position, size, children, visible);
}

export function button(name, position, size, title, primary = false, fontSize = primary ? 26 : 20) {
  const blue = ['Freeze', 'Auto', 'Fast'].includes(name);
  const refresh = name === 'Reroll';
  const buttonSurface = primary ? image('Face', [0, 2], [size[0] - 6, size[1] - 8], pigment.primaryFace)
    : blue ? roundedPlate('Face', [0, 2], [size[0] - 6, size[1] - 8], fadedTeal, pigment.shieldFace)
    : terrain('Face', [0, 2], [size[0] - 4, size[1] - 7], pigment.chip);
  const rim = primary ? roundedPlate('Rim', [0, 0], size, 107015, pigment.primaryEdge)
    : blue ? roundedPlate('Rim', [0, 0], size, fadedTeal, pigment.ice) : terrain('Rim', [0, 0], size, pigment.secondaryEdge);
  const titleH = Math.min(size[1] - 4, Math.max(size[1] - 8, textHeight(fontSize)));
  const titleY = Math.min(2, Math.floor((size[1] - titleH) / 2));
  return group(name, position, size, [
    ...(refresh ? [buttonSurface, image('Rim', [-76, 0], [27, 27], pigment.attackSword, { image: 101049 })] : [rim, buttonSurface]),
    label('Title', [refresh ? 16 : 0, titleY], [size[0] - (refresh ? 50 : 20), titleH], title,
      fontSize, primary ? pigment.primaryInk : blue ? pigment.cream : pigment.ink),
    { name: 'Hit', kind: 'cursorArea', size },
  ]);
}

function stat(name, x, title, paper, number) {
  const glyph = name === 'Money' ? disc : name === 'Lives' ? lifeIcon : null;
  return group(name, [x, 280], [152, 82], [
    glyph ? image('Surface', [-35, 23], [18, 18], number, { image: glyph }) : image('Surface', [0, 0], [152, 82], paper),
    label('Label', [glyph ? 11 : 0, 23], [glyph ? 120 : 144, 34], title, 16, pigment.muted),
    label('Value', [0, -17], [144, 44], '', 22, number),
  ]);
}

const slots = [1, 2, 3, 4, 5];
const offers = ['Pet1', 'Pet2', 'Pet3', 'Food1', 'Food2', 'Reward'];
export const sharedPortraitHomes = offers.slice(0, slots.length).map(name => `Shop/${name}`);
const playButtonHeight = 82;
const actions = [
  ['Buy', '购买'], ['Freeze', '冻结 / 解冻'], ['Sell', '出售'], ['Merge', '合并队员'],
  ['RewardNext', '下个奖励'],
];

export const nativeRun = {
  name: 'AutoPetsRun',
  script: 'auto_pets_run',
  showCursor: true,
  blockCursor: true,
  blockKeys: true,
  controls: [
    image('Border', [0, 0], [1202, 684], pigment.edge),
    image('Panel', [0, 0], [1192, 674], pigment.canvas),
    image('Header', [0, 280], [1172, 98], pigment.cream),
    label('Heading', [-373, 306], [374, 52], '小动物自走棋', 28, pigment.ink, 'left'),
    button('OpenMenu', [-486, 255], [142, 48], '菜单'),
    button('Reset', [-328, 255], [142, 48], '重开本局'),
    stat('Round', -105, '回合', pigment.horizon, pigment.ink),
    stat('Money', 69, '金币', pigment.priceFace, pigment.gold),
    stat('Wins', 243, '胜场', pigment.player, pigment.playerMark),
    stat('Lives', 417, '生命', pigment.enemy, pigment.lifeFace),
    group('Field', [0, 61], [1172, 334], [
      image('Surface', [0, 0], [1172, 334], pigment.sky),
      image('Cloud', [212, 137], [199, 47], pigment.cloud, { image: 105102, opacity: 0.85 }),
      ellipse('Ridge', [72, 48], [1004, 157], pigment.farSlope),
      ellipse('Divider', [-192, 34], [766, 147], pigment.nearSlope),
      image('Ground', [0, -56], [1172, 221], pigment.lawn),
      image('TrackShadow', [0, -22], [1172, 106], pigment.lawnEdge),
      image('PrepRail', [0, -15], [1172, 103], pigment.player),
      image('RivalTrack', [293, -15], [586, 103], pigment.enemy, { visible: false }),
      image('LeftBrush', [-507, 55], [152, 64], pigment.foliage, { image: 105135 }),
      image('RightBrush', [500, 52], [170, 62], pigment.foliage, { image: 105136 }),
      image('Foreground', [-515, -115], [126, 47], pigment.foliage, { image: 105135 }),
      image('Pine', [-409, 94], [49, 88], pigment.lawnEdge, { image: 105098 }),
    ]),
    label('TeamCaption', [-309, 208], [521, 36], '', 17, pigment.playerMark, 'left'),
    label('OpponentCaption', [309, 208], [521, 36], '', 17, pigment.enemyMark, 'right'),
    ...slots.map(slot => card(`Team${slot}`, [(3 - slot) * 176, 82], 106, 'player', true, true, slot === 1)),
    ...slots.map(slot => card(`Enemy${slot}`, [82 + (slot - 1) * 112, 54], 106, 'enemy', false, false, slot === 1)),
    group('Shop', [0, -119], [1172, 428], [
      image('Paper', [0, 0], [1172, 268], pigment.woodFace),
      image('Rail', [0, 0], [1172, 174], pigment.woodRecess),
      label('Caption', [-465, 106], [198, 36], '', 17, pigment.ink, 'left'),
      ...offers.map((name, index) => card(name, [-465 + index * 186, 0], 174, 'market')),
      ...actions.map(([name, title], index) => button(name, [(index - 2) * 232, -104], [172, 52], title)),
      button('Reroll', [-455, -172], [206, playButtonHeight], '刷新', true),
    ]),
    group('Tooltip', [0, -10], [420, 86], [
      image('Border', [0, 0], [420, 86], pigment.edge),
      image('Paper', [0, 0], [414, 82], pigment.cream),
      ellipse('Pointer', [0, -40], [14, 6], pigment.edge),
      label('Heading', [0, 24], [384, 34], '', 16, pigment.ink, 'left'),
      label('Body', [0, -16], [384, 46], '', 16, pigment.ink, 'left'),
    ], false),
    group('BattleFX', [0, 118], [1184, 208], [
      group('Strike', [0, 0], [66, 38], [
        ellipse('Wake', [0, 0], [64, 8], '#c68b43'),
        ellipse('Glint', [0, 0], [52, 4], '#ffe7a4'),
        ellipse('Upper', [-9, 11], [29, 5], '#f8e1a1'),
      ], false),
      group('Impact', [0, 0], [86, 60], [
        ellipse('Burst', [0, 0], [64, 41], '#f3c58a'),
        ellipse('Flash', [0, 0], [52, 33], '#fff2d6'),
        image('Spark', [32, 18], [21, 21], pigment.shieldFace, { image: 102036 }),
        label('Value', [0, 0], [58, 38], '', 18, pigment.lifeFace),
      ], false),
    ], false),
    group('Battle', [0, -170], [1152, 172], [
      image('Surface', [0, 0], [1148, 172], pigment.canvas),
      label('Outcome', [0, 64], [1038, 44], '', 22, pigment.ink),
      label('Event', [0, 25], [1038, 34], '', 16, pigment.ink),
      button('Replay', [-222, -33], [202, playButtonHeight], '下一条战斗事件'),
      button('Auto', [0, -33], [202, playButtonHeight], '暂停回放'),
      button('Fast', [222, -33], [202, playButtonHeight], '速度：1 倍'),
      button('Rewatch', [-111, -33], [202, playButtonHeight], '重新回放'),
      button('NewSeed', [111, -33], [202, playButtonHeight], '新一局'),
    ], false),
    button('Primary', [411, -291], [329, playButtonHeight], '开战', true),
    label('Hint', [-153, -292], [824, 53], '', 19, pigment.ink, 'left'),
    { ...group('Menu', [0, 0], [1202, 684], [
      image('Backdrop', [0, 0], [1202, 684], pigment.sky),
      image('Rim', [0, 0], [556, 416], pigment.edge),
      image('Paper', [0, 2], [548, 406], pigment.cream),
      label('Heading', [0, 134], [500, 63], '小动物自走棋', 34),
      label('Progress', [0, 55], [496, 34], '', 16, pigment.muted),
      button('Continue', [0, 0], [334, 56], '单人练习', true, 24),
      button('NewGame', [0, -68], [334, 52], '放弃并开新局'),
      button('Difficulty', [0, -68], [334, 52], '练习难度：标准'),
      button('Audio', [0, -139], [334, 48], '音效：开启'),
    ], false), blockCursor: true },
    { ...group('Restart', [0, 0], [1202, 684], [
      image('Shade', [0, 0], [1202, 684], pigment.edge, { opacity: 0.64 }),
      image('Paper', [0, 7], [610, 224], pigment.cream),
      label('Heading', [0, 68], [560, 44], '重开本局？', 22),
      label('Body', [0, 15], [560, 39], '清空本局阵容与战绩，用同一种子开始。', 18),
      button('Cancel', [-135, -56], [230, 50], '继续本局'),
      button('Confirm', [135, -56], [230, 50], '确认重开', true, 22),
    ], false), blockCursor: true },
  ],
};
