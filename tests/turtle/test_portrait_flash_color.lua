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
    local children = {FlashOverlay = node()}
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

local key = assert(pool.place("fish", "fish", "pet", 0, 0, {flash = normal.flashAlpha}))
local overlay = holders[key]:GetChild("FlashOverlay")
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

assert(failed == 0, ("portrait flash checks failed: %d"):format(failed))
