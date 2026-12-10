package.path = "src/?.lua;platform/?.lua;" .. package.path

local expected = {
    pet_regular = {
        -- T1
        "ant", "beaver", "cricket", "duck", "fish",
        "horse", "mosquito", "otter", "pig", "pigeon",
        -- T2
        "crab", "flamingo", "hedgehog", "kangaroo", "peacock",
        "rat", "snail", "spider", "swan", "worm",
        -- T3
        "badger", "camel", "dodo", "dog", "dolphin",
        "elephant", "giraffe", "ox", "rabbit", "sheep",
        -- T4
        "bison", "blowfish", "deer", "hippo", "parrot",
        "penguin", "skunk", "squirrel", "turtle", "whale",
        -- T5
        "armadillo", "cow", "crocodile", "monkey", "rhino",
        "rooster", "scorpion", "seal", "shark", "turkey",
        -- T6
        "boar", "cat", "dragon", "fly", "gorilla",
        "leopard", "mammoth", "snake", "tiger", "wolverine",
    },
    pet_rare = {"sloth"},
    token = {"bee", "bus", "chick", "dirty_rat", "ram", "zombie_cricket", "zombie_fly"},
    food_regular = {
        "apple", "honey", "cupcake", "meat_bone", "sleeping_pill",
        "cake", "garlic", "salad_bowl", "bread", "canned_food",
        "pear", "chili", "chocolate", "sushi", "melon",
        "mushroom", "pizza", "steak",
    },
    food_generated = {
        "bread_crumbs", "better_apple", "best_apple",
        "milk", "better_milk", "best_milk",
        "chocolate_milk", "better_chocolate_milk", "best_chocolate_milk",
    },
    perk = {
        "honey", "meat_bone", "cake", "garlic", "bread",
        "chili", "melon", "mushroom", "steak", "peanut", "coconut",
    },
}

local loaded, art_turtle = pcall(require, "autopets.art_turtle")
assert(loaded, "missing autopets.art_turtle: " .. tostring(art_turtle))
assert(type(art_turtle) == "table", "art_turtle must return a table")

local function to_set(...)
    local set, count = {}, 0
    for i = 1, select("#", ...) do
        for _, id in ipairs(select(i, ...)) do
            assert(not set[id], "duplicate expected id: " .. id)
            set[id] = true
            count = count + 1
        end
    end
    return set, count
end

local function dense_size(list, label, perk)
    assert(type(list) == "table", label .. " must be a table")
    local size, count = #list, 0
    for key in pairs(list) do
        if not (perk and key == "badge") then
            assert(math.type(key) == "integer" and key >= 1 and key <= size,
                label .. " has non-dense key " .. tostring(key))
            count = count + 1
        end
    end
    assert(count == size, label .. " has holes")
    return size
end

-- 1. Verify counts() contract
local counts = art_turtle.counts()
assert(type(counts) == "table", "counts() must return a table")
local expected_counts = {
    pet = 60, rare = 1, token = 7, food = 18, generated_food = 9, perk = 11, total = 106,
}
for k, v in pairs(expected_counts) do
    assert(counts[k] == v, string.format("counts.%s expected %d, got %s", k, v, tostring(counts[k])))
end
for k in pairs(counts) do
    assert(expected_counts[k] ~= nil, "unexpected counts key: " .. tostring(k))
end

local palette = require("autopets.art_palette")

-- 2. Verify all 106 IDs across the 4 catalogs, layer budgets, bounds, primitives, colours & uniqueness
local categories = {
    {name = "pet", min_layers = 10, max_layers = 44, ids = {to_set(expected.pet_regular, expected.pet_rare)}},
    {name = "token", min_layers = 10, max_layers = 44, ids = {to_set(expected.token)}},
    {name = "food", min_layers = 8, max_layers = 36, ids = {to_set(expected.food_regular, expected.food_generated)}},
    {name = "perk", min_layers = 5, max_layers = 24, ids = {to_set(expected.perk)}},
}

local global_geometry, global_layers = {}, {}
local total_checked = 0

for _, cat in ipairs(categories) do
    local catalog = assert(art_turtle[cat.name], "missing category " .. cat.name)
    local id_set, expected_n = cat.ids[1], cat.ids[2]
    local actual_n = 0
    for id in pairs(catalog) do
        assert(id_set[id], "unexpected id in " .. cat.name .. ": " .. tostring(id))
        actual_n = actual_n + 1
    end
    assert(actual_n == expected_n,
        string.format("%s count mismatch: expected %d, got %d", cat.name, expected_n, actual_n))

    for id in pairs(id_set) do
        local label = cat.name .. "." .. id
        local layers = assert(catalog[id], label .. " missing")
        assert(art_turtle.get(id, cat.name) == layers, label .. " get(id, kind) mismatch")

        local perk = cat.name == "perk"
        if perk then assert(math.type(layers.badge) == "integer" and layers.badge > 0, label .. " badge missing") end
        local size = dense_size(layers, label, perk)
        assert(size >= cat.min_layers and size <= cat.max_layers,
            string.format("%s layer count %d outside %d..%d", label, size, cat.min_layers, cat.max_layers))

        local is_v5 = layers.v5 == true or layers.canvas == 100
        local canvas = (type(layers.canvas) == "number" and layers.canvas > 0) and layers.canvas or 44
        local half = canvas * 0.5
        if not is_v5 then
            local v4_max = (cat.name == "food") and 32 or (cat.name == "perk" and 24 or 40)
            assert(size <= v4_max, string.format("%s v4 layer count %d > %d", label, size, v4_max))
        end

        local colours, geometry, painted = {}, {}, {}
        local min_luma, max_luma = 255, 0
        for i, layer in ipairs(layers) do
            local where = label .. "[" .. i .. "]"
            local nfields = dense_size(layer, where)
            if is_v5 then
                assert(nfields >= 8 and nfields <= 15, where .. " v5 layer must have 8 to 15 fields")
            else
                assert(nfields >= 8 and nfields <= 10, where .. " must have 8 to 10 integers")
                for _, value in ipairs(layer) do
                    assert(math.type(value) == "integer", where .. " must contain integers only")
                end
            end
            local image, x, y, w, h, r, g, b = layer[1], layer[2], layer[3], layer[4], layer[5], layer[6], layer[7], layer[8]
            local rot = layer[9] or 0
            local alpha = layer[10] or 255
            local sx, sy = layer[11] or 1, layer[12] or 1
            local itype = layer[13]
            local rx, ry = layer[14] or 0, layer[15] or 0
            assert(palette.valid_primitives[image], where .. " unsupported primitive " .. tostring(image))
            assert(type(x) == "number" and type(y) == "number" and type(w) == "number" and type(h) == "number",
                where .. " geometry must be numeric")
            assert(w > 0 and h > 0, where .. " non-positive dimensions")
            assert(rot >= -360 and rot <= 360 and rx >= -360 and rx <= 360 and ry >= -360 and ry <= 360,
                where .. " rotation outside -360..360")
            assert(alpha >= 0 and alpha <= 255, where .. " alpha outside 0..255")
            assert(sx ~= 0 and sy ~= 0, where .. " zero scale")
            if itype ~= nil then
                assert(itype == "" or itype == "basic" or itype == "stretch", where .. " invalid image_type")
            end
            assert(x >= -half and x <= half and y >= -half and y <= half and w <= canvas and h <= canvas,
                where .. " exceeds canvas bounds")
            if not is_v5 then
                if rot == 0 then
                    assert(2 * math.abs(x) + w <= 44 and 2 * math.abs(y) + h <= 44,
                        where .. " exceeds 44x44 bounds")
                else
                    local bw, bh = palette.rotated_bounds(image, w, h, rot)
                    assert(2 * math.abs(x) + bw <= 45.0 and 2 * math.abs(y) + bh <= 45.0,
                        where .. " rotated layer exceeds 44x44 safe bounds")
                end
            end
            assert(r >= 0 and r <= 255 and g >= 0 and g <= 255 and b >= 0 and b <= 255,
                where .. " invalid RGB channel")
            local luma = 0.299 * r + 0.587 * g + 0.114 * b
            if luma < min_luma then min_luma = luma end
            if luma > max_luma then max_luma = luma end
            colours[(math.floor(r) << 16) | (math.floor(g) << 8) | math.floor(b)] = true
            geometry[i] = string.format("%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f", image, x, y, w, h, rot, rx, ry)
            painted[i] = table.concat(layer, ",")
        end

        local colour_count = 0
        for _ in pairs(colours) do colour_count = colour_count + 1 end
        assert(colour_count >= 5, label .. " must use at least 5 distinct colours")
        if is_v5 then
            assert(min_luma <= 75, label .. " v5 portrait missing dark outline tone")
            assert(max_luma >= 180, label .. " v5 portrait missing bright highlight tone")
        else
            assert(colours[0x1E1512], label .. " missing outline colour #1E1512")
            assert(colours[0xFFF9E8], label .. " missing highlight colour #FFF9E8")
        end

        local geom_sig = table.concat(geometry, "/")
        local paint_sig = table.concat(painted, "/")
        assert(not global_geometry[geom_sig],
            label .. " duplicates geometry of " .. tostring(global_geometry[geom_sig]))
        assert(not global_layers[paint_sig],
            label .. " duplicates layers of " .. tostring(global_layers[paint_sig]))
        global_geometry[geom_sig] = label
        global_layers[paint_sig] = label
        total_checked = total_checked + 1
    end
end
assert(total_checked == 106, "expected 106 total assets, got " .. total_checked)

-- 3. Verify get(id, kind) fallback priority: pet -> token -> food -> perk
assert(art_turtle.get("ant") == art_turtle.pet.ant)
assert(art_turtle.get("sloth") == art_turtle.pet.sloth)
assert(art_turtle.get("bee") == art_turtle.token.bee)
assert(art_turtle.get("apple") == art_turtle.food.apple)
assert(art_turtle.get("peanut") == art_turtle.perk.peanut)
assert(art_turtle.get("coconut") == art_turtle.perk.coconut)

-- Shared food/perk IDs resolve to food by default and perk when kind == "perk"
local shared_item_ids = {"honey", "meat_bone", "cake", "garlic", "bread", "chili", "melon", "mushroom", "steak"}
for _, id in ipairs(shared_item_ids) do
    assert(art_turtle.get(id) == art_turtle.food[id], id .. " default lookup should prefer food")
    assert(art_turtle.get(id, "food") == art_turtle.food[id], id .. " food lookup failed")
    assert(art_turtle.get(id, "perk") == art_turtle.perk[id], id .. " perk lookup failed")
    assert(art_turtle.food[id] ~= art_turtle.perk[id], id .. " food and perk must be distinct tables")
end

-- Negative lookups
assert(art_turtle.get(nil) == nil)
assert(art_turtle.get("missing_pet_xyz") == nil)
assert(art_turtle.get("sloth", "token") == nil)
assert(art_turtle.get("bee", "pet") == nil)
assert(art_turtle.get("peanut", "food") == nil)
assert(art_turtle.get("ant", "unknown_kind") == nil)

-- 4. Verify platform/native_portrait.lua backward compatibility + Turtle fallback + kind support
local legacy_art = require("autopets.art")
local saved_enum, saved_color, saved_layers = _G.Enum, _G.Color, _G.portrait_layers
_G.Enum = {ImageSource = {StaticReference = 1}, ImageType = {Stretch = 2}}
_G.Color = function(r, g, b, a) return {r, g, b, a} end
_G.portrait_layers = 45

local ok_np, err_np = pcall(function()
    local bind_portrait = require("native_portrait")
    local nodes, set_image_calls = {}, 0
    local function control(path)
        local node = nodes[path]
        if not node then
            node = {active = false, visible = false}
            function node:SetActive(v) self.active = v end
            function node:SetVisible(v) self.visible = v end
            function node:SetImage(_, img) self.image = img; set_image_calls = set_image_calls + 1 end
            function node:SetAnchoredPosition(x, y) self.x, self.y = x, y end
            function node:SetSizeDelta(w, h) self.w, self.h = w, h end
            nodes[path] = node
        end
        return node
    end

    local draw = bind_portrait(control, 1.5)

    -- 4a. Legacy art.lua still resolves identically (and mirrors X)
    draw("Slot1/Portrait", "reed_turtle", false)
    local expected_legacy = legacy_art.reed_turtle
    assert(nodes["Slot1/Portrait/Layer1"].visible and nodes["Slot1/Portrait/Layer1"].active)
    assert(nodes["Slot1/Portrait/Layer1"].x == expected_legacy[1][2] * 1.5)
    assert(not nodes["Slot1/Portrait/Layer" .. (#expected_legacy + 1)].visible)
    local after_first = set_image_calls
    -- Caching skips redundant redraw
    draw("Slot1/Portrait", "reed_turtle", false)
    assert(set_image_calls == after_first, "redundant redraw was not cached")
    -- Mirrored flips X
    draw("Slot1/Portrait", "reed_turtle", true)
    assert(nodes["Slot1/Portrait/Layer1"].x == -expected_legacy[1][2] * 1.5)

    -- 4b. Fallback to art_turtle when id is absent from legacy art.lua
    draw("Slot2/Portrait", "turtle", false)
    assert(nodes["Slot2/Portrait/Layer1"].image == art_turtle.pet.turtle[1][1])
    assert(nodes["Slot2/Portrait/Layer1"].x == art_turtle.pet.turtle[1][2] * 1.5)
    assert(not nodes["Slot2/Portrait/Layer" .. (#art_turtle.pet.turtle + 1)].visible)

    draw("Slot2/Portrait", "bus", true)
    assert(nodes["Slot2/Portrait/Layer1"].x == -art_turtle.token.bus[1][2] * 1.5)

    -- 4c. Explicit kind disambiguates overlapping food vs perk IDs and busts cache
    draw("Slot3/Portrait", "honey", false, "food")
    assert(nodes["Slot3/Portrait/Layer1"].image == art_turtle.food.honey[1][1])
    assert(nodes["Slot3/Portrait/Layer1"].w == art_turtle.food.honey[1][4] * 1.5)
    local before_perk = set_image_calls
    draw("Slot3/Portrait", "honey", false, "perk")
    assert(set_image_calls > before_perk, "kind change must invalidate portrait cache")
    assert(nodes["Slot3/Portrait/Layer1"].image == art_turtle.perk.honey[1][1])
    assert(nodes["Slot3/Portrait/Layer1"].w == art_turtle.perk.honey[1][4] * 1.5)
    assert(not nodes["Slot3/Portrait/Layer" .. (#art_turtle.perk.honey + 1)].visible)

    -- 4d. Clearing hides all 45 layers
    draw("Slot3/Portrait", nil)
    for i = 1, 45 do
        assert(not nodes["Slot3/Portrait/Layer" .. i].visible and not nodes["Slot3/Portrait/Layer" .. i].active)
    end
end)

_G.Enum, _G.Color, _G.portrait_layers = saved_enum, saved_color, saved_layers
assert(ok_np, "native_portrait compatibility test failed: " .. tostring(err_np))

print(string.format("Turtle 106-asset art index tests passed (%d total: %d+%d pets, %d tokens, %d+%d foods, %d perks)",
    counts.total, counts.pet, counts.rare, counts.token, counts.food, counts.generated_food, counts.perk))
