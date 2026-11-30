#!/usr/bin/env node
/**
 * Beyond Simulator full visual & interactive verification for Turtle Pack v4.
 * Always enforces MILIASTRA_ALLOW_LIVE_WRITE=0 and mounts ONLY entry script on root
 * while keeping library scripts as require()-only (controlId: null).
 *
 * Outputs HD PNGs to docs/evidence/golden-ui/ (or --out <dir>):
 *   sim-lobby-1600x900.png, sim-lobby-1280x720.png
 *   sim-shop-1600x900.png,  sim-shop-1280x720.png
 *   sim-battle-1600x900.png, sim-battle-1280x720.png
 *   sim-settlement-1600x900.png
 *   sim-petpedia-1600x900.png
 */
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { nativeTurtle, turtleInterface, turtleScript, turtleSeed } from '../platform/turtle-native.mjs';

process.env.MILIASTRA_ALLOW_LIVE_WRITE = '0';

const repoRoot = fileURLToPath(new URL('..', import.meta.url));
const toolsRoot = path.resolve(repoRoot, '..', '.tools');
const mcpRoot = process.env.MILIASTRA_MCP_ROOT || path.join(toolsRoot, 'mcp');
const simRoot = process.env.MILIASTRA_SIM_ROOT || path.join(toolsRoot, 'simulator');
const scratchRoot = path.join(toolsRoot, 'sim-scratch');

const args = process.argv.slice(2);
const argVal = (flag, fallback) => {
  const idx = args.indexOf(flag);
  return idx >= 0 && args[idx + 1] ? path.resolve(args[idx + 1]) : fallback;
};
const gilArg = argVal('--gil', null);
const outDir = argVal('--out', path.join(repoRoot, 'docs/evidence/golden-ui'));
fs.mkdirSync(scratchRoot, { recursive: true });
fs.mkdirSync(outDir, { recursive: true });

const sceneSave = await import(pathToFileURL(path.join(mcpRoot, 'src/scene-save.mjs')));
const simSession = await import(pathToFileURL(path.join(simRoot, 'studio/play/session.js')));
const { renderPaintPng } = await import(pathToFileURL(path.join(simRoot, 'studio/host-png.js')));
const { ImageAssetStore } = await import(pathToFileURL(path.join(simRoot, 'studio/host/image-assets.js')));
const { LuaRuntime } = await import(pathToFileURL(path.join(simRoot, 'client/lua-runtime/src/index.js')));

const parse = createRequire(path.join(mcpRoot, 'package.json'))('luaparse').parse;

// 1. Obtain or build isolated temporary GIL
let mapPath = gilArg;
if (!mapPath) {
  const workDir = fs.mkdtempSync(path.join(scratchRoot, 'v4-sim-'));
  const fixture = path.join(mcpRoot, 'tests/fixtures/editor-2026-10-26-shapes.gil');
  const bundle = nativeTurtle(parse);
  let cur = path.join(workDir, 'input.gil');
  fs.copyFileSync(fixture, cur);
  for (const s of bundle.libraryScripts) {
    cur = sceneSave.setClientScript({ mapPath: cur, name: s.name, source: s.source, outputName: 'lib-' + s.name }, workDir).mapPath;
  }
  cur = sceneSave.setClientScript({
    mapPath: cur,
    name: turtleScript,
    source: bundle.source,
    variables: [{ name: 'seed', type: 'integer', value: turtleSeed, public: true }],
    outputName: 'entry-script',
  }, workDir).mapPath;
  const uiRes = sceneSave.addClientUi({
    mapPath: cur,
    ...bundle.layout,
    script: { name: turtleScript, values: { seed: turtleSeed } },
    outputName: 'v4-sim-ui',
  }, workDir);
  assert.equal(uiRes.offPhoneCanvas, undefined, `offPhoneCanvas: ${JSON.stringify(uiRes.offPhoneCanvas)}`);
  mapPath = uiRes.mapPath;
  const check = sceneSave.checkClientScripts({ mapPath });
  assert.equal(check.errors, 0, `scene_check_client errors: ${JSON.stringify(check.problems)}`);
}

// 2. Read native GIL into simulator project (entry mounted, libraries controlId=null)
function loadNativeProject(gilPath, uiName) {
  const readback = sceneSave.getClientUi({ mapPath: gilPath, ui: uiName });
  const scripts = sceneSave.listClientScripts({ mapPath: gilPath, includeSource: true }).scripts;
  const kinds = { container: 'container', image: 'image', text: 'textbox', cursorArea: 'cursor', presetButton: 'button' };
  const align = { left: 'Left', centre: 'Middle', right: 'Right', top: 'Top', middle: 'Middle', bottom: 'Bottom' };
  const platforms = ['KEYBOARD', 'TOUCHSCREEN', 'CONTROLLER_CONSOLE', 'CONTROLLER_MOBILE'];
  const devices = ['', 'mobile', 'console', 'mobileGamepad'];
  const vector = (v, d) => ({ x: v?.[0] ?? d[0], y: v?.[1] ?? d[1] });
  const argb = (colour = '#FFFFFF', opacity = 1) => ((Math.round(opacity * 255) << 24) | (parseInt(colour.replace('#', ''), 16) & 0xffffff)) >>> 0;
  const transform = s => ({
    scale: { ...vector(s.scale, [1, 1]), z: 1 },
    rotation: {
      x: Array.isArray(s.rotation) ? s.rotation[0] : 0,
      y: Array.isArray(s.rotation) ? s.rotation[1] : 0,
      z: Array.isArray(s.rotation) ? s.rotation[2] : (s.rotation ?? 0),
    },
    anchorMin: vector(s.anchor?.min, [0.5, 0.5]),
    anchorMax: vector(s.anchor?.max, [0.5, 0.5]),
    offset: vector(s.position, [0, 0]),
    size: vector(s.size, [0, 0]),
    pivot: vector(s.pivot, [0.5, 0.5]),
  });

  const rootMountedNames = new Set(
    (readback.interface.scripts ?? []).map(s => (typeof s === 'string' ? s : s.name)),
  );
  const scriptParameters = Object.fromEntries(
    (readback.interface.scripts ?? []).map(s => (typeof s === 'string' ? [s, {}] : [s.name, s.values ?? {}])),
  );

  let count = 0;
  function convert(s, trail) {
    const guid = readback.ids[trail];
    assert.ok(Number.isSafeInteger(guid), `Missing native ID: ${trail}`);
    count++;
    const n = {
      id: 'n' + guid,
      guid,
      name: s.name,
      kind: kinds[s.kind],
      active: s.active !== false,
      visible: s.visible !== false,
      canControllerFocus: s.focusable === true,
      transformByPlatform: Object.fromEntries(platforms.map((p, i) => [p, transform({ ...s, ...s.devices?.[devices[i]] })])),
      children: (s.children ?? []).map(c => convert(c, trail === '/' ? c.name : `${trail}/${c.name}`)).reverse(),
      scriptMappingIds: [],
    };
    if (n.kind === 'container') {
      Object.assign(n, {
        showCursor: !!s.showCursor,
        disableKeyEventPassthrough: !!s.blockKeys,
        disableCursorEventPassthrough: !!s.blockCursor,
        isolateNavigation: !!s.isolateNavigation,
      });
    }
    if (n.kind === 'image') {
      Object.assign(n, {
        imageSource: 'StaticReference',
        imageType: s.imageType === 'stretch' ? 'Stretch' : 'Basic',
        imageId: s.image,
        imageColor: argb(s.colour, s.opacity),
        enableMask: !!s.mask,
      });
    }
    if (n.kind === 'textbox') {
      const t = s.text ?? {};
      Object.assign(n, {
        text: t.content ?? '',
        fontSize: t.fontSize ?? 20,
        fontColor: argb(t.colour, t.opacity),
        bgColor: argb(t.background ?? '#000000', t.backgroundOpacity ?? 0),
        adaptiveFontSize: !!t.autoSize,
        minimumFontSize: t.minFontSize ?? 20,
        horizontalAlignment: align[t.align] ?? 'Left',
        verticalAlignment: align[t.valign] ?? 'Top',
        enableOutline: t.outline !== false,
        outlineColor: argb(t.outlineColour ?? '#333333', t.outlineOpacity ?? 0.2),
      });
    }
    if (n.kind === 'button' || n.kind === 'cursor') {
      Object.assign(n, { raycastTarget: true, interactable: s.enabled !== false });
    }
    return n;
  }

  const root = convert({
    ...readback.interface,
    kind: 'container',
    name: uiName,
    children: readback.interface.controls,
    size: [0, 0],
    anchor: { min: [0, 0], max: [1, 1] },
  }, '/');

  const scriptEntries = scripts.map((s, i) => {
    const isMounted = rootMountedNames.has(s.name);
    return {
      id: 'script' + i,
      guid: s.scriptId,
      path: s.file ?? `${s.name}.lua`,
      source: s.source,
      controlAsset: isMounted ? 'server' : null,
      controlId: isMounted ? root.id : null,
    };
  });
  root.scriptMappingIds = scriptEntries.filter(s => s.controlId === root.id).map(s => s.guid);

  const project = {
    layoutSchemaVersion: 2,
    canvasId: 'pc-16-9',
    root: {
      ...root,
      id: 'holder' + readback.containerId,
      guid: readback.containerId,
      kind: 'server-container',
      scriptMappingIds: [],
      children: [root],
    },
  };
  return { project, scripts: scriptEntries, controlCount: count, scriptParameters };
}

const { project, scripts, controlCount, scriptParameters } = loadNativeProject(mapPath, turtleInterface);
assert.ok(controlCount <= 850, `Control count ${controlCount} exceeds 850 budget!`);

const origMount = LuaRuntime.prototype.mountScript;
LuaRuntime.prototype.mountScript = function mountWithParams(options) {
  const name = path.basename(options.path, '.lua');
  return origMount.call(this, { ...options, params: scriptParameters[name] ?? {} });
};

const imageAssets = new ImageAssetStore({ cacheDir: path.join(scratchRoot, 'image-cache') });

function makeHelpers(session) {
  const findControl = trail => {
    let node = session.runtime.roots[0];
    for (const part of trail.split('/')) {
      node = node?.children.find(c => c.name === part);
    }
    assert.ok(node, `Missing control: ${trail}`);
    return node;
  };

  const screenRect = node => {
    const boxes = simSession.runtimeLayout(session);
    const transforms = simSession.runtimeTransforms(session, boxes);
    const box = boxes.get(node.Id);
    const m = transforms.get(node.Id);
    assert.ok(box && m, `No layout/transform for ${node.name}`);
    const cx = m.a * box.centerX + m.c * box.centerY + m.tx;
    const cy = m.b * box.centerX + m.d * box.centerY + m.ty;
    const w = Math.abs(m.a) * box.width + Math.abs(m.c) * box.height;
    const h = Math.abs(m.b) * box.width + Math.abs(m.d) * box.height;
    return { cx, cy, w, h, left: cx - w / 2, right: cx + w / 2, bottom: cy - h / 2, top: cy + h / 2, activeInHierarchy: box.activeInHierarchy };
  };

  const click = trail => {
    const c = findControl(trail);
    const r = screenRect(c);
    const hit = simSession.hitPlayControl(session, r.cx, r.cy);
    assert.equal(hit?.Id, c.Id, `Click occluded for ${trail} at (${r.cx.toFixed(1)},${r.cy.toFixed(1)}), hit=${hit?.name}`);
    simSession.injectPlayPointer(session, 'down', r.cx, r.cy);
    simSession.injectPlayPointer(session, 'up', r.cx, r.cy);
    simSession.stepPlay(session, 1 / 60);
  };

  const auditAndCapture = async (filename, label) => {
    const paths = new Map();
    const activeHits = [];
    const boxes = simSession.runtimeLayout(session);
    const transforms = simSession.runtimeTransforms(session, boxes);
    const visit = (node, trail) => {
      paths.set(node.Id, trail);
      const box = boxes.get(node.Id);
      if (node.kind === 'cursor' && box?.activeInHierarchy && node.visible !== false && node.interactable !== false) {
        const m = transforms.get(node.Id);
        const cx = m.a * box.centerX + m.c * box.centerY + m.tx;
        const cy = m.b * box.centerX + m.d * box.centerY + m.ty;
        const w = Math.abs(m.a) * box.width + Math.abs(m.c) * box.height;
        const h = Math.abs(m.b) * box.width + Math.abs(m.d) * box.height;
        activeHits.push({ trail, cx, cy, w, h, left: cx - w / 2, right: cx + w / 2, bottom: cy - h / 2, top: cy + h / 2 });
      }
      for (const ch of node.children || []) visit(ch, trail ? `${trail}/${ch.name}` : ch.name);
    };
    visit(session.runtime.roots[0], '');

    const snap = simSession.playSnapshot(session, { inspect: true, paint: true });
    assert.equal(snap.mountError, null, `${label}: mountError=${snap.mountError}`);
    const errLogs = snap.logs.filter(l => /error/i.test(l.level));
    assert.deepEqual(errLogs, [], `${label}: runtime errors=${JSON.stringify(errLogs)}`);

    // Check every visible non-empty text box fits with visibleLineCount > 0
    const clippedTexts = [];
    let visibleTextCount = 0;
    for (const item of snap.paint) {
      if (item.kind === 'textbox' && item.text && item.text.trim() !== '') {
        visibleTextCount++;
        if (!item.textLayout?.fits || !(item.textLayout.visibleLineCount > 0)) {
          clippedTexts.push({
            path: paths.get(item.id) || item.name,
            text: item.text,
            width: Math.round(item.width),
            height: Math.round(item.height),
            fontSize: item.fontSize,
            fits: item.textLayout?.fits,
            lines: item.textLayout?.visibleLineCount,
          });
        }
      }
    }

    // Check active cursorAreas for overlaps (tolerance 1px)
    const overlaps = [];
    for (let i = 0; i < activeHits.length; i++) {
      for (let j = i + 1; j < activeHits.length; j++) {
        const a = activeHits[i], b = activeHits[j];
        const ox = Math.min(a.right, b.right) - Math.max(a.left, b.left);
        const oy = Math.min(a.top, b.top) - Math.max(a.bottom, b.bottom);
        if (ox > 1.5 && oy > 1.5) {
          overlaps.push({ a: a.trail, b: b.trail, ox: Math.round(ox), oy: Math.round(oy) });
        }
      }
    }

    const prepared = await imageAssets.prepare(snap.paint);
    const png = renderPaintPng(snap.paint, snap.canvasWidth, snap.canvasHeight, prepared).data;
    const outPath = path.join(outDir, filename);
    fs.writeFileSync(outPath, png);

    assert.deepEqual(clippedTexts, [], `${label} clipped/missing texts: ${JSON.stringify(clippedTexts)}`);
    assert.deepEqual(overlaps, [], `${label} overlapping active buttons: ${JSON.stringify(overlaps)}`);

    return {
      label,
      filename,
      outPath,
      canvas: `${snap.canvasWidth}x${snap.canvasHeight}`,
      visibleTextCount,
      activeButtonCount: activeHits.length,
      assetWarnings: prepared.warnings?.length || 0,
      bytes: png.length,
    };
  };

  return { findControl, click, auditAndCapture };
}

const report = [];
const modeReceipts = {};

for (const cfg of [
  { canvasId: 'pc-16-9', tag: '1600x900', runThreeModes: true },
  { canvasId: 'mobile-16-9', tag: '1280x720', runThreeModes: false },
]) {
  const session = simSession.startPlay(project, { scripts, canvasId: cfg.canvasId, language: 'zh-CN' });
  assert.equal(session.mountError, null, `StartPlay mountError on ${cfg.canvasId}: ${session.mountError}`);
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);
  const { findControl, click, auditAndCapture } = makeHelpers(session);
  const readText = trail => findControl(trail).text;

  // 1. Lobby
  report.push(await auditAndCapture(`sim-lobby-${cfg.tag}.png`, `Lobby (${cfg.tag})`));

  // 2. Mode A: 8-Player Room (Lobby -> Shop -> Standings -> Battle -> Settlement -> Petpedia)
  click('Stage/LobbyFront/BtnRoomHit');
  assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/, 'Room should start at Round 1');
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  click('Stage/OfferFront/Offer2/Hit');
  click('Stage/TeamFront/Team2/Hit');
  click('Stage/ShopFront/BtnRerollHit');
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/ShopFront/BtnFreezeHit');
  click('Stage/OfferFront/Offer2/Hit');
  report.push(await auditAndCapture(`sim-shop-${cfg.tag}.png`, `Shop (${cfg.tag})`));

  // Check Standings drawer opens & closes cleanly in Room mode
  click('Stage/TopHud/BtnStandingsHit');
  assert.match(readText('Stage/Overlays/ModalTitle'), /实时榜单/);
  click('Stage/Overlays/BtnCloseHit');

  // 3. Start Battle and capture real clash starburst + floating damage popups
  click('Stage/ShopFront/BtnBattleHit');
  let capturedClash = false;
  let roomBattleFrames = 0;
  for (let f = 0; f < 240; f++) {
    simSession.stepPlay(session, 1 / 60);
    roomBattleFrames++;
    const snap = simSession.playSnapshot(session, { paint: true });
    const hasClash = snap.paint.some(p => p.name === 'ImpactOuter');
    const hasPop = snap.paint.some(p => p.name === 'Pop1' || p.name === 'Pop2');
    if (hasClash || (hasPop && f >= 120)) {
      capturedClash = true;
      break;
    }
  }
  assert.ok(capturedClash, `Battle (${cfg.tag}) did not render impact/popup VFX within 240 frames`);
  report.push(await auditAndCapture(`sim-battle-${cfg.tag}.png`, `Battle (${cfg.tag})`));

  // 4. Skip to Settlement (capture BOTH 1600x900 and 1280x720!)
  click('Stage/BattleFront/BtnSkipHit');
  assert.match(readText('Stage/SettlementFront/ModeBadge'), /八人吃鸡锦标赛/);
  report.push(await auditAndCapture(`sim-settlement-${cfg.tag}.png`, `Settlement (${cfg.tag})`));

  // 5. Return to Lobby -> Open Petpedia -> Select Card 2 (capture BOTH 1600x900 and 1280x720!)
  click('Stage/SettlementFront/BtnToLobbyHit');
  click('Stage/LobbyFront/BtnCodexHit');
  click('Stage/PetpediaFront/CardHit2');
  report.push(await auditAndCapture(`sim-petpedia-${cfg.tag}.png`, `Petpedia (${cfg.tag})`));

  if (cfg.runThreeModes) {
    // Exercise Petpedia Tier filter + category tab + close
    click('Stage/PetpediaFront/BtnTierFilterHit');
    assert.match(readText('Stage/PetpediaFront/BtnTierFilterLabel'), /1阶/);
    click('Stage/PetpediaFront/TabFoodsHit');
    click('Stage/PetpediaFront/BtnCloseHit');

    modeReceipts.room = {
      ok: true,
      canvas: cfg.tag,
      battleFramesToClash: roomBattleFrames,
      standingsDrawerVerified: true,
      petpediaTierFilterVerified: true,
    };

    // Mode B: Single-Player Arena full loop (Lobby -> Shop -> Battle + Playback -> Settlement -> Round 2 -> Lobby -> Continue)
    click('Stage/LobbyFront/BtnArenaHit');
    assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/);
    click('Stage/OfferFront/Offer1/Hit');
    click('Stage/TeamFront/Team1/Hit');
    click('Stage/OfferFront/Offer2/Hit');
    click('Stage/TeamFront/Team2/Hit');
    click('Stage/ShopFront/BtnBattleHit');
    // Test playback controls (Speed 1x->2x, Pause, StepNext, Skip)
    click('Stage/BattleFront/BtnSpeedHit');
    assert.equal(readText('Stage/BattleFront/BtnSpeedLabel'), '2x');
    click('Stage/BattleFront/BtnPauseHit');
    assert.equal(readText('Stage/BattleFront/BtnPauseLabel'), '继续');
    click('Stage/BattleFront/BtnNextHit');
    click('Stage/BattleFront/BtnSkipHit');
    assert.match(readText('Stage/SettlementFront/ModeBadge'), /单人竞技场/);
    click('Stage/SettlementFront/BtnNextRoundHit');
    assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Arena must advance to Round 2');
    // Return to lobby and verify Continue Match resumes Round 2 Shop
    click('Stage/TopHud/BtnLobbyHit');
    assert.equal(readText('Stage/LobbyFront/BtnContinueLabel'), '继续对局');
    click('Stage/LobbyFront/BtnContinueHit');
    assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Continue must resume Arena Round 2');
    click('Stage/TopHud/BtnLobbyHit');
    modeReceipts.arena = {
      ok: true,
      canvas: cfg.tag,
      playbackControlsVerified: ['speed_2x', 'pause', 'step_next', 'skip'],
      advancedToRound: 2,
      continueMatchVerified: true,
    };

    // Mode C: 1v1 Friend Duel full loop (Lobby -> Shop -> Battle -> Settlement -> Round 2 + Settings overlay)
    click('Stage/LobbyFront/BtnDuelHit');
    assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/);
    click('Stage/OfferFront/Offer1/Hit');
    click('Stage/TeamFront/Team1/Hit');
    click('Stage/OfferFront/Offer2/Hit');
    click('Stage/TeamFront/Team2/Hit');
    click('Stage/ShopFront/BtnBattleHit');
    for (let f = 0; f < 40; f++) simSession.stepPlay(session, 1 / 60);
    click('Stage/BattleFront/BtnSkipHit');
    assert.match(readText('Stage/SettlementFront/ModeBadge'), /好友 1v1/);
    click('Stage/SettlementFront/BtnNextRoundHit');
    assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Duel must advance to Round 2');
    // Verify Settings overlay toggles & closes cleanly
    click('Stage/TopHud/BtnSettingsHit');
    click('Stage/Overlays/SettingsBody/ToggleSoundHit');
    assert.match(readText('Stage/Overlays/SettingsBody/ToggleSoundLabel'), /关闭/);
    click('Stage/Overlays/SettingsBody/ToggleSoundHit');
    click('Stage/Overlays/BtnCloseHit');
    const finalSnap = simSession.playSnapshot(session, { inspect: true, paint: false });
    assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), [], 'Zero runtime errors across 3 modes');
    modeReceipts.duel = {
      ok: true,
      canvas: cfg.tag,
      advancedToRound: 2,
      settingsOverlayVerified: true,
    };
  }
}

const receiptPayload = {
  ok: true,
  controlCount,
  gilPath: mapPath,
  modes: modeReceipts,
  captures: report,
};
const receiptPath = path.join(repoRoot, 'docs/evidence/v4-sim-3modes-receipt.json');
fs.writeFileSync(receiptPath, JSON.stringify(receiptPayload, null, 2) + '\n', 'utf8');
console.log(JSON.stringify(receiptPayload, null, 2));
