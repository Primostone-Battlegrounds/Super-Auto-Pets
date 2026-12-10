-- Negative & concurrency regression tests for A5 Shared Portrait Pool Integrity.
-- Runs on both Lua 5.3 and Lua 5.4 via scripts/check-turtle.sh.
package.path = "src/?.lua;src/?/init.lua;platform/?.lua;" .. package.path

local art = require("autopets.art_turtle")
local common = require("turtle_ui_common")
local renderer_mod = require("turtle_portrait_renderer")
local ui_shop = require("turtle_ui_shop")
local ui_battle = require("turtle_ui_battle")
local ui_overlays = require("turtle_ui_overlays")
local petpedia = require("turtle_petpedia")

local saved_enum = _G.Enum
local saved_color = _G.Color
_G.Enum = {
    ImageSource = { StaticReference = "StaticReference" },
    ImageType = { Basic = "Basic", Stretch = "Stretch" },
}
_G.Color = {
    FromRGBA = function(r, g, b, a)
        return ((a & 0xFF) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)
    end,
}

local function make_node(name, children)
    local n = {
        name = name,
        active = true,
        visible = true,
        x = 0, y = 0, w = 0, h = 0,
        sx = 1, sy = 1, rx = 0, ry = 0, rz = 0,
        text = "",
        image = nil,
        imageColor = nil,
        bgColor = nil,
        fontColor = nil,
        children = {},
        by_name = {},
    }
    for _, ch in ipairs(children or {}) do
        n.children[#n.children + 1] = ch
        n.by_name[ch.name] = ch
    end
    function n:GetChild(cname) return self.by_name[cname] end
    function n:FindChild(path)
        local cur = self
        for seg in string.gmatch(path, "[^/]+") do
            cur = cur and cur.by_name[seg]
            if not cur then return nil end
        end
        return cur
    end
    function n:SetActive(v) self.active = v == true end
    function n:SetVisible(v) self.visible = v == true end
    function n:SetImage(_, id) self.image = id end
    function n:SetAnchoredPosition(x, y) self.x, self.y = x, y end
    function n:GetAnchoredPosition() return self.x, self.y end
    function n:SetSizeDelta(w, h) self.w, self.h = w, h end
    function n:SetLocalScale(sx, sy) self.sx, self.sy = sx, sy end
    function n:SetLocalRotation(rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end
    function n:SetAsLastSibling() end
    return n
end

local function make_slot_holder(name, cap)
    local ch = {}
    for i = 1, cap do
        ch[#ch + 1] = make_node("Layer" .. i)
    end
    ch[#ch + 1] = make_node("FlashOverlay")
    return make_node(name, ch)
end

local function make_stage(detail_capacity)
    local pool_slots = {}
    for i = 1, #common.SLOT_CAPS do
        pool_slots[i] = make_slot_holder("Slot" .. i, i == 11 and detail_capacity or common.SLOT_CAPS[i])
    end

    local unit_bases = {}
    for i = 1, 5 do
        unit_bases[#unit_bases + 1] = make_node("TeamPad" .. i)
        unit_bases[#unit_bases + 1] = make_node("OfferFrame" .. i)
    end
    for i = 1, 2 do
        unit_bases[#unit_bases + 1] = make_node("FoodFrame" .. i)
    end
    unit_bases[#unit_bases + 1] = make_node("RewardFrame")

    local team_cards = {}
    for i = 1, 5 do
        team_cards[i] = make_node("Team" .. i, {
            make_node("LvPill"), make_node("PerkTag"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpFace"), make_node("HpVal"),
            make_node("Name"), make_node("Hit"),
        })
    end

    local offer_cards = {}
    for i = 1, 5 do
        offer_cards[#offer_cards + 1] = make_node("Offer" .. i, {
            make_node("TopLeft"), make_node("TopRight"),
            make_node("CoinIcon"), make_node("FreezeIcon"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpFace"), make_node("HpVal"),
            make_node("Name"), make_node("Hit"),
        })
    end
    for i = 1, 2 do
        offer_cards[#offer_cards + 1] = make_node("Food" .. i, {
            make_node("TopRight"), make_node("CoinIcon"), make_node("FreezeIcon"),
            make_node("EffectTag"), make_node("Name"), make_node("Hit"),
        })
    end
    offer_cards[#offer_cards + 1] = make_node("Reward1", {
        make_node("TopTag"), make_node("CoinIcon"),
        make_node("AtkFace"), make_node("AtkVal"),
        make_node("HpFace"), make_node("HpVal"),
        make_node("Name"), make_node("Hit"),
    })

    local preview_layers = {}
    for l = 1, 44 do preview_layers[l] = make_node("Layer" .. l) end
    local shop_front = make_node("ShopFront", {
        make_node("FrontSign"), make_node("ShelfSign"),
        make_node("BtnFoodNextLabel"), make_node("BtnFoodNextHit"),
        make_node("Tooltip", {
            make_node("Paper"), make_node("Header"),
            make_node("TipTierBg"), make_node("TipTierVal"),
            make_node("TipCoinIcon"), make_node("TipCoinVal"),
            make_node("Body"),
            make_node("PreviewBg"), make_node("PreviewPortrait", preview_layers),
            make_node("PreviewName"), make_node("PreviewDesc"),
            make_node("PreviewAtkFace"), make_node("PreviewAtkVal"),
            make_node("PreviewHpFace"), make_node("PreviewHpVal"),
            make_node("PreviewPerkIcon"),
        }),
        make_node("BtnRerollBg"), make_node("BtnRerollLabel"), make_node("BtnRerollHit"), make_node("BtnRerollCoin"),
        make_node("BtnCtxActionBg"), make_node("BtnCtxActionLabel"), make_node("BtnCtxActionHit"), make_node("BtnSellCoin"),
        make_node("ToastBg"), make_node("ToastBar"),
        make_node("BtnBattleBg"), make_node("BtnBattleLabel"), make_node("BtnBattleHit"),
    })

    local battle_front = make_node("BattleFront", {
        make_node("PlayBg"),
        make_node("BtnPrevLabel"), make_node("BtnPauseLabel"), make_node("BtnNextLabel"),
        make_node("BtnSpeedLabel"), make_node("BtnSkipLabel"),
        make_node("EventBg"), make_node("EventText"),
        make_node("PlayerTag"), make_node("EnemyTag"),
        make_node("SkillGlow1"), make_node("SkillGlow2"),
        make_node("ImpactOuter"), make_node("ImpactInner"),
        make_node("ProjTrail"), make_node("ProjCore"),
        make_node("Dust1"), make_node("Dust2"),
        make_node("Pop1"), make_node("Pop2"), make_node("Pop3"), make_node("Pop4"),
    })

    local settle_base = make_node("SettlementBase", {
        make_node("CardPaper"), make_node("Showcase"),
    })
    local settle_front = make_node("SettlementFront", {
        make_node("ModeBadge"), make_node("ResultTitle"),
        make_node("WinIcon"), make_node("RoundIcon"),
        make_node("BtnReplayBg"), make_node("BtnReplayLabel"), make_node("BtnReplayHit"),
        make_node("BtnNextRoundBg"), make_node("BtnNextRoundLabel"), make_node("BtnNextRoundHit"),
        make_node("BtnToLobbyBg"), make_node("BtnToLobbyLabel"), make_node("BtnToLobbyHit"),
    })

    local codex_base_ch = { make_node("BookPaper"), make_node("DetailStage") }
    local codex_front_ch = {
        make_node("Heading"), make_node("Counts"),
        make_node("BtnCloseLabel"), make_node("BtnCloseHit"),
        make_node("TabPetsLabel"), make_node("TabRareLabel"), make_node("TabTokensLabel"),
        make_node("TabFoodsLabel"), make_node("TabPerksLabel"),
        make_node("BtnTierFilterLabel"), make_node("BtnTierFilterHit"),
        make_node("DetailHeader"), make_node("DetailTierBg"), make_node("DetailTierVal"),
        make_node("DetailCoinIcon"), make_node("DetailCoinVal"),
        make_node("DetailStats"), make_node("DetailSkills"),
        make_node("BtnPrevPageLabel"), make_node("PageInfo"), make_node("BtnNextPageLabel"),
    }
    for i = 1, 6 do
        codex_base_ch[#codex_base_ch + 1] = make_node("Card" .. i)
        codex_front_ch[#codex_front_ch + 1] = make_node("CardLabel" .. i)
        codex_front_ch[#codex_front_ch + 1] = make_node("CardHit" .. i)
    end

    local standings_ch = {}
    for i = 1, 8 do
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Rank")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Text")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Heart")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Life")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Trophy")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Wins")
    end

    local stage = make_node("Stage", {
        make_node("UnitBases", unit_bases),
        make_node("ModalScrim"),
        make_node("PortraitPool", pool_slots),
        make_node("TeamFront", team_cards),
        make_node("OfferFront", offer_cards),
        shop_front,
        battle_front,
        settle_base,
        settle_front,
        make_node("StandingsTable", standings_ch),
        make_node("PetpediaBase", codex_base_ch),
        make_node("PetpediaFront", codex_front_ch),
        make_node("WinVal"),
        make_node("Heart1"), make_node("Heart2"), make_node("Heart3"), make_node("Heart4"), make_node("Heart5"),
        make_node("Summary"),
    })
    return stage
end

-- A full-quality coat fits in one holder. The other animal keeps all 44 base
-- layers when that holder is busy; reusing it for another pet clears its marks.
do
    local pool = common.new_portrait_pool(make_stage(47), art)
    pool.begin_frame("battle")
    local hero = pool.place("p1", "tiger", "pet", -20, 0, {strict = true})
    local second = pool.place("e1", "leopard", "pet", 20, 0, {strict = true})
    assert(hero == "Slot11" and pool.renderer.slots[hero].active_count == 47)
    assert(second ~= hero and pool.renderer.slots[second].active_count == 44)
    pool.end_frame()
    pool.begin_frame("petpedia")
    local card = pool.place("detail", "leopard", "pet", 0, 0, {featured = true})
    assert(card == hero and pool.renderer.slots[card].active_count == 47)
    pool.place("detail", "ant", "pet", 0, 0, {featured = true})
    assert(not pool.renderer.slots[card].layers[47].node.visible)
    pool.end_frame()
end

local function assert_full_44l(pool, tag)
    local key = assert(pool.get_key(tag), "missing portrait slot for tag: " .. tostring(tag))
    local slot = assert(pool.renderer.get_slot(key), "missing renderer slot for key: " .. tostring(key))
    assert(slot.capacity == 44, string.format("%s expected 44L slot, got %dL (%s)", tag, slot.capacity, key))
    assert(slot.active_count == 44, string.format("%s expected 44 active layers, got %d", tag, slot.active_count))
    -- Layers 41..44 carry eyes & highlights: MUST be active & visible!
    for l = 41, 44 do
        local lc = slot.layers[l]
        assert(lc and lc.active == true and lc.visible == true,
            string.format("%s layer %d (eyes/highlights) not active/visible!", tag, l))
    end
end

local ok_all, err_all = pcall(function()
    local lookup = common.make_sticker_lookup(art)

    -- =========================================================================
    -- 1. NEGATIVE TEST: Direct renderer MUST fail loudly on #defs > capacity
    -- =========================================================================
    do
        local r = renderer_mod.new({ lookup = lookup, scale = 2.0, max_layers = 44 })
        for _, cap in ipairs({24, 36, 40, 43}) do
            local key = "Small" .. cap
            local holder = make_slot_holder(key, cap)
            r.bind_slot(key, holder, { max_layers = cap, scale = 2.0 })
            local ok, err = pcall(r.set_portrait, key, "turtle", { kind = "pet", scale = 2.0 })
            assert(not ok, "44L turtle into " .. cap .. "L slot MUST fail loudly (never silently truncate)")
            assert(tostring(err):find("portrait layer overflow", 1, true),
                "unexpected error message: " .. tostring(err))
            local slot = r.get_slot(key)
            assert(slot.active_count == 0, "failed overflow must not partially activate layers")
            assert(r.get_last_error() and r.get_last_error():find("required=44", 1, true),
                "last_error must record required=44")
        end
        assert(r.stats().capacity_errors == 4, "expected 4 capacity_errors, got " .. tostring(r.stats().capacity_errors))
        -- Verify food (<=20L) succeeds cleanly in 24L slot
        r.set_portrait("Small24", "chocolate", { kind = "food", scale = 2.0 })
        assert(r.get_slot("Small24").active_count == #lookup("chocolate", "food"),
            "20L food must render completely into 24L slot")
    end

    -- =========================================================================
    -- 2. NEGATIVE TEST: Pool MUST refuse placing a 12th normal 44L animal into 24L
    -- =========================================================================
    do
        local stage = make_stage()
        local pool = common.new_portrait_pool(stage, art)
        local pets12 = {
            "ant", "beaver", "cricket", "duck", "fish", "horse",
            "mosquito", "otter", "pig", "crab", "flamingo", "turtle",
        }
        pool.begin_frame("neg_test")
        for i = 1, 11 do
            local key = pool.place("pet_" .. i, pets12[i], "pet", i * 10, 0, { scale = 2.0 })
            assert(key ~= nil, "expected 44L slot for pet_" .. i)
            assert_full_44l(pool, "pet_" .. i)
        end
        -- 12th normal 44L animal MUST be refused even though 2x24L slots are free!
        local k12, err12 = pool.place("pet_12", pets12[12], "pet", 120, 0, { scale = 2.0 })
        assert(k12 == nil and err12 and err12:find("capacity exhausted", 1, true),
            "12th normal 44L animal must be rejected, never stuffed into 24L slot")
        assert(pool.stats().capacity_rejections == 1, "capacity_rejections must increment")
        assert(pool.renderer.stats().capacity_errors == 0, "renderer must never even see an invalid slot assignment")
        -- Strict mode must error loudly
        local ok_strict, err_strict = pcall(pool.place, "pet_12_strict", pets12[12], "pet", 120, 0, {
            scale = 2.0, strict = true,
        })
        assert(not ok_strict and tostring(err_strict):find("capacity exhausted", 1, true),
            "strict mode must error loudly on capacity exhaustion")
        -- Meanwhile both 24L slots remain intact and accept 20L foods cleanly
        local kf1 = pool.place("food_1", "chocolate", "food", 200, 0, { scale = 2.0 })
        local kf2 = pool.place("food_2", "apple", "food", 300, 0, { scale = 2.0 })
        assert(kf1 and pool.slot_capacity("food_1") == 20, "food_1 must use 24L slot")
        assert(kf2 and pool.slot_capacity("food_2") == 20, "food_2 must use 24L slot")
        pool.end_frame()
    end

    -- =========================================================================
    -- 3. CONCURRENCY TEST: Petpedia (6 grid + 1 detail = 7 animals) & tab switch
    -- =========================================================================
    do
        local stage = make_stage()
        local pool = common.new_portrait_pool(stage, art)
        local ped_pets = {
            { id = "ant", name = "蚂蚁", art_id = "ant", art_kind = "pet", tier = 1, attack = 2, health = 2 },
            { id = "beaver", name = "海狸", art_id = "beaver", art_kind = "pet", tier = 1, attack = 3, health = 2 },
            { id = "cricket", name = "蟋蟀", art_id = "cricket", art_kind = "pet", tier = 1, attack = 1, health = 2 },
            { id = "duck", name = "鸭子", art_id = "duck", art_kind = "pet", tier = 1, attack = 2, health = 3 },
            { id = "fish", name = "鱼", art_id = "fish", art_kind = "pet", tier = 1, attack = 2, health = 2 },
            { id = "otter", name = "水獭", art_id = "otter", art_kind = "pet", tier = 1, attack = 1, health = 3 },
        }
        local vm = {
            petpedia = {
                category = "pets", tier = 0, page = 1, total_pages = 10,
                counts = { pets = 60, rare = 1, tokens = 7, foods = 27, perks = 11 },
                items = ped_pets, selected = ped_pets[1],
            },
        }
        ui_overlays.render_petpedia(stage, pool, vm)
        for i = 1, 6 do assert_full_44l(pool, "codex_" .. i) end
        assert_full_44l(pool, "codex_preview")
        assert(pool.renderer.stats().capacity_errors == 0)

        -- Re-render identical Petpedia view -> ZERO layer_setup writes, ZERO evictions!
        pool.renderer.reset_stats()
        pool.reset_stats()
        ui_overlays.render_petpedia(stage, pool, vm)
        assert(pool.renderer.stats().layer_setup == 0,
            "Petpedia re-render must cause 0 layer_setup writes, got " .. tostring(pool.renderer.stats().layer_setup))
        assert(pool.stats().evictions == 0, "Petpedia re-render must cause 0 evictions")

        -- Switch to Foods tab (7 items <= 20L), then back to Pets tab (7 items = 44L)
        local ped_foods = {
            { id = "apple", name = "苹果", art_id = "apple", art_kind = "food", tier = 1 },
            { id = "honey", name = "蜂蜜", art_id = "honey", art_kind = "food", tier = 1 },
            { id = "chocolate", name = "巧克力", art_id = "chocolate", art_kind = "food", tier = 5 },
            { id = "melon", name = "甜瓜", art_id = "melon", art_kind = "food", tier = 6 },
            { id = "steak", name = "牛排", art_id = "steak", art_kind = "food", tier = 6 },
            { id = "pizza", name = "披萨", art_id = "pizza", art_kind = "food", tier = 6 },
        }
        vm.petpedia.category = "foods"
        vm.petpedia.items = ped_foods
        vm.petpedia.selected = ped_foods[3]
        ui_overlays.render_petpedia(stage, pool, vm)
        assert(pool.renderer.stats().capacity_errors == 0)
        for i = 1, 6 do
            local key = assert(pool.get_key("codex_" .. i))
            assert(pool.renderer.get_slot(key).active_count == #lookup(ped_foods[i].art_id, "food"))
        end

        vm.petpedia.category = "pets"
        vm.petpedia.items = ped_pets
        vm.petpedia.selected = ped_pets[6]
        ui_overlays.render_petpedia(stage, pool, vm)
        for i = 1, 6 do assert_full_44l(pool, "codex_" .. i) end
        assert_full_44l(pool, "codex_preview")
        assert(pool.renderer.stats().capacity_errors == 0)
        pool.renderer.reset_stats()
        pool.reset_stats()
        ui_overlays.render_petpedia(stage, pool, vm)
        assert(pool.renderer.stats().layer_setup == 0, "Pets tab steady-state must do 0 layer_setup writes")
        assert(pool.stats().evictions == 0)
    end

    -- =========================================================================
    -- 4. CONCURRENCY TEST: Full Shop (5 team + 5 offers + 2 foods + 1 reward + ghost)
    -- =========================================================================
    do
        local stage = make_stage()
        local pool = common.new_portrait_pool(stage, art)
        local shop_vm = {
            tier = 5, can_reroll = true, can_battle = true, team_size = 5,
            team_slots = {
                { id = "turtle", name = "乌龟", art_id = "turtle", art_kind = "pet", attack = 2, health = 5, level = 2, xp = 3 },
                { id = "otter", name = "水獭", art_id = "otter", art_kind = "pet", attack = 4, health = 5, level = 1, xp = 1 },
                { id = "penguin", name = "企鹅", art_id = "penguin", art_kind = "pet", attack = 3, health = 4, level = 1, xp = 0 },
                { id = "bison", name = "野牛", art_id = "bison", art_kind = "pet", attack = 6, health = 6, level = 1, xp = 0 },
                { id = "monkey", name = "猴子", art_id = "monkey", art_kind = "pet", attack = 3, health = 5, level = 1, xp = 0 },
            },
            pets = {
                { id = "ant", name = "蚂蚁", art_id = "ant", art_kind = "pet", tier = 1, cost = 3, attack = 2, health = 2 },
                { id = "deer", name = "鹿", art_id = "deer", art_kind = "pet", tier = 4, cost = 3, attack = 2, health = 2 },
                { id = "shark", name = "鲨鱼", art_id = "shark", art_kind = "pet", tier = 5, cost = 3, attack = 4, health = 4 },
                { id = "rhino", name = "犀牛", art_id = "rhino", art_kind = "pet", tier = 5, cost = 3, attack = 6, health = 9 },
                { id = "dragon", name = "龙", art_id = "dragon", art_kind = "pet", tier = 6, cost = 3, attack = 6, health = 8 },
            },
            foods = {
                { id = "chocolate", name = "巧克力", art_id = "chocolate", art_kind = "food", cost = 3 },
                { id = "melon", name = "甜瓜", art_id = "melon", art_kind = "food", cost = 3 },
            },
            rewards = {
                { id = "mammoth", name = "猛犸", art_id = "mammoth", art_kind = "pet", cost = 0, attack = 3, health = 10 },
            },
        }
        local vm = { screen = "shop", mode = "arena", hud = { gold = 10, lives = 5, wins = 4, round = 9 }, shop = shop_vm }
        ui_shop.render(stage, pool, vm, { food_offset = 0, show_fb = false })

        for i = 1, 5 do
            assert_full_44l(pool, "team_" .. i)
            assert_full_44l(pool, "pet_" .. i)
        end
        assert_full_44l(pool, "reward_1")
        assert(pool.slot_capacity("food_1") == 20 and pool.renderer.get_slot(pool.get_key("food_1")).active_count == #lookup("chocolate", "food"))
        assert(pool.slot_capacity("food_2") == 20 and pool.renderer.get_slot(pool.get_key("food_2")).active_count == #lookup("melon", "food"))
        assert(pool.renderer.stats().capacity_errors == 0)

        -- Re-render Shop (selecting a slot) -> ZERO layer_setup writes & ZERO evictions
        pool.renderer.reset_stats()
        pool.reset_stats()
        shop_vm.team_slots[1].selected = true
        ui_shop.render(stage, pool, vm, { food_offset = 0, show_fb = false })
        assert(pool.renderer.stats().layer_setup == 0,
            "Shop re-render must do 0 layer_setup writes, got " .. tostring(pool.renderer.stats().layer_setup))
        assert(pool.stats().evictions == 0, "Shop re-render must do 0 evictions")

        -- Sell team_5 -> slot frees up -> ghost uses freed 44L slot, then releases cleanly
        shop_vm.team_slots[5] = { empty = true }
        ui_shop.render(stage, pool, vm, { food_offset = 0, show_fb = false })
        assert(pool.get_key("team_5") == nil, "empty team_5 must be released by end_frame")
        local gkey = pool.place("ghost_team_5", "monkey", nil, -528, 84, { scale = 2.28, allow_exit_fallback = true })
        assert(gkey ~= nil and not pool.is_exit_fallback("ghost_team_5"),
            "sell ghost with freed 44L slot must use full 44L")
        assert_full_44l(pool, "ghost_team_5")
        assert(pool.release("ghost_team_5") == true and pool.get_key("ghost_team_5") == nil,
            "pool.release must free finished shop ghost slot")

        -- Edge case: 11 full animals + 1 empty food slot + 1 simultaneous ghost_team -> falls back cleanly to 12L exit spirit
        shop_vm.team_slots[5] = { id = "bus", name = "巴士", art_id = "bus", art_kind = "token", attack = 5, health = 5, level = 1, xp = 0 }
        shop_vm.foods[2] = { empty = true }
        ui_shop.render(stage, pool, vm, { food_offset = 0, show_fb = false })
        assert_full_44l(pool, "team_5")
        local gkey2 = pool.place("ghost_team_5", "deer", nil, -528, 84, { scale = 2.28, allow_exit_fallback = true })
        assert(gkey2 ~= nil and pool.is_exit_fallback("ghost_team_5") == true,
            "overflow shop ghost must use complete low-layer exit asset in free 24L slot")
        assert(pool.renderer.get_slot(gkey2).active_count == #common.EXIT_GHOST_LAYERS)
        assert(pool.renderer.stats().capacity_errors == 0)
        pool.release("ghost_team_5")
    end

    -- =========================================================================
    -- 5. CONCURRENCY TEST: 5v5 Battle (10 live + simultaneous faints + same-slot summons + 3 ghosts)
    -- =========================================================================
    do
        local stage = make_stage()
        local pool = common.new_portrait_pool(stage, art)
        local pet_index = petpedia.build_index()

        local function unit(uid, id, kind)
            return { uid = uid, id = id, art_id = id, art_kind = kind or "pet", attack = 5, health = 5, level = 1, xp = 0 }
        end

        local bvm = {
            active = true, round = 8, paused = false, speed = 1, opponent_label = "劲敌战队",
            board = {
                player = {
                    unit(1, "deer"), unit(2, "sheep"), unit(3, "rooster"), unit(4, "spider"), unit(5, "fly"),
                },
                enemy = {
                    unit(11, "deer"), unit(12, "sheep"), unit(13, "whale"), unit(14, "turtle"), unit(15, "tiger"),
                },
            },
            frame = { poses = {}, ghosts = {} },
        }
        local vm = {
            screen = "battle",
            hud = { lives = 4, max_lives = 5, wins = 6, round = 8 },
            settings = { screen_shake = false },
            battle = bvm,
        }

        -- Initial 5v5 render: all 10 live animals get 44L slots
        ui_battle.render(stage, pool, vm, pet_index, 0)
        for _, u in ipairs(bvm.board.player) do assert_full_44l(pool, "bu_player_" .. u.uid) end
        for _, u in ipairs(bvm.board.enemy) do assert_full_44l(pool, "bu_enemy_" .. u.uid) end
        assert(pool.renderer.stats().capacity_errors == 0)

        -- 10 steady animation frames -> ZERO layer_setup writes, ZERO evictions
        pool.renderer.reset_stats()
        pool.reset_stats()
        for f = 1, 10 do
            ui_battle.render(stage, pool, vm, pet_index, f * 0.016)
        end
        assert(pool.renderer.stats().layer_setup == 0,
            "10 steady battle frames must have 0 layer_setup writes, got " .. tostring(pool.renderer.stats().layer_setup))
        assert(pool.stats().evictions == 0)

        -- Simultaneous faints + same-slot summons!
        -- bu_player_1 (deer) -> summons bu_player_101 (bus) in slot 1
        -- bu_player_2 (sheep) -> summons bu_player_102 (ram) in slot 2
        -- bu_enemy_11 (deer) -> summons bu_enemy_201 (bus) in slot 1
        -- All 3 departing parents fly off simultaneously (10 live + 3 ghosts = 13 total actors!)
        bvm.board.player[1] = unit(101, "bus", "token")
        bvm.board.player[2] = unit(102, "ram", "token")
        bvm.board.enemy[1] = unit(201, "bus", "token")
        bvm.frame.ghosts = {
            [1] = { side = "player", slot = 1, unit = { uid = 1, id = "deer" } },
            [2] = { side = "player", slot = 2, unit = { uid = 2, id = "sheep" } },
            [11] = { side = "enemy", slot = 1, unit = { uid = 11, id = "deer" } },
        }
        bvm.frame.poses = {
            [1] = { dx = -18, dy = 24, rotZ = -18, alpha = 0.85, knockback = true },
            [2] = { dx = -12, dy = 18, rotZ = -12, alpha = 0.80, knockback = true },
            [11] = { dx = 18, dy = 24, rotZ = 18, alpha = 0.85, knockback = true },
        }

        ui_battle.render(stage, pool, vm, pet_index, 0.2)
        -- ALL 10 live animals (including newly summoned tokens!) MUST hold full 44L slots
        for _, u in ipairs(bvm.board.player) do assert_full_44l(pool, "bu_player_" .. u.uid) end
        for _, u in ipairs(bvm.board.enemy) do assert_full_44l(pool, "bu_enemy_" .. u.uid) end
        -- Count ghosts: 1 full 44L + 2 complete 12L exit-spirit fallbacks
        local full_ghosts, fallback_ghosts = 0, 0
        for _, gspec in ipairs({{side = "player", uid = 1}, {side = "player", uid = 2}, {side = "enemy", uid = 11}}) do
            local tag = "bu_" .. gspec.side .. "_" .. gspec.uid
            local key = assert(pool.get_key(tag), "missing slot for ghost " .. tag)
            local slot = pool.renderer.get_slot(key)
            if pool.is_exit_fallback(tag) then
                fallback_ghosts = fallback_ghosts + 1
                assert(slot.capacity == 20 and slot.active_count == #common.EXIT_GHOST_LAYERS,
                    "fallback ghost must render complete 12L exit spirit in 24L slot")
            else
                full_ghosts = full_ghosts + 1
                assert_full_44l(pool, tag)
            end
        end
        assert(full_ghosts == 1 and fallback_ghosts == 2,
            string.format("expected 1 full-44L ghost + 2 12L exit-spirit ghosts, got %d/%d", full_ghosts, fallback_ghosts))
        assert(pool.renderer.stats().capacity_errors == 0, "zero capacity errors allowed")

        -- Tick 30 consecutive battle animation frames with moving/fading ghosts -> ZERO layer_setup, ZERO eviction thrash!
        pool.renderer.reset_stats()
        pool.reset_stats()
        for f = 1, 30 do
            local alpha = math.max(0.10, 0.85 - f * 0.025)
            bvm.frame.poses[1] = { dx = -18 - f * 2, dy = 24 + f, rotZ = -18 - f, alpha = alpha, knockback = true }
            bvm.frame.poses[2] = { dx = -12 - f * 2, dy = 18 + f, rotZ = -12 - f, alpha = alpha, knockback = true }
            bvm.frame.poses[11] = { dx = 18 + f * 2, dy = 24 + f, rotZ = 18 + f, alpha = alpha, knockback = true }
            ui_battle.render(stage, pool, vm, pet_index, 0.2 + f * 0.016)
        end
        assert(pool.renderer.stats().layer_setup == 0,
            "30 battle ghost frames MUST have 0 layer_setup writes (zero thrash), got " .. tostring(pool.renderer.stats().layer_setup))
        assert(pool.stats().evictions == 0, "30 battle ghost frames MUST have 0 evictions")
        assert(pool.renderer.stats().capacity_errors == 0)

        -- Mid-flight live summon demotion test:
        -- 9 live + 2 ghosts occupying all 11x44L slots, then a 10th live unit spawns mid-flight!
        bvm.board.player[5] = nil -- 9 live units
        bvm.frame.ghosts = {
            [301] = { side = "player", slot = 5, unit = { uid = 301, id = "ant" } },
            [302] = { side = "enemy", slot = 5, unit = { uid = 302, id = "otter" } },
        }
        bvm.frame.poses = {
            [301] = { dx = -10, dy = 10, alpha = 0.7, knockback = true },
            [302] = { dx = 10, dy = 10, alpha = 0.7, knockback = true },
        }
        ui_battle.render(stage, pool, vm, pet_index, 1.0)
        assert_full_44l(pool, "bu_player_301")
        assert_full_44l(pool, "bu_enemy_302")

        -- Now 10th live unit (zombie_fly) spawns in player slot 5 while both ghosts are still fading!
        pool.reset_stats()
        bvm.board.player[5] = unit(505, "zombie_fly", "token")
        ui_battle.render(stage, pool, vm, pet_index, 1.016)
        assert(pool.stats().exit_demotions >= 1, "live summon must demote an exiting ghost from 44L slot")
        for _, u in ipairs(bvm.board.player) do assert_full_44l(pool, "bu_player_" .. u.uid) end
        for _, u in ipairs(bvm.board.enemy) do assert_full_44l(pool, "bu_enemy_" .. u.uid) end
        assert(pool.renderer.stats().capacity_errors == 0)

        -- Next 15 frames after demotion MUST stabilize with 0 layer_setup and 0 evictions!
        pool.renderer.reset_stats()
        pool.reset_stats()
        for f = 1, 15 do
            ui_battle.render(stage, pool, vm, pet_index, 1.032 + f * 0.016)
        end
        assert(pool.renderer.stats().layer_setup == 0,
            "post-demotion frames must stabilize with 0 layer_setup writes, got " .. tostring(pool.renderer.stats().layer_setup))
        assert(pool.stats().evictions == 0)
    end

    -- =========================================================================
    -- 6. CONCURRENCY TEST: Settlement & 8-Seat Ranking UI
    -- =========================================================================
    do
        local stage = make_stage()
        local pool = common.new_portrait_pool(stage, art)
        local standings = {}
        for i = 1, 8 do
            standings[i] = {
                rank = i, name = "席位" .. i, lives = math.max(0, 6 - i),
                wins = 9 - i, active = i <= 6, is_self = i == 2,
            }
        end
        local vm = {
            screen = "settlement",
            team_name = "果敢龟队",
            settlement = {
                mode = "room", round = 9, lives = 4, wins = 7, place = 2,
                outcome = "win", outcome_label = "本轮胜利！", can_next_round = true,
                standings = standings,
                surviving_team = {
                    { id = "turtle", art_id = "turtle", art_kind = "pet" },
                    { id = "hippo", art_id = "hippo", art_kind = "pet" },
                    { id = "gorilla", art_id = "gorilla", art_kind = "pet" },
                    { id = "dragon", art_id = "dragon", art_kind = "pet" },
                    { id = "sloth", art_id = "sloth", art_kind = "pet" },
                },
            },
        }
        ui_overlays.render_settlement(stage, pool, vm)
        for i = 1, 5 do assert_full_44l(pool, "win_" .. i) end
        for i = 1, 8 do
            local rank = stage:FindChild("StandingsTable/Row" .. i .. "Rank")
            assert(rank.text == "#" .. i, "settlement must populate the independent rank for seat " .. i)
        end
        assert(pool.renderer.stats().capacity_errors == 0)
        pool.renderer.reset_stats()
        pool.reset_stats()
        ui_overlays.render_settlement(stage, pool, vm)
        assert(pool.renderer.stats().layer_setup == 0, "Settlement re-render must have 0 layer_setup writes")
        assert(pool.stats().evictions == 0)
        local painted = {}
        local spy = {clear_all = function() painted = {} end,
            place = function(tag, id, _, _, _, draw) painted[tag] = {id = id, mirrored = draw.mirrored} end}
        vm.shop = {team = vm.settlement.surviving_team}
        vm.settlement.surviving_team = {}
        vm.settlement.enemy_surviving_team = {{id = "otter"}}
        vm.settlement.outcome = "loss"
        ui_overlays.render_settlement(stage, spy, vm)
        assert(painted.win_1.id == "otter" and painted.win_1.mirrored and not painted.win_2)
        for _, outcome in ipairs({"draw", "bye", "win"}) do
            vm.settlement.outcome = outcome
            ui_overlays.render_settlement(stage, spy, vm)
            assert(next(painted) == nil, "do not substitute the management formation on " .. outcome)
        end
    end

    -- =========================================================================
    -- 7. FULL 106-ASSET CATALOG INTEGRITY CHECK
    -- =========================================================================
    do
        local stage = make_stage()
        local pool = common.new_portrait_pool(stage, art)
        local checked = 0
        for _, kind in ipairs({"pet", "token", "food", "perk"}) do
            for id in pairs(art[kind]) do
                pool.begin_frame("catalog_" .. kind .. "_" .. id)
                local key = assert(pool.place("item", id, kind, 0, 0, { scale = 2.0 }),
                    "failed to render catalog asset " .. kind .. ":" .. id)
                local slot = pool.renderer.get_slot(key)
                local expected_layers = #lookup(id, kind)
                assert(slot.active_count == expected_layers,
                    string.format("%s:%s active_count=%d expected=%d", kind, id, slot.active_count, expected_layers))
                if kind == "pet" or kind == "token" then
                    assert(slot.capacity == 44 and expected_layers > 20 and expected_layers <= 44,
                        string.format("%s:%s expected 25..44L in 44L slot, got %dL in %dL", kind, id, expected_layers, slot.capacity))
                else
                    assert(slot.capacity == 20 and expected_layers <= 20)
                end
                pool.end_frame()
                checked = checked + 1
            end
        end
        assert(checked == 106, "expected 106 catalog assets, checked " .. tostring(checked))
        assert(pool.renderer.stats().capacity_errors == 0)
        assert(pool.stats().capacity_rejections == 0)
    end

    -- =========================================================================
    -- 8. REVIEW REGRESSIONS: reward_1 non-starvation & stale tag_fallback clear
    -- =========================================================================
    do
        -- 8a. Direct pool regression: 10 live animals (Slots 1..10) + food_1 (Slot 12)
        --     + exiting ghost_team_2 in Slot 13 (24L) + Slot 11 (44L) free.
        --     Placing food_2 (20L) MUST demote ghost_team_2 in Slot 13 (24L) rather than
        --     spilling into Slot 11 (44L), leaving Slot 11 free for reward_1 (44L)!
        local stage = make_stage()
        local pool = common.new_portrait_pool(stage, art)
        local pets11 = {
            "ant", "beaver", "cricket", "duck", "fish",
            "horse", "mosquito", "otter", "pig", "crab", "mammoth",
        }
        pool.begin_frame("shop_direct")
        for i = 1, 11 do
            assert(pool.place("live_" .. i, pets11[i], "pet", i * 10, 0, { scale = 2.0 }))
        end
        assert(pool.place("food_1", "chocolate", "food", 208, -130, { scale = 2.05 }))
        -- With all 11x44L slots busy and Slot 12 taken by food_1, ghost_team_2 falls back to Slot 13 (24L)
        local gk = assert(pool.place("ghost_team_2", "turtle", "pet", -96, 84, {
            scale = 2.28, allow_exit_fallback = true,
        }))
        assert(gk == "Slot13" and pool.slot_capacity("ghost_team_2") == 20 and pool.is_exit_fallback("ghost_team_2"))
        -- Free Slot 11 (10 live animals + food_1 in Slot 12 + ghost_team_2 in Slot 13, Slot 11 free)
        assert(pool.release("live_11") == true)
        pool.reset_stats()

        -- Now place food_2 (20L) BEFORE reward_1 (44L): pick_slot MUST demote ghost_team_2 in Slot 13 (24L)!
        local fk2 = assert(pool.place("food_2", "melon", "food", 354, -130, { scale = 2.05 }))
        assert(fk2 == "Slot13" and pool.slot_capacity("food_2") == 20,
            "food_2 (20L) must demote exiting ghost in 24L Slot13 instead of spilling into 44L Slot11; got " .. tostring(fk2))
        assert(pool.stats().exit_demotions == 1, "expected 1 tighter-slot exit demotion")
        local rk1 = assert(pool.place("reward_1", "mammoth", "pet", 512, -132, { scale = 2.18 }))
        assert(rk1 == "Slot11", "reward_1 (44L) must claim Slot11 cleanly without starvation; got " .. tostring(rk1))
        assert_full_44l(pool, "reward_1")
        assert(pool.stats().capacity_rejections == 0 and pool.renderer.stats().capacity_errors == 0)
        pool.end_frame()

        -- 8b. Full ui_shop.render regression: same setup (10 live + food_1 in Slot 12 +
        --     ghost_team_2 in Slot 13 + Slot 11 free) followed by ui_shop.render with food_1, food_2, reward_1!
        local stage2 = make_stage()
        local pool2 = common.new_portrait_pool(stage2, art)
        local shop_vm = {
            tier = 6, can_reroll = true, can_battle = true, team_size = 5,
            team_slots = {
                { id = "turtle", name = "乌龟", art_id = "turtle", art_kind = "pet", attack = 2, health = 5, level = 1, xp = 0 },
                { id = "otter", name = "水獭", art_id = "otter", art_kind = "pet", attack = 4, health = 5, level = 1, xp = 0 },
                { id = "penguin", name = "企鹅", art_id = "penguin", art_kind = "pet", attack = 3, health = 4, level = 1, xp = 0 },
                { id = "bison", name = "野牛", art_id = "bison", art_kind = "pet", attack = 6, health = 6, level = 1, xp = 0 },
                { id = "monkey", name = "猴子", art_id = "monkey", art_kind = "pet", attack = 3, health = 5, level = 1, xp = 0 },
            },
            pets = {
                { id = "ant", name = "蚂蚁", art_id = "ant", art_kind = "pet", tier = 1, cost = 3, attack = 2, health = 2 },
                { id = "deer", name = "鹿", art_id = "deer", art_kind = "pet", tier = 4, cost = 3, attack = 2, health = 2 },
                { id = "shark", name = "鲨鱼", art_id = "shark", art_kind = "pet", tier = 5, cost = 3, attack = 4, health = 4 },
                { id = "rhino", name = "犀牛", art_id = "rhino", art_kind = "pet", tier = 5, cost = 3, attack = 6, health = 9 },
                { id = "dragon", name = "龙", art_id = "dragon", art_kind = "pet", tier = 6, cost = 3, attack = 6, health = 8 },
            },
            foods = {
                { id = "chocolate", name = "巧克力", art_id = "chocolate", art_kind = "food", cost = 3 },
                { empty = true },
            },
            rewards = {
                { id = "mammoth", name = "猛犸", art_id = "mammoth", art_kind = "pet", cost = 0, attack = 3, health = 10 },
            },
        }
        local vm = { screen = "shop", mode = "arena", hud = { gold = 10, lives = 5, wins = 4, round = 9 }, shop = shop_vm }
        ui_shop.render(stage2, pool2, vm, { food_offset = 0, show_fb = false })
        -- Place ghost_team_2 into free Slot 13 (24L fallback), then remove reward_1 to leave Slot 11 free
        local gk2 = assert(pool2.place("ghost_team_2", "otter", nil, -96, 84, {
            scale = 2.28, allow_exit_fallback = true,
        }))
        assert(gk2 == "Slot13" and pool2.is_exit_fallback("ghost_team_2"))
        assert(pool2.release("reward_1") == true)
        -- Now Shop re-renders with BOTH food_1 + food_2 AND reward_1!
        shop_vm.foods[2] = { id = "melon", name = "甜瓜", art_id = "melon", art_kind = "food", cost = 3 }
        pool2.reset_stats()
        ui_shop.render(stage2, pool2, vm, { food_offset = 0, show_fb = false })
        for i = 1, 5 do
            assert_full_44l(pool2, "team_" .. i)
            assert_full_44l(pool2, "pet_" .. i)
        end
        assert_full_44l(pool2, "reward_1")
        assert(pool2.slot_capacity("food_1") == 20 and pool2.slot_capacity("food_2") == 20,
            "both shop foods must stay in 24L slots")
        assert(pool2.stats().capacity_rejections == 0 and pool2.renderer.stats().capacity_errors == 0)

        -- 8c. Stale tag_fallback clearing on slot reuse:
        --     Tag placed as fallback in 24L slot -> reused by non-fallback 20L asset in same 24L slot
        --     MUST clear pool.is_exit_fallback(tag) to false!
        local stage3 = make_stage()
        local pool3 = common.new_portrait_pool(stage3, art)
        pool3.begin_frame("reuse_fallback")
        for i = 1, 11 do
            assert(pool3.place("a_" .. i, pets11[i], "pet", i * 10, 0, { scale = 2.0 }))
        end
        local reuse_k1 = assert(pool3.place("shared_tag", "turtle", "pet", 0, 0, {
            scale = 2.0, allow_exit_fallback = true,
        }))
        assert(pool3.slot_capacity("shared_tag") == 20 and pool3.is_exit_fallback("shared_tag") == true,
            "shared_tag must initially enter 24L exit fallback")
        -- Reuse same tag for a normal 20L food (non-exit, non-fallback) -> stays on same 24L slot, clears fallback flag!
        local reuse_k2 = assert(pool3.place("shared_tag", "chocolate", "food", 0, 0, { scale = 2.0 }))
        assert(reuse_k2 == reuse_k1, "20L food reuse must stay on same 24L slot")
        assert(pool3.is_exit_fallback("shared_tag") == false,
            "is_exit_fallback(tag) MUST clear when tag is reused by a non-fallback asset")
        assert(pool3.renderer.get_slot(reuse_k2).active_count == #lookup("chocolate", "food"),
            "reused slot must render full chocolate food layers, not stale exit ghost")
        pool3.end_frame()
    end
end)

_G.Enum = saved_enum
_G.Color = saved_color
assert(ok_all, err_all)
print("test_portrait_pool_integrity: PASSED (negative overflow ban, Petpedia 6+1, Shop 11+2+ghost, reward_1 non-starvation, tag_fallback reuse clear, Battle 10+3 ghosts & demotion, Settlement 8-seat, 106-asset catalog)")
