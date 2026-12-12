package.path = "src/?.lua;platform/?.lua;" .. package.path

local adapter = require("turtle_session_adapter")
local catalog = require("autopets.turtle.catalog")
local mp = require("autopets.turtle.multiplayer")
local run = require("autopets.turtle.run")
local shop = require("autopets.turtle.shop")

-- A reused mirror pool can contain a prior run belonging to this player.
local pool = mp.new_ghost_pool(12, catalog)
assert(pool:submit(1, {{id = "fish", attack = 49, health = 48}}, {player_id = "owner"}))
local mine = adapter.create("arena", 3, "owner", catalog, nil, {ghost_pool = pool})
local other = adapter.create("arena", 3, "other", catalog, nil, {ghost_pool = pool})
assert(other.run.opponent[1].attack == 49, "another player's mirror became unavailable")
local self_match = mine.run.opponent[1].attack == 49

-- Measure actual local shop transactions spent on the unused fallback team.
-- A pool that returns a mirror in round 1 and misses round 2 must fall back
-- to exactly the same second-round team as a run without a pool.
local function round_two(ghosts)
    local game = run.new(17, catalog, nil, {ghosts = ghosts})
    assert(game:shop_action("buy", 1))
    assert(game:submit() and game:settle() and game:advance())
    return game:snapshot()
end

local expected = round_two()
local visiting = {{{{id = "fish", attack = 1, health = 1}}}}
local actual = round_two(visiting)
assert(actual.shop.rng_state == expected.shop.rng_state)
for slot = 1, 5 do
    local a, b = actual.opponent[slot], expected.opponent[slot]
    assert((not a and not b) or (a.id == b.id and a.attack == b.attack and a.health == b.health and a.uid == b.uid))
end

local finishes, finish = 0, shop.finish_turn
function shop:finish_turn()
    finishes = finishes + 1
    return finish(self)
end
local game = run.new(17, catalog, nil, {ghosts = pool})
shop.finish_turn = finish
assert(game.opponent[1].attack == 49)
print(string.format("SOLO_MIRROR %s self_match=%s unused_shop_finishes=%d", _VERSION, tostring(self_match), finishes))
assert(not self_match, "arena selected this player's own mirror")
assert(finishes == 0, "matched mirror still ran a second opponent shop")
