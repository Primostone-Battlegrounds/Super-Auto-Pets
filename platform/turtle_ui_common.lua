-- Shared visual helpers, 9-slice plate setup, strict Best-Fit 13-slot PortraitPool (11x44L + 2x20L),
-- SSOT warm FFT-verified SFX catalog delegation, and unified 2-voice natural-tail audio arbiter.
local portrait_renderer = require("turtle_portrait_renderer")
local art_catalog = require("autopets.art_turtle")
local petpedia = require("turtle_petpedia")
local audio_catalog = require("autopets.audio_catalog")

local viewport = require("turtle_ui_viewport")
local M = {}

local team_x, team_y, team_w, drop_w = {160, 38, -83, -205, -326}, 56, 104, 64
-- BEGIN SOLO SINGLE ROOT
team_x, team_y, team_w, drop_w = {96, 0, -96, -192, -288}, 83, 92, 46
-- END SOLO SINGLE ROOT
M.COORDS = {
    shop_team_x = team_x, shop_team_y = team_y,
    shop_team_hit_w = team_w, shop_team_hit_h = 152, shop_drop_half_width = {[true] = 64, [false] = drop_w},
    shop_offer_x = {-365, -256, -147, -38, 70}, shop_food_x = {224, 333},
    shop_reward_x = 454, shop_shelf_y = -132,
    shop_offer_hit_w = 100, shop_offer_hit_h = 152,
    shop_stats = {x = 27, y = -44, face_size = {40, 38}, value_size = {48, 44}},
    shop_tooltip = {x = 0, y = 0, w = 360, h = 144, subject_x = -137, subject_from_top = 36},
    -- BEGIN SOLO SINGLE ROOT
    shop_tooltip_solo = {x = 0, y = 0, w = 300, h = 144, subject_x = -118, subject_from_top = 22},
    -- END SOLO SINGLE ROOT
    shop_reroll = {x = -491, y = -304, w = 276, h = 102},
    shop_battle = {x = 440, y = -304, w = 378, h = 102},
    shop_ctx_single = {x = 62, y = -304, w = 372, h = 102},
    shop_ctx_left = {x = -116, y = -304, w = 216, h = 88},
    shop_ctx_right = {x = 116, y = -304, w = 216, h = 102},
    shop_toast = {
        y = -225, inner_height = 40, rim_inset = 3, text_inset = 12, max_lift = 4,
        single_width = 560, split_width = 580, split_text_x = -55, split_text_width = 438,
        skip_x = 223, skip_face = {96, 32}, skip_hit = {104, 44}, shelf_bottom = -198,
    },
    name_picker = {
        words_x = {-384, 0, 384}, words_y = {96, -101}, word_size = {288, 94},
        title = {0, 319, 540, 64},
        preview = {-306, -307, 550, 70}, commit = {491, -304, 238, 86},
        shadow = {0, -43, 144, 50},
    },
    battle_player_x = {-109, -211, -314, -416, -518}, battle_enemy_x = {109, 211, 314, 416, 518}, battle_y = -120,
    battle_keys_x = {-232, -116, 0, 116, 232}, battle_keys_y = 303,
    battle_hud_y = -322, battle_hud_h = 46,
    battle_hud_left = {x = -372, w = 496}, battle_hud_right = {x = 372, w = 496},
    lobby_mascot_x = {-516, -400, -285, 285, 400, 516}, lobby_mascot_y = -237,
    settlement_x = {-280, -140, 0, 140, 280}, settlement_y = 16,
    codex_grid_x = {-270, -149, -28, 93},
    codex_grid_y = {136, 38, -60, -158},
    -- BEGIN SOLO SINGLE ROOT
    codex_tier_rows_y = {110, 38, -34, -106, -178, -250},
    -- END SOLO SINGLE ROOT
    codex_preview_x = 346, codex_preview_y = 136,
    standings_row_y = {207, 146, 85, 24, -37, -98, -159, -220},
}

M.SLOT_CAPS = {44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 20, 20}

M.AUDIO_CATALOG = audio_catalog
M.SOUND_IDS = audio_catalog.SOUND_IDS
M.MAX_VOICES = audio_catalog.MAX_VOICES

-- Runtime mirror of platform/turtle_theme.mjs Baton 2 tokens
M.THEME = {
    orange_primary = "#FF7C18",
    orange_flat = "#FF6900",
    battle_ink = "#521800",
    orange_ink = "#632708",
    primary_ink = "#FFC29A",
    shop_action_ink = "#381E0A",
    shop_disabled_face = "#E7E3DB",
    shop_disabled_ink = "#575047",
    lobby_button_ink = "#622A08",
    orange_bevel = "#D45806",
    orange_highlight = "#FFAA4C",
    secondary_cream = "#EFE0BC",
    shop_toast_fill = "#FFF4DA",
    shop_coach_fill = "#FFE8A3",
    shop_toast_error_fill = "#FFE2E7",
    shop_coach_skip_fill = "#E8C987",
    shop_coach_skip_ink = "#56361F",
    secondary_bevel = "#D4BC8B",
    hud_badge_bg = "#F4F4F1",
    action_green = "#46A826",
    action_blue = "#3DAEE8",
    action_red = "#E53935",
    action_gold = "#FFB81C",
    parchment = "#FFF8E8",
    parchment_warm = "#F5ECD7",
    parchment_inset = "#F3E7CB",
    parchment_frozen = "#9BE3FF",
    parchment_green = "#EAF6E0",
    parchment_gold = "#FFE8A3",
    parchment_rose = "#FFF5F3",
    slot_selected = "#FFE234",
    slot_reward = "#FBE39A",
    pad_stone = "#BEB59C",
    pad_legal = "#CBE89E",
    pad_selected = "#FFE234",
    pad_shadow = "#8C6B1A",
    ink = "#26170B",
    ink_muted = "#5C452D",
    ink_out = "#8A7F70",
    cream = "#FFFDF7",
    row_self = "#FFE7A8",
    row_alive = "#F5ECD7",
    row_out = "#E8E2D4",
    cta_primary = "#46A826",
    cta_champion = "#FFB81C",
    cta_teal = "#3DAEE8",
    cta_honey = "#FFB81C",
    cta_danger = "#E53935",
    cta_danger_lip = "#A61F1C",
    cta_disabled = "#A09A92",
    cta_disabled_lip = "#8A847C",
    cta_disabled_ink = "#DCD6CC",
    name_prefix = "#0036A0",
    name_prefix_selected = "#7E99CE",
    name_suffix = "#008433",
    name_suffix_selected = "#7FC99B",
    name_selected_border = "#7E8082",
    name_title_ink = "#103764",
    name_shadow = "#9A905A",
    dark_grass = "#192E0E",
    hud_pill_fill = "#FFFFFF",
    hud_pill_border = "#080000",
    hud_tier_bg = "#1C2B20",
    lv_dark_bg = "#1A1410",
    lv_gold = "#FFD34E",
    float_dark = "#22344A",
    battle_chrome_manual = "#375680",
    pad_coach = "#FFB830",
    pad_coach_hi = "#FFE27A",
    price_coach = "#FFD45C",
    cta_battle_coach = "#FF9E2C",
    heart_on = "#E53535",
    heart_off = "#9E9386",
    scrim = "#122A14",
    battle_vs_left_ink = "#007CC4",
    battle_vs_right_ink = "#DC4A0A",
    settle_scrim = "#07131E",
    settle_navy = "#0E2638",
    settle_drawer = "#0B1F32",
    settle_header = "#123A5C",
    settle_pill = "#173A56",
    settle_slot_empty = "#0B1D2E",
    settle_btn_sec = "#1B4970",
    settle_btn_azure = "#176BA9",
    settle_sub_text = "#B8D6EE",
    row_self_sap = "#FF6900",
    row_self_badge = "#C44B00",
    row_alive_sap = "#1B8AE6",
    row_alive_badge = "#12538C",
    row_out_sap = "#455463",
    row_out_badge = "#2F3B47",
    row_out_ink = "#C8D4E0",
    tier_unlock_glow = "#00E5FF",
    tier_unlock_scrim = "#060D14",
    dex_scrim = "#05131E",
    dex_rim = "#041522",
    dex_navy = "#002639",
    dex_header = "#000C1B",
    dex_divider = "#0E5A82",
    dex_tile = "#073046",
    dex_stage = "#092438",
    dex_tab = "#0D344D",
    dex_tab_ink = "#D8EEF8",
    dex_skill_bg = "#061B2B",
    dex_trigger_bg = "#0F3A58",
    dex_page_btn = "#134160",
    dex_page_dis = "#0B2233",
    dex_page_dis_ink = "#5A7A91",
    tip_title_coral = "#B64C35",
    tip_body_ink = "#1A1A1A",
    tip_muted_ink = "#6B7280",
    tip_divider = "#D5DCE4",
    tip_tier_bg = "#EEF2F6",
    tip_preview_name = "#B64C35",
    tip_preview_desc = "#374151",
}

function M.perk_badge(id, pool)
    local lookup = pool and pool.lookup or art_catalog.get
    local layers = id and lookup(id, "perk")
    return layers and layers.badge or nil
end

M.ICON_ID = {
    rect = 100001,
    circle = 100002,
    atk_fist = 110018,
    heart = 103102,
    heart_mono = 100186,
    coin = 105077,
    star = 100188,
    ice_cube = 105020,
    snowflake = 102004,
    ice_flake = 105274,
    reticle = 106026, formation_stone = 107401,
    pause = 101019,
    play = 101018,
    battle_repeat = 100174,
    battle_step = 100181,
    return_arrow = 100172, battle_menu = 101061,
    rounded_plate_xs = 106001,
    small_rounded_square = 106003,
    rounded_plate_md = 106005,
    rounded_ring_md = 106006,
    rounded_plate = 106007,
    rounded_ring_lg = 106008,
    parchment_soft = 107103,
    skull = 102034,
    crown = 102024,
    win_mark = 105114,
    bolt = 100139,
}

function M.clip_text(s, max_chars)
    s = tostring(s or "")
    if not utf8 or not utf8.len or not utf8.offset then
        return #s > max_chars * 3 and (string.sub(s, 1, max_chars * 3) .. "…") or s
    end
    local len = utf8.len(s)
    if not len or len <= max_chars then return s end
    local cut = utf8.offset(s, max_chars)
    return cut and (string.sub(s, 1, cut - 1) .. "…") or s
end

-- G1 unified resource/stat tags (Attack first, HP second, zero +X/+Y or +X攻 drift)
M.FOOD_TAG = {
    apple = "攻+1 命+1", honey = "亡语蜜蜂", cupcake = "临 攻+3 命+3", meat_bone = "攻+3",
    sleeping_pill = "触发阵亡", cake = "售得+1金", garlic = "减伤 2", salad_bowl = "2友 攻+1 命+1",
    bread = "回合 命+7", canned_food = "商店 攻+1 命+1", pear = "攻+2 命+2", chili = "后排 5 伤",
    chocolate = "经验 +1", sushi = "3友 攻+1 命+1", melon = "免伤 20", mushroom = "复活 攻1 命1",
    pizza = "2友 攻+2 命+2", steak = "首击 攻+20", milk = "攻+1 命+2", better_milk = "攻+2 命+4",
    best_milk = "攻+3 命+6", chocolate_milk = "攻+1", better_chocolate_milk = "攻+2",
    best_chocolate_milk = "攻+3", bread_crumbs = "攻+1", better_apple = "攻+2 命+2", best_apple = "攻+3 命+3",
    -- Miliastra release server 12 foods
    dew_berry = "攻+1 命+1", sun_seed = "攻+2", stone_jelly = "命+3", glow_bun = "攻+2 命+1",
    wind_rice = "攻+2 命+2", golden_reed = "攻+1 命+3", clear_plum = "攻+2 命+3", fennel_twist = "邻 攻+2 命+1",
    honeyed_taro = "攻+3 命+3", pearl_broth = "邻 攻+1 命+3", winter_roselle = "攻+4 命+3", night_orchard = "邻 攻+2 命+3",
}

-- Single Source of Truth delegation to turtle_petpedia.lua (zero duplicate regex logic)
M.normalize_stat_text = petpedia.normalize_stat_text
M.strip_leading_trigger = petpedia.strip_leading_trigger

M.STRETCH_PLATES = {
    "SettlementBase/CardPaper", "SettlementBase/HeaderRibbon",
    "PetpediaBase/BookPaper", "PetpediaBase/DetailStage",
    "PetpediaBase/RowDieBg1", "PetpediaBase/RowDieBg2", "PetpediaBase/RowDieBg3", "PetpediaBase/RowDieBg4",
    -- BEGIN SOLO SINGLE ROOT
    "PetpediaBase/BookRim", "PetpediaBase/RowDieBg5", "PetpediaBase/RowDieBg6",
    "PetpediaBase/SelectedTileBg", "PetpediaBase/NavRail", "PetpediaBase/PetPanel", "PetpediaBase/FoodsPanel",
    "LobbyFront/CrestShadow", "LobbyFront/CrestTrim", "LobbyFront/CrestFace", "LobbyFront/TipShadow",
    -- END SOLO SINGLE ROOT
    "TopHud/GoldRim", "TopHud/GoldBg", "TopHud/LivesRim", "TopHud/LivesBg",
    "TopHud/WinsRim", "TopHud/WinsBg", "TopHud/RoundRim", "TopHud/RoundBg",
    "TopHud/BtnStandingsBg", "TopHud/BtnCodexBg", "TopHud/BtnSettingsBg", "TopHud/BtnLobbyBg",
    "LobbyFront/BtnRoomBg", "LobbyFront/BtnArenaBg",
    -- BEGIN FRIEND DUEL
    "LobbyFront/BtnContinueBg", "LobbyFront/BtnAbandonBg",
    -- END FRIEND DUEL
    "LobbyFront/BtnCodexBg", "LobbyFront/BtnSettingsBg", "LobbyFront/BtnGuideBg", "LobbyFront/BtnExitBg",
    -- BEGIN SOLO SINGLE ROOT
    "ShopFront/Tooltip/TipRim",
    -- END SOLO SINGLE ROOT
    "ShopFront/Tooltip/Paper", "ShopFront/Tooltip/PreviewBg",
    "ShopFront/BtnRerollBg", "ShopFront/BtnRerollIcon", "ShopFront/BtnCtxPrimaryBg", "ShopFront/BtnCtxActionBg",
    "ShopFront/ToastRim", "ShopFront/ToastBg", "ShopFront/BtnBattleBg", "ShopFront/BtnFoodNextBg", "ShopFront/BtnCoachSkipBg",
    "BattleFront/BtnPrevBg", "BattleFront/BtnPauseBg", "BattleFront/BtnNextBg", "BattleFront/BtnSpeedBg", "BattleFront/BtnSkipBg",
}

M.STRETCH_PLATES_OVERLAY = {
    "SettlementFront/BtnReplayBg", "SettlementFront/BtnNextRoundBg",
    "SettlementFront/BtnFastForwardBg", "SettlementFront/BtnToLobbyBg",
    -- BEGIN SOLO SINGLE ROOT
    "PetpediaFront/CodexTabs/BtnCloseBg", "PetpediaFront/CodexGrid/BtnPrevPageBg", "PetpediaFront/CodexGrid/BtnNextPageBg",
    "PetpediaFront/CodexTabs/Section1Bg", "PetpediaFront/CodexTabs/Section2Bg",
    "PetpediaFront/CodexTabs/Section3Bg", "PetpediaFront/CodexTabs/Section4Bg",
    "PetpediaFront/CodexTabs/Section5Bg", "PetpediaFront/CodexTabs/Section6Bg",
    "PetpediaFront/CodexTabs/Section7Bg",
    "PetpediaFront/CodexTabs/Section1Rim", "PetpediaFront/CodexTabs/Section2Rim",
    "PetpediaFront/CodexTabs/Section3Rim", "PetpediaFront/CodexTabs/Section4Rim",
    "PetpediaFront/CodexTabs/Section5Rim", "PetpediaFront/CodexTabs/Section6Rim",
    "PetpediaFront/CodexTabs/Section7Rim",
    "PetpediaFront/CodexGrid/DetailStatsBg",
    -- END SOLO SINGLE ROOT
    "BattleMenu/MenuBg", "BattleMenu/BtnBattleReplayBg", "BattleMenu/BtnBattleLobbyBg", "BattleMenu/BtnMatchAbandonBg",
    "Overlays/ModalPaper", "Overlays/ModalHeaderBg", "Overlays/OverlayPlate8",
    "Overlays/OverlayPlate1", "Overlays/OverlayPlate2", "Overlays/OverlayPlate3",
    "Overlays/OverlayPlate4", "Overlays/OverlayPlate5", "Overlays/OverlayPlate6", "Overlays/OverlayPlate7",
}

local overlay_stage

function M.is_displayed(node)
    if not node then return false end
    while node do
        if node.alive == false or node.activeInHierarchy == false or node.active == false or node.visible == false then return false end
        node = node.parent
    end
    return true
end

function M.opt_path(parent, path)
    if not parent then return nil end
    local ok, node = pcall(parent.FindChild, parent, path)
    return ok and node or nil
end

function M.refresh_overlay_stage(stage, local_panels)
    if not stage then overlay_stage = nil; return end
    if local_panels then overlay_stage = local_panels; return overlay_stage end
    -- BEGIN LEGACY OVERLAY
    if not game or type(game.GetClientUIRoots) ~= "function" then
        -- Lua renderer unit hosts can still mount the pre-split layout under Stage.
        overlay_stage = M.opt_child(stage, "Overlays") and stage or nil
        return overlay_stage
    end
    local ok, roots = pcall(game.GetClientUIRoots)
    if ok and type(roots) == "table" then
        for _, root in ipairs(roots) do
            local s2 = M.opt_child(root, "Stage2")
            if s2 and M.is_displayed(root) and M.is_displayed(s2) then overlay_stage = s2; return s2 end
        end
    end
    -- END LEGACY OVERLAY
    overlay_stage = nil
end

function M.get_overlay_stage(stage)
    return overlay_stage or stage
end

function M.find_overlay_child(stage_or_s2, path)
    local s2 = M.get_overlay_stage(stage_or_s2)
    if not s2 or type(path) ~= "string" then return nil end
    if type(s2.FindChild) == "function" then
        local ok, node = pcall(s2.FindChild, s2, path)
        if ok and node then return node end
    end
    local cur = s2
    for part in string.gmatch(path, "[^/]+") do
        cur = M.opt_child(cur, part)
        if not cur then return nil end
    end
    return cur
end

local OVERLAY_HIDE_GROUPS = {"SettlementFront", "PetpediaFront", "BattleMenu", "StandingsTable", "StandingsCrown"}
function M.hide_overlay_groups(stage_or_s2)
    local s2 = M.get_overlay_stage(stage_or_s2)
    if not s2 then return end
    for i = 1, #OVERLAY_HIDE_GROUPS do
        local g = M.opt_child(s2, OVERLAY_HIDE_GROUPS[i])
        if g then M.set_vis(g, false) end
    end
end

function M.apply_9slice_plates(stage, stage2)
    local stretch = Enum and Enum.ImageType and Enum.ImageType.Stretch
    if not stretch then return end
    local function set_stretch(root, path)
        local ok, node = pcall(root.FindChild, root, path)
        if ok and node then pcall(function() node.imageType = stretch end) end
    end
    local function apply(root, paths)
        if not root or type(root.FindChild) ~= "function" then return end
        for _, path in ipairs(paths) do
            set_stretch(root, path)
            local prefix = path:match("^(.-/Btn.+)Bg$")
            if prefix then
                set_stretch(root, prefix .. "Rim")
                set_stretch(root, prefix .. "Lip")
            end
        end
    end
    apply(stage, M.STRETCH_PLATES)
    apply(stage2 or M.get_overlay_stage(stage), M.STRETCH_PLATES_OVERLAY)
end

-- Unified MeadowBackdrop mode switcher (replaces legacy BattleRightBg, WoodShelfBg, ShopGrassFringeL/R).
-- Modes: "lobby" (home parade road), "shop" (dual upper+lower roads + organic dark bush + wood battle sign),
-- "battle" (single continuous road + 6 mowed grass bands / split-biome rocky crags).
local SKY_SUN = {104, 239}
local MEADOW_SHIFT = {
    lobby  = {sun = {241, 297}, cloud_dy = -16, mtn_dy = -28, forest_dy = -146, meadow_y = -178, meadow_h = 364, lip_y =  -3, road_y = -236, road_h =  96, stripes = {-52, -124, -318}},
    shop   = {sun = SKY_SUN, cloud_dy =  58, mtn_dy =  46, forest_dy =    0, meadow_y = -105, meadow_h = 510, lip_y = 143, road_y =   50, road_h = 108, stripes = {-32, -318, -214}},
    battle = {sun = SKY_SUN, cloud_dy = -56, mtn_dy = -74, forest_dy = -168, meadow_y = -189, meadow_h = 342, lip_y = -25, road_y = -126, road_h = 128, stripes = {-42, -202, -230}},
}

local function place_scene_band(bg, name, y, sy, sun_pos)
    local band = M.opt_child(bg, name)
    if not band then return end
    band:SetAnchoredPosition(0, y)
    if band.SetLocalScale then band:SetLocalScale(1.4, sy or 1, 1) end
    local sun = sun_pos and M.opt_child(band, "Sun")
    if sun then sun:SetAnchoredPosition(table.unpack(sun_pos)) end
    return band
end

local function set_scene_sprite(node, x, y, w, h, image_id, colour, rot)
    if not node then return end
    node:SetAnchoredPosition(x, y)
    if node.SetSizeDelta then node:SetSizeDelta(w, h) end
    if image_id and node.SetImage and Enum and Enum.ImageSource then
        node:SetImage(Enum.ImageSource.StaticReference, image_id)
    end
    if colour ~= nil then node.imageColor = colour end
    if rot ~= nil and node.SetLocalRotation then pcall(node.SetLocalRotation, node, 0, 0, rot) end
end

-- BEGIN SOLO SINGLE ROOT
-- The second shop road supplies eight battle scenery sprites, restored on exit.
local RIGHT_SCENE_THEMES = {
    -- Each vista uses the same five horizon slots. Keep silhouettes above the combat track.
    alpine = {
        sprites = {"#72C7F2", "#7799B7", "#E3F7FF", "#C7E4F4", "#A2BFE6", "#94C9DA", "#6CB2A9", "#C5DFE8"},
        skyline = {
            {338, 197, 338, 107, 105101}, {166, 100, 332, 214, 100003},
            {144, 48, 222, 102, 105071}, {521, 86, 374, 178, 100003},
            {502, 83, 124, 178, 105098},
        },
        boulder = "#D6F6FF", seam = "#2A4050",
    },
    desert = {
        sprites = {"#FFB17D", "#BC664C", "#FFF3B0", "#E68558", "#F9BA81", "#E69364", "#E59054", "#F0BA73"},
        skyline = {
            {404, 172, 133, 133, 100002}, {194, 66, 388, 141, 105137},
            {136, 94, 138, 194, 105071}, {579, 57, 456, 124, 105137},
            {564, 95, 216, 206, 105071},
        },
        boulder = "#D88C5C", seam = "#4A2918",
    },
    cavern = {
        sprites = {"#271D42", "#563C58", "#FFC2ED", "#8560AB", "#E39AD5", "#745B9D", "#A6B7FF", "#946475"},
        skyline = {
            {428, 194, 66, 104, 100004}, {197, 94, 394, 204, 105137},
            {136, 99, 92, 218, 100003}, {598, 91, 470, 190, 105137},
            {510, 74, 89, 173, 100003},
        },
        boulder = "#BC8ACE", seam = "#220F16",
    },
}
-- Identical ownership and draw order when the lower shelf returns to the shop.
local RIGHT_SCENE_SPRITES = {
    {"Rim",   450,    0, 900, 760, 100001, 0, 2},
    {"Fill",  450, -180, 900, 404, 100001, -0.5, 1},
    {"Lobe1"}, {"Lobe2"}, {"Lobe3"}, {"Lobe4"}, {"Lobe5"},
    {"Lobe6", 450, -126, 900, 128, 100001, 0, 0},
}
local road_states = setmetatable({}, {__mode = "k"})

local function pick_right_theme(seat)
    if not seat or seat % 3 == 1 then return nil end
    if seat % 3 == 2 then return RIGHT_SCENE_THEMES.alpine end
    return (seat % 6 == 0) and RIGHT_SCENE_THEMES.cavern or RIGHT_SCENE_THEMES.desert
end

local function paint_right_scene(stage, road, theme, extra)
    -- The projected stage survives native wrappers being recreated across frames.
    local colours = theme and theme.sprites
    local state = road_states[stage]
    if not state and not colours then return end
    if not state then
        local original = {}
        for i, spec in ipairs(RIGHT_SCENE_SPRITES) do
            local node = M.opt_child(road, spec[1])
            if not node or not node.GetAnchoredPosition or not node.GetSizeDelta or not node.SetImage then return end
            local x, y = node:GetAnchoredPosition()
            local w, h = node:GetSizeDelta()
            original[i] = {x, y, w, h, node.imageId, node.imageColor}
        end
        state = {original = original}
        road_states[stage] = state
    end
    if state.extra == extra and state.colours == colours then return end
    for i, spec in ipairs(RIGHT_SCENE_SPRITES) do
        local node = M.opt_child(road, spec[1])
        local x, y, w, h, image, colour = table.unpack(state.original[i])
        if colours then
            local horizon = theme.skyline[i - 2]
            if horizon then
                x, y, w, h, image = table.unpack(horizon)
            else
                x, y, w, h, image = table.unpack(spec, 2)
                y, h = y + spec[7] * extra, h + spec[8] * extra
            end
            colour = M.hex(colours[i])
        end
        node:SetAnchoredPosition(x, y)
        node:SetSizeDelta(w, h)
        node:SetImage(Enum.ImageSource.StaticReference, image)
        node.imageColor = colour
    end
    state.colours, state.extra = colours, extra
    if not colours then road_states[stage] = nil end
end
-- END SOLO SINGLE ROOT

local sign_states = setmetatable({}, {__mode = "k"})

local function paint_battle_signs(stage, bg, scr, mode, naming, right_theme, bw, extra)
    local post = M.opt_child(bg, "SignBattlePost")
    local board = M.opt_child(bg, "SignBattleBoard")
    if not post and not board then return end
    local battle_reuse = scr == "battle"
    local state = sign_states[stage]
    if battle_reuse and not state then
        local orig = {}
        for idx, pair in ipairs({{post, 0}, {board, -6}}) do
            local n = pair[1]
            if n and n.GetAnchoredPosition and n.GetSizeDelta then
                local x, y = n:GetAnchoredPosition()
                local w, h = n:GetSizeDelta()
                orig[idx] = {x, y, w, h, n.imageId or 100001, n.imageColor, pair[2]}
            end
        end
        state = {original = orig}
        sign_states[stage] = state
    end
    if battle_reuse then
        if right_theme then
            set_scene_sprite(post, 0, 0, 4, 760 + 2 * extra, 100001, M.hex(right_theme.seam, 120), 0)
            set_scene_sprite(board, 355, 20, 190, 96, 105071, M.hex(right_theme.boulder, 255), 0)
        else
            set_scene_sprite(post, 0, -344, bw, 26, 100001, M.hex("#80AE50", 220), 0)
            set_scene_sprite(board, 0, -62, bw, 12, 100001, M.hex("#568D40", 185), 0)
        end
        M.set_img_vis(post, true)
        M.set_img_vis(board, true)
        return
    end
    if state and state.original then
        for idx, n in ipairs({post, board}) do
            local o = state.original[idx]
            if n and o then
                set_scene_sprite(n, o[1], o[2], o[3], o[4], o[5], o[6], o[7])
            end
        end
        sign_states[stage] = nil
    end
    local show_sign = mode == "shop" and not naming
    M.set_img_vis(post, show_sign)
    M.set_img_vis(board, show_sign)
end

local SHOP_BUSH_LAYOUT = {
    {"BottomBushL", -450, -252, 480, 72},
    {"BottomBushM",    0, -254, 480, 68},
    {"BottomBushR",  450, -252, 480, 72},
}
local BATTLE_EXTRA_STRIPES = {
    {"BottomBushL", -258, 24, "#568D40", 225},
    {"BottomBushM", -286, 24, "#80AE50", 225},
    {"BottomBushR", -314, 24, "#568D40", 225},
}

function M.set_meadow_mode(stage, scr, naming, battle, solo)
    local bg = stage and M.opt_child(stage, "SceneBg")
    if not bg then return end
    local mode = (scr == "shop") and "shop" or ((scr == "lobby") and "lobby" or "battle")
    local cfg = MEADOW_SHIFT[mode]
    local extra = viewport.battle_extra_height(scr, solo)

    place_scene_band(bg, "Clouds", cfg.cloud_dy, nil, cfg.sun)
    place_scene_band(bg, "MountainRidge", cfg.mtn_dy)
    place_scene_band(bg, "ForestBack", cfg.forest_dy)
    place_scene_band(bg, "RoadUpper", cfg.road_y, cfg.road_h / 108)
    local lower = place_scene_band(bg, "RoadLower", -138)
    local show_lower = mode == "shop"
    local right_theme
    -- BEGIN SOLO SINGLE ROOT
    if lower then
        local hud = battle and battle.hud_snapshot
        local seat = battle and battle.opponent_seat
        right_theme = scr == "battle" and hud and hud.mode == "solo_room" and pick_right_theme(seat)
        paint_right_scene(stage, lower, right_theme, extra)
        if right_theme then
            lower:SetAnchoredPosition(0, 0)
            if lower.SetLocalScale then lower:SetLocalScale(1, 1, 1) end
            show_lower = true
        end
    end
    -- END SOLO SINGLE ROOT
    M.set_vis(lower, show_lower)

    local bw = 1760
    local sky = M.opt_child(bg, "SkyGrad")
    if sky then
        if mode == "shop" then
            sky:SetAnchoredPosition(0, 240)
            if sky.SetSizeDelta then sky:SetSizeDelta(bw, 260) end
            sky.imageColor = M.hex("#9CE8FE", 255)
        else
            sky:SetAnchoredPosition(0, 140 + extra / 2)
            if sky.SetSizeDelta then sky:SetSizeDelta(bw, 440 + extra) end
            sky.imageColor = M.hex("#8CE2FC", 255)
        end
    end

    local mb = M.opt_child(bg, "MeadowBase")
    if mb then
        local h = mode == "battle" and (cfg.meadow_h + 36) or cfg.meadow_h
        local my = mode == "battle" and (cfg.meadow_y - 18) or cfg.meadow_y
        mb:SetAnchoredPosition(0, my - extra / 2)
        if mb.SetSizeDelta then mb:SetSizeDelta(bw, h + extra) end
    end

    local lip = M.opt_child(bg, "MeadowShadowLip")
    if lip then
        lip:SetAnchoredPosition(0, cfg.lip_y)
        if lip.SetSizeDelta then lip:SetSizeDelta(bw, 14) end
    end

    set_scene_sprite(M.opt_child(bg, "GrassStripe1"), 0, cfg.stripes[1], bw,
        mode == "battle" and 22 or 30, nil, M.hex("#80AE50", 215))

    local gs2 = M.opt_child(bg, "GrassStripe2")
    if gs2 then
        if mode == "shop" then
            gs2:SetAnchoredPosition(0, -318)
            if gs2.SetSizeDelta then gs2:SetSizeDelta(bw, 112) end
            gs2.imageColor = M.hex(M.THEME.dark_grass, 255)
        elseif mode == "battle" then
            gs2:SetAnchoredPosition(0, cfg.stripes[2])
            if gs2.SetSizeDelta then gs2:SetSizeDelta(bw, 24) end
            gs2.imageColor = M.hex("#568D40", 225)
        else
            gs2:SetAnchoredPosition(0, cfg.stripes[2])
            if gs2.SetSizeDelta then gs2:SetSizeDelta(bw, 26) end
            gs2.imageColor = M.hex("#568D40", 180)
        end
    end

    local ms3 = M.opt_child(bg, "MeadowStripe3")
    if ms3 then
        ms3:SetAnchoredPosition(0, cfg.stripes[3])
        if ms3.SetSizeDelta then ms3:SetSizeDelta(bw, mode == "battle" and 24 or 28) end
        ms3.imageColor = M.hex("#80AE50", mode == "battle" and 225 or 210)
        M.set_img_vis(ms3, true)
    end

    -- Organic jagged #192E0E bottom bush silhouette in Shop; 3 extra mowed meadow stripes in Battle; hidden in Lobby.
    if mode == "shop" then
        local bush_tint = M.hex("#29411F", 255)
        for i = 1, #SHOP_BUSH_LAYOUT do
            local spec = SHOP_BUSH_LAYOUT[i]
            local node = M.opt_child(bg, spec[1])
            if node then
                set_scene_sprite(node, spec[2], spec[3], spec[4], spec[5], 105137, bush_tint, 0)
                M.set_img_vis(node, true)
            end
        end
    elseif mode == "battle" then
        local sx = right_theme and -440 or 0
        local sw = right_theme and 880 or bw
        for i = 1, #BATTLE_EXTRA_STRIPES do
            local spec = BATTLE_EXTRA_STRIPES[i]
            local node = M.opt_child(bg, spec[1])
            if node then
                set_scene_sprite(node, sx, spec[2], sw, spec[3], 100001, M.hex(spec[4], spec[5]), 0)
                M.set_img_vis(node, true)
            end
        end
    else
        for i = 1, #SHOP_BUSH_LAYOUT do
            M.set_img_vis(M.opt_child(bg, SHOP_BUSH_LAYOUT[i][1]), false)
        end
    end

    paint_battle_signs(stage, bg, scr, mode, naming, right_theme, bw, extra)
end

function M.set_plate_image(node, image_id, color)
    if not node then return end
    if image_id and node.SetImage and Enum and Enum.ImageSource then
        node:SetImage(Enum.ImageSource.StaticReference, image_id)
        local stretch = Enum.ImageType and Enum.ImageType.Stretch
        if stretch and (image_id == 100001 or image_id > 100006) then
            pcall(function() node.imageType = stretch end)
        end
    end
    if color ~= nil then node.imageColor = color end
end

local color_cache = {}
function M.rgba(r, g, b, a)
    a = a or 255
    local key = ((a & 0xFF) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)
    if color_cache[key] ~= nil then return color_cache[key] end
    local ctor = _G and rawget(_G, "Color")
    local v = (type(ctor) == "table" and type(ctor.FromRGBA) == "function") and ctor.FromRGBA(r, g, b, a)
        or (type(ctor) == "function" and ctor(r, g, b, a) or key)
    color_cache[key] = v; return v
end

function M.hex(s, a)
    local n = tonumber(string.gsub(s or "#FFFFFF", "#", ""), 16) or 0xFFFFFF
    return M.rgba((n >> 16) & 0xFF, (n >> 8) & 0xFF, n & 0xFF, a or 255)
end

function M.set_ui_text(node, text, role)
    if not node then return end
    if role == "damage" or role == "gain" then
        local size = role == "damage" and 54 or 32
        pcall(function() node.fontSize = size end)
    end
    node.text = (role and text ~= "") and ("<b>" .. text .. "</b>") or text
end

function M.quantize_alpha(v)
    local c = math.max(0, math.min(1, tonumber(v) or 0))
    if c <= 0 then return 0 end
    if c >= 1 then return 255 end
    return math.min(255, math.floor((c * 255) / 32 + 0.5) * 32)
end

function M.set_stat_val(node, val)
    if not node then return end
    local n = tonumber(val) or 0
    node.text = tostring(n)
    local sc = n >= 100 and 0.74 or (n >= 10 and 0.94 or 1)
    if node.SetLocalScale then pcall(node.SetLocalScale, node, sc, sc, 1) end
end

M.TIER_HEX = {"#41783D", "#357B9E", "#8354A8", "#A45B13", "#B83D32", "#946A12"}
function M.tier_badge_info(tier, entry_kind, generated, rare)
    if entry_kind == "perk" then return "装备", M.hex("#6B533E") end
    if entry_kind == "token" then return "召唤", M.hex("#6B533E") end
    if generated then return "衍生", M.hex("#6B533E") end
    local t = math.max(1, math.min(6, tonumber(tier) or 1))
    return "★" .. tostring(t), M.hex(M.TIER_HEX[rare and 6 or t])
end

function M.opt_child(parent, name)
    if not parent then return nil end
    local ok, ch = pcall(parent.GetChild, parent, name)
    return ok and ch or nil
end
function M.set_vis(node, on)
    if not node then return end
    if on then node:SetActive(true); node:SetVisible(true) else node:SetVisible(false); node:SetActive(false) end
end
function M.set_img_vis(node, on) if node then node:SetVisible(on == true) end end
M.LIFE_HEART_SLOTS, M.LIFE_HEART_SIZE, M.LIFE_HEART_PITCH = 5, 18, 22
local C_WHITE = M.hex("#FFFFFF", 255)
local C_HEART_ON, C_HEART_OFF = M.hex(M.THEME.heart_on), M.hex(M.THEME.heart_off)

function M.apply_heart_sprite(node, filled)
    if not node then return end
    if node.SetImage and Enum and Enum.ImageSource then
        node:SetImage(Enum.ImageSource.StaticReference, M.ICON_ID.heart_mono)
    end
    node.imageColor = filled and C_HEART_ON or C_HEART_OFF
end

function M.set_life_heart(stage, index, filled, x, y, size)
    local heart = stage:GetChild("Heart" .. index)
    M.set_img_vis(heart, filled ~= nil)
    if filled ~= nil then
        heart:SetAnchoredPosition(x, y)
        heart:SetSizeDelta(size, size)
        M.apply_heart_sprite(heart, filled == true)
    end
end

function M.hide_life_stats(stage)
    for i = 1, M.LIFE_HEART_SLOTS do M.set_life_heart(stage, i, nil) end
    M.set_img_vis(stage:GetChild("WinVal"), false)
    M.set_img_vis(stage:GetChild("Summary"), false)
end

local overlay_button_plates = {}

function M.set_overlay_button_plates(prefix, plates)
    overlay_button_plates[prefix] = plates
end

local BUTTON_PARTS = {"Rim", "Lip", "Bg", "Shine", "Icon", "IconBack", "IconFoot", "IconMirror", "Coin", "AliveIcon", "RankIcon", "Label", "Badge", "Dice"}
local function button_parts(parent, prefix)
    local parts, lobby_icons = {}, M.opt_child(parent, "LobbyIcons")
    local shine_is_borrowed
    -- BEGIN FRIEND DUEL
    shine_is_borrowed = prefix == "BtnArena" and overlay_button_plates.BtnContinue
    -- END FRIEND DUEL
    for _, suffix in ipairs(BUTTON_PARTS) do
        local name = prefix .. suffix
        local node = M.opt_child(parent, name) or M.opt_child(lobby_icons, name)
        if node and not (shine_is_borrowed and suffix == "Shine") then
            parts[#parts + 1] = node
            if suffix == "IconMirror" then parts.mirrored_icon = node end
        end
    end
    return parts
end

function M.set_btn_vis(parent, prefix, on)
    for _, node in ipairs(button_parts(parent, prefix)) do M.set_vis(node, on) end
    -- BEGIN FRIEND DUEL
    if prefix == "BtnContinue" then
        local borrowed = overlay_button_plates.BtnContinue
        if borrowed then M.set_vis(borrowed[1], on) end
    end
    -- END FRIEND DUEL
    M.set_vis(M.opt_child(parent, prefix .. "Hit"), on)
end
M.FLAT_DOUBLE_BUTTONS = {
    BtnReroll = true, BtnCtxAction = true, BtnBattle = true, NameCommit = true, BtnNextRound = true,
    BtnCodex = true, BtnStandings = true, BtnSettings = true, BtnLobby = true,
}
M.FLAT_DOUBLE_HOVER_DY = 7
local flat_btn_state = {}

local function is_flat_double(parent, prefix)
    local rim = M.opt_child(parent, prefix .. "Rim")
    if rim and rim.imageId == M.ICON_ID.rounded_plate_md then return true end
    return M.FLAT_DOUBLE_BUTTONS[prefix] == true
        and (not parent or (parent.name ~= "LobbyFront" and M.opt_child(parent, prefix .. "Shine") == nil))
end

function M.set_btn_pos(parent, prefix, x, y, h)
    local rim = M.opt_child(parent, prefix .. "Rim")
    local lip = M.opt_child(parent, prefix .. "Lip")
    local bg = M.opt_child(parent, prefix .. "Bg")
    local shine = M.opt_child(parent, prefix .. "Shine")
    local ico = M.opt_child(parent, prefix .. "Icon")
    local lbl = M.opt_child(parent, prefix .. "Label")
    local hit_n = M.opt_child(parent, prefix .. "Hit")
    if rim then rim:SetAnchoredPosition(x, y) end
    if lip then lip:SetAnchoredPosition(x, y) end
    if bg then bg:SetAnchoredPosition(x, y + ((rim and not is_flat_double(parent, prefix)) and 2 or 0)) end
    if shine then shine:SetAnchoredPosition(x, y + math.floor((h or 48) / 2) - 9) end
    if ico then ico:SetAnchoredPosition(x, y) end
    if lbl then lbl:SetAnchoredPosition(x, y + 1) end
    if hit_n then hit_n:SetAnchoredPosition(x, y) end
end
local function size_part(parent, name, w, h)
    local part = M.opt_child(parent, name)
    if part and part.SetSizeDelta then part:SetSizeDelta(w, h) end
end
function M.set_btn_size(parent, prefix, w, h)
    local rim = M.opt_child(parent, prefix .. "Rim")
    if is_flat_double(parent, prefix) then
        local edge = h <= 64 and 6 or 8
        size_part(parent, prefix .. "Rim", w + 2, h + 2)
        size_part(parent, prefix .. "Lip", w + 2 - edge, h + 2 - edge)
        size_part(parent, prefix .. "Bg", w + 2 - edge * 2, h + 2 - edge * 2)
    else
        size_part(parent, prefix .. "Rim", w, h)
        size_part(parent, prefix .. "Lip", w - 6, h - 6)
        size_part(parent, prefix .. "Bg", rim and w - 8 or w, rim and h - 13 or h)
        size_part(parent, prefix .. "Shine", math.max(14, w - 34), 3)
    end
    size_part(parent, prefix .. "Label", math.max(40, w - 16), math.max(34, h - 4))
    size_part(parent, prefix .. "Hit", w, h)
end

function M.set_btn_rect(parent, prefix, x, y, w, h)
    M.set_btn_pos(parent, prefix, x, y, h)
    M.set_btn_size(parent, prefix, w, h)
end

function M.set_flat_btn_state(prefix, state)
    flat_btn_state[prefix] = state
end

function M.clear_flat_btn_state(prefix)
    flat_btn_state[prefix] = nil
end

function M.apply_btn_style(parent, prefix, fill, ink, pressed)
    local c, h, t = M.opt_child, M.hex, M.THEME
    local bg, lbl, lip = c(parent, prefix .. "Bg"), c(parent, prefix .. "Label"), c(parent, prefix .. "Lip")
    local is_primary = fill == h(t.orange_primary) or fill == h(t.cta_battle_coach)
    if bg then bg.imageColor = fill
    elseif lbl then pcall(function() lbl.bgColor = fill end) end
    if is_flat_double(parent, prefix) then
        local ok = is_primary or fill == h(t.orange_flat) or pressed ~= nil
        flat_btn_state[prefix] = ok and {fill = fill, ink = ink, pressed = pressed}
        local rim = c(parent, prefix .. "Rim")
        if rim then rim.imageColor = C_WHITE end
        if lip then lip.imageColor = h(ok and "#080000" or "#4A443E") end
    else
        if lip then
            lip.imageColor = is_primary and h(t.orange_bevel)
                or (fill == h(t.secondary_cream) and h(t.secondary_bevel))
                or (fill == h(t.cta_danger) and h(t.cta_danger_lip))
                or h(t.cta_disabled_lip)
        end
        M.set_img_vis(c(parent, prefix .. "Shine"), is_primary)
    end
    if lbl and ink then pcall(function() lbl.fontColor = ink end) end
end

local function apply_flat_press_extras(p, prefix, face, ink)
    if prefix == "BtnReroll" then
        local pips = M.opt_child(p, "BtnRerollCoin")
        if pips then pips.imageColor = face end
    elseif prefix == "BtnCtxAction" then
        local coin = M.opt_child(p, "BtnSellCoin")
        if coin and coin.imageId ~= M.ICON_ID.coin then coin.imageColor = ink end
    end
end

local function press_colours(st, on, style)
    if not on then
        local ink = st.ink or M.hex(M.THEME.battle_ink)
        return ink, st.fill, st.lip_fill or M.hex("#080000"), st.icon_fill or ink
    end
    local ink = (style or st.pressed) and C_WHITE or M.hex("#4A1500")
    return ink, st.pressed or M.hex(style and "#594B41" or "#993E00"), M.hex("#080000"), ink
end

function M.set_flat_press(p, prefix, on, style)
    local st = style or (p and prefix and flat_btn_state[prefix])
    if not st then return false end
    local c, h = M.opt_child, M.hex
    local r, l, b = st.rim or c(p, prefix .. "Rim"), st.lip or c(p, prefix .. "Lip"), st.bg or c(p, prefix .. "Bg")
    local lb, ic = st.lbl or c(p, prefix .. "Label"), c(p, prefix .. "Icon")
    local k, face, lip, icon = press_colours(st, on, style)
    if r then r.imageColor = on and h("#929999") or st.rim_fill or C_WHITE end
    if l then l.imageColor = lip end
    if b then b.imageColor = face end
    if lb then pcall(function() lb.fontColor = k end) end
    if ic and not st.skip_icon then ic.imageColor = icon end
    apply_flat_press_extras(p, prefix, face, k)
    return true
end

function M.set_battle_press(p, on)
    return M.set_flat_press(p, "BtnBattle", on)
end

function M.shift_button_parts(parts, base, dy)
    base = base or {}
    for i, n in ipairs(parts) do
        if n.alive ~= false then
            if not base[i] and n.GetAnchoredPosition then
                local ok, x, y = pcall(n.GetAnchoredPosition, n)
                if ok and type(x) == "number" then base[i] = {x, y} end
            end
            local p = base[i]
            if p and n.SetAnchoredPosition then pcall(n.SetAnchoredPosition, n, p[1], p[2] + (dy or 0)) end
        end
    end
    return base
end

function M.get_button_parts(parent, prefix, center_on_hit)
    local parts, overlay_plates = button_parts(parent, prefix), overlay_button_plates[prefix]
    if is_flat_double(parent, prefix) then
        parts.flat_prefix = prefix
        local bg, lip = M.opt_child(parent, prefix .. "Bg"), M.opt_child(parent, prefix .. "Lip")
        local lbl, icon = M.opt_child(parent, prefix .. "Label"), M.opt_child(parent, prefix .. "Icon")
        if bg then
            parts.style = {fill = bg.imageColor, ink = lbl and lbl.fontColor,
                lip_fill = lip and lip.imageColor, icon_fill = icon and icon.imageColor}
            -- BEGIN SOLO SINGLE ROOT
            if parent.name == "CodexTabs" then
                local rim = M.opt_child(parent, prefix .. "Rim")
                parts.style.rim_fill = rim and rim.imageColor
            end
            -- END SOLO SINGLE ROOT
        end
    end
    parts.parent = parent
    local hit = center_on_hit and M.opt_child(parent, prefix .. "Hit")
    if hit and hit.GetAnchoredPosition then
        local x, y = hit:GetAnchoredPosition()
        parts.scale_center = {x, y}
    end
    if prefix == "BtnCtxAction" then
        local icon = M.opt_child(parent, "BtnSellCoin")
        if icon then parts[#parts + 1] = icon end
    end
    parts.centered_count = #parts
    if overlay_plates then
        if overlay_plates.style and overlay_plates.owner == parent then parts.flat_prefix, parts.style = prefix, overlay_plates.style end
        for _, plate in ipairs(overlay_plates) do parts[#parts + 1] = plate end
    end
    return parts
end

function M.scale_button_parts(parts, sx, sy)
    local center = parts.scale_center
    if center and not parts.scale_positions then parts.scale_positions = {} end
    for i, node in ipairs(parts) do
        if node.alive ~= false then
            -- Borrowed overlay plates can have a different parent and are scaled in place.
            if center and i <= parts.centered_count and node.GetAnchoredPosition and node.SetAnchoredPosition then
                local pos = parts.scale_positions[i]
                if not pos then
                    pos = {node:GetAnchoredPosition()}
                    parts.scale_positions[i] = pos
                end
                node:SetAnchoredPosition(center[1] + (pos[1] - center[1]) * sx,
                    center[2] + (pos[2] - center[2]) * sy)
            end
            pcall(node.SetLocalScale, node, node == parts.mirrored_icon and -sx or sx, sy, 1)
        end
    end
end

function M.level_text(level, xp)
    level, xp = level or 1, xp or 0
    if level >= 3 then return "Lv3 ★★★" end
    local count = level == 2 and 3 or 2
    local filled = math.max(0, math.min(count, level == 2 and xp - 2 or xp))
    return "Lv" .. level .. " " .. string.rep("●", filled) .. string.rep("○", count - filled)
end

local function has_baked_rim(raw)
    local lim = math.min(#raw, 12)
    for i = 1, lim do
        local L = raw[i]
        local r, g, b = L[6] or 0, L[7] or 0, L[8] or 0
        if r >= 252 and g >= 250 and b >= 242 then return true end
    end
    return false
end

-- Sticker contour lookup with P0-1 token fallback & baked-rim skip (zero eye truncation).
function M.make_sticker_lookup(art)
    local cache = {}
    return function(id, kind)
        if not id then return nil end
        local key = tostring(kind or "") .. ":" .. tostring(id)
        local hit = cache[key]
        if hit then return hit end
        local resolved_kind = kind
        local raw = art.get(id, resolved_kind)
        if type(raw) ~= "table" and resolved_kind == "pet" then
            raw = art.get(id, "token")
            if type(raw) == "table" then resolved_kind = "token" end
        end
        if type(raw) ~= "table" and petpedia.RELEASE_ART_MAP then
            local mapped = petpedia.RELEASE_ART_MAP[id]
            if mapped then
                resolved_kind = mapped[2]
                raw = art.get(mapped[1], resolved_kind)
            end
        end
        if type(raw) ~= "table" or #raw == 0 then return nil end
        if resolved_kind == nil then
            if art.food and art.food[id] == raw then resolved_kind = "food"
            elseif art.perk and art.perk[id] == raw then resolved_kind = "perk" end
        end
        -- Never inject bumpy legacy white-circle sticker rims onto v5 portraits, foods, perks, or pre-rimmed v4 portraits.
        if resolved_kind == "food" or resolved_kind == "perk"
            or raw.no_auto_rim == true or raw.v5 == true or raw.canvas == 100 or has_baked_rim(raw) then
            cache[key] = raw
            return raw
        end
        local raw_n = #raw
        local target_cap = (resolved_kind == "food" or resolved_kind == "perk") and 24 or 35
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
            if r <= 50 and g <= 38 and b <= 32 and (w >= 4 or h >= 4) then
                candidates[#candidates + 1] = {area = w * h, layer = L}
            end
        end
        if #candidates > headroom then
            table.sort(candidates, function(a, b) return a.area > b.area end)
        end
        local take, pad, out = math.min(#candidates, headroom), (resolved_kind == "perk") and 4 or 5, {}
        for i = 1, take do
            local L = candidates[i].layer
            out[#out + 1] = {
                L[1], L[2] or 0, L[3] or 0, (L[4] or 0) + pad, (L[5] or 0) + pad,
                255, 253, 245, L[9] or 0, 255, L[11] or 1, L[12] or 1,
            }
        end
        for i = 1, raw_n do out[#out + 1] = raw[i] end
        cache[key] = out
        return out
    end
end

M.EXIT_GHOST_LAYERS = art_catalog.exit_ghost

local function new_pool_stats()
    return {
        capacity_rejections = 0,
        exit_fallbacks = 0,
        exit_demotions = 0,
        evictions = 0,
        last_error = nil,
    }
end

-- Shared 13-slot strict Best-Fit PortraitPool scheduler (11x44L + 2x20L).
-- Invariants:
--   1. NEVER assigns an asset of N layers into a slot with capacity < N (zero silent truncation).
--   2. Reuses assigned slots stably across frames with zero eviction/rebuild thrash.
--   3. Live actors have priority over exiting ghosts for 44L slots; overflow exiting ghosts
--      (opts.allow_exit_fallback = true) render the complete 12L M.EXIT_GHOST_LAYERS into a free 20L slot.
function M.new_portrait_pool(stage, art)
    local holder_root = stage:GetChild("PortraitPool")
    local lookup = M.make_sticker_lookup(art)
    local renderer = portrait_renderer.new({
        lookup = lookup, scale = 2.15, max_layers = 44,
        mirror_mode = "scale", flash_mode = "overlay",
        fade_mode = "quantized_alpha", alpha_step = 32, flash_color = {255, 253, 245},
    })
    local slot_count = #M.SLOT_CAPS
    local slot_keys, slot_caps = {}, {}
    for i = 1, slot_count do
        local key = "Slot" .. i
        slot_keys[i] = key
        local bound = portrait_renderer.bind_pool_slot(renderer, holder_root, i, M.SLOT_CAPS[i])
        slot_caps[i] = bound and bound.capacity or M.SLOT_CAPS[i]
    end

    local preview_holder = nil
    if stage and type(stage.FindChild) == "function" then
        local ok_p, found = pcall(stage.FindChild, stage, "ShopFront/Tooltip/PreviewPortrait")
        if ok_p and found then preview_holder = found end
    elseif stage then
        local sf = M.opt_child(stage, "ShopFront")
        local tb = M.opt_child(sf, "Tooltip")
        preview_holder = M.opt_child(tb, "PreviewPortrait")
    end
    local preview_bound = false
    if preview_holder then
        renderer.bind_slot("TooltipPreview", preview_holder, {
            max_layers = 44, scale = 1.48, flash_overlay = false, veil_overlay = false,
        })
        renderer.clear_slot("TooltipPreview")
        preview_bound = true
    end
    local subject_holder

    local used, tag_to_slot, tag_to_idx, idx_to_tag = {}, {}, {}, {}
    local tag_is_exit, tag_fallback = {}, {}
    local frame_touched, pool_scope = nil, nil
    local stats_data = new_pool_stats()
    local pool = {renderer = renderer, lookup = lookup}

    local function unbind_slot(idx)
        local prev_tag = idx_to_tag[idx]
        if prev_tag ~= nil then
            tag_to_idx[prev_tag] = nil
            tag_to_slot[prev_tag] = nil
            tag_is_exit[prev_tag] = nil
            tag_fallback[prev_tag] = nil
            idx_to_tag[idx] = nil
        end
        used[idx] = false
        renderer.clear_slot(slot_keys[idx])
    end

    function pool.release(tag)
        local idx = tag_to_idx[tag]
        if not idx then return false end
        unbind_slot(idx)
        return true
    end

    function pool.clear_all()
        for i = 1, slot_count do
            unbind_slot(i)
        end
        if subject_holder then renderer.clear_slot("ShopSubject") end
        tag_to_slot, tag_to_idx, idx_to_tag = {}, {}, {}
        tag_is_exit, tag_fallback = {}, {}
        frame_touched, pool_scope = nil, nil
    end

    function pool.begin_frame(scope, keep_tags)
        if scope and pool_scope ~= scope then
            pool.clear_all()
            pool_scope = scope
        elseif keep_tags then
            for i = 1, slot_count do
                local tag = idx_to_tag[i]
                if tag ~= nil then
                    local mode = keep_tags[tag]
                    if not mode then
                        unbind_slot(i)
                    elseif mode == "exit" then
                        tag_is_exit[tag] = true
                    end
                end
            end
        end
        frame_touched = {}
    end

    function pool.end_frame()
        if not frame_touched then return end
        for i = 1, slot_count do
            if (used[i] or idx_to_tag[i] ~= nil) and not frame_touched[i] then
                unbind_slot(i)
            end
        end
        frame_touched = nil
    end

    -- Strict Best-Fit: pick smallest free slot with cap >= need_layers.
    -- NEVER falls back to a slot with cap < need_layers.
    -- Live (non-exit) actors prefer demoting an exiting ghost in a tighter >= need_layers slot
    -- before spilling into an oversized slot (e.g., preventing a 20L food from consuming a 44L slot).
    local function pick_slot(need_layers, is_exit)
        local best_i, best_cap = nil, math.huge
        for i = 1, slot_count do
            local cap = slot_caps[i]
            if not used[i] and cap >= need_layers and cap < best_cap then
                best_i, best_cap = i, cap
            end
        end
        if not is_exit and (not best_i or best_cap > need_layers) then
            local demote_i, demote_cap = nil, best_cap
            for i = slot_count, 1, -1 do
                local cap = slot_caps[i]
                local owner = idx_to_tag[i]
                if used[i] and owner and tag_is_exit[owner] and cap >= need_layers and cap < demote_cap then
                    demote_i, demote_cap = i, cap
                end
            end
            if demote_i then
                stats_data.exit_demotions = stats_data.exit_demotions + 1
                unbind_slot(demote_i)
                return demote_i
            end
        end
        return best_i
    end

    function pool.place(tag, art_id, art_kind, x, y, opts)
        opts = opts or {}
        local layers = opts.layers or lookup(art_id, art_kind)
        if type(layers) ~= "table" or #layers == 0 then
            if opts.strict == true then error("missing portrait art for " .. tostring(tag), 2) end
            return nil
        end
        local need_layers = #layers
        local is_exit = opts.allow_exit_fallback == true
        local use_layers = opts.layers
        local use_fallback = false

        local idx = tag_to_idx[tag]
        if idx then
            if tag_fallback[tag] and is_exit then
                local exit_layers = opts.exit_layers or M.EXIT_GHOST_LAYERS
                if slot_caps[idx] >= #exit_layers then
                    use_fallback = true
                    use_layers = exit_layers
                else
                    stats_data.evictions = stats_data.evictions + 1
                    unbind_slot(idx)
                    idx = nil
                end
            elseif slot_caps[idx] < need_layers then
                stats_data.evictions = stats_data.evictions + 1
                unbind_slot(idx)
                idx = nil
            end
        end

        if not idx then
            idx = pick_slot(portrait_renderer.preferred_capacity(layers, opts.featured, slot_caps, used), is_exit)
            if not idx and is_exit then
                local exit_layers = opts.exit_layers or M.EXIT_GHOST_LAYERS
                idx = pick_slot(#exit_layers, true)
                if idx then
                    use_fallback = true
                    use_layers = exit_layers
                    stats_data.exit_fallbacks = stats_data.exit_fallbacks + 1
                end
            end
            if not idx then
                stats_data.capacity_rejections = stats_data.capacity_rejections + 1
                local msg = string.format(
                    "portrait pool capacity exhausted: tag=%s art=%s:%s need=%dL (no free >=%dL slot)",
                    tostring(tag), tostring(art_kind or "default"), tostring(art_id), need_layers, need_layers
                )
                stats_data.last_error = msg
                if opts.strict == true then error(msg, 2) end
                return nil, msg
            end
            used[idx] = true
            tag_to_idx[tag] = idx
            tag_to_slot[tag] = slot_keys[idx]
            idx_to_tag[idx] = tag
            tag_is_exit[tag] = is_exit or nil
            tag_fallback[tag] = use_fallback or nil
        else
            tag_is_exit[tag] = is_exit or nil
            tag_fallback[tag] = use_fallback or nil
        end

        if frame_touched then frame_touched[idx] = true end
        local key = slot_keys[idx]
        renderer.set_base_position(key, x, y)
        renderer.set_portrait(key, art_id, {
            kind = art_kind,
            layers = use_layers,
            mirrored = opts.mirrored == true,
            scale = opts.scale or 1.65,
        })
        renderer.set_pose(key, {
            dx = opts.dx or 0, dy = opts.dy or 0,
            scaleX = opts.scaleX or 1, scaleY = opts.scaleY or 1,
            rotZ = opts.rotZ or 0, mirrored = opts.mirrored == true,
            flashColor = opts.flashColor,
            flash = opts.flash or 0, opacity = opts.opacity or 1, visible = true,
        })
        return key
    end

    function pool.pose(tag, pose)
        local key = tag_to_slot[tag]
        if key then renderer.set_pose(key, pose) end
    end

    local function render_detail_portrait(key, art_id, art_kind, opts)
        opts = opts or {}
        if opts.x ~= nil and opts.y ~= nil then
            renderer.set_base_position(key, opts.x, opts.y)
        end
        renderer.set_portrait(key, art_id, {
            kind = art_kind, layers = opts.layers,
            mirrored = opts.mirrored == true,
            scale = opts.scale or 1.48,
        })
        renderer.set_pose(key, {
            dx = 0, dy = 0, scaleX = 1, scaleY = 1, rotZ = 0,
            mirrored = opts.mirrored == true, flash = 0, opacity = 1, visible = true,
        })
        return true
    end

    function pool.render_preview(art_id, art_kind, opts)
        if preview_bound and (art_id or opts and opts.layers) then
            return render_detail_portrait("TooltipPreview", art_id, art_kind, opts)
        end
        if preview_bound then renderer.clear_slot("TooltipPreview") end
        return false
    end

    -- BEGIN SOLO SINGLE ROOT
    local strip
    function pool.render_preview_strip(left, right, left_x, right_x, y, scale)
        if not strip or strip.left ~= left or strip.right ~= right or strip.left_x ~= left_x
            or strip.right_x ~= right_x or strip.y ~= y or strip.scale ~= scale then
            local layers = {}
            portrait_renderer.append_layers(layers, left, left_x, y, scale)
            if right then portrait_renderer.append_layers(layers, right, right_x, y, scale) end
            strip = {left = left, right = right, left_x = left_x, right_x = right_x, y = y, scale = scale, layers = layers}
        end
        assert(pool.render_preview(nil, nil, {x = 0, y = 0, scale = 1, layers = strip.layers}),
            "catalog food row requires TooltipPreview layers")
    end
    -- END SOLO SINGLE ROOT

    function pool.render_subject(holder, art_id, art_kind, opts)
        if not holder or not art_id then
            if subject_holder and not renderer.get_slot("ShopSubject").layers_ref then renderer.clear_slot("ShopSubject") end
            return
        end
        local id = holder.id or holder
        if subject_holder ~= id then
            if subject_holder then renderer.clear_slot("ShopSubject") end
            local bound = renderer.bind_slot("ShopSubject", holder, {max_layers = 44, flash_overlay = false, veil_overlay = false})
            assert(bound.capacity == 44, "ShopDetail needs 44 portrait layers")
            renderer.clear_slot("ShopSubject")
            subject_holder = id
        end
        render_detail_portrait("ShopSubject", art_id, art_kind, opts)
    end

    function pool.clear_preview()
        if preview_bound then renderer.clear_slot("TooltipPreview") end
    end

    function pool.has_preview_slot() return preview_bound end

    function pool.get_key(tag) return tag_to_slot[tag] end
    function pool.slot_capacity(tag)
        local idx = tag_to_idx[tag]
        return idx and slot_caps[idx] or nil
    end
    function pool.is_exit_fallback(tag) return tag_fallback[tag] == true end
    function pool.stats()
        local out = {}
        for k, v in pairs(stats_data) do out[k] = v end
        return out
    end
    function pool.reset_stats() stats_data = new_pool_stats() end
    return pool
end

local C_STAR_GOLD = M.hex("#E8B230", 255)
local C_PREVIEW_BG = M.hex(M.THEME.parchment_inset, 255)
local C_PREVIEW_PERK_BG = M.hex(M.THEME.parchment_green, 255)
local C_PREVIEW_INK = M.hex(M.THEME.ink, 255)
local C_PREVIEW_MUTED = M.hex(M.THEME.ink_muted, 255)

local PREVIEW_ICON_STYLE = {
    emblem = {size = 36, x = 0, compact_y = 4, y = 8, color = C_STAR_GOLD},
    token = {size = 22, x = 22, compact_y = 12, y = 22, color = C_WHITE},
}
local function render_preview_icon(pico, pool, preview, portrait_x, cy, compact)
    if not pico then return end
    local kind = preview.kind
    local image = kind == "emblem" and preview.emblem_id or kind == "token" and M.perk_badge(preview.perk_id, pool)
    M.set_img_vis(pico, not not image)
    if not image then return end
    local style = PREVIEW_ICON_STYLE[kind]
    if pico.SetImage and Enum and Enum.ImageSource then pico:SetImage(Enum.ImageSource.StaticReference, image) end
    pico:SetAnchoredPosition(portrait_x + style.x, cy + (compact and style.compact_y or style.y))
    if pico.SetSizeDelta then pico:SetSizeDelta(style.size, style.size) end
    pico.imageColor = style.color
end

function M.render_tooltip_preview(tip_box, pool, preview, opts)
    if not tip_box then return false end
    opts = opts or {}
    local compact = opts.compact == true
    local bg = M.opt_child(tip_box, "PreviewBg")
    local port = M.opt_child(tip_box, "PreviewPortrait")
    local pico = M.opt_child(tip_box, "PreviewPerkIcon")
    local af, av = M.opt_child(tip_box, "PreviewAtkFace"), M.opt_child(tip_box, "PreviewAtkVal")
    local hf, hv = M.opt_child(tip_box, "PreviewHpFace"), M.opt_child(tip_box, "PreviewHpVal")
    local nm = M.opt_child(tip_box, "PreviewName")
    local ds = M.opt_child(tip_box, "PreviewDesc")

    if not preview then
        if not compact then M.set_img_vis(bg, false) end
        if not opts.keep_portrait then M.set_img_vis(port, false) end
        M.set_img_vis(pico, false)
        M.set_img_vis(af, false); M.set_img_vis(av, false)
        M.set_img_vis(hf, false); M.set_img_vis(hv, false)
        M.set_img_vis(nm, false); M.set_img_vis(ds, false)
        if not opts.keep_portrait and pool and type(pool.clear_preview) == "function" then pool.clear_preview() end
        return false
    end

    local card_w = opts.width or 376
    local card_h = opts.height or 84
    local cy = opts.y or -56
    local left_x = (opts.x or 0) - card_w / 2
    local portrait_x = left_x + (opts.portrait_pad or (compact and 36 or 48))
    local text_pad = opts.text_pad or (compact and 66 or 98)
    local text_w = math.max(120, card_w - text_pad - 6)
    local text_x = left_x + text_pad + text_w * 0.5

    if bg and not compact then
        bg:SetAnchoredPosition(0, cy)
        if bg.SetSizeDelta then bg:SetSizeDelta(card_w, card_h) end
        M.set_plate_image(bg, opts.bg_plate or M.ICON_ID.parchment_soft,
            opts.bg_color or (preview.kind == "perk" and C_PREVIEW_PERK_BG or C_PREVIEW_BG))
        M.set_img_vis(bg, true)
    end

    if preview.art_id and pool and type(pool.render_preview) == "function" then
        local sc = preview.art_kind == "food" and 1.32 or (preview.art_kind == "perk" and 1.22 or 1.34)
        local scale_mul = opts.scale_mul or (compact and 0.68 or 1)
        pool.render_preview(preview.art_id, preview.art_kind, {
            x = portrait_x, y = cy + (opts.portrait_dy or (compact and 4 or 8)), scale = sc * scale_mul,
        })
    elseif pool and type(pool.clear_preview) == "function" then
        pool.clear_preview()
    end

    render_preview_icon(pico, pool, preview, portrait_x, cy, compact)

    local has_stats = preview.attack ~= nil and preview.health ~= nil
    if af and av and hf and hv then
        M.set_img_vis(af, has_stats); M.set_img_vis(av, has_stats)
        M.set_img_vis(hf, has_stats); M.set_img_vis(hv, has_stats)
        if has_stats then
            if af.SetImage and Enum and Enum.ImageSource then
                af:SetImage(Enum.ImageSource.StaticReference, M.ICON_ID.atk_fist)
            end
            if hf.SetImage and Enum and Enum.ImageSource then
                hf:SetImage(Enum.ImageSource.StaticReference, M.ICON_ID.heart)
            end
            local stat_dx = compact and 18 or 22
            local stat_y = cy - (opts.stat_dy or (compact and 19 or 26))
            af:SetAnchoredPosition(portrait_x - stat_dx, stat_y)
            av:SetAnchoredPosition(portrait_x - stat_dx, stat_y + 1)
            av.text = tostring(preview.attack)
            hf:SetAnchoredPosition(portrait_x + stat_dx, stat_y)
            hv:SetAnchoredPosition(portrait_x + stat_dx, stat_y + 1)
            hv.text = tostring(preview.health)
        end
    end

    if nm then
        local title = preview.name or ""
        if preview.count and preview.count > 1 then
            title = title .. " ×" .. tostring(preview.count)
        end
        nm:SetAnchoredPosition(text_x, cy + (opts.name_dy or (compact and 19 or 24)))
        if nm.SetSizeDelta then nm:SetSizeDelta(text_w, compact and 26 or 30) end
        pcall(function() nm.fontColor = opts.name_color or C_PREVIEW_INK end)
        nm.text = title
        M.set_img_vis(nm, true)
    end
    if ds then
        ds:SetAnchoredPosition(text_x, cy - (opts.desc_dy or (compact and 15 or 14)))
        if ds.SetSizeDelta then ds:SetSizeDelta(text_w, opts.desc_height or (compact and 38 or 56)) end
        pcall(function() ds.fontColor = opts.desc_color or C_PREVIEW_MUTED end)
        ds.text = M.normalize_stat_text(preview.desc or "")
        M.set_img_vis(ds, true)
    end
    return true
end

-- Unified 2-voice natural-tail audio arbiter backed by autopets.audio_catalog SSOT.
-- Supports complementary 2-voice overlap (e.g. impact+faint, merge+level_up), per-key minGapMs
-- cooldown, IsAudioAlive natural-tail reclamation, priority preemption, and protected stingers.
function M.new_audio()
    local MAX_VOICES = audio_catalog.MAX_VOICES or 2
    local PROTECT_WINDOW_S = audio_catalog.PROTECT_WINDOW_S or 0.8
    local voices, key_last_t = {}, {}
    local clock = 0
    local audio = { MAX_VOICES = MAX_VOICES }

    function audio.tick(dt) clock = clock + math.max(0, dt or 0) end

    local function resolve_api()
        local g = _G and rawget(_G, "game")
        if type(g) ~= "table" then return nil end
        local ga = g["audio"]
        local play, stop, alive
        if type(ga) == "table" then play, stop, alive = ga.play, ga.stop, ga.is_alive end
        if type(play) ~= "function" or type(stop) ~= "function" then
            play, stop, alive = g.PlayAudio2D, g.StopAudio, g.IsAudioAlive
        end
        if type(play) ~= "function" or type(stop) ~= "function" then return nil end
        return play, stop, alive
    end

    local function reclaim_finished(alive)
        local kept = {}
        for i = 1, #voices do
            local v = voices[i]
            local still_on
            if type(alive) == "function" then
                local ok_a, res_a = pcall(alive, v.inst)
                still_on = ok_a and res_a == true
            else
                still_on = (clock - v.started_at) < (v.dur_s or 1.2)
            end
            if still_on then kept[#kept + 1] = v end
        end
        voices = kept
    end

    function audio.stop()
        for i = 1, #voices do
            local v = voices[i]
            if v and v.inst ~= nil and type(v.stop_fn) == "function" then pcall(v.stop_fn, v.inst) end
        end
        voices = {}
    end
    audio.stop_all = audio.stop

    function audio.active_count()
        local _, _, alive = resolve_api()
        reclaim_finished(alive)
        return #voices
    end

    local function resolve_cue(cue_or_key, prio_override)
        local key_or_id = cue_or_key
        local cue_prio = nil
        if type(cue_or_key) == "table" then
            key_or_id = cue_or_key.soundKey or cue_or_key.staticId
            cue_prio = cue_or_key.priority
        end
        local sid, key_tag, entry = audio_catalog.resolve(key_or_id)
        if not sid and type(cue_or_key) == "table" and type(cue_or_key.staticId) == "number" then
            sid, key_tag, entry = audio_catalog.resolve(cue_or_key.staticId)
        end
        if not sid then return nil end
        local prio = prio_override or (entry and entry.priority) or cue_prio or 4
        local min_gap = entry and (entry.minGapMs / 1000) or 0.08
        local preemptable = entry == nil or entry.preemptable ~= false
        local dur_s = entry and (entry.durationMs / 1000) or 1.2
        local occ_s = entry and (entry.occupancyMs / 1000) or 0.12
        local cat = entry and entry.category or nil
        return sid, key_tag, prio, min_gap, preemptable, dur_s, occ_s, cat
    end

    function audio.play(key_or_id, enabled, prio_override)
        if enabled == false then return false end
        local sid, key_tag, prio, min_gap, preemptable, dur_s, occ_s = resolve_cue(key_or_id, prio_override)
        if not sid then return false end

        local prev_k = key_last_t[key_tag]
        if prev_k and (clock - prev_k) < min_gap then return false end

        local play, stop, alive = resolve_api()
        if not play then return false end

        reclaim_finished(alive)

        if #voices >= MAX_VOICES then
            local victim = nil
            for i = 1, #voices do
                local v = voices[i]
                local protected = (not v.preemptable) and (clock - v.started_at) < PROTECT_WINDOW_S and prio <= v.prio
                local tail_reclaimable = v.preemptable and (clock - v.started_at) >= (v.occ_s or 0.12)
                if not protected and (prio >= v.prio or tail_reclaimable) then
                    if not victim then
                        victim = i
                    else
                        local cur = voices[victim]
                        local v_tail = tail_reclaimable and prio < v.prio
                        local cur_tail = cur.preemptable and (clock - cur.started_at) >= (cur.occ_s or 0.12) and prio < cur.prio
                        if (not v_tail and cur_tail)
                            or (v_tail == cur_tail and (v.prio < cur.prio or (v.prio == cur.prio and v.started_at < cur.started_at))) then
                            victim = i
                        end
                    end
                end
            end
            if not victim then return false end
            local old = table.remove(voices, victim)
            if old and old.inst ~= nil and type(old.stop_fn) == "function" then pcall(old.stop_fn, old.inst) end
        end

        local ok, handle = pcall(play, sid)
        if ok then
            voices[#voices + 1] = {
                inst = handle, stop_fn = stop, key = key_tag, sid = sid,
                prio = prio, preemptable = preemptable, dur_s = dur_s, occ_s = occ_s, started_at = clock,
            }
            key_last_t[key_tag] = clock
            return true
        end
        return false
    end

    function audio.play_batch(cues, enabled)
        if enabled == false or cues == nil then return 0 end
        if type(cues) ~= "table" or cues.soundKey ~= nil or cues.staticId ~= nil then
            return audio.play(cues, enabled) and 1 or 0
        end
        local by_key, ordered = {}, {}
        for i = 1, #cues do
            local sid, key_tag, prio, _, _, _, _, cat = resolve_cue(cues[i])
            if sid then
                local existing = by_key[key_tag]
                if not existing then
                    local item = { cue = cues[i], key = key_tag, prio = prio, cat = cat, order = #ordered + 1 }
                    by_key[key_tag] = item
                    ordered[#ordered + 1] = item
                elseif prio > existing.prio then
                    existing.cue = cues[i]
                    existing.prio = prio
                    existing.cat = cat
                end
            end
        end
        table.sort(ordered, function(a, b)
            if a.prio ~= b.prio then return a.prio > b.prio end
            return a.order < b.order
        end)
        local played, played_combat = 0, false
        for i = 1, #ordered do
            if played >= MAX_VOICES then break end
            local is_combat = ordered[i].cat == "combat"
            if not (is_combat and played_combat) then
                if audio.play(ordered[i].cue, enabled) then
                    played = played + 1
                    if is_combat then played_combat = true end
                end
            end
        end
        return played
    end

    return audio
end

M.AIM_RETICLE_NAMES = {"SkillGlow1", "SkillGlow2", "ImpactOuter", "ImpactInner", "ProjTrail"}
M.AIM_DOT_NAMES = {
    "ProjCore", "Dust1", "Dust2", "EnemyHeartIcon", "EnemyWinIcon",
    "EnemyRoundIcon", "BtnPrevIcon", "BtnPauseIcon", "BtnNextIcon", "BtnSkipIcon",
}

local BF_CHROME_ON = {
    "BtnPrevBg", "BtnPrevLabel", "BtnPrevHit",
    "BtnPauseBg", "BtnPauseLabel", "BtnPauseHit",
    "BtnNextBg", "BtnNextLabel", "BtnNextHit",
    "BtnSpeedBg", "BtnSpeedLabel", "BtnSpeedIcon", "BtnSpeedHit",
    "BtnSkipBg", "BtnSkipLabel", "BtnSkipHit",
    "PlayerTag", "EnemyTag",
}
local BF_CHROME_DYN = {
    "EventText", "EnemyHeartVal", "EnemyWinVal", "EnemyRoundVal",
    "ImpactRim", "ImpactSlash", "FaintStar",
    "Pop1", "Pop2", "Pop3", "Pop4",
}
local battle_icon_x, battle_icon_y = M.COORDS.battle_keys_x, M.COORDS.battle_keys_y - 12
local BF_AIM_DEFAULTS = {
    {"SkillGlow1", 106056, -109, -112, 169, 135, "#FFE85C", 217, false},
    {"SkillGlow2", 106056, 109, -112, 169, 135, "#FFE85C", 217, false},
    {"ImpactOuter", 100005, 0, -108, 108, 108, "#FF9F1C", 255, false},
    {"ImpactInner", 100004, 0, -108, 68, 68, "#FFE234", 255, false},
    {"ProjTrail", 106091, 0, -64, 36, 11, "#FFE234", 191, false},
    {"ProjCore", 100002, 0, -64, 20, 20, "#FF9F1C", 255, false},
    {"Dust1", 100002, -109, -158, 30, 22, "#F7E3BA", 191, false},
    {"Dust2", 100002, -91, -152, 24, 18, "#FFFDF5", 191, false},
    {"EnemyHeartIcon", M.ICON_ID.heart_mono, 358, -322, M.LIFE_HEART_SIZE, M.LIFE_HEART_SIZE, M.THEME.heart_on, 255, false},
    {"EnemyWinIcon", M.ICON_ID.win_mark, 444, -322, 22, 22, "#FFFFFF", 255, false},
    {"EnemyRoundIcon", 103139, 538, -322, 22, 22, "#FFFFFF", 255, false},
    {"BtnPrevIcon", 100104, battle_icon_x[1], battle_icon_y, 24, 24, "#FFFDF7", 255, true},
    {"BtnPauseIcon", M.ICON_ID.pause, battle_icon_x[2], battle_icon_y, 24, 24, "#FFFDF7", 255, true},
    {"BtnNextIcon", M.ICON_ID.battle_repeat, battle_icon_x[3], battle_icon_y, 24, 24, "#FFFDF7", 255, true},
    {"BtnSkipIcon", 101045, battle_icon_x[5], battle_icon_y, 24, 24, "#FFFDF7", 255, true},
}

local bf_aim_dirty = setmetatable({}, {__mode = "k"})
local bf_mode = setmetatable({}, {__mode = "k"})

function M.set_battle_front_mode(stage, mode)
    if not stage then return end
    local bf = M.opt_child(stage, "BattleFront")
    if not bf then return end
    if mode == "shop_aim" then
        M.set_vis(bf, true)
        if bf_mode[stage] ~= "shop_aim" then
            for i = 1, #BF_CHROME_ON do M.set_vis(M.opt_child(bf, BF_CHROME_ON[i]), false) end
            for i = 1, #BF_CHROME_DYN do M.set_vis(M.opt_child(bf, BF_CHROME_DYN[i]), false) end
            for i = 1, #BF_AIM_DEFAULTS do
                local n = M.opt_child(bf, BF_AIM_DEFAULTS[i][1])
                if n then n:SetActive(true); n:SetVisible(false) end
            end
        end
        bf_aim_dirty[stage] = true
        bf_mode[stage] = "shop_aim"
    elseif mode == "off" then
        if bf_aim_dirty[stage] or bf_mode[stage] == "shop_aim" then
            for i = 1, #BF_AIM_DEFAULTS do M.set_img_vis(M.opt_child(bf, BF_AIM_DEFAULTS[i][1]), false) end
            bf_aim_dirty[stage] = true
        end
        M.set_vis(bf, false)
        bf_mode[stage] = "off"
    elseif mode == "battle" then
        if bf_aim_dirty[stage] then
            local src = Enum and Enum.ImageSource and Enum.ImageSource.StaticReference
            for i = 1, #BF_CHROME_ON do M.set_vis(M.opt_child(bf, BF_CHROME_ON[i]), true) end
            for i = 1, #BF_CHROME_DYN do
                local n = M.opt_child(bf, BF_CHROME_DYN[i])
                if n then n:SetActive(true); n:SetVisible(false) end
            end
            for i = 1, #BF_AIM_DEFAULTS do
                local d = BF_AIM_DEFAULTS[i]
                local n = M.opt_child(bf, d[1])
                if n then
                    if src and n.SetImage then n:SetImage(src, d[2]) end
                    n:SetAnchoredPosition(d[3], d[4])
                    if n.SetSizeDelta then n:SetSizeDelta(d[5], d[6]) end
                    n.imageColor = M.hex(d[7], d[8])
                    if n.SetLocalScale then pcall(n.SetLocalScale, n, 1, 1, 1) end
                    if n.SetLocalRotation then pcall(n.SetLocalRotation, n, 0, 0, 0) end
                    n:SetActive(true)
                    n:SetVisible(d[9])
                end
            end
            bf_aim_dirty[stage] = false
        end
        bf_mode[stage] = "battle"
    end
end

function M.is_battle_front_aim_dirty(stage) return bf_aim_dirty[stage] == true end

return M
