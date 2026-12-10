import assert from 'node:assert/strict';
import { IMG, PALETTE } from '../../platform/turtle_theme.mjs';
import { checkShelfDiePixels } from './shelf-dice.mjs';

const foodCounts = [2, 3, 3, 3, 4, 5];
const specialNames = ['蜜蜂', '巴士', '小鸡', '脏老鼠', '公羊', '僵尸蟋蟀', '僵尸苍蝇', '树懒'];
const tierCapture = tier => 'petpedia-tier-' + tier;
export const petpediaCaptureTags = [
  ...foodCounts.map((_, index) => tierCapture(index + 1)),
  'petpedia-special', 'petpedia-food', 'petpedia-equipment', 'petpedia-generated-food', 'petpedia-orphan-equipment',
  'petpedia-summon', 'petpedia-sloth',
];

export async function verifyPetpediaRoutes({
  tabs, grid, click, painted, checkPaint, checked, capture, findControl, findControlOptional, readScreenshot, screenRect,
  assertBlocked, readPaint,
}) {
  const plain = text => text.replace(/^<b>([\s\S]*)<\/b>$/u, '$1');
  const catalogText = role => {
    const text = plain(checkPaint(role).text);
    assert.doesNotMatch(text, /[★·]/u, role + ' must not use a tier star or interpunct');
    return text;
  };
  const petName = slot => catalogText(grid + 'CardLabel' + slot);
  const foodName = slot => catalogText(grid + 'FoodLabel' + slot);
  const detail = field => catalogText(grid + 'Detail' + field);
  const baseStats = 'Stage/TeamFront/Team1/';
  const stats = () => ['AtkVal', 'HpVal'].map(field => Number(checkPaint(baseStats + field).text));
  const checkAbsent = role => assert.equal(findControlOptional(role), null, role + ' must have no authored Solo slot');
  const checkHidden = role => assert.equal(painted(role), null, 'stale painted control: ' + role);
  const checkSlotHidden = (kind, slot) => {
    checkHidden(grid + kind + 'Label' + slot);
    const path = grid + kind + 'Hit' + slot;
    const hit = findControlOptional(path);
    assert.ok(hit && !hit.visible && !hit.active, 'empty slot must be hidden and inactive: ' + path);
    assertBlocked(path);
  };
  const checkFoodDetail = (name, tier) => {
    assert.equal(detail('Header'), name);
    checkDie(grid + 'DetailTierVal', tier);
    assert.equal(detail('CoinVal'), '3');
    checkPaint(grid + 'DetailCoinIcon');
    assert.doesNotMatch(detail('Skills'), /等级\s*[123][：:]/u);
    checkHidden(grid + 'DetailBaseStats');
    for (const field of ['AtkVal', 'HpVal']) checkHidden(baseStats + field);
    checkHidden(grid + 'DetailStats');
    checkHidden(grid + 'DetailStatsBg');
  };
  const checkSpecialDetail = name => {
    assert.equal(detail('Header'), name);
    assert.doesNotMatch(detail('Skills'), /等级\s*[123][：:]/u);
    assert.equal(detail('BaseStats'), '基础');
    assert.deepEqual(stats(), [1, 1]);
    for (const field of ['TierVal', 'CoinIcon', 'CoinVal', 'Stats', 'StatsBg']) checkHidden(grid + 'Detail' + field);
  };
  const bounds = role => screenRect(findControlOptional(role));
  const rect = (kind, slot) => bounds(grid + kind + 'Hit' + slot);
  const inside = (inner, outer) => inner.left >= outer.left && inner.right <= outer.right
    && inner.bottom >= outer.bottom && inner.top <= outer.top;
  const unique = values => new Set(values).size === values.length;
  const slots = (count, read) => Array.from({ length: count }, (_, index) => read(index + 1));
  const foodPortraitRoles = [
    ...slots(13, i => `Stage/PortraitPool/Slot${i}/Layer1`),
    ...slots(44, i => `Stage/ShopFront/Tooltip/PreviewPortrait/Layer${i}`),
    'Stage2/ShopDetail/Layer1',
  ];
  const checkFoodPortraits = foodCount => {
    const current = readPaint();
    const candidates = foodPortraitRoles.filter(role => current(role)).map(role => ({ role, ...bounds(role) }));
    for (let i = 1; i <= 5; i++) {
      const tile = rect('Food', i);
      const art = candidates.find(({ cx, cy }) => cx > tile.left && cx < tile.right && cy > tile.bottom && cy < tile.top);
      assert.equal(art !== undefined, i <= foodCount, `food slot ${i} paint did not match current tier`);
      if (art) checkPaint(art.role);
    }
  };
  const rgb = hex => Number.parseInt(hex.slice(1), 16);
  const diePixels = (shot, role, tier) => checkShelfDiePixels(shot, role, tier, { findControl, screenRect, readScreenshot },
    { scaled: true });
  function checkDie(role, tier) {
    const die = checkPaint(role);
    assert.equal(die.bgColor >>> 0, 0xffffffff, role + ' must use the shop die face');
    assert.equal(die.fontColor & 0xffffff, rgb(PALETTE.inkText), role + ' must use the shop die ink');
    assert.equal(die.textLayout.visibleLineCount, tier === 1 ? 1 : 3, role + ' must fit the full pip pattern');
  }
  const checkTrigger = () => {
    const plate = checkPaint(grid + 'DetailStatsBg');
    const label = checkPaint(grid + 'DetailStats');
    assert.equal(plate.imageId, IMG.roundedPlateMd, 'trigger tag must use a rounded plate');
    assert.equal(plate.imageType, 'Stretch', 'trigger tag must preserve the rounded corners');
    assert.equal(plate.imageColor & 0xffffff, rgb(PALETTE.dexTriggerBg), 'trigger tag must use the shared trigger tint');
    assert.equal(label.bgColor >>> 24, 0, 'trigger caption must remain transparent');
    assert.equal(label.textLayout.visibleLineCount, 1, 'trigger caption must fit on a single line');
    return detail('Stats');
  };
  const checkNavigation = selected => {
    slots(7, i => {
      const role = tabs + 'Section' + i;
      const rim = checkPaint(role + 'Rim');
      const plate = checkPaint(role + 'Bg');
      const label = checkPaint(role + 'Label');
      const fill = i === selected ? PALETTE.orangeFlat : PALETTE.dexTab;
      const ink = i === selected ? PALETTE.inkText : PALETTE.dexTabInk;
      assert.equal(rim.imageId, IMG.roundedPlateMd, role + ' must paint the shared rounded outline');
      assert.equal(rim.imageType, 'Stretch');
      assert.equal(plate.imageId, IMG.roundedPlateMd, role + ' must paint the shared rounded plate');
      assert.ok(rim.width > plate.width && rim.height > plate.height, role + ' fill must leave its outline visible');
      assert.equal(plate.imageType, 'Stretch', role + ' must preserve the rounded corners');
      assert.equal(plate.imageColor & 0xffffff, rgb(fill), role + ' has the wrong selection fill');
      assert.equal(label.fontColor & 0xffffff, rgb(ink), role + ' has the wrong caption color');
      assert.equal(label.bgColor >>> 24, 0, role + ' caption must leave the rounded plate visible');
      const caption = i <= 6 ? `第${i * 2 - 1}轮起解锁` : '召唤与特殊';
      assert.equal(plain(label.text), caption, role + ' has the wrong caption');
      assert.equal(label.textLayout.visibleLineCount, 1, role + ' caption must fit on one line');
      if (i <= 6) checkDie(role + 'Dice', i);
    });
  };
  const checkTileSelection = role => {
    const label = checkPaint(role);
    assert.equal(label.fontColor & 0xffffff, rgb(PALETTE.inkText), role + ' selected label must contrast with orange');
    assert.equal(label.bgColor >>> 24, 0, role + ' selected label must stay transparent');
    const highlightRole = 'Stage/PetpediaBase/SelectedTileBg';
    const highlight = checkPaint(highlightRole);
    assert.equal(highlight.imageId, IMG.roundedPlateMd, 'selection must paint a rounded highlight');
    assert.equal(highlight.imageType, 'Stretch', 'selection must preserve rounded corners');
    assert.equal(highlight.imageColor & 0xffffff, rgb(PALETTE.orangeFlat), 'selection highlight must be orange');
    const title = bounds(role);
    const plate = bounds(highlightRole);
    assert.deepEqual([plate.cx, plate.cy], [title.cx, title.cy], 'highlight must follow the selected label');
  };

  for (const field of ['CountBadge', 'TabAllHit', 'TabFoodsHit']) checkAbsent(tabs + field);
  checkAbsent(tabs + 'Section7Dice');
  for (let i = 1; i <= 5; i++) checkAbsent(grid + 'FoodIcon' + i);
  for (const field of ['Lv1Hit', 'Lv2Hit', 'Lv3Hit', 'BtnPrevPageHit', 'BtnNextPageHit', 'PageInfo']) checkAbsent(grid + field);

  for (const [index, foodCount] of foodCounts.entries()) {
    const tier = index + 1;
    const unlockRound = 2 * tier - 1;
    const section = tabs + 'Section' + tier;
    click(section + 'Hit');
    checkNavigation(tier);
    assert.equal(catalogText(grid + 'PetHeading'), `第${tier}阶商店池（第${unlockRound}轮起解锁）`);
    checkDie(grid + 'TierHeadingDice', tier);
    catalogText(grid + 'FoodHeading');
    const book = bounds('Stage/PetpediaBase/BookPaper');
    const petPanel = bounds('Stage/PetpediaBase/PetPanel');
    const foodPanel = bounds('Stage/PetpediaBase/FoodsPanel');
    assert.ok(inside(petPanel, book) && inside(foodPanel, book), 'catalogue panels must stay within the page');
    assert.ok(foodPanel.bottom - book.bottom < book.h / 10, 'food row must use the lower part of the page');

    const pets = slots(10, petName);
    assert.ok(unique(pets) && pets.every(name => !specialNames.includes(name)), 'tier ' + tier + ' must show ten distinct shop pets');
    const foods = slots(foodCount, foodName);
    assert.ok(unique(foods), 'tier ' + tier + ' must show ' + foodCount + ' distinct food slots');

    const xs = slots(5, column => rect('Card', column).cx);
    assert.ok(xs.every((x, column) => column === 0 || x > xs[column - 1]));
    for (let column = 1; column <= 5; column++) {
      const above = rect('Card', column);
      const below = rect('Card', column + 5);
      assert.ok(inside(above, petPanel) && inside(below, petPanel), 'pet hits must stay within the pet panel');
      assert.equal(above.cx, below.cx);
      assert.ok(above.bottom > below.top, 'pet rows must remain distinct');
      if (column <= foodCount) {
        const food = rect('Food', column);
        assert.ok(inside(food, foodPanel), 'food hits must stay within the food panel');
        assert.equal(below.cx, food.cx);
        assert.ok(below.bottom > food.top, 'the food row must follow the pet rows');
      } else {
        checkSlotHidden('Food', column);
      }
    }
    checkFoodPortraits(foodCount);
    for (const [slot, name] of pets.entries()) {
      click(grid + 'CardHit' + (slot + 1));
      assert.equal(detail('Header'), name);
      detail('Skills');
    }
    click(grid + 'CardHit1');
    checkTileSelection(grid + 'CardLabel1');
    for (let level = 1; level <= 3; level++) assert.match(detail('Skills'), new RegExp('(?:等级\\s*|Lv\\s*)' + level + '\\s*[：:]', 'u'));
    assert.equal(detail('BaseStats'), '基础');
    assert.ok(stats().every(Number.isSafeInteger));
    checkDie(grid + 'DetailTierVal', tier);
    checkTrigger();
    assert.equal(detail('CoinVal'), '3');
    checkPaint(grid + 'DetailCoinIcon');
    const shot = await capture(tierCapture(tier), 'Petpedia tier ' + tier);
    await diePixels(shot, grid + 'TierHeadingDice', tier);
    await diePixels(shot, grid + 'DetailTierVal', tier);
    if (tier === 1) {
      for (let i = 1; i <= 6; i++) await diePixels(shot, tabs + 'Section' + i + 'Dice', i);
    }
    for (const [slot, name] of foods.entries()) {
      click(grid + 'FoodHit' + (slot + 1));
      checkTileSelection(grid + 'FoodLabel' + (slot + 1));
      assert.equal(detail('Header'), name);
      assert.doesNotMatch(detail('Skills'), /等级\s*[123][：:]/u);
    }

    if (tier === 1) {
      const apple = foods.indexOf('苹果') + 1;
      assert.ok(apple);
      click(grid + 'FoodHit' + apple);
      checkFoodDetail('苹果', 1);
      assert.match(detail('Skills'), /^即时效果：.*永久获得 攻\+1 命\+1/u);
      checkHidden(grid + 'DetailRelated');
      await capture('petpedia-food', 'Petpedia food without equipment');
    }
    if (tier === 5) {
      const cow = pets.indexOf('奶牛') + 1;
      assert.ok(cow);
      click(grid + 'CardHit' + cow);
      assert.equal(detail('Header'), '奶牛');
      assert.equal(checkTrigger(), '购买时或进食时');
      const generated = checkPaint(grid + 'DetailRelated');
      assert.match(detail('Related'), /^关联食物：/u);
      const names = ['牛奶', '优质牛奶', '顶级牛奶', '巧克力牛奶', '优质巧克力牛奶', '顶级巧克力牛奶'];
      for (const name of names) assert.ok(generated.text.includes(name + '（'), 'missing generated food: ' + name);
      assert.match(generated.text.split('\n').at(-1), /^顶级牛奶（.*攻\+3.*命\+6.*顶级巧克力牛奶（.*攻\+3/u);
      assert.equal(generated.textLayout.visibleLineCount, generated.textLayout.lines.length);
      await capture('petpedia-generated-food', 'Petpedia animal with six generated foods');

      const peanut = foods.indexOf('花生') + 1;
      assert.ok(peanut);
      click(grid + 'FoodHit' + peanut);
      assert.equal(detail('Header'), '花生');
      assert.match(detail('Skills'), /^装备效果：.*使目标立即阵亡/u);
      for (const field of ['TierVal', 'CoinIcon', 'CoinVal', 'BaseStats', 'Stats', 'StatsBg']) checkHidden(grid + 'Detail' + field);
      assert.equal(detail('Related'), '来源：蝎子');
      await capture('petpedia-orphan-equipment', 'Petpedia equipment without a shop food');
    }
    if (tier === 6) {
      const mushroom = foods.indexOf('蘑菇') + 1;
      assert.ok(mushroom);
      click(grid + 'FoodHit' + mushroom);
      checkFoodDetail('蘑菇', 6);
      assert.match(detail('Skills'), /^即时效果：.*获得蘑菇装备/u);
      assert.match(detail('Related'), /^装备效果（蘑菇）：.*继承经验与已用次数，阵亡时消耗。/u);
      await capture('petpedia-equipment', 'Petpedia food with linked equipment');
    }
  }

  click(tabs + 'Section7Hit');
  checkNavigation(7);
  assert.equal(catalogText(grid + 'PetHeading'), '召唤与特殊');
  checkHidden(grid + 'TierHeadingDice');
  assert.deepEqual(slots(8, petName).sort(), [...specialNames].sort());
  for (const slot of [9, 10]) checkSlotHidden('Card', slot);
  checkHidden(grid + 'FoodHeading');
  checkHidden('Stage/PetpediaBase/FoodsPanel');
  for (let slot = 1; slot <= 5; slot++) checkSlotHidden('Food', slot);
  await capture('petpedia-special', 'Petpedia summons and rare unit');

  for (const [name, tag] of [['蜜蜂', 'petpedia-summon'], ['树懒', 'petpedia-sloth']]) {
    const slot = slots(8, petName).indexOf(name) + 1;
    assert.ok(slot);
    click(grid + 'CardHit' + slot);
    checkTileSelection(grid + 'CardLabel' + slot);
    checkSpecialDetail(name);
    await capture(tag, 'Petpedia detail ' + name);
  }

  for (const name of ['PreviewName', 'TipRim', 'TipDivider']) checkHidden('Stage/ShopFront/Tooltip/' + name);
  checked('petpedia_sections', tabs + 'Heading', grid + 'PetHeading', grid + 'DetailHeader', grid + 'DetailSkills');
}
