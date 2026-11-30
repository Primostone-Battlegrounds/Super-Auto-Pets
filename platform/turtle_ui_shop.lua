-- Shop view renderer & click/drag interaction controller (Direction B + Scheme A/C).
local common = require("turtle_ui_common")

local M = {}

local C_PAD_NORMAL = common.hex("#D4CEB8")
local C_PAD_SELECTED = common.hex("#FFCF48")
local C_FRAME_WOOD = common.hex("#6A391C")
local C_FRAME_GOLD = common.hex("#F5BC38")
local C_FRAME_FROZEN = common.hex("#3FB5EA")
local C_PAPER_WARM = common.hex("#FBE7BF")
local C_PAPER_FROZEN = common.hex("#D6F3FF")
local C_PAPER_REWARD = common.hex("#FFF8E6")
local C_BTN_EMERALD = common.hex("#39AD4B")
local C_BTN_HONEY = common.hex("#EBB036")
local C_BTN_FROST = common.hex("#3CA4C4")
local C_BTN_WALNUT = common.hex("#7A4624")
local C_BTN_DISABLED = common.hex("#7A685C")
local C_TEXT_INK = common.hex("#331D10")
local C_TEXT_CREAM = common.hex("#FFFDF5")
local C_PARCHMENT = common.hex("#FFF8E6")

local function show_slot_stats(slot, visible)
    common.set_img_vis(slot:GetChild("AtkRim"), visible)
    common.set_img_vis(slot:GetChild("AtkFace"), visible)
    common.set_img_vis(slot:GetChild("AtkVal"), visible)
    common.set_img_vis(slot:GetChild("HpRim"), visible)
    common.set_img_vis(slot:GetChild("HpFace"), visible)
    common.set_img_vis(slot:GetChild("HpVal"), visible)
end

function M.render_hud(stage, vm)
    local hud = stage:GetChild("TopHud")
    local h = vm.hud
    if not h or (vm.screen ~= "shop" and vm.screen ~= "battle") then
        common.set_vis(hud, false)
        return
    end
    common.set_vis(hud, true)
    local in_shop = vm.screen == "shop"
    common.set_img_vis(hud:GetChild("GoldBg"), in_shop)
    common.set_img_vis(hud:GetChild("GoldIcon"), in_shop)
    common.set_img_vis(hud:GetChild("GoldVal"), in_shop)
    common.set_img_vis(hud:GetChild("LivesBg"), in_shop)
    common.set_img_vis(hud:GetChild("LivesIcon"), in_shop)
    common.set_img_vis(hud:GetChild("LivesVal"), in_shop)
    common.set_img_vis(hud:GetChild("WinsBg"), in_shop)
    common.set_img_vis(hud:GetChild("WinsIcon"), in_shop)
    common.set_img_vis(hud:GetChild("WinsVal"), in_shop)

    hud:GetChild("GoldVal").text = tostring(h.gold or 0)
    hud:GetChild("LivesVal").text = tostring(h.lives or 0)
    if h.mode == "arena" then
        hud:GetChild("WinsVal").text = string.format("%d/%d", h.wins or 0, h.max_wins or 10)
    else
        hud:GetChild("WinsVal").text = string.format("%d胜", h.wins or 0)
    end
    local round_bg = hud:GetChild("RoundBg")
    local round_val = hud:GetChild("RoundVal")
    local rx = in_shop and -206 or -542
    round_bg:SetAnchoredPosition(rx, 0)
    round_val:SetAnchoredPosition(rx, 0)
    round_val.text = in_shop
        and string.format("第%d轮 · %d阶", h.round or 1, h.tier or 1)
        or string.format("第%d轮 · 战斗", h.round or 1)

    local has_standings = h.mode ~= "arena"
    common.set_vis(hud:GetChild("BtnStandingsBg"), in_shop and has_standings)
    common.set_vis(hud:GetChild("BtnStandingsLabel"), in_shop and has_standings)
    common.set_vis(hud:GetChild("BtnStandingsHit"), in_shop and has_standings)
    if has_standings then
        local my_rank = 1
        for _, row in ipairs(vm.standings or {}) do
            if row.is_self then my_rank = row.rank or 1; break end
        end
        local mode_tag = h.mode == "room" and "八席" or "1v1"
        hud:GetChild("BtnStandingsLabel").text = string.format("%s·%d存活·第%d名", mode_tag, h.alive_count or 1, my_rank)
    end

    common.set_vis(hud:GetChild("BtnCodexBg"), in_shop)
    common.set_vis(hud:GetChild("BtnCodexLabel"), in_shop)
    common.set_vis(hud:GetChild("BtnCodexHit"), in_shop)
end

local function render_tooltip(shop_front, shop_vm)
    local tip_box = shop_front:GetChild("Tooltip")
    local tip = shop_vm and shop_vm.tooltip
    if not tip then
        common.set_vis(tip_box, false)
        return
    end
    common.set_vis(tip_box, true)
    local cost_str = tip.cost and string.format(" · %d金", tip.cost)
        or (tip.sell_value and string.format(" · 售+%d金", tip.sell_value) or "")
    local perk_str = tip.perk and (" · [" .. tip.perk.name .. "]") or ""
    tip_box:GetChild("Header").text = string.format("%s · %s · %s%s%s",
        tip.name or "", tip.tier_label or "", tip.trigger_label or "", cost_str, perk_str)
    local desc = tip.active_desc or tip.desc_lv1 or ""
    local hint = (tip.hints and tip.hints[1]) or ""
    tip_box:GetChild("Body").text = hint ~= "" and (desc .. "\n" .. hint) or desc
end

local function render_dock(shop_front, vm, shop_vm, show_fb)
    local sel = shop_vm.selection
    shop_front:GetChild("BtnRerollBg").imageColor = shop_vm.can_reroll and C_BTN_HONEY or C_BTN_DISABLED
    pcall(function()
        shop_front:GetChild("BtnRerollLabel").fontColor = shop_vm.can_reroll and C_TEXT_INK or C_TEXT_CREAM
    end)

    local can_freeze, is_frozen = false, false
    if sel and (sel.kind == "pet" or sel.kind == "food" or sel.kind == "reward") then
        local bucket = sel.kind == "pet" and shop_vm.pets or sel.kind == "food" and shop_vm.foods or shop_vm.rewards
        local offer = bucket and bucket[sel.index]
        if offer and not offer.empty then
            can_freeze = true
            is_frozen = offer.frozen == true
        end
    end
    shop_front:GetChild("BtnFreezeLabel").text = is_frozen and "解冻" or "冻结"
    shop_front:GetChild("BtnFreezeBg").imageColor = can_freeze and C_BTN_FROST or C_BTN_DISABLED

    local can_sell, sell_val = false, 0
    if sel and sel.kind == "team" then
        local unit = shop_vm.team_slots[sel.index]
        if unit and not unit.empty then
            can_sell = true
            sell_val = unit.sell_value or 1
        end
    end
    shop_front:GetChild("BtnSellLabel").text = can_sell and string.format("出售 +%d金", sell_val) or "出售"
    shop_front:GetChild("BtnSellBg").imageColor = can_sell and C_BTN_WALNUT or C_BTN_DISABLED

    local waiting = vm.waiting_opponent == true
    shop_front:GetChild("BtnBattleLabel").text = waiting and "等待对手…" or "出战!"
    shop_front:GetChild("BtnBattleBg").imageColor = (shop_vm.can_battle and not waiting) and C_BTN_EMERALD or C_BTN_DISABLED

    local fb = vm.last_feedback
    local tip_msg = vm.hud and vm.hud.beginner_tip
    local toast
    if waiting then
        toast = "已就绪，正在等待 1v1 对手提交阵容…"
    elseif show_fb and fb and fb.text ~= "" then
        toast = fb.text
    else
        toast = tip_msg or "点选或拖拽小动物上阵，准备好即可出战！"
    end
    shop_front:GetChild("ToastBar").text = toast
end

function M.render(stage, pool, vm, opts)
    opts = opts or {}
    local shop_vm = vm.shop
    if not shop_vm then return end
    local food_offset = opts.food_offset or 0
    local show_fb = opts.show_fb ~= false

    local bases = stage:GetChild("UnitBases")
    local team_front = stage:GetChild("TeamFront")
    local offer_front = stage:GetChild("OfferFront")
    local shop_front = stage:GetChild("ShopFront")

    common.set_vis(bases, true)
    common.set_vis(team_front, true)
    common.set_vis(offer_front, true)
    common.set_vis(shop_front, true)

    pool.clear_all()

    -- 1. Render 5 Player Team slots on sunlit meadow (slot 1 rightmost)
    local ty = common.COORDS.shop_team_y
    for i = 1, 5 do
        local x = common.COORDS.shop_team_x[i]
        local slot_vm = shop_vm.team_slots[i]
        local pad = bases:GetChild("TeamPad" .. i)
        pad:SetAnchoredPosition(x, ty - 28)
        pad:SetSizeDelta(108, 24)
        common.set_img_vis(pad, true)
        pad.imageColor = (slot_vm and slot_vm.selected) and C_PAD_SELECTED or C_PAD_NORMAL

        local card = team_front:GetChild("Team" .. i)
        card:SetAnchoredPosition(x, ty)
        common.set_vis(card, true)
        card:GetChild("Hit"):SetActive(true)

        if slot_vm and not slot_vm.empty then
            common.set_img_vis(card:GetChild("LvPill"), true)
            card:GetChild("LvPill").text = common.level_text(slot_vm.level, slot_vm.xp)
            show_slot_stats(card, true)
            card:GetChild("AtkVal").text = tostring(slot_vm.attack or 1)
            card:GetChild("HpVal").text = tostring(slot_vm.health or 1)
            common.set_img_vis(card:GetChild("Name"), true)
            card:GetChild("Name").text = slot_vm.name or ""
            local perk_node = card:GetChild("PerkTag")
            if slot_vm.perk then
                common.set_img_vis(perk_node, true)
                perk_node.text = common.PERK_SHORT[slot_vm.perk] or slot_vm.perk_name or "装"
            else
                common.set_img_vis(perk_node, false)
            end
            pool.place("team_" .. i, slot_vm.art_id, slot_vm.art_kind, x, ty + 10, {
                scale = 1.75, mirrored = false,
            })
        else
            common.set_img_vis(card:GetChild("LvPill"), false)
            common.set_img_vis(card:GetChild("PerkTag"), false)
            show_slot_stats(card, false)
            common.set_img_vis(card:GetChild("Name"), false)
        end
    end

    -- 2. Render up to 5 Pet offers on honey-oak wooden shelf
    local sy = common.COORDS.shop_shelf_y
    for i = 1, 5 do
        local x = common.COORDS.shop_offer_x[i]
        local offer = shop_vm.pets[i]
        local frame = bases:GetChild("OfferFrame" .. i)
        local paper = bases:GetChild("OfferPaper" .. i)
        local card = offer_front:GetChild("Offer" .. i)
        local active = offer ~= nil and not offer.empty
        frame:SetImage(Enum.ImageSource.StaticReference, 107370)
        frame.imageType = Enum.ImageType.Stretch
        frame:SetAnchoredPosition(x, sy + 12)
        frame:SetSizeDelta(134, 156)
        paper:SetAnchoredPosition(x, sy + 12)
        common.set_img_vis(frame, active)
        common.set_img_vis(paper, active)
        card:SetAnchoredPosition(x, sy)
        common.set_vis(card, active)
        if active then
            card:GetChild("Hit"):SetActive(true)
            frame.imageColor = offer.selected and C_FRAME_GOLD or (offer.frozen and C_FRAME_FROZEN or C_FRAME_WOOD)
            paper.imageColor = offer.frozen and C_PAPER_FROZEN or C_PAPER_WARM
            local tl = card:GetChild("TopLeft")
            local tr = card:GetChild("TopRight")
            tl:SetAnchoredPosition(-36, 84)
            tl:SetSizeDelta(58, 34)
            pcall(function()
                tl.bgColor = C_PARCHMENT
                tl.fontColor = C_TEXT_INK
            end)
            common.set_img_vis(tl, true)
            common.set_img_vis(tr, true)
            tl.text = string.format("%d阶", offer.tier or 1)
            tr.text = string.format("%d金", offer.cost or 3)
            common.set_img_vis(card:GetChild("FreezeIcon"), offer.frozen == true)
            show_slot_stats(card, true)
            -- Restore Shop card badge geometry after Battle symmetry alignment
            card:GetChild("AtkRim"):SetAnchoredPosition(-30, -56)
            card:GetChild("AtkRim"):SetSizeDelta(42, 44)
            card:GetChild("AtkFace"):SetAnchoredPosition(-30, -56)
            card:GetChild("AtkFace"):SetSizeDelta(36, 38)
            card:GetChild("AtkVal"):SetAnchoredPosition(-30, -55)
            card:GetChild("HpRim"):SetAnchoredPosition(30, -56)
            card:GetChild("HpRim"):SetSizeDelta(42, 40)
            card:GetChild("HpFace"):SetAnchoredPosition(30, -56)
            card:GetChild("HpFace"):SetSizeDelta(36, 34)
            card:GetChild("HpVal"):SetAnchoredPosition(30, -55)
            card:GetChild("AtkVal").text = tostring(offer.attack or 1)
            card:GetChild("HpVal").text = tostring(offer.health or 1)
            common.set_img_vis(card:GetChild("Name"), true)
            card:GetChild("Name").text = offer.name or ""
            pool.place("pet_" .. i, offer.art_id, offer.art_kind, x, sy + 16, {
                scale = 1.68, mirrored = false,
            })
        end
    end

    -- 3. Render 2 visible Food slots (with pagination for 3+ generated foods)
    local total_foods = #(shop_vm.foods or {})
    local has_more_foods = total_foods > 2
    if food_offset >= total_foods then food_offset = 0 end
    local btn_fnext_lbl = shop_front:GetChild("BtnFoodNextLabel")
    local btn_fnext_hit = shop_front:GetChild("BtnFoodNextHit")
    common.set_img_vis(btn_fnext_lbl, has_more_foods)
    if btn_fnext_hit then btn_fnext_hit:SetActive(has_more_foods) end
    if has_more_foods then
        btn_fnext_lbl.text = string.format("食物 %d/%d >", food_offset + 1, total_foods)
    end
    for i = 1, 2 do
        local x = common.COORDS.shop_food_x[i]
        local real_idx = food_offset + i
        local offer = shop_vm.foods[real_idx]
        local frame = bases:GetChild("FoodFrame" .. i)
        local paper = bases:GetChild("FoodPaper" .. i)
        local card = offer_front:GetChild("Food" .. i)
        local active = offer ~= nil and not offer.empty
        common.set_img_vis(frame, active)
        common.set_img_vis(paper, active)
        common.set_vis(card, active)
        if active then
            frame.imageColor = offer.selected and C_FRAME_GOLD or (offer.frozen and C_FRAME_FROZEN or C_FRAME_WOOD)
            paper.imageColor = offer.frozen and C_PAPER_FROZEN or C_PAPER_WARM
            card:GetChild("TopRight").text = string.format("%d金", offer.cost or 3)
            common.set_img_vis(card:GetChild("FreezeIcon"), offer.frozen == true)
            card:GetChild("EffectTag").text = common.FOOD_TAG[offer.id] or "效果"
            card:GetChild("Name").text = offer.name or ""
            pool.place("food_" .. i, offer.art_id, "food", x, sy + 18, {
                scale = 1.62, mirrored = false,
            })
        end
    end

    -- 4. Render upgrade reward slot (with multi-reward xN count) or directional shelf sign
    local rw_count = #(shop_vm.rewards or {})
    local rw = shop_vm.rewards and shop_vm.rewards[1]
    local rw_active = rw ~= nil and not rw.empty
    local rw_frame = bases:GetChild("RewardFrame")
    local rw_paper = bases:GetChild("RewardPaper")
    local rw_card = offer_front:GetChild("Reward1")
    common.set_img_vis(rw_frame, rw_active)
    common.set_img_vis(rw_paper, rw_active)
    common.set_vis(rw_card, rw_active)
    common.set_img_vis(shop_front:GetChild("ShelfSign"), not rw_active)
    shop_front:GetChild("ShelfSign").text = string.format("<< 商店 · %d阶", shop_vm.tier or 1)
    if rw_active then
        rw_frame.imageColor = rw.selected and C_FRAME_GOLD or common.hex("#E8A829")
        rw_paper.imageColor = C_PAPER_REWARD
        rw_card:GetChild("TopTag").text = rw_count > 1
            and string.format("奖励×%d · %d金", rw_count, rw.cost or 3)
            or string.format("奖励 · %d金", rw.cost or 3)
        rw_card:GetChild("AtkVal").text = tostring(rw.attack or 1)
        rw_card:GetChild("HpVal").text = tostring(rw.health or 1)
        rw_card:GetChild("Name").text = rw.name or ""
        pool.place("reward_1", rw.art_id, "pet", common.COORDS.shop_reward_x, sy + 16, {
            scale = 1.68, mirrored = false,
        })
    end

    render_tooltip(shop_front, shop_vm)
    render_dock(shop_front, vm, shop_vm, show_fb)
end

return M
