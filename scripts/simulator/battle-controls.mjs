import assert from 'node:assert/strict';
import path from 'node:path';
import { createRequire } from 'node:module';

const keys = ['Prev', 'Pause', 'Next', 'Speed', 'Skip'];
const root = 'Stage/BattleFront/Btn';
const content = paint => paint.textLayout.richLines.flatMap(line => line.runs.map(run => run.text)).join('');

export function waitPlayback(session, sim, findControl) {
  const hit = findControl(root + 'PauseHit');
  for (let i = 0; i < 300 && !hit.active; i++) sim.stepPlay(session, 1 / 60);
  assert.ok(hit.active, 'transport controls must be usable after the teams enter');
}

export function checkOpeningKeys(session, sim, findControl, screenRect, readPaint) {
  const painted = readPaint();
  const versus = painted('Stage/BattleFront/Pop4');
  if (versus) assert.equal(content(versus), 'VS');
  for (const key of keys) {
    const path = root + key;
    const hit = findControl(path + 'Hit'), rect = screenRect(hit);
    assert.equal(hit.active, false, key + ' cannot receive input in the opening');
    assert.notEqual(sim.hitPlayControl(session, rect.cx, rect.cy)?.Id, hit.Id);
    for (const layer of (key === 'Next' ? ['Bg', 'Label', 'Symbol'] : ['Bg', 'Label', 'Icon', 'Mark'])) assert.equal(painted(path + layer), null);
  }
  const skip = screenRect(findControl(root + 'SkipHit'));
  sim.injectPlayPointer(session, 'down', skip.cx, skip.cy);
  sim.injectPlayPointer(session, 'up', skip.cx, skip.cy);
  assert.equal(findControl(root + 'SkipHit').active, false);
}

export function checkReplayOpening(session, sim, findControl, screenRect, readPaint) {
  checkOpeningKeys(session, sim, findControl, screenRect, readPaint);
  assert.ok(readPaint()('Stage/BattleFront/PlayerTag'), 'replay begins with the left name');
  for (let frame = 0; frame < 24; frame++) {
    const versus = readPaint()('Stage/BattleFront/Pop4');
    if (versus) {
      assert.equal(content(versus), 'VS');
      return;
    }
    sim.stepPlay(session, 1 / 60);
  }
  assert.fail('the central VS must follow the left team on replay');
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
    assert.ok(Math.abs(rect.cy - (canvasHeight - 57 * scale)) < 1);
    assert.ok(Math.abs(rect.w - 80 * scale) < 1 && Math.abs(rect.h - 94 * scale) < 1);
    assert.equal(helpers.checkPaint(path + 'Bg').imageColor >>> 0, 0x86081320);
    assert.ok(helpers.checkPaint(path + 'Label').textLayout.fits);
    if (key === 'Next') {
      const glyph = helpers.checkPaint(path + 'Symbol');
      assert.equal(content(glyph), '∞');
      assert.equal(glyph.textLayout.visibleLineCount, 1);
    } else {
      assert.deepEqual(['Icon', 'Mark'].map(part => helpers.checkPaint(path + part).imageId), expected[index]);
    }
  });
}

export function cycleSpeedWhilePaused(click, readText) {
  for (const speed of [2, 3, 1, 2]) {
    click(root + 'SpeedHit');
    assert.equal(readText(root + 'SpeedLabel'), speed + 'x 速');
    assert.equal(readText(root + 'PauseLabel'), '继续');
  }
}


// The central stroke and both open counters distinguish a painted infinity from tofu or two touching circles.
export async function checkInfinityPixels(shot, simulatorRoot) {
  const { createCanvas, loadImage } = createRequire(path.join(simulatorRoot, 'package.json'))('@napi-rs/canvas');
  const image = await loadImage(shot.outPath);
  const scale = Math.min(image.width / 1280, image.height / 720);
  const ctx = createCanvas(image.width, image.height).getContext('2d');
  ctx.drawImage(image, 0, 0);
  const y = Math.round(73 * scale);
  const row = ctx.getImageData(0, y, image.width, 1).data;
  for (const [offset, stroke] of [[-27, true], [-14, false], [0, true], [14, false], [26, true]]) {
    const x = Math.round(image.width / 2 + offset * scale) * 4;
    assert.equal(Math.min(row[x], row[x + 1], row[x + 2]) >= 220, stroke, 'infinity stroke at ' + offset);
  }
}
