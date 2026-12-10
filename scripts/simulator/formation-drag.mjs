import assert from 'node:assert/strict';

// Hold an affordable shop animal over a real vacant slot, then release on the meadow.
export async function captureFormationDrag(session, sim, { findControl, screenRect, checkPaint, readPaint, capture }) {
  const src = screenRect(findControl('Stage/OfferFront/Offer1/Hit'));
  const target = screenRect(findControl('Stage/TeamFront/Team5/Hit'));
  const pointer = (type, x, y) => sim.injectPlayPointer(session, type, x, y);
  const step = () => sim.stepPlay(session, 1 / 60);
  pointer('move', src.cx, src.cy);
  step();
  const tip = 'Stage/ShopFront/Tooltip/';
  const name = checkPaint(tip + 'Header').text, body = checkPaint(tip + 'Body').text;
  assert.ok(name.trim() && body.trim());
  pointer('down', src.cx, src.cy);
  pointer('move', src.cx + 22, src.cy + 18);
  pointer('move', target.cx, target.cy);
  step();
  const { canvasWidth, canvasHeight } = sim.playSnapshot(session);
  const scale = Math.min(canvasWidth / 1280, canvasHeight / 720);
  for (let i = 1; i <= 5; i++) {
    const stem = 'Stage/TeamFront/Team' + i;
    const arrow = checkPaint(stem + '/PerkIcon');
    const pad = checkPaint('Stage/UnitBases/TeamPad' + i);
    const marker = screenRect(findControl(stem + '/PerkIcon'));
    const hit = screenRect(findControl(stem + '/Hit'));
    assert.equal(arrow.imageId, 100110);
    assert.equal(pad.imageId, 107401);
    const stone = screenRect(findControl('Stage/UnitBases/TeamPad' + i));
    // The five original flat stones have 96-pixel pitch and an 88-by-50 neutral face.
    assert.ok(Math.abs(hit.cx - (canvasWidth / 2 + (2 - i) * 96 * scale)) < 1);
    assert.ok(Math.abs(stone.cx - hit.cx) < 1 && Math.abs(stone.cy - (canvasHeight / 2 + 61 * scale)) < 1);
    assert.ok(stone.w >= 88 * scale && stone.w <= 92 * scale && stone.h >= 50 * scale && stone.h <= 56 * scale);
    assert.ok(Math.abs(marker.cx - hit.cx) < 1 && marker.bottom > hit.cy);
  }
  const subject = findControl('Stage2/ShopDetail');
  const activeLayers = holder => holder.children.filter(node => node.name.startsWith('Layer') && node.visible && node.active);
  const silhouettes = findControl('Stage/PortraitPool').children.filter(holder => {
    const layers = activeLayers(holder);
    return holder.visible && layers.length > 5 && layers.every(node => (node.imageColor & 0xffffff) === 0x161716);
  });
  assert.equal(silhouettes.length, 1, 'only the picked pet leaves a silhouette');
  assert.ok(Math.abs(screenRect(silhouettes[0]).cx - src.cx) < 1);
  assert.ok(activeLayers(subject).some(node => (node.imageColor & 0xffffff) !== 0x161716));
  const related = readPaint()(tip + 'PreviewDesc');
  if (related) {
    const main = screenRect(subject), rim = screenRect(findControl(tip + 'TipRim'));
    assert.ok(main.cx > rim.left && main.cx < rim.right, 'main portrait must stay on the held related card');
    const relatedSlot = findControl(tip + 'PreviewPortrait');
    assert.ok(activeLayers(relatedSlot).length > 5, 'related item keeps its own portrait');
  }
  const portraitHolders = [subject, ...findControl('Stage/PortraitPool').children];
  assert.ok(portraitHolders.some(holder => holder.visible && Math.abs(screenRect(holder).cx - target.cx) < 1
    && activeLayers(holder).some(node => (node.imageColor & 0xffffff) !== 0x161716)), 'colour portrait follows the pointer');
  assert.equal(checkPaint(tip + 'Header').text, name);
  assert.equal(checkPaint(tip + 'Body').text, body);
  const rim = screenRect(findControl(tip + 'TipRim'));
  const front = screenRect(findControl('Stage/TeamFront/Team1/Hit'));
  assert.ok(rim.left > front.right && rim.left > target.right, 'held card clears all five targets');
  await capture('formation-drag', '五个合法空槽和拖起源位剪影');
  pointer('move', src.cx, src.cy + (target.cy - src.cy) * 0.5);
  pointer('up', 8, 8);
  step();
  for (let i = 1; i <= 5; i++) assert.equal(readPaint()('Stage/TeamFront/Team' + i + '/PerkIcon'), null);
  assert.equal(subject.visible, false);
}

export async function captureTeamSourceDrag(session, sim, h, capture) {
  const team = i => 'Stage/TeamFront/Team' + i;
  const pad = i => 'Stage/UnitBases/TeamPad' + i;
  const rect = role => h.screenRect(h.findControl(role));
  const source = rect(team(1) + '/Hit');
  const target = rect(team(5) + '/Hit');
  const pointer = (type, at) => sim.injectPlayPointer(session, type, at.cx, at.cy);
  const step = () => sim.stepPlay(session, 1 / 60);
  const badges = ['LvPill', 'PerkIcon', 'AtkFace', 'AtkVal', 'HpFace', 'HpVal'];
  const readBadges = i => badges.map(name => Boolean(h.readPaint()(team(i) + '/' + name)));
  const atRest = readBadges(1);
  const emptyPad = h.checkPaint(pad(5)).imageColor;
  const emptySize = rect(pad(5));
  const holders = () => [h.findControl('Stage2/ShopDetail'), ...h.findControl('Stage/PortraitPool').children];
  const portraitsAt = x => holders().filter(node => node.visible && Math.abs(h.screenRect(node).cx - x) < 1
    && node.children.some(layer => layer.name.startsWith('Layer') && layer.visible && layer.active));
  const movePointer = (from, to) => {
    pointer('down', from);
    pointer('move', {cx: from.cx, cy: from.cy + 22});
    pointer('move', to);
    step();
  };

  assert.ok(atRest[0] && atRest[2] && atRest[4] && portraitsAt(source.cx).length >= 1);
  await capture('formation-team-before', team(1) + '/LvPill');
  const tip = 'Stage/ShopFront/Tooltip/';
  pointer('move', source);
  step();
  const sourceName = h.checkPaint(tip + 'Header').text;
  const sourceBody = h.checkPaint(tip + 'Body').text;
  movePointer(source, target);
  assert.deepEqual(readBadges(1), badges.map(() => false));
  assert.equal(h.checkPaint(pad(1)).imageColor, emptyPad);
  assert.equal(rect(pad(1)).w, emptySize.w);
  assert.equal(rect(pad(1)).h, emptySize.h);
  assert.equal(portraitsAt(source.cx).length, 0, 'team source has no portrait or silhouette');
  assert.ok(portraitsAt(target.cx).length >= 1, 'lifted team portrait follows the pointer');
  assert.equal(h.checkPaint(team(5) + '/PerkIcon').imageId, 100110);
  assert.equal(h.checkPaint(tip + 'Header').text, sourceName);
  assert.equal(h.checkPaint(tip + 'Body').text, sourceBody);
  const dock = rect(tip + 'TipRim');
  for (let i = 1; i <= 5; i++) {
    assert.ok(dock.left > rect(team(i) + '/Hit').right, 'held team card clears destination ' + i);
    if (h.readPaint()(team(i) + '/PerkIcon')) {
      assert.ok(dock.left > rect(team(i) + '/PerkIcon').right, 'held team card clears arrow ' + i);
    }
  }
  await capture('formation-team-held', pad(1));
  pointer('up', {cx: 8, cy: 8});
  step();
  assert.deepEqual(readBadges(1), atRest);
  assert.ok(portraitsAt(source.cx).length >= 1);
  assert.equal(h.readPaint()(tip + 'Header'), null, 'cancelling the team drag clears the operation card');
  await capture('formation-team-cancelled', team(1) + '/LvPill');

  movePointer(source, target);
  pointer('up', target);
  step();
  assert.deepEqual(readBadges(1), badges.map(() => false));
  assert.deepEqual(readBadges(5), atRest);
  await capture('formation-team-moved', team(5) + '/LvPill');

  movePointer(target, source);
  pointer('up', source);
  step();
  assert.deepEqual(readBadges(1), atRest);
}

const arenaRounds = [
  [[1, 2], 0, [2, 1], [1, 3]], [[2, 1], 0, [1, 1], [2, 4]],
  [[2, 1], 0, 0, 0, [3, 1]], [[1, 5], 0, 0, 0, 0, [3, 1]],
];
const roomRounds = [
  [0, 0, 0, [3, 1], 0, [1, 2]], [0, 0, [2, 1], 0, 0, [3, 1]],
  [0, [3, 1], 0, [1, 1]], [[1, 1], 0, [3, 1], [1, 3]],
];

function readGauge(paint) {
  const [rank, track] = paint.textLayout.richLines;
  const digit = rank.runs.at(-1);
  assert.equal(digit.color >>> 0, 0xffffc347);
  const level = Number(digit.text);
  const segments = track.runs.filter(run => run.text !== ' ').map(run => {
    assert.equal(run.text, '▀');
    return run.color >>> 0;
  });
  const full = segments.filter(color => color === 0xffffbe42).length;
  assert.deepEqual(segments, Array.from({ length: level === 1 ? 2 : 3 },
    (_, index) => index < full ? 0xffffbe42 : 0xffa66212));
  return level + '-' + full;
}

// Release-seed routes. Each pair buys an offer into a team slot, zero rerolls the shop.
export async function captureFormationLevels(session, sim, mode, h, useView) {
  const shop = 'Stage/ShopFront/';
  const team = n => 'Stage/TeamFront/Team' + n + '/';
  const offer = n => 'Stage/OfferFront/Offer' + n + '/';
  const seen = new Set();
  const captures = [];
  const tick = n => { for (let i = 0; i < n; i++) sim.stepPlay(session, 1 / 60); };
  const capture = async tag => {
    tick(22);
    sim.injectPlayPointer(session, 'move', 8, 8);
    tick(1);
    const shot = await h.auditAndCapture('sim-' + mode + '-formation-' + tag + '-1280x720.png', mode + ' ' + tag);
    captures.push({ ...shot, interactions: h.semanticEvidence().hits });
  };
  const buy = async ([slot, target]) => {
    h.click(offer(slot) + 'Hit');
    if (target === 1) assert.equal(h.readText(shop + 'Tooltip/Header'), '蚂蚁');
    h.click(team(target) + 'Hit');
    if (target !== 1) return;
    const state = readGauge(h.checkPaint(team(1) + 'LvPill'));
    if (seen.has(state)) return;
    seen.add(state);
    await capture('shop-xp-' + state);
  };
  h.click('Stage/LobbyFront/' + (mode === 'arena' ? 'BtnArenaHit' : 'BtnRoomHit'));
  useView('shop');
  h.click(shop + 'BtnCoachSkipHit');
  const rounds = mode === 'arena' ? arenaRounds : roomRounds;
  for (const [index, moves] of rounds.entries()) {
    for (const move of moves) {
      if (move === 0) h.click(shop + 'BtnRerollHit');
      else await buy(move);
    }
    if (index === 0) h.startNamedBattle(mode);
    else {
      h.click(shop + 'BtnBattleHit');
      useView('battle');
      h.finishBattleCurtain();
    }
    const ally = readGauge(h.checkPaint(team(1) + 'LvPill'));
    assert.equal(ally, [...seen].at(-1));
    const read = h.readPaint();
    const opponents = [1, 2, 3, 4, 5].map(i => read(offer(i) + 'TopLeft')).filter(Boolean);
    for (const mark of opponents) {
      assert.ok(Math.abs(mark.width - 60) < 0.1 && Math.abs(mark.height - 62) < 0.1,
        'enemy level badge must render at its full size after leaving the shop');
    }
    assert.ok(opponents.length > 0);
    opponents.forEach(readGauge);
    await capture('battle-round-' + (index + 1) + '-xp-' + ally);
    if (index === rounds.length - 1) break;
    h.click('Stage/BattleFront/BtnSkipHit');
    useView('settlement');
    h.click('Stage2/SettlementFront/BtnNextRoundHit');
    tick(25);
    useView('shop');
    if (index === 1) h.click('Stage2/Overlays/BtnCloseHit');
  }
  assert.deepEqual([...seen], ['1-0', '1-1', '2-0', '2-1', '2-2', '3-3']);
  return captures;
}

// Inspect the apple while its native drag locks the trajectory onto a real teammate.
export async function captureHeldFood(session, sim, { findControl, screenRect, checkPaint, capture }) {
  const source = screenRect(findControl('Stage/OfferFront/Food1/Hit'));
  const ally = screenRect(findControl('Stage/TeamFront/Team1/Hit'));
  const pointer = (type, x, y) => sim.injectPlayPointer(session, type, x, y);
  const step = () => sim.stepPlay(session, 1 / 60);
  pointer('down', source.cx, source.cy);
  pointer('move', source.cx - 22, source.cy + 18);
  pointer('move', ally.cx, ally.cy);
  step();
  const tip = 'Stage/ShopFront/Tooltip/';
  const rim = screenRect(findControl(tip + 'TipRim'));
  assert.equal(findControl('Stage2/ShopDetail').visible, false, 'held food clears the detached hover portrait');
  assert.equal(checkPaint(tip + 'Header').text, '苹果');
  assert.equal(checkPaint(tip + 'TipCoinVal').text, '3');
  assert.equal(checkPaint(tip + 'Body').text.replace(/\s+/g, ''), '使一只友方动物永久获得攻+1命+1。');
  for (const name of ['SkillGlow1','ProjCore','Dust1','Dust2','EnemyHeartIcon','EnemyWinIcon',
    'EnemyRoundIcon','BtnPrevIcon','BtnPauseIcon','BtnNextIcon','BtnSkipIcon']) {
    const role = 'Stage/BattleFront/' + name;
    assert.equal(checkPaint(role).imageColor >>> 0, 0xff1e1814);
    const rect = screenRect(findControl(role));
    assert.ok(rect.right <= rim.left || rect.top <= rim.bottom || rect.bottom >= rim.top,
      name + ' must clear the held apple description');
  }
  await capture('food-drag-aim', '苹果拖瞄：说明、价格与锁定点线');
  pointer('move', 8, 8);
  pointer('up', 8, 8);
  step();
}

// Compare both legal destinations during the very same paid apple gesture.
export async function captureFoodLockTransfer(session, sim, h, mode, canvas) {
  const team = i => 'Stage/TeamFront/Team' + i + '/';
  const ring = i => 'Stage/BattleFront/SkillGlow' + i;
  for (const i of [1, 2]) {
    h.click('Stage/OfferFront/Offer' + i + '/Hit');
    h.click(team(i) + 'Hit');
  }
  const rect = path => h.screenRect(h.findControl(path));
  const source = rect('Stage/OfferFront/Food1/Hit');
  const tap = (type, x, y) => sim.injectPlayPointer(session, type, x, y);
  const step = () => sim.stepPlay(session, 1 / 60);
  const stats = i => ['AtkVal', 'HpVal'].map(key => Number(h.readText(team(i) + key)));
  const before = [stats(1), stats(2)];
  const gold = () => Number(h.readText('Stage/TopHud/GoldVal'));
  const balance = gold();
  tap('down', source.cx, source.cy);
  tap('move', source.cx - 22, source.cy + 18);
  const shots = [];
  for (const i of [1, 2]) {
    const target = rect(team(i) + 'Hit');
    tap('move', target.cx, target.cy);
    step();
    const locked = h.checkPaint(ring(i)), other = h.checkPaint(ring(3 - i));
    assert.equal(locked.imageId, 106026);
    assert.equal(other.imageId, locked.imageId);
    assert.equal(locked.imageColor >>> 0, 0xff1e1814);
    assert.equal(other.imageColor >>> 0, 0xffffffff);
    assert.equal(rect(ring(1)).w, rect(ring(2)).w);
    for (const direction of ['West', 'East', 'North', 'South']) {
      const role = 'Stage/BattleFront/AimTick' + direction;
      assert.equal(h.checkPaint(role).imageColor >>> 0, locked.imageColor >>> 0);
      const tick = rect(role), center = rect(ring(i));
      assert.ok(Math.abs(Math.hypot(tick.cx - center.cx, tick.cy - center.cy) / center.w - 36 / 88) < 0.015);
    }
    assert.equal(h.findControl('Stage/BattleFront/EnemyWinIcon').enableMask, false, 'the arc dot must clear the battle trophy mask');
    assert.equal(gold(), balance);
    const shot = await h.auditAndCapture('sim-' + mode + '-food-lock-' + i + '-' + canvas + '.png', '苹果投喂锁定队员 ' + i);
    shots.push({ ...shot, interactions: h.semanticEvidence().hits });
  }
  const target = rect(team(2) + 'Hit');
  tap('up', target.cx, target.cy);
  step();
  assert.equal(gold(), balance - 3);
  assert.deepEqual(stats(1), before[0]);
  assert.deepEqual(stats(2), before[1].map(stat => stat + 1));
  return shots;
}
