import { createHash } from 'node:crypto';
import { posix as path } from 'node:path';
import { parse as parseJs } from 'acorn';
import { parse as parseLua } from 'luaparse';

const luaGlobals = new Set(('_VERSION assert collectgarbage coroutine debug error getmetatable ipairs ' +
  'math next pairs pcall rawequal rawget rawlen rawset require select setmetatable string table ' +
  'tonumber tostring type utf8 xpcall').split(' '));
const nativeGuard = /^\s*-- (BEGIN|END) (FRIEND DUEL|DIAGNOSTIC DUEL)\s*$/;
const branchNodes = new Set(['IfClause', 'ElseifClause', 'WhileStatement', 'RepeatStatement',
  'ForNumericStatement', 'ForGenericStatement']);
const luaCalls = new Set(['CallExpression', 'StringCallExpression', 'TableCallExpression']);

export const lines = text => text ? text.split(/\r\n|\n|\r/).length - Number(/[\r\n]$/.test(text)) : 0;
export const isLua = file => /^src\/autopets\/.+\.lua$|^platform\/turtle_[^/]+\.lua$/.test(file);
export const isJs = file => file.endsWith('.mjs') && category(file) === 'production';

export function owner(file, rules) {
  for (const [layer, globs] of Object.entries(rules.owners)) {
    if (globs.some(glob => path.matchesGlob(file, glob))) return layer;
  }
  return file.startsWith('src/autopets/') ? 'domain' : 'adapter';
}

export function category(file, rules) {
  if (/^(?:tests\/|.*\.(?:test|spec)\.[^/]+$)/.test(file)) return 'test';
  if (file.startsWith('art_work/') || /\.(?:gif|webp|jpe?g|png|svg|wav|ogg|mp3|mp4|psd|xcf|blend|gil|zip|ttf|woff2?)$/i.test(file)
      || (isLua(file) && owner(file, rules) === 'assets')) return 'asset';
  if (/^(?:docs|backlog)\/|\.md$/i.test(file)) return 'docs';
  if (/^(?:scripts|platform|src|\.github)\/|\.(?:lua|[cm]?js|[cm]?ts|py|sh)$/i.test(file)) return 'production';
  return 'other';
}

function walk(node, visit, parent = null, index = 0) {
  if (!node?.type) return;
  const descend = visit(node, parent, index) ?? visit;
  for (const [key, value] of Object.entries(node)) {
    if (key === 'comments' || key === 'globals') continue;
    if (Array.isArray(value)) value.forEach((child, i) => walk(child, descend, node, i));
    else walk(value, descend, node);
  }
}

function luaName(node) {
  if (node?.type === 'Identifier') return node.name;
  if (node?.type === 'MemberExpression') return `${luaName(node.base)}${node.indexer}${node.identifier.name}`;
  if (node?.type === 'StringLiteral') return node.value;
  return '';
}

function functionLabel(node, parent, index) {
  if (node.identifier) return luaName(node.identifier);
  if (parent.type === 'AssignmentStatement' || parent.type === 'LocalStatement') {
    return luaName(parent.variables[index]) || '<assignment>';
  }
  if (parent.type === 'TableKeyString' || parent.type === 'TableKey') return luaName(parent.key) || '<field>';
  if (luaCalls.has(parent.type)) return `<${luaName(parent.base) || 'call'} callback>`;
  return `<${parent.type}>`;
}

function guardLines(source, warn) {
  const friendLines = new Set();
  let active;
  source.split('\n').forEach((text, index) => {
    const line = index + 1;
    const match = text.match(nativeGuard);
    if (match?.[1] === 'BEGIN') {
      if (active) warn('nested native profile marker', line);
      active = match[2];
    } else if (match?.[1] === 'END') {
      if (active !== match[2]) warn('unmatched native profile marker', line);
      active = undefined;
    } else if (active) {
      friendLines.add(line);
    }
  });
  if (active) warn('unclosed native profile marker', friendLines.size > 0 ? Math.max(...friendLines) : 1);
  return friendLines;
}

function isProtectedRequire(node) {
  const arg = node?.arguments?.[0];
  return node?.type === 'CallExpression' && node.base.type === 'Identifier' &&
    !node.base.isLocal && node.base.name === 'pcall' && arg?.type === 'Identifier' &&
    !arg.isLocal && arg.name === 'require';
}

export function measureLua(file, text, rules) {
  const bytes = Buffer.from(text);
  const parserInput = bytes.toString('latin1');
  const parserOptions = { luaVersion: '5.3', locations: true, ranges: true, scope: true,
    comments: false, encodingMode: 'pseudo-latin1' };
  const ast = parseLua(parserInput, parserOptions);
  const warnings = [];
  const warn = (message, line) => warnings.push({ message, line });
  const sdk = file.startsWith('platform/');
  const friendOnly = sdk ? guardLines(text, warn) : new Set();
  if (friendOnly.size && !rules.friendOnly.includes(file)) {
    const solo = parserInput.split('\n').map((line, i) => friendOnly.has(i + 1) ? '' : line).join('\n');
    try {
      parseLua(solo, parserOptions);
    } catch (error) {
      warn(`solo profile syntax: ${error.message}`, error.line ?? 1);
    }
  }
  const layer = owner(file, rules);
  const globals = new Set([...luaGlobals, ...(sdk ? [...rules.sdkGlobals, 'print', '_G'] : [])]);
  const dynamic = new Map(Object.entries(rules.dynamicRequires[file] ?? {}));
  const used = new Set();
  const edges = [];
  const functions = [];

  function scope(node, name) {
    const metric = { name, line: node.loc.start.line, span: node.loc.end.line - node.loc.start.line + 1,
      complexity: 1, hash: createHash('sha256').update(bytes.subarray(...node.range)).digest('hex') };
    functions.push(metric);
    return metric;
  }

  function visit(metric) {
    return (node, parent, index) => {
      if (node.type === 'FunctionDeclaration') {
        const label = functionLabel(node, parent, index);
        return visit(scope(node, metric.name === '<init>' ? label : `${metric.name}/${label}`));
      }
      if (branchNodes.has(node.type) || (node.type === 'LogicalExpression' && ['and', 'or'].includes(node.operator))) {
        metric.complexity++;
      }
      if (node.type === 'Identifier' && node.isLocal === false && !globals.has(node.name)) {
        warn(`unapproved Lua global ${node.name}`, node.loc.start.line);
      }
      if (node.type === 'Identifier' && node.name === 'require' && node.isLocal === false &&
          !(luaCalls.has(parent?.type) && parent.base === node) &&
          !(isProtectedRequire(parent) && parent.arguments[0] === node)) {
        warn('untracked indirect require reference', node.loc.start.line);
      }
      if (!luaCalls.has(node.type)) return;
      const direct = node.base.type === 'Identifier' && !node.base.isLocal && node.base.name === 'require';
      const protectedCall = isProtectedRequire(node);
      if (!direct && !protectedCall) return;
      const arg = node.type === 'CallExpression' ? node.arguments[protectedCall ? 1 : 0] : node.argument;
      const expression = arg ? bytes.subarray(...arg.range).toString('utf8').trim().replace(/\s+/g, ' ') : '<missing>';
      const modules = arg?.type === 'StringLiteral' ? [arg.value] : dynamic.get(expression);
      const line = node.loc.start.line;
      if (!modules) {
        warn(`unresolved dynamic require ${expression}`, line);
        return;
      }
      if (arg.type !== 'StringLiteral') used.add(expression);
      for (const module of modules) {
        edges.push({ module, line, lazy: metric.name !== '<init>' || protectedCall, friend: friendOnly.has(line) });
      }
    };
  }

  walk(ast, visit(scope(ast, '<init>')));
  for (const expression of dynamic.keys()) {
    if (!used.has(expression)) warn(`unused dynamic require mapping ${expression}`, 1);
  }
  return { lines: lines(text), bytes: Buffer.byteLength(text), layer, functions, warnings, edges };
}

export function measureJs(file, text, files) {
  const ast = parseJs(text, { ecmaVersion: 'latest', sourceType: 'module', locations: true });
  const warnings = [];
  const edges = new Set();
  walk(ast, node => {
    let source;
    if (node.type === 'ImportDeclaration' || node.type === 'ExportNamedDeclaration' ||
        node.type === 'ExportAllDeclaration' || node.type === 'ImportExpression') source = node.source;
    if (node.type === 'CallExpression' && node.callee.type === 'Identifier' && node.callee.name === 'require') {
      source = node.arguments[0];
    }
    const specifier = source?.value;
    if (typeof specifier !== 'string' || !/^\.\.?\//.test(specifier)) return;
    const target = path.normalize(path.join(path.dirname(file), specifier.split(/[?#]/, 1)[0]));
    const line = source.loc.start.line;
    edges.add(target);
    if (!files.has(target)) warnings.push({ message: `unresolved JS dependency ${target}`, line });
    if (/^(tests|docs|backlog|art_work)\//.test(target)) {
      warnings.push({ message: `build tool depends on ${target}`, line });
    }
  });
  return { lines: lines(text), bytes: Buffer.byteLength(text), edges: [...edges].sort(), warnings };
}

function modulePath(name) {
  if (/^autopets(?:\.[A-Za-z0-9_]+)+$/.test(name)) return `src/${name.replaceAll('.', '/')}.lua`;
  if (/^[A-Za-z][A-Za-z0-9_]*$/.test(name)) return `platform/${name}.lua`;
  return '';
}

export function luaGraph(modules, rules, friend) {
  const present = new Set(modules.keys());
  if (!friend) rules.friendOnly.forEach(file => present.delete(file));
  const edges = new Map([...present].map(file => [file, new Set()]));
  const lazy = new Set();
  const violations = [];
  for (const file of present) {
    const data = modules.get(file);
    for (const { module, line, lazy: delayed, friend: guarded } of data.edges) {
      if (!friend && guarded) continue;
      const virtual = Object.hasOwn(rules.nativePackages, module);
      const targets = (virtual ? rules.nativePackages[module] : [module]).map(modulePath);
      for (const target of targets) {
        if (!friend && virtual && data.layer === 'adapter' && rules.friendOnly.includes(target)) continue;
        if (!present.has(target)) {
          violations.push({ file, line, message: `unresolved Lua dependency ${target || module}` });
          continue;
        }
        const layer = modules.get(target).layer;
        if ((virtual && data.layer !== 'adapter') || !rules.allowedLuaEdges[data.layer].includes(layer)) {
          violations.push({ file, line, message: `illegal layer edge ${data.layer} -> ${layer} (${target})` });
        }
        edges.get(file).add(target);
        if (delayed) lazy.add(`${file} -> ${target}`);
      }
    }
  }
  return { edges, lazy, violations };
}

// Tarjan's algorithm returns maximal strongly connected components.
export function components(edges) {
  const seen = new Map();
  const active = new Set();
  const stack = [];
  const result = [];
  function visit(node) {
    const index = seen.size;
    let low = index;
    seen.set(node, index);
    stack.push(node);
    active.add(node);
    for (const target of edges.get(node)) {
      if (!seen.has(target)) low = Math.min(low, visit(target));
      else if (active.has(target)) low = Math.min(low, seen.get(target));
    }
    if (low === index) {
      const component = [];
      let member;
      do {
        member = stack.pop();
        active.delete(member);
        component.push(member);
      } while (member !== node);
      if (component.length > 1 || edges.get(node).has(node)) result.push(component.sort());
    }
    return low;
  }
  for (const node of edges.keys()) if (!seen.has(node)) visit(node);
  return result.sort((a, b) => a[0].localeCompare(b[0]));
}

export function internalEdges(graph) {
  const result = [];
  for (const group of components(graph)) {
    const members = new Set(group);
    for (const file of group) {
      for (const target of graph.get(file)) {
        if (members.has(target)) result.push([file, target]);
      }
    }
  }
  return result;
}
