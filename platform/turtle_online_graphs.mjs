import assert from 'node:assert/strict';
import fs from 'node:fs';
import { duelGraphs, duelLifecycleSignals, duelSignals, duelVariables } from './m2-duel-native.mjs';
import { nativeBattle } from './m3-battle-opening.mjs';
import { nativeRoom, roomSignals } from './m3-room-native.mjs';
import { nativeShop } from './versus-shop.mjs';

const read = name => fs.readFileSync(new URL(name, import.meta.url), 'utf8');

export const turtleStageVariables = ['AP_GameMode', 'AP_RoomTicket', 'AP_AuthTicket', 'AP_SessionEpoch',
  'AP_MatchId', 'AP_MatchPhase', 'AP_MatchDeadline', 'AP_MatchResult', 'AP_MatchRemaining', 'AP_RoomDropped'];
export const turtleLobbyVariables = ['AP_LobbyRequest', 'AP_BgmState', 'AP_TokA', 'AP_TokB', 'AP_TokExp', 'AP_AuthSlot',
  'AP_MatchSeat', 'AP_LeftMatch', 'AP_RoomSeatFlag'];
export const turtlePlayerVariables = [...duelVariables, ...turtleLobbyVariables];

export const turtleRoomGraphNames = {
  lobby: 'AP_GameLobby',
  room: 'AP_EightRoom',
  roomFight: 'AP_EightFight',
  roomBot: 'AP_EightBot',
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
    { name: 'matchId', type: 'integer' },
  ],
  AP_MatchUpdate: ['matchId', 'phase', 'ticket'].map(name => ({ name, type: 'integer' })),
  AP_RoomFightReset: ['matchId', 'ticket'].map(name => ({ name, type: 'integer' })),
  AP_RoomBotPlan: [
    ...['ticket', 'round', 'seat', 'attempt'].map(name => ({ name, type: 'integer' })),
    { name: 'stock', type: 'integerList' },
  ],
  AP_GameLobby: [
    'mode', 'present', 'waiting', 'requested', 'reason', 'requestId', 'entry',
    'duelReason', 'roomReason', 'lastChoice', 'matchId', 'matchPhase', 'participant',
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
  Object.entries({ ...duelSignals, ...duelLifecycleSignals }).map(([name, fields]) => [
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
      graphs: ['AP_GameLobby', 'AP_EightRoom', 'AP_EightFight', 'AP_EightBot'],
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

function extendTurtleLobbyWithBgm(source, includeDuel, buildStartupLog) {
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
    "variables: { starter: list('entity', []), logged: false, nextSlot: 0n, stageExitRequester: list('entity', []), stageExitAttempted: false },",
  );
  out = out.replace(
    sigAnchor,
    `function gstsServerSettleStageExit(f: LobbyTraceFlow, actor: EntityValue): void {
  f.set('stageExitRequester', f.emptyList('entity'));
  const player = actor as unknown as PlayerEntity;
  f.startPausePlayerBackgroundMusic(player, false);
  f.setPlayerSettlementSuccessStatus(player, SettlementStatus.Undefined);
  f.printString('AUTO_PETS_EXIT settle_stage');
  // Settlement has no result callback here. Guard the attempt before calling the platform.
  f.set('stageExitAttempted', true);
  f.settleStage();
}

function gstsServerRequestStageExit(f: LobbyTraceFlow, actor: EntityValue): void {
  const exitRequester = f.get('stageExitRequester') as unknown as EntityValue[];
  if (!f.get('stageExitAttempted') && f.getListLength(exitRequester) === 0n) {
    const stage = f.getSelfEntity();
    if (f.getCustomVariable(stage, 'AP_MatchRemaining').asType('int') > 1n) {
      f.printString('AUTO_PETS_EXIT blocked_multiplayer');
    } else if (f.getCustomVariable(stage, 'AP_MatchPhase').asType('int') === 0n) {
      gstsServerSettleStageExit(f, actor);
    } else {
      f.set('stageExitRequester', f.assemblyList([actor], 'entity'));
      f.setCustomVariable(stage, 'AP_MatchPhase', 3n, false);
      if (f.getCustomVariable(stage, 'AP_GameMode').asType('int') === 8n) {
        f.setCustomVariable(stage, 'AP_RoomTicket', 0n, false);
      }
    }
  }
}

`
      + "const audioBgm = defineSignal('AP_AudioBgm', [\n  ['enabled', 'bool'],\n] as const);\n"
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
  ${buildStartupLog ? `f.printString(${JSON.stringify(buildStartupLog)});` : ''}
  const epoch = f.getRandomInteger(1n, 2147483646n);
  const ticket = f.getRandomInteger(1000n, 8000000n);
  f.setCustomVariable(stage, 'AP_SessionEpoch', epoch, false);
  f.setCustomVariable(stage, 'AP_AuthTicket', ticket, false);
  f.startTimer(stage, 'AP_BGM_BOOT', false, [2, 5, 10]);
  f.startTimer(stage, 'AP_AUTH_PULSE', true, [3]);
  f.printString('AUTO_PETS_BGM boot_timer');
}).on('whenTimerIsTriggered', (evt, f) => {
  if (evt.timerName === 'AP_MATCH_START' || evt.timerName === 'AP_AUTH_PULSE') {
    const stage = f.getSelfEntity();
    if (f.getCustomVariable(stage, 'AP_MatchPhase').asType('int') === 1n
        && f.queryGameTimeElapsed() >= f.getCustomVariable(stage, 'AP_MatchDeadline').asType('int')) {
      f.setCustomVariable(stage, 'AP_MatchResult', 8n, false);
      f.setCustomVariable(stage, 'AP_MatchPhase', 3n, false);
    }
    if (evt.timerName === 'AP_MATCH_START') return;
  }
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
        f.printString('AUTO_PETS_AUTH SERVER_TOKEN_ISSUED');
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
    if (event.params.p1 === 0n || event.params.p1 === 2n || event.params.p1 === 3n
        || event.params.p1 === 4n || event.params.p1 === 5n || event.params.p1 === 6n || event.params.p1 === 8n) modeCode = event.params.p1;
    f.sendSignal(chooseMode, authTicket * 256n + slot * 16n + modeCode, event.params.p2 !== 0n, event.params.p3, event.params.p4);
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
    gstsServerRequestStageExit(f, actor);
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
  gstsServerRequestStageExit(f, actor);
});\n`;
  return out;
}

// Extend the retained legacy lobby without changing its standalone wire contract.
function lobbyWithMatch(source, includeDuel) {
  let out = source.replace("['requestId', 'int'],\n] as const);",
    "['requestId', 'int'], ['matchId', 'int'],\n] as const);")
    .replace("['lastChoice', 'int'],", "['lastChoice', 'int'], ['matchId', 'int'], ['matchPhase', 'int'], ['participant', 'int'],")
    .replace("const lobbyView = defineSignal", `const matchUpdate = defineSignal('AP_MatchUpdate', [
  ['matchId', 'int'], ['phase', 'int'], ['ticket', 'int'],
] as const);
const lobbyView = defineSignal`)
    .replace("  let lastChoice = ", `  let matchId = f.getCustomVariable(stage, 'AP_MatchId').asType('int');
  let matchPhase = f.getCustomVariable(stage, 'AP_MatchPhase').asType('int');
  let participant = 0n;
  if (mode !== 0n) {
    if (f.getCustomVariable(actor, 'AP_LeftMatch').asType('int') === matchId) participant = 2n;
    else if (matchPhase === 1n || f.getCustomVariable(actor, 'AP_MatchSeat').asType('int') === matchId) {
      participant = 1n;
      if (mode === 8n && matchPhase !== 1n) {
        const flag = f.getCustomVariable(actor, 'AP_RoomSeatFlag').asType('int');
        const dropped = f.getCustomVariable(stage, 'AP_RoomDropped').asType('int');
        if (f.bitwiseAnd(dropped, flag) !== 0n) participant = 2n;
      }
    }
  }
  let lastChoice = `)
    .replace("    mayStart = hasStarter &&", `    if (mode !== 0n && hasStarter && f.getCustomVariable(player, 'AP_LeftMatch').asType('int') === matchId) hasStarter = false;
    if (mode === 8n && hasStarter) {
      const flag = f.getCustomVariable(player, 'AP_RoomSeatFlag').asType('int');
      if (f.bitwiseAnd(f.getCustomVariable(stage, 'AP_RoomDropped').asType('int'), flag) !== 0n) hasStarter = false;
    }
    mayStart = hasStarter &&`)
    .replace("  if (mode === 0n && requested === 0n && !hasStarter) {",
      "  if ((mode === 0n || participant === 1n) && requested === 0n && !hasStarter) {")
    .replace("  if (mode !== 0n) {\n    duelReason = 4n;", `  const otherRoomPlayers = mode === 8n && f.getCustomVariable(stage, 'AP_MatchRemaining').asType('int') > 1n;
  if (mode !== 0n && (participant !== 1n || matchPhase !== 2n || otherRoomPlayers)) {
    duelReason = 4n;`)
    .replace(`    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, 0n,
      requestId, entry, duelReason, roomReason, lastChoice);`, `    const result = f.getCustomVariable(stage, 'AP_MatchResult').asType('int');
    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, result,
      requestId, entry, duelReason, roomReason, lastChoice, matchId, matchPhase, participant);`)
    .replace("  if (reason !== 0n) {", `  if (requestId === lastChoice && (requested >= 3n && requested <= 6n) && reason !== 7n) {
    reason = 9n;
    if (event.params.matchId === matchId && participant === 1n) {
      if (requested === 3n && matchPhase === 1n && mayStart) {
        reason = 0n;
        matchPhase = 3n;
        f.setCustomVariable(stage, 'AP_MatchPhase', matchPhase, false);
      } else if (requested >= 4n && matchPhase === 2n) {
        if (requested === 4n) reason = 0n;
        if (requested === 5n) reason = duelReason;
        if (requested === 6n) {
          reason = roomReason;
          if (roomReason === 3n && event.params.fill) reason = 0n;
        }
        if (reason === 0n) {
          participant = 2n;
          f.setCustomVariable(actor, 'AP_LeftMatch', matchId, false);
          if (mode === 8n) {
            const flag = f.getCustomVariable(actor, 'AP_RoomSeatFlag').asType('int');
            const dropped = f.getCustomVariable(stage, 'AP_RoomDropped').asType('int');
            f.setCustomVariable(stage, 'AP_RoomDropped', f.bitwiseOr(dropped, flag), false);
            const remaining = f.getCustomVariable(stage, 'AP_MatchRemaining').asType('int') - 1n;
            f.setCustomVariable(stage, 'AP_MatchRemaining', remaining, false);
            if (remaining <= 0n) {
              matchPhase = 3n;
              f.setCustomVariable(stage, 'AP_MatchPhase', matchPhase, false);
              f.setCustomVariable(stage, 'AP_RoomTicket', 0n, false);
            }
          }
        }
      }
    }
    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, reason,
      requestId, entry, duelReason, roomReason, lastChoice, matchId, matchPhase, participant);
    return;
  }
  if ((requested === 2n || requested === 8n) && reason !== 7n) {
    if (event.params.matchId !== matchId) reason = 9n;
    else if (mode !== 0n) reason = 4n;
    else if (matchId >= 32767n) reason = 9n;
  }
  if (reason !== 0n) {`)
    .replace("      requestId, entry, duelReason, roomReason, lastChoice);\n    // @turtle-lobby-trace begin", "      requestId, entry, duelReason, roomReason, lastChoice, matchId, matchPhase, participant);\n    // @turtle-lobby-trace begin")
    .replace("  f.setCustomVariable(stage, 'AP_GameMode', requested, false);", `  matchId += 1n;
  matchPhase = 1n;
  f.setCustomVariable(stage, 'AP_MatchId', matchId, false);
  f.setCustomVariable(stage, 'AP_MatchPhase', matchPhase, false);
  f.setCustomVariable(stage, 'AP_MatchDeadline', f.queryGameTimeElapsed() + 15n, false);
  f.setCustomVariable(stage, 'AP_MatchResult', 0n, false);
  f.setCustomVariable(stage, 'AP_RoomDropped', 0n, false);
  f.setCustomVariable(stage, 'AP_GameMode', requested, false);
  f.startTimer(stage, 'AP_MATCH_START', false, [15]);
  f.printString('AUTO_PETS_MATCH phase=starting matchId=');
  f.printString(f.dataTypeConversion(matchId, 'str'));`)
    .replace("      replyId, entry, 4n, 4n, playerChoice);\n    // @turtle-lobby-trace begin", "      replyId, entry, 4n, 4n, playerChoice, matchId, matchPhase, 1n);\n    // @turtle-lobby-trace begin");
  if (!includeDuel) {
    const statusAnchor = "  if (!f.get('logged')) {";
    assert.equal(out.split(statusAnchor).length, 2, 'Expected lobby availability anchor');
    // Keep the lifecycle wire's existing unavailable code for clients.
    out = out.replace(statusAnchor, `  duelReason = 4n;\n${statusAnchor}`);
  }
  return out.trimEnd().slice(0, -3) + `}).onSignal(matchUpdate, (event, f) => {
  const stage = f.getSelfEntity();
  const matchId = f.getCustomVariable(stage, 'AP_MatchId').asType('int');
  const phase = f.getCustomVariable(stage, 'AP_MatchPhase').asType('int');
  const ticket = f.getCustomVariable(stage, 'AP_AuthTicket').asType('int');
  if (phase === 0n || ticket < 1000n || ticket !== event.params.ticket
      || matchId !== event.params.matchId || !f.equal(event.signalSourceEntity, stage)
      || !f.equal(event.eventSourceEntity, stage)) return;
  if (event.params.phase === 2n && phase === 1n) {
    if (f.queryGameTimeElapsed() >= f.getCustomVariable(stage, 'AP_MatchDeadline').asType('int')) {
      f.setCustomVariable(stage, 'AP_MatchResult', 8n, false);
      f.setCustomVariable(stage, 'AP_MatchPhase', 3n, false);
    } else {
      f.setCustomVariable(stage, 'AP_MatchPhase', 2n, false);
      f.printString('AUTO_PETS_MATCH phase=running matchId=');
      f.printString(f.dataTypeConversion(matchId, 'str'));
    }
    f.stopTimer(stage, 'AP_MATCH_START');
  } else if (event.params.phase === 0n) {
    if (phase === 1n) f.setCustomVariable(stage, 'AP_MatchResult', 8n, false);
    f.stopTimer(stage, 'AP_MATCH_START');
    f.setCustomVariable(stage, 'AP_MatchDeadline', 0n, false);
    f.setCustomVariable(stage, 'AP_MatchRemaining', 0n, false);
    f.setCustomVariable(stage, 'AP_MatchPhase', 0n, false);
    f.setCustomVariable(stage, 'AP_GameMode', 0n, false);
    f.set('starter', f.emptyList('entity'));
    f.printString('AUTO_PETS_MATCH phase=idle matchId=');
    f.printString(f.dataTypeConversion(matchId, 'str'));

    const exitRequester = f.get('stageExitRequester');
    if (f.getListLength(exitRequester) > 0n) {
      const players = f.getListOfPlayerEntitiesOnTheField();
      const platform = f.queryGameModeAndPlayerNumber();
      if (f.getListLength(players) === 1n && platform.playerCount <= 1n) {
        const actor = f.getCorrespondingValueFromList(players, 0n);
        if (f.equal(actor, f.getCorrespondingValueFromList(exitRequester, 0n))) {
          gstsServerSettleStageExit(f, actor);
          return;
        }
      }
      f.set('stageExitRequester', f.emptyList('entity'));
    }
  }
});
`;
}

export function turtleOnlineGraphs(lua53, lua54, parse, ids, {
  includeDuel = true,
  catalogProfile = 'release',
  seed = 1n,
  cadence = 1,
  wait,
  buildStartupLog,
} = {}) {
  assert.ok(catalogProfile === 'compatibility' || catalogProfile === 'release', 'Invalid server catalog profile');
  assert.ok(ids && ids.lobby && ids.room && ids.roomFight && ids.roomBot, 'Missing required lobby/room graph IDs');
  if (includeDuel) {
    assert.ok(ids.duel && ids.duelFight, 'Missing required duel/duelFight graph IDs when includeDuel is true');
  }

  const shop = nativeShop(lua53, lua54, catalogProfile);
  const room = nativeRoom(lua53, lua54, parse, ids.room, ids.roomFight, seed, cadence, wait, catalogProfile, ids.roomBot);
  const roomSource = gated(room.roomSource, [
    ".on('whenTimerIsTriggered', (event, f) => {",
    '.onSignal(roomRequest, (event, f) => {',
  ], 8);
  const lobbySource = extendTurtleLobbyWithBgm(
    lobbyWithMatch(selectSource(read('./game_lobby.ts'), includeDuel)
      .replace('id: 1073741825,', `id: ${ids.lobby},`), includeDuel),
    includeDuel, buildStartupLog,
  );
  assert.ok(lobbySource.includes(`id: ${ids.lobby},`), 'Failed to bind lobby graph ID');

  const graphs = [
    { key: 'lobby', name: turtleGraphNames.lobby, graphId: ids.lobby, code: deduplicateTypeImports(lobbySource) },
    { key: 'room', name: turtleGraphNames.room, graphId: ids.room, code: deduplicateTypeImports(roomSource) },
    { key: 'roomFight', name: turtleGraphNames.roomFight, graphId: ids.roomFight, code: deduplicateTypeImports(room.fightSource) },
    { key: 'roomBot', name: turtleGraphNames.roomBot, graphId: ids.roomBot, code: deduplicateTypeImports(room.botSource) },
  ];

  const signalLinks = [
    ['lobby', 'AP_GameChooseMode', 'monitor'],
    ['lobby', 'AP_AudioBgm', 'monitor'],
    ['lobby', 'AP_StageExit', 'monitor'],
    ['lobby', 'AP_AuthAction', 'monitor'],
    ['lobby', 'AP_MatchUpdate', 'monitor'],
    ['room', 'AP_MatchUpdate', 'send'],
    ['roomFight', 'AP_MatchUpdate', 'send'],
    ['room', 'AP_RoomFightReset', 'send'],
    ['roomFight', 'AP_RoomFightReset', 'monitor'],
    ['room', 'AP_RoomBotPlan', 'send'],
    ['roomBot', 'AP_RoomBotPlan', 'monitor'],
    ['roomBot', 'AP_RoomRequest', 'send'],
    ['room', 'AP_RoomRequest', 'monitor'],
    ['room', 'AP_RoomFightWork', 'send'],
    ['roomFight', 'AP_RoomFightWork', 'monitor'],
    ['room', 'AP_RoomFightDone', 'monitor'],
    ['roomFight', 'AP_RoomFightDone', 'send'],
  ];

  if (includeDuel) {
    const battle = nativeBattle(lua53, lua54, parse, catalogProfile);
    const [duelRaw, duelFight] = duelGraphs(
      shop, battle, ids.duel, ids.duelFight, room.settings.STARTING_LIVES, catalogProfile === 'release', true,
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
      ['duel', 'AP_MatchUpdate', 'send'],
      ['duel', 'AP_DuelFightReset', 'send'],
      ['duelFight', 'AP_DuelFightReset', 'monitor'],
      ['duelFight', 'AP_MatchUpdate', 'send'],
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
    capabilities: includeDuel ? turtleServerAuthorityCapabilities : {
      ...turtleServerAuthorityCapabilities,
      authoritativeGraphs: Object.values(turtleRoomGraphNames),
      modes: {
        arena: turtleServerAuthorityCapabilities.modes.arena,
        room: turtleServerAuthorityCapabilities.modes.room,
      },
    },
  };
}
