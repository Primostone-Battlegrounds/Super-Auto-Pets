import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { turtleInterface, turtleLayouts, turtleOverlayInterface, turtleScript, turtleSeed, turtleSoloSignals } from '../platform/turtle-native.mjs';
import { assertSoloNativeScripts, verifySoloUiControls, verifySoloUiTopology, verifySoloUiWire } from '../platform/turtle-native-topology.mjs';
import { GIL_BUDGET_BYTES } from '../platform/turtle_layout.mjs';
import { checkBuild } from './design-contract.mjs';
import { nativeSimulatorSave } from './simulator-native.mjs';
import { formalDeliveryFilename, turtleBuildStartupLog } from './product-release.mjs';

const [mcpCheckout, downloadedGil, buildManifest, artifactId, artifactDigest] = process.argv.slice(2);
assert.ok(mcpCheckout && downloadedGil && buildManifest && artifactId && artifactDigest,
  'Usage: node scripts/verify-delivery.mjs <MCP checkout> <downloaded GIL> <BUILD.json> <artifact ID> <artifact SHA-256>');
assert.match(artifactId, /^\d+$/);
assert.ok(fs.lstatSync(downloadedGil).isFile(), 'GIL must be a regular file');

const project = fileURLToPath(new URL('../', import.meta.url));
const manifestBytes = fs.readFileSync(buildManifest);
const build = JSON.parse(manifestBytes);
assert.equal(build.deliveryFilename, formalDeliveryFilename(build));
assert.equal(path.basename(downloadedGil), build.deliveryFilename, 'Delivered filename must identify the exact GIL');
const mapPath = fs.realpathSync(downloadedGil);
const gil = fs.readFileSync(mapPath);
checkBuild(project, build, gil, { delivery: true });
assert.ok(gil.length <= GIL_BUDGET_BYTES, 'Delivered GIL exceeds the native size budget');
assert.equal(artifactDigest, build.sha256, 'Uploaded artifact digest differs from the original GIL');

const checkout = fs.realpathSync(mcpCheckout);
const lock = JSON.parse(fs.readFileSync(new URL('../platform/toolchain-lock.json', import.meta.url)));
const toolRevision = execFileSync('git', ['-C', checkout, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
assert.equal(toolRevision, lock.mcp.commit, 'Download verifier requires the pinned MCP');
assert.equal(build.toolRevision, toolRevision, 'Build used a different MCP');
const loadTool = module => import(pathToFileURL(path.join(checkout, 'src', module)).href);
const [{ Service }, { listInterface, listRespawnPoints }, wire] = await Promise.all([
  loadTool('core.mjs'), loadTool('scene-save.mjs'), loadTool('scene/wire.mjs'),
]);

const service = new Service({ workspace: path.dirname(mapPath), saveRoots: [], allowLive: false });
const inspected = service.inspectMap({ mapPath });
const graphs = items => items.map(({ id, name, nodeCount, editorCount, nodePayloadHash }) => ({
  id, name, nodeCount, editorCount, nodePayloadHash,
}))
  .sort((a, b) => a.id - b.id);
assert.equal(inspected.sha256, build.sha256);
assert.deepEqual(graphs(inspected.graphs), graphs(build.graphs));
const gameplaySignals = inspected.signals.map(({ name }) => name).filter(name => name.startsWith('AP_')).sort();
assert.deepEqual(gameplaySignals, build.signals);
assert.deepEqual(listRespawnPoints({ mapPath }).players, build.players);
const { readback, receipt, save } = await nativeSimulatorSave(checkout, mapPath, turtleInterface);
assert.equal(receipt.controls, build.controlCount);
let uiTopology;
let overlayControls = 0;
if (build.friendDuel) {
  const overlay = await nativeSimulatorSave(checkout, mapPath, turtleOverlayInterface);
  assert.equal(overlay.receipt.controls, build.overlayControlCount);
  assert.deepEqual(overlay.readback.interface.scripts ?? [], [], 'Overlay group must be scriptless');
  overlayControls = overlay.receipt.controls;
} else {
  const verified = verifySoloUiTopology(listInterface({ mapPath }), readback);
  assert.deepEqual(verified.topology, build.uiTopology, 'Downloaded GIL has a different native UI topology');
  assert.equal(verified.total, build.controlCount);
  assert.equal(verified.maxChildren, build.maxChildren);
  assert.equal(verified.maxChildren, build.primaryMaxChildren);
  assert.equal(build.overlayMaxChildren, 0);
  uiTopology = verified.topology;
  verifySoloUiWire(gil, wire, uiTopology);
  assert.deepEqual(gameplaySignals, Object.keys(turtleSoloSignals).sort());
  assertSoloNativeScripts(save.assets.scripts.map(script => ({ name: script.path, source: script.source })));
}
assert.equal(overlayControls, build.overlayControlCount);
assert.equal(receipt.controls + overlayControls, build.totalControlCount);
assert.deepEqual(receipt.scripts.map(({ name }) => name).sort(), Object.keys(build.scriptSizes).sort());
if (uiTopology) {
  assert.deepEqual(Object.fromEntries(receipt.scripts.map(({ name, sha256 }) => [name, sha256])), build.scriptHashes,
    'Downloaded Lua source does not match the native execution receipt');
}
let luaBytes = 0;
for (const script of save.assets.scripts) {
  const name = path.basename(script.path, '.lua');
  const bytes = Buffer.byteLength(script.source);
  assert.ok(bytes <= 320_000, `Downloaded Lua script ${name} exceeds its native size budget`);
  assert.equal(bytes, build.scriptSizes[name], `Downloaded Lua script ${name} differs from BUILD.json`);
  luaBytes += bytes;
}
assert.ok(luaBytes <= 800_000, 'Downloaded Lua exceeds its native total size budget');
assert.equal(luaBytes, build.totalLuaBytes);
assert.deepEqual(readback.interface.scripts, [{ name: turtleScript, values: { seed: turtleSeed } }]);
const entryScript = save.assets.scripts.find(script => script.path === `${turtleScript}.lua`);
assert.ok(entryScript?.source.includes(`function OnStart()\n    print(${JSON.stringify(turtleBuildStartupLog(build))})`),
  'Downloaded Turtle client has a different startup identity');
let lobbyChoices;
if (build.friendDuel) {
  const stage = readback.interface.controls.find(control => control.name === 'Stage');
  const lobby = stage.children.find(control => control.name === 'LobbyFront');
  lobbyChoices = ['BtnArenaHit', 'BtnDuelHit', 'BtnRoomHit'];
  for (const name of lobbyChoices) assert.ok(lobby.children.some(control => control.name === name && control.kind === 'cursorArea'), name);
} else {
  const { projection } = turtleLayouts();
  lobbyChoices = verifySoloUiControls(readback, projection).map(hit => path.basename(hit));
  assert.ok(!Object.hasOwn(projection.nodes, 'Stage/LobbyFront/BtnDuelHit'), 'BtnDuelHit must be stripped when friendDuel=false');
}

console.log(JSON.stringify({
  sourceRevision: build.sourceRevision,
  buildId: build.buildId,
  buildManifestSha256: createHash('sha256').update(manifestBytes).digest('hex'),
  artifactId,
  filename: path.basename(mapPath),
  sha256: build.sha256,
  bytes: gil.length,
  gameVersion: build.gameVersion,
  modes: build.modes,
  nativeReadback: {
    graphs: inspected.graphs.length,
    controls: receipt.controls,
    ...(uiTopology && { uiTopology }),
    overlayControls,
    totalControls: receipt.controls + overlayControls,
    scripts: receipt.scripts,
    lobbyChoices,
  },
}, null, 2));
