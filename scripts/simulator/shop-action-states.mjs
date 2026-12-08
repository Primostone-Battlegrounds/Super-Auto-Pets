import { captureFormationDrag, captureFormationLevels, captureTeamSourceDrag } from './formation-drag.mjs';
export { captureHeldFood } from './formation-drag.mjs';
import assert from 'node:assert/strict';
import { captureShelfTooltips, shelfGeometry } from './shelf-tooltips.mjs';
import { checkShelfDiePixels } from './shelf-dice.mjs';
import { turtleInterface, turtleScript } from '../../platform/turtle-native.mjs';
import { buildTurtleSoloLayout, turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

// Tier three adds salad bowl, whose action uses the item directly on the team.
async function captureAutoFood(startSession, makeHelpers, simSession, projection, mode, canvasId, canvas) {
  const session = startSession(canvasId);
  let view = 'lobby';
  const useView = next => { view = next; };
  const { click, checkPaint, readText, startNamedBattle, finishBattleCurtain, auditAndCapture, semanticEvidence } =
    makeHelpers(session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
  const shop = 'Stage/ShopFront/';
  const hud = 'Stage/TopHud/';
  const settle = 'Stage2/SettlementFront/';
  const team = i => `Stage/TeamFront/Team${i}/Hit`;
  const buy = (offer, target) => {
    click(`Stage/OfferFront/Offer${offer}/Hit`);
    click(team(target));
  };
  click('Stage/LobbyFront/' + (mode === 'arena' ? 'BtnArenaHit' : 'BtnRoomHit'));
  useView('shop');
  buy(1, 1);
  click('Stage/OfferFront/Food1/Hit');
  click(team(1));
  buy(2, 2);
  for (let round = 1; round < 5; round++) {
    if (round === 1) startNamedBattle(mode);
    else {
      buy(1, round + 1);
      click(shop + 'BtnBattleHit');
      useView('battle');
      finishBattleCurtain();
    }
    click('Stage/BattleFront/BtnSkipHit');
    useView('settlement');
    click(settle + 'BtnNextRoundHit');
    for (let i = 0; i < 24; i++) simSession.stepPlay(session, 1 / 60);
    useView('shop');
    if (round === 2 || round === 4) click('Stage2/Overlays/BtnCloseHit');
  }
  assert.equal(readText(hud + 'RoundVal'), '第5轮');
  const rolls = mode === 'arena' ? 1 : 4;
  for (let i = 0; i < rolls; i++) click(shop + 'BtnRerollHit');
  click('Stage/OfferFront/Food2/Hit');
  assert.equal(checkPaint(shop + 'Tooltip/Header').text, '沙拉碗');
  assert.equal(readText(shop + 'BtnCtxActionLabel'), '冻结');
  const shot = await auditAndCapture(`sim-${mode}-shop-use-food-${canvas}.png`, `${mode} 使用群体食物 (${canvas})`);
  const balance = Number(readText(hud + 'GoldVal'));
  const attackSum = () => [1, 2, 3, 4, 5].reduce(
    (sum, slot) => sum + Number(readText(`Stage/TeamFront/Team${slot}/AtkVal`)), 0,
  );
  const before = attackSum();
  click('Stage/OfferFront/Food2/Hit');
  assert.equal(Number(readText(hud + 'GoldVal')), balance - 3);
  assert.equal(attackSum(), before + 2, 'salad buffs two real team members');
  const interactions = semanticEvidence().hits;
  simSession.stopPlay(session);
  return { ...shot, interactions };
}

// Selling a level-two pigeon makes two free crumbs. With the normal food still
// on the shelf, the third item is reachable on the next page on the release seed.
export async function captureShopActionStates(startSession, makeHelpers, simSession) {
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const captures = await captureShelfTooltips(startSession, makeHelpers, simSession, projection);
  for (const mode of ['arena', 'solo_room']) {
    const xpSession = startSession('mobile-16-9');
    let xpView = 'lobby';
    const useXpView = value => { xpView = value; };
    const xpHelpers = makeHelpers(xpSession, role => turtleSoloControlPath(projection, xpView, role), useXpView, () => xpView);
    captures.push(...await captureFormationLevels(xpSession, simSession, mode, xpHelpers, useXpView));
    simSession.stopPlay(xpSession);
    for (const [canvasId, canvas] of [['pc-16-9', '1600x900'], ['mobile-16-9', '1280x720']]) {
      const session = startSession(canvasId);
      let view = 'lobby';
      const useView = next => { view = next; };
      const helpers = makeHelpers(session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
      const { click, checkPaint, readText, readPaint, findControl, screenRect, auditAndCapture, startNamedBattle, semanticEvidence } = helpers;
      const shop = 'Stage/ShopFront/';
      const hud = 'Stage/TopHud/';
      const offer = i => `Stage/OfferFront/Offer${i}/Hit`;
      const action = shop + 'BtnCtxAction';
      const pigeon = 'Stage/TeamFront/Team1/Hit';
      const capture = async (tag, role) => {
        checkPaint(role);
        const shot = await auditAndCapture(`sim-${mode}-${tag}-${canvas}.png`, `${mode} ${tag} (${canvas})`);
        captures.push({ ...shot, interactions: semanticEvidence().hits });
        return shot;
      };
      const reroll = () => click(shop + 'BtnRerollHit');
      const buyPigeon = i => {
        click(offer(i));
        assert.equal(checkPaint(shop + 'Tooltip/Header').text, '鸽子');
        click(pigeon);
      };
      click('Stage/LobbyFront/' + (mode === 'arena' ? 'BtnArenaHit' : 'BtnRoomHit'));
      useView('shop');
      click(shop + 'BtnCoachSkipHit');
      assert.equal(readPaint()(action + 'Label'), null);
      await captureFormationDrag(session, simSession, { findControl, screenRect, checkPaint, readPaint,
        capture: () => capture('formation-drag', 'Stage/TeamFront/Team1/PerkIcon') });
      click(offer(1));
      assert.equal(readPaint()(shop + 'BtnCtxPrimaryBg'), null);
      assert.equal(readText(action + 'Label'), '冻结');
      await capture('shop-freeze', action + 'Label');
      click(action + 'Hit');
      const ice = 'Stage/OfferFront/Offer1/FreezeIcon';
      assert.equal(checkPaint(ice).imageId, 105020);
      click(offer(1));
      assert.equal(readText(action + 'Label'), '解冻');
      const frozen = await capture('shop-pet-frozen', ice);
      if (canvas === '1280x720') await checkShelfDiePixels(frozen, 'Stage/OfferFront/Offer1/TierDie', 1, helpers);
      click(action + 'Hit');
      assert.equal(readPaint()(ice), null);
      if (mode === 'arena') {
        reroll();
        buyPigeon(3);
        await captureTeamSourceDrag(session, simSession, helpers, capture);
        for (let i = 0; i < 3; i++) reroll();
      } else {
        buyPigeon(1);
        await captureTeamSourceDrag(session, simSession, helpers, capture);
        reroll();
        buyPigeon(2);
      }
      startNamedBattle(mode);
      click('Stage/BattleFront/BtnSkipHit');
      useView('settlement');
      click('Stage2/SettlementFront/BtnNextRoundHit');
      for (let i = 0; i < 24; i++) simSession.stepPlay(session, 1 / 60);
      useView('shop');
      assert.equal(readText(hud + 'RoundVal'), '第2轮');
      if (mode === 'arena') {
        reroll();
        buyPigeon(1);
        for (let i = 0; i < 3; i++) reroll();
        buyPigeon(3);
      } else {
        buyPigeon(2);
      }
      const reward = 'Stage/OfferFront/Reward1/Hit';
      const rewardRect = screenRect(findControl(reward));
      const pointer = (type, x, y) => simSession.injectPlayPointer(session, type, x, y);
      const step = () => simSession.stepPlay(session, 1 / 60);
      pointer('move', rewardRect.cx, rewardRect.cy);
      step();
      const rewardName = checkPaint(shop + 'Tooltip/Header').text;
      shelfGeometry(session, helpers, reward, 'near');
      await capture('shop-reward-hover', shop + 'Tooltip/Header');
      pointer('down', rewardRect.cx, rewardRect.cy);
      pointer('move', rewardRect.cx - 22, rewardRect.cy + 18);
      step();
      assert.equal(checkPaint(shop + 'Tooltip/Header').text, rewardName);
      shelfGeometry(session, helpers, reward);
      await capture('shop-reward-held', shop + 'Tooltip/Header');
      pointer('move', 8, 8);
      pointer('up', 8, 8);
      step();
      assert.equal(readPaint()(shop + 'Tooltip/Header'), null, 'cancelled reward drag left a card');
      click(reward);
      shelfGeometry(session, helpers, reward);
      assert.equal(checkPaint(shop + 'Tooltip/TipCoinVal').text, '3');
      assert.equal(readText(action + 'Label'), '冻结');
      await capture('shop-reward', action + 'Label');
      const balance = Number(readText(hud + 'GoldVal'));
      click(action + 'Hit');
      click(reward);
      assert.equal(readText(action + 'Label'), '解冻');
      assert.equal(checkPaint('Stage/OfferFront/Reward1/CoinIcon').imageId, 105020);
      await capture('shop-unfreeze', action + 'Label');
      click(action + 'Hit');
      assert.equal(checkPaint('Stage/OfferFront/Reward1/CoinIcon').imageId, 105077);
      assert.equal(Number(readText(hud + 'GoldVal')), balance);
      click(reward);
      click('Stage/TeamFront/Team2/Hit');
      if (balance >= 3) {
        assert.equal(Number(readText(hud + 'GoldVal')), balance - 3);
        checkPaint('Stage/TeamFront/Team2/AtkVal');
      } else {
        assert.equal(Number(readText(hud + 'GoldVal')), balance);
        assert.equal(readPaint()('Stage/TeamFront/Team2/AtkVal'), null);
        assert.match(checkPaint(shop + 'ToastBar').text, /金币|金钱/);
        click(reward);
      }
      click(pigeon);
      assert.equal(readText(action + 'Label'), '出售 +2');
      await capture('shop-sell', action + 'Label');
      const beforeSale = Number(readText(hud + 'GoldVal'));
      click(action + 'Hit');
      assert.equal(Number(readText(hud + 'GoldVal')), beforeSale + 2);
      assert.equal(readPaint()('Stage/TeamFront/Team1/AtkVal'), null);
      await capture('shop-food-page-one', shop + 'BtnFoodNextLabel');
      if (mode === 'arena') {
        click(reward);
        shelfGeometry(session, helpers, reward);
      }
      click(shop + 'BtnFoodNextHit');
      click('Stage/OfferFront/Food1/Hit');
      assert.equal(checkPaint(shop + 'Tooltip/Header').text, '面包屑');
      shelfGeometry(session, helpers, 'Stage/OfferFront/Food1/Hit');
      assert.equal(checkPaint(shop + 'Tooltip/TipCoinVal').text, '免费');
      assert.equal(checkPaint('Stage/OfferFront/Food1/TopRight').text, '免费');
      const freeFood = await capture('shop-food-page-two', shop + 'Tooltip/Header');
      if (canvas === '1280x720') await checkShelfDiePixels(freeFood, 'Stage/OfferFront/Food1/TierDie', 1, helpers);
      simSession.stopPlay(session);
      captures.push(await captureAutoFood(startSession, makeHelpers, simSession, projection, mode, canvasId, canvas));
    }
  }
  return captures;
}

// Reproduce the baseline shop input sequence so the end-turn coach pulse is sampled at the same frame.
export async function captureMasterPhase(session, makeHelpers, mode, modeButton, canvas, projection) {
  let view = 'lobby';
  const { click, auditAndCapture } = makeHelpers(session, role => turtleSoloControlPath(projection, view, role),
    next => { view = next; }, () => view);
  click('Stage/LobbyFront/BtnExitHit');
  click('Stage2/Overlays/BtnCloseHit');
  click('Stage/LobbyFront/' + modeButton);
  view = 'shop';
  click('Stage/OfferFront/Offer1/Hit');
  click('Stage/TeamFront/Team1/Hit');
  click('Stage/OfferFront/Food1/Hit');
  if (mode === 'solo_room') {
    click('Stage/TopHud/BtnStandingsHit');
    click('Stage2/Overlays/BtnCloseHit');
  }
  click('Stage/TeamFront/Team1/Hit');
  click('Stage/OfferFront/Offer2/Hit');
  click('Stage/TeamFront/Team2/Hit');
  return auditAndCapture(`sim-${mode}-shop-master-${canvas}.png`, mode + ' baseline shop pulse phase');
}
