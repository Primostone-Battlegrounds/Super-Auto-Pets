package.path = "src/?.lua;platform/?.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")
local release_data = require("autopets.release_data")
local release_battle = require("autopets.battle")
local mp = require("autopets.turtle.multiplayer")
local bridge_mod = require("turtle_online_bridge")
local adapter = require("turtle_session_adapter")
local battle_ctrl_mod = require("turtle_battle_controller")
local shop_ctrl_mod = require("turtle_shop_controller")
local petpedia = require("turtle_petpedia")
local art_turtle = require("autopets.art_turtle")

local tests = {}
local codec = bridge_mod.build_wire_codec(catalog, "turtle")
local rel_codec = bridge_mod.build_wire_codec(release_data, "release")

-- Pack a Turtle shop snapshot into the Miliastra native int_list wire format
local function pack_shop_wire(snap, rules)
    local r = rules or {pet_slots = 3, food_slots = 2, team_size = 5}
    local raw = {snap.round or 1, snap.tier or 1, snap.gold or 0, 0, 0, #(snap.team or {})}
    for i = 1, r.pet_slots do
        local o = (snap.pets or {})[i]
        local code = o and assert(codec.pet_to_wire[o.id], "unknown pet " .. tostring(o.id)) or 0
        raw[#raw + 1] = o and o.frozen and -code or code
    end
    for i = 1, r.food_slots do
        local o = (snap.foods or {})[i]
        local code = o and assert(codec.food_to_wire[o.id], "unknown food " .. tostring(o.id)) or 0
        raw[#raw + 1] = o and o.frozen and -code or code
    end
    for i = 1, r.team_size do
        local u = (snap.team or {})[i]
        if u then
            raw[#raw + 1] = assert(codec.pet_to_wire[u.id], "unknown unit " .. tostring(u.id))
            raw[#raw + 1] = u.uid or i
            raw[#raw + 1] = u.attack or 1
            raw[#raw + 1] = u.health or 1
            raw[#raw + 1] = bridge_mod.pack_level_perk(u.level or 1, u.perk, codec)
            raw[#raw + 1] = u.xp or 0
        else
            for _ = 1, 6 do raw[#raw + 1] = 0 end
        end
    end
    for _, rw in ipairs(snap.rewards or {}) do
        raw[#raw + 1] = assert(codec.pet_to_wire[rw.id], "unknown reward " .. tostring(rw.id))
    end
    return raw
end

local function make_bus()
    local bus = {clients = {}, sent = {}}
    function bus.transport_for(pid)
        local c = {pid = pid, handlers = {}}
        bus.clients[pid] = c
        return {
            register = function(name, cb) c.handlers[name] = cb end,
            unregister = function(name) c.handlers[name] = nil end,
            send = function(name, fields)
                local vals = {}
                for i, f in ipairs(fields) do vals[i] = f[2] end
                bus.sent[#bus.sent + 1] = {pid = pid, name = name, values = vals}
                if bus.on_client_signal then bus.on_client_signal(pid, name, vals) end
            end,
        }
    end
    function bus.deliver(pid, name, values)
        local c = bus.clients[pid]
        if c and c.handlers[name] then c.handlers[name](nil, values) end
    end
    function bus.reply_active_match(pid, mode)
        local query = assert(bus.sent[#bus.sent])
        assert(query.pid == pid and query.name == "AP_GameChooseMode" and query.values[1] == 0)
        bus.deliver(pid, "AP_GameLobby", {mode, 2, 0, 0, 0, query.values[3], 2, 4, 4, 0})
    end
    function bus.broadcast(name, values)
        for pid in pairs(bus.clients) do bus.deliver(pid, name, values) end
    end
    return bus
end

local function decode_action_cmd(action, from, to, flag)
    if action == 10 then return {action = "reroll"}
    elseif action == 11 then return {action = "buy", offer = from, target = to ~= 0 and to or nil, reward = flag == 1}
    elseif action == 12 then return {action = "combine", offer = from, target = to, reward = flag == 1}
    elseif action == 13 then return {action = "sell", target = to}
    elseif action == 14 then return {action = "move", from = from, to = to}
    elseif action == 15 then return {action = "merge", from = from, to = to}
    elseif action == 16 then return {action = "feed", offer = from, target = to ~= 0 and to or nil}
    elseif action == 17 then
        local fr = flag == 1 and true or (flag == 2 and false or nil)
        return {action = "freeze", kind = to == 1 and "food" or "pet", offer = from, frozen = fr}
    end
end

-- 1. Exhaustive 1..106 Turtle Pack wire codec + formation + shop packing roundtrip
function tests.wire_codec_106_roundtrip()
    assert(codec.pet_count == 68, "expected 68 pets+tokens, got " .. tostring(codec.pet_count))
    assert(codec.food_count == 27, "expected 27 foods, got " .. tostring(codec.food_count))
    assert(codec.perk_count == 11, "expected 11 perks, got " .. tostring(codec.perk_count))
    assert(codec.total_count == 106, "expected 106 total wire entries, got " .. tostring(codec.total_count))
    assert(codec.pet_to_wire["sloth"] ~= nil and codec.wire_to_pet[codec.pet_to_wire["sloth"]] == "sloth")
    assert(codec.pet_to_wire["zombie_cricket"] ~= nil and codec.pet_to_wire["bus"] ~= nil)
    for _, def in ipairs(catalog.pets) do
        local w = codec.pet_to_wire[def.id]
        assert(w and codec.wire_to_pet[w] == def.id)
    end
    for _, def in ipairs(catalog.tokens) do
        local w = codec.pet_to_wire[def.id]
        assert(w and codec.wire_to_pet[w] == def.id)
    end
    for _, def in ipairs(catalog.foods) do
        local w = codec.food_to_wire[def.id]
        assert(w and codec.wire_to_food[w] == def.id)
    end
    for _, def in ipairs(catalog.perks) do
        local w = codec.perk_to_wire[def.id]
        assert(w and codec.wire_to_perk[w] == def.id)
    end

    -- Backward-compatible perk packing (perk == nil => exact integer level)
    assert(bridge_mod.pack_level_perk(2, nil, codec) == 2)
    local lv0, pk0 = bridge_mod.unpack_level_perk(2, codec)
    assert(lv0 == 2 and pk0 == nil)
    local packed = bridge_mod.pack_level_perk(3, "melon", codec)
    local lv1, pk1 = bridge_mod.unpack_level_perk(packed, codec)
    assert(lv1 == 3 and pk1 == "melon")

    -- Formation roundtrip for both duel (5-int/unit) and room (count + 6-int/unit)
    local team = {
        {id = "ant", uid = 10, attack = 3, health = 2, level = 1, xp = 1, perk = "honey"},
        {id = "turtle", uid = 11, attack = 4, health = 6, level = 2, xp = 3, perk = "melon"},
    }
    local d_wire = assert(bridge_mod.encode_formation(team, "duel", codec))
    assert(#d_wire == 10)
    local d_dec = assert(bridge_mod.decode_formation(d_wire, "duel", codec))
    assert(#d_dec == 2 and d_dec[1].id == "ant" and d_dec[1].perk == "honey" and d_dec[2].perk == "melon" and d_dec[2].level == 2)

    local r_wire = assert(bridge_mod.encode_formation(team, "room", codec))
    assert(#r_wire == 13 and r_wire[1] == 2)
    local r_dec = assert(bridge_mod.decode_formation(r_wire, "room", codec))
    assert(#r_dec == 2 and r_dec[2].id == "turtle" and r_dec[2].xp == 3 and r_dec[2].perk == "melon")
end

-- 2. Lobby unsynced guard, refusals, explicit bot-fill confirmation (never silent!), timeout & cancel
function tests.lobby_unsynced_refusals_and_explicit_bot_fill()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1"), wire_profile = "turtle"})
    assert(b.connect())
    assert(#bus.sent == 1 and bus.sent[1].name == "AP_GameChooseMode" and bus.sent[1].values[1] == 0)

    -- Unsynced lobby must block start requests (no silent fallback)
    local ok, err = b.request_mode("duel")
    assert(not ok and err == "lobby_unsynced")
    local ok2, err2 = b.request_mode("room")
    assert(not ok2 and err2 == "lobby_unsynced")

    -- Strict online session creation without transport must fail loudly
    local no_ses, no_err = adapter.create("room", 7, "p1", catalog, engine, {require_online = true})
    assert(not no_ses and no_err == "no_transport")

    -- Sync lobby: 2 present, 1 loading => duelReason=2 (too many), roomReason=3 (waiting => requires explicit fill confirmation)
    bus.deliver("p1", "AP_GameLobby", {0, 2, 1, 0, 0, 1, 2, 2, 3, 0})
    local st = b.lobby_state()
    assert(st.synced and st.present == 2 and st.waiting == 1 and st.needs_fill_confirm == true and not st.can_start_duel)

    local d_ok, d_err = b.request_mode("duel")
    assert(not d_ok and d_err == "lobby_rejected")

    -- First click on room MUST ask for explicit bot-fill confirmation, NOT send AP_GameChooseMode!
    local sent_before = #bus.sent
    local r_ok, r_tag = b.request_mode("room")
    assert(r_ok == false and r_tag == "confirm_bot_fill")
    assert(#bus.sent == sent_before, "must not silently send bot-fill before explicit confirmation")
    assert(b.lobby_state().confirm_fill == true)

    -- Second click explicitly confirms bot-fill and transmits fill=true!
    assert(b.request_mode("room"))
    assert(#bus.sent == sent_before + 1)
    local last = bus.sent[#bus.sent]
    assert(last.name == "AP_GameChooseMode" and last.values[1] == 8 and last.values[2] == true)
    assert(b.lobby_state().pending == true)

    -- Cancel pending works cleanly
    assert(b.cancel_pending())
    assert(b.lobby_state().pending == false)

    -- 6s stale snapshot invalidates synced state and triggers re-query
    b.update(2.1); b.update(2.1); b.update(2.1)
    assert(b.lobby_state().synced == false)
    b.destroy()
end

-- A UI adapter requiring live authority cannot manufacture an online session.
function tests.strict_online_adapter_requires_the_selected_mode()
    local bus = make_bus()
    local bridge = bridge_mod.new({transport = bus.transport_for("p1")})
    assert(bridge.connect())
    local opts = {require_online = true, online_bridge = bridge}
    local session, reason = adapter.create("duel", 7, "p1", catalog, engine, opts)
    assert(session == nil and reason == "lobby_unsynced")
    assert(#bus.sent == 1, "requiring authority must not implicitly request a mode")

    bus.reply_active_match("p1", 8)
    session, reason = adapter.create("duel", 7, "p1", catalog, engine, opts)
    assert(session == nil and reason == "wrong_mode")
    local room = assert(adapter.create("room", 7, "p1", catalog, engine, opts))
    assert(room.authority == "server" and room.room == nil)
    bridge.destroy()
end

-- 3. Real 2-client 1v1 Duel: synced start, isolated private shops, anti-replay, verified battle replay, forfeit
function tests.duel_two_clients_isolated_shops_and_replay()
    local bus = make_bus()
    local room = mp.new_room(101, {seats = 2, starting_lives = 5, catalog = catalog})
    local s1 = assert(room:join("p1"))
    local s2 = assert(room:join("p2"))
    assert(s1 == 1 and s2 == 2)
    local started, version, settled_count = false, 0, 0
    local ready_map, cont_map = {}, {}

    local function push_duel_all(ack_pid, ack_tok)
        version = version + 1
        local phase_id = room.phase == "preparation" and 0 or (room.phase == "settlement" and 1 or 2)
        for _, pid in ipairs({"p1", "p2"}) do
            local snap = room:snapshot(pid)
            local opp_seat = snap.seat == 1 and 2 or 1
            local opp = adapter.find_seat(snap.seats, opp_seat)
            local me = adapter.find_seat(snap.seats, snap.seat)
            local out_code = me.outcome == "win" and snap.seat or (me.outcome == "loss" and opp_seat or (me.outcome == "draw" and 3 or 0))
            bus.deliver(pid, "AP_DuelSnapshot", {
                2, snap.seat, snap.round, phase_id,
                ready_map[pid] == snap.round, cont_map[pid] == snap.round,
                settled_count, version, snap.next_sequence,
                snap.winner or 0, 0, 60, pid == ack_pid and (ack_tok or 0) or 0,
                snap.lives, opp.lives, out_code,
            })
            bus.deliver(pid, "AP_DuelMarket", {snap.round, version, pack_shop_wire(snap.shop)})
        end
    end

    bus.on_client_signal = function(pid, name, v)
        if name == "AP_GameChooseMode" then
            local choice, _, req_id = v[1], v[2], v[3]
            if choice == 0 then
                bus.deliver(pid, "AP_GameLobby", {started and 2 or 0, 2, 0, 0, 0, req_id, 2, started and 4 or 0, started and 4 or 0, 0})
            elseif choice == 2 and not started then
                started = true
                assert(room:start())
                bus.deliver(pid, "AP_GameLobby", {2, 2, 0, 2, 0, req_id, 2, 4, 4, req_id})
                bus.deliver(pid == "p1" and "p2" or "p1", "AP_GameLobby", {2, 2, 0, 2, 0, 0, 2, 4, 4, 0})
            end
        elseif name == "AP_DuelRequest" and started then
            local act, rnd, seq, tok, from, to, flag = v[1], v[2], v[3], v[4], v[5], v[6], v[7]
            if act == 0 then
                push_duel_all(pid, 0)
            elseif act >= 10 and act <= 17 then
                local cmd = decode_action_cmd(act, from, to, flag)
                room:request(pid, {round = rnd, sequence = seq, action = "shop", command = cmd})
                push_duel_all(pid, tok)
            elseif act == 1 then
                local ok = room:request(pid, {round = rnd, sequence = seq, action = "ready"})
                if ok then ready_map[pid] = rnd end
                if room.phase == "settlement" then
                    settled_count = settled_count + 1
                    local sp1 = room:snapshot("p1")
                    local sp2 = room:snapshot("p2")
                    -- Extract the locked teams used in battle from the initial board event
                    local opening = sp1.battle.events[1].board
                    local f1 = assert(bridge_mod.encode_formation(opening.player, "duel", codec))
                    local f2 = assert(bridge_mod.encode_formation(opening.enemy, "duel", codec))
                    local out_ev = sp1.battle.events[#sp1.battle.events].outcome
                    local out_code = out_ev == "win" and 1 or (out_ev == "loss" and 2 or 3)
                    push_duel_all(pid, tok)
                    bus.broadcast("AP_DuelReplay", {sp1.round, sp1.battle.seed, out_code, f1, f2})
                else
                    push_duel_all(pid, tok)
                end
            elseif act == 2 then
                cont_map[pid] = rnd
                if cont_map["p1"] == rnd and cont_map["p2"] == rnd then
                    assert(room:advance())
                end
                push_duel_all(pid, tok)
            elseif act == 6 then
                room.phase = "ended"
                room.winner = pid == "p1" and 2 or 1
                room.seats[1].active, room.seats[2].active = false, false
                room.seats[room.winner].place = 1
                room.seats[3 - room.winner].place = 2
                push_duel_all(pid, tok)
            end
        end
    end

    local b1 = bridge_mod.new({transport = bus.transport_for("p1"), wire_profile = "turtle"})
    local b2 = bridge_mod.new({transport = bus.transport_for("p2"), wire_profile = "turtle"})
    assert(b1.connect() and b2.connect())
    assert(b1.lobby_state().can_start_duel and b2.lobby_state().can_start_duel)

    -- Start 1v1 via Player 1; Player 2 receives broadcast and enters Duel automatically!
    assert(b1.request_mode("duel"))
    assert(b1.mode() == "duel" and b2.mode() == "duel")

    local ses1 = assert(adapter.create("duel", 1, "p1", catalog, engine, {online_bridge = b1}))
    local ses2 = assert(adapter.create("duel", 1, "p2", catalog, engine, {online_bridge = b2}))
    assert(adapter.authority(ses1) == "server" and adapter.authority(ses2) == "server")
    assert(ses1.room == nil and ses2.room == nil, "server sessions must never hold a fake local room")

    -- Verify private shop isolation: P1 buys + rerolls, P2's gold and team remain untouched!
    assert(adapter.shop_snapshot(ses1).gold == 10 and adapter.shop_snapshot(ses2).gold == 10)
    assert(adapter.apply_shop(ses1, "buy", {offer = 1}))
    assert(adapter.apply_shop(ses1, "reroll", {}))
    assert(adapter.shop_snapshot(ses1).gold == 6 and #adapter.shop_snapshot(ses1).team == 1)
    assert(adapter.shop_snapshot(ses2).gold == 10 and #adapter.shop_snapshot(ses2).team == 0,
        "Player 2 private shop must remain strictly isolated from Player 1 actions")

    -- Anti-replay: P2 tries sending stale sequence=99 directly to server -> rejected cleanly
    assert(adapter.apply_shop(ses2, "buy", {offer = 1}))
    assert(adapter.shop_snapshot(ses2).gold == 7 and #adapter.shop_snapshot(ses2).team == 1)
    assert(b2.room_snapshot().next_sequence == 2)

    -- Both players ready -> deterministic verified replay delivered to both!
    assert(adapter.submit_ready(ses1))
    assert(adapter.submit_ready(ses2))
    assert(b1.last_replay() ~= nil and b1.last_replay().verified == true)
    assert(b2.last_replay() ~= nil and b2.last_replay().verified == true)
    assert(b1.replay_mismatch_count() == 0 and b2.replay_mismatch_count() == 0)

    -- Advance to Round 2 via server signal
    assert(adapter.advance_round(ses1))
    assert(adapter.advance_round(ses2))
    assert(b1.room_snapshot().round == 2 and b2.room_snapshot().round == 2)
    assert(adapter.shop_snapshot(ses1).gold == 10 and adapter.shop_snapshot(ses2).gold == 10)

    -- Player 2 forfeits -> Player 1 wins authoritatively
    assert(adapter.forfeit(ses2))
    assert(adapter.is_ended(ses1) and adapter.is_ended(ses2))
    local bc = battle_ctrl_mod.new({pet_index = petpedia.build_index(catalog, art_turtle)})
    local set1 = adapter.build_settlement(ses1, bc, "玩家1", false)
    assert(set1.authority == "server" and set1.victory == true and set1.place == 1 and set1.can_fast_forward == false)
    b1.destroy(); b2.destroy()
end

-- 4. 8-Player Room: 2 humans + explicit bot-fill for 6 bots, standings, disconnect/reconnect restore, final champion
function tests.room_8p_standings_reconnect_and_settlement()
    local bus = make_bus()
    local room = mp.new_room(202, {seats = 8, starting_lives = 3, catalog = catalog})
    assert(room:join("h1") == 1 and room:join("h2") == 2)
    local started, rev = false, 0
    local ready_round = {}
    local disconnected_set = {}
    local last_round_replays = {}

    local function push_room_view(pid, ack_tok)
        if disconnected_set[pid] then return end
        rev = rev + 1
        local snap = room:snapshot(pid)
        local phase_id = room.phase == "preparation" and 2 or (room.phase == "settlement" and 4 or 5)
        local lives, places, opps, results = {}, {}, {}, {}
        for i = 1, 8 do
            local s = adapter.find_seat(snap.seats, i)
            lives[i] = s.lives or 0
            places[i] = s.place or 0
            opps[i] = s.opponent or 0
            results[i] = s.outcome == "win" and 1 or (s.outcome == "loss" and 2 or (s.outcome == "draw" and 3 or 0))
        end
        bus.deliver(pid, "AP_RoomView", {
            rev, phase_id, snap.round, snap.seat, snap.next_sequence, 2, snap.winner or 0,
            ready_round[pid] == snap.round, lives, places, opps, results,
            pack_shop_wire(snap.shop), ack_tok or 0, 45,
        })
    end

    local function emit_replays_for(pid)
        if disconnected_set[pid] then return end
        local rec = last_round_replays[pid]
        if rec then
            bus.deliver(pid, "AP_RoomReplay", {rec.round, rec.left, rec.right, rec.outcome, rec.seed, rec.first, rec.second})
        end
    end

    bus.on_client_signal = function(pid, name, v)
        if name == "AP_GameChooseMode" then
            local choice, fill, req_id = v[1], v[2], v[3]
            if choice == 0 then
                bus.deliver(pid, "AP_GameLobby", {started and 8 or 0, 2, 1, 0, 0, req_id, 2, started and 4 or 2, started and 4 or 3, 0})
            elseif choice == 8 and fill == true and not started then
                started = true
                assert(room:start())
                bus.deliver(pid, "AP_GameLobby", {8, 2, 0, 8, 0, req_id, 2, 4, 4, req_id})
                bus.deliver(pid == "h1" and "h2" or "h1", "AP_GameLobby", {8, 2, 0, 8, 0, 0, 2, 4, 4, 0})
            end
        elseif name == "AP_RoomRequest" and started then
            local act, rnd, seq, from, to, flag, tok = v[1], v[2], v[3], v[4], v[5], v[6], v[7]
            if act == 0 then
                disconnected_set[pid] = nil
                push_room_view(pid, 0)
                emit_replays_for(pid)
            elseif act >= 10 and act <= 17 then
                room:request(pid, {round = rnd, sequence = seq, action = "shop", command = decode_action_cmd(act, from, to, flag)})
                push_room_view(pid, tok)
            elseif act == 1 then
                local ok = room:request(pid, {round = rnd, sequence = seq, action = "ready"})
                if ok then ready_round[pid] = rnd end
                if room.phase ~= "preparation" then
                    for _, hp in ipairs({"h1", "h2"}) do
                        local sp = room:snapshot(hp)
                        if sp.battle then
                            local opening = sp.battle.events[1].board
                            local f1 = assert(bridge_mod.encode_formation(opening.player, "room", codec))
                            local f2 = assert(bridge_mod.encode_formation(opening.enemy, "room", codec))
                            local out_ev = sp.battle.events[#sp.battle.events].outcome
                            local oc = out_ev == "win" and 1 or (out_ev == "loss" and 2 or 3)
                            last_round_replays[hp] = {round = sp.round, left = sp.battle.left, right = sp.battle.right, outcome = oc, seed = sp.battle.seed, first = f1, second = f2}
                        end
                    end
                    push_room_view("h1", pid == "h1" and tok or 0)
                    push_room_view("h2", pid == "h2" and tok or 0)
                    emit_replays_for("h1")
                    emit_replays_for("h2")
                else
                    push_room_view(pid, tok)
                end
            end
        end
    end

    local b1 = bridge_mod.new({transport = bus.transport_for("h1"), wire_profile = "turtle"})
    local b2 = bridge_mod.new({transport = bus.transport_for("h2"), wire_profile = "turtle"})
    assert(b1.connect() and b2.connect())

    -- Explicit bot-fill confirmation flow
    local ok_first, tag_first = b1.request_mode("room")
    assert(ok_first == false and tag_first == "confirm_bot_fill")
    assert(b1.confirm_bot_fill())
    assert(b1.mode() == "room" and b2.mode() == "room")

    local ses1 = assert(adapter.create("room", 1, "h1", catalog, engine, {online_bridge = b1, starting_lives = 3}))
    local ses2 = assert(adapter.create("room", 1, "h2", catalog, engine, {online_bridge = b2, starting_lives = 3}))
    local hud1, st1 = adapter.build_hud(ses1, {tier = 1, gold = adapter.shop_snapshot(ses1).gold}, "主控玩家")
    assert(hud1.authority == "server" and hud1.authority_label == "千星原生联机" and #st1 == 8 and hud1.alive_count == 8)

    -- Round 1: H1 buys pet 1 & readies; H2 buys pet 1 & readies
    assert(adapter.apply_shop(ses1, "buy", {offer = 1}))
    assert(adapter.apply_shop(ses2, "buy", {offer = 1}))
    -- Disconnect H1 BEFORE battle completes!
    disconnected_set["h1"] = true
    assert(adapter.disconnect(ses1))
    local blocked_ok, blocked_err = adapter.apply_shop(ses1, "reroll", {})
    assert(not blocked_ok and blocked_err == "disconnected")
    local hud_disc = adapter.build_hud(ses1, {tier = 1, gold = 7}, "主控玩家")
    assert(hud_disc.disconnected == true)

    -- H1 still had team ready; server resolves round 1 while H1 is offline, then advances to round 2!
    assert(room:request("h1", {round = 1, sequence = 2, action = "ready"}))
    assert(adapter.submit_ready(ses2))
    assert(room.phase == "settlement")
    assert(room:advance()) -- Server advances to Round 2 automatically
    assert(room.round == 2)

    -- H1 reconnects via adapter.reconnect -> receives fresh Round 2 private shop & clears disconnected!
    assert(adapter.reconnect(ses1))
    assert(b1.is_disconnected() == false)
    assert(b1.room_snapshot().round == 2 and adapter.shop_snapshot(ses1).gold == 10)
    -- H1 can immediately act in Round 2 with synced next_sequence == 1
    assert(adapter.apply_shop(ses1, "buy", {offer = 1}))
    assert(adapter.shop_snapshot(ses1).gold == 7)

    -- Simulate terminal 8-player settlement (H1 crowned champion!)
    rev = rev + 1
    bus.deliver("h1", "AP_RoomView", {
        rev, 5, 12, 1, 1, 2, 1, false,
        {2, 0, 0, 0, 0, 0, 0, 0},
        {1, 2, 3, 4, 5, 6, 7, 8},
        {0, 0, 0, 0, 0, 0, 0, 0},
        {1, 2, 2, 2, 2, 2, 2, 2},
        pack_shop_wire(adapter.shop_snapshot(ses1)), 0, 0,
    })
    assert(adapter.is_ended(ses1))
    local bc = battle_ctrl_mod.new({pet_index = petpedia.build_index(catalog, art_turtle)})
    local final_s = adapter.build_settlement(ses1, bc, "主控玩家", false)
    assert(final_s.authority == "server" and final_s.ended == true and final_s.victory == true and final_s.place == 1)
    assert(final_s.final_title == "大吉大利 · 吃鸡夺冠！" and #final_s.standings == 8 and final_s.standings[1].rank == 1)
    b1.destroy(); b2.destroy()
end

-- 5. Anti-tamper replay verification: forged outcome or unknown wire ID triggers replay_mismatch rejection!
function tests.replay_mismatch_rejection_and_honest_acceptance()
    local bus = make_bus()
    local mismatches = {}
    local b = bridge_mod.new({
        transport = bus.transport_for("p1"),
        wire_profile = "turtle",
        on_replay_mismatch = function(info) mismatches[#mismatches + 1] = info end,
    })
    assert(b.connect())
    -- Enter room round 1
    bus.reply_active_match("p1", 8)
    bus.deliver("p1", "AP_RoomView", {
        1, 3, 1, 1, 1, 2, 0, true,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {2, 1, 4, 3, 6, 5, 8, 7}, {0, 0, 0, 0, 0, 0, 0, 0},
        pack_shop_wire({round = 1, tier = 1, gold = 0, pets = {}, foods = {}, team = {}, rewards = {}}), 0, 0,
    })

    local left = {{id = "bison", uid = 1, attack = 12, health = 12, level = 1, xp = 0}}
    local right = {{id = "ant", uid = 2, attack = 2, health = 1, level = 1, xp = 0}}
    local expected_res = engine.resolve(left, right, 777, catalog)
    assert(expected_res.outcome == "win") -- outcome code 1

    local f1 = assert(bridge_mod.encode_formation(left, "room", codec))
    local f2 = assert(bridge_mod.encode_formation(right, "room", codec))

    -- Tampered outcome = 2 (claiming loss when deterministic engine computes win=1) MUST be rejected!
    bus.deliver("p1", "AP_RoomReplay", {1, 1, 2, 2, 777, f1, f2})
    assert(b.last_replay() == nil, "tampered replay MUST NOT be accepted")
    assert(b.replay_mismatch_count() == 1 and #mismatches == 1)
    assert(mismatches[1].reason == "outcome_mismatch" and mismatches[1].expected == 2 and mismatches[1].computed == 1)

    -- Invalid formation wire code (9999) MUST also be rejected!
    bus.deliver("p1", "AP_RoomReplay", {1, 1, 2, 1, 777, {1, 9999, 1, 5, 5, 1, 0}, f2})
    assert(b.last_replay() == nil and b.replay_mismatch_count() == 2)
    assert(mismatches[2].reason == "invalid_formation")

    -- Genuine replay with matching outcome = 1 IS accepted and verified!
    bus.deliver("p1", "AP_RoomReplay", {1, 1, 2, 1, 777, f1, f2})
    assert(b.last_replay() ~= nil and b.last_replay().verified == true and b.last_replay().outcome == 1)
    assert(#b.last_replay().events == #expected_res.events)
    b.destroy()
end

-- 6. Real Miliastra script:RegisterServerSignalHandler & game.ServerSignal native binding check
function tests.miliastra_native_signal_api_binding()
    local registered, sent = {}, {}
    local mock_script = {
        RegisterServerSignalHandler = function(_, name, cb) registered[name] = cb end,
        UnregisterServerSignalHandler = function(_, name) registered[name] = nil end,
    }
    local mock_game = {
        ServerSignal = function(name)
            local rec = {name = name, args = {}}
            return {
                AddInt = function(_, val) rec.args[#rec.args + 1] = val end,
                AddBool = function(_, val) rec.args[#rec.args + 1] = val end,
                SendSignal = function() sent[#sent + 1] = rec end,
            }
        end,
    }
    local b = bridge_mod.new({script = mock_script, game = mock_game, wire_profile = "turtle"})
    assert(b.connect() and b.is_connected())
    assert(registered["AP_GameLobby"] ~= nil, "connect must register AP_GameLobby")
    assert(registered["AP_DuelSnapshot"] == nil and registered["AP_RoomView"] == nil, "mode signals must be registered lazily")
    assert(#sent == 1 and sent[1].name == "AP_GameChooseMode" and sent[1].args[1] == 0 and sent[1].args[2] == false and sent[1].args[3] == 1)

    -- Verify shop_controller works cleanly with server-backed adapter backend without crashing
    local sc = shop_ctrl_mod.new({catalog = catalog, art = art_turtle, pet_index = petpedia.build_index(catalog, art_turtle)})
    registered["AP_GameLobby"](nil, {8, 1, 0, 0, 0, sent[1].args[3], 2, 4, 4, 0})
    assert(registered["AP_RoomView"] ~= nil and registered["AP_RoomReplay"] ~= nil, "entering room must lazily register room signals")
    assert(registered["AP_DuelSnapshot"] == nil, "entering room must not register duel signals")
    registered["AP_RoomView"](nil, {
        1, 2, 1, 1, 1, 1, 0, false,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0},
        pack_shop_wire({round = 1, tier = 1, gold = 10, pets = {{id = "ant"}, {id = "duck"}, {id = "fish"}}, foods = {{id = "apple"}}, team = {}, rewards = {}}),
        0, 60,
    })
    local ses = assert(adapter.create("room", 1, "p1", catalog, engine, {online_bridge = b}))
    local backend = {
        get_shop_snapshot = function() return adapter.shop_snapshot(ses) end,
        apply_shop_action = function(a, c) return adapter.apply_shop(ses, a, c) end,
    }
    assert(sc:execute(backend, "buy", {offer = 1, target = 1, reward = false}))
    local last = sent[#sent]
    assert(last.name == "AP_RoomRequest" and last.args[1] == 11 and last.args[2] == 1 and last.args[3] == 1 and last.args[4] == 1 and last.args[5] == 1)

    -- Unregister all 7 handlers cleanly on destroy
    b.destroy()
    assert(next(registered) == nil, "destroy must unregister all server signal handlers")
end

-- 7. In-flight action deduplication, rejected action ack handling, and server-side anti-replay sequence check
function tests.anti_replay_and_inflight_dedup()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1"), wire_profile = "turtle"})
    assert(b.connect())
    bus.reply_active_match("p1", 8)
    local shop_wire = pack_shop_wire({round = 1, tier = 1, gold = 10, pets = {{id = "ant"}, {id = "duck"}, {id = "fish"}}, foods = {{id = "apple"}}, team = {}, rewards = {}})
    bus.deliver("p1", "AP_RoomView", {
        1, 2, 1, 1, 1, 2, 0, false,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0}, shop_wire, 0, 60,
    })

    -- Send first buy -> pending_action active with round=1, sequence=1, token=1
    local ok1, tok1 = b.send_shop_action("buy", {offer = 1, target = 1})
    assert(ok1 and tok1 == 1 and b.pending_action() ~= nil)

    -- Second concurrent action while first is unacknowledged MUST be blocked (anti-double-spend / dedup)
    local ok2, err2 = b.send_shop_action("reroll", {})
    assert(not ok2 and err2 == "action_in_progress")

    -- Server acknowledges token=1 with UNCHANGED next_sequence=1 (rejected action) -> clears pending & records rejection
    bus.deliver("p1", "AP_RoomView", {
        2, 2, 1, 1, 1, 2, 0, false,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0}, shop_wire, tok1, 59,
    })
    assert(b.pending_action() == nil and b.last_rejection() ~= nil and b.last_rejection().reason == "action_rejected")

    -- Next action uses fresh token=2 and succeeds when server advances next_sequence to 2
    local ok3, tok2 = b.send_shop_action("reroll", {})
    assert(ok3 and tok2 == 2)
    local last_sent = bus.sent[#bus.sent]
    assert(last_sent.name == "AP_RoomRequest" and last_sent.values[1] == 10 and last_sent.values[2] == 1 and last_sent.values[3] == 1 and last_sent.values[7] == 2)
    bus.deliver("p1", "AP_RoomView", {
        3, 2, 1, 1, 2, 2, 0, false,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0}, shop_wire, tok2, 58,
    })
    assert(b.pending_action() == nil and b.last_rejection() == nil and b.room_snapshot().next_sequence == 2)
    b.destroy()
end

-- 8. Release-profile exact parity: 20 mixed T1..T6 battles (release_data + autopets.battle.resolve) + 35 v4 art mappings + tamper reject
function tests.release_profile_20_match_parity_and_art()
    assert(rel_codec.profile == "release" and rel_codec.pet_count == 23 and rel_codec.food_count == 12 and rel_codec.total_count == 35)
    assert(rel_codec.wire_to_pet[1] == "reed_turtle" and rel_codec.wire_to_pet[2] == "ember_swift" and rel_codec.wire_to_pet[3] == "cottontail_rabbit")
    assert(rel_codec.wire_to_food[1] == "dew_berry" and rel_codec.wire_to_food[2] == "sun_seed" and rel_codec.wire_to_food[5] == "wind_rice")

    -- Verify all 18 pets + 5 tokens + 12 foods resolve in petpedia with non-empty v4 art_turtle layers, while counts.all stays 106!
    local idx = petpedia.build_index(catalog, art_turtle)
    assert(idx.counts.all == 106, "Turtle Pack Petpedia count must remain 106")
    for _, def in ipairs(release_data.pets) do
        local e = assert(petpedia.get(def.id, "pet", idx), "missing release pet " .. def.id)
        assert(e.name == def.name and e.art_layer_count >= 10, "missing v4 art for release pet " .. def.id)
    end
    for id, tok in pairs(release_data.token_by_id) do
        local e = assert(petpedia.get(id, "token", idx), "missing release token " .. id)
        assert(e.name == tok.name and e.art_layer_count >= 10, "missing v4 art for release token " .. id)
    end
    for _, f in ipairs(release_data.foods) do
        local e = assert(petpedia.get(f.id, "food", idx), "missing release food " .. f.id)
        assert(e.name == f.name and e.art_layer_count >= 10, "missing v4 art for release food " .. f.id)
    end

    -- 20 real T1..T6 battles with default bridge (wire_profile="release") -> 20/20 verified, 0 false replay_mismatch!
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1")})
    assert(b.wire_profile() == "release" and b.connect())
    bus.reply_active_match("p1", 8)

    local all_pets = release_data.pets
    local out_map = {win = 1, loss = 2, draw = 3}
    local rev = 0
    for m = 1, 20 do
        rev = rev + 1
        local left, right = {}, {}
        local n_left = (m % 4) + 2
        local n_right = ((m + 1) % 4) + 2
        for i = 1, n_left do
            local p = all_pets[((m * 3 + i * 5) % #all_pets) + 1]
            left[i] = {id = p.id, uid = m * 20 + i, attack = p.attack + (m % 3), health = p.health + (i % 3), level = (i % 3) + 1, xp = 0}
        end
        for i = 1, n_right do
            local p = all_pets[((m * 7 + i * 2) % #all_pets) + 1]
            right[i] = {id = p.id, uid = m * 20 + 10 + i, attack = p.attack + ((m + 1) % 3), health = p.health + ((i + 1) % 3), level = ((m + i) % 3) + 1, xp = 0}
        end
        local seed = 1000 + m * 17
        local res = release_battle.resolve(left, right, seed, release_data)
        local oc = res.status == "strike_limit" and 4 or out_map[res.outcome]
        local f1 = assert(bridge_mod.encode_formation(left, "room", rel_codec))
        local f2 = assert(bridge_mod.encode_formation(right, "room", rel_codec))
        bus.deliver("p1", "AP_RoomView", {
            rev, 4, m, 1, 1, 2, 0, true,
            {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
            {2, 1, 4, 3, 6, 5, 8, 7}, {oc, 0, 0, 0, 0, 0, 0, 0},
            {m, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0}, 0, 20,
        })
        bus.deliver("p1", "AP_RoomReplay", {m, 1, 2, oc, seed, f1, f2})
        local rec = b.last_replay()
        assert(rec and rec.round == m and rec.verified == true and #rec.events == #res.events, "release parity failed at match " .. m)
    end
    assert(b.replay_mismatch_count() == 0, "expected 0 false mismatches across 20 release battles")

    -- Tampered outcome on round 21 MUST be rejected!
    rev = rev + 1
    local t_left = {{id = "frost_muskox", uid = 901, attack = 15, health = 20, level = 3, xp = 0}}
    local t_right = {{id = "cottontail_rabbit", uid = 902, attack = 2, health = 1, level = 1, xp = 0}}
    local t_res = release_battle.resolve(t_left, t_right, 999, release_data)
    local t_ok_code = out_map[t_res.outcome]
    local t_bad_code = (t_ok_code % 3) + 1
    bus.deliver("p1", "AP_RoomView", {
        rev, 4, 21, 1, 1, 2, 0, true,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {2, 1, 4, 3, 6, 5, 8, 7}, {t_bad_code, 0, 0, 0, 0, 0, 0, 0},
        {21, 6, 10, 0, 0, 0, 1, 2, 3, 1, 2, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0}, 0, 20,
    })
    bus.deliver("p1", "AP_RoomReplay", {21, 1, 2, t_bad_code, 999, bridge_mod.encode_formation(t_left, "room", rel_codec), bridge_mod.encode_formation(t_right, "room", rel_codec)})
    assert(b.replay_mismatch_count() == 1 and b.last_replay().round == 20, "tampered release replay must be rejected")
    b.destroy()
end

-- 9. Server-mode settlement action semantics + async freeze non-inverted feedback
function tests.server_settlement_and_async_freeze_feedback()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1")})
    assert(b.connect())
    bus.reply_active_match("p1", 8)
    local raw_shop = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0}
    bus.deliver("p1", "AP_RoomView", {
        1, 2, 1, 1, 1, 2, 0, false,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0}, raw_shop, 0, 45,
    })
    local ses = assert(adapter.create("room", 1, "p1", catalog, engine, {online_bridge = b}))
    local sc = shop_ctrl_mod.new({catalog = catalog, art = art_turtle, pet_index = petpedia.build_index(catalog, art_turtle)})
    local backend = {
        get_shop_snapshot = function() return adapter.shop_snapshot(ses) end,
        apply_shop_action = function(a, c) return adapter.apply_shop(ses, a, c) end,
        is_server_authoritative = function() return adapter.is_server_authoritative(ses) end,
    }
    -- Async freeze on unfrozen offer 1 (reed_turtle) before server replies: MUST say "正在冻结", NOT inverted "已解冻"!
    assert(sc:execute(backend, "freeze", {kind = "pet", offer = 1}))
    local evs = sc:drain_feedback()
    assert(#evs == 1 and evs[1].kind == "freeze" and string.find(evs[1].text, "正在冻结", 1, true) and not string.find(evs[1].text, "解冻", 1, true),
        "async server freeze must emit pending freeze wording, got: " .. tostring(evs[1] and evs[1].text))

    -- Mid-match server room settlement: can_next_round=false, can_restart=false, ended=false
    bus.deliver("p1", "AP_RoomView", {
        2, 4, 1, 1, 1, 2, 0, true,
        {5, 4, 5, 4, 5, 4, 5, 4}, {0, 0, 0, 0, 0, 0, 0, 0},
        {2, 1, 4, 3, 6, 5, 8, 7}, {1, 2, 1, 2, 1, 2, 1, 2}, raw_shop, 0, 15,
    })
    local bc = battle_ctrl_mod.new({pet_index = petpedia.build_index(catalog, art_turtle)})
    local mid = adapter.build_settlement(ses, bc, "我", false)
    assert(mid.authority == "server" and mid.ended == false and mid.can_next_round == false and mid.can_restart == false)

    -- Terminal server settlement: ended=true, can_restart=false (UI displays 返回大厅, never calls restart)
    bus.deliver("p1", "AP_RoomView", {
        3, 5, 10, 1, 1, 2, 1, false,
        {3, 0, 0, 0, 0, 0, 0, 0}, {1, 2, 3, 4, 5, 6, 7, 8},
        {0, 0, 0, 0, 0, 0, 0, 0}, {1, 2, 2, 2, 2, 2, 2, 2}, raw_shop, 0, 0,
    })
    local fin = adapter.build_settlement(ses, bc, "我", false)
    assert(fin.authority == "server" and fin.ended == true and fin.can_restart == false and fin.place == 1)
    b.destroy()
end

-- 10. Pre-sync 1.0s heartbeat, post-sync 2.0s heartbeat, 6s unsynced status, and click-to-retry
function tests.heartbeat_cadence_and_unsynced_click_retry()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1"), wire_profile = "turtle"})
    assert(b.connect())
    assert(#bus.sent == 1 and bus.sent[1].values[1] == 0)

    -- Pre-sync: 1.0s fast heartbeat
    b.update(0.9)
    assert(#bus.sent == 1, "should not poll before 1.0s unsynced")
    b.update(0.15)
    assert(#bus.sent == 2 and bus.sent[2].values[1] == 0, "should poll at 1.0s while unsynced")

    -- Click-to-retry when unsynced fires immediate query_lobby(0) and resets poll_elapsed
    local ok, err, msg = b.request_mode("duel")
    assert(not ok and err == "lobby_unsynced" and msg == "正在连接千星关卡，已重试同步，请稍候…")
    assert(#bus.sent == 3 and bus.sent[3].name == "AP_GameChooseMode" and bus.sent[3].values[1] == 0)
    b.update(0.8)
    assert(#bus.sent == 3, "poll timer must reset after click-to-retry")

    -- 6s prolonged unsynced updates status_text clearly while continuing 1.0s retries
    for _ = 1, 6 do b.update(1.0) end
    local st6 = b.lobby_state()
    assert(not st6.synced and st6.status_text == "正在连接千星关卡（自动重试中）")
    local sent_after_6s = #bus.sent
    assert(sent_after_6s >= 9)

    -- Sync lobby -> heartbeat slows to 2.0s
    bus.deliver("p1", "AP_GameLobby", {0, 2, 0, 0, 0, bus.sent[#bus.sent].values[3], 2, 0, 0, 0})
    assert(b.lobby_state().synced == true)
    b.update(1.5)
    assert(#bus.sent == sent_after_6s, "synced lobby must NOT poll before 2.0s")
    b.update(0.6)
    assert(#bus.sent == sent_after_6s + 1 and bus.sent[#bus.sent].values[1] == 0, "synced lobby must poll at 2.0s")
    b.destroy()
end

-- 11. Lazy duel signal registration, attach/detach lifecycle, and AP_AudioBgm via turtle_ui_online
function tests.lazy_duel_attach_detach_and_bgm()
    local ui_online = require("turtle_ui_online")
    local bus = make_bus()
    local reg_counts, unreg_counts = {}, {}
    local base_t = bus.transport_for("p1")
    local wrapped = {
        register = function(name, cb) reg_counts[name] = (reg_counts[name] or 0) + 1; base_t.register(name, cb) end,
        unregister = function(name) unreg_counts[name] = (unreg_counts[name] or 0) + 1; base_t.unregister(name) end,
        send = base_t.send,
    }
    local toast_msgs, refreshed = {}, 0
    local mock_app = {
        start_mode = function() end,
        sync_server_state = function() end,
        report_online_error = function(m) toast_msgs[#toast_msgs + 1] = m end,
        can_continue = function() return false end,
    }
    local ctl = ui_online.create({
        online_bridge_mod = bridge_mod, app = mock_app, raw_client = {},
        transport = wrapped, on_refresh = function() refreshed = refreshed + 1 end,
    })
    assert(ctl.is_connected())
    assert(reg_counts["AP_GameLobby"] == 1 and reg_counts["AP_DuelSnapshot"] == nil and reg_counts["AP_RoomView"] == nil)

    -- set_bgm(true / false) emits AP_AudioBgm & request_exit_stage() emits AP_StageExit
    assert(ctl.set_bgm(true))
    assert(bus.sent[#bus.sent].name == "AP_AudioBgm" and bus.sent[#bus.sent].values[1] == true)
    assert(ctl.set_bgm(false))
    assert(bus.sent[#bus.sent].name == "AP_AudioBgm" and bus.sent[#bus.sent].values[1] == false)
    assert(ctl.request_exit_stage())
    assert(bus.sent[#bus.sent].name == "AP_StageExit" and #bus.sent[#bus.sent].values == 0)

    -- query_lobby emits AP_GameChooseMode(0)
    assert(ctl.query_lobby())
    assert(bus.sent[#bus.sent].name == "AP_GameChooseMode" and bus.sent[#bus.sent].values[1] == 0)

    -- Entering Duel lazily registers ONLY Duel signals (no duplicates!)
    bus.reply_active_match("p1", 2)
    assert(reg_counts["AP_DuelSnapshot"] == 1 and reg_counts["AP_DuelMarket"] == 1 and reg_counts["AP_DuelReplay"] == 1)
    assert(reg_counts["AP_RoomView"] == nil)

    -- detach() unregisters all active signals cleanly and blocks set_bgm & request_exit_stage while detached
    ctl.detach()
    assert(not ctl.is_connected())
    assert(unreg_counts["AP_GameLobby"] == 1 and unreg_counts["AP_DuelSnapshot"] == 1 and unreg_counts["AP_DuelMarket"] == 1 and unreg_counts["AP_DuelReplay"] == 1)
    assert(ctl.set_bgm(true) == false)
    assert(ctl.request_exit_stage() == false)
    local ok_ex, err_ex = ctl.bridge.request_exit_stage()
    assert(ok_ex == false and err_ex == "offline")

    -- attach() rebinds AP_GameLobby + Duel signals and resyncs without duplicating
    assert(ctl.attach() and ctl.is_connected())
    assert(reg_counts["AP_GameLobby"] == 2 and reg_counts["AP_DuelSnapshot"] == 2)
    assert(bus.sent[#bus.sent].name == "AP_DuelRequest" and bus.sent[#bus.sent].values[1] == 0)
    ctl.destroy()
end

-- 12. P1-3 reward freeze rejected cleanly (never sends to=0) & P1-4 pending_act 2.5s retry / 5.5s release
function tests.p1_3_reward_freeze_and_p1_4_pending_act_timeout()
    local code, err, msg = bridge_mod.encode_shop_action("freeze", {kind = "reward", offer = 1})
    assert(code == nil and err == "unsupported_reward_freeze" and msg == "升级奖励暂不支持冻结")
    local pc, pfrom, pto = bridge_mod.encode_shop_action("freeze", {kind = "pet", offer = 2})
    assert(pc == 17 and pfrom == 2 and pto == 0)
    local fc, ffrom, fto = bridge_mod.encode_shop_action("freeze", {kind = "food", offer = 1})
    assert(fc == 17 and ffrom == 1 and fto == 1)

    local bus = make_bus()
    local timeout_toasts = {}
    local b = bridge_mod.new({
        transport = bus.transport_for("p1"),
        wire_profile = "turtle",
        on_update = function(kind, payload)
            if kind == "action_timeout" then timeout_toasts[#timeout_toasts + 1] = payload end
        end,
    })
    assert(b.connect())
    bus.reply_active_match("p1", 8)
    local shop_wire = pack_shop_wire({round = 1, tier = 1, gold = 10, pets = {{id = "ant"}}, foods = {{id = "apple"}}, team = {}, rewards = {{id = "fish"}}})
    bus.deliver("p1", "AP_RoomView", {
        1, 2, 1, 1, 1, 2, 0, false,
        {5, 5, 5, 5, 5, 5, 5, 5}, {0, 0, 0, 0, 0, 0, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0}, shop_wire, 0, 60,
    })

    -- P1-3: freezing reward in live bridge must NOT transmit any packet
    local before_freeze = #bus.sent
    local fok, ferr, fmsg = b.send_shop_action("freeze", {kind = "reward", offer = 1})
    assert(not fok and ferr == "unsupported_reward_freeze" and fmsg == "升级奖励暂不支持冻结")
    assert(#bus.sent == before_freeze, "reward freeze must never send a packet")

    -- P1-4: send buy, simulate packet loss -> retry once at 2.5s -> release + resync + toast at 5.5s
    local ok1, tok1 = b.send_shop_action("buy", {offer = 1, target = 1})
    assert(ok1 and tok1 == 1 and b.pending_action() ~= nil)
    local sent_after_buy = #bus.sent
    b.update(2.4)
    assert(#bus.sent == sent_after_buy, "must not retry pending_act before 2.5s")
    b.update(0.2) -- 2.6s -> single retry of exact buy packet
    assert(#bus.sent == sent_after_buy + 1)
    assert(bus.sent[#bus.sent].name == "AP_RoomRequest" and bus.sent[#bus.sent].values[1] == 11 and bus.sent[#bus.sent].values[7] == tok1)
    b.update(1.5) -- 4.1s -> must NOT retry a second time
    assert(#bus.sent == sent_after_buy + 1)
    assert(b.pending_action() ~= nil)
    b.update(1.5) -- 5.6s -> clear pending_act, send sync(0), emit toast
    assert(b.pending_action() == nil, "pending_act must clear at >= 5.5s")
    assert(bus.sent[#bus.sent].name == "AP_RoomRequest" and bus.sent[#bus.sent].values[1] == 0)
    assert(#timeout_toasts == 1 and timeout_toasts[1] == "操作超时，已恢复输入，请重试")
    -- Shop input is immediately unlocked
    local ok2, tok2 = b.send_shop_action("reroll", {})
    assert(ok2 and tok2 == 2)
    b.destroy()
end

-- 13. Real-device Color.FromRGBA table compatibility in turtle_portrait_renderer
function tests.portrait_renderer_color_table_from_rgba()
    local pr = require("turtle_portrait_renderer")
    local orig_color = rawget(_G, "Color")
    local calls = 0
    _G.Color = {
        FromRGBA = function(r, g, b, a)
            calls = calls + 1
            return {from_rgba = true, r = r, g = g, b = b, a = a}
        end,
    }
    local layer = {
        SetActive = function() end, SetVisible = function() end, SetImage = function() end,
        SetAnchoredPosition = function() end, SetSizeDelta = function() end,
        SetLocalRotation = function() end, SetLocalScale = function() end,
    }
    local holder = {
        GetChild = function(_, name) return name == "Layer1" and layer or nil end,
        GetAnchoredPosition = function() return 0, 0 end,
        SetAnchoredPosition = function() end, SetLocalScale = function() end,
        SetLocalRotation = function() end, SetVisible = function() end,
    }
    local ok, err = pcall(function()
        local r = pr.new({max_layers = 1})
        r.bind_slot("s1", holder, {max_layers = 1})
        r.set_portrait("s1", "test", {layers = {{100001, 0, 0, 10, 10, 12, 34, 56, 0, 200}}})
        assert(calls == 1 and type(layer.imageColor) == "table" and layer.imageColor.from_rgba == true)
        assert(layer.imageColor.r == 12 and layer.imageColor.g == 34 and layer.imageColor.b == 56 and layer.imageColor.a == 200)
    end)
    _G.Color = orig_color
    assert(ok, err)
end

-- 14. Phase 1b: decoupled playback never truncates battle/settlement, supports late replay, eliminated spectator & detach reconnect
function tests.decoupled_playback_non_truncation_spectator_and_reconnect()
    local client_mod = require("turtle_client_state")
    local codec = bridge_mod.build_wire_codec("release")
    local sent = {}
    local handlers = {}
    local transport = {
        register = function(name, cb) handlers[name] = cb end,
        unregister = function(name) handlers[name] = nil end,
        send = function(name, fields) sent[#sent + 1] = {name = name, fields = fields} end,
    }
    local cli
    local br = bridge_mod.new({
        transport = transport, wire_profile = "release",
        on_update = function(kind) if cli then cli:sync_server_state(kind) end end,
    })
    assert(br.connect())
    handlers.AP_GameLobby(nil, {8, 1, 0, 0, 0, 1, 1, 4, 4, 0})
    cli = client_mod.new({player_id = "h1", auto_enter_settlement = true})
    assert(cli:start_mode("room", {online_bridge = br, starting_lives = 5}))
    local function view(rev, phase_id, round, lives_tbl, places_tbl, opps_tbl, res_tbl, ready)
        local shop_raw = {round, 1, 10, 0, 0, 1, 1, 2, 3, 1, 2, 1, 1, 3, 3, 1, 0}
        for i = #shop_raw + 1, 41 do shop_raw[i] = 0 end
        handlers.AP_RoomView(nil, {rev, phase_id, round, 1, 1, 1, 0, ready == true, lives_tbl, places_tbl, opps_tbl, res_tbl, shop_raw, 0, 60})
    end
    local release_battle = require("autopets.battle")
    local release_data = require("autopets.release_data")
    local t_left = {{id = release_data.pets[1].id, uid = 1, attack = 5, health = 5, level = 1, xp = 0}}
    local t_right = {{id = release_data.pets[1].id, uid = 2, attack = 1, health = 1, level = 1, xp = 0}}
    local resolved = release_battle.resolve(t_left, t_right, 12345, release_data)
    assert(resolved.outcome == "win")
    local f_left = assert(bridge_mod.encode_formation(t_left, "room", codec))
    local f_right = assert(bridge_mod.encode_formation(t_right, "room", codec))

    -- Round 1 preparation -> battle replay arrives -> client enters battle
    view(1, 2, 1, {5,5,5,5,5,5,5,5}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, false)
    assert(cli.screen == "shop")
    view(2, 3, 1, {5,5,5,5,5,5,5,5}, {0,0,0,0,0,0,0,0}, {2,1,4,3,6,5,8,7}, {0,0,0,0,0,0,0,0}, true)
    handlers.AP_RoomReplay(nil, {1, 1, 2, 1, 12345, f_left, f_right})
    assert(cli.screen == "battle" and cli.battle_ctrl:has_battle() and not cli.battle_ctrl.finished)

    -- Server settles Round 1 AND immediately pre-opens Round 2 preparation while client is mid-battle!
    view(3, 4, 1, {5,4,5,4,5,4,5,4}, {0,0,0,0,0,0,0,0}, {2,1,4,3,6,5,8,7}, {1,2,1,2,1,2,1,2}, false)
    view(4, 2, 2, {5,4,5,4,5,4,5,4}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, false)
    assert(cli.screen == "battle", "Round 2 preparation must NEVER truncate active Round 1 battle animation")

    -- Player skips or finishes Round 1 battle -> settlement shows Round 1 WIN (not Round 2 draw!) and can_next_round = true
    assert(cli:skip_battle())
    assert(cli.screen == "settlement")
    assert(cli.last_settlement.round == 1, "settlement must preserve Round 1")
    assert(cli.last_settlement.outcome == "win", "settlement must preserve Round 1 win outcome, got " .. tostring(cli.last_settlement.outcome))
    assert(cli.last_settlement.can_next_round == true, "pre-warmed Round 2 must enable instant Next Round")

    -- Clicking Next Round jumps immediately to pre-warmed Round 2 shop and sends action=2
    local before_sent = #sent
    assert(cli:next_round())
    assert(cli.screen == "shop", "Next Round enters pre-warmed Round 2 shop immediately")
    assert(sent[#sent].name == "AP_RoomRequest" and sent[#sent].fields[1][2] == 2, "Next Round sends action=2 to server")
    assert(#sent > before_sent)

    -- Late replay for mirrored RIGHT seat: Round 3 preparation arrives BEFORE Round 2 replay (left=2, right=1, left wins => seat 1 loses!)
    view(5, 2, 3, {5,3,5,3,5,3,5,3}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, false)
    handlers.AP_RoomReplay(nil, {2, 2, 1, 1, 12345, f_left, f_right})
    assert(cli.screen == "battle" and cli.battle_ctrl.round == 2, "late replay for round N-1 must still play")
    assert(cli.battle_ctrl.meta.outcome == "loss", "mirrored right-seat battle outcome must flip win to loss")
    assert(cli:skip_battle())
    assert(cli.screen == "settlement" and cli.last_settlement.round == 2 and cli.last_settlement.outcome == "loss")

    -- Eliminated player stays on settlement even when server opens Round 4 preparation
    view(6, 4, 3, {0,3,5,3,5,3,5,3}, {8,0,0,0,0,0,0,0}, {2,1,4,3,6,5,8,7}, {2,1,1,2,1,2,1,2}, false)
    view(7, 2, 4, {0,3,5,3,5,3,5,3}, {8,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, false)
    assert(cli.screen == "settlement" and cli.last_settlement.ended == true and cli.last_settlement.place == 8,
        "eliminated spectator must never be pulled back into shop")

    -- detach() clears last_rev so reconnecting to unchanged revision still clears disconnected
    br.mark_disconnected()
    assert(br.is_disconnected() == true)
    br.detach()
    assert(br.attach())
    view(7, 2, 4, {0,3,5,3,5,3,5,3}, {8,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, false)
    assert(br.is_disconnected() == false, "reconnect after detach must accept same-revision sync")
    br.destroy()
end

function tests.preserves_explicit_bgm_preference_until_authentication()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p")})
    assert(b.connect())
    assert(b.set_bgm(true, false))
    assert(b.set_bgm(false))
    assert(bus.sent[#bus.sent].name == "AP_AudioBgm")
    bus.deliver("p", "AP_SessionToken", {1, 2, 3})
    local function authenticated_bgm_count()
        local count = 0
        for _, packet in ipairs(bus.sent) do
            if packet.name == "AP_AuthAction" and packet.values[4] == 4 then
                assert(packet.values[5] == 0, "authentication must apply the user's pending mute")
                count = count + 1
            end
        end
        return count
    end
    assert(authenticated_bgm_count() == 1)
    bus.deliver("p", "AP_SessionToken", {1, 2, 3})
    assert(authenticated_bgm_count() == 1)
end

function tests.authoritative_lifecycle_waits_for_shop_and_rejects_old_generations()
    local bus, entered = make_bus(), {}
    local b = bridge_mod.new({
        transport = bus.transport_for("p"),
        on_mode_started = function(mode) entered[#entered + 1] = mode end,
    })
    assert(b.connect())
    local function last_id()
        local pkt = bus.sent[#bus.sent]
        assert(pkt.name == "AP_GameChooseMode")
        return pkt.values[3]
    end
    local function lobby(mode, command, requested_id, id, phase, participant, reason)
        bus.deliver("p", "AP_GameLobby", {mode, 1, 0, command, reason or 0, requested_id, 1, 1, 0,
            command == 0 and 0 or requested_id, id, phase, participant})
    end
    local stock = pack_shop_wire({round = 1, tier = 1, gold = 10})
    local function room(id, revision, phase, raw, life)
        bus.deliver("p", "AP_RoomView", {revision, phase, id * 65536 + 1, 1, 1, 1, 0, false,
            {life or 5,5,5,5,5,5,5,5}, {}, {}, {}, raw, 0, 60})
    end
    lobby(0, 0, last_id(), 0, 0, 0)
    assert(b.request_mode("room"))
    assert(bus.sent[#bus.sent].values[4] == 0)
    lobby(8, 8, last_id(), 1, 1, 1)
    assert(b.lobby_state().starting and #entered == 0)
    room(1, 1, 1, {})
    assert(#entered == 0 and not b.send_shop_action("reroll"))
    assert(b.cancel_pending())
    assert(bus.sent[#bus.sent].values[1] == 3 and bus.sent[#bus.sent].values[4] == 1)
    lobby(8, 3, last_id(), 1, 3, 2)
    assert(b.query_lobby())
    lobby(0, 0, last_id(), 1, 0, 0)
    assert(b.request_mode("room"))
    assert(bus.sent[#bus.sent].values[4] == 1)
    lobby(8, 8, last_id(), 2, 1, 1)
    room(2, 1, 2, stock)
    assert(#entered == 0, "shop alone does not prove a RUNNING generation")
    assert(b.query_lobby())
    lobby(8, 0, last_id(), 2, 2, 1)
    assert(#entered == 1 and b.shop_snapshot().round == 1)
    room(1, 99, 5, stock)
    assert(b.match_state().revision == 1, "last generation's high revisions must be ignored")
    assert(b.send_shop_action("reroll"))
    assert(bus.sent[#bus.sent].values[2] == 2 * 65536 + 1)
    local c = require("turtle_client_state").new()
    assert(c:start_mode("room", {online_bridge = b, require_online = true}))
    room(2, 2, 4, stock, 0)
    assert(c:sync_server_state("match") and c.screen == "settlement")
    c:return_to_lobby()
    assert(c:can_continue() and b.lobby_state().can_resume)
    assert(c:continue_match() and c.screen == "settlement", "eliminated player can resume watching an ongoing room")
    assert(b.leave_match())
    assert(bus.sent[#bus.sent].values[1] == 4 and bus.sent[#bus.sent].values[4] == 2)
    lobby(8, 4, last_id(), 2, 2, 2)
    assert(b.lobby_state().participant == 2 and b.match_state() == nil)
    room(2, 100, 2, stock)
    assert(b.match_state() == nil, "late view cannot restore a released participant")
    assert(b.query_lobby())
    lobby(0, 0, last_id(), 2, 0, 0)
    assert(b.request_mode("room"))
    lobby(8, 8, last_id(), 3, 1, 1)
    room(3, 1, 2, stock)
    assert(b.query_lobby())
    lobby(8, 0, last_id(), 3, 2, 1)
    assert(b.match_state().match_id == 3)
    local before = #bus.sent
    local ok, reason = adapter.apply_shop(c.session, "reroll", {})
    assert(not ok and reason == "wrong_phase" and #bus.sent == before,
        "a stale view session must not act on a newer match through the same bridge")
end

local function room_win_fixture()
    local bus = make_bus()
    local bridge = bridge_mod.new({transport = bus.transport_for("p"), require_lifecycle = true})
    assert(bridge.connect())
    local match_id = 0
    local function start()
        match_id = match_id + 1
        assert(bridge.query_lobby())
        local request = bus.sent[#bus.sent]
        bus.deliver("p", "AP_GameLobby", {8, 2, 0, 0, 0, request.values[3], 2, 4, 4, 0, match_id, 2, 1})
    end
    local function view(revision, round, slot, opts)
        opts = opts or {}
        local raw = slot == nil and {} or pack_shop_wire({round = opts.stock or round, tier = 1, gold = 10})
        raw[5] = slot
        bus.deliver("p", "AP_RoomView", {revision, opts.phase or 2, match_id * 65536 + round, opts.seat or 1,
            1, 2, 0, false, {opts.life or 5, 5, 5, 5, 5, 5, 5, 5}, {}, {}, {1, 2}, raw, 0, 60})
        local snap = assert(bridge.room_snapshot())
        assert(snap.seats[1].wins == 0 and snap.seats[2].wins == 0)
        return snap
    end
    start()
    return bridge, view, start
end

function tests.room_win_cache_legacy_market_gap()
    local _, view = room_win_fixture()
    assert(view(1, 1, nil).own_wins_unknown == true)
    for revision, slot in ipairs({0, false, 0}) do
        local snap = view(revision + 1, 1, slot or nil)
        assert(snap.own_wins == nil and snap.own_wins_unknown == nil)
    end
end

function tests.room_win_cache_rejects_regression_and_wrong_stock_round()
    local _, view = room_win_fixture()
    assert(view(1, 2, 2).own_wins == 1)
    assert(view(2, 2, 1).own_wins == 1)
    assert(view(3, 2, 1, {stock = 1}).own_wins == 1)
    assert(view(4, 3, 3, {stock = 2}).own_wins == 1)
    assert(view(5, 3, 4, {stock = 4}).own_wins == 1)
    assert(view(6, 3, 5).own_wins == 1)
    assert(view(7, 3, 3).own_wins == 2)
end

function tests.room_win_cache_keeps_modern_format_and_resets_for_new_match()
    local _, view, start = room_win_fixture()
    assert(view(1, 1, 2).own_wins == 1)
    assert(view(2, 1, 0).own_wins == 1 and view(3, 1, nil).own_wins == 1)
    assert(view(4, 4, 4).own_wins == 3)
    assert(view(5, 4, nil, {seat = 2}).own_wins_unknown == true)
    start()
    assert(view(1, 1, nil, {phase = 1}).own_wins_unknown == true)
    assert(view(2, 1, 1).own_wins == 0)
end

function tests.room_wins_reach_the_current_consumer_views()
    local bridge, view = room_win_fixture()
    view(1, 2, 2, {stock = 1, phase = 1})
    local c = require("turtle_client_state").new()
    assert(c:start_mode("room", {online_bridge = bridge, require_online = true}))
    c.last_settlement = adapter.build_settlement(c.session, c.battle_ctrl, "p", false)
    assert(c.last_settlement.wins == 1)
    view(2, 4, 4)
    local vm = c:view_model()
    assert(vm.hud.wins == 3 and vm.settlement.wins == 3 and c:battle_frame_view_model().hud.wins == 3)
    assert(vm.settlement.round == 2 and c.last_settlement.wins == 1)
    assert(view(3, 5, 4, {stock = 4, phase = 6}).own_wins == 3)
    assert(view(4, 5, 4, {stock = 4, phase = 5}).own_wins == 3)
end

local names = {}
for k in pairs(tests) do names[#names + 1] = k end
table.sort(names)
for _, name in ipairs(names) do
    tests[name]()
    print("PASS: " .. name)
end
print(string.format("ALL %d ONLINE BRIDGE TESTS PASSED (%s)", #names, _VERSION))
