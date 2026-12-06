/// <reference types="genshin-ts" />
import { defineSignal, g } from 'genshin-ts/runtime/core';
import { GameplayMode } from 'genshin-ts/definitions/enum';
// @turtle-lobby-trace begin
import type { ServerExecutionFlowFunctionsByMode } from 'genshin-ts/definitions/nodes';
import type { EntityValue } from 'genshin-ts/runtime/value';

type LobbyTraceFlow = ServerExecutionFlowFunctionsByMode<'beyond'>;

function gstsServerLobbyTrace(f: LobbyTraceFlow, label: string, requestId: bigint) {
  f.printString(label);
  f.printString(f.dataTypeConversion(requestId, 'str'));
}

function gstsServerLobbyReplyTrace(f: LobbyTraceFlow, requestId: bigint, player: EntityValue,
  mode: bigint, present: bigint, waiting: bigint, requested: bigint, reason: bigint,
  replyId: bigint, entry: bigint, duelReason: bigint, roomReason: bigint, lastChoice: bigint) {
  gstsServerLobbyTrace(f, 'AUTO_PETS_LOBBY SERVER_REPLY requestId=', requestId);
  f.printString('AUTO_PETS_LOBBY reply targetPlayerGuid,mode,present,waiting,requested,reason,replyId,entry,duelReason,roomReason,lastChoice');
  f.printString(f.dataTypeConversion(f.queryGuidByEntity(player), 'str'));
  f.printString(f.dataTypeConversion(mode, 'str'));
  f.printString(f.dataTypeConversion(present, 'str'));
  f.printString(f.dataTypeConversion(waiting, 'str'));
  f.printString(f.dataTypeConversion(requested, 'str'));
  f.printString(f.dataTypeConversion(reason, 'str'));
  f.printString(f.dataTypeConversion(replyId, 'str'));
  f.printString(f.dataTypeConversion(entry, 'str'));
  f.printString(f.dataTypeConversion(duelReason, 'str'));
  f.printString(f.dataTypeConversion(roomReason, 'str'));
  f.printString(f.dataTypeConversion(lastChoice, 'str'));
}
// @turtle-lobby-trace end

const chooseMode = defineSignal('AP_GameChooseMode', [
  ['mode', 'int'], ['fill', 'bool'], ['requestId', 'int'],
] as const);
const lobbyView = defineSignal('client:AP_GameLobby', [
  ['player', 'entity'], ['mode', 'int'], ['present', 'int'], ['waiting', 'int'],
  ['requested', 'int'], ['reason', 'int'], ['requestId', 'int'], ['entry', 'int'],
  ['duelReason', 'int'], ['roomReason', 'int'], ['lastChoice', 'int'],
] as const);

g.server({
  id: 1073741825,
  name: '_GSTS_AP_GameLobby',
  variables: { starter: list('entity', []), logged: false },
}).onSignal(chooseMode, (event, f) => {
  const requestId = event.params.requestId;
  let requested = event.params.mode;
  const invalidRequest = requestId <= 0n || requestId > 2147483647n;
  // @turtle-lobby-trace begin
  let traceMode = requested;
  if (traceMode >= 256000n) traceMode = traceMode % 16n;
  // Log startup probes, periodic recovery probes and explicit mode requests.
  const trace = invalidRequest || requestId <= 3n || requestId % 16n === 0n
    || traceMode === 2n || traceMode === 8n;
  if (trace) {
    gstsServerLobbyTrace(f, 'AUTO_PETS_LOBBY SERVER_RECEIVE requestId=', requestId);
    f.printString('AUTO_PETS_LOBBY requestedMode=');
    f.printString(f.dataTypeConversion(traceMode, 'str'));
    if (event.params.fill) f.printString('AUTO_PETS_LOBBY fill=true');
    else f.printString('AUTO_PETS_LOBBY fill=false');
    if (invalidRequest) {
      gstsServerLobbyTrace(f, 'AUTO_PETS_LOBBY SERVER_AUTH invalid_request requestId=', requestId);
    }
  }
  // @turtle-lobby-trace end
  if (invalidRequest) return;
  const stage = f.getSelfEntity();
  const players = f.getListOfPlayerEntitiesOnTheField();
  const present = f.getListLength(players);
  const platform = f.queryGameModeAndPlayerNumber();
  let actor = event.signalSourceEntity;
  // @turtle-lobby-trace begin
  let eventSourceIsPlayer = false;
  const eventSource = event.eventSourceEntity;
  // @turtle-lobby-trace end
  let authenticated = false;
  for (const player of players) {
    if (f.equal(player, actor)) authenticated = true;
    // @turtle-lobby-trace begin
    if (trace && f.equal(player, eventSource)) eventSourceIsPlayer = true;
    // @turtle-lobby-trace end
  }
  // Stateless ticket+slot handoff from AP_AuthAction (async-safe for 1..8 players).
  if (!authenticated && f.equal(event.signalSourceEntity, stage) && f.equal(event.eventSourceEntity, stage) && requested >= 256000n) {
    const authTicket = f.getCustomVariable(stage, 'AP_AuthTicket').asType('int');
    if (authTicket >= 1000n && requested / 256n === authTicket) {
      const packed = requested % 256n;
      const authSlot = packed / 16n;
      requested = packed % 16n;
      if (authSlot > 0n) {
        for (const player of players) {
          if (f.getCustomVariable(player, 'AP_AuthSlot').asType('int') === authSlot) {
            actor = player as unknown as typeof actor;
            authenticated = true;
          }
        }
      }
      // @turtle-lobby-trace begin
      if (trace && authenticated) gstsServerLobbyTrace(f, 'AUTO_PETS_LOBBY SERVER_AUTH token_stage requestId=', requestId);
      // @turtle-lobby-trace end
    }
  }
  // Lua ServerSignal supplies the stage as sender. Resolve only the sole
  // platform participant in direct play, never a player identity from Lua.
  if (!authenticated && present === 1n && platform.playerCount === 1n
    && f.enumerationsEqual(platform.playMode, GameplayMode.Play)
    && f.equal(event.signalSourceEntity, stage) && f.equal(event.eventSourceEntity, stage)) {
    actor = f.getCorrespondingValueFromList(players, 0n);
    authenticated = true;
    // @turtle-lobby-trace begin
    if (trace) gstsServerLobbyTrace(f, 'AUTO_PETS_LOBBY SERVER_AUTH solo_stage requestId=', requestId);
    // @turtle-lobby-trace end
  }
  // @turtle-lobby-trace begin
  if (trace) {
    if (authenticated) {
      gstsServerLobbyTrace(f, 'AUTO_PETS_LOBBY SERVER_AUTH accepted requestId=', requestId);
      f.printString('AUTO_PETS_LOBBY actorPlayerGuid=');
      f.printString(f.dataTypeConversion(f.queryGuidByEntity(actor), 'str'));
    } else {
      gstsServerLobbyTrace(f, 'AUTO_PETS_LOBBY SERVER_AUTH rejected_source requestId=', requestId);
      if (f.equal(actor, stage)) f.printString('AUTO_PETS_LOBBY signalSource=stage');
      else f.printString('AUTO_PETS_LOBBY signalSource=unmatched');
    }
    if (eventSourceIsPlayer) f.printString('AUTO_PETS_LOBBY eventSourceIsPlayer=true');
    else f.printString('AUTO_PETS_LOBBY eventSourceIsPlayer=false');
    f.printString('AUTO_PETS_LOBBY eventSourceGuid=');
    f.printString(f.dataTypeConversion(event.eventSourceGuid, 'str'));
  }
  // @turtle-lobby-trace end
  if (!authenticated) return;

  const mode = f.getCustomVariable(stage, 'AP_GameMode').asType('int');
  let lastChoice = f.getCustomVariable(actor, 'AP_LobbyRequest').asType('int');
  let expected = platform.playerCount;
  if (expected < present) expected = present;
  const waiting = expected - present;
  let entry = 0n;
  if (f.enumerationsEqual(platform.playMode, GameplayMode.Play)) entry = 1n;
  if (f.enumerationsEqual(platform.playMode, GameplayMode.RoomPlay)) entry = 2n;
  if (f.enumerationsEqual(platform.playMode, GameplayMode.MatchPlay)) entry = 3n;

  // The platform room owner may be off the field. Elect a separate, visible
  // in-level starter by authenticated status query and retain them while present.
  const starter = f.get('starter');
  let hasStarter = false;
  let mayStart = false;
  if (f.getListLength(starter) > 0n) {
    const player = f.getCorrespondingValueFromList(starter, 0n);
    hasStarter = f.queryIfEntityIsOnTheField(player);
    mayStart = hasStarter && f.equal(player, actor);
  }
  if (mode === 0n && requested === 0n && !hasStarter) {
    f.set('starter', f.assemblyList([actor], 'entity'));
    mayStart = true;
  }

  let duelReason = 0n;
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
  }

  if (!f.get('logged')) {
    f.set('logged', true);
    f.printString('AUTO_PETS_LOBBY first_request');
  }
  if (requested === 0n) {
    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, 0n,
      requestId, entry, duelReason, roomReason, lastChoice);
    // @turtle-lobby-trace begin
    if (trace) gstsServerLobbyReplyTrace(f, requestId, actor, mode, present, waiting, requested, 0n,
      requestId, entry, duelReason, roomReason, lastChoice);
    // @turtle-lobby-trace end
    // Turtle starts default BGM for authenticated status queries here.
    return;
  }
  let reason = 5n;
  if (requestId <= lastChoice) {
    reason = 7n;
  } else {
    lastChoice = requestId;
    f.setCustomVariable(actor, 'AP_LobbyRequest', lastChoice, false);
    // @internal begin
    if (requested === 2n) reason = duelReason;
    // @internal end
    if (requested === 8n) {
      reason = roomReason;
      if (roomReason === 3n && event.params.fill) reason = 0n;
    }
  }
  if (reason !== 0n) {
    f.printString('AUTO_PETS_LOBBY start_rejected');
    f.sendSignal(lobbyView, actor, mode, present, waiting, requested, reason,
      requestId, entry, duelReason, roomReason, lastChoice);
    // @turtle-lobby-trace begin
    if (trace) gstsServerLobbyReplyTrace(f, requestId, actor, mode, present, waiting, requested, reason,
      requestId, entry, duelReason, roomReason, lastChoice);
    // @turtle-lobby-trace end
    return;
  }

  f.setCustomVariable(stage, 'AP_GameMode', requested, false);
  f.printString('AUTO_PETS_LOBBY start_accepted');
  for (const player of players) {
    let replyId = 0n;
    let playerChoice = f.getCustomVariable(player, 'AP_LobbyRequest').asType('int');
    if (f.equal(player, actor)) {
      replyId = requestId;
      playerChoice = lastChoice;
    }
    f.sendSignal(lobbyView, player, requested, present, waiting, requested, 0n,
      replyId, entry, 4n, 4n, playerChoice);
    // @turtle-lobby-trace begin
    if (trace) gstsServerLobbyReplyTrace(f, requestId, player, requested, present, waiting, requested, 0n,
      replyId, entry, 4n, 4n, playerChoice);
    // @turtle-lobby-trace end
  }
});
