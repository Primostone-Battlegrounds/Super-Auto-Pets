import assert from 'node:assert/strict';

const keys = ['Prev', 'Pause', 'Next', 'Speed', 'Skip'];
const root = 'Stage/BattleFront/Btn';

export function waitPlayback(session, sim, findControl) {
  const hit = findControl(root + 'PauseHit');
  for (let i = 0; i < 300 && !hit.active; i++) sim.stepPlay(session, 1 / 60);
  assert.ok(hit.active, 'transport controls must be usable after the teams enter');
}

export function checkOpeningKeys(session, sim, findControl, screenRect, readPaint) {
  const painted = readPaint();
  const versus = painted('Stage/BattleFront/Pop4');
  if (versus) assert.equal(versus.text, 'VS');
  for (const key of keys) {
    const path = root + key;
    const hit = findControl(path + 'Hit'), rect = screenRect(hit);
    assert.equal(hit.active, false, key + ' cannot receive input in the opening');
    assert.notEqual(sim.hitPlayControl(session, rect.cx, rect.cy)?.Id, hit.Id);
    for (const layer of (key === 'Next' ? ['Bg', 'Label', 'Symbol'] : ['Bg', 'Label', 'Icon', 'Mark'])) assert.equal(painted(path + layer), null);
  }
}
export function finishOpeningCurtain(session, simSession, findControl, preserveOpening = false) {
    const cover = findControl('Stage2/Overlays/ScrimHit');
    assert.equal(cover.active, true, 'the admitted match should start closing the old page immediately');
    for (let i = 0; i < 30 && cover.active; i++) simSession.stepPlay(session, 1 / 60);
    assert.equal(cover.active, false, 'the curtain must clear the scene');
    if (!preserveOpening) waitPlayback(session, simSession, findControl);
}


export function checkTransportLayout(session, sim, helpers) {
  const { canvasWidth, canvasHeight } = sim.playSnapshot(session);
  const scale = Math.min(canvasWidth / 1280, canvasHeight / 720);
  const centers = [-245, -123, 0, 123, 245];
  const expected = [[100003, 100001], [100001, 100001], null, [100003, 100003], [100003, 100001]];
  keys.forEach((key, index) => {
    const path = root + key;
    const hit = helpers.findControl(path + 'Hit'), rect = helpers.screenRect(hit);
    assert.equal(sim.hitPlayControl(session, rect.cx, rect.cy)?.Id, hit.Id);
    assert.ok(Math.abs(rect.cx - (canvasWidth / 2 + centers[index] * scale)) < 1);
    assert.ok(Math.abs(rect.cy - (canvasHeight / 2 + 303 * scale)) < 1);
    assert.ok(Math.abs(rect.w - 80 * scale) < 1 && Math.abs(rect.h - 94 * scale) < 1);
    assert.equal(helpers.checkPaint(path + 'Bg').imageColor >>> 0, 0x86081320);
    assert.ok(helpers.checkPaint(path + 'Label').textLayout.fits);
    if (key === 'Next') {
      const glyph = helpers.checkPaint(path + 'Symbol');
      assert.equal(glyph.text, '∞');
      assert.equal(glyph.textLayout.visibleLineCount, 1);
    } else {
      assert.deepEqual(['Icon', 'Mark'].map(part => helpers.checkPaint(path + part).imageId), expected[index]);
    }
  });
}
