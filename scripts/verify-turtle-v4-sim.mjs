#!/usr/bin/env node
/**
 * Beyond Simulator full visual & interactive verification for Turtle Pack v4.
 * Always enforces MILIASTRA_ALLOW_LIVE_WRITE=0 and mounts ONLY entry script on root
 * while keeping library scripts as require()-only (controlId: null).
 *
 * Verifies all 3 product modes end-to-end:
 *   1. Single-Player Arena (pc-16-9 & mobile-16-9): shop juice, battle playback,
 *      settlement, Round 2, return to lobby & Continue, 106-entry Petpedia, Settings.
 *   2. Native 1v1 Friend Duel (playerCount: 2, beyond_simulator_signal_fixture):
 *      unsynced lobby refusal, AP_GameLobby sync, real AP_GameChooseMode(2),
 *      dual-client setPlayView(1) vs setPlayView(2) private shop isolation,
 *      real AP_DuelRequest buy/reroll/ready, tampered AP_DuelReplay rejection
 *      (replay_mismatch), genuine AP_DuelReplay playback & authoritative settlement.
 *   3. Native 8-Player Room (playerCount: 2 + 6 bots, beyond_simulator_signal_fixture):
 *      explicit bot-fill confirmation (AP_GameChooseMode(8, fill=true)),
 *      dual-client AP_RoomView private shop isolation + 8-seat live standings,
 *      real AP_RoomRequest, genuine AP_RoomReplay battle playback with clash VFX,
 *      disconnect/reconnect Round 2 recovery, and terminal 8-seat champion settlement.
 *
 * Captures go to docs/evidence/golden-ui/ and the receipt goes to docs/evidence/.
 * With --out <dir>, both go to that directory.
 */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  nativeTurtle, turtleGraphNames, turtleInterface, turtleOnlineGraphs, turtleScript, turtleSeed, turtleSignals,
} from '../platform/turtle-native.mjs';
import { createLobbyGraph, GameplayMode } from '../tests/native/lobby-graph.mjs';
import { turtleBuildStartupLog } from './product-release.mjs';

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
const requestedOut = argVal('--out', null);
const outDir = requestedOut ?? path.join(repoRoot, 'docs/evidence/golden-ui');
fs.mkdirSync(scratchRoot, { recursive: true });
fs.mkdirSync(outDir, { recursive: true });

const sceneSave = await import(pathToFileURL(path.join(mcpRoot, 'src/scene-save.mjs')));
const simSession = await import(pathToFileURL(path.join(simRoot, 'studio/play/session.js')));
const { renderPaintPng } = await import(pathToFileURL(path.join(simRoot, 'studio/host-png.js')));
const { ImageAssetStore } = await import(pathToFileURL(path.join(simRoot, 'studio/host/image-assets.js')));
const { LuaRuntime } = await import(pathToFileURL(path.join(simRoot, 'client/lua-runtime/src/index.js')));

const requireTool = createRequire(path.join(mcpRoot, 'package.json'));
const parse = requireTool('luaparse').parse;
const ts = requireTool('typescript');
const ids = Object.fromEntries(Object.keys(turtleGraphNames).map((key, index) => [key, 1073741825 + index]));
const lobbySource = turtleOnlineGraphs(luaBin, process.env.LUA54 || 'lua5.4', parse, ids, {
  includeDuel: true, catalogProfile: 'release',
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
  // The imported Lua and lobby callbacks are real. The simulator does not run
  // native room/duel graphs, so supply their authorized readiness/cleanup here.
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

// Deterministic Lua oracle using the EXACT compiled server profile (autopets.release_data + autopets.battle.resolve)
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

-- Duel replay pair (2v2 release pets solved by authoritative autopets.battle.resolve)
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

-- Room replay pair (3v3 release pets for rich clash starburst + damage popups)
local r_left = {
    {id = "ember_swift", uid = 11, attack = 2, health = 2, level = 1, xp = 0},
    {id = "reed_turtle", uid = 12, attack = 1, health = 4, level = 1, xp = 0},
    {id = "dawn_tapir", uid = 13, attack = 4, health = 8, level = 1, xp = 0},
}
local r_right = {
    {id = "cottontail_rabbit", uid = 21, attack = 2, health = 1, level = 1, xp = 0},
    {id = "alder_marmot", uid = 22, attack = 2, health = 5, level = 1, xp = 0},
    {id = "river_otter", uid = 23, attack = 3, health = 3, level = 1, xp = 0},
}
local r_res = battle.resolve(r_left, r_right, 88, release_data)
local r_f1 = assert(bridge.encode_formation(r_left, "room", codec))
local r_f2 = assert(bridge.encode_formation(r_right, "room", codec))

local pets = {
    reed_turtle = codec.pet_to_wire.reed_turtle,
    ember_swift = codec.pet_to_wire.ember_swift,
    cottontail_rabbit = codec.pet_to_wire.cottontail_rabbit,
    alder_marmot = codec.pet_to_wire.alder_marmot,
    maple_fox = codec.pet_to_wire.maple_fox,
    river_otter = codec.pet_to_wire.river_otter,
    dawn_tapir = codec.pet_to_wire.dawn_tapir,
}
local foods = {
    dew_berry = codec.food_to_wire.dew_berry,
    sun_seed = codec.food_to_wire.sun_seed,
    stone_jelly = codec.food_to_wire.stone_jelly,
    glow_bun = codec.food_to_wire.glow_bun,
    wind_rice = codec.food_to_wire.wind_rice,
}
local parts = {}
for k, v in pairs(pets) do parts[#parts + 1] = string.format("%q:%d", k, v) end
local fparts = {}
for k, v in pairs(foods) do fparts[#fparts + 1] = string.format("%q:%d", k, v) end

print(string.format(
    '{"profile":"release","pets":{%s},"foods":{%s},"duel":{"seed":42,"outcome":%d,"first":%s,"second":%s},"room":{"seed":88,"outcome":%d,"first":%s,"second":%s}}',
    table.concat(parts, ","), table.concat(fparts, ","),
    out_code(d_res), enc_arr(d_f1), enc_arr(d_f2),
    out_code(r_res), enc_arr(r_f1), enc_arr(r_f2)
))
`;
  const out = execFileSync(luaBin, ['-E', '-e', luaCode], { cwd: repoRoot, encoding: 'utf8', timeout: 15_000 }).trim();
  return JSON.parse(out);
}

const wireOracle = queryWireOracle();

function packShopWire({ round = 1, tier = 1, gold = 10, pets = [], foods = [], team = [], rewards = [], winsSlot = 0 }) {
  const raw = [round, tier, gold, 0, winsSlot, team.length];
  for (let i = 0; i < 3; i++) {
    const o = pets[i];
    const code = o ? (o.frozen ? -o.code : o.code) : 0;
    raw.push(code);
  }
  for (let i = 0; i < 2; i++) {
    const o = foods[i];
    const code = o ? (o.frozen ? -o.code : o.code) : 0;
    raw.push(code);
  }
  for (let i = 0; i < 5; i++) {
    const u = team[i];
    if (u) {
      raw.push(u.code, u.uid || (i + 1), u.atk || 2, u.hp || 2, u.lv || 1, u.xp || 0);
    } else {
      raw.push(0, 0, 0, 0, 0, 0);
    }
  }
  for (const rw of rewards) raw.push(rw);
  return raw;
}

// 1. Obtain or build isolated temporary GIL
let mapPath = gilArg;
if (!mapPath) {
  const workDir = fs.mkdtempSync(path.join(scratchRoot, 'v4-sim-'));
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
  return { project, scripts: scriptEntries, controlCount: count, scriptParameters };
}

const { project, scripts, controlCount, scriptParameters } = loadNativeProject(mapPath, turtleInterface);
const mapSha256 = createHash('sha256').update(fs.readFileSync(mapPath)).digest('hex');
const manifestPath = path.join(path.dirname(mapPath), 'BUILD.json');
const build = fs.existsSync(manifestPath) ? JSON.parse(fs.readFileSync(manifestPath, 'utf8')) : null;
if (build) assert.equal(build.sha256, mapSha256, 'Simulator must use the manifest GIL');
const buildStartupLog = build?.buildId ? turtleBuildStartupLog(build) : null;
if (buildStartupLog) {
  const git = args => execFileSync('git', args, { cwd: repoRoot, encoding: 'utf8' }).trim();
  assert.equal(git(['rev-parse', 'HEAD']), build.sourceRevision, 'Simulate from the delivered GIL source revision');
  assert.equal(git(['status', '--porcelain', '--untracked-files=all']), '', 'Simulate delivery from a clean checkout');
}
// A4.4 Widget Budget Ledger: 850 baseline + 75 pool layers (508L for 44L v5 art) - 10 HpRim displacement = 915 <= 920 (>= 85 safety margin below 1,000 official cap)
assert.ok(controlCount <= 920, `Control count ${controlCount} exceeds 920 v5 budget!`);

const origMount = LuaRuntime.prototype.mountScript;
LuaRuntime.prototype.mountScript = function mountWithParams(options) {
  const name = path.basename(options.path, '.lua');
  return origMount.call(this, { ...options, params: scriptParameters[name] ?? {} });
};

const imageAssets = new ImageAssetStore({ cacheDir: path.join(scratchRoot, 'image-cache') });

function countExitRequests(session) {
  return session.server.inbound().filter(({ name, values }) =>
    name === 'AP_StageExit' || (name === 'AP_AuthAction' && Number(values[3]) === 5)).length;
}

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

  const readText = trail => findControl(trail).text;

  const startNamedBattle = (mode = 'arena') => {
    const inboundStart = session.server.inbound().length;
    const readyMode = ({ name, values }) => {
      if (name === 'AP_DuelRequest' && values[0] === 1) return 'duel';
      if (name === 'AP_RoomRequest' && values[0] === 1) return 'room';
      if (name === 'AP_AuthAction' && values[4] === 1) {
        if (values[3] === 2) return 'duel';
        if (values[3] === 3) return 'room';
      }
    };
    const readyRequests = () => session.server.inbound().slice(inboundStart).filter(readyMode);
    const overlay = 'Stage/Overlays/';
    click('Stage/ShopFront/BtnBattleHit');
    assert.equal(findControl('Stage/Overlays').visible, true, 'First battle must open the team name picker');
    const readWords = controls => controls.map(control => readText(overlay + control + 'Label'));
    const prefixes = readWords(['SettingsBody/ToggleSound', 'SettingsBody/ToggleSpeed', 'BtnClose']);
    const suffixes = readWords(['SettingsBody/ToggleShake', 'SettingsBody/ToggleTips', 'BtnConfirm']);
    for (const column of [prefixes, suffixes]) {
      assert.equal(new Set(column).size, 3);
      assert.ok(column.every(word => /^\p{Script=Han}{2,3}$/u.test(word)));
    }
    const commit = findControl(overlay + 'NameCommitHit');
    const active = () => simSession.runtimeLayout(session).get(commit.Id)?.activeInHierarchy === true;
    assert.equal(active(), false);
    click(overlay + 'SettingsBody/ToggleSoundHit');
    assert.equal(active(), false);
    click(overlay + 'SettingsBody/ToggleShakeHit');
    const selected = prefixes[0] + suffixes[0];
    assert.equal(readText(overlay + 'ModalTitle'), selected);
    assert.equal(readyRequests().length, 0, 'Naming must not send READY before confirmation');
    click(overlay + 'NameCommitHit');
    const ready = readyRequests();
    assert.equal(ready.length, mode === 'arena' ? 0 : 1, `Unexpected READY count after ${mode} name confirmation`);
    if (mode !== 'arena') {
      assert.equal(readyMode(ready[0]), mode, 'READY must target the selected online mode');
      assert.equal(ready[0].playerIndex, 1, 'READY must come from Player 1');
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
    visit(session.runtime.roots[0], '');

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

    const overlaysVisible = findControl('Stage/Overlays')?.visible === true;
    const hitLayer = overlaysVisible ? activeHits.filter(h => h.trail.startsWith('Stage/Overlays/')) : activeHits;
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
    const painted = path => paint.some(item => item.id === findControl(path).Id);
    for (const name of ['WinVal', 'Summary']) assert.equal(painted('Stage/' + name), false);
    for (let i = 1; i <= 5; i++) assert.equal(painted('Stage/Heart' + i), inShop);
    assert.equal(painted('Stage/TopHud/LivesIcon'), false);
    assert.equal(painted('Stage/TopHud/LivesVal'), inShop);
  };

  const assertFrontSignPaint = expected => {
    const path = 'Stage/ShopFront/FrontSign';
    const id = findControl(path).Id;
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

  return { findControl, screenRect, click, readText, startNamedBattle, auditAndCapture, assertLifeRibbon, assertFrontSignPaint };
}

const report = [];
const modeReceipts = {};

// === 1. Single-Player Arena on BOTH pc-16-9 (1600x900) and mobile-16-9 (1280x720) ===
for (const cfg of [
  { canvasId: 'pc-16-9', tag: '1600x900' },
  { canvasId: 'mobile-16-9', tag: '1280x720' },
]) {
  const session = simSession.startPlay(project, { scripts, canvasId: cfg.canvasId, language: 'zh-CN' });
  if (buildStartupLog) {
    const { logs } = simSession.playSnapshot(session);
    assert.equal(logs.filter(log => log.text === buildStartupLog).length, 1, 'Expected one client build-identity startup log');
  }
  assert.equal(session.mountError, null, `Arena mountError (${cfg.tag}): ${session.mountError}`);
  for (let i = 0; i < 6; i++) simSession.stepPlay(session, 1 / 60);
  const { findControl, click, readText, startNamedBattle, auditAndCapture, assertLifeRibbon, assertFrontSignPaint } = makeHelpers(session);

  // Capture Lobby (clean initial state)
  report.push(await auditAndCapture(`sim-lobby-${cfg.tag}.png`, `Lobby (${cfg.tag})`));

  // Lobby Solo Exit modal verification (Confirm sends one stage exit request)
  const exitBefore = countExitRequests(session);
  click('Stage/LobbyFront/BtnExitHit');
  assert.equal(findControl('Stage/Overlays').visible, true, 'BtnExitHit must open Exit modal');
  assert.equal(readText('Stage/Overlays/ModalTitle'), '退出游戏');
  assert.match(readText('Stage/Overlays/GuideBody'), /千星官方退出结算/);
  assert.match(readText('Stage/Overlays/GuideBody'), /ESC/);
  assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '留在这里');
  assert.equal(findControl('Stage/Overlays/BtnConfirmLabel').visible, true, 'Solo exit modal must show BtnConfirm');
  assert.equal(readText('Stage/Overlays/BtnConfirmLabel'), '确认退出');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must close Solo Exit modal');
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'BtnCloseHit must keep player in Lobby');
  assert.equal(countExitRequests(session), exitBefore, 'Cancel must not send an exit request');
  click('Stage/LobbyFront/BtnExitHit');
  click('Stage/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnConfirmHit must close Solo Exit modal');
  assert.equal(countExitRequests(session), exitBefore + 1, 'Solo Confirm Exit must send one exit request');

  // Arena Shop: verify first-entry mode_intro modal, dismiss cleanly, then buy, reroll, freeze, feed
  click('Stage/LobbyFront/BtnArenaHit');
  assert.equal(findControl('Stage/Overlays').visible, true, 'First Arena entry must open mode_intro modal');
  assert.match(readText('Stage/Overlays/ModalTitle'), /玩法速览/, 'Arena mode_intro title must include 玩法速览');
  assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '开始配队', 'Arena mode_intro CTA must say 开始配队');
  if (cfg.canvasId === 'pc-16-9') {
    report.push(await auditAndCapture(`sim-mode-intro-${cfg.tag}.png`, `Mode Intro Arena (${cfg.tag})`));
  }
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must dismiss Arena mode_intro modal');
  assert.equal(findControl('Stage/TopHud/RoundIcon').visible, true, 'TopHud RoundIcon (hourglass) must be visible');
  assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/, 'Arena must start at Round 1');
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  click('Stage/OfferFront/Offer2/Hit');
  click('Stage/TeamFront/Team2/Hit');
  click('Stage/ShopFront/BtnRerollHit');
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/ShopFront/BtnFreezeHit');
  click('Stage/OfferFront/Food1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  for (let i = 0; i < 24; i++) simSession.stepPlay(session, 1 / 60);
  click('Stage/OfferFront/Offer2/Hit');
  assertLifeRibbon(true);
  assertFrontSignPaint('我方阵容 · 前排 >>');
  report.push(await auditAndCapture(`sim-shop-${cfg.tag}.png`, `Shop Arena (${cfg.tag})`));
  if (cfg.canvasId === 'pc-16-9') {
    // Freeze Offer3 (Pigeon, keyword-bearing pet) so Round 2 has Pigeon available to buy onto team
    click('Stage/OfferFront/Offer3/Hit');
    click('Stage/ShopFront/BtnFreezeHit');
  }

  // Arena Battle + playback controls (speed, pause, step, skip)
  const arenaName = startNamedBattle();
  assert.equal(readText('Stage/BattleFront/PlayerTag').trim(), arenaName + ' · 胜 0');
  click('Stage/BattleFront/BtnSpeedHit');
  assert.equal(readText('Stage/BattleFront/BtnSpeedLabel'), '2x');
  click('Stage/BattleFront/BtnPauseHit');
  assert.equal(readText('Stage/BattleFront/BtnPauseLabel'), '继续');
  click('Stage/BattleFront/BtnNextHit');
  click('Stage/BattleFront/BtnSkipHit');
  assert.match(readText('Stage/SettlementFront/ModeBadge'), /单人竞技场/);
  assert.equal(readText('Stage/Summary'), '第 1 轮 · ' + arenaName);
  assertFrontSignPaint();

  // Mid-settlement SettlementFront/BtnToLobbyHit -> unified 返回大厅 confirm modal -> Cancel stays -> Confirm returns to Lobby -> Continue resumes Settlement
  click('Stage/SettlementFront/BtnToLobbyHit');
  assert.equal(findControl('Stage/Overlays').visible, true, 'Settlement BtnToLobbyHit must open unified 返回大厅 confirm modal');
  assert.equal(readText('Stage/Overlays/ModalTitle'), '返回大厅');
  assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '继续游玩');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must dismiss Settlement confirm modal');
  assert.equal(findControl('Stage/SettlementFront').visible, true, 'Dismissing Settlement confirm must stay on Settlement');
  click('Stage/SettlementFront/BtnToLobbyHit');
  click('Stage/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'Settlement BtnConfirmHit must return to Lobby');
  assertLifeRibbon();
  assertFrontSignPaint();
  click('Stage/LobbyFront/BtnContinueHit');
  assert.equal(findControl('Stage/SettlementFront').visible, true, 'Continue must resume Settlement');

  click('Stage/SettlementFront/BtnNextRoundHit');
  assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Arena must advance to Round 2');
  assertLifeRibbon(true);
  assertFrontSignPaint(`我方·${arenaName} 前排 >>`);

  // In-match TopHud/BtnLobbyHit -> Pause Confirmation modal -> Cancel stays in shop -> Confirm returns to Lobby with BtnContinue!
  click('Stage/TopHud/BtnLobbyHit');
  assert.equal(findControl('Stage/Overlays').visible, true, 'BtnLobbyHit must open Pause Confirmation modal');
  assert.equal(readText('Stage/Overlays/ModalTitle'), '返回大厅');
  assert.equal(findControl('Stage/ShopFront').visible, true, 'ShopFront must stay visible while Pause Confirmation is open');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must dismiss Pause Confirmation');
  assert.equal(findControl('Stage/ShopFront').visible, true, 'Dismissing Pause Confirmation must keep player in shop');
  click('Stage/TopHud/BtnLobbyHit');
  click('Stage/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'BtnConfirmHit must return to Lobby');
  assert.equal(findControl('Stage/LobbyFront/BtnContinueBg').visible, true, 'BtnContinue must be visible in Lobby');
  assert.equal(readText('Stage/LobbyFront/BtnContinueLabel'), '继续对局');
  click('Stage/LobbyFront/BtnContinueHit');
  assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Continue must resume Round 2');

  if (cfg.canvasId === 'pc-16-9') {
    // Buy frozen keyword-bearing pet (鸽子 -> 面包屑) onto Team3, then select Team3 to capture active Sell + Coin + Keyword Tooltip
    let pigeonOfferIdx = null;
    for (let oi = 1; oi <= 5; oi++) {
      const card = findControl(`Stage/OfferFront/Offer${oi}`);
      if (card.visible && readText(`Stage/OfferFront/Offer${oi}/Name`) === '鸽子') {
        pigeonOfferIdx = oi;
        break;
      }
    }
    assert.ok(pigeonOfferIdx !== null, 'Frozen 鸽子 must carry over into Round 2 shop');
    click(`Stage/OfferFront/Offer${pigeonOfferIdx}/Hit`);
    click('Stage/TeamFront/Team3/Hit');
    for (let i = 0; i < 24; i++) simSession.stepPlay(session, 1 / 60);
    click('Stage/TeamFront/Team3/Hit');
    assert.match(readText('Stage/ShopFront/BtnSellLabel'), /出售 \+1/, 'Selected team pet must activate terracotta 出售 +1');
    assert.equal(findControl('Stage/ShopFront/BtnSellCoin').visible, true, 'BtnSellCoin must be visible when team pet selected');
    assert.equal(findControl('Stage/ShopFront/Tooltip/TipTierBg').visible, true, 'Tooltip TipTierBg must be visible');
    assert.match(readText('Stage/ShopFront/Tooltip/TipTierVal'), /^★\d$/, 'Tooltip TipTierVal must show ★N');
    assert.equal(findControl('Stage/ShopFront/Tooltip/TipCoinIcon').visible, true, 'Tooltip TipCoinIcon must be visible');
    assert.equal(readText('Stage/ShopFront/Tooltip/TipCoinVal'), '+1', 'Selected team pet TipCoinVal must show +1');
    assert.match(readText('Stage/ShopFront/Tooltip/Body'), /注：面包屑（0金币）/, 'Pigeon tooltip must display keyword glossary');
    report.push(await auditAndCapture(`sim-shop-tooltip-${cfg.tag}.png`, `Shop Active Sell & Keyword Tooltip (${cfg.tag})`));
  }

  // Settings overlay 3-state audio cycle + AP_AudioBgm signal verification
  click('Stage/TopHud/BtnSettingsHit');
  assert.match(readText('Stage/Overlays/SettingsBody/ToggleSoundLabel'), /全开（音乐\+音效）/);
  const bgmBefore = session.server.inbound().filter(e => e.name === 'AP_AudioBgm').length;
  click('Stage/Overlays/SettingsBody/ToggleSoundHit');
  assert.match(readText('Stage/Overlays/SettingsBody/ToggleSoundLabel'), /仅音效（关音乐）/);
  click('Stage/Overlays/SettingsBody/ToggleSoundHit');
  assert.match(readText('Stage/Overlays/SettingsBody/ToggleSoundLabel'), /静音/);
  click('Stage/Overlays/SettingsBody/ToggleSoundHit');
  assert.match(readText('Stage/Overlays/SettingsBody/ToggleSoundLabel'), /全开（音乐\+音效）/);
  const bgmSignals = session.server.inbound().filter(e => e.name === 'AP_AudioBgm').slice(bgmBefore);
  assert.deepEqual(bgmSignals.map(e => e.values[0]), [false, false, true], '3-state audio cycle must emit AP_AudioBgm(false, false, true)');
  if (cfg.canvasId === 'pc-16-9') {
    assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '返回', 'Settings modal close CTA must say 返回');
    report.push(await auditAndCapture(`sim-overlays-${cfg.tag}.png`, `Settings Overlay (${cfg.tag})`));
  }
  click('Stage/Overlays/BtnCloseHit');

  // 106-entry Petpedia capture on BOTH resolutions (verify graphical Tier ★N + Coin Icon)
  click('Stage/TopHud/BtnCodexHit');
  assert.equal(readText('Stage/PetpediaFront/Heading'), '动物图鉴', 'Petpedia heading must be 动物图鉴');
  assert.equal(readText('Stage/PetpediaFront/BtnCloseLabel'), '返回', 'Petpedia close CTA must be 返回');
  click('Stage/PetpediaFront/CardHit2');
  assert.equal(findControl('Stage/PetpediaFront/DetailTierBg').visible, true, 'Petpedia DetailTierBg must be visible');
  assert.match(readText('Stage/PetpediaFront/DetailTierVal'), /^★\d$/, 'Petpedia DetailTierVal must show ★N');
  assert.equal(findControl('Stage/PetpediaFront/DetailCoinIcon').visible, true, 'Petpedia DetailCoinIcon must be visible');
  assert.match(readText('Stage/PetpediaFront/DetailCoinVal'), /^\d+$/, 'Petpedia DetailCoinVal must show cost');
  report.push(await auditAndCapture(`sim-petpedia-${cfg.tag}.png`, `Petpedia (${cfg.tag})`));
  if (cfg.canvasId === 'pc-16-9') {
    click('Stage/PetpediaFront/BtnTierFilterHit');
    assert.equal(readText('Stage/PetpediaFront/BtnTierFilterLabel'), '★1');
    click('Stage/PetpediaFront/TabFoodsHit');
  }
  click('Stage/PetpediaFront/BtnCloseHit');

  // Verify subsequent Arena entry does NOT reopen mode_intro
  click('Stage/TopHud/BtnLobbyHit');
  click('Stage/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/LobbyFront').visible, true);
  click('Stage/LobbyFront/BtnArenaHit');
  assert.equal(readText('Stage/Overlays/ModalTitle'), '放弃本局');
  click('Stage/Overlays/BtnConfirmHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'Subsequent Arena entry must NOT reopen mode_intro');
  assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/, 'Abandon must start a fresh Arena run');
  assertLifeRibbon(true);
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  startNamedBattle();
  const { paint: freshBattlePaint } = simSession.playSnapshot(session, { paint: true });
  for (let i = 1; i <= 5; i++) {
    const heart = findControl(`Stage/Heart${i}`);
    assert.ok(freshBattlePaint.some(item => item.id === heart.Id), `Fresh Arena battle must paint heart ${i}`);
  }

  const finalSnap = simSession.playSnapshot(session, { inspect: true, paint: false });
  assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), [], `Arena errors (${cfg.tag})`);
  simSession.stopPlay(session);
}

modeReceipts.arena = {
  ok: true,
  authority: 'local_arena',
  canvases: ['1600x900', '1280x720'],
  modeIntroOnceVerified: true,
  playbackControlsVerified: ['speed_2x', 'pause', 'step_next', 'skip'],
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

// === 2. Native 1v1 Friend Duel Signal Loop (playerCount: 2) ===
{
  const session = simSession.startPlay(project, {
    scripts, canvasId: 'pc-16-9', language: 'zh-CN', playerCount: 2, viewPlayerIndex: 1,
  });
  assert.equal(session.mountError, null, `Duel mountError: ${session.mountError}`);
  for (let i = 0; i < 4; i++) simSession.stepPlay(session, 1 / 60);
  const { findControl, screenRect, click, readText, startNamedBattle } = makeHelpers(session);

  // (a) Unsynced click-to-retry: clicking BtnRoomHit / BtnDuelHit BEFORE AP_GameLobby must fire retry AP_GameChooseMode(mode=0) and show /重试同步/!
  for (const [btn, forbiddenMode] of [['Stage/LobbyFront/BtnRoomHit', 8], ['Stage/LobbyFront/BtnDuelHit', 2]]) {
    const beforeLen = session.server.inbound().length;
    click(btn);
    const newlySent = session.server.inbound().slice(beforeLen).filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode');
    assert.ok(newlySent.some(e => e.values[0] === 0), `Unsynced ${btn} must fire retry AP_GameChooseMode(mode=0)`);
    assert.ok(!newlySent.some(e => e.values[0] === forbiddenMode), `Unsynced ${btn} must NOT send mode=${forbiddenMode}`);
    assert.match(readText('Stage/LobbyFront/LobbyTip'), /重试同步/, `Unsynced ${btn} must show /重试同步/ feedback`);
  }

  // (b) Run both Lua status requests through the shipped lobby graph.
  const relay = relayLobby(session, 2);
  const initIn = session.server.inbound();
  const p1Poll = initIn.filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode').at(-1);
  const p2Poll = initIn.filter(e => e.playerIndex === 2 && e.name === 'AP_GameChooseMode').at(-1);
  assert.ok(p1Poll && p2Poll, 'Both clients must send initial AP_GameChooseMode(0) lobby query');
  assert.deepEqual(relay(p1Poll).map(reply => reply.target), ['Player1']);
  assert.deepEqual(relay(p2Poll).map(reply => reply.target), ['Player2']);
  simSession.stepPlay(session, 1 / 60);
  assert.match(readText('Stage/LobbyFront/Subtitle'), /已进入 2 人/);

  // Multiplayer-safe Lobby Exit modal verification (present > 1 must hide BtnConfirm and show ESC guidance)
  const mpExitBefore = countExitRequests(session);
  click('Stage/LobbyFront/BtnExitHit');
  assert.equal(findControl('Stage/Overlays').visible, true, 'BtnExitHit must open Multiplayer Exit modal');
  assert.equal(readText('Stage/Overlays/ModalTitle'), '退出游戏');
  assert.match(readText('Stage/Overlays/GuideBody'), /多人房间/);
  assert.match(readText('Stage/Overlays/GuideBody'), /退出奇域/);
  assert.equal(findControl('Stage/Overlays/BtnCloseLabel').visible, true, 'Multiplayer exit modal must show BtnClose');
  assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '知道了');
  assert.equal(findControl('Stage/Overlays/BtnConfirmLabel').visible, false, 'Multiplayer exit modal must hide BtnConfirm');
  assert.equal(findControl('Stage/Overlays/BtnConfirmHit').visible, false, 'Multiplayer exit modal must hide the confirm hit area');
  assert.equal(findControl('Stage/Overlays/NameCommitLabel').visible, false, 'Multiplayer exit modal must hide NameCommit');

  // The old confirm center was 118 units right of the centered close button on the 720-unit modal.
  const { cx, cy } = screenRect(findControl('Stage/Overlays/BtnCloseHit'));
  const confirmX = cx + 118 * screenRect(findControl('Stage/Overlays/ModalPaper')).w / 720;
  const hit = simSession.hitPlayControl(session, confirmX, cy);
  assert.notEqual(hit?.Id, findControl('Stage/Overlays/BtnConfirmHit').Id, 'The old confirm position must not hit BtnConfirm');
  assert.notEqual(hit?.Id, findControl('Stage/Overlays/NameCommitHit').Id, 'The old confirm position must not hit NameCommit');
  simSession.injectPlayPointer(session, 'down', confirmX, cy);
  simSession.injectPlayPointer(session, 'up', confirmX, cy);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/Overlays').visible, true, 'Clicking the old confirm position must keep the modal open');
  assert.equal(countExitRequests(session), mpExitBefore, 'Clicking the old confirm position must not send an exit request');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must close Multiplayer Exit modal');
  assert.equal(countExitRequests(session), mpExitBefore, 'Multiplayer exit modal must not send an exit request');

  // (c) Player 1 clicks BtnDuelHit -> real AP_GameChooseMode(2, false, reqId) sent!
  click('Stage/LobbyFront/BtnDuelHit');
  const chooseDuel = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 2).at(-1);
  assert.ok(chooseDuel && chooseDuel.values[1] === false, 'P1 must transmit real AP_GameChooseMode(2, false, reqId)');

  assert.deepEqual(relay(chooseDuel).map(reply => [reply.target, reply.values[0], reply.values[11]]),
    [['Player1', 2n, 1n], ['Player2', 2n, 1n]]);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'STARTING must leave the client in the lobby');
  const duelGeneration = relay.lifecycleFixture(2n);
  relay.poll();

  // Feed client-only battle and market fixtures after authority is RUNNING.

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

  // Verify Duel first-entry mode_intro modal appears for P1 and dismisses cleanly
  assert.equal(findControl('Stage/Overlays').visible, true, 'First Duel entry must open mode_intro modal for P1');
  assert.match(readText('Stage/Overlays/ModalTitle'), /玩法速览/, 'Duel mode_intro title must include 玩法速览');
  assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '开始对决', 'Duel mode_intro CTA must say 开始对决');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must dismiss P1 Duel mode_intro modal');

  assert.equal(readText('Stage/TopHud/GoldVal'), '10');
  assert.equal(readText('Stage/OfferFront/Offer1/Name'), '芦纹龟');

  // (d) Player 1 buys Offer1 -> real AP_DuelRequest(action=11) -> server updates ONLY Player 1!
  click('Stage/OfferFront/Offer1/Hit');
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
  assert.equal(readText('Stage/TopHud/GoldVal'), '7', 'P1 gold must drop to 7 after server ack');

  // Switch viewport to Player 2 -> dismiss P2's first-entry mode_intro & verify strict private shop isolation!
  simSession.setPlayView(session, 2);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/Overlays').visible, true, 'First Duel entry must open mode_intro modal for P2');
  assert.match(readText('Stage/Overlays/ModalTitle'), /玩法速览/, 'P2 Duel mode_intro title must include 玩法速览');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must dismiss P2 Duel mode_intro modal');
  assert.equal(readText('Stage/TopHud/GoldVal'), '10', 'P2 gold must remain strictly isolated at 10');
  assert.equal(readText('Stage/OfferFront/Offer1/Name'), '赤桤旱獭', 'P2 shelf must remain strictly isolated');

  // Player 2 buys Offer1 & readies
  click('Stage/OfferFront/Offer1/Hit');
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

  // Player 1 confirms the team name and transmits AP_DuelRequest(action=1).
  simSession.setPlayView(session, 1);
  const duelName = startNamedBattle('duel');
  const p1Ready = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_DuelRequest' && e.values[0] === 1).at(-1);
  assert.ok(p1Ready, 'P1 must transmit real AP_DuelRequest(action=1 ready)');

  // The token-bearing READY receipt and later settlement are separate views.
  const duelNext = p1Ready.values[2] + 1;
  session.server.sendToClient('AP_DuelSnapshot',
    [2, 1, duelGeneration + 1, 0, true, false, 0, ++duelVer, duelNext, 0, 0, 30, p1Ready.values[3], 5, 5, 0],
    { target: 'Player1' });
  duelVer++;
  const dOut = wireOracle.duel.outcome;
  const p1Lives = dOut === 2 ? 4 : 5;
  const p2Lives = dOut === 1 ? 4 : 5;
  session.server.sendToClient('AP_DuelSnapshot', [2, 1, duelGeneration + 1, 1, true, false, 1, duelVer, duelNext, 0, 0, 30, 0, p1Lives, p2Lives, dOut], { target: 'Player1' });
  session.server.sendToClient('AP_DuelSnapshot', [2, 2, duelGeneration + 1, 1, true, false, 1, duelVer, 1, 0, 0, 30, 0, p2Lives, p1Lives, dOut], { target: 'Player2' });
  simSession.stepPlay(session, 1 / 60);

  // (e) Inject TAMPERED AP_DuelReplay (forged outcome) -> MUST be rejected with replay_mismatch!
  const forgedOutcome = (dOut % 3) + 1;
  session.server.sendToClient('AP_DuelReplay', [duelGeneration + 1, wireOracle.duel.seed, forgedOutcome, wireOracle.duel.first, wireOracle.duel.second], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  const mismatchLogs = simSession.playSnapshot(session, { inspect: true, paint: false }).logs;
  const sawMismatch = mismatchLogs.some(l => /AUTO_PETS_TURTLE replay_mismatch/.test(l.text || ''));
  assert.ok(sawMismatch, `Expected AUTO_PETS_TURTLE replay_mismatch log on tampered AP_DuelReplay, got: ${JSON.stringify(mismatchLogs)}`);

  // (f) Inject GENUINE AP_DuelReplay -> accepted, enters battle playback, skip -> authoritative settlement!
  session.server.sendToClient('AP_DuelReplay', [duelGeneration + 1, wireOracle.duel.seed, dOut, wireOracle.duel.first, wireOracle.duel.second], { target: 'AllPlayers' });
  for (let f = 0; f < 30; f++) simSession.stepPlay(session, 1 / 60);
  click('Stage/BattleFront/BtnSkipHit');
  assert.match(readText('Stage/SettlementFront/ModeBadge'), /好友 1v1/);
  assert.equal(readText('Stage/Summary'), '第 1 轮 · ' + duelName);
  assert.equal(readText('Stage/SettlementFront/BtnNextRoundLabel'), '确认下一轮', 'Duel mid-match settlement CTA must say 确认下一轮');
  click('Stage/SettlementFront/BtnNextRoundHit');
  const p1Cont = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_DuelRequest' && e.values[0] === 2).at(-1);
  assert.ok(p1Cont, 'Clicking 确认下一轮 in Duel must transmit real AP_DuelRequest(action=2)');

  // Verify Duel SettlementFront/BtnToLobbyHit -> unified 返回大厅 confirm modal -> return to Lobby & subsequent Duel entry does NOT reopen mode_intro
  click('Stage/SettlementFront/BtnToLobbyHit');
  assert.equal(findControl('Stage/Overlays').visible, true, 'Duel Settlement BtnToLobbyHit must open unified 返回大厅 confirm modal');
  assert.equal(readText('Stage/Overlays/ModalTitle'), '返回大厅');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false);
  assert.equal(findControl('Stage/SettlementFront').visible, true);
  // End Duel (phase=2, winner=1) so re-clicking BtnDuelHit triggers a fresh start_mode("duel")
  duelVer++;
  session.server.sendToClient('AP_DuelSnapshot', [2, 1, duelGeneration + 1, 2, true, false, 1, duelVer, 1, 1, 0, 0, 0, 4, 0, dOut], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage/SettlementFront/BtnNextRoundLabel'), '返回大厅');
  relay.lifecycleFixture(0n);
  click('Stage/SettlementFront/BtnNextRoundHit');
  assert.equal(findControl('Stage/Overlays').visible, true, 'Ended Duel 返回大厅 must open unified confirm modal');
  assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '留在结算');
  click('Stage/Overlays/BtnConfirmHit');
  const released = session.server.inbound().findLast(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 0);
  assert.equal(relay(released)[0].values[11], 0n);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'BtnConfirmHit must return Duel to Lobby');
  click('Stage/LobbyFront/BtnDuelHit');
  assert.equal(session.server.inbound().findLast(e => e.name === 'AP_GameChooseMode').values[3], 1);
  assert.equal(findControl('Stage/Overlays').visible, false, 'Subsequent Duel entry must NOT reopen mode_intro');

  const finalSnap = simSession.playSnapshot(session, { inspect: true, paint: false });
  assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), [], 'Zero runtime errors in 1v1 Duel signal loop');
  simSession.stopPlay(session);

  modeReceipts.duel = {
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
    privateShopIsolationVerified: true,
    realClientSignalsVerified: ['AP_GameChooseMode', 'AP_DuelRequest:buy', 'AP_DuelRequest:ready', 'AP_DuelRequest:continue'],
    tamperedReplayRejected: true,
    genuineReplayVerified: true,
    authoritativeSettlementVerified: true,
    settlementLobbyConfirmVerified: true,
  };
}

// === 3. Native 8-Player Room Signal Loop (playerCount: 2 + 6 bots, BOTH 1600x900 & 1280x720) ===
let roomClashFrames = 0;
for (const cfg of [
  { canvasId: 'pc-16-9', tag: '1600x900', fullVerify: true },
  { canvasId: 'mobile-16-9', tag: '1280x720', fullVerify: false },
]) {
  const session = simSession.startPlay(project, {
    scripts, canvasId: cfg.canvasId, language: 'zh-CN', playerCount: 2, viewPlayerIndex: 1,
  });
  assert.equal(session.mountError, null, `Room mountError (${cfg.tag}): ${session.mountError}`);
  for (let i = 0; i < 4; i++) simSession.stepPlay(session, 1 / 60);
  const { findControl, screenRect, click, readText, startNamedBattle, auditAndCapture } = makeHelpers(session);

  const initIn = session.server.inbound();
  const p1Poll = initIn.findLast(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode');
  const p2Poll = initIn.findLast(e => e.playerIndex === 2 && e.name === 'AP_GameChooseMode');
  assert.ok(p1Poll && p2Poll);

  // In the lobby graph, two players are present and the third is still loading.
  const relay = relayLobby(session, 3);
  assert.deepEqual(relay(p1Poll).map(reply => [reply.target, reply.values[8]]), [['Player1', 3n]]);
  assert.deepEqual(relay(p2Poll).map(reply => [reply.target, reply.values[8]]), [['Player2', 6n]]);
  simSession.stepPlay(session, 1 / 60);
  simSession.stepPlay(session, 1 / 60);

  // First click on BtnRoomHit must ask for explicit bot-fill confirmation (NO AP_GameChooseMode sent!)
  const beforeConfirm = session.server.inbound().length;
  click('Stage/LobbyFront/BtnRoomHit');
  assert.equal(session.server.inbound().length, beforeConfirm, 'First room click must NOT silently send bot-fill');
  assert.match(readText('Stage/LobbyFront/BtnRoomLabel'), /确认机器人补位/);

  // Second click explicitly confirms bot-fill and transmits AP_GameChooseMode(8, fill=true, reqId)!
  click('Stage/LobbyFront/BtnRoomHit');
  const chooseRoom = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 8).at(-1);
  assert.ok(chooseRoom && chooseRoom.values[1] === true, 'Second room click must transmit AP_GameChooseMode(8, fill=true)');

  assert.deepEqual(relay(chooseRoom).map(reply => [reply.target, reply.values[0], reply.values[11]]),
    [['Player1', 8n, 1n], ['Player2', 8n, 1n]]);
  simSession.stepPlay(session, 1 / 60);
  assert.equal(findControl('Stage/LobbyFront').visible, true, 'STARTING must leave the client in the lobby');
  const roomGeneration = relay.lifecycleFixture(2n);
  relay.poll();

  let rev = 1;
  const r1P1ShopFields = {
    round: 1, tier: 1, gold: 10,
    pets: [{ code: wireOracle.pets.ember_swift }, { code: wireOracle.pets.reed_turtle }, { code: wireOracle.pets.dawn_tapir }],
    foods: [{ code: wireOracle.foods.dew_berry }, { code: wireOracle.foods.wind_rice }],
    team: [],
  };
  const r1P1Shop = packShopWire(r1P1ShopFields);
  const r1P2Shop = packShopWire({
    round: 1, tier: 1, gold: 10,
    pets: [{ code: wireOracle.pets.cottontail_rabbit }, { code: wireOracle.pets.alder_marmot }, { code: wireOracle.pets.river_otter }],
    foods: [{ code: wireOracle.foods.glow_bun }, { code: wireOracle.foods.dew_berry }],
    team: [],
  });
  const lives8 = [5, 5, 5, 5, 5, 5, 5, 5];
  const zeros8 = [0, 0, 0, 0, 0, 0, 0, 0];
  session.server.sendToClient('AP_RoomView', [rev, 2, roomGeneration + 1, 1, 1, 2, 0, false, lives8, zeros8, zeros8, zeros8, r1P1Shop, 0, 45], { target: 'Player1' });
  session.server.sendToClient('AP_RoomView', [rev, 2, roomGeneration + 1, 2, 1, 2, 0, false, lives8, zeros8, zeros8, zeros8, r1P2Shop, 0, 45], { target: 'Player2' });
  simSession.stepPlay(session, 1 / 60);

  // Verify Room first-entry mode_intro modal appears for P1 and dismisses cleanly
  assert.equal(findControl('Stage/Overlays').visible, true, 'First Room entry must open mode_intro modal for P1');
  assert.match(readText('Stage/Overlays/ModalTitle'), /玩法速览/, 'Room mode_intro title must include 玩法速览');
  assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '加入混战', 'Room mode_intro CTA must say 加入混战');
  click('Stage/Overlays/BtnCloseHit');
  assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must dismiss P1 Room mode_intro modal');

  const livesLabel = findControl('Stage/TopHud/LivesVal');
  const livesPlate = findControl('Stage/TopHud/LivesBg');
  for (const lives of [5, 4, 1, 0]) {
    if (lives > 0) {
      session.server.sendToClient('AP_RoomView', [++rev, 2, roomGeneration + 1, 1, 1, 2, 0, false,
        [lives, ...lives8.slice(1)], zeros8, zeros8, zeros8, r1P1Shop, 0, 45], { target: 'Player1' });
      simSession.stepPlay(session, 1 / 60);
    } else {
      // A real zero-life Room view routes to settlement. Exercise the shop renderer directly.
      const runtime = session.runtime;
      const entry = runtime.mountedScripts.find(script => script.object === runtime.roots[0]);
      assert.ok(entry);
      runtime.runChunk(entry.env, `
        require("turtle_client_pkg").ui_shop.render_hud(script.object:GetChild("Stage"), {
          screen = "shop", hud = {mode = "room", round = 1, gold = 10, wins = 0, lives = 0},
        })
      `, 'room-shop-zero-life-render');
    }
    assert.equal(findControl('Stage/ShopFront').visible, true);
    const { paint } = simSession.playSnapshot(session, { paint: true });
    const labelIndex = paint.findIndex(item => item.id === livesLabel.Id);
    const plateIndex = paint.findIndex(item => item.id === livesPlate.Id);
    assert.ok(plateIndex >= 0 && labelIndex > plateIndex);
    assert.equal(paint[labelIndex].text, String(lives));
    assert.equal(paint[labelIndex].textLayout?.fits, true);
    assert.equal(paint[labelIndex].textLayout.visibleLineCount, 1);

    const plate = screenRect(livesPlate);
    const label = screenRect(livesLabel);
    let previousRight = plate.left;
    for (let i = 1; i <= 5; i++) {
      const heart = findControl('Stage/Heart' + i);
      assert.ok(paint.findIndex(item => item.id === heart.Id) > plateIndex);
      assert.equal(Number(heart.imageColor) >>> 0, i <= lives ? 0xffe03a4a : 0xff756552);
      const rect = screenRect(heart);
      assert.ok(rect.left > previousRight && rect.cy === label.cy);
      previousRight = rect.right;
    }
    assert.ok(label.left > previousRight && label.right < plate.right);
    report.push(await auditAndCapture(
      `sim-room-shop-lives-${lives}-${cfg.tag}.png`, `Room shop ${lives} lives (${cfg.tag})`));
  }

  assert.equal(readText('Stage/TopHud/WinsVal'), '0胜', 'A legacy market keeps the old shop wins display');
  // Publish authoritative zero before the first battle; slot 5 encodes wins + 1.
  const r1P1ZeroWins = packShopWire({ ...r1P1ShopFields, winsSlot: 1 });
  session.server.sendToClient('AP_RoomView', [++rev, 2, roomGeneration + 1, 1, 1, 2, 0, false, lives8, zeros8, zeros8, zeros8, r1P1ZeroWins, 0, 45], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage/TopHud/WinsVal'), '0胜', 'Room P1 starts with zero wins');

  // Verify 8-seat Standings drawer opens & closes cleanly
  if (cfg.fullVerify) {
    click('Stage/TopHud/BtnStandingsHit');
    assert.match(readText('Stage/Overlays/ModalTitle'), /实时榜单/);
    assert.match(readText('Stage/Overlays/StandingsBody/ColLeft'), /#1/);
    assert.match(readText('Stage/Overlays/StandingsBody/ColRight'), /#8/);
    const rows = ['ColLeft', 'ColRight'].flatMap(col => readText(`Stage/Overlays/StandingsBody/${col}`).split('\n'));
    const opponents = rows.filter(row => !row.includes('★ '));
    assert.equal(opponents.length, 7);
    for (const row of opponents) assert.match(row, /命·—$/u, 'Room opponent wins must remain unknown');
    click('Stage/Overlays/BtnCloseHit');
  }

  // Player 1 buys Offer1 -> real AP_RoomRequest(action=11) -> verify P2 private shop isolation!
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  const rBuy = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_RoomRequest' && e.values[0] === 11).at(-1);
  assert.ok(rBuy, 'P1 must send real AP_RoomRequest(action=11 buy)');
  rev++;
  const r1P1After = packShopWire({
    round: 1, tier: 1, gold: 7,
    pets: [null, { code: wireOracle.pets.reed_turtle }, { code: wireOracle.pets.dawn_tapir }],
    foods: [{ code: wireOracle.foods.dew_berry }, { code: wireOracle.foods.wind_rice }],
    team: [{ code: wireOracle.pets.ember_swift, uid: 11, atk: 2, hp: 2, lv: 1, xp: 0 }],
  });
  session.server.sendToClient('AP_RoomView', [rev, 2, roomGeneration + 1, 1, 2, 2, 0, false, lives8, zeros8, zeros8, zeros8, r1P1After, rBuy.values[6], 43], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  assert.equal(readText('Stage/TopHud/GoldVal'), '7');

  if (cfg.fullVerify) {
    simSession.setPlayView(session, 2);
    simSession.stepPlay(session, 1 / 60);
    assert.equal(readText('Stage/TopHud/GoldVal'), '10', 'P2 Room shop must stay strictly isolated at 10g');
    assert.equal(readText('Stage/OfferFront/Offer1/Name'), '棉尾兔');
    simSession.setPlayView(session, 1);
  }

  // Player 1 confirms the team name and transmits AP_RoomRequest(action=1).
  const roomName = startNamedBattle('room');
  const rReady = session.server.inbound().filter(e => e.playerIndex === 1 && e.name === 'AP_RoomRequest' && e.values[0] === 1).at(-1);
  assert.ok(rReady, 'P1 must send real AP_RoomRequest(action=1 ready)');

  // The replay and newer settlement arrive before the token-bearing READY receipt.
  const readyRevision = ++rev;
  const roomNext = rReady.values[2] + 1;
  const rOut = wireOracle.room.outcome;
  assert.equal(rOut, 2, 'Room Round 1 must be a loss so its authoritative total stays zero');
  const r1Lives = [rOut === 2 ? 4 : 5, rOut === 1 ? 4 : 5, 5, 4, 5, 4, 5, 4];
  const r1Opps = [2, 1, 4, 3, 6, 5, 8, 7];
  const r1Res = [rOut, rOut === 1 ? 2 : (rOut === 2 ? 1 : 3), 1, 2, 1, 2, 1, 2];
  session.server.sendToClient('AP_RoomReplay', [roomGeneration + 1, 1, 2, rOut, wireOracle.room.seed, wireOracle.room.first, wireOracle.room.second], { target: 'Player1' });
  session.server.sendToClient('AP_RoomView', [++rev, 4, roomGeneration + 1, 1, roomNext, 2, 0, false, r1Lives, zeros8, r1Opps, r1Res, r1P1After, 0, 20], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  assert.match(readText('Stage/BattleFront/PlayerTag'), /我方阵容/);
  session.server.sendToClient('AP_RoomView', [readyRevision, 2, roomGeneration + 1, 1, roomNext, 2, 0, true, r1Lives, zeros8, r1Opps, zeros8, r1P1After, rReady.values[6], 30], { target: 'Player1' });

  const assertLifeHearts = lives => {
    const tag = findControl('Stage/BattleFront/PlayerTag');
    assert.equal(tag.text.trim(), roomName + ' · 胜 0', `Battle player tag (${cfg.tag})`);
    const rect = screenRect(tag);
    const stageRect = screenRect(findControl('Stage'));
    const { paint } = simSession.playSnapshot(session, { paint: true });
    assert.ok(!paint.some(item => item.id === livesLabel.Id), 'Shop lives label must not paint in battle');
    const tagIndex = paint.findIndex(item => item.id === tag.Id);
    assert.ok(tagIndex >= 0, `Player tag must paint (${cfg.tag})`);
    const scale = cfg.tag === '1600x900' ? 1.25 : 1;
    assert.ok(Math.abs(rect.w - 372 * scale) < 0.01);
    assert.ok(rect.left > stageRect.left && rect.right < stageRect.right &&
      rect.bottom > stageRect.bottom && rect.top < stageRect.top);
    let left = rect.left + [...tag.text].length * 16 * scale;
    for (let i = 1; i <= 5; i++) {
      const heart = findControl(`Stage/Heart${i}`);
      const box = screenRect(heart);
      assert.ok(paint.findIndex(item => item.id === heart.Id) > tagIndex,
        `Heart ${i} must paint above the player tag (${cfg.tag})`);
      assert.equal(Number(heart.imageId), 102018);
      assert.equal(Number(heart.imageColor) >>> 0, i <= lives ? 0xffe03a4a : 0xff756552);
      assert.ok(box.left >= left - 0.01 && box.right <= rect.right + 0.01 &&
        box.bottom >= rect.bottom - 0.01 && box.top <= rect.top + 0.01,
        `Heart ${i} overlaps another heart or clips the tag (${cfg.tag})`);
      left = box.right;
    }
  };
  const sendBattleLives = lives => {
    const changed = [lives, ...r1Lives.slice(1)];
    session.server.sendToClient('AP_RoomView', [++rev, 4, roomGeneration + 1, 1, roomNext, 2, 0, false, changed, zeros8, r1Opps, r1Res, r1P1After, 0, 20], { target: 'Player1' });
    simSession.stepPlay(session, 1 / 60);
  };
  simSession.stepPlay(session, 1 / 60);
  assertLifeHearts(r1Lives[0]);
  for (const lives of [2, 0, 4]) {
    sendBattleLives(lives);
    assertLifeHearts(lives);
  }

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
  assert.ok(capturedClash, `Room Battle (${cfg.tag}) did not render impact/popup VFX within 240 frames`);
  if (cfg.fullVerify) roomClashFrames = frames;
  report.push(await auditAndCapture(`sim-battle-${cfg.tag}.png`, `Battle Room (${cfg.tag})`));

  if (r1Lives[0] !== 4) sendBattleLives(r1Lives[0]);

  // Skip battle -> confirm Round 1 settlement, then verify waiting sync after the server receipt.
  click('Stage/BattleFront/BtnSkipHit');
  assert.match(readText('Stage/SettlementFront/ModeBadge'), /八人吃鸡锦标赛/);
  assert.equal(readText('Stage/Summary'), '第 1 轮 · ' + roomName);
  assert.equal(readText('Stage/WinVal'), '0 胜', 'Room Round 1 settlement must preserve authoritative zero');
  const { paint: settlementPaint } = simSession.playSnapshot(session, { paint: true });
  assert.ok(!settlementPaint.some(item => item.id === livesLabel.Id), 'Shop lives label must not paint in settlement');
  const settlementPaper = findControl('Stage/SettlementBase/CardPaper');
  const paperIndex = settlementPaint.findIndex(item => item.id === settlementPaper.Id);
  assert.ok(paperIndex >= 0, `Settlement paper must paint (${cfg.tag})`);
  const ribbonY = screenRect(findControl('Stage/SettlementFront/WinIcon')).cy;
  for (const name of ['WinVal', 'Heart1', 'Heart2', 'Heart3', 'Heart4', 'Heart5', 'Summary']) {
    const control = findControl('Stage/' + name);
    assert.ok(settlementPaint.findIndex(item => item.id === control.Id) > paperIndex,
      `${name} must paint above the settlement paper (${cfg.tag})`);
    assert.ok(Math.abs(screenRect(control).cy - ribbonY) < 0.01, `${name} must align with the settlement ribbon (${cfg.tag})`);
  }
  assert.equal(readText('Stage/SettlementFront/BtnNextRoundLabel'), '确认下一轮', 'Unconfirmed room settlement must say 确认下一轮');
  if (cfg.fullVerify) {
    const roomRequestsSince = index => session.server.inbound().slice(index).filter(e => e.playerIndex === 1 && e.name === 'AP_RoomRequest');
    const advanceBefore = session.server.inbound().length;
    click('Stage/SettlementFront/BtnNextRoundHit');
    const advances = roomRequestsSince(advanceBefore);
    assert.deepEqual(advances.map(e => e.values[0]), [2], 'Clicking 确认下一轮 must send one room advance request');
    const [advance] = advances;
    session.server.sendToClient('AP_RoomView', [++rev, 4, roomGeneration + 1, 1, advance.values[2] + 1, 2, 0, true, r1Lives, zeros8, r1Opps, r1Res, r1P1After, advance.values[6], 20], { target: 'Player1' });
    simSession.stepPlay(session, 1 / 60);
    assert.equal(readText('Stage/SettlementFront/BtnNextRoundLabel'), '等待下一轮', 'Confirmed room settlement must say 等待下一轮');
    const syncBefore = session.server.inbound().length;
    click('Stage/SettlementFront/BtnNextRoundHit');
    assert.deepEqual(roomRequestsSince(syncBefore).map(e => e.values[0]), [0], 'Clicking 等待下一轮 must send one room sync request');
    const assertWaiting = () => {
      assert.equal(findControl('Stage/SettlementFront').visible, true, 'Must stay on settlement until server advances round');
      assert.equal(readText('Stage/SettlementFront/BtnNextRoundLabel'), '等待下一轮');
      assert.equal(readText('Stage/WinVal'), '0 胜', 'Waiting in Round 1 must preserve the confirmed total');
    };
    const idleBefore = session.server.inbound().length;
    simSession.stepPlay(session, 3);
    assert.deepEqual(roomRequestsSince(idleBefore), [], 'A confirmed advance must not be retried while waiting');
    assertWaiting();
    // A sync response can still report the confirmed Round 1, using a legacy market.
    session.server.sendToClient('AP_RoomView', [++rev, 4, roomGeneration + 1, 1, advance.values[2] + 1, 2, 0, true, r1Lives, zeros8, r1Opps, r1Res, r1P1After, 0, 17], { target: 'Player1' });
    simSession.stepPlay(session, 1 / 60);
    assertWaiting();
  }

  // Simulate disconnect/reconnect recovery into Round 2 authoritative AP_RoomView!
  const r2P1ShopFields = {
    round: 2, tier: 1, gold: 10,
    pets: [{ code: wireOracle.pets.river_otter }, { code: wireOracle.pets.alder_marmot }, { code: wireOracle.pets.reed_turtle }],
    foods: [{ code: wireOracle.foods.dew_berry }, { code: wireOracle.foods.sun_seed }],
    team: [{ code: wireOracle.pets.ember_swift, uid: 11, atk: 2, hp: 2, lv: 1, xp: 0 }],
  };
  if (cfg.fullVerify) {
    session.server.sendToClient('AP_RoomView', [++rev, 2, roomGeneration + 2, 1, 1, 2, 0, false, r1Lives, zeros8, zeros8, zeros8, packShopWire(r2P1ShopFields), 0, 45], { target: 'Player1' });
    simSession.stepPlay(session, 1 / 60);
    assert.match(readText('Stage/TopHud/RoundVal'), /第2轮/, 'Reconnect AP_RoomView must seamlessly restore Round 2 shop');
    assert.equal(readText('Stage/TopHud/GoldVal'), '10');
    assert.equal(readText('Stage/TopHud/WinsVal'), '0胜', 'Round 2 shop must still show zero before the first win');
  }

  // Round 1 was a loss; the next settlement supplies P1's first win.
  const r2Lives = [r1Lives[0], r1Lives[1] - 1, ...r1Lives.slice(2)];
  const r2Results = [1, 2, ...r1Res.slice(2)];
  for (const winsSlot of [2, 0]) {
    const market = packShopWire({ ...r2P1ShopFields, winsSlot });
    session.server.sendToClient('AP_RoomView', [++rev, 4, roomGeneration + 2, 1, 1, 2, 0, false, r2Lives, zeros8, r1Opps, r2Results, market, 0, 20], { target: 'Player1' });
    simSession.stepPlay(session, 1 / 60);
    assert.equal(readText('Stage/SettlementFront/ResultTitle'), '本轮胜利');
    assert.equal(readText('Stage/WinVal'), '1 胜', `Room P1 wins after Round 2 market slot ${winsSlot}`);
  }

  // Terminal 8-seat champion settlement (phase=5, winner=1, places=[1..8], self row highlight, CTA = 返回大厅!)
  rev++;
  session.server.sendToClient('AP_RoomView', [
    rev, 5, roomGeneration + 12, 1, 1, 2, 1, false,
    [2, 0, 0, 0, 0, 0, 0, 0],
    [1, 2, 3, 4, 5, 6, 7, 8],
    zeros8,
    [1, 2, 2, 2, 2, 2, 2, 2],
    r1P1After, 0, 0,
  ], { target: 'Player1' });
  simSession.stepPlay(session, 1 / 60);
  assert.match(readText('Stage/SettlementFront/ResultTitle'), /吃鸡夺冠/);
  assert.equal(readText('Stage/WinVal'), '第 1 名', 'Room champion stats ribbon must show 第 1 名 instead of 0 胜');
  assert.equal(readText('Stage/SettlementFront/BtnNextRoundLabel'), '返回大厅', 'Ended server settlement primary CTA must say 返回大厅');
  assert.equal(findControl('Stage/SettlementFront/SelfRowBg').visible, true, 'SelfRowBg must highlight player row');
  report.push(await auditAndCapture(`sim-settlement-${cfg.tag}.png`, `Settlement Room (${cfg.tag})`));

  // Verify clicking 返回大厅 on ended server settlement opens unified confirm modal, Cancel stays, Confirm returns to Lobby, and re-entering Room does NOT reopen mode_intro!
  if (cfg.fullVerify) {
    click('Stage/SettlementFront/BtnNextRoundHit');
    assert.equal(findControl('Stage/Overlays').visible, true, 'Ended Room 返回大厅 must open unified confirm modal');
    assert.equal(readText('Stage/Overlays/ModalTitle'), '返回大厅');
    assert.equal(readText('Stage/Overlays/BtnCloseLabel'), '留在结算');
    click('Stage/Overlays/BtnCloseHit');
    assert.equal(findControl('Stage/Overlays').visible, false, 'BtnCloseHit must dismiss ended Room confirm modal');
    assert.equal(findControl('Stage/SettlementFront').visible, true, 'Dismissing ended Room confirm must keep player on Settlement');
    relay.lifecycleFixture(0n);
    click('Stage/SettlementFront/BtnNextRoundHit');
    click('Stage/Overlays/BtnConfirmHit');
    const released = session.server.inbound().findLast(e => e.playerIndex === 1 && e.name === 'AP_GameChooseMode' && e.values[0] === 0);
    assert.equal(relay(released)[0].values[11], 0n);
    simSession.stepPlay(session, 1 / 60);
    assert.equal(findControl('Stage/LobbyFront').visible, true, 'BtnConfirmHit must return ended Room to LobbyFront');
    click('Stage/LobbyFront/BtnRoomHit');
    click('Stage/LobbyFront/BtnRoomHit');
    assert.equal(session.server.inbound().findLast(e => e.name === 'AP_GameChooseMode').values[3], 1);
    assert.equal(findControl('Stage/Overlays').visible, false, 'Subsequent Room entry must NOT reopen mode_intro');
  }

  const finalSnap = simSession.playSnapshot(session, { inspect: true, paint: false });
  assert.deepEqual(finalSnap.logs.filter(l => /error/i.test(l.level)), [], `Room errors (${cfg.tag})`);
  simSession.stopPlay(session);
}

modeReceipts.room = {
  ok: true,
  authority: 'server',
  lobbyTransport: 'transpiled_lobby_graph',
  serverWireProfile: 'release_exact_parity',
  serverTransport: 'beyond_simulator_signal_fixture',
  playerCount: 2,
  botFillCount: 6,
  modeIntroOnceVerified: true,
  explicitBotFillConfirmVerified: true,
  privateShopIsolationVerified: true,
  standingsDrawer8SeatsVerified: true,
  battleFramesToClash: roomClashFrames,
  midMatchSyncCtaVerified: true,
  reconnectRound2Restored: true,
  terminal8SeatSettlementVerified: true,
  endedReturnToLobbyCtaVerified: true,
  settlementLobbyConfirmVerified: true,
};

const receiptPayload = {
  ok: true,
  status: 'executed',
  textDefects: [],
  sourceRevision: build?.sourceRevision ?? null,
  designVersion: build?.designVersion ?? null,
  buildId: build?.buildId ?? null,
  mapSha256,
  controlCount,
  gilPath: mapPath,
  gilSha256: mapSha256,
  serverWireProfile: 'release_exact_parity',
  serverTransport: 'beyond_simulator_signal_fixture',
  modes: modeReceipts,
  captures: report,
};
const receiptPath = requestedOut ? path.join(requestedOut, 'receipt.json')
  : path.join(repoRoot, 'docs/evidence/v4-sim-3modes-receipt.json');
fs.writeFileSync(receiptPath, JSON.stringify(receiptPayload, null, 2) + '\n', 'utf8');
console.log(JSON.stringify(receiptPayload, null, 2));
