-- Lobby, Settlement, Petpedia Codex, and Settings/Standings/Guide/Exit/Confirm Overlay renderers.
-- Harmonized to Candidate A (Soft Storybook Pasture 60-30-10) tokens from turtle_ui_common.THEME.
local common = require("turtle_ui_common")
local petpedia = require("turtle_petpedia")

local M = {}
local T = common.THEME

local LOBBY_MASCOTS = {"turtle", "otter", "penguin"}
local C_TEXT_CREAM = common.hex(T.cream)
local C_TEXT_INK = common.hex(T.ink)
local C_TEXT_MUTED = common.hex(T.ink_muted)
local C_CARD_SEL = common.hex(T.slot_selected)
local C_CARD_IDLE = common.hex(T.parchment_warm)
local C_PLATE_NATIVE = common.hex("#FFFFFF")
local C_CLEAR = common.rgba(0, 0, 0, 0)
local C_BTN_PRIMARY = common.hex(T.cta_primary)
local C_BTN_TEAL = common.hex(T.cta_teal)
local C_BTN_HONEY = common.hex(T.cta_honey)
local C_BTN_DANGER = common.hex(T.cta_danger)
local C_BTN_DISABLED = common.hex(T.cta_disabled)
local C_BTN_DISABLED_INK = common.hex(T.cta_disabled_ink)
local C_BTN_CHAMPION = common.hex(T.cta_champion or "#FFB81C")
local C_SHOWCASE_WIN = common.hex(T.parchment_green)
local C_SHOWCASE_CHAMPION = common.hex(T.parchment_gold or "#FFE8A3")
local C_SHOWCASE_LOSS = common.hex(T.parchment_rose or "#FFF5F3")
local C_SHOWCASE_DRAW = common.hex(T.parchment_warm)
local C_ORANGE_BTN = common.hex(T.orange_primary or "#FF7C18")
local C_ORANGE_INK = common.hex(T.orange_ink or "#632708")
local C_SEC_CREAM = common.hex(T.secondary_cream or "#FFF4DA")
local C_SHADOW_MEADOW = common.hex(T.pad_shadow or "#8C6B1A", 110)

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

    local title = common.opt_child(front, "TitleText")
    if title then title.text = "小动物自走棋" end
    local sub = common.opt_child(front, "Subtitle")
    if sub then
        sub.text = (ol and (ol.synced or (ol.feedback_text and ol.feedback_text ~= "")))
            and (ol.status_text or "正在连接千星关卡") or "龟龟包 · 经典模式"
    end

    local codex_lbl = common.opt_child(front, "BtnCodexLabel")
    if codex_lbl then codex_lbl.text = "图鉴" end
    local set_lbl = common.opt_child(front, "BtnSettingsLabel")
    if set_lbl then set_lbl.text = "设置" end
    local guide_lbl = common.opt_child(front, "BtnGuideLabel")
    if guide_lbl then
        guide_lbl.text = "玩法指引"
        pcall(function() guide_lbl.bgColor = C_SEC_CREAM; guide_lbl.fontColor = C_ORANGE_INK end)
    end
    local exit_lbl = common.opt_child(front, "BtnExitLabel")
    if exit_lbl then exit_lbl.text = "退出游戏" end
    common.set_plate_image(common.opt_child(front, "BtnCodexBg"), common.ICON_ID.white_plate, C_ORANGE_BTN)
    style_btn_face(front, "BtnCodex", C_ORANGE_BTN, C_ORANGE_INK)
    common.set_plate_image(common.opt_child(front, "BtnSettingsBg"), common.ICON_ID.white_plate, C_ORANGE_BTN)
    style_btn_face(front, "BtnSettings", C_ORANGE_BTN, C_ORANGE_INK)
    common.set_plate_image(common.opt_child(front, "BtnExitBg"), common.ICON_ID.white_plate, C_SEC_CREAM)
    style_btn_face(front, "BtnExit", C_SEC_CREAM, C_ORANGE_INK)

    if has_friend then
        local duel_lbl = common.opt_child(front, "BtnDuelLabel")
        common.set_btn_pos(front, "BtnDuel", -244, -186)
        common.set_btn_size(front, "BtnDuel", 120, 44)
        if duel_lbl then
            local duel_bg, duel_ink = C_SEC_CREAM, C_ORANGE_INK
            local duel_busy = ol and ((ol.start_pending and ol.pending_mode == "friend_duel")
                or ((ol.starting or ol.ending) and (ol.mode == "friend_duel" or ol.mode == nil)))
            if ol and ol.friend_ready then
                duel_lbl.text, duel_bg, duel_ink = "等待好友准备…", C_BTN_HONEY, C_ORANGE_INK
            elseif duel_busy or (ol and (ol.start_pending or ol.starting or ol.ending)) then
                duel_lbl.text = ol.ending and "正在清理对局…" or "正在进入 1v1…"
            else
                duel_lbl.text = "好友 1v1"
            end
            pcall(function() duel_lbl.bgColor = duel_bg; duel_lbl.fontColor = duel_ink end)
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

    if show_cont then
        local cont_x = show_abandon and -74 or 0
        common.set_btn_pos(front, "BtnContinue", cont_x, -34)
        common.set_btn_size(front, "BtnContinue", 340, 62)
        local cont_bg = common.opt_child(front, "BtnContinueBg")
        if cancel_start then
            common.set_plate_image(cont_bg, common.ICON_ID.white_plate, C_BTN_DANGER)
            style_btn_face(front, "BtnContinue", C_BTN_DANGER, C_TEXT_CREAM)
            front:GetChild("BtnContinueLabel").text = ol.friend_ready and "取消准备" or "取消开局"
        else
            common.set_plate_image(cont_bg, common.ICON_ID.white_plate, C_ORANGE_BTN)
            style_btn_face(front, "BtnContinue", C_ORANGE_BTN, C_ORANGE_INK)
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
            common.set_btn_pos(front, "BtnAbandon", 182, -34)
            common.set_btn_size(front, "BtnAbandon", 144, 50)
            style_btn_face(front, "BtnAbandon", C_BTN_DANGER, C_TEXT_CREAM)
        end

        common.set_btn_pos(front, "BtnArena", -168, -114)
        common.set_btn_size(front, "BtnArena", 290, 50)
        common.set_btn_pos(front, "BtnRoom", 168, -114)
        common.set_btn_size(front, "BtnRoom", 290, 50)
        front:GetChild("BtnArenaLabel").text = "新开：单人竞技场"
        front:GetChild("BtnRoomLabel").text = "新开：八人锦标赛"
        common.set_plate_image(common.opt_child(front, "BtnArenaBg"), common.ICON_ID.white_plate, C_SEC_CREAM)
        common.set_plate_image(common.opt_child(front, "BtnRoomBg"), common.ICON_ID.white_plate, C_SEC_CREAM)
        style_btn_face(front, "BtnArena", C_SEC_CREAM, C_ORANGE_INK)
        style_btn_face(front, "BtnRoom", C_SEC_CREAM, C_ORANGE_INK)
    else
        -- Clean Home: vertical stack of 2 bright-orange mode entry buttons matching home.png
        common.set_btn_pos(front, "BtnArena", 0, -39)
        common.set_btn_size(front, "BtnArena", 340, 60)
        common.set_plate_image(common.opt_child(front, "BtnArenaBg"), common.ICON_ID.white_plate, C_ORANGE_BTN)
        front:GetChild("BtnArenaLabel").text = "单人竞技场 · 10胜"
        style_btn_face(front, "BtnArena", C_ORANGE_BTN, C_ORANGE_INK)

        common.set_btn_pos(front, "BtnRoom", 0, -114)
        common.set_btn_size(front, "BtnRoom", 340, 56)
        common.set_plate_image(common.opt_child(front, "BtnRoomBg"), common.ICON_ID.white_plate, C_ORANGE_BTN)
        front:GetChild("BtnRoomLabel").text = "八人锦标赛 · 1+7 AI"
        style_btn_face(front, "BtnRoom", C_ORANGE_BTN, C_ORANGE_INK)
    end

    local tip_text = (has_friend and not ol and unavailable_message) or lb.tip
        or "选择模式即可开玩，返回大厅可保留当前对局"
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

    -- Ground the 3 bottom mascots cleanly on the meadow road (0 extra controls via UnitBases/TeamPad2..4).
    local bases = common.opt_child(stage, "UnitBases")
    if bases and common.opt_child(bases, "TeamPad2") then
        common.set_vis(bases, true)
        hide_all_unit_bases(bases)
        for i = 1, 3 do
            local pad = common.opt_child(bases, "TeamPad" .. (i + 1))
            if pad then
                if pad.SetImage and Enum and Enum.ImageSource then
                    pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
                end
                pad:SetAnchoredPosition(common.COORDS.lobby_mascot_x[i], common.COORDS.lobby_mascot_y - 36)
                pad:SetSizeDelta(94, 22)
                pad.imageColor = C_SHADOW_MEADOW
                common.set_img_vis(pad, true)
            end
        end
    end

    if pool.begin_frame then pool.begin_frame("lobby") else pool.clear_all() end
    local t = clock or 0
    for i = 1, 3 do
        local x, y = common.COORDS.lobby_mascot_x[i], common.COORDS.lobby_mascot_y
        local phase = t * 3.2 + i * 1.4
        pool.place("mascot_" .. i, LOBBY_MASCOTS[i], "pet", x, y, {
            scale = 2.15, mirrored = i == 3, dy = 3.2 * math.sin(phase),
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
    if not show and opts.populate_only ~= true then return end

    tbl:SetAnchoredPosition(0, opts.y or 0)
    local list = rows or {}
    local count = #list
    if count == 0 then
        local r1 = common.opt_child(tbl, "Row1Text")
        if r1 then
            r1:SetAnchoredPosition(0, 0)
            if r1.SetSizeDelta then r1:SetSizeDelta(540, 64) end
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
    local row_ys = common.COORDS.standings_row_y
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
            local raw_name = utf8_clip(r.name or "", is_self and 7 or 10)
            local rank = r.rank_unknown and "—" or string.format("#%d", r.rank or i)
            local ry = (row_ys and row_ys[i]) or (186 - (i - 1) * 52)
            if txt_n then
                txt_n:SetAnchoredPosition(-72, ry)
                if txt_n.SetSizeDelta then txt_n:SetSizeDelta(380, 44) end
                pcall(function() txt_n.bgColor = row_bg; txt_n.fontColor = row_ink end)
                txt_n.text = string.format(" %s %s%s%s", rank, is_self and "★ " or "", raw_name, is_self and " (我方)" or "")
                common.set_img_vis(txt_n, true)
            end
            if hrt_n then
                hrt_n:SetAnchoredPosition(150, ry)
                common.apply_heart_sprite(hrt_n, alive)
                common.set_img_vis(hrt_n, r.lives ~= nil)
            end
            if lif_n then
                lif_n:SetAnchoredPosition(184, ry)
                if lif_n.SetSizeDelta then lif_n:SetSizeDelta(52, 34) end
                pcall(function() lif_n.fontColor = alive and C_TEXT_INK or C_TEXT_OUT end)
                lif_n.text = r.lives == nil and "—" or (alive and tostring(r.lives) or "已淘汰")
                common.set_img_vis(lif_n, true)
            end
            if trp_n then
                trp_n:SetAnchoredPosition(228, ry)
                trp_n.imageColor = alive and C_TROPHY_ON or C_TROPHY_OUT
                common.set_img_vis(trp_n, not hide_wins)
            end
            if win_n then
                win_n:SetAnchoredPosition(258, ry)
                if win_n.SetSizeDelta then win_n:SetSizeDelta(44, 34) end
                pcall(function() win_n.fontColor = alive and C_TEXT_INK or C_TEXT_OUT end)
                win_n.text = tostring(r.wins or 0)
                common.set_img_vis(win_n, not hide_wins)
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

local function format_round_delta(s)
    if s.bye then return "本轮轮空，未进行战斗 · 生命不变" end
    if s.wins_delta and s.wins_delta > 0 and s.pre_wins ~= nil and s.post_wins ~= nil then
        return string.format("奖杯 +%d（%d → %d）", s.wins_delta, s.pre_wins, s.post_wins)
    end
    if s.lives_delta and s.lives_delta < 0 and s.pre_lives ~= nil and s.post_lives ~= nil then
        return string.format("生命 %d（%d → %d）", s.lives_delta, s.pre_lives, s.post_lives)
    end
    if s.outcome == "win" then return "本轮获胜 · 阵容更进一步" end
    if s.outcome == "loss" then return "本轮惜败 · 调整阵容再战" end
    return "本轮平局 · 生命与奖杯不变"
end

local function format_finale_subtitle(s)
    local fs = s.finale_state
    if fs == "arena_victory" then return "你已集齐 10 座奖杯，荣登草原殿堂" end
    if fs == "arena_eliminated" then return "竞技场淘汰 · 调整阵容再战一场" end
    if fs == "solo_champion" then return "八席混战力压群雄，夺得最终冠军" end
    if fs == "solo_eliminated" then
        return s.room_ended and "八席房已决出最终排行" or "已淘汰 · 可快进查看房间最终排行"
    end
    if fs == "duel_victory" then return "1v1 好友决斗获胜！" end
    if fs == "duel_eliminated" then return "1v1 好友决斗结束" end
    return ""
end

local function render_finale_slot(team_front, slot_idx, sx, y, u)
    local card = team_front and common.opt_child(team_front, "Team" .. slot_idx)
    if not card then return end
    if not u or u.empty then
        common.set_vis(card, false)
        return
    end
    common.set_vis(card, true)
    card:SetAnchoredPosition(sx, y)
    local hit_n = common.opt_child(card, "Hit")
    if hit_n then hit_n:SetActive(false) end
    local lv = common.opt_child(card, "LvPill")
    if lv then
        lv:SetAnchoredPosition(0, 56)
        lv.text = common.level_text(u.level, u.xp)
        common.set_img_vis(lv, true)
    end
    local perk = common.opt_child(card, "PerkIcon")
    if perk then
        local pid = u.perk and common.PERK_ICON_ID[u.perk]
        common.set_img_vis(perk, pid ~= nil)
        if pid then
            if perk.SetImage and Enum and Enum.ImageSource then
                perk:SetImage(Enum.ImageSource.StaticReference, pid)
            end
            perk:SetAnchoredPosition(-36, 28)
            if perk.SetSizeDelta then perk:SetSizeDelta(24, 24) end
        end
    end
    local src = Enum and Enum.ImageSource and Enum.ImageSource.StaticReference
    local af, av = common.opt_child(card, "AtkFace"), common.opt_child(card, "AtkVal")
    if af then
        if src and af.SetImage then af:SetImage(src, common.ICON_ID.atk_fist) end
        af:SetAnchoredPosition(-28, -44); if af.SetSizeDelta then af:SetSizeDelta(34, 34) end
        common.set_img_vis(af, true)
    end
    if av then av:SetAnchoredPosition(-28, -43); av.text = tostring(u.attack or 1); common.set_img_vis(av, true) end
    local hf, hv = common.opt_child(card, "HpFace"), common.opt_child(card, "HpVal")
    if hf then
        if src and hf.SetImage then hf:SetImage(src, common.ICON_ID.heart) end
        hf:SetAnchoredPosition(28, -44); if hf.SetSizeDelta then hf:SetSizeDelta(32, 30) end
        common.set_img_vis(hf, true)
    end
    if hv then hv:SetAnchoredPosition(28, -43); hv.text = tostring(u.health or 1); common.set_img_vis(hv, true) end
end

function M.render_settlement(stage, pool, vm)
    local s2 = common.get_overlay_stage(stage)
    local base, front = stage:GetChild("SettlementBase"), s2:GetChild("SettlementFront")
    common.set_vis(base, true); common.set_vis(front, true)

    local s = vm.settlement
    if not s then return end
    local mode_lbl = s.mode == "arena" and "单人竞技场" or s.mode == "friend_duel" and "好友 1v1" or "八人锦标赛"
    local show_victory = not s.historical_duel and s.victory == true
    local show_ended = not s.historical_duel and s.ended == true
    local is_loss = (show_ended and not show_victory) or s.outcome == "loss"
    local is_win = (not show_victory) and (s.outcome == "win")
    local is_bye = s.bye == true

    local paper = common.opt_child(base, "CardPaper")
    local ribbon = common.opt_child(base, "HeaderRibbon")
    local sunburst = common.opt_child(base, "Sunburst")
    local emblem = common.opt_child(base, "EmblemIcon")
    local showcase = common.opt_child(base, "Showcase")

    local ribbon_col = (show_victory or is_win) and C_BTN_CHAMPION
        or (is_loss and C_BTN_DANGER or (is_bye and C_BTN_HONEY or C_BTN_TEAL))
    if paper then
        paper:SetAnchoredPosition(0, 0)
        if paper.SetSizeDelta then paper:SetSizeDelta(show_ended and 820 or 560, show_ended and 562 or 460) end
    end
    if ribbon then
        ribbon:SetAnchoredPosition(0, show_ended and 280 or 230)
        if ribbon.SetSizeDelta then ribbon:SetSizeDelta(show_ended and 380 or 320, show_ended and 58 or 54) end
        ribbon.imageColor = ribbon_col
        common.set_img_vis(ribbon, true)
    end
    if sunburst then
        sunburst:SetAnchoredPosition(show_ended and -196 or 0, show_ended and 172 or 136)
        if sunburst.SetSizeDelta then sunburst:SetSizeDelta(show_ended and 92 or 84, show_ended and 92 or 84) end
        common.set_img_vis(sunburst, show_victory or is_win)
    end
    if emblem then
        emblem:SetAnchoredPosition(show_ended and -196 or 0, show_ended and 172 or 136)
        if emblem.SetSizeDelta then emblem:SetSizeDelta(show_ended and 60 or 54, show_ended and 60 or 54) end
        if emblem.SetImage and Enum and Enum.ImageSource then
            local icon_id = (show_victory or is_win) and 105115 or (is_loss and common.ICON_ID.heart_mono or common.ICON_ID.star)
            emblem:SetImage(Enum.ImageSource.StaticReference, icon_id)
        end
        emblem.imageColor = is_loss and C_BTN_DANGER or C_PLATE_NATIVE
        common.set_img_vis(emblem, true)
    end

    local place_lbl = not s.historical_duel and s.place and string.format(" 第 %d 名", s.place)
        or string.format(" 第 %d 轮", s.round or 1)
    local mode_badge = front:GetChild("ModeBadge")
    mode_badge.text = mode_lbl .. place_lbl
    mode_badge:SetAnchoredPosition(show_ended and 36 or 0, show_ended and 214 or 184)

    local title_node = front:GetChild("ResultTitle")
    title_node.text = s.final_title or s.outcome_label or "对局结算"
    title_node:SetAnchoredPosition(0, show_ended and 280 or 230)
    pcall(function() title_node.fontColor = C_TEXT_CREAM end)

    local sub_node = common.opt_child(front, "SubtitleText")
    if sub_node then
        sub_node:SetAnchoredPosition(show_ended and 36 or 0, show_ended and 178 or 84)
        sub_node.text = show_ended and format_finale_subtitle(s) or format_round_delta(s)
        common.set_img_vis(sub_node, true)
    end

    local lineup_hdr = common.opt_child(front, "LineupHeading")
    if lineup_hdr then
        common.set_img_vis(lineup_hdr, show_ended)
        if show_ended then
            lineup_hdr:SetAnchoredPosition(0, 102)
            lineup_hdr.text = vm.team_name and (vm.team_name .. " · 终局主力阵容纪念") or "终局主力阵容纪念"
        end
    end

    -- Graphical metrics bar (real Wins/Place, real Hearts, real Round)
    local met_y = show_ended and 136 or 32
    local win_ico = common.opt_child(front, "WinIcon")
    if win_ico then win_ico:SetAnchoredPosition(-196, met_y) end
    local round_ico = common.opt_child(front, "RoundIcon")
    if round_ico then round_ico:SetAnchoredPosition(112, met_y) end

    local win_val = stage:GetChild("WinVal")
    win_val:SetAnchoredPosition(-146, met_y); win_val:SetSizeDelta(96, 39)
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
        common.set_life_heart(stage, i, lives and i <= lives, -54 + (i - 1) * 28, met_y, 24)
    end
    local summary = stage:GetChild("Summary")
    summary:SetAnchoredPosition(196, met_y); summary:SetSizeDelta(150, 36)
    summary.fontColor = C_TEXT_MUTED
    summary.text = string.format("第 %d 轮", s.round or 1)
    common.set_img_vis(summary, true)

    -- Populate StandingsTable data for room modes while keeping it hidden on Settlement card (open via leaderboard button)
    render_standings_table(stage, s.standings, {
        visible = false,
        populate_only = s.standings ~= nil and #s.standings > 0,
        wins_unknown = s.wins_unknown == true or (s.authority == "server" and s.mode == "friend_duel"),
    })

    -- Buttons: Round Settlement vs 4-State Finale (Eliminated players NEVER see "下一轮"!)
    local next_lbl
    local next_waiting = false
    if s.authority == "server" then
        next_lbl = s.ended and "返回大厅" or (s.can_next_round and "确认下一轮" or "等待下一轮")
        next_waiting = (not s.ended) and (not s.can_next_round)
    else
        next_lbl = show_ended and "再来一局" or "下一轮"
    end
    front:GetChild("BtnNextRoundLabel").text = next_lbl
    local next_bg_n = common.opt_child(front, "BtnNextRoundBg")
    common.set_plate_image(next_bg_n, common.ICON_ID.white_plate, next_waiting and C_BTN_DISABLED or C_ORANGE_BTN)
    style_btn_face(front, "BtnNextRound", next_waiting and C_BTN_DISABLED or C_ORANGE_BTN,
        next_waiting and C_BTN_DISABLED_INK or C_ORANGE_INK)

    local can_replay = s.can_replay_battle == true and not is_bye
    common.set_btn_vis(front, "BtnReplay", can_replay)
    local replay_lbl = common.opt_child(front, "BtnReplayLabel")
    if replay_lbl then replay_lbl.text = show_ended and "回看终局" or "回看战斗" end
    style_btn_face(front, "BtnReplay", C_SEC_CREAM, C_ORANGE_INK)

    local hide_dup_lobby = (s.authority == "server" and s.ended == true)
    common.set_btn_vis(front, "BtnToLobby", not hide_dup_lobby)
    local lobby_lbl = common.opt_child(front, "BtnToLobbyLabel")
    if lobby_lbl then lobby_lbl.text = show_ended and "返回大厅" or "大厅" end
    style_btn_face(front, "BtnToLobby", C_SEC_CREAM, C_ORANGE_INK)

    local show_ff = show_ended and s.mode == "solo_room" and (s.can_fast_forward == true or s.room_ended == true)
    common.set_btn_vis(front, "BtnFastForward", show_ff)
    if show_ff then
        local ff_lbl = common.opt_child(front, "BtnFastForwardLabel")
        if ff_lbl then
            ff_lbl.text = s.can_fast_forward and "快进查看房间最终排行" or "查看房间最终排行"
        end
        common.set_btn_pos(front, "BtnFastForward", 0, -144)
        common.set_btn_size(front, "BtnFastForward", 268, 44)
        style_btn_face(front, "BtnFastForward", C_SEC_CREAM, C_ORANGE_INK)
    end

    local btn_y = show_ended and -220 or -168
    local btn_h = show_ended and 58 or 54
    if hide_dup_lobby then
        common.set_btn_pos(front, "BtnReplay", -136, btn_y)
        common.set_btn_size(front, "BtnReplay", 180, btn_h)
        common.set_btn_pos(front, "BtnNextRound", can_replay and 136 or 0, btn_y)
        common.set_btn_size(front, "BtnNextRound", 220, btn_h)
    elseif show_ended then
        common.set_btn_pos(front, "BtnReplay", -244, btn_y)
        common.set_btn_size(front, "BtnReplay", 166, 56)
        common.set_btn_pos(front, "BtnNextRound", 0, btn_y)
        common.set_btn_size(front, "BtnNextRound", 282, 58)
        common.set_btn_pos(front, "BtnToLobby", 244, btn_y)
        common.set_btn_size(front, "BtnToLobby", 166, 56)
    else
        common.set_btn_pos(front, "BtnReplay", -186, btn_y)
        common.set_btn_size(front, "BtnReplay", 126, btn_h)
        common.set_btn_pos(front, "BtnNextRound", can_replay and 6 or -66, btn_y)
        common.set_btn_size(front, "BtnNextRound", 218, btn_h)
        common.set_btn_pos(front, "BtnToLobby", 189, btn_y)
        common.set_btn_size(front, "BtnToLobby", 116, btn_h)
    end

    -- Showcase + 5-slot real business lineup snapshot (Finale preserves empty slots + Lv/XP/Atk/Hp/Perk!)
    local bases = common.opt_child(stage, "UnitBases")
    local team_front = common.opt_child(stage, "TeamFront")
    if bases then
        common.set_vis(bases, true)
        hide_all_unit_bases(bases)
    end
    if showcase then
        showcase.imageColor = show_victory and C_SHOWCASE_CHAMPION
            or (is_win and C_SHOWCASE_WIN or (is_loss and C_SHOWCASE_LOSS or C_SHOWCASE_DRAW))
        showcase:SetAnchoredPosition(0, show_ended and 16 or -56)
        if showcase.SetSizeDelta then showcase:SetSizeDelta(show_ended and 756 or 480, show_ended and 152 or 96) end
        common.set_img_vis(showcase, show_ended or not is_bye)
    end

    if pool.begin_frame then pool.begin_frame("settlement") else pool.clear_all() end
    local lineup = s.lineup_snapshot
    if show_ended and lineup then
        if team_front then common.set_vis(team_front, true) end
        for slot = 1, 5 do
            local u = lineup[slot]
            local sx = common.COORDS.settlement_x[6 - slot]
            local pad = bases and common.opt_child(bases, "TeamPad" .. slot)
            if pad then
                if pad.SetImage and Enum and Enum.ImageSource then
                    pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
                end
                pad.imageColor = (u and not u.empty) and C_SHADOW_MEADOW or C_ROW_OUT
                pad:SetAnchoredPosition(sx, -18)
                if pad.SetSizeDelta then pad:SetSizeDelta(96, 28) end
                common.set_img_vis(pad, true)
            end
            render_finale_slot(team_front, slot, sx, 16, u)
            if u and not u.empty then
                pool.place("win_" .. slot, u.art_id or u.id, u.art_kind or "pet", sx, 18, {scale = 1.85, mirrored = false})
            end
        end
    else
        if team_front then common.set_vis(team_front, false) end
        if not is_bye then
            local team = (s.surviving_team and #s.surviving_team > 0) and s.surviving_team
                or (vm.shop and vm.shop.team) or {}
            local n = math.min(5, #team)
            local py = show_ended and common.COORDS.settlement_y or -56
            local sc = show_ended and 2.0 or 1.35
            for i = 1, n do
                local u = team[i]
                if u and not u.empty then
                    local slot_x = (i - (n + 1) / 2) * (show_ended and 124 or 86)
                    pool.place("win_" .. i, u.art_id or u.id, u.art_kind or "pet", slot_x, py, {scale = sc, mirrored = false})
                end
            end
        end
    end
    if pool.end_frame then pool.end_frame() end
end

local TAB_META = {
    {name = "TabAll", cat = "all", label = "全部"},
    {name = "TabPets", cat = "pets", label = "宠物"},
    {name = "TabRare", cat = "rare", label = "树懒"},
    {name = "TabTokens", cat = "tokens", label = "召唤"},
    {name = "TabFoods", cat = "foods", label = "食物"},
    {name = "TabPerks", cat = "perks", label = "装备"},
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

local function row_tier_label(items, s_idx, e_idx)
    local lo, hi, has_zero = nil, nil, false
    for i = s_idx, e_idx do
        local it = items[i]
        if it then
            local tv = tonumber(it.tier) or 0
            if tv == 0 then
                has_zero = true
            else
                if not lo or tv < lo then lo = tv end
                if not hi or tv > hi then hi = tv end
            end
        end
    end
    if not lo and not has_zero then return nil end
    if not lo then return "非阶位" end
    if has_zero then return string.format("★%d / 非阶", lo) end
    return lo == hi and string.format("★%d 阶", lo) or string.format("★%d ~ ★%d", lo, hi)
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
        common.set_vis(bases, false)
        hide_all_unit_bases(bases)
    end

    local c = ped.counts or {}
    local badge = ped_child(front, "CodexTabs", "CountBadge")
    if badge then
        local t_tag = ped.tier == nil and "" or (ped.tier == 0 and " · 非阶位" or string.format(" · ★%d", ped.tier))
        badge.text = string.format("5 类 · %d 项（当前 %d 项%s）", c.all or 106, ped.total or 0, t_tag)
    end
    for _, t in ipairs(TAB_META) do
        local lbl = ped_child(front, "CodexTabs", t.name .. "Label")
        if lbl then
            local active = ped.category == t.cat
            lbl.text = string.format("%s %d", t.label, c[t.cat] or 0)
            pcall(function()
                lbl.bgColor = active and C_ORANGE_BTN or C_SEC_CREAM
                lbl.fontColor = active and C_ORANGE_INK or C_TEXT_INK
            end)
        end
    end

    -- 7 Tier-Die rail buttons (★1..★6 + 非阶 for tier=0 equipment perks)
    for t = 0, 6 do
        local lbl = ped_child(front, "CodexTabs", "TierDie" .. t .. "Label")
        if lbl then
            local active = ped.tier == t
            lbl.text = t == 0 and "非阶" or ("★" .. tostring(t))
            pcall(function()
                lbl.bgColor = active and C_ORANGE_BTN or C_SEC_CREAM
                lbl.fontColor = active and C_ORANGE_INK or C_TEXT_INK
            end)
        end
    end

    local prev_lbl = ped_child(front, "CodexGrid", "BtnPrevPageLabel")
    local next_lbl = ped_child(front, "CodexGrid", "BtnNextPageLabel")
    if prev_lbl then
        pcall(function()
            prev_lbl.bgColor = ped.has_prev and C_SEC_CREAM or C_BTN_DISABLED
            prev_lbl.fontColor = ped.has_prev and C_ORANGE_INK or C_BTN_DISABLED_INK
        end)
    end
    if next_lbl then
        pcall(function()
            next_lbl.bgColor = ped.has_next and C_SEC_CREAM or C_BTN_DISABLED
            next_lbl.fontColor = ped.has_next and C_ORANGE_INK or C_BTN_DISABLED_INK
        end)
    end

    if pool.begin_frame then pool.begin_frame("petpedia") else pool.clear_all() end
    local items = ped.items or {}
    local sel = ped.selected or items[1]

    -- Place right detail portrait first so it always holds a 44L slot alongside up to 10 compact grid tiles (1 + 10 = 11 <= 11x44L).
    if sel then
        pool.place("codex_preview", sel.art_id or sel.id, sel.art_kind,
            common.COORDS.codex_preview_x, common.COORDS.codex_preview_y, {scale = 2.35, mirrored = false})
    end

    local compact_10 = common.opt_child(base, "Card10") ~= nil
    local max_cards = compact_10 and 10 or 6
    for r = 1, 2 do
        local rtxt = row_tier_label(items, (r - 1) * 5 + 1, r * 5)
        local rbg = common.opt_child(base, "RowDieBg" .. r)
        local rh = ped_child(front, "CodexGrid", "RowHead" .. r)
        common.set_img_vis(rbg, compact_10 and rtxt ~= nil)
        common.set_img_vis(rh, compact_10 and rtxt ~= nil)
        if rh and rtxt then rh.text = rtxt end
    end

    local any_card_stats = false
    if offer_front then
        common.set_vis(common.opt_child(offer_front, "Food1"), false)
        common.set_vis(common.opt_child(offer_front, "Food2"), false)
    end
    for i = 1, max_cards do
        local it = items[i]
        local card = common.opt_child(base, "Card" .. i)
        local lbl = ped_child(front, "CodexGrid", "CardLabel" .. i)
        local hit_area = ped_child(front, "CodexGrid", "CardHit" .. i)
        local on = it ~= nil
        common.set_img_vis(card, on); common.set_img_vis(lbl, on)
        if hit_area then hit_area:SetActive(on) end
        local stat_slot = (not compact_10 and i <= 6 and offer_front)
            and common.opt_child(offer_front, i <= 5 and ("Offer" .. i) or "Reward1") or nil
        if on then
            local is_sel = sel and sel.id == it.id and (sel.art_kind == nil or sel.art_kind == it.art_kind)
            if card then card.imageColor = is_sel and C_CARD_SEL or C_CARD_IDLE end
            if lbl then lbl.text = it.name or it.id end
            local cx, cy = common.COORDS.codex_grid_x[i], common.COORDS.codex_grid_y[i]
            if stat_slot and has_base_unit_stats(it) then
                any_card_stats = true
                place_codex_badges(stat_slot, cx, cy, CODEX_CARD_HIDE, -34, -44, 28, 34, -44, 26, 24, it.attack, it.health)
            elseif stat_slot then
                common.set_vis(stat_slot, false)
            end
            pool.place("codex_" .. i, it.art_id or it.id, it.art_kind,
                cx, cy + 12, {scale = compact_10 and 1.48 or 1.65, mirrored = false})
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
    {"ToggleSound", "ToggleShake"},
    {"ToggleSpeed", "ToggleTips"},
    {"ToggleFlash", "ToggleExtra"},
}
local SETTINGS_MORE_KEYS = {"ToggleSound", "ToggleShake", "ToggleFlash", "ToggleTips"}
local SETTINGS_SPEED_KEYS = {"ToggleSound", "ToggleShake", "ToggleSpeed"}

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

local function style_modal_box(ov, w, h, header_h)
    local paper = common.opt_child(ov, "ModalPaper")
    if paper then
        paper:SetAnchoredPosition(0, 0)
        if paper.SetSizeDelta then paper:SetSizeDelta(w, h) end
        common.set_img_vis(paper, true)
    end
    local hh = header_h or 62
    local hy = math.floor(h / 2 - hh / 2)
    local hbg = common.opt_child(ov, "ModalHeaderBg")
    if hbg then
        hbg:SetAnchoredPosition(0, hy)
        if hbg.SetSizeDelta then hbg:SetSizeDelta(w, hh) end
        common.set_img_vis(hbg, true)
    end
    local title = common.opt_child(ov, "ModalTitle")
    if title then
        title:SetAnchoredPosition(0, hy)
        if title.SetSizeDelta then title:SetSizeDelta(math.max(240, w - 60), 44) end
    end
end

local function size_button(parent, key, w, h)
    local lbl = common.opt_child(parent, key .. "Label")
    local hit_n = common.opt_child(parent, key .. "Hit")
    if lbl and lbl.SetSizeDelta then lbl:SetSizeDelta(w, h) end
    if hit_n and hit_n.SetSizeDelta then hit_n:SetSizeDelta(w, h) end
end

local function reset_overlay_geometry(ov)
    style_modal_box(ov, 640, 420, 62)
    common.set_vis(common.opt_child(ov, "NamePreviewBg"), false)
    common.set_vis(common.opt_child(ov, "NamePreviewText"), false)
    common.set_btn_vis(ov, "BtnCycleCombo", false)
    size_button(ov, "BtnClose", 186, 48)
    size_button(ov, "BtnConfirm", 186, 48)
    common.set_btn_pos(ov, "BtnClose", 0, -164)
    common.set_btn_pos(ov, "BtnConfirm", 118, -164)
    local sb = common.opt_child(ov, "SettingsBody")
    if sb then
        sb:SetAnchoredPosition(0, 10)
        for _, key in ipairs({"ToggleSound", "ToggleShake", "ToggleFlash", "ToggleSpeed", "ToggleTips", "ToggleExtra"}) do
            common.set_btn_vis(sb, key, false)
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

local function style_word_slot(ov, plate_idx, x, y, sb, key, text, selected, is_suffix)
    local lbl = common.opt_child(sb, key .. "Label")
    if not lbl then return end
    lbl.text = text
    local bg = selected and (is_suffix and C_BTN_PRIMARY or C_ORANGE_BTN) or C_CARD_IDLE
    local ink = selected and (is_suffix and C_TEXT_CREAM or C_ORANGE_INK) or C_TEXT_INK
    place_overlay_plate(ov, plate_idx, x, y, 204, 46, common.ICON_ID.white_plate, lbl, bg, ink, bg)
end

local function render_team_name(ov, picker, busy)
    reset_overlay_geometry(ov)
    hide_overlay_plates(ov)
    style_modal_box(ov, 500, 430, 62)

    local sb = ov:GetChild("SettingsBody")
    common.set_vis(sb, true)
    common.set_vis(ov:GetChild("GuideBody"), false)

    -- Header title + "换个组合" combo cycler (cycles 9 current combos without redrawing words or mutating RNG)
    local title = ov:GetChild("ModalTitle")
    title:SetAnchoredPosition(-58, 182)
    title.text = "为你的战队命名"

    local can_edit = (not busy) and (picker.submission == nil)
    common.set_btn_vis(ov, "BtnCycleCombo", true)
    common.set_btn_pos(ov, "BtnCycleCombo", 176, 182)
    size_button(ov, "BtnCycleCombo", 118, 36)
    local cyc_lbl = common.opt_child(ov, "BtnCycleComboLabel")
    if cyc_lbl then
        cyc_lbl.text = "换个组合"
        pcall(function()
            cyc_lbl.bgColor = can_edit and C_SEC_CREAM or C_BTN_DISABLED
            cyc_lbl.fontColor = can_edit and C_ORANGE_INK or C_BTN_DISABLED_INK
        end)
    end
    local cyc_hit = common.opt_child(ov, "BtnCycleComboHit")
    if cyc_hit then cyc_hit:SetActive(can_edit) end

    -- Live composed team name preview banner
    local pbg = common.opt_child(ov, "NamePreviewBg")
    local ptxt = common.opt_child(ov, "NamePreviewText")
    if pbg then
        pbg:SetAnchoredPosition(0, 116)
        if pbg.SetSizeDelta then pbg:SetSizeDelta(444, 48) end
        common.set_vis(pbg, true)
    end
    if ptxt then
        ptxt:SetAnchoredPosition(0, 116)
        if ptxt.SetSizeDelta then ptxt:SetSizeDelta(432, 46) end
        ptxt.text = picker.preview or (picker.timed and "请选择前缀与后缀（超时沿用席位名）" or "请选择前缀与后缀")
        pcall(function() ptxt.fontColor = picker.preview and C_TEXT_CREAM or C_TEXT_MUTED end)
        common.set_vis(ptxt, true)
    end

    -- Dedicated 2x3 word grid in SettingsBody (anchored at (0, 10) -> Stage2 Y = +46, -12, -70; ZERO BtnClose/BtnConfirm overload!)
    local p_idx = 1
    for row = 1, 3 do
        local buttons = NAME_WORDS[row]
        local ly = 36 - (row - 1) * 58
        local prefix, suffix = picker.prefixes[row], picker.suffixes[row]
        common.set_btn_vis(sb, buttons[1], true)
        common.set_btn_vis(sb, buttons[2], true)
        size_button(sb, buttons[1], 204, 46)
        size_button(sb, buttons[2], 204, 46)
        common.set_btn_pos(sb, buttons[1], -112, ly)
        common.set_btn_pos(sb, buttons[2], 112, ly)
        style_word_slot(ov, p_idx, -112, ly + 10, sb, buttons[1], prefix.text, picker.prefixId == prefix.id, false)
        p_idx = p_idx + 1
        style_word_slot(ov, p_idx, 112, ly + 10, sb, buttons[2], suffix.text, picker.suffixId == suffix.id, true)
        p_idx = p_idx + 1
    end

    -- Footer: BtnClose ("再想想") + NameCommit ("确认出战"); BtnConfirm stays hidden!
    common.set_btn_vis(ov, "BtnConfirm", false)
    common.set_btn_vis(ov, "BtnClose", true)
    size_button(ov, "BtnClose", 180, 52)
    common.set_btn_pos(ov, "BtnClose", -118, -160)
    local close_lbl = ov:GetChild("BtnCloseLabel")
    close_lbl.text = "再想想"
    pcall(function()
        close_lbl.bgColor = can_edit and C_SEC_CREAM or C_BTN_DISABLED
        close_lbl.fontColor = can_edit and C_ORANGE_INK or C_BTN_DISABLED_INK
    end)
    local close_hit = common.opt_child(ov, "BtnCloseHit")
    if close_hit then close_hit:SetActive(can_edit) end

    local commit = ov:GetChild("NameCommitLabel")
    local available = picker.preview ~= nil and not busy
    size_button(ov, "NameCommit", 224, 52)
    common.set_btn_pos(ov, "NameCommit", 86, -160)
    commit.text = busy and "等待就绪确认…" or ((picker.retry or picker.submission) and "重试出战" or "确认出战")
    place_overlay_plate(ov, 7, 86, -160, 224, 52, common.ICON_ID.white_plate, commit,
        available and C_ORANGE_BTN or C_BTN_DISABLED,
        available and C_ORANGE_INK or C_BTN_DISABLED_INK,
        available and C_ORANGE_BTN or C_BTN_DISABLED)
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
        sync_backdrop(stage, ov, vm, true, true)
        if vm.screen ~= "battle" then common.set_battle_front_mode(stage, "off") end
        render_standings_table(stage, nil, {visible = false})
        render_team_name(ov, picker, vm.team_name_busy)
        return nil, picker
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
        common.set_btn_pos(ov, "BtnClose", -118, -164); common.set_btn_pos(ov, "BtnConfirm", 118, -164)
        place_overlay_plate(ov, 1, -118, -164, 186, 48, common.ICON_ID.white_plate, close_lbl, C_SEC_CREAM, C_ORANGE_INK, C_SEC_CREAM)
        place_overlay_plate(ov, 2, 118, -164, 186, 48, common.ICON_ID.white_plate, confirm_lbl, C_BTN_DANGER, C_TEXT_CREAM, C_BTN_DANGER)
        ov:GetChild("ModalTitle").text = "放弃本局"
        gb.text = abandon.target and "放弃当前进度并开始新的一局？" or "确认放弃后，就不能继续当前对局。"
        close_lbl.text = "保留本局"
        if confirm_lbl then confirm_lbl.text = "确认放弃" end
        return "abandon", abandon
    elseif show_confirm then
        local ended_settle = vm.screen == "settlement" and vm.settlement and vm.settlement.ended == true
        common.set_btn_pos(ov, "BtnClose", -118, -164); common.set_btn_pos(ov, "BtnConfirm", 118, -164)
        place_overlay_plate(ov, 1, -118, -164, 186, 48, common.ICON_ID.white_plate, close_lbl, C_SEC_CREAM, C_ORANGE_INK, C_SEC_CREAM)
        place_overlay_plate(ov, 2, 118, -164, 186, 48, common.ICON_ID.white_plate, confirm_lbl, C_BTN_DANGER, C_TEXT_CREAM, C_BTN_DANGER)
        ov:GetChild("ModalTitle").text = "返回大厅"
        gb.text = ended_settle and CONFIRM_LOBBY_ENDED_TEXT or CONFIRM_LOBBY_TEXT
        close_lbl.text = ended_settle and "留在结算" or "继续游玩"
        if confirm_lbl then confirm_lbl.text = "返回大厅" end
        return "lobby"
    elseif show_solo_exit then
        common.set_btn_pos(ov, "BtnClose", -118, -164); common.set_btn_pos(ov, "BtnConfirm", 118, -164)
        place_overlay_plate(ov, 1, -118, -164, 186, 48, common.ICON_ID.white_plate, close_lbl, C_SEC_CREAM, C_ORANGE_INK, C_SEC_CREAM)
        place_overlay_plate(ov, 2, 118, -164, 186, 48, common.ICON_ID.white_plate, confirm_lbl, C_BTN_DANGER, C_TEXT_CREAM, C_BTN_DANGER)
        local eq = vm.exit_qualification
        ov:GetChild("ModalTitle").text = (eq and eq.early_exit) and "提前退出提示" or "退出游戏"
        gb.text = (eq and eq.warning_text) or EXIT_SOLO_TEXT
        close_lbl.text = "留在这里"
        if confirm_lbl then confirm_lbl.text = "确认退出" end
        return "exit"
    else
        if show_settings then
            local cfg = vm.settings or {}
            local sp = cfg.default_speed or 1
            if vm.settings_more == true then
                -- Secondary "更多设置" layer: Audio 3-state, Shake, Reduced Flash, Beginner Tips + Back
                style_modal_box(ov, 500, 444, 62)
                ov:GetChild("ModalTitle").text, close_lbl.text = "更多设置", "返回"
                local am = cfg.audio_mode or (cfg.sound_enabled == false and "mute" or (cfg.bgm_enabled == false and "sfx" or "all"))
                local texts = {
                    AUDIO_MODE_LABELS[am] or AUDIO_MODE_LABELS.all,
                    "战斗震屏：" .. (cfg.screen_shake and "开启" or "关闭"),
                    "护眼弱闪：" .. (cfg.reduce_flash and "开启" or "关闭"),
                    "新手引导：" .. (cfg.beginner_tips and "开启" or "关闭"),
                }
                for i, key in ipairs(SETTINGS_MORE_KEYS) do
                    local ly = 114 - (i - 1) * 52
                    common.set_btn_vis(sb, key, true)
                    size_button(sb, key, 430, 42)
                    common.set_btn_pos(sb, key, 0, ly)
                    local lbl = common.opt_child(sb, key .. "Label")
                    if lbl then lbl.text = texts[i] end
                    place_overlay_plate(ov, i, 0, ly + 10, 430, 44, common.ICON_ID.white_plate, lbl, C_CARD_IDLE, C_TEXT_INK, C_CARD_IDLE)
                end
                common.set_btn_vis(sb, "ToggleExtra", true)
                size_button(sb, "ToggleExtra", 240, 42)
                common.set_btn_pos(sb, "ToggleExtra", 0, -98)
                local ex_lbl = common.opt_child(sb, "ToggleExtraLabel")
                if ex_lbl then ex_lbl.text = "◂ 返回基础设置" end
                place_overlay_plate(ov, 5, 0, -88, 240, 42, common.ICON_ID.white_plate, ex_lbl, C_SEC_CREAM, C_ORANGE_INK, C_SEC_CREAM)

                common.set_btn_pos(ov, "BtnClose", 0, -172)
                place_overlay_plate(ov, 6, 0, -172, 186, 48, common.ICON_ID.white_plate, close_lbl, C_ORANGE_BTN, C_ORANGE_INK, C_ORANGE_BTN)
            else
                -- Primary Settings layer (settings.png): Default Battle Speed (1x/2x/3x) + "更多设置" + Close
                style_modal_box(ov, 440, 270, 58)
                ov:GetChild("ModalTitle").text, close_lbl.text = "设置", "返回"
                local ptxt = common.opt_child(ov, "NamePreviewText")
                if ptxt then
                    ptxt:SetAnchoredPosition(0, 54)
                    if ptxt.SetSizeDelta then ptxt:SetSizeDelta(360, 32) end
                    ptxt.text = "默认战斗倍速"
                    pcall(function() ptxt.fontColor = C_TEXT_MUTED end)
                    common.set_vis(ptxt, true)
                end
                local sp_xs = {-108, 0, 108}
                for i, key in ipairs(SETTINGS_SPEED_KEYS) do
                    common.set_btn_vis(sb, key, true)
                    size_button(sb, key, 92, 46)
                    common.set_btn_pos(sb, key, sp_xs[i], 4)
                    local lbl = common.opt_child(sb, key .. "Label")
                    if lbl then lbl.text = tostring(i) .. "x" end
                    local act = sp == i
                    local bg = act and C_ORANGE_BTN or C_SEC_CREAM
                    local ink = act and C_ORANGE_INK or C_TEXT_INK
                    place_overlay_plate(ov, i, sp_xs[i], 14, 92, 46, common.ICON_ID.white_plate, lbl, bg, ink, bg)
                end
                common.set_btn_vis(sb, "ToggleExtra", true)
                size_button(sb, "ToggleExtra", 220, 42)
                common.set_btn_pos(sb, "ToggleExtra", 0, -48)
                local ex_lbl = common.opt_child(sb, "ToggleExtraLabel")
                if ex_lbl then ex_lbl.text = "更多设置 ▸" end
                place_overlay_plate(ov, 4, 0, -38, 220, 42, common.ICON_ID.white_plate, ex_lbl, C_SEC_CREAM, C_ORANGE_INK, C_SEC_CREAM)

                size_button(ov, "BtnClose", 220, 48)
                common.set_btn_pos(ov, "BtnClose", 0, -96)
                place_overlay_plate(ov, 5, 0, -96, 220, 48, common.ICON_ID.white_plate, close_lbl, C_ORANGE_BTN, C_ORANGE_INK, C_ORANGE_BTN)
            end
        elseif show_exit then
            place_overlay_plate(ov, 1, 0, -164, 186, 48, common.ICON_ID.white_plate, close_lbl, C_ORANGE_BTN, C_ORANGE_INK, C_ORANGE_BTN)
            ov:GetChild("ModalTitle").text, gb.text, close_lbl.text = "退出游戏", EXIT_MULTI_TEXT, "知道了"
        elseif show_standings then
            style_modal_box(ov, 620, 580, 64)
            local rows = vm.standings or {}
            local alive = 0
            for i = 1, #rows do if rows[i].active or (rows[i].lives or 0) > 0 then alive = alive + 1 end end
            ov:GetChild("ModalTitle").text = #rows > 2
                and string.format("八席房实时排行 · 存活 %d/%d", alive, #rows)
                or "本局实时榜单"
            close_lbl.text = "返回"
            common.set_btn_pos(ov, "BtnClose", 0, -244)
            place_overlay_plate(ov, 1, 0, -244, 186, 48, common.ICON_ID.white_plate, close_lbl, C_ORANGE_BTN, C_ORANGE_INK, C_ORANGE_BTN)
            local hud = vm.hud or {}
            render_standings_table(stage, rows, {
                visible = true,
                y = 0,
                wins_unknown = hud.wins_unknown == true or (hud.authority == "server" and hud.mode == "friend_duel"),
                empty_text = "当前为单人竞技场模式",
            })
        elseif show_guide then
            place_overlay_plate(ov, 1, 0, -164, 186, 48, common.ICON_ID.white_plate, close_lbl, C_ORANGE_BTN, C_ORANGE_INK, C_ORANGE_BTN)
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
        {"All", "all"}, {"Pets", "pets"}, {"Rare", "rare"},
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

    -- Overlays (Scrim, Confirm/Close DOWN guards, NameCommit, CycleCombo, 6 Word/Settings slots)
    bind_ev(common.find_overlay_child(stage, "Overlays/ScrimHit"), CLICK, hooks.on_scrim_click)
    bind_ev(common.find_overlay_child(stage, "Overlays/BtnConfirmHit"), DOWN, hooks.on_confirm_down)
    bind_ev(common.find_overlay_child(stage, "Overlays/BtnCloseHit"), DOWN, hooks.on_close_down)
    on_node_click(common.find_overlay_child(stage, "Overlays/NameCommitHit"), "Overlays/NameCommitHit", nil, hooks.on_name_commit)
    on_node_click(common.find_overlay_child(stage, "Overlays/BtnCycleComboHit"), "Overlays/BtnCycleComboHit", nil, hooks.on_name_cycle)
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleSoundHit"), "Overlays/SettingsBody/ToggleSoundHit", hooks.on_toggle_sound, hooks.on_name_word("prefix", 1))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleShakeHit"), "Overlays/SettingsBody/ToggleShakeHit", hooks.on_toggle_shake, hooks.on_name_word("suffix", 1))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleFlashHit"), "Overlays/SettingsBody/ToggleFlashHit", hooks.on_toggle_flash, hooks.on_name_word("prefix", 3))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleSpeedHit"), "Overlays/SettingsBody/ToggleSpeedHit", hooks.on_toggle_speed, hooks.on_name_word("prefix", 2))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleTipsHit"), "Overlays/SettingsBody/ToggleTipsHit", hooks.on_toggle_tips, hooks.on_name_word("suffix", 2))
    on_node_click(common.find_overlay_child(stage, "Overlays/SettingsBody/ToggleExtraHit"), "Overlays/SettingsBody/ToggleExtraHit", hooks.on_toggle_extra, hooks.on_name_word("suffix", 3))

    return s2
end

return M
