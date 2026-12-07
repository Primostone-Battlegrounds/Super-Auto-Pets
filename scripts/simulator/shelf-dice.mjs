import assert from 'node:assert/strict';

const offers = [
  ...Array.from({length: 5}, (_, i) => ['pet', 'Offer' + (i + 1), 'TopLeft']),
  ...Array.from({length: 2}, (_, i) => ['food', 'Food' + (i + 1), 'TierDie']),
];
const tip = 'Stage/ShopFront/Tooltip/';

export async function captureShelfDice(seen, mode, round, session, sim, helpers) {
  const { readPaint, checkPaint, screenRect, findControl, auditAndCapture } = helpers;
  const shots = [];
  const move = (x, y) => {
    sim.injectPlayPointer(session, 'move', x, y);
    sim.stepPlay(session, 1 / 60);
  };
  for (const [kind, slot, name] of offers) {
    const root = 'Stage/OfferFront/' + slot + '/';
    const die = readPaint()(root + name);
    if (!die) continue;
    const tier = (die.text.match(/●/gu) ?? []).length;
    assert.ok(tier >= 1 && tier <= 6, root + ' must show one to six pips');
    const key = kind + '-' + tier;
    const visiblePrice = readPaint()(root + 'TopRight')?.text || '';
    const priceKey = visiblePrice && 'price-' + visiblePrice.replace('免费', '0').replace(/币$/, '');
    if (seen.has(key) && (!priceKey || seen.has(priceKey))) continue;
    const hit = findControl(root + 'Hit');
    const source = screenRect(hit);
    if (sim.hitPlayControl(session, source.cx, source.cy)?.Id !== hit.Id) continue;
    move(source.cx, source.cy);
    const label = checkPaint(tip + 'TipTierVal').text;
    if (label !== '衍生') assert.match(label, new RegExp('★' + tier), root + ' die must match the inspected item tier');
    const item = checkPaint(tip + 'Header').text;
    const cost = checkPaint(tip + 'TipCoinVal').text;
    move(8, 8);
    const painted = checkPaint(root + name);
    assert.equal(painted.textLayout.visibleLineCount, painted.textLayout.lines.length);
    const price = readPaint()(root + 'TopRight')?.text || '';
    const expectedPrice = cost === '3' ? '' : (cost === '免费' ? cost : cost + '币');
    assert.equal(price, expectedPrice, root + ' shelf and item detail must agree on price');
    const tag = seen.has(key) ? 'shelf-' + priceKey : 'shelf-die-' + key;
    const bounds = screenRect(findControl(root + name));
    const shot = await auditAndCapture('sim-' + mode + '-' + tag + '-1280x720.png', mode + ' R' + round + ' ' + item + ' ' + tier + ' 点骰');
    shots.push({...shot, shelfDie: {mode, round, kind, slot, item, tier, cost, price, bounds}});
    seen.add(key);
    if (priceKey) seen.add(priceKey);
  }
  return shots;
}
