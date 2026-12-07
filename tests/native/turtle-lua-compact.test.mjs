import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { test } from 'node:test';
import { compactLua, tokenizeLua } from '../../platform/turtle-lua-compact.mjs';

const LUA_BINS = [process.env.LUA53 || 'lua5.3', process.env.LUA54 || 'lua5.4'];

function runLua(bin, code) {
  return execFileSync(bin, ['-E', '-'], { encoding: 'utf8', input: code });
}

function assertLuaEquivalence(label, source, opts = {}) {
  const compact = compactLua(source, opts);
  assert.equal(compactLua(source, opts), compact, `${label}: compaction must be deterministic`);
  for (const bin of LUA_BINS) {
    const expected = runLua(bin, source);
    const actual = runLua(bin, compact);
    assert.equal(actual, expected, `${label} (${bin}) runtime mismatch:\n--- COMPACT ---\n${compact}`);
  }
  return compact;
}

test('preserves repeat..until scope where until sees locals declared inside repeat body', () => {
  const source = `
    local outer_count = 0
    local results = {}
    repeat
      local step_value = outer_count + 1
      local done_flag = step_value >= 4
      outer_count = step_value
      results[#results + 1] = step_value * 10
    until done_flag and step_value == 4
    print(table.concat(results, ","))
  `;
  const compact = assertLuaEquivalence('repeat-until', source);
  assert.ok(compact.includes('\n'), 'must preserve newline breaks');
  assert.ok(!compact.includes('step_value'), 'local inside repeat should be renamed');
  assert.ok(!compact.includes('done_flag'), 'local referenced in until should be renamed consistently');
});

test('handles shadowing, local x = x + 1, same-scope closure capture, and duplicate params', () => {
  const source = `
    local shared_val = 10
    local function capture_first()
      return shared_val
    end
    local shared_val = shared_val + 5
    local function capture_second()
      local shared_val = shared_val * 2
      return shared_val
    end
    local function dup_param(param_x, param_x)
      return param_x
    end
    print(capture_first(), shared_val, capture_second(), dup_param(1, 99))
  `;
  assertLuaEquivalence('shadowing-and-closures', source);
});

test('handles recursive local functions, method self, and never renames globals, table keys, or member names', () => {
  const source = `
    local function factorial(input_n)
      if input_n <= 1 then return 1 end
      return input_n * factorial(input_n - 1)
    end
    local box = { value = 7, label = "box" }
    function box:scale_and_add(factor, delta)
      local inner = self.value * factor + delta
      return { value = inner, label = self.label, [factor] = inner }
    end
    local res = box:scale_and_add(3, factorial(4))
    print(res.value, res.label, res[3])
  `;
  const compact = assertLuaEquivalence('methods-and-keys', source);
  assert.ok(compact.includes(':scale_and_add('), 'method name must not be renamed');
  assert.ok(compact.includes('self.value'), 'self and member key must not be renamed');
  assert.ok(compact.includes('label="box"'), 'table key and string literal must remain intact');
});

test('handles numeric and generic for loops with shadowing in loop expressions', () => {
  const source = `
    local idx = 100
    local items = { 10, 20, 30 }
    local sum = 0
    for idx = 1, #items, 1 do
      sum = sum + items[idx]
    end
    local acc = {}
    local k, v = "outer_k", "outer_v"
    for k, v in ipairs(items) do
      acc[#acc + 1] = k .. ":" .. v
    end
    print(idx, sum, k, v, table.concat(acc, "|"))
  `;
  assertLuaEquivalence('for-loops', source);
});

test('pins app upvalue for debug.getupvalue and never shadows free globals or _ENV', () => {
  const source = `
    local app = { score = 42 }
    local helper_val = 8
    function OnStart()
      return app.score + helper_val + math.floor(3.7)
    end
    local found_app = false
    for i = 1, 10 do
      local name, val = debug.getupvalue(OnStart, i)
      if not name then break end
      if name == "app" and val.score == 42 then found_app = true end
    end
    local function with_env()
      local _ENV = { custom_global = 77 }
      return custom_global
    end
    print(OnStart(), found_app, with_env())
  `;
  const compact = assertLuaEquivalence('pinned-app-and-env', source, { pinned: ['app'] });
  assert.ok(compact.includes('local app='), 'pinned local app must keep exact name');
  assert.ok(compact.includes('function OnStart()'), 'global OnStart must remain verbatim');
  assert.ok(compact.includes('local _ENV='), '_ENV must remain verbatim');
});

test('preserves long strings, long comments, short string escapes, and tricky token boundaries', () => {
  const source = [
    '--[=[ long comment with "quotes" and local fake = 1 ]=]',
    'local multiline_text = [==[',
    '  keep   spaces  and',
    '  -- not a comment',
    ']==]',
    'local escaped = "hello\\z',
    '   world\\"!"',
    'local map = { [ [=[nested]=] ] = 1 .. "px" }',
    'local neg = 10 - -5',
    'local hex_f = 0x1.8p+2',
    'local function var_join(...)',
    '  return "v:" .. ...',
    'end',
    'print(#multiline_text, escaped, map["nested"], neg, hex_f, var_join("ok"))',
  ].join('\n');
  const compact = assertLuaEquivalence('strings-and-boundaries', source);
  assert.ok(compact.includes('  keep   spaces  and\n  -- not a comment'), 'long string content must stay verbatim');
  assert.ok(!compact.includes('fake'), 'long comment must be stripped');
  assert.ok(compact.includes('1 .."px"'), 'number followed by .. must stay separated');
  assert.ok(compact.includes('10- -5'), 'minus followed by unary minus must not form -- comment');
  assert.ok(compact.includes('[ [=[nested]=]]'), 'bracket followed by long string must not form [[');
});

test('preserves goto labels and Lua 5.4 local attributes', () => {
  const gotoSource = `
    local total = 0
    for step = 1, 5 do
      if step == 3 then goto skip_step end
      total = total + step
      ::skip_step::
    end
    print(total)
  `;
  const compactGoto = assertLuaEquivalence('goto-labels', gotoSource);
  assert.ok(compactGoto.includes('goto skip_step') && compactGoto.includes('::skip_step::'), 'labels must not be renamed');

  const lua54Source = `
    local limit <const> = 12
    local doubled = limit * 2
    print(doubled)
  `;
  const compact54 = compactLua(lua54Source);
  assert.equal(runLua(LUA_BINS[1], compact54), runLua(LUA_BINS[1], lua54Source));
});

test('never shadows a free global referenced inside a nested scope even when many locals exist', () => {
  // Single-letter global `a` and `b` referenced inside a nested closure must never be chosen for outer locals!
  const source = `
    a = 100
    b = 200
    local first_local = 1
    local second_local = 2
    local function read_globals()
      return a + b + first_local + second_local
    end
    print(read_globals())
  `;
  const compact = assertLuaEquivalence('global-collision-guard', source);
  assert.ok(!/\blocal [ab]\b/.test(compact), 'renamed locals must avoid single-letter globals a and b');
});

test('tokenizeLua preserves line numbers and rejects malformed strings cleanly', () => {
  const tokens = tokenizeLua('local x = 1\n-- comment\nlocal y = 2');
  const yTok = tokens.find(t => t.value === 'y');
  assert.equal(yTok.line, 3);
  assert.throws(() => tokenizeLua('local s = "unterminated'), SyntaxError);
  assert.throws(() => tokenizeLua('local s = [=[unterminated'), SyntaxError);
});

test('compaction keeps token lines across leading comments and blank gaps', () => {
  const cases = [
    '-- header\n\nlocal x = 1\n\n\nreturn x\n',
    '--[=[\r\nwork\r\ncomment]=]\r\n\r\nlocal x = [=[\r\nhello\r\nworld]=]\r\n\r\nreturn x\r\n',
    '#! lua\n\nreturn 1  -- tail\n\n',
    '-- header only\n\n',
  ];
  const lines = source => tokenizeLua(source).map(t => [t.type, t.line, t.endLine]);
  for (const source of cases) assert.deepEqual(lines(compactLua(source)), lines(source));
});

test('compaction retains the runtime line reported by both supported Lua versions', () => {
  const source = '-- header\n\nlocal ok, detail = pcall(function()\n\n  error("sentinel")\nend)\nassert(not ok)\nprint(detail)';
  const compact = assertLuaEquivalence('runtime error line', source);
  for (const bin of LUA_BINS) assert.match(runLua(bin, compact), /stdin:5: sentinel/);
});
