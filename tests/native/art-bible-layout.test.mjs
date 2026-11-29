import assert from 'node:assert/strict';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { gameLayout } from '../../platform/game-native.mjs';
import { formalBuildLabel, readProductRelease } from '../../scripts/product-release.mjs';

const duelRules = { PET_SLOTS: 3, FOOD_SLOTS: 2, TEAM_SIZE: 5 };
const { scope } = readProductRelease(fileURLToPath(new URL('../../', import.meta.url)));
const buildLabel = formalBuildLabel({ gameVersion: scope.gameVersion, sourceRevision: 'a'.repeat(40) });

const layouts = [
  ['formal', gameLayout(duelRules, false, buildLabel, false)],
  ['internal', gameLayout(duelRules, true, false, false)],
  ['internal-guide', gameLayout(duelRules, true, false, true)],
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

test('all text controls satisfy TASK-41 safe height, fontSize >= 16, parent bounds, and <= 1000 control limit', () => {
  for (const [name, layout] of layouts) {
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
    assert.ok(count <= 1000, `${name}: control count ${count} exceeds 1000`);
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

test('formal lobby and shop use a warm gold disk for the sun halo', () => {
  for (const path of ['Lobby/SunGlow', 'Room/Match/Shop/SunGlow']) {
    const halo = at(layouts[0][1], path);
    assert.equal(halo.image, 106025, path);
    assert.equal(halo.colour.toLowerCase(), '#ffe89e', path);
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
