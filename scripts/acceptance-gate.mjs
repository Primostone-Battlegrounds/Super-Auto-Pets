import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildTurtleSoloLayout, SOLO_WIDGET_BUDGET_CAP, turtleSoloControlPath } from '../platform/turtle_layout.mjs';
import { checkBuild } from './design-contract.mjs';
import { readProductRelease, turtleBuildStartupLog } from './product-release.mjs';
import { petpediaCaptureTags } from './simulator/petpedia-routes.mjs';
import { checkTaskReference, readReferenceInput, referenceWorkItem } from './task-reference.mjs';

const canvases = ['1600x900', '1280x720'];
const modes = ['arena', 'solo_room'];
const luaVersions = ['Lua 5.3', 'Lua 5.4'];
const ruleEvidencePrefix = 'SAP_RUNTIME_EVIDENCE=';
const pngSignature = Buffer.from('89504e470d0a1a0a', 'hex');
const singleRootMode = 'single-authored-root';
const { projection } = buildTurtleSoloLayout('AutoPetsTurtleV3', 'auto_pets_turtle_v3');

export const lobbyButtonKeys = ['BtnArena', 'BtnRoom', 'BtnCodex', 'BtnSettings', 'BtnExit', 'BtnGuide'];
export const lobbyCaptureTags = [
  'lobby', 'lobby-active', 'switch-confirm', 'switch-cancel-resume', 'switch-confirmed-shop',
  'abandon-only-confirm', 'abandoned-lobby', 'abandon-restarted-shop',
];
export const runtimeAcceptanceCases = {
  hostFlow: [
    'lobby_shop', 'coach', 'buy', 'sell', 'reroll', 'freeze', 'feed', 'drag', 'name_selection_guard',
    'name_commit_once', 'battle_playback', 'battle_menu', 'settle', 'replay', 'next_round',
    'terminal_restart', 'terminal_replay_unresumable', 'petpedia', 'settings', 'exit_signal', 'shop_petpedia_return', 'lobby_reopen',
    'lobby_stable_layout', 'lobby_resume_shop', 'lobby_resume_battle', 'lobby_resume_final_battle', 'lobby_resume_settlement',
    'lobby_switch_cancel', 'lobby_switch_confirm', 'match_abandon_shop', 'match_abandon_battle', 'match_abandon_settlement',
  ],
  faults: {
    'FI-01': { confirmationAbsent: true, rerollCost: 1, confirmedPicker: true },
    'FI-02': { wordAbsent: true, delaySeconds: 2, rerollCost: 1 },
    'FI-03': { faultPath: turtleSoloControlPath(projection, 'petpedia', 'Stage2/PetpediaFront/CodexTabs/BtnCloseHit'),
      throws: 1, returnedToShop: true, confirmedPicker: true, settingsClosed: true },
    'FI-04': { clickListeners: 1, rerollCost: 1 },
    'FI-05': { selectionGuarded: true, confirmSubmittedBattle: true, duplicateIgnored: true },
    'FI-06': { throws: 1, failedClickListeners: 0, recoveredClickListeners: 1, confirmedPicker: true },
    'FI-07': { throws: 1, retainedSession: true, playbackPaused: true },
    'FI-08': { throws: 1, returnedToLobby: true, codexCloseWorks: true },
    'FI-09': { rerollCost: 1, confirmedPicker: true },
    'FI-10': { staleDelivered: 1, pickerRetained: true, confirmedPicker: true, priorProjectionHidden: true },
    'FI-11': { reentrantAttempts: 1, rerollCost: 1 },
    'FI-12': { rerollCost: 1, confirmedPicker: true },
    'FI-13': { faultsInjected: 2, retainedSession: true, usableShop: true },
    'FI-14': { staleConfirmIgnored: true, duplicateConfirmIgnored: true, modeClicksBlocked: true, switches: 1 },
  },
  simulatorFlow: [
    'lobby_shop', 'name_selection_guard', 'name_commit_once', 'battle_playback', 'settle', 'next_round',
    'petpedia', 'settings', 'terminal', 'terminal_restart',
  ],
  singleRootSimulatorFlow: [
    'buy', 'feed', 'battle_menu', 'replay', 'petpedia_sections', 'shop_petpedia_return', 'lobby_reopen',
    'lobby_stable_layout', 'lobby_switch_cancel', 'lobby_switch_confirm', 'match_abandon_reopen',
  ],
  soloLobbyHits: ['Stage2/BattleMenu/BtnMatchAbandonHit',
    ...lobbyButtonKeys.map(key => 'Stage/LobbyFront/' + key + 'Hit')],
  petpediaHits: Array.from({ length: 7 }, (_, i) => `Stage2/PetpediaFront/CodexTabs/Section${i + 1}Hit`),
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
  officialFlow: [
    'petpedia_open_close', 'settings_open_close', 'arena_name_select_confirm', 'arena_battle_settlement',
    'solo_room_name_select_confirm', 'solo_room_final_standings', 'lobby_reopen',
  ],
};

function requireItems(items, required, context) {
  assert.ok(Array.isArray(items) && new Set(items).size === items.length, `${context}: invalid or duplicate observations`);
  for (const item of required) assert.ok(items.includes(item), `${context}: missing ${item}`);
}

function checkModeFlows(flows, context) {
  const { hostFlow } = runtimeAcceptanceCases;
  requireItems(flows?.arena, hostFlow, `${context} arena`);
  requireItems(flows?.solo_room, [...hostFlow, 'standings', 'room_final_standings', 'food_aim_standings_restore'], `${context} solo_room`);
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
    assert.equal(schema, 2, `${runtime}: unsupported strict runtime evidence`);
    assert.equal(layout?.source, 'platform/turtle_layout.mjs', `${runtime}: strict Host must use the native layout source`);
    assert.equal(layout.profile, 'solo', `${runtime}: strict Host must cover the official solo layout`);
    assert.equal(layout.mode, singleRootMode, `${runtime}: strict Host must use the single authored root`);
    assert.equal(layout.rootCount, 1, `${runtime}: strict Host must have one root`);
    assert.equal(layout.auxiliaryMounts, 0, `${runtime}: strict Host used an auxiliary mount`);
    assert.equal(layout.missingChild, 'nil', `${runtime}: strict Host filled a missing child`);
    const { group1Nodes, group2Nodes } = layout;
    assert.ok(Number.isInteger(group1Nodes) && group1Nodes > 0 && group1Nodes <= SOLO_WIDGET_BUDGET_CAP,
      `${runtime}: invalid strict Host layout count`);
    assert.equal(group2Nodes, 0, `${runtime}: strict Host used Group 2`);
    if (!build.friendDuel) assert.equal(group1Nodes, build.controlCount, `${runtime}: primary layout differs from the GIL`);

    checkModeFlows(flows, runtime);
    for (const [id, fields] of Object.entries(runtimeAcceptanceCases.faults)) {
      const observed = faults?.[id];
      assert.ok(observed && typeof observed === 'object', `${runtime}: missing ${id}`);
      for (const [key, expected] of Object.entries(fields)) {
        assert.equal(observed[key], expected, `${runtime} ${id}: ${key}`);
      }
    }
    for (const id of ['FI-09', 'FI-12']) {
      assert.ok(Number.isSafeInteger(faults[id].throws) && faults[id].throws > 0,
        `${runtime} ${id}: no recovery fault was exercised`);
    }
    assert.ok(metrics?.idleFrames > 0, `${runtime}: missing idle frame coverage`);
    assert.equal(metrics.idleRootReads, 0, `${runtime}: idle frames searched for other roots`);
    assert.equal(metrics.crossRootCalls, 0, `${runtime}: single-root flow called a cross-root API`);
    assert.equal(metrics.idleProjections, 0, `${runtime}: idle frames redrew the UI`);
    assert.equal(metrics.rerollProjections, 1, `${runtime}: one reroll must project once`);
    assert.equal(metrics.maxListenersPerEvent, 1, `${runtime}: duplicate click listeners`);
    assert.equal(metrics.cursorListenersAfterDestroy, 0, `${runtime}: cursor listeners leaked after destroy`);
  }
}

export function checkNativeRuntimeEvidence(build) {
  if (build.friendDuel) return;
  const topology = build.uiTopology;
  assert.equal(topology?.mode, singleRootMode, 'Native readback must identify the single authored root');
  assert.equal(topology.name, 'AutoPetsTurtleV3', 'Unexpected native UI container');
  assert.equal(topology.rootCount, 1, 'Native GIL must have one authored SAP root');
  assert.ok([topology.containerId, topology.rootId].every(id => Number.isSafeInteger(id) && id > 0) &&
    topology.containerId !== topology.rootId, 'Missing native container or root identity');
  assert.ok(Number.isInteger(build.controlCount) && build.controlCount > 0 && build.controlCount <= SOLO_WIDGET_BUDGET_CAP,
    `Invalid single-root GIL control count ${build.controlCount} (maximum ${SOLO_WIDGET_BUDGET_CAP})`);
  assert.equal(build.overlayControlCount, 0, 'Single-root GIL contains an overlay group');
  assert.equal(build.totalControlCount, build.controlCount, 'Single-root GIL control totals differ');
  assert.ok(Array.isArray(build.signals) && build.signals.every(signal => !/^AP_Stage2/u.test(signal)),
    'Stage2 probe signals must be absent from the formal candidate');
  const readback = build.runtimeReadback;
  assert.equal(readback?.source, 'gil_readback', 'Missing production Lua entry execution from the actual GIL');
  assert.equal(readback.entry, 'auto_pets_turtle_v3', 'Unexpected production Lua entry');
  assert.deepEqual(readback.uiTopology, topology, 'Production Lua entry used another native root');
  for (const [key, runtime] of [['lua53', 'Lua 5.3'], ['lua54', 'Lua 5.4']]) {
    const observer = readback[key];
    assert.equal(observer?.schema, 1, `Native entry readback missing for ${runtime}`);
    assert.equal(observer.runtime, runtime);
    assert.equal(observer.entry, readback.entry);
    assert.equal(observer.buildStartup, turtleBuildStartupLog(build), `${runtime}: native entry ran a different build`);
    assert.equal(observer.rootCount, 1, `${runtime}: native entry must use one root`);
    assert.equal(observer.crossRootCalls, 0, `${runtime}: native entry searched for another root`);
    assert.equal(observer.auxiliaryMounts, 0, `${runtime}: native entry used an auxiliary mount`);
    assert.deepEqual(observer.flowModes, modes, `${runtime}: native entry must execute both modes`);
    assert.ok(observer.sourceHashes && Object.values(observer.sourceHashes).every(digest => /^[a-f0-9]{64}$/u.test(digest)),
      `${runtime}: missing native Lua source checksums`);
    assert.deepEqual(Object.keys(observer.sourceHashes).sort(), Object.keys(build.scriptSizes).sort(),
      `${runtime}: native Lua source checksums are incomplete`);
    assert.deepEqual(observer.sourceHashes, build.scriptHashes, `${runtime}: native Lua sources differ from GIL readback`);
    checkModeFlows(observer.flows, `GIL ${runtime}`);
  }
  assert.deepEqual(readback.lua53.flows, readback.lua54.flows, 'Native entry flow evidence differs across Lua runtimes');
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
  const singleRoot = !build.friendDuel;
  if (singleRoot) {
    if (runtime.uiComparison) {
      const { baseline, candidate, netControls } = runtime.uiComparison;
      assert.match(baseline.sha256, /^[a-f0-9]{64}$/u);
      assert.notEqual(baseline.sha256, build.sha256);
      assert.equal(candidate.sha256, build.sha256);
      assert.equal(candidate.total, build.controlCount);
      for (const { total, maxChildren } of [baseline, candidate]) {
        assert.ok(Number.isSafeInteger(total) && total > 0 && total <= 1000);
        assert.ok(Number.isSafeInteger(maxChildren) && maxChildren > 0 && maxChildren <= 48);
      }
      assert.equal(netControls, candidate.total - baseline.total);
      assert.ok(netControls <= 0, 'Solo GIL physical widget regression');
    }
    const { name, containerId, rootId } = build.uiTopology;
    assert.deepEqual(runtime.authoredRoot, {
      mode: singleRootMode, name, containerId, authoredRootId: rootId,
      rootCount: 1, auxiliaryMounts: 0, pathFallback: false,
    }, 'Simulator must use the exact authored root without auxiliary mounts');
    assert.equal(runtime.overlayMount, undefined, 'Simulator used an overlay mount for the single-root candidate');
  } else {
    assert.deepEqual(runtime.overlayMount, {
      source: 'gil_readback', timing: 'late_after_entry_start', simulatedPlatformMount: true,
      provesOfficialPlatformMount: false, pathFallback: false,
    }, 'Friend diagnostic Simulator must mount the GIL overlay after entry starts and use native paths');
  }

  for (const mode of modes) {
    const result = runtime.modes?.[mode];
    assert.equal(result?.ok, true, `Simulator ${mode} failed`);
    assert.deepEqual(result.canvases, canvases, `Simulator ${mode} canvases are incomplete`);
    const room = mode === 'solo_room';
    for (const canvas of canvases) {
      const context = `Simulator ${mode} ${canvas}`;
      const observation = result.byCanvas?.[canvas];
      const { simulatorFlow, simulatorHits, simulatorPaints, singleRootSimulatorFlow, petpediaHits } = runtimeAcceptanceCases;
      const extraFlow = room ? ['standings', 'room_final_standings'] : [];
      if (singleRoot) {
        extraFlow.push(...singleRootSimulatorFlow);
        if (room) extraFlow.push('food_aim_standings_restore');
      }
      requireItems(observation?.checkpoints, [...simulatorFlow, ...extraFlow], `${context} flow`);
      const hits = [
        ...simulatorHits, ...(singleRoot ? [...petpediaHits, ...runtimeAcceptanceCases.soloLobbyHits] :
          [`Stage/LobbyFront/Btn${room ? 'Room' : 'Arena'}Hit`]),
        ...(room ? ['Stage/TopHud/BtnStandingsHit'] : []),
      ];
      const paints = [...simulatorPaints, ...(room ? ['Stage2/StandingsTable/Row1Text', 'Stage2/StandingsTable/Row1Rank'] : [])];
      assert.ok(Array.isArray(observation.hits) && Array.isArray(observation.paints), `${context}: missing hit or paint observations`);
      const roleOf = witness => singleRoot ? witness.rolePath : witness.path;
      requireItems([...new Set(observation.hits.map(roleOf))], hits, `${context} hit`);
      requireItems([...new Set(observation.paints.map(roleOf))], paints, `${context} paint`);
      if (singleRoot) {
        const { idle, [mode]: active } = observation.lobbyGeometry ?? {};
        assert.ok(idle && active, `${context}: missing lobby geometry observations`);
        requireItems(Object.keys(idle), lobbyButtonKeys, `${context} lobby geometry`);
        assert.deepEqual(active, idle, `${context}: lobby moved with a suspended match`);
        assert.deepEqual(runtime.modes.arena.byCanvas[canvas].lobbyGeometry.idle, idle,
          `${context}: the two modes must use the same layout`);
        for (const { cx, cy, w, h } of Object.values(idle)) {
          assert.ok([cx, cy, w, h].every(Number.isFinite) && w > 0 && h > 0, `${context}: invalid lobby hit bounds`);
        }
        assert.equal(observation.rootId, build.uiTopology.rootId, `${context}: runtime root differs from the authored GIL root`);
        assert.ok(Number.isSafeInteger(observation.runtimeRootId) && observation.runtimeRootId > 0, `${context}: missing script.object ID`);
        for (const witness of [...observation.hits, ...observation.paints]) {
          assert.equal(witness.rootId, observation.rootId, `${context}: ${witness.rolePath} used another root`);
          assert.equal(witness.runtimeRootId, observation.runtimeRootId, `${context}: ${witness.rolePath} used another script.object`);
          assert.ok(Number.isSafeInteger(witness.authoredControlId) && witness.authoredControlId > 0 &&
            witness.authoredControlId !== observation.rootId, `${context}: ${witness.rolePath} is missing its authored control ID`);
          const { projectionView, rolePath, physicalPath } = witness;
          assert.ok(typeof physicalPath === 'string' && Object.hasOwn(projection.views, projectionView) &&
            turtleSoloControlPath(projection, projectionView, rolePath) === physicalPath,
            `${context}: ${rolePath} used an unexpected physical path`);
        }
      }
      for (const hit of observation.hits) {
        assert.ok(Number.isSafeInteger(hit.controlId) && hit.controlId > 0 && hit.hitId === hit.controlId,
          `${context}: missed or occluded input at ${roleOf(hit)}`);
      }
      for (const paint of observation.paints) {
        assert.ok(Number.isSafeInteger(paint.controlId) && paint.controlId > 0 &&
          paint.paintedId === paint.controlId && paint.activeInHierarchy === true,
          `${context}: ineffective projection at ${roleOf(paint)}`);
        if (paints.includes(roleOf(paint))) {
          assert.ok(Number.isSafeInteger(paint.visibleLines) && paint.visibleLines > 0,
            `${context}: no visible text at ${roleOf(paint)}`);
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
  const requiredPetpedia = receipt.friendDuel ? [] : modes.flatMap(mode =>
    canvases.flatMap(canvas => [...petpediaCaptureTags, ...lobbyCaptureTags].map(tag => `sim-${mode}-${tag}-${canvas}.png`)));
  requireItems(names, [...captures.keys(), ...requiredPetpedia], 'Simulator capture filenames');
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

function checkOfficialEvidence(layer, build, device, evidence) {
  const logs = evidence.get('official-input-log') ?? [];
  const runs = logs.flatMap(({ bytes }) => [...bytes.toString('utf8')
    .matchAll(/\bAUTO_PETS_BUILD sha=([a-f0-9]{12}) build=([a-f0-9]{12}-[a-f0-9]{32})(?=\s|$)/gu)]);
  assert.ok(runs.length > 0 && runs.every(([, revision, id]) =>
    revision === build.sourceRevision.slice(0, 12) && id === build.buildId), `${layer}: raw startup log used another build or is missing`);
  const reviews = evidence.get('device-review') ?? [];
  assert.equal(reviews.length, 1, `${layer}: expected one device review`);
  const review = JSON.parse(reviews[0].bytes);
  const { sourceRevision, buildId, sha256: gilSha256 } = build;
  assert.deepEqual(review.candidate, { sourceRevision, buildId, sha256: gilSha256 }, `${layer}: review names another GIL`);
  assert.equal(review.runId, device.runId, `${layer}: review describes another device run`);
  assert.ok(Array.isArray(review.observations), `${layer}: missing official observations`);
  requireItems(review.observations.map(observation => observation.id), runtimeAcceptanceCases.officialFlow, layer);
  const captures = new Set((evidence.get('official-capture') ?? []).map(({ path: file }) => file));
  for (const { id, visible, hit, continued, capture } of review.observations) {
    assert.ok(visible === true && hit === true && continued === true && captures.has(capture),
      `${layer}: ${id} must be visible, hit, and playable with a linked capture`);
  }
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

export function checkAcceptance(packageDir, build, report, {
  requireDelivery = false, requireGo = false, requireReference = false, scope,
} = {}) {
  const candidate = identity(build);
  assert.equal(report.schema, 1);
  assert.deepEqual(report.candidate, candidate, 'Acceptance describes a different build');
  assert.deepEqual(Object.keys(report.layers).sort(), Object.keys(requiredEvidence).sort(), 'Acceptance layers are incomplete');
  if (requireDelivery) checkNativeRuntimeEvidence(build);

  const referenceLayer = report.layers.reference;
  const taskReference = requireReference || referenceLayer.workItem === referenceWorkItem;
  if (taskReference) {
    assert.equal(referenceLayer.workItem, referenceWorkItem, 'TASK-76 reference receipts are required');
    assert.equal(build.friendDuel, false, 'TASK-76 reference receipts must describe the formal solo package');
  }
  const artifactIndex = new Map();
  const referenceFiles = new Map();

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
    const official = status === 'passed' && ['officialPc', 'officialMobile'].includes(layer) && candidate.buildId;
    const officialEvidence = new Map();
    for (const artifact of artifacts) {
      const file = fs.realpathSync(path.join(directory, artifact.path));
      assert.ok(file.startsWith(directory + path.sep), `Evidence must be inside the package: ${artifact.path}`);
      assert.ok(!seen.has(file), `Evidence reused across layers: ${artifact.path}`);
      seen.add(file);
      const bytes = fs.readFileSync(file);
      assert.equal(artifact.sha256, sha256(bytes), `Evidence checksum mismatch: ${artifact.path}`);
      if (taskReference) {
        artifactIndex.set(artifact.path, artifact.kind === 'reference-input'
          ? readReferenceInput(artifact, bytes, candidate) : artifact);
        if (layer === 'reference' && requiredEvidence.reference.includes(artifact.kind)) {
          assert.ok(!referenceFiles.has(artifact.kind), `Duplicate reference receipt: ${artifact.kind}`);
          referenceFiles.set(artifact.kind, JSON.parse(bytes));
        }
        if (artifact.kind === 'reference-capture') {
          assert.ok(bytes.subarray(0, pngSignature.length).equals(pngSignature), `Reference capture is not PNG: ${artifact.path}`);
        }
        if (artifact.kind === 'reference-clip') {
          assert.ok(bytes.toString('ascii', 4, 8) === 'ftyp' || bytes.subarray(0, 4).toString('hex') === '1a45dfa3',
            `Reference clip is not MP4 or WebM: ${artifact.path}`);
        }
      }
      if (official) {
        if (!officialEvidence.has(artifact.kind)) officialEvidence.set(artifact.kind, []);
        officialEvidence.get(artifact.kind).push({ path: artifact.path, bytes });
      }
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
    if (official) checkOfficialEvidence(layer, build, device, officialEvidence);
    if (layer === 'simulator' && status === 'passed') {
      checkSimulatorEvidence(runtime, build);
      checkSimulatorCaptures(runtime, captures);
    }
  }

  let referenceStatus;
  if (taskReference) {
    assert.equal(referenceFiles.size, requiredEvidence.reference.length, 'TASK-76 reference receipts are incomplete');
    referenceStatus = checkTaskReference(referenceFiles.get('source-trajectory'), referenceFiles.get('design-review'),
      candidate, artifactIndex);
    assert.equal(referenceLayer.status, referenceStatus, 'Reference layer status contradicts the independent review');
    if (requireReference) assert.equal(referenceStatus, 'passed', 'TASK-76 reference review still has unresolved items');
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
    checkNativeRuntimeEvidence(build);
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
    if (!build.friendDuel) {
      const { uiTopology, scripts } = download.nativeReadback ?? {};
      assert.deepEqual(uiTopology, build.uiTopology, 'GitHub download contains another native root');
      assert.ok(Array.isArray(scripts) && scripts.length === Object.keys(build.scriptSizes).length,
        'GitHub download does not attest the native Lua sources');
      assert.deepEqual(Object.fromEntries(scripts.map(({ name, sha256 }) => [name, sha256])), build.scriptHashes,
        'GitHub download contains different native Lua sources');
    }
  }
  return { verdict: requireGo ? 'GO' : 'NO-GO', unsatisfied, releaseProfile, ...(taskReference && { referenceStatus }) };
}

const script = fileURLToPath(import.meta.url);
if (process.argv[1] && path.resolve(process.argv[1]) === script) {
  const [directory, ...policies] = process.argv.slice(2);
  const requireDelivery = policies.includes('--delivery');
  const requireGo = policies.includes('--require-go');
  const requireReference = policies.includes('--require-reference');
  assert.ok(directory && !(requireGo && requireDelivery)
    && new Set(policies).size === policies.length
    && policies.every(policy => ['--delivery', '--require-go', '--require-reference'].includes(policy)),
    'Usage: node scripts/acceptance-gate.mjs <package> [--delivery|--require-go] [--require-reference]');
  const build = JSON.parse(fs.readFileSync(path.join(directory, 'BUILD.json')));
  const report = JSON.parse(fs.readFileSync(path.join(directory, 'ACCEPTANCE.json')));
  const root = fileURLToPath(new URL('../', import.meta.url));
  const scope = readProductRelease(root).scope;
  checkBuild(root, build, fs.readFileSync(path.join(directory, 'super-auto-pets.gil')), {
    selected: build.designVersion, delivery: requireDelivery || requireGo,
  });
  const result = checkAcceptance(directory, build, report, {
    scope, requireDelivery, requireGo, requireReference,
  });
  console.log(JSON.stringify(result));
}
