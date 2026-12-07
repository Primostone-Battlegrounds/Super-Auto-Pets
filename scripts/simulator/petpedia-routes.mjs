import assert from 'node:assert/strict';

export async function verifyPetpediaRoutes({ tabs, grid, shop, click, painted, readText, checkPaint, checked, capture }) {
  click(tabs + 'TierDie6Hit');
  const mushroom = Array.from({ length: 12 }, (_, i) => i + 1).find(i =>
    painted(grid + 'CardLabel' + i)?.text?.includes('蘑菇'));
  assert.ok(mushroom, 'tier-six foods include mushroom');
  click(grid + 'CardHit' + mushroom);
  assert.equal(readText(grid + 'DetailHeader'), '蘑菇');
  const relatedEffect = checkPaint(shop + 'Tooltip/PreviewDesc');
  assert.match(relatedEffect.text, /继承经验与已用次数，阵亡时消耗。$/u);
  assert.equal(relatedEffect.textLayout.visibleLineCount, relatedEffect.textLayout.lines.length);
  checked('catalog_mushroom_effect', shop + 'Tooltip/PreviewDesc');
  await capture('petpedia-mushroom', 'Mushroom related effect');

  const count = () => checkPaint(tabs + 'CountBadge').text;
  const firstPage = () => assert.match(readText(grid + 'PageInfo'), /^第 1 \//u);
  const categories = [['Pets', 60], ['Rare', 1], ['Tokens', 7], ['Foods', 27], ['Perks', 11], ['All', 106]];
  for (const [category, total] of categories) {
    click(tabs + 'Tab' + category + 'Hit');
    assert.ok(count().includes('当前 ' + total + ' 项'), category + ': ' + count());
    firstPage();
    if (category === 'Rare') {
      assert.equal(checkPaint(grid + 'DetailHeader').text, '树懒');
      click(tabs + 'TierDie6Hit');
      assert.ok(count().includes('当前 0 项'), count());
      for (const field of ['CardLabel1', 'DetailHeader', 'DetailSkills', 'DetailTierVal', 'Lv1Label']) {
        assert.equal(painted(grid + field), null, 'stale field in empty results: ' + field);
      }
      await capture('petpedia-empty', 'Empty filtered catalog');
    }
    if (category === 'Tokens') await capture('petpedia-tokens', 'Summoned animals');
  }

  for (let slot = 1; slot <= 12; slot++) {
    const displayed = checkPaint(grid + 'CardLabel' + slot).text;
    click(grid + 'CardHit' + slot);
    assert.equal(checkPaint(grid + 'DetailHeader').text, displayed);
  }
  const initial = checkPaint(grid + 'CardLabel1').text;
  click(grid + 'BtnNextPageHit');
  assert.match(readText(grid + 'PageInfo'), /^第 2 \//u);
  assert.notEqual(checkPaint(grid + 'CardLabel1').text, initial);
  click(grid + 'BtnPrevPageHit');
  firstPage();
  assert.equal(checkPaint(grid + 'CardLabel1').text, initial);

  for (let tier = 1; tier <= 6; tier++) {
    click(tabs + 'TierDie' + tier + 'Hit');
    assert.ok(count().includes('★' + tier), count());
    firstPage();
  }
  click(tabs + 'TabPerksHit');
  click(tabs + 'TierDie0Hit');
  assert.ok(count().includes('非阶位'), count());
  checkPaint(grid + 'DetailSkills');
  assert.equal(painted(grid + 'Lv1Label'), null);
  await capture('petpedia-equipment', 'Equipment without a shop tier');
  click(tabs + 'TierDie0Hit');
  assert.ok(!count().includes('非阶位'), count());

  click(tabs + 'TabPetsHit');
  click(tabs + 'TierDie1Hit');
  click(grid + 'CardHit1');
  for (const level of [2, 3, 1]) {
    click(grid + 'Lv' + level + 'Hit');
    assert.ok(checkPaint(grid + 'DetailSkills').text.includes('▶ 等级 ' + level + '：'));
    if (level === 3) await capture('petpedia-level-three', 'Level-three ability selection');
  }
  checked('petpedia_filters_cards_levels_pagination', tabs + 'CountBadge', grid + 'DetailHeader', grid + 'DetailSkills');
}
