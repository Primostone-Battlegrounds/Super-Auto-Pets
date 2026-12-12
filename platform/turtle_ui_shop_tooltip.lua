local common = require("turtle_ui_common")
local M = {}

local viewport = require("turtle_ui_viewport")
local SAFE_MARGIN, GAP, RIM = 8, 4, 3
-- Conservative budgets calibrated against official Unity client (~17.0 CJK @ 280px/16px,
-- ~21-22px line height, space-priority word wrap) so every explicit line fits with >=1 CJK margin.
local BODY_COLS, BODY_LINE_H, BODY_PAD, BODY_MIN_H = 15.8, 23, 10, 33
local PREVIEW_COLS, PREVIEW_LINE_H, PREVIEW_PAD, PREVIEW_MIN_H = 12.5, 21, 10, 48
local ASCII_W, SPACE_W, MAX_WRAP_CACHE = 0.60, 0.40, 256
local NO_START = {
    ["，"] = true, ["。"] = true, ["、"] = true, ["："] = true, ["；"] = true,
    ["！"] = true, ["？"] = true, ["）"] = true, ["》"] = true, ["】"] = true,
    ["”"] = true, ["’"] = true, [")"] = true, ["·"] = true, ["→"] = true,
}
local NO_END = {["（"] = true, ["《"] = true, ["【"] = true, ["“"] = true, ["‘"] = true, ["("] = true}
local PREFIX_BIND = {["★"] = true, ["攻"] = true, ["命"] = true, ["×"] = true}
local wrap_cache, wrap_cache_size = {}, 0
local render_cache = setmetatable({}, {__mode = "k"})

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

local function is_atom_byte(b)
    if not b then return false end
    return (b >= 48 and b <= 57) or (b >= 65 and b <= 90) or (b >= 97 and b <= 122)
        or b == 43 or b == 45 or b == 47 or b == 37 or b == 46
end

local function is_stat_follow(b)
    return b ~= nil and ((b >= 48 and b <= 57) or b == 43 or b == 45)
end

local function utf8_step(s, i)
    local b = s:byte(i)
    if b < 128 then return i + 1, s:sub(i, i), b == 32 and SPACE_W or ASCII_W end
    local len = b < 224 and 2 or (b < 240 and 3 or 4)
    return i + len, s:sub(i, i + len - 1), 1.0
end

local function tokenize(line)
    local tokens, i, n = {}, 1, #line
    while i <= n do
        local b = line:byte(i)
        if b == 32 then
            tokens[#tokens + 1] = {t = " ", w = SPACE_W, sp = true}
            i = i + 1
        elseif is_atom_byte(b) then
            local j = i
            while j <= n and is_atom_byte(line:byte(j)) do j = j + 1 end
            tokens[#tokens + 1] = {t = line:sub(i, j - 1), w = (j - i) * ASCII_W}
            i = j
        else
            local ni, ch, w = utf8_step(line, i)
            if PREFIX_BIND[ch] and ni <= n and is_stat_follow(line:byte(ni)) then
                local j = ni
                while j <= n and is_atom_byte(line:byte(j)) do j = j + 1 end
                tokens[#tokens + 1] = {t = line:sub(i, j - 1), w = w + (j - ni) * ASCII_W}
                i = j
            else
                tokens[#tokens + 1] = {t = ch, w = w}
                i = ni
            end
        end
    end
    return tokens
end

local function flush_tokens(cur, out)
    while #cur > 0 and cur[#cur].sp do cur[#cur] = nil end
    local parts = {}
    for k = 1, #cur do parts[k] = cur[k].t end
    out[#out + 1] = table.concat(parts)
end

local function carry_tokens(cur, tok)
    local next_cur = {}
    if NO_START[tok.t] and #cur > 1 and not cur[#cur].sp then
        next_cur[#next_cur + 1] = table.remove(cur)
    end
    while #cur > 1 and NO_END[cur[#cur].t] do
        table.insert(next_cur, 1, table.remove(cur))
    end
    if not tok.sp then next_cur[#next_cur + 1] = tok end
    local w = 0
    for k = 1, #next_cur do w = w + next_cur[k].w end
    return next_cur, w
end

-- A final "命。" or "次。" is hard to read in isolation. Move whole tokens
-- across the last break only, keeping both explicit line count and width.
local function tail_break(cur, i, width)
    local left, right = cur[i - 1], cur[i]
    if right.sp or NO_START[right.t] or NO_END[left.t] then return false end
    if width >= 4.5 and (left.sp or NO_START[left.t]) then return true end
    return width >= 7 and i > 2 and not NO_START[cur[i - 2].t]
end

local function balance_tail(cur, tokens, k, max_cols)
    if #tokens - k > 7 then return end
    local width = 0
    for i = k, #tokens do width = width + tokens[i].w end
    if width > 3 then return end
    for i = #cur, 2, -1 do
        local tok = cur[i]
        width = width + tok.w
        if width > max_cols then return end
        if tail_break(cur, i, width) then
            local tail = {}
            for j = i, #cur do tail[#tail + 1], cur[j] = cur[j], nil end
            for j = k, #tokens do tail[#tail + 1] = tokens[j] end
            return tail
        end
    end
end

-- Keep the final effect together. Since the group ends the sentence and fits
-- one row, moving it to the next row never increases the card height.
local function bind_final_stat(tokens, max_cols)
    local n = #tokens
    if n < 4 or tokens[n].t ~= "。" then return end
    local first = n - (tokens[n - 2].sp and 3 or 4)
    if first < 1 or not tokens[first + 1].sp then return end
    local text, width = "", 0
    for i = first, n do
        text, width = text .. tokens[i].t, width + tokens[i].w
    end
    if width > max_cols then return end
    if text:match("^攻[+-]%d+ 命[+-]%d+。$") or text:match("^[+-]%d+ 生命。$")
        or text:match("^[+-]%d+ 攻击。$") or text:match("^[+-]%d+ 经验。$") then
        tokens[first] = {t = text, w = width}
        for i = first + 1, n do tokens[i] = nil end
    end
end

local function wrap_single(line, max_cols)
    local tokens, out, cur, cur_w = tokenize(line), {}, {}, 0
    bind_final_stat(tokens, max_cols)
    for k = 1, #tokens do
        local tok = tokens[k]
        if #cur == 0 and tok.sp then
            -- Skip leading spaces on wrapped continuation lines.
        elseif #cur == 0 or cur_w + tok.w <= max_cols + 1e-6 then
            cur[#cur + 1] = tok
            cur_w = cur_w + tok.w
        else
            local tail = balance_tail(cur, tokens, k, max_cols)
            if tail then
                flush_tokens(cur, out)
                flush_tokens(tail, out)
                return out
            end
            local next_cur, next_w = carry_tokens(cur, tok)
            flush_tokens(cur, out)
            cur, cur_w = next_cur, next_w
        end
    end
    if #cur > 0 or #out == 0 then flush_tokens(cur, out) end
    return out
end

function M.wrap_text(text, max_cols)
    local src = tostring(text or "")
    local cols = max_cols or BODY_COLS
    local key = tostring(cols) .. "\0" .. src
    local cached = wrap_cache[key]
    if cached then return cached[1], cached[2] end
    local out, start = {}, 1
    while true do
        local nl = src:find("\n", start, true)
        local seg = nl and src:sub(start, nl - 1) or src:sub(start)
        for _, row in ipairs(wrap_single(seg, cols)) do out[#out + 1] = row end
        if not nl then break end
        start = nl + 1
    end
    local wrapped, count = table.concat(out, "\n"), #out
    if wrap_cache_size >= MAX_WRAP_CACHE then wrap_cache, wrap_cache_size = {}, 0 end
    wrap_cache[key] = {wrapped, count}
    wrap_cache_size = wrap_cache_size + 1
    return wrapped, count
end

function M.rows(line, columns)
    local _, count = M.wrap_text(line, columns or BODY_COLS)
    return math.max(1, count)
end

local function wrap_body(lines)
    -- Most food tips are one paragraph, even when wrapped over several rows.
    if #lines == 1 then return M.wrap_text(lines[1], BODY_COLS) end
    local rows, wrapped_lines = 0, {}
    for i, line in ipairs(lines) do
        local wrapped, count = M.wrap_text(line, BODY_COLS)
        wrapped_lines[i] = wrapped
        rows = rows + count
    end
    return table.concat(wrapped_lines, "\n"), rows
end

function M.measure(lines, preview)
    local body_text, rows = wrap_body(lines)
    local body_h = math.max(BODY_MIN_H, rows * BODY_LINE_H + BODY_PAD)
    local desc_h, preview_text = PREVIEW_MIN_H, nil
    if preview then
        local normalized = common.normalize_stat_text(preview.desc or "")
        local prows
        preview_text, prows = M.wrap_text(normalized, PREVIEW_COLS)
        desc_h = math.max(PREVIEW_MIN_H, prows * PREVIEW_LINE_H + PREVIEW_PAD)
    end
    return body_h, desc_h, 66 + body_h + (preview and 28 + desc_h or 0),
        body_text, preview_text
end

function M.battle_anchor(battle_x, height)
    local _, half_h = viewport.half_size()
    local x = math.max(-466, math.min(466, battle_x or 0))
    local max_y = 252 - height / 2
    local min_y = -half_h + SAFE_MARGIN + RIM + height / 2
    local y = math.min(max_y, math.max(10 + height / 2, 136))
    return x, math.max(min_y, math.min(max_y, y))
end

function M.apply_preview_desc(tip_box, preview_text)
    if not preview_text then return end
    local ds = common.opt_child(tip_box, "PreviewDesc")
    if ds then ds.text = preview_text end
end

function M.invalidate(tip_box)
    if tip_box then render_cache[tip_box] = nil end
end

local function slot_state(pool, name)
    local get_slot = pool and pool.renderer and pool.renderer.get_slot
    local slot = get_slot and get_slot(name)
    if not slot then return nil end
    return table.concat({
        tostring(slot.holder), tostring(slot.species_key), tostring(slot.cur_vis),
        tostring(slot.base_x), tostring(slot.base_y), tostring(slot.mirrored),
    }, "|")
end

local function slots_unchanged(prev, pool)
    if prev.preview_state ~= slot_state(pool, "TooltipPreview") then return false end
    return not prev.owns_subject or prev.subject_state == slot_state(pool, "ShopSubject")
end

function M.render_key(pool, tip, x, y, width, height, body_text, preview_text, main_x, inline_tier, preview_x, is_battle)
    if not tip or not x then return nil end
    local p = tip.preview
    local pkey = p and table.concat({
        tostring(p.kind), tostring(p.id), tostring(p.art_id), tostring(p.art_kind),
        tostring(p.name), tostring(p.attack), tostring(p.health), tostring(p.count),
        tostring(p.perk_id), tostring(p.emblem_id), tostring(preview_text),
    }, "|") or "-"
    return {
        pool = pool,
        owns_subject = not tip.show_held_portrait or p ~= nil,
        sig = table.concat({
            tostring(x), tostring(y), tostring(width), tostring(height),
            tostring(main_x), tostring(inline_tier == true), tostring(preview_x), tostring(is_battle == true),
            tostring(tip.name), tostring(tip.kind), tostring(tip.tier), tostring(tip.level),
            tostring(tip.entry_kind), tostring(tip.generated), tostring(tip.rare), tostring(tip.frozen == true),
            tostring(tip.cost), tostring(tip.sell_value), tostring(tip.attack), tostring(tip.health),
            tostring(tip.art_id), tostring(tip.art_kind), tostring(tip.show_held_portrait),
            tostring(tip.automatic), tostring(body_text), pkey,
        }, "\31"),
    }
end

function M.is_cached(tip_box, key, body_text)
    local prev = key and tip_box and render_cache[tip_box]
    if not prev or prev.sig ~= key.sig or prev.pool ~= key.pool or not tip_box.visible then return false end
    if not slots_unchanged(prev, key.pool) then return false end
    local body = common.opt_child(tip_box, "Body")
    local paper = common.opt_child(tip_box, "Paper")
    return body ~= nil and body.visible and body.text == body_text and (not paper or paper.visible)
end

function M.mark_cached(tip_box, key)
    if not tip_box then return end
    if key then
        key.preview_state = slot_state(key.pool, "TooltipPreview")
        key.subject_state = key.owns_subject and slot_state(key.pool, "ShopSubject") or nil
    end
    render_cache[tip_box] = key
end

function M.render_petpedia_preview(tip_box, pool, preview, bg_color, name_color, desc_color)
    M.invalidate(tip_box)
    local wrapped, prows = M.wrap_text(common.normalize_stat_text(preview.desc or ""), PREVIEW_COLS)
    local desc_h = math.max(60, prows * PREVIEW_LINE_H + PREVIEW_PAD)
    local card_h = math.max(94, 34 + desc_h)
    local card_y = 299 - card_h / 2
    tip_box:SetAnchoredPosition(344, card_y)
    if tip_box.SetSizeDelta then tip_box:SetSizeDelta(324, card_h) end
    local shown = common.render_tooltip_preview(tip_box, pool, preview, {
        y = 0, width = 324, height = card_h,
        bg_plate = common.ICON_ID.rounded_plate, bg_color = bg_color,
        name_color = name_color, desc_color = desc_color,
        scale_mul = 0.72, portrait_dy = 4, stat_dy = 22,
    })
    local nm, ds = common.opt_child(tip_box, "PreviewName"), common.opt_child(tip_box, "PreviewDesc")
    if nm then
        nm:SetAnchoredPosition(48, card_h / 2 - 16)
        if nm.SetSizeDelta then nm:SetSizeDelta(212, 26) end
    end
    if ds then
        ds:SetAnchoredPosition(48, card_h / 2 - 30 - desc_h / 2)
        if ds.SetSizeDelta then ds:SetSizeDelta(212, desc_h) end
        ds.text = wrapped
    end
    return shown
end

local function place_side(left, right, top_limit, bottom_limit, team_right, toast_half_w, toast_top, w, heights, center_y)
    local half = w / 2 + RIM
    local side_left = math.max(left, team_right + GAP, toast_half_w + 1)
    local floor = bottom_limit
    if side_left + half * 2 > right then
        side_left = math.max(left, team_right + GAP)
        floor = math.max(bottom_limit, toast_top + 1)
    end
    if side_left + half * 2 > right then return end
    local x = math.max(side_left + half, math.min(right - half, (side_left + right) / 2))
    for _, spec in ipairs(heights) do
        local h, inline_tier = spec[1], spec[2]
        local card_h = h + RIM * 2
        if top_limit - floor >= card_h then
            local y = math.max(floor + card_h / 2, math.min(top_limit - card_h / 2, center_y))
            return x, y, h, false, inline_tier, 0
        end
    end
end

local function pager_bounds(stage, team, dock)
    if team or dock then return end
    local pager = common.opt_child(common.opt_child(stage, "ShopFront"), "BtnFoodNextHit")
    if pager and pager.active and pager.visible then return bounds(pager) end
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
    local team_right = math.max(table.unpack(c.shop_team_x)) + c.shop_team_hit_w / 2
    local slot = common.opt_child(common.opt_child(stage, "TeamFront"), "Team" .. (team and index or 1))
    local _, _, _, level_top = bounds(common.opt_child(slot, "LvPill"))
    if level_top then team_top = math.max(team_top, c.shop_team_y + level_top) end
    local near_bottom = (team and team_top or c.shop_shelf_y + c.shop_offer_hit_h / 2) + GAP
    local team_bottom = c.shop_team_y - c.shop_team_hit_h / 2
    local dock_top = top_limit
    if dock then
        -- Reserve the inner edge of the bay for the aiming arc as it approaches the team.
        left = math.max(left, team_right + GAP, c.shop_food_x[1] + GAP)
        source_x = (left + right) / 2
        top_limit = math.min(top_limit, team_top)
    end

    local pager_left, pager_right, _, pager_top = pager_bounds(stage, team, dock)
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
        if not x then x, y, h, columns, inline_tier, main_x = fit(1) end
    end
    if not x then
        return place_side(left, right, dock_top, bottom_limit, team_right, toast_half_w, toast_top, w,
            {{height, false}, {compact, true}}, c.shop_team_y)
    end
    return x, y, h, columns, inline_tier, main_x
end

local function render_tier(tval, tip, t_txt, battle_tip, top, main_x, inline_tier, C)
    local show_lv = tip.kind ~= "food" and tip.level ~= nil and (tip.kind == "team" or battle_tip ~= nil)
    local tier_label = show_lv and (t_txt .. " Lv" .. tostring(tip.level)) or t_txt
    local frozen = tip.frozen == true and not battle_tip and tip.kind ~= "team"
    if frozen then tier_label = tier_label .. " 冻结" end
    common.set_ui_text(tval, tier_label, "value")
    tval:SetAnchoredPosition(main_x - (inline_tier and 58 or 0), top - (inline_tier and 19 or 48))
    local width = show_lv and 84 or frozen and 72 or 48
    if inline_tier then width = 60 end
    if tval.SetSizeDelta then tval:SetSizeDelta(width, 22) end
    tval.bgColor = frozen and C.pap_f or C.tip_tier_bg
    pcall(function() tval.fontColor = C.tip_body end)
    common.set_img_vis(tval, true)
end

function M.render_heading(hdr, tval, tip, t_txt, battle_tip, has_price, top, main_x, inline_tier, C)
    common.set_ui_text(hdr, tip.name or "")
    pcall(function() hdr.fontColor = C.tip_title end)
    hdr:SetAnchoredPosition(main_x + (inline_tier and 25 or has_price and -4 or 0), top - 20)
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
