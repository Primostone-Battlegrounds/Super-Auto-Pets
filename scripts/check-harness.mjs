import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const AGENTS_FILE = 'AGENTS.md';
export const AGENTS_WARN_LINES = 120;
export const AGENTS_BLOCK_LINES = 200;

export const PROTECTED_EXACT = new Set([
  'scripts/check.sh', 'scripts/check-rules.sh', 'scripts/check-turtle.sh',
  'scripts/check-frozen-design.sh', 'scripts/check-design.mjs', 'scripts/design-contract.mjs',
  'scripts/check-quality.mjs', 'scripts/check-harness.mjs', 'scripts/verify-integration.sh',
  'scripts/ci-route.sh', 'scripts/acceptance-gate.mjs', 'scripts/record-acceptance.mjs',
  'scripts/product-release.mjs', 'scripts/verify-delivery.mjs', 'scripts/freeze-game.sh',
  'scripts/task-reference.mjs', 'scripts/art_fit/qa_gate.py',
  'tests/design-contract.test.mjs', 'tests/product-release.test.mjs', 'tests/harness-gate.test.mjs',
  'tests/art/check_pet_art_guard.py', 'tests/art/test_art_pipeline_qa.py',
  'tests/native/art-bible-layout.test.mjs', 'tests/native/turtle-asset-consistency.lua',
  'tests/native/turtle-native-faults.lua', 'tests/native/turtle-native-flow.lua',
  'tests/native/turtle-native-topology.test.mjs', 'tests/native/verify-turtle-native.mjs',
  'tests/turtle/test_art_106.lua', 'tests/turtle/test_art_v5_infra.lua',
  'tests/turtle/test_audio_ssot.lua', 'tests/turtle/test_engine.lua',
  'tests/turtle/test_matrix_106.lua', 'tests/turtle/test_portrait_pool_integrity.lua',
  'tests/turtle/test_solo_isolation.lua', 'tests/turtle/test_solo_room_perf.lua',
  'docs/architecture-baseline.json', 'docs/design/manifest.json',
  'platform/product-release.json', 'platform/toolchain-lock.json',
  'platform/achievement-config.json', 'tests/simulator/baseline.json',
]);

export const PROTECTED_PREFIXES = [
  '.githooks/', '.github/workflows/', '.github/actions/',
  'scripts/quality/', 'scripts/visual-gate/', 'tests/quality/',
  'docs/design/revisions/v2.0.0/', 'docs/specs/visual-targets/',
];

const IMMUTABLE_PREFIXES = ['docs/design/revisions/v2.0.0/'];
const IMMUTABLE_EXACT = new Set(['docs/architecture-baseline.json']);
const IGNORED_UNTRACKED_CACHE = /^scripts\/quality\/node_modules(?:\/|$)|(?:^|\/)__pycache__(?:\/|$)|\.pyc$/;
const FORBIDDEN_ENV = [
  'HARNESS_BASE', 'SAP_HARNESS_BASE', 'HARNESS_RESET',
  'SKIP_HARNESS', 'SKIP_PROTECTED_CHECK', 'ALLOW_PROTECTED_PATHS',
];
const AUTH_ENV = ['SAP_PROTECTED_AUTH_PATHS', 'SAP_PROTECTED_AUTH_SHA', 'SAP_PROTECTED_AUTH_REASON'];
const SHA40 = /^[0-9a-f]{40}$/;

function git(cwd, args, { allowFail = false } = {}) {
  const res = spawnSync('git', ['-C', cwd, ...args], { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 });
  if (res.status !== 0 && !allowFail) {
    throw new Error(res.stderr.trim() || res.error?.message || `git ${args[0]} failed`);
  }
  return res;
}

const gitOut = (cwd, args) => git(cwd, args).stdout.trim();
const gitZ = (cwd, args) => (git(cwd, args).stdout || '').split('\0').filter(Boolean);

export const normalizeRepoPath = file => file.replace(/\\/g, '/').replace(/^\.\//, '');

export function isProtectedPath(file) {
  const norm = normalizeRepoPath(file);
  return PROTECTED_EXACT.has(norm) || PROTECTED_PREFIXES.some(prefix => norm.startsWith(prefix));
}

function isImmutablePath(file) {
  const norm = normalizeRepoPath(file);
  return IMMUTABLE_EXACT.has(norm) || IMMUTABLE_PREFIXES.some(prefix => norm.startsWith(prefix));
}

export function countLines(text) {
  return text ? text.split(/\r\n|\n|\r/).length - Number(/[\r\n]$/.test(text)) : 0;
}

export function checkAgentsCapacity(cwd, file = AGENTS_FILE) {
  const full = path.isAbsolute(file) ? file : path.join(cwd, file);
  if (!fs.existsSync(full)) return { status: 'block', file, lines: 0, message: `Missing required index file: ${file}` };
  const lines = countLines(fs.readFileSync(full, 'utf8'));
  if (lines > AGENTS_BLOCK_LINES) {
    return { status: 'block', file, lines, message: `HARNESS_CAPACITY_BLOCKED file=${file} lines=${lines} (exceeds ${AGENTS_BLOCK_LINES}-line hard limit)` };
  }
  if (lines > AGENTS_WARN_LINES) {
    return { status: 'warn', file, lines, message: `HARNESS_CAPACITY_WARN file=${file} lines=${lines} (exceeds ${AGENTS_WARN_LINES}-line warning threshold; hard block at ${AGENTS_BLOCK_LINES})` };
  }
  return { status: 'ok', file, lines, message: `HARNESS_CAPACITY_OK file=${file} lines=${lines} warn=${AGENTS_WARN_LINES} block=${AGENTS_BLOCK_LINES}` };
}

function resolveTargetRef(cwd) {
  for (const ref of ['refs/remotes/origin/develop', 'refs/heads/develop', 'refs/remotes/origin/main', 'refs/heads/main']) {
    if (git(cwd, ['rev-parse', '--verify', '--quiet', `${ref}^{commit}`], { allowFail: true }).status === 0) return ref;
  }
  throw new Error('Cannot resolve trusted trunk ref (origin/develop, develop, origin/main, main)');
}

function resolveLockedBaseline(cwd) {
  const targetRef = resolveTargetRef(cwd);
  const targetTip = gitOut(cwd, ['rev-parse', `${targetRef}^{commit}`]);
  const headSha = gitOut(cwd, ['rev-parse', 'HEAD']);
  const currentMergeBase = gitOut(cwd, ['merge-base', targetRef, 'HEAD']);
  const sym = git(cwd, ['symbolic-ref', '--short', 'HEAD'], { allowFail: true });
  const branch = sym.status === 0 ? sym.stdout.trim() : 'DETACHED';

  // Trunk-reachable detached HEAD (e.g. CI checkout or detached inspection of trunk) never poisons a shared lock.
  if (branch === 'DETACHED' && currentMergeBase === headSha) {
    return { baseSha: headSha, headSha, targetRef, branch, locked: 'detached-trunk' };
  }

  // Per-worktree git-dir isolates linked worktrees from one another.
  const locksDir = path.join(path.resolve(cwd, gitOut(cwd, ['rev-parse', '--git-dir'])), 'harness-locks');
  const lockFile = path.join(locksDir, `${createHash('sha256').update(branch).digest('hex').slice(0, 16)}.json`);
  const isTrunkAtTip = (branch === 'develop' || branch === 'main') && headSha === targetTip;

  const writeLock = baseSha => {
    fs.mkdirSync(locksDir, { recursive: true });
    if (fs.existsSync(lockFile)) fs.unlinkSync(lockFile);
    fs.writeFileSync(lockFile, JSON.stringify({ schema: 1, branch, targetRef, baseSha, lockedAt: new Date().toISOString() }, null, 2) + '\n');
    if (!isTrunkAtTip) fs.chmodSync(lockFile, 0o444);
  };

  if (!fs.existsSync(lockFile)) {
    writeLock(currentMergeBase);
    return { baseSha: currentMergeBase, headSha, targetRef, branch, locked: 'created' };
  }

  const locked = JSON.parse(fs.readFileSync(lockFile, 'utf8'));
  if (!SHA40.test(locked.baseSha ?? '')) throw new Error(`Corrupt harness baseline lock at ${lockFile}; refusing to proceed`);
  if (isTrunkAtTip) {
    if (locked.baseSha !== headSha) writeLock(headSha);
    return { baseSha: headSha, headSha, targetRef, branch, locked: 'trunk' };
  }
  if (git(cwd, ['merge-base', '--is-ancestor', locked.baseSha, 'HEAD'], { allowFail: true }).status !== 0) {
    throw new Error(`Baseline drift/rebase detected: locked baseline ${locked.baseSha} is not an ancestor of HEAD ${headSha}. Verify via trusted integration (git show origin/develop:scripts/verify-integration.sh | sh).`);
  }
  if (locked.baseSha !== currentMergeBase) {
    throw new Error(`Trunk sync/rebase detected: locked baseline ${locked.baseSha} differs from merge-base ${currentMergeBase} (${targetRef}). Verify via trusted integration (git show origin/develop:scripts/verify-integration.sh | sh).`);
  }
  return { baseSha: locked.baseSha, headSha, targetRef, branch, locked: 'existing' };
}

export function collectChangedPaths(cwd, baseSha) {
  // Omit --exclude-standard on untracked scan so .gitignore edits cannot hide files in protected directories.
  const untracked = gitZ(cwd, ['ls-files', '--others', '-z']).filter(file => !IGNORED_UNTRACKED_CACHE.test(normalizeRepoPath(file)));
  const surfaces = [
    ['committed', gitZ(cwd, ['diff', '--name-only', '--no-renames', '-z', baseSha, 'HEAD'])],
    ['staged', gitZ(cwd, ['diff', '--cached', '--name-only', '--no-renames', '-z'])],
    ['unstaged', gitZ(cwd, ['diff', '--name-only', '--no-renames', '-z'])],
    ['untracked', untracked],
  ];
  const byPath = new Map();
  for (const [surface, files] of surfaces) {
    for (const raw of files) {
      const file = normalizeRepoPath(raw);
      const set = byPath.get(file) ?? new Set();
      set.add(surface);
      byPath.set(file, set);
    }
  }
  return [...byPath.entries()].map(([file, set]) => ({ path: file, surfaces: [...set] })).sort((a, b) => a.path.localeCompare(b.path));
}

function parseAuthorization(rawPaths, rawSha, rawReason, headSha) {
  if (!rawPaths) return { authorized: new Set(), reason: '' };
  if (!rawReason || !rawReason.trim()) throw new Error('Protected-path authorization requires a non-empty reason');
  if (!SHA40.test(rawSha ?? '') || rawSha !== headSha) {
    throw new Error(`Protected-path authorization SHA must strictly match HEAD (${headSha})`);
  }
  const entries = rawPaths.split(',').map(item => item.trim());
  if (!entries.length || entries.some(item => !item || /[*?[\]\\]|(?:^|\/)\.\.(?:\/|$)|^\/|\/$/.test(item))) {
    throw new Error('Wildcards, directories, or invalid paths are forbidden in protected-path authorization');
  }
  const normalized = entries.map(normalizeRepoPath);
  const frozen = normalized.find(isImmutablePath);
  if (frozen) throw new Error(`Frozen immutable contract cannot be authorized: ${frozen}`);
  return { authorized: new Set(normalized), reason: rawReason.trim() };
}

export function evaluateProtectedPaths(changed, auth) {
  const authorizedHits = [];
  const blockedHits = [];
  for (const hit of changed.filter(entry => isProtectedPath(entry.path))) {
    const cleanCommittedOnly = hit.surfaces.length === 1 && hit.surfaces[0] === 'committed';
    if (cleanCommittedOnly && !isImmutablePath(hit.path) && auth.authorized.has(hit.path)) authorizedHits.push(hit);
    else blockedHits.push(hit);
  }
  return { blockedHits, authorizedHits };
}

function checkForbiddenEnv(env, extraForbidden = []) {
  for (const key of [...FORBIDDEN_ENV, ...extraForbidden]) {
    if (env[key] !== undefined && env[key] !== '') {
      throw new Error(`Override via environment variable ${key} is forbidden in this mode`);
    }
  }
}

function parseIntegrateArgs(args) {
  const [baseSha, ...rest] = args;
  if (!SHA40.test(baseSha ?? '')) {
    throw new Error('Usage: integrate <40-hex-trusted-base-sha> [--authorized-paths p1,p2 --authorized-sha <sha> --authorized-reason <text>]');
  }
  const opts = { paths: '', sha: '', reason: '' };
  for (let i = 0; i < rest.length; i++) {
    if (rest[i] === '--authorized-paths' && i + 1 < rest.length) opts.paths = rest[++i];
    else if (rest[i] === '--authorized-sha' && i + 1 < rest.length) opts.sha = rest[++i];
    else if (rest[i] === '--authorized-reason' && i + 1 < rest.length) opts.reason = rest[++i];
    else throw new Error(`Unknown integrate argument: ${rest[i]}`);
  }
  return { baseSha, opts };
}

function emitCapacity(result) {
  if (result.status === 'ok') console.log(result.message);
  else console.error(result.message);
  return result.status !== 'block';
}

export function runCli(argv = process.argv.slice(2), cwd = process.cwd(), env = process.env) {
  const [mode, ...rest] = argv;
  if (!['capacity', 'protected', 'check', 'integrate'].includes(mode)) {
    throw new Error('Usage: node scripts/check-harness.mjs <check|capacity [file]|protected|integrate <base-sha>>');
  }
  if (mode === 'capacity') {
    if (rest.length > 1) throw new Error('Usage: node scripts/check-harness.mjs capacity [file]');
    return emitCapacity(checkAgentsCapacity(cwd, rest[0] ?? AGENTS_FILE)) ? 0 : 1;
  }

  checkForbiddenEnv(env, mode === 'integrate' ? AUTH_ENV : []);
  const capacityOk = (mode === 'check' || mode === 'integrate') ? emitCapacity(checkAgentsCapacity(cwd, AGENTS_FILE)) : true;

  let baseSha;
  let headSha;
  let targetLabel;
  let auth;

  if (mode === 'integrate') {
    const parsed = parseIntegrateArgs(rest);
    baseSha = parsed.baseSha;
    headSha = gitOut(cwd, ['rev-parse', 'HEAD']);
    if (git(cwd, ['merge-base', '--is-ancestor', baseSha, 'HEAD'], { allowFail: true }).status !== 0) {
      throw new Error(`Trusted baseline ${baseSha} is not an ancestor of HEAD ${headSha}`);
    }
    targetLabel = 'trusted-baseline';
    auth = parseAuthorization(parsed.opts.paths, parsed.opts.sha, parsed.opts.reason, headSha);
  } else {
    if (rest.length > 0) {
      throw new Error(`Arguments (${rest.join(' ')}) are forbidden in ${mode} mode; baseline SHA is auto-locked and cannot be overridden or reset`);
    }
    const lock = resolveLockedBaseline(cwd);
    baseSha = lock.baseSha;
    headSha = lock.headSha;
    targetLabel = `${lock.targetRef} (${lock.locked})`;
    auth = parseAuthorization(env.SAP_PROTECTED_AUTH_PATHS, env.SAP_PROTECTED_AUTH_SHA, env.SAP_PROTECTED_AUTH_REASON, headSha);
  }

  const { blockedHits, authorizedHits } = evaluateProtectedPaths(collectChangedPaths(cwd, baseSha), auth);
  if (blockedHits.length > 0) {
    console.error(`HARNESS_PROTECTED_BLOCKED base=${baseSha} head=${headSha} violations=${blockedHits.length}`);
    for (const hit of blockedHits) console.error(`  - ${hit.path} [${hit.surfaces.join(', ')}]`);
    return 1;
  }
  if (authorizedHits.length > 0) {
    console.log(`HARNESS_PROTECTED_AUTHORIZED base=${baseSha} head=${headSha} paths=${authorizedHits.map(h => h.path).join(',')} reason=${JSON.stringify(auth.reason)} (independent review required)`);
  } else {
    console.log(`HARNESS_PROTECTED_OK base=${baseSha} head=${headSha} target=${targetLabel}`);
  }
  return capacityOk ? 0 : 1;
}

const isEntry = process.argv[1] === '-' ||
  (Boolean(process.argv[1]) && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url));

if (isEntry) {
  try {
    process.exitCode = runCli();
  } catch (error) {
    console.error(`HARNESS_ERROR: ${error.message}`);
    process.exitCode = 1;
  }
}
