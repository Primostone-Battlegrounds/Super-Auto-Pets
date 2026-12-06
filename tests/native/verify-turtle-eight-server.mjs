import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { turtleOnlineGraphs, turtleRoomGraphNames, turtleStageVariables } from '../../platform/turtle_online_graphs.mjs';
import { assertAssemblySourceLimits, gilListAudit } from './gil-list-limits.mjs';

const [checkoutArg, scratch, lua53, output, ...extra] = process.argv.slice(2);
assert.ok(!extra.length && checkoutArg && scratch && lua53 && output,
  'Usage: node tests/native/verify-turtle-eight-server.mjs <MCP checkout> <scratch> <Lua 5.3> <new server artifact dir>');
assert.equal(process.env.MILIASTRA_ALLOW_LIVE_WRITE, '0', 'Set MILIASTRA_ALLOW_LIVE_WRITE=0');
assert.ok(!fs.existsSync(output), 'Use a new server artifact directory');

const project = fileURLToPath(new URL('../../', import.meta.url));
const checkout = fs.realpathSync(checkoutArg);
const revision = directory => execFileSync('git', ['-C', directory, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
const toolRevision = revision(checkout);
assert.equal(toolRevision, '59c576e41632a6bf6781bbca83a676d0da0374ec', 'Use the pinned MCP revision');
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const fixtureHash = 'b8aa63c8e6c5c24964784842329a37adeb60d50c2f56272f6cc512907baf3706';
const fixture = fs.readFileSync(path.join(checkout, 'tests/fixtures/editor-2026-10-26-shapes.gil'));
assert.equal(sha256(fixture), fixtureHash);

const lua54 = process.env.LUA54 || 'lua5.4';
const versions = [lua53, lua54].map(lua => execFileSync(lua, ['-E', '-v'], { encoding: 'utf8' }).trim());
assert.match(versions[0], /^Lua 5\.3\./);
assert.match(versions[1], /^Lua 5\.4\./);

const loadTool = file => import(pathToFileURL(path.join(checkout, 'src', file)).href);
const [{ Service }, scene, { toolRegistry }] = await Promise.all([
  loadTool('core.mjs'), loadTool('scene-save.mjs'), loadTool('tool-registry.mjs'),
]);
const requireTool = createRequire(path.join(checkout, 'package.json'));
const { parse } = requireTool('luaparse');
const ts = requireTool('typescript');
const readListCapacity = await gilListAudit(requireTool);

fs.mkdirSync(scratch, { recursive: true });
const workspace = fs.mkdtempSync(path.join(fs.realpathSync(scratch), 'auto-pets-turtle-eight-server-'));
const input = path.join(workspace, 'input.gil');
fs.writeFileSync(input, fixture, { flag: 'wx' });
const service = new Service({ workspace, saveRoots: [], allowLive: false });
assert.equal(service.capabilities().liveWriteEnabled, false);
assert.deepEqual(service.capabilities().saveRoots, []);
const tools = toolRegistry(service);
let mapPath = input;
function call(name, args = {}) {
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
for (const [key, name] of Object.entries(turtleRoomGraphNames)) {
  ids[key] = (await stage('scene_add_graph', { name, attachTo: 'stage' })).graphId;
}
const online = turtleOnlineGraphs(lua53, lua54, parse, ids, { includeDuel: false });
await stage('scene_add_components', { prefab: 'player', variables: integers(online.playerVariables) });
for (const [name, parameters] of Object.entries(online.signals)) {
  await stage('scene_add_signal', { name, parameters });
}
const graphSources = online.graphs.map(({ graphId, code }) => ({ graphId, code }));
for (const { graphId, code } of graphSources) assertAssemblySourceLimits(graphId, code, ts);
await stage('write_graphs', { graphs: graphSources });

const players = scene.listRespawnPoints({ mapPath }).players;
assert.deepEqual(players, { min: 1, max: 8 });
const { signals, parameters } = await call('scene_list_signals');
assert.deepEqual(signals.filter(name => name.startsWith('AP_')).sort(), Object.keys(online.signals).sort());
for (const [name, fields] of Object.entries(online.signals)) {
  assert.deepEqual(parameters[name] ?? [], fields, `Signal schema mismatch for ${name}`);
}
const { scripts } = await call('scene_list_client_scripts');
assert.deepEqual(scripts, []);
const bytes = fs.readFileSync(mapPath);
assert.ok(bytes.length <= 4 * 1024 * 1024, 'GIL exceeds 4MB budget');
const { graphs, sha256: inspectedHash } = service.inspectMap({ mapPath });
const expectedIds = Object.values(ids).sort();
assert.deepEqual(graphs.map(graph => graph.id).sort(), expectedIds);
assert.deepEqual(graphs.map(graph => graph.name).sort(),
  Object.values(turtleRoomGraphNames).map(name => `_GSTS_${name}`).sort());
assert.ok(graphs.every(graph => graph.nodeCount > 0 && graph.nodeCount < 3000 && graph.editorCount < 3000));
for (const [key, name, role] of online.signalLinks) {
  const graph = graphs.find(graph => graph.id === ids[key]);
  assert.ok(graph.signalReferences.some(reference => reference.name === name && reference.role === role),
    `Missing signal link ${key}:${role}:${name}`);
}
const attached = scene.listComponents({ mapPath, entity: 'stage' }).found.find(component => component.where === 'placed');
assert.deepEqual([...attached.graphs].sort(), expectedIds);
const variableTypes = names => names.map(name => ({ name, type: 'integer' }));
assert.deepEqual(attached.variables, variableTypes(online.stageVariables));
const playerComponents = scene.listComponents({ mapPath, prefab: 'player' }).found;
assert.ok(playerComponents.length > 0, 'Expected player components');
for (const player of playerComponents) assert.deepEqual(player.variables, variableTypes(online.playerVariables));
const listCapacity = readListCapacity(bytes);
assert.deepEqual(listCapacity.map(graph => graph.id).sort(), expectedIds);
assert.equal(sha256(bytes), inspectedHash);
assert.equal(sha256(fs.readFileSync(input)), fixtureHash);

const gil = 'super-auto-pets-turtle-eight-server.gil';
const evidence = {
  sourceRevision: revision(project), toolRevision, fixtureHash, sha256: inspectedHash,
  node: process.version, lua: versions, players, graphs, listCapacity,
  signals: online.signals, stageVariables: online.stageVariables, playerVariables: online.playerVariables,
};
fs.mkdirSync(output, { recursive: true });
fs.writeFileSync(path.join(output, gil), bytes, { flag: 'wx' });
fs.writeFileSync(path.join(output, 'SERVER.json'), JSON.stringify(evidence, null, 2) + '\n', { flag: 'wx' });
fs.copyFileSync(path.join(checkout, 'LICENSE'), path.join(output, 'MCP-FIXTURE-LICENSE.txt'), fs.constants.COPYFILE_EXCL);
console.log(`Eight-player server GIL: ${path.join(output, gil)} (${inspectedHash})`);
for (const graph of graphs) console.log(`${graph.name}: ${graph.nodeCount} nodes, ${graph.editorCount} weighted`);
