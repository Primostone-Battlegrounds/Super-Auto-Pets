package.path = "./src/?.lua;./platform/?.lua;" .. package.path

-- Pure Lua 5.3/5.4 integration test for turtle_ui_shop <-> turtle_shop_juice <-> PortraitPool wiring.
-- Uses a strict Miliastra UI node mock matching platform/turtle_layout.mjs (0 extra controls allowed).

_G.Enum = {
    ImageSource = { StaticReference = "StaticReference" },
    ImageType = { Stretch = "Stretch", Basic = "Basic" },
    TextHorizontalAlignment = {Left = "Left", Middle = "Middle"},
}
_G.Color = function(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 255 }
end

local audio_catalog = require("autopets.audio_catalog")
local client_mod = require("turtle_client_state")
local common = require("turtle_ui_common")
local ui_shop = require("turtle_ui_shop")
local shop_juice = require("turtle_shop_juice")

local function eq(a, b, msg)
    assert(a == b, string.format("%s: expected %s, got %s", msg or "eq", tostring(b), tostring(a)))
end

local function near(a, b, eps, msg)
    local tol = eps or 1e-4
    assert(math.abs((a or 0) - (b or 0)) <= tol,
        string.format("%s: expected %.4f, got %.4f", msg or "near", b or 0, a or 0))
end

local function make_node(name, x, y, w, h, children)
    local node = {
        name = name, x = x or 0, y = y or 0, w = w or 0, h = h or 0,
        sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0,
        active = true, visible = true, text = "", imageColor = nil, bgColor = nil,
        fontColor = nil, imageId = nil, imageType = nil,
        children = {},
    }
    for _, ch in ipairs(children or {}) do node.children[ch.name] = ch end
    function node:GetChild(cname)
        local c = self.children[cname]
        if c == nil and cname == "VeilOverlay" then return nil end
        assert(c ~= nil, "unexpected control lookup (must add 0 new controls): " .. self.name .. "/" .. tostring(cname))
        return c
    end
    function node:SetAnchoredPosition(nx, ny) self.x, self.y = nx, ny end
    function node:GetAnchoredPosition() return self.x, self.y end
    function node:SetSizeDelta(nw, nh) self.w, self.h = nw, nh end
    function node:SetLocalScale(sx, sy, sz) self.sx, self.sy, self.sz = sx, sy, sz or 1 end
    function node:SetLocalRotation(rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end
    function node:SetVisible(v) self.visible = v == true end
    function node:SetActive(a) self.active = a == true end
    function node:SetImage(_, id) self.imageId = id end
    return node
end

local function make_mock_stage()
    local slot_nodes = {}
    for i = 1, 13 do
        local layers = {}
        for l = 1, common.SLOT_CAPS[i] do layers[#layers + 1] = make_node("Layer" .. l) end
        layers[#layers + 1] = make_node("FlashOverlay")
        slot_nodes[#slot_nodes + 1] = make_node("Slot" .. i, 0, 0, 96, 96, layers)
    end

    local bases = {}
    for i = 1, 5 do
        bases[#bases + 1] = make_node("TeamPad" .. i, common.COORDS.shop_team_x[i], common.COORDS.shop_team_y - 34, 116, 22)
        bases[#bases + 1] = make_node("OfferFrame" .. i, common.COORDS.shop_offer_x[i], common.COORDS.shop_shelf_y + 12, 134, 156)
        bases[#bases + 1] = make_node("OfferPaper" .. i, common.COORDS.shop_offer_x[i], common.COORDS.shop_shelf_y + 12, 122, 144)
    end
    for i = 1, 2 do
        bases[#bases + 1] = make_node("FoodFrame" .. i, common.COORDS.shop_food_x[i], common.COORDS.shop_shelf_y + 12, 134, 156)
        bases[#bases + 1] = make_node("FoodPaper" .. i, common.COORDS.shop_food_x[i], common.COORDS.shop_shelf_y + 12, 122, 144)
    end
    bases[#bases + 1] = make_node("RewardFrame", common.COORDS.shop_reward_x, common.COORDS.shop_shelf_y + 12, 136, 156)
    bases[#bases + 1] = make_node("RewardPaper", common.COORDS.shop_reward_x, common.COORDS.shop_shelf_y + 12, 124, 144)

    local team_cards = {}
    for i = 1, 5 do
        team_cards[#team_cards + 1] = make_node("Team" .. i, 0, 0, 132, 174, {
            make_node("LvPill"), make_node("PerkTag"), make_node("AtkRim"), make_node("AtkFace"),
            make_node("AtkVal"), make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Name"), make_node("Hit"),
        })
    end
    local offer_cards = {}
    for i = 1, 5 do
        offer_cards[#offer_cards + 1] = make_node("Offer" .. i, 0, 0, 134, 202, {
            make_node("TopLeft"), make_node("TopRight"), make_node("FreezeIcon"),
            make_node("AtkRim"), make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Name"), make_node("Hit"),
        })
    end
    for i = 1, 2 do
        offer_cards[#offer_cards + 1] = make_node("Food" .. i, 0, 0, 134, 202, {
            make_node("TopRight"), make_node("FreezeIcon"), make_node("EffectTag"),
            make_node("Name"), make_node("Hit"),
        })
    end
    offer_cards[#offer_cards + 1] = make_node("Reward1", 0, 0, 136, 202, {
        make_node("TopTag"), make_node("AtkFace"), make_node("AtkVal"),
        make_node("HpFace"), make_node("HpVal"), make_node("Name"), make_node("Hit"),
    })

    local preview_layers = {}
    for l = 1, 44 do preview_layers[l] = make_node("Layer" .. l) end
    local shop_front = make_node("ShopFront", 0, 0, 1280, 720, {
        make_node("FrontSign"), make_node("ShelfSign"),
        make_node("BtnFoodNextLabel"), make_node("BtnFoodNextHit"),
        make_node("Tooltip", 392, 214, 464, 152, {
            make_node("Paper"), make_node("Header"),
            make_node("TipTierBg"), make_node("TipTierVal"),
            make_node("TipCoinIcon"), make_node("TipCoinVal"),
            make_node("Body"),
            make_node("PreviewBg"), make_node("PreviewPortrait", 0, 0, 76, 76, preview_layers),
            make_node("PreviewName"), make_node("PreviewDesc"),
            make_node("PreviewAtkFace"), make_node("PreviewAtkVal"),
            make_node("PreviewHpFace"), make_node("PreviewHpVal"),
            make_node("PreviewPerkIcon"),
        }),
        make_node("BtnRerollBg"), make_node("BtnRerollLabel"), make_node("BtnRerollHit"),
        make_node("BtnCtxActionBg"), make_node("BtnCtxActionLabel"), make_node("BtnCtxActionHit"),
        make_node("BtnSellCoin"),
        make_node("ToastRim"), make_node("ToastBg"), make_node("ToastBar"),
        make_node("BtnCoachSkipBg"), make_node("BtnCoachSkipLabel"),
        make_node("BtnCoachSkipHit", 0, 0, 104, 44),
        make_node("BtnBattleBg"), make_node("BtnBattleLabel"), make_node("BtnBattleHit"),
    })

    return make_node("Stage", 0, 0, 1280, 720, {
        make_node("PortraitPool", 0, 0, 1280, 720, slot_nodes),
        make_node("UnitBases", 0, 0, 1280, 720, bases),
        make_node("TeamFront", 0, 0, 1280, 720, team_cards),
        make_node("OfferFront", 0, 0, 1280, 720, offer_cards),
        shop_front,
    })
end

local function slot_holder(pool, tag)
    local key = pool.get_key(tag)
    if not key then return nil, nil end
    local sl = pool.renderer.get_slot(key)
    return sl and sl.holder or nil, sl
end

local function assert_all_slots_at_rest(pool, label)
    for _, sl in pairs(pool.renderer.slots) do
        local h = sl.holder
        near(h.x, sl.base_x, 0.05, label .. " x " .. sl.key)
        near(h.y, sl.base_y, 0.05, label .. " y " .. sl.key)
        near(math.abs(h.sx), 1.0, 0.002, label .. " sx " .. sl.key)
        near(h.sy, 1.0, 0.002, label .. " sy " .. sl.key)
        near(h.rz, 0.0, 0.05, label .. " rz " .. sl.key)
        if sl.flash_overlay then
            assert(not sl.flash_overlay.visible, label .. " flash should be hidden on " .. sl.key)
        end
    end
end

local app = client_mod.new({ seed = 7 })
assert(app:start_mode("arena"))
local stage = make_mock_stage()
local sf = stage:GetChild("ShopFront")
local dock = common.COORDS.shop_toast
local rim, bg, toast = sf:GetChild("ToastRim"), sf:GetChild("ToastBg"), sf:GetChild("ToastBar")
local skip = sf:GetChild("BtnCoachSkipHit")
local function resting_text_x(vm)
    return vm.coach.active and vm.coach.can_skip and dock.split_text_x or 0
end
local pool = common.new_portrait_pool(stage, app.art)
ui_shop.reset_juice(pool, stage)

local function render_and_ingest(opts)
    local vm = app:view_model()
    ui_shop.render(stage, pool, vm, opts)
    local evs = app:drain_feedback()
    local snd, cnt = ui_shop.ingest_feedback(evs, vm, opts)
    return vm, evs, snd, cnt
end

-- Initial render: idle, zero active juice
local vm0 = app:view_model()
ui_shop.render(stage, pool, vm0)
eq(ui_shop.has_active_juice(), false, "idle initially")
assert_all_slots_at_rest(pool, "initial")

-- 1. BUY: touchdown squash -> rebound stretch -> clean rest + zero idle writes
assert(app:buy_pet(1, 1))
local vm_buy, evs_buy, snd_buy, cnt_buy = render_and_ingest()
eq(cnt_buy, 1, "buy ingested count")
eq(snd_buy and snd_buy.staticId, audio_catalog.SOUND_IDS.buy, "buy sound staticId")
eq(ui_shop.has_active_juice(), true, "buy active")
-- Deduplication check: re-ingesting same batch with same seq produces 0 tracks and nil sound!
local snd_dup, cnt_dup = ui_shop.ingest_feedback(evs_buy, vm_buy)
eq(cnt_dup, 0, "duplicate seq rejected")
eq(snd_dup, nil, "duplicate seq produces no sound")

ui_shop.tick_juice(stage, pool, vm_buy, 0.095) -- touchdown squash (~95ms)
local h_team1, sl_team1 = slot_holder(pool, "team_1")
assert(h_team1, "team_1 holder bound")
assert(h_team1.sx > 1.08 and h_team1.sy < 0.92, "buy touchdown squash on portrait holder")
assert(math.abs(h_team1.rz) > 0.5, "buy touchdown tilt")
assert(stage:GetChild("UnitBases"):GetChild("TeamPad1").w > 88.5, "buy pad glow widens TeamPad1")

ui_shop.tick_juice(stage, pool, vm_buy, 0.100) -- rebound stretch (~195ms)
assert(h_team1.sx < 0.95 and h_team1.sy > 1.05 and h_team1.y > sl_team1.base_y + 5, "buy rebound stretch")

ui_shop.tick_juice(stage, pool, vm_buy, 0.25) -- finish > 320ms
eq(ui_shop.has_active_juice(), false, "buy settled")
assert_all_slots_at_rest(pool, "after buy")
near(stage:GetChild("UnitBases"):GetChild("TeamPad1").w, 88, 0.01, "TeamPad1 size restored")
near(toast.x, resting_text_x(vm_buy), 0.01, "ToastBar x restored")
pool.renderer.reset_stats()
ui_shop.tick_juice(stage, pool, vm_buy, 0.016)
eq(pool.renderer.stats().total_writes, 0, "zero redundant writes when idle")

-- 2. FREEZE & UNFREEZE (Pet slot + Food slot with food_offset)
assert(app:toggle_freeze("pet", 2))
local vm_frz, _, snd_frz = render_and_ingest()
eq(snd_frz and snd_frz.soundKey, "freeze", "freeze sound")
ui_shop.tick_juice(stage, pool, vm_frz, 0.08)
local h_pet2 = slot_holder(pool, "pet_2")
assert(h_pet2 and h_pet2.sx > 1.04 and h_pet2.rz > 2, "freeze pet_2 pop & tilt")
ui_shop.tick_juice(stage, pool, vm_frz, 0.35)
assert_all_slots_at_rest(pool, "after freeze pet")

-- Test food freeze with food_offset mapping (synthetic 3 foods, offset=1 -> real_idx=3 maps to food_2)
local shop_ref = app.session.run.shop
shop_ref:add_food_offer("apple")
shop_ref:add_food_offer("pear")
shop_ref:add_food_offer("milk")
assert(app:toggle_freeze("food", 3))
local vm_ffrz = render_and_ingest({ food_offset = 1 })
ui_shop.tick_juice(stage, pool, vm_ffrz, 0.08)
local h_food2 = slot_holder(pool, "food_2")
local h_food1 = slot_holder(pool, "food_1")
assert(h_food2 and h_food2.sx > 1.04, "food freeze with food_offset=1 hits food_2")
near(h_food1.sx, 1.0, 0.002, "food_1 untouched by food_2 freeze")
ui_shop.tick_juice(stage, pool, vm_ffrz, 0.35)
assert_all_slots_at_rest(pool, "after freeze food")
assert(app:toggle_freeze("food", 3)) -- unfreeze food 3
local vm_uf = render_and_ingest({ food_offset = 1 })
ui_shop.tick_juice(stage, pool, vm_uf, 0.08)
assert(slot_holder(pool, "food_2").sx < 0.96, "unfreeze shrinks food_2")
ui_shop.tick_juice(stage, pool, vm_uf, 0.35)
assert_all_slots_at_rest(pool, "after unfreeze food")

-- 3. REROLL: pet_2 is frozen (must NOT animate), unfrozen pets & foods stagger-pop in 35ms wave
assert(app:reroll())
local vm_rr, _, snd_rr = render_and_ingest({ food_offset = 0 })
eq(snd_rr and snd_rr.staticId, audio_catalog.SOUND_IDS.reroll, "reroll sound")
ui_shop.tick_juice(stage, pool, vm_rr, 0.005) -- 5ms: pet_1 started, pet_2 frozen, pet_3 delayed 35ms
local h_p1 = slot_holder(pool, "pet_1")
local h_p2 = slot_holder(pool, "pet_2")
local h_p3 = slot_holder(pool, "pet_3")
assert(h_p1 and h_p1.sx < 0.90, "reroll pet_1 starts scaled down")
near(h_p2.sx, 1.0, 0.002, "frozen pet_2 stays rock-steady during reroll")
near(h_p3.sx, 1.0, 0.002, "staggered pet_3 has not popped yet at 5ms")
ui_shop.tick_juice(stage, pool, vm_rr, 0.08) -- 85ms: pet_3 is now mid-pop, pet_2 still frozen
assert(h_p3.sx ~= 1.0, "staggered pet_3 animating at 85ms")
near(h_p2.sx, 1.0, 0.002, "frozen pet_2 still steady at 85ms")
ui_shop.tick_juice(stage, pool, vm_rr, 0.50)
eq(ui_shop.has_active_juice(), false, "reroll settled")
assert_all_slots_at_rest(pool, "after reroll")

-- 4. FEED: double-chew squash/stretch on target team slot
shop_ref.gold = 20
shop_ref.foods[1] = { id = "apple", cost = 3, base_cost = 3, frozen = false }
assert(app:feed_food(1, 1))
local vm_fd, _, snd_fd = render_and_ingest()
eq(snd_fd and snd_fd.staticId, audio_catalog.SOUND_IDS.feed, "feed sound")
local f_chew1 = ui_shop.tick_juice(stage, pool, vm_fd, 0.09)
local h_t1_f = slot_holder(pool, "team_1")
assert(h_t1_f.sx > 1.12 and h_t1_f.sy < 0.88, "feed first chew squash")
eq(f_chew1.slots["team:1"].popupText, "攻+1 命+1", "feed enriches popupText from FOOD_TAG")
ui_shop.tick_juice(stage, pool, vm_fd, 0.18) -- 270ms: second chew
assert(h_t1_f.sx > 1.07 and h_t1_f.sy < 0.93, "feed second chew squash")
ui_shop.tick_juice(stage, pool, vm_fd, 0.30)
assert_all_slots_at_rest(pool, "after feed")

-- 5. MERGE + LEVEL-UP + REWARD: golden bounce, priority sound and stable merge destination
shop_ref.gold = 30
local species = shop_ref.team[1].id
shop_ref.pets[1] = { id = species, cost = 3, base_cost = 3, frozen = false }
shop_ref.pets[2] = { id = species, cost = 3, base_cost = 3, frozen = false }
assert(app:combine_pet(1, 1, false)) -- xp 0 -> 1 (merge)
local vm_m1, _, snd_m1 = render_and_ingest()
eq(snd_m1 and snd_m1.staticId, audio_catalog.SOUND_IDS.merge, "merge sound")
ui_shop.tick_juice(stage, pool, vm_m1, 0.18)
assert(slot_holder(pool, "team_1").sx > 1.12, "merge elastic pop")
ui_shop.tick_juice(stage, pool, vm_m1, 0.40)
assert_all_slots_at_rest(pool, "after merge")

assert(app:combine_pet(2, 1, false)) -- xp 1 -> 2 (merge + level_up + reward!)
local vm_lv, evs_lv, snd_lv, cnt_lv = render_and_ingest()
assert(cnt_lv >= 2, "merge+level_up+reward events ingested")
eq(snd_lv and snd_lv.staticId, audio_catalog.SOUND_IDS.level_up, "highest priority sound is level_up (single sound, no double play)")
local picked_lv = ui_shop.pick_sounds(evs_lv)
assert(#picked_lv >= 2 and picked_lv[1].soundKey == "level_up", "pick_sounds orders level_up first alongside complementary cues")
ui_shop.tick_juice(stage, pool, vm_lv, 0.19)
assert(slot_holder(pool, "team_1").sx > 1.20, "level_up golden pop > 1.20x")
local h_rw = slot_holder(pool, "reward_1")
assert(h_rw and h_rw.sy ~= 1.0, "reward_1 bounce active")
ui_shop.tick_juice(stage, pool, vm_lv, 0.60)
assert_all_slots_at_rest(pool, "after level_up")

-- A team merge from slot 1 into slot 3 preserves both the target UID and the other ally.
local middle = assert(shop_ref:summon_shop("fish", 2))
local destination = assert(shop_ref:summon_shop(species, 3))
assert(app:merge_team_pets(1, 3))
assert(not shop_ref.team[1] and shop_ref.team[2].uid == middle.uid and shop_ref.team[3].uid == destination.uid)
local vm_tm = render_and_ingest()
ui_shop.tick_juice(stage, pool, vm_tm, 0.18)
assert(slot_holder(pool, "team_3").sx > 1.10, "team merge animates the target in slot 3")
near(slot_holder(pool, "team_2").sx, 1.0, 0.002, "slot 2 ally does not animate during merge")
ui_shop.tick_juice(stage, pool, vm_tm, 0.50)
assert_all_slots_at_rest(pool, "after team merge")

-- 6. SWAP: dual-slot arc
assert(app:move_pet(2, 3))
local vm_sw = render_and_ingest()
ui_shop.tick_juice(stage, pool, vm_sw, 0.08)
local h_sw2, sl_sw2 = slot_holder(pool, "team_2")
local h_sw3, sl_sw3 = slot_holder(pool, "team_3")
assert(math.abs(h_sw2.x - sl_sw2.base_x) > 3 and math.abs(h_sw3.x - sl_sw3.base_x) > 3, "swap offsets both slots")
ui_shop.tick_juice(stage, pool, vm_sw, 0.30)
assert_all_slots_at_rest(pool, "after swap")

-- 7. SELL: the departing portrait uses its original slot and the survivor stays put.
assert(app:sell_pet(2))
assert(not shop_ref.team[2] and shop_ref.team[3].uid == middle.uid)
local vm_s1, _, snd_s1 = render_and_ingest()
assert(snd_s1 ~= nil, "sell sound present")
ui_shop.tick_juice(stage, pool, vm_s1, 0.12)
local h_ghost2, sl_ghost2 = slot_holder(pool, "team_2")
local h_surv3 = slot_holder(pool, "team_3")
assert(h_ghost2 and h_ghost2.y > sl_ghost2.base_y + 8 and h_ghost2.sx < 0.88, "sale animates the original slot 2")
near(h_surv3.sx, 1.0, 0.002, "surviving slot 3 stays intact")
ui_shop.tick_juice(stage, pool, vm_s1, 0.30)
assert(not h_ghost2.visible, "slot 2 ghost hidden after sell completes")
assert_all_slots_at_rest(pool, "after first sell")

-- Selling the last pet lifts its portrait in slot 3.
assert(app:sell_pet(3))
local vm_s2 = render_and_ingest()
ui_shop.tick_juice(stage, pool, vm_s2, 0.12)
local h_sold_last, sl_sold_last = slot_holder(pool, "team_3")
assert(h_sold_last and h_sold_last.visible and h_sold_last.y > sl_sold_last.base_y + 8 and h_sold_last.rz > 3,
    "last sale animates the departing portrait in slot 3")
ui_shop.tick_juice(stage, pool, vm_s2, 0.30)
assert(not h_sold_last.visible, "last-slot sell ghost hidden when finished")
assert_all_slots_at_rest(pool, "after last-slot sell")

-- 8. ERROR (global empty_team on battle submit): ToastBar shakes and returns to resting base x
local ok_sub = app:submit_turn()
eq(ok_sub, nil, "empty team submit fails")
local vm_err, _, snd_err = render_and_ingest()
local err_base_x = resting_text_x(vm_err)
eq(snd_err and snd_err.staticId, audio_catalog.SOUND_IDS.error, "error sound")
eq(bg.imageColor, common.hex(common.THEME.shop_toast_error_fill), "error tint before animation")
local did_lift, did_shake = false, false
for _ = 1, 28 do
    ui_shop.tick_juice(stage, pool, vm_err, 0.01)
    did_lift = did_lift or rim.y > dock.y
    did_shake = did_shake or math.abs(rim.x) > 1
    assert(rim.y - rim.h / 2 >= -252 and rim.y + rim.h / 2 <= -198, "animated rim remains in the dock")
    near(bg.x, rim.x, 0.01, "animated fill x")
    near(toast.x, rim.x + err_base_x, 0.01, "animated label x")
    near(toast.y, rim.y, 0.01, "animated label y")
    if vm_err.coach.active and vm_err.coach.can_skip then
        for _, name in ipairs({"BtnCoachSkipBg", "BtnCoachSkipLabel", "BtnCoachSkipHit"}) do
            local part = sf:GetChild(name)
            near(part.x, rim.x + dock.skip_x, 0.01, name .. " animated x")
            near(part.y, rim.y, 0.01, name .. " animated y")
            assert(part.active and part.visible, name .. " remains available during the error")
        end
        assert(toast.x + toast.w / 2 < skip.x - skip.w / 2)
        assert(skip.y - skip.h / 2 >= -252 and skip.y + skip.h / 2 <= -198)
    end
end
assert(did_lift and did_shake, "global error moves the dock on both axes")
near(toast.x, err_base_x, 0.01, "ToastBar x restored after error")
near(toast.y, dock.y, 0.01, "ToastBar y restored after error")

-- 9. SLEEPING PILL FAINT + RAPID CLICKS + PAGE-SWITCH reset_juice ZERO RESIDUE
shop_ref.gold = 20
shop_ref.pets[1] = { id = "ant", cost = 3, base_cost = 3, frozen = false }
shop_ref.pets[2] = { id = "fish", cost = 3, base_cost = 3, frozen = false }
shop_ref.foods[1] = { id = "sleeping_pill", cost = 1, base_cost = 1, frozen = false }
assert(app:buy_pet(1, 5))
local vm_r1 = render_and_ingest()
ui_shop.tick_juice(stage, pool, vm_r1, 0.05)
assert(app:buy_pet(2))
local vm_r2, evs_r2 = render_and_ingest()
eq(evs_r2[1].target_slot, 1, "implicit purchase feedback uses the actual free slot")
ui_shop.tick_juice(stage, pool, vm_r2, 0.06)
assert(ui_shop.has_active_juice(), "rapid clicks active")
assert(slot_holder(pool, "team_1").sx ~= 1.0 and slot_holder(pool, "team_5").sx ~= 1.0, "both sparse purchases animate")
ui_shop.tick_juice(stage, pool, vm_r2, 0.50)

shop_ref.foods[2] = { id = "sushi", cost = 1, base_cost = 1, frozen = false }
assert(app:feed_food(2))
local vm_group = render_and_ingest()
local group = ui_shop.tick_juice(stage, pool, vm_group, 0.14)
assert(group.slots["team:1"] and group.slots["team:5"] and not group.slots["team:2"], "group food animates occupied slots")
ui_shop.tick_juice(stage, pool, vm_group, 0.50)

-- Feed sleeping pill to slot 1; the pet in slot 5 keeps its position.
assert(app:feed_food(1, 1))
local vm_pill, _, snd_pill = render_and_ingest()
eq(snd_pill and snd_pill.staticId, audio_catalog.SOUND_IDS.faint, "sleeping pill prioritizes faint sound")
ui_shop.tick_juice(stage, pool, vm_pill, 0.14)
local h_faint = slot_holder(pool, "team_1")
assert(h_faint and h_faint.visible and h_faint.rz < -5, "sleeping pill faint tilts departing ghost at team_1")
near(slot_holder(pool, "team_5").sx, 1.0, 0.002, "distant survivor is not affected by pill animation")

-- Simulate page switch (shop -> battle/lobby/petpedia): reset_juice must leave ZERO residue!
ui_shop.reset_juice(pool, stage)
eq(ui_shop.has_active_juice(), false, "reset_juice clears active flag")
eq(ui_shop.pop_sound(), nil, "reset_juice clears pending sound")
assert_all_slots_at_rest(pool, "after reset_juice")
near(toast.x, resting_text_x(vm_pill), 0.01, "ToastBar x restored on reset_juice")
near(toast.y, dock.y, 0.01, "ToastBar y restored after reset_juice")

-- 10. Non-shop screen feedback uses pick_sound (never pushes stale tracks into shop_juice across screen switch)
assert(app:return_to_lobby())
app.shop_ctrl:emit_feedback({kind = "error", reason = "replay_mismatch", text = "非商店页异常提示"})
local non_shop_evs = app:drain_feedback()
local non_shop_snd = ui_shop.pick_sound(non_shop_evs)
eq(non_shop_snd and non_shop_snd.staticId, audio_catalog.SOUND_IDS.error, "non-shop error still resolves error audio cue")
eq(ui_shop.has_active_juice(), false, "non-shop feedback must NEVER enqueue stale shop_juice tracks")
assert(app:continue_match())
local vm_back = app:view_model()
ui_shop.render(stage, pool, vm_back)
eq(ui_shop.has_active_juice(), false, "returning to shop has zero stale ToastBar shake")
near(toast.x, resting_text_x(vm_back), 0.01, "ToastBar x clean on return to shop")

local vm_dock = app:view_model()
vm_dock.coach = {active = true, can_skip = true, text = "引导 2/3", target_kind = "food", target_indices = {3}}
vm_dock.last_feedback = nil
ui_shop.render(stage, pool, vm_dock)
eq(toast.text, "引导 2/3：点「切换食物 ›」再喂食友军", "step 2 food pager prompt")
eq(toast.horizontalAlignment, "Left", "two-zone prompt is left aligned")
eq(toast.w, dock.split_text_width, "food pager and skip use separate regions")
eq(skip.active, true, "skip active during food pager prompt")

vm_dock.coach.can_skip = false
ui_shop.render(stage, pool, vm_dock)
eq(toast.horizontalAlignment, "Middle", "coach prompt is centred when skipping is disabled")
eq(skip.active, false, "can_skip false disarms hit area")
eq(skip.visible, false, "can_skip false hides hit area")

vm_dock.coach.active = false
vm_dock.last_feedback = {kind = "buy", text = "购入"}
ui_shop.render(stage, pool, vm_dock)
eq(toast.text, "购入", "normal feedback remains visible after skip")
eq(toast.w, dock.single_width - 2 * dock.text_inset, "normal feedback uses the full label")
eq(toast.horizontalAlignment, "Middle", "normal feedback is centred")
eq(skip.active, false, "normal feedback leaves skip disarmed")

ui_shop.render(stage, pool, vm_dock, {show_fb = false})
for _, part in ipairs({rim, bg, toast, skip}) do
    assert(not part.visible and not part.active, part.name .. " is hidden and inactive with no prompt")
end

-- 11. Release-profile online sell ghost (e.g. reed_turtle) maps cleanly via RELEASE_ART_MAP in PortraitPool
local vm_rel = app:view_model()
ui_shop.render(stage, pool, vm_rel)
local rel_sell_snd, rel_sell_cnt = ui_shop.ingest_feedback({
    {seq = 9001, kind = "sell", soundKey = "sell", slot = 5, item_id = "reed_turtle", gold_delta = 1, text = "出售 芦纹龟，获得 +1 金币。"},
}, vm_rel)
eq(rel_sell_cnt, 1, "release reed_turtle sell ingested")
assert(rel_sell_snd ~= nil, "release sell sound present")
ui_shop.tick_juice(stage, pool, vm_rel, 0.12)
local h_rel_ghost, sl_rel_ghost = slot_holder(pool, "ghost_team_5")
near(slot_holder(pool, "team_5").sx, 1.0, 0.002, "a live pet in the slot keeps its separate portrait")
assert(h_rel_ghost and h_rel_ghost.visible and h_rel_ghost.y > sl_rel_ghost.base_y + 8,
    "reed_turtle sell ghost renders via RELEASE_ART_MAP and lifts cleanly")
ui_shop.tick_juice(stage, pool, vm_rel, 0.35)
assert(not h_rel_ghost.visible, "reed_turtle sell ghost hides after animation finishes")
assert_all_slots_at_rest(pool, "after release reed_turtle sell ghost")

print("shop juice wiring tests passed (" .. _VERSION .. ")")
