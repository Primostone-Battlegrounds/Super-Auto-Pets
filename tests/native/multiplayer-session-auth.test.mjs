import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import { turtleGraphNames, turtleOnlineGraphs } from '../../platform/turtle-native.mjs';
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

const SettlementStatus = { Undefined: 'undefined' };
const ids = Object.fromEntries(Object.keys(turtleGraphNames).map((key, index) => [key, 1073741825 + index]));
const compiled = turtleOnlineGraphs(lua53, lua54, parse, ids, { includeDuel: true, catalogProfile: 'release' });

/**
 * Unified multi-graph Miliastra VM harness.
 * Models the real platform semantics:
 *  - Every client Lua ServerSignal arrives with signalSourceEntity === stage && eventSourceEntity === stage.
 *  - Every server-to-server f.sendSignal() is ASYNCHRONOUSLY queued and drained after the active callback returns,
 *    ensuring zero reliance on synchronous signal execution or mutable stage-level actor handoff.
 *  - Every server-to-client f.sendSignal('client:...', player, ...) is strictly targeted to `player`.
 */
function createMultiGraphServer(initialPlayers, expectedCount = BigInt(initialPlayers.length),
  entry = GameplayMode.RoomPlay, faults = {}) {
  const stage = Symbol('stage');
  let field = initialPlayers.slice();
  let expected = expectedCount;
  let playMode = entry;
  let now = 0n;
  let randStep = 0n;

  const stageVars = new Map();
  const playerVars = new Map();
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
    setPlayerSettlementSuccessStatus: (...args) => {
      faults.beforeSettlement?.();
      effects.push(['setSettlement', ...args]);
    },
    settleStage: () => {
      effects.push(['settleStage']);
      const room = graphs.get('_GSTS_AP_EightRoom');
      const fight = graphs.get('_GSTS_AP_EightFight');
      stageSettlements.push({
        mode: stageVars.get('AP_GameMode') ?? 0n,
        phase: stageVars.get('AP_MatchPhase') ?? 0n,
        ticket: stageVars.get('AP_RoomTicket'),
        owners: room.owners.length,
        stocks: room.stocks.size,
        replays: room.replayTeams.size,
        fights: fight.fights.size,
        openers: fight.openers.size,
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

  for (const gSpec of compiled.graphs) {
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

  // Enqueue a Lua client signal WITHOUT draining immediately (to test same-frame concurrent interleaving)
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

  function tick(seconds, timerNames = ['AP_BGM_BOOT', 'AP_AUTH_PULSE', 'AP_DuelClock', 'AP_DuelFightClock', 'AP_RoomClock']) {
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

  // Boot all stage graphs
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
  const srv = createMultiGraphServer(['P1', 'P2', 'P3'], 3n, GameplayMode.RoomPlay);
  assert.ok(srv.stageVars.get('AP_SessionEpoch') > 0n);
  assert.ok(srv.stageVars.get('AP_AuthTicket') >= 1000n);

  const { tokens } = srv.issueTokens(2);
  assert.deepEqual(Object.keys(tokens).sort(), ['P1', 'P2', 'P3']);
  // Distinct 62-bit tokens and distinct permanent AP_AuthSlot (1..3)
  assert.notEqual(tokens.P1.a, tokens.P2.a);
  assert.notEqual(tokens.P2.a, tokens.P3.a);
  assert.equal(tokens.P1.epoch, tokens.P2.epoch);
  assert.equal(srv.playerVars.get('P1').get('AP_AuthSlot'), 1n);
  assert.equal(srv.playerVars.get('P2').get('AP_AuthSlot'), 2n);
  assert.equal(srv.playerVars.get('P3').get('AP_AuthSlot'), 3n);

  // Unauthenticated direct stage-source signals MUST fail in multiplayer
  assert.deepEqual(srv.sendLuaSignal('AP_GameChooseMode', { mode: 0n, fill: false, requestId: 1n }), []);
  assert.deepEqual(srv.sendLuaSignal('AP_GameChooseMode', { mode: 256000n, fill: false, requestId: 1n }), []);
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

test('Concurrent 2-player Duel over stage-origin AP_AuthAction: isolated shops, freeze flag, battle, and per-player BGM/Exit', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n, GameplayMode.RoomPlay);
  const { tokens } = srv.issueTokens(2);

  // Same-frame interleaved lobby sync from P1 & P2 before async queue drains
  srv.enqueueAuth(tokens.P1, 1n, 0n, 0n, 1n);
  srv.enqueueAuth(tokens.P2, 1n, 0n, 0n, 1n);
  const lobbyReplies = srv.flushAll();
  assert.equal(lobbyReplies.length, 2);
  const rP1 = lobbyReplies.find(m => m.target === 'P1');
  const rP2 = lobbyReplies.find(m => m.target === 'P2');
  assert.equal(rP1.values[7], 0n, 'P1 elected starter can start Duel');
  assert.equal(rP2.values[7], 6n, 'P2 guest cannot start Duel');

  // Non-starter P2 tries to start Duel -> rejected with reason=6, only sent to P2
  const denied = srv.authSignal(tokens.P2, 1n, 2n, 0n, 2n);
  assert.equal(denied.length, 1);
  assert.equal(denied[0].target, 'P2');
  assert.equal(denied[0].values[4], 6n);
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

  // P1 starts Duel -> both P1 and P2 receive mode=2
  const startReplies = srv.authSignal(tokens.P1, 1n, 2n, 0n, 2n);
  assert.equal(startReplies.length, 2);
  assert.equal(srv.stageVars.get('AP_GameMode'), 2n);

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

  // Security negative: internal Duel actions (<0) and out-of-range flag (>3) rejected via AP_AuthAction
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, -1n, roundOne, 1n, 0n, 0n, 0n, 0n), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, -2n, roundOne, 1n, 0n, 1n, 0n, 0n), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 2n, 17n, roundOne, 1n, 10n, 1n, 1n, 4n), []);

  // SAME-FRAME CONCURRENT INTERLEAVED BUY + FREEZE (tests stateless ticket+slot async queueing!)
  // P1 buys offer 1 (token=101), P2 buys offer 2 (token=201), P1 freezes food 1 with flag=1 (token=102)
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

  // Shuffle field order (reconnect simulation) and ready both concurrently -> authoritative Duel battle resolves!
  srv.setPresence(['P2', 'P1'], 2n, GameplayMode.RoomPlay);
  // Even after starter has AP_LobbyRequest > 0 and t > 10s, AP_AUTH_PULSE MUST still re-deliver AP_SessionToken for reconnect recovery!
  const pulseReconnect = srv.tick(15, ['AP_AUTH_PULSE']);
  assert.ok(pulseReconnect.some(m => m.name === 'AP_SessionToken' && m.target === 'P1'), 'reconnecting starter receives AP_SessionToken on AP_AUTH_PULSE');
  assert.ok(pulseReconnect.some(m => m.name === 'AP_SessionToken' && m.target === 'P2'), 'reconnecting guest receives AP_SessionToken on AP_AUTH_PULSE');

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

test('Concurrent 3-human + 5-bot 8-Player Room over stage-origin AP_AuthAction: zero cross-talk, full battle & Round 2', () => {
  const srv = createMultiGraphServer(['P1', 'P2', 'P3'], 3n, GameplayMode.RoomPlay);
  const { tokens } = srv.issueTokens(2);

  // Sync lobby & start 8-player room via P1
  srv.authSignal(tokens.P1, 1n, 0n, 0n, 1n);
  srv.authSignal(tokens.P1, 1n, 8n, 1n, 2n);
  assert.equal(srv.stageVars.get('AP_GameMode'), 8n);

  // Advance room clock until phase === 2 (preparation)
  const roomState = srv.graphs.get('_GSTS_AP_EightRoom');
  let t = 3;
  let prepMsgs = [];
  while (roomState.phase !== 2n && t < 30) {
    prepMsgs = srv.tick(t++, ['AP_RoomClock']);
  }
  assert.equal(roomState.phase, 2n, 'room reached preparation phase');
  assert.equal(prepMsgs.filter(m => m.name === 'AP_RoomView').length, 3);

  const roundOne = 65537n;
  // Security negative: bot-ticket injection (flag<0) and out-of-range flag (>3) rejected via AP_AuthAction
  assert.deepEqual(srv.authSignal(tokens.P1, 3n, 11n, roundOne, 1n, 1n, 0n, -1n, 99n), []);
  assert.deepEqual(srv.authSignal(tokens.P1, 3n, 11n, roundOne, 1n, 1n, 0n, 4n, 99n), []);
  // Direct stage-source forged ticket rejected in multiplayer
  assert.deepEqual(srv.sendLuaSignal('AP_RoomRequest', {
    action: 11n, round: roundOne, sequence: 1n, from: 1n, to: 0n, flag: 64004n, token: 99n,
  }), []);

  // SAME-FRAME CONCURRENT INTERLEAVED ROOM REQUESTS across 3 humans (async queued!)
  // P1 buys offer 1 (ack=11), P2 buys offer 2 + freezes food 1 flag=1 (ack=21,22), P3 buys offer 3 + readies (ack=31,32)
  srv.enqueueAuth(tokens.P1, 3n, 11n, roundOne, 1n, 1n, 0n, 0n, 11n);
  srv.enqueueAuth(tokens.P2, 3n, 11n, roundOne, 1n, 2n, 0n, 0n, 21n);
  srv.enqueueAuth(tokens.P3, 3n, 11n, roundOne, 1n, 3n, 0n, 0n, 31n);
  srv.enqueueAuth(tokens.P2, 3n, 17n, roundOne, 2n, 1n, 1n, 1n, 22n);
  srv.enqueueAuth(tokens.P3, 3n, 1n, roundOne, 2n, 0n, 0n, 0n, 32n);
  const views = srv.flushAll().filter(m => m.name === 'AP_RoomView');

  const lastView = p => views.filter(m => m.target === p).at(-1).values;
  const v1 = lastView('P1');
  const v2 = lastView('P2');
  const v3 = lastView('P3');
  assert.equal(v1[3], 1n, 'P1 seat 1');
  assert.equal(v2[3], 2n, 'P2 seat 2');
  assert.equal(v3[3], 3n, 'P3 seat 3');
  assert.equal(v1[4], 2n, 'P1 next_seq=2');
  assert.equal(v2[4], 3n, 'P2 next_seq=3');
  assert.equal(v3[4], 3n, 'P3 next_seq=3');
  assert.equal(v1[13], 11n, 'P1 ack=11');
  assert.equal(v2[13], 22n, 'P2 ack=22');
  assert.equal(v3[13], 32n, 'P3 ack=32');
  assert.equal(v1[7], false, 'P1 not ready yet');
  assert.equal(v2[7], false, 'P2 not ready yet');
  assert.equal(v3[7], true, 'P3 ready');
  assert.equal(v1[12][6], 0n, 'P1 bought offer 1');
  assert.equal(v2[12][7], 0n, 'P2 bought offer 2');
  assert.ok(v2[12][9] < 0n, 'P2 freeze food flag=1 applied');
  assert.equal(v3[12][8], 0n, 'P3 bought offer 3');

  // Shuffle field entity order (reconnect) & ready P1 + P2 concurrently
  srv.setPresence(['P3', 'P1', 'P2'], 3n, GameplayMode.RoomPlay);
  srv.enqueueAuth(tokens.P1, 3n, 1n, roundOne, 2n, 0n, 0n, 0n, 12n);
  srv.enqueueAuth(tokens.P2, 3n, 1n, roundOne, 3n, 0n, 0n, 0n, 23n);
  srv.flushAll();

  // Advance clock through bots + combat + settlement -> Round 2 preparation!
  const replaysSeen = new Set();
  while (roomState.round < 2n && t < 200) {
    const out = srv.tick(t++, ['AP_RoomClock']);
    for (const m of out) {
      if (m.name === 'AP_RoomReplay') replaysSeen.add(m.target);
    }
    if (roomState.phase === 4n) {
      // All 3 humans click Next Round via AP_AuthAction(kind=3, action=2)
      srv.enqueueAuth(tokens.P1, 3n, 2n, roundOne, 3n, 0n, 0n, 0n, 13n);
      srv.enqueueAuth(tokens.P2, 3n, 2n, roundOne, 4n, 0n, 0n, 0n, 24n);
      srv.enqueueAuth(tokens.P3, 3n, 2n, roundOne, 3n, 0n, 0n, 0n, 33n);
      srv.flushAll();
    }
  }
  assert.equal(roomState.round, 2n, 'room advanced to Round 2 after authenticated multi-player Round 1');
  assert.deepEqual([...replaysSeen].sort(), ['P1', 'P2', 'P3'], 'all 3 humans received their own Round 1 replay');

  // Solo StageExit via AP_AuthAction(kind=5) succeeds when present=1 & playerCount=1
  const solo = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play);
  const { tokens: soloToks } = solo.issueTokens(2);
  const soloBefore = solo.effects.length;
  solo.authSignal(soloToks.Solo, 5n);
  assert.deepEqual(solo.effects.slice(soloBefore), [
    ['toggleBgm', 'Solo', false],
    ['setSettlement', 'Solo', 'undefined'],
    ['settleStage'],
  ]);
});

function startSoloRoomFight(faults) {
  const srv = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play, faults);
  const { tokens: { Solo } } = srv.issueTokens();
  srv.authSignal(Solo, 1n, 0n, 0n, 1n);
  srv.authSignal(Solo, 1n, 8n, 0n, 2n);
  const match = srv.stageVars.get('AP_MatchId');
  const room = srv.graphs.get('_GSTS_AP_EightRoom');
  const fight = srv.graphs.get('_GSTS_AP_EightFight');
  let now = 2;
  const tick = () => srv.tick(++now, ['AP_RoomClock']);
  while (room.phase !== 2n && now < 16) tick();
  assert.equal(room.phase, 2n);
  assert.equal(room.owners.length, 1);
  assert.equal(room.stocks.size, 8);
  const round = match * 65536n + 1n;
  srv.authSignal(Solo, 3n, 1n, round, 1n, 0n, 0n, 0n, 1n);
  while (fight.fights.size === 0 && now < 90) tick();
  assert.equal(room.phase, 3n);
  assert.ok(fight.fights.size > 0, 'room has live fight work to clear');
  return { srv, Solo, match, room, fight, tick };
}

for (const first of ['authenticated', 'direct']) {
  test(`Solo eight-seat room stage exit cleans up before settling once (${first} first)`, () => {
    const { srv, Solo, match, tick } = startSoloRoomFight();

    // The client-only return leaves the room active. Query its state from the lobby.
    const lobby = srv.authSignal(Solo, 1n, 0n, 0n, 3n, match).find(msg => msg.name === 'AP_GameLobby');
    assert.equal(lobby.values[0], 8n);
    assert.deepEqual(lobby.values.slice(10), [match, 2n, 1n]);

    const requests = {
      authenticated: () => srv.enqueueAuth(Solo, 5n),
      direct: () => srv.enqueueLuaSignal('AP_StageExit', {}),
    };
    const other = first === 'authenticated' ? 'direct' : 'authenticated';
    const effectsBefore = srv.effects.length;
    requests[first]();
    requests[other]();
    requests[first]();
    srv.flushAll();
    const beforeCleanup = srv.stageSettlements.length;

    tick();
    const afterCleanup = srv.stageSettlements.length;
    requests[first]();
    requests[other]();
    srv.flushAll();

    assert.deepEqual({ beforeCleanup, afterCleanup, settlements: srv.stageSettlements }, {
      beforeCleanup: 0,
      afterCleanup: 1,
      settlements: [{
        mode: 0n, phase: 0n, ticket: 0n,
        owners: 0, stocks: 0, replays: 0, fights: 0, openers: 0,
      }],
    });
    assert.equal(srv.activeTimers.has('AP_MATCH_START'), false);
    assert.deepEqual(srv.effects.slice(effectsBefore).filter(([effect]) => effect !== 'stopTimer'), [
      ['toggleBgm', 'Solo', false], ['setSettlement', 'Solo', 'undefined'], ['settleStage'],
    ]);
  });
}

test('Fault injection: a preparation failure before the platform call permits a fresh exit request', () => {
  let fail = true;
  const { srv, Solo, tick } = startSoloRoomFight({
    beforeSettlement() {
      if (fail) throw Error('fixture failed before calling settleStage');
    },
  });
  srv.authSignal(Solo, 5n);
  assert.throws(tick, /fixture failed before calling settleStage/);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 0n);
  assert.equal(srv.stageSettlements.length, 0);

  fail = false;
  srv.sendLuaSignal('AP_StageExit', {});
  srv.authSignal(Solo, 5n);
  assert.equal(srv.stageSettlements.length, 1);
});

test('Fault injection: a platform call with an unknown outcome is not repeated', () => {
  const { srv, Solo, tick } = startSoloRoomFight({
    platformSettlement() { throw Error('fixture lost the result after entering settleStage'); },
  });
  srv.sendLuaSignal('AP_StageExit', {});
  assert.throws(tick, /fixture lost the result after entering settleStage/);
  assert.equal(srv.stageVars.get('AP_MatchPhase'), 0n);
  srv.authSignal(Solo, 5n);
  srv.sendLuaSignal('AP_StageExit', {});
  assert.equal(srv.stageSettlements.length, 1);
});

for (const missingSignal of ['AP_RoomFightReset', 'AP_MatchUpdate']) {
  for (const request of ['abandon match', 'exit stage']) {
    test(`Fault injection: ${request} holds the mode lock while ${missingSignal} is missing`, () => {
      let drop = true;
      let dropped = 0;
      const { srv, Solo, match, room, fight, tick } = startSoloRoomFight({
        dropSignal(name, params) {
          if (!drop || name !== missingSignal || (name === 'AP_MatchUpdate' && params.phase !== 0n)) return false;
          dropped += 1;
          return true;
        },
      });
      if (request === 'abandon match') srv.authSignal(Solo, 1n, 4n, 0n, 3n, match);
      else srv.authSignal(Solo, 5n);
      for (let attempt = 0; attempt < 4; attempt += 1) tick();

      assert.equal(dropped, 4, 'the existing room timer keeps sending fight resets');
      assert.equal(srv.stageVars.get('AP_MatchPhase'), 3n);
      assert.equal(srv.stageVars.get('AP_GameMode'), 8n);
      assert.equal(srv.stageVars.get('AP_RoomTicket'), 0n);
      assert.equal(room.stocks.size, 0);
      assert.equal(fight.fights.size > 0, missingSignal === 'AP_RoomFightReset');
      const [start] = srv.authSignal(Solo, 1n, 8n, 0n, 4n, match);
      assert.equal(start.values[4], 4n, 'an unconfirmed cleanup must block a new match');
      assert.equal(srv.stageSettlements.length, 0);

      drop = false;
      tick();
      assert.equal(srv.stageVars.get('AP_MatchPhase'), 0n);
      assert.equal(srv.stageVars.get('AP_GameMode'), 0n);
      assert.equal(fight.fights.size, 0);
      assert.equal(srv.stageSettlements.length, request === 'exit stage' ? 1 : 0);
    });
  }
}

test('Room lifecycle releases only after cleanup, rejects stale generations, and survives ten starts', () => {
  const srv = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play);
  const { tokens: { Solo } } = srv.issueTokens(2);
  const room = srv.graphs.get('_GSTS_AP_EightRoom');
  const fight = srv.graphs.get('_GSTS_AP_EightFight');
  const phase = () => srv.stageVars.get('AP_MatchPhase') ?? 0n;
  const generation = () => srv.stageVars.get('AP_MatchId') ?? 0n;
  let request = 0n;
  let now = 2;
  const choose = mode => srv.authSignal(Solo, 1n, mode, 0n, ++request, generation()).find(
    msg => msg.name === 'AP_GameLobby' && msg.target === 'Solo');
  const tick = () => srv.tick(++now, ['AP_RoomClock']);
  const assertReset = () => {
    assert.equal(phase(), 0n);
    assert.equal(srv.stageVars.get('AP_GameMode'), 0n);
    assert.equal(srv.stageVars.get('AP_RoomTicket'), 0n);
    assert.equal(room.stocks.size, 0);
    assert.equal(room.replayTeams.size, 0);
    assert.equal(room.owners.length, 0);
    assert.equal(fight.fights.size, 0);
    assert.equal(fight.openers.size, 0);
    assert.equal(srv.activeTimers.has('AP_MATCH_START'), false);
    assert.equal(srv.activeTimers.has('AP_DuelFightClock'), false);
  };

  for (let cycle = 0; cycle < 10; cycle += 1) {
    choose(0n);
    const started = choose(8n);
    assert.deepEqual(started.values.slice(10), [BigInt(cycle + 1), 1n, 1n]);
    assert.equal(phase(), 1n);
    assert.deepEqual(srv.sendLuaSignal('AP_MatchUpdate', {
      matchId: generation(), phase: 0n, ticket: 0n,
    }), []);
    assert.equal(phase(), 1n, 'a stage-origin client cannot release the match');
    for (let step = 0; step < 5 && phase() === 1n; step += 1) tick();
    assert.equal(phase(), 2n);
    assert.equal(room.stocks.size, 8);
    const activeRound = generation() * 65536n + 1n;
    const state = srv.authSignal(Solo, 3n, 0n, activeRound, 0n, 0n, 0n, 0n, 0n);
    assert.equal(state[0].values[12][2], 10n);
    assert.deepEqual(srv.authSignal(Solo, 3n, 11n, activeRound - 65536n, 1n, 1n, 0n, 0n, 99n), []);
    const invalidSwitch = choose(5n);
    assert.equal(invalidSwitch.values[4], 1n, 'friend mode still requires a second participant');
    assert.equal(phase(), 2n);
    assert.equal(choose(4n).values[11], 3n);
    tick();
    assertReset();
  }
  assert.equal(srv.timers.filter(timer => timer.name === 'AP_RoomClock').length, 1);
});

test('Room lifecycle cancels and times out initialization, and stops work during solo disconnect', () => {
  const srv = createMultiGraphServer(['Solo'], 1n, GameplayMode.Play);
  const { tokens: { Solo } } = srv.issueTokens(2);
  const room = srv.graphs.get('_GSTS_AP_EightRoom');
  let request = 0n;
  const phase = () => srv.stageVars.get('AP_MatchPhase');
  const generation = () => srv.stageVars.get('AP_MatchId') ?? 0n;
  const choose = mode => srv.authSignal(Solo, 1n, mode, 0n, ++request, generation()).at(0);
  choose(0n);
  choose(8n);
  assert.equal(choose(3n).values[11], 3n);
  srv.tick(3, ['AP_RoomClock']);
  assert.equal(phase(), 0n);

  choose(0n);
  choose(8n);
  srv.setPresence([], 1n, GameplayMode.Play);
  srv.tick(18, ['AP_MATCH_START', 'AP_RoomClock']);
  assert.equal(phase(), 0n);
  srv.setPresence(['Solo'], 1n, GameplayMode.Play);
  assert.equal(choose(0n).values[4], 8n);
  choose(8n);
  for (const at of [19, 20, 21]) srv.tick(at, ['AP_RoomClock']);
  assert.equal(phase(), 2n);
  srv.setPresence([], 1n, GameplayMode.Play);
  srv.tick(22, ['AP_RoomClock']);
  srv.setPresence(['Solo'], 1n, GameplayMode.Play);
  const resume = srv.authSignal(Solo, 3n, 0n, 196609n);
  assert.equal(resume[0].values[12][2], 10n, 'returning owner can sync before room clock sees recovery');
  srv.tick(23, ['AP_RoomClock']);
  const stock = structuredClone(room.stocks);
  srv.setPresence([], 1n, GameplayMode.Play);
  for (let at = 24; at <= 38; at += 1) {
    assert.deepEqual(srv.tick(at, ['AP_RoomClock']), []);
    assert.deepEqual(room.stocks, stock);
  }
  srv.tick(39, ['AP_RoomClock']);
  assert.equal(phase(), 0n);
  assert.equal(room.stocks.size, 0);
});

test('Solo room fills seven bot seats, returns a final ranking, and permits another start', () => {
  const srv = createMultiGraphServer(['Solo'], 1n, GameplayMode.RoomPlay);
  const { tokens: { Solo } } = srv.issueTokens(2);
  const room = srv.graphs.get('_GSTS_AP_EightRoom');
  srv.authSignal(Solo, 1n, 0n, 0n, 1n);
  srv.authSignal(Solo, 1n, 8n, 0n, 2n);
  let sawReplay = false;
  let sawSettlement = false;
  let final;
  let lastPlayed = 0n;
  for (let at = 3; at < 2710; at += 1) {
    const output = srv.tick(at, ['AP_RoomClock']);
    const view = output.findLast(m => m.name === 'AP_RoomView');
    if (at === 5) {
      assert.equal(srv.stageVars.get('AP_MatchPhase'), 2n, 'RoomPlay with one expected player needs no loading wait');
      assert.equal(room.owners.length, 1);
      assert.equal(room.stocks.size, 8);
    }
    if (view?.values[1] === 2n && view.values[2] !== lastPlayed && view.values[8][0] > 0n) {
      lastPlayed = view.values[2];
      const shop = view.values[12];
      const offer = shop.slice(6, 9).findIndex(pet => pet > 0n);
      let sequence = view.values[4];
      if (offer >= 0 && shop[5] < 5n) {
        const buy = srv.authSignal(Solo, 3n, 11n, lastPlayed, sequence, BigInt(offer + 1));
        sequence = buy.find(m => m.name === 'AP_RoomView').values[4];
      }
      srv.authSignal(Solo, 3n, 1n, lastPlayed, sequence);
    }
    sawReplay ||= output.some(m => m.name === 'AP_RoomReplay');
    sawSettlement ||= view?.values[1] === 4n;
    if (view?.values[1] === 5n) final = view;
    if (srv.stageVars.get('AP_MatchPhase') === 0n) break;
  }
  assert.ok(sawReplay && sawSettlement && final);
  assert.ok(final.values[6] > 0n);
  assert.deepEqual(final.values[9].toSorted((a, b) => Number(a - b)),
    [1n, 2n, 3n, 4n, 5n, 6n, 7n, 8n]);
  assert.equal(room.stocks.size, 0);
  srv.authSignal(Solo, 1n, 0n, 0n, 3n);
  assert.deepEqual(srv.authSignal(Solo, 1n, 8n, 0n, 4n, 1n)[0].values.slice(10), [2n, 1n, 1n]);
});

test('An expired participant cannot abandon the current room on behalf of connected players', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n);
  const { tokens } = srv.issueTokens(2);
  srv.authSignal(tokens.P1, 1n, 0n, 0n, 1n);
  srv.authSignal(tokens.P1, 1n, 8n, 0n, 2n);
  for (let at = 3; at <= 10; at += 1) srv.tick(at, ['AP_RoomClock']);
  assert.equal(srv.authSignal(tokens.P1, 1n, 5n, 0n, 3n, 1n)[0].values[4], 4n);
  srv.setPresence(['P2'], 2n);
  for (let at = 11; at <= 26; at += 1) srv.tick(at, ['AP_RoomClock']);
  assert.equal(srv.stageVars.get('AP_MatchRemaining'), 1n);
  srv.setPresence(['P1', 'P2'], 2n);
  assert.equal(srv.authSignal(tokens.P1, 1n, 0n, 0n, 4n)[0].values[12], 2n);
  assert.equal(srv.authSignal(tokens.P1, 1n, 4n, 0n, 5n, 1n)[0].values[4], 9n);
  assert.deepEqual(srv.authSignal(tokens.P1, 3n, 0n, 65537n), []);
  assert.equal(srv.stageVars.get('AP_GameMode'), 8n);
  assert.equal(srv.authSignal(tokens.P2, 3n, 0n, 65537n)[0].values[3], 2n);
});

test('One player leaving an eight-seat match preserves the other player and mode lock', () => {
  const srv = createMultiGraphServer(['P1', 'P2'], 2n);
  const { tokens } = srv.issueTokens(2);
  srv.authSignal(tokens.P1, 1n, 0n, 0n, 1n);
  srv.authSignal(tokens.P1, 1n, 8n, 0n, 2n);
  for (let at = 3; at <= 10; at += 1) srv.tick(at, ['AP_RoomClock']);
  const generation = srv.stageVars.get('AP_MatchId');
  assert.equal(srv.authSignal(tokens.P1, 1n, 4n, 0n, 3n, generation)[0].values[11], 2n);
  srv.tick(11, ['AP_RoomClock']);
  const room = srv.graphs.get('_GSTS_AP_EightRoom');
  assert.equal(room.table[0], 0n);
  assert.equal(room.table[1], 5n);
  assert.equal(srv.stageVars.get('AP_GameMode'), 8n);
  assert.deepEqual(srv.authSignal(tokens.P1, 3n, 0n, 65537n), []);
  assert.equal(srv.authSignal(tokens.P2, 3n, 0n, 65537n)[0].values[3], 2n);
});

for (const lua of [lua53, lua54]) {
  test(`${lua}: real turtle_online_bridge.lua routes all 5 entry points through AP_AuthAction once AP_SessionToken arrives`, () => {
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
-- Before token arrives: direct AP_GameChooseMode fallback
assert(#sent == 1 and sent[1].name == "AP_GameChooseMode")

-- Deliver targeted AP_SessionToken -> auto-triggers authenticated lobby query via AP_AuthAction(kind=1)
handlers.AP_SessionToken("AP_SessionToken", {123456, 789012, 42})
assert(#sent == 2 and sent[2].name == "AP_AuthAction")
assert(sent[2].values[1] == 123456 and sent[2].values[2] == 789012 and sent[2].values[3] == 42 and sent[2].values[4] == 1 and sent[2].values[5] == 0)

-- Sync lobby as room starter, then send BGM (kind=4), Exit (kind=5), and Room start (kind=1)
handlers.AP_GameLobby("AP_GameLobby", {0, 2, 0, 0, 0, sent[2].values[7], 2, 0, 0, 0})
assert(b.set_bgm(false))
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 4 and sent[#sent].values[5] == 0)
assert(b.request_exit_stage())
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 5)
assert(b.request_mode("room"))
assert(sent[#sent].name == "AP_AuthAction" and sent[#sent].values[4] == 1 and sent[#sent].values[5] == 8)

-- Enter room and send shop buy -> AP_AuthAction(kind=3)
handlers.AP_GameLobby("AP_GameLobby", {8, 2, 0, 8, 0, sent[#sent].values[7], 2, 4, 4, sent[#sent].values[7]})
local raw_shop = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0}
handlers.AP_RoomView("AP_RoomView", {1, 2, 1, 1, 1, 2, 0, false, {5,5,5,5,5,5,5,5}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, raw_shop, 0, 60})
assert(b.send_shop_action("buy", {offer = 1, target = 1}))
local room_pkt = sent[#sent]
assert(room_pkt.name == "AP_AuthAction" and room_pkt.values[4] == 3 and room_pkt.values[5] == 11 and room_pkt.values[6] == 1 and room_pkt.values[7] == 1)
b.destroy()

-- Also verify Duel path (kind=2)
local b2 = bridge_mod.new({transport = transport})
assert(b2.connect())
handlers.AP_SessionToken("AP_SessionToken", {654321, 210987, 42})
handlers.AP_GameLobby("AP_GameLobby", {2, 2, 0, 0, 0, sent[#sent].values[7], 2, 4, 4, 0})
handlers.AP_DuelSnapshot("AP_DuelSnapshot", {2, 1, 1, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
handlers.AP_DuelMarket("AP_DuelMarket", {1, 1, raw_shop})
assert(b2.send_shop_action("buy", {offer = 2, target = 1}))
local duel_pkt = sent[#sent]
assert(duel_pkt.name == "AP_AuthAction" and duel_pkt.values[1] == 654321 and duel_pkt.values[4] == 2 and duel_pkt.values[5] == 11 and duel_pkt.values[9] == 2)
b2.destroy()
print("LUA_AUTH_BRIDGE_OK")
`;
    const out = execFileSync(lua, ['-E', '-e', script], { cwd: repoRoot, encoding: 'utf8', timeout: 15_000 }).trim();
    assert.ok(out.endsWith('LUA_AUTH_BRIDGE_OK'), out);
  });
}
