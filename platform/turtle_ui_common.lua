-- Shared visual helpers, Scheme C warm-white sticker outline lookup,
-- 13-slot tiered PortraitPool scheduler, and verified single-channel SFX player.
local portrait_renderer = require("turtle_portrait_renderer")
local petpedia = require("turtle_petpedia")

local M = {}

M.COORDS = {
    shop_team_x = {48, -96, -240, -384, -528},
    shop_team_y = 76,
    shop_offer_x = {-536, -390, -244, -98, 48},
    shop_food_x = {208, 354},
    shop_reward_x = 512,
    shop_shelf_y = -146,
    battle_player_x = {-80, -198, -316, -434, -552},
    battle_enemy_x = {80, 198, 316, 434, 552},
    battle_y = -18,
    lobby_mascot_x = {-196, 0, 196},
    lobby_mascot_y = 42,
    settlement_x = {-240, -120, 0, 120, 240},
    settlement_y = 16,
    codex_grid_x = {-376, -184, 8, -376, -184, 8},
    codex_grid_y = {88, 88, 88, -88, -88, -88},
    codex_preview_x = 336,
    codex_preview_y = 92,
}

M.SLOT_CAPS = {40, 40, 40, 40, 40, 32, 32, 32, 32, 32, 24, 24, 24}

M.SOUND_IDS = {
    buy = 50916,
    sell = 50930,
    reroll = 50929,
    freeze = 50937,
    unfreeze = 50937,
    merge = 50917,
    level_up = 50915,
    feed = 50882,
    impact = 40113,
    heavy_impact = 51049,
    hurt = 50936,
    guard = 40322,
    snipe = 40203,
    skill = 50937,
    buff = 50935,
    faint = 50931,
    summon = 50916,
    victory = 50915,
    defeat = 50931,
    draw = 50916,
    select = 50942,
    cancel = 50864,
    error = 50934,
    swap = 50940,
    reward = 50935,
}

M.PERK_SHORT = {
    honey = "蜜蜂",
    meat_bone = "骨+3",
    cake = "蛋糕",
    garlic = "蒜甲",
    bread = "面包",
    chili = "辣椒",
    melon = "瓜甲",
    mushroom = "蘑菇",
    steak = "牛排",
    peanut = "花生",
    coconut = "椰盾",
}

M.FOOD_TAG = {
    apple = "+1/+1",
    honey = "亡语蜜蜂",
    cupcake = "+3/+3临",
    meat_bone = "+3攻",
    sleeping_pill = "触发阵亡",
    cake = "售+1金",
    garlic = "减伤2",
    salad_bowl = "2友+1/+1",
    bread = "开战+1/+1",
    canned_food = "商店+1/+1",
    pear = "+2/+2",
    chili = "后排5伤",
    chocolate = "+1经验",
    sushi = "3友+1/+1",
    melon = "免伤20",
    mushroom = "复活1/1",
    pizza = "2友+2/+2",
    steak = "+20攻",
    milk = "+1/+2",
    better_milk = "+2/+4",
    best_milk = "+3/+6",
    chocolate_milk = "+1攻",
    better_chocolate_milk = "+2攻",
    best_chocolate_milk = "+3攻",
    bread_crumbs = "+1攻",
    better_apple = "+2/+2",
    best_apple = "+3/+3",
    -- Miliastra release server 12 foods
    dew_berry = "+1/+1",
    sun_seed = "+2攻",
    stone_jelly = "+3命",
    glow_bun = "+2/+1",
    wind_rice = "+2/+2",
    golden_reed = "+1/+3",
    clear_plum = "+2/+3",
    fennel_twist = "+2/+1邻",
    honeyed_taro = "+3/+3",
    pearl_broth = "+1/+3邻",
    winter_roselle = "+4/+3",
    night_orchard = "+2/+3邻",
}

local color_cache = {}
function M.rgba(r, g, b, a)
    a = a or 255
    local key = ((a & 0xFF) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)
    local cached = color_cache[key]
    if cached ~= nil then return cached end
    local ctor = _G and rawget(_G, "Color")
    local value = type(ctor) == "function" and ctor(r, g, b, a) or key
    color_cache[key] = value
    return value
end

function M.hex(s, a)
    local clean = string.gsub(s or "#FFFFFF", "#", "")
    local n = tonumber(clean, 16) or 0xFFFFFF
    return M.rgba((n >> 16) & 0xFF, (n >> 8) & 0xFF, n & 0xFF, a or 255)
end

function M.set_vis(node, on)
    if not node then return end
    if on then
        node:SetActive(true)
        node:SetVisible(true)
    else
        node:SetVisible(false)
        node:SetActive(false)
    end
end

function M.set_img_vis(node, on)
    if not node then return end
    node:SetVisible(on == true)
end

function M.level_text(level, xp)
    level = level or 1
    xp = xp or 0
    if level >= 3 then return "Lv3 ★★★" end
    if level == 2 then
        local prog = math.max(0, math.min(3, xp - 2))
        local stars = string.rep("●", prog) .. string.rep("○", 3 - prog)
        return "Lv2 " .. stars
    end
    local prog = math.max(0, math.min(2, xp))
    local stars = string.rep("●", prog) .. string.rep("○", 2 - prog)
    return "Lv1 " .. stars
end

-- Scheme C warm-white sticker contour wrapper around art_turtle without altering art_*.lua.
function M.make_sticker_lookup(art)
    local cache = {}
    return function(id, kind)
        if not id then return nil end
        local key = tostring(kind or "") .. ":" .. tostring(id)
        local hit = cache[key]
        if hit then return hit end
        local resolved_kind = kind
        local raw = art.get(id, resolved_kind)
        if type(raw) ~= "table" and petpedia.RELEASE_ART_MAP then
            local mapped = petpedia.RELEASE_ART_MAP[id]
            if mapped then
                resolved_kind = mapped[2]
                raw = art.get(mapped[1], resolved_kind)
            end
        end
        if type(raw) ~= "table" then return nil end
        local raw_n = #raw
        -- Determine max budget: foods/perks may land in 24L Tier-S slots, pets/tokens in 32L/40L.
        local target_cap = (resolved_kind == "food" or resolved_kind == "perk") and 24 or 32
        local headroom = math.max(0, target_cap - raw_n)
        if headroom <= 0 then
            cache[key] = raw
            return raw
        end
        local candidates = {}
        for i = 1, raw_n do
            local L = raw[i]
            local r, g, b = L[6] or 255, L[7] or 255, L[8] or 255
            local w, h = L[4] or 0, L[5] or 0
            -- Ink outline / silhouette layers get expanded into a warm-white sticker border.
            if r <= 50 and g <= 38 and b <= 32 and (w >= 4 or h >= 4) then
                candidates[#candidates + 1] = {idx = i, area = w * h, layer = L}
            end
        end
        if #candidates > headroom then
            table.sort(candidates, function(a, b) return a.area > b.area end)
        end
        local take = math.min(#candidates, headroom)
        local pad = (kind == "perk") and 4 or 5
        local out = {}
        for i = 1, take do
            local L = candidates[i].layer
            out[#out + 1] = {
                L[1], L[2] or 0, L[3] or 0, (L[4] or 0) + pad, (L[5] or 0) + pad,
                255, 252, 244, L[9] or 0, 255, L[11] or 1, L[12] or 1,
            }
        end
        for i = 1, raw_n do
            out[#out + 1] = raw[i]
        end
        cache[key] = out
        return out
    end
end

-- Shared 13-slot tiered PortraitPool scheduler (5x40L + 5x32L + 3x24L).
function M.new_portrait_pool(stage, art)
    local holder_root = stage:GetChild("PortraitPool")
    local lookup = M.make_sticker_lookup(art)
    local renderer = portrait_renderer.new({
        lookup = lookup,
        scale = 1.65,
        max_layers = 40,
        mirror_mode = "scale",
        flash_mode = "overlay",
        fade_mode = "quantized_alpha",
        alpha_step = 32,
        flash_color = {255, 253, 245},
    })
    local slot_keys = {}
    for i = 1, 13 do
        local key = "Slot" .. i
        slot_keys[i] = key
        local node = holder_root:GetChild(key)
        renderer.bind_slot(key, node, {max_layers = M.SLOT_CAPS[i], scale = 1.65})
    end

    local used = {}
    local tag_to_slot = {}
    local pool = {renderer = renderer}

    function pool.clear_all()
        for i = 1, 13 do
            used[i] = false
            renderer.clear_slot(slot_keys[i])
        end
        tag_to_slot = {}
    end

    local function pick_slot(need_layers, prefer_small)
        if prefer_small then
            for i = 13, 1, -1 do
                if not used[i] and M.SLOT_CAPS[i] >= need_layers then return i end
            end
        else
            for i = 1, 13 do
                if not used[i] and M.SLOT_CAPS[i] >= need_layers then return i end
            end
        end
        for i = 1, 13 do
            if not used[i] then return i end
        end
        return nil
    end

    function pool.place(tag, art_id, art_kind, x, y, opts)
        opts = opts or {}
        if not art_id then return nil end
        local layers = lookup(art_id, art_kind)
        local need = layers and #layers or 16
        local prefer_small = (art_kind == "food" or art_kind == "perk" or need <= 24)
        local idx = pick_slot(need, prefer_small)
        if not idx then return nil end
        used[idx] = true
        local key = slot_keys[idx]
        tag_to_slot[tag] = key
        renderer.set_base_position(key, x, y)
        renderer.set_portrait(key, art_id, {
            kind = art_kind,
            mirrored = opts.mirrored == true,
            scale = opts.scale or 1.65,
        })
        renderer.set_pose(key, {
            dx = opts.dx or 0,
            dy = opts.dy or 0,
            scaleX = opts.scaleX or 1,
            scaleY = opts.scaleY or 1,
            rotZ = opts.rotZ or 0,
            mirrored = opts.mirrored == true,
            flash = opts.flash or 0,
            opacity = opts.opacity or 1,
            visible = true,
        })
        return key
    end

    function pool.pose(tag, pose)
        local key = tag_to_slot[tag]
        if not key then return end
        renderer.set_pose(key, pose)
    end

    function pool.get_key(tag)
        return tag_to_slot[tag]
    end

    return pool
end

-- Verified single-channel audio player with min-gap throttle.
function M.new_audio()
    local inst, stop_fn, last_t = nil, nil, -10
    local clock = 0
    local audio = {}

    function audio.tick(dt)
        clock = clock + math.max(0, dt or 0)
    end

    function audio.stop()
        if inst ~= nil and type(stop_fn) == "function" then
            pcall(stop_fn, inst)
        end
        inst, stop_fn = nil, nil
    end

    function audio.play(key_or_id, enabled)
        if enabled == false then return end
        local sid = type(key_or_id) == "number" and key_or_id or M.SOUND_IDS[key_or_id]
        if not sid then return end
        if clock - last_t < 0.08 then return end
        local g = _G and rawget(_G, "game")
        if type(g) ~= "table" then return end
        local ga = g["audio"]
        local play, stop
        if type(ga) == "table" then play, stop = ga.play, ga.stop end
        if type(play) ~= "function" or type(stop) ~= "function" then
            play, stop = g.PlayAudio2D, g.StopAudio
        end
        if type(play) ~= "function" or type(stop) ~= "function" then return end
        audio.stop()
        local ok, handle = pcall(play, sid)
        if ok then
            inst, stop_fn, last_t = handle, stop, clock
        end
    end

    return audio
end

return M
