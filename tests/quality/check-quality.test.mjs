import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const tool = fileURLToPath(new URL('../../scripts/check-quality.mjs', import.meta.url));
const moduleFile = (name, platform = false) => platform ? `platform/turtle_${name}.lua` : `src/autopets/${name}.lua`;
const decisions = n => 'if true then local ignored = 1 end\n'.repeat(n);
const luaFunction = n => `local function measured()\n${decisions(n)}end\nreturn measured\n`;
const callback = n => `  function()\n${decisions(n)}  end,\n`;

function fixture(t, baseFiles) {
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'sap-quality-'));
  t.after(() => fs.rmSync(cwd, { recursive: true, force: true }));
  const git = (...args) => execFileSync('git', args, { cwd, encoding: 'utf8' }).trim();
  git('init', '-q');
  git('config', 'user.email', 'test@example.invalid');
  git('config', 'user.name', 'Quality test');

  function save(files) {
    for (const [file, content] of Object.entries(files)) {
      const target = path.join(cwd, file);
      if (content === null) {
        fs.rmSync(target);
      } else {
        fs.mkdirSync(path.dirname(target), { recursive: true });
        fs.writeFileSync(target, content);
      }
    }
    git('add', '-A');
    git('commit', '-qm', 'Quality fixture', '--allow-empty');
    return git('rev-parse', 'HEAD');
  }

  const base = save(baseFiles);
  function run(files, body = '', parent = base) {
    git('checkout', '-q', '--detach', parent);
    const head = save(files);
    const result = spawnSync(process.execPath, [tool, 'pr', parent, head], {
      cwd, encoding: 'utf8', env: { ...process.env, SAP_PR_BODY: body },
    });
    assert.ifError(result.error);
    return { head, status: result.status, output: result.stdout + result.stderr,
      summary: JSON.parse(result.stdout.split('\n').find(line => line.startsWith('{'))) };
  }

  return { run };
}

function pass(result) {
  assert.equal(result.status, 0, result.output);
}

function fail(result, message) {
  assert.equal(result.status, 1, result.output);
  assert.match(result.output, message);
}

test('module and function thresholds compare to the current base, including debt that just shrank', t => {
  const source = moduleFile('subject');
  const large = moduleFile('large');
  const f = fixture(t, { [source]: luaFunction(16), [large]: '-- pre-existing\n'.repeat(1002) + 'return {}\n' });
  pass(f.run({ [source]: '-- shifted\n' + luaFunction(16), [large]: '-- pre-existing\n'.repeat(1001) + '-- changed comment\nreturn {}\n' }));
  fail(f.run({ [source]: luaFunction(17) }), /complexity 18 > 17/);
  const reduced = f.run({ [source]: luaFunction(15) });
  pass(reduced);
  fail(f.run({ [source]: luaFunction(16) }, '', reduced.head), /complexity 17 > 16/);
  fail(f.run({ [large]: '-- more\n'.repeat(1003) + 'return {}\n' }), /module lines 1004 > 1003/);
  fail(f.run({ [moduleFile('new')]: '-- new\n'.repeat(1000) + 'return {}\n' }), /module lines 1001 > 1000/);
  pass(f.run({ [moduleFile('new')]: luaFunction(14) }));
  fail(f.run({ [moduleFile('new')]: luaFunction(15) }), /complexity 16 > 15/);
});

test('anonymous, nested and initialization scopes each have their own complexity', t => {
  const file = moduleFile('scope');
  const f = fixture(t, { [file]: `return {\n${callback(16)}}\n` });
  pass(f.run({ [file]: `return {\n${callback(14)}${callback(16)}}\n` }));
  fail(f.run({ [file]: `return {\n${callback(15)}${callback(16)}}\n` }), /complexity 16 > 15/);
  fail(f.run({ [file]: `${decisions(15)}return {}\n` }), /<init> cyclomatic complexity 16/);
  fail(f.run({ [file]: `return function()\n${luaFunction(15)}end\n` }), /measured cyclomatic complexity 16/);
});

test('module edges, SCCs, guarded loads and missing targets compare in both native profiles', t => {
  const a = moduleFile('a');
  const b = moduleFile('b');
  const c = moduleFile('c');
  const bridge = moduleFile('online_bridge', true);
  const entry = moduleFile('probe', true);
  const f = fixture(t, { [a]: 'return require("autopets.b")', [b]: 'return require "autopets.a"',
    [c]: 'return {}', [bridge]: 'return {}', [entry]: 'return {}' });
  pass(f.run({ [a]: 'local require = function() return {} end\nreturn require("ignored")' }));
  fail(f.run({ [a]: 'return require("autopets.b"), require("autopets.c")',
    [c]: 'return require("autopets.a")' }), /new cyclic Lua edge .*autopets\/c.lua/);
  fail(f.run({ [c]: 'return require("turtle_online_bridge")' }), /illegal layer edge domain -> adapter/);
  fail(f.run({ [b]: null }), /unresolved Lua dependency src\/autopets\/b.lua/);
  const load = 'return pcall(require, "turtle_online_bridge")';
  pass(f.run({ [entry]: `-- BEGIN FRIEND DUEL\n${load}\n-- END FRIEND DUEL\n` }));
  fail(f.run({ [entry]: load }), /\[solo\] unresolved Lua dependency platform\/turtle_online_bridge.lua/);
});

test('existing warnings tolerate line shifts and new occurrences are rejected', t => {
  const a = moduleFile('warnings');
  const f = fixture(t, { [a]: 'return legacy_global()\n', 'scripts/build.mjs': 'export const count = 0;' });
  pass(f.run({ [a]: '-- shifted\nreturn legacy_global()\n' }));
  fail(f.run({ [a]: 'legacy_global()\nreturn legacy_global()\n' }), /unapproved Lua global legacy_global/);
  fail(f.run({ [a]: 'return require("autopets." .. suffix)\n' }), /unresolved dynamic require/);
  fail(f.run({ [a]: 'not valid Lua @' }), /warnings.lua:1:/);
  fail(f.run({ 'scripts/build.mjs': 'export * from "../tests/helper.mjs";', 'tests/helper.mjs': 'export default 0;' }),
    /build tool depends on tests\/helper.mjs/);
});

test('counts add plus delete, treats tests and assets independently, and requires a staffed exception', t => {
  const file = 'scripts/tool.sh';
  const f = fixture(t, { [file]: '# old\n'.repeat(200) });
  const atLimit = f.run({ [file]: '# new\n'.repeat(200), 'tests/test.lua': '-- test\n'.repeat(1100),
    'art_work/anchors.json': '[]\n', 'docs/a.md': 'docs\n'.repeat(600) });
  pass(atLimit);
  assert.equal(atLimit.summary.changed.production.lines, 400);
  assert.equal(atLimit.summary.changed.test.lines, 1100);
  assert.equal(atLimit.summary.changed.asset.files, 1);
  assert.deepEqual(atLimit.summary.checked, { lua: false, js: false });
  fail(f.run({ [file]: '# new\n'.repeat(201) }, 'Quality-Exception: atomic'), /production budget exceeded/);
  pass(f.run({ [file]: '# new\n'.repeat(201) }, 'Quality-Exception: atomic - A single protocol mapping is generated together.'));
  const many = Object.fromEntries(Array.from({ length: 11 }, (_, i) => [`platform/tool-${i}.ts`, 'export {};\n']));
  fail(f.run(many), /11\/10 files/);
  fail(f.run({ ...many, [moduleFile('unsafe')]: 'return unknown_global' }, 'Quality-Exception: mechanical - File split.'), /unapproved Lua global/);
});

test('zero LFS rejects pointer blobs and nested tracking attributes even with a budget exception', t => {
  const f = fixture(t, { 'docs/a.md': 'setup' });
  pass(f.run({ 'docs/a.md': 'A non-pointer LFS example' }));
  fail(f.run({ 'art_work/.gitattributes': '*.psd filter=lfs diff=lfs merge=lfs -text\n' }), /Git LFS is forbidden/);
  fail(f.run({ 'art_work/pet.png': `version https://git-lfs.github.com/spec/v1\noid sha256:${'a'.repeat(64)}\nsize 1234\n` },
    'Quality-Exception: generated - Artwork update.'), /Git LFS is forbidden/);
});
