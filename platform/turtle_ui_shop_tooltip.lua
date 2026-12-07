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
    -- The gold level digit protrudes 12px above the formation hit rectangles.
    local bottom = c.shop_team_y + c.shop_team_hit_h / 2 + 14
    local inline_tier = bottom + height + 6 > 291
    if inline_tier then height = math.max(body_h + 42, columns and preview_h + 42 or 0) end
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


function M.anchor(standard, shop_vm, food_offset, height, coach, body_h, preview_h)
    if shop_vm.held then
        -- The original keeps the lifted pet's card beside the legal formation targets.
        -- The outer right bay clears all five arrows and leaves the moving portrait unobstructed.
        if height + 6 <= 132 then
            local c = common.COORDS
            local left = c.shop_team_x[1] + c.shop_team_hit_w / 2 + 8
            if shop_vm.food_x then left = math.min(332, math.max(left, shop_vm.food_x + 12)) end
            return left + c.shop_tooltip_solo.w / 2 + 3, 80 - 3 - height / 2, height
        end
        local top = coach and coach.active and coach.can_skip and 224 or 284
        return 485, math.max(-18 + height / 2 + 3, math.min(86, top - height / 2 - 3)), height
    end
    return standard(shop_vm, food_offset, height, coach, body_h, preview_h)
end

local function render_tier(tval, tip, t_txt, battle_tip, top, main_x, inline_tier, C)
    local show_lv = tip.kind ~= "food" and tip.level ~= nil and (tip.kind == "team" or battle_tip ~= nil)
    local tier_label = show_lv and (t_txt .. " Lv" .. tostring(tip.level)) or t_txt
    common.set_ui_text(tval, tier_label, "value")
    tval:SetAnchoredPosition(main_x - (inline_tier and 77 or 0), top - (inline_tier and 19 or 48))
    local width = show_lv and 84 or 48
    if inline_tier then width = 36 end
    if tval.SetSizeDelta then tval:SetSizeDelta(width, 24) end
    tval.bgColor = C.tip_tier_bg
    pcall(function() tval.fontColor = C.tip_body end)
    common.set_img_vis(tval, true)
end

function M.render_heading(hdr, tval, tip, t_txt, battle_tip, has_price, top, main_x, inline_tier, C)
    common.set_ui_text(hdr, tip.name or "")
    pcall(function() hdr.fontColor = C.tip_title end)
    hdr:SetAnchoredPosition(main_x + (inline_tier and 11 or has_price and -4 or 0), top - 19)
    if hdr.SetSizeDelta then hdr:SetSizeDelta(inline_tier and 136 or has_price and 168 or 196, 32) end
    common.set_img_vis(hdr, true)
    if tval then render_tier(tval, tip, t_txt, battle_tip, top, main_x, inline_tier, C) end
end

local function append_live(lines, tip)
    if tip.live_preview and tip.live_preview ~= "" then
        lines[#lines + 1] = common.normalize_stat_text(tip.live_preview)
    end
    if tip.trigger_exhausted then
        lines[#lines + 1] = "本回合触发次数已用完"
    elseif tip.triggers_remaining and tip.triggers_used and tip.triggers_used > 0 then
        lines[#lines + 1] = string.format("本回合剩余触发：%d/%d",
            tip.triggers_remaining, tip.trigger_limit)
    end
end

local function append_perk(lines, tip, has_preview)
    local perk = tip.perk
    local perk_in_preview = has_preview and tip.preview and tip.preview.kind == "perk" and perk and tip.preview.id == perk.id
    if perk and perk.desc and perk.desc ~= "" and not perk_in_preview then
        lines[#lines + 1] = "装备：" .. (perk.name or "") .. " · " .. common.normalize_stat_text(perk.desc)
    elseif not has_preview and tip.keyword_hint and tip.keyword_hint ~= "" then
        lines[#lines + 1] = common.normalize_stat_text(tip.keyword_hint)
    end
end

function M.header_portrait(pool, tip, tc, top, held)
    if not (held or tip.automatic) or tip.preview or not pool or not pool.render_preview then return end
    local x = tip.automatic and -tc.subject_x or tc.subject_x
    pool.render_preview(tip.art_id, tip.art_kind, {x = x, y = top - tc.subject_from_top, scale = 0.88, mirrored = tip.automatic})
end

function M.focus_battle(tip, automatic)
    if not tip then return end
    tip.cost, tip.sell_value, tip.hints = nil, nil, nil
    if not automatic then return end
    -- The automatic event shows the casting animal and its ability at the recorded level.
    tip.automatic, tip.attack, tip.health, tip.keyword_hint = true, nil, nil, nil
    tip.preview, tip.perk, tip.live_preview = nil, nil, nil
    tip.trigger_exhausted, tip.triggers_remaining = nil, nil
end

function M.text(tip, has_preview)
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
    append_live(lines, tip)
    append_perk(lines, tip, has_preview)
    return lines
end

return M
