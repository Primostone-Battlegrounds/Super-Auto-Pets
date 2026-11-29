import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { nativeTurtle, turtleInterface, turtleModules, turtleScript, turtleSeed } from '../../platform/turtle-native.mjs';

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

const bundle = nativeTurtle(parse);
assert.ok(bundle.source.length <= 400_000, `Turtle Lua source exceeds 400KB MCP inline limit (${bundle.source.length})`);

fs.mkdirSync(scratch, { recursive: true });
const workspace = fs.mkdtempSync(path.join(fs.realpathSync(scratch), 'auto-pets-turtle-v3-'));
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

await stage('scene_remove_entities', { names: ['积木样本'] });
await stage('scene_set_player_count', { min: 1, max: 8 });
await stage('scene_set_client_script', {
  name: turtleScript,
  source: bundle.source,
  variables: [{ name: 'seed', type: 'integer', value: turtleSeed, public: true }],
});
const built = await stage('scene_add_client_ui', {
  ...bundle.layout,
  script: { name: turtleScript, values: { seed: turtleSeed } },
  outputName: 'super-auto-pets-turtle-v3',
});
assert.equal(built.offPhoneCanvas, undefined);

const { players } = scene.listRespawnPoints({ mapPath });
assert.deepEqual(players, { min: 1, max: 8 });
const inspected = service.inspectMap({ mapPath });
const { scripts } = await call('scene_list_client_scripts', { includeSource: true });
assert.deepEqual(scripts.map(({ name }) => name), [turtleScript]);
assert.equal(scripts[0].source, bundle.source);

const { interface: ui } = await call('scene_get_client_ui', { ui: turtleInterface });
assert.deepEqual(ui.scripts, [{ name: turtleScript, values: { seed: turtleSeed } }]);
for (const flag of ['showCursor', 'blockCursor', 'blockKeys']) assert.equal(ui[flag], bundle.layout[flag], flag);

const diagnostics = await call('scene_check_client', { scripts: [turtleScript] });
assert.deepEqual(diagnostics.problems, [], `Client check failed: ${JSON.stringify(diagnostics.problems)}`);

const marker = '-- @turtle-entry';
const boundary = scripts[0].source.indexOf(marker);
assert.ok(boundary > 0, 'Expected @turtle-entry marker in GIL readback script');
const factoryPrefix = scripts[0].source.slice(0, boundary);

const verifyLua = `
package.path = ""
package.cpath = ""
${factoryPrefix}

local expected_modules = {${turtleModules.map(name => JSON.stringify(name)).join(', ')}}
for _, mod_name in ipairs(expected_modules) do
    assert(type(factories[mod_name]) == "function", "missing factory in GIL: " .. mod_name)
    local mod = loadAutoPetsModule(mod_name)
    assert(type(mod) == "table", "module did not return table: " .. mod_name)
end

local catalog = loadAutoPetsModule("autopets.turtle.catalog")
local art_turtle = loadAutoPetsModule("autopets.art_turtle")
local engine = loadAutoPetsModule("autopets.turtle.engine")
local shop = loadAutoPetsModule("autopets.turtle.shop")
local bot = loadAutoPetsModule("autopets.turtle.bot")
local turtle_run = loadAutoPetsModule("autopets.turtle.run")
local multiplayer = loadAutoPetsModule("autopets.turtle.multiplayer")
local juice = loadAutoPetsModule("autopets.juice")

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
        assert(#layers >= min_layers and #layers <= 16, "invalid layer count for " .. def.id .. ": " .. #layers)
    end
end
check_art(catalog.pets, "pet")
check_art(catalog.tokens, "token")
check_art(catalog.foods, "food")
check_art(catalog.perks, "perk")

-- Smoke test Turtle Pack shop + battle + Juice compilation & sampling strictly from GIL readback
local run_instance = turtle_run.new(${turtleSeed}, catalog, engine)
assert(run_instance:shop_action("buy", 1))
assert(run_instance:submit())
local snap = run_instance:snapshot()
assert(snap.battle and #snap.battle.events >= 2)
local plan = juice.compile(snap.battle.events)
assert(plan.endMs > 0 and #plan.beats > 0 and #plan.sounds > 0)
local frame = juice.sample(plan, math.min(plan.endMs, 180))
assert(frame and frame.poses and frame.shake)
assert(run_instance:settle())
assert(type(bot.plan) == "function" or type(bot.play_turn) == "function" or type(bot) == "table")
assert(type(multiplayer.new) == "function" or type(multiplayer) == "table")
assert(type(shop.new) == "function")

print(string.format(
    "TURTLE_READBACK_OK modules=%d pets=%d rare=%d tokens=%d foods=%d perks=%d art=%d outcome=%s events=%d endMs=%d",
    #expected_modules, counts.regular_pets, counts.rare_pets, counts.tokens,
    counts.regular_foods + counts.generated_foods, counts.perks, art_counts.total,
    tostring(snap.battle.outcome), #snap.battle.events, math.floor(plan.endMs)
))
`;

const readbackScript = path.join(workspace, 'verify-turtle-readback.lua');
fs.writeFileSync(readbackScript, verifyLua);

const run53 = execFileSync(lua53, ['-E', readbackScript], { cwd: workspace, encoding: 'utf8', timeout: 30_000 }).trim();
const run54 = execFileSync(lua54, ['-E', readbackScript], { cwd: workspace, encoding: 'utf8', timeout: 30_000 }).trim();
assert.equal(run53, run54, `Lua 5.3 and Lua 5.4 readback diverged:\n5.3: ${run53}\n5.4: ${run54}`);
assert.match(run53, /^TURTLE_READBACK_OK modules=25 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106 /);

assert.equal(sha256(fs.readFileSync(fixture)), fixtureHash);
assert.equal(sha256(fs.readFileSync(input)), fixtureHash);

const gil = 'super-auto-pets-turtle-v3.gil';
const hash = sha256(fs.readFileSync(mapPath));
assert.equal(inspected.sha256, hash);

fs.mkdirSync(output, { recursive: true });
fs.copyFileSync(mapPath, path.join(output, gil), fs.constants.COPYFILE_EXCL);
fs.copyFileSync(path.join(checkout, 'LICENSE'), path.join(output, 'MCP-FIXTURE-LICENSE.txt'));
const build = {
  buildProfile: 'turtle-v3-isolated',
  gameVersion: 'turtle-v3-candidate',
  sourceRevision,
  toolRevision,
  fixtureHash,
  lua: versions,
  node: process.version,
  sha256: hash,
  bytes: inspected.bytes,
  bundleBytes: Buffer.byteLength(bundle.source),
  players,
  modules: turtleModules,
  readback: run53,
};
fs.writeFileSync(path.join(output, 'BUILD.json'), JSON.stringify(build, null, 2) + '\n');
const files = [gil, 'BUILD.json', 'MCP-FIXTURE-LICENSE.txt'];
fs.writeFileSync(path.join(output, 'SHA256SUMS'),
  files.map(file => `${sha256(fs.readFileSync(path.join(output, file)))}  ${file}`).join('\n') + '\n');

console.log(`Turtle v3 GIL: ${path.join(output, gil)} (${hash})`);
console.log(run53);
