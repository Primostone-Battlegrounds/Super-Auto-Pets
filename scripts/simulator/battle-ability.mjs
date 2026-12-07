import assert from 'node:assert/strict';
import { turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

const shop = 'Stage/ShopFront/', battle = 'Stage/BattleFront/';
const tip = shop + 'Tooltip/';

async function run(startSession, makeHelpers, sim, projection, mode) {
  const session = startSession('mobile-16-9');
  let view = 'lobby';
  const useView = next => { view = next; };
  const h = makeHelpers(session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
  const tick = n => { for (let i = 0; i < n; i++) sim.stepPlay(session, 1 / 60); };
  const pictures = [];
  let cursor = 0;
  const snapshot = async (at, tag, animal, text, onLeft) => {
    tick(at - cursor);
    cursor = at;
    const read = h.readPaint();
    const header = read(tip + 'Header');
    if (animal) {
      assert.equal(header.text, animal);
      assert.match(read(tip + 'Body').text, text);
      assert.equal(h.screenRect(h.findControl(tip + 'Header')).cx < 640, onLeft);
      assert.ok(read('Stage2/ShopDetail/Layer1') && read(tip + 'PreviewPortrait/Layer1'));
      assert.equal(read(tip + 'TipCoinVal'), null);
    } else assert.equal(header, null);
    if (tag.endsWith('projectile')) assert.ok(read(battle + 'ProjCore'));
    if (tag.endsWith('damage')) assert.ok([1, 2, 3, 4].some(i => /−\d/.test(read(battle + 'Pop' + i)?.text)));
    const shot = await h.auditAndCapture('sim-' + mode + '-ability-' + tag + '-1280x720.png', mode + ' ' + tag);
    pictures.push({ ...shot, interactions: h.semanticEvidence().hits });
  };
  const arena = mode === 'arena';
  h.click('Stage/LobbyFront/' + (arena ? 'BtnArenaHit' : 'BtnRoomHit'));
  useView('shop');
  h.click(shop + 'BtnCoachSkipHit');
  for (const [offer, target] of [[arena ? 3 : 2, 2], [1, 1]]) {
    h.click('Stage/OfferFront/Offer' + offer + '/Hit');
    h.click('Stage/TeamFront/Team' + target + '/Hit');
  }
  h.startNamedBattle(mode, true);
  sim.injectPlayPointer(session, 'move', 8, 8);
  await snapshot(68, 'cast', '蚊子', /战斗开始/, arena);
  await snapshot(86, 'projectile', '蚊子', /1 点伤害/, arena);
  await snapshot(99, 'damage', '蚊子', /1 点伤害/, arena);
  await snapshot(138, 'plain-damage');
  await snapshot(arena ? 282 : 287, 'faint-summon', '蟋蟀', /阵亡.*僵尸蟋蟀/, !arena);
  h.click('Stage/TopHud/BtnLobbyHit');
  assert.equal(h.readPaint()(tip + 'Header'), null);
  h.click('Stage2/BattleMenu/BtnBattleReplayHit');
  assert.equal(h.readPaint()(tip + 'Header'), null);
  cursor = 0;
  await snapshot(86, 'replay-projectile', '蚊子', /1 点伤害/, arena);
  await snapshot(99, 'replay-damage', '蚊子', /1 点伤害/, arena);
  sim.stopPlay(session);
  return pictures;
}

export async function captureAbilityCards(startSession, makeHelpers, sim, projection) {
  const arena = await run(startSession, makeHelpers, sim, projection, 'arena');
  const room = await run(startSession, makeHelpers, sim, projection, 'solo_room');
  return [...arena, ...room];
}
