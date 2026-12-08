package.path = "src/?.lua;platform/?.lua;" .. package.path

local petpedia = require("turtle_petpedia")
local entries = petpedia.build_index().all
local index = petpedia.buildCompendiumIndex(entries)
local state = petpedia.newCompendiumState(index)

local seen, count = {}, 0
local function visit(entry)
    local id = petpedia.compendiumEntryId(entry)
    assert(index.byId[id] == entry and not seen[id], "missing or duplicate entry " .. id)
    seen[id], count = true, count + 1
end

local foodCounts = {2, 3, 3, 3, 4, 5}
local expectedLinks = {
    honey = "honey", meat_bone = "meat_bone", cake = "cake", garlic = "garlic",
    bread = "bread", chili = "chili", melon = "melon", mushroom = "mushroom", steak = "steak",
}
local perkSources = {peanut = {5, "scorpion"}, coconut = {6, "gorilla"}}
local generatedSources = {
    pigeon = {"bread_crumbs"},
    worm = {"better_apple", "best_apple"},
    cow = {"milk", "chocolate_milk", "better_milk", "better_chocolate_milk", "best_milk", "best_chocolate_milk"},
}
local shops, linked, generated, standalone = 0, 0, 0, 0

assert(state.activeSection == "tier_1" and state.foodSubPage == 1 and state.selectedEntryId == "pet:ant")
for tier, foodCount in ipairs(foodCounts) do
    assert(petpedia.selectSection(index, state, "tier_" .. tier))
    local slice = petpedia.getSectionSlice(index, state)
    assert(slice.sectionTier == tier and slice.unlockRound == 2 * tier - 1)
    assert(slice.foodSubPage == 1 and slice.foodTotalPages == 1)
    assert(#slice.pets == 10 and #slice.foods == foodCount)
    assert(slice.selectedEntry == slice.pets[1])
    for _, entry in ipairs(slice.pets) do
        assert(entry.kind == "pet" and entry.tier == tier and not entry.rare and not entry.token)
        assert(petpedia.selectEntry(index, state, petpedia.compendiumEntryId(entry)))
        visit(entry)
        local detail = petpedia.getSectionSlice(index, state)
        local expected = generatedSources[entry.id] or {}
        assert(detail.selectedEntry == entry and detail.selectedFood == nil)
        assert(#(detail.linkedEntries or {}) == #expected)
        for i, id in ipairs(expected) do
            local food = detail.linkedEntries[i]
            assert(food.id == id and food.kind == "food" and food.generated)
            visit(food)
            generated = generated + 1
        end
    end
    for _, item in ipairs(slice.foods) do
        local entry = item.entry
        assert(petpedia.selectEntry(index, state, petpedia.compendiumEntryId(entry)))
        visit(entry)
        local detail = petpedia.getSectionSlice(index, state)
        assert(detail.selectedEntry == entry and detail.selectedFood == item and detail.linkedEntries == nil)
        if entry.kind == "food" then
            shops = shops + 1
            assert(entry.tier == tier and not entry.generated)
            local perk = item.linkedPerk
            assert((perk and perk.id) == expectedLinks[entry.id])
            if perk then
                assert(perk.kind == "perk")
                visit(perk)
                linked = linked + 1
            end
        else
            assert(entry.kind == "perk" and not entry.cost and not item.linkedPerk)
            assert(perkSources[entry.id][1] == tier and item.sourcePet.id == perkSources[entry.id][2])
            standalone = standalone + 1
        end
    end
    assert(not petpedia.setFoodSubPage(index, state, 1))
end
assert(shops == 18 and linked == 9 and standalone == 2 and generated == 9)

assert(petpedia.selectSection(index, state, "special"))
local specials = petpedia.getSectionSlice(index, state)
assert(not specials.sectionTier and not specials.unlockRound and #specials.pets == 8 and #specials.foods == 0)
local tokens, rare = 0, 0
for _, entry in ipairs(specials.pets) do
    assert(petpedia.selectEntry(index, state, petpedia.compendiumEntryId(entry)))
    visit(entry)
    if entry.kind == "token" then
        tokens = tokens + 1
    else
        assert(entry.kind == "rare" and entry.id == "sloth")
        rare = rare + 1
    end
end
assert(tokens == 7 and rare == 1)
assert(not petpedia.selectSection(index, state, "tier_7") and state.activeSection == "special")
assert(not petpedia.selectEntry(index, state, "pet:ant"))
assert(not petpedia.setFoodSubPage(index, state, 1))
assert(count == 106 and count == #entries)

-- Add four shop foods to the two from tier one, and leave the authoring table untouched.
local expanded = {table.unpack(entries)}
for i = 1, 4 do
    expanded[#expanded + 1] = {id = "extra" .. i, art_kind = "food", kind = "food", tier = 1}
end
local pagedIndex = petpedia.buildCompendiumIndex(expanded)
local pagedState = petpedia.newCompendiumState(pagedIndex)
local pageOne = petpedia.getSectionSlice(pagedIndex, pagedState)
assert(pageOne.foodTotalPages == 2 and #pageOne.foods == 5 and #pageOne.pets == 10)
assert(not petpedia.selectEntry(pagedIndex, pagedState, "food:extra4"))
assert(petpedia.selectEntry(pagedIndex, pagedState, "food:honey"))
assert(petpedia.setFoodSubPage(pagedIndex, pagedState, 1))
local pageTwo = petpedia.getSectionSlice(pagedIndex, pagedState)
assert(pageTwo.pets == pageOne.pets and pageTwo.foodSubPage == 2 and #pageTwo.foods == 1)
assert(pagedState.selectedEntryId == "food:extra4")
assert(pageTwo.selectedEntry == pageTwo.foods[1].entry and pageTwo.selectedFood == pageTwo.foods[1])
assert(not petpedia.selectEntry(pagedIndex, pagedState, "food:honey"))
assert(not petpedia.setFoodSubPage(pagedIndex, pagedState, 99))
assert(petpedia.setFoodSubPage(pagedIndex, pagedState, -99))
assert(pagedState.foodSubPage == 1 and pagedState.selectedEntryId == "food:apple")
assert(petpedia.selectEntry(pagedIndex, pagedState, "pet:ant"))
assert(petpedia.setFoodSubPage(pagedIndex, pagedState, 1) and pagedState.selectedEntryId == "pet:ant")
assert(petpedia.selectSection(pagedIndex, pagedState, "tier_2"))
assert(pagedState.foodSubPage == 1 and pagedState.selectedEntryId == "pet:crab")

print("Compendium passed: 106 unique reachable entries; tiers 10 pets + 2/3/3/3/4/5 food slots; 8 specials; overflow selection")
