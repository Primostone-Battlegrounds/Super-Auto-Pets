package.path = "./src/?.lua;./platform/?.lua;" .. package.path
Enum = {ImageSource = {StaticReference = 1}}
local controller = require("turtle_battle_controller")
local ui = require("turtle_ui_battle")
local engine = require("autopets.turtle.engine")
local juice = require("autopets.juice")

local function node()
    local n = {children = {}}
    function n:GetChild(name)
        if not self.children[name] then self.children[name] = node() end
        return self.children[name]
    end
    function n:SetActive(active) self.active = active end
    function n:SetVisible(visible) self.visible = visible end
    function n:SetLocalRotation(_, _, z) self.z = z end
    function n:SetLocalScale(x, y) self.sx, self.sy = x, y end
    function n:SetAnchoredPosition(x, y) self.x, self.y = x, y end
    function n:SetSizeDelta(w, h) self.w, self.h = w, h end
    function n:SetImage(_, id) self.imageId = id end
    return n
end

local stage = node()
local front = stage:GetChild("BattleFront")
local secondary, primary = front:GetChild("FaintStar"), front:GetChild("ImpactOuter")
local pool = {begin_frame = function() end, place = function() end}
local function render(frame, reduced)
    ui.render(stage, pool, {settings = {reduce_flash = reduced == true, screen_shake = false},
        battle = {active = true, board = frame.board, frame = frame}})
end
local battle = engine.resolve({{uid = 1, id = "fish", health = 12, attack = 8, perk = "chili"}},
    {{uid = 2, id = "beaver", health = 20, attack = 3}, {uid = 3, id = "pig", health = 1, attack = 1}}, 17)
local ctrl = controller.new()
ctrl:load(battle.events)
local plan, clash = ctrl.plan, ctrl.plan.beats[2]
local contact = clash.startMs + plan.cfg.lungeEnd
local function sample(t, opts) return juice.sample(plan, t, opts or ctrl.juice_opts) end

-- Both strikes use the existing stars, then the flex star returns to idle.
local hit = sample(contact + 100)
assert(#hit.impacts == 2)
render(hit)
assert(primary.visible and secondary.visible, "rear hit lost behind the first burst")
assert(math.abs(primary.x) < 1)
assert(math.abs(secondary.x - 211) < 1)
local alpha = (secondary.imageColor >> 24) & 255
render(sample(contact + 100, {reduceFlash = true}), true)
assert(secondary.visible and ((secondary.imageColor >> 24) & 255) < alpha)
render(sample(contact - 10))
assert(not primary.visible and not secondary.visible and secondary.z == 0)

-- Keep the windup pose until release, then jolt toward the opponent around a fixed centre.
local windup = clash.startMs + plan.cfg.windup
local ready, launch = sample(windup - .001).poses[1], sample(windup).poses[1]
for _, k in ipairs({"dx", "scaleX", "scaleY", "rotZ"}) do assert(math.abs(launch[k] - ready[k]) < .01, k) end
local reduced = {reduceMotion = true}
local base = sample(contact, reduced).poses[1].dx
local pulsed = false
for t = contact, contact + 164, 4 do
    local moving, fixed = sample(t), sample(t, reduced)
    assert(math.abs(moving.poses[1].dx + moving.poses[2].dx) < .001, "asymmetric melee jolt")
    assert(fixed.poses[1].dx == base and fixed.shake.x == 0 and fixed.shake.y == 0)
    if math.abs(moving.poses[1].dx - sample(contact).poses[1].dx) > 1 then pulsed = true end
end
assert(pulsed)

-- Normal KOs settle at the ground, and a summon raises dust when it actually lands.
local pet = {uid = 21, id = "cricket", attack = 1, health = 1}
local occupied = {player = {pet}, enemy = {}}
local empty = {player = {}, enemy = {}}
local faint = juice.compile({{type = "faint", uid = 21, board = empty}}, occupied, {pace = "comfortable"})
local dying = juice.sample(faint, 230)
assert(dying.poses[21].koStyle == "normal_faint" and dying.dusts[1].uid == 21)
assert(#juice.sample(faint, 400).dusts == 0)
local summon = juice.compile({{type = "summon", uid = 21, board = occupied}}, empty, {pace = "comfortable"})
local entering, landing = juice.sample(summon, 40), juice.sample(summon, 180)
assert(entering.poses[21].dy > 25 and #entering.dusts == 2)
assert(landing.poses[21].dy < 0 and landing.poses[21].scaleX > landing.poses[21].scaleY)
assert(#landing.dusts == 2 and entering.dusts[1].alpha < landing.dusts[1].alpha)
assert(#juice.sample(summon, 360).dusts == 0)
print("two native impact locations, recoil, reduced motion, KO and summon checks passed")
