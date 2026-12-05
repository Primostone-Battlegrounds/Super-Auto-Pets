package.path = "./src/?.lua;./platform/?.lua;" .. package.path

-- Wave 2 (TASK-65) comprehensive regression suite:
--   R5: Steam-faithful food targeting aim (+0 widgets via idle BattleFront pool),
--       anchored food portrait, 5 reticles (100203) + 10 Bezier dots (100002, never .imageType),
--       white -> black lock-on, auto-target food isolation + Food2 vertical drop fix,
--       0px pickup jump, full teardown, and BattleFront 15-node lazy restore.
--   R6: Battle EventText de-logging (nil for routine combat, preserved for coach step 3)
--       & SceneBg/HillFarL shake overscan.
--   R8: Steam-faithful scrim alignment (TeamNamePicker un-scrimmed, no double-scrim over
--       Settlement/Petpedia), ScrimHit dismiss vs consume semantics, and full TeamNamePicker
--       -> Settings geometry restoration.

_G.Enum = {
    ImageSource = { StaticReference = "StaticReference" },
    ImageType = { Stretch = "Stretch", Basic = "Basic" },
    CursorEventType = {
        CursorClick = "CursorClick",
        CursorDown = "CursorDown",
        CursorEnter = "CursorEnter",
        CursorExit = "CursorExit",
        CursorBeginDrag = "CursorBeginDrag",
        CursorDrag = "CursorDrag",
        CursorEndDrag = "CursorEndDrag",
    },
}
_G.Color = function(r, g, b, a)
    return (((a or 255) & 0xff) << 24) | ((r & 0xff) << 16) | ((g & 0xff) << 8) | (b & 0xff)
end

local common = require("turtle_ui_common")
local ui_battle = require("turtle_ui_battle")
local ui_overlays = require("turtle_ui_overlays")

local function eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "mismatch", tostring(expected), tostring(actual)), 2)
    end
end

local illegal_image_type_writes = {}

local function make_node(name, x, y, w, h, children)
    local raw = {
        name = name, alive = true, active = true, visible = true,
        x = x or 0, y = y or 0, w = w or 100, h = h or 40,
        sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0,
        text = "", imageId = nil, imageColor = nil, bgColor = nil, fontColor = nil,
        children = {}, order = {}, listeners = {},
    }
    for _, ch in ipairs(children or {}) do
        raw.children[ch.name] = ch
        raw.order[#raw.order + 1] = ch
    end
    function raw:GetChild(k)
        local c = raw.children[k]
        if not c then error("missing child " .. raw.name .. "/" .. tostring(k), 2) end
        return c
    end
    function raw:FindChild(path)
        local cur = raw
        for part in string.gmatch(path, "[^/]+") do
            cur = cur.children[part]
            if not cur then return nil end
        end
        return cur
    end
    function raw:SetActive(v) raw.active = v == true end
    function raw:SetVisible(v) raw.visible = v == true end
    function raw:SetAnchoredPosition(nx, ny) raw.x, raw.y = nx, ny end
    function raw:SetSizeDelta(nw, nh) raw.w, raw.h = nw, nh end
    function raw:SetLocalScale(sx, sy, sz) raw.sx, raw.sy, raw.sz = sx, sy, sz or 1 end
    function raw:GetLocalScale() return raw.sx, raw.sy, raw.sz end
    function raw:SetLocalRotation(rx, ry, rz) raw.rx, raw.ry, raw.rz = rx or 0, ry or 0, rz or 0 end
    function raw:SetImage(_, id) raw.imageId = id end
    function raw:SetAsLastSibling() end
    function raw:AddCursorEventListener(ev, fn)
        raw.listeners[ev] = raw.listeners[ev] or {}
        raw.listeners[ev][#raw.listeners[ev] + 1] = fn
    end
    function raw:RemoveCursorEventListener(ev, fn)
        local list = raw.listeners[ev]
        if not list then return end
        for i = #list, 1, -1 do
            if list[i] == fn then table.remove(list, i) end
        end
    end
    function raw:fire(ev, payload)
        local list = raw.listeners[ev]
        if not list then return end
        local snap = {}
        for i = 1, #list do snap[i] = list[i] end
        for i = 1, #snap do snap[i](payload) end
    end
    return setmetatable({}, {
        __index = raw,
        __newindex = function(_, k, v)
            if k == "imageType" and raw.imageId and raw.imageId >= 100002 and raw.imageId <= 100006 then
                illegal_image_type_writes[#illegal_image_type_writes + 1] = {name = raw.name, imageId = raw.imageId}
            end
            raw[k] = v
        end,
    })
end

local function make_btn(prefix)
    return {
        make_node(prefix .. "Bg"),
        make_node(prefix .. "Icon"),
        make_node(prefix .. "Label"),
        make_node(prefix .. "Hit"),
    }
end

local function add_all(dst, items)
    for i = 1, #items do dst[#dst + 1] = items[i] end
end

local function build_full_mock_root()
    local slots = {}
    for i = 1, #common.SLOT_CAPS do
        local ch = {}
        for l = 1, common.SLOT_CAPS[i] do ch[#ch + 1] = make_node("Layer" .. l) end
        if i <= 4 then ch[#ch + 1] = make_node("FlashOverlay") end
        slots[#slots + 1] = make_node("Slot" .. i, 0, 0, 108, 108, ch)
    end
    local bases = {}
    for i = 1, 5 do
        bases[#bases + 1] = make_node("TeamPad" .. i)
        bases[#bases + 1] = make_node("OfferFrame" .. i)
    end
    bases[#bases + 1] = make_node("FoodFrame1")
    bases[#bases + 1] = make_node("FoodFrame2")
    bases[#bases + 1] = make_node("RewardFrame")

    local team_cards, offer_cards = {}, {}
    for i = 1, 5 do
        team_cards[#team_cards + 1] = make_node("Team" .. i, 0, 0, 132, 180, {
            make_node("LvPill"), make_node("PerkIcon"),
            make_node("AtkFace"), make_node("AtkVal"),
            make_node("HpFace"), make_node("HpVal"), make_node("Hit"),
        })
        offer_cards[#offer_cards + 1] = make_node("Offer" .. i, 0, 0, 136, 180, {
            make_node("TopLeft"), make_node("TopRight"), make_node("CoinIcon"), make_node("FreezeIcon"),
            make_node("AtkFace"), make_node("AtkVal"), make_node("HpFace"), make_node("HpVal"), make_node("Hit"),
        })
    end
    for i = 1, 2 do
        offer_cards[#offer_cards + 1] = make_node("Food" .. i, 0, 0, 136, 180, {
            make_node("FreezeIcon"), make_node("TopRight"), make_node("CoinIcon"), make_node("Hit"),
        })
    end
    offer_cards[#offer_cards + 1] = make_node("Reward1", 0, 0, 138, 180, {
        make_node("TopTag"), make_node("CoinIcon"),
        make_node("AtkFace"), make_node("AtkVal"), make_node("HpFace"), make_node("HpVal"), make_node("Hit"),
    })

    local preview_layers = {}
    for i = 1, 44 do preview_layers[#preview_layers + 1] = make_node("Layer" .. i) end
    local sf_ch = {
        make_node("FrontSign"), make_node("BtnRerollCoin"), make_node("BtnSellCoin"),
        make_node("ToastBg"), make_node("ToastBar"),
        make_node("Tooltip", 0, 0, 388, 128, {
            make_node("Paper"), make_node("Header"), make_node("TipTierVal"),
            make_node("TipCoinIcon"), make_node("TipCoinVal"), make_node("Body"),
            make_node("PreviewBg"), make_node("PreviewPortrait", 0, 0, 76, 76, preview_layers),
            make_node("PreviewPerkIcon"), make_node("PreviewAtkFace"), make_node("PreviewAtkVal"),
            make_node("PreviewHpFace"), make_node("PreviewHpVal"),
            make_node("PreviewName"), make_node("PreviewDesc"),
        }),
    }
    for _, p in ipairs({"BtnReroll", "BtnCtxPrimary", "BtnCtxAction", "BtnCoachSkip", "BtnBattle", "BtnFoodNext"}) do
        add_all(sf_ch, make_btn(p))
    end

    local hud_ch = {
        make_node("GoldBg"), make_node("GoldIcon"), make_node("GoldVal"),
        make_node("LivesBg"), make_node("WinsBg"), make_node("WinsIcon"), make_node("WinsVal"),
        make_node("RoundBg"), make_node("RoundIcon"), make_node("RoundVal"),
        make_node("BtnStandingsAliveIcon"), make_node("BtnStandingsRankIcon"),
    }
    for _, p in ipairs({"BtnStandings", "BtnCodex", "BtnSettings", "BtnLobby"}) do
        add_all(hud_ch, make_btn(p))
    end

    local lobby_ch = {make_node("TitleText"), make_node("Subtitle"), make_node("LobbyTip")}
    for _, p in ipairs({"BtnRoom", "BtnArena", "BtnDuel", "BtnContinue", "BtnAbandon", "BtnCodex", "BtnGuide", "BtnSettings", "BtnExit"}) do
        add_all(lobby_ch, make_btn(p))
    end

    local sb_ch = {}
    for _, p in ipairs({"ToggleSound", "ToggleShake", "ToggleFlash", "ToggleSpeed", "ToggleTips", "ToggleExtra"}) do
        add_all(sb_ch, make_btn(p))
    end
    local ov_ch = {
        make_node("Scrim", 0, 0, 1280, 720),
        make_node("ScrimHit", 0, 0, 1280, 720),
        make_node("ModalPaper", 0, 0, 760, 444),
        make_node("ModalHeaderBg", 0, 182, 500, 62),
        make_node("ModalTitle"),
        make_node("NamePreviewBg", 0, 116, 444, 48),
        make_node("NamePreviewText", 0, 116, 432, 46),
        make_node("SettingsBody", 0, 10, 520, 286, sb_ch),
        make_node("GuideBody"),
    }
    for i = 1, 7 do ov_ch[#ov_ch + 1] = make_node("OverlayPlate" .. i) end
    add_all(ov_ch, make_btn("BtnCycleCombo"))
    add_all(ov_ch, make_btn("BtnClose"))
    add_all(ov_ch, make_btn("BtnConfirm"))
    add_all(ov_ch, make_btn("NameCommit"))

    local bf_ch = {
        make_node("EventText"), make_node("PlayerTag"), make_node("EnemyTag"),
        make_node("EnemyHeartIcon"), make_node("EnemyWinIcon"), make_node("EnemyRoundIcon"),
        make_node("EnemyHeartVal"),
        make_node("SkillGlow1"), make_node("SkillGlow2"),
        make_node("ImpactOuter"), make_node("ImpactInner"),
        make_node("ProjTrail"), make_node("ProjCore"),
        make_node("Dust1"), make_node("Dust2"),
        make_node("Pop1"), make_node("Pop2"), make_node("Pop3"), make_node("Pop4"),
    }
    for _, p in ipairs({"BtnPrev", "BtnPause", "BtnNext", "BtnSpeed", "BtnSkip"}) do
        add_all(bf_ch, make_btn(p))
    end

    local settle_front = {make_node("ModeBadge"), make_node("ResultTitle"), make_node("WinIcon"), make_node("RoundIcon")}
    for _, p in ipairs({"BtnReplay", "BtnNextRound", "BtnToLobby"}) do add_all(settle_front, make_btn(p)) end

    local codex_base = {make_node("BookPaper"), make_node("DetailStage")}
    local codex_front = {
        make_node("Heading"), make_node("DetailHeader"), make_node("DetailTierVal"),
        make_node("DetailCoinIcon"), make_node("DetailCoinVal"),
        make_node("DetailStats"), make_node("DetailSkills"), make_node("PageInfo"),
    }
    for _, p in ipairs({"BtnClose", "TabPets", "TabRare", "TabTokens", "TabFoods", "TabPerks", "BtnTierFilter", "BtnPrevPage", "BtnNextPage"}) do
        add_all(codex_front, make_btn(p))
    end
    for i = 1, 6 do
        codex_base[#codex_base + 1] = make_node("Card" .. i)
        codex_front[#codex_front + 1] = make_node("CardLabel" .. i)
        codex_front[#codex_front + 1] = make_node("CardHit" .. i)
    end

    local standings_ch = {}
    for i = 1, 8 do
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Text")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Heart")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Trophy")
        standings_ch[#standings_ch + 1] = make_node("Row" .. i .. "Life")
    end

    local stage = make_node("Stage", 0, 0, 1280, 720, {
        make_node("SceneBg", 0, 0, 1280, 720, {
            make_node("HillFarL", 0, 118, 1280, 184),
            make_node("MeadowBase", 0, -108, 1280, 504),
            make_node("BattleRightBg", 320, 0, 640, 720, {
                make_node("MesaSkyTop"), make_node("BiomeSkyGrad"),
                make_node("BiomePeakL"), make_node("BiomePeakR"),
                make_node("MesaHillNear"), make_node("MesaGround"),
                make_node("BiomePropA"), make_node("BiomeSeam"),
            }),
            make_node("WoodShelfBg"),
            make_node("ShopGrassFringeL"), make_node("ShopGrassFringeR"),
            make_node("FenceProp"), make_node("FgFlower"), make_node("FgFlowerR"),
        }),
        make_node("ModalScrim", 0, 0, 1280, 720),
        make_node("SettlementBase", 0, 0, 1280, 720, {make_node("CardPaper"), make_node("Showcase")}),
        make_node("PetpediaBase", 0, 0, 1280, 720, codex_base),
        make_node("UnitBases", 0, 0, 1280, 720, bases),
        make_node("PortraitPool", 0, 0, 1280, 720, slots),
        make_node("TopHud", 0, 322, 1280, 56, hud_ch),
        make_node("LobbyFront", 0, 0, 1280, 720, lobby_ch),
        make_node("TeamFront", 0, 0, 1280, 720, team_cards),
        make_node("OfferFront", 0, 0, 1280, 720, offer_cards),
        make_node("ShopFront", 0, 0, 1280, 720, sf_ch),
        make_node("BattleFront", 0, 0, 1280, 720, bf_ch),
        make_node("SettlementFront", 0, 0, 1280, 720, settle_front),
        make_node("PetpediaFront", 0, 0, 1280, 720, codex_front),
        make_node("WinVal"), make_node("Heart1"), make_node("Heart2"),
        make_node("Heart3"), make_node("Heart4"), make_node("Heart5"), make_node("Summary"),
        make_node("Overlays", 0, 0, 1280, 720, ov_ch),
        make_node("StandingsTable", 0, -118, 720, 152, standings_ch),
    })
    stage:SetLocalScale(1.25, 1.25, 1)
    return make_node("AutoPetsTurtleV3", 0, 0, 1600, 900, {stage}), stage
end

local function ui_ev(sx, sy, tid)
    return {
        touchId = tid,
        GetUIPos = function() return 800 + sx * 1.25, 450 + sy * 1.25 end,
    }
end

local function mount_turtle_ui()
    local root, stage = build_full_mock_root()
    local client_state = require("turtle_client_state")
    local wrapped_client
    local orig_new = client_state.new
    package.loaded["turtle_client_pkg"] = {
        friend_duel = false,
        ui_common = common,
        ui_shop = require("turtle_ui_shop"),
        ui_battle = ui_battle,
        ui_overlays = ui_overlays,
        create_client = function(opts)
            local c = orig_new(opts)
            local wrap = { raw = c }
            for k, v in pairs(client_state) do
                if type(v) == "function" and k ~= "new" then
                    wrap[k] = function(...) return v(c, ...) end
                end
            end
            wrapped_client = wrap
            return wrap
        end,
    }
    _G.game = {
        GetUICanvasSize = function() return 1600, 900 end,
        PlayAudio2D = function() return 1 end,
        StopAudio = function() end,
        IsAudioAlive = function() return false end,
    }
    _G.script = {
        object = root,
        EnableUpdate = function() end,
        GetParam = function(_, k) return k == "seed" and 7 or nil end,
    }
    assert(loadfile("platform/turtle_ui.lua"))()
    OnStart()
    return stage, wrapped_client
end

local function click(stage, path, ev)
    assert(stage:FindChild(path), "missing node: " .. path):fire("CursorClick", ev)
end

-- =========================================================================
-- 1. R5: Targeted Food Aim (Select -> Open Drag -> Lock-On -> Teardown -> Battle Restore)
-- =========================================================================
do
    local stage, app = mount_turtle_ui()
    local bf = stage:GetChild("BattleFront")
    local function node(p) return assert(stage:FindChild(p), "missing " .. p) end

    -- Enter Arena & buy 2 pets onto Team1, Team2
    click(stage, "LobbyFront/BtnArenaHit")
    click(stage, "OfferFront/Offer1/Hit")
    click(stage, "TeamFront/Team1/Hit")
    click(stage, "OfferFront/Offer2/Hit")
    click(stage, "TeamFront/Team2/Hit")

    -- Force known foods: Food1 = apple (targeted single-pet, cost 3), Food2 = salad_bowl (auto_target, cost 3)
    local shop = app.raw.session.run.shop
    shop.gold = 10
    shop.foods[1] = {id = "apple", cost = 3, base_cost = 3, frozen = false}
    shop.foods[2] = {id = "salad_bowl", cost = 3, base_cost = 3, frozen = false}
    -- Refresh via click on empty slot 5 (no-op select) then select Food1
    click(stage, "OfferFront/Food1/Hit")

    -- Selected targeted food -> white reticles on Team1 & Team2, 0 dots, BattleFront chrome inactive!
    eq(bf.visible, true, "BattleFront visible in shop_aim")
    eq(bf.active, true, "BattleFront active in shop_aim")
    eq(common.is_battle_front_aim_dirty(stage), true, "BattleFront aim dirty flag set")
    for _, name in ipairs({"BtnPrevHit", "BtnPauseHit", "BtnNextHit", "BtnSkipHit", "BtnSpeedHit", "EventText", "PlayerTag", "EnemyTag", "EnemyHeartVal", "Pop1", "Pop2", "Pop3", "Pop4"}) do
        local ch = bf:GetChild(name)
        eq(ch.visible, false, name .. " hidden during shop_aim")
        eq(ch.active, false, name .. " inactive during shop_aim")
    end
    for i = 1, 2 do
        local r = bf:GetChild(common.AIM_RETICLE_NAMES[i])
        eq(r.visible, true, "reticle " .. i .. " visible on occupied ally")
        eq(r.imageId, common.ICON_ID.reticle, "reticle " .. i .. " uses 100203")
        eq(r.x, common.COORDS.shop_team_x[i], "reticle " .. i .. " x")
        eq(r.y, common.COORDS.shop_team_y + 8, "reticle " .. i .. " y")
        eq(r.imageColor, common.hex("#FFFFFF", 215), "selected reticle is white")
        eq(r.sx, 1, "selected reticle scale 1")
    end
    for i = 3, 5 do
        eq(bf:GetChild(common.AIM_RETICLE_NAMES[i]).visible, false, "empty slot reticle " .. i .. " hidden")
    end
    for k = 1, 10 do
        eq(bf:GetChild(common.AIM_DOT_NAMES[k]).visible, false, "arc dot " .. k .. " hidden when only selected")
    end
    -- Single-target food bottom context bar shows ONLY Freeze (BtnCtxPrimary hidden!)
    eq(node("ShopFront/BtnCtxPrimaryBg").visible, false, "single-target food hides BtnCtxPrimary")
    eq(node("ShopFront/BtnCtxPrimaryHit").active, false, "single-target food deactivates BtnCtxPrimaryHit")
    eq(node("ShopFront/BtnCtxActionBg").visible, true, "single-target food shows centered Freeze")
    eq(node("ShopFront/BtnCtxActionLabel").text, "冻结", "single-target food shows 冻结")

    -- Hovering valid ally Team1 while single-target food is selected locks reticle 1 to dark 1.14x without mutating selection!
    node("TeamFront/Team1/Hit"):fire("CursorEnter")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).imageColor, common.hex("#1E1814", 255), "hover-aim darkens reticle 1")
    assert(math.abs(bf:GetChild(common.AIM_RETICLE_NAMES[1]).sx - 1.14) < 1e-4, "hover-aim scales reticle 1 to 1.14x")
    eq(app.raw.shop_ctrl.selection.kind, "food", "hovering ally keeps food selected")
    node("TeamFront/Team1/Hit"):fire("CursorExit")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).imageColor, common.hex("#FFFFFF", 215), "hover-aim exit restores white reticle 1")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).sx, 1, "hover-aim exit restores 1.0x scale")

    -- Mid-drag targeted food in open space: food portrait stays anchored on pad, Tooltip hides immediately, 10 WHITE parabolic dots
    local f1_hit = node("OfferFront/Food1/Hit")
    local f1_x, f1_y = common.COORDS.shop_food_x[1], common.COORDS.shop_shelf_y + 10
    local pool_root = stage:GetChild("PortraitPool")
    local function find_food1_slot()
        for i = 1, #common.SLOT_CAPS do
            local sl = pool_root:GetChild("Slot" .. i)
            if sl.visible and math.abs(sl.x - f1_x) < 2 and math.abs(sl.y - f1_y) < 2 then return sl end
        end
    end
    local f1_slot_before = assert(find_food1_slot(), "Food1 portrait must rest at (shop_food_x[1], shop_shelf_y+10)")

    f1_hit:fire("CursorDown", ui_ev(f1_x, f1_y, 1))
    f1_hit:fire("CursorBeginDrag", ui_ev(f1_x, f1_y, 1))
    eq(node("ShopFront/Tooltip").visible, false, "drag start immediately hides fixed Tooltip")
    f1_hit:fire("CursorDrag", ui_ev(160, -80, 1))
    eq(f1_slot_before.x, f1_x, "Food1 portrait stays anchored X on pad during drag")
    eq(f1_slot_before.y, f1_y, "Food1 portrait stays anchored Y on pad during drag")
    local apex_y = -math.huge
    for k = 1, 10 do
        local d = bf:GetChild(common.AIM_DOT_NAMES[k])
        eq(d.visible, true, "open-drag dot " .. k .. " visible")
        eq(d.imageId, common.ICON_ID.circle, "dot " .. k .. " uses 100002")
        eq(d.imageColor, common.hex("#FFFFFF", 235), "open-drag dot " .. k .. " is white")
        assert(d.w >= 12 and d.w <= 15.1, "dot width in 12..15")
        if d.y > apex_y then apex_y = d.y end
    end
    assert(apex_y > -60, "parabolic dot arc must arch upward above endpoint")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).imageColor, common.hex("#FFFFFF", 215), "reticle 1 stays white in open drag")

    -- Hover over EMPTY Team3 -> NOT locked on (stays white)
    f1_hit:fire("CursorDrag", ui_ev(common.COORDS.shop_team_x[3], common.COORDS.shop_team_y, 1))
    eq(bf:GetChild(common.AIM_DOT_NAMES[1]).imageColor, common.hex("#FFFFFF", 235), "empty slot hover stays white")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[3]).visible, false, "empty slot 3 has no reticle")

    -- Hover over VALID ally Team1 -> LOCK-ON! All 10 dots & reticle 1 turn solid dark (#1E1814), reticle 1 scales 1.14x
    f1_hit:fire("CursorDrag", ui_ev(common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, 1))
    local dark = common.hex("#1E1814", 255)
    for k = 1, 10 do
        local d = bf:GetChild(common.AIM_DOT_NAMES[k])
        eq(d.visible, true, "locked dot " .. k .. " visible")
        eq(d.imageColor, dark, "locked dot " .. k .. " turns solid dark #1E1814")
    end
    local r1 = bf:GetChild(common.AIM_RETICLE_NAMES[1])
    local r2 = bf:GetChild(common.AIM_RETICLE_NAMES[2])
    eq(r1.imageColor, dark, "locked reticle 1 turns solid dark #1E1814")
    assert(math.abs(r1.sx - 1.14) < 1e-4, "locked reticle 1 scales to 1.14x")
    eq(r2.imageColor, common.hex("#FFFFFF", 170), "non-locked reticle 2 stays subtle white")
    eq(r2.sx, 1, "non-locked reticle 2 stays 1.0x")

    -- Cancel drag in open space -> 0 lingering dots or reticles
    f1_hit:fire("CursorEndDrag", ui_ev(0, -240, 1))
    f1_hit:fire("CursorClick", ui_ev(0, -240, 1))
    eq(bf.visible, false, "BattleFront hidden after drag cancel")
    eq(bf.active, false, "BattleFront inactive after drag cancel")
    for i = 1, 5 do eq(bf:GetChild(common.AIM_RETICLE_NAMES[i]).visible, false, "reticle cleared on cancel") end
    for k = 1, 10 do eq(bf:GetChild(common.AIM_DOT_NAMES[k]).visible, false, "dot cleared on cancel") end

    -- Unaffordable food -> 0 reticles on select & 0 dots on drag
    shop.gold = 1
    click(stage, "OfferFront/Food1/Hit")
    eq(bf.visible, false, "unaffordable food select must not show reticles")
    f1_hit:fire("CursorDown", ui_ev(f1_x, f1_y, 2))
    f1_hit:fire("CursorBeginDrag", ui_ev(f1_x, f1_y, 2))
    f1_hit:fire("CursorDrag", ui_ev(common.COORDS.shop_team_x[1], common.COORDS.shop_team_y, 2))
    eq(bf.visible, false, "unaffordable food drag must not show aim arc")
    local dz = common.COORDS.shop_drop_zone
    f1_hit:fire("CursorEndDrag", ui_ev(dz.x, dz.y, 2)) -- drag to freeze still works!
    f1_hit:fire("CursorClick", ui_ev(dz.x, dz.y, 2))
    eq(shop.foods[1].frozen, true, "unaffordable food can still be frozen by drag")
    eq(bf.visible, false, "freeze teardown keeps BattleFront off")

    -- Restore gold, unfreeze Food1, verify auto-target Food2 (salad_bowl/sushi/pizza/canned_food) NEVER shows aim,
    -- shows direct Use (BtnCtxPrimary) + Freeze, & Food2 vertical drop hits board!
    shop.gold = 20
    shop.foods[1].frozen = false
    for idx_a, auto_id in ipairs({"salad_bowl", "sushi", "pizza", "canned_food"}) do
        shop.foods[2] = {id = auto_id, cost = 3, base_cost = 3, frozen = false}
        click(stage, "OfferFront/Food2/Hit")
        eq(bf.visible, false, auto_id .. " select must NEVER show single-pet reticles")
        eq(node("ShopFront/BtnCtxPrimaryBg").visible, true, auto_id .. " must show direct Use button")
        eq(node("ShopFront/BtnCtxPrimaryHit").active, true, auto_id .. " must activate BtnCtxPrimaryHit")
        eq(node("ShopFront/BtnCtxActionBg").visible, true, auto_id .. " must show Freeze alongside Use")
        local f2_hit = node("OfferFront/Food2/Hit")
        local f2_x, f2_y = common.COORDS.shop_food_x[2], common.COORDS.shop_shelf_y + 10
        local gold_before = shop.gold
        local tid = 10 + idx_a
        f2_hit:fire("CursorDown", ui_ev(f2_x, f2_y, tid))
        f2_hit:fire("CursorBeginDrag", ui_ev(f2_x, f2_y, tid))
        -- Drag straight upward at Food2 x (old dead zone was lx > 260!)
        f2_hit:fire("CursorDrag", ui_ev(f2_x, common.COORDS.shop_team_y, tid))
        eq(bf.visible, false, auto_id .. " drag must NEVER show single-pet aim arc")
        eq(node("ShopFront/ToastBar").text, "松手使用", auto_id .. " Food2 straight-up drag must resolve board drop")
        f2_hit:fire("CursorEndDrag", ui_ev(f2_x, common.COORDS.shop_team_y, tid))
        f2_hit:fire("CursorClick", ui_ev(f2_x, common.COORDS.shop_team_y, tid))
        eq(shop.gold, gold_before - 3, auto_id .. " Food2 straight-up drop must buy/apply cleanly")
    end

    -- Overlay open tears down active food aim
    click(stage, "OfferFront/Food1/Hit")
    eq(bf.visible, true, "Food1 re-selected shows reticles")
    click(stage, "TopHud/BtnSettingsHit")
    eq(bf.visible, false, "opening Settings overlay tears down food aim reticles")
    click(stage, "Overlays/BtnCloseHit")
    eq(bf.visible, true, "closing Settings restores reticles while Food1 remains selected")

    -- Submit battle -> TeamNamePicker (scrimmed per teamname.png) -> confirm -> Battle restores ALL 15 BattleFront sprites & hits!
    click(stage, "ShopFront/BtnBattleHit")
    eq(node("Overlays").visible, true, "TeamNamePicker opens on first battle")
    eq(bf.visible, false, "TeamNamePicker tears down food aim reticles")
    eq(node("Overlays/Scrim").visible, true, "Baton 2 TeamNamePicker shows Overlays/Scrim per teamname.png")
    eq(node("Overlays/ScrimHit").active, true, "R8: TeamNamePicker keeps ScrimHit active to block underlying shop clicks")
    -- Clicking ScrimHit outside ModalPaper does NOT dismiss TeamNamePicker
    click(stage, "Overlays/ScrimHit", ui_ev(-540, 0))
    eq(node("Overlays").visible, true, "R8: ScrimHit must NOT dismiss mandatory TeamNamePicker")

    click(stage, "Overlays/SettingsBody/ToggleSoundHit")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
    click(stage, "Overlays/NameCommitHit")

    -- Now in Battle! Verify lazy restore restored ALL 15 BattleFront nodes + playback controls + MeadowBase overscan!
    eq(app.raw.screen, "battle", "entered battle after team naming")
    eq(common.is_battle_front_aim_dirty(stage), false, "Battle render clears battle_front_aim_dirty")
    eq(bf.visible, true, "BattleFront visible in battle")
    local expected_ids = {
        SkillGlow1 = 106056, SkillGlow2 = 106056, ImpactOuter = 100005, ImpactInner = 100004,
        ProjTrail = 106091, ProjCore = 100002, Dust1 = 100002, Dust2 = 100002,
        EnemyHeartIcon = 103102, EnemyWinIcon = 105115, EnemyRoundIcon = 103139,
        BtnPrevIcon = 100104, BtnPauseIcon = 101019, BtnNextIcon = 100103, BtnSkipIcon = 101045,
    }
    for name, eid in pairs(expected_ids) do
        local ch = bf:GetChild(name)
        eq(ch.imageId, eid, "Battle restore imageId for " .. name)
        eq(ch.active, true, "Battle restore active for " .. name)
    end
    for _, name in ipairs({"BtnPrevHit", "BtnPauseHit", "BtnNextHit", "BtnSpeedHit", "BtnSkipHit", "BtnPrevIcon", "BtnPauseIcon", "BtnNextIcon", "BtnSkipIcon"}) do
        eq(bf:GetChild(name).active, true, "Battle chrome active: " .. name)
        eq(bf:GetChild(name).visible, true, "Battle chrome visible: " .. name)
    end
    assert(node("SceneBg/MeadowBase").w >= 1316, "R6: SceneBg/MeadowBase must have shake overscan width >= 1316")
    eq(stage.x, 0, "Baton 2 zero-HUD-shake: Stage.x stays 0 during battle")
    eq(stage.y, 0, "Baton 2 zero-HUD-shake: Stage.y stays 0 during battle")

    -- R6: Battle EventText stays hidden for routine combat when coach is off, shown when coach step 3 is active
    app.raw.settings.beginner_tips = false
    app.raw.coach_completed = true
    OnUpdate(0.016)
    eq(bf:GetChild("EventText").visible, false, "R6: non-coach battle EventText must stay hidden")
    eq(bf:GetChild("EventText").text, "", "R6: non-coach battle EventText must stay empty")

    -- Skip to Settlement -> verify R8 no double-scrim when ConfirmLobby opens over Settlement!
    click(stage, "BattleFront/BtnSkipHit")
    eq(app.raw.screen, "settlement", "skipped to settlement")
    eq(node("ModalScrim").visible, true, "R8: Settlement shows Stage/ModalScrim")
    click(stage, "SettlementFront/BtnToLobbyHit")
    eq(node("Overlays").visible, true, "ConfirmLobby opened over Settlement")
    eq(node("Overlays/Scrim").visible, true, "R8: ConfirmLobby shows Overlays/Scrim")
    eq(node("ModalScrim").visible, false, "R8: Stage/ModalScrim hidden when Overlays is open (no double-scrim!)")
    -- ScrimHit outside ModalPaper does NOT dismiss ConfirmLobby
    click(stage, "Overlays/ScrimHit", ui_ev(-540, 0))
    eq(node("Overlays").visible, true, "R8: ScrimHit must NOT dismiss destructive ConfirmLobby")
    click(stage, "Overlays/BtnCloseHit")
    eq(node("Overlays").visible, false, "BtnClose dismisses ConfirmLobby")
    eq(node("ModalScrim").visible, true, "R8: Stage/ModalScrim cleanly restored after ConfirmLobby closes")

    -- Advance to Round 2 -> verify TeamNamePicker -> 2-layer Settings geometry restoration + ScrimHit dismisses Settings!
    click(stage, "SettlementFront/BtnNextRoundHit")
    eq(app.raw.screen, "shop", "advanced to Round 2 shop")
    click(stage, "TopHud/BtnSettingsHit")
    eq(node("Overlays").visible, true, "Settings opened")
    eq(node("Overlays/Scrim").visible, true, "R8: Settings shows Overlays/Scrim")
    eq(node("Overlays/ScrimHit").active, true, "R8: Settings activates ScrimHit")
    eq(node("Overlays/ModalPaper").w, 440, "Primary Settings ModalPaper width = 440")
    eq(node("Overlays/ModalPaper").h, 270, "Primary Settings ModalPaper height = 270")
    eq(node("Overlays/BtnCloseLabel").x, 0, "BtnClose x restored after TeamNamePicker")
    eq(node("Overlays/BtnCloseLabel").y, -95, "Primary Settings BtnClose y = -95")
    eq(node("Overlays/SettingsBody/ToggleSoundHit").w, 92, "Primary 1x width = 92")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
    eq(app.raw.settings.default_speed, 2, "Primary 2x button updates default_speed = 2")
    -- Toggle into secondary "更多设置" layer
    click(stage, "Overlays/SettingsBody/ToggleExtraHit")
    eq(app.raw.settings_more, true, "ToggleExtra opens More Settings layer")
    eq(node("Overlays/ModalPaper").w, 500, "More Settings ModalPaper width = 500")
    eq(node("Overlays/ModalPaper").h, 444, "More Settings ModalPaper height = 444")
    eq(node("Overlays/SettingsBody/ToggleFlashLabel").visible, true, "ToggleFlash visible in More Settings")
    for _, key in ipairs({"ToggleSound", "ToggleShake", "ToggleFlash", "ToggleTips"}) do
        eq(node("Overlays/SettingsBody/" .. key .. "Hit").w, 430, key .. " width restored to 430")
        eq(node("Overlays/SettingsBody/" .. key .. "Hit").x, 0, key .. " x restored to 0")
    end
    -- Clicking INSIDE ModalPaper does NOT dismiss Settings
    click(stage, "Overlays/ScrimHit", ui_ev(100, 40))
    eq(node("Overlays").visible, true, "R8: clicking inside ModalPaper must NOT dismiss Settings")
    -- Clicking OUTSIDE ModalPaper dismisses Settings and restores Shop!
    click(stage, "Overlays/ScrimHit", ui_ev(-540, 0))
    eq(node("Overlays").visible, false, "R8: clicking ScrimHit outside ModalPaper dismisses Settings")
    eq(node("Overlays/ScrimHit").active, false, "R8: ScrimHit deactivated after dismiss")
    click(stage, "OfferFront/Offer1/Hit")
    eq(node("ShopFront/Tooltip").visible, true, "R8: Shop interactivity restored after ScrimHit dismiss")

    -- Petpedia + Overlay no double-scrim check
    click(stage, "TopHud/BtnCodexHit")
    eq(app.raw.screen, "petpedia", "opened Petpedia")
    eq(node("ModalScrim").visible, true, "R8: Petpedia shows Stage/ModalScrim")
    ui_overlays.render_overlays(stage, {screen = "petpedia", settings_open = true, settings = app.raw.settings}, false, nil)
    eq(node("Overlays/Scrim").visible, true, "R8: Settings over Petpedia shows Overlays/Scrim")
    eq(node("ModalScrim").visible, false, "R8: Stage/ModalScrim hidden when Settings opens over Petpedia")
    ui_overlays.render_overlays(stage, {screen = "petpedia", settings_open = false}, false, nil)
    eq(node("ModalScrim").visible, true, "R8: Stage/ModalScrim restored when Settings closes over Petpedia")
    click(stage, "PetpediaFront/BtnCloseHit")

    -- Return to Lobby -> Guide dismissed by ScrimHit, Exit NOT dismissed by ScrimHit, ConfirmAbandon NOT dismissed by ScrimHit
    click(stage, "TopHud/BtnLobbyHit")
    click(stage, "Overlays/BtnConfirmHit")
    eq(app.raw.screen, "lobby", "returned to Lobby")
    click(stage, "LobbyFront/BtnGuideHit")
    eq(node("Overlays").visible, true, "Guide opened")
    eq(node("Overlays/Scrim").visible, true, "R8: Guide shows Overlays/Scrim")
    click(stage, "Overlays/ScrimHit", ui_ev(540, 0))
    eq(node("Overlays").visible, false, "R8: ScrimHit dismisses Guide")

    click(stage, "LobbyFront/BtnExitHit")
    eq(node("Overlays").visible, true, "Exit modal opened")
    click(stage, "Overlays/ScrimHit", ui_ev(540, 0))
    eq(node("Overlays").visible, true, "R8: ScrimHit must NOT dismiss Exit modal")
    click(stage, "Overlays/BtnCloseHit")

    click(stage, "LobbyFront/BtnArenaHit") -- opens ConfirmAbandon since run is active
    eq(node("Overlays/ModalTitle").text, "放弃本局", "ConfirmAbandon opened")
    click(stage, "Overlays/ScrimHit", ui_ev(-540, 0))
    eq(node("Overlays").visible, true, "R8: ScrimHit must NOT dismiss ConfirmAbandon")
    click(stage, "Overlays/BtnCloseHit")

    -- Solo Room Standings dismissed by ScrimHit
    click(stage, "LobbyFront/BtnRoomHit")
    click(stage, "Overlays/BtnConfirmHit")
    click(stage, "TopHud/BtnStandingsHit")
    eq(node("Overlays").visible, true, "Standings opened")
    eq(node("StandingsTable").visible, true, "StandingsTable visible")
    click(stage, "Overlays/ScrimHit", ui_ev(-540, 0))
    eq(node("Overlays").visible, false, "R8: ScrimHit dismisses Standings")
    eq(node("StandingsTable").visible, false, "R8: StandingsTable hidden when dismissed by ScrimHit")

    -- Regression: entering Battle directly without prior shop_aim must keep all 4 playback icons visible!
    click(stage, "OfferFront/Offer1/Hit")
    click(stage, "TeamFront/Team1/Hit")
    click(stage, "ShopFront/BtnBattleHit")
    click(stage, "Overlays/SettingsBody/ToggleSoundHit")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
    click(stage, "Overlays/NameCommitHit")
    eq(app.raw.screen, "battle", "entered solo_room battle without prior shop_aim")
    for _, icon_name in ipairs({"BtnPrevIcon", "BtnPauseIcon", "BtnNextIcon", "BtnSkipIcon"}) do
        eq(bf:GetChild(icon_name).visible, true, "non-aim Battle entry keeps " .. icon_name .. " visible")
    end
end

-- =========================================================================
-- 2. R6: Battle format_event_banner unit checks (nil for all routine events, kept for coach / system_prompt)
-- =========================================================================
do
    local routine_events = {
        {type = "start"},
        {type = "attack", id = "ant"},
        {type = "damage", id = "fish", amount = 3},
        {type = "damage", id = "fish", amount = 0, blocked = 20},
        {type = "damage", id = "pig", amount = 5, kind = "splash", source_id = "fish"},
        {type = "buff", id = "ant", delta_attack = 2, delta_health = 1},
        {type = "buff", id = "pig", delta_attack = -2, delta_health = 0},
        {type = "summon", id = "bee"},
        {type = "faint", id = "ant"},
        {type = "snipe", id = "mosquito"},
        {type = "skill", id = "ant"},
        {type = "skill", id = "ant", copied = true},
        {type = "shield", id = "turtle", amount = 20},
        {type = "perk", id = "turtle", perk = "melon"},
        {type = "perk", id = "turtle", perk = nil, previous_perk = "melon"},
        {type = "knock_out", id = "hippo"},
        {type = "swallow", id = "whale"},
        {type = "transform", id = "deer"},
        {type = "result", outcome = "win"},
    }
    for _, ev in ipairs(routine_events) do
        local bvm = {
            frame = {displayEvent = ev, displayMeta = {hasEffect = true}},
            outcome_label = "战斗胜利",
        }
        eq(ui_battle.format_event_banner(bvm), nil, "R6: routine event " .. ev.type .. " must return nil")
    end
    eq(ui_battle.format_event_banner({system_prompt = "连接中断，正在重连"}), "连接中断，正在重连", "system_prompt preserved")
end

-- Verify ZERO illegal .imageType writes on 100002..100006 across the entire suite
eq(#illegal_image_type_writes, 0, "NEVER write .imageType on 100002..100006")

print("wave2 aim, battle de-logging, and scrim alignment tests passed")
