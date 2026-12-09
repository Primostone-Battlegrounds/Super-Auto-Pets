import assert from 'node:assert/strict';
import { waitPlayback } from './battle-controls.mjs';
import { turtleSoloControlPath } from '../../platform/turtle_layout.mjs';

export function verifySecondaryNavigation(startSession, makeHelpers, simSession, projection) {
  const lobby = 'Stage/LobbyFront/', shop = 'Stage/ShopFront/', battle = 'Stage/BattleFront/';
  const overlay = 'Stage2/Overlays/', menu = 'Stage2/BattleMenu/', settlement = 'Stage2/SettlementFront/';
  const blockers = [];
  for (const [mode, modeButton] of [['arena', 'BtnArenaHit'], ['solo_room', 'BtnRoomHit']]) {
    const session = startSession('mobile-16-9');
    let view = 'lobby';
    const useView = next => { view = next; };
    const { click, findControl, readText, finishBattleCurtain } = makeHelpers(
      session, role => turtleSoloControlPath(projection, view, role), useView, () => view);
    click(lobby + 'BtnSettingsHit');
    assert.equal(readText(overlay + 'ModalTitle'), '设置');
    click(overlay + 'BtnConfirmHit');
    click(lobby + modeButton);
    useView('shop');
    click(shop + 'BtnCoachSkipHit');
    click('Stage/OfferFront/Offer1/Hit');
    click('Stage/TeamFront/Team1/Hit');
    assert.equal(readText('Stage/TopHud/GoldVal'), '7');
    click(shop + 'BtnBattleHit');
    const blocker = findControl(overlay + 'ScrimHit');
    assert.equal(simSession.hitPlayControl(session, 8, 8)?.Id, blocker.Id, mode);
    simSession.injectPlayPointer(session, 'down', 8, 8);
    simSession.injectPlayPointer(session, 'up', 8, 8);
    simSession.stepPlay(session, 1 / 60);
    assert.equal(readText(overlay + 'ModalTitle'), '为你的战队命名');
    blockers.push({ mode, rolePath: overlay + 'ScrimHit', controlId: blocker.Id, authoredControlId: blocker.prefabIndex, x: 8, y: 8 });
    click(overlay + 'SettingsBody/ToggleSpeedHit');
    click(overlay + 'SettingsBody/ToggleTipsHit');
    assert.equal(readText(overlay + 'NamePreviewText'),
      readText(overlay + 'SettingsBody/ToggleSpeedLabel') + '的' + readText(overlay + 'SettingsBody/ToggleTipsLabel'));
    click(overlay + 'NameCommitHit');
    useView('battle');
    finishBattleCurtain();
    click(battle + 'BtnPrevHit');
    click('Stage/TopHud/BtnLobbyHit');
    assert.equal(readText(menu + 'BtnBattleReplayLabel'), '重播战斗');
    click(menu + 'BtnBattleReplayHit');
    waitPlayback(session, simSession, findControl);
    click(battle + 'BtnSkipHit');
    useView('settlement');
    assert.equal(readText('Stage/Summary'), '第 1 轮');
    click(settlement + 'BtnToLobbyHit');
    click(menu + 'BtnMatchAbandonHit');
    assert.equal(readText(overlay + 'ModalTitle'), '放弃本局');
    click(overlay + 'BtnCloseHit');
    assert.equal(readText('Stage/Summary'), '第 1 轮');
    click(settlement + 'BtnToLobbyHit');
    click(menu + 'BtnBattleLobbyHit');
    assert.equal(readText(overlay + 'ModalTitle'), '返回大厅');
    click(overlay + 'BtnConfirmHit');
    useView('lobby');
    click(lobby + modeButton);
    useView('settlement');
    assert.equal(readText('Stage/Summary'), '第 1 轮');
    simSession.stopPlay(session);
  }
  return blockers;
}
