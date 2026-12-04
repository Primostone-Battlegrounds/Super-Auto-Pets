-- Exercise the real portrait pool and renderer with in-memory UI controls.
package.path = "src/?.lua;platform/?.lua;" .. package.path

local art = require("autopets.art_turtle")
local common = require("turtle_ui_common")
local juice = require("autopets.juice")

local function ignore() end
local function node(children)
    return {
        GetChild = function(_, name) return children and children[name] end,
        SetVisible = function(self, visible) self.visible = visible end,
        SetActive = ignore,
        SetImage = ignore,
        SetAnchoredPosition = ignore,
        SetSizeDelta = ignore,
        SetLocalScale = ignore,
        SetLocalRotation = ignore,
    }
end

local holders = {}
for i, capacity in ipairs(common.SLOT_CAPS) do
    local children = {}
    -- Mirror platform/turtle_layout.mjs: frontline Slot1..4 have FlashOverlay; Slot5..13 use layer-tint fallback.
    if i <= 4 then children.FlashOverlay = node() end
    for layer = 1, capacity do children["Layer" .. layer] = node() end
    holders["Slot" .. i] = node(children)
end
local pool = common.new_portrait_pool(node({PortraitPool = node(holders)}), art)

local opening = {
    player = {{uid = 1, id = "ant", attack = 3, health = 10}},
    enemy = {{uid = 2, id = "fish", attack = 3, health = 10}},
}
local plan = juice.compile({
    {type = "attack", uid = 1, target_uid = 2, strike = 1},
    {type = "damage", uid = 2, source_uid = 1, health_loss = 3, health = 7, strike = 1},
}, opening)
local contact = plan.beats[1].commit[2].atMs
local normal = juice.sample(plan, contact).poses[2]
local reduced = juice.sample(plan, contact, {reduceFlash = true}).poses[2]
assert(normal.flashAlpha == 1 and reduced.flashAlpha == 0.35, "sample both flash peaks")
assert(reduced.flashColor == "#FFD89B", "sample the reduced-flash color")

local failed = 0
local function check_overlay(label, overlay, rgb, alpha)
    assert(overlay.visible, label .. " overlay should be visible")
    local actual_rgb, actual_alpha = overlay.imageColor & 0xffffff, overlay.imageColor >> 24
    local ok = actual_rgb == rgb and actual_alpha == alpha
    print(("%s: #%06X alpha=%d/255 (expected #%06X %d/255) %s")
        :format(label, actual_rgb, actual_alpha, rgb, alpha, ok and "PASS" or "FAIL"))
    if not ok then failed = failed + 1 end
end

local function expected_tint_rgb(base_r, base_g, base_b, flash, fr, fg, fb)
    local q = flash <= 0 and 0 or (flash >= 1 and 255 or math.floor(flash * 255 + 0.5))
    if q > 0 and q < 255 then q = math.max(0, math.min(255, math.floor(q / 32 + 0.5) * 32)) end
    local f = q / 255
    local r = math.floor(base_r + (fr - base_r) * f + 0.5)
    local g = math.floor(base_g + (fg - base_g) * f + 0.5)
    local b = math.floor(base_b + (fb - base_b) * f + 0.5)
    return (r << 16) | (g << 8) | b
end

-- 1. Frontline Slot1..4 (FlashOverlay 1-layer fast path)
local key = assert(pool.place("fish", "fish", "pet", 0, 0, {flash = normal.flashAlpha}))
local overlay = assert(holders[key]:GetChild("FlashOverlay"), "frontline slot must have FlashOverlay")
check_overlay("default", overlay, 0xfffdf5, 224)
assert(pool.place("fish", "fish", "pet", 0, 0, {
    flash = reduced.flashAlpha, flashColor = reduced.flashColor,
}) == key)
check_overlay("reduceFlash", overlay, 0xffd89b, 79)

assert(pool.place("fish", "fish", "pet", 0, 0, {flash = normal.flashAlpha}) == key)
check_overlay("same tag back to default", overlay, 0xfffdf5, 224)
assert(pool.place("fish", "fish", "pet", 0, 0, {
    flash = reduced.flashAlpha, flashColor = reduced.flashColor,
}) == key)
pool.release("fish")
assert(overlay.visible == false, "release hides the overlay")
assert(pool.place("next-fish", "fish", "pet", 0, 0, {flash = normal.flashAlpha}) == key)
check_overlay("slot reused by a different tag", overlay, 0xfffdf5, 224)

-- 2. Backline Slot5..11 (no FlashOverlay; silhouette layer-tint fallback with reduceFlash parity)
pool.clear_all()
for i = 1, 4 do
    assert(pool.place("front_" .. i, "ant", "pet", 0, 0, {flash = 0}))
end
local back_key = assert(pool.place("back_fish", "fish", "pet", 0, 0, {flash = normal.flashAlpha}))
assert(holders[back_key]:GetChild("FlashOverlay") == nil, "backline slot must exercise no-FlashOverlay fallback: " .. back_key)
local fish_defs = assert(art.get("fish", "pet"))
local l1_def = fish_defs[1]
local base_r, base_g, base_b = l1_def[6] or 255, l1_def[7] or 255, l1_def[8] or 255
local l1_node = holders[back_key]:GetChild("Layer1")

local function check_layer(label, rgb)
    local actual_rgb = l1_node.imageColor & 0xffffff
    local ok = actual_rgb == rgb
    print(("fallback %s: #%06X (expected #%06X) %s"):format(label, actual_rgb, rgb, ok and "PASS" or "FAIL"))
    if not ok then failed = failed + 1 end
end

check_layer("default", expected_tint_rgb(base_r, base_g, base_b, normal.flashAlpha, 0xff, 0xfd, 0xf5))
assert(pool.place("back_fish", "fish", "pet", 0, 0, {
    flash = reduced.flashAlpha, flashColor = reduced.flashColor,
}) == back_key)
check_layer("reduceFlash #FFD89B", expected_tint_rgb(base_r, base_g, base_b, reduced.flashAlpha, 0xff, 0xd8, 0x9b))
assert(pool.place("back_fish", "fish", "pet", 0, 0, {
    flash = reduced.flashAlpha,
}) == back_key)
check_layer("same alpha back to default #FFFDF5", expected_tint_rgb(base_r, base_g, base_b, reduced.flashAlpha, 0xff, 0xfd, 0xf5))
assert(pool.place("back_fish", "fish", "pet", 0, 0, {flash = 0}) == back_key)
check_layer("flash cleared to base", (base_r << 16) | (base_g << 8) | base_b)

assert(failed == 0, ("portrait flash checks failed: %d"):format(failed))
