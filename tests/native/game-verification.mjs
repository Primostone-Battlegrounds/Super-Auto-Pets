import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { duelProbeButtons } from '../../platform/m2-duel-native.mjs';
import { duelFixture, duelReplayOracle } from './duel-verification.mjs';
import { verifyGraph as verifyDuel } from './m2-probe-graph.mjs';
import { verifyRoom } from './m3-room-graph.mjs';
import { assertListCapacity } from './gil-list-limits.mjs';

export function verifyLobby(source, ts, id, internal = true) {
  let receive;
  let mode = 0n;
  let field = ['A'];
  let expected = 1n;
  const GameplayMode = { Play: 'test/play', RoomPlay: 'room', MatchPlay: 'match' };
  let playMode = GameplayMode.Play;
  const choices = new Map();
  const variables = new Map();
  const replies = [];
  const logs = [];
  const stage = Symbol('stage');
  const graph = { onSignal(name, callback) { assert.equal(name, 'AP_GameChooseMode'); receive = callback; } };
  const compiled = ts.transpileModule(source, {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  }).outputText;
  vm.runInNewContext(compiled, {
    exports: {}, list: (_, items) => Array.from(items),
    require: module => module.endsWith('/enum') ? { GameplayMode } : {
      defineSignal: name => name,
      g: { server: ({ variables: initial }) => {
        for (const [key, value] of Object.entries(initial)) variables.set(key, value);
        return graph;
      } },
    },
  });
  const flow = {
    getListOfPlayerEntitiesOnTheField: () => {
      assertListCapacity(id, 'runtime field players', field.length);
      return field;
    },
    equal: (a, b) => a === b,
    enumerationsEqual: (a, b) => a === b,
    getListLength: list => BigInt(list.length),
    getCorrespondingValueFromList: (list, index) => list[Number(index)],
    queryGameModeAndPlayerNumber: () => ({ playerCount: expected, playMode }),
    queryIfEntityIsOnTheField: player => field.includes(player),
    assemblyList: (players, type) => {
      assert.equal(type, 'entity');
      return Array.from(players);
    },
    get: key => variables.get(key),
    set: (key, value) => variables.set(key, value),
    getSelfEntity: () => stage,
    getCustomVariable: (target, name) => ({ asType: () => {
      if (target === stage) {
        assert.equal(name, 'AP_GameMode');
        return mode;
      }
      assert.equal(name, 'AP_LobbyRequest');
      assert.ok(field.includes(target));
      return choices.get(target) ?? 0n;
    } }),
    setCustomVariable(target, name, value, sync) {
      assert.equal(sync, false);
      if (target === stage) {
        assert.equal(name, 'AP_GameMode');
        assert.equal(mode, 0n);
        mode = value;
      } else {
        assert.equal(name, 'AP_LobbyRequest');
        assert.ok(field.includes(target));
        choices.set(target, value);
      }
    },
    sendSignal(name, target, ...values) {
      assert.equal(name, 'client:AP_GameLobby');
      assert.ok(field.includes(target));
      replies.push([target, ...values]);
    },
    printString: message => logs.push(message),
  };
  function choose(actor, requested, requestId, fill = false) {
    receive({ signalSourceEntity: actor, params: { mode: requested, fill, requestId } }, flow);
    return replies.splice(0);
  }
  function reset(players, configured = BigInt(players.length), method = GameplayMode.Play) {
    mode = 0n;
    field = players;
    expected = configured;
    playMode = method;
    variables.set('starter', []);
    variables.set('logged', false);
    choices.clear();
    logs.length = 0;
  }

  assert.deepEqual(choose('intruder', 8n, 1n), []);
  assert.deepEqual(choose('A', 0n, 0n), []);
  assert.deepEqual(choose('A', 8n, 1n), [['A', 0n, 1n, 0n, 8n, 6n, 1n, 1n, 6n, 6n, 1n]]);
  assert.deepEqual(choose('A', 0n, 1n), [['A', 0n, 1n, 0n, 0n, 0n, 1n, 1n, 1n, 0n, 1n]]);
  if (internal) {
    assert.deepEqual(choose('A', 2n, 2n), [['A', 0n, 1n, 0n, 2n, 1n, 2n, 1n, 1n, 0n, 2n]]);
    expected = 2n;
    playMode = GameplayMode.RoomPlay;
    assert.deepEqual(choose('A', 8n, 3n), [['A', 0n, 1n, 1n, 8n, 3n, 3n, 2n, 1n, 3n, 3n]]);
    field.push('B');
    assert.deepEqual(choose('B', 0n, 1n), [['B', 0n, 2n, 0n, 0n, 0n, 1n, 2n, 6n, 6n, 0n]]);
    assert.deepEqual(choose('B', 2n, 2n), [['B', 0n, 2n, 0n, 2n, 6n, 2n, 2n, 6n, 6n, 2n]]);
    assert.deepEqual(choose('A', 2n, 3n), [['A', 0n, 2n, 0n, 2n, 7n, 3n, 2n, 0n, 0n, 3n]]);
    assert.deepEqual(choose('A', 2n, 4n), [
      ['A', 2n, 2n, 0n, 2n, 0n, 4n, 2n, 4n, 4n, 4n], ['B', 2n, 2n, 0n, 2n, 0n, 0n, 2n, 4n, 4n, 2n],
    ]);
    assert.deepEqual(choose('B', 8n, 3n), [['B', 2n, 2n, 0n, 8n, 4n, 3n, 2n, 4n, 4n, 3n]]);
    assert.deepEqual(choose('B', 0n, 1n), [['B', 2n, 2n, 0n, 0n, 0n, 1n, 2n, 4n, 4n, 3n]]);
    assert.equal(mode, 2n, 'returning to lobby never resets active authority');
  } else {
    assert.deepEqual(choose('A', 2n, 2n), [['A', 0n, 1n, 0n, 2n, 5n, 2n, 1n, 1n, 0n, 2n]]);
    assert.deepEqual(choose('A', 1n, 3n), [['A', 0n, 1n, 0n, 1n, 5n, 3n, 1n, 1n, 0n, 3n]]);
    assert.equal(mode, 0n, 'An unapproved mode cannot acquire authority');
    assert.deepEqual(choose('A', 8n, 4n), [['A', 8n, 1n, 0n, 8n, 0n, 4n, 1n, 4n, 4n, 4n]]);
  }
  assert.equal(logs.filter(message => message.endsWith('first_request')).length, 1);
  assert.equal(logs.filter(message => message.endsWith('start_accepted')).length, 1);

  reset(['A', 'B'], 2n, GameplayMode.RoomPlay);
  choose('A', 0n, 1n);
  field = ['B'];
  assert.deepEqual(choose('B', 0n, 1n), [['B', 0n, 1n, 1n, 0n, 0n, 1n, 2n, 1n, 3n, 0n]]);
  assert.deepEqual(choose('B', 8n, 2n, true), [['B', 8n, 1n, 1n, 8n, 0n, 2n, 2n, 4n, 4n, 2n]]);

  for (let count = 1; count <= 8; count += 1) {
    reset(Array.from({ length: count }, (_, index) => `P${index + 1}`));
    choose('P1', 0n, 1n);
    assert.deepEqual(choose('P1', 8n, 2n), field.map(player => {
      const token = player === 'P1' ? 2n : 0n;
      return [player, 8n, expected, 0n, 8n, 0n, token, 1n, 4n, 4n, token];
    }));
  }
  reset(Array.from({ length: 8 }, (_, index) => `P${index + 1}`), 8n, GameplayMode.MatchPlay);
  choose('P1', 0n, 1n);
  assert.deepEqual(choose('P1', 2n, 2n), [['P1', 0n, 8n, 0n, 2n, internal ? 2n : 5n, 2n, 3n, 2n, 0n, 2n]]);
  assert.deepEqual(choose('P1', 99n, 3n), [['P1', 0n, 8n, 0n, 99n, 5n, 3n, 3n, 2n, 0n, 3n]]);
  field.push('P9');
  assert.deepEqual(choose('P1', 8n, 4n, true), [['P1', 0n, 9n, 0n, 8n, 5n, 4n, 3n, 2n, 5n, 4n]]);
  return 'lobby authenticates its starter, separates platform entry, rejects stale requests, and locks one mode for 1–8 seats';
}

export function verifyGame(game, ids, ts, { lua53, lua54, workspace, project, extracted, bindings, internal, previewLobbyGuide }) {
  const source = key => game.graphs.find(graph => graph.graphId === ids[key]).code;
  const lobby = verifyLobby(source('lobby'), ts, ids.lobby, internal);
  const { GOLD, PET_COST, SELL_GOLD, TEAM_SIZE, MAX_LEVEL } = game.shopRules;
  const thresholds = game.shopLevelThresholds.slice(1, MAX_LEVEL + 1);
  assert.equal(thresholds.length, MAX_LEVEL);
  assert.ok(thresholds.every((xp, index) => xp >= index));
  // The starting formation embodies at most TEAM_SIZE * (max XP + 1)
  // purchased copies. Each paid acquisition adds at most one copy, merging
  // conserves or discards copies, and selling pays at most SELL_GOLD per copy.
  const initialCopies = TEAM_SIZE * (thresholds.at(-1) + 1);
  const acquisitions = PET_COST > SELL_GOLD
    ? Math.floor((GOLD + initialCopies * SELL_GOLD) / (PET_COST - SELL_GOLD)) : Infinity;
  // Every distinct unit can produce at most MAX_LEVEL - 1 rewards this round.
  // Insertion into the formation briefly adds one slot before removing padding.
  const stockCapacityBound = game.stockBaseLength + (TEAM_SIZE + acquisitions) * (MAX_LEVEL - 1) + 1;
  if (internal) assertListCapacity(ids.duel, 'runtime variables shopOne/shopTwo', stockCapacityBound);
  assertListCapacity(ids.room, 'runtime variable stocks (per seat)', stockCapacityBound);
  const receipts = [];
  const positions = [];
  const room = verifyRoom([source('room'), source('roomFight')], ts, { ...game.roomSettings, gated: true }, receipts, positions);
  const tsv = (name, rows) => {
    const file = path.join(workspace, name);
    fs.writeFileSync(file, rows.map(row => row.join('\t')).join('\n') + '\n');
    return file;
  };
  const receiptsPath = tsv('room-receipts.tsv', receipts);
  const positionsPath = tsv('room-positions.tsv', positions);
  const run = (lua, args) => execFileSync(lua, ['-E', ...args], { cwd: project, encoding: 'utf8', timeout: 30_000,
    maxBuffer: 16 * 1024 * 1024 });
  const replayCheck = lua => run(lua, ['tests/native/m3-room-replay.lua', receiptsPath, 'release', positionsPath]);
  const roomReplay = replayCheck(lua53);
  assert.equal(roomReplay, replayCheck(lua54));
  let duel;
  if (internal) {
    const { shopFixture, startingLives } = duelFixture(lua53, lua54, project, 'release');
    const buttons = duelProbeButtons.map(button => ({ ...button, id: Number(button.placeholder) }));
    const fixtureButtons = fs.readFileSync(path.join(project, 'platform/m2_probe_buttons.ts'), 'utf8');
    duel = verifyDuel(source('duel'), fixtureButtons, source('duelFight'), buttons, ts,
      { ...shopFixture, startingLives, foodSlots: 2, release: true, gated: true },
      duelReplayOracle(lua53, lua54, project, 'release'));
    const practice53 = run(lua53, ['tests/native/m1-replay.lua', 'source', 'release']);
    assert.equal(practice53, run(lua54, ['tests/native/m1-replay.lua', 'source', 'release']));
  }
  const client = (lua, suffix) => {
    const captures = path.join(workspace, `captures-${suffix}.tsv`);
    const args = ['tests/native/game-input.lua', extracted, bindings, captures, internal ? 'internal' : 'formal'];
    if (previewLobbyGuide) args.push('preview-lobby-guide');
    const trace = run(lua, args);
    return { trace, frames: fs.readFileSync(captures, 'utf8') };
  };
  const gameClient = client(lua53, '53');
  assert.deepEqual(gameClient, client(lua54, '54'));
  return { frames: gameClient.frames, evidence: { stockCapacityBound, lobby, room,
    roomReplay: roomReplay.trim(), duel, client: gameClient.trace.trim() } };
}

export function readGameFrames(input, controls) {
  const frames = new Map();
  for (const line of input.trimEnd().split('\n')) {
    const [name, key, active, visible, x, y, width, height, image, colour, textColour, text] = line.split('\t');
    if (!frames.has(name)) frames.set(name, new Map());
    frames.get(name).set(key, { active: active === '1', visible: visible === '1', position: [Number(x), Number(y)],
      size: [Number(width), Number(height)], image: image ? Number(image) : undefined, colour, textColour, text });
  }
  const canvases = { mobile: { width: 1280, height: 720 }, pc: { width: 1600, height: 900 } };
  return {
    canvas: canvases.mobile, canvases,
    frames: Object.fromEntries(Array.from(frames, ([name, patches]) => {
      assert.equal(patches.size, controls.length);
      return [name, controls.map(base => {
        const { textColour, text, colour, image, ...patch } = patches.get(base.path);
        return { ...base, ...patch, image: image ?? base.image, colour: colour || base.colour, text: base.text && {
          ...base.text, content: text === '~' ? base.text.content : decodeURIComponent(text), colour: textColour || base.text.colour,
        } };
      })];
    })),
  };
}
