import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { bindFaintColumns, faintArguments, nativeBattle } from './m3-battle-opening.mjs';
import { nativeShop } from './versus-shop.mjs';

const project = fileURLToPath(new URL('../', import.meta.url));
const read = file => fs.readFileSync(new URL(file, import.meta.url), 'utf8');
const declarations = read('./m3_room_signals.ts');
const types = { int: 'integer', int_list: 'integerList', bool: 'boolean' };
export const roomSignals = {};
for (const [, tagged, body] of declarations.matchAll(/defineSignal\('([^']+)', \[(.*?)\] as const\)/gs)) {
  const name = tagged.replace(/^client:/, '');
  const fields = [...body.matchAll(/\['([^']+)', '([^']+)'\]/g)]
    .filter(([, field, type]) => field !== 'player' || type !== 'entity')
    .map(([, field, type]) => ({ name: field, type: types[type] }));
  assert.ok(fields.length && fields.every(field => field.type));
  roomSignals[name] = fields;
}
assert.equal(Object.keys(roomSignals).length, 6);

function replace(source, marker, value) {
  assert.ok(source.includes(marker), `Missing graph template marker: ${marker}`);
  return source.replace(marker, value);
}

const literals = values => values.map(value => `${value}n`).join(', ');
const setList = (source, marker, values) =>
  replace(source, `[0n]), // AP_ROOM_${marker}`, `[${literals(values)}]),`);
const initialize = (source, marker, length) =>
  replace(source, `[0n], 'int'); // AP_ROOM_${marker}`, `[${literals(Array(length).fill(0))}], 'int');`);

export function nativeRoom(lua53, lua54, parse, roomId, fightId, seed, cadence = 1, wait, profile = 'compatibility', roomBotId) {
  assert.ok(Number.isInteger(cadence) && cadence >= 1 && cadence <= 3, 'Cadence must be 1–3 seconds');
  assert.ok(wait === undefined || Number.isInteger(wait) && wait >= 0 && wait <= 60, 'Room wait must be 0–60 seconds');
  assert.ok(profile === 'compatibility' || profile === 'release');
  const lifecycle = roomBotId !== undefined;
  const sources = executable => execFileSync(executable, ['-E', 'platform/m3_room_data.lua', String(seed), profile], {
    cwd: project, timeout: 30_000, encoding: 'utf8',
  });
  const configuration = sources(lua53);
  assert.equal(configuration, sources(lua54));
  const shop = nativeShop(lua53, lua54, profile);
  const battle = nativeBattle(lua53, lua54, parse, profile);
  const settings = {};
  const seeds = [];
  const ranks = [];
  const weights = [];
  const names = new Map();
  let random;
  for (const row of configuration.trimEnd().split('\n')) {
    const [kind, key, ...fields] = row.split('\t');
    assert.ok(fields.slice(kind === 'pet' ? 1 : 0).every(field => /^\d+$/.test(field)));
    if (kind === 'config') {
      assert.match(key, /^[A-Z_]+$/);
      assert.equal(fields.length, 1);
      settings[key] = Number(fields[0]);
    } else if (kind === 'random') {
      random = [key, ...fields].map(BigInt);
    } else if (kind === 'seat') {
      assert.equal(Number(key), seeds.length + 1);
      assert.equal(fields.length, 2);
      seeds.push(BigInt(fields[0]));
      ranks.push(BigInt(fields[1]));
    } else if (kind === 'weight') {
      assert.equal(Number(key), weights.length / 2 + 1);
      assert.equal(fields.length, 2);
      weights.push(...fields.map(BigInt));
    } else {
      assert.equal(kind, 'pet');
      assert.equal(fields.length, 1);
      assert.ok(fields[0] && !names.has(key));
      names.set(key, fields[0]);
    }
  }
  if (wait !== undefined) settings.WAIT = wait;
  assert.ok(seeds.length === 8 && new Set(ranks).size === 8 && random?.length === 2);
  assert.ok(weights.length > 0);
  assert.ok(names.size === battle.ids.length && battle.ids.every(id => names.has(id)));
  const battleCatalog = battle.ids.map(id => ({ id, name: names.get(id) }));
  let room = replace(read('./m3_room.ts'), 'id: 1073741825,', `id: ${roomId},`);
  for (const [name, value] of Object.entries(settings)) {
    room = replace(room, new RegExp(`[0-9]+n; // AP_ROOM_${name}\\b`).exec(room)[0], `${value}n;`);
  }
  room = replace(room, '1; // AP_ROOM_CADENCE', `${cadence};`);
  room = replace(room, '2n; // AP_ROOM_REPLY_WAIT', `${2 * cadence}n;`);
  settings.CADENCE = cadence;
  const initialTable = Array(92).fill(0);
  for (let seat = 0; seat < 8; seat += 1) initialTable[seat] = settings.STARTING_LIVES;
  for (const index of [74, 75, 79, 80, 81]) initialTable[index] = -1;
  if (lifecycle) {
    room = setList(room, 'INITIAL_TABLE', initialTable);
    room = setList(room, 'INITIAL_RANDOM', random);
  }
  room = setList(room, 'TABLE', initialTable);
  room = setList(room, 'PRIORITY', ranks);
  room = setList(room, 'SEEDS', seeds);
  room = setList(room, 'RANDOM', random);
  room = replace(room, "[0n], 'int'); // AP_ROOM_BOT_WEIGHTS", `[${literals(weights)}], 'int');`);
  room = initialize(room, 'EMPTY_STOCK', 6 + shop.rules.PET_SLOTS + shop.rules.FOOD_SLOTS + 6 * shop.rules.TEAM_SIZE);
  let fight = replace(read('./m3_room_fight.ts'), 'id: 1073741826,', `id: ${fightId},`);
  fight = bindFaintColumns(fight, battle.faintMetadata);
  fight = setList(fight, 'START_EFFECTS', battle.openingMetadata);
  fight = initialize(fight, 'BOARD', 12 * shop.rules.TEAM_SIZE + 6);
  const collisionArguments = profile === 'release'
    ? `f, board, ${faintArguments}, metadata, openingState, false`
    : `f, board, ${faintArguments}, false`;
  fight = replace(fight, '// AP_ROOM_COLLISION',
    `if (outcome === 0n) outcome = ${battle.collisionFunction}(${collisionArguments});`);
  let matchDeclarations = '';
  let botSource;
  if (lifecycle) {
    room = room.replace(/^.*\/\/ AP_ROOM_LEGACY_.*\n/gm, '')
      .replace(/^ *\/\/ @room-legacy begin\n[\s\S]*?^ *\/\/ @room-legacy end\n/gm, '')
      .replace(`const soloDirect = present === 1n && platform.playerCount === 1n
        && f.enumerationsEqual(platform.playMode, GameplayMode.Play);`,
        'const soloDirect = present >= platform.playerCount;')
      .replaceAll('/* match round */ round', '(generation * 65536n + round)')
      .replace('/* match input */ event.params.round',
        '(bot ? event.params.round : event.params.round % 65536n)');
    matchDeclarations = `
const matchUpdate = defineSignal('AP_MatchUpdate', [
  ['matchId', 'int'], ['phase', 'int'], ['ticket', 'int'],
] as const);
const roomFightReset = defineSignal('AP_RoomFightReset', [['matchId', 'int'], ['ticket', 'int']] as const);
const roomBotPlan = defineSignal('AP_RoomBotPlan', [
  ['ticket', 'int'], ['round', 'int'], ['seat', 'int'], ['attempt', 'int'], ['stock', 'int_list'],
] as const);
`;
    // Share the same planner with the standalone room. The isolated graph
    // leaves room below the editor weight limit for the lifecycle controller.
    const start = room.indexOf('function gstsServerRoomBotPlan(');
    const end = room.indexOf('function gstsServerRoomPair(', start);
    assert.ok(start > 0 && end > start);
    const plan = room.slice(start, end);
    const constants = room.split('\n').filter(line =>
      /^const room(BotLimit|Capacity|CompatibilityTier|CompatibilityPets) = /.test(line));
    botSource = [shop.source, "import { g } from 'genshin-ts/runtime/core';", declarations, matchDeclarations,
      ...constants, plan, `
g.server({ id: ${roomBotId}, name: '_GSTS_AP_EightBot', variables: {} })
.onSignal(roomBotPlan, (event, f) => {
  const stage = f.getSelfEntity();
  const ticket = f.getCustomVariable(stage, 'AP_RoomTicket').asType('int');
  if (ticket <= 0n || ticket !== event.params.ticket || !f.equal(stage, event.signalSourceEntity)
      || !f.equal(stage, event.eventSourceEntity)
      || f.getCustomVariable(stage, 'AP_MatchPhase').asType('int') !== 2n) return;
  const seat = event.params.seat;
  const attempt = event.params.attempt;
  if (seat < 0n || seat >= roomCapacity || attempt < 0n || attempt > roomBotLimit + 1n) return;
  const plan = gstsServerRoomBotPlan(f, event.params.stock, seat, attempt);
  f.sendSignal(roomRequest, f.getCorrespondingValueFromList(plan, 0n), event.params.round, seat + 1n,
    f.getCorrespondingValueFromList(plan, 1n), f.getCorrespondingValueFromList(plan, 2n), 0n - ticket, attempt + 1n);
});
`].join('\n');
    room = room.slice(0, start) + room.slice(end);
  } else {
    const standalone = input => input.replace(/^ *\/\/ @room-match begin\n[\s\S]*?^ *\/\/ @room-match end\n/gm, '')
      .replace(/ \/\/ AP_ROOM_LEGACY_\w+/g, '');
    room = standalone(room);
    fight = standalone(fight);
  }
  assert.doesNotMatch(room + fight, /\/\/ AP_ROOM_/);
  return {
    roomSource: [shop.source, declarations, matchDeclarations, room].join('\n'),
    fightSource: [shop.source, battle.source, declarations, matchDeclarations, fight].join('\n'),
    botSource, configuration, shopCatalog: { ...shop.catalog, battle: battleCatalog }, settings,
  };
}
