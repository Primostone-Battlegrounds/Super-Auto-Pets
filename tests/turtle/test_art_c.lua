package.path = "src/?.lua;" .. package.path

local expected = {
    food = {
        apple = {0xE45158, 0x75AA49}, honey = {0xECA842, 0xFFE390},
        cupcake = {0xD384B8, 0xEDB86E}, meat_bone = {0xC9644C, 0xFFF0C9},
        sleeping_pill = {0x9273B8, 0xFFEFDD}, cake = {0xE1849E, 0xFFD8A0},
        garlic = {0xF5E6CE, 0xA997BC}, salad_bowl = {0x68AC56, 0xE9A960},
        bread = {0xB9723D, 0xFFCF84}, canned_food = {0x5890BB, 0xEBAF57},
        pear = {0xAFC652, 0x728944}, chili = {0xE25446, 0x64A055},
        chocolate = {0x80523E, 0xDFA16D}, sushi = {0x4E725B, 0xF0A078},
        melon = {0x66AB61, 0xE9777C}, mushroom = {0xBC6958, 0xFFE0AA},
        pizza = {0xE59944, 0xCE5A43}, steak = {0xB65B57, 0xF6CAA0},
        better_apple = {0xDF7653, 0x91B44B}, best_apple = {0xEFB742, 0x789D46},
        bread_crumbs = {0xC78744, 0xF7CC80}, chocolate_milk = {0xBD855F, 0x684754},
        better_chocolate_milk = {0xAD765A, 0xE8B27C, 0x684754},
        best_chocolate_milk = {0x8A574E, 0xF3C088},
        milk = {0xF6EDDC, 0x5DADD9}, better_milk = {0xF6EDDC, 0x4F9EC9},
        best_milk = {0xFFF1D5, 0x4284BD},
    },
    perk = {
        honey = {0xFFCE65, 0xC38232}, meat_bone = {0xFFF0C9, 0xCD745B},
        garlic = {0xFFF0D1, 0xA799CE}, cake = {0xF69FC1, 0xFFC570},
        bread = {0xFFD18A, 0xB1744A}, chili = {0xFB755A, 0xFFE08A},
        melon = {0x75CA7B, 0xD9ED87}, mushroom = {0xF5AD87, 0xD97580},
        steak = {0xF48F69, 0xFFE1A5}, peanut = {0xFFE0A4, 0xBA814E},
        coconut = {0xC38A58, 0xFFF0CF},
    },
}
local palette_mod = require("autopets.art_palette")
local counts = {food = 27, perk = 11}
local limits = {food = 32, perk = 24}
local mins = {food = 8, perk = 5}

local found, art = pcall(require, "autopets.art_turtle_items")
assert(found, "Turtle item art failed to load: " .. tostring(art))
assert(type(art) == "table", "Turtle item art must return a table")

local function dense_length(array, label, perk)
    assert(type(array) == "table", label .. ": expected array")
    local length = #array
    local count = 0
    for key in pairs(array) do
        if not (perk and key == "badge") then
            assert(math.type(key) == "integer" and key >= 1 and key <= length,
                label .. ": unexpected array key " .. tostring(key))
            count = count + 1
        end
    end
    assert(count == length, label .. ": sparse array")
    return length
end

local signatures = {}
local function check_asset(layers, label, min_layers, max_layers, swatches, perk)
    if perk then assert(math.type(layers.badge) == "integer" and layers.badge > 0, label .. " badge missing") end
    local count = dense_length(layers, label, perk)
    assert(count >= min_layers and count <= max_layers, label .. ": invalid layer count " .. count)
    local colours, geometry = {}, {}
    local colour_count = 0
    for index, layer in ipairs(layers) do
        local where = label .. " layer " .. index
        local nfields = dense_length(layer, where)
        assert(nfields >= 8 and nfields <= 10, where .. ": expected 8 to 10 fields")
        for field, value in ipairs(layer) do
            assert(math.type(value) == "integer", where .. ": non-integer field " .. field)
        end
        local image, x, y, w, h, r, g, b, rot, alpha = table.unpack(layer)
        rot = rot or 0
        alpha = alpha or 255
        assert(palette_mod.valid_primitives[image], where .. ": unsupported primitive")
        assert(w > 0 and h > 0 and w <= 44 and h <= 44, where .. ": nonpositive or oversized dimensions")
        assert(rot >= -360 and rot <= 360 and alpha >= 0 and alpha <= 255, where .. ": invalid rot/alpha")
        if rot == 0 then
            assert(2 * math.abs(x) + w <= 44 and 2 * math.abs(y) + h <= 44,
                where .. ": outside the 44x44 canvas")
        else
            local bw, bh = palette_mod.rotated_bounds(image, w, h, rot)
            assert(2 * math.abs(x) + bw <= 45.0 and 2 * math.abs(y) + bh <= 45.0,
                where .. ": rotated layer outside the 44x44 safe canvas")
        end
        assert(r >= 0 and r <= 255 and g >= 0 and g <= 255 and b >= 0 and b <= 255,
            where .. ": RGB outside 0..255")
        local colour = (r << 16) | (g << 8) | b
        if not colours[colour] then
            colours[colour] = true
            colour_count = colour_count + 1
        end
        geometry[index] = string.format("%d,%d,%d,%d,%d,%d", image, x, y, w, h, rot)
    end
    assert(colour_count >= 5, label .. ": expected at least five colours")
    for _, colour in ipairs({0x1E1512, 0xFFF9E8, 0xFFE7C0, table.unpack(swatches)}) do
        assert(colours[colour], ("%s: missing colour #%06X"):format(label, colour))
    end

    -- Ignore paint so recolouring an existing stack cannot pass as a new shape.
    table.sort(geometry)
    local signature = table.concat(geometry, ";")
    assert(not signatures[signature], label .. ": same geometry as " .. (signatures[signature] or ""))
    signatures[signature] = label
end

for kind in pairs(art) do
    assert(expected[kind], "unexpected art category " .. tostring(kind))
end
for _, kind in ipairs({"food", "perk"}) do
    local assets = art[kind]
    assert(type(assets) == "table", "missing " .. kind .. " catalog")
    local count = 0
    for id in pairs(assets) do
        assert(expected[kind][id], "unexpected asset " .. kind .. "." .. tostring(id))
        count = count + 1
    end
    for id, swatches in pairs(expected[kind]) do
        check_asset(assets[id], kind .. "." .. id, mins[kind], limits[kind], swatches, kind == "perk")
    end
    assert(count == counts[kind], kind .. ": incorrect catalog size")
end

print("Turtle item art: 27 food + 11 perk definitions passed")
