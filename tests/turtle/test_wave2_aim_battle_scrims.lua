package.path = "./src/?.lua;./platform/?.lua;" .. package.path
local semantic_text = require("tests.support.semantic_ui_text")

-- Wave 2 (TASK-65) comprehensive regression suite:
--   R5: Steam-faithful food targeting aim (+0 widgets via idle BattleFront pool),
--       anchored food portrait, 5 reticles (106026) + 10 Bezier dots (100002, never .imageType),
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
    function raw:GetAnchoredPosition() return raw.x, raw.y end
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

    local lobby_ch = {make_node("TitleText"), make_node("LobbyTip")}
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
        make_node("PlayerSide"), make_node("EnemySide"),
        make_node("EventText"), make_node("PlayerTag"), make_node("EnemyTag"),
        make_node("EnemyHeartIcon"), make_node("EnemyWinIcon"), make_node("EnemyRoundIcon"),
        make_node("EnemyHeartVal"), make_node("EnemyWinVal"), make_node("EnemyRoundVal"),
        make_node("SkillGlow1"), make_node("SkillGlow2"),
        make_node("ImpactOuter"), make_node("ImpactInner"),
        make_node("ProjTrail"), make_node("ProjCore"),
        make_node("Dust1"), make_node("Dust2"),
        make_node("Pop1"), make_node("Pop2"), make_node("Pop3"), make_node("Pop4"),
    }
    for _, p in ipairs({"BtnPrev", "BtnPause", "BtnNext", "BtnSpeed", "BtnSkip"}) do
        add_all(bf_ch, make_btn(p))
    end

    local battle_menu_ch = {make_node("MenuBg")}
    for _, p in ipairs({"BtnBattleReplay", "BtnBattleLobby"}) do add_all(battle_menu_ch, make_btn(p)) end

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
        make_node("BattleMenu", 489, 202, 256, 136, battle_menu_ch),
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

local function mount_turtle_ui(prepare_roots)
    local root, stage = build_full_mock_root()
    local client_state = require("turtle_client_state")
    local wrapped_client
    local orig_new = client_state.new
    local audio_log = {plays = {}, stops = 0, alive = {}}
    local next_h = 0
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
        PlayAudio2D = function(sid)
            next_h = next_h + 1
            audio_log.alive[next_h] = true
            audio_log.plays[#audio_log.plays + 1] = sid
            return next_h
        end,
        StopAudio = function(h)
            if audio_log.alive[h] then audio_log.alive[h] = nil end
            audio_log.stops = audio_log.stops + 1
        end,
        IsAudioAlive = function(h) return audio_log.alive[h] == true end,
    }
    if prepare_roots then game.GetClientUIRoots = prepare_roots(stage) end
    _G.script = {
        object = root,
        EnableUpdate = function() end,
        GetParam = function(_, k) return k == "seed" and 7 or nil end,
    }
    assert(loadfile("platform/turtle_ui.lua"))()
    OnStart()
    return stage, wrapped_client, audio_log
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
    for _, name in ipairs({"BtnPrevHit", "BtnPauseHit", "BtnNextHit", "BtnSkipHit", "BtnSpeedHit", "BtnSpeedIcon", "EventText", "PlayerTag", "EnemyTag", "EnemyHeartVal", "Pop1", "Pop2", "Pop3", "Pop4"}) do
        local ch = bf:GetChild(name)
        eq(ch.visible, false, name .. " hidden during shop_aim")
        eq(ch.active, false, name .. " inactive during shop_aim")
    end
    for i = 1, 2 do
        local r = bf:GetChild(common.AIM_RETICLE_NAMES[i])
        eq(r.visible, true, "reticle " .. i .. " visible on occupied ally")
        eq(r.imageId, common.ICON_ID.reticle, "reticle " .. i .. " uses 106026")
        eq(r.x, common.COORDS.shop_team_x[i], "reticle " .. i .. " x")
        eq(r.y, common.COORDS.shop_team_y + 8, "reticle " .. i .. " y")
        eq(r.imageColor, common.hex("#FFFFFF", 255), "selected reticle is white")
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
    eq(semantic_text(node("ShopFront/BtnCtxActionLabel")), "冻结", "single-target food shows 冻结")

    -- Hovering valid ally Team1 while single-target food is selected locks reticle 1 to dark without mutating selection!
    node("TeamFront/Team1/Hit"):fire("CursorEnter")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).imageColor, common.hex("#1E1814", 255), "hover-aim darkens reticle 1")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).w, 88, "hover lock keeps the original ring diameter")
    eq(app.raw.shop_ctrl.selection.kind, "food", "hovering ally keeps food selected")
    node("TeamFront/Team1/Hit"):fire("CursorExit")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).imageColor, common.hex("#FFFFFF", 255), "hover-aim exit restores white reticle 1")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).sx, 1, "hover-aim exit restores 1.0x scale")

    -- Mid-drag targeted food in open space: food portrait stays anchored on pad, the source Tooltip stays beside the targets, 10 WHITE parabolic dots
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
    eq(node("ShopFront/Tooltip").visible, true, "drag start keeps the food Tooltip")
    eq(semantic_text(node("ShopFront/Tooltip/Header")), "苹果", "the held card describes the food")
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
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[1]).imageColor, common.hex("#FFFFFF", 255), "reticle 1 stays white in open drag")

    -- Hover over EMPTY Team3 -> NOT locked on (stays white)
    f1_hit:fire("CursorDrag", ui_ev(common.COORDS.shop_team_x[3], common.COORDS.shop_team_y, 1))
    eq(bf:GetChild(common.AIM_DOT_NAMES[1]).imageColor, common.hex("#FFFFFF", 235), "empty slot hover stays white")
    eq(bf:GetChild(common.AIM_RETICLE_NAMES[3]).visible, false, "empty slot 3 has no reticle")

    -- Hover over VALID ally Team1 -> LOCK-ON! All 10 dots & reticle 1 turn solid dark (#1E1814)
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
    eq(r1.w, r2.w, "locked and available reticles fit the same diameter")
    eq(r2.imageColor, common.hex("#FFFFFF", 255), "non-locked reticle 2 stays opaque white")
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
    local dz = common.COORDS.shop_ctx_single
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

    -- Submit battle -> undimmed TeamNamePicker -> confirm -> Battle restores all 15 BattleFront sprites and hits.
    click(stage, "ShopFront/BtnBattleHit")
    eq(node("Overlays").visible, true, "TeamNamePicker opens on first battle")
    eq(bf.visible, false, "TeamNamePicker tears down food aim reticles")
    eq(node("Overlays/Scrim").visible, false, "TeamNamePicker keeps the background at normal brightness")
    eq(node("Overlays/ScrimHit").active, true, "R8: TeamNamePicker keeps ScrimHit active to block underlying shop clicks")
    -- The invisible input barrier consumes outside clicks and leaves the picker open.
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
        EnemyHeartIcon = 100186, EnemyWinIcon = 105114, EnemyRoundIcon = 103139,
        BtnPrevIcon = 100104, BtnPauseIcon = 101019, BtnNextIcon = 100174, BtnSkipIcon = 101045,
    }
    for name, eid in pairs(expected_ids) do
        local ch = bf:GetChild(name)
        eq(ch.imageId, eid, "Battle restore imageId for " .. name)
        eq(ch.active, true, "Battle restore active for " .. name)
    end
    for _, name in ipairs({"BtnPrevHit", "BtnPauseHit", "BtnNextHit", "BtnSpeedHit", "BtnSkipHit", "BtnPrevIcon", "BtnPauseIcon", "BtnNextIcon", "BtnSpeedIcon", "BtnSkipIcon"}) do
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
    local confirm_hit, confirm_face = node("Overlays/BtnConfirmHit"), node("Overlays/OverlayPlate6")
    local original_y, target_y, original_fill = confirm_face.y, confirm_hit.y, confirm_face.imageColor
    confirm_hit:fire("CursorEnter")
    eq(confirm_face.y, original_y + common.FLAT_DOUBLE_HOVER_DY, "confirmation hover lifts its face")
    eq(confirm_hit.y, target_y, "confirmation hover keeps its target fixed")
    confirm_hit:fire("CursorDown")
    eq(confirm_face.y, original_y, "press returns the lifted face to its base")
    assert(confirm_face.imageColor ~= original_fill)
    confirm_hit:fire("CursorExit")
    OnUpdate(0.15)
    eq(confirm_face.y, original_y, "exiting before release restores the face")
    eq(confirm_face.imageColor, original_fill, "exiting before release restores the semantic colour")
    -- ScrimHit outside ModalPaper does NOT dismiss ConfirmLobby
    click(stage, "Overlays/ScrimHit", ui_ev(-540, 0))
    eq(node("Overlays").visible, true, "R8: ScrimHit must NOT dismiss destructive ConfirmLobby")
    confirm_hit:fire("CursorEnter")
    click(stage, "Overlays/BtnCloseHit")
    eq(confirm_face.y, original_y, "closing a modal resets hover before the shared plate is reused")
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
    eq(node("Overlays/BtnCloseHit").x, 183, "Close hit moves from naming footer to Settings header")
    eq(node("Overlays/BtnCloseHit").y, 106, "Close hit is in the Settings header")
    eq(node("Overlays/SettingsBody/ToggleSoundHit").w, 56, "Primary 1x width fits the three-button row")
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
    app.raw.settings.reduce_flash = nil
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
    eq(semantic_text(node("Overlays/SettingsBody/ToggleFlashLabel")), "护眼弱闪：开启", "weak-flash label follows the default when shake is off")
    click(stage, "Overlays/SettingsBody/ToggleFlashHit")
    eq(app.raw.settings.reduce_flash, false, "weak-flash toggle changes the effective current setting")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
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
    click(stage, "OfferFront/Offer1/Hit")
    local room_before = app.raw:view_model().shop
    click(stage, "TopHud/BtnStandingsHit")
    eq(node("Overlays").visible, true, "Standings opened")
    eq(node("StandingsTable").visible, true, "StandingsTable visible")
    click(stage, "TeamFront/Team1/Hit")
    click(stage, "Overlays/ScrimHit", ui_ev(-540, 0))
    eq(node("Overlays").visible, false, "R8: ScrimHit dismisses Standings")
    eq(node("StandingsTable").visible, false, "R8: StandingsTable hidden when dismissed by ScrimHit")
    local room_after = app.raw:view_model().shop
    eq(room_after.gold, room_before.gold, "standings must block transactions behind the modal")
    eq(room_after.selection.index, room_before.selection.index, "closing standings restores existing shop selection")
    click(stage, "OfferFront/Offer1/Hit")

    -- Entering Battle directly without prior shop_aim keeps all five playback icons visible.
    click(stage, "OfferFront/Offer1/Hit")
    click(stage, "TeamFront/Team1/Hit")
    click(stage, "ShopFront/BtnBattleHit")
    click(stage, "Overlays/SettingsBody/ToggleSoundHit")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
    click(stage, "Overlays/NameCommitHit")
    eq(app.raw.screen, "battle", "entered solo_room battle without prior shop_aim")
    for _, icon_name in ipairs({"BtnPrevIcon", "BtnPauseIcon", "BtnNextIcon", "BtnSpeedIcon", "BtnSkipIcon"}) do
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

-- =========================================================================
-- 3. CP3: O4 5-Key Bar Truth Table, BattleMenu Auto-Pause/Restore, Arena vs Solo HUD,
--    Zero-HUD-Shake, 2/3-Digit Badge Scaling, Continuous KO Flyout, Audio Stop & Cross-Page Restore
-- =========================================================================
do
    local stage, app, alog = mount_turtle_ui()
    local bf = stage:GetChild("BattleFront")
    local function node(p) return assert(stage:FindChild(p), "missing " .. p) end

    -- Enter Arena, buy 3 pets for multi-event battle, feed Food1 (cross-page 15-node test), start Battle
    click(stage, "LobbyFront/BtnArenaHit")
    local shop = app.raw.session.run.shop
    shop.gold = 20
    click(stage, "OfferFront/Offer1/Hit")
    click(stage, "TeamFront/Team1/Hit")
    click(stage, "OfferFront/Offer2/Hit")
    click(stage, "TeamFront/Team2/Hit")
    click(stage, "OfferFront/Offer3/Hit")
    click(stage, "TeamFront/Team3/Hit")
    -- Test 2-digit & 3-digit Atk/Hp stat badge scaling in Shop & Battle!
    shop.team[1].attack, shop.team[1].health = 18, 120
    shop.foods[1] = {id = "apple", cost = 3, base_cost = 3, frozen = false}
    click(stage, "OfferFront/Food1/Hit") -- activates shop_aim on all 15 BattleFront nodes
    eq(bf.visible, true, "CP3: shop_aim active before battle")
    click(stage, "ShopFront/BtnBattleHit")
    click(stage, "Overlays/SettingsBody/ToggleSoundHit")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
    click(stage, "Overlays/NameCommitHit")
    eq(app.raw.screen, "battle", "CP3: entered Arena battle")

    -- 3a. Top-right in Battle shows ONLY BtnLobby (BtnSettings/BtnCodex/BtnStandings hidden!)
    eq(node("TopHud/BtnSettingsHit").active, false, "CP3: TopHud/BtnSettings hidden in battle")
    eq(node("TopHud/BtnCodexHit").active, false, "CP3: TopHud/BtnCodex hidden in battle")
    eq(node("TopHud/BtnStandingsHit").active, false, "CP3: TopHud/BtnStandings hidden in battle")
    eq(node("TopHud/BtnLobbyHit").active, true, "CP3: TopHud/BtnLobby active as BattleMenu trigger")

    eq(node("TopHud/LivesBg").visible, false, "CP3: opening hides the opponent corner")
    -- 2-digit (0.94x), 3-digit (0.74x), and 1-digit (1.0x) badge scaling!
    assert(math.abs(node("TeamFront/Team1/AtkVal").sx - 0.94) < 1e-4, "CP3: 2-digit Atk scales to 0.94x")
    assert(math.abs(node("TeamFront/Team1/HpVal").sx - 0.94) < 1e-4, "CP3: 50-capped Hp scales to 0.94x")
    local tmp_val = make_node("TmpStat")
    common.set_stat_val(tmp_val, 120)
    assert(math.abs(tmp_val.sx - 0.74) < 1e-4 and tmp_val.text == "120", "CP3: 3-digit stat scales to 0.74x")
    common.set_stat_val(tmp_val, 5)
    assert(math.abs(tmp_val.sx - 1.0) < 1e-4 and tmp_val.text == "5", "CP3: 1-digit stat resets to 1.0x")

    -- 3c. AUTOPLAY ON (default): continuous playback + PAUSE-PLAY pauses immediately & stops audio
    local bc = app.raw.battle_ctrl
    eq(bc.auto_play, true, "CP3: AUTOPLAY defaults to ON")
    eq(bc.paused, false, "CP3: Battle starts unpaused")
    eq(semantic_text(node("BattleFront/BtnNextLabel")), "自动开", "CP3: BtnNext shows 自动开")
    eq(node("BattleFront/BtnNextIcon").imageId, 100174, "CP3: auto shows repeat arrows")
    eq(node("BattleFront/BtnNextIcon").imageColor, common.hex(common.THEME.cream), "CP3: AUTOPLAY ON icon is cream")
    OnUpdate(0.40) -- advance 400ms into event #1 (start)
    local t_mid = bc.clock_ms
    assert(t_mid >= 390 and t_mid < 940, "CP3: continuous playback advanced into start event")
    local stops_before = alog.stops
    click(stage, "BattleFront/BtnPauseHit")
    eq(bc.paused, true, "CP3: PAUSE-PLAY pauses immediately in AUTOPLAY ON")
    eq(semantic_text(node("BattleFront/BtnPauseLabel")), "继续", "CP3: paused label shows 继续")
    eq(node("BattleFront/BtnPauseIcon").imageId, common.ICON_ID.play, "CP3: paused icon switches to play")
    OnUpdate(0.50)
    eq(bc.clock_ms, t_mid, "CP3: paused battle does not advance")

    -- 3d. Turn AUTOPLAY OFF while ALREADY paused -> stays paused, NEVER advances!
    click(stage, "BattleFront/BtnNextHit")
    eq(bc.auto_play, false, "CP3: AUTOPLAY toggled OFF")
    eq(bc.paused, true, "CP3: turning AUTOPLAY OFF while paused stays paused")
    eq(semantic_text(node("BattleFront/BtnNextLabel")), "自动关", "CP3: the mode toggle shows its current state")
    eq(node("BattleFront/BtnNextIcon").imageId, 100174, "CP3: the mode toggle retains its own repeat symbol")
    eq(semantic_text(node("BattleFront/BtnPauseLabel")), "步进", "CP3: the paused manual action identifies single-step playback")
    eq(node("BattleFront/BtnPauseIcon").imageId, 100181, "CP3: the step symbol is on the control that advances one event")
    eq(node("BattleFront/BtnSkipIcon").imageId, 101045, "CP3: skip retains its terminal-bar symbol")
    eq(node("BattleFront/BtnNextIcon").imageColor, common.hex("#FFE234", 255), "CP3: Manual mode icon turns yellow")
    OnUpdate(0.50)
    eq(bc.clock_ms, t_mid, "CP3: turning AUTOPLAY OFF while paused NEVER advances")

    -- 3e. Turn AUTOPLAY back ON (no modal) -> resumes continuous playback from current position!
    click(stage, "BattleFront/BtnNextHit")
    eq(bc.auto_play, true, "CP3: AUTOPLAY toggled back ON")
    eq(bc.paused, false, "CP3: turning AUTOPLAY ON resumes playback when no modal open")
    eq(semantic_text(node("BattleFront/BtnNextLabel")), "自动开", "CP3: AUTOPLAY ON restores 自动开 label")
    local evs = bc.plan.event_boundaries
    assert(#evs >= 3, "CP3: battle must have >= 3 meaningful event boundaries")
    -- Advance into event #2 (first clash, mid-windup)
    while bc.clock_ms < evs[2].startMs + 100 do OnUpdate(0.05) end
    assert(bc.clock_ms > evs[2].startMs and bc.clock_ms < evs[2].endMs, "CP3: inside event #2")
    -- Unknown opponent statistics leave room for a compact, right-aligned identity strip.
    local arena_strip = node("TopHud/LivesBg")
    eq(arena_strip.x + arena_strip.w / 2, 628, "CP3: Arena strip retains its right margin")
    assert(arena_strip.w < 320, "CP3: unknown enemy statistics do not reserve empty columns")
    eq(node("BattleFront/EnemyHeartIcon").visible, false, "CP3: Arena hides enemy heart icon")
    eq(node("BattleFront/EnemyHeartVal").visible, false, "CP3: Arena hides enemy heart val")
    eq(node("BattleFront/EnemyWinIcon").visible, false, "CP3: Arena hides enemy win icon")
    eq(node("BattleFront/EnemyWinVal").visible, false, "CP3: Arena hides enemy win val")
    eq(node("BattleFront/EnemyRoundIcon").visible, true, "CP3: Arena shows real enemy round icon")
    eq(node("BattleFront/EnemyRoundVal").visible, true, "CP3: Arena shows real enemy round val")
    eq(node("BattleFront/EnemyRoundVal").text, "1", "CP3: Arena enemy round val = 1")
    -- Turn AUTOPLAY OFF while PLAYING -> completes CURRENT meaningful event #2 then pauses cleanly at boundary!
    click(stage, "BattleFront/BtnNextHit")
    eq(bc.auto_play, false, "CP3: AUTOPLAY turned OFF mid-event #2")
    eq(bc.paused, false, "CP3: does NOT stop mid-windup/hitstop/recoil")
    eq(bc.player.stop_at_ms(), evs[2].endMs, "CP3: armed stop at end of current event #2")
    for _ = 1, 200 do OnUpdate(0.016); if bc.paused then break end end
    eq(bc.paused, true, "CP3: paused cleanly at end of event #2")
    assert(math.abs(bc.clock_ms - evs[2].endMs) < 1e-3, "CP3: clock stopped exactly at event #2 boundary")

    -- 3f. REWIND (BtnPrevHit): pauses, stops audio, jumps to previous event boundary #1 with ZERO RNG mutation!
    local rng_before_rw = app.raw.session.run.battle_rng.state
    click(stage, "BattleFront/BtnPrevHit")
    eq(bc.paused, true, "CP3: REWIND pauses immediately")
    assert(math.abs(bc.clock_ms - evs[1].endMs) < 1e-3, "CP3: REWIND jumped to event #1 boundary")
    eq(app.raw.session.run.battle_rng.state, rng_before_rw, "CP3: REWIND never mutates RNG")
    eq(next(bc.frame.ghosts), nil, "CP3: REWIND clears stale ghosts/VFX")

    -- 3g. Manual mode click PLAY (BtnPauseHit): plays ONE complete event (#2), pause/resume mid-event finishes SAME target!
    click(stage, "BattleFront/BtnPauseHit")
    eq(bc.paused, false, "CP3: Manual PLAY begins stepping event #2")
    eq(bc.player.stop_at_ms(), evs[2].endMs, "CP3: Manual step targets event #2 end")
    OnUpdate(0.15)
    local mid_step_t = bc.clock_ms
    assert(mid_step_t > evs[1].endMs and mid_step_t < evs[2].endMs, "CP3: mid-way through manual step #2")
    -- BattleMenu -> Return-Lobby Confirm mid-manual-event -> Cancel -> MUST resume completing SAME event #2!
    click(stage, "TopHud/BtnLobbyHit")
    eq(node("BattleMenu").visible, true, "CP3: TopHud/BtnLobbyHit opens BattleMenu")
    eq(node("BattleMenu/BtnBattleReplayHit").active, true, "CP3: BattleMenu has Replay")
    eq(node("BattleMenu/BtnBattleLobbyHit").active, true, "CP3: BattleMenu has Return Lobby")
    node("BattleMenu/BtnBattleLobbyHit"):fire("CursorDown")
    eq(node("BattleMenu/BtnBattleLobbyIcon").sx, 0.96, "CP3: menu press includes its icon")
    click(stage, "BattleMenu/BtnBattleLobbyHit")
    eq(app.raw.confirm_lobby_open, true, "CP3: BattleMenu Return Lobby opens ConfirmLobby")
    eq(node("BattleMenu").visible, false, "CP3: BattleMenu hides when ConfirmLobby opens")
    eq(node("BattleMenu/BtnBattleLobbyIcon").sx, 1, "CP3: hidden menu clears press feedback")
    eq(bc.paused, true, "CP3: ConfirmLobby auto-pauses battle")
    -- Turning AUTOPLAY back ON while ConfirmLobby is open MUST NOT start playing past modal!
    app.set_battle_auto_play(true)
    eq(bc.paused, true, "CP3: AUTOPLAY ON blocked while ConfirmLobby is open")
    OnUpdate(0.40)
    eq(bc.clock_ms, mid_step_t, "CP3: battle stays frozen while ConfirmLobby is open")
    -- Cancel ConfirmLobby -> restores EXACT pre-modal state (auto_play=false, paused=false, stop_at_ms=evs[2].endMs)!
    click(stage, "Overlays/BtnCloseHit")
    eq(app.raw.confirm_lobby_open, false, "CP3: ConfirmLobby closed")
    eq(bc.auto_play, false, "CP3: Cancel restored manual mode auto_play=false")
    eq(bc.paused, false, "CP3: Cancel restored active manual step")
    eq(bc.player.stop_at_ms(), evs[2].endMs, "CP3: Cancel preserved exact same manual target event #2")
    -- Pause mid-event #2 manually, then resume -> still finishes SAME event #2!
    click(stage, "BattleFront/BtnPauseHit")
    eq(bc.paused, true, "CP3: manual mid-event pause")
    -- Open & close ConfirmLobby TWICE while PAUSED -> MUST NEVER force originally paused battle to play!
    for _ = 1, 2 do
        click(stage, "TopHud/BtnLobbyHit")
        click(stage, "BattleMenu/BtnBattleLobbyHit")
        eq(bc.paused, true, "CP3: ConfirmLobby keeps battle paused")
        click(stage, "Overlays/BtnCloseHit")
        eq(bc.paused, true, "CP3: repeated ConfirmLobby cancel NEVER forces originally paused battle to play")
    end
    click(stage, "BattleFront/BtnPauseHit") -- resume manual event #2
    eq(bc.paused, false, "CP3: resume manual event #2")
    eq(bc.player.stop_at_ms(), evs[2].endMs, "CP3: resumed manual event still targets event #2 end")
    for _ = 1, 200 do OnUpdate(0.016); if bc.paused then break end end
    eq(bc.paused, true, "CP3: finished event #2 and paused cleanly")
    assert(math.abs(bc.clock_ms - evs[2].endMs) < 1e-3, "CP3: stopped at exact event #2 boundary")

    -- 3h. SPEED (BtnSpeedHit): cycles 1x -> 2x -> 3x -> 1x without restarting or resetting clock!
    local clock_before_speed = bc.clock_ms
    eq(bc.speed, 1, "CP3: initial speed 1x")
    node("BattleFront/BtnSpeedHit"):fire("CursorDown")
    click(stage, "BattleFront/BtnSpeedHit")
    eq(bc.speed, 2, "CP3: speed cycled to 2x")
    eq(semantic_text(node("BattleFront/BtnSpeedLabel")), "2x 速", "CP3: speed label 2x")
    for _, part in ipairs({"Bg", "Label", "Icon"}) do
        eq(node("BattleFront/BtnSpeed" .. part).sx, 0.96, "CP3: speed press scales " .. part)
    end
    eq(node("BattleFront/BtnSpeedHit").sx, 1, "CP3: speed press preserves the hit area")
    eq(bc.clock_ms, clock_before_speed, "CP3: speed change NEVER resets clock")
    click(stage, "BattleFront/BtnSpeedHit")
    eq(bc.speed, 3, "CP3: speed cycled to 3x")
    eq(bc.clock_ms, clock_before_speed, "CP3: speed 3x NEVER resets clock")
    click(stage, "BattleFront/BtnSpeedHit")
    eq(bc.speed, 1, "CP3: speed wrapped to 1x")
    OnUpdate(0.12)
    for _, part in ipairs({"Bg", "Label", "Icon"}) do
        eq(node("BattleFront/BtnSpeed" .. part).sx, 1, "CP3: speed press restores " .. part)
    end

    -- 3i. BattleMenu REPLAY reuses exact record from 0 with ZERO double accounting!
    local wins_before_rep = app.raw.session.run.wins
    local lives_before_rep = app.raw.session.run.lives
    local done_before_rep = app.raw.completed_battles
    click(stage, "TopHud/BtnLobbyHit")
    click(stage, "BattleMenu/BtnBattleReplayHit")
    eq(app.raw.screen, "battle", "CP3: BattleMenu Replay stays in battle")
    eq(app.raw.is_replaying_battle, true, "CP3: BattleMenu Replay marks is_replaying_battle")
    eq(bc.clock_ms, 0, "CP3: BattleMenu Replay resets clock to 0")
    eq(bc.paused, false, "CP3: BattleMenu Replay starts playing")
    eq(bc.auto_play, true, "CP3: BattleMenu Replay resets AUTOPLAY ON")

    -- Zero-HUD-shake & continuous KO flyout check during live playback!
    local saw_world_shake = false
    for _ = 1, 200 do
        OnUpdate(0.016)
        if app.raw.screen ~= "battle" then break end
        eq(stage.x, 0, "CP3: Stage.x always 0 (zero HUD shake)")
        eq(stage.y, 0, "CP3: Stage.y always 0 (zero HUD shake)")
        eq(node("TopHud").x, 0, "CP3: TopHud.x stays 0")
        eq(node("BattleFront").x, 0, "CP3: BattleFront.x stays 0")
        if node("SceneBg").x ~= 0 or node("SceneBg").y ~= 0 then saw_world_shake = true end
    end
    assert(saw_world_shake, "CP3: world layers (SceneBg etc.) must shake during heavy combat while HUD stays static")

    -- 3j. SKIP settles ONCE only, and Settlement Replay + Skip NEVER double-accounts!
    app.raw.is_replaying_battle = false -- simulate first-time battle completion via Skip
    app.raw.battle_ctrl:restart()
    app.raw.screen = "battle"
    click(stage, "BattleFront/BtnSkipHit")
    eq(app.raw.screen, "settlement", "CP3: SKIP enters settlement")
    local wins_after_settle = app.raw.session.run.wins
    local lives_after_settle = app.raw.session.run.lives
    local done_after_settle = app.raw.completed_battles
    eq(done_after_settle, done_before_rep + 1, "CP3: first settle counts completed_battles once")
    -- Replay from settlement -> Skip again -> ZERO extra wins/lives/completed_battles mutation!
    click(stage, "SettlementFront/BtnReplayHit")
    eq(app.raw.screen, "battle", "CP3: Settlement Replay re-enters battle")
    eq(app.raw.is_replaying_battle, true, "CP3: Settlement Replay sets is_replaying_battle")
    local last_cue = assert(bc.plan.sounds[#bc.plan.sounds])
    bc:update((last_cue.atMs + 1) / 1000)
    assert(bc.last_sound, "replay fixture must already have consumed its last sound")
    local plays_before_skip = #alog.plays
    click(stage, "BattleFront/BtnSkipHit")
    eq(#alog.plays, plays_before_skip, "skipping after the final cue must not replay a stale sound")
    eq(app.raw.screen, "settlement", "CP3: Replay Skip returns to settlement")
    eq(app.raw.session.run.wins, wins_after_settle, "CP3: Replay never double-adds wins")
    eq(app.raw.session.run.lives, lives_after_settle, "CP3: Replay never double-deducts hearts")
    eq(app.raw.completed_battles, done_after_settle, "CP3: Replay never double-counts completed_battles")

    -- 3k. Cross-page restoration: Settlement -> Shop -> Almanac -> Shop -> Battle restores ALL 15 nodes + BtnNext AUTOPLAY!
    click(stage, "SettlementFront/BtnNextRoundHit")
    eq(app.raw.screen, "shop", "CP3: Round 2 shop")
    -- Verify 1-digit shop pet resets AtkVal/HpVal scale cleanly back to 1.0x
    local r2_shop = app.raw.session.run.shop
    r2_shop.foods[1] = {id = "apple", cost = 3, base_cost = 3, frozen = false}
    click(stage, "OfferFront/Food1/Hit") -- dirty BattleFront 15 nodes again
    click(stage, "TopHud/BtnCodexHit")
    eq(app.raw.screen, "petpedia", "CP3: opened Almanac")
    click(stage, "PetpediaFront/BtnCloseHit")
    eq(app.raw.screen, "shop", "CP3: closed Almanac back to Shop")
    click(stage, "ShopFront/BtnBattleHit")
    eq(app.raw.screen, "battle", "CP3: entered Round 2 battle after Feeding -> Almanac -> Shop")
    eq(common.is_battle_front_aim_dirty(stage), false, "CP3: Battle cleared dirty flag on Round 2")
    eq(node("BattleFront/BtnNextIcon").imageId, 100174, "CP3: BtnNextIcon sprite restored")
    eq(node("BattleFront/BtnNextIcon").y, 291, "CP3: restored icon stays below the caption")
    eq(node("BattleFront/BtnNextIcon").w, 24, "CP3: restored icon width")
    eq(node("BattleFront/BtnNextIcon").h, 24, "CP3: restored icon height")
    eq(node("BattleFront/BtnNextIcon").imageColor, common.hex(common.THEME.cream), "CP3: BtnNextIcon color restored")
    eq(semantic_text(node("BattleFront/BtnNextLabel")), "自动开", "CP3: BtnNextLabel restored to 自动开")
    eq(node("BattleFront/BtnNextIcon").sx, 1, "CP3: BtnNextIcon scale restored to 1")
    eq(node("BattleFront/BtnNextIcon").rz, 0, "CP3: BtnNextIcon rotation restored to 0")

    -- 3l. Solo Room HUD: real EnemyHeartVal, EnemyWinVal, EnemyRoundVal + pre->post transition + default_speed inheritance!
    click(stage, "TopHud/BtnLobbyHit")
    click(stage, "BattleMenu/BtnBattleLobbyHit")
    click(stage, "Overlays/BtnConfirmHit")
    -- Set default_speed = 2 in Settings, then start a new Solo Room run -> battle must inherit 2x!
    click(stage, "LobbyFront/BtnSettingsHit")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit") -- 2x button
    click(stage, "Overlays/BtnCloseHit")
    eq(app.raw.settings.default_speed, 2, "CP3: settings default_speed = 2")
    click(stage, "LobbyFront/BtnRoomHit")
    click(stage, "Overlays/BtnConfirmHit") -- abandon Arena, start Solo Room
    eq(app.raw.screen, "shop", "CP3: started Solo Room")
    click(stage, "OfferFront/Offer1/Hit")
    click(stage, "TeamFront/Team1/Hit")
    click(stage, "ShopFront/BtnBattleHit")
    click(stage, "Overlays/SettingsBody/ToggleSoundHit")
    click(stage, "Overlays/SettingsBody/ToggleShakeHit")
    click(stage, "Overlays/NameCommitHit")
    eq(app.raw.screen, "battle", "CP3: entered Solo Room battle")
    eq(app.raw.battle_ctrl.speed, 2, "CP3: new run inherits settings.default_speed = 2x")
    eq(semantic_text(node("BattleFront/BtnSpeedLabel")), "2x 速", "CP3: speed label reflects inherited 2x")
    eq(node("TopHud/LivesBg").visible, false, "CP3: Solo opening begins without a corner strip")
    local ctrl = app.raw.battle_ctrl
    while ctrl.clock_ms < ctrl.plan.beats[1].endMs do OnUpdate(1 / 60) end
    eq(node("TopHud/LivesBg").visible, true, "CP3: Solo opponent strip appears after opening")
    eq(node("BattleFront/EnemyHeartIcon").visible, true, "CP3: Solo Room shows real enemy heart icon")
    eq(node("BattleFront/EnemyHeartVal").visible, true, "CP3: Solo Room shows real enemy heart val")
    eq(node("BattleFront/EnemyWinIcon").visible, true, "CP3: Solo Room shows real enemy win icon")
    eq(node("BattleFront/EnemyWinVal").visible, true, "CP3: Solo Room shows real enemy win val")
    eq(node("BattleFront/EnemyRoundIcon").visible, true, "CP3: Solo Room shows real enemy round icon")
    eq(node("BattleFront/EnemyRoundVal").visible, true, "CP3: Solo Room shows real enemy round val")
    eq(node("BattleFront/EnemyHeartVal").text, "5", "CP3: Solo Room pre-battle enemy lives = 5")
    eq(node("BattleFront/EnemyWinVal").text, "0", "CP3: Solo Room pre-battle enemy wins = 0")
    eq(node("BattleFront/EnemyRoundVal").text, "1", "CP3: Solo Room pre-battle enemy round = 1")
    -- Step to final event boundary (result) and verify hud_phase flips pre -> post!
    local sbc = app.raw.battle_ctrl
    local sevs = sbc.plan.event_boundaries
    sbc.player.seek_event(#sevs)
    sbc.frame = sbc.player.update(0)
    sbc.clock_ms = sbc.player.clock_ms()
    eq(sbc:view_model().hud_phase, "post", "CP3: result frame switches hud_phase to post")
end

-- Exercise renderer capacity independently of the event combinations a match happens to produce.
do
    local _, stage = build_full_mock_root()
    local battle = stage:GetChild("BattleFront")
    local frame = {popups = {}}
    local vm = {battle = {active = true, frame = frame}}
    local pool = {begin_frame = function() end}
    -- Saved opponents may have longer names than a newly named six-character squad.
    vm.team_name = "慢吞吞小板凳乐呵呵圆滚滚"
    vm.battle.opponent_label = "The Iconic Turtles"
    vm.battle.intro_alpha, vm.battle.intro_entry = 1, 1
    ui_battle.render(stage, pool, vm)
    local own, other = battle:GetChild("PlayerTag"), battle:GetChild("EnemyTag")
    eq(own.text, vm.team_name, "the opening preserves a twelve-character saved team name")
    eq(other.text, common.clip_text(vm.battle.opponent_label, 16), "long opponents keep a complete glyph before the ellipsis")
    assert(own.w >= own.fontSize * utf8.len(own.text) and other.w >= other.fontSize * utf8.len(other.text))
    vm.battle.intro_alpha, vm.battle.intro_entry = nil, nil
    local scales = {0.78, 1.12, 1.36, 1}
    for _, sizes in ipairs({{54,54,54,54}, {32,32,32,32}, {54,32,54,32}, {32,54,32,54}}) do
        for i, size in ipairs(sizes) do
            local damage = size == 54
            frame.popups[i] = {
                label = damage and "loss" or "gain", text = damage and ("−" .. (i * 37)) or ("攻+123 命+" .. (i * 25)),
                x = (i - 2.5) * 120, scale = scales[i],
            }
        end
        ui_battle.render(stage, pool, vm)
        for i, size in ipairs(sizes) do
            local pop = battle:GetChild("Pop" .. i)
            eq(pop.visible, true, "all four popup slots render")
            eq(pop.fontSize, size, "each slot independently switches semantic size")
            eq(semantic_text(pop), frame.popups[i].text, "concurrent popup text kept")
            eq(pop.sx, scales[i], "semantic size preserves X pulse scale")
            eq(pop.sy, scales[i], "semantic size preserves Y pulse scale")
        end
    end
    frame.popups = {
        {label = "shield", text = "盾 2", x = 150, y = 98, lane = 98, floatY = 0, scale = 1.24},
        {label = "state", text = "西瓜甲", x = 150, y = 137, lane = 137, floatY = 18, scale = 1.04},
        {label = "loss", text = "−3", x = -150, y = 105, floatY = 12, scale = 1.07},
    }
    ui_battle.render(stage, pool, vm)
    local lower, upper, single = battle:GetChild("Pop1"), battle:GetChild("Pop2"), battle:GetChild("Pop3")
    assert(upper.y - lower.y >= 74, "concurrent native popup lanes leave room for the largest glyph pulse")
    local original_lower, original_upper = lower.y, upper.y
    frame.popups[1].floatY, frame.popups[2].floatY, frame.popups[3].floatY = 18, 0, 16
    ui_battle.render(stage, pool, vm)
    eq(lower.y, original_lower, "younger colliding popup cannot float into the upper lane")
    eq(upper.y, original_upper, "older colliding popup remains at its assigned baseline")
    eq(single.y, common.COORDS.battle_y + 105 + 16 + 22, "lone popup retains its ordinary floating offset")
    frame.popups = {}
    ui_battle.render(stage, pool, vm)
    for i = 1, 4 do eq(battle:GetChild("Pop" .. i).visible, false, "expired popup slot hidden") end
end

do
    local _, stage = build_full_mock_root()
    local team = stage:GetChild("TeamFront")
    local enemy = stage:GetChild("OfferFront")
    local board = {
        player = {{uid = 1, art_id = "cricket", attack = 5, health = 2, level = 1},
            {uid = 2, art_id = "ant", attack = 3, health = 3, level = 1}},
        enemy = {{uid = 3, art_id = "pig", attack = 3, health = 1, level = 1}},
    }
    local drawn
    local pool = {
        begin_frame = function() drawn = {} end,
        place = function(tag, art_id) drawn[tag] = art_id end,
    }
    local vm = {battle = {active = true, board = board}}
    ui_battle.render(stage, pool, vm)
    eq(drawn.bu_enemy_3, "pig", "opposing occupied slot draws its own pet")
    eq(drawn.bu_enemy_2, nil, "missing opposing slot never draws the allied pet")
    eq(enemy:GetChild("Offer2").visible, false, "missing opposing slot hides its stat badges")

    board.player = {{uid = 4, art_id = "zombie_cricket", attack = 1, health = 1, level = 1}}
    board.enemy = {}
    ui_battle.render(stage, pool, vm)
    eq(drawn.bu_player_4, "zombie_cricket", "surviving summon renders for its owner")
    eq(drawn.bu_enemy_4, nil, "surviving summon is not duplicated onto the emptied board")
    eq(team:GetChild("Team1").visible, true, "surviving summon keeps its own badges")
    eq(enemy:GetChild("Offer1").visible, false, "last opposing slot no longer shows badges after KO")
end

do
    local sprites = {}
    for i, name in ipairs({"Rim", "Fill", "Lobe1", "Lobe2", "Lobe3", "Lobe4", "Lobe5", "Lobe6"}) do
        local sprite = make_node(name, i, -i, 90 + i, 50 - i)
        function sprite:GetAnchoredPosition() return self.x, self.y end
        function sprite:GetSizeDelta() return self.w, self.h end
        sprite:SetImage(Enum.ImageSource.StaticReference, i <= 2 and 100001 or 100002)
        sprite.imageColor = common.hex("#99734D")
        sprites[i] = sprite
    end
    local road = make_node("RoadLower", 0, -138, 1280, 108, sprites)
    local sign_post = make_node("SignBattlePost", 282, 106, 14, 46)
    local sign_board = make_node("SignBattleBoard", 282, 137, 94, 36)
    for _, sn in ipairs({sign_post, sign_board}) do
        function sn:GetAnchoredPosition() return self.x, self.y end
        function sn:GetSizeDelta() return self.w, self.h end
        sn:SetImage(Enum.ImageSource.StaticReference, 100001)
        sn.imageColor = common.hex("#E08C38")
        sn.rot_z = sn.name == "SignBattleBoard" and -6 or 0
        function sn:SetLocalRotation(_, _, rz) self.rot_z = rz end
    end
    local bush_l = make_node("BottomBushL", -380, -242, 520, 86)
    local bush_m = make_node("BottomBushM", 0, -246, 520, 82)
    local bush_r = make_node("BottomBushR", 380, -242, 520, 86)
    local scene = make_node("SceneBg", 0, 0, 1280, 720, {road, sign_post, sign_board, bush_l, bush_m, bush_r})
    local get_child = scene.GetChild
    scene.GetChild = function(self, name)
        local child = get_child(self, name)
        return setmetatable({}, {__index = child})
    end
    local stage = make_node("Stage", 0, 0, 1280, 720, {scene})
    local matchup = {opponent_seat = 8, hud_snapshot = {mode = "solo_room"}}
    local function is_original(sprite, i)
        return sprite.x == i and sprite.y == -i and sprite.w == 90 + i and sprite.h == 50 - i
            and sprite.imageId == (i <= 2 and 100001 or 100002) and sprite.imageColor == common.hex("#99734D")
    end
    common.set_meadow_mode(stage, "battle", false, matchup)
    eq(sprites[1].x, 450, "an opponent seat applies a real second battle environment")
    eq(sprites[5].imageId, 105071, "split-biome battle uses verified 105071 faceted rock monolith")
    eq(sign_board.imageId, 105071, "split-biome battle repurposes SignBattleBoard as foreground rock crag")
    eq(sign_post.x, 0, "split-biome battle repurposes SignBattlePost as center biome seam")
    eq(bush_l.imageId, 100001, "battle repurposes BottomBushL as left mowed grass band")
    eq(bush_l.x, -440, "split-biome battle confines left mowed stripe to left half")
    local original_canvas = game.GetUICanvasSize
    game.GetUICanvasSize = function() return 1280, 960 end
    common.set_meadow_mode(stage, "battle", false, matchup, true)
    assert(sprites[1].h / 2 >= 480, "the battle sky covers the taller viewport")
    assert(sprites[2].y - sprites[2].h / 2 <= -480, "the opponent ground reaches the lower edge")
    eq(sprites[2].y + sprites[2].h / 2, 22, "the opponent horizon stays at its original height")
    game.GetUICanvasSize = original_canvas
    common.set_meadow_mode(stage, "battle", false, matchup, true)
    eq(sprites[1].h, 760, "resizing back to 16:9 restores the original sky")
    common.set_meadow_mode(stage, "shop", false, matchup)
    assert(road.visible, "returning to the shop needs the original shelf road")
    for i, sprite in ipairs(sprites) do
        assert(is_original(sprite, i), "the shop must restore every road sprite despite a different handle wrapper")
    end
    eq(sign_post.x, 282, "returning to shop restores SignBattlePost x")
    eq(sign_board.x, 282, "returning to shop restores SignBattleBoard x")
    eq(sign_board.imageId, 100001, "returning to shop restores SignBattleBoard rect sprite")
    eq(sign_board.rot_z, -6, "returning to shop restores SignBattleBoard -6 deg tilt")
    eq(bush_l.imageId, 105137, "returning to shop restores BottomBushL jagged tuft sprite")
    common.set_meadow_mode(stage, "battle", false, matchup)
    eq(sprites[1].x, 450, "the opposing environment still applies on later admissions")
    common.set_meadow_mode(stage, "lobby", false, matchup)
    assert(not road.visible and is_original(sprites[1], 1), "the next lobby or resume loses the past opponent environment")
    assert(not sign_board.visible and sign_board.rot_z == -6 and not bush_l.visible,
        "lobby restores and hides SignBattleBoard and BottomBushL cleanly")
end

do
    local title, scrim = make_node("ModalTitle"), make_node("Scrim")
    local blocker = make_node("ScrimHit")
    local curtain = make_node("CurtainTop")
    local ov = make_node("Overlays", 0, 0, 1280, 720, {title, scrim, blocker, curtain, make_node("CurtainBottom")})
    local second = make_node("Stage2", 0, 0, 1280, 720, {ov})
    scrim:SetVisible(false)
    ui_overlays.render_curtain(second, 0.5, true, true)
    eq(title.visible, true, "closing genuine naming retains the words that were just submitted")
    eq(scrim.visible, false, "naming meadow stays undimmed as the cloth closes")
    eq(curtain.visible, true, "the closing cloth paints above the retained page")
    eq(blocker.active, true, "the cloth consumes underlying input immediately")

    scrim:SetVisible(true)
    ui_overlays.render_curtain(second, 0.5, true, false)
    eq(title.visible, false, "direct shop admission cannot revive a parked naming title")
    eq(scrim.visible, false, "direct shop admission cannot revive a parked modal scrim")
    eq(blocker.active, true, "direct shop admission still blocks the outgoing shop")
end

local function split_overlay_stage(stage, id)
    local groups = {}
    for _, name in ipairs({"SettlementFront", "BattleMenu", "PetpediaFront", "Overlays", "StandingsTable"}) do
        groups[#groups + 1], stage.children[name] = stage:GetChild(name), nil
    end
    local second = make_node("Stage2", 0, 0, 1280, 720, groups)
    second.id = id
    local codex = second:GetChild("PetpediaFront")
    local tabs = make_node("CodexTabs")
    local grid = make_node("CodexGrid")
    for _, name in ipairs({"TabAllHit", "CardHit7", "CardHit8", "Lv1Hit", "Lv2Hit", "Lv3Hit"}) do
        codex.children[name] = make_node(name)
    end
    for tier = 0, 6 do
        local name = "TierDie" .. tier .. "Hit"
        codex.children[name] = make_node(name)
    end
    for name, child in pairs(codex.children) do
        local group = (name == "Heading" or name == "CountBadge" or name:match("^BtnClose")
            or name:match("^Tab") or name:match("^TierDie")) and tabs or grid
        group.children[name] = child
    end
    codex.children = {CodexTabs = tabs, CodexGrid = grid}
    second:GetChild("SettlementFront").children.BtnFastForwardHit = make_node("BtnFastForwardHit")
    return second
end

do
    local second, root_visible, reads, active_root
    local stage, app = mount_turtle_ui(function(primary)
        second = split_overlay_stage(primary, 7001)
        active_root = second
        reads = 0
        return function()
            reads = reads + 1
            if not root_visible then return {} end
            local wrapper = setmetatable({}, {__index = active_root})
            return {{GetChild = function() return wrapper end}}
        end
    end)
    local codex = second:FindChild("PetpediaFront/CodexTabs")
    local late_close = codex:GetChild("BtnCloseHit")
    codex.children.BtnCloseHit = nil
    click(stage, "LobbyFront/BtnCodexHit")
    eq(app.raw.screen, "lobby", "Codex must not replace the lobby without its mounted root")
    eq(stage:GetChild("LobbyFront").visible, true, "the lobby remains visible with the root unavailable")
    root_visible = true
    OnUpdate(0.25)
    click(stage, "LobbyFront/BtnCodexHit")
    eq(app.raw.screen, "lobby", "a missing Codex close hit must leave the lobby usable")
    eq(stage:GetChild("LobbyFront").visible, true, "a missing close hit must not paint a partial Codex")
    local card = second:FindChild("PetpediaFront/CodexGrid/CardHit1")
    eq(#card.listeners.CursorClick, 1, "a missing sibling hit does not duplicate existing handlers")
    local old_add = late_close.AddCursorEventListener
    local failed_click
    late_close.AddCursorEventListener = function(control, event, callback)
        if event == "CursorClick" and not failed_click then
            failed_click = callback
            old_add(control, event, callback)
            error("once-only native listener registration failure")
        end
        return old_add(control, event, callback)
    end
    codex.children.BtnCloseHit = late_close
    OnUpdate(0.25)
    assert(failed_click, "the added listener must hit the injected native registration failure")
    eq(#(late_close.listeners.CursorDown or {}), 0, "failed registration rolls back its earlier listener")
    eq(#(late_close.listeners.CursorClick or {}), 0, "failed registration removes the installed callback")
    OnUpdate(0.25)
    eq(#late_close.listeners.CursorClick, 1, "same Stage2 should retry the late hit")
    eq(#card.listeners.CursorDown, 1, "retry preserves a single existing listener")
    eq(#card.listeners.CursorClick, 1, "retry preserves a single existing click")
    click(stage, "LobbyFront/BtnCodexHit")
    eq(app.raw.screen, "petpedia", "fresh input opens a repaired Codex")
    eq(stage:GetChild("LobbyFront").visible, false, "the opened Codex replaces the lobby projection")
    failed_click()
    eq(app.raw.screen, "petpedia", "queued close from failed registration is ignored")
    click(second, "PetpediaFront/CodexTabs/BtnCloseHit")
    eq(app.raw.screen, "lobby", "Codex close works after late binding")
    local old_reads = reads
    for _ = 1, 300 do OnUpdate(1 / 60) end
    assert(reads - old_reads <= 20, "native root lookup runs at bounded cadence")
    eq(#late_close.listeners.CursorClick, 1, "fresh wrappers with stable native ID do not rebind")
    root_visible = false
    OnUpdate(0.25)
    click(stage, "LobbyFront/BtnCodexHit")
    eq(app.raw.screen, "lobby", "an alive but detached Stage2 cannot accept a Codex transition")
    eq(#late_close.listeners.CursorClick, 0, "detached Stage2 listeners are removed")
    root_visible = true
    OnUpdate(0.25)
    eq(#late_close.listeners.CursorClick, 1, "reattachment restores exactly one click listener")

    local _, replacement_stage = build_full_mock_root()
    local queued_close = late_close.listeners.CursorClick[1]
    second.alive = false
    active_root = split_overlay_stage(replacement_stage, second.id)
    OnUpdate(0.25)
    eq(#late_close.listeners.CursorClick, 0, "old static listener removed on root replacement")
    eq(#second:FindChild("Overlays/BtnCloseHit").listeners.CursorClick, 0, "old dynamic listener removed on root replacement")
    local close = active_root:FindChild("PetpediaFront/CodexTabs/BtnCloseHit")
    eq(#close.listeners.CursorClick, 1, "replacement root binds its own hit once")
    click(stage, "LobbyFront/BtnCodexHit")
    queued_close()
    eq(app.raw.screen, "petpedia", "queued click from destroyed Stage2 is ignored")
    click(active_root, "PetpediaFront/CodexTabs/BtnCloseHit")
    local title = active_root:FindChild("Overlays/ModalTitle")
    local old_write = title.SetAnchoredPosition
    local attempts = 0
    title.SetAnchoredPosition = function(...)
        attempts = attempts + 1
        if attempts == 1 then error("once-only native render failure") end
        return old_write(...)
    end
    click(stage, "LobbyFront/BtnSettingsHit")
    assert(attempts >= 1, "the modal renderer must reach the fault")
    OnUpdate(0.25)
    if app.raw.settings_open then click(active_root, "Overlays/BtnCloseHit") end
    eq(app.raw.settings_open, false, "render failure leaves the lobby usable")
    click(stage, "LobbyFront/BtnSettingsHit")
    eq(app.raw.settings_open, true, "the repaired settings modal opens on fresh input")
    click(active_root, "Overlays/BtnCloseHit")
    eq(app.raw.settings_open, false, "the repaired settings modal can be closed")
    OnDestroy()
end

-- Verify ZERO illegal .imageType writes on 100002..100006 across the entire suite
eq(#illegal_image_type_writes, 0, "NEVER write .imageType on 100002..100006")

print("wave2 aim, battle de-logging, CP3 O4/O5 playback, and scrim alignment tests passed")
