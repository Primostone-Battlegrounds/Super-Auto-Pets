-- Petpedia index, keyword glossary, pagination, and unified Tooltip ViewModel.
local catalog_mod = require("autopets.turtle.catalog")
local art_mod = require("autopets.art_turtle")
-- BEGIN FRIEND DUEL
local release_data = require("autopets.release_data")
local animal_ability = require("autopets.animal_ability")
-- END FRIEND DUEL

local petpedia = {}
petpedia.PAGE_SIZE, petpedia.ROW_WIDTH, petpedia.ROW_COUNT = 8, 4, 4

-- BEGIN SOLO SINGLE ROOT
petpedia.TIER_PAGE_SIZE = 12

local TIER_OPEN_ROUNDS = {}
local round = 0
while not TIER_OPEN_ROUNDS[6] do
    round = round + 1
    local tier = catalog_mod.tier_for_round(round)
    if not TIER_OPEN_ROUNDS[tier] then TIER_OPEN_ROUNDS[tier] = round end
end

local function split_gallery(entries)
    local columns, supplements, pages = {}, {}, 0
    for _, entry in ipairs(entries) do
        local column = entry.kind == "pet" and 1 or (entry.kind == "food" and not entry.generated and 2)
        if column and entry.tier >= 1 and entry.tier <= 6 then
            local slot = (entry.tier - 1) * 2 + column
            local list = columns[slot] or {}
            list[#list + 1], columns[slot] = entry, list
            pages = math.max(pages, #list)
        else
            supplements[#supplements + 1] = entry
        end
    end
    return columns, supplements, pages
end
-- END SOLO SINGLE ROOT

-- BEGIN FRIEND DUEL
petpedia.RELEASE_ART_MAP = {
    -- 18 release server pets -> v4 art_turtle sticker portraits
    reed_turtle = {"turtle", "pet"}, ember_swift = {"pigeon", "pet"}, cottontail_rabbit = {"rabbit", "pet"},
    alder_marmot = {"beaver", "pet"}, maple_fox = {"dog", "pet"}, river_otter = {"otter", "pet"},
    slate_muskdeer = {"deer", "pet"}, sunset_cat = {"cat", "pet"}, cloud_sheep = {"sheep", "pet"},
    dawn_tapir = {"pig", "pet"}, cinder_caracal = {"leopard", "pet"}, fern_quail = {"duck", "pet"},
    moon_yak = {"ox", "pet"}, storm_kestrel = {"parrot", "pet"}, mist_crane = {"flamingo", "pet"},
    frost_muskox = {"bison", "pet"}, night_pangolin = {"armadillo", "pet"}, tidal_narwhal = {"whale", "pet"},
    -- 5 release server tokens -> v4 art_turtle portraits
    rabbit_kit = {"rabbit", "pet"}, otter_pup = {"otter", "pet"}, lambkin = {"ram", "token"},
    fern_chick = {"chick", "token"}, tidal_calf = {"fish", "pet"},
    -- 12 release server foods -> v4 art_turtle food portraits
    dew_berry = {"apple", "food"}, sun_seed = {"cupcake", "food"}, stone_jelly = {"garlic", "food"},
    glow_bun = {"honey", "food"}, wind_rice = {"salad_bowl", "food"}, golden_reed = {"pear", "food"},
    clear_plum = {"better_apple", "food"}, fennel_twist = {"bread", "food"}, honeyed_taro = {"cake", "food"},
    pearl_broth = {"milk", "food"}, winter_roselle = {"melon", "food"}, night_orchard = {"pizza", "food"},
}
-- END FRIEND DUEL

local TRIGGER_LABELS = {
    start_of_battle = "战斗开始", start_of_turn = "回合开始", end_of_turn = "回合结束",
    buy = "购买", sell = "出售", roll = "刷新", level_up = "升级", faint = "阵亡",
    hurt = "受伤", knock_out = "击倒", before_attack = "攻击前", attacks = "攻击时",
    after_attack = "攻击后", eat_food = "进食", summoned = "入场",
    friend_summoned = "友军入场", friend_faints = "友军阵亡", friend_ahead_faints = "前方友军阵亡",
    friend_ahead_attacks = "前方友军攻击", friend_hurt = "友军受伤", friend_bought = "购买友军",
    friend_sold = "出售友军", friend_eats_food = "友军进食", buy_tier1_pet = "购买1阶宠物",
    before_food_apply = "食物增幅", friend_ability_repeated = "重复友军技能", enemy_summoned = "敌军入场",
}

local AUTO_TARGET_FOODS = {
    canned_food = "商店全体", salad_bowl = "随机2名友军", sushi = "随机3名友军", pizza = "随机2名友军",
}

local PHASE_LABELS = {battle = "战斗生效", shop = "商店生效", both = "商店与战斗生效"}

function petpedia.normalize_stat_text(text)
    if type(text) ~= "string" or text == "" then return "" end
    local s = text
    s = s:gsub("[Tt]ier%s*(%d+)", "★%1")
    s = s:gsub("%+(%d+)/%+(%d+)", function(a, h)
        local an, hn = tonumber(a) or 0, tonumber(h) or 0
        if an > 0 and hn > 0 then return string.format("攻+%d 命+%d", an, hn) end
        if an > 0 then return string.format("攻+%d", an) end
        if hn > 0 then return string.format("命+%d", hn) end
        return "攻+0 命+0"
    end)
    s = s:gsub("(%d+)%s*金币", function(n)
        return (tonumber(n) == 0) and "免费" or (n .. " 金币")
    end)
    s = s:gsub("0金币", "免费")
    s = s:gsub("%s+免费", "免费")
    return s
end

local normalize_stat_text = petpedia.normalize_stat_text

function petpedia.strip_leading_trigger(text, trigger_label)
    if type(text) ~= "string" or text == "" then return "" end
    if type(trigger_label) == "string" and trigger_label ~= "" then
        local prefix = trigger_label .. "："
        if text:sub(1, #prefix) == prefix then
            return text:sub(#prefix + 1)
        end
    end
    return text
end

-- Spawned food / summon token / combat perk onboarding glossary (G1 unified stat & gold copy)
petpedia.KEYWORDS = {
    {id = "bread_crumbs", keys = {"面包屑"}, skip = {bread_crumbs = true}, text = "面包屑（免费）：使 1 名友军 攻+1"},
    {id = "bus", keys = {"巴士", "公交车"}, skip = {bus = true}, text = "巴士：攻5 命3 衍生物，自带辣椒"},
    {id = "chili", keys = {"辣椒"}, skip_perk = "chili", text = "辣椒：攻击时对目标后方敌人造成 5 点伤害"},
    {id = "melon", keys = {"西瓜甲", "西瓜"}, skip_perk = "melon", text = "西瓜甲：抵挡 1 次伤害中的最多 20 点"},
    {id = "garlic", keys = {"蒜头甲", "蒜头", "大蒜"}, skip_perk = "garlic", text = "蒜头甲：受到伤害减少 2 点（最少 1 点）"},
    {id = "honey", keys = {"蜂蜜"}, skip_perk = "honey", text = "蜂蜜：阵亡时召唤 1 只 攻1 命1 蜜蜂"},
    {id = "bee", keys = {"蜜蜂"}, skip = {bee = true}, text = "蜜蜂：攻1 命1 衍生物"},
    {id = "chocolate_milk", keys = {"巧克力牛奶"}, skip = {chocolate_milk = true, better_chocolate_milk = true, best_chocolate_milk = true}, text = "巧克力牛奶（免费）：使 1 名友军 攻+1（随奶牛等级提升）"},
    {id = "milk", keys = {"牛奶"}, skip = {milk = true, better_milk = true, best_milk = true, chocolate_milk = true, better_chocolate_milk = true, best_chocolate_milk = true}, text = "牛奶（免费）：使 1 名友军 攻+1 命+2（随奶牛等级提升）"},
    {id = "peanut", keys = {"花生"}, skip_perk = "peanut", text = "花生：攻击造成伤害即可直接击倒目标"},
    {id = "coconut", keys = {"椰子盾", "椰子"}, skip_perk = "coconut", text = "椰子盾：完全抵挡下一次受到的伤害"},
    {id = "steak", keys = {"牛排"}, skip_perk = "steak", text = "牛排：下次攻击额外造成 20 点伤害"},
    {id = "meat_bone", keys = {"带肉骨头", "肉骨头"}, skip_perk = "meat_bone", text = "肉骨头：攻击额外造成 3 点伤害"},
    {id = "zombie_cricket", keys = {"僵尸蟋蟀"}, skip = {zombie_cricket = true}, text = "僵尸蟋蟀：攻1 命1 衍生物（随等级提升）"},
    {id = "zombie_fly", keys = {"僵尸苍蝇"}, skip = {zombie_fly = true}, text = "僵尸苍蝇：攻4 命4 衍生物（随等级提升）"},
    {id = "ram", keys = {"公羊"}, skip = {ram = true}, text = "公羊：攻2 命2 衍生物（随等级提升）"},
    {id = "dirty_rat", keys = {"脏老鼠"}, skip = {dirty_rat = true}, text = "脏老鼠：在敌方前排召唤 攻1 命1 敌方单位"},
    {id = "chick", keys = {"小鸡"}, skip = {chick = true}, text = "小鸡：继承公鸡一半攻击、命1 的衍生物"},
    {id = "mushroom", keys = {"蘑菇"}, skip_perk = "mushroom", text = "蘑菇：阵亡时复活为 攻1 命1 本体"},
    {id = "weak", keys = {"弱化"}, text = "弱化：受到的所有伤害额外增加 3 点"},
    {id = "sleeping_pill", keys = {"安眠药"}, skip = {sleeping_pill = true}, text = "安眠药：在商店内使 1 名友军触发阵亡效果"},
    {id = "cake", keys = {"蛋糕装备"}, skip_perk = "cake", text = "蛋糕：回合结束时出售价值 +1 金币"},
    {id = "bread", keys = {"面包装备"}, skip_perk = "bread", text = "面包：回合结束时临时 命+7"},
    {id = "apple", keys = {"苹果"}, skip = {apple = true, better_apple = true, best_apple = true}, text = "苹果：使 1 名友军永久 攻+1 命+1（随蠕虫等级提升）"},
}

function petpedia.keyword_hint_for(entry)
    if type(entry) ~= "table" then return nil end
    local text = ""
    if type(entry.desc) == "table" then text = table.concat(entry.desc, " ")
    elseif type(entry.desc) == "string" then text = entry.desc
    else text = table.concat({entry.active_desc or "", entry.desc_lv1 or "", entry.summary or ""}, " ") end
    if text == "" then return nil end
    local ekind, eid = entry.entry_kind or entry.kind, entry.id
    local parts = {}
    for _, kw in ipairs(petpedia.KEYWORDS) do
        local skip = (kw.skip and kw.skip[eid]) or (kw.skip_perk and ekind == "perk" and eid == kw.skip_perk)
        if not skip then
            local matched = false
            for _, needle in ipairs(kw.keys) do
                if string.find(text, needle, 1, true) then matched = true; break end
            end
            if matched then parts[#parts + 1] = kw.text end
        end
    end
    if #parts == 0 then return nil end
    return "注：" .. table.concat(parts, "；")
end

petpedia.CATEGORIES = {
    {id = "all", label = "全部"}, {id = "pets", label = "常规宠物"},
    {id = "t1", label = "1阶宠物"}, {id = "t2", label = "2阶宠物"}, {id = "t3", label = "3阶宠物"},
    {id = "t4", label = "4阶宠物"}, {id = "t5", label = "5阶宠物"}, {id = "t6", label = "6阶宠物"},
    {id = "rare", label = "稀有宠物"}, {id = "tokens", label = "召唤物"},
    {id = "foods", label = "食物"}, {id = "perks", label = "装备"},
}
local FORMAL_CATEGORIES = {{id = "pets", label = "常规宠物"}, {id = "foods", label = "食物"}}

local function format_trigger(trigger)
    if not trigger then return "无触发" end
    if type(trigger) == "string" then return TRIGGER_LABELS[trigger] or trigger end
    local parts = {}
    for _, key in ipairs(trigger) do parts[#parts + 1] = TRIGGER_LABELS[key] or key end
    return #parts > 0 and table.concat(parts, " / ") or "无触发"
end

local function copy_desc(desc)
    if type(desc) == "table" then
        local d1 = normalize_stat_text(desc[1] or "")
        local d2 = normalize_stat_text(desc[2] or d1)
        local d3 = normalize_stat_text(desc[3] or d2)
        return {d1, d2, d3}
    end
    local text = normalize_stat_text(type(desc) == "string" and desc or "")
    return {text, text, text}
end

local function tier_label(tier, kind, generated, rare)
    if kind == "perk" then return "装备" end
    if kind == "token" then return "召唤物" end
    if rare then return "稀有 ★1" end
    if generated then return "衍生食物" end
    return string.format("★%d", tier or 1)
end

local function make_entry(kind, art_kind, def, art)
    local layers = art.get(def.id, art_kind)
    local desc = copy_desc(def.desc)
    local tags = {}
    if kind == "pet" then tags[#tags + 1] = "T" .. tostring(def.tier or 1)
    elseif kind == "rare" then tags[#tags + 1] = "稀有"
    elseif kind == "token" then tags[#tags + 1] = "召唤物"
    elseif kind == "food" then
        tags[#tags + 1] = def.generated and "衍生食物" or ("T" .. tostring(def.tier or 1) .. " 食物")
        if AUTO_TARGET_FOODS[def.id] then tags[#tags + 1] = AUTO_TARGET_FOODS[def.id] end
        if def.temp then tags[#tags + 1] = "本回合临时" end
    elseif kind == "perk" then
        tags[#tags + 1] = PHASE_LABELS[def.phase] or "装备"
    end
    local entry = {
        id = def.id, kind = kind, art_id = def.id, art_kind = art_kind,
        art_layers = layers, art_layer_count = layers and #layers or 0,
        name = def.name or def.id, en_name = def.en_name or def.id,
        tier = def.tier or 0, tier_label = tier_label(def.tier, kind, def.generated, def.rare),
        attack = def.attack, health = def.health,
        cost = def.cost or ((kind == "pet" or kind == "rare") and 3 or nil),
        perk = def.perk or def.default_perk, phase = def.phase,
        rare = def.rare == true, generated = def.generated == true, token = def.token == true,
        auto_target = AUTO_TARGET_FOODS[def.id], trigger = def.trigger,
        trigger_label = kind == "food" and (AUTO_TARGET_FOODS[def.id] or "指定友军")
            or kind == "perk" and (PHASE_LABELS[def.phase] or "装备") or format_trigger(def.trigger),
        desc = desc, desc_lv1 = desc[1], desc_lv2 = desc[2], desc_lv3 = desc[3], summary = desc[1], tags = tags,
    }
    entry.keyword_hint = petpedia.keyword_hint_for(entry)
    return entry
end

function petpedia.build_index(catalog, art, formal)
    catalog, art = catalog or catalog_mod, art or art_mod
    local all, by_key, by_id, ordinal = {}, {}, {}, {}
    local buckets = {
        pets = {}, rare = {}, tokens = {}, foods = {}, foods_regular = {}, foods_generated = {}, perks = {},
        t0 = {}, t1 = {}, t2 = {}, t3 = {}, t4 = {}, t5 = {}, t6 = {},
    }
    local function register(entry, kind)
        by_key[kind .. ":" .. entry.id] = entry
        if not by_id[entry.id] then by_id[entry.id] = entry end
    end
    local function list_entry(entry, bucket_list)
        all[#all + 1] = entry
        ordinal[entry] = #all
        for _, name in ipairs(bucket_list) do buckets[name][#buckets[name] + 1] = entry end
    end
    local function push(entry, bucket_list)
        register(entry, entry.art_kind)
        list_entry(entry, bucket_list)
    end
    if not formal then
        for tier = 1, 6 do
            for _, def in ipairs(catalog.pets_at_tier(tier)) do
                push(make_entry("pet", "pet", def, art), {"pets", "t" .. tier})
            end
        end
        for _, def in ipairs(catalog.pets) do
            if def.rare then push(make_entry("rare", "pet", def, art), {"rare"}) end
        end
        for _, def in ipairs(catalog.tokens) do push(make_entry("token", "token", def, art), {"tokens"}) end
        for _, def in ipairs(catalog.regular_foods) do push(make_entry("food", "food", def, art), {"foods", "foods_regular"}) end
        for _, def in ipairs(catalog.generated_foods) do push(make_entry("food", "food", def, art), {"foods", "foods_generated"}) end
        for _, def in ipairs(catalog.perks) do push(make_entry("perk", "perk", def, art), {"perks", "t0"}) end
    end
    -- BEGIN FRIEND DUEL
    -- Friend clients also accept the legacy server IDs for tooltips and art.
    local rel_triggers = {start = "start_of_battle", faint = "faint", hurt = "hurt", attack = "attacks", summon = "friend_summoned"}
    local function reg_release(id, kind, name, tier, atk, hp, cost, trig, d1, d2, d3)
        local map = petpedia.RELEASE_ART_MAP[id] or {"turtle", kind == "food" and "food" or "pet"}
        local art_id, art_kind = map[1], map[2]
        local layers = art.get(art_id, art_kind)
        local entry = {
            id = id, kind = kind, art_id = art_id, art_kind = art_kind,
            art_layers = layers, art_layer_count = layers and #layers or 0,
            name = name or id, en_name = id, tier = tier or 0, generated = false,
            tier_label = tier_label(tier, kind, false, false),
            attack = atk, health = hp, cost = cost,
            trigger = trig, trigger_label = kind == "food" and "指定友军" or format_trigger(trig),
            desc = {d1 or "", d2 or d1 or "", d3 or d2 or d1 or ""},
            desc_lv1 = d1 or "", desc_lv2 = d2 or d1 or "", desc_lv3 = d3 or d2 or d1 or "",
            summary = d1 or "", tags = {},
        }
        entry.keyword_hint = petpedia.keyword_hint_for(entry)
        register(entry, kind)
        return entry
    end
    for _, def in ipairs(release_data.pets or {}) do
        local _, d1 = animal_ability.describe(release_data, def, 1, false)
        local _, d2 = animal_ability.describe(release_data, def, 2, false)
        local _, d3 = animal_ability.describe(release_data, def, 3, false)
        local trig = def.ability and rel_triggers[def.ability.trigger] or nil
        local entry = reg_release(def.id, "pet", def.name, def.tier, def.attack, def.health, 3, trig, d1, d2, d3)
        if formal then list_entry(entry, {"pets", "t" .. def.tier}) end
    end
    for id, tok in pairs(release_data.token_by_id or {}) do
        reg_release(id, "token", tok.name, 0, tok.attack, tok.health, nil, nil, "战斗召唤衍生物。")
    end
    for _, f in ipairs(release_data.foods or {}) do
        local parts = {}
        if (f.attack or 0) > 0 then parts[#parts + 1] = string.format("攻+%d", f.attack) end
        if (f.health or 0) > 0 then parts[#parts + 1] = string.format("命+%d", f.health) end
        local adj = {}
        if (f.adjacent_attack or 0) > 0 then adj[#adj + 1] = string.format("攻+%d", f.adjacent_attack) end
        if (f.adjacent_health or 0) > 0 then adj[#adj + 1] = string.format("命+%d", f.adjacent_health) end
        local extra = #adj > 0 and ("，相邻友军 " .. table.concat(adj, " ")) or ""
        local fd = string.format("使目标友军获得 %s%s。", #parts > 0 and table.concat(parts, " ") or "增益", extra)
        local entry = reg_release(f.id, "food", f.name, f.tier, nil, nil, 3, nil, fd)
        if formal then list_entry(entry, {"foods", "foods_regular"}) end
    end
    -- END FRIEND DUEL
    local function tier_order(a, b)
        local at, bt = a.tier, b.tier
        if at == bt then return ordinal[a] < ordinal[b] end
        return at ~= 0 and (bt == 0 or at < bt)
    end
    table.sort(all, tier_order)
    local counts = {all = #all}
    for k, list in pairs(buckets) do
        table.sort(list, tier_order)
        counts[k] = #list
    end
    -- A nil hint is a completed glossary lookup for both kinds of registered entries.
    return {all = all, buckets = buckets, by_key = by_key, by_id = by_id, counts = counts,
        formal = formal == true, hints_ready = true}
end

local default_index
local function get_index(index)
    if index then return index end
    if not default_index then default_index = petpedia.build_index(catalog_mod, art_mod) end
    return default_index
end

-- BEGIN SOLO SINGLE ROOT
local FOOD_PAGE_SIZE = 5
local GENERATED_FOODS_BY_SOURCE = {
    pigeon = {"bread_crumbs"},
    worm = {"better_apple", "best_apple"},
    cow = {"milk", "chocolate_milk", "better_milk", "better_chocolate_milk", "best_milk", "best_chocolate_milk"},
}
local NON_SHOP_PERK_SOURCE = {peanut = "scorpion", coconut = "gorilla"}

function petpedia.compendiumEntryId(entry)
    return entry.art_kind .. ":" .. entry.id
end

function petpedia.buildCompendiumIndex(entries)
    local byId, sections, linkedByPet = {}, {special = {pets = {}, foods = {}}}, {}
    for tier, unlockRound in ipairs(TIER_OPEN_ROUNDS) do
        sections["tier_" .. tier] = {tier = tier, unlockRound = unlockRound, pets = {}, foods = {}}
    end
    entries = entries or get_index().all
    for _, entry in ipairs(entries) do
        local key = petpedia.compendiumEntryId(entry)
        assert(not byId[key], "duplicate compendium entry " .. key)
        byId[key] = entry
    end
    local generated, attachedPerks = {}, {}
    for sourceId, foodIds in pairs(GENERATED_FOODS_BY_SOURCE) do
        local key, linked = "pet:" .. sourceId, {}
        if byId[key] then
            for _, id in ipairs(foodIds) do
                local food = byId["food:" .. id]
                if food and food.generated then
                    linked[#linked + 1] = food
                    generated[id] = true
                end
            end
            linkedByPet[key] = linked
        end
    end
    for _, entry in ipairs(entries) do
        if entry.kind == "pet" then
            local section = assert(sections["tier_" .. entry.tier], "invalid shop pet tier for " .. entry.id)
            section.pets[#section.pets + 1] = entry
        elseif entry.kind == "token" or entry.kind == "rare" then
            local pets = sections.special.pets
            pets[#pets + 1] = entry
        elseif entry.kind == "food" then
            if entry.generated then
                assert(generated[entry.id], "missing source for generated food " .. entry.id)
            else
                local section = assert(sections["tier_" .. entry.tier], "invalid shop food tier for " .. entry.id)
                local linked = entry.perk and assert(byId["perk:" .. entry.perk], "unknown food perk " .. entry.perk)
                section.foods[#section.foods + 1] = {entry = entry, linkedPerk = linked}
                if linked then attachedPerks[linked.id] = true end
            end
        else
            assert(entry.kind == "perk", "unknown compendium entry kind " .. entry.kind)
        end
    end
    for _, entry in ipairs(entries) do
        if entry.kind == "perk" and not attachedPerks[entry.id] then
            local source = byId["pet:" .. (NON_SHOP_PERK_SOURCE[entry.id] or "")]
            local tier = source and source.tier or entry.tier
            local section = assert(sections["tier_" .. tier], "missing display tier for standalone perk " .. entry.id)
            section.foods[#section.foods + 1] = {entry = entry, sourcePet = source}
        end
    end
    for _, section in pairs(sections) do
        section.foodTotalPages = math.max(1, (#section.foods + FOOD_PAGE_SIZE - 1) // FOOD_PAGE_SIZE)
    end
    return {byId = byId, sections = sections, linkedByPet = linkedByPet}
end

local function firstSectionEntry(section)
    local entry = section.pets[1] or (section.foods[1] and section.foods[1].entry)
    return entry and petpedia.compendiumEntryId(entry)
end

function petpedia.newCompendiumState(index)
    return {activeSection = "tier_1", foodSubPage = 1, selectedEntryId = firstSectionEntry(index.sections.tier_1)}
end

function petpedia.selectSection(index, state, id)
    local section = index.sections[id]
    if not section then return false end
    if state.activeSection ~= id then
        state.activeSection, state.foodSubPage, state.selectedEntryId = id, 1, firstSectionEntry(section)
    end
    return true
end

local function foodPageBounds(section, page)
    local first = (page - 1) * FOOD_PAGE_SIZE + 1
    return first, math.min(first + FOOD_PAGE_SIZE - 1, #section.foods)
end

local function selectedPageFood(section, page, id)
    local first, last = foodPageBounds(section, page)
    for slot = first, last do
        local item = section.foods[slot]
        if petpedia.compendiumEntryId(item.entry) == id then return item end
    end
end

function petpedia.setFoodSubPage(index, state, delta)
    local section = index.sections[state.activeSection]
    local oldPage = state.foodSubPage
    local page = math.max(1, math.min(section.foodTotalPages, oldPage + (math.tointeger(delta) or 0)))
    if page == oldPage then return false end
    if selectedPageFood(section, oldPage, state.selectedEntryId) then
        local first = foodPageBounds(section, page)
        state.selectedEntryId = petpedia.compendiumEntryId(section.foods[first].entry)
    end
    state.foodSubPage = page
    return true
end

function petpedia.selectEntry(index, state, id)
    local section = index.sections[state.activeSection]
    for _, entry in ipairs(section.pets) do
        if petpedia.compendiumEntryId(entry) == id then
            state.selectedEntryId = id
            return true
        end
    end
    if not selectedPageFood(section, state.foodSubPage, id) then return false end
    state.selectedEntryId = id
    return true
end

function petpedia.getSectionSlice(index, state)
    local section = index.sections[state.activeSection]
    local selected = index.byId[state.selectedEntryId]
    local foods, selectedFood = {}, nil
    local first, last = foodPageBounds(section, state.foodSubPage)
    for slot = first, last do
        local item = section.foods[slot]
        foods[#foods + 1] = item
        if item.entry == selected then selectedFood = item end
    end
    return {
        activeSection = state.activeSection, sectionTier = section.tier, unlockRound = section.unlockRound,
        pets = section.pets, foods = foods, foodSubPage = state.foodSubPage, foodTotalPages = section.foodTotalPages,
        selectedEntryId = state.selectedEntryId, selectedEntry = selected, selectedFood = selectedFood,
        linkedEntries = index.linkedByPet[state.selectedEntryId],
    }
end
-- END SOLO SINGLE ROOT

function petpedia.get(id, kind, index)
    if not id then return nil end
    local idx = get_index(index)
    if kind then
        local art_kind = kind == "rare" and "pet" or kind
        return idx.by_key[art_kind .. ":" .. id] or idx.by_id[id]
    end
    return idx.by_id[id]
end

local function matches_search(entry, needle)
    if not needle or needle == "" then return true end
    local q = string.lower(needle)
    return string.find(string.lower(entry.id), q, 1, true) ~= nil
        or string.find(string.lower(entry.en_name), q, 1, true) ~= nil
        or string.find(entry.name, needle, 1, true) ~= nil
end

function petpedia.list(opts, index)
    opts = opts or {}
    local idx = get_index(index)
    local category = opts.category or "all"
    local source = category == "all" and idx.all or idx.buckets[category] or idx.all
    local tier_filter = opts.tier
    if tier_filter == "all" or tier_filter == -1 then tier_filter = nil
    elseif tier_filter == "none" then tier_filter = 0 end
    local filtered = {}
    for _, entry in ipairs(source) do
        local ok_tier = tier_filter == nil or entry.tier == tier_filter
        local ok_gen = opts.generated == nil or entry.generated == opts.generated
        if ok_tier and ok_gen and matches_search(entry, opts.search) then
            filtered[#filtered + 1] = entry
        end
    end
    local page_size = math.max(1, math.min(petpedia.PAGE_SIZE, math.tointeger(opts.page_size) or petpedia.PAGE_SIZE))
    local total = #filtered
    -- BEGIN SOLO SINGLE ROOT
    local browsable = opts.tier_rows == true and not idx.formal
    local columns, gallery_pages
    if browsable and tier_filter == nil and (category == "all" or category == "pets" or category == "foods") then
        columns, filtered, gallery_pages = split_gallery(filtered)
    end
    -- END SOLO SINGLE ROOT
    local starts, row, col, tier = {1}, 0, 0, nil
    for i, entry in ipairs(filtered) do
        local next_row = tier ~= entry.tier or col == petpedia.ROW_WIDTH
        if i - starts[#starts] == page_size or (next_row and row == petpedia.ROW_COUNT) then
            starts[#starts + 1], row, next_row = i, 0, true
        end
        if next_row then row, col = row + 1, 0 end
        tier, col = entry.tier, col + 1
    end
    local total_pages = #starts
    -- BEGIN SOLO SINGLE ROOT
    if gallery_pages and gallery_pages > 0 then
        total_pages = gallery_pages + (#filtered > 0 and total_pages or 0)
    end
    -- END SOLO SINGLE ROOT
    local page = math.max(1, math.min(total_pages, math.tointeger(opts.page) or 1))
    local first, last, items = starts[page], (starts[page + 1] or total + 1) - 1, {}
    -- BEGIN SOLO SINGLE ROOT
    local cells
    if gallery_pages and page <= gallery_pages then
        cells, first, last = {}, 1, 0
        page_size = petpedia.TIER_PAGE_SIZE
        for slot = 1, page_size do
            local entry = columns[slot] and columns[slot][page]
            if entry then
                items[#items + 1] = entry
                cells[#cells + 1] = {row = (slot + 1) // 2, col = (slot - 1) % 2 + 1}
            end
        end
    elseif gallery_pages then
        local extras_page = page - gallery_pages
        first, last = starts[extras_page], (starts[extras_page + 1] or #filtered + 1) - 1
    end
    -- END SOLO SINGLE ROOT
    for i = first, last do items[#items + 1] = filtered[i] end
    local tabs = {}
    for _, tab in ipairs(idx.formal and FORMAL_CATEGORIES or petpedia.CATEGORIES) do
        tabs[#tabs + 1] = {id = tab.id, label = tab.label, count = idx.counts[tab.id] or 0, active = tab.id == category}
    end
    return {
        category = category, tier = tier_filter, search = opts.search or "",
        page = page, page_size = page_size, total = total, total_pages = total_pages,
        has_prev = page > 1, has_next = page < total_pages,
        items = items, counts = idx.counts, category_tabs = tabs, formal = idx.formal,
        -- BEGIN SOLO SINGLE ROOT
        tier_rows = cells ~= nil, item_cells = cells, unlock_rounds = browsable and TIER_OPEN_ROUNDS or nil,
        -- END SOLO SINGLE ROOT
    }
end

local function xp_info(level, xp)
    level, xp = level or 1, xp or 0
    if level >= 3 or xp >= 5 then return 5, "Lv3 (满级)" end
    if level == 2 or xp >= 2 then return 5, string.format("Lv2 (%d/3 升3星)", math.max(0, xp - 2)) end
    return 2, string.format("Lv1 (%d/2 升2星)", xp)
end

-- Per-turn / per-battle trigger caps matching src/autopets/turtle/tiers/*.lua
local TRIGGER_LIMITS = {
    cat = 2,
    rabbit = 3,
    dragon = 4,
    fly = 3,
    ox = "level",
    hippo = 3,
    gorilla = "level",
    snake = 5,
}

function petpedia.trigger_limit_for(id, level)
    local lim = TRIGGER_LIMITS[id]
    if lim == "level" then return math.max(1, math.min(3, tonumber(level) or 1)) end
    return lim
end

local function compute_live_preview(id, level, atk, ctx)
    local lv = math.max(1, math.min(3, tonumber(level) or 1))
    local a = tonumber(atk) or 0
    if id == "dodo" and a > 0 then
        local gain = math.floor(a * lv / 2)
        return string.format("当前预计：前方友军 攻+%d", gain)
    elseif id == "crab" then
        local best_hp = tonumber(ctx and ctx.max_other_ally_hp) or 0
        local hp = tonumber(ctx.unit.health) or 0
        if hp >= 50 then return "当前生命已达上限" end
        if best_hp <= 0 then return "当前预计：需有其他友军提供生命值" end
        local gain = math.min(50 - hp, math.floor(best_hp * lv / 4))
        if gain == 0 then return "当前友军生命不足以提供加成" end
        return string.format("当前预计：额外获得 命+%d", gain)
    elseif id == "rooster" and a > 0 then
        local chick_atk = math.max(1, math.floor(a / 2))
        return string.format("当前预计：召唤 %d 只 攻%d 命1 小鸡", lv, chick_atk)
    elseif id == "leopard" and a > 0 then
        local dmg = math.max(1, math.floor(a / 2))
        return string.format("当前预计：对 %d 名敌人各造成 %d 点伤害", lv, dmg)
    end
    return nil
end

local function build_hints(kind, entry, ctx, offer, unit)
    local hints = {}
    if kind == "pet" or kind == "reward" then
        local cost = offer and offer.cost or entry.cost or 3
        if (ctx.gold or 0) < cost then
            hints[#hints + 1] = "金币不足，可先冻结保留至下回合"
        else
            if (ctx.team_size or 0) < 5 then hints[#hints + 1] = "点击空位或拖拽入阵购买" end
            if ctx.can_combine then hints[#hints + 1] = "点击同名友军购买合并升星"
            elseif (ctx.team_size or 0) >= 5 then hints[#hints + 1] = "阵容已满，可合并到同名友军或先出售一名队员" end
        end
        hints[#hints + 1] = (offer and offer.frozen) and "点击解冻恢复下轮刷新" or "点击冻结可保留至下回合"
    elseif kind == "food" then
        local cost = offer and offer.cost or entry.cost or 3
        if ctx.team_size == 0 and not entry.auto_target and entry.id ~= "canned_food" then
            hints[#hints + 1] = (offer and offer.frozen) and "暂无友军可喂食，已冻结。" or "暂无友军可喂食，可先冻结。"
        elseif (ctx.gold or 0) < cost then
            hints[#hints + 1] = "金币不足，可先冻结保留至下回合"
        elseif entry.id == "canned_food" then
            hints[#hints + 1] = "再次点击立即生效：永久强化当前及未来在售宠物"
        elseif entry.auto_target then
            hints[#hints + 1] = (ctx.team_size or 0) > 0
                and ("再次点击立即生效：自动作用于" .. entry.auto_target)
                or "阵容为空，请先上阵至少一只动物再使用群体食物"
        elseif entry.id == "sleeping_pill" then
            hints[#hints + 1] = "点击友军使用，触发商店阵亡效果"
        else
            hints[#hints + 1] = "点击友军或拖拽喂食"
        end
        hints[#hints + 1] = (offer and offer.frozen) and "点击解冻恢复下轮刷新" or "点击冻结可保留至下回合"
    elseif kind == "team" then
        hints[#hints + 1] = ctx.has_same_ally and "拖拽至同名友军可合并升星，点击其他站位可换位"
            or "点击或拖拽至其他站位调整攻防顺序"
        hints[#hints + 1] = "点击下方出售按钮可返还金币"
    end
    return hints
end

function petpedia.sell_value(unit, catalog)
    local pet_by_id = (catalog or catalog_mod).pet_by_id
    local def = pet_by_id and pet_by_id[unit.id]
    local level = unit.level or 1
    local bonus_per_level = def and def.sell_gold_per_level or 0
    return level + (unit.cake_bonus or 0) + level * bonus_per_level
end

local PERK_PET_MAP = {ox = "melon", turtle = "melon", scorpion = "peanut", gorilla = "coconut"}
local PERK_FOOD_MAP = {
    meat_bone = true, cake = true, garlic = true, bread = true,
    chili = true, melon = true, mushroom = true, steak = true,
}
local WORM_FOODS = {"apple", "better_apple", "best_apple"}
local COW_FOODS = {"milk", "better_milk", "best_milk"}

local function make_perk_preview(perk_id, idx, name_prefix)
    local pe = petpedia.get(perk_id, "perk", idx)
    if not pe then return nil end
    return {
        kind = "perk",
        id = pe.id,
        art_id = pe.art_id or pe.id,
        art_kind = "perk",
        name = (name_prefix or "") .. (pe.name or pe.id),
        desc = normalize_stat_text(pe.summary or pe.desc_lv1 or ""),
        perk_id = pe.id,
    }
end

local function make_food_preview(food_id, count, idx)
    local fe = petpedia.get(food_id, "food", idx)
    if not fe then return nil end
    local cost_tag = (fe.cost ~= nil and tonumber(fe.cost) <= 0) and "（免费）" or ""
    return {
        kind = "food",
        id = fe.id,
        art_id = fe.art_id or fe.id,
        art_kind = "food",
        name = (fe.name or fe.id) .. cost_tag,
        desc = normalize_stat_text(fe.summary or fe.desc_lv1 or ""),
        count = count or 1,
    }
end

local function make_bee_preview()
    return {
        kind = "token",
        id = "bee",
        art_id = "bee",
        art_kind = "token",
        name = "蜜蜂",
        desc = "阵亡时召唤的 1/1 衍生物",
        attack = 1,
        health = 1,
        count = 1,
    }
end

-- Systematic structured preview builder for all 106 Turtle Pack entries (zero Chinese regex guessing).
function petpedia.build_preview(entry, level, live_atk, unit, index)
    if not entry then return nil end
    local idx = get_index(index)
    local lv = math.max(1, math.min(3, tonumber(level) or 1))
    local id = entry.id
    local ekind = entry.entry_kind or entry.kind

    -- Dynamic parrot copy takes priority when actively copying a squadmate
    if id == "parrot" and unit and unit.copied_id then
        local copied = petpedia.get(unit.copied_id, nil, idx)
        if copied then
            local cdesc = copied.desc and (copied.desc[lv] or copied.desc[1]) or copied.summary or ""
            return {
                kind = "pet",
                id = copied.id,
                art_id = copied.art_id or copied.id,
                art_kind = copied.art_kind or "pet",
                name = "已复制：" .. (copied.name or copied.id),
                desc = normalize_stat_text(petpedia.strip_leading_trigger(cdesc, copied.trigger_label)),
                attack = copied.attack,
                health = copied.health,
            }
        end
    end

    -- 1. All 7 summoning pets with exact level / live-stat formulas
    if id == "cricket" then
        return {
            kind = "token", id = "zombie_cricket", art_id = "zombie_cricket", art_kind = "token",
            name = "僵尸蟋蟀", desc = "阵亡原位召唤的衍生物",
            attack = lv, health = lv, count = 1,
        }
    elseif id == "rat" then
        return {
            kind = "token", id = "dirty_rat", art_id = "dirty_rat", art_kind = "token",
            name = "脏老鼠", desc = "在敌方最前方召唤的单位",
            attack = 1, health = 1, count = lv,
        }
    elseif id == "spider" then
        return {
            kind = "emblem", id = "random_t3_pet", art_id = nil, art_kind = nil,
            emblem_id = 100188,
            name = string.format("随机 ★3 宠物 (Lv%d)", lv),
            desc = "阵亡原位等权随机召唤",
            attack = 2 * lv, health = 2 * lv, count = 1,
        }
    elseif id == "sheep" then
        return {
            kind = "token", id = "ram", art_id = "ram", art_kind = "token",
            name = "公羊", desc = "阵亡原位召唤 2 只公羊",
            attack = 2 * lv, health = 2 * lv, count = 2,
        }
    elseif id == "deer" then
        return {
            kind = "token", id = "bus", art_id = "bus", art_kind = "token",
            name = "巴士", desc = "自带辣椒：后排溅射 5 伤",
            attack = 5 * lv, health = 3 * lv, perk_id = "chili", count = 1,
        }
    elseif id == "rooster" then
        local base_a = tonumber(live_atk) or tonumber(entry.attack) or 1
        return {
            kind = "token", id = "chick", art_id = "chick", art_kind = "token",
            name = "小鸡", desc = "继承公鸡一半攻击力的衍生物",
            attack = math.max(1, math.floor(base_a / 2)), health = 1, count = lv,
        }
    elseif id == "fly" then
        return {
            kind = "token", id = "zombie_fly", art_id = "zombie_fly", art_kind = "token",
            name = "僵尸苍蝇", desc = "友军阵亡原位召唤（限 3 次）",
            attack = 4 * lv, health = 4 * lv, count = 1,
        }
    end

    -- 2. All 3 derived-food generators
    if id == "pigeon" then
        return make_food_preview("bread_crumbs", lv, idx)
    elseif id == "worm" then
        return make_food_preview(WORM_FOODS[lv] or "apple", 1, idx)
    elseif id == "cow" then
        return make_food_preview(COW_FOODS[lv] or "milk", 2, idx)
    end

    -- 3. All 4 perk-granting pets
    if PERK_PET_MAP[id] then
        return make_perk_preview(PERK_PET_MAP[id], idx)
    end

    -- 4. All 9 perk-granting regular foods + Petpedia cross-links (honey perk -> bee, bus token -> chili)
    if id == "honey" and (ekind == "food" or ekind == "perk") then
        return make_bee_preview()
    elseif ekind == "food" and PERK_FOOD_MAP[id] then
        return make_perk_preview(id, idx)
    elseif id == "bus" and ekind == "token" then
        return make_perk_preview("chili", idx)
    end

    -- 5. Dynamic squad pet holding a perk (when pet has no own static preview)
    if unit and unit.perk then
        if unit.perk == "honey" then
            return make_bee_preview()
        end
        return make_perk_preview(unit.perk, idx, "装备：")
    end

    return nil
end

function petpedia.build_tooltip(ctx, catalog, art, index)
    if not ctx then return nil end
    local idx = get_index(index)
    local kind = ctx.kind
    local id = ctx.id or (ctx.unit and ctx.unit.id) or (ctx.offer and ctx.offer.id)
    if not id then return nil end
    local lookup_kind = (kind == "food" and "food") or (kind == "perk" and "perk")
        or (kind == "token" and "token") or (kind == "petpedia" and ctx.entry_kind) or nil
    local entry = petpedia.get(id, lookup_kind, idx) or petpedia.get(id, "token", idx) or petpedia.get(id, "pet", idx)
    if not entry then return nil end

    local unit, offer = ctx.unit, ctx.offer
    local level, xp = unit and unit.level or 1, unit and unit.xp or 0
    local xp_next, xp_text = xp_info(level, xp)
    local atk, hp = unit and unit.attack or entry.attack, unit and unit.health or entry.health
    if offer and (kind == "pet" or kind == "reward") then
        atk = math.min(50, (entry.attack or 1) + (ctx.shop_buff_atk or 0))
        hp = math.min(50, (entry.health or 1) + (ctx.shop_buff_hp or 0) + (offer.health_bonus or 0))
    end
    local perk_id = unit and unit.perk or entry.perk
    local perk_entry = perk_id and petpedia.get(perk_id, "perk", idx) or nil
    local copied_entry = unit and unit.copied_id and petpedia.get(unit.copied_id, nil, idx) or nil
    local tags = {}
    for _, t in ipairs(entry.tags) do tags[#tags + 1] = t end
    if offer and offer.frozen then tags[#tags + 1] = "已冻结" end
    if kind == "reward" then tags[#tags + 1] = "升级奖励" end

    local active_desc = entry.desc[level] or entry.desc[1] or ""
    local live_preview = (kind == "team" and unit) and compute_live_preview(entry.id, level, atk, ctx) or nil
    local trig_lim = (kind == "team" and unit) and petpedia.trigger_limit_for(entry.id, level) or nil
    local trig_used = (kind == "team" and unit) and (tonumber(unit.triggers_used) or 0) or nil
    local trig_rem = (trig_lim and trig_used) and math.max(0, trig_lim - trig_used) or nil
    local trig_exhausted = trig_rem ~= nil and trig_rem <= 0
    if live_preview then
        active_desc = active_desc .. "（" .. live_preview .. "）"
    end
    if trig_exhausted then
        active_desc = active_desc .. "（本回合触发次数已用完）"
    elseif trig_rem and trig_used and trig_used > 0 then
        active_desc = active_desc .. string.format("（本回合剩余 %d/%d 次）", trig_rem, trig_lim)
    end

    local preview = petpedia.build_preview(entry, level, atk, unit, idx)

    return {
        id = entry.id, kind = kind, entry_kind = entry.kind,
        art_id = entry.art_id, art_kind = entry.art_kind, art_layer_count = entry.art_layer_count,
        name = entry.name, en_name = entry.en_name, tier = entry.tier, tier_label = entry.tier_label,
        rare = entry.rare == true, generated = entry.generated == true,
        attack = atk, health = hp,
        base_atk = unit and unit.base_atk or atk, base_hp = unit and unit.base_hp or hp,
        temp_atk = unit and unit.temp_atk or 0, temp_hp = unit and unit.temp_hp or 0,
        level = level, xp = xp, xp_next = xp_next, xp_progress_text = xp_text,
        cost = offer and offer.cost or entry.cost,
        sell_value = unit and petpedia.sell_value(unit, catalog) or nil,
        frozen = offer and offer.frozen == true or false, trigger_label = entry.trigger_label,
        desc = entry.desc, desc_lv1 = entry.desc_lv1, desc_lv2 = entry.desc_lv2, desc_lv3 = entry.desc_lv3,
        active_desc = active_desc,
        live_preview = live_preview,
        preview = preview,
        triggers_used = trig_used, trigger_limit = trig_lim, triggers_remaining = trig_rem,
        trigger_exhausted = trig_exhausted,
        keyword_hint = entry.keyword_hint or (not idx.hints_ready and petpedia.keyword_hint_for(entry) or nil),
        perk = perk_entry and {id = perk_entry.id, name = perk_entry.name, en_name = perk_entry.en_name, desc = perk_entry.summary} or nil,
        copied = copied_entry and {id = copied_entry.id, name = copied_entry.name, en_name = copied_entry.en_name} or nil,
        tags = tags, hints = build_hints(kind, entry, ctx, offer, unit),
    }
end

return petpedia
