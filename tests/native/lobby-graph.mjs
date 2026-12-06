import assert from 'node:assert/strict';
import vm from 'node:vm';
import { assertListCapacity } from './gil-list-limits.mjs';

export const GameplayMode = { Play: 'play', RoomPlay: 'room', MatchPlay: 'match' };
const SettlementStatus = { Undefined: 'undefined', Victory: 'victory', Defeat: 'defeat' };

// Runs the registered graph callbacks. The VM supplies platform nodes and events,
// while the transpiled graph decides whom to authenticate and what to send.
export function createLobbyGraph(source, ts, id) {
  const stage = Symbol('stage');
  let field = [];
  let expected = 0n;
  let playMode = GameplayMode.Play;
  let mode = 0n;
  let now = 0n;
  let randCounter = 0n;
  const stageVariables = new Map();
  const variables = new Map();
  const playerVariables = new Map();
  const achievements = new Map();
  const guids = new Map([[stage, 1n]]);
  const events = new Map();
  const signals = new Map();
  const replies = [];
  const forwarded = [];
  const internalQueue = [];
  const logs = [];
  const effects = [];
  const timers = [];
  const graph = {
    on(name, handler) { events.set(name, handler); return graph; },
    onSignal(signal, handler) { signals.set(signal.name, handler); return graph; },
  };
  const { outputText } = ts.transpileModule(source, {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  });
  vm.runInNewContext(outputText, {
    exports: {}, String, list: (_, items) => Array.from(items),
    require: module => {
      if (module === 'genshin-ts/definitions/enum') return { GameplayMode, SettlementStatus };
      assert.equal(module, 'genshin-ts/runtime/core');
      return {
        defineSignal: (name, params) => ({ name, params }),
        g: { server: ({ id: graphId, variables: initial }) => {
          assert.equal(graphId, id);
          for (const [key, value] of Object.entries(initial)) variables.set(key, value);
          return graph;
        } },
      };
    },
  });

  function guidOf(entity) {
    if (!guids.has(entity)) guids.set(entity, BigInt(guids.size + 1));
    return guids.get(entity);
  }

  const knownPlayerVars = new Set([
    'AP_LobbyRequest', 'AP_BgmState', 'AP_TokA', 'AP_TokB', 'AP_TokExp', 'AP_AuthSlot', 'AP_MatchSeat', 'AP_LeftMatch', 'AP_RoomSeatFlag', 'AP_FriendReady',
  ]);
  const knownStageVars = new Set([
    'AP_GameMode', 'AP_AuthTicket', 'AP_SessionEpoch', 'AP_MatchId', 'AP_MatchPhase', 'AP_MatchDeadline',
    'AP_MatchResult', 'AP_MatchRemaining', 'AP_RoomDropped', 'AP_RoomTicket',
  ]);

  function playerKey(target, name) {
    assert.ok(field.includes(target), 'variable target must be an on-field player');
    assert.ok(knownPlayerVars.has(name), `unknown player variable ${name}`);
    return `${target}:${name}`;
  }

  const flow = {
    getListOfPlayerEntitiesOnTheField: () => {
      assertListCapacity(id, 'runtime field players', field.length);
      return field.slice();
    },
    equal: (a, b) => a === b,
    bitwiseAnd: (a, b) => a & b,
    bitwiseOr: (a, b) => a | b,
    enumerationsEqual: (a, b) => a === b,
    getListLength: list => BigInt(list.length),
    getCorrespondingValueFromList: (list, index) => list[Number(index)],
    queryGameModeAndPlayerNumber: () => ({ playerCount: expected, playMode }),
    queryIfEntityIsOnTheField: entity => entity === stage || field.includes(entity),
    queryGameTimeElapsed: () => now,
    getRandomInteger: (low, high) => {
      assert.ok(typeof low === 'bigint' && typeof high === 'bigint' && low <= high);
      randCounter += 1n;
      const span = high - low + 1n;
      return low + ((randCounter * 1103515245n + 12345n) % span);
    },
    emptyList: type => {
      assert.equal(type, 'entity');
      return [];
    },
    assemblyList: (items, type) => {
      assert.equal(type, 'entity');
      return Array.from(items);
    },
    get: key => variables.get(key),
    set: (key, value) => variables.set(key, value),
    getSelfEntity: () => stage,
    queryGuidByEntity: guidOf,
    getCustomVariable: (target, name) => ({ asType: type => {
      assert.equal(type, 'int');
      if (target === stage) {
        assert.ok(knownStageVars.has(name), `unknown stage variable ${name}`);
        if (name === 'AP_GameMode') return mode;
        return stageVariables.get(name) ?? 0n;
      }
      return playerVariables.get(playerKey(target, name)) ?? 0n;
    } }),
    setCustomVariable(target, name, value, sync) {
      assert.equal(sync, false);
      assert.equal(typeof value, 'bigint');
      if (target === stage) {
        assert.ok(knownStageVars.has(name), `unknown stage variable ${name}`);
        if (name === 'AP_GameMode') {
          assert.ok(mode === 0n || value === 0n, 'the lobby releases its previous authority before choosing another');
          mode = value;
        } else {
          stageVariables.set(name, value);
        }
      } else {
        playerVariables.set(playerKey(target, name), value);
      }
    },
    sendSignal(signal, ...args) {
      if (signal.name.startsWith('client:')) {
        assert.ok(signal.name === 'client:AP_GameLobby' || signal.name === 'client:AP_SessionToken',
          `unexpected client signal ${signal.name}`);
        const [target, ...values] = args;
        assert.ok(field.includes(target), 'reply must target an on-field player');
        assert.equal(values.length + 1, signal.params.length);
        assert.ok(values.every(value => typeof value === 'bigint'), 'client signal fields are integers');
        replies.push({ name: signal.name.slice('client:'.length), target, values });
      } else {
        assert.equal(args.length, signal.params.length);
        const params = Object.fromEntries(signal.params.map(([key], index) => [key, args[index]]));
        if (signals.has(signal.name)) {
          internalQueue.push({ name: signal.name, params });
        } else {
          forwarded.push({ name: signal.name, params });
        }
      }
    },
    printString: message => logs.push(message),
    dataTypeConversion: value => String(value),
    startTimer: (target, name, repeat, intervals) => timers.push({ target, name, repeat, intervals: Array.from(intervals) }),
    stopTimer: (target, name) => {
      const at = timers.findIndex(timer => timer.target === target && timer.name === name);
      if (at >= 0) timers.splice(at, 1);
    },
    modifyPlayerBackgroundMusic: (...args) => effects.push(['modifyBgm', ...args]),
    startPausePlayerBackgroundMusic: (...args) => effects.push(['toggleBgm', ...args]),
    setPlayerEscapeValidity: (...args) => effects.push(['setEscapeValidity', ...args]),
    setPlayerSettlementSuccessStatus: (...args) => effects.push(['setSettlement', ...args]),
    setPlayerSettlementScoreboardDataDisplay: (...args) => effects.push(['setScoreboard', ...args]),
    setPlayerSettlementRankingValue: (...args) => effects.push(['setRanking', ...args]),
    queryIfAchievementIsCompleted: (target, serial) => achievements.get(`${target}:${serial}`) === true,
    setAchievementProgressTally: (target, serial, tally) => {
      effects.push(['setAchievement', target, serial, tally]);
      if (tally >= 1n) achievements.set(`${target}:${serial}`, true);
    },
    settleStage: () => effects.push(['settleStage']),
  };

  function flushInternal() {
    let steps = 0;
    while (internalQueue.length > 0) {
      assert.ok(++steps <= 16, 'internal lobby signal queue looped');
      const queued = internalQueue.shift();
      const handler = signals.get(queued.name);
      handler({
        eventSourceEntity: stage, eventSourceGuid: guidOf(stage), signalSourceEntity: stage, params: queued.params,
      }, flow);
    }
  }

  function invoke(handlers, name, event) {
    const handler = handlers.get(name);
    assert.ok(handler, `graph has no handler for ${name}`);
    handler(event, flow);
    flushInternal();
    return replies.splice(0);
  }

  return {
    stage, logs, effects, timers, forwarded,
    mode: () => mode,
    stageVar: name => name === 'AP_GameMode' ? mode : (stageVariables.get(name) ?? 0n),
    playerVar: (target, name) => playerVariables.get(`${target}:${name}`) ?? 0n,
    setPlayerVar(target, name, value) { flow.setCustomVariable(target, name, value, false); },
    setStageVar(name, value) { flow.setCustomVariable(stage, name, value, false); },
    setTime(seconds) { now = BigInt(seconds); },
    presence(players, playerCount = BigInt(players.length), entry = GameplayMode.Play) {
      field = players.slice();
      expected = playerCount;
      playMode = entry;
    },
    signal(name, params, { eventSourceEntity = stage, signalSourceEntity }) {
      return invoke(signals, name, {
        eventSourceEntity, eventSourceGuid: guidOf(eventSourceEntity), signalSourceEntity, params,
      });
    },
    event(name, payload) {
      return invoke(events, name, payload);
    },
  };
}
