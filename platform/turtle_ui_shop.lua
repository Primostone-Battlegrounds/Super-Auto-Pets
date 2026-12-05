-- Shop view renderer, click/drag interaction controller, 3-step novice coach highlights,
-- near-object compact Tooltip, cardless stone stepping pads & native shop micro-animation driver.
local common = require("turtle_ui_common")
local shop_juice = require("turtle_shop_juice")

local M = {}
local T = common.THEME

local C = {
    pad_n = common.hex(T.pad_stone),
    pad_legal = common.hex(T.pad_legal),
    pad_s = common.hex(T.pad_selected),
    pad_m = common.hex("#6FD65C"),
    pad_coach = common.hex(T.pad_coach or "#FFB830"),
    pad_coach_hi = common.hex(T.pad_coach_hi or "#FFE27A"),
    pad_coach_static = common.hex("#FFC43D"),
    frm_g = common.hex(T.slot_selected),
    pap_w = common.hex(T.pad_stone),
    pap_f = common.hex(T.parchment_frozen),
    pap_r = common.hex(T.slot_reward),
    hud_light = common.hex(T.hud_badge_bg or "#F4F4F1", 255),
    hud_dark = common.hex(T.float_dark or "#22344A", 184),
    orange_btn = common.hex(T.orange_primary or "#FF7C18", 255),
    orange_ink = common.hex(T.orange_ink or "#632708", 255),
    action_green = common.hex(T.action_green or "#46A826", 255),
    action_blue = common.hex(T.action_blue or "#3DAEE8", 255),
    action_blue_deep = common.hex("#207CB0", 255),
    battle_coach = common.hex(T.cta_battle_coach or "#FF9E2C"),
    action_red = common.hex(T.action_red or "#E53935", 255),
    action_gold = common.hex(T.action_gold or "#FFB81C", 255),
    lv_dark_bg = common.hex(T.lv_dark_bg or "#1A1410", 210),
    lv_gold = common.hex(T.lv_gold or "#FFD34E"),
    plate_native = common.hex("#FFFFFF"),
    plate_hover = common.hex("#FFF2C8"),
    plate_dis = common.hex(T.cta_disabled or "#A09A92", 215),
    btn_parch = common.hex(T.secondary_cream or "#FFF4DA"),
    btn_dis = common.hex(T.cta_disabled),
    btn_dis_ink = common.hex(T.cta_disabled_ink),
    ink = common.hex(T.ink),
    cream = common.hex(T.cream),
    white = common.hex("#FFFFFF"),
    ice_cube_tint = common.hex("#9BE3FF", 185),
    ice_flake_tint = common.hex("#E5F8FF"),
    parch = common.hex(T.parchment),
    toast_bg = common.hex(T.parchment_gold or "#FFE8A3", 240),
    toast_coach = common.hex("#FFE8A3", 246),
    clear_bg = common.rgba(0, 0, 0, 0),
    price_bg = common.hex("#FFE7AE", 245),
    price_coach = common.hex(T.price_coach or "#FFD45C", 252),
    coin_on = common.hex("#FFFFFF"),
    coin_off = common.hex("#B8ADA0"),
    aim_white_ret = common.hex("#FFFFFF", 215),
    aim_white_ret_sub = common.hex("#FFFFFF", 170),
    aim_white_dot = common.hex("#FFFFFF", 235),
    aim_black = common.hex("#1E1814", 255),
}

local STAT_NODES = {"AtkFace", "AtkVal", "HpRim", "HpFace", "HpVal"}
local HUD_SHOP_ONLY = {"GoldIcon", "GoldVal", "WinsBg", "RoundBg"}
local SLOT_BADGE_GEOM = {
    {"AtkFace", -30, -44, 38, 38}, {"AtkVal", -30, -43},
    {"HpFace", 30, -44, 36, 34}, {"HpVal", 30, -43},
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
    for i = 1, #STAT_NODES do common.set_img_vis(common.opt_child(slot, STAT_NODES[i]), visible) end
end
local function apply_badge_geom(card, geom)
    for j = 1, #geom do
        local g = geom[j]
        local n = common.opt_child(card, g[1])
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
    local bg = common.opt_child(sf, "ToastBg")
    local show = msg ~= nil and msg ~= ""
    local tx = toast_base_x + (dx or 0)
    local ty = (is_coach and 254 or 202) + (lift or 0)
    toast:SetAnchoredPosition(tx, ty)
    if toast.SetSizeDelta then toast:SetSizeDelta(math.max(120, toast_width - 24), 48) end
    if bg then
        bg:SetAnchoredPosition(tx, ty)
        if bg.SetSizeDelta then bg:SetSizeDelta(toast_width, 48) end
        common.set_img_vis(bg, show)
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
    common.set_img_vis(toast, show)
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
    for _, nm in ipairs({"BtnBattleBg", "BtnBattleLabel"}) do
        local n = common.opt_child(sf, nm)
        if n then pcall(n.SetLocalScale, n, 1, 1, 1) end
    end
    battle_coach_scaled = false
end

function M.tick_coach(stage, vm, clock, battle_pop_active)
    local st, use_vm = stage or last_stage, vm or last_vm
    if not st or not use_vm or use_vm.screen ~= "shop" then return end
    local sf = common.opt_child(st, "ShopFront")
    local coach = use_vm.coach
    if not coach or not coach.active or coach_reduce_flash(use_vm) then
        reset_battle_coach_scale(sf)
        return
    end
    local p = 0.5 + 0.5 * math.sin((clock or 0) * 4.2)
    local bases = common.opt_child(st, "UnitBases")
    local shop_vm = use_vm.shop
    local tk = coach.target_kind
    if tk == "battle" and sf and not battle_pop_active then
        local sc = 1.0 + 0.035 * p
        for _, nm in ipairs({"BtnBattleBg", "BtnBattleLabel"}) do
            local n = common.opt_child(sf, nm)
            if n then pcall(n.SetLocalScale, n, sc, sc, 1) end
        end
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
        reset_battle_coach_scale(common.opt_child(st, "ShopFront"))
    end
    dirty_slots, ghost_placed, pending_sound, toast_dirty = {}, {}, nil, false
end

function M.render_hud(stage, vm)
    local hud, h = stage:GetChild("TopHud"), vm.hud
    if not h or (vm.screen ~= "shop" and vm.screen ~= "battle") then common.set_vis(hud, false); return end
    common.set_vis(hud, true)
    local in_shop = vm.screen == "shop"

    for i = 1, #HUD_SHOP_ONLY do
        local n = common.opt_child(hud, HUD_SHOP_ONLY[i])
        if n then common.set_img_vis(n, in_shop) end
    end

    if in_shop then
        -- Restore TopHud light HUD badges (#F4F4F1) to Baton 2 top-bar coordinates (battle moves GoldBg/LivesBg to bottom)
        local gbg = common.opt_child(hud, "GoldBg")
        if gbg then gbg:SetAnchoredPosition(-568, -5); gbg:SetSizeDelta(104, 52); gbg.imageColor = C.hud_light; common.set_img_vis(gbg, true) end
        local lbg = common.opt_child(hud, "LivesBg")
        if lbg then lbg:SetAnchoredPosition(-449, -5); lbg:SetSizeDelta(114, 52); lbg.imageColor = C.hud_light; common.set_img_vis(lbg, true) end
        local wbg = common.opt_child(hud, "WinsBg")
        if wbg then wbg:SetAnchoredPosition(-321, -5); wbg:SetSizeDelta(122, 52); wbg.imageColor = C.hud_light; common.set_img_vis(wbg, true) end
        local rbg = common.opt_child(hud, "RoundBg")
        if rbg then rbg:SetAnchoredPosition(-196, -5); rbg:SetSizeDelta(108, 52); rbg.imageColor = C.hud_light; common.set_img_vis(rbg, true) end

        local gval = hud:GetChild("GoldVal")
        gval.text = tostring(h.gold or 0)
        pcall(function() gval.fontColor = C.ink end)

        local lives = h.lives or 0
        local lv_node = common.opt_child(hud, "LivesVal")
        if lv_node then lv_node.text = tostring(lives) end
        for i = 1, common.LIFE_HEART_SLOTS do
            common.set_life_heart(stage, i, i <= lives, -485 + (i - 1) * 18, 317, 16)
        end

        local wico, wval = common.opt_child(hud, "WinsIcon"), hud:GetChild("WinsVal")
        if wico then wico:SetAnchoredPosition(-358, -5); common.set_img_vis(wico, true) end
        wval:SetAnchoredPosition(-306, -5); wval:SetSizeDelta(76, 36); common.set_img_vis(wval, true)
        pcall(function() wval.fontColor = C.ink end)
        wval.text = h.wins_unknown and "—" or (h.mode == "arena"
            and string.format("%d/%d", h.wins or 0, h.max_wins or 10) or tostring(h.wins or 0))

        local rico, rval = common.opt_child(hud, "RoundIcon"), hud:GetChild("RoundVal")
        if rico then rico:SetAnchoredPosition(-228, -5); common.set_img_vis(rico, true) end
        rval:SetAnchoredPosition(-180, -5); rval:SetSizeDelta(68, 36); common.set_img_vis(rval, true)
        pcall(function() rval.fontColor = C.ink end)
        rval.text = string.format("第%d轮", h.round or 1)
    else
        -- In battle, TopHud/GoldBg, LivesBg, RoundIcon/Val, WinsIcon/Val are driven by turtle_ui_battle.lua!
        common.set_img_vis(common.opt_child(hud, "LivesVal"), false)
    end

    local has_standings = h.mode ~= "arena"
    common.set_btn_vis(hud, "BtnStandings", in_shop and has_standings)
    if in_shop and has_standings then
        local my_rank = 1
        for _, row in ipairs(vm.standings or {}) do if row.is_self then my_rank = row.rank or 1; break end end
        local rank_ico = common.opt_child(hud, "BtnStandingsRankIcon")
        local alive_ico = common.opt_child(hud, "BtnStandingsAliveIcon")
        local lbl = common.opt_child(hud, "BtnStandingsLabel")
        if alive_ico then common.set_img_vis(alive_ico, true) end
        if rank_ico then common.set_img_vis(rank_ico, false) end
        if lbl then
            common.set_img_vis(lbl, false)
            lbl.text = h.mode == "solo_room"
                and string.format("%d #%d", h.alive_count or 1, my_rank)
                or string.format("%d 1v1", h.alive_count or 2)
        end
    end
    common.set_btn_vis(hud, "BtnCodex", in_shop)
end

-- Fixed Upper-Right Skill Detail Card (Baton 2 O2 / R2.1):
-- Always anchored at (424, 58) with fixed size (400 x 212). Never moves, never resizes, never hides FrontSign!
local function render_tooltip(shop_front, pool, shop_vm)
    local tip_box, tip = shop_front:GetChild("Tooltip"), shop_vm and shop_vm.tooltip
    local tc = common.COORDS.shop_tooltip
    tip_box:SetAnchoredPosition(tc.x, tc.y)
    if tip_box.SetSizeDelta then tip_box:SetSizeDelta(tc.w, tc.h) end
    local paper = common.opt_child(tip_box, "Paper")
    if paper then
        paper:SetAnchoredPosition(0, 0)
        if paper.SetSizeDelta then paper:SetSizeDelta(tc.w, tc.h) end
    end
    if not tip then
        common.set_vis(tip_box, false)
        common.render_tooltip_preview(tip_box, pool, nil)
        return
    end
    common.set_vis(tip_box, true)
    if paper then common.set_img_vis(paper, true) end

    local has_preview = tip.preview ~= nil
    local header_y = 82
    local body_y = has_preview and 26 or -14
    local body_h = has_preview and 74 or 146

    local hdr = tip_box:GetChild("Header")
    local sub = tip.kind == "food" and "食物" or (tip.trigger_label or "")
    local perk_str = tip.perk and (" [" .. tip.perk.name .. "]") or ""
    hdr:SetAnchoredPosition(-54, header_y)
    if hdr.SetSizeDelta then hdr:SetSizeDelta(264, 38) end
    hdr.text = (tip.name or "") .. (sub ~= "" and ("  " .. sub) or "") .. perk_str
    common.set_img_vis(hdr, true)

    -- Hide duplicate sell coin icon/val on squad pets (bottom centered Sell button is sole sell CTA)
    local t_txt, t_col = common.tier_badge_info(tip.tier, tip.entry_kind, tip.generated, tip.rare)
    local is_free, coin_str = false, nil
    if tip.kind ~= "team" and tip.cost ~= nil then
        if (tonumber(tip.cost) or 0) <= 0 then
            is_free, coin_str = true, "免费"
        else
            coin_str = tostring(tip.cost)
        end
    end
    local tval = common.opt_child(tip_box, "TipTierVal")
    local cico, cval = common.opt_child(tip_box, "TipCoinIcon"), common.opt_child(tip_box, "TipCoinVal")
    local tx = coin_str and 104 or 162
    if tval then
        tval:SetAnchoredPosition(tx, header_y)
        if tval.SetSizeDelta then tval:SetSizeDelta(54, 34) end
        tval.text = t_txt
        pcall(function() tval.bgColor = t_col; tval.fontColor = C.cream end)
        common.set_img_vis(tval, true)
    end
    if cico then
        cico:SetAnchoredPosition(144, header_y)
        if cico.SetSizeDelta then cico:SetSizeDelta(20, 20) end
        common.set_img_vis(cico, coin_str ~= nil and not is_free)
    end
    if cval then
        common.set_img_vis(cval, coin_str ~= nil)
        if coin_str then
            cval:SetAnchoredPosition(is_free and 160 or 172, header_y)
            if cval.SetSizeDelta then cval:SetSizeDelta(44, 34) end
            cval.text = coin_str
        end
    end

    local lines = {}
    local raw_desc = tip.active_desc or tip.desc_lv1 or ""
    if tip.kind ~= "food" and sub ~= "" then
        raw_desc = common.strip_leading_trigger(raw_desc, sub)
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

    local body = tip_box:GetChild("Body")
    body:SetAnchoredPosition(0, body_y)
    if body.SetSizeDelta then body:SetSizeDelta(376, body_h) end
    body.text = table.concat(lines, "\n")
    common.set_img_vis(body, true)

    if has_preview then
        common.render_tooltip_preview(tip_box, pool, tip.preview, {y = -56, width = 376, height = 84})
    else
        common.render_tooltip_preview(tip_box, pool, nil)
    end
end

local function style_ctx_primary(shop_front, spec)
    local active = spec ~= nil
    common.set_btn_vis(shop_front, "BtnCtxPrimary", active)
    local bg = common.opt_child(shop_front, "BtnCtxPrimaryBg")
    local lbl = common.opt_child(shop_front, "BtnCtxPrimaryLabel")
    local hit_n = common.opt_child(shop_front, "BtnCtxPrimaryHit")
    if not active then
        if lbl then lbl.text = "" end
        return
    end
    local cx, cy = spec.x, spec.y
    local cw, ch = spec.w or 216, spec.h or 60
    if bg then
        common.set_plate_image(bg, common.ICON_ID.white_plate, spec.color or C.action_green)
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
        lbl.text = spec.text or ""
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
    local ctx_ico = common.opt_child(shop_front, "BtnSellCoin")
    common.set_img_vis(ctx_ico, active)
    local bg = common.opt_child(shop_front, "BtnCtxActionBg")
    local lbl = common.opt_child(shop_front, "BtnCtxActionLabel")
    local hit_n = common.opt_child(shop_front, "BtnCtxActionHit")
    if bg then
        bg:SetAnchoredPosition(cx, cy)
        if bg.SetSizeDelta then bg:SetSizeDelta(cw, ch) end
    end
    if hit_n then
        hit_n:SetAnchoredPosition(cx, cy)
        if hit_n.SetSizeDelta then hit_n:SetSizeDelta(cw, ch) end
    end
    if not active then
        if bg then common.set_plate_image(bg, common.ICON_ID.white_plate, C.action_blue) end
        if lbl then
            lbl:SetAnchoredPosition(cx, cy + 1)
            lbl.text = ""
        end
        return
    end
    local hovered = opts.hovered == true
    if mode == "freeze" then
        local is_frozen = opts.is_frozen == true
        local col = hovered and C.plate_hover or (is_frozen and C.action_blue_deep or C.action_blue)
        if bg then common.set_plate_image(bg, common.ICON_ID.white_plate, col) end
        if lbl then
            lbl:SetAnchoredPosition(cx + 14, cy + 1)
            if lbl.SetSizeDelta then lbl:SetSizeDelta(cw - 44, ch - 4) end
            lbl.text = is_frozen and "解冻" or "冻结"
            pcall(function() lbl.fontColor = C.cream end)
        end
        if ctx_ico then
            if ctx_ico.SetImage and Enum and Enum.ImageSource then
                ctx_ico:SetImage(Enum.ImageSource.StaticReference,
                    is_frozen and common.ICON_ID.snowflake or common.ICON_ID.ice_flake)
            end
            ctx_ico:SetAnchoredPosition(cx - 56, cy)
            ctx_ico.imageColor = is_frozen and C.ice_flake_tint or C.white
        end
    elseif mode == "sell" then
        local sell_val = opts.sell_val or 1
        if bg then common.set_plate_image(bg, common.ICON_ID.white_plate, hovered and C.plate_hover or C.action_red) end
        if lbl then
            lbl:SetAnchoredPosition(cx + 14, cy + 1)
            if lbl.SetSizeDelta then lbl:SetSizeDelta(cw - 44, ch - 4) end
            lbl.text = string.format("出售 +%d", sell_val)
            pcall(function() lbl.fontColor = C.cream end)
        end
        if ctx_ico then
            if ctx_ico.SetImage and Enum and Enum.ImageSource then
                ctx_ico:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.coin)
            end
            ctx_ico:SetAnchoredPosition(cx - 62, cy)
            ctx_ico.imageColor = C.white
        end
    end
end

local function render_dock(stage, shop_front, vm, shop_vm, show_fb, food_offset)
    local coach = vm and vm.coach or nil
    local coach_active = coach ~= nil and coach.active == true and coach.text and coach.text ~= ""
    local coach_battle = coach_active and coach.target_kind == "battle"

    local sel = shop_vm.selection
    local reroll_bg = shop_front:GetChild("BtnRerollBg")
    local reroll_lbl = shop_front:GetChild("BtnRerollLabel")
    reroll_bg.imageColor = shop_vm.can_reroll and C.orange_btn or C.plate_dis
    reroll_lbl.text = "刷新 1"
    pcall(function() reroll_lbl.fontColor = shop_vm.can_reroll and C.orange_ink or C.btn_dis_ink end)
    local rr_coin = common.opt_child(shop_front, "BtnRerollCoin")
    if rr_coin then common.set_img_vis(rr_coin, true); rr_coin.imageColor = shop_vm.can_reroll and C.coin_on or C.coin_off end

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
    local b_bg = shop_front:GetChild("BtnBattleBg")
    local b_lbl = shop_front:GetChild("BtnBattleLabel")
    b_lbl.text = syncing and "等待同步…"
        or (starting and STARTING_TEXT or (waiting and "等待对手…" or "结束回合"))
    b_bg.imageColor = battle_ready and (coach_battle and C.battle_coach or C.orange_btn) or C.plate_dis
    if not (battle_ready and coach_battle) then
        reset_battle_coach_scale(shop_front)
    end
    pcall(function() b_lbl.fontColor = battle_ready and C.orange_ink or C.btn_dis_ink end)
    shop_front:GetChild("BtnBattleHit"):SetActive(not starting and not syncing)

    local show_skip = coach_active and coach.can_skip == true
    common.set_btn_vis(shop_front, "BtnCoachSkip", show_skip)
    local skip_lbl = common.opt_child(shop_front, "BtnCoachSkipLabel")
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
    local probe = drag_info or {kind = "food"}
    local valid_slots, valid_count = {}, 0
    for i = 1, 5 do
        local sv = shop_vm.team_slots and shop_vm.team_slots[i]
        if is_legal_drag_pad(probe, food_item, i, sv, shop_vm.team_size) then
            valid_slots[i] = true
            valid_count = valid_count + 1
        end
    end
    if valid_count == 0 then
        common.set_battle_front_mode(stage, "off")
        return false
    end
    common.set_battle_front_mode(stage, "shop_aim")
    local bf = common.opt_child(stage, "BattleFront")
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
        local n = common.opt_child(bf, common.AIM_RETICLE_NAMES[i])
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
                common.set_img_vis(n, true)
            else
                common.set_img_vis(n, false)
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
            local n = common.opt_child(bf, common.AIM_DOT_NAMES[k])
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
                common.set_img_vis(n, true)
            end
        end
    else
        for k = 1, 10 do common.set_img_vis(common.opt_child(bf, common.AIM_DOT_NAMES[k]), false) end
    end
    return true
end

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
        local tb = common.opt_child(sf, "Tooltip")
        common.set_vis(tb, false)
        common.render_tooltip_preview(tb, pool, nil)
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
                local holder = common.opt_child(stage:GetChild("PortraitPool"), key)
                if holder and type(holder.SetAsLastSibling) == "function" then pcall(holder.SetAsLastSibling, holder) end
            end
            apply_pool_pose(pool, drag.tag, {
                dx = drag.x - (drag.base_x or 0),
                dy = (drag.y + 14) - (drag.base_y or 0),
                scaleX = 1.12, scaleY = 1.12, rotZ = 0, flash = 0, opacity = 1, mirrored = false, visible = true,
            })
        end
    end

    -- Highlight legal target pads gently and hovered target pad brightly (green for merge, gold for place/swap/feed)
    local hint_text = ""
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
        render_tooltip(sf, pool, use_vm.shop, last_food_offset)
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
        common.set_img_vis(lbl, true)
    end
    if coin_ico then common.set_img_vis(coin_ico, not is_free) end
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
    common.set_img_vis(node, frozen == true)
end

function M.render(stage, pool, vm, opts)
    opts = opts or {}
    local shop_vm = vm.shop
    if not shop_vm then return end
    local food_offset, show_fb = opts.food_offset or 0, opts.show_fb ~= false
    local bases, team_front = stage:GetChild("UnitBases"), stage:GetChild("TeamFront")
    local offer_front, shop_front = stage:GetChild("OfferFront"), stage:GetChild("ShopFront")
    common.set_vis(bases, true); common.set_vis(team_front, true)
    common.set_vis(offer_front, true); common.set_vis(shop_front, true)
    -- Restore ShopFront chrome in case Petpedia reused ShopFront/Tooltip for preview rendering.
    local front_sign = shop_front:GetChild("FrontSign")
    common.set_vis(front_sign, true)
    front_sign.text = vm.team_name and (vm.team_name .. " 前排") or "我方前排"
    for _, name in ipairs({ "BtnRerollCoin", "BtnSellCoin", "ToastBg", "ToastBar", "BtnFoodNextLabel" }) do
        local n = common.opt_child(shop_front, name)
        if n and n.SetActive then n:SetActive(true) end
    end
    common.set_btn_vis(shop_front, "BtnReroll", true)
    common.set_btn_vis(shop_front, "BtnBattle", true)
    local shelf_sign = common.opt_child(shop_front, "ShelfSign")
    if shelf_sign then common.set_img_vis(shelf_sign, false) end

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
        pad:SetAnchoredPosition(x, ty - 22); pad:SetSizeDelta(pad_w, pad_h); common.set_img_vis(pad, true)
        pad.imageColor = pad_col
        card:SetAnchoredPosition(x, ty); common.set_vis(card, true); card:GetChild("Hit"):SetActive(true)
        if slot_vm and not slot_vm.empty then
            local lv = card:GetChild("LvPill")
            lv:SetAnchoredPosition(0, 62); lv:SetSizeDelta(78, 34)
            pcall(function() lv.bgColor = C.lv_dark_bg; lv.fontColor = C.lv_gold end)
            common.set_img_vis(lv, true)
            lv.text = common.level_text(slot_vm.level, slot_vm.xp)
            show_slot_stats(card, true); apply_badge_geom(card, SLOT_BADGE_GEOM)
            card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(slot_vm.attack or 1), tostring(slot_vm.health or 1)
            local perk_ico = common.opt_child(card, "PerkIcon")
            if perk_ico then
                local pid = slot_vm.perk and common.PERK_ICON_ID and common.PERK_ICON_ID[slot_vm.perk] or nil
                if pid then
                    perk_ico:SetImage(Enum.ImageSource.StaticReference, pid)
                    perk_ico:SetAnchoredPosition(-38, 32); perk_ico:SetSizeDelta(26, 26)
                    perk_ico.imageColor = C.white; pcall(perk_ico.SetLocalScale, perk_ico, 1, 1, 1)
                    common.set_img_vis(perk_ico, true)
                else
                    common.set_img_vis(perk_ico, false)
                end
            end
            pool.place("team_" .. i, slot_vm.art_id, slot_vm.art_kind, x, ty + 8, {scale = 2.28, mirrored = false})
        else
            common.set_img_vis(card:GetChild("LvPill"), false)
            common.set_img_vis(common.opt_child(card, "PerkIcon"), false)
            show_slot_stats(card, false)
        end
    end

    local sy = common.COORDS.shop_shelf_y
    for i = 1, 5 do
        local x, offer = common.COORDS.shop_offer_x[i], shop_vm.pets[i]
        local frame, paper, card = bases:GetChild("OfferFrame" .. i), common.opt_child(bases, "OfferPaper" .. i), offer_front:GetChild("Offer" .. i)
        local active = offer ~= nil and not offer.empty
        -- Cardless shop: stone stepping pad (IMG.circle 100002 — NEVER set .imageType!)
        frame:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
        local pad_col, pad_w, pad_h, is_coach = rest_pad_style(vm, shop_vm, "pet", i, food_offset, 0)
        frame:SetAnchoredPosition(x, sy - 22); frame:SetSizeDelta(pad_w, pad_h)
        common.set_img_vis(frame, active)
        if paper then common.set_img_vis(paper, false) end
        card:SetAnchoredPosition(x, sy); common.set_vis(card, active)
        if active then
            card:GetChild("Hit"):SetActive(true)
            frame.imageColor = pad_col
            local tl, tr = card:GetChild("TopLeft"), card:GetChild("TopRight")
            tl:SetAnchoredPosition(-32, 58); tl:SetSizeDelta(36, 34)
            tr:SetAnchoredPosition(28, 58); tr:SetSizeDelta(48, 34)
            local t_txt, t_col = common.tier_badge_info(offer.tier)
            pcall(function() tl.bgColor = t_col; tl.fontColor = C.cream end)
            common.set_img_vis(tl, true); tl.text = t_txt
            render_price_pill(tr, common.opt_child(card, "CoinIcon"), offer.cost, is_coach)
            restore_freeze_icon(common.opt_child(card, "FreezeIcon"), offer.frozen, false)
            show_slot_stats(card, true); apply_badge_geom(card, SLOT_BADGE_GEOM)
            card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(offer.attack or 1), tostring(offer.health or 1)
            pool.place("pet_" .. i, offer.art_id, offer.art_kind, x, sy + 8, {scale = 2.18, mirrored = false})
        end
    end

    -- Place reward_1 (44L) before food_1..2 (<=20L) so all 11x44L animal slots are claimed before foods.
    local rw_frame, rw_paper, rw_card = bases:GetChild("RewardFrame"), common.opt_child(bases, "RewardPaper"), offer_front:GetChild("Reward1")
    if rw_frame and rw_frame.SetImage and Enum and Enum.ImageSource then
        rw_frame:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
    end
    common.set_img_vis(rw_frame, rw_active); common.set_vis(rw_card, rw_active)
    if rw_card then rw_card:SetAnchoredPosition(common.COORDS.shop_reward_x, sy) end
    if rw_paper then common.set_img_vis(rw_paper, false) end
    if rw_active then
        local rw_hit = common.opt_child(rw_card, "Hit")
        if rw_hit then rw_hit:SetActive(true) end
        local pad_col, pad_w, pad_h, is_coach = rest_pad_style(vm, shop_vm, "reward", 1, food_offset, 0)
        rw_frame:SetAnchoredPosition(common.COORDS.shop_reward_x, sy - 22)
        rw_frame:SetSizeDelta(pad_w, pad_h)
        rw_frame.imageColor = pad_col
        local rw_cost = tonumber(rw.cost) or 0
        local rw_free = rw_cost <= 0
        local tag = rw_card:GetChild("TopTag")
        pcall(function() tag.bgColor = is_coach and C.price_coach or C.price_bg; tag.fontColor = C.ink end)
        if rw_free then
            tag.text = rw_count > 1 and string.format(" 奖×%d  免费", rw_count) or " 奖励  免费"
        else
            tag.text = rw_count > 1 and string.format(" 奖×%d     %d", rw_count, rw_cost)
                or string.format(" 奖励      %d", rw_cost)
        end
        common.set_img_vis(tag, true)
        common.set_img_vis(common.opt_child(rw_card, "CoinIcon"), not rw_free)
        show_slot_stats(rw_card, true); apply_badge_geom(rw_card, SLOT_BADGE_GEOM)
        rw_card:GetChild("AtkVal").text, rw_card:GetChild("HpVal").text = tostring(rw.attack or 1), tostring(rw.health or 1)
        pool.place("reward_1", rw.art_id, "pet", common.COORDS.shop_reward_x, sy + 8, {scale = 2.18, mirrored = false})
    end

    local btn_fnext_lbl, btn_fnext_hit = shop_front:GetChild("BtnFoodNextLabel"), shop_front:GetChild("BtnFoodNextHit")
    common.set_img_vis(btn_fnext_lbl, has_more_foods)
    if btn_fnext_hit then btn_fnext_hit:SetActive(has_more_foods) end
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
        local frame, paper, card = bases:GetChild("FoodFrame" .. i), common.opt_child(bases, "FoodPaper" .. i), offer_front:GetChild("Food" .. i)
        local active = offer ~= nil and not offer.empty
        if frame and frame.SetImage and Enum and Enum.ImageSource then
            frame:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
        end
        common.set_img_vis(frame, active); common.set_vis(card, active)
        if paper then common.set_img_vis(paper, false) end
        if active then
            local pad_col, pad_w, pad_h, is_coach = rest_pad_style(vm, shop_vm, "food", i, food_offset, 0)
            frame:SetAnchoredPosition(x, sy - 22); frame:SetSizeDelta(pad_w, pad_h)
            frame.imageColor = pad_col
            render_price_pill(card:GetChild("TopRight"), common.opt_child(card, "CoinIcon"), offer.cost, is_coach)
            restore_freeze_icon(common.opt_child(card, "FreezeIcon"), offer.frozen, true)
            pool.place("food_" .. i, offer.art_id, "food", x, sy + 10, {scale = 2.05, mirrored = false})
        end
    end

    if pool.end_frame then pool.end_frame() end
    render_tooltip(shop_front, pool, shop_vm)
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
    local sf = common.opt_child(st, "ShopFront")
    if sf then render_tooltip(sf, pool, shop_vm) end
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
