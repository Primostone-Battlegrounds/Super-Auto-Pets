local common = require("turtle_ui_common")
local M = {}

local viewport = require("turtle_ui_viewport")
local SAFE_MARGIN, GAP, RIM = 8, 4, 3

local function bounds(node)
    if not node or not node.GetAnchoredPosition or not node.GetSizeDelta then return end
    local x, y = node:GetAnchoredPosition()
    local w, h = node:GetSizeDelta()
    return x - w / 2, x + w / 2, y - h / 2, y + h / 2
end

local function action_top(c)
    local function top(rect) return rect.y + rect.h / 2 end
    return math.max(top(c.shop_reroll), top(c.shop_battle), top(c.shop_ctx_single),
        top(c.shop_ctx_left), top(c.shop_ctx_right))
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


function M.anchor(stage, target, mode, food_offset, height, body_h, preview_h, has_preview)
    if not target then return end
    local c = common.COORDS
    local half_w, half_h = viewport.half_size()
    local left, right = -half_w + SAFE_MARGIN, half_w - SAFE_MARGIN
    local _, _, hud_bottom = bounds(common.opt_child(stage, "TopHud"))
    local top_limit = math.min(half_h - SAFE_MARGIN, hud_bottom or half_h)
    local bottom_limit = math.max(-half_h + SAFE_MARGIN, action_top(c) + GAP)
    local toast = c.shop_toast
    -- Include the moving rim so fallback cards can stay readable while feedback animates.
    local toast_half_w = toast.split_width / 2 + toast.rim_inset + SAFE_MARGIN
    local toast_top = toast.y + toast.inner_height / 2 + toast.rim_inset + toast.max_lift

    local kind, index = target.kind, target.index
    local team = kind == "team"
    local xs = team and c.shop_team_x or kind == "food" and c.shop_food_x or c.shop_offer_x
    if kind == "food" then index = index - food_offset end
    local source_x = kind == "reward" and c.shop_reward_x or xs[index]
    if not source_x then return end

    local dock = mode == "dock"
    local w = c.shop_tooltip_solo.w
    local team_top = c.shop_team_y + c.shop_team_hit_h / 2
    local slot = common.opt_child(common.opt_child(stage, "TeamFront"), "Team" .. (team and index or 1))
    local _, _, _, level_top = bounds(common.opt_child(slot, "LvPill"))
    if level_top then team_top = math.max(team_top, c.shop_team_y + level_top) end
    local near_bottom = (team and team_top or c.shop_shelf_y + c.shop_offer_hit_h / 2) + GAP
    local team_bottom = c.shop_team_y - c.shop_team_hit_h / 2
    if dock then
        local team_right = math.max(table.unpack(c.shop_team_x)) + c.shop_team_hit_w / 2
        -- Reserve the inner edge of the bay for the aiming arc as it approaches the team.
        left = math.max(left, team_right + GAP, c.shop_food_x[1] + GAP)
        source_x = (left + right) / 2
        top_limit = math.min(top_limit, team_top)
    end

    local front = common.opt_child(stage, "ShopFront")
    local pager = common.opt_child(front, "BtnFoodNextHit")
    local pager_left, pager_right, _, pager_top
    if not team and not dock and pager and pager.active and pager.visible then
        pager_left, pager_right, _, pager_top = bounds(pager)
    end
    local main_center = math.max(left + w / 2 + RIM, math.min(right - w / 2 - RIM, source_x))
    local function place(h, inline_tier, preview_side, below_gap)
        local x = main_center + preview_side * w / 2
        local half = w / 2 + math.abs(preview_side) * w / 2 + RIM
        if x - half < left or x + half > right then return end
        local floor = bottom_limit
        if x - half < toast_half_w and x + half > -toast_half_w then
            floor = math.max(floor, toast_top + (below_gap or GAP))
        end
        local card_h = h + RIM * 2
        if dock and top_limit - card_h >= floor then
            return x, top_limit - card_h / 2, h, preview_side ~= 0, inline_tier, main_center - x
        end
        local lower = math.max(near_bottom, floor)
        if pager_left and x + half > pager_left and x - half < pager_right then
            lower = math.max(lower, pager_top + GAP)
        end
        if not dock and lower + card_h <= top_limit then
            return x, lower + card_h / 2, h, preview_side ~= 0, inline_tier, main_center - x
        end
        if below_gap and team_bottom - below_gap - card_h >= floor then
            return x, team_bottom - below_gap - card_h / 2, h, preview_side ~= 0, inline_tier, main_center - x
        end
    end

    local compact = 44 + body_h + (has_preview and 28 + preview_h or 0)
    local parallel = math.max(44 + body_h, 42 + preview_h)
    local function fit(below_gap)
        local x, y, h, columns, inline_tier, main_x = place(height, false, 0, below_gap)
        if not x then x, y, h, columns, inline_tier, main_x = place(compact, true, 0, below_gap) end
        if not x and has_preview then
            x, y, h, columns, inline_tier, main_x = place(parallel, true, 1, below_gap)
            if not x then x, y, h, columns, inline_tier, main_x = place(parallel, true, -1, below_gap) end
        end
        return x, y, h, columns, inline_tier, main_x
    end
    local x, y, h, columns, inline_tier, main_x = fit()
    if not x and team and not dock then
        x, y, h, columns, inline_tier, main_x = fit(GAP)
        if not x then
            -- Keep the tallest paired previews aligned with their slot in the remaining clear space.
            return fit(0)
        end
    end
    return x, y, h, columns, inline_tier, main_x
end

local function render_tier(tval, tip, t_txt, battle_tip, top, main_x, inline_tier, C)
    local show_lv = tip.kind ~= "food" and tip.level ~= nil and (tip.kind == "team" or battle_tip ~= nil)
    local tier_label = show_lv and (t_txt .. " Lv" .. tostring(tip.level)) or t_txt
    common.set_ui_text(tval, tier_label, "value")
    tval:SetAnchoredPosition(main_x - (inline_tier and 58 or 0), top - (inline_tier and 19 or 48))
    local width = show_lv and 84 or 48
    if inline_tier then width = 60 end
    if tval.SetSizeDelta then tval:SetSizeDelta(width, 24) end
    tval.bgColor = C.tip_tier_bg
    pcall(function() tval.fontColor = C.tip_body end)
    common.set_img_vis(tval, true)
end

function M.render_heading(hdr, tval, tip, t_txt, battle_tip, has_price, top, main_x, inline_tier, C)
    common.set_ui_text(hdr, tip.name or "")
    pcall(function() hdr.fontColor = C.tip_title end)
    hdr:SetAnchoredPosition(main_x + (inline_tier and 25 or has_price and -4 or 0), top - 19)
    if hdr.SetSizeDelta then hdr:SetSizeDelta(inline_tier and 102 or has_price and 168 or 196, 32) end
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

function M.header_portrait(pool, tip, tc, top, main_x, held)
    if not (held or tip.automatic) or tip.preview or not pool or not pool.render_preview then return end
    local x = main_x + (tip.automatic and -tc.subject_x or tc.subject_x)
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
