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

