package.path = "./src/?.lua;" .. package.path

local engine = require("autopets.turtle.engine")
local rng = require("autopets.rng")
local failures, checked = {}, 0

local function test(name, fn)
    local ok, err = pcall(fn)
    checked = checked + 1
    if not ok then failures[#failures + 1] = name .. " - " .. err end
end

local function pet(id, attack, health, perk, level)
    return {id = id, attack = attack, health = health, perk = perk, level = level or 1}
end

local function resolve(player, enemy, catalog, seed)
    return engine.resolve(player, enemy, seed or 17, catalog)
end

local function ability(trigger, fn)
    return {trigger = trigger, fn = fn}
end

local function events(result, kind, filter)
    local found = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and (not filter or filter(event)) then found[#found + 1] = event end
    end
    return found
end

local function first_damage(result, id)
    return assert(events(result, "damage", function(e) return e.id == id end)[1])
end

local function ids(team)
    local names = {}
    for i, unit in ipairs(team) do names[i] = unit.id end
    return table.concat(names, ",")
end

local function encode(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) ~= "table" then return tostring(value) end
    local keys, entries = {}, {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys)
    for i, key in ipairs(keys) do entries[i] = encode(key) .. "=" .. encode(value[key]) end
    return "{" .. table.concat(entries, ",") .. "}"
end

local replay, milliseconds
test("all five-slot layouts preserve their opening positions and advance in order", function()
    for mask = 0, 31 do
        local team, slots = {}, {}
        for slot = 1, 5 do
            if mask & (1 << (slot - 1)) ~= 0 then
                team[slot] = pet("slot_" .. slot, slot, 7)
                team[slot].uid = 100 + slot
                slots[#slots + 1] = slot
            end
        end
        local before = encode(team)
        local result = resolve(team, {[5] = pet("foe", 1, 8)})
        local opening = result.events[1].board
        assert(#opening.player == #slots and opening.enemy[1].slot == 5, "opening snapshot dropped a slot")
        for index, slot in ipairs(slots) do
            local unit = opening.player[index]
            assert(unit.slot == slot and unit.uid == 100 + slot and unit.attack == slot)
        end
        if #slots > 0 then
            local advanced = assert(events(result, "advance")[1])
            assert(advanced.strike == 0 and advanced.seq < events(result, "attack")[1].seq)
            for index, slot in ipairs(slots) do
                local unit = advanced.board.player[index]
                assert(unit.slot == index and unit.uid == 100 + slot)
            end
        else
            assert(result.outcome == "loss" and result.strikes == 0)
        end
        assert(encode(team) == before, "battle changed its input team")
    end
end)

test("opening reactions revive their original slots before advancing once", function()
    local observed
    local catalog = {
        sniper = ability("start_of_battle", function(ctx)
            ctx:damage(ctx:first_enemy(), 20)
        end),
        observer = ability("start_of_battle", function(ctx, unit)
            observed = {unit.slot, ctx:first_enemy().slot}
        end),
    }
    local result = resolve({[2] = pet("sniper", 10, 5), [5] = pet("observer", 2, 5)},
        {[4] = pet("victim", 1, 2, "mushroom")}, catalog)
    local summon = assert(events(result, "summon")[1])
    local advance = assert(events(result, "advance")[1])
    assert(observed[1] == 5 and observed[2] == 4, "opening skill saw a compacted board")
    assert(summon.slot == 4 and summon.strike == 0 and summon.seq < advance.seq)
    assert(advance.board.enemy[1].uid == summon.uid and advance.board.enemy[1].slot == 1)
    assert(result.strikes > 0, "opening window ended before the revival")
end)

test("opening double elimination is resolved only after pending revivals", function()
    local catalog = {
        both = ability("before_battle", function(ctx, unit)
            ctx:damage(ctx:first_enemy(), 10)
            ctx:damage(unit, 10)
        end),
    }
    for _, perk in ipairs({false, "mushroom"}) do
        local result = resolve({[4] = pet("both", 1, 5)}, {[5] = pet("victim", 1, 5, perk)}, catalog)
        assert(#events(result, "faint") == 2)
        assert(result.strikes == 0 and #events(result, "advance") == 0)
        assert(result.outcome == (perk and "loss" or "draw"))
        if perk then
            local revived = result.remaining.enemy[1]
            assert(revived.slot == 5 and revived.uid == events(result, "summon")[1].uid)
        end
    end
end)

test("Badger skips gaps and crosses to the opposing front only if it has no ally ahead", function()
    local catalog = {
        sniper = ability("start_of_battle", function(ctx)
            for _, unit in ipairs(ctx:enemies()) do
                if unit.id == "badger" then ctx:damage(unit, 20) end
            end
        end),
    }
    for _, def in ipairs(require("autopets.turtle.tiers.t3")) do catalog[def.id] = def end
    for _, has_front in ipairs({false, true}) do
        local own = {[3] = pet("badger", 6, 3), [5] = pet("rear", 1, 10)}
        if has_front then own[1] = pet("front", 1, 10) end
        local result = resolve(own, {[4] = pet("sniper", 12, 20), [5] = pet("enemy_rear", 2, 10)}, catalog)
        local hits = events(result, "damage", function(e) return e.strike == 0 and e.source_id == "badger" end)
        assert(#hits == 2 and hits[1].amount == 3 and hits[2].amount == 3)
        assert(hits[1].id == (has_front and "front" or "sniper") and hits[1].slot == (has_front and 1 or 4))
        assert(hits[2].id == "rear" and hits[2].slot == 5)
    end
end)

test("rear faint summons keep order when their only remaining space is ahead", function()
    local catalog = {
        sniper = ability("start_of_battle", function(ctx)
            ctx:damage(ctx:last_enemy(), 20)
        end),
    }
    for _, def in ipairs(require("autopets.turtle.tiers.t3")) do catalog[def.id] = def end
    local own = {[2] = pet("a", 1, 10), [3] = pet("b", 1, 10), [4] = pet("c", 1, 10), [5] = pet("sheep", 2, 2)}
    local result = resolve(own, {pet("sniper", 12, 20)}, catalog)
    local summons = events(result, "summon", function(e) return e.strike == 0 end)
    assert(#summons == 2 and summons[1].slot == 5 and summons[2].slot == 5)
    assert(summons[1].board.player[1].slot == 2, "first summon moved an unrelated ally")
    local full = summons[2].board.player
    assert(ids(full) == "a,b,c,ram,ram" and full[4].uid == summons[1].uid and full[5].uid == summons[2].uid)
end)

test("fixed seed produces byte-identical complete replay and leaves inputs intact", function()
    local player = {pet("ant", 3, 2, "honey"), pet("bear", 5, 9, "cake"), pet("tiger", 2, 4, nil, 2),
        pet("elf", 4, 4, "chili"), pet("hippo", 10, 10, "garlic")}
    local enemy = {pet("badger", 3, 3, "meat_bone"), pet("deer", 4, 10, "steak"),
        pet("whale", 4, 5, "melon"), pet("rat", 4, 5, "mushroom"), pet("cow", 8, 8, "coconut")}
    player[1].uid, enemy[1].uid = 9, 9
    local catalog = {pet_by_id = {
        elf = ability("start_of_battle", function(ctx, _, level) ctx:deal_random_enemy(level) end),
        ant = ability("faint", function(ctx, _, level) ctx:buff(ctx:random_allies(1)[1], level, 1) end),
        badger = ability("faint", function(ctx, _, level)
            for _, target in ipairs(ctx:random_enemies(2)) do ctx:damage(target, level) end
        end),
    }}
    local before = encode({player, enemy})
    local result = resolve(player, enemy, catalog)
    replay = encode(result)
    for _ = 2, 9 do assert(encode(resolve(player, enemy, catalog)) == replay) end
    local started = os.clock()
    local measured = resolve(player, enemy, catalog)
    milliseconds = (os.clock() - started) * 1000
    assert(milliseconds < 50, ("full teams took %.2f ms"):format(milliseconds))
    assert(encode(measured) == replay)
    assert(encode({player, enemy}) == before)
    assert(result.seed == 17 and result.status == "resolved" and result.rng_state > 0)
    assert(result.events[1].strike == 0 and result.events[#result.events].strike == result.strikes)
    assert(result.events[1].type == "start" and result.events[#result.events].type == "result")
    assert(encode(result.events[#result.events].board) == encode(result.remaining))
    local seen = {}
    for _, team in pairs(result.events[1].board) do
        for _, unit in ipairs(team) do
            assert(math.type(unit.uid) == "integer" and not seen[unit.uid])
            seen[unit.uid] = true
        end
    end
    for index, event in ipairs(result.events) do
        assert(event.seq == index and event.strike >= 0)
        if event.uid then assert(event.slot >= 1 and event.slot <= 5 and event.side and event.id) end
    end
end)

test("priority uses current attack and seeded ties across sides", function()
    local seen = {}
    local function mark(_, unit) seen[#seen + 1] = unit.id end
    local catalog = {low = ability("start_of_battle", mark), high = ability("start_of_battle", mark),
        other = ability("start_of_battle", mark), promoted = ability("start_of_battle", mark)}
    catalog.high.fn = function(ctx, unit)
        mark(ctx, unit)
        ctx:buff(ctx:behind(), 20, 0)
    end
    for seed = 1, 2 do
        seen = {}
        resolve({pet("low", 1, 1), pet("high", 12, 1), pet("promoted", 2, 1)},
            {pet("other", 1, 1)}, catalog, seed)
        local tie = rng.new(seed):int(1, 2)
        assert(table.concat(seen, ",") == (tie == 1 and "high,promoted,low,other" or "high,promoted,other,low"))
    end
    local result = resolve({pet("weak", 1, 1)}, {pet("strong", 2, 1)})
    assert(events(result, "attack")[1].id == "strong" and result.outcome == "draw")
end)

test("summon events run self, ally and enemy layers with seeded ally ties", function()
    local observed = {}
    local function record(_, unit) observed[#observed + 1] = unit.id end
    local catalog = {
        starter = ability("start_of_battle", function(ctx) ctx:summon("arrival", 1, 1) end),
        arrival = ability("summoned", record),
        strong_ally = ability("friend_summoned", record),
        tied_ally_one = ability("friend_summoned", record),
        tied_ally_two = ability("friend_summoned", record),
        enemy = ability("enemy_summoned", record),
    }
    local player = {pet("starter", 20, 20), pet("strong_ally", 10, 10),
        pet("tied_ally_one", 7, 10), pet("tied_ally_two", 7, 10)}
    for seed = 1, 2 do
        observed = {}
        local result = resolve(player, {pet("enemy", 30, 30)}, catalog, seed)
        local ties = rng.new(seed):int(1, 2) == 1 and "tied_ally_one,tied_ally_two" or "tied_ally_two,tied_ally_one"
        assert(table.concat(observed, ",") == "arrival,strong_ally," .. ties .. ",enemy", table.concat(observed, ","))
        local opening = events(result, "skill", function(e) return e.strike == 0 end)
        assert(#opening == 6 and opening[2].trigger == "summoned" and opening[6].trigger == "enemy_summoned")
    end
end)

test("a summon layer rechecks the listeners after earlier reactions", function()
    local catalog = {
        starter = ability("start_of_battle", function(ctx) ctx:summon("arrival", 1, 1) end),
        arrival = ability("summoned", function(ctx) ctx:damage(ctx:behind(), 10) end),
        observer = ability("friend_summoned", function(ctx, unit) ctx:buff(unit, 0, 1) end),
    }
    local result = resolve({pet("starter", 20, 20), pet("observer", 10, 4)}, {pet("enemy", 30, 30)}, catalog)
    local opening = events(result, "skill", function(e) return e.strike == 0 end)
    assert(#opening == 2 and opening[2].id == "arrival", "departed listener reacted to another summon layer")
    local faint = assert(events(result, "faint", function(e) return e.strike == 0 end)[1])
    assert(faint.id == "observer" and faint.seq > opening[2].seq)
end)

test("offensive and defensive perks apply and consume at the correct hit", function()
    local function hit(attack, offense, defense, health)
        return resolve({pet("left", attack, 50, offense)}, {pet("right", 1, health or 50, defense)})
    end
    local bone = first_damage(hit(2, "meat_bone"), "right")
    assert(bone.amount == 5 and bone.board.player[1].perk == "meat_bone")
    assert(first_damage(hit(1, nil, "garlic"), "right").amount == 1)
    assert(first_damage(hit(5, nil, "garlic"), "right").amount == 3)
    local steak = events(hit(5, "steak"), "damage", function(e) return e.id == "right" end)
    assert(steak[1].amount == 25 and steak[2].amount == 5 and steak[1].board.player[1].perk == nil)
    local melon = events(hit(20, "peanut", "melon"), "damage", function(e) return e.id == "right" end)
    assert(melon[1].amount == 0 and melon[1].health == 50 and melon[2].health == 0)
    local overflow = first_damage(hit(21, "peanut", "melon"), "right")
    assert(overflow.raw == 21 and overflow.blocked == 20 and overflow.amount == 50 and overflow.health == 0)
    local coconut = events(hit(2, "peanut", "coconut"), "damage", function(e) return e.id == "right" end)
    assert(coconut[1].amount == 0 and coconut[1].health == 50 and coconut[2].health == 0)
    local zero = resolve({pet("left", 2, 5)}, {pet("right", 1, 9, "coconut")}, {
        left = ability("start_of_battle", function(ctx) ctx:damage(ctx:first_enemy(), 0) end),
    })
    assert(first_damage(zero, "right").strike == 1 and first_damage(zero, "right").amount == 0)
    local chili = resolve({pet("left", 2, 1, "chili")},
        {pet("front", 3, 4), pet("second", 1, 6), pet("third", 1, 6)})
    assert(first_damage(chili, "second").amount == 5 and first_damage(chili, "second").strike == 1)
    assert(#events(chili, "damage", function(e) return e.id == "third" end) == 0)
    local cake = hit(1, "cake", "bread")
    local attack = events(cake, "attack")[1]
    assert(attack.attack == 2 and attack.id == "left")
    local frame = first_damage(cake, "right").board
    assert(frame.player[1].base_atk == 1 and frame.player[1].max_health == 50
        and frame.player[1].perk == nil and frame.enemy[1].perk == "bread")
end)

test("Garlic reduces positive skill and splash damage without being consumed", function()
    local result = resolve({pet("attacker", 5, 50, "chili")},
        {pet("front", 1, 20), pet("target", 1, 20, "garlic")}, {
            attacker = ability("start_of_battle", function(ctx) ctx:damage(ctx:last_enemy(), 5) end),
        })
    local hits = events(result, "damage", function(e) return e.id == "target" end)
    for index, kind in ipairs({"ability", "splash"}) do
        local hit = assert(hits[index])
        assert(hit.kind == kind and hit.raw == 5 and hit.blocked == 2 and hit.amount == 3)
        assert(hit.health == 20 - 3 * index and hit.board.enemy[2].perk == "garlic")
    end
end)

test("a queued opening perk checks the holder still has it", function()
    local result = resolve({pet("coach", 10, 10), pet("student", 1, 5, "cake")}, {pet("foe", 1, 1)}, {
        coach = ability("start_of_battle", function(ctx) ctx:set_perk(ctx:behind(), "bread") end),
    })
    local student = result.remaining.player[2]
    assert(student.perk == "bread" and student.attack == 1 and student.health == 5)
end)

test("honey checks capacity after faint skill and mushroom retains species skill", function()
    local full = {pet("nest", 1, 1, "honey"), pet("b", 5, 5), pet("c", 5, 5), pet("d", 5, 5), pet("e", 5, 5)}
    local result = resolve(full, {pet("foe", 2, 1)}, {
        nest = ability("faint", function(ctx) ctx:summon("chick", 1, 1) end),
    })
    assert(#events(result, "summon") == 1 and ids(result.remaining.player) == "chick,b,c,d,e")
    local levels = {}
    result = resolve({pet("bird", 2, 1, "mushroom", 3)}, {pet("foe", 2, 3)}, {
        bird = ability("faint", function(_, _, level) levels[#levels + 1] = level end),
    })
    local revived = assert(events(result, "summon")[1])
    local unit = revived.board.player[1]
    assert(unit.attack == 1 and unit.health == 1 and unit.level == 3 and unit.perk == nil)
    assert(unit.id == "bird" and unit.uid ~= result.events[1].board.player[1].uid)
    assert(#levels == 2 and levels[1] == 3 and levels[2] == 3)
end)

test("whole batch clears before faint effects and out-of-order summons keep original positions", function()
    local catalog = {
        blast = ability("start_of_battle", function(ctx)
            for _, unit in ipairs(ctx:enemies()) do
                if unit.health == 1 then ctx:damage(unit, 5) end
            end
        end),
        front = ability("faint", function(ctx)
            ctx:summon("little", 2, 2)
            ctx:summon("small", 2, 2)
        end),
        back = ability("faint", function(ctx) ctx:summon("big", 3, 3) end),
        middle = ability("friend_summoned", function(ctx, _, _, summoned)
            if summoned.id == "big" then ctx:summon("bonus", 4, 4) end
        end),
        blast_watch = ability("enemy_summoned", function(ctx, _, _, summoned)
            ctx:buff(summoned, 1, 0)
        end),
    }
    local result = resolve({pet("blast", 10, 1), pet("blast_watch", 1, 1)},
        {pet("front", 2, 1, "honey"), pet("middle", 1, 9), pet("back", 8, 1)}, catalog)
    local faints = events(result, "faint")
    assert(faints[1].slot == 1 and faints[2].slot == 3 and ids(faints[1].board.enemy) == "middle")
    assert(faints[1].surviving_before == 0 and faints[2].surviving_before == 1)
    local summons = events(result, "summon")
    assert(summons[1].id == "big" and summons[2].id == "bonus" and summons[3].id == "little")
    assert(summons[4].id == "small" and #summons == 4)
    assert(ids(summons[4].board.enemy) == "little,small,middle,bonus,big")
    assert(summons[4].board.enemy[5].attack == 4)
end)

test("adjacent casualties keep distinct anchors and honey summons Bee in its original slot", function()
    local result = resolve({pet("blast", 1, 1)}, {pet("front", 1, 1, "honey"), pet("next", 8, 1, "honey"),
        pet("last", 10, 10)}, {blast = ability("start_of_battle", function(ctx)
            local enemy = ctx:enemies()
            ctx:damage(enemy[1], 1)
            ctx:damage(enemy[2], 1)
        end)})
    local summons = events(result, "summon")
    assert(summons[1].id == "bee" and summons[2].id == "bee" and summons[1].slot == 1 and summons[2].slot == 2)
    local board = summons[2].board.enemy
    assert(board[1].attack == 1 and board[1].health == 1 and board[1].uid == summons[1].uid and board[2].uid == summons[2].uid)
end)

test("combat windows and Tiger duplicates use the original caster and copied level", function()
    local log = {}
    local function note(_, unit, level, target)
        log[#log + 1] = unit.id .. ":" .. level .. ":" .. (target and target.id or "")
    end
    local catalog = {
        hero = ability({"before_attack", "attacks", "after_attack", "hurt", "knock_out"}, note),
        tiger = ability("friend_ahead_attacks", note),
        victim = ability("faint", note),
        watcher = ability({"friend_ahead_faints", "friend_faints"}, note),
    }
    local result = resolve({pet("hero", 9, 9), pet("tiger", 3, 9, nil, 3), pet("tiger", 1, 9, nil, 2)},
        {pet("victim", 4, 1), pet("watcher", 2, 1)}, catalog)
    assert(log[1] == "hero:1:victim" and log[2] == "hero:3:victim")
    local expected = {before_attack = 2, attacks = 2, after_attack = 2, hurt = 2, knock_out = 2,
        faint = 1, friend_ahead_attacks = 1, friend_ahead_faints = 1, friend_faints = 1}
    for _, e in ipairs(events(result, "skill", function(e) return e.strike == 1 end)) do
        assert(expected[e.trigger] and expected[e.trigger] > 0, e.trigger)
        expected[e.trigger] = expected[e.trigger] - 1
        if e.copied then assert(e.id == "hero" and e.level == 3 and e.tiger_uid) end
    end
    for trigger, count in pairs(expected) do assert(count == 0, trigger) end
    local first_seq = {}
    for _, event in ipairs(result.events) do
        if event.strike == 1 then
            local name = event.trigger or event.type
            first_seq[name] = first_seq[name] or event.seq
        end
    end
    assert(first_seq.before_attack < first_seq.attacks and first_seq.attacks < first_seq.damage)
    assert(first_seq.damage < first_seq.after_attack and first_seq.after_attack < first_seq.hurt
        and first_seq.hurt < first_seq.knock_out)
    local faint = events(resolve({pet("victim", 1, 1), pet("tiger", 1, 9, nil, 3)},
        {pet("foe", 2, 1)}, catalog), "skill", function(e) return e.trigger == "faint" end)
    assert(#faint == 2 and faint[2].copied and faint[2].level == 3)
end)

test("context positioning, selectors, transformation, swallow and replay payload snapshots", function()
    local source = {id = "whale", base_atk = 3, base_hp = 5, temp_atk = 4, temp_hp = 2, xp = 2,
        copied_id = "copy", triggers_used = 1}
    local result = resolve({pet("front", 1, 1), source, pet("rear", 1, 1)},
        {pet("enemy_front", 1, 5), pet("enemy_back", 2, 1)}, {
        copy = ability("start_of_battle", function(ctx, whale, level)
            assert(level == 2 and whale.attack == 7 and whale.health == 7 and whale.triggers_used == 1)
            assert(ctx:ahead().id == "front" and ctx:behind().id == "rear" and #ctx:allies() == 2)
            assert(ctx:first_enemy() == ctx:highest_hp_enemy() and ctx:last_enemy() == ctx:lowest_hp_enemy())
            local swallowed = ctx:swallow(ctx:ahead())
            assert(swallowed.id == "front" and whale.slot == 2)
            local rear = ctx:behind()
            local uid = rear.uid
            ctx:emit("snipe", whale, {target = rear})
            ctx:transform(rear, "changed")
            assert(rear.uid == uid and rear.id == "changed" and rear.attack == 50)
            ctx:set_perk(rear, "bread")
            ctx:summon(swallowed)
        end),
        changed = {attack = 80, health = 12},
    })
    assert(events(result, "snipe")[1].target.id == "rear")
    assert(events(result, "swallow")[1].board.player[1].swallowed.id == "front")
    local summon = events(result, "summon")[1]
    assert(ids(summon.board.player) == "whale,front,changed" and summon.board.player[3].perk == "bread")
    assert(source.swallowed == nil)
end)

test("stats clamp without integer overflow and health can reach zero", function()
    local result = resolve({pet("cap", math.maxinteger, 3), pet("floor", -9, -4)},
        {pet("foe", 50, 1)}, {cap = ability("start_of_battle", function(ctx, unit)
            ctx:buff(unit, math.maxinteger, math.maxinteger)
            ctx:buff(ctx:behind(), -math.maxinteger, -math.maxinteger)
        end)})
    local buff = events(result, "buff")
    assert(buff[1].board.player[1].attack == 50 and buff[1].board.player[1].health == 50)
    assert(buff[2].board.player[2].attack == 1 and buff[2].board.player[2].health == 1)
    assert(first_damage(result, "cap").health == 0 and result.outcome == "win")
    assert(first_damage(result, "foe").health == 0)
end)

test("recursive hurt and immediate summon reactions stop at 256 triggers", function()
    local result = resolve({pet("loop", 2, 2)}, {pet("start", 1, 2)}, {
        start = ability("start_of_battle", function(ctx) ctx:damage(ctx:first_enemy(), 1) end),
        loop = ability("hurt", function(ctx, unit) ctx:buff(unit, 0, 1); ctx:damage(unit, 1) end),
    })
    assert(result.status == "trigger_limit" and result.outcome == "draw" and result.triggers == 256)
    result = resolve({pet("nest", 2, 2), pet("loop", 1, 2)}, {pet("foe", 1, 2)}, {
        nest = ability("start_of_battle", function(ctx) ctx:summon("token", 1, 1) end),
        loop = ability("friend_summoned", function(ctx, _, _, unit)
            ctx:swallow(unit)
            ctx:summon("token", 1, 1)
        end),
    })
    assert(result.status == "trigger_limit" and result.triggers == 256 and result.strikes == 0)
end)

test("strike fuse stops a long fight at 256 even with trigger budget remaining", function()
    local team = {pet("reviver", 1, 50)}
    for i = 2, 5 do team[i] = pet("wall", 1, 50) end
    local result = resolve(team, team, {reviver = ability("faint", function(ctx) ctx:summon("wall", 1, 50) end)})
    assert(result.status == "strike_limit" and result.outcome == "draw")
    assert(result.strikes == 256 and result.triggers == 2 and #result.remaining.player == 1)
end)

assert(#failures == 0, table.concat(failures, "\n"))
if arg[1] == "--events" then
    print(replay)
else
    print(("Turtle engine: %d tests passed, full battle %.2f ms"):format(checked, milliseconds))
end
