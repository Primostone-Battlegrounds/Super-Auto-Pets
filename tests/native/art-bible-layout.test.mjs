import assert from 'node:assert/strict';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { gameLayout } from '../../platform/game-native.mjs';
import { turtleLayout } from '../../platform/turtle-native.mjs';
import { PORTRAIT_CAPACITIES, WIDGET_BUDGET_CAP, countLayoutMetrics } from '../../platform/turtle_layout.mjs';
import { formalBuildLabel, readProductRelease } from '../../scripts/product-release.mjs';

const duelRules = { PET_SLOTS: 3, FOOD_SLOTS: 2, TEAM_SIZE: 5 };
const { scope } = readProductRelease(fileURLToPath(new URL('../../', import.meta.url)));
const buildLabel = formalBuildLabel({ gameVersion: scope.gameVersion, sourceRevision: 'a'.repeat(40) });

const layouts = [
  ['formal', gameLayout(duelRules, false, buildLabel, false), 503],
  ['internal', gameLayout(duelRules, true, false, false), 995],
  ['internal-guide', gameLayout(duelRules, true, false, true), 999],
];

function walkControls(nodes, visitor, parent = '', bounds = [1280, 720], ox = 0, oy = 0) {
  for (const control of nodes) {
    const path = parent ? `${parent}/${control.name}` : control.name;
    const [dx, dy] = control.position ?? [0, 0];
    const [w, h] = control.size;
    const gx = ox + dx;
    const gy = oy + dy;
    visitor({ control, path, parent, bounds, dx, dy, gx, gy, w, h });
    if (control.children) walkControls(control.children, visitor, path, control.size, gx, gy);
  }
}

function collectColours(layout) {
  const colours = new Set();
  walkControls(layout.controls, ({ control }) => {
    if (control.colour) colours.add(control.colour.toLowerCase());
    if (control.text?.colour) colours.add(control.text.colour.toLowerCase());
    if (control.text?.background) colours.add(control.text.background.toLowerCase());
  });
  return colours;
}

function assertNonOverlapping(label, hits) {
  for (const hit of hits) {
    assert.ok(
      Math.abs(hit.gx) + hit.w / 2 <= 600.001 && Math.abs(hit.gy) + hit.h / 2 <= 332.001,
      `${label}: ${hit.path} outside 1200x664 safe area (${hit.gx}, ${hit.gy}, ${hit.w}x${hit.h})`,
    );
  }
  for (let i = 0; i < hits.length; i++) {
    for (let j = i + 1; j < hits.length; j++) {
      const a = hits[i];
      const b = hits[j];
      const ox = Math.min(a.gx + a.w / 2, b.gx + b.w / 2) - Math.max(a.gx - a.w / 2, b.gx - b.w / 2);
      const oy = Math.min(a.gy + a.h / 2, b.gy + b.h / 2) - Math.max(a.gy - a.h / 2, b.gy - b.h / 2);
      assert.ok(
        ox <= 0.001 || oy <= 0.001,
        `${label}: cursorArea overlap between ${a.path} and ${b.path} (${ox.toFixed(1)}x${oy.toFixed(1)})`,
      );
    }
  }
}

test('controls satisfy TASK-41 text sizing, parent bounds, and control budgets', () => {
  for (const [name, layout, expectedCount] of layouts) {
    let count = 0;
    let texts = 0;
    walkControls(layout.controls, ({ control, path, bounds, dx, dy, w, h }) => {
      count++;
      assert.ok(
        Math.abs(dx) + w / 2 <= bounds[0] / 2 + 0.001 && Math.abs(dy) + h / 2 <= bounds[1] / 2 + 0.001,
        `${name}: ${path} exceeds parent bounds [${bounds}]`,
      );
      if (control.kind === 'text') {
        texts++;
        const fs = control.text.fontSize;
        const lines = Math.max(1, (control.text.content || '').split('\n').length);
        const minSafe = Math.ceil(1.5 * fs) + 8;
        const artBibleMin = Math.ceil(1.5 * fs * lines) + 10;
        assert.ok(fs >= 16, `${name}: ${path} fontSize ${fs} < 16`);
        assert.ok(h >= minSafe, `${name}: ${path} height ${h} < ${minSafe} (fontSize=${fs})`);
        assert.ok(h >= artBibleMin, `${name}: ${path} height ${h} < ${artBibleMin} (fontSize=${fs}, lines=${lines})`);
      }
    });
    assert.equal(count, expectedCount, `${name}: control count`);
    assert.ok(texts > 50, `${name}: expected substantial text coverage, got ${texts}`);
  }
});

test('ART_BIBLE.md sunny meadow, warm wood, and high-contrast badge palette is applied with no legacy muddy colors', () => {
  const formalColours = collectColours(layouts[0][1]);
  const internalColours = collectColours(layouts[1][1]);

  const formalBackdrop = layouts[0][1].controls.find(c => c.name === 'GameBackdrop');
  assert.equal(formalBackdrop.colour.toLowerCase(), '#8adcf7');

  const requiredFormal = [
    '#8adcf7', '#ddf6ff', '#fff1a5', '#ffe89e', '#b3e695', '#8dd566', '#a9e36c', '#56b64f',
    '#bde9a1', '#ffd29c', '#e9ae66', '#ffd690', '#a65327', '#754021', '#f9d08c', '#1e1512',
    '#fff5da', '#fffcf0', '#ffc04a', '#49200d', '#be3151', '#fff8ef', '#ffe192', '#634012',
    '#ffc450', '#b95a27', '#235c9f', '#235a91',
  ];
  for (const hex of requiredFormal) {
    assert.ok(formalColours.has(hex), `formal layout missing ART_BIBLE token ${hex}`);
  }

  const requiredInternal = [
    '#8adcf7', '#b3e695', '#8dd566', '#a9e36c', '#56b64f', '#bde9a1', '#ffd29c',
    '#e9ae66', '#754021', '#f9d08c', '#1e1512', '#fff5da', '#ffc04a', '#49200d',
    '#be3151', '#fff8ef', '#ffe192', '#634012', '#ffc450', '#b95a27', '#71d9ff', '#235a91',
  ];
  for (const hex of requiredInternal) {
    assert.ok(internalColours.has(hex), `internal layout missing ART_BIBLE token ${hex}`);
  }

  const bannedLegacy = ['#587454', '#3a5541', '#c4ddc9', '#e4e6ba', '#d6ece5', '#f5dbd1'];
  for (const hex of bannedLegacy) {
    assert.ok(!formalColours.has(hex), `formal layout still uses legacy colour ${hex}`);
    assert.ok(!internalColours.has(hex), `internal layout still uses legacy colour ${hex}`);
  }
});

test('active cursorAreas do not overlap and stay within the 1200x664 safe rectangle across all phases', () => {
  for (const [name, layout] of layouts) {
    const allHits = [];
    walkControls(layout.controls, entry => {
      if (entry.control.kind === 'cursorArea') allHits.push(entry);
    });
    const pick = (inc, exc = []) => allHits.filter(
      h => inc.some(re => re.test(h.path)) && !exc.some(re => re.test(h.path)),
    );
    const byPath = new Map(allHits.map(hit => [hit.path, hit]));
    const cards = ['Offer1', 'Offer2', 'Offer3', ...(name === 'formal' ? ['Offer4', 'Offer5'] : []),
      'Team1', 'Team2', 'Team3', 'Team4', 'Team5', 'Reward'];
    for (const card of cards) {
      const hit = byPath.get(`Room/Match/Shop/${card}/Hit`);
      const inspectHit = byPath.get(`Room/Match/Shop/Inspect${card}/Hit`);
      assert.ok(hit && inspectHit, `${name}: missing hit pair for ${card}`);
      assert.equal(hit.w, 90, hit.path);
      assert.ok(inspectHit.w >= 56, inspectHit.path);
      const gap = (inspectHit.gx - inspectHit.w / 2) - (hit.gx + hit.w / 2);
      assert.ok(gap >= 8, `${name}: ${hit.path} and ${inspectHit.path} have a ${gap}px gap`);
    }
    assertNonOverlapping(`${name} Lobby (choices)`, pick([/^Lobby\//], [/^Lobby\/Continue\//]));
    assertNonOverlapping(`${name} Lobby (continue)`, pick([/^Lobby\//], [/^Lobby\/Choices\//]));
    assertNonOverlapping(`${name} Room Shop`, pick([/^Room\//], [/^Room\/Match\/Replay\//, /^Room\/Match\/ResultReplay\//]));
    assertNonOverlapping(
      `${name} Room Replay`,
      pick([/^Room\//], [/^Room\/Match\/Shop\//, /^Room\/Match\/Ready\//, /^Room\/Match\/ResultReplay\//]),
    );
    if (name !== 'formal') {
      assertNonOverlapping(
        `${name} Practice Shop`,
        pick([/^Practice\//], [/^Practice\/Battle\//, /^Practice\/Menu\//, /^Practice\/Restart\//]),
      );
      assertNonOverlapping(
        `${name} Practice Battle (replaying)`,
        pick([/^Practice\/(OpenMenu|Primary|Battle\/(Replay|Auto|Fast))\//]),
      );
      assertNonOverlapping(
        `${name} Practice Battle (settled)`,
        pick([/^Practice\/(OpenMenu|Primary|Battle\/(Rewatch|NewSeed))\//]),
      );
    }
  }
});

test('existing Miliastra control paths and portrait anchors are preserved', () => {
  const pathsFor = layout => {
    const map = new Map();
    walkControls(layout.controls, entry => map.set(entry.path, entry.control));
    return map;
  };
  const formalMap = pathsFor(layouts[0][1]);
  for (const required of [
    'GameBackdrop', 'Lobby/Title', 'Lobby/Status', 'Lobby/Choices/Room/Hit', 'Lobby/Continue/Hit',
    'Lobby/Feedback', 'Lobby/Help', 'Lobby/Cancel/Hit', 'Lobby/Exit/Hit', 'Lobby/BuildVersion',
    'PortraitPool/Team1/Portrait', 'PortraitPool/Shop/Pet1/Portrait', 'BadgePool/Attack1', 'BadgePool/Life1',
    'BadgePool/Price1', 'Room/Match/Shop', 'Room/Match/Shop/Offer1/Hit', 'Room/Match/Shop/Team1/Hit',
    'Room/Match/Replay', 'Room/Match/Settlement/Placement', 'Room/Match/ResultReplay/Hit',
    'Room/Standings/Seat8Detail', 'Room/Back/Hit',
  ]) {
    assert.ok(formalMap.has(required), `formal missing control path ${required}`);
  }
  const internalMap = pathsFor(layouts[1][1]);
  for (const required of [
    'Lobby/Choices/Practice/Hit', 'Lobby/Choices/Duel/Hit', 'Practice/Team1/Portrait',
    'Practice/Shop/Pet1/Hit', 'Practice/Primary/Hit', 'Practice/Tooltip/Heading', 'Practice/Battle/Outcome',
    'Duel/ReplayBoard/BadgePool/Attack1', 'Duel/Back/Hit',
  ]) {
    assert.ok(internalMap.has(required), `internal missing control path ${required}`);
  }
  assert.deepEqual(internalMap.get('Practice/Team1/Portrait').position, [0, 27]);
});

function at(layout, path) {
  return path.split('/').reduce((parent, name) => parent?.children.find(control => control.name === name),
    { children: layout.controls });
}

function box({ position: [x, y] = [0, 0], size: [w, h] }) {
  return { left: x - w / 2, right: x + w / 2, bottom: y - h / 2, top: y + h / 2 };
}

function intersects(a, b) {
  return a.left < b.right && b.left < a.right && a.bottom < b.top && b.bottom < a.top;
}

function contains(outer, inner) {
  return inner.left >= outer.left && inner.right <= outer.right
    && inner.bottom >= outer.bottom && inner.top <= outer.top;
}

function luminance(hex) {
  const [r, g, b] = hex.slice(1).match(/../g).map(channel => {
    const srgb = Number.parseInt(channel, 16) / 255;
    return srgb <= 0.04045 ? srgb / 12.92 : ((srgb + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

test('shop primary actions use a flat opaque face with at least 6:1 contrast', () => {
  for (const [name, layout] of layouts) {
    const actions = [
      ['Room/Match/Shop/Reroll', 'Surface', 'Text'],
      ['Room/Match/Ready', 'Surface', 'Text'],
      ...(name === 'formal' ? [] : [['Practice/Shop/Reroll', 'Face', 'Title'], ['Practice/Primary', 'Face', 'Title']]),
    ];
    for (const [path, faceName, textName] of actions) {
      const face = at(layout, `${path}/${faceName}`);
      const caption = at(layout, `${path}/${textName}`);
      assert.equal(face.image, 100001, path);
      assert.equal(face.opacity ?? 1, 1, path);
      const contrast = (luminance(face.colour) + 0.05) / (luminance(caption.text.colour) + 0.05);
      assert.ok(contrast >= 6, `${name} ${path}: ${contrast.toFixed(2)}:1`);
    }
  }
});

test('formal lobby and shop use a warm gold disk for the sun halo', () => {
  for (const path of ['Lobby/SunGlow', 'Room/Match/Shop/SunGlow']) {
    const halo = at(layouts[0][1], path);
    assert.equal(halo.image, 106025, path);
    assert.equal(halo.colour.toLowerCase(), '#ffe89e', path);
  }
});

test('formal shop sun is in the sky and clear of foreground art', () => {
  const { children } = at(layouts[0][1], 'Room/Match/Shop');
  const find = name => children.find(control => control.name === name);
  const index = name => children.indexOf(find(name));
  const sky = box(find('Sky'));
  const glow = box(find('SunGlow'));
  const core = box(find('SunCore'));
  assert.ok(contains(sky, glow) && contains(glow, core));
  assert.ok(index('Horizon') < index('SunGlow') && index('SunGlow') < index('SunCore'));
  for (const name of ['ShopCloud', 'TeamFront']) assert.ok(index('SunCore') < index(name), name);
  for (const name of ['Lawn', 'OwnField', 'GroveRight', 'GroveLeft', 'ShopCloud', 'TeamFront', 'FarSlope', 'NearSlope']) {
    assert.ok(!intersects(core, box(find(name))), name);
  }
});

test('shop offer touch targets and pooled badges leave room for freeze', () => {
  for (const [name, layout] of layouts) {
    const shop = at(layout, 'Room/Match/Shop');
    const find = name => shop.children.find(control => control.name === name);
    const badgePool = at(layout, name === 'formal' ? 'BadgePool' : 'Duel/ReplayBoard/BadgePool');
    for (let slot = 1; slot <= 5; slot++) {
      const offer = find(`Offer${slot}`);
      const inspect = find(`InspectOffer${slot}`);
      const freeze = find(`Freeze${slot}`);
      const offerBox = box(offer);
      const freezeBox = box(freeze);
      const [x, y] = offer.position;
      const caption = offer.children.find(control => control.name === 'Text');
      assert.ok(offerBox.bottom - freezeBox.top >= 8, `${name} offer ${slot}`);
      assert.ok(freeze.children.find(control => control.name === 'Hit').size[1] >= 52);
      if (inspect) {
        assert.ok(!intersects(offerBox, freezeBox) && !intersects(box(inspect), freezeBox));
      }
      // The room runtime places this pool after the cards using their caption and lower edge.
      const statsX = x + caption.position[0] + 5;
      const statsY = offerBox.bottom + 18;
      for (const [badgeName, bx, by] of [
        [`Attack${5 + slot}`, statsX - 28, statsY],
        [`Life${5 + slot}`, statsX + 28, statsY],
        [`Price${slot}`, x + (slot <= 3 ? 42 : 47), y + 27],
      ]) {
        const { size } = badgePool.children.find(control => control.name === badgeName);
        const badge = box({ position: [bx, by], size });
        assert.ok(contains(offerBox, badge), `${name} offer ${slot} ${badgeName}`);
        assert.ok(!intersects(badge, freezeBox), `${name} freeze ${slot} ${badgeName}`);
      }
      if (name === 'formal') {
        assert.ok(contains(box(find('TrayEdge')), freezeBox));
        assert.ok(freezeBox.bottom > box(find('AbilityPaper')).top);
      }
    }
  }
});

test('formal shop details have a paper card below the tray and above the action row', () => {
  const shop = at(layouts[0][1], 'Room/Match/Shop');
  const find = name => shop.children.find(control => control.name === name);
  const card = find('AbilityPaper');
  assert.ok(card, 'expected a dedicated paper card for shop details');
  assert.equal(card.colour, '#fffcf0');
  const top = node => node.position[1] + node.size[1] / 2;
  const bottom = node => node.position[1] - node.size[1] / 2;
  assert.ok(top(card) <= bottom(find('TrayOutline')) - 4);
  assert.ok(bottom(card) >= top(find('Sell')));
  for (const name of ['AbilityTitle', 'AbilityBody']) {
    const label = find(name);
    assert.ok(top(label) <= top(card) && bottom(label) >= bottom(card), name);
    assert.ok(label.size[0] <= card.size[0] - 24, name);
  }
});

test('each eight-seat layout has a comfortable replay speed hit area', () => {
  for (const [name, layout] of layouts) {
    const hit = at(layout, 'Room/Match/Replay/Speed/Hit');
    assert.ok(hit, `${name} replay is missing the speed button`);
    assert.ok(hit.size[0] >= 120 && hit.size[1] >= 48, name);
  }
});

test('Turtle compile-time friendDuel switch controls BtnDuel while preserving solo modes and full 5-tab Petpedia', () => {
  const solo = turtleLayout({ friendDuel: false });
  const withFriend = turtleLayout({ friendDuel: true });
  function names(layout, screen, match) {
    return at(layout, `Stage/${screen}`).children.map(control => control.name).filter(name => match.test(name));
  }
  const modes = /^Btn(?:Room|Arena|Duel)Hit$/u;
  const tabs = /^Tab\w+Hit$/u;
  const allTabs = ['TabPetsHit', 'TabRareHit', 'TabTokensHit', 'TabFoodsHit', 'TabPerksHit'];
  assert.deepEqual(names(solo, 'LobbyFront', modes), ['BtnRoomHit', 'BtnArenaHit']);
  assert.deepEqual(names(solo, 'PetpediaFront', tabs), allTabs);
  const soloMetrics = countLayoutMetrics(solo);
  assert.ok(soloMetrics.total <= WIDGET_BUDGET_CAP);
  assert.ok(soloMetrics.maxChildren <= 48);
  assert.deepEqual(names(withFriend, 'LobbyFront', modes), ['BtnRoomHit', 'BtnArenaHit', 'BtnDuelHit']);
  assert.deepEqual(names(withFriend, 'PetpediaFront', tabs), allTabs);
  const friendMetrics = countLayoutMetrics(withFriend);
  assert.ok(friendMetrics.total <= WIDGET_BUDGET_CAP);
  assert.ok(friendMetrics.maxChildren <= 48);
});

test('Turtle v3.0.0 PortraitPool (11x44L+2x20L), 44L Tooltip Preview, and shared StandingsTable stay within 996-widget and 48-children budgets', () => {
  assert.deepEqual(PORTRAIT_CAPACITIES, [44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 20, 20]);
  for (const [label, layout] of [
    ['diagnostic', turtleLayout()],
    ['formal', turtleLayout({ formal: true })],
  ]) {
    const metrics = countLayoutMetrics(layout);
    assert.ok(metrics.total <= WIDGET_BUDGET_CAP, `${label} exceeds ${WIDGET_BUDGET_CAP} widgets: ${metrics.total}`);
    assert.ok(metrics.maxChildren <= 48, `${label} exceeds 48 direct children: ${metrics.maxChildren}`);

    const pool = at(layout, 'Stage/PortraitPool');
    assert.equal(pool.children.length, PORTRAIT_CAPACITIES.length, `${label} slot count`);
    PORTRAIT_CAPACITIES.forEach((cap, idx) => {
      const slot = pool.children[idx];
      assert.equal(slot.name, `Slot${idx + 1}`);
      const layerCount = slot.children.filter(c => /^Layer\d+$/u.test(c.name)).length;
      assert.equal(layerCount, cap, `${label} ${slot.name} layer capacity`);
      assert.ok(slot.children.length <= 48, `${label} ${slot.name} direct children <= 48`);
    });

    // Dedicated 44-layer Tooltip preview portrait (independent of 13-slot PortraitPool)
    const previewPortrait = at(layout, 'Stage/ShopFront/Tooltip/PreviewPortrait');
    assert.ok(previewPortrait, `${label} missing Tooltip/PreviewPortrait`);
    assert.equal(previewPortrait.children.filter(c => /^Layer\d+$/u.test(c.name)).length, 44, `${label} PreviewPortrait must have 44 layers`);

    // Shared structured 8-row StandingsTable with 32 flat controls (8 x 4: Text + Heart + Trophy + merged Life/Win)
    const standings = at(layout, 'Stage/StandingsTable');
    assert.equal(standings.children.length, 32, `${label} StandingsTable flat 8x4 child count`);
    assert.equal(at(layout, 'Stage/Overlays').children.some(c => c.name === 'StandingsBody'), false, `${label} legacy StandingsBody removed`);
    assert.equal(at(layout, 'Stage/SettlementFront').children.some(c => c.name === 'RanksLeft' || c.name === 'SelfRowBg'), false, `${label} legacy settlement ranks removed`);

    // Reclaimed obsolete/redundant controls must stay absent
    assert.equal(at(layout, 'Stage/TopHud').children.some(c => c.name === 'LivesIcon'), false, `${label} LivesIcon reclaimed`);
    const unitBaseNames = new Set(at(layout, 'Stage/UnitBases').children.map(c => c.name));
    for (const removed of ['OfferPaper1', 'OfferPaper5', 'FoodPaper1', 'FoodPaper2', 'RewardPaper']) {
      assert.equal(unitBaseNames.has(removed), false, `${label} ${removed} reclaimed`);
    }
    const shopFrontNames = new Set(at(layout, 'Stage/ShopFront').children.map(c => c.name));
    for (const removed of ['BtnFreezeBg', 'BtnSellBg', 'BtnRerollLip', 'BtnBattleLip', 'CtxActionLip']) {
      assert.equal(shopFrontNames.has(removed), false, `${label} ShopFront/${removed} reclaimed`);
    }
    assert.equal(at(layout, 'Stage/SettlementFront').children.some(c => c.name === 'BtnNextRoundLip'), false, `${label} BtnNextRoundLip reclaimed`);
    assert.equal(at(layout, 'Stage/PetpediaFront').children.some(c => c.name === 'Counts'), false, `${label} PetpediaFront/Counts reclaimed`);
    const battleFrontNames = new Set(at(layout, 'Stage/BattleFront').children.map(c => c.name));
    assert.equal(battleFrontNames.has('EnemyWinVal') || battleFrontNames.has('EnemyRoundVal'), false, `${label} EnemyWinVal/EnemyRoundVal reclaimed`);

    // Wave 1 R1/R2/R3 scene depth, unified BtnCtxAction, ToastBg, 44L Tooltip preview, and single-sprite 3D CTAs
    for (const reqPath of [
      'Stage/SceneBg/SkyGrad', 'Stage/SceneBg/CloudR', 'Stage/SceneBg/MtnFarL', 'Stage/SceneBg/TreeL',
      'Stage/SceneBg/BushMidL', 'Stage/SceneBg/FenceProp', 'Stage/SceneBg/FgFlower', 'Stage/SceneBg/FgFlowerR',
      'Stage/SceneBg/ShopGrassFringeL', 'Stage/SceneBg/ShopGrassFringeR',
      'Stage/SceneBg/BattleRightBg/BiomeSkyGrad',
      'Stage/SceneBg/BattleRightBg/BiomePeakL', 'Stage/SceneBg/BattleRightBg/BiomePeakR',
      'Stage/SceneBg/BattleRightBg/BiomePropA', 'Stage/SceneBg/BattleRightBg/BiomeSeam',
      'Stage/LobbyFront/BrandBunting', 'Stage/LobbyFront/BrandMedallion',
      'Stage/ShopFront/BtnCtxActionBg', 'Stage/ShopFront/BtnCtxActionHit', 'Stage/ShopFront/ToastBg',
      'Stage/ShopFront/Tooltip/PreviewBg', 'Stage/ShopFront/Tooltip/PreviewName',
      'Stage/SettlementFront/BtnNextRoundBg', 'Stage/Overlays/ScrimHit',
    ]) {
      assert.ok(at(layout, reqPath), `${label} missing Wave 1 control ${reqPath}`);
    }
  }
});
