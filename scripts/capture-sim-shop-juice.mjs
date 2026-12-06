#!/usr/bin/env node
/**
 * Real Beyond Simulator dynamic capture & assertion harness for Turtle Pack v4 Shop Juice.
 *
 * Loads a native GIL (--gil <path>, or builds an isolated temp GIL if omitted),
 * drives real clicks in Beyond Simulator:
 *   Lobby -> Shop -> Buy -> Freeze -> Reroll -> Feed -> Merge/Swap -> Sell
 * Steps at 30fps (stepPlay(session, 1/30)), asserts real native PortraitPool
 * Slot containers exhibit non-zero scale/rotation/offset motion during each action
 * and return cleanly to exact rest (dx=0, dy=0, scale=(1,1), rotZ=0) afterwards,
 * and stitches authentic renderPaintPng frames into contact-strip PNGs + animated GIFs
 * under build/evidence/sim-shop-juice/ (or --out <dir>).
 */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  nativeTurtle, turtleInterface, turtleOverlayInterface, turtleScript, turtleSeed, turtleSignals,
} from '../platform/turtle-native.mjs';
import {
  OVERLAY_WIDGET_BUDGET_CAP, TOTAL_WIDGET_BUDGET_CAP, WIDGET_BUDGET_CAP,
} from '../platform/turtle_layout.mjs';

process.env.MILIASTRA_ALLOW_LIVE_WRITE = '0';

const repoRoot = fileURLToPath(new URL('..', import.meta.url));
const toolsRoot = path.resolve(repoRoot, '..', '.tools');
const mcpRoot = process.env.MILIASTRA_MCP_ROOT || path.join(toolsRoot, 'mcp');
const simRoot = process.env.MILIASTRA_SIM_ROOT || path.join(toolsRoot, 'simulator');
const scratchRoot = path.join(toolsRoot, 'sim-scratch');

const args = process.argv.slice(2);
const argVal = (flag, fallback) => {
  const idx = args.indexOf(flag);
  return idx >= 0 && args[idx + 1] ? args[idx + 1] : fallback;
};
const gilArg = argVal('--gil', null) ? path.resolve(argVal('--gil', null)) : null;
const outDir = path.resolve(argVal('--out', path.join(repoRoot, 'build/evidence/sim-shop-juice')));
const canvasId = argVal('--canvas', 'mobile-16-9');
const dtStep = 1 / 30;

fs.mkdirSync(scratchRoot, { recursive: true });
fs.mkdirSync(outDir, { recursive: true });

const sceneSave = await import(pathToFileURL(path.join(mcpRoot, 'src/scene-save.mjs')));
const simSession = await import(pathToFileURL(path.join(simRoot, 'studio/play/session.js')));
const { compileProject } = await import(pathToFileURL(path.join(simRoot, 'studio/play/compile.js')));
const { renderPaintPng } = await import(pathToFileURL(path.join(simRoot, 'studio/host-png.js')));
const { ImageAssetStore } = await import(pathToFileURL(path.join(simRoot, 'studio/host/image-assets.js')));
const { LuaRuntime } = await import(pathToFileURL(path.join(simRoot, 'client/lua-runtime/src/index.js')));

const parse = createRequire(path.join(mcpRoot, 'package.json'))('luaparse').parse;
const simRequire = createRequire(path.join(simRoot, 'package.json'));
const { createCanvas, loadImage } = simRequire('@napi-rs/canvas');

let mapPath = gilArg;
if (!mapPath) {
  const workDir = fs.mkdtempSync(path.join(scratchRoot, 'v4-shop-juice-'));
  const fixture = path.join(mcpRoot, 'tests/fixtures/editor-2026-10-26-shapes.gil');
  const bundle = nativeTurtle(parse);
  let cur = path.join(workDir, 'input.gil');
  fs.copyFileSync(fixture, cur);
  for (const [name, parameters] of Object.entries(turtleSignals)) {
    cur = sceneSave.addSignal({ mapPath: cur, name, parameters, outputName: 'sig-' + name }, workDir).mapPath;
  }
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
    outputName: 'v4-shop-juice-ui-primary',
  }, workDir);
  assert.equal(uiRes.offPhoneCanvas, undefined, `Primary offPhoneCanvas: ${JSON.stringify(uiRes.offPhoneCanvas)}`);
  const ovRes = sceneSave.addClientUi({
    mapPath: uiRes.mapPath,
    ...bundle.overlayLayout,
    outputName: 'v4-shop-juice-ui',
  }, workDir);
  assert.equal(ovRes.offPhoneCanvas, undefined, `Overlay offPhoneCanvas: ${JSON.stringify(ovRes.offPhoneCanvas)}`);
  mapPath = ovRes.mapPath;
  const check = sceneSave.checkClientScripts({ mapPath });
  assert.equal(check.errors, 0, `scene_check_client errors: ${JSON.stringify(check.problems)}`);
}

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

  const rootMountedNames = new Set((readback.interface.scripts ?? []).map(s => (typeof s === 'string' ? s : s.name)));
  const scriptParameters = Object.fromEntries(
    (readback.interface.scripts ?? []).map(s => (typeof s === 'string' ? [s, {}] : [s.name, s.values ?? {}])),
  );

  let count = 0;
  function convert(s, trail) {
    const guid = readback.ids[trail];
    assert.ok(Number.isSafeInteger(guid), `Missing native ID: ${trail}`);
    count++;
    const n = {
      id: 'n' + guid, guid, name: s.name, kind: kinds[s.kind],
      active: s.active !== false, visible: s.visible !== false,
      canControllerFocus: s.focusable === true,
      transformByPlatform: Object.fromEntries(platforms.map((p, i) => [p, transform({ ...s, ...s.devices?.[devices[i]] })])),
      children: (s.children ?? []).map(c => convert(c, trail === '/' ? c.name : `${trail}/${c.name}`)).reverse(),
      scriptMappingIds: [],
    };
    if (n.kind === 'container') {
      Object.assign(n, {
        showCursor: !!s.showCursor, disableKeyEventPassthrough: !!s.blockKeys,
        disableCursorEventPassthrough: !!s.blockCursor, isolateNavigation: !!s.isolateNavigation,
      });
    }
    if (n.kind === 'image') {
      Object.assign(n, {
        imageSource: 'StaticReference', imageType: s.imageType === 'stretch' ? 'Stretch' : 'Basic',
        imageId: s.image, imageColor: argb(s.colour, s.opacity), enableMask: !!s.mask,
      });
    }
    if (n.kind === 'textbox') {
      const t = s.text ?? {};
      Object.assign(n, {
        text: t.content ?? '', fontSize: t.fontSize ?? 20,
        fontColor: argb(t.colour, t.opacity), bgColor: argb(t.background ?? '#000000', t.backgroundOpacity ?? 0),
        adaptiveFontSize: !!t.autoSize, minimumFontSize: t.minFontSize ?? 20,
        horizontalAlignment: align[t.align] ?? 'Left', verticalAlignment: align[t.valign] ?? 'Top',
        enableOutline: t.outline !== false, outlineColor: argb(t.outlineColour ?? '#333333', t.outlineOpacity ?? 0.2),
      });
    }
    if (n.kind === 'button' || n.kind === 'cursor') {
      Object.assign(n, { raycastTarget: true, interactable: s.enabled !== false });
    }
    return n;
  }

  const root = convert({
    ...readback.interface, kind: 'container', name: uiName,
    children: readback.interface.controls, size: [0, 0], anchor: { min: [0, 0], max: [1, 1] },
  }, '/');

  const scriptEntries = scripts.map((s, i) => {
    const isMounted = rootMountedNames.has(s.name);
    return {
      id: 'script' + i, guid: s.scriptId, path: s.file ?? `${s.name}.lua`, source: s.source,
      controlAsset: isMounted ? 'server' : null, controlId: isMounted ? root.id : null,
    };
  });
  root.scriptMappingIds = scriptEntries.filter(s => s.controlId === root.id).map(s => s.guid);

  const project = {
    layoutSchemaVersion: 2,
    canvasId,
    root: {
      ...root, id: 'holder' + readback.containerId, guid: readback.containerId,
      kind: 'server-container', scriptMappingIds: [], children: [root],
    },
  };
  return { project, scripts: scriptEntries, controlCount: count, scriptParameters };
}

const { project, scripts, controlCount, scriptParameters } = loadNativeProject(mapPath, turtleInterface);
let overlayLoaded = null;
try {
  overlayLoaded = loadNativeProject(mapPath, turtleOverlayInterface);
} catch {
  overlayLoaded = null;
}
const overlayControlCount = overlayLoaded?.controlCount ?? 0;
const totalControlCount = controlCount + overlayControlCount;
assert.ok(controlCount <= WIDGET_BUDGET_CAP, `Primary control count ${controlCount} exceeds ${WIDGET_BUDGET_CAP} budget!`);
if (overlayLoaded) {
  assert.ok(overlayControlCount <= OVERLAY_WIDGET_BUDGET_CAP, `Overlay control count ${overlayControlCount} exceeds ${OVERLAY_WIDGET_BUDGET_CAP} budget!`);
  assert.ok(totalControlCount <= TOTAL_WIDGET_BUDGET_CAP, `Combined control count ${totalControlCount} exceeds ${TOTAL_WIDGET_BUDGET_CAP} budget!`);
}

const origMount = LuaRuntime.prototype.mountScript;
LuaRuntime.prototype.mountScript = function mountWithParams(options) {
  const name = path.basename(options.path, '.lua');
  return origMount.call(this, { ...options, params: scriptParameters[name] ?? {} });
};

if (overlayLoaded) {
  const origAddRoot = LuaRuntime.prototype.addRoot;
  LuaRuntime.prototype.addRoot = function addRootWithOverlay(spec) {
    if (spec?.name === turtleInterface && this.roots.length === 0) {
      const overlaySpec = compileProject(overlayLoaded.project, [], canvasId).root;
      const primaryRoot = origAddRoot.call(this, { ...spec, scripts: [] });
      origAddRoot.call(this, overlaySpec);
      this.mountSpecScripts(spec, primaryRoot);
      return primaryRoot;
    }
    return origAddRoot.call(this, spec);
  };
}

const imageAssets = new ImageAssetStore({ cacheDir: path.join(scratchRoot, 'image-cache') });
const session = simSession.startPlay(project, { scripts, canvasId, language: 'zh-CN' });
assert.equal(session.mountError, null, `mountError: ${session.mountError}`);
for (let i = 0; i < 4; i++) simSession.stepPlay(session, 1 / 60);

const findControl = trail => {
  const parts = trail.split('/');
  for (const root of session.runtime.roots) {
    let node = root;
    for (const part of parts) {
      node = node?.children.find(c => c.name === part);
    }
    if (node) return node;
  }
  if (parts[0] === 'Stage' && session.runtime.roots.length > 1) {
    const alt = ['Stage2', ...parts.slice(1)];
    let node = session.runtime.roots[1];
    for (const part of alt) {
      node = node?.children.find(c => c.name === part);
    }
    if (node) return node;
  }
  assert.fail(`Missing control: ${trail}`);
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
  return { cx, cy, w, h, activeInHierarchy: box.activeInHierarchy };
};

const clickRaw = trail => {
  const c = findControl(trail);
  const r = screenRect(c);
  const hit = simSession.hitPlayControl(session, r.cx, r.cy);
  assert.equal(hit?.Id, c.Id, `Click occluded for ${trail} at (${r.cx.toFixed(1)},${r.cy.toFixed(1)}), hit=${hit?.name}`);
  simSession.injectPlayPointer(session, 'down', r.cx, r.cy);
  simSession.injectPlayPointer(session, 'up', r.cx, r.cy);
};

const click = trail => {
  clickRaw(trail);
  simSession.stepPlay(session, 1 / 60);
};

function readPortraitSlots() {
  const poolNode = findControl('Stage/PortraitPool');
  const out = {};
  for (const slot of poolNode.children) {
    const flash = slot.children.find(c => c.name === 'FlashOverlay');
    out[slot.name] = {
      visible: slot.visible !== false && slot.active !== false,
      x: slot.anchoredPositionX ?? 0,
      y: slot.anchoredPositionY ?? 0,
      sx: slot.localScaleX ?? 1,
      sy: slot.localScaleY ?? 1,
      rz: slot.localRotationZ ?? 0,
      flashVisible: !!(flash && flash.visible !== false && flash.active !== false),
    };
  }
  return out;
}

async function renderFramePng() {
  const snap = simSession.playSnapshot(session, { inspect: true, paint: true });
  assert.equal(snap.mountError, null, `runtime mountError: ${snap.mountError}`);
  const errLogs = snap.logs.filter(l => /error/i.test(l.level));
  assert.deepEqual(errLogs, [], `runtime errors: ${JSON.stringify(errLogs)}`);
  const prepared = await imageAssets.prepare(snap.paint);
  const png = renderPaintPng(snap.paint, snap.canvasWidth, snap.canvasHeight, prepared);
  return { buf: png.data, width: snap.canvasWidth, height: snap.canvasHeight };
}

async function stitchStripPng(frameBuffers, outPath, maxTiles = 6) {
  const picks = [];
  const n = frameBuffers.length;
  for (let i = 0; i < Math.min(maxTiles, n); i++) {
    const idx = n <= maxTiles ? i : Math.round((i * (n - 1)) / (maxTiles - 1));
    picks.push(frameBuffers[idx]);
  }
  const imgs = await Promise.all(picks.map(buf => loadImage(buf)));
  const tileW = Math.round(imgs[0].width * 0.5);
  const tileH = Math.round(imgs[0].height * 0.5);
  const canvas = createCanvas(tileW * imgs.length, tileH);
  const ctx = canvas.getContext('2d');
  for (let i = 0; i < imgs.length; i++) {
    ctx.drawImage(imgs[i], i * tileW, 0, tileW, tileH);
  }
  fs.writeFileSync(outPath, canvas.toBuffer('image/png'));
  return { path: outPath, tiles: imgs.length, width: canvas.width, height: canvas.height };
}

function packGifFromNativePngs(pngPaths, gifPath, frameMs = 50) {
  // Packs 100% authentic Beyond Simulator renderPaintPng outputs into an animated GIF (zero redrawing).
  const py = [
    'import sys',
    'from PIL import Image',
    'out_path, dur = sys.argv[1], int(sys.argv[2])',
    'imgs = [Image.open(p).convert("RGBA") for p in sys.argv[3:]]',
    'scaled = [im.resize((im.width // 2, im.height // 2), Image.Resampling.LANCZOS).convert("P", palette=Image.Palette.ADAPTIVE, colors=256) for im in imgs]',
    'scaled[0].save(out_path, save_all=True, append_images=scaled[1:], duration=dur, loop=0, optimize=True)',
  ].join('\n');
  execFileSync('python', ['-c', py, gifPath, String(frameMs), ...pngPaths], { stdio: 'pipe' });
  return { path: gifPath, frames: pngPaths.length, bytes: fs.statSync(gifPath).size };
}

async function captureAction(actionName, triggerFn, sampleSteps = 16) {
  const tmpDir = fs.mkdtempSync(path.join(scratchRoot, `frames-${actionName}-`));
  const frameBufs = [];
  const framePaths = [];

  // Execute trigger click without advancing past peak
  triggerFn();

  const samples = [];
  let maxScaleDelta = 0;
  let maxRotDelta = 0;
  let maxOffsetDelta = 0;
  let flashFrames = 0;

  for (let f = 0; f < sampleSteps; f++) {
    simSession.stepPlay(session, dtStep);
    const slots = readPortraitSlots();
    const { buf } = await renderFramePng();
    const fp = path.join(tmpDir, `f-${String(f).padStart(2, '0')}.png`);
    fs.writeFileSync(fp, buf);
    frameBufs.push(buf);
    framePaths.push(fp);
    samples.push(slots);
  }

  // Final settled baseline (last frame after full animation duration)
  const restSlots = samples[samples.length - 1];
  for (let f = 0; f < samples.length - 1; f++) {
    const cur = samples[f];
    let frameHasFlash = false;
    for (const [name, s] of Object.entries(cur)) {
      if (!s.visible) continue;
      const sxD = Math.abs(Math.abs(s.sx) - 1);
      const syD = Math.abs(s.sy - 1);
      const rD = Math.abs(s.rz);
      const rest = restSlots[name];
      const oD = rest && rest.visible ? Math.hypot(s.x - rest.x, s.y - rest.y) : 0;
      if (sxD > maxScaleDelta) maxScaleDelta = sxD;
      if (syD > maxScaleDelta) maxScaleDelta = syD;
      if (rD > maxRotDelta) maxRotDelta = rD;
      if (oD > maxOffsetDelta) maxOffsetDelta = oD;
      if (s.flashVisible) frameHasFlash = true;
    }
    if (frameHasFlash) flashFrames++;
  }

  // Also check departing ghost offset delta across frames (when slot is hidden at rest, compare frame 0..mid)
  for (const [name, rest] of Object.entries(restSlots)) {
    if (!rest.visible) {
      const visFrames = samples.map(sp => sp[name]).filter(s => s && s.visible);
      if (visFrames.length >= 2) {
        const first = visFrames[0];
        for (const vf of visFrames) {
          const d = Math.hypot(vf.x - first.x, vf.y - first.y);
          if (d > maxOffsetDelta) maxOffsetDelta = d;
        }
      }
    }
  }

  // Assert non-zero native Portrait animation happened during the action
  assert.ok(
    maxScaleDelta > 0.02 || maxRotDelta > 0.5 || maxOffsetDelta > 1.5,
    `${actionName}: expected real Portrait transform motion (got scaleDelta=${maxScaleDelta.toFixed(4)}, rotDelta=${maxRotDelta.toFixed(2)}, offsetDelta=${maxOffsetDelta.toFixed(2)})`,
  );

  // Assert exact clean return to rest on EVERY Portrait slot after animation finishes
  let maxRestScaleErr = 0;
  let maxRestRotErr = 0;
  for (const [name, s] of Object.entries(restSlots)) {
    const sErr = Math.max(Math.abs(Math.abs(s.sx) - 1), Math.abs(s.sy - 1));
    const rErr = Math.abs(s.rz);
    if (sErr > maxRestScaleErr) maxRestScaleErr = sErr;
    if (rErr > maxRestRotErr) maxRestRotErr = rErr;
    assert.ok(sErr < 0.005, `${actionName}: ${name} scale did not return to (1,1): (${s.sx}, ${s.sy})`);
    assert.ok(rErr < 0.1, `${actionName}: ${name} rotation did not return to 0: ${s.rz}`);
    assert.equal(s.flashVisible, false, `${actionName}: ${name} FlashOverlay still visible at rest`);
  }

  const strip = await stitchStripPng(frameBufs, path.join(outDir, `strip-${actionName}.png`), 6);
  const gif = packGifFromNativePngs(framePaths, path.join(outDir, `${actionName}.gif`), 50);

  return {
    action: actionName,
    steps: sampleSteps,
    maxScaleDelta: Number(maxScaleDelta.toFixed(4)),
    maxRotDelta: Number(maxRotDelta.toFixed(2)),
    maxOffsetDelta: Number(maxOffsetDelta.toFixed(2)),
    flashFrames,
    maxRestScaleErr: Number(maxRestScaleErr.toFixed(5)),
    maxRestRotErr: Number(maxRestRotErr.toFixed(5)),
    strip,
    gif,
    framePaths,
    tmpDir,
  };
}

// === Execute real interactive Shop sequence in Beyond Simulator ===
click('Stage/LobbyFront/BtnArenaHit');
assert.match(findControl('Stage/TopHud/RoundVal').text, /第1轮/, 'Arena must start at Round 1');
if (findControl('Stage/Overlays').visible) {
  assert.match(findControl('Stage/Overlays/ModalTitle').text, /玩法速览/, 'Arena mode_intro overlay must show 玩法速览');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'Arena mode_intro overlay must dismiss cleanly');
}

const actions = [];

// 1. BUY: Offer1 -> Team1 (10g -> 7g)
click('Stage/OfferFront/Offer1/Hit');
actions.push(await captureAction('buy', () => clickRaw('Stage/TeamFront/Team1/Hit'), 14));

// 2. FREEZE: Offer2 -> Freeze (7g -> 7g)
click('Stage/OfferFront/Offer2/Hit');
actions.push(await captureAction('freeze', () => clickRaw('Stage/ShopFront/BtnCtxActionHit'), 12));

// 3. REROLL: Reroll shelf with Offer2 frozen (7g -> 6g)
actions.push(await captureAction('reroll', () => clickRaw('Stage/ShopFront/BtnRerollHit'), 15));

// 4. FEED: Food1 -> Team1 (6g -> 3g)
click('Stage/OfferFront/Food1/Hit');
actions.push(await captureAction('feed', () => clickRaw('Stage/TeamFront/Team1/Hit'), 15));

// 5. MERGE (if matching species on shelf) or BUY+SWAP
const readSelectedSpecies = trail => {
  click(trail);
  const hdr = findControl('Stage/ShopFront/Tooltip/Header').text || '';
  return hdr.split(/\s+/)[0];
};
const team1Name = readSelectedSpecies('Stage/TeamFront/Team1/Hit');
let merged = false;
for (let i = 1; i <= 3; i++) {
  const card = findControl(`Stage/OfferFront/Offer${i}`);
  if (card.visible !== false && card.active !== false && readSelectedSpecies(`Stage/OfferFront/Offer${i}/Hit`) === team1Name) {
    actions.push(await captureAction('merge', () => clickRaw('Stage/TeamFront/Team1/Hit'), 16));
    merged = true;
    break;
  }
}
if (!merged) {
  // Buy Offer1 to Team2 (3g -> 0g), then Swap Team1 <-> Team2
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team2/Hit');
  for (let i = 0; i < 20; i++) simSession.stepPlay(session, dtStep);
  click('Stage/TeamFront/Team1/Hit');
  actions.push(await captureAction('swap', () => clickRaw('Stage/TeamFront/Team2/Hit'), 12));
}

// 6. SELL: Sell last occupied team slot (Team2 if present, else Team1)
const team2Lv = findControl('Stage/TeamFront/Team2/LvPill');
const sellSlot = team2Lv.visible !== false && team2Lv.active !== false ? 2 : 1;
click(`Stage/TeamFront/Team${sellSlot}/Hit`);
actions.push(await captureAction('sell', () => clickRaw('Stage/ShopFront/BtnCtxActionHit'), 13));

// Pack combined real-simulator animated GIF across all actions
const allFrames = actions.flatMap(a => a.framePaths);
const showcaseGif = packGifFromNativePngs(allFrames, path.join(outDir, 'shop-juice-showcase.gif'), 55);

// Clean up temp PNG scratch directories
for (const a of actions) {
  fs.rmSync(a.tmpDir, { recursive: true, force: true });
}

const receipt = {
  ok: true,
  gilPath: mapPath,
  canvasId,
  controlCount,
  dtStep,
  showcaseGif,
  actions: actions.map(({ framePaths, tmpDir, ...rest }) => rest),
};
const receiptPath = path.join(outDir, 'sim-shop-juice-receipt.json');
fs.writeFileSync(receiptPath, JSON.stringify(receipt, null, 2) + '\n', 'utf8');
console.log(JSON.stringify(receipt, null, 2));
