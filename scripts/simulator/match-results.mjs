import assert from 'node:assert/strict';
import { captureBattleOpenings } from './battle-opening.mjs';
import { checkRankCups, checkWinCount } from './settlement-cups.mjs';
import { captureAbilityCards } from './battle-ability.mjs';
import { captureWideShelf } from './shelf-tooltips.mjs';
import { captureShelfDice } from './shelf-dice.mjs';
import { turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

// Each triple records normal shelf/food and team slot selections from a released seed-7 match.
// Rerolls are separate button presses. All effects, pairings and outcomes come from the GIL.
const routes = {
  solo_room: [
    { actions: [["buy", 1, 1], ["buy", 2, 2], ["buy", 3, 3]], expected: "draw" },
    { actions: [["buy", 2, 4], ["buy", 1, 5], ["feed", 1, 2]], expected: "draw" },
    { actions: [["feed", 1, 1], ["reroll"], ["reroll"], ["reroll"], ["combine", 2, 2]], expected: "draw" },
    { actions: [["feed", 1, 1], ["reroll"], ["reroll"], ["feed", 1, 5]], expected: "win" },
    { actions: [["feed", 1, 2], ["combine", 3, 3], ["combine", 2, 2]], expected: "draw" },
    { actions: [["feed", 1, 3], ["combine", 2, 5], ["reroll"], ["feed", 1, 4]], expected: "loss" },
    { actions: [["feed", 1, 1], ["combine", 3, 2], ["reroll"], ["feed", 1, 5]], expected: "bye" },
    { actions: [["feed", 1, 5], ["reroll"], ["feed", 1, 1], ["combine", 1, 5]], expected: "loss" },
    { actions: [["feed", 1, 2], ["reroll"], ["feed", 1, 3], ["reroll"]], expected: "loss" },
    { actions: [["feed", 1, 5], ["reroll"], ["feed", 1, 2], ["combine", 3, 3]], expected: "loss" },
    { actions: [["feed", 1, 2], ["reroll"], ["feed", 1, 1], ["reroll"]], expected: "draw" },
    { actions: [["feed", 1, 4], ["reroll"], ["feed", 1, 2], ["reroll"]], expected: "draw" },
    { actions: [["feed", 1, 1], ["reroll"], ["feed", 1, 3], ["combine", 3, 4]], expected: "win" },
    { actions: [["feed", 1, 4], ["combine", 1, 2], ["reroll"], ["feed", 1, 4]], expected: "win" },
    { actions: [["feed", 1, 2], ["reroll"], ["feed", 1, 5], ["reroll"]], expected: "bye" },
    { actions: [["feed", 1, 5], ["reroll"], ["feed", 1, 4], ["combine", 3, 5]], expected: "win" },
  ],
  arena: [
    { actions: [["buy", 3, 1], ["buy", 1, 2], ["buy", 2, 3]], expected: "loss" },
    { actions: [["buy", 3, 4], ["buy", 2, 5], ["feed", 1, 2], ["move", 3, 4]], expected: "loss" },
    { actions: [["combine", 1, 2], ["combine", 3, 2], ["combine", 2, 5], ["move", 1, 2], ["move", 2, 5], ["move", 4, 5]], expected: "loss" },
    { actions: [["combine", 1, 2], ["combine", 3, 2], ["feed", 1, 2], ["move", 1, 2]], expected: "win" },
    { actions: [["feed", 1, 4], ["reroll"], ["combine", 4, 1], ["combine", 1, 5]], expected: "draw" },
    { actions: [["combine", 1, 1], ["combine", 2, 5], ["feed", 2, 1], ["move", 3, 5]], expected: "win" },
    { actions: [["combine", 2, 4], ["feed", 1, null], ["feed", 2, 3]], expected: "win" },
    { actions: [["feed", 1, null], ["feed", 2, 4], ["reroll"], ["feed", 1, 5], ["move", 2, 3]], expected: "win" },
    { actions: [["combine", 2, 3], ["combine", 4, 3], ["combine", 5, 5], ["move", 2, 3], ["move", 4, 5]], expected: "win" },
    { actions: [["feed", 1, null], ["feed", 2, 2], ["reroll"], ["move", 2, 3], ["move", 3, 4]], expected: "win" },
    { actions: [["reroll"], ["feed", 1, 2], ["reroll"], ["feed", 2, 1]], expected: "loss" },
    { actions: [["reroll"], ["feed", 1, 1], ["reroll"], ["combine", 2, 2]], expected: "win" },
    { actions: [["combine", 1, 4], ["feed", 2, 5], ["feed", 1, 5]], expected: "win" },
    { actions: [["reroll"], ["reroll"], ["feed", 1, 5], ["reroll"], ["reroll"], ["feed", 1, 5], ["move", 4, 5]], expected: "win" },
    { actions: [["reroll"], ["feed", 2, 2], ["reroll"], ["feed", 1, 3]], expected: "win" },
  ],
};

export async function captureMatchScenes(startSession, makeHelpers, simSession, projection) {
  const report = await captureBattleOpenings(startSession, makeHelpers, simSession, projection);
  const dice = new Set();
  const battle = 'Stage/BattleFront/', shop = 'Stage/ShopFront/', hud = 'Stage/TopHud/';
  const result = 'Stage2/SettlementFront/', overlay = 'Stage2/Overlays/';
  for (const [mode, turns] of Object.entries(routes)) {
    const session = startSession('mobile-16-9');
    let view = 'lobby';
    const useView = next => { view = next; };
    const helpers = makeHelpers(session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
    const { click, checkPaint, readPaint, readText, findControl, auditAndCapture, startNamedBattle, finishBattleCurtain } = helpers;
    let wideShelfShot;
    const painted = role => readPaint()(role);
    const frame = n => { for (let i = 0; i < n; i++) simSession.stepPlay(session, 1 / 60); };
    const capture = async (tag, label) => report.push(await auditAndCapture(
      `sim-${mode}-${tag}-1280x720.png`, `${mode} ${label} (1280x720)`));
    click('Stage/LobbyFront/' + (mode === 'arena' ? 'BtnArenaHit' : 'BtnRoomHit'));
    useView('shop');
    click(shop + 'BtnCoachSkipHit');
    const seen = new Set();
    function playShopTurn(actions, round) {
      for (const [kind, slot, target] of actions) {
        if (kind === 'reroll') { click(shop + 'BtnRerollHit'); continue; }
        if (kind === 'move') {
          click(`Stage/TeamFront/Team${slot}/Hit`);
          click(`Stage/TeamFront/Team${target}/Hit`);
          continue;
        }
        const before = Number(readText(hud + 'GoldVal'));
        const source = kind === 'feed' ? `Stage/OfferFront/Food${slot}/Hit` : `Stage/OfferFront/Offer${slot}/Hit`;
        click(source);
        click(target === null ? source : `Stage/TeamFront/Team${target}/Hit`);
        assert.ok(Number(readText(hud + 'GoldVal')) < before, `${mode} R${round} ${kind} ${slot}→${target}`);
      }
    }
    async function captureFirstImpact() {
      const impact = findControl(battle + 'ImpactOuter');
      for (let f = 0; f < 260 && !impact.visible; f++) frame(1);
      checkPaint(battle + 'ImpactOuter');
      if (mode === 'arena') {
        for (let f = 1; f <= 8; f++) {
          await capture('impact-' + String(f).padStart(2, '0'), 'Impact sequence ' + f);
          if (f < 8) frame(6);
        }
      } else await capture('battle-impact', 'First round impact');
    }
    async function verifySettlement(round, expected) {
      const title = readText(result + 'ResultTitle');
      const final = round === turns.length;
      const outcome = { win: '本轮胜利', draw: '本轮平局', loss: '本轮落败', bye: '本轮轮空' };
      assert.equal(title, final ? (mode === 'arena' ? '十胜夺冠！' : '八人锦标赛夺冠！') : outcome[expected],
        `${mode} round ${round}`);
      checkWinCount(checkPaint);
      if (mode === 'solo_room') checkRankCups(helpers);
      if (expected === 'win' && !(final && mode === 'solo_room')) {
        for (const part of ['Handles', 'Foot', '']) checkPaint(result + 'VictoryCup' + part);
      }
      if (!final && expected === 'loss' && mode === 'solo_room') {
        assert.equal(checkPaint('Stage2/StandingsCrown').imageId, 102034);
      }
      if (final) {
        await capture('champion', title);
        if (mode === 'solo_room') {
          click(result + 'BtnFastForwardHit');
          assert.match(readText('Stage2/StandingsTable/Row1Text'), /我/u);
          checkRankCups(helpers, simSession.paintList(session));
          await capture('champion-standings', 'Champion expanded standings');
        }
      } else {
        if (!seen.has(expected)) {
          if (expected === 'bye') assert.equal(findControl(result + 'BtnReplayHit').active, false);
          await capture('settlement-' + expected, title);
          seen.add(expected);
        }
        click(result + 'BtnNextRoundHit');
        frame(24);
        useView('shop');
        if (round >= 2 && round <= 10 && round % 2 === 0) click(overlay + 'BtnCloseHit');
      }
    }
    for (const [index, { actions, expected }] of turns.entries()) {
      const round = index + 1;
      assert.equal(readText(hud + 'RoundVal'), `第${round}轮`);
      report.push(...await captureShelfDice(dice, mode, round, session, simSession, helpers));
      if (round === 8 && mode === 'solo_room') {
        click(hud + 'BtnStandingsHit');
        const living = readText(overlay + 'NamePreviewText');
        assert.match(living, /存活 [1-7]\/8/u);
        checkRankCups(helpers, simSession.paintList(session));
        await capture('standings-survivors', living);
        click(overlay + 'BtnCloseHit');
      }
      if (!wideShelfShot) {
        wideShelfShot = await captureWideShelf(mode, session, helpers, simSession);
        if (wideShelfShot) report.push(wideShelfShot);
      }
      playShopTurn(actions, round);
      if (round === 1) startNamedBattle(mode);
      else {
        click(shop + 'BtnBattleHit');
        useView('settlement');
        const modeLabel = mode === 'arena' ? '单人竞技场' : '本地八席吃鸡';
        if (!painted(result + 'ModeBadge')?.text?.includes(modeLabel)) {
          useView('battle');
          finishBattleCurtain();
        }
      }
      if (view === 'battle') {
        if (round === 1) await captureFirstImpact();
        click(battle + 'BtnSkipHit');
        useView('settlement');
      }
      await verifySettlement(round, expected);
    }
    assert.ok(wideShelfShot, mode + ' needs a full-team related shelf capture');
    simSession.stopPlay(session);
  }
  for (const kind of ['pet', 'food']) {
    for (let tier = 1; tier <= 6; tier++) assert.ok(dice.has(kind + '-' + tier), 'missing ' + kind + ' shelf tier ' + tier);
  }
  report.push(...await captureAbilityCards(startSession, makeHelpers, simSession, projection));
  return report;
}

export function playMatchToTerminal(helpers, mode, needsName) {
  const { readPaint, click, readText, startNamedBattle, checked } = helpers;
  const settlement = 'Stage2/SettlementFront/';
  const shopBattle = 'Stage/ShopFront/BtnBattleHit';
  for (let attempt = 0; attempt < 50; attempt++) {
    let projected = readPaint();
    if (!projected(settlement + 'ModeBadge') && !projected('Stage/BattleFront/PlayerTag')) {
      const vacancy = [1, 2, 3, 4, 5].find(i => !projected(`Stage/TeamFront/Team${i}/AtkVal`));
      if (vacancy && Number(readText('Stage/TopHud/GoldVal')) >= 3) {
        click('Stage/OfferFront/Offer1/Hit');
        click(`Stage/TeamFront/Team${vacancy}/Hit`);
      }
      if (needsName) {
        startNamedBattle(mode);
        needsName = false;
      } else {
        click(shopBattle);
      }
      projected = readPaint();
    }
    if (projected('Stage/BattleFront/PlayerTag')) {
      click('Stage/BattleFront/BtnSkipHit');
      projected = readPaint();
    }
    assert.ok(projected(settlement + 'ModeBadge'), 'battle must progress to painted settlement');
    if (readText(settlement + 'BtnNextRoundLabel') === '再来一局') {
      checked('terminal', settlement + 'ResultTitle');
      if (mode === 'solo_room') {
        click(settlement + 'BtnFastForwardHit');
        checked('room_final_standings', 'Stage2/StandingsTable/Row1Rank');
        click('Stage2/Overlays/BtnCloseHit');
      }
      click(settlement + 'BtnNextRoundHit');
      assert.match(readText('Stage/TopHud/RoundVal'), /第1轮/);
      assert.equal(readText('Stage/TopHud/GoldVal'), '10');
      checked('terminal_restart', 'Stage/TopHud/RoundVal');
      return;
    }
    click(settlement + 'BtnNextRoundHit');
  }
  assert.fail(`${mode} failed to complete a match within 50 more rounds`);
}
