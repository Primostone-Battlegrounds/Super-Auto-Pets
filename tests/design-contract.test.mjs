import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { buildTurtleSoloLayout, turtleSoloControlPath } from '../platform/turtle_layout.mjs';
import { petpediaCaptureTags } from '../scripts/simulator/petpedia-routes.mjs';
import { checkAcceptance, initialAcceptance, lobbyButtonKeys, lobbyCaptureTags, runtimeAcceptanceCases } from '../scripts/acceptance-gate.mjs';
import { checkBuild, checkPullRequest, readDesign } from '../scripts/design-contract.mjs';

const manifestFile = 'docs/design/manifest.json';
const first = 'docs/design/revisions/v1.0.0/README.md';
const second = 'docs/design/revisions/v2.0.0/';
const pr = 'Design-Version: v2.0.0\nWork-Item: TASK-1';

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'sap-design-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const write = (file, content) => {
    const destination = path.join(root, file);
    fs.mkdirSync(path.dirname(destination), { recursive: true });
    fs.writeFileSync(destination, content);
  };
  const manifest = {
    schema: 1, scope: 'miliastra-game', implementation: 'v2.0.0',
    revisions: {
      'v1.0.0': { status: 'Active', gameVersion: '0.4.0', original: { version: 'older-scope', verification: 'partial' },
        references: [], importedFrom: 'ab73443adee5a2b5b37268779356c2fe67220886' },
      'v2.0.0': { status: 'Proposed', gameVersion: '0.5.0', original: { version: null, verification: 'unverified' },
        references: ['v2/source.md'] },
    },
  };
  const save = () => write(manifestFile, JSON.stringify(manifest));
  save();
  write(first, 'history');
  for (const file of ['SPECIFICATION.md', 'INTERACTIONS.md', 'ACCEPTANCE.md', 'prototype/index.html']) write(second + file, file);
  write('docs/design/references/v2/source.md', 'reference evidence');
  write('backlog/tasks/task-1 - Feature.md', 'Design-Version: v2.0.0\n');
  const git = (...args) => execFileSync('git', [
    '-C', root, '-c', 'user.name=Design Tests', '-c', 'user.email=design@test.invalid',
    '-c', 'commit.gpgsign=false', ...args,
  ], { encoding: 'utf8' }).trim();
  git('init', '-q');
  git('add', '.');
  git('commit', '-qm', 'baseline');
  return { root, write, manifest, save, base: git('rev-parse', 'HEAD') };
}

test('delivery and a matching PR and Backlog can use the bound Proposed design', t => {
  const { root, write, base } = fixture(t);
  assert.equal(readDesign(root).designVersion, 'v1.0.0');
  assert.throws(() => readDesign(root, { selected: 'v1.0.0', forBuild: true }), /does not describe/);
  assert.equal(checkPullRequest(root, pr, base).designStatus, 'Proposed');
  assert.equal(readDesign(root, { delivery: true }).designStatus, 'Proposed');
  assert.throws(() => readDesign(root, { selected: 'v1.0.0', delivery: true }), /does not describe/);
  assert.throws(() => checkPullRequest(root, 'Work-Item: TASK-1', base), /Design-Version/);
  write('backlog/tasks/task-1 - Feature.md', 'Design-Version: v1.0.0\n');
  assert.throws(() => checkPullRequest(root, pr, base), /different designs/);
});

test('a second Active and an edit to frozen design assets fail', t => {
  const { root, base, write, manifest, save } = fixture(t);
  manifest.revisions['v2.0.0'].status = 'Active';
  save();
  assert.throws(() => readDesign(root, { base }), /exactly one Active/);
  manifest.revisions['v2.0.0'].status = 'Proposed';
  save();
  write(first, 'overwritten');
  assert.throws(() => readDesign(root, { base }), /Frozen design assets changed/);
});

test('activation requires an independent review that binds the reviewed Git content', t => {
  const { root, base, write, manifest, save } = fixture(t);
  const proposed = readDesign(root, { selected: 'v2.0.0' });
  manifest.revisions['v1.0.0'].status = 'Superseded';
  const candidate = manifest.revisions['v2.0.0'];
  candidate.status = 'Active';
  save();
  assert.throws(() => readDesign(root, { base }), /independent design reviewer/);
  write('docs/evidence/design-review.md', 'Independent review');
  candidate.approval = {
    reviewer: 'reviewer', author: 'implementer', reviewedRevision: base, designFingerprint: proposed.designFingerprint,
    evidence: 'docs/evidence/design-review.md', evidenceSha256: createHash('sha256').update('Independent review').digest('hex'),
  };
  save();
  assert.equal(readDesign(root, { base, delivery: true }).designVersion, 'v2.0.0');
  assert.throws(() => readDesign(root, { selected: 'v1.0.0', base }), /unavailable/);
  candidate.original = { version: 'new-claim', verification: 'verified' };
  save();
  assert.throws(() => readDesign(root, { base }), /Reviewed design metadata changed/);
  candidate.original = { version: null, verification: 'unverified' };
  save();
  write('docs/design/references/v2/source.md', 'drift');
  assert.throws(() => readDesign(root, { base }), /exact design assets/);
});

test('an exact GIL receipt leaves remaining layers pending and disallows stale evidence', t => {
  const { root, base, write } = fixture(t);
  const gil = Buffer.from('example');
  const design = readDesign(root, { forBuild: true });
  const build = { ...design, sourceRevision: base, sha256: createHash('sha256').update(gil).digest('hex') };
  assert.deepEqual(checkBuild(root, build, gil), design);
  assert.throws(() => checkBuild(root, build, Buffer.from('stale')), /GIL SHA-256 mismatch/);
  const content = JSON.stringify(build);
  write('BUILD.json', content);
  const report = initialAcceptance(build, content);
  assert.equal(checkAcceptance(root, build, report).verdict, 'NO-GO');
  assert.throws(() => checkAcceptance(root, build, report, { requireGo: true }), /unsatisfied/);
  report.layers.rules.candidate = { ...report.candidate, sourceRevision: '0'.repeat(40) };
  assert.throws(() => checkAcceptance(root, build, report), /Stale evidence/);
  report.layers.rules.candidate = report.candidate;
  report.layers.rules.status = 'passed';
  assert.throws(() => checkAcceptance(root, build, report), /dual-lua-run/);
  report.layers.rules.status = 'pending';
  report.layers.rules.artifacts = [{ ...report.layers.gil.artifacts[0], kind: 'dual-lua-run' }];
  assert.throws(() => checkAcceptance(root, build, report), /reused across layers/);
});

test('the optional TASK-76 reference gate requires complete, exact-candidate evidence', t => {
  const { root, base, write } = fixture(t);
  const digest = bytes => createHash('sha256').update(bytes).digest('hex');
  const build = { ...readDesign(root, { forBuild: true }), sourceRevision: base, sha256: digest('GIL'),
    buildId: `${base.slice(0, 12)}-${'a'.repeat(32)}`, friendDuel: false, originalVersion: 'public-source' };
  const manifest = JSON.stringify(build);
  write('BUILD.json', manifest);
  const scope = { friendDuel: false };
  const report = initialAcceptance(build, manifest, scope);
  const verify = (requireReference = true) => checkAcceptance(root, build, report, { requireReference, scope });
  assert.equal(verify(false).referenceStatus, undefined);
  assert.throws(() => verify(), /TASK-76 reference receipts are required/);

  const artifact = (file, kind, bytes) => {
    write(file, bytes);
    return { path: file, kind, sha256: digest(bytes) };
  };
  const shot = artifact('reference.png', 'reference-capture', Buffer.from('89504e470d0a1a0a', 'hex'));
  const clips = ['arena', 'solo_room'].map(mode => artifact(`${mode}.mp4`, 'reference-clip', `0000ftyp${mode}`));
  const ids = Array.from({ length: 16 }, (_, index) => `R${String(index + 1).padStart(2, '0')}`);
  const trajectory = { schema: 1, workItem: 'TASK-76', source: {
    version: build.originalVersion, sha256: digest('source'), url: 'https://example.invalid/video',
    durationMs: 1000, viewport: '852x480', precision: 'Observed time ranges from the public version',
  }, intervals: [{ startMs: 0, endMs: 1000, items: ids, observation: 'Indexed source' }] };
  const evidence = (asset, viewport, mode = 'arena') => ({
    path: asset.path, sha256: asset.sha256, mode, viewport, playback: '1x', reproduce: 'Actual input path',
  });
  const canvases = ['1600x900', '1280x720', '1560x720'];
  const fullRuns = ['arena', 'solo_room'].map((mode, index) => ({ mode, scope: 'full', ok: true,
    sourceRevision: build.sourceRevision, buildId: build.buildId, gilSha256: build.sha256,
    clipFilename: clips[index].path, sha256: clips[index].sha256,
    runtimeViewport: canvases[index].split('x').map(Number), fps: 30, frameNumber: 300,
    actionTrace: [{ frame: 10, role: mode }],
    timeline: ['lobby', 'shop', 'battle', 'battle', 'terminal', 'restart', 'return_lobby', 'reopen']
      .map((event, step) => ({ event, frame: step * 30 })),
  }));
  const review = { schema: 1, workItem: 'TASK-76', candidate: report.candidate, sourceSha256: trajectory.source.sha256,
    author: 'implementation', reviewers: { visual: 'review1', interaction: 'review2', engineering: 'review3' },
    items: ids.map((id, index) => ({ id, status: 'PASS', source: 'Source', target: 'Target', observation: 'Observed',
      evidence: [evidence(['R07', 'R08', 'R09', 'R13', 'R15'].includes(id) ? clips[0] : shot, canvases[index % 3])] })),
    flows: ['arena', 'solo_room'].map((mode, index) => ({ mode, runtimeReceipt: `${mode}-receipt.json`,
      capture: evidence(clips[index], canvases[index], mode),
    })),
  };
  const record = (status = 'passed') => {
    report.layers.reference = { status, workItem: 'TASK-76', candidate: report.candidate, reason: 'Reviewer outcome', artifacts: [
      shot, ...clips,
      ...fullRuns.map(run => artifact(`${run.mode}-receipt.json`, 'reference-input', JSON.stringify(run))),
      artifact('trajectory.json', 'source-trajectory', JSON.stringify(trajectory)),
      artifact('review.json', 'design-review', JSON.stringify(review)),
    ] };
  };
  record();
  assert.equal(verify().referenceStatus, 'passed');
  assert.equal(report.layers.officialMobile.status, 'pending');

  review.items[0].status = 'BLOCKED';
  record('pending');
  assert.equal(verify(false).referenceStatus, 'pending');
  assert.throws(() => verify(), /unresolved items/);
  record();
  assert.throws(() => verify(), /contradicts/);
  review.items[0].status = 'PASS';

  const last = review.items.pop();
  record();
  assert.throws(() => verify(), /R01–R16/);
  review.items.push(last);
  trajectory.intervals[0].startMs = 1;
  record();
  assert.throws(() => verify(), /continuous at 0 ms/);
  trajectory.intervals[0].startMs = 0;

  fullRuns[0].sha256 = digest('other clip');
  record();
  assert.throws(() => verify(), /clip hash differs/);
  fullRuns[0].sha256 = clips[0].sha256;
  review.candidate = { ...report.candidate, buildId: 'other' };
  record();
  assert.throws(() => verify(), /another candidate/);
  review.candidate = report.candidate;
  review.items[8].evidence = [evidence(shot, canvases[0])];
  record();
  assert.throws(() => verify(), /R09 requires continuous/);
});

test('only the configured profile can freeze exact Owner-approved bytes', t => {
  const { root, base, write } = fixture(t);
  const digest = bytes => createHash('sha256').update(bytes).digest('hex');
  const design = readDesign(root, { forBuild: true });
  const makeCandidate = (friendDuel, scope) => {
    const build = { ...design, sourceRevision: base, sha256: digest('example'),
      buildId: `${base.slice(0, 12)}-${'b'.repeat(32)}`, friendDuel,
      controlCount: friendDuel ? 956 : 996, overlayControlCount: friendDuel ? 244 : 0,
      totalControlCount: friendDuel ? 1200 : 996, signals: ['AP_StageExit'],
      ...(!friendDuel && { uiTopology: { mode: 'single-authored-root', name: 'AutoPetsTurtleV3',
        containerId: 1073741845, rootId: 1073741846, rootCount: 1 } }) };
    const { hostFlow, faults, simulatorFlow, simulatorHits, simulatorPaints, singleRootSimulatorFlow, petpediaHits, officialFlow } = runtimeAcceptanceCases;
    const flows = { arena: [...hostFlow], solo_room: [...hostFlow, 'standings', 'room_final_standings', 'food_aim_standings_restore'] };
    if (!friendDuel) {
      const entry = 'auto_pets_turtle_v3';
      const names = [entry, 'turtle_art_pkg', 'turtle_client_pkg', 'turtle_engine_pkg'];
      const sourceHashes = Object.fromEntries(names.map(name => [name, digest(name)]));
      build.scriptSizes = Object.fromEntries(names.map(name => [name, name.length]));
      build.scriptHashes = sourceHashes;
      const observer = { schema: 1, entry, rootCount: 1, crossRootCalls: 0, auxiliaryMounts: 0,
        buildStartup: `AUTO_PETS_BUILD sha=${base.slice(0, 12)} build=${build.buildId}`, sourceHashes,
        flowModes: ['arena', 'solo_room'], flows };
      build.runtimeReadback = { source: 'gil_readback', entry, uiTopology: build.uiTopology,
        lua53: { ...observer, runtime: 'Lua 5.3' }, lua54: { ...observer, runtime: 'Lua 5.4' } };
    }
    const manifest = JSON.stringify(build, null, 2) + '\n';
    write('BUILD.json', manifest);
    const report = initialAcceptance(build, manifest, scope);
    const evidence = (kind, file, contents = kind) => {
      write(file, contents);
      return { kind, path: file, sha256: digest(contents) };
    };
    const pass = (layer, artifacts, device) => {
      report.layers[layer] = { status: 'passed', candidate: report.candidate, artifacts, device };
    };
    const runs = ['Lua 5.3', 'Lua 5.4'].map(runtime => ({
      schema: 2, runtime,
      layout: { source: 'platform/turtle_layout.mjs', profile: 'solo', mode: 'single-authored-root', rootCount: 1,
        auxiliaryMounts: 0, missingChild: 'nil', group1Nodes: 996, group2Nodes: 0 },
      flows: structuredClone(flows),
      faults: { ...structuredClone(faults), 'FI-09': { ...faults['FI-09'], throws: 1 },
        'FI-12': { ...faults['FI-12'], throws: 1 } },
      metrics: { idleFrames: 120, idleRootReads: 0, crossRootCalls: 0, idleProjections: 0,
        rerollProjections: 1, maxListenersPerEvent: 1, cursorListenersAfterDestroy: 0 },
    }));
    const recordRules = () => pass('rules', [evidence('dual-lua-run', 'rules.log', [
      `SAP_RULES_REVISION=${base}`,
      ...runs.map(run => `SAP_RUNTIME_EVIDENCE=${JSON.stringify(run)}`),
      'Turtle audit: 64 seeds, canonical state byte-identical on Lua 5.4 and 5.3',
      'SAP_TURTLE_RESULT=passed', 'SAP_RULES_RESULT=passed', '',
    ].join('\n'))]);
    const canvases = ['1600x900', '1280x720'];
    const { projection } = buildTurtleSoloLayout('AutoPetsTurtleV3', 'auto_pets_turtle_v3');
    const pngs = canvases.flatMap(canvas => {
      const png = Buffer.alloc(24);
      png.write('89504e470d0a1a0a0000000d49484452', 'hex');
      const [width, height] = canvas.split('x').map(Number);
      png.writeUInt32BE(width, 16);
      png.writeUInt32BE(height, 20);
      const names = friendDuel ? [`${canvas}.png`] : ['arena', 'solo_room'].flatMap(mode =>
        [...petpediaCaptureTags, ...lobbyCaptureTags].map(tag => `sim-${mode}-${tag}-${canvas}.png`));
      return names.map(filename => ({ canvas, filename, png }));
    });
    const simulator = {
      ok: true, status: 'executed', textDefects: [], friendDuel,
      mapSha256: build.sha256, sourceRevision: base, designVersion: design.designVersion, buildId: build.buildId,
      controlCount: build.controlCount, overlayControlCount: build.overlayControlCount,
      totalControlCount: build.totalControlCount,
      ...(friendDuel
        ? { overlayMount: { source: 'gil_readback', timing: 'late_after_entry_start', simulatedPlatformMount: true,
          provesOfficialPlatformMount: false, pathFallback: false } }
        : { authoredRoot: { mode: 'single-authored-root', name: build.uiTopology.name, containerId: build.uiTopology.containerId,
          authoredRootId: build.uiTopology.rootId, rootCount: 1, auxiliaryMounts: 0, pathFallback: false } }),
      captures: pngs.map(({ canvas, filename, png }) => ({ canvas, filename, bytes: png.length, assetWarnings: 0 })),
      modes: Object.fromEntries(['arena', 'solo_room'].map(mode => {
        const room = mode === 'solo_room';
        const checkpoints = [...simulatorFlow, ...(room ? ['standings', 'room_final_standings'] : [])];
        if (!friendDuel) {
          checkpoints.push(...singleRootSimulatorFlow);
          if (room) checkpoints.push('food_aim_standings_restore');
        }
        function witness(path) {
          if (friendDuel) return { path };
          const projectionView = Object.keys(projection.views).find(view => turtleSoloControlPath(projection, view, path));
          return { rolePath: path, rootId: build.uiTopology.rootId, runtimeRootId: 1, projectionView,
            physicalPath: turtleSoloControlPath(projection, projectionView, path) };
        }
        const hits = [...simulatorHits, ...(friendDuel ?
          [room ? 'Stage/LobbyFront/BtnRoomHit' : 'Stage/LobbyFront/BtnArenaHit'] :
          [...petpediaHits, ...runtimeAcceptanceCases.soloLobbyHits]),
          ...(room ? ['Stage/TopHud/BtnStandingsHit'] : [])]
          .map((path, index) => ({ ...witness(path), authoredControlId: index + 100, controlId: index + 1, hitId: index + 1 }));
        const paints = [...simulatorPaints, ...(room ? ['Stage2/StandingsTable/Row1Text', 'Stage2/StandingsTable/Row1Rank'] : [])]
          .map((path, index) => ({ ...witness(path), authoredControlId: index + 100, controlId: index + 1, paintedId: index + 1,
            activeInHierarchy: true, visibleLines: 1 }));
        const geometry = Object.fromEntries(lobbyButtonKeys.map((key, index) =>
          [key, { cx: 640, cy: 200 + 40 * index, w: 340, h: 36 }]));
        return [mode, { ok: true, canvases, byCanvas: Object.fromEntries(canvases.map(canvas =>
          [canvas, structuredClone({ checkpoints, hits, paints, rootId: build.uiTopology?.rootId, runtimeRootId: 1,
            lobbyGeometry: { idle: geometry, [mode]: geometry } })])) }];
      })),
    };
    const recordSimulator = () => {
      const present = new Set(simulator.captures.map(({ filename }) => filename));
      pass('simulator', [evidence('runtime-receipt', 'sim.json', JSON.stringify(simulator)),
        ...pngs.filter(({ filename }) => present.has(filename))
          .map(({ filename, png }) => evidence('runtime-capture', filename, png))]);
    };
    recordRules();
    recordSimulator();
    const candidate = { sourceRevision: base, buildId: build.buildId, sha256: build.sha256 };
    const officialLog = `AUTO_PETS_BUILD sha=${base.slice(0, 12)} build=${build.buildId}\n`;
    function recordOfficial(layer, log = officialLog, observations = officialFlow) {
      const device = { clientVersion: 'client', hardware: 'device', observedAt: 'date', runId: layer, buildId: build.buildId };
      const capture = `${layer}/capture.webm`;
      const review = { candidate, runId: device.runId, observations: observations.map(id =>
        ({ id, visible: true, hit: true, continued: true, capture })) };
      pass(layer, [evidence('official-input-log', `${layer}/run.log`, log),
        evidence('official-capture', capture), evidence('device-review', `${layer}/review.json`, JSON.stringify(review))], device);
    }
    recordOfficial('officialPc');
    recordOfficial('officialMobile');
    const nativeReadback = friendDuel ? undefined : {
      uiTopology: build.uiTopology,
      scripts: Object.entries(build.runtimeReadback.lua53.sourceHashes).map(([name, sha256]) => ({ name, sha256 })),
    };
    write('DOWNLOAD.json', JSON.stringify({ ...candidate, artifactId: '42', buildManifestSha256: digest(manifest), nativeReadback }));
    const check = () => checkAcceptance(root, build, report, { requireGo: true, scope });
    const checkDelivery = () => checkAcceptance(root, build, report, { requireDelivery: true, scope });
    return { report, candidate, check, checkDelivery, manifest, runs, recordRules, simulator, recordSimulator, recordOfficial };
  };

  const solo = makeCandidate(false, { friendDuel: false });
  assert.equal(solo.report.layers.officialMultiplayer.status, 'N/A');
  assert.equal(solo.checkDelivery().releaseProfile, true);
  const recovery = solo.runs[0].faults['FI-12'];
  delete solo.runs[0].faults['FI-12'];
  solo.recordRules();
  assert.throws(solo.checkDelivery, /Lua 5.3: missing FI-12/);
  solo.runs[0].faults['FI-12'] = recovery;
  solo.recordRules();
  const omittedIndex = solo.simulator.captures.findIndex(({ filename }) =>
    filename === 'sim-solo_room-petpedia-sloth-1280x720.png');
  const [omitted] = solo.simulator.captures.splice(omittedIndex, 1);
  solo.recordSimulator();
  assert.throws(solo.checkDelivery, /Simulator capture filenames: missing sim-solo_room-petpedia-sloth-1280x720\.png/u);
  solo.simulator.captures.push(omitted);
  solo.recordSimulator();
  const arena = solo.simulator.modes.arena.byCanvas['1280x720'];
  const namingTitle = arena.paints.find(paint => paint.rolePath === 'Stage2/Overlays/ModalTitle');
  namingTitle.activeInHierarchy = false;
  solo.recordSimulator();
  assert.throws(solo.checkDelivery, /arena 1280x720: ineffective projection at Stage2\/Overlays\/ModalTitle/);
  namingTitle.activeInHierarchy = true;
  namingTitle.visibleLines = 0;
  solo.recordSimulator();
  assert.throws(solo.checkDelivery, /arena 1280x720: no visible text at Stage2\/Overlays\/ModalTitle/);
  namingTitle.visibleLines = 1;
  solo.recordSimulator();
  solo.simulator.authoredRoot.auxiliaryMounts = 1;
  solo.recordSimulator();
  assert.throws(solo.checkDelivery, /without auxiliary mounts/);
  solo.simulator.authoredRoot.auxiliaryMounts = 0;
  solo.recordSimulator();
  solo.runs[1].layout.auxiliaryMounts = 1;
  solo.recordRules();
  assert.throws(solo.checkDelivery, /strict Host used an auxiliary mount/);
  solo.runs[1].layout.auxiliaryMounts = 0;
  solo.recordRules();
  assert.equal(solo.checkDelivery().releaseProfile, true);
  assert.throws(solo.check, /OWNER.json/);
  write('OWNER.json', JSON.stringify({ owner: 'Owner', approved: true, candidate: { ...solo.candidate, sha256: 'wrong' } }));
  assert.throws(solo.check, /another package/);
  write('OWNER.json', JSON.stringify({ owner: 'Owner', approved: true, candidate: solo.candidate }));
  solo.recordOfficial('officialPc', 'AUTO_PETS_BUILD sha=000000000000 build=000000000000-00000000000000000000000000000000\n');
  assert.throws(solo.check, /officialPc: raw startup log used another build/);
  solo.recordOfficial('officialPc', undefined, ['petpedia_open_close']);
  assert.throws(solo.check, /officialPc: missing settings_open_close/);
  solo.recordOfficial('officialPc');
  assert.equal(solo.check().verdict, 'GO');
  write('BUILD.json', solo.manifest.trim());
  assert.throws(solo.check, /Evidence checksum mismatch/);
  write('BUILD.json', solo.manifest);
  solo.report.layers.simulator.status = 'failed';
  solo.report.layers.simulator.reason = 'Observed defect';
  assert.throws(solo.check, /simulator/);

  const diagnostic = makeCandidate(true, { friendDuel: false });
  assert.throws(diagnostic.check, /releaseProfile/);
  const future = makeCandidate(true, { friendDuel: true });
  assert.equal(future.report.layers.officialMultiplayer.status, 'pending');
  assert.throws(future.check, /officialMultiplayer/);
  future.report.layers.officialMultiplayer.status = 'N/A';
  assert.throws(future.check, /Required evidence cannot be N\/A/);
});
