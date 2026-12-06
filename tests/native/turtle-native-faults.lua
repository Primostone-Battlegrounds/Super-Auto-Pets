local cases = {}
local BATTLE = "Stage/ShopFront/BtnBattleHit"
local REROLL = "Stage/ShopFront/BtnRerollHit"
local LOBBY_ARENA = "Stage/LobbyFront/BtnArenaHit"
local OVERLAY = "Stage2/Overlays/"
local CLOSE = OVERLAY .. "BtnCloseHit"
local COMMIT = OVERLAY .. "NameCommitHit"
local CODEX = "Stage/LobbyFront/BtnCodexHit"
local CODEX_CLOSE = "Stage2/PetpediaFront/CodexTabs/BtnCloseHit"
local SETTINGS = "Stage/TopHud/BtnSettingsHit"
local PAUSE = "Stage/BattleFront/BtnPauseHit"

local function mount_overlay(context, omitted)
    local overlay = context:mountOverlay(omitted)
    context:frame(0.3)
    return overlay
end

local function start_arena(new_context, overlay, omitted)
    local context = new_context(7)
    context.env.OnStart()
    if overlay then mount_overlay(context, omitted) end
    context:tap(LOBBY_ARENA)
    context:assertVisible("Stage/ShopFront")
    context:tap("Stage/OfferFront/Offer1/Hit")
    context:tap("Stage/TeamFront/Team1/Hit")
    assert(context.client():view_model().shop.team_size == 1, "buy a pet with actual clicks")
    return context
end

local function gold(context)
    return context.client():view_model().shop.gold
end

local function check_diagnostics(context, query)
    local matches = 0
    for _, line in ipairs(context.logs) do
        if line:find(query, 1, true) then
            assert(line:match("^AUTO_PETS_UI_DIAG op=%d+ target=%S+ phase=%S+ missing=%S+ stage2=%S+ retry=%d+ bind=%S+ reason=%S+$"),
                "diagnostic must be one structured line")
            matches = matches + 1
        end
    end
    assert(matches == 1, "fault diagnostic must be emitted and rate-limited: " .. query)
end

local function reroll(context, error_message)
    local before = gold(context)
    local hit, failure = pcall(context.tap, context, REROLL)
    local cost = before - gold(context)
    assert(hit and cost == 1, error_message
        .. (hit and "" or " (" .. tostring(failure) .. ")")
        .. "\n" .. table.concat(context.logs, "\n"))
    return cost
end

local function cancel_picker(context)
    context:assertVisible(OVERLAY .. "ModalTitle")
    context:tap(CLOSE)
    local cancelled = context.client():team_name_picker() == nil and not context:isVisible(OVERLAY .. "ModalTitle")
    assert(cancelled, "cancelling naming must remove the modal and release the shop")
    context:target(BATTLE)
    return cancelled
end

local function close_settings(context)
    context:assertVisible(OVERLAY .. "ModalTitle")
    context:tap(CLOSE)
    local closed = context.client().settings_open == false and not context:isVisible(OVERLAY .. "ModalTitle")
    assert(closed, "visible settings close must release the shop")
    context:target(REROLL)
    return closed
end

function cases.FI01(new_context)
    local context = start_arena(new_context)
    local absent = context:find("Stage2") == nil and context:find("Stage/Overlays") == nil
    assert(absent, "Stage2 must start detached and missing controls must stay missing")
    for _ = 1, 3 do context:tap(BATTLE) end
    local cost = reroll(context, "FI-01: first battle without Stage2 left shop visible but reroll unusable")
    check_diagnostics(context, "phase=mount missing=Stage2 stage2=unavailable")
    mount_overlay(context)
    context:tap(BATTLE)
    local cancelled = cancel_picker(context)
    context.env.OnDestroy()
    return {stage2Absent = absent, rerollCost = cost, cancelledPicker = cancelled}
end

function cases.FI02(new_context)
    local context = start_arena(new_context)
    context:tap(BATTLE)
    local elapsed = 0
    for _ = 1, 8 do
        context:frame(0.25)
        elapsed = elapsed + 0.25
    end
    local cost = reroll(context, "FI-02: late Stage2 must leave a working shop during the delay")
    mount_overlay(context)
    context:tap(BATTLE)
    local cancelled = cancel_picker(context)
    context.env.OnDestroy()
    return {delaySeconds = elapsed, rerollCost = cost, cancelledPicker = cancelled}
end

function cases.FI03(new_context)
    local context = start_arena(new_context, true, {[CODEX_CLOSE] = true})
    assert(context:find(CODEX_CLOSE) == nil, "fault must remove the actual Codex close hit")
    context:tap(BATTLE)
    local cancelled = cancel_picker(context)
    context:tap(SETTINGS)
    local settings_closed = close_settings(context)
    context.env.OnDestroy()
    return {missingPath = CODEX_CLOSE, cancelledPicker = cancelled, settingsClosed = settings_closed}
end

function cases.FI04(new_context)
    local context = start_arena(new_context, true)
    for _ = 1, 3 do
        context.env.OnDisable()
        context.env.OnEnable()
        context.env.OnEnable()
        context:frame(0.3)
    end
    context.env.OnStart()
    context:tap(LOBBY_ARENA)
    local _, max_per_event = context:listenerMetrics()
    assert(max_per_event == 1, "FI-04: repeated startup must not leave duplicate native listeners")
    local count = context:listenerCount(REROLL, "click")
    assert(count == 1, "FI-04: repeated lifecycle registration duplicated the shop click")
    local cost = reroll(context, "FI-04: one real input must charge exactly one reroll")
    context.env.OnDestroy()
    return {clickListeners = count, rerollCost = cost}
end

function cases.FI05(new_context)
    local context = start_arena(new_context, true)
    local old_root = assert(context:find("Stage2"))
    context:tap(SETTINGS)
    context:assertVisible(OVERLAY .. "ModalTitle")
    context:unmountOverlay()
    local replacement = mount_overlay(context)
    local reused = old_root.id == replacement.id and old_root ~= replacement
    assert(reused and not old_root.alive, "fault must replace a destroyed instance with the same native ID")
    if not context.client().settings_open then context:tap(SETTINGS) end
    local count = context:listenerCount(CLOSE, "click")
    assert(count == 1, "FI-05: the reused native ID must have a fresh close listener")
    local closed = close_settings(context)
    context.env.OnDestroy()
    return {reusedId = reused, oldAlive = old_root.alive, newClickListeners = count, settingsClosed = closed}
end

function cases.FI06(new_context)
    local context = start_arena(new_context)
    local operation = "AfterAddCursorEventListener " .. COMMIT
    local throws = 0
    context.faults[operation] = function(event)
        if event == "click" then
            throws = throws + 1
            error("injected failure after native registration", 0)
        end
    end
    mount_overlay(context)
    local failed = context:listenerCount(COMMIT, "click")
    assert(throws == 1 and failed == 0, "FI-06: failed registration must remove the installed callback")
    reroll(context, "FI-06: partial overlay registration must leave the shop functional")
    context.faults[operation] = nil
    context:frame(0.3)
    local count = context:listenerCount(COMMIT, "click")
    assert(count == 1, "FI-06: recovered hit must have exactly one click callback")
    context:tap(BATTLE)
    local cancelled = cancel_picker(context)
    context.env.OnDestroy()
    return {throws = throws, failedClickListeners = failed, recoveredClickListeners = count, cancelledPicker = cancelled}
end

function cases.FI07(new_context)
    local context = start_arena(new_context, true)
    local client = context.client()
    local session = client.session
    context:tap(BATTLE)
    context:tap(OVERLAY .. "SettingsBody/ToggleSoundHit")
    context:tap(OVERLAY .. "SettingsBody/ToggleShakeHit")
    local throws, submitted = 0, nil
    context.faults["SetVisible Stage/BattleFront"] = function(visible)
        if visible and throws == 0 then
            throws = throws + 1
            assert(client.screen == "battle", "fault must run after battle submission")
            submitted = assert(client.battle_ctrl, "fault must observe the already submitted battle")
            error("injected first battle projection failure", 0)
        end
    end
    context:tap(COMMIT)
    local retained = client.session == session and client.screen == "battle"
    assert(throws == 1 and retained, "FI-07: successful battle submission must survive the projection fault")
    context:frame(0.3)
    context:assertVisible("Stage/BattleFront")
    context:tap(PAUSE)
    local paused = client:battle_frame_view_model().paused
    assert(paused == true and client.session == session and client.battle_ctrl == submitted,
        "FI-07: recovered battle pause must work on the originally submitted battle")
    context.env.OnDestroy()
    return {throws = throws, retainedSession = retained, playbackPaused = paused}
end

function cases.FI08(new_context)
    local context = new_context(7)
    context.env.OnStart()
    mount_overlay(context)
    local throws = 0
    local operation = "SetVisible Stage2/PetpediaFront"
    context.faults[operation] = function(visible)
        if visible then
            throws = throws + 1
            error("injected failure midway through Codex projection", 0)
        end
    end
    context:tap(CODEX)
    assert(throws == 1, "FI-08: the requested page must reach the failing platform write")
    for _ = 1, 8 do context:frame(0.25) end
    if context.client().screen == "petpedia" then context:tap(CODEX_CLOSE) end
    local returned = context.client().screen == "lobby" and context:isVisible("Stage/LobbyFront")
    assert(returned, "FI-08: the player must recover from the interrupted page")
    context.faults[operation] = nil
    context:tap(CODEX)
    context:assertVisible("Stage2/PetpediaFront")
    context:tap(CODEX_CLOSE)
    local close_works = context.client().screen == "lobby" and context:isVisible("Stage/LobbyFront")
    assert(close_works, "FI-08: Codex close must work in a fresh interaction")
    context:target(LOBBY_ARENA)
    context.env.OnDestroy()
    return {throws = throws, returnedToLobby = returned, codexCloseWorks = close_works}
end

function cases.FI09(new_context)
    local context = start_arena(new_context, true)
    local operation = "SetAnchoredPosition " .. OVERLAY .. "ModalTitle"
    local throws = 0
    context.faults[operation] = function()
        if context.client():team_name_picker() then
            throws = throws + 1
            error("injected persistent naming projection failure", 0)
        end
    end
    context:tap(BATTLE)
    for _ = 1, 8 do context:frame(0.25) end
    assert(throws > 0, "FI-09: persistent projection fault must reach the active picker")
    local cost = reroll(context, "FI-09: persistent naming failure left no usable recovery route")
    context.faults[operation] = nil
    context:tap(BATTLE)
    local cancelled = cancel_picker(context)
    context.env.OnDestroy()
    return {throws = throws, rerollCost = cost, cancelledPicker = cancelled}
end

function cases.FI10(new_context)
    local context = start_arena(new_context, true)
    local client = context.client()
    context:tap(BATTLE)
    local old, event = context:press(CLOSE)
    local delayed = assert(old.listeners.click[1], "capture native click queued before the overlay was replaced")
    context:unmountOverlay()
    mount_overlay(context)
    if client:team_name_picker() then cancel_picker(context) end
    context:tap(BATTLE)
    local picker, session = assert(client:team_name_picker()), client.session
    delayed(event)
    local retained = client:team_name_picker() == picker and client.session == session
    assert(retained, "FI-10: delayed native callback must not cancel the new picker or change the session")
    local cancelled = cancel_picker(context)
    context.env.OnDestroy()
    return {staleDelivered = 1, pickerRetained = retained, cancelledPicker = cancelled}
end

function cases.FI11(new_context)
    local context = start_arena(new_context, true)
    local target, event = context:press(REROLL)
    local attempts = 0
    context.faults["SetVisible " .. REROLL] = function(visible)
        if visible and attempts == 0 then
            local current_hit = context:target(REROLL)
            assert(current_hit == target, "FI-11: reentrant click must still reach the real shop control")
            attempts = attempts + 1
            context:emit(current_hit, "click", event)
        end
    end
    local before = gold(context)
    context:emit(target, "click", event)
    local cost = before - gold(context)
    assert(attempts == 1 and cost == 1, "FI-11: recursive click during projection must charge exactly one reroll")
    context:assertVisible("Stage/ShopFront")
    context:target(BATTLE)
    context.env.OnDestroy()
    return {reentrantAttempts = attempts, rerollCost = cost}
end

function cases.FI12(new_context)
    local context = start_arena(new_context, true)
    local operation = "AddCursorEventListener " .. CLOSE
    local throws = 0
    context.faults[operation] = function(event)
        if event == "click" and context.client():team_name_picker() then
            throws = throws + 1
            error("injected failed dynamic naming close listener", 0)
        end
    end
    context:tap(BATTLE)
    assert(throws == 1, "FI-12: the naming close callback registration must fail")
    for _ = 1, 8 do context:frame(0.25) end
    if context.client():team_name_picker() then cancel_picker(context) end
    local cost = reroll(context, "FI-12: player must retain a safe shop interaction after close registration fails")
    context.faults[operation] = nil
    context:tap(BATTLE)
    local cancelled = cancel_picker(context)
    context.env.OnDestroy()
    return {throws = throws, rerollCost = cost, cancelledPicker = cancelled}
end

function cases.measure(new_context)
    local context = start_arena(new_context, true)
    local shop = "Stage/ShopFront"
    local before = context.projections[shop]
    reroll(context, "metrics fixture requires one actual reroll")
    local after_action = context.projections[shop]
    local registered, per_event = context:listenerMetrics()
    local root_reads = context.rootReads
    for _ = 1, 120 do context:frame(1 / 60) end
    local idle_draws = context.projections[shop] - after_action
    local idle_reads = context.rootReads - root_reads
    local after_idle, after_max = context:listenerMetrics()
    assert(after_idle == registered and after_max == per_event and per_event == 1,
        "idle updates must preserve a single native listener per control and event")
    assert(after_action - before == 1 and idle_draws == 0,
        "one reroll must project once and an idle shop must not project")
    assert(idle_reads <= 8, "idle root discovery must stay at its bounded cadence")
    context.env.OnDestroy()
    local after_destroy = context:listenerMetrics()
    assert(after_destroy == 0, "destroy must release all native cursor listeners")
    return {
        idleFrames = 120, rerollProjections = after_action - before, idleProjections = idle_draws,
        idleRootReads = idle_reads, liveCursorListeners = registered, maxListenersPerEvent = per_event,
        cursorListenersAfterDestroy = after_destroy,
    }
end

return cases
