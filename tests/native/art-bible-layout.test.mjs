import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { gameLayout } from '../../platform/game-native.mjs';
import { turtleInterface, turtleOverlayLayout, turtleScript } from '../../platform/turtle-native.mjs';
import {
  LAYOUT_COORDS,
  MAX_DIRECT_CHILDREN,
  OVERLAY_WIDGET_BUDGET_CAP,
  PORTRAIT_CAPACITIES,
  SOLO_WIDGET_BUDGET_CAP,
  TOTAL_WIDGET_BUDGET_CAP,
  WIDGET_BUDGET_CAP,
  buildTurtleLayout,
  buildTurtleOverlayLayout,
  buildTurtleSoloLayout,
  countLayoutMetrics,
  turtleSoloControlPath,
} from '../../platform/turtle_layout.mjs';
import { formalBuildLabel, readProductRelease } from '../../scripts/product-release.mjs';

const baton2Primary = friendDuel => buildTurtleLayout(turtleInterface, turtleScript, { friendDuel });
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

test('solo tooltip critical fields carry an opaque native background matching the visible card', () => {
  const { layout } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  let tooltip;
  walkControls(layout.controls, ({ path, control }) => {
    if (path === 'Stage/PageChrome/Tooltip') tooltip = control;
  });
  const nodes = Object.fromEntries(tooltip.children.map(node => [node.name, node]));
  for (const name of ['Header', 'TipCoinVal', 'Body']) {
    const field = nodes[name].text;
    assert.equal(field.background, nodes.PreviewBg.colour, name);
    assert.equal(field.backgroundOpacity, 1, name);
    assert.ok((luminance(field.background) + 0.05) / (luminance(field.colour) + 0.05) >= 4.5, name);
  }
  assert.ok((luminance(nodes.PreviewBg.colour) + 0.05) / (luminance(nodes.PreviewName.text.colour) + 0.05) >= 4.5);
});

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
        if (/^Stage\/BattleFront\/Btn(?:Prev|Pause|Next|Skip)Label$/.test(path)) {
          assert.equal(fs, 13, `${name}: ${path} playback label fontSize`);
        } else {
          assert.ok(fs >= 16, `${name}: ${path} fontSize ${fs} < 16`);
        }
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

test('Legacy Turtle Baton 2 authoring layouts preserve the friendDuel switch, scriptless overlay, and 1200 combined control budget', () => {
  const overlay = turtleOverlayLayout();
  const overlayMetrics = countLayoutMetrics(overlay);
  assert.equal(overlay.name, 'AutoPetsTurtleV3Overlay');
  assert.equal(overlay.showCursor, true, 'Group 2 must set showCursor=true so Miliastra dispatches cursorArea clicks');
  assert.equal(overlay.blockCursor, false, 'Group 2 must set blockCursor=false for click-through when hidden');
  assert.equal(overlay.blockKeys, false, 'Group 2 must set blockKeys=false');
  assert.equal(overlay.script, undefined, 'Group 2 must be scriptless');
  assert.ok(overlayMetrics.total <= OVERLAY_WIDGET_BUDGET_CAP, `Overlay exceeds ${OVERLAY_WIDGET_BUDGET_CAP}: ${overlayMetrics.total}`);
  assert.ok(overlayMetrics.maxChildren <= MAX_DIRECT_CHILDREN, `Overlay maxChildren exceeds ${MAX_DIRECT_CHILDREN}: ${overlayMetrics.maxChildren}`);

  const codexTabs = at(overlay, 'Stage2/PetpediaFront/CodexTabs').children
    .map(c => c.name)
    .filter(n => /^Tab\w+Hit$/u.test(n));
  assert.deepEqual(codexTabs, ['TabAllHit', 'TabPetsHit', 'TabRareHit', 'TabTokensHit', 'TabFoodsHit', 'TabPerksHit']);

  const tierDice = at(overlay, 'Stage2/PetpediaFront/CodexTabs').children
    .map(c => c.name)
    .filter(n => /^TierDie\dHit$/u.test(n));
  assert.deepEqual(tierDice, ['TierDie1Hit', 'TierDie2Hit', 'TierDie3Hit', 'TierDie4Hit', 'TierDie5Hit', 'TierDie6Hit', 'TierDie0Hit']);

  const codexGrid = at(overlay, 'Stage2/PetpediaFront/CodexGrid').children;
  const codexCards = codexGrid.filter(c => /^CardHit\d+$/u.test(c.name));
  const codexLevels = codexGrid.filter(c => /^Lv\dHit$/u.test(c.name));
  assert.equal(codexCards.length, 8, 'Petpedia must use eight paginated compact icon hit targets');
  assert.deepEqual(codexLevels.map(c => c.name), ['Lv1Hit', 'Lv2Hit', 'Lv3Hit']);
  for (const control of [...codexCards, ...codexLevels]) {
    assert.ok(control.size[0] >= 48 && control.size[1] >= 48, control.name);
  }

  const modes = /^Btn(?:Room|Arena|Duel)Hit$/u;
  for (const [label, friendDuel, expectedModes] of [
    ['solo', false, ['BtnArenaHit', 'BtnRoomHit']],
    ['with-friend', true, ['BtnArenaHit', 'BtnRoomHit', 'BtnDuelHit']],
  ]) {
    const primary = baton2Primary(friendDuel);
    const primaryMetrics = countLayoutMetrics(primary);
    const total = primaryMetrics.total + overlayMetrics.total;
    assert.ok(primaryMetrics.total <= WIDGET_BUDGET_CAP, `${label} G1 exceeds ${WIDGET_BUDGET_CAP}: ${primaryMetrics.total}`);
    assert.ok(primaryMetrics.maxChildren <= MAX_DIRECT_CHILDREN, `${label} G1 maxChildren exceeds ${MAX_DIRECT_CHILDREN}: ${primaryMetrics.maxChildren}`);
    assert.ok(total <= TOTAL_WIDGET_BUDGET_CAP, `${label} G1+G2 exceeds ${TOTAL_WIDGET_BUDGET_CAP}: ${total}`);
    const foundModes = at(primary, 'Stage/LobbyFront').children.map(c => c.name).filter(n => modes.test(n));
    assert.deepEqual(foundModes, expectedModes, `${label} lobby mode hits`);
  }
});

test('Turtle Baton 2 preserves 13-slot PortraitPool, 44L Tooltip, Z-order bases, 15 shared nodes, 5 battle keys, bottom HUD, and primitive guard', () => {
  assert.deepEqual(PORTRAIT_CAPACITIES, [44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 20, 20]);
  const overlay = turtleOverlayLayout();
  const stage2Children = at(overlay, 'Stage2').children.map(c => c.name);
  assert.equal(stage2Children[0], 'ShopDetail', 'Shop subject must paint below modal and catalog overlays');
  const shopDetail = at(overlay, 'Stage2/ShopDetail');
  assert.equal(shopDetail.children.filter(c => /^Layer\d+$/u.test(c.name)).length, 44);
  assert.equal(shopDetail.children.some(c => c.kind === 'cursorArea'), false, 'Shop subject must never intercept input');
  for (const req of ['SettlementFront', 'PetpediaFront', 'BattleMenu', 'Overlays', 'StandingsTable']) {
    assert.ok(stage2Children.includes(req), `Stage2 missing ${req}`);
  }
  const standingsColumns = ['Rank', 'Text', 'Heart', 'Life', 'Trophy', 'Wins'];
  assert.deepEqual(
    at(overlay, 'Stage2/StandingsTable').children.map(control => control.name),
    Array.from({ length: 8 }, (_, index) => standingsColumns.map(column => `Row${index + 1}${column}`)).flat(),
    'StandingsTable must hold eight rows with independent rank, seat, life and win indicators',
  );
  for (const reqOverlay of [
    'Stage2/SettlementFront/BtnFastForwardHit',
    'Stage2/BattleMenu/BtnBattleReplayHit',
    'Stage2/BattleMenu/BtnBattleLobbyHit',
    'Stage2/Overlays/ScrimHit',
    'Stage2/Overlays/ModalHeaderBg',
    'Stage2/Overlays/OverlayPlate8',
    'Stage2/Overlays/NamePreviewText',
    'Stage2/Overlays/NameCommitHit',
    'Stage2/Overlays/SettingsBody/ToggleExtraHit',
  ]) {
    assert.ok(at(overlay, reqOverlay), `Stage2 missing ${reqOverlay}`);
  }
  for (const removed of ['BtnCycleComboLabel', 'BtnCycleComboIcon', 'BtnCycleComboHit', 'NamePreviewBg']) {
    assert.equal(at(overlay, `Stage2/Overlays/${removed}`), undefined);
  }

  for (const [label, layout] of [
    ['solo authoring source', baton2Primary(false)],
    ['with-friend', baton2Primary(true)],
  ]) {
    const metrics = countLayoutMetrics(layout);
    assert.ok(metrics.total <= WIDGET_BUDGET_CAP, `${label} exceeds ${WIDGET_BUDGET_CAP} widgets: ${metrics.total}`);
    assert.ok(metrics.maxChildren <= MAX_DIRECT_CHILDREN, `${label} exceeds 48 direct children: ${metrics.maxChildren}`);

    // Primitive guard: NEVER set .imageType on basic primitives 100002..100006 in either group
    for (const [gName, gLayout] of [['G1', layout], ['G2', overlay]]) {
      walkControls(gLayout.controls, ({ control, path }) => {
        if (control.kind === 'image' && control.image >= 100002 && control.image <= 100006) {
          assert.equal(control.imageType, undefined, `${label} ${gName} ${path} illegally sets imageType on primitive ${control.image}`);
        }
      });
    }

    // Z-order: PetpediaBase & SettlementBase stay BELOW PortraitPool so 44L/20L portraits render above base cards
    const stageChildren = at(layout, 'Stage').children.map(c => c.name);
    const poolIdx = stageChildren.indexOf('PortraitPool');
    assert.ok(stageChildren.indexOf('SettlementBase') >= 0 && stageChildren.indexOf('SettlementBase') < poolIdx, `${label} SettlementBase must be below PortraitPool`);
    assert.ok(stageChildren.indexOf('PetpediaBase') >= 0 && stageChildren.indexOf('PetpediaBase') < poolIdx, `${label} PetpediaBase must be below PortraitPool`);
    for (const moved of ['SettlementFront', 'PetpediaFront', 'Overlays', 'StandingsTable']) {
      assert.equal(stageChildren.includes(moved), false, `${label} ${moved} must live in Group 2 Stage2`);
    }

    // PortraitPool 11x44L + 2x20L
    const pool = at(layout, 'Stage/PortraitPool');
    assert.equal(pool.children.length, PORTRAIT_CAPACITIES.length, `${label} slot count`);
    PORTRAIT_CAPACITIES.forEach((cap, idx) => {
      const slot = pool.children[idx];
      assert.equal(slot.name, `Slot${idx + 1}`);
      assert.equal(slot.children.filter(c => /^Layer\d+$/u.test(c.name)).length, cap, `${label} ${slot.name} layers`);
      assert.ok(slot.children.length <= MAX_DIRECT_CHILDREN, `${label} ${slot.name} children <= 48`);
    });

    // Layout starts with one hidden detail card and no cursor targets inside it.
    const tip = at(layout, 'Stage/ShopFront/Tooltip');
    assert.deepEqual(tip.position, [LAYOUT_COORDS.shopTooltip.x, LAYOUT_COORDS.shopTooltip.y], `${label} initial Tooltip pos`);
    assert.deepEqual(tip.size, [LAYOUT_COORDS.shopTooltip.w, LAYOUT_COORDS.shopTooltip.h], `${label} initial Tooltip size`);
    assert.equal(tip.visible, false);
    assert.equal(tip.children.some(c => c.kind === 'cursorArea'), false);
    const tipHalfW = LAYOUT_COORDS.shopTooltip.w / 2;
    for (const child of tip.children) {
      if (child.name === 'PreviewPortrait' || child.visible === false) continue;
      const left = child.position[0] - child.size[0] / 2;
      const right = child.position[0] + child.size[0] / 2;
      assert.ok(left >= -tipHalfW && right <= tipHalfW,
        `${label} Tooltip/${child.name} [${left}, ${right}] must stay inside Paper [${-tipHalfW}, ${tipHalfW}]`);
    }
    const legacyHeader = at(layout, 'Stage/ShopFront/Tooltip/Header');
    const legacyBody = at(layout, 'Stage/ShopFront/Tooltip/Body');
    const detailRight = shopDetail.position[0] + shopDetail.size[0] / 2;
    assert.ok(detailRight <= legacyHeader.position[0] - legacyHeader.size[0] / 2 + 4
      && detailRight <= legacyBody.position[0] - legacyBody.size[0] / 2 + 10,
      `${label} Stage2/ShopDetail (right=${detailRight}) must stay clear of legacy Header/Body`);
    const previewPortrait = at(layout, 'Stage/ShopFront/Tooltip/PreviewPortrait');
    assert.equal(previewPortrait.children.filter(c => /^Layer\d+$/u.test(c.name)).length, 44, `${label} PreviewPortrait must have 44 layers`);

    // Non-overlapping Shop Team (5) & Offer/Food/Reward (8) hitboxes
    const shopHits = [];
    walkControls(layout.controls, entry => {
      if (entry.control.kind === 'cursorArea' && /^Stage\/(TeamFront|OfferFront)\//.test(entry.path)) {
        shopHits.push(entry);
      }
    });
    assert.equal(shopHits.length, 13, `${label} expected 13 shop slot hitboxes (5 team + 5 pet + 2 food + 1 reward)`);
    assertNonOverlapping(`${label} Shop slot hitboxes`, shopHits);

    // 5 Battle keys (80x78 at X=-232,-116,0,+116,+232, Y=+303) & bottom Battle HUD with independent enemy columns
    const bf = at(layout, 'Stage/BattleFront');
    const keys = [['Prev', 100104], ['Pause', 101019], ['Next', 100174], ['Speed', 101017], ['Skip', 101045]];
    keys.forEach(([key, image], idx) => {
      const prefix = `Stage/BattleFront/Btn${key}`;
      const hit = at(layout, `${prefix}Hit`);
      const caption = at(layout, `${prefix}Label`);
      const icon = at(layout, `${prefix}Icon`);
      const [x, y] = [LAYOUT_COORDS.battleKeysX[idx], LAYOUT_COORDS.battleKeysY];
      assert.deepEqual(hit.position, [x, y], `${label} Btn${key}Hit pos`);
      assert.deepEqual(hit.size, [80, 78], `${label} Btn${key}Hit size`);
      assert.deepEqual(caption.position, [x, y + 18]);
      assert.equal(caption.text.fontSize, 13);
      assert.deepEqual(icon.position, [x, y - 12]);
      assert.deepEqual(icon.size, [24, 24]);
      assert.equal(icon.image, image);
    });
    for (const hudName of ['PlayerTag', 'EnemyTag', 'EnemyHeartVal', 'EnemyWinVal', 'EnemyRoundVal']) {
      const node = bf.children.find(c => c.name === hudName);
      assert.ok(node, `${label} BattleFront missing ${hudName}`);
      assert.equal(node.position[1], LAYOUT_COORDS.battleHudY, `${label} BattleFront/${hudName} y must equal battleHudY`);
    }

    // All 15 cross-page shared nodes preserved in BattleFront
    for (const shared of [
      'SkillGlow1', 'SkillGlow2', 'ImpactOuter', 'ImpactInner', 'ProjTrail',
      'ProjCore', 'Dust1', 'Dust2', 'EnemyHeartIcon', 'EnemyWinIcon',
      'EnemyRoundIcon', 'BtnPrevIcon', 'BtnPauseIcon', 'BtnNextIcon', 'BtnSkipIcon',
    ]) {
      assert.ok(bf.children.some(c => c.name === shared), `${label} BattleFront missing shared node ${shared}`);
    }

    // Removed legacy SceneBg nodes must stay absent; organic MeadowBackdrop roads present
    const sceneNames = new Set(at(layout, 'Stage/SceneBg').children.map(c => c.name));
    for (const removed of ['BattleRightBg', 'WoodShelfBg', 'ShopGrassFringeL', 'ShopGrassFringeR', 'HillFarL']) {
      assert.equal(sceneNames.has(removed), false, `${label} removed node SceneBg/${removed} must stay absent`);
    }
    for (const required of ['SkyGrad', 'Clouds', 'MountainRidge', 'ForestBack', 'MeadowBase', 'RoadUpper', 'RoadLower', 'SignBattleBoard']) {
      assert.ok(sceneNames.has(required), `${label} SceneBg missing organic ${required}`);
    }

    for (const prefix of ['Stage/LobbyFront/BtnArena']) {
      for (const [suffix, colour] of [['Rim', '#FFFFFF'], ['Lip', '#D45806'], ['Bg', '#FF7C18'], ['Shine', '#FFAA4C']]) {
        const plate = at(layout, `${prefix}${suffix}`);
        assert.equal(plate.colour, colour, `${label} ${prefix}${suffix} color`);
        assert.equal(plate.image, suffix === 'Shine' ? 100001 : 106007, `${label} ${prefix}${suffix} material`);
      }
    }
    for (const prefix of [
      'Stage/TopHud/BtnCodex', 'Stage/TopHud/BtnStandings', 'Stage/TopHud/BtnSettings', 'Stage/TopHud/BtnLobby',
      'Stage/ShopFront/BtnReroll', 'Stage/ShopFront/BtnCtxAction', 'Stage/ShopFront/BtnBattle',
    ]) {
      for (const [suffix, colour, image] of [['Rim', '#FFFFFF', 106005], ['Lip', '#080000', 106003], ['Bg', '#FF6900', 106001]]) {
        const plate = at(layout, `${prefix}${suffix}`);
        assert.equal(plate.colour, colour, `${label} ${prefix}${suffix} color`);
        assert.equal(plate.image, image, `${label} ${prefix}${suffix} material`);
      }
      assert.equal(at(layout, `${prefix}Shine`), undefined, `${label} ${prefix}Shine must stay reclaimed`);
    }
    for (const [suffix, colour, image] of [['Rim', '#FFFFFF', 106005], ['Lip', '#080000', 106003], ['Bg', '#FF6900', 106001]]) {
      const plate = at(overlay, `Stage2/SettlementFront/BtnNextRound${suffix}`);
      assert.equal(plate.colour, colour, `${label} Stage2/SettlementFront/BtnNextRound${suffix} color`);
      assert.equal(plate.image, image, `${label} Stage2/SettlementFront/BtnNextRound${suffix} material`);
    }
    assert.equal(at(overlay, 'Stage2/SettlementFront/BtnNextRoundShine'), undefined, `${label} BtnNextRoundShine must stay reclaimed`);
  }
});

test('Unified Geometry SSOT: LAYOUT_COORDS in turtle_layout.mjs matches common.COORDS in turtle_ui_common.lua', () => {
  const repoRoot = fileURLToPath(new URL('../../', import.meta.url));
  const luaBin = process.env.LUA54 || 'lua5.4';
  const script = `
    package.path = "./src/?.lua;./platform/?.lua;" .. package.path
    local c = require("turtle_ui_common").COORDS
    local dock = c.shop_toast
    local function arr(t)
      local out = {}
      for i = 1, #t do out[i] = tostring(t[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    print(string.format(
      '{"shopTeamX":%s,"shopTeamY":%d,"shopOfferX":%s,"shopFoodX":%s,"shopRewardX":%d,"shopShelfY":%d,' ..
      '"battlePlayerX":%s,"battleEnemyX":%s,"battleY":%d,"battleKeysX":%s,"battleKeysY":%d,' ..
      '"shopTooltip":[%d,%d,%d,%d,%d,%d],"shopTooltipSolo":[%d,%d,%d,%d,%d,%d],"shopDropZone":[%d,%d,%d,%d],"codexGridX":%s,"codexGridY":%s,"codexTierRowsY":%s,"codexPageSize":%d,' ..
      '"shopStats":{"x":%d,"y":%d,"faceSize":%s,"valueSize":%s},' ..
      '"shopToast":{"y":%d,"innerHeight":%d,"rimInset":%d,"textInset":%d,"maxLift":%d,"singleWidth":%d,"splitWidth":%d,' ..
      '"splitTextX":%d,"splitTextWidth":%d,"skipX":%d,"skipFace":%s,"skipHit":%s,"shelfBottom":%d},' ..
      '"namePicker":{"wordsX":%s,"wordsY":%s,"wordSize":%s,"title":%s,"preview":%s,"commit":%s,"shadow":%s}}',
      arr(c.shop_team_x), c.shop_team_y, arr(c.shop_offer_x), arr(c.shop_food_x), c.shop_reward_x, c.shop_shelf_y,
      arr(c.battle_player_x), arr(c.battle_enemy_x), c.battle_y, arr(c.battle_keys_x), c.battle_keys_y,
      c.shop_tooltip.x, c.shop_tooltip.y, c.shop_tooltip.w, c.shop_tooltip.h, c.shop_tooltip.subject_x, c.shop_tooltip.subject_from_top,
      c.shop_tooltip_solo.x, c.shop_tooltip_solo.y, c.shop_tooltip_solo.w, c.shop_tooltip_solo.h, c.shop_tooltip_solo.subject_x, c.shop_tooltip_solo.subject_from_top,
      c.shop_ctx_single.x, c.shop_ctx_single.y, c.shop_ctx_single.w, c.shop_ctx_single.h,
      arr(c.codex_grid_x), arr(c.codex_grid_y), arr(c.codex_tier_rows_y), require("turtle_petpedia").PAGE_SIZE,
      c.shop_stats.x, c.shop_stats.y, arr(c.shop_stats.face_size), arr(c.shop_stats.value_size),
      dock.y, dock.inner_height, dock.rim_inset, dock.text_inset, dock.max_lift, dock.single_width, dock.split_width,
      dock.split_text_x, dock.split_text_width, dock.skip_x, arr(dock.skip_face), arr(dock.skip_hit), dock.shelf_bottom,
      arr(c.name_picker.words_x), arr(c.name_picker.words_y), arr(c.name_picker.word_size),
      arr(c.name_picker.title), arr(c.name_picker.preview),
      arr(c.name_picker.commit), arr(c.name_picker.shadow)
    ))
  `;
  const luaCoords = JSON.parse(execFileSync(luaBin, ['-E', '-e', script], { cwd: repoRoot, encoding: 'utf8' }).trim());
  assert.deepEqual(luaCoords, {
    shopTeamX: LAYOUT_COORDS.shopTeamX,
    shopTeamY: LAYOUT_COORDS.shopTeamY,
    shopOfferX: LAYOUT_COORDS.shopOfferX,
    shopFoodX: LAYOUT_COORDS.shopFoodX,
    shopRewardX: LAYOUT_COORDS.shopRewardX,
    shopShelfY: LAYOUT_COORDS.shopShelfY,
    battlePlayerX: LAYOUT_COORDS.battlePlayerX,
    battleEnemyX: LAYOUT_COORDS.battleEnemyX,
    battleY: LAYOUT_COORDS.battleY,
    battleKeysX: LAYOUT_COORDS.battleKeysX,
    battleKeysY: LAYOUT_COORDS.battleKeysY,
    shopTooltip: [LAYOUT_COORDS.shopTooltip.x, LAYOUT_COORDS.shopTooltip.y, LAYOUT_COORDS.shopTooltip.w, LAYOUT_COORDS.shopTooltip.h,
      LAYOUT_COORDS.shopTooltip.subjectX, LAYOUT_COORDS.shopTooltip.subjectFromTop],
    shopTooltipSolo: [LAYOUT_COORDS.shopTooltipSolo.x, LAYOUT_COORDS.shopTooltipSolo.y, LAYOUT_COORDS.shopTooltipSolo.w, LAYOUT_COORDS.shopTooltipSolo.h,
      LAYOUT_COORDS.shopTooltipSolo.subjectX, LAYOUT_COORDS.shopTooltipSolo.subjectFromTop],
    shopDropZone: [LAYOUT_COORDS.shopCtxSingle.x, LAYOUT_COORDS.shopCtxSingle.y, LAYOUT_COORDS.shopCtxSingle.w, LAYOUT_COORDS.shopCtxSingle.h],
    codexGridX: LAYOUT_COORDS.codexGridX,
    codexGridY: LAYOUT_COORDS.codexGridY,
    codexTierRowsY: LAYOUT_COORDS.codexTierRowsY,
    codexPageSize: LAYOUT_COORDS.codexPageSize,
    shopStats: LAYOUT_COORDS.shopStats,
    shopToast: LAYOUT_COORDS.shopToast,
    namePicker: LAYOUT_COORDS.namePicker,
  });
});

test('the Shop dock keeps its rounded plates, label and skip hit together above the Tooltip layer', () => {
  const { layout, projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const shop = 'Stage/ShopFront/';
  const names = ['ToastRim', 'ToastBg', 'ToastBar', 'BtnCoachSkipBg', 'BtnCoachSkipLabel', 'BtnCoachSkipHit'];
  const paths = names.map(name => shop + name);
  const shopView = projection.views.shop;
  const index = shopView.banks.findIndex(bank => bank.includes(paths[0]));
  const bank = shopView.banks[index];
  assert.equal(index + 1, 6);
  assert.ok(index >= shopView.tooltipAfter);
  assert.deepEqual(bank.slice(bank.indexOf(paths[0]), bank.indexOf(paths[0]) + paths.length), paths);
  const [rim, face, bar, skipFace, skipLabel, skipHit] = paths.map(path => projection.nodes[path]);
  assert.deepEqual([rim.image, face.image, skipFace.image], [106005, 106003, 106001]);
  assert.equal(rim.colour, projection.nodes['Stage/TopHud/GoldRim'].colour);
  assert.deepEqual(rim.size, [566, 46]);
  assert.deepEqual(face.size, [560, 40]);
  assert.deepEqual(skipFace.size, [96, 32]);
  assert.equal(bar.text.align, 'centre');
  assert.deepEqual(skipHit.size, [104, 44]);
  assert.deepEqual(skipFace.position, skipHit.position);
  assert.deepEqual(skipLabel.position, skipHit.position);
  const dock = LAYOUT_COORDS.shopToast;
  const [foodWidth] = LAYOUT_COORDS.shopOfferHitSize;
  assert.ok(dock.skipX + dock.skipHit[0] / 2 + 7 < LAYOUT_COORDS.shopFoodX[1] - foodWidth / 2,
    'the full error shake must leave Food2 input untouched');
  assert.ok(paths.every(path => {
    const node = projection.nodes[path];
    return node.position[1] === -225 && node.visible === false && node.active === false;
  }));
  for (const suffix of ['West', 'East', 'North']) {
    assert.ok(bank.includes('Stage/BattleFront/AimTick' + suffix));
  }
  const extraSlot = 'Stage/PageChrome/PageBank6/Image19';
  const spare = at(layout, extraSlot);
  assert.equal(spare.active, false);
  assert.equal(spare.visible, false);
  for (const view of ['lobby', 'battle', 'settlement', 'petpedia']) {
    for (const role of projection.views[view].banks.flat()) {
      assert.notEqual(turtleSoloControlPath(projection, view, role), extraSlot, view);
      assert.ok(!paths.includes(role));
    }
  }
});

test('The shop tier uses an existing single-root text slot and stays off other pages', () => {
  const { layout, projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const { total, maxChildren } = countLayoutMetrics(layout);
  assert.ok(total <= SOLO_WIDGET_BUDGET_CAP && maxChildren <= MAX_DIRECT_CHILDREN);
  const path = 'Stage/TopHud/TierVal';
  const target = turtleSoloControlPath(projection, 'shop', path);
  assert.equal(at(layout, target).kind, 'text');
  const hud = name => projection.nodes['Stage/TopHud/' + name];
  const plate = hud('RoundBg');
  for (const name of ['RoundIcon', 'RoundVal', 'TierVal']) {
    const role = hud(name);
    const margin = (plate.size[0] - role.size[0]) / 2 - Math.abs(plate.position[0] - role.position[0]);
    assert.ok(margin >= 4, name + ' must fit inside the shared progress badge');
  }
  for (const [name, face] of [['GoldVal', 'GoldBg'], ['WinsVal', 'WinsBg'], ['RoundVal', 'RoundBg'], ['TierVal', 'RoundBg']]) {
    const label = hud(name).text;
    assert.equal(label.background, undefined, name + ' must leave the badge face visible');
    assert.ok((luminance(hud(face).colour) + 0.05) / (luminance(label.colour) + 0.05) >= 4.5,
      name + ' must remain legible without a text outline');
  }
  for (const view of ['lobby', 'battle', 'settlement', 'petpedia']) {
    assert.equal(turtleSoloControlPath(projection, view, path), null, view);
  }
});

test('Eight-seat shop standings use a single icon in the right HUD row', () => {
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const hud = 'Stage/TopHud/';
  const icon = projection.nodes[hud + 'BtnStandingsIcon'];
  const target = projection.nodes[hud + 'BtnStandingsHit'];
  assert.equal(icon.image, 100146);
  assert.deepEqual(icon.position, target.position);
  for (const [index, name] of ['Codex', 'Standings', 'Settings', 'Lobby'].entries()) {
    const button = projection.nodes[hud + 'Btn' + name + 'Hit'];
    assert.deepEqual(button.position, [424 + 58 * index, -1]);
    assert.deepEqual(button.size, [50, 50]);
  }
  assert.ok(turtleSoloControlPath(projection, 'shop', hud + 'BtnStandingsIcon'));
  assert.equal(turtleSoloControlPath(projection, 'shop', hud + 'BtnStandingsLabel'), null);
  assert.ok(turtleSoloControlPath(projection, 'battle', 'Stage/BattleFront/EnemySide'));
});

test('Shop dice, price exceptions and both battle trophies have independent native roles', () => {
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const product = kind => Array.from({ length: kind === 'Food' ? 2 : 5 }, (_, n) => 'Stage/OfferFront/' + kind + (n + 1));
  for (const root of [...product('Offer'), ...product('Food')]) {
    const die = root + '/TierDie';
    assert.ok(turtleSoloControlPath(projection, 'shop', die));
    assert.equal(turtleSoloControlPath(projection, 'battle', die), null);
    if (root.includes('/OfferFront/Offer')) {
      assert.equal(turtleSoloControlPath(projection, 'shop', root + '/TopLeft'), null);
      assert.ok(turtleSoloControlPath(projection, 'battle', root + '/TopLeft'));
    }
    assert.deepEqual(projection.nodes[die].size, [144, 144]);
    assert.deepEqual(projection.nodes[die].scale, [0.25, 0.25]);
    assert.equal(projection.nodes[die].text.background, '#FFFFFF');
    assert.ok(turtleSoloControlPath(projection, 'shop', root + '/TopRight'));
    assert.equal(projection.nodes[root + '/CoinIcon'], undefined);
  }
  for (const [root, views] of [['Stage/TopHud/WinsIcon', ['shop', 'battle']], ['Stage/BattleFront/EnemyWinIcon', ['battle']]]) {
    for (const view of views) {
      const pieces = ['', 'Handles', 'Foot'].map(part => turtleSoloControlPath(projection, view, root + part));
      assert.ok(pieces.every(Boolean));
      assert.equal(new Set(pieces).size, 3);
      assert.equal(projection.nodes[root].bottomFill, 0.5);
    }
  }
  assert.equal(projection.nodes['Stage/ShopFront/ShelfSign'].text.content, '<b>3金币</b>');
});

test('The formal catalogue shares the widget budget across seven sections, ten pet hits and five lightweight food hits', () => {
  const { layout, projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const { total, maxChildren } = countLayoutMetrics(layout);
  assert.ok(total <= 996, 'the shipped single root must stay within 996 widgets');
  assert.ok(maxChildren <= 48, 'each native container must stay within 48 direct children');
  const soloShopDetail = at(layout, 'OverlayChrome/ShopDetail');
  assert.equal(soloShopDetail.children.length, 44, 'Solo ShopDetail must reclaim redundant Atk/Hp stat controls');
  const soloTip = at(layout, 'Stage/PageChrome/Tooltip');
  assert.equal(soloTip.children.length, 17, 'Solo Tooltip must include TipRim and TipDivider');
  assert.equal(at(layout, 'Stage/PageChrome/Tooltip/TipRim').image, 106005);
  assert.equal(at(layout, 'Stage/PageChrome/Tooltip/TipDivider').image, 100001);
  // Stage A2 Wave 2: rich layered 1080p SceneBg within 996/996 budget
  for (const cloud of ['CloudL', 'CloudM', 'CloudR']) {
    assert.equal(at(layout, `Stage/SceneBg/Clouds/${cloud}`).image, 105101, `${cloud} must use clean 105101 sprite`);
  }
  const forestSprites = new Set(at(layout, 'Stage/SceneBg/ForestBack').children.map(c => c.image));
  for (const id of [105137, 105136, 105098, 105135]) {
    assert.ok(forestSprites.has(id), `ForestBack must include verified sprite ${id}`);
  }
  for (const node of ['MeadowShadowLip', 'MeadowStripe3', 'BottomBushL', 'BottomBushM', 'BottomBushR']) {
    assert.ok(at(layout, `Stage/SceneBg/${node}`), `SceneBg missing Stage A2 layer ${node}`);
  }
  const tabs = 'Stage2/PetpediaFront/CodexTabs/';
  const grid = 'Stage2/PetpediaFront/CodexGrid/';
  const hitPaths = new Set();
  function hit(path, parked = false) {
    const role = projection.nodes[path];
    assert.equal(role.kind, 'cursorArea', path);
    if (parked) assert.equal(role.active, false, path + ' must start inactive');
    const physical = turtleSoloControlPath(projection, 'petpedia', path);
    assert.ok(physical, path);
    assert.ok(!hitPaths.has(physical), path + ' needs a distinct physical hit');
    hitPaths.add(physical);
    return role;
  }
  const chrome = 'Stage/PageChrome';
  const paintOrder = at(layout, chrome).children.flatMap(bank => bank.children.map(node => `${chrome}/${bank.name}/${node.name}`));
  const shopDie = projection.nodes['Stage/OfferFront/Offer1/TierDie'];
  function checkDie(path, scale) {
    const die = projection.nodes[path];
    assert.deepEqual(die.size, shopDie.size);
    assert.deepEqual(die.text, shopDie.text);
    assert.deepEqual(die.scale, [scale, scale]);
    assert.ok(turtleSoloControlPath(projection, 'petpedia', path));
    return die;
  }
  const sectionPlates = new Set();
  for (let section = 1; section <= 7; section++) {
    const path = tabs + `Section${section}`;
    const target = hit(path + 'Hit');
    const rim = projection.nodes[path + 'Rim'];
    const face = projection.nodes[path + 'Bg'];
    assert.equal(rim.image, 106005, 'section outlines reuse the native rounded plate');
    assert.equal(face.image, 106005, 'section buttons reuse the native rounded plate');
    assert.deepEqual(rim.position, target.position);
    assert.deepEqual(rim.size, target.size);
    assert.deepEqual(face.position, rim.position);
    assert.deepEqual(face.size, rim.size.map(value => value - 4));
    const label = projection.nodes[path + 'Label'];
    assert.equal(label.text.background, undefined);
    assert.equal(label.text.content, section < 7 ? `<b>第${2 * section - 1}轮起解锁</b>` : '<b>召唤与特殊</b>');
    assert.ok(label.size[1] <= face.size[1]);
    if (section < 7) {
      const die = checkDie(path + 'Dice', 0.16);
      assert.equal(die.position[0], label.position[0]);
      assert.ok(die.position[1] > label.position[1]);
    } else {
      assert.equal(projection.nodes[path + 'Dice'], undefined);
    }
    const [physicalRim, physicalFace, physicalLabel] = ['Rim', 'Bg', 'Label'].map(suffix =>
      turtleSoloControlPath(projection, 'petpedia', path + suffix));
    for (const plate of [physicalRim, physicalFace]) {
      assert.match(plate, /^Stage\/PageChrome\/PageBank[23]\/Image\d+$/);
      assert.ok(!sectionPlates.has(plate), path + ' needs a distinct shared image');
      sectionPlates.add(plate);
    }
    assert.match(physicalLabel, /^Stage\/PageChrome\/PageBank3\/Text\d+$/);
    assert.ok(paintOrder.indexOf(physicalRim) < paintOrder.indexOf(physicalFace));
    assert.ok(paintOrder.indexOf(physicalFace) < paintOrder.indexOf(physicalLabel));
  }
  checkDie(grid + 'TierHeadingDice', 0.16);
  checkDie(grid + 'DetailTierVal', 0.2);
  assert.equal(projection.nodes[grid + 'DetailStatsBg'].image, 106005);
  assert.equal(projection.nodes[grid + 'DetailStats'].text.background, undefined);
  for (let i = 1; i <= 10; i++) {
    hit(grid + `CardHit${i}`, true);
    assert.ok(turtleSoloControlPath(projection, 'petpedia', grid + `CardLabel${i}`));
  }
  for (let i = 1; i <= 5; i++) {
    hit(grid + `FoodHit${i}`, true);
    assert.ok(turtleSoloControlPath(projection, 'petpedia', grid + `FoodLabel${i}`));
    const icon = projection.nodes[grid + `FoodIcon${i}`];
    assert.equal(icon?.kind, 'image');
    assert.equal(icon.children, undefined, 'food slots are lightweight image widgets');
  }
  for (const field of ['CountBadge', 'TabAllHit', 'TierDie0Hit']) {
    assert.equal(projection.nodes[tabs + field], undefined);
  }
  for (const field of ['Lv1Hit', 'Lv2Hit', 'Lv3Hit', 'PageInfo', 'BtnPrevPageHit', 'BtnNextPageHit']) {
    assert.equal(projection.nodes[grid + field], undefined);
  }
  for (const field of ['PetPanel', 'FoodsPanel']) {
    assert.ok(turtleSoloControlPath(projection, 'petpedia', 'Stage/PetpediaBase/' + field));
  }
  const selectionPath = 'Stage/PetpediaBase/SelectedTileBg';
  assert.equal(projection.nodes[selectionPath].image, 106005);
  assert.match(turtleSoloControlPath(projection, 'petpedia', selectionPath), /^Stage\/PageUnderlays\/Image\d+$/);
});

test('The formal curtain covers outgoing modal art and reuses its input shield', () => {
  const { layout, projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const above = at(layout, 'OverlayChrome').children.slice(-2);
  assert.deepEqual(above.map(({ name }) => name), ['CurtainTop', 'CurtainBottom']);
  assert.ok(above.every(node => node.kind === 'image' && node.visible === false));
  for (const { name } of above) {
    assert.equal(turtleSoloControlPath(projection, 'settlement', `Stage2/Overlays/${name}`), `OverlayChrome/${name}`);
  }
  assert.equal(at(layout, 'OverlayChrome/Overlays/ScrimHit').kind, 'cursorArea');
});

test('Shop context labels use readable ink without a heavy outline', () => {
  const source = baton2Primary(false);
  const floor = at(source, 'Stage/SceneBg/MeadowBase');
  for (const key of ['BtnCtxPrimary', 'BtnCtxAction']) {
    const prefix = `Stage/ShopFront/${key}`;
    const fill = at(source, `${prefix}Bg`).colour;
    const label = at(source, `${prefix}Label`).text;
    assert.equal(label.outline, false, key);
    const minContrast = key === 'BtnCtxPrimary' ? 6 : 4.5;
    assert.ok((luminance(fill) + 0.05) / (luminance(label.colour) + 0.05) >= minContrast, key);
    if (key === 'BtnCtxPrimary') {
      assert.ok((luminance(fill) + 0.05) / (luminance(floor.colour) + 0.05) >= 3, key);
    }
  }
});

test('Shop food paging keeps the entire reward slot clickable', () => {
  const layout = buildTurtleLayout(turtleInterface, turtleScript, { friendDuel: false, soloPresentation: true });
  const reward = at(layout, 'Stage/OfferFront/Reward1');
  const target = at(layout, 'Stage/OfferFront/Reward1/Hit');
  const pager = at(layout, 'Stage/ShopFront/BtnFoodNextHit');
  const rewardTop = reward.position[1] + target.position[1] + target.size[1] / 2;
  const pagerBottom = pager.position[1] - pager.size[1] / 2;
  assert.ok(pagerBottom > rewardTop, 'food pager must leave clear space above the reward target');
});

test('The solo result action uses the same dark ink on orange as the shop', () => {
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const result = projection.nodes['Stage2/SettlementFront/BtnNextRoundLabel'].text;
  const shop = projection.nodes['Stage/ShopFront/BtnBattleLabel'].text;
  const background = projection.nodes['Stage2/SettlementFront/BtnNextRoundBg'].colour;
  assert.equal(result.colour, shop.colour);
  assert.ok((luminance(background) + 0.05) / (luminance(result.colour) + 0.05) >= 4.5);
});

test('single-player button families cover every authored action and preserve the flat master', () => {
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  assert.equal(projection.nodes['Stage/ShopFront/BtnCtxPrimaryHit'], undefined,
    'solo buys through the chosen team slot');
  const panels = [
    ['Stage/LobbyFront', ['Arena', 'Room', 'Continue', 'Abandon', 'Codex', 'Settings', 'Guide', 'Exit']],
    ['Stage/TopHud', ['Codex', 'Standings', 'Settings', 'Lobby']],
    ['Stage/ShopFront', ['Reroll', 'Battle', 'CtxAction'], ['FoodNext', 'CoachSkip']],
    ['Stage/BattleFront', [], ['Prev', 'Pause', 'Next', 'Speed', 'Skip']],
    ['Stage2/SettlementFront', ['Replay', 'NextRound', 'FastForward', 'ToLobby']],
    ['Stage2/PetpediaFront/CodexTabs', ['Close']],
    ['Stage2/PetpediaFront/CodexGrid', []],
    ['Stage2/BattleMenu', ['BattleReplay', 'BattleLobby']],
  ];
  const layouts = [
    buildTurtleLayout(turtleInterface, turtleScript, { friendDuel: false, soloPresentation: true }),
    buildTurtleOverlayLayout(undefined, { inlineResults: true, soloPresentation: true }),
  ];
  for (const [path, layered, compact = []] of panels) {
    const panel = at(layouts[path.startsWith('Stage2/') ? 1 : 0], path);
    const names = panel.children.map(node => /^Btn(.+)Hit$/.exec(node.name)?.[1]).filter(Boolean);
    assert.deepEqual(names.sort(), [...layered, ...compact].sort(), path);
    for (const name of compact) {
      const prefix = path + '/Btn' + name;
      assert.equal(projection.nodes[prefix + 'Bg'].image, 106001, prefix + ' uses the compact master face');
      assert.equal(projection.nodes[prefix + 'Label'].text.background, undefined, prefix);
    }
    for (const name of layered) {
      const prefix = path + '/Btn' + name;
      const hit = at(layouts[path.startsWith('Stage2/') ? 1 : 0], prefix + 'Hit');
      const parts = ['Rim', 'Lip', 'Bg'].map(suffix => projection.nodes[prefix + suffix]);
      assert.ok(parts.every(Boolean), prefix + " requires Rim, Lip and Bg");
      assert.deepEqual(parts.map(part => part.image), [106005, 106003, 106001], prefix);
      assert.deepEqual(parts.slice(0, 2).map(part => part.colour), ['#FFFFFF', '#080000'], prefix);
      for (const [i, part] of parts.entries()) {
        assert.deepEqual(part.position, hit.position, prefix);
        if (i) assert.ok(part.size.every((value, axis) => value < parts[i - 1].size[axis]), prefix);
      }
      assert.ok(!projection.nodes[prefix + 'Shine'], prefix);
    }
  }
});

test('solo command captions contrast with their actual face, including labels with an intrinsic background', () => {
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  for (const [role, node] of Object.entries(projection.nodes)) {
    if (!/\/Btn\w+Label$/.test(role)) continue;
    const face = projection.nodes[role.replace(/Label$/, 'Bg')]?.colour ?? node.text.background;
    if (!face) continue; // Transparent text on a runtime-owned overlay plate is checked in the native flow.
    const bg = luminance(face), ink = luminance(node.text.colour);
    const ratio = (Math.max(bg, ink) + 0.05) / (Math.min(bg, ink) + 0.05);
    assert.ok(ratio >= 4.5, `${role} ${node.text.colour} on ${face}: ${ratio.toFixed(2)}:1`);
  }
});
