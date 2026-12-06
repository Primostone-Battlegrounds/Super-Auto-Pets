import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { buildTurtleLayout, buildTurtleOverlayLayout } from '../../platform/turtle_layout.mjs';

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

const layouts = [
  buildTurtleLayout('AutoPetsTurtleV3', 'AutoPetsTurtleEntry', { friendDuel: false }),
  buildTurtleOverlayLayout(),
];
const root = fileURLToPath(new URL('../../', import.meta.url));
const result = spawnSync(lua, ['-E', 'tests/native/juice-runtime.lua', '--strict-host', ...args], {
  cwd: root,
  input: 'return ' + luaLiteral(layouts) + '\n',
  stdio: ['pipe', 'inherit', 'inherit'],
});
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
