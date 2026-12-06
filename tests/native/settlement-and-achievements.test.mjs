import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  achievementConfig,
  turtleFriendGraphNames,
  turtleOnlineGraphs,
  turtleSoloGraphNames,
} from '../../platform/turtle-native.mjs';
import { createLobbyGraph, GameplayMode } from './lobby-graph.mjs';

assert.equal(process.env.MILIASTRA_ALLOW_LIVE_WRITE, '0', 'Set MILIASTRA_ALLOW_LIVE_WRITE=0');
const checkout = fs.realpathSync(process.env.MILIASTRA_MCP_CHECKOUT);
const requireTool = createRequire(path.join(checkout, 'package.json'));
const ts = requireTool('typescript');
const parse = requireTool('luaparse').parse;
const lua53 = process.env.LUA53 || 'lua5.3';
const lua54 = process.env.LUA54 || 'lua5.4';
const repoRoot = fileURLToPath(new URL('../..', import.meta.url));

const friendIds = Object.fromEntries(Object.keys(turtleFriendGraphNames).map((k, i) => [k, 1073741825 + i]));
const soloIds = Object.fromEntries(Object.keys(turtleSoloGraphNames).map((k, i) => [k, 1073741825 + i]));

const soloBundle = turtleOnlineGraphs(lua53, lua54, parse, soloIds, { friendDuel: false, catalogProfile: 'release' });
const friendBundle = turtleOnlineGraphs(lua53, lua54, parse, friendIds, { friendDuel: true, catalogProfile: 'release' });
const boundSoloBundle = turtleOnlineGraphs(lua53, lua54, parse, soloIds, {
  friendDuel: false, catalogProfile: 'release', useAchievementBindings: true,
});
const boundFriendBundle = turtleOnlineGraphs(lua53, lua54, parse, friendIds, {
  friendDuel: true, catalogProfile: 'release', useAchievementBindings: true,
});

const soloLobbyCode = soloBundle.graphs[0].code;
const friendLobbyCode = friendBundle.graphs.find(g => g.key === 'lobby').code;

test('SSOT platform/achievement-config.json matches MCP CNRELWin7.2.0 schema constraints', () => {
  assert.equal(achievementConfig.achievements.length, 5);
  const seenKeys = new Set();
  const seenSerials = new Set();
  const seenSlots = new Set();
  for (const entry of achievementConfig.achievements) {
    assert.ok(entry.slotIndex >= 1 && entry.slotIndex <= 5 && !seenSlots.has(entry.slotIndex));
    assert.ok(entry.serial >= 2 && entry.serial <= 6 && !seenSerials.has(entry.serial));
    assert.ok(entry.key.length > 0 && !/\s/.test(entry.key) && !seenKeys.has(entry.key));
    assert.ok(entry.name.length >= 1 && entry.name.length <= 20, `Name exceeds 20 UTF-16: ${entry.name}`);
    assert.ok(entry.description.length >= 1 && entry.description.length <= 20, `Desc exceeds 20 UTF-16: ${entry.description}`);
    assert.ok(Number.isInteger(entry.threshold) && entry.threshold >= 1 && entry.threshold <= 10);
    seenSlots.add(entry.slotIndex);
    seenSerials.add(entry.serial);
    seenKeys.add(entry.key);
  }
  assert.deepEqual(
    achievementConfig.achievements.map(a => [a.slotIndex, a.serial, a.key]),
    [
      [1, 2, 'first_clash'],
      [2, 3, 'growing_pal'],
      [3, 4, 'unstoppable_5'],
      [4, 5, 'arena_champion'],
      [5, 6, 'last_standing'],
    ],
  );
});

for (const [label, code] of [['solo', soloLobbyCode], ['friend', friendLobbyCode]]) {
  test(`A8 3-layer tiered exit settlement (${label} graph): early exit, qualified voluntary exit, genuine victory, genuine defeat, and fail-closed`, () => {
    const cases = [
      {
        name: 'early_exit',
        payload: { outcomeCode: 0n, qualified: false, wins: 0n, rounds: 1n, placement: 0n },
        escapeValid: false,
        status: 'undefined',
        scoreboard: [
          ['setScoreboard', 'Solo', 1n, '胜场', 0n],
          ['setScoreboard', 'Solo', 2n, '回合', 1n],
        ],
        ranking: 0n,
      },
      {
        name: 'qualified_voluntary_exit',
        payload: { outcomeCode: 0n, qualified: true, wins: 3n, rounds: 5n, placement: 0n },
        escapeValid: true,
        status: 'undefined',
        scoreboard: [
          ['setScoreboard', 'Solo', 1n, '胜场', 3n],
          ['setScoreboard', 'Solo', 2n, '回合', 5n],
        ],
        ranking: 3n,
      },
      {
        name: 'genuine_victory_arena',
        payload: { outcomeCode: 1n, qualified: false, wins: 10n, rounds: 12n, placement: 1n },
        escapeValid: true,
        status: 'victory',
        scoreboard: [
          ['setScoreboard', 'Solo', 1n, '胜场', 10n],
          ['setScoreboard', 'Solo', 2n, '回合', 12n],
          ['setScoreboard', 'Solo', 3n, '名次', 1n],
        ],
        ranking: 1n,
      },
      {
        name: 'genuine_defeat_8p',
        payload: { outcomeCode: 2n, qualified: false, wins: 2n, rounds: 6n, placement: 5n },
        escapeValid: true,
        status: 'defeat',
        scoreboard: [
          ['setScoreboard', 'Solo', 1n, '胜场', 2n],
          ['setScoreboard', 'Solo', 2n, '回合', 6n],
          ['setScoreboard', 'Solo', 3n, '名次', 5n],
        ],
        ranking: 5n,
      },
      {
        name: 'forged_outcome_code_fails_closed',
        payload: { outcomeCode: 99n, qualified: false, wins: -5n, rounds: -2n, placement: 99n },
        escapeValid: false,
        status: 'undefined',
        scoreboard: [
          ['setScoreboard', 'Solo', 1n, '胜场', 0n],
          ['setScoreboard', 'Solo', 2n, '回合', 0n],
        ],
        ranking: 0n,
      },
    ];

    for (const tc of cases) {
      const lobby = createLobbyGraph(code, ts, soloIds.lobby);
      lobby.presence(['Solo'], 1n, GameplayMode.Play);
      lobby.signal('AP_StageExit', tc.payload, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
      assert.deepEqual(lobby.effects, [
        ['toggleBgm', 'Solo', false],
        ['setEscapeValidity', 'Solo', tc.escapeValid],
        ['setSettlement', 'Solo', tc.status],
        ...tc.scoreboard,
        ['setRanking', 'Solo', tc.ranking],
        ['settleStage'],
      ], `${label}:${tc.name}`);
    }
  });

  test(`A9 native achievement server handler (${label} graph): unlocks 5 serials 2..6, deduplicates via queryIfAchievementIsCompleted, and blocks invalid slots/sources`, () => {
    const lobby = createLobbyGraph(code, ts, soloIds.lobby);
    lobby.presence(['Solo'], 1n, GameplayMode.Play);

    // Invalid slot indices are ignored
    lobby.signal('AP_AchievementUnlock', { slotIndex: 0n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    lobby.signal('AP_AchievementUnlock', { slotIndex: 6n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    assert.deepEqual(lobby.effects, []);

    // All 5 slots unlock serials 2..6 once
    for (let slot = 1n; slot <= 5n; slot += 1n) {
      lobby.signal('AP_AchievementUnlock', { slotIndex: slot }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    }
    assert.deepEqual(lobby.effects, [
      ['setAchievement', 'Solo', 2n, 1n],
      ['setAchievement', 'Solo', 3n, 1n],
      ['setAchievement', 'Solo', 4n, 1n],
      ['setAchievement', 'Solo', 5n, 1n],
      ['setAchievement', 'Solo', 6n, 1n],
    ]);

    // Repeating all 5 slots must be deduplicated by queryIfAchievementIsCompleted
    const beforeRepeat = lobby.effects.length;
    for (let slot = 1n; slot <= 5n; slot += 1n) {
      lobby.signal('AP_AchievementUnlock', { slotIndex: slot }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    }
    assert.equal(lobby.effects.length, beforeRepeat, 'completed achievements must not re-fire setAchievementProgressTally');

    // Forged stage-origin signal in multiplayer is rejected
    lobby.presence(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
    const beforeMulti = lobby.effects.length;
    lobby.signal('AP_AchievementUnlock', { slotIndex: 1n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    assert.equal(lobby.effects.length, beforeMulti);
    assert.ok(lobby.logs.includes('AUTO_PETS_ACH rejected_source'));
  });

  test(`Multi-track gentle BGM (${label} graph): 45n volume across default(10006)/battle(10118)/victory(10152) with dedupe & mute`, () => {
    const lobby = createLobbyGraph(code, ts, soloIds.lobby);
    lobby.presence(['Solo'], 1n, GameplayMode.Play);
    lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: 'AP_BGM_BOOT' });
    assert.deepEqual(lobby.effects, [
      ['modifyBgm', 'Solo', 10006n, 0, 86, 45n, true, 0, 1, true],
      ['toggleBgm', 'Solo', true],
    ]);
    assert.equal(lobby.playerVar('Solo', 'AP_BgmState'), 1n);

    // Re-enabling default track 0 is a no-op
    const afterBoot = lobby.effects.length;
    lobby.signal('AP_AudioBgm', { enabled: true, trackId: 0n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    assert.equal(lobby.effects.length, afterBoot);

    // Switch to battle track (1 -> 10118, 87s, vol 45)
    lobby.signal('AP_AudioBgm', { enabled: true, trackId: 1n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    assert.deepEqual(lobby.effects.slice(afterBoot), [
      ['modifyBgm', 'Solo', 10118n, 0, 87, 45n, true, 0, 1, true],
      ['toggleBgm', 'Solo', true],
    ]);
    assert.equal(lobby.playerVar('Solo', 'AP_BgmState'), 3n);

    // Switch to victory track (2 -> 10152, 111s, vol 45)
    const afterBattle = lobby.effects.length;
    lobby.signal('AP_AudioBgm', { enabled: true, trackId: 2n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    assert.deepEqual(lobby.effects.slice(afterBattle), [
      ['modifyBgm', 'Solo', 10152n, 0, 111, 45n, true, 0, 1, true],
      ['toggleBgm', 'Solo', true],
    ]);
    assert.equal(lobby.playerVar('Solo', 'AP_BgmState'), 4n);

    // Mute sets AP_BgmState=2n, then unmute back to battle track works cleanly
    const afterVictory = lobby.effects.length;
    lobby.signal('AP_AudioBgm', { enabled: false, trackId: 2n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    lobby.signal('AP_AudioBgm', { enabled: true, trackId: 1n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    assert.deepEqual(lobby.effects.slice(afterVictory), [
      ['toggleBgm', 'Solo', false],
      ['modifyBgm', 'Solo', 10118n, 0, 87, 45n, true, 0, 1, true],
      ['toggleBgm', 'Solo', true],
    ]);
    assert.equal(lobby.playerVar('Solo', 'AP_BgmState'), 3n);
  });
}

test('Friend build AP_AuthAction routes kind=4 (multi-track BGM), kind=5 (tiered exit with multiplayer guard), and kind=6 (per-player achievements)', () => {
  const lobby = createLobbyGraph(friendLobbyCode, ts, friendIds.lobby);
  lobby.presence(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  lobby.event('whenEntityIsCreated', { eventSourceEntity: lobby.stage });
  const tokens = {};
  for (const msg of lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: 'AP_BGM_BOOT' })) {
    if (msg.name === 'AP_SessionToken') tokens[msg.target] = { a: msg.values[0], b: msg.values[1], epoch: msg.values[2] };
  }
  const sendAuth = (tok, kind, p1 = 0n, p2 = 0n, p3 = 0n, p4 = 0n, p5 = 0n) => lobby.signal('AP_AuthAction', {
    tokA: tok.a, tokB: tok.b, epoch: tok.epoch, kind, p1, p2, p3, p4, p5, p6: 0n, p7: 0n,
  }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });

  // Multi-track BGM per player via AP_AuthAction(kind=4, p1=1, p2=1)
  const b0 = lobby.effects.length;
  sendAuth(tokens.P1, 4n, 1n, 1n);
  assert.deepEqual(lobby.effects.slice(b0), [
    ['modifyBgm', 'P1', 10118n, 0, 87, 45n, true, 0, 1, true],
    ['toggleBgm', 'P1', true],
  ]);
  assert.equal(lobby.playerVar('P1', 'AP_BgmState'), 3n);
  assert.equal(lobby.playerVar('P2', 'AP_BgmState'), 1n);

  // Achievement unlock via AP_AuthAction(kind=6) is strictly scoped per player & deduped
  const a0 = lobby.effects.length;
  sendAuth(tokens.P1, 6n, 1n);
  sendAuth(tokens.P1, 6n, 1n);
  sendAuth(tokens.P2, 6n, 1n);
  assert.deepEqual(lobby.effects.slice(a0), [
    ['setAchievement', 'P1', 2n, 1n],
    ['setAchievement', 'P2', 2n, 1n],
  ]);

  // Multiplayer exit guard: P1 leaving MUST NEVER settle stage while P2 is present
  const e0 = lobby.effects.length;
  sendAuth(tokens.P1, 5n, 1n, 1n, 10n, 10n, 1n);
  assert.equal(lobby.effects.length, e0);
  assert.ok(lobby.logs.includes('AUTO_PETS_EXIT blocked_multiplayer'));
});

test('useAchievementBindings=true emits direct achievementSerial(key) markers for all 5 keys on solo and friend graphs', () => {
  for (const [label, bundle] of [['solo', boundSoloBundle], ['friend', boundFriendBundle]]) {
    const code = bundle.graphs.find(g => g.key === 'lobby').code;
    for (const { key } of achievementConfig.achievements) {
      assert.ok(code.includes(`f.queryIfAchievementIsCompleted(actor, achievementSerial(${JSON.stringify(key)}))`),
        `${label}: missing bound query for ${key}`);
      assert.ok(code.includes(`f.setAchievementProgressTally(actor, achievementSerial(${JSON.stringify(key)}), 1n)`),
        `${label}: missing bound set for ${key}`);
    }
  }
});

test('custom bases disable native achievement queries and writes in solo and both friend routes', () => {
  for (const [ids, friendDuel] of [[soloIds, false], [friendIds, true]]) {
    const bundle = turtleOnlineGraphs(lua53, lua54, parse, ids, { friendDuel, enableAchievements: false });
    for (const { code } of bundle.graphs) {
      assert.doesNotMatch(code, /\b(?:queryIfAchievementIsCompleted|setAchievementProgressTally|changeAchievementProgressTally)\b/u);
    }
    const lobby = bundle.graphs.find(graph => graph.key === 'lobby').code;
    assert.equal([...lobby.matchAll(/AUTO_PETS_ACH disabled_for_base_gil/gu)].length, friendDuel ? 2 : 1);
  }
});

for (const lua of [lua53, lua54]) {
  test(`${lua}: pure-Lua evaluate_exit_qualification and turtle_achievements enforce all 3 exit layers, 5 achievement rules, replay/codex exclusions, and dedupe`, () => {
    const script = `
package.path = "src/?.lua;platform/?.lua;" .. package.path
local adapter = require("turtle_session_adapter")
local ach_mod = require("turtle_achievements")
local client_mod = require("turtle_client_state")
local bridge_mod = require("turtle_online_bridge")

-- 1. Layer 1/2 Exit Qualification matrix
local early = adapter.evaluate_exit_qualification({completed_battles = 0, play_seconds = 12})
assert(early.qualified == false and early.early_exit == true and early.outcome_code == 0)
assert(early.warning_text:find("提前离场", 1, true))

local by_battle = adapter.evaluate_exit_qualification({completed_battles = 1, play_seconds = 5, wins = 1, rounds = 1})
assert(by_battle.qualified == true and by_battle.early_exit == false and by_battle.outcome_code == 0)
assert(by_battle.warning_text:find("不会记为逃跑", 1, true))

local by_time = adapter.evaluate_exit_qualification({completed_battles = 0, play_seconds = 60})
assert(by_time.qualified == true and by_time.early_exit == false and by_time.outcome_code == 0)

-- Custom parameterized rule threshold works
local custom = adapter.evaluate_exit_qualification({completed_battles = 0, play_seconds = 30}, {min_completed_battles = 2, min_play_seconds = 30})
assert(custom.qualified == true and custom.early_exit == false)
local custom_fail = adapter.evaluate_exit_qualification({completed_battles = 1, play_seconds = 20}, {min_completed_battles = 2, min_play_seconds = 30})
assert(custom_fail.qualified == false and custom_fail.early_exit == true)

local win_out = adapter.evaluate_exit_qualification({outcome_code = 1, wins = 10, rounds = 11, placement = 1, completed_battles = 0, play_seconds = 0})
assert(win_out.qualified == true and win_out.early_exit == false and win_out.outcome_code == 1 and win_out.placement == 1)

local loss_out = adapter.evaluate_exit_qualification({outcome_code = 2, wins = 2, rounds = 7, placement = 6, completed_battles = 0, play_seconds = 0})
assert(loss_out.qualified == true and loss_out.early_exit == false and loss_out.outcome_code == 2 and loss_out.placement == 6)

-- 2. Achievement Tracker: exclusions (codex / preview / replay / bye / offline)
local emitted = {}
local tracker = ach_mod.new({emit = function(slot, def) emitted[#emitted + 1] = {slot = slot, key = def.key} end})
assert(#tracker.evaluate({screen = "petpedia", mode = "arena", authority = "local_arena", completed_battles = 5, team = {{level = 3}}, settlement = {mode = "arena", ended = true, victory = true, wins = 10}}) == 0)
assert(#tracker.evaluate({screen = "settlement", mode = "arena", authority = "local_arena", is_replay = true, completed_battles = 1, team = {{level = 3}}, settlement = {mode = "arena", ended = true, victory = true, wins = 10}}) == 0)
assert(#tracker.evaluate({screen = "settlement", mode = "arena", authority = "local_arena", is_preview = true, completed_battles = 1, team = {{level = 3}}, settlement = {mode = "arena", ended = true, victory = true, wins = 10}}) == 0)
assert(#tracker.evaluate({screen = "settlement", mode = "solo_room", authority = "local_solo_room", completed_battles = 0, settlement = {mode = "solo_room", bye = true}}) == 0)
assert(#tracker.evaluate({screen = "settlement", mode = "friend_duel", authority = "local_offline", completed_battles = 1, settlement = {mode = "friend_duel", ended = true, victory = true, place = 1}}) == 0)
assert(#emitted == 0, "exclusions must emit zero achievements")

-- 3. All 5 real-play unlocks + strict dedupe
local u1 = tracker.evaluate({screen = "settlement", mode = "arena", authority = "local_arena", completed_battles = 1, settlement = {mode = "arena", ended = false, wins = 1}})
assert(#u1 == 1 and u1[1] == 1 and tracker.is_unlocked("first_clash"))
assert(#tracker.evaluate({screen = "settlement", mode = "arena", authority = "local_arena", completed_battles = 2, settlement = {mode = "arena", ended = false, wins = 2}}) == 0)

local u2 = tracker.evaluate({screen = "shop", mode = "arena", authority = "local_arena", completed_battles = 1, team = {{id = "ant", level = 3}}})
assert(#u2 == 1 and u2[1] == 2 and tracker.is_unlocked("growing_pal"))

local u3 = tracker.evaluate({screen = "settlement", mode = "arena", authority = "local_arena", completed_battles = 5, hud = {mode = "arena", wins = 5}})
assert(#u3 == 1 and u3[1] == 3 and tracker.is_unlocked("unstoppable_5"))

local u4 = tracker.evaluate({screen = "settlement", mode = "arena", authority = "local_arena", completed_battles = 10, settlement = {mode = "arena", ended = true, victory = true, wins = 10}})
assert(#u4 == 1 and u4[1] == 4 and tracker.is_unlocked("arena_champion"))

local u5 = tracker.evaluate({screen = "settlement", mode = "solo_room", authority = "local_solo_room", completed_battles = 11, settlement = {mode = "solo_room", ended = true, victory = true, place = 1}})
assert(#u5 == 1 and u5[1] == 5 and tracker.is_unlocked("last_standing"))
assert(#tracker.unlocked_slots() == 5 and #emitted == 5)

-- 4. Client state integration: real round-1 Arena battle counts ONCE, replay does NOT double-count or trigger unlock
local c = client_mod.new({seed = 7, friend_duel = false})
assert(c:exit_qualification().early_exit == true)
assert(c:start_mode("arena"))
assert(c:buy_pet(1))
assert(c:submit_turn())
assert(c:skip_battle())
assert(c.completed_battles == 1, "first real battle counted once")
assert(c:exit_qualification().qualified == true and c:exit_qualification().outcome_code == 0)

-- Replay battle must set is_replaying_battle=true and NEVER increment completed_battles or mutate lineup_snapshot
local snap_before = assert(c:view_model().settlement.lineup_snapshot)
assert(#snap_before == 5)
assert(c:replay_battle())
assert(c.is_replaying_battle == true)
assert(c:skip_battle())
assert(c.completed_battles == 1, "replaying a battle must never increment completed_battles")
assert(c:view_model().settlement.lineup_snapshot == snap_before, "replay must not mutate lineup_snapshot")

-- growing_pal recognizes Lv3 unit in business lineup_snapshot on real play (never on replay/petpedia)
local t_snap = ach_mod.new()
assert(#t_snap.evaluate({screen = "settlement", mode = "arena", authority = "local_arena", is_replay = true,
    completed_battles = 1, settlement = {mode = "arena", lineup_snapshot = {{slot = 1, empty = false, id = "ant", level = 3}}}}) == 0)
local u_snap = t_snap.evaluate({screen = "settlement", mode = "arena", authority = "local_arena",
    completed_battles = 1, settlement = {mode = "arena", lineup_snapshot = {{slot = 1, empty = false, id = "ant", level = 3}}}})
assert(t_snap.is_unlocked("growing_pal"), "growing_pal must recognize Lv3 unit in business lineup_snapshot")

-- Restart starts one clean session and clears old last_completed_run
c.last_completed_run = {mode = "arena", outcome_code = 1, wins = 10, rounds = 11, placement = 1}
assert(c:restart())
assert(c.last_completed_run == nil and c.is_replaying_battle == false, "restart must clear old run outcome")

-- 5. Online bridge encodes multi-track BGM, tiered exit, and achievement unlock
local sent, handlers = {}, {}
local b = bridge_mod.new({transport = {
    register = function(n, cb) handlers[n] = cb end,
    unregister = function(n) handlers[n] = nil end,
    send = function(n, fields)
        local vals = {}
        for i, f in ipairs(fields) do vals[i] = f[2] end
        sent[#sent + 1] = {name = n, values = vals}
    end,
}})
assert(b.connect())
assert(b.set_bgm(true, true, 1))
assert(sent[#sent].name == "AP_AudioBgm" and sent[#sent].values[1] == true and sent[#sent].values[2] == 1)
assert(b.unlock_achievement(4))
assert(sent[#sent].name == "AP_AchievementUnlock" and sent[#sent].values[1] == 4)
assert(b.request_exit_stage({outcome_code = 1, qualified = true, wins = 10, rounds = 11, placement = 1}))
assert(sent[#sent].name == "AP_StageExit" and sent[#sent].values[1] == 1 and sent[#sent].values[2] == true and sent[#sent].values[3] == 10 and sent[#sent].values[4] == 11 and sent[#sent].values[5] == 1)

-- With session token, routes all three through AP_AuthAction
handlers.AP_SessionToken("AP_SessionToken", {111, 222, 333})
assert(b.set_bgm(true, true, 2))
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 4 and sent[#sent].values[5] == 1 and sent[#sent].values[6] == 2)
assert(b.unlock_achievement(5))
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 6 and sent[#sent].values[5] == 5)
assert(b.request_exit_stage({outcome_code = 2, qualified = true, wins = 2, rounds = 6, placement = 5}))
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 5 and sent[#sent].values[5] == 2 and sent[#sent].values[6] == 1 and sent[#sent].values[7] == 2 and sent[#sent].values[8] == 6 and sent[#sent].values[9] == 5)
b.destroy()
print("WS4_LUA_OK")
`;
    const out = execFileSync(lua, ['-E', '-e', script], { cwd: repoRoot, encoding: 'utf8', timeout: 15_000 }).trim();
    assert.ok(out.endsWith('WS4_LUA_OK'), out);
  });
}
