-- Enumerate real catalog data through the production view-model and render functions.
-- The caller measures the resulting local rectangles with the pinned simulator.
local petpedia = require("turtle_petpedia")
local shop = require("turtle_ui_shop")
local overlays = require("turtle_ui_overlays")
local layout = require("turtle_ui_shop_tooltip")
local coords = require("turtle_ui_common").COORDS
local toast = coords.shop_toast
local toast_half_w = toast.split_width / 2 + toast.rim_inset + 7
local toast_top = toast.y + toast.inner_height / 2 + toast.rim_inset + toast.max_lift

local function check_shop_shapes(stage, kind, tip)
    local body, related, stacked = layout.measure(layout.text(tip, tip.preview ~= nil), tip.preview)
    local xs = kind == "team" and coords.shop_team_x or kind == "food" and coords.shop_food_x
        or kind == "reward" and {coords.shop_reward_x} or coords.shop_offer_x
    local hud = stage:GetChild("TopHud")
    local hud_bottom = hud.y - hud.h / 2
    for index, source in ipairs(xs) do
        for _, mode in ipairs({"near", "dock"}) do
            local x, y, height, columns, _, main_x = layout.anchor(stage, {kind = kind, index = index},
                mode, 0, stacked, body, related, tip.preview ~= nil)
            local label = ("%s/%s/%s/%d"):format(tip.name, kind, mode, index)
            assert(x, "no room for " .. label)
            local hw = coords.shop_tooltip_solo.w * (columns and 1 or 0.5) + 3
            local left, right, bot, top = x - hw, x + hw, y - height / 2 - 3, y + height / 2 + 3
            assert(left >= -632 and right <= 632 and top <= hud_bottom and bot >= -253, label)
            if left < toast_half_w and right > -toast_half_w then assert(bot > toast_top, label .. " overlaps shop toast") end
            if mode == "dock" then
                assert(left > coords.shop_team_x[1] + coords.shop_team_hit_w / 2, label)
            else
                local side_dock = kind == "team" and left > coords.shop_team_x[1] + coords.shop_team_hit_w / 2
                assert(x + main_x == source or side_dock, label)
                if kind ~= "team" then
                    assert(bot == coords.shop_shelf_y + coords.shop_offer_hit_h / 2 + 4, label)
                end
            end
        end
    end
end

return function(app, stage, pool)
    local function set_geometry(node, x, y, w, h)
        if not node then return end
        node:SetAnchoredPosition(x, y)
        node:SetSizeDelta(w, h)
        node.GetAnchoredPosition = function(self) return self.x, self.y end
        node.GetSizeDelta = function(self) return self.w, self.h end
    end
    set_geometry(stage:GetChild("TopHud"), 0, 322, 1280, 56)
    for i = 1, 5 do
        set_geometry(stage:GetChild("TeamFront"):GetChild("Team" .. i):GetChild("LvPill"), 0, 62, 104, 40)
    end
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
            local raw = petpedia.normalize_stat_text(expected.preview.desc or "")
            assert(card:GetChild("PreviewDesc").text:gsub("%s+", "") == raw:gsub("%s+", ""), scenario)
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
        local coach_state = {active = coach, can_skip = coach}
        check_shop_shapes(stage, kind, tip)
        for _, mode in ipairs({"near", "dock"}) do
            shop.refresh_tooltip(stage, nil, {shop = {
                tooltip_target = {kind = kind, index = 1}, tooltip_mode = mode, tooltip = tip,
            }, coach = coach_state})
            inspect(kind .. "/" .. mode .. "/" .. key, tip, (unit and tip.sell_value or tip.cost) ~= nil)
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
