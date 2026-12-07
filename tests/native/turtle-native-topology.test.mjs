import assert from 'node:assert/strict';
import { test } from 'node:test';
import { turtleInterface, turtleLayouts, turtleScript, turtleSeed } from '../../platform/turtle-native.mjs';
import { countLayoutMetrics, SOLO_WIDGET_BUDGET_CAP } from '../../platform/turtle_layout.mjs';
import { verifySoloUiControls, verifySoloUiTopology } from '../../platform/turtle-native-topology.mjs';

function readbackFixture(targetCount) {
  const { primary, projection } = turtleLayouts();
  if (targetCount !== undefined) {
    const extraControls = targetCount - countLayoutMetrics(primary).total;
    let parent = primary.controls.find(control => control.name === 'Stage');
    for (let i = 0; i < extraControls; i++) {
      const probe = { name: 'BudgetProbe' + i, kind: 'container', children: [] };
      parent.children.push(probe);
      parent = probe;
    }
  }
  let id = 3;
  const ids = { [turtleInterface]: 1, '/': 2 };
  function index(controls, parent) {
    return controls.map(control => {
      const path = parent + control.name;
      const controlId = id++;
      ids[path] = controlId;
      return { controlId, name: control.name, children: index(control.children ?? [], `${path}/`) };
    });
  }
  const indexRoot = { controlId: 2, scripts: [turtleScript], children: index(primary.controls, '') };
  const inventory = {
    clientInterfaces: [{ name: turtleInterface, containerId: 1, root: indexRoot }],
    layouts: [{ controls: [{ id: 1, name: turtleInterface, kind: 'clientContainer' }] }],
  };
  const readback = {
    containerId: 1,
    rootId: 2,
    ids,
    interface: { ...primary, scripts: [{ name: turtleScript, values: { seed: turtleSeed } }] },
  };
  return { inventory, readback, projection };
}

test('solo native readback requires one mounted root and all projected hit areas', () => {
  const { inventory, readback, projection } = readbackFixture();
  const { topology, total, maxChildren } = verifySoloUiTopology(inventory, readback);
  assert.equal(topology.mode, 'single-authored-root');
  assert.equal(topology.rootCount, 1);
  assert.ok(total <= SOLO_WIDGET_BUDGET_CAP);
  assert.ok(maxChildren <= 48);
  assert.deepEqual(verifySoloUiControls(readback, projection), ['Stage/LobbyFront/BtnArenaHit', 'Stage/LobbyFront/BtnRoomHit']);
});

test('solo native readback enforces the official 1000-control group limit', () => {
  const atLimit = readbackFixture(1000);
  assert.equal(verifySoloUiTopology(atLimit.inventory, atLimit.readback).total, 1000);
  const overflow = readbackFixture(1001);
  assert.throws(() => verifySoloUiTopology(overflow.inventory, overflow.readback), /1001 controls \(maximum 1000\)/);
});

test('solo native readback rejects a hidden second group, Stage2 remnant, or a missing physical input', () => {
  const { inventory, readback, projection } = readbackFixture();
  const secondGroup = { containerId: 9001, name: 'UnexpectedOverlay', root: null };
  assert.throws(() => verifySoloUiTopology({
    ...inventory,
    clientInterfaces: [...inventory.clientInterfaces, secondGroup],
  }, readback), /exactly one client UI group/);

  const root = inventory.clientInterfaces[0].root;
  root.children[0].children.push({ name: 'Stage2' });
  assert.throws(() => verifySoloUiTopology(inventory, readback), /Legacy Stage2 control/);

  delete readback.ids['OverlayChrome/Overlays/NameCommitHit'];
  assert.throws(() => verifySoloUiControls(readback, projection), /Missing native shop ID for Stage2\/Overlays\/NameCommitHit/);
});
