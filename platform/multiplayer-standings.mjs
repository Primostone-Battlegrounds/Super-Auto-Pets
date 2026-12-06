import fs from 'node:fs';
import { group, image, label, pigment } from './m1-ui.mjs';

export const clearingColours = {
  sky: '#8adcf7', grass: '#a9e36c', ground: '#e9ae66', ownLane: '#bde9a1', enemyLane: '#ffd29c',
  farTrack: '#f9d08c', nearTrack: '#f9d08c', recess: '#754021', teal: '#235a91', ink: '#33221a',
};

export function labelFront(name, position, content, background = pigment.playerMark) {
  const front = label(name, position, [114, 36], content, 16, pigment.cream);
  Object.assign(front.text, { background, backgroundOpacity: 1 });
  return front;
}

export function onlineBadgePool() {
  const badge = (name, font, ink, background) => {
    const node = label(name, [0, 0], [52, 34], '', font, ink);
    Object.assign(node.text, { background, backgroundOpacity: 1, minFontSize: 16 });
    return { ...node, visible: false };
  };
  return group('BadgePool', [0, 0], [1064, 300], [
    ...Array.from({ length: 10 }, (_, index) => [
      badge(`Attack${index + 1}`, 16, pigment.attackInk, pigment.attackFace),
      badge(`Life${index + 1}`, 16, pigment.lifeInk, pigment.lifeFace),
    ]).flat(),
    ...Array.from({ length: 5 }, (_, index) => badge(`Price${index + 1}`, 16, pigment.gold, pigment.priceFace)),
  ], false);
}

// The mutually exclusive online views draw the same authored badges at their
// active slot anchors. No input listeners or game state are attached to them.
export const onlineBadgeSource = `
local function bind_online_badges(pool)
    if not pool then return nil end
    local source = pool.parent
    local index = pool:GetSiblingIndex()
    local state, fields = nil, {}
    local function set(control, value)
        local visible = value ~= nil
        if visible then control:SetActive(true); control.text = value end
        control:SetVisible(visible)
        if not visible then control:SetActive(false) end
    end
    for slot = 1, 10 do
        fields[slot] = {pool:GetChild("Attack" .. slot), pool:GetChild("Life" .. slot),
            slot > 5 and pool:GetChild("Price" .. (slot - 5)) or nil}
    end
    local cues = {fields[6][3], fields[7][3], fields[8][3]}
    local function colour(rgb)
        return Color((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 255)
    end
    local function hide()
        if state then
            for _, control in ipairs(cues) do set(control, nil) end
            pool:SetVisible(false)
            pool:SetActive(false)
            state = nil
        end
    end
    local function place(field, stacked)
        local gap, width = 28, 52
        if state == "replay" then
            gap, width = 20, 38
            if stacked then gap, width = 0, 74 end
        end
        field[1]:SetSizeDelta(width, 34)
        field[2]:SetSizeDelta(width, 34)
        field[1]:SetAnchoredPosition(field.x - gap, field.y)
        field[2]:SetAnchoredPosition(field.x + gap, field.y - (stacked and 34 or 0))
        field.stacked = stacked
    end
    local function select(phase, parent, anchors)
        if state == phase then return end
        pool.parent = parent
        pool:SetAsLastSibling()
        state = phase
        for slot, field in ipairs(fields) do
            field.x, field.y, field.cue_x, field.cue_y = anchors(slot)
            place(field, false)
            if phase == "shop" and field[3] then field[3]:SetAnchoredPosition(field.cue_x, field.cue_y) end
            for _, control in ipairs(field) do set(control, nil) end
        end
        if phase == "shop" then
            for _, control in ipairs(cues) do
                control:SetSizeDelta(52, 34)
                control.bgColor, control.fontColor = Color(255, 225, 146, 255), Color(99, 64, 18, 255)
            end
        end
        pool:SetActive(true)
        pool:SetVisible(true)
    end
    local function paint(slot, attack, life, price, bonus)
        local field = fields[slot]
        local sign = bonus and "+" or ""
        if state == "replay" then
            local stacked = math.abs(attack or 0) >= 100 or math.abs(life or 0) >= 100
            if stacked ~= field.stacked then place(field, stacked) end
        end
        set(field[1], attack ~= nil and ("攻" .. sign .. attack) or nil)
        set(field[2], life ~= nil and ("命" .. sign .. life) or nil)
        if state == "shop" and field[3] then set(field[3], price ~= nil and (price .. " 金") or nil) end
    end
    local function place_cue(control, cue, own_side)
        if not cue then set(control, nil); return end
        local field = fields[(cue.side == own_side and 0 or 5) + cue.slot]
        control:SetSizeDelta(76, 36)
        control:SetAnchoredPosition(field.cue_x, field.cue_y)
        control.bgColor, control.fontColor = colour(cue.face), colour(cue.ink)
        set(control, cue.label)
    end
    local function feedback(primary, target, own_side)
        if state ~= "replay" then return end
        local damage = primary and (primary.kind == "damage" or primary.kind == "guard")
        place_cue(cues[1], damage and primary, own_side)
        place_cue(cues[2], not damage and primary, own_side)
        place_cue(cues[3], target, own_side)
    end
    return {select = select, hide = hide, paint = paint, feedback = feedback, restore = function()
        hide()
        if source and source.alive and pool.alive then
            pool.parent = source
            pool:SetSiblingIndex(index)
            pool:SetAnchoredPosition(0, 0)
        end
    end}
end
`;

const modes = {
  duel: { title: '好友 1v1', probeTitle: '双人同步样本', seats: 2,
    signal: 'AP_DuelSnapshot', refresh: 'AP_DuelRequest' },
  room: { title: '八席淘汰赛', probeTitle: '八席平台样本', seats: 8,
    signal: 'AP_EightProbeView', refresh: 'AP_EightProbeRequest' },
};
export function standingsLayout(mode, { position = [0, 0], probe = false, strip = false, themed = false } = {}) {
  const { title, probeTitle, seats } = modes[mode];
  const heading = probe ? probeTitle : title;
  const headerFill = themed ? pigment.woodEdge : pigment.woodFace;
  const headerInk = themed ? pigment.cream : pigment.ink;
  const detailInk = pigment.muted;
  const opponentInk = pigment.enemyMark;
  if (strip) {
    if (mode !== 'duel') throw new Error('Only the duel uses a standings strip');
    return group('Standings', position, [1000, 64], [
      image('Border', [0, 0], [1000, 64], pigment.edge),
      image('Paper', [0, 0], [994, 58], pigment.canvas),
      image('Header', [-400, 0], [174, 58], headerFill),
      label('Heading', [-400, 0], [165, 35], heading, 20, headerInk),
      label('Phase', [-187, 14], [225, 28], '等待关卡状态', 16, pigment.ink),
      label('Opponent', [-187, -14], [225, 26], '', 15, opponentInk),
      label('Count', [7, 0], [140, 26], '', 15, detailInk),
      ...[1, 2].flatMap((seat) => {
        const x = 178 + (seat - 1) * 210;
        return [
          image(`SeatSurface${seat}`, [x, 0], [196, 58], pigment.chip),
          label(`Seat${seat}`, [x, 14], [188, 28], '', 16, pigment.ink),
          label(`Seat${seat}Detail`, [x, -14], [188, 26], '', 15, detailInk),
        ];
      }),
    ]);
  }
  const height = 160 + seats * 68;
  const top = height / 2;
  return group('Standings', position, [248, height], [
    image('Border', [0, 0], [248, height], pigment.edge),
    image('Paper', [0, 0], [242, height - 6], pigment.canvas),
    image('Header', [0, top - 26], [232, 44], headerFill),
    label('Heading', [0, top - 26], [224, 44], heading, 22, headerInk),
    label('Phase', [0, top - 67], [224, 34], '等待关卡状态', 16, pigment.ink),
    label('Count', [0, top - 101], [224, 34], '', 16, detailInk),
    label('Opponent', [0, top - 135], [224, 34], '', 16, opponentInk),
    ...Array.from({ length: seats }, (_, index) => {
      const seat = index + 1;
      const y = top - 188 - index * 68;
      return [
        image(`SeatSurface${seat}`, [0, y], [232, 66], index % 2 === 1 ? pigment.cream : pigment.chip),
        label(`Seat${seat}`, [0, y + 16], [210, 34], '', 16, pigment.ink, 'left'),
        label(`Seat${seat}Detail`, [0, y - 17], [210, 34], '', 16, detailInk, 'left'),
      ];
    }).flat(),
  ]);
}

export function standingsRequest(mode) {
  return modes[mode].refresh;
}

export function standingsScript(mode, fields) {
  const { signal, refresh } = modes[mode];
  const allowed = mode === 'duel' ? [4, 7] : [1];
  if (!allowed.includes(fields)) throw new Error(`Unsupported ${mode} refresh arity ${fields}`);
  const module = fs.readFileSync(new URL('./multiplayer_standings.lua', import.meta.url), 'utf8');
  const request = '    request:AddInt(0)\n'.repeat(fields);
  return `local standings = (function()\n${module}\nend)()
local render

local function receive(_, fields)
    if render then render(standings.${mode}_probe(fields)) end
end

function OnStart()
    render = standings.bind(assert(script.object:GetChild('Standings')), '${mode}')
    script:RegisterServerSignalHandler('${signal}', receive)
    local request = game.ServerSignal('${refresh}')
${request}    request:SendSignal()
end

function OnDestroy()
    script:UnregisterServerSignalHandler('${signal}')
    render = nil
end
`;
}
