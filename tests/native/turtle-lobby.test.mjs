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
import { nativeTurtle, turtleGraphNames, turtleOnlineGraphs } from '../../platform/turtle-native.mjs';
import { createLobbyGraph, GameplayMode } from './lobby-graph.mjs';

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
if (build) {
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
const ids = Object.fromEntries(Object.entries(turtleGraphNames).map(([key, name], index) => {
  if (!build) return [key, 1073741825 + index];
  // The shared Duel graph retains its original compiled probe name.
  const graphNames = key === 'duel' ? [name, 'AP_DuelProbe'] : [name];
  const graph = build.graphs.find(graph => graphNames.includes(graph.name.replace(/^_GSTS_/, '')));
  assert.ok(graph, `candidate is missing the ${name} graph`);
  return [key, graph.id];
}));
const generated = turtleOnlineGraphs(...luaBins, parse, ids, { catalogProfile: 'release' });
const lobbySource = generated.graphs.find(graph => graph.graphId === ids.lobby).code;
const roomOnlyIds = { lobby: ids.lobby, room: ids.room, roomFight: ids.roomFight, roomBot: ids.roomBot };
const roomOnly = turtleOnlineGraphs(...luaBins, parse, roomOnlyIds, { includeDuel: false });
const roomOnlyLobbySource = roomOnly.graphs.find(graph => graph.key === 'lobby').code;

function makeLobby(players, expected, entry = GameplayMode.RoomPlay, source = lobbySource) {
  const lobby = createLobbyGraph(source, ts, ids.lobby);
  lobby.presence(players, expected, entry);
  return lobby;
}

// Signal transport is the only substitute in the client. The server callback
// receives real Lua output and every round-trip reply comes from that callback.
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
  const [[type, synced, mode, pending, canStartDuel, canStartRoom, needsFillConfirm]] = await client('state', actor);
  assert.equal(type, 'state');
  assert.deepEqual({
    synced: synced === 'true',
    mode: mode === '-' ? null : mode,
    pending: pending === 'true',
    canStartDuel: canStartDuel === 'true',
    canStartRoom: canStartRoom === 'true',
    needsFillConfirm: needsFillConfirm === 'true',
  }, {
    synced: false, mode: null, pending: false, canStartDuel: false, canStartRoom: false, needsFillConfirm: false,
    ...expected,
  }, message);
}

test('Turtle lobby graph authenticates players and rejects invalid or replayed mode requests', () => {
  const lobby = makeLobby(['A', 'B'], 2n);
  assert.deepEqual(choose(lobby, 'absent', 8n, 1n, true, { eventSourceEntity: 'A' }), []);
  assert.deepEqual(choose(lobby, lobby.stage, 8n, 1n, true, { eventSourceEntity: 'unrelated' }), []);
  assert.deepEqual(choose(lobby, 'A', 0n, 0n), []);
  assert.deepEqual(choose(lobby, 'A', 0n, -1n), []);
  assert.equal(lobby.mode(), 0n);
  assert.deepEqual(lobby.effects, [], 'untrusted or invalid events must cause no BGM action');

  assert.deepEqual(choose(lobby, 'A', 0n, 2n).map(row => [row.target, ...row.values]),
    [['A', 0n, 2n, 0n, 0n, 0n, 2n, 2n, 0n, 0n, 0n, 0n, 0n, 0n]]);
  assert.deepEqual(choose(lobby, 'A', 8n, 2147483648n), [], 'an oversized request cannot set the active mode');
  assert.equal(lobby.mode(), 0n);
  const guest = choose(lobby, 'B', 2n, 3n, false, { eventSourceEntity: 'A' });
  assert.deepEqual(guest.map(row => [row.target, row.values[4]]), [['B', 6n]]);
  const unsupported = choose(lobby, 'A', 99n, 4n, true);
  assert.deepEqual(unsupported.map(row => [row.target, row.values[3], row.values[4]]), [['A', 99n, 5n]]);
  const replay = choose(lobby, 'A', 2n, 4n);
  assert.deepEqual(replay.map(row => [row.target, row.values[4], row.values[9]]), [['A', 7n, 4n]]);
  assert.equal(lobby.mode(), 0n);

  const eight = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
  const full = makeLobby(eight, 8n, GameplayMode.MatchPlay);
  choose(full, 'A', 0n, 1n);
  assert.equal(choose(full, 'A', 2n, 2n)[0].values[4], 2n);
  const fullReplies = choose(full, 'A', 8n, 3n);
  assert.deepEqual(fullReplies.map(reply => [reply.target, ...reply.values.slice(0, 5)]),
    eight.map(player => [player, 8n, 8n, 0n, 8n, 0n]), 'a full room may open without fill');
  assert.equal(full.mode(), 8n);

  const tooMany = makeLobby(['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I'], 9n, GameplayMode.MatchPlay);
  choose(tooMany, 'A', 0n, 1n);
  assert.equal(choose(tooMany, 'A', 8n, 2n, true)[0].values[4], 5n, 'fill cannot bypass room capacity');
  assert.equal(tooMany.mode(), 0n);
});

test('eight-player assembly refuses an authenticated switch to Duel without abandoning the running room', () => {
  assert.deepEqual(roomOnly.graphs.map(graph => graph.key), Object.keys(roomOnlyIds));
  assert.deepEqual(roomOnly.capabilities.authoritativeGraphs, Object.values(roomOnly.graphNames));
  assert.deepEqual(Object.keys(roomOnly.capabilities.modes), ['room']);
  assert.deepEqual(Object.keys(generated.capabilities.modes).sort(), ['arena', 'duel', 'room']);
  assert.ok(Object.keys(roomOnly.signals).every(name => !name.startsWith('AP_Duel')));
  assert.deepEqual(roomOnly.signals.AP_GameChooseMode, generated.signals.AP_GameChooseMode);
  assert.deepEqual(roomOnly.signals.AP_GameLobby, generated.signals.AP_GameLobby);

  const lobby = makeLobby(['A', 'B'], 2n, GameplayMode.RoomPlay, roomOnlyLobbySource);
  lobby.event('whenEntityIsCreated', { eventSourceEntity: lobby.stage });
  const [{ values: [tokA, tokB, epoch] }] = lobby.event('whenTimerIsTriggered',
    { eventSourceEntity: lobby.stage, timerName: 'AP_AUTH_PULSE' });
  const authenticated = (mode, requestId, matchId) => lobby.signal('AP_AuthAction', {
    tokA, tokB, epoch, kind: 1n, p1: mode, p2: 0n, p3: requestId, p4: matchId, p5: 0n, p6: 0n, p7: 0n,
  }, { signalSourceEntity: lobby.stage });

  const [idle] = authenticated(0n, 1n, 0n);
  assert.equal(authenticated(2n, 2n, 0n)[0].values[4], 5n);
  assert.equal(lobby.mode(), 0n);
  assert.equal(authenticated(8n, 3n, 0n)[0].values[4], 0n);
  assert.equal(lobby.mode(), 8n);
  assert.equal(lobby.stageVar('AP_MatchId'), 1n);
  lobby.setPlayerVar('A', 'AP_MatchSeat', 1n);
  lobby.setStageVar('AP_MatchRemaining', 1n);
  lobby.setStageVar('AP_RoomTicket', 123n);
  lobby.signal('AP_MatchUpdate', { matchId: 1n, phase: 2n, ticket: lobby.stageVar('AP_AuthTicket') },
    { signalSourceEntity: lobby.stage });

  const [refused] = authenticated(5n, 4n, 1n);
  assert.deepEqual(refused.values.slice(3, 5), [5n, 4n]);
  assert.equal(idle.values[7], 4n, 'Duel is unavailable even with two players');
  assert.deepEqual(refused.values.slice(10), [1n, 2n, 1n]);
  assert.equal(lobby.stageVar('AP_MatchRemaining'), 1n);
  assert.equal(lobby.stageVar('AP_RoomTicket'), 123n);
  assert.equal(lobby.playerVar('A', 'AP_LeftMatch'), 0n);
});

test('Turtle lobby resolves a stage-origin Lua request only in a platform-confirmed solo session', () => {
  const lobby = makeLobby(['A'], 1n, GameplayMode.Play);
  assert.deepEqual(choose(lobby, 'absent', 0n, 1n), []);
  assert.deepEqual(choose(lobby, lobby.stage, 0n, 1n, false, { eventSourceEntity: 'A' }), []);
  assert.deepEqual(choose(lobby, lobby.stage, 0n, 1n).map(reply => [reply.target, ...reply.values]),
    [['A', 0n, 1n, 0n, 0n, 0n, 1n, 1n, 1n, 0n, 0n, 0n, 0n, 0n]]);
  assert.equal(choose(lobby, lobby.stage, 2n, 2n)[0].values[4], 1n, 'Duel still requires two players');

  for (const [players, count] of [[[], 1n], [['A'], 0n], [['A'], 2n], [['A', 'B'], 1n]]) {
    lobby.presence(players, count, GameplayMode.Play);
    assert.deepEqual(choose(lobby, lobby.stage, 8n, 3n, true), []);
  }
  for (const mode of [GameplayMode.RoomPlay, GameplayMode.MatchPlay]) {
    lobby.presence(['A'], 1n, mode);
    assert.deepEqual(choose(lobby, lobby.stage, 8n, 3n, true), []);
  }
  assert.equal(lobby.mode(), 0n);
  lobby.presence(['A'], 1n, GameplayMode.Play);
  assert.deepEqual(choose(lobby, lobby.stage, 8n, 3n).map(reply => [reply.target, ...reply.values.slice(0, 6)]),
    [['A', 8n, 1n, 0n, 8n, 0n, 3n]]);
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
  lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: timer.name });
  lobby.signal('AP_AudioBgm', { enabled: false }, { eventSourceEntity: 'A', signalSourceEntity: 'absent' });
  lobby.signal('AP_StageExit', {}, { signalSourceEntity: 'A' });
  assert.equal(lobby.effects.length, afterBoot, 'repeated timer, wrong source and multiplayer exit have no side effects');

  lobby.signal('AP_AudioBgm', { enabled: false }, { signalSourceEntity: 'A' });
  assert.deepEqual(lobby.effects.slice(afterBoot), [['toggleBgm', 'A', false]]);
  lobby.presence(['A'], 2n, GameplayMode.RoomPlay);
  lobby.signal('AP_StageExit', {}, { signalSourceEntity: 'A' });
  assert.deepEqual(lobby.effects.slice(afterBoot), [['toggleBgm', 'A', false]],
    'stage exit stays blocked while additional platform players are expected');

  lobby.presence(['A'], 1n, GameplayMode.Play);
  lobby.signal('AP_StageExit', {}, { eventSourceEntity: 'A', signalSourceEntity: 'absent' });
  assert.deepEqual(lobby.effects.slice(afterBoot), [['toggleBgm', 'A', false]]);
  lobby.signal('AP_StageExit', {}, { signalSourceEntity: 'A' });
  assert.deepEqual(lobby.effects.slice(afterBoot + 1),
    [['toggleBgm', 'A', false], ['setSettlement', 'A', 'undefined'], ['settleStage']]);
});

test('Turtle BGM and stage exit resolve stage-origin Lua signals only in solo direct play', () => {
  const lobby = makeLobby(['A'], 1n, GameplayMode.Play);
  lobby.event('whenTimerIsTriggered', { eventSourceEntity: lobby.stage, timerName: 'AP_BGM_BOOT' });
  const afterBoot = lobby.effects.length;

  lobby.signal('AP_AudioBgm', { enabled: false }, { eventSourceEntity: 'A', signalSourceEntity: lobby.stage });
  lobby.signal('AP_StageExit', {}, { eventSourceEntity: 'A', signalSourceEntity: lobby.stage });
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
    lobby.signal('AP_AudioBgm', { enabled: false }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
    lobby.signal('AP_StageExit', {}, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  }
  assert.equal(lobby.effects.length, afterBoot, 'non-solo or non-Play sessions never accept stage-origin BGM or exit');

  lobby.presence(['A'], 1n, GameplayMode.Play);
  lobby.signal('AP_AudioBgm', { enabled: false }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  lobby.signal('AP_AudioBgm', { enabled: true }, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  assert.deepEqual(lobby.effects.slice(afterBoot), [
    ['toggleBgm', 'A', false],
    ['modifyBgm', 'A', 10006n, 0, 86, 70n, true, 0, 1, true],
    ['toggleBgm', 'A', true],
  ]);

  const beforeExit = lobby.effects.length;
  lobby.signal('AP_StageExit', {}, { eventSourceEntity: lobby.stage, signalSourceEntity: lobby.stage });
  assert.deepEqual(lobby.effects.slice(beforeExit),
    [['toggleBgm', 'A', false], ['setSettlement', 'A', 'undefined'], ['settleStage']]);
});

for (const lua of luaBins) {
  test(`${lua}: retries recover from expired and missing query receipts`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    const initial = await client('connect', 'A');
    assert.deepEqual(initial, [request('A', 0, false, 1)]);
    const stale = roundTrip(lobby, initial[0]);
    const duelRetry = await client('choose', 'A', 'duel');
    assert.deepEqual(duelRetry.filter(row => row[0] === 'signal'), [request('A', 0, false, 2)]);
    const lost = roundTrip(lobby, duelRetry.find(row => row[0] === 'signal'));
    assert.equal(lost.length, 1);
    const roomRetry = await client('choose', 'A', 'room');
    assert.deepEqual(roomRetry.filter(row => row[0] === 'signal'), [request('A', 0, false, 3)]);
    const superseded = roundTrip(lobby, roomRetry.find(row => row[0] === 'signal'));
    const [freshPoll] = await client('update', 'A', 6.1);
    assert.deepEqual(freshPoll, request('A', 0, false, 4));
    const current = roundTrip(lobby, freshPoll);
    await receive(client, stale[0]);
    await receive(client, superseded[0]);
    await expectLobby(client, 'A');

    await receive(client, current[0]);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true, canStartRoom: true });
    assert.equal(lobby.mode(), 0n, 'retry is a status query');
  });

  test(`${lua}: malformed and unsolicited receipts do not sync or consume the valid query`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    const [packet] = await client('connect', 'A');
    const [reply] = roundTrip(lobby, packet);
    // Alter only the delivery to Lua. The graph's real current reply remains intact.
    const replaceField = (index, replacement) => reply.values.map((value, i) => i === index ? replacement : value);
    for (const [defect, values] of [
      ['missing field', reply.values.slice(0, 9)],
      ['non-numeric token', replaceField(5, 'not-an-int')],
      ['non-integer player count', replaceField(1, 2.5)],
      ['unknown token', replaceField(5, reply.values[5] + 1n)],
      ['last choice would overflow the next request ID', replaceField(9, 9223372036854775807n)],
      ['attendance sum would overflow', [0n, 9223372036854775807n, 2n, 0n, 0n, reply.values[5], 2n, 1n, 3n, 0n]],
      ['wrong requested mode', replaceField(3, 8n)],
      ['unsupported platform entry', replaceField(6, 99n)],
      ['room-only reason on a Duel choice', replaceField(7, 3n)],
      ['Duel-only reason on a Room choice', replaceField(8, 2n)],
      ['query marked as a replayed choice', replaceField(4, 7n)],
      ['active match with unlocked mode choices', replaceField(0, 8n)],
      ['impossible all-integer receipt', [8n, 2n, 0n, 0n, 7n, reply.values[5], 99n, 0n, 0n, 0n]],
    ]) {
      await receive(client, { ...reply, values });
      await expectLobby(client, 'A', {}, defect);
    }
    await receive(client, reply);
    await expectLobby(client, 'A', { synced: true, canStartDuel: true, canStartRoom: true });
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
    assert.deepEqual(await client('choose', 'A', 'duel'), [['choice', '-', 'request_exhausted']]);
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
    await expectLobby(client, 'A', { synced: true, canStartDuel: true, canStartRoom: true });
    await receive(client, newer);
    const waiting = { synced: true, canStartRoom: true, needsFillConfirm: true };
    await expectLobby(client, 'A', waiting);
    await receive(client, original);
    await expectLobby(client, 'A', waiting);
  });

  test(`${lua}: an unsolicited match or a receipt from before detach cannot replace the handshake`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    const [initialA] = await client('connect', 'A');
    await receive(client, roundTrip(lobby, initialA)[0]);
    const [initialB] = await client('connect', 'B');
    const [beforeDetach] = roundTrip(lobby, initialB);
    await client('detach', 'B');
    const [attached] = await client('attach', 'B');
    assert.deepEqual(attached, request('B', 0, false, 2));
    await receive(client, beforeDetach);
    await expectLobby(client, 'B');

    const [start] = (await client('choose', 'A', 'duel')).filter(row => row[0] === 'signal');
    const [direct, broadcast] = roundTrip(lobby, start);
    assert.deepEqual(await receive(client, direct), [], 'STARTING never opens the shop');
    assert.equal(broadcast.target, 'B');
    assert.equal(broadcast.values[5], 0n);
    assert.deepEqual(await receive(client, broadcast), []);
    await expectLobby(client, 'B');

    const [retry] = (await client('choose', 'B', 'duel')).filter(row => row[0] === 'signal');
    assert.deepEqual(retry, request('B', 0, false, 3));
    const [reply] = roundTrip(lobby, retry);
    assert.deepEqual(await receive(client, reply), [], 'STARTING never opens the shop');
    await expectLobby(client, 'B', { synced: true, mode: 'duel' });
  });

  test(`${lua}: a lost start reply recovers through an authentic status query and starts once per client`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n);
    const client = startClient(t, lua);
    for (const actor of ['A', 'B']) {
      const [packet] = await client('connect', actor);
      const [reply] = roundTrip(lobby, packet);
      assert.equal(reply.target, actor);
      await receive(client, reply);
    }
    await expectLobby(client, 'B', { synced: true });
    assert.deepEqual((await client('choose', 'B', 'duel')).filter(row => row[0] === 'signal'), []);
    const choice = await client('choose', 'A', 'duel');
    assert.deepEqual(choice.filter(row => row[0] === 'signal'), [request('A', 2, false, 2)]);
    const [direct, broadcast] = roundTrip(lobby, choice.find(row => row[0] === 'signal'));
    assert.deepEqual([direct.target, direct.values[5], broadcast.target, broadcast.values[5]], ['A', 2n, 'B', 0n]);
    assert.equal(lobby.mode(), 2n);
    assert.deepEqual(await receive(client, broadcast), [], 'STARTING never opens the shop');
    assert.deepEqual(await receive(client, broadcast), []);
    await expectLobby(client, 'A', { synced: true, pending: true, canStartDuel: true, canStartRoom: true });

    const [retry] = (await client('update', 'A', 6.1)).filter(row => row[0] === 'signal');
    assert.deepEqual(retry, request('A', 0, false, 3));
    const [recovery] = roundTrip(lobby, retry);
    assert.deepEqual(await receive(client, recovery), [], 'the lost acceptance only recovers STARTING');
    runDuel(lobby);
    for (const actor of ['A', 'B']) {
      const [poll] = await client('update', actor, 2.1);
      const [authoritative] = roundTrip(lobby, poll);
      assert.equal(authoritative.values[11], 2n);
      const replies = await receive(client, authoritative);
      assert.ok(replies.some(row => row[2] === 'AP_DuelRequest' && row[3] === '0'));
      assert.deepEqual(await client('duel_shop_fixture', actor, 1), [['start', actor, 'duel']]);
      assert.deepEqual(await client('duel_shop_fixture', actor, 1), [], 'repeated receipts must not remount the mode');
    }
    assert.deepEqual(await receive(client, direct), []);
    await expectLobby(client, 'A', { synced: true, mode: 'duel' });
    assert.equal(choose(lobby, 'B', 8n, 2n)[0].values[4], 4n);
    assert.equal(lobby.mode(), 2n);
  });

  test(`${lua}: unchanged Turtle client syncs with eight-player-only lobby availability`, async t => {
    const lobby = makeLobby(['A', 'B'], 2n, GameplayMode.RoomPlay, roomOnlyLobbySource);
    const client = startClient(t, lua);
    const [probe] = await client('connect', 'A');
    await receive(client, roundTrip(lobby, probe)[0]);
    await expectLobby(client, 'A', { synced: true, canStartRoom: true });
    assert.deepEqual(await client('choose', 'A', 'duel'), [['choice', '-', 'lobby_rejected']]);
    const packets = await client('choose', 'A', 'room');
    const [packet] = packets.filter(row => row[0] === 'signal');
    assert.deepEqual(packet, request('A', 8, false, 2));
    assert.equal(roundTrip(lobby, packet)[0].values[4], 0n);
    assert.equal(lobby.mode(), 8n);
  });

  test(`${lua}: eight-seat start with players loading requires explicit AI fill permission`, async t => {
    const lobby = makeLobby(['A', 'B'], 3n);
    const client = startClient(t, lua);
    for (const actor of ['A', 'B']) {
      const [packet] = await client('connect', actor);
      const [reply] = roundTrip(lobby, packet);
      await receive(client, reply);
    }
    assert.deepEqual((await client('choose', 'A', 'duel')).filter(row => row[0] === 'signal'), []);
    assert.deepEqual(choose(lobby, 'B', 8n, 2n, true).map(row => [row.target, row.values[4]]), [['B', 6n]]);
    assert.deepEqual(choose(lobby, 'A', 8n, 1n, false).map(row => [row.target, row.values[4]]), [['A', 3n]]);
    assert.equal(lobby.mode(), 0n);
    assert.deepEqual(await client('choose', 'A', 'room'), [['choice', 'false', 'confirm_bot_fill']]);
    const confirm = await client('choose', 'A', 'room');
    assert.deepEqual(confirm.filter(row => row[0] === 'signal'), [request('A', 8, true, 2)]);
    const replies = roundTrip(lobby, confirm.find(row => row[0] === 'signal'));
    assert.deepEqual(replies.map(row => [row.target, ...row.values.slice(0, 6)]), [
      ['A', 8n, 2n, 1n, 8n, 0n, 2n], ['B', 8n, 2n, 1n, 8n, 0n, 0n],
    ]);
    for (const reply of replies) {
      assert.deepEqual(await receive(client, reply), [], 'accepted fill is still STARTING');
    }
    assert.equal(lobby.mode(), 8n);
  });
}

test('Turtle formal Lua excludes Duel signals from both native transports and the bridge', () => {
  function scripts(buildProfile) {
    const bundle = nativeTurtle(parse, { buildProfile });
    return [{ name: bundle.script, source: bundle.source }, ...bundle.libraryScripts];
  }
  const formalScripts = scripts('formal');
  const diagnosticScripts = scripts();
  const clientPackage = rows => rows.find(script => script.name === 'turtle_client_pkg').source;
  assert.match(clientPackage(formalScripts), /formal = true/u);
  assert.doesNotMatch(clientPackage(diagnosticScripts), /formal = true/u);
  for (const { name, source } of formalScripts) {
    assert.doesNotMatch(source, /\bAP_Duel\w*/u, name);
  }
  for (const buildProfile of [undefined, 'turtle-v4-delivery']) {
    const onlineScripts = scripts(buildProfile).filter(({ name }) => name !== 'turtle_art_pkg');
    assert.equal(onlineScripts.length, 3);
    for (const { name, source } of onlineScripts) {
      const duelSignals = [...new Set(source.match(/\bAP_Duel\w*/gu))].sort();
      assert.deepEqual(duelSignals, ['AP_DuelMarket', 'AP_DuelReplay', 'AP_DuelRequest', 'AP_DuelSnapshot'], name);
    }
  }
  const transports = formalScripts.filter(({ name }) => name === 'auto_pets_turtle_v3' || name === 'turtle_client_pkg');
  assert.equal(transports.length, 2);
  for (const { name, source } of transports) {
    for (const signal of ['AP_SessionToken', 'AP_GameLobby', 'AP_RoomView', 'AP_RoomBattle', 'AP_RoomReplay']) {
      assert.ok(source.includes(`RegisterServerSignalHandler("${signal}"`), `${name}: ${signal}`);
    }
    for (const signal of ['AP_AuthAction', 'AP_GameChooseMode', 'AP_RoomRequest']) {
      assert.ok(source.includes(`ServerSignal("${signal}")`), `${name}: ${signal}`);
    }
  }
});
