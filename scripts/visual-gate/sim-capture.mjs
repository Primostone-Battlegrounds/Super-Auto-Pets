#!/usr/bin/env node
/**
 * Deterministic Stage 0 PoC Simulator Capture Harness for BtnBattle (结束回合).
 *
 * Always enforces MILIASTRA_ALLOW_LIVE_WRITE=0 and runs the exact Beyond Simulator
 * engine against a real built GIL.
 *
 * Captures:
 *   - shop_disabled_1600x900.png   (Round 1, #team==0, coach skipped)
 *   - shop_normal_1600x900.png     (Round 1, #team==1, coach skipped, settled, neutral cursor)
 *   - shop_hover_1600x900.png      (real pointer move onto BtnBattleHit)
 *   - shop_pressed_1600x900.png    (real pointer down on BtnBattleHit, captured before up)
 *   - after_click_1600x900.png     (real pointer up -> Team Naming modal transition)
 *   - shop_normal_1280x720.png     (mobile-16-9 identical flow)
 *   - capture_telemetry.json       (exact bounds, colors, hitbox alignment, click proof, hashes)
 */
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

process.env.MILIASTRA_ALLOW_LIVE_WRITE = '0';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const defaultRepoDir = path.resolve(__dirname, '../..');

const args = process.argv.slice(2);
const argVal = (flag, fallback = null) => {
  const i = args.indexOf(flag);
  return i >= 0 && args[i + 1] && !args[i + 1].startsWith('--') ? path.resolve(args[i + 1]) : fallback;
};

const gilPath = argVal('--gil');
const outDir = argVal('--out');
const repoDir = argVal('--repo', defaultRepoDir);
const mcpRoot = argVal('--mcp', process.env.MILIASTRA_MCP_ROOT ? path.resolve(process.env.MILIASTRA_MCP_ROOT) : null);
const simRoot = argVal('--sim', process.env.MILIASTRA_SIM_ROOT ? path.resolve(process.env.MILIASTRA_SIM_ROOT) : null);
const scratchRoot = argVal('--scratch', process.env.MILIASTRA_SIM_SCRATCH ? path.resolve(process.env.MILIASTRA_SIM_SCRATCH) : null);

const usage = 'Usage: node scripts/visual-gate/sim-capture.mjs --gil <path> --out <dir> [--repo <dir>] [--mcp <dir>] [--sim <dir>] [--scratch <dir>] (or set MILIASTRA_MCP_ROOT, MILIASTRA_SIM_ROOT, MILIASTRA_SIM_SCRATCH)';
assert.ok(gilPath && fs.existsSync(gilPath), `Missing or nonexistent --gil path: ${gilPath}\n${usage}`);
assert.ok(outDir, `Missing --out dir.\n${usage}`);
assert.ok(mcpRoot && fs.existsSync(mcpRoot), `Missing MCP root: pass --mcp <dir> or set MILIASTRA_MCP_ROOT.\n${usage}`);
assert.ok(simRoot && fs.existsSync(simRoot), `Missing Beyond Simulator root: pass --sim <dir> or set MILIASTRA_SIM_ROOT.\n${usage}`);
assert.ok(scratchRoot, `Missing simulator scratch dir: pass --scratch <dir> or set MILIASTRA_SIM_SCRATCH.\n${usage}`);
fs.mkdirSync(outDir, { recursive: true });
fs.mkdirSync(scratchRoot, { recursive: true });

const sceneSave = await import(pathToFileURL(path.join(mcpRoot, 'src/scene-save.mjs')));
const simSession = await import(pathToFileURL(path.join(simRoot, 'studio/play/session.js')));
const { renderPaintPng } = await import(pathToFileURL(path.join(simRoot, 'studio/host-png.js')));
const { ImageAssetStore } = await import(pathToFileURL(path.join(simRoot, 'studio/host/image-assets.js')));
const { LuaRuntime } = await import(pathToFileURL(path.join(simRoot, 'client/lua-runtime/src/index.js')));

const { turtleInterface, turtleScript } = await import(pathToFileURL(path.join(repoDir, 'platform/turtle-native.mjs')));
const { buildTurtleSoloLayout, turtleSoloControlPath } = await import(pathToFileURL(path.join(repoDir, 'platform/turtle_layout.mjs')));

const sha256Buf = buf => createHash('sha256').update(buf).digest('hex');
const argbToHex = v => {
  if (typeof v !== 'number') return null;
  const u = v >>> 0;
  return '#' + (u & 0xffffff).toString(16).padStart(6, '0').toUpperCase();
};

function loadNativeProject(mapPath, uiName) {
  const readback = sceneSave.getClientUi({ mapPath, ui: uiName });
  const scripts = sceneSave.listClientScripts({ mapPath, includeSource: true }).scripts;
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
  const scriptParameters = Object.fromEntries((readback.interface.scripts ?? []).map(s => (typeof s === 'string' ? [s, {}] : [s.name, s.values ?? {}])));

  let count = 0;
  let maxChildren = 0;
  function convert(s, trail) {
    const guid = readback.ids[trail];
    assert.ok(Number.isSafeInteger(guid), `Missing native ID: ${trail}`);
    count++;
    maxChildren = Math.max(maxChildren, (s.children ?? []).length);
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

  const luaTotalBytes = scripts.reduce((sum, s) => sum + Buffer.byteLength(s.source || '', 'utf8'), 0);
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
    canvasId: 'pc-16-9',
    root: {
      ...root, id: 'holder' + readback.containerId, guid: readback.containerId,
      kind: 'server-container', scriptMappingIds: [], children: [root],
    },
  };
  return { project, scripts: scriptEntries, controlCount: count, maxChildren, scriptParameters, luaTotalBytes, readback };
}

const gilBuf = fs.readFileSync(gilPath);
const gilSha256 = sha256Buf(gilBuf);
const manifestPath = path.join(path.dirname(gilPath), 'BUILD.json');
const buildManifest = fs.existsSync(manifestPath) ? JSON.parse(fs.readFileSync(manifestPath, 'utf8')) : null;
if (buildManifest && buildManifest.sha256) {
  assert.equal(buildManifest.sha256, gilSha256, 'BUILD.json sha256 mismatch');
}

const { project, scripts, controlCount, maxChildren, scriptParameters, luaTotalBytes, readback } = loadNativeProject(gilPath, turtleInterface);
const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);

const btnBattleRoles = Object.keys(projection.nodes).filter(p => p.startsWith('Stage/ShopFront/BtnBattle')).sort();

const origMount = LuaRuntime.prototype.mountScript;
LuaRuntime.prototype.mountScript = function mountWithParams(options) {
  const name = path.basename(options.path, '.lua');
  return origMount.call(this, { ...options, params: scriptParameters[name] ?? {} });
};

const imageAssets = new ImageAssetStore({
  cacheDir: process.env.QXQY_IMAGE_CACHE_DIR || path.join(scratchRoot, 'image-cache'),
});

const captures = {};
const allTextDefects = [];
const allHitboxOverlaps = [];
let totalAssetWarnings = 0;

function makeSessionHelpers(session, canvasHeight) {
  let currentView = 'lobby';
  const resolveRole = trail => {
    const p = turtleSoloControlPath(projection, currentView, trail);
    if (p) return p;
    for (const v of ['shop', 'lobby', 'battle', 'settlement', 'petpedia']) {
      const alt = turtleSoloControlPath(projection, v, trail);
      if (alt) return alt;
    }
    return trail;
  };
  const findControlOptional = trail => {
    const physical = resolveRole(trail);
    if (!physical) return null;
    const parts = physical.split('/');
    for (const root of session.runtime.roots) {
      let node = root;
      for (const part of parts) node = node?.children?.find(c => c.name === part);
      if (node) return node;
    }
    return null;
  };
  const findControl = trail => {
    const n = findControlOptional(trail);
    assert.ok(n, `Missing control: ${trail}`);
    return n;
  };
  const screenRect = node => {
    const boxes = simSession.runtimeLayout(session);
    const transforms = simSession.runtimeTransforms(session, boxes);
    const box = boxes.get(node.Id);
    const m = transforms.get(node.Id);
    if (!box || !m) return null;
    const cx = m.a * box.centerX + m.c * box.centerY + m.tx;
    const cy = m.b * box.centerX + m.d * box.centerY + m.ty;
    const w = Math.abs(m.a) * box.width + Math.abs(m.c) * box.height;
    const h = Math.abs(m.b) * box.width + Math.abs(m.d) * box.height;
    return {
      cx, cy, w, h,
      left: cx - w / 2, right: cx + w / 2, bottom: cy - h / 2, top: cy + h / 2,
      png_x: cx - w / 2,
      png_y: canvasHeight - (cy + h / 2),
      png_w: w,
      png_h: h,
      scaleX: node.localScale?.x ?? m.a,
      scaleY: node.localScale?.y ?? m.d,
      visible: node.visible,
      active: node.active,
      activeInHierarchy: box.activeInHierarchy,
    };
  };
  const click = trail => {
    const c = findControl(trail);
    const r = screenRect(c);
    const hit = simSession.hitPlayControl(session, r.cx, r.cy);
    assert.equal(hit?.Id, c.Id, `Click occluded for ${trail} at (${r.cx.toFixed(1)}, ${r.cy.toFixed(1)}), hit=${hit?.name}`);
    simSession.injectPlayPointer(session, 'down', r.cx, r.cy);
    simSession.injectPlayPointer(session, 'up', r.cx, r.cy);
    simSession.stepPlay(session, 1 / 60);
    return { trail, controlId: c.Id, hitId: hit.Id, rect: r };
  };
  const snapshotBtnBattle = () => {
    const parts = {};
    for (const suffix of ['Rim', 'Lip', 'Bg', 'Shine', 'Label', 'Icon', 'Hit']) {
      const role = `Stage/ShopFront/BtnBattle${suffix}`;
      const phys = turtleSoloControlPath(projection, 'shop', role);
      if (!phys) continue;
      const node = findControlOptional(role);
      if (!node) continue;
      parts[suffix] = {
        role,
        physical: phys,
        id: node.Id,
        kind: node.kind,
        visible: node.visible,
        active: node.active,
        imageId: node.imageId ?? null,
        imageType: node.imageType ?? null,
        imageColorHex: argbToHex(node.imageColor),
        fontColorHex: argbToHex(node.fontColor),
        fontSize: node.fontSize ?? null,
        text: node.text ?? null,
        rect: screenRect(node),
      };
    }
    return parts;
  };
  const capturePng = async (filename) => {
    const snap = simSession.playSnapshot(session, { inspect: true, paint: true });
    assert.equal(snap.mountError, null, `mountError on ${filename}: ${snap.mountError}`);
    const errLogs = (session.runtime.logs || []).filter(l => l.level === 'error');
    assert.equal(errLogs.length, 0, `runtime error logs on ${filename}: ${JSON.stringify(errLogs)}`);

    for (const item of snap.paint) {
      if (item.kind === 'textbox' && String(item.text || '').trim().length > 0) {
        if (!item.textLayout?.fits || !(item.textLayout.visibleLineCount > 0)) {
          allTextDefects.push({ filename, id: item.id, name: item.name, text: item.text, textLayout: item.textLayout });
        }
      }
    }

    const boxes = simSession.runtimeLayout(session);
    const activeHits = [];
    for (const item of snap.paint) {
      if (item.kind === 'cursor' && item.activeInHierarchy) {
        const b = boxes.get(item.id);
        if (b) activeHits.push({ id: item.id, name: item.name, left: item.left, right: item.left + item.width, bottom: item.bottom, top: item.bottom + item.height });
      }
    }
    for (let i = 0; i < activeHits.length; i++) {
      for (let j = i + 1; j < activeHits.length; j++) {
        const a = activeHits[i], b = activeHits[j];
        const ox = Math.min(a.right, b.right) - Math.max(a.left, b.left);
        const oy = Math.min(a.top, b.top) - Math.max(a.bottom, b.bottom);
        if (ox > 1.5 && oy > 1.5) {
          allHitboxOverlaps.push({ filename, a: a.name, b: b.name, ox, oy });
        }
      }
    }

    const prepared = await imageAssets.prepare(snap.paint);
    totalAssetWarnings += prepared.warnings.length;
    assert.equal(prepared.warnings.length, 0, `Asset warnings on ${filename}: ${JSON.stringify(prepared.warnings)}`);
    const rendered = renderPaintPng(snap.paint, snap.canvasWidth, snap.canvasHeight, prepared);
    const fullPath = path.join(outDir, filename);
    fs.writeFileSync(fullPath, rendered.data);
    captures[filename] = {
      path: fullPath,
      width: snap.canvasWidth,
      height: snap.canvasHeight,
      sha256: sha256Buf(rendered.data),
      bytes: rendered.data.length,
    };
    return captures[filename];
  };

  return {
    setView: v => { currentView = v; },
    findControl, findControlOptional, screenRect, click, snapshotBtnBattle, capturePng,
  };
}

async function runCanvasFlow(canvasId, width, height, fullStates) {
  const session = simSession.startPlay(project, { scripts, canvasId, language: 'zh-CN' });
  for (let i = 0; i < 24; i++) simSession.stepPlay(session, 1 / 60);

  const h = makeSessionHelpers(session, height);
  // 1. Lobby -> solo_room Shop
  h.setView('lobby');
  h.click('Stage/LobbyFront/BtnRoomHit');
  h.setView('shop');
  for (let i = 0; i < 12; i++) simSession.stepPlay(session, 1 / 60);

  // 2. Skip Round-1 coach cleanly so BtnBattle is tested in true Normal / Disabled states without coach pulse
  const skipBtn = h.findControlOptional('Stage/ShopFront/BtnCoachSkipHit');
  if (skipBtn && skipBtn.active && skipBtn.visible) {
    h.click('Stage/ShopFront/BtnCoachSkipHit');
    for (let i = 0; i < 12; i++) simSession.stepPlay(session, 1 / 60);
  }

  // Move cursor to neutral top-left corner away from all buttons
  simSession.injectPlayPointer(session, 'move', 8, height - 8);
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);

  const stateData = {};

  if (fullStates) {
    // Capture Disabled state (#team == 0)
    stateData.disabled = h.snapshotBtnBattle();
    await h.capturePng(`shop_disabled_${width}x${height}.png`);
  }

  // 3. Buy Offer1 into Team1 so #team == 1 and BtnBattle enters pure Normal ready state
  h.click('Stage/OfferFront/Offer1/Hit');
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);
  h.click('Stage/TeamFront/Team1/Hit');
  // Settle all purchase juice animations and feedback toast completely (120 frames = 2.0s)
  for (let i = 0; i < 120; i++) simSession.stepPlay(session, 1 / 60);
  simSession.injectPlayPointer(session, 'move', 8, height - 8);
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);

  // 4. Capture Normal state
  stateData.normal = h.snapshotBtnBattle();
  await h.capturePng(`shop_normal_${width}x${height}.png`);

  if (fullStates) {
    const hitNode = h.findControl('Stage/ShopFront/BtnBattleHit');
    const hr = h.screenRect(hitNode);
    // Probe center + 4 inset corners of BtnBattleHit via hitPlayControl
    const probePoints = [
      { label: 'center', x: hr.cx, y: hr.cy },
      { label: 'top_left_inset', x: hr.left + 8, y: hr.top - 8 },
      { label: 'top_right_inset', x: hr.right - 8, y: hr.top - 8 },
      { label: 'bottom_left_inset', x: hr.left + 8, y: hr.bottom + 8 },
      { label: 'bottom_right_inset', x: hr.right - 8, y: hr.bottom + 8 },
    ];
    const hitProbes = probePoints.map(pt => {
      const got = simSession.hitPlayControl(session, pt.x, pt.y);
      return { ...pt, expectedId: hitNode.Id, actualId: got?.Id ?? null, actualName: got?.name ?? null, match: got?.Id === hitNode.Id };
    });

    // 5. Hover state (real pointer move onto BtnBattleHit)
    simSession.injectPlayPointer(session, 'move', hr.cx, hr.cy);
    for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);
    stateData.hover = h.snapshotBtnBattle();
    await h.capturePng(`shop_hover_${width}x${height}.png`);

    // 6. Pressed state (real pointer down, capture 1 frame later BEFORE pointer up!)
    const logCountBeforeClick = (session.runtime.logs || []).length;
    simSession.injectPlayPointer(session, 'down', hr.cx, hr.cy);
    simSession.stepPlay(session, 1 / 60);
    stateData.pressed = h.snapshotBtnBattle();
    await h.capturePng(`shop_pressed_${width}x${height}.png`);

    // 7. Release pointer up -> trigger real battle/naming transition!
    simSession.injectPlayPointer(session, 'up', hr.cx, hr.cy);
    for (let i = 0; i < 18; i++) simSession.stepPlay(session, 1 / 60);
    const overlaysNode = h.findControlOptional('Stage2/Overlays');
    const modalTitleNode = h.findControlOptional('Stage2/Overlays/ModalTitle');
    const postHit = simSession.hitPlayControl(session, hr.cx, hr.cy);
    const newLogs = (session.runtime.logs || []).slice(logCountBeforeClick).map(l => l.text);

    await h.capturePng(`after_click_${width}x${height}.png`);

    const clickLogMatched = newLogs.some(t => t.includes('AUTO_PETS_UI click=ShopFront/BtnBattleHit screen=shop'));
    const resultLogMatched = newLogs.some(t => t.includes('AUTO_PETS_UI result=ShopFront/BtnBattleHit') && t.includes('picker=true'));
    const modalTitleText = String(modalTitleNode?.text ?? '');
    const namingModalOpened = modalTitleText.includes('为你的战队命名');
    stateData.click_proof = {
      hitProbes,
      allHitProbesMatched: hitProbes.every(p => p.match),
      postClickOverlaysVisible: overlaysNode?.visible ?? false,
      postClickModalTitle: modalTitleText,
      postClickNamingModalOpened: namingModalOpened,
      postClickBattleHitOccludedByOverlay: postHit?.Id !== hitNode.Id,
      postClickHitAtBattleCenter: postHit?.name ?? null,
      clickLogMatched,
      resultLogMatched,
      logs: newLogs,
      transitionOk:
        hitProbes.every(p => p.match) &&
        (overlaysNode?.visible === true) &&
        namingModalOpened &&
        (postHit?.Id !== hitNode.Id) &&
        clickLogMatched &&
        resultLogMatched,
    };
  }

  return stateData;
}

const pcData = await runCanvasFlow('pc-16-9', 1600, 900, true);
const mobileData = await runCanvasFlow('mobile-16-9', 1280, 720, false);

const telemetry = {
  schema: 1,
  gateScope: 'STAGE0_POC_CAPTURE',
  capturedAtUtc: new Date().toISOString(),
  sourceRevision: buildManifest?.sourceRevision ?? 'unknown',
  buildId: buildManifest?.buildId ?? buildManifest?.candidateId ?? 'unknown',
  gilPath,
  gilSha256,
  gilBytes: gilBuf.length,
  luaTotalBytes,
  controlCount,
  maxChildren,
  btnBattleControlCount: btnBattleRoles.length,
  btnBattleRoles,
  seed: scriptParameters[turtleScript]?.seed ?? 7,
  mode: 'solo_room',
  round: 1,
  coachSkipped: true,
  captures,
  pc_1600x900: pcData,
  mobile_1280x720: mobileData,
  audits: {
    textDefects: allTextDefects,
    hitboxOverlaps: allHitboxOverlaps,
    totalAssetWarnings,
    ok: allTextDefects.length === 0 && allHitboxOverlaps.length === 0 && totalAssetWarnings === 0,
  },
};

const telPath = path.join(outDir, 'capture_telemetry.json');
fs.writeFileSync(telPath, JSON.stringify(telemetry, null, 2) + '\n');
console.log(JSON.stringify({
  ok: telemetry.audits.ok && pcData.click_proof.transitionOk,
  gilSha256,
  controlCount,
  maxChildren,
  btnBattleControlCount: btnBattleRoles.length,
  luaTotalBytes,
  gilBytes: gilBuf.length,
  clickTransitionOk: pcData.click_proof.transitionOk,
  textDefects: allTextDefects.length,
  hitboxOverlaps: allHitboxOverlaps.length,
  totalAssetWarnings,
  telemetryPath: telPath,
}, null, 2));
