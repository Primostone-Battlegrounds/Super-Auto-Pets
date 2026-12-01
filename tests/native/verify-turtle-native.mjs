import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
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
import { assertAssemblySourceLimits, gilListAudit } from './gil-list-limits.mjs';

const [checkoutArg, scratch, lua53, output, ...extra] = process.argv.slice(2);
assert.ok(!extra.length && checkoutArg && scratch && lua53 && output,
  'Usage: node tests/native/verify-turtle-native.mjs <MCP checkout> <scratch> <Lua 5.3> <new Turtle package dir>');
assert.equal(process.env.MILIASTRA_ALLOW_LIVE_WRITE, '0', 'Set MILIASTRA_ALLOW_LIVE_WRITE=0');
assert.ok(!fs.existsSync(output), 'Use a new Turtle package directory');

const project = fileURLToPath(new URL('../../', import.meta.url));
const git = (directory, args) => execFileSync('git', ['-C', directory, ...args], { encoding: 'utf8' }).trim();
const sourceRevision = git(project, ['rev-parse', 'HEAD']);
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

const loadTool = module => import(pathToFileURL(path.join(checkout, 'src', module)).href);
const [{ Service }, scene, { toolRegistry }] = await Promise.all([
  loadTool('core.mjs'), loadTool('scene-save.mjs'), loadTool('tool-registry.mjs'),
]);
const requireTool = createRequire(path.join(checkout, 'package.json'));
const parse = requireTool('luaparse').parse;
const ts = requireTool('typescript');
const readListCapacity = await gilListAudit(requireTool);

const bundle = nativeTurtle(parse);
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
assert.ok(bundle.layoutMetrics.total <= 850, `Control count exceeds 850 budget (${bundle.layoutMetrics.total})`);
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
for (const [key, name] of Object.entries(turtleGraphNames)) {
  ids[key] = (await stage('scene_add_graph', { name, attachTo: 'stage' })).graphId;
}
const online = turtleOnlineGraphs(lua53, lua54, parse, ids, { includeDuel: true, catalogProfile: 'release' });
await stage('scene_add_components', { prefab: 'player', variables: integers(online.playerVariables) });
for (const [name, parameters] of Object.entries(online.signals)) {
  await stage('scene_add_signal', { name, parameters });
}
for (const { graphId, code } of online.graphs) assertAssemblySourceLimits(graphId, code, ts);
await stage('write_graphs', { graphs: online.graphs.map(({ graphId, code }) => ({ graphId, code })) });

// Inspect compiled server node graphs & GIL list capacities (<= 100) right after write_graphs,
// before adding the 849-control client UI tree (which does not mutate section-10 server graphs).
const graphStageBytes = fs.readFileSync(mapPath);
const inspectedGraphs = service.inspectMap({ mapPath });
const listCapacity = readListCapacity(graphStageBytes);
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
assert.ok(builtControlCount <= 850, `Built control count exceeds 850: ${builtControlCount}`);

const { players } = scene.listRespawnPoints({ mapPath });
assert.deepEqual(players, { min: 1, max: 8 });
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

const attached = scene.listComponents({ mapPath, entity: 'stage' }).found.find(c => c.where === 'placed');
assert.deepEqual([...attached.graphs].sort(), Object.values(ids).sort());

const { scripts } = await call('scene_list_client_scripts', { includeSource: true });
const expectedScriptNames = allScriptSpecs.map(s => s.name);
assert.deepEqual(scripts.map(({ name }) => name), expectedScriptNames);
for (const spec of allScriptSpecs) {
  const found = scripts.find(s => s.name === spec.name);
  assert.equal(found?.source, spec.source, `GIL readback mismatch for ${spec.name}`);
}

const { interface: ui } = await call('scene_get_client_ui', { ui: turtleInterface });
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
    local min_layers = kind == "perk" and 5 or 10
    for _, def in ipairs(list) do
        local layers = assert(art_turtle.get(def.id, kind), "missing art for " .. kind .. ":" .. def.id)
        assert(#layers >= min_layers and #layers <= 40, "invalid layer count for " .. def.id .. ": " .. #layers)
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

const gil = 'super-auto-pets-turtle-v3.gil';
const hash = sha256(fs.readFileSync(mapPath));
assert.equal(inspected.sha256, hash);

fs.mkdirSync(output, { recursive: true });
fs.copyFileSync(mapPath, path.join(output, gil), fs.constants.COPYFILE_EXCL);
fs.copyFileSync(path.join(checkout, 'LICENSE'), path.join(output, 'MCP-FIXTURE-LICENSE.txt'));
const build = {
  buildProfile: 'turtle-v4-golden',
  gameVersion: 'turtle-v4-candidate',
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
  stageVariables: online.stageVariables,
  playerVariables: online.playerVariables,
  signals: Object.keys(online.signals).sort(),
  graphs: graphs.map(({ id, name, nodeCount, editorCount, signalReferences }) => ({
    id, name, nodeCount, editorCount, signalReferences,
  })),
  listCapacity,
  modules: turtleModules,
  clientModules: bundle.clientModules,
  readback: run53,
};
fs.writeFileSync(path.join(output, 'BUILD.json'), JSON.stringify(build, null, 2) + '\n');
const files = [gil, 'BUILD.json', 'MCP-FIXTURE-LICENSE.txt'];
fs.writeFileSync(path.join(output, 'SHA256SUMS'),
  files.map(file => `${sha256(fs.readFileSync(path.join(output, file)))}  ${file}`).join('\n') + '\n');

console.log(`Turtle v4 GIL: ${path.join(output, gil)} (${hash})`);
console.log(`Controls: ${builtControlCount}/850 (maxChildren=${bundle.layoutMetrics.maxChildren}/48), GIL=${(inspected.bytes / 1024).toFixed(1)}KB`);
console.log(`Graphs (${graphs.length}):`, graphs.map(g => `${g.name}=${g.nodeCount}n/${g.editorCount}w`).join(', '));
console.log(`Signals (${Object.keys(online.signals).length}): ${Object.keys(online.signals).sort().join(', ')}`);
console.log(`Scripts (${totalLuaBytes} B):`, scriptSizes);
console.log(run53);
