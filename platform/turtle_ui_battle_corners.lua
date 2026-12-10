-- The trailer's 26–29s layout keeps both identities and snapshot counters in their own corner.
local common = require("turtle_ui_common")
local markers = require("turtle_ui_markers")
local viewport = require("turtle_ui_viewport")
local M = {}
local show, color = common.set_img_vis, common.hex
local white, ink = color("#FFFFFF"), color("#191712")
local blue, orange = color("#A1E3FF"), color("#FFB78B")
local STEP = 40

local function box(node, x, y, w, h)
    node:SetAnchoredPosition(x, y)
    node:SetSizeDelta(w, h)
end

local function align(node, key)
    if Enum and Enum.TextHorizontalAlignment then node.horizontalAlignment = Enum.TextHorizontalAlignment[key] end
end

local function counter(icon, label, value, x, y, size)
    show(icon, value ~= nil)
    show(label, value ~= nil)
    if value == nil then return end
    box(icon, x, y, size, size)
    box(label, x + 4, y - 2, 54, 46)
    label.text, label.fontSize, label.minimumFontSize = tostring(value), size >= 43 and 26 or 18, 18
    label.fontColor, label.enableOutline, label.outlineColor = white, true, ink
    align(label, "Middle")
end

local sides = {
    player = {root = "TopHud", bg = "GoldBg", tag = "PlayerTag", identity = "PlayerSide", align = "Left",
        round = "RoundIcon", round_value = "RoundVal", wins = "WinsIcon", win_value = "WinsVal",
        heart = "Heart1", life_value = "Summary", ink = blue, panel = color("#162F41", 232), parent_y = 322},
    enemy = {root = "BattleFront", bg = "LivesBg", tag = "EnemyTag", identity = "EnemySide", align = "Right",
        round = "EnemyRoundIcon", round_value = "EnemyRoundVal", wins = "EnemyWinIcon", win_value = "EnemyWinVal",
        heart = "EnemyHeartIcon", life_value = "EnemyHeartVal", ink = orange, panel = color("#422A25", 232), parent_y = 0, enemy = true},
}

local function draw_metrics(stage, front, config, snapshot, start, base_y, step)
    local scale = step / STEP
    local metric = stage:GetChild(config.root)
    local x, y = start + step / 2, base_y - config.parent_y
    counter(metric:GetChild(config.round), metric:GetChild(config.round_value), snapshot.round, x, y, 34 * scale)
    x = x + step
    counter(metric:GetChild(config.wins), metric:GetChild(config.win_value), snapshot.wins, x, y, 28 * scale)
    markers.draw_win_cup(metric, config.wins, x, y, snapshot.wins ~= nil, 1.17 * scale)
    if snapshot.wins ~= nil then x = x + step end
    local life_root = config.enemy and front or stage
    local heart = life_root:GetChild(config.heart)
    if snapshot.lives ~= nil then common.apply_heart_sprite(heart, snapshot.lives > 0) end
    counter(heart, life_root:GetChild(config.life_value), snapshot.lives, x, base_y, 32 * scale)
end

local function identity(front, config, name, x, width, y)
    local label = front:GetChild(config.identity)
    box(label, x, y + 10, width, 26)
    align(label, config.align)
    show(label, true)
    local team = front:GetChild(config.tag)
    team.text = name
    show(team, true)
    box(team, x, y - 11, width, 30)
    team.fontSize, team.minimumFontSize, team.fontColor = 17, 17, config.ink
    team.bgColor, team.enableOutline = common.rgba(0, 0, 0, 0), false
    align(team, config.align)
end

local function opening_side(stage, front, config, snapshot, bvm, intro, name, count, bg)
    show(bg, false)
    show(front:GetChild(config.identity), false)
    local tag = front:GetChild(config.tag)
    tag.text = name
    local x, alpha = intro(tag, bvm, config.enemy, name)
    local step = 66
    draw_metrics(stage, front, config, alpha > 0 and snapshot or {}, x - count * step / 2, 31, step)
end

local function known_count(snapshot)
    return 1 + (snapshot.wins ~= nil and 1 or 0) + (snapshot.lives ~= nil and 1 or 0)
end

local function side(stage, front, config, snapshot, bvm, intro)
    if snapshot.wins_unknown then snapshot.wins = nil end
    if snapshot.lives_unknown then snapshot.lives = nil end
    local name = common.clip_text(snapshot.name, bvm.intro_alpha and 16 or 10)
    local count = known_count(snapshot)
    local bg = stage:GetChild("TopHud"):GetChild(config.bg)
    if bvm.intro_alpha then
        opening_side(stage, front, config, snapshot, bvm, intro, name, count, bg)
        return
    end
    -- Native clients may omit the optional UTF-8 library.
    local _, letters = name:gsub("[^\128-\191]", "")
    local name_width = math.max(88, letters * 18 + 10)
    local width = name_width + count * STEP + 22
    local half_w, half_h = viewport.half_size()
    local outer, y = half_w - 12, 37 - half_h
    local edge = config.enemy and outer - width or -outer
    box(bg, edge + width / 2, y - 322, width, 54)
    bg.imageColor = config.panel
    show(bg, true)
    local start = config.enemy and outer - 12 - count * STEP or -outer + 10
    local nx = config.enemy and edge + 10 + name_width / 2 or -outer + width - 10 - name_width / 2
    draw_metrics(stage, front, config, snapshot, start, y, STEP)
    identity(front, config, name, nx, name_width, y)
end

function M.render(stage, front, vm, bvm, player, opponent, intro)
    local hud = vm.hud or {}
    local p = player or hud
    local own = {name = vm.team_name or p.name or "我方阵容", round = p.round or hud.round or bvm.round or 1,
        wins = p.wins, wins_unknown = p.wins_unknown, lives = p.lives, lives_unknown = p.lives_unknown}
    local e = opponent or {}
    local other = {name = e.name or bvm.opponent_label or "镜像战队", round = e.round or bvm.round or 1,
        wins = e.wins, wins_unknown = e.wins_unknown, lives = e.lives, lives_unknown = e.lives_unknown}
    side(stage, front, sides.player, own, bvm, intro)
    side(stage, front, sides.enemy, other, bvm, intro)
    show(stage:GetChild("WinVal"), false)
    for i = 2, common.LIFE_HEART_SLOTS do common.set_life_heart(stage, i, nil) end
end

return M
