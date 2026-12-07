local common = require("turtle_ui_common")
local M = {}

-- Rectangles on the shopping row are in the logical 1280×720 stage.
local function nearest_open_x(source, half, obstacles)
    local low, high = -638 + half, 638 - half
    local candidates = {math.min(high, math.max(low, source)), low, high}
    for _, obstacle in ipairs(obstacles) do
        candidates[#candidates + 1] = obstacle[1] - half
        candidates[#candidates + 1] = obstacle[2] + half
    end
    local best, distance
    for _, center in ipairs(candidates) do
        local clear = center >= low and center <= high
        for _, obstacle in ipairs(obstacles) do
            if center + half > obstacle[1] and center - half < obstacle[2] then clear = false end
        end
        local dx = math.abs(center - source)
        if clear and (not distance or dx < distance) then best, distance = center, dx end
    end
    return best, distance
end

local function shelf_bottom(pager, x, half)
    local c = common.COORDS
    if pager and x + half > 396 and x - half < 512 then return -8 end
    return c.shop_shelf_y + c.shop_offer_hit_h / 2 + 8
end

function M.shelf_anchor(source, slots, height, body_h, preview_h, pager)
    local c = common.COORDS
    local half = c.shop_tooltip_solo.w / 2 + 3
    local obstacles = {}
    for i, center in ipairs(c.shop_team_x) do
        local unit = slots and slots[i]
        if unit and not unit.empty then
            local edge = c.shop_team_hit_w / 2 + 4
            obstacles[#obstacles + 1] = {center - edge, center + edge}
        end
    end
    if shelf_bottom(pager, c.shop_reward_x, half) + height + 6 > 83 then obstacles[#obstacles + 1] = {231, 332} end
    local x, distance = nearest_open_x(source, half, obstacles)
    if x and distance <= half + c.shop_offer_hit_w / 2 then
        return x, shelf_bottom(pager, x, half) + 3 + height / 2, height
    end

    -- With occupied allies directly above, stay over the same shelf lane in the open sky.
    -- Long related effects use the adjacent column so neither row nor the HUD is covered.
    local columns = height + 6 > 146
    if columns then
        height = math.max(body_h + 66, preview_h + 42)
        half = c.shop_tooltip_solo.w + 3
    end
    x = math.min(230 - half, math.max(-638 + half, source))
    local bottom = c.shop_team_y + c.shop_team_hit_h / 2 + 2
    local inline_tier = bottom + height + 6 > 286
    if inline_tier then height = math.max(body_h + 44, columns and preview_h + 42 or 0) end
    return x, bottom + 3 + height / 2, height, columns, inline_tier
end

function M.rows(line, columns)
    -- Count UTF-8 leading bytes. Restricted Lua hosts may omit the utf8 library.
    local width = 0
    for i = 1, #line do
        local byte = line:byte(i)
        if byte < 128 then width = width + 0.52
        elseif byte >= 192 then width = width + 1 end
    end
    return math.max(1, math.ceil(width / columns))
end

function M.measure(lines, preview)
    local rows = 0
    for _, line in ipairs(lines) do rows = rows + M.rows(line, 18.2) end
    local body_h = math.max(28, rows * 21 + 7)
    local desc_h = 48
    if preview then
        -- The 210-wide related-effect field holds about 14 full-width characters per line.
        desc_h = math.max(48, M.rows(common.normalize_stat_text(preview.desc or ""), 14) * 19 + 10)
    end
    return body_h, desc_h, 66 + body_h + (preview and 28 + desc_h or 0)
end

return M
