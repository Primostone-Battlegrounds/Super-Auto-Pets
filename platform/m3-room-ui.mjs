import assert from 'node:assert/strict';
import fs from 'node:fs';
import { group, image, label, pigment, terrain } from './m1-ui.mjs';
import { bundleBattleReplay } from './m1-bundle.mjs';
import { clearingColours as clearing, labelFront, onlineBadgeSource, standingsLayout } from './multiplayer-standings.mjs';

const slots = [1, 2, 3, 4, 5];
const slotX = slot => (slot - 3) * 162;
const shopActionsY = -276;
const browse = [
  ['Reroll', '刷新货架'], ['Sell', '出售队员'], ['Merge', '合并队员'], ['Reward', '买升级奖励'],
  ['RewardNext', '下个奖励'],
];

function roomLayout(unified, formal = false) {
  function button(name, x, y, width, height, text, primary = false, fontSize = 17, fill = pigment.chip, art) {
    const size = [width, height];
    const captionSize = [width - 10, height];
    const captionPosition = [0, 0];
    const visualSize = [...size];
    const inspect = unified && name.startsWith('Inspect');
    const inspectY = name === 'InspectReward' ? 0 : -13;
    const lake = name.startsWith('Freeze') || ['Previous', 'Forward', 'Auto', 'Speed', 'Follow'].includes(name);
    const primaryRim = formal && primary && !art ? [image('Rim', [0, 0], size, pigment.primaryEdge, { image: 107015 })] : [];
    let surface = unified
      ? (inspect ? terrain('Surface', [0, inspectY], [width, 34], pigment.shieldFace)
        : primary ? image('Surface', [0, primaryRim.length ? 2 : 0], primaryRim.length ? [width - 4, height - 6] : size, pigment.primaryFace)
        : lake ? image('Surface', [0, 0], size, pigment.ice, { image: 107012 })
          : terrain('Surface', [0, 0], size, pigment.woodEdge))
      : image('Surface', [0, 0], size, primary ? pigment.primaryFace : pigment.chip);
    if (inspect) {
      captionPosition[1] = inspectY;
      captionSize[1] = 34;
    }
    if (unified && art) {
      const team = art === 'team';
      surface = terrain('Surface', [0, 3], [width - 20, 32], team ? clearing.recess : fill);
      captionSize[1] = team ? 36 : 44;
      captionPosition[1] = team ? -11 : 3;
      visualSize[1] = team ? 128 : height;
      fontSize = team ? 16 : 18;
    }
    const ink = primary ? pigment.primaryInk : unified && !art ? pigment.cream : pigment.ink;
    return group(name, [x, y], visualSize, [
      ...primaryRim,
      surface,
      label('Text', captionPosition, captionSize, text, fontSize, ink),
      { name: 'Hit', kind: 'cursorArea', size },
    ]);
  }

  function inspectable(name, inspect, x, y, width, height, fill = pigment.chip, art) {
    const inspectWidth = 56;
    const hitGap = 8;
    const main = button(name, x, y, width, height, '', false, 17, fill, art);
    const caption = main.children.find(c => c.name === 'Text');
    caption.position[0] = -inspectWidth / 2;
    caption.size[0] = width - inspectWidth - (unified && art === 'team' ? 0 : 10);
    const hit = main.children.find(c => c.name === 'Hit');
    hit.position = [-(inspectWidth + hitGap) / 2, 0];
    hit.size = [width - inspectWidth - hitGap, height];
    if (unified && art) {
      const surface = main.children.find(control => control.name === 'Surface');
      surface.position[0] = -inspectWidth / 2;
      surface.size[0] = width - inspectWidth - 12;
    }
    const detail = button(inspect, x + (width - inspectWidth) / 2, y, inspectWidth, height,
      art === 'food' ? '详情' : '技能', false, 16, pigment.shieldFace);
    if (unified && name.startsWith('Offer')) {
      const surface = detail.children.find(control => control.name === 'Surface');
      surface.position[0] = 5;
      surface.size[0] -= 12;
      detail.children.find(control => control.name === 'Text').position[0] = 5;
    }
    return [main, detail];
  }

  const replayActions = [['Previous', '上一帧'], ['Forward', '下一帧'], ['Auto', '暂停'],
    ...(unified ? [['Speed', '倍速 · 1x']] : []), ['Follow', '追到最新']];
  return {
    name: 'AP_Room',
    script: 'm3_room_ui',
    showCursor: true,
    blockCursor: true,
    blockKeys: true,
    controls: [
      group('Match', [-139, 0], [866, 642], [
        image('Border', [0, 0], [866, 642], pigment.edge),
        image('Paper', [0, 0], [860, 636], pigment.canvas),
        label('Heading', unified ? [-277, 276] : [-207, 276], [unified ? 270 : 412, 56],
          '八席淘汰赛', 30, pigment.ink, 'left'),
        label('Status', [0, 225], [820, 42], '连接房间中', 20, pigment.ink, 'left'),
        group('Shop', [0, unified ? 0 : 10], [832, unified ? 640 : 470], [
          ...(unified ? [
            image('Sky', [0, formal ? 50 : 31], [828, formal ? 288 : 326], clearing.sky),
            ...(formal ? [
              image('Horizon', [0, 118], [828, 86], pigment.horizon),
              image('SunGlow', [81, 174], [38, 38], pigment.sunGlow, { image: 106025, opacity: 0.35 }),
              image('SunCore', [81, 174], [34, 34], pigment.sunCore, { image: 106025 }),
              image('FarSlope', [-130, 72], [560, 116], pigment.farSlope, { image: 106025 }),
              image('NearSlope', [140, 56], [540, 106], pigment.nearSlope, { image: 106025 }), image('Lawn', [0, 82], [828, 118], pigment.lawn),
              image('OwnField', [0, 103], [808, 104], pigment.player),
              image('ShopCloud', [234, 157], [114, 26], pigment.cloud, { image: 105102, opacity: 0.85 }),
              image('GroveLeft', [-300, 100], [214, 91], pigment.farSlope, { image: 105135 }),
              image('GroveRight', [322, 97], [171, 104], pigment.nearSlope, { image: 105136 }),
              image('TrayOutline', [0, -42], [832, 134], pigment.edge, { image: 106053 }),
              image('TrayEdge', [0, -44], [826, 128], pigment.woodEdge, { image: 106053 }),
            ] : []),
            image('Turf', [0, formal ? -43 : -53], [formal ? 820 : 828, formal ? 124 : 158], clearing.ground),
            ...(formal ? [image('TrayHighlight', [0, 18], [808, 5], pigment.woodHighlight)] : []),
            labelFront('TeamFront', [334, 171], '前排 ›', pigment.playerMark),
          ] : []),
          label('Money', [0, unified ? 174 : 160], [810, 42], '', 20, pigment.ink, 'left'),
          ...slots.flatMap(slot => [
            ...(slot <= 3 || formal ? inspectable(`Offer${slot}`, `InspectOffer${slot}`, slotX(slot), unified ? 0 : -7, 154,
              unified ? 88 : 80, slot <= 3 ? clearing.nearTrack : clearing.farTrack, slot <= 3 ? 'offer' : 'food')
              : [button(`Offer${slot}`, slotX(slot), unified ? 0 : -7, 154, unified ? 88 : 80, '', false, 17, clearing.farTrack, 'offer')]),
            button(`Freeze${slot}`, slotX(slot), formal ? -81 : unified ? -78 : -74, 154, unified ? 52 : 48, '冻结', false, 18),
            ...inspectable(`Team${slot}`, `InspectTeam${slot}`, -slotX(slot), unified ? 103 : 94, 154, unified ? 96 : 76, pigment.rail, 'team'),
          ]),
          ...browse.flatMap(([name, text], index) => {
            if (unified && name === 'Reroll') return [button(name, -310, shopActionsY, 206, 82, text, true, 24)];
            const x = unified ? (index - 2.5) * 192 : slotX(index + 1);
            const y = unified ? -204 : -135;
            return name === 'Reward' ? inspectable(name, 'InspectReward', x, y, 154, 52)
              : [button(name, x, y, 154, 52, text, false, unified ? 18 : 17)];
          }),
          ...(formal ? [image('AbilityPaper', [0, -145], [818, 64], pigment.cream, { image: 106053 })] : []),
          label('AbilityTitle', [0, formal ? -130 : unified ? -121 : -182], [formal ? 780 : 810, 34],
            formal ? '点「技能」或「详情」查看' : '点动物旁的「技能」查看', 16,
            unified ? pigment.enemyMark : pigment.ink, 'left'),
          label('AbilityBody', [0, formal ? -160 : unified ? -157 : -215], [formal ? 780 : 810, formal ? 34 : 38], '', 16, pigment.ink, 'left'),
        ], false),
        ...(formal ? [
          group('Settlement', [0, -12], [832, 426], [
            image('Paper', [0, 0], [820, 414], pigment.canvas),
            label('Placement', [0, 88], [774, 84], '', 44, clearing.ink),
            label('Summary', [0, 6], [774, 56], '', 26, pigment.ink),
            label('ReplayGuide', [0, -86], [774, 42], '', 20, pigment.muted),
            label('RestartGuide', [0, -135], [774, 52], '在千星房间选择「重新挑战」可再开一局', 22, pigment.muted),
          ], false),
          { ...button('ResultReplay', 0, shopActionsY, 260, 82, '回看最后一战', true, 24), visible: false, active: false },
        ] : []),
        group('Replay', [0, 10], [832, unified ? 426 : 370], [
          ...(unified ? [
            group('Stage', [0, 22], [820, 228], [
              image('Meadow', [0, 0], [820, 228], clearing.grass),
              ...(formal ? [
                image('Sky', [0, 74], [820, 80], pigment.sky),
                image('Horizon', [0, 52], [820, 36], pigment.horizon),
                image('LawnEdge', [0, -104], [820, 20], pigment.lawnEdge),
                image('FarCloud', [292, 90], [183, 42], pigment.cloud, { image: 105102, opacity: 0.85 }),
                image('Pine', [-385, 74], [42, 78], pigment.lawnEdge, { image: 105098 }),
                image('Canopy', [-296, 68], [218, 91], pigment.foliage, { image: 105135 }),
              ] : []),
            ]),
          ] : []),
          label('RoundText', [0, unified ? 173 : 144], [800, unified ? 58 : 66], '', 16, pigment.ink, 'left'),
          ...(unified ? [
            terrain('Enemy', [130, 27], [560, 114], clearing.enemyLane),
            terrain('Ally', [-130, 32], [560, 114], clearing.ownLane),
            ...(formal ? [image('ClashGlow', [0, 30], [36, 82], pigment.sunCore, { image: 106025, opacity: 0.25 })] : []),
            labelFront('OwnFront', [-65, 120], '己方前排 ›', pigment.playerMark),
            labelFront('EnemyFront', [65, 120], '‹ 对方前排', pigment.enemyMark),
          ] : [
            image('Ally', [-207, 24], [403, 143], pigment.rail),
            image('Enemy', [207, 24], [403, 143], pigment.opposingRail),
          ]),
          ...slots.flatMap(slot => [
            label(`Own${slot}`, [-48 - (slot - 1) * 80, unified ? 31 : 24], [unified ? 80 : 78, 112], '', unified ? 18 : 16, pigment.ink),
            label(`Enemy${slot}`, [48 + (slot - 1) * 80, unified ? 31 : 24], [unified ? 80 : 78, 112], '', unified ? 18 : 16, pigment.ink),
          ]),
          label('Event', [0, unified ? -107 : -72], [800, unified ? 36 : 50], '', 16, unified ? pigment.enemyMark : pigment.ink),
          ...replayActions.map(([name, text], index) => button(name,
            (index - (replayActions.length - 1) / 2) * (unified ? 162 : 202), unified ? -170 : -133,
            unified ? 152 : 188, unified ? 82 : 52, text, false, unified ? 20 : 17)),
        ], false),
        unified ? button('Refresh', 159, 276, 152, 48, '同步 · E') : button('Refresh', -327, -254, 164, 48, '同步 · E'),
        unified ? button('Ready', 310, shopActionsY, 206, 82, '出战 · F', true, 24)
          : button('Ready', -131, -254, 182, 48, '准备 · F', true),
        unified ? button('Forfeit', 327, 276, 164, 48, '认输') : button('Forfeit', 327, -254, 164, 48, '认输'),
        label('Hint', [0, unified ? shopActionsY : -302], unified ? [388, 72] : [810, 34], '正在读取房间状态',
          unified ? 18 : 16, pigment.muted, unified ? 'centre' : 'left'),
      ]),
      standingsLayout('room', { position: [452, 0], themed: unified }),
    ],
  };
}

export const m3RoomLayout = roomLayout(false);
export const unifiedRoomLayout = roomLayout(true);
export const formalRoomLayout = roomLayout(true, true);

function catalogLua(items) {
  return Object.entries(items).map(([rawCode, value]) => {
    const code = Array.isArray(items) ? Number(rawCode) + 1 : Number(rawCode);
    assert.ok(Number.isInteger(code) && code > 0 && code < 10000);
    const name = typeof value === 'string' ? value : value.name;
    assert.ok(/^[\p{L}\p{N}_ ·（）-]+$/u.test(name));
    const attack = value.attack ?? 0;
    const health = value.health ?? 0;
    assert.ok(Number.isSafeInteger(attack) && Number.isSafeInteger(health));
    if (value.id) assert.match(value.id, /^[a-z][a-z0-9_]*$/);
    const id = value.id ? `,id="${value.id}"` : '';
    return `[${code}]={name="${name}",attack=${attack},health=${health}${id}}`;
  }).join(',');
}

export function roomClientSource(template, { pet, food, battle = pet }, formal = false) {
  const shared = fs.readFileSync(new URL('./multiplayer_standings.lua', import.meta.url), 'utf8');
  return [
    `local formal_room_ui = ${formal}`,
    onlineBadgeSource,
    `local standings = (function()\n${shared}\nend)()`,
    `local pets = {${catalogLua(pet)}}`, `local foods = {${catalogLua(food)}}`,
    `local fighters = {${catalogLua(battle)}}`, template,
  ].join('\n\n');
}

export function m3RoomUiSource(catalog, parse, release = false) {
  return roomClientSource(bundleBattleReplay(parse, './m3_room_ui.lua', release), catalog);
}
