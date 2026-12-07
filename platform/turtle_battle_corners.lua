-- The trailer's 26–29s layout keeps both identities and snapshot counters in their own corner.
local common = require("turtle_ui_common")
local markers = require("turtle_ui_markers")
local M = {}
local show, color = common.set_img_vis, common.hex
local white, ink = color("#FFFFFF"), color("#191712")
local panel = color("#201D19", 172)
local blue, orange = color("#A1E3FF"), color("#FFB78B")
local EDGE, STEP, Y = 628, 40, -323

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
    box(label, x, y, 42, 40)
    label.text, label.fontSize, label.minimumFontSize = tostring(value), 18, 18
    label.fontColor, label.enableOutline, label.outlineColor = white, true, ink
    align(label, "Middle")
end

local function side(stage, front, vm, bvm, snapshot, enemy, intro)
    local hud = stage:GetChild("TopHud")
    local prefix = enemy and "Enemy" or "Player"
    local metric = enemy and front or hud
    local life, wins = snapshot.lives, snapshot.wins
    if snapshot.lives_unknown then life = nil end
    if snapshot.wins_unknown then wins = nil end
    local name = common.clip_text(snapshot.name, 10)
    local name_width = math.max(88, (utf8.len(name) or #name) * 18 + 10)
    local count = 1 + (wins ~= nil and 1 or 0) + (life ~= nil and 1 or 0)
    local width = name_width + count * STEP + 22
    local edge = enemy and EDGE - width or -EDGE
    local bg = hud:GetChild(enemy and "LivesBg" or "GoldBg")
    box(bg, edge + width / 2, Y - 322, width, 54)
    bg.imageColor = panel
    show(bg, true)

    local start = enemy and EDGE - 12 - count * STEP or -EDGE + 10
    local x, y = start + STEP / 2, enemy and Y or Y - 322
    local round = metric:GetChild(enemy and "EnemyRoundIcon" or "RoundIcon")
    counter(round, metric:GetChild(enemy and "EnemyRoundVal" or "RoundVal"), snapshot.round or bvm.round or 1, x, y, 34)
    x = x + STEP
    local win_name = enemy and "EnemyWinIcon" or "WinsIcon"
    counter(metric:GetChild(win_name), metric:GetChild(enemy and "EnemyWinVal" or "WinsVal"), wins, x, y, 28)
    markers.draw_win_cup(metric, win_name, x, y, wins ~= nil)
    if wins ~= nil then x = x + STEP end
    local heart = enemy and front:GetChild("EnemyHeartIcon") or stage:GetChild("Heart1")
    if life ~= nil then common.apply_heart_sprite(heart, life > 0) end
    counter(heart, enemy and front:GetChild("EnemyHeartVal") or stage:GetChild("Summary"), life, x, Y, 32)

    local nx = enemy and edge + 10 + name_width / 2 or EDGE * -1 + width - 10 - name_width / 2
    local direction = enemy and "Right" or "Left"
    local identity = front:GetChild(prefix .. "Side")
    box(identity, nx, Y + 10, name_width, 26)
    align(identity, direction)
    show(identity, true)
    local team = front:GetChild(prefix .. "Tag")
    team.text = name
    if bvm.intro_alpha then
        intro(team, bvm.intro_alpha, enemy)
    else
        box(team, nx, Y - 11, name_width, 30)
        team.fontSize, team.minimumFontSize, team.fontColor = 17, 17, enemy and orange or blue
        team.bgColor, team.enableOutline = common.rgba(0, 0, 0, 0), false
        align(team, direction)
    end
end

function M.render(stage, front, vm, bvm, player, opponent, intro)
    local hud = vm.hud or {}
    local p = player or hud
    local own = {name = vm.team_name or p.name or "我方阵容", round = p.round or hud.round,
        wins = p.wins, wins_unknown = p.wins_unknown, lives = p.lives, lives_unknown = p.lives_unknown}
    local e = opponent or {}
    local other = {name = e.name or bvm.opponent_label or "镜像战队", round = e.round or bvm.round,
        wins = e.wins, wins_unknown = e.wins_unknown, lives = e.lives, lives_unknown = e.lives_unknown}
    side(stage, front, vm, bvm, own, false, intro)
    side(stage, front, vm, bvm, other, true, intro)
    show(stage:GetChild("WinVal"), false)
    for i = 2, common.LIFE_HEART_SLOTS do common.set_life_heart(stage, i, nil) end
end

return M
