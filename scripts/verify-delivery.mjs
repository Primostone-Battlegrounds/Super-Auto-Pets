import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { turtleInterface, turtleOverlayInterface, turtleScript, turtleSeed } from '../platform/turtle-native.mjs';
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
assert.equal(artifactDigest, build.sha256, 'Uploaded artifact digest differs from the original GIL');

const checkout = fs.realpathSync(mcpCheckout);
const lock = JSON.parse(fs.readFileSync(new URL('../platform/toolchain-lock.json', import.meta.url)));
const toolRevision = execFileSync('git', ['-C', checkout, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
assert.equal(toolRevision, lock.mcp.commit, 'Download verifier requires the pinned MCP');
assert.equal(build.toolRevision, toolRevision, 'Build used a different MCP');
const loadTool = module => import(pathToFileURL(path.join(checkout, 'src', module)).href);
const [{ Service }, { listRespawnPoints }] = await Promise.all([loadTool('core.mjs'), loadTool('scene-save.mjs')]);

const service = new Service({ workspace: path.dirname(mapPath), saveRoots: [], allowLive: false });
const inspected = service.inspectMap({ mapPath });
const graphs = items => items.map(({ id, name, nodeCount, editorCount, nodePayloadHash }) => ({
  id, name, nodeCount, editorCount, nodePayloadHash,
}))
  .sort((a, b) => a.id - b.id);
assert.equal(inspected.sha256, build.sha256);
assert.deepEqual(graphs(inspected.graphs), graphs(build.graphs));
assert.deepEqual(inspected.signals.map(({ name }) => name).filter(name => name.startsWith('AP_')).sort(), build.signals);
assert.deepEqual(listRespawnPoints({ mapPath }).players, build.players);
const { readback, receipt, save } = await nativeSimulatorSave(checkout, mapPath, turtleInterface);
assert.equal(receipt.controls, build.controlCount);
let overlayControls;
if (typeof build.overlayControlCount === 'number') {
  const overlay = await nativeSimulatorSave(checkout, mapPath, turtleOverlayInterface);
  assert.equal(overlay.receipt.controls, build.overlayControlCount);
  assert.deepEqual(overlay.readback.interface.scripts ?? [], [], 'Overlay group must be scriptless');
  overlayControls = overlay.receipt.controls;
}
assert.deepEqual(receipt.scripts.map(({ name }) => name).sort(), Object.keys(build.scriptSizes).sort());
assert.deepEqual(readback.interface.scripts, [{ name: turtleScript, values: { seed: turtleSeed } }]);
const entryScript = save.assets.scripts.find(script => script.path === `${turtleScript}.lua`);
assert.ok(entryScript?.source.includes(`function OnStart()\n    print(${JSON.stringify(turtleBuildStartupLog(build))})`),
  'Downloaded Turtle client has a different startup identity');
const stage = readback.interface.controls.find(control => control.name === 'Stage');
const lobby = stage.children.find(control => control.name === 'LobbyFront');
const lobbyChoices = build.friendDuel ? ['BtnArenaHit', 'BtnDuelHit', 'BtnRoomHit'] : ['BtnArenaHit', 'BtnRoomHit'];
for (const name of lobbyChoices) assert.ok(lobby.children.some(control => control.name === name && control.kind === 'cursorArea'), name);
if (!build.friendDuel) {
  assert.ok(!lobby.children.some(control => control.name === 'BtnDuelHit'), 'BtnDuelHit must be stripped when friendDuel=false');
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
    ...(overlayControls !== undefined ? { overlayControls, totalControls: receipt.controls + overlayControls } : {}),
    scripts: receipt.scripts,
    lobbyChoices,
  },
}, null, 2));
