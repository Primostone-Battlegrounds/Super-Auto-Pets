package.path = "src/?.lua;" .. package.path

local tiers = {
    {"bison", "blowfish", "deer", "hippo", "parrot", "penguin", "skunk", "squirrel", "turtle", "whale"},
    {"armadillo", "cow", "crocodile", "monkey", "rhino", "rooster", "scorpion", "seal", "shark", "turkey"},
    {"boar", "cat", "dragon", "fly", "gorilla", "leopard", "mammoth", "snake", "tiger", "wolverine"},
    {"sloth"},
}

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
        assert(size >= 10 and size <= 16, id .. " must have 10 to 16 layers")
        local colours, serialized = {}, {}
        for index, layer in ipairs(layers) do
            local label = id .. " layer " .. index
            assert(dense_size(layer, label) == 8, label .. " must have eight fields")
            for _, value in ipairs(layer) do
                assert(math.type(value) == "integer", label .. " contains a non-integer field")
            end

            local image, x, y, w, h, r, g, b = table.unpack(layer)
            assert(image == 100001 or image == 106025, label .. " uses an unsupported image")
            assert(w > 0 and h > 0, label .. " has an empty shape")
            assert(x >= -22 and x <= 22 and y >= -22 and y <= 22
                and w <= 44 and h <= 44
                and 2 * math.abs(x) + w <= 44 and 2 * math.abs(y) + h <= 44,
                label .. " exceeds the 44x44 canvas")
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
