import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { checkBuild } from './design-contract.mjs';
import { readProductRelease } from './product-release.mjs';

const identityKeys = [
  'sourceRevision', 'sha256', 'gameVersion', 'designVersion', 'designFingerprint',
  'originalVersion', 'originalVersionVerification',
];
const requiredEvidence = {
  rules: ['dual-lua-run'],
  reference: ['source-trajectory', 'design-review'],
  simulator: ['runtime-receipt', 'runtime-capture'],
  gil: ['gil-readback'],
  officialPc: ['official-input-log', 'official-capture', 'device-review'],
  officialMobile: ['official-input-log', 'official-capture', 'device-review'],
  officialMultiplayer: ['official-input-log', 'official-capture', 'device-review'],
};
const pending = {
  rules: '需要独立的 Lua 5.3 与 5.4 规则日志。',
  simulator: '需要同包 Simulator 双画幅运行和画面。',
  officialPc: '需要官方 PC 完整试玩和证据。',
  officialMobile: '需要官方手机完整触屏试玩和证据。',
  officialMultiplayer: '需要官方房间邀请、完整对局、断线与重挑战证据。',
};

function identity(build) {
  const keys = Object.hasOwn(build, 'buildId') ? [...identityKeys, 'buildId'] : identityKeys;
  return Object.fromEntries(keys.map(key => {
    assert.ok(Object.hasOwn(build, key), `Missing acceptance identity: ${key}`);
    return [key, build[key]];
  }));
}

function sha256(bytes) {
  return createHash('sha256').update(bytes).digest('hex');
}

function nonApplicable(layer, scope) {
  if (layer === 'reference') return '历史原版参考留作设计追溯。';
  if (layer === 'officialMultiplayer' && scope?.friendDuel === false) return '正式配置未开放好友 1v1。';
}

export function initialAcceptance(build, manifestBytes, scope) {
  const candidate = identity(build);
  const layers = Object.fromEntries(Object.entries(requiredEvidence).map(([layer]) => {
    const reason = nonApplicable(layer, scope);
    if (reason) return [layer, { status: 'N/A', candidate, artifacts: [], reason }];
    return [layer, {
      status: layer === 'gil' ? 'passed' : 'pending',
      candidate,
      artifacts: layer === 'gil' ? [{ kind: 'gil-readback', path: 'BUILD.json', sha256: sha256(manifestBytes) }] : [],
      ...(layer === 'gil' ? {} : { reason: pending[layer] }),
    }];
  }));
  return { schema: 1, candidate, layers };
}

export function checkAcceptance(packageDir, build, report, { requireGo = false, scope } = {}) {
  const candidate = identity(build);
  assert.equal(report.schema, 1);
  assert.deepEqual(report.candidate, candidate, 'Acceptance describes a different build');
  assert.deepEqual(Object.keys(report.layers).sort(), Object.keys(requiredEvidence).sort(), 'Acceptance layers are incomplete');

  const seen = new Set();
  const directory = fs.realpathSync(packageDir);
  const unsatisfied = [];
  for (const [layer, requiredKinds] of Object.entries(requiredEvidence)) {
    const { status, reason, artifacts, candidate: binding, device } = report.layers[layer];
    assert.deepEqual(binding, candidate, `Stale evidence binding: ${layer}`);
    const notApplicable = nonApplicable(layer, scope);
    assert.ok(['passed', 'failed', 'pending', 'N/A'].includes(status), `Invalid evidence status: ${layer}`);
    if (status === 'N/A') {
      assert.ok(notApplicable, `Required evidence cannot be N/A: ${layer}`);
      assert.ok(typeof reason === 'string' && reason.trim() && artifacts.length === 0, `Invalid N/A evidence: ${layer}`);
    } else if (status !== 'passed') {
      assert.ok(typeof reason === 'string' && reason.trim().length > 0, `Missing evidence reason: ${layer}`);
      if (!notApplicable) unsatisfied.push(layer);
    } else {
      for (const kind of requiredKinds) assert.ok(artifacts.some(artifact => artifact.kind === kind), `Missing ${kind}: ${layer}`);
      if (layer.startsWith('official')) {
        assert.ok(device?.clientVersion && device?.hardware && device?.observedAt && device?.runId,
          `Missing official device identity: ${layer}`);
        if (candidate.buildId) assert.equal(device.buildId, candidate.buildId, `Official run used another build: ${layer}`);
      }
    }

    for (const artifact of artifacts) {
      const file = fs.realpathSync(path.join(directory, artifact.path));
      assert.ok(file.startsWith(directory + path.sep), `Evidence must be inside the package: ${artifact.path}`);
      assert.ok(!seen.has(file), `Evidence reused across layers: ${artifact.path}`);
      seen.add(file);
      assert.equal(artifact.sha256, sha256(fs.readFileSync(file)), `Evidence checksum mismatch: ${artifact.path}`);
      if (artifact.kind === 'gil-readback') {
        assert.equal(artifact.path, 'BUILD.json', 'Native evidence must bind the original BUILD.json');
        assert.deepEqual(JSON.parse(fs.readFileSync(file)), build, 'Native evidence describes another manifest');
      }
      if (artifact.kind === 'dual-lua-run' && status === 'passed') {
        const log = fs.readFileSync(file, 'utf8');
        assert.ok(log.startsWith(`SAP_RULES_REVISION=${build.sourceRevision}\n`) &&
          log.trimEnd().endsWith('SAP_RULES_RESULT=passed'), 'Complete both Lua runtimes for this source');
      }
      if (artifact.kind === 'runtime-receipt') {
        const runtime = JSON.parse(fs.readFileSync(file));
        assert.equal(runtime.mapSha256, candidate.sha256);
        assert.equal(runtime.sourceRevision, candidate.sourceRevision);
        assert.equal(runtime.designVersion, candidate.designVersion);
        if (candidate.buildId) assert.equal(runtime.buildId, candidate.buildId);
        if (status === 'passed') {
          assert.equal(runtime.status, 'executed');
          assert.equal(runtime.ok, true);
          assert.equal(runtime.friendDuel, build.friendDuel);
          assert.deepEqual(runtime.textDefects, []);
          for (const mode of ['arena', 'solo_room']) {
            assert.deepEqual(runtime.modes[mode].canvases, ['1600x900', '1280x720']);
          }
        }
      }
    }
  }

  const releaseProfile = Boolean(scope && candidate.buildId && build.friendDuel === scope.friendDuel);
  if (!releaseProfile) unsatisfied.unshift('releaseProfile');
  if (requireGo) {
    assert.deepEqual(unsatisfied, [], 'Candidate still has unsatisfied gate layers');
    const owner = JSON.parse(fs.readFileSync(path.join(directory, 'OWNER.json')));
    const { sourceRevision, buildId, sha256: gilSha256 } = candidate;
    assert.ok(typeof owner.owner === 'string' && owner.owner.trim() &&
      owner.approved === true, 'Owner must explicitly confirm this package for freeze');
    assert.deepEqual(owner.candidate, { sourceRevision, buildId, sha256: gilSha256 },
      'Owner confirmed another package');
    const download = JSON.parse(fs.readFileSync(path.join(directory, 'DOWNLOAD.json')));
    assert.deepEqual(
      { sourceRevision: download.sourceRevision, buildId: download.buildId, sha256: download.sha256 },
      owner.candidate, 'GitHub download receipt describes another package',
    );
    assert.match(String(download.artifactId), /^\d+$/);
    assert.equal(download.buildManifestSha256, sha256(fs.readFileSync(path.join(directory, 'BUILD.json'))),
      'GitHub download receipt must bind the original BUILD.json bytes');
  }
  return { verdict: requireGo ? 'GO' : 'NO-GO', unsatisfied, releaseProfile };
}

const script = fileURLToPath(import.meta.url);
if (process.argv[1] && path.resolve(process.argv[1]) === script) {
  const [directory, policy] = process.argv.slice(2);
  assert.ok(directory && [undefined, '--delivery', '--require-go'].includes(policy),
    'Usage: node scripts/acceptance-gate.mjs <package> [--delivery|--require-go]');
  const build = JSON.parse(fs.readFileSync(path.join(directory, 'BUILD.json')));
  const report = JSON.parse(fs.readFileSync(path.join(directory, 'ACCEPTANCE.json')));
  const root = fileURLToPath(new URL('../', import.meta.url));
  const scope = readProductRelease(root).scope;
  const delivery = policy === '--delivery' || policy === '--require-go';
  checkBuild(root, build, fs.readFileSync(path.join(directory, 'super-auto-pets.gil')), {
    selected: build.designVersion, delivery,
  });
  const result = checkAcceptance(directory, build, report, { scope, requireGo: policy === '--require-go' });
  if (policy === '--delivery') {
    for (const layer of ['rules', 'gil', 'simulator']) {
      assert.equal(report.layers[layer].status, 'passed', `Engineering verification failed: ${layer}`);
    }
  }
  console.log(JSON.stringify(result));
}
