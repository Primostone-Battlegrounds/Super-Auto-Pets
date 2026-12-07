-- Shop view renderer, click/drag interaction controller, 3-step novice coach highlights,
-- near-object compact Tooltip, cardless stone stepping pads & native shop micro-animation driver.
local common = require("turtle_ui_common")
local shop_juice = require("turtle_shop_juice")
-- BEGIN SOLO SINGLE ROOT
local petpedia = require("turtle_petpedia")
local shop_view = require("turtle_shop_viewmodel")
-- END SOLO SINGLE ROOT

local M = {}
local T = common.THEME
local opt, vis, ivis = common.opt_child, common.set_vis, common.set_img_vis

local C = {
    pad_n = common.hex(T.pad_stone),
    pad_legal = common.hex(T.pad_legal),
    pad_s = common.hex(T.pad_selected),
    pad_m = common.hex("#6FD65C"),
    pad_coach = common.hex(T.pad_coach),
    pad_coach_hi = common.hex(T.pad_coach_hi),
    pad_coach_static = common.hex("#FFC43D"),
    pap_f = common.hex(T.parchment_frozen),
    pap_r = common.hex(T.slot_reward),
    hud_light = common.hex(T.hud_badge_bg, 255),
    hud_pill = common.hex(T.hud_pill_fill, 255),
    hud_border = common.hex(T.hud_pill_border, 255),
    orange_btn = common.hex(T.orange_primary, 255),
    orange_flat = common.hex(T.orange_flat, 255),
    battle_ink = common.hex(T.battle_ink, 255),
    orange_ink = common.hex(T.orange_ink, 255),
    action_ink = common.hex(T.shop_action_ink),
    action_green = common.hex(T.parchment_green),
    action_blue = common.hex(T.action_blue, 255),
    action_blue_deep = common.hex("#207CB0", 255),
    battle_coach = common.hex(T.cta_battle_coach),
    action_red = common.hex(T.action_red, 255),
    action_gold = common.hex(T.action_gold, 255),
    lv_dark_bg = common.hex(T.lv_dark_bg, 210),
    lv_gold = common.hex(T.lv_gold),
    plate_hover = common.hex("#FFF2C8"),
    plate_dis = common.hex(T.shop_disabled_face),
    btn_parch = common.hex(T.secondary_cream),
    btn_dis_ink = common.hex(T.shop_disabled_ink),
    ink = common.hex(T.ink),
    cream = common.hex(T.cream),
    white = common.hex("#FFFFFF"),
    ice_cube_tint = common.hex("#9BE3FF", 185),
    ice_flake_tint = common.hex("#E5F8FF"),
    parch = common.hex(T.parchment),
    toast_bg = common.hex(T.parchment_gold, 240),
    toast_coach = common.hex("#FFE8A3", 246),
    clear_bg = common.rgba(0, 0, 0, 0),
    price_bg = common.hex("#FFE7AE", 245),
    price_coach = common.hex(T.price_coach, 252),
    aim_white_ret = common.hex("#FFFFFF", 215),
    aim_white_ret_sub = common.hex("#FFFFFF", 170),
    aim_white_dot = common.hex("#FFFFFF", 235),
    aim_black = common.hex("#1E1814", 255),
    tip_title = common.hex(T.tip_title_coral),
    tip_body = common.hex(T.tip_body_ink),
    tip_divider = common.hex(T.tip_divider),
    tip_tier_bg = common.hex(T.tip_tier_bg),
    tip_preview_name = common.hex(T.tip_preview_name),
    tip_preview_desc = common.hex(T.tip_preview_desc),
}

local STAT_NODES = {"AtkFace", "AtkVal", "HpRim", "HpFace", "HpVal"}
local HUD_SHOP_ONLY = {"GoldRim", "GoldIcon", "GoldVal", "LivesRim", "WinsRim", "WinsBg", "RoundRim", "RoundBg"}
local HUD_BADGES = {
    {"Gold", -570, 106}, {"Lives", -447, 120}, {"Wins", -317, 120}, {"Round", -190, 114},
}
local SHOP_STATS = common.COORDS.shop_stats
local SLOT_BADGE_GEOM = {
    {"AtkFace", -SHOP_STATS.x, SHOP_STATS.y, table.unpack(SHOP_STATS.face_size)},
    {"AtkVal", -SHOP_STATS.x, SHOP_STATS.y + 1, table.unpack(SHOP_STATS.value_size)},
    {"HpFace", SHOP_STATS.x, SHOP_STATS.y, table.unpack(SHOP_STATS.face_size)},
    {"HpVal", SHOP_STATS.x, SHOP_STATS.y + 1, table.unpack(SHOP_STATS.value_size)},
}

local sj = shop_juice.new()
local dirty_slots, ghost_placed = {}, {}
local last_stage, last_vm, last_food_offset = nil, nil, 0
local last_show_fb = false
local STARTING_TEXT = "正在开战…"
local pending_sound, toast_dirty, toast_base_x, toast_width = nil, false, 0, 560
local battle_coach_scaled = false

local function clamp(x, lo, hi) return x < lo and lo or (x > hi and hi or x) end

local function list_has(list, val)
    if type(list) ~= "table" then return false end
    for i = 1, #list do if list[i] == val then return true end end
    return false
end

local function show_slot_stats(slot, visible)
    for i = 1, #STAT_NODES do ivis(opt(slot, STAT_NODES[i]), visible) end
end
local function apply_badge_geom(card, geom)
    for j = 1, #geom do
        local g = geom[j]
        local n = opt(card, g[1])
        if n then
            n:SetAnchoredPosition(g[2], g[3])
            if g[4] then n:SetSizeDelta(g[4], g[5]) end
        end
    end
end
local function apply_pool_pose(pool, tag, pose)
    if not pool then return false end
    if type(pool.set_pose) == "function" then pool.set_pose(tag, pose); return true end
    if type(pool.pose) == "function" then
        if type(pool.get_key) == "function" and not pool.get_key(tag) then return false end
        pool.pose(tag, pose); return true
    end
    return false
end
local function reset_pool_tag(pool, tag, is_ghost)
    if not pool then return end
    local key = type(pool.get_key) == "function" and pool.get_key(tag) or nil
    if type(pool.get_key) == "function" and not key then return end
    if is_ghost then
        if type(pool.release) == "function" then pool.release(tag)
        elseif key and pool.renderer and type(pool.renderer.clear_slot) == "function" then pool.renderer.clear_slot(key)
        elseif type(pool.clear_slot) == "function" then pool.clear_slot(tag)
        else apply_pool_pose(pool, tag, {dx = 0, dy = 0, scaleX = 1, scaleY = 1, rotZ = 0, flash = 0, opacity = 1, visible = false}) end
        return
    end
    if type(pool.reset_pose) == "function" then pool.reset_pose(tag)
    elseif key and pool.renderer and type(pool.renderer.reset_pose) == "function" then pool.renderer.reset_pose(key)
    else apply_pool_pose(pool, tag, {dx = 0, dy = 0, scaleX = 1, scaleY = 1, rotZ = 0, flash = 0, opacity = 1, visible = true}) end
end

local function coach_food_needs_page(coach, food_offset)
    if not coach or not coach.active or coach.target_kind ~= "food" then return false end
    local idxs = coach.target_indices or {}
    if #idxs == 0 then return false end
    for i = 1, #idxs do
        local vis = idxs[i] - (food_offset or 0)
        if vis >= 1 and vis <= 2 then return false end
    end
    return true
end

local function coach_reduce_flash(vm)
    local s = vm and vm.settings
    return s ~= nil and (s.reduce_flash == true or (s.reduce_flash == nil and s.screen_shake == false))
end

local function is_coach_slot(coach, bucket, idx, food_offset)
    if not coach or not coach.active then return false end
    local tk = coach.target_kind
    if tk == "offer" then
        if bucket == "pet" then return list_has(coach.target_indices, idx) end
        if bucket == "reward" then return coach.target_reward == true end
    elseif tk == "team_empty" then
        if bucket == "team" then return list_has(coach.target_indices, idx) end
    elseif tk == "team_ally" then
        if bucket == "team" then return list_has(coach.target_indices, idx) end
    elseif tk == "food" or tk == "food_self" then
        if bucket == "food" then return list_has(coach.target_indices, (food_offset or 0) + idx) end
    end
    return false
end

local function rest_pad_style(vm, shop_vm, bucket, idx, food_offset, pulse_01)
    local coach = vm and vm.coach
    local is_coach = is_coach_slot(coach, bucket, idx, food_offset)
    local rf = coach_reduce_flash(vm)
    local item = nil
    if shop_vm then
        if bucket == "team" then item = shop_vm.team_slots and shop_vm.team_slots[idx]
        elseif bucket == "pet" then item = shop_vm.pets and shop_vm.pets[idx]
        elseif bucket == "food" then item = shop_vm.foods and shop_vm.foods[(food_offset or 0) + idx]
        elseif bucket == "reward" then item = shop_vm.rewards and shop_vm.rewards[1] end
    end
    local selected = item ~= nil and item.selected == true
    local frozen = item ~= nil and item.frozen == true

    if is_coach then
        local strong = true
        if coach.target_kind == "team_empty" and coach.target_indices and coach.target_indices[1] ~= idx then
            strong = false
        end
        if not strong then
            return C.pad_legal, 122, 24, true
        end
        if rf then
            return C.pad_coach_static, 130, 27, true
        end
        local p = pulse_01 or 0
        local col = p > 0.55 and C.pad_coach_hi or C.pad_coach
        return col, 128 + 8 * p, 26 + 4 * p, true
    end
    if selected then
        return C.pad_s, 124, 25, false
    end
    if frozen then
        return C.pap_f, 118, 23, false
    end
    if bucket == "reward" then
        return C.pap_r, 118, 23, false
    end
    return C.pad_n, 116, 22, false
end

local function pad_node_for(bases, bucket, idx)
    if not bases then return nil end
    if bucket == "team" then return bases:GetChild("TeamPad" .. tostring(idx))
    elseif bucket == "pet" then return bases:GetChild("OfferFrame" .. tostring(idx))
    elseif bucket == "food" then return bases:GetChild("FoodFrame" .. tostring(idx))
    elseif bucket == "reward" then return bases:GetChild("RewardFrame") end
    return nil
end

local function apply_slot_glow(stage, use_vm, shop_vm, bucket, idx, glow_color, glow_alpha)
    local bases = stage and stage:GetChild("UnitBases")
    local pad = pad_node_for(bases, bucket, idx)
    if not pad then return end
    local glowing = glow_color ~= nil and (glow_alpha or 0) > 0.02
    if glowing then
        pad.imageColor = common.hex(glow_color)
        pad:SetSizeDelta(116 + 16 * glow_alpha, 22 + 6 * glow_alpha)
    else
        local col, w, h = rest_pad_style(use_vm, shop_vm, bucket, idx, last_food_offset, 0)
        pad.imageColor = col
        pad:SetSizeDelta(w, h)
    end
end

local function room_syncing(vm)
    return vm and vm.hud and vm.hud.authority == "server" and vm.hud.disconnected == true
end

local function room_dock_status(vm, show_fb)
    if not vm or not vm.hud or vm.hud.authority ~= "server" then return nil end
    if room_syncing(vm) then return "连接已断开，等待重新同步…" end
    local fb = vm.last_feedback
    if show_fb and fb and fb.text and fb.text ~= ""
        and (fb.reason == "replay_mismatch" or fb.reason == "action_timeout") then
        return fb.text
    end
    if vm.battle_starting then return STARTING_TEXT end
end

local function resolve_dock_toast(vm, shop_vm, show_fb, food_offset)
    local is_server = vm and vm.hud and vm.hud.authority == "server"
    local fb = vm and vm.last_feedback or nil
    if is_server and fb and fb.reason == "disconnected" then fb = nil end
    local waiting = vm and vm.waiting_opponent == true
    local coach = vm and vm.coach or nil
    local coach_active = coach ~= nil and coach.active == true and coach.text and coach.text ~= ""
    local coach_text = coach_active and (coach_food_needs_page(coach, food_offset)
        and "引导 2/3：点「切换食物 ›」再喂食友军" or coach.text) or nil

    local status = room_dock_status(vm, show_fb)
    if status then return status, false end
    if waiting then
        return "已就绪，等待对手…", false
    end
    if show_fb and fb and fb.text and fb.text ~= "" then
        -- During active coach, errors ALWAYS explain what went wrong, while normal success immediately yields to next step!
        if not coach_active or fb.kind == "error" then
            return fb.text, false
        end
    end
    if coach_active then
        return coach_text, true
    end
    local novice_hint = shop_vm and shop_vm.team_size == 0 and vm and vm.hud and vm.hud.beginner_tip or nil
    if novice_hint and novice_hint ~= "" then return novice_hint, false end
    return "", false
end

local function set_toast_visual(sf, msg, is_coach, dx, lift, pop_color)
    local toast = sf and sf:GetChild("ToastBar")
    if not toast then return end
    local bg = opt(sf, "ToastBg")
    local show = msg ~= nil and msg ~= ""
    local tx = toast_base_x + (dx or 0)
    local ty = -229 + (lift or 0)
    toast:SetAnchoredPosition(tx, ty)
    if toast.SetSizeDelta then toast:SetSizeDelta(math.max(120, toast_width - 24), 48) end
    if bg then
        bg:SetAnchoredPosition(tx, ty)
        if bg.SetSizeDelta then bg:SetSizeDelta(toast_width, 48) end
        ivis(bg, show)
        if show then
            bg.imageColor = pop_color and common.hex(pop_color, 232) or (is_coach and C.toast_coach or C.toast_bg)
        end
        pcall(function()
            toast.bgColor = C.clear_bg
            toast.fontColor = pop_color and C.cream or C.ink
        end)
    else
        pcall(function()
            toast.bgColor = pop_color and common.hex(pop_color, 232) or (is_coach and C.toast_coach or C.toast_bg)
            toast.fontColor = pop_color and C.cream or C.ink
        end)
    end
    toast.text = show and msg or ""
    ivis(toast, show)
end

local function apply_toast_fx(stage, use_vm, dx, popup_text, popup_color, popup_alpha, popup_y)
    local sf = stage and stage:GetChild("ShopFront")
    local toast = sf and sf:GetChild("ToastBar")
    if not toast then return end
    local has_pop = popup_color ~= nil and (popup_alpha or 0) > 0.05
    local status = room_dock_status(use_vm, last_show_fb)
    local coach_active = use_vm and use_vm.coach and use_vm.coach.active == true
    if not status and ((dx and dx ~= 0) or has_pop) then
        local msg, is_coach = resolve_dock_toast(use_vm, use_vm and use_vm.shop, last_show_fb, last_food_offset)
        local lift = popup_y and math.min(4, math.max(0, popup_y * 0.12)) or 0
        if is_coach then
            set_toast_visual(sf, msg, true, dx, lift, nil)
        else
            local has_fb = last_show_fb and use_vm and use_vm.last_feedback and use_vm.last_feedback.text and use_vm.last_feedback.text ~= ""
            local show_msg = msg
            if popup_text and popup_text ~= "" and not has_fb and not coach_active then
                show_msg = popup_text
            end
            set_toast_visual(sf, show_msg, false, dx, lift, has_pop and popup_color or nil)
        end
        toast_dirty = true
    elseif toast_dirty then
        local msg, is_coach = resolve_dock_toast(use_vm, use_vm and use_vm.shop, last_show_fb, last_food_offset)
        set_toast_visual(sf, msg, is_coach, 0, 0, nil)
        toast_dirty = false
    end
end

function M.ingest_feedback(evs, vm, opts)
    opts = opts or {}
    local use_vm = vm or last_vm
    local foff = opts.food_offset ~= nil and opts.food_offset or last_food_offset
    local snd, count = sj.push_deduped(evs, use_vm and use_vm.shop or nil, foff, common.FOOD_TAG)
    if snd then pending_sound = snd end
    return snd, count
end

function M.pop_sound() local s = pending_sound; pending_sound = nil; return s end
M.pick_sound = shop_juice.pick_sound
M.pick_sounds = shop_juice.pick_sounds
function M.has_active_juice() return sj.is_active() or next(dirty_slots) ~= nil or toast_dirty end

function M.tick_juice(stage, pool, vm, dt)
    if not M.has_active_juice() then return nil end
    local st, use_vm = stage or last_stage, vm or last_vm
    local shop_vm = use_vm and use_vm.shop or nil
    local frame, touched = sj.update(dt or 0), {}
    local g_dx, best_ptxt, best_pcol, best_palpha, best_py = 0, nil, nil, 0, 0
    for slot_key, pose in pairs(frame.slots) do
        local bucket, idx = shop_juice.parse_slot_key(slot_key)
        if bucket == "global" then
            g_dx = pose.dx or 0
        elseif bucket and idx then
            local tag, is_ghost = bucket .. "_" .. tostring(idx), false
            local ghost = bucket == "team" and sj.ghost_for(slot_key) or nil
            if ghost then
                local sv = shop_vm and shop_vm.team_slots and shop_vm.team_slots[idx]
                if sv ~= nil and not sv.empty then tag = "ghost_team_" .. tostring(idx) end
                is_ghost = true
                if pool and type(pool.place) == "function" and not ghost_placed[tag] then
                    local x = common.COORDS.shop_team_x[idx]
                    if x then
                        pool.place(tag, ghost.item_id, nil, x, common.COORDS.shop_team_y + 8, {
                            scale = 2.28, mirrored = false, allow_exit_fallback = true,
                        })
                        ghost_placed[tag] = true
                    end
                end
            end
            apply_pool_pose(pool, tag, {
                dx = pose.dx or 0, dy = pose.dy or 0, scaleX = pose.scaleX or 1, scaleY = pose.scaleY or 1,
                rotZ = pose.rotZ or 0, flash = pose.flash or 0, opacity = pose.alpha or 1, mirrored = false, visible = true,
            })
            if st then apply_slot_glow(st, use_vm, shop_vm, bucket, idx, pose.glowColor, pose.glowAlpha or 0) end
            dirty_slots[slot_key] = {tag = tag, is_ghost = is_ghost, bucket = bucket, idx = idx}
            touched[slot_key] = true
        end
        if pose.popupColor and (pose.popupAlpha or 0) > best_palpha then
            best_ptxt, best_pcol, best_palpha, best_py = pose.popupText, pose.popupColor, pose.popupAlpha, pose.popupY or 0
        end
    end
    for slot_key, info in pairs(dirty_slots) do
        if not touched[slot_key] then
            reset_pool_tag(pool, info.tag, info.is_ghost)
            if info.is_ghost then ghost_placed[info.tag] = nil end
            if st then apply_slot_glow(st, use_vm, shop_vm, info.bucket, info.idx, nil, 0) end
            dirty_slots[slot_key] = nil
        end
    end
    if st then apply_toast_fx(st, use_vm, g_dx, best_ptxt, best_pcol, best_palpha, best_py) end
    return frame
end

local function reset_battle_coach_scale(sf)
    if not battle_coach_scaled or not sf then return end
    common.scale_button_parts(common.get_button_parts(sf, "BtnBattle"), 1, 1)
    battle_coach_scaled = false
end

function M.tick_coach(stage, vm, clock, battle_pop_active)
    local st, use_vm = stage or last_stage, vm or last_vm
    if not st or not use_vm or use_vm.screen ~= "shop" then return end
    local sf = opt(st, "ShopFront")
    if battle_pop_active then reset_battle_coach_scale(sf) end
    local coach = use_vm.coach
    if not coach or not coach.active or coach_reduce_flash(use_vm) then
        reset_battle_coach_scale(sf)
        return
    end
    local p = 0.5 + 0.5 * math.sin((clock or 0) * 4.2)
    local bases = opt(st, "UnitBases")
    local shop_vm = use_vm.shop
    local tk = coach.target_kind
    if tk == "battle" and sf and not battle_pop_active then
        local sc = 1.0 + 0.035 * p
        common.scale_button_parts(common.get_button_parts(sf, "BtnBattle"), sc, sc)
        battle_coach_scaled = true
        return
    end
    reset_battle_coach_scale(sf)
    if not bases or not shop_vm then return end
    local function pulse_pad(bucket, idx)
        if dirty_slots[bucket .. ":" .. tostring(idx)] then return end
        local pad = pad_node_for(bases, bucket, idx)
        if not pad then return end
        local col, w, h, is_c = rest_pad_style(use_vm, shop_vm, bucket, idx, last_food_offset, p)
        if is_c then
            pad.imageColor = col
            pad:SetSizeDelta(w, h)
        end
    end
    if tk == "offer" then
        for i = 1, 5 do pulse_pad("pet", i) end
        if coach.target_reward then pulse_pad("reward", 1) end
    elseif tk == "team_empty" or tk == "team_ally" then
        for i = 1, 5 do pulse_pad("team", i) end
    elseif tk == "food" or tk == "food_self" then
        for i = 1, 2 do pulse_pad("food", i) end
    end
end

function M.reset_juice(pool, stage)
    local st, use_vm = stage or last_stage, last_vm
    local shop_vm = use_vm and use_vm.shop or nil
    sj.reset()
    for _, info in pairs(dirty_slots) do
        reset_pool_tag(pool, info.tag, info.is_ghost)
        if st then apply_slot_glow(st, use_vm, shop_vm, info.bucket, info.idx, nil, 0) end
    end
    if pool and type(pool.get_key) == "function" then
        for i = 1, 5 do
            reset_pool_tag(pool, "team_" .. i, false)
            reset_pool_tag(pool, "pet_" .. i, false)
            reset_pool_tag(pool, "ghost_team_" .. i, true)
        end
        for i = 1, 2 do reset_pool_tag(pool, "food_" .. i, false) end
        reset_pool_tag(pool, "reward_1", false)
    end
    if st then
        common.set_battle_front_mode(st, "off")
        apply_toast_fx(st, use_vm, 0, nil, nil, 0, 0)
        reset_battle_coach_scale(opt(st, "ShopFront"))
    end
    dirty_slots, ghost_placed, pending_sound, toast_dirty = {}, {}, nil, false
end

function M.render_hud(stage, vm)
    local hud, h = stage:GetChild("TopHud"), vm.hud
    if not h or (vm.screen ~= "shop" and vm.screen ~= "battle") then vis(hud, false); return end
    vis(hud, true)
    local in_shop = vm.screen == "shop"

    for i = 1, #HUD_SHOP_ONLY do
        local n = opt(hud, HUD_SHOP_ONLY[i])
        if n then ivis(n, in_shop) end
    end
    -- BEGIN SOLO SINGLE ROOT
    local tier = opt(hud, "TierVal")
    local show_tier = in_shop and h.tier ~= nil
    if show_tier then common.set_ui_text(tier, string.format("商店 %d 阶", h.tier), "value") end
    ivis(tier, show_tier)
    -- END SOLO SINGLE ROOT

    if in_shop then
        -- Restore shop badge positions after the battle HUD borrows those controls.
        local has_rim = opt(hud, "GoldRim") ~= nil
        local val_col = has_rim and C.hud_pill or C.ink
        for _, badge in ipairs(HUD_BADGES) do
            local key, x, width = table.unpack(badge)
            local rim, bg = opt(hud, key .. "Rim"), opt(hud, key .. "Bg")
            if rim then
                rim:SetAnchoredPosition(x, -1)
                rim:SetSizeDelta(width, 56)
                rim.imageColor = C.hud_border
                ivis(rim, true)
            end
            if bg then
                bg:SetAnchoredPosition(x, -1)
                bg:SetSizeDelta(has_rim and (width - 6) or width, has_rim and 50 or 52)
                bg.imageColor = has_rim and C.hud_pill or C.hud_light
                ivis(bg, true)
            end
        end

        local gval = hud:GetChild("GoldVal")
        gval:SetAnchoredPosition(-550, -1)
        gval.text = tostring(h.gold or 0)
        pcall(function() gval.fontColor = val_col end)

        local lives = h.lives or 0
        local lv_node = opt(hud, "LivesVal")
        if lv_node then lv_node.text = tostring(lives) end
        for i = 1, common.LIFE_HEART_SLOTS do
            common.set_life_heart(stage, i, i <= lives, -485 + (i - 1) * 19, 321, 20)
        end

        local wico, wval = opt(hud, "WinsIcon"), hud:GetChild("WinsVal")
        if wico then
            wico:SetAnchoredPosition(-355, -1)
            wico.imageColor = has_rim and common.hex("#D48200") or C.white
            ivis(wico, true)
        end
        wval:SetAnchoredPosition(-300, -1); wval:SetSizeDelta(76, 44); ivis(wval, true)
        pcall(function() wval.fontColor = val_col end)
        wval.text = h.wins_unknown and "—" or (h.mode == "arena"
            and string.format("%d/%d", h.wins or 0, h.max_wins or 10) or tostring(h.wins or 0))

        local rico, rval = opt(hud, "RoundIcon"), hud:GetChild("RoundVal")
        if rico then rico:SetAnchoredPosition(-225, -1); ivis(rico, true) end
        rval:SetAnchoredPosition(-172, -1); rval:SetSizeDelta(74, 42); ivis(rval, true)
        pcall(function() rval.fontColor = C.ink end)
        rval.text = string.format("第%d轮", h.round or 1)
    else
        -- In battle, TopHud/GoldBg, LivesBg, RoundIcon/Val, WinsIcon/Val are driven by turtle_ui_battle.lua!
        ivis(opt(hud, "LivesVal"), false)
    end

    local has_standings = h.mode ~= "arena"
    if in_shop then
        local codex_x = has_standings and 346 or 482
        common.set_btn_rect(hud, "BtnCodex", codex_x, -1, 50, 50)
        common.apply_btn_style(hud, "BtnCodex", C.orange_flat, C.battle_ink)
        common.set_btn_rect(hud, "BtnStandings", 443, -1, 128, 50)
        local st_lbl = opt(hud, "BtnStandingsLabel")
        if st_lbl then
            st_lbl:SetAnchoredPosition(443, -1)
            if st_lbl.SetSizeDelta then st_lbl:SetSizeDelta(62, 37) end
        end
        common.apply_btn_style(hud, "BtnStandings", C.orange_flat, C.battle_ink)
        common.set_btn_rect(hud, "BtnSettings", 540, -1, 50, 50)
        common.apply_btn_style(hud, "BtnSettings", C.orange_flat, C.battle_ink)
    end
    common.set_btn_vis(hud, "BtnStandings", in_shop and has_standings)
    if in_shop and has_standings then
        local my_rank = h.place
        for _, row in ipairs(vm.standings or {}) do
            if row.is_self then my_rank = row.place or row.rank or my_rank; break end
        end
        common.set_ui_text(opt(hud, "BtnStandingsLabel"),
            tostring(my_rank or "—") .. "  ·  " .. tostring(h.alive_count or "—"), "value")
    end
    common.set_btn_vis(hud, "BtnCodex", in_shop)
    common.set_btn_vis(hud, "BtnSettings", in_shop)
end

local function tooltip_coords()
    -- BEGIN SOLO SINGLE ROOT
    if common.COORDS.shop_tooltip_solo then return common.COORDS.shop_tooltip_solo end
    -- END SOLO SINGLE ROOT
    return common.COORDS.shop_tooltip
end

local function render_subject(stage, pool, tip, x, top)
    if not pool or not pool.render_subject then return end
    local overlay = common.get_overlay_stage(stage)
    local holder = opt(overlay, "ShopDetail")
    local tc = tooltip_coords()
    local subject_scale
    -- BEGIN SOLO SINGLE ROOT
    subject_scale = 0.88
    -- END SOLO SINGLE ROOT
    pool.render_subject(holder, tip and tip.art_id, tip and tip.art_kind,
        tip and {x = x + tc.subject_x, y = top - tc.subject_from_top, scale = subject_scale})
    if not holder or not tip then return end
    local atk_face, hp_face = opt(holder, "AtkFace"), opt(holder, "HpFace")
    local atk, hp = opt(holder, "AtkVal"), opt(holder, "HpVal")
    if not atk_face and not hp_face and not atk and not hp then return end
    local has_stats = tip.kind ~= "food" and tip.attack ~= nil and tip.health ~= nil
    ivis(atk_face, has_stats)
    ivis(hp_face, has_stats)
    ivis(atk, has_stats)
    ivis(hp, has_stats)
    if has_stats then common.set_stat_val(atk, tip.attack); common.set_stat_val(hp, tip.health) end
end

local function tooltip_anchor(shop_vm, food_offset, height
    -- BEGIN SOLO SINGLE ROOT
    , coach
    -- END SOLO SINGLE ROOT
)
    local target = shop_vm.hovered or shop_vm.selection
    local sel, hov = shop_vm.selection, shop_vm.hovered
    if sel and sel.kind == "food" and hov and hov.kind == "team" then
        local sf = shop_vm.foods and shop_vm.foods[sel.index]
        if sf and not sf.auto_target then target = sel end
    end
    if not target then return end
    local c = common.COORDS
    local tc = tooltip_coords()
    local kind, i = target.kind, target.index
    local team, food = kind == "team", kind == "food"
    local xs = team and c.shop_team_x or food and c.shop_food_x or c.shop_offer_x
    local x = kind == "reward" and c.shop_reward_x or xs[food and i - food_offset or i]
    if not x then return end
    -- BEGIN SOLO SINGLE ROOT
    local half_rim = tc.w / 2 + 3
    local skip = coach and coach.active and coach.can_skip
    local right_x = 485
    local right_top = skip and 224 or 284
    local right_bot = -18
    local right_y = clamp(86, right_bot + height / 2 + 3, right_top - height / 2 - 3)
    if team then
        -- Open Sky Above Team Pet (bottom_rim = +140, top_rim <= +286, right_rim <= +230 clear of Signpost & BtnCoachSkip)
        if height + 6 <= 146 then
            local sky_x = clamp(x, -468, 230 - half_rim)
            return sky_x, 140 + 3 + height / 2
        end
        return right_x, right_y
    end
    -- Shop Offers (pet / food / reward): deterministic Right-Bay Dock (0 px^2 occlusion on Team, Shop, Signpost, HUD)
    do return right_x, right_y end
    -- END SOLO SINGLE ROOT
    -- BEGIN LEGACY OVERLAY
    if food and shop_vm.team_size > 0 and not shop_vm.foods[i].auto_target then
        -- Keep the frontline target visible during food selection.
        x = math.max(x, c.shop_team_x[1] + c.shop_team_hit_w / 2 + tc.w / 2 + 5)
    end
    local max_x = 616 - tc.w / 2
    local row_top = team and c.shop_team_y + c.shop_team_hit_h / 2 or c.shop_shelf_y + c.shop_offer_hit_h / 2
    return clamp(x, -max_x, max_x), row_top + 10 + height / 2
    -- END LEGACY OVERLAY
end

-- BEGIN SOLO SINGLE ROOT
local function tooltip_rows(line, columns)
    -- Count UTF-8 leading bytes. Restricted Lua hosts may omit the utf8 library.
    local width = 0
    for i = 1, #line do
        local byte = line:byte(i)
        if byte < 128 then width = width + 0.52
        elseif byte >= 192 then width = width + 1 end
    end
    return math.max(1, math.ceil(width / columns))
end

local function tooltip_text(tip, has_preview)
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
-- END SOLO SINGLE ROOT

local function render_tooltip(stage, shop_front, pool, shop_vm, food_offset
    -- BEGIN SOLO SINGLE ROOT
    , coach, battle_tip, battle_x
    -- END SOLO SINGLE ROOT
)
    local tip_box, tip = shop_front:GetChild("Tooltip"), shop_vm and shop_vm.tooltip
    local tc = tooltip_coords()
    -- BEGIN SOLO SINGLE ROOT
    if battle_tip then tip = battle_tip end
    -- END SOLO SINGLE ROOT
    local has_preview = tip and tip.preview ~= nil
    local height = has_preview and tc.h or 134
    local body_h = has_preview and 42 or 78
    local preview_desc_h = 48
    local x, y, lines
    local solo_style = false
    -- BEGIN LEGACY OVERLAY
    if shop_vm and tip then x, y = tooltip_anchor(shop_vm, food_offset, height) end
    -- END LEGACY OVERLAY
    -- BEGIN SOLO SINGLE ROOT
    solo_style = true
    if tip then
        lines = tooltip_text(tip, has_preview)
        local rows = 0
        for _, line in ipairs(lines) do
            rows = rows + tooltip_rows(line, 18.2)
        end
        body_h = math.max(28, rows * 21 + 7)
        if has_preview then
            -- The 210-wide preview column holds about 14 full-width characters at 14 px.
            local preview_rows = tooltip_rows(common.normalize_stat_text(tip.preview.desc or ""), 14)
            preview_desc_h = math.max(48, preview_rows * 19 + 10)
        end
        local preview_h = 72 + preview_desc_h - 48
        height = 58 + body_h + (has_preview and (4 + preview_h) or 0) + 8
        if battle_tip then
            x = clamp(battle_x or 0, -466, 466)
            y = math.min(252 - height / 2, math.max(10 + height / 2, 136))
        end
        if shop_vm then x, y = tooltip_anchor(shop_vm, food_offset, height, coach) end
    end
    -- END SOLO SINGLE ROOT
    vis(tip_box, x ~= nil)
    if not x then
        common.render_tooltip_preview(tip_box, pool, nil)
        render_subject(stage, pool, nil)
        return
    end

    local top = height / 2
    tip_box:SetAnchoredPosition(x, y)
    tip_box:SetSizeDelta(tc.w, height)
    local rim = opt(tip_box, "TipRim")
    local paper, fill = tip_box:GetChild("Paper"), tip_box:GetChild("PreviewBg")
    local div = opt(tip_box, "TipDivider")
    if solo_style then
        if rim then
            rim:SetAnchoredPosition(0, 0)
            if rim.SetSizeDelta then rim:SetSizeDelta(tc.w + 6, height + 6) end
            common.set_plate_image(rim, common.ICON_ID.rounded_plate_md, C.white)
            ivis(rim, true)
        end
        paper:SetSizeDelta(tc.w, height)
        common.set_plate_image(paper, common.ICON_ID.small_rounded_square, C.hud_border)
        fill:SetAnchoredPosition(0, 0)
        fill:SetSizeDelta(tc.w - 6, height - 6)
        common.set_plate_image(fill, common.ICON_ID.rounded_plate_xs, C.white)
        ivis(paper, true); ivis(fill, true)
        if div then
            div:SetAnchoredPosition(0, top - 44)
            if div.SetSizeDelta then div:SetSizeDelta(tc.w - 32, 2) end
            div.imageColor = C.tip_divider
            ivis(div, true)
        end
    else
        ivis(rim, false); ivis(div, false)
        paper:SetSizeDelta(tc.w, height)
        fill:SetAnchoredPosition(0, 0)
        fill:SetSizeDelta(tc.w - 6, height - 6)
        common.set_plate_image(fill, common.ICON_ID.rounded_plate, C.parch)
        ivis(paper, true); ivis(fill, true)
    end
    render_subject(stage, pool, tip, x, y + top)

    local hdr = tip_box:GetChild("Header")
    local is_food = tip.kind == "food"
    -- BEGIN LEGACY OVERLAY
    local trigger = tip.trigger_label or ""
    -- END LEGACY OVERLAY
    local t_txt, t_col = common.tier_badge_info(tip.tier, tip.entry_kind, tip.generated, tip.rare)
    local is_team = tip.kind == "team"
    local price = tip.cost
    if is_team then price = tip.sell_value end
    local is_free = not is_team and price == 0
    local has_price = price ~= nil
    local tval = opt(tip_box, "TipTierVal")
    local cico, cval = opt(tip_box, "TipCoinIcon"), opt(tip_box, "TipCoinVal")

    if solo_style then
        common.set_ui_text(hdr, tip.name or "")
        pcall(function() hdr.fontColor = C.tip_title end)
        hdr:SetAnchoredPosition(has_price and -4 or 0, top - 19)
        if hdr.SetSizeDelta then hdr:SetSizeDelta(has_price and 168 or 196, 32) end
        ivis(hdr, true)
        if tval then
            local show_lv = not is_food and tip.level ~= nil and (is_team or battle_tip ~= nil)
            local tier_label = show_lv and (t_txt .. " Lv" .. tostring(tip.level)) or t_txt
            common.set_ui_text(tval, tier_label, "value")
            tval:SetAnchoredPosition(0, top - 44)
            if tval.SetSizeDelta then tval:SetSizeDelta(show_lv and 84 or 48, 24) end
            tval.bgColor = C.tip_tier_bg
            pcall(function() tval.fontColor = C.tip_body end)
            ivis(tval, true)
        end
        ivis(cico, has_price and not is_free)
        ivis(cval, has_price)
        if has_price then
            if is_free then
                if cval then
                    cval:SetAnchoredPosition(116, top - 19)
                    if cval.SetSizeDelta then cval:SetSizeDelta(48, 26) end
                    common.set_ui_text(cval, "免费")
                end
            else
                if cico then cico:SetAnchoredPosition(is_team and 90 or 94, top - 19) end
                if cval then
                    cval:SetAnchoredPosition(is_team and 121 or 125, top - 19)
                    if cval.SetSizeDelta then cval:SetSizeDelta(40, 26) end
                    local label = is_team and ("+" .. tostring(price)) or tostring(price)
                    common.set_ui_text(cval, label)
                end
            end
        end
    else
        common.set_ui_text(hdr, (tip.name or "") .. (is_food and "  食物" or ""))
        ivis(hdr, true)
        if tval then
            common.set_ui_text(tval, t_txt .. (not is_food and tip.level and ("  Lv" .. tip.level) or ""), "value")
            tval.bgColor = t_col
            ivis(tval, true)
        end
        ivis(cico, has_price and not is_free)
        ivis(cval, has_price)
        if has_price then
            local label = is_team and ("售价 +" .. price .. " 金") or (is_free and "免费" or ("购买 " .. price .. " 金"))
            common.set_ui_text(cval, label, "value")
        end
    end

    -- BEGIN LEGACY OVERLAY
    if not lines then
        lines = {}
        local raw_desc = tip.active_desc or tip.desc_lv1 or ""
        if not is_food and trigger ~= "" then
            raw_desc = trigger .. " · " .. common.strip_leading_trigger(raw_desc, trigger)
        end
        if raw_desc ~= "" then lines[#lines + 1] = common.normalize_stat_text(raw_desc) end
        if not has_preview then
            if tip.perk and tip.perk.desc and tip.perk.desc ~= "" then
                lines[#lines + 1] = common.normalize_stat_text("装备：" .. tip.perk.desc)
            elseif tip.keyword_hint and tip.keyword_hint ~= "" then
                lines[#lines + 1] = common.normalize_stat_text(tip.keyword_hint)
            end
            local hint = (tip.hints and tip.hints[1]) or ""
            if hint ~= "" then lines[#lines + 1] = hint end
        end
    end
    -- END LEGACY OVERLAY
    local body = tip_box:GetChild("Body")
    if solo_style then
        body:SetAnchoredPosition(0, top - 58 - body_h / 2)
        body:SetSizeDelta(tc.w - 20, body_h)
        pcall(function() body.fontColor = C.tip_body end)
    else
        body:SetAnchoredPosition(28, top - 35 - body_h / 2)
        body:SetSizeDelta(278, body_h)
    end
    body.text = table.concat(lines, "\n")
    ivis(body, true)

    common.render_tooltip_preview(tip_box, pool, tip.preview, solo_style and {
        compact = true, width = tc.w - 18, y = 44 - top + preview_desc_h - 48, scale_mul = 0.68,
        name_dy = 20, desc_dy = 18 + (preview_desc_h - 48) / 2, desc_height = preview_desc_h,
        name_color = C.tip_preview_name, desc_color = C.tip_preview_desc,
    } or {
        compact = true, width = 342, y = -38,
    })
end

-- BEGIN SOLO SINGLE ROOT
function M.render_battle_tooltip(stage, pool, unit, x, pet_index, allies)
    local sf = opt(stage, "ShopFront")
    if not sf then return end
    local tip
    if unit then
        local has_same, max_other_hp = false, 0
        for _, ally in ipairs(allies or {}) do
            if ally.uid ~= unit.uid then
                has_same = has_same or ally.id == unit.id
                max_other_hp = math.max(max_other_hp, ally.health or 0)
            end
        end
        tip = petpedia.build_tooltip({kind = "team", unit = unit, team_size = #(allies or {}),
            has_same_ally = has_same, max_other_ally_hp = max_other_hp}, nil, nil, pet_index)
        if tip then tip.cost, tip.sell_value, tip.hints = nil, nil, nil end
    end
    render_tooltip(stage, sf, pool, nil, 0, nil, tip, x)
end
-- END SOLO SINGLE ROOT

local function style_ctx_primary(shop_front, spec)
    local active = spec ~= nil
    common.set_btn_vis(shop_front, "BtnCtxPrimary", active)
    local bg = opt(shop_front, "BtnCtxPrimaryBg")
    local lbl = opt(shop_front, "BtnCtxPrimaryLabel")
    local hit_n = opt(shop_front, "BtnCtxPrimaryHit")
    if not active then
        if lbl then lbl.text = "" end
        return
    end
    local cx, cy = spec.x, spec.y
    local cw, ch = spec.w or 216, spec.h or 60
    if bg then
        bg.imageColor = spec.color or C.action_green
        bg:SetAnchoredPosition(cx, cy)
        if bg.SetSizeDelta then bg:SetSizeDelta(cw, ch) end
    end
    if hit_n then
        hit_n:SetAnchoredPosition(cx, cy)
        if hit_n.SetSizeDelta then hit_n:SetSizeDelta(cw, ch) end
    end
    if lbl then
        lbl:SetAnchoredPosition(cx, cy + 1)
        if lbl.SetSizeDelta then lbl:SetSizeDelta(cw - 16, ch - 4) end
        common.set_ui_text(lbl, spec.text or "", "button")
        pcall(function() lbl.fontColor = spec.text_color or C.cream end)
    end
end

local function style_ctx_button(shop_front, mode, opts)
    opts = opts or {}
    local cs = common.COORDS.shop_ctx_single
    local cx, cy = opts.x or cs.x, opts.y or cs.y
    local cw, ch = opts.w or cs.w, opts.h or cs.h
    local active = mode == "freeze" or mode == "sell"
    common.set_btn_vis(shop_front, "BtnCtxAction", active)
    local ctx_ico = opt(shop_front, "BtnSellCoin")
    ivis(ctx_ico, active)
    local lbl = opt(shop_front, "BtnCtxActionLabel")
    common.set_flat_btn_rect(shop_front, "BtnCtxAction", cx, cy, cw, ch)
    if not active then
        common.clear_flat_btn_state("BtnCtxAction")
        local bg = opt(shop_front, "BtnCtxActionBg")
        if bg then bg.imageColor = C.orange_flat end
        if lbl then
            lbl:SetAnchoredPosition(cx - 31, cy - 1)
            lbl.text = ""
        end
        return
    end
    local hovered = opts.hovered == true
    local wide = cw >= 260
    local ico_sz, ico_x = wide and 56 or 52, cx + (wide and 96 or 64)
    local lbl_x, lbl_w = cx - (wide and 31 or 28), wide and 182 or 120
    local face = hovered and C.plate_hover or C.orange_flat
    local ink = hovered and C.action_ink or C.battle_ink
    common.apply_btn_style(shop_front, "BtnCtxAction", face, ink)
    if lbl then
        lbl:SetAnchoredPosition(lbl_x, cy - 1)
        if lbl.SetSizeDelta then lbl:SetSizeDelta(lbl_w, ch - 16) end
    end
    if ctx_ico then
        ctx_ico:SetAnchoredPosition(ico_x, cy)
        if ctx_ico.SetSizeDelta then ctx_ico:SetSizeDelta(ico_sz, ico_sz) end
    end
    if mode == "freeze" then
        local is_frozen = opts.is_frozen == true
        if lbl then common.set_ui_text(lbl, is_frozen and "解冻" or "冻结", "button") end
        if ctx_ico then
            if ctx_ico.SetImage and Enum and Enum.ImageSource then
                ctx_ico:SetImage(Enum.ImageSource.StaticReference,
                    is_frozen and common.ICON_ID.snowflake or common.ICON_ID.ice_flake)
            end
            ctx_ico.imageColor = ink
        end
    elseif mode == "sell" then
        local sell_val = opts.sell_val or 1
        if lbl then common.set_ui_text(lbl, string.format("出售 +%d", sell_val), "button") end
        if ctx_ico then
            if ctx_ico.SetImage and Enum and Enum.ImageSource then
                ctx_ico:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.coin)
            end
            ctx_ico.imageColor = C.white
        end
    end
end

local function render_dock(stage, shop_front, vm, shop_vm, show_fb, food_offset)
    local coach = vm and vm.coach or nil
    local coach_active = coach ~= nil and coach.active == true and coach.text and coach.text ~= ""
    local coach_battle = coach_active and coach.target_kind == "battle"

    local sel = shop_vm.selection
    common.apply_btn_style(shop_front, "BtnReroll", shop_vm.can_reroll and C.orange_flat or C.plate_dis,
        shop_vm.can_reroll and C.battle_ink or C.btn_dis_ink)
    local die, pips = opt(shop_front, "BtnRerollIcon"), opt(shop_front, "BtnRerollCoin")
    if die then die.imageColor = shop_vm.can_reroll and C.battle_ink or C.btn_dis_ink end
    if pips then pips.imageColor = shop_vm.can_reroll and C.orange_flat or C.plate_dis end
    ivis(pips, true)

    -- Centered bottom Context Action Zone (100% empty grass when nothing selected; strictly driven by selection, never hover!)
    local is_server = vm.hud and vm.hud.authority == "server"
    local cs = common.COORDS.shop_ctx_single
    local cL, cR = common.COORDS.shop_ctx_left, common.COORDS.shop_ctx_right
    local primary_spec, ctx_mode, ctx_opts = nil, nil, nil
    if sel and sel.kind == "team" then
        local unit = shop_vm.team_slots and shop_vm.team_slots[sel.index]
        if unit and not unit.empty then
            ctx_mode, ctx_opts = "sell", {sell_val = unit.sell_value or 1, x = cs.x, y = cs.y, w = cs.w, h = cs.h}
        end
    elseif sel and sel.kind == "pet" then
        local offer = shop_vm.pets and shop_vm.pets[sel.index]
        if offer and not offer.empty then
            local can_buy = offer.affordable == true and ((shop_vm.team_size or 0) < 5 or offer.can_combine == true)
            local cost_n = tonumber(offer.cost) or 3
            primary_spec = {
                x = cL.x, y = cL.y, w = cL.w, h = cL.h,
                color = can_buy and C.action_green or C.plate_dis,
                text_color = can_buy and C.action_ink or C.btn_dis_ink,
                text = cost_n <= 0 and "购买 (免费)" or string.format("购买 (%d金)", cost_n),
            }
            ctx_mode, ctx_opts = "freeze", {is_frozen = offer.frozen == true, x = cR.x, y = cR.y, w = cR.w, h = cR.h}
        end
    elseif sel and sel.kind == "food" then
        local offer = shop_vm.foods and shop_vm.foods[sel.index]
        if offer and not offer.empty then
            if offer.auto_target then
                -- Auto / random / team-wide food: direct green Use + blue Freeze
                local can_use = offer.affordable == true and (offer.id == "canned_food" or (shop_vm.team_size or 0) > 0)
                local cost_n = tonumber(offer.cost) or 3
                primary_spec = {
                    x = cL.x, y = cL.y, w = cL.w, h = cL.h,
                    color = can_use and C.action_green or C.plate_dis,
                    text_color = can_use and C.action_ink or C.btn_dis_ink,
                    text = cost_n <= 0 and "使用 (免费)" or string.format("使用 (%d金)", cost_n),
                }
                ctx_mode, ctx_opts = "freeze", {is_frozen = offer.frozen == true, x = cR.x, y = cR.y, w = cR.w, h = cR.h}
            else
                -- Single-target food: ONLY Freeze/Unfreeze centered (NEVER show direct Use bypassing target selection!)
                ctx_mode, ctx_opts = "freeze", {is_frozen = offer.frozen == true, x = cs.x, y = cs.y, w = cs.w, h = cs.h}
            end
        end
    elseif sel and sel.kind == "reward" then
        local offer = shop_vm.rewards and shop_vm.rewards[sel.index]
        if offer and not offer.empty then
            local can_buy = offer.affordable == true and ((shop_vm.team_size or 0) < 5 or offer.can_combine == true)
            local cost_n = tonumber(offer.cost) or 0
            local pos = is_server and cs or cL
            primary_spec = {
                x = pos.x, y = pos.y, w = pos.w, h = pos.h,
                color = can_buy and C.action_gold or C.plate_dis,
                text_color = can_buy and C.action_ink or C.btn_dis_ink,
                text = cost_n <= 0 and "免费领取" or string.format("购买 (%d金)", cost_n),
            }
            if not is_server then
                ctx_mode, ctx_opts = "freeze", {is_frozen = offer.frozen == true, x = cR.x, y = cR.y, w = cR.w, h = cR.h}
            end
        end
    end
    style_ctx_primary(shop_front, primary_spec)
    style_ctx_button(shop_front, ctx_mode, ctx_opts)

    local waiting = vm.waiting_opponent == true
    local starting = vm.battle_starting == true
    local syncing = room_syncing(vm)
    local battle_ready = shop_vm.can_battle and not waiting and not starting and not syncing
    local b_lbl = shop_front:GetChild("BtnBattleLabel")
    common.set_ui_text(b_lbl, syncing and "等待同步…"
        or (starting and STARTING_TEXT or (waiting and "等待对手…" or "结束回合")), "button")
    common.apply_btn_style(shop_front, "BtnBattle", battle_ready and (coach_battle and C.battle_coach or C.orange_flat) or C.plate_dis,
        battle_ready and C.battle_ink or C.btn_dis_ink)
    local battle_icon = opt(shop_front, "BtnBattleIcon")
    if battle_icon then battle_icon.imageColor = battle_ready and C.battle_ink or C.btn_dis_ink end
    if not (battle_ready and coach_battle) then
        reset_battle_coach_scale(shop_front)
    end
    shop_front:GetChild("BtnBattleHit"):SetActive(not starting and not syncing)

    local show_skip = coach_active and coach.can_skip == true
    common.set_btn_vis(shop_front, "BtnCoachSkip", show_skip)
    local skip_lbl = opt(shop_front, "BtnCoachSkipLabel")
    if skip_lbl and show_skip then
        pcall(function() skip_lbl.bgColor = C.btn_parch; skip_lbl.fontColor = C.orange_ink end)
    end
    toast_base_x = 0
    toast_width = show_skip and 520 or 560

    local msg, is_coach_msg = resolve_dock_toast(vm, shop_vm, show_fb, food_offset)
    last_show_fb = show_fb
    set_toast_visual(shop_front, msg, is_coach_msg, 0, 0, nil)
end

local function drag_offer(shop_vm, kind, index)
    if not shop_vm then return nil end
    if kind == "pet" then return shop_vm.pets and shop_vm.pets[index]
    elseif kind == "food" then return shop_vm.foods and shop_vm.foods[index]
    elseif kind == "reward" then return shop_vm.rewards and shop_vm.rewards[index]
    elseif kind == "team" then return shop_vm.team_slots and shop_vm.team_slots[index] end
    return nil
end

-- BEGIN SOLO SINGLE ROOT
local PREFER_MERGE = {prefer_merge = true}
local function preview_team_drop(shop_vm, kind, source_index, source, slot_idx)
    if not source or source.empty then return end
    local target = shop_vm.team_slots[slot_idx]
    if target and target.empty then target = nil end
    local size = shop_vm.team_size
    if kind == "food" then
        local slot, context = shop_view.food_drop(source, slot_idx, target ~= nil, size)
        local problem = source.affordable == false and "insufficient_gold" or (context and "invalid_position" or nil)
        if source.auto_target then slot = nil end
        return "feed", slot, problem, context
    end
    local action, slot, problem = shop_view.team_drop(kind, source_index, source, slot_idx, target, size, PREFER_MERGE)
    if source.affordable == false then return action, slot, "insufficient_gold" end
    return action, slot, problem, problem and "buy_full" or nil
end
-- END SOLO SINGLE ROOT

-- BEGIN LEGACY OVERLAY
local function is_legal_drag_pad(drag, src_item, slot_idx, sv, team_size)
    if not src_item then return false end
    if drag.kind == "pet" or drag.kind == "reward" then
        if not sv or sv.empty then return (team_size or 0) < 5 end
        return sv.id == src_item.id and (sv.level or 1) < 3
    elseif drag.kind == "food" then
        if src_item.id == "canned_food" then return true end
        return sv ~= nil and not sv.empty
    elseif drag.kind == "team" then
        return slot_idx ~= drag.index and (sv ~= nil and not sv.empty or slot_idx <= (team_size or 1))
    end
    return false
end
-- END LEGACY OVERLAY

local function is_targeted_affordable_food(shop_vm, item)
    if not item or item.empty or item.auto_target then return false end
    if item.affordable ~= nil then return item.affordable == true end
    return (shop_vm and shop_vm.gold or 0) >= (item.cost or 0)
end

-- Wave 2 R5: Steam-faithful food targeting aim (+0 widgets via idle BattleFront pool).
-- Driven strictly by authoritative hit_test_drop + is_legal_drag_pad (zero duplicate target logic).
local function render_food_aim(stage, shop_vm, food_item, drag_info)
    if not stage or not shop_vm or not is_targeted_affordable_food(shop_vm, food_item) then
        common.set_battle_front_mode(stage, "off")
        return false
    end
    -- BEGIN LEGACY OVERLAY
    local probe = drag_info or {kind = "food"}
    -- END LEGACY OVERLAY
    local valid_slots, valid_count = {}, 0
    for i = 1, 5 do
        local legal
        -- BEGIN SOLO SINGLE ROOT
        local action, _, problem = preview_team_drop(shop_vm, "food", nil, food_item, i)
        legal = action ~= nil and problem == nil
        -- END SOLO SINGLE ROOT
        -- BEGIN LEGACY OVERLAY
        local sv = shop_vm.team_slots and shop_vm.team_slots[i]
        legal = is_legal_drag_pad(probe, food_item, i, sv, shop_vm.team_size)
        -- END LEGACY OVERLAY
        if legal then
            valid_slots[i] = true
            valid_count = valid_count + 1
        end
    end
    if valid_count == 0 then
        common.set_battle_front_mode(stage, "off")
        return false
    end
    common.set_battle_front_mode(stage, "shop_aim")
    local bf = opt(stage, "BattleFront")
    if not bf then return false end

    local locked_slot = nil
    if drag_info and drag_info.target_kind == "team" and drag_info.target_idx and valid_slots[drag_info.target_idx] then
        locked_slot = drag_info.target_idx
    elseif not drag_info and shop_vm.hovered and shop_vm.hovered.kind == "team" and valid_slots[shop_vm.hovered.index] then
        locked_slot = shop_vm.hovered.index
    end
    local src = Enum and Enum.ImageSource and Enum.ImageSource.StaticReference
    local ty = common.COORDS.shop_team_y + 8
    for i = 1, 5 do
        local n = opt(bf, common.AIM_RETICLE_NAMES[i])
        if n then
            if valid_slots[i] then
                if src and n.SetImage then n:SetImage(src, common.ICON_ID.reticle) end
                n:SetAnchoredPosition(common.COORDS.shop_team_x[i], ty)
                if n.SetSizeDelta then n:SetSizeDelta(78, 78) end
                if n.SetLocalRotation then pcall(n.SetLocalRotation, n, 0, 0, 0) end
                local is_lock = locked_slot == i
                local sc = is_lock and 1.14 or 1
                if n.SetLocalScale then pcall(n.SetLocalScale, n, sc, sc, 1) end
                n.imageColor = is_lock and C.aim_black or (locked_slot and C.aim_white_ret_sub or C.aim_white_ret)
                ivis(n, true)
            else
                ivis(n, false)
            end
        end
    end
    if drag_info and drag_info.x ~= nil and drag_info.y ~= nil then
        local x0 = drag_info.base_x or 0
        local y0 = drag_info.base_y or (common.COORDS.shop_shelf_y + 10)
        local x2 = locked_slot and common.COORDS.shop_team_x[locked_slot] or drag_info.x
        local y2 = locked_slot and ty or drag_info.y
        local dx, dy = x2 - x0, y2 - y0
        local dist = math.sqrt(dx * dx + dy * dy)
        local x1 = (x0 + x2) * 0.5
        local y1 = math.max(y0, y2) + clamp(dist * 0.28, 70, 145)
        local dot_col = locked_slot and C.aim_black or C.aim_white_dot
        local steps, sx, sy, sl = 20, {}, {}, {[0] = 0}
        sx[0], sy[0] = x0, y0
        for s = 1, steps do
            local u = s / steps
            local omu = 1 - u
            local px = omu * omu * x0 + 2 * omu * u * x1 + u * u * x2
            local py = omu * omu * y0 + 2 * omu * u * y1 + u * u * y2
            sx[s], sy[s] = px, py
            local sdx, sdy = px - sx[s - 1], py - sy[s - 1]
            sl[s] = sl[s - 1] + math.sqrt(sdx * sdx + sdy * sdy)
        end
        local total_len = sl[steps]
        local s_idx = 1
        for k = 1, 10 do
            local n = opt(bf, common.AIM_DOT_NAMES[k])
            if n then
                local frac = 0.14 + (k - 1) * (0.70 / 9)
                local target_len = total_len * frac
                while s_idx < steps and sl[s_idx] < target_len do s_idx = s_idx + 1 end
                local seg = sl[s_idx] - sl[s_idx - 1]
                local alpha = seg > 1e-4 and ((target_len - sl[s_idx - 1]) / seg) or 0
                local bx = sx[s_idx - 1] + (sx[s_idx] - sx[s_idx - 1]) * alpha
                local by = sy[s_idx - 1] + (sy[s_idx] - sy[s_idx - 1]) * alpha
                local sz = 12 + 3 * math.sin(frac * math.pi)
                -- IMG.circle (100002): NEVER write .imageType!
                if src and n.SetImage then n:SetImage(src, common.ICON_ID.circle) end
                n:SetAnchoredPosition(bx, by)
                if n.SetSizeDelta then n:SetSizeDelta(sz, sz) end
                if n.SetLocalScale then pcall(n.SetLocalScale, n, 1, 1, 1) end
                if n.SetLocalRotation then pcall(n.SetLocalRotation, n, 0, 0, 0) end
                n.imageColor = dot_col
                ivis(n, true)
            end
        end
    else
        for k = 1, 10 do ivis(opt(bf, common.AIM_DOT_NAMES[k]), false) end
    end
    return true
end

-- BEGIN SOLO SINGLE ROOT
local function render_drag_pads(bases, shop_vm, drag, src_item)
    local hint_text = ""
    local action, slot, problem, context
    if drag.target_kind == "team" then
        action, slot, problem, context = preview_team_drop(shop_vm, drag.kind, drag.index, src_item, drag.target_idx)
    elseif drag.target_kind == "board" and drag.kind == "food" then
        action, slot, problem, context = preview_team_drop(shop_vm, "food", drag.index, src_item, nil)
    end
    if problem then hint_text = shop_view.error_message(problem, context)
    elseif action == "buy" then hint_text = "松手购买上阵"
    elseif action == "combine" or action == "merge" then
        local target = shop_vm.team_slots[slot]
        hint_text = (target.level or 1) < 3 and "松手合并" or "松手合并（满级）"
    elseif action == "feed" then hint_text = src_item.auto_target and "松手使用" or "松手喂食"
    elseif action == "move" then hint_text = "松手交换站位" end
    for i = 1, 5 do
        local pad = bases and bases:GetChild("TeamPad" .. i)
        if pad then
            local candidate, mapped, rejected = preview_team_drop(shop_vm, drag.kind, drag.index, src_item, i)
            if action and not problem and slot == i then
                pad.imageColor = (action == "merge" or action == "combine") and C.pad_m or C.pad_s
                pad:SetSizeDelta(130, 28)
            elseif candidate and not rejected and mapped == i then
                pad.imageColor = C.pad_legal
                pad:SetSizeDelta(122, 24)
            else
                local item = shop_vm.team_slots[i]
                pad.imageColor = (item and item.selected) and C.pad_s or C.pad_n
                pad:SetSizeDelta(116, 22)
            end
        end
    end
    return hint_text
end
-- END SOLO SINGLE ROOT

function M.render_drag_preview(stage, pool, vm, drag, show_fb)
    if not stage or not drag then return end
    local use_vm = vm or last_vm
    local shop_vm = use_vm and use_vm.shop
    if not shop_vm then return end
    local bases = stage:GetChild("UnitBases")
    local sf = stage:GetChild("ShopFront")
    local src_item = drag_offer(shop_vm, drag.kind, drag.index)
    local is_server = use_vm and use_vm.hud and use_vm.hud.authority == "server"
    local can_frz_drag = src_item and not src_item.empty
        and (drag.kind == "pet" or drag.kind == "food" or (drag.kind == "reward" and not is_server))
    local can_sell_drag = drag.kind == "team" and src_item and not src_item.empty
    local is_targeted_food = drag.kind == "food" and src_item and not src_item.empty and not src_item.auto_target

    -- Auto-hide Tooltip while dragging so board and drop zones are 100% unobstructed.
    if sf then
        local tb = opt(sf, "Tooltip")
        vis(tb, false)
        common.render_tooltip_preview(tb, pool, nil)
        render_subject(stage, pool, nil)
    end

    -- Targeted single-pet food stays anchored on its stone pad and projects Steam-style aim reticles + dot arc.
    if is_targeted_food then
        render_food_aim(stage, shop_vm, src_item, drag)
        if pool and drag.tag then
            apply_pool_pose(pool, drag.tag, {
                dx = 0, dy = 0, scaleX = 1.06, scaleY = 1.06, rotZ = 0, flash = 0, opacity = 1, mirrored = false, visible = true,
            })
        end
    else
        common.set_battle_front_mode(stage, "off")
        -- Move dragged portrait smoothly under cursor & bring to front
        if pool and drag.tag and drag.x ~= nil and drag.y ~= nil then
            local key = type(pool.get_key) == "function" and pool.get_key(drag.tag) or nil
            if key then
                local holder = opt(stage:GetChild("PortraitPool"), key)
                if holder and type(holder.SetAsLastSibling) == "function" then pcall(holder.SetAsLastSibling, holder) end
            end
            apply_pool_pose(pool, drag.tag, {
                dx = drag.x - (drag.base_x or 0),
                dy = (drag.y + 14) - (drag.base_y or 0),
                scaleX = 1.12, scaleY = 1.12, rotZ = 0, flash = 0, opacity = 1, mirrored = false, visible = true,
            })
        end
    end

    local hint_text = ""
    -- BEGIN SOLO SINGLE ROOT
    if not is_server then
        hint_text = render_drag_pads(bases, shop_vm, drag, src_item)
    else
    -- END SOLO SINGLE ROOT
    -- BEGIN LEGACY OVERLAY
    for i = 1, 5 do
        local pad = bases and bases:GetChild("TeamPad" .. i)
        if pad then
            local sv = shop_vm.team_slots and shop_vm.team_slots[i]
            local hovered = drag.target_kind == "team" and drag.target_idx == i
            if hovered then
                local is_merge = false
                if src_item and sv and not sv.empty and src_item.id == sv.id and (sv.level or 1) < 3 then
                    if drag.kind == "pet" or drag.kind == "reward" then is_merge = true
                    elseif drag.kind == "team" and drag.index ~= i then is_merge = true end
                end
                pad.imageColor = is_merge and C.pad_m or C.pad_s
                pad:SetSizeDelta(130, 28)
                if drag.kind == "pet" or drag.kind == "reward" then
                    hint_text = is_merge and "松手合体升星" or "松手购买上阵"
                elseif drag.kind == "food" then
                    hint_text = (sv and not sv.empty or (src_item and src_item.auto_target)) and "松手喂食" or "拖到友军身上喂食"
                elseif drag.kind == "team" and drag.index ~= i then
                    hint_text = is_merge and "松手合体升星" or "松手交换站位"
                end
            elseif is_legal_drag_pad(drag, src_item, i, sv, shop_vm.team_size) then
                pad.imageColor = C.pad_legal
                pad:SetSizeDelta(122, 24)
            else
                pad.imageColor = (sv and sv.selected) and C.pad_s or C.pad_n
                pad:SetSizeDelta(116, 22)
            end
        end
    end
    if drag.target_kind == "board" and drag.kind == "food" and src_item and src_item.auto_target then
        hint_text = "松手使用"
    end
    -- END LEGACY OVERLAY
    -- BEGIN SOLO SINGLE ROOT
    end
    -- END SOLO SINGLE ROOT

    -- Strictly contextual unified Freeze / Sell drop zone during drag
    if sf then
        style_ctx_primary(sf, nil)
        if can_frz_drag then
            local hov_frz = drag.target_kind == "freeze"
            local is_frz = src_item.frozen == true
            style_ctx_button(sf, "freeze", {is_frozen = is_frz, hovered = hov_frz})
            if hov_frz then hint_text = is_frz and "松手解冻" or "松手冻结" end
        elseif can_sell_drag then
            local hov_sell = drag.target_kind == "sell"
            local sv = src_item.sell_value or 1
            style_ctx_button(sf, "sell", {sell_val = sv, hovered = hov_sell})
            if hov_sell then hint_text = string.format("松手出售 +%d 金币", sv) end
        else
            style_ctx_button(sf, nil)
        end
        local coach = use_vm and use_vm.coach
        local coach_fallback = (coach and coach.active and (coach.drag_hint or coach.text)) or ""
        local status = room_dock_status(use_vm, show_fb)
        local msg = status or (hint_text ~= "" and hint_text or coach_fallback)
        local is_coach_bar = (not status) and hint_text == "" and coach_fallback ~= ""
        set_toast_visual(sf, msg, is_coach_bar, 0, 0, nil)
    end
end

function M.clear_drag_preview(stage, pool, vm, opts)
    local st = stage or last_stage
    local use_vm = vm or last_vm
    common.set_battle_front_mode(st, "off")
    if pool then
        for i = 1, 5 do
            reset_pool_tag(pool, "team_" .. i, false)
            reset_pool_tag(pool, "pet_" .. i, false)
        end
        for i = 1, 2 do reset_pool_tag(pool, "food_" .. i, false) end
        reset_pool_tag(pool, "reward_1", false)
    end
    if st and use_vm and use_vm.shop then
        local bases = st:GetChild("UnitBases")
        for i = 1, 5 do
            local pad = bases and bases:GetChild("TeamPad" .. i)
            if pad then
                local col, w, h = rest_pad_style(use_vm, use_vm.shop, "team", i, last_food_offset, 0)
                pad.imageColor = col
                pad:SetSizeDelta(w, h)
            end
        end
        local sf = st:GetChild("ShopFront")
        render_tooltip(st, sf, pool, use_vm.shop, last_food_offset
            -- BEGIN SOLO SINGLE ROOT
            , use_vm.coach
            -- END SOLO SINGLE ROOT
        )
        render_dock(st, sf, use_vm, use_vm.shop, opts and opts.show_fb ~= false, last_food_offset)
    end
end

function M.food_slot_count(foods)
    local count = #foods
    while count > 2 and foods[count].empty do count = count - 1 end
    return count
end

local function render_price_pill(lbl, coin_ico, cost, is_coach)
    local n = tonumber(cost)
    local is_free = n ~= nil and n <= 0
    if lbl then
        pcall(function() lbl.bgColor = is_coach and C.price_coach or C.price_bg; lbl.fontColor = C.ink end)
        lbl.text = is_free and "免费" or string.format("%d ", n or 3)
        ivis(lbl, true)
    end
    if coin_ico then ivis(coin_ico, not is_free) end
end

-- R4 Freeze Fidelity: encase frozen shop pets & foods in 3D faceted translucent ice cube (105020).
-- Symmetric with turtle_ui_battle.lua's apply_perk_icon reuse of Offer1..5/FreezeIcon.
local function restore_freeze_icon(node, frozen, is_food)
    if not node then return end
    node:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.ice_cube)
    if is_food then
        node:SetAnchoredPosition(0, 10)
        node:SetSizeDelta(88, 88)
    else
        node:SetAnchoredPosition(0, 8)
        node:SetSizeDelta(96, 96)
    end
    node.imageColor = C.ice_cube_tint
    pcall(node.SetLocalScale, node, 1, 1, 1)
    ivis(node, frozen == true)
end

function M.render(stage, pool, vm, opts)
    opts = opts or {}
    local shop_vm = vm.shop
    if not shop_vm then return end
    local food_offset, show_fb = opts.food_offset or 0, opts.show_fb ~= false
    local bases, team_front = stage:GetChild("UnitBases"), stage:GetChild("TeamFront")
    local offer_front, shop_front = stage:GetChild("OfferFront"), stage:GetChild("ShopFront")
    vis(bases, true); vis(team_front, true)
    vis(offer_front, true); vis(shop_front, true)
    -- Restore ShopFront chrome in case Petpedia reused ShopFront/Tooltip for preview rendering.
    local front_sign = shop_front:GetChild("FrontSign")
    vis(front_sign, true)
    front_sign.text = "战斗"
    for _, name in ipairs({ "BtnRerollCoin", "BtnSellCoin", "ToastBg", "ToastBar", "BtnFoodNextLabel" }) do
        local n = opt(shop_front, name)
        if n and n.SetActive then n:SetActive(true) end
    end
    common.set_btn_vis(shop_front, "BtnReroll", true)
    common.set_btn_vis(shop_front, "BtnBattle", true)
    local shelf_sign = opt(shop_front, "ShelfSign")
    if shelf_sign then ivis(shelf_sign, false) end

    local total_foods = M.food_slot_count(shop_vm.foods or {})
    local has_more_foods = total_foods > 2
    if not has_more_foods or food_offset >= total_foods then food_offset = 0 end
    local rw_count, rw = #(shop_vm.rewards or {}), shop_vm.rewards and shop_vm.rewards[1]
    local rw_active = rw ~= nil and not rw.empty

    if pool.begin_frame then
        local keep = {}
        for i = 1, 5 do
            local sv = shop_vm.team_slots and shop_vm.team_slots[i]
            if sv and not sv.empty then keep["team_" .. i] = true end
            local pv = shop_vm.pets and shop_vm.pets[i]
            if pv and not pv.empty then keep["pet_" .. i] = true end
        end
        if rw_active then keep["reward_1"] = true end
        for i = 1, 2 do
            local fv = shop_vm.foods and shop_vm.foods[food_offset + i]
            if fv and not fv.empty then keep["food_" .. i] = true end
        end
        pool.begin_frame("shop", keep)
    else
        pool.clear_all()
    end

    local ty = common.COORDS.shop_team_y
    for i = 1, 5 do
        local x, slot_vm = common.COORDS.shop_team_x[i], shop_vm.team_slots[i]
        local pad, card = bases:GetChild("TeamPad" .. i), team_front:GetChild("Team" .. i)
        -- Restore circle shadow pad after Petpedia tab-plate reuse (100002 — NEVER set .imageType!)
        if pad and pad.SetImage and Enum and Enum.ImageSource then
            pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
        end
        local pad_col, pad_w, pad_h = rest_pad_style(vm, shop_vm, "team", i, food_offset, 0)
        pad:SetAnchoredPosition(x, ty - 22); pad:SetSizeDelta(pad_w, pad_h); ivis(pad, true)
        pad.imageColor = pad_col
        card:SetAnchoredPosition(x, ty); vis(card, true); card:GetChild("Hit"):SetActive(true)
        if slot_vm and not slot_vm.empty then
            local lv = card:GetChild("LvPill")
            lv:SetAnchoredPosition(0, 62); lv:SetSizeDelta(104, 40)
            pcall(function() lv.bgColor = C.lv_dark_bg; lv.fontColor = C.lv_gold end)
            ivis(lv, true)
            lv.text = common.level_text(slot_vm.level, slot_vm.xp)
            show_slot_stats(card, true); apply_badge_geom(card, SLOT_BADGE_GEOM)
            common.set_stat_val(card:GetChild("AtkVal"), slot_vm.attack or 1)
            common.set_stat_val(card:GetChild("HpVal"), slot_vm.health or 1)
            local perk_ico = opt(card, "PerkIcon")
            if perk_ico then
                local pid = slot_vm.perk and common.PERK_ICON_ID and common.PERK_ICON_ID[slot_vm.perk] or nil
                if pid then
                    perk_ico:SetImage(Enum.ImageSource.StaticReference, pid)
                    perk_ico:SetAnchoredPosition(-38, 32); perk_ico:SetSizeDelta(26, 26)
                    perk_ico.imageColor = C.white; pcall(perk_ico.SetLocalScale, perk_ico, 1, 1, 1)
                    ivis(perk_ico, true)
                else
                    ivis(perk_ico, false)
                end
            end
            pool.place("team_" .. i, slot_vm.art_id, slot_vm.art_kind, x, ty + 8, {scale = 2.28, mirrored = false})
        else
            ivis(card:GetChild("LvPill"), false)
            ivis(opt(card, "PerkIcon"), false)
            show_slot_stats(card, false)
        end
    end

    local sy = common.COORDS.shop_shelf_y
    for i = 1, 5 do
        local x, offer = common.COORDS.shop_offer_x[i], shop_vm.pets[i]
        local frame, paper, card = bases:GetChild("OfferFrame" .. i), opt(bases, "OfferPaper" .. i), offer_front:GetChild("Offer" .. i)
        local active = offer ~= nil and not offer.empty
        -- Cardless shop: stone stepping pad (IMG.circle 100002 — NEVER set .imageType!)
        frame:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
        local pad_col, pad_w, pad_h, is_coach = rest_pad_style(vm, shop_vm, "pet", i, food_offset, 0)
        frame:SetAnchoredPosition(x, sy - 22); frame:SetSizeDelta(pad_w, pad_h)
        ivis(frame, active)
        if paper then ivis(paper, false) end
        card:SetAnchoredPosition(x, sy); vis(card, active)
        if active then
            card:GetChild("Hit"):SetActive(true)
            frame.imageColor = pad_col
            local tl, tr = card:GetChild("TopLeft"), card:GetChild("TopRight")
            tl:SetAnchoredPosition(-32, 58); tl:SetSizeDelta(36, 34)
            tr:SetAnchoredPosition(28, 58); tr:SetSizeDelta(48, 34)
            local t_txt, t_col = common.tier_badge_info(offer.tier)
            pcall(function() tl.bgColor = t_col; tl.fontColor = C.cream end)
            ivis(tl, true); tl.text = t_txt
            render_price_pill(tr, opt(card, "CoinIcon"), offer.cost, is_coach)
            restore_freeze_icon(opt(card, "FreezeIcon"), offer.frozen, false)
            show_slot_stats(card, true); apply_badge_geom(card, SLOT_BADGE_GEOM)
            common.set_stat_val(card:GetChild("AtkVal"), offer.attack or 1)
            common.set_stat_val(card:GetChild("HpVal"), offer.health or 1)
            pool.place("pet_" .. i, offer.art_id, offer.art_kind, x, sy + 8, {scale = 2.18, mirrored = false})
        end
    end

    -- Place reward_1 (44L) before food_1..2 (<=20L) so all 11x44L animal slots are claimed before foods.
    local rw_frame, rw_paper, rw_card = bases:GetChild("RewardFrame"), opt(bases, "RewardPaper"), offer_front:GetChild("Reward1")
    if rw_frame and rw_frame.SetImage and Enum and Enum.ImageSource then
        rw_frame:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
    end
    ivis(rw_frame, rw_active); vis(rw_card, rw_active)
    if rw_card then rw_card:SetAnchoredPosition(common.COORDS.shop_reward_x, sy) end
    if rw_paper then ivis(rw_paper, false) end
    if rw_active then
        local rw_hit = opt(rw_card, "Hit")
        if rw_hit then rw_hit:SetActive(true) end
        local pad_col, pad_w, pad_h, is_coach = rest_pad_style(vm, shop_vm, "reward", 1, food_offset, 0)
        rw_frame:SetAnchoredPosition(common.COORDS.shop_reward_x, sy - 22)
        rw_frame:SetSizeDelta(pad_w, pad_h)
        rw_frame.imageColor = pad_col
        local rw_cost = tonumber(rw.cost) or 0
        local rw_free = rw_cost <= 0
        local tag = rw_card:GetChild("TopTag")
        tag:SetAnchoredPosition(rw_free and 0 or -10, 58)
        if tag.SetSizeDelta then tag:SetSizeDelta(rw_free and 96 or 76, 34) end
        pcall(function() tag.bgColor = is_coach and C.price_coach or C.price_bg; tag.fontColor = C.ink end)
        if rw_free then
            tag.text = rw_count > 1 and string.format(" 奖×%d  免费", rw_count) or " 奖励  免费"
        else
            tag.text = rw_count > 1 and string.format(" 奖×%d %d", rw_count, rw_cost)
                or string.format(" 奖励 %d", rw_cost)
        end
        ivis(tag, true)
        local coin = opt(rw_card, "CoinIcon")
        if coin then coin:SetAnchoredPosition(38, 58) end
        ivis(coin, not rw_free)
        show_slot_stats(rw_card, true); apply_badge_geom(rw_card, SLOT_BADGE_GEOM)
        common.set_stat_val(rw_card:GetChild("AtkVal"), rw.attack or 1)
        common.set_stat_val(rw_card:GetChild("HpVal"), rw.health or 1)
        pool.place("reward_1", rw.art_id, "pet", common.COORDS.shop_reward_x, sy + 8, {scale = 2.18, mirrored = false})
    end

    local btn_fnext_lbl, btn_fnext_hit = shop_front:GetChild("BtnFoodNextLabel"), shop_front:GetChild("BtnFoodNextHit")
    ivis(btn_fnext_lbl, has_more_foods)
    vis(btn_fnext_hit, has_more_foods)
    if has_more_foods then
        btn_fnext_lbl.text = "切换食物 ›"
        local need_page = coach_food_needs_page(vm.coach, food_offset)
        pcall(function()
            btn_fnext_lbl.bgColor = need_page and C.pad_coach or C.btn_parch
            btn_fnext_lbl.fontColor = C.ink
        end)
    end
    for i = 1, 2 do
        local x, offer = common.COORDS.shop_food_x[i], shop_vm.foods[food_offset + i]
        local frame, paper, card = bases:GetChild("FoodFrame" .. i), opt(bases, "FoodPaper" .. i), offer_front:GetChild("Food" .. i)
        local active = offer ~= nil and not offer.empty
        if frame and frame.SetImage and Enum and Enum.ImageSource then
            frame:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
        end
        ivis(frame, active); vis(card, active)
        if paper then ivis(paper, false) end
        if active then
            local pad_col, pad_w, pad_h, is_coach = rest_pad_style(vm, shop_vm, "food", i, food_offset, 0)
            frame:SetAnchoredPosition(x, sy - 22); frame:SetSizeDelta(pad_w, pad_h)
            frame.imageColor = pad_col
            render_price_pill(card:GetChild("TopRight"), opt(card, "CoinIcon"), offer.cost, is_coach)
            restore_freeze_icon(opt(card, "FreezeIcon"), offer.frozen, true)
            pool.place("food_" .. i, offer.art_id, "food", x, sy + 10, {scale = 2.05, mirrored = false})
        end
    end

    if pool.end_frame then pool.end_frame() end
    render_tooltip(stage, shop_front, pool,
        -- BEGIN SOLO SINGLE ROOT
        not opts.overlay_open and
        -- END SOLO SINGLE ROOT
        shop_vm, food_offset
        -- BEGIN SOLO SINGLE ROOT
        , vm.coach
        -- END SOLO SINGLE ROOT
    )
    render_dock(stage, shop_front, vm, shop_vm, show_fb, food_offset)
    local sel = shop_vm.selection
    local sel_food = (not opts.overlay_open) and (not vm.waiting_opponent) and (not vm.battle_starting)
        and sel and sel.kind == "food" and shop_vm.foods and shop_vm.foods[sel.index] or nil
    if sel_food then
        render_food_aim(stage, shop_vm, sel_food, nil)
    else
        common.set_battle_front_mode(stage, "off")
    end
    last_stage, last_vm, last_food_offset, ghost_placed = stage, vm, food_offset, {}
    if M.has_active_juice() then M.tick_juice(stage, pool, vm, 0) end
end

function M.refresh_tooltip(stage, pool, vm, opts)
    opts = opts or {}
    local st = stage or last_stage
    local use_vm = vm or last_vm
    local shop_vm = use_vm and use_vm.shop
    if not st or not shop_vm then return end
    local sf = opt(st, "ShopFront")
    if sf then
        render_tooltip(st, sf, pool,
            -- BEGIN SOLO SINGLE ROOT
            not opts.overlay_open and
            -- END SOLO SINGLE ROOT
            shop_vm, last_food_offset
            -- BEGIN SOLO SINGLE ROOT
            , use_vm.coach
            -- END SOLO SINGLE ROOT
        )
    end
    local sel = shop_vm.selection
    local sel_food = (not opts.overlay_open) and (not use_vm.waiting_opponent) and (not use_vm.battle_starting)
        and sel and sel.kind == "food" and shop_vm.foods and shop_vm.foods[sel.index] or nil
    if sel_food then
        render_food_aim(st, shop_vm, sel_food, nil)
    elseif not opts.keep_aim then
        common.set_battle_front_mode(st, "off")
    end
end

return M
