local art = require("autopets.art_turtle")
local palette = require("autopets.art_palette")
local catalog = require("autopets.turtle.catalog")
local shop_rules = require("autopets.turtle.shop")
local petpedia = require("turtle_petpedia")
local common = require("turtle_ui_common")
local solo = require("turtle_ui_single_root")
local shop = require("turtle_ui_shop")
local shop_vm = require("turtle_shop_viewmodel")
local ui_battle = require("turtle_ui_battle")
local overlays = require("turtle_ui_overlays")

local subject = "OverlayChrome/ShopDetail"
local preview = "Stage/PageChrome/Tooltip/PreviewPortrait"
local grid = "Stage2/PetpediaFront/CodexGrid/"
local pool_path = "Stage/PortraitPool/"
local columns = {"lobby", "shop", "reward", "team", "tooltip", "tooltip_held", "shop_drag", "related", "codex_list", "codex_detail",
    "battle_player", "battle_enemy", "battle_tooltip", "battle_automatic", "tier_unlock", "settlement",
    "finale", "badge_shop", "badge_player",
    "badge_enemy", "badge_related", "badge_settlement", "badge_drag_restore"}
local fields = table.concat(columns, ",")
local entry_id = petpedia.compendiumEntryId

local function unit(entry, uid, perk)
    return {uid = uid, id = entry.id, slot = 1, art_id = entry.art_id, art_kind = entry.art_kind,
        attack = entry.attack, health = entry.health, level = 1, xp = 0, perk = perk}
end

local function changed_art(definition)
    local updated = {}
    for key, value in pairs(definition) do updated[key] = value end
    updated[1] = {table.unpack(definition[1])}
    updated[1][1] = definition[1][1] == 100001 and 100002 or 100001
    updated[1][6] = ((definition[1][6] or 255) + 137) % 256
    if updated.badge then updated.badge = updated.badge == 100002 and 100001 or 100002 end
    return updated
end

local function shop_summons(entries)
    local listeners = {}
    for _, def in ipairs(catalog.pets) do
        if def.trigger == "friend_faints" then listeners[#listeners + 1] = def.id end
    end
    local found = {}
    for _, entry in ipairs(entries) do
        local store = shop_rules.new(7, catalog)
        assert(store:summon_shop(entry.id, 1, {perk = "honey"}))
        for i, id in ipairs(listeners) do assert(store:summon_shop(id, i + 1)) end
        assert(store:add_food_offer("sleeping_pill"))
        assert(store:feed(#store.foods, 1))
        for _, actor in pairs(store.team) do
            if catalog.token_by_id[actor.id] then found[actor.id] = true end
        end
    end
    return found
end

local function count_widgets(node)
    local count = 1
    for _, child in ipairs(node:GetChildren()) do count = count + count_widgets(child) end
    return count
end

local function center_x(node)
    local x, scale = node.x, 1
    while node.parent do
        node = node.parent
        x = node.x + x * node.sx
        scale = scale * node.sx
    end
    return x, scale
end

local function exercise(new_context, json, label, negative)
    local context = new_context(7)
    local root = context.roots[1]
    local ui = solo.new(root, context.projection)
    local stage, geometry = ui.stage, context.projection.compendium
    common.refresh_overlay_stage(stage, ui.overlay)
    local pool = common.new_portrait_pool(stage, art)
    local index = petpedia.build_index(catalog, art)
    local comp = petpedia.buildCompendiumIndex(index.all)
    local rows, checked = {}, 0
    local original_widgets = count_widgets(root)
    local exemplar = assert(index.buckets.pets[1])
    local sections = {}
    for id in pairs(comp.sections) do sections[#sections + 1] = id end
    table.sort(sections, function(a, b) return (comp.sections[a].tier or math.huge) < (comp.sections[b].tier or math.huge) end)

    local function physical(view, role)
        return assert(context:rolePath(view, role), "missing role " .. view .. "/" .. role)
    end

    local function painted(view, role)
        return context:assertVisible(physical(view, role))
    end

    local function record(entry, surface, value)
        rows[entry_id(entry)][surface] = value
        checked = checked + 1
    end

    local function layers(entry)
        local definitions = assert(art.get(entry.id, entry.art_kind), "missing canonical definition " .. entry_id(entry))
        assert(#definitions > 0, "empty canonical definition " .. entry_id(entry))
        return definitions
    end

    local function assert_hidden(path)
        assert(not context:isVisible(path), "stale painted widget " .. path)
    end

    local function compare(entry, surface, path, start, x)
        local definitions = layers(entry)
        if definitions.detail and path == pool_path .. "Slot11" and context:find(path .. "/Layer47") then
            definitions = definitions.detail
        end
        local name = surface .. " " .. entry_id(entry)
        for i, layer in ipairs(definitions) do
            local location = path .. "/Layer" .. (start + i - 1)
            local node = context:find(location)
            assert(node and context:isVisible(location), name .. " invisible layer " .. i .. " at " .. location)
            assert(node.imageId == layer[1], ("%s image mismatch at %s: %s ~= %s"):format(name, location, node.imageId, layer[1]))
            local rgba = context.env.Color(layer[6] or 255, layer[7] or 255, layer[8] or 255, layer[10] or 255)
            assert(node.imageColor == rgba, name .. " tint mismatch at " .. location)
            assert(node.w > 0 and node.h > 0, name .. " empty layer " .. location)
            if x then
                local center, scale = center_x(node)
                local offset = (layer[2] or 0) * node.w * scale / layer[4]
                assert(math.abs(center - offset - x) < 1.1, name .. " layer moved to the wrong column")
            end
        end
        record(entry, surface, ("standard %dL"):format(#definitions))
        return start + #definitions
    end

    local function no_tail(path, first)
        local holder = assert(context:find(path))
        for i = first, #holder:GetChildren() do
            if holder:GetChild("Layer" .. i) then assert_hidden(path .. "/Layer" .. i) end
        end
    end

    local function standalone(entry, surface, path, x)
        no_tail(path, compare(entry, surface, path, 1, x))
    end

    local function tagged(entry, surface, tag, x)
        local key = pool.get_key(tag)
        assert(key, surface .. " " .. entry_id(entry) .. " missing bound portrait " .. tag)
        standalone(entry, surface, pool_path .. key, x)
    end

    local function badge(entry, surface, path)
        local expected = layers(entry).badge
        local node = context:assertVisible(path)
        assert(node.imageId == expected, surface .. " " .. entry_id(entry) .. " badge mismatch")
        record(entry, surface, "badge " .. node.imageId)
    end

    local function render(vm, draw)
        vm.mode = "arena"
        vm.hud = {round = 11, gold = 100, lives = 5, wins = 5}
        vm.settings = {screen_shake = false}
        ui.begin(vm, false)
        draw(vm)
        ui.finish()
        assert(pool.renderer.stats().capacity_errors == 0 and pool.stats().capacity_rejections == 0)
    end

    for _, entry in ipairs(index.all) do
        local id, definition = entry_id(entry), layers(entry)
        assert(not rows[id], "duplicate production entity " .. id)
        local row = {id = id, kind = entry.kind}
        for _, surface in ipairs(columns) do row[surface] = "N/A" end
        rows[id] = row
        for i, layer in ipairs(definition) do assert(palette.valid_primitives[layer[1]]
            and layer[4] > 0 and layer[5] > 0, id .. " invalid source layer " .. i) end
        if entry.kind == "perk" then assert(type(definition.badge) == "number" and definition.badge > 0, id .. " missing badge") end
    end

    local mascots = {}
    local place = pool.place
    pool.place = function(tag, id, kind, ...)
        if tag:match("^mascot_%d+$") then mascots[tag] = assert(index.by_key[kind .. ":" .. id]) end
        return place(tag, id, kind, ...)
    end
    render({screen = "lobby"}, function(vm) overlays.render_lobby(stage, pool, vm, 0) end)
    pool.place = place
    for i = 1, #common.COORDS.lobby_mascot_x do
        local tag = "mascot_" .. i
        tagged(assert(mascots[tag]), "lobby", tag)
    end

    local state = petpedia.newCompendiumState(comp)
    local function codex()
        local ped = petpedia.getSectionSlice(comp, state)
        render({screen = "petpedia", petpedia = ped}, function(vm)
            overlays.render_petpedia(stage, pool, vm, geometry)
        end)
        return ped
    end

    local function check_section(ped)
        local occupied, preview_index = {}, 1
        for i, entry in ipairs(ped.pets) do
            local tag = "codex_card:" .. entry_id(entry)
            local path = physical("petpedia", grid .. "CardHit" .. i)
            tagged(entry, "codex_list", tag, center_x(context:assertVisible(path)))
            occupied[pool.get_key(tag)] = true
        end
        for i, item in ipairs(ped.foods) do
            local entry = item.entry
            local x = center_x(painted("petpedia", grid .. "FoodHit" .. i))
            local tag = "codex_card:" .. entry_id(entry)
            if pool.get_key(tag) then
                tagged(entry, "codex_list", tag, x)
                occupied[pool.get_key(tag)] = true
            elseif i < 5 then
                preview_index = compare(entry, "codex_list", preview, preview_index, x)
            else
                standalone(entry, "codex_list", subject, x)
            end
        end
        no_tail(preview, preview_index)
        local tip = assert(context:find("Stage/PageChrome/Tooltip"))
        for _, child in ipairs(tip:GetChildren()) do
            if child.path ~= preview then assert_hidden(child.path) end
        end
        if #ped.foods < 5 then assert_hidden(subject) end
        for _, stat in ipairs({"AtkFace", "AtkVal", "HpFace", "HpVal"}) do assert_hidden(subject .. "/" .. stat) end
        local detail = "codex_detail:" .. ped.selectedEntryId
        tagged(ped.selectedEntry, "codex_detail", detail)
        occupied[pool.get_key(detail)] = true
        for i = 1, #common.SLOT_CAPS do
            local key = "Slot" .. i
            if not occupied[key] then assert_hidden(pool_path .. key) end
        end
    end

    for _, section in ipairs(sections) do
        assert(petpedia.selectSection(comp, state, section))
        local ped = codex()
        for page = 1, ped.foodTotalPages do
            if page > 1 then assert(petpedia.setFoodSubPage(comp, state, 1)); ped = codex() end
            local entries = {table.unpack(ped.pets)}
            for _, item in ipairs(ped.foods) do entries[#entries + 1] = item.entry end
            for _, entry in ipairs(entries) do
                assert(petpedia.selectEntry(comp, state, entry_id(entry)))
                local selection = codex()
                check_section(selection)
                for _, linked in ipairs(selection.linkedEntries or {}) do
                    assert(painted("petpedia", grid .. "DetailRelated").text:find(linked.name, 1, true))
                    record(linked, "codex_detail", "text link")
                end
                local food = selection.selectedFood
                if food and food.linkedPerk then
                    assert(painted("petpedia", grid .. "DetailSkills").text:find(food.linkedPerk.name, 1, true))
                    record(food.linkedPerk, "codex_detail", "text link")
                end
            end
        end
    end
    assert(petpedia.selectSection(comp, state, sections[1]))
    check_section(codex())

    local function inspect_related(tip)
        local item = tip and tip.preview
        if item and item.art_id then
            local entry = assert(index.by_key[item.art_kind .. ":" .. item.art_id])
            standalone(entry, "related", preview)
            if item.kind == "token" and item.perk_id then
                local perk = assert(index.by_key["perk:" .. item.perk_id])
                badge(perk, "badge_related", "Stage/PageChrome/Tooltip/PreviewPerkIcon")
            end
        else
            assert_hidden(preview)
        end
    end

    local function shop_view(bucket, entry, perk, level, held, copied_id, drag)
        local base = bucket == "team" and entry or exemplar
        local squad = unit(base, 1, perk)
        squad.level, squad.copied_id = level or 1, copied_id
        local snap = {round = 11, tier = 6, gold = 100, team = {squad}, pets = {}, foods = {}, rewards = {}}
        local shelf = ({pet = snap.pets, food = snap.foods, reward = snap.rewards})[bucket]
        if shelf then shelf[1] = {id = entry.id, cost = entry.cost or 3} end
        local target = {kind = bucket, index = 1}
        local hovered, pressed
        if held then pressed = target else hovered = target end
        local vm = shop_vm.build(snap, nil, catalog, art, index, hovered, pressed)
        render({screen = "shop", shop = vm}, function(model)
            shop.render(stage, pool, model, {show_fb = false})
            if drag then
                drag.tooltip_view = function() return vm end
                shop.render_drag_preview(stage, pool, model, drag, false)
            end
        end)
        return vm.tooltip, vm
    end

    local function battle_view(entry, perk, automatic)
        local friendly, enemy = unit(entry, 1, perk), unit(entry, 2, perk)
        render({screen = "battle", battle = {active = true,
            board = {player = {friendly}, enemy = {enemy}}, frame = {poses = {}, ghosts = {}}}}, function(vm)
            ui_battle.render(stage, pool, vm, index, 0, true)
            shop.render_battle_tooltip(stage, pool, enemy, 0, index, {enemy}, automatic)
        end)
        return enemy
    end

    local function settlement_view(entry, perk, finale)
        local lineup = {unit(entry, 1, perk)}
        render({screen = "settlement", settlement = {mode = "arena", outcome = "win", victory = finale,
            ended = finale, surviving_team = lineup, lineup_snapshot = lineup}}, function(vm)
            overlays.render_settlement(stage, pool, vm)
        end)
    end

    local function check_held(bucket, entry)
        local tip = shop_view(bucket, entry, nil, 1, true)
        standalone(entry, "tooltip_held", tip.preview and subject or preview)
        if tip.preview then inspect_related(tip) elseif bucket == "food" then assert_hidden(subject) end
    end

    local function check_drag(bucket, entry, perk)
        local coords = common.COORDS
        local y = bucket == "team" and coords.shop_team_y or coords.shop_shelf_y
        local xs = bucket == "pet" and coords.shop_offer_x or bucket == "food" and coords.shop_food_x or coords.shop_team_x
        local x = bucket == "reward" and coords.shop_reward_x or xs[1]
        local tag = bucket .. "_1"
        local drag = {kind = bucket, index = 1, tag = tag, base_x = x, base_y = y + 8, x = 24, y = 90}
        local tip, vm = shop_view(bucket, entry, perk and perk.id, 1, true, nil, drag)
        if bucket == "food" or tip.preview then tagged(entry, "shop_drag", tag)
        else standalone(entry, "shop_drag", subject) end
        if perk then
            local path = physical("shop", "Stage/TeamFront/Team1/PerkIcon")
            assert_hidden(path)
            render({screen = "shop", shop = vm}, function(model)
                shop.clear_drag_preview(stage, pool, model, {drag = drag, show_fb = false})
            end)
            badge(perk, "badge_drag_restore", path)
        end
    end

    local parrot = index.by_key["pet:parrot"]
    local shop_tokens = shop_summons(index.buckets.pets)
    for _, entry in ipairs(index.all) do
        local id, kind = entry_id(entry), entry.art_kind
        if kind == "pet" or kind == "food" then
            local bucket = kind == "pet" and "pet" or "food"
            local tip = shop_view(bucket, entry)
            tagged(entry, "shop", bucket .. "_1")
            standalone(entry, "tooltip", subject)
            inspect_related(tip)
            check_held(bucket, entry)
            check_drag(bucket, entry)
            if kind == "pet" and entry.kind == "pet" and entry.tier > 1 then
                tip = shop_view("reward", entry)
                tagged(entry, "reward", "reward_1")
                standalone(entry, "tooltip", subject)
                inspect_related(tip)
                check_held("reward", entry)
                check_drag("reward", entry)
            end
        end
        if kind == "pet" or kind == "token" and shop_tokens[entry.id] then
            local def = catalog.pet_by_id[entry.id] or catalog.token_by_id[entry.id]
            if parrot and entry ~= parrot and (def.fn or def.id == "tiger") then
                local tip = shop_view("team", parrot, nil, 1, false, entry.id)
                assert(tip.preview and tip.preview.art_id == entry.id, id .. " missing as parrot's copied ally preview")
                inspect_related(tip)
            end
            check_held("team", entry)
            check_drag("team", entry)
            for level = 1, 3 do
                local tip = shop_view("team", entry, nil, level)
                tagged(entry, "team", "team_1")
                standalone(entry, "tooltip", subject)
                inspect_related(tip)
            end
        end
        if kind == "pet" or kind == "token" then
            local enemy = battle_view(entry)
            tagged(entry, "battle_player", "bu_player_1")
            tagged(entry, "battle_enemy", "bu_enemy_2")
            standalone(entry, "battle_tooltip", subject)
            inspect_related(petpedia.build_tooltip({kind = "team", unit = enemy}, catalog, art, index))
            battle_view(entry, nil, true)
            standalone(entry, "battle_automatic", preview)
            settlement_view(entry, nil, false)
            tagged(entry, "settlement", "win_1")
            if kind == "pet" or shop_tokens[entry.id] then
                settlement_view(entry, nil, true)
                tagged(entry, "finale", "win_1")
            end
        end
        if kind == "perk" then
            local tip = shop_view("team", exemplar, entry.id)
            badge(entry, "badge_shop", physical("shop", "Stage/TeamFront/Team1/PerkIcon"))
            inspect_related(tip)
            check_drag("team", exemplar, entry)
            battle_view(exemplar, entry.id)
            badge(entry, "badge_player", physical("battle", "Stage/TeamFront/Team1/PerkIcon"))
            badge(entry, "badge_enemy", physical("battle", "Stage/OfferFront/Offer1/FreezeIcon"))
            settlement_view(exemplar, entry.id, true)
            badge(entry, "badge_settlement", physical("settlement", "Stage/TeamFront/Team1/PerkIcon"))
        end
        assert(rows[id].codex_detail ~= "N/A", id .. " absent from all compendium routes")
    end

    for _, id in ipairs(sections) do
        local tier = comp.sections[id].tier
        if tier and tier > 1 then
            render({screen = "shop"}, function(vm)
                overlays.render_tier_unlock(stage, pool, {tier = tier, round = 2 * tier - 1}, index, vm.settings, 0.3, true)
            end)
            for i, entry in ipairs(index.buckets["t" .. tier]) do
                tagged(entry, "tier_unlock", "unlock_" .. i)
            end
        end
    end

    -- Return from a tooltip-bearing shop frame into the most congested catalogue and back.
    local long_section = sections[#sections - 1]
    local last = assert(comp.sections[long_section].foods[1]).entry
    for _ = 1, 2 do
        local tip = shop_view("food", last)
        tagged(last, "shop", "food_1")
        standalone(last, "tooltip", subject)
        inspect_related(tip)
        shop_view("pet", exemplar)
        standalone(exemplar, "tooltip", subject)
        assert(petpedia.selectSection(comp, state, long_section))
        check_section(codex())
        shop_view("pet", exemplar)
        standalone(exemplar, "tooltip", subject)
        assert(petpedia.selectSection(comp, state, sections[1]))
        check_section(codex())
    end
    assert(count_widgets(root) == original_widgets, "physical widget population changed during reuse")

    if negative then
        -- Misdirect the actual catalogue consumer to a legacy asset on its first food tile.
        -- The production renderer still paints a native slot, so a resolver-only assertion would pass.
        local food = codex().foods[1].entry
        local saved = pool.place
        pool.place = function(tag, id, kind, x, y, opts)
            if tag == "codex_card:" .. entry_id(food) then
                opts.layers = {{111116, 0, 0, 44, 44}}
            end
            return saved(tag, id, kind, x, y, opts)
        end
        local ok, err = pcall(function() check_section(codex()) end)
        pool.place = saved
        assert(not ok and tostring(err):find("codex_list " .. entry_id(food) .. " image mismatch", 1, true),
            "negative consumer did not fail on the actual legacy binding: " .. tostring(err))
        print("SAP_ASSET_NEGATIVE=caught " .. tostring(err))
        check_section(codex())
    end

    common.refresh_overlay_stage(nil)
    print(("SAP_ASSET_RESULT=%s entities=%d bindings=%d failed=0 columns=%s"):format(label, #index.all, checked, fields))
    if json then print("SAP_ASSET_MATRIX=" .. json(rows)) end
    return index, rows
end

return function(new_context, json)
    local index, rows = exercise(new_context, json, "canonical", true)
    local visual_perk
    for _, entry in ipairs(index.buckets.perks) do
        if rows[entry_id(entry)].codex_list ~= "N/A" then visual_perk = entry; break end
    end
    local replacements = {
        assert(index.buckets.pets[1]), assert(index.buckets.foods_regular[1]),
        assert(visual_perk, "equipment replacement must cover both canonical portrait and badge"),
        assert(index.buckets.tokens[1]),
    }
    for _, entry in ipairs(replacements) do
        local by_kind = art[entry.art_kind]
        local original = assert(by_kind[entry.id])
        by_kind[entry.id] = changed_art(original)
        local ok, err = pcall(exercise, new_context, nil, "replace-" .. entry_id(entry), false)
        by_kind[entry.id] = original
        assert(ok, err)
    end
end
