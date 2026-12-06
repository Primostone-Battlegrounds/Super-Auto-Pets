import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  checkAcceptance, checkNativeRuntimeEvidence, checkRuntimeRuleLog, checkSimulatorCaptures, checkSimulatorEvidence,
} from './acceptance-gate.mjs';
import { checkBuild } from './design-contract.mjs';
import { readProductRelease } from './product-release.mjs';
import { checkTaskReference, readReferenceInput, referenceAssetKinds, referenceWorkItem } from './task-reference.mjs';

const [directory, ruleLog, ...options] = process.argv.slice(2);
const simulatorDirectory = options[0] === '--reference-dir' ? undefined : options.shift();
const [referenceOption, referenceDirectory, ...extra] = options;
assert.ok(directory && ruleLog && (referenceOption === undefined || (referenceOption === '--reference-dir' && referenceDirectory))
  && extra.length === 0,
'Usage: node scripts/record-acceptance.mjs <package> <rule-log> [simulator-directory] [--reference-dir <directory>]');
const build = JSON.parse(fs.readFileSync(path.join(directory, 'BUILD.json')));
const reportPath = path.join(directory, 'ACCEPTANCE.json');
const report = JSON.parse(fs.readFileSync(reportPath));
const gil = fs.readFileSync(path.join(directory, 'super-auto-pets.gil'));
const root = fileURLToPath(new URL('../', import.meta.url));
const scope = readProductRelease(root).scope;
const sha256 = value => createHash('sha256').update(value).digest('hex');
checkBuild(root, build, gil, { selected: build.designVersion });
checkAcceptance(directory, build, report, { scope });

function copyEvidence(bytes, relative, kind) {
  const target = path.join(directory, relative);
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.writeFileSync(target, bytes);
  return { path: relative, kind, sha256: sha256(bytes) };
}

const rules = fs.readFileSync(ruleLog);
checkRuntimeRuleLog(rules.toString('utf8'), build);

let simulatorReceipt;
const captures = new Map();
if (simulatorDirectory) {
  checkNativeRuntimeEvidence(build);
  simulatorReceipt = fs.readFileSync(path.join(simulatorDirectory, 'receipt.json'));
  const simulator = JSON.parse(simulatorReceipt);
  checkSimulatorEvidence(simulator, build);
  assert.ok(Array.isArray(simulator.captures), 'Simulator must describe its captures');
  for (const { filename } of simulator.captures) {
    assert.match(filename, /^[-.\w]+\.png$/u);
    captures.set(filename, fs.readFileSync(path.join(simulatorDirectory, filename)));
  }
  checkSimulatorCaptures(simulator, captures);
}

report.layers.rules = {
  status: 'passed', candidate: report.candidate,
  artifacts: [copyEvidence(rules, 'evidence/rules.log', 'dual-lua-run')],
};

if (simulatorReceipt) {
  const artifacts = [copyEvidence(simulatorReceipt, 'evidence/simulator/receipt.json', 'runtime-receipt')];
  for (const [filename, bytes] of captures) {
    artifacts.push(copyEvidence(bytes, 'evidence/simulator/' + filename, 'runtime-capture'));
  }
  report.layers.simulator = { status: 'passed', candidate: report.candidate, artifacts };
}

if (referenceDirectory) {
  assert.equal(build.friendDuel, false, 'TASK-76 reference receipts must describe the formal solo package');
  const referenceRoot = fs.realpathSync(referenceDirectory);
  const readAsset = (filename, kind) => {
    assert.match(filename, /^[-\w][-.\w]*$/u, 'Reference inputs must have single-component filenames');
    const source = fs.realpathSync(path.join(referenceRoot, filename));
    assert.equal(path.dirname(source), referenceRoot, 'Reference input must be directly in the evidence directory');
    const bytes = fs.readFileSync(source);
    return { path: `evidence/reference/${filename}`, bytes, kind, sha256: sha256(bytes) };
  };
  const trajectoryFile = readAsset('source-trajectory.json', 'source-trajectory');
  const reviewFile = readAsset('design-review.json', 'design-review');
  const trajectory = JSON.parse(trajectoryFile.bytes);
  const review = JSON.parse(reviewFile.bytes);
  assert.ok(review.assets === undefined || Array.isArray(review.assets), 'Invalid reference asset list');
  const supplementary = (review.assets ?? []).map(({ filename, kind }) => {
    assert.ok(referenceAssetKinds.has(kind), `Unknown reference asset kind: ${kind}`);
    assert.ok(!['source-trajectory.json', 'design-review.json'].includes(filename), 'Reserved reference receipt filename');
    return readAsset(filename, kind);
  });
  const files = [trajectoryFile, reviewFile, ...supplementary];
  assert.equal(new Set(files.map(file => file.path)).size, files.length, 'Duplicate reference asset filenames');
  const tagged = Object.entries(report.layers)
    .filter(([layer]) => layer !== 'reference')
    .flatMap(([, layer]) => layer.artifacts);
  const assets = files.map(file => file.kind === 'reference-input' ? readReferenceInput(file, file.bytes, report.candidate) : file);
  const artifactIndex = new Map([...tagged, ...assets].map(artifact => [artifact.path, artifact]));
  const status = checkTaskReference(trajectory, review, report.candidate, artifactIndex);
  report.layers.reference = {
    workItem: referenceWorkItem,
    status,
    candidate: report.candidate,
    artifacts: files.map(file => copyEvidence(file.bytes, file.path, file.kind)),
    ...(status !== 'passed' && { reason: 'TASK-76 review records unresolved reference items.' }),
  };
}

console.log(JSON.stringify(checkAcceptance(directory, build, report, { scope, requireDelivery: Boolean(simulatorReceipt) })));
fs.writeFileSync(reportPath, JSON.stringify(report, null, 2) + '\n');
const files = new Set(['super-auto-pets.gil', 'BUILD.json', 'README.md', 'ACCEPTANCE.json', 'MCP-FIXTURE-LICENSE.txt']);
for (const layer of Object.values(report.layers)) for (const artifact of layer.artifacts) files.add(artifact.path);
fs.writeFileSync(path.join(directory, 'SHA256SUMS'), [...files].sort().map(file =>
  `${sha256(fs.readFileSync(path.join(directory, file)))}  ${file}`).join('\n') + '\n');
