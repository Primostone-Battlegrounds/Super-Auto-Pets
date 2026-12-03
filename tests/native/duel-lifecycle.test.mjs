import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import path from 'node:path';
import { test } from 'node:test';
import vm from 'node:vm';
import { duelGraphs } from '../../platform/m2-duel-native.mjs';
import { nativeBattle } from '../../platform/m3-battle-opening.mjs';
import { nativeShop } from '../../platform/versus-shop.mjs';
import { shopFlow } from './versus-shop-parity.mjs';

const checkout = process.env.MILIASTRA_MCP_CHECKOUT;
assert.ok(checkout, 'Set MILIASTRA_MCP_CHECKOUT to the pinned MCP checkout');
const requireTool = createRequire(path.join(path.resolve(checkout), 'package.json'));
const ts = requireTool('typescript');
const lua53 = process.env.LUA53 || 'lua5.3';
const lua54 = process.env.LUA || 'lua5.4';
const profile = 'release';
const source = duelGraphs(nativeShop(lua53, lua54, profile),
  nativeBattle(lua53, lua54, requireTool('luaparse').parse, profile), 1073741825, 1073741827, 5, true, true);

const stage = 'stage';
const a = 'A';
const b = 'B';
const ticket = 56324n;
const generation = 65536n;

function runtime() {
  const values = new Map([[stage, { AP_GameMode: 2n, AP_AuthTicket: ticket }],
    ...[a, b, 'C'].map(player => [player, {}])]);
  const outgoing = [];
  const queue = [];
  const timers = new Set();
  let players = [a, b];
  let now = 0n;
  const callbacks = new Map();
  const observers = new Map();

  function invoke(signal, params, actor = stage) {
    for (const callback of observers.get(signal) || []) callback({
      eventSourceEntity: stage, signalSourceEntity: actor, params,
    });
  }
  function send(signal, ...payload) {
    if (signal.name.startsWith('client:') || signal.name === 'AP_MatchUpdate') {
      outgoing.push([signal.name, ...payload]);
      if (signal.name === 'AP_MatchUpdate') values.get(stage).AP_MatchPhase = payload[1];
      return;
    }
    queue.push(() => invoke(signal.name,
      Object.fromEntries(signal.fields.map(([name], index) => [name, payload[index]]))));
  }
  const graphs = source.map(graph => {
    let variables;
    const api = {
      ...shopFlow,
      getSelfEntity: () => stage,
      getListOfPlayerEntitiesOnTheField: () => players.slice(),
      equal: (left, right) => left === right,
      getListLength: list => BigInt(list.length),
      emptyList: () => [],
      takeSmallerValue: (left, right) => left < right ? left : right,
      takeLargerValue: (left, right) => left > right ? left : right,
      queryGameTimeElapsed: () => now,
      getRandomInteger: low => low + 456n,
      getCustomVariable: (target, name) => ({ asType: () => values.get(target)[name] ?? 0n }),
      setCustomVariable: (target, name, value) => { values.get(target)[name] = value; },
      startTimer: (_, name) => timers.add(name),
      stopTimer: (_, name) => timers.delete(name),
      printString() {},
      dataTypeConversion: String,
      get: name => variables[name],
      set: (name, value) => { variables[name] = value; },
      sendSignal: send,
    };
    const transpiled = ts.transpileModule(graph, {
      compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
    }).outputText;
    vm.runInNewContext(transpiled, { exports: {}, require: () => ({
      defineSignal: (name, fields) => ({ name, fields }),
      g: { server(options) {
        variables = { ...options.variables };
        return {
          on(name, callback) {
            const handlers = callbacks.get(name) || [];
            handlers.push(event => callback(event, api));
            callbacks.set(name, handlers);
            return this;
          },
          onSignal({ name }, callback) {
            const handlers = observers.get(name) || [];
            handlers.push(event => callback(event, api));
            observers.set(name, handlers);
            return this;
          },
        };
      } },
    }) });
    return variables;
  });

  function drain() {
    while (queue.length) queue.shift()();
    return outgoing.splice(0);
  }
  for (const callback of callbacks.get('whenEntityIsCreated') || []) {
    callback({ eventSourceEntity: stage });
  }
  return {
    values, graphs, timers, invoke, drain,
    setPlayers(next) { players = next; },
    start(matchId) { Object.assign(values.get(stage), { AP_MatchPhase: 1n, AP_MatchId: matchId }); },
    tick(seconds = 1n) {
      now += seconds;
      for (const timerName of Array.from(timers)) {
        for (const callback of callbacks.get('whenTimerIsTriggered') || []) callback({ timerName, eventSourceEntity: stage });
      }
      return drain();
    },
    request(actor, matchId, action, overrides = {}) {
      invoke('AP_DuelRequest', {
        action, round: matchId * generation + 1n, sequence: 1n, token: 100n, from: 0n,
        to: 0n, flag: 0n, ...overrides,
      }, actor);
      return drain();
    },
  };
}

const updates = frames => frames.filter(([name]) => name === 'AP_MatchUpdate');
const snapshots = frames => frames.filter(([name]) => name === 'client:AP_DuelSnapshot');
const markets = frames => frames.filter(([name]) => name === 'client:AP_DuelMarket');

test('duel enrolls both authenticated seats, clears each generation and rejects late wire actions', () => {
  const game = runtime();
  for (let matchId = 1n; matchId <= 10n; matchId++) {
    game.start(matchId);
    const started = game.tick();
    assert.deepEqual(updates(started), [['AP_MatchUpdate', matchId, 2n, ticket]]);
    assert.equal(game.values.get(a).AP_MatchSeat, matchId);
    assert.equal(game.values.get(b).AP_MatchSeat, matchId);
    assert.ok(snapshots(started).every(snapshot => snapshot[4] === matchId * generation + 1n));
    assert.equal(markets(started).length, 2);
    assert.ok(markets(started).every(market => market[4].length > 10));
    assert.deepEqual(game.request(a, matchId - 1n, 10n, { from: 1n, to: 1n }), []);
    game.setPlayers([a, b, 'C']);
    assert.deepEqual(game.request('C', matchId, 0n), []);
    game.values.get(a).AP_LeftMatch = matchId;
    const ending = game.tick();
    assert.equal(snapshots(ending).length, 1);
    assert.equal(snapshots(ending)[0][1], b);
    assert.equal(snapshots(ending)[0][5], 2n);
    assert.equal(snapshots(ending)[0][11], 2n);
    assert.deepEqual(updates(game.tick()), [['AP_MatchUpdate', matchId, 0n, ticket]]);
    assert.equal(game.graphs[0].enrolled, false);
    assert.equal(game.graphs[0].version, 0n);
    assert.equal(game.graphs[1].active, false);
    assert.deepEqual(Array.from(game.graphs[1].board), [0n]);
    assert.equal(game.values.get(b).AP_shopSeat, 0n);
    assert.equal(game.values.get(stage).AP_AuthTicket, ticket);
    assert.equal(game.timers.has('AP_DuelFightClock'), false);
    game.setPlayers([a, b]);
  }
});

test('cancelled start and expired disconnect release the duel only after cleanup', () => {
  const game = runtime();
  game.setPlayers([a]);
  game.start(1n);
  assert.deepEqual(updates(game.tick()), []);
  game.values.get(stage).AP_MatchPhase = 3n;
  assert.deepEqual(updates(game.tick()), [['AP_MatchUpdate', 1n, 0n, ticket]]);
  game.setPlayers([a, b]);
  game.start(2n);
  assert.deepEqual(updates(game.tick()), [['AP_MatchUpdate', 2n, 2n, ticket]]);
  game.setPlayers([]);
  assert.deepEqual(updates(game.tick()), []);
  assert.deepEqual(updates(game.tick(14n)), []);
  assert.deepEqual(updates(game.tick()), []);
  assert.deepEqual(updates(game.tick()), [['AP_MatchUpdate', 2n, 0n, ticket]]);
  assert.equal(game.graphs[0].enrolled, false);
});

test('reconnect preserves the duel and fight cleanup rejects work from the preceding generation', () => {
  const game = runtime();
  const [duel, battle] = game.graphs;
  function enterFight(matchId) {
    game.start(matchId);
    game.tick();
    for (const player of [a, b]) {
      game.request(player, matchId, 11n, { from: 1n, to: 1n });
      game.request(player, matchId, 1n, { sequence: 2n });
    }
    assert.equal(battle.active, true);
    assert.equal(battle.round, matchId * generation + 1n);
  }
  enterFight(1n);
  const board = Array.from(battle.board);
  const opening = Array.from(battle.openingState);
  game.setPlayers([]);
  game.tick();
  game.tick(5n);
  assert.deepEqual(Array.from(battle.board), board);
  assert.deepEqual(Array.from(battle.openingState), opening);
  game.setPlayers([a, b]);
  const reconnected = game.request(b, 1n, 0n, { sequence: 0n });
  assert.equal(snapshots(reconnected).find(snapshot => snapshot[1] === b)[4], generation + 1n);
  assert.equal(duel.absentDue, 0n);

  game.values.get(a).AP_LeftMatch = 1n;
  game.tick();
  assert.deepEqual(updates(game.tick()), [['AP_MatchUpdate', 1n, 0n, ticket]]);
  assert.equal(game.timers.has('AP_DuelFightClock'), false);
  const clearedBoard = Array.from(battle.board);
  enterFight(2n);
  game.invoke('AP_DuelFightReset', { matchId: 1n, ticket });
  game.invoke('AP_DuelFightStart', {
    round: generation + 1n, attempt: generation + 1n, seed: 34n, first: [0n], second: [0n], ticket,
  });
  game.invoke('AP_DuelFightCancel', { attempt: 3n * generation + 1n, ticket });
  game.invoke('AP_DuelRequest', {
    action: -2n, round: generation + 1n, sequence: generation + 1n, from: 1n, flag: -ticket,
  });
  assert.deepEqual(game.drain(), []);
  assert.equal(battle.active, true);
  assert.equal(duel.phase, 3n);
  assert.deepEqual(clearedBoard, [0n]);

  duel.livesTwo = 1n;
  game.invoke('AP_DuelRequest', {
    action: -2n, round: 2n * generation + 1n, sequence: 2n * generation + 1n, from: 1n, flag: -ticket,
  });
  const final = game.drain();
  assert.equal(snapshots(final).length, 2);
  assert.ok(snapshots(final).every(snapshot => snapshot[5] === 2n && snapshot[11] === 1n));
  assert.equal(final.filter(([name]) => name === 'client:AP_DuelReplay').length, 2);
  assert.deepEqual(updates(final), []);
  assert.deepEqual(updates(game.tick()), [['AP_MatchUpdate', 2n, 0n, ticket]]);
});

test('AP_MatchUpdate(2n) is emitted before initial duel snapshots/markets and AP_MatchDeadline blocks expired starts', () => {
  const game = runtime();
  // Expired AP_MatchDeadline in STARTING must block enrollment, AP_MatchUpdate(2n), and snapshots.
  game.values.get(stage).AP_MatchDeadline = 5n;
  game.start(1n);
  const expired = game.tick(5n);
  assert.deepEqual(expired, [], 'expired AP_MatchDeadline must not emit AP_MatchUpdate or snapshots');
  assert.equal(game.graphs[0].enrolled, false);
  assert.equal(game.values.get(a).AP_MatchSeat ?? 0n, 0n);

  // Duplicate entity list cannot enroll a 2-player duel.
  game.values.get(stage).AP_MatchDeadline = 30n;
  game.setPlayers([a, a]);
  assert.deepEqual(game.tick(1n), []);
  assert.equal(game.graphs[0].enrolled, false);

  // Valid 2 distinct players before deadline emit AP_MatchUpdate(2n) BEFORE any snapshot/market.
  game.setPlayers([a, b]);
  const started = game.tick(1n);
  const updateIdx = started.findIndex(([name]) => name === 'AP_MatchUpdate');
  const firstSnapIdx = started.findIndex(([name]) => name === 'client:AP_DuelSnapshot');
  const firstMktIdx = started.findIndex(([name]) => name === 'client:AP_DuelMarket');
  assert.equal(updateIdx, 0, 'AP_MatchUpdate(2n) must be emitted before client snapshots/markets');
  assert.ok(firstSnapIdx > updateIdx && firstMktIdx > updateIdx);
  assert.equal(game.values.get(stage).AP_MatchPhase, 2n);
});

test('duel rejects spoofed authSlot/ticket flags, wrong eventSourceEntity, and unenrolled seat requests', () => {
  const game = runtime();
  game.values.get(a).AP_AuthSlot = 1n;
  game.values.get(b).AP_AuthSlot = 2n;
  game.values.get('C').AP_AuthSlot = 3n;
  game.values.get(stage).AP_MatchDeadline = 50n;
  game.start(1n);
  game.tick();

  // Spoofed ticket in rawFlag must be rejected
  assert.deepEqual(game.request(stage, 1n, 11n, { from: 1n, flag: (ticket + 1n) * 64n + 4n }), []);
  // authSlot == 0 in packed rawFlag must be rejected
  assert.deepEqual(game.request(stage, 1n, 11n, { from: 1n, flag: ticket * 64n }), []);
  // Unenrolled player C with valid AP_AuthSlot == 3 must be rejected even with valid stage ticket
  game.setPlayers([a, b, 'C']);
  assert.deepEqual(game.request(stage, 1n, 11n, { from: 1n, flag: ticket * 64n + 3n * 4n }), []);
  // Player with AP_MatchSeat == 1 but AP_shopSeat == 0 must be rejected
  game.values.get('C').AP_MatchSeat = 1n;
  assert.deepEqual(game.request(stage, 1n, 0n, { sequence: 0n, flag: ticket * 64n + 3n * 4n }), []);
  // Valid authenticated ticket+slot handoff for P1 (authSlot=1) succeeds
  const valid = game.request(stage, 1n, 11n, { from: 1n, to: 1n, flag: ticket * 64n + 1n * 4n });
  assert.equal(snapshots(valid).find(s => s[1] === a)[9], 2n);
});
