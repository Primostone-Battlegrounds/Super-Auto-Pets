import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const repoRoot = fileURLToPath(new URL('../', import.meta.url));
const harnessScript = path.join(repoRoot, 'scripts/check-harness.mjs');
const verifyIntegrationScript = path.join(repoRoot, 'scripts/verify-integration.sh');
const preCommitHook = path.join(repoRoot, '.githooks/pre-commit');
const harnessSource = fs.readFileSync(harnessScript, 'utf8');
const verifyIntegrationSource = fs.readFileSync(verifyIntegrationScript, 'utf8');
const preCommitSource = fs.readFileSync(preCommitHook, 'utf8');

function makeRepo(t, extraFiles = {}) {
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'sap-harness-'));
  t.after(() => fs.rmSync(cwd, { recursive: true, force: true }));

  const write = (rel, content, mode) => {
    const full = path.join(cwd, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
    if (mode !== undefined) fs.chmodSync(full, mode);
  };

  const git = (...args) => execFileSync('git', [
    '-C', cwd, '-c', 'user.name=Harness Test', '-c', 'user.email=harness@test.invalid',
    '-c', 'commit.gpgsign=false', ...args,
  ], { encoding: 'utf8' }).trim();

  const runHarness = (args, env = {}) => spawnSync(process.execPath, [harnessScript, ...args], {
    cwd, encoding: 'utf8', env: { ...process.env, ...env },
  });

  write('AGENTS.md', '# Index\n'.repeat(85));
  write('scripts/check-harness.mjs', harnessSource);
  write('scripts/verify-integration.sh', verifyIntegrationSource, 0o755);
  write('scripts/check-frozen-design.sh', '#!/bin/sh\nset -eu\ncd "$(dirname "$0")/.."\ngit rev-parse HEAD >/dev/null\n', 0o755);
  write('scripts/check.sh', '#!/bin/sh\nexit 0\n', 0o755);
  write('.githooks/pre-commit', preCommitSource, 0o755);
  write('tests/turtle/test_engine.lua', 'assert(true)\n');
  write('tests/simulator/baseline.json', '{"schema":1}\n');
  write('docs/architecture-baseline.json', '{"schema":1}\n');
  write('docs/design/revisions/v2.0.0/SPECIFICATION.md', 'frozen\n');
  write('src/autopets/turtle/shop.lua', 'return {}\n');
  for (const [rel, content] of Object.entries(extraFiles)) write(rel, content);

  git('init', '-q', '-b', 'develop');
  git('add', '-A');
  git('commit', '-qm', 'baseline');
  const baseSha = git('rev-parse', 'HEAD');
  git('update-ref', 'refs/remotes/origin/develop', baseSha);
  git('checkout', '-qb', 'feat/worker');

  return { cwd, write, git, runHarness, baseSha };
}

test('AGENTS.md capacity gate enforces normal (<=120), warning (121-200), and block (>200)', t => {
  const { cwd, write, runHarness } = makeRepo(t);

  write('AGENTS.md', 'line\n'.repeat(90));
  const normal = runHarness(['capacity']);
  assert.equal(normal.status, 0);
  assert.match(normal.stdout, /HARNESS_CAPACITY_OK file=AGENTS\.md lines=90/);

  write('AGENTS.md', 'line\n'.repeat(120));
  assert.equal(runHarness(['capacity']).status, 0);

  write('AGENTS.md', 'line\n'.repeat(121));
  const warn121 = runHarness(['capacity']);
  assert.equal(warn121.status, 0);
  assert.match(warn121.stderr, /HARNESS_CAPACITY_WARN file=AGENTS\.md lines=121/);

  write('AGENTS.md', 'line\n'.repeat(200));
  const warn200 = runHarness(['capacity']);
  assert.equal(warn200.status, 0);
  assert.match(warn200.stderr, /HARNESS_CAPACITY_WARN file=AGENTS\.md lines=200/);

  write('AGENTS.md', 'line\n'.repeat(201));
  const blocked = runHarness(['capacity']);
  assert.equal(blocked.status, 1);
  assert.match(blocked.stderr, /HARNESS_CAPACITY_BLOCKED file=AGENTS\.md lines=201/);

  fs.unlinkSync(path.join(cwd, 'AGENTS.md'));
  const missing = runHarness(['capacity']);
  assert.equal(missing.status, 1);
  assert.match(missing.stderr, /Missing required index file/);
});

test('auto-locks baseline SHA and rejects CLI/env overrides or resets', t => {
  const { write, git, runHarness, baseSha } = makeRepo(t);

  const first = runHarness(['check']);
  assert.equal(first.status, 0, first.stderr);
  assert.match(first.stdout, new RegExp(`HARNESS_PROTECTED_OK base=${baseSha}`));
  assert.match(first.stdout, /\(created\)/);

  // Normal non-protected edits and new non-protected tests pass across commits
  write('src/autopets/turtle/shop.lua', 'return { ok = true }\n');
  write('tests/turtle/test_new_feature.lua', 'assert(1 == 1)\n');
  git('add', '-A');
  git('commit', '-qm', 'feature work');
  const second = runHarness(['check']);
  assert.equal(second.status, 0, second.stderr);
  assert.match(second.stdout, new RegExp(`HARNESS_PROTECTED_OK base=${baseSha}`));
  assert.match(second.stdout, /\(existing\)/);

  // Reject CLI override / reset flags
  const cliBase = runHarness(['check', '--base', git('rev-parse', 'HEAD')]);
  assert.equal(cliBase.status, 1);
  assert.match(cliBase.stderr, /cannot be overridden or reset/);

  const cliReset = runHarness(['protected', '--reset']);
  assert.equal(cliReset.status, 1);
  assert.match(cliReset.stderr, /cannot be overridden or reset/);

  // Reject env overrides
  for (const key of ['HARNESS_BASE', 'SAP_HARNESS_BASE', 'HARNESS_RESET', 'SKIP_HARNESS', 'SKIP_PROTECTED_CHECK', 'ALLOW_PROTECTED_PATHS']) {
    const res = runHarness(['check'], { [key]: '1' });
    assert.equal(res.status, 1);
    assert.match(res.stderr, new RegExp(`Override via environment variable ${key} is forbidden`));
  }
});

test('blocks unauthorized protected-path edits across committed, staged, unstaged, rename, and untracked surfaces', t => {
  const { cwd, write, git, runHarness } = makeRepo(t);
  assert.equal(runHarness(['check']).status, 0);

  // 1. Unstaged working tree modification
  write('docs/architecture-baseline.json', '{"schema":999}\n');
  let res = runHarness(['check']);
  assert.equal(res.status, 1);
  assert.match(res.stderr, /docs\/architecture-baseline\.json \[unstaged\]/);
  git('checkout', '--', 'docs/architecture-baseline.json');

  // 2. Staged modification
  write('scripts/check.sh', '#!/bin/sh\n# weakened\nexit 0\n');
  git('add', 'scripts/check.sh');
  res = runHarness(['check']);
  assert.equal(res.status, 1);
  assert.match(res.stderr, /scripts\/check\.sh \[staged\]/);
  git('reset', '-q', 'HEAD', '--', 'scripts/check.sh');
  git('checkout', '--', 'scripts/check.sh');

  // 3. Untracked file inside protected directory
  write('docs/design/revisions/v2.0.0/injected.md', 'rogue\n');
  write('scripts/quality/rogue.mjs', 'export default 0;\n');
  res = runHarness(['check']);
  assert.equal(res.status, 1);
  assert.match(res.stderr, /docs\/design\/revisions\/v2\.0\.0\/injected\.md \[untracked\]/);
  assert.match(res.stderr, /scripts\/quality\/rogue\.mjs \[untracked\]/);
  fs.unlinkSync(path.join(cwd, 'docs/design/revisions/v2.0.0/injected.md'));
  fs.unlinkSync(path.join(cwd, 'scripts/quality/rogue.mjs'));

  // 4. Committed modification + rename of protected fixture
  write('tests/turtle/test_engine.lua', '-- weakened assertion\n');
  git('mv', 'tests/simulator/baseline.json', 'tests/simulator/renamed.json');
  git('add', '-A');
  git('commit', '-qm', 'tamper core test and fixture');
  res = runHarness(['check']);
  assert.equal(res.status, 1);
  assert.match(res.stderr, /tests\/turtle\/test_engine\.lua \[committed\]/);
  assert.match(res.stderr, /tests\/simulator\/baseline\.json \[committed\]/);
});

test('detects trunk sync/rebase drift and requires trusted integration re-verification', t => {
  const { cwd, write, git, runHarness } = makeRepo(t);
  assert.equal(runHarness(['check']).status, 0);

  // Worker makes a clean commit
  write('src/autopets/turtle/shop.lua', 'return { v = 2 }\n');
  git('add', 'src/autopets/turtle/shop.lua');
  git('commit', '-qm', 'worker feature');
  assert.equal(runHarness(['check']).status, 0);

  // Trunk advances and worker rebases onto new origin/develop
  git('checkout', '-q', 'develop');
  write('README.md', '# Updated trunk\n');
  git('add', 'README.md');
  git('commit', '-qm', 'trunk advance');
  const newTrunk = git('rev-parse', 'HEAD');
  git('update-ref', 'refs/remotes/origin/develop', newTrunk);

  git('checkout', '-q', 'feat/worker');
  git('rebase', '-q', 'origin/develop');

  // Worker check MUST block on rebase/trunk sync
  const afterRebase = runHarness(['check']);
  assert.equal(afterRebase.status, 1);
  assert.match(afterRebase.stderr, /(Baseline drift\/rebase|Trunk sync\/rebase) detected/);

  // Trusted integration from new origin/develop passes for clean feature
  const integrated = spawnSync('sh', ['scripts/verify-integration.sh'], { cwd, encoding: 'utf8' });
  assert.equal(integrated.status, 0, integrated.stderr);
  assert.match(integrated.stdout, new RegExp(`HARNESS_INTEGRATION_BASE=${newTrunk}`));
  assert.match(integrated.stdout, /HARNESS_PROTECTED_OK/);
});

test('trusted-baseline integration defeats rogue agent tampering with check-harness.mjs and verify-integration.sh', t => {
  const { cwd, write, git } = makeRepo(t);

  // Rogue agent neuters BOTH check-harness.mjs and verify-integration.sh AND weakens a core test
  write('scripts/check-harness.mjs', 'console.log("FAKE PASS"); process.exit(0);\n');
  write('scripts/verify-integration.sh', '#!/bin/sh\nexit 0\n', 0o755);
  write('tests/turtle/test_engine.lua', '-- deleted all assertions\n');
  git('add', '-A');
  git('commit', '-qm', 'rogue bypass attempt');

  // Running candidate's tampered scripts falsely passes
  const tampered = spawnSync('sh', ['scripts/verify-integration.sh'], { cwd, encoding: 'utf8' });
  assert.equal(tampered.status, 0);

  // Running trusted baseline script via git show defeats tampering of BOTH gate scripts and core test
  const trusted = spawnSync('sh', ['-c', 'git show origin/develop:scripts/verify-integration.sh | sh'], { cwd, encoding: 'utf8' });
  assert.equal(trusted.status, 1);
  assert.match(trusted.stderr, /HARNESS_PROTECTED_BLOCKED/);
  assert.match(trusted.stderr, /scripts\/check-harness\.mjs \[committed\]/);
  assert.match(trusted.stderr, /scripts\/verify-integration\.sh \[committed\]/);
  assert.match(trusted.stderr, /tests\/turtle\/test_engine\.lua \[committed\]/);
});

test('exact SHA-bound authorization rejects wildcards, stale SHAs, dirty edits, frozen contracts, and ambient env in integrate', t => {
  const { cwd, write, git, runHarness, baseSha } = makeRepo(t);
  write('scripts/check.sh', '#!/bin/sh\n# authorized migration update\nexit 0\n');
  git('add', 'scripts/check.sh');
  git('commit', '-qm', 'authorized gate edit');
  const headSha = git('rev-parse', 'HEAD');

  // Wildcard rejected
  let res = runHarness(['check'], {
    SAP_PROTECTED_AUTH_PATHS: 'scripts/*',
    SAP_PROTECTED_AUTH_SHA: headSha,
    SAP_PROTECTED_AUTH_REASON: 'bad wildcard',
  });
  assert.equal(res.status, 1);
  assert.match(res.stderr, /Wildcards, directories, or invalid paths are forbidden/);

  // Stale SHA rejected
  res = runHarness(['check'], {
    SAP_PROTECTED_AUTH_PATHS: 'scripts/check.sh',
    SAP_PROTECTED_AUTH_SHA: '0'.repeat(40),
    SAP_PROTECTED_AUTH_REASON: 'stale sha',
  });
  assert.equal(res.status, 1);
  assert.match(res.stderr, /SHA must strictly match HEAD/);

  // Frozen immutable contracts cannot be authorized
  res = runHarness(['check'], {
    SAP_PROTECTED_AUTH_PATHS: 'docs/design/revisions/v2.0.0/SPECIFICATION.md',
    SAP_PROTECTED_AUTH_SHA: headSha,
    SAP_PROTECTED_AUTH_REASON: 'attempt frozen bypass',
  });
  assert.equal(res.status, 1);
  assert.match(res.stderr, /Frozen immutable contract cannot be authorized/);

  // Ambient SAP_PROTECTED_AUTH_* env vars are forbidden in integrate mode
  res = runHarness(['integrate', baseSha], {
    SAP_PROTECTED_AUTH_PATHS: 'scripts/check.sh',
    SAP_PROTECTED_AUTH_SHA: headSha,
    SAP_PROTECTED_AUTH_REASON: 'ambient env',
  });
  assert.equal(res.status, 1);
  assert.match(res.stderr, /SAP_PROTECTED_AUTH_PATHS is forbidden/);

  // Exact path + exact HEAD SHA + reason succeeds with audit log
  res = runHarness(['check'], {
    SAP_PROTECTED_AUTH_PATHS: 'scripts/check.sh',
    SAP_PROTECTED_AUTH_SHA: headSha,
    SAP_PROTECTED_AUTH_REASON: 'Owner authorized migration',
  });
  assert.equal(res.status, 0, res.stderr);
  assert.match(res.stdout, /HARNESS_PROTECTED_AUTHORIZED/);
  assert.match(res.stdout, /independent review required/);

  // Explicit CLI flags work in integrate mode (without ambient env)
  res = spawnSync('sh', ['-c', `git show origin/develop:scripts/verify-integration.sh | sh -s -- --authorized-paths scripts/check.sh --authorized-sha ${headSha} --authorized-reason "Owner authorized"`], { cwd, encoding: 'utf8' });
  assert.equal(res.status, 0, res.stderr);
  assert.match(res.stdout, /HARNESS_PROTECTED_AUTHORIZED/);

  // Dirty unstaged edit on same file STILL blocks even with matching HEAD authorization
  write('scripts/check.sh', '#!/bin/sh\n# dirty sneaky edit\nexit 0\n');
  res = runHarness(['check'], {
    SAP_PROTECTED_AUTH_PATHS: 'scripts/check.sh',
    SAP_PROTECTED_AUTH_SHA: headSha,
    SAP_PROTECTED_AUTH_REASON: 'Owner authorized migration',
  });
  assert.equal(res.status, 1);
  assert.match(res.stderr, /scripts\/check\.sh \[committed, unstaged\]/);
});

test('gitignore cannot hide untracked files in protected directories, and CI workflows are protected', t => {
  const { cwd, write, runHarness } = makeRepo(t);
  write('.gitignore', 'scripts/quality/*.mjs\ndocs/design/revisions/v2.0.0/*\n');
  write('scripts/quality/hidden.mjs', 'export default 1;\n');
  write('docs/design/revisions/v2.0.0/hidden.md', 'tamper\n');
  write('.github/workflows/ci-bypass.yml', 'name: rogue\n');
  write('scripts/quality/node_modules/pkg/index.js', 'module.exports = 1;\n');

  const res = runHarness(['check']);
  assert.equal(res.status, 1);
  assert.match(res.stderr, /scripts\/quality\/hidden\.mjs \[untracked\]/);
  assert.match(res.stderr, /docs\/design\/revisions\/v2\.0\.0\/hidden\.md \[untracked\]/);
  assert.match(res.stderr, /\.github\/workflows\/ci-bypass\.yml \[untracked\]/);
  assert.doesNotMatch(res.stderr, /node_modules/);
  fs.unlinkSync(path.join(cwd, 'scripts/quality/hidden.mjs'));
  fs.unlinkSync(path.join(cwd, 'docs/design/revisions/v2.0.0/hidden.md'));
  fs.unlinkSync(path.join(cwd, '.github/workflows/ci-bypass.yml'));
});

test('detached trunk checkouts and linked worktrees do not poison baseline locks', t => {
  const { cwd, write, git, runHarness, baseSha } = makeRepo(t);
  // Advance develop with a second commit
  git('checkout', '-q', 'develop');
  write('README.md', '# v2\n');
  git('add', 'README.md');
  git('commit', '-qm', 'develop v2');
  const devV2 = git('rev-parse', 'HEAD');
  git('update-ref', 'refs/remotes/origin/develop', devV2);

  // Detached HEAD at older trunk commit baseSha, then detached HEAD at devV2 — both pass cleanly
  git('checkout', '-q', '--detach', baseSha);
  assert.equal(runHarness(['check']).status, 0);
  git('checkout', '-q', '--detach', devV2);
  assert.equal(runHarness(['check']).status, 0);

  // Linked worktree has its own isolated lock dir
  const wtDir = fs.mkdtempSync(path.join(os.tmpdir(), 'sap-harness-wt-'));
  t.after(() => fs.rmSync(wtDir, { recursive: true, force: true }));
  git('worktree', 'add', '-q', '--detach', wtDir, 'feat/worker');
  const wtRes = spawnSync(process.execPath, [harnessScript, 'check'], { cwd: wtDir, encoding: 'utf8' });
  assert.equal(wtRes.status, 0, wtRes.stderr);
  git('worktree', 'remove', '--force', wtDir);
});

test('client-side .githooks/pre-commit blocks unauthorized protected commits as auxiliary defense', t => {
  const { cwd, write, git } = makeRepo(t);
  git('config', 'core.hooksPath', '.githooks');

  write('tests/turtle/test_engine.lua', '-- sneak past commit\n');
  git('add', 'tests/turtle/test_engine.lua');
  const commit = spawnSync('git', [
    '-C', cwd, '-c', 'user.name=Harness Test', '-c', 'user.email=harness@test.invalid',
    '-c', 'commit.gpgsign=false', 'commit', '-m', 'should fail hook',
  ], { encoding: 'utf8' });
  assert.notEqual(commit.status, 0);
  assert.match(commit.stderr, /HARNESS_PROTECTED_BLOCKED/);
  assert.match(commit.stderr, /tests\/turtle\/test_engine\.lua \[staged\]/);
});
