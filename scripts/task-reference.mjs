import assert from 'node:assert/strict';
import path from 'node:path';

export const referenceWorkItem = 'TASK-76';
export const referenceAssetKinds = new Set(['reference-capture', 'reference-clip', 'reference-input']);
const afterEvidenceKinds = new Set([...referenceAssetKinds, 'runtime-capture', 'runtime-receipt']);
const referenceItems = Array.from({ length: 16 }, (_, index) => `R${String(index + 1).padStart(2, '0')}`);
const clipItems = new Set(['R07', 'R08', 'R09', 'R13', 'R15']);
const visibleEvidenceKinds = new Set(['reference-capture', 'reference-clip', 'runtime-capture']);
const currentModes = ['arena', 'solo_room'];
const flowStates = ['lobby', 'shop', 'battle', 'terminal', 'restart', 'return_lobby', 'reopen'];
const sha256 = /^[a-f0-9]{64}$/u;
const dimensions = /^[1-9]\d*x[1-9]\d*$/u;
const hasText = value => typeof value === 'string' && value.trim().length > 0;

export function readReferenceInput(artifact, bytes, candidate) {
  const receipt = JSON.parse(bytes);
  assert.deepEqual([receipt.sourceRevision, receipt.buildId, receipt.gilSha256],
    [candidate.sourceRevision, candidate.buildId, candidate.sha256], `Reference input describes another build: ${artifact.path}`);
  return { ...artifact, receipt };
}

function checkTrajectory(trajectory, candidate) {
  assert.equal(trajectory.schema, 1);
  assert.equal(trajectory.workItem, referenceWorkItem);
  const { source, intervals } = trajectory;
  assert.equal(source.version, candidate.originalVersion, 'Reference trajectory differs from the bound design source');
  assert.match(source.sha256, sha256);
  assert.match(source.url, /^https?:\/\//u);
  assert.ok(Number.isSafeInteger(source.durationMs) && source.durationMs > 0, 'Missing reference duration');
  assert.match(source.viewport, dimensions);
  assert.ok(hasText(source.precision), 'Describe the actual source quality and its limits');
  assert.ok(Array.isArray(intervals) && intervals.length > 0, 'Reference coverage is missing');
  let end = 0;
  const itemCoverage = new Set();
  for (const interval of intervals) {
    assert.equal(interval.startMs, end, `Reference coverage must be continuous at ${end} ms`);
    assert.ok(Number.isSafeInteger(interval.endMs) && interval.endMs > end, 'Reference coverage intervals must advance');
    assert.ok(hasText(interval.observation) && Array.isArray(interval.items), 'Each reference interval needs an observation');
    for (const id of interval.items) {
      assert.ok(referenceItems.includes(id), `Unknown reference interval item: ${id}`);
      itemCoverage.add(id);
    }
    end = interval.endMs;
  }
  assert.equal(end, source.durationMs, 'Reference coverage differs from the actual source duration');
  return itemCoverage;
}

function checkEvidence(references, artifacts, context) {
  assert.ok(Array.isArray(references) && references.length > 0, `${context} missing candidate evidence`);
  return references.map(reference => {
    const asset = artifacts.get(reference.path);
    assert.ok(asset && afterEvidenceKinds.has(asset.kind) && asset.sha256 === reference.sha256,
      `${context} unbound evidence: ${reference.path}`);
    assert.ok(hasText(reference.reproduce), `${context} evidence needs a reproduction entry`);
    assert.ok(['lobby', ...currentModes].includes(reference.mode), `${context} evidence needs an actual mode`);
    assert.match(reference.viewport, dimensions, `${context} evidence needs its viewport`);
    assert.ok(hasText(reference.playback), `${context} evidence needs its playback context`);
    return asset;
  });
}

function checkFlows(flows, artifacts) {
  assert.ok(Array.isArray(flows) && flows.length === currentModes.length, 'Provide one continuous full flow per mode');
  assert.deepEqual(flows.map(flow => flow.mode).sort(), currentModes, 'Full flows must cover the two distinct formal modes');
  assert.equal(new Set(flows.map(flow => flow.capture.path)).size, flows.length, 'Full modes cannot reuse one clip');
  for (const flow of flows) {
    const [asset] = checkEvidence([flow.capture], artifacts, flow.mode);
    assert.equal(asset.kind, 'reference-clip', `${flow.mode} full flow needs a continuous recording`);
    assert.equal(flow.capture.mode, flow.mode, `${flow.mode} full flow references another mode`);
    const run = artifacts.get(flow.runtimeReceipt)?.receipt;
    assert.ok(run?.ok === true && run.scope === 'full' && run.mode === flow.mode,
      `${flow.mode} requires its raw full-flow runtime receipt`);
    assert.equal(run.sha256, asset.sha256, `${flow.mode} clip hash differs from the runtime receipt`);
    assert.equal(run.clipFilename, path.basename(asset.path), `${flow.mode} uses a different clip from the runtime receipt`);
    assert.equal(run.runtimeViewport?.join('x'), flow.capture.viewport, `${flow.mode} capture uses a different viewport`);
    assert.ok(Number.isSafeInteger(run.fps) && run.fps > 0 && Number.isSafeInteger(run.frameNumber) && run.frameNumber > 1
      && Array.isArray(run.actionTrace) && run.actionTrace.length > 0 && Array.isArray(run.timeline),
    `${flow.mode} is missing its recorded frames, input or timeline`);
    let previousFrame = -1;
    let checkpoint = 0;
    let battles = 0;
    for (const { frame, event } of run.timeline) {
      assert.ok(Number.isSafeInteger(frame) && frame > previousFrame && frame < run.frameNumber,
        `${flow.mode} full flow checkpoints must advance within the recorded video`);
      if (event === flowStates[checkpoint]) checkpoint += 1;
      if (event === 'battle' && checkpoint === 3) battles += 1;
      previousFrame = frame;
    }
    assert.equal(checkpoint, flowStates.length, `${flow.mode} full flow misses a required checkpoint`);
    assert.ok(battles >= 2, `${flow.mode} full flow must witness multiple rounds before its terminal state`);
  }
}

export function checkTaskReference(trajectory, review, candidate, artifacts) {
  const itemCoverage = checkTrajectory(trajectory, candidate);
  assert.equal(review.schema, 1);
  assert.equal(review.workItem, referenceWorkItem);
  assert.deepEqual(review.candidate, candidate, 'The reference review describes another candidate');
  assert.equal(review.sourceSha256, trajectory.source.sha256, 'Reviewer used another reference source');
  const reviewers = ['visual', 'interaction', 'engineering'].map(role => review.reviewers?.[role]);
  const participants = [review.author, ...reviewers];
  assert.ok(participants.every(hasText) && new Set(participants).size === participants.length,
    'Identify a separate author and each of the three independent review roles');
  assert.ok(Array.isArray(review.items), 'Missing R01–R16 review items');
  assert.deepEqual(review.items.map(item => item.id).sort(), referenceItems, 'Review must contain R01–R16 once each');
  const viewports = new Set();
  for (const item of review.items) {
    assert.ok(['PASS', 'FAIL', 'BLOCKED'].includes(item.status), `${item.id} requires a valid outcome`);
    assert.ok(hasText(item.source) && hasText(item.target) && hasText(item.observation),
      `${item.id} requires its source, target and observed outcome`);
    if (item.id !== 'R01' && item.id !== 'R14') {
      assert.ok(itemCoverage.has(item.id), `${item.id} needs source trajectory evidence`);
    }
    if (item.status === 'BLOCKED') continue;
    const evidence = checkEvidence(item.evidence, artifacts, item.id);
    for (const reference of item.evidence) viewports.add(reference.viewport);
    if (item.status !== 'PASS') continue;
    assert.ok(evidence.some(asset => visibleEvidenceKinds.has(asset.kind)), `${item.id} requires candidate frames`);
    if (clipItems.has(item.id)) {
      assert.ok(evidence.some(asset => asset.kind === 'reference-clip'), `${item.id} requires continuous candidate evidence`);
    }
  }
  if (review.items.some(item => item.status === 'FAIL')) return 'failed';
  if (review.items.some(item => item.status === 'BLOCKED')) return 'pending';
  const wide = [...viewports].some(viewport => {
    const [width, height] = viewport.split('x').map(Number);
    return width * 6 === height * 13 || width * 9 === height * 20;
  });
  assert.ok(viewports.has('1600x900') && viewports.has('1280x720') && wide,
    'Review evidence needs both existing canvases and an actual wide mobile canvas');
  checkFlows(review.flows, artifacts);
  return 'passed';
}
