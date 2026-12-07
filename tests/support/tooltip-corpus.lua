-- Enumerate real catalog data through the production view-model and render functions.
-- The caller measures the resulting local rectangles with the pinned simulator.
local petpedia = require("turtle_petpedia")
local shop = require("turtle_ui_shop")
local overlays = require("turtle_ui_overlays")
local layout = require("turtle_ui_shop_tooltip")
local coords = require("turtle_ui_common").COORDS

local function check_shelf_shapes(kind, lines, preview, pager)
    local body, related, stacked = layout.measure(lines, preview)
    local sources = kind == "reward" and {coords.shop_reward_x}
        or kind == "food" and coords.shop_food_x or coords.shop_offer_x
    for occupied = 0, 31 do
        local slots = {}
        for i = 1, 5 do slots[i] = {empty = occupied & (1 << (i - 1)) == 0} end
        for _, source in ipairs(sources) do
            local x, y, height, columns = layout.shelf_anchor(source, slots, stacked, body, related, pager)
            local hw = coords.shop_tooltip_solo.w * (columns and 1 or 0.5) + 3
            local left, right, bot, top = x - hw, x + hw, y - height / 2 - 3, y + height / 2 + 3
            assert(left >= -638 and right <= 638 and top <= 291 and bot >= -48)
            assert(left <= source + 50 and right >= source - 50)
            assert(right <= 235 or left >= 331 or top <= 83 or bot >= 155)
            assert(not pager or right <= 396 or left >= 512 or bot >= -15)
            for i, ally in ipairs(coords.shop_team_x) do
                assert(slots[i].empty or left >= ally + coords.shop_team_hit_w / 2
                    or right <= ally - coords.shop_team_hit_w / 2 or bot >= coords.shop_team_y + coords.shop_team_hit_h / 2)
            end
        end
    end
end

return function(app, stage, pool)
    local index = app.pet_index
    local card = stage:GetChild("ShopFront"):GetChild("Tooltip")
    local catalog = stage:GetChild("PetpediaFront")
    local function fields(scenario, parent, names)
        for _, name in ipairs(names) do
            local field = parent:GetChild(name)
            if field.visible and field.text ~= "" then
                assert(not field.text:find("[\t\r]"))
                io.write(scenario, "\t", name, "\t", field.w, "\t", field.h, "\t",
                    field.text:gsub("\n", "\\n"), "\n")
            end
        end
    end
    local function inspect(scenario, expected, priced)
        assert(card.visible and card:GetChild("Header").text == expected.name, scenario)
        assert(card:GetChild("TipCoinVal").visible == priced, scenario)
        assert(card:GetChild("PreviewName").visible == (expected.preview ~= nil), scenario)
        assert(card:GetChild("PreviewDesc").visible == (expected.preview ~= nil), scenario)
        if expected.preview then
            assert(card:GetChild("PreviewDesc").text == petpedia.normalize_stat_text(expected.preview.desc or ""), scenario)
        end
        assert(card:GetChild("Body").visible and card:GetChild("Body").text ~= "", scenario)
        fields(scenario, card, {"Header", "TipTierVal", "TipCoinVal", "Body", "PreviewName", "PreviewDesc"})
    end
    local function deal(entry, kind, unit, variant)
        local tip = petpedia.build_tooltip({id = entry.id, kind = kind, unit = unit,
            offer = not unit and {id = entry.id, cost = entry.cost} or nil,
            team_size = 5, has_same_ally = true, max_other_ally_hp = 50}, nil, nil, index)
        local key = table.concat({entry.id, tip.level, variant or "base"}, "/")
        local coach = entry.tier == 1 and tip.level == 1 and (not unit or not unit.perk or unit.perk == "honey")
        shop.refresh_tooltip(stage, nil, {shop = {hovered = {kind = kind, index = 1}, tooltip = tip},
            coach = {active = coach, can_skip = coach}})
        inspect(kind .. "/" .. key, tip, (unit and tip.sell_value or tip.cost) ~= nil)
        if not unit then
            local lines = {}
            for line in card:GetChild("Body").text:gmatch("[^\n]+") do lines[#lines + 1] = line end
            check_shelf_shapes(kind, lines, tip.preview, false)
            check_shelf_shapes(kind, lines, tip.preview, true)
            local slots = {{}, {}, {}, {}, {}}
            shop.refresh_tooltip(stage, nil, {shop = {hovered = {kind = kind, index = 1}, tooltip = tip, team_slots = slots},
                coach = {active = coach, can_skip = coach}})
            inspect(kind .. "/crowded/" .. key, tip, tip.cost ~= nil)
        end
        if kind == "team" and card.x == 485 then
            assert(card.y - card.h / 2 - 3 >= -18 and card.y + card.h / 2 + 3 <= (coach and 224 or 284),
                "shop card exceeds right bay: " .. key)
        end
        if unit then
            shop.render_battle_tooltip(stage, nil, unit, 0, index, {unit})
            inspect("battle/" .. key, tip, false)
        end
    end
    assert(#index.all == 106)
    for _, entry in ipairs(index.all) do
        local animal = entry.art_kind == "pet" or entry.art_kind == "token"
        if animal then
            for level = 1, 3 do
                local unit = {uid = 1, id = entry.id, level = level, attack = 50, health = 50}
                deal(entry, "team", unit)
                if petpedia.trigger_limit_for(entry.id, level) then
                    unit.triggers_used = 1
                    deal(entry, "team", unit, "used-once")
                    unit.triggers_used = petpedia.trigger_limit_for(entry.id, level)
                end
                for _, perk in ipairs(index.buckets.perks) do
                    unit.perk = perk.id
                    deal(entry, "team", unit, perk.id)
                end
                if entry.id == "parrot" then
                    unit.perk = nil
                    for _, other in ipairs(index.all) do
                        if other.art_kind == "pet" then
                            unit.copied_id = other.id
                            deal(entry, "team", unit, "copy-" .. other.id)
                        end
                    end
                end
            end
            if entry.art_kind == "pet" then
                deal(entry, "pet")
                deal(entry, "reward")
            end
        elseif entry.art_kind == "food" then
            deal(entry, "food")
        end
        local page = petpedia.list({tier_rows = true}, index)
        page.selected = petpedia.build_tooltip({id = entry.id, kind = "petpedia", entry_kind = entry.art_kind}, nil, nil, index)
        for level = 1, animal and 3 or 1 do
            page.level = level
            overlays.render_petpedia(stage, pool, {petpedia = page})
            local key = table.concat({"dex", entry.art_kind, entry.id, level}, "/")
            fields(key, catalog, {"DetailHeader", "DetailTierVal", "DetailCoinVal", "DetailStats", "DetailSkills"})
            if card.visible then fields(key, card, {"PreviewName", "PreviewDesc"}) end
        end
    end
end
