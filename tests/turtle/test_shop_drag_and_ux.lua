package.path = "./src/?.lua;./platform/?.lua;" .. package.path

-- End-to-end Lua 5.3/5.4 test for native Miliastra shop drag-and-drop (CursorBeginDrag/Drag/EndDrag),
-- click-to-select compatibility, and clean ToastBar (no beginner 1/3..3/3 clutter).

_G.Enum = {
    ImageSource = { StaticReference = "StaticReference" },
    ImageType = { Stretch = "Stretch", Basic = "Basic" },
    CursorEventType = {
        CursorClick = "CursorClick",
        CursorDown = "CursorDown",
        CursorUp = "CursorUp",
        CursorBeginDrag = "CursorBeginDrag",
        CursorDrag = "CursorDrag",
        CursorEndDrag = "CursorEndDrag",
    },
}
_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a or 255 } end

local canvas_w, canvas_h, stage_scale = 1600, 900, 1.25
_G.game = {
    GetUICanvasSize = function() return canvas_w, canvas_h end,
}

local common = require("turtle_ui_common")

local function make_node(name, x, y, w, h, children)
    local node = {
        name = name, x = x or 0, y = y or 0, w = w or 0, h = h or 0,
        sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0,
        active = true, visible = true, alive = true,
        text = "", imageColor = nil, bgColor = nil, fontColor = nil,
        children = {}, listeners = {}, last_sibling_calls = 0,
    }
    for _, ch in ipairs(children or {}) do node.children[ch.name] = ch end
    function node:GetChild(cname) return self.children[cname] end
    function node:FindChild(path)
        local cur = self
        for part in string.gmatch(path, "[^/]+") do
            if not cur then return nil end
            cur = cur.children[part]
        end
        return cur
    end
    function node:SetAnchoredPosition(nx, ny) self.x, self.y = nx, ny end
    function node:GetAnchoredPosition() return self.x, self.y end
    function node:SetSizeDelta(nw, nh) self.w, self.h = nw, nh end
    function node:SetLocalScale(sx, sy, sz) self.sx, self.sy, self.sz = sx, sy, sz or 1 end
    function node:GetLocalScale() return self.sx, self.sy, self.sz end
    function node:SetLocalRotation(rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end
    function node:SetVisible(v) self.visible = v == true end
    function node:SetActive(a) self.active = a == true end
    function node:SetImage(_, id) self.imageId = id end
    function node:SetAsLastSibling() self.last_sibling_calls = self.last_sibling_calls + 1 end
    function node:AddCursorEventListener(ev, fn)
        self.listeners[ev] = self.listeners[ev] or {}
        table.insert(self.listeners[ev], fn)
    end
    function node:RemoveCursorEventListener(ev, fn)
        local list = self.listeners[ev]
        if not list then return end
        for i = #list, 1, -1 do if list[i] == fn then table.remove(list, i) end end
    end
    function node:fire(ev, payload)
        for _, fn in ipairs(self.listeners[ev] or {}) do fn(payload) end
    end
    return node
end

local function make_btn(prefix)
    return { make_node(prefix .. "Bg"), make_node(prefix .. "Label"), make_node(prefix .. "Hit") }
end

local function add_all(dst, list)
    for _, item in ipairs(list) do dst[#dst + 1] = item end
end

local function build_mock_root()
    local slots = {}
    for i = 1, 13 do
        local layers = {}
        for l = 1, common.SLOT_CAPS[i] do layers[#layers + 1] = make_node("Layer" .. l) end
        layers[#layers + 1] = make_node("FlashOverlay")
        slots[#slots + 1] = make_node("Slot" .. i, 0, 0, 96, 96, layers)
    end

    local bases = {}
    for i = 1, 5 do
        bases[#bases + 1] = make_node("TeamPad" .. i, common.COORDS.shop_team_x[i], common.COORDS.shop_team_y - 28, 108, 24)
        bases[#bases + 1] = make_node("OfferFrame" .. i)
        bases[#bases + 1] = make_node("OfferPaper" .. i)
    end
    for i = 1, 2 do
        bases[#bases + 1] = make_node("FoodFrame" .. i)
        bases[#bases + 1] = make_node("FoodPaper" .. i)
    end
    bases[#bases + 1] = make_node("RewardFrame")
    bases[#bases + 1] = make_node("RewardPaper")

    local team_cards = {}
    for i = 1, 5 do
        team_cards[#team_cards + 1] = make_node("Team" .. i, 0, 0, 132, 174, {
            make_node("LvPill"), make_node("PerkTag"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Name"), make_node("Hit"),
        })
    end
    local offer_cards = {}
    for i = 1, 5 do
        offer_cards[#offer_cards + 1] = make_node("Offer" .. i, 0, 0, 134, 202, {
            make_node("TopLeft"), make_node("TopRight"), make_node("CoinIcon"), make_node("FreezeIcon"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Name"), make_node("Hit"),
        })
    end
    for i = 1, 2 do
        offer_cards[#offer_cards + 1] = make_node("Food" .. i, 0, 0, 134, 202, {
            make_node("TopRight"), make_node("CoinIcon"), make_node("FreezeIcon"),
            make_node("EffectTag"), make_node("Name"), make_node("Hit"),
        })
    end
    offer_cards[#offer_cards + 1] = make_node("Reward1", 0, 0, 136, 202, {
        make_node("TopTag"), make_node("CoinIcon"),
        make_node("AtkFace"), make_node("AtkVal"),
        make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
        make_node("Name"), make_node("Hit"),
    })

    local hud_ch = {
        make_node("GoldBg"), make_node("GoldIcon"), make_node("GoldVal"),
        make_node("LivesBg"), make_node("LivesIcon"), make_node("LivesVal"),
        make_node("WinsBg"), make_node("WinsIcon"), make_node("WinsVal"),
        make_node("RoundBg"), make_node("RoundIcon"), make_node("RoundVal"),
    }
    add_all(hud_ch, make_btn("BtnStandings"))
    add_all(hud_ch, make_btn("BtnCodex"))
    add_all(hud_ch, make_btn("BtnSettings"))
    add_all(hud_ch, make_btn("BtnLobby"))

    local lobby_ch = { make_node("TitleText"), make_node("Subtitle"), make_node("LobbyTip") }
    for _, b in ipairs({"BtnRoom", "BtnArena", "BtnDuel", "BtnContinue", "BtnCodex", "BtnGuide", "BtnSettings", "BtnExit"}) do
        add_all(lobby_ch, make_btn(b))
    end

    local sf_ch = {
        make_node("FrontSign"), make_node("ShelfSign"),
        make_node("BtnFoodNextLabel"), make_node("BtnFoodNextHit"),
        make_node("Tooltip", 392, 214, 464, 152, {
            make_node("Paper"), make_node("Header"),
            make_node("TipTierBg"), make_node("TipTierVal"),
            make_node("TipCoinIcon"), make_node("TipCoinVal"),
            make_node("Body"),
        }),
        make_node("BtnRerollCoin"), make_node("BtnSellCoin"),
        make_node("ToastBar", 132, -314, 412, 48),
    }
    for _, b in ipairs({"BtnReroll", "BtnFreeze", "BtnSell", "BtnBattle"}) do add_all(sf_ch, make_btn(b)) end

    local ov_ch = {
        make_node("Scrim"), make_node("ModalPaper"), make_node("ModalTitle"),
        make_node("SettingsBody", 0, 0, 0, 0, {
            make_node("ToggleSoundLabel"), make_node("ToggleSoundHit"),
            make_node("ToggleShakeLabel"), make_node("ToggleShakeHit"),
            make_node("ToggleSpeedLabel"), make_node("ToggleSpeedHit"),
            make_node("ToggleTipsLabel"), make_node("ToggleTipsHit"),
        }),
        make_node("StandingsBody", 0, 0, 0, 0, { make_node("ColLeft"), make_node("ColRight") }),
        make_node("GuideBody"),
    }
    add_all(ov_ch, make_btn("BtnClose"))
    add_all(ov_ch, make_btn("BtnConfirm"))

    local stage = make_node("Stage", 0, 0, 1280, 720, {
        make_node("SceneBg", 0, 0, 1280, 720, { make_node("BattleRightBg"), make_node("WoodShelfBg") }),
        make_node("LobbyBase"),
        make_node("UnitBases", 0, 0, 1280, 720, bases),
        make_node("SettlementBase"),
        make_node("PetpediaBase"),
        make_node("PortraitPool", 0, 0, 1280, 720, slots),
        make_node("TopHud", 0, 322, 1280, 56, hud_ch),
        make_node("LobbyFront", 0, 0, 1280, 720, lobby_ch),
        make_node("TeamFront", 0, 0, 1280, 720, team_cards),
        make_node("OfferFront", 0, 0, 1280, 720, offer_cards),
        make_node("ShopFront", 0, 0, 1280, 720, sf_ch),
        make_node("BattleFront"),
        make_node("SettlementFront"),
        make_node("PetpediaFront"),
        make_node("Overlays", 0, 0, 1280, 720, ov_ch),
    })
    stage:SetLocalScale(stage_scale, stage_scale, 1)
    return make_node("AutoPetsTurtleV3", 0, 0, 1280, 720, { stage }), stage
end

-- Provide turtle_client_pkg shim for platform/turtle_ui.lua
local client_state = require("turtle_client_state")
local test_client
package.loaded["turtle_client_pkg"] = {
    ui_common = common,
    ui_shop = require("turtle_ui_shop"),
    ui_battle = require("turtle_ui_battle"),
    ui_overlays = require("turtle_ui_overlays"),
    ui_online = nil,
    online_bridge = nil,
    create_client = function(opts)
        local c = client_state.new(opts)
        test_client = c
        local wrap = { raw = c }
        for k, v in pairs(client_state) do
            if type(v) == "function" and k ~= "new" then
                wrap[k] = function(...) return v(c, ...) end
            end
        end
        return wrap
    end,
}

local root, stage = build_mock_root()
local seed = 7
_G.script = {
    object = root,
    EnableUpdate = function() end,
    GetParam = function(_, k) if k == "seed" then return seed end end,
}

dofile("./platform/turtle_ui.lua")
OnStart()

local function ui_ev(stage_x, stage_y, touch_id)
    local ux = canvas_w * 0.5 + stage_x * stage_scale
    local uy = canvas_h * 0.5 + stage_y * stage_scale
    return {
        touchId = touch_id or 1,
        GetUIPos = function() return ux, uy end,
    }
end

local function drag_to(hit_node, x0, y0, x1, y1, touch_id, skip_down)
    local ev0 = ui_ev(x0, y0, touch_id)
    local ev1 = ui_ev(x1, y1, touch_id)
    if not skip_down then hit_node:fire("CursorDown", ev0) end
    hit_node:fire("CursorBeginDrag", ev0)
    hit_node:fire("CursorDrag", ev1)
    return ev1
end

local function drag_between(hit_node, x0, y0, x1, y1, touch_id)
    local ev1 = drag_to(hit_node, x0, y0, x1, y1, touch_id)
    hit_node:fire("CursorEndDrag", ev1)
    -- Trailing click from mouse release must be ignored after a drag
    hit_node:fire("CursorClick", ev1)
end

-- Enter Arena shop
stage:FindChild("LobbyFront/BtnArenaHit"):fire("CursorClick")
local toast = stage:FindChild("ShopFront/ToastBar")
assert(not string.find(toast.text or "", "新手", 1, true), "ToastBar must not show cluttered beginner 1/3..3/3 text")
assert(toast.visible == false, "ToastBar must be hidden when idle on round 1")
assert(stage:FindChild("TopHud/GoldVal").text == "10", "started with 10 gold")

-- 1. Drag Offer1 -> Team1 (Desktop 1600x900 @ 1.25x scale)
local offer1_hit = stage:FindChild("OfferFront/Offer1/Hit")
drag_between(offer1_hit, common.COORDS.shop_offer_x[1], common.COORDS.shop_shelf_y,
    common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, 10)
assert(stage:FindChild("TopHud/GoldVal").text == "7", "dragging Offer1 onto Team1 must buy pet (10 -> 7 gold)")
assert(stage:FindChild("TeamFront/Team1/Name").visible == true, "Team1 must now hold the dragged pet")

-- 2. Drag Offer2 -> Team2
local offer2_hit = stage:FindChild("OfferFront/Offer2/Hit")
drag_between(offer2_hit, common.COORDS.shop_offer_x[2], common.COORDS.shop_shelf_y,
    common.COORDS.shop_team_x[2], common.COORDS.shop_team_y, 11)
assert(stage:FindChild("TopHud/GoldVal").text == "4", "dragging Offer2 onto Team2 must buy second pet (7 -> 4 gold)")
local name1_before = stage:FindChild("TeamFront/Team1/Name").text
local name2_before = stage:FindChild("TeamFront/Team2/Name").text

-- 3. Drag Team1 -> Team2 (swap or merge if same species)
local team1_hit = stage:FindChild("TeamFront/Team1/Hit")
drag_between(team1_hit, common.COORDS.shop_team_x[1], common.COORDS.shop_team_y,
    common.COORDS.shop_team_x[2], common.COORDS.shop_team_y, 12)
if name1_before ~= name2_before then
    assert(stage:FindChild("TeamFront/Team1/Name").text == name2_before, "dragging Team1 -> Team2 must swap positions")
    assert(stage:FindChild("TeamFront/Team2/Name").text == name1_before, "dragging Team1 -> Team2 must move Team1 to Team2")
else
    assert(stage:FindChild("TeamFront/Team2/Name").visible == false, "dragging same-species Team1 -> Team2 must merge")
end

-- 4. Drag Offer3 -> Freeze button (freezes offer)
local offer3_hit = stage:FindChild("OfferFront/Offer3/Hit")
drag_between(offer3_hit, common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, -340, -314, 13)
assert(stage:FindChild("OfferFront/Offer3/FreezeIcon").visible == true, "dragging Offer3 onto Freeze button must freeze it")

-- 5. Drag Offer3 -> Freeze button again (unfreezes offer)
drag_between(offer3_hit, common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, -340, -314, 14)
assert(stage:FindChild("OfferFront/Offer3/FreezeIcon").visible == false, "dragging frozen Offer3 onto Freeze button must unfreeze it")

-- 6. Drag Food1 -> Team1 (Mobile 1280x720 @ 1.0x scale)
canvas_w, canvas_h, stage_scale = 1280, 720, 1.0
stage:SetLocalScale(1.0, 1.0, 1.0)
local food1_hit = stage:FindChild("OfferFront/Food1/Hit")
drag_between(food1_hit, common.COORDS.shop_food_x[1], common.COORDS.shop_shelf_y,
    common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, 15)
assert(stage:FindChild("TopHud/GoldVal").text == "1", "dragging Food1 onto Team1 must feed pet (4 -> 1 gold)")

-- 7. Drag Team1 -> Sell button (sells pet & earns +1 gold)
drag_between(team1_hit, common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, -170, -314, 16)
assert(stage:FindChild("TopHud/GoldVal").text == "2", "dragging Team1 onto Sell button must sell pet (1 -> 2 gold)")

-- 8. Drag & release on empty area cancels cleanly without leaving selection
drag_between(offer3_hit, common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, 500, 200, 17)
assert(stage:FindChild("ShopFront/Tooltip").visible == false, "cancelled drag must not trigger trailing click/selection")

-- 9. Feedback TTL expires -> ToastBar hides cleanly (no idle clutter)
OnUpdate(5.0)
assert(toast.visible == false, "ToastBar must hide cleanly after transient feedback expires")
assert(toast.text == "", "ToastBar text must be empty when idle")

-- 10. Click-to-select still works seamlessly
offer3_hit:fire("CursorDown", ui_ev(common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, 18))
offer3_hit:fire("CursorClick", ui_ev(common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, 18))
assert(stage:FindChild("ShopFront/Tooltip").visible == true, "normal click on Offer3 still selects and shows tooltip")

OnDestroy()

-- A valid hover is only a preview. A matching release with no coordinates cancels it.
local offer_x, team_x = common.COORDS.shop_offer_x, common.COORDS.shop_team_x
local shelf_y, team_y = common.COORDS.shop_shelf_y, common.COORDS.shop_team_y
local offer1_path, team1_path = "OfferFront/Offer1", "TeamFront/Team1"

local function read_shop_state()
    local team1 = stage:FindChild(team1_path .. "/Name")
    local team2 = stage:FindChild("TeamFront/Team2/Name")
    local offer = stage:FindChild(offer1_path)
    return string.format("gold=%s, team1=%s, team2=%s, offer1=%s, frozen=%s",
        stage:FindChild("TopHud/GoldVal").text,
        team1.visible and team1.text or "empty",
        team2.visible and team2.text or "empty",
        offer.visible and offer:GetChild("Name").text or "empty",
        tostring(offer.visible and offer:GetChild("FreezeIcon").visible))
end

local cases = {
    {name = "buy", team_size = 0, source = offer1_path, x = offer_x[1], y = shelf_y,
        target_x = team_x[1], target_y = team_y, hint = "松手购买"},
    {name = "merge", team_size = 2, source = team1_path, x = team_x[1], y = team_y,
        target_x = team_x[2], target_y = team_y, hint = "松手合体"},
    {name = "sell", team_size = 1, source = team1_path, x = team_x[1], y = team_y,
        target_x = -170, target_y = -314, hint = "松手出售 +1"},
    {name = "freeze", team_size = 0, source = offer1_path, x = offer_x[1], y = shelf_y,
        target_x = -340, target_y = -314, hint = "松手冻结"},
    {name = "freeze without CursorDown", team_size = 0, source = offer1_path, x = offer_x[1], y = shelf_y,
        target_x = -340, target_y = -314, hint = "松手冻结", skip_down = true},
}

local failures = {}
for _, case in ipairs(cases) do
    seed = 11 -- The first two offers are the same species, so Team1 -> Team2 is a merge.
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    local ok, err = pcall(function()
        stage:FindChild("LobbyFront/BtnArenaHit"):fire("CursorClick")
        for i = 1, case.team_size do
            drag_between(stage:FindChild("OfferFront/Offer" .. i .. "/Hit"),
                offer_x[i], shelf_y, team_x[i], team_y, i)
        end
        OnUpdate(5.0) -- Clear feedback from fixture purchases before starting the drag.
        local before = read_shop_state()
        local hit = stage:FindChild(case.source .. "/Hit")
        local release = drag_to(hit, case.x, case.y, case.target_x, case.target_y, 20, case.skip_down)
        local drag_toast = stage:FindChild("ShopFront/ToastBar")
        assert(drag_toast.visible and drag_toast.text == case.hint,
            "fixture must preview " .. case.hint .. ", got " .. tostring(drag_toast.text))
        hit:fire("CursorEndDrag", {touchId = release.touchId})
        local after = read_shop_state()
        local preview_cleared = not drag_toast.visible
        hit:fire("CursorClick", release)
        assert(after == before, "coordinate-less release must cancel (" .. before .. " -> " .. after .. ")")
        assert(preview_cleared, "cancellation must clear the drop preview")
        assert(not stage:FindChild("ShopFront/Tooltip").visible, "trailing click must not select")
        assert(read_shop_state() == before, "trailing click must not commit")

        drag_to(hit, case.x, case.y, 500, 200, 21)
        hit:fire("CursorEndDrag", ui_ev(case.target_x, case.target_y, 21))
        assert(read_shop_state() ~= before, "a subsequent release with valid coordinates must commit")
    end)
    OnDestroy()
    if not ok then failures[#failures + 1] = case.name .. ": " .. tostring(err) end
end
assert(#failures == 0, table.concat(failures, "\n"))


-- Replay native room signals while a real Team1 drag is in progress.
local bridge = require("turtle_online_bridge")
local codec = bridge.build_wire_codec(require("autopets.release_data"), "release")
local pkg = package.loaded["turtle_client_pkg"]
pkg.ui_online, pkg.online_bridge = require("turtle_ui_online"), bridge
dofile("./platform/turtle_ui.lua")

local handlers, sent
function script:RegisterServerSignalHandler(name, handler) handlers[name] = handler end
function script:UnregisterServerSignalHandler(name) handlers[name] = nil end
function game.ServerSignal(name)
    local fields, signal = {}, {}
    function signal:AddInt(value) fields[#fields + 1] = value end
    signal.AddBool = signal.AddInt
    function signal:SendSignal() sent[#sent + 1] = {name = name, fields = fields} end
    return signal
end

local function last_lobby_request()
    for i = #sent, 1, -1 do
        if sent[i].name == "AP_GameChooseMode" then return sent[i].fields end
    end
    error("expected a lobby request")
end

local function room_view(revision, round, sequence, uid, remaining, ack, market)
    local team = {{id = "reed_turtle", uid = uid}, {id = "reed_turtle", uid = 2}}
    local formation = assert(bridge.encode_formation(team, "room", codec))
    local wire = {round, 1, 4, 0, 0, formation[1], market and market.pet or 0, 0, 0,
        market and market.food or 0, 0}
    for i = 2, #formation do wire[#wire + 1] = formation[i] end
    for i = #wire + 1, 41 do wire[i] = 0 end
    handlers.AP_RoomView(nil, {revision, 2, 65536 + round, 1, sequence, 1, 0, false,
        {5,5,5,5,5,5,5,5}, {}, {}, {}, wire, ack or 0, remaining})
end

local function shop_packets()
    local out = {}
    for _, packet in ipairs(sent) do
        local fields = packet.fields
        if packet.name == "AP_AuthAction" and fields[4] == 3 and fields[5] >= 10 then
            out[#out + 1] = fields
        end
    end
    return out
end

local room_cases = {
    {name = "replaced source cannot merge", uid = 3, x = team_x[2], y = team_y},
    {name = "replaced source cannot sell", uid = 3, x = -170, y = -358},
    {name = "new round cannot use old drag", round = 2, x = team_x[2], y = team_y},
    {name = "same source merges at pocket edge", x = team_x[2] + 72, y = team_y, action = 15},
    {name = "same source sells at boundary", x = -170, y = -358, action = 13},
    {name = "release outside sell boundary cancels", x = -170, y = -359},
    {name = "release offscreen cancels", x = -170, y = -361},
    {name = "release without coordinates cancels"},
}
for _, case in ipairs(room_cases) do
    sent, handlers = {}, {}
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    local ok, err = pcall(function()
        handlers.AP_GameLobby(nil, {0,1,0,0,0,last_lobby_request()[3],1,1,0,0,0,0,0})
        stage:FindChild("LobbyFront/BtnRoomHit"):fire("CursorClick")
        local request = last_lobby_request()
        assert(request[1] == 8, "expected room mode request")
        handlers.AP_GameLobby(nil, {8,1,0,8,0,request[3],1,1,0,request[3],1,2,1})
        handlers.AP_SessionToken(nil, {1,2,3})
        room_view(1, 1, 1, 1, 60)
        local hit = stage:FindChild(team1_path .. "/Hit")
        local toast = stage:FindChild("ShopFront/ToastBar")
        local hover = drag_to(hit, team_x[1], team_y, team_x[2], team_y, 30)
        assert(toast.visible and toast.text == "松手合体", "expected same-species drag preview")
        local round, uid = case.round or 1, case.uid or 1
        local sequence = (case.uid or case.round) and 2 or 1
        room_view(2, round, sequence, uid, 59)
        local online = test_client.session.online_bridge
        local match = online.match_state()
        assert(match.revision == 2 and match.round == round and match.remaining == 59
            and match.shop.team[1].uid == uid, "expected updated room snapshot")

        local release = case.x and ui_ev(case.x, case.y, 30) or {touchId = hover.touchId}
        hit:fire("CursorEndDrag", release)
        local sent_shop = shop_packets()
        local expected = case.action and 1 or 0
        assert(#sent_shop == expected, string.format("expected %d shop packets, got %d (action %s)",
            expected, #sent_shop, tostring(sent_shop[1] and sent_shop[1][5])))
        if case.action then
            local packet = sent_shop[1]
            assert(packet[5] == case.action and packet[6] == 65537 and packet[7] == sequence)
            assert(packet[8] == (case.action == 15 and 1 or 0) and packet[9] == (case.action == 15 and 2 or 1))
            room_view(3, round, sequence + 1, uid, 58, packet[11])
            assert(online.pending_action() == nil, "fixture must acknowledge the first operation")
        else
            assert(not toast.visible, "cancellation must clear the drop preview")
            assert(stage:FindChild("TopHud/GoldVal").text == "4", "cancellation must leave gold unchanged")
        end
        hit:fire("CursorEndDrag", release)
        hit:fire("CursorClick", hover)
        assert(#shop_packets() == expected, "duplicate release or trailing click sent another operation")
        assert(not stage:FindChild("ShopFront/Tooltip").visible, "trailing click must not select")
    end)
    OnDestroy()
    if not ok then failures[#failures + 1] = case.name .. ": " .. tostring(err) end
end
assert(#failures == 0, table.concat(failures, "\n"))

local function start_room_market_drag()
    sent, handlers = {}, {}
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    handlers.AP_GameLobby(nil, {0,1,0,0,0,last_lobby_request()[3],1,1,0,0,0,0,0})
    stage:FindChild("LobbyFront/BtnRoomHit"):fire("CursorClick")
    local request = last_lobby_request()
    assert(request[1] == 8, "expected room mode request")
    handlers.AP_GameLobby(nil, {8,1,0,8,0,request[3],1,1,0,request[3],1,2,1})
    handlers.AP_SessionToken(nil, {1,2,3})
end

local berry, seed = assert(codec.food_to_wire.dew_berry), assert(codec.food_to_wire.sun_seed)
local original_market = {pet = 1, food = berry}
local market_cases = {
    {name = "replacement pet cannot be bought", kind = "pet", replacement = 2, target = 3},
    {name = "replacement food cannot be fed", kind = "food", replacement = seed, target = 2},
    {name = "unchanged pet can be bought at Team3", kind = "pet", target = 3, action = 11},
    {name = "unchanged food can be fed at Team2", kind = "food", target = 2, action = 16},
    {name = "unchanged food freezes at the boundary", kind = "food", x = -340, y = -358, action = 17},
}
for _, case in ipairs(market_cases) do
    start_room_market_drag()
    local ok, err = pcall(function()
        room_view(1, 1, 1, 1, 60, nil, original_market)
        local is_pet = case.kind == "pet"
        local path = is_pet and offer1_path or "OfferFront/Food1"
        local src_x = is_pet and offer_x[1] or common.COORDS.shop_food_x[1]
        local target_x, target_y = case.x or team_x[case.target], case.y or team_y
        local hit = assert(stage:FindChild(path .. "/Hit"))
        local toast = stage:FindChild("ShopFront/ToastBar")
        local release = drag_to(hit, src_x, shelf_y, target_x, target_y, 40)
        assert(toast.visible, "expected an active shop drag preview")
        local market = {pet = original_market.pet, food = original_market.food}
        market[case.kind] = case.replacement or market[case.kind]
        local sequence = case.replacement and 2 or 1
        room_view(2, 1, sequence, 1, 59, nil, market)
        local online = test_client.session.online_bridge
        local match = online.match_state()
        local goods = is_pet and match.shop.pets or match.shop.foods
        local wire_to_id = is_pet and codec.wire_to_pet or codec.wire_to_food
        assert(match.revision == 2 and match.round == 1 and match.remaining == 59
            and goods[1].id == wire_to_id[market[case.kind]], "expected updated shop contents and countdown")

        hit:fire("CursorEndDrag", release)
        local packets = shop_packets()
        local expected = case.action and 1 or 0
        assert(#packets == expected, string.format("expected %d shop packets, got %d (action %s)",
            expected, #packets, tostring(packets[1] and packets[1][5])))
        if case.action then
            local packet = packets[1]
            assert(packet[5] == case.action and packet[6] == 65537 and packet[7] == sequence)
            assert(packet[8] == 1 and packet[9] == (case.target or 1), "wrong offer or target slot")
            room_view(3, 1, sequence + 1, 1, 58, packet[11], market)
            assert(not online.pending_action(), "fixture must acknowledge the first operation")
        else
            assert(not toast.visible and not online.pending_action(), "stale drag must clear the preview")
        end
        hit:fire("CursorEndDrag", release)
        hit:fire("CursorClick", release)
        assert(#shop_packets() == expected, "duplicate release or trailing click sent another operation")
        assert(not stage:FindChild("ShopFront/Tooltip").visible, "trailing click must not select")
    end)
    OnDestroy()
    if not ok then failures[#failures + 1] = case.name .. ": " .. tostring(err) end
end
assert(#failures == 0, table.concat(failures, "\n"))

print("shop drag-and-drop & clean UX tests passed (" .. _VERSION .. ")")
