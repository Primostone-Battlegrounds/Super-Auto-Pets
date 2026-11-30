#!/usr/bin/env node
/**
 * Gate 1 Benchmark & Platform Verification Suite for Turtle Pack v4.
 * Always enforces MILIASTRA_ALLOW_LIVE_WRITE=0 and operates strictly inside a
 * temporary scratch directory (auto-cleaned unless --keep-dir <path> is given).
 *
 * Usage:
 *   MILIASTRA_ALLOW_LIVE_WRITE=0 node scripts/bench-turtle-budget.mjs [--keep-dir <dir>] [--json]
 */
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { performance } from 'node:perf_hooks';
import { fileURLToPath, pathToFileURL } from 'node:url';

process.env.MILIASTRA_ALLOW_LIVE_WRITE = '0';

const repoRoot = fileURLToPath(new URL('..', import.meta.url));
const toolsRoot = path.resolve(repoRoot, '..', '.tools');
const mcpRoot = process.env.MILIASTRA_MCP_ROOT || path.join(toolsRoot, 'mcp');
const simRoot = process.env.MILIASTRA_SIM_ROOT || path.join(toolsRoot, 'simulator');
const binRoot = process.env.MILIASTRA_BIN_ROOT || path.join(toolsRoot, 'bin');
const baseGil = path.join(mcpRoot, 'tests/fixtures/editor-2026-10-13-clientkinds.gil');
const rendererLuaPath = path.join(repoRoot, 'platform/turtle_portrait_renderer.lua');

const args = process.argv.slice(2);
const jsonOnly = args.includes('--json');
const keepIdx = args.indexOf('--keep-dir');
const keepDir = keepIdx >= 0 ? path.resolve(args[keepIdx + 1]) : null;

const workDir = keepDir || fs.mkdtempSync(path.join(os.tmpdir(), 'sap-turtle-budget-'));
fs.mkdirSync(workDir, { recursive: true });

const sceneSave = await import(pathToFileURL(path.join(mcpRoot, 'src/scene-save.mjs')));
const simSession = await import(pathToFileURL(path.join(simRoot, 'studio/play/session.js')));
const { renderPaintPng } = await import(pathToFileURL(path.join(simRoot, 'studio/host-png.js')));
const { audioDuration } = await import(pathToFileURL(path.join(simRoot, 'studio/assets/audio-catalog.js')));

const PACKAGE_LIMIT_BYTES = 20 * 1024 * 1024;
const MCP_SCRIPT_LIMIT_BYTES = 400_000;
const OFFICIAL_GROUP_CONTROL_LIMIT = 1000;

function readNativeGilForSimulator(mapPath, uiName) {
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

  const rootMountedNames = new Set(
    (readback.interface.scripts ?? []).map(s => (typeof s === 'string' ? s : s.name)),
  );
  let count = 0;
  function convert(s, trail) {
    if (!kinds[s.kind]) throw new Error('Unsupported native kind ' + s.kind);
    const guid = readback.ids[trail];
    if (!Number.isSafeInteger(guid)) throw new Error('Missing native ID ' + trail);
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
      children: (s.children ?? []).map(c => convert(c, trail === '/' ? c.name : trail + '/' + c.name)).reverse(),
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

  // Key fix vs legacy simulator-native.mjs: ONLY scripts attached to the root
  // get controlId=root.id; unmounted library scripts stay controlId=null so
  // require("NAME") loads them once on demand without executing them as lifecycle scripts.
  const scriptEntries = scripts.map((s, i) => {
    const isMounted = rootMountedNames.has(s.name);
    return {
      id: 'script' + i,
      guid: s.scriptId,
      path: s.file ?? (s.name + '.lua'),
      source: s.source,
      controlAsset: isMounted ? 'server' : null,
      controlId: isMounted ? root.id : null,
    };
  });
  root.scriptMappingIds = scriptEntries.filter(s => s.controlId === root.id).map(s => s.guid);

  const project = {
    layoutSchemaVersion: 2,
    canvasId: 'mobile-16-9',
    root: {
      ...root,
      id: 'holder' + readback.containerId,
      guid: readback.containerId,
      kind: 'server-container',
      scriptMappingIds: [],
      children: [root],
    },
  };
  return { project, scripts: scriptEntries, controlCount: count };
}

// 1. Standalone Lua 5.3 & 5.4 verification of platform/turtle_portrait_renderer.lua
function verifyLuaVersions() {
  const results = {};
  const testCode = `
local renderer = dofile(${JSON.stringify(rendererLuaPath.replace(/\\/g, '/'))})
assert(renderer.supports_image_type_write(100001) == true)
assert(renderer.supports_image_type_write(100002) == false)
assert(renderer.supports_image_type_write(100003) == false)
assert(renderer.supports_image_type_write(100004) == false)
assert(renderer.supports_image_type_write(100005) == false)
assert(renderer.supports_image_type_write(100006) == false)
assert(renderer.supports_image_type_write(106025) == true)

local function make_node(name)
  local n = { name = name, children = {}, x = 0, y = 0, w = 44, h = 44, sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0, active = true, visible = true, image = nil, imageType = nil, imageColor = nil }
  function n:GetChild(k) return self.children[k] end
  function n:GetAnchoredPosition() return self.x, self.y end
  function n:SetAnchoredPosition(x, y) self.x, self.y = x, y end
  function n:SetSizeDelta(w, h) self.w, self.h = w, h end
  function n:SetLocalScale(sx, sy, sz) self.sx, self.sy, self.sz = sx, sy, sz end
  function n:SetLocalRotation(rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end
  function n:SetActive(v) self.active = v end
  function n:SetVisible(v) self.visible = v end
  function n:SetImage(_, id) self.image = id; self.imageType = nil end
  return n
end

local holder = make_node("Portrait")
holder.x, holder.y = 100, 50
for i = 1, 36 do holder.children["Layer" .. i] = make_node("Layer" .. i) end
holder.children["FlashOverlay"] = make_node("FlashOverlay")

local layers = {}
local shapes = {100001, 100002, 100003, 100004, 100005, 100006}
for i = 1, 36 do
  layers[i] = {shapes[(i - 1) % 6 + 1], (i % 7) - 3, (i % 5) - 2, 10, 8, 120, 180, 90, (i % 4) * 15}
end

local r = renderer.new({ scale = 1.5, max_layers = 36, lookup = { dragon = layers } })
r:bind_slot("s1", holder)
r:set_portrait("s1", "dragon", { mirrored = false })
local s_init = r:stats()
assert(s_init.layer_setup > 0)
assert(holder.children["Layer2"].imageType == nil, "100002 must not set imageType")
assert(holder.children["Layer3"].imageType == nil, "100003 must not set imageType")
assert(holder.children["Layer1"].imageType == "Stretch", "100001 should set Stretch")

r:reset_stats()
r:set_portrait("s1", "dragon", { mirrored = true })
local s_flip = r:stats()
assert(s_flip.layer_setup == 0, "mirror must not rewrite layers")
assert(s_flip.parent_scale == 1 and holder.sx == -1, "mirror must use 1 parent SetLocalScale write")

r:reset_stats()
r:set_pose("s1", { dx = 12, dy = 4, scaleX = 1.16, scaleY = 0.78, rotZ = -8, flash = 0.9, opacity = 1 })
local s_pose = r:stats()
assert(s_pose.parent_pos == 1 and s_pose.parent_scale == 1 and s_pose.parent_rot == 1)
assert(s_pose.layer_color == 0, "overlay flash must not write layer colors")
assert(s_pose.overlay_writes <= 3)

r:reset_stats()
r:set_pose("s1", { dx = 12, dy = 4, scaleX = 1.16, scaleY = 0.78, rotZ = -8, flash = 0.9, opacity = 1 })
assert(r:stats().total_writes == 0, "identical frame must produce 0 writes")

r:clear_slot("s1")
assert(holder.visible == false and holder.sx == 1 and holder.rz == 0)
print("OK:" .. _VERSION)
`;
  const testFile = path.join(workDir, 'test_renderer_standalone.lua');
  fs.writeFileSync(testFile, testCode, 'utf8');
  for (const exe of ['lua5.3.exe', 'lua5.4.exe']) {
    const full = path.join(binRoot, exe);
    if (!fs.existsSync(full)) {
      results[exe] = { available: false };
      continue;
    }
    const out = execFileSync(full, [testFile], { encoding: 'utf8' }).trim();
    results[exe] = { available: true, output: out, passed: out.startsWith('OK:') };
  }
  return results;
}

// 2. Build 36-layer showcase creature Lua module using 100001..100006 + rotationZ
const benchArtLua = `
-- 36-layer asymmetric stylized dragon-turtle benchmark fixture using ALL 6
-- primitive shapes (100001..100006) plus per-layer rotationZ.
local M = {}
M.VERSION = "v4-bench-36"

local R, C, T, S4, S5, O = 100001, 100002, 100003, 100004, 100005, 100006
M.dragon_turtle = {
  -- Back tail & spikes (left side, asymmetric)
  {T, -19, -4, 9, 7, 30, 21, 18, 105},
  {T, -18, -4, 6, 4, 63, 149, 92, 105},
  {T, -13, 12, 8, 10, 30, 21, 18, 32},
  {T, -13, 12, 5, 7, 240, 187, 87, 32},
  -- Back wing (rotated triangles, left-top)
  {T, -9, 13, 14, 15, 30, 21, 18, 28},
  {T, -9, 13, 10, 11, 80, 166, 132, 28},
  {T, -6, 11, 7, 8, 171, 207, 87, 22},
  -- Back & front feet
  {C, -10, -13, 11, 8, 30, 21, 18, 0},
  {C, -10, -13, 7, 5, 63, 149, 92, 0},
  {C, 5, -13, 11, 8, 30, 21, 18, 0},
  {C, 5, -13, 7, 5, 63, 149, 92, 0},
  -- Ground contact rim shadow accent
  {R, -2, -16, 22, 3, 57, 88, 48, 0, 110},
  -- Main domed shell outline + body + belly rim
  {C, -4, 0, 28, 24, 30, 21, 18, 0},
  {C, -4, 0, 24, 20, 63, 149, 92, 0},
  {C, -5, 3, 18, 13, 171, 207, 87, -8},
  {R, -4, -9, 24, 5, 30, 21, 18, 0},
  {R, -4, -9, 21, 3, 255, 231, 192, 0},
  -- Shell armor geometric plates (ring + stars + bevels)
  {O, -4, 1, 16, 14, 40, 91, 50, 0},
  {R, -9, 2, 4, 9, 40, 91, 50, 14},
  {R, 1, 2, 4, 9, 40, 91, 50, -14},
  {S4, -4, 5, 7, 7, 255, 241, 165, 0},
  {S5, -11, -2, 6, 6, 240, 187, 87, 12},
  -- Neck & head (right side, clearly directional)
  {R, 8, -2, 9, 8, 30, 21, 18, -12},
  {R, 8, -2, 6, 5, 63, 149, 92, -12},
  {C, 13, 2, 16, 15, 30, 21, 18, 0},
  {C, 13, 2, 12, 11, 80, 166, 132, 0},
  -- Crown horn (rotated triangle on head top-right)
  {T, 12, 11, 7, 9, 30, 21, 18, -24},
  {T, 12, 11, 4, 6, 255, 214, 107, -24},
  -- Snout & cheek highlight
  {C, 18, 0, 8, 7, 30, 21, 18, 0},
  {C, 18, 0, 5, 4, 255, 231, 192, 0},
  {C, 15, -2, 5, 4, 239, 140, 166, 0},
  -- Eye (dark iris + crisp white catchlight)
  {C, 14, 4, 5, 6, 30, 21, 18, 0},
  {C, 15, 5, 2, 2, 255, 249, 232, 0},
  -- Foreground wing-tip highlight & sparkle badge
  {T, -3, 7, 6, 5, 215, 245, 169, -18},
  {S4, 19, 8, 5, 5, 255, 249, 232, 0},
  {O, 13, 2, 14, 13, 30, 21, 18, 0, 70},
}
assert(#M.dragon_turtle == 36)
return M
`.trim() + '\n';

// Create a large (>220KB) valid Lua data module to prove multi-script require()
// cleanly breaks the 400KB single-script MCP ceiling when split across 2+ files.
function makeSplitModule(tag, targetBytes) {
  const lines = [`local M = { tag = ${JSON.stringify(tag)}, rows = {} }`];
  let size = lines[0].length;
  let i = 1;
  while (size < targetBytes) {
    const line = `M.rows[${i}] = {${100001 + (i % 6)}, ${(i % 31) - 15}, ${(i % 25) - 12}, 14, 10, ${(i * 17) % 255}, ${(i * 31) % 255}, ${(i * 47) % 255}, ${(i * 9) % 45}}`;
    lines.push(line);
    size += line.length + 1;
    i++;
  }
  lines.push(`M.count = ${i - 1}`);
  lines.push('return M');
  return lines.join('\n') + '\n';
}

function makePortraitControl(name, position, layerCount = 36, withFlash = true) {
  const children = [];
  for (let i = 1; i <= layerCount; i++) {
    children.push({
      name: `Layer${i}`,
      kind: 'image',
      image: 100001,
      colour: '#FFFFFF',
      position: [0, 0],
      size: [10, 10],
      active: false,
      visible: false,
    });
  }
  if (withFlash) {
    children.push({
      name: 'FlashOverlay',
      kind: 'image',
      image: 100002,
      colour: '#FFFDF5',
      opacity: 0,
      position: [0, 0],
      size: [68, 68],
      active: true,
      visible: false,
    });
  }
  return { name, kind: 'container', position, size: [76, 76], children };
}

// 3. Build Multi-Script + Visual Verification GIL & Run in Beyond Simulator
async function runVisualAndMultiScriptTest() {
  const rendererLua = fs.readFileSync(rendererLuaPath, 'utf8');
  const splitA = makeSplitModule('split_chunk_A', 230_000);
  const splitB = makeSplitModule('split_chunk_B', 230_000);

  const entryLua = `
local renderer = require("turtle_portrait_renderer")
local art = require("bench_art_36")
local chunkA = require("bench_split_a")
local chunkB = require("bench_split_b")

local root = script.object
local stage = root:GetChild("Stage")

-- Verify imageType guard on 100002..100006 in real Beyond Simulator runtime
local probe = stage:GetChild("PrimitiveProbe")
local image_type_probe = {}
for _, id in ipairs({100001, 100002, 100003, 100004, 100005, 100006, 106025}) do
  probe:SetImage(Enum.ImageSource.StaticReference, id)
  local ok = pcall(function() probe.imageType = Enum.ImageType.Stretch end)
  image_type_probe[#image_type_probe + 1] = tostring(id) .. "=" .. (ok and "rw" or "err")
end
print("IMGTYPE_PROBE:" .. table.concat(image_type_probe, ","))
print("MULTI_REQUIRE_OK:" .. art.VERSION .. ":" .. chunkA.tag .. ":" .. tostring(chunkA.count) .. ":" .. chunkB.tag .. ":" .. tostring(chunkB.count))

local rScale = renderer.new({
  scale = 1.65,
  max_layers = 36,
  lookup = art,
  mirror_mode = "scale",
  flash_mode = "overlay",
  fade_mode = "quantized_alpha",
  alpha_step = 32,
})
local rRotY = renderer.new({
  scale = 1.65,
  max_layers = 36,
  lookup = art,
  mirror_mode = "rotation_y",
  flash_mode = "overlay",
})
local rTint = renderer.new({
  scale = 1.65,
  max_layers = 36,
  lookup = art,
  mirror_mode = "scale",
  flash_mode = "tint",
  alpha_step = 16,
})

function OnStart()
  -- Panel 1: Right-facing normal (36 layers, 100001..100006 + rotZ)
  rScale.bind_slot("p1", stage:GetChild("P1"))
  rScale.set_portrait("p1", "dragon_turtle", { mirrored = false })

  -- Panel 2: Left-facing mirror via SetLocalScale(-1, 1, 1) (1 write)
  rScale.bind_slot("p2", stage:GetChild("P2"))
  rScale.set_portrait("p2", "dragon_turtle", { mirrored = true })

  -- Panel 3: Left-facing mirror via SetLocalRotation(0, 180, 0) (comparison)
  rRotY.bind_slot("p3", stage:GetChild("P3"))
  rRotY.set_portrait("p3", "dragon_turtle", { mirrored = true })

  -- Panel 4: Squash & Stretch + Tilt (SetLocalScale(1.16, 0.78, 1) + SetLocalRotation(0, 0, -10))
  rScale.bind_slot("p4", stage:GetChild("P4"))
  rScale.set_portrait("p4", "dragon_turtle", { mirrored = false })
  rScale.set_pose("p4", { dx = 14, dy = -4, scaleX = 1.16, scaleY = 0.78, rotZ = -10 })

  -- Panel 5: Hit Flash 1-layer FlashOverlay (left) vs Per-Layer Tint (right)
  rScale.bind_slot("p5a", stage:GetChild("P5A"))
  rScale.set_portrait("p5a", "dragon_turtle", { mirrored = false })
  rScale.set_pose("p5a", { flash = 0.85 })

  rTint.bind_slot("p5b", stage:GetChild("P5B"))
  rTint.set_portrait("p5b", "dragon_turtle", { mirrored = false })
  rTint.set_pose("p5b", { flash = 0.85 })

  -- Panel 6: Faint 50% quantized alpha + collapse scale + tilt
  rScale.bind_slot("p6", stage:GetChild("P6"))
  rScale.set_portrait("p6", "dragon_turtle", { mirrored = true })
  rScale.set_pose("p6", { dy = -8, scaleX = 0.86, scaleY = 0.72, rotZ = 14, opacity = 0.5 })
end
`.trim() + '\n';

  let mapPath = baseGil;
  const baseBytes = fs.statSync(baseGil).size;

  mapPath = sceneSave.setClientScript({ mapPath, name: 'turtle_portrait_renderer', source: rendererLua, outputName: 'v4-s1' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'bench_art_36', source: benchArtLua, outputName: 'v4-s2' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'bench_split_a', source: splitA, outputName: 'v4-s3' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'bench_split_b', source: splitB, outputName: 'v4-s4' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'bench_entry', source: entryLua, outputName: 'v4-s5' }, workDir).mapPath;

  const totalLuaBytes = Buffer.byteLength(rendererLua) + Buffer.byteLength(benchArtLua) + Buffer.byteLength(splitA) + Buffer.byteLength(splitB) + Buffer.byteLength(entryLua);

  const panels = [
    ['P1', [-390, 120], '1. Idle 36L (100001-100006+RotZ)'],
    ['P2', [0, 120], '2. Mirror SetLocalScale(-1,1,1)'],
    ['P3', [390, 120], '3. Mirror SetLocalRotation(0,180,0)'],
    ['P4', [-390, -140], '4. Squash(1.16,0.78)+Rot(-10)'],
    ['P5A', [-70, -140], '5A. 1L FlashOverlay'],
    ['P5B', [95, -140], '5B. 36L Per-Layer Tint'],
    ['P6', [390, -140], '6. Faint 50% QuantAlpha+Collapse'],
  ];

  const stageChildren = [
    { name: 'Bg', kind: 'image', image: 100001, colour: '#8ADCF7', position: [0, 0], size: [1280, 720] },
    { name: 'Lawn', kind: 'image', image: 100001, colour: '#A9E36C', position: [0, -140], size: [1280, 440] },
    { name: 'Title', kind: 'text', position: [0, 315], size: [1100, 56], text: { content: 'Gate 1 Parent-Container Transform & Primitive Verification (36 Layers)', fontSize: 28, colour: '#33221A', align: 'centre', valign: 'middle', outline: false } },
    { name: 'PrimitiveProbe', kind: 'image', image: 100001, colour: '#FFFFFF', position: [-600, 320], size: [8, 8], visible: false },
  ];

  // Panel card backdrops + labels + Portrait containers
  const cardCoords = [
    ['Card1', [-390, 120], [340, 220], '1. Right Idle (36L + 6 Primitives + RotZ)'],
    ['Card2', [0, 120], [340, 220], '2. Mirror: SetLocalScale(-1, 1, 1)'],
    ['Card3', [390, 120], [340, 220], '3. Mirror: SetLocalRotation(0, 180, 0)'],
    ['Card4', [-390, -140], [340, 220], '4. Squash(1.16,0.78) + Rot(-10 deg)'],
    ['Card5', [12, -140], [365, 220], '5. Flash: 1L Overlay (L) vs 36L Tint (R)'],
    ['Card6', [390, -140], [340, 220], '6. Faint: 50% Alpha + Scale(0.86,0.72)'],
  ];
  for (const [cname, pos, sz, caption] of cardCoords) {
    stageChildren.push(
      { name: cname + 'Rim', kind: 'image', image: 100001, colour: '#1E1512', position: pos, size: [sz[0] + 6, sz[1] + 6] },
      { name: cname + 'Bg', kind: 'image', image: 100001, colour: '#FFF5DA', position: pos, size: sz },
      { name: cname + 'Lbl', kind: 'text', position: [pos[0], pos[1] - sz[1] / 2 + 24], size: [sz[0] - 12, 34], text: { content: caption, fontSize: 15, colour: '#33221A', align: 'centre', valign: 'middle', outline: false } },
    );
  }
  for (const [pname, pos] of panels) {
    stageChildren.push(makePortraitControl(pname, [pos[0], pos[1] + 18], 36, true));
  }

  const uiRes = sceneSave.addClientUi({
    mapPath,
    name: 'BenchVisualV4',
    script: 'bench_entry',
    showCursor: true,
    controls: [{ name: 'Stage', kind: 'container', position: [0, 0], size: [1280, 720], children: stageChildren }],
    outputName: 'v4-visual',
  }, workDir);
  mapPath = uiRes.mapPath;

  const check = sceneSave.checkClientScripts({ mapPath });
  assert.equal(check.errors, 0, 'checkClientScripts errors: ' + JSON.stringify(check.problems));
  assert.equal(check.warnings, 0, 'checkClientScripts warnings: ' + JSON.stringify(check.problems));

  const { project, scripts, controlCount } = readNativeGilForSimulator(mapPath, 'BenchVisualV4');
  const session = simSession.startPlay(project, { scripts, canvasId: 'mobile-16-9', language: 'zh-CN' });
  assert.equal(session.mountError, null, 'mountError: ' + session.mountError);
  simSession.stepPlay(session, 1 / 60);

  const snap = simSession.playSnapshot(session, { inspect: true, paint: true });
  const logs = snap.logs.map(l => l.text);
  const imgTypeLine = logs.find(t => t.startsWith('IMGTYPE_PROBE:')) || '';
  const multiReqLine = logs.find(t => t.startsWith('MULTI_REQUIRE_OK:')) || '';
  assert.ok(multiReqLine.includes('split_chunk_A') && multiReqLine.includes('split_chunk_B'), 'Multi-script require failed: ' + JSON.stringify(logs));

  // Verify mirror matrices of P2 (SetLocalScale(-1,1,1)) vs P3 (SetLocalRotation(0,180,0))
  const findControl = name => {
    const stageNode = session.runtime.roots[0].children.find(c => c.name === 'Stage');
    return stageNode.children.find(c => c.name === name);
  };
  const transforms = simSession.runtimeTransforms(session);
  const p1Eye = findControl('P1').children.find(c => c.name === 'Layer32');
  const p2Eye = findControl('P2').children.find(c => c.name === 'Layer32');
  const p3Eye = findControl('P3').children.find(c => c.name === 'Layer32');
  const p1Center = simSession.runtimeLayout(session).get(findControl('P1').Id);
  const p2Center = simSession.runtimeLayout(session).get(findControl('P2').Id);
  const p3Center = simSession.runtimeLayout(session).get(findControl('P3').Id);

  const eyeDelta = (eye, parentBox) => {
    const m = transforms.get(eye.Id);
    const box = simSession.runtimeLayout(session).get(eye.Id);
    const wx = m.a * box.centerX + m.c * box.centerY + m.tx;
    const wy = m.b * box.centerX + m.d * box.centerY + m.ty;
    return { dx: Number((wx - parentBox.centerX).toFixed(2)), dy: Number((wy - parentBox.centerY).toFixed(2)), matA: m.a, matD: m.d };
  };
  const p1EyeD = eyeDelta(p1Eye, p1Center);
  const p2EyeD = eyeDelta(p2Eye, p2Center);
  const p3EyeD = eyeDelta(p3Eye, p3Center);
  assert.ok(Math.abs(p1EyeD.dx + p2EyeD.dx) < 0.1, `SetLocalScale(-1,1,1) mirror mismatch: ${p1EyeD.dx} vs ${p2EyeD.dx}`);
  assert.ok(Math.abs(p1EyeD.dx + p3EyeD.dx) < 0.1, `SetLocalRotation(0,180,0) mirror mismatch: ${p1EyeD.dx} vs ${p3EyeD.dx}`);

  const png = renderPaintPng(snap.paint, snap.canvasWidth, snap.canvasHeight, { images: new Map(), imageMetadata: new Map(), tints: new Map() }).data;
  const pngPath = path.join(workDir, 'bench-v4-showcase.png');
  fs.writeFileSync(pngPath, png);

  return {
    baseGilBytes: baseBytes,
    multiScriptTotalLuaBytes: totalLuaBytes,
    splitChunkABytes: Buffer.byteLength(splitA),
    splitChunkBBytes: Buffer.byteLength(splitB),
    exceedsSingleScript400KB: totalLuaBytes > MCP_SCRIPT_LIMIT_BYTES,
    checkClientErrors: check.errors,
    checkClientWarnings: check.warnings,
    visualGilBytes: fs.statSync(mapPath).size,
    visualControlCount: controlCount,
    imgTypeProbe: imgTypeLine.replace('IMGTYPE_PROBE:', ''),
    multiRequireLog: multiReqLine,
    mirrorVerify: { rightEye: p1EyeD, mirrorScaleEye: p2EyeD, mirrorRotYEye: p3EyeD },
    pngPath,
    pngBytes: png.length,
  };
}

// 4. Scale & Package Size Measurement for Full Production V4 UI Tree (~820 controls)
function runPackageSizeTest() {
  const rendererLua = fs.readFileSync(rendererLuaPath, 'utf8');
  // Simulate realistic full v4 Lua codebase (~280KB split into 2 files: engine+ui 160KB, art_v4 180KB = 340KB)
  const artMod = makeSplitModule('art_v4_106_species', 180_000);
  const engineMod = makeSplitModule('turtle_engine_ui', 160_000);
  const bootLua = `
local r = require("turtle_portrait_renderer")
local a = require("art_v4_106_species")
local e = require("turtle_engine_ui")
function OnStart() print("V4_FULL_BOOT", a.count, e.count, r ~= nil) end
`.trim() + '\n';

  let mapPath = baseGil;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'turtle_portrait_renderer', source: rendererLua, outputName: 'full-s1' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'art_v4_106_species', source: artMod, outputName: 'full-s2' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'turtle_engine_ui', source: engineMod, outputName: 'full-s3' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'turtle_v4_boot', source: bootLua, outputName: 'full-s4' }, workDir).mapPath;
  const afterScriptsBytes = fs.statSync(mapPath).size;

  // Build realistic shared-pool Turtle V4 UI:
  // 13 shared Portrait slots (tiered pool: 5 complex 40L + 5 medium 32L + 3 food/reward 24L = 432 layers + 13 FlashOverlay = 445 + 13 holders = 458)
  // Plus ~340 UI chrome/badges/buttons/BattleFX/HUD/Modals = ~800 total controls (< 1,000 single-group hard limit!)
  const poolSlots = [];
  const capacities = [40, 40, 40, 40, 40, 32, 32, 32, 32, 32, 24, 24, 24];
  for (let i = 0; i < capacities.length; i++) {
    poolSlots.push(makePortraitControl(`Slot${i + 1}`, [0, 0], capacities[i], true));
  }
  // Chrome groups (nested under <= 60 children per container per MCP schema)
  const makeChromeGroup = (name, count) => ({
    name,
    kind: 'container',
    position: [0, 0],
    size: [1200, 664],
    children: Array.from({ length: count }, (_, idx) => ({
      name: `Item${idx + 1}`,
      kind: idx % 5 === 0 ? 'text' : (idx % 7 === 0 ? 'cursorArea' : 'image'),
      ...(idx % 5 === 0
        ? { text: { content: '10', fontSize: 18, colour: '#33221A' } }
        : idx % 7 === 0
          ? {}
          : { image: 100001, colour: '#FFF5DA' }),
      position: [0, 0],
      size: [80, 40],
    })),
  });

  const controls = [
    { name: 'PortraitPool', kind: 'container', position: [0, 0], size: [1200, 664], children: poolSlots },
    makeChromeGroup('Backdrop', 24),
    makeChromeGroup('TopHud', 32),
    makeChromeGroup('ShopChrome', 56),
    makeChromeGroup('TeamChrome', 56),
    makeChromeGroup('BattleChrome', 56),
    makeChromeGroup('BattleFX', 40),
    makeChromeGroup('TooltipAndStandings', 48),
    makeChromeGroup('Modals', 28),
  ];

  const uiRes = sceneSave.addClientUi({
    mapPath,
    name: 'AutoPetsTurtleV4Full',
    script: 'turtle_v4_boot',
    showCursor: true,
    blockCursor: true,
    blockKeys: true,
    controls,
    outputName: 'v4-full-ui',
  }, workDir);

  const fullBytes = fs.statSync(uiRes.mapPath).size;
  const totalControls = uiRes.controls.length + 1; // +1 for root container
  const uiOnlyBytes = fullBytes - afterScriptsBytes;

  return {
    totalControls,
    portraitLayerSlots: capacities.reduce((a, b) => a + b, 0),
    portraitFlashOverlays: capacities.length,
    chromeAndContainerControls: totalControls - capacities.reduce((a, b) => a + b, 0) - capacities.length,
    under1000GroupLimit: totalControls < OFFICIAL_GROUP_CONTROL_LIMIT,
    headroomTo1000: OFFICIAL_GROUP_CONTROL_LIMIT - totalControls,
    afterScriptsBytes,
    fullGilBytes: fullBytes,
    uiOnlyBytes,
    bytesPerControl: Number((uiOnlyBytes / totalControls).toFixed(1)),
    packageLimitPercent: Number(((fullBytes / PACKAGE_LIMIT_BYTES) * 100).toFixed(2)),
  };
}

// 5. Performance Benchmark: Legacy Per-Layer vs Parent-Container Transform (10 Battle Pets × 36 Layers, 60 Frames)
function runTransformBenchmark(mode) {
  const rendererLua = fs.readFileSync(rendererLuaPath, 'utf8');
  const isLegacy = mode === 'legacy_per_layer';

  const benchDriverLua = isLegacy ? `
local art = require("bench_art_36")
local root = script.object
local stage = root:GetChild("Stage")
local units = {}
local writes = { total = 0, peak_frame = 0, per_frame = 0 }
local frame = 0

local function w_pos(n, x, y) n:SetAnchoredPosition(x, y); writes.per_frame = writes.per_frame + 1 end
local function w_size(n, w, h) n:SetSizeDelta(w, h); writes.per_frame = writes.per_frame + 1 end
local function w_col(n, c) n.imageColor = c; writes.per_frame = writes.per_frame + 1 end

function OnStart()
  local layers = art.dragon_turtle
  for u = 1, 10 do
    local holder = stage:GetChild("U" .. u)
    local bx, by = holder:GetAnchoredPosition()
    local mirrored = u > 5
    local parts = {}
    for i = 1, 36 do
      local node = holder:GetChild("Layer" .. i)
      local img, x, y, w, h, r, g, b, rot = table.unpack(layers[i])
      node:SetActive(true)
      node:SetVisible(true)
      node:SetImage(Enum.ImageSource.StaticReference, img)
      if img == 100001 or img > 100006 then node.imageType = Enum.ImageType.Stretch end
      local px = (mirrored and -x or x) * 1.5
      local py = y * 1.5
      local pw, ph = w * 1.5, h * 1.5
      node:SetAnchoredPosition(px, py)
      node:SetSizeDelta(pw, ph)
      node:SetLocalRotation(0, 0, mirrored and -rot or rot)
      local baseCol = Color(r, g, b, 255)
      node.imageColor = baseCol
      parts[i] = { node = node, x = px, y = py, w = pw, h = ph, r = r, g = g, b = b, col = baseCol }
    end
    units[u] = { holder = holder, bx = bx, by = by, mirrored = mirrored, parts = parts }
  end
  script:EnableUpdate(true)
end

function OnUpdate(dt)
  frame = frame + 1
  writes.per_frame = 0
  local t = frame / 60
  for u = 1, 10 do
    local unit = units[u]
    local dx, dy, sx, sy, flash, opacity = 0, 0, 1, 1, 0, 1
    if u == 1 or u == 6 then
      local dir = u == 1 and 1 or -1
      if frame <= 5 then
        dx = -10 * dir * (frame / 5); dy = 3 * (frame / 5); sx = 0.94; sy = 1.06
      elseif frame <= 11 then
        local k = (frame - 5) / 6
        dx = (-10 + 48 * k) * dir; sx = 1.10; sy = 0.90
      elseif frame <= 16 then
        dx = 24 * dir; sx = 1.16; sy = 0.78; flash = 1.0
      elseif frame <= 24 then
        local k = (frame - 16) / 8
        dx = 24 * (1 - k) * dir; sx = 1 - 0.03 * (1 - k); sy = 1 + 0.04 * (1 - k); flash = 1 - k
      elseif frame <= 36 and u == 6 then
        local k = (frame - 24) / 12
        dy = -8 * k; sx = 1 - 0.14 * k; sy = 1 - 0.28 * k; opacity = 1 - k
      end
    else
      -- Subtle idle breathing bob on remaining 8 pets
      sy = 1 + 0.02 * math.sin(t * 6 + u)
      sx = 1 - 0.015 * math.sin(t * 6 + u)
    end
    w_pos(unit.holder, unit.bx + dx, unit.by + dy)
    w_size(unit.holder, 76 * sx, 76 * sy)
    for i = 1, 36 do
      local p = unit.parts[i]
      w_pos(p.node, p.x * sx, p.y * sy)
      w_size(p.node, p.w * sx, p.h * sy)
      if flash > 0 or opacity < 1 then
        w_col(p.node, Color(
          math.floor(p.r + (255 - p.r) * flash + 0.5),
          math.floor(p.g + (255 - p.g) * flash + 0.5),
          math.floor(p.b + (255 - p.b) * flash + 0.5),
          math.floor(255 * opacity + 0.5)
        ))
      else
        w_col(p.node, p.col)
      end
    end
  end
  writes.total = writes.total + writes.per_frame
  if writes.per_frame > writes.peak_frame then writes.peak_frame = writes.per_frame end
  if frame == 60 then
    print(string.format("BENCH_RESULT:mode=legacy_per_layer,frames=60,total_writes=%d,peak_frame=%d,avg_frame=%.2f",
      writes.total, writes.peak_frame, writes.total / 60))
  end
end
`.trim() + '\n' : `
local renderer = require("turtle_portrait_renderer")
local art = require("bench_art_36")
local root = script.object
local stage = root:GetChild("Stage")

local r = renderer.new({
  scale = 1.5,
  max_layers = 36,
  lookup = art,
  mirror_mode = "scale",
  flash_mode = "overlay",
  fade_mode = ${JSON.stringify(mode === 'parent_transform_only' ? 'transform_only' : 'quantized_alpha')},
  alpha_step = 32,
})

local frame = 0
local peak_frame = 0
local total_writes = 0
local total_skipped = 0
local total_parent = 0
local total_overlay = 0
local total_layer_color = 0

function OnStart()
  for u = 1, 10 do
    local key = "U" .. u
    r:bind_slot(key, stage:GetChild(key))
    r:set_portrait(key, "dragon_turtle", { mirrored = u > 5 })
  end
  r:reset_stats()
  script:EnableUpdate(true)
end

function OnUpdate(dt)
  frame = frame + 1
  local t = frame / 60
  r:reset_stats()
  for u = 1, 10 do
    local key = "U" .. u
    local dx, dy, sx, sy, rz, flash, opacity = 0, 0, 1, 1, 0, 0, 1
    if u == 1 or u == 6 then
      local dir = u == 1 and 1 or -1
      if frame <= 5 then
        dx = -10 * dir * (frame / 5); dy = 3 * (frame / 5); sx = 0.94; sy = 1.06; rz = 6 * dir
      elseif frame <= 11 then
        local k = (frame - 5) / 6
        dx = (-10 + 48 * k) * dir; sx = 1.10; sy = 0.90; rz = -8 * dir
      elseif frame <= 16 then
        dx = 24 * dir; sx = 1.16; sy = 0.78; rz = -10 * dir; flash = 1.0
      elseif frame <= 24 then
        local k = (frame - 16) / 8
        dx = 24 * (1 - k) * dir; sx = 1 - 0.03 * (1 - k); sy = 1 + 0.04 * (1 - k); rz = 4 * (1 - k) * dir; flash = 1 - k
      elseif frame <= 36 and u == 6 then
        local k = (frame - 24) / 12
        dy = -8 * k; sx = 1 - 0.14 * k; sy = 1 - 0.28 * k; rz = 16 * k; opacity = 1 - k
      end
    else
      sy = 1 + 0.02 * math.sin(t * 6 + u)
      sx = 1 - 0.015 * math.sin(t * 6 + u)
    end
    r:set_pose(key, { dx = dx, dy = dy, scaleX = sx, scaleY = sy, rotZ = rz, flash = flash, opacity = opacity })
  end
  local st = r:stats()
  total_writes = total_writes + st.total_writes
  total_skipped = total_skipped + st.skipped_writes
  total_parent = total_parent + st.parent_pos + st.parent_scale + st.parent_rot
  total_overlay = total_overlay + st.overlay_writes
  total_layer_color = total_layer_color + st.layer_color
  if st.total_writes > peak_frame then peak_frame = st.total_writes end
  if frame == 60 then
    print(string.format("BENCH_RESULT:mode=%s,frames=60,total_writes=%d,peak_frame=%d,avg_frame=%.2f,parent=%d,overlay=%d,layer_color=%d,skipped=%d",
      ${JSON.stringify(mode)}, total_writes, peak_frame, total_writes / 60, total_parent, total_overlay, total_layer_color, total_skipped))
  end
end
`.trim() + '\n';

  let mapPath = baseGil;
  if (!isLegacy) {
    mapPath = sceneSave.setClientScript({ mapPath, name: 'turtle_portrait_renderer', source: rendererLua, outputName: mode + '-s1' }, workDir).mapPath;
  }
  mapPath = sceneSave.setClientScript({ mapPath, name: 'bench_art_36', source: benchArtLua, outputName: mode + '-s2' }, workDir).mapPath;
  mapPath = sceneSave.setClientScript({ mapPath, name: 'bench_driver', source: benchDriverLua, outputName: mode + '-s3' }, workDir).mapPath;

  const units = [];
  for (let u = 1; u <= 10; u++) {
    const x = u <= 5 ? -(50 + 100 * (u - 1)) : (50 + 100 * (u - 6));
    units.push(makePortraitControl(`U${u}`, [x, 44], 36, !isLegacy));
  }
  mapPath = sceneSave.addClientUi({
    mapPath,
    name: 'BenchPerf_' + mode,
    script: 'bench_driver',
    controls: [{ name: 'Stage', kind: 'container', position: [0, 0], size: [1200, 664], children: units }],
    outputName: mode + '-ui',
  }, workDir).mapPath;

  const { project, scripts } = readNativeGilForSimulator(mapPath, 'BenchPerf_' + mode);
  const session = simSession.startPlay(project, { scripts, canvasId: 'mobile-16-9', language: 'zh-CN' });
  assert.equal(session.mountError, null, 'mountError: ' + session.mountError);

  const frameTimesMs = [];
  for (let f = 0; f < 60; f++) {
    const t0 = performance.now();
    simSession.stepPlay(session, 1 / 60);
    // Include layout + transform matrix pass (same work simulator/renderer does every frame)
    const boxes = simSession.runtimeLayout(session);
    simSession.runtimeTransforms(session, boxes);
    frameTimesMs.push(performance.now() - t0);
  }
  const snap = simSession.playSnapshot(session, { inspect: false, paint: false });
  const line = snap.logs.map(l => l.text).find(t => t.startsWith('BENCH_RESULT:'));
  assert.ok(line, 'Missing BENCH_RESULT log for ' + mode + ': ' + JSON.stringify(snap.logs));
  const parsed = Object.fromEntries(line.replace('BENCH_RESULT:', '').split(',').map(kv => {
    const [k, v] = kv.split('=');
    return [k, isNaN(Number(v)) ? v : Number(v)];
  }));

  const sorted = [...frameTimesMs].sort((a, b) => a - b);
  const avgMs = frameTimesMs.reduce((a, b) => a + b, 0) / frameTimesMs.length;
  return {
    ...parsed,
    avgFrameMs: Number(avgMs.toFixed(3)),
    p50FrameMs: Number(sorted[Math.floor(sorted.length * 0.5)].toFixed(3)),
    p95FrameMs: Number(sorted[Math.floor(sorted.length * 0.95)].toFixed(3)),
    maxFrameMs: Number(sorted[sorted.length - 1].toFixed(3)),
  };
}

// 6. Verify ART_BIBLE & Recommended Audio IDs against simulator audio-catalog.js
function verifyAudioCatalog() {
  const soundsJson = JSON.parse(fs.readFileSync(path.join(mcpRoot, 'src/scene/media/sounds.json'), 'utf8'));
  const byId = new Map(soundsJson.rows.map(r => [r[0], { name: r[1], category: soundsJson.categories[r[2]] }]));
  const wired = [50916, 50929, 50937, 50917, 50915, 50882, 50936, 51044, 50931, 50888];
  const recommended = [50935, 50940, 50941, 50930, 50942, 50864, 50934, 40113, 40322, 40201, 40203, 51054, 51049];
  const checkList = ids => ids.map(id => {
    const dur = audioDuration(id);
    const meta = byId.get(id);
    assert.ok(dur !== null && meta, `Audio ID ${id} missing from whitelist!`);
    return { id, durationSec: Number(dur.toFixed(3)), category: meta.category, name: meta.name };
  });
  return { wired: checkList(wired), recommended: checkList(recommended) };
}

try {
  const luaVersions = verifyLuaVersions();
  const visualAndSplit = await runVisualAndMultiScriptTest();
  const packageSize = runPackageSizeTest();
  const perfLegacy = runTransformBenchmark('legacy_per_layer');
  const perfParentQuant = runTransformBenchmark('parent_quantized_alpha');
  const perfParentTransformOnly = runTransformBenchmark('parent_transform_only');
  const audio = verifyAudioCatalog();

  const summary = {
    env: { allowLiveWrite: process.env.MILIASTRA_ALLOW_LIVE_WRITE, workDir: keepDir ? workDir : '(auto-cleaned temp)' },
    luaVersions,
    visualAndSplit,
    packageSize,
    performance: {
      legacy_per_layer: perfLegacy,
      parent_quantized_alpha: perfParentQuant,
      parent_transform_only: perfParentTransformOnly,
      writeReductionPct_quantized: Number((((perfLegacy.total_writes - perfParentQuant.total_writes) / perfLegacy.total_writes) * 100).toFixed(2)),
      writeReductionPct_transformOnly: Number((((perfLegacy.total_writes - perfParentTransformOnly.total_writes) / perfLegacy.total_writes) * 100).toFixed(2)),
      peakWriteReductionPct_quantized: Number((((perfLegacy.peak_frame - perfParentQuant.peak_frame) / perfLegacy.peak_frame) * 100).toFixed(2)),
      peakWriteReductionPct_transformOnly: Number((((perfLegacy.peak_frame - perfParentTransformOnly.peak_frame) / perfLegacy.peak_frame) * 100).toFixed(2)),
      frameTimeSpeedup_quantized: Number((perfLegacy.avgFrameMs / perfParentQuant.avgFrameMs).toFixed(2)),
    },
    audioVerifiedCount: audio.wired.length + audio.recommended.length,
    audio,
  };

  if (jsonOnly) {
    console.log(JSON.stringify(summary, null, 2));
  } else {
    console.log('=== Turtle Pack v4 Gate 1 Budget & Render Benchmark ===');
    console.log('Lua standalone:', Object.entries(luaVersions).map(([k, v]) => `${k}=${v.passed ? v.output : 'SKIP'}`).join(' | '));
    console.log(`Multi-script require(): PASSED (${visualAndSplit.multiScriptTotalLuaBytes} B across 5 scripts > 400KB cap; checkClientScripts errors=${visualAndSplit.checkClientErrors})`);
    console.log(`ImageType probe: ${visualAndSplit.imgTypeProbe}`);
    console.log(`Mirror verify: rightEye.dx=${visualAndSplit.mirrorVerify.rightEye.dx}, SetLocalScale(-1,1,1).dx=${visualAndSplit.mirrorVerify.mirrorScaleEye.dx}, SetLocalRotation(0,180,0).dx=${visualAndSplit.mirrorVerify.mirrorRotYEye.dx}`);
    console.log(`Full V4 GIL package: ${packageSize.fullGilBytes} B (${packageSize.packageLimitPercent}% of 20MB), ${packageSize.totalControls} controls (${packageSize.headroomTo1000} headroom under 1000/group limit), ${packageSize.bytesPerControl} B/control`);
    console.log('--- 10 Battle Pets x 36 Layers x 60 Frames Performance ---');
    console.log(`Legacy Per-Layer       : total=${perfLegacy.total_writes} writes, peak=${perfLegacy.peak_frame}/f, avg=${perfLegacy.avg_frame}/f, avgMs=${perfLegacy.avgFrameMs}ms, p95=${perfLegacy.p95FrameMs}ms`);
    console.log(`Parent + QuantAlpha    : total=${perfParentQuant.total_writes} writes (-${summary.performance.writeReductionPct_quantized}%), peak=${perfParentQuant.peak_frame}/f (-${summary.performance.peakWriteReductionPct_quantized}%), avg=${perfParentQuant.avg_frame}/f, avgMs=${perfParentQuant.avgFrameMs}ms (${summary.performance.frameTimeSpeedup_quantized}x faster), p95=${perfParentQuant.p95FrameMs}ms`);
    console.log(`Parent + TransformOnly : total=${perfParentTransformOnly.total_writes} writes (-${summary.performance.writeReductionPct_transformOnly}%), peak=${perfParentTransformOnly.peak_frame}/f (-${summary.performance.peakWriteReductionPct_transformOnly}%), avg=${perfParentTransformOnly.avg_frame}/f, avgMs=${perfParentTransformOnly.avgFrameMs}ms, p95=${perfParentTransformOnly.p95FrameMs}ms`);
    console.log(`Audio whitelist check  : ${summary.audioVerifiedCount}/${summary.audioVerifiedCount} verified (100%)`);
    if (keepDir) console.log(`Visual PNG saved       : ${visualAndSplit.pngPath}`);
  }
} finally {
  if (!keepDir) {
    fs.rmSync(workDir, { recursive: true, force: true });
  }
}
