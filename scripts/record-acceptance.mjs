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

const [directory, ruleLog, simulatorDirectory] = process.argv.slice(2);
assert.ok(directory && ruleLog, 'Usage: node scripts/record-acceptance.mjs <package> <rule-log> [simulator-directory]');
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

console.log(JSON.stringify(checkAcceptance(directory, build, report, { scope, requireDelivery: Boolean(simulatorReceipt) })));
fs.writeFileSync(reportPath, JSON.stringify(report, null, 2) + '\n');
const files = new Set(['super-auto-pets.gil', 'BUILD.json', 'README.md', 'ACCEPTANCE.json', 'MCP-FIXTURE-LICENSE.txt']);
for (const layer of Object.values(report.layers)) for (const artifact of layer.artifacts) files.add(artifact.path);
fs.writeFileSync(path.join(directory, 'SHA256SUMS'), [...files].sort().map(file =>
  `${sha256(fs.readFileSync(path.join(directory, file)))}  ${file}`).join('\n') + '\n');
