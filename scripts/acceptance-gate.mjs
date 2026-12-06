import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { OVERLAY_WIDGET_BUDGET_CAP, TOTAL_WIDGET_BUDGET_CAP, WIDGET_BUDGET_CAP } from '../platform/turtle_layout.mjs';
import { checkBuild } from './design-contract.mjs';
import { readProductRelease } from './product-release.mjs';

const canvases = ['1600x900', '1280x720'];
const modes = ['arena', 'solo_room'];
const luaVersions = ['Lua 5.3', 'Lua 5.4'];
const ruleEvidencePrefix = 'SAP_RUNTIME_EVIDENCE=';
const pngSignature = Buffer.from('89504e470d0a1a0a', 'hex');

export const runtimeAcceptanceCases = {
  hostFlow: [
    'lobby_shop', 'coach', 'buy', 'sell', 'reroll', 'freeze', 'feed', 'drag', 'name_cancel',
    'name_commit_once', 'battle_playback', 'battle_menu', 'settle', 'replay', 'next_round',
    'terminal_restart', 'petpedia', 'settings', 'lobby_continue_abandon', 'exit_signal',
  ],
  faults: {
    'FI-01': { stage2Absent: true, rerollCost: 1, cancelledPicker: true },
    'FI-02': { delaySeconds: 2, rerollCost: 1, cancelledPicker: true },
    'FI-03': { missingPath: 'Stage2/PetpediaFront/CodexTabs/BtnCloseHit', cancelledPicker: true, settingsClosed: true },
    'FI-04': { clickListeners: 1, rerollCost: 1 },
    'FI-05': { reusedId: true, oldAlive: false, newClickListeners: 1, settingsClosed: true },
    'FI-06': { throws: 1, failedClickListeners: 0, recoveredClickListeners: 1, cancelledPicker: true },
    'FI-07': { throws: 1, retainedSession: true, playbackPaused: true },
    'FI-08': { throws: 1, returnedToLobby: true, codexCloseWorks: true },
    'FI-09': { rerollCost: 1, cancelledPicker: true },
    'FI-10': { staleDelivered: 1, pickerRetained: true, cancelledPicker: true },
    'FI-11': { reentrantAttempts: 1, rerollCost: 1 },
    'FI-12': { throws: 1, rerollCost: 1, cancelledPicker: true },
  },
  simulatorFlow: [
    'lobby_shop', 'name_cancel', 'name_commit_once', 'battle_playback', 'settle', 'next_round',
    'petpedia', 'settings', 'terminal', 'terminal_restart',
  ],
  simulatorHits: [
    'Stage/ShopFront/BtnBattleHit', 'Stage2/Overlays/BtnCloseHit', 'Stage2/Overlays/NameCommitHit',
    'Stage/BattleFront/BtnPauseHit', 'Stage2/SettlementFront/BtnNextRoundHit',
    'Stage/TopHud/BtnCodexHit', 'Stage2/PetpediaFront/CodexTabs/BtnCloseHit', 'Stage/TopHud/BtnSettingsHit',
  ],
  simulatorPaints: [
    'Stage/TopHud/RoundVal', 'Stage2/Overlays/ModalTitle', 'Stage2/Overlays/NamePreviewText',
    'Stage/BattleFront/PlayerTag', 'Stage/BattleFront/BtnNextLabel', 'Stage2/SettlementFront/ModeBadge',
    'Stage2/Overlays/SettingsBody/ToggleFlashLabel', 'Stage2/PetpediaFront/CodexTabs/Heading',
    'Stage2/PetpediaFront/CodexGrid/DetailHeader', 'Stage2/SettlementFront/ResultTitle',
  ],
};

function requireItems(items, required, context) {
  assert.ok(Array.isArray(items) && new Set(items).size === items.length, `${context}: invalid or duplicate observations`);
  for (const item of required) assert.ok(items.includes(item), `${context}: missing ${item}`);
}

export function checkRuntimeRuleLog(log, build) {
  const lines = log.trimEnd().split('\n');
  assert.equal(lines[0], `SAP_RULES_REVISION=${build.sourceRevision}`, 'Rule log describes another revision');
  assert.equal(lines.at(-1), 'SAP_RULES_RESULT=passed', 'Complete both rule runtimes for this source');
  assert.deepEqual(lines.slice(-3, -1), [
    'Turtle audit: 64 seeds, canonical state byte-identical on Lua 5.4 and 5.3', 'SAP_TURTLE_RESULT=passed',
  ], 'Delivery requires a complete 64-seed dual Lua rule audit');
  const runs = lines.filter(line => line.startsWith(ruleEvidencePrefix))
    .map(line => JSON.parse(line.slice(ruleEvidencePrefix.length)));
  assert.deepEqual(runs.map(run => run.runtime).sort(), luaVersions, 'Strict runtime evidence requires Lua 5.3 and Lua 5.4');
  for (const { schema, runtime, layout, flows, faults, metrics } of runs) {
    assert.equal(schema, 1, `${runtime}: unsupported strict runtime evidence`);
    assert.equal(layout?.source, 'platform/turtle_layout.mjs', `${runtime}: strict Host must use the native layout source`);
    assert.equal(layout.profile, 'solo', `${runtime}: strict Host must cover the official solo layout`);
    assert.equal(layout.stage2AtStartup, false, `${runtime}: strict Host pre-mounted Stage2`);
    assert.equal(layout.missingChild, 'nil', `${runtime}: strict Host filled a missing child`);
    const { group1Nodes, group2Nodes } = layout;
    assert.ok(Number.isInteger(group1Nodes) && group1Nodes > 0 && group1Nodes <= WIDGET_BUDGET_CAP &&
      Number.isInteger(group2Nodes) && group2Nodes > 0 && group2Nodes <= OVERLAY_WIDGET_BUDGET_CAP &&
      group1Nodes + group2Nodes <= TOTAL_WIDGET_BUDGET_CAP, `${runtime}: invalid strict Host layout counts`);
    if (!build.friendDuel) assert.equal(group1Nodes, build.controlCount, `${runtime}: primary layout differs from the GIL`);
    assert.equal(group2Nodes, build.overlayControlCount, `${runtime}: overlay layout differs from the GIL`);

    requireItems(flows?.arena, runtimeAcceptanceCases.hostFlow, `${runtime} arena`);
    requireItems(flows?.solo_room, [...runtimeAcceptanceCases.hostFlow, 'standings'], `${runtime} solo_room`);
    for (const [id, fields] of Object.entries(runtimeAcceptanceCases.faults)) {
      const observed = faults?.[id];
      assert.ok(observed && typeof observed === 'object', `${runtime}: missing ${id}`);
      for (const [key, expected] of Object.entries(fields)) {
        assert.equal(observed[key], expected, `${runtime} ${id}: ${key}`);
      }
    }
    assert.ok(Number.isSafeInteger(faults['FI-09'].throws) && faults['FI-09'].throws > 0,
      `${runtime} FI-09: no recovery fault was exercised`);
    assert.ok(metrics?.idleFrames > 0 && metrics.idleRootReads < metrics.idleFrames,
      `${runtime}: idle frames must not discover roots every frame`);
    assert.equal(metrics.idleProjections, 0, `${runtime}: idle frames redrew the UI`);
    assert.equal(metrics.rerollProjections, 1, `${runtime}: one reroll must project once`);
    assert.equal(metrics.maxListenersPerEvent, 1, `${runtime}: duplicate click listeners`);
    assert.equal(metrics.cursorListenersAfterDestroy, 0, `${runtime}: cursor listeners leaked after destroy`);
  }
}

function checkSimulatorIdentity(runtime, build) {
  assert.equal(runtime.mapSha256, build.sha256, 'Simulator used another GIL');
  assert.equal(runtime.sourceRevision, build.sourceRevision, 'Simulator used another source revision');
  assert.equal(runtime.designVersion, build.designVersion, 'Simulator used another design revision');
  if (build.buildId) assert.equal(runtime.buildId, build.buildId, 'Simulator used another build ID');
}

export function checkSimulatorEvidence(runtime, build) {
  checkSimulatorIdentity(runtime, build);
  assert.equal(runtime.status, 'executed');
  assert.equal(runtime.ok, true);
  assert.equal(runtime.friendDuel, build.friendDuel);
  assert.deepEqual(runtime.textDefects, []);
  for (const key of ['controlCount', 'overlayControlCount', 'totalControlCount']) {
    assert.equal(runtime[key], build[key], `Simulator GIL ${key} differs from native readback`);
  }
  assert.deepEqual(runtime.overlayMount, {
    source: 'gil_readback', timing: 'late_after_entry_start', simulatedPlatformMount: true,
    provesOfficialPlatformMount: false, pathFallback: false,
  }, 'Simulator must mount the GIL overlay after entry starts and use native paths');

  for (const mode of modes) {
    const result = runtime.modes?.[mode];
    assert.equal(result?.ok, true, `Simulator ${mode} failed`);
    assert.deepEqual(result.canvases, canvases, `Simulator ${mode} canvases are incomplete`);
    const room = mode === 'solo_room';
    for (const canvas of canvases) {
      const context = `Simulator ${mode} ${canvas}`;
      const observation = result.byCanvas?.[canvas];
      const { simulatorFlow, simulatorHits, simulatorPaints } = runtimeAcceptanceCases;
      const extraFlow = room ? ['standings', 'room_final_standings'] : [];
      requireItems(observation?.checkpoints, [...simulatorFlow, ...extraFlow], `${context} flow`);
      const hits = [
        ...simulatorHits, `Stage/LobbyFront/Btn${room ? 'Room' : 'Arena'}Hit`,
        ...(room ? ['Stage/TopHud/BtnStandingsHit'] : []),
      ];
      const paints = [...simulatorPaints, ...(room ? ['Stage2/StandingsTable/Row1Text', 'Stage2/StandingsTable/Row1Rank'] : [])];
      assert.ok(Array.isArray(observation.hits) && Array.isArray(observation.paints), `${context}: missing hit or paint observations`);
      requireItems(observation.hits.map(hit => hit.path), hits, `${context} hit`);
      requireItems(observation.paints.map(paint => paint.path), paints, `${context} paint`);
      for (const hit of observation.hits) {
        assert.ok(Number.isSafeInteger(hit.controlId) && hit.controlId > 0 && hit.hitId === hit.controlId,
          `${context}: missed or occluded input at ${hit.path}`);
      }
      for (const paint of observation.paints) {
        assert.ok(Number.isSafeInteger(paint.controlId) && paint.controlId > 0 &&
          paint.paintedId === paint.controlId && paint.activeInHierarchy === true,
        `${context}: ineffective projection at ${paint.path}`);
        if (paints.includes(paint.path)) {
          assert.ok(Number.isSafeInteger(paint.visibleLines) && paint.visibleLines > 0,
            `${context}: no visible text at ${paint.path}`);
        }
      }
    }
  }
}

export function checkSimulatorCaptures(receipt, captures) {
  const described = receipt.captures;
  assert.ok(Array.isArray(described) && described.length === captures.size, 'Simulator captures do not match the runtime receipt');
  requireItems([...new Set(described.map(capture => capture.canvas))],
    canvases, 'Simulator captures');
  const names = described.map(capture => capture.filename);
  requireItems(names, [...captures.keys()], 'Simulator capture filenames');
  for (const { filename, canvas, bytes, assetWarnings } of described) {
    const png = captures.get(filename);
    assert.match(filename, /^[-.\w]+\.png$/u);
    assert.equal(assetWarnings, 0, `Simulator capture has asset warnings: ${filename}`);
    assert.equal(png?.length, bytes, `Simulator capture byte count differs: ${filename}`);
    assert.ok(png.length >= 24 && png.subarray(0, 8).equals(pngSignature) && png.toString('ascii', 12, 16) === 'IHDR',
      `Simulator capture is not a PNG: ${filename}`);
    assert.equal(`${png.readUInt32BE(16)}x${png.readUInt32BE(20)}`, canvas, `Simulator capture canvas differs: ${filename}`);
  }
}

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

export function checkAcceptance(packageDir, build, report, { requireDelivery = false, requireGo = false, scope } = {}) {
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

    let runtime;
    const captures = new Map();
    for (const artifact of artifacts) {
      const file = fs.realpathSync(path.join(directory, artifact.path));
      assert.ok(file.startsWith(directory + path.sep), `Evidence must be inside the package: ${artifact.path}`);
      assert.ok(!seen.has(file), `Evidence reused across layers: ${artifact.path}`);
      seen.add(file);
      const bytes = fs.readFileSync(file);
      assert.equal(artifact.sha256, sha256(bytes), `Evidence checksum mismatch: ${artifact.path}`);
      if (artifact.kind === 'gil-readback') {
        assert.equal(artifact.path, 'BUILD.json', 'Native evidence must bind the original BUILD.json');
        assert.deepEqual(JSON.parse(bytes), build, 'Native evidence describes another manifest');
      }
      if (artifact.kind === 'dual-lua-run' && status === 'passed') {
        checkRuntimeRuleLog(bytes.toString('utf8'), build);
      }
      if (artifact.kind === 'runtime-receipt') {
        assert.equal(runtime, undefined, 'Expected one Simulator receipt');
        runtime = JSON.parse(bytes);
        if (status !== 'passed') checkSimulatorIdentity(runtime, build);
      }
      if (artifact.kind === 'runtime-capture') {
        const filename = path.basename(artifact.path);
        assert.ok(!captures.has(filename), `Duplicate Simulator capture: ${filename}`);
        captures.set(filename, bytes);
      }
    }
    if (layer === 'simulator' && status === 'passed') {
      checkSimulatorEvidence(runtime, build);
      checkSimulatorCaptures(runtime, captures);
    }
  }

  const releaseProfile = Boolean(scope && candidate.buildId && build.friendDuel === scope.friendDuel);
  if (!releaseProfile) unsatisfied.unshift('releaseProfile');
  if (requireDelivery) {
    for (const layer of ['rules', 'gil', 'simulator']) {
      assert.equal(report.layers[layer].status, 'passed', `Engineering verification failed: ${layer}`);
    }
  }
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
  const result = checkAcceptance(directory, build, report, {
    scope, requireDelivery: policy === '--delivery', requireGo: policy === '--require-go',
  });
  console.log(JSON.stringify(result));
}
