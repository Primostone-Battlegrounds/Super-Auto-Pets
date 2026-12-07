-- Round portraits come from the final battle board. The preserved formation is
-- displayed separately at the end of the run, even if it lost its last battle.
local common = require("turtle_ui_common")
local M = {}

function M.paint_survivors(pool, settlement, center)
    local enemy = settlement.outcome == "loss"
    local team = enemy and settlement.enemy_surviving_team or nil
    if settlement.outcome == "win" then team = settlement.surviving_team end
    if not team or settlement.bye then return end
    local count = math.min(5, #team)
    for i = 1, count do
        local unit = team[i]
        if unit and not unit.empty then
            local x = ((count + 1) / 2 - i) * 86
            pool.place("win_" .. i, unit.art_id or unit.id, unit.art_kind or "pet",
                center + (enemy and -x or x), -69, {scale = 1.20, mirrored = enemy})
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
function M.paint_cup(front, favored, settlement, x, y)
    if not common.opt_child(front, "VictoryCup") then return false end
    local show = favored and not (settlement.ended and settlement.mode == "solo_room")
    for _, part in ipairs(CUP_PARTS) do
        local node = common.opt_child(front, "VictoryCup" .. part[1])
        common.set_img_vis(node, show)
        if node and show then
            node:SetAnchoredPosition(x, y + part[2])
            node:SetSizeDelta(part[3], part[4])
        end
    end
    return show
end

return M
