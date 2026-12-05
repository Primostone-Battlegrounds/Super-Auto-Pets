-- Lobby, Settlement, Petpedia Codex, and Settings/Standings/Guide/Exit/Confirm Overlay renderers.
-- Harmonized to Candidate A (Soft Storybook Pasture 60-30-10) tokens from turtle_ui_common.THEME.
local common = require("turtle_ui_common")
local petpedia = require("turtle_petpedia")

local M = {}
local T = common.THEME

local LOBBY_MASCOTS = {"turtle", "otter", "penguin"}
local C_TAB_ACTIVE = common.hex(T.cta_primary)
local C_TAB_IDLE = common.hex(T.cta_walnut)
local C_TEXT_CREAM = common.hex(T.cream)
local C_TEXT_INK = common.hex(T.ink)
local C_TEXT_MUTED = common.hex(T.ink_muted)
local C_CARD_SEL = common.hex(T.slot_selected)
local C_CARD_IDLE = common.hex(T.parchment_warm)
local C_PLATE_NATIVE = common.hex("#FFFFFF")
local C_PLATE_DIS = common.hex(T.cta_disabled or "#A09A92", 215)
local C_CLEAR = common.rgba(0, 0, 0, 0)
local C_BTN_PRIMARY = common.hex(T.cta_primary)
local C_BTN_TEAL = common.hex(T.cta_teal)
local C_BTN_HONEY = common.hex(T.cta_honey)
local C_BTN_CREAM = common.hex(T.cta_walnut)
local C_BTN_IVORY = common.hex(T.cta_walnut_light)
local C_BTN_PARCH = common.hex(T.cta_parchment)
local C_BTN_DANGER = common.hex(T.cta_danger)
local C_BTN_EXIT_SOFT = common.hex(T.cta_exit_soft)
local C_BTN_EXIT_INK = common.hex(T.cta_exit_ink)
local C_BTN_DISABLED = common.hex(T.cta_disabled)
local C_BTN_DISABLED_INK = common.hex(T.cta_disabled_ink)
local C_BTN_CHAMPION = common.hex(T.cta_champion or "#C27A14")
local C_SEC_GREEN_INK = common.hex("#215226")
local C_SEC_TEAL_INK = common.hex("#1A4D63")
local C_SHOWCASE_WIN = common.hex(T.parchment_green)
local C_SHOWCASE_CHAMPION = common.hex(T.parchment_gold or "#FFF3D1")
local C_SHOWCASE_LOSS = common.hex(T.parchment_rose or "#F7E8E5")
local C_SHOWCASE_DRAW = common.hex(T.parchment_warm)
local C_SHADOW_MEADOW = common.hex(T.pad_shadow or "#548441", 110)
local C_WIN = common.hex(T.cta_primary)
local C_CHAMPION = common.hex(T.cta_champion or "#C27A14")
local C_LOSS = common.hex(T.cta_danger)
local C_DRAW = common.hex(T.cta_honey)

local EXIT_SOLO_TEXT = "确定要退出《小动物自走棋》并结束当前千星关卡吗？\n\n点击「确认退出」将直接触发千星官方退出结算流程；也可随时按 ESC 键退出。"
local EXIT_MULTI_TEXT = "当前为多人房间，直接结束关卡会影响其他玩家。\n\n"
    .. "• 电脑端：按左上角 ESC 键，选择「退出奇域」\n"
    .. "• 手机或平板端：点击左上角菜单图标，选择「退出奇域」"
local CONFIRM_LOBBY_TEXT = "当前对局进度已自动保留，随时可在大厅点击「继续对局」回到本轮。\n确定要返回大厅吗？"
local CONFIRM_LOBBY_ENDED_TEXT = "本局已结束，返回大厅后可开启新一局（返回前仍可点击「回看最后一战」）。\n确定要返回大厅吗？"

local AUDIO_MODE_LABELS = {
    all = "音频：全开（音乐+音效）",
    sfx = "音频：仅音效（关音乐）",
    mute = "音频：静音",
}

local function active_mode_title(mode)
    if mode == "solo_room" then return "八人锦标赛" end
    if mode == "friend_duel" then return "好友 1v1" end
    return "单人竞技场"
end

local function style_btn_face(parent, prefix, bg_col, text_col)
    local bg = common.opt_child(parent, prefix .. "Bg")
    local lbl = common.opt_child(parent, prefix .. "Label")
    if bg then
        bg.imageColor = bg_col
    elseif lbl then
        pcall(function() lbl.bgColor = bg_col end)
    end
    if lbl and text_col then
        pcall(function() lbl.fontColor = text_col end)
    end
end

local function place_lobby_plate(bases, node_name, x, y, w, h, plate_id, show, label_node, fallback_bg, text_col, tint)
    local plate = bases and common.opt_child(bases, node_name)
    if plate then
        common.set_img_vis(plate, show == true)
        if show then
            common.set_plate_image(plate, plate_id, tint or C_PLATE_NATIVE)
            plate:SetAnchoredPosition(x, y)
            if plate.SetSizeDelta then plate:SetSizeDelta(w, h) end
        end
        if label_node then
            pcall(function()
                label_node.bgColor = C_CLEAR
                if text_col then label_node.fontColor = text_col end
            end)
        end
    elseif label_node then
        pcall(function()
            if fallback_bg then label_node.bgColor = fallback_bg end
            if text_col then label_node.fontColor = text_col end
        end)
    end
end

local ALL_UNIT_BASE_NAMES = {
    "TeamPad1", "TeamPad2", "TeamPad3", "TeamPad4", "TeamPad5",
    "OfferFrame1", "OfferFrame2", "OfferFrame3", "OfferFrame4", "OfferFrame5",
    "FoodFrame1", "FoodFrame2", "RewardFrame",
}

local function hide_all_unit_bases(bases)
    if not bases then return end
    for i = 1, #ALL_UNIT_BASE_NAMES do
        common.set_img_vis(common.opt_child(bases, ALL_UNIT_BASE_NAMES[i]), false)
    end
end

function M.render_lobby(stage, pool, vm, clock, online_lb, unavailable_message)
    local base = common.opt_child(stage, "LobbyBase")
    local front = stage:GetChild("LobbyFront")
    if base then common.set_vis(base, true) end
    common.set_vis(front, true)

    local lb = vm.lobby or {}
    local has_friend = lb.friend_duel == true
    local ol = has_friend and online_lb and online_lb.connected and online_lb or nil
    front:GetChild("BtnCodexLabel").text = "动物图鉴"
    local guide_lbl = common.opt_child(front, "BtnGuideLabel")
    if guide_lbl then guide_lbl.text = "玩法指引" end

    local sub = common.opt_child(front, "Subtitle")
    if sub then
        sub.text = (ol and (ol.synced or (ol.feedback_text and ol.feedback_text ~= "")))
            and (ol.status_text or "正在连接千星关卡") or "收集可爱小动物，轻松搭阵自动对战"
    end

    local duel_plate_id = common.ICON_ID.btn_ivory
    local duel_fallback, duel_ink = C_BTN_IVORY, C_TEXT_INK
    if has_friend then
        local duel_lbl = common.opt_child(front, "BtnDuelLabel")
        if duel_lbl then
            local duel_busy = ol and ((ol.start_pending and ol.pending_mode == "friend_duel")
                or ((ol.starting or ol.ending) and (ol.mode == "friend_duel" or ol.mode == nil)))
            if ol and ol.friend_ready then
                duel_lbl.text, duel_plate_id, duel_fallback, duel_ink = "等待好友准备…", common.ICON_ID.btn_gold, C_BTN_HONEY, C_TEXT_CREAM
            elseif duel_busy or (ol and (ol.start_pending or ol.starting or ol.ending)) then
                duel_lbl.text, duel_plate_id, duel_fallback, duel_ink = ol.ending and "正在清理对局…" or "正在进入 1v1…", common.ICON_ID.btn_ivory, C_BTN_CREAM, C_TEXT_INK
            else
                duel_lbl.text = "好友 1v1"
            end
        end
    end

    local cancel_start = ol and not ol.cancel_pending and (
        (ol.friend_ready and not ol.pending)
        or (not lb.can_continue and (ol.can_cancel_start == true
            or (ol.can_cancel_start == nil and ((ol.starting and ol.participant == 1) or ol.start_pending))))
    )
    local show_cont = lb.can_continue == true or cancel_start or (ol and ol.can_resume == true)
    local show_leave = lb.can_continue == true or (ol and ol.phase == 2 and ol.participant == 1)
    local show_abandon = show_leave and not (ol and (ol.pending or ol.ending))

    common.set_btn_vis(front, "BtnContinue", show_cont)
    common.set_btn_vis(front, "BtnAbandon", show_abandon)

    local duel_x, duel_y, duel_w, duel_h = 0, -214, 220, 48
    if show_cont then
        -- Active-run hierarchy: Continue is the unmistakable 3D amber-gold Hero; Abandon is crimson;
        -- New-game mode buttons recede into ivory 3D beveled secondary row below.
        local cont_x = show_abandon and -56 or 0
        common.set_btn_pos(front, "BtnContinue", cont_x, -104)
        common.set_btn_size(front, "BtnContinue", 488, 76)
        local cont_bg = common.opt_child(front, "BtnContinueBg")
        if cancel_start then
            common.set_plate_image(cont_bg, common.ICON_ID.btn_crimson, C_PLATE_NATIVE)
            style_btn_face(front, "BtnContinue", C_PLATE_NATIVE, C_TEXT_CREAM)
            front:GetChild("BtnContinueLabel").text = ol.friend_ready and "取消准备" or "取消开局"
        else
            common.set_plate_image(cont_bg, common.ICON_ID.btn_gold, C_PLATE_NATIVE)
            style_btn_face(front, "BtnContinue", C_PLATE_NATIVE, C_TEXT_CREAM)
            local r_num = lb.active_round
            local m_lbl = lb.active_mode and active_mode_title(lb.active_mode) or nil
            if m_lbl and r_num then
                front:GetChild("BtnContinueLabel").text = string.format("继续对局（%s 第 %d 轮）", m_lbl, r_num)
            elseif m_lbl then
                front:GetChild("BtnContinueLabel").text = string.format("继续对局（%s）", m_lbl)
            else
                front:GetChild("BtnContinueLabel").text = "继续对局"
            end
        end
        if show_abandon then
            common.set_btn_pos(front, "BtnAbandon", 286, -104)
            common.set_btn_size(front, "BtnAbandon", 142, 48)
        end

        if has_friend then
            common.set_btn_pos(front, "BtnArena", -260, -200)
            common.set_btn_size(front, "BtnArena", 230, 48)
            common.set_btn_pos(front, "BtnRoom", 0, -200)
            common.set_btn_size(front, "BtnRoom", 230, 48)
            duel_x, duel_y, duel_w, duel_h = 260, -200, 230, 48
            common.set_btn_pos(front, "BtnDuel", duel_x, duel_y)
            common.set_btn_size(front, "BtnDuel", duel_w, duel_h)
        else
            common.set_btn_pos(front, "BtnArena", -148, -200)
            common.set_btn_size(front, "BtnArena", 260, 48)
            common.set_btn_pos(front, "BtnRoom", 148, -200)
            common.set_btn_size(front, "BtnRoom", 260, 48)
        end
        front:GetChild("BtnArenaLabel").text = "新开：单人竞技场"
        front:GetChild("BtnRoomLabel").text = "新开：八人锦标赛"
        common.set_plate_image(common.opt_child(front, "BtnArenaBg"), common.ICON_ID.btn_green, C_PLATE_NATIVE)
        common.set_plate_image(common.opt_child(front, "BtnRoomBg"), common.ICON_ID.btn_teal, C_PLATE_NATIVE)
        style_btn_face(front, "BtnArena", C_PLATE_NATIVE, C_TEXT_CREAM)
        style_btn_face(front, "BtnRoom", C_PLATE_NATIVE, C_TEXT_CREAM)
    else
        -- Clean Lobby: equal-weight single-sprite native 3D beveled side-by-side mode cards
        common.set_btn_size(front, "BtnArena", 380, 96)
        common.set_btn_pos(front, "BtnArena", -212, -114)
        common.set_plate_image(common.opt_child(front, "BtnArenaBg"), common.ICON_ID.btn_green, C_PLATE_NATIVE)
        front:GetChild("BtnArenaLabel").text = "单人竞技场\n十胜闯关 自由配队"
        style_btn_face(front, "BtnArena", C_PLATE_NATIVE, C_TEXT_CREAM)

        common.set_btn_size(front, "BtnRoom", 380, 96)
        common.set_btn_pos(front, "BtnRoom", 212, -114)
        common.set_plate_image(common.opt_child(front, "BtnRoomBg"), common.ICON_ID.btn_teal, C_PLATE_NATIVE)
        front:GetChild("BtnRoomLabel").text = "八人锦标赛\n1真人 + 7 AI 同场混战"
        style_btn_face(front, "BtnRoom", C_PLATE_NATIVE, C_TEXT_CREAM)

        if has_friend then
            common.set_btn_size(front, "BtnDuel", duel_w, duel_h)
            common.set_btn_pos(front, "BtnDuel", duel_x, duel_y)
        end
    end

    local tip_text = (has_friend and not ol and unavailable_message) or lb.tip
        or "选择模式即可开玩，对局进度随时自动保存"
    if ol then
        if ol.ending then
            tip_text = "正在清理对局，单人模式仍可随时畅玩。"
        elseif ol.feedback_text and ol.feedback_text ~= "" then
            tip_text = ol.feedback_text
        elseif ol.friend_ready then
            tip_text = "已准备 1v1，等待好友点击「好友 1v1」确认准备。"
        elseif ol.starting then
            tip_text = "正在准备 1v1 对局，完成后即可游玩。"
        elseif ol.phase == 2 and ol.participant == 2 then
            tip_text = "其他玩家仍在联机对局，暂时可以游玩单人模式。"
        elseif ol.synced then
            tip_text = string.format("千星房间在线 %d 人，单人模式随时畅玩", ol.present or 0)
        end
    end
    front:GetChild("LobbyTip").text = tip_text

    -- Ground the 3 Lobby mascots & back all secondary Lobby buttons with native 3D beveled sprites
    -- by reusing idle UnitBases images (0 extra controls; Shop/Battle cleanly restore them to IMG.circle).
    local bases = common.opt_child(stage, "UnitBases")
    if bases and common.opt_child(bases, "TeamPad2") then
        common.set_vis(bases, true)
        for i = 1, 5 do
            local pad = common.opt_child(bases, "TeamPad" .. i)
            if pad and pad.SetImage and Enum and Enum.ImageSource then
                pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
            end
        end
        common.set_img_vis(common.opt_child(bases, "TeamPad1"), false)
        common.set_img_vis(common.opt_child(bases, "TeamPad5"), false)
        common.set_img_vis(common.opt_child(bases, "FoodFrame2"), false)
        common.set_img_vis(common.opt_child(bases, "RewardFrame"), false)
        for i = 1, 3 do
            local pad = common.opt_child(bases, "TeamPad" .. (i + 1))
            if pad then
                pad:SetAnchoredPosition(common.COORDS.lobby_mascot_x[i], common.COORDS.lobby_mascot_y - 38)
                pad:SetSizeDelta(116, 22)
                pad.imageColor = C_SHADOW_MEADOW
                common.set_img_vis(pad, true)
            end
        end
        place_lobby_plate(bases, "OfferFrame1", -300, -288, 176, 46, common.ICON_ID.btn_ivory, true,
            common.opt_child(front, "BtnCodexLabel"), C_BTN_IVORY, C_TEXT_INK)
        place_lobby_plate(bases, "OfferFrame2", -100, -288, 176, 46, common.ICON_ID.btn_ivory, true,
            common.opt_child(front, "BtnGuideLabel"), C_BTN_IVORY, C_TEXT_INK)
        place_lobby_plate(bases, "OfferFrame3", 100, -288, 176, 46, common.ICON_ID.btn_ivory, true,
            common.opt_child(front, "BtnSettingsLabel"), C_BTN_IVORY, C_TEXT_INK)
        place_lobby_plate(bases, "OfferFrame4", 300, -288, 176, 46, common.ICON_ID.btn_crimson, true,
            common.opt_child(front, "BtnExitLabel"), C_BTN_DANGER, C_TEXT_CREAM)
        place_lobby_plate(bases, "OfferFrame5", 286, -104, 142, 48, common.ICON_ID.btn_crimson, show_abandon,
            common.opt_child(front, "BtnAbandonLabel"), C_BTN_DANGER, C_TEXT_CREAM)
        place_lobby_plate(bases, "FoodFrame1", duel_x, duel_y, duel_w, duel_h, duel_plate_id, has_friend,
            common.opt_child(front, "BtnDuelLabel"), duel_fallback, duel_ink)
    else
        style_btn_face(front, "BtnAbandon", C_BTN_DANGER, C_TEXT_CREAM)
        if has_friend then style_btn_face(front, "BtnDuel", duel_fallback, duel_ink) end
    end

    if pool.begin_frame then pool.begin_frame("lobby") else pool.clear_all() end
    local t = clock or 0
    for i = 1, 3 do
        local x, y = common.COORDS.lobby_mascot_x[i], common.COORDS.lobby_mascot_y
        local phase = t * 3.2 + i * 1.4
        pool.place("mascot_" .. i, LOBBY_MASCOTS[i], "pet", x, y, {
            scale = 2.45, mirrored = i == 3, dy = 3.5 * math.sin(phase),
            scaleX = 1 - 0.02 * math.sin(phase), scaleY = 1 + 0.025 * math.sin(phase),
        })
    end
    if pool.end_frame then pool.end_frame() end
end

function M.animate_lobby(pool, clock)
    local t = clock or 0
    for i = 1, 3 do
        local phase = t * 3.2 + i * 1.4
        pool.pose("mascot_" .. i, {
            dy = 3.5 * math.sin(phase), scaleX = 1 - 0.02 * math.sin(phase),
            scaleY = 1 + 0.025 * math.sin(phase), mirrored = i == 3, visible = true,
        })
    end
end

local C_ROW_SELF = common.hex(T.row_self or "#FFE192", 248)
local C_ROW_ALIVE = common.hex(T.row_alive or "#F8EED6", 240)
local C_ROW_OUT = common.hex(T.row_out or "#E7DEC9", 232)
local C_TEXT_OUT = common.hex(T.ink_out or "#8A7F70")
local C_HEART_ON = common.hex(T.heart_on or "#E03A4A")
local C_HEART_OFF = common.hex(T.heart_off or "#C5B6A2")
local C_TROPHY_ON = common.hex("#FFFFFF", 255)
local C_TROPHY_OUT = common.hex("#FFFFFF", 130)

local STANDINGS_ROW_Y = {57, 19, -19, -57}

local function utf8_clip(s, max_chars)
    s = tostring(s or "")
    if not utf8 or not utf8.len or not utf8.offset then
        return #s > max_chars * 3 and (string.sub(s, 1, max_chars * 3) .. "…") or s
    end
    local len = utf8.len(s)
    if not len or len <= max_chars then return s end
    local cut = utf8.offset(s, max_chars)
    return cut and (string.sub(s, 1, cut - 1) .. "…") or s
end

local function render_standings_table(stage, rows, opts)
    local s2 = common.get_overlay_stage(stage)
    local tbl = common.opt_child(s2, "StandingsTable")
    if not tbl then return end
    opts = opts or {}
    local show = opts.visible == true
    common.set_vis(tbl, show)
    if not show then return end

    local single_col = common.opt_child(tbl, "Row1Wins") ~= nil
    if single_col then
        tbl:SetAnchoredPosition(0, opts.single_col_y or 0)
    else
        tbl:SetAnchoredPosition(0, opts.y or -118)
    end

    local list = rows or {}
    local count = #list
    if count == 0 then
        local r1 = common.opt_child(tbl, "Row1Text")
        if r1 then
            r1:SetAnchoredPosition(0, 0)
            r1:SetSizeDelta(single_col and 540 or 680, 64)
            pcall(function() r1.bgColor = C_ROW_ALIVE; r1.fontColor = C_TEXT_INK end)
            r1.text = opts.empty_text or ""
            common.set_img_vis(r1, opts.empty_text ~= nil and opts.empty_text ~= "")
        end
        for i = 1, 8 do
            if i > 1 then common.set_img_vis(common.opt_child(tbl, "Row" .. i .. "Text"), false) end
            common.set_img_vis(common.opt_child(tbl, "Row" .. i .. "Heart"), false)
            common.set_img_vis(common.opt_child(tbl, "Row" .. i .. "Life"), false)
            common.set_img_vis(common.opt_child(tbl, "Row" .. i .. "Trophy"), false)
            common.set_img_vis(common.opt_child(tbl, "Row" .. i .. "Wins"), false)
        end
        return
    end

    local hide_wins = opts.wins_unknown == true
    for i = 1, 8 do
        local r = list[i]
        local txt_n = common.opt_child(tbl, "Row" .. i .. "Text")
        local hrt_n = common.opt_child(tbl, "Row" .. i .. "Heart")
        local lif_n = common.opt_child(tbl, "Row" .. i .. "Life")
        local trp_n = common.opt_child(tbl, "Row" .. i .. "Trophy")
        local win_n = common.opt_child(tbl, "Row" .. i .. "Wins")
        if r then
            local alive = (r.active == true) or ((r.lives or 0) > 0)
            local is_self = r.is_self == true
            local row_bg = is_self and C_ROW_SELF or (alive and C_ROW_ALIVE or C_ROW_OUT)
            local row_ink = is_self and C_TEXT_INK or (alive and C_TEXT_INK or C_TEXT_OUT)
            local mark = is_self and "★ " or ""
            local raw_name = utf8_clip(r.name or "", is_self and 7 or 9)
            local rank = r.rank_unknown and "—" or string.format("#%d", r.rank or i)
            local show_wins = not hide_wins
            if single_col then
                local ry = (common.COORDS.standings_row_y and common.COORDS.standings_row_y[i]) or (186 - (i - 1) * 52)
                if txt_n then
                    txt_n:SetAnchoredPosition(-72, ry)
                    txt_n:SetSizeDelta(380, 44)
                    pcall(function() txt_n.bgColor = row_bg; txt_n.fontColor = row_ink end)
                    txt_n.text = string.format(" %s %s%s", rank, mark, raw_name)
                    common.set_img_vis(txt_n, true)
                end
                if hrt_n then
                    hrt_n:SetAnchoredPosition(150, ry)
                    common.apply_heart_sprite(hrt_n, alive)
                    common.set_img_vis(hrt_n, r.lives ~= nil)
                end
                if lif_n then
                    lif_n:SetAnchoredPosition(184, ry)
                    if lif_n.SetSizeDelta then lif_n:SetSizeDelta(44, 34) end
                    pcall(function() lif_n.fontColor = alive and C_TEXT_INK or C_TEXT_OUT end)
                    lif_n.text = r.lives == nil and "—" or (alive and tostring(r.lives) or "淘汰")
                    common.set_img_vis(lif_n, true)
                end
                if trp_n then
                    trp_n:SetAnchoredPosition(228, ry)
                    trp_n.imageColor = alive and C_TROPHY_ON or C_TROPHY_OUT
                    common.set_img_vis(trp_n, show_wins)
                end
                if win_n then
                    win_n:SetAnchoredPosition(258, ry)
                    if win_n.SetSizeDelta then win_n:SetSizeDelta(44, 34) end
                    pcall(function() win_n.fontColor = alive and C_TEXT_INK or C_TEXT_OUT end)
                    win_n.text = tostring(r.wins or 0)
                    common.set_img_vis(win_n, show_wins)
                end
            else
                local cx = i <= 4 and -176 or 176
                local ry = STANDINGS_ROW_Y[i <= 4 and i or (i - 4)]
                if txt_n then
                    txt_n:SetAnchoredPosition(cx, ry)
                    txt_n:SetSizeDelta(338, 34)
                    pcall(function() txt_n.bgColor = row_bg; txt_n.fontColor = row_ink end)
                    txt_n.text = string.format(" %s %s%s", rank, mark, raw_name)
                    common.set_img_vis(txt_n, true)
                end
                local heart_x = hide_wins and (cx + 102) or (cx + 46)
                if hrt_n then
                    hrt_n:SetAnchoredPosition(heart_x, ry)
                    common.apply_heart_sprite(hrt_n, alive)
                    common.set_img_vis(hrt_n, r.lives ~= nil)
                end
                if trp_n then
                    trp_n:SetAnchoredPosition(cx + 98, ry)
                    trp_n.imageColor = alive and C_TROPHY_ON or C_TROPHY_OUT
                    common.set_img_vis(trp_n, show_wins)
                end
                if lif_n then
                    pcall(function() lif_n.fontColor = alive and C_TEXT_INK or C_TEXT_OUT end)
                    if show_wins then
                        lif_n:SetAnchoredPosition(cx + 113, ry)
                        if lif_n.SetSizeDelta then lif_n:SetSizeDelta(108, 34) end
                        local w_str = tostring(r.wins or 0)
                        if r.lives == nil then
                            lif_n.text = "—          " .. w_str
                        elseif alive then
                            local l_str = tostring(r.lives)
                            local gap = #l_str >= 2 and "          " or "            "
                            lif_n.text = l_str .. gap .. w_str
                        else
                            lif_n.text = "淘汰      " .. w_str
                        end
                    else
                        lif_n:SetAnchoredPosition(cx + 144, ry)
                        if lif_n.SetSizeDelta then lif_n:SetSizeDelta(56, 34) end
                        lif_n.text = r.lives == nil and "—" or (alive and tostring(r.lives) or "淘汰")
                    end
                    common.set_img_vis(lif_n, true)
                end
            end
        else
            common.set_img_vis(txt_n, false)
            common.set_img_vis(hrt_n, false)
            common.set_img_vis(lif_n, false)
            common.set_img_vis(trp_n, false)
            common.set_img_vis(win_n, false)
        end
    end
end

function M.render_settlement(stage, pool, vm)
    local s2 = common.get_overlay_stage(stage)
    local base, front = stage:GetChild("SettlementBase"), s2:GetChild("SettlementFront")
    common.set_vis(base, true); common.set_vis(front, true)

    local s = vm.settlement
    if not s then return end
    local mode_lbl = s.mode == "arena" and "单人竞技场" or s.mode == "friend_duel" and "好友 1v1" or "八人锦标赛"
    local show_victory = not s.historical_duel and s.victory
    local show_ended = not s.historical_duel and s.ended
    local place_lbl = not s.historical_duel and s.place and string.format(" 第 %d 名", s.place)
        or string.format(" 第 %d 轮", s.round or 1)
    front:GetChild("ModeBadge").text = mode_lbl .. place_lbl

    local title_node = front:GetChild("ResultTitle")
    title_node.text = s.final_title or s.outcome_label or "对局结算"
    local is_loss = (show_ended and not show_victory) or s.outcome == "loss"
    local is_win = (not show_victory) and (s.outcome == "win")
    pcall(function()
        title_node.fontColor = show_victory and C_CHAMPION
            or (is_win and C_WIN or (is_loss and C_LOSS or C_DRAW))
    end)
    local showcase = common.opt_child(base, "Showcase")
    if showcase then
        showcase.imageColor = show_victory and C_SHOWCASE_CHAMPION
            or (is_win and C_SHOWCASE_WIN or (is_loss and C_SHOWCASE_LOSS or C_SHOWCASE_DRAW))
    end

    -- Graphical Stats Ribbon: Trophy + Wins/Place | 5 Crimson/Grey Hearts | Hourglass + Dynamic Showcase Heading
    local win_val = stage:GetChild("WinVal")
    win_val:SetAnchoredPosition(-196, 122); win_val:SetSizeDelta(78, 39)
    win_val.fontColor = C_TEXT_INK
    if s.mode == "solo_room" and s.place and (s.ended or s.is_final or (not s.wins_unknown and (s.wins or 0) == 0)) then
        win_val.text = string.format("第 %d 名", s.place)
    elseif s.wins_unknown then
        win_val.text = "—"
    else
        win_val.text = s.max_wins and string.format("%d/%d", s.wins or 0, s.max_wins)
            or string.format("%d 胜", s.wins or 0)
    end
    common.set_img_vis(win_val, true)

    local lives = s.lives
    for i = 1, common.LIFE_HEART_SLOTS do
        common.set_life_heart(stage, i, lives and i <= lives, -64 + (i - 1) * 32, 122, 26)
    end
    local summary = stage:GetChild("Summary")
    local width = vm.team_name and 280 or 182
    summary:SetAnchoredPosition(145 + width / 2, 122); summary:SetSizeDelta(width, 36)
    summary.fontColor = C_TEXT_MUTED
    local showcase_lbl = vm.team_name or (show_victory and "夺冠阵容" or (show_ended and "淘汰阵容" or "本轮阵容"))
    summary.text = string.format("第 %d 轮 %s", s.round or 1, showcase_lbl)
    common.set_img_vis(summary, true)

    local remain = math.max(1, (s.max_wins or 10) - (s.wins or 0))
    local empty_msg = show_victory and "十胜封王！点击下方「再来一局」开启新一轮挑战！"
        or show_ended and "本轮征程已结束，点击「再来一局」重新配队再战！"
        or string.format("距离十胜夺冠还差 %d 场胜利，点击「进入下一轮」继续强化阵容！", remain)
    render_standings_table(stage, s.standings, {
        visible = true,
        y = -118,
        wins_unknown = s.wins_unknown == true or (s.authority == "server" and s.mode == "friend_duel"),
        empty_text = empty_msg,
    })

    local next_lbl
    local next_waiting = false
    if s.authority == "server" then
        next_lbl = s.ended and "返回大厅" or (s.can_next_round and "确认下一轮" or "等待下一轮")
        next_waiting = (not s.ended) and (not s.can_next_round)
    else
        next_lbl = s.can_next_round and "进入下一轮" or (s.can_fast_forward and "快进终局" or "再来一局")
    end
    front:GetChild("BtnNextRoundLabel").text = next_lbl
    local next_bg_n = common.opt_child(front, "BtnNextRoundBg")
    common.set_plate_image(next_bg_n,
        show_victory and common.ICON_ID.btn_gold or common.ICON_ID.btn_green,
        next_waiting and C_PLATE_DIS or C_PLATE_NATIVE)
    style_btn_face(front, "BtnNextRound", next_waiting and C_PLATE_DIS or C_PLATE_NATIVE,
        next_waiting and C_BTN_DISABLED_INK or C_TEXT_CREAM)
    style_btn_face(front, "BtnReplay", s.can_replay_battle and C_BTN_TEAL or C_BTN_DISABLED,
        s.can_replay_battle and C_TEXT_CREAM or C_BTN_DISABLED_INK)
    style_btn_face(front, "BtnToLobby", C_BTN_CREAM, C_TEXT_INK)

    local hide_dup_lobby = (s.authority == "server" and s.ended == true)
    common.set_btn_vis(front, "BtnToLobby", not hide_dup_lobby)
    local replay_x = hide_dup_lobby and -136 or -248
    if hide_dup_lobby then
        common.set_btn_pos(front, "BtnReplay", replay_x, -226)
        common.set_btn_pos(front, "BtnNextRound", 136, -226)
    else
        common.set_btn_pos(front, "BtnReplay", replay_x, -226)
        common.set_btn_pos(front, "BtnNextRound", 0, -226)
        common.set_btn_pos(front, "BtnToLobby", 248, -226)
    end
    local bases = common.opt_child(stage, "UnitBases")
    if bases then
        common.set_vis(bases, true)
        hide_all_unit_bases(bases)
        place_lobby_plate(bases, "OfferFrame1", replay_x, -226, 204, 58, common.ICON_ID.btn_teal, true,
            common.opt_child(front, "BtnReplayLabel"),
            s.can_replay_battle and C_BTN_TEAL or C_BTN_DISABLED,
            s.can_replay_battle and C_TEXT_CREAM or C_BTN_DISABLED_INK,
            s.can_replay_battle and C_PLATE_NATIVE or C_PLATE_DIS)
        place_lobby_plate(bases, "OfferFrame2", 248, -226, 204, 58, common.ICON_ID.btn_ivory, not hide_dup_lobby,
            common.opt_child(front, "BtnToLobbyLabel"), C_BTN_CREAM, C_TEXT_INK, C_PLATE_NATIVE)
    end

    if pool.begin_frame then pool.begin_frame("settlement") else pool.clear_all() end
    local team = (s.surviving_team and #s.surviving_team > 0) and s.surviving_team or (vm.shop and vm.shop.team) or {}
    local n = math.min(5, #team)
    for i = 1, n do
        local u = team[i]
        local slot_x = (i - (n + 1) / 2) * 124
        pool.place("win_" .. i, u.art_id or u.id, u.art_kind or "pet", slot_x, common.COORDS.settlement_y, {scale = 2.15, mirrored = false})
    end
    if pool.end_frame then pool.end_frame() end
end

local TAB_META = {
    {name = "TabPets", cat = "pets", label = "宠物", x = -466, w = 104},
    {name = "TabRare", cat = "rare", label = "树懒", x = -359, w = 98},
    {name = "TabTokens", cat = "tokens", label = "召唤", x = -255, w = 98},
    {name = "TabFoods", cat = "foods", label = "食物", x = -148, w = 104},
    {name = "TabPerks", cat = "perks", label = "装备", x = -38, w = 104},
}

local SHOP_HIDE_FOR_PETPEDIA = {
    "FrontSign", "BtnRerollCoin", "BtnSellCoin", "ToastBg", "ToastBar",
    "BtnFoodNextLabel",
    "BtnRerollBg", "BtnRerollLabel",
    "BtnCtxPrimaryBg", "BtnCtxPrimaryLabel",
    "BtnCtxActionBg", "BtnCtxActionLabel",
    "BtnCoachSkipLabel",
    "BtnBattleBg", "BtnBattleLabel",
}
local SHOP_HITS_FOR_PETPEDIA = {
    "BtnFoodNextHit", "BtnRerollHit", "BtnCtxPrimaryHit", "BtnCtxActionHit", "BtnCoachSkipHit", "BtnBattleHit",
}
local TIP_HIDE_FOR_PETPEDIA = {
    "Paper", "Header", "TipTierVal", "TipCoinIcon", "TipCoinVal", "Body",
}

local function ped_child(front, sub_name, name)
    local sub = common.opt_child(front, sub_name)
    if sub then
        local c = common.opt_child(sub, name)
        if c then return c end
    end
    return common.opt_child(front, name)
end

local function render_petpedia_preview(stage, pool, preview)
    local sf = common.opt_child(stage, "ShopFront")
    local tip_box = sf and common.opt_child(sf, "Tooltip")
    if not sf or not tip_box or not common.opt_child(tip_box, "PreviewBg") then
        if pool and type(pool.clear_preview) == "function" then pool.clear_preview() end
        return false
    end
    if not preview then
        common.render_tooltip_preview(tip_box, pool, nil)
        common.set_vis(tip_box, false)
        common.set_vis(sf, false)
        return false
    end
    -- Reuse ShopFront/Tooltip's Preview* block at +0 extra controls: hide visual-only chrome via set_img_vis
    -- (preserving active=true on ShopFront controls) and only deactivate interactive *Hit nodes.
    common.set_vis(sf, true)
    for i = 1, #SHOP_HIDE_FOR_PETPEDIA do
        common.set_img_vis(common.opt_child(sf, SHOP_HIDE_FOR_PETPEDIA[i]), false)
    end
    for i = 1, #SHOP_HITS_FOR_PETPEDIA do
        common.set_vis(common.opt_child(sf, SHOP_HITS_FOR_PETPEDIA[i]), false)
    end
    common.set_vis(tip_box, true)
    tip_box:SetAnchoredPosition(346, -214)
    if tip_box.SetSizeDelta then tip_box:SetSizeDelta(278, 90) end
    for i = 1, #TIP_HIDE_FOR_PETPEDIA do
        common.set_img_vis(common.opt_child(tip_box, TIP_HIDE_FOR_PETPEDIA[i]), false)
    end
    return common.render_tooltip_preview(tip_box, pool, preview, {y = 0, width = 278, height = 90})
end

local CODEX_CARD_HIDE = {"TopLeft", "TopRight", "TopTag", "CoinIcon", "FreezeIcon", "HpRim"}
local CODEX_DETAIL_HIDE = {"LvPill", "PerkIcon", "HpRim"}

local function has_base_unit_stats(it)
    local k = it and (it.kind or it.entry_kind)
    return it ~= nil and k ~= "food" and k ~= "perk" and it.attack ~= nil and it.health ~= nil
end

local function set_codex_stat(slot, f_nm, v_nm, icon_id, x, y, w, h, val)
    local src = Enum and Enum.ImageSource and Enum.ImageSource.StaticReference
    local f, v = common.opt_child(slot, f_nm), common.opt_child(slot, v_nm)
    if f then
        if src and f.SetImage then f:SetImage(src, icon_id) end
        f:SetAnchoredPosition(x, y); if f.SetSizeDelta then f:SetSizeDelta(w, h) end
        common.set_img_vis(f, true)
    end
    if v then v:SetAnchoredPosition(x, y + 1); v.text = tostring(val); common.set_img_vis(v, true) end
end

local function place_codex_badges(slot, x, y, hide, ax, ay, asz, hx, hy, hw, hh, atk, hp)
    if not slot then return end
    common.set_vis(slot, true); slot:SetAnchoredPosition(x, y)
    local hit_n = common.opt_child(slot, "Hit"); if hit_n then hit_n:SetActive(false) end
    for j = 1, #hide do common.set_img_vis(common.opt_child(slot, hide[j]), false) end
    set_codex_stat(slot, "AtkFace", "AtkVal", common.ICON_ID.atk_fist, ax, ay, asz, asz, atk)
    set_codex_stat(slot, "HpFace", "HpVal", common.ICON_ID.heart, hx, hy, hw, hh, hp)
end

function M.render_petpedia(stage, pool, vm)
    local s2 = common.get_overlay_stage(stage)
    local base, front = stage:GetChild("PetpediaBase"), s2:GetChild("PetpediaFront")
    common.set_vis(base, true); common.set_vis(front, true)

    local team_front = common.opt_child(stage, "TeamFront")
    local offer_front = common.opt_child(stage, "OfferFront")
    local ped = vm.petpedia
    if not ped then
        if team_front then common.set_vis(team_front, false) end
        if offer_front then common.set_vis(offer_front, false) end
        render_petpedia_preview(stage, pool, nil)
        return
    end
    local bases = common.opt_child(stage, "UnitBases")
    if bases then
        common.set_vis(bases, true)
        hide_all_unit_bases(bases)
    end
    local c = ped.counts or {}
    local tab_all = ped_child(front, "CodexTabs", "TabAllLabel")
    if tab_all then
        local active = ped.category == "all"
        tab_all.text = string.format("全部 %d", c.all or 106)
        pcall(function() tab_all.bgColor = active and C_TAB_ACTIVE or C_TAB_IDLE; tab_all.fontColor = active and C_TEXT_CREAM or C_TEXT_INK end)
    end
    for idx, t in ipairs(TAB_META) do
        local lbl = ped_child(front, "CodexTabs", t.name .. "Label")
        if lbl then
            local active = ped.category == t.cat
            lbl.text = string.format("%s (%d)", t.label, c[t.cat] or 0)
            place_lobby_plate(bases, "TeamPad" .. idx, t.x, 208, t.w, 40,
                active and common.ICON_ID.btn_green or common.ICON_ID.btn_ivory, true,
                lbl, active and C_TAB_ACTIVE or C_TAB_IDLE, active and C_TEXT_CREAM or C_TEXT_INK)
        end
    end

    local tier_lbl = ped_child(front, "CodexTabs", "BtnTierFilterLabel")
    local tier_hit = ped_child(front, "CodexTabs", "BtnTierFilterHit")
    local show_tier = ped.category == "pets"
    if tier_lbl then
        common.set_img_vis(tier_lbl, show_tier)
        if show_tier then
            local tv = ped.tier or 0
            tier_lbl.text = tv == 0 and "全部阶位" or string.format("★%d", tv)
        end
    end
    if tier_hit then tier_hit:SetActive(show_tier) end
    place_lobby_plate(bases, "OfferFrame1", 492, 266, 86, 44, common.ICON_ID.btn_ivory, true,
        ped_child(front, "CodexTabs", "BtnCloseLabel"), C_BTN_IVORY, C_TEXT_INK)
    place_lobby_plate(bases, "OfferFrame2", -330, -242, 124, 42, common.ICON_ID.btn_ivory, true,
        ped_child(front, "CodexGrid", "BtnPrevPageLabel"), C_BTN_IVORY, C_TEXT_INK)
    place_lobby_plate(bases, "OfferFrame3", -38, -242, 124, 42, common.ICON_ID.btn_ivory, true,
        ped_child(front, "CodexGrid", "BtnNextPageLabel"), C_BTN_IVORY, C_TEXT_INK)
    if tier_lbl then
        place_lobby_plate(bases, "OfferFrame4", 69, 208, 100, 40, common.ICON_ID.btn_ivory, show_tier,
            tier_lbl, C_BTN_CREAM, C_TEXT_INK)
    end

    if pool.begin_frame then pool.begin_frame("petpedia") else pool.clear_all() end
    local items = ped.items or {}
    local sel = ped.selected or items[1]
    local any_card_stats = false
    if offer_front then
        common.set_vis(common.opt_child(offer_front, "Food1"), false)
        common.set_vis(common.opt_child(offer_front, "Food2"), false)
    end
    local max_cards = common.opt_child(base, "Card10") and 10 or 6
    for i = 1, max_cards do
        local it = items[i]
        local card = common.opt_child(base, "Card" .. i)
        local lbl = ped_child(front, "CodexGrid", "CardLabel" .. i)
        local hit_area = ped_child(front, "CodexGrid", "CardHit" .. i)
        local on = it ~= nil
        common.set_img_vis(card, on); common.set_img_vis(lbl, on)
        if hit_area then hit_area:SetActive(on) end
        local stat_slot = (i <= 6 and offer_front) and common.opt_child(offer_front, i <= 5 and ("Offer" .. i) or "Reward1") or nil
        if on then
            if card then card.imageColor = (sel and sel.id == it.id) and C_CARD_SEL or C_CARD_IDLE end
            if lbl then lbl.text = it.name or it.id end
            local cx, cy = common.COORDS.codex_grid_x[i], common.COORDS.codex_grid_y[i]
            if stat_slot and has_base_unit_stats(it) then
                any_card_stats = true
                place_codex_badges(stat_slot, cx, cy, CODEX_CARD_HIDE, -34, -44, 28, 34, -44, 26, 24, it.attack, it.health)
            elseif stat_slot then
                common.set_vis(stat_slot, false)
            end
            pool.place("codex_" .. i, it.art_id or it.id, it.art_kind,
                cx, cy + 12, {scale = 1.65, mirrored = false})
        elseif stat_slot then
            common.set_vis(stat_slot, false)
        end
    end
    if offer_front then common.set_vis(offer_front, any_card_stats) end
    local page_info = ped_child(front, "CodexGrid", "PageInfo")
    if page_info then page_info.text = string.format("第 %d / %d 页", ped.page or 1, ped.total_pages or 1) end

    local detail_stats = ped_child(front, "CodexGrid", "DetailStats")
    if team_front then
        for i = 2, 5 do common.set_vis(common.opt_child(team_front, "Team" .. i), false) end
    end
    local detail_slot = team_front and common.opt_child(team_front, "Team1") or nil
    if sel then
        local dh = ped_child(front, "CodexGrid", "DetailHeader")
        if dh then dh.text = sel.name or "" end
        local t_txt, t_col = common.tier_badge_info(sel.tier, sel.entry_kind or sel.kind, sel.generated, sel.rare)
        local has_cost = sel.cost ~= nil
        local is_free = has_cost and (tonumber(sel.cost) or 0) <= 0
        local tval = ped_child(front, "CodexGrid", "DetailTierVal")
        local cico = ped_child(front, "CodexGrid", "DetailCoinIcon")
        local cval = ped_child(front, "CodexGrid", "DetailCoinVal")
        if tval then
            tval.text = t_txt
            pcall(function() tval.bgColor = t_col; tval.fontColor = C_TEXT_CREAM end)
            common.set_img_vis(tval, true)
        end
        if cico then common.set_img_vis(cico, has_cost and not is_free) end
        if cval then
            common.set_img_vis(cval, has_cost)
            if has_cost then cval.text = is_free and "免费" or tostring(sel.cost) end
        end
        local show_detail_stats = detail_slot ~= nil and has_base_unit_stats(sel)
        if team_front then common.set_vis(team_front, show_detail_stats) end
        if show_detail_stats then
            place_codex_badges(detail_slot, 346, -6, CODEX_DETAIL_HIDE, -112, 0, 34, -56, 0, 32, 30, sel.attack, sel.health)
            if detail_stats then
                detail_stats:SetAnchoredPosition(394, -6)
                if detail_stats.SetSizeDelta then detail_stats:SetSizeDelta(192, 38) end
            end
        else
            if detail_slot then common.set_vis(detail_slot, false) end
            if detail_stats then
                detail_stats:SetAnchoredPosition(346, -6)
                if detail_stats.SetSizeDelta then detail_stats:SetSizeDelta(308, 38) end
            end
        end
        if detail_stats then detail_stats.text = sel.trigger_label or "" end
        local preview = petpedia.build_preview(sel, 1, sel.attack, nil, nil)
        local showed_preview = render_petpedia_preview(stage, pool, preview)
        local skills_n = ped_child(front, "CodexGrid", "DetailSkills")
        if skills_n then
            if showed_preview then
                skills_n:SetAnchoredPosition(346, -96)
                if skills_n.SetSizeDelta then skills_n:SetSizeDelta(264, 118) end
            else
                skills_n:SetAnchoredPosition(346, -136)
                if skills_n.SetSizeDelta then skills_n:SetSizeDelta(264, 180) end
            end
            local d1 = petpedia.strip_leading_trigger(sel.desc_lv1 or "", sel.trigger_label)
            local d2 = petpedia.strip_leading_trigger(sel.desc_lv2 or d1, sel.trigger_label)
            local d3 = petpedia.strip_leading_trigger(sel.desc_lv3 or d2, sel.trigger_label)
            local body = (d1 == d2 and d2 == d3) and ("效果：" .. d1) or string.format("Lv1：%s\nLv2：%s\nLv3：%s", d1, d2, d3)
            if not showed_preview then
                local kw = sel.keyword_hint or petpedia.keyword_hint_for(sel)
                if kw and kw ~= "" then body = body .. "\n" .. kw end
            end
            skills_n.text = common.normalize_stat_text(body)
        end
        pool.place("codex_preview", sel.art_id or sel.id, sel.art_kind,
            common.COORDS.codex_preview_x, common.COORDS.codex_preview_y, {scale = 2.45, mirrored = false})
    else
        if team_front then common.set_vis(team_front, false) end
        if detail_stats then
            detail_stats:SetAnchoredPosition(346, -6)
            if detail_stats.SetSizeDelta then detail_stats:SetSizeDelta(308, 38) end
            detail_stats.text = ""
        end
        render_petpedia_preview(stage, pool, nil)
    end
    if pool.end_frame then pool.end_frame() end
end

local NAME_WORDS = {
    {"ToggleSound", "ToggleShake"}, {"ToggleSpeed", "ToggleTips"},
}
local SETTINGS_BUTTONS = {"ToggleSound", "ToggleShake", "ToggleFlash", "ToggleSpeed", "ToggleTips"}

local function hide_overlay_plates(ov)
    for i = 1, 7 do
        common.set_img_vis(common.opt_child(ov, "OverlayPlate" .. i), false)
    end
end

local function place_overlay_plate(ov, idx, x, y, w, h, plate_id, label_node, fallback_bg, text_col, tint)
    local plate = common.opt_child(ov, "OverlayPlate" .. idx)
    if plate then
        common.set_plate_image(plate, plate_id, tint or C_PLATE_NATIVE)
        plate:SetAnchoredPosition(x, y)
        if plate.SetSizeDelta then plate:SetSizeDelta(w, h) end
        common.set_img_vis(plate, true)
        if label_node then
            pcall(function()
                label_node.bgColor = C_CLEAR
                if text_col then label_node.fontColor = text_col end
            end)
        end
    elseif label_node then
        pcall(function()
            if fallback_bg then label_node.bgColor = fallback_bg end
            if text_col then label_node.fontColor = text_col end
        end)
    end
end

local function style_choice(ov, plate_idx, x, y, parent, key, text, selected)
    local label = common.opt_child(parent, key .. "Label")
    if not label then return end
    label.text = text
    place_overlay_plate(ov, plate_idx, x, y, 186, 48,
        selected and common.ICON_ID.btn_gold or common.ICON_ID.btn_ivory,
        label, selected and C_CARD_SEL or C_CARD_IDLE,
        selected and C_TEXT_CREAM or C_TEXT_INK)
end

local function size_button(parent, key, w, h)
    local lbl = common.opt_child(parent, key .. "Label")
    local hit_n = common.opt_child(parent, key .. "Hit")
    if lbl and lbl.SetSizeDelta then lbl:SetSizeDelta(w, h) end
    if hit_n and hit_n.SetSizeDelta then hit_n:SetSizeDelta(w, h) end
end

local function reset_overlay_geometry(ov)
    local paper = common.opt_child(ov, "ModalPaper")
    if paper then
        paper:SetAnchoredPosition(0, 0)
        if paper.SetSizeDelta then paper:SetSizeDelta(760, 444) end
        common.set_img_vis(paper, true)
    end
    common.set_vis(common.opt_child(ov, "NamePreviewBg"), false)
    common.set_vis(common.opt_child(ov, "NamePreviewText"), false)
    common.set_btn_vis(ov, "BtnCycleCombo", false)
    size_button(ov, "BtnClose", 186, 48)
    size_button(ov, "BtnConfirm", 186, 48)
    common.set_btn_pos(ov, "BtnClose", 0, -168)
    common.set_btn_pos(ov, "BtnConfirm", 118, -168)
    local sb = common.opt_child(ov, "SettingsBody")
    if sb then
        sb:SetAnchoredPosition(0, 10)
        common.set_btn_vis(sb, "ToggleFlash", true)
        common.set_btn_vis(sb, "ToggleExtra", false)
        for i, key in ipairs(SETTINGS_BUTTONS) do
            size_button(sb, key, 430, 42)
            common.set_btn_pos(sb, key, 0, 156 - 52 * i)
        end
    end
end

local function sync_backdrop(stage, ov, vm, open, show_scrim)
    local scrim = common.opt_child(ov, "Scrim")
    if scrim then common.set_img_vis(scrim, show_scrim == true) end
    local scrim_hit = common.opt_child(ov, "ScrimHit")
    if scrim_hit then common.set_vis(scrim_hit, open == true) end
    local mscrim = common.opt_child(stage, "ModalScrim")
    if mscrim and vm and (vm.screen == "settlement" or vm.screen == "petpedia") then
        if open then
            common.set_vis(mscrim, false)
        else
            common.set_plate_image(mscrim, common.ICON_ID.rect, common.hex(common.THEME.scrim, 133))
            mscrim:SetAnchoredPosition(0, 0)
            if mscrim.SetSizeDelta then mscrim:SetSizeDelta(1280, 720) end
            common.set_vis(mscrim, true)
        end
    end
end

local function render_team_name(ov, picker, busy)
    reset_overlay_geometry(ov)
    hide_overlay_plates(ov)
    local sb = ov:GetChild("SettingsBody")
    common.set_vis(sb, true)
    common.set_vis(ov:GetChild("GuideBody"), false)
    common.set_btn_vis(sb, "ToggleFlash", false)
    local p_idx = 1
    for row, buttons in ipairs(NAME_WORDS) do
        local y = 79 - (row - 1) * 58
        local prefix, suffix = picker.prefixes[row], picker.suffixes[row]
        size_button(sb, buttons[1], 186, 48)
        size_button(sb, buttons[2], 186, 48)
        common.set_btn_pos(sb, buttons[1], -118, y)
        common.set_btn_pos(sb, buttons[2], 118, y)
        -- SettingsBody is anchored at (0, 10) inside Overlays
        style_choice(ov, p_idx, -118, y + 10, sb, buttons[1], prefix.text, picker.prefixId == prefix.id)
        p_idx = p_idx + 1
        style_choice(ov, p_idx, 118, y + 10, sb, buttons[2], suffix.text, picker.suffixId == suffix.id)
        p_idx = p_idx + 1
    end
    local prefix, suffix = picker.prefixes[3], picker.suffixes[3]
    common.set_btn_vis(ov, "BtnClose", true)
    common.set_btn_vis(ov, "BtnConfirm", true)
    common.set_btn_pos(ov, "BtnClose", -118, -25)
    common.set_btn_pos(ov, "BtnConfirm", 118, -25)
    style_choice(ov, 5, -118, -25, ov, "BtnClose", prefix.text, picker.prefixId == prefix.id)
    style_choice(ov, 6, 118, -25, ov, "BtnConfirm", suffix.text, picker.suffixId == suffix.id)
    ov:GetChild("ModalTitle").text = picker.preview
        or (picker.timed and "各选一个词，超时沿用席位名" or "给队伍起名")
    local commit = ov:GetChild("NameCommitLabel")
    local available = picker.preview ~= nil and not busy
    commit.text = busy and "等待就绪确认…" or ((picker.retry or picker.submission) and "重试出战" or "确认并出战")
    place_overlay_plate(ov, 7, 0, -168, 224, 48, common.ICON_ID.btn_green, commit,
        available and C_BTN_PRIMARY or C_BTN_DISABLED,
        available and C_TEXT_CREAM or C_BTN_DISABLED_INK,
        available and C_PLATE_NATIVE or C_PLATE_DIS)
    ov:GetChild("NameCommitHit"):SetActive(available)
end

function M.render_overlays(stage, vm, standings_open, online_lb)
    local s2 = common.get_overlay_stage(stage)
    local ov = s2 and common.opt_child(s2, "Overlays")
    if not ov then return end
    local picker = vm.team_name_picker
    common.set_btn_vis(ov, "NameCommit", picker ~= nil)
    if picker then
        common.set_vis(ov, true)
        sync_backdrop(stage, ov, vm, true, false)
        if vm.screen ~= "battle" then common.set_battle_front_mode(stage, "off") end
        render_standings_table(stage, nil, {visible = false})
        render_team_name(ov, picker, vm.team_name_busy)
        return "suffix", picker
    end
    local show_settings = vm.settings_open == true
    local abandon = vm.confirm_abandon
    local show_abandon = not show_settings and abandon ~= nil
    local show_confirm = not show_settings and (vm.confirm_lobby_open == true or show_abandon)
    local show_exit = (not show_settings) and (not show_confirm) and (vm.exit_open == true)
    local show_guide = (not show_settings) and (not show_confirm) and (not show_exit) and (vm.guide_open == true)
    local show_standings = (not show_settings) and (not show_confirm) and (not show_exit) and (not show_guide) and (standings_open == true)
    local any = show_settings or show_confirm or show_exit or show_guide or show_standings
    if not any then
        reset_overlay_geometry(ov)
        hide_overlay_plates(ov)
        sync_backdrop(stage, ov, vm, false, true)
        common.set_vis(ov, false)
        return
    end

    common.set_vis(ov, true)
    reset_overlay_geometry(ov)
    hide_overlay_plates(ov)
    sync_backdrop(stage, ov, vm, true, true)
    if vm.screen ~= "battle" then common.set_battle_front_mode(stage, "off") end

    -- Any non-standings overlay must hide shared StandingsTable (e.g. ConfirmLobby opened over Settlement)
    if not show_standings then
        render_standings_table(stage, nil, {visible = false})
    end

    local sb, gb = ov:GetChild("SettingsBody"), ov:GetChild("GuideBody")
    common.set_vis(sb, show_settings)
    common.set_vis(gb, show_guide or show_exit or show_confirm)

    local close_lbl, confirm_lbl = ov:GetChild("BtnCloseLabel"), ov:GetChild("BtnConfirmLabel")
    local is_multi = online_lb and online_lb.connected and (online_lb.present or 0) > 1
    local show_solo_exit = show_exit and not is_multi
    common.set_btn_vis(ov, "BtnClose", true)
    common.set_btn_vis(ov, "BtnConfirm", show_confirm or show_solo_exit)
    if show_abandon then
        common.set_btn_pos(ov, "BtnClose", -118, -168); common.set_btn_pos(ov, "BtnConfirm", 118, -168)
        place_overlay_plate(ov, 1, -118, -168, 186, 48, common.ICON_ID.btn_ivory, close_lbl, C_BTN_IVORY, C_TEXT_INK)
        place_overlay_plate(ov, 2, 118, -168, 186, 48, common.ICON_ID.btn_crimson, confirm_lbl, C_BTN_DANGER, C_TEXT_CREAM)
        ov:GetChild("ModalTitle").text = "放弃本局"
        gb.text = abandon.target and "放弃当前进度并开始新的一局？" or "确认放弃后，就不能继续当前对局。"
        close_lbl.text = "保留本局"
        if confirm_lbl then confirm_lbl.text = "确认放弃" end
        return "abandon", abandon
    elseif show_confirm then
        local ended_settle = vm.screen == "settlement" and vm.settlement and vm.settlement.ended == true
        common.set_btn_pos(ov, "BtnClose", -118, -168); common.set_btn_pos(ov, "BtnConfirm", 118, -168)
        place_overlay_plate(ov, 1, -118, -168, 186, 48, common.ICON_ID.btn_ivory, close_lbl, C_BTN_IVORY, C_TEXT_INK)
        place_overlay_plate(ov, 2, 118, -168, 186, 48, common.ICON_ID.btn_crimson, confirm_lbl, C_BTN_DANGER, C_TEXT_CREAM)
        ov:GetChild("ModalTitle").text = "返回大厅"
        gb.text = ended_settle and CONFIRM_LOBBY_ENDED_TEXT or CONFIRM_LOBBY_TEXT
        close_lbl.text = ended_settle and "留在结算" or "继续游玩"
        if confirm_lbl then confirm_lbl.text = "返回大厅" end
        return "lobby"
    elseif show_solo_exit then
        -- Preserve WS4 tiered early-exit warning copy verbatim.
        common.set_btn_pos(ov, "BtnClose", -118, -168); common.set_btn_pos(ov, "BtnConfirm", 118, -168)
        place_overlay_plate(ov, 1, -118, -168, 186, 48, common.ICON_ID.btn_ivory, close_lbl, C_BTN_IVORY, C_TEXT_INK)
        place_overlay_plate(ov, 2, 118, -168, 186, 48, common.ICON_ID.btn_crimson, confirm_lbl, C_BTN_DANGER, C_TEXT_CREAM)
        local eq = vm.exit_qualification
        ov:GetChild("ModalTitle").text = (eq and eq.early_exit) and "提前退出提示" or "退出游戏"
        gb.text = (eq and eq.warning_text) or EXIT_SOLO_TEXT
        close_lbl.text = "留在这里"
        if confirm_lbl then confirm_lbl.text = "确认退出" end
        return "exit"
    else
        common.set_btn_pos(ov, "BtnClose", 0, -168)
        if show_settings then
            common.set_btn_vis(sb, "ToggleFlash", true)
            for i, key in ipairs(SETTINGS_BUTTONS) do
                local ly = 156 - 52 * i
                size_button(sb, key, 430, 42)
                common.set_btn_pos(sb, key, 0, ly)
                local label = common.opt_child(sb, key .. "Label")
                -- SettingsBody is anchored at (0, 10) inside Overlays
                place_overlay_plate(ov, i, 0, ly + 10, 430, 44, common.ICON_ID.btn_ivory, label, C_BTN_CREAM, C_TEXT_INK)
            end
            place_overlay_plate(ov, 6, 0, -168, 186, 48, common.ICON_ID.btn_green, close_lbl, C_BTN_PRIMARY, C_TEXT_CREAM)
            ov:GetChild("ModalTitle").text, close_lbl.text = "游戏设置", "返回"
            local cfg = vm.settings or {}
            local am = cfg.audio_mode or (cfg.sound_enabled == false and "mute" or (cfg.bgm_enabled == false and "sfx" or "all"))
            sb:GetChild("ToggleSoundLabel").text = AUDIO_MODE_LABELS[am] or AUDIO_MODE_LABELS.all
            sb:GetChild("ToggleShakeLabel").text = "战斗震屏：" .. (cfg.screen_shake and "开启" or "关闭")
            local flash_lbl = common.opt_child(sb, "ToggleFlashLabel")
            if flash_lbl then
                flash_lbl.text = "护眼弱闪：" .. (cfg.reduce_flash and "开启" or "关闭")
            end
            sb:GetChild("ToggleSpeedLabel").text = "默认战斗倍速：" .. tostring(cfg.default_speed or 1) .. "x"
            sb:GetChild("ToggleTipsLabel").text = "新手引导：" .. (cfg.beginner_tips and "开启" or "关闭")
        elseif show_exit then
            place_overlay_plate(ov, 1, 0, -168, 186, 48, common.ICON_ID.btn_green, close_lbl, C_BTN_PRIMARY, C_TEXT_CREAM)
            ov:GetChild("ModalTitle").text, gb.text, close_lbl.text = "退出游戏", EXIT_MULTI_TEXT, "知道了"
        elseif show_standings then
            place_overlay_plate(ov, 1, 0, -168, 186, 48, common.ICON_ID.btn_green, close_lbl, C_BTN_PRIMARY, C_TEXT_CREAM)
            ov:GetChild("ModalTitle").text, close_lbl.text = "本局实时榜单", "返回"
            local hud = vm.hud or {}
            render_standings_table(stage, vm.standings, {
                visible = true,
                y = 14,
                wins_unknown = hud.wins_unknown == true or (hud.authority == "server" and hud.mode == "friend_duel"),
                empty_text = "当前为单人竞技场模式",
            })
        elseif show_guide then
            place_overlay_plate(ov, 1, 0, -168, 186, 48, common.ICON_ID.btn_green, close_lbl, C_BTN_PRIMARY, C_TEXT_CREAM)
            ov:GetChild("ModalTitle").text, close_lbl.text = "玩法指引", "返回"
            gb.text = table.concat((vm.lobby and vm.lobby.guide_steps) or {}, "\n\n")
        end
    end
end

function M.find_overlay_hit(stage, path)
    return common.find_overlay_child(stage, path)
end

local function find_ped_hit(s2, group, name)
    local pf = s2 and common.opt_child(s2, "PetpediaFront")
    if not pf then return nil end
    local sub = group and common.opt_child(pf, group) or nil
    local node = sub and common.opt_child(sub, name) or nil
    if node then return node end
    return common.opt_child(pf, name)
end

function M.wire_overlay_hits(stage, hooks)
    local s2 = common.get_overlay_stage(stage)
    if not s2 or not hooks then return nil end
    local on_node_click = hooks.on_node_click
    local bind_ev = hooks.bind_ev
    local CLICK = hooks.CLICK
    local DOWN = hooks.DOWN

    -- Settlement
    on_node_click(common.find_overlay_child(stage, "SettlementFront/BtnReplayHit"), "SettlementFront/BtnReplayHit", hooks.on_settlement_replay)
    on_node_click(common.find_overlay_child(stage, "SettlementFront/BtnNextRoundHit"), "SettlementFront/BtnNextRoundHit", hooks.on_settlement_next, nil, hooks.can_settlement_next)
    on_node_click(common.find_overlay_child(stage, "SettlementFront/BtnFastForwardHit"), "SettlementFront/BtnFastForwardHit", hooks.on_settlement_fast_forward, nil, hooks.can_settlement_next)
    on_node_click(common.find_overlay_child(stage, "SettlementFront/BtnToLobbyHit"), "SettlementFront/BtnToLobbyHit", hooks.on_return_lobby)

    -- Battle Menu (Group 2)
    on_node_click(common.find_overlay_child(stage, "BattleMenu/BtnBattleReplayHit"), "BattleMenu/BtnBattleReplayHit", hooks.on_battle_replay)
    on_node_click(common.find_overlay_child(stage, "BattleMenu/BtnBattleLobbyHit"), "BattleMenu/BtnBattleLobbyHit", hooks.on_return_lobby)

    -- Petpedia Codex
    on_node_click(find_ped_hit(s2, "CodexTabs", "BtnCloseHit"), "PetpediaFront/CodexTabs/BtnCloseHit", hooks.on_codex_close)
    local codex_tabs = {
        {"All", "pets"}, {"Pets", "pets"}, {"Rare", "rare"},
        {"Tokens", "tokens"}, {"Foods", "foods"}, {"Perks", "perks"},
    }
    for _, t in ipairs(codex_tabs) do
        on_node_click(find_ped_hit(s2, "CodexTabs", "Tab" .. t[1] .. "Hit"), "PetpediaFront/Tab" .. t[1] .. "Hit", function()
            hooks.on_codex_tab(t[2])
        end)
    end
    for tier = 0, 6 do
        on_node_click(find_ped_hit(s2, "CodexTabs", "TierDie" .. tier .. "Hit"), "PetpediaFront/TierDie" .. tier .. "Hit", function()
            hooks.on_codex_tier(tier)
        end)
    end
    on_node_click(find_ped_hit(s2, "CodexTabs", "BtnTierFilterHit"), "PetpediaFront/BtnTierFilterHit", hooks.on_codex_tier_cycle)
    on_node_click(find_ped_hit(s2, "CodexGrid", "BtnPrevPageHit"), "PetpediaFront/BtnPrevPageHit", hooks.on_codex_prev_page)
    on_node_click(find_ped_hit(s2, "CodexGrid", "BtnNextPageHit"), "PetpediaFront/BtnNextPageHit", hooks.on_codex_next_page)
    for i = 1, 10 do
        on_node_click(find_ped_hit(s2, "CodexGrid", "CardHit" .. i), "PetpediaFront/CardHit" .. i, function()
            hooks.on_codex_card(i)
        end)
    end

    -- Overlays (Scrim, Confirm/Close DOWN guards, NameCommit, Settings)
    bind_ev(common.find_overlay_child(stage, "Overlays/ScrimHit"), CLICK, hooks.on_scrim_click)
    bind_ev(common.find_overlay_child(stage, "Overlays/BtnConfirmHit"), DOWN, hooks.on_confirm_down)
    bind_ev(common.find_overlay_child(stage, "Overlays/BtnCloseHit"), DOWN, hooks.on_close_down)
    on_node_click(common.find_overlay_child(stage, "Overlays/NameCommitHit"), "Overlays/NameCommitHit", nil, hooks.on_name_commit)
    on_node_click(common.find_overlay_child(stage, "Overlays/BtnCycleComboHit"), "Overlays/BtnCycleComboHit", nil, hooks.on_name_cycle)
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleSoundHit"), "Overlays/SettingsBody/ToggleSoundHit", hooks.on_toggle_sound, hooks.on_name_word("prefix", 1))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleShakeHit"), "Overlays/SettingsBody/ToggleShakeHit", hooks.on_toggle_shake, hooks.on_name_word("suffix", 1))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleFlashHit"), "Overlays/SettingsBody/ToggleFlashHit", hooks.on_toggle_flash)
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleSpeedHit"), "Overlays/SettingsBody/ToggleSpeedHit", hooks.on_toggle_speed, hooks.on_name_word("prefix", 2))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleTipsHit"), "Overlays/SettingsBody/ToggleTipsHit", hooks.on_toggle_tips, hooks.on_name_word("suffix", 2))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleExtraHit"), "Overlays/SettingsBody/ToggleExtraHit", hooks.on_toggle_extra)

    return s2
end

return M
