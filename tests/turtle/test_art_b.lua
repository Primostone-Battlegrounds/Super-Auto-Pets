package.path = "src/?.lua;" .. package.path

local tiers = {
    {"bison", "blowfish", "deer", "hippo", "parrot", "penguin", "skunk", "squirrel", "turtle", "whale"},
    {"armadillo", "cow", "crocodile", "monkey", "rhino", "rooster", "scorpion", "seal", "shark", "turkey"},
    {"boar", "cat", "dragon", "fly", "gorilla", "leopard", "mammoth", "snake", "tiger", "wolverine"},
    {"sloth"},
}

local palette = require("autopets.art_palette")
local loaded, art = pcall(require, "autopets.art_turtle_t4_t6")
assert(loaded, "M4-Art-B requires the portrait module: " .. tostring(art))
assert(type(art) == "table", "expected a table keyed by pet ID")

local function dense_size(list, label)
    assert(type(list) == "table", label .. " must be an array")
    local size, count = #list, 0
    for key in pairs(list) do
        assert(math.type(key) == "integer" and key >= 1 and key <= size, label .. " has an invalid index")
        count = count + 1
    end
    assert(count == size, label .. " contains a hole")
    return size
end

local expected, signatures = {}, {}
local count = 0
for _, tier in ipairs(tiers) do
    for _, id in ipairs(tier) do
        assert(not expected[id], id .. " is listed twice")
        expected[id] = true
        count = count + 1

        local layers = assert(art[id], id .. " is missing")
        local size = dense_size(layers, id)
        assert(size >= 10 and size <= 40, id .. " must have 10 to 40 layers")
        local colours, serialized = {}, {}
        for index, layer in ipairs(layers) do
            local label = id .. " layer " .. index
            local nfields = dense_size(layer, label)
            assert(nfields >= 8 and nfields <= 10, label .. " must have 8 to 10 fields")
            for _, value in ipairs(layer) do
                assert(math.type(value) == "integer", label .. " contains a non-integer field")
            end

            local image, x, y, w, h, r, g, b, rot, alpha = table.unpack(layer)
            rot = rot or 0
            alpha = alpha or 255
            assert(palette.valid_primitives[image], label .. " uses an unsupported image")
            assert(w > 0 and h > 0, label .. " has an empty shape")
            assert(rot >= -360 and rot <= 360 and alpha >= 0 and alpha <= 255, label .. " invalid rot/alpha")
            assert(x >= -22 and x <= 22 and y >= -22 and y <= 22 and w <= 44 and h <= 44,
                label .. " exceeds the 44x44 canvas")
            if rot == 0 then
                assert(2 * math.abs(x) + w <= 44 and 2 * math.abs(y) + h <= 44,
                    label .. " exceeds the 44x44 canvas")
            else
                local bw, bh = palette.rotated_bounds(image, w, h, rot)
                assert(2 * math.abs(x) + bw <= 45.0 and 2 * math.abs(y) + bh <= 45.0,
                    label .. " rotated layer exceeds the 44x44 safe canvas")
            end
            for _, channel in ipairs({r, g, b}) do
                assert(channel >= 0 and channel <= 255, label .. " has an invalid RGB channel")
            end
            colours[(r << 16) | (g << 8) | b] = true
            serialized[index] = table.concat(layer, ",")
        end

        local colour_count = 0
        for _ in pairs(colours) do
            colour_count = colour_count + 1
        end
        assert(colour_count >= 5, id .. " must use at least five colours")
        assert(colours[0x1e1512], id .. " is missing the outline colour")
        assert(colours[0xfff9e8], id .. " is missing the eye highlight colour")

        local signature = table.concat(serialized, "/")
        assert(not signatures[signature], id .. " duplicates the layer sequence of " .. tostring(signatures[signature]))
        signatures[signature] = id
    end
end
for id in pairs(art) do
    assert(expected[id], "unexpected portrait: " .. tostring(id))
end
assert(count == 31, "expected 31 portraits")

print(string.format("M4-Art-B art tests passed (%d portraits)", count))
