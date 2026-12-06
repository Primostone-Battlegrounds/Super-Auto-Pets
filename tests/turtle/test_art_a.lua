package.path = "src/?.lua;" .. package.path

local function load_required(module)
    local path = package.searchpath(module, package.path)
    assert(path, "missing " .. module)
    return require(module)
end

local palette = load_required("autopets.art_palette")
local art = load_required("autopets.art_turtle_t1_t3")

assert(palette.dot == palette.E and palette.block == palette.R)
assert(palette.circle == palette.C and palette.tri == palette.T)
assert(palette.star4 == palette.S4 and palette.star5 == palette.S5 and palette.ring == palette.Ring)
assert(palette.ink == 0x1E1512 and palette.highlight == 0xFFF9E8 and palette.warm == 0xFFE7C0)
assert(palette.sticker_rim == 0xFFFDF5 and palette.blush == 0xF596A8)
assert(table.concat(palette.E(-20, 21, 4, 2, "#12ABEF"), ",") == "106025,-20,21,4,2,18,171,239")
assert(table.concat(palette.R(20, -21, 4, 2, 0x12ABEF), ",") == "100001,20,-21,4,2,18,171,239")
assert(table.concat(palette.C(0, 0, 10, 8, 0x12ABEF, 15), ",") == "100002,0,0,10,8,18,171,239,15")
assert(table.concat(palette.T(0, 0, 8, 8, 0x12ABEF, -20, 200), ",") == "100003,0,0,8,8,18,171,239,-20,200")
assert(not pcall(palette.E, -21, 0, 3, 1, palette.ink), "accepted an out-of-bounds ellipse")
assert(not pcall(palette.R, 0, 0, 0, 1, palette.ink), "accepted an empty rectangle")
assert(not pcall(palette.E, 0.5, 0, 1, 1, palette.ink), "accepted fractional coordinates")
assert(not pcall(palette.R, 0, 0, 1, 1, "#1E151Z"), "accepted an invalid hex colour")
assert(not pcall(palette.E, 0, 0, 1, 1, 0x1000000), "accepted an overflowing RGB value")
assert(not pcall(palette.C, 0, 0, 4, 4, palette.ink, 400), "accepted out-of-range rotation")
assert(not pcall(palette.C, 0, 0, 4, 4, palette.ink, 0, 300), "accepted out-of-range alpha")
assert(not pcall(palette.portrait, {}), "accepted an empty portrait")

-- Main and accent swatches from ART_BIBLE.md, section 3, by tier.
local expected = {
    ant = {0xA84235, 0xF08452}, beaver = {0xAB633D, 0xF6D09B}, cricket = {0x4A9E49, 0xCEE46A},
    duck = {0xF4CB4E, 0xEB882E}, fish = {0x3D9DCF, 0x92E4ED}, horse = {0xB46A41, 0x623924},
    mosquito = {0x685881, 0xD6D0F7}, otter = {0x768D9E, 0xF2798F}, pig = {0xEF8CA6, 0xB44E76},
    pigeon = {0x7485A7, 0x48AC9B},

    crab = {0xDE6048, 0xFFAC69}, flamingo = {0xEE7D9F, 0xAC3E65}, hedgehog = {0x845444, 0xF3B580},
    kangaroo = {0xC27C43, 0xFFE0AD}, peacock = {0x247F9E, 0x71C76B}, rat = {0x807692, 0xED9EB4},
    snail = {0xCB7C42, 0x8ECD71}, spider = {0x735195, 0xD395E4}, swan = {0xFFF1DA, 0xEC8B45},
    worm = {0xEE8B78, 0xBC4A63},

    badger = {0x65758C, 0xFFF0D4}, camel = {0xC78B51, 0xF9C57F}, dodo = {0x739CBD, 0xE6C36A},
    dog = {0xC98250, 0xFFF0CD}, dolphin = {0x529DCA, 0xCAE9F4}, elephant = {0x8E9FBD, 0xF0A1B7},
    giraffe = {0xE7AE46, 0x985538}, ox = {0xD68B42, 0xF5C23B}, rabbit = {0xDEC5E7, 0xF397B4},
    sheep = {0xFFF1D6, 0x8991AB},

    bee = {0xF8C44A, 0x764724}, bus = {0xEDAD50, 0x81C5D4}, chick = {0xF7CE59, 0xD77A39},
    dirty_rat = {0x786C63, 0xD6AF77}, ram = {0xC6D0DE, 0xA3704F},
    zombie_cricket = {0x70964C, 0xE2CB86}, zombie_fly = {0x6E8D60, 0xCFDC96},
}

local function dense_size(list, label)
    assert(type(list) == "table", label .. " must be an array")
    local size, count = #list, 0
    for key in pairs(list) do
        assert(math.type(key) == "integer" and key >= 1 and key <= size, label .. " has an invalid key")
        count = count + 1
    end
    assert(count == size, label .. " has missing entries")
    return size
end

local geometry_signatures, rgb_signatures = {}, {}
local count = 0
for id, swatches in pairs(expected) do
    local layers = assert(art[id], id .. " missing portrait")
    local size = dense_size(layers, id)
    local is_v5 = layers.v5 == true or layers.canvas == 100
    local canvas = (type(layers.canvas) == "number" and layers.canvas > 0) and layers.canvas or 44
    local half = canvas * 0.5
    assert(size >= 10 and size <= (is_v5 and 44 or 40), id .. " layer count out of budget")
    local colours, geometry, rgb = {}, {}, {}
    local has_eye = false
    local min_luma, max_luma = 255, 0
    for i, layer in ipairs(layers) do
        local label = id .. " layer " .. i
        local nfields = dense_size(layer, label)
        if is_v5 then
            assert(nfields >= 8 and nfields <= 15, label .. " v5 must have 8 to 15 fields")
        else
            assert(nfields >= 8 and nfields <= 10, label .. " must have 8 to 10 fields")
            for _, value in ipairs(layer) do
                assert(math.type(value) == "integer", label .. " must use integers")
            end
        end
        local image, x, y, w, h, r, g, b = layer[1], layer[2], layer[3], layer[4], layer[5], layer[6], layer[7], layer[8]
        local rot, alpha = layer[9] or 0, layer[10] or 255
        local rx, ry = layer[14] or 0, layer[15] or 0
        assert(palette.valid_primitives[image], label .. " uses an unsupported image")
        assert(w > 0 and h > 0 and w <= canvas and h <= canvas and x >= -half and x <= half and y >= -half and y <= half,
            label .. " exceeds canvas or is empty")
        if not is_v5 then
            if rot == 0 then
                assert(2 * math.abs(x) + w <= 44 and 2 * math.abs(y) + h <= 44,
                    label .. " exceeds 44 x 44 or is empty")
            else
                local bw, bh = palette.rotated_bounds(image, w, h, rot)
                assert(2 * math.abs(x) + bw <= 45.0 and 2 * math.abs(y) + bh <= 45.0,
                    label .. " rotated layer exceeds 44 x 44 safe box")
            end
        end
        assert(rot >= -360 and rot <= 360 and rx >= -360 and rx <= 360 and ry >= -360 and ry <= 360
            and alpha >= 0 and alpha <= 255, label .. " invalid rot/alpha")
        for _, channel in ipairs({r, g, b}) do
            assert(channel >= 0 and channel <= 255, label .. " has a channel outside 0..255")
        end
        local luma = 0.299 * r + 0.587 * g + 0.114 * b
        if luma < min_luma then min_luma = luma end
        if luma > max_luma then max_luma = luma end
        colours[(math.floor(r) << 16) | (math.floor(g) << 8) | math.floor(b)] = true
        geometry[i] = string.format("%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f", image, x, y, w, h, rot, rx, ry)
        rgb[i] = table.concat(layer, ",")
        if not is_v5 then
            local glint = layers[i + 1]
            if (image == 106025 or image == 100002) and x > 0 and w >= 4 and w <= 8 and h >= 4 and h <= 8
                and r == 30 and g == 21 and b == 18 and type(glint) == "table" then
                local gimg, gx, gy, gw, gh, gr, gg, gb = table.unpack(glint)
                if (gimg == 106025 or gimg == 100002) and gr == 255 and gg == 249 and gb == 232
                    and gw >= 1 and gw <= 3 and gh >= 1 and gh <= 3
                    and math.abs(gx - x) <= 2 and math.abs(gy - y) <= 2 then
                    has_eye = true
                end
            end
        end
    end
    local distinct = 0
    for _ in pairs(colours) do distinct = distinct + 1 end
    assert(distinct >= 5, id .. " must use at least five RGB colours")
    if is_v5 then
        assert(min_luma <= 75, id .. " v5 portrait missing dark ink tone")
        assert(max_luma >= 180, id .. " v5 portrait missing bright highlight tone")
    else
        for _, hex in ipairs({swatches[1], swatches[2], 0x1E1512, 0xFFF9E8, 0xFFE7C0}) do
            assert(colours[hex], string.format("%s missing #%06X", id, hex))
        end
        assert(has_eye or id == "bus", id .. " missing the right-facing eye and glint")
    end

    local shape, painted = table.concat(geometry, "/"), table.concat(rgb, "/")
    assert(not geometry_signatures[shape], id .. " repeats the geometry of " .. tostring(geometry_signatures[shape]))
    assert(not rgb_signatures[painted], id .. " repeats the layers of " .. tostring(rgb_signatures[painted]))
    geometry_signatures[shape], rgb_signatures[painted] = id, id
    count = count + 1
end
for id in pairs(art) do
    assert(expected[id], "unexpected portrait " .. id)
end
assert(count == 37)
print(string.format("Turtle Art A tests passed (%d portraits)", count))
