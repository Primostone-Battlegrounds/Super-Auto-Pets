import assert from 'node:assert/strict';
import fs from 'node:fs';
import { duelGraphs, duelSignals, duelVariables } from './m2-duel-native.mjs';
import { nativeBattle } from './m3-battle-opening.mjs';
import { nativeRoom, roomSignals } from './m3-room-native.mjs';
import { nativeShop } from './versus-shop.mjs';

const read = name => fs.readFileSync(new URL(name, import.meta.url), 'utf8');

export const turtleStageVariables = ['AP_GameMode', 'AP_RoomTicket', 'AP_AuthTicket', 'AP_SessionEpoch'];
export const turtleLobbyVariables = ['AP_LobbyRequest', 'AP_BgmState', 'AP_TokA', 'AP_TokB', 'AP_TokExp', 'AP_AuthSlot'];
export const turtlePlayerVariables = [...duelVariables, ...turtleLobbyVariables];

export const turtleRoomGraphNames = {
  lobby: 'AP_GameLobby',
  room: 'AP_EightRoom',
  roomFight: 'AP_EightFight',
};

export const turtleGraphNames = {
  ...turtleRoomGraphNames,
  duel: 'AP_Duel',
  duelFight: 'AP_DuelBattle',
};

const lobbySignals = {
  AP_GameChooseMode: [
    { name: 'mode', type: 'integer' },
    { name: 'fill', type: 'boolean' },
    { name: 'requestId', type: 'integer' },
  ],
  AP_GameLobby: [
    'mode', 'present', 'waiting', 'requested', 'reason', 'requestId', 'entry',
    'duelReason', 'roomReason', 'lastChoice',
  ].map(name => ({ name, type: 'integer' })),
  AP_AudioBgm: [
    { name: 'enabled', type: 'boolean' },
  ],
  AP_StageExit: [],
  AP_SessionToken: [
    { name: 'tokA', type: 'integer' },
    { name: 'tokB', type: 'integer' },
    { name: 'epoch', type: 'integer' },
  ],
  AP_AuthAction: [
    { name: 'tokA', type: 'integer' },
    { name: 'tokB', type: 'integer' },
    { name: 'epoch', type: 'integer' },
    { name: 'kind', type: 'integer' },
    { name: 'p1', type: 'integer' },
    { name: 'p2', type: 'integer' },
    { name: 'p3', type: 'integer' },
    { name: 'p4', type: 'integer' },
    { name: 'p5', type: 'integer' },
    { name: 'p6', type: 'integer' },
    { name: 'p7', type: 'integer' },
  ],
};

const normalizedDuelSignals = Object.fromEntries(
  Object.entries(duelSignals).map(([name, fields]) => [
    name,
    fields.map(([parameter, type]) => ({ name: parameter, type })),
  ]),
);

export const turtleRoomAndLobbySignals = {
  ...lobbySignals,
  ...roomSignals,
};

export const turtleSignals = {
  ...turtleRoomAndLobbySignals,
  ...normalizedDuelSignals,
};

export const turtleServerAuthorityCapabilities = {
  authoritativeGraphs: Object.values(turtleGraphNames),
  modes: {
    arena: {
      modeId: 1,
      authority: 'local_arena_ghost_pool',
      description: 'Single-player 10-win Arena runs locally on autopets.turtle.run + Ghost Pool.',
    },
    duel: {
      modeId: 2,
      authority: 'server_node_graph',
      graphs: ['AP_GameLobby', 'AP_Duel', 'AP_DuelBattle'],
      description: '2-player real-time Friend 1v1 hosted by native Miliastra server node graphs.',
    },
    room: {
      modeId: 8,
      authority: 'server_node_graph',
      graphs: ['AP_GameLobby', 'AP_EightRoom', 'AP_EightFight'],
      description: '8-seat Battle Royale hosted by native Miliastra server node graphs with explicit starter bot-fill confirmation.',
    },
  },
  platformLimits: {
    maxNodesPerGraph: 3000,
    maxListLength: 100,
    maxGilBytes: 4 * 1024 * 1024,
  },
  authoritativeResponsibilities: [
    'lobby_presence_and_loading_sync',
    'in_level_starter_election',
    'explicit_bot_fill_confirmation',
    'private_per_seat_shop_isolation',
    'anti_replay_round_sequence_token_validation',
    'turn_timer_and_ready_locking',
    'duel_and_eight_seat_pairing_with_byes',
    'lives_elimination_ranking_and_winner_adjudication',
    'disconnect_grace_and_reconnect_snapshot_restore',
  ],
  catalogBoundary: {
    serverCoreProfile: 'release',
    serverCoreCounts: { tiers: 6, pets: 18, foods: 12, tokens: 5 },
    turtleClientCounts: { tiers: 6, regularPets: 60, rarePets: 1, tokens: 7, foods: 27, perks: 11, total: 106 },
    reason: 'Miliastra server node graphs enforce hard 3,000-node and 100-list-element limits; '
      + 'inlining all 106 Turtle Pack rules and abilities inside a single server graph exceeds platform limits. '
      + 'Server graphs host the full authoritative multiplayer lifecycle and 6-tier core combat/shop tables, '
      + 'while turtle_online_bridge.lua provides deterministic 1..106 wire codecs and strict replay outcome '
      + 'verification (rejecting any mismatched receipt with replay_mismatch).',
  },
};

function deduplicateTypeImports(code) {
  let seen = false;
  return code.replace(/\r\n/g, '\n').replace(
    /^import type \{ ServerExecutionFlowFunctionsByMode \} from 'genshin-ts\/definitions\/nodes';\n/gm,
    match => (seen ? '' : ((seen = true), match)),
  );
}

function selectSource(source, enabled, marker = 'internal') {
  return enabled ? source : source.replace(
    new RegExp(`^[ \\t]*(?:--|//) @${marker} begin\\r?\\n[\\s\\S]*?^[ \\t]*(?:--|//) @${marker} end\\r?\\n`, 'gm'),
    '',
  );
}

function gated(source, anchors, mode) {
  const gate = `if (f.getCustomVariable(f.getSelfEntity(), 'AP_GameMode').asType('int') !== ${mode}n) return;`;
  for (const anchor of anchors) {
    assert.equal(source.split(anchor).length, 2, `Expected one authority callback to gate: ${anchor}`);
    source = source.replace(anchor, `${anchor}\n  ${gate}`);
  }
  return source;
}

function extendTurtleLobbyWithBgm(source, includeDuel = true) {
  const enumAnchor = "import { GameplayMode } from 'genshin-ts/definitions/enum';";
  const sigAnchor = "const lobbyView = defineSignal('client:AP_GameLobby', [";
  const varsAnchor = "variables: { starter: list('entity', []), logged: false },";
  const afterStatusReply = '    // Turtle starts default BGM for authenticated status queries here.';
  const normalized = source.replace(/\r\n/g, '\n').trimEnd();
  assert.equal(normalized.split(enumAnchor).length, 2, 'Expected enum import anchor for Turtle lobby extension');
  assert.equal(normalized.split(sigAnchor).length, 2, 'Expected lobbyView anchor for Turtle BGM extension');
  assert.equal(normalized.split(varsAnchor).length, 2, 'Expected variables anchor for Turtle lobby extension');
  assert.equal(normalized.split(afterStatusReply).length, 2, 'Expected status reply anchor for Turtle BGM extension');
  assert.ok(normalized.endsWith('});'), 'Expected lobby graph to end with });');

  let out = normalized.replace(
    enumAnchor,
    "import { GameplayMode, SettlementStatus } from 'genshin-ts/definitions/enum';\n"
      + "import type { PlayerEntity } from 'genshin-ts/definitions/entity_helpers';",
  );
  out = out.replace(
    varsAnchor,
    "variables: { starter: list('entity', []), logged: false, nextSlot: 0n },",
  );
  out = out.replace(
    sigAnchor,
    "const audioBgm = defineSignal('AP_AudioBgm', [\n  ['enabled', 'bool'],\n] as const);\n"
      + "const stageExit = defineSignal('AP_StageExit', [] as const);\n"
      + "const sessionToken = defineSignal('client:AP_SessionToken', [\n"
      + "  ['player', 'entity'], ['tokA', 'int'], ['tokB', 'int'], ['epoch', 'int'],\n"
      + "] as const);\n"
      + "const authAction = defineSignal('AP_AuthAction', [\n"
      + "  ['tokA', 'int'], ['tokB', 'int'], ['epoch', 'int'], ['kind', 'int'],\n"
      + "  ['p1', 'int'], ['p2', 'int'], ['p3', 'int'], ['p4', 'int'], ['p5', 'int'], ['p6', 'int'], ['p7', 'int'],\n"
      + "] as const);\n"
      + (includeDuel
        ? "const duelReqFwd = defineSignal('AP_DuelRequest', [\n"
          + "  ['action', 'int'], ['round', 'int'], ['sequence', 'int'], ['token', 'int'],\n"
          + "  ['from', 'int'], ['to', 'int'], ['flag', 'int'],\n"
          + "] as const);\n"
        : '')
      + "const roomReqFwd = defineSignal('AP_RoomRequest', [\n"
      + "  ['action', 'int'], ['round', 'int'], ['sequence', 'int'], ['from', 'int'],\n"
      + "  ['to', 'int'], ['flag', 'int'], ['token', 'int'],\n"
      + "] as const);\n"
      + sigAnchor,
  );
  out = out.replace(
    afterStatusReply,
    `    if (f.getCustomVariable(actor, 'AP_BgmState').asType('int') === 0n) {
      const player = actor as unknown as PlayerEntity;
      f.modifyPlayerBackgroundMusic(player, 10006n, 0, 86, 70n, true, 0, 1, true);
      f.startPausePlayerBackgroundMusic(player, true);
      f.setCustomVariable(actor, 'AP_BgmState', 1n, false);
    }`,
  );
  out = out.slice(0, -3) + `}).on('whenEntityIsCreated', (evt, f) => {
  const stage = evt.eventSourceEntity;
  const epoch = f.getRandomInteger(1n, 2147483646n);
  const ticket = f.getRandomInteger(1000n, 8000000n);
  f.setCustomVariable(stage, 'AP_SessionEpoch', epoch, false);
  f.setCustomVariable(stage, 'AP_AuthTicket', ticket, false);
  f.startTimer(stage, 'AP_BGM_BOOT', false, [2, 5, 10]);
  f.startTimer(stage, 'AP_AUTH_PULSE', true, [3]);
  f.printString('AUTO_PETS_BGM boot_timer');
}).on('whenTimerIsTriggered', (evt, f) => {
  if (evt.timerName !== 'AP_BGM_BOOT' && evt.timerName !== 'AP_AUTH_PULSE') return;
  const stage = f.getSelfEntity();
  const now = f.queryGameTimeElapsed();
  let epoch = f.getCustomVariable(stage, 'AP_SessionEpoch').asType('int');
  if (epoch <= 0n) {
    epoch = f.getRandomInteger(1n, 2147483646n);
    f.setCustomVariable(stage, 'AP_SessionEpoch', epoch, false);
  }
  let ticket = f.getCustomVariable(stage, 'AP_AuthTicket').asType('int');
  if (ticket < 1000n) {
    ticket = f.getRandomInteger(1000n, 8000000n);
    f.setCustomVariable(stage, 'AP_AuthTicket', ticket, false);
  }
  let nextSlot = f.get('nextSlot');
  const players = f.getListOfPlayerEntitiesOnTheField();
  for (const player of players) {
    if (evt.timerName === 'AP_BGM_BOOT' && f.getCustomVariable(player, 'AP_BgmState').asType('int') === 0n) {
      f.modifyPlayerBackgroundMusic(player, 10006n, 0, 86, 70n, true, 0, 1, true);
      f.startPausePlayerBackgroundMusic(player, true);
      f.setCustomVariable(player, 'AP_BgmState', 1n, false);
      f.printString('AUTO_PETS_BGM started');
    }
    let slot = f.getCustomVariable(player, 'AP_AuthSlot').asType('int');
    if (slot <= 0n && nextSlot < 15n) {
      nextSlot += 1n;
      f.set('nextSlot', nextSlot);
      slot = nextSlot;
      f.setCustomVariable(player, 'AP_AuthSlot', slot, false);
    }
    if (slot > 0n) {
      let tokA = f.getCustomVariable(player, 'AP_TokA').asType('int');
      let tokB = f.getCustomVariable(player, 'AP_TokB').asType('int');
      let exp = f.getCustomVariable(player, 'AP_TokExp').asType('int');
      if (tokA <= 0n || tokB <= 0n || exp <= now) {
        tokA = f.getRandomInteger(1n, 2147483646n);
        tokB = f.getRandomInteger(1n, 2147483646n);
        exp = now + 3600n;
        f.setCustomVariable(player, 'AP_TokA', tokA, false);
        f.setCustomVariable(player, 'AP_TokB', tokB, false);
        f.setCustomVariable(player, 'AP_TokExp', exp, false);
        f.sendSignal(sessionToken, player, tokA, tokB, epoch);
      } else {
        f.sendSignal(sessionToken, player, tokA, tokB, epoch);
      }
    }
  }
}).onSignal(authAction, (event, f) => {
  const stage = f.getSelfEntity();
  const tokA = event.params.tokA;
  const tokB = event.params.tokB;
  const epoch = event.params.epoch;
  const sessionEpoch = f.getCustomVariable(stage, 'AP_SessionEpoch').asType('int');
  const authTicket = f.getCustomVariable(stage, 'AP_AuthTicket').asType('int');
  if (tokA <= 0n || tokB <= 0n || epoch <= 0n || sessionEpoch <= 0n || epoch !== sessionEpoch || authTicket < 1000n) {
    f.printString('AUTO_PETS_AUTH rejected_epoch');
    return;
  }
  const now = f.queryGameTimeElapsed();
  const players = f.getListOfPlayerEntitiesOnTheField();
  let actor = stage;
  let slot = 0n;
  let matched = false;
  for (const player of players) {
    const expectedA = f.getCustomVariable(player, 'AP_TokA').asType('int');
    const expectedB = f.getCustomVariable(player, 'AP_TokB').asType('int');
    const exp = f.getCustomVariable(player, 'AP_TokExp').asType('int');
    const pSlot = f.getCustomVariable(player, 'AP_AuthSlot').asType('int');
    if (expectedA === tokA && expectedB === tokB && now <= exp && pSlot > 0n && pSlot <= 15n) {
      actor = player as unknown as typeof actor;
      slot = pSlot;
      matched = true;
    }
  }
  if (!matched) {
    f.printString('AUTO_PETS_AUTH rejected_token');
    return;
  }
  const kind = event.params.kind;
  if (kind === 1n) {
    let modeCode = 15n;
    if (event.params.p1 === 0n || event.params.p1 === 2n || event.params.p1 === 8n) modeCode = event.params.p1;
    f.sendSignal(chooseMode, authTicket * 256n + slot * 16n + modeCode, event.params.p2 !== 0n, event.params.p3);
  } else if (kind === 2n) {
${includeDuel ? `    if (event.params.p1 < 0n || event.params.p7 < 0n || event.params.p7 > 3n) return;
    f.sendSignal(duelReqFwd, event.params.p1, event.params.p2, event.params.p3,
      event.params.p4, event.params.p5, event.params.p6, authTicket * 64n + slot * 4n + event.params.p7);` : '    return;'}
  } else if (kind === 3n) {
    if (event.params.p1 < 0n || event.params.p6 < 0n || event.params.p6 > 3n) return;
    f.sendSignal(roomReqFwd, event.params.p1, event.params.p2, event.params.p3,
      event.params.p4, event.params.p5, authTicket * 64n + slot * 4n + event.params.p6, event.params.p7);
  } else if (kind === 4n) {
    const player = actor as unknown as PlayerEntity;
    const bgmState = f.getCustomVariable(actor, 'AP_BgmState').asType('int');
    if (event.params.p1 !== 0n) {
      if (bgmState !== 1n) {
        f.modifyPlayerBackgroundMusic(player, 10006n, 0, 86, 70n, true, 0, 1, true);
        f.startPausePlayerBackgroundMusic(player, true);
        f.setCustomVariable(actor, 'AP_BgmState', 1n, false);
        f.printString('AUTO_PETS_BGM enabled');
      }
    } else {
      f.startPausePlayerBackgroundMusic(player, false);
      f.setCustomVariable(actor, 'AP_BgmState', 2n, false);
      f.printString('AUTO_PETS_BGM muted');
    }
  } else if (kind === 5n) {
    const present = f.getListLength(players);
    const platform = f.queryGameModeAndPlayerNumber();
    if (present > 1n || platform.playerCount > 1n) {
      f.printString('AUTO_PETS_EXIT blocked_multiplayer');
      return;
    }
    const player = actor as unknown as PlayerEntity;
    f.startPausePlayerBackgroundMusic(player, false);
    f.setPlayerSettlementSuccessStatus(player, SettlementStatus.Undefined);
    f.printString('AUTO_PETS_EXIT settle_stage');
    f.settleStage();
  }
}).onSignal(audioBgm, (event, f) => {
  const stage = f.getSelfEntity();
  const players = f.getListOfPlayerEntitiesOnTheField();
  const present = f.getListLength(players);
  const platform = f.queryGameModeAndPlayerNumber();
  let actor = event.signalSourceEntity;
  let authenticated = false;
  for (const player of players) {
    if (f.equal(player, actor)) authenticated = true;
  }
  if (!authenticated && present === 1n && platform.playerCount === 1n
    && f.enumerationsEqual(platform.playMode, GameplayMode.Play)
    && f.equal(event.signalSourceEntity, stage) && f.equal(event.eventSourceEntity, stage)) {
    actor = f.getCorrespondingValueFromList(players, 0n);
    authenticated = true;
  }
  if (!authenticated) {
    f.printString('AUTO_PETS_BGM rejected_source');
    return;
  }
  const player = actor as unknown as PlayerEntity;
  const bgmState = f.getCustomVariable(actor, 'AP_BgmState').asType('int');
  if (event.params.enabled) {
    if (bgmState !== 1n) {
      f.modifyPlayerBackgroundMusic(player, 10006n, 0, 86, 70n, true, 0, 1, true);
      f.startPausePlayerBackgroundMusic(player, true);
      f.setCustomVariable(actor, 'AP_BgmState', 1n, false);
      f.printString('AUTO_PETS_BGM enabled');
    }
  } else {
    f.startPausePlayerBackgroundMusic(player, false);
    f.setCustomVariable(actor, 'AP_BgmState', 2n, false);
    f.printString('AUTO_PETS_BGM muted');
  }
}).onSignal(stageExit, (event, f) => {
  const stage = f.getSelfEntity();
  const players = f.getListOfPlayerEntitiesOnTheField();
  const present = f.getListLength(players);
  const platform = f.queryGameModeAndPlayerNumber();
  if (present > 1n || platform.playerCount > 1n) {
    f.printString('AUTO_PETS_EXIT blocked_multiplayer');
    return;
  }
  let actor = event.signalSourceEntity;
  let authenticated = false;
  for (const player of players) {
    if (f.equal(player, actor)) authenticated = true;
  }
  if (!authenticated && present === 1n && platform.playerCount === 1n
    && f.enumerationsEqual(platform.playMode, GameplayMode.Play)
    && f.equal(event.signalSourceEntity, stage) && f.equal(event.eventSourceEntity, stage)) {
    actor = f.getCorrespondingValueFromList(players, 0n);
    authenticated = true;
  }
  if (!authenticated) {
    f.printString('AUTO_PETS_EXIT rejected_source');
    return;
  }
  const player = actor as unknown as PlayerEntity;
  f.startPausePlayerBackgroundMusic(player, false);
  f.setPlayerSettlementSuccessStatus(player, SettlementStatus.Undefined);
  f.printString('AUTO_PETS_EXIT settle_stage');
  f.settleStage();
});\n`;
  return out;
}

export function turtleOnlineGraphs(lua53, lua54, parse, ids, {
  includeDuel = true,
  catalogProfile = 'release',
  seed = 1n,
  cadence = 1,
  wait,
} = {}) {
  assert.ok(catalogProfile === 'compatibility' || catalogProfile === 'release', 'Invalid server catalog profile');
  assert.ok(ids && ids.lobby && ids.room && ids.roomFight, 'Missing required lobby/room graph IDs');
  if (includeDuel) {
    assert.ok(ids.duel && ids.duelFight, 'Missing required duel/duelFight graph IDs when includeDuel is true');
  }

  const shop = nativeShop(lua53, lua54, catalogProfile);
  const room = nativeRoom(lua53, lua54, parse, ids.room, ids.roomFight, seed, cadence, wait, catalogProfile);
  const roomSource = gated(room.roomSource, [
    ".on('whenTimerIsTriggered', (event, f) => {",
    '.onSignal(roomRequest, (event, f) => {',
  ], 8);
  const lobbySource = extendTurtleLobbyWithBgm(
    selectSource(read('./game_lobby.ts'), includeDuel)
      .replace('id: 1073741825,', `id: ${ids.lobby},`),
    includeDuel,
  );
  assert.ok(lobbySource.includes(`id: ${ids.lobby},`), 'Failed to bind lobby graph ID');

  const graphs = [
    { key: 'lobby', name: turtleGraphNames.lobby, graphId: ids.lobby, code: deduplicateTypeImports(lobbySource) },
    { key: 'room', name: turtleGraphNames.room, graphId: ids.room, code: deduplicateTypeImports(roomSource) },
    { key: 'roomFight', name: turtleGraphNames.roomFight, graphId: ids.roomFight, code: deduplicateTypeImports(room.fightSource) },
  ];

  const signalLinks = [
    ['lobby', 'AP_GameChooseMode', 'monitor'],
    ['lobby', 'AP_AudioBgm', 'monitor'],
    ['lobby', 'AP_StageExit', 'monitor'],
    ['lobby', 'AP_AuthAction', 'monitor'],
    ['room', 'AP_RoomRequest', 'monitor'],
    ['room', 'AP_RoomFightWork', 'send'],
    ['roomFight', 'AP_RoomFightWork', 'monitor'],
    ['room', 'AP_RoomFightDone', 'monitor'],
    ['roomFight', 'AP_RoomFightDone', 'send'],
  ];

  if (includeDuel) {
    const battle = nativeBattle(lua53, lua54, parse, catalogProfile);
    const [duelRaw, duelFight] = duelGraphs(
      shop, battle, ids.duel, ids.duelFight, room.settings.STARTING_LIVES, catalogProfile === 'release',
    );
    const duelSource = gated(duelRaw, [
      ".on('whenTimerIsTriggered', (event, f) => {",
      '.onSignal(request, (event, f) => {',
    ], 2);
    graphs.push(
      { key: 'duel', name: turtleGraphNames.duel, graphId: ids.duel, code: deduplicateTypeImports(duelSource) },
      { key: 'duelFight', name: turtleGraphNames.duelFight, graphId: ids.duelFight, code: deduplicateTypeImports(duelFight) },
    );
    signalLinks.push(
      ['duel', 'AP_DuelRequest', 'monitor'],
      ['duel', 'AP_DuelFightStart', 'send'],
      ['duelFight', 'AP_DuelFightStart', 'monitor'],
    );
  }

  return {
    stageVariables: [...turtleStageVariables],
    playerVariables: includeDuel ? [...turtlePlayerVariables] : [...turtleLobbyVariables],
    signals: includeDuel ? { ...turtleSignals } : { ...turtleRoomAndLobbySignals },
    graphNames: includeDuel ? { ...turtleGraphNames } : { ...turtleRoomGraphNames },
    graphs,
    signalLinks,
    roomSettings: room.settings,
    shopRules: shop.rules,
    shopLevelThresholds: shop.levelThresholds,
    shopCatalog: room.shopCatalog,
    capabilities: turtleServerAuthorityCapabilities,
  };
}
