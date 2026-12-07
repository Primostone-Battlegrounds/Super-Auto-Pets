import assert from 'node:assert/strict';
import { turtleInterface, turtleScript } from '../../platform/turtle-native.mjs';
import { buildTurtleSoloLayout, turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

// Selling a level-two pigeon makes two free crumbs. With the normal food still
// on the shelf, the third item is reachable on the next page on the release seed.
export async function captureShopActionStates(startSession, makeHelpers, simSession) {
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const captures = [];
  for (const mode of ['arena', 'solo_room']) {
    for (const [canvasId, canvas] of [['pc-16-9', '1600x900'], ['mobile-16-9', '1280x720']]) {
      const session = startSession(canvasId);
      let view = 'lobby';
      const useView = next => { view = next; };
      const { click, checkPaint, readText, readPaint, auditAndCapture, startNamedBattle, semanticEvidence } =
        makeHelpers(session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
      const shop = 'Stage/ShopFront/';
      const hud = 'Stage/TopHud/';
      const offer = i => `Stage/OfferFront/Offer${i}/Hit`;
      const action = shop + 'BtnCtxAction';
      const pigeon = 'Stage/TeamFront/Team1/Hit';
      const capture = async (tag, role) => {
        checkPaint(role);
        const shot = await auditAndCapture(`sim-${mode}-${tag}-${canvas}.png`, `${mode} ${tag} (${canvas})`);
        captures.push({ ...shot, interactions: semanticEvidence().hits });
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
      click(offer(1));
      assert.equal(readText(action + 'Label'), '冻结');
      await capture('shop-freeze', action + 'Label');
      click(action + 'Hit');
      const ice = 'Stage/OfferFront/Offer1/FreezeIcon';
      assert.equal(checkPaint(ice).imageId, 105020);
      click(offer(1));
      assert.equal(readText(action + 'Label'), '解冻');
      await capture('shop-pet-frozen', ice);
      click(action + 'Hit');
      assert.equal(readPaint()(ice), null);
      if (mode === 'arena') {
        reroll();
        buyPigeon(3);
        for (let i = 0; i < 3; i++) reroll();
      } else {
        buyPigeon(1);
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
      const primary = shop + 'BtnCtxPrimary';
      click(reward);
      assert.match(checkPaint(primary + 'Label').text, /购买.*3金/);
      assert.equal(readText(action + 'Label'), '冻结');
      await capture('shop-reward', primary + 'Label');
      const balance = Number(readText(hud + 'GoldVal'));
      click(action + 'Hit');
      click(reward);
      assert.equal(readText(action + 'Label'), '解冻');
      await capture('shop-unfreeze', action + 'Label');
      click(action + 'Hit');
      assert.equal(Number(readText(hud + 'GoldVal')), balance);
      if (mode === 'solo_room') {
        click(reward);
        click(primary + 'Hit');
        assert.equal(Number(readText(hud + 'GoldVal')), balance - 3);
        checkPaint('Stage/TeamFront/Team2/AtkVal');
      }
      click(pigeon);
      assert.equal(readText(action + 'Label'), '出售 +2');
      await capture('shop-sell', action + 'Label');
      const beforeSale = Number(readText(hud + 'GoldVal'));
      click(action + 'Hit');
      assert.equal(Number(readText(hud + 'GoldVal')), beforeSale + 2);
      assert.equal(readPaint()('Stage/TeamFront/Team1/AtkVal'), null);
      await capture('shop-food-page-one', shop + 'BtnFoodNextLabel');
      click(shop + 'BtnFoodNextHit');
      click('Stage/OfferFront/Food1/Hit');
      assert.equal(checkPaint(shop + 'Tooltip/Header').text, '面包屑');
      await capture('shop-food-page-two', shop + 'Tooltip/Header');
      simSession.stopPlay(session);
    }
  }
  return captures;
}
