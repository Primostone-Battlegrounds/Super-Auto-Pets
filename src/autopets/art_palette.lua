-- Native portrait layers share the 44 px canvas and Y-up coordinates of art.lua.
local palette = {
    ink = 0x1E1512,
    highlight = 0xFFF9E8,
    warm = 0xFFE7C0,
}

local function layer(image, x, y, w, h, hex)
    assert(math.type(x) == "integer" and math.type(y) == "integer"
        and math.type(w) == "integer" and math.type(h) == "integer", "layer geometry must use integers")
    assert(w > 0 and h > 0 and w <= 44 and h <= 44
        and x >= -22 and x <= 22 and y >= -22 and y <= 22
        and 2 * math.abs(x) + w <= 44 and 2 * math.abs(y) + h <= 44, "layer must fit the 44 x 44 canvas")
    if type(hex) == "string" then
        local digits = hex:match("^#(%x%x%x%x%x%x)$")
        hex = digits and tonumber(digits, 16)
    end
    assert(math.type(hex) == "integer" and hex >= 0 and hex <= 0xFFFFFF, "expected an RGB hex colour")
    return {image, x, y, w, h, hex >> 16, (hex >> 8) & 255, hex & 255}
end

function palette.dot(x, y, w, h, hex)
    return layer(106025, x, y, w, h, hex)
end

function palette.block(x, y, w, h, hex)
    return layer(100001, x, y, w, h, hex)
end

-- Pass constructor results in back-to-front order.
function palette.portrait(layers)
    local size = #layers
    assert(size >= 10 and size <= 16, "portrait requires 10 to 16 layers")
    local count = 0
    for key, shape in pairs(layers) do
        assert(math.type(key) == "integer" and key >= 1 and key <= size
            and type(shape) == "table", "portrait layers must be a dense array")
        count = count + 1
    end
    assert(count == size, "portrait layers must be a dense array")
    return layers
end

palette.E, palette.R = palette.dot, palette.block
return palette
