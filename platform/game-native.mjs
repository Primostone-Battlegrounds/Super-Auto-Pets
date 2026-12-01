import assert from 'node:assert/strict';
import fs from 'node:fs';
import { bundleRoom, bundleRun } from './m1-bundle.mjs';
import { button, group, image, label, nativeRun, pigment, portrait, textHeight } from './m1-ui.mjs';
import { duelClientSource, duelGraphs, duelLayout, duelSignals, duelVariables } from './m2-duel-native.mjs';
import { nativeBattle } from './m3-battle-opening.mjs';
import { nativeRoom, roomSignals } from './m3-room-native.mjs';
import { formalRoomLayout, roomClientSource, unifiedRoomLayout } from './m3-room-ui.mjs';
import { onlineBadgePool } from './multiplayer-standings.mjs';
import { nativeShop } from './versus-shop.mjs';
import { formalBuildLabel, validateRelease } from '../scripts/product-release.mjs';

const read = name => fs.readFileSync(new URL(name, import.meta.url), 'utf8');

export const stageVariables = ['AP_GameMode', 'AP_RoomTicket'];
const lobbyVariables = ['AP_LobbyRequest'];
export const playerVariables = [...duelVariables, ...lobbyVariables];
const roomAndLobbySignals = {
  AP_GameChooseMode: [{ name: 'mode', type: 'integer' }, { name: 'fill', type: 'boolean' },
    { name: 'requestId', type: 'integer' }],
  AP_GameLobby: ['mode', 'present', 'waiting', 'requested', 'reason', 'requestId', 'entry', 'duelReason', 'roomReason',
    'lastChoice'].map(name => ({ name, type: 'integer' })),
  ...roomSignals,
};

export const signals = {
  ...roomAndLobbySignals,
  ...Object.fromEntries(Object.entries(duelSignals).map(([name, fields]) =>
    [name, fields.map(([parameter, type]) => ({ name: parameter, type }))])),
};

export const gameScript = 'auto_pets_game';
export const gameInterface = 'AutoPetsGame';
export const practiceSeed = 8;
export const roomGraphNames = { lobby: 'AP_GameLobby', room: 'AP_EightRoom', roomFight: 'AP_EightFight' };
export const graphNames = { ...roomGraphNames, duel: 'AP_Duel', duelFight: 'AP_DuelBattle' };

function selectSource(source, enabled, marker = 'internal') {
  return enabled ? source : source.replace(
    new RegExp(`^[ \\t]*(?:--|//) @${marker} begin\\r?\\n[\\s\\S]*?^[ \\t]*(?:--|//) @${marker} end\\r?\\n`, 'gm'),
    '',
  );
}

const back = (x, y) => button('Back', [x, y], [156, 48], '返回主菜单');
const view = (name, controls) => ({ ...group(name, [0, 0], [1280, 720], controls, false), active: false });

function sanitizeTextHeights(controls, parentH = 720) {
  return controls.map(control => {
    if (control.children) return { ...control, children: sanitizeTextHeights(control.children, control.size[1]) };
    if (control.kind !== 'text') return control;
    const fontSize = Math.max(16, control.text.fontSize);
    const needed = textHeight(fontSize);
    if (control.size[1] >= needed && fontSize === control.text.fontSize) return control;
    const maxH = Math.floor(parentH - 2 * Math.abs(control.position?.[1] ?? 0));
    const height = Math.min(maxH, Math.max(control.size[1], needed));
    const safeFont = height >= needed ? fontSize : Math.max(16, Math.floor((height - 10) / 1.5));
    return { ...control, size: [control.size[0], Math.max(height, textHeight(safeFont))], text: { ...control.text, fontSize: safeFont } };
  });
}

function lobbyButton(name, position, size, title, { primary = false, small = false, visible = true, formal = false } = {}) {
  const bg = small ? pigment.woodEdge : primary ? pigment.primary : pigment.chip;
  const caption = label('Title', formal ? [0, 2] : [0, 0], formal ? [size[0] - 6, size[1] - 8] : size,
    title, small ? 20 : 26, small ? pigment.cream : pigment.ink, 'centre', bg);
  const rim = formal ? [image('Rim', [0, 0], size, small ? pigment.woodRecess : primary ? pigment.primaryEdge : pigment.secondaryEdge, { image: 106053 })] : [];
  return { ...group(name, position, size, [...rim, caption, { name: 'Hit', kind: 'cursorArea', size }], visible), active: visible };
}

export function gameLayout(duelRules, internal, buildLabel, previewLobbyGuide = false) {
  const formal = !internal;
  const modeSize = [344, 112];
  const practice = internal && nativeRun.controls.map(control => {
    if (/^Enemy[1-5]$/u.test(control.name)) {
      return { ...control, children: control.children.filter(child => child.name !== 'Portrait') };
    }
    if (control.name !== 'Menu') return control;
    return { ...control, children: [...control.children.map(child => {
      if (child.name === 'Heading') return { ...child, text: { ...child.text, content: '单人 AI 练习' } };
      return child;
    }), back(425, -261)] };
  });
  const portraitSlot = name => group(name, [0, 0], [96, 154], [portrait()]);
  const slots = ['Pet1', 'Pet2', 'Pet3', 'Food1', 'Food2'];
  const portraitPool = view('PortraitPool', [
    ...slots.map((_, index) => portraitSlot(`Team${index + 1}`)),
    group('Shop', [0, 0], [1280, 720], slots.map(portraitSlot)),
  ]);
  return {
    name: gameInterface, script: gameScript, showCursor: true, blockCursor: true, blockKeys: true,
    controls: [
      { ...image('GameBackdrop', [0, 0], [1, 1], pigment.sky), anchor: { min: [0, 0], max: [1, 1] } },
      group('Lobby', [0, 0], [1280, 720], [
        ...(formal ? [
          image('Horizon', [0, 118], [1280, 124], pigment.horizon), image('SunGlow', [504, 252], [172, 172], pigment.sunGlow, { image: 106025, opacity: 0.35 }),
          image('SunCore', [504, 252], [74, 74], pigment.sunCore, { image: 106025 }), image('CloudLeft', [-471, 248], [166, 34], pigment.cloud, { image: 105102, opacity: 0.8 }),
          image('CloudRight', [321, 264], [118, 28], pigment.cloud, { image: 105102, opacity: 0.8 }), image('FarSlope', [-192, 4], [896, 232], pigment.farSlope, { image: 106025 }),
          image('NearSlope', [192, -31], [896, 206], pigment.nearSlope, { image: 106025 }), image('Lawn', [0, -163], [1280, 394], pigment.lawn),
          image('LawnEdge', [0, -345], [1280, 30], pigment.lawnEdge), image('TitleRim', [0, 228], [952, 102], pigment.edge, { image: 106053 }),
          image('TitlePlate', [0, 228], [946, 96], pigment.cream, { image: 106053 }),
        ] : []),
        label('Title', [0, 228], [930, 88], '小动物自走棋', 52, pigment.ink, 'centre', internal ? pigment.cream : undefined),
        label('Status', [0, 140], [1040, 44], '正在连接千星关卡', 22, pigment.ink, 'centre', pigment.canvas),
        group('Choices', [0, 18], [1112, 120], [
          ...(internal ? [
            lobbyButton('Practice', [-376, 0], modeSize, '单人 AI 练习', { primary: true }),
            lobbyButton('Duel', [0, 0], modeSize, '好友 1v1'),
          ] : []),
          lobbyButton('Room', [internal ? 376 : 0, 0], modeSize, '八人吃鸡', { primary: formal, formal }),
        ]),
        lobbyButton('Continue', [0, 18], modeSize, '', { primary: true, visible: false, formal }),
        label('Feedback', [0, -76], [1040, 56], '', 20, pigment.enemyMark),
        label('Help', [0, -148], [1034, 64],
          internal ? '好友 1v1 请先在千星好友房间邀请好友。' : '从千星好友房间邀请好友，空位由机器人补齐。', 20, pigment.ink),
        lobbyButton('Cancel', [-116, -246], [198, 82], '取消等待', { small: true, visible: false, formal }),
        lobbyButton('Exit', [116, -246], [198, 82], '退出指引', { small: true, formal }),
        ...(previewLobbyGuide ? [
          { ...label('GuideDetails', [0, -148], [1034, 104],
            'AI 练习 · 买入动物并编入阵容，与电脑对战。\n好友 1v1 · 两人在同一房间即可开局。\n八人吃鸡 · 空席由机器人补齐。', 20, pigment.ink, 'centre', pigment.canvas),
          active: false, visible: false },
          lobbyButton('Guide', [348, -246], [198, 82], '玩法说明', { small: true }),
        ] : []),
        ...(internal ? [] : [label('BuildVersion', [0, -320], [1000, 36], buildLabel, 16, pigment.ink)]),
      ]),
      ...(internal
        ? [view('Practice', practice), view('Duel', [...sanitizeTextHeights(duelLayout(duelRules).controls), back(221, 278)])]
        : [portraitPool, onlineBadgePool()]),
      view('Room', [...(internal ? unifiedRoomLayout : formalRoomLayout).controls, back(-145, 276)]),
    ],
  };
}

function gated(source, anchors, mode) {
  const gate = `if (f.getCustomVariable(f.getSelfEntity(), 'AP_GameMode').asType('int') !== ${mode}n) return;`;
  for (const anchor of anchors) {
    assert.equal(source.split(anchor).length, 2, 'Expected one authority callback to gate');
    source = source.replace(anchor, `${anchor}\n  ${gate}`);
  }
  return source;
}

export function nativeGame(lua53, lua54, parse, ids, { profile = 'formal', release, sourceRevision, previewLobbyGuide = false } = {}) {
  const internal = profile === 'internal';
  assert.ok(internal || profile === 'formal', 'Unknown game build profile');
  assert.ok(internal ? release === undefined : release, 'A formal game build requires the approved release scope');
  assert.ok(!previewLobbyGuide || internal, 'The lobby guide preview requires an internal build');
  if (!internal) validateRelease(release);
  const buildLabel = !internal && formalBuildLabel({ gameVersion: release.gameVersion, sourceRevision });
  const catalogProfile = release?.catalogProfile ?? 'release';
  const shop = nativeShop(lua53, lua54, catalogProfile);
  const room = nativeRoom(lua53, lua54, parse, ids.room, ids.roomFight, 1n, 1, undefined, catalogProfile);
  const roomSource = gated(room.roomSource, [
    ".on('whenTimerIsTriggered', (event, f) => {", '.onSignal(roomRequest, (event, f) => {',
  ], 8);
  const lobbySource = selectSource(selectSource(read('./game_lobby.ts'), false, 'turtle-lobby-trace'), internal)
    .replace('id: 1073741825,', `id: ${ids.lobby},`);
  const clientLayout = gameLayout(shop.rules, internal, buildLabel, previewLobbyGuide);
  const render = convert => {
    const wrap = (name, code, callbacks, argument = '') => [
      `local function ${name}(${argument})`,
      `local ${Object.values(callbacks).join(', ')}`,
      code,
      `return {${Object.entries(callbacks).map(([key, value]) => `${key} = ${value}`).join(', ')}}`,
      'end',
    ].join('\n');
    const views = [];
    if (internal) {
      views.push(wrap('practice_view', convert('./m1_ui.lua'), {
        start: 'OnStart', enable: 'OnEnable', disable: 'OnDisable', update: 'OnUpdate', destroy: 'OnDestroy',
      }));
      const duelUi = duelClientSource(convert('./m2_probe.lua'), shop)
        .replace('local root, offers = script.object, script.object',
          'local root, offers = view_root, view_root:GetChild("MarketOffers")');
      views.push(wrap('duel_view', duelUi,
        { start: 'OnStart', update: 'OnUpdate', destroy: 'OnDestroy', refresh: 'request_snapshot' }, 'view_root'));
    }
    const roomUi = roomClientSource(convert('./m3_room_ui.lua'), room.shopCatalog, !internal);
    views.push(wrap('room_view', roomUi, {
      start: 'OnStart', enable: 'OnEnable', disable: 'OnDisable', update: 'OnUpdate', destroy: 'OnDestroy', refresh: 'refresh',
    }));
    const portraitHome = internal ? 'Practice' : 'PortraitPool';
    const badgeHome = internal ? 'Duel/ReplayBoard/BadgePool' : 'BadgePool';
    return [`local online_portrait_home = '${portraitHome}'`, `local online_badge_home = '${badgeHome}'`,
      ...views, convert('./game_ui.lua', source => selectSource(selectSource(source, internal),
        previewLobbyGuide, 'preview-lobby-guide'))].join('\n\n');
  };
  const source = internal ? bundleRun(parse, true, render, clientLayout) : bundleRoom(parse, render, clientLayout);
  parse(source, { luaVersion: '5.3' });
  const graphs = [
    { graphId: ids.lobby, code: lobbySource },
    { graphId: ids.room, code: roomSource },
    { graphId: ids.roomFight, code: room.fightSource },
  ];
  if (internal) {
    const battle = nativeBattle(lua53, lua54, parse, catalogProfile);
    const [duel, duelFight] = duelGraphs(shop, battle, ids.duel, ids.duelFight, room.settings.STARTING_LIVES, true);
    const duelSource = gated(duel, [
      ".on('whenTimerIsTriggered', (event, f) => {", '.onSignal(request, (event, f) => {',
    ], 2);
    graphs.push({ graphId: ids.duel, code: duelSource }, { graphId: ids.duelFight, code: duelFight });
  }
  return {
    layout: clientLayout, source, roomSettings: room.settings,
    signals: internal ? signals : roomAndLobbySignals,
    playerVariables: internal ? playerVariables : lobbyVariables,
    shopRules: shop.rules, shopLevelThresholds: shop.levelThresholds, stockBaseLength: shop.start[0].length,
    shopCatalog: room.shopCatalog, graphs,
  };
}

// Hosted verification for a platform source change.
