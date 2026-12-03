-- Native portrait layers supporting both v4 (44 px integer canvas) and v5 (100 px float canvas).
-- Extended v5 format (100% backward compatible with v3/v4 8..13-element arrays):
--   {image, x, y, w, h, r, g, b [, rz [, a [, sx [, sy [, image_type [, rx [, ry]]]]]]]}
-- Base 6 primitives: 100001 (rect), 100002 (circle/ellipse), 100003 (triangle),
--   100004 (4-star), 100005 (5-star), 100006 (ring).
-- Verified expanded official pure-white tintable sprites (Task 1 Beyond Simulator probe):
--   100103 (chevron >), 100157 (capsule), 100181 (rounded tri), 100182 (rounded square*),
--   100186 (heart), 106025 (disc*), 106026 (thin ring*), 106055 (radial glow sm*),
--   106056 (radial glow md*), 106081 (half-disc*), 106084 (C-arc*).
--   (* indicates 9-slice m_Border metadata; v5 constructors default image_type = "basic".)
local palette = {
    ink = 0x1E1512,
    highlight = 0xFFF9E8,
    warm = 0xFFE7C0,
    sticker_rim = 0xFFFDF5,
    blush = 0xF596A8,
    shadow_tint = 0x4A3228,
}

local VALID_PRIMITIVES = {
    -- Base 6 native primitives
    [100001] = true,
    [100002] = true,
    [100003] = true,
    [100004] = true,
    [100005] = true,
    [100006] = true,
    -- Verified expanded pure-white official sprites (17/17 passed Beyond Simulator probe)
    [100103] = true,
    [100157] = true,
    [100181] = true,
    [100182] = true,
    [100186] = true,
    [106025] = true,
    [106026] = true,
    [106055] = true,
    [106056] = true,
    [106081] = true,
    [106084] = true,
}

-- Sprites with non-zero m_Border 9-slice metadata (verified in Beyond Simulator probe).
-- Defaulting image_type = "basic" ensures smooth proportional stretching at any scale.
local BORDER_PRIMITIVES = {
    [100182] = true,
    [106025] = true,
    [106026] = true,
    [106055] = true,
    [106056] = true,
    [106081] = true,
    [106084] = true,
}

local ELLIPTICAL = {
    [100002] = true,
    [100006] = true,
    [106025] = true,
    [106026] = true,
    [106055] = true,
    [106056] = true,
}

local function is_finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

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

-- Legacy v4 strict integer 44x44 layer constructor (100% backward compatible).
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

-- High-precision v5 layer constructor: supports floats, 100x100 canvas ([-50, 50]),
-- optional sx, sy, image_type ("basic"|"stretch"), and STH 3D rotation (rx, ry).
-- Always emits a dense Lua array (zero nil holes).
local function layer_v5(image, x, y, w, h, hex, rz, alpha, sx, sy, image_type, rx, ry)
    assert(VALID_PRIMITIVES[image], "unsupported primitive image id: " .. tostring(image))
    assert(is_finite(x) and is_finite(y) and is_finite(w) and is_finite(h),
        "v5 layer geometry must be finite numbers")
    assert(w > 0 and h > 0 and w <= 100 and h <= 100
        and x >= -50 and x <= 50 and y >= -50 and y <= 50,
        "v5 layer must fit the 100 x 100 canvas")

    local rot_z = rz or 0
    assert(is_finite(rot_z) and rot_z >= -360 and rot_z <= 360,
        "v5 layer rz must be in -360..360")
    local rot_x = rx or 0
    local rot_y = ry or 0
    assert(is_finite(rot_x) and rot_x >= -360 and rot_x <= 360,
        "v5 layer rx must be in -360..360")
    assert(is_finite(rot_y) and rot_y >= -360 and rot_y <= 360,
        "v5 layer ry must be in -360..360")

    local opacity = alpha == nil and 255 or math.floor(alpha + 0.5)
    assert(is_finite(opacity) and opacity >= 0 and opacity <= 255,
        "v5 layer alpha must be in 0..255")

    local scale_x = sx == nil and 1 or sx
    local scale_y = sy == nil and 1 or sy
    assert(is_finite(scale_x) and scale_x ~= 0 and is_finite(scale_y) and scale_y ~= 0,
        "v5 layer scale must be non-zero finite numbers")

    local itype = image_type
    if itype == nil and BORDER_PRIMITIVES[image] then
        itype = "basic"
    end
    if itype ~= nil then
        assert(itype == "basic" or itype == "stretch" or itype == "",
            "v5 layer image_type must be 'basic', 'stretch', or nil")
    end

    hex = parse_hex(hex)
    local r, g, b = hex >> 16, (hex >> 8) & 255, hex & 255

    if rot_y ~= 0 then
        return {image, x, y, w, h, r, g, b, rot_z, opacity, scale_x, scale_y, itype or "", rot_x, rot_y}
    elseif rot_x ~= 0 then
        return {image, x, y, w, h, r, g, b, rot_z, opacity, scale_x, scale_y, itype or "", rot_x}
    elseif itype ~= nil and itype ~= "" then
        return {image, x, y, w, h, r, g, b, rot_z, opacity, scale_x, scale_y, itype}
    elseif scale_x ~= 1 or scale_y ~= 1 then
        return {image, x, y, w, h, r, g, b, rot_z, opacity, scale_x, scale_y}
    elseif opacity ~= 255 then
        return {image, x, y, w, h, r, g, b, rot_z, opacity}
    elseif rot_z ~= 0 then
        return {image, x, y, w, h, r, g, b, rot_z}
    end
    return {image, x, y, w, h, r, g, b}
end

-- Legacy v4 constructors (strict integer 44x44)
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

-- Verified expanded shape convenience constructors (v5-capable, default image_type="basic" on 9-slice borders)
function palette.rounded_tri(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(100181, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
end

function palette.rounded_rect(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(100182, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry)
end

function palette.capsule(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(100157, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
end

function palette.heart(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(100186, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
end

function palette.chevron(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(100103, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
end

function palette.thin_ring(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(106026, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry)
end

function palette.glow(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(106055, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry)
end

function palette.glow_md(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(106056, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry)
end

function palette.half_disc(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(106081, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry)
end

function palette.arc(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry)
    return layer_v5(106084, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry)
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

local function validate_v5_layers(layers, min_n, max_n, kind_name, opts)
    opts = opts or {}
    assert(type(layers) == "table", kind_name .. " layers must be a table")
    local size = #layers
    assert(size >= min_n and size <= max_n,
        string.format("%s requires %d to %d layers (got %d)", kind_name, min_n, max_n, size))
    local canvas = opts.canvas or layers.canvas or 100
    assert(is_finite(canvas) and canvas > 0, kind_name .. " canvas must be a positive number")
    local half = canvas * 0.5
    local count = 0
    for key, shape in pairs(layers) do
        if math.type(key) == "integer" then
            assert(key >= 1 and key <= size and type(shape) == "table",
                kind_name .. " layers must be a dense array")
            local img = shape[1]
            local x, y, w, h = shape[2], shape[3], shape[4], shape[5]
            local r, g, b = shape[6], shape[7], shape[8]
            local rz, a = shape[9] or 0, shape[10] or 255
            local sx, sy = shape[11] or 1, shape[12] or 1
            local rx, ry = shape[14] or 0, shape[15] or 0
            assert(VALID_PRIMITIVES[img], kind_name .. " unsupported primitive: " .. tostring(img))
            assert(is_finite(x) and is_finite(y) and is_finite(w) and is_finite(h),
                kind_name .. " layer geometry must be finite numbers")
            assert(w > 0 and h > 0 and w <= canvas and h <= canvas
                and x >= -half and x <= half and y >= -half and y <= half,
                kind_name .. " layer exceeds canvas bounds")
            assert(is_finite(r) and r >= 0 and r <= 255
                and is_finite(g) and g >= 0 and g <= 255
                and is_finite(b) and b >= 0 and b <= 255,
                kind_name .. " invalid RGB channel")
            assert(is_finite(rz) and rz >= -360 and rz <= 360
                and is_finite(rx) and rx >= -360 and rx <= 360
                and is_finite(ry) and ry >= -360 and ry <= 360,
                kind_name .. " rotation outside -360..360")
            assert(is_finite(a) and a >= 0 and a <= 255, kind_name .. " alpha outside 0..255")
            assert(is_finite(sx) and sx ~= 0 and is_finite(sy) and sy ~= 0,
                kind_name .. " scale must be non-zero finite")
            count = count + 1
        else
            assert(key == "canvas" or key == "v5" or key == "no_auto_rim",
                kind_name .. " unexpected metadata key: " .. tostring(key))
        end
    end
    assert(count == size, kind_name .. " layers must be a dense array")

    -- Attach v5 metadata via metatable __index so #layers, ipairs(layers), AND pairs(layers)
    -- all see a purely dense 1..size array while layers.canvas / layers.v5 / layers.no_auto_rim work cleanly.
    local meta = {
        canvas = canvas,
        v5 = true,
        no_auto_rim = opts.no_auto_rim ~= false,
    }
    -- Strip inline metadata keys if caller passed them directly so pairs() stays dense
    layers.canvas = nil
    layers.v5 = nil
    layers.no_auto_rim = nil
    return setmetatable(layers, { __index = meta })
end

-- Pass constructor results in back-to-front order.
-- Portrait max layer budget raised to 44 (44L + 1 FlashOverlay = 45 <= 48 single-container limit).
function palette.portrait(layers)
    return validate_dense(layers, 10, 44, "portrait")
end

function palette.food(layers)
    return validate_dense(layers, 8, 32, "food")
end

function palette.perk(layers)
    return validate_dense(layers, 5, 24, "perk")
end

function palette.portrait_v5(layers, opts)
    return validate_v5_layers(layers, 10, 44, "portrait_v5", opts)
end

function palette.food_v5(layers, opts)
    return validate_v5_layers(layers, 8, 36, "food_v5", opts)
end

function palette.perk_v5(layers, opts)
    return validate_v5_layers(layers, 5, 24, "perk_v5", opts)
end

-- Full v5 float/canvas-100 constructor namespace for all 17 verified primitives.
local v5 = {
    layer = layer_v5,
    portrait = palette.portrait_v5,
    food = palette.food_v5,
    perk = palette.perk_v5,
    R = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(100001, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) end,
    C = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(100002, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) end,
    T = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(100003, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) end,
    S4 = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(100004, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) end,
    S5 = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(100005, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) end,
    Ring = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(100006, x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) end,
    E = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(106025, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry) end,
    D = function(x, y, w, h, hex, rz, a, sx, sy, itype, rx, ry) return layer_v5(106025, x, y, w, h, hex, rz, a, sx, sy, itype or "basic", rx, ry) end,
    RT = palette.rounded_tri,
    RR = palette.rounded_rect,
    Cap = palette.capsule,
    Heart = palette.heart,
    H = palette.heart,
    Chev = palette.chevron,
    ThinRing = palette.thin_ring,
    TR = palette.thin_ring,
    Glow = palette.glow,
    G = palette.glow,
    GlowMd = palette.glow_md,
    Gm = palette.glow_md,
    HalfDisc = palette.half_disc,
    HD = palette.half_disc,
    Arc = palette.arc,
}

palette.layer_v5 = layer_v5
palette.v5 = v5
palette.valid_primitives = VALID_PRIMITIVES
palette.border_primitives = BORDER_PRIMITIVES
palette.rotated_bounds = rotated_bounds

-- Short aliases
palette.E = palette.dot
palette.R = palette.block
palette.C = palette.circle
palette.T = palette.tri
palette.S4 = palette.star4
palette.S5 = palette.star5
palette.Ring = palette.ring
palette.RT = palette.rounded_tri
palette.RR = palette.rounded_rect
palette.Cap = palette.capsule
palette.Heart = palette.heart
palette.Chev = palette.chevron
palette.ThinRing = palette.thin_ring
palette.Glow = palette.glow
palette.GlowMd = palette.glow_md
palette.HalfDisc = palette.half_disc
palette.Arc = palette.arc

return palette
