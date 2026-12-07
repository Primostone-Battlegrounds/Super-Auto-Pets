-- Pure-Lua real-play tracker for the 5 Lv.4 Miliastra native achievements.
-- Matches platform/achievement-config.json (SSOT).
-- Dot-call facade (0 cross-script warnings), Lua 5.3/5.4 compatible.
-- NEVER renders fake achievement popups: only deduplicates and emits AP_AchievementUnlock(slotIndex).
local M = {}

M.SLOTS = {
    {slot = 1, serial = 2, key = "first_clash", name = "初次交锋", description = "完成首次有效战斗", threshold = 1},
    {slot = 2, serial = 3, key = "growing_pal", name = "成长的伙伴", description = "首次将任意动物升至3级", threshold = 1},
    {slot = 3, serial = 4, key = "unstoppable_5", name = "势不可挡", description = "单人竞技场单局取得5胜", threshold = 1},
    {slot = 4, serial = 5, key = "arena_champion", name = "十战之巅", description = "单人竞技场10胜夺冠", threshold = 1},
    {slot = 5, serial = 6, key = "last_standing", name = "最后的赢家", description = "八人锦标赛取得第1名", threshold = 1},
}

M.BY_KEY = {}
M.BY_SLOT = {}
for _, def in ipairs(M.SLOTS) do
    M.BY_KEY[def.key] = def
    M.BY_SLOT[def.slot] = def
end

local RETRY_DELAY = 1
local REAL_MODES = {arena = true, solo_room = true, friend_duel = true}
local REAL_AUTHORITIES = {local_arena = true, local_solo_room = true, server = true}

local function has_level_three_pet(list)
    if type(list) ~= "table" then return false end
    for slot = 1, 5 do
        local unit = list[slot]
        if type(unit) == "table" and not unit.empty and (tonumber(unit.level) or 0) >= 3 then
            return true
        end
    end
    return false
end

local function is_real_play_context(ctx)
    if type(ctx) ~= "table" then return false end
    if ctx.real_play == false or ctx.is_replay == true or ctx.is_preview == true then return false end
    if ctx.screen == "petpedia" then return false end
    local mode = ctx.mode or (ctx.settlement and ctx.settlement.mode) or (ctx.hud and ctx.hud.mode)
    if not REAL_MODES[mode] then return false end
    local authority = ctx.authority or (ctx.settlement and ctx.settlement.authority) or (ctx.hud and ctx.hud.authority)
    if authority ~= nil and not REAL_AUTHORITIES[authority] then return false end
    return true
end

function M.new(opts)
    opts = opts or {}
    local emit = type(opts.emit) == "function" and opts.emit or function() end
    local on_emit_error = opts.on_emit_error
    -- Numeric entries are the earliest dispatch time. Strings mark in-flight and dispatched slots.
    local slots = {}

    local function queue_slot(slot)
        slots[slot] = slots[slot] or 0
    end

    local api = {}

    function api.retry_pending(now, emitted)
        now = now or 0
        for _, def in ipairs(M.SLOTS) do
            local slot = def.slot
            local due = slots[slot]
            if type(due) == "number" and now >= due then
                slots[slot] = "sending"
                local ok, result = pcall(emit, slot, def)
                local accepted = ok and result ~= false
                if slots[slot] == "sending" then
                    -- A non-false result only records local dispatch for this session.
                    slots[slot] = accepted and "unlocked" or now + RETRY_DELAY
                end
                if accepted and emitted then emitted[#emitted + 1] = slot end
                if not ok and on_emit_error then on_emit_error(slot, result) end
            end
        end
    end

    function api.is_unlocked(key_or_slot)
        local def = type(key_or_slot) == "number" and M.BY_SLOT[key_or_slot] or M.BY_KEY[key_or_slot]
        return def ~= nil and slots[def.slot] == "unlocked"
    end

    function api.unlocked_slots()
        local out = {}
        for i = 1, #M.SLOTS do
            if slots[i] == "unlocked" then out[#out + 1] = i end
        end
        return out
    end

    function api.reset()
        slots = {}
    end

    function api.evaluate(ctx, now)
        if not is_real_play_context(ctx) then return {} end

        local mode = ctx.mode or (ctx.settlement and ctx.settlement.mode) or (ctx.hud and ctx.hud.mode)
        local settlement = ctx.settlement
        local hud = ctx.hud
        local completed_battles = tonumber(ctx.completed_battles) or 0

        -- 1. first_clash: complete first valid real battle (round-1 guided play counts; bye/replay/preview excluded).
        local settled_clash = ctx.screen == "settlement" and type(settlement) == "table" and settlement.bye ~= true
        if completed_battles >= 1 or settled_clash then
            queue_slot(1)
        end

        -- 2. growing_pal: first time any real team pet reaches Lv.3.
        local shop_team = ctx.team or (ctx.shop and (ctx.shop.team or ctx.shop.team_slots))
        local settle_team = settlement and (settlement.lineup_snapshot or settlement.surviving_team)
        if has_level_three_pet(shop_team) or has_level_three_pet(settle_team) then
            queue_slot(2)
        end

        -- 3. unstoppable_5: reach 5 wins in a single Arena run.
        local arena_wins = 0
        if mode == "arena" then
            local sw = settlement and settlement.mode == "arena" and (tonumber(settlement.wins) or 0) or 0
            local hw = hud and hud.mode == "arena" and (tonumber(hud.wins) or 0) or 0
            arena_wins = math.max(sw, hw)
            if arena_wins >= 5 then
                queue_slot(3)
            end
        end

        -- 4. arena_champion: achieve genuine 10-win Arena championship.
        if mode == "arena" and type(settlement) == "table" and settlement.mode == "arena" then
            if settlement.ended == true and (settlement.victory == true or (tonumber(settlement.wins) or 0) >= 10) then
                queue_slot(4)
            end
        end

        -- 5. last_standing: achieve 1st place in Solo 8-Player Battle Royale.
        if mode == "solo_room" and type(settlement) == "table" and settlement.mode == "solo_room" then
            if settlement.ended == true and settlement.victory == true and settlement.place == 1 then
                queue_slot(5)
            end
        end

        local emitted = {}
        api.retry_pending(now, emitted)
        return emitted
    end

    function api.evaluate_vm(vm, extra, now)
        if type(vm) ~= "table" then return {} end
        local ctx = {
            screen = vm.screen,
            mode = vm.mode,
            authority = (vm.hud and vm.hud.authority) or (vm.settlement and vm.settlement.authority),
            is_replay = vm.is_replaying_battle == true,
            is_preview = false,
            completed_battles = vm.completed_battles or 0,
            shop = vm.shop,
            settlement = vm.settlement,
            hud = vm.hud,
        }
        if type(extra) == "table" then
            for k, v in pairs(extra) do ctx[k] = v end
        end
        return api.evaluate(ctx, now)
    end

    return api
end

return M
