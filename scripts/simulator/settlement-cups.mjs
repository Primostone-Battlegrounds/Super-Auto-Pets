import assert from 'node:assert/strict';

export function checkWinCount(checkPaint) {
  const path = 'Stage2/SettlementFront/WinIcon';
  for (const [part, image] of [['Handles', 100006], ['Foot', 100003], ['', 100002]]) {
    assert.equal(checkPaint(path + part).imageId, image);
  }
}

export function checkRankCups({ checkPaint, findControl, screenRect }, expandedPaint) {
  const expanded = Boolean(expandedPaint);
  const paintOrder = expandedPaint?.map(item => item.id);
  for (let i = 1; i <= 8; i++) {
    const foot = 'Stage2/StandingsTable/Row' + i + 'Trophy';
    const last = i * (expanded ? 3 : 2);
    const handles = 'Stage2/ShopDetail/Layer' + (last - 1);
    const bowl = 'Stage2/ShopDetail/Layer' + last;
    if (expanded) {
      const back = checkPaint('Stage2/ShopDetail/Layer' + (last - 2));
      assert.equal(back.imageId, 100002);
      assert.ok(paintOrder.indexOf(back.id) < paintOrder.indexOf(findControl(foot).Id),
        'the ranking foot must paint above its opaque contrast backing');
    }
    for (const [part, sprite] of [[handles, 100006], [bowl, 100003], [foot, 100003]]) {
      assert.equal(checkPaint(part).imageId, sprite);
    }
    const [a, b, c] = [handles, bowl, foot].map(path => screenRect(findControl(path)));
    assert.ok(Math.abs(a.cx - c.cx) < 1 && Math.abs(b.cx - c.cx) < 1, 'rank cup shares a centerline');
    assert.ok(Math.abs(a.cy - b.cy) < b.h / 2 && Math.abs(c.cy - b.cy) < b.h, 'rank cup parts adjoin');
  }
}
