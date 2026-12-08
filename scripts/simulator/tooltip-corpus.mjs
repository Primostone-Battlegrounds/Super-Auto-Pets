import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { buildTurtleOverlayLayout } from '../../platform/turtle_layout.mjs';

export async function verifyTooltipCorpus({ repoRoot, simRoot, luaBin, layout, projection }) {
  const { textLayout } = await import(pathToFileURL(path.join(simRoot, 'studio/play/text-layout.js')));
  const output = execFileSync(luaBin, ['-E', 'tests/turtle/test_wave1_visual_preview_and_fidelity.lua', '--tooltip-corpus'], {
    cwd: repoRoot, encoding: 'utf8', maxBuffer: 16 * 1024 * 1024,
  });
  const stage = layout.controls.find(control => control.name === 'Stage');
  const chrome = stage.children.find(control => control.name === 'PageChrome');
  const card = chrome.children.find(control => control.name === 'Tooltip');
  const fields = new Map(card.children.filter(control => control.kind === 'text').map(control => [control.name, control.text]));
  // The legacy mock still renders a tier label. The Solo die is checked from raster captures.
  const legacyCatalog = buildTurtleOverlayLayout().controls.find(control => control.name === 'Stage2')
    .children.find(control => control.name === 'PetpediaFront');
  const legacyTier = legacyCatalog.children.find(control => control.name === 'CodexGrid')
    .children.find(control => control.name === 'DetailTierVal').text;
  const scenarios = new Set();
  const measured = new Set();
  const rows = output.trimEnd().split('\n');
  for (const row of rows) {
    const [scenario, field, width, height, escaped] = row.split('\t');
    scenarios.add(scenario);
    const key = JSON.stringify([field, width, height, escaped]);
    if (measured.has(key)) continue;
    const spec = fields.get(field) ?? (field === 'DetailTierVal' ? legacyTier
      : projection.nodes['Stage2/PetpediaFront/CodexGrid/' + field]?.text);
    assert.ok(spec, 'missing text specification for ' + field);
    const text = escaped.replaceAll('\\n', '\n');
    const result = textLayout({ kind: 'textbox', text, fontSize: spec.fontSize,
      minimumFontSize: spec.minFontSize, adaptiveFontSize: spec.autoSize }, Number(width), Number(height));
    assert.ok(result.fits && result.visibleLineCount === result.lines.length,
      `${scenario} ${field}: ${width}×${height} shows ${result.visibleLineCount}/${result.lines.length} lines: ${text}`);
    measured.add(key);
  }
  assert.ok(scenarios.size > 0 && rows.length > 0);
  return { scenarios: scenarios.size, visibleTextFields: rows.length, distinctLayouts: measured.size };
}
