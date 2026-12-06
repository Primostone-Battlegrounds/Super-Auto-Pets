/// <reference types="genshin-ts" />
import { g } from 'genshin-ts/runtime/core';
import { GameplayMode } from 'genshin-ts/definitions/enum';

const roomClock = 'AP_RoomClock';
const roomCadence = 1; // AP_ROOM_CADENCE
const roomReplyWait = 2n; // AP_ROOM_REPLY_WAIT
const roomCapacity = 8n;
const roomWait = 5n; // AP_ROOM_WAIT
const roomPrepareTime = 60n; // AP_ROOM_PREPARE
const roomSettleTime = 10n; // AP_ROOM_SETTLE
const roomMaxTime = 2700n; // AP_ROOM_MAX_TIME
const roomMaxRounds = 40n; // AP_ROOM_MAX_ROUNDS
const roomStartingLives = 5n; // AP_ROOM_STARTING_LIVES
const roomRecoveryTime = 15n; // AP_ROOM_RECOVERY
const roomCompatibilityTier = 0n; // AP_ROOM_COMPATIBILITY_TIER
const roomCompatibilityPets = 0n; // AP_ROOM_COMPATIBILITY_PETS

const lobby = 0n;
const opening = 1n;
const preparation = 2n;
const combat = 3n;
const settlement = 4n;
const ended = 5n;

const roomLivesAt = 0n;
const roomPlacesAt = 8n;
const roomReadyAt = 16n;
const roomSequenceAt = 24n;
const roomOpponentAt = 32n;
const roomWinsAt = 40n;
const roomByesAt = 48n;
const roomBotActionsAt = 56n;
const roomRecoveryAt = 64n;
const roomCursorAt = 72n;
const roomPresenceAt = 73n;
const roomDeadlineAt = 74n;
const roomUntilEndAt = 75n;
const roomReadyCountAt = 76n;
const roomFightCountAt = 77n;
const roomPlaceAt = 78n;
const roomSchedFrameAt = 79n;
const roomSchedPairAt = 80n;
const roomSchedAt = 81n;
const roomWorkSeqAt = 82n;
const roomAliveHumansAt = 83n;
const roomRevisionAt = 84n;
const roomReplayRoundAt = 85n;
const roomForceRankAt = 86n;
const roomBroadcastAt = 87n;
const roomFightStartedAt = 88n;

function gstsServerRoomLives(f: ShopFlow, table: bigint[]): bigint[] {
  return f.assemblyList([
    f.getCorrespondingValueFromList(table, 0n), f.getCorrespondingValueFromList(table, 1n),
    f.getCorrespondingValueFromList(table, 2n), f.getCorrespondingValueFromList(table, 3n),
    f.getCorrespondingValueFromList(table, 4n), f.getCorrespondingValueFromList(table, 5n),
    f.getCorrespondingValueFromList(table, 6n), f.getCorrespondingValueFromList(table, 7n),
  ], 'int');
}

function gstsServerRoomPlaces(f: ShopFlow, table: bigint[]): bigint[] {
  return f.assemblyList([
    f.getCorrespondingValueFromList(table, 8n), f.getCorrespondingValueFromList(table, 9n),
    f.getCorrespondingValueFromList(table, 10n), f.getCorrespondingValueFromList(table, 11n),
    f.getCorrespondingValueFromList(table, 12n), f.getCorrespondingValueFromList(table, 13n),
    f.getCorrespondingValueFromList(table, 14n), f.getCorrespondingValueFromList(table, 15n),
  ], 'int');
}

function gstsServerRoomOpponents(f: ShopFlow, table: bigint[]): bigint[] {
  return f.assemblyList([
    f.getCorrespondingValueFromList(table, 32n), f.getCorrespondingValueFromList(table, 33n),
    f.getCorrespondingValueFromList(table, 34n), f.getCorrespondingValueFromList(table, 35n),
    f.getCorrespondingValueFromList(table, 36n), f.getCorrespondingValueFromList(table, 37n),
    f.getCorrespondingValueFromList(table, 38n), f.getCorrespondingValueFromList(table, 39n),
  ], 'int');
}

function gstsServerRoomPrivate(f: ShopFlow, stock: bigint[],
  // @room-match begin
  wins: bigint,
  // @room-match end
): bigint[] {
  const packed = f.copyList(stock);
  f.modifyValueInList(packed, shopRandomAt, 0n);
  // @room-legacy begin
  f.modifyValueInList(packed, shopUidAt, 0n);
  // @room-legacy end
  // @room-match begin
  // Zero still identifies the legacy wire format. The allocator stays in stock.
  f.modifyValueInList(packed, shopUidAt, wins + 1n);
  // @room-match end
  return packed;
}

function gstsServerRoomFormation(f: ShopFlow, stock: bigint[]): bigint[] {
  const count = f.getCorrespondingValueFromList(stock, shopCountAt);
  const result = f.assemblyList([count], 'int');
  for (let slot = 0n; slot < count; slot += 1n) {
    const at = shopTeamAt + slot * shopUnitSize;
    f.concatenateList(result, f.assemblyList([
      f.getCorrespondingValueFromList(stock, at), f.getCorrespondingValueFromList(stock, at + 1n),
      f.getCorrespondingValueFromList(stock, at + 2n), f.getCorrespondingValueFromList(stock, at + 3n),
      f.getCorrespondingValueFromList(stock, at + 4n), f.getCorrespondingValueFromList(stock, at + 5n),
    ], 'int'));
  }
  return result;
}

function gstsServerRoomBotPlan(f: ShopFlow, stock: bigint[], seat: bigint, attempt: bigint): bigint[] {
  const teamCount = f.getCorrespondingValueFromList(stock, shopCountAt);
  const gold = f.getCorrespondingValueFromList(stock, shopGoldAt);
  const preferRelease = f.getCorrespondingValueFromList(stock, shopTierAt) > roomCompatibilityTier;
  let action = 1n;
  let from = 0n;
  let to = 0n;
  if (attempt < roomBotLimit && gold >= shopPetCost) {
    for (let probe = 0n; probe < shopPetSlots; probe += 1n) {
      const slot = (seat + attempt + probe) % shopPetSlots;
      const offer = f.getCorrespondingValueFromList(stock, shopPetsAt + slot);
      if (offer !== 0n) {
        const upgraded = preferRelease && (offer > roomCompatibilityPets || offer < 0n - roomCompatibilityPets);
        if (teamCount < shopTeamSize) {
          if (action === 1n || upgraded) {
            action = 11n;
            from = slot + 1n;
          }
        } else {
          if (upgraded && attempt === 0n) {
            // Make room through the same sell command a player uses, preserving upgraded pets.
            for (let index = 0n; index < teamCount; index += 1n) {
              const target = teamCount - 1n - index;
              const position = shopTeamAt + target * shopUnitSize;
              if (f.getCorrespondingValueFromList(stock, position) <= roomCompatibilityPets
                  && f.getCorrespondingValueFromList(stock, position + 4n) === 1n) {
                action = 13n;
                to = target + 1n;
                break;
              }
            }
          }
          if (action === 13n) break;
          for (let target = 0n; target < teamCount; target += 1n) {
            const position = shopTeamAt + target * shopUnitSize;
            const pet = f.getCorrespondingValueFromList(stock, position);
            if ((pet === offer || pet === 0n - offer)
                && f.getCorrespondingValueFromList(stock, position + 4n) < shopMaxLevel) {
              action = 12n;
              from = slot + 1n;
              to = target + 1n;
              break;
            }
          }
        }
        if (action !== 1n && (teamCount === shopTeamSize || !preferRelease || upgraded)) break;
      }
    }
  }
  if (action === 1n && attempt < roomBotLimit && teamCount > 0n && gold >= shopFoodCost) {
    for (let slot = 0n; slot < shopFoodSlots; slot += 1n) {
      if (f.getCorrespondingValueFromList(stock, shopFoodsAt + slot) !== 0n) {
        action = 16n;
        from = slot + 1n;
        to = (seat + attempt) % teamCount + 1n;
        break;
      }
    }
  }
  if (action === 1n && attempt < 4n && gold >= shopRerollCost) action = 10n;
  if (action === 1n && teamCount > 1n && attempt <= roomBotLimit) {
    const weights = f.assemblyList([0n], 'int'); // AP_ROOM_BOT_WEIGHTS
    const style = seat % (f.getListLength(weights) / 2n) * 2n;
    const attackWeight = f.getCorrespondingValueFromList(weights, style);
    const healthWeight = f.getCorrespondingValueFromList(weights, style + 1n);
    let front = 0n;
    let best = -1n;
    for (let slot = 0n; slot < teamCount; slot += 1n) {
      const at = shopTeamAt + slot * shopUnitSize;
      const score = f.getCorrespondingValueFromList(stock, at + 2n) * attackWeight
        + f.getCorrespondingValueFromList(stock, at + 3n) * healthWeight;
      if (score > best) {
        best = score;
        front = slot;
      }
    }
    if (front > 0n) {
      action = 14n;
      from = front + 1n;
      to = 1n;
    }
  }
  return f.assemblyList([action, from, to], 'int');
}

function gstsServerRoomPair(f: ShopFlow, table: bigint[], random: bigint[]): bigint[] {
  const active = f.emptyList('int');
  for (let seat = 0n; seat < roomCapacity; seat += 1n) {
    f.modifyValueInList(table, roomOpponentAt + seat, 0n);
    if (f.getCorrespondingValueFromList(table, roomLivesAt + seat) > 0n) {
      f.insertValueIntoList(active, f.getListLength(active), seat);
    }
  }
  let count = f.getListLength(active);
  for (let index = 0n; index < count - 1n; index += 1n) {
    const span = count - index;
    const other = gstsServerPackedRandom(f, random, 0n, span);
    const last = span - 1n;
    const prior = f.initLocalVariable('int', f.getCorrespondingValueFromList(active, other));
    f.modifyValueInList(active, other, f.getCorrespondingValueFromList(active, last));
    f.modifyValueInList(active, last, prior.value);
  }
  if (count % 2n === 1n) {
    let best = 0n;
    let byes = f.getCorrespondingValueFromList(table, roomByesAt + f.getCorrespondingValueFromList(active, 0n));
    for (let index = 1n; index < count; index += 1n) {
      const seat = f.getCorrespondingValueFromList(active, index);
      const prior = f.getCorrespondingValueFromList(table, roomByesAt + seat);
      if (prior < byes) {
        best = index;
        byes = prior;
      }
    }
    const bye = f.getCorrespondingValueFromList(active, best);
    f.modifyValueInList(table, roomByesAt + bye, byes + 1n);
    f.removeValueFromList(active, best);
    count -= 1n;
  }
  for (let index = 0n; index < count / 2n; index += 1n) {
    const left = f.getCorrespondingValueFromList(active, index * 2n);
    const right = f.getCorrespondingValueFromList(active, index * 2n + 1n);
    f.modifyValueInList(table, roomOpponentAt + left, right + 1n);
    f.modifyValueInList(table, roomOpponentAt + right, left + 1n);
  }
  return active;
}

// Return one seat at a time so ranking the eight-seat cap is bounded per tick.
function gstsServerRoomRank(f: ShopFlow, table: bigint[], priority: bigint[], force: boolean): bigint {
  let best = -1n;
  let bestLives = -1n;
  let bestWins = -1n;
  let chosen = roomCapacity;
  for (let seat = 0n; seat < roomCapacity; seat += 1n) {
    const lives = f.getCorrespondingValueFromList(table, roomLivesAt + seat);
    if ((lives === 0n || force) && f.getCorrespondingValueFromList(table, roomPlacesAt + seat) === 0n) {
      const wins = f.getCorrespondingValueFromList(table, roomWinsAt + seat);
      const tie = f.getCorrespondingValueFromList(priority, seat);
      if (lives > bestLives || (lives === bestLives && (wins > bestWins || (wins === bestWins && tie < chosen)))) {
        best = seat;
        bestLives = lives;
        bestWins = wins;
        chosen = tie;
      }
    }
  }
  return best;
}

const ranking = 6n;
const roomBotLimit = 5n;

g.server({
  id: 1073741825,
  name: '_GSTS_AP_EightRoom',
  variables: {
    owners: list('entity', []),
    table: list('int', [0n]), // AP_ROOM_TABLE
    priority: list('int', [0n]), // AP_ROOM_PRIORITY
    seeds: list('int', [0n]), // AP_ROOM_SEEDS
    random: list('int', [0n]), // AP_ROOM_RANDOM
    pairs: list('int', []),
    results: list('int', [0n, 0n, 0n, 0n, 0n, 0n, 0n, 0n]),
    stocks: dict('int', 'int_list', 0),
    fightSeeds: list('int', [0n, 0n, 0n, 0n]),
    replayTeams: dict('int', 'int_list', 0),
    // @room-match begin
    matchId: 0n, connected: true,
    initialTable: list('int', [0n]), // AP_ROOM_INITIAL_TABLE
    initialRandom: list('int', [0n]), // AP_ROOM_INITIAL_RANDOM
    // @room-match end
    acceptedFrame: -1n, phase: lobby, round: 0n, lastTick: -1n, alive: 0n, winner: 0n, cursor: 0n,
  },
})
.on('whenEntityIsCreated', (event, f) => {
  f.setCustomVariable(event.eventSourceEntity, 'AP_RoomTicket', f.getRandomInteger(1n, 2147483646n), false);
  f.startTimer(event.eventSourceEntity, roomClock, true, [roomCadence]);
  f.printString('AUTO_PETS_M3 room_started');
})
.on('whenTimerIsTriggered', (event, f) => {
  if (event.timerName !== roomClock) return;
  const now = f.queryGameTimeElapsed();
  if (now <= f.get('lastTick')) return;
  f.set('lastTick', now);
  let phase = f.get('phase');
  // @room-match begin
  const matchStage = f.getSelfEntity();
  const generation = f.getCustomVariable(matchStage, 'AP_MatchId').asType('int');
  let matchPhase = f.getCustomVariable(matchStage, 'AP_MatchPhase').asType('int');
  if (generation <= 0n || matchPhase === 0n) return;
  if (matchPhase === 1n && now >= f.getCustomVariable(matchStage, 'AP_MatchDeadline').asType('int')) return;
  const newMatch = generation !== f.get('matchId');
  if (newMatch) {
    f.set('matchId', generation);
    f.set('connected', true);
    if (matchPhase === 1n) {
      f.setCustomVariable(matchStage, 'AP_RoomTicket', f.getCustomVariable(matchStage, 'AP_AuthTicket').asType('int') * 248n + generation, false);
    }
  }
  if (!newMatch && phase === lobby && matchPhase === 3n) {
    const authTicket = f.getCustomVariable(matchStage, 'AP_AuthTicket').asType('int');
    f.sendSignal(roomFightReset, generation, authTicket);
    return;
  }
  // @room-match end
  if (phase === ended) return; // AP_ROOM_LEGACY_END
  let owners = f.get('owners');
  let round = f.get('round');
  let alive = f.get('alive');
  let winner = f.get('winner');
  let cursor = f.get('cursor');
  const stocks = f.get('stocks');
  const table = f.copyList(f.get('table'));
  let deadline = f.getCorrespondingValueFromList(table, roomDeadlineAt);
  let readyCount = f.getCorrespondingValueFromList(table, roomReadyCountAt);
  let changed = f.getCorrespondingValueFromList(table, roomBroadcastAt) !== 0n;
  f.modifyValueInList(table, roomBroadcastAt, 0n);
  let runBots = false;
  let humanCount = f.getListLength(owners);
  // @room-match begin
  if (humanCount > 0n && matchPhase < 3n && phase !== ended) {
    let connected = 0n;
    let remainingHumans = 0n;
    let dropped = f.getCustomVariable(matchStage, 'AP_RoomDropped').asType('int');
    const beforeDrop = dropped;
    for (let seat = 0n; seat < humanCount; seat += 1n) {
      const owner = f.getCorrespondingValueFromList(owners, seat);
      const recoveryAt = roomRecoveryAt + seat;
      const until = f.getCorrespondingValueFromList(table, recoveryAt);
      if (until < 0n) continue;
      let drop = until > 0n && now >= until;
      if (!drop && dropped !== 0n) drop = f.bitwiseAnd(dropped, f.leftShiftOperation(1n, seat)) !== 0n;
      if (!drop) {
        if (f.queryIfEntityIsOnTheField(owner)) {
          connected += 1n;
          if (until > 0n) f.modifyValueInList(table, recoveryAt, 0n);
        } else if (until === 0n) {
          f.modifyValueInList(table, recoveryAt, now + roomRecoveryTime);
        }
      }
      if (!drop) {
        remainingHumans += 1n;
      } else {
        f.modifyValueInList(table, recoveryAt, -1n);
        dropped = f.bitwiseOr(dropped, f.leftShiftOperation(1n, seat));
        if (f.getCorrespondingValueFromList(table, seat) > 0n) {
          if ((phase === preparation || phase === settlement)
              && f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 1n) readyCount -= 1n;
          f.modifyValueInList(table, seat, 0n);
          f.modifyValueInList(table, roomPlacesAt + seat, alive);
          if (phase === settlement) {
            f.modifyValueInList(table, roomAliveHumansAt, f.getCorrespondingValueFromList(table, roomAliveHumansAt) - 1n);
          }
          alive -= 1n;
          changed = true;
        }
      }
    }
    if (dropped !== beforeDrop) {
      f.setCustomVariable(matchStage, 'AP_RoomDropped', dropped, false);
      f.setCustomVariable(matchStage, 'AP_MatchRemaining', remainingHumans, false);
    }
    f.set('connected', connected > 0n);
    if (remainingHumans === 0n) matchPhase = 3n;
    else if (connected === 0n) {
      f.modifyValueInList(table, roomReadyCountAt, readyCount);
      f.set('table', table);
      f.set('alive', alive);
      return;
    }
  }
  if (matchPhase === 3n || phase === ended) {
    f.setCustomVariable(matchStage, 'AP_MatchPhase', 3n, false);
    f.setCustomVariable(matchStage, 'AP_RoomTicket', 0n, false);
    f.set('owners', f.emptyList('entity'));
    f.set('table', f.copyList(f.get('initialTable')));
    f.set('random', f.copyList(f.get('initialRandom')));
    f.set('stocks', dict('int', 'int_list', 0));
    f.set('replayTeams', dict('int', 'int_list', 0));
    f.set('pairs', f.emptyList('int'));
    f.set('results', f.assemblyList([0n, 0n, 0n, 0n, 0n, 0n, 0n, 0n], 'int'));
    f.set('fightSeeds', f.assemblyList([0n, 0n, 0n, 0n], 'int'));
    f.set('acceptedFrame', -1n);
    f.set('phase', lobby);
    f.set('round', 0n);
    f.set('alive', 0n);
    f.set('winner', 0n);
    f.set('cursor', 0n);
    const authTicket = f.getCustomVariable(matchStage, 'AP_AuthTicket').asType('int');
    f.sendSignal(roomFightReset, generation, authTicket);
    return;
  }
  // @room-match end
  // @room-legacy begin
  // Sample one real connection per tick. Keep its seat during a verified entity's recovery window.
  if (phase > lobby && phase < ended && humanCount > 0n && alive > 1n) {
    const seat = f.getCorrespondingValueFromList(table, roomPresenceAt);
    f.modifyValueInList(table, roomPresenceAt, (seat + 1n) % humanCount);
    if (f.getCorrespondingValueFromList(table, seat) > 0n) {
      const owner = f.getCorrespondingValueFromList(owners, seat);
      const until = f.getCorrespondingValueFromList(table, roomRecoveryAt + seat);
      if (f.queryIfEntityIsOnTheField(owner)) {
        if (until > 0n) f.modifyValueInList(table, roomRecoveryAt + seat, 0n);
      } else if (until === 0n) {
        f.modifyValueInList(table, roomRecoveryAt + seat, now + roomRecoveryTime);
      } else if (now >= until) {
        if ((phase === preparation || phase === settlement)
            && f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 1n) readyCount -= 1n;
        f.modifyValueInList(table, seat, 0n);
        f.modifyValueInList(table, roomPlacesAt + seat, alive);
        alive -= 1n;
        if (phase === settlement) {
          f.modifyValueInList(table, roomAliveHumansAt, f.getCorrespondingValueFromList(table, roomAliveHumansAt) - 1n);
        }
        changed = true;
      }
    }
  }
  // @room-legacy end
  if (phase > lobby && phase !== ranking && (alive === 1n || now >= f.getCorrespondingValueFromList(table, roomUntilEndAt))) {
    f.modifyValueInList(table, roomForceRankAt, 1n);
    f.modifyValueInList(table, roomPlaceAt, 1n);
    phase = ranking;
    changed = true;
  } else if (phase === lobby) {
    const players = f.getListOfPlayerEntitiesOnTheField();
    const present = f.getListLength(players);
    if (present === 0n || present > roomCapacity) {
      deadline = -1n;
    } else {
      const platform = f.queryGameModeAndPlayerNumber();
      const soloDirect = present === 1n && platform.playerCount === 1n
        && f.enumerationsEqual(platform.playMode, GameplayMode.Play);
      if (deadline < 0n) deadline = now + roomWait;
      if (present === roomCapacity || soloDirect || now >= deadline) {
        owners = f.copyList(players);
        humanCount = present;
        f.set('owners', owners);
        // @room-match begin
        f.setCustomVariable(matchStage, 'AP_MatchRemaining', humanCount, false);
        let flag = 1n;
        for (const owner of owners) {
          f.setCustomVariable(owner, 'AP_MatchSeat', generation, false);
          f.setCustomVariable(owner, 'AP_RoomSeatFlag', flag, false);
          flag *= 2n;
        }
        // @room-match end
        f.modifyValueInList(table, roomUntilEndAt, now + roomMaxTime);
        alive = roomCapacity;
        round = 1n;
        phase = opening;
        cursor = 0n;
        changed = true;
      }
    }
  } else if (phase === opening) {
    const initSeeds = f.get('seeds');
    for (let step = 0n; step < 4n; step += 1n) {
      if (cursor >= roomCapacity) break;
      const seat = cursor;
      cursor += 1n;
      if (f.getCorrespondingValueFromList(table, seat) > 0n) {
        let stock = f.assemblyList([0n], 'int'); // AP_ROOM_EMPTY_STOCK
        if (f.queryIfDictionaryContainsSpecificKey(stocks, seat)) {
          stock = f.copyList(f.queryDictionaryValueByKey(stocks, seat));
        } else {
          f.modifyValueInList(stock, shopRandomAt, f.getCorrespondingValueFromList(initSeeds, seat));
          f.modifyValueInList(stock, shopUidAt, 1n);
        }
        gstsServerShopOpen(f, stock);
        f.setOrAddKeyValuePairsToDictionary(stocks, seat, stock);
        f.modifyValueInList(table, roomSequenceAt + seat, 0n);
        f.modifyValueInList(table, roomReadyAt + seat, 0n);
        f.modifyValueInList(table, roomBotActionsAt + seat, 0n);
      }
    }
    f.set('stocks', stocks);
    if (cursor >= roomCapacity) {
      phase = preparation;
      cursor = 0n;
      readyCount = 0n;
      deadline = now + roomPrepareTime;
      // @room-match begin
      if (matchPhase === 1n) {
        const authTicket = f.getCustomVariable(matchStage, 'AP_AuthTicket').asType('int');
        f.sendSignal(matchUpdate, generation, 2n, authTicket);
      }
      // @room-match end
      changed = true;
    }
  } else if (phase === preparation) {
    if (now >= deadline || readyCount >= alive) {
      const random = f.copyList(f.get('random'));
      const pairings = gstsServerRoomPair(f, table, random);
      const pairCount = f.getListLength(pairings) / 2n;
      const seeds = f.assemblyList([0n, 0n, 0n, 0n], 'int');
      for (let pair = 0n; pair < pairCount; pair += 1n) {
        f.modifyValueInList(seeds, pair, gstsServerPackedRandom(f, random, 1n, shopRandomModulus - 1n) + 1n);
        f.modifyValueInList(table, roomFightStartedAt + pair, 0n);
      }
      f.set('random', random);
      f.set('pairs', pairings);
      f.set('results', f.assemblyList([0n, 0n, 0n, 0n, 0n, 0n, 0n, 0n], 'int'));
      f.set('fightSeeds', seeds);
      f.set('replayTeams', dict('int', 'int_list', 0));
      f.modifyValueInList(table, roomReplayRoundAt, round);
      f.modifyValueInList(table, roomFightCountAt, pairCount);
      phase = combat;
      cursor = 0n;
      changed = true;
    } else {
      runBots = true;
    }
  } else if (phase === combat) {
    const remaining = f.getCorrespondingValueFromList(table, roomFightCountAt);
    const pairings = f.get('pairs');
    const results = f.get('results');
    if (remaining === 0n) {
      let aliveHumans = 0n;
      for (let seat = 0n; seat < roomCapacity; seat += 1n) {
        f.modifyValueInList(table, roomReadyAt + seat, 0n);
        const outcome = f.getCorrespondingValueFromList(results, seat);
        let lives = f.getCorrespondingValueFromList(table, seat);
        if (lives > 0n) {
          if (outcome === 1n) {
            f.modifyValueInList(table, roomWinsAt + seat, f.getCorrespondingValueFromList(table, roomWinsAt + seat) + 1n);
          } else if (outcome === 2n) {
            lives -= 1n;
            f.modifyValueInList(table, seat, lives);
            if (lives === 0n) alive -= 1n;
          }
          if (seat < humanCount && lives > 0n) aliveHumans += 1n;
        }
      }
      f.modifyValueInList(table, roomAliveHumansAt, aliveHumans);
      let force = 0n;
      if (alive === 1n || round >= roomMaxRounds) force = 1n;
      let place = alive + 1n;
      if (force !== 0n) place = 1n;
      f.modifyValueInList(table, roomPlaceAt, place);
      f.modifyValueInList(table, roomForceRankAt, force);
      phase = ranking;
      changed = true;
    } else if (f.get('acceptedFrame') >= f.getCorrespondingValueFromList(table, roomSchedFrameAt)
        || now - f.getCorrespondingValueFromList(table, roomSchedAt) >= roomReplyWait) {
      const pairCount = f.getListLength(pairings) / 2n;
      let chosen = -1n;
      for (let scan = 0n; scan < pairCount; scan += 1n) {
        const p = (cursor + scan) % pairCount;
        const left = f.getCorrespondingValueFromList(pairings, p * 2n);
        const right = f.getCorrespondingValueFromList(pairings, p * 2n + 1n);
        if (f.getCorrespondingValueFromList(results, left) === 0n) {
          if (left < humanCount || right < humanCount) {
            chosen = p;
            break;
          }
          if (chosen < 0n) chosen = p;
        }
      }
      if (chosen >= 0n) {
        cursor = (chosen + 1n) % pairCount;
        const left = f.getCorrespondingValueFromList(pairings, chosen * 2n);
        const right = f.getCorrespondingValueFromList(pairings, chosen * 2n + 1n);
        let seed = 0n;
        let flags = 0n;
        let first = f.emptyList('int');
        let second = f.emptyList('int');
        if (f.getCorrespondingValueFromList(table, left) === 0n) flags += 1n;
        if (f.getCorrespondingValueFromList(table, right) === 0n) flags += 2n;
        if (f.getCorrespondingValueFromList(table, roomFightStartedAt + chosen) === 0n) {
          seed = f.getCorrespondingValueFromList(f.get('fightSeeds'), chosen);
          first = f.queryDictionaryValueByKey(stocks, left);
          second = f.queryDictionaryValueByKey(stocks, right);
        }
        const ticket = f.getCustomVariable(event.eventSourceEntity, 'AP_RoomTicket').asType('int');
        const frame = f.getCorrespondingValueFromList(table, roomWorkSeqAt) + 1n;
        f.modifyValueInList(table, roomWorkSeqAt, frame);
        f.modifyValueInList(table, roomSchedFrameAt, frame);
        f.modifyValueInList(table, roomSchedPairAt, chosen);
        f.modifyValueInList(table, roomSchedAt, now);
        f.set('cursor', cursor);
        f.set('table', table);
        f.sendSignal(roomFightWork, ticket, round, frame, chosen, flags, seed, first, second);
        return;
      }
    }
  } else if (phase === ranking) {
    const force = f.getCorrespondingValueFromList(table, roomForceRankAt) !== 0n;
    let place = f.getCorrespondingValueFromList(table, roomPlaceAt);
    const priority = f.get('priority');
    for (let step = 0n; step < roomCapacity; step += 1n) {
      const seat = gstsServerRoomRank(f, table, priority, force);
      if (seat < 0n) break;
      f.modifyValueInList(table, roomPlacesAt + seat, place);
      if (place === 1n) {
        winner = seat + 1n;
        f.set('winner', winner);
      }
      place += 1n;
    }
    if (force) {
      phase = ended;
      alive = 1n;
      changed = true;
      f.printString('AUTO_PETS_M3 champion');
      f.printString(f.dataTypeConversion(winner, 'str'));
      f.stopTimer(event.eventSourceEntity, roomClock); // AP_ROOM_LEGACY_STOP
    } else {
      readyCount = 0n;
      phase = settlement;
      if (f.getCorrespondingValueFromList(table, roomAliveHumansAt) === 0n) deadline = now;
      else if (humanCount === 1n) deadline = now + 1n;
      else deadline = now + roomSettleTime;
      changed = true;
    }
  } else if (phase === settlement && (now >= deadline || readyCount >= f.getCorrespondingValueFromList(table, roomAliveHumansAt))) {
    phase = opening;
    round += 1n;
    cursor = 0n;
    changed = true;
  }
  f.set('phase', phase);
  f.set('alive', alive);
  f.set('round', round);
  f.modifyValueInList(table, roomReadyCountAt, readyCount);
  f.modifyValueInList(table, roomDeadlineAt, deadline);
  let revision = 0n;
  if (changed) {
    revision = f.getCorrespondingValueFromList(table, roomRevisionAt) + 1n;
    f.modifyValueInList(table, roomRevisionAt, revision);
  }
  f.set('table', table);
  if (changed) {
    const lives = gstsServerRoomLives(f, table);
    const places = gstsServerRoomPlaces(f, table);
    const opponents = gstsServerRoomOpponents(f, table);
    const results = f.get('results');
    for (let seat = 0n; seat < humanCount; seat += 1n) {
      const player = f.getCorrespondingValueFromList(owners, seat);
      if (f.queryIfEntityIsOnTheField(player)) {
        let market = f.emptyList('int');
        if (f.queryIfDictionaryContainsSpecificKey(stocks, seat)) {
          market = gstsServerRoomPrivate(f, f.queryDictionaryValueByKey(stocks, seat),
            // @room-match begin
            f.getCorrespondingValueFromList(table, roomWinsAt + seat),
            // @room-match end
          );
        }
        const next = f.getCorrespondingValueFromList(table, roomSequenceAt + seat) + 1n;
        const ready = f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 1n;
        f.sendSignal(roomView, player, revision, phase, /* match round */ round, seat + 1n, next, humanCount, winner, ready,
          lives, places, opponents, results, market, 0n, f.takeLargerValue(deadline - now, 0n));
      }
    }
  }
  if (runBots) {
    // Negative flags are reserved for ticketed server bot commands.
    const ticket = f.getCustomVariable(event.eventSourceEntity, 'AP_RoomTicket').asType('int');
    let queued = 0n;
    for (let step = 0n; step < roomCapacity; step += 1n) {
      if (queued >= 5n) break;
      const seat = cursor;
      cursor = (cursor + 1n) % roomCapacity;
      if (seat >= humanCount && f.getCorrespondingValueFromList(table, seat) > 0n
          && f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 0n) {
        const attempt = f.getCorrespondingValueFromList(table, roomBotActionsAt + seat);
        // @room-legacy begin
        const plan = gstsServerRoomBotPlan(f, f.queryDictionaryValueByKey(stocks, seat), seat, attempt);
        f.sendSignal(roomRequest, f.getCorrespondingValueFromList(plan, 0n), round, seat + 1n,
          f.getCorrespondingValueFromList(plan, 1n), f.getCorrespondingValueFromList(plan, 2n), 0n - ticket, attempt + 1n);
        // @room-legacy end
        // @room-match begin
        f.sendSignal(roomBotPlan, ticket, round, seat, attempt, f.queryDictionaryValueByKey(stocks, seat));
        // @room-match end
        queued += 1n;
      }
    }
  }
  f.set('cursor', cursor);
})
.onSignal(roomRequest, (event, f) => {
  const stage = f.getSelfEntity();
  const stageSource = f.equal(event.signalSourceEntity, stage);
  if (event.params.flag < 0n && !stageSource) return;
  let player = event.signalSourceEntity;
  const owners = f.get('owners');
  const humanCount = f.getListLength(owners);
  const bot = stageSource && event.params.flag < 0n;
  let seat = -1n;
  let rawFlag = event.params.flag;
  if (bot) {
    const ticket = f.getCustomVariable(stage, 'AP_RoomTicket').asType('int');
    seat = event.params.sequence - 1n;
    if (ticket <= 0n || 0n - ticket !== rawFlag || seat < humanCount || seat >= roomCapacity) return;
  } else {
    let authSlot = 0n;
    if (stageSource) {
      if (rawFlag >= 64000n) {
        const authTicket = f.getCustomVariable(stage, 'AP_AuthTicket').asType('int');
        if (authTicket < 1000n || rawFlag / 64n !== authTicket) return;
        const packed = rawFlag % 64n;
        authSlot = packed / 4n;
        rawFlag = packed % 4n;
        if (authSlot <= 0n) return;
      } else {
        const players = f.getListOfPlayerEntitiesOnTheField();
        const platform = f.queryGameModeAndPlayerNumber();
        if (platform.playerCount !== 1n || f.getListLength(players) !== 1n
          || !f.enumerationsEqual(platform.playMode, GameplayMode.Play) || !f.equal(event.eventSourceEntity, stage)) return;
        player = f.getCorrespondingValueFromList(players, 0n);
      }
    }
    for (let index = 0n; index < humanCount; index += 1n) {
      const owner = f.getCorrespondingValueFromList(owners, index);
      if (authSlot > 0n) {
        if (f.getCustomVariable(owner, 'AP_AuthSlot').asType('int') === authSlot) {
          player = owner;
          seat = index;
        }
      } else if (f.equal(player, owner)) {
        seat = index;
      }
    }
    if (authSlot > 0n && seat < 0n) return;
    if (!f.queryIfEntityIsOnTheField(player)) return;
  }
  const phase = f.get('phase');
  const round = f.get('round');
  // @room-match begin
  const generation = f.getCustomVariable(stage, 'AP_MatchId').asType('int');
  const matchPhase = f.getCustomVariable(stage, 'AP_MatchPhase').asType('int');
  if (matchPhase !== 2n || phase === ended) return;
  if (event.params.action !== 0n && !f.get('connected')) return;
  if (!bot && (event.params.round / 65536n !== generation || seat < 0n
      || f.getCustomVariable(player, 'AP_LeftMatch').asType('int') === generation)) return;
  // @room-match end
  const now = f.queryGameTimeElapsed();
  const table = f.copyList(f.get('table'));
  // @room-match begin
  if (!bot) {
    const until = f.getCorrespondingValueFromList(table, roomRecoveryAt + seat);
    if (until < 0n || (until > 0n && now >= until)) return;
  }
  // @room-match end
  const stocks = f.get('stocks');
  const action = event.params.action;
  let deadline = f.getCorrespondingValueFromList(table, roomDeadlineAt);
  let next = 0n;
  let market = f.emptyList('int');
  let ready = false;
  if (seat >= 0n) {
    next = f.getCorrespondingValueFromList(table, roomSequenceAt + seat) + 1n;
    const lives = f.getCorrespondingValueFromList(table, seat);
    if (bot && event.params.token !== f.getCorrespondingValueFromList(table, roomBotActionsAt + seat) + 1n) return;
    let accepted = false;
    if (lives > 0n && /* match input */ event.params.round === round && (bot || event.params.sequence === next)) {
      // @room-legacy begin
      if (!bot && action === 3n && phase > lobby && phase < ended) {
        const alive = f.get('alive');
        if (alive > 1n) {
          if ((phase === preparation || phase === settlement)
              && f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 1n) {
            f.modifyValueInList(table, roomReadyCountAt, f.getCorrespondingValueFromList(table, roomReadyCountAt) - 1n);
          }
          f.modifyValueInList(table, seat, 0n);
          f.modifyValueInList(table, roomPlacesAt + seat, alive);
          f.set('alive', alive - 1n);
          if (phase === settlement) {
            f.modifyValueInList(table, roomAliveHumansAt, f.getCorrespondingValueFromList(table, roomAliveHumansAt) - 1n);
          }
          f.modifyValueInList(table, roomBroadcastAt, 1n);
          accepted = true;
        }
      } else
      // @room-legacy end
      if (!bot && action === 2n && f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 0n
          && (phase === settlement || (phase === preparation && humanCount === 1n))) {
        if (phase === settlement) {
          f.modifyValueInList(table, roomReadyAt + seat, 1n);
          f.modifyValueInList(table, roomReadyCountAt, f.getCorrespondingValueFromList(table, roomReadyCountAt) + 1n);
        } else {
          deadline = now + roomPrepareTime;
          f.modifyValueInList(table, roomDeadlineAt, deadline);
        }
        accepted = true;
      } else if (phase === preparation && now < deadline
          && f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 0n) {
        const stock = f.copyList(f.queryDictionaryValueByKey(stocks, seat));
        if (action === 1n && f.getCorrespondingValueFromList(stock, shopCountAt) > 0n) {
          f.modifyValueInList(table, roomReadyAt + seat, 1n);
          f.modifyValueInList(table, roomReadyCountAt, f.getCorrespondingValueFromList(table, roomReadyCountAt) + 1n);
          accepted = true;
        } else if (action >= 10n && action <= 17n) {
          let flag = rawFlag;
          if (bot) flag = 0n;
          accepted = gstsServerShopApply(f, stock, action, event.params.from, event.params.to, flag);
          if (accepted) {
            f.setOrAddKeyValuePairsToDictionary(stocks, seat, stock);
            f.set('stocks', stocks);
          }
          if (bot) {
            let attempt = f.getCorrespondingValueFromList(table, roomBotActionsAt + seat) + 1n;
            if (!accepted) {
              attempt = roomBotLimit;
              if (action === 14n) attempt += 1n;
            }
            f.modifyValueInList(table, roomBotActionsAt + seat, attempt);
          }
        }
      }
    }
    if (accepted) {
      if (!bot) f.modifyValueInList(table, roomSequenceAt + seat, next);
      next += 1n;
    }
    if (!bot && f.queryIfDictionaryContainsSpecificKey(stocks, seat)) {
      market = gstsServerRoomPrivate(f, f.queryDictionaryValueByKey(stocks, seat),
        // @room-match begin
        f.getCorrespondingValueFromList(table, roomWinsAt + seat),
        // @room-match end
      );
    }
    if (!bot) ready = f.getCorrespondingValueFromList(table, roomReadyAt + seat) === 1n;
  }
  let revision = 0n;
  if (!bot) {
    revision = f.getCorrespondingValueFromList(table, roomRevisionAt) + 1n;
    f.modifyValueInList(table, roomRevisionAt, revision);
  }
  f.set('table', table);
  if (bot) return;
  const results = f.get('results');
  f.sendSignal(roomView, player, revision, phase, /* match round */ round, seat + 1n, next, humanCount, f.get('winner'), ready,
    gstsServerRoomLives(f, table), gstsServerRoomPlaces(f, table),
    gstsServerRoomOpponents(f, table), results, market, event.params.token,
    f.takeLargerValue(deadline - now, 0n));
  // A read-only sync can restore a receipt missed while the same owner was absent.
  if (action === 0n && seat >= 0n && round === f.getCorrespondingValueFromList(table, roomReplayRoundAt)) {
    const pairings = f.get('pairs');
    const replays = f.get('replayTeams');
    const count = f.getListLength(pairings) / 2n;
    for (let pair = 0n; pair < count; pair += 1n) {
      const index = pair * 2n;
      const left = f.getCorrespondingValueFromList(pairings, index);
      const right = f.getCorrespondingValueFromList(pairings, index + 1n);
      if ((seat === left || seat === right) && f.queryIfDictionaryContainsSpecificKey(replays, index)) {
        const outcome = f.getCorrespondingValueFromList(results, left);
        const seed = f.getCorrespondingValueFromList(f.get('fightSeeds'), pair);
        f.sendSignal(roomReplay, player, /* match round */ round, left + 1n, right + 1n, outcome, seed,
          f.queryDictionaryValueByKey(replays, index), f.queryDictionaryValueByKey(replays, index + 1n));
        break;
      }
    }
  }
})
.onSignal(roomFightDone, (event, f) => {
  const self = f.getSelfEntity();
  const ticket = f.getCustomVariable(self, 'AP_RoomTicket').asType('int');
  const frame = event.params.frame;
  const pair = event.params.pair;
  const round = event.params.round;
  const outcome = event.params.outcome;
  // @room-match begin
  if (ticket <= 0n || ticket !== event.params.ticket || !f.get('connected')) return;
  const generation = f.getCustomVariable(self, 'AP_MatchId').asType('int');
  // @room-match end
  const table = f.copyList(f.get('table'));
  if (ticket <= 0n || ticket !== event.params.ticket || !f.equal(self, event.signalSourceEntity)
      || f.get('phase') !== combat || round !== f.get('round')
      || frame !== f.getCorrespondingValueFromList(table, roomSchedFrameAt)
      || frame <= f.get('acceptedFrame') || pair !== f.getCorrespondingValueFromList(table, roomSchedPairAt)) return;
  const pairings = f.get('pairs');
  const left = f.getCorrespondingValueFromList(pairings, pair * 2n);
  const right = f.getCorrespondingValueFromList(pairings, pair * 2n + 1n);
  let flags = 0n;
  if (f.getCorrespondingValueFromList(table, left) === 0n) flags += 1n;
  if (f.getCorrespondingValueFromList(table, right) === 0n) flags += 2n;
  if (flags !== event.params.flags) return;
  const results = f.copyList(f.get('results'));
  if (f.getCorrespondingValueFromList(results, left) !== 0n) return;
  f.set('acceptedFrame', frame);
  f.modifyValueInList(table, roomFightStartedAt + pair, 1n);
  const owners = f.get('owners');
  const humanCount = f.getListLength(owners);
  let seed = 0n;
  let first = f.emptyList('int');
  let second = f.emptyList('int');
  if (outcome > 0n && flags === 0n && (left < humanCount || right < humanCount)) {
    seed = f.getCorrespondingValueFromList(f.get('fightSeeds'), pair);
    const stocks = f.get('stocks');
    const replays = f.get('replayTeams');
    for (let side = 0n; side < 2n; side += 1n) {
      const s = f.getCorrespondingValueFromList(pairings, pair * 2n + side);
      const form = gstsServerRoomFormation(f, f.queryDictionaryValueByKey(stocks, s));
      f.setOrAddKeyValuePairsToDictionary(replays, pair * 2n + side, form);
      if (side === 0n) first = form;
      else second = form;
    }
    f.set('replayTeams', replays);
  }
  for (let side = 0n; side < 2n; side += 1n) {
    const seat = f.getCorrespondingValueFromList(pairings, pair * 2n + side);
    if (seat < humanCount && f.getCorrespondingValueFromList(table, seat) > 0n) {
      const owner = f.getCorrespondingValueFromList(owners, seat);
      if (f.queryIfEntityIsOnTheField(owner)) {
        f.sendSignal(roomBoard, owner, frame, /* match round */ round, left + 1n, right + 1n, outcome, event.params.board);
        if (seed > 0n) f.sendSignal(roomReplay, owner, /* match round */ round, left + 1n, right + 1n, outcome, seed, first, second);
      }
    }
  }
  if (outcome > 0n) {
    let opposing = outcome;
    if (outcome < 3n) opposing = 3n - outcome;
    f.modifyValueInList(results, left, outcome);
    f.modifyValueInList(results, right, opposing);
    f.set('results', results);
    f.modifyValueInList(table, roomFightCountAt, f.getCorrespondingValueFromList(table, roomFightCountAt) - 1n);
  }
  f.set('table', table);
});
