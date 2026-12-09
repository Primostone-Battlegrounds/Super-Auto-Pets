local cases = {}
local BATTLE = "Stage/ShopFront/BtnBattleHit"
local REROLL = "Stage/ShopFront/BtnRerollHit"
local LOBBY_ARENA = "Stage/LobbyFront/BtnArenaHit"
local LOBBY_ROOM = "Stage/LobbyFront/BtnRoomHit"
local RETURN_LOBBY = "Stage/TopHud/BtnLobbyHit"
local OVERLAY = "Stage2/Overlays/"
local CLOSE = OVERLAY .. "BtnCloseHit"
local CONFIRM = OVERLAY .. "BtnConfirmHit"
local COMMIT = OVERLAY .. "NameCommitHit"
local PREFIX = OVERLAY .. "SettingsBody/ToggleSoundHit"
local SUFFIX = OVERLAY .. "SettingsBody/ToggleShakeHit"
local CODEX = "Stage/LobbyFront/BtnCodexHit"
local CODEX_CLOSE = "Stage2/PetpediaFront/CodexTabs/BtnCloseHit"
local SETTINGS = "Stage/TopHud/BtnSettingsHit"
local PAUSE = "Stage/BattleFront/BtnPauseHit"
local CODEX_HEADING = "Stage2/PetpediaFront/CodexTabs/Heading"

local function role(context, view, logical_path)
    return assert(context:rolePath(view, logical_path), "unknown authored role " .. view .. ":" .. logical_path)
end

local function tap(context, logical_path)
    context:tap(role(context, context.client().screen, logical_path))
end

local function choose_name(context)
    tap(context, OVERLAY .. "SettingsBody/ToggleSoundHit")
    tap(context, OVERLAY .. "SettingsBody/ToggleShakeHit")
end

local function start_arena(new_context, omit_view, omit_role)
    local context = new_context(7, omit_view, omit_role)
    context.env.OnStart()
    tap(context, LOBBY_ARENA)
    context:assertVisible(role(context, "shop", REROLL))
    tap(context, "Stage/OfferFront/Offer1/Hit")
    tap(context, "Stage/TeamFront/Team1/Hit")
    assert(context.client():view_model().shop.team_size == 1, "buy a pet with actual clicks")
    return context
end

local function finish(context)
    context.env.OnDestroy()
    context:assertSingleRoot()
end

local function gold(context)
    return context.client():view_model().shop.gold
end

local function reroll(context, error_message)
    local before = gold(context)
    local hit, failure = pcall(tap, context, REROLL)
    local cost = before - gold(context)
    assert(hit and cost == 1, error_message
        .. (hit and "" or " (" .. tostring(failure) .. ")")
        .. "\n" .. table.concat(context.logs, "\n"))
    return cost
end

local function confirm_picker(context)
    local title = role(context, "shop", OVERLAY .. "ModalTitle")
    context:assertVisible(title)
    choose_name(context)
    tap(context, COMMIT)
    local confirmed = context.client():team_name_picker() == nil and context.client().screen == "battle"
    assert(confirmed, "the recovered naming picker must submit a battle")
    return confirmed
end

local function close_settings(context)
    local title = role(context, "shop", OVERLAY .. "ModalTitle")
    context:assertVisible(title)
    context:tap(role(context, "shop", CLOSE))
    local closed = context.client().settings_open == false and not context:isVisible(title)
    assert(closed, "visible settings close must release the shop")
    context:target(role(context, "shop", REROLL))
    return closed
end

function cases.FI01(new_context)
    local context = start_arena(new_context, "shop", COMMIT)
    local absent = context:find(role(context, "shop", COMMIT)) == nil
    assert(absent, "fault must remove the authored naming confirmation")
    local client, session = context.client(), context.client().session
    for _ = 1, 3 do tap(context, BATTLE) end
    assert(client:team_name_picker() == nil and client.screen == "shop" and client.session == session,
        "FI-01: missing naming confirmation must leave the player in the usable shop without an uncommittable picker")
    local cost = reroll(context, "FI-01: missing naming confirmation must leave one usable shop reroll")
    finish(context)
    local intact = start_arena(new_context)
    tap(intact, BATTLE)
    local confirmed = confirm_picker(intact)
    finish(intact)
    return {confirmationAbsent = absent, rerollCost = cost, confirmedPicker = confirmed}
end

function cases.FI02(new_context)
    local context = start_arena(new_context, "shop", PREFIX)
    assert(not context:find(role(context, "shop", PREFIX)), "fault must remove an authored word hit")
    tap(context, BATTLE)
    for _ = 1, 8 do context:frame(0.25) end
    assert(context.client():team_name_picker() == nil, "FI-02: missing word route must leave a usable shop")
    local cost = reroll(context, "FI-02: missing naming word must leave a working shop after retry")
    finish(context)
    return {wordAbsent = true, delaySeconds = 2, rerollCost = cost}
end

function cases.FI03(new_context)
    local context = start_arena(new_context)
    local close_path = role(context, "petpedia", CODEX_CLOSE)
    local operation = "AddCursorEventListener " .. close_path
    local throws = 0
    context.faults[operation] = function(event)
        if event == "click" and context.client().screen == "petpedia" and throws == 0 then
            throws = 1
            error("injected failure registering the actual Codex close control", 0)
        end
    end
    tap(context, "Stage/TopHud/BtnCodexHit")
    assert(throws == 1, "FI-03: fault must reject the Codex close listener on its own page")
    context.faults[operation] = nil
    context:frame(0.3)
    if context.client().screen == "petpedia" then context:tap(close_path) end
    assert(context.client().screen == "shop", "FI-03: a failed Codex close must allow a return to the source shop")
    tap(context, SETTINGS)
    local settings_closed = close_settings(context)
    tap(context, BATTLE)
    local confirmed = confirm_picker(context)
    finish(context)
    return {faultPath = close_path, throws = throws, returnedToShop = true,
        confirmedPicker = confirmed, settingsClosed = settings_closed}
end

function cases.FI04(new_context)
    local context = start_arena(new_context)
    for _ = 1, 3 do
        context.env.OnDisable()
        context.env.OnEnable()
        context.env.OnEnable()
        context:frame(0.3)
    end
    context.env.OnStart()
    tap(context, LOBBY_ARENA)
    local _, max_per_event = context:listenerMetrics()
    assert(max_per_event == 1, "FI-04: repeated startup must not leave duplicate native listeners")
    local count = context:listenerCount(role(context, "shop", REROLL), "click")
    assert(count == 1, "FI-04: repeated lifecycle registration duplicated the shop click")
    local cost = reroll(context, "FI-04: one real input must charge exactly one reroll")
    finish(context)
    return {clickListeners = count, rerollCost = cost}
end

function cases.FI05(new_context)
    local context = start_arena(new_context)
    local client, session = context.client(), context.client().session
    local commit_path = role(context, "shop", COMMIT)
    tap(context, BATTLE)
    local guarded = not pcall(context.target, context, commit_path)
        and not pcall(context.target, context, role(context, "shop", CLOSE))
    tap(context, PREFIX)
    guarded = guarded and not pcall(context.target, context, commit_path)
    assert(guarded and client:team_name_picker() and client.session == session,
        "FI-05: untouched and partial pickers must guard confirmation and the shared close action")
    tap(context, SUFFIX)
    local target, event = context:press(commit_path)
    local queued_click = assert(target.listeners.click[1])
    context:emit(target, "up", event)
    context:emit(target, "click", event)
    local battle = assert(client.battle_ctrl)
    queued_click(event)
    assert(client.screen == "battle" and client.battle_ctrl == battle and client.session == session,
        "FI-05: a queued duplicate confirmation must retain the first battle")
    finish(context)
    return {selectionGuarded = true, confirmSubmittedBattle = true, duplicateIgnored = true}
end

function cases.FI06(new_context)
    local context = start_arena(new_context)
    local commit = role(context, "shop", COMMIT)
    local operation = "AfterAddCursorEventListener " .. commit
    local throws = 0
    tap(context, BATTLE)
    tap(context, OVERLAY .. "SettingsBody/ToggleSoundHit")
    assert(not pcall(context.target, context, commit), "naming confirmation cannot be hit before both words are chosen")
    context.faults[operation] = function(event)
        if event == "click" and throws == 0 then
            throws = throws + 1
            error("injected failure after native registration", 0)
        end
    end
    tap(context, OVERLAY .. "SettingsBody/ToggleShakeHit")
    local failed = context:listenerCount(commit, "click")
    assert(throws == 1 and failed == 0, "FI-06: failed registration must remove the installed callback")
    reroll(context, "FI-06: partial overlay registration must leave the shop functional")
    context.faults[operation] = nil
    tap(context, BATTLE)
    choose_name(context)
    local count = context:listenerCount(commit, "click")
    assert(count == 1, "FI-06: recovered hit must have exactly one click callback")
    local confirmed = confirm_picker(context)
    finish(context)
    return {throws = throws, failedClickListeners = failed, recoveredClickListeners = count, confirmedPicker = confirmed}
end

function cases.FI07(new_context)
    local context = start_arena(new_context)
    local client = context.client()
    local session = client.session
    tap(context, BATTLE)
    choose_name(context)
    local throws, submitted = 0, nil
    context.faults["SetVisible " .. role(context, "battle", PAUSE)] = function(visible)
        if not visible and client.screen == "battle" and throws == 0 then
            throws = throws + 1
            submitted = assert(client.battle_ctrl, "fault must observe the already submitted battle")
            error("injected first battle projection failure", 0)
        end
    end
    context:tap(role(context, "shop", COMMIT))
    context:frame(0.15)
    context:frame(0.02)
    local retained = client.session == session and client.screen == "battle"
    assert(throws == 1 and retained, "FI-07: successful battle submission must survive the projection fault")
    local pause_hit = role(context, "battle", PAUSE)
    for _ = 1, 100 do
        if context:find(pause_hit).active then break end
        context:frame(0.05)
    end
    tap(context, PAUSE)
    local paused = client:battle_frame_view_model().paused
    assert(paused == true and client.session == session and client.battle_ctrl == submitted,
        "FI-07: recovered battle pause must work on the originally submitted battle")
    finish(context)
    return {throws = throws, retainedSession = retained, playbackPaused = paused}
end

function cases.FI08(new_context)
    local context = new_context(7)
    context.env.OnStart()
    local page = role(context, "petpedia", CODEX_HEADING)
    local close = role(context, "petpedia", CODEX_CLOSE)
    local arena = role(context, "lobby", LOBBY_ARENA)
    local throws = 0
    local operation = "SetVisible " .. page
    context.faults[operation] = function(visible)
        if visible and context.client().screen == "petpedia" then
            throws = throws + 1
            error("injected failure midway through Codex projection", 0)
        end
    end
    tap(context, CODEX)
    assert(throws == 1, "FI-08: the requested page must reach the failing platform write")
    for _ = 1, 8 do context:frame(0.25) end
    if context.client().screen == "petpedia" then context:tap(close) end
    local returned = context.client().screen == "lobby" and context:isVisible(arena)
    assert(returned, "FI-08: the player must recover from the interrupted page")
    context.faults[operation] = nil
    tap(context, CODEX)
    context:assertVisible(page)
    context:tap(close)
    local close_works = context.client().screen == "lobby" and context:isVisible(arena)
    assert(close_works, "FI-08: Codex close must work in a fresh interaction")
    context:target(arena)
    finish(context)
    return {throws = throws, returnedToLobby = returned, codexCloseWorks = close_works}
end

function cases.FI09(new_context)
    local context = start_arena(new_context)
    local operation = "SetAnchoredPosition " .. role(context, "shop", OVERLAY .. "ModalTitle")
    local throws = 0
    context.faults[operation] = function()
        if context.client():team_name_picker() then
            throws = throws + 1
            error("injected persistent naming projection failure", 0)
        end
    end
    tap(context, BATTLE)
    for _ = 1, 8 do context:frame(0.25) end
    assert(throws > 0, "FI-09: persistent projection fault must reach the active picker")
    local cost = reroll(context, "FI-09: persistent naming failure left no usable recovery route")
    context.faults[operation] = nil
    tap(context, BATTLE)
    local confirmed = confirm_picker(context)
    finish(context)
    return {throws = throws, rerollCost = cost, confirmedPicker = confirmed}
end

function cases.FI10(new_context)
    local context = new_context(7)
    context.env.OnStart()
    local client = context.client()
    tap(context, CODEX)
    local physical_close = role(context, "petpedia", CODEX_CLOSE)
    local card_path = role(context, "petpedia", "Stage2/PetpediaFront/CodexGrid/CardLabel4")
    local card = context:assertVisible(card_path)
    assert(type(card.text) == "string" and card.text ~= "", "Codex must project live card text before leaving")
    local old, event = context:press(physical_close)
    local delayed = assert(old.listeners.click[1], "capture a queued click from the visible Codex control")
    context:tap(physical_close)
    assert(client.screen == "lobby", "Codex must return to its actual source before opening a new page")
    tap(context, LOBBY_ARENA)
    tap(context, "Stage/OfferFront/Offer1/Hit")
    tap(context, "Stage/TeamFront/Team1/Hit")
    tap(context, BATTLE)
    local picker, session = assert(client:team_name_picker()), client.session
    local title = role(context, "shop", OVERLAY .. "ModalTitle")
    context:assertVisible(title)
    delayed(event)
    local retained = client:team_name_picker() == picker and client.session == session
        and client.screen == "shop" and context:isVisible(title)
    assert(retained, "FI-10: a Codex callback queued before the page changed must keep the new shop naming view and session")
    assert(not context:isVisible(card_path), "FI-10: the old Codex card projection must be physically hidden in shop naming")
    local confirmed = confirm_picker(context)
    finish(context)
    return {staleDelivered = 1, pickerRetained = retained, confirmedPicker = confirmed, priorProjectionHidden = true}
end

function cases.FI11(new_context)
    local context = start_arena(new_context)
    local reroll_path = role(context, "shop", REROLL)
    local target, event = context:press(reroll_path)
    local attempts = 0
    context.faults["SetText " .. role(context, "shop", "Stage/TopHud/GoldVal")] = function()
        if attempts == 0 then
            local current_hit = context:target(reroll_path)
            assert(current_hit == target, "FI-11: reentrant click must still reach the real shop control")
            attempts = attempts + 1
            context:emit(current_hit, "click", event)
        end
    end
    local before = gold(context)
    context:emit(target, "click", event)
    local cost = before - gold(context)
    assert(attempts == 1 and cost == 1, "FI-11: recursive click during projection must charge exactly one reroll")
    context:assertVisible(reroll_path)
    context:target(role(context, "shop", BATTLE))
    finish(context)
    return {reentrantAttempts = attempts, rerollCost = cost}
end

function cases.FI12(new_context)
    local context = start_arena(new_context)
    local operation = "AddCursorEventListener " .. role(context, "shop", SUFFIX)
    local throws = 0
    context.faults[operation] = function(event)
        if event == "click" and context.client():team_name_picker() then
            throws = throws + 1
            error("injected failed naming word listener", 0)
        end
    end
    tap(context, BATTLE)
    for _ = 1, 8 do context:frame(0.25) end
    assert(throws > 0 and not context.client():team_name_picker(), "FI-12: naming word bind failure must recover to shop")
    local cost = reroll(context, "FI-12: a rejected naming word listener must leave a usable shop")
    context.faults[operation] = nil
    tap(context, BATTLE)
    local confirmed = confirm_picker(context)
    finish(context)
    return {throws = throws, rerollCost = cost, confirmedPicker = confirmed}
end

local function hang_arena(context)
    tap(context, RETURN_LOBBY)
    tap(context, "Stage2/BattleMenu/BtnBattleLobbyHit")
    tap(context, CONFIRM)
    assert(context.client().screen == "lobby")
end

function cases.FI13(new_context)
    local context = start_arena(new_context)
    local client = context.client()
    local faults = {
        {package.loaded.turtle_session_adapter, "create", function() return nil, "injected_create_failure" end},
        {package.loaded.turtle_battle_controller, "new", function() error("injected battle controller failure", 0) end},
    }
    local calls = 0
    for _, fault in ipairs(faults) do
        hang_arena(context)
        tap(context, LOBBY_ROOM)
        local session, shop, battle, coach = client.session, client.shop_ctrl, client.battle_ctrl, client.coach
        local seed, feedback = client.next_seed, client.shop_ctrl.last_feedback
        local module, method, reject = fault[1], fault[2], fault[3]
        local original = assert(module[method])
        module[method] = function(...)
            calls = calls + 1
            assert(client.transitioning and client.session == session)
            return reject(...)
        end
        local ok, failure = pcall(tap, context, CONFIRM)
        module[method] = original
        assert(ok, failure)
        assert(client.screen == "lobby" and not client.transitioning and not client.confirm_abandon)
        assert(client.session == session and client.next_seed == seed and client.shop_ctrl == shop)
        assert(client.shop_ctrl.last_feedback == feedback and client.battle_ctrl == battle and client.coach == coach)
        tap(context, LOBBY_ARENA)
        assert(client.screen == "shop" and client.session == session and client:view_model().shop.team_size == 1)
        reroll(context, "FI-13: the original Arena shop must accept a real reroll after a failed mode switch")
    end
    assert(calls == 2)
    finish(context)
    return {faultsInjected = calls, retainedSession = true, usableShop = true}
end

function cases.FI14(new_context)
    local context = start_arena(new_context)
    hang_arena(context)
    local client, original = context.client(), context.client().session
    local room_hit = context:target(role(context, "lobby", LOBBY_ROOM))
    local repeated_mode_click = assert(room_hit.listeners.click[1])
    tap(context, LOBBY_ROOM)
    local first, first_press = context:press(role(context, "lobby", CONFIRM))
    local queued = assert(first.listeners.click[1])
    tap(context, CLOSE)
    tap(context, LOBBY_ROOM)
    local current = assert(client.confirm_abandon)
    queued(first_press)
    assert(client.confirm_abandon == current and client.session == original, "old confirm consumed a replacement prompt")

    local target, event = context:press(role(context, "lobby", CONFIRM))
    local duplicate = assert(target.listeners.click[1])
    local seed = client.next_seed
    assert(not pcall(context.target, context, role(context, "lobby", LOBBY_ROOM)))
    repeated_mode_click()
    assert(client.confirm_abandon == current and client.next_seed == seed)
    context:emit(target, "up", event)
    context:emit(target, "click", event)
    local room = client.session
    duplicate(event)
    repeated_mode_click()
    assert(room ~= original and room.mode == "solo_room" and client.session == room and client.next_seed == seed + 1)
    assert(not client.confirm_abandon and not client.transitioning and client.screen == "shop")
    reroll(context, "FI-14: the new mode must accept shop input after the single committed switch")
    finish(context)
    return {staleConfirmIgnored = true, duplicateConfirmIgnored = true, modeClicksBlocked = true, switches = 1}
end

function cases.measure(new_context)
    local context = start_arena(new_context)
    local shop = role(context, "shop", "Stage/TopHud/GoldVal")
    local before = assert(context.textWrites[shop], "shop balance must be physically projected")
    reroll(context, "metrics fixture requires one actual reroll")
    local after_action = context.textWrites[shop]
    local registered, per_event = context:listenerMetrics()
    local root_reads = context.rootReads
    for _ = 1, 120 do context:frame(1 / 60) end
    local idle_draws = context.textWrites[shop] - after_action
    local idle_reads = context.rootReads - root_reads
    local after_idle, after_max = context:listenerMetrics()
    assert(after_idle == registered and after_max == per_event and per_event == 1,
        "idle updates must preserve a single native listener per control and event")
    assert(after_action - before == 1 and idle_draws == 0,
        "one reroll must project once and an idle shop must not project")
    assert(idle_reads == 0, "idle single-root operation must not discover other roots")
    finish(context)
    local after_destroy = context:listenerMetrics()
    assert(after_destroy == 0, "destroy must release all native cursor listeners")
    return {
        idleFrames = 120, rerollProjections = after_action - before, idleProjections = idle_draws,
        idleRootReads = idle_reads, crossRootCalls = context.crossRootCalls,
        liveCursorListeners = registered, maxListenersPerEvent = per_event,
        cursorListenersAfterDestroy = after_destroy,
    }
end

return cases
