import assert from 'node:assert/strict';
import vm from 'node:vm';
import { assertListCapacity } from './gil-list-limits.mjs';

export const GameplayMode = { Play: 'play', RoomPlay: 'room', MatchPlay: 'match' };
const SettlementStatus = { Undefined: 'undefined' };

// Runs the registered graph callbacks. The VM supplies platform nodes and events,
// while the transpiled graph decides whom to authenticate and what to send.
export function createLobbyGraph(source, ts, id) {
  const stage = Symbol('stage');
  let field = [];
  let expected = 0n;
  let playMode = GameplayMode.Play;
  let mode = 0n;
  const variables = new Map();
  const playerVariables = new Map();
  const guids = new Map([[stage, 1n]]);
  const events = new Map();
  const signals = new Map();
  const replies = [];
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

  function playerKey(target, name) {
    assert.ok(field.includes(target), 'variable target must be an on-field player');
    assert.ok(name === 'AP_LobbyRequest' || name === 'AP_BgmState', `unknown player variable ${name}`);
    return `${target}:${name}`;
  }

  const flow = {
    getListOfPlayerEntitiesOnTheField: () => {
      assertListCapacity(id, 'runtime field players', field.length);
      return field.slice();
    },
    equal: (a, b) => a === b,
    enumerationsEqual: (a, b) => a === b,
    getListLength: list => BigInt(list.length),
    getCorrespondingValueFromList: (list, index) => list[Number(index)],
    queryGameModeAndPlayerNumber: () => ({ playerCount: expected, playMode }),
    queryIfEntityIsOnTheField: entity => entity === stage || field.includes(entity),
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
        assert.equal(name, 'AP_GameMode');
        return mode;
      }
      return playerVariables.get(playerKey(target, name)) ?? 0n;
    } }),
    setCustomVariable(target, name, value, sync) {
      assert.equal(sync, false);
      assert.equal(typeof value, 'bigint');
      if (target === stage) {
        assert.equal(name, 'AP_GameMode');
        assert.equal(mode, 0n, 'the authority can only be chosen once');
        mode = value;
      } else {
        playerVariables.set(playerKey(target, name), value);
      }
    },
    sendSignal(signal, target, ...values) {
      assert.equal(signal.name, 'client:AP_GameLobby');
      assert.ok(field.includes(target), 'reply must target an on-field player');
      assert.equal(values.length + 1, signal.params.length);
      assert.ok(values.every(value => typeof value === 'bigint'), 'graph lobby reply fields are integers');
      replies.push({ name: signal.name.slice('client:'.length), target, values });
    },
    printString: message => logs.push(message),
    dataTypeConversion: value => String(value),
    startTimer: (target, name, repeat, intervals) => timers.push({ target, name, repeat, intervals: Array.from(intervals) }),
    modifyPlayerBackgroundMusic: (...args) => effects.push(['modifyBgm', ...args]),
    startPausePlayerBackgroundMusic: (...args) => effects.push(['toggleBgm', ...args]),
    setPlayerSettlementSuccessStatus: (...args) => effects.push(['setSettlement', ...args]),
    settleStage: () => effects.push(['settleStage']),
  };

  function invoke(handlers, name, event) {
    const handler = handlers.get(name);
    assert.ok(handler, `graph has no handler for ${name}`);
    handler(event, flow);
    return replies.splice(0);
  }

  return {
    stage, logs, effects, timers,
    mode: () => mode,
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
