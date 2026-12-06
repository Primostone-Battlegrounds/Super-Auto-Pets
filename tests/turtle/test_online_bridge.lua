package.path = "src/?.lua;platform/?.lua;" .. package.path
local semantic_text = require("tests.support.semantic_ui_text")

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
    function bus.reply_active_duel(pid)
        local query = assert(bus.sent[#bus.sent])
        assert(query.pid == pid and query.name == "AP_GameChooseMode" and query.values[1] == 0)
        bus.deliver(pid, "AP_GameLobby", {2, 2, 0, 0, 0, query.values[3], 2, 4, 4, 0})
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

    assert(bridge_mod.pack_level_perk(2, nil, codec) == 2)
    local lv0, pk0 = bridge_mod.unpack_level_perk(2, codec)
    assert(lv0 == 2 and pk0 == nil)
    local packed = bridge_mod.pack_level_perk(3, "melon", codec)
    local lv1, pk1 = bridge_mod.unpack_level_perk(packed, codec)
    assert(lv1 == 3 and pk1 == "melon")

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

-- 2. Lobby unsynced guard, public-8p permanent rejection, explicit both-ready handshake (reason=10), stale timeout
function tests.lobby_unsynced_refusals_and_friend_ready_handshake()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1"), wire_profile = "turtle"})
    assert(b.connect())
    assert(#bus.sent == 1 and bus.sent[1].name == "AP_GameChooseMode" and bus.sent[1].values[1] == 0)

    -- Unsynced lobby must block friend_duel; public 8p "room" is permanently invalid
    local ok, err = b.request_mode("friend_duel")
    assert(not ok and err == "lobby_unsynced")
    local ok_room, err_room = b.request_mode("room")
    assert(not ok_room and err_room == "invalid_mode")

    -- Strict online session creation without transport must fail loudly
    local no_ses, no_err = adapter.create("friend_duel", 7, "p1", catalog, engine, {require_online = true})
    assert(not no_ses and no_err == "no_transport")

    -- Sync lobby: 2 present, 1 waiting => duelReason=2 => refused
    bus.deliver("p1", "AP_GameLobby", {0, 2, 1, 0, 0, bus.sent[#bus.sent].values[3], 2, 2, 4, 0})
    local st = b.lobby_state()
    assert(st.synced and st.present == 2 and st.waiting == 1 and not st.can_start_duel and not st.can_start_room)
    local d_ok, d_err = b.request_mode("friend_duel")
    assert(not d_ok and d_err == "lobby_rejected")

    -- Sync lobby: 2 present, 0 waiting => friend_duel eligible, but 1st click returns reason=10 (waiting for friend ready)
    assert(b.query_lobby())
    local q_tok = bus.sent[#bus.sent].values[3]
    bus.deliver("p1", "AP_GameLobby", {0, 2, 0, 0, 0, q_tok, 2, 0, 4, 0})
    assert(b.lobby_state().can_start_duel == true)
    assert(b.request_mode("friend_duel"))
    local req_tok = bus.sent[#bus.sent].values[3]
    assert(bus.sent[#bus.sent].values[1] == 2 and bus.sent[#bus.sent].values[2] == false)
    bus.deliver("p1", "AP_GameLobby", {0, 2, 0, 2, 10, req_tok, 2, 0, 4, req_tok})
    local ready_st = b.lobby_state()
    assert(ready_st.friend_ready == true and ready_st.mode == nil and not ready_st.pending)

    -- Cancel ready cleanly
    assert(b.cancel_pending())
    assert(b.lobby_state().pending == false and b.lobby_state().friend_ready == false)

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
    local session, reason = adapter.create("friend_duel", 7, "p1", catalog, engine, opts)
    assert(session == nil and reason == "lobby_unsynced")
    assert(#bus.sent == 1, "requiring authority must not implicitly request a mode")

    local bad_room, bad_reason = adapter.create("room", 7, "p1", catalog, engine, opts)
    assert(bad_room == nil and bad_reason == "invalid_mode")

    bus.reply_active_duel("p1")
    local duel = assert(adapter.create("friend_duel", 7, "p1", catalog, engine, opts))
    assert(duel.authority == "server" and duel.room == nil)
    bridge.destroy()
end

-- 3. Real 2-client 1v1 Friend Duel: synced start, isolated private shops, anti-replay, verified battle replay, forfeit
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
                bus.deliver(pid, "AP_GameLobby", {started and 2 or 0, 2, 0, 0, 0, req_id, 2, started and 4 or 0, 4, 0})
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

    assert(b1.request_mode("friend_duel"))
    assert(b1.mode() == "friend_duel" and b2.mode() == "friend_duel")

    local ses1 = assert(adapter.create("friend_duel", 1, "p1", catalog, engine, {online_bridge = b1}))
    local ses2 = assert(adapter.create("friend_duel", 1, "p2", catalog, engine, {online_bridge = b2}))
    assert(adapter.authority(ses1) == "server" and adapter.authority(ses2) == "server")
    assert(ses1.room == nil and ses2.room == nil, "server sessions must never hold a fake local room")

    assert(adapter.shop_snapshot(ses1).gold == 10 and adapter.shop_snapshot(ses2).gold == 10)
    assert(adapter.apply_shop(ses1, "buy", {offer = 1}))
    assert(adapter.apply_shop(ses1, "reroll", {}))
    assert(adapter.shop_snapshot(ses1).gold == 6 and #adapter.shop_snapshot(ses1).team == 1)
    assert(adapter.shop_snapshot(ses2).gold == 10 and #adapter.shop_snapshot(ses2).team == 0,
        "Player 2 private shop must remain strictly isolated from Player 1 actions")

    assert(adapter.apply_shop(ses2, "buy", {offer = 1}))
    assert(adapter.shop_snapshot(ses2).gold == 7 and #adapter.shop_snapshot(ses2).team == 1)
    assert(b2.room_snapshot().next_sequence == 2)

    assert(adapter.submit_ready(ses1))
    assert(adapter.submit_ready(ses2))
    assert(b1.last_replay() ~= nil and b1.last_replay().verified == true)
    assert(b2.last_replay() ~= nil and b2.last_replay().verified == true)
    assert(b1.replay_mismatch_count() == 0 and b2.replay_mismatch_count() == 0)

    assert(adapter.advance_round(ses1))
    assert(adapter.advance_round(ses2))
    assert(b1.room_snapshot().round == 2 and b2.room_snapshot().round == 2)
    assert(adapter.shop_snapshot(ses1).gold == 10 and adapter.shop_snapshot(ses2).gold == 10)

    assert(adapter.forfeit(ses2))
    assert(adapter.is_ended(ses1) and adapter.is_ended(ses2))
    local bc = battle_ctrl_mod.new({pet_index = petpedia.build_index(catalog, art_turtle)})
    local set1 = adapter.build_settlement(ses1, bc, "玩家1", false)
    assert(set1.authority == "server" and set1.victory == true and set1.place == 1 and set1.can_fast_forward == false)
    b1.destroy(); b2.destroy()
end

-- 4. Local Solo 1+7 AI Room: real 8-team economy/pairing/elimination/ranking, zero online bridge
function tests.solo_room_8p_local_standings_and_settlement()
    local ses = assert(adapter.create("solo_room", 202, "h1", catalog, engine, {starting_lives = 3}))
    assert(adapter.authority(ses) == "local_solo_room" and not adapter.is_server_authoritative(ses))
    assert(ses.online_bridge == nil and ses.room ~= nil)
    local hud, st = adapter.build_hud(ses, {tier = 1, gold = adapter.shop_snapshot(ses).gold}, "主控玩家")
    assert(hud.authority == "local_solo_room" and #st == 8 and hud.alive_count == 8)
    assert(adapter.apply_shop(ses, "buy", {offer = 1}))
    assert(adapter.submit_ready(ses))
    local bc = battle_ctrl_mod.new({pet_index = petpedia.build_index(catalog, art_turtle)})
    local s1 = adapter.build_settlement(ses, bc, "主控玩家", false)
    assert(s1.authority == "local_solo_room" and #s1.standings == 8)
end

-- 5. Anti-tamper replay verification on Friend Duel: forged outcome or unknown wire ID triggers replay_mismatch!
function tests.replay_mismatch_rejection_and_honest_acceptance()
    local bus = make_bus()
    local mismatches = {}
    local b = bridge_mod.new({
        transport = bus.transport_for("p1"),
        wire_profile = "turtle",
        on_replay_mismatch = function(info) mismatches[#mismatches + 1] = info end,
    })
    assert(b.connect())
    bus.reply_active_duel("p1")
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 1, 3, true, false, 0, 1, 1, 0, 0, 0, 0, 5, 5, 0})

    local left = {{id = "bison", uid = 1, attack = 12, health = 12, level = 1, xp = 0}}
    local right = {{id = "ant", uid = 2, attack = 2, health = 1, level = 1, xp = 0}}
    local expected_res = engine.resolve(left, right, 777, catalog)
    assert(expected_res.outcome == "win")

    local f1 = assert(bridge_mod.encode_formation(left, "duel", codec))
    local f2 = assert(bridge_mod.encode_formation(right, "duel", codec))

    -- Tampered outcome = 2 MUST be rejected!
    bus.deliver("p1", "AP_DuelReplay", {1, 777, 2, f1, f2})
    assert(b.last_replay() == nil, "tampered replay MUST NOT be accepted")
    assert(b.replay_mismatch_count() == 1 and #mismatches == 1)
    assert(mismatches[1].reason == "outcome_mismatch" and mismatches[1].expected == 2 and mismatches[1].computed == 1)

    -- Invalid formation wire code (9999) MUST also be rejected!
    bus.deliver("p1", "AP_DuelReplay", {1, 777, 1, {9999, 1, 5, 5, 1}, f2})
    assert(b.last_replay() == nil and b.replay_mismatch_count() == 2)
    assert(mismatches[2].reason == "invalid_formation")

    -- Genuine replay with matching outcome = 1 IS accepted and verified!
    bus.deliver("p1", "AP_DuelReplay", {1, 777, 1, f1, f2})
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

    local sc = shop_ctrl_mod.new({catalog = catalog, art = art_turtle, pet_index = petpedia.build_index(catalog, art_turtle)})
    registered["AP_GameLobby"](nil, {2, 2, 0, 0, 0, sent[1].args[3], 2, 4, 4, 0})
    assert(registered["AP_DuelSnapshot"] ~= nil and registered["AP_DuelMarket"] ~= nil and registered["AP_DuelReplay"] ~= nil)
    assert(registered["AP_RoomView"] == nil, "public 8p room signals must never be registered")
    local raw_shop = pack_shop_wire({round = 1, tier = 1, gold = 10, pets = {{id = "ant"}, {id = "duck"}, {id = "fish"}}, foods = {{id = "apple"}}, team = {}, rewards = {}})
    registered["AP_DuelMarket"](nil, {1, 1, raw_shop})
    registered["AP_DuelSnapshot"](nil, {2, 1, 1, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
    local ses = assert(adapter.create("friend_duel", 1, "p1", catalog, engine, {online_bridge = b}))
    local backend = {
        get_shop_snapshot = function() return adapter.shop_snapshot(ses) end,
        apply_shop_action = function(a, c) return adapter.apply_shop(ses, a, c) end,
    }
    assert(sc:execute(backend, "buy", {offer = 1, target = 1, reward = false}))
    local last = sent[#sent]
    assert(last.name == "AP_DuelRequest" and last.args[1] == 11 and last.args[2] == 1 and last.args[3] == 1 and last.args[5] == 1 and last.args[6] == 1)

    b.destroy()
    assert(next(registered) == nil, "destroy must unregister all server signal handlers")
end

-- 7. In-flight action deduplication, rejected action ack handling, and server-side anti-replay sequence check
function tests.anti_replay_and_inflight_dedup()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1"), wire_profile = "turtle"})
    assert(b.connect())
    bus.reply_active_duel("p1")
    local shop_wire = pack_shop_wire({round = 1, tier = 1, gold = 10, pets = {{id = "ant"}, {id = "duck"}, {id = "fish"}}, foods = {{id = "apple"}}, team = {}, rewards = {}})
    bus.deliver("p1", "AP_DuelMarket", {1, 1, shop_wire})
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 1, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})

    local ok1, tok1 = b.send_shop_action("buy", {offer = 1, target = 1})
    assert(ok1 and tok1 == 1 and b.pending_action() ~= nil)

    local ok2, err2 = b.send_shop_action("reroll", {})
    assert(not ok2 and err2 == "action_in_progress")

    -- Rejected action ack (unchanged next_sequence=1)
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 1, 0, false, false, 0, 2, 1, 0, 0, 59, tok1, 5, 5, 0})
    assert(b.pending_action() == nil and b.last_rejection() ~= nil and b.last_rejection().reason == "action_rejected")

    -- Next action uses fresh token=2 and succeeds when server advances next_sequence to 2
    local ok3, tok2 = b.send_shop_action("reroll", {})
    assert(ok3 and tok2 == 2)
    local last_sent = bus.sent[#bus.sent]
    assert(last_sent.name == "AP_DuelRequest" and last_sent.values[1] == 10 and last_sent.values[2] == 1 and last_sent.values[3] == 1 and last_sent.values[4] == 2)
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 1, 0, false, false, 0, 3, 2, 0, 0, 58, tok2, 5, 5, 0})
    assert(b.pending_action() == nil and b.last_rejection() == nil and b.room_snapshot().next_sequence == 2)
    b.destroy()
end

-- 8. Release-profile exact parity: 20 mixed T1..T6 battles (release_data + autopets.battle.resolve) + 35 v4 art mappings + tamper reject
function tests.release_profile_20_match_parity_and_art()
    assert(rel_codec.profile == "release" and rel_codec.pet_count == 23 and rel_codec.food_count == 12 and rel_codec.total_count == 35)
    assert(rel_codec.wire_to_pet[1] == "reed_turtle" and rel_codec.wire_to_pet[2] == "ember_swift" and rel_codec.wire_to_pet[3] == "cottontail_rabbit")
    assert(rel_codec.wire_to_food[1] == "dew_berry" and rel_codec.wire_to_food[2] == "sun_seed" and rel_codec.wire_to_food[5] == "wind_rice")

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

    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1")})
    assert(b.wire_profile() == "release" and b.connect())
    bus.reply_active_duel("p1")

    local all_pets = release_data.pets
    local out_map = {win = 1, loss = 2, draw = 3}
    local ver = 0
    for m = 1, 20 do
        ver = ver + 1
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
        local f1 = assert(bridge_mod.encode_formation(left, "duel", rel_codec))
        local f2 = assert(bridge_mod.encode_formation(right, "duel", rel_codec))
        bus.deliver("p1", "AP_DuelSnapshot", {2, 1, m, 1, true, false, m, ver, 1, 0, 0, 20, 0, 5, 5, oc})
        bus.deliver("p1", "AP_DuelReplay", {m, seed, oc, f1, f2})
        local rec = b.last_replay()
        assert(rec and rec.round == m and rec.verified == true and #rec.events == #res.events, "release parity failed at match " .. m)
    end
    assert(b.replay_mismatch_count() == 0, "expected 0 false mismatches across 20 release battles")

    -- Tampered outcome on round 21 MUST be rejected!
    ver = ver + 1
    local t_left = {{id = "frost_muskox", uid = 901, attack = 15, health = 20, level = 3, xp = 0}}
    local t_right = {{id = "cottontail_rabbit", uid = 902, attack = 2, health = 1, level = 1, xp = 0}}
    local t_res = release_battle.resolve(t_left, t_right, 999, release_data)
    local t_ok_code = out_map[t_res.outcome]
    local t_bad_code = (t_ok_code % 3) + 1
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 21, 1, true, false, 21, ver, 1, 0, 0, 20, 0, 5, 5, t_bad_code})
    bus.deliver("p1", "AP_DuelReplay", {21, 999, t_bad_code, bridge_mod.encode_formation(t_left, "duel", rel_codec), bridge_mod.encode_formation(t_right, "duel", rel_codec)})
    assert(b.replay_mismatch_count() == 1 and b.last_replay().round == 20, "tampered release replay must be rejected")
    b.destroy()
end

-- 9. Server-mode settlement action semantics + async freeze non-inverted feedback
function tests.server_settlement_and_async_freeze_feedback()
    local bus = make_bus()
    local b = bridge_mod.new({transport = bus.transport_for("p1")})
    assert(b.connect())
    bus.reply_active_duel("p1")
    local raw_shop = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0, 0,0,0,0,0,0}
    bus.deliver("p1", "AP_DuelMarket", {1, 1, raw_shop})
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 1, 0, false, false, 0, 1, 1, 0, 0, 45, 0, 5, 5, 0})
    local ses = assert(adapter.create("friend_duel", 1, "p1", catalog, engine, {online_bridge = b}))
    local sc = shop_ctrl_mod.new({catalog = catalog, art = art_turtle, pet_index = petpedia.build_index(catalog, art_turtle)})
    local backend = {
        get_shop_snapshot = function() return adapter.shop_snapshot(ses) end,
        apply_shop_action = function(a, c) return adapter.apply_shop(ses, a, c) end,
        is_server_authoritative = function() return adapter.is_server_authoritative(ses) end,
    }
    assert(sc:execute(backend, "freeze", {kind = "pet", offer = 1}))
    local evs = sc:drain_feedback()
    assert(#evs == 1 and evs[1].kind == "freeze" and string.find(evs[1].text, "正在冻结", 1, true) and not string.find(evs[1].text, "解冻", 1, true),
        "async server freeze must emit pending freeze wording, got: " .. tostring(evs[1] and evs[1].text))

    -- Mid-match friend_duel settlement: can_next_round=true, can_restart=false, ended=false
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 1, 1, true, false, 1, 2, 1, 0, 0, 15, 0, 5, 4, 1})
    local bc = battle_ctrl_mod.new({pet_index = petpedia.build_index(catalog, art_turtle)})
    local mid = adapter.build_settlement(ses, bc, "我", false)
    assert(mid.authority == "server" and mid.ended == false and mid.can_next_round == true and mid.can_restart == false)

    -- Terminal friend_duel settlement: ended=true, can_restart=false, place=1
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 10, 2, false, false, 10, 3, 1, 1, 0, 0, 0, 3, 0, 1})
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

    b.update(0.9)
    assert(#bus.sent == 1, "should not poll before 1.0s unsynced")
    b.update(0.15)
    assert(#bus.sent == 2 and bus.sent[2].values[1] == 0, "should poll at 1.0s while unsynced")

    local ok, err, msg = b.request_mode("friend_duel")
    assert(not ok and err == "lobby_unsynced" and msg == "正在连接千星关卡，已重试同步，请稍候…")
    assert(#bus.sent == 3 and bus.sent[3].name == "AP_GameChooseMode" and bus.sent[3].values[1] == 0)
    b.update(0.8)
    assert(#bus.sent == 3, "poll timer must reset after click-to-retry")

    for _ = 1, 6 do b.update(1.0) end
    local st6 = b.lobby_state()
    assert(not st6.synced and st6.status_text == "正在连接千星关卡（自动重试中）")
    local sent_after_6s = #bus.sent
    assert(sent_after_6s >= 9)

    local poll_token = bus.sent[#bus.sent].values[3]
    bus.deliver("p1", "AP_GameLobby", {0, 0, 0, 0, 0, poll_token, 2, 0, 4, 0, 0, 0, 0})
    bus.deliver("p1", "AP_GameLobby", {0, 2, 0, 0, 0, poll_token + 1, 2, 0, 4, 0, 0, 0, 0})
    assert(not b.lobby_state().synced and b.lobby_state().feedback_text == msg,
        "invalid or unmatched status must preserve the retry message")
    bus.deliver("p1", "AP_GameLobby", {0, 2, 0, 0, 0, poll_token, 2, 0, 4, 0, 0, 0, 0})
    local synced = b.lobby_state()
    assert(synced.synced and synced.present == 2)
    assert(synced.feedback_text == "", "accepted initial status must clear the manual retry message")
    b.update(1.5)
    assert(#bus.sent == sent_after_6s, "synced lobby must NOT poll before 2.0s")
    b.update(0.6)
    assert(#bus.sent == sent_after_6s + 1 and bus.sent[#bus.sent].values[1] == 0, "synced lobby must poll at 2.0s")

    assert(b.request_mode("friend_duel"))
    local rejected_token = bus.sent[#bus.sent].values[3]
    bus.deliver("p1", "AP_GameLobby", {0, 1, 0, 2, 1, rejected_token, 2, 1, 4, rejected_token, 0, 0, 0})
    local refusal = b.lobby_state().feedback_text
    assert(refusal == "等待好友进入关卡，两人到齐后再开局。")
    b.update(2.1)
    local next_poll = bus.sent[#bus.sent].values[3]
    bus.deliver("p1", "AP_GameLobby", {0, 1, 0, 0, 0, next_poll, 2, 1, 4, rejected_token, 0, 0, 0})
    assert(b.lobby_state().feedback_text == refusal, "ordinary status must preserve a real rejection")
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

    assert(ctl.set_bgm(true))
    assert(bus.sent[#bus.sent].name == "AP_AudioBgm" and bus.sent[#bus.sent].values[1] == true and bus.sent[#bus.sent].values[2] == 0)
    assert(ctl.set_bgm(false))
    assert(bus.sent[#bus.sent].name == "AP_AudioBgm" and bus.sent[#bus.sent].values[1] == false and bus.sent[#bus.sent].values[2] == 0)
    assert(ctl.request_exit_stage())
    local ex = bus.sent[#bus.sent]
    assert(ex.name == "AP_StageExit" and #ex.values == 5 and ex.values[1] == 0 and ex.values[2] == false and ex.values[3] == 0 and ex.values[4] == 0 and ex.values[5] == 0)

    assert(ctl.query_lobby())
    assert(bus.sent[#bus.sent].name == "AP_GameChooseMode" and bus.sent[#bus.sent].values[1] == 0)

    bus.reply_active_duel("p1")
    assert(reg_counts["AP_DuelSnapshot"] == 1 and reg_counts["AP_DuelMarket"] == 1 and reg_counts["AP_DuelReplay"] == 1)
    assert(reg_counts["AP_RoomView"] == nil)

    ctl.detach()
    assert(not ctl.is_connected())
    assert(unreg_counts["AP_GameLobby"] == 1 and unreg_counts["AP_DuelSnapshot"] == 1 and unreg_counts["AP_DuelMarket"] == 1 and unreg_counts["AP_DuelReplay"] == 1)
    assert(ctl.set_bgm(true) == false)
    assert(ctl.request_exit_stage() == false)
    local ok_ex, err_ex = ctl.bridge.request_exit_stage()
    assert(ok_ex == false and err_ex == "offline")

    assert(ctl.attach() and ctl.is_connected())
    assert(reg_counts["AP_GameLobby"] == 2 and reg_counts["AP_DuelSnapshot"] == 2)
    assert(bus.sent[#bus.sent].name == "AP_DuelRequest" and bus.sent[#bus.sent].values[1] == 0)
    ctl.destroy()
end

-- 12. P1-3 reward freeze rejected cleanly & P1-4 pending_act 2.5s retry / 5.5s release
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
    bus.reply_active_duel("p1")
    local shop_wire = pack_shop_wire({round = 1, tier = 1, gold = 10, pets = {{id = "ant"}}, foods = {{id = "apple"}}, team = {}, rewards = {{id = "fish"}}})
    bus.deliver("p1", "AP_DuelMarket", {1, 1, shop_wire})
    bus.deliver("p1", "AP_DuelSnapshot", {2, 1, 1, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})

    local before_freeze = #bus.sent
    local fok, ferr, fmsg = b.send_shop_action("freeze", {kind = "reward", offer = 1})
    assert(not fok and ferr == "unsupported_reward_freeze" and fmsg == "升级奖励暂不支持冻结")
    assert(#bus.sent == before_freeze, "reward freeze must never send a packet")

    local ok1, tok1 = b.send_shop_action("buy", {offer = 1, target = 1})
    assert(ok1 and tok1 == 1 and b.pending_action() ~= nil)
    local sent_after_buy = #bus.sent
    b.update(2.4)
    assert(#bus.sent == sent_after_buy, "must not retry pending_act before 2.5s")
    b.update(0.2)
    assert(#bus.sent == sent_after_buy + 1)
    assert(bus.sent[#bus.sent].name == "AP_DuelRequest" and bus.sent[#bus.sent].values[1] == 11 and bus.sent[#bus.sent].values[4] == tok1)
    b.update(1.5)
    assert(#bus.sent == sent_after_buy + 1)
    assert(b.pending_action() ~= nil)
    b.update(1.5)
    assert(b.pending_action() == nil, "pending_act must clear at >= 5.5s")
    assert(bus.sent[#bus.sent].name == "AP_DuelRequest" and bus.sent[#bus.sent].values[1] == 0)
    assert(#timeout_toasts == 1 and timeout_toasts[1] == "操作超时，已恢复输入，请重试")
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

-- 14. Decoupled playback on Friend Duel: non-truncation, late replay, and detach/attach reconnect
function tests.decoupled_playback_non_truncation_and_reconnect()
    local client_mod = require("turtle_client_state")
    local sent, handlers = {}, {}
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
    handlers.AP_GameLobby(nil, {2, 2, 0, 0, 0, 1, 2, 4, 4, 0})
    cli = client_mod.new({player_id = "h1", auto_enter_settlement = true, friend_duel = true})
    assert(cli:start_mode("friend_duel", {online_bridge = br, starting_lives = 5}))
    local function view(ver, phase_id, round, lives, opp_lives, outcome, ready)
        local shop_raw = {round, 1, 10, 0, 0, 1, 1, 2, 3, 1, 2, 1, 1, 3, 3, 1, 0}
        for i = #shop_raw + 1, 41 do shop_raw[i] = 0 end
        handlers.AP_DuelMarket(nil, {round, ver, shop_raw})
        handlers.AP_DuelSnapshot(nil, {2, 1, round, phase_id, ready == true, false,
            phase_id == 1 and round or 0, ver, 1, phase_id == 2 and (lives == 0 and 2 or 1) or 0,
            0, 60, 0, lives, opp_lives, outcome or 0})
    end
    local t_left = {{id = release_data.pets[1].id, uid = 1, attack = 5, health = 5, level = 1, xp = 0}}
    local t_right = {{id = release_data.pets[1].id, uid = 2, attack = 1, health = 1, level = 1, xp = 0}}
    local resolved = release_battle.resolve(t_left, t_right, 12345, release_data)
    assert(resolved.outcome == "win")
    local f_left = assert(bridge_mod.encode_formation(t_left, "duel", rel_codec))
    local f_right = assert(bridge_mod.encode_formation(t_right, "duel", rel_codec))

    view(1, 0, 1, 5, 5, 0, false)
    assert(cli.screen == "shop")
    view(2, 3, 1, 5, 5, 0, true)
    handlers.AP_DuelReplay(nil, {1, 12345, 1, f_left, f_right})
    assert(cli.screen == "battle" and cli.battle_ctrl:has_battle() and not cli.battle_ctrl.finished)

    -- Round 1 settles and Round 2 opens while mid-battle -> MUST NOT truncate Round 1 battle animation
    view(3, 1, 1, 5, 4, 1, false)
    view(4, 0, 2, 5, 4, 0, false)
    assert(cli.screen == "battle", "Round 2 preparation must NEVER truncate active Round 1 battle animation")

    assert(cli:skip_battle())
    assert(cli.screen == "settlement" and cli.last_settlement.round == 1 and cli.last_settlement.outcome == "win")

    local before_sent = #sent
    assert(cli:next_round())
    assert(cli.screen == "shop", "Next Round enters pre-warmed Round 2 shop immediately")
    assert(sent[#sent].name == "AP_DuelRequest" and #sent > before_sent)

    -- detach() clears last_ver in legacy mode so reconnecting to unchanged version clears disconnected
    br.mark_disconnected()
    assert(br.is_disconnected() == true)
    br.detach()
    assert(br.attach())
    view(4, 0, 2, 5, 4, 0, false)
    assert(br.is_disconnected() == false, "reconnect after detach must accept same-version sync")
    br.destroy()
end

-- 15. Explicit BGM preference preserved until AP_SessionToken arrives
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

-- 16. Authoritative Friend Duel lifecycle waits for shop and rejects old generations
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
        bus.deliver("p", "AP_GameLobby", {mode, 2, 0, command, reason or 0, requested_id, 2,
            mode == 0 and 0 or 4, 4, command == 0 and 0 or requested_id, id, phase, participant})
    end
    local stock = pack_shop_wire({round = 1, tier = 1, gold = 10})
    local function duel(id, version, phase_id, raw, life)
        local wire_round = id * 65536 + 1
        if raw and #raw > 0 then bus.deliver("p", "AP_DuelMarket", {wire_round, version, raw}) end
        bus.deliver("p", "AP_DuelSnapshot", {2, 1, wire_round, phase_id, false, false, 0,
            version, 1, phase_id == 2 and 2 or 0, 0, 60, 0, life or 5, 5, 0})
    end
    lobby(0, 0, last_id(), 0, 0, 0)
    assert(b.request_mode("friend_duel"))
    assert(bus.sent[#bus.sent].values[4] == 0)
    lobby(2, 2, last_id(), 1, 1, 1)
    assert(b.lobby_state().starting and #entered == 0)
    duel(1, 1, 0, {})
    assert(#entered == 0 and not b.send_shop_action("reroll"))
    assert(b.cancel_pending())
    assert(bus.sent[#bus.sent].values[1] == 3 and bus.sent[#bus.sent].values[4] == 1)
    lobby(2, 3, last_id(), 1, 3, 2)
    assert(b.query_lobby())
    lobby(0, 0, last_id(), 1, 0, 0)
    assert(b.request_mode("friend_duel"))
    assert(bus.sent[#bus.sent].values[4] == 1)
    lobby(2, 2, last_id(), 2, 1, 1)
    duel(2, 1, 0, stock)
    assert(#entered == 0, "shop alone does not prove a RUNNING generation")
    assert(b.query_lobby())
    lobby(2, 0, last_id(), 2, 2, 1)
    assert(#entered == 1 and b.shop_snapshot().round == 1)
    duel(1, 99, 2, stock)
    assert(b.match_state().version == 1, "last generation's high versions must be ignored")
    assert(b.send_shop_action("reroll"))
    assert(bus.sent[#bus.sent].values[2] == 2 * 65536 + 1)
    local c = require("turtle_client_state").new({friend_duel = true})
    assert(c:start_mode("friend_duel", {online_bridge = b, require_online = true}))
    duel(2, 2, 2, stock, 0)
    assert(c:sync_server_state("match") and c.screen == "settlement")
    assert(b.leave_match())
    assert(bus.sent[#bus.sent].values[1] == 4 and bus.sent[#bus.sent].values[4] == 2)
    lobby(2, 4, last_id(), 2, 2, 2)
    assert(b.lobby_state().participant == 2 and b.match_state() == nil)
    duel(2, 100, 0, stock)
    assert(b.match_state() == nil, "late view cannot restore a released participant")
    assert(b.query_lobby())
    lobby(0, 0, last_id(), 2, 0, 0)
    assert(b.request_mode("friend_duel"))
    lobby(2, 2, last_id(), 3, 1, 1)
    duel(3, 1, 0, stock)
    assert(b.query_lobby())
    lobby(2, 0, last_id(), 3, 2, 1)
    assert(b.match_state().match_id == 3)
    local before = #bus.sent
    local ok, reason = adapter.apply_shop(c.session, "reroll", {})
    assert(not ok and reason == "wrong_phase" and #bus.sent == before,
        "a stale view session must not act on a newer match through the same bridge")
end

function tests.friend_1v1_button_isolation_does_not_overwrite_room_button()
    local overlays = require("turtle_ui_overlays")
    local ui_common = require("turtle_ui_common")
    local function node(text)
        return {text = text or "", imageColor = nil, visible = true, active = true,
            SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
            SetSizeDelta = function(self, w, h) self.w, self.h = w, h end,
            SetLocalScale = function(self, x, y) self.scale_x, self.scale_y = x, y end,
            SetActive = function(self, v) self.active = v end,
            SetVisible = function(self, v) self.visible = v end}
    end
    local nodes = {
        BtnCodexLabel = node(),
        BtnRoomLabel = node("开始对局 · 八人吃鸡"), BtnRoomBg = node(),
        BtnDuelLabel = node("好友 1v1"), BtnDuelBg = node(),
        BtnArenaBg = node(), BtnArenaLabel = node(), BtnArenaHit = node(), BtnArenaShine = node(),
        BtnDuelHit = node(), BtnContinueBg = node(), BtnContinueLabel = node(), BtnContinueHit = node(),
        BtnAbandonBg = node(), BtnAbandonLabel = node(), BtnAbandonHit = node(),
        LobbyTip = node(),
    }
    local front = {
        GetChild = function(_, name) return nodes[name] end,
        SetActive = function(self, v) self.active = v end,
        SetVisible = function(self, v) self.visible = v end,
    }
    local base = node()
    local stage = {GetChild = function(_, name) return name == "LobbyFront" and front or base end}
    local pool = {clear_all = function() end, place = function() end}
    local vm = {lobby = {friend_duel = true, can_continue = false}}

    -- Friend 1v1 start_pending updates ONLY BtnDuel and leaves local Solo Room BtnRoom untouched!
    overlays.render_lobby(stage, pool, vm, 0, {
        connected = true, synced = true, mode = nil, phase = 0, participant = 0,
        start_pending = true, pending_mode = "friend_duel", starting = false, ending = false,
        can_cancel_start = true, cancel_pending = false, confirm_fill = false, present = 2, waiting = 0,
        status_text = "已进入 2 人", feedback_text = "正在发起好友 1v1…",
    })
    assert(nodes.BtnDuelLabel.text == "正在进入 1v1…", "BtnDuel must show pending state")
    assert(semantic_text(nodes.BtnRoomLabel):find("本地八席吃鸡", 1, true), "BtnRoom must NEVER be overwritten by Friend 1v1 pending")
    assert(semantic_text(nodes.BtnContinueLabel) == "取消开局", "Cancel CTA must appear during start_pending before ACK")
    assert(not nodes.BtnArenaShine.visible, "Red cancel startup has no orange shine")

    -- Friend 1v1 ready (reason=10) updates BtnDuel to waiting and Continue to cancel ready
    overlays.render_lobby(stage, pool, vm, 0, {
        connected = true, synced = true, mode = nil, phase = 0, participant = 0,
        friend_ready = true, pending = false, start_pending = false, starting = false, ending = false,
        cancel_pending = false, confirm_fill = false, present = 2, waiting = 0,
        status_text = "已准备，等待好友确认 1v1", feedback_text = "",
    })
    assert(nodes.BtnDuelLabel.text == "等待好友准备…", "BtnDuel must show friend_ready state")
    assert(semantic_text(nodes.BtnRoomLabel):find("本地八席吃鸡", 1, true), "BtnRoom stays solo-local")
    assert(semantic_text(nodes.BtnContinueLabel) == "取消准备", "Cancel ready CTA must appear during friend_ready")
    assert(not nodes.BtnArenaShine.visible, "Red cancel ready has no orange shine")

    vm.lobby.can_continue = true
    overlays.render_lobby(stage, pool, vm, 0)
    local shine = nodes.BtnArenaShine
    assert(shine.visible and shine.x == -74 and shine.y == -12 and shine.w == 306)
    ui_common.scale_button_parts(ui_common.get_button_parts(front, "BtnArena"), 0.96, 0.94)
    assert(shine.scale_x == nil, "Cream Arena cannot press the borrowed Continue shine")
    local continue_parts = ui_common.get_button_parts(front, "BtnContinue")
    ui_common.scale_button_parts(continue_parts, 0.96, 0.94)
    assert(shine.scale_x == 0.96 and shine.scale_y == 0.94, "Continue presses the borrowed shine")
    ui_common.scale_button_parts(continue_parts, 1, 1)
    assert(shine.scale_x == 1 and shine.scale_y == 1, "Continue releases the borrowed shine")
    vm.lobby.can_continue = false
    overlays.render_lobby(stage, pool, vm, 0)
    assert(shine.visible and shine.x == 0 and shine.y == -18 and shine.w == 306, "Arena regains its shine")
end

function tests.friend_1v1_cancel_before_ack_and_late_starting_to_running_race()
    local ui_online = require("turtle_ui_online")
    local client_state = require("turtle_client_state")

    local function setup()
        local bus, entered = make_bus(), 0
        local c = client_state.new({friend_duel = true})
        local app = {}
        for _, m in ipairs({"start_mode", "sync_server_state", "can_continue", "continue_match", "open_abandon", "abandon_match"}) do
            app[m] = function(...) return c[m](c, ...) end
        end
        local ctl = ui_online.create({
            online_bridge_mod = bridge_mod, app = app, raw_client = c,
            require_lifecycle = true, transport = bus.transport_for("p2"),
            on_mode_enter = function() entered = entered + 1 end,
        })
        local last = function() return bus.sent[#bus.sent] end
        bus.deliver("p2", "AP_GameLobby", {0, 2, 0, 0, 0, last().values[3], 2, 0, 4, 0, 0, 0, 0})
        return bus, c, ctl, function() return entered end, last
    end

    -- Case A: Cancel BEFORE start ACK -> start ACK arrives as STARTING -> auto-sends CANCEL_START(3)
    do
        local bus, c, ctl, entered, last = setup()
        assert(ctl.request_mode("friend_duel"))
        local start_req = last()
        assert(start_req.values[1] == 2 and ctl.lobby_view().pending_mode == "friend_duel")
        assert(ctl.handle_continue_or_cancel())
        assert(ctl.lobby_view().cancel_pending == true)
        -- Start ACK returns STARTING (matchId=1)
        bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 2, 0, start_req.values[3], 2, 4, 4, start_req.values[3], 1, 1, 1})
        local cancel_req = last()
        assert(cancel_req.values[1] == 3 and cancel_req.values[4] == 1, "must auto-send CANCEL_START on late STARTING ACK")
        assert(entered() == 0 and c.session == nil)
    end

    -- Case A2: Cancel BEFORE start ACK -> server replies reason=10 (AP_FriendReady in IDLE) -> auto-sends CANCEL_START(3)
    do
        local bus, c, ctl, entered, last = setup()
        assert(ctl.request_mode("friend_duel"))
        local start_req = last()
        assert(ctl.handle_continue_or_cancel())
        assert(ctl.lobby_view().cancel_pending == true)
        bus.deliver("p2", "AP_GameLobby", {0, 2, 0, 2, 10, start_req.values[3], 2, 0, 4, start_req.values[3], 0, 0, 0})
        local cancel_req = last()
        assert(cancel_req.values[1] == 3 and cancel_req.values[4] == 0, "must auto-send CANCEL_START when cancel-before-ACK hits reason=10")
        bus.deliver("p2", "AP_GameLobby", {0, 2, 0, 3, 0, cancel_req.values[3], 2, 0, 4, cancel_req.values[3], 0, 0, 0})
        assert(ctl.lobby_view().friend_ready == false and ctl.lobby_view().cancel_pending == false)
        assert(entered() == 0 and c.session == nil)
    end

    -- Case B: Cancel BEFORE start ACK -> match races straight to RUNNING + snapshots arrive -> auto-sends LEAVE_MATCH(4), NEVER enters match!
    do
        local bus, c, ctl, entered, last = setup()
        assert(ctl.request_mode("friend_duel"))
        assert(ctl.handle_continue_or_cancel())
        -- Start ACK lost; poll returns RUNNING (matchId=1, phase=2, participant=1)
        assert(ctl.query_lobby())
        local poll_req = last()
        bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 0, 0, poll_req.values[3], 2, 4, 4, 2, 1, 2, 1})
        local leave_req = last()
        assert(leave_req.values[1] == 4 and leave_req.values[4] == 1, "must auto-send LEAVE_MATCH on late STARTING->RUNNING race")
        -- Even if AP_DuelSnapshot + AP_DuelMarket arrive in flight, player must NOT be dragged into the match!
        local raw = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2}
        for i = #raw + 1, 41 do raw[i] = 0 end
        bus.deliver("p2", "AP_DuelSnapshot", {2, 2, 65537, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
        bus.deliver("p2", "AP_DuelMarket", {65537, 1, raw})
        assert(entered() == 0 and c.session == nil, "cancel intent before ACK must prevent entering raced match")
        -- Server ACKs LEAVE_MATCH
        bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 4, 0, leave_req.values[3], 2, 4, 4, leave_req.values[3], 1, 2, 2})
        assert(ctl.lobby_view().cancel_pending == false and ctl.lobby_view().participant == 2)
        assert(entered() == 0 and c.session == nil)
    end

    -- Case C: In STARTING, send CANCEL_START -> poll arrives RUNNING BEFORE CANCEL_START ACK(reason=9) -> auto-sends LEAVE_MATCH(4)
    do
        local bus, c, ctl, entered, last = setup()
        assert(ctl.request_mode("friend_duel"))
        local start_req = last()
        bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 2, 0, start_req.values[3], 2, 4, 4, start_req.values[3], 1, 1, 1})
        assert(ctl.handle_continue_or_cancel())
        local cancel_req = last()
        assert(cancel_req.values[1] == 3)
        -- Poll returns RUNNING before cancel ACK
        assert(ctl.query_lobby())
        local poll_req = last()
        bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 0, 0, poll_req.values[3], 2, 4, 4, cancel_req.values[3], 1, 2, 1})
        assert(entered() == 0 and c.session == nil)
        -- Late stale-view CANCEL_START refusal (reason=9) triggers LEAVE_MATCH(4) immediately!
        bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 3, 9, cancel_req.values[3], 2, 4, 4, cancel_req.values[3], 1, 2, 1})
        local leave_req = last()
        assert(leave_req.values[1] == 4 and leave_req.values[4] == 1, "stale CANCEL_START refusal must auto-send LEAVE_MATCH")
        assert(entered() == 0 and c.session == nil)
    end
end

function tests.friend_1v1_reconnect_on_disable_enable_and_full_destroy_rebuild_and_round2_transition()
    local ui_online = require("turtle_ui_online")
    local client_state = require("turtle_client_state")
    local bus = make_bus()

    local function mount_client(pid)
        local c = client_state.new({friend_duel = true})
        local app = {}
        for _, m in ipairs({"start_mode", "sync_server_state", "can_continue", "continue_match", "open_abandon", "abandon_match", "report_online_error"}) do
            app[m] = function(...) return c[m](c, ...) end
        end
        local ctl = ui_online.create({
            online_bridge_mod = bridge_mod, app = app, raw_client = c,
            require_lifecycle = true, allow_rejoin_on_boot = true, transport = bus.transport_for(pid),
        })
        return c, ctl
    end

    local function make_rel_shop(round, gold, pet_code)
        local raw = {round, 1, gold, 0, 0, 1, 1, 2, 3, 1, 2, pet_code, 10, 2, 3, 1, 0}
        for i = #raw + 1, 41 do raw[i] = 0 end
        return raw
    end

    -- 1. Mount client (seat 2, P2) and enter Round 1 -> battle -> settlement -> Round 2 shop
    local c1, ctl1 = mount_client("p2")
    bus.deliver("p2", "AP_SessionToken", {111, 222, 9})
    local q1 = bus.sent[#bus.sent]
    bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 0, 0, q1.values[7], 2, 4, 4, 1, 1, 2, 1})
    bus.deliver("p2", "AP_DuelSnapshot", {2, 2, 65537, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
    bus.deliver("p2", "AP_DuelMarket", {65537, 1, make_rel_shop(1, 7, 1)})
    assert(c1.screen == "shop" and c1.session.mode == "friend_duel")

    -- Settle Round 1 (real deterministic release battle!) and verify mirrored replay & Round 2 shop transition
    local t1 = {{id = "reed_turtle", uid = 1, attack = 1, health = 4, level = 1}}
    local t2 = {{id = "ember_swift", uid = 2, attack = 2, health = 2, level = 1}}
    local expected = release_battle.resolve(t1, t2, 42, release_data)
    local out_code = ({win = 1, loss = 2, draw = 3})[expected.outcome]
    local w1 = assert(bridge_mod.encode_formation(t1, "duel", rel_codec))
    local w2 = assert(bridge_mod.encode_formation(t2, "duel", rel_codec))
    bus.deliver("p2", "AP_DuelSnapshot", {2, 2, 65537, 1, true, false, 1, 2, 2, 0, 0, 10, 0, 4, 5, out_code})
    bus.deliver("p2", "AP_DuelReplay", {65537, 42, out_code, w1, w2})
    local bvm = c1:battle_frame_view_model()
    assert(c1.screen == "battle" and bvm.battle.board.player[1].id == "ember_swift" and bvm.battle.board.enemy[1].id == "reed_turtle", "seat 2 replay must mirror own team to player side")
    assert(c1:skip_battle() and c1.screen == "settlement")
    assert(c1:next_round())
    -- Round 2 snapshot arrives -> client MUST transition from settlement to Round 2 shop!
    bus.deliver("p2", "AP_DuelSnapshot", {2, 2, 65538, 0, false, false, 1, 3, 1, 0, 0, 60, 0, 4, 3, 0})
    bus.deliver("p2", "AP_DuelMarket", {65538, 3, make_rel_shop(2, 10, 2)})
    assert(c1.screen == "shop" and c1:view_model().hud.round == 2, "Duel must enter Round 2 shop after next_round")

    -- 2. OnDisable -> OnEnable (detach -> attach): active duel marks disconnected until fresh snapshot arrives
    ctl1.detach()
    assert(ctl1.bridge.is_disconnected() == true)
    assert(not ctl1.bridge.send_shop_action("reroll", {}))
    assert(ctl1.attach())
    local recovery = bus.sent[#bus.sent]
    assert(recovery.name == "AP_AuthAction" and recovery.values[4] == 2
        and recovery.values[5] == 0 and recovery.values[8] > 0)
    bus.deliver("p2", "AP_DuelSnapshot", {2, 2, 65538, 0, false, false, 1, 4, 1, 0, 0, 52, recovery.values[8], 4, 3, 0})
    assert(not ctl1.bridge.is_disconnected() and not ctl1.bridge.send_shop_action("reroll", {}))
    bus.deliver("p2", "AP_DuelMarket", {65538, 4, make_rel_shop(2, 10, 2)})
    assert(ctl1.bridge.send_shop_action("reroll", {}))

    -- 3. Full OnDestroy -> OnStart rebuild recovery!
    ctl1.destroy()
    local c2, ctl2 = mount_client("p2")
    assert(c2.screen == "lobby" and c2.session == nil)
    -- Server AP_AUTH_PULSE re-delivers AP_SessionToken -> triggers authenticated lobby query
    bus.deliver("p2", "AP_SessionToken", {111, 222, 9})
    local reconn_lobby_q = bus.sent[#bus.sent]
    assert(reconn_lobby_q.name == "AP_AuthAction" and reconn_lobby_q.values[4] == 1 and reconn_lobby_q.values[5] == 0)
    -- Server replies RUNNING + participant == 1 -> triggers AP_DuelRequest(action=0) sync
    bus.deliver("p2", "AP_GameLobby", {2, 2, 0, 0, 0, reconn_lobby_q.values[7], 2, 4, 4, 2, 1, 2, 1})
    local reconn_sync = bus.sent[#bus.sent]
    assert(reconn_sync.name == "AP_AuthAction" and reconn_sync.values[4] == 2 and reconn_sync.values[5] == 0 and reconn_sync.values[6] == 65536)
    -- Server replies authoritative Round 2 snapshot + market -> full UI & match recovery!
    bus.deliver("p2", "AP_DuelSnapshot", {2, 2, 65538, 0, false, false, 1, 5, 2, 0, 0, 45, 0, 4, 3, 0})
    bus.deliver("p2", "AP_DuelMarket", {65538, 5, make_rel_shop(2, 9, 2)})
    assert(c2.screen == "shop" and c2.session and c2.session.mode == "friend_duel" and c2.session.match_id == 1)
    local vm2 = c2:view_model()
    assert(vm2.hud.round == 2 and vm2.hud.lives == 4 and vm2.hud.gold == 9)
    assert(vm2.shop.team_slots[1].id == "ember_swift", "rebuilt client must recover authoritative team and shop")
    ctl2.destroy()
end

function tests.formal_catalog_duel_wire_alignment_and_reject_unknown_codes()
    -- Every single release pet (18), token (5), and food (12) must have explicit RELEASE_ART_MAP + art layers + wire roundtrip
    assert(rel_codec.pet_count == 23 and rel_codec.food_count == 12)
    local formal_idx = petpedia.build_index(catalog, art_turtle, true)
    local diag_idx = petpedia.build_index(catalog, art_turtle, false)
    for idx, def in ipairs(release_data.pets) do
        assert(rel_codec.pet_to_wire[def.id] == idx and rel_codec.wire_to_pet[idx] == def.id)
        local map = assert(petpedia.RELEASE_ART_MAP[def.id], "missing RELEASE_ART_MAP for pet " .. def.id)
        assert(#assert(art_turtle.get(map[1], map[2])) > 0)
        assert(petpedia.get(def.id, "pet", formal_idx) and petpedia.get(def.id, "pet", diag_idx))
    end
    for id in pairs(release_data.token_by_id) do
        local w = assert(rel_codec.pet_to_wire[id])
        assert(rel_codec.wire_to_pet[w] == id)
        local map = assert(petpedia.RELEASE_ART_MAP[id], "missing RELEASE_ART_MAP for token " .. id)
        assert(#assert(art_turtle.get(map[1], map[2])) > 0)
        assert(petpedia.get(id, "token", formal_idx) and petpedia.get(id, "token", diag_idx))
    end
    for idx, def in ipairs(release_data.foods) do
        assert(rel_codec.food_to_wire[def.id] == idx and rel_codec.wire_to_food[idx] == def.id)
        local map = assert(petpedia.RELEASE_ART_MAP[def.id], "missing RELEASE_ART_MAP for food " .. def.id)
        assert(#assert(art_turtle.get(map[1], map[2])) > 0)
        assert(petpedia.get(def.id, "food", formal_idx) and petpedia.get(def.id, "food", diag_idx))
    end

    -- No silent unknown-pet/food/team/reward fallback on release codec (catches any 18-pet vs 68-pet desync!)
    local function base_raw()
        local raw = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2}
        for i = #raw + 1, 41 do raw[i] = 0 end
        return raw
    end
    local bad_pet = base_raw(); bad_pet[7] = 24
    local dec1, err1 = bridge_mod.decode_shop_wire(bad_pet, rel_codec)
    assert(dec1 == nil and err1 == "unknown_pet_code")
    local bad_food = base_raw(); bad_food[10] = 13
    local dec2, err2 = bridge_mod.decode_shop_wire(bad_food, rel_codec)
    assert(dec2 == nil and err2 == "unknown_food_code")
    local bad_team = base_raw(); bad_team[6] = 1; bad_team[12] = 60
    local dec3, err3 = bridge_mod.decode_shop_wire(bad_team, rel_codec)
    assert(dec3 == nil and err3 == "unknown_team_pet_code")
    local bad_reward = base_raw(); bad_reward[42] = 24
    local dec4, err4 = bridge_mod.decode_shop_wire(bad_reward, rel_codec)
    assert(dec4 == nil and err4 == "unknown_reward_pet_code")
end

function tests.cancel_start_ack_ci_notify_and_guest_refusal_regressions()
    local ui_online = require("turtle_ui_online")
    local client_state = require("turtle_client_state")

    local function setup(pid, allow_rejoin)
        local bus, lobby_notifies, entered = make_bus(), {}, 0
        local c = client_state.new({friend_duel = true})
        local app = {}
        for _, m in ipairs({"start_mode", "sync_server_state", "can_continue", "continue_match", "open_abandon", "abandon_match"}) do
            app[m] = function(...) return c[m](c, ...) end
        end
        local ctl
        ctl = ui_online.create({
            online_bridge_mod = bridge_mod, app = app, raw_client = c,
            require_lifecycle = true, allow_rejoin_on_boot = allow_rejoin == true,
            transport = bus.transport_for(pid),
            on_mode_enter = function() entered = entered + 1 end,
            on_refresh = function()
                if ctl then
                    local st = ctl.lobby_view()
                    lobby_notifies[#lobby_notifies + 1] = {
                        pending = st.pending, cancel_pending = st.cancel_pending,
                        phase = st.phase, can_cancel_start = st.can_cancel_start,
                    }
                end
            end,
        })
        local last = function() return bus.sent[#bus.sent] end
        return bus, c, ctl, lobby_notifies, function() return entered end, last
    end

    -- (a) Late CANCEL_START ACK (reason=0) arriving behind a newer poll clears lb.pending & notifies UI with cancel_pending=false
    do
        local bus, _, ctl, notifies, _, last = setup("host")
        bus.deliver("host", "AP_GameLobby", {0, 2, 0, 0, 0, last().values[3], 2, 0, 4, 0, 0, 0, 0})
        assert(ctl.request_mode("friend_duel"))
        local start_req = last()
        bus.deliver("host", "AP_GameLobby", {2, 2, 0, 2, 0, start_req.values[3], 2, 4, 4, start_req.values[3], 1, 1, 1})
        assert(ctl.handle_continue_or_cancel())
        local cancel_req = last()
        assert(cancel_req.values[1] == 3 and ctl.lobby_view().pending == true and ctl.lobby_view().cancel_pending == true)
        -- Poll returns ENDING (phase=3) before CANCEL_START ACK arrives
        assert(ctl.query_lobby())
        local poll_req = last()
        bus.deliver("host", "AP_GameLobby", {2, 2, 0, 0, 0, poll_req.values[3], 2, 4, 4, cancel_req.values[3], 1, 3, 1})
        assert(ctl.lobby_view().pending == false, "ENDING poll must clear CANCEL_START pending")
        assert(ctl.lobby_view().cancel_pending == false, "ENDING poll must clear ci")
        -- (b) The UI refresh triggered by that poll MUST already see cancel_pending == false!
        local last_ui = notifies[#notifies]
        assert(last_ui and last_ui.cancel_pending == false and last_ui.pending == false and last_ui.phase == 3,
            "UI notification must observe cleared ci on ENDING")
        -- Late stale CANCEL_START ACK (reason=0) arriving afterwards stays clean
        bus.deliver("host", "AP_GameLobby", {2, 2, 0, 3, 0, cancel_req.values[3], 2, 4, 4, cancel_req.values[3], 1, 3, 1})
        assert(ctl.lobby_view().pending == false and ctl.lobby_view().cancel_pending == false)
    end

    -- (a2) Late stale CANCEL_START ACK (reason=0) when poll was still STARTING clears lb.pending immediately (no 6s leak)
    do
        local bus, _, ctl, _, _, last = setup("host2")
        bus.deliver("host2", "AP_GameLobby", {0, 2, 0, 0, 0, last().values[3], 2, 0, 4, 0, 0, 0, 0})
        assert(ctl.request_mode("friend_duel"))
        bus.deliver("host2", "AP_GameLobby", {2, 2, 0, 2, 0, last().values[3], 2, 4, 4, last().values[3], 1, 1, 1})
        assert(ctl.handle_continue_or_cancel())
        local cancel_req = last()
        assert(ctl.query_lobby())
        local poll_req = last()
        -- Poll returns STARTING (still phase=1, advances last_view past cancel_req)
        bus.deliver("host2", "AP_GameLobby", {2, 2, 0, 0, 0, poll_req.values[3], 2, 4, 4, 2, 1, 1, 1})
        assert(ctl.lobby_view().pending == true)
        -- Now late CANCEL_START ACK (reason=0) arrives as stale_view -> must clear lb.pending immediately!
        bus.deliver("host2", "AP_GameLobby", {2, 2, 0, 3, 0, cancel_req.values[3], 2, 4, 4, cancel_req.values[3], 1, 3, 1})
        assert(ctl.lobby_view().pending == false and ctl.lobby_view().cancel_pending == false,
            "late CANCEL_START ACK (reason=0) must not leak lb.pending")
    end

    -- (c) Non-starter guest in STARTING: blocked in lobby UI, AND if reconnected directly into STARTING and server refuses (reason=9), does NOT auto-forfeit RUNNING!
    do
        local bus, _, ctl, _, _, last = setup("guest_synced")
        -- Synced as guest (duel_reason=6, room_reason=4)
        bus.deliver("guest_synced", "AP_GameLobby", {0, 2, 0, 0, 0, last().values[3], 2, 6, 4, 0, 0, 0, 0})
        -- Host starts duel -> broadcast STARTING
        bus.deliver("guest_synced", "AP_GameLobby", {2, 2, 0, 2, 0, 0, 2, 4, 4, 0, 1, 1, 1})
        local st = ctl.lobby_view()
        assert(st.starting == true and st.can_cancel_start == false, "known guest must have can_cancel_start == false")
        local sent_before = #bus.sent
        assert(not ctl.handle_continue_or_cancel() and #bus.sent == sent_before)
        assert(not ctl.bridge.cancel_pending() and not ctl.lobby_view().cancel_pending)
    end
    do
        local bus, c, ctl, _, entered, last = setup("guest_reconn", true)
        -- Guest reconnects directly into STARTING (never saw IDLE, so is_starter == nil)
        bus.deliver("guest_reconn", "AP_GameLobby", {2, 2, 0, 0, 0, last().values[3], 2, 4, 4, 0, 1, 1, 1})
        assert(ctl.handle_continue_or_cancel())
        local cancel_req = last()
        assert(cancel_req.values[1] == 3)
        -- Server refuses guest CANCEL_START with reason=9 while still STARTING -> MUST clear ci immediately!
        bus.deliver("guest_reconn", "AP_GameLobby", {2, 2, 0, 3, 9, cancel_req.values[3], 2, 4, 4, cancel_req.values[3], 1, 1, 1})
        assert(ctl.lobby_view().cancel_pending == false and ctl.lobby_view().can_cancel_start == false)
        -- Now match transitions STARTING -> RUNNING -> guest must NOT auto-forfeit, must enter match normally!
        assert(ctl.query_lobby())
        bus.deliver("guest_reconn", "AP_GameLobby", {2, 2, 0, 0, 0, last().values[3], 2, 4, 4, cancel_req.values[3], 1, 2, 1})
        local sent_after = last()
        assert(sent_after.name == "AP_DuelRequest" and sent_after.values[1] == 0,
            "refused guest must sync into RUNNING duel, never send LEAVE_MATCH")
        local raw = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2}
        for i = #raw + 1, 41 do raw[i] = 0 end
        bus.deliver("guest_reconn", "AP_DuelSnapshot", {2, 1, 65537, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
        bus.deliver("guest_reconn", "AP_DuelMarket", {65537, 1, raw})
        assert(entered() == 1 and c.screen == "shop", "guest must enter RUNNING duel cleanly")
    end
end

function tests.duel_mid_battle_mid_settlement_rebuild_and_disconnect_shop_ux()
    local ui_online = require("turtle_ui_online")
    local ui_shop = require("turtle_ui_shop")
    local client_state = require("turtle_client_state")
    local bus = make_bus()

    local function mount(pid)
        local c = client_state.new({friend_duel = true})
        local app = {}
        for _, m in ipairs({"start_mode", "sync_server_state", "can_continue", "continue_match", "open_abandon", "abandon_match", "report_online_error"}) do
            app[m] = function(...) return c[m](c, ...) end
        end
        local ctl = ui_online.create({
            online_bridge_mod = bridge_mod, app = app, raw_client = c,
            require_lifecycle = true, allow_rejoin_on_boot = true, transport = bus.transport_for(pid),
        })
        return c, ctl
    end

    local function make_shop_stage()
        local function mk(name)
            return {name = name, text = "", imageColor = nil, fontColor = nil, bgColor = nil, visible = true, active = true,
                children = {},
                SetAnchoredPosition = function() end, SetSizeDelta = function() end,
                SetImage = function() end, SetLocalScale = function() end,
                SetActive = function(self, v) self.active = v end,
                SetVisible = function(self, v) self.visible = v end,
                GetChild = function(self, child)
                    if not self.children[child] then self.children[child] = mk(child) end
                    return self.children[child]
                end}
        end
        return mk("Stage")
    end

    local function render_shop(stg, pool, vm)
        local saved_enum, saved_color = _G.Enum, _G.Color
        _G.Enum = {ImageSource = {StaticReference = 1}, ImageType = {Stretch = 2, Sliced = 3}}
        _G.Color = function(r, g, b, a) return {r, g, b, a} end
        local ok, err = pcall(ui_shop.render, stg, pool, vm, {show_fb = false})
        _G.Enum, _G.Color = saved_enum, saved_color
        assert(ok, "ui_shop.render failed: " .. tostring(err))
    end

    local function make_rel_shop(round, gold, pet_code)
        local raw = {round, 1, gold, 0, 0, 1, 1, 2, 3, 1, 2, pet_code, 10, 2, 3, 1, 0}
        for i = #raw + 1, 41 do raw[i] = 0 end
        return raw
    end

    -- 1. OnDestroy -> OnStart rebuild MID-BATTLE (phase_id == 3): BtnBattle must show "正在开战…" and be disabled/blocked!
    local c1, ctl1 = mount("duel_battle")
    bus.deliver("duel_battle", "AP_SessionToken", {501, 601, 11})
    bus.deliver("duel_battle", "AP_GameLobby", {2, 2, 0, 0, 0, bus.sent[#bus.sent].values[7], 2, 4, 4, 1, 1, 2, 1})
    bus.deliver("duel_battle", "AP_DuelSnapshot", {2, 1, 65537, 3, true, false, 0, 4, 2, 0, 0, 0, 0, 5, 5, 0})
    bus.deliver("duel_battle", "AP_DuelMarket", {65537, 4, make_rel_shop(1, 7, 1)})
    assert(c1.screen == "shop" and c1:room_battle_starting() == true and c1:room_battle_input_blocked() == true)
    local stg = make_shop_stage()
    local pool = {clear_all = function() end, place = function() end, begin_frame = function() end, end_frame = function() end}
    render_shop(stg, pool, c1:view_model())
    local sf = stg:GetChild("ShopFront")
    assert(semantic_text(sf:GetChild("BtnBattleLabel")) == "正在开战…", "Duel phase=3 must show starting text, never active 出战!")
    assert(sf:GetChild("BtnBattleHit").active == false, "Duel phase=3 must deactivate BtnBattleHit")
    assert(sf:GetChild("ToastBar").text == "正在开战…", "Duel phase=3 toast must show starting text")

    -- 2. OnDisable -> OnEnable disconnect UX in Duel: shows "等待同步…", deactivates BtnBattleHit, toast shows disconnect status
    ctl1.detach()
    assert(c1:room_battle_input_blocked() == true)
    render_shop(stg, pool, c1:view_model())
    assert(semantic_text(sf:GetChild("BtnBattleLabel")) == "等待同步…")
    assert(sf:GetChild("BtnBattleHit").active == false)
    assert(sf:GetChild("ToastBar").text == "连接已断开，等待重新同步…")
    ctl1.destroy()

    -- 3. OnDestroy -> OnStart rebuild MID-SETTLEMENT (phase_id == 1) with replay -> recovers battle replay & settlement!
    local c2, ctl2 = mount("duel_settle")
    bus.deliver("duel_settle", "AP_SessionToken", {502, 602, 11})
    bus.deliver("duel_settle", "AP_GameLobby", {2, 2, 0, 0, 0, bus.sent[#bus.sent].values[7], 2, 4, 4, 1, 1, 2, 1})
    local t1 = {{id = "reed_turtle", uid = 1, attack = 1, health = 4, level = 1}}
    local t2 = {{id = "ember_swift", uid = 2, attack = 2, health = 2, level = 1}}
    local expected = release_battle.resolve(t1, t2, 77, release_data)
    local out_code = ({win = 1, loss = 2, draw = 3})[expected.outcome]
    local w1 = assert(bridge_mod.encode_formation(t1, "duel", rel_codec))
    local w2 = assert(bridge_mod.encode_formation(t2, "duel", rel_codec))
    bus.deliver("duel_settle", "AP_DuelSnapshot", {2, 1, 65537, 1, true, false, 1, 6, 2, 0, 0, 8, 0, 5, 4, out_code})
    bus.deliver("duel_settle", "AP_DuelMarket", {65537, 6, make_rel_shop(1, 7, 1)})
    bus.deliver("duel_settle", "AP_DuelReplay", {65537, 77, out_code, w1, w2})
    assert(c2.screen == "battle" and c2:skip_battle() and c2.screen == "settlement")
    assert(c2.last_settlement.mode == "friend_duel" and c2.last_settlement.lives == 5 and c2.last_settlement.can_next_round == true)
    ctl2.destroy()
end
local names = {}
for k in pairs(tests) do names[#names + 1] = k end
table.sort(names)
for _, name in ipairs(names) do
    tests[name]()
    print("PASS: " .. name)
end
print(string.format("ALL %d ONLINE BRIDGE TESTS PASSED (%s)", #names, _VERSION))
