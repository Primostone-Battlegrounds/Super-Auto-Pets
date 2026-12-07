#!/usr/bin/env node
/**
 * Stage 0 PoC Reference Bridge — connects Stage 0 Dual-Axis Visual Gate outputs
 * to scripts/task-reference.mjs provenance validation helpers WITHOUT polluting
 * or falsely claiming full TASK-76 delivery acceptance.
 *
 * Explicitly labels result as gateScope: "STAGE0_POC_GATE" distinct from full
 * TASK76_REQUIRE_REFERENCE.
 */
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const defaultRepoRoot = path.resolve(__dirname, '../..');

const DEFAULT_FROZEN_TARGET_SHA256 = '2215170fd5f815e9f9e1615dd79e40dd8032c1312ec291a1fc8e25c1c3860eed';
const DEFAULT_VIDEO_SHA256 = '252ed9668095892d16c623f573f15fae6727e6896bc9dcdeaa5633ce3c7764d4';

const args = process.argv.slice(2);
const rawArgVal = (flag, fallback = null) => {
  const i = args.indexOf(flag);
  return i >= 0 && args[i + 1] && !args[i + 1].startsWith('--') ? args[i + 1] : fallback;
};
const pathArgVal = (flag, fallback = null) => {
  const v = rawArgVal(flag, null);
  return v ? path.resolve(v) : fallback;
};

const repoRoot = pathArgVal('--repo', defaultRepoRoot);
const frozenPath = pathArgVal('--frozen');
const telemetryPath = pathArgVal('--telemetry');
const gateReportPath = pathArgVal('--gate-report');
const outPath = pathArgVal('--out');
const expectedFrozenSha256 = rawArgVal('--expected-frozen-sha256', DEFAULT_FROZEN_TARGET_SHA256);
const expectedVideoSha256 = rawArgVal('--expected-video-sha256', DEFAULT_VIDEO_SHA256);

assert.ok(frozenPath && telemetryPath && gateReportPath && outPath,
  'Usage: node scripts/visual-gate/reference-bridge.mjs --frozen <json> --telemetry <json> --gate-report <json> --out <json> [--repo <dir>] [--expected-frozen-sha256 <hex>] [--expected-video-sha256 <hex>]');

const {
  readReferenceInput,
  referenceAssetKinds,
  referenceWorkItem,
} = await import(pathToFileURL(path.join(repoRoot, 'scripts/task-reference.mjs')));

const sha256File = p => createHash('sha256').update(fs.readFileSync(p)).digest('hex');

const frozenBytes = fs.readFileSync(frozenPath);
const frozenSha256 = createHash('sha256').update(frozenBytes).digest('hex');
assert.equal(frozenSha256, expectedFrozenSha256,
  `FROZEN TARGET TAMPERED! Expected ${expectedFrozenSha256}, got ${frozenSha256}`);
const frozen = JSON.parse(frozenBytes.toString('utf8'));
assert.equal(frozen.provenance.authoritative_video_sha256, expectedVideoSha256,
  'Authoritative 1080p video SHA-256 mismatch');

const telemetryBytes = fs.readFileSync(telemetryPath, 'utf8');
const telemetry = JSON.parse(telemetryBytes);
const gateReport = JSON.parse(fs.readFileSync(gateReportPath, 'utf8'));

// Verify real GIL identity & invoke scripts/task-reference.mjs::readReferenceInput()
assert.ok(fs.existsSync(telemetry.gilPath), `Missing GIL file: ${telemetry.gilPath}`);
const actualGilSha = sha256File(telemetry.gilPath);
assert.equal(actualGilSha, telemetry.gilSha256, 'Telemetry gilSha256 disagrees with GIL file on disk');

const candidate = {
  sourceRevision: telemetry.sourceRevision,
  buildId: telemetry.buildId,
  sha256: actualGilSha,
};

// Reuse scripts/task-reference.mjs core identity validator
const validatedReceipt = readReferenceInput(
  { path: path.basename(telemetryPath), kind: 'reference-input', sha256: sha256File(telemetryPath) },
  telemetryBytes,
  candidate,
);

// Cross-check gate report binding against candidate & frozen target
assert.equal(gateReport.frozen_target_sha256, expectedFrozenSha256, 'Gate report frozen target SHA mismatch');
assert.equal(gateReport.gil_sha256, actualGilSha, 'Gate report GIL SHA mismatch');
assert.equal(gateReport.build_id, candidate.buildId, 'Gate report buildId mismatch');

// Verify every PNG capture referenced in telemetry matches exact SHA-256 on disk
const verifiedArtifacts = [];
for (const [name, meta] of Object.entries(telemetry.captures)) {
  assert.ok(fs.existsSync(meta.path), `Missing capture artifact: ${meta.path}`);
  const actualSha = sha256File(meta.path);
  assert.equal(actualSha, meta.sha256, `Artifact SHA mismatch for ${name}`);
  verifiedArtifacts.push({
    name,
    kind: 'reference-capture',
    validTaskReferenceKind: referenceAssetKinds.has('reference-capture'),
    sha256: actualSha,
    viewport: `${meta.width}x${meta.height}`,
  });
}

const receipt = {
  schema_version: 'stage0-poc-reference-bridge-v1',
  gateScope: 'STAGE0_POC_GATE',
  distinctFromFullTask76: true,
  taskReferenceModule: 'scripts/task-reference.mjs',
  taskReferenceWorkItem: referenceWorkItem,
  task76FullGateStatus: 'N/A_STAGE0_SINGLE_BUTTON_POC',
  verifiedAtUtc: new Date().toISOString(),
  provenanceLock: {
    frozenTargetSha256: frozenSha256,
    frozenTargetLockVerified: true,
    authoritativeVideoSha256: expectedVideoSha256,
    readReferenceInputValidated: Boolean(validatedReceipt?.receipt),
  },
  candidate,
  verifiedArtifacts,
  visualGateSummary: {
    verdict: gateReport.verdict,
    axisSummary: gateReport.axis_summary,
    roiMae255: gateReport.metrics.roi_mae_255,
    failedChecks: gateReport.checks.filter(c => c.status !== 'PASS').map(c => c.id),
  },
  bridgeVerdict: gateReport.verdict,
};

fs.mkdirSync(path.dirname(outPath), { recursive: true });
fs.writeFileSync(outPath, JSON.stringify(receipt, null, 2) + '\n');
console.log(JSON.stringify({
  gateScope: receipt.gateScope,
  bridgeVerdict: receipt.bridgeVerdict,
  frozenTargetLockVerified: true,
  readReferenceInputValidated: true,
  artifactsVerified: verifiedArtifacts.length,
  failedChecks: receipt.visualGateSummary.failedChecks,
  outPath,
}, null, 2));
