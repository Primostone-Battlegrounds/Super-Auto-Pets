import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import {
  turtleFriendGraphNames, turtleOnlineGraphs, turtleSoloGraphNames,
} from '../../platform/turtle-native.mjs';
import { GameplayMode } from './lobby-graph.mjs';
import { shopFlow } from './versus-shop-parity.mjs';

assert.equal(process.env.MILIASTRA_ALLOW_LIVE_WRITE, '0', 'Set MILIASTRA_ALLOW_LIVE_WRITE=0');
const checkout = fs.realpathSync(process.env.MILIASTRA_MCP_CHECKOUT);
const requireTool = createRequire(path.join(checkout, 'package.json'));
const ts = requireTool('typescript');
const parse = requireTool('luaparse').parse;
const lua53 = process.env.LUA53 || 'lua5.3';
const lua54 = process.env.LUA54 || 'lua5.4';
const repoRoot = fileURLToPath(new URL('../..', import.meta.url));

const SettlementStatus = { Undefined: 'undefined', Victory: 'victory', Defeat: 'defeat' };
const friendIds = Object.fromEntries(Object.keys(turtleFriendGraphNames).map((key, index) => [key, 1073741825 + index]));
const compiledFriend = turtleOnlineGraphs(lua53, lua54, parse, friendIds, {
  friendDuel: true, catalogProfile: 'release',
});
const compiledSolo = turtleOnlineGraphs(lua53, lua54, parse, { lobby: friendIds.lobby }, {
  friendDuel: false, catalogProfile: 'release',
});

assert.equal(compiledFriend.graphs.length, 3, 'Friend build must contain exactly 3 graphs (lobby + duel + duelFight)');
assert.deepEqual(
  compiledFriend.graphs.map(g => g.name),
  Object.values(turtleFriendGraphNames),
);
assert.equal(compiledSolo.graphs.length, 1, 'Solo build must contain exactly 1 graph (solo lifecycle lobby)');
assert.deepEqual(
  compiledSolo.graphs.map(g => g.name),
  Object.values(turtleSoloGraphNames),
);
assert.deepEqual(Object.keys(compiledSolo.signals).sort(), ['AP_AchievementUnlock', 'AP_AudioBgm', 'AP_StageExit']);

/**
 * Unified multi-graph Miliastra VM harness.
 * Models the real platform semantics:
 *  - Every client Lua ServerSignal arrives with signalSourceEntity === stage && eventSourceEntity === stage.
 *  - Every server-to-server f.sendSignal() is ASYNCHRONOUSLY queued and drained after the active callback returns,
 *    ensuring zero reliance on synchronous signal execution or mutable stage-level actor handoff.
 *  - Every server-to-client f.sendSignal('client:...', player, ...) is strictly targeted to `player`.
 */
function createMultiGraphServer(initialPlayers, expectedCount = BigInt(initialPlayers.length),
  entry = GameplayMode.RoomPlay, faults = {}, graphBundle = compiledFriend) {
  const stage = Symbol('stage');
  let field = initialPlayers.slice();
  let expected = expectedCount;
  let playMode = entry;
  let now = 0n;
  let randStep = 0n;

  const stageVars = new Map();
  const playerVars = new Map();
  const achievements = new Map();
  const guids = new Map([[stage, 1n]]);
  const graphs = new Map();
  const eventHandlers = [];
  const signalHandlers = new Map();
  const serverQueue = [];
  const clientInbox = [];
  const logs = [];
  const effects = [];
  const stageSettlements = [];
  const timers = [];
  const activeTimers = new Set();

  function guidOf(entity) {
    if (!guids.has(entity)) guids.set(entity, BigInt(guids.size + 100));
    return guids.get(entity);
  }
  function pVarMap(entity) {
    if (!playerVars.has(entity)) playerVars.set(entity, new Map());
    return playerVars.get(entity);
  }

  const baseMethods = {
    ...shopFlow,
    emptyList: () => [],
    concatenateList: (target, input) => { target.push(...input); },
    equal: (a, b) => a === b,
    bitwiseAnd: (a, b) => a & b,
    bitwiseOr: (a, b) => a | b,
    leftShiftOperation: (value, count) => value << count,
    enumerationsEqual: (a, b) => a === b,
    getListOfPlayerEntitiesOnTheField: () => field.slice(),
    queryIfEntityIsOnTheField: entity => entity === stage || field.includes(entity),
    queryGameModeAndPlayerNumber: () => ({ playerCount: expected, playMode }),
    getSelfEntity: () => stage,
    queryGuidByEntity: guidOf,
    queryGameTimeElapsed: () => now,
    getRandomInteger: (low, high) => {
      assert.ok(typeof low === 'bigint' && typeof high === 'bigint' && low <= high);
      randStep += 1n;
      const span = high - low + 1n;
      return low + ((randStep * 2654435761n + 1013904223n) % span);
    },
    assemblyList: items => Array.from(items),
    takeSmallerValue: (a, b) => (a < b ? a : b),
    takeLargerValue: (a, b) => (a > b ? a : b),
    queryIfDictionaryContainsSpecificKey: (dict, key) => dict.has(key),
    queryDictionaryValueByKey: (dict, key) => {
      assert.ok(dict.has(key), `missing dictionary key ${key}`);
      return dict.get(key);
    },
    setOrAddKeyValuePairsToDictionary: (dict, key, value) => { dict.set(key, value); },
    removeKeyValuePairsFromDictionaryByKey: (dict, key) => { dict.delete(key); },
    getCustomVariable: (target, name) => ({
      asType: type => {
        assert.equal(type, 'int');
        if (target === stage) return stageVars.get(name) ?? 0n;
        return pVarMap(target).get(name) ?? 0n;
      },
    }),
    setCustomVariable(target, name, value, sync) {
      assert.equal(sync, false, `server auth/state variable ${name} must be sync=false`);
      assert.equal(typeof value, 'bigint');
      if (target === stage) stageVars.set(name, value);
      else pVarMap(target).set(name, value);
    },
    startTimer: (target, name, repeat, intervals) => {
      timers.push({ target, name, repeat, intervals: Array.from(intervals) });
      activeTimers.add(name);
    },
    stopTimer: (target, name) => {
      effects.push(['stopTimer', target, name]);
      activeTimers.delete(name);
    },
    printString: msg => logs.push(msg),
    dataTypeConversion: val => String(val),
    modifyPlayerBackgroundMusic: (...args) => effects.push(['modifyBgm', ...args]),
    startPausePlayerBackgroundMusic: (...args) => effects.push(['toggleBgm', ...args]),
    setPlayerEscapeValidity: (...args) => effects.push(['setEscapeValidity', ...args]),
    setPlayerSettlementSuccessStatus: (...args) => {
      faults.beforeSettlement?.();
      effects.push(['setSettlement', ...args]);
    },
    setPlayerSettlementScoreboardDataDisplay: (...args) => effects.push(['setScoreboard', ...args]),
    setPlayerSettlementRankingValue: (...args) => effects.push(['setRanking', ...args]),
    queryIfAchievementIsCompleted: (target, serial) => achievements.get(`${target}:${serial}`) === true,
    setAchievementProgressTally: (target, serial, tally) => {
      effects.push(['setAchievement', target, serial, tally]);
      if (tally >= 1n) achievements.set(`${target}:${serial}`, true);
    },
    settleStage: () => {
      effects.push(['settleStage']);
      const duel = graphs.get('_GSTS_AP_DuelProbe');
      const duelFight = graphs.get('_GSTS_AP_DuelBattle');
      stageSettlements.push({
        mode: stageVars.get('AP_GameMode') ?? 0n,
        phase: stageVars.get('AP_MatchPhase') ?? 0n,
        duelPhase: duel?.phase ?? 0n,
        duelFightActive: duelFight ? (duelFight.active ?? false) : false,
      });
      faults.platformSettlement?.();
    },
    sendSignal(signal, ...args) {
      const name = typeof signal === 'string' ? signal : signal.name;
      if (name.startsWith('client:')) {
        const [target, ...values] = args;
        assert.ok(field.includes(target), `client signal ${name} must target a present player`);
        clientInbox.push({ name: name.slice('client:'.length), target, values: structuredClone(values) });
      } else {
        const params = Object.fromEntries(signal.params.map(([key], idx) => [key, structuredClone(args[idx])]));
        if (!faults.dropSignal?.(name, params)) serverQueue.push({ name, params, actor: stage, eventSourceEntity: stage });
      }
    },
  };

  for (const gSpec of graphBundle.graphs) {
    const transpiled = ts.transpileModule(gSpec.code, {
      compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
    }).outputText;
    vm.runInNewContext(transpiled, {
      exports: {},
      String,
      list: (_, items) => Array.from(items),
      dict: () => new Map(),
      require: mod => {
        if (mod === 'genshin-ts/definitions/enum') return { GameplayMode, SettlementStatus };
        assert.equal(mod, 'genshin-ts/runtime/core');
        return {
          defineSignal: (name, params) => ({ name, params }),
          g: {
            server: ({ name, variables }) => {
              const state = { ...variables };
              graphs.set(name, state);
              const flow = {
                ...baseMethods,
                get: key => state[key],
                set: (key, val) => { state[key] = val; },
              };
              const reg = {
                on(ev, handler) {
                  eventHandlers.push({ graph: name, ev, handler, flow });
                  return reg;
                },
                onSignal(sig, handler) {
                  const list = signalHandlers.get(sig.name) ?? [];
                  list.push({ graph: name, handler, flow });
                  signalHandlers.set(sig.name, list);
                  return reg;
                },
              };
              return reg;
            },
          },
        };
      },
    });
  }

  function drainQueue() {
    let safety = 0;
    while (serverQueue.length > 0) {
      assert.ok(++safety <= 200, 'server signal queue exceeded safety cap');
      const msg = serverQueue.shift();
      const listeners = signalHandlers.get(msg.name) ?? [];
      for (const { handler, flow } of listeners) {
        handler({
          eventSourceEntity: msg.eventSourceEntity,
          eventSourceGuid: guidOf(msg.eventSourceEntity),
          signalSourceEntity: msg.actor,
          params: msg.params,
        }, flow);
      }
    }
  }

  function fireEvent(ev, payload = {}) {
    for (const entry of eventHandlers) {
      if (entry.ev === ev) {
        entry.handler({ eventSourceEntity: stage, ...payload }, entry.flow);
      }
    }
    drainQueue();
    return clientInbox.splice(0);
  }

  function enqueueLuaSignal(name, params) {
    serverQueue.push({ name, params, actor: stage, eventSourceEntity: stage });
  }

  function flushAll() {
    drainQueue();
    return clientInbox.splice(0);
  }

  function sendLuaSignal(name, params) {
    enqueueLuaSignal(name, params);
    return flushAll();
  }

  function tick(seconds, timerNames = ['AP_BGM_BOOT', 'AP_AUTH_PULSE', 'AP_DuelClock', 'AP_DuelFightClock']) {
    now = BigInt(seconds);
    for (const timerName of timerNames) {
      for (const entry of eventHandlers) {
        if (entry.ev === 'whenTimerIsTriggered') {
          entry.handler({ eventSourceEntity: stage, timerName }, entry.flow);
        }
      }
    }
    drainQueue();
    return clientInbox.splice(0);
  }

  fireEvent('whenEntityIsCreated');

  return {
    stage, graphs, stageVars, playerVars, logs, effects, stageSettlements, timers, activeTimers,
    setTime: s => { now = BigInt(s); },
    setPresence(players, count = BigInt(players.length), mode = GameplayMode.RoomPlay) {
      field = players.slice();
      expected = count;
      playMode = mode;
    },
    tick,
    sendLuaSignal,
    enqueueLuaSignal,
    flushAll,
    authSignal(tok, kind, p1 = 0n, p2 = 0n, p3 = 0n, p4 = 0n, p5 = 0n, p6 = 0n, p7 = 0n) {
      return sendLuaSignal('AP_AuthAction', {
        tokA: tok.a, tokB: tok.b, epoch: tok.epoch, kind, p1, p2, p3, p4, p5, p6, p7,
      });
    },
    enqueueAuth(tok, kind, p1 = 0n, p2 = 0n, p3 = 0n, p4 = 0n, p5 = 0n, p6 = 0n, p7 = 0n) {
      enqueueLuaSignal('AP_AuthAction', {
        tokA: tok.a, tokB: tok.b, epoch: tok.epoch, kind, p1, p2, p3, p4, p5, p6, p7,
      });
    },
    issueTokens(atSeconds = 2) {
      const msgs = tick(atSeconds, ['AP_BGM_BOOT']);
      const tokens = {};
      for (const m of msgs) {
        if (m.name === 'AP_SessionToken') {
          tokens[m.target] = { a: m.values[0], b: m.values[1], epoch: m.values[2] };
        }
      }
      return { tokens, msgs };
    },
  };
}

test('Multi-player targeted token issuance, expiry rotation, and security negative matrix (zero present==1 reliance)', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  assert.ok(srv.stageVars.get('AP_SessionEpoch') > 0n);
  assert.ok(srv.stageVars.get('AP_AuthTicket') >= 1000n);

  const { tokens } = srv.issueTokens(2);
  assert.deepEqual(Object.keys(tokens).sort(), ['P1', 'P2']);
  assert.notEqual(tokens.P1.a, tokens.P2.a);
  assert.equal(tokens.P1.epoch, tokens.P2.epoch);
  assert.equal(srv.playerVars.get('P1').get('AP_AuthSlot'), 1n);
  assert.equal(srv.playerVars.get('P2').get('AP_AuthSlot'), 2n);

  // Unauthenticated direct stage-source signals MUST fail in multiplayer
  assert.deepEqual(srv.sendLuaSignal('AP_GameChooseMode', { mode: 0n, fill: false, requestId: 1n, matchId: 0n }), []);
  assert.deepEqual(srv.sendLuaSignal('AP_GameChooseMode', { mode: 2n, fill: false, requestId: 2n, matchId: 0n }), []);
  const beforeEff = srv.effects.length;
  srv.sendLuaSignal('AP_AudioBgm', { enabled: false });
  srv.sendLuaSignal('AP_StageExit', {});
  assert.equal(srv.effects.length, beforeEff, 'direct stage-origin BGM/Exit blocked in multiplayer');

  // Forged / swapped / wrong-epoch / zero tokens MUST be rejected
  assert.deepEqual(srv.authSignal({ a: tokens.P1.a + 1n, b: tokens.P1.b, epoch: tokens.P1.epoch }, 1n, 0n, 0n, 1n), []);
  assert.deepEqual(srv.authSignal({ a: tokens.P1.a, b: tokens.P2.b, epoch: tokens.P1.epoch }, 1n, 0n, 0n, 1n), []);
  assert.deepEqual(srv.authSignal({ a: tokens.P1.a, b: tokens.P1.b, epoch: tokens.P1.epoch + 1n }, 1n, 0n, 0n, 1n), []);
  assert.deepEqual(srv.authSignal({ a: 0n, b: tokens.P1.b, epoch: tokens.P1.epoch }, 1n, 0n, 0n, 1n), []);
  assert.deepEqual(srv.authSignal({ a: -1n, b: tokens.P1.b, epoch: tokens.P1.epoch }, 1n, 0n, 0n, 1n), []);

  // Expired token rejected; AP_AUTH_PULSE rotates token; old token stays invalid, new token works
  srv.setTime(4000);
  assert.deepEqual(srv.authSignal(tokens.P1, 1n, 0n, 0n, 1n), []);
  const rotatedMsgs = srv.tick(4001, ['AP_AUTH_PULSE']);
  const newP1 = rotatedMsgs.find(m => m.name === 'AP_SessionToken' && m.target === 'P1');
  assert.ok(newP1, 'AP_AUTH_PULSE must rotate expired token');
  const freshTok = { a: newP1.values[0], b: newP1.values[1], epoch: newP1.values[2] };
  assert.notEqual(freshTok.a, tokens.P1.a);
  assert.deepEqual(srv.authSignal(tokens.P1, 1n, 0n, 0n, 1n), [], 'old rotated token stays invalid');
  const okReply = srv.authSignal(freshTok, 1n, 0n, 0n, 1n);
  assert.equal(okReply.length, 1);
  assert.equal(okReply[0].target, 'P1');
  assert.equal(okReply[0].name, 'AP_GameLobby');

  // AP_AuthTicket must NEVER be leaked into printString logs
  const secretTicket = String(srv.stageVars.get('AP_AuthTicket'));
  assert.ok(srv.logs.every(line => !line.includes(secretTicket)), 'AP_AuthTicket must never appear in logs');
});

test('Concurrent 2-player Friend Duel over stage-origin AP_AuthAction: symmetric both-ready, mode-8 rejected, isolated shops, battle, and per-player BGM/Exit', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  const { tokens } = srv.issueTokens(2);

  // Same-frame interleaved lobby sync from P1 & P2 before async queue drains
  srv.enqueueAuth(tokens.P1, 1n, 0n, 0n, 1n);
  srv.enqueueAuth(tokens.P2, 1n, 0n, 0n, 1n);
  const lobbyReplies = srv.flushAll();
  assert.equal(lobbyReplies.length, 2);
  const rP1 = lobbyReplies.find(m => m.target === 'P1');
  const rP2 = lobbyReplies.find(m => m.target === 'P2');
  assert.equal(rP1.values[7], 0n, 'P1 can choose Friend Duel');
  assert.equal(rP2.values[7], 0n, 'P2 can also choose Friend Duel symmetrically');
  assert.equal(rP1.values[8], 4n, 'public 8-player online room is permanently disabled');
  assert.equal(rP2.values[8], 4n, 'public 8-player online room is permanently disabled');

  // Public 8-player room mode=8 MUST be rejected with reason=5
  const deniedRoom = srv.authSignal(tokens.P1, 1n, 8n, 1n, 2n);
  assert.equal(deniedRoom.length, 1);
  assert.equal(deniedRoom[0].target, 'P1');
  assert.equal(deniedRoom[0].values[4], 5n);
  assert.equal(srv.stageVars.get('AP_GameMode') ?? 0n, 0n);

  // Per-player BGM toggle via AP_AuthAction(kind=4): P1 mutes, P2 stays enabled
  const effBefore = srv.effects.length;
  srv.authSignal(tokens.P1, 4n, 0n);
  assert.deepEqual(srv.effects.slice(effBefore), [['toggleBgm', 'P1', false]]);
  assert.equal(srv.playerVars.get('P1').get('AP_BgmState'), 2n);
  assert.equal(srv.playerVars.get('P2').get('AP_BgmState'), 1n);

  // Multiplayer AP_StageExit via AP_AuthAction(kind=5) MUST stay hard-blocked even with valid token
  const effBeforeExit = srv.effects.length;
  srv.authSignal(tokens.P1, 5n);
  assert.equal(srv.effects.length, effBeforeExit);
  assert.ok(srv.logs.includes('AUTO_PETS_EXIT blocked_multiplayer'));

  // Symmetric both-ready handshake: P2 readies first -> reason=10, mode stays 0, phase stays 0
  const p2Wait = srv.authSignal(tokens.P2, 1n, 2n, 0n, 2n);
  assert.equal(p2Wait.length, 1);
  assert.equal(p2Wait[0].target, 'P2');
  assert.equal(p2Wait[0].values[0], 0n);
  assert.equal(p2Wait[0].values[4], 10n);
  assert.equal(srv.playerVars.get('P2').get('AP_FriendReady'), 1n);
  assert.equal(srv.stageVars.get('AP_GameMode') ?? 0n, 0n);

  // P2 can cancel ready cleanly via mode=3
  const p2Cancel = srv.authSignal(tokens.P2, 1n, 3n, 0n, 3n);
  assert.equal(p2Cancel.length, 1);
  assert.equal(p2Cancel[0].values[4], 0n);
  assert.equal(srv.playerVars.get('P2').get('AP_FriendReady'), 0n);

  // P1 readies -> reason=10, then P2 readies -> BOTH enter mode=2, phase=1 (STARTING) and AP_FriendReady resets to 0
  const p1Wait = srv.authSignal(tokens.P1, 1n, 2n, 0n, 3n);
  assert.equal(p1Wait.length, 1);
  assert.equal(p1Wait[0].values[4], 10n);
  const startReplies = srv.authSignal(tokens.P2, 1n, 2n, 0n, 4n);
  assert.equal(startReplies.length, 2);
  assert.equal(srv.stageVars.get('AP_GameMode'), 2n);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 1n);
  assert.equal(srv.playerVars.get('P1').get('AP_FriendReady'), 0n);
  assert.equal(srv.playerVars.get('P2').get('AP_FriendReady'), 0n);

  const roundOne = 65537n;
  // First Duel clock tick enrolls both players and opens isolated shops
  const openMsgs = srv.tick(3, ['AP_DuelClock']);
  const snap1 = openMsgs.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1');
  const snap2 = openMsgs.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P2');
  const mkt1 = openMsgs.find(m => m.name === 'AP_DuelMarket' && m.target === 'P1');
  const mkt2 = openMsgs.find(m => m.name === 'AP_DuelMarket' && m.target === 'P2');
  assert.equal(snap1.values[1], 1n);
  assert.equal(snap2.values[1], 2n);
  assert.equal(mkt1.values[2][2], 10n);
  assert.equal(mkt2.values[2][2], 10n);

  // Security negative: internal Duel actions (<0), out-of-range flag (>3), and removed room kind=3 rejected
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, -1n, roundOne, 1n, 0n, 0n, 0n, 0n), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, -2n, roundOne, 1n, 0n, 1n, 0n, 0n), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, 17n, roundOne, 1n, 10n, 1n, 1n, 4n), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 3n, 11n, roundOne, 1n, 1n, 0n, 0n, 11n), []);

  // SAME-FRAME CONCURRENT INTERLEAVED BUY + FREEZE
  srv.enqueueAuth(tokens.P1, 2n, 11n, roundOne, 1n, 101n, 1n, 0n, 0n);
  srv.enqueueAuth(tokens.P2, 2n, 11n, roundOne, 1n, 201n, 2n, 0n, 0n);
  srv.enqueueAuth(tokens.P1, 2n, 17n, roundOne, 2n, 102n, 1n, 1n, 1n);
  const actMsgs = srv.flushAll();
  const lastMkt = target => actMsgs.filter(m => m.name === 'AP_DuelMarket' && m.target === target).at(-1).values[2];
  const lastSnap = target => actMsgs.filter(m => m.name === 'AP_DuelSnapshot' && m.target === target).at(-1).values;
  assert.equal(lastSnap('P1')[8], 3n, 'P1 accepted 2 commands (next sequence = 3)');
  assert.equal(lastSnap('P2')[8], 2n, 'P2 accepted 1 command (next sequence = 2)');
  assert.equal(lastMkt('P1')[2], 7n, 'P1 spent 3 gold');
  assert.equal(lastMkt('P2')[2], 7n, 'P2 spent 3 gold independently');
  assert.equal(lastMkt('P1')[6], 0n, 'P1 bought offer 1');
  assert.ok(lastMkt('P1')[9] < 0n, 'P1 freeze food with flag=1 preserved rawFlag');
  assert.equal(lastMkt('P2')[7], 0n, 'P2 bought offer 2');
  assert.ok(lastMkt('P2')[6] > 0n, 'P2 offer 1 untouched');

  // Shuffle field order (reconnect simulation) & verify AP_AUTH_PULSE re-delivers AP_SessionToken
  srv.setPresence(['P2', 'P1'], 2n, GameplayMode.RoomPlay);
  const pulseReconnect = srv.tick(15, ['AP_AUTH_PULSE']);
  assert.ok(pulseReconnect.some(m => m.name === 'AP_SessionToken' && m.target === 'P1'), 'reconnecting P1 receives AP_SessionToken');
  assert.ok(pulseReconnect.some(m => m.name === 'AP_SessionToken' && m.target === 'P2'), 'reconnecting P2 receives AP_SessionToken');

  srv.enqueueAuth(tokens.P2, 2n, 1n, roundOne, 2n, 202n, 0n, 0n, 0n);
  srv.enqueueAuth(tokens.P1, 2n, 1n, roundOne, 3n, 103n, 0n, 0n, 0n);
  srv.flushAll();
  const duelState = srv.graphs.get('_GSTS_AP_DuelProbe');
  assert.equal(duelState.phase, 3n, 'Duel entered combat phase');

  // Security negative: direct stage-origin AP_DuelRequest(action=-2) during active combat MUST NOT forge a win!
  assert.deepEqual(srv.sendLuaSignal('AP_DuelRequest', {
    action: -2n, round: roundOne, sequence: duelState.battleAttempt, token: 0n, from: 1n, to: 0n, flag: 0n,
  }), [], 'direct stage-origin forged Duel receipt (action=-2, flag=0) must be rejected');
  assert.equal(duelState.phase, 3n, 'forged Duel receipt must not settle combat');
  assert.equal(duelState.settlements, 0n);

  let replay1;
  let replay2;
  for (let t = 16; t <= 140 && (!replay1 || !replay2); t += 1) {
    const out = srv.tick(t, ['AP_DuelClock', 'AP_DuelFightClock']);
    replay1 ??= out.find(m => m.name === 'AP_DuelReplay' && m.target === 'P1');
    replay2 ??= out.find(m => m.name === 'AP_DuelReplay' && m.target === 'P2');
  }
  assert.ok(replay1 && replay2, 'both Duel players received authoritative replay');
  assert.deepEqual(replay1.values, replay2.values, 'both Duel players received identical replay');
});

test('Solo lifecycle graph (friendDuel: false) boots BGM, toggles audio, blocks multiplayer exit, and settles solo exit once', () => {
  const srv = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play, {}, compiledSolo);
  srv.tick(2, ['AP_BGM_BOOT']);
  assert.equal(srv.playerVars.get('Solo').get('AP_BgmState'), 1n);

  const effBeforeToggle = srv.effects.length;
  srv.sendLuaSignal('AP_AudioBgm', { enabled: false, trackId: 0n });
  assert.deepEqual(srv.effects.slice(effBeforeToggle), [['toggleBgm', 'Solo', false]]);
  assert.equal(srv.playerVars.get('Solo').get('AP_BgmState'), 2n);

  // Even on solo graph, if >1 player is ever on field, AP_StageExit is blocked
  const earlyExitPayload = { outcomeCode: 0n, qualified: false, wins: 0n, rounds: 0n, placement: 0n };
  srv.setPresence(['Solo', 'Guest'], 2n, GameplayMode.RoomPlay);
  srv.sendLuaSignal('AP_StageExit', earlyExitPayload);
  assert.equal(srv.stageSettlements.length, 0);
  assert.ok(srv.logs.includes('AUTO_PETS_EXIT blocked_multiplayer'));

  // With 1 player on field, AP_StageExit settles exactly once even if clicked repeatedly
  srv.setPresence(['Solo'], 1n, GameplayMode.Play);
  const effBeforeExit = srv.effects.length;
  srv.enqueueLuaSignal('AP_StageExit', earlyExitPayload);
  srv.enqueueLuaSignal('AP_StageExit', earlyExitPayload);
  srv.flushAll();
  assert.equal(srv.stageSettlements.length, 1);
  assert.deepEqual(srv.effects.slice(effBeforeExit), [
    ['toggleBgm', 'Solo', false],
    ['setEscapeValidity', 'Solo', false],
    ['setSettlement', 'Solo', 'undefined'],
    ['setScoreboard', 'Solo', 1n, '胜场', 0n],
    ['setScoreboard', 'Solo', 2n, '回合', 0n],
    ['setRanking', 'Solo', 0n],
    ['settleStage'],
  ]);
});

for (const first of ['authenticated', 'direct']) {
  test(`Friend build solo stage exit settles cleanly once (${first} first)`, () => {
    const srv = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play);
    const { tokens: { Solo } } = srv.issueTokens(2);
    const qualifiedExit = { outcomeCode: 0n, qualified: true, wins: 2n, rounds: 3n, placement: 0n };
    const requests = {
      authenticated: () => srv.enqueueAuth(Solo, 5n, 0n, 1n, 2n, 3n, 0n),
      direct: () => srv.enqueueLuaSignal('AP_StageExit', qualifiedExit),
    };
    const other = first === 'authenticated' ? 'direct' : 'authenticated';
    const effBefore = srv.effects.length;
    requests[first]();
    requests[other]();
    requests[first]();
    srv.flushAll();
    assert.equal(srv.stageSettlements.length, 1);
    assert.deepEqual(srv.effects.slice(effBefore).filter(([e]) => e !== 'stopTimer'), [
      ['toggleBgm', 'Solo', false],
      ['setEscapeValidity', 'Solo', true],
      ['setSettlement', 'Solo', 'undefined'],
      ['setScoreboard', 'Solo', 1n, '胜场', 2n],
      ['setScoreboard', 'Solo', 2n, '回合', 3n],
      ['setRanking', 'Solo', 2n],
      ['settleStage'],
    ]);
  });
}

test('Fault injection: solo exit preparation failure permits retry, while unknown platform settlement outcome is not repeated', () => {
  const exitPayload = { outcomeCode: 0n, qualified: true, wins: 1n, rounds: 2n, placement: 0n };
  let failPrep = true;
  const srvPrep = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play, {
    beforeSettlement() {
      if (failPrep) throw Error('fixture failed before calling settleStage');
    },
  });
  const { tokens: { Solo: tokPrep } } = srvPrep.issueTokens(2);
  assert.throws(() => srvPrep.authSignal(tokPrep, 5n, 0n, 1n, 1n, 2n, 0n), /fixture failed before calling settleStage/);
  assert.equal(srvPrep.stageSettlements.length, 0);
  failPrep = false;
  srvPrep.sendLuaSignal('AP_StageExit', exitPayload);
  srvPrep.authSignal(tokPrep, 5n, 0n, 1n, 1n, 2n, 0n);
  assert.equal(srvPrep.stageSettlements.length, 1);

  const srvLost = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play, {
    platformSettlement() { throw Error('fixture lost the result after entering settleStage'); },
  });
  const { tokens: { Solo: tokLost } } = srvLost.issueTokens(2);
  assert.throws(() => srvLost.sendLuaSignal('AP_StageExit', exitPayload), /fixture lost the result after entering settleStage/);
  srvLost.authSignal(tokLost, 5n, 0n, 1n, 1n, 2n, 0n);
  srvLost.sendLuaSignal('AP_StageExit', exitPayload);
  assert.equal(srvLost.stageSettlements.length, 1);
});

function startFriendDuelCombat(faults) {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n, GameplayMode.RoomPlay, faults);
  const { tokens } = srv.issueTokens(2);
  srv.authSignal(tokens.P1, 1n, 0n, 0n, 1n);
  srv.authSignal(tokens.P2, 1n, 0n, 0n, 1n);
  srv.authSignal(tokens.P1, 1n, 2n, 0n, 2n);
  srv.authSignal(tokens.P2, 1n, 2n, 0n, 2n);
  const match = srv.stageVars.get('AP_MatchId');
  const duel = srv.graphs.get('_GSTS_AP_DuelProbe');
  let now = 2;
  const tick = () => srv.tick(++now, ['AP_DuelClock', 'AP_DuelFightClock']);
  tick();
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 2n);
  const round = match * 65536n + 1n;
  // Both players buy 1 pet before readying so duel enters combat (phase=3n)
  srv.authSignal(tokens.P1, 2n, 11n, round, 1n, 101n, 1n, 0n, 0n);
  srv.authSignal(tokens.P2, 2n, 11n, round, 1n, 201n, 1n, 0n, 0n);
  srv.authSignal(tokens.P1, 2n, 1n, round, 2n, 102n, 0n, 0n, 0n);
  srv.authSignal(tokens.P2, 2n, 1n, round, 2n, 202n, 0n, 0n, 0n);
  assert.equal(duel.phase, 3n, 'duel has live combat work to reset');
  return { srv, tokens, match, duel, tick };
}

for (const missingSignal of ['AP_DuelFightReset', 'AP_MatchUpdate']) {
  test(`Fault injection: abandoning Friend Duel holds mode lock while ${missingSignal} is dropped`, () => {
    let drop = true;
    let dropped = 0;
    const { srv, tokens, match, duel, tick } = startFriendDuelCombat({
      dropSignal(name, params) {
        if (!drop || name !== missingSignal || (name === 'AP_MatchUpdate' && params.phase !== 0n)) return false;
        dropped += 1;
        return true;
      },
    });
    // Both players leave active Friend Duel -> AP_DuelClock detects abandonment and begins cleanup
    srv.authSignal(tokens.P1, 1n, 4n, 0n, 3n, match);
    srv.authSignal(tokens.P2, 1n, 4n, 0n, 3n, match);
    for (let attempt = 0; attempt < 3; attempt += 1) tick();

    assert.ok(dropped >= 1, `expected dropped ${missingSignal} attempts`);
    assert.equal(srv.stageVars.get('AP_MatchPhase'), 3n);
    assert.equal(srv.stageVars.get('AP_GameMode'), 2n);
    const [blockedStart] = srv.authSignal(tokens.P1, 1n, 2n, 0n, 4n, match);
    assert.equal(blockedStart.values[4], 4n, 'unconfirmed cleanup must block a new Friend Duel');

    drop = false;
    tick();
    assert.equal(srv.stageVars.get('AP_MatchPhase'), 0n);
    assert.equal(srv.stageVars.get('AP_GameMode'), 0n);
    assert.equal(duel.phase, 0n);
  });
}

test('Friend Duel lifecycle releases only after cleanup, rejects stale generations, and survives ten cycles', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  const { tokens } = srv.issueTokens(2);
  const duel = srv.graphs.get('_GSTS_AP_DuelProbe');
  const phase = () => srv.stageVars.get('AP_MatchPhase') ?? 0n;
  const generation = () => srv.stageVars.get('AP_MatchId') ?? 0n;
  let request = 0n;
  let now = 2;
  const choose = (player, mode) => srv.authSignal(tokens[player], 1n, mode, 0n, ++request, generation()).find(
    msg => msg.name === 'AP_GameLobby' && msg.target === player);
  const tick = () => srv.tick(++now, ['AP_DuelClock', 'AP_DuelFightClock']);

  for (let cycle = 0; cycle < 10; cycle += 1) {
    choose('P1', 0n);
    choose('P2', 0n);
    assert.equal(choose('P1', 2n).values[4], 10n);
    const started = choose('P2', 2n);
    assert.deepEqual(started.values.slice(10), [BigInt(cycle + 1), 1n, 1n]);
    assert.equal(phase(), 1n);

    // Stage-origin client cannot forge AP_MatchUpdate
    assert.deepEqual(srv.sendLuaSignal('AP_MatchUpdate', {
      matchId: generation(), phase: 0n, ticket: 0n,
    }), []);
    assert.equal(phase(), 1n);

    tick();
    assert.equal(phase(), 2n);
    const activeRound = generation() * 65536n + 1n;
    // Stale generation command must be ignored
    assert.deepEqual(srv.authSignal(tokens.P1, 2n, 11n, activeRound - 65536n, 1n, 99n, 1n, 0n, 0n), []);

    // Both players abandon (participant=2n) -> AP_DuelClock cleans up -> IDLE
    assert.equal(choose('P1', 4n).values[12], 2n);
    assert.equal(choose('P2', 4n).values[12], 2n);
    for (let step = 0; step < 3 && phase() !== 0n; step += 1) tick();
    assert.equal(phase(), 0n);
    assert.equal(srv.stageVars.get('AP_GameMode'), 0n);
    assert.equal(duel.phase, 0n);
    assert.equal(srv.activeTimers.has('AP_DuelFightClock'), false);
  }
});

test('Friend Duel cancels cleanly during STARTING and times out if players disconnect', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  const { tokens } = srv.issueTokens(2);
  let request = 0n;
  const phase = () => srv.stageVars.get('AP_MatchPhase');
  const generation = () => srv.stageVars.get('AP_MatchId') ?? 0n;
  const choose = (player, mode) => srv.authSignal(tokens[player], 1n, mode, 0n, ++request, generation()).at(0);

  choose('P1', 0n);
  choose('P2', 0n);
  choose('P1', 2n);
  choose('P2', 2n);
  assert.equal(phase(), 1n);
  assert.equal(choose('P1', 3n).values[11], 3n);
  srv.tick(3, ['AP_DuelClock']);
  assert.equal(phase(), 0n);

  // Start again, then players leave -> AP_MATCH_START timeout cleans up cleanly
  choose('P1', 2n);
  choose('P2', 2n);
  assert.equal(phase(), 1n);
  srv.setPresence([], 2n, GameplayMode.RoomPlay);
  srv.tick(18, ['AP_MATCH_START', 'AP_DuelClock']);
  assert.equal(phase(), 0n);
  srv.setPresence(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  assert.equal(choose('P1', 0n).values[4], 8n);
});

for (const lua of [lua53, lua54]) {
  test(`${lua}: real turtle_online_bridge.lua routes lobby, duel, BGM, and exit through AP_AuthAction and blocks online room`, () => {
    const script = `
package.path = "src/?.lua;platform/?.lua;" .. package.path
local bridge_mod = require("turtle_online_bridge")
local sent, handlers = {}, {}
local transport = {
    register = function(name, cb) handlers[name] = cb end,
    unregister = function(name) handlers[name] = nil end,
    send = function(name, fields)
        local vals = {}
        for i, f in ipairs(fields) do vals[i] = f[2] end
        sent[#sent + 1] = {name = name, values = vals}
    end,
}
local b = bridge_mod.new({transport = transport})
assert(b.connect())
assert(handlers.AP_SessionToken ~= nil, "must register AP_SessionToken on connect")
assert(#sent == 1 and sent[1].name == "AP_GameChooseMode")

-- Deliver targeted AP_SessionToken -> auto-triggers authenticated lobby query via AP_AuthAction(kind=1)
handlers.AP_SessionToken("AP_SessionToken", {123456, 789012, 42})
assert(#sent == 2 and sent[2].name == "AP_AuthAction")
assert(sent[2].values[1] == 123456 and sent[2].values[2] == 789012 and sent[2].values[3] == 42 and sent[2].values[4] == 1 and sent[2].values[5] == 0)

-- Sync lobby with 2 present players -> BGM (kind=4), Exit (kind=5), reject room, request duel (kind=1, mode=2), cancel (kind=1, mode=3)
handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 0, 0, sent[2].values[7], 2, 0, 4, 0, 0, 0, 0})
assert(b.set_bgm(false))
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 4 and sent[#sent].values[5] == 0)
assert(b.request_exit_stage())
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 5)
local sent_before_room = #sent
local ok_room, err_room = b.request_mode("room")
assert(not ok_room and err_room == "invalid_mode")
assert(#sent == sent_before_room, "online room must not transmit any signal")

assert(b.request_mode("friend_duel"))
local duel_req = sent[#sent]
assert(duel_req.name == "AP_AuthAction" and duel_req.values[4] == 1 and duel_req.values[5] == 2)
-- Server replies reason=10 (waiting for friend ready), then client cancels via mode=3
handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 2, 10, duel_req.values[7], 2, 0, 4, duel_req.values[7], 0, 0, 0})
assert(b.cancel_pending())
local cancel_req = sent[#sent]
assert(cancel_req.name == "AP_AuthAction" and cancel_req.values[4] == 1 and cancel_req.values[5] == 3)
handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 3, 0, cancel_req.values[7], 2, 0, 4, cancel_req.values[7], 0, 0, 0})

-- Enter Duel and send shop buy -> AP_AuthAction(kind=2)
assert(b.request_mode("friend_duel"))
local start_req = sent[#sent]
local raw_shop = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0}
handlers.AP_GameLobby("AP_GameLobby", {2, 2, 0, 2, 0, start_req.values[7], 2, 4, 4, start_req.values[7], 1, 2, 1})
handlers.AP_DuelSnapshot("AP_DuelSnapshot", {2, 1, 65537, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
handlers.AP_DuelMarket("AP_DuelMarket", {65537, 1, raw_shop})
assert(b.send_shop_action("buy", {offer = 2, target = 1}))
local duel_pkt = sent[#sent]
assert(duel_pkt.name == "AP_AuthAction" and duel_pkt.values[1] == 123456 and duel_pkt.values[4] == 2 and duel_pkt.values[5] == 11 and duel_pkt.values[9] == 2)
b.destroy()
print("LUA_AUTH_BRIDGE_OK")
`;
    const out = execFileSync(lua, ['-E', '-e', script], { cwd: repoRoot, encoding: 'utf8', timeout: 15_000 }).trim();
    assert.ok(out.endsWith('LUA_AUTH_BRIDGE_OK'), out);
  });
}

test('Friend 1v1 P2-first full dual-end lifecycle: no-AI guard, STARTING cancel, deadline expiry, private shops, battle/lives/win parity, leave & rematch', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  const { tokens } = srv.issueTokens(2);
  assert.equal(srv.playerVars.get('P1').get('AP_AuthSlot'), 1n);
  assert.equal(srv.playerVars.get('P2').get('AP_AuthSlot'), 2n);

  // Symmetric lobby: both P2 and P1 see duelReason=0n, and present == 2 alone never auto-starts Friend 1v1
  const [p2Lobby] = srv.authSignal(tokens.P2, 1n, 0n, 0n, 1n);
  const [p1Lobby] = srv.authSignal(tokens.P1, 1n, 0n, 0n, 1n);
  assert.equal(p2Lobby.values[7], 0n, 'P2 can initiate Friend 1v1');
  assert.equal(p1Lobby.values[7], 0n, 'P1 can also initiate Friend 1v1 symmetrically');
  assert.equal(srv.stageVars.get('AP_GameMode') ?? 0n, 0n);

  // Friend 1v1 never allows AI fill when only 1 player is present
  srv.setPresence(['P2'], 2n, GameplayMode.RoomPlay);
  assert.equal(srv.authSignal(tokens.P2, 1n, 2n, 1n, 2n)[0].values[4], 1n);
  assert.equal(srv.stageVars.get('AP_GameMode') ?? 0n, 0n);
  srv.setPresence(['P1', 'P2'], 2n, GameplayMode.RoomPlay);

  // Match 1: P2 readies first (reason=10), P1 confirms -> STARTING (matchId=1), then P2 cancels while STARTING before enrollment
  assert.equal(srv.authSignal(tokens.P2, 1n, 2n, 0n, 3n, 0n)[0].values[4], 10n, 'first player P2 waits for friend');
  assert.equal(srv.stageVars.get('AP_MatchPhase') ?? 0n, 0n);
  const start1 = srv.authSignal(tokens.P1, 1n, 2n, 0n, 2n, 0n);
  assert.equal(start1.length, 2);
  assert.equal(srv.stageVars.get('AP_MatchId'), 1n);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 1n);
  // P2 cancels STARTING -> ENDING -> AP_DuelClock cleans up -> IDLE
  assert.equal(srv.authSignal(tokens.P2, 1n, 3n, 0n, 4n, 1n)[0].values[11], 3n);
  srv.tick(3, ['AP_DuelClock']);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 0n);
  assert.equal(srv.stageVars.get('AP_GameMode'), 0n);

  // Match 2: AP_MatchDeadline expiry in STARTING blocks duel enrollment and returns to IDLE with result=8
  assert.equal(srv.authSignal(tokens.P2, 1n, 2n, 0n, 5n, 1n)[0].values[4], 10n);
  srv.authSignal(tokens.P1, 1n, 2n, 0n, 3n, 1n);
  assert.equal(srv.stageVars.get('AP_MatchId'), 2n);
  const deadline = srv.stageVars.get('AP_MatchDeadline');
  assert.ok(deadline > 0n);
  // Tick AP_DuelClock right at deadline BEFORE AP_MATCH_START -> must NOT enroll or emit snapshots!
  assert.deepEqual(srv.tick(Number(deadline), ['AP_DuelClock']), []);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 1n);
  // AP_MATCH_START fires -> transitions to ENDING(3) with AP_MatchResult=8 -> AP_DuelClock resets to IDLE(0)
  srv.tick(Number(deadline) + 1, ['AP_MATCH_START', 'AP_DuelClock']);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 0n);
  assert.equal(srv.stageVars.get('AP_MatchResult'), 8n);

  // Match 3: P2 initiates, P1 confirms -> atomic STARTING -> RUNNING transition
  assert.equal(srv.authSignal(tokens.P2, 1n, 2n, 0n, 6n, 2n)[0].values[4], 10n);
  srv.authSignal(tokens.P1, 1n, 2n, 0n, 4n, 2n);
  const matchId = srv.stageVars.get('AP_MatchId');
  assert.equal(matchId, 3n);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 1n);

  const openMsgs = srv.tick(Number(deadline) + 2, ['AP_DuelClock']);
  // AP_MatchPhase is now RUNNING (2n) atomically on the enrollment tick!
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 2n);
  const s1 = openMsgs.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1');
  const s2 = openMsgs.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P2');
  const m1 = openMsgs.find(m => m.name === 'AP_DuelMarket' && m.target === 'P1');
  const m2 = openMsgs.find(m => m.name === 'AP_DuelMarket' && m.target === 'P2');
  assert.ok(m1 && m2, 'both players receive initial private markets');
  assert.equal(s1.values[1], 1n, 'P1 seat 1');
  assert.equal(s2.values[1], 2n, 'P2 seat 2');
  assert.equal(s1.values[13], 5n, 'P1 starts with 5 lives');
  assert.equal(s2.values[13], 5n, 'P2 starts with 5 lives');

  const round1 = matchId * 65536n + 1n;
  // Security: spoofed direct AP_DuelRequest, out-of-range flag p7, and wrong matchId rejected
  assert.deepEqual(srv.sendLuaSignal('AP_DuelRequest', {
    action: 11n, round: round1, sequence: 1n, token: 99n, from: 1n, to: 1n, flag: 64004n,
  }), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, 11n, round1, 1n, 99n, 1n, 1n, 4n), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, 11n, (matchId - 1n) * 65536n + 1n, 1n, 99n, 1n, 1n, 0n), []);

  // Private shop divergence: P1 buys offers 1 & 2, moves 1->2, sells 2, buys food 1, rerolls; P2 buys offer 3 & freezes offer 1
  const p1Buy1 = srv.authSignal(tokens.P1, 2n, 11n, round1, 1n, 101n, 1n, 1n, 0n);
  assert.equal(p1Buy1.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1').values[8], 2n);
  const p1Buy2 = srv.authSignal(tokens.P1, 2n, 11n, round1, 2n, 102n, 2n, 2n, 0n);
  assert.equal(p1Buy2.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1').values[8], 3n);
  const p1Move = srv.authSignal(tokens.P1, 2n, 14n, round1, 3n, 103n, 1n, 2n, 0n);
  assert.equal(p1Move.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1').values[8], 4n);
  const p1Sell = srv.authSignal(tokens.P1, 2n, 13n, round1, 4n, 104n, 0n, 2n, 0n);
  assert.equal(p1Sell.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1').values[8], 5n);
  const p1Feed = srv.authSignal(tokens.P1, 2n, 16n, round1, 5n, 105n, 1n, 1n, 0n);
  assert.equal(p1Feed.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1').values[8], 6n);
  const p1Roll = srv.authSignal(tokens.P1, 2n, 10n, round1, 6n, 106n, 0n, 0n, 0n);
  const p1MktAfter = p1Roll.find(m => m.name === 'AP_DuelMarket' && m.target === 'P1').values[2];
  assert.equal(p1MktAfter[2], 1n, 'P1 gold: 10 - 3 - 3 + 1 - 3 - 1 = 1');

  const p2Buy = srv.authSignal(tokens.P2, 2n, 11n, round1, 1n, 201n, 3n, 1n, 0n);
  assert.equal(p2Buy.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P2').values[8], 2n);
  const p2Freeze = srv.authSignal(tokens.P2, 2n, 17n, round1, 2n, 202n, 1n, 0n, 1n);
  const p2MktAfter = p2Freeze.find(m => m.name === 'AP_DuelMarket' && m.target === 'P2').values[2];
  assert.equal(p2MktAfter[2], 7n, 'P2 gold unaffected by P1 actions');
  assert.ok(p2MktAfter[6] < 0n, 'P2 pet offer 1 frozen');
  assert.notDeepEqual(p1MktAfter.slice(6, 11), p2MktAfter.slice(6, 11), 'P1 and P2 maintain divergent private shops');

  // Ready both -> battle resolves -> settlement -> both advance -> Round 2!
  srv.authSignal(tokens.P1, 2n, 1n, round1, 7n, 107n, 0n, 0n, 0n);
  srv.authSignal(tokens.P2, 2n, 1n, round1, 3n, 203n, 0n, 0n, 0n);
  let t = Number(deadline) + 3;
  let r1Replay1, r1Replay2, r1Snap1, r1Snap2;
  for (; t < Number(deadline) + 120 && (!r1Replay1 || !r1Replay2); t += 1) {
    const out = srv.tick(t, ['AP_DuelClock', 'AP_DuelFightClock']);
    r1Replay1 ??= out.find(m => m.name === 'AP_DuelReplay' && m.target === 'P1');
    r1Replay2 ??= out.find(m => m.name === 'AP_DuelReplay' && m.target === 'P2');
    r1Snap1 = out.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1') ?? r1Snap1;
    r1Snap2 = out.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P2') ?? r1Snap2;
  }
  assert.ok(r1Replay1 && r1Replay2, 'both players receive Round 1 replay');
  assert.deepEqual(r1Replay1.values, r1Replay2.values, 'P1 and P2 receive identical replay');
  assert.equal(r1Snap1.values[13], r1Snap2.values[14], 'P1 lives == P2 opponentLives');
  assert.equal(r1Snap2.values[13], r1Snap1.values[14], 'P2 lives == P1 opponentLives');

  // Advance both to Round 2
  srv.authSignal(tokens.P1, 2n, 2n, round1, 8n, 108n, 0n, 0n, 0n);
  const adv2 = srv.authSignal(tokens.P2, 2n, 2n, round1, 4n, 204n, 0n, 0n, 0n);
  const r2Snap1 = adv2.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1');
  const r2Snap2 = adv2.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P2');
  assert.equal(r2Snap1.values[2], matchId * 65536n + 2n, 'P1 entered Round 2');
  assert.equal(r2Snap2.values[2], matchId * 65536n + 2n, 'P2 entered Round 2');
  // Late Round 1 buy must not mutate Round 2 shop
  const lateR1 = srv.authSignal(tokens.P1, 2n, 11n, round1, 1n, 199n, 1n, 2n, 0n);
  assert.equal(lateR1.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P1').values[8], 1n, 'late Round 1 action did not advance Round 2 sequence');

  // Mid-match leave by P1 -> P2 (seat 2) wins by forfeit -> cleanup -> clean rematch (matchId=4)
  const leaveAck = srv.authSignal(tokens.P1, 1n, 4n, 0n, 5n, matchId);
  assert.equal(leaveAck[0].values[12], 2n, 'P1 marked participant=2 after leave');
  const forfeitMsgs = srv.tick(t + 1, ['AP_DuelClock']);
  const p2Win = forfeitMsgs.find(m => m.name === 'AP_DuelSnapshot' && m.target === 'P2');
  assert.equal(p2Win.values[3], 2n, 'duel ended');
  assert.equal(p2Win.values[9], 2n, 'P2 (seat 2) declared winner');
  assert.equal(p2Win.values[10], 2n, 'forfeit reason=2');
  srv.tick(t + 2, ['AP_DuelClock']);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 0n, 'match returned to IDLE');

  // Clean rematch: P1 initiates first, P2 confirms -> matchId increments to 4!
  assert.equal(srv.authSignal(tokens.P1, 1n, 2n, 0n, 6n, matchId)[0].values[4], 10n);
  const rematch = srv.authSignal(tokens.P2, 1n, 2n, 0n, 7n, matchId);
  assert.equal(rematch.length, 2);
  assert.equal(srv.stageVars.get('AP_MatchId'), 4n);
  srv.tick(t + 3, ['AP_DuelClock']);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 2n);
  // Late packet from previous matchId (3) is strictly discarded
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, 11n, round1, 1n, 301n, 1n, 1n, 0n), []);
});
