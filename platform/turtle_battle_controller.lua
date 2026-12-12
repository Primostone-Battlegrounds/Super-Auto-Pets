-- Battle playback controller wrapping autopets.juice (1x/2x/3x, pause, step, skip, replay).
local juice = require("autopets.juice")
local petpedia = require("turtle_petpedia")

local controller = {}
controller.__index = controller

local OUTCOME_LABELS = {
    win = "战斗胜利",
    loss = "战斗落败",
    draw = "势均力敌，平局",
    bye = "本轮轮空，免战晋级",
}

local FLIP_SIDE = {player = "enemy", enemy = "player"}
local FLIP_OUTCOME = {win = "loss", loss = "win", draw = "draw"}

local function deep_copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = type(v) == "table" and deep_copy(v) or v end
    return out
end

-- mirror_events has already copied both teams, including their nested unit data.
local function flip_team(team, side)
    if type(team) ~= "table" then return {} end
    for _, unit in ipairs(team) do unit.side = side end
    return team
end

local function mirror_events(events)
    local out = {}
    for i, ev in ipairs(events or {}) do
        local copy = deep_copy(ev)
        if copy.side then copy.side = FLIP_SIDE[copy.side] or copy.side end
        if copy.target_side then copy.target_side = FLIP_SIDE[copy.target_side] or copy.target_side end
        if copy.source_side then copy.source_side = FLIP_SIDE[copy.source_side] or copy.source_side end
        if copy.board then
            copy.board = {
                player = flip_team(copy.board.enemy, "player"),
                enemy = flip_team(copy.board.player, "enemy"),
            }
        end
        if copy.type == "result" and copy.outcome then
            copy.outcome = FLIP_OUTCOME[copy.outcome] or copy.outcome
        end
        out[i] = copy
    end
    return out
end

local function enrich_side(team, pet_index)
    local list = {}
    for i, unit in ipairs(team or {}) do
        local entry = petpedia.get(unit.id, nil, pet_index)
        local perk_entry = unit.perk and petpedia.get(unit.perk, "perk", pet_index) or nil
        list[i] = {
            uid = unit.uid,
            id = unit.id,
            slot = unit.slot or i,
            side = unit.side,
            name = entry and entry.name or unit.id,
            en_name = entry and entry.en_name or unit.id,
            art_id = entry and entry.art_id or unit.id,
            art_kind = entry and entry.art_kind or "pet",
            tier = entry and entry.tier or 1,
            attack = unit.attack,
            health = unit.health,
            max_health = unit.max_health or unit.health,
            level = unit.level or 1,
            xp = unit.xp or 0,
            perk = unit.perk,
            perk_name = perk_entry and perk_entry.name or nil,
            copied_id = unit.copied_id,
        }
    end
    return list
end

-- BEGIN SOLO SINGLE ROOT
local ability_effects = {snipe = true, damage = true, buff = true, perk = true, shield = true,
    summon = true, swallow = true, transform = true}
local function casting_animal(known, event, noop)
    local unit = known[event.uid]
    if not unit or noop then return end
    local subject = deep_copy(unit)
    subject.level = event.level or subject.level
    return {unit = subject, side = event.side, slot = event.slot or subject.slot}
end
local function index_ability_cards(plan)
    local known, active = {}, nil
    for _, commit in ipairs(plan.commits) do
        local event = commit.event
        for _, side in ipairs({"player", "enemy"}) do
            for _, unit in ipairs(commit.board[side] or {}) do known[unit.uid] = unit end
        end
        if event.type == "skill" then
            active = casting_animal(known, event, commit.meta.noop)
        elseif not ability_effects[event.type] then
            active = nil
        elseif active and event.source_uid and event.source_uid ~= active.unit.uid then
            active = nil
        end
        commit.ability_card = active
    end
end
-- END SOLO SINGLE ROOT

local function sync_commit(self)
    if not self.plan or not self.frame then
        self.commit_index = 0
        return
    end
    local seq = self.frame.cursorSeq or 0
    -- BEGIN SOLO SINGLE ROOT
    local opening = self.plan.beats[1]
    if seq == 0 and self.clock_ms == 0 and opening and opening.primaryKind == "start" then
        -- The commit-limited opening frame has the board but omits its pose.
        -- Sample the same beat at time zero while preserving the cursor and cues.
        local initial = juice.sample(self.plan, 0, self.juice_opts)
        self.frame.poses, self.frame.frontAlpha = initial.poses, initial.frontAlpha
    end
    -- END SOLO SINGLE ROOT
    self.commit_index = self.frame.commitIndex
    -- BEGIN SOLO SINGLE ROOT
    local commit = self.plan.commits[self.commit_index]
    self.ability_card = commit and commit.ability_card
    -- END SOLO SINGLE ROOT
end

local function sync_clock(self)
    if not self.player then return end
    if self.player.clock_ms then
        self.clock_ms = self.player.clock_ms()
    end
    if self.player.is_paused then
        self.paused = self.player.is_paused()
    end
end

local function clear_pending_sound(self)
    if self.pending_sound or self.pending_sounds[1] then
        self.pending_sound, self.pending_sounds = nil, {}
    end
end

local function capture_sound(self)
    -- The player advances its sound cursor during update/skip, even when muted.
    -- Do not copy its queue just to discard it or retain an inaudible last cue.
    if not self.sound_enabled then
        clear_pending_sound(self)
        return
    end
    local cues = self.player.due_sounds()
    if cues[1] then self.last_sound = cues[1] end
    self.pending_sound, self.pending_sounds = cues[1], cues
end

local function sync_juice_opts(self)
    self.juice_opts.reduceMotion = not self.screen_shake
    self.juice_opts.reduceFlash = self.reduce_flash
end

function controller.new(opts)
    opts = opts or {}
    local speed = opts.speed or 1
    if speed ~= 1 and speed ~= 2 and speed ~= 3 then speed = 1 end
    local shake = opts.screen_shake ~= false
    local reduce_flash = opts.reduce_flash
    if reduce_flash ~= nil then reduce_flash = reduce_flash == true end
    return setmetatable({
        speed = speed,
        sound_enabled = opts.sound_enabled ~= false,
        screen_shake = shake,
        reduce_flash = reduce_flash,
        juice_opts = {reduceMotion = not shake, reduceFlash = reduce_flash, portraitWidth = 58},
        pet_index = opts.pet_index,
        plan = nil,
        player = nil,
        frame = nil,
        meta = nil,
        clock_ms = 0,
        total_ms = 0,
        paused = false,
        auto_play = true,
        saved_playback = nil,
        finished = false,
        commit_index = 0,
        last_sound = nil,
        pending_sound = nil,
        pending_sounds = {},
    }, controller)
end

function controller:set_options(opts)
    if not opts then return end
    if opts.sound_enabled ~= nil then
        self.sound_enabled = opts.sound_enabled == true
        if not self.sound_enabled then clear_pending_sound(self) end
    end
    if opts.screen_shake ~= nil then self.screen_shake = opts.screen_shake == true end
    if opts.reduce_flash ~= nil then self.reduce_flash = opts.reduce_flash == true end
    sync_juice_opts(self)
    if opts.default_speed ~= nil then self:set_speed(opts.default_speed) end
end

function controller:load(raw_events, meta)
    meta = meta or {}
    local events = meta.mirror and mirror_events(raw_events) or deep_copy(raw_events or {})
    local plan = juice.compile(events, nil, { pace = "comfortable" })
    -- BEGIN SOLO SINGLE ROOT
    index_ability_cards(plan)
    -- END SOLO SINGLE ROOT
    self.plan = plan
    self.meta = deep_copy(meta)
    self.round = self.meta.round
    self.meta.events_count = #events
    sync_juice_opts(self)
    self.player = juice.player(plan, self.juice_opts)
    self.frame = self.player.restart()
    self.player.set_speed(self.speed)
    local total_ms = (plan.endMs or 0) + (plan.tailMs or 300)
    for _, kb in ipairs(plan.knockbacks or {}) do
        if kb.finishMs and kb.finishMs > total_ms then total_ms = kb.finishMs end
    end
    self.total_ms = total_ms
    self.auto_play = true
    self.saved_playback = nil
    self.finished = #events == 0
    self.last_sound = nil
    clear_pending_sound(self)
    sync_clock(self)
    sync_commit(self)
    return true
end

function controller:has_battle()
    return self.plan ~= nil and self.player ~= nil
end

function controller:set_speed(speed)
    if speed ~= 1 and speed ~= 2 and speed ~= 3 then
        return nil, "invalid_speed"
    end
    self.speed = speed
    if self.player then self.player.set_speed(speed) end
    return true
end

function controller:set_auto_play(enabled, opts)
    if not self.player then return nil, "no_battle" end
    local want = enabled == true
    self.auto_play = want
    if want then
        if not (opts and opts.blocked) then
            if self.player.clear_event_stop then self.player.clear_event_stop() end
            if self.player.set_paused then self.player.set_paused(false) end
        end
    elseif not self.paused and self.player.set_stop_at_current_event_end then
        self.player.set_stop_at_current_event_end()
    end
    sync_clock(self)
    return self.auto_play
end

function controller:toggle_auto_play(opts)
    return self:set_auto_play(not self.auto_play, opts)
end

function controller:toggle_pause()
    if not self.player then return nil, "no_battle" end
    clear_pending_sound(self)
    if self.auto_play then
        self.paused = self.player.toggle_pause()
    elseif self.paused then
        self.finished = false
        local _, target = self.player.step_event_play()
        if not target and self.clock_ms >= self.total_ms then
            self.finished = true
        end
    else
        self.paused = self.player.set_paused(true)
    end
    sync_clock(self)
    return self.paused
end

function controller:set_paused(paused)
    if not self.player then return nil, "no_battle" end
    clear_pending_sound(self)
    self.paused = self.player.set_paused(paused == true)
    sync_clock(self)
    return self.paused
end

function controller:save_playback_state()
    if not self.player then return false end
    if not self.saved_playback then
        local stop_ms, pend_ms = nil, nil
        if self.player.get_event_stop then stop_ms, pend_ms = self.player.get_event_stop() end
        self.saved_playback = {
            paused = self.paused == true,
            auto_play = self.auto_play == true,
            stop_at_ms = stop_ms,
            pending_stop_at_ms = pend_ms,
        }
    end
    self:set_paused(true)
    return true
end

function controller:restore_playback_state()
    local saved = self.saved_playback
    self.saved_playback = nil
    if not saved or not self.player then return false end
    self.auto_play = saved.auto_play == true
    if self.player.set_event_stop then
        self.player.set_event_stop(saved.stop_at_ms, saved.pending_stop_at_ms)
    end
    self:set_paused(saved.paused)
    return true
end

function controller:clear_saved_playback()
    self.saved_playback = nil
end

function controller:rewind_event()
    if not self.player then return nil, "no_battle" end
    self.finished = false
    clear_pending_sound(self)
    self.frame = self.player.rewind_event and self.player.rewind_event() or self.player.step_prev()
    sync_clock(self)
    sync_commit(self)
    return self.frame
end

function controller:step_next()
    if not self.player then return nil, "no_battle" end
    self.finished = false
    clear_pending_sound(self)
    self.frame = self.player.step_next()
    sync_clock(self)
    sync_commit(self)
    return self.frame
end

function controller:step_prev()
    if not self.player then return nil, "no_battle" end
    self.finished = false
    clear_pending_sound(self)
    self.frame = self.player.step_prev()
    sync_clock(self)
    sync_commit(self)
    return self.frame
end

function controller:skip_to_end()
    if not self.player then return nil, "no_battle" end
    self.saved_playback = nil
    self.frame = self.player.skip_to_end()
    sync_clock(self)
    self.paused = true
    self.finished = true
    self.clock_ms = self.total_ms
    sync_commit(self)
    capture_sound(self)
    return self.frame
end

function controller:restart(speed)
    if not self.player then return nil, "no_battle" end
    if speed ~= nil then
        local ok, reason = self:set_speed(speed)
        if not ok then return nil, reason end
    end
    self.auto_play = true
    self.saved_playback = nil
    clear_pending_sound(self)
    self.last_sound = nil
    self.frame = self.player.restart()
    self.player.set_speed(self.speed)
    self.finished = #self.plan.commits == 0
    sync_clock(self)
    sync_commit(self)
    return self.frame
end

function controller:update(dt)
    if not self.player then return nil end
    local delta = math.max(0, tonumber(dt) or 0)
    if self.finished then clear_pending_sound(self); return self.frame end
    self.frame = self.player:update(delta)
    sync_clock(self)
    sync_commit(self)
    capture_sound(self)
    local active_kb = self.player.has_active_knockbacks and self.player.has_active_knockbacks()
    if not self.paused and self.clock_ms >= self.total_ms and not active_kb then
        self.finished = true
    end
    return self.frame
end

function controller:final_board()
    if not self.plan then return {player = {}, enemy = {}} end
    local last = self.plan.commits[#self.plan.commits]
    local board = last and last.board or self.plan.openingBoard or {}
    return {
        player = enrich_side(board.player, self.pet_index),
        enemy = enrich_side(board.enemy, self.pet_index),
    }
end

function controller:view_model()
    if not self.plan then
        return {
            active = false,
            finished = false,
            paused = false,
            auto_play = self.auto_play ~= false,
            speed = self.speed,
            elapsed_ms = 0,
            duration_ms = 0,
            progress = 0,
            cursor_seq = 0,
            commit_index = 0,
            total_commits = 0,
            event_index = 0,
            total_events = 0,
            board = {player = {}, enemy = {}},
            frame = nil,
            sound_cue = nil,
            sound_cues = {},
            outcome = nil,
            outcome_label = "",
            can_skip = false,
            can_rewind = false,
            can_step_prev = false,
            can_step_next = false,
            can_replay = false,
        }
    end
    local board = self.frame and self.frame.board or self.plan.openingBoard or {}
    local meta = self.meta or {}
    local outcome = meta.outcome
    if not outcome then
        local last = self.plan.commits[#self.plan.commits]
        outcome = last and last.event and last.event.outcome or "draw"
    end
    local total = math.max(1, self.total_ms)
    local total_commits = #self.plan.commits
    local cues = {}
    for i = 1, #(self.pending_sounds or {}) do cues[i] = self.pending_sounds[i] end
    local ev_type = self.frame and self.frame.event and self.frame.event.type or nil
    local hud_phase = (self.finished or ev_type == "result") and "post" or "pre"
    -- BEGIN SOLO SINGLE ROOT
    local intro_alpha, intro_entry
    local start = self.plan.beats[1]
    if start and start.primaryKind == "start" and self.clock_ms < start.endMs then
        local cfg = self.plan.cfg
        intro_entry = math.min(1, self.clock_ms / cfg.entryMs)
        intro_alpha = math.min(1, (start.endMs - self.clock_ms) / (cfg.entryMs - cfg.startFadeAt))
    end
    -- END SOLO SINGLE ROOT
    return {
        active = true,
        -- BEGIN SOLO SINGLE ROOT
        intro_alpha = intro_alpha, intro_entry = intro_entry,
        ability_card = self.ability_card,
        -- END SOLO SINGLE ROOT
        finished = self.finished,
        paused = self.paused,
        auto_play = self.auto_play == true,
        stop_at_ms = self.player.stop_at_ms and self.player.stop_at_ms() or nil,
        speed = self.speed,
        elapsed_ms = math.floor(self.clock_ms + 0.5),
        duration_ms = math.floor(self.total_ms + 0.5),
        end_ms = math.floor((self.plan.endMs or 0) + 0.5),
        progress = math.max(0, math.min(1, self.clock_ms / total)),
        cursor_seq = self.frame and self.frame.cursorSeq or 0,
        commit_index = self.commit_index,
        total_commits = total_commits,
        event_index = self.player.current_event_index and self.player.current_event_index() or 0,
        total_events = self.plan.event_boundaries and #self.plan.event_boundaries or 0,
        events_count = meta.events_count or total_commits,
        round = meta.round or 1,
        opponent_label = meta.opponent_label or "对手",
        opponent_seat = meta.opponent_seat,
        hud_snapshot = meta.hud_snapshot,
        hud_phase = hud_phase,
        board = {
            player = enrich_side(board.player, self.pet_index),
            enemy = enrich_side(board.enemy, self.pet_index),
        },
        frame = self.frame,
        sound_cue = cues[1],
        sound_cues = cues,
        outcome = outcome,
        outcome_label = OUTCOME_LABELS[outcome] or tostring(outcome),
        can_skip = not self.finished,
        can_rewind = self.clock_ms > 1e-6,
        can_step_prev = self.commit_index > 0,
        can_step_next = self.commit_index < total_commits,
        can_replay = true,
    }
end

return controller
