import assert from 'node:assert/strict';
import { checkTransportLayout } from './battle-controls.mjs';
import { turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

const shop = 'Stage/ShopFront/';
const battle = 'Stage/BattleFront/';
const overlay = 'Stage2/Overlays/';

function pickLongName(h) {
  const words = roles => roles.map(role => {
    const stem = overlay + 'SettingsBody/Toggle' + role;
    return { text: h.readText(stem + 'Label'), hit: stem + 'Hit' };
  }).sort((a, b) => b.text.length - a.text.length);
  h.click(shop + 'BtnBattleHit');
  const [prefix] = words(['Sound', 'Speed', 'Flash']);
  const [suffix] = words(['Shake', 'Tips', 'Extra']);
  h.click(prefix.hit);
  h.click(suffix.hit);
  const name = prefix.text + suffix.text;
  assert.equal(name.length, 6, 'longest reachable three-character prefix and suffix');
  assert.equal(h.readText(overlay + 'NamePreviewText'), name);
  h.click(overlay + 'NameCommitHit');
  return name;
}

async function captureMode(startSession, makeHelpers, sim, projection, mode, canvasId, canvas) {
  const session = startSession(canvasId);
  let view = 'lobby';
  const useView = value => { view = value; };
  const h = makeHelpers(session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
  const tick = n => { for (let i = 0; i < n; i++) sim.stepPlay(session, 1 / 60); };
  const pictures = [];
  const save = async tag => {
    const shot = await h.auditAndCapture('sim-' + mode + '-opening-' + tag + '-' + canvas + '.png', mode + ' ' + tag);
    pictures.push({ ...shot, interactions: h.semanticEvidence().hits });
  };
  const modeButton = 'Stage/LobbyFront/' + (mode === 'arena' ? 'BtnArenaHit' : 'BtnRoomHit');
  h.click(modeButton);
  useView('shop');
  h.click(shop + 'BtnCoachSkipHit');
  // The second normal run offers a three-character prefix and suffix on both modes.
  h.click('Stage/TopHud/BtnLobbyHit');
  h.click(overlay + 'BtnConfirmHit');
  useView('lobby');
  h.click('Stage/LobbyFront/BtnAbandonHit');
  h.click(overlay + 'BtnConfirmHit');
  h.click(modeButton);
  useView('shop');
  h.click('Stage/OfferFront/Offer1/Hit');
  h.click('Stage/TeamFront/Team1/Hit');
  const name = pickLongName(h);
  useView('battle');
  h.finishBattleCurtain(true);
  const read = role => h.readPaint()(battle + role);
  const left = () => {
    assert.equal(read('PlayerTag').text, name);
    assert.equal(read('EnemyTag'), null);
    assert.equal(read('Pop4'), null);
    const painted = h.readPaint();
    for (const hidden of ['Stage/TopHud/GoldBg', 'Stage/TopHud/LivesBg', battle + 'EnemyRoundVal', battle + 'PlayerSide']) {
      assert.equal(painted(hidden), null, hidden);
    }
    assert.equal(h.readText('Stage/TopHud/RoundVal'), '1');
    assert.ok(painted('Stage/TopHud/RoundVal'));
  };
  const both = () => {
    for (const role of ['PlayerTag', 'EnemyTag', 'Pop4']) {
      const paint = read(role);
      assert.ok(paint.textLayout.fits && paint.textLayout.visibleLineCount === 1, role);
    }
    assert.equal(h.readText(battle + 'Pop4'), 'VS');
    for (const [name, round] of [['PlayerTag', 'Stage/TopHud/RoundVal'], ['EnemyTag', battle + 'EnemyRoundVal']]) {
      assert.ok(h.readPaint()(round));
      const plate = h.screenRect(h.findControl(battle + name));
      const counter = h.screenRect(h.findControl(round));
      assert.ok(counter.top < plate.bottom && counter.cx > plate.left && counter.cx < plate.right, round);
    }
  };
  left();
  await save('left');
  tick(10);
  assert.ok(read('Pop4'));
  assert.equal(read('EnemyTag'), null);
  await save('versus');
  tick(22);
  both();
  await save('both');
  tick(20);
  const fadeAlpha = read('PlayerTag').fontColor >>> 24;
  assert.ok(fadeAlpha > 0 && fadeAlpha < 255);
  await save('fade');
  tick(8);
  assert.doesNotMatch(read('Pop4')?.text || '', /VS/);
  h.checkPaint('Stage/TopHud/GoldBg');
  h.checkPaint('Stage/TopHud/LivesBg');
  await save('play');
  h.click('Stage/TopHud/BtnLobbyHit');
  h.click('Stage2/BattleMenu/BtnBattleReplayHit');
  left();
  await save('replay-left');
  tick(32);
  both();
  await save('replay-both');
  tick(28);
  assert.doesNotMatch(read('Pop4')?.text || '', /VS/);
  await save('replay-play');
  sim.stopPlay(session);
  return pictures;
}

async function captureAspectTransport(startSession, makeHelpers, sim, projection, mode, canvasId) {
  const session = startSession(canvasId);
  let view = 'lobby';
  const h = makeHelpers(session, role => turtleSoloControlPath(projection, view, role),
    value => { view = value; }, () => view);
  h.click('Stage/LobbyFront/' + (mode === 'arena' ? 'BtnArenaHit' : 'BtnRoomHit'));
  view = 'shop';
  h.click(shop + 'BtnCoachSkipHit');
  h.click('Stage/OfferFront/Offer1/Hit');
  h.click('Stage/TeamFront/Team1/Hit');
  h.startNamedBattle(mode);
  checkTransportLayout(session, sim, h);
  const { canvasWidth, canvasHeight } = sim.playSnapshot(session);
  const shot = await h.auditAndCapture(`sim-${mode}-battle-transport-${canvasWidth}x${canvasHeight}.png`, mode + ' transport');
  h.click(battle + 'BtnPauseHit');
  assert.equal(h.readText(battle + 'BtnPauseLabel'), '继续');
  const interactions = h.semanticEvidence().hits;
  sim.stopPlay(session);
  return { ...shot, interactions };
}

export async function captureBattleOpenings(startSession, makeHelpers, sim, projection) {
  const captures = [];
  for (const mode of ['arena', 'solo_room']) {
    for (const [canvasId, canvas] of [['mobile-16-9', '1280x720'], ['pc-16-9', '1600x900']]) {
      captures.push(...await captureMode(startSession, makeHelpers, sim, projection, mode, canvasId, canvas));
    }
    for (const canvasId of ['mobile-4-3', 'mobile-19.5-9']) {
      captures.push(await captureAspectTransport(startSession, makeHelpers, sim, projection, mode, canvasId));
    }
  }
  return captures;
}
