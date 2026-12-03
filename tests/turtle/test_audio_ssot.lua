package.path = "src/?.lua;platform/?.lua;" .. package.path

-- Pure Lua 5.3/5.4 verification suite for WS3 Audio SSOT, Acoustic QA invariants,
-- and Unified 2-Voice Audio Arbiter (A6.1 + A6.2 + A6.3).

local audio_catalog = require("autopets.audio_catalog")
local juice = require("autopets.juice")
local common = require("turtle_ui_common")
local shop_juice = require("turtle_shop_juice")
local shop_ctrl_mod = require("turtle_shop_controller")

local function eq(a, b, msg)
    assert(a == b, string.format("%s: expected %s, got %s", msg or "eq", tostring(b), tostring(a)))
end

-- 1. Official sounds.json existence check (live check when sounds.json is reachable + embedded QA whitelist)
local VERIFIED_OFFICIAL_IDS = {
    [10034] = true, [30001] = true, [30004] = true,
    [40001] = true, [40034] = true, [40113] = true, [40114] = true,
    [40117] = true, [40118] = true, [40322] = true,
    [50017] = true, [50222] = true, [50467] = true, [50510] = true,
    [50515] = true, [50516] = true, [50862] = true, [50871] = true,
    [50884] = true, [50885] = true, [50899] = true, [50900] = true,
    [50917] = true, [50918] = true, [50919] = true, [50920] = true,
    [50923] = true, [50926] = true, [50930] = true, [50932] = true,
    [50933] = true, [50934] = true, [50935] = true, [50941] = true,
    [50944] = true, [50945] = true,
}

local FORBIDDEN_IDS = {
    [50055] = "delayed cartoon sound",
    [50867] = "jarring menu click",
    [50622] = "shrill slow-attack fade",
}

local function load_live_sounds_json_ids()
    local candidates = {}
    local env_mcp = os.getenv("MILIASTRA_MCP_CHECKOUT")
    if env_mcp and env_mcp ~= "" then
        candidates[#candidates + 1] = env_mcp .. "/src/scene/media/sounds.json"
        candidates[#candidates + 1] = env_mcp .. "-latest/src/scene/media/sounds.json"
    end
    for _, path in ipairs(candidates) do
        local f = io.open(path, "r")
        if f then
            local raw = f:read("*a")
            f:close()
            local rows_start = raw:find('"rows"', 1, true)
            if rows_start then
                local ids = {}
                local count = 0
                for id_str in raw:sub(rows_start):gmatch("%[%s*(%d+)%s*,") do
                    local id = tonumber(id_str)
                    if id then ids[id] = true; count = count + 1 end
                end
                if count >= 1900 then return ids, count end
            end
        end
    end
    return nil, 0
end

local live_ids, live_count = load_live_sounds_json_ids()

-- 2. Required full-scene semantic keys (all existing + all newly covered A6.2 scenes)
local REQUIRED_KEYS = {
    "ui_click", "select", "open", "close", "cancel", "error",
    "buy", "sell", "discard", "reroll", "refresh", "freeze", "unfreeze", "swap",
    "feed", "eat", "merge", "level_up", "levelup", "reward", "gold_refill", "unlock_tier",
    "start_clash", "impact", "melee_hit", "heavy_impact", "hurt", "snipe_launch", "snipe", "splash",
    "guard", "shield_block", "shield_gain", "shield_break", "skill", "buff", "boost", "debuff",
    "summon", "swallow", "transform", "faint",
    "victory", "champion", "defeat", "draw", "life_loss", "life_gain",
}

local all_keys = audio_catalog.all_keys()
assert(#all_keys >= #REQUIRED_KEYS, "audio_catalog must contain all required semantic keys")

for _, key in ipairs(REQUIRED_KEYS) do
    local cue = audio_catalog.get(key)
    assert(cue ~= nil, "missing required audio_catalog key: " .. key)
    assert(type(cue.staticId) == "number" and cue.staticId > 0, "invalid staticId for " .. key)
    assert(type(cue.priority) == "number" and cue.priority >= 1 and cue.priority <= 10, "invalid priority for " .. key)
    assert(type(cue.minGapMs) == "number" and cue.minGapMs >= 50, "invalid minGapMs for " .. key)
    assert(type(cue.durationMs) == "number" and cue.durationMs > 0, "invalid durationMs for " .. key)
    assert(type(cue.category) == "string" and #cue.category > 0, "invalid category for " .. key)
    assert(type(cue.preemptable) == "boolean", "invalid preemptable flag for " .. key)
end

-- 3. ZERO forbidden IDs + 100% official catalog verification + ZERO drift across all 4 consumers
for _, key in ipairs(all_keys) do
    local cue = audio_catalog.CUES[key]
    local sid = cue.staticId
    assert(not FORBIDDEN_IDS[sid],
        string.format("FORBIDDEN staticId %d (%s) found on key %s", sid, tostring(FORBIDDEN_IDS[sid]), key))
    assert(VERIFIED_OFFICIAL_IDS[sid],
        string.format("staticId %d on key %s not in acoustic QA verified official set", sid, key))
    if live_ids then
        assert(live_ids[sid],
            string.format("staticId %d on key %s missing from official sounds.json (%d entries)", sid, key, live_count))
    end

    -- Zero drift: juice.SOUND_HOOKS
    local jh = juice.SOUND_HOOKS[key]
    assert(jh ~= nil, "juice.SOUND_HOOKS missing SSOT key: " .. key)
    eq(jh.staticId, cue.staticId, "juice.SOUND_HOOKS.staticId drift on " .. key)
    eq(jh.priority, cue.priority, "juice.SOUND_HOOKS.priority drift on " .. key)
    eq(jh.minGapMs, cue.minGapMs, "juice.SOUND_HOOKS.minGapMs drift on " .. key)
    eq(jh.occupancyMs, cue.occupancyMs, "juice.SOUND_HOOKS.occupancyMs drift on " .. key)
    eq(jh.offsetMs, cue.offsetMs, "juice.SOUND_HOOKS.offsetMs drift on " .. key)

    -- Zero drift: turtle_ui_common.SOUND_IDS
    eq(common.SOUND_IDS[key], cue.staticId, "turtle_ui_common.SOUND_IDS drift on " .. key)
end

-- Ensure juice.SOUND_HOOKS and common.SOUND_IDS have no stray drifted keys outside audio_catalog
for key in pairs(juice.SOUND_HOOKS) do
    assert(audio_catalog.CUES[key] ~= nil, "stray key in juice.SOUND_HOOKS not in audio_catalog: " .. key)
end
for key in pairs(common.SOUND_IDS) do
    assert(audio_catalog.CUES[key] ~= nil, "stray key in common.SOUND_IDS not in audio_catalog: " .. key)
end

-- Zero drift: turtle_shop_juice & turtle_shop_controller
local shop_kinds = {
    "buy", "sell", "reroll", "freeze", "unfreeze", "feed", "merge", "level_up", "swap", "reward", "faint", "error",
}
local ctrl = shop_ctrl_mod.new()
for _, kind in ipairs(shop_kinds) do
    local cue = audio_catalog.get(kind)
    eq(shop_juice.SOUND_PRIORITY[kind], cue.priority, "shop_juice.SOUND_PRIORITY drift on " .. kind)
    local sj_snd = shop_juice.sound_for_event({ kind = kind })
    eq(sj_snd.soundKey, kind, "shop_juice soundKey on " .. kind)
    eq(sj_snd.staticId, cue.staticId, "shop_juice staticId drift on " .. kind)
    eq(sj_snd.priority, cue.priority, "shop_juice priority drift on " .. kind)

    local fb = ctrl:emit_feedback({ kind = kind, soundKey = kind })
    eq(fb.staticId, cue.staticId, "shop_controller staticId drift on " .. kind)
end

-- BGM SSOT verification (gentle 45 volume, never leaked into SFX IDs)
eq(audio_catalog.BGM.default.id, 10006, "default BGM must be 10006")
eq(audio_catalog.BGM.default.volume, 45, "default BGM volume must be gentle 45")
for bgm_name, track in pairs(audio_catalog.BGM) do
    assert(track.volume <= 48, "BGM volume must stay gentle <= 48 on " .. bgm_name)
    for key, sid in pairs(common.SOUND_IDS) do
        assert(sid ~= track.id,
            string.format("BGM ID %d (%s) leaked into SFX SOUND_IDS.%s", track.id, bgm_name, key))
    end
end

-- 4. shop_juice.pick_sounds(evs) ordered multi-cue extraction + pick_sound backwards compatibility
local batch_evs = {
    { kind = "merge", soundKey = "merge" },
    { kind = "level_up", soundKey = "level_up" },
    { kind = "merge", soundKey = "merge" },
    { kind = "reward", soundKey = "reward" },
}
local picked_list = shop_juice.pick_sounds(batch_evs)
eq(#picked_list, 3, "pick_sounds must deduplicate identical keys and return all distinct cues")
eq(picked_list[1].soundKey, "level_up", "highest priority first: level_up (8)")
eq(picked_list[2].soundKey, "reward", "second priority: reward (6)")
eq(picked_list[3].soundKey, "merge", "third priority: merge (5)")
local picked_single = shop_juice.pick_sound(batch_evs)
eq(picked_single.soundKey, "level_up", "pick_sound remains backwards-compatible")

-- 5. Unified 2-Voice Audio Arbiter tests (platform/turtle_ui_common.lua)
eq(common.MAX_VOICES, 2, "common.MAX_VOICES must be 2")

local function with_mock_game(fn)
    local old_game = _G.game
    local played, stopped, alive_map, next_h, peak_live = {}, {}, {}, 0, 0
    local function live_count()
        local n = 0
        for _, v in pairs(alive_map) do if v then n = n + 1 end end
        return n
    end
    _G.game = {
        PlayAudio2D = function(id)
            next_h = next_h + 1
            played[#played + 1] = { id = id, handle = next_h }
            alive_map[next_h] = true
            local n = live_count()
            if n > peak_live then peak_live = n end
            assert(n <= 2, "MAX_VOICES = 2 violated! live voices = " .. tostring(n))
            return next_h
        end,
        StopAudio = function(h)
            stopped[#stopped + 1] = h
            alive_map[h] = false
        end,
        IsAudioAlive = function(h)
            return alive_map[h] == true
        end,
    }
    local ok, err = pcall(fn, played, stopped, alive_map, function() return peak_live end, live_count)
    _G.game = old_game
    assert(ok, err)
end

-- 5a. Complementary cues (impact + faint, merge + level_up) use BOTH voices cleanly with zero hard-cut!
with_mock_game(function(played, stopped, _, peak_live)
    local aud = common.new_audio()
    eq(aud.MAX_VOICES, 2, "instance MAX_VOICES == 2")
    assert(aud.play("impact", true), "impact plays on voice 1")
    aud.tick(0.03) -- 30ms later: NO global 110ms throttle blocking voice 2!
    assert(aud.play("faint", true), "faint coexists on voice 2")
    eq(#played, 2, "both impact and faint played")
    eq(played[1].id, audio_catalog.SOUND_IDS.impact, "voice 1 is impact")
    eq(played[2].id, audio_catalog.SOUND_IDS.faint, "voice 2 is faint")
    eq(#stopped, 0, "zero StopAudio hard-cuts for complementary 2-voice overlap")
    eq(aud.active_count(), 2, "2 active voices")
    eq(peak_live(), 2, "peak concurrent voices == 2")

    -- Clean stop
    aud.stop()
    eq(aud.active_count(), 0, "stop clears all active voices")
    eq(#stopped, 2, "both voices stopped")
end)

-- 5b. play_batch deduplicates identical keys, coexists merge + level_up, and respects MAX_VOICES = 2
with_mock_game(function(played, stopped, alive_map)
    local aud = common.new_audio()
    local n = aud.play_batch({ "merge", "level_up", "merge", "reward" }, true)
    eq(n, 2, "play_batch caps simultaneous dispatch to MAX_VOICES = 2")
    eq(#played, 2, "2 voices started from 4-item batch")
    eq(played[1].id, audio_catalog.SOUND_IDS.level_up, "top cue is level_up (8)")
    eq(played[2].id, audio_catalog.SOUND_IDS.reward, "second cue is reward (6)")
    eq(#stopped, 0, "no churn inside same batch")

    -- Protected stinger check: level_up (prio 8, preemptable=false) MUST NOT be interrupted by low-prio ui_click or impact!
    aud.tick(0.05)
    assert(not aud.play("ui_click", true), "low-prio ui_click dropped when 2 higher-prio voices active")
    eq(#played, 2, "ui_click did not preempt level_up or reward")
    eq(#stopped, 0, "neither voice interrupted")

    -- High-prio victory (9) preempts preemptable reward (6) while leaving protected level_up (8) intact!
    assert(aud.play("victory", true), "victory (9) preempts lowest-prio preemptable voice (reward)")
    eq(#played, 3, "victory played")
    eq(#stopped, 1, "only 1 voice stopped")
    eq(stopped[1], played[2].handle, "preempted voice was reward, NOT protected level_up")
    assert(alive_map[played[1].handle] == true, "protected level_up stays alive")

    -- Both remaining voices are non-preemptable stingers (level_up=8, victory=9) inside 0.8s window:
    -- normal impact (6) must be dropped without interrupting either stinger!
    aud.tick(0.10)
    assert(not aud.play("impact", true), "impact cannot interrupt two protected stingers")
    eq(#played, 3, "impact dropped cleanly")

    -- Champion (10) CAN preempt level_up (8) because 10 > 8!
    assert(aud.play("champion", true), "champion (10) preempts lower-prio stinger level_up (8)")
    eq(#played, 4, "champion played")
    eq(stopped[2], played[1].handle, "level_up (8) preempted before victory (9)")
end)

-- 5c. Per-key minGapMs coalescing & IsAudioAlive natural-tail reclamation
with_mock_game(function(played, stopped, alive_map)
    local aud = common.new_audio()
    assert(aud.play("impact", true))
    aud.tick(0.05) -- < impact minGapMs (120ms)
    assert(not aud.play("impact", true), "duplicate impact within minGapMs must coalesce")
    eq(#played, 1)

    aud.tick(0.08) -- 130ms total >= 120ms
    assert(aud.play("impact", true), "impact allowed again after minGapMs")
    eq(#played, 2)
    eq(#stopped, 0)

    -- Simulate natural completion of voice 1 via IsAudioAlive = false
    alive_map[played[1].handle] = false
    assert(aud.play("buff", true), "3rd cue reuses naturally finished voice 1 without StopAudio")
    eq(#played, 3)
    eq(#stopped, 0, "zero StopAudio needed when IsAudioAlive reclaimed voice 1")
    eq(aud.active_count(), 2)

    -- Mute disables playback cleanly
    assert(not aud.play("victory", false), "enabled=false blocks play")
    eq(aud.play_batch({ "buy", "sell" }, false), 0, "enabled=false blocks play_batch")
    eq(#played, 3)

    aud.stop_all()
    eq(aud.active_count(), 0)
end)

print(string.format("ALL AUDIO SSOT & 2-VOICE ARBITER TESTS PASSED (%s, keys=%d, live_sounds_json=%d)",
    _VERSION, #all_keys, live_count))
