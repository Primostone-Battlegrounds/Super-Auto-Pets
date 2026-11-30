-- Authoritative mode session adapter (Arena / 1v1 Duel / 8-Player Room), standings, and settlement ViewModels.
local run_mod = require("autopets.turtle.run")
local mp_mod = require("autopets.turtle.multiplayer")

local adapter = {}

adapter.MODES = {
    {id = "arena", title = "单人竞技场", subtitle = "10 胜夺冠 · 5 命容错 · 异步镜像对决", seats = 1},
    {id = "duel", title = "好友 1v1 决斗", subtitle = "双人实时私密商店 · 5 命决胜 · 支持人机陪练", seats = 2},
    {id = "room", title = "八人吃鸡锦标赛", subtitle = "8 席淘汰排名 · 实时榜单 · 策略机器人补位", seats = 8},
}

adapter.GUIDE_STEPS = {
    "1. 购买与站位：每回合获得 10 金币，购入宠物并拖拽调整 1~5 号位（1 号位最先交锋）。",
    "2. 合并升星：将同类宠物合并累计经验升至 Lv2/Lv3，技能倍增并解锁高一阶升级奖励。",
    "3. 食物与装备：单点食物喂给指定友军，沙拉/寿司/披萨与罐头自动生效；可冻结货位留到下回合。",
    "4. 自动战斗：点击出战后全自动结算，支持 1x/2x/3x 倍速、暂停、逐拍回看与跳过直达结算。",
}

adapter.OUTCOME_LABELS = {
    win = "本轮胜利", loss = "本轮落败", draw = "本轮平局", bye = "本轮轮空",
}

local BOT_STYLES = {"召唤流机器人", "养成流机器人", "狙击流机器人", "均衡流机器人"}

function adapter.seat_name(seat_info, my_seat, player_name)
    if seat_info.seat == my_seat then return player_name or "我" end
    if seat_info.kind == "human" then return "好友 " .. tostring(seat_info.seat) .. " 号" end
    return string.format("%s #%d", BOT_STYLES[(seat_info.seat - 1) % #BOT_STYLES + 1], seat_info.seat)
end

function adapter.find_seat(seats, index)
    for _, s in ipairs(seats or {}) do
        if s.seat == index then return s end
    end
end

function adapter.build_standings(pub, my_seat, player_name)
    if not pub or not pub.seats then return {} end
    local rows = {}
    for _, s in ipairs(pub.seats) do
        rows[#rows + 1] = {
            seat = s.seat, name = adapter.seat_name(s, my_seat, player_name),
            is_self = s.seat == my_seat, kind = s.kind, lives = s.lives, wins = s.wins,
            place = s.place, active = s.active == true, ready = s.ready == true,
            byes = s.byes or 0, outcome = s.outcome, opponent = s.opponent,
            elimination_reason = s.elimination_reason, disconnected = s.disconnected == true,
        }
    end
    table.sort(rows, function(a, b)
        if a.active ~= b.active then return a.active end
        if a.place and b.place and a.place ~= b.place then return a.place < b.place end
        if a.lives ~= b.lives then return a.lives > b.lives end
        if a.wins ~= b.wins then return a.wins > b.wins end
        return a.seat < b.seat
    end)
    for i, row in ipairs(rows) do row.rank = row.place or i end
    return rows
end

function adapter.create(mode, seed, player_id, catalog, engine, opts)
    opts = opts or {}
    local grace = opts.grace_seconds or 30
    local ses = {
        mode = mode, seed = seed, player_id = player_id, opts = opts,
        waiting_opponent = false, room_clock = 0,
    }
    if mode == "arena" then
        ses.ghost_pool = opts.ghost_pool or mp_mod.new_ghost_pool(seed, catalog)
        ses.run = run_mod.new(seed, catalog, engine, {
            ghosts = ses.ghost_pool, damage_mode = opts.damage_mode or "flat",
        })
    elseif mode == "duel" then
        local room = mp_mod.new_room(seed, {
            seats = 2, starting_lives = opts.starting_lives or 5,
            grace_seconds = grace, on_timeout = "bot_takeover", catalog = catalog,
        })
        ses.seat = assert(room:join(player_id))
        ses.opponent_id = opts.opponent_id or "rival_bot"
        ses.remote_opponent = opts.remote_opponent == true
        assert(room:join(ses.opponent_id))
        assert(room:start())
        if not ses.remote_opponent then
            assert(room:disconnect(2, 0))
            assert(room:advance_clock(grace))
            ses.room_clock = grace
        end
        ses.room = room
    elseif mode == "room" then
        local room = mp_mod.new_room(seed, {
            seats = 8, starting_lives = opts.starting_lives or 5,
            grace_seconds = grace, on_timeout = "bot_takeover", catalog = catalog,
        })
        ses.seat = assert(room:join(player_id))
        for _, pid in ipairs(opts.human_players or {}) do
            if pid ~= player_id then room:join(pid) end
        end
        assert(room:start())
        ses.room = room
    else
        return nil, "invalid_mode"
    end
    return ses
end

function adapter.room_snapshot(ses)
    if not ses then return nil end
    if ses.remote_snapshot then return ses.remote_snapshot end
    if ses.room then return ses.room:snapshot(ses.player_id) end
    return nil
end

function adapter.shop_snapshot(ses)
    if not ses then return nil end
    if ses.mode == "arena" then return ses.run:snapshot().shop end
    local snap = adapter.room_snapshot(ses)
    return snap and snap.shop or nil
end

function adapter.is_ended(ses)
    if not ses then return true end
    if ses.mode == "arena" then return ses.run.phase == "ended" end
    local snap = adapter.room_snapshot(ses)
    if not snap then return true end
    return snap.phase == "ended" or snap.active == false
end

function adapter.apply_shop(ses, action, cmd)
    if not ses then return nil, "wrong_phase" end
    if ses.mode == "arena" then
        if ses.run.phase ~= "preparation" then return nil, "wrong_phase" end
        if action == "buy" then return ses.run:shop_action("buy", cmd.offer, cmd.target, cmd.reward)
        elseif action == "combine" then return ses.run:shop_action("combine", cmd.offer, cmd.target, cmd.reward)
        elseif action == "merge" then return ses.run:shop_action("merge", cmd.from, cmd.to)
        elseif action == "sell" then return ses.run:shop_action("sell", cmd.target)
        elseif action == "move" then return ses.run:shop_action("move", cmd.from, cmd.to)
        elseif action == "reroll" then return ses.run:shop_action("reroll")
        elseif action == "feed" then return ses.run:shop_action("feed", cmd.offer, cmd.target)
        elseif action == "freeze" then return ses.run:shop_action("freeze", cmd.kind, cmd.offer, cmd.frozen) end
        return nil, "invalid_action"
    end
    local snap = ses.room:snapshot(ses.player_id)
    if not snap or snap.phase ~= "preparation" then return nil, "wrong_phase" end
    local req_cmd = {action = action}
    for k, v in pairs(cmd or {}) do req_cmd[k] = v end
    return ses.room:request(ses.player_id, {
        round = snap.round, sequence = snap.next_sequence, action = "shop", command = req_cmd,
    })
end

function adapter.build_settlement(ses, battle_ctrl, player_name, bye_flag)
    local final_board = battle_ctrl:has_battle() and battle_ctrl:final_board() or {player = {}, enemy = {}}
    if ses.mode == "arena" then
        local snap = ses.run:snapshot()
        local outcome = snap.battle and snap.battle.outcome or "draw"
        local ended = snap.phase == "ended"
        local title = ended and (snap.wins >= 10 and "十胜夺冠！" or "征程结束") or adapter.OUTCOME_LABELS[outcome]
        return {
            mode = "arena", round = snap.round, outcome = outcome,
            outcome_label = adapter.OUTCOME_LABELS[outcome] or tostring(outcome),
            final_title = title, bye = false, ended = ended, victory = ended and snap.wins >= 10,
            wins = snap.wins, max_wins = 10, lives = snap.lives, max_lives = 5,
            place = ended and (snap.wins >= 10 and 1 or nil) or nil,
            surviving_team = final_board.player, enemy_surviving_team = final_board.enemy,
            standings = {}, can_replay_battle = battle_ctrl:has_battle(),
            can_next_round = not ended, can_fast_forward = false, can_restart = true,
        }
    end
    local snap = adapter.room_snapshot(ses)
    local me = adapter.find_seat(snap.seats, snap.seat) or {}
    local outcome = bye_flag and "bye" or me.outcome or "draw"
    local standings = adapter.build_standings(snap, snap.seat, player_name)
    local room_ended = snap.phase == "ended"
    local player_ended = room_ended or snap.active == false
    local title = player_ended
        and (snap.place == 1 and (ses.mode == "duel" and "1v1 决斗获胜！" or "大吉大利 · 吃鸡夺冠！")
            or string.format("止步第 %d 名", snap.place or #standings))
        or adapter.OUTCOME_LABELS[outcome]
    return {
        mode = ses.mode, round = snap.round, outcome = outcome,
        outcome_label = adapter.OUTCOME_LABELS[outcome] or tostring(outcome),
        final_title = title, bye = outcome == "bye", ended = player_ended,
        room_ended = room_ended, victory = player_ended and snap.place == 1,
        wins = me.wins or 0, lives = snap.lives or 0, max_lives = ses.room and ses.room.starting_lives or 5,
        place = snap.place, winner_seat = snap.winner, reason = snap.reason,
        surviving_team = outcome == "bye" and {} or final_board.player,
        enemy_surviving_team = outcome == "bye" and {} or final_board.enemy,
        standings = standings, can_replay_battle = outcome ~= "bye" and battle_ctrl:has_battle(),
        can_next_round = not player_ended, can_fast_forward = player_ended and not room_ended, can_restart = true,
    }
end

function adapter.build_hud(ses, shop_vm, player_name)
    if not ses then return nil, {} end
    if ses.mode == "arena" then
        local snap = ses.run:snapshot()
        return {
            mode = "arena", round = snap.round, tier = snap.shop.tier, gold = snap.shop.gold,
            wins = snap.wins, max_wins = 10, lives = snap.lives, max_lives = 5, capacity = 1,
        }, {}
    end
    local snap = adapter.room_snapshot(ses)
    local me = snap and adapter.find_seat(snap.seats, snap.seat) or {}
    local standings = adapter.build_standings(snap, snap and snap.seat, player_name)
    local alive = 0
    for _, row in ipairs(standings) do if row.active then alive = alive + 1 end end
    return {
        mode = ses.mode, round = snap and snap.round or 1, tier = shop_vm and shop_vm.tier or 1,
        gold = shop_vm and shop_vm.gold or 0, wins = me.wins or 0, lives = snap and snap.lives or 0,
        max_lives = ses.room and ses.room.starting_lives or 5, place = snap and snap.place,
        alive_count = alive, capacity = snap and snap.capacity or 2, disconnected = me.disconnected == true,
    }, standings
end

return adapter
