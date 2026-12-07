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
    for (const layer of ['Bg', 'Label', 'Icon', 'Mark']) assert.equal(painted(path + layer), null);
  }
}
