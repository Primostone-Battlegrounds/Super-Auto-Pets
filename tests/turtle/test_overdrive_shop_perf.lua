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
