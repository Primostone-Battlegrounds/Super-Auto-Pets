-- Entry lifecycle script for AutoPetsTurtleV3 (Turtle Pack v4 native Miliastra UI).
-- Mounted ONLY on root AutoPetsTurtleV3; all heavy engine/art/UI modules are
-- loaded via native require() library scripts and invoked via dot-call facades
-- for 0 scene_check_client errors and 0 warnings.

local client_pkg = require("turtle_client_pkg")
local common = client_pkg.ui_common
local ui_shop = client_pkg.ui_shop
local ui_battle = client_pkg.ui_battle
local ui_overlays = client_pkg.ui_overlays
local ui_online = client_pkg.ui_online

local CLICK = Enum.CursorEventType.CursorClick
local DOWN = Enum.CursorEventType.CursorDown
local UP = Enum.CursorEventType.CursorUp

local root, stage, app, raw_client, pool, audio, online_ctl
local bindings = {}
local standings_open = false
local idle_clock = 0
local drag_src = nil
local food_offset = 0
local last_fb_seq = 0
local feedback_ttl = 0

local function play_feedback_sounds(scr)
    if not app or not audio then return end
    local enabled = raw_client.settings and raw_client.settings.sound_enabled ~= false
    local evs = app.drain_feedback()
    if #evs > 0 then
        last_fb_seq = evs[#evs].seq or (last_fb_seq + 1)
        feedback_ttl = 4.0
    end
    local snd = scr == "shop" and ui_shop.ingest_feedback(evs, nil, {food_offset = food_offset}) or ui_shop.pick_sound(evs)
    if snd then audio.play(snd.staticId or snd.soundKey, enabled) end
end

local function refresh_all()
    if not app or not stage then return end
    local vm = app.view_model()
    local scr = vm.screen

    local bg = stage:GetChild("SceneBg")
    common.set_vis(bg:GetChild("BattleRightBg"), scr == "battle")
    common.set_vis(bg:GetChild("WoodShelfBg"), scr == "shop" or scr == "lobby")
    if scr ~= "battle" then
        stage:SetAnchoredPosition(0, 0)
    end

    common.set_vis(stage:GetChild("LobbyBase"), false)
    common.set_vis(stage:GetChild("LobbyFront"), false)
    common.set_vis(stage:GetChild("UnitBases"), false)
    common.set_vis(stage:GetChild("TeamFront"), false)
    common.set_vis(stage:GetChild("OfferFront"), false)
    common.set_vis(stage:GetChild("ShopFront"), false)
    common.set_vis(stage:GetChild("BattleFront"), false)
    common.set_vis(stage:GetChild("SettlementBase"), false)
    common.set_vis(stage:GetChild("SettlementFront"), false)
    common.set_vis(stage:GetChild("PetpediaBase"), false)
    common.set_vis(stage:GetChild("PetpediaFront"), false)

    if scr ~= "shop" then
        ui_shop.reset_juice(pool, stage)
    end
    ui_shop.render_hud(stage, vm)

    if scr == "lobby" then
        ui_overlays.render_lobby(stage, pool, vm, idle_clock, online_ctl and online_ctl.lobby_view() or nil)
    elseif scr == "shop" then
        if vm.last_feedback and (vm.last_feedback.seq or 0) > last_fb_seq then
            last_fb_seq = vm.last_feedback.seq
            feedback_ttl = 4.0
        end
        ui_shop.render(stage, pool, vm, {food_offset = food_offset, show_fb = feedback_ttl > 0})
    elseif scr == "battle" then
        ui_battle.render(stage, pool, vm, raw_client.pet_index, idle_clock)
    elseif scr == "settlement" then
        ui_overlays.render_settlement(stage, pool, vm)
    elseif scr == "petpedia" then
        ui_overlays.render_petpedia(stage, pool, vm)
    end

    ui_overlays.render_overlays(stage, vm, standings_open)
    play_feedback_sounds(scr)
end

local function bind_ev(node, ev_type, fn)
    if not node then return end
    node:AddCursorEventListener(ev_type, fn)
    bindings[#bindings + 1] = {node, ev_type, fn}
end

local function on_click(path, fn)
    bind_ev(stage:FindChild(path), CLICK, function()
        fn()
        refresh_all()
    end)
end

local function wire_shop_slot(path, kind, idx)
    local hit = stage:FindChild(path)
    local function real_idx()
        return kind == "food" and (food_offset + idx) or idx
    end
    bind_ev(hit, DOWN, function()
        if raw_client and raw_client.screen == "shop" then
            drag_src = {kind = kind, index = real_idx()}
        end
    end)
    bind_ev(hit, UP, function()
        if raw_client and raw_client.screen == "shop" and drag_src then
            local ri = real_idx()
            if drag_src.kind ~= kind or drag_src.index ~= ri then
                app.drop_shop_item(drag_src.kind, drag_src.index, kind, ri)
                drag_src = nil
                refresh_all()
                return
            end
        end
        drag_src = nil
    end)
    bind_ev(hit, CLICK, function()
        if not raw_client or raw_client.screen ~= "shop" then return end
        local ok, tag = app.click_shop_slot(kind, real_idx())
        if ok and tag == "selected" then
            audio.play("select", raw_client.settings.sound_enabled)
        elseif ok and tag == "deselected" then
            audio.play("cancel", raw_client.settings.sound_enabled)
        end
        refresh_all()
    end)
end

local function wire_all()
    -- Lobby
    on_click("LobbyFront/BtnRoomHit", function()
        if online_ctl then online_ctl.request_mode("room")
        else standings_open = false; food_offset = 0; app.start_mode("room") end
    end)
    on_click("LobbyFront/BtnArenaHit", function() standings_open = false; food_offset = 0; app.start_mode("arena") end)
    on_click("LobbyFront/BtnDuelHit", function()
        if online_ctl then online_ctl.request_mode("duel")
        else standings_open = false; food_offset = 0; app.start_mode("duel") end
    end)
    on_click("LobbyFront/BtnContinueHit", function()
        if online_ctl then online_ctl.handle_continue_or_cancel()
        elseif app.can_continue() then app.continue_match() end
    end)
    on_click("LobbyFront/BtnCodexHit", function()
        app.open_petpedia({category = "pets", tier = 0, page_size = 6, page = 1})
    end)
    on_click("LobbyFront/BtnGuideHit", function() app.toggle_guide(true) end)
    on_click("LobbyFront/BtnSettingsHit", function() app.open_settings() end)

    -- Top HUD
    on_click("TopHud/BtnStandingsHit", function() standings_open = not standings_open end)
    on_click("TopHud/BtnCodexHit", function()
        standings_open = false
        app.open_petpedia({category = "pets", tier = 0, page_size = 6, page = 1})
    end)
    on_click("TopHud/BtnSettingsHit", function() standings_open = false; app.open_settings() end)
    on_click("TopHud/BtnLobbyHit", function() standings_open = false; app.return_to_lobby() end)

    -- Shop slots (click + drag-drop)
    for i = 1, 5 do
        wire_shop_slot("TeamFront/Team" .. i .. "/Hit", "team", i)
        wire_shop_slot("OfferFront/Offer" .. i .. "/Hit", "pet", i)
    end
    for i = 1, 2 do
        wire_shop_slot("OfferFront/Food" .. i .. "/Hit", "food", i)
    end
    wire_shop_slot("OfferFront/Reward1/Hit", "reward", 1)

    -- Shop Dock CTAs
    on_click("ShopFront/BtnFoodNextHit", function()
        local vm = app.view_model()
        local total = vm.shop and #(vm.shop.foods or {}) or 0
        if total > 2 then
            food_offset = (food_offset + 2) % total
        else
            food_offset = 0
        end
    end)
    on_click("ShopFront/BtnRerollHit", function() food_offset = 0; app.reroll() end)
    on_click("ShopFront/BtnFreezeHit", function()
        local sel = raw_client.shop_ctrl and raw_client.shop_ctrl.selection
        if sel and (sel.kind == "pet" or sel.kind == "food" or sel.kind == "reward") then
            app.toggle_freeze(sel.kind, sel.index)
        end
    end)
    on_click("ShopFront/BtnSellHit", function()
        local sel = raw_client.shop_ctrl and raw_client.shop_ctrl.selection
        if sel and sel.kind == "team" then
            app.sell_pet(sel.index)
        end
    end)
    on_click("ShopFront/BtnBattleHit", function()
        standings_open = false
        app.submit_turn()
    end)

    -- Battle Playback
    on_click("BattleFront/BtnPrevHit", function() app.step_battle_prev() end)
    on_click("BattleFront/BtnPauseHit", function() app.toggle_battle_pause() end)
    on_click("BattleFront/BtnNextHit", function() app.step_battle_next() end)
    on_click("BattleFront/BtnSpeedHit", function()
        local cur = raw_client.battle_ctrl and raw_client.battle_ctrl.speed or 1
        local nxt = cur == 1 and 2 or cur == 2 and 3 or 1
        app.set_battle_speed(nxt)
    end)
    on_click("BattleFront/BtnSkipHit", function() app.skip_battle() end)

    -- Settlement
    on_click("SettlementFront/BtnReplayHit", function() app.replay_battle() end)
    on_click("SettlementFront/BtnNextRoundHit", function()
        food_offset = 0
        local st = raw_client.last_settlement
        if st and st.authority == "server" then
            if st.ended then app.return_to_lobby()
            elseif st.can_next_round then app.next_round()
            elseif online_ctl then online_ctl.sync() end
        elseif st and st.can_next_round then app.next_round()
        elseif st and st.can_fast_forward then app.fast_forward_room()
        else app.restart() end
    end)
    on_click("SettlementFront/BtnToLobbyHit", function() app.return_to_lobby() end)

    -- Petpedia Codex
    on_click("PetpediaFront/BtnCloseHit", function() app.close_petpedia() end)
    on_click("PetpediaFront/TabPetsHit", function() app.set_petpedia_filter({category = "pets", tier = 0, page_size = 6, page = 1}) end)
    on_click("PetpediaFront/TabRareHit", function() app.set_petpedia_filter({category = "rare", tier = 0, page_size = 6, page = 1}) end)
    on_click("PetpediaFront/TabTokensHit", function() app.set_petpedia_filter({category = "tokens", tier = 0, page_size = 6, page = 1}) end)
    on_click("PetpediaFront/TabFoodsHit", function() app.set_petpedia_filter({category = "foods", tier = 0, page_size = 6, page = 1}) end)
    on_click("PetpediaFront/TabPerksHit", function() app.set_petpedia_filter({category = "perks", tier = 0, page_size = 6, page = 1}) end)
    on_click("PetpediaFront/BtnTierFilterHit", function()
        local cur = raw_client.petpedia_state.tier or 0
        local nxt = cur >= 6 and 0 or (cur + 1)
        app.set_petpedia_filter({category = "pets", tier = nxt, page_size = 6, page = 1})
    end)
    on_click("PetpediaFront/BtnPrevPageHit", function()
        local p = raw_client.petpedia_state.page or 1
        if p > 1 then app.set_petpedia_filter({page = p - 1}) end
    end)
    on_click("PetpediaFront/BtnNextPageHit", function()
        local vm = app.view_model()
        local p = raw_client.petpedia_state.page or 1
        if vm.petpedia and p < vm.petpedia.total_pages then
            app.set_petpedia_filter({page = p + 1})
        end
    end)
    for i = 1, 6 do
        on_click("PetpediaFront/CardHit" .. i, function()
            local vm = app.view_model()
            local it = vm.petpedia and vm.petpedia.items and vm.petpedia.items[i]
            if it then app.select_petpedia_item(it.id, it.art_kind) end
        end)
    end

    -- Overlays
    on_click("Overlays/BtnCloseHit", function()
        standings_open = false
        app.close_settings()
        app.toggle_guide(false)
    end)
    on_click("Overlays/SettingsBody/ToggleSoundHit", function()
        app.update_settings({sound_enabled = not raw_client.settings.sound_enabled})
    end)
    on_click("Overlays/SettingsBody/ToggleShakeHit", function()
        app.update_settings({screen_shake = not raw_client.settings.screen_shake})
    end)
    on_click("Overlays/SettingsBody/ToggleSpeedHit", function()
        local sp = raw_client.settings.default_speed or 1
        app.update_settings({default_speed = sp == 1 and 2 or sp == 2 and 3 or 1})
    end)
    on_click("Overlays/SettingsBody/ToggleTipsHit", function()
        app.update_settings({beginner_tips = not raw_client.settings.beginner_tips})
    end)
end

local STRETCH_PLATES = {
    "LobbyBase/TitleShadow", "LobbyBase/TitleBoard",
    "SettlementBase/CardRim", "SettlementBase/CardPaper", "SettlementBase/Showcase",
    "PetpediaBase/BookRim", "PetpediaBase/BookPaper", "PetpediaBase/DetailStage",
    "PetpediaBase/Card1", "PetpediaBase/Card2", "PetpediaBase/Card3",
    "PetpediaBase/Card4", "PetpediaBase/Card5", "PetpediaBase/Card6",
    "TopHud/GoldBg", "TopHud/LivesBg", "TopHud/WinsBg", "TopHud/RoundBg",
    "TopHud/BtnStandingsBg", "TopHud/BtnCodexBg", "TopHud/BtnSettingsBg", "TopHud/BtnLobbyBg",
    "LobbyFront/BtnRoomBg", "LobbyFront/BtnArenaBg", "LobbyFront/BtnDuelBg", "LobbyFront/BtnContinueBg",
    "LobbyFront/BtnCodexBg", "LobbyFront/BtnGuideBg", "LobbyFront/BtnSettingsBg",
    "ShopFront/Tooltip/Paper", "ShopFront/BtnRerollBg", "ShopFront/BtnFreezeBg", "ShopFront/BtnSellBg", "ShopFront/BtnBattleBg",
    "BattleFront/PlayBg", "BattleFront/EventBg",
    "SettlementFront/SelfRowBg", "SettlementFront/BtnReplayBg", "SettlementFront/BtnNextRoundBg", "SettlementFront/BtnToLobbyBg",
    "PetpediaFront/BtnCloseBg", "Overlays/ModalPaper", "Overlays/BtnCloseBg",
    "UnitBases/FoodFrame1", "UnitBases/FoodFrame2", "UnitBases/FoodPaper1", "UnitBases/FoodPaper2",
    "UnitBases/OfferPaper1", "UnitBases/OfferPaper2", "UnitBases/OfferPaper3", "UnitBases/OfferPaper4", "UnitBases/OfferPaper5",
    "UnitBases/RewardFrame", "UnitBases/RewardPaper",
}

local function apply_9slice_plates()
    local stretch = Enum.ImageType.Stretch
    for _, path in ipairs(STRETCH_PLATES) do
        local node = stage:FindChild(path)
        if node then
            pcall(function() node.imageType = stretch end)
        end
    end
end

function OnStart()
    root = script.object
    stage = root:GetChild("Stage")
    apply_9slice_plates()
    local seed = math.tointeger(script:GetParam("seed")) or 7
    app = client_pkg.create_client({seed = seed, auto_enter_settlement = true})
    raw_client = app.raw
    app.set_petpedia_filter({category = "pets", tier = 0, page_size = 6, page = 1})
    pool = common.new_portrait_pool(stage, raw_client.art)
    audio = common.new_audio()
    if ui_online and client_pkg.online_bridge then
        online_ctl = ui_online.create({
            script = script,
            online_bridge_mod = client_pkg.online_bridge,
            app = app,
            raw_client = raw_client,
            on_mode_enter = function() standings_open = false; food_offset = 0 end,
            on_refresh = refresh_all,
        })
    end
    wire_all()
    refresh_all()
    script:EnableUpdate(true)
end

function OnEnable()
    if app and stage then
        refresh_all()
        script:EnableUpdate(true)
    end
end

function OnDisable()
    if audio then audio.stop() end
    ui_shop.reset_juice(pool, stage)
    drag_src = nil
    script:EnableUpdate(false)
end

function OnUpdate(dt)
    local delta = math.max(0, dt or 0)
    idle_clock = idle_clock + delta
    if audio then audio.tick(delta) end
    if online_ctl then online_ctl.update(delta) end
    if not app or not stage then return end

    if raw_client.screen == "battle" then
        local prev_scr = raw_client.screen
        app.update(delta)
        local vm = app.view_model()
        if vm.battle and vm.battle.sound_cue then
            audio.play(vm.battle.sound_cue.soundKey or vm.battle.sound_cue.staticId, raw_client.settings.sound_enabled)
        end
        if raw_client.screen ~= prev_scr then
            refresh_all()
        else
            ui_battle.render(stage, pool, vm, raw_client.pet_index, idle_clock)
        end
    elseif raw_client.screen == "shop" then
        if ui_shop.has_active_juice() then
            ui_shop.tick_juice(stage, pool, nil, delta)
        end
        if feedback_ttl > 0 then
            feedback_ttl = feedback_ttl - delta
            if feedback_ttl <= 0 then
                feedback_ttl = 0
                local vm = app.view_model()
                ui_shop.render(stage, pool, vm, {food_offset = food_offset, show_fb = false})
            end
        end
    elseif raw_client.screen == "lobby" then
        ui_overlays.animate_lobby(pool, idle_clock)
    end
end

function OnDestroy()
    OnDisable()
    if online_ctl then online_ctl.destroy() end
    for _, b in ipairs(bindings) do
        if b[1] and b[1].alive then
            pcall(function() b[1]:RemoveCursorEventListener(b[2], b[3]) end)
        end
    end
    bindings = {}
    if pool then pool.clear_all() end
    app, raw_client, pool, audio, online_ctl, stage, root = nil, nil, nil, nil, nil, nil, nil
end
