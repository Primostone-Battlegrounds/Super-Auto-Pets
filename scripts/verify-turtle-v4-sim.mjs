#!/usr/bin/env node
/**
 * Exercise the delivered Turtle GIL through native input on the pinned Beyond Simulator.
 * The solo profile verifies both matches through their endings, rankings, controls, catalog and tooltips.
 * The friend profile also verifies two clients, ready/replay signals, private shops and settlement.
 * MILIASTRA_ALLOW_LIVE_WRITE must be 0. Captures and receipt.json are written under --out.
 */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  nativeTurtle, turtleFriendGraphNames, turtleInterface, turtleOnlineGraphs,
  turtleOverlayInterface, turtleScript, turtleSeed, turtleSignals, turtleSoloSignals,
} from '../platform/turtle-native.mjs';
import {
  buildTurtleSoloLayout, countLayoutMetrics, MAX_DIRECT_CHILDREN, OVERLAY_WIDGET_BUDGET_CAP, SOLO_WIDGET_BUDGET_CAP, TOTAL_WIDGET_BUDGET_CAP,
  turtleSoloControlPath, WIDGET_BUDGET_CAP,
} from '../platform/turtle_layout.mjs';
import { waitPlayback, checkOpeningKeys, checkReplayOpening, checkInfinityPixels, checkTransportLayout, cycleSpeedWhilePaused, finishOpeningCurtain } from './simulator/battle-controls.mjs';
import { soloInputCoverage } from './simulator/solo-input-coverage.mjs';
import { verifySecondaryNavigation } from './simulator/secondary-navigation.mjs';
import { verifyPetpediaRoutes } from './simulator/petpedia-routes.mjs';
import { captureHeldFood, captureMasterPhase, captureShopActionStates } from './simulator/shop-action-states.mjs';
import { captureMatchScenes, playMatchToTerminal } from './simulator/match-results.mjs';
import { captureRoundThreeTeamTooltips } from './simulator/round-three-team-tooltips.mjs';
import { seedCoachFoodPager } from './simulator/shop-coach-pager.mjs';
import { verifyTooltipCorpus } from './simulator/tooltip-corpus.mjs';
import { createLobbyGraph, GameplayMode } from '../tests/native/lobby-graph.mjs';
import { readProductRelease, turtleBuildStartupLog } from './product-release.mjs';

process.env.MILIASTRA_ALLOW_LIVE_WRITE = '0';

const repoRoot = fileURLToPath(new URL('..', import.meta.url));
const toolsRoot = path.resolve(repoRoot, '..', '.tools');
const mcpRoot = process.env.MILIASTRA_MCP_ROOT || path.join(toolsRoot, 'mcp');
const simRoot = process.env.MILIASTRA_SIM_ROOT || path.join(toolsRoot, 'simulator');
const scratchRoot = process.env.MILIASTRA_SIM_SCRATCH || path.join(toolsRoot, 'sim-scratch');
const localLua = path.join(toolsRoot, 'bin', process.platform === 'win32' ? 'lua5.3.exe' : 'lua5.3');
const luaBin = process.env.LUA53 || (fs.existsSync(localLua) ? localLua : 'lua5.3');

const args = process.argv.slice(2);
const argVal = (flag, fallback) => {
  const idx = args.indexOf(flag);
  return idx >= 0 && args[idx + 1] ? path.resolve(args[idx + 1]) : fallback;
};
const gilArg = argVal('--gil', null);
const compareUiGil = argVal('--compare-ui-gil', null);
assert.ok(!args.includes('--compare-ui-gil') || (gilArg && compareUiGil), '--compare-ui-gil requires a baseline path and --gil');
const soloFlag = args.includes('--solo') || args.includes('--formal');
const friendFlag = args.includes('--with-friend') || args.includes('--delivery');
assert.ok(!(soloFlag && friendFlag), 'Cannot pass both --solo and --with-friend');
const explicitFriendDuel = friendFlag ? true : (soloFlag ? false : null);

const outDir = argVal('--out', path.join(repoRoot, 'build/evidence/turtle-v4-sim'));
fs.mkdirSync(scratchRoot, { recursive: true });
fs.mkdirSync(outDir, { recursive: true });

const sceneSave = await import(pathToFileURL(path.join(mcpRoot, 'src/scene-save.mjs')));
const simSession = await import(pathToFileURL(path.join(simRoot, 'studio/play/session.js')));
const { compileProject } = await import(pathToFileURL(path.join(simRoot, 'studio/play/compile.js')));
const { renderPaintPng } = await import(pathToFileURL(path.join(simRoot, 'studio/host-png.js')));
const requireSim = createRequire(path.join(simRoot, 'package.json'));
const { createCanvas, loadImage } = requireSim('@napi-rs/canvas');
async function readScreenshot(file) {
  const image = await loadImage(file);
  const ctx = createCanvas(image.width, image.height).getContext('2d');
  ctx.drawImage(image, 0, 0);
  return ctx.getImageData(0, 0, image.width, image.height);
}

const { ImageAssetStore } = await import(pathToFileURL(path.join(simRoot, 'studio/host/image-assets.js')));
const { LuaRuntime } = await import(pathToFileURL(path.join(simRoot, 'client/lua-runtime/src/index.js')));

const requireTool = createRequire(path.join(mcpRoot, 'package.json'));
const parse = requireTool('luaparse').parse;
const ts = requireTool('typescript');

// 1. Obtain or build isolated temporary GIL
let mapPath = gilArg;
if (!mapPath) {
  const targetFriendDuel = explicitFriendDuel ?? Boolean(readProductRelease(repoRoot).friendDuel);
  const workDir = fs.mkdtempSync(path.join(scratchRoot, 'v4-sim-'));
  const fixture = path.join(mcpRoot, 'tests/fixtures/editor-2026-10-26-shapes.gil');
  const bundle = nativeTurtle(parse, { friendDuel: targetFriendDuel });
  const signals = targetFriendDuel ? turtleSignals : turtleSoloSignals;
  let cur = path.join(workDir, 'input.gil');
  fs.copyFileSync(fixture, cur);
  for (const [name, parameters] of Object.entries(signals)) {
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
    outputName: 'v4-sim-ui-primary',
  }, workDir);
  assert.equal(uiRes.offPhoneCanvas, undefined, `Primary offPhoneCanvas: ${JSON.stringify(uiRes.offPhoneCanvas)}`);
  mapPath = uiRes.mapPath;
  if (targetFriendDuel) {
    const ovRes = sceneSave.addClientUi({
      mapPath,
      ...bundle.overlayLayout,
      outputName: 'v4-sim-ui',
    }, workDir);
    assert.equal(ovRes.offPhoneCanvas, undefined, `Overlay offPhoneCanvas: ${JSON.stringify(ovRes.offPhoneCanvas)}`);
    mapPath = ovRes.mapPath;
  }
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
  const hasDuelControl = Object.prototype.hasOwnProperty.call(readback.ids, 'Stage/LobbyFront/BtnDuelHit')
    || Object.prototype.hasOwnProperty.call(readback.ids, '/Stage/LobbyFront/BtnDuelHit');
  return { project, scripts: scriptEntries, controlCount: count, maxChildren, scriptParameters, hasDuelControl, readback };
}

const { project, scripts, controlCount, maxChildren, scriptParameters, hasDuelControl, readback } =
  loadNativeProject(mapPath, turtleInterface);
const mapSha256 = createHash('sha256').update(fs.readFileSync(mapPath)).digest('hex');
const manifestPath = path.join(path.dirname(mapPath), 'BUILD.json');
const build = fs.existsSync(manifestPath) ? JSON.parse(fs.readFileSync(manifestPath, 'utf8')) : null;
if (build) assert.equal(build.sha256, mapSha256, 'Simulator must use the manifest GIL');
const friendDuel = build && typeof build.friendDuel === 'boolean' ? build.friendDuel : hasDuelControl;
assert.equal(hasDuelControl, friendDuel, `GIL UI BtnDuelHit presence (${hasDuelControl}) disagrees with friendDuel=${friendDuel}`);
if (explicitFriendDuel !== null) {
  assert.equal(friendDuel, explicitFriendDuel, `CLI flag requested friendDuel=${explicitFriendDuel}, but GIL has friendDuel=${friendDuel}`);
}

const buildStartupLog = build?.buildId ? turtleBuildStartupLog(build) : null;
if (buildStartupLog) {
  const git = gitArgs => execFileSync('git', gitArgs, { cwd: repoRoot, encoding: 'utf8' }).trim();
  assert.equal(git(['rev-parse', 'HEAD']), build.sourceRevision, 'Simulate from the delivered GIL source revision');
  assert.equal(git(['status', '--porcelain', '--untracked-files=all']), '', 'Simulate delivery from a clean checkout');
}
const overlayLoaded = friendDuel ? loadNativeProject(mapPath, turtleOverlayInterface) : null;
const overlayControlCount = overlayLoaded?.controlCount ?? 0;
const totalControlCount = controlCount + overlayControlCount;
assert.ok(maxChildren <= 48, `Primary container has ${maxChildren} direct children`);
if (friendDuel) {
  assert.ok(controlCount <= WIDGET_BUDGET_CAP, `Primary control count ${controlCount} exceeds ${WIDGET_BUDGET_CAP} budget!`);
  assert.ok(overlayControlCount <= OVERLAY_WIDGET_BUDGET_CAP, `Overlay control count ${overlayControlCount} exceeds ${OVERLAY_WIDGET_BUDGET_CAP} budget!`);
  assert.ok(totalControlCount <= TOTAL_WIDGET_BUDGET_CAP, `Combined control count ${totalControlCount} exceeds ${TOTAL_WIDGET_BUDGET_CAP} budget!`);
} else {
  assert.ok(controlCount <= SOLO_WIDGET_BUDGET_CAP,
    `Single-root control count ${controlCount} exceeds the ${SOLO_WIDGET_BUDGET_CAP}-widget budget!`);
  assert.throws(() => sceneSave.getClientUi({ mapPath, ui: turtleOverlayInterface }), { code: 'CLIENT_UI_NOT_FOUND' });
  assert.ok(readback.ids.Stage && readback.ids.OverlayChrome, 'Stage and OverlayChrome must be authored under the same primary root');
  assert.deepEqual((readback.interface.scripts ?? []).map(script => script.name ?? script), [turtleScript],
    'Only the production entry script is attached to the authored root');
}

let uiComparison;
if (compareUiGil) {
  assert.equal(friendDuel, false, '--compare-ui-gil requires a Solo candidate');
  const prior = sceneSave.getClientUi({ mapPath: compareUiGil, ui: turtleInterface });
  assert.throws(() => sceneSave.getClientUi({ mapPath: compareUiGil, ui: turtleOverlayInterface }),
    { code: 'CLIENT_UI_NOT_FOUND' });
  const baseline = countLayoutMetrics(prior.interface);
  assert.ok(baseline.maxChildren <= MAX_DIRECT_CHILDREN);
  uiComparison = {
    baseline: { ...baseline, sha256: createHash('sha256').update(fs.readFileSync(compareUiGil)).digest('hex') },
    candidate: { total: controlCount, maxChildren, sha256: mapSha256 },
    netControls: controlCount - baseline.total,
  };
  assert.ok(uiComparison.netControls <= 0, 'Candidate exceeded the baseline physical widget count');
}

const authoredRoot = friendDuel ? null : {
  mode: 'single-authored-root', name: turtleInterface, containerId: readback.containerId,
  authoredRootId: readback.rootId, rootCount: 1, auxiliaryMounts: 0, pathFallback: false,
};

const origMount = LuaRuntime.prototype.mountScript;
LuaRuntime.prototype.mountScript = function mountWithParams(options) {
  const name = path.basename(options.path, '.lua');
  return origMount.call(this, { ...options, params: scriptParameters[name] ?? {} });
};

function assertScriptRoot(runtime) {
  assert.equal(runtime.roots.length, 1, 'the runtime must have one authored root');
  const [root] = runtime.roots;
  assert.equal(root.prefabIndex, readback.rootId, 'Runtime root must carry the authored native GUID');
  assert.equal(root.name, turtleInterface);
  assert.equal(root.parent, null, 'the authored script root cannot be nested under another runtime control');
  assert.equal(runtime.mountedScripts.length, 1);
  assert.equal(runtime.mountedScripts[0].object, root, 'the real entry script.object must own the authored root');
  return root;
}

function startPlaySession(proj, opts) {
  const session = simSession.startPlay(proj, opts);
  for (const runtime of session.runtimes) {
    assertScriptRoot(runtime);
    assert.equal(runtime.logs.filter(log => log.text === 'AUTO_PETS_LOBBY client_start').length, 1);
  }
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);
  if (overlayLoaded) {
    const overlaySpec = compileProject(overlayLoaded.project, [], opts.canvasId || 'pc-16-9').root;
    for (const runtime of session.runtimes) runtime.addRoot(overlaySpec);
  }
  for (let i = 0; i < 18; i++) simSession.stepPlay(session, 1 / 60);
  if (!friendDuel) assertScriptRoot(session.runtime);
  return session;
}

const imageAssets = new ImageAssetStore({
  cacheDir: process.env.QXQY_IMAGE_CACHE_DIR || path.join(scratchRoot, 'image-cache'),
});

function countExitRequests(session) {
  return session.server.inbound().filter(({ name, values }) =>
    name === 'AP_StageExit' || (name === 'AP_AuthAction' && Number(values[3]) === 5)).length;
}

const soloClickedRoles = new Map();

function makeHelpers(session, resolveRole, useView, currentView) {
  const hits = new Map();
  const paints = new Map();
  const checkpoints = new Set();
  const findControlOptional = trail => {
    const physicalPath = resolveRole ? resolveRole(trail) : trail;
    if (!physicalPath) return null;
    const parts = physicalPath.split('/');
    const roots = resolveRole ? [assertScriptRoot(session.runtime)] : session.runtime.roots;
    for (const root of roots) {
      let node = root;
      for (const part of parts) node = node?.children.find(c => c.name === part);
      if (node) return node;
    }
    return null;
  };

  const identify = (trail, node) => {
    if (!resolveRole) return {};
    const root = assertScriptRoot(session.runtime);
    const ancestry = [];
    let current = node;
    while (current && current !== root) {
      ancestry.unshift(current.name);
      current = current.parent;
    }
    assert.equal(current, root, `${trail} must descend from script.object`);
    const physicalPath = ancestry.join('/');
    assert.equal(physicalPath, resolveRole(trail), `${trail} must use its authored parent chain`);
    assert.equal(node.prefabIndex, readback.ids[physicalPath], `${trail} must use its exact authored GIL ID`);
    return { rolePath: trail, physicalPath, rootId: root.prefabIndex, runtimeRootId: root.Id,
      authoredControlId: node.prefabIndex, projectionView: currentView() };
  };

  const findControl = trail => {
    const node = findControlOptional(trail);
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
    const identification = identify(trail, c);
    simSession.injectPlayPointer(session, 'down', r.cx, r.cy);
    simSession.injectPlayPointer(session, 'up', r.cx, r.cy);
    simSession.stepPlay(session, 1 / 60);
    const witness = { path: trail, controlId: c.Id, hitId: hit.Id, ...identification };
    hits.set(`${trail}:${c.Id}`, witness);
    if (identification.rolePath) soloClickedRoles.set(trail, witness);
  };

  const readPaint = () => {
    const boxes = simSession.runtimeLayout(session);
    const painted = new Map(simSession.paintList(session, boxes).map(item => [item.id, item]));
    return trail => painted.get(findControlOptional(trail)?.Id) ?? null;
  };
  const checkPaint = trail => {
    const painted = readPaint()(trail);
    assert.ok(painted, `Expected active painted control at ${trail}`);
    const control = findControl(trail);
    const witness = { path: trail, controlId: control.Id, paintedId: painted.id,
      activeInHierarchy: true, ...identify(trail, control) };
    if (painted.kind === 'textbox') {
      assert.ok(painted.text.trim() && painted.textLayout?.fits && painted.textLayout.visibleLineCount > 0,
        `Expected readable painted text at ${trail}: ${painted.text}`);
      witness.visibleLines = painted.textLayout.visibleLineCount;
    } else if (resolveRole && painted.kind === 'image') {
      witness.imageId = painted.imageId;
      witness.imageType = painted.imageType;
    }
    paints.set(`${trail}:${control.Id}`, witness);
    return painted;
  };
  const checked = (id, ...paths) => {
    for (const trail of paths) checkPaint(trail);
    checkpoints.add(id);
  };
  const semanticEvidence = () => {
    const root = resolveRole && assertScriptRoot(session.runtime);
    return {
      ...(root ? { rootId: root.prefabIndex, runtimeRootId: root.Id } : {}),
      hits: [...hits.values()], paints: [...paints.values()], checkpoints: [...checkpoints],
    };
  };

  function readText(trail) {
    const text = findControl(trail).text;
    return typeof text === 'string' ? text.replace(/^<b>([\s\S]*)<\/b>$/, '$1') : text;
  }

  const finishBattleCurtain = preserve => finishOpeningCurtain(session, simSession, findControl, preserve);

  const startNamedBattle = async (mode = 'arena', preserveOpening = false, capture) => {
    const isServerDuel = mode === 'duel' || mode === 'friend_duel';
    const inboundStart = session.server.inbound().length;
    const readyMode = ({ name, values }) => {
      if (name === 'AP_DuelRequest' && values[0] === 1) return 'duel';
      if (name === 'AP_AuthAction' && values[3] === 2 && values[4] === 1) return 'duel';
    };
    const readyRequests = () => session.server.inbound().slice(inboundStart).filter(readyMode);
    const overlay = 'Stage2/Overlays/';
    click('Stage/ShopFront/BtnBattleHit');
    assert.equal(findControl('Stage2/Overlays').visible, true, 'First battle must open the team name picker');
    assert.equal(findControl('Stage2/Overlays/Scrim').visible, false, 'Team naming keeps the scene undimmed');
    assert.equal(findControl('Stage2/Overlays/ModalPaper').visible, false, 'Word choices appear directly on the meadow scene');
    const blocker = findControl('Stage2/Overlays/ScrimHit');
    assert.equal(blocker.active, true, 'Team naming keeps the input blocker active');
    const battleRect = screenRect(findControl('Stage/ShopFront/BtnBattleHit'));
    assert.equal(simSession.hitPlayControl(session, battleRect.cx, battleRect.cy)?.Id, blocker.Id,
      'The original battle button location must hit the invisible blocker');
    assert.equal(readText(overlay + 'ModalTitle'), '为你的战队命名');
    for (const part of ['ModalHeaderBg', 'GuideBody', 'BtnCloseLabel', 'BtnConfirmLabel']) {
      assert.equal(findControl(overlay + part).visible, false, part + ' must be hidden during naming');
    }
    assert.equal(findControl(overlay + 'BtnCloseHit').active, false);
    assert.equal(readText(overlay + 'NamePreviewText'), '…的…');
    const readWords = controls => controls.map(control => readText(overlay + control + 'Label'));
    const prefixes = readWords(['SettingsBody/ToggleSound', 'SettingsBody/ToggleSpeed', 'SettingsBody/ToggleFlash']);
    const suffixes = readWords(['SettingsBody/ToggleShake', 'SettingsBody/ToggleTips', 'SettingsBody/ToggleExtra']);
    for (const row of [prefixes, suffixes]) {
      assert.equal(new Set(row).size, 3);
      assert.ok(row.every(word => /^\p{Script=Han}{2,3}$/u.test(word)));
    }
    const commit = findControl(overlay + 'NameCommitHit');
    const active = () => simSession.runtimeLayout(session).get(commit.Id)?.activeInHierarchy === true;
    assert.equal(active(), false);
    if (capture) await capture('name', 'Naming before the first battle');
    click(overlay + 'SettingsBody/ToggleSoundHit');
    assert.equal(active(), false);
    assert.equal(readText(overlay + 'NamePreviewText'), prefixes[0] + '的…');
    checked('name_selection_guard', overlay + 'ModalTitle', overlay + 'NamePreviewText');
    click(overlay + 'SettingsBody/ToggleShakeHit');
    const selected = prefixes[0] + '的' + suffixes[0];
    assert.equal(readText(overlay + 'NamePreviewText'), selected);
    if (!isServerDuel) checkPaint(overlay + 'NamePreviewText');
    if (capture) await capture('name-selected', 'Naming with the prefix and suffix selected');
    assert.equal(readyRequests().length, 0, 'Naming must not send READY before confirmation');
    const commitRect = screenRect(commit);
    click(overlay + 'NameCommitHit');
    const ready = readyRequests();
    assert.equal(ready.length, isServerDuel ? 1 : 0, `Unexpected READY count after ${mode} name confirmation`);
    if (isServerDuel) {
      assert.equal(readyMode(ready[0]), 'duel', 'READY must target Friend Duel');
      assert.equal(ready[0].playerIndex, 1, 'READY must come from Player 1');
    } else {
      assert.notEqual(simSession.hitPlayControl(session, commitRect.cx, commitRect.cy)?.Id, commit.Id,
        'submitted naming confirmation must no longer be hit-testable');
      if (useView) { useView('battle'); finishBattleCurtain(preserveOpening); }
      assert.equal(readText('Stage/BattleFront/PlayerTag').trim(), selected);
      checked('name_commit_once', 'Stage/BattleFront/PlayerTag');
    }
    return selected;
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
    for (const root of session.runtime.roots) visit(root, '');

    const snap = simSession.playSnapshot(session, { inspect: true, paint: true });
    assert.equal(snap.mountError, null, `${label}: mountError=${snap.mountError}`);
    const errLogs = snap.logs.filter(l => /error/i.test(l.level));
    assert.deepEqual(errLogs, [], `${label}: runtime errors=${JSON.stringify(errLogs)}`);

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

    const overlayPath = resolveRole ? resolveRole('Stage2/Overlays/ScrimHit')?.replace(/\/[^/]+$/, '') : 'Stage2/Overlays';
    const overlaysVisible = resolveRole
      ? findControlOptional('Stage2/Overlays/ScrimHit')?.active === true
      : findControlOptional('Stage2/Overlays')?.visible === true;
    const hitLayer = overlaysVisible
      ? activeHits.filter(h => h.trail.startsWith(`${overlayPath}/`) && !h.trail.endsWith('/ScrimHit'))
      : activeHits;
    const overlaps = [];
    for (let i = 0; i < hitLayer.length; i++) {
      for (let j = i + 1; j < hitLayer.length; j++) {
        const a = hitLayer[i], b = hitLayer[j];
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
    assert.equal(prepared.warnings?.length || 0, 0, `${label} asset warnings: ${JSON.stringify(prepared.warnings)}`);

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

  const assertLifeRibbon = (inShop = false) => {
    const { paint } = simSession.playSnapshot(session, { paint: true });
    const painted = trail => paint.some(item => item.id === findControl(trail).Id);
    for (const name of ['WinVal', 'Summary']) assert.equal(painted('Stage/' + name), false);
    for (let i = 1; i <= 5; i++) assert.equal(painted('Stage/Heart' + i), inShop);
    assert.equal(findControl('Stage/TopHud').children.some(c => c.name === 'LivesIcon'), false);
    assert.equal(findControl('Stage/TopHud').children.some(c => c.name === 'LivesVal'), false);
  };

  const assertFrontSignPaint = expected => {
    const trail = 'Stage/ShopFront/FrontSign';
    const id = findControl(trail).Id;
    const { paint } = simSession.playSnapshot(session, { paint: true });
    const sign = paint.find(item => item.id === id && item.kind === 'textbox');
    if (expected === undefined) {
      assert.equal(sign, undefined, 'Shop FrontSign must not paint outside the shop');
      return;
    }
    assert.ok(sign, 'Shop FrontSign is missing from paint');
    assert.equal(sign.text, expected);
    assert.ok(sign.textLayout?.fits && sign.textLayout.visibleLineCount === 1,
      'Shop FrontSign must paint the full label on one line');
  };

  const assertShopAnchor = target => {
    const tip = findControl('Stage/ShopFront/Tooltip');
    const subject = findControl('Stage2/ShopDetail');
    const card = screenRect(tip);
    const slot = screenRect(findControl(target));
    const hud = screenRect(findControl('Stage/TopHud/GoldBg'));
    const art = screenRect(subject);
    assert.equal(tip.visible, true);
    assert.equal(subject.visible, true);
    assert.ok(card.bottom > slot.top && card.top < hud.bottom && card.left <= slot.cx && card.right >= slot.cx,
      `Detail must span ${target} from above without reaching the HUD`);
    assert.ok(art.left >= card.left && art.right < card.cx && art.bottom > card.bottom && art.top <= card.top,
      `Group 2 subject must move with ${target}'s Group 1 card`);
    return card;
  };

  return {
    findControlOptional, findControl, screenRect, click, readText, checked, checkPaint, semanticEvidence, readPaint,
    startNamedBattle, finishBattleCurtain, auditAndCapture, readScreenshot, assertLifeRibbon, assertFrontSignPaint, assertShopAnchor,
  };
}

const report = [];
const modeReceipts = {};
let tooltipCorpus, soloBlockers;
const arenaByCanvas = {};
const roomByCanvas = {};

async function verifySingleRootModes() {
  const { layout, projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  tooltipCorpus = await verifyTooltipCorpus({ repoRoot, simRoot, luaBin, layout, projection });
  const lobby = 'Stage/LobbyFront/';
  const shop = 'Stage/ShopFront/';
  const hud = 'Stage/TopHud/';
  const battle = 'Stage/BattleFront/';
  const battleMenu = 'Stage2/BattleMenu/';
  const overlay = 'Stage2/Overlays/';
  const tabs = 'Stage2/PetpediaFront/CodexTabs/';
  const grid = 'Stage2/PetpediaFront/CodexGrid/';
  const settle = 'Stage2/SettlementFront/';
  const ranks = 'Stage2/StandingsTable/';
  const offer = i => `Stage/OfferFront/Offer${i}/Hit`;
  const team = i => `Stage/TeamFront/Team${i}/`;
  const food = 'Stage/OfferFront/Food1/Hit';

  for (const [mode, modeButton, modeTitle] of [
    ['arena', 'BtnArenaHit', '单人竞技场'], ['solo_room', 'BtnRoomHit', '本地八席吃鸡'],
  ]) {
    const byCanvas = {};
    for (const [canvasId, canvas] of [['pc-16-9', '1600x900'], ['mobile-16-9', '1280x720']]) {
      const pagerSession = startPlaySession(project, { scripts, canvasId, language: 'zh-CN' });
      let pagerView = 'lobby';
      const pager = makeHelpers(pagerSession, role => turtleSoloControlPath(projection, pagerView, role),
        next => { pagerView = next; }, () => pagerView);
      pager.click(lobby + modeButton);
      pagerView = 'shop';
      seedCoachFoodPager(pagerSession, requireSim('fengari'));
      pager.click(offer(1));
      pager.click(team(1) + 'Hit');
      const prompt = pager.checkPaint(shop + 'ToastBar');
      assert.equal(prompt.text, '引导 2/3：点「切换食物 ›」再喂食友军');
      assert.equal(prompt.textLayout.visibleLineCount, 1);
      assert.ok(pager.screenRect(pager.findControl(shop + 'ToastBar')).right <
        pager.screenRect(pager.findControl(shop + 'BtnCoachSkipHit')).left);
      pager.checkPaint(shop + 'BtnCoachSkipLabel');
      pager.checkPaint(shop + 'BtnFoodNextLabel');
      const pagerShot = await pager.auditAndCapture(`sim-${mode}-coach-feed-pager-${canvas}.png`, `${mode} coach food pager (${canvas})`);
      report.push({ ...pagerShot, fixture: 'Round-one shelf with one affordable food on the second page' });
      pager.click(shop + 'BtnFoodNextHit');
      assert.match(pager.checkPaint(shop + 'ToastBar').text, /引导 2\/3.*拖食物/);
      simSession.stopPlay(pagerSession);

      const masterSession = startPlaySession(project, { scripts, canvasId, language: 'zh-CN' });
      report.push(await captureMasterPhase(masterSession, makeHelpers, mode, modeButton, canvas, projection));
      simSession.stopPlay(masterSession);
      const session = startPlaySession(project, { scripts, canvasId, language: 'zh-CN' });
      let view = 'lobby';
      const useView = next => { view = next; };
      const { click, findControl, findControlOptional, readText, readPaint, readScreenshot, screenRect, checkPaint, checked,
        auditAndCapture, startNamedBattle, finishBattleCurtain, semanticEvidence } = makeHelpers(
        session, role => turtleSoloControlPath(projection, view, role), useView, () => view,
      );
      const extraImage = ['Stage', 'PageChrome', 'PageBank6', 'Image19'].reduce(
        (node, name) => node.children.find(child => child.name === name), assertScriptRoot(session.runtime),
      );
      const painted = role => readPaint()(role);
      const capture = async (page, title) => {
        if (view !== 'shop') {
          assert.equal(extraImage.visible, false, `${view} must leave the extra Shop image hidden`);
          assert.equal(extraImage.active, false, `${view} must leave the extra Shop image inactive`);
        }
        const shot = await auditAndCapture(`sim-${mode}-${page}-${canvas}.png`, `${mode} ${title} (${canvas})`);
        report.push(shot);
        return shot;
      };
      const frame = count => {
        for (let i = 0; i < count; i++) simSession.stepPlay(session, 1 / 60);
      };
      const dockRect = name => screenRect(findControl(shop + name));
      const checkCoachDock = () => {
        const rim = dockRect('ToastRim');
        const hit = dockRect('BtnCoachSkipHit');
        const label = dockRect('ToastBar');
        const shelf = screenRect(findControl(food));
        const scale = rim.h / 46;
        assert.equal(checkPaint(shop + 'ToastRim').imageId, 106005);
        assert.equal(checkPaint(shop + 'ToastBg').imageId, 106003);
        assert.equal(checkPaint(shop + 'BtnCoachSkipBg').imageId, 106001);
        assert.equal(checkPaint(shop + 'BtnCoachSkipLabel').text, '跳过引导');
        assert.equal(checkPaint(shop + 'ToastBar').textLayout.visibleLineCount, 1);
        assert.ok(label.right < hit.left && rim.left < label.left && hit.right < rim.right);
        assert.ok(hit.w >= 104 * scale - 0.01 && hit.h >= 44 * scale - 0.01);
        assert.ok(rim.bottom >= dockRect('BtnBattleHit').top && hit.bottom >= rim.bottom && hit.top <= rim.top);
        assert.ok(shelf.bottom >= hit.top && Math.abs(shelf.h / scale - 142) < 0.01,
          'Food1 keeps its usable hit area above the moving skip control');
        assert.equal(simSession.hitPlayControl(session, hit.cx, hit.cy)?.Id, findControl(shop + 'BtnCoachSkipHit').Id);
        return rim;
      };
      const captureTooltip = async (target, tag, priced) => {
        const hit = findControl(target);
        const { cx, cy } = screenRect(hit);
        assert.equal(simSession.hitPlayControl(session, cx, cy)?.Id, hit.Id, target);
        simSession.injectPlayPointer(session, 'move', cx, cy);
        frame(1);
        checkPaint(shop + 'Tooltip/Header');
        checkPaint(shop + 'Tooltip/Body');
        if (priced) checkPaint(shop + 'Tooltip/TipCoinVal');
        else assert.equal(painted(shop + 'Tooltip/TipCoinVal'), null);
        await capture(tag, tag);
        simSession.injectPlayPointer(session, 'move', 8, 8);
        frame(1);
      };
      const gold = () => Number(readText(hud + 'GoldVal'));
      const round = expected => assert.equal(readText(hud + 'RoundVal'), `第${expected}轮`);
      const assertMode = () => assert.ok(readText(settle + 'ModeBadge').includes(modeTitle));
      const assertBlocked = role => {
        const control = findControl(role);
        const { cx, cy } = screenRect(control);
        assert.notEqual(simSession.hitPlayControl(session, cx, cy)?.Id, control.Id, `${role} must be blocked by the current modal`);
      };
      const nextRound = async expected => {
        click(settle + 'BtnNextRoundHit');
        assert.equal(readText('Stage/Summary'), `第 ${expected - 1} 轮`);
        assert.equal(findControl(overlay + 'ScrimHit').active, true);
        assertBlocked(settle + 'BtnNextRoundHit');
        frame(24);
        useView('shop');
        if (expected >= 3 && expected <= 11 && expected % 2 === 1) {
          assert.match(readText(overlay + 'ModalTitle'), /解锁/u);
          assertBlocked(shop + 'BtnRerollHit');
          if (expected === 3) await capture('tier-unlock', 'Shop tier unlock');
          click(overlay + 'BtnCloseHit');
        }
        assert.equal(findControl(overlay + 'ScrimHit').active, false);
        round(expected);
      };
      const clickTeam = i => click(team(i) + 'Hit');
      const buy = (offerIndex, teamIndex) => {
        const balance = gold();
        click(offer(offerIndex));
        checkPaint(shop + 'Tooltip/Header');
        clickTeam(teamIndex);
        assert.equal(gold(), balance - 3, 'one team placement must charge exactly one pet');
        checkPaint(team(teamIndex) + 'AtkVal');
      };
      const checkModalHeader = () => assert.equal(checkPaint(overlay + 'ModalHeaderBg').imageType, 'Stretch',
        'The retained modal header must use the original nine-slice image mode');
      const checkStandings = () => {
        checkModalHeader();
        const snapshot = simSession.playSnapshot(session, { paint: true }).paint;
        const paintIndex = role => {
          checkPaint(role);
          return snapshot.findIndex(item => item.id === findControl(role).Id);
        };
        const paper = paintIndex(overlay + 'ModalPaper');
        assert.ok(paper < paintIndex(overlay + 'ModalHeaderBg'));
        assert.equal(readText(overlay + 'BtnCloseLabel'), '×');
        assert.ok(paper < paintIndex(overlay + 'BtnCloseLabel'));
        for (let i = 1; i <= 8; i++) {
          const rowPlate = overlay + `OverlayPlate${i}`;
          const label = ranks + `Row${i}Text`;
          assert.equal(readText(ranks + `Row${i}Rank`), `#${i}`);
          const layer = paintIndex(rowPlate);
          assert.ok(paper < layer && layer < paintIndex(label), `Standings row ${i} must paint its plate behind the text`);
          assert.ok(Math.abs(screenRect(findControl(rowPlate)).cy - screenRect(findControl(label)).cy) < 0.01,
            `Standings row ${i} must align with its own plate`);
        }
      };

      const { logs } = simSession.playSnapshot(session);
      if (buildStartupLog) assert.equal(logs.filter(log => log.text === buildStartupLog).length, 1);
      assert.ok(painted(lobby + 'TitleText'),
        `The shared lobby bank must paint after OnStart: ${JSON.stringify(logs.slice(-8))}`);
      const buttonKeys = ['BtnArena', 'BtnRoom', 'BtnCodex', 'BtnSettings', 'BtnExit', 'BtnGuide'];
      const lobbyGeometry = () => Object.fromEntries(buttonKeys.map(key => {
        const hit = findControl(lobby + key + 'Hit');
        const { cx, cy, w, h } = screenRect(hit);
        assert.equal(simSession.hitPlayControl(session, cx, cy)?.Id, hit.Id, key);
        return [key, { cx, cy, w, h }];
      }));
      const modeArt = () => ['BtnArena', 'BtnRoom'].map(key => findControl(lobby + key + 'Bg').imageColor);
      const idleGeometry = lobbyGeometry();
      const idleArt = modeArt();
      const lobbyGeometryByState = { idle: idleGeometry };
      const otherButton = mode === 'arena' ? 'BtnRoomHit' : 'BtnArenaHit';
      const activeIndex = mode === 'arena' ? 0 : 1;
      const checkLobby = active => {
        assert.equal(readText(lobby + 'BtnArenaLabel'), '单人竞技场');
        assert.equal(readText(lobby + 'BtnRoomLabel'), '本地八席吃鸡');
        assert.equal(findControlOptional(lobby + 'BtnContinueHit'), null);
        assert.equal(findControlOptional(lobby + 'BtnAbandonHit'), null);
        const actual = lobbyGeometry();
        assert.deepEqual(actual, idleGeometry);
        const fills = modeArt();
        if (active) {
          assert.equal(fills[activeIndex], idleArt[activeIndex]);
          assert.notEqual(fills[1 - activeIndex], idleArt[1 - activeIndex]);
        } else assert.deepEqual(fills, idleArt);
        lobbyGeometryByState[active ? mode : 'idle'] = actual;
      };
      assert.equal(readText(lobby + 'TitleText'), '小动物自走棋');
      await capture('lobby', 'Lobby');
      click(lobby + 'BtnCodexHit');
      useView('petpedia');
      assert.equal(readText(tabs + 'Heading'), '乌龟包图鉴');
      click(tabs + 'BtnCloseHit');
      useView('lobby');
      assert.equal(readText(lobby + 'TitleText'), '小动物自走棋');
      checked('lobby_petpedia_return', lobby + 'TitleText');
      click(lobby + 'BtnSettingsHit');
      assert.equal(readText(overlay + 'ModalTitle'), '设置');
      await capture('lobby-settings', 'Settings opened from the lobby');
      click(overlay + 'BtnCloseHit');
      checkPaint(lobby + 'TitleText');
      click(lobby + 'BtnGuideHit');
      assert.equal(readText(overlay + 'ModalTitle'), '玩法指引');
      await capture('guide', 'Lobby guide');
      click(overlay + 'BtnCloseHit');
      click(lobby + 'BtnExitHit');
      assert.equal(readText(overlay + 'BtnConfirmLabel'), '确认退出');
      await capture('exit-confirm', 'Exit confirmation');
      const exitBefore = countExitRequests(session);
      click(overlay + 'BtnCloseHit');
      assert.equal(countExitRequests(session), exitBefore);
      click(lobby + modeButton);
      useView('shop');
      round(1);
      assert.equal(gold(), 10);
      assert.equal(painted(overlay + 'ModalTitle'), null);
      checked('lobby_shop', hud + 'RoundVal');

      assert.match(checkPaint(shop + 'ToastBar').text, /引导 1\/3/);
      const rest = checkCoachDock();
      await capture('coach-buy', 'Coach step 1');
      click(shop + 'BtnBattleHit');
      frame(6);
      assert.doesNotMatch(checkPaint(shop + 'ToastBar').text, /引导 1\/3/);
      const reacting = checkCoachDock();
      assert.notEqual(reacting.cx, rest.cx, 'the error shakes the entire capsule');
      assert.ok(reacting.cy > rest.cy && reacting.cy - rest.cy <= 4 * (rest.h / 46) + 0.01);
      await capture('coach-error', 'Coach error with skip available');
      // Long enough to exhaust both the feedback TTL and its short animation.
      frame(195);
      assert.match(checkPaint(shop + 'ToastBar').text, /引导 1\/3/);
      assert.deepEqual(checkCoachDock(), rest);
      await capture('coach-recovered', 'Coach restored after the error');
      await captureTooltip(offer(1), 'shop-pet-tooltip', true);
      buy(1, 1);
      assert.match(checkPaint(shop + 'ToastBar').text, /引导 2\/3/);
      checkCoachDock();
      await capture('coach-feed', 'Coach step 2');
      checked('buy', team(1) + 'AtkVal');
      const foodBalance = gold();
      const beforeStats = [readText(team(1) + 'AtkVal'), readText(team(1) + 'HpVal')];
      await captureTooltip(food, 'food-tooltip', true);
      await captureHeldFood(session, simSession, { findControl, screenRect, checkPaint, capture });
      click(food);
      const aim = battle + 'SkillGlow1';
      const reticle = findControl(aim);
      const aimRect = screenRect(reticle);
      assert.equal(checkPaint(aim).imageId, 106026);
      await capture('food-aim', 'Food selection reticle');
      if (mode === 'solo_room') {
        checkPaint(hud + 'BtnStandingsIcon');
        assert.equal(painted(hud + 'BtnStandingsLabel'), null, 'rank and alive numbers belong in the standings drawer');
        click(hud + 'BtnStandingsHit');
        assert.equal(readText(overlay + 'NamePreviewText'), '存活 8/8');
        assert.equal(readText(ranks + 'Row1Text'), '我');
        checkStandings();
        const heart = findControl(ranks + 'Row1Heart');
        assert.equal(heart.Id, reticle.Id, 'standings and shop aim must use the same physical icon');
        assert.equal(heart.imageId, 100186, 'the rank projection must replace the reticle asset');
        checkPaint(ranks + 'Row1Heart');
        assertBlocked(team(1) + 'Hit');
        assert.equal(gold(), foodBalance, 'opening the drawer must not submit the selected food');
        checked('standings', ranks + 'Row1Text', overlay + 'NamePreviewText');
        await capture('standings', 'Eight live standings rows over Shop');
        click(overlay + 'BtnCloseHit');
        assert.equal(painted(ranks + 'Row1Text'), null, 'closing standings must hide every row');
        const restored = findControl(aim);
        assert.equal(restored.Id, reticle.Id);
        assert.equal(restored.imageId, 106026);
        assert.deepEqual(screenRect(restored), aimRect, 'closing standings must restore reticle geometry');
        checked('food_aim_standings_restore', aim, hud + 'GoldVal');
      }
      clickTeam(1);
      assert.equal(gold(), foodBalance - 3, 'feeding after the modal must charge the selected food exactly once');
      const afterStats = [readText(team(1) + 'AtkVal'), readText(team(1) + 'HpVal')];
      assert.ok(afterStats.some((value, index) => Number(value) > Number(beforeStats[index])), 'feeding must improve the actual team stats');
      assert.match(checkPaint(shop + 'ToastBar').text, /引导 3\/3/);
      checkCoachDock();
      await capture('coach-battle', 'Coach step 3');
      await captureTooltip(team(1) + 'Hit', 'coach-battle-tooltip', true);
      checked('feed', team(1) + 'AtkVal');
      frame(35);
      const skip = findControl(shop + 'BtnCoachSkipHit');
      const previousHit = screenRect(skip);
      click(shop + 'BtnCoachSkipHit');
      assert.equal(skip.active, false);
      assert.equal(skip.visible, false);
      assert.notEqual(simSession.hitPlayControl(session, previousHit.cx, previousHit.cy)?.Id, skip.Id);
      assert.ok(Math.abs(screenRect(findControl(food)).h / (rest.h / 46) - 152) < 0.01,
        'Food1 recovers the full hit area after skip');
      for (const name of ['ToastRim', 'ToastBg', 'ToastBar', 'BtnCoachSkipLabel', 'BtnCoachSkipBg']) {
        assert.equal(painted(shop + name), null, name);
      }
      await capture('coach-skipped-empty', 'Empty dock after skipping the coach');
      buy(2, 2);
      assert.match(checkPaint(shop + 'ToastBar').text, /购入/);
      assert.ok(Math.abs(dockRect('ToastBar').cx - dockRect('ToastBg').cx) < 0.01);
      assert.equal(skip.active, false);
      await capture('coach-skipped-feedback', 'Normal feedback after skipping the coach');
      await capture('shop', 'Restored Shop and team');

      const shopBalance = gold();
      click(hud + 'BtnCodexHit');
      useView('petpedia');
      assert.equal(readText(tabs + 'Heading'), '乌龟包图鉴');
      await verifyPetpediaRoutes({ tabs, grid, click, painted, checkPaint, checked, capture,
        findControl, findControlOptional, readScreenshot, screenRect, assertBlocked, readPaint });
      checked('petpedia', tabs + 'Heading', grid + 'DetailHeader');

      click(tabs + 'BtnCloseHit');
      useView('shop');
      assert.equal(gold(), shopBalance);
      assert.deepEqual([readText(team(1) + 'AtkVal'), readText(team(1) + 'HpVal')], afterStats);
      checked('shop_petpedia_return', hud + 'GoldVal', team(1) + 'AtkVal');
      await captureTooltip(team(1) + 'Hit', 'team-tooltip', true);
      clickTeam(1);
      checkPaint(shop + 'Tooltip/Header');
      clickTeam(1);

      click(hud + 'BtnSettingsHit');
      assert.equal(readText(overlay + 'ModalTitle'), '设置');
      await capture('settings-main', 'Settings');
      click(overlay + 'SettingsBody/ToggleExtraHit');
      assert.equal(readText(overlay + 'ModalTitle'), '更多设置');
      click(overlay + 'SettingsBody/ToggleFlashHit');
      assert.equal(readText(overlay + 'SettingsBody/ToggleFlashLabel'), '护眼弱闪：开启');
      checked('settings', overlay + 'ModalTitle', overlay + 'SettingsBody/ToggleFlashLabel');
      checkModalHeader();
      await capture('settings', 'Settings and reduce flash');
      click(overlay + 'BtnCloseHit');
      assert.equal(painted(overlay + 'ModalTitle'), null);

      const name = await startNamedBattle(mode, true, capture);
      checkOpeningKeys(session, simSession, findControl, screenRect, readPaint);
      waitPlayback(session, simSession, findControl);
      assert.equal(readText(battle + 'PlayerTag').trim(), name);
      checkPaint(team(1) + 'AtkVal');
      checkTransportLayout(session, simSession, { findControl, screenRect, checkPaint });
      await capture('battle', 'Battle and its player controls');
      await checkInfinityPixels(report.at(-1), simRoot);
      frame(15);
      click(battle + 'BtnPauseHit');
      assert.equal(readText(battle + 'BtnPauseLabel'), '继续');
      frame(15);
      assert.equal(readText(battle + 'BtnPauseLabel'), '继续');
      await capture('battle-paused', 'Battle paused');
      cycleSpeedWhilePaused(click, readText);
      click(battle + 'BtnNextHit');
      assert.equal(readText(battle + 'BtnNextLabel'), '自动关');
      assert.equal(readText(battle + 'BtnPauseLabel'), '步进');
      assert.equal(findControl(battle + 'BtnPauseIcon').imageId, 100003);
      await capture('battle-manual', 'Manual stepping at 2x speed');
      checked('battle_playback', battle + 'BtnNextLabel', battle + 'BtnPauseLabel');
      click(hud + 'BtnLobbyHit');
      assert.equal(readText(battleMenu + 'BtnBattleReplayLabel'), '重播战斗');
      assert.equal(readText(battleMenu + 'BtnBattleLobbyLabel'), '返回大厅');
      assert.equal(checkPaint(battleMenu + 'MenuBg').imageType, 'Stretch');
      checkPaint(battleMenu + 'BtnBattleReplayIcon');
      checkPaint(battleMenu + 'BtnBattleLobbyIcon');
      await capture('battle-menu', 'Battle menu using the shared modal controls');
      click(battleMenu + 'BtnBattleLobbyHit');
      assert.equal(readText(overlay + 'ModalTitle'), '返回大厅');
      await capture('return-confirm', 'Return to lobby confirmation');
      click(overlay + 'BtnCloseHit');
      assert.equal(readText(battle + 'BtnPauseLabel'), '步进');
      checked('battle_menu', battle + 'BtnPauseLabel');
      click(battle + 'BtnPauseHit');
      click(battle + 'BtnPrevHit');
      assert.equal(readText(battle + 'BtnPauseLabel'), '步进');
      click(hud + 'BtnLobbyHit');
      click(battleMenu + 'BtnBattleReplayHit');
      assert.equal(painted(battleMenu + 'BtnBattleReplayLabel'), null);
      checkReplayOpening(session, simSession, findControl, screenRect, readPaint);
      checked('rewind_and_menu_replay', battle + 'Pop4');
      await capture('battle-replay', 'Restarted battle from the menu');
      waitPlayback(session, simSession, findControl);
      assert.equal(readText(battle + 'BtnNextLabel'), '自动开');
      assert.equal(readText(battle + 'BtnPauseLabel'), '暂停');
      click(battle + 'BtnSkipHit');
      useView('settlement');
      assertMode();
      assert.equal(readText('Stage/Summary'), '第 1 轮');
      if (mode === 'solo_room') {
        assert.equal(readText(settle + 'StandingsHeading'), '八席战况');
        for (let i = 1; i <= 8; i++) checkPaint(ranks + `Row${i}Text`);
      }
      checked('settle', settle + 'ModeBadge', 'Stage/Summary');
      await capture('settlement', 'Round settlement');
      assert.equal(checkPaint(settle + 'BtnToLobbyIcon').imageId, 100172);
      click(settle + 'BtnToLobbyHit');
      click(battleMenu + 'BtnBattleLobbyHit');
      assert.equal(readText(overlay + 'BtnCloseLabel'), '继续游玩');
      await capture('settlement-return-confirm', 'Return from active settlement');
      click(overlay + 'BtnCloseHit');
      assertMode();
      click(settle + 'BtnToLobbyHit');
      click(battleMenu + 'BtnBattleLobbyHit');
      click(overlay + 'BtnConfirmHit');
      useView('lobby');
      click(lobby + modeButton);
      useView('settlement');
      assertMode();
      assert.equal(readText('Stage/Summary'), '第 1 轮');
      click(settle + 'BtnReplayHit');
      useView('battle');
      assert.equal(readText(battle + 'PlayerTag').trim(), name);
      const battlePet = findControl(team(1) + 'Hit');
      const battlePetHit = () => {
        const { cx, cy } = screenRect(battlePet);
        return simSession.hitPlayControl(session, cx, cy)?.Id === battlePet.Id;
      };
      for (let i = 0; i < 240 && !battlePetHit(); i++) frame(1);
      await captureTooltip(team(1) + 'Hit', 'battle-tooltip', false);
      click(battle + 'BtnSkipHit');
      useView('settlement');
      assert.equal(readText('Stage/Summary'), '第 1 轮');
      checked('replay', settle + 'ModeBadge');
      await nextRound(2);
      checked('next_round', hud + 'RoundVal');

      const openShopReturn = () => {
        click(hud + 'BtnLobbyHit');
        click(battleMenu + 'BtnBattleLobbyHit');
        assert.equal(readText(overlay + 'ModalTitle'), '返回大厅');
      };
      const goToLobby = () => {
        openShopReturn();
        click(overlay + 'BtnConfirmHit');
        useView('lobby');
        checkLobby(true);
      };
      const beforeReturn = gold();
      assert.equal(checkPaint(hud + 'BtnLobbyIcon').imageId, 100172);
      openShopReturn();
      await capture('shop-return-confirm', 'Return from shop with the active match retained');
      click(overlay + 'BtnCloseHit');
      round(2);
      assert.equal(gold(), beforeReturn);
      goToLobby();
      await capture('lobby-active', 'Lobby with an active match');
      checked('lobby_stable_layout');
      click(lobby + otherButton);
      assert.equal(readText(overlay + 'ModalTitle'), '切换模式');
      assert.match(readText(overlay + 'GuideBody'), /第 2 轮/);
      await capture('switch-confirm', 'Cross-mode switch confirmation');
      click(overlay + 'BtnCloseHit');
      checkLobby(true);
      click(lobby + modeButton);
      useView('shop');
      round(2);
      assert.equal(gold(), beforeReturn);
      await capture('switch-cancel-resume', 'Original round after cancelling the mode switch');
      checked('lobby_switch_cancel', hud + 'RoundVal');

      let terminal = false;
      for (let expected = 2; expected <= 50; expected++) {
        round(expected);
        const vacancy = [1, 2, 3, 4, 5].find(i => !painted(team(i) + 'AtkVal'));
        if (vacancy && gold() >= 3) buy(1, vacancy);
        click(shop + 'BtnBattleHit');
        useView('settlement');
        const instantResult = painted(settle + 'ModeBadge')?.text.includes(modeTitle);
        if (!instantResult) {
          useView('battle');
          finishBattleCurtain();
          assert.equal(readText(battle + 'PlayerTag').trim(), name);
          click(battle + 'BtnSkipHit');
          useView('settlement');
        }
        assertMode();
        assert.equal(readText('Stage/Summary'), `第 ${expected} 轮`);
        terminal = readText(settle + 'BtnNextRoundLabel') === '再来一局';
        if (terminal) break;
        await nextRound(expected + 1);
      }
      assert.ok(terminal, `${mode} did not reach a terminal match through player controls`);
      checked('terminal', settle + 'ResultTitle');
      await capture('finale', 'Terminal settlement');
      click(settle + 'BtnToLobbyHit');
      assert.equal(readText(overlay + 'BtnCloseLabel'), '留在结算');
      await capture('terminal-return-confirm', 'Return from a finished match');
      click(overlay + 'BtnCloseHit');
      assert.equal(readText(settle + 'BtnNextRoundLabel'), '再来一局');
      if (mode === 'solo_room') {
        const resultRound = readText('Stage/Summary');
        const compactRow = screenRect(findControl(ranks + 'Row1Text'));
        click(settle + 'BtnFastForwardHit');
        checkStandings();
        const finalRanks = Array.from({ length: 8 }, (_, index) => readText(ranks + `Row${index + 1}Rank`));
        checked('room_final_standings', ranks + 'Row1Rank', ranks + 'Row8Text');
        await capture('final-standings', 'Eight final standings rows');
        click(overlay + 'BtnCloseHit');
        assert.equal(painted(overlay + 'ModalPaper'), null);
        assert.equal(readText(settle + 'StandingsHeading'), '八席最终排行');
        assert.equal(readText('Stage/Summary'), resultRound);
        assert.deepEqual(screenRect(findControl(ranks + 'Row1Text')), compactRow);
        for (const [index, rank] of finalRanks.entries()) {
          const row = ranks + `Row${index + 1}`;
          checkPaint(row + 'Text');
          assert.equal(readText(row + 'Rank'), rank);
        }
      }
      click(settle + 'BtnNextRoundHit');
      useView('shop');
      round(1);
      assert.equal(gold(), 10);
      checked('terminal_restart', hud + 'RoundVal');
      goToLobby();
      click(lobby + modeButton);
      useView('shop');
      round(1);
      assert.equal(painted(overlay + 'ModalTitle'), null);
      checked('lobby_reopen', hud + 'RoundVal', hud + 'GoldVal');
      buy(1, 1);
      assert.equal(gold(), 7);

      goToLobby();
      click(lobby + otherButton);
      assert.equal(readText(overlay + 'ModalTitle'), '切换模式');
      click(overlay + 'BtnConfirmHit');
      useView('shop');
      round(1);
      assert.equal(gold(), 10);
      assert.equal(painted(team(1) + 'AtkVal'), null);
      assert.equal(painted(hud + 'BtnStandingsIcon') !== null, mode === 'arena');
      await capture('switch-confirmed-shop', 'New target-mode shop after confirming the switch');
      checked('lobby_switch_confirm', hud + 'RoundVal');

      const openAbandon = () => {
        click(hud + 'BtnLobbyHit');
        click(battleMenu + 'BtnMatchAbandonHit');
        assert.equal(readText(overlay + 'ModalTitle'), '放弃本局');
        assert.match(readText(overlay + 'GuideBody'), /不能继续当前对局/);
      };
      openAbandon();
      await capture('abandon-only-confirm', 'Abandon an active match without starting another');
      click(overlay + 'BtnCloseHit');
      assert.equal(gold(), 10);
      buy(1, 1);
      assert.equal(gold(), 7);
      openAbandon();
      click(overlay + 'BtnConfirmHit');
      useView('lobby');
      checkLobby(false);
      await capture('abandoned-lobby', 'Lobby after abandoning the match');
      click(lobby + otherButton);
      useView('shop');
      round(1);
      assert.equal(gold(), 10);
      assert.equal(painted(team(1) + 'AtkVal'), null);
      await capture('abandon-restarted-shop', 'Same mode restarted after abandon');
      checked('match_abandon_reopen', hud + 'RoundVal', hud + 'GoldVal');
      // Leave the finished evidence flow on the idle lobby for the exit signal check.
      openAbandon();
      click(overlay + 'BtnConfirmHit');
      useView('lobby');
      click(lobby + 'BtnExitHit');
      assert.equal(readText(overlay + 'BtnConfirmLabel'), '确认退出');
      click(overlay + 'BtnConfirmHit');
      assert.equal(countExitRequests(session), exitBefore + 1);
      checked('exit_signal');

      const forbidden = session.server.inbound().filter(e => e.name === 'AP_GameChooseMode' || /^AP_(Room|Duel)/.test(e.name));
      assert.deepEqual(forbidden, [], `${mode} must play without multiplayer transport`);
      const finalSnap = simSession.playSnapshot(session, { inspect: true });
      assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), []);
      byCanvas[canvas] = { ...semanticEvidence(), lobbyGeometry: lobbyGeometryByState };
      simSession.stopPlay(session);
    }
    modeReceipts[mode] = { ok: true, authority: mode === 'arena' ? 'local_arena' : 'local_solo_room',
      canvases: Object.keys(byCanvas), byCanvas };
  }
}

if (!friendDuel) {
  await verifySingleRootModes();
  const startSession = canvasId => startPlaySession(project, { scripts, canvasId, language: 'zh-CN' });
  report.push(...await captureShopActionStates(startSession, makeHelpers, simSession));
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  soloBlockers = verifySecondaryNavigation(startSession, makeHelpers, simSession, projection);
  report.push(...await captureMatchScenes(startSession, makeHelpers, simSession, projection));
  report.push(...await captureRoundThreeTeamTooltips(startSession, makeHelpers, simSession));
}

// === 1. Single-Player Arena on BOTH pc-16-9 (1600x900) and mobile-16-9 (1280x720) ===
for (const cfg of friendDuel ? [
  { canvasId: 'pc-16-9', tag: '1600x900' },
  { canvasId: 'mobile-16-9', tag: '1280x720' },
] : []) {
  const session = startPlaySession(project, { scripts, canvasId: cfg.canvasId, language: 'zh-CN' });
  if (buildStartupLog) {
    const { logs } = simSession.playSnapshot(session);
    assert.equal(logs.filter(log => log.text === buildStartupLog).length, 1, 'Expected one client build-identity startup log');
  }
  assert.equal(session.mountError, null, `Arena mountError (${cfg.tag}): ${session.mountError}`);
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);
  const helpers = makeHelpers(session);
  const {
    findControlOptional, findControl, screenRect, click, readText, startNamedBattle,
    auditAndCapture, assertLifeRibbon, assertFrontSignPaint, assertShopAnchor, checked, semanticEvidence,
  } = helpers;

  // Verify compile-time friendDuel UI stripping in Lobby
  assert.equal(Boolean(findControlOptional('Stage/LobbyFront/BtnDuelHit')), friendDuel,
    `Lobby BtnDuelHit must be ${friendDuel ? 'present' : 'stripped'}`);

  // Capture Lobby (clean initial state)
  report.push(await auditAndCapture(`sim-lobby-${cfg.tag}.png`, `Lobby (${cfg.tag})`));

  // TASK-68 + Baton 2: Verify Lobby -> Petpedia -> Lobby entry & clean return
  if (cfg.canvasId === 'pc-16-9') {
    click('Stage/LobbyFront/BtnCodexHit');
    assert.equal(findControl('Stage2/PetpediaFront').visible, true, 'TASK-68: Lobby BtnCodexHit must open Petpedia');
    assert.equal(findControl('Stage/OfferFront').visible, false, 'Petpedia hides OfferFront');
    assert.equal(findControl('Stage/TeamFront').visible, true, 'TASK-68: Petpedia from Lobby shows graphical detail badges');
    click('Stage2/PetpediaFront/CodexTabs/BtnCloseHit');
    assert.equal(findControl('Stage/LobbyFront').visible, true, 'TASK-68: Closing Petpedia from Lobby returns to Lobby');
    assert.equal(findControl('Stage/OfferFront').visible, false, 'TASK-68: Returning to Lobby hides OfferFront');
    assert.equal(findControl('Stage/TeamFront').visible, false, 'TASK-68: Returning to Lobby hides TeamFront');
  }

  // Verify Lobby Guide Quick-Ref Card (clean concise copy, zero 10 金币 / 1~5 号位)
  if (cfg.canvasId === 'pc-16-9') {
    click('Stage/LobbyFront/BtnGuideHit');
    assert.equal(findControl('Stage2/Overlays').visible, true, 'BtnGuideHit must open Visual Quick-Ref Card');
    assert.equal(readText('Stage2/Overlays/ModalTitle'), '玩法指引');
    const guideText = readText('Stage2/Overlays/GuideBody');
    assert.ok(!guideText.includes('10 金币'), 'Guide Quick-Ref must not hardcode 10 金币');
    assert.ok(!guideText.includes('1~5 号位'), 'Guide Quick-Ref must not use 1~5 号位 jargon');
    report.push(await auditAndCapture(`sim-guide-${cfg.tag}.png`, `Guide Quick-Ref (${cfg.tag})`));
    click('Stage2/Overlays/BtnCloseHit');
    assert.equal(findControl('Stage2/Overlays').visible, false);
  }

  // Lobby Solo Exit modal verification (WS4 tiered early-exit warning + Confirm sends one stage exit request)
  const exitBefore = countExitRequests(session);
  click('Stage/LobbyFront/BtnExitHit');
  assert.equal(findControl('Stage2/Overlays').visible, true, 'BtnExitHit must open Exit modal');
  assert.match(readText('Stage2/Overlays/ModalTitle'), /退出游戏|提前退出提示/);
  assert.match(readText('Stage2/Overlays/GuideBody'), /提前离场|千星官方退出结算/);
  assert.equal(readText('Stage2/Overlays/BtnCloseLabel'), '留在这里');
  assert.equal(findControl('Stage2/Overlays/BtnConfirmLabel').visible, true, 'Solo exit modal must show BtnConfirm');
  assert.equal(readText('Stage2/Overlays/BtnConfirmLabel'), '确认退出');
  click('Stage2/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage2/Overlays').visible, false, 'BtnCloseHit must close Solo Exit modal');
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'BtnCloseHit must keep player in Lobby');
  assert.equal(countExitRequests(session), exitBefore, 'Cancel must not send an exit request');
  click('Stage/LobbyFront/BtnExitHit');
  click('Stage2/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage2/Overlays').visible, false, 'BtnConfirmHit must close Solo Exit modal');
  assert.equal(countExitRequests(session), exitBefore + 1, 'Solo Confirm Exit must send one exit request');

  // Arena Shop: non-blocking 3-step Round-1 coach (ZERO blocking modal wall!), strictly contextual Freeze & Sell
  const arenaClickIn = session.server.inbound().length;
  click('Stage/LobbyFront/BtnArenaHit');
  assert.deepEqual(
    session.server.inbound().slice(arenaClickIn).filter(e => e.name === 'AP_GameChooseMode'),
    [],
    'Arena must start locally without transmitting AP_GameChooseMode',
  );
  assert.equal(findControl('Stage2/Overlays').visible, false, 'First Arena entry must NOT open a blocking modal wall');
  assert.equal(findControl('Stage/TopHud/RoundIcon').visible, true, 'TopHud RoundIcon (hourglass) must be visible');
  assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/, 'Arena must start at Round 1');
  checked('lobby_shop', 'Stage/TopHud/RoundVal');
  assert.match(readText('Stage/ShopFront/ToastBar'), /引导 1\/3/, 'Round-1 non-blocking coach Step 1 must appear in ToastBar');
  assert.equal(findControl('Stage/ShopFront/BtnCoachSkipLabel').visible, true, 'BtnCoachSkip must be visible during coach');
  assert.equal(findControl('Stage/ShopFront/BtnCtxActionBg').visible, false, 'BtnCtxAction must be hidden when nothing is selected');
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-shop-coach-${cfg.tag}.png`, `Shop Round-1 Coach Step 1 Idle (${cfg.tag})`));
  }
  click('Stage/OfferFront/Offer1/Hit');
  assertShopAnchor('Stage/OfferFront/Offer1/Hit');
  assert.equal(findControl('Stage/ShopFront/BtnCtxActionBg').visible, true, 'Selecting Offer1 must reveal contextual BtnCtxAction');
  assert.equal(readText('Stage/ShopFront/BtnCtxActionLabel'), '冻结', 'Selecting unfrozen Offer1 must show 冻结');
  assert.match(readText('Stage/ShopFront/ToastBar'), /引导 1\/3.*石台/, 'Selecting Offer1 in Step 1 must guide placing onto highlighted stone pad');
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-coach-step1-sel-${cfg.tag}.png`, `Coach Step 1 Selected + Near Tooltip (${cfg.tag})`));
  }
  click('Stage/TeamFront/Team1/Hit');
  // Wave 1 Novice Coach: buying pet IMMEDIATELY transitions ToastBar to Step 2 (zero 4s burial!)
  assert.match(readText('Stage/ShopFront/ToastBar'), /引导 2\/3/, 'Buying pet in Step 1 must IMMEDIATELY display Step 2 coach prompt');
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-coach-step2-${cfg.tag}.png`, `Coach Step 2 Feed Prompt (${cfg.tag})`));
  }
  for (let i = 0; i < 30; i++) simSession.stepPlay(session, 1 / 60); // let buy-glow settle to golden coach highlight
  click('Stage/OfferFront/Food1/Hit');
  assert.match(readText('Stage/ShopFront/ToastBar'), /引导 2\/3/, 'Selecting Food1 in Step 2 must keep Step 2 ally target prompt');
  {
    const team1Ctl = findControl('Stage/TeamFront/Team1');
    const tipR = assertShopAnchor('Stage/OfferFront/Food1/Hit');
    const team1R = screenRect(team1Ctl);
    assert.ok(tipR.left > team1R.right,
      `Food1 Tooltip left (${tipR.left.toFixed(1)}) must clear Team1 right (${team1R.right.toFixed(1)})`);
  }
  if (cfg.canvasId === 'pc-16-9') {
    assert.equal(findControl('Stage/BattleFront').visible, true, 'R5: Selecting targeted Food1 must enable BattleFront shop_aim');
    assert.equal(findControl('Stage/BattleFront/SkillGlow1').visible, true, 'R5: Valid ally Team1 must show crosshair reticle');
    assert.equal(findControl('Stage/BattleFront/SkillGlow1').imageId, 106026, 'R5: Crosshair reticle must use IMG.reticle (106026)');
    report.push(await auditAndCapture(`sim-coach-step2-sel-${cfg.tag}.png`, `Coach Step 2 Selected + Clear Team1 (${cfg.tag})`));

    // Wave 2 R5: Mid-drag targeted Food1 locked onto Team1 -> curved dark circular-dot arc + dark crosshair while food stays on pad!
    const f1Rect = screenRect(findControl('Stage/OfferFront/Food1/Hit'));
    const t1Rect = screenRect(findControl('Stage/TeamFront/Team1/Hit'));
    simSession.injectPlayPointer(session, 'down', f1Rect.cx, f1Rect.cy);
    simSession.injectPlayPointer(session, 'move', f1Rect.cx - 24, f1Rect.cy + 40);
    simSession.injectPlayPointer(session, 'move', t1Rect.cx, t1Rect.cy);
    simSession.stepPlay(session, 1 / 60);
    assert.equal(findControl('Stage/BattleFront').visible, true, 'R5: Mid-drag targeted food must keep BattleFront shop_aim active');
    assert.equal(findControl('Stage2/ShopDetail').visible, false, 'Dragging must hide the independent subject portrait');
    assert.equal(findControl('Stage/BattleFront/SkillGlow1').imageId, 106026, 'R5: Locked reticle must be 106026');
    assert.equal(findControl('Stage/BattleFront/ProjCore').visible, true, 'R5: Mid-drag arc dots must be visible');
    assert.equal(findControl('Stage/BattleFront/ProjCore').imageId, 100002, 'R5: Arc dots must use IMG.circle (100002)');
    assert.equal(findControl('Stage/BattleFront/ProjCore').imageColor >>> 0, 0xFF1E1814, 'R5: Locked arc dots must turn solid dark (#1E1814)');
    assert.equal(findControl('Stage/BattleFront/SkillGlow1').imageColor >>> 0, 0xFF1E1814, 'R5: Locked crosshair must turn solid dark (#1E1814)');
    report.push(await auditAndCapture(`sim-shop-food-aim-${cfg.tag}.png`, `Shop Food Aim Lock-On (${cfg.tag})`));
    // Release in open space to verify 100% drag-cancel teardown, then re-select Food1 for step 2 click-feed
    simSession.injectPlayPointer(session, 'move', f1Rect.cx, f1Rect.cy - 120);
    simSession.injectPlayPointer(session, 'up', f1Rect.cx, f1Rect.cy - 120);
    simSession.stepPlay(session, 1 / 60);
    assert.equal(findControl('Stage/BattleFront').visible, false, 'R5: Drag cancel must tear down BattleFront aim pool completely');
    click('Stage/OfferFront/Food1/Hit');
  }
  click('Stage/TeamFront/Team1/Hit');
  assert.match(readText('Stage/ShopFront/ToastBar'), /引导 3\/3/, 'Feeding pet in Step 2 must IMMEDIATELY display Step 3 battle prompt');
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-coach-step3-${cfg.tag}.png`, `Coach Step 3 Battle Highlight (${cfg.tag})`));
  }
  click('Stage/OfferFront/Offer2/Hit');
  click('Stage/TeamFront/Team2/Hit');
  click('Stage/ShopFront/BtnRerollHit');
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/ShopFront/BtnCtxActionHit');
  // R4 Freeze fidelity: frozen Offer1 encased in 105020 3D ice cube
  assert.equal(findControl('Stage/OfferFront/Offer1/FreezeIcon').visible, true, 'Freezing Offer1 must show 3D ice cube');
  assert.equal(findControl('Stage/OfferFront/Offer1/FreezeIcon').imageId, 105020, 'Frozen pet must use 105020 3D ice cube');
  for (let i = 0; i < 24; i++) simSession.stepPlay(session, 1 / 60);
  click('Stage/OfferFront/Offer2/Hit');
  assertLifeRibbon(true);
  assertFrontSignPaint('战斗');
  report.push(await auditAndCapture(`sim-shop-${cfg.tag}.png`, `Shop Arena (${cfg.tag})`));
  if (cfg.canvasId === 'pc-16-9') {
    // Freeze Offer3 (Pigeon, derived-food generator) so Round 2 has Pigeon available to buy onto team
    click('Stage/OfferFront/Offer3/Hit');
    click('Stage/ShopFront/BtnCtxActionHit');
  }

  // Arena Battle with five playback keys and the real Arena HUD.
  const arenaName = await startNamedBattle('arena');
  assert.equal(readText('Stage/BattleFront/PlayerTag').trim(), arenaName);
  assert.equal(readText('Stage/TopHud/WinsVal'), '0/10');
  assert.equal(findControl('Stage/BattleFront/EnemyHeartIcon').visible, false, 'Arena must NOT fabricate enemy lives');
  assert.equal(findControl('Stage/BattleFront/EnemyWinIcon').visible, false, 'Arena must NOT fabricate enemy wins');
  assert.equal(findControl('Stage/BattleFront/EnemyRoundIcon').visible, true, 'Arena enemy HUD shows round');
  assert.match(readText('Stage/BattleFront/EventText'), /引导 3\/3/, 'Round-1 battle must display battle coach watch hint');
  const playbackKeys = [
    ['BtnPrev', -232, 100104, '后退'],
    ['BtnPause', -116, 101019, '暂停'],
    ['BtnNext', 0, 100174, '自动开'],
    ['BtnSpeed', 116, 101017, '1x 速'],
    ['BtnSkip', 232, 101045, '跳过'],
  ];
  const { paint: playbackPaint } = simSession.playSnapshot(session, { paint: true });
  for (const [key, x, imageId, caption] of playbackKeys) {
    const front = `Stage/BattleFront/${key}`;
    const hit = findControl(front + 'Hit');
    const label = findControl(front + 'Label');
    const icon = findControl(front + 'Icon');
    assert.deepEqual(hit.GetAnchoredPosition(), [x, 303], `${key} must keep its 36px spacing and original hit center`);
    assert.deepEqual(hit.GetSizeDelta(), [80, 78]);
    assert.deepEqual(label.GetAnchoredPosition(), [x, 321], `${key} caption must sit above the icon`);
    assert.equal(readText(front + 'Label'), caption);
    assert.equal(label.fontSize, 13);
    assert.deepEqual(icon.GetAnchoredPosition(), [x, 291]);
    assert.deepEqual(icon.GetSizeDelta(), [24, 24]);
    assert.equal(icon.imageId, imageId);
    const paintedLabel = playbackPaint.find(item => item.id === label.Id);
    assert.ok(paintedLabel?.textLayout?.fits, `${key} caption must paint and fit`);
    assert.ok(playbackPaint.some(item => item.id === icon.Id), `${key} icon must paint`);
  }
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-battle-arena-${cfg.tag}.png`, `Battle Arena Both-Sides HUD & Coach (${cfg.tag})`));
  }
  click('Stage/BattleFront/BtnSpeedHit');
  assert.equal(readText('Stage/BattleFront/BtnSpeedLabel'), '2x 速');
  click('Stage/BattleFront/BtnPauseHit');
  assert.equal(findControl('Stage/BattleFront/BtnPauseIcon').imageId, 101018, 'Pausing battle must swap BtnPauseIcon to Play (101018)');
  click('Stage/BattleFront/BtnSpeedHit');
  assert.equal(readText('Stage/BattleFront/BtnSpeedLabel'), '3x 速');
  click('Stage/BattleFront/BtnSpeedHit');
  assert.equal(readText('Stage/BattleFront/BtnSpeedLabel'), '1x 速');
  assert.equal(readText('Stage/BattleFront/BtnNextLabel'), '自动开');
  click('Stage/BattleFront/BtnNextHit');
  assert.equal(readText('Stage/BattleFront/BtnNextLabel'), '手动步');
  assert.equal(findControl('Stage/BattleFront/BtnNextIcon').imageId, 100181, 'Manual playback must show a plain triangle');
  assert.equal(findControl('Stage/BattleFront/BtnSkipIcon').imageId, 101045, 'Skip must keep its terminal-bar symbol');
  checked('battle_playback', 'Stage/BattleFront/BtnNextLabel');

  const battleMenu = 'Stage2/BattleMenu';
  click('Stage/TopHud/BtnLobbyHit');
  const { paint: menuPaint } = simSession.playSnapshot(session, { paint: true });
  const panel = findControl(battleMenu + '/MenuBg');
  assert.equal(panel.imageColor >>> 0, 0xFFFFF8E8, 'Battle menu must show the cream panel');
  assert.ok(menuPaint.some(item => item.id === panel.Id), 'Battle menu panel must paint');
  for (const [key, imageId, caption] of [
    ['BtnBattleReplay', 100127, '重播战斗'],
    ['BtnBattleLobby', 102025, '返回大厅'],
  ]) {
    const icon = findControl(`${battleMenu}/${key}Icon`);
    assert.equal(icon.imageId, imageId);
    assert.equal(readText(`${battleMenu}/${key}Label`), caption);
    assert.ok(menuPaint.some(item => item.id === icon.Id), `${key} icon must paint`);
  }
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-battle-menu-${cfg.tag}.png`, `Battle Menu (${cfg.tag})`));
  }
  click(battleMenu + '/BtnBattleLobbyHit');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '返回大厅');
  assert.equal(findControl(battleMenu).visible, false, 'The confirmation must replace the battle menu');
  click('Stage2/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage2/Overlays').visible, false);
  assert.equal(readText('Stage/BattleFront/BtnNextLabel'), '手动步', 'Cancel must restore manual playback');
  assert.equal(findControl('Stage/BattleFront/BtnPauseIcon').imageId, 101018, 'Cancel must preserve a paused fight');
  click('Stage/BattleFront/BtnNextHit');
  assert.equal(readText('Stage/BattleFront/BtnNextLabel'), '自动开');
  assert.equal(findControl('Stage/BattleFront/BtnNextIcon').imageId, 100174, 'Autoplay must restore the repeat symbol');
  click('Stage/TopHud/BtnLobbyHit');
  click(battleMenu + '/BtnBattleReplayHit');
  assert.equal(findControl(battleMenu).visible, false, 'Replay must dismiss its menu');
  assert.equal(findControl('Stage/BattleFront').visible, true, 'Replay must keep the real battle open');
  assert.equal(findControl('Stage/BattleFront/BtnPauseIcon').imageId, 101019, 'Replay must restart playback');
  click('Stage/BattleFront/BtnSkipHit');
  assert.match(readText('Stage2/SettlementFront/ModeBadge'), /单人竞技场/);
  assert.equal(readText('Stage/Summary'), '第 1 轮');
  checked('settle', 'Stage2/SettlementFront/ModeBadge');
  assertFrontSignPaint();

  // Mid-settlement SettlementFront/BtnToLobbyHit -> unified 返回大厅 confirm modal -> Continue resumes Settlement
  click('Stage2/SettlementFront/BtnToLobbyHit');
  assert.equal(findControl('Stage2/Overlays').visible, true, 'Settlement BtnToLobbyHit must open unified 返回大厅 confirm modal');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '返回大厅');
  assert.equal(readText('Stage2/Overlays/BtnCloseLabel'), '继续游玩');
  click('Stage2/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage2/Overlays').visible, false, 'BtnCloseHit must dismiss Settlement confirm modal');
  assert.equal(findControl('Stage2/SettlementFront').visible, true, 'Dismissing Settlement confirm must stay on Settlement');
  click('Stage2/SettlementFront/BtnToLobbyHit');
  click('Stage2/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'Settlement BtnConfirmHit must return to Lobby');
  const continueRim = findControl('Stage/LobbyFront/BtnContinueRim');
  assert.equal(continueRim.active, true, 'Resumable lobby must reactivate the Continue rim');
  const { paint: resumedLobbyPaint } = simSession.playSnapshot(session, { paint: true });
  assert.ok(resumedLobbyPaint.some(item => item.id === continueRim.Id), 'Continue rim must actually paint');
  const continueShine = findControl('Stage/LobbyFront/BtnArenaShine');
  assert.equal(continueShine.imageColor >>> 0, 0xFFFFAA4C);
  assert.deepEqual(continueShine.GetAnchoredPosition(), [-74, -12]);
  assert.ok(resumedLobbyPaint.findIndex(item => item.id === continueShine.Id)
    > resumedLobbyPaint.findIndex(item => item.id === findControl('Stage/LobbyFront/BtnContinueBg').Id), 'Continue shine must paint above its face');
  assertLifeRibbon();
  assertFrontSignPaint();
  click('Stage/LobbyFront/BtnContinueHit');
  assert.equal(findControl('Stage2/SettlementFront').visible, true, 'Continue must resume Settlement');

  click('Stage2/SettlementFront/BtnNextRoundHit');
  assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Arena must advance to Round 2');
  checked('next_round', 'Stage/TopHud/RoundVal');
  assertLifeRibbon(true);
  assertFrontSignPaint('战斗');

  // In-match TopHud/BtnLobbyHit -> Pause Confirmation modal -> Active-Run Lobby Hierarchy -> Continue resumes Round 2
  click('Stage/TopHud/BtnLobbyHit');
  assert.equal(findControl('Stage2/Overlays').visible, true, 'BtnLobbyHit must open Pause Confirmation modal');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '返回大厅');
  assert.equal(findControl('Stage/ShopFront').visible, true, 'ShopFront must stay visible while Pause Confirmation is open');
  click('Stage2/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage2/Overlays').visible, false, 'BtnCloseHit must dismiss Pause Confirmation');
  assert.equal(findControl('Stage/ShopFront').visible, true, 'Dismissing Pause Confirmation must keep player in shop');
  click('Stage/TopHud/BtnLobbyHit');
  click('Stage2/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'BtnConfirmHit must return to Lobby');
  assert.equal(findControl('Stage/LobbyFront/BtnContinueBg').visible, true, 'BtnContinue must be visible in Lobby');
  assert.match(readText('Stage/LobbyFront/BtnContinueLabel'), /继续对局（单人竞技场 第 2 轮）/);
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-lobby-active-${cfg.tag}.png`, `Lobby Active Run (${cfg.tag})`));
  }
  click('Stage/LobbyFront/BtnContinueHit');
  assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Continue must resume Round 2');

  if (cfg.canvasId === 'pc-16-9') {
    let pigeonOfferIdx = null;
    for (let oi = 1; oi <= 5; oi++) {
      const card = findControl(`Stage/OfferFront/Offer${oi}`);
      if (card.visible) {
        click(`Stage/OfferFront/Offer${oi}/Hit`);
        if (readText('Stage/ShopFront/Tooltip/Header').startsWith('鸽子')) {
          pigeonOfferIdx = oi;
          break;
        }
      }
    }
    assert.ok(pigeonOfferIdx !== null, 'Frozen 鸽子 must carry over into Round 2 shop');
    click('Stage/TeamFront/Team3/Hit');
    for (let i = 0; i < 24; i++) simSession.stepPlay(session, 1 / 60);
    click('Stage/TeamFront/Team3/Hit');
    assertShopAnchor('Stage/TeamFront/Team3/Hit');
    assert.equal(findControl('Stage/ShopFront/BtnCtxActionBg').visible, true, 'Selected team pet must reveal unified BtnCtxAction');
    assert.match(readText('Stage/ShopFront/BtnCtxActionLabel'), /出售 \+1/, 'Selected team pet must activate red 出售 +1');
    assert.equal(findControl('Stage/ShopFront/BtnSellCoin').visible, true, 'BtnSellCoin must be visible when team pet selected');
    assert.match(readText('Stage/ShopFront/Tooltip/TipTierVal'), /^★\d\s+Lv\d$/, 'Tooltip shows the subject tier and live level');
    assert.equal(findControl('Stage/ShopFront/Tooltip/TipCoinIcon').visible, true, 'Team detail must show the sale coin');
    assert.equal(readText('Stage/ShopFront/Tooltip/TipCoinVal'), '售价 +1 金', 'Team detail must show the live sell value');
    assert.equal(findControl('Stage2/ShopDetail').visible, true, 'Team detail must show its own subject portrait');
    assert.equal(findControl('Stage2/ShopDetail/AtkFace').imageId, 110018, 'Subject shows the standard attack face');
    assert.equal(findControl('Stage2/ShopDetail/HpFace').imageId, 103102, 'Subject shows the standard health face');
    assert.equal(findControl('Stage/ShopFront/Tooltip/PreviewPortrait').visible, true, 'The related portrait holder renders alongside the subject');
    // R1 Graphical entity preview: Pigeon shows Bread Crumbs card instead of prose "注：面包屑"
    assert.equal(findControl('Stage/ShopFront/Tooltip/PreviewName').visible, true, 'R1: Pigeon tooltip must display the related heading');
    assert.match(readText('Stage/ShopFront/Tooltip/PreviewName'), /面包屑/, 'R1: Pigeon preview card must show 面包屑');
    assert.doesNotMatch(readText('Stage/ShopFront/Tooltip/Body'), /注：/, 'R1: Body must not duplicate 注： prose when graphical preview is shown');
    const [header, tier, price, ability, relatedName, relatedDesc] = ['Header', 'TipTierVal', 'TipCoinVal', 'Body', 'PreviewName', 'PreviewDesc']
      .map(node => screenRect(findControl(`Stage/ShopFront/Tooltip/${node}`)));
    for (const [upper, lower] of [[header, ability], [tier, ability], [price, ability], [ability, relatedName], [relatedName, relatedDesc]]) {
      assert.ok(upper.bottom - lower.top >= 0.5,
        `Shop detail text rows must be separated (${upper.bottom.toFixed(2)} vs ${lower.top.toFixed(2)})`);
    }
    report.push(await auditAndCapture(`sim-shop-tooltip-${cfg.tag}.png`, `Shop Active Sell & Graphical Preview Tooltip (${cfg.tag})`));
  }

  // Settings 2-layer overlay: Primary (1x/2x/3x + 更多设置) -> More (3-state Audio + reduce_flash + AP_AudioBgm)
  click('Stage/TopHud/BtnSettingsHit');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '设置');
  assert.equal(readText('Stage2/Overlays/SettingsBody/ToggleSoundLabel'), '1x');
  assert.equal(readText('Stage2/Overlays/SettingsBody/ToggleShakeLabel'), '2x');
  assert.equal(readText('Stage2/Overlays/SettingsBody/ToggleSpeedLabel'), '3x');
  assert.match(readText('Stage2/Overlays/SettingsBody/ToggleExtraLabel'), /更多设置/);
  click('Stage2/Overlays/SettingsBody/ToggleExtraHit');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '更多设置');
  checked('settings', 'Stage2/Overlays/ModalTitle', 'Stage2/Overlays/SettingsBody/ToggleFlashLabel');
  assert.match(readText('Stage2/Overlays/SettingsBody/ToggleSoundLabel'), /全开（音乐\+音效）/);
  assert.equal(readText('Stage2/Overlays/SettingsBody/ToggleFlashLabel'), '护眼弱闪：关闭');
  click('Stage2/Overlays/SettingsBody/ToggleFlashHit');
  assert.equal(readText('Stage2/Overlays/SettingsBody/ToggleFlashLabel'), '护眼弱闪：开启');
  click('Stage2/Overlays/SettingsBody/ToggleFlashHit');
  assert.equal(readText('Stage2/Overlays/SettingsBody/ToggleFlashLabel'), '护眼弱闪：关闭');
  const bgmBefore = session.server.inbound().filter(e => e.name === 'AP_AudioBgm').length;
  click('Stage2/Overlays/SettingsBody/ToggleSoundHit');
  assert.match(readText('Stage2/Overlays/SettingsBody/ToggleSoundLabel'), /仅音效（关音乐）/);
  click('Stage2/Overlays/SettingsBody/ToggleSoundHit');
  assert.match(readText('Stage2/Overlays/SettingsBody/ToggleSoundLabel'), /静音/);
  click('Stage2/Overlays/SettingsBody/ToggleSoundHit');
  assert.match(readText('Stage2/Overlays/SettingsBody/ToggleSoundLabel'), /全开（音乐\+音效）/);
  const bgmSignals = session.server.inbound().filter(e => e.name === 'AP_AudioBgm').slice(bgmBefore);
  assert.deepEqual(bgmSignals.map(e => e.values[0]), [false, false, true], '3-state audio cycle must emit AP_AudioBgm(false, false, true)');
  if (cfg.canvasId === 'pc-16-9') {
    assert.equal(readText('Stage2/Overlays/BtnCloseLabel'), '×', 'Settings modal must show the close symbol');
    assert.equal(findControl('Stage2/Overlays/Scrim').visible, true, 'R8: Settings must show dark Overlays/Scrim');
    assert.equal(findControl('Stage2/Overlays/ScrimHit').active, true, 'R8: Settings must activate Overlays/ScrimHit');
    report.push(await auditAndCapture(`sim-overlays-${cfg.tag}.png`, `Settings Overlay (${cfg.tag})`));
  }
  // Wave 2 R8: clicking Overlays/ScrimHit outside ModalPaper dismisses Settings cleanly and restores Shop interactivity!
  {
    const scrimR = screenRect(findControl('Stage2/Overlays/ScrimHit'));
    const outX = scrimR.left + 40;
    const outY = scrimR.cy;
    const hitScrim = simSession.hitPlayControl(session, outX, outY);
    assert.equal(hitScrim?.Id, findControl('Stage2/Overlays/ScrimHit').Id, 'Outer scrim click must hit Overlays/ScrimHit');
    simSession.injectPlayPointer(session, 'down', outX, outY);
    simSession.injectPlayPointer(session, 'up', outX, outY);
    simSession.stepPlay(session, 1 / 60);
    assert.equal(findControl('Stage2/Overlays').visible, false, 'R8: Clicking Overlays/ScrimHit outside ModalPaper must dismiss Settings');
    assert.equal(findControl('Stage/ShopFront').visible, true, 'R8: Dismissing Settings via ScrimHit must restore Shop');
  }

  // 106-entry Petpedia on both resolutions, including Cricket's separate Zombie Cricket preview.
  click('Stage/TopHud/BtnCodexHit');
  assert.equal(findControl('Stage2/ShopDetail').visible, false, 'Petpedia must release the shop subject');
  assert.equal(readText('Stage2/PetpediaFront/CodexTabs/Heading'), '乌龟包图鉴', 'Petpedia heading must be 乌龟包图鉴');
  assert.equal(readText('Stage2/PetpediaFront/CodexTabs/BtnCloseLabel'), '返回', 'Petpedia close CTA must be 返回');
  click('Stage2/PetpediaFront/CodexGrid/CardHit3');
  assert.match(readText('Stage2/PetpediaFront/CodexGrid/DetailTierVal'), /^★\d$/, 'Petpedia DetailTierVal must show ★N');
  assert.equal(findControl('Stage2/PetpediaFront/CodexGrid/DetailCoinIcon').visible, true, 'Petpedia DetailCoinIcon must be visible');
  assert.match(readText('Stage2/PetpediaFront/CodexGrid/DetailCoinVal'), /^\d+$/, 'Petpedia DetailCoinVal must show cost');
  assert.equal(findControl('Stage/OfferFront').visible, false, 'Petpedia hides OfferFront');
  assert.equal(findControl('Stage/TeamFront').visible, true, 'TASK-68: Petpedia selected Pet must show TeamFront/Team1 detail badges');
  for (let i = 1; i <= 8; i++) {
    const lbl = readText(`Stage2/PetpediaFront/CodexGrid/CardLabel${i}`);
    assert.ok(lbl && !lbl.includes('攻') && !lbl.includes('命'), `TASK-68: CardLabel${i} must not contain 攻/命 text (got ${lbl})`);
  }
  const rowPips = row => (readText(`Stage2/PetpediaFront/CodexGrid/RowHead${row}`).match(/●/gu) || []).length;
  assert.equal(rowPips(1), 1);
  assert.equal(rowPips(2), 1);
  assert.equal(findControl('Stage2/PetpediaFront/CodexGrid/RowHead3').visible, false);
  assert.equal(findControl('Stage/TeamFront/Team1/AtkFace').imageId, 110018, 'TASK-68: Detail AtkFace must use 110018 fist');
  assert.equal(findControl('Stage/TeamFront/Team1/HpFace').imageId, 103102, 'TASK-68: Detail HpFace must use 103102 heart');
  assert.equal(findControl('Stage/TeamFront/Team1/Hit').active, false, 'TASK-68: Detail Team1/Hit must be inactive in Petpedia');
  assert.ok(!readText('Stage2/PetpediaFront/CodexGrid/DetailStats').includes('攻') && !readText('Stage2/PetpediaFront/CodexGrid/DetailStats').includes('命'),
    'TASK-68: Petpedia DetailStats must not show 攻/命 prose');
  assert.equal(readText('Stage2/PetpediaFront/CodexGrid/DetailHeader'), '蟋蟀', 'Third catalog tile keeps its click identity');
  checked('petpedia', 'Stage2/PetpediaFront/CodexTabs/Heading', 'Stage2/PetpediaFront/CodexGrid/DetailHeader');
  {
    assert.equal(readText('Stage/TeamFront/Team1/AtkVal'), '1', 'TASK-68: Cricket detail AtkVal = 1');
    assert.equal(readText('Stage/TeamFront/Team1/HpVal'), '3', 'TASK-68: Cricket detail HpVal = 3');
    assert.equal(findControl('Stage/ShopFront/Tooltip/PreviewBg').visible, true, 'R1: Petpedia Cricket must show 44L Zombie Cricket preview');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewName'), '僵尸蟋蟀', 'R1: Petpedia Cricket preview must show 僵尸蟋蟀');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewAtkVal'), '1', 'TASK-68: Preview Zombie Cricket AtkVal stays isolated');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewHpVal'), '1', 'TASK-68: Preview Zombie Cricket HpVal stays isolated');
    const level1 = readText('Stage2/PetpediaFront/CodexGrid/DetailSkills');
    click('Stage2/PetpediaFront/CodexGrid/Lv2Hit');
    assert.notEqual(readText('Stage2/PetpediaFront/CodexGrid/DetailSkills'), level1);
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewAtkVal'), '2');
    click('Stage2/PetpediaFront/CodexGrid/Lv3Hit');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewAtkVal'), '3');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewHpVal'), '3');
    assert.equal(readText('Stage/TeamFront/Team1/AtkVal'), '1', 'Level preview preserves the subject stats');
    report.push(await auditAndCapture(`sim-petpedia-level3-${cfg.tag}.png`, `Petpedia Cricket Level 3 (${cfg.tag})`));
    click('Stage2/PetpediaFront/CodexGrid/Lv1Hit');
    assert.equal(readText('Stage2/PetpediaFront/CodexGrid/DetailSkills'), level1);
  }
  report.push(await auditAndCapture(`sim-petpedia-${cfg.tag}.png`, `Petpedia (${cfg.tag})`));
  if (cfg.canvasId === 'pc-16-9') {
    click('Stage2/PetpediaFront/CodexTabs/TierDie1Hit');
    assert.match(readText('Stage2/PetpediaFront/CodexTabs/CountBadge'), /★1/);
    click('Stage2/PetpediaFront/CodexTabs/TierDie1Hit'); // toggle off back to all tiers
    // Verify 5 categories + pagination + tier=0 non-tier perks + zero fake stats on Foods & Perks
    click('Stage2/PetpediaFront/CodexTabs/TabRareHit');
    assert.equal(findControl('Stage2/PetpediaFront/CodexGrid/CardLabel1').visible, true, 'Rare sloth card 1 visible');
    assert.equal(findControl('Stage2/PetpediaFront/CodexGrid/CardLabel2').visible, false, 'Rare empty slot 2 hidden');
    click('Stage2/PetpediaFront/CodexTabs/TabTokensHit');
    assert.equal(findControl('Stage2/PetpediaFront/CodexGrid/CardLabel7').visible, true, 'Tokens 7th card visible on page 1');
    assert.equal(findControl('Stage2/PetpediaFront/CodexGrid/CardLabel8').visible, false, 'Tokens empty slot 8 hidden');
    click('Stage2/PetpediaFront/CodexTabs/TabFoodsHit');
    assert.equal(findControl('Stage/OfferFront').visible, false, 'TASK-68: Foods must hide OfferFront stat badges');
    assert.equal(findControl('Stage/TeamFront').visible, false, 'TASK-68: Foods must hide TeamFront detail badges');
    report.push(await auditAndCapture(`sim-petpedia-foods-page1-${cfg.tag}.png`, `Petpedia Foods Long Names (${cfg.tag})`));
    click('Stage2/PetpediaFront/CodexGrid/BtnNextPageHit');
    assert.match(readText('Stage2/PetpediaFront/CodexGrid/PageInfo'), /第 2 \/ 4 页/);
    assert.deepEqual([1, 2, 3].map(rowPips), [1, 2, 3]);
    report.push(await auditAndCapture(`sim-petpedia-foods-${cfg.tag}.png`, `Petpedia Foods (${cfg.tag})`));
    click('Stage2/PetpediaFront/CodexGrid/BtnNextPageHit');
    assert.deepEqual([1, 2, 3, 4].map(rowPips), [3, 4, 5, 6]);
    report.push(await auditAndCapture(`sim-petpedia-foods-page3-${cfg.tag}.png`, `Petpedia Foods Tier Rows (${cfg.tag})`));
    click('Stage2/PetpediaFront/CodexTabs/TabPerksHit');
    assert.equal(findControl('Stage/OfferFront').visible, false, 'TASK-68: Perks must hide OfferFront stat badges');
    assert.equal(findControl('Stage/TeamFront').visible, false, 'TASK-68: Perks must hide TeamFront detail badges');
    click('Stage2/PetpediaFront/CodexTabs/TierDie0Hit');
    assert.match(readText('Stage2/PetpediaFront/CodexTabs/CountBadge'), /非阶位/);
    assert.equal(readText('Stage2/PetpediaFront/CodexGrid/RowHead1'), '非阶位');
    assert.equal(findControl('Stage2/PetpediaFront/CodexGrid/Lv3Hit').active, false);
  }
  click('Stage2/PetpediaFront/CodexTabs/BtnCloseHit');
  // P0-1, P0-2 & TASK-68 regression: Shop -> Petpedia -> Shop restores ShopFront, TeamPad1..5, Team1..5 & Offer1..5!
  assert.equal(findControl('Stage/ShopFront').visible, true, 'Closing Petpedia must return to ShopFront');
  assert.equal(findControl('Stage/TeamFront').visible, true, 'TASK-68: Closing Petpedia restores TeamFront in Shop');
  assert.equal(findControl('Stage/TeamFront/Team1/Hit').active, true, 'TASK-68: Closing Petpedia restores Team1/Hit active in Shop');
  for (const name of ['BtnRerollCoin', 'BtnSellCoin', 'BtnFoodNextLabel']) {
    const ctrl = findControl(`Stage/ShopFront/${name}`);
    assert.equal(ctrl.active, true, `P0-1 regression: Stage/ShopFront/${name} must stay active=true after Petpedia preview`);
  }
  for (const name of ['ToastRim', 'ToastBg', 'ToastBar']) {
    const ctrl = findControl(`Stage/ShopFront/${name}`);
    assert.equal(ctrl.active, ctrl.visible, `P0-1 regression: ${name} must follow the restored dock state`);
  }
  for (let i = 1; i <= 5; i++) {
    const pad = findControl(`Stage/UnitBases/TeamPad${i}`);
    assert.equal(pad.imageId, 100002, `P0-2 regression: Stage/UnitBases/TeamPad${i} must restore to circle (100002) after Petpedia`);
  }

  // Verify subsequent Arena entry stays clean (no blocking modal, completed coach stays off)
  click('Stage/TopHud/BtnLobbyHit');
  click('Stage2/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/LobbyFront').visible, true);
  click('Stage/LobbyFront/BtnArenaHit');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '放弃本局');
  click('Stage2/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage2/Overlays').visible, false, 'Subsequent Arena entry must NOT open any modal');
  assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/, 'Abandon must start a fresh Arena run');
  assertLifeRibbon(true);
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  await startNamedBattle('arena');
  const { paint: freshBattlePaint } = simSession.playSnapshot(session, { paint: true });
  for (let i = 1; i <= 5; i++) {
    const heart = findControl(`Stage/Heart${i}`);
    assert.ok(freshBattlePaint.some(item => item.id === heart.Id), `Fresh Arena battle must paint heart ${i}`);
  }
  // Wave 2 R6: Routine battle keeps EventText empty and restores all five playback icons.
  for (const [key, , expectedId] of playbackKeys) {
    const icon = findControl(`Stage/BattleFront/${key}Icon`);
    assert.equal(icon.imageId, expectedId, `R5 restore: ${key} must use its playback icon`);
    assert.ok(freshBattlePaint.some(item => item.id === icon.Id), `R5 restore: ${key} icon must paint`);
  }
  let capturedNoLog = false;
  for (let f = 0; f < 180; f++) {
    simSession.stepPlay(session, 1 / 60);
    if (findControl('Stage/BattleFront').visible) {
      assert.equal(findControl('Stage/BattleFront/EventText').visible, false, 'R6: Non-coach battle EventText must stay hidden during routine combat');
      assert.equal(readText('Stage/BattleFront/EventText'), '', 'R6: Non-coach battle EventText must stay empty during routine combat');
      const snap = simSession.playSnapshot(session, { paint: true });
      if (snap.paint.some(p => p.name === 'ImpactOuter' || p.name === 'Pop1' || p.name === 'Pop2')) {
        capturedNoLog = true;
        break;
      }
    }
  }
  assert.ok(capturedNoLog, `R6: Non-coach battle (${cfg.tag}) did not render impact/popup VFX within 180 frames`);
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-battle-nolog-${cfg.tag}.png`, `Battle Non-Coach De-Logged (${cfg.tag})`));
  }

  playMatchToTerminal(helpers, 'arena', false);
  arenaByCanvas[cfg.tag] = semanticEvidence();
  const finalSnap = simSession.playSnapshot(session, { inspect: true, paint: false });
  assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), [], `Arena errors (${cfg.tag})`);
  simSession.stopPlay(session);
}

if (friendDuel) modeReceipts.arena = {
  ok: true,
  authority: 'local_arena',
  canvases: ['1600x900', '1280x720'],
  byCanvas: arenaByCanvas,
  nonBlockingCoachVerified: true,
  contextualSellFreezeVerified: true,
  activeRunLobbyHierarchyVerified: true,
  reduceFlashToggleVerified: true,
  playbackControlsVerified: ['five_keys', 'speed_1x_2x_3x', 'pause', 'step_next', 'repeat', 'skip'],
  battleMenuVerified: ['cream_panel', 'replay', 'return_lobby_cancel_preserves_pause_and_manual'],
  advancedToRound: 2,
  pauseLobbyConfirmVerified: true,
  settlementLobbyConfirmVerified: true,
  exitGuideModalVerified: true,
  exitStageSignalVerified: true,
  continueMatchVerified: true,
  graphicalTierCoinHourglassVerified: true,
  petpedia106Verified: true,
  settingsOverlayVerified: true,
  threeStateAudioAndBgmSignalVerified: true,
};

// === 2. Local 1+7 AI 8-Seat Battle Royale (`solo_room`) on BOTH 1600x900 & 1280x720 (ALL builds) ===
let soloRoomClashFrames = 0;
for (const cfg of friendDuel ? [
  { canvasId: 'pc-16-9', tag: '1600x900', fullVerify: true },
  { canvasId: 'mobile-16-9', tag: '1280x720', fullVerify: false },
] : []) {
  const session = startPlaySession(project, { scripts, canvasId: cfg.canvasId, language: 'zh-CN' });
  assert.equal(session.mountError, null, `solo_room mountError (${cfg.tag}): ${session.mountError}`);
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);
  const helpers = makeHelpers(session);
  const {
    findControl, screenRect, click, readText, startNamedBattle,
    auditAndCapture, assertLifeRibbon, checked, semanticEvidence,
  } = helpers;

  // Clicking BtnRoomHit starts local 1+7 AI solo_room IMMEDIATELY without ANY multiplayer signals!
  const beforeRoomClick = session.server.inbound().length;
  click('Stage/LobbyFront/BtnRoomHit');
  const afterRoomSignals = session.server.inbound().slice(beforeRoomClick);
  assert.deepEqual(
    afterRoomSignals.filter(e => e.name === 'AP_GameChooseMode' || /^AP_(?:Room|Duel)/.test(e.name)),
    [],
    `solo_room must start locally with zero multiplayer signals (${cfg.tag})`,
  );

  // First-entry solo_room opens straight into Shop with non-blocking Round-1 coach (ZERO blocking modal wall!)
  assert.equal(findControl('Stage2/Overlays').visible, false, 'First solo_room entry must NOT open a blocking modal wall');

  // Verify 5-life ribbon, Round 1, and 8-seat graphical live Standings icon button
  assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/, 'solo_room must start at Round 1');
  checked('lobby_shop', 'Stage/TopHud/RoundVal');
  assert.equal(findControl('Stage/TopHud/BtnStandingsBg').visible, true, 'BtnStandingsBg must be visible');
  assert.equal(findControl('Stage/TopHud/BtnStandingsIcon').visible, true, 'standings must show its people icon');
  assertLifeRibbon(true);

  // Verify 8-seat graphical Standings drawer opens cleanly with all 8 structured rows (#1..#8) and ZERO X命X胜 log text
  {
    click('Stage/TopHud/BtnStandingsHit');
    assert.match(readText('Stage2/Overlays/ModalTitle'), /八席房实时排行|实时榜单/);
    assert.equal(readText('Stage2/Overlays/NamePreviewText'), '存活 8/8');
    const selfName = findControl('Stage2/StandingsTable/Row1Text');
    const selfBadge = findControl('Stage2/Overlays/GuideBody');
    const selfPlate = findControl('Stage2/Overlays/OverlayPlate1');
    assert.equal(readText('Stage2/StandingsTable/Row1Text'), '我');
    assert.equal(readText('Stage2/Overlays/GuideBody').trim(), '我方');
    assert.equal(selfPlate.imageColor >>> 0, 0xFFFFE7A8, 'The self row must use the highlighted plate');
    const row = screenRect(selfPlate);
    const name = screenRect(selfName);
    const badge = screenRect(selfBadge);
    assert.ok(Math.abs(name.cy - row.cy) < 0.01, 'Self name must align with its highlighted plate');
    assert.ok(badge.left >= name.right && badge.top <= row.top && badge.bottom >= row.bottom,
      'The self badge must sit beside the name within the highlighted row');
    const { paint: standingsPaint } = simSession.playSnapshot(session, { paint: true });
    for (const control of [findControl('Stage2/Overlays/NamePreviewText'), selfBadge, selfPlate, selfName]) {
      assert.ok(standingsPaint.some(item => item.id === control.Id), `${control.name} must paint in Standings`);
    }
    assert.equal(findControl('Stage2/StandingsCrown').imageId, 102024);
    assert.equal(findControl('Stage2/StandingsCrown').visible, true);
    assert.equal(findControl('Stage2/StandingsTable').visible, true, 'Shared StandingsTable must be visible in Live Standings drawer');
    for (let r = 1; r <= 8; r++) {
      const rowTxt = readText(`Stage2/StandingsTable/Row${r}Text`);
      assert.equal(readText(`Stage2/StandingsTable/Row${r}Rank`), `#${r}`);
      assert.doesNotMatch(rowTxt, /[命胜]/, `Live standings row ${r} must not use log-style X命X胜: ${rowTxt}`);
      assert.equal(findControl(`Stage2/StandingsTable/Row${r}Heart`).visible, true, `Row${r}Heart must be visible`);
      const winMark = findControl(`Stage2/StandingsTable/Row${r}Trophy`);
      assert.equal(winMark.visible, true, `Row ${r} win marker must be visible`);
      assert.equal(winMark.imageId, 105114, `Row ${r} wins must use the laurel`);
      assert.ok(standingsPaint.some(item => item.id === winMark.Id), `Row ${r} win marker must paint`);
    }
    checked('standings', 'Stage2/StandingsTable/Row1Text', 'Stage2/Overlays/NamePreviewText');
    if (cfg.fullVerify) report.push(await auditAndCapture(`sim-standings-${cfg.tag}.png`, `Live Standings Drawer (${cfg.tag})`));
    click('Stage2/Overlays/BtnCloseHit');
    assert.equal(findControl('Stage2/Overlays').visible, false);
    assert.equal(findControl('Stage2/StandingsTable').visible, false);
    assert.equal(findControl('Stage2/StandingsCrown').visible, false);
  }

  // Wave 1 R1+R4 showcase: freeze Offer1 in 105020 3D ice cube and select Cricket (Offer2) for 44-layer Zombie Cricket Tooltip preview
  if (cfg.fullVerify) {
    click('Stage/OfferFront/Offer1/Hit');
    click('Stage/ShopFront/BtnCtxActionHit');
    assert.equal(findControl('Stage/OfferFront/Offer1/FreezeIcon').visible, true, 'Offer1 must show 105020 ice cube');
    assert.equal(findControl('Stage/OfferFront/Offer1/FreezeIcon').imageId, 105020, 'Frozen Offer1 uses 105020 ice cube');
    click('Stage/OfferFront/Offer2/Hit');
    assert.match(readText('Stage/ShopFront/Tooltip/Header'), /^蟋蟀/, 'solo_room Offer2 must be Cricket');
    assert.equal(findControl('Stage/ShopFront/Tooltip/PreviewPortrait').visible, true, 'Cricket tooltip must display 44L preview');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewName'), '僵尸蟋蟀', 'Cricket tooltip preview must show 僵尸蟋蟀');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewAtkVal'), '1', 'Zombie Cricket preview Atk = 1');
    assert.equal(readText('Stage/ShopFront/Tooltip/PreviewHpVal'), '1', 'Zombie Cricket preview Hp = 1');
    report.push(await auditAndCapture(`sim-shop-cricket-preview-${cfg.tag}.png`, `Shop Cricket 44L Preview & Frozen Ice Cube (${cfg.tag})`));
    click('Stage/OfferFront/Offer1/Hit');
    click('Stage/ShopFront/BtnCtxActionHit');
  }

  // Buy 2 full-Turtle pets onto Team1 & Team2 and capture solo_room shop
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  click('Stage/OfferFront/Offer2/Hit');
  click('Stage/TeamFront/Team2/Hit');
  for (let i = 0; i < 12; i++) simSession.stepPlay(session, 1 / 60);
  report.push(await auditAndCapture(`sim-solo-room-shop-${cfg.tag}.png`, `Solo Room Shop (${cfg.tag})`));

  click('Stage/TopHud/BtnSettingsHit');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '设置');
  click('Stage2/Overlays/SettingsBody/ToggleExtraHit');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '更多设置');
  click('Stage2/Overlays/SettingsBody/ToggleFlashHit');
  assert.equal(readText('Stage2/Overlays/SettingsBody/ToggleFlashLabel'), '护眼弱闪：开启');
  checked('settings', 'Stage2/Overlays/ModalTitle', 'Stage2/Overlays/SettingsBody/ToggleFlashLabel');
  click('Stage2/Overlays/BtnCloseHit');

  const tabs = 'Stage2/PetpediaFront/CodexTabs/';
  const grid = 'Stage2/PetpediaFront/CodexGrid/';
  click('Stage/TopHud/BtnCodexHit');
  assert.equal(readText(tabs + 'Heading'), '乌龟包图鉴');
  click(tabs + 'TabFoodsHit');
  click(tabs + 'TierDie1Hit');
  assert.match(readText(tabs + 'CountBadge'), /★1/);
  click(tabs + 'TierDie1Hit');
  click(grid + 'BtnNextPageHit');
  assert.match(readText(grid + 'PageInfo'), /第 2 \/ 4 页/);
  click(grid + 'CardHit1');
  assert.ok(readText(grid + 'DetailHeader').trim());
  checked('petpedia', tabs + 'Heading', grid + 'DetailHeader');
  click(tabs + 'BtnCloseHit');
  assert.equal(findControl('Stage/ShopFront').visible, true, 'closing Petpedia must restore Solo Room shop');

  // Clicking Battle -> Name Picker -> IMMEDIATELY enters Battle with ZERO ready countdown & ZERO network signals!
  const roomName = await startNamedBattle('solo_room');
  assert.equal(findControl('Stage/BattleFront').visible, true, 'solo_room battle must start immediately with zero countdown');
  const tag = findControl('Stage/BattleFront/PlayerTag');
  assert.equal(tag.text.trim(), roomName, `solo_room Battle PlayerTag (${cfg.tag})`);
  assert.equal(findControl('Stage/BattleFront/EnemyHeartIcon').visible, true, 'solo_room Enemy HUD must show real lives');
  assert.equal(findControl('Stage/BattleFront/EnemyWinIcon').visible, true, 'solo_room Enemy HUD must show real wins');
  assert.equal(findControl('Stage/BattleFront/EnemyRoundIcon').visible, true, 'solo_room Enemy HUD must show real round');
  // Baton 2 O4: independent aligned Enemy HUD columns (zero space-padding)
  assert.equal(readText('Stage/BattleFront/EnemyHeartVal'), '5', 'solo_room frame-0 enemy HUD lives=5 (zero spoiler)');
  assert.equal(readText('Stage/BattleFront/EnemyWinVal'), '0', 'solo_room frame-0 enemy HUD wins=0 (zero spoiler)');
  assert.equal(readText('Stage/BattleFront/EnemyRoundVal'), '1', 'solo_room frame-0 enemy HUD round=1');
  const { paint: battleStartPaint } = simSession.playSnapshot(session, { paint: true });
  for (const trail of ['Stage/TopHud/WinsIcon', 'Stage/BattleFront/EnemyWinIcon']) {
    const winMark = findControl(trail);
    assert.equal(winMark.imageId, 105114, `${trail} must restore the win laurel`);
    assert.ok(battleStartPaint.some(item => item.id === winMark.Id), `${trail} must paint the win laurel`);
  }
  for (let i = 1; i <= 5; i++) {
    const heart = findControl(`Stage/Heart${i}`);
    assert.ok(battleStartPaint.some(item => item.id === heart.Id), `solo_room battle must paint heart ${i}`);
  }

  // Step frames until clash/popup VFX renders and capture Battle screenshot
  let capturedClash = false;
  let frames = 0;
  for (let f = 0; f < 240; f++) {
    simSession.stepPlay(session, 1 / 60);
    frames++;
    const snap = simSession.playSnapshot(session, { paint: true });
    const hasClash = snap.paint.some(p => p.name === 'ImpactOuter');
    const hasPop = snap.paint.some(p => p.name === 'Pop1' || p.name === 'Pop2');
    if (hasClash || (hasPop && f >= 120)) {
      capturedClash = true;
      break;
    }
  }
  assert.ok(capturedClash, `solo_room Battle (${cfg.tag}) did not render impact/popup VFX within 240 frames`);
  if (cfg.fullVerify) soloRoomClashFrames = frames;
  report.push(await auditAndCapture(`sim-battle-${cfg.tag}.png`, `Battle Solo Room (${cfg.tag})`));

  click('Stage/BattleFront/BtnPauseHit');
  assert.equal(findControl('Stage/BattleFront/BtnPauseIcon').imageId, 101018);
  click('Stage/BattleFront/BtnSpeedHit');
  assert.equal(readText('Stage/BattleFront/BtnSpeedLabel'), '2x 速');
  click('Stage/BattleFront/BtnNextHit');
  assert.equal(readText('Stage/BattleFront/BtnNextLabel'), '手动步');
  checked('battle_playback', 'Stage/BattleFront/BtnNextLabel');

  // Skip to Settlement -> verify compact round settlement card, populated 8-row StandingsTable, ribbon alignment, and capture
  click('Stage/BattleFront/BtnSkipHit');
  assert.match(readText('Stage2/SettlementFront/ModeBadge'), /本地八席吃鸡/);
  assert.equal(readText('Stage/Summary'), '第 1 轮');
  checked('settle', 'Stage2/SettlementFront/ModeBadge');
  // The compact settlement carries local seat data, while Battle shows the chosen team name.
  assert.equal(findControl('Stage2/StandingsTable').visible, false);
  let selfRowCount = 0;
  for (let r = 1; r <= 8; r++) {
    const rowTxt = readText(`Stage2/StandingsTable/Row${r}Text`);
    assert.equal(readText(`Stage2/StandingsTable/Row${r}Rank`), `#${r}`);
    assert.doesNotMatch(rowTxt, /[命胜]/, `Settlement row ${r} must not use log-style X命X胜: ${rowTxt}`);
    if (rowTxt === '我') selfRowCount++;
  }
  assert.equal(selfRowCount, 1, '8-seat settlement data must keep exactly one local seat row');
  assert.equal(readText('Stage2/SettlementFront/BtnNextRoundLabel'), '下一轮');
  const { paint: settlementPaint } = simSession.playSnapshot(session, { paint: true });
  assert.equal(findControl('Stage2/SettlementFront/WinIcon').imageId, 105114, 'Settlement wins must use the laurel');
  const settlementPaper = findControl('Stage/SettlementBase/CardPaper');
  const paperIndex = settlementPaint.findIndex(item => item.id === settlementPaper.Id);
  assert.ok(paperIndex >= 0, `Settlement paper must paint (${cfg.tag})`);
  const ribbonY = screenRect(findControl('Stage2/SettlementFront/WinIcon')).cy;
  const lossLives = readText('Stage2/SettlementFront/SubtitleText').match(/^生命.*→\s*(\d+)/u);
  assert.equal(readText('Stage2/SettlementFront/LifeCount'), `生命 ${lossLives?.[1] ?? 5}`);
  for (const path of ['Stage/WinVal', 'Stage/Heart1', 'Stage/Summary', 'Stage2/SettlementFront/LifeCount']) {
    const control = findControl(path);
    assert.ok(settlementPaint.findIndex(item => item.id === control.Id) > paperIndex,
      `${path} must paint above settlement paper (${cfg.tag})`);
    assert.ok(Math.abs(screenRect(control).cy - ribbonY) < 0.01, `${path} must align with settlement ribbon (${cfg.tag})`);
  }
  for (const name of ['Heart2', 'Heart3', 'Heart4', 'Heart5']) {
    assert.equal(findControl('Stage/' + name).visible, false, `${name} should be replaced by the numeric life capsule`);
  }
  report.push(await auditAndCapture(`sim-settlement-${cfg.tag}.png`, `Settlement Solo Room (${cfg.tag})`));

  click('Stage2/SettlementFront/BtnReplayHit');
  assert.equal(readText('Stage/BattleFront/PlayerTag').trim(), roomName);
  click('Stage/BattleFront/BtnSkipHit');
  assert.equal(readText('Stage/Summary'), '第 1 轮', 'replay must return to the same Solo Room settlement');
  checked('replay', 'Stage2/SettlementFront/ModeBadge');

  // Advance to Round 2 (all 7 AI teams run real Turtle Pack turns locally)
  click('Stage2/SettlementFront/BtnNextRoundHit');
  assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'solo_room must advance cleanly to Round 2');
  checked('next_round', 'Stage/TopHud/RoundVal');
  assertLifeRibbon(true);

  if (cfg.fullVerify) {
    // Return to Lobby -> Continue resumes Round 2 -> Abandon starts fresh Round 1 without blocking modal
    click('Stage/TopHud/BtnLobbyHit');
    click('Stage2/Overlays/BtnConfirmHit');
    assert.equal(findControl('Stage/LobbyFront').visible, true);
    click('Stage/LobbyFront/BtnContinueHit');
    assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/);
    click('Stage/TopHud/BtnLobbyHit');
    click('Stage2/Overlays/BtnConfirmHit');
    click('Stage/LobbyFront/BtnRoomHit');
    assert.equal(readText('Stage2/Overlays/ModalTitle'), '放弃本局');
    click('Stage2/Overlays/BtnConfirmHit');
    assert.equal(findControl('Stage2/Overlays').visible, false, 'Subsequent solo_room entry must NOT open any modal');
    assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/, 'Abandon must start a fresh solo_room run');
  }

  playMatchToTerminal(helpers, 'solo_room', cfg.fullVerify);

  // Verify ZERO AP_Room* or mode=8 signals were ever emitted
  const forbidden = session.server.inbound().filter(e =>
    /^AP_Room/.test(e.name) || (e.name === 'AP_GameChooseMode' && e.values[0] === 8));
  assert.deepEqual(forbidden, [], `solo_room must never send public-room signals (${cfg.tag})`);

  roomByCanvas[cfg.tag] = semanticEvidence();

  const finalSnap = simSession.playSnapshot(session, { inspect: true, paint: false });
  assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), [], `solo_room errors (${cfg.tag})`);
  simSession.stopPlay(session);
}

if (friendDuel) modeReceipts.solo_room = {
  ok: true,
  authority: 'local_solo_room',
  canvases: ['1600x900', '1280x720'],
  byCanvas: roomByCanvas,
  seats: 8,
  aiSeats: 7,
  zeroMultiplayerSignalsVerified: true,
  zeroReadyCountdownVerified: true,
  nonBlockingCoachVerified: true,
  standingsDrawer8SeatsVerified: true,
  battleFramesToClash: soloRoomClashFrames,
  standingsSelfHighlightVerified: true,
  settlement8SeatsSelfDataVerified: true,
  advancedToRound: 2,
  continueAndAbandonVerified: true,
};

// === 3. Optional Native 1v1 Friend Duel Signal Loop (ONLY when friendDuel === true) ===
if (friendDuel) {
  const ids = Object.fromEntries(Object.keys(turtleFriendGraphNames).map((key, index) => [key, 1073741825 + index]));
  const lobbySource = turtleOnlineGraphs(luaBin, process.env.LUA54 || 'lua5.4', parse, ids, {
    friendDuel: true, catalogProfile: 'release',
  }).graphs.find(graph => graph.graphId === ids.lobby).code;

  function relayLobby(session, expected) {
    const lobby = createLobbyGraph(lobbySource, ts, ids.lobby);
    const players = ['Player1', 'Player2'];
    lobby.presence(players, BigInt(expected), GameplayMode.RoomPlay);
    lobby.event('whenEntityIsCreated', { eventSourceEntity: lobby.stage });
    const relay = packet => {
      assert.equal(packet.name, 'AP_GameChooseMode');
      const [mode, fill, requestId, matchId] = packet.values;
      assert.equal(typeof fill, 'boolean');
      const replies = lobby.signal(packet.name, {
        mode: BigInt(mode), fill, requestId: BigInt(requestId), matchId: BigInt(matchId),
      }, { signalSourceEntity: `Player${packet.playerIndex}` });
      for (const { name, target, values } of replies) {
        session.server.sendToClient(name, values.map(Number), { target });
      }
      return replies;
    };
    relay.lifecycleFixture = phase => {
      const matchId = lobby.stageVar('AP_MatchId');
      if (phase === 2n) {
        for (const player of players) lobby.setPlayerVar(player, 'AP_MatchSeat', matchId);
      }
      lobby.signal('AP_MatchUpdate', { matchId, phase, ticket: lobby.stageVar('AP_AuthTicket') },
        { signalSourceEntity: lobby.stage });
      return Number(matchId) * 65536;
    };
    relay.poll = () => {
      const before = session.server.inbound().length;
      simSession.stepPlay(session, 2.1);
      const packets = session.server.inbound().slice(before);
      for (const player of [1, 2]) {
        const packet = packets.findLast(item => item.playerIndex === player && item.name === 'AP_GameChooseMode' && item.values[0] === 0);
        assert.ok(packet, `missing initializing lobby polling for Player${player}`);
        relay(packet);
      }
    };
    return relay;
  }

  function queryWireOracle() {
    const luaCode = `
package.path = "src/?.lua;platform/?.lua;" .. package.path
local release_data = require("autopets.release_data")
local battle = require("autopets.battle")
local bridge = require("turtle_online_bridge")
local codec = bridge.build_wire_codec(release_data, "release")
local function out_code(res)
    if res.status == "strike_limit" then return 4 end
    return res.outcome == "win" and 1 or (res.outcome == "loss" and 2 or 3)
end
local function enc_arr(arr)
    local t = {}
    for i = 1, #arr do t[i] = tostring(arr[i]) end
    return "[" .. table.concat(t, ",") .. "]"
end
local d_left = {
    {id = "reed_turtle", uid = 1, attack = 1, health = 4, level = 1, xp = 0},
    {id = "ember_swift", uid = 2, attack = 2, health = 2, level = 1, xp = 0},
}
local d_right = {
    {id = "alder_marmot", uid = 3, attack = 2, health = 5, level = 1, xp = 0},
    {id = "maple_fox", uid = 4, attack = 4, health = 2, level = 1, xp = 0},
}
local d_res = battle.resolve(d_left, d_right, 42, release_data)
local d_f1 = assert(bridge.encode_formation(d_left, "duel", codec))
local d_f2 = assert(bridge.encode_formation(d_right, "duel", codec))
local pets = {
    reed_turtle = codec.pet_to_wire.reed_turtle,
    ember_swift = codec.pet_to_wire.ember_swift,
    cottontail_rabbit = codec.pet_to_wire.cottontail_rabbit,
    alder_marmot = codec.pet_to_wire.alder_marmot,
    maple_fox = codec.pet_to_wire.maple_fox,
    river_otter = codec.pet_to_wire.river_otter,
}
local foods = {
    dew_berry = codec.food_to_wire.dew_berry,
    sun_seed = codec.food_to_wire.sun_seed,
    stone_jelly = codec.food_to_wire.stone_jelly,
    glow_bun = codec.food_to_wire.glow_bun,
}
local parts, fparts = {}, {}
for k, v in pairs(pets) do parts[#parts + 1] = string.format("%q:%d", k, v) end
for k, v in pairs(foods) do fparts[#fparts + 1] = string.format("%q:%d", k, v) end
print(string.format(
    '{"profile":"release","pets":{%s},"foods":{%s},"duel":{"seed":42,"outcome":%d,"first":%s,"second":%s}}',
    table.concat(parts, ","), table.concat(fparts, ","),
    out_code(d_res), enc_arr(d_f1), enc_arr(d_f2)
))
`;
    const out = execFileSync(luaBin, ['-E', '-e', luaCode], { cwd: repoRoot, encoding: 'utf8', timeout: 15_000 }).trim();
    return JSON.parse(out);
  }

  function packShopWire({ round = 1, tier = 1, gold = 10, pets = [], foods = [], team = [], rewards = [], winsSlot = 0 }) {
    const raw = [round, tier, gold, 0, winsSlot, team.length];
    for (let i = 0; i < 3; i++) {
      const o = pets[i];
      raw.push(o ? (o.frozen ? -o.code : o.code) : 0);
    }
    for (let i = 0; i < 2; i++) {
      const o = foods[i];
      raw.push(o ? (o.frozen ? -o.code : o.code) : 0);
    }
    for (let i = 0; i < 5; i++) {
      const u = team[i];
      if (u) raw.push(u.code, u.uid || (i + 1), u.atk || 2, u.hp || 2, u.lv || 1, u.xp || 0);
      else raw.push(0, 0, 0, 0, 0, 0);
    }
    for (const rw of rewards) raw.push(rw);
    return raw;
  }

  const wireOracle = queryWireOracle();
  const session = startPlaySession(project, {
    scripts, canvasId: 'pc-16-9', language: 'zh-CN', playerCount: 2, viewPlayerIndex: 1,
  });
  assert.equal(session.mountError, null, `Duel mountError: ${session.mountError}`);
  for (let i = 0; i < 4; i++) simSession.stepPlay(session, 1 / 60);
  const { findControl, screenRect, click, readText, startNamedBattle } = makeHelpers(session);

  // (a) Unsynced click-to-retry on BtnDuelHit BEFORE AP_GameLobby fires retry AP_GameChooseMode(0) and shows /重试同步/
  {
    const beforeLen = session.server.inbound().length;
    click('Stage/LobbyFront/BtnDuelHit');
    const newlySent = session.server.inbound().slice(beforeLen).filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode');
    assert.ok(newlySent.some(e => e.values[0] === 0), 'Unsynced BtnDuelHit must fire retry AP_GameChooseMode(mode=0)');
    assert.ok(!newlySent.some(e => e.values[0] === 2), 'Unsynced BtnDuelHit must NOT send mode=2');
    assert.match(readText('Stage/LobbyFront/LobbyTip'), /重试同步/, 'Unsynced BtnDuelHit must show /重试同步/ feedback');
  }

  // (b) Run both Lua status requests through the shipped lobby graph
  const relay = relayLobby(session, 2);
  const initIn = session.server.inbound();
  const p1Poll = initIn.filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode').at(-1);
  const p2Poll = initIn.filter(e => e.playerIndex === 2 && e.name === 'AP_GameChooseMode').at(-1);
  assert.ok(p1Poll && p2Poll, 'Both clients must send initial AP_GameChooseMode(0) lobby query');
  assert.deepEqual(relay(p1Poll).map(reply => reply.target), ['Player1']);
  assert.deepEqual(relay(p2Poll).map(reply => reply.target), ['Player2']);
  simSession.stepPlay(session, 1 / 60);
  assert.match(readText('Stage/LobbyFront/LobbyTip'), /在线 2 人/);

  // (c) Multiplayer-safe Lobby Exit modal verification (present > 1 hides BtnConfirm and shows ESC guidance)
  const mpExitBefore = countExitRequests(session);
  click('Stage/LobbyFront/BtnExitHit');
  assert.equal(findControl('Stage2/Overlays').visible, true, 'BtnExitHit must open Multiplayer Exit modal');
  assert.equal(readText('Stage2/Overlays/ModalTitle'), '退出游戏');
  assert.match(readText('Stage2/Overlays/GuideBody'), /多人房间/);
  assert.match(readText('Stage2/Overlays/GuideBody'), /退出奇域/);
  assert.equal(readText('Stage2/Overlays/BtnCloseLabel'), '知道了');
  assert.equal(findControl('Stage2/Overlays/BtnConfirmLabel').visible, false, 'Multiplayer exit modal must hide BtnConfirm');
  assert.equal(findControl('Stage2/Overlays/BtnConfirmHit').visible, false, 'Multiplayer exit modal must hide the confirm hit area');
  assert.equal(findControl('Stage2/Overlays/NameCommitLabel').visible, false, 'Multiplayer exit modal must hide NameCommit');
  const { cx, cy } = screenRect(findControl('Stage2/Overlays/BtnCloseHit'));
  const confirmX = cx + 118 * screenRect(findControl('Stage2/Overlays/ModalPaper')).w / 720;
  const hit = simSession.hitPlayControl(session, confirmX, cy);
  assert.notEqual(hit?.Id, findControl('Stage2/Overlays/BtnConfirmHit').Id);
  assert.notEqual(hit?.Id, findControl('Stage2/Overlays/NameCommitHit').Id);
  simSession.injectPlayPointer(session, 'down', confirmX, cy);
  simSession.injectPlayPointer(session, 'up', confirmX, cy);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage2/Overlays').visible, true);
  assert.equal(countExitRequests(session), mpExitBefore);
  click('Stage2/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage2/Overlays').visible, false);
  assert.equal(countExitRequests(session), mpExitBefore);

  // (d) Symmetric both-ready handshake: P1 clicks BtnDuelHit -> reason=10 (waiting) -> cancel -> P1+P2 both ready -> STARTING!
  click('Stage/LobbyFront/BtnDuelHit');
  const p1Ready1 = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 2).at(-1);
  assert.ok(p1Ready1 && p1Ready1.values[1] === false, 'P1 must transmit AP_GameChooseMode(2, false, reqId)');
  assert.deepEqual(relay(p1Ready1).map(r => [r.target, r.values[0], r.values[4]]), [['Player1', 0n, 10n]]);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'Waiting for P2 must keep P1 in Lobby');
  assert.equal(readText('Stage/LobbyFront/BtnDuelLabel'), '等待好友准备…');
  assert.equal(readText('Stage/LobbyFront/BtnContinueLabel'), '取消准备');
  assert.match(readText('Stage/LobbyFront/LobbyTip'), /等待好友/);

  // P1 cancels friend ready cleanly via BtnContinueHit -> AP_GameChooseMode(3)
  click('Stage/LobbyFront/BtnContinueHit');
  const p1Cancel = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 3).at(-1);
  assert.ok(p1Cancel, 'Clicking 取消准备 must send AP_GameChooseMode(3)');
  assert.deepEqual(relay(p1Cancel).map(r => [r.target, r.values[0], r.values[4]]), [['Player1', 0n, 0n]]);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage/LobbyFront/BtnDuelLabel'), '好友 1v1');

  // Now P1 readies again (reason=10), then P2 readies -> BOTH enter mode=2, phase=1 (STARTING)!
  click('Stage/LobbyFront/BtnDuelHit');
  const p1Ready2 = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 2).at(-1);
  assert.deepEqual(relay(p1Ready2).map(r => [r.target, r.values[0], r.values[4]]), [['Player1', 0n, 10n]]);
  simSession.stepPlay(session, 1 / 60);

  simSession.setPlayView(session, 2);
  simSession.stepPlay(session, 1 / 60);
  click('Stage/LobbyFront/BtnDuelHit');
  const p2Ready = session.server.inbound().filter(e => e.playerIndex === 2 && e.name === 'AP_GameChooseMode' && e.values[0] === 2).at(-1);
  assert.ok(p2Ready && p2Ready.values[1] === false, 'P2 must transmit AP_GameChooseMode(2, false, reqId)');
  assert.deepEqual(relay(p2Ready).map(reply => [reply.target, reply.values[0], reply.values[11]]),
    [['Player1', 2n, 1n], ['Player2', 2n, 1n]]);

  simSession.setPlayView(session, 1);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'STARTING must leave the client in the lobby');
  const duelGeneration = relay.lifecycleFixture(2n);
  relay.poll();

  // (e) Authoritative private shop fixtures, battle replay & settlement
  const p1Shop0 = packShopWire({
    round: 1, tier: 1, gold: 10,
    pets: [{ code: wireOracle.pets.reed_turtle }, { code: wireOracle.pets.ember_swift }, { code: wireOracle.pets.cottontail_rabbit }],
    foods: [{ code: wireOracle.foods.dew_berry }, { code: wireOracle.foods.sun_seed }],
    team: [],
  });
  const p2Shop0 = packShopWire({
    round: 1, tier: 1, gold: 10,
    pets: [{ code: wireOracle.pets.alder_marmot }, { code: wireOracle.pets.maple_fox }, { code: wireOracle.pets.river_otter }],
    foods: [{ code: wireOracle.foods.stone_jelly }, { code: wireOracle.foods.glow_bun }],
    team: [],
  });
  let duelVer = 1;
  session.server.sendToClient('AP_DuelSnapshot', [2, 1, duelGeneration + 1, 0, false, false, 0, duelVer, 1, 0, 0, 60, 0, 5, 5, 0], { target: 'Player1' });
  session.server.sendToClient('AP_DuelMarket', [duelGeneration + 1, duelVer, p1Shop0], { target: 'Player1' });
  session.server.sendToClient('AP_DuelSnapshot', [2, 2, duelGeneration + 1, 0, false, false, 0, duelVer, 1, 0, 0, 60, 0, 5, 5, 0], { target: 'Player2' });
  session.server.sendToClient('AP_DuelMarket', [duelGeneration + 1, duelVer, p2Shop0], { target: 'Player2' });
  simSession.stepPlay(session, 1 / 60);

  assert.equal(findControl('Stage2/Overlays').visible, false, 'First Duel entry must NOT open a blocking modal wall for P1');
  assert.equal(readText('Stage/TopHud/GoldVal'), '10');

  click('Stage/OfferFront/Offer1/Hit');
  assert.match(readText('Stage/ShopFront/Tooltip/Header'), /^芦纹龟/, 'P1 shelf Offer1 must be 芦纹龟');
  click('Stage/TeamFront/Team1/Hit');
  const p1Buy = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_DuelRequest' && e.values[0] === 11).at(-1);
  assert.ok(p1Buy, 'P1 must transmit real AP_DuelRequest(action=11 buy)');
  duelVer++;
  const p1Shop1 = packShopWire({
    round: 1, tier: 1, gold: 7,
    pets: [null, { code: wireOracle.pets.ember_swift }, { code: wireOracle.pets.cottontail_rabbit }],
    foods: [{ code: wireOracle.foods.dew_berry }, { code: wireOracle.foods.sun_seed }],
    team: [{ code: wireOracle.pets.reed_turtle, uid: 1, atk: 1, hp: 4, lv: 1, xp: 0 }],
  });
  session.server.sendToClient('AP_DuelSnapshot', [2, 1, duelGeneration + 1, 0, false, false, 0, duelVer, 2, 0, 0, 58, p1Buy.values[3], 5, 5, 0], { target: 'Player1' });
  session.server.sendToClient('AP_DuelMarket', [duelGeneration + 1, duelVer, p1Shop1], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage/TopHud/GoldVal'), '7');

  // Switch to Player 2 -> verify strict private shop isolation
  simSession.setPlayView(session, 2);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage2/Overlays').visible, false, 'First Duel entry must NOT open a blocking modal wall for P2');
  assert.equal(readText('Stage/TopHud/GoldVal'), '10', 'P2 gold must remain strictly isolated at 10');

  click('Stage/OfferFront/Offer1/Hit');
  assert.match(readText('Stage/ShopFront/Tooltip/Header'), /^赤桤旱獭/, 'P2 shelf must remain strictly isolated');
  click('Stage/TeamFront/Team1/Hit');
  const p2Buy = session.server.inbound().filter(e => e.playerIndex === 2 && e.name === 'AP_DuelRequest' && e.values[0] === 11).at(-1);
  assert.ok(p2Buy, 'P2 must transmit real AP_DuelRequest(action=11 buy)');
  duelVer++;
  const p2Shop1 = packShopWire({
    round: 1, tier: 1, gold: 7,
    pets: [null, { code: wireOracle.pets.maple_fox }, { code: wireOracle.pets.river_otter }],
    foods: [{ code: wireOracle.foods.stone_jelly }, { code: wireOracle.foods.glow_bun }],
    team: [{ code: wireOracle.pets.alder_marmot, uid: 3, atk: 2, hp: 5, lv: 1, xp: 0 }],
  });
  session.server.sendToClient('AP_DuelSnapshot', [2, 2, duelGeneration + 1, 0, false, false, 0, duelVer, 2, 0, 0, 56, p2Buy.values[3], 5, 5, 0], { target: 'Player2' });
  session.server.sendToClient('AP_DuelMarket', [duelGeneration + 1, duelVer, p2Shop1], { target: 'Player2' });
  simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage/TopHud/GoldVal'), '7');

  // Player 1 confirms team name and transmits AP_DuelRequest(action=1)
  simSession.setPlayView(session, 1);
  const duelName = await startNamedBattle('friend_duel');
  const p1ReadyAct = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_DuelRequest' && e.values[0] === 1).at(-1);
  assert.ok(p1ReadyAct, 'P1 must transmit real AP_DuelRequest(action=1 ready)');
  const duelNext = p1ReadyAct.values[2] + 1;
  session.server.sendToClient('AP_DuelSnapshot',
    [2, 1, duelGeneration + 1, 0, true, false, 0, ++duelVer, duelNext, 0, 0, 30, p1ReadyAct.values[3], 5, 5, 0],
    { target: 'Player1' });
  duelVer++;
  const dOut = wireOracle.duel.outcome;
  const p1Lives = dOut === 2 ? 4 : 5;
  const p2Lives = dOut === 1 ? 4 : 5;
  session.server.sendToClient('AP_DuelSnapshot', [2, 1, duelGeneration + 1, 1, true, false, 1, duelVer, duelNext, 0, 0, 30, 0, p1Lives, p2Lives, dOut], { target: 'Player1' });
  session.server.sendToClient('AP_DuelSnapshot', [2, 2, duelGeneration + 1, 1, true, false, 1, duelVer, 1, 0, 0, 30, 0, p2Lives, p1Lives, dOut], { target: 'Player2' });
  simSession.stepPlay(session, 1 / 60);

  // Tampered AP_DuelReplay -> rejected with replay_mismatch
  const forgedOutcome = (dOut % 3) + 1;
  session.server.sendToClient('AP_DuelReplay', [duelGeneration + 1, wireOracle.duel.seed, forgedOutcome, wireOracle.duel.first, wireOracle.duel.second], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  const mismatchLogs = simSession.playSnapshot(session, { inspect: true, paint: false }).logs;
  assert.ok(mismatchLogs.some(l => /AUTO_PETS_TURTLE replay_mismatch/.test(l.text || '')),
    'Expected AUTO_PETS_TURTLE replay_mismatch log on tampered AP_DuelReplay');

  // Genuine AP_DuelReplay -> playback -> authoritative settlement
  session.server.sendToClient('AP_DuelReplay', [duelGeneration + 1, wireOracle.duel.seed, dOut, wireOracle.duel.first, wireOracle.duel.second], { target: 'AllPlayers' });
  for (let f = 0; f < 30; f++) simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage/BattleFront/PlayerTag').trim(), duelName);
  click('Stage/BattleFront/BtnSkipHit');
  assert.match(readText('Stage2/SettlementFront/ModeBadge'), /好友 1v1/);
  assert.equal(readText('Stage/Summary'), '第 1 轮');
  assert.equal(readText('Stage2/SettlementFront/BtnNextRoundLabel'), '确认下一轮');
  click('Stage2/SettlementFront/BtnNextRoundHit');
  const p1Cont = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_DuelRequest' && e.values[0] === 2).at(-1);
  assert.ok(p1Cont, 'Clicking 确认下一轮 in Duel must transmit AP_DuelRequest(action=2)');

  // Ended Duel -> Return to Lobby -> re-clicking BtnDuelHit does NOT reopen mode_intro
  duelVer++;
  session.server.sendToClient('AP_DuelSnapshot', [2, 1, duelGeneration + 1, 2, true, false, 1, duelVer, 1, 1, 0, 0, 0, 4, 0, dOut], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage2/SettlementFront/BtnNextRoundLabel'), '返回大厅');
  relay.lifecycleFixture(0n);
  click('Stage2/SettlementFront/BtnNextRoundHit');
  assert.equal(findControl('Stage2/Overlays').visible, true);
  assert.equal(readText('Stage2/Overlays/BtnCloseLabel'), '留在结算');
  click('Stage2/Overlays/BtnConfirmHit');
  const released = session.server.inbound().findLast(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 0);
  assert.equal(relay(released)[0].values[11], 0n);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/LobbyFront').visible, true);
  click('Stage/LobbyFront/BtnDuelHit');
  assert.equal(session.server.inbound().findLast(e => e.name === 'AP_GameChooseMode').values[3], 1);
  assert.equal(findControl('Stage2/Overlays').visible, false, 'Subsequent Duel entry must NOT reopen mode_intro');

  const finalSnap = simSession.playSnapshot(session, { inspect: true, paint: false });
  assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), [], 'Zero runtime errors in 1v1 Friend Duel signal loop');
  simSession.stopPlay(session);

  modeReceipts.friend_duel = {
    ok: true,
    authority: 'server',
    serverWireProfile: 'release_exact_parity',
    lobbyTransport: 'transpiled_lobby_graph',
    serverTransport: 'beyond_simulator_signal_fixture',
    playerCount: 2,
    modeIntroOnceVerified: true,
    unsyncedRefusalVerified: true,
    unsyncedClickToRetryVerified: true,
    multiplayerExitSafeGuardVerified: true,
    bothReadyHandshakeVerified: true,
    cancelReadyVerified: true,
    privateShopIsolationVerified: true,
    realClientSignalsVerified: ['AP_GameChooseMode', 'AP_DuelRequest:buy', 'AP_DuelRequest:ready', 'AP_DuelRequest:continue'],
    tamperedReplayRejected: true,
    genuineReplayVerified: true,
    authoritativeSettlementVerified: true,
    settlementLobbyConfirmVerified: true,
  };
}

const receiptPayload = {
  ok: true,
  status: 'executed',
  textDefects: [],
  friendDuel,
  sourceRevision: build?.sourceRevision ?? null,
  designVersion: build?.designVersion ?? null,
  buildId: build?.buildId ?? null,
  mapSha256,
  controlCount,
  overlayControlCount,
  totalControlCount,
  ...(uiComparison && { uiComparison }),
  ...(authoredRoot ? { authoredRoot } : {
    overlayMount: { source: 'gil_readback', timing: 'late_after_entry_start', simulatedPlatformMount: true,
      provesOfficialPlatformMount: false, pathFallback: false },
  }),
  gilPath: mapPath,
  gilSha256: mapSha256,
  serverWireProfile: friendDuel ? 'release_exact_parity' : 'solo_full_turtle_local',
  serverTransport: friendDuel ? 'beyond_simulator_signal_fixture' : 'local_only',
  modes: modeReceipts,
  ...(tooltipCorpus && { tooltipCorpus, soloClickedRoles: [...soloClickedRoles.values()],
    soloInputCoverage: soloInputCoverage(soloClickedRoles, soloBlockers) }),
  captures: report,
};
const receiptPath = path.join(outDir, 'receipt.json');
fs.writeFileSync(receiptPath, JSON.stringify(receiptPayload, null, 2) + '\n', 'utf8');
console.log(JSON.stringify(receiptPayload, null, 2));
