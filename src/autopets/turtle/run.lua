local shop = require("autopets.turtle.shop")
local board = require("autopets.turtle.board")
local team_size = require("autopets.turtle.constants").TEAM_SIZE
local rng = require("autopets.rng")
local run = {}
run.__index = run
-- A pool can miss after several matches. Advance its independent fallback only
-- on a miss, preserving the same seeded shop sequence as an unpooled run.
local function fallback_team(bot, round)
    local team
    repeat
        if bot.phase == "battle" then assert(bot:advance_round()) end
        for slot = 1, math.min(#bot.pets, team_size - board.count(bot.team)) do bot:buy(slot) end
        team = assert(bot:finish_turn())
    until bot.round >= round
    return team
end
local function prepare(self)
    local round, pool, matched = self.shop.round, self.ghosts
    if type(pool.match) == "function" then
        matched = pool:match(round, self.ghost_rng, self.player_id)
    else
        local bucket = pool[round]
        if bucket and #bucket > 0 then matched = bucket[self.ghost_rng:int(1, #bucket)] end
    end
    self.opponent = matched and shop.copy(matched) or fallback_team(self.bot, round)
    for slot = 1, team_size do
        local unit = self.opponent[slot]
        if unit then unit.side = "enemy" end
    end
    self.phase, self.battle = "preparation", nil
end
function run.new(seed, catalog, engine_mod, opts)
    opts = opts or {}
    local mode = opts.damage_mode or "flat"
    assert(mode == "classic" or mode == "flat", "invalid damage mode")
    local self = setmetatable({phase = "preparation", wins = 0, lives = 5, damage_mode = mode,
        shop = shop.new(seed, catalog, opts), bot = shop.new(seed ~ 0x424f54, catalog, opts),
        engine = engine_mod or require("autopets.turtle.engine"), ghosts = opts.ghosts or {}, player_id = opts.player_id,
        ghost_rng = rng.new(seed ~ 0x47484f53), battle_rng = rng.salted(seed, 0x46, 0x49474854)}, run)
    prepare(self)
    return self
end
function run:snapshot(scope)
    local view = {round = self.shop.round, wins = self.wins, lives = self.lives, phase = self.phase, final = self.final}
    if scope == "scores" then
        view.shop = {tier = self.shop.tier, gold = self.shop.gold}
        view.battle = self.battle and {outcome = self.battle.outcome}
    else
        view.shop, view.opponent, view.battle = self.shop:snapshot(), shop.copy(self.opponent), shop.copy(self.battle)
    end
    return view
end
function run:shop_action(name, ...) return self.shop:apply_action(name, ...) end
function run:submit()
    if self.phase ~= "preparation" then return nil, "wrong_phase" end
    if board.count(self.shop.team) == 0 then return nil, "empty_team" end
    local team, reason = self.shop:finish_turn()
    if not team then return nil, reason end
    self.battle = self.engine.resolve(team, self.opponent, self.battle_rng:next(), self.shop.catalog)
    self.phase = "battle"
    return true
end
function run:settle()
    if self.phase ~= "battle" then return nil, "wrong_phase" end
    local outcome, round = self.battle.outcome, self.shop.round
    local damage = self.damage_mode == "flat" and 1 or math.min(3, (round + 1) // 2)
    self.wins = self.wins + (outcome == "win" and 1 or 0)
    if outcome == "loss" then self.lives = math.max(0, self.lives - damage) end
    self.shop.last_outcome = outcome
    self.phase = "settlement"
    if self.wins == 10 or self.lives == 0 then self.phase, self.final = "ended", outcome end
    return true
end
function run:advance()
    if self.phase ~= "settlement" then return nil, "wrong_phase" end
    local ok, reason = self.shop:advance_round()
    if not ok then return nil, reason end
    prepare(self)
    return true
end
return run
