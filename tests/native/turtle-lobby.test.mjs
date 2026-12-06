import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { once } from 'node:events';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { test } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {
  nativeTurtle, turtleFriendGraphNames, turtleOnlineGraphs, turtleSoloGraphNames,
} from '../../platform/turtle-native.mjs';
import { createLobbyGraph, GameplayMode } from './lobby-graph.mjs';
import { turtleBuildStartupLog } from '../../scripts/product-release.mjs';

assert.equal(process.env.MILIASTRA_ALLOW_LIVE_WRITE, '0', 'Set MILIASTRA_ALLOW_LIVE_WRITE=0');
const checkout = fs.realpathSync(process.env.MILIASTRA_MCP_CHECKOUT);
const requireTool = createRequire(path.join(checkout, 'package.json'));
const ts = requireTool('typescript');
const parse = requireTool('luaparse').parse;
const luaBins = [process.env.LUA53 || 'lua5.3', process.env.LUA54 || 'lua5.4'];
const root = fileURLToPath(new URL('../..', import.meta.url));
const candidate = process.env.TURTLE_CANDIDATE_DIR;

let readback;
const build = candidate && JSON.parse(fs.readFileSync(path.join(candidate, 'BUILD.json')));
if (build && build.friendDuel === true) {
  assert.match(build.sourceRevision, /^[a-f0-9]{40}$/);
  const revision = execFileSync('git', ['rev-parse', 'HEAD'], { cwd: root, encoding: 'utf8' }).trim();
  assert.equal(build.sourceRevision, revision, 'candidate must be built at the tested checkout SHA');
  const { listClientScripts } = await import(pathToFileURL(path.join(checkout, 'src/scene-save.mjs')).href);
  const files = fs.readdirSync(candidate).filter(name => name.endsWith('.gil'));
  assert.equal(files.length, 1, 'candidate must contain exactly one GIL');
  const mapPath = path.resolve(candidate, files[0]);
  assert.equal(createHash('sha256').update(fs.readFileSync(mapPath)).digest('hex'), build.sha256);
  const scripts = listClientScripts({ mapPath, includeSource: true }).scripts;
  readback = fs.mkdtempSync(path.join(os.tmpdir(), 'turtle-lobby-readback-'));
  process.once('exit', () => fs.rmSync(readback, { recursive: true, force: true }));
  for (const { name, source } of scripts) fs.writeFileSync(path.join(readback, `${name}.lua`), source);
}

const friendIds = Object.fromEntries(Object.entries(turtleFriendGraphNames).map(([key, name], index) => {
  if (!build || build.friendDuel !== true) return [key, 1073741825 + index];
  const graphNames = key === 'duel' ? [name, 'AP_DuelProbe'] : [name];
  const graph = build.graphs.find(g => graphNames.includes(g.name.replace(/^_GSTS_/, '')));
  assert.ok(graph, `candidate is missing the ${name} graph`);
  return [key, graph.id];
}));
const soloIds = Object.fromEntries(Object.keys(turtleSoloGraphNames).map((key, index) => [key, 1073741825 + index]));

const generatedFriend = turtleOnlineGraphs(...luaBins, parse, friendIds, { friendDuel: true, catalogProfile: 'release' });
const lobbySource = generatedFriend.graphs.find(graph => graph.graphId === friendIds.lobby).code;
const generatedSolo = turtleOnlineGraphs(...luaBins, parse, soloIds, { friendDuel: false, catalogProfile: 'release' });
const soloLobbySource = generatedSolo.graphs.find(graph => graph.graphId === soloIds.lobby).code;

function makeLobby(players, expected, entry = GameplayMode.RoomPlay, source = lobbySource) {
  const lobby = createLobbyGraph(source, ts, friendIds.lobby);
  lobby.presence(players, expected, entry);
  return lobby;
}

function startClient(t, lua) {
  const fixture = fileURLToPath(new URL('./turtle-lobby-client.lua', import.meta.url));
  const client = spawn(lua, ['-E', fixture, ...(readback ? [readback] : [])],
    { cwd: root, stdio: ['pipe', 'pipe', 'inherit'], timeout: 30_000 });
  const closed = once(client, 'close');
  t.after(async () => {
    client.stdin.end();
    const [code] = await closed;
    assert.equal(code, 0, 'Lua client fixture exited unsuccessfully');
  });
  const lines = createInterface({ input: client.stdout })[Symbol.asyncIterator]();
  return async (...command) => {
    client.stdin.write(command.join('\t') + '\n');
    const output = [];
    for (;;) {
      const { value, done } = await lines.next();
      assert.ok(!done, `Lua client exited during ${command.join(' ')}`);
      if (value === 'FIXTURE\tdone') return output;
      if (value.startsWith('FIXTURE\t')) output.push(value.split('\t').slice(1));
    }
  };
}

function choose(lobby, actor, mode, requestId, fill = false, entities = {}, matchId = lobby.stageVar('AP_MatchId')) {
  return lobby.signal('AP_GameChooseMode', { mode, fill, requestId, matchId }, { signalSourceEntity: actor, ...entities });
}

function runDuel(lobby) {
  lobby.event('whenEntityIsCreated', { eventSourceEntity: lobby.stage });
  const matchId = lobby.stageVar('AP_MatchId');
  for (const player of ['A', 'B']) lobby.setPlayerVar(player, 'AP_MatchSeat', matchId);
  lobby.signal('AP_MatchUpdate', { matchId, phase: 2n, ticket: lobby.stageVar('AP_AuthTicket') }, { signalSourceEntity: lobby.stage });
}

function roundTrip(lobby, packet) {
  const [type, actor, name, mode, fill, requestId, matchId] = packet;
  assert.equal(type, 'signal');
  assert.equal(name, 'AP_GameChooseMode');
  assert.match(fill, /^(true|false)$/, 'fill is encoded as a boolean');
  return choose(lobby, actor, BigInt(mode), BigInt(requestId), fill === 'true', {}, BigInt(matchId));
}

function receive(client, { name, target, values }) {
  return client('receive', target, name, ...values);
}

function request(actor, mode, fill, token) {
  return ['signal', actor, 'AP_GameChooseMode', String(mode), String(fill), String(token), '0'];
}

async function expectLobby(client, actor, expected = {}, message = `lobby state for ${actor}`) {
  const [[type, synced, mode, pending, canStartDuel, canStartRoom, friendReady]] = await client('state', actor);
  assert.equal(type, 'state');
  assert.deepEqual({
    synced: synced === 'true',
    mode: mode === '-' ? null : mode,
    pending: pending === 'true',
    canStartDuel: canStartDuel === 'true',
    canStartRoom: canStartRoom === 'true',
    friendReady: friendReady === 'true',
  }, {
    synced: false, mode: null, pending: false, canStartDuel: false, canStartRoom: false, friendReady: false,
    ...expected,
  }, message);
}

test('Solo compile-time graph (friendDuel=false) emits 1 lifecycle graph and 3 signals (BGM, StageExit, AchievementUnlock)', () => {
  assert.deepEqual(generatedSolo.graphs.map(g => g.key), ['lobby']);
  assert.deepEqual(Object.keys(generatedSolo.signals).sort(), ['AP_AchievementUnlock', 'AP_AudioBgm', 'AP_StageExit']);
  assert.deepEqual(generatedSolo.stageVariables, []);
  assert.deepEqual(generatedSolo.playerVariables, ['AP_BgmState']);
  assert.deepEqual(Object.keys(generatedSolo.capabilities.modes).sort(), ['arena', 'solo_room']);
  assert.deepEqual(generatedSolo.players, { min: 1, max: 1 });

  const soloLobby = makeLobby(['Solo'], 1n, GameplayMode.Play, soloLobbySource);
  assert.deepEqual(soloLobby.event('whenEntityIsCreated', { eventSourceEntity: soloLobby.stage }), []);
  const [timer] = soloLobby.timers;
  assert.deepEqual(timer, { target: soloLobby.stage, name: 'AP_BGM_BOOT', repeat: false, intervals: [2, 5, 10] });
  soloLobby.event('whenTimerIsTriggered', { eventSourceEntity: soloLobby.stage, timerName: 'AP_BGM_BOOT' });
  assert.deepEqual(soloLobby.effects.filter(([eff]) => eff === 'toggleBgm'), [['toggleBgm', 'Solo', true]]);

  const afterBoot = soloLobby.effects.length;
  soloLobby.signal('AP_AudioBgm', { enabled: false, trackId: 0n }, { eventSourceEntity: soloLobby.stage, signalSourceEntity: soloLobby.stage });
  soloLobby.signal('AP_AudioBgm', { enabled: true, trackId: 0n }, { eventSourceEntity: soloLobby.stage, signalSourceEntity: soloLobby.stage });
  assert.deepEqual(soloLobby.effects.slice(afterBoot), [
    ['toggleBgm', 'Solo', false],
    ['modifyBgm', 'Solo', 10006n, 0, 86, 45n, true, 0, 1, true],
    ['toggleBgm', 'Solo', true],
  ]);

  const beforeExit = soloLobby.effects.length;
  soloLobby.signal('AP_StageExit', { outcomeCode: 0n, qualified: true, wins: 3n, rounds: 4n, placement: 0n },
    { eventSourceEntity: soloLobby.stage, signalSourceEntity: soloLobby.stage });
  assert.deepEqual(soloLobby.effects.slice(beforeExit), [
    ['toggleBgm', 'Solo', false],
    ['setEscapeValidity', 'Solo', true],
    ['setSettlement', 'Solo', 'undefined'],
    ['setScoreboard', 'Solo', 1n, '胜场', 3n],
    ['setScoreboard', 'Solo', 2n, '回合', 4n],
    ['setRanking', 'Solo', 3n],
    ['settleStage'],
  ]);
});

test('Friend 1v1 lobby graph authenticates players, rejects mode 8, and enforces symmetric both-ready handshake (reason=10)', () => {
  assert.deepEqual(generatedFriend.graphs.map(g => g.key), ['lobby', 'duel', 'duelFight']);
  assert.deepEqual(Object.keys(generatedFriend.capabilities.modes).sort(), ['arena', 'friend_duel', 'solo_room']);
  assert.deepEqual(generatedFriend.players, { min: 1, max: 2 });
  assert.ok(Object.keys(generatedFriend.signals).every(name => !/^AP_(?:Room|Eight)/.test(name)));

  const lobby = makeLobby(['A', 'B'], 2n);
  assert.deepEqual(choose(lobby, 'absent', 2n, 1n, false, { eventSourceEntity: 'A' }), []);
  assert.deepEqual(choose(lobby, lobby.stage, 2n, 1n, false, { eventSourceEntity: 'unrelated' }), []);
  assert.deepEqual(choose(lobby, 'A', 0n, 0n), []);
  assert.deepEqual(choose(lobby, 'A', 0n, -1n), []);
  assert.equal(lobby.mode(), 0n);
  assert.deepEqual(lobby.effects, [], 'untrusted or invalid events must cause no BGM action');

  // Query reports roomReason=4 (disabled) and duelReason=0 (available to both A and B)
  assert.deepEqual(choose(lobby, 'A', 0n, 2n).map(row => [row.target, ...row.values]),
    [['A', 0n, 2n, 0n, 0n, 0n, 2n, 2n, 0n, 4n, 0n, 0n, 0n, 0n]]);
  assert.deepEqual(choose(lobby, 'B', 0n, 1n).map(row => [row.target, ...row.values]),
    [['B', 0n, 2n, 0n, 0n, 0n, 1n, 2n, 0n, 4n, 0n, 0n, 0n, 0n]]);
  assert.deepEqual(choose(lobby, 'A', 2n, 2147483648n), [], 'oversized request cannot set mode');
  assert.equal(lobby.mode(), 0n);

  // Public 8-player online mode (8) and unsupported mode (99) are permanently rejected (reason=5)
  assert.deepEqual(choose(lobby, 'A', 8n, 3n, true).map(row => [row.target, row.values[3], row.values[4]]), [['A', 8n, 5n]]);
  assert.deepEqual(choose(lobby, 'A', 99n, 4n, true).map(row => [row.target, row.values[3], row.values[4]]), [['A', 99n, 5n]]);
  assert.deepEqual(choose(lobby, 'A', 2n, 4n).map(row => [row.target, row.values[4], row.values[9]]), [['A', 7n, 4n]], 'replayed requestId rejected');
  assert.equal(lobby.mode(), 0n);

  // Symmetric both-ready handshake: B readies first -> reason=10 (still IDLE!); B cancels -> reason=0 (IDLE)
  const bReady1 = choose(lobby, 'B', 2n, 2n);
  assert.deepEqual(bReady1.map(row => [row.target, row.values[0], row.values[4]]), [['B', 0n, 10n]]);
  assert.equal(lobby.mode(), 0n, 'single player ready must NOT start friend_duel');
  assert.equal(lobby.playerVar('B', 'AP_FriendReady'), 1n);
  const bCancel = choose(lobby, 'B', 3n, 3n);
  assert.deepEqual(bCancel.map(row => [row.target, row.values[3], row.values[4]]), [['B', 3n, 0n]]);
  assert.equal(lobby.playerVar('B', 'AP_FriendReady'), 0n);

  // A readies -> reason=10; B readies -> BOTH transition to mode=2, phase=1 (STARTING)!
  const aReady = choose(lobby, 'A', 2n, 5n);
  assert.deepEqual(aReady.map(row => [row.target, row.values[0], row.values[4]]), [['A', 0n, 10n]]);
  assert.equal(lobby.mode(), 0n);
  const bStarts = choose(lobby, 'B', 2n, 4n);
  assert.deepEqual(bStarts.map(row => [row.target, row.values[0], row.values[4], row.values[11]]), [
    ['A', 2n, 0n, 1n], ['B', 2n, 0n, 1n],
  ]);
  assert.equal(lobby.mode(), 2n);
  assert.equal(lobby.playerVar('A', 'AP_FriendReady'), 0n, 'ready flag resets once match starts');
  assert.equal(lobby.playerVar('B', 'AP_FriendReady'), 0n);

  // 3 players present -> friend_duel refused with reason=2 (too many)
  const tooMany = makeLobby(['A', 'B', 'C'], 3n, GameplayMode.RoomPlay);
  choose(tooMany, 'A', 0n, 1n);
  assert.equal(choose(tooMany, 'A', 2n, 2n)[0].values[4], 2n);
  assert.equal(tooMany.mode(), 0n);
});

test('Turtle stage events and signals keep BGM and exit effects scoped to the right players', () => {
  const lobby = makeLobby(['A', 'B'], 2n);
  assert.deepEqual(lobby.event('whenEntityIsCreated', { eventSourceEntity: lobby.stage }), []);
  const [timer] = lobby.timers;
  assert.deepEqual(timer, { target: lobby.stage, name: 'AP_BGM_BOOT', repeat: false, intervals: [2, 5, 10] });
  lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: 'unrelated' });
  assert.deepEqual(lobby.effects, []);
  lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: timer.name });
  assert.deepEqual(lobby.effects.filter(([effect]) => effect === 'toggleBgm'),
    [['toggleBgm', 'A', true], ['toggleBgm', 'B', true]]);
  const afterBoot = lobby.effects.length;
  const exitPayload = { outcomeCode: 0n, qualified: false, wins: 0n, rounds: 0n, placement: 0n };
  lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: timer.name });
  lobby.signal('AP_AudioBgm', { enabled: false, trackId: 0n }, { eventSourceEntity: 'A', signalSourceEntity: 'absent' });
  lobby.signal('AP_StageExit', exitPayload, { signalSourceEntity: 'A' });
  assert.equal(lobby.effects.length, afterBoot, 'repeated timer, wrong source and multiplayer exit have no side effects');

  lobby.signal('AP_AudioBgm', { enabled: false, trackId: 0n }, { signalSourceEntity: 'A' });
  assert.deepEqual(lobby.effects.slice(afterBoot), [['toggleBgm', 'A', false]]);
  lobby.presence(['A'], 2n, GameplayMode.RoomPlay);
  lobby.signal('AP_StageExit', exitPayload, { signalSourceEntity: 'A' });
  assert.deepEqual(lobby.effects.slice(afterBoot), [['toggleBgm', 'A', false]],
    'stage exit stays blocked while additional platform players are expected');

  lobby.presence(['A'], 1n, GameplayMode.Play);
  lobby.signal('AP_StageExit', exitPayload, { eventSourceEntity: 'A', signalSourceEntity: 'absent' });
  assert.deepEqual(lobby.effects.slice(afterBoot), [['toggleBgm', 'A', false]]);
  lobby.signal('AP_StageExit', exitPayload, { signalSourceEntity: 'A' });
  assert.deepEqual(lobby.effects.slice(afterBoot + 1), [
    ['toggleBgm', 'A', false],
    ['setEscapeValidity', 'A', false],
    ['setSettlement', 'A', 'undefined'],
    ['setScoreboard', 'A', 1n, '胜场', 0n],
    ['setScoreboard', 'A', 2n, '回合', 0n],
    ['setRanking', 'A', 0n],
    ['settleStage'],
  ]);
});

test('Turtle BGM and stage exit resolve stage-origin Lua signals only in solo direct play', () => {
  const lobby = makeLobby(['A'], 1n, GameplayMode.Play);
  lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: 'AP_BGM_BOOT' });
  const afterBoot = lobby.effects.length;
  const exitPayload = { outcomeCode: 0n, qualified: false, wins: 0n, rounds: 0n, placement: 0n };

  lobby.signal('AP_AudioBgm', { enabled: false, trackId: 0n }, { eventSourceEntity: 'A', signalSourceEntity: lobby.stage });
  lobby.signal('AP_StageExit', exitPayload, { eventSourceEntity: 'A', signalSourceEntity: lobby.stage });
  assert.equal(lobby.effects.length, afterBoot, 'mismatched eventSourceEntity is rejected');

  for (const [players, count, mode] of [
    [[], 1n, GameplayMode.Play],
    [['A'], 0n, GameplayMode.Play],
    [['A'], 2n, GameplayMode.Play],
    [['A', 'B'], 2n, GameplayMode.Play],
    [['A'], 1n, GameplayMode.RoomPlay],
    [['A'], 1n, GameplayMode.MatchPlay],
  ]) {
    lobby.presence(players, count, mode);
    lobby.signal('AP_AudioBgm', { enabled: false, trackId: 0n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    lobby.signal('AP_StageExit', exitPayload, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  }
  assert.equal(lobby.effects.length, afterBoot, 'non-solo or non-Play sessions never accept stage-origin BGM or exit');

  lobby.presence(['A'], 1n, GameplayMode.Play);
  lobby.signal('AP_AudioBgm', { enabled: false, trackId: 0n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  lobby.signal('AP_AudioBgm', { enabled: true, trackId: 0n }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  assert.deepEqual(lobby.effects.slice(afterBoot), [
    ['toggleBgm', 'A', false],
    ['modifyBgm', 'A', 10006n, 0, 86, 45n, true, 0, 1, true],
    ['toggleBgm', 'A', true],
  ]);

  const beforeExit = lobby.effects.length;
  lobby.signal('AP_StageExit', exitPayload, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  assert.deepEqual(lobby.effects.slice(beforeExit), [
    ['toggleBgm', 'A', false],
    ['setEscapeValidity', 'A', false],
    ['setSettlement', 'A', 'undefined'],
    ['setScoreboard', 'A', 1n, '胜场', 0n],
    ['setScoreboard', 'A', 2n, '回合', 0n],
    ['setRanking', 'A', 0n],
    ['settleStage'],
  ]);
});

for (const lua of luaBins) {
  test(`${lua}: retries recover from expired and missing query receipts and reject legacy room`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    const initial = await client('connect', 'A');
    assert.deepEqual(initial, [request('A', 0, false, 1)]);
    const stale = roundTrip(lobby, initial[0]);
    const duelRetry = await client('choose', 'A', 'friend_duel');
    assert.deepEqual(duelRetry.filter(row => row[0] === 'signal'), [request('A', 0, false, 2)]);
    assert.deepEqual(await client('choose', 'A', 'room'), [['choice', '-', 'invalid_mode']]);
    const [freshPoll] = await client('update', 'A', 6.1);
    assert.deepEqual(freshPoll, request('A', 0, false, 3));
    const current = roundTrip(lobby, freshPoll);
    await receive(client, stale[0]);
    await expectLobby(client, 'A');

    await receive(client, current[0]);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true });
    assert.equal(lobby.mode(), 0n, 'retry is a status query');
  });

  test(`${lua}: malformed and unsolicited receipts do not sync or consume the valid query`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    const [packet] = await client('connect', 'A');
    const [reply] = roundTrip(lobby, packet);
    const replaceField = (index, replacement) => reply.values.map((value, i) => i === index ? replacement : value);
    for (const [defect, values] of [
      ['missing field', reply.values.slice(0, 9)],
      ['non-numeric token', replaceField(5, 'not-an-int')],
      ['non-integer player count', replaceField(1, 2.5)],
      ['unknown token', replaceField(5, reply.values[5] + 1n)],
      ['last choice would overflow the next request ID', replaceField(9, 9223372036854775807n)],
      ['wrong requested mode', replaceField(3, 8n)],
      ['unsupported platform entry', replaceField(6, 99n)],
      ['invalid duel reason', replaceField(7, 3n)],
      ['query marked as a replayed choice', replaceField(4, 7n)],
      ['impossible all-integer receipt', [8n, 2n, 0n, 0n, 7n, reply.values[5], 99n, 0n, 0n, 0n]],
    ]) {
      await receive(client, { ...reply, values });
      await expectLobby(client, 'A', {}, defect);
    }
    await receive(client, reply);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true });
  });

  test(`${lua}: the final supported request ID never wraps`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    const [rejected] = choose(lobby, 'A', 99n, 2147483646n);
    assert.equal(rejected.values[9], 2147483646n, 'server remembers the last rejected choice');

    const [initial] = await client('connect', 'A');
    await receive(client, roundTrip(lobby, initial)[0]);
    const [last] = await client('update', 'A', 2.1);
    assert.deepEqual(last, request('A', 0, false, 2147483647));
    await receive(client, roundTrip(lobby, last)[0]);
    assert.deepEqual(await client('choose', 'A', 'friend_duel'), [['choice', '-', 'request_exhausted']]);
    assert.equal(lobby.mode(), 0n);
  });

  test(`${lua}: a late in-flight query can sync, but cannot overwrite a newer receipt`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    const [initial] = await client('connect', 'A');
    const [original] = roundTrip(lobby, initial);
    lobby.presence(['A'], 2n, GameplayMode.RoomPlay);
    const [next] = await client('update', 'A', 1.1);
    const [newer] = roundTrip(lobby, next);

    await receive(client, original);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true });
    await receive(client, newer);
    await expectLobby(client, 'A', { synced: true, canStartDuel: false });
    await receive(client, original);
    await expectLobby(client, 'A', { synced: true, canStartDuel: false });
  });

  test(`${lua}: both-ready handshake (reason=10), cancel, lost-reply recovery, and single start per client`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    for (const actor of ['A', 'B']) {
      const [packet] = await client('connect', actor);
      const [reply] = roundTrip(lobby, packet);
      assert.equal(reply.target, actor);
      await receive(client, reply);
      await expectLobby(client, actor, { synced: true, canStartDuel: true });
    }

    // Player A clicks friend_duel -> server returns reason=10 (waiting for B!)
    const aChoice1 = await client('choose', 'A', 'friend_duel');
    const [aSig1] = aChoice1.filter(row => row[0] === 'signal');
    assert.deepEqual(aSig1, request('A', 2, false, 2));
    const [aWaitReply] = roundTrip(lobby, aSig1);
    assert.equal(aWaitReply.values[4], 10n);
    assert.equal(lobby.mode(), 0n);
    await receive(client, aWaitReply);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true, friendReady: true });

    // Player A cancels ready -> server clears AP_FriendReady
    const [aCancelSig] = (await client('cancel', 'A')).filter(row => row[0] === 'signal');
    assert.deepEqual(aCancelSig, request('A', 3, false, 3));
    const [aCancelReply] = roundTrip(lobby, aCancelSig);
    await receive(client, aCancelReply);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true, friendReady: false });

    // Now A readies (reason=10), then B readies -> BOTH enter STARTING (mode=2)!
    const [aSig2] = (await client('choose', 'A', 'friend_duel')).filter(row => row[0] === 'signal');
    await receive(client, roundTrip(lobby, aSig2)[0]);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true, friendReady: true });

    const [bSig] = (await client('choose', 'B', 'friend_duel')).filter(row => row[0] === 'signal');
    const [broadcastA, directB] = roundTrip(lobby, bSig);
    assert.deepEqual([broadcastA.target, broadcastA.values[5], directB.target, directB.values[5]], ['A', 0n, 'B', 2n]);
    assert.equal(lobby.mode(), 2n);
    // Simulate B's direct reply lost, A receives broadcast -> A stays in STARTING
    assert.deepEqual(await receive(client, broadcastA), [], 'STARTING never opens the shop');
    await expectLobby(client, 'B', { synced: true, pending: true, canStartDuel: true });

    // B recovers through timeout poll -> STARTING -> runDuel -> RUNNING + shop fixture -> starts ONCE per client!
    const [retryB] = (await client('update', 'B', 6.1)).filter(row => row[0] === 'signal');
    assert.deepEqual(retryB, request('B', 0, false, 3));
    await receive(client, roundTrip(lobby, retryB)[0]);
    runDuel(lobby);
    for (const actor of ['A', 'B']) {
      const [poll] = await client('update', actor, 2.1);
      const [authoritative] = roundTrip(lobby, poll);
      assert.equal(authoritative.values[11], 2n);
      const replies = await receive(client, authoritative);
      assert.ok(replies.some(row => row[2] === 'AP_DuelRequest' && row[3] === '0'));
      assert.deepEqual(await client('duel_shop_fixture', actor, 1), [['start', actor, 'friend_duel']]);
      assert.deepEqual(await client('duel_shop_fixture', actor, 1), [], 'repeated receipts must not remount the mode');
    }
    assert.deepEqual(await receive(client, directB), []);
    await expectLobby(client, 'A', { synced: true, mode: 'friend_duel' });
    await expectLobby(client, 'B', { synced: true, mode: 'friend_duel' });
  });
}

for (const friendDuel of [false, true]) {
  const profile = friendDuel ? 'friend' : 'solo';
  test(`Compacted ${profile} Turtle client preserves the delivery startup identity`, () => {
    const sourceRevision = 'fedcba9876543210fedcba9876543210fedcba98';
    const buildId = `fedcba987654-${'b'.repeat(32)}`;
    const buildStartupLog = turtleBuildStartupLog({ sourceRevision, buildId });
    const { source } = nativeTurtle(parse, { friendDuel, buildStartupLog });
    const expected = `function OnStart()\n    print(${JSON.stringify(buildStartupLog)})\n`;
    assert.ok(source.includes(expected), `missing exact startup identity in ${profile} client`);
  });
}

test('Compile-time friendDuel switch strips Friend 1v1 Lua/signals in solo builds and never ships AP_Room* anywhere', () => {
  function scripts(opts) {
    const bundle = nativeTurtle(parse, opts);
    return [{ name: bundle.script, source: bundle.source }, ...bundle.libraryScripts];
  }
  const soloScripts = scripts({ friendDuel: false });
  const friendScripts = scripts({ friendDuel: true });
  const clientPackage = rows => rows.find(script => script.name === 'turtle_client_pkg').source;
  assert.match(clientPackage(soloScripts), /friend_duel = false/u);
  assert.match(clientPackage(friendScripts), /friend_duel = true/u);

  const enginePackage = rows => rows.find(script => script.name === 'turtle_engine_pkg').source;
  for (const name of ['autopets.animal_ability', 'autopets.release_data', 'autopets.battle', 'autopets.battle_receipt']) {
    const factory = `factories[${JSON.stringify(name)}] = function()`;
    assert.ok(!enginePackage(soloScripts).includes(factory), `solo build must omit ${name}`);
    assert.ok(enginePackage(friendScripts).includes(factory), `friend build must retain ${name}`);
  }

  for (const { name, source } of soloScripts) {
    assert.doesNotMatch(source, /\bAP_Duel\w*/u, `solo build must strip AP_Duel* from ${name}`);
    assert.doesNotMatch(source, /\bAP_Room\w*/u, `solo build must strip AP_Room* from ${name}`);
    assert.doesNotMatch(source, /\bAP_GameLobby\b|\bAP_GameChooseMode\b|\bAP_AuthAction\b|\bAP_SessionToken\b/u,
      `solo build must strip multiplayer signals from ${name}`);
  }
  for (const { name, source } of friendScripts) {
    assert.doesNotMatch(source, /\bAP_Room\w*/u, `friend build must never include public 8p AP_Room* in ${name}`);
  }
  const onlineScripts = friendScripts.filter(({ name }) => name === 'auto_pets_turtle_v3' || name === 'turtle_client_pkg');
  assert.equal(onlineScripts.length, 2);
  for (const { name, source } of onlineScripts) {
    const duelSignals = [...new Set(source.match(/\bAP_Duel\w*/gu))].sort();
    assert.deepEqual(duelSignals, ['AP_DuelMarket', 'AP_DuelReplay', 'AP_DuelRequest', 'AP_DuelSnapshot'], name);
  }
  for (const { name, source } of friendScripts.filter(({ name }) => name === 'turtle_art_pkg' || name === 'turtle_engine_pkg')) {
    assert.doesNotMatch(source, /\bAP_Duel\w*/u, `${name} must not embed AP_Duel* when online bridge is in turtle_client_pkg`);
  }
  const friendClient = clientPackage(friendScripts);
  const friendEntry = friendScripts.find(s => s.name === 'auto_pets_turtle_v3').source;
  for (const [label, src] of [['turtle_client_pkg', friendClient], ['auto_pets_turtle_v3', friendEntry]]) {
    for (const sig of ['AP_SessionToken', 'AP_GameLobby', 'AP_DuelSnapshot', 'AP_DuelMarket', 'AP_DuelReplay']) {
      assert.ok(src.includes(sig), `${label} must include ${sig}`);
    }
  }
});

test('Duel server catalog aligns 100% with release catalog and supports P2-first symmetric handshake & cancel', () => {
  const release = JSON.parse(fs.readFileSync(path.join(root, 'platform/product-release.json'), 'utf8'));
  assert.ok(generatedFriend.duelCatalog, 'friendDuel build must expose duelCatalog');
  assert.deepEqual(generatedFriend.duelCatalog.battleIds, [...release.pets, ...release.tokens]);
  assert.equal(generatedFriend.duelCatalog.pet.length, release.pets.length);
  assert.equal(generatedFriend.duelCatalog.food.length, release.foods.length);

  // Verify P2 (B, second player on field) can initiate Friend 1v1 first, P1 (A) confirms, and P2 cancels STARTING.
  const lobby = makeLobby(['A', 'B'], 2n);
  const [bStatus] = choose(lobby, 'B', 0n, 1n);
  const [aStatus] = choose(lobby, 'A', 0n, 1n);
  assert.equal(bStatus.values[7], 0n, 'B may initiate Friend 1v1');
  assert.equal(aStatus.values[7], 0n, 'A may also initiate Friend 1v1 symmetrically');
  const [bReady] = choose(lobby, 'B', 2n, 2n);
  assert.equal(bReady.values[4], 10n, 'first player B receives reason=10 waiting for friend');
  assert.equal(lobby.mode(), 0n, 'match stays IDLE until both friends confirm');
  const started = choose(lobby, 'A', 2n, 2n);
  assert.equal(started.length, 2);
  assert.equal(lobby.mode(), 2n);
  assert.equal(lobby.stageVar('AP_MatchPhase'), 1n);
  assert.equal(choose(lobby, 'B', 3n, 3n, false, {}, 1n)[0].values[11], 3n, 'P2 B cancels STARTING cleanly');
});
