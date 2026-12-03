import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  nativeTurtle,
  turtleGraphNames,
  turtleInterface,
  turtleModules,
  turtleOnlineGraphs,
  turtleScript,
  turtleSeed,
  turtleStageVariables,
} from '../../platform/turtle-native.mjs';
import { turtleRoomGraphNames } from '../../platform/turtle_online_graphs.mjs';
import { assertAssemblySourceLimits, gilListAudit } from './gil-list-limits.mjs';
import { initialAcceptance } from '../../scripts/acceptance-gate.mjs';
import { readDesign } from '../../scripts/design-contract.mjs';
import { checkTurtleDelivery, formalDeliveryFilename, readProductRelease, turtleBuildStartupLog,
  turtleDeliveryModes, verifyReleaseCatalog } from '../../scripts/product-release.mjs';

const [checkoutArg, scratch, lua53, output, flag, ...extra] = process.argv.slice(2);
assert.ok(!extra.length && (flag === undefined || flag === '--delivery' || flag === '--formal') && checkoutArg && scratch && lua53 && output,
  'Usage: node tests/native/verify-turtle-native.mjs <MCP checkout> <scratch> <Lua 5.3> <new Turtle package dir> [--delivery|--formal]');
const delivery = flag === '--delivery';
const formal = flag === '--formal';
const identified = delivery || formal;
assert.equal(process.env.MILIASTRA_ALLOW_LIVE_WRITE, '0', 'Set MILIASTRA_ALLOW_LIVE_WRITE=0');
assert.ok(!fs.existsSync(output), 'Use a new Turtle package directory');

const project = fileURLToPath(new URL('../../', import.meta.url));
const git = (directory, args) => execFileSync('git', ['-C', directory, ...args], { encoding: 'utf8' }).trim();
const sourceRevision = git(project, ['rev-parse', 'HEAD']);
if (identified) assert.equal(git(project, ['status', '--porcelain', '--untracked-files=all']), '', 'Build from a clean checkout');
const sourceTree = git(project, ['rev-parse', 'HEAD^{tree}']);
const buildId = identified ? `${sourceRevision.slice(0, 12)}-${randomBytes(16).toString('hex')}` : undefined;
const buildStartupLog = identified ? turtleBuildStartupLog({ sourceRevision, buildId }) : undefined;
const design = identified ? readDesign(project, { selected: process.env.SAP_DESIGN_VERSION, forBuild: true }) : undefined;
const release = identified ? readProductRelease(project) : undefined;
const checkout = fs.realpathSync(checkoutArg);
const toolRevision = git(checkout, ['rev-parse', 'HEAD']);
assert.equal(toolRevision, '59c576e41632a6bf6781bbca83a676d0da0374ec', 'Use the pinned MCP revision');

const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const fixtureHash = 'b8aa63c8e6c5c24964784842329a37adeb60d50c2f56272f6cc512907baf3706';
const fixture = path.join(checkout, 'tests/fixtures/editor-2026-10-26-shapes.gil');
assert.equal(sha256(fs.readFileSync(fixture)), fixtureHash);

const lua54 = process.env.LUA54 || 'lua5.4';
const versions = [lua53, lua54].map(lua => execFileSync(lua, ['-E', '-v'], { encoding: 'utf8' }).trim());
assert.match(versions[0], /Lua 5\.3\./);
assert.match(versions[1], /Lua 5\.4\./);
const catalog = release && verifyReleaseCatalog(project, release.scope, lua53, lua54);

const loadTool = module => import(pathToFileURL(path.join(checkout, 'src', module)).href);
const [{ Service }, scene, { toolRegistry }, { fields, container, one }] = await Promise.all([
  loadTool('core.mjs'), loadTool('scene-save.mjs'), loadTool('tool-registry.mjs'), loadTool('scene/wire.mjs'),
]);
const requireTool = createRequire(path.join(checkout, 'package.json'));
const parse = requireTool('luaparse').parse;
const ts = requireTool('typescript');
const readListCapacity = await gilListAudit(requireTool);
const loadInjector = name => import(pathToFileURL(requireTool.resolve(`genshin-ts/injector/${name}`)).href);
const [{ parseMessage }, { buildNodeGraphFieldIndex }, { loadGiaProto }] = await Promise.all(
  ['binary', 'node_graph', 'proto'].map(loadInjector),
);
const { nodeGraphMessage } = loadGiaProto();

const bundle = nativeTurtle(parse, { buildProfile: formal ? 'formal' : undefined, buildStartupLog });
const allScriptSpecs = [
  ...bundle.libraryScripts.map(s => ({ name: s.name, source: s.source })),
  { name: turtleScript, source: bundle.source, variables: [{ name: 'seed', type: 'integer', value: turtleSeed, public: true }] },
];
const scriptSizes = {};
let totalLuaBytes = 0;
for (const s of allScriptSpecs) {
  const bytes = Buffer.byteLength(s.source, 'utf8');
  assert.ok(bytes <= 320_000, `Turtle Lua script ${s.name} exceeds 320KB v4 budget (${bytes})`);
  scriptSizes[s.name] = bytes;
  totalLuaBytes += bytes;
}
assert.ok(totalLuaBytes <= 800_000, `Total multi-script Lua exceeds 800KB budget (${totalLuaBytes})`);
// A4.4 Widget Budget Ledger: 850 baseline + 75 pool layers (508L for 44L v5 art) - 10 HpRim displacement = 915 <= 920 (85 safety margin below 1,000 hard limit)
assert.ok(bundle.layoutMetrics.total <= 920, `Control count exceeds 920 v5 budget (${bundle.layoutMetrics.total})`);
assert.ok(bundle.layoutMetrics.maxChildren <= 48, `Max children exceeds 48 budget (${bundle.layoutMetrics.maxChildren})`);

fs.mkdirSync(scratch, { recursive: true });
const workspace = fs.mkdtempSync(path.join(fs.realpathSync(scratch), 'auto-pets-turtle-v4-'));
const input = path.join(workspace, 'input.gil');
fs.copyFileSync(fixture, input, fs.constants.COPYFILE_EXCL);

const service = new Service({ workspace, saveRoots: [], allowLive: false });
const tools = toolRegistry(service);
assert.equal(service.capabilities().liveWriteEnabled, false);
assert.deepEqual(service.capabilities().saveRoots, []);

let mapPath = input;
async function call(name, args = {}) {
  const tool = tools.find(entry => entry.name === name);
  return tool.method(tool.schema.parse({ mapPath, ...args }));
}
async function stage(name, args) {
  const result = await call(name, args);
  assert.equal(result.failed, undefined, JSON.stringify(result));
  mapPath = fs.realpathSync(result.mapPath);
  assert.notEqual(mapPath, input);
  assert.ok(mapPath.startsWith(workspace + path.sep));
  return result;
}

const integers = names => names.map(name => ({ name, type: 'integer', value: 0 }));

await stage('scene_remove_entities', { names: ['积木样本'] });
await stage('scene_set_player_count', { min: 1, max: 8 });
await stage('scene_add_components', { entity: 'stage', variables: integers(turtleStageVariables) });
const ids = {};
for (const [key, name] of Object.entries(formal ? turtleRoomGraphNames : turtleGraphNames)) {
  ids[key] = (await stage('scene_add_graph', { name, attachTo: 'stage' })).graphId;
}
const online = turtleOnlineGraphs(lua53, lua54, parse, ids, { includeDuel: !formal, catalogProfile: 'release', buildStartupLog });
if (formal) {
  assert.deepEqual(online.shopCatalog.battle.map(row => row.id), [...catalog.pets, ...catalog.tokens]);
  assert.equal(online.shopCatalog.pet.length, catalog.pets.length);
  assert.equal(online.shopCatalog.food.length, catalog.foods.length);
}
await stage('scene_add_components', { prefab: 'player', variables: integers(online.playerVariables) });
for (const [name, parameters] of Object.entries(online.signals)) {
  await stage('scene_add_signal', { name, parameters });
}
for (const { graphId, code } of online.graphs) assertAssemblySourceLimits(graphId, code, ts);
await stage('write_graphs', { graphs: online.graphs.map(({ graphId, code }) => ({ graphId, code })) });

for (const s of allScriptSpecs) {
  await stage('scene_set_client_script', s);
}
const built = await stage('scene_add_client_ui', {
  ...bundle.layout,
  script: { name: turtleScript, values: { seed: turtleSeed } },
  outputName: 'super-auto-pets-turtle-v3',
});
assert.equal(built.offPhoneCanvas, undefined, `offPhoneCanvas detected: ${JSON.stringify(built.offPhoneCanvas)}`);
const builtControlCount = (built.controls?.length ?? 0) + 1;
assert.ok(builtControlCount <= 920, `Built control count exceeds 920 v5 budget: ${builtControlCount}`);

const { players } = scene.listRespawnPoints({ mapPath });
assert.deepEqual(players, { min: 1, max: 8 });
const spawnPoints = scene.listPresetPoints({ mapPath }).points.filter(point => point.spawn);
assert.equal(spawnPoints.length, 1, 'Expected the fixture entry spawn point');
const registered = await call('scene_list_signals');
for (const [name, fields] of Object.entries(online.signals)) {
  assert.ok(registered.signals.includes(name), `Missing registered signal ${name}`);
  assert.deepEqual(registered.parameters?.[name] ?? [], fields, `Signal schema mismatch for ${name}`);
}
assert.deepEqual(
  registered.signals.filter(name => name.startsWith('AP_')).sort(),
  Object.keys(online.signals).sort(),
);

const gilBytes = fs.readFileSync(mapPath);
const inspected = { bytes: gilBytes.length, sha256: sha256(gilBytes) };
assert.ok(inspected.bytes <= 4 * 1024 * 1024, `GIL exceeds 4MB budget (${inspected.bytes} B)`);

// Read the shipped graph sections after all UI and Lua writes.
const inspectedGraphs = service.inspectMap({ mapPath });
const listCapacity = readListCapacity(gilBytes);
assert.deepEqual(listCapacity.map(g => g.id).sort(), Object.values(ids).sort());
const graphs = Object.values(ids).map(id => inspectedGraphs.graphs.find(g => g.id === id));
assert.equal(inspectedGraphs.graphs.length, graphs.length);
assert.ok(graphs.every(g => g && g.nodeCount > 0 && g.nodeCount < 3000 && g.editorCount < 3000),
  `Graph node budget check failed: ${JSON.stringify(graphs)}`);
for (const [key, name, role] of online.signalLinks) {
  const graph = graphs.find(entry => entry.id === ids[key]);
  assert.ok(graph.signalReferences.some(ref => ref.name === name && ref.role === role),
    `Missing signal link ${key}:${role}:${name}`);
}

const attached = scene.listComponents({ mapPath, entity: 'stage' }).found.find(c => c.where === 'placed');
assert.deepEqual([...attached.graphs].sort(), Object.values(ids).sort());
const variableTypes = names => names.map(name => ({ name, type: 'integer' }));
assert.deepEqual(attached.variables, variableTypes(online.stageVariables));
const playerComponents = scene.listComponents({ mapPath, prefab: 'player' }).found;
const playerPrefabs = playerComponents.filter(c => c.where === 'prefab');
assert.equal(playerPrefabs.length, 1);
const playerSlots = playerComponents.filter(c => c.where === 'placed' && c.guid !== playerPrefabs[0].prefabId);
assert.equal(playerSlots.length, players.max);
for (const player of playerComponents) assert.deepEqual(player.variables, variableTypes(online.playerVariables));

const payload = container(gilBytes);
const graphFields = [];
parseMessage(payload, 0, payload.length, 0, 0, 0, 0, 0, 0, 0, graphFields);
const graphIndex = buildNodeGraphFieldIndex(payload, graphFields);
const decodedGraphs = new Map(Object.entries(ids).map(([key, id]) => {
  const [{ field }] = graphIndex.get(id);
  return [key, nodeGraphMessage.decode(payload.subarray(field.dataStart, field.dataEnd)).nodes];
}));
const lobbyNodes = decodedGraphs.get('lobby');
const lobbyNodesByIndex = new Map(lobbyNodes.map(node => [node.nodeIndex, node]));
const inPin = (node, index) => node.pins.find(pin => pin.i1?.kind === 3 && pin.i1.index === index);
if (identified) {
  assert.equal(lobbyNodes.filter(node => node.genericId?.nodeId === 1 && inPin(node, 0)?.value?.bString?.val === buildStartupLog).length,
    1, 'Expected one build-identity print in the native startup graph');
}
// The native engine evaluates list reads when the write consumes them.
// Save the old seat before the first write changes the list.
const roomNodes = decodedGraphs.get('room');
const roomNodesByIndex = new Map(roomNodes.map(node => [node.nodeIndex, node]));
const inputSource = (node, index) => inPin(node, index)?.connects[0];
const nextNode = node => node.pins.find(pin => pin.i1?.kind === 2)?.connects[0]?.id;
const sameOutput = (left, right) => left && right && left.id === right.id
  && left.connect?.index === right.connect?.index;
const swaps = roomNodes.filter(node => {
  const next = roomNodesByIndex.get(nextNode(node));
  if (node.genericId?.nodeId !== 160 || next?.genericId?.nodeId !== 160) return false;
  const read = roomNodesByIndex.get(inputSource(node, 2)?.id);
  return read?.genericId?.nodeId === 128
    && sameOutput(inputSource(node, 0), inputSource(next, 0))
    && sameOutput(inputSource(node, 0), inputSource(read, 0))
    && sameOutput(inputSource(next, 1), inputSource(read, 1));
});
assert.equal(swaps.length, 1, 'Expected one native shuffle swap');
const [firstSwapWrite] = swaps;
const secondSwapWrite = roomNodesByIndex.get(nextNode(firstSwapWrite));
const savedValue = roomNodesByIndex.get(inputSource(secondSwapWrite, 2)?.id);
assert.equal(savedValue?.genericId?.nodeId, 18, 'Shuffle must write a saved local value');
const saveValue = roomNodes.find(node => node.genericId?.nodeId === 19
  && inputSource(node, 0)?.id === savedValue.nodeIndex && nextNode(node) === firstSwapWrite.nodeIndex);
assert.ok(saveValue, 'Shuffle must save the old seat before overwriting it');
const savedRead = roomNodesByIndex.get(inputSource(saveValue, 1)?.id);
assert.equal(savedRead?.genericId?.nodeId, 128, 'Expected a native list read for the old seat');
assert.ok(sameOutput(inputSource(savedRead, 0), inputSource(firstSwapWrite, 0))
  && sameOutput(inputSource(savedRead, 1), inputSource(firstSwapWrite, 1)),
  'Shuffle must save the seat at the first write index');
const fightNodes = decodedGraphs.get('roomFight');
// The native worker resumes a pair on seedless dispatches. A dictionary pin
// with only its empty literal can work on the initial dispatch and drop every continuation.
for (const name of ['fights', 'openers']) {
  const named = fightNodes.filter(node => inPin(node, 0)?.value?.bString?.val === name);
  assert.ok(named.some(node => node.genericId?.nodeId === 337), `Missing native graph variable read for ${name}`);
  assert.equal(named.filter(node => node.genericId?.nodeId === 323 && inPin(node, 1)?.connects.length === 1).length,
    1, `Missing native graph variable persistence for ${name}`);
}
const dictionaryOperations = fightNodes.filter(node => inPin(node, 0)?.type === 27);
assert.ok(dictionaryOperations.length > 0, 'Expected native fight dictionary operations');
for (const node of dictionaryOperations) {
  assert.equal(inPin(node, 0).connects.length, 1, `Fight dictionary input unwired at node ${node.nodeIndex}`);
}
const signalDefinition = new Map(fields(one(payload, 10)).filter(f => f.id === 2)
  .flatMap(group => fields(group.data).filter(f => f.id === 1).map(({ data }) =>
    [Number(one(one(one(data, 4), 1), 5, 0)), data])));
const getSignal = name => inspectedGraphs.signals.find(signal => signal.name === name);

// Raw encodings observed in the fixed editor-2026-10-13-signaltypes.gil.
// The client Boolean enum number differs from the server number.
const wireTypes = {
  integer: { server: '080218032003', client: '080218032003' },
  boolean: { server: '080618042004aa06020801', client: '080618052005aa060408c19a0c' },
};
function readDefinitionPins(nodeId, fieldId, skip = 0) {
  return fields(signalDefinition.get(nodeId)).filter(f => f.id === fieldId).slice(skip).map(({ data }) => {
    const index = fields(one(data, 3)).find(f => f.id === 2)?.value ?? 0n;
    return { name: one(data, 1).toString('utf8'), index: Number(index), type: one(data, 4).toString('hex') };
  });
}

const uplink = {};
for (const [name, key] of Object.entries({
  AP_GameChooseMode: 'lobby', AP_AudioBgm: 'lobby', AP_StageExit: 'lobby',
  ...(formal ? {} : { AP_DuelRequest: 'duel' }), AP_RoomRequest: 'room',
})) {
  const { monitor, sendServer } = getSignal(name).nodeIds;
  const parameters = online.signals[name];
  const sendPins = readDefinitionPins(sendServer.nodeId, 102);
  const monitorPins = readDefinitionPins(monitor.nodeId, 103, 3);
  for (const [pins, side, offset] of [[sendPins, 'client', 0], [monitorPins, 'server', 3]]) {
    assert.deepEqual(pins, parameters.map(({ name: pin, type }, index) =>
      ({ name: pin, index: index + offset, type: wireTypes[type][side] })), `${name} ${side} pin contract`);
  }
  const nodes = decodedGraphs.get(key);
  const listener = nodes.find(node => node.genericId?.nodeId === monitor.nodeId);
  assert.ok(listener, `Missing compiled listener for ${name}`);
  const wiredOutputs = new Set(nodes.flatMap(node => node.pins).flatMap(pin => pin.connects)
    .filter(connection => connection.id === listener.nodeIndex && connection.connect?.kind === 4)
    .map(connection => connection.connect.index));
  assert.ok(wiredOutputs.has(2), `Missing compiled signalSourceEntity consumer connection for ${name}`);
  for (const { index } of monitorPins) assert.ok(wiredOutputs.has(index), `Unwired ${name} output ${index}`);
  uplink[name] = { listener: listener.nodeIndex, signalSourcePin: 2, sendPins, monitorPins };
}

const replyName = 'AP_GameLobby';
const replyId = scene.clientScriptSignalHeads(gilBytes).get(replyName).nodeId;
const replyPins = readDefinitionPins(replyId, 102);
assert.deepEqual(replyPins, [{ name: '目标玩家', index: 0, type: '18012001' },
  ...online.signals[replyName].map(({ name }, index) => ({ name, index: index + 1, type: wireTypes.integer.server }))]);
const replyNodes = lobbyNodes.filter(node => node.genericId?.nodeId === replyId);
assert.equal(replyNodes.length, 4, 'Expected compiled status, lifecycle, rejection, and per-player start replies');
for (const reply of replyNodes) {
  assert.equal(reply.pins.filter(pin => pin.i1?.kind === 3).length, replyPins.length);
  assert.equal(inPin(reply, 0)?.type, 1, 'Dedicated player entity target');
  assert.equal(inPin(reply, 0)?.connects.length, 1, 'Player target must be wired');
  for (const { index } of replyPins.slice(1)) assert.equal(inPin(reply, index)?.type, 3);
  const requestPin = replyPins.find(pin => pin.name === 'requestId').index;
  assert.equal(inPin(reply, requestPin)?.connects.length, 1, 'Request ID must be wired');
}

const tokenReplyId = scene.clientScriptSignalHeads(gilBytes).get('AP_SessionToken').nodeId;
const tokenReplyPins = readDefinitionPins(tokenReplyId, 102);
assert.deepEqual(tokenReplyPins, [{ name: '目标玩家', index: 0, type: '18012001' },
  ...online.signals.AP_SessionToken.map(({ name }, index) => ({ name, index: index + 1, type: wireTypes.integer.server }))]);
const tokenReplyNodes = lobbyNodes.filter(node => node.genericId?.nodeId === tokenReplyId);
assert.equal(tokenReplyNodes.length, 2, 'Expected compiled token issue and token refresh reply nodes');
for (const node of tokenReplyNodes) {
  assert.equal(inPin(node, 0)?.type, 1, 'AP_SessionToken must target a dedicated player entity');
  assert.equal(inPin(node, 0)?.connects.length, 1, 'AP_SessionToken player target must be wired');
  for (const { index } of tokenReplyPins.slice(1)) assert.equal(inPin(node, index)?.connects.length, 1);
}

const authActionSig = getSignal('AP_AuthAction').nodeIds;
const authSendPins = readDefinitionPins(authActionSig.sendServer.nodeId, 102);
const authMonitorPins = readDefinitionPins(authActionSig.monitor.nodeId, 103, 3);
for (const [pins, side, offset] of [[authSendPins, 'client', 0], [authMonitorPins, 'server', 3]]) {
  assert.deepEqual(pins, online.signals.AP_AuthAction.map(({ name: pin, type }, index) =>
    ({ name: pin, index: index + offset, type: wireTypes[type][side] })), `AP_AuthAction ${side} pin contract`);
}
const authListener = lobbyNodes.find(node => node.genericId?.nodeId === authActionSig.monitor.nodeId);
assert.ok(authListener, 'Missing compiled listener for AP_AuthAction');
const authWiredOutputs = new Set(lobbyNodes.flatMap(node => node.pins).flatMap(pin => pin.connects)
  .filter(connection => connection.id === authListener.nodeIndex && connection.connect?.kind === 4)
  .map(connection => connection.connect.index));
for (const { index } of authMonitorPins) assert.ok(authWiredOutputs.has(index), `Unwired AP_AuthAction output ${index}`);

const serverTrace = {};
for (const marker of [
  'SERVER_RECEIVE', 'SERVER_AUTH invalid_request', 'SERVER_AUTH accepted', 'SERVER_AUTH rejected_source', 'SERVER_REPLY',
]) {
  const markers = lobbyNodes.filter(node => node.genericId?.nodeId === 1
    && inPin(node, 0)?.value?.bString?.val === `AUTO_PETS_LOBBY ${marker} requestId=`);
  assert.equal(markers.length, marker === 'SERVER_REPLY' ? 3 : 1, marker);
  serverTrace[marker] = markers.map(node => {
    const flow = node.pins.find(pin => pin.i1?.kind === 2);
    const idLog = lobbyNodesByIndex.get(flow?.connects[0]?.id);
    assert.equal(idLog?.genericId?.nodeId, 1, `Missing native printString for ${marker} request ID`);
    const convertId = inPin(idLog, 0)?.connects[0]?.id;
    assert.equal(lobbyNodesByIndex.get(convertId)?.genericId?.nodeId, 180, `Missing native conversion for ${marker} request ID`);
    return { labelNode: node.nodeIndex, requestIdNode: idLog.nodeIndex };
  });
}

const { scripts } = await call('scene_list_client_scripts', { includeSource: true });
const expectedScriptNames = allScriptSpecs.map(s => s.name);
assert.deepEqual(scripts.map(({ name }) => name), expectedScriptNames);
for (const spec of allScriptSpecs) {
  const found = scripts.find(s => s.name === spec.name);
  assert.equal(found?.source, spec.source, `GIL readback mismatch for ${spec.name}`);
}

const { interface: ui, ids: controlIds } = await call('scene_get_client_ui', { ui: turtleInterface });
const modeHits = Object.keys(controlIds).filter(name => /^Stage\/LobbyFront\/Btn(?:Arena|Duel|Room)Hit$/u.test(name)).sort();
assert.deepEqual(modeHits, (formal ? ['Room'] : ['Arena', 'Duel', 'Room']).map(mode => 'Stage/LobbyFront/Btn' + mode + 'Hit'));
if (formal) {
  const tabs = Object.keys(controlIds).filter(name => /^Stage\/PetpediaFront\/Tab\w+Hit$/u.test(name)).sort();
  assert.deepEqual(tabs, ['Stage/PetpediaFront/TabFoodsHit', 'Stage/PetpediaFront/TabPetsHit']);
  for (const { source } of scripts) assert.doesNotMatch(source, /AP_Duel/u);
  for (const signal of registered.signals) assert.doesNotMatch(signal, /^AP_Duel/u);
  for (const graph of graphs) {
    for (const ref of graph.signalReferences) assert.doesNotMatch(ref.name, /^AP_Duel/u);
  }
  assert.ok(scripts.find(s => s.name === turtleScript).source.includes(buildStartupLog), 'Client build identity missing');
}
assert.deepEqual(ui.scripts, [{ name: turtleScript, values: { seed: turtleSeed } }]);
for (const flag of ['showCursor', 'blockCursor', 'blockKeys']) assert.equal(ui[flag], bundle.layout[flag], flag);

const diagnosticsScoped = await call('scene_check_client', { scripts: expectedScriptNames });
assert.equal(diagnosticsScoped.errors, 0, `Client check errors: ${JSON.stringify(diagnosticsScoped.problems)}`);
assert.deepEqual(diagnosticsScoped.problems, [], `Client check problems: ${JSON.stringify(diagnosticsScoped.problems)}`);
const diagnosticsFull = await call('scene_check_client', {});
assert.equal(diagnosticsFull.errors, 0, `Full client check errors: ${JSON.stringify(diagnosticsFull.problems)}`);
assert.equal(diagnosticsFull.warnings, 0, `Full client check warnings: ${JSON.stringify(diagnosticsFull.problems)}`);
assert.deepEqual(diagnosticsFull.problems, [], `Full client check problems: ${JSON.stringify(diagnosticsFull.problems)}`);

// Write readback scripts from GIL to scratch and verify with both Lua 5.3 and Lua 5.4
const readbackDir = path.join(workspace, 'readback_lua');
fs.mkdirSync(readbackDir, { recursive: true });
for (const s of scripts) {
  fs.writeFileSync(path.join(readbackDir, `${s.name}.lua`), s.source, 'utf8');
}

const luaPathStr = path.join(readbackDir, '?.lua').replace(/\\/g, '/');
const verifyLua = `
package.path = ${JSON.stringify(luaPathStr)}
package.cpath = ""

local client_pkg = require("turtle_client_pkg")
local expected_modules = {${turtleModules.map(name => JSON.stringify(name)).join(', ')}}
for _, mod_name in ipairs(expected_modules) do
    local mod = client_pkg.load(mod_name)
    assert(type(mod) == "table", "module did not return table: " .. mod_name)
end
local expected_client = {${bundle.clientModules.map(name => JSON.stringify(name)).join(', ')}}
for _, mod_name in ipairs(expected_client) do
    local mod = client_pkg.load(mod_name)
    assert(type(mod) == "table", "client module did not return table: " .. mod_name)
end
assert(type(client_pkg.load("turtle_portrait_renderer")) == "table")
assert(type(client_pkg.online_bridge) == "table" and type(client_pkg.online_bridge.new) == "function")
assert(type(client_pkg.ui_online) == "table" and type(client_pkg.ui_online.create) == "function")
assert(type(client_pkg.ui_shop.ingest_feedback) == "function" and client_pkg.ui_shop.has_active_juice() == false)

-- Execute the read-back bridge via the native API shape, including void SendSignal().
local logs, wires, handlers = {}, {}, {}
local native_script = {
    RegisterServerSignalHandler = function(_, name, callback) handlers[name] = callback end,
    UnregisterServerSignalHandler = function(_, name) handlers[name] = nil end,
}
local native_game = {ServerSignal = function(name)
    assert(name == "AP_GameChooseMode")
    return {
        AddInt = function(_, value) wires[#wires + 1] = value end,
        AddBool = function(_, value) wires[#wires + 1] = value end,
        SendSignal = function() assert(#wires == 4) end,
    }
end}
local saved_print = print
print = function(line) logs[#logs + 1] = line end
local bridge = client_pkg.online_bridge.new({script = native_script, game = native_game})
assert(bridge.connect())
assert(wires[1] == 0 and wires[2] == false and wires[3] == 1 and wires[4] == 0)
handlers.AP_GameLobby("AP_GameLobby", {8, 2, 0, 0, 7, wires[3], 99, 0, 0, 0, 1, 1, 1})
assert(not bridge.lobby_state().synced and bridge.mode() == nil)
handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 0, 0, wires[3], 2, 0, 0, math.maxinteger, 0, 0, 0})
assert(not bridge.lobby_state().synced and bridge.mode() == nil)
handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 0, 0, wires[3], 2, 0, 0, 0, 0, 0, 0})
assert(bridge.lobby_state().synced and bridge.lobby_state().present == 2)
bridge.detach()
print = saved_print
local client_trace = table.concat(logs, " ")
assert(client_trace:find("CLIENT_SEND requestId=1 mode=0 fill=false", 1, true))
assert(client_trace:find("CLIENT_SEND_RESULT requestId=1 status=invoked", 1, true))
assert(client_trace:find("CLIENT_RECEIVE requestId=1 mode=0 present=2", 1, true))
assert(client_trace:find("CLIENT_RECEIVE_RESULT requestId=1 status=invalid_state synced=false", 1, true))
assert(client_trace:find("CLIENT_RECEIVE_RESULT requestId=1 status=accepted synced=true", 1, true))

local catalog = client_pkg.load("autopets.turtle.catalog")
local release_data = client_pkg.load("autopets.release_data")
local release_battle = client_pkg.load("autopets.battle")
local codec = client_pkg.online_bridge.build_wire_codec(catalog, "turtle")
assert(codec.total_count == 106, "expected 106 turtle wire codec entries, got " .. tostring(codec.total_count))
local rel_codec = client_pkg.online_bridge.build_wire_codec(release_data, "release")
assert(rel_codec.pet_count == 23 and rel_codec.food_count == 12 and rel_codec.total_count == 35,
    "expected 35 release wire codec entries, got " .. tostring(rel_codec.total_count))
local rel_res = release_battle.resolve(
    {{id = "reed_turtle", uid = 1, attack = 1, health = 4, level = 1}},
    {{id = "cottontail_rabbit", uid = 2, attack = 2, health = 1, level = 1}},
    7, release_data)
assert(rel_res and rel_res.outcome == "win" and #rel_res.events > 0)
local art_turtle = client_pkg.load("autopets.art_turtle")
local engine = client_pkg.load("autopets.turtle.engine")
local shop = client_pkg.load("autopets.turtle.shop")
local bot = client_pkg.load("autopets.turtle.bot")
local turtle_run = client_pkg.load("autopets.turtle.run")
local multiplayer = client_pkg.load("autopets.turtle.multiplayer")
local juice = client_pkg.load("autopets.juice")
local client_state = client_pkg.client_state

local counts = catalog.counts()
assert(counts.regular_pets == 60, "expected 60 regular pets, got " .. tostring(counts.regular_pets))
assert(counts.rare_pets == 1, "expected 1 rare pet (sloth), got " .. tostring(counts.rare_pets))
assert(catalog.pet_by_id.sloth ~= nil, "missing sloth in catalog")
assert(counts.tokens == 7, "expected 7 tokens, got " .. tostring(counts.tokens))
assert(counts.regular_foods + counts.generated_foods == 27, "expected 27 foods")
assert(counts.perks == 11, "expected 11 perks, got " .. tostring(counts.perks))
assert(counts.total == 106, "expected 106 catalog entries, got " .. tostring(counts.total))

local art_counts = art_turtle.counts()
assert(art_counts.pet == 60 and art_counts.rare == 1 and art_counts.token == 7)
assert(art_counts.food == 18 and art_counts.generated_food == 9 and art_counts.perk == 11)
assert(art_counts.total == 106, "expected 106 art_turtle portraits, got " .. tostring(art_counts.total))

local function check_art(list, kind)
    local min_layers = kind == "perk" and 5 or (kind == "food" and 8 or 10)
    local max_layers = kind == "perk" and 24 or (kind == "food" and 36 or 44)
    for _, def in ipairs(list) do
        local layers = assert(art_turtle.get(def.id, kind), "missing art for " .. kind .. ":" .. def.id)
        assert(#layers >= min_layers and #layers <= max_layers, "invalid layer count for " .. def.id .. ": " .. #layers)
    end
end
check_art(catalog.pets, "pet")
check_art(catalog.tokens, "token")
check_art(catalog.foods, "food")
check_art(catalog.perks, "perk")

-- Smoke test unified client_state across Arena + Room + Shop + Battle + Settlement + Petpedia
local c = client_state.new({seed = ${turtleSeed}})
assert(c:start_mode("room"))
assert(c:buy_pet(1))
assert(c:submit_turn())
local bvm = c:view_model().battle
assert(bvm.active and bvm.total_commits >= 2)
assert(c:skip_battle())
assert(c:view_model().screen == "settlement")
assert(c:open_petpedia({category = "pets", page_size = 6, page = 1}))
assert(c:view_model().petpedia.counts.all == 106)
if client_pkg.formal then
    local formal_client = client_pkg.create_client({seed = ${turtleSeed}, formal = true})
    local modes = formal_client.view_model().lobby.modes
    assert(#modes == 1 and modes[1].id == "room")
    assert(not formal_client.start_mode("arena") and not formal_client.start_mode("duel"))
    assert(formal_client.open_petpedia({category = "pets", page_size = 6, page = 1}))
    local counts = formal_client.view_model().petpedia.counts
    assert(counts.pets == 18 and counts.foods == 12 and counts.all == 30)
    local approved = {
        pets = {${(formal ? catalog.pets : []).map(id => JSON.stringify(id)).join(', ')}},
        foods = {${(formal ? catalog.foods : []).map(id => JSON.stringify(id)).join(', ')}},
        tokens = {${(formal ? catalog.tokens : []).map(id => JSON.stringify(id)).join(', ')}},
    }
    for _, kind in ipairs({"pets", "foods"}) do
        local native_stock_names = kind == "pets"
            and {${(formal ? online.shopCatalog.pet : []).map(row => JSON.stringify(row.name)).join(', ')}}
            or {${(formal ? online.shopCatalog.food : []).map(row => JSON.stringify(row.name)).join(', ')}}
        assert(formal_client.set_petpedia_filter({category = kind, page = 1}))
        local visited = 0
        for page = 1, formal_client.view_model().petpedia.total_pages do
            assert(formal_client.set_petpedia_filter({page = page}))
            for _, item in ipairs(formal_client.view_model().petpedia.items) do
                visited = visited + 1
                assert(item.id == approved[kind][visited] and item.name == native_stock_names[visited]
                    and item.art_layer_count > 0)
            end
        end
        assert(visited == #approved[kind])
    end
    for i, id in ipairs(approved.tokens) do
        assert(rel_codec.wire_to_pet[#approved.pets + i] == id)
    end
end

-- Also smoke test raw run + juice compilation
local run_instance = turtle_run.new(${turtleSeed}, catalog, engine)
assert(run_instance:shop_action("buy", 1))
assert(run_instance:submit())
local snap = run_instance:snapshot()
local plan = juice.compile(snap.battle.events)
assert(plan.endMs > 0 and #plan.beats > 0 and #plan.sounds > 0)
assert(run_instance:settle())
assert(type(bot) == "table" and type(multiplayer) == "table" and type(shop.new) == "function")

print(string.format(
    "TURTLE_READBACK_OK modules=%d client=%d pets=%d rare=%d tokens=%d foods=%d perks=%d art=%d outcome=%s events=%d endMs=%d",
    #expected_modules, #expected_client, counts.regular_pets, counts.rare_pets, counts.tokens,
    counts.regular_foods + counts.generated_foods, counts.perks, art_counts.total,
    tostring(snap.battle.outcome), #snap.battle.events, math.floor(plan.endMs)
))
`;

const readbackScript = path.join(workspace, 'verify-turtle-readback.lua');
fs.writeFileSync(readbackScript, verifyLua);

const run53 = execFileSync(lua53, ['-E', readbackScript], { cwd: workspace, encoding: 'utf8', timeout: 30_000 }).trim();
const run54 = execFileSync(lua54, ['-E', readbackScript], { cwd: workspace, encoding: 'utf8', timeout: 30_000 }).trim();
assert.equal(run53, run54, `Lua 5.3 and Lua 5.4 readback diverged:\n5.3: ${run53}\n5.4: ${run54}`);
assert.match(run53, new RegExp(`^TURTLE_READBACK_OK modules=25 client=${bundle.clientModules.length} pets=60 rare=1 tokens=7 foods=27 perks=11 art=106 `));

assert.equal(sha256(fs.readFileSync(fixture)), fixtureHash);
assert.equal(sha256(fs.readFileSync(input)), fixtureHash);

const installFilename = identified ? formalDeliveryFilename({ gameVersion: release.scope.gameVersion, sourceRevision, buildId }) : undefined;
const gil = formal ? installFilename : delivery ? 'super-auto-pets.gil' : 'super-auto-pets-turtle-v3.gil';
const hash = sha256(fs.readFileSync(mapPath));
assert.equal(inspected.sha256, hash);

fs.mkdirSync(output, { recursive: true });
fs.copyFileSync(mapPath, path.join(output, gil), fs.constants.COPYFILE_EXCL);
fs.copyFileSync(path.join(checkout, 'LICENSE'), path.join(output, 'MCP-FIXTURE-LICENSE.txt'));
const build = {
  ...design,
  buildProfile: formal ? 'turtle-v4-formal' : delivery ? 'turtle-v4-delivery' : 'turtle-v4-golden',
  gameVersion: release?.scope.gameVersion ?? 'turtle-v4-candidate',
  candidateId: buildId ?? `turtle-v4-native-p0-${sourceRevision.slice(0, 12)}`,
  ...(identified && { buildId, modes: formal ? release.scope.modes : turtleDeliveryModes,
    catalog, releaseScopeSha256: release.releaseScopeSha256, deliveryFilename: installFilename }),
  ...(formal && { sourceTree, modeHits, officialAcceptance: 'pending' }),
  sourceRevision,
  toolRevision,
  fixtureHash,
  lua: versions,
  node: process.version,
  sha256: hash,
  bytes: inspected.bytes,
  controlCount: builtControlCount,
  maxChildren: bundle.layoutMetrics.maxChildren,
  totalLuaBytes,
  scriptSizes,
  players,
  spawnPoints,
  stageVariables: online.stageVariables,
  playerVariables: online.playerVariables,
  signals: Object.keys(online.signals).sort(),
  graphs: graphs.map(({ id, name, nodeCount, editorCount, nodePayloadHash, signalReferences }) => ({
    id, name, nodeCount, editorCount, nodePayloadHash, signalReferences,
  })),
  listCapacity,
  lobbyPins: { uplink, reply: { nodes: replyNodes.map(node => node.nodeIndex), pins: replyPins }, serverTrace },
  modules: turtleModules,
  clientModules: bundle.clientModules,
  readback: run53,
};
if (delivery) checkTurtleDelivery(project, build);
const buildJson = JSON.stringify(build, null, 2) + '\n';
fs.writeFileSync(path.join(output, 'BUILD.json'), buildJson);
const files = [gil, 'BUILD.json', 'MCP-FIXTURE-LICENSE.txt'];
if (formal) console.log(buildStartupLog);
if (delivery) {
  fs.copyFileSync(new URL('../../platform/GAME.md', import.meta.url), path.join(output, 'README.md'));
  fs.writeFileSync(path.join(output, 'ACCEPTANCE.json'), JSON.stringify(initialAcceptance(build, buildJson), null, 2) + '\n');
  files.push('README.md', 'ACCEPTANCE.json');
  console.log(buildStartupLog);
}
fs.writeFileSync(path.join(output, 'SHA256SUMS'),
  files.map(file => `${sha256(fs.readFileSync(path.join(output, file)))}  ${file}`).join('\n') + '\n');

console.log(`Turtle v4 GIL: ${path.join(output, gil)} (${hash})`);
console.log(`Controls: ${builtControlCount}/920 (maxChildren=${bundle.layoutMetrics.maxChildren}/48), GIL=${(inspected.bytes / 1024).toFixed(1)}KB`);
console.log(`Graphs (${graphs.length}):`, graphs.map(g => `${g.name}=${g.nodeCount}n/${g.editorCount}w`).join(', '));
console.log(`Signals (${Object.keys(online.signals).length}): ${Object.keys(online.signals).sort().join(', ')}`);
console.log(`Scripts (${totalLuaBytes} B):`, scriptSizes);
console.log(run53);
