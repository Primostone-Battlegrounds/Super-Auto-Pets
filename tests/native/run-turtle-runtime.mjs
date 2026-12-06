import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildTurtleSoloLayout, serializeTurtleSoloProjection, turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

const [lua, ...args] = process.argv.slice(2);
if (!lua) throw new Error('Usage: node tests/native/run-turtle-runtime.mjs <lua> [scenario]');

function luaLiteral(value) {
  if (value === null || value === undefined) return 'nil';
  if (typeof value === 'string') {
    const escaped = value.replace(/["\\\x00-\x1f]/g, char => {
      if (char === '"' || char === '\\') return '\\' + char;
      return '\\' + String(char.charCodeAt(0)).padStart(3, '0');
    });
    return '"' + escaped + '"';
  }
  if (Array.isArray(value)) return '{' + value.map(luaLiteral).join(',') + '}';
  if (value && typeof value === 'object') {
    return '{' + Object.entries(value)
      .map(([key, item]) => '[' + luaLiteral(key) + ']=' + luaLiteral(item))
      .join(',') + '}';
  }
  return String(value);
}

const { layout, projection } = buildTurtleSoloLayout('AutoPetsTurtleV3', 'auto_pets_turtle_v3');
const logicalPaths = new Set(Object.keys(projection.nodes));
function indexStaticPaths(node, parent = '') {
  const physical = parent ? parent + '/' + node.name : node.name;
  for (const [logical, target] of Object.entries(projection.static)) {
    if (physical === target || physical.startsWith(target + '/')) {
      logicalPaths.add(logical + physical.slice(target.length));
    }
  }
  for (const child of node.children ?? []) indexStaticPaths(child, physical);
}
for (const control of layout.controls) indexStaticPaths(control);
const rolePaths = Object.fromEntries(Object.keys(projection.views).map(view => [view, Object.fromEntries(
  [...logicalPaths].flatMap(path => {
    const physical = turtleSoloControlPath(projection, view, path);
    return physical ? [[path, physical]] : [];
  }),
)]));
let input = '{layout=' + luaLiteral(layout) + ',role_paths=' + luaLiteral(rolePaths)
  + ',solo_projection=' + serializeTurtleSoloProjection(projection) + '}';
if (args[0] === '--gil-readback') {
  const [, path] = args.splice(0, 2);
  assert.ok(path, '--gil-readback requires the native extractor JSON');
  assert.deepEqual(args, ['--flows'], '--gil-readback must run the full two-mode native flow');
  const { ui, scripts, uiTopology } = JSON.parse(readFileSync(path, 'utf8'));
  assert.equal(uiTopology?.mode, 'single-authored-root', 'native readback is not a solo single-root layout');
  assert.equal(uiTopology.rootCount, 1, 'native readback must list exactly one root');
  assert.equal(ui?.name, layout.name, 'wrong mounted UI readback');
  assert.equal(uiTopology.name, ui.name, 'the native topology must identify the mounted UI');
  assert.ok(Array.isArray(ui.controls), 'missing native controls');
  assert.deepEqual(ui.scripts, [{ name: 'auto_pets_turtle_v3', values: { seed: 7 } }], 'expected one mounted native entry');
  const chunks = Object.fromEntries(scripts.map(({ name, source }) => [name, source]));
  assert.equal(Object.keys(chunks).length, scripts.length, 'duplicate native script readback');
  assert.deepEqual(Object.keys(chunks).sort(), [
    'auto_pets_turtle_v3', 'turtle_art_pkg', 'turtle_client_pkg', 'turtle_engine_pkg',
  ], 'the mounted entry and all of its native packages must come from readback');
  const sourceHashes = Object.fromEntries(Object.entries(chunks).map(([name, source]) => {
    assert.ok(typeof source === 'string' && source.trim().length > 0, 'empty native source ' + name);
    return [name, createHash('sha256').update(source).digest('hex')];
  }));
  input = luaLiteral({ layout: ui, role_paths: rolePaths, chunks, sourceHashes });
}
const root = fileURLToPath(new URL('../../', import.meta.url));
const result = spawnSync(lua, ['-E', 'tests/native/juice-runtime.lua', '--strict-host', ...args], {
  cwd: root,
  input: 'return ' + input + '\n',
  stdio: ['pipe', 'inherit', 'inherit'],
});
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
