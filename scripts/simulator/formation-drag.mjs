import assert from 'node:assert/strict';

// Hold an affordable animal over a real vacant slot, then release on the meadow.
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
  for (let i = 1; i <= 5; i++) {
    const stem = 'Stage/TeamFront/Team' + i;
    const arrow = checkPaint(stem + '/PerkIcon');
    const pad = checkPaint('Stage/UnitBases/TeamPad' + i);
    const marker = screenRect(findControl(stem + '/PerkIcon'));
    const hit = screenRect(findControl(stem + '/Hit'));
    assert.equal(arrow.imageId, 100110);
    assert.equal(pad.imageId, 107401);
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
  assert.ok(Math.abs(screenRect(subject).cx - target.cx) < 1, 'colour portrait follows the pointer');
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
