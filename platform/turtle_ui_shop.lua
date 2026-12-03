-- Shop view renderer, click/drag interaction controller & native shop micro-animation driver.
-- Harmonized to Candidate A (Soft Storybook Pasture 60-30-10) with strictly contextual
-- Freeze/Sell actions, near-object Tooltip, legal drag highlights, and 3-step coach support.
local common = require("turtle_ui_common")
local shop_juice = require("turtle_shop_juice")

local M = {}
local T = common.THEME

local C = {
    pad_n = common.hex(T.pad_stone),
    pad_legal = common.hex(T.pad_legal),
    pad_s = common.hex(T.pad_selected),
    pad_m = common.hex("#6FD65C"),
    frm_g = common.hex(T.slot_selected),
    pap_w = common.hex(T.parchment_card),
    pap_f = common.hex(T.parchment_frozen),
    pap_r = common.hex(T.slot_reward),
    btn_pri = common.hex(T.cta_primary),
    btn_pri_lip = common.hex(T.cta_primary_lip),
    btn_parch = common.hex(T.cta_parchment),
    btn_parch_lip = common.hex(T.cta_parchment_lip),
    btn_danger = common.hex(T.cta_danger),
    btn_danger_lip = common.hex(T.cta_danger_lip),
    btn_danger_hi = common.hex("#C94134"),
    btn_frz_hi = common.hex("#297FA0"),
    btn_frz_lip = common.hex("#4B99B8"),
    btn_dis = common.hex(T.cta_disabled),
    btn_dis_lip = common.hex(T.cta_disabled_lip),
    btn_dis_ink = common.hex(T.cta_disabled_ink),
    ink = common.hex(T.ink),
    cream = common.hex(T.cream),
    parch = common.hex(T.parchment),
    toast_bg = common.hex(T.parchment, 240),
    toast_coach = common.hex("#FFF3CC", 246),
    price_bg = common.hex("#F7E8BE", 245),
    coin_on = common.hex("#FFFFFF"),
    coin_off = common.hex("#C8B8A2"),
}

local STAT_NODES = {"AtkFace", "AtkVal", "HpRim", "HpFace", "HpVal"}
local HUD_SHOP_NODES = {"GoldBg", "GoldIcon", "GoldVal", "LivesBg", "LivesVal", "WinsBg", "WinsIcon", "WinsVal"}
local TEAM_BADGE_GEOM = {
    {"AtkFace", -36, -44, 36, 36}, {"AtkVal", -36, -43},
    {"HpFace", 36, -44, 36, 34}, {"HpVal", 36, -43},
}
local SHOP_BADGE_GEOM = {
    {"AtkFace", -37, -52, 36, 36}, {"AtkVal", -37, -51},
    {"HpFace", 37, -52, 36, 34}, {"HpVal", 37, -51},
}

local sj = shop_juice.new()
local dirty_slots, ghost_placed = {}, {}
local last_stage, last_vm, last_food_offset = nil, nil, 0
local last_show_fb = false
local STARTING_TEXT = "正在开战…"
local pending_sound, toast_dirty, toast_saved_text, toast_saved_vis, toast_base_x = nil, false, nil, false, 132

local function clamp(x, lo, hi) return x < lo and lo or (x > hi and hi or x) end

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
local function offer_frame_col(o, fallback)
    if o and o.selected then return C.frm_g end
    return (o and o.frozen) and C.pap_f or (fallback or C.pap_w)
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

local function apply_slot_glow(stage, shop_vm, bucket, idx, glow_color, glow_alpha)
    local bases = stage and stage:GetChild("UnitBases")
    if not bases then return end
    local glowing = glow_color ~= nil and (glow_alpha or 0) > 0.02
    if bucket == "team" then
        local pad = bases:GetChild("TeamPad" .. tostring(idx))
        if not pad then return end
        if glowing then
            pad.imageColor = common.hex(glow_color)
            pad:SetSizeDelta(116 + 16 * glow_alpha, 22 + 6 * glow_alpha)
        else
            local sv = shop_vm and shop_vm.team_slots and shop_vm.team_slots[idx]
            pad.imageColor = (sv and sv.selected) and C.pad_s or C.pad_n
            pad:SetSizeDelta(116, 22)
        end
        return
    end
    local node_name = bucket == "pet" and ("OfferFrame" .. tostring(idx))
        or bucket == "food" and ("FoodFrame" .. tostring(idx))
        or (bucket == "reward" and "RewardFrame" or nil)
    local frame = node_name and bases:GetChild(node_name)
    if not frame then return end
    if glowing then frame.imageColor = common.hex(glow_color)
    elseif bucket == "pet" then frame.imageColor = offer_frame_col(shop_vm and shop_vm.pets and shop_vm.pets[idx], C.pap_w)
    elseif bucket == "food" then frame.imageColor = offer_frame_col(shop_vm and shop_vm.foods and shop_vm.foods[last_food_offset + idx], C.pap_w)
    else frame.imageColor = offer_frame_col(shop_vm and shop_vm.rewards and shop_vm.rewards[1], C.pap_r) end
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

local function apply_toast_fx(stage, use_vm, dx, popup_text, popup_color, popup_alpha, popup_y)
    local sf = stage and stage:GetChild("ShopFront")
    local toast = sf and sf:GetChild("ToastBar")
    if not toast then return end
    local has_pop = popup_color ~= nil and (popup_alpha or 0) > 0.05
    local status = room_dock_status(use_vm, last_show_fb)
    if not status and ((dx and dx ~= 0) or has_pop) then
        if not toast_dirty then
            toast_saved_text = toast.text
            toast_saved_vis = toast.visible == true
        end
        common.set_img_vis(toast, true)
        local lift = popup_y and math.min(4, math.max(0, popup_y * 0.12)) or 0
        toast:SetAnchoredPosition(toast_base_x + (dx or 0), -314 + lift)
        if has_pop then
            pcall(function()
                toast.bgColor = common.hex(popup_color, 232)
                toast.fontColor = C.cream
            end)
        end
        local has_fb = use_vm and use_vm.last_feedback and use_vm.last_feedback.text and use_vm.last_feedback.text ~= ""
        if popup_text and popup_text ~= "" and not has_fb then
            toast.text = popup_text
        end
        toast_dirty = true
    elseif toast_dirty then
        toast:SetAnchoredPosition(toast_base_x, -314)
        pcall(function()
            local coach_on = use_vm and use_vm.coach and use_vm.coach.active == true
            toast.bgColor = coach_on and C.toast_coach or C.toast_bg
            toast.fontColor = C.ink
        end)
        if not status then
            if toast_saved_text ~= nil then toast.text = toast_saved_text end
            common.set_img_vis(toast, toast_saved_vis == true and (toast.text or "") ~= "")
        end
        toast_saved_text, toast_saved_vis, toast_dirty = nil, false, false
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
                        -- P0-1: pass nil kind so both pet & summon token ghosts resolve cleanly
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
            if st then apply_slot_glow(st, shop_vm, bucket, idx, pose.glowColor, pose.glowAlpha or 0) end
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
            if st then apply_slot_glow(st, shop_vm, info.bucket, info.idx, nil, 0) end
            dirty_slots[slot_key] = nil
        end
    end
    if st then apply_toast_fx(st, use_vm, g_dx, best_ptxt, best_pcol, best_palpha, best_py) end
    return frame
end

function M.reset_juice(pool, stage)
    local st, shop_vm = stage or last_stage, last_vm and last_vm.shop or nil
    sj.reset()
    for _, info in pairs(dirty_slots) do
        reset_pool_tag(pool, info.tag, info.is_ghost)
        if st then apply_slot_glow(st, shop_vm, info.bucket, info.idx, nil, 0) end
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
    if st then apply_toast_fx(st, last_vm, 0, nil, nil, 0, 0) end
    dirty_slots, ghost_placed, pending_sound, toast_dirty, toast_saved_text, toast_saved_vis = {}, {}, nil, false, nil, false
end

function M.render_hud(stage, vm)
    local hud, h = stage:GetChild("TopHud"), vm.hud
    if not h or (vm.screen ~= "shop" and vm.screen ~= "battle") then common.set_vis(hud, false); return end
    common.set_vis(hud, true)
    local in_shop = vm.screen == "shop"
    for i = 1, #HUD_SHOP_NODES do
        local n = common.opt_child(hud, HUD_SHOP_NODES[i])
        if n then common.set_img_vis(n, in_shop) end
    end
    hud:GetChild("GoldVal").text = tostring(h.gold or 0)
    if in_shop then
        local lives = h.lives or 0
        local lv_node = common.opt_child(hud, "LivesVal")
        if lv_node then lv_node.text = tostring(lives) end
        -- Center all 5 hearts inside LivesBg (center x = -456, width = 112)
        for i = 1, common.LIFE_HEART_SLOTS do
            common.set_life_heart(stage, i, i <= lives, -492 + (i - 1) * 18, 322, 16)
        end
    end
    hud:GetChild("WinsVal").text = h.wins_unknown and "—" or (h.mode == "arena"
        and string.format("%d/%d", h.wins or 0, h.max_wins or 10) or string.format("%d 胜", h.wins or 0))
    local rx, round_val = in_shop and -214 or -542, hud:GetChild("RoundVal")
    local r_ico = common.opt_child(hud, "RoundIcon")
    hud:GetChild("RoundBg"):SetAnchoredPosition(rx, 0)
    if r_ico then r_ico:SetAnchoredPosition(rx - 36, 0) end
    round_val:SetAnchoredPosition(rx + 18, 0); round_val.text = string.format("第%d轮", h.round or 1)
    local has_standings = h.mode ~= "arena"
    common.set_btn_vis(hud, "BtnStandings", in_shop and has_standings)
    if has_standings then
        local my_rank = 1
        for _, row in ipairs(vm.standings or {}) do if row.is_self then my_rank = row.rank or 1; break end end
        hud:GetChild("BtnStandingsLabel").text = string.format(
            "%s %d存活 第%d名", h.mode == "solo_room" and "八人局" or "1v1", h.alive_count or 1, my_rank
        )
    end
    common.set_btn_vis(hud, "BtnCodex", in_shop)
end

local function compute_tooltip_anchor(sel, food_offset)
    if not sel then return 0, 214 end
    local ax = 0
    if sel.kind == "team" then
        ax = common.COORDS.shop_team_x[sel.index] or 0
    elseif sel.kind == "pet" then
        ax = common.COORDS.shop_offer_x[sel.index] or 0
    elseif sel.kind == "food" then
        local vis_i = (sel.index or 1) - (food_offset or 0)
        ax = common.COORDS.shop_food_x[vis_i] or common.COORDS.shop_food_x[1] or 208
    elseif sel.kind == "reward" then
        ax = common.COORDS.shop_reward_x or 512
    end
    -- Clamp horizontally so Tooltip (436px wide) stays 22px clear of SunCore (-512, r=46 -> -466)
    -- and well inside the right stage edge (640), while vertically sitting cleanly between TopHud (300) and LvPill (139).
    return clamp(ax, -226, 408), 214
end

local function render_tooltip(shop_front, shop_vm, food_offset)
    local tip_box, tip = shop_front:GetChild("Tooltip"), shop_vm and shop_vm.tooltip
    if not tip then common.set_vis(tip_box, false); return end
    common.set_vis(tip_box, true)
    local tx_pos, ty_pos = compute_tooltip_anchor(shop_vm.selection, food_offset)
    tip_box:SetAnchoredPosition(tx_pos, ty_pos)
    local sub = tip.kind == "food" and "食物" or (tip.trigger_label or "")
    local perk_str = tip.perk and (" [" .. tip.perk.name .. "]") or ""
    tip_box:GetChild("Header").text = (tip.name or "") .. (sub ~= "" and ("  " .. sub) or "") .. perk_str
    local t_txt, t_col = common.tier_badge_info(tip.tier, tip.entry_kind, tip.generated, tip.rare)
    local coin_str = (tip.kind == "team" and tip.sell_value ~= nil) and ("+" .. tostring(tip.sell_value))
        or (tip.cost ~= nil and tostring(tip.cost) or nil)
    local tbg, tval = common.opt_child(tip_box, "TipTierBg"), common.opt_child(tip_box, "TipTierVal")
    local cico, cval = common.opt_child(tip_box, "TipCoinIcon"), common.opt_child(tip_box, "TipCoinVal")
    local tx = coin_str and 112 or 180
    if tbg then tbg:SetAnchoredPosition(tx, 50); tbg.imageColor = t_col; common.set_img_vis(tbg, true) end
    if tval then tval:SetAnchoredPosition(tx, 50); tval.text = t_txt; common.set_img_vis(tval, true) end
    if cico then common.set_img_vis(cico, coin_str ~= nil) end
    if cval then common.set_img_vis(cval, coin_str ~= nil); if coin_str then cval.text = coin_str end end
    local lines, desc, hint = {}, tip.active_desc or tip.desc_lv1 or "", (tip.hints and tip.hints[1]) or ""
    if desc ~= "" then lines[#lines + 1] = common.normalize_stat_text(desc) end
    if tip.keyword_hint and tip.keyword_hint ~= "" then lines[#lines + 1] = common.normalize_stat_text(tip.keyword_hint) end
    if hint ~= "" then lines[#lines + 1] = hint end
    tip_box:GetChild("Body").text = table.concat(lines, "\n")
end

local function set_ctx_lip(shop_front, on, x, w, col)
    local lip = common.opt_child(shop_front, "CtxActionLip")
    if not lip then return end
    common.set_vis(lip, on == true)
    if on then
        lip:SetAnchoredPosition(x, -320)
        if lip.SetSizeDelta then lip:SetSizeDelta(w, 58) end
        lip.imageColor = col
    end
end

local function render_dock(shop_front, vm, shop_vm, show_fb)
    local sel, reroll_lbl = shop_vm.selection, shop_front:GetChild("BtnRerollLabel")
    local rr_lip = common.opt_child(shop_front, "BtnRerollLip")
    shop_front:GetChild("BtnRerollBg").imageColor = shop_vm.can_reroll and C.btn_parch or C.btn_dis
    if rr_lip then rr_lip.imageColor = shop_vm.can_reroll and C.btn_parch_lip or C.btn_dis_lip end
    reroll_lbl.text = "刷新 1"
    pcall(function() reroll_lbl.fontColor = shop_vm.can_reroll and C.ink or C.btn_dis_ink end)
    local rr_coin = common.opt_child(shop_front, "BtnRerollCoin")
    if rr_coin then common.set_img_vis(rr_coin, true); rr_coin.imageColor = shop_vm.can_reroll and C.coin_on or C.coin_off end

    -- P1 HARD INVARIANT #3: Strictly contextual Freeze & Sell (HIDE visual + Hit when inapplicable; zero grey box!)
    local is_server, can_freeze, is_frozen = vm.hud and vm.hud.authority == "server", false, false
    if sel and (sel.kind == "pet" or sel.kind == "food" or (sel.kind == "reward" and not is_server)) then
        local bucket = sel.kind == "pet" and shop_vm.pets or sel.kind == "food" and shop_vm.foods or shop_vm.rewards
        local offer = bucket and bucket[sel.index]
        if offer and not offer.empty then can_freeze, is_frozen = true, offer.frozen == true end
    end
    local can_sell, sell_val = false, 0
    if sel and sel.kind == "team" then
        local unit = shop_vm.team_slots[sel.index]
        if unit and not unit.empty then can_sell, sell_val = true, unit.sell_value or 1 end
    end

    common.set_btn_vis(shop_front, "BtnFreeze", can_freeze)
    local frz_lbl = shop_front:GetChild("BtnFreezeLabel")
    local frz_bg = shop_front:GetChild("BtnFreezeBg")
    if can_freeze then
        frz_lbl.text = is_frozen and "解冻" or "冻结"
        frz_bg.imageColor = is_frozen and C.pap_f or C.btn_parch
        pcall(function() frz_lbl.fontColor = C.ink end)
    else
        frz_lbl.text = "冻结"
        frz_bg.imageColor = C.btn_parch
        pcall(function() frz_lbl.fontColor = C.ink end)
    end

    common.set_btn_vis(shop_front, "BtnSell", can_sell)
    common.set_img_vis(common.opt_child(shop_front, "BtnSellCoin"), can_sell)
    local sell_lbl = shop_front:GetChild("BtnSellLabel")
    local sell_bg = shop_front:GetChild("BtnSellBg")
    if can_sell then
        sell_lbl:SetAnchoredPosition(-156, -313)
        sell_lbl.text = string.format("出售 +%d", sell_val)
        sell_bg.imageColor = C.btn_danger
        pcall(function() sell_lbl.fontColor = C.cream end)
    else
        sell_lbl:SetAnchoredPosition(-170, -313)
        sell_lbl.text = "出售"
        sell_bg.imageColor = C.btn_danger
        pcall(function() sell_lbl.fontColor = C.cream end)
    end

    if can_freeze then
        set_ctx_lip(shop_front, true, -340, 150, is_frozen and C.btn_frz_lip or C.btn_parch_lip)
    elseif can_sell then
        set_ctx_lip(shop_front, true, -170, 156, C.btn_danger_lip)
    else
        set_ctx_lip(shop_front, false)
    end

    local waiting = vm.waiting_opponent == true
    local starting = vm.battle_starting == true
    local syncing = room_syncing(vm)
    local battle_ready = shop_vm.can_battle and not waiting and not starting and not syncing
    local b_lbl = shop_front:GetChild("BtnBattleLabel")
    local b_lip = common.opt_child(shop_front, "BtnBattleLip")
    b_lbl.text = syncing and "等待同步…"
        or (starting and STARTING_TEXT or (waiting and "等待对手…" or "出战！"))
    shop_front:GetChild("BtnBattleBg").imageColor = battle_ready and C.btn_pri or C.btn_dis
    if b_lip then b_lip.imageColor = battle_ready and C.btn_pri_lip or C.btn_dis_lip end
    pcall(function() b_lbl.fontColor = battle_ready and C.cream or C.btn_dis_ink end)
    shop_front:GetChild("BtnBattleHit"):SetActive(not starting and not syncing)

    local fb = vm.last_feedback
    if is_server and fb and fb.reason == "disconnected" then fb = nil end
    local wait_msg = "已就绪，等待对手…"
    local toast = shop_front:GetChild("ToastBar")
    local coach = vm.coach
    local coach_active = coach ~= nil and coach.active == true and coach.text and coach.text ~= ""
    local show_skip = coach_active and coach.can_skip == true
    common.set_btn_vis(shop_front, "BtnCoachSkip", show_skip)
    toast_base_x = show_skip and 96 or 132
    toast:SetAnchoredPosition(toast_base_x, -314)
    if toast.SetSizeDelta then toast:SetSizeDelta(show_skip and 344 or 412, 46) end

    local novice_hint = (not coach_active) and shop_vm.team_size == 0 and vm.hud and vm.hud.beginner_tip
    local msg = room_dock_status(vm, show_fb) or (waiting and wait_msg)
        or ((show_fb and fb and fb.text ~= "") and fb.text)
        or (coach_active and coach.text)
        or novice_hint or ""
    last_show_fb = show_fb
    toast.text = msg
    pcall(function()
        toast.bgColor = (coach_active and msg == coach.text) and C.toast_coach or C.toast_bg
        toast.fontColor = C.ink
    end)
    common.set_img_vis(toast, msg ~= "")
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

function M.render_drag_preview(stage, pool, vm, drag, show_fb)
    if not stage or not drag then return end
    local shop_vm = vm and vm.shop or (last_vm and last_vm.shop)
    if not shop_vm then return end
    local bases = stage:GetChild("UnitBases")
    local sf = stage:GetChild("ShopFront")
    local src_item = drag_offer(shop_vm, drag.kind, drag.index)
    local is_server = vm and vm.hud and vm.hud.authority == "server"
    local can_frz_drag = src_item and not src_item.empty
        and (drag.kind == "pet" or drag.kind == "food" or (drag.kind == "reward" and not is_server))
    local can_sell_drag = drag.kind == "team" and src_item and not src_item.empty

    -- Auto-hide Tooltip while dragging so board and drop zones are 100% unobstructed.
    if sf then common.set_vis(common.opt_child(sf, "Tooltip"), false) end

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

    -- Strictly contextual Freeze / Sell drop zones during drag (only show the applicable one!)
    if sf then
        common.set_btn_vis(sf, "BtnFreeze", can_frz_drag == true)
        common.set_btn_vis(sf, "BtnSell", can_sell_drag == true)
        common.set_img_vis(common.opt_child(sf, "BtnSellCoin"), can_sell_drag == true)
        if can_frz_drag then
            local frz_bg, frz_lbl = sf:GetChild("BtnFreezeBg"), sf:GetChild("BtnFreezeLabel")
            local hov_frz = drag.target_kind == "freeze"
            local is_frz = src_item.frozen == true
            frz_bg.imageColor = hov_frz and C.btn_frz_hi or C.btn_parch
            frz_lbl.text = is_frz and "解冻" or "冻结"
            pcall(function() frz_lbl.fontColor = hov_frz and C.cream or C.ink end)
            set_ctx_lip(sf, true, -340, 150, hov_frz and C.btn_frz_lip or C.btn_parch_lip)
            if hov_frz then hint_text = is_frz and "松手解冻" or "松手冻结" end
        elseif can_sell_drag then
            local sell_bg, sell_lbl = sf:GetChild("BtnSellBg"), sf:GetChild("BtnSellLabel")
            local hov_sell = drag.target_kind == "sell"
            local sv = src_item.sell_value or 1
            sell_lbl:SetAnchoredPosition(-156, -313)
            sell_lbl.text = string.format("出售 +%d", sv)
            sell_bg.imageColor = hov_sell and C.btn_danger_hi or C.btn_danger
            pcall(function() sell_lbl.fontColor = C.cream end)
            set_ctx_lip(sf, true, -170, 156, C.btn_danger_lip)
            if hov_sell then hint_text = string.format("松手出售 +%d 金币", sv) end
        else
            set_ctx_lip(sf, false)
        end
        local toast = sf:GetChild("ToastBar")
        if toast then
            local msg = room_dock_status(vm or last_vm, show_fb) or hint_text
            toast.text = msg
            common.set_img_vis(toast, msg ~= "")
        end
    end
end

function M.clear_drag_preview(stage, pool, vm, opts)
    local st = stage or last_stage
    local use_vm = vm or last_vm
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
                local sv = use_vm.shop.team_slots and use_vm.shop.team_slots[i]
                pad.imageColor = (sv and sv.selected) and C.pad_s or C.pad_n
                pad:SetSizeDelta(116, 22)
            end
        end
        local sf = st:GetChild("ShopFront")
        render_tooltip(sf, use_vm.shop, last_food_offset)
        render_dock(sf, use_vm, use_vm.shop, opts and opts.show_fb ~= false)
    end
end

function M.food_slot_count(foods)
    local count = #foods
    -- Consumed bonus offers leave empty slots at the end of the view model.
    while count > 2 and foods[count].empty do count = count - 1 end
    return count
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
    shop_front:GetChild("FrontSign").text = vm.team_name and (vm.team_name .. " 前排") or "我方前排"
    local shelf_sign = common.opt_child(shop_front, "ShelfSign")
    if shelf_sign then common.set_img_vis(shelf_sign, false) end

    local total_foods = M.food_slot_count(shop_vm.foods or {})
    local has_more_foods = total_foods > 2
    if not has_more_foods or food_offset >= total_foods then food_offset = 0 end
    local rw_count, rw = #(shop_vm.rewards or {}), shop_vm.rewards and shop_vm.rewards[1]
    local rw_active = rw ~= nil and not rw.empty
    local coach = vm.coach
    local coach_step = (coach and coach.active and not shop_vm.selection) and coach.step or 0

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
        pad:SetAnchoredPosition(x, ty - 34); pad:SetSizeDelta(116, 22); common.set_img_vis(pad, true)
        pad.imageColor = (slot_vm and slot_vm.selected) and C.pad_s or C.pad_n
        card:SetAnchoredPosition(x, ty); common.set_vis(card, true); card:GetChild("Hit"):SetActive(true)
        if slot_vm and not slot_vm.empty then
            local lv = card:GetChild("LvPill")
            lv:SetAnchoredPosition(0, 64); lv:SetSizeDelta(86, 34)
            common.set_img_vis(lv, true)
            lv.text = common.level_text(slot_vm.level, slot_vm.xp)
            show_slot_stats(card, true); apply_badge_geom(card, TEAM_BADGE_GEOM)
            card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(slot_vm.attack or 1), tostring(slot_vm.health or 1)
            common.set_img_vis(card:GetChild("Name"), true); card:GetChild("Name").text = slot_vm.name or ""
            local perk_node = card:GetChild("PerkTag")
            perk_node:SetAnchoredPosition(-52, 36)
            common.set_img_vis(perk_node, slot_vm.perk ~= nil)
            if slot_vm.perk then perk_node.text = common.PERK_SHORT[slot_vm.perk] or slot_vm.perk_name or "装" end
            pool.place("team_" .. i, slot_vm.art_id, slot_vm.art_kind, x, ty + 8, {scale = 2.28, mirrored = false})
        else
            common.set_img_vis(card:GetChild("LvPill"), false); common.set_img_vis(card:GetChild("PerkTag"), false)
            show_slot_stats(card, false); common.set_img_vis(card:GetChild("Name"), false)
        end
    end

    local sy = common.COORDS.shop_shelf_y
    for i = 1, 5 do
        local x, offer = common.COORDS.shop_offer_x[i], shop_vm.pets[i]
        local frame, paper, card = bases:GetChild("OfferFrame" .. i), common.opt_child(bases, "OfferPaper" .. i), offer_front:GetChild("Offer" .. i)
        local active = offer ~= nil and not offer.empty
        frame:SetImage(Enum.ImageSource.StaticReference, 107102); frame.imageType = Enum.ImageType.Stretch
        frame:SetAnchoredPosition(x, sy + 12); frame:SetSizeDelta(134, 164)
        common.set_img_vis(frame, active)
        if paper then common.set_img_vis(paper, false) end
        card:SetAnchoredPosition(x, sy); common.set_vis(card, active)
        if active then
            card:GetChild("Hit"):SetActive(true)
            local base_tint = (coach_step == 1 and i == 1) and C.pap_r or C.pap_w
            frame.imageColor = offer_frame_col(offer, base_tint)
            local tl, tr = card:GetChild("TopLeft"), card:GetChild("TopRight")
            tl:SetAnchoredPosition(-36, 80); tl:SetSizeDelta(48, 34)
            tr:SetAnchoredPosition(34, 80); tr:SetSizeDelta(54, 34)
            local t_txt, t_col = common.tier_badge_info(offer.tier)
            pcall(function() tl.bgColor = t_col; tl.fontColor = C.cream end)
            pcall(function() tr.bgColor = C.price_bg; tr.fontColor = C.ink end)
            common.set_img_vis(tl, true); common.set_img_vis(tr, true)
            common.set_img_vis(common.opt_child(card, "CoinIcon"), true)
            tl.text, tr.text = t_txt, string.format("%d ", offer.cost or 3)
            common.set_img_vis(card:GetChild("FreezeIcon"), offer.frozen == true)
            show_slot_stats(card, true); apply_badge_geom(card, SHOP_BADGE_GEOM)
            card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(offer.attack or 1), tostring(offer.health or 1)
            common.set_img_vis(card:GetChild("Name"), true); card:GetChild("Name").text = offer.name or ""
            pool.place("pet_" .. i, offer.art_id, offer.art_kind, x, sy + 14, {scale = 2.18, mirrored = false})
        end
    end

    -- Place reward_1 (44L) before food_1..2 (<=20L) so all 11x44L animal slots are claimed before foods.
    local rw_frame, rw_paper, rw_card = bases:GetChild("RewardFrame"), common.opt_child(bases, "RewardPaper"), offer_front:GetChild("Reward1")
    common.set_img_vis(rw_frame, rw_active); common.set_vis(rw_card, rw_active)
    if rw_paper then common.set_img_vis(rw_paper, false) end
    if rw_active then
        rw_frame.imageColor = offer_frame_col(rw, C.pap_r)
        rw_card:GetChild("TopTag").text = rw_count > 1 and string.format(" 奖×%d     %d", rw_count, rw.cost or 3)
            or string.format(" 奖励      %d", rw.cost or 3)
        common.set_img_vis(common.opt_child(rw_card, "CoinIcon"), true)
        rw_card:GetChild("AtkVal").text, rw_card:GetChild("HpVal").text = tostring(rw.attack or 1), tostring(rw.health or 1)
        rw_card:GetChild("Name").text = rw.name or ""
        pool.place("reward_1", rw.art_id, "pet", common.COORDS.shop_reward_x, sy + 14, {scale = 2.18, mirrored = false})
    end

    local btn_fnext_lbl, btn_fnext_hit = shop_front:GetChild("BtnFoodNextLabel"), shop_front:GetChild("BtnFoodNextHit")
    common.set_img_vis(btn_fnext_lbl, has_more_foods)
    if btn_fnext_hit then btn_fnext_hit:SetActive(has_more_foods) end
    if has_more_foods then btn_fnext_lbl.text = "切换食物 ›" end
    for i = 1, 2 do
        local x, offer = common.COORDS.shop_food_x[i], shop_vm.foods[food_offset + i]
        local frame, paper, card = bases:GetChild("FoodFrame" .. i), common.opt_child(bases, "FoodPaper" .. i), offer_front:GetChild("Food" .. i)
        local active = offer ~= nil and not offer.empty
        common.set_img_vis(frame, active); common.set_vis(card, active)
        if paper then common.set_img_vis(paper, false) end
        if active then
            local base_tint = (coach_step == 2 and i == 1) and C.pap_r or C.pap_w
            frame.imageColor = offer_frame_col(offer, base_tint)
            card:GetChild("TopRight").text = string.format("%d ", offer.cost or 3)
            common.set_img_vis(common.opt_child(card, "CoinIcon"), true)
            common.set_img_vis(card:GetChild("FreezeIcon"), offer.frozen == true)
            card:GetChild("EffectTag").text = common.FOOD_TAG[offer.id] or "效果"
            card:GetChild("Name").text = offer.name or ""
            pool.place("food_" .. i, offer.art_id, "food", x, sy + 16, {scale = 2.05, mirrored = false})
        end
    end

    if pool.end_frame then pool.end_frame() end
    render_tooltip(shop_front, shop_vm, food_offset)
    render_dock(shop_front, vm, shop_vm, show_fb)
    last_stage, last_vm, last_food_offset, ghost_placed = stage, vm, food_offset, {}
    if M.has_active_juice() then M.tick_juice(stage, pool, vm, 0) end
end

return M
