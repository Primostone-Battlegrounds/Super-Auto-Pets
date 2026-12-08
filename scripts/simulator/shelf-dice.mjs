import assert from 'node:assert/strict';

const offers = [
  ...Array.from({ length: 5 }, (_, i) => ['pet', 'Offer' + (i + 1), 'TierDie']),
  ...Array.from({ length: 2 }, (_, i) => ['food', 'Food' + (i + 1), 'TierDie']),
];
const tip = 'Stage/ShopFront/Tooltip/';
const corners = [[-1, -1], [1, -1], [-1, 1], [1, 1]];
const layouts = [
  [[0, 0]],
  [corners[0], corners[3]],
  [corners[0], [0, 0], corners[3]],
  corners,
  [...corners, [0, 0]],
  [...corners, [-1, 0], [1, 0]],
];

function visiblePips({ data, width, height }, { cx, cy, w, h }) {
  const pixels = new Set();
  const margin = 3;
  const left = Math.ceil(cx - w / 2 + margin), right = cx + w / 2 - margin;
  const top = Math.ceil(height - cy - h / 2 + margin), bottom = height - cy + h / 2 - margin;
  for (let y = top; y < bottom; y++) {
    for (let x = left; x < right; x++) {
      const id = y * width + x;
      const offset = 4 * id;
      if (Math.max(data[offset], data[offset + 1], data[offset + 2]) < 155) pixels.add(id);
    }
  }
  const pips = [];
  while (pixels.size) {
    const seed = pixels.values().next().value;
    const component = [seed];
    pixels.delete(seed);
    for (const pixel of component) {
      for (const neighbor of [pixel - 1, pixel + 1, pixel - width, pixel + width]) {
        if (pixels.delete(neighbor)) component.push(neighbor);
      }
    }
    const xs = component.map(id => id % width), ys = component.map(id => Math.floor(id / width));
    const x = xs.reduce((sum, value) => sum + value + 0.5, 0) / xs.length;
    const y = ys.reduce((sum, value) => sum + value + 0.5, 0) / ys.length;
    pips.push({
      x: x - cx, y: y - (height - cy),
      width: Math.max(...xs) - Math.min(...xs) + 1,
      height: Math.max(...ys) - Math.min(...ys) + 1,
    });
  }
  return pips;
}

function assertPips(pips, tier, root, tolerance = 2) {
  assert.equal(pips.length, tier, root + ' visible pip count: ' + JSON.stringify(pips));
  const remaining = [...pips];
  for (const [column, row] of layouts[tier - 1]) {
    const i = remaining.findIndex(pip => Math.abs(pip.x - 10 * column) <= tolerance &&
      Math.abs(pip.y - 9 * row) <= tolerance);
    assert.ok(i >= 0, root + ' missing pip at ' + [column, row] + ': ' + JSON.stringify(pips));
    const [pip] = remaining.splice(i, 1);
    assert.ok(pip.width >= 3 && pip.width <= 8 && pip.height >= 3 && pip.height <= 8,
      root + ' clipped or enlarged pip: ' + JSON.stringify(pip));
  }
}

export async function checkShelfDiePixels(shot, role, tier, helpers, { scaled = false } = {}) {
  const bounds = helpers.screenRect(helpers.findControl(role));
  const pips = visiblePips(await helpers.readScreenshot(shot.outPath), bounds);
  const measured = scaled ? pips.map(pip => ({
    x: pip.x * 36 / bounds.w,
    y: pip.y * 36 / bounds.h,
    width: pip.width * 36 / bounds.w,
    height: pip.height * 36 / bounds.h,
  })) : pips;
  // At small scales a single raster pixel accounts for more of the normalized face.
  const tolerance = scaled ? 2 + 36 / Math.min(bounds.w, bounds.h) : 2;
  assertPips(measured, tier, role, tolerance);
  return { bounds, pips };
}

export async function captureShelfDice(seen, mode, round, session, sim, helpers) {
  const { readPaint, checkPaint, screenRect, findControl, auditAndCapture } = helpers;
  const sign = checkPaint('Stage/ShopFront/ShelfSign');
  assert.equal(sign.text, '<b>3金币</b>');
  assert.equal(sign.textLayout.visibleLineCount, 1);
  const shots = [];
  const painted = readPaint();
  const move = (x, y) => {
    sim.injectPlayPointer(session, 'move', x, y);
    sim.stepPlay(session, 1 / 60);
  };
  for (const [kind, slot, name] of offers) {
    const root = 'Stage/OfferFront/' + slot + '/';
    const face = painted(root + name);
    if (!face) continue;
    // Skip a previously verified render state without hovering through the whole shelf.
    const renderKey = JSON.stringify([kind, face.text, painted(root + 'TopRight')?.text ?? '']);
    if (seen.has(renderKey)) continue;
    const hit = findControl(root + 'Hit');
    const source = screenRect(hit);
    if (sim.hitPlayControl(session, source.cx, source.cy)?.Id !== hit.Id) continue;
    move(source.cx, source.cy);
    const label = checkPaint(tip + 'TipTierVal').text;
    const item = checkPaint(tip + 'Header').text;
    const cost = checkPaint(tip + 'TipCoinVal').text;
    move(8, 8);
    const tier = Number(label.match(/★([1-6])/u)?.[1]);
    if (label === '衍生') continue;
    assert.ok(tier >= 1 && tier <= 6, root + ' missing item tier in detail: ' + label);
    const die = checkPaint(root + name);
    const bounds = screenRect(findControl(root + name));
    assert.ok(Math.abs(bounds.w - 36) < 0.1 && Math.abs(bounds.h - 36) < 0.1, root + ' die size');
    assert.ok(Math.abs(bounds.cx - source.cx + 30) < 0.1 && Math.abs(bounds.cy - source.cy - 54) < 0.1,
      root + ' die must use the shared anchor');
    assert.equal(die.textLayout.visibleLineCount, tier === 1 ? 1 : 3, root + ' missing die rows');
    const price = readPaint()(root + 'TopRight');
    const expectedPrice = cost === '3' ? '' : (cost === '免费' ? cost : cost + '金币');
    assert.equal(price?.text ?? '', expectedPrice, root + ' shelf and item detail must agree on price');
    if (expectedPrice) {
      const field = checkPaint(root + 'TopRight');
      assert.equal(field.textLayout.visibleLineCount, 1);
      assert.ok(field.left + field.width - (die.left + die.width) >= 56,
        root + ' price extension must leave the die clear');
    }
    const key = kind + '-' + tier;
    const priceKey = expectedPrice && 'price-' + (cost === '免费' ? '0' : cost);
    seen.add(renderKey);
    if (seen.has(key) && (!priceKey || seen.has(priceKey))) continue;
    const tag = seen.has(key) ? 'shelf-' + priceKey : 'shelf-die-' + key;
    const shot = await auditAndCapture('sim-' + mode + '-' + tag + '-1280x720.png', mode + ' R' + round + ' ' + item + ' ' + tier + ' 点骰');
    const pixels = await checkShelfDiePixels(shot, root + name, tier, helpers);
    shots.push({ ...shot, shelfDie: { mode, round, kind, slot, item, tier, cost, price: expectedPrice, ...pixels } });
    seen.add(key);
    if (priceKey) seen.add(priceKey);
  }
  return shots;
}
