-- Round portraits come from the final battle board. The preserved formation is
-- displayed separately at the end of the run, even if it lost its last battle.
local common = require("turtle_ui_common")
local M = {}

local foot_shadow = common.hex("#0C1D30", 180)

local function survivors(s)
    if s.bye then return end
    if s.outcome == "win" then return s.surviving_team end
    if s.outcome == "loss" then return s.enemy_surviving_team end
end

function M.round_subtitle(s, delta)
    local team = survivors(s)
    if not team or #team == 0 or s.mode == "friend_duel" then return delta end
    return delta .. (s.outcome == "loss" and " · 对方存活 " or " · 我方存活 ") .. #team .. " 只"
end

function M.paint_survivors(pool, settlement, center, bases, inline)
    local team = survivors(settlement)
    if not team then return end
    local enemy, count = settlement.outcome == "loss", math.min(5, #team)
    -- The room card leaves a taller stage between the metrics and the actions.
    local pitch, scale, y = 96, 1.65, -68
    if inline then
        pitch, scale, y = 124, count <= 2 and 2.55 or 2.15, -74
    end
    for i = 1, count do
        local unit = team[i]
        if unit and not unit.empty then
            local offset = ((count + 1) / 2 - i) * pitch
            local x = center + (enemy and -offset or offset)
            local pad = common.opt_child(bases, "TeamPad" .. i)
            if pad then
                common.set_plate_image(pad, common.ICON_ID.circle, foot_shadow)
                pad:SetAnchoredPosition(x, y - 23 * scale)
                pad:SetSizeDelta(42 * scale, 8 * scale)
                common.set_img_vis(pad, true)
            end
            pool.place("win_" .. i, unit.art_id or unit.id, unit.art_kind or "pet",
                x, y, {scale = scale, mirrored = enemy})
        end
    end
end

local function mark(node, image, tint, x, y, size)
    common.set_plate_image(node, image, common.hex(tint))
    node:SetAnchoredPosition(x, y)
    if node.SetSizeDelta then node:SetSizeDelta(size, size) end
    common.set_vis(node, true)
end

function M.paint_rank_marker(node, show, crown_y, opts, rows, center, columns)
    if not node or not show then return end
    if crown_y then
        local x = opts.inline and center + columns[1][1] or -247
        mark(node, common.ICON_ID.crown, common.THEME.ink, x, crown_y, 24)
        return
    end
    if not opts.inline or opts.room_ended then return end
    for i, row in ipairs(rows or {}) do
        if row.is_self and row.outcome == "loss" and row.active and (row.lives or 0) > 0 then
            mark(node, common.ICON_ID.skull, "#FFFFFF", center + columns[3][1], 196 - (i - 1) * 55, 14)
            return
        end
    end
end

local CUP_PARTS = {{"Handles", 6, 56, 24}, {"Foot", -14, 30, 20}, {"", 18, 40, 52}}
local function paint_cup_parts(front, name, x, y, scale, show)
    if not common.opt_child(front, name .. "Handles") then return false end
    for _, part in ipairs(CUP_PARTS) do
        local node = common.opt_child(front, name .. part[1])
        common.set_img_vis(node, show)
        if node and show then
            node:SetAnchoredPosition(x, y + part[2] * scale)
            node:SetSizeDelta(part[3] * scale, part[4] * scale)
        end
    end
    return show
end

function M.paint_cup(front, favored, settlement, x, y)
    local show = favored and not (settlement.ended and settlement.mode == "solo_room")
    return paint_cup_parts(front, "VictoryCup", x, y, 1, show)
end

local function stamp(node, sprite, tint, x, y, w, h)
    if not node then return end
    common.set_plate_image(node, sprite, tint)
    node:SetAnchoredPosition(x, y)
    if node.SetSizeDelta then node:SetSizeDelta(w, h) end
    common.set_img_vis(node, true)
end

function M.paint_emblem_accents(bases, emblem, settlement, ended, favored, loss, survived_limit, x, y)
    local backing = common.opt_child(bases, "OfferFrame4")
    local room = settlement.mode == "solo_room"
    if loss then
        local tint = common.hex(common.THEME.cream)
        if not room then
            stamp(common.opt_child(bases, "OfferFrame5"), common.ICON_ID.bolt, tint, x, y + 1, 31, 42)
        elseif not ended then
            -- The standings drawer owns OfferFrame5. Use the glow slot for the crack.
            stamp(backing, common.ICON_ID.bolt, tint, x, y + 1, 31, 42)
            return
        end
    end
    if settlement.outcome == "draw" and not ended and not settlement.bye then
        local tint = common.hex(common.THEME.cream)
        stamp(backing, common.ICON_ID.rounded_plate, tint, x, y - 10, 58, 9)
        stamp(emblem, common.ICON_ID.rounded_plate, tint, x, y + 10, 58, 9)
    elseif favored or loss or survived_limit then
        local tint = favored and common.hex(common.THEME.cta_champion, 90)
            or (loss and common.hex(common.THEME.cta_danger, 85) or common.hex("#E6F2FF", 130))
        stamp(backing, 106056, tint, x, y, 96, 96)
    end
end

function M.paint_win_count(front, x, y)
    if paint_cup_parts(front, "WinIcon", x, y, 0.45, true) then return end
    local mark = common.opt_child(front, "WinIcon")
    if mark then mark:SetAnchoredPosition(x, y); mark:SetSizeDelta(24, 24) end
end

-- The topper is drawn by the same independent 44-layer holder that paints a
-- shop inspector. Opening standings dismisses the inspector. Its ordinary
-- portrait is rebuilt by the shared renderer on the next real inspection.
local rank_layouts = {}
local current_rank
local function cup_layers(inline, count)
    local key = (inline and 10 or 0) + count
    if rank_layouts[key] then return rank_layouts[key] end
    local layers = {}
    for row = 1, count do
        local y = inline and 193 - (row - 1) * 55 or common.COORDS.standings_row_y[row]
        if not inline then
            -- Keep the gold silhouette distinct on orange, blue and eliminated seats.
            layers[#layers + 1] = {100002, 0, y - 1, 31, 26, 20, 38, 54}
        end
        layers[#layers + 1] = {100006, 0, y + 2, 24, 11, 199, 125, 0}
        -- The narrow mobile cup uses a tapered bowl and a separate foot.
        layers[#layers + 1] = {100003, 0, y, 18, 13, 239, 163, 18, 180}
    end
    rank_layouts[key] = layers
    return layers
end

function M.rank_cup_foot(node, opts, x, y)
    if not node or not opts.local_room or not opts.visible then return end
    common.set_plate_image(node, 100003, common.hex("#C77D00"))
    node:SetAnchoredPosition(x, y - 7)
    node:SetSizeDelta(12, 7)
end

function M.paint_rank_cups(stage, pool, vm, expanded)
    local overlay = common.get_overlay_stage(stage)
    local table_node = common.opt_child(overlay, "StandingsTable")
    local rows = expanded and vm.standings or vm.settlement and vm.settlement.standings
    local room = vm.hud and vm.hud.mode == "solo_room"
    if room and rows and not vm.team_name_picker and common.is_displayed(table_node) then
        local layers = cup_layers(not expanded, math.min(8, #rows))
        local holder = common.opt_child(overlay, "ShopDetail")
        pool.render_subject(holder, "standings-cups", nil, {x = expanded and 111 or -380, y = 0, scale = 1, layers = layers})
        current_rank = layers
    elseif current_rank then
        local slot = pool.renderer.get_slot("ShopSubject")
        if slot and slot.layers_ref == current_rank then pool.renderer.clear_slot("ShopSubject") end
        current_rank = nil
    end
end

return M
