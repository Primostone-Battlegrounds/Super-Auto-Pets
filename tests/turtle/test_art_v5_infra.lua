package.path = "src/?.lua;platform/?.lua;" .. package.path

local palette = require("autopets.art_palette")
local renderer_mod = require("turtle_portrait_renderer")
local common = require("turtle_ui_common")

-- 1. Verified 17-primitive allowlist & 7 9-slice border sprites
local verified_ids = {
    100001, 100002, 100003, 100004, 100005, 100006,
    100103, 100157, 100181, 100182, 100186,
    106025, 106026, 106055, 106056, 106081, 106084,
}
for _, id in ipairs(verified_ids) do
    assert(palette.valid_primitives[id] == true, "missing verified primitive: " .. tostring(id))
end
assert(not palette.valid_primitives[100105], "unverified primitive should not be in valid_primitives")

local border_ids = {100182, 106025, 106026, 106055, 106056, 106081, 106084}
for _, id in ipairs(border_ids) do
    assert(palette.border_primitives[id] == true, "missing border primitive: " .. tostring(id))
end

-- 2. Convenience constructors & default image_type = "basic" for 9-slice shapes
local rr = palette.RR(0.5, -1.2, 42.5, 28.0, "#E07A5F", 12.5)
assert(rr[1] == 100182 and rr[2] == 0.5 and rr[3] == -1.2 and rr[13] == "basic", "RR must default image_type='basic'")
local arc = palette.Arc(-10.5, 12.25, 30.0, 24.5, "#3D405B", -15.0, 200)
assert(arc[1] == 106084 and arc[10] == 200 and arc[13] == "basic", "Arc must default image_type='basic'")
local rt = palette.RT(12.5, 20.5, 18.0, 22.0, "#F2CC8F", 30.5)
assert(rt[1] == 100181 and rt[9] == 30.5, "RT must preserve float rotZ")
local tri_sth = palette.v5.T(-25.5, 30.2, 34.0, 26.0, "#81B29A", 35.0, 255, 1, 1, nil, 55.0, 0)
assert(tri_sth[1] == 100003 and tri_sth[14] == 55.0 and #tri_sth == 14, "STH tri must emit dense 14-element array")
local tri_sth_y = palette.v5.T(15.0, -22.5, 20.0, 28.0, "#F4A261", -25.0, 220, 1, 1, nil, 0, 60.0)
assert(tri_sth_y[1] == 100003 and tri_sth_y[15] == 60.0 and #tri_sth_y == 15, "STH tri ry must emit dense 15-element array")

-- 3. portrait_v5 supports 44 layers, canvas=100, and preserves pure dense pairs() iteration
local v5_layers = {}
for i = 1, 44 do
    if i == 1 then
        v5_layers[i] = tri_sth
    elseif i == 2 then
        v5_layers[i] = rr
    elseif i == 3 then
        v5_layers[i] = palette.v5.C(10.0, -20.0, 50.0, 40.0, "#2A9D8F", 15.5)
    elseif i == 4 then
        v5_layers[i] = tri_sth_y
    else
        v5_layers[i] = palette.v5.C(0, 0, 20, 20, "#264653")
    end
end
local v5_portrait = palette.portrait_v5(v5_layers)
assert(#v5_portrait == 44, "portrait_v5 must support 44 layers")
assert(v5_portrait.canvas == 100 and v5_portrait.v5 == true and v5_portrait.no_auto_rim == true,
    "portrait_v5 must expose canvas=100, v5=true, no_auto_rim=true")
local pair_count = 0
for k in pairs(v5_portrait) do
    assert(math.type(k) == "integer" and k >= 1 and k <= 44, "pairs() on portrait_v5 must stay purely dense")
    pair_count = pair_count + 1
end
assert(pair_count == 44, "pairs() count mismatch on portrait_v5")

-- 4. Portrait renderer: canvas=100 auto-normalization, 3D STH SetLocalRotation(rx, ry, rz), imageType guard
local function make_mock_node()
    local n = {
        active = false, visible = false, image = nil, image_type_writes = 0,
        x = 0, y = 0, w = 0, h = 0, rx = 0, ry = 0, rz = 0, sx = 1, sy = 1,
    }
    function n:SetActive(v) self.active = v end
    function n:SetVisible(v) self.visible = v end
    function n:SetImage(_, img) self.image = img end
    function n:SetAnchoredPosition(x, y) self.x, self.y = x, y end
    function n:SetSizeDelta(w, h) self.w, self.h = w, h end
    function n:SetLocalRotation(rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end
    function n:SetLocalScale(sx, sy) self.sx, self.sy = sx, sy end
    return setmetatable(n, {
        __newindex = function(t, k, v)
            if k == "imageType" then
                assert(renderer_mod.supports_image_type_write(t.image),
                    "FORBIDDEN imageType write on primitive " .. tostring(t.image))
                t.image_type_writes = t.image_type_writes + 1
                rawset(t, "_imageType", v)
            else
                rawset(t, k, v)
            end
        end,
    })
end

local holder_children = {}
for i = 1, 44 do holder_children["Layer" .. i] = make_mock_node() end
holder_children["FlashOverlay"] = make_mock_node()
local holder = {
    x = 0, y = 0, sx = 1, sy = 1, rx = 0, ry = 0, rz = 0, visible = true,
    GetChild = function(_, name) return holder_children[name] end,
    GetAnchoredPosition = function(self) return self.x, self.y end,
    SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
    SetLocalScale = function(self, sx, sy) self.sx, self.sy = sx, sy end,
    SetLocalRotation = function(self, rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end,
    SetVisible = function(self, v) self.visible = v end,
}

local saved_enum = _G.Enum
_G.Enum = { ImageSource = { StaticReference = "StaticReference" }, ImageType = { Basic = "Basic", Stretch = "Stretch" } }

local ok_r, err_r = pcall(function()
    local r = renderer_mod.new({
        lookup = { pet = { demo_v5 = v5_portrait } },
        scale = 2.0,
        max_layers = 44,
    })
    r.bind_slot("S1", holder, { max_layers = 44, scale = 2.0 })
    r.set_portrait("S1", "demo_v5", { kind = "pet", scale = 2.0 })

    -- eff_scale = 2.0 * (44.0 / 100.0) = 0.88
    local l1 = holder_children["Layer1"]
    assert(l1.image == 100003, "Layer1 image mismatch")
    assert(l1.image_type_writes == 0, "100003 must NEVER receive imageType write")
    assert(math.abs(l1.x - (-25.5 * 0.88)) < 1e-6, "canvas=100 X normalization mismatch: " .. tostring(l1.x))
    assert(math.abs(l1.w - (34.0 * 0.88)) < 1e-6, "canvas=100 W normalization mismatch: " .. tostring(l1.w))
    assert(l1.rx == 55.0 and l1.ry == 0 and l1.rz == 35.0, "Layer1 STH rx/ry/rz mismatch")

    local l2 = holder_children["Layer2"]
    assert(l2.image == 100182 and l2._imageType == "Basic", "100182 must write imageType='Basic'")

    local l3 = holder_children["Layer3"]
    assert(l3.image == 100002 and l3.image_type_writes == 0, "100002 must NEVER receive imageType write")

    local l4 = holder_children["Layer4"]
    assert(l4.rx == 0 and l4.ry == 60.0 and l4.rz == -25.0, "Layer4 STH ry/rz mismatch")

    -- Layer 44 active & visible (zero silent truncation)
    assert(holder_children["Layer44"].active and holder_children["Layer44"].visible, "Layer44 must be active & visible")
end)
_G.Enum = saved_enum
assert(ok_r, err_r)

-- 5. make_sticker_lookup skips auto-rim for v5 portraits, preserves legacy v4 behavior
local v4_unrimmed = palette.portrait({
    palette.C(0, 0, 20, 20, palette.ink),
    palette.C(0, 0, 16, 16, "#E07A5F"),
    palette.C(-4, 4, 4, 4, palette.ink),
    palette.C(-4, 5, 2, 2, palette.highlight),
    palette.C(4, 4, 4, 4, palette.ink),
    palette.C(4, 5, 2, 2, palette.highlight),
    palette.C(0, -4, 6, 4, "#F2CC8F"),
    palette.C(-6, -8, 4, 4, palette.ink),
    palette.C(6, -8, 4, 4, palette.ink),
    palette.C(0, 8, 8, 4, "#81B29A"),
})
local v4_food_unrimmed = palette.food({
    palette.C(0, 0, 20, 20, palette.ink),
    palette.C(0, 0, 16, 16, "#E45158"),
    palette.C(-4, 4, 6, 6, "#F57B72"),
    palette.C(-5, 5, 3, 3, palette.highlight),
    palette.C(0, 10, 4, 8, "#7D4D32"),
    palette.C(6, 10, 8, 4, "#75AA49"),
    palette.C(4, -5, 8, 6, "#B83240"),
    palette.C(-2, -6, 6, 3, palette.warm),
})
local v4_perk_unrimmed = palette.perk({
    palette.C(0, 0, 20, 20, palette.ink),
    palette.C(0, 0, 16, 16, "#FFCE65"),
    palette.C(-4, 4, 5, 5, palette.highlight),
    palette.C(4, -4, 6, 4, "#C38232"),
    palette.C(-2, -2, 6, 4, palette.warm),
})
local mock_art = {
    food = { demo_food = v4_food_unrimmed },
    perk = { demo_perk = v4_perk_unrimmed },
    get = function(id, kind)
        if id == "demo_v5" then return v5_portrait end
        if id == "demo_v4" then return v4_unrimmed end
        if id == "demo_food" and (kind == nil or kind == "food") then return v4_food_unrimmed end
        if id == "demo_perk" and (kind == nil or kind == "perk") then return v4_perk_unrimmed end
        return nil
    end,
}
local lookup = common.make_sticker_lookup(mock_art)
local got_v5 = lookup("demo_v5", "pet")
assert(got_v5 == v5_portrait and #got_v5 == 44, "make_sticker_lookup must NOT inject auto-rim onto v5 portrait")
local got_v4 = lookup("demo_v4", "pet")
assert(#got_v4 > #v4_unrimmed, "make_sticker_lookup must preserve legacy v4 auto-rim injection")
assert(lookup("demo_food", "food") == v4_food_unrimmed and #lookup("demo_food", "food") == #v4_food_unrimmed,
    "make_sticker_lookup must NOT inject auto-rim onto food")
assert(lookup("demo_food", nil) == v4_food_unrimmed,
    "make_sticker_lookup must NOT inject auto-rim onto food when kind is nil")
assert(lookup("demo_perk", "perk") == v4_perk_unrimmed and #lookup("demo_perk", "perk") == #v4_perk_unrimmed,
    "make_sticker_lookup must NOT inject auto-rim onto perk")
assert(lookup("demo_perk", nil) == v4_perk_unrimmed,
    "make_sticker_lookup must NOT inject auto-rim onto perk when kind is nil")

-- Verify compact v5 short aliases
assert(palette.v5.D and palette.v5.H == palette.heart and palette.v5.TR == palette.thin_ring
    and palette.v5.G == palette.glow and palette.v5.Gm == palette.glow_md and palette.v5.HD == palette.half_disc,
    "palette.v5 compact short aliases missing")

-- 6. SLOT_CAPS widget budget check (v3.0.0: 11x44L + 2x20L = 524 layers, zero truncation across all 106 art items)
local cap_sum, cap_max, full44_count, food20_count = 0, 0, 0, 0
for i = 1, #common.SLOT_CAPS do
    local c = common.SLOT_CAPS[i]
    cap_sum = cap_sum + c
    if c > cap_max then cap_max = c end
    if c == 44 then full44_count = full44_count + 1 end
    if c == 20 then food20_count = food20_count + 1 end
end
assert(#common.SLOT_CAPS == 13 and cap_max == 44 and cap_sum == 524 and full44_count == 11 and food20_count == 2,
    string.format("SLOT_CAPS mismatch: n=%d max=%d sum=%d full44=%d food20=%d",
        #common.SLOT_CAPS, cap_max, cap_sum, full44_count, food20_count))

print("test_art_v5_infra: PASSED (17 primitives, canvas=100, STH 3D rot, 11x44L+2x20L pool, v5 no-auto-rim)")
