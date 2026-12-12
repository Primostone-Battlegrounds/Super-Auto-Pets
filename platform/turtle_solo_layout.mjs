import assert from 'node:assert/strict';
import { container, hit, img, txt } from './turtle_theme.mjs';

// Production reserve below the official 1,000-control group limit.
export const SOLO_WIDGET_BUDGET_CAP = 996;

// Each mixed bank is one continuous slice of the page's authored draw order.
// The cuts leave room for the tooltip and isolate the combat cards from the fixed HUD.
const BANK_CAPACITIES = [[10, 3, 0], [16, 1, 4], [18, 17, 6], [12, 15, 4], [11, 13, 5], [19, 6, 4]];
const SLOT_KINDS = ['image', 'text', 'cursorArea'];
const SLOT_NAMES = { image: 'Image', text: 'Text', cursorArea: 'Hit' };
const STAGE_CHROME = ['TopHud', 'LobbyFront', 'TeamFront', 'OfferFront', 'ShopFront', 'BattleFront'];
const STAGE_UNDERLAYS = ['UnitBases', 'SettlementBase', 'PetpediaBase'];
const STAGE2_CHROME = ['PetpediaFront', 'SettlementFront'];
const OVERLAY_CONTROLS = ['ShopDetail', 'BattleMenu', 'Overlays', 'StandingsTable', 'StandingsCrown'];
const CURTAIN_LEAVES = ['CurtainTop', 'CurtainBottom'];
const AIM_IMAGES = [
  'SkillGlow1', 'SkillGlow2', 'ImpactOuter', 'ImpactInner', 'ProjTrail',
  'ProjCore', 'Dust1', 'Dust2', 'EnemyHeartIcon', 'EnemyWinIcon',
  'EnemyRoundIcon', 'BtnPrevIcon', 'BtnPauseIcon', 'BtnNextIcon', 'BtnSkipIcon', 'AimTickSouth',
];
const MENU_VISUALS = {
  MenuBg: 'ModalPaper',
  BtnBattleReplayRim: 'OverlayPlate1',
  BtnBattleReplayLip: 'OverlayPlate2',
  BtnBattleReplayBg: 'OverlayPlate3',
  BtnBattleLobbyRim: 'OverlayPlate4',
  BtnBattleLobbyLip: 'OverlayPlate5',
  BtnBattleLobbyBg: 'OverlayPlate6',
  BtnBattleReplayLabel: 'BtnCloseLabel',
  BtnBattleLobbyLabel: 'BtnConfirmLabel',
  BtnBattleReplayIcon: 'OverlayActionRim',
  BtnBattleLobbyIcon: 'OverlayActionLip',
  // The name picker and match menu are mutually exclusive.
  BtnMatchAbandonRim: 'ModalHeaderBg',
  BtnMatchAbandonLip: 'OverlayPlate7',
  BtnMatchAbandonBg: 'OverlayPlate8',
  BtnMatchAbandonLabel: 'NameCommitLabel',
  BtnMatchAbandonHit: 'NameCommitHit',
};

const hidden = { active: false, visible: false };
const logicalCanvas = [1280, 720];
const imageSlot = name => img(name, [0, 0], [1, 1], '#FFFFFF', undefined, hidden);
const textSlot = name => txt(name, [0, 0], [1, 1], '', 16, '#FFFFFF', hidden);
const hitSlot = name => hit(name, [0, 0], [1, 1], hidden);
const isIn = (path, parent) => path === parent || path.startsWith(parent + '/');
const startsIn = (path, parents) => parents.some(parent => isIn(path, parent));
const bankPath = index => 'Stage/PageChrome/PageBank' + (index + 1);

function indexControls(node, path, index) {
  index.set(path, node);
  for (const child of node.children ?? []) indexControls(child, path + '/' + child.name, index);
}

function assignBanks(roles, cuts, nodes) {
  let next = 0;
  const banks = BANK_CAPACITIES.map(capacities => {
    const remaining = [...capacities];
    const slice = [];
    while (next < roles.length) {
      if (slice.length && cuts.includes(roles[next])) break;
      const type = SLOT_KINDS.indexOf(nodes[roles[next]].kind);
      assert.notEqual(type, -1, 'Only renderable controls can be assigned to page banks');
      if (remaining[type] === 0) break;
      slice.push(roles[next++]);
      remaining[type]--;
    }
    return slice;
  });
  assert.equal(next, roles.length, 'Page controls exceed the static bank allocation');
  return banks;
}

function assignCatalogBanks(roles, title, nodes) {
  const titleIndex = roles.indexOf(title);
  assert.ok(titleIndex > 0, 'Missing catalog preview boundary');
  const banks = BANK_CAPACITIES.map(() => []);
  banks[0] = roles.slice(0, titleIndex);
  const foreground = roles.slice(titleIndex);
  // Independent cards share the foreground, so each kind can use the spare slots in every bank.
  for (const [type, kind] of SLOT_KINDS.entries()) {
    assert.ok(banks[0].filter(path => nodes[path].kind === kind).length <= BANK_CAPACITIES[0][type]);
    const pending = foreground.filter(path => nodes[path].kind === kind);
    for (let i = 1; i < banks.length; i++) banks[i].push(...pending.splice(0, BANK_CAPACITIES[i][type]));
    assert.equal(pending.length, 0, 'Catalog controls exceed the static allocation for ' + kind);
  }
  const order = new Map(roles.map((role, i) => [role, i]));
  return banks.map(bank => bank.sort((a, b) => order.get(a) - order.get(b)));
}

function assignBattleSymbols(battleBanks, nodes) {
  // Rewind borrows the image previously used by autoplay. Its native infinity text and the
  // remaining transport strokes fit the free slots in the fixed HUD banks.
  const prefix = 'Stage/BattleFront/Btn';
  const keyBank = battleBanks.find(bank => bank.includes(prefix + 'NextIcon'));
  keyBank.splice(keyBank.indexOf(prefix + 'NextIcon'), 1, prefix + 'PrevMark', prefix + 'NextSymbol');
  battleBanks.at(-1).push(...['PauseMark', 'SpeedMark', 'SkipMark'].map(name => prefix + name));
  for (const [index, bank] of battleBanks.entries()) {
    for (const [kind, type] of SLOT_KINDS.entries()) {
      assert.ok(bank.filter(role => nodes[role].kind === type).length <= BANK_CAPACITIES[index][kind]);
    }
  }
}

function pageProjection(nodes) {
  const byRoot = roots => Object.keys(nodes).filter(path =>
    nodes[path].kind !== 'container' && startsIn(path, roots));
  const menuIcon = 'Stage/TopHud/BtnLobbyIcon';
  const shop = byRoot(['TopHud', 'TeamFront', 'OfferFront', 'ShopFront'].map(name => 'Stage/' + name))
    .filter(path => path !== 'Stage/TopHud/BtnStandingsLabel' &&
      !path.startsWith(menuIcon + '/') && !/^Stage\/OfferFront\/Offer[1-5]\/TopLeft$/u.test(path));
  // Three unused shop image slots and the sixteenth rank/aim image hold the lock marks.
  const tickRoot = 'Stage/BattleFront/AimTick';
  shop.push(...['West', 'East', 'North'].map(direction => tickRoot + direction));
  const sideLabels = {'Stage/TopHud/GoldVal': 'Stage/BattleFront/PlayerSide', 'Stage/TopHud/BtnStandingsLabel': 'Stage/BattleFront/EnemySide'};
  const battle = byRoot(['TopHud', 'TeamFront', 'OfferFront', 'BattleFront'].map(name => 'Stage/' + name))
    .filter(path => !/Btn(?:NextSymbol|(?:Prev|Pause|Speed|Skip)Mark)$/u.test(path) && !['Stage/TopHud/GoldIcon', 'Stage/TopHud/RoundBg'].includes(path) && !path.startsWith(menuIcon + '/')
      && !Object.values(sideLabels).includes(path) && !path.startsWith(tickRoot) && path !== 'Stage/TopHud/TierVal'
      && !/^Stage\/TopHud\/(?:Gold|Lives|Wins|Round)Rim$/u.test(path)
      && !/^Stage\/TeamFront\/Team[1-5]\/Hit$/u.test(path)
      && !/^Stage\/OfferFront\/(?:Food|Reward)/u.test(path)
      && !/^Stage\/OfferFront\/Offer[1-5]\/(?:CoinIcon|TopRight|TierDie|Hit)$/u.test(path))
    .flatMap(path => path === menuIcon ? [path, path + '/UpperBar', path + '/LowerBar'] : [sideLabels[path] ?? path]);
  const settlement = byRoot(['Stage/TeamFront', 'Stage2/SettlementFront'])
    .filter(path => !path.endsWith('/Hit') || path.startsWith('Stage2/'));
  const petpedia = byRoot(['Stage/TeamFront/Team1', 'Stage2/PetpediaFront'])
    .filter(path => !/^Stage\/TeamFront\/Team1\/(?:Hit|LvPill|PerkIcon)$/u.test(path));
  const shopUnderlays = byRoot(['Stage/UnitBases']);
  const battleUnderlays = shopUnderlays.filter(path => !/^Stage\/UnitBases\/(?:Food|Reward)/u.test(path));
  const settlementUnderlays = [...byRoot(['Stage/SettlementBase']), ...battleUnderlays];
  const petpediaUnderlays = byRoot(['Stage/PetpediaBase']);
  for (const list of [shopUnderlays, battleUnderlays, settlementUnderlays, petpediaUnderlays]) {
    assert.ok(list.length <= 13, 'Page underlay count exceeds the shared pool');
  }

  const shopTooltipCut = 'Stage/ShopFront/BtnRerollRim';
  const petpediaTooltipCut = 'Stage2/PetpediaFront/CodexTabs/Heading';
  const battleWorldStart = 'Stage/TeamFront/Team1/LvPill';
  const battleFixedStart = 'Stage/BattleFront/BtnPrevBg';
  const shopBanks = assignBanks(shop, [shopTooltipCut], nodes);
  const battleBanks = assignBanks(battle, [battleWorldStart, battleFixedStart], nodes);
  assignBattleSymbols(battleBanks, nodes);
  const petpediaBanks = assignCatalogBanks(petpedia, petpediaTooltipCut, nodes);
  const before = (banks, first) => {
    const index = banks.findIndex(slice => slice[0] === first);
    assert.ok(index > 0, 'Missing page layer boundary before ' + first);
    return index;
  };
  const worldStart = before(battleBanks, battleWorldStart);
  const worldEnd = before(battleBanks, battleFixedStart);
  const worldBanks = battleBanks.slice(worldStart, worldEnd).map((_, i) => worldStart + i + 1);
  const battleHits = shop.filter(path => /^Stage\/(?:TeamFront\/Team|OfferFront\/Offer)[1-5]\/Hit$/u.test(path));
  for (const index of worldBanks) {
    const bank = battleBanks[index - 1];
    const available = BANK_CAPACITIES[index - 1][2] - bank.filter(path => nodes[path].kind === 'cursorArea').length;
    bank.push(...battleHits.splice(0, available));
  }
  assert.equal(battleHits.length, 0, 'Battle actors exceed the world hit slots');

  return {
    lobby: { banks: assignBanks(byRoot(['Stage/LobbyFront']), [], nodes), underlays: shopUnderlays },
    shop: { banks: shopBanks, underlays: shopUnderlays, tooltipAfter: before(shopBanks, shopTooltipCut) },
    battle: { banks: battleBanks, underlays: battleUnderlays, worldBanks, tooltipAfter: worldEnd },
    settlement: { banks: assignBanks(settlement, [], nodes), underlays: settlementUnderlays },
    petpedia: { banks: petpediaBanks, underlays: petpediaUnderlays, tooltipAfter: before(petpediaBanks, petpediaTooltipCut) },
  };
}

export function composeTurtleSoloLayout(main, secondary, compendium) {
  const stage = main.controls.find(node => node.name === 'Stage');
  const overlay = secondary.controls.find(node => node.name === 'Stage2');
  const logical = new Map();
  indexControls(stage, 'Stage', logical);
  indexControls(overlay, 'Stage2', logical);
  for (const [name, y] of [['UpperBar', 8], ['LowerBar', -8]]) {
    logical.set('Stage/TopHud/BtnLobbyIcon/' + name, img(name, [0, y], [24, 4], '#211810', 100001));
  }
  for (const [name, caption] of [['PlayerSide', '玩家'], ['EnemySide', '对手']]) {
    logical.set('Stage/BattleFront/' + name, txt(name, [0, 0], [100, 30], caption, 14, '#FFFFFF', { minFontSize: 14 }));
  }
  for (const direction of ['West', 'East', 'North', 'South']) {
    const name = 'AimTick' + direction;
    const size = direction === 'West' || direction === 'East' ? [13, 5] : [5, 13];
    logical.set('Stage/BattleFront/' + name, img(name, [0, 0], size, '#1E1814', 100001, { visible: false }));
  }

  for (const key of ['Prev', 'Pause', 'Speed', 'Skip']) {
    const name = 'Btn' + key + 'Mark';
    logical.set('Stage/BattleFront/' + name, img(name, [0, 0], [1, 1], '#FFFFFF', 100001, { visible: false }));
  }
  logical.set('Stage/BattleFront/BtnNextSymbol', txt('BtnNextSymbol', [0, 290], [110, 110],
    '∞', 63, '#FFFFFF', { bold: true, minFontSize: 60, visible: false }));

  const virtual = [
    ...STAGE_CHROME.map(name => 'Stage/' + name),
    ...STAGE_UNDERLAYS.map(name => 'Stage/' + name),
    ...STAGE2_CHROME.map(name => 'Stage2/' + name),
  ];
  const tooltipPath = 'Stage/ShopFront/Tooltip';
  const nodes = {};
  const describe = (path, owner) => {
    const { children, name, ...attributes } = logical.get(path);
    nodes[path] = owner ? { ...attributes, owner } : attributes;
  };
  for (const path of logical.keys()) {
    if (startsIn(path, virtual) && !isIn(path, tooltipPath)) describe(path);
  }

  const staticPaths = {
    Stage: 'Stage',
    Stage2: 'OverlayChrome',
    [tooltipPath]: 'Stage/PageChrome/Tooltip',
  };
  for (const name of CURTAIN_LEAVES) staticPaths[`Stage2/Overlays/${name}`] = `OverlayChrome/${name}`;
  const rank = logical.get('Stage2/StandingsTable');
  const rankIcons = rank.children.filter(node => node.kind === 'image');
  assert.equal(rankIcons.length, 16, 'Expected two image slots for each of eight standings rows');
  rankIcons.forEach(({ name }, index) => {
    const path = 'Stage2/StandingsTable/' + name;
    const target = 'OverlayChrome/RankAndAimIcons/' + name;
    staticPaths[path] = target;
    describe(path, 'standings');
    if (index < AIM_IMAGES.length) {
      const aim = 'Stage/BattleFront/' + AIM_IMAGES[index];
      staticPaths[aim] = target;
      describe(aim, 'shop_aim');
    }
  });
  for (const [menuName, modalName] of Object.entries(MENU_VISUALS)) {
    const path = 'Stage2/BattleMenu/' + menuName;
    const modalPath = 'Stage2/Overlays/' + modalName;
    const physical = 'OverlayChrome/Overlays/' + modalName;
    staticPaths[path] = physical;
    staticPaths[modalPath] = physical;
    describe(path, 'battle_menu');
    describe(modalPath, 'modal');
  }

  const projection = { nodes, views: pageProjection(nodes), static: staticPaths, compendium };
  const underlays = container('PageUnderlays', [0, 0], logicalCanvas,
    Array.from({ length: 13 }, (_, i) => imageSlot('Image' + (i + 1))));
  const banks = BANK_CAPACITIES.map((capacities, i) => container('PageBank' + (i + 1), [0, 0], logicalCanvas,
    capacities.flatMap((n, kind) => Array.from({ length: n }, (_, j) =>
      [imageSlot, textSlot, hitSlot][kind](SLOT_NAMES[SLOT_KINDS[kind]] + (j + 1))))));
  const chrome = container('PageChrome', [0, 0], logicalCanvas, [...banks, logical.get(tooltipPath)]);
  const stageChildren = stage.children.flatMap(node => {
    if (node.name === 'SettlementBase') return [underlays];
    if (node.name === 'PortraitPool') return [node, chrome];
    return [...STAGE_CHROME, ...STAGE_UNDERLAYS].includes(node.name) ? [] : [node];
  });
  const menu = logical.get('Stage2/BattleMenu');
  const upperChildren = OVERLAY_CONTROLS.flatMap(name => {
    const node = logical.get('Stage2/' + name);
    if (name === 'BattleMenu') return [{ ...menu, children: menu.children.filter(item => item.kind === 'cursorArea' && !Object.hasOwn(MENU_VISUALS, item.name)) }];
    if (name === 'Overlays') return [{ ...node, children: node.children.filter(item => !CURTAIN_LEAVES.includes(item.name)) }];
    if (name !== 'StandingsTable') return [node];
    return [
      container('RankAndAimIcons', rank.position, rank.size, rankIcons, hidden),
      { ...rank, children: rank.children.filter(item => item.kind !== 'image') },
    ];
  });
  // Curtains cover the whole outgoing page, including the ranking layers above normal modal backing plates.
  const curtains = CURTAIN_LEAVES.map(name => logical.get(`Stage2/Overlays/${name}`));
  const layout = {
    ...main,
    controls: [
      ...main.controls.map(node => node === stage ? { ...stage, children: stageChildren } : node),
      { ...overlay, name: 'OverlayChrome', children: [...upperChildren, ...curtains] },
    ],
  };
  return { layout, projection };
}

export function turtleSoloControlPath(projection, view, logicalPath) {
  const page = projection.views[view];
  assert.ok(page, 'Unknown solo page: ' + view);
  for (const [i, bank] of page.banks.entries()) {
    if (!bank.includes(logicalPath)) continue;
    const kind = projection.nodes[logicalPath].kind;
    const ordinal = bank.slice(0, bank.indexOf(logicalPath) + 1)
      .filter(path => projection.nodes[path].kind === kind).length;
    return bankPath(i) + '/' + SLOT_NAMES[kind] + ordinal;
  }
  const underlayIndex = page.underlays.indexOf(logicalPath);
  if (underlayIndex >= 0) return 'Stage/PageUnderlays/Image' + (underlayIndex + 1);
  const owner = projection.nodes[logicalPath]?.owner;
  if (Object.hasOwn(projection.static, logicalPath)) {
    return owner === 'shop_aim' && view !== 'shop' ? null : projection.static[logicalPath];
  }
  if (projection.nodes[logicalPath]) return null;
  const parent = Object.keys(projection.static)
    .filter(path => isIn(logicalPath, path)).sort((a, b) => b.length - a.length)[0];
  return parent ? projection.static[parent] + logicalPath.slice(parent.length) : null;
}

export function serializeTurtleSoloProjection(projection) {
  // Encode repeated role paths and styles once. The packaged Lua reconstructs
  // the same declarations used by the layout reader, with a separate style
  // table for each logical text control.
  const intern = (values, value) => {
    if (!values.has(value)) values.set(value, values.size + 1);
    return values.get(value);
  };
  const directories = new Map();
  const names = new Map();
  const attributes = new Map();
  const styles = new Map();
  const roleIds = new Map();
  const rows = [];
  const kinds = [...SLOT_KINDS, 'container'];
  for (const [path, spec] of Object.entries(projection.nodes)) {
    roleIds.set(path, rows.length + 1);
    const separator = path.lastIndexOf('/');
    const { kind, position, size, ...extra } = spec;
    const values = Object.entries(extra).flatMap(([name, value]) => {
      const key = intern(attributes, name);
      if (name !== 'text') return [key, value];
      const { content, ...style } = value;
      return [key, [intern(styles, JSON.stringify(style)), content]];
    });
    rows.push([
      intern(directories, path.slice(0, separator)), intern(names, path.slice(separator + 1)),
      kinds.indexOf(kind) + 1, ...position, ...size, ...values,
    ]);
  }
  const views = Object.fromEntries(Object.entries(projection.views).map(([page, view]) => [
    page, {
      ...view,
      banks: view.banks.map(bank => bank.map(role => roleIds.get(role))),
      underlays: view.underlays.map(role => roleIds.get(role)),
    },
  ]));
  const packed = {
    directories: [...directories.keys()], names: [...names.keys()], attributes: [...attributes.keys()],
    styles: [...styles.keys()].map(style => JSON.parse(style)), kinds, rows, views,
    static: projection.static, compendium: projection.compendium,
  };
  const quoted = value => '"' + value.replace(/["\\\x00-\x1f]/gu, char =>
    char === '"' || char === '\\' ? '\\' + char : '\\' + String(char.charCodeAt(0)).padStart(3, '0')) + '"';
  const keywords = new Set([
    'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'goto', 'if',
    'in', 'local', 'nil', 'not', 'or', 'repeat', 'return', 'then', 'true', 'until', 'while',
  ]);
  const keyOf = key => /^[a-zA-Z_]\w*$/u.test(key) && !keywords.has(key) ? key : null;
  const occurrences = new Map();
  const collect = value => {
    if (typeof value === 'string') {
      occurrences.set(value, (occurrences.get(value) ?? 0) + 1);
    } else if (Array.isArray(value)) {
      value.forEach(collect);
    } else if (value && typeof value === 'object') {
      for (const [key, item] of Object.entries(value)) {
        if (!keyOf(key)) collect(key);
        collect(item);
      }
    }
  };
  collect(packed);
  const strings = new Map();
  for (const [value, count] of occurrences) {
    const size = Buffer.byteLength(quoted(value));
    if (count * (size - 7) > size + 1) strings.set(value, strings.size + 1);
  }
  const serialize = value => {
    if (typeof value === 'string') return strings.has(value) ? 's[' + strings.get(value) + ']' : quoted(value);
    if (Array.isArray(value)) return '{' + value.map(serialize).join(',') + '}';
    if (value && typeof value === 'object') return '{' + Object.entries(value).map(([key, item]) =>
      (keyOf(key) ?? '[' + serialize(key) + ']') + '=' + serialize(item)).join(',') + '}';
    return value === undefined || value === null ? 'nil' : String(value);
  };
  return '(function() local s={' + [...strings.keys()].map(quoted).join(',') + '};local p=' + serialize(packed) + `
    local paths, nodes = {}, {}
    for id, row in ipairs(p.rows) do
      local path = p.directories[row[1]] .. "/" .. p.names[row[2]]
      local node = {kind=p.kinds[row[3]],position={row[4],row[5]},size={row[6],row[7]}}
      for i=8,#row,2 do
        local key, value = p.attributes[row[i]], row[i+1]
        if key == "text" then
          local text = {content=value[2]}
          for property, item in pairs(p.styles[value[1]]) do text[property] = item end
          value = text
        end
        node[key] = value
      end
      paths[id], nodes[path] = path, node
    end
    local function link(roles)
      for i, id in ipairs(roles) do roles[i] = paths[id] end
    end
    for _, view in pairs(p.views) do
      for _, bank in ipairs(view.banks) do link(bank) end
      link(view.underlays)
    end
    return {nodes=nodes,views=p.views,static=p.static,compendium=p.compendium}
  end)()`;
}
