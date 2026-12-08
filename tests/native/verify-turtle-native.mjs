import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  achievementConfig,
  nativeTurtle,
  turtleFriendGraphNames,
  turtleInterface,
  turtleModules,
  turtleOnlineGraphs,
  turtleOverlayInterface,
  turtleScript,
  turtleSeed,
  turtleSoloSignals,
  turtleSoloGraphNames,
} from '../../platform/turtle-native.mjs';
import { assertSoloNativeScripts, verifySoloUiControls, verifySoloUiTopology, verifySoloUiWire } from '../../platform/turtle-native-topology.mjs';
import {
  countLayoutMetrics,
  GIL_BUDGET_BYTES,
  MAX_DIRECT_CHILDREN,
  OVERLAY_WIDGET_BUDGET_CAP,
  SOLO_WIDGET_BUDGET_CAP,
  TOTAL_WIDGET_BUDGET_CAP,
  WIDGET_BUDGET_CAP,
} from '../../platform/turtle_layout.mjs';
import { achievementNodeIds, verifyAchievementReadback } from './achievement-readback.mjs';
import { assertAssemblySourceLimits, gilListAudit } from './gil-list-limits.mjs';
import { initialAcceptance } from '../../scripts/acceptance-gate.mjs';
import { readDesign } from '../../scripts/design-contract.mjs';
import {
  checkTurtleDelivery,
  formalDeliveryFilename,
  readProductRelease,
  resolveTurtleBuildConfig,
  turtleBuildStartupLog,
  verifyReleaseCatalog,
} from '../../scripts/product-release.mjs';

const rawArgs = process.argv.slice(2);
const [checkoutArg, scratch, lua53, output, ...flagArgs] = rawArgs;
const profileFlags = new Set(['--solo', '--formal', '--with-friend', '--delivery']);
const usage = 'Usage: node tests/native/verify-turtle-native.mjs <MCP checkout> <scratch> <Lua 5.3> <new Turtle package dir> [--solo|--formal|--with-friend|--delivery] [--base-gil <path>] [--apply-achievements] [--compare-ui-gil <prior Solo GIL>]';
let profileFlag;
let baseGilArg;
let compareUiGilArg;
let applyAchievementsFlag = false;
for (let i = 0; i < flagArgs.length; i += 1) {
  const token = flagArgs[i];
  if (profileFlags.has(token)) {
    assert.equal(profileFlag, undefined, `Duplicate build profile flag: ${token}`);
    profileFlag = token;
  } else if (token === '--base-gil') {
    assert.ok(i + 1 < flagArgs.length && !flagArgs[i + 1].startsWith('--'), 'Missing path after --base-gil');
    baseGilArg = flagArgs[++i];
  } else if (token === '--compare-ui-gil') {
    assert.equal(compareUiGilArg, undefined, `Duplicate build option: ${token}`);
    assert.ok(i + 1 < flagArgs.length && !flagArgs[i + 1].startsWith('--'), `Missing path after ${token}`);
    compareUiGilArg = flagArgs[++i];
  } else if (token === '--apply-achievements') {
    applyAchievementsFlag = true;
  } else {
    assert.fail(`Unknown argument ${token}. ${usage}`);
  }
}
assert.ok(checkoutArg && scratch && lua53 && output, usage);

const approvedBaseGil = achievementConfig.approvedBaseGil;
const configuredSerials = achievementConfig.achievements.map(({ key, serial }) => ({ key, serial }));
if (applyAchievementsFlag) {
  assert.ok(baseGilArg, '--apply-achievements requires --base-gil');
  // The checked-in configuration must attest to a reviewed base and its five slot assignments.
  assert.ok(approvedBaseGil, '--apply-achievements requires an approvedBaseGil mapping in platform/achievement-config.json');
  assert.deepEqual(approvedBaseGil.serials, configuredSerials, 'Approved achievement mapping does not match the configured slots');
}
const enableAchievements = !baseGilArg || applyAchievementsFlag;

const identified = profileFlag !== undefined;
const friendDuel = profileFlag === '--with-friend' || profileFlag === '--delivery';
assert.ok(!compareUiGilArg || (identified && !friendDuel), '--compare-ui-gil requires --solo');
const buildConfig = resolveTurtleBuildConfig({ friendDuel });

assert.equal(process.env.MILIASTRA_ALLOW_LIVE_WRITE, '0', 'Set MILIASTRA_ALLOW_LIVE_WRITE=0');
assert.ok(!fs.existsSync(output), 'Use a new Turtle package directory');

const project = fileURLToPath(new URL('../../', import.meta.url));
const toolchainLock = JSON.parse(fs.readFileSync(path.join(project, 'platform/toolchain-lock.json'), 'utf8'));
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
assert.equal(toolRevision, toolchainLock.mcp.commit, 'Use the pinned MCP revision from platform/toolchain-lock.json');

const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const defaultFixtureHash = 'b8aa63c8e6c5c24964784842329a37adeb60d50c2f56272f6cc512907baf3706';
const fixture = baseGilArg ? fs.realpathSync(baseGilArg) : path.join(checkout, 'tests/fixtures/editor-2026-10-26-shapes.gil');
const fixtureHash = sha256(fs.readFileSync(fixture));
if (!baseGilArg) assert.equal(fixtureHash, defaultFixtureHash);
if (applyAchievementsFlag) {
  assert.equal(fixtureHash, approvedBaseGil.sourceSha256, '--base-gil SHA-256 does not match the approved achievement mapping');
}

const lua54 = process.env.LUA54 || 'lua5.4';
const versions = [lua53, lua54].map(lua => execFileSync(lua, ['-E', '-v'], { encoding: 'utf8' }).trim());
assert.match(versions[0], /Lua 5\.3\./);
assert.match(versions[1], /Lua 5\.4\./);
const catalog = release && verifyReleaseCatalog(project, release.scope, lua53, lua54);

const loadTool = module => import(pathToFileURL(path.join(checkout, 'src', module)).href);
const [{ Service }, scene, { toolRegistry }, { fields, container, one }] = await Promise.all([
  loadTool('core.mjs'), loadTool('scene-save.mjs'), loadTool('tool-registry.mjs'), loadTool('scene/wire.mjs'),
]);
const priorUiMetrics = compareUiGilArg && countLayoutMetrics(
  scene.getClientUi({ mapPath: fs.realpathSync(compareUiGilArg), ui: turtleInterface }).interface,
);
const requireTool = createRequire(path.join(checkout, 'package.json'));
const parse = requireTool('luaparse').parse;
const ts = requireTool('typescript');
const readListCapacity = await gilListAudit(requireTool);
const loadInjector = name => import(pathToFileURL(requireTool.resolve(`genshin-ts/injector/${name}`)).href);
const [{ parseMessage }, { buildNodeGraphFieldIndex }, { loadGiaProto }] = await Promise.all(
  ['binary', 'node_graph', 'proto'].map(loadInjector),
);
const { nodeGraphMessage } = loadGiaProto();

const fixtureStageGuid = scene.listComponents({ mapPath: fixture, entity: 'stage' }).found.find(c => c.where === 'placed')?.guid;
assert.ok(Number.isSafeInteger(fixtureStageGuid), 'Expected fixture stage GUID');

const bundle = nativeTurtle(parse, { friendDuel, buildStartupLog });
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
const primaryControlCap = friendDuel ? WIDGET_BUDGET_CAP : SOLO_WIDGET_BUDGET_CAP;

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

const baseAchievementInspect = baseGilArg ? await call('scene_inspect_achievements') : undefined;
if (baseAchievementInspect) assert.equal(baseAchievementInspect.sourceSha256, fixtureHash);
if (applyAchievementsFlag) {
  assert.equal(baseAchievementInspect.editorVersion, 'CNRELWin7.2.0', 'Achievement binding requires CNRELWin7.2.0');
  assert.equal(baseAchievementInspect.levelIdentity, approvedBaseGil.levelIdentity, '--base-gil level identity does not match the approved achievement mapping');
}

function compareAchievementDomains(before, after) {
  const pinned = ({ mapPath, sourceSha256, levelIdentity }) => ({ mapPath, sourceSha256, levelIdentity });
  return service.compareAchievementRoundtrip({ candidate: pinned(before), readback: pinned(after) });
}

async function assertAchievementDomainUnchanged(before, after) {
  const { candidate, readback, levelIdentityChanged } = await compareAchievementDomains(before, after);
  assert.equal(levelIdentityChanged, false, 'Base GIL level identity changed during staging');
  assert.equal(readback.domainSha256, candidate.domainSha256, 'Base GIL achievement domain changed during staging');
}

const integers = names => names.map(name => ({ name, type: 'integer', value: 0 }));

if (!baseGilArg) {
  await stage('scene_remove_entities', { names: ['积木样本'] });
}
await stage('scene_set_player_count', buildConfig.players);

const graphNameMap = friendDuel ? turtleFriendGraphNames : turtleSoloGraphNames;
const ids = {};
for (const [key, name] of Object.entries(graphNameMap)) {
  ids[key] = (await stage('scene_add_graph', { name, attachTo: 'stage' })).graphId;
}

const online = turtleOnlineGraphs(lua53, lua54, parse, ids, {
  friendDuel,
  catalogProfile: 'release',
  buildStartupLog,
  enableAchievements,
  useAchievementBindings: applyAchievementsFlag,
});
assert.deepEqual(online.players, buildConfig.players);
if (catalog && friendDuel) {
  assert.ok(online.duelCatalog, 'friendDuel build must expose duelCatalog');
  assert.deepEqual(online.duelCatalog.battleIds, [...catalog.pets, ...catalog.tokens]);
  assert.equal(online.duelCatalog.pet.length, catalog.pets.length);
  assert.equal(online.duelCatalog.food.length, catalog.foods.length);
}

if (online.stageVariables.length > 0) {
  await stage('scene_add_components', { entity: 'stage', variables: integers(online.stageVariables) });
}
if (online.playerVariables.length > 0) {
  await stage('scene_add_components', { prefab: 'player', variables: integers(online.playerVariables) });
}
for (const [name, parameters] of Object.entries(online.signals)) {
  await stage('scene_add_signal', { name, parameters });
}

let achievementRegistration = baseGilArg
  ? 'disabled_for_base_gil'
  : 'graph_wired_pending_official_5slot_base_gil';
const boundSerials = enableAchievements ? configuredSerials : [];
let appliedAchievementInspect;
for (const { graphId, code } of online.graphs) assertAssemblySourceLimits(graphId, code, ts);
if (applyAchievementsFlag) {
  const preApplyInspect = await call('scene_inspect_achievements');
  await assertAchievementDomainUnchanged(baseAchievementInspect, preApplyInspect);
  const mapping = {
    sourceSha256: preApplyInspect.sourceSha256,
    levelIdentity: preApplyInspect.levelIdentity,
    configVersion: achievementConfig.configVersion,
    serials: boundSerials,
  };
  const definitions = achievementConfig.achievements.map(({ key, name, description, threshold }) => ({
    key, name, description, threshold,
  }));
  const appliedAch = await stage('scene_apply_achievements', {
    testCopyConfirmed: true,
    mapping,
    definitions,
  });
  appliedAchievementInspect = await call('scene_inspect_achievements');
  await stage('write_graphs', {
    graphs: online.graphs.map(({ graphId, code }) => ({ graphId, code })),
    achievementBindings: appliedAch.mapping,
  });
  achievementRegistration = 'native_registered_and_bound';
} else {
  await stage('write_graphs', { graphs: online.graphs.map(({ graphId, code }) => ({ graphId, code })) });
}

for (const s of allScriptSpecs) {
  await stage('scene_set_client_script', s);
}
const builtPrimary = await stage('scene_add_client_ui', {
  ...bundle.layout,
  script: { name: turtleScript, values: { seed: turtleSeed } },
  outputName: bundle.overlayLayout ? 'super-auto-pets-turtle-v3-primary' : 'super-auto-pets-turtle-v3',
});
assert.equal(builtPrimary.offPhoneCanvas, undefined, `Primary offPhoneCanvas detected: ${JSON.stringify(builtPrimary.offPhoneCanvas)}`);
const builtPrimaryCount = (builtPrimary.controls?.length ?? 0) + 1;
assert.equal(builtPrimaryCount, bundle.layoutMetrics.total, 'Primary build differs from the authored outline');
assert.ok(builtPrimaryCount <= primaryControlCap, `Primary built control count exceeds ${primaryControlCap} budget: ${builtPrimaryCount}`);

let builtOverlayCount = 0;
if (bundle.overlayLayout) {
  const builtOverlay = await stage('scene_add_client_ui', {
    ...bundle.overlayLayout,
    outputName: 'super-auto-pets-turtle-v3',
  });
  assert.equal(builtOverlay.offPhoneCanvas, undefined, `Overlay offPhoneCanvas detected: ${JSON.stringify(builtOverlay.offPhoneCanvas)}`);
  builtOverlayCount = (builtOverlay.controls?.length ?? 0) + 1;
  assert.equal(builtOverlayCount, bundle.overlayLayoutMetrics.total, 'Overlay build differs from the authored outline');
  assert.ok(builtOverlayCount <= OVERLAY_WIDGET_BUDGET_CAP, `Overlay built control count exceeds ${OVERLAY_WIDGET_BUDGET_CAP} budget: ${builtOverlayCount}`);
}
const builtTotalCount = builtPrimaryCount + builtOverlayCount;
assert.ok(builtTotalCount <= TOTAL_WIDGET_BUDGET_CAP, `Combined built control count exceeds ${TOTAL_WIDGET_BUDGET_CAP} budget: ${builtTotalCount}`);
const builtControlCount = builtPrimaryCount;

let achievementDefinitionReadback;
if (baseAchievementInspect) {
  const finalInspect = await call('scene_inspect_achievements');
  await assertAchievementDomainUnchanged(appliedAchievementInspect ?? baseAchievementInspect, finalInspect);
  if (applyAchievementsFlag) {
    const { ordinary } = await compareAchievementDomains(baseAchievementInspect, finalInspect);
    assert.deepEqual(ordinary.added, [], 'Unexpected ordinary achievement additions');
    assert.deepEqual(ordinary.removed, [], 'Unexpected ordinary achievement removals');
    assert.ok(ordinary.changed.every(serial => boundSerials.some(bound => bound.serial === serial)),
      'Unmapped ordinary achievement changed');
    const originalConfiguration = baseAchievementInspect.configuration;
    const expectedDefinitions = originalConfiguration.ordinary.map(row => {
      const definition = achievementConfig.achievements.find(entry => entry.serial === row.serial);
      if (!definition) return row;
      const { name, description, threshold } = definition;
      return { ...row, name, description, threshold };
    });
    assert.deepEqual(finalInspect.configuration, { ...originalConfiguration, ordinary: expectedDefinitions },
      'Final achievement configuration differs from the approved definition updates');
    achievementDefinitionReadback = ordinary;
  }
}

// Verify exact player count (1..1 vs 1..2) and same level/save GUID!
const { players } = scene.listRespawnPoints({ mapPath });
assert.deepEqual(players, buildConfig.players, `Expected players ${JSON.stringify(buildConfig.players)}, got ${JSON.stringify(players)}`);
const spawnPoints = scene.listPresetPoints({ mapPath }).points.filter(point => point.spawn);
assert.equal(spawnPoints.length, 1, 'Expected the fixture entry spawn point');
const registered = await call('scene_list_signals');
for (const [name, fieldsSpec] of Object.entries(online.signals)) {
  assert.ok(registered.signals.includes(name), `Missing registered signal ${name}`);
  assert.deepEqual(registered.parameters?.[name] ?? [], fieldsSpec, `Signal schema mismatch for ${name}`);
}
assert.deepEqual(
  registered.signals.filter(name => name.startsWith('AP_')).sort(),
  Object.keys(online.signals).sort(),
);
// Public 8-player online signals must NEVER exist in any build.
for (const signal of registered.signals) assert.doesNotMatch(signal, /^AP_(?:Room|Eight)/u);
if (!friendDuel) {
  assert.deepEqual(registered.signals.filter(name => name.startsWith('AP_')).sort(), Object.keys(turtleSoloSignals).sort());
  for (const signal of registered.signals) {
    assert.doesNotMatch(signal, /^AP_(?:Duel|GameLobby|GameChooseMode|AuthAction|SessionToken|MatchUpdate|Stage2)/u);
  }
}

const gilBytes = fs.readFileSync(mapPath);
const inspected = { bytes: gilBytes.length, sha256: sha256(gilBytes) };
assert.ok(inspected.bytes <= GIL_BUDGET_BYTES, `GIL exceeds ${GIL_BUDGET_BYTES / (1024 * 1024)}MiB budget (${inspected.bytes} B)`);

// Read the shipped graph sections after all UI and Lua writes.
const inspectedGraphs = service.inspectMap({ mapPath });
const listCapacity = readListCapacity(gilBytes);
assert.deepEqual(listCapacity.map(g => g.id).sort(), Object.values(ids).sort());
const graphs = Object.values(ids).map(id => inspectedGraphs.graphs.find(g => g.id === id));
assert.equal(inspectedGraphs.graphs.length, graphs.length);
assert.deepEqual(graphs.map(g => g.name).sort(), buildConfig.graphs, 'Compiled graph names must match compile-time switch');
assert.ok(graphs.every(g => g && g.nodeCount > 0 && g.nodeCount < 3000 && g.editorCount < 3000),
  `Graph node budget check failed: ${JSON.stringify(graphs)}`);
for (const [key, name, role] of online.signalLinks) {
  const graph = graphs.find(entry => entry.id === ids[key]);
  assert.ok(graph.signalReferences.some(ref => ref.name === name && ref.role === role),
    `Missing signal link ${key}:${role}:${name}`);
}
for (const graph of graphs) {
  for (const ref of graph.signalReferences) {
    assert.doesNotMatch(ref.name, /^AP_(?:Room|Eight)/u, `Unexpected public 8p signal in ${graph.name}: ${ref.name}`);
    if (!friendDuel) {
      assert.doesNotMatch(ref.name, /^AP_Duel/u, `Unexpected duel signal in solo build ${graph.name}: ${ref.name}`);
    }
  }
}

const attached = scene.listComponents({ mapPath, entity: 'stage' }).found.find(c => c.where === 'placed');
assert.equal(attached.guid, fixtureStageGuid, 'Stage/level GUID must stay identical across 1..1 and 1..2 builds');
assert.deepEqual([...attached.graphs].sort(), Object.values(ids).sort());
const variableTypes = names => names.map(name => ({ name, type: 'integer' }));
assert.deepEqual(attached.variables, variableTypes(online.stageVariables));
const playerComponents = scene.listComponents({ mapPath, prefab: 'player' }).found;
const playerPrefabs = playerComponents.filter(c => c.where === 'prefab');
assert.equal(playerPrefabs.length, 1);
const playerSlots = playerComponents.filter(c => c.where === 'placed' && c.guid !== playerPrefabs[0].prefabId);
assert.equal(playerSlots.length, 8);
for (const player of playerComponents) assert.deepEqual(player.variables, variableTypes(online.playerVariables));

const payload = container(gilBytes);
const graphFields = [];
parseMessage(payload, 0, payload.length, 0, 0, 0, 0, 0, 0, 0, graphFields);
const graphIndex = buildNodeGraphFieldIndex(payload, graphFields);
const decodedGraphs = new Map(Object.entries(ids).map(([key, id]) => {
  const [{ field }] = graphIndex.get(id);
  return [key, nodeGraphMessage.decode(payload.subarray(field.dataStart, field.dataEnd)).nodes];
}));
if (!friendDuel) {
  for (const nodes of decodedGraphs.values()) {
    assert.ok(nodes.every(node => node.genericId?.nodeId !== 384 && node.concreteId?.nodeId !== 384),
      'A native UI activation probe leaked into the formal solo graph');
  }
}
const lobbyNodes = decodedGraphs.get('lobby');
const lobbyNodesByIndex = new Map(lobbyNodes.map(node => [node.nodeIndex, node]));
const inPin = (node, index) => node.pins.find(pin => pin.i1?.kind === 3 && pin.i1.index === index);
if (identified) {
  assert.equal(lobbyNodes.filter(node => node.genericId?.nodeId === 1 && inPin(node, 0)?.value?.bString?.val === buildStartupLog).length,
    1, 'Expected one build-identity print in the native startup graph');
}

const signalDefinition = new Map(fields(one(payload, 10)).filter(f => f.id === 2)
  .flatMap(group => fields(group.data).filter(f => f.id === 1).map(({ data }) =>
    [Number(one(one(one(data, 4), 1), 5, 0)), data])));
const getSignal = name => inspectedGraphs.signals.find(signal => signal.name === name);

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
const uplinkTargets = friendDuel
  ? { AP_GameChooseMode: 'lobby', AP_AudioBgm: 'lobby', AP_StageExit: 'lobby', AP_AchievementUnlock: 'lobby', AP_DuelRequest: 'duel' }
  : { AP_AudioBgm: 'lobby', AP_StageExit: 'lobby', AP_AchievementUnlock: 'lobby' };
for (const [name, key] of Object.entries(uplinkTargets)) {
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

// Only the lobby may carry achievement nodes when explicitly bound.
if (baseGilArg) {
  for (const [key, nodes] of decodedGraphs) {
    if (applyAchievementsFlag && key === 'lobby') continue;
    assert.ok(nodes.every(node => !achievementNodeIds.includes(node.genericId?.nodeId)),
      `Unexpected native achievement node in ${key}`);
  }
}
// Validate queryIfAchievementIsCompleted (644) and setAchievementProgressTally (645) counts and serials.
const expectedAchPerSerial = friendDuel ? 2 : 1;
const queryAchNodes = lobbyNodes.filter(node => node.genericId?.nodeId === 644);
const setAchNodes = lobbyNodes.filter(node => node.genericId?.nodeId === 645);
assert.equal(queryAchNodes.length, boundSerials.length * expectedAchPerSerial,
  `Expected ${boundSerials.length * expectedAchPerSerial} queryIfAchievementIsCompleted (644) nodes, got ${queryAchNodes.length}`);
assert.equal(setAchNodes.length, boundSerials.length * expectedAchPerSerial,
  `Expected ${boundSerials.length * expectedAchPerSerial} setAchievementProgressTally (645) nodes, got ${setAchNodes.length}`);
const readAchSerials = list => list.map(node => Number(inPin(node, 1)?.value?.bInt?.val)).sort((a, b) => a - b);
const expectedAchSerialList = boundSerials.flatMap(({ serial }) =>
  Array.from({ length: expectedAchPerSerial }, () => serial)).sort((a, b) => a - b);
assert.deepEqual(readAchSerials(queryAchNodes), expectedAchSerialList, 'queryIfAchievementIsCompleted serial mismatch');
assert.deepEqual(readAchSerials(setAchNodes), expectedAchSerialList, 'setAchievementProgressTally serial mismatch');
let achievementRouteReadback;
if (applyAchievementsFlag) {
  const routes = (friendDuel ? ['AP_AchievementUnlock', 'AP_AuthAction'] : ['AP_AchievementUnlock']).map(name => {
    const monitorId = getSignal(name).nodeIds.monitor.nodeId;
    const pins = readDefinitionPins(monitorId, 103, 3);
    const slotPin = pins.find(pin => pin.name === (name === 'AP_AuthAction' ? 'p1' : 'slotIndex')).index;
    const kindPin = name === 'AP_AuthAction' ? pins.find(pin => pin.name === 'kind').index : undefined;
    return { name, monitorId, slotPin, kindPin };
  });
  const [{ field }] = graphIndex.get(ids.lobby);
  const concreteIds = new Map();
  for (const { id, data } of fields(payload.subarray(field.dataStart, field.dataEnd))) {
    if (id !== 3) continue;
    const concrete = one(data, 3);
    if (concrete) concreteIds.set(Number(one(data, 1, 0)), Number(one(concrete, 5, 0)));
  }
  achievementRouteReadback = verifyAchievementReadback(lobbyNodes, achievementConfig.achievements, routes, concreteIds);
}
const achievementNodeSummary = {
  registration: achievementRegistration,
  queryNodeId: 644,
  setNodeId: 645,
  queryNodeCount: queryAchNodes.length,
  setNodeCount: setAchNodes.length,
  boundSerials,
  ...(applyAchievementsFlag && { routes: achievementRouteReadback, definitions: achievementDefinitionReadback }),
};

let lobbyPins = { uplink };
if (friendDuel) {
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
  lobbyPins = { uplink, reply: { nodes: replyNodes.map(node => node.nodeIndex), pins: replyPins }, serverTrace };
}

const { scripts } = await call('scene_list_client_scripts', { includeSource: true });
const expectedScriptNames = allScriptSpecs.map(s => s.name);
assert.deepEqual(scripts.map(({ name }) => name), expectedScriptNames);
for (const spec of allScriptSpecs) {
  const found = scripts.find(s => s.name === spec.name);
  assert.equal(found?.source, spec.source, `GIL readback mismatch for ${spec.name}`);
}
// Verify compiled Lua scripts never reference stripped signals.
for (const { name, source } of scripts) {
  assert.doesNotMatch(source, /AP_Room(?:View|Battle|Replay|Request)/u, `Public 8p signal leaked in ${name}`);
  if (!friendDuel) {
    assert.doesNotMatch(source, /AP_Duel|AP_GameLobby|AP_GameChooseMode|AP_AuthAction|AP_SessionToken|turtle_online_bridge|turtle_ui_online/u,
      `Friend duel/bridge code leaked in solo build ${name}`);
  }
}
if (!friendDuel) assertSoloNativeScripts(scripts);
if (identified) {
  assert.ok(scripts.find(s => s.name === turtleScript).source.includes(buildStartupLog), 'Client build identity missing');
}

const primaryReadback = await call('scene_get_client_ui', { ui: turtleInterface });
const { interface: ui, ids: controlIds } = primaryReadback;
assert.equal(Object.keys(controlIds).length - 1, builtPrimaryCount, 'Primary GIL readback control count mismatch');
const modeHits = friendDuel
  ? Object.keys(controlIds).filter(name => /^Stage\/LobbyFront\/Btn(?:Arena|Duel|Room)Hit$/u.test(name)).sort()
  : verifySoloUiControls(primaryReadback, bundle.projection);
assert.deepEqual(modeHits, buildConfig.lobbyModeHits, 'Lobby mode hit controls must match compile-time friendDuel switch');
assert.deepEqual(ui.scripts, [{ name: turtleScript, values: { seed: turtleSeed } }]);
for (const f of ['showCursor', 'blockCursor', 'blockKeys']) {
  assert.equal(Boolean(ui[f]), Boolean(bundle.layout[f]), `primary.${f}`);
}
const interfaceInventory = await call('scene_list_interface');
const petpediaTabs = ['All', 'Foods', 'Perks', 'Pets', 'Rare', 'Tokens'];
let uiTopology;
if (friendDuel) {
  assert.deepEqual(interfaceInventory.clientInterfaces.map(({ name }) => name).sort(), [turtleInterface, turtleOverlayInterface].sort());
  const { interface: overlayUi, ids: overlayIds } = await call('scene_get_client_ui', { ui: turtleOverlayInterface });
  assert.equal(Object.keys(overlayIds).length - 1, builtOverlayCount, 'Overlay GIL readback control count mismatch');
  const tabs = Object.keys(overlayIds).filter(name => /^Stage2\/PetpediaFront\/CodexTabs\/Tab\w+Hit$/u.test(name)).sort();
  assert.deepEqual(tabs, petpediaTabs.map(tab => `Stage2/PetpediaFront/CodexTabs/Tab${tab}Hit`));
  assert.deepEqual(overlayUi.scripts ?? [], [], 'AutoPetsTurtleV3Overlay must be scriptless (0 scripts)');
  for (const f of ['showCursor', 'blockCursor', 'blockKeys']) {
    assert.equal(Boolean(overlayUi[f]), Boolean(bundle.overlayLayout[f]), `overlay.${f}`);
  }
} else {
  const verified = verifySoloUiTopology(interfaceInventory, primaryReadback);
  assert.equal(verified.total, builtPrimaryCount, 'Single-root readback does not match the assembled control count');
  assert.equal(verified.maxChildren, bundle.maxChildren, 'Single-root readback does not match the authored child count');
  if (priorUiMetrics) {
    console.log(`Solo GIL UI readback: widgets ${priorUiMetrics.total} -> ${verified.total}, max direct children ${priorUiMetrics.maxChildren} -> ${verified.maxChildren}`);
  }
  uiTopology = verified.topology;
  verifySoloUiWire(gilBytes, { container, fields, one }, uiTopology);
}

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
assert(client_pkg.friend_duel == ${friendDuel ? 'true' : 'false'}, "friend_duel flag mismatch")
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
assert(type(client_pkg.ui_shop.ingest_feedback) == "function" and client_pkg.ui_shop.has_active_juice() == false)

if client_pkg.friend_duel then
    assert(type(client_pkg.online_bridge) == "table" and type(client_pkg.online_bridge.new) == "function")
    assert(type(client_pkg.ui_online) == "table" and type(client_pkg.ui_online.create) == "function")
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
    handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 0, 0, wires[3], 2, 0, 4, math.maxinteger, 0, 0, 0})
    assert(not bridge.lobby_state().synced and bridge.mode() == nil)
    handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 0, 0, wires[3], 2, 0, 4, 0, 0, 0, 0})
    assert(bridge.lobby_state().synced and bridge.lobby_state().present == 2)
    bridge.detach()
    print = saved_print
    local client_trace = table.concat(logs, " ")
    assert(client_trace:find("CLIENT_SEND requestId=1 mode=0 fill=false", 1, true))
    assert(client_trace:find("CLIENT_SEND_RESULT requestId=1 status=invoked", 1, true))
    assert(client_trace:find("CLIENT_RECEIVE requestId=1 mode=0 present=2", 1, true))
    assert(client_trace:find("CLIENT_RECEIVE_RESULT requestId=1 status=invalid_state synced=false", 1, true))
    assert(client_trace:find("CLIENT_RECEIVE_RESULT requestId=1 status=accepted synced=true", 1, true))
else
    assert(client_pkg.online_bridge == nil, "online_bridge must be stripped when friend_duel=false")
    assert(client_pkg.ui_online == nil, "ui_online must be stripped when friend_duel=false")
end

local catalog = client_pkg.load("autopets.turtle.catalog")
local art_turtle = client_pkg.load("autopets.art_turtle")
local engine = client_pkg.load("autopets.turtle.engine")
local shop = client_pkg.load("autopets.turtle.shop")
local bot = client_pkg.load("autopets.turtle.bot")
local turtle_run = client_pkg.load("autopets.turtle.run")
local multiplayer = client_pkg.load("autopets.turtle.multiplayer")
local juice = client_pkg.load("autopets.juice")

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

local petpedia = client_pkg.load("turtle_petpedia")
local index = petpedia.build_index(catalog, art_turtle, false)
local listed, count, page = {}, 0, 1
repeat
    local list = petpedia.list({page = page}, index)
    for _, entry in ipairs(list.items) do
        local key = entry.kind .. ":" .. entry.id
        assert(not listed[key] and entry.art_layer_count > 0, "missing or duplicate Petpedia entry: " .. key)
        local tip = petpedia.build_tooltip({kind = "petpedia", id = entry.id, entry_kind = entry.kind}, catalog, art_turtle, index)
        assert(tip and tip.id == entry.id and tip.entry_kind == entry.kind and tip.active_desc == entry.desc[1], key)
        listed[key], count = true, count + 1
    end
    page = list.has_next and page + 1 or nil
until not page
assert(count == 106 and index.counts.all == 106, "Petpedia must list all 106 local entries")
local cricket = assert(petpedia.get("cricket", "pet", index))
for level = 1, 3 do
    local summon = assert(petpedia.build_preview(cricket, level, nil, nil, index))
    assert(summon.id == "zombie_cricket" and summon.attack == level and summon.health == level)
end
local equipped = assert(petpedia.build_tooltip({kind = "team", unit = {id = "ant", level = 3, xp = 5,
    attack = 8, health = 7, perk = "garlic"}}, catalog, art_turtle, index))
assert(equipped.perk and equipped.perk.id == "garlic" and equipped.preview and equipped.preview.id == "garlic")
assert(client_pkg.engine.has("autopets.release_data") == client_pkg.friend_duel)
assert(client_pkg.engine.has("autopets.animal_ability") == client_pkg.friend_duel)
assert((petpedia.get("reed_turtle", "pet", index) ~= nil) == client_pkg.friend_duel)

-- Smoke test unified client_state across Arena + Solo 1+7 AI Room + full 106-entry Petpedia
local c = client_pkg.create_client({seed = ${turtleSeed}, friend_duel = client_pkg.friend_duel})
local lobby_modes = c.view_model().lobby.modes
if client_pkg.friend_duel then
    assert(#lobby_modes == 3, "friend_duel=true must expose 3 modes")
else
    assert(#lobby_modes == 2, "friend_duel=false must expose 2 solo modes")
    assert(not c.start_mode("friend_duel"), "friend_duel must be rejected when friend_duel=false")
end
assert(not c.start_mode("room"), "legacy public 8p online mode 'room' must be rejected")
assert(c.start_mode("solo_room"))
assert(c.view_model().mode == "solo_room" and c.view_model().hud.authority == "local_solo_room")
assert(#c.view_model().standings == 8)
assert(c.buy_pet(1))
assert(c.submit_turn())
assert(not c.view_model().waiting_opponent, "solo_room must start battle immediately with zero countdown")
local bvm = c.view_model().battle
assert(bvm.active and bvm.total_commits >= 2)
assert(c.skip_battle())
assert(c.view_model().screen == "settlement" and #c.view_model().settlement.standings == 8)
assert(c.open_petpedia({category = "pets", page_size = 6, page = 1}))
assert(c.view_model().petpedia.counts.all == 106, "Petpedia must always have full 106 Turtle catalog entries")

-- Smoke test pure-Lua achievements tracker & tiered exit qualification
local emitted_ach = {}
local ach = client_pkg.achievements.new({emit = function(slot) emitted_ach[#emitted_ach + 1] = slot end})
assert(#ach.evaluate_vm(c.view_model()) == 0, "Petpedia screen must never unlock achievements")
assert(c.close_petpedia())
assert(#ach.evaluate_vm(c.view_model()) == 1 and emitted_ach[1] == 1, "first_clash must unlock after real solo_room battle")
assert(#ach.evaluate_vm(c.view_model()) == 0, "first_clash must dedupe within session")
local eq = c.exit_qualification()
assert(eq.qualified == true and eq.early_exit == false and eq.outcome_code == 0, "completed 1 battle qualifies voluntary exit without forging Victory")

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
    "TURTLE_READBACK_OK friendDuel=%s modules=%d client=%d pets=%d rare=%d tokens=%d foods=%d perks=%d art=%d outcome=%s events=%d endMs=%d",
    tostring(client_pkg.friend_duel), #expected_modules, #expected_client, counts.regular_pets, counts.rare_pets, counts.tokens,
    counts.regular_foods + counts.generated_foods, counts.perks, art_counts.total,
    tostring(snap.battle.outcome), #snap.battle.events, math.floor(plan.endMs)
))
`;

const readbackScript = path.join(workspace, 'verify-turtle-readback.lua');
fs.writeFileSync(readbackScript, verifyLua);

const run53 = execFileSync(lua53, ['-E', readbackScript], { cwd: workspace, encoding: 'utf8', timeout: 30_000 }).trim();
const run54 = execFileSync(lua54, ['-E', readbackScript], { cwd: workspace, encoding: 'utf8', timeout: 30_000 }).trim();
assert.equal(run53, run54, `Lua 5.3 and Lua 5.4 readback diverged:\n5.3: ${run53}\n5.4: ${run54}`);
assert.match(run53, new RegExp(`^TURTLE_READBACK_OK friendDuel=${friendDuel} modules=${turtleModules.length} client=${bundle.clientModules.length} pets=60 rare=1 tokens=7 foods=27 perks=11 art=106 `));

let runtimeReadback;
const scriptHashes = uiTopology && Object.fromEntries(scripts.map(({ name, source }) => [name, sha256(source)]));
if (uiTopology && identified) {
  const payloadPath = path.join(workspace, 'ui-runtime-readback.json');
  const runner = fileURLToPath(new URL('./run-turtle-runtime.mjs', import.meta.url));
  const evidencePrefix = 'SAP_RUNTIME_READBACK=';
  fs.writeFileSync(payloadPath, JSON.stringify({
    ui,
    scripts: scripts.map(({ name, source }) => ({ name, source })),
    uiTopology,
  }));
  const [lua53Receipt, lua54Receipt] = [lua53, lua54].map((runtime, index) => {
    const log = execFileSync(process.execPath, [runner, runtime, '--gil-readback', payloadPath, '--flows'], {
      cwd: workspace, encoding: 'utf8', timeout: 90_000,
    });
    fs.writeFileSync(path.join(workspace, `ui-runtime-readback-${index ? '54' : '53'}.log`), log);
    const markers = log.split('\n').filter(line => line.startsWith(evidencePrefix));
    assert.equal(markers.length, 1, 'Actual GIL entry must emit one strict Host readback receipt');
    const receipt = JSON.parse(markers[0].slice(evidencePrefix.length));
    assert.equal(receipt.schema, 1);
    assert.equal(receipt.runtime, index ? 'Lua 5.4' : 'Lua 5.3');
    assert.equal(receipt.entry, turtleScript);
    assert.equal(receipt.rootCount, 1);
    assert.equal(receipt.crossRootCalls, 0);
    assert.equal(receipt.auxiliaryMounts, 0);
    assert.equal(receipt.buildStartup, buildStartupLog, 'Actual GIL entry did not execute this build identity');
    assert.deepEqual(receipt.sourceHashes, scriptHashes, 'Actual GIL entry did not load the extracted script chunks');
    assert.deepEqual([...receipt.flowModes].sort(), ['arena', 'solo_room']);
    return receipt;
  });
  const { runtime: _lua53, ...observed53 } = lua53Receipt;
  const { runtime: _lua54, ...observed54 } = lua54Receipt;
  assert.deepEqual(observed53, observed54, 'Actual GIL entry flow diverged across Lua versions');
  runtimeReadback = {
    source: 'gil_readback', entry: turtleScript, uiTopology, lua53: lua53Receipt, lua54: lua54Receipt,
  };
}

assert.equal(sha256(fs.readFileSync(fixture)), fixtureHash);
assert.equal(sha256(fs.readFileSync(input)), fixtureHash);

const installFilename = identified ? formalDeliveryFilename({ gameVersion: release.scope.gameVersion, sourceRevision, buildId }) : undefined;
const gil = identified ? 'super-auto-pets.gil' : 'super-auto-pets-turtle-v3.gil';
const hash = sha256(fs.readFileSync(mapPath));
assert.equal(inspected.sha256, hash);

fs.mkdirSync(output, { recursive: true });
fs.copyFileSync(mapPath, path.join(output, gil), fs.constants.COPYFILE_EXCL);
fs.copyFileSync(path.join(checkout, 'LICENSE'), path.join(output, 'MCP-FIXTURE-LICENSE.txt'));
const build = {
  ...design,
  buildProfile: identified ? buildConfig.buildProfile : 'turtle-v4-golden',
  friendDuel,
  stageGuid: attached.guid,
  gameVersion: release?.scope.gameVersion ?? 'turtle-v4-candidate',
  candidateId: buildId ?? `turtle-v4-native-p0-${sourceRevision.slice(0, 12)}`,
  ...(identified && {
    buildId,
    modes: buildConfig.modes,
    catalog,
    releaseScopeSha256: release.releaseScopeSha256,
    deliveryFilename: installFilename,
    sourceTree,
    modeHits,
    source_sha: sourceRevision,
  }),
  achievementRegistration,
  achievementNodes: achievementNodeSummary,
  sourceRevision,
  toolRevision,
  fixtureHash,
  lua: versions,
  node: process.version,
  sha256: hash,
  bytes: inspected.bytes,
  controlCount: builtControlCount,
  overlayControlCount: builtOverlayCount,
  totalControlCount: builtTotalCount,
  maxChildren: bundle.maxChildren,
  primaryMaxChildren: bundle.layoutMetrics.maxChildren,
  overlayMaxChildren: bundle.overlayLayoutMetrics.maxChildren,
  ...(uiTopology && { uiTopology, scriptHashes }),
  ...(runtimeReadback && { runtimeReadback }),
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
  lobbyPins,
  modules: turtleModules,
  clientModules: bundle.clientModules,
  readback: run53,
};
if (identified) checkTurtleDelivery(project, build);
const buildJson = JSON.stringify(build, null, 2) + '\n';
fs.writeFileSync(path.join(output, 'BUILD.json'), buildJson);
const files = [gil, 'BUILD.json', 'MCP-FIXTURE-LICENSE.txt'];
if (identified) {
  fs.copyFileSync(new URL('../../platform/GAME.md', import.meta.url), path.join(output, 'README.md'));
  fs.writeFileSync(path.join(output, 'ACCEPTANCE.json'), JSON.stringify(initialAcceptance(build, buildJson, release.scope), null, 2) + '\n');
  files.push('README.md', 'ACCEPTANCE.json');
  console.log(buildStartupLog);
}
fs.writeFileSync(path.join(output, 'SHA256SUMS'),
  files.map(file => `${sha256(fs.readFileSync(path.join(output, file)))}  ${file}`).join('\n') + '\n');

console.log(`Turtle v4 GIL: ${path.join(output, gil)} (${hash})`);
console.log(`Config: friendDuel=${friendDuel}, players=${players.min}..${players.max}, stageGuid=${attached.guid}, modes=${buildConfig.modes.join(',')}`);
console.log(`Achievements: ${achievementRegistration} (query644=${queryAchNodes.length}, set645=${setAchNodes.length}, serials=${boundSerials.map(s => s.serial).join(',')})`);
const controlSummary = friendDuel
  ? `G1=${builtPrimaryCount}/${primaryControlCap}, G2=${builtOverlayCount}/${OVERLAY_WIDGET_BUDGET_CAP}, Total=${builtTotalCount}/${TOTAL_WIDGET_BUDGET_CAP}`
  : `single root=${builtPrimaryCount}/${primaryControlCap}`;
console.log(`Controls: ${controlSummary}, maxChildren=${bundle.maxChildren}/${MAX_DIRECT_CHILDREN}, GIL=${(inspected.bytes / 1024).toFixed(1)}KB`);
console.log(`Graphs (${graphs.length}):`, graphs.map(g => `${g.name}=${g.nodeCount}n/${g.editorCount}w`).join(', '));
console.log(`Signals (${Object.keys(online.signals).length}): ${Object.keys(online.signals).sort().join(', ')}`);
console.log(`Scripts (${totalLuaBytes} B):`, scriptSizes);
console.log(run53);
