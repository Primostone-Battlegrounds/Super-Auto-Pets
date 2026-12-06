/// <reference types="genshin-ts" />
import { g } from 'genshin-ts/runtime/core';

function gstsServerRoomBoard(f: BattleFlow, first: bigint[], second: bigint[]): bigint[] {
  const board = f.assemblyList([0n], 'int'); // AP_ROOM_BOARD
  for (let side = 0n; side < 2n; side += 1n) {
    let stock = first;
    if (side === 1n) stock = second;
    const count = f.getCorrespondingValueFromList(stock, shopCountAt);
    f.modifyValueInList(board, battleCountAt + side, count);
    for (let slot = 0n; slot < count; slot += 1n) {
      const unit = shopTeamAt + slot * shopUnitSize;
      const cell = (side * battleSlots + slot) * battleUnitSize;
      const health = f.getCorrespondingValueFromList(stock, unit + 3n);
      f.modifyValueInList(board, cell, f.getCorrespondingValueFromList(stock, unit));
      f.modifyValueInList(board, cell + 1n, f.getCorrespondingValueFromList(stock, unit + 2n));
      f.modifyValueInList(board, cell + 2n, health);
      f.modifyValueInList(board, cell + 3n, health);
      f.modifyValueInList(board, cell + 5n, f.getCorrespondingValueFromList(stock, unit + 4n));
    }
  }
  return board;
}

g.server({
  id: 1073741826,
  name: '_GSTS_AP_EightFight',
  variables: {
    // AP_FAINT_DEFAULTS
    startEffects: list('int', [0n]), // AP_ROOM_START_EFFECTS
    fights: dict('int', 'int_list', 0),
    openers: dict('int', 'int_list', 0),
    round: 0n, frame: -1n,
  },
})
.onSignal(roomFightWork, (event, f) => {
  const self = f.getSelfEntity();
  const ticket = f.getCustomVariable(self, 'AP_RoomTicket').asType('int');
  const round = event.params.round;
  const frame = event.params.frame;
  const pair = event.params.pair;
  if (ticket <= 0n || ticket !== event.params.ticket || !f.equal(self, event.signalSourceEntity)
      || round < f.get('round') || frame <= f.get('frame') || pair < 0n || pair >= 4n) return;
  if (round > f.get('round')) {
    f.set('fights', dict('int', 'int_list', 0));
    f.set('openers', dict('int', 'int_list', 0));
    f.set('round', round);
  }
  // Read graph dictionaries after the reset so the compiler binds their pins
  // to native variable nodes on both the initial and continuation events.
  const fights = f.get('fights');
  const openers = f.get('openers');
  f.set('frame', frame);

  let board = f.emptyList('int');
  if (f.queryIfDictionaryContainsSpecificKey(fights, pair)) {
    board = f.copyList(f.queryDictionaryValueByKey(fights, pair));
  } else if (event.params.seed > 0n) {
    board = gstsServerRoomBoard(f, event.params.first, event.params.second);
    f.setOrAddKeyValuePairsToDictionary(openers, pair, gstsServerOpeningState(f, board, event.params.seed));
  } else {
    return;
  }
  let outcome = 0n;
  const flags = event.params.flags;
  if (flags === 3n) outcome = 3n;
  else if (flags === 1n) outcome = 2n;
  else if (flags === 2n) outcome = 1n;
  else {
    // AP_FAINT_READS
    const metadata = f.get('startEffects');
    const openingState = f.copyList(f.queryDictionaryValueByKey(openers, pair));
    let acted = false;
    if (f.getCorrespondingValueFromList(openingState, openingCursorAt) < 2n * battleSlots) {
      for (let scan = 0n; scan < 2n * battleSlots; scan += 1n) {
        const cur = f.getCorrespondingValueFromList(openingState, openingCursorAt);
        if (cur >= 2n * battleSlots) break;
        const side = (f.getCorrespondingValueFromList(board, battleFirstAt) + cur % 2n) % 2n;
        const offset = side * battleSlots;
        const currentSize = f.getCorrespondingValueFromList(board, battleCountAt + side);
        const original = offset + cur / 2n + 1n;
        let hasEffect = false;
        for (let slot = 0n; slot < currentSize; slot += 1n) {
          if (f.getCorrespondingValueFromList(openingState, openingIdsAt + offset + slot) === original) {
            const code = f.getCorrespondingValueFromList(board, (offset + slot) * battleUnitSize);
            if (f.getCorrespondingValueFromList(metadata, (code - 1n) * 3n) > 0n) hasEffect = true;
          }
        }
        if (hasEffect) {
          if (gstsServerOpeningStep(f, board, faintEffect, faintPower, faintTarget, faintAttack, faintHealth, metadata, openingState, false)) {
            f.modifyValueInList(openingState, openingCursorAt, 2n * battleSlots);
          }
          acted = true;
          break;
        }
        f.modifyValueInList(openingState, openingCursorAt, cur + 1n);
      }
    }
    if (f.getCorrespondingValueFromList(openingState, openingCursorAt) >= 2n * battleSlots) {
      outcome = gstsServerBattleOutcome(f, board);
      if (!acted && outcome === 0n) {
        for (let step = 0n; step < 2n; step += 1n) {
          // AP_ROOM_COLLISION
          if (outcome !== 0n) break;
        }
      }
    }
    f.setOrAddKeyValuePairsToDictionary(openers, pair, openingState);
  }
  f.setOrAddKeyValuePairsToDictionary(fights, pair, board);
  f.set('fights', fights);
  f.set('openers', openers);
  f.sendSignal(roomFightDone, ticket, round, frame, pair, flags, outcome, board);
})
// @room-match begin
.onSignal(roomFightReset, (event, f) => {
  const stage = f.getSelfEntity();
  const matchId = f.getCustomVariable(stage, 'AP_MatchId').asType('int');
  const ticket = f.getCustomVariable(stage, 'AP_AuthTicket').asType('int');
  if (event.params.matchId !== matchId || ticket < 1000n || event.params.ticket !== ticket
      || !f.equal(event.signalSourceEntity, stage) || !f.equal(event.eventSourceEntity, stage)
      || f.getCustomVariable(stage, 'AP_GameMode').asType('int') !== 8n
      || f.getCustomVariable(stage, 'AP_MatchPhase').asType('int') !== 3n) return;
  f.set('fights', dict('int', 'int_list', 0));
  f.set('openers', dict('int', 'int_list', 0));
  f.set('round', 0n);
  f.set('frame', -1n);
  f.sendSignal(matchUpdate, matchId, 0n, ticket);
})
// @room-match end
;
