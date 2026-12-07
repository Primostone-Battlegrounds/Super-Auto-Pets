import assert from 'node:assert/strict';
import { turtleInterface, turtleScript } from '../../platform/turtle-native.mjs';
import { buildTurtleSoloLayout, turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

// Replay the Owner's round-three inspection using the released arena seed and player input.
export async function captureRoundThreeTeamTooltips(startSession, makeHelpers, simSession) {
  const captures = [];
  const { projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  const canvases = [
    ['pc-16-9', '1600x900'], ['mobile-16-9', '1280x720'],
    ['mobile-19.5-9', '1560x720', true], ['mobile-4-3', '1280x960', true],
  ];
  for (const [canvasId, canvas, testEdges] of canvases) {
    const session = startSession(canvasId);
    let view = 'lobby';
    const useView = next => { view = next; };
    const { click, readText, checkPaint, findControl, screenRect, auditAndCapture, startNamedBattle, finishBattleCurtain } =
      makeHelpers(session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
    const offer = i => `Stage/OfferFront/Offer${i}/Hit`;
    const team = i => `Stage/TeamFront/Team${i}/Hit`;
    const shop = 'Stage/ShopFront/';
    const tip = shop + 'Tooltip/';
    const step = () => simSession.stepPlay(session, 1 / 60);
    click('Stage/LobbyFront/BtnArenaHit');
    useView('shop');
    click(shop + 'BtnCoachSkipHit');
    click(shop + 'BtnRerollHit');
    for (const slot of [1, 2]) {
      click(offer(slot));
      click(team(slot));
    }
    for (const round of [1, 2]) {
      if (round === 1) startNamedBattle();
      else {
        click(shop + 'BtnBattleHit');
        useView('battle');
        finishBattleCurtain();
      }
      click('Stage/BattleFront/BtnSkipHit');
      useView('settlement');
      click('Stage2/SettlementFront/BtnNextRoundHit');
      for (let i = 0; i < 24; i++) step();
      useView('shop');
    }
    click('Stage2/Overlays/BtnCloseHit');
    assert.equal(readText('Stage/TopHud/RoundVal'), '第3轮');
    assert.match(readText('Stage/TopHud/TierVal'), /2/);
    for (const [slot, species, tag, effect] of [
      [1, '马', 'horse', /友军入场.*临时获得.*\+1 攻击/u],
      [2, '蚂蚁', 'ant', /阵亡.*随机一名友军.*攻\+1 命\+1/u],
    ]) {
      const hit = findControl(team(slot));
      const rect = screenRect(hit);
      let cx = rect.cx;
      if (testEdges) cx = slot === 1 ? rect.left + 3 : rect.right - 3;
      const cy = rect.cy;
      assert.equal(simSession.hitPlayControl(session, cx, cy)?.Id, hit.Id);
      simSession.injectPlayPointer(session, 'move', cx, cy);
      step();
      assert.equal(checkPaint(tip + 'Header').text, species);
      checkPaint(tip + 'TipTierVal');
      assert.equal(readText(tip + 'TipTierVal'), '★1 Lv1');
      assert.equal(checkPaint(tip + 'TipCoinVal').text, '+1');
      assert.match(checkPaint(tip + 'Body').text, effect);
      const rim = checkPaint(tip + 'TipRim');
      assert.ok(rim.left >= 0 && rim.bottom >= 0 && rim.left + rim.width <= session.runtime.canvasWidth
        && rim.bottom + rim.height <= session.runtime.canvasHeight, `Tooltip clipped by ${canvas}`);
      for (const field of ['Header', 'TipCoinVal', 'Body']) {
        const text = checkPaint(tip + field);
        assert.equal(text.fontColor >>> 24, 255, field + ' has transparent ink');
        assert.equal(text.textLayout.visibleLineCount, text.textLayout.lines.length, field + ' has clipped lines');
      }
      captures.push(await auditAndCapture(`sim-arena-owner-${tag}-${canvas}.png`, `第3轮商店2阶 · 己方${species}`));
      if (!testEdges) {
        simSession.injectPlayPointer(session, 'move', 8, 8);
        step();
      }
    }
    if (testEdges) {
      const fields = ['Header', 'TipCoinVal', 'Body'].map(name => findControl(tip + name).Id);
      const assertHidden = () => {
        const { paint } = simSession.playSnapshot(session, { paint: true });
        assert.ok(paint.every(item => !fields.includes(item.id)), 'shop text leaked into the next page');
      };
      click('Stage/TopHud/BtnCodexHit');
      useView('petpedia');
      assertHidden();
      click('Stage2/PetpediaFront/CodexTabs/BtnCloseHit');
      useView('shop');
      click('Stage/TopHud/BtnSettingsHit');
      assertHidden();
      click('Stage2/Overlays/BtnCloseHit');
      click('Stage/TopHud/BtnLobbyHit');
      assertHidden();
      click('Stage2/Overlays/BtnConfirmHit');
      useView('lobby');
      assertHidden();
      click('Stage/LobbyFront/BtnContinueHit');
      useView('shop');
      click(team(2));
      assert.equal(checkPaint(tip + 'Header').text, '蚂蚁');
      assert.equal(checkPaint(tip + 'TipCoinVal').text, '+1');
      assert.match(checkPaint(tip + 'Body').text, /阵亡.*攻\+1 命\+1/u);
    }
    simSession.stopPlay(session);
  }
  return captures;
}
