local bridge_module
if arg[1] then
    package.path = arg[1] .. "/?.lua"
    bridge_module = require("turtle_client_pkg").online_bridge
else
    package.path = "src/?.lua;platform/?.lua;" .. package.path
    bridge_module = require("turtle_online_bridge")
end

local clients = {}
local output = {}
local function encode(value)
    return value == nil and "-" or tostring(value)
end

local function emit(...)
    output[#output + 1] = table.concat(table.pack(...), "\t")
end

local function create(player)
    local handlers = {}
    local script = {}
    function script:RegisterServerSignalHandler(name, handler) handlers[name] = handler end
    function script:UnregisterServerSignalHandler(name) handlers[name] = nil end

    local game = {}
    function game.ServerSignal(name)
        local values = {}
        local signal = {}
        function signal:AddBool(value) values[#values + 1] = tostring(value) end
        function signal:AddInt(value) values[#values + 1] = tostring(value) end
        function signal:SendSignal() emit("signal", player, name, table.unpack(values)) end
        return signal
    end

    local bridge = bridge_module.new({
        script = script, game = game,
        on_mode_started = function(mode) emit("start", player, mode) end,
    })
    clients[player] = { bridge = bridge, handlers = handlers }
    assert(bridge.connect())
end

for command in io.lines() do
    local words = {}
    for word in command:gmatch("[^\t]+") do words[#words + 1] = word end
    local verb, player = words[1], words[2]
    local client = clients[player]
    if verb == "connect" then
        create(player)
    elseif verb == "detach" then
        client.bridge.detach()
    elseif verb == "attach" then
        assert(client.bridge.attach())
    elseif verb == "receive" then
        local values = {}
        for i = 4, #words do values[i - 3] = tonumber(words[i]) or words[i] end
        assert(client.handlers[words[3]], words[3])(nil, values)
    elseif verb == "duel_shop_fixture" then
        local round = assert(math.tointeger(tonumber(words[3]))) * 65536 + 1
        local seat = player == "A" and 1 or 2
        local stock = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2}
        for i = #stock + 1, 41 do stock[i] = 0 end
        client.handlers.AP_DuelSnapshot(nil, {2, seat, round, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
        client.handlers.AP_DuelMarket(nil, {round, 1, stock})
    elseif verb == "update" then
        client.bridge.update(assert(tonumber(words[3])))
    elseif verb == "choose" then
        local ok, reason = client.bridge.request_mode(words[3])
        emit("choice", encode(ok), encode(reason))
    elseif verb == "cancel" then
        local ok, reason = client.bridge.cancel_pending()
        emit("cancel", encode(ok), encode(reason))
    elseif verb == "state" then
        local state = client.bridge.lobby_state()
        emit("state", encode(state.synced), encode(state.mode), encode(state.pending),
            encode(state.can_start_duel), encode(state.can_start_room), encode(state.friend_ready))
    else
        error("unknown test command: " .. verb)
    end
    for _, row in ipairs(output) do io.write("FIXTURE\t", row, "\n") end
    output = {}
    io.write("FIXTURE\tdone\n")
    io.flush()
end
