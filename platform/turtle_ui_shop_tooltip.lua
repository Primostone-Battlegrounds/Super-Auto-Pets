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

function M.shelf_anchor(source, slots, height, body_h, preview_h)
    local c = common.COORDS
    local half = c.shop_tooltip_solo.w / 2 + 3
    local bottom = c.shop_shelf_y + c.shop_offer_hit_h / 2 + 8
    local obstacles = {}
    for i, center in ipairs(c.shop_team_x) do
        local unit = slots and slots[i]
        if unit and not unit.empty then
            local edge = c.shop_team_hit_w / 2 + 4
            obstacles[#obstacles + 1] = {center - edge, center + edge}
        end
    end
    if bottom + height + 6 > 83 then obstacles[#obstacles + 1] = {231, 332} end
    local x, distance = nearest_open_x(source, half, obstacles)
    if x and distance <= half + c.shop_offer_hit_w / 2 then
        return x, bottom + 3 + height / 2, height
    end

    -- With occupied allies directly above, stay over the same shelf lane in the open sky.
    -- Long related effects use the adjacent column so neither row nor the HUD is covered.
    local columns = height + 6 > 146
    if columns then
        height = math.max(body_h + 66, preview_h + 42)
        half = c.shop_tooltip_solo.w + 3
    end
    x = math.min(230 - half, math.max(-638 + half, source))
    return x, c.shop_team_y + c.shop_team_hit_h / 2 + 11 + height / 2, height, columns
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

function M.lines(tip, has_preview)
    local is_food = tip.kind == "food"
    local trigger = tip.trigger_label or ""
    local lines = {}
    local raw_desc = (tip.desc and tip.desc[tip.level or 1]) or tip.desc_lv1 or tip.active_desc or ""
    raw_desc = common.normalize_stat_text(raw_desc)
    if not is_food and trigger ~= "" then
        local stripped = common.strip_leading_trigger(raw_desc, trigger)
        lines[#lines + 1] = trigger .. " → " .. stripped
    elseif raw_desc ~= "" then
        lines[#lines + 1] = raw_desc
    end
    if tip.live_preview and tip.live_preview ~= "" then
        lines[#lines + 1] = common.normalize_stat_text(tip.live_preview)
    end
    if tip.trigger_exhausted then
        lines[#lines + 1] = "本回合触发次数已用完"
    elseif tip.triggers_remaining and tip.triggers_used and tip.triggers_used > 0 then
        lines[#lines + 1] = string.format("本回合剩余触发：%d/%d",
            tip.triggers_remaining, tip.trigger_limit)
    end
    local perk = tip.perk
    local perk_in_preview = has_preview and tip.preview and tip.preview.kind == "perk" and perk and tip.preview.id == perk.id
    if perk and perk.desc and perk.desc ~= "" and not perk_in_preview then
        lines[#lines + 1] = "装备：" .. (perk.name or "") .. " · " .. common.normalize_stat_text(perk.desc)
    elseif not has_preview and tip.keyword_hint and tip.keyword_hint ~= "" then
        lines[#lines + 1] = common.normalize_stat_text(tip.keyword_hint)
    end
    return lines
end

return M
