-- Native portrait layers share the 44 px canvas and Y-up coordinates of art.lua.
-- Extended v4 format (100% backward compatible with v3 8-element arrays):
--   {image, x, y, w, h, r, g, b [, rot [, alpha]]}
-- Primitives: 100001 (rect), 100002 (circle/ellipse), 100003 (triangle),
--             100004 (4-star), 100005 (5-star), 100006 (ring), 106025 (dot).
local palette = {
    ink = 0x1E1512,
    highlight = 0xFFF9E8,
    warm = 0xFFE7C0,
    sticker_rim = 0xFFFDF5,
    blush = 0xF596A8,
    shadow_tint = 0x4A3228,
}

local VALID_PRIMITIVES = {
    [100001] = true,
    [100002] = true,
    [100003] = true,
    [100004] = true,
    [100005] = true,
    [100006] = true,
    [106025] = true,
}

local ELLIPTICAL = {
    [100002] = true,
    [100006] = true,
    [106025] = true,
}

local function rotated_bounds(image, w, h, rot)
    if rot == 0 then
        return w, h
    end
    local rad = math.rad(rot)
    local c = math.abs(math.cos(rad))
    local s = math.abs(math.sin(rad))
    if ELLIPTICAL[image] then
        return math.sqrt((w * c) * (w * c) + (h * s) * (h * s)),
            math.sqrt((w * s) * (w * s) + (h * c) * (h * c))
    end
    return w * c + h * s, w * s + h * c
end

local function parse_hex(hex)
    if type(hex) == "string" then
        local digits = hex:match("^#(%x%x%x%x%x%x)$")
        hex = digits and tonumber(digits, 16)
    end
    assert(math.type(hex) == "integer" and hex >= 0 and hex <= 0xFFFFFF, "expected an RGB hex colour")
    return hex
end

local function layer(image, x, y, w, h, hex, rot, alpha)
    assert(VALID_PRIMITIVES[image], "unsupported primitive image id: " .. tostring(image))
    assert(math.type(x) == "integer" and math.type(y) == "integer"
        and math.type(w) == "integer" and math.type(h) == "integer", "layer geometry must use integers")
    if rot ~= nil then
        assert(math.type(rot) == "integer" and rot >= -360 and rot <= 360,
            "layer rotation must be an integer in -360..360")
    end
    if alpha ~= nil then
        assert(math.type(alpha) == "integer" and alpha >= 0 and alpha <= 255,
            "layer alpha must be an integer in 0..255")
    end

    local angle = rot or 0
    local opacity = alpha or 255
    assert(w > 0 and h > 0 and w <= 44 and h <= 44
        and x >= -22 and x <= 22 and y >= -22 and y <= 22, "layer must fit the 44 x 44 canvas")

    if angle == 0 then
        assert(2 * math.abs(x) + w <= 44 and 2 * math.abs(y) + h <= 44, "layer must fit the 44 x 44 canvas")
    else
        local bw, bh = rotated_bounds(image, w, h, angle)
        assert(2 * math.abs(x) + bw <= 45.0 and 2 * math.abs(y) + bh <= 45.0,
            "rotated layer must fit the 44 x 44 safe canvas")
    end

    hex = parse_hex(hex)
    local r, g, b = hex >> 16, (hex >> 8) & 255, hex & 255
    if opacity ~= 255 then
        return {image, x, y, w, h, r, g, b, angle, opacity}
    elseif angle ~= 0 then
        return {image, x, y, w, h, r, g, b, angle}
    end
    return {image, x, y, w, h, r, g, b}
end

function palette.dot(x, y, w, h, hex, rot, alpha)
    return layer(106025, x, y, w, h, hex, rot, alpha)
end

function palette.block(x, y, w, h, hex, rot, alpha)
    return layer(100001, x, y, w, h, hex, rot, alpha)
end

function palette.circle(x, y, w, h, hex, rot, alpha)
    return layer(100002, x, y, w, h, hex, rot, alpha)
end

function palette.tri(x, y, w, h, hex, rot, alpha)
    return layer(100003, x, y, w, h, hex, rot, alpha)
end

function palette.star4(x, y, w, h, hex, rot, alpha)
    return layer(100004, x, y, w, h, hex, rot, alpha)
end

function palette.star5(x, y, w, h, hex, rot, alpha)
    return layer(100005, x, y, w, h, hex, rot, alpha)
end

function palette.ring(x, y, w, h, hex, rot, alpha)
    return layer(100006, x, y, w, h, hex, rot, alpha)
end

function palette.mix(hex_a, hex_b, t)
    local a = parse_hex(hex_a)
    local b = parse_hex(hex_b)
    local ra, ga, ba = a >> 16, (a >> 8) & 255, a & 255
    local rb, gb, bb = b >> 16, (b >> 8) & 255, b & 255
    local r = math.floor(ra + (rb - ra) * t + 0.5)
    local g = math.floor(ga + (gb - ga) * t + 0.5)
    local bl = math.floor(ba + (bb - ba) * t + 0.5)
    return (r << 16) | (g << 8) | bl
end

function palette.shade(hex, amount)
    return palette.mix(hex, palette.shadow_tint, amount or 0.25)
end

local function validate_dense(layers, min_n, max_n, kind_name)
    assert(type(layers) == "table", kind_name .. " layers must be a table")
    local size = #layers
    assert(size >= min_n and size <= max_n,
        string.format("%s requires %d to %d layers (got %d)", kind_name, min_n, max_n, size))
    local count = 0
    for key, shape in pairs(layers) do
        assert(math.type(key) == "integer" and key >= 1 and key <= size
            and type(shape) == "table", kind_name .. " layers must be a dense array")
        count = count + 1
    end
    assert(count == size, kind_name .. " layers must be a dense array")
    return layers
end

-- Pass constructor results in back-to-front order.
function palette.portrait(layers)
    return validate_dense(layers, 10, 40, "portrait")
end

function palette.food(layers)
    return validate_dense(layers, 8, 32, "food")
end

function palette.perk(layers)
    return validate_dense(layers, 5, 24, "perk")
end

palette.valid_primitives = VALID_PRIMITIVES
palette.rotated_bounds = rotated_bounds
palette.E = palette.dot
palette.R = palette.block
palette.C = palette.circle
palette.T = palette.tri
palette.S4 = palette.star4
palette.S5 = palette.star5
palette.Ring = palette.ring

return palette
