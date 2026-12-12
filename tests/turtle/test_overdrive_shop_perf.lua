-- Compare revisions using the same Lua build. No timing threshold on shared workers.
package.path = "./src/?.lua;" .. package.path
local Shop = require("autopets.turtle.shop")
local store = Shop.new(29)
for slot, id in ipairs({"fish", "pig", "cricket", "ant", "horse"}) do
    assert(store:summon_shop(id, slot))
end
local function pair()
    assert(store:move(1, 5))
    assert(store:freeze("pet", 1))
end
for _ = 1, 20 do pair() end
collectgarbage("collect")
collectgarbage("stop")
local initial = collectgarbage("count")
local start = os.clock()
for _ = 1, 1000 do pair() end
local elapsed = os.clock() - start
local delta = collectgarbage("count") - initial
collectgarbage("restart")
local count = 0
debug.sethook(function() count = count + 1 end, "", 1)
for _ = 1, 100 do pair() end
debug.sethook()
print(("%s 1000 move/freeze pairs %.3f KiB GC stopped, %.3f ms CPU, ~%.1f instructions/pair")
    :format(_VERSION, delta, elapsed * 1000, count / 100))

-- Snapshot fields include false (consumed offers), zero and sparse numeric keys.
-- Rollback maps every cloned table to the original mutable object.
local original = {[1] = false, [5] = store.team[5], shop_buff_hp = 0}
local sources = {}
local clone = Shop.copy(original, sources)
assert(clone[1] == false and clone[2] == nil and clone.shop_buff_hp == 0)
assert(sources[clone] == original and sources[clone[5]] == original[5])
clone[5].health = -1
assert(original[5].health > 0)

local bot = require("autopets.turtle.bot")
local styles = {"summon", "snipe", "balanced", "scaling"}
local ticks, checksum = 0, 0
debug.sethook(function() ticks = ticks + 1 end, "", 1000)
for seed = 1, 32 do
    local team = bot.generate_ghost(nil, 12, seed, styles[1 + seed % 4])
    for _, pet in ipairs(team) do
        checksum = (checksum * 7 + pet.health * 50 + pet.attack + pet.uid) % 10000001
    end
end
debug.sethook()
print(("%s 384 bot turns ~%d instructions, lineup checksum %d"):format(_VERSION, ticks * 1000, checksum))
