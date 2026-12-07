import assert from 'node:assert/strict';
import { captureFoodLockTransfer } from './formation-drag.mjs';
import { turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

const tip = 'Stage/ShopFront/Tooltip/';
const edge = (a, b) => Math.min(a.right, b.right) - Math.max(a.left, b.left);
const intersects = (a, b) => edge(a, b) > 1 && Math.min(a.top, b.top) - Math.max(a.bottom, b.bottom) > 1;

export function shelfGeometry(session, helpers, source) {
  const { checkPaint, screenRect, findControl, readPaint } = helpers;
  const box = role => screenRect(findControl(role));
  const card = box(tip + 'TipRim');
  const target = box(source);
  const scale = target.w / 100;
  const painted = readPaint();
  assert.ok(edge(card, target) >= -1, 'tooltip left its source column: ' + source);
  const gap = (card.bottom - target.top) / scale;
  assert.ok(gap >= 6 && gap <= 231, 'tooltip vertical gap: ' + source + ' ' + gap);
  assert.ok(card.left >= 0 && card.right <= session.runtime.canvasWidth && card.bottom >= 0
    && card.top <= session.runtime.canvasHeight, 'tooltip leaves the viewport');
  for (const name of ['Header', 'TipTierVal', 'TipCoinVal', 'Body', 'PreviewName', 'PreviewDesc']) {
    if (!painted(tip + name)) continue;
    const text = checkPaint(tip + name);
    const rect = box(tip + name);
    assert.equal(text.textLayout.visibleLineCount, text.textLayout.lines.length);
    assert.ok(rect.left >= card.left - 1 && rect.right <= card.right + 1 &&
      rect.bottom >= card.bottom - 1 && rect.top <= card.top + 1, name + ' outside the card');
  }
  const pager = 'Stage/ShopFront/BtnFoodNext';
  if (painted(pager + 'Label')) assert.ok(!intersects(card, box(pager + 'Hit')), 'card covers active food pager');
  for (let i = 1; i <= 5; i++) {
    const team = 'Stage/TeamFront/Team' + i + '/';
    if (painted(team + 'AtkVal')) {
      const ally = box(team + 'Hit');
      assert.ok(!intersects(card, ally), 'covers ally ' + i);
      if (edge(card, ally) > 1) assert.ok(card.bottom >= ally.top + 12 * scale, 'covers level digit ' + i);
    }
  }
  return { source, gap: Math.round(gap), width: Math.round(card.w / scale) };
}

export async function captureWideShelf(mode, session, helpers, simSession) {
  const { readPaint, findControl, screenRect, auditAndCapture } = helpers;
  if (!readPaint()('Stage/TeamFront/Team5/AtkVal')) return null;
  for (let i = 1; i <= 5; i++) {
    const source = 'Stage/OfferFront/Offer' + i + '/Hit';
    const hit = findControl(source), rect = screenRect(hit);
    if (!rect.activeInHierarchy || simSession.hitPlayControl(session, rect.cx, rect.cy)?.Id !== hit.Id) continue;
    simSession.injectPlayPointer(session, 'move', rect.cx, rect.cy);
    simSession.stepPlay(session, 1 / 60);
    if (!readPaint()(tip + 'Header')) continue;
    const placement = shelfGeometry(session, helpers, source);
    if (placement.width < 500) continue;
    const shot = await auditAndCapture(`sim-${mode}-shelf-related-full-team-1280x720.png`, mode + ' 满队货位关联详情');
    simSession.injectPlayPointer(session, 'move', 8, 8);
    simSession.stepPlay(session, 1 / 60);
    return { ...shot, shelfPlacement: placement };
  }
  simSession.injectPlayPointer(session, 'move', 8, 8);
  simSession.stepPlay(session, 1 / 60);
  return null;
}

export async function captureShelfTooltips(startSession, makeHelpers, simSession, projection) {
  const shots = [];
  for (const [canvasId, canvas] of [['pc-16-9','1600x900'],['mobile-16-9','1280x720'],
    ['mobile-19.5-9','1560x720'],['mobile-4-3','1280x960']]) {
    const mode = canvasId === 'mobile-4-3' || canvasId === 'mobile-16-9' ? 'arena' : 'solo_room';
    const session = startSession(canvasId);
    let view = 'lobby';
    const helpers = makeHelpers(session, role => turtleSoloControlPath(projection, view, role), next => { view = next; }, () => view);
    const { click, findControl, screenRect, checkPaint, auditAndCapture } = helpers;
    click('Stage/LobbyFront/' + (mode === 'arena' ? 'BtnArenaHit' : 'BtnRoomHit'));
    view = 'shop';
    for (const item of ['Offer1','Offer2','Offer3','Food1']) {
      const source = 'Stage/OfferFront/' + item + '/Hit';
      const control = findControl(source), rect = screenRect(control);
      const pointerX = item === 'Offer1' ? rect.left + 4 : rect.right - 4;
      assert.equal(simSession.hitPlayControl(session, pointerX, rect.cy)?.Id, control.Id);
      simSession.injectPlayPointer(session, 'move', pointerX, rect.cy);
      simSession.stepPlay(session, 1 / 60);
      const hovered = shelfGeometry(session, helpers, source);
      assert.equal(hovered.gap, 8, 'empty roster should leave the card immediately above its shelf');
      const name = checkPaint(tip + 'Header').text;
      if (item === 'Offer1' || item === 'Food1') {
        simSession.injectPlayPointer(session, 'move', 8, 8);
        simSession.stepPlay(session, 1 / 60);
        click(source);
        simSession.injectPlayPointer(session, 'move', 8, 8);
        simSession.stepPlay(session, 1 / 60);
        assert.equal(checkPaint(tip + 'Header').text, name);
        assert.deepEqual(shelfGeometry(session, helpers, source), hovered);
        const shot = await auditAndCapture(`sim-${mode}-shelf-near-${item}-${canvas}.png`, `${name}货位详情 (${canvas})`);
        shots.push({ ...shot, shelfPlacement: hovered });
      }
    }
    if (canvasId === 'mobile-16-9' || canvasId === 'pc-16-9') {
      shots.push(...await captureFoodLockTransfer(session, simSession, helpers, mode, canvas));
    }
    simSession.stopPlay(session);
  }
  return shots;
}
