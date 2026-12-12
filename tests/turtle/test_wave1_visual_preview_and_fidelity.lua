package.path = "./src/?.lua;./platform/?.lua;" .. package.path
local semantic_text = require("tests.support.semantic_ui_text")

-- Wave 1 visual & semantic fidelity test suite:
--   R1: Structured tip.preview across all summoning pets, derived-food generators,
--       perk-granting pets & foods, dynamic squad pets, Petpedia cross-links,
--       normalize_stat_text ("Tier 1" -> "★1"), trigger prefix deduplication,
--       full 13/13 shop + 44-layer Cricket/Zombie Cricket preview without truncation,
--       and Petpedia +0-control preview reuse with clean ShopFront isolation.
--   R4: Squad pet sell tooltip hides buy-price coin & shows unified BtnCtxAction refund;
--       Frozen shop pets & foods encase in 105020 3D ice cube across reroll/round/battle transitions.

_G.Enum = {
    ImageSource = { StaticReference = "StaticReference" },
    ImageType = { Stretch = "Stretch", Basic = "Basic" },
}
_G.Color = function(r, g, b, a)
    return (((a or 255) & 0xff) << 24) | ((r & 0xff) << 16) | ((g & 0xff) << 8) | (b & 0xff)
end

local client_mod = require("turtle_client_state")
local petpedia = require("turtle_petpedia")
local common = require("turtle_ui_common")
local ui_shop = require("turtle_ui_shop")
local ui_battle = require("turtle_ui_battle")
local ui_overlays = require("turtle_ui_overlays")

local function eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "mismatch", tostring(expected), tostring(actual)), 2)
    end
end

-- =========================================================================
-- 1. R1 Structured preview semantics & text normalization (all 106 entries)
-- =========================================================================
do
    local c = client_mod.new({ seed = 7 })
    local idx = c.pet_index

    -- Single-source normalize_stat_text & Tier N -> ★N fix
    eq(common.normalize_stat_text, petpedia.normalize_stat_text, "normalize_stat_text must be single-source")
    eq(petpedia.normalize_stat_text("召唤 1 只 Tier 1 +2/+2 绵羊"), "召唤 1 只 ★1 攻+2 命+2 绵羊", "Tier N -> ★N and +A/+H")
    eq(petpedia.strip_leading_trigger("阵亡：召唤一只 1/1 僵尸蟋蟀。", "阵亡"), "召唤一只 1/1 僵尸蟋蟀。", "strip matching trigger")
    eq(petpedia.strip_leading_trigger("购买：触发一次。", "出售"), "购买：触发一次。", "keep non-matching trigger")

    -- Cricket Lv1/Lv2/Lv3 -> Zombie Cricket 1/1, 2/2, 3/3 (44L token)
    for lv = 1, 3 do
        local tip = petpedia.build_tooltip({ kind = "team", unit = { id = "cricket", level = lv, attack = 1, health = 2 } }, nil, nil, idx)
        assert(tip and tip.preview, "cricket lv" .. lv .. " must have structured preview")
        eq(tip.preview.art_id, "zombie_cricket", "cricket art_id")
        eq(tip.preview.art_kind, "token", "cricket art_kind")
        eq(tip.preview.attack, lv, "cricket zombie atk lv" .. lv)
        eq(tip.preview.health, lv, "cricket zombie hp lv" .. lv)
        eq(tip.preview.name, "僵尸蟋蟀", "cricket preview name")
    end

    -- Rat Lv1/2/3 -> Dirty Rat 1/1 x lv
    for lv = 1, 3 do
        local tip = petpedia.build_tooltip({ kind = "team", unit = { id = "rat", level = lv, attack = 3, health = 6 } }, nil, nil, idx)
        assert(tip and tip.preview)
        eq(tip.preview.art_id, "dirty_rat", "rat art_id")
        eq(tip.preview.attack, 1, "dirty_rat atk")
        eq(tip.preview.health, 1, "dirty_rat hp")
        eq(tip.preview.count, lv, "dirty_rat count lv" .. lv)
    end

    -- Spider Lv1/2/3 -> emblem 100188, 2*lv / 2*lv
    for lv = 1, 3 do
        local tip = petpedia.build_tooltip({ kind = "team", unit = { id = "spider", level = lv, attack = 2, health = 2 } }, nil, nil, idx)
        assert(tip and tip.preview)
        eq(tip.preview.emblem_id, 100188, "spider star emblem")
        eq(tip.preview.attack, 2 * lv, "spider summon atk")
        eq(tip.preview.health, 2 * lv, "spider summon hp")
    end

    -- Sheep Lv1/2/3 -> Ram 2*lv / 2*lv x 2
    for lv = 1, 3 do
        local tip = petpedia.build_tooltip({ kind = "team", unit = { id = "sheep", level = lv, attack = 2, health = 2 } }, nil, nil, idx)
        assert(tip and tip.preview)
        eq(tip.preview.art_id, "ram", "sheep ram")
        eq(tip.preview.attack, 2 * lv, "ram atk")
        eq(tip.preview.health, 2 * lv, "ram hp")
        eq(tip.preview.count, 2, "ram count")
    end

    -- Deer Lv1/2/3 -> Bus 5*lv / 3*lv + Chili perk
    for lv = 1, 3 do
        local tip = petpedia.build_tooltip({ kind = "team", unit = { id = "deer", level = lv, attack = 2, health = 2 } }, nil, nil, idx)
        assert(tip and tip.preview)
        eq(tip.preview.art_id, "bus", "deer bus")
        eq(tip.preview.attack, 5 * lv, "bus atk")
        eq(tip.preview.health, 3 * lv, "bus hp")
        eq(tip.preview.perk_id, "chili", "bus chili perk")
    end

    -- Rooster live atk // 2 (min 1) x lv
    local rt_live = petpedia.build_tooltip({ kind = "team", unit = { id = "rooster", level = 2, attack = 11, health = 4 } }, nil, nil, idx)
    assert(rt_live and rt_live.preview)
    eq(rt_live.preview.art_id, "chick", "rooster chick")
    eq(rt_live.preview.attack, 5, "rooster live floor(11/2)=5")
    eq(rt_live.preview.health, 1, "chick hp")
    eq(rt_live.preview.count, 2, "chick count")
    local rt_min = petpedia.build_tooltip({ kind = "team", unit = { id = "rooster", level = 1, attack = 1, health = 1 } }, nil, nil, idx)
    eq(rt_min.preview.attack, 1, "rooster min chick atk 1")

    -- Fly Lv1/2/3 -> Zombie Fly 4*lv / 4*lv
    for lv = 1, 3 do
        local tip = petpedia.build_tooltip({ kind = "team", unit = { id = "fly", level = lv, attack = 5, health = 5 } }, nil, nil, idx)
        assert(tip and tip.preview)
        eq(tip.preview.art_id, "zombie_fly", "fly zombie_fly")
        eq(tip.preview.attack, 4 * lv, "zombie_fly atk")
        eq(tip.preview.health, 4 * lv, "zombie_fly hp")
    end

    -- Derived-food generators: Pigeon -> Bread Crumbs; Worm -> Apple/Better/Best; Cow -> Milk/Better/Best
    local pig = petpedia.build_tooltip({ kind = "pet", offer = { id = "pigeon" } }, nil, nil, idx)
    eq(pig.preview and pig.preview.art_id, "bread_crumbs", "pigeon -> bread_crumbs")
    eq(pig.preview.art_kind, "food", "pigeon preview art_kind")

    local worm_ids = { "apple", "better_apple", "best_apple" }
    local cow_ids = { "milk", "better_milk", "best_milk" }
    for lv = 1, 3 do
        local wt = petpedia.build_tooltip({ kind = "team", unit = { id = "worm", level = lv, attack = 2, health = 2 } }, nil, nil, idx)
        eq(wt.preview and wt.preview.art_id, worm_ids[lv], "worm lv" .. lv)
        local ct = petpedia.build_tooltip({ kind = "team", unit = { id = "cow", level = lv, attack = 4, health = 6 } }, nil, nil, idx)
        eq(ct.preview and ct.preview.art_id, cow_ids[lv], "cow lv" .. lv)
    end

    -- Perk-granting pets: Ox/Turtle -> melon, Scorpion -> peanut, Gorilla -> coconut
    for _, pair in ipairs({ { "ox", "melon" }, { "turtle", "melon" }, { "scorpion", "peanut" }, { "gorilla", "coconut" } }) do
        local tip = petpedia.build_tooltip({ kind = "pet", offer = { id = pair[1] } }, nil, nil, idx)
        eq(tip.preview and tip.preview.perk_id, pair[2], pair[1] .. " perk preview")
    end

    -- Perk-granting foods: Honey -> Bee 1/1 44L token; plus 8 perk foods
    local honey = petpedia.build_tooltip({ kind = "food", offer = { id = "honey" } }, nil, nil, idx)
    assert(honey and honey.preview)
    eq(honey.preview.art_id, "bee", "honey -> bee token")
    eq(honey.preview.art_kind, "token", "honey bee art_kind")
    eq(honey.preview.attack, 1, "bee atk")
    eq(honey.preview.health, 1, "bee hp")
    for _, fid in ipairs({ "meat_bone", "cake", "garlic", "bread", "chili", "melon", "mushroom", "steak" }) do
        local tip = petpedia.build_tooltip({ kind = "food", offer = { id = fid } }, nil, nil, idx)
        assert(tip and tip.preview and tip.preview.perk_id == fid, fid .. " food perk preview")
    end

    -- Dynamic squad pets: Parrot copy + equipped perk (honey -> bee, melon -> melon)
    local par = petpedia.build_tooltip({ kind = "team", unit = { id = "parrot", level = 1, attack = 5, health = 3, copied_id = "tiger" } }, nil, nil, idx)
    eq(par.preview and par.preview.art_id, "tiger", "parrot copied_id preview")
    local ant_honey = petpedia.build_tooltip({ kind = "team", unit = { id = "ant", level = 1, attack = 2, health = 2, perk = "honey" } }, nil, nil, idx)
    eq(ant_honey.preview and ant_honey.preview.art_id, "bee", "squad pet with honey perk -> bee preview")
    local ant_melon = petpedia.build_tooltip({ kind = "team", unit = { id = "ant", level = 1, attack = 2, health = 2, perk = "melon" } }, nil, nil, idx)
    eq(ant_melon.preview and ant_melon.preview.perk_id, "melon", "squad pet with melon perk -> melon preview")

    -- Petpedia cross-links: bus -> chili, honey perk -> bee 1/1
    local bus_tip = petpedia.build_tooltip({ kind = "token", id = "bus" }, nil, nil, idx)
    eq(bus_tip.preview and bus_tip.preview.perk_id, "chili", "bus cross-link -> chili")
    local honey_perk = petpedia.build_tooltip({ kind = "perk", id = "honey" }, nil, nil, idx)
    eq(honey_perk.preview and honey_perk.preview.art_id, "bee", "honey perk cross-link -> bee")
end

-- =========================================================================
-- Mock Stage Builder (mirrors Wave 1 turtle_layout.mjs faithfully)
-- =========================================================================
local function make_node(name, children)
    local n = {
        name = name, x = 0, y = 0, w = 0, h = 0,
        sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0,
        visible = true, active = true, alive = true,
        text = "", imageId = nil, imageColor = nil, imageType = nil,
        children = {},
    }
    for _, ch in ipairs(children or {}) do n.children[ch.name] = ch end
    function n:GetChild(cname) return self.children[cname] end
    function n:SetAnchoredPosition(x, y) self.x, self.y = x, y end
    function n:SetSizeDelta(w, h) self.w, self.h = w, h end
    function n:SetLocalScale(sx, sy, sz) self.sx, self.sy, self.sz = sx, sy, sz or 1 end
    function n:SetLocalRotation(rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end
    function n:SetVisible(v) self.visible = v == true end
    function n:SetActive(a) self.active = a == true end
    function n:SetImage(_, id) self.imageId = id end
    return n
end

local function make_full_stage()
    local slots = {}
    for i = 1, 13 do
        local ls = {}
        for l = 1, common.SLOT_CAPS[i] do ls[#ls + 1] = make_node("Layer" .. l) end
        if i <= 4 then ls[#ls + 1] = make_node("FlashOverlay") end
        slots[#slots + 1] = make_node("Slot" .. i, ls)
    end
    local bases, team_cards, offer_cards = {}, {}, {}
    for i = 1, 5 do
        bases[#bases + 1] = make_node("TeamPad" .. i)
        bases[#bases + 1] = make_node("OfferFrame" .. i)
        team_cards[#team_cards + 1] = make_node("Team" .. i, {
            make_node("LvPill"), make_node("PerkIcon"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Hit"),
        })
        offer_cards[#offer_cards + 1] = make_node("Offer" .. i, {
            make_node("TopLeft"), make_node("TopRight"), make_node("CoinIcon"),
            make_node("FreezeIcon"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Hit"),
        })
    end
    for i = 1, 2 do
        bases[#bases + 1] = make_node("FoodFrame" .. i)
        offer_cards[#offer_cards + 1] = make_node("Food" .. i, {
            make_node("TopRight"), make_node("CoinIcon"), make_node("FreezeIcon"), make_node("Hit"),
        })
    end
    bases[#bases + 1] = make_node("RewardFrame")
    offer_cards[#offer_cards + 1] = make_node("Reward1", {
        make_node("TopTag"), make_node("CoinIcon"),
        make_node("AtkFace"), make_node("AtkVal"),
        make_node("HpFace"), make_node("HpVal"), make_node("Hit"),
    })

    local preview_layers = {}
    for l = 1, 44 do preview_layers[l] = make_node("Layer" .. l) end
    local subject_layers = {make_node("AtkFace"), make_node("AtkVal"), make_node("HpFace"), make_node("HpVal")}
    for i = 1, 44 do subject_layers[#subject_layers + 1] = make_node("Layer" .. i) end
    local preview_holder = make_node("PreviewPortrait", preview_layers)
    preview_holder:SetVisible(false)
    local shop_front = make_node("ShopFront", {
        make_node("FrontSign"), make_node("ShelfSign"),
        make_node("BtnFoodNextBg"), make_node("BtnFoodNextLabel"), make_node("BtnFoodNextHit"),
        make_node("Tooltip", {
            make_node("Paper"), make_node("Header"),
            make_node("TipTierVal"), make_node("TipCoinIcon"), make_node("TipCoinVal"),
            make_node("Body"),
            make_node("PreviewBg"), preview_holder,
            make_node("PreviewName"), make_node("PreviewDesc"),
            make_node("PreviewAtkFace"), make_node("PreviewAtkVal"),
            make_node("PreviewHpFace"), make_node("PreviewHpVal"),
            make_node("PreviewPerkIcon"),
        }),
        make_node("BtnRerollBg"), make_node("BtnRerollLabel"), make_node("BtnRerollHit"), make_node("BtnRerollCoin"),
        make_node("BtnCtxActionBg"), make_node("BtnCtxActionLabel"), make_node("BtnCtxActionHit"), make_node("BtnSellCoin"),
        make_node("BtnCoachSkipLabel"), make_node("BtnCoachSkipHit"),
        make_node("ToastBg"), make_node("ToastBar"),
        make_node("BtnBattleBg"), make_node("BtnBattleLabel"), make_node("BtnBattleHit"),
    })

    local bf_ch = {
        make_node("PlayBg"), make_node("PlayerTag"), make_node("EnemyTag"),
        make_node("EventBg"), make_node("EventText"),
        make_node("BtnPauseIcon"), make_node("BtnSpeedLabel"),
        make_node("EnemyHeartIcon"), make_node("EnemyHeartVal"),
        make_node("EnemyWinIcon"), make_node("EnemyRoundIcon"),
        make_node("ImpactOuter"), make_node("ImpactInner"),
        make_node("ProjCore"), make_node("ProjTrail"),
        make_node("Dust1"), make_node("Dust2"),
        make_node("Pop1"), make_node("Pop2"), make_node("Pop3"), make_node("Pop4"),
    }
    for i = 1, 5 do
        bf_ch[#bf_ch + 1] = make_node("EnemyPad" .. i)
        bf_ch[#bf_ch + 1] = make_node("Enemy" .. i, {
            make_node("LvPill"), make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
        })
    end

    local codex_base, codex_front = { make_node("PanelPaper"), make_node("DetailPaper") }, {
        make_node("Heading"), make_node("Title"), make_node("PageInfo"),
        make_node("DetailHeader"), make_node("DetailMeta"), make_node("DetailBody"),
        make_node("DetailTierVal"), make_node("DetailCoinIcon"), make_node("DetailCoinVal"),
        make_node("DetailStats"), make_node("DetailSkills"),
        make_node("BtnTierFilterLabel"), make_node("BtnTierFilterHit"),
        make_node("BtnPrevPageLabel"), make_node("BtnPrevPageHit"),
        make_node("BtnNextPageLabel"), make_node("BtnNextPageHit"),
        make_node("BtnCloseLabel"), make_node("BtnCloseHit"),
    }
    for _, tab in ipairs({ "Pets", "Rare", "Tokens", "Foods", "Perks" }) do
        codex_front[#codex_front + 1] = make_node("Tab" .. tab .. "Label")
        codex_front[#codex_front + 1] = make_node("Tab" .. tab .. "Hit")
    end
    for i = 1, 4 do
        codex_base[#codex_base + 1] = make_node("RowDieBg" .. i)
        codex_front[#codex_front + 1] = make_node("RowHead" .. i)
    end
    for tier = 0, 6 do
        if tier > 4 then
            local band = make_node("RowDieBg" .. tier)
            band:SetVisible(false)
            codex_base[#codex_base + 1] = band
        end
        codex_front[#codex_front + 1] = make_node("TierDie" .. tier .. "Label")
        codex_front[#codex_front + 1] = make_node("TierDie" .. tier .. "Hit")
    end
    for i = 1, 3 do
        codex_front[#codex_front + 1] = make_node("Lv" .. i .. "Hit")
        codex_front[#codex_front + 1] = make_node("Lv" .. i .. "Label")
    end
    for i = 1, 12 do
        local hit, label = make_node("CardHit" .. i), make_node("CardLabel" .. i)
        if i > 8 then hit:SetActive(false); label:SetVisible(false) end
        codex_front[#codex_front + 1] = hit
        codex_front[#codex_front + 1] = label
    end

    local hud_ch = {
        make_node("GoldBg"), make_node("GoldVal"),
        make_node("LivesBg"), make_node("WinsBg"), make_node("WinsIcon"), make_node("WinsVal"),
        make_node("RoundBg"), make_node("RoundVal"),
    }

    local stage = make_node("Stage", {
        make_node("SceneBg", {
            make_node("BattleRightBg", {
                make_node("BiomeSkyGrad"), make_node("BiomePeakL"), make_node("BiomePeakR"),
                make_node("BiomePropA"), make_node("BiomeSeam"),
            }),
            make_node("WoodShelfBg"),
        }),
        make_node("UnitBases", bases),
        make_node("PortraitPool", slots),
        make_node("ShopDetail", subject_layers),
        make_node("TopHud", hud_ch),
        make_node("WinVal"), make_node("Summary"),
        make_node("TeamFront", team_cards),
        make_node("OfferFront", offer_cards),
        shop_front,
        make_node("BattleFront", bf_ch),
        make_node("PetpediaBase", codex_base),
        make_node("PetpediaFront", codex_front),
    })
    for i = 1, common.LIFE_HEART_SLOTS do
        stage.children["Heart" .. i] = make_node("Heart" .. i)
    end
    return stage
end

if arg and arg[1] == "--tooltip-corpus" then
    local app = client_mod.new({seed = 7, friend_duel = false})
    local stage = make_full_stage()
    require("tests.support.tooltip-corpus")(app, stage, common.new_portrait_pool(stage, app.art))
    return
end

do
    local app = client_mod.new({seed = 7, friend_duel = false})
    local stage = make_full_stage()
    local pool = common.new_portrait_pool(stage, app.art)
    local front, base = stage:GetChild("PetpediaFront"), stage:GetChild("PetpediaBase")
    local first = petpedia.list({tier_rows = true}, app.pet_index)
    assert(first.tier_rows and #first.items == 12 and first.total == 106)
    ui_overlays.render_petpedia(stage, pool, {petpedia = first})
    for i, entry in ipairs(first.items) do
        local cell = first.item_cells[i]
        eq(cell.row, entry.tier, "gallery cell stays in its real tier row")
        eq(cell.col, entry.kind == "pet" and 1 or 2, "pets and foods share a tier row in separate columns")
        local hit = front:GetChild("CardHit" .. i)
        eq(hit.y, common.COORDS.codex_tier_rows_y[entry.tier])
        assert(hit.active and pool.get_key("codex:" .. entry.art_kind .. ":" .. entry.id),
            "all twelve gallery items render and can be inspected")
    end
    local hero = first.items[1]
    assert(pool.get_key("codex_preview:" .. hero.art_kind .. ":" .. hero.id), "the selected portrait coexists with twelve cards")
    for tier = 1, 6 do
        assert(base:GetChild("RowDieBg" .. tier).visible)
        eq(front:GetChild("TierDie" .. tier .. "Label").text,
            string.rep("●", tier) .. "\n第 " .. first.unlock_rounds[tier] .. " 轮")
    end

    local seen, count = {}, 0
    for page = 1, first.total_pages do
        local listing = petpedia.list({tier_rows = true, page = page}, app.pet_index)
        for _, entry in ipairs(listing.items) do
            local key = entry.art_kind .. ":" .. entry.id
            assert(not seen[key], "duplicate catalog entry: " .. key)
            seen[key], count = true, count + 1
        end
    end
    eq(count, 106, "the All pager reaches every real entry, including supplements")
    local supplements = petpedia.list({tier_rows = true, page = first.total_pages}, app.pet_index)
    assert(not supplements.tier_rows and #supplements.items > 0)
    ui_overlays.render_petpedia(stage, pool, {petpedia = supplements})
    for row = 1, petpedia.ROW_COUNT do
        assert(not front:GetChild("RowHead" .. row).visible,
            "supplement pages keep the tier rail clear of legacy row labels")
    end
    for _, entry in ipairs(first.items) do
        assert(not pool.get_key("codex:" .. entry.art_kind .. ":" .. entry.id), "previous gallery portraits release before paging")
    end
    for i = #supplements.items + 1, 12 do
        assert(not front:GetChild("CardHit" .. i).active, "unused gallery inputs must clear")
    end
end

-- =========================================================================
-- 2. Full 13/13 Shop + Cricket 44-Layer Preview (ZERO truncation) + R4 Sell
-- =========================================================================
do
    local app = client_mod.new({ seed = 7 })
    assert(app:start_mode("arena"))
    local shop_ref = app.session.run.shop
    -- Populate ALL 13 normal shop slots: 5 team + 5 offers + 1 reward + 2 foods!
    shop_ref.gold = 20
    shop_ref.team = {}
    for i, id in ipairs({ "cricket", "deer", "sheep", "ant", "fly" }) do
        shop_ref:summon_shop(id, i)
    end
    shop_ref.team[1].perk = "garlic"
    shop_ref.pets = {
        { id = "cricket", cost = 3, base_cost = 3, frozen = false },
        { id = "beaver", cost = 3, base_cost = 3, frozen = true },
        { id = "pigeon", cost = 3, base_cost = 3, frozen = false },
        { id = "otter", cost = 3, base_cost = 3, frozen = false },
        { id = "horse", cost = 3, base_cost = 3, frozen = false },
    }
    shop_ref.rewards = { { id = "giraffe", cost = 0, base_cost = 0, frozen = false } }
    shop_ref.foods = {
        { id = "honey", cost = 3, base_cost = 3, frozen = true },
        { id = "mushroom", cost = 3, base_cost = 3, frozen = false },
    }

    local stage = make_full_stage()
    local pool = common.new_portrait_pool(stage, app.art)

    -- Select shop offer Cricket (slot 1): buy price visible, 44-layer Zombie Cricket preview rendered!
    assert(app:select_shop_slot("pet", 1))
    ui_shop.render(stage, pool, app:view_model())

    -- All 13 normal pool slots must be bound with zero capacity rejections!
    local stats = pool.stats()
    eq(stats.capacity_rejections, 0, "full 13/13 shop must have zero PortraitPool capacity rejections")
    eq(stats.evictions, 0, "full 13/13 shop must have zero PortraitPool evictions")
    eq(stats.last_error, nil, "full 13/13 shop must have zero PortraitPool errors")
    for i = 1, 5 do
        assert(pool.get_key("team_" .. i), "team_" .. i .. " must stay rendered")
        assert(pool.get_key("pet_" .. i), "pet_" .. i .. " must stay rendered")
    end
    assert(pool.get_key("reward_1"), "reward_1 must stay rendered")
    assert(pool.get_key("food_1") and pool.get_key("food_2"), "foods must stay rendered")

    local tip = stage:GetChild("ShopFront"):GetChild("Tooltip")
    assert(tip.visible, "Cricket offer tooltip visible")
    assert(tip:GetChild("TipCoinIcon").visible and tip:GetChild("TipCoinVal").visible,
        "Shop offer tooltip must show buy price coin & value")
    assert(tip:GetChild("PreviewBg").visible, "Cricket tooltip must show PreviewBg")
    eq(tip:GetChild("PreviewName").text, "僵尸蟋蟀", "PreviewName shows 僵尸蟋蟀")
    eq(tip:GetChild("PreviewAtkFace").imageId, common.ICON_ID.atk_fist, "PreviewAtkFace uses 110018 fist")
    eq(tip:GetChild("PreviewHpFace").imageId, common.ICON_ID.heart, "PreviewHpFace uses 103102 cartoon heart")
    eq(tip:GetChild("PreviewAtkVal").text, "1", "PreviewAtkVal = 1")
    eq(tip:GetChild("PreviewHpVal").text, "1", "PreviewHpVal = 1")
    assert(not tip:GetChild("Body").text:find("注：", 1, true), "Graphical preview must NOT duplicate '注：' prose in Body")

    -- Verify dedicated PreviewPortrait actually rendered all layers of zombie_cricket without truncating!
    local zc_layers = pool.lookup("zombie_cricket", "token")
    assert(zc_layers and #zc_layers >= 40, "zombie_cricket must have >= 40 art layers")
    local pv_portrait = tip:GetChild("PreviewPortrait")
    assert(pv_portrait.visible, "Tooltip must show the initially hidden related portrait holder")
    local active_pv_layers = 0
    for l = 1, 44 do
        if pv_portrait:GetChild("Layer" .. l).visible then active_pv_layers = active_pv_layers + 1 end
    end
    eq(active_pv_layers, #zc_layers, "Tooltip PreviewPortrait must render ALL zombie_cricket layers (zero truncation)")

    local subject = stage:GetChild("ShopDetail")
    local subject_slot = pool.renderer.get_slot("ShopSubject")
    assert(subject.visible and subject_slot.active_count == #pool.lookup("cricket", "pet"))
    eq(subject:GetChild("AtkVal").text, "1", "live subject attack")
    eq(subject:GetChild("HpVal").text, "3", "live subject health")
    require("tests.support.saturated-shop-drag")(app, stage, pool, ui_shop, common)
    for _, shelf in ipairs({{"team", 5}, {"pet", 5}, {"reward", 1}, {"food", 2}}) do
        for i = 1, shelf[2] do
            assert(app:set_shop_hover(shelf[1], i))
            local vm = app:view_model()
            ui_shop.refresh_tooltip(stage, pool, vm)
            eq(vm.shop.selection.kind, "pet", "hover keeps trading selection kind")
            eq(vm.shop.selection.index, 1, "hover keeps trading selection index")
            local hovered = vm.shop.tooltip
            if hovered.id == "pigeon" or hovered.id == "mushroom" then
                local desc = tip:GetChild("PreviewDesc")
                eq(desc.text:gsub("%s+", ""), common.normalize_stat_text(hovered.preview.desc):gsub("%s+", ""),
                    "preserve the full related effect")
                assert(desc.visible and desc.h >= (hovered.id == "pigeon" and 48 or 73))
                assert(desc.y - desc.h / 2 >= -tip.h / 2, "related effect stays inside the card")
                local name = tip:GetChild("PreviewName")
                assert(desc.y + desc.h / 2 <= name.y - name.h / 2, "effect and preview title do not overlap")
            end
            eq(subject_slot.active_count, #pool.lookup(hovered.art_id, hovered.art_kind), "complete hovered subject layers")
            eq(subject:GetChild("AtkFace").visible, hovered.kind ~= "food" and hovered.attack ~= nil and hovered.health ~= nil,
                "subject shows real animal stats only")
        end
    end
    app:clear_shop_hover("food", 2)
    ui_shop.refresh_tooltip(stage, pool, app:view_model())

    -- Unified BtnCtxAction shows Freeze + snowflake icon on shop offer selection
    local sf = stage:GetChild("ShopFront")
    eq(sf:GetChild("BtnCtxActionBg").visible, true, "BtnCtxAction visible for offer")
    eq(semantic_text(sf:GetChild("BtnCtxActionLabel")), "冻结", "BtnCtxAction label for unfrozen offer")
    eq(sf:GetChild("BtnSellCoin").visible, true, "BtnCtxAction icon visible for Freeze")
    eq(sf:GetChild("BtnSellCoin").imageId, common.ICON_ID.ice_flake, "Freeze uses snowflake icon")

    -- R4 Freeze fidelity: frozen Offer2 (pet) & Food1 (food) encased in 105020 3D ice cube!
    local offer2_frz = stage:GetChild("OfferFront"):GetChild("Offer2"):GetChild("FreezeIcon")
    local food1_frz = stage:GetChild("OfferFront"):GetChild("Food1"):GetChild("FreezeIcon")
    assert(offer2_frz.visible and offer2_frz.imageId == common.ICON_ID.ice_cube, "frozen pet uses 105020 ice cube")
    eq(offer2_frz.w, 96, "frozen pet ice cube width 96")
    eq(offer2_frz.h, 96, "frozen pet ice cube height 96")
    eq(offer2_frz.imageColor, common.hex(common.THEME.parchment_frozen, 185), "frozen pet ice cube tint & alpha")
    assert(food1_frz.visible and food1_frz.imageId == common.ICON_ID.ice_cube, "frozen food uses 105020 ice cube")
    eq(food1_frz.w, 88, "frozen food ice cube width 88")
    eq(food1_frz.h, 88, "frozen food ice cube height 88")

    -- Team detail shows its sell price while the context action remains the transaction entry.
    assert(app:select_shop_slot("team", 1))
    ui_shop.render(stage, pool, app:view_model())
    assert(tip.visible, "Team1 Cricket tooltip visible")
    assert(tip:GetChild("TipCoinIcon").visible and tip:GetChild("TipCoinVal").visible)
    eq(semantic_text(tip:GetChild("TipCoinVal")), "+1", "Team1 detail shows the actual refund")
    assert(semantic_text(tip:GetChild("TipTierVal")):find("Lv1", 1, true), "Team1 detail shows the current level")
    assert(tip:GetChild("PreviewBg").visible, "Squad Cricket still displays Zombie Cricket preview")
    eq(semantic_text(sf:GetChild("BtnCtxActionLabel")), "出售 +1", "BtnCtxAction shows sell refund")
    eq(sf:GetChild("BtnSellCoin").visible, true, "Sell mode shows coin icon")
    eq(sf:GetChild("BtnSellCoin").imageId, common.ICON_ID.coin, "Sell mode uses 105077 coin icon")

    local gold_before = app:view_model().shop.gold
    assert(app:sell_pet(1))
    eq(app:view_model().shop.gold, gold_before + 1, "Selling Lv1 team pet refunds +1 gold")

    -- Verify frozen Offer2 & Food1 keep 105020 ice cube across reroll & after Battle enemy-perk reuse!
    assert(app:reroll())
    ui_shop.render(stage, pool, app:view_model())
    assert(offer2_frz.visible and offer2_frz.imageId == common.ICON_ID.ice_cube, "frozen pet stays in 105020 after reroll")
    assert(food1_frz.visible and food1_frz.imageId == common.ICON_ID.ice_cube, "frozen food stays in 105020 after reroll")

    -- Enter Battle (which reuses Offer1..5/FreezeIcon as enemy perk icons) and return to Shop
    assert(app:submit_turn())
    ui_battle.render(stage, pool, app:battle_frame_view_model(), app.pet_index)
    assert(app:skip_battle() and app:next_round())
    ui_shop.render(stage, pool, app:view_model())
    assert(offer2_frz.visible and offer2_frz.imageId == common.ICON_ID.ice_cube and offer2_frz.w == 96,
        "R4: frozen Offer2 cleanly restores 105020 96x96 ice cube after battle enemy-perk reuse")
    assert(food1_frz.visible and food1_frz.imageId == common.ICON_ID.ice_cube and food1_frz.w == 88,
        "R4: frozen Food1 cleanly restores 105020 88x88 ice cube after battle")

    -- Unfreezing hides the ice cube immediately
    assert(app:toggle_freeze("pet", 2))
    ui_shop.render(stage, pool, app:view_model())
    assert(not offer2_frz.visible, "unfreezing pet hides 105020 ice cube")
end

-- =========================================================================
-- 3. Petpedia +0-Control Preview Reuse (zero ShopFront chrome leakage)
-- =========================================================================
do
    local app = client_mod.new({ seed = 7 })
    local stage = make_full_stage()
    local pool = common.new_portrait_pool(stage, app.art)

    assert(app:open_petpedia({ category = "pets" }))
    assert(app:select_petpedia_item("cricket", "pet"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)

    local sf = stage:GetChild("ShopFront")
    local tip = sf:GetChild("Tooltip")
    assert(sf.visible and tip.visible and tip:GetChild("PreviewBg").visible,
        "Petpedia must reuse ShopFront/Tooltip PreviewBg for Cricket")
    eq(tip:GetChild("PreviewName").text, "僵尸蟋蟀", "Petpedia Cricket preview shows 僵尸蟋蟀")
    assert(not tip:GetChild("Paper").visible and not tip:GetChild("Header").visible and not tip:GetChild("Body").visible,
        "Petpedia preview reuse must keep Shop Tooltip chrome hidden")
    assert(not sf:GetChild("BtnRerollBg").visible and not sf:GetChild("BtnBattleBg").visible and not sf:GetChild("FrontSign").visible,
        "Petpedia preview reuse must NOT leak ShopFront buttons or signs")

    assert(app:select_petpedia_item("mushroom", "food"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    local long = tip:GetChild("PreviewDesc")
    assert(long.visible and long.text:find("继承经验与已用次数", 1, true), "Long related effect keeps its trailing conditions")
    eq(long.w, 178, "Catalog preview provides width for long CJK text")
    eq(long.h, 92, "Catalog preview reserves four full text lines")

    -- Switching to an entry without preview (e.g. ant) hides PreviewBg cleanly
    assert(app:select_petpedia_item("ant", "pet"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    assert(not sf.visible and not tip:GetChild("PreviewBg").visible,
        "Petpedia entry without preview must cleanly hide ShopFront & PreviewBg")
end

-- =========================================================================
-- 4. P0-1 & P0-2 Regression: Shop -> Petpedia (Cricket preview) -> Shop / Battle
-- =========================================================================
do
    local app = client_mod.new({ seed = 7 })
    assert(app:start_mode("arena"))
    assert(app.session.run.shop:summon_shop("cricket", 1))
    local stage = make_full_stage()
    local pool = common.new_portrait_pool(stage, app.art)

    -- Initial Shop render
    ui_shop.render(stage, pool, app:view_model())
    local sf = stage:GetChild("ShopFront")
    local bases = stage:GetChild("UnitBases")
    local shelf = bases:GetChild("OfferFrame1")
    eq(shelf.imageId, common.ICON_ID.formation_stone, "shelf uses the same native stone as the team")
    assert(shelf.w < math.abs(common.COORDS.shop_offer_x[2] - common.COORDS.shop_offer_x[1]), "shelf stones leave a gap")
    local shop_visual_controls = { "ToastBg", "ToastBar", "BtnRerollCoin", "BtnSellCoin", "BtnFoodNextLabel" }

    -- Open Petpedia and select Cricket so ShopFront/Tooltip preview & TeamPad1..5 tab plates both engage
    assert(app:open_petpedia({ category = "pets" }))
    assert(app:select_petpedia_item("cricket", "pet"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)

    assert(sf:GetChild("Tooltip"):GetChild("PreviewBg").visible, "Petpedia Cricket preview must be open")
    for _, name in ipairs(shop_visual_controls) do
        eq(sf:GetChild(name).active, true, "P0-1: Petpedia preview must NOT deactivate ShopFront/" .. name)
        eq(sf:GetChild(name).visible, false, "Petpedia preview must still hide ShopFront/" .. name)
    end
    assert(not bases.visible, "Baton 2 Petpedia hides UnitBases instead of hijacking TeamPad1..5")
    assert(bases:GetChild("TeamPad1").imageId == common.ICON_ID.formation_stone, "TeamPad1 remains clean formation stone")
    assert(bases:GetChild("TeamPad2").imageId == common.ICON_ID.formation_stone, "TeamPad2 remains clean formation stone")

    -- Close Petpedia and return to Shop: all 5 visual controls active=true & TeamPad1..5 restored to formation stone
    assert(app:close_petpedia())
    assert(app:select_shop_slot("team", 1))
    ui_shop.render(stage, pool, app:view_model())
    local shop_tip = sf:GetChild("Tooltip")
    local shop_preview = shop_tip:GetChild("PreviewDesc")
    assert(shop_preview.visible, "Shop's related preview remains visible after returning from catalog")
    eq(shop_preview.w, 210, "Shop related preview restores its width")
    eq(shop_preview.h, 48, "Shop related preview allows two lines of detail")
    eq(shop_preview.y, 26 - shop_tip.h / 2, "Shop related preview restores its local anchor")
    for _, name in ipairs(shop_visual_controls) do
        eq(sf:GetChild(name).active, true, "P0-1: ShopFront/" .. name .. " must remain active=true after Petpedia -> Shop")
    end
    for i = 1, 5 do
        eq(bases:GetChild("TeamPad" .. i).imageId, common.ICON_ID.formation_stone,
            "P0-2: UnitBases/TeamPad" .. i .. " must restore to formation stone on Petpedia -> Shop")
    end

    -- Re-open Petpedia so TeamPad1..5 are tab plates again, then render Battle directly: TeamPad1..5 must restore to 100002,
    -- AND frontline Player 1, Enemy 1, Player 2, Enemy 2 must claim Slot1..4 (FlashOverlay fast path) while Slot5 respects reduceFlash!
    assert(app:open_petpedia({ category = "pets" }))
    assert(app:select_petpedia_item("cricket", "pet"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)

    local battle_vm = {
        settings = { reduce_flash = true, screen_shake = true },
        hud = { round = 1, lives = 5, max_lives = 5, wins = 0, max_wins = 10, mode = "arena" },
        battle = {
            active = true, round = 1, speed = 1, paused = false,
            board = {
                player = {
                    { uid = 101, id = "ant", art_id = "ant", art_kind = "pet", attack = 2, health = 2, level = 1, xp = 0 },
                    { uid = 102, id = "duck", art_id = "duck", art_kind = "pet", attack = 2, health = 2, level = 1, xp = 0 },
                    { uid = 103, id = "fish", art_id = "fish", art_kind = "pet", attack = 2, health = 3, level = 1, xp = 0 },
                },
                enemy = {
                    { uid = 201, id = "fish", art_id = "fish", art_kind = "pet", attack = 2, health = 3, level = 1, xp = 0 },
                    { uid = 202, id = "otter", art_id = "otter", art_kind = "pet", attack = 1, health = 2, level = 1, xp = 0 },
                    { uid = 203, id = "pig", art_id = "pig", art_kind = "pet", attack = 3, health = 1, level = 1, xp = 0 },
                },
            },
            frame = {
                poses = {
                    [201] = { flashAlpha = 0.35, flashColor = "#FFD89B", alpha = 1 },
                    [103] = { flashAlpha = 0.35, flashColor = "#FFD89B", alpha = 1 },
                },
            },
        },
    }
    ui_battle.render(stage, pool, battle_vm, app.pet_index, 0)
    for i = 1, 5 do
        eq(bases:GetChild("TeamPad" .. i).imageId, common.ICON_ID.circle,
            "P0-2: UnitBases/TeamPad" .. i .. " must restore to circle (100002) in Battle")
    end

    local pp = stage:GetChild("PortraitPool")
    local k_p1 = assert(pool.get_key("bu_player_101"))
    local k_e1 = assert(pool.get_key("bu_enemy_201"))
    local k_p2 = assert(pool.get_key("bu_player_102"))
    local k_e2 = assert(pool.get_key("bu_enemy_202"))
    local k_p3 = assert(pool.get_key("bu_player_103"))
    assert(pp:GetChild(k_p1):GetChild("FlashOverlay") ~= nil, "P1-1: Player 1 must occupy FlashOverlay Slot1..4 (" .. k_p1 .. ")")
    assert(pp:GetChild(k_e1):GetChild("FlashOverlay") ~= nil, "P1-1: Enemy 1 must occupy FlashOverlay Slot1..4 (" .. k_e1 .. ")")
    assert(pp:GetChild(k_p2):GetChild("FlashOverlay") ~= nil, "P1-1: Player 2 must occupy FlashOverlay Slot1..4 (" .. k_p2 .. ")")
    assert(pp:GetChild(k_e2):GetChild("FlashOverlay") ~= nil, "P1-1: Enemy 2 must occupy FlashOverlay Slot1..4 (" .. k_e2 .. ")")
    assert(pp:GetChild(k_p3):GetChild("FlashOverlay") == nil, "P1-1: Backline Player 3 occupies no-FlashOverlay Slot5+ (" .. k_p3 .. ")")

    local e1_ov = pp:GetChild(k_e1):GetChild("FlashOverlay")
    assert(e1_ov.visible, "Enemy 1 FlashOverlay must be visible on hit")
    eq(e1_ov.imageColor & 0xffffff, 0xffd89b, "P1-1: Enemy 1 FlashOverlay must use reduceFlash #FFD89B")

    -- Verify Slot5 backline Player 3 (fish) blends Layer1 toward #FFD89B (not default #FFFDF5)
    local fish_l1 = assert(app.art.get("fish", "pet"))[1]
    local br, bg, bb = fish_l1[6] or 255, fish_l1[7] or 255, fish_l1[8] or 255
    local f = 96 / 255
    local exp_amber = (math.floor(br + (0xff - br) * f + 0.5) << 16)
        | (math.floor(bg + (0xd8 - bg) * f + 0.5) << 8)
        | math.floor(bb + (0x9b - bb) * f + 0.5)
    eq(pp:GetChild(k_p3):GetChild("Layer1").imageColor & 0xffffff, exp_amber,
        "P1-1: Backline Slot5 layer-tint fallback must match reduceFlash #FFD89B")
end

-- =========================================================================
-- 5. TASK-68: Petpedia Graphical Stat Badges (+0 Net Widgets, 5 Categories & Lifecycle)
-- =========================================================================
do
    local app = client_mod.new({ seed = 7 })
    local stage = make_full_stage()
    local pool = common.new_portrait_pool(stage, app.art)
    local offer_front = stage:GetChild("OfferFront")
    local team_front = stage:GetChild("TeamFront")
    local ped_front = stage:GetChild("PetpediaFront")

    -- 5A. Lobby -> Petpedia: compact real-tier rows keep all shop badge nodes out of input.
    assert(app:open_petpedia({ category = "pets", page = 1, page_size = 6 }))
    assert(app:select_petpedia_item("cricket", "pet"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)

    assert(not offer_front.visible and not offer_front.active, "Petpedia hides all OfferFront badges and hits")
    assert(team_front.visible, "Selected pet must enable TeamFront/Team1 for detail badges")
    for i = 2, 5 do
        assert(not team_front:GetChild("Team" .. i).visible, "Team" .. i .. " must stay hidden in Petpedia")
    end
    for i, it in ipairs(app:view_model().petpedia.items) do
        local lbl, hit = ped_front:GetChild("CardLabel" .. i), ped_front:GetChild("CardHit" .. i)
        eq(lbl.text, it.name, "CardLabel" .. i .. " must show the real name")
        assert(not lbl.text:find("攻", 1, true) and not lbl.text:find("命", 1, true), "Card name excludes prose stats")
        assert(hit.active, "Visible cards must be selectable")
        local expected_row = math.floor((i - 1) / 4) + 1
        eq(hit.y, common.COORDS.codex_grid_y[expected_row], "Horizontal row hit tracks the displayed card")
        eq(it.tier, 1, "First pet rows contain only tier 1")
    end
    eq(ped_front:GetChild("RowHead1").text, "●", "First row is marked with a tier 1 die")
    eq(ped_front:GetChild("RowHead2").text, "●", "Second row continues tier 1")

    -- Right detail panel (Cricket 1/3) coexists cleanly with ShopFront/Tooltip/Preview* (Zombie Cricket 1/1)
    local d_slot = team_front:GetChild("Team1")
    assert(d_slot.visible and d_slot:GetChild("Hit").active == false, "Detail Team1 visible with Hit inactive")
    eq(d_slot:GetChild("AtkFace").imageId, common.ICON_ID.atk_fist, "Detail AtkFace uses 110018 fist")
    eq(d_slot:GetChild("HpFace").imageId, common.ICON_ID.heart, "Detail HpFace uses 103102 heart")
    eq(d_slot:GetChild("AtkVal").text, "1", "Detail Cricket AtkVal = 1")
    eq(d_slot:GetChild("HpVal").text, "3", "Detail Cricket HpVal = 3")
    assert(d_slot:GetChild("AtkFace").x < d_slot:GetChild("HpFace").x, "Detail Attack fist must precede Health heart")
    eq(ped_front:GetChild("DetailStats").text, "阵亡", "DetailStats shows pure trigger label without 攻/命 prose")
    eq(ped_front:GetChild("DetailStats").w, 176, "DetailStats narrows inside DetailStage to leave clear room for detail badges")
    local tip = stage:GetChild("ShopFront"):GetChild("Tooltip")
    assert(tip:GetChild("PreviewBg").visible, "Cricket preview remains active alongside detail badges")
    eq(tip:GetChild("PreviewAtkVal").text, "1", "Preview Zombie Cricket AtkVal untouched")
    eq(tip:GetChild("PreviewHpVal").text, "1", "Preview Zombie Cricket HpVal untouched")

    -- 5B. Rare category has one visible tile and truthful Sloth stats.
    assert(app:set_petpedia_filter({ category = "rare", page = 1, page_size = 6 }))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    assert(not offer_front.visible and ped_front:GetChild("CardHit1").active)
    for i = 2, 8 do assert(not ped_front:GetChild("CardHit" .. i).active, "Unused rare tile " .. i .. " hides input") end
    assert(team_front.visible and d_slot:GetChild("AtkVal").text == "1" and d_slot:GetChild("HpVal").text == "1")

    -- 5C. The six-items-per-page filter keeps all seven tokens reachable.
    assert(app:set_petpedia_filter({ category = "tokens", page = 1, page_size = 6 }))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    for i = 1, 6 do assert(ped_front:GetChild("CardHit" .. i).active) end
    assert(app:set_petpedia_filter({ category = "tokens", page = 2, page_size = 6 }))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    assert(ped_front:GetChild("CardHit1").active, "Tokens page 2 exposes the remaining token")
    for i = 2, 8 do assert(not ped_front:GetChild("CardHit" .. i).active) end
    for i = 1, 3 do assert(not ped_front:GetChild("Lv" .. i .. "Hit").active, "Tokens have no level selector") end

    -- 5D. Foods display taxonomy, plain names and their actual effect without fake stats.
    assert(app:set_petpedia_filter({ category = "foods", page = 1, page_size = 6 }))
    assert(app:select_petpedia_item("apple", "food"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    assert(not offer_front.visible and not team_front.visible, "Food shows neither offer nor detail attack/health badges")
    for i = 1, 6 do
        local lbl = ped_front:GetChild("CardLabel" .. i).text
        assert(not lbl:find("攻", 1, true) and not lbl:find("命", 1, true), "Food name excludes prose stats")
    end
    eq(ped_front:GetChild("DetailStats").w, 264, "Food trigger fits inside DetailStage")
    assert(not ped_front:GetChild("DetailStats").text:find("攻", 1, true), "Food trigger has no attack prose")

    -- 5E. Perks use true non-tier rows with no fabricated attack and health.
    assert(app:set_petpedia_filter({ category = "perks", page = 1, page_size = 6 }))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    assert(not offer_front.visible and not team_front.visible)
    eq(ped_front:GetChild("RowHead1").text, "非阶位", "Equipment row makes no numbered tier claim")
    eq(ped_front:GetChild("DetailStats").w, 264, "Equipment trigger fits inside DetailStage")

    -- Close Petpedia back to Lobby
    assert(app:close_petpedia())
    eq(app:view_model().screen, "lobby", "Closing Petpedia from Lobby returns to Lobby")

    -- 5F. Shop with Reward1 -> Petpedia with detail badges -> Shop -> Battle
    assert(app:start_mode("arena"))
    local shop_ref = app.session.run.shop
    shop_ref.team = {}
    shop_ref:summon_shop("ant", 1)
    shop_ref.rewards = { { id = "giraffe", cost = 0, base_cost = 0, frozen = false } }
    ui_shop.render(stage, pool, app:view_model())

    assert(app:open_petpedia({ category = "pets", page = 1, page_size = 6 }))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    eq(offer_front:GetChild("Reward1").x, common.COORDS.shop_reward_x, "Petpedia leaves reward geometry intact")
    assert(not offer_front.active and ped_front:GetChild("CardHit6").active, "Codex card receives input while reward parent is inactive")

    -- Close back to Shop: Reward1, Offer1..5, Team1..5 must restore position, Hit, TopTag, and badge geometry!
    assert(app:close_petpedia())
    eq(app:view_model().screen, "shop", "Closing Petpedia from Shop returns to Shop")
    ui_shop.render(stage, pool, app:view_model())
    local rw = offer_front:GetChild("Reward1")
    assert(rw.visible, "Shop Reward1 restored visible")
    eq(rw.x, common.COORDS.shop_reward_x, "Shop Reward1 x restored to shop_reward_x")
    eq(rw.y, common.COORDS.shop_shelf_y, "Shop Reward1 y restored to shop_shelf_y")
    eq(rw:GetChild("Hit").active, true, "Shop Reward1/Hit restored active")
    eq(rw:GetChild("TopTag").visible, true, "Shop Reward1/TopTag restored visible")
    local stat_x = common.COORDS.shop_stats.x
    eq(rw:GetChild("AtkFace").x, -stat_x, "Shop Reward1 attack badge restored")
    eq(rw:GetChild("HpFace").x, stat_x, "Shop Reward1 health badge restored")
    local t1 = team_front:GetChild("Team1")
    eq(t1.x, common.COORDS.shop_team_x[1], "Shop Team1 x restored")
    eq(t1.y, common.COORDS.shop_team_y, "Shop Team1 y restored")
    eq(t1:GetChild("Hit").active, true, "Shop Team1/Hit restored active")
    eq(t1:GetChild("AtkFace").x, -stat_x, "Shop Team1 attack badge restored")
    for i = 1, 5 do
        local of = offer_front:GetChild("Offer" .. i)
        if of.visible then
            eq(of.x, common.COORDS.shop_offer_x[i], "Shop Offer" .. i .. " x restored")
            eq(of:GetChild("Hit").active, true, "Shop Offer" .. i .. "/Hit restored active")
            eq(of:GetChild("AtkFace").x, -stat_x, "Shop Offer" .. i .. " attack badge restored")
        end
    end

    -- Shop -> Battle: battle positions & badges restore cleanly, Reward1 hidden
    assert(app:submit_turn())
    ui_battle.render(stage, pool, app:battle_frame_view_model(), app.pet_index, 0)
    assert(not offer_front:GetChild("Reward1").visible, "Battle hides Reward1")
    eq(team_front:GetChild("Team1"):GetChild("AtkFace").x, -32, "Battle Team1 AtkFace x restored to -32")
    eq(offer_front:GetChild("Offer1"):GetChild("AtkFace").x, -32, "Battle Offer1 AtkFace x restored to -32")
end

-- =========================================================================
-- 6. P1-2 Regression: Shop (>2 foods) -> Petpedia (Cricket preview) -> Shop
--    restores BOTH BtnFoodNextHit.active == true AND BtnFoodNextHit.visible == true
-- =========================================================================
do
    local app = client_mod.new({ seed = 11 })
    assert(app:start_mode("arena"))
    local shop_ref = app.session.run.shop
    shop_ref.foods = {
        { id = "apple", cost = 3, base_cost = 3, frozen = false },
        { id = "honey", cost = 3, base_cost = 3, frozen = false },
        { id = "cupcake", cost = 3, base_cost = 3, frozen = false },
    }
    local stage = make_full_stage()
    local pool = common.new_portrait_pool(stage, app.art)
    local sf = stage:GetChild("ShopFront")
    local btn_fnext_hit = sf:GetChild("BtnFoodNextHit")
    local btn_fnext_lbl = sf:GetChild("BtnFoodNextLabel")

    ui_shop.render(stage, pool, app:view_model())
    eq(btn_fnext_hit.active, true, "Initial Shop (>2 foods): BtnFoodNextHit.active")
    eq(btn_fnext_hit.visible, true, "Initial Shop (>2 foods): BtnFoodNextHit.visible")
    eq(btn_fnext_lbl.visible, true, "Initial Shop (>2 foods): BtnFoodNextLabel.visible")

    -- Open Petpedia & select preview item (cricket -> zombie_cricket), which hides ShopFront hits via vis(hit, false)
    assert(app:open_petpedia({ category = "pets" }))
    assert(app:select_petpedia_item("cricket", "pet"))
    ui_overlays.render_petpedia(stage, pool, app:view_model(), app.pet_index)
    eq(btn_fnext_hit.active, false, "Petpedia preview hides BtnFoodNextHit.active")
    eq(btn_fnext_hit.visible, false, "Petpedia preview hides BtnFoodNextHit.visible")
    eq(sf:GetChild("BtnFoodNextBg").visible, false, "Petpedia hides food paging plate")

    -- Return to Shop: BtnFoodNextHit MUST restore BOTH active == true AND visible == true
    assert(app:close_petpedia())
    ui_shop.render(stage, pool, app:view_model())
    eq(btn_fnext_hit.active, true, "P1-2: Petpedia -> Shop (>2 foods) must restore BtnFoodNextHit.active == true")
    eq(btn_fnext_hit.visible, true, "P1-2: Petpedia -> Shop (>2 foods) must restore BtnFoodNextHit.visible == true")
    eq(btn_fnext_lbl.visible, true, "P1-2: Petpedia -> Shop (>2 foods) must restore BtnFoodNextLabel.visible == true")
    eq(sf:GetChild("BtnFoodNextBg").visible, true, "Shop restores food paging plate")
end

-- =========================================================================
-- 7. TASK-80 Regression: Deterministic CJK wrap, kinsoku, atomic tokens,
--    full 106-entity catalog authority & Unity guard, extreme tall card
--    side-dock clamp, battle inspect/cast bounds, Solo Petpedia & cache
-- =========================================================================
do
    local tooltip_layout = require("turtle_ui_shop_tooltip")
    local ta = require("tests.support.tooltip-assertions")
    local app = client_mod.new({ seed = 7, friend_duel = false })
    local idx = app.pet_index

    -- Full 106-entity catalog authority + Unity conservative wrap/height guard (61*3 + 7*3 + 27 + 11 = 242)
    eq(ta.assert_catalog_authority(idx), 242, "All 106 catalog entries x applicable levels must pass authority & Unity guard")

    -- Snail Lv1/Lv2/Lv3: explicit 2-line wrap without wasting line 1 after "→ ", 56px body height
    for lv = 1, 3 do
        local snail = petpedia.build_tooltip({ id = "snail", kind = "team",
            unit = { uid = 1, id = "snail", level = lv, attack = 2, health = 3 } }, nil, nil, idx)
        local lines = tooltip_layout.text(snail, false)
        local bh, _, _, btxt = tooltip_layout.measure(lines, nil)
        local _, nl_count = btxt:gsub("\n", "\n")
        eq(nl_count, 1, "Snail Lv" .. lv .. " wraps cleanly into 2 explicit lines")
        eq(bh, 56, "Snail Lv" .. lv .. " reserves 2 * 23 + 10 = 56px")
        assert(btxt:match("^回合结束 → 若上场战败"), "Snail Lv" .. lv .. " line 1 must not break right after '→ '")
        assert(btxt:gsub("\n", ""):find(string.format("若上场战败，身前最近至多三名友军各获得 +%d 攻击。", lv), 1, true),
            "Snail Lv" .. lv .. " preserves full authoritative text")
        ta.assert_body_and_preview("snail/lv" .. lv, btxt, bh, lines)
    end
    local snail = petpedia.build_tooltip({ id = "snail", kind = "team",
        unit = { uid = 1, id = "snail", level = 1, attack = 2, health = 2 } }, nil, nil, idx)
    local _, _, _, btxt = tooltip_layout.measure(tooltip_layout.text(snail, false), nil)

    -- Atomic tokens (+1, -2, 12/12, Lv1, 50%, ★1, 攻+1, 命+2) and Chinese kinsoku
    local sample = "友军阵亡 → 原位召唤（Lv1 12/12 50% 攻+2 命+2 ★3），攻击力 +1 -2。"
    local wrapped = tooltip_layout.wrap_text(sample, 15.8)
    ta.assert_text_fidelity("kinsoku-sample", wrapped, sample)
    ta.assert_unity_fit("kinsoku-sample", wrapped, 96, ta.BODY_MAX_COLS, ta.BODY_LINE_H)
    eq(tooltip_layout.wrap_text(wrapped, 15.8), wrapped, "deterministic wrap must be idempotent")

    -- Extreme tall card (Rooster Lv2 + Mushroom + live_preview) in Team near mode -> side-dock fallback
    local stage = make_full_stage()
    local hud = stage:GetChild("TopHud")
    hud:SetAnchoredPosition(0, 322); hud:SetSizeDelta(1280, 56)
    hud.GetAnchoredPosition = function(self) return self.x, self.y end
    hud.GetSizeDelta = function(self) return self.w, self.h end
    local pool = common.new_portrait_pool(stage, app.art)
    local rooster = petpedia.build_tooltip({ id = "rooster", kind = "team", team_size = 5,
        unit = { uid = 2, id = "rooster", level = 2, attack = 50, health = 50, perk = "mushroom" } }, nil, nil, idx)
    local rbh, rdh, rh = tooltip_layout.measure(tooltip_layout.text(rooster, true), rooster.preview)
    local rx, ry, rcard_h, rcols = tooltip_layout.anchor(stage, { kind = "team", index = 3 }, "near", 0, rh, rbh, rdh, true)
    assert(rx and not rcols, "Extreme tall team card falls back to fixed-width side dock")
    local rleft = ta.assert_card_bounds("rooster/team/near/3", rx, ry, ta.CARD_W, rcard_h, {
        check_toast = true, expect_fixed_width = true,
    })
    assert(rleft >= ta.TOAST_HALF_W, "Side-dock clears Coach Toast horizontally")

    -- >2 foods pager active: food/offer/reward near & dock tooltips stay inside safe bounds & fixed 300px
    local pager = stage:GetChild("ShopFront"):GetChild("BtnFoodNextHit")
    pager:SetAnchoredPosition(278, -28); pager:SetSizeDelta(160, 38)
    pager.GetAnchoredPosition = function(self) return self.x, self.y end
    pager.GetSizeDelta = function(self) return self.w, self.h end
    pager:SetActive(true); pager:SetVisible(true)
    local mushroom_food = petpedia.build_tooltip({ id = "mushroom", kind = "food", offer = { id = "mushroom", cost = 3 } }, nil, nil, idx)
    local mbh, mdh, mh = tooltip_layout.measure(tooltip_layout.text(mushroom_food, true), mushroom_food.preview)
    for fi = 1, 2 do
        for _, mode in ipairs({ "near", "dock" }) do
            local fx, fy, fh, fcols = tooltip_layout.anchor(stage, { kind = "food", index = fi }, mode, 0, mh, mbh, mdh, true)
            assert(fx and not fcols, "Food tooltip with active pager keeps fixed 300px width")
            ta.assert_card_bounds("mushroom/food/" .. mode .. "/" .. fi, fx, fy, ta.CARD_W, fh, {
                check_toast = true, expect_fixed_width = true,
            })
        end
    end
    pager:SetVisible(false)

    -- Battle inspect & automatic cast at extreme screen edges keep fixed 300px width and safe bounds
    local tip_box = stage:GetChild("ShopFront"):GetChild("Tooltip")
    local rooster_unit = { uid = 2, id = "rooster", level = 2, attack = 50, health = 50, perk = "mushroom" }
    for _, automatic in ipairs({ false, true }) do
        for _, bx in ipairs({ -518, 0, 518 }) do
            ui_shop.render_battle_tooltip(stage, pool, rooster_unit, bx, idx, { rooster_unit }, automatic)
            ta.assert_card_bounds("battle-" .. (automatic and "cast" or "inspect") .. "/" .. bx,
                tip_box.x, tip_box.y, tip_box.w, tip_box.h, { expect_fixed_width = true })
        end
    end

    -- On-demand render cache skips redundant UI writes when tooltip state is unchanged
    local body_node = tip_box:GetChild("Body")
    local pos_writes = 0
    local orig_set_pos = tip_box.SetAnchoredPosition
    tip_box.SetAnchoredPosition = function(self, x, y) pos_writes = pos_writes + 1; return orig_set_pos(self, x, y) end
    local vm = { shop = { tooltip_target = { kind = "team", index = 1 }, tooltip_mode = "near", tooltip = snail } }
    ui_shop.refresh_tooltip(stage, pool, vm)
    eq(pos_writes, 1, "Initial render writes tooltip position once")
    ui_shop.refresh_tooltip(stage, pool, vm)
    eq(pos_writes, 1, "Unchanged refresh_tooltip hits render cache with zero DOM writes")
    assert(body_node.text == btxt)

    -- Solo Petpedia preview expands cleanly for 3-line Mushroom perk without clipping
    local page = petpedia.list({ tier_rows = true }, idx)
    page.selected = petpedia.build_tooltip({ id = "mushroom", kind = "petpedia", entry_kind = "food" }, nil, nil, idx)
    page.level = 1
    ui_overlays.render_petpedia(stage, pool, { petpedia = page })
    local pdesc = tip_box:GetChild("PreviewDesc")
    local pname = tip_box:GetChild("PreviewName")
    assert(pdesc.visible and pdesc.h >= 73 and tip_box.h >= 107, "Solo Petpedia Mushroom preview reserves 3-line height")
    ta.assert_unity_fit("petpedia/mushroom/PreviewDesc", pdesc.text, pdesc.h, ta.PREVIEW_MAX_COLS, ta.PREVIEW_LINE_H)
    assert(pdesc.y + pdesc.h / 2 <= pname.y - pname.h / 2 + 1, "Solo Petpedia PreviewDesc stays below PreviewName")
    assert(tip_box.y - tip_box.h / 2 > 191, "Solo Petpedia expanded preview clears TierDie0 below")
    -- Returning to shop after Petpedia invalidates cache and repaints immediately
    ui_shop.refresh_tooltip(stage, pool, vm)
    assert(pos_writes > 2 and tip_box:GetChild("Paper").visible, "Shop tooltip repaints cleanly after Petpedia reuse")

    -- Regression: battle cast card & battle inspect restore TooltipPreview after project(vm) calls pool.clear_preview()
    local preview_slot = assert(pool.renderer.get_slot("TooltipPreview"), "TooltipPreview slot must be bound")
    local preview_node = tip_box:GetChild("PreviewPortrait")
    for _, automatic in ipairs({ true, false }) do
        local label = automatic and "battle-cast" or "battle-inspect"
        ui_shop.render_battle_tooltip(stage, pool, rooster_unit, 0, idx, { rooster_unit }, automatic)
        assert(preview_slot.cur_vis == true and preview_slot.active_count > 0 and preview_slot.species_key ~= false,
            label .. ": initial render must populate TooltipPreview")
        assert(preview_node.visible, label .. ": PreviewPortrait must be visible initially")
        pool.clear_preview()
        assert(preview_slot.cur_vis == false and preview_slot.active_count == 0 and preview_slot.species_key == false,
            label .. ": pool.clear_preview() clears TooltipPreview")
        local writes_before = pos_writes
        ui_shop.render_battle_tooltip(stage, pool, rooster_unit, 0, idx, { rooster_unit }, automatic)
        assert(pos_writes > writes_before, label .. ": render_battle_tooltip must repaint after clear_preview()")
        assert(preview_slot.cur_vis == true and preview_slot.active_count > 0 and preview_slot.species_key ~= false,
            label .. ": TooltipPreview portrait must recover after clear_preview()")
        assert(preview_node.visible, label .. ": PreviewPortrait must recover visible after clear_preview()")
    end

    -- Regression: shop tooltip with preview hits cache when untouched, and recovers after external clear_preview()
    local preview_vm = { shop = { tooltip_target = { kind = "team", index = 1 }, tooltip_mode = "near", tooltip = rooster } }
    ui_shop.refresh_tooltip(stage, pool, preview_vm)
    assert(preview_slot.cur_vis == true and preview_slot.active_count > 0 and preview_slot.species_key ~= false,
        "shop-preview: initial render populates TooltipPreview")
    local shop_writes = pos_writes
    ui_shop.refresh_tooltip(stage, pool, preview_vm)
    eq(pos_writes, shop_writes, "shop-preview: unchanged refresh_tooltip still hits render cache")
    pool.clear_preview()
    assert(preview_slot.cur_vis == false and preview_slot.active_count == 0 and preview_slot.species_key == false,
        "shop-preview: external clear_preview() clears TooltipPreview")
    ui_shop.refresh_tooltip(stage, pool, preview_vm)
    assert(pos_writes > shop_writes, "shop-preview: refresh_tooltip must invalidate cache after external clear_preview()")
    assert(preview_slot.cur_vis == true and preview_slot.active_count > 0 and preview_slot.species_key ~= false,
        "shop-preview: TooltipPreview portrait must recover after external clear_preview()")
    assert(preview_node.visible, "shop-preview: PreviewPortrait must recover visible after external clear_preview()")

    -- Regression: Solo Compendium borrow_portrait=true invalidates Tooltip cache and repaints on return to Shop
    local comp_idx = petpedia.buildCompendiumIndex(idx.all)
    local comp_state = petpedia.newCompendiumState(comp_idx)
    assert(petpedia.selectSection(comp_idx, comp_state, "tier_2"))
    local comp_slice = petpedia.getSectionSlice(comp_idx, comp_state)
    assert(comp_slice.foods[3] ~= nil, "Tier 2 compendium must exercise borrow_portrait=true")
    local ped_front, ped_base = stage:GetChild("PetpediaFront"), stage:GetChild("PetpediaBase")
    local tabs_ch, grid_ch = {}, {}
    for i = 1, 7 do
        for _, suffix in ipairs({ "Rim", "Bg", "Label", "Dice" }) do
            tabs_ch[#tabs_ch + 1] = make_node("Section" .. i .. suffix)
        end
    end
    for i = 1, 10 do
        local lbl = make_node("CardLabel" .. i)
        lbl.GetAnchoredPosition = function(self) return self.x, self.y end
        grid_ch[#grid_ch + 1] = lbl
        grid_ch[#grid_ch + 1] = make_node("CardHit" .. i)
    end
    ped_front.children.CodexTabs = make_node("CodexTabs", tabs_ch)
    ped_front.children.CodexGrid = make_node("CodexGrid", grid_ch)
    ped_base.children.SelectedTileBg = make_node("SelectedTileBg")
    ui_shop.refresh_tooltip(stage, pool, vm)
    local borrow_writes = pos_writes
    ui_overlays.render_petpedia(stage, pool, { petpedia = comp_slice }, {
        petPanel = { 0, 0, 100, 100 }, specialPetPanel = { 0, 0, 100, 100 },
        columnsX = { -200, -100, 0, 100, 200 }, foodY = -200, preview = { 300, 100 },
        petRowsY = { 100, 0 }, specialPetRowsY = { 100, 0 },
    })
    assert(tip_box.visible and tip_box.w == 1280 and tip_box.h == 720 and not tip_box:GetChild("Paper").visible,
        "borrow_portrait=true must expand Tooltip to stage coords with chrome hidden")
    assert(preview_slot.cur_vis == true and preview_slot.active_count > 0,
        "borrow_portrait=true must keep borrowed TooltipPreview portrait visible")
    local after_borrow_writes = pos_writes
    assert(after_borrow_writes > borrow_writes, "borrow_portrait=true must reposition Tooltip")
    ui_shop.refresh_tooltip(stage, pool, vm)
    assert(pos_writes > after_borrow_writes and tip_box:GetChild("Paper").visible and tip_box.w == ta.CARD_W
        and body_node.text == btxt,
        "Returning to shop after borrow_portrait=true must invalidate cache and repaint full tooltip")

    -- Hardening: render_key distinguishes main_x, inline_tier, preview_x, and battle_tip mode
    local k_base = tooltip_layout.render_key(pool, rooster, 0, 100, 300, 180, "body", "prev", 0, false, nil, false)
    assert(k_base.sig ~= tooltip_layout.render_key(pool, rooster, 0, 100, 300, 180, "body", "prev", -150, false, nil, false).sig,
        "render_key must distinguish main_x")
    assert(k_base.sig ~= tooltip_layout.render_key(pool, rooster, 0, 100, 300, 180, "body", "prev", 0, true, nil, false).sig,
        "render_key must distinguish inline_tier")
    assert(k_base.sig ~= tooltip_layout.render_key(pool, rooster, 0, 100, 300, 180, "body", "prev", 0, false, 150, false).sig,
        "render_key must distinguish preview_x")
    assert(k_base.sig ~= tooltip_layout.render_key(pool, rooster, 0, 100, 300, 180, "body", "prev", 0, false, nil, true).sig,
        "render_key must distinguish battle_tip mode")
end

print("wave1 visual preview & fidelity tests passed (" .. _VERSION .. ")")
