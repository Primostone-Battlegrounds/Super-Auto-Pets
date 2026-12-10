package.path = "./src/?.lua;./platform/?.lua;" .. package.path
local semantic_text = require("tests.support.semantic_ui_text")

-- End-to-end Lua 5.3/5.4 test for native Miliastra shop drag-and-drop (CursorBeginDrag/Drag/EndDrag),
-- click-to-select compatibility, and clean ToastBar (no beginner 1/3..3/3 clutter).

_G.Enum = {
    ImageSource = { StaticReference = "StaticReference" },
    ImageType = { Stretch = "Stretch", Basic = "Basic" },
    CursorEventType = {
        CursorClick = "CursorClick",
        CursorDown = "CursorDown",
        CursorUp = "CursorUp",
        CursorEnter = "CursorEnter",
        CursorExit = "CursorExit",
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
    function node:GetSizeDelta() return self.w, self.h end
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
    return { make_node(prefix .. "Lip"), make_node(prefix .. "Bg"), make_node(prefix .. "Label"), make_node(prefix .. "Hit") }
end

local function add_all(dst, list)
    for _, item in ipairs(list) do dst[#dst + 1] = item end
end

local function build_mock_root(solo)
    local slots = {}
    for i = 1, 13 do
        local layers = {}
        for l = 1, common.SLOT_CAPS[i] do layers[#layers + 1] = make_node("Layer" .. l) end
        layers[#layers + 1] = make_node("FlashOverlay")
        slots[#slots + 1] = make_node("Slot" .. i, 0, 0, 96, 96, layers)
    end

    local bases = {}
    for i = 1, 5 do
        bases[#bases + 1] = make_node("TeamPad" .. i, common.COORDS.shop_team_x[i], common.COORDS.shop_team_y - 34, 116, 22)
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
            make_node("LvPill"), make_node("PerkIcon"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Hit"),
        })
    end
    local offer_cards = {}
    for i = 1, 5 do
        offer_cards[#offer_cards + 1] = make_node("Offer" .. i, 0, 0, 132, 174, {
            make_node("TopLeft"), make_node("TopRight"), make_node("CoinIcon"), make_node("FreezeIcon"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
            make_node("Hit"),
        })
    end
    for i = 1, 2 do
        offer_cards[#offer_cards + 1] = make_node("Food" .. i, 0, 0, 132, 174, {
            make_node("TopRight"), make_node("CoinIcon"), make_node("FreezeIcon"),
            make_node("Hit"),
        })
    end
    offer_cards[#offer_cards + 1] = make_node("Reward1", 0, 0, 132, 174, {
        make_node("TopTag"), make_node("CoinIcon"),
        make_node("AtkFace"), make_node("AtkVal"),
        make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
        make_node("Hit"),
    })

    local hud_ch = {
        make_node("GoldBg"), make_node("GoldIcon"), make_node("GoldVal"),
        make_node("LivesBg"), make_node("LivesIcon"), make_node("LivesVal"),
        make_node("WinsBg"), make_node("WinsIcon"), make_node("WinsVal"),
        make_node("RoundBg"), make_node("RoundIcon"), make_node("RoundVal"),
        make_node("BtnStandingsAliveIcon"), make_node("BtnStandingsRankIcon"),
        make_node("BtnCodexIcon"), make_node("BtnSettingsIcon"), make_node("BtnLobbyIcon"),
    }
    add_all(hud_ch, make_btn("BtnStandings"))
    add_all(hud_ch, make_btn("BtnCodex"))
    add_all(hud_ch, make_btn("BtnSettings"))
    add_all(hud_ch, make_btn("BtnLobby"))

    local lobby_ch = { make_node("TitleText"), make_node("LobbyTip") }
    for _, b in ipairs({"BtnRoom", "BtnArena", "BtnCodex", "BtnGuide", "BtnSettings", "BtnExit"}) do
        add_all(lobby_ch, make_btn(b))
    end
    if not solo then
        for _, b in ipairs({"BtnDuel", "BtnContinue", "BtnAbandon"}) do add_all(lobby_ch, make_btn(b)) end
    end

    local codex_base = { make_node("DetailStage") }
    local codex_front = {
        make_node("CountBadge"), make_node("PageInfo"), make_node("DetailHeader"),
        make_node("DetailStats"), make_node("DetailSkills"),
    }
    for _, b in ipairs({"BtnClose", "TabAll", "TabPets", "TabRare", "TabTokens", "TabFoods", "TabPerks",
        "BtnTierFilter", "BtnPrevPage", "BtnNextPage", "Lv1", "Lv2", "Lv3"}) do
        add_all(codex_front, make_btn(b))
    end
    for i = 0, 6 do
        add_all(codex_front, make_btn("TierDie" .. i))
    end
    for i = 1, 4 do
        codex_base[#codex_base + 1] = make_node("RowDieBg" .. i)
        codex_front[#codex_front + 1] = make_node("RowHead" .. i)
    end
    for i = 1, 8 do
        codex_front[#codex_front + 1] = make_node("CardHit" .. i)
        codex_front[#codex_front + 1] = make_node("CardLabel" .. i)
    end

    local preview_layers = {}
    for l = 1, 44 do preview_layers[l] = make_node("Layer" .. l) end
    local sf_ch = {
        make_node("FrontSign"), make_node("ShelfSign"),
        make_node("BtnFoodNextLabel"), make_node("BtnFoodNextHit"),
        make_node("Tooltip", -240, 12, 296, 144, {
            make_node("TipRim"), make_node("Paper"), make_node("TipDivider"), make_node("Header"),
            make_node("TipTierVal"),
            make_node("TipCoinIcon"), make_node("TipCoinVal"),
            make_node("Body"),
            make_node("PreviewBg"), make_node("PreviewPortrait", 0, 0, 76, 76, preview_layers),
            make_node("PreviewName"), make_node("PreviewDesc"),
            make_node("PreviewAtkFace"), make_node("PreviewAtkVal"),
            make_node("PreviewHpFace"), make_node("PreviewHpVal"),
            make_node("PreviewPerkIcon"),
        }),
        make_node("BtnRerollCoin"), make_node("BtnSellCoin"),
        make_node("BtnCoachSkipLabel"), make_node("BtnCoachSkipHit", 322, 254, 104, 48),
        make_node("ToastBg", 70, -314, 590, 58),
        make_node("ToastBar", 70, -314, 590, 58),
    }
    for _, b in ipairs({"BtnReroll", "BtnCtxPrimary", "BtnCtxAction", "BtnBattle"}) do add_all(sf_ch, make_btn(b)) end

    local ov_ch = {
        make_node("Scrim"), make_node("ScrimHit"), make_node("ModalPaper"), make_node("ModalHeaderBg"), make_node("ModalTitle"),
        make_node("OverlayPlate8"), make_node("NamePreviewText"),
        make_node("SettingsBody", 0, 0, 0, 0, {
            make_node("ToggleSoundLabel"), make_node("ToggleSoundHit"),
            make_node("ToggleShakeLabel"), make_node("ToggleShakeHit"),
            make_node("ToggleFlashLabel"), make_node("ToggleFlashHit"),
            make_node("ToggleSpeedLabel"), make_node("ToggleSpeedHit"),
            make_node("ToggleTipsLabel"), make_node("ToggleTipsHit"),
            make_node("ToggleExtraLabel"), make_node("ToggleExtraHit"),
        }),
        make_node("GuideBody"),
    }
    add_all(ov_ch, make_btn("BtnClose"))
    add_all(ov_ch, make_btn("BtnConfirm"))

    local bf_ch = {
        make_node("PlayerSide"), make_node("EnemySide"),
        make_node("PlayerTag"), make_node("EnemyTag"), make_node("EventText"),
        make_node("BtnPauseIcon"), make_node("BtnSpeedLabel"),
        make_node("EnemyHeartIcon"), make_node("EnemyHeartVal"),
        make_node("EnemyWinIcon"), make_node("EnemyWinVal"), make_node("EnemyRoundVal"),
        make_node("EnemyRoundIcon"),
        make_node("ImpactOuter"), make_node("ImpactInner"),
        make_node("ProjCore"), make_node("ProjTrail"),
        make_node("Dust1"), make_node("Dust2"),
        make_node("Pop1"), make_node("Pop2"), make_node("Pop3"), make_node("Pop4"),
    }
    for i = 1, 5 do
        bf_ch[#bf_ch + 1] = make_node("EnemyPad" .. i)
        bf_ch[#bf_ch + 1] = make_node("Enemy" .. i, 0, 0, 124, 150, {
            make_node("LvPill"), make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpRim"), make_node("HpFace"), make_node("HpVal"),
        })
    end
    local settle_ch = { make_node("ModeBadge"), make_node("ResultTitle"), make_node("WinIcon"), make_node("RoundIcon") }
    for _, b in ipairs({"BtnReplay", "BtnNextRound", "BtnToLobby"}) do add_all(settle_ch, make_btn(b)) end
    local stage = make_node("Stage", 0, 0, 1280, 720, {
        make_node("SceneBg", 0, 0, 1280, 720, { make_node("BattleRightBg"), make_node("WoodShelfBg") }),
        make_node("LobbyBase"),
        make_node("UnitBases", 0, 0, 1280, 720, bases),
        make_node("SettlementBase", 0, 0, 1280, 720, { make_node("CardPaper"), make_node("Showcase") }),
        make_node("PetpediaBase", 0, 0, 1280, 720, codex_base),
        make_node("PortraitPool", 0, 0, 1280, 720, slots),
        make_node("TopHud", 0, 322, 1280, 56, hud_ch),
        make_node("WinVal"), make_node("Summary"),
        make_node("LobbyFront", 0, 0, 1280, 720, lobby_ch),
        make_node("TeamFront", 0, 0, 1280, 720, team_cards),
        make_node("OfferFront", 0, 0, 1280, 720, offer_cards),
        make_node("ShopFront", 0, 0, 1280, 720, sf_ch),
        make_node("BattleFront", 0, 0, 1280, 720, bf_ch),
        make_node("SettlementFront", 0, 0, 1280, 720, settle_ch),
        make_node("PetpediaFront", 0, 0, 1280, 720, codex_front),
        make_node("BattleMenu", 489, 202, 256, 136, {
            make_node("MenuBg"),
            make_node("BtnBattleReplayBg"), make_node("BtnBattleReplayLabel"), make_node("BtnBattleReplayHit"),
            make_node("BtnBattleLobbyBg"), make_node("BtnBattleLobbyLabel"), make_node("BtnBattleLobbyHit"),
        }),
        make_node("Overlays", 0, 0, 1280, 720, ov_ch),
    })
    for i = 1, common.LIFE_HEART_SLOTS do
        local name = "Heart" .. i
        stage.children[name] = make_node(name)
    end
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
local client_seed = 7
_G.script = {
    object = root,
    EnableUpdate = function() end,
    GetParam = function(_, k) if k == "seed" then return client_seed end end,
}

dofile("./platform/turtle_ui.lua")
OnStart()

for _, mode in ipairs({"Room", "Arena"}) do
    assert(#stage:FindChild("LobbyFront/Btn" .. mode .. "Hit").listeners.CursorClick == 1)
end
assert(stage:FindChild("LobbyFront/BtnDuelHit").listeners.CursorClick == nil)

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
assert(toast.visible == true and toast.text:find("引导 1/3", 1, true), "Round-1 non-blocking 3-step coach must be active on entry")
assert(stage:FindChild("ShopFront/BtnCtxActionBg").visible == false and stage:FindChild("ShopFront/BtnCtxActionHit").active == false,
    "BtnCtxAction must be hidden + Hit inactive when nothing is selected")
assert(stage:FindChild("TopHud/GoldVal").text == "10", "started with 10 gold")

-- 1. Drag Offer1 -> Team1 (Desktop 1600x900 @ 1.25x scale)
local offer1_hit = stage:FindChild("OfferFront/Offer1/Hit")
drag_between(offer1_hit, common.COORDS.shop_offer_x[1], common.COORDS.shop_shelf_y,
    common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, 10)
assert(stage:FindChild("TopHud/GoldVal").text == "7", "dragging Offer1 onto Team1 must buy pet (10 -> 7 gold)")
assert(stage:FindChild("TeamFront/Team1/LvPill").visible == true, "Team1 must now hold the dragged pet")

-- 2. Drag Offer2 -> Team2
local offer2_hit = stage:FindChild("OfferFront/Offer2/Hit")
drag_between(offer2_hit, common.COORDS.shop_offer_x[2], common.COORDS.shop_shelf_y,
    common.COORDS.shop_team_x[2], common.COORDS.shop_team_y, 11)
assert(stage:FindChild("TopHud/GoldVal").text == "4", "dragging Offer2 onto Team2 must buy second pet (7 -> 4 gold)")
local s_before = test_client:view_model().shop
local name1_before = s_before.team_slots[1] and s_before.team_slots[1].name or ""
local name2_before = s_before.team_slots[2] and s_before.team_slots[2].name or ""

-- 3. Drag Team1 -> Team2 (swap or merge if same species)
local team1_hit = stage:FindChild("TeamFront/Team1/Hit")
drag_between(team1_hit, common.COORDS.shop_team_x[1], common.COORDS.shop_team_y,
    common.COORDS.shop_team_x[2], common.COORDS.shop_team_y, 12)
local s_after = test_client:view_model().shop
if name1_before ~= name2_before then
    assert(s_after.team_slots[1].name == name2_before, "dragging Team1 -> Team2 must swap positions")
    assert(s_after.team_slots[2].name == name1_before, "dragging Team1 -> Team2 must move Team1 to Team2")
else
    assert(s_after.team_slots[2].empty == true and stage:FindChild("TeamFront/Team2/LvPill").visible == false,
        "dragging same-species Team1 -> Team2 must merge")
end

-- 4. Drag Offer3 -> Freeze button (freezes offer)
local dz = common.COORDS.shop_ctx_single
local dz_x, dz_y = dz.x, dz.y
local dz_edge_y = dz.y - dz.h / 2
local offer3_hit = stage:FindChild("OfferFront/Offer3/Hit")
drag_between(offer3_hit, common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, dz_x, dz_y, 13)
assert(stage:FindChild("OfferFront/Offer3/FreezeIcon").visible == true, "dragging Offer3 onto Freeze button must freeze it")

-- 5. Drag Offer3 -> Freeze button again (unfreezes offer)
drag_between(offer3_hit, common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, dz_x, dz_y, 14)
assert(stage:FindChild("OfferFront/Offer3/FreezeIcon").visible == false, "dragging frozen Offer3 onto Freeze button must unfreeze it")

-- 6. Drag Food1 -> Team1 (Mobile 1280x720 @ 1.0x scale)
canvas_w, canvas_h, stage_scale = 1280, 720, 1.0
stage:SetLocalScale(1.0, 1.0, 1.0)
local food1_hit = stage:FindChild("OfferFront/Food1/Hit")
drag_between(food1_hit, common.COORDS.shop_food_x[1], common.COORDS.shop_shelf_y,
    common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, 15)
assert(stage:FindChild("TopHud/GoldVal").text == "1", "dragging Food1 onto Team1 must feed pet (4 -> 1 gold)")

-- 7. Drag Team1 -> Sell button (sells pet & earns +1 gold)
drag_between(team1_hit, common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, dz_x, dz_y, 16)
assert(stage:FindChild("TopHud/GoldVal").text == "2", "dragging Team1 onto Sell button must sell pet (1 -> 2 gold)")

-- 8. Drag & release on empty area cancels cleanly without leaving selection
drag_between(offer3_hit, common.COORDS.shop_offer_x[3], common.COORDS.shop_shelf_y, 500, 200, 17)
assert(stage:FindChild("ShopFront/Tooltip").visible == false, "cancelled drag must not trigger trailing click/selection")

-- 9. Skip coach + feedback TTL expires -> ToastBar hides cleanly (no idle clutter)
stage:FindChild("ShopFront/BtnCoachSkipHit"):fire("CursorClick")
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
    local sv = test_client:view_model().shop
    local t1, t2, o1 = sv.team_slots[1], sv.team_slots[2], sv.pets[1]
    local offer = stage:FindChild(offer1_path)
    return string.format("gold=%s, team1=%s, team2=%s, offer1=%s, frozen=%s",
        stage:FindChild("TopHud/GoldVal").text,
        (t1 and not t1.empty) and (t1.name .. ":" .. tostring(t1.xp)) or "empty",
        (t2 and not t2.empty) and (t2.name .. ":" .. tostring(t2.xp)) or "empty",
        (o1 and not o1.empty) and o1.name or "empty",
        tostring(offer.visible and offer:GetChild("FreezeIcon").visible))
end

local function read_drop_indicators()
    local state = {}
    for i = 1, 5 do
        local pad = stage:FindChild("UnitBases/TeamPad" .. i)
        state[#state + 1] = string.format("%g,%g,%s", pad.w, pad.h, tostring(pad.imageColor))
    end
    local bg = stage:FindChild("ShopFront/BtnCtxActionBg")
    local label = stage:FindChild("ShopFront/BtnCtxActionLabel")
    state[#state + 1] = string.format("%s,%s,%d,%s,%s", tostring(bg.visible), label.text, label.x,
        tostring(bg.imageId), tostring(bg.imageColor))
    state[#state + 1] = tostring(stage:FindChild("ShopFront/BtnSellCoin").visible)
    return table.concat(state, "|")
end

local cases = {
    {name = "buy", team_size = 0, source = offer1_path, x = offer_x[1], y = shelf_y,
        target_x = team_x[1], target_y = team_y, hint = "松手购买上阵"},
    {name = "merge", team_size = 2, source = team1_path, x = team_x[1], y = team_y,
        target_x = team_x[2], target_y = team_y, hint = "松手合并"},
    {name = "sell", team_size = 1, source = team1_path, x = team_x[1], y = team_y,
        target_x = dz_x, target_y = dz_y, hint = "松手出售 +1 金币"},
    {name = "freeze", team_size = 0, source = offer1_path, x = offer_x[1], y = shelf_y,
        target_x = dz_x, target_y = dz_y, hint = "松手冻结"},
    {name = "freeze without CursorDown", team_size = 0, source = offer1_path, x = offer_x[1], y = shelf_y,
        target_x = dz_x, target_y = dz_y, hint = "松手冻结", skip_down = true},
}

local failures = {}
for _, case in ipairs(cases) do
    client_seed = 11 -- The first two offers are the same species, so Team1 -> Team2 is a merge.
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
        local before, idle_indicators = read_shop_state(), read_drop_indicators()
        local vm_idle = test_client:view_model()
        local idle_hint = (vm_idle.coach and vm_idle.coach.active and vm_idle.coach.text)
            or (case.team_size == 0 and assert(vm_idle.hud.beginner_tip) or nil)
        local hit = stage:FindChild(case.source .. "/Hit")
        local release = drag_to(hit, case.x, case.y, case.target_x, case.target_y, 20, case.skip_down)
        local drag_toast = stage:FindChild("ShopFront/ToastBar")
        assert(drag_toast.visible and drag_toast.text == case.hint,
            "fixture must preview " .. case.hint .. ", got " .. tostring(drag_toast.text))
        assert(read_drop_indicators() ~= idle_indicators, "fixture must highlight the drop target")
        local function assert_idle_preview()
            assert(drag_toast.text ~= case.hint, "the drop prompt must clear")
            assert(drag_toast.visible == (idle_hint ~= nil) and drag_toast.text == (idle_hint or ""),
                "cancellation must restore the exact idle toast for the current team")
            assert(read_drop_indicators() == idle_indicators, "drop indicators must return to their idle state")
        end
        hit:fire("CursorEndDrag", {touchId = release.touchId})
        local after = read_shop_state()
        assert(after == before, "coordinate-less release must cancel (" .. before .. " -> " .. after .. ")")
        assert_idle_preview()
        hit:fire("CursorClick", release)
        assert_idle_preview()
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


do
    client_seed = 4
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    local function click(path) stage:FindChild(path):fire("CursorClick") end
    click("LobbyFront/BtnArenaHit")
    click("Overlays/BtnCloseHit")
    local function shop() return test_client:view_model().shop end
    local pigeon
    for i, offer in ipairs(shop().pets) do
        if offer.id == "pigeon" then pigeon = i; break end
    end
    click("OfferFront/Offer" .. assert(pigeon, "seed 4 must offer a pigeon") .. "/Hit")
    click("TeamFront/Team1/Hit")
    assert(shop().team_size == 1 and shop().team_slots[1].id == "pigeon")
    click("TeamFront/Team1/Hit")
    assert(stage:FindChild("ShopFront/BtnCtxActionBg").imageColor == common.hex(common.THEME.sell_face))
    click("ShopFront/BtnCtxActionHit")
    local crumbs = shop().foods[2]
    assert(shop().team_size == 0 and crumbs and crumbs.id == "bread_crumbs" and crumbs.cost == 0,
        "selling the lone pigeon must generate free Bread Crumbs")
    assert(stage:FindChild("OfferFront/Food2/TopRight").text == "免费" and not stage:FindChild("OfferFront/Food2/CoinIcon").visible)
    click("OfferFront/Food2/Hit")
    local function assert_food_state(frozen, action)
        local tooltip = stage:FindChild("ShopFront/Tooltip")
        assert(tooltip.visible and semantic_text(tooltip:GetChild("Header")) == "面包屑")
        assert(shop().foods[2].frozen == frozen and stage:FindChild("OfferFront/Food2/FreezeIcon").visible == frozen)
        assert(semantic_text(stage:FindChild("ShopFront/BtnCtxActionLabel")) == action)
        local sf = stage:GetChild("ShopFront")
        local palette = frozen and common.THEME.thaw_face or common.THEME.freeze_face
        assert(sf:GetChild("BtnCtxActionBg").imageColor == common.hex(palette))
        assert(common.set_flat_press(sf, "BtnCtxAction", true))
        assert(sf:GetChild("BtnCtxActionBg").imageColor ~= common.hex(palette))
        assert(common.set_flat_press(sf, "BtnCtxAction", false))
        assert(sf:GetChild("BtnCtxActionBg").imageColor == common.hex(palette))
        local body = tooltip:GetChild("Body").text
        assert(body:find("+1", 1, true), "Bread Crumbs body must preserve ability text: " .. body)
        assert(not body:find("点击友军或拖拽喂食", 1, true) and not body:find("暂无友军可喂食", 1, true),
            "1080p tooltip body must strip verbose tutorial fluff: " .. body)
    end
    assert_food_state(false, "冻结")
    click("ShopFront/BtnCtxActionHit")
    click("OfferFront/Food2/Hit")
    assert_food_state(true, "解冻")
    click("ShopFront/BtnCtxActionHit")
    click("OfferFront/Food2/Hit")
    assert_food_state(false, "冻结")
    OnDestroy()
end

-- Replay native friend_duel signals while a real Team1 drag is in progress.
local bridge = require("turtle_online_bridge")
local codec = bridge.build_wire_codec(require("autopets.release_data"), "release")
local pkg = package.loaded["turtle_client_pkg"]
pkg.friend_duel = true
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

local function duel_view(version, round, sequence, uid, remaining, ack, market, omit_stock)
    local team = {{id = "reed_turtle", uid = uid}, {id = "reed_turtle", uid = 2}}
    local formation = assert(bridge.encode_formation(team, "room", codec))
    local wire = {round, 1, 4, 0, 0, formation[1], market and market.pet or 0, 0, 0,
        market and market.food or 0, 0}
    for i = 2, #formation do wire[#wire + 1] = formation[i] end
    for i = #wire + 1, 41 do wire[i] = 0 end
    local wire_round = 65536 + round
    if not omit_stock then
        handlers.AP_DuelMarket(nil, {wire_round, version, wire})
    end
    handlers.AP_DuelSnapshot(nil, {2, 1, wire_round, 0, false, false, 0, version, sequence, 0, 0,
        remaining, ack or 0, 5, 5, 0})
end

local function shop_packets()
    local out = {}
    for _, packet in ipairs(sent) do
        local fields = packet.fields
        if packet.name == "AP_AuthAction" and fields[4] == 2 and fields[5] >= 10 then
            out[#out + 1] = fields
        end
    end
    return out
end

local duel_cases = {
    {name = "replaced source cannot merge", uid = 3, x = team_x[2], y = team_y},
    {name = "replaced source cannot sell", uid = 3, x = dz_x, y = dz_edge_y},
    {name = "new round cannot use old drag", round = 2, x = team_x[2], y = team_y},
    {name = "same source merges at pocket edge", x = (team_x[1] + team_x[2]) / 2 - 1, y = team_y, action = 15},
    {name = "same source sells at boundary", x = dz_x, y = dz_edge_y, action = 13},
    {name = "release outside sell boundary cancels", x = dz_x, y = dz_edge_y - 1},
    {name = "release offscreen cancels", x = dz_x, y = -361},
    {name = "release without coordinates cancels"},
}
for _, case in ipairs(duel_cases) do
    sent, handlers = {}, {}
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    local ok, err = pcall(function()
        handlers.AP_GameLobby(nil, {0,2,0,0,0,last_lobby_request()[3],2,0,4,0,0,0,0})
        stage:FindChild("LobbyFront/BtnDuelHit"):fire("CursorClick")
        local request = last_lobby_request()
        assert(request[1] == 2, "expected friend_duel mode request")
        handlers.AP_GameLobby(nil, {2,2,0,2,0,request[3],2,4,4,request[3],1,2,1})
        handlers.AP_SessionToken(nil, {1,2,3})
        duel_view(1, 1, 1, 1, 60)
        local hit = stage:FindChild(team1_path .. "/Hit")
        local toast = stage:FindChild("ShopFront/ToastBar")
        local hover = drag_to(hit, team_x[1], team_y, team_x[2], team_y, 30)
        assert(toast.visible and toast.text == "松手合体升星", "expected same-species drag preview")
        local round, uid = case.round or 1, case.uid or 1
        local sequence = (case.uid or case.round) and 2 or 1
        duel_view(2, round, sequence, uid, 59)
        local online = test_client.session.online_bridge
        local match = online.match_state()
        assert(match.version == 2 and match.round == round and match.remaining == 59
            and match.shop.team[1].uid == uid, "expected updated duel snapshot")

        local release = case.x and ui_ev(case.x, case.y, 30) or {touchId = hover.touchId}
        hit:fire("CursorEndDrag", release)
        local sent_shop = shop_packets()
        local expected = case.action and 1 or 0
        assert(#sent_shop == expected, string.format("expected %d shop packets, got %d (action %s)",
            expected, #sent_shop, tostring(sent_shop[1] and sent_shop[1][5])))
        if case.action then
            local packet = sent_shop[1]
            assert(packet[5] == case.action and packet[6] == 65537 and packet[7] == sequence)
            assert(packet[9] == (case.action == 15 and 1 or 0) and packet[10] == (case.action == 15 and 2 or 1))
            duel_view(3, round, sequence + 1, uid, 58, packet[8])
            assert(online.pending_action() == nil, "fixture must acknowledge the first operation")
        else
            local vm_after = test_client:view_model()
            local coach_msg = vm_after.coach and vm_after.coach.active and vm_after.coach.text or nil
            assert(toast.text ~= "松手合体升星" and (not toast.visible or toast.text == coach_msg),
                "cancellation must clear the drop preview")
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

local function start_duel_market_drag()
    sent, handlers = {}, {}
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    handlers.AP_GameLobby(nil, {0,2,0,0,0,last_lobby_request()[3],2,0,4,0,0,0,0})
    stage:FindChild("LobbyFront/BtnDuelHit"):fire("CursorClick")
    local request = last_lobby_request()
    assert(request[1] == 2, "expected friend_duel mode request")
    handlers.AP_GameLobby(nil, {2,2,0,2,0,request[3],2,4,4,request[3],1,2,1})
    handlers.AP_SessionToken(nil, {1,2,3})
end

local berry, seed = assert(codec.food_to_wire.dew_berry), assert(codec.food_to_wire.sun_seed)
local original_market = {pet = 1, food = berry}
local market_cases = {
    {name = "replacement pet cannot be bought", kind = "pet", replacement = 2, target = 3},
    {name = "replacement food cannot be fed", kind = "food", replacement = seed, target = 2},
    {name = "unchanged pet can be bought at Team3", kind = "pet", target = 3, action = 11},
    {name = "unchanged food can be fed at Team2", kind = "food", target = 2, action = 16},
    {name = "unchanged food freezes at the boundary", kind = "food", x = dz_x, y = dz_edge_y, action = 17},
}
for _, case in ipairs(market_cases) do
    start_duel_market_drag()
    local ok, err = pcall(function()
        duel_view(1, 1, 1, 1, 60, nil, original_market)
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
        duel_view(2, 1, sequence, 1, 59, nil, market)
        local online = test_client.session.online_bridge
        local match = online.match_state()
        local goods = is_pet and match.shop.pets or match.shop.foods
        local wire_to_id = is_pet and codec.wire_to_pet or codec.wire_to_food
        assert(match.version == 2 and match.round == 1 and match.remaining == 59
            and goods[1].id == wire_to_id[market[case.kind]], "expected updated shop contents and countdown")

        hit:fire("CursorEndDrag", release)
        local packets = shop_packets()
        local expected = case.action and 1 or 0
        assert(#packets == expected, string.format("expected %d shop packets, got %d (action %s)",
            expected, #packets, tostring(packets[1] and packets[1][5])))
        if case.action then
            local packet = packets[1]
            assert(packet[5] == case.action and packet[6] == 65537 and packet[7] == sequence)
            assert(packet[9] == 1 and packet[10] == (case.target or 1), "wrong offer or target slot")
            duel_view(3, 1, sequence + 1, 1, 58, packet[8], market)
            assert(not online.pending_action(), "fixture must acknowledge the first operation")
        else
            local vm_after = test_client:view_model()
            local coach_msg = vm_after.coach and vm_after.coach.active and vm_after.coach.text or nil
            assert((not toast.visible or toast.text == coach_msg) and not online.pending_action(), "stale drag must clear the preview")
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

-- Drive the local reroll through the mounted button and the authoritative Lua host.
local Host = require("autopets.room_host")
local release_catalog = require("autopets.release_data")

local function host_request(host, connection, packet, command)
    return host:request(connection, {
        round = packet[6] % 65536, sequence = packet[7], action = "shop", command = command,
    }, 1)
end

local function host_duel_view(state, ack, version, remaining, omit_stock, market_first)
    local shop = state.shop
    local wire = {state.round, shop.tier, shop.gold, 0, 0, #shop.team}
    for _, shelf in ipairs({shop.pets, shop.foods}) do
        local codes = shelf == shop.pets and codec.pet_to_wire or codec.food_to_wire
        for _, offer in ipairs(shelf) do
            wire[#wire + 1] = offer and codes[offer.id] * (offer.frozen and -1 or 1) or 0
        end
    end
    assert(#wire == 11, "host shelf layout must match the native duel wire")
    local team = assert(bridge.encode_formation(shop.team, "room", codec))
    for i = 2, #team do wire[#wire + 1] = team[i] end
    for i = #wire + 1, 41 do wire[i] = 0 end
    for _, reward in ipairs(shop.rewards) do wire[#wire + 1] = assert(codec.pet_to_wire[reward.id]) end
    local ver = version or state.host_revision
    local wire_round = 65536 + state.round
    if not omit_stock and market_first then handlers.AP_DuelMarket(nil, {wire_round, ver, wire}) end
    handlers.AP_DuelSnapshot(nil, {2, state.seat, wire_round, 0, false, false, 0, ver,
        state.next_sequence, 0, 0, remaining or 59, ack or 0, 5, 5, 0})
    if not omit_stock and not market_first then
        handlers.AP_DuelMarket(nil, {wire_round, ver, wire})
    end
end

local function find_same_roll_seed()
    for candidate = 1, 100 do
        local host = Host.new(candidate, {catalog = release_catalog, wait_ms = 0})
        local connection = assert(host:connect("player", 0))
        local shop = host.match.seats[1].shop
        local pet, food = shop.pets[1], shop.foods[1]
        assert(host:request(connection, {round = 1, sequence = 1, action = "shop",
            command = {action = "reroll"}}, 1))
        if pet.id == shop.pets[1].id and food.id == shop.foods[1].id then return candidate end
    end
    error("no deterministic same-species refill fixture")
end

local same_roll_seed = find_same_roll_seed()
local duel_same_id = {
    {name = "unfrozen pet", shelf = "pets", path = offer1_path, x = offer_x[1],
        to_x = team_x[1], to_y = team_y, action = 11, stale = true},
    {name = "unfrozen food", shelf = "foods", path = "OfferFront/Food1", x = common.COORDS.shop_food_x[1],
        to_x = team_x[1], to_y = team_y, action = 16, stale = true, preview = true},
    {name = "frozen pet", shelf = "pets", path = offer1_path, x = offer_x[1],
        to_x = team_x[1], to_y = team_y, action = 11, frozen = true},
    {name = "reward", shelf = "rewards", path = "OfferFront/Reward1", x = common.COORDS.shop_reward_x,
        to_x = team_x[1], to_y = team_y, action = 11, reward = true},
    {name = "rejected reroll", shelf = "foods", path = "OfferFront/Food1", x = common.COORDS.shop_food_x[1],
        to_x = dz_x, to_y = dz_y, action = 17, rejected = true},
    {name = "ACK without stock", shelf = "pets", path = offer1_path, x = offer_x[1],
        to_x = team_x[1], to_y = team_y, action = 11, stale = true, missing_stock = true},
    {name = "countdown", shelf = "pets", path = offer1_path, x = offer_x[1],
        to_x = team_x[1], to_y = team_y, action = 11, countdown = true},
    {name = "countdown food", shelf = "foods", path = "OfferFront/Food1", x = common.COORDS.shop_food_x[1],
        to_x = team_x[1], to_y = team_y, action = 16, countdown = true, preview = true},
}
for _, case in ipairs(duel_same_id) do
    local orders = (case.countdown or case.rejected or case.missing_stock)
        and {"ACK first"} or {"ACK first", "poll first"}
    for _, order in ipairs(orders) do
        sent, handlers = {}, {}
        root, stage = build_mock_root()
        script.object = root
        OnStart()
        local ok, err = pcall(function()
            start_duel_market_drag()
            local host = Host.new(same_roll_seed, {catalog = release_catalog, wait_ms = 0})
            local connection, views = host:connect("player", 0)
            local shop = host.match.seats[1].shop
            if case.action == 16 then assert(shop:apply({action = "buy", offer = 2, target = 1})) end
            if case.frozen then assert(shop:apply({action = "freeze", kind = "pet", offer = 1, frozen = true})) end
            if case.reward then shop.rewards[1] = {id = "alder_marmot", frozen = false} end
            if case.rejected then shop.gold = 0 end
            local before = assert(shop[case.shelf][1])
            local initial = host.match:snapshot("player")
            host_duel_view(initial, 0, views[1].state.host_revision, 60)
            local online = test_client.session.online_bridge
            local offer = online.shop_snapshot()[case.shelf][1]
            local cost = offer.cost
            local hit = stage:FindChild(case.path .. "/Hit")
            local toast = stage:FindChild("ShopFront/ToastBar")
            local pad = stage:FindChild("UnitBases/TeamPad1")
            if not case.countdown then
                stage:FindChild("ShopFront/BtnRerollHit"):fire("CursorClick")
                local packets = shop_packets()
                assert(#packets == 1 and packets[1][5] == 10, "mounted reroll was not submitted exactly once")
            end
            local release = drag_to(hit, case.x, shelf_y, case.to_x, case.to_y, 51)
            if case.preview then
                assert(toast.visible and toast.text == "松手喂食" and pad.w == 130,
                    "expected feed feedback before the host refresh")
            end
            if case.countdown then
                host_duel_view(initial, 0, views[1].state.host_revision + 1, 59)
            else
                local roll = shop_packets()[1]
                local accepted, reason, updates = host_request(host, connection, roll, {action = "reroll"})
                assert((accepted == true) ~= (case.rejected == true), reason)
                local state = updates[1].state
                assert(state.next_sequence == roll[7] + (case.rejected and 0 or 1))
                local after = assert(shop[case.shelf][1])
                assert(after.id == before.id and (after ~= before) == (case.stale == true),
                    "the host must replace only the unfrozen same-species source")
                local function ack() host_duel_view(state, roll[8], state.host_revision) end
                local function poll() host_duel_view(state, 0, state.host_revision + 1, 58) end
                if case.missing_stock then
                    host_duel_view(state, roll[8], state.host_revision, 59, true)
                    assert(not online.pending_action())
                    hit:fire("CursorEndDrag", release)
                    assert(#shop_packets() == 1, "ACK alone must not make old stock actionable")
                    poll()
                elseif order == "ACK first" then
                    ack()
                    poll()
                else
                    poll()
                    ack()
                end
            end
            local current = online.shop_snapshot()[case.shelf][1]
            assert(not online.pending_action() and current.cost == cost)
            if case.preview then
                assert(current.id == offer.id and (current.offer_uid ~= offer.offer_uid) == (case.stale == true),
                    "host must preserve identity only for continuing stock")
                if case.stale then
                    assert(toast.text ~= "松手喂食" and pad.w == 116, "rotated stock left stale drag feedback")
                    hit:fire("CursorDrag", release)
                    assert(toast.text ~= "松手喂食" and pad.w == 116, "stale movement brought back drag feedback")
                else
                    assert(toast.visible and toast.text == "松手喂食" and pad.w == 130,
                        "continuing stock must retain the drop prompt and highlight")
                end
                assert(#shop_packets() == (case.stale and 1 or 0), "stock refresh sent another operation")
            end
            local sent_before = #shop_packets()
            hit:fire("CursorEndDrag", release)
            local packets = shop_packets()
            if case.stale then
                assert(#packets == sent_before and not online.pending_action(),
                    "stale drag emitted an action for a replacement with the same species and price")
                assert(not online.last_rejection(), "stale drag must stop before reaching the host")
                local fresh = drag_to(hit, case.x, shelf_y, case.to_x, case.to_y, 52)
                hit:fire("CursorEndDrag", fresh)
                packets = shop_packets()
            end
            local action = packets[sent_before + 1]
            assert(#packets == sent_before + 1 and action[5] == case.action
                and action[7] == ((case.countdown or case.rejected) and 1 or 2) and action[9] == 1)
            local command = case.action == 11 and {action = "buy", offer = 1,
                target = 1, reward = case.reward == true}
                or case.action == 16 and {action = "feed", offer = 1, target = 1}
                or {action = "freeze", kind = "food", offer = 1}
            local accepted, reason, updates = host_request(host, connection, action, command)
            assert(accepted, reason)
            if case.preview and case.countdown then
                host_duel_view(updates[1].state, action[8])
                hit:fire("CursorEndDrag", release)
                hit:fire("CursorClick", release)
                assert(#shop_packets() == 1 and not test_client.shop_ctrl.selection)
            end
        end)
        OnDestroy()
        if not ok then
            failures[#failures + 1] = case.name .. " / " .. order .. ": " .. tostring(err)
        else
            print("PASS same-stock duel " .. case.name .. " / " .. order)
        end
    end
end

-- Private sequence can advance before its inventory, without a local reroll to flag the gap.
local function test_split_duel_stock()
    local DuelHost = require("autopets.duel_host")
    local function receive(frames, connection)
        for _, update in ipairs(frames) do
            if update.connection == connection then return update.state end
        end
        error("missing private Host snapshot")
    end
    local function request(host, connection, state, command, now)
        local accepted, reason, frames = host:request(connection, {
            round = state.round, sequence = state.next_sequence, action = "shop", command = command,
        }, now)
        assert(accepted, reason)
        return receive(frames, connection)
    end

    local function reconnect_stock_token()
        for i = #sent, 1, -1 do
            local signal = sent[i]
            if signal.name == "AP_AuthAction" and signal.fields[4] == 2 and signal.fields[5] == 0 then
                return signal.fields[8]
            end
        end
        error("expected the reconnect stock request")
    end

    local seed_for_same_id
    for seed = 1, 100 do
        local host = DuelHost.new(seed, "player", "opponent", {catalog = release_catalog})
        local connection, frames = host:connect("player", 0)
        local before = request(host, connection, receive(frames, connection),
            {action = "buy", offer = 2, target = 1}, 1)
        local pet, food = host.match.seats[1].shop.pets[1], host.match.seats[1].shop.foods[1]
        local after = request(host, connection, before, {action = "reroll"}, 2)
        if after.shop.pets[1].id == pet.id and after.shop.foods[1].id == food.id
            and host.match.seats[1].shop.pets[1] ~= pet and host.match.seats[1].shop.foods[1] ~= food then
            seed_for_same_id = seed
            break
        end
    end
    assert(seed_for_same_id, "expected a real same-ID reroll")

    local cases = {
        {name = "snapshot first, split release", replace = true, omit_stock = true},
        {name = "snapshot first, complete", replace = true},
        {name = "market first", replace = true, market_first = true},
        {name = "reconnect, split release", replace = true, reconnect = true, omit_stock = true},
        {name = "reconnect, complete", replace = true, reconnect = true},
        {name = "unchanged offer, confirmed", newer_countdown = true},
        {name = "countdown only, split release", countdown = true, omit_stock = true},
        {name = "reconnect, identical replacement", reconnect = true, same_id = true},
        {name = "reconnect, old v11 countdown then retry drag", reconnect = true, same_id = true, old_countdown = true},
        {name = "reconnect, old v11 then stock before receipt", reconnect = true, same_id = true, old_countdown = true,
            market_first = true},
        {name = "identical unchanged offer", same_seed = true},
        {name = "v12 countdown before v11 snapshot and market", reversed = true},
        {name = "v12 countdown before v11 market and snapshot", reversed = true, market_first = true},
        {name = "unconfirmed stock at drag start", replace = true, omit_stock = true, start_late = true},
        {name = "feedback expires with unconfirmed stock", replace = true, omit_stock = true, expire_feedback = true},
    }
    for _, case in ipairs(cases) do
        for _, kind in ipairs({"pet", "food"}) do
            local is_pet = kind == "pet"
            local shelf = is_pet and "pets" or "foods"
            local path = is_pet and offer1_path or "OfferFront/Food1"
            local x, target = is_pet and offer_x[1] or common.COORDS.shop_food_x[1], is_pet and 2 or 1
            if case.expire_feedback then dofile("./platform/turtle_ui.lua") end
            start_duel_market_drag()
            local host = DuelHost.new((case.same_id or case.same_seed) and seed_for_same_id or 3, "player", "opponent",
                {catalog = release_catalog})
            local connection, frames = host:connect("player", 0)
            local before = request(host, connection, receive(frames, connection),
                {action = "buy", offer = 2, target = 1}, 1)
            local initial_version = (case.reversed or case.old_countdown) and 10 or nil
            host_duel_view(before, 0, initial_version)
            local online = test_client.session.online_bridge
            local old = assert(online.shop_snapshot()[shelf][1])
            local hit = stage:FindChild(path .. "/Hit")
            if case.same_id then
                assert(test_client:reroll())
                assert(online.pending_action(), "reconnect must clear an actual pending reroll")
            end
            local release
            if not case.start_late then release = drag_to(hit, x, shelf_y, team_x[target], team_y, 71) end
            local toast = stage:FindChild("ShopFront/ToastBar")
            local prompt = is_pet and "松手购买上阵" or "松手喂食"
            if not case.start_late then assert(toast.visible and toast.text == prompt) end
            local prior_packets = case.same_id and 1 or 0
            assert(#shop_packets() == prior_packets and (online.pending_action() ~= nil) == (case.same_id == true))

            local after, reconnect_ack, retry_drag, early_preview, early_stock
            if case.reconnect then
                local old_countdown
                if case.old_countdown then
                    local opponent, updates = host:connect("opponent", 2)
                    assert(opponent)
                    old_countdown = receive(updates, connection)
                    assert(old_countdown.next_sequence == before.next_sequence)
                end
                assert(host:disconnect(connection, 2))
                local other = assert(host:connect("player", 3))
                request(host, other, before, {action = "reroll"}, 4)
                assert(host:disconnect(other, 5))
                assert(online.mark_disconnected())
                assert(not online.pending_action())
                assert(online.reconnect())
                reconnect_ack = reconnect_stock_token()
                if case.old_countdown then
                    host_duel_view(old_countdown, 0, 11, 58, true)
                    -- Even an uncorrelated old private market paired with v11 is insufficient.
                    host_duel_view(old_countdown, shop_packets()[1][8], 11, 58)
                    assert(not online.is_disconnected(), "the old snapshot should exercise ordinary link recovery")
                    hit:fire("CursorEndDrag", release)
                    hit:fire("CursorClick", release)
                    retry_drag = drag_to(hit, x, shelf_y, team_x[target], team_y, 73)
                    early_preview = toast.text == prompt
                end
                connection, frames = host:connect("player", 6)
                after = receive(frames, connection)
            elseif case.countdown then
                local opponent, updates = host:connect("opponent", 2)
                assert(opponent)
                after = receive(updates, connection)
            else
                local command = case.replace and {action = "reroll"}
                    or {action = "freeze", kind = "pet", offer = 3}
                after = request(host, connection, before, command, 2)
            end
            assert(after.round == before.round and after.seat == before.seat)
            assert(after.host_revision > before.host_revision)
            assert((after.next_sequence > before.next_sequence) == (not case.countdown))
            assert((after.shop[shelf][1].id ~= old.id) == (case.replace == true))

            if case.expire_feedback then assert(test_client:report_online_error("fixture error")) end
            if case.old_countdown then
                if case.market_first then
                    local snapshot = handlers.AP_DuelSnapshot
                    handlers.AP_DuelSnapshot = function() end
                    host_duel_view(after, 0, 12, 57)
                    handlers.AP_DuelSnapshot = snapshot
                    early_stock = online.is_shop_stock_current()
                    host_duel_view(after, reconnect_ack, 12, 57, true)
                else
                    host_duel_view(after, reconnect_ack, 12, 57, true)
                    early_stock = online.is_shop_stock_current()
                    host_duel_view(after, 0, 12, 57)
                end
            elseif not case.reversed then
                host_duel_view(after, reconnect_ack or 0, nil, 59, case.omit_stock or case.newer_countdown, case.market_first)
            end
            local stale_feedback
            if case.start_late then
                local over_target = ui_ev(team_x[target], team_y, 71)
                hit:fire("CursorDown", ui_ev(x, shelf_y, 71))
                hit:fire("CursorBeginDrag", over_target)
                assert(toast.text ~= prompt, "unconfirmed stock showed a preview at drag start")
                release = over_target
            elseif case.expire_feedback then
                assert(toast.visible and toast.text == "fixture error", "expected feedback during the gap: " .. toast.text)
                OnUpdate(5)
                assert(toast.text ~= "fixture error", "fixture feedback did not expire")
                assert(toast.text ~= prompt, "expired feedback revealed an unconfirmed preview")
            elseif case.reversed then
                local opponent, updates = host:connect("opponent", 3)
                assert(opponent)
                local countdown = receive(updates, connection)
                assert(countdown.next_sequence == after.next_sequence and countdown.host_revision > after.host_revision)
                host_duel_view(countdown, 0, 12, 58, true)
                assert(toast.text ~= prompt, "v12 must wait for stock confirmation")
                host_duel_view(after, 0, 11, 59, false, case.market_first)
                assert(online.match_state().version == 12 and online.match_state().remaining == 58,
                    "late v11 must not roll back public v12 state")
                assert(toast.visible and toast.text == prompt, "v11 must confirm stock for the same sequence")
            elseif case.newer_countdown then
                local opponent, updates = host:connect("opponent", 3)
                assert(opponent)
                local countdown = receive(updates, connection)
                assert(countdown.next_sequence == after.next_sequence and countdown.host_revision > after.host_revision)
                host_duel_view(countdown, 0, nil, 58, true)
                assert(toast.text ~= prompt, "a newer countdown restored unconfirmed drag feedback")
                host_duel_view(after, 0)
                assert(toast.visible and toast.text == prompt, "same inventory at the required revision must restore the drag")
            elseif case.replace then
                stale_feedback = toast.text == prompt
                hit:fire("CursorDrag", release)
                stale_feedback = stale_feedback or toast.text == prompt
            end
            local visible = assert(online.shop_snapshot()[shelf][1])
            assert(visible.id == (case.omit_stock and old.id or after.shop[shelf][1].id))
            if case.same_id then
                assert(visible.id == old.id and visible.offer_uid == old.offer_uid, "fixture must reuse the client UID")
                stale_feedback = toast.text == prompt
            end
            if retry_drag then release = retry_drag end
            hit:fire("CursorEndDrag", release)
            hit:fire("CursorClick", release)
            local packets = shop_packets()
            if case.replace or case.same_id then
                assert(#packets == prior_packets, "old v11 drag sent a command after the same-ID replacement")
                assert(not early_preview, "old v11 reenabled drag feedback during recovery")
                assert(not early_stock, "only half of the reconnect receipt unlocked shopping")
                assert(#packets == prior_packets and not online.pending_action(), "old drag sent a command for replacement stock")
                assert(not test_client.shop_ctrl.selection, "rejected drag must suppress the trailing click")
                assert(not stale_feedback, "unconfirmed or replaced stock showed drag feedback")
                local untouched = host.match:snapshot("player")
                assert(untouched.next_sequence == after.next_sequence and untouched.shop.gold == after.shop.gold)
                assert(untouched.shop[shelf][1].id == after.shop[shelf][1].id)
                if case.omit_stock then host_duel_view(after, reconnect_ack or 0) end
                if case.reconnect then assert(reconnect_ack > 0 and online.is_shop_stock_current()) end
                drag_between(hit, x, shelf_y, team_x[target], team_y, 72)
                packets = shop_packets()
            end
            local packet = assert(packets[prior_packets + 1], "expected valid drop to submit")
            assert(#packets == prior_packets + 1 and packet[5] == (is_pet and 11 or 16)
                and packet[6] % 65536 == after.round and packet[7] == after.next_sequence
                and packet[9] == 1 and packet[10] == target)
            local finished = request(host, connection, after,
                {action = is_pet and "buy" or "feed", offer = 1, target = target}, 7)
            local product = after.shop[shelf][1].id
            assert(not finished.shop[shelf][1] and finished.shop.gold == after.shop.gold - 3)
            if is_pet then
                assert(finished.shop.team[target].id == product)
            else
                local food = release_catalog.food_by_id[product]
                local previous, fed = after.shop.team[target], finished.shop.team[target]
                assert(fed.attack == previous.attack + food.attack and fed.health == previous.health + food.health)
            end
            host_duel_view(finished, packet[8], (case.old_countdown or case.reversed) and 13 or nil)
            assert(not online.pending_action())
            OnDestroy()
            print("PASS split-stock duel " .. case.name .. " / " .. kind)
        end
    end
end
test_split_duel_stock()

local function arena_case(name, run)
    sent, handlers = {}, {}
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    local ok, err = pcall(function()
        stage:FindChild("LobbyFront/BtnArenaHit"):fire("CursorClick")
        local arena = assert(test_client.session and test_client.session.run)
        test_client:close_mode_intro()
        run(arena.shop)

        -- The view carries Arena's runtime identity. The domain snapshots stay serializable.
        local snap = arena:snapshot().shop
        for _, shelf in ipairs({"pets", "foods", "rewards"}) do
            for index, offer in pairs(arena.shop[shelf]) do
                if offer then
                    assert(offer.offer_uid == nil and snap[shelf][index].offer_uid == nil,
                        "Arena offer identity must stay out of model and snapshot")
                end
            end
        end
    end)
    OnDestroy()
    if not ok then failures[#failures + 1] = name .. ": " .. tostring(err)
    else print("PASS same-stock Arena " .. name) end
end

local arena_shop = require("autopets.turtle.shop")
local function arena_same_roll_seed()
    for candidate = 1, 100 do
        local shop = arena_shop.new(candidate)
        local before = shop.pets[1]
        assert(shop:reroll())
        if shop.pets[1].id == before.id and shop.pets[1].cost == before.cost then return candidate end
    end
    error("no deterministic Arena refill fixture")
end

local arena_seed = client_seed
client_seed = arena_same_roll_seed()
arena_case("same-price reroll", function(shop)
    local before = assert(shop.pets[1])
    local hit = stage:FindChild(offer1_path .. "/Hit")
    local release = drag_to(hit, offer_x[1], shelf_y, team_x[1], team_y, 61)
    assert(test_client:reroll())
    local after = assert(shop.pets[1])
    assert(after.id == before.id and after.cost == before.cost and after ~= before)
    local gold = shop.gold
    hit:fire("CursorEndDrag", release)
    assert(shop.gold == gold and #shop.team == 0 and shop.pets[1] == after,
        "stale Arena drag bought same-price replacement")
    drag_between(hit, offer_x[1], shelf_y, team_x[1], team_y, 62)
    assert(#shop.team == 1 and shop.gold == gold - after.cost)
end)
client_seed = arena_seed

arena_case("in-place discount", function(shop)
    local food = assert(shop.foods[1])
    local hit = stage:FindChild("OfferFront/Food1/Hit")
    local release = drag_to(hit, common.COORDS.shop_food_x[1], shelf_y, dz_x, dz_y, 63)
    shop:discount_foods(1)
    assert(shop.foods[1] == food and food.cost < food.base_cost)
    hit:fire("CursorEndDrag", release)
    assert(food.frozen, "in-place discount must preserve the drag source")
end)

arena_case("same-price generated food", function(shop)
    local team = assert(shop:summon_shop("ant"))
    local id = shop.foods[1].id
    local cost = shop.foods[1].cost
    local hit = stage:FindChild("OfferFront/Food1/Hit")
    local release = drag_to(hit, common.COORDS.shop_food_x[1], shelf_y, dz_x, dz_y, 65)
    assert(test_client:feed_food(1, team.slot))
    local replacement = assert(shop:add_food_offer(id, {cost = cost}))
    assert(shop.foods[1] == replacement)
    hit:fire("CursorEndDrag", release)
    assert(not replacement.frozen, "stale drag froze the same-price generated food")
end)

arena_case("same-price reward advances into slot", function(shop)
    local team = assert(shop:summon_shop("ant"))
    local catalog = shop.catalog
    shop.catalog = setmetatable({pets_at_tier = function() return {catalog.pet_by_id.dodo} end}, {__index = catalog})
    shop:add_xp(team, 5)
    local before, after = shop.rewards[1], shop.rewards[2]
    assert(before and after and before.id == after.id and before.cost == after.cost and before ~= after)
    local hit = stage:FindChild("OfferFront/Reward1/Hit")
    local x = common.COORDS.shop_reward_x
    local release = drag_to(hit, x, shelf_y, dz_x, dz_y, 67)
    assert(test_client:buy_pet(1, 2, true))
    assert(shop.rewards[1] == after)
    hit:fire("CursorEndDrag", release)
    assert(not after.frozen, "stale drag froze the same-price replacement reward")
    drag_between(hit, x, shelf_y, dz_x, dz_y, 68)
    assert(after.frozen)
end)

local function start_interrupted_drag_case(mode, seed_value)
    client_seed = seed_value
    if mode == "friend_duel" then
        start_duel_market_drag()
        duel_view(1, 1, 1, 1, 60, nil, original_market)
    else
        sent, handlers = {}, {}
        root, stage = build_mock_root()
        script.object = root
        OnStart()
        stage:FindChild("LobbyFront/BtnArenaHit"):fire("CursorClick")
    end
    if test_client.mode_intro_open then stage:FindChild("Overlays/BtnCloseHit"):fire("CursorClick") end
    if mode == "arena" then
        drag_between(stage:FindChild("OfferFront/Offer1/Hit"), offer_x[1], shelf_y, team_x[1], team_y, 71)
        OnUpdate(5)
    end

end

local function interrupt_for_lobby()
    stage:FindChild("TopHud/BtnLobbyHit"):fire("CursorClick")
    stage:FindChild("Overlays/BtnCloseHit"):fire("CursorClick")
end

local function anonymous_event(x, y)
    local event = ui_ev(x, y)
    event.touchId = nil
    return event
end

local function check_interleaved_touch(mode, seed_value, fresh_first, unnumbered)
    start_interrupted_drag_case(mode, seed_value)
    local index = mode == "friend_duel" and 1 or 2
    local hit = stage:FindChild("OfferFront/Offer" .. index .. "/Hit")
    local before = #shop_packets()
    local old = ui_ev(dz_x, dz_y, 73)
    if unnumbered then
        local start = anonymous_event(offer_x[index], shelf_y)
        hit:fire("CursorDown", start)
        hit:fire("CursorBeginDrag", start)
        hit:fire("CursorDrag", anonymous_event(dz_x, dz_y))
    else
        drag_to(hit, offer_x[index], shelf_y, dz_x, dz_y, 73)
    end
    if mode == "friend_duel" then
        OnDisable()
        local tb = stage:FindChild("ShopFront/ToastBar")
        local vm_dis = test_client:view_model()
        local coach_msg = vm_dis.coach and vm_dis.coach.active and vm_dis.coach.text or nil
        assert(tb.text ~= "松手冻结" and (not tb.visible or tb.text == coach_msg), "disable must clear the drag preview")
        OnEnable()
    else
        interrupt_for_lobby()
    end

    local fresh = ui_ev(offer_x[index], shelf_y, 74)
    hit:fire("CursorDown", fresh)
    hit:fire("CursorEndDrag", anonymous_event(dz_x, dz_y))
    if fresh_first then hit:fire("CursorClick", fresh) end
    local selection = test_client.shop_ctrl.selection
    assert((selection and selection.index or false) == (fresh_first and index or false))
    for _ = 1, 2 do
        hit:fire("CursorClick", old)
        assert(test_client.shop_ctrl.selection == selection, "late first touch changed the second touch's selection")
    end
    if not fresh_first then hit:fire("CursorClick", fresh) end
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == index)

    local reused = ui_ev(offer_x[index], shelf_y, 73)
    hit:fire("CursorDown", reused)
    hit:fire("CursorClick")
    assert(not test_client.shop_ctrl.selection, "fresh matching Down must allow the same ID again")
    hit:fire("CursorClick")
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == index,
        "callback-only click must still select")
    assert(#shop_packets() == before)
    OnDestroy()
    print("PASS interleaved cancelled touch", mode, seed_value, fresh_first, unnumbered)
end

local function cancel_offer_drag(mode, hit, index, touch)
    local release = drag_to(hit, offer_x[index], shelf_y, dz_x, dz_y, touch)
    if mode == "friend_duel" then
        OnDisable()
        OnEnable()
    else
        interrupt_for_lobby()
    end
    return release
end

local function check_cancelled_hold(mode, seed_value, hold, anonymous)
    start_interrupted_drag_case(mode, seed_value)
    local index = mode == "friend_duel" and 1 or 2
    local hit = stage:FindChild("OfferFront/Offer" .. index .. "/Hit")
    local before = #shop_packets()
    local release = cancel_offer_drag(mode, hit, index, 73)

    OnUpdate(hold)
    hit:fire("CursorEndDrag", release)
    if anonymous then hit:fire("CursorClick") else hit:fire("CursorClick", release) end
    assert(not test_client.shop_ctrl.selection, "late click selected after holding for " .. hold .. " seconds")
    if not anonymous then
        hit:fire("CursorClick", release)
        assert(not test_client.shop_ctrl.selection, "duplicate terminal click selected")
    end

    local fresh = ui_ev(offer_x[index], shelf_y, 73)
    hit:fire("CursorDown", fresh)
    hit:fire("CursorClick", fresh)
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == index,
        "genuine matching Down must allow a new selection")
    assert(#shop_packets() == before, "cancelled release must not send a shop action")
    OnDestroy()
    print("PASS held cancelled drag", mode, seed_value, hold, anonymous)
end

local function check_same_hit_cancelled_drags(mode, seed_value, swap_ids, end_order)
    start_interrupted_drag_case(mode, seed_value)
    local index = mode == "friend_duel" and 1 or 2
    local hit = stage:FindChild("OfferFront/Offer" .. index .. "/Hit")
    local before = #shop_packets()
    local first = cancel_offer_drag(mode, hit, index, swap_ids and 920 or 910)
    local second = cancel_offer_drag(mode, hit, index, swap_ids and 910 or 920)
    local older, latest = first, second
    if end_order == "first-last" then older, latest = second, first end
    if end_order == "ambiguous" then
        hit:fire("CursorEndDrag", anonymous_event(dz_x, dz_y))
    else
        if end_order ~= "second-only" then hit:fire("CursorEndDrag", older) end
        hit:fire("CursorEndDrag", latest)
    end
    hit:fire("CursorClick")
    assert(not test_client.shop_ctrl.selection, "the anonymous cancelled click must be suppressed")
    if end_order == "second-only" then hit:fire("CursorEndDrag", older) end
    hit:fire("CursorClick", older)
    assert(not test_client.shop_ctrl.selection, "the anonymous click consumed another contact")
    if end_order == "second-last" or end_order == "first-last" then
        local fresh = ui_ev(offer_x[index], shelf_y, older.touchId)
        hit:fire("CursorDown", fresh)
        hit:fire("CursorClick", fresh)
        assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == index)
        hit:fire("CursorClick")
        assert(not test_client.shop_ctrl.selection, "the first anonymous click must consume the latest EndDrag")
    end
    hit:fire("CursorClick", latest)
    assert(not test_client.shop_ctrl.selection, "an identified duplicate of the latest release selected")

    hit:fire("CursorClick")
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == index,
        "completed contacts must allow an independent callback-only click")
    assert(#shop_packets() == before)
    OnDestroy()
    print("PASS same-hit cancellations", mode, seed_value, swap_ids, end_order)
end

local function check_held_contact_limit()
    start_interrupted_drag_case("arena", 23)
    local hit = stage:FindChild("OfferFront/Offer2/Hit")
    local held = cancel_offer_drag("arena", hit, 2, 910)
    for touch = 920, 935 do
        local ended = cancel_offer_drag("arena", hit, 2, touch)
        hit:fire("CursorEndDrag", ended)
    end
    hit:fire("CursorEndDrag", held)
    hit:fire("CursorClick", held)
    assert(not test_client.shop_ctrl.selection, "ended contacts evicted a contact that was still held")
    local fresh = ui_ev(offer_x[2], shelf_y, 910)
    hit:fire("CursorDown", fresh)
    hit:fire("CursorClick", fresh)
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == 2)
    OnDestroy()
    print("PASS held contact survives 16 releases without clicks")
end

local function check_anonymous_cancelled_click(same_hit, fresh_first)
    start_interrupted_drag_case("arena", 23)
    local old = stage:FindChild("OfferFront/Offer2/Hit")
    local start = anonymous_event(offer_x[2], shelf_y)
    local finish = anonymous_event(dz_x, dz_y)
    old:fire("CursorDown", start)
    old:fire("CursorBeginDrag", start)
    old:fire("CursorDrag", finish)
    interrupt_for_lobby()

    local index = same_hit and 2 or 3
    local fresh = stage:FindChild("OfferFront/Offer" .. index .. "/Hit")
    local event = ui_ev(offer_x[index], shelf_y, 77)
    if not same_hit then fresh:fire("CursorDown", event) end
    old:fire("CursorEndDrag", finish)
    if fresh_first then fresh:fire("CursorClick", event) end
    local selection = test_client.shop_ctrl.selection
    old:fire("CursorClick")
    assert(test_client.shop_ctrl.selection == selection, "anonymous late click changed selection")
    if same_hit then fresh:fire("CursorDown", event) end
    if not fresh_first then fresh:fire("CursorClick", event) end
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == index)
    OnDestroy()
    print("PASS completely anonymous cancelled click", same_hit, fresh_first)
end

local function check_two_cancelled_drags(reverse)
    start_interrupted_drag_case("arena", 29)
    local team = stage:FindChild("TeamFront/Team1/Hit")
    local offer = stage:FindChild("OfferFront/Offer2/Hit")
    local first = drag_to(team, team_x[1], team_y, dz_x, dz_y, 75)
    interrupt_for_lobby()
    local second = drag_to(offer, offer_x[2], shelf_y, dz_x, dz_y, 76)
    interrupt_for_lobby()
    local releases = {{team, first}, {offer, second}}
    if reverse then releases[1], releases[2] = releases[2], releases[1] end
    for _, release in ipairs(releases) do
        release[1]:fire("CursorEndDrag", release[2])
        release[1]:fire("CursorClick", release[2])
        assert(not test_client.shop_ctrl.selection, "cancelled drag lost its pending click")
    end

    local fresh = ui_ev(offer_x[2], shelf_y, 76)
    offer:fire("CursorDown", fresh)
    offer:fire("CursorClick", fresh)
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.index == 2)
    offer:fire("CursorClick")
    assert(not test_client.shop_ctrl.selection)
    OnUpdate(1.25)
    team:fire("CursorClick", first)
    assert(not test_client.shop_ctrl.selection, "completed cancellation must suppress a duplicate click")
    OnUpdate(1)
    team:fire("CursorClick")
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.kind == "team",
        "duplicate callbacks must not extend suppression of a later click-only input")
    OnDestroy()
    print("PASS two pending cancelled drags arena seed 29", reverse)
end

for _, fresh_first in ipairs({false, true}) do
    for _, unnumbered in ipairs({false, true}) do
        check_interleaved_touch("arena", 23, fresh_first, unnumbered)
        check_interleaved_touch("friend_duel", 37, fresh_first, unnumbered)
    end
    check_anonymous_cancelled_click(false, fresh_first)
    check_two_cancelled_drags(fresh_first)
end
check_anonymous_cancelled_click(true, false)
for _, hold in ipairs({2.25, 5.25}) do
    for _, anonymous in ipairs({false, true}) do
        check_cancelled_hold("arena", 23, hold, anonymous)
        check_cancelled_hold("friend_duel", 37, hold, anonymous)
    end
end

for _, swap_ids in ipairs({false, true}) do
    for _, end_order in ipairs({"second-only", "second-last", "first-last", "ambiguous"}) do
        check_same_hit_cancelled_drags("arena", 23, swap_ids, end_order)
        check_same_hit_cancelled_drags("friend_duel", 37, swap_ids, end_order)
    end
end
check_held_contact_limit()

assert(#failures == 0, table.concat(failures, "\n"))

print("shop drag-and-drop & clean UX tests passed (" .. _VERSION .. ")")

-- Verify Friend OFF (solo 1-1) build: BtnDuel stripped, BtnArena & BtnRoom start locally, full 106-entry Petpedia intact.
local solo_pkg = package.loaded["turtle_client_pkg"]
solo_pkg.friend_duel = false
solo_pkg.online_bridge = nil
solo_pkg.ui_online = nil
sent, handlers = {}, {}
root, stage = build_mock_root()
script.object = root
dofile("./platform/turtle_ui.lua")
local function path(name) return stage:FindChild(name) end
local function click(name) path(name):fire("CursorClick") end
OnStart()
assert(path("LobbyFront/BtnDuelHit").listeners.CursorClick == nil, "BtnDuelHit must not bind in Friend OFF build")
assert(path("LobbyFront/BtnArenaHit").listeners.CursorClick ~= nil, "BtnArenaHit must bind in Friend OFF build")
assert(path("LobbyFront/BtnRoomHit").listeners.CursorClick ~= nil, "BtnRoomHit must bind in Friend OFF build")
click("LobbyFront/BtnRoomHit")
assert(test_client.session and test_client.session.mode == "solo_room" and test_client.session.authority == "local_solo_room")
assert(test_client.screen == "shop")
if test_client.mode_intro_open then click("Overlays/BtnCloseHit") end
click("TopHud/BtnLobbyHit")
click("Overlays/BtnConfirmHit")
assert(path("LobbyFront").visible)
click("LobbyFront/BtnCodexHit")
assert(path("PetpediaFront/TabAllLabel").text == "全部 106")
assert(path("PetpediaFront/TabPetsLabel").text == "宠物 60")
assert(path("PetpediaFront/PageInfo").text == "第 1 / 14 页")
assert(not path("PetpediaFront/BtnPrevPageHit").active, "First catalog page disables previous input")
assert(path("PetpediaFront/RowHead1").text == "●")
assert(path("PetpediaFront/RowHead2").text == "●")
assert(not path("PetpediaFront/RowHead3").visible)
click("PetpediaFront/CardHit3")
assert(path("PetpediaFront/DetailHeader").text == "蟋蟀")
local lv1_desc = path("PetpediaFront/DetailSkills").text
click("PetpediaFront/Lv3Hit")
assert(path("PetpediaFront/DetailSkills").text ~= lv1_desc)
assert(path("ShopFront/Tooltip/PreviewAtkVal").text == "3")
click("PetpediaFront/BtnNextPageHit")
assert(path("PetpediaFront/PageInfo").text == "第 2 / 14 页")
assert(test_client:view_model().petpedia.level == 1)
click("PetpediaFront/CardHit2")
click("PetpediaFront/TabFoodsHit")
assert(path("PetpediaFront/TabFoodsLabel").text == "食物 27")
assert(path("PetpediaFront/PageInfo").text == "第 1 / 4 页")
local first_food = test_client:view_model().petpedia.items[1]
assert(first_food and require("autopets.turtle.catalog").food_by_id[first_food.id])
assert(path("PetpediaFront/DetailHeader").text == first_food.name)
click("PetpediaFront/TierDie0Hit")
assert(test_client:view_model().petpedia.total == 11, "TierDie0 must filter all 11 non-tier equipment perks")
assert(path("PetpediaFront/RowHead1").text == "非阶位")
assert(not path("PetpediaFront/Lv3Hit").active, "Equipment cannot claim an ability level")
for _, tab in ipairs({"All", "Pets", "Rare", "Tokens", "Foods", "Perks"}) do
    assert(path("PetpediaFront/Tab" .. tab .. "Hit").listeners.CursorClick ~= nil, "all 6 Petpedia tabs must stay active")
end
click("PetpediaFront/BtnCloseHit")
assert(path("LobbyFront").visible)
OnDestroy()

-- Wave 1: Full 3-step Novice Coach end-to-end UX contract (zero 4s burial, selection-aware highlights,
-- immediate step transition, error recovery without stale text, battle EventText watch hint, settlement completion).
do
    client_seed = 7
    root, stage = build_mock_root()
    script.object = root
    OnStart()
    local p = function(n) return stage:FindChild(n) end
    local tap = function(n) p(n):fire("CursorClick") end
    local C_COACH = common.hex(common.THEME.pad_coach)

    tap("LobbyFront/BtnArenaHit")
    -- Step 1 idle: ToastBar shows 引导 1/3 and OfferFrame1 is coach-highlighted
    assert(p("ShopFront/ToastBar").visible and p("ShopFront/ToastBar").text:find("引导 1/3", 1, true),
        "Step 1 idle must show coach 1/3, got " .. tostring(p("ShopFront/ToastBar").text))
    assert(p("UnitBases/OfferFrame1").imageColor == C_COACH, "Step 1 idle must highlight affordable OfferFrame1")

    -- Step 1 illegal op (click battle with empty team) shows error, then TTL restores coach 1/3!
    tap("ShopFront/BtnBattleHit")
    assert(p("ShopFront/ToastBar").visible and not p("ShopFront/ToastBar").text:find("引导 1/3", 1, true),
        "illegal battle click must surface error message immediately")
    OnUpdate(3.0)
    assert(p("ShopFront/ToastBar").visible and p("ShopFront/ToastBar").text:find("引导 1/3", 1, true),
        "after error TTL expires, ToastBar must cleanly restore coach 1/3")

    -- Step 1 selected: clicking Offer1 switches highlight to empty TeamPad1 & updates prompt!
    tap("OfferFront/Offer1/Hit")
    assert(p("ShopFront/ToastBar").text:find("引导 1/3", 1, true) and p("ShopFront/ToastBar").text:find("石台", 1, true),
        "Step 1 selected must guide placing onto highlighted stone pad")
    assert(p("TeamFront/Team1/PerkIcon").visible and p("TeamFront/Team1/PerkIcon").imageId == 100110, "Step 1 selected marks the vacant stone")

    -- Step 1 -> Step 2 transition: buying pet IMMEDIATELY shows 引导 2/3 (0s wait, NOT buried by '购入'!)
    tap("TeamFront/Team1/Hit")
    assert(test_client:view_model().shop.team_size == 1)
    assert(p("ShopFront/ToastBar").visible and p("ShopFront/ToastBar").text:find("引导 2/3", 1, true),
        "buying pet must IMMEDIATELY show coach 2/3, got " .. tostring(p("ShopFront/ToastBar").text))
    assert(p("UnitBases/FoodFrame1").imageColor == C_COACH, "Step 2 idle must highlight legal affordable FoodFrame1")

    tap("TeamFront/Team1/Hit")
    local selected_tip, skip = p("ShopFront/Tooltip"), p("ShopFront/BtnCoachSkipHit")
    assert(selected_tip.visible and skip.active)
    assert(selected_tip.y - selected_tip.h / 2 > skip.y + skip.h / 2,
        "selected team details must stay above the dock's skip hit area")
    tap("TeamFront/Team1/Hit")

    -- Let buy-glow micro-animation settle, then select Food1 -> occupied ally TeamPad1 highlights!
    OnUpdate(0.5)
    tap("OfferFront/Food1/Hit")
    assert(p("ShopFront/ToastBar").text:find("引导 2/3", 1, true),
        "Step 2 selected must keep coach 2/3 prompt")
    local food_tip = p("ShopFront/Tooltip")
    assert(food_tip.visible and food_tip.x - food_tip.w / 2 > common.COORDS.shop_team_x[1] + common.COORDS.shop_team_hit_w / 2,
        "Food1 Tooltip must completely clear frontline Team1")
    assert(p("UnitBases/TeamPad1").imageColor == C_COACH, "Step 2 selected must highlight occupied ally TeamPad1")

    -- Step 2 -> Step 3 transition: feeding pet IMMEDIATELY shows 引导 3/3 and highlights BtnBattle!
    tap("TeamFront/Team1/Hit")
    assert(p("ShopFront/ToastBar").visible and p("ShopFront/ToastBar").text:find("引导 3/3", 1, true),
        "feeding pet must IMMEDIATELY show coach 3/3, got " .. tostring(p("ShopFront/ToastBar").text))
    assert(p("ShopFront/BtnBattleBg").imageColor == common.hex(common.THEME.cta_battle_coach),
        "Step 3 must highlight BtnBattle with warm golden-orange coach tint")

    -- BtnCoachSkip cleanly hides ToastBar & never leaks stale hidden '购入'/'喂食' text!
    tap("ShopFront/BtnCoachSkipHit")
    assert(not p("ShopFront/ToastBar").visible, "skipping coach must clear ToastBar cleanly")
    assert(not skip.visible and not skip.active, "skipping coach must immediately disable its hot zone")

    -- Re-enable coach, verify reduce_flash static highlight & battle-phase EventText watch hint
    test_client:update_settings({beginner_tips = true, reduce_flash = true})
    test_client:clear_selection()
    OnEnable()
    assert(p("ShopFront/ToastBar").text:find("引导 2/3", 1, true) or p("ShopFront/ToastBar").text:find("引导 3/3", 1, true))
    assert(test_client:submit_turn())
    OnEnable()
    local bvm = test_client:battle_frame_view_model()
    assert(bvm.coach and bvm.coach.active == true and bvm.coach.target_kind == "battle_watch",
        "battle_frame_view_model must include active battle_watch coach")
    assert(p("BattleFront/EventText").visible and p("BattleFront/EventText").text:find("引导 3/3", 1, true),
        "battle EventText must visibly render the Round 1 coach watch hint")
    OnDestroy()
end

print("solo Turtle lobby, Wave 1 3-step coach, and full 106-entry Petpedia bindings passed (" .. _VERSION .. ")")

-- CP2-A O1 + O2 Regression Suite:
--   1. Home vertical layout, Continue/Abandon/Return-Lobby/Exit strict separation & phase resume
--   2. Hover vs Selection separation (CursorEnter/CursorExit previews without mutating buy/sell/freeze target)
--   3. Contextual Tooltip for all 13 sources + Petpedia round-trip restoration
--   4. Bottom context bar: Buy+Freeze (pet), Freeze-ONLY (single-target food), Use+Freeze (auto food), Sell (team)
do
    client_seed = 7
    local exit_signals = {}
    local orig_server_signal = _G.game.ServerSignal
    _G.game.ServerSignal = function(name)
        local vals = {}
        return {
            AddInt = function(_, v) vals[#vals + 1] = v end,
            AddBool = function(_, v) vals[#vals + 1] = v end,
            SendSignal = function()
                if name == "AP_StageExit" then exit_signals[#exit_signals + 1] = {name = name, vals = vals} end
                return true
            end,
        }
    end
    root, stage = build_mock_root(true)
    script.object = root
    OnStart()
    local p = function(n) return stage:FindChild(n) end
    local tap = function(n) p(n):fire("CursorClick") end

    -- O1: Clean Home vertical stack & Baton 2 labels
    assert(semantic_text(p("LobbyFront/TitleText")) == "小动物自走棋")
    assert(p("LobbyFront/TitleRibbonBg") == nil and p("LobbyFront/Subtitle") == nil)
    assert(p("LobbyFront/BtnArenaBg").x == 0 and p("LobbyFront/BtnArenaBg").y == -39)
    assert(p("LobbyFront/BtnRoomBg").x == 0 and p("LobbyFront/BtnRoomBg").y == -114)
    assert(semantic_text(p("LobbyFront/BtnCodexLabel")) == "图鉴")
    assert(semantic_text(p("LobbyFront/BtnGuideLabel")) == "玩法指引")
    assert(semantic_text(p("LobbyFront/BtnSettingsLabel")) == "设置")
    assert(semantic_text(p("LobbyFront/BtnExitLabel")) == "退出游戏")
    assert(not p("LobbyFront/BtnContinueHit") and not p("LobbyFront/BtnAbandonHit"))

    -- Start Arena -> fill all 13 shop sources (5 team + 5 pets + 2 foods + 1 reward)
    tap("LobbyFront/BtnArenaHit")
    local shop = test_client.session.run.shop
    -- Owner's round-three report: the portrait and tier painted but the dynamic fields were blank.
    local original_team, original_tier = shop.team, shop.tier
    shop.team, shop.round, shop.tier = {}, 3, 2
    assert(shop:summon_shop("horse", 1))
    assert(shop:summon_shop("ant", 2))
    OnEnable()
    for i, name in ipairs({"马", "蚂蚁"}) do
        local hit = p("TeamFront/Team" .. i .. "/Hit")
        hit:fire("CursorEnter")
        local tip = p("ShopFront/Tooltip")
        local detail = test_client:view_model().shop.tooltip
        assert(tip.visible and semantic_text(tip:GetChild("TipTierVal")) == "★1 Lv1")
        assert(tip:GetChild("Header").visible and tip:GetChild("Header").text == name)
        assert(tip:GetChild("TipCoinIcon").visible and tip:GetChild("TipCoinVal").text == "+" .. detail.sell_value)
        assert(tip:GetChild("TipCoinVal").visible and tip:GetChild("Body").visible)
        local effect = common.strip_leading_trigger(common.normalize_stat_text(detail.desc[1]), detail.trigger_label)
        assert(#effect > 0 and #detail.trigger_label > 0)
        assert(tip:GetChild("Body").text:gsub("%s+", ""):find((detail.trigger_label .. "→" .. effect):gsub("%s+", ""), 1, true))
        hit:fire("CursorExit")
    end
    shop.team, shop.tier = original_team, original_tier
    shop.gold = 20
    shop.round = 9
    shop.pets = {
        {id = "ant", cost = 3, base_cost = 3, frozen = false},
        {id = "cricket", cost = 3, base_cost = 3, frozen = false},
        {id = "rooster", cost = 3, base_cost = 3, frozen = false},
        {id = "deer", cost = 3, base_cost = 3, frozen = false},
        {id = "cow", cost = 3, base_cost = 3, frozen = false},
    }
    shop.foods = {
        {id = "apple", cost = 3, base_cost = 3, frozen = false},
        {id = "canned_food", cost = 3, base_cost = 3, frozen = false},
    }
    shop.rewards = {{id = "leopard", cost = 0, base_cost = 0, frozen = false}}
    while #shop.team < 5 do assert(shop:summon_shop("fish")) end
    OnEnable()

    -- Verify one input-transparent detail card follows all 13 sources.
    local all_13 = {
        "TeamFront/Team1/Hit", "TeamFront/Team2/Hit", "TeamFront/Team3/Hit", "TeamFront/Team4/Hit", "TeamFront/Team5/Hit",
        "OfferFront/Offer1/Hit", "OfferFront/Offer2/Hit", "OfferFront/Offer3/Hit", "OfferFront/Offer4/Hit", "OfferFront/Offer5/Hit",
        "OfferFront/Food1/Hit", "OfferFront/Food2/Hit", "OfferFront/Reward1/Hit",
    }
    local tip = p("ShopFront/Tooltip")
    local tip_rim = p("ShopFront/Tooltip/TipRim")
    local tip_paper = p("ShopFront/Tooltip/Paper")
    local tip_div = p("ShopFront/Tooltip/TipDivider")
    for i, hpath in ipairs(all_13) do
        local c = common.COORDS
        local is_team = i <= 5
        local available_utf8 = _G.utf8
        _G.utf8 = nil
        p(hpath):fire("CursorEnter")
        _G.utf8 = available_utf8
        local detail = test_client:view_model().shop.tooltip
        local header, price, body = tip:GetChild("Header"), tip:GetChild("TipCoinVal"), tip:GetChild("Body")
        local tier = tip:GetChild("TipTierVal")
        assert((header.y - header.h / 2 > tier.y + tier.h / 2 or header.x - header.w / 2 > tier.x + tier.w / 2)
            and math.min(header.y - header.h / 2, tier.y - tier.h / 2) > body.y + body.h / 2,
            "opaque tooltip text boxes must not cover a neighboring text area: " .. hpath)
        assert(header.visible and header.text == detail.name and header.h >= 32, "native Tooltip name: " .. hpath)
        local cost = is_team and detail.sell_value or detail.cost
        if cost ~= nil then
            local expected = is_team and ("+" .. cost) or (cost == 0 and "免费" or tostring(cost))
            assert(price.visible and price.text == expected and price.h >= 26, "native Tooltip price: " .. hpath)
        end
        local description = (detail.desc and detail.desc[detail.level or 1]) or detail.desc_lv1 or detail.active_desc or ""
        local trigger = detail.trigger_label or ""
        description = common.strip_leading_trigger(common.normalize_stat_text(description), trigger)
        local flat_body = body.text:gsub("%s+", "")
        assert(body.visible and body.h >= 28 and not body.text:find("<", 1, true)
            and flat_body:find(description:gsub("%s+", ""), 1, true)
            and (detail.kind == "food" or flat_body:find(trigger:gsub("%s+", ""), 1, true)),
            "native Tooltip trigger/effect: " .. hpath)
        assert(tip.visible, "hover detail must be visible for " .. hpath)
        local ta = require("tests.support.tooltip-assertions")
        local hud = p("TopHud")
        local l, r, b, t = ta.assert_card_bounds(hpath, tip.x, tip.y, tip.w, tip.h, {
            max_top = hud.y - hud.h / 2,
            check_toast = true,
            expect_fixed_width = (not is_team) or detail.preview == nil,
        })
        ta.assert_unity_fit(hpath .. "/Body", body.text, body.h, ta.BODY_MAX_COLS, ta.BODY_LINE_H)
        if detail.preview then
            local pdesc = tip:GetChild("PreviewDesc")
            ta.assert_unity_fit(hpath .. "/PreviewDesc", pdesc.text, pdesc.h, ta.PREVIEW_MAX_COLS, ta.PREVIEW_LINE_H)
        end
        local source = is_team and c.shop_team_x[i] or i <= 10 and c.shop_offer_x[i - 5]
            or i <= 12 and c.shop_food_x[i - 10] or c.shop_reward_x
        assert(tip.x + body.x == source, "card must follow its source column: " .. hpath)
        if is_team then
            assert(b >= c.shop_team_y + c.shop_team_hit_h / 2 or t <= c.shop_team_y - c.shop_team_hit_h / 2,
                "hover must clear its own team slot: " .. hpath)
        else
            assert(b == c.shop_shelf_y + c.shop_offer_hit_h / 2 + 4, "hover must adjoin shelf: " .. hpath)
        end
        assert(tip_rim.visible and tip_div.visible and tip_paper.w == tip.w and tip_paper.h == tip.h,
            "Tooltip sticker rim & divider follow the card")
        assert(p("ShopFront/FrontSign").visible, "FrontSign must never be hidden by Tooltip")
        assert(not test_client.shop_ctrl.selection, "hover must NOT mutate selection")
        assert(not p("ShopFront/BtnCtxPrimaryHit").active and not p("ShopFront/BtnCtxActionHit").active,
            "hover alone must leave bottom context bar empty")
        p(hpath):fire("CursorExit")
        assert(not tip.visible, "hover exit with no selection must hide Tooltip for " .. hpath)
    end

    local ant, cricket = shop.pets[1], shop.pets[2]
    shop.pets[1] = {id = "otter", cost = 3, base_cost = 3}
    shop.pets[2] = {id = "duck", cost = 3, base_cost = 3}
    OnEnable()
    tap("OfferFront/Offer1/Hit")
    local dock_x = tip.x
    assert(semantic_text(p("ShopFront/Tooltip/Header")) == "水獭"
        and dock_x - tip.w / 2 > common.COORDS.shop_team_x[1] + common.COORDS.shop_team_hit_w / 2)
    require("tests.support.tooltip-assertions").assert_card_bounds("dock/otter", tip.x, tip.y, tip.w, tip.h, {
        check_toast = true, expect_fixed_width = true,
    })
    p("OfferFront/Offer2/Hit"):fire("CursorEnter")
    assert(semantic_text(p("ShopFront/Tooltip/Header")) == "水獭" and tip.x == dock_x)
    assert(test_client.shop_ctrl.selection.index == 1, "hovering Duck must keep Otter selected")
    p("OfferFront/Offer2/Hit"):fire("CursorExit")
    assert(semantic_text(p("ShopFront/Tooltip/Header")) == "水獭" and tip.x == dock_x)
    tap("OfferFront/Offer1/Hit")
    assert(not tip.visible, "cancelling selection with no hover hides the card")
    -- Replacing a market entry with the same species still invalidates both pointer handles.
    tap("OfferFront/Offer1/Hit")
    p("OfferFront/Offer1/Hit"):fire("CursorEnter")
    shop.pets[1] = {id = "otter", cost = 3, base_cost = 3}
    OnEnable()
    assert(not tip.visible and not test_client.shop_ctrl.selection and not test_client.shop_ctrl.hovered,
        "same-species replacement inherited the old selection or hover")
    test_client:clear_selection()
    shop.pets[1], shop.pets[2] = ant, cricket
    OnEnable()

    -- The operation card stays locked to Cricket while the pointer crosses Fish.
    tap("OfferFront/Offer2/Hit")
    assert(test_client.shop_ctrl.selection and test_client.shop_ctrl.selection.kind == "pet" and test_client.shop_ctrl.selection.index == 2)
    assert(p("ShopFront/Tooltip/Header").text:find("蟋蟀", 1, true))
    assert(p("ShopFront/BtnCtxPrimaryHit").active and semantic_text(p("ShopFront/BtnCtxPrimaryLabel")) == "购买 (3金)")
    assert(p("ShopFront/BtnCtxActionHit").active and semantic_text(p("ShopFront/BtnCtxActionLabel")) == "冻结")
    p("TeamFront/Team1/Hit"):fire("CursorEnter")
    assert(p("ShopFront/Tooltip/Header").text:find("蟋蟀", 1, true), "selection keeps the operation card")
    assert(test_client.shop_ctrl.selection.kind == "pet" and test_client.shop_ctrl.selection.index == 2,
        "hovering Team1 must NOT mutate Offer2 selection")
    -- Freeze while hovering Team1 must act strictly on selection (Offer2) and keep Team1 alive!
    local team_before = #shop.team
    tap("ShopFront/BtnCtxActionHit")
    assert(shop.pets[2].frozen == true and #shop.team == team_before,
        "BtnCtxAction must freeze selected Offer2, never sell hovered Team1")
    assert(not test_client.shop_ctrl.hovered, "executing action clears stale hover")

    -- Keep the team card visible while moving across the shelf and the sale control.
    tap("TeamFront/Team1/Hit")
    assert(p("ShopFront/Tooltip/Header").text:find("鱼", 1, true))
    assert(not p("ShopFront/BtnCtxPrimaryHit").active, "team selection hides BtnCtxPrimary")
    assert(semantic_text(p("ShopFront/BtnCtxActionLabel")):find("出售 %+", 1), "team selection shows Sell")
    p("OfferFront/Offer3/Hit"):fire("CursorEnter")
    assert(p("ShopFront/Tooltip/Header").text:find("鱼", 1, true), "selection keeps the team card")
    p("OfferFront/Offer3/Hit"):fire("CursorExit")
    assert(p("ShopFront/Tooltip/Header").text:find("鱼", 1, true), "hover exit preserves the team card")
    tap("ShopFront/BtnCtxActionHit")
    assert(not shop.team[1] and test_client:view_model().shop.team_size == 4,
        "BtnCtxAction must sell selected Team1 without compacting the board")

    -- Single-target food (apple) bottom bar shows ONLY Freeze (NO BtnCtxPrimary!), and hovering team pets keeps food tooltip pinned (zero flicker)!
    tap("OfferFront/Food1/Hit")
    local food_tip_x, food_tip_y = tip.x, tip.y
    assert(semantic_text(p("ShopFront/Tooltip/Header")) == "苹果" and tip.x == dock_x)
    p("TeamFront/Team2/Hit"):fire("CursorEnter")
    assert(test_client.shop_ctrl.hovered and test_client.shop_ctrl.hovered.kind == "team",
        "food-aim still tracks hovered team slot for targeting reticle")
    assert(semantic_text(p("ShopFront/Tooltip/Header")) == "苹果" and tip.x == food_tip_x and tip.y == food_tip_y,
        "hovering Team2 during food-aim must keep Food1 tooltip pinned without flicker")
    p("TeamFront/Team2/Hit"):fire("CursorExit")
    assert(not p("ShopFront/BtnCtxPrimaryHit").active and not p("ShopFront/BtnCtxPrimaryBg").visible,
        "single-target food MUST NOT show direct Use button")
    assert(p("ShopFront/BtnCtxActionHit").active and p("ShopFront/BtnCtxActionBg").x == dz_x
        and semantic_text(p("ShopFront/BtnCtxActionLabel")) == "冻结", "single-target food centers Freeze")
    local held_food = p("OfferFront/Food2/Hit")
    local release = drag_to(held_food, common.COORDS.shop_food_x[2], common.COORDS.shop_shelf_y, 590, 230, 117)
    assert(tip.visible and semantic_text(tip:GetChild("Header")) == "罐头" and tip.x == dock_x,
        "the held source outranks a previously selected food")
    held_food:fire("CursorEndDrag", release)
    held_food:fire("CursorClick", release)
    assert(not tip.visible and not test_client.shop_ctrl.selection, "food cancellation clears the prior aim")
    tap("OfferFront/Food1/Hit")
    local gold_before_noop = shop.gold
    p("ShopFront/BtnCtxPrimaryHit"):fire("CursorClick")
    assert(shop.gold == gold_before_noop and shop.foods[1] ~= false, "single-target food ignores direct Use click")

    tap("OfferFront/Food2/Hit")
    assert(p("ShopFront/BtnCtxPrimaryHit").active and p("ShopFront/BtnCtxPrimaryBg").x == -116
        and semantic_text(p("ShopFront/BtnCtxPrimaryLabel")) == "使用 (3金)", "auto food shows Use on left")
    assert(p("ShopFront/BtnCtxActionHit").active and p("ShopFront/BtnCtxActionBg").x == 116
        and semantic_text(p("ShopFront/BtnCtxActionLabel")) == "冻结", "auto food shows Freeze on right")
    local gold_before_can = shop.gold
    tap("ShopFront/BtnCtxPrimaryHit")
    assert(shop.gold == gold_before_can - 3 and shop.foods[2] == false, "BtnCtxPrimary executes auto food cleanly")

    -- Petpedia temporarily borrows the card. Returning resumes contextual shop geometry.
    tap("TopHud/BtnCodexHit")
    assert(test_client.screen == "petpedia")
    -- Select Cricket so Petpedia reuses Tooltip at its taller related-preview bounds.
    assert(test_client:select_petpedia_item("cricket", "pet"))
    OnEnable()
    assert(tip.x == 346 and tip.y == -204 and tip.w == 268 and tip.h == 130, "Petpedia borrows Tooltip geometry")
    local fill = p("ShopFront/Tooltip/PreviewBg")
    assert(fill.imageId == common.ICON_ID.parchment_soft and not tip_paper.visible
        and not tip_rim.visible and not tip_div.visible, "Petpedia restores its preview inset and hides TipRim/TipDivider")
    tap("PetpediaFront/BtnCloseHit")
    assert(test_client.screen == "shop")
    assert(not tip.visible, "shop return must keep the card hidden until a target is present")
    tap("OfferFront/Offer3/Hit")
    assert(tip.visible and tip.x == dock_x and tip.y + tip.h / 2 + 3 <= p("TopHud").y - p("TopHud").h / 2,
        "a newly selected rooster after return must dock beside the formation")
    assert(tip_rim.visible and tip_paper.visible and tip_div.visible
        and fill.visible and fill.imageId == common.ICON_ID.rounded_plate_xs)
    assert(tip:GetChild("Header").visible and tip:GetChild("Header").text == "公鸡")
    assert(tip:GetChild("TipCoinVal").visible and tip:GetChild("TipCoinVal").text == "3")
    assert(tip:GetChild("Body").visible and tip:GetChild("Body").text:find("召唤", 1, true))
    assert(p("ShopFront/Tooltip/PreviewName").text == "小鸡")

    -- O1: Return to Lobby preserves session & exact phase (shop -> battle -> settlement); Abandon clears only session; Exit fires AP_StageExit
    tap("TopHud/BtnLobbyHit")
    assert(p("Overlays/ModalTitle").text == "返回大厅")
    tap("Overlays/BtnConfirmHit")
    assert(test_client.screen == "lobby" and test_client:can_continue())
    assert(p("LobbyFront/BtnArenaHit").active and p("LobbyFront/BtnRoomHit").active)
    assert(semantic_text(p("LobbyFront/BtnArenaLabel")) == "单人竞技场")
    assert(test_client:view_model().lobby.active_round == 9)
    -- Starting other mode triggers Abandon confirm; cancelling keeps Arena session intact!
    tap("LobbyFront/BtnRoomHit")
    assert(p("Overlays/ModalTitle").text == "切换模式")
    tap("Overlays/BtnCloseHit")
    assert(test_client:can_continue() and test_client.session.mode == "arena")
    -- Continue resumes exact Shop phase with squad intact
    tap("LobbyFront/BtnArenaHit")
    assert(test_client.screen == "shop" and test_client:view_model().shop.team_size == 4)

    -- Enter Battle -> BattleMenu -> Return to Lobby -> Continue resumes Battle
    assert(test_client:submit_turn())
    OnEnable()
    assert(test_client.screen == "battle")
    tap("TopHud/BtnLobbyHit")
    assert(p("BattleMenu").visible, "BtnLobbyHit opens BattleMenu in battle")
    tap("BattleMenu/BtnBattleLobbyHit")
    tap("Overlays/BtnConfirmHit")
    assert(test_client.screen == "lobby")
    tap("LobbyFront/BtnArenaHit")
    assert(test_client.screen == "battle", "Continue must resume exact Battle phase")

    -- Settle -> Return to Lobby -> Continue resumes Settlement
    assert(test_client:enter_settlement())
    OnEnable()
    assert(test_client.screen == "settlement")
    tap("TopHud/BtnLobbyHit")
    tap("Overlays/BtnConfirmHit")
    assert(test_client.screen == "lobby")
    tap("LobbyFront/BtnArenaHit")
    assert(test_client.screen == "settlement", "Continue must resume exact Settlement phase")

    -- The single-root host exercises the abandon control. The legacy fixture still uses the same client intent.
    assert(test_client:open_abandon())
    assert(test_client:confirm_solo_abandon(test_client.confirm_abandon))
    OnEnable()
    assert(test_client.screen == "lobby" and not test_client:can_continue() and test_client.session == nil)

    -- Exit modal uses real exit qualification & AP_StageExit
    tap("LobbyFront/BtnExitHit")
    assert(p("Overlays").visible and (p("Overlays/ModalTitle").text == "提前退出提示" or p("Overlays/ModalTitle").text == "退出游戏"))
    tap("Overlays/BtnCloseHit")
    assert(#exit_signals == 0, "cancelling Exit must not send AP_StageExit")
    tap("LobbyFront/BtnExitHit")
    tap("Overlays/BtnConfirmHit")
    local sent_exit = false
    for _, sig in ipairs(exit_signals) do if sig.name == "AP_StageExit" then sent_exit = true end end
    assert(sent_exit, "confirming Exit must emit real AP_StageExit signal")

    OnDestroy()
    _G.game.ServerSignal = orig_server_signal
end

-- Native board hit targets preserve explicit sparse positions through preview and commit.
for _, mode in ipairs({"arena", "solo_room"}) do
    root, stage = build_mock_root()
    script.object = root
    client_seed = 7
    OnStart()
    local p = function(path) return stage:FindChild(path) end
    p(mode == "arena" and "LobbyFront/BtnArenaHit" or "LobbyFront/BtnRoomHit"):fire("CursorClick")
    assert(test_client.session.mode == mode)
    if test_client.mode_intro_open then p("Overlays/BtnCloseHit"):fire("CursorClick") end
    local session = test_client.session
    local shop = mode == "arena" and session.run.shop or session.room.seats[session.seat].store
    local function stock(index, id, cost)
        shop.pets[index] = {id = id, cost = cost, base_cost = cost}
        OnEnable()
    end
    for slot = 1, 5 do
        assert(p("TeamFront/Team" .. slot .. "/Hit").active, "empty slot " .. slot .. " is clickable")
    end

    stock(1, "fish", 3)
    local function arrows(expected)
        for i = 1, 5 do
            local icon = p("TeamFront/Team" .. i .. "/PerkIcon")
            local is_arrow = icon.visible and icon.imageId == 100110
            assert(is_arrow == (expected[i] == true), "drop arrow " .. mode .. "/" .. i)
            if is_arrow then assert(icon.sy == -1 and icon.y > 75, "arrow points towards its slot") end
        end
    end
    arrows({})
    local bad_drop, reason = test_client:drop_shop_item("pet", 1, "team", nil)
    assert(not bad_drop and reason == "invalid_position" and shop.gold == 10 and shop.pets[1].id == "fish")
    local offer_hit = p("OfferFront/Offer1/Hit")
    local at_tail = drag_to(offer_hit, offer_x[1], shelf_y, team_x[5], team_y, 101)
    assert(p("UnitBases/TeamPad5").w == 91.5 and p("UnitBases/TeamPad1").w == 89.5,
        "explicit drag to slot 5 must preview that slot and highlight other legal slots")
    assert(p("ShopFront/ToastBar").text == "松手购买上阵")
    arrows({true, true, true, true, true})
    for slot = 1, 5 do
        offer_hit:fire("CursorDrag", ui_ev(team_x[slot], team_y, 101))
        assert(p("UnitBases/TeamPad" .. slot).w == 91.5, "drop preview must follow physical slot " .. slot)
    end
    offer_hit:fire("CursorEndDrag", at_tail)
    offer_hit:fire("CursorClick", at_tail)
    local fish = shop.team[5]
    assert(fish and fish.id == "fish" and not shop.team[1] and not shop.team[4] and shop.gold == 7)

    stock(1, "duck", 3)
    offer_hit:fire("CursorClick")
    local slot4 = p("TeamFront/Team4/Hit")
    arrows({true, true, true, true})
    slot4:fire("CursorClick")
    local duck = shop.team[4]
    assert(duck and duck.id == "duck" and shop.team[5].uid == fish.uid and shop.gold == 4)
    assert(not shop.team[1] and not shop.team[3])

    local move = drag_to(slot4, team_x[4], team_y, team_x[2], team_y, 102)
    assert(p("UnitBases/TeamPad2").w == 91.5)
    arrows({true, true, true})
    slot4:fire("CursorEndDrag", move)
    slot4:fire("CursorClick", move)
    assert(shop.team[2].uid == duck.uid and not shop.team[4] and shop.team[5].uid == fish.uid)
    local feedback = test_client.shop_ctrl.last_feedback
    assert(test_client:drop_shop_item("team", 2, "team", 2, {prefer_merge = true}))
    assert(test_client.shop_ctrl.last_feedback == feedback and shop.gold == 4)

    stock(1, "ant", 0)
    assert(test_client:view_model().shop.pets[1].quick_target == 1)
    offer_hit:fire("CursorClick")
    slot4:fire("CursorClick")
    assert(shop.team[4].id == "ant" and not shop.team[1])
    local ant = shop.team[4]
    local at_duck = drag_to(slot4, team_x[4], team_y, team_x[2], team_y, 104)
    assert(p("ShopFront/ToastBar").text == "松手交换站位")
    slot4:fire("CursorEndDrag", at_duck)
    slot4:fire("CursorClick", at_duck)
    assert(shop.team[2].uid == ant.uid and shop.team[4].uid == duck.uid and shop.team[5].uid == fish.uid)
    stock(1, "beaver", 0)
    offer_hit:fire("CursorClick")
    p("ShopFront/BtnCtxPrimaryHit"):fire("CursorClick")
    assert(shop.team[1].id == "beaver")
    stock(1, "beaver", 0)
    offer_hit:fire("CursorClick")
    p("TeamFront/Team3/Hit"):fire("CursorClick")
    assert(shop.team[3].id == "beaver" and test_client:view_model().shop.team_size == 5)

    shop:add_xp(shop.team[5], 5)
    stock(1, "fish", 3)
    local onto_lv3 = drag_to(offer_hit, offer_x[1], shelf_y, team_x[5], team_y, 103)
    assert(p("ShopFront/ToastBar").text == "松手合并（满级）")
    arrows({})
    offer_hit:fire("CursorEndDrag", onto_lv3)
    assert(shop.gold == 1 and shop.team[5].uid == fish.uid and shop.team[5].level == 3)
    stock(2, "fish", 0)
    p("OfferFront/Offer2/Hit"):fire("CursorClick")
    assert(test_client:view_model().shop.pets[2].quick_target == 5)
    p("ShopFront/BtnCtxPrimaryHit"):fire("CursorClick")
    assert(shop.gold == 1 and test_client:view_model().shop.team_size == 5 and shop.team[5].uid == fish.uid)
    OnDestroy()
end

-- A battle roster detail keeps both its summon preview and equipped perk without shop controls.
do
    local _, detail_stage = build_mock_root()
    local ui_shop = require("turtle_ui_shop")
    local tip = detail_stage:FindChild("ShopFront/Tooltip")
    local rooster = {uid = 17, id = "rooster", level = 3, xp = 5, attack = 50, health = 50, perk = "melon"}
    ui_shop.render_battle_tooltip(detail_stage, nil, rooster, 518, nil, {rooster})
    assert(tip.visible and tip.x + tip.w / 2 <= 616 and tip.y + tip.h / 2 <= 252)
    assert(tip:GetChild("Header").visible and tip:GetChild("Header").text == "公鸡")
    local detail = tip:GetChild("Body")
    assert(detail.visible and detail.text:find("召唤", 1, true) and not detail.text:find("<", 1, true))
    assert(tip.h > common.COORDS.shop_tooltip.h and detail.text:find("装备：", 1, true))
    assert(tip:GetChild("TipTierVal").text:find("Lv3", 1, true) and tip:GetChild("PreviewName").text:find("小鸡", 1, true))
    assert(not tip:GetChild("TipCoinVal").visible and not tip:GetChild("TipCoinIcon").visible)
    ui_shop.render_battle_tooltip(detail_stage, nil)
    assert(not tip.visible and not tip:GetChild("PreviewName").visible)
end
print("CP2-A O1/O2 home, navigation, hover vs selection, contextual tooltip & context bar tests passed (" .. _VERSION .. ")")
