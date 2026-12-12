-- A palette or layer-count check alone misses loose parts and paint
-- spilling across the outline. Sample the affected 44-unit item silhouettes.
package.path = "src/?.lua;" .. package.path
local food = require("autopets.art_turtle_items").food

local function covers(image, u, v)
    if image == 100001 then return math.abs(u) <= 1 and math.abs(v) <= 1 end
    if image == 100002 then return u*u + v*v <= 1 end
    if image == 100003 then return v >= -1 and 2 * math.abs(u) <= 1 - v end
    error("unexpected food shape " .. image)
end

local function sample(layers, size)
    local mask, stride = {}, size + 2
    for _, layer in ipairs(layers) do
        local image, x, y, w, h, r, g, b, angle = table.unpack(layer)
        local c, s = math.cos(math.rad(angle or 0)), math.sin(math.rad(angle or 0))
        for i = 1, size do
            local dx = (i - 0.5) * 44 / size - 22 - x
            for j = 1, size do
                local dy = (j - 0.5) * 44 / size - 22 - y
                if covers(image, 2 * (dx*c + dy*s) / w, 2 * (dy*c - dx*s) / h) then
                    mask[i * stride + j] = math.max(r, g, b)
                end
            end
        end
    end
    return mask, {1, -1, stride, -stride}
end

local function check(id, size)
    local pixels, offsets = sample(food[id], size)
    local edges, light = 0, 0
    for pos, value in pairs(pixels) do
        for _, step in ipairs(offsets) do
            if not pixels[pos + step] then
                edges = edges + 1
                if value > 104 then light = light + 1 end
                break
            end
        end
    end
    local stack = {(next(pixels))}
    pixels[stack[1]] = nil
    while #stack > 0 do
        local pos = table.remove(stack)
        for _, step in ipairs(offsets) do
            local to = pos + step
            if pixels[to] then
                pixels[to] = nil
                stack[#stack + 1] = to
            end
        end
    end
    assert(not next(pixels), id .. " disconnected at " .. size)
    assert(light <= edges * 0.05, ("%s: %d/%d bright edge samples at %d"):format(id, light, edges, size))
end

for _, id in ipairs({"bread", "honey", "meat_bone", "melon", "mushroom", "pear"}) do
    for _, size in ipairs({44, 66}) do check(id, size) end
end
print("Turtle item silhouettes: 6 connected foods with continuous ink at 44 and 66 px")
