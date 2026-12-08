import assert from 'node:assert/strict';
import { turtleInterface, turtleScript, turtleSeed } from './turtle-native.mjs';
import { countLayoutMetrics, MAX_DIRECT_CHILDREN, SOLO_WIDGET_BUDGET_CAP, turtleSoloControlPath } from './turtle_layout.mjs';

const removedOverlayName = /^(?:Stage2|AutoPetsOverlayRoot|AutoPetsTurtleV3Overlay)$/u;
const criticalSoloHits = {
  lobby: ['Stage/LobbyFront/BtnArenaHit', 'Stage/LobbyFront/BtnRoomHit'],
  shop: [
    'Stage/TopHud/BtnCodexHit', 'Stage/TopHud/BtnSettingsHit', 'Stage/ShopFront/BtnRerollHit', 'Stage/ShopFront/BtnBattleHit',
    'Stage2/Overlays/BtnCloseHit', 'Stage2/Overlays/BtnConfirmHit', 'Stage2/Overlays/NameCommitHit',
    'Stage2/Overlays/SettingsBody/ToggleFlashHit',
  ],
  battle: ['Stage/BattleFront/BtnPauseHit', 'Stage2/BattleMenu/BtnBattleReplayHit'],
  settlement: ['Stage2/SettlementFront/BtnFastForwardHit'],
  petpedia: [
    'Stage2/PetpediaFront/CodexTabs/BtnCloseHit',
    ...Array.from({ length: 7 }, (_, i) => `Stage2/PetpediaFront/CodexTabs/Section${i + 1}Hit`),
    ...Array.from({ length: 10 }, (_, i) => `Stage2/PetpediaFront/CodexGrid/CardHit${i + 1}`),
    ...Array.from({ length: 5 }, (_, i) => `Stage2/PetpediaFront/CodexGrid/FoodHit${i + 1}`),
  ],
};

function unpackNativeIds(bytes) {
  const ids = [];
  let value = 0;
  let scale = 1;
  for (const byte of bytes) {
    value += (byte & 127) * scale;
    assert.ok(value <= 0xffffffff && scale <= 2 ** 28, 'Invalid packed native UI ID');
    if (byte & 128) {
      scale *= 128;
    } else {
      ids.push(value);
      value = 0;
      scale = 1;
    }
  }
  assert.equal(scale, 1, 'Truncated packed native UI IDs');
  return ids;
}

export function verifySoloUiWire(gil, { container, fields, one }, topology) {
  const section = one(container(gil), 9);
  const rootIds = unpackNativeIds(one(section, 501));
  assert.equal(rootIds.filter(id => id === topology.rootId).length, 1, 'The native client root must appear once in the section index');
  const records = new Map();
  for (const { data } of fields(section).filter(field => field.id === 502 && field.wire === 2)) {
    const id = Number(one(data, 501, 0));
    assert.ok(!records.has(id), 'Duplicate native UI record ID');
    records.set(id, data);
    for (const { data: block } of fields(data).filter(field => field.id === 505 && field.wire === 2)) {
      const type = fields(block).find(field => field.id === 502 && field.wire === 0)?.value;
      if (type === 15n) {
        assert.doesNotMatch(one(one(block, 12), 501).toString('utf8'), removedOverlayName,
          'Legacy Stage2 control record in formal solo GIL');
      }
    }
  }
  const holder = records.get(topology.containerId);
  const layoutId = Number(one(holder, 504, 0));
  const children = fields(records.get(layoutId)).filter(field => field.id === 503 && field.wire === 2)
    .flatMap(({ data }) => unpackNativeIds(data));
  assert.equal(children.filter(id => id === topology.containerId).length, 1,
    'The native layout must reference the sole client UI holder exactly once');
}

export function assertSoloNativeScripts(scripts) {
  for (const { name, source } of scripts) {
    assert.doesNotMatch(source, /(?:GetClientUIRoots|AutoPetsOverlayRoot|AP_Stage2|AUTO_PETS_STAGE2|turtle_stage2_)/u,
      `Legacy overlay discovery or diagnostic code leaked in solo build ${name}`);
  }
}

export function verifySoloUiControls(readback, projection) {
  for (const [view, paths] of Object.entries(criticalSoloHits)) {
    const ids = paths.map(logicalPath => {
      const nativePath = turtleSoloControlPath(projection, view, logicalPath);
      const control = nativePath?.split('/').reduce((parent, name) =>
        parent?.children?.find(child => child.name === name), { children: readback.interface.controls });
      const id = readback.ids[nativePath];
      assert.equal(control?.kind, 'cursorArea', `Missing native ${view} input for ${logicalPath}`);
      assert.ok(Number.isSafeInteger(id) && id > 0, `Missing native ${view} ID for ${logicalPath}`);
      return id;
    });
    assert.equal(new Set(ids).size, ids.length, `The ${view} page aliases distinct inputs to one control`);
  }
  return criticalSoloHits.lobby;
}

// Keep the downloaded GIL check independent of the build manifest and authored layout object.
export function verifySoloUiTopology(inventory, readback) {
  const { layouts, clientInterfaces } = inventory;
  assert.equal(clientInterfaces.length, 1, 'Formal solo GIL must contain exactly one client UI group');
  const [{ name, containerId, root }] = clientInterfaces;
  assert.equal(name, turtleInterface);
  assert.ok(Number.isSafeInteger(containerId) && containerId > 0);
  assert.ok(Number.isSafeInteger(root?.controlId) && root.controlId > 0 && root.controlId !== containerId);
  const containers = layouts.flatMap(layout => layout.controls.filter(control => control.kind === 'clientContainer'));
  assert.deepEqual(containers, [{ id: containerId, name, kind: 'clientContainer' }],
    'The sole client UI holder must belong to a native layout');
  assert.equal(readback.containerId, containerId);
  assert.equal(readback.rootId, root.controlId);
  assert.equal(readback.interface.name, name);
  assert.notEqual(readback.interface.hidden, true, 'Formal solo client UI holder starts hidden');
  assert.deepEqual(readback.interface.scripts, [{ name: turtleScript, values: { seed: turtleSeed } }]);
  assert.deepEqual(root.scripts, [turtleScript]);

  const top = readback.interface.controls.map(({ name }) => name).sort();
  assert.deepEqual(top, ['OuterSky', 'OverlayChrome', 'Stage'], 'Solo Stage and OverlayChrome must share the authored root');
  assert.equal(readback.sameNames, undefined, 'Formal solo GIL contains duplicate sibling control names');
  const { total, maxChildren } = countLayoutMetrics(readback.interface);
  assert.equal(Object.keys(readback.ids).length - 1, total, 'Readback IDs do not enumerate the authored tree exactly');
  assert.equal(new Set(Object.values(readback.ids)).size, total + 1, 'Formal solo GIL contains duplicate control IDs');
  assert.ok(total <= SOLO_WIDGET_BUDGET_CAP, `Formal solo GIL has ${total} controls (maximum ${SOLO_WIDGET_BUDGET_CAP})`);
  assert.ok(maxChildren <= MAX_DIRECT_CHILDREN, `Formal solo GIL has ${maxChildren} direct children (maximum ${MAX_DIRECT_CHILDREN})`);
  function verifyChildren(children) {
    for (const child of children ?? []) {
      assert.doesNotMatch(child.name, removedOverlayName, 'Legacy Stage2 control in formal solo GIL');
      assert.deepEqual(child.scripts ?? [], [], `Unexpected script attached to ${child.name}`);
      verifyChildren(child.children);
    }
  }
  verifyChildren(root.children);

  return {
    topology: { mode: 'single-authored-root', containerId, rootId: root.controlId, name, rootCount: clientInterfaces.length },
    total,
    maxChildren,
  };
}
