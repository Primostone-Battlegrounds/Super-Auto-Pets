import assert from 'node:assert/strict';
import fs from 'node:fs';
import { duelGraphs, duelLifecycleSignals, duelSignals, duelVariables } from './m2-duel-native.mjs';
import { nativeBattle } from './m3-battle-opening.mjs';
import { nativeShop } from './versus-shop.mjs';

const read = name => fs.readFileSync(new URL(name, import.meta.url), 'utf8');
export const achievementConfig = JSON.parse(read('./achievement-config.json'));

export const turtleSoloStageVariables = [];
export const turtleSoloPlayerVariables = ['AP_BgmState'];

export const turtleStageVariables = [
  'AP_GameMode', 'AP_AuthTicket', 'AP_SessionEpoch',
  'AP_MatchId', 'AP_MatchPhase', 'AP_MatchDeadline', 'AP_MatchResult', 'AP_MatchRemaining',
];
export const turtleLobbyVariables = [
  'AP_LobbyRequest', 'AP_BgmState', 'AP_TokA', 'AP_TokB', 'AP_TokExp', 'AP_AuthSlot',
  'AP_MatchSeat', 'AP_LeftMatch', 'AP_FriendReady',
];
export const turtlePlayerVariables = [...duelVariables, ...turtleLobbyVariables];

export const turtleSoloGraphNames = {
  lobby: 'AP_GameLobby',
};

export const turtleFriendGraphNames = {
  lobby: 'AP_GameLobby',
  duel: 'AP_Duel',
  duelFight: 'AP_DuelBattle',
};

// Public 8-player online matchmaking graphs (AP_EightRoom/AP_EightFight/AP_EightBot) are permanently cancelled and stripped.
export const turtleGraphNames = { ...turtleFriendGraphNames };

export const turtleSoloSignals = {
  AP_AudioBgm: [
    { name: 'enabled', type: 'boolean' },
    { name: 'trackId', type: 'integer' },
  ],
  AP_StageExit: [
    { name: 'outcomeCode', type: 'integer' },
    { name: 'qualified', type: 'boolean' },
    { name: 'wins', type: 'integer' },
    { name: 'rounds', type: 'integer' },
    { name: 'placement', type: 'integer' },
  ],
  AP_AchievementUnlock: [
    { name: 'slotIndex', type: 'integer' },
  ],
};

const friendLobbySignals = {
  AP_GameChooseMode: [
    { name: 'mode', type: 'integer' },
    { name: 'fill', type: 'boolean' },
    { name: 'requestId', type: 'integer' },
    { name: 'matchId', type: 'integer' },
  ],
  AP_MatchUpdate: ['matchId', 'phase', 'ticket'].map(name => ({ name, type: 'integer' })),
  AP_GameLobby: [
    'mode', 'present', 'waiting', 'requested', 'reason', 'requestId', 'entry',
    'duelReason', 'roomReason', 'lastChoice', 'matchId', 'matchPhase', 'participant',
  ].map(name => ({ name, type: 'integer' })),
  ...turtleSoloSignals,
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

export const turtleSignals = {
  ...friendLobbySignals,
  ...normalizedDuelSignals,
};

export const turtleServerAuthorityCapabilities = {
  authoritativeGraphs: Object.values(turtleFriendGraphNames),
  modes: {
    arena: {
      modeId: 1,
      authority: 'local_arena',
      description: 'Single-player 10-win Arena runs locally on full Turtle Pack catalog (autopets.turtle.run + Ghost Pool).',
    },
    solo_room: {
      modeId: 8,
      authority: 'local_solo_room',
      description: 'Local 1 human + 7 AI 8-seat Battle Royale runs locally on full Turtle Pack catalog (autopets.turtle.multiplayer + autopets.turtle.bot).',
    },
    friend_duel: {
      modeId: 2,
      authority: 'server_node_graph',
      graphs: ['AP_GameLobby', 'AP_Duel', 'AP_DuelBattle'],
      description: 'Optional 2-player real-time Friend 1v1 hosted by native Miliastra server node graphs, requiring explicit mode choice, 2 real confirmed identities, and both players ready.',
    },
  },
  platformLimits: {
    maxNodesPerGraph: 3000,
    maxListLength: 100,
    maxGilBytes: 5 * 1024 * 1024,
  },
  authoritativeResponsibilities: [
    'solo_stage_lifecycle_bgm_and_exit',
    'friend_duel_explicit_both_ready_handshake',
    'private_per_seat_duel_shop_isolation',
    'anti_replay_round_sequence_token_validation',
    'duel_turn_timer_and_ready_locking',
    'duel_lives_winner_adjudication_and_reconnect_restore',
  ],
  catalogBoundary: {
    serverCoreProfile: 'release',
    serverCoreCounts: { tiers: 6, pets: 18, foods: 12, tokens: 5 },
    turtleClientCounts: { tiers: 6, regularPets: 60, rarePets: 1, tokens: 7, foods: 27, perks: 11, total: 106 },
    reason: 'Both arena and solo_room run locally on the full 106-entry Turtle Pack catalog. '
      + 'Optional friend_duel server node graphs stay within Miliastra 3,000-node and 100-list-element limits '
      + 'using the 6-tier core server tables with deterministic client replay verification.',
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

function renderBgmBranches(enabledExpr, trackExpr, actorExpr, playerExpr, indent = '  ') {
  return `${indent}const bgmState = f.getCustomVariable(${actorExpr}, 'AP_BgmState').asType('int');\n`
    + `${indent}if (${enabledExpr}) {\n`
    + `${indent}  if (${trackExpr} === 1n) {\n`
    + `${indent}    if (bgmState !== 3n) {\n`
    + `${indent}      f.modifyPlayerBackgroundMusic(${playerExpr}, 10118n, 0, 87, 45n, true, 0, 1, true);\n`
    + `${indent}      f.startPausePlayerBackgroundMusic(${playerExpr}, true);\n`
    + `${indent}      f.setCustomVariable(${actorExpr}, 'AP_BgmState', 3n, false);\n`
    + `${indent}      f.printString('AUTO_PETS_BGM enabled');\n`
    + `${indent}    }\n`
    + `${indent}  } else if (${trackExpr} === 2n) {\n`
    + `${indent}    if (bgmState !== 4n) {\n`
    + `${indent}      f.modifyPlayerBackgroundMusic(${playerExpr}, 10152n, 0, 111, 45n, true, 0, 1, true);\n`
    + `${indent}      f.startPausePlayerBackgroundMusic(${playerExpr}, true);\n`
    + `${indent}      f.setCustomVariable(${actorExpr}, 'AP_BgmState', 4n, false);\n`
    + `${indent}      f.printString('AUTO_PETS_BGM enabled');\n`
    + `${indent}    }\n`
    + `${indent}  } else if (bgmState !== 1n) {\n`
    + `${indent}    f.modifyPlayerBackgroundMusic(${playerExpr}, 10006n, 0, 86, 45n, true, 0, 1, true);\n`
    + `${indent}    f.startPausePlayerBackgroundMusic(${playerExpr}, true);\n`
    + `${indent}    f.setCustomVariable(${actorExpr}, 'AP_BgmState', 1n, false);\n`
    + `${indent}    f.printString('AUTO_PETS_BGM enabled');\n`
    + `${indent}  }\n`
    + `${indent}} else {\n`
    + `${indent}  f.startPausePlayerBackgroundMusic(${playerExpr}, false);\n`
    + `${indent}  f.setCustomVariable(${actorExpr}, 'AP_BgmState', 2n, false);\n`
    + `${indent}  f.printString('AUTO_PETS_BGM muted');\n`
    + `${indent}}`;
}

function renderAchievementBranches(slotExpr, targetExpr, { enableAchievements, useAchievementBindings }, entryName, indent = '  ') {
  if (!enableAchievements) {
    // Keep the signal parameter wired without querying or changing any native serial.
    return `${indent}if (${slotExpr} > 0n) { f.printString('AUTO_PETS_ACH disabled_for_base_gil'); }`;
  }
  return achievementConfig.achievements.map((entry, idx) => {
    const serialArg = useAchievementBindings
      ? `achievementSerial(${JSON.stringify(entry.key)})`
      : `${entry.serial}n`;
    const kw = idx === 0 ? 'if' : 'else if';
    const unlockLog = `AUTO_PETS_ACH unlocked_${entry.key}`
      + (useAchievementBindings ? ` entry=${entryName} slot=${entry.slotIndex}` : '');
    return `${indent}${kw} (${slotExpr} === ${entry.slotIndex}n) {\n`
      + `${indent}  if (!f.queryIfAchievementIsCompleted(${targetExpr}, ${serialArg})) {\n`
      + `${indent}    f.setAchievementProgressTally(${targetExpr}, ${serialArg}, ${entry.threshold}n);\n`
      + `${indent}    f.printString('${unlockLog}');\n`
      + `${indent}  }\n`
      + `${indent}}`;
  }).join('\n');
}

function renderTieredExitBody(playerExpr, outcomeExpr, qualifiedExpr, winsExpr, roundsExpr, placementExpr, indent = '  ') {
  return `${indent}f.startPausePlayerBackgroundMusic(${playerExpr}, false);\n`
    + `${indent}if (${outcomeExpr} === 1n) {\n`
    + `${indent}  f.setPlayerEscapeValidity(${playerExpr}, true);\n`
    + `${indent}  f.setPlayerSettlementSuccessStatus(${playerExpr}, SettlementStatus.Victory);\n`
    + `${indent}} else if (${outcomeExpr} === 2n) {\n`
    + `${indent}  f.setPlayerEscapeValidity(${playerExpr}, true);\n`
    + `${indent}  f.setPlayerSettlementSuccessStatus(${playerExpr}, SettlementStatus.Defeat);\n`
    + `${indent}} else {\n`
    + `${indent}  f.setPlayerEscapeValidity(${playerExpr}, ${qualifiedExpr});\n`
    + `${indent}  f.setPlayerSettlementSuccessStatus(${playerExpr}, SettlementStatus.Undefined);\n`
    + `${indent}}\n`
    + `${indent}let safeWins = ${winsExpr};\n`
    + `${indent}if (safeWins < 0n) safeWins = 0n;\n`
    + `${indent}let safeRounds = ${roundsExpr};\n`
    + `${indent}if (safeRounds < 0n) safeRounds = 0n;\n`
    + `${indent}f.setPlayerSettlementScoreboardDataDisplay(${playerExpr}, 1n, '胜场', safeWins);\n`
    + `${indent}f.setPlayerSettlementScoreboardDataDisplay(${playerExpr}, 2n, '回合', safeRounds);\n`
    + `${indent}if (${placementExpr} >= 1n && ${placementExpr} <= 8n) {\n`
    + `${indent}  f.setPlayerSettlementScoreboardDataDisplay(${playerExpr}, 3n, '名次', ${placementExpr});\n`
    + `${indent}  f.setPlayerSettlementRankingValue(${playerExpr}, ${placementExpr});\n`
    + `${indent}} else {\n`
    + `${indent}  f.setPlayerSettlementRankingValue(${playerExpr}, safeWins);\n`
    + `${indent}}\n`
    + `${indent}f.printString('AUTO_PETS_EXIT settle_stage');\n`
    + `${indent}f.set('stageExitAttempted', true);\n`
    + `${indent}f.settleStage();`;
}

function buildSoloLifecycleGraph(lobbyId, buildStartupLog, achievementOptions) {
  return `/// <reference types="genshin-ts" />
import { defineSignal, g } from 'genshin-ts/runtime/core';
import { SettlementStatus } from 'genshin-ts/definitions/enum';
import type { PlayerEntity } from 'genshin-ts/definitions/entity_helpers';

const audioBgm = defineSignal('AP_AudioBgm', [
  ['enabled', 'bool'],
  ['trackId', 'int'],
] as const);
const stageExit = defineSignal('AP_StageExit', [
  ['outcomeCode', 'int'],
  ['qualified', 'bool'],
  ['wins', 'int'],
  ['rounds', 'int'],
  ['placement', 'int'],
] as const);
const achievementUnlock = defineSignal('AP_AchievementUnlock', [
  ['slotIndex', 'int'],
] as const);

g.server({
  id: ${lobbyId},
  name: '_GSTS_AP_GameLobby',
  variables: { stageExitAttempted: false },
}).on('whenEntityIsCreated', (evt, f) => {
  const stage = evt.eventSourceEntity;
  ${buildStartupLog ? `f.printString(${JSON.stringify(buildStartupLog)});` : ''}
  f.startTimer(stage, 'AP_BGM_BOOT', false, [2, 5, 10]);
  f.printString('AUTO_PETS_BGM boot_timer');
}).on('whenTimerIsTriggered', (evt, f) => {
  if (evt.timerName !== 'AP_BGM_BOOT') return;
  const players = f.getListOfPlayerEntitiesOnTheField();
  for (const player of players) {
    if (f.getCustomVariable(player, 'AP_BgmState').asType('int') === 0n) {
      f.modifyPlayerBackgroundMusic(player, 10006n, 0, 86, 45n, true, 0, 1, true);
      f.startPausePlayerBackgroundMusic(player, true);
      f.setCustomVariable(player, 'AP_BgmState', 1n, false);
      f.printString('AUTO_PETS_BGM started');
    }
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
  if (!authenticated && present === 1n && platform.playerCount <= 1n
    && f.equal(event.signalSourceEntity, stage) && f.equal(event.eventSourceEntity, stage)) {
    actor = f.getCorrespondingValueFromList(players, 0n);
    authenticated = true;
  }
  if (!authenticated) {
    f.printString('AUTO_PETS_BGM rejected_source');
    return;
  }
  const player = actor as unknown as PlayerEntity;
${renderBgmBranches('event.params.enabled', 'event.params.trackId', 'actor', 'player', '  ')}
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
  if (!authenticated && present === 1n && platform.playerCount <= 1n
    && f.equal(event.signalSourceEntity, stage) && f.equal(event.eventSourceEntity, stage)) {
    actor = f.getCorrespondingValueFromList(players, 0n);
    authenticated = true;
  }
  if (!authenticated) {
    f.printString('AUTO_PETS_EXIT rejected_source');
    return;
  }
  if (!f.get('stageExitAttempted')) {
    const player = actor as unknown as PlayerEntity;
${renderTieredExitBody(
  'player',
  'event.params.outcomeCode',
  'event.params.qualified',
  'event.params.wins',
  'event.params.rounds',
  'event.params.placement',
  '    ',
)}
  }
}).onSignal(achievementUnlock, (event, f) => {
  const stage = f.getSelfEntity();
  const players = f.getListOfPlayerEntitiesOnTheField();
  const present = f.getListLength(players);
  const platform = f.queryGameModeAndPlayerNumber();
  let actor = event.signalSourceEntity;
  let authenticated = false;
  for (const player of players) {
    if (f.equal(player, actor)) authenticated = true;
  }
  if (!authenticated && present === 1n && platform.playerCount <= 1n
    && f.equal(event.signalSourceEntity, stage) && f.equal(event.eventSourceEntity, stage)) {
    actor = f.getCorrespondingValueFromList(players, 0n);
    authenticated = true;
  }
  if (!authenticated) {
    f.printString('AUTO_PETS_ACH rejected_source');
    return;
  }
  const slot = event.params.slotIndex;
${renderAchievementBranches('slot', 'actor', achievementOptions, 'AP_AchievementUnlock', '  ')}
});
`;
}

function extendFriendLobbyWithBgm(source, buildStartupLog, achievementOptions) {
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
    "variables: { starter: list('entity', []), logged: false, nextSlot: 0n, stageExitRequester: list('entity', []), stageExitAttempted: false, exitOutcome: 0n, exitQualified: false, exitWins: 0n, exitRounds: 0n, exitPlacement: 0n },",
  );
  out = out.replace(
    sigAnchor,
    `function gstsServerSettleStageExit(
  f: LobbyTraceFlow,
  actor: EntityValue,
  outcomeCode: bigint,
  qualified: boolean,
  wins: bigint,
  rounds: bigint,
  placement: bigint,
): void {
  f.set('stageExitRequester', f.emptyList('entity'));
  const player = actor as unknown as PlayerEntity;
${renderTieredExitBody('player', 'outcomeCode', 'qualified', 'wins', 'rounds', 'placement', '  ')}
}

function gstsServerRequestStageExit(
  f: LobbyTraceFlow,
  actor: EntityValue,
  outcomeCode: bigint,
  qualified: boolean,
  wins: bigint,
  rounds: bigint,
  placement: bigint,
): void {
  const exitRequester = f.get('stageExitRequester') as unknown as EntityValue[];
  if (!f.get('stageExitAttempted') && f.getListLength(exitRequester) === 0n) {
    const stage = f.getSelfEntity();
    if (f.getCustomVariable(stage, 'AP_MatchRemaining').asType('int') > 1n) {
      f.printString('AUTO_PETS_EXIT blocked_multiplayer');
    } else if (f.getCustomVariable(stage, 'AP_MatchPhase').asType('int') === 0n) {
      gstsServerSettleStageExit(f, actor, outcomeCode, qualified, wins, rounds, placement);
    } else {
      f.set('exitOutcome', outcomeCode);
      f.set('exitQualified', qualified);
      f.set('exitWins', wins);
      f.set('exitRounds', rounds);
      f.set('exitPlacement', placement);
      f.set('stageExitRequester', f.assemblyList([actor], 'entity'));
      f.setCustomVariable(stage, 'AP_MatchPhase', 3n, false);
    }
  }
}

`
      + "const audioBgm = defineSignal('AP_AudioBgm', [\n  ['enabled', 'bool'], ['trackId', 'int'],\n] as const);\n"
      + "const stageExit = defineSignal('AP_StageExit', [\n"
      + "  ['outcomeCode', 'int'], ['qualified', 'bool'], ['wins', 'int'], ['rounds', 'int'], ['placement', 'int'],\n"
      + "] as const);\n"
      + "const achievementUnlock = defineSignal('AP_AchievementUnlock', [\n  ['slotIndex', 'int'],\n] as const);\n"
      + "const sessionToken = defineSignal('client:AP_SessionToken', [\n"
      + "  ['player', 'entity'], ['tokA', 'int'], ['tokB', 'int'], ['epoch', 'int'],\n"
      + "] as const);\n"
      + "const authAction = defineSignal('AP_AuthAction', [\n"
      + "  ['tokA', 'int'], ['tokB', 'int'], ['epoch', 'int'], ['kind', 'int'],\n"
      + "  ['p1', 'int'], ['p2', 'int'], ['p3', 'int'], ['p4', 'int'], ['p5', 'int'], ['p6', 'int'], ['p7', 'int'],\n"
      + "] as const);\n"
      + "const duelReqFwd = defineSignal('AP_DuelRequest', [\n"
      + "  ['action', 'int'], ['round', 'int'], ['sequence', 'int'], ['token', 'int'],\n"
      + "  ['from', 'int'], ['to', 'int'], ['flag', 'int'],\n"
      + "] as const);\n"
      + sigAnchor,
  );
  out = out.replace(
    afterStatusReply,
    `    if (f.getCustomVariable(actor, 'AP_BgmState').asType('int') === 0n) {
      const player = actor as unknown as PlayerEntity;
      f.modifyPlayerBackgroundMusic(player, 10006n, 0, 86, 45n, true, 0, 1, true);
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
  const present = f.getListLength(players);
  for (const player of players) {
    if (present !== 2n && f.getCustomVariable(player, 'AP_FriendReady').asType('int') !== 0n) {
      f.setCustomVariable(player, 'AP_FriendReady', 0n, false);
    }
    if (evt.timerName === 'AP_BGM_BOOT' && f.getCustomVariable(player, 'AP_BgmState').asType('int') === 0n) {
      f.modifyPlayerBackgroundMusic(player, 10006n, 0, 86, 45n, true, 0, 1, true);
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
        || event.params.p1 === 4n || event.params.p1 === 5n) modeCode = event.params.p1;
    f.sendSignal(chooseMode, authTicket * 256n + slot * 16n + modeCode, event.params.p2 !== 0n, event.params.p3, event.params.p4);
  } else if (kind === 2n) {
    if (event.params.p1 < 0n || event.params.p7 < 0n || event.params.p7 > 3n) return;
    f.sendSignal(duelReqFwd, event.params.p1, event.params.p2, event.params.p3,
      event.params.p4, event.params.p5, event.params.p6, authTicket * 64n + slot * 4n + event.params.p7);
  } else if (kind === 4n) {
    const player = actor as unknown as PlayerEntity;
${renderBgmBranches('event.params.p1 !== 0n', 'event.params.p2', 'actor', 'player', '    ')}
  } else if (kind === 5n) {
    const present = f.getListLength(players);
    const platform = f.queryGameModeAndPlayerNumber();
    if (present > 1n || platform.playerCount > 1n) {
      f.printString('AUTO_PETS_EXIT blocked_multiplayer');
      return;
    }
    gstsServerRequestStageExit(
      f,
      actor,
      event.params.p1,
      event.params.p2 !== 0n,
      event.params.p3,
      event.params.p4,
      event.params.p5,
    );
  } else if (kind === 6n) {
    const achSlot = event.params.p1;
${renderAchievementBranches('achSlot', 'actor', achievementOptions, 'AP_AuthAction', '    ')}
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
${renderBgmBranches('event.params.enabled', 'event.params.trackId', 'actor', 'player', '  ')}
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
  gstsServerRequestStageExit(
    f,
    actor,
    event.params.outcomeCode,
    event.params.qualified,
    event.params.wins,
    event.params.rounds,
    event.params.placement,
  );
}).onSignal(achievementUnlock, (event, f) => {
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
    f.printString('AUTO_PETS_ACH rejected_source');
    return;
  }
  const achSlot = event.params.slotIndex;
${renderAchievementBranches('achSlot', 'actor', achievementOptions, 'AP_AchievementUnlock', '  ')}
});\n`;
  return out;
}

// Extend the retained legacy lobby into the Friend 1v1-only lifecycle graph:
// - Public 8-player online mode (mode 8) is permanently disabled (roomReason = 4n).
// - Friend 1v1 (mode 2) requires present==2 && waiting==0, 2 confirmed real participant identities,
//   AND both players explicitly choosing friend_duel (AP_FriendReady == 1n on both).
function lobbyWithFriendDuelMatch(source) {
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
    }
  }
  let lastChoice = `)
    .replace("    mayStart = hasStarter &&", `    if (mode !== 0n && hasStarter && f.getCustomVariable(player, 'AP_LeftMatch').asType('int') === matchId) hasStarter = false;
    mayStart = hasStarter &&`)
    .replace("  if (mode === 0n && requested === 0n && !hasStarter) {",
      "  if ((mode === 0n || participant === 1n) && requested === 0n && !hasStarter) {")
    .replace(
      `  let duelReason = 0n;
  let roomReason = 0n;
  if (mode !== 0n) {
    duelReason = 4n;
    roomReason = 4n;
  } else if (!mayStart) {
    duelReason = 6n;
    roomReason = 6n;
  } else {
    if (expected > 2n) duelReason = 2n;
    else if (present !== 2n) duelReason = 1n;
    if (present < 1n || expected > 8n) roomReason = 5n;
    else if (waiting > 0n) roomReason = 3n;
  }`,
      `  let duelReason = 0n;
  const roomReason = 4n;
  if (present !== 2n || waiting > 0n) {
    for (const player of players) {
      if (f.getCustomVariable(player, 'AP_FriendReady').asType('int') !== 0n) {
        f.setCustomVariable(player, 'AP_FriendReady', 0n, false);
      }
    }
  }
  if (mode !== 0n && (participant !== 1n || matchPhase !== 2n)) {
    duelReason = 4n;
  } else if (expected > 2n) {
    duelReason = 2n;
  } else if (present !== 2n || waiting > 0n) {
    duelReason = 1n;
  }`,
    )
    .replace(`    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, 0n,
      requestId, entry, duelReason, roomReason, lastChoice);`, `    const result = f.getCustomVariable(stage, 'AP_MatchResult').asType('int');
    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, result,
      requestId, entry, duelReason, roomReason, lastChoice, matchId, matchPhase, participant);`)
    .replace(
      `    if (requested === 8n) {
      reason = roomReason;
      if (roomReason === 3n && event.params.fill) reason = 0n;
    }`,
      '    if (requested === 8n) reason = 5n;',
    )
    .replace("  if (reason !== 0n) {", `  if (requestId === lastChoice && (requested >= 3n && requested <= 5n) && reason !== 7n) {
    reason = 9n;
    if (requested === 3n && mode === 0n && matchPhase === 0n && event.params.matchId === matchId) {
      reason = 0n;
      f.setCustomVariable(actor, 'AP_FriendReady', 0n, false);
    } else if (event.params.matchId === matchId && participant === 1n) {
      if (requested === 3n && matchPhase === 1n) {
        reason = 0n;
        matchPhase = 3n;
        f.setCustomVariable(stage, 'AP_MatchPhase', matchPhase, false);
        for (const player of players) f.setCustomVariable(player, 'AP_FriendReady', 0n, false);
      } else if ((requested === 4n || requested === 5n) && matchPhase === 2n) {
        if (requested === 4n) reason = 0n;
        if (requested === 5n) reason = duelReason;
        if (reason === 0n) {
          participant = 2n;
          f.setCustomVariable(actor, 'AP_LeftMatch', matchId, false);
          f.setCustomVariable(actor, 'AP_FriendReady', 0n, false);
        }
      }
    }
    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, reason,
      requestId, entry, duelReason, roomReason, lastChoice, matchId, matchPhase, participant);
    return;
  }
  if (requested === 2n && reason !== 7n) {
    if (event.params.matchId !== matchId) reason = 9n;
    else if (mode !== 0n) reason = 4n;
    else if (matchId >= 32767n) reason = 9n;
    else if (reason === 0n) {
      // Friend 1v1 requires 2 distinct confirmed participant identities AND both explicitly ready.
      let distinctConfirmed = false;
      if (present === 2n && waiting === 0n) {
        const p0 = f.getCorrespondingValueFromList(players, 0n);
        const p1 = f.getCorrespondingValueFromList(players, 1n);
        const tokensIssued = f.get('nextSlot') > 0n;
        const slotsOk = !tokensIssued
          || (f.getCustomVariable(p0, 'AP_AuthSlot').asType('int') > 0n
            && f.getCustomVariable(p1, 'AP_AuthSlot').asType('int') > 0n);
        distinctConfirmed = !f.equal(p0, p1) && slotsOk;
      }
      if (!distinctConfirmed) {
        reason = 1n;
      } else {
        f.setCustomVariable(actor, 'AP_FriendReady', 1n, false);
        let readyCount = 0n;
        for (const player of players) {
          if (f.getCustomVariable(player, 'AP_FriendReady').asType('int') === 1n) readyCount += 1n;
        }
        if (readyCount < 2n) {
          reason = 10n;
        } else {
          for (const player of players) f.setCustomVariable(player, 'AP_FriendReady', 0n, false);
        }
      }
    }
  }
  if (reason !== 0n) {`)
    .replace("      requestId, entry, duelReason, roomReason, lastChoice);\n    // @turtle-lobby-trace begin", "      requestId, entry, duelReason, roomReason, lastChoice, matchId, matchPhase, participant);\n    // @turtle-lobby-trace begin")
    .replace("  f.setCustomVariable(stage, 'AP_GameMode', requested, false);", `  matchId += 1n;
  matchPhase = 1n;
  f.setCustomVariable(stage, 'AP_MatchId', matchId, false);
  f.setCustomVariable(stage, 'AP_MatchPhase', matchPhase, false);
  f.setCustomVariable(stage, 'AP_MatchDeadline', f.queryGameTimeElapsed() + 15n, false);
  f.setCustomVariable(stage, 'AP_MatchResult', 0n, false);
  f.setCustomVariable(stage, 'AP_GameMode', requested, false);
  f.startTimer(stage, 'AP_MATCH_START', false, [15]);
  f.printString('AUTO_PETS_MATCH phase=starting matchId=');
  f.printString(f.dataTypeConversion(matchId, 'str'));`)
    .replace("      replyId, entry, 4n, 4n, playerChoice);\n    // @turtle-lobby-trace begin", "      replyId, entry, 4n, 4n, playerChoice, matchId, matchPhase, 1n);\n    // @turtle-lobby-trace begin");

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
    const players = f.getListOfPlayerEntitiesOnTheField();
    for (const player of players) f.setCustomVariable(player, 'AP_FriendReady', 0n, false);
    f.printString('AUTO_PETS_MATCH phase=idle matchId=');
    f.printString(f.dataTypeConversion(matchId, 'str'));

    const exitRequester = f.get('stageExitRequester');
    if (f.getListLength(exitRequester) > 0n) {
      const platform = f.queryGameModeAndPlayerNumber();
      if (f.getListLength(players) === 1n && platform.playerCount <= 1n) {
        const actor = f.getCorrespondingValueFromList(players, 0n);
        if (f.equal(actor, f.getCorrespondingValueFromList(exitRequester, 0n))) {
          gstsServerSettleStageExit(
            f,
            actor,
            f.get('exitOutcome'),
            f.get('exitQualified'),
            f.get('exitWins'),
            f.get('exitRounds'),
            f.get('exitPlacement'),
          );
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
  friendDuel,
  includeDuel,
  catalogProfile = 'release',
  startingLives = 5,
  buildStartupLog,
  enableAchievements = true,
  useAchievementBindings = false,
} = {}) {
  const achievementOptions = { enableAchievements, useAchievementBindings };
  const enableFriendDuel = friendDuel !== undefined ? Boolean(friendDuel) : Boolean(includeDuel);
  assert.ok(catalogProfile === 'compatibility' || catalogProfile === 'release', 'Invalid server catalog profile');
  assert.ok(ids && ids.lobby, 'Missing required lobby graph ID');

  if (!enableFriendDuel) {
    const soloLobby = buildSoloLifecycleGraph(ids.lobby, buildStartupLog, achievementOptions);
    assert.ok(soloLobby.includes(`id: ${ids.lobby},`), 'Failed to bind solo lobby graph ID');
    return {
      friendDuel: false,
      players: { min: 1, max: 1 },
      stageVariables: [...turtleSoloStageVariables],
      playerVariables: [...turtleSoloPlayerVariables],
      signals: { ...turtleSoloSignals },
      graphNames: { ...turtleSoloGraphNames },
      graphs: [
        { key: 'lobby', name: turtleSoloGraphNames.lobby, graphId: ids.lobby, code: soloLobby },
      ],
      signalLinks: [
        ['lobby', 'AP_AudioBgm', 'monitor'],
        ['lobby', 'AP_StageExit', 'monitor'],
        ['lobby', 'AP_AchievementUnlock', 'monitor'],
      ],
      achievements: achievementConfig,
      capabilities: {
        ...turtleServerAuthorityCapabilities,
        authoritativeGraphs: Object.values(turtleSoloGraphNames),
        modes: {
          arena: turtleServerAuthorityCapabilities.modes.arena,
          solo_room: turtleServerAuthorityCapabilities.modes.solo_room,
        },
      },
    };
  }

  assert.ok(ids.duel && ids.duelFight, 'Missing required duel/duelFight graph IDs when friendDuel is true');
  const shop = nativeShop(lua53, lua54, catalogProfile);
  const battle = nativeBattle(lua53, lua54, parse, catalogProfile);
  const lobbySource = extendFriendLobbyWithBgm(
    lobbyWithFriendDuelMatch(selectSource(read('./game_lobby.ts'), true)
      .replace('id: 1073741825,', `id: ${ids.lobby},`)),
    buildStartupLog,
    achievementOptions,
  );
  assert.ok(lobbySource.includes(`id: ${ids.lobby},`), 'Failed to bind lobby graph ID');

  const [duelRaw, duelFight] = duelGraphs(
    shop, battle, ids.duel, ids.duelFight, startingLives, catalogProfile === 'release', true,
  );
  const duelSource = gated(duelRaw, [
    ".on('whenTimerIsTriggered', (event, f) => {",
    '.onSignal(request, (event, f) => {',
  ], 2);

  const graphs = [
    { key: 'lobby', name: turtleFriendGraphNames.lobby, graphId: ids.lobby, code: deduplicateTypeImports(lobbySource) },
    { key: 'duel', name: turtleFriendGraphNames.duel, graphId: ids.duel, code: deduplicateTypeImports(duelSource) },
    { key: 'duelFight', name: turtleFriendGraphNames.duelFight, graphId: ids.duelFight, code: deduplicateTypeImports(duelFight) },
  ];

  const signalLinks = [
    ['lobby', 'AP_GameChooseMode', 'monitor'],
    ['lobby', 'AP_AudioBgm', 'monitor'],
    ['lobby', 'AP_StageExit', 'monitor'],
    ['lobby', 'AP_AchievementUnlock', 'monitor'],
    ['lobby', 'AP_AuthAction', 'monitor'],
    ['lobby', 'AP_MatchUpdate', 'monitor'],
    ['duel', 'AP_DuelRequest', 'monitor'],
    ['duel', 'AP_DuelFightStart', 'send'],
    ['duelFight', 'AP_DuelFightStart', 'monitor'],
    ['duel', 'AP_MatchUpdate', 'send'],
    ['duel', 'AP_DuelFightReset', 'send'],
    ['duelFight', 'AP_DuelFightReset', 'monitor'],
    ['duelFight', 'AP_MatchUpdate', 'send'],
  ];

  const duelCatalog = { pet: shop.catalog.pet, food: shop.catalog.food, battleIds: battle.ids };

  return {
    friendDuel: true,
    players: { min: 1, max: 2 },
    stageVariables: [...turtleStageVariables],
    playerVariables: [...turtlePlayerVariables],
    signals: { ...turtleSignals },
    graphNames: { ...turtleFriendGraphNames },
    graphs,
    signalLinks,
    achievements: achievementConfig,
    shopRules: shop.rules,
    shopLevelThresholds: shop.levelThresholds,
    duelCatalog,
    capabilities: { ...turtleServerAuthorityCapabilities },
  };
}
