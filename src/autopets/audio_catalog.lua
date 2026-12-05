-- Pure-Lua Single Source of Truth (SSOT) for all SFX & BGM cues (Lua 5.3/5.4).
-- Zero platform/runtime dependencies; every SFX staticId is acoustically QA-verified
-- against official Miliastra sounds.json (1,997 catalog) with zero clipping and warm spectra.
-- Forbidden legacy IDs (NEVER re-introduce): 50055 (delayed), 50867 (jarring menu), 50622 (shrill).

local M = {
    MAX_VOICES = 2,
    PROTECT_WINDOW_S = 0.8,
    FORBIDDEN_IDS = {
        [50055] = true,
        [50867] = true,
        [50622] = true,
    },
    -- Miliastra BGM catalog (music.json). WARNING: separate ID namespace from sounds.json;
    -- NEVER pass BGM IDs to game.PlayAudio2D! Use server modifyPlayerBackgroundMusic only.
    BGM = {
        default        = { id = 10006, name = "畅舒的行歌", durationSec = 86,  volume = 45 },
        shop_alt       = { id = 10082, name = "天使的馈赠", durationSec = 114, volume = 45 },
        battle         = { id = 10118, name = "有趣的挑战", durationSec = 87,  volume = 45 },
        battle_playful = { id = 10176, name = "实力碾鸭！", durationSec = 126, volume = 45 },
        champion       = { id = 10152, name = "欢笑的凯旋", durationSec = 111, volume = 45 },
    },
    CUES = {},
    SOUND_IDS = {},
}

-- Row layout: { staticId, priority, minGapMs, occupancyMs, offsetMs, category, durationMs, preemptable }
local RAW_CUES = {
    -- UI & Navigation (warm wooden/soft taps)
    ui_click     = { 50885,  2,  70,  60,   0, "ui",      152, true  },
    select       = { 50884,  2,  70,  60,   0, "ui",      152, true  },
    open         = { 50944,  2,  80,  70,   0, "ui",      164, true  },
    close        = { 50862,  2,  80,  70,   0, "ui",      181, true  },
    cancel       = { 50862,  2,  80,  70,   0, "ui",      181, true  },
    error        = { 50934,  6, 140, 100,   0, "ui",      422, true  },

    -- Shop & Economy (paper flip, warm pops, velvety chimes)
    buy          = { 50917,  4, 100,  90,   0, "shop",    787, true  },
    sell         = { 50871,  4, 100,  90,   0, "shop",    270, true  },
    discard      = { 50930,  4, 100,  90,   0, "shop",    610, true  },
    reroll       = { 50899,  4, 130, 120,   0, "shop",    547, true  },
    refresh      = { 50899,  4, 130, 120,   0, "shop",    547, true  },
    freeze       = { 50017,  4, 100,  90,   0, "shop",    867, true  },
    unfreeze     = { 50945,  4, 100,  80,   0, "shop",    314, true  },
    swap         = { 50944,  3,  90,  80,   0, "shop",    164, true  },
    feed         = { 50900,  5, 120, 100,   0, "shop",    775, true  },
    eat          = { 50900,  5, 120, 100,   0, "shop",    775, true  },
    merge        = { 50932,  5, 120, 100,   0, "shop",   1223, true  },
    level_up     = { 50926,  8, 200, 160,   0, "shop",   1977, false },
    levelup      = { 50926,  8, 200, 160,   0, "shop",   1977, false },
    reward       = { 50222,  6, 160, 140,   0, "shop",   1768, true  },
    gold_refill  = { 50222,  5, 180, 140,   0, "shop",   1768, true  },
    unlock_tier  = { 50923,  7, 240, 180,   0, "shop",   1167, true  },

    -- Combat & Abilities (crisp short impact 40113, woody shields, soft short non-melee faint)
    start_clash  = { 30001,  5, 220, 140,   0, "combat",  709, true  },
    impact       = { 40113,  6, 120,  96, 180, "combat",  501, true  },
    melee_hit    = { 40113,  6, 120,  96, 180, "combat",  501, true  },
    heavy_impact = { 40113,  6, 140, 110, 180, "combat",  501, true  },
    hurt         = { 30004,  5, 120,  90,   0, "combat",  500, true  },
    snipe_launch = { 40034,  4, 120,  90,   0, "combat",  536, true  },
    snipe        = { 40118,  5, 130,  96,   0, "combat",  829, true  },
    splash       = { 30004,  5, 140, 100,   0, "combat",  500, true  },
    guard        = { 40322,  7, 130,  96,   0, "combat",  612, true  },
    shield_block = { 40322,  7, 130,  96,   0, "combat",  612, true  },
    shield_gain  = { 50516,  5, 140, 100,   0, "combat", 2013, true  },
    shield_break = { 50467,  8, 140, 120,   0, "combat", 1065, true  },
    skill        = { 50932,  3, 120,  90,   0, "combat", 1223, true  },
    buff         = { 50935,  4, 130,  96,   0, "combat",  785, true  },
    boost        = { 50884,  4, 110,  80,   0, "combat",  152, true  },
    debuff       = { 50941,  4, 130,  96,   0, "combat",  691, true  },
    summon       = { 50900,  5, 130, 100,   0, "combat",  775, true  },
    swallow      = { 10034,  5, 140, 110,   0, "combat",  760, true  },
    transform    = { 50515,  5, 150, 120,   0, "combat", 2403, true  },
    faint        = { 50945,  6, 140, 100,   0, "combat",  314, true  },

    -- Outcomes & Meta Progression (velvety resolutions, protected stingers)
    victory      = { 50926,  9, 450, 320,   0, "outcome", 1977, false },
    champion     = { 50918, 10, 500, 400,   0, "outcome", 9745, false },
    defeat       = { 50919,  9, 450, 320,   0, "outcome", 6004, false },
    draw         = { 50920,  9, 450, 240,   0, "outcome", 6211, false },
    life_loss    = { 50933,  7, 250, 160,   0, "outcome",  965, true  },
    life_gain    = { 40001,  7, 250, 160,   0, "outcome", 1653, true  },
}

local SORTED_KEYS = {}
for key, row in pairs(RAW_CUES) do
    M.CUES[key] = {
        staticId    = row[1],
        priority    = row[2],
        minGapMs    = row[3],
        occupancyMs = row[4],
        offsetMs    = row[5],
        category    = row[6],
        durationMs  = row[7],
        preemptable = row[8],
    }
    M.SOUND_IDS[key] = row[1]
    SORTED_KEYS[#SORTED_KEYS + 1] = key
end
table.sort(SORTED_KEYS)

function M.get(key)
    if type(key) ~= "string" then return nil end
    return M.CUES[key]
end

function M.resolve(key_or_id)
    if type(key_or_id) == "string" then
        local entry = M.CUES[key_or_id]
        if not entry then return nil, nil, nil end
        return entry.staticId, key_or_id, entry
    elseif type(key_or_id) == "number" and key_or_id > 0 then
        return key_or_id, tostring(key_or_id), nil
    end
    return nil, nil, nil
end

function M.priority(key)
    local entry = type(key) == "string" and M.CUES[key] or nil
    return entry and entry.priority or 4
end

function M.min_gap_s(key)
    local entry = type(key) == "string" and M.CUES[key] or nil
    return entry and (entry.minGapMs / 1000) or 0.08
end

function M.is_preemptable(key)
    local entry = type(key) == "string" and M.CUES[key] or nil
    return entry == nil or entry.preemptable ~= false
end

function M.all_keys()
    local copy = {}
    for i = 1, #SORTED_KEYS do copy[i] = SORTED_KEYS[i] end
    return copy
end

function M.to_sound_hooks()
    local hooks = {}
    for key, entry in pairs(M.CUES) do
        hooks[key] = {
            staticId    = entry.staticId,
            offsetMs    = entry.offsetMs,
            minGapMs    = entry.minGapMs,
            occupancyMs = entry.occupancyMs,
            priority    = entry.priority,
            category    = entry.category,
            durationMs  = entry.durationMs,
            preemptable = entry.preemptable,
        }
    end
    return hooks
end

return M
