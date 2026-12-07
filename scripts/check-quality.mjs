import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { performance } from 'node:perf_hooks';
import { SOLO_WIDGET_BUDGET_CAP } from '../platform/turtle_solo_layout.mjs';
import { category, components, internalEdges, isJs, isLua, luaGraph, measureJs, measureLua } from './quality/measure.mjs';

const policyPath = 'scripts/quality/rules.json';
const frozenPath = 'docs/architecture-baseline.json';
const installedPolicy = fs.readFileSync(new URL('./quality/rules.json', import.meta.url), 'utf8');
let config;
let policySource;
const profiles = ['solo', 'with-friend'];
const cache = new Map();
const luaCache = new Map();

function git(args, options = {}) {
  const result = spawnSync('git', args, { maxBuffer: 96 * 1024 * 1024, ...options });
  if (result.status !== 0) throw new Error(result.error?.message || result.stderr.toString().trim() || `git ${args[0]} failed`);
  return result.stdout;
}

function commit(ref) {
  return git(['rev-parse', '--verify', '--end-of-options', `${ref}^{commit}`]).toString().trim();
}

function fields(buffer) {
  return buffer.toString('utf8').split('\0').slice(0, -1);
}

function tree(ref) {
  return new Map(fields(git(['ls-tree', '-rlz', ref])).flatMap(entry => {
    const tab = entry.indexOf('\t');
    const [mode, type, oid, bytes] = entry.slice(0, tab).trim().split(/\s+/);
    return type === 'blob' ? [[entry.slice(tab + 1), { mode, oid, bytes: Number(bytes) }]] : [];
  }));
}

function fillBlobs(entries) {
  const ids = [...new Set(entries.map(({ oid }) => oid))].filter(oid => !cache.has(oid));
  if (!ids.length) return;
  const data = git(['cat-file', '--batch'], { input: ids.join('\n') + '\n' });
  let offset = 0;
  for (const oid of ids) {
    const newline = data.indexOf(10, offset);
    const [actual, kind, size] = data.toString('ascii', offset, newline).split(' ');
    if (actual !== oid || kind !== 'blob') throw new Error(`could not read Git blob ${oid}`);
    const start = newline + 1;
    offset = start + Number(size) + 1;
    cache.set(oid, data.toString('utf8', start, offset - 1));
  }
}

const text = entry => cache.get(entry.oid);
const attrs = file => /(?:^|\/)\.gitattributes$/.test(file);
const lfsPointer = /^version https:\/\/git-lfs\.github\.com\/spec\/v1\r?\n(?:ext-[^\r\n]+\r?\n)*oid sha256:[0-9a-f]{64}\r?\nsize \d+\s*$/;

function usePolicy(files) {
  const policy = files.get(policyPath);
  if (policy) fillBlobs([policy]);
  policySource = policy ? text(policy) : installedPolicy;
  config = JSON.parse(policySource);
}

function inspect(ref, files, lanes, lfsFiles = files.keys()) {
  const lfsCandidates = [...lfsFiles].filter(file => file === '.lfsconfig' || attrs(file) || files.get(file)?.bytes <= 1024);
  const lfs = [];
  const lua = new Map();
  const js = new Map();
  const failures = [];
  const measured = [...files].filter(([file]) => (lanes.lua && isLua(file)) || (lanes.js && isJs(file)));
  fillBlobs([...measured.map(([, entry]) => entry), ...lfsCandidates.flatMap(file => files.has(file) ? [files.get(file)] : [])]);
  for (const file of lfsCandidates) {
    if (!files.has(file)) continue;
    const source = text(files.get(file));
    const attrUsesLfs = attrs(file) && source.split(/\r?\n/).some(line => /^\s*[^#\s].*\bfilter=lfs(?:\s|$)/.test(line));
    if (file === '.lfsconfig' || attrUsesLfs || lfsPointer.test(source)) lfs.push(file);
  }
  for (const [file, entry] of measured) {
    try {
      if (entry.mode === '120000') throw new Error('production module is a symlink');
      if (isLua(file)) {
        const key = `${entry.oid}:${file}`;
        if (!luaCache.has(key)) luaCache.set(key, measureLua(file, text(entry), config));
        lua.set(file, luaCache.get(key));
      } else {
        js.set(file, measureJs(file, text(entry), files));
      }
    } catch (error) {
      failures.push({ file, line: error.line ?? error.loc?.line ?? 1, message: error.message });
    }
  }
  const graphs = lanes.lua ? profiles.map(profile => luaGraph(lua, config, profile === 'with-friend')) : [];
  return { ref, files, lfs, lua, js, graphs, failures };
}

function diff(base, head) {
  return fields(git(['diff', '--numstat', '--no-renames', '-z', base, head, '--'])).map(entry => {
    const [adds, dels, ...name] = entry.split('\t');
    return { file: name.join('\t'), lines: adds === '-' ? 0 : Number(adds) + Number(dels), binary: adds === '-' };
  });
}

function budget(changes) {
  const totals = {};
  for (const change of changes) {
    const kind = category(change.file, config);
    const stats = totals[kind] ??= { files: 0, lines: 0, binary: 0 };
    stats.files++;
    stats.lines += change.lines;
    stats.binary += Number(change.binary);
  }
  return totals;
}

function compareFunctions(file, before, after, errors) {
  const limit = config.limits.complexity;
  const remaining = [...before];
  const changed = after.filter(metric => {
    const exact = remaining.findIndex(old => old.name === metric.name && old.hash === metric.hash);
    if (exact < 0) return true;
    remaining.splice(exact, 1);
    return false;
  });
  // Exact matches preserve old allowances even when an identical-name callback is inserted before them.
  for (const metric of changed.sort((a, b) => b.complexity - a.complexity)) {
    const candidates = remaining.filter(old => old.name === metric.name);
    const old = candidates.sort((a, b) => b.complexity - a.complexity)[0];
    if (old) remaining.splice(remaining.indexOf(old), 1);
    const ceiling = Math.max(limit, old?.complexity ?? 0);
    if (metric.complexity > ceiling) {
      errors.push(`${file}:${metric.line}: ${metric.name} cyclomatic complexity ${metric.complexity} > ${ceiling}`);
    }
  }
}

function newWarnings(before, after) {
  const counts = new Map();
  const key = ({ file, message }) => JSON.stringify([file, message]);
  for (const warning of before) counts.set(key(warning), (counts.get(key(warning)) ?? 0) + 1);
  return after.filter(warning => {
    const count = counts.get(key(warning)) ?? 0;
    counts.set(key(warning), count - 1);
    return count <= 0;
  });
}

function warnings(snapshot) {
  return [...snapshot.failures, ...[...snapshot.lua, ...snapshot.js].flatMap(([file, data]) =>
    data.warnings.map(warning => ({ file, ...warning })))];
}

function ratchet(before, after, errors) {
  for (const [file, data] of [...after.lua, ...after.js]) {
    if (data.layer === 'assets') continue;
    const old = before.lua.get(file) ?? before.js.get(file);
    const ceiling = Math.max(config.limits.moduleLines, old?.lines ?? 0);
    if (data.lines > ceiling) errors.push(`${file}: module lines ${data.lines} > ${ceiling}`);
    if (data.functions) compareFunctions(file, old?.functions ?? [], data.functions, errors);
  }
  const report = (added, profile = '') => {
    for (const { file, line, message } of added) errors.push(`${file}:${line}: ${profile}${message}`);
  };
  report(newWarnings(warnings(before), warnings(after)));
  after.graphs.forEach((graph, index) => {
    const baseGraph = before.graphs[index];
    report(newWarnings(baseGraph.violations, graph.violations), `[${profiles[index]}] `);
    const existing = new Set(internalEdges(baseGraph.edges).map(edge => JSON.stringify(edge)));
    for (const edge of internalEdges(graph.edges)) {
      if (!existing.has(JSON.stringify(edge))) {
        errors.push(`[${profiles[index]}] new cyclic Lua edge ${edge.join(' -> ')}`);
      }
    }
  });
}

function describe(snapshot) {
  const graphReports = snapshot.graphs.map((graph, index) => {
    const fanIn = new Map([...graph.edges.keys()].map(file => [file, 0]));
    for (const targets of graph.edges.values()) {
      for (const target of targets) fanIn.set(target, fanIn.get(target) + 1);
    }
    const nodes = Object.fromEntries([...graph.edges].map(([file, targets]) =>
      [file, { fanIn: fanIn.get(file), fanOut: targets.size, dependencies: [...targets].sort() }]));
    return [profiles[index], { nodes, deferredEdges: [...graph.lazy].sort(), cycles: components(graph.edges), violations: graph.violations }];
  });
  const grouped = {};
  for (const [file, { bytes }] of snapshot.files) {
    const kind = category(file, config);
    const group = grouped[kind] ??= { files: 0, bytes: 0 };
    group.files++;
    group.bytes += bytes;
  }
  const withoutHashes = ({ functions, edges, ...data }) => ({ ...data, functionCount: functions.length,
    maxSpan: Math.max(0, ...functions.map(metric => metric.span)),
    maxComplexity: Math.max(0, ...functions.map(metric => metric.complexity)),
    overComplexity: functions.filter(metric => metric.complexity > config.limits.complexity).map(({ hash, ...metric }) => metric) });
  const sources = ['check-quality.mjs', 'quality/measure.mjs', 'quality/rules.json', 'quality/package-lock.json'];
  const tool = Object.fromEntries(sources.map(file => [file,
    createHash('sha256').update(file === 'quality/rules.json' ? policySource : fs.readFileSync(new URL(file, import.meta.url))).digest('hex')]));
  const versions = JSON.parse(fs.readFileSync(new URL('./quality/package.json', import.meta.url), 'utf8')).dependencies;
  return {
    schema: 1, revision: snapshot.ref, node: process.version, parsers: versions, tool, files: grouped, lfs: snapshot.lfs,
    lua: Object.fromEntries([...snapshot.lua].map(([file, data]) => [file, withoutHashes(data)])),
    js: Object.fromEntries(snapshot.js), graphs: Object.fromEntries(graphReports), parseFailures: snapshot.failures,
  };
}

function nativeBudget(directory, revision) {
  const head = commit(revision ?? 'HEAD');
  usePolicy(tree(head));
  const sourceTree = git(['rev-parse', `${head}^{tree}`]).toString().trim();
  const build = JSON.parse(fs.readFileSync(path.join(directory, 'BUILD.json'), 'utf8'));
  const gil = fs.readFileSync(path.join(directory, 'super-auto-pets.gil'));
  const digest = createHash('sha256').update(gil).digest('hex');
  if (build.sourceRevision !== head || build.sourceTree !== sourceTree ||
      build.sha256 !== digest || build.bytes !== gil.length || !build.readback?.startsWith('TURTLE_READBACK_OK ')) {
    throw new Error('Native budget requires the verified GIL and matching BUILD.json from the candidate revision');
  }
  const sizes = Object.values(build.scriptSizes ?? {});
  if (!sizes.length || sizes.some(size => !Number.isSafeInteger(size) || size < 1) ||
      sizes.reduce((sum, size) => sum + size, 0) !== build.totalLuaBytes) {
    throw new Error('Incomplete native Lua size evidence');
  }
  const controlCounts = [build.controlCount, build.overlayControlCount];
  const singleRoot = build.uiTopology?.mode === 'single-authored-root';
  if (!Number.isSafeInteger(build.controlCount) || build.controlCount < 1 ||
      !Number.isSafeInteger(build.overlayControlCount) || (singleRoot ? build.overlayControlCount !== 0 : build.overlayControlCount < 1) ||
      controlCounts.reduce((sum, count) => sum + count, 0) !== build.totalControlCount) {
    throw new Error('Incomplete native UI control count evidence');
  }
  const metrics = {
    controls: Math.max(...controlCounts),
    children: build.maxChildren,
    scriptBytes: Math.max(...sizes),
    totalLuaBytes: build.totalLuaBytes,
    gilBytes: gil.length,
  };
  console.log(JSON.stringify({ head, sourceTree, buildProfile: build.buildProfile, sha256: digest, ...metrics }));
  const budgets = singleRoot ? { ...config.nativeBudgets, controls: SOLO_WIDGET_BUDGET_CAP } : config.nativeBudgets;
  for (const [metric, value] of Object.entries(metrics)) {
    const limit = budgets[metric];
    if (!Number.isSafeInteger(limit) || limit < 1) throw new Error(`Invalid native budget rule for ${metric}`);
    if (!Number.isSafeInteger(value) || value < 1 || value > limit) {
      console.error(`Native budget failed: ${metric} ${value} (maximum ${limit})`);
      process.exitCode = 1;
    }
  }
}

function main([mode, first, second, ...extra]) {
  if (!['pr', 'snapshot', 'native'].includes(mode) || !first || extra.length || (mode === 'snapshot' && second)) {
    throw new Error('Usage: node scripts/check-quality.mjs pr <BASE> [HEAD] | snapshot <REV> | native <candidate-dir> [HEAD]');
  }
  if (mode === 'native') {
    nativeBudget(first, second);
    return;
  }
  const start = performance.now();
  const base = commit(first);
  const baseFiles = tree(base);
  if (mode === 'snapshot') {
    usePolicy(baseFiles);
    const result = inspect(base, baseFiles, { lua: true, js: true });
    console.log(JSON.stringify(describe(result), null, 2));
    console.error(`Quality snapshot ${base.slice(0, 12)}: ${Math.round(performance.now() - start)} ms`);
    if (result.failures.length || result.lfs.length) process.exitCode = 1;
    return;
  }

  const head = commit(second ?? 'HEAD');
  try {
    git(['merge-base', '--is-ancestor', base, head]);
  } catch {
    throw new Error(`BASE ${base} must be an ancestor of candidate ${head}; fetch and integrate the target branch`);
  }
  const changes = diff(base, head);
  const headFiles = tree(head);
  const changed = changes.map(({ file }) => file);
  usePolicy(headFiles);
  if (baseFiles.has(policyPath) && !headFiles.has(policyPath)) throw new Error('The quality rule configuration is required');
  const inputsChanged = changed.some(file => /^scripts\/(?:check-quality\.mjs|quality\/)/.test(file));
  const lanes = { lua: inputsChanged || changed.some(isLua), js: inputsChanged || changed.some(file => isJs(file) || !headFiles.has(file)) };
  const before = inspect(base, baseFiles, lanes, []);
  const after = inspect(head, headFiles, lanes, changed);
  const totals = budget(changes);
  const errors = after.lfs.map(file => `${file}: Git LFS is forbidden`);
  const frozen = baseFiles.get(frozenPath);
  if (frozen && frozen.oid !== headFiles.get(frozenPath)?.oid) errors.push(`${frozenPath}: original observation is immutable`);
  const production = totals.production ?? { files: 0, lines: 0, binary: 0 };
  const exception = (process.env.SAP_PR_BODY ?? '').match(/^Quality-Exception:[ \t]*(atomic|mechanical|generated)[ \t]+-[ \t]+(\S[^\r\n]*)\r?$/m);
  const overBudget = production.lines > config.limits.prLines || production.files > config.limits.prFiles || production.binary > 0;
  if (overBudget && !exception) errors.push(`PR production budget exceeded: ${production.lines}/${config.limits.prLines} lines, ${production.files}/${config.limits.prFiles} files, ${production.binary} binary; split or document Quality-Exception`);
  if (overBudget && exception) console.log(`PR production budget exception (${exception[1]}): ${exception[2].trim()}; independent review required`);
  ratchet(before, after, errors);
  console.log(JSON.stringify({ base, head, changed: totals, checked: lanes,
    elapsedMs: Math.round(performance.now() - start) }));
  for (const error of errors) console.error(error);
  if (errors.length) process.exitCode = 1;
}

try {
  main(process.argv.slice(2));
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
