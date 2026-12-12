-- Lobby, Settlement, Petpedia Codex, and Settings/Standings/Guide/Exit/Confirm Overlay renderers.
-- Harmonized to Candidate A (Soft Storybook Pasture 60-30-10) tokens from turtle_ui_common.THEME.
local common = require("turtle_ui_common")
local formation = require("turtle_ui_formation")
local results = require("turtle_ui_results")
local markers = require("turtle_ui_markers")
local petpedia = require("turtle_petpedia")
local team_name = require("turtle_team_name")
-- BEGIN SOLO SINGLE ROOT
local tooltip_layout = require("turtle_ui_shop_tooltip")
-- END SOLO SINGLE ROOT

local M = {}
local T = common.THEME
local opt, vis, ivis = common.opt_child, common.set_vis, common.set_img_vis

local LOBBY_MASCOTS = {"giraffe", "whale", "cricket", "parrot", "penguin", "hippo"}
local LOBBY_PADS = {"TeamPad1", "TeamPad2", "TeamPad3", "TeamPad4", "TeamPad5", "RewardFrame"}
local C_TEXT_CREAM = common.hex(T.cream)
local C_TEXT_INK = common.hex(T.ink)
local C_TEXT_MUTED = common.hex(T.ink_muted)
local C_CARD_SEL = common.hex(T.slot_selected)
local C_CARD_IDLE = common.hex(T.parchment_warm)
local C_PLATE_NATIVE = common.hex("#FFFFFF")
local C_CLEAR = common.rgba(0, 0, 0, 0)
local C_BTN_HONEY = common.hex(T.cta_honey)
local C_BTN_DANGER, C_RESULT_LOSS = common.hex(T.cta_danger_lip), common.hex(T.cta_danger)
local C_BTN_DISABLED = common.hex(T.cta_disabled)
local C_BTN_DISABLED_INK = common.hex(T.cta_disabled_ink)
local C_BTN_CHAMPION = common.hex(T.cta_champion)
local C_ORANGE_BTN = common.hex(T.orange_primary)
local C_ORANGE_INK = common.hex(T.orange_ink)
local C_PRIMARY_INK = common.hex(T.shop_action_ink)
-- BEGIN FRIEND DUEL
local C_LOBBY_BUTTON_INK = common.hex(T.lobby_button_ink)
-- END FRIEND DUEL
local C_SEC_CREAM = common.hex(T.secondary_cream)
local C_PARCHMENT = common.hex(T.parchment)
local C_SHADOW_MEADOW = common.hex(T.pad_shadow, 110)

local EXIT_SOLO_TEXT = "确定要退出《小动物自走棋》并结束当前千星关卡吗？\n\n点击「确认退出」将直接触发千星官方退出结算流程；也可随时按 ESC 键退出。"
local EXIT_MULTI_TEXT = "当前为多人房间，直接结束关卡会影响其他玩家。\n\n"
    .. "• 电脑端：按左上角 ESC 键，选择「退出奇域」\n"
    .. "• 手机或平板端：点击左上角菜单图标，选择「退出奇域」"
local CONFIRM_LOBBY_TEXT = "当前对局进度已自动保留，随时可在大厅点击本模式回到本轮。\n确定要返回大厅吗？"
local CONFIRM_LOBBY_ENDED_TEXT = "本局已结束，返回大厅后可开启新一局（返回前仍可点击「回看最后一战」）。\n确定要返回大厅吗？"
local CONFIRM_LOBBY_FINAL_REPLAY_TEXT = "本局已结束，返回大厅后可开启新一局。\n确定要返回大厅吗？"

local AUDIO_MODE_LABELS = {
    all = "音频：全开（音乐+音效）",
    sfx = "音频：仅音效（关音乐）",
    mute = "音频：静音",
}

-- BEGIN FRIEND DUEL
local function friend_mode_title(mode)
    if mode == "solo_room" then return "本地八席吃鸡" end
    if mode == "friend_duel" then return "好友 1v1" end
    return "单人竞技场"
end
-- END FRIEND DUEL

local function active_mode_title(mode)
    if mode == "solo_room" then return "本地八席吃鸡" end
    return "单人竞技场"
end

local ALL_UNIT_BASE_NAMES = {
    "TeamPad1", "TeamPad2", "TeamPad3", "TeamPad4", "TeamPad5",
    "OfferFrame1", "OfferFrame2", "OfferFrame3", "OfferFrame4", "OfferFrame5",
    "FoodFrame1", "FoodFrame2", "RewardFrame",
}

local function hide_all_unit_bases(bases)
    if not bases then return end
    for i = 1, #ALL_UNIT_BASE_NAMES do
        ivis(opt(bases, ALL_UNIT_BASE_NAMES[i]), false)
    end
end

local ROOM_CUP_PARTS = {{"BtnRoomIconBack", 4}, {"BtnRoomIconFoot", -5.5}, {"BtnRoomIcon", 4}}

local function render_lobby_mode(front, key, label, badge_x, x, y, w, h, secondary, compact, resume)
    local fill, ink = C_ORANGE_BTN, C_PRIMARY_INK
    if secondary then fill, ink = C_SEC_CREAM, C_ORANGE_INK end
    common.set_btn_rect(front, key, x, y, w, h)
    local title_ink = ink
    -- BEGIN FRIEND DUEL
    if not compact then title_ink = secondary and ink or C_LOBBY_BUTTON_INK end
    -- END FRIEND DUEL
    common.apply_btn_style(front, key, fill, title_ink)
    local text = front:GetChild(key .. "Label")
    text:SetAnchoredPosition(x - (not compact and secondary and 18 or 76), y + 1)
    if compact or not secondary then text:SetSizeDelta(156, 40) end
    if compact then text.enableOutline = false end
    common.set_ui_text(text, label, "button")
    local icon, badge = opt(front, key .. "Icon"), opt(front, key .. "Badge")
    local icon_x = x + w / 2 - 42
    if key == "BtnRoom" then
        local icons = opt(front, "LobbyIcons")
        if icons then
            for _, part in ipairs(ROOM_CUP_PARTS) do
                local node = icons:GetChild(part[1])
                node:SetAnchoredPosition(icon_x, y + part[2])
                node.imageColor = ink
            end
        end
    elseif icon then
        icon:SetAnchoredPosition(icon_x, y)
        icon.imageColor = ink
    end
    if badge then
        badge:SetAnchoredPosition(x + badge_x, y)
        -- BEGIN SOLO SINGLE ROOT
        if compact then
            badge.text = resume and "继续" or (key == "BtnArena" and "10胜" or "1+7 AI")
            badge.bgColor = common.hex(resume and "#115650" or "#8E3B09")
        end
        -- END SOLO SINGLE ROOT
        ivis(badge, compact or not secondary)
    end
end

local function lobby_tip(lb, fallback)
    if lb.friend_duel or not lb.active_round or not lb.active_mode then return fallback end
    return string.format("点击%s继续第 %d 轮", active_mode_title(lb.active_mode), lb.active_round)
end

function M.render_lobby(stage, pool, vm, clock, online_lb, unavailable_message)
    local base, front = opt(stage, "LobbyBase"), stage:GetChild("LobbyFront")
    if base then vis(base, true) end
    vis(front, true)

    local lb = vm.lobby or {}
    local has_friend = lb.friend_duel == true
    local ol = has_friend and online_lb and online_lb.connected and online_lb or nil

    common.set_ui_text(opt(front, "TitleText"), "小动物自走棋", "title")
    common.set_ui_text(opt(front, "BtnCodexLabel"), "图鉴", "button")
    common.set_ui_text(opt(front, "BtnSettingsLabel"), "设置", "button")
    common.set_ui_text(opt(front, "BtnGuideLabel"), "玩法指引", "button")
    common.set_ui_text(opt(front, "BtnExitLabel"), "退出游戏", "button")
    -- BEGIN SOLO SINGLE ROOT
    if not has_friend then
        for _, key in ipairs({"BtnCodex", "BtnSettings"}) do
            common.apply_btn_style(front, key, C_BTN_HONEY, C_PRIMARY_INK)
        end
    end
    -- END SOLO SINGLE ROOT

    if has_friend then
        local duel_lbl = opt(front, "BtnDuelLabel")
        common.set_btn_rect(front, "BtnDuel", -248, -186, 128, 48)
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

    -- BEGIN FRIEND DUEL
    if has_friend then
        local cancel_start = ol and not ol.cancel_pending and (
            (ol.friend_ready and not ol.pending)
            or (not lb.can_continue and (ol.can_cancel_start == true
                or (ol.can_cancel_start == nil and ((ol.starting and ol.participant == 1) or ol.start_pending)))))
        local show_cont = lb.can_continue == true or cancel_start or (ol and ol.can_resume == true)
        local show_leave = lb.can_continue == true or (ol and ol.phase == 2 and ol.participant == 1)
        local show_abandon = show_leave and not (ol and (ol.pending or ol.ending))
        local cont_x = show_abandon and -74 or 0
        local shared_shine = opt(front, "BtnArenaShine")
        local borrow_shine = show_cont and not cancel_start
        common.set_overlay_button_plates("BtnContinue", borrow_shine and shared_shine and {shared_shine} or nil)
        common.set_btn_vis(front, "BtnContinue", show_cont)
        common.set_btn_vis(front, "BtnAbandon", show_abandon)
        if show_cont then
            common.set_btn_rect(front, "BtnContinue", cont_x, -34, 340, 62)
            local label = front:GetChild("BtnContinueLabel")
            if cancel_start then
                common.apply_btn_style(front, "BtnContinue", C_BTN_DANGER, C_TEXT_CREAM)
                common.set_ui_text(label, ol.friend_ready and "取消准备" or "取消开局", "button")
            else
                common.apply_btn_style(front, "BtnContinue", C_ORANGE_BTN, C_LOBBY_BUTTON_INK)
                local title = lb.active_mode and friend_mode_title(lb.active_mode)
                local caption = "继续对局"
                if title then
                    caption = lb.active_round and string.format("继续对局（%s 第 %d 轮）", title, lb.active_round)
                        or string.format("继续对局（%s）", title)
                end
                common.set_ui_text(label, caption, "button")
            end
            if show_abandon then
                common.set_btn_rect(front, "BtnAbandon", 182, -34, 144, 50)
                common.apply_btn_style(front, "BtnAbandon", C_BTN_DANGER, C_TEXT_CREAM)
            end
            render_lobby_mode(front, "BtnArena", "新开：单人竞技场", 24, -168, -114, 290, 50, true)
            render_lobby_mode(front, "BtnRoom", "新开：本地八席吃鸡", 43, 168, -114, 290, 50, true)
        else
            render_lobby_mode(front, "BtnArena", "单人竞技场", 24, 0, -39, 340, 60, false)
            render_lobby_mode(front, "BtnRoom", "本地八席吃鸡", 43, 0, -114, 340, 56, false)
        end
        if borrow_shine and shared_shine then
            shared_shine:SetAnchoredPosition(cont_x, -12)
            shared_shine:SetSizeDelta(306, 3)
            vis(shared_shine, true)
        end
    end
    -- END FRIEND DUEL
    -- BEGIN SOLO SINGLE ROOT
    if not has_friend then
        local active = lb.active_mode
        render_lobby_mode(front, "BtnArena", "单人竞技场", 43, 0, -39, 340, 60,
            active and active ~= "arena", true, active == "arena")
        render_lobby_mode(front, "BtnRoom", "本地八席吃鸡", 43, 0, -114, 340, 60,
            active and active ~= "solo_room", true, active == "solo_room")
        vis(opt(front, "BtnArenaHit"), lb.modes_ready ~= false)
        vis(opt(front, "BtnRoomHit"), lb.modes_ready ~= false)
    end
    -- END SOLO SINGLE ROOT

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
    front:GetChild("LobbyTip").text = lobby_tip(lb, tip_text)

    -- The lobby uses shop pads and portraits while neither shop shelf nor team is rendered.
    local bases = opt(stage, "UnitBases")
    if bases then
        vis(bases, true)
        hide_all_unit_bases(bases)
        for i = 1, #LOBBY_MASCOTS do
            local pad = opt(bases, LOBBY_PADS[i])
            if pad then
                if pad.SetImage and Enum and Enum.ImageSource then
                    pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
                end
                pad:SetAnchoredPosition(common.COORDS.lobby_mascot_x[i], common.COORDS.lobby_mascot_y - 36)
                pad:SetSizeDelta(99, 18)
                pad.imageColor = C_SHADOW_MEADOW
                ivis(pad, true)
            end
        end
    end

    if pool.begin_frame then pool.begin_frame("lobby") else pool.clear_all() end
    local t = clock or 0
    for i = 1, #LOBBY_MASCOTS do
        local x, y, phase = common.COORDS.lobby_mascot_x[i], common.COORDS.lobby_mascot_y, t * 3.2 + i * 1.4
        pool.place("mascot_" .. i, LOBBY_MASCOTS[i], "pet", x, y, {
            scale = 2.38, mirrored = i > 3, dy = 3.2 * math.sin(phase),
            scaleX = 1 - 0.02 * math.sin(phase), scaleY = 1 + 0.025 * math.sin(phase),
        })
    end
    if pool.end_frame then pool.end_frame() end
end

function M.animate_lobby(pool, clock)
    local t = clock or 0
    for i = 1, #LOBBY_MASCOTS do
        local phase = t * 3.2 + i * 1.4
        pool.pose("mascot_" .. i, {
            dy = 3.5 * math.sin(phase), scaleX = 1 - 0.02 * math.sin(phase),
            scaleY = 1 + 0.025 * math.sin(phase), mirrored = i > 3, visible = true,
        })
    end
end

local C_ROW_SELF = common.hex(T.row_self)
local C_METRIC = common.hex(T.hud_badge_bg)
local C_ORANGE_FLAT = common.hex(T.orange_flat)
local C_SETTLE_NAVY = common.hex(T.settle_navy)
local C_SETTLE_DRAWER = common.hex(T.settle_drawer)
local C_SETTLE_HEADER = common.hex(T.settle_header)
local C_SETTLE_PILL = common.hex(T.settle_pill)
local C_SETTLE_SLOT_EMPTY = common.hex(T.settle_slot_empty)
local C_SETTLE_BTN_SEC = common.hex(T.settle_btn_sec)
local C_SETTLE_BTN_AZURE = common.hex(T.settle_btn_azure)
local C_SETTLE_SUB = common.hex(T.settle_sub_text)
local C_ROW_SELF_SAP = common.hex(T.row_self_sap)
local C_ROW_SELF_BADGE = common.hex(T.row_self_badge)
local C_ROW_ALIVE_SAP = common.hex(T.row_alive_sap)
local C_ROW_ALIVE_BADGE = common.hex(T.row_alive_badge)
local C_ROW_OUT_SAP = common.hex(T.row_out_sap)
local C_ROW_OUT_BADGE = common.hex(T.row_out_badge)
local C_ROW_OUT_INK = common.hex(T.row_out_ink)
local C_WIN_MARK_OUT_LIGHT = common.hex("#A8B8C8")
local C_SKULL_OUT = common.hex("#D0DCE6")
local C_GOLD_BADGE_TXT = common.hex("#FFD147")
local C_TIER_CAPTION = common.hex("#D6F4FF")
local C_BORDER_BLACK = common.hex("#080000")
local C_DEX_TILE = common.hex(T.dex_tile)
local C_DEX_TAB = common.hex(T.dex_tab)
local C_DEX_TAB_INK = common.hex(T.dex_tab_ink)
local C_DEX_TRIGGER_BG = common.hex(T.dex_trigger_bg)
local C_DEX_PAGE_BTN = common.hex(T.dex_page_btn)
local C_DEX_PAGE_DIS = common.hex(T.dex_page_dis)
local C_DEX_PAGE_DIS_INK = common.hex(T.dex_page_dis_ink)

local utf8_clip = common.clip_text
local function set_rect(node, x, y, w, h)
    if not node then return end
    node:SetAnchoredPosition(x, y)
    if node.SetSizeDelta then node:SetSizeDelta(w, h) end
end

-- BEGIN SOLO SINGLE ROOT
local STANDINGS_X = -385
local RESULT_X = 232
local INLINE_COLUMNS = {{-168, 39, 36}, {-79, 126, 38}, {65, 20, 20}, {135, 110, 36}, {5, 20, 20}, {32, 32, 36}}
local MODAL_COLUMNS = {{-247, 39, 38}, {-122, 190, 44}, {198, 22, 22}, {250, 74, 34}, {111, 22, 22}, {143, 40, 34}}
local RECENT_OUTCOME = {win = "胜", loss = "负", draw = "平", bye = "轮空"}
local function standings_row_layout(y, columns, ...)
    for i = 1, #columns do
        local xw = columns[i]
        set_rect(select(i, ...), xw[1], y, xw[2], xw[3])
    end
end
-- END SOLO SINGLE ROOT

M.paint_rank_cups = results.paint_rank_cups
local function render_standings_table(stage, rows, opts)
    local s2 = common.get_overlay_stage(stage)
    local tbl = opt(s2, "StandingsTable")
    if not tbl then return end
    local show = opts.visible == true
    local crown = opt(s2, "StandingsCrown")
    vis(crown, false)
    vis(tbl, show)
    if not show and not opts.populate_only then return end

    local panel = show and opt(s2, "Overlays")
    -- BEGIN SOLO SINGLE ROOT
    if opts.inline then panel = nil end
    set_rect(tbl, opts.inline and STANDINGS_X or 0, 0, opts.inline and 424 or 620, 580)
    -- END SOLO SINGLE ROOT
    local self_badge = opt(panel, "GuideBody")
    vis(self_badge, false)
    local crown_y
    for i = 1, 8 do
        local prefix = "Row" .. i
        local r = rows and rows[i]
        local name, rank = opt(tbl, prefix .. "Text"), opt(tbl, prefix .. "Rank")
        local heart, life = opt(tbl, prefix .. "Heart"), opt(tbl, prefix .. "Life")
        local win_mark, wins = opt(tbl, prefix .. "Trophy"), opt(tbl, prefix .. "Wins")
        local y = common.COORDS.standings_row_y[i]
        -- BEGIN SOLO SINGLE ROOT
        if opts.inline then y = 193 - (i - 1) * 55 end
        -- END SOLO SINGLE ROOT
        if r then
            local alive = r.active == true or (r.lives or 0) > 0
            local eliminated = r.lives ~= nil and not alive
            local first = r.rank == 1 and not r.rank_unknown
            -- BEGIN SOLO SINGLE ROOT
            if opts.local_room then
                local champion = opts.room_ended and r.place == 1
                eliminated = not r.active and not champion and r.elimination_reason ~= "round_limit"
                if opts.inline then first = champion end
            end
            -- END SOLO SINGLE ROOT
            local muted = eliminated and not r.is_self
            local badge_ink = muted and C_ROW_OUT_INK or C_PLATE_NATIVE
            local name_ink = opts.local_room and not muted and C_TEXT_INK or badge_ink
            local stat_ink = opts.inline and badge_ink or name_ink
            local row_fill = r.is_self and C_ROW_SELF_SAP or (eliminated and C_ROW_OUT_SAP or C_ROW_ALIVE_SAP)
            if first then crown_y = y end
            local plate = opt(panel, "OverlayPlate" .. i)
            if plate then
                set_rect(plate, 0, y, 574, 51)
                common.set_plate_image(plate, common.ICON_ID.rounded_plate, row_fill)
                vis(plate, true)
            end
            if name then
                set_rect(name, -122, y, 190, 44)
                common.set_ui_text(name, utf8_clip(r.name or "", 10), "title")
                -- BEGIN SOLO SINGLE ROOT
                if opts.inline then
                    local text = (r.name or ""):gsub("机器人 (#%d+)$", " %1")
                    common.set_ui_text(name, utf8_clip(text, 7), "title")
                end
                name.bgColor = opts.inline and row_fill or C_CLEAR
                -- END SOLO SINGLE ROOT
                pcall(function() name.fontColor = name_ink end)
            end
            local rank_text = not r.rank_unknown and r.rank and ("#" .. r.rank) or "—"
            -- BEGIN SOLO SINGLE ROOT
            if opts.hide_unplaced and not r.place then rank_text = "—" end
            -- END SOLO SINGLE ROOT
            if rank then
                -- Keep the real rank as text for inspection; the crown covers it in the view.
                rank.text = rank_text
                rank.bgColor = first and C_BTN_CHAMPION or (r.is_self and C_ROW_SELF_BADGE or (eliminated and C_ROW_OUT_BADGE or C_ROW_ALIVE_BADGE))
                rank.fontColor = first and rank.bgColor or badge_ink
            end
            if heart then
                if eliminated and heart.SetImage and Enum and Enum.ImageSource then
                    heart:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.skull)
                    heart.imageColor = r.is_self and C_PLATE_NATIVE or C_SKULL_OUT
                else
                    common.apply_heart_sprite(heart, true)
                end
                if Enum and Enum.ImageType then pcall(function() heart.imageType = Enum.ImageType.Basic end) end
            end
            if life then
                local label = eliminated and "已淘汰" or tostring(r.lives or "—")
                -- BEGIN SOLO SINGLE ROOT
                local recent = opts.inline and RECENT_OUTCOME[r.outcome]
                if recent then label = label .. " · " .. recent end
                life.bgColor = opts.inline and (r.is_self and C_ROW_SELF_BADGE or (eliminated and C_ROW_OUT_BADGE or C_SETTLE_PILL)) or C_CLEAR
                -- END SOLO SINGLE ROOT
                common.set_ui_text(life, label, "number")
                life.fontColor = stat_ink
            end
            if win_mark then
                if win_mark.SetImage and Enum and Enum.ImageSource then
                    win_mark:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.win_mark)
                end
                if Enum and Enum.ImageType then pcall(function() win_mark.imageType = Enum.ImageType.Basic end) end
                win_mark.imageColor = muted and C_WIN_MARK_OUT_LIGHT or C_PLATE_NATIVE
            end
            if wins then
                common.set_ui_text(wins, tostring(r.wins or "—"), "number")
                wins.fontColor = stat_ink
            end
            if r.is_self and self_badge then
                set_rect(self_badge, 42, y - 2, 53, 31)
                self_badge.bgColor, self_badge.fontColor = C_SETTLE_DRAWER, C_GOLD_BADGE_TXT
                common.set_ui_text(self_badge, " 我方", "button")
                vis(self_badge, true)
            end
        end
        set_rect(heart, 198, y, 22, 22)
        set_rect(win_mark, 111, y, 22, 22)
        -- BEGIN SOLO SINGLE ROOT
        local columns = opts.inline and INLINE_COLUMNS or MODAL_COLUMNS
        standings_row_layout(y, columns, rank, name, heart, life, win_mark, wins)
        results.rank_cup_foot(win_mark, opts, columns[5][1], y)
        -- END SOLO SINGLE ROOT
        local empty = i == 1 and not r and opts.empty_text
        if empty and name then
            set_rect(name, 0, 0, 460, 44)
            name.text, name.fontColor = empty, C_SETTLE_SUB
        end
        ivis(name, r ~= nil or empty ~= nil and empty ~= false)
        ivis(rank, r ~= nil)
        ivis(heart, r ~= nil and r.lives ~= nil)
        ivis(life, r ~= nil)
        ivis(win_mark, r ~= nil and not opts.wins_unknown and r.wins ~= nil)
        ivis(wins, r ~= nil and not opts.wins_unknown)
    end
    results.paint_rank_marker(crown, show, crown_y, opts, rows, STANDINGS_X, INLINE_COLUMNS)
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

-- Draws and byes have no survivor portraits. Spread their message and
-- counters through the space normally occupied by the winning team.
local empty_arena = {emblem = 95, caption = 30, metrics = -48}
local empty_room = {emblem = 88, caption = 5, metrics = -85}

-- BEGIN SOLO SINGLE ROOT
local function place_inline_result(base, front, s, title_y, empty, can_replay)
    set_rect(opt(base, "CardPaper"), RESULT_X, 0, 736, 580)
    local ribbon = opt(base, "HeaderRibbon")
    if ribbon then ribbon:SetAnchoredPosition(RESULT_X, title_y) end
    front:GetChild("ResultTitle"):SetAnchoredPosition(RESULT_X, title_y)
    front:GetChild("ModeBadge"):SetAnchoredPosition(RESULT_X, 169)
    local subtitle = opt(front, "SubtitleText")
    if subtitle then
        subtitle:SetAnchoredPosition(RESULT_X, empty and empty.caption or 120)
        if s.ended then
            local phase = s.room_ended and "房间已结束" or "房间仍在进行"
            common.set_ui_text(subtitle, phase .. " · " .. format_round_delta(s), "title")
        end
    end

    local actions_y = -225
    -- Centre the two remaining actions when there was no battle to replay.
    local next_x = can_replay and RESULT_X or RESULT_X - 95
    local lobby_x = RESULT_X + (can_replay and 232 or 153)
    common.set_btn_rect(front, "BtnNextRound", next_x, actions_y, 282, 58)
    common.set_btn_rect(front, "BtnFastForward", RESULT_X, -144, 268, 48)
    for _, key in ipairs({"BtnReplay", "BtnToLobby"}) do
        local x = key == "BtnReplay" and RESULT_X - 232 or lobby_x
        common.set_btn_rect(front, key, x, actions_y, 166, 56)
        local icon, label = opt(front, key .. "Icon"), opt(front, key .. "Label")
        if icon then icon:SetAnchoredPosition(x - 53, actions_y) end
        if label then label:SetAnchoredPosition(x + 11, actions_y + 1) end
    end
end
-- END SOLO SINGLE ROOT

local function render_finale_slot(team_front, slot_idx, sx, y, u, vm, pool)
    local card = team_front and opt(team_front, "Team" .. slot_idx)
    if not card then return end
    if not u or u.empty then
        vis(card, false)
        return
    end
    vis(card, true)
    card:SetAnchoredPosition(sx, y)
    local hit_n = opt(card, "Hit")
    if hit_n then hit_n:SetActive(false) end
    local lv = opt(card, "LvPill")
    if lv then
        formation.draw_level(lv, u, vm, 42, 94, 34)
    end
    local perk = opt(card, "PerkIcon")
    if perk then
        local pid = common.perk_badge(u.perk, pool)
        ivis(perk, pid ~= nil)
        if pid then
            if perk.SetImage and Enum and Enum.ImageSource then
                perk:SetImage(Enum.ImageSource.StaticReference, pid)
            end
            perk:SetAnchoredPosition(34, 50)
            if perk.SetSizeDelta then perk:SetSizeDelta(28, 28) end
            perk.imageColor = C_PLATE_NATIVE
            pcall(perk.SetLocalScale, perk, 1, 1, 1)
        end
    end
    local src = Enum and Enum.ImageSource and Enum.ImageSource.StaticReference
    local af, av = opt(card, "AtkFace"), opt(card, "AtkVal")
    if af then
        if src and af.SetImage then af:SetImage(src, common.ICON_ID.atk_fist) end
        set_rect(af, -29, -49, 40, 40)
        ivis(af, true)
    end
    if av then av:SetAnchoredPosition(-29, -48); common.set_stat_val(av, u.attack or 1); ivis(av, true) end
    local hf, hv = opt(card, "HpFace"), opt(card, "HpVal")
    if hf then
        if src and hf.SetImage then hf:SetImage(src, common.ICON_ID.heart) end
        set_rect(hf, 29, -49, 40, 38)
        ivis(hf, true)
    end
    if hv then hv:SetAnchoredPosition(29, -48); common.set_stat_val(hv, u.health or 1); ivis(hv, true) end
end

local C_WIN_PILL = common.hex("#543F1D")
local C_LOSS_PILL = common.hex("#5B2936")
local C_LOSS_VALUE = common.hex("#FFD4CD")
local function render_result_metrics(stage, front, bases, s, show_ended, inline, empty)
    -- Reuse three unoccupied shelf pads beneath the settlement values and icons.
    local met_x, met_y = show_ended and -38 or -155, show_ended and 119 or 0
    -- BEGIN SOLO SINGLE ROOT
    if inline then met_x, met_y = RESULT_X - 155, 65 end
    -- END SOLO SINGLE ROOT
    if empty then met_y = empty.metrics end
    -- A round win and a room title can belong to different seats. Highlight
    -- only the counter that actually changed in the player's HUD snapshot.
    local won = not s.bye and not s.wins_unknown and (s.wins_delta or 0) > 0
    local lost = not s.bye and s.lives ~= nil and (s.lives_delta or 0) < 0
    for i = 1, 3 do
        local plate = opt(bases, "OfferFrame" .. i)
        local tint = i == 2 and won and C_WIN_PILL or i == 3 and lost and C_LOSS_PILL or C_SETTLE_PILL
        common.set_plate_image(plate, common.ICON_ID.rounded_plate, tint)
        set_rect(plate, met_x + (i - 1) * 155, met_y, 143, 46)
        ivis(plate, true)
    end
    set_rect(opt(front, "RoundIcon"), met_x - 41, met_y, 28, 28)
    results.paint_win_count(front, met_x + 119, met_y)
    local win_val = stage:GetChild("WinVal")
    set_rect(win_val, met_x + 171, met_y, 90, 39)
    markers.restore_count(win_val, 20, "Middle", won and C_GOLD_BADGE_TXT or C_TEXT_CREAM)
    if s.mode == "solo_room" and s.place and (s.ended or s.is_final or (not s.wins_unknown and (s.wins or 0) == 0)) then
        win_val.text = string.format("第 %d 名", s.place)
    elseif s.wins_unknown then
        win_val.text = "—"
    else
        win_val.text = s.max_wins and string.format("%d/%d", s.wins or 0, s.max_wins)
            or string.format("%d 胜", s.wins or 0)
    end
    -- BEGIN SOLO SINGLE ROOT
    if inline and not s.wins_unknown then win_val.text = string.format("%d 胜", s.wins or 0) end
    -- END SOLO SINGLE ROOT
    ivis(win_val, true)

    common.set_life_heart(stage, 1, s.lives and s.lives > 0, met_x + 274, met_y, 25)
    for i = 2, common.LIFE_HEART_SLOTS do common.set_life_heart(stage, i, nil) end
    local life_count = opt(front, "LifeCount")
    set_rect(life_count, met_x + 326, met_y, 94, 38)
    if life_count then markers.restore_count(life_count, 19, "Middle", lost and C_LOSS_VALUE or C_TEXT_CREAM) end
    common.set_ui_text(life_count, s.lives ~= nil and ("生命 " .. s.lives) or "—", "number")
    ivis(life_count, true)
    local summary = stage:GetChild("Summary")
    set_rect(summary, met_x + 15, met_y, 104, 36)
    markers.restore_count(summary, 18, "Middle", C_TEXT_CREAM)
    summary.text = string.format("第 %d 轮", s.round or 1)
    ivis(summary, true)
end

function M.render_settlement(stage, pool, vm)
    local s2 = common.get_overlay_stage(stage)
    local base, front = stage:GetChild("SettlementBase"), s2:GetChild("SettlementFront")
    vis(base, true); vis(front, true)

    local s = vm.settlement
    if not s then return end
    -- BEGIN SOLO SINGLE ROOT
    local inline = s.mode == "solo_room" and s.standings ~= nil and #s.standings > 0
    local heading = opt(front, "StandingsHeading")
    if heading then pcall(function() heading.fontColor = C_TEXT_CREAM end) end
    common.set_ui_text(heading, s.room_ended and "八席最终排行" or "八席战况", "title")
    ivis(heading, inline)
    -- END SOLO SINGLE ROOT
    local show_victory = not s.historical_duel and s.victory == true
    local show_ended = not s.historical_duel and s.ended == true
    local arena_finale = show_ended and s.mode == "arena"
    local is_loss = (show_ended and not show_victory) or s.outcome == "loss"
    local is_win = (not show_victory) and (s.outcome == "win")
    -- BEGIN SOLO SINGLE ROOT
    local survived_room_limit = inline and s.room_ended and s.reason == "round_limit" and (s.lives or 0) > 0 and not show_victory
    if inline and show_ended then is_loss, is_win = not show_victory and not survived_room_limit, false end
    -- END SOLO SINGLE ROOT
    local is_bye = s.bye == true
    local empty = not show_ended and (is_bye or s.outcome == "draw")
        and (inline and empty_room or s.mode == "arena" and empty_arena)

    local favored = show_victory or is_win
    local ribbon = opt(base, "HeaderRibbon")
    local emblem = opt(base, "EmblemIcon")
    local bases, team_front = opt(stage, "UnitBases"), opt(stage, "TeamFront")
    vis(bases, true)
    hide_all_unit_bases(bases)
    local title_y = show_ended and 251 or 206
    local emblem_x, emblem_y = show_ended and -235 or 0, show_ended and 166 or 105
    -- BEGIN SOLO SINGLE ROOT
    if inline then title_y, emblem_x, emblem_y = 225, RESULT_X - 265, 159 end
    -- END SOLO SINGLE ROOT
    if empty then emblem_x, emblem_y = inline and RESULT_X or 0, empty.emblem end
    local card_paper = opt(base, "CardPaper")
    common.set_plate_image(card_paper, common.ICON_ID.rounded_plate, C_SETTLE_NAVY)
    set_rect(card_paper, 0, arena_finale and 23 or 0, show_ended and 820 or 548,
        arena_finale and 466 or (show_ended and 512 or 407))
    if ribbon then
        set_rect(ribbon, 0, title_y, show_ended and 440 or 288, show_ended and 58 or 54)
        ribbon.imageColor = favored and C_BTN_CHAMPION
            or (is_loss and C_RESULT_LOSS or (is_bye and C_BTN_HONEY or C_ROW_ALIVE_SAP))
        ivis(ribbon, true)
    end
    if emblem then
        local size = empty and 82 or 60
        set_rect(emblem, emblem_x, emblem_y, size, size)
        if emblem.SetImage and Enum and Enum.ImageSource then
            local icon_id = favored and (show_ended and s.mode == "solo_room" and common.ICON_ID.crown or common.ICON_ID.win_mark)
                or (is_loss and (s.mode == "solo_room" and show_ended and common.ICON_ID.skull or common.ICON_ID.heart_mono))
                or (is_bye and 103139 or common.ICON_ID.star)
            -- BEGIN SOLO SINGLE ROOT
            if survived_room_limit then icon_id = 103139 end
            -- END SOLO SINGLE ROOT
            emblem:SetImage(Enum.ImageSource.StaticReference, icon_id)
        end
        emblem.imageColor = is_loss and C_RESULT_LOSS or (favored and C_BTN_CHAMPION or C_GOLD_BADGE_TXT)
        -- BEGIN SOLO SINGLE ROOT
        if survived_room_limit then emblem.imageColor = C_TEXT_INK end
        -- END SOLO SINGLE ROOT
        ivis(emblem, not results.paint_cup(front, favored, s, emblem_x, emblem_y))
    end
    results.paint_emblem_accents(bases, emblem, s, show_ended, favored, is_loss, survived_room_limit, emblem_x, emblem_y)
    -- BEGIN SOLO SINGLE ROOT
    if inline then
        local left_paper = opt(bases, "OfferFrame5")
        common.set_plate_image(left_paper, common.ICON_ID.rounded_plate, C_SETTLE_DRAWER)
        set_rect(left_paper, STANDINGS_X, 0, 424, 580)
        ivis(left_paper, true)
    end
    -- END SOLO SINGLE ROOT

    local place_lbl = not s.historical_duel and s.place and string.format(" 第 %d 名", s.place)
        or string.format(" 第 %d 轮", s.round or 1)
    local mode_badge = front:GetChild("ModeBadge")
    local team_caption = show_ended and vm.team_name and (" · " .. utf8_clip(vm.team_name, 12)) or ""
    common.set_ui_text(mode_badge, active_mode_title(s.mode) .. place_lbl .. team_caption, "title")
    set_rect(mode_badge, show_ended and 101 or 0, show_ended and 204 or 155, 414, 38)
    pcall(function() mode_badge.fontColor = C_TEXT_CREAM end)

    local title_node = front:GetChild("ResultTitle")
    common.set_ui_text(title_node, s.final_title or s.outcome_label or "对局结算", "title")
    title_node:SetAnchoredPosition(0, title_y)
    pcall(function()
        local dark_ribbon = is_loss and not favored
        title_node.fontColor, title_node.enableOutline = dark_ribbon and C_TEXT_CREAM or C_TEXT_INK, dark_ribbon
    end)

    local sub_node = opt(front, "SubtitleText")
    if sub_node then
        local caption_y = empty and empty.caption or (show_ended and 168 or 53)
        sub_node:SetAnchoredPosition(show_ended and 101 or 0, caption_y)
        local caption = show_ended and format_finale_subtitle(s) or results.round_subtitle(s, format_round_delta(s))
        common.set_ui_text(sub_node, caption, "title")
        pcall(function() sub_node.fontColor = C_SETTLE_SUB end)
        ivis(sub_node, true)
    end

    render_result_metrics(stage, front, bases, s, show_ended, inline, empty)

    local standings_opts = {
        visible = false,
        populate_only = s.standings ~= nil and #s.standings > 0,
        wins_unknown = s.wins_unknown == true or (s.authority == "server" and s.mode == "friend_duel"),
    }
    -- BEGIN SOLO SINGLE ROOT
    standings_opts.visible, standings_opts.inline = inline, inline
    standings_opts.local_room, standings_opts.room_ended = inline, s.room_ended
    standings_opts.hide_unplaced = inline and show_ended and not s.room_ended
    -- END SOLO SINGLE ROOT
    render_standings_table(stage, s.standings, standings_opts)

    -- Buttons: Round Settlement vs 4-State Finale (Eliminated players NEVER see "下一轮"!)
    local next_lbl
    local next_waiting = false
    if s.authority == "server" then
        next_lbl = s.ended and "返回大厅" or (s.can_next_round and "确认下一轮" or "等待下一轮")
        next_waiting = (not s.ended) and (not s.can_next_round)
    else
        next_lbl = show_ended and "再来一局" or "下一轮"
    end
    common.set_ui_text(front:GetChild("BtnNextRoundLabel"), next_lbl, "button")
    common.apply_btn_style(front, "BtnNextRound", next_waiting and C_BTN_DISABLED or C_ORANGE_FLAT,
        next_waiting and C_BTN_DISABLED_INK or C_PRIMARY_INK)

    local can_replay = s.can_replay_battle == true and not is_bye
    common.set_btn_vis(front, "BtnReplay", can_replay)
    local replay_lbl = opt(front, "BtnReplayLabel")
    common.set_ui_text(replay_lbl, show_ended and "回看终局" or "回看战斗", "button")
    common.apply_btn_style(front, "BtnReplay", C_SETTLE_BTN_SEC, C_TEXT_CREAM)
    local replay_ico = opt(front, "BtnReplayIcon")
    if replay_ico then replay_ico.imageColor = C_TEXT_CREAM end

    local hide_dup_lobby = (s.authority == "server" and s.ended == true)
    common.set_btn_vis(front, "BtnToLobby", not hide_dup_lobby)
    local lobby_lbl = opt(front, "BtnToLobbyLabel")
    common.set_ui_text(lobby_lbl, show_ended and "返回大厅" or "大厅", "button")
    common.apply_btn_style(front, "BtnToLobby", C_SETTLE_BTN_SEC, C_TEXT_CREAM)
    local lobby_ico = opt(front, "BtnToLobbyIcon")
    if lobby_ico then lobby_ico.imageColor = C_TEXT_CREAM end

    local show_ff = show_ended and s.mode == "solo_room" and (s.can_fast_forward == true or s.room_ended == true)
    common.set_btn_vis(front, "BtnFastForward", show_ff)
    if show_ff then
        local ff_lbl = opt(front, "BtnFastForwardLabel")
        common.set_ui_text(ff_lbl, s.can_fast_forward and "快进查看房间最终排行" or "查看房间最终排行", "button")
        common.set_btn_rect(front, "BtnFastForward", 0, -144, 268, 48)
        common.apply_btn_style(front, "BtnFastForward", C_SETTLE_BTN_AZURE, C_TEXT_CREAM)
    end

    local btn_y = arena_finale and -149 or (show_ended and -207 or -148)
    local btn_h = show_ended and 58 or 54
    if hide_dup_lobby then
        common.set_btn_rect(front, "BtnReplay", -136, btn_y, 180, btn_h)
        common.set_btn_rect(front, "BtnNextRound", can_replay and 136 or 0, btn_y, 220, btn_h)
    elseif show_ended then
        common.set_btn_rect(front, "BtnReplay", -244, btn_y, 166, 56)
        common.set_btn_rect(front, "BtnNextRound", 0, btn_y, 282, 58)
        common.set_btn_rect(front, "BtnToLobby", 244, btn_y, 166, 56)
    else
        common.set_btn_rect(front, "BtnReplay", -186, btn_y, 126, btn_h)
        common.set_btn_rect(front, "BtnNextRound", can_replay and 6 or -66, btn_y, 218, btn_h)
        common.set_btn_rect(front, "BtnToLobby", 189, btn_y, 116, btn_h)
    end

    for _, prefix in ipairs({"BtnReplay", "BtnToLobby"}) do
        local lbl = opt(front, prefix .. "Label")
        local x = prefix == "BtnReplay" and (hide_dup_lobby and -136 or show_ended and -244 or -186)
            or (show_ended and 244 or 189)
        local icon = opt(front, prefix .. "Icon")
        if icon then icon:SetAnchoredPosition(x - (show_ended and 53 or 40), btn_y) end
        if lbl then lbl:SetAnchoredPosition(x + 11, btn_y + 1) end
    end
    -- BEGIN SOLO SINGLE ROOT
    if inline then place_inline_result(base, front, s, title_y, empty, can_replay) end
    -- END SOLO SINGLE ROOT

    if pool.begin_frame then pool.begin_frame("settlement") else pool.clear_all() end
    local lineup = s.lineup_snapshot
    if show_ended then
        if team_front then vis(team_front, true) end
        for slot = 1, 5 do
            local u = lineup and lineup[slot]
            local sx = common.COORDS.settlement_x[6 - slot]
            local y, pad_w, pad_h, scale = -8, 132, 162, 1.85
            -- BEGIN SOLO SINGLE ROOT
            if inline then sx, y, pad_w, pad_h, scale = RESULT_X + sx * 0.94, -39, 124, 144, 1.65 end
            -- END SOLO SINGLE ROOT
            local pad = bases and opt(bases, "TeamPad" .. slot)
            if pad then
                common.set_plate_image(pad, common.ICON_ID.rounded_plate, u and not u.empty and C_SETTLE_PILL or C_SETTLE_SLOT_EMPTY)
                set_rect(pad, sx, y, pad_w, pad_h)
                ivis(pad, true)
            end
            render_finale_slot(team_front, slot, sx, y, u, vm, pool)
            if u and not u.empty then
                pool.place("win_" .. slot, u.art_id or u.id, u.art_kind or "pet", sx, y - 1, {scale = scale, mirrored = false})
            end
        end
    else
        if team_front then vis(team_front, false) end
        results.paint_survivors(pool, s, inline and RESULT_X or 0, bases, inline)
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
    "FrontSign", "BtnRerollIcon", "BtnRerollCoin", "BtnSellCoin", "ToastRim", "ToastBg", "ToastBar",
    "BtnFoodNextBg", "BtnFoodNextLabel",
    "BtnRerollRim", "BtnRerollLip", "BtnRerollBg", "BtnRerollLabel",
    "BtnCtxPrimaryRim", "BtnCtxPrimaryLip", "BtnCtxPrimaryBg", "BtnCtxPrimaryLabel",
    "BtnCtxActionRim", "BtnCtxActionLip", "BtnCtxActionBg", "BtnCtxActionLabel",
    "BtnCoachSkipBg", "BtnCoachSkipLabel",
    "BtnBattleRim", "BtnBattleLip", "BtnBattleBg", "BtnBattleIcon", "BtnBattleLabel",
}
local SHOP_HITS_FOR_PETPEDIA = {
    "BtnFoodNextHit", "BtnRerollHit", "BtnCtxPrimaryHit", "BtnCtxActionHit", "BtnCoachSkipHit", "BtnBattleHit",
}
local TIP_HIDE_FOR_PETPEDIA = {
    "TipRim", "Paper", "TipDivider", "Header", "TipTierVal", "TipCoinIcon", "TipCoinVal", "Body",
}

local function render_petpedia_preview(stage, pool, preview, solo, borrow_portrait)
    local sf = opt(stage, "ShopFront")
    local tip_box = sf and opt(sf, "Tooltip")
    if not sf or not tip_box or not opt(tip_box, "PreviewBg") then
        if pool and type(pool.clear_preview) == "function" then pool.clear_preview() end
        return false
    end
    if not preview and not borrow_portrait then
        -- BEGIN SOLO SINGLE ROOT
        tooltip_layout.invalidate(tip_box)
        -- END SOLO SINGLE ROOT
        common.render_tooltip_preview(tip_box, pool, nil); vis(tip_box, false); vis(sf, false); return false
    end
    vis(sf, true)
    for i = 1, #SHOP_HIDE_FOR_PETPEDIA do ivis(opt(sf, SHOP_HIDE_FOR_PETPEDIA[i]), false) end
    for i = 1, #SHOP_HITS_FOR_PETPEDIA do vis(opt(sf, SHOP_HITS_FOR_PETPEDIA[i]), false) end
    vis(tip_box, true)
    for i = 1, #TIP_HIDE_FOR_PETPEDIA do ivis(opt(tip_box, TIP_HIDE_FOR_PETPEDIA[i]), false) end
    -- BEGIN SOLO SINGLE ROOT
    if borrow_portrait then
        -- Keep only the borrowed portrait visible, in stage coordinates.
        tooltip_layout.invalidate(tip_box)
        common.render_tooltip_preview(tip_box, pool, nil, {keep_portrait = true})
        set_rect(tip_box, 0, 0, 1280, 720)
        return true
    end
    if solo then
        return tooltip_layout.render_petpedia_preview(tip_box, pool, preview, C_DEX_TILE, C_GOLD_BADGE_TXT, C_DEX_TAB_INK)
    end
    tooltip_layout.invalidate(tip_box)
    -- END SOLO SINGLE ROOT
    set_rect(tip_box, 346, -204, 268, 130)
    local shown = common.render_tooltip_preview(tip_box, pool, preview, {y = 0, width = 268, height = 130})
    set_rect(opt(tip_box, "PreviewName"), 41, 44, 178, 30)
    set_rect(opt(tip_box, "PreviewDesc"), 41, -17, 178, 92)
    return shown
end

local CODEX_DETAIL_HIDE = {"LvPill", "PerkIcon", "HpRim"}
-- The pinned renderer has solid dots and CJK spacing, but lacks Unicode die faces.
local TIER_DICE = {
    [0] = "非阶位",
    "●",
    "●　\n　●",
    "●　　\n　●　\n　　●",
    "●　●\n●　●",
    "●　●\n●\n●　●",
    "●　●\n●　●\n●　●",
}

local function has_base_unit_stats(it)
    local k = it and (it.entry_kind or it.kind)
    return it ~= nil and k ~= "food" and k ~= "perk" and it.attack ~= nil and it.health ~= nil
end

local function set_codex_stat(slot, f_nm, v_nm, icon_id, x, y, w, h, val, offset)
    local src = Enum and Enum.ImageSource and Enum.ImageSource.StaticReference
    local f, v = opt(slot, f_nm), opt(slot, v_nm)
    if f then
        if src and f.SetImage then f:SetImage(src, icon_id) end
        f:SetAnchoredPosition(x, y); if f.SetSizeDelta then f:SetSizeDelta(w, h) end
        ivis(f, true)
    end
    if v then v:SetAnchoredPosition(x + (offset or 0), y + 1); common.set_stat_val(v, val); ivis(v, true) end
end

local function place_codex_badges(slot, x, y, hide, ax, ay, asz, hx, hy, hw, hh, atk, hp, offset)
    if not slot then return end
    vis(slot, true); slot:SetAnchoredPosition(x, y)
    local hit_n = opt(slot, "Hit"); if hit_n then hit_n:SetActive(false) end
    for j = 1, #hide do ivis(opt(slot, hide[j]), false) end
    set_codex_stat(slot, "AtkFace", "AtkVal", common.ICON_ID.atk_fist, ax, ay, asz, asz, atk, offset)
    set_codex_stat(slot, "HpFace", "HpVal", common.ICON_ID.heart, hx, hy, hw, hh, hp, offset)
end

-- BEGIN SOLO SINGLE ROOT
local function set_compendium_text(node, text)
    if not node then return end
    node.text = text or ""
    ivis(node, node.text ~= "")
end

local function render_compendium_die(node, tier)
    if not node then return end
    vis(node, tier ~= nil)
    if tier then markers.paint_shelf_die(node, tier) end
end

local function compendium_trigger_label(raw)
    if not raw or raw == "" or raw == "无触发" then return nil end
    local triggers = {}
    for part in raw:gmatch("[^/]+") do
        local label = part:match("^%s*(.-)%s*$"):gsub("购买(%d+)阶", "购买第%1阶")
        if label == "食物增幅" then label = "食物增益结算前" end
        if not (label:match("前$") or label:match("后$") or label:match("时$")) then
            label = label .. "时"
        end
        triggers[#triggers + 1] = label
    end
    return table.concat(triggers, "或")
end

local function generated_food_text(entry)
    local parts = {entry.cost > 0 and (entry.cost .. " 金币") or "免费"}
    if entry.attack and entry.attack > 0 then parts[#parts + 1] = "攻+" .. entry.attack end
    if entry.health and entry.health > 0 then parts[#parts + 1] = "命+" .. entry.health end
    return entry.name .. "（" .. table.concat(parts, "，") .. "）"
end

local function render_compendium_pet(entry, linked)
    local skills, related = {}, {}
    for lv, desc in ipairs(entry.desc) do
        local skill = petpedia.strip_leading_trigger(desc, entry.trigger_label):gsub(" ?★(%d+) ?", "第%1阶")
        skills[lv] = "等级 " .. lv .. "：" .. skill
    end
    if linked then
        for i = 1, #linked do
            local row = (i + 1) // 2
            local food = generated_food_text(linked[i])
            related[row] = related[row] and (related[row] .. "、" .. food) or food
        end
        if #related > 0 then related[1] = "关联食物：" .. related[1] end
    end
    return table.concat(skills, "\n"), table.concat(related, "\n")
end

local function render_compendium_food(entry, item)
    if entry.kind == "perk" then
        local source = item.sourcePet
        return "装备效果：" .. entry.summary, source and ("来源：" .. source.name) or nil
    end
    local perk = item.linkedPerk
    return "即时效果：" .. entry.summary, perk and ("装备效果（" .. perk.name .. "）：" .. perk.summary) or nil
end

local function render_compendium_special(entry)
    local lines, previous = {}, nil
    for _, desc in ipairs(entry.desc) do
        if desc ~= previous then
            lines[#lines + 1] = desc
            previous = desc
        end
    end
    return table.concat(lines, "\n")
end

local function render_compendium_detail(grid, team_front, ped)
    local entry = ped.selectedEntry
    local detail_slot = opt(team_front, "Team1")
    for i = 2, 5 do vis(opt(team_front, "Team" .. i), false) end
    local has_stats = has_base_unit_stats(entry)
    vis(team_front, has_stats)
    vis(detail_slot, has_stats)
    if has_stats then
        place_codex_badges(detail_slot, -136, 326, CODEX_DETAIL_HIDE, -41, 0, 24, 18, 0, 25, 23,
            entry.attack, entry.health, 27)
    end
    set_compendium_text(opt(grid, "DetailBaseStats"), has_stats and "基础" or nil)
    set_compendium_text(opt(grid, "DetailHeader"), entry and entry.name)

    local shop = entry and (entry.kind == "pet" or entry.kind == "food")
    render_compendium_die(opt(grid, "DetailTierVal"), shop and entry.tier or nil)
    local cost = shop and entry.cost or nil
    vis(opt(grid, "DetailCoinIcon"), cost ~= nil and cost > 0)
    set_compendium_text(opt(grid, "DetailCoinVal"), cost and (cost > 0 and tostring(cost) or "免费") or nil)
    local trigger = entry and entry.kind == "pet" and compendium_trigger_label(entry.trigger_label) or nil
    vis(opt(grid, "DetailStatsBg"), trigger ~= nil)
    set_compendium_text(opt(grid, "DetailStats"), trigger)

    local body, related
    if entry then
        if entry.kind == "pet" then
            body, related = render_compendium_pet(entry, ped.linkedEntries)
        elseif ped.selectedFood then
            body, related = render_compendium_food(entry, ped.selectedFood)
        else
            body = render_compendium_special(entry)
        end
    end
    set_compendium_text(opt(grid, "DetailSkills"), body)
    set_compendium_text(opt(grid, "DetailRelated"), related)
end

local function render_compendium_slot(label, cursor, entry, selected)
    vis(label, entry ~= nil); vis(cursor, entry ~= nil)
    if label then
        label.text = entry and entry.name or ""
        label.fontColor = selected and C_TEXT_INK or C_TEXT_CREAM
        label.bgColor = C_CLEAR
    end
end

local function render_compendium(stage, base, front, team_front, pool, ped, geometry)
    local tabs, grid = front:GetChild("CodexTabs"), front:GetChild("CodexGrid")
    for i = 1, 7 do
        local id = i == 7 and "special" or ("tier_" .. i)
        local prefix = "Section" .. i
        local rim, plate, label = tabs:GetChild(prefix .. "Rim"), tabs:GetChild(prefix .. "Bg"), tabs:GetChild(prefix .. "Label")
        local active = id == ped.activeSection
        vis(rim, true)
        rim.imageColor = active and C_GOLD_BADGE_TXT or C_BORDER_BLACK
        vis(plate, true)
        plate.imageColor = active and C_ORANGE_FLAT or C_DEX_TAB
        label.bgColor = C_CLEAR
        label.fontColor = active and C_TEXT_INK or C_DEX_TAB_INK
        if i <= 6 then render_compendium_die(tabs:GetChild(prefix .. "Dice"), i) end
    end

    local special = ped.activeSection == "special"
    local panel = special and geometry.specialPetPanel or geometry.petPanel
    set_rect(opt(base, "PetPanel"), table.unpack(panel))
    ivis(opt(base, "FoodsPanel"), not special)
    render_compendium_die(opt(grid, "TierHeadingDice"), ped.sectionTier)
    set_compendium_text(opt(grid, "PetHeading"), special and "召唤与特殊"
        or string.format("第%d阶商店池（第%d轮起解锁）", ped.sectionTier, ped.unlockRound))
    set_compendium_text(opt(grid, "FoodHeading"), not special and "本阶食物与装备" or nil)

    local keep, hero = {}, ped.selectedEntryId and ("codex_detail:" .. ped.selectedEntryId)
    if hero then keep[hero] = true end
    for _, entry in ipairs(ped.pets) do keep["codex_card:" .. petpedia.compendiumEntryId(entry)] = true end
    for i = 1, math.min(2, #ped.foods) do
        keep["codex_card:" .. petpedia.compendiumEntryId(ped.foods[i].entry)] = true
    end
    pool.begin_frame("petpedia", keep)
    local borrowed = render_petpedia_preview(stage, pool, nil, true, ped.foods[3] ~= nil)
    formation.render_catalog_foods(stage, pool, ped.foods, geometry.columnsX, geometry.foodY + 11, borrowed)
    local entry = ped.selectedEntry
    if entry then
        pool.place(hero, entry.art_id, entry.art_kind, geometry.preview[1], geometry.preview[2], {scale = 1.95, strict = true, featured = true})
    end

    local rows = special and geometry.specialPetRowsY or geometry.petRowsY
    local selected_label
    for i = 1, 10 do
        local label, cursor = opt(grid, "CardLabel" .. i), opt(grid, "CardHit" .. i)
        local pet = ped.pets[i]
        local id = pet and petpedia.compendiumEntryId(pet)
        local selected = id ~= nil and id == ped.selectedEntryId
        render_compendium_slot(label, cursor, pet, selected)
        if pet then
            local x, y = geometry.columnsX[(i - 1) % 5 + 1], rows[(i - 1) // 5 + 1]
            label:SetAnchoredPosition(x, y - 36)
            cursor:SetAnchoredPosition(x, y)
            pool.place("codex_card:" .. id, pet.art_id, pet.art_kind, x, y + 10, {scale = 1.46, strict = true})
            if selected then selected_label = label end
        end
    end
    for i = 1, 5 do
        local food = ped.foods[i] and ped.foods[i].entry
        local label, cursor = opt(grid, "FoodLabel" .. i), opt(grid, "FoodHit" .. i)
        local selected = food and petpedia.compendiumEntryId(food) == ped.selectedEntryId
        render_compendium_slot(label, cursor, food, selected)
        if selected then selected_label = label end
    end
    local selection = base:GetChild("SelectedTileBg")
    vis(selection, selected_label ~= nil)
    if selected_label then selection:SetAnchoredPosition(selected_label:GetAnchoredPosition()) end
    render_compendium_detail(grid, team_front, ped)
    pool.end_frame()
end

local GALLERY_COLUMNS_X = {-182, 252}
local SOLO_GRID_X = {-251, -41, 169, 379}
local SOLO_GRID_Y = {88, -14, -116, -218}
local function gallery_tag(prefix, entry)
    return prefix .. entry.art_kind .. ":" .. entry.id
end

local function place_codex_rail(base, ped_child, ped, tier)
    local label = ped_child("CodexTabs", "TierDie" .. tier .. "Label")
    local hit_area = ped_child("CodexTabs", "TierDie" .. tier .. "Hit")
    local active = ped.tier == tier
    if tier == 0 then
        set_rect(label, 160, 172, 76, 38)
        set_rect(hit_area, 160, 172, 76, 38)
        if label then
            pcall(function()
                label.bgColor = active and C_ORANGE_FLAT or C_DEX_TAB
                label.fontColor = active and C_TEXT_INK or C_DEX_TAB_INK
            end)
        end
        return
    end
    local y = common.COORDS.codex_tier_rows_y[tier]
    local rim = ped_child("CodexTabs", "TierDie" .. tier .. "Rim")
    if rim then
        set_rect(rim, -455, y, 110, 64)
        rim.imageColor = active and C_PLATE_NATIVE or C_BORDER_BLACK
    end
    set_rect(label, -455, y, 104, 58)
    set_rect(hit_area, -455, y, 104, 58)
    if label then
        label.text = string.rep("●", tier) .. "\n第 " .. ped.unlock_rounds[tier] .. " 轮"
        pcall(function()
            label.bgColor = active and C_ORANGE_FLAT or C_PLATE_NATIVE
            label.fontColor = C_BORDER_BLACK
        end)
    end
    local band = opt(base, "RowDieBg" .. tier)
    if ped.tier_rows then set_rect(band, 56, y, 900, 64) end
    ivis(band, ped.tier_rows)
end
-- END SOLO SINGLE ROOT

function M.render_petpedia(stage, pool, vm, geometry)
    local s2 = common.get_overlay_stage(stage)
    local base, front = stage:GetChild("PetpediaBase"), s2:GetChild("PetpediaFront")
    local function ped_child(group, name)
        local subgroup = opt(front, group)
        local child = opt(subgroup, name)
        if child or s2 ~= stage then return child end
        return opt(front, name)
    end
    vis(base, true); vis(front, true)

    local team_front = opt(stage, "TeamFront")
    vis(opt(stage, "OfferFront"), false)
    local ped = vm.petpedia
    if not ped then
        if team_front then vis(team_front, false) end
        render_petpedia_preview(stage, pool, nil)
        return
    end
    local bases = opt(stage, "UnitBases")
    if bases then
        vis(bases, false)
        hide_all_unit_bases(bases)
    end
    -- BEGIN SOLO SINGLE ROOT
    if ped.activeSection and geometry then
        render_compendium(stage, base, front, team_front, pool, ped, geometry)
        return
    end
    -- END SOLO SINGLE ROOT
    local solo_codex = ped.unlock_rounds ~= nil

    local c = ped.counts or {}
    local badge = ped_child("CodexTabs", "CountBadge")
    if badge then
        local t_tag = ped.tier == nil and "" or (ped.tier == 0 and " · 非阶位" or string.format(" · ★%d", ped.tier))
        badge.text = string.format("5 类 · %d 项（当前 %d 项%s）", c.all or 106, ped.total or 0, t_tag)
    end
    for _, t in ipairs(TAB_META) do
        local lbl = ped_child("CodexTabs", t.name .. "Label")
        if lbl then
            local active = ped.category == t.cat
            lbl.text = string.format("%s %d", t.label, c[t.cat] or 0)
            pcall(function()
                if solo_codex then
                    lbl.bgColor = active and C_ORANGE_FLAT or C_DEX_TAB
                    lbl.fontColor = active and C_TEXT_INK or C_DEX_TAB_INK
                else
                    lbl.bgColor = active and C_ORANGE_BTN or C_SEC_CREAM
                    lbl.fontColor = active and C_PRIMARY_INK or C_TEXT_INK
                end
            end)
        end
    end

    -- 7 Tier-Die rail buttons (★1..★6 + 非阶 for tier=0 equipment perks)
    for t = 0, 6 do
        local lbl = ped_child("CodexTabs", "TierDie" .. t .. "Label")
        if lbl then
            local active = ped.tier == t
            lbl.text = t == 0 and "非阶" or ("★" .. tostring(t))
            pcall(function()
                lbl.bgColor = active and C_ORANGE_BTN or C_SEC_CREAM
                lbl.fontColor = active and C_PRIMARY_INK or C_TEXT_INK
            end)
        end
        -- BEGIN SOLO SINGLE ROOT
        if solo_codex then place_codex_rail(base, ped_child, ped, t) end
        -- END SOLO SINGLE ROOT
    end

    for name, enabled in pairs({BtnPrevPage = ped.has_prev == true, BtnNextPage = ped.has_next == true}) do
        local label = ped_child("CodexGrid", name .. "Label")
        local hit_area = ped_child("CodexGrid", name .. "Hit")
        if label then
            if solo_codex then
                common.apply_btn_style(opt(front, "CodexGrid"), name,
                    enabled and C_DEX_PAGE_BTN or C_DEX_PAGE_DIS, enabled and C_PLATE_NATIVE or C_DEX_PAGE_DIS_INK)
            else
                label.bgColor = enabled and C_SEC_CREAM or C_BTN_DISABLED
                label.fontColor = enabled and C_ORANGE_INK or C_BTN_DISABLED_INK
            end
        end
        if hit_area then hit_area:SetActive(enabled) end
    end

    local items = ped.items or {}
    local sel = ped.selected or items[1]
    -- BEGIN SOLO SINGLE ROOT
    local gallery_tags
    if solo_codex then
        local keep, hero = {}, sel and gallery_tag("codex_preview:", sel)
        gallery_tags = {}
        for i, entry in ipairs(items) do
            local tag = gallery_tag("codex:", entry)
            gallery_tags[i], keep[tag] = tag, true
        end
        if hero then keep[hero] = true end
        pool.begin_frame("petpedia", keep)
        if sel then
            pool.place(hero, sel.art_id, sel.art_kind, -456, 278, {scale = 1.75})
        end
    else
    -- END SOLO SINGLE ROOT
        if pool.begin_frame then pool.begin_frame("petpedia") else pool.clear_all() end
        if sel then
            pool.place("codex_preview", sel.art_id or sel.id, sel.art_kind,
                common.COORDS.codex_preview_x, common.COORDS.codex_preview_y, {scale = 2.35, mirrored = false})
        end
    -- BEGIN SOLO SINGLE ROOT
    end
    -- END SOLO SINGLE ROOT

    local row, col, tier = 0, 0, nil
    local capacity = petpedia.PAGE_SIZE
    -- BEGIN SOLO SINGLE ROOT
    if solo_codex then capacity = petpedia.TIER_PAGE_SIZE end
    -- END SOLO SINGLE ROOT
    for i = 1, capacity do
        local it = items[i]
        local lbl = ped_child("CodexGrid", "CardLabel" .. i)
        local hit_area = ped_child("CodexGrid", "CardHit" .. i)
        local on = it ~= nil
        ivis(lbl, on)
        if hit_area then hit_area:SetActive(on) end
        if on then
            -- BEGIN SOLO SINGLE ROOT
            if ped.tier_rows then
                local cell = ped.item_cells[i]
                local x, y = GALLERY_COLUMNS_X[cell.col], common.COORDS.codex_tier_rows_y[cell.row]
                set_rect(hit_area, x, y, 368, 60)
                if lbl then
                    local selected = sel.id == it.id and sel.art_kind == it.art_kind
                    set_rect(lbl, x + 28, y, 224, 42)
                    lbl.text, lbl.bgColor = it.name, C_CLEAR
                    lbl.fontColor = selected and C_CARD_SEL or C_TEXT_CREAM
                end
                pool.place(gallery_tags[i], it.art_id, it.art_kind, x - 134, y, {scale = it.art_kind == "food" and 1.18 or 1.24})
            else
            -- END SOLO SINGLE ROOT
                local item_tier = it.tier or 0
                if tier ~= item_tier or col == petpedia.ROW_WIDTH then
                    row, col, tier = row + 1, 0, item_tier
                    local rh = ped_child("CodexGrid", "RowHead" .. row)
                    -- BEGIN SOLO SINGLE ROOT
                    if solo_codex then set_rect(opt(base, "RowDieBg" .. row), 56, SOLO_GRID_Y[row], 900, 94) end
                    -- END SOLO SINGLE ROOT
                    ivis(opt(base, "RowDieBg" .. row), true)
                    ivis(rh, true)
                    if rh then rh.text = TIER_DICE[tier] end
                    -- BEGIN SOLO SINGLE ROOT
                    if solo_codex then ivis(rh, false) end
                    -- END SOLO SINGLE ROOT
                end
                col = col + 1
                local cx, cy = common.COORDS.codex_grid_x[col], common.COORDS.codex_grid_y[row]
                -- BEGIN SOLO SINGLE ROOT
                if solo_codex then cx, cy = SOLO_GRID_X[col], SOLO_GRID_Y[row] end
                -- END SOLO SINGLE ROOT
                if lbl then
                    lbl:SetAnchoredPosition(cx, cy - 27)
                    lbl.text = it.name or it.id
                    lbl.bgColor = sel.id == it.id and sel.art_kind == it.art_kind and C_CARD_SEL or C_CLEAR
                    -- BEGIN SOLO SINGLE ROOT
                    if solo_codex then
                        set_rect(lbl, cx, cy - 28, 180, 32)
                        lbl.fontColor = sel.id == it.id and sel.art_kind == it.art_kind and C_CARD_SEL or C_TEXT_CREAM
                        lbl.bgColor = C_CLEAR
                    end
                    -- END SOLO SINGLE ROOT
                end
                if hit_area then hit_area:SetAnchoredPosition(cx, cy) end
                -- BEGIN SOLO SINGLE ROOT
                if solo_codex then set_rect(hit_area, cx, cy, 190, 88) end
                -- END SOLO SINGLE ROOT
                local tag = "codex_" .. i
                -- BEGIN SOLO SINGLE ROOT
                if gallery_tags then tag = gallery_tags[i] end
                -- END SOLO SINGLE ROOT
                pool.place(tag, it.art_id or it.id, it.art_kind,
                    cx, cy + (solo_codex and 12 or 11), {scale = solo_codex and 1.28 or 1.24, mirrored = false})
            -- BEGIN SOLO SINGLE ROOT
            end
            -- END SOLO SINGLE ROOT
        end
    end
    -- BEGIN SOLO SINGLE ROOT
    if ped.tier_rows then
        for r = 1, petpedia.ROW_COUNT do ivis(ped_child("CodexGrid", "RowHead" .. r), false) end
        row = petpedia.ROW_COUNT
    end
    -- END SOLO SINGLE ROOT
    for r = row + 1, petpedia.ROW_COUNT do
        ivis(opt(base, "RowDieBg" .. r), false)
        ivis(ped_child("CodexGrid", "RowHead" .. r), false)
    end
    local page_info = ped_child("CodexGrid", "PageInfo")
    if page_info then page_info.text = string.format("第 %d / %d 页", ped.page or 1, ped.total_pages or 1) end
    -- BEGIN SOLO SINGLE ROOT
    if solo_codex and page_info then page_info.fontColor = C_DEX_TAB_INK end
    -- END SOLO SINGLE ROOT

    local detail_stats = ped_child("CodexGrid", "DetailStats")
    local show_levels = sel ~= nil and sel.art_kind == "pet"
    local level = show_levels and (ped.level or 1) or 1
    for lv = 1, 3 do
        local label = ped_child("CodexGrid", "Lv" .. lv .. "Label")
        local hit_area = ped_child("CodexGrid", "Lv" .. lv .. "Hit")
        if hit_area then hit_area:SetActive(show_levels) end
        ivis(label, show_levels)
        if label and show_levels then
            if solo_codex then
                label.bgColor = lv == level and C_ORANGE_FLAT or C_DEX_TRIGGER_BG
                label.fontColor = lv == level and C_TEXT_INK or C_DEX_TAB_INK
            else
                label.bgColor = lv == level and C_ORANGE_BTN or C_SEC_CREAM
                label.fontColor = lv == level and C_PRIMARY_INK or C_ORANGE_INK
            end
        end
    end
    ivis(detail_stats, sel ~= nil)
    ivis(ped_child("CodexGrid", "DetailHeader"), sel ~= nil)
    ivis(ped_child("CodexGrid", "DetailSkills"), sel ~= nil)
    if team_front then
        for i = 2, 5 do vis(opt(team_front, "Team" .. i), false) end
    end
    local detail_slot = team_front and opt(team_front, "Team1") or nil
    if sel then
        local dh = ped_child("CodexGrid", "DetailHeader")
        local t_txt, t_col = common.tier_badge_info(sel.tier, sel.entry_kind or sel.kind, sel.generated, sel.rare)
        local has_cost = sel.cost ~= nil
        local is_free = has_cost and (tonumber(sel.cost) or 0) <= 0
        local tval = ped_child("CodexGrid", "DetailTierVal")
        local cico = ped_child("CodexGrid", "DetailCoinIcon")
        local cval = ped_child("CodexGrid", "DetailCoinVal")
        local show_detail_stats = detail_slot ~= nil and has_base_unit_stats(sel)
        if team_front then vis(team_front, show_detail_stats) end
        if solo_codex then
            -- BEGIN SOLO SINGLE ROOT
            if dh then
                set_rect(dh, -318, 326, 156, 38)
                dh.text, dh.fontColor = sel.name or "", C_PLATE_NATIVE
            end
            if show_detail_stats then
                place_codex_badges(detail_slot, -192, 326, CODEX_DETAIL_HIDE, -22, 0, 30, 22, 0, 29, 27, sel.attack, sel.health)
                set_rect(tval, -118, 326, 52, 34)
                if cico then cico:SetAnchoredPosition(-76, 326); ivis(cico, has_cost and not is_free) end
                set_rect(cval, -46, 326, 42, 34)
                set_rect(detail_stats, 42, 326, 124, 34)
            else
                if detail_slot then vis(detail_slot, false) end
                set_rect(tval, -204, 326, 64, 34)
                if cico then cico:SetAnchoredPosition(-156, 326); ivis(cico, has_cost and not is_free) end
                set_rect(cval, -124, 326, 46, 34)
                set_rect(detail_stats, 4, 326, 196, 34)
            end
            if tval then
                tval.text = t_txt
                pcall(function() tval.bgColor = t_col; tval.fontColor = C_TEXT_CREAM end)
                ivis(tval, true)
            end
            if cval then
                ivis(cval, has_cost)
                if has_cost then
                    cval.text = is_free and "免费" or tostring(sel.cost)
                    cval.fontColor = C_PLATE_NATIVE
                end
            end
            if detail_stats then
                detail_stats.text = sel.trigger_label or ""
                pcall(function() detail_stats.bgColor = C_DEX_TRIGGER_BG; detail_stats.fontColor = C_GOLD_BADGE_TXT end)
            end
            local preview = petpedia.build_preview(sel, level, sel.attack)
            local showed_preview = render_petpedia_preview(stage, pool, preview, true)
            local skills_n = ped_child("CodexGrid", "DetailSkills")
            if skills_n then
                if showed_preview then
                    set_rect(skills_n, -114, 252, 564, 96)
                else
                    set_rect(skills_n, 55, 252, 902, 96)
                end
                pcall(function() skills_n.bgColor = C_CLEAR; skills_n.fontColor = C_TEXT_CREAM end)
                if show_levels and type(sel.desc) == "table" then
                    local lines = {}
                    for lv = 1, 3 do
                        local d = petpedia.strip_leading_trigger(sel.desc[lv] or sel.desc[1] or "", sel.trigger_label)
                        local mark = lv == level and "▶ " or "  "
                        lines[lv] = mark .. "等级 " .. lv .. "：" .. common.normalize_stat_text(d)
                    end
                    skills_n.text = table.concat(lines, "\n")
                else
                    local desc = sel.desc and (sel.desc[level] or sel.desc[1]) or sel.desc_lv1
                    local body = petpedia.strip_leading_trigger(desc or "", sel.trigger_label)
                    if not showed_preview then
                        local kw = sel.keyword_hint or petpedia.keyword_hint_for(sel)
                        if kw and kw ~= "" then body = body .. "\n" .. kw end
                    end
                    skills_n.text = common.normalize_stat_text(body)
                end
            end
            -- END SOLO SINGLE ROOT
        else
            if dh then
                dh:SetAnchoredPosition(has_cost and 280 or 310, 46)
                if dh.SetSizeDelta then dh:SetSizeDelta(has_cost and 132 or 192, 38) end
                dh.text = sel.name or ""
            end
            if tval then
                tval:SetAnchoredPosition(has_cost and 376 or 448, 46)
                if tval.SetSizeDelta then tval:SetSizeDelta(has_cost and 52 or 56, 34) end
                tval.text = t_txt
                pcall(function() tval.bgColor = t_col; tval.fontColor = C_TEXT_CREAM end)
                ivis(tval, true)
            end
            if cico then
                cico:SetAnchoredPosition(418, 46)
                ivis(cico, has_cost and not is_free)
            end
            if cval then
                ivis(cval, has_cost)
                if has_cost then
                    cval:SetAnchoredPosition(is_free and 444 or 454, 46)
                    if cval.SetSizeDelta then cval:SetSizeDelta(48, 34) end
                    cval.text = is_free and "免费" or tostring(sel.cost)
                end
            end
            if show_detail_stats then
                place_codex_badges(detail_slot, 346, 6, CODEX_DETAIL_HIDE, -114, 0, 32, -66, 0, 30, 28, sel.attack, sel.health)
                if detail_stats then
                    detail_stats:SetAnchoredPosition(390, 6)
                    if detail_stats.SetSizeDelta then detail_stats:SetSizeDelta(176, 36) end
                end
            else
                if detail_slot then vis(detail_slot, false) end
                if detail_stats then
                    detail_stats:SetAnchoredPosition(346, 6)
                    if detail_stats.SetSizeDelta then detail_stats:SetSizeDelta(264, 36) end
                end
            end
            if detail_stats then detail_stats.text = sel.trigger_label or "" end
            local preview = petpedia.build_preview(sel, level, sel.attack)
            local showed_preview = render_petpedia_preview(stage, pool, preview, false)
            local skills_n = ped_child("CodexGrid", "DetailSkills")
            if skills_n then
                local top, bottom = show_levels and -71 or -17, showed_preview and -138 or -269
                skills_n:SetAnchoredPosition(346, (top + bottom) / 2)
                if skills_n.SetSizeDelta then skills_n:SetSizeDelta(250, top - bottom) end
                local desc = sel.desc and (sel.desc[level] or sel.desc[1]) or sel.desc_lv1
                local body = petpedia.strip_leading_trigger(desc or "", sel.trigger_label)
                if not showed_preview then
                    local kw = sel.keyword_hint or petpedia.keyword_hint_for(sel)
                    if kw and kw ~= "" then body = body .. "\n" .. kw end
                end
                skills_n.text = common.normalize_stat_text(body)
            end
        end
    else
        if team_front then vis(team_front, false) end
        for _, name in ipairs({"DetailTierVal", "DetailCoinIcon", "DetailCoinVal"}) do
            ivis(ped_child("CodexGrid", name), false)
        end
        render_petpedia_preview(stage, pool, nil, solo_codex)
    end
    if pool.end_frame then pool.end_frame() end
end

local NAME_WORDS = {
    {"ToggleSound", "ToggleSpeed", "ToggleFlash"},
    {"ToggleShake", "ToggleTips", "ToggleExtra"},
}
local NAME_FILLS = {
    {common.hex(T.name_prefix), common.hex(T.name_prefix_selected)},
    {common.hex(T.name_suffix), common.hex(T.name_suffix_selected)},
}
local NAME_DISABLED = common.hex(T.shop_disabled_face)
local NAME_DISABLED_INK = common.hex(T.shop_disabled_ink)
local NAME_BATTLE_INK = common.hex(T.battle_ink)
local NAME_WORD_INK = {[false] = C_PLATE_NATIVE, [true] = C_TEXT_INK}
local NAME_BORDER_DARK = common.hex(T.hud_pill_border)
local NAME_BORDER_SEL = common.hex(T.name_selected_border)
local NAME_BORDER_DIS = common.hex("#4A443E")
local C_SETTING_ON = common.hex("#BDEBD6")
local SETTINGS_MORE_KEYS = {"ToggleSound", "ToggleShake", "ToggleFlash", "ToggleTips"}
local SETTINGS_SPEED_KEYS = {"ToggleSound", "ToggleShake", "ToggleSpeed"}

local function hide_overlay_plates(ov)
    for _, prefix in ipairs({"BtnClose", "BtnConfirm", "NameCommit", "ToggleExtra", "ToggleSound", "ToggleShake", "ToggleSpeed", "ToggleFlash", "ToggleTips"}) do
        common.set_overlay_button_plates(prefix)
    end
    common.clear_flat_btn_state("NameCommit")
    for i = 1, 8 do
        ivis(opt(ov, "OverlayPlate" .. i), false)
    end
    ivis(opt(ov, "OverlayActionRim"), false)
    ivis(opt(ov, "OverlayActionLip"), false)
end

local function render_overlay_plate(ov, idx, x, y, w, h, fill, image_id)
    if type(idx) == "number" then idx = "OverlayPlate" .. idx end
    local plate = idx and opt(ov, idx)
    if plate then
        common.set_plate_image(plate, image_id or common.ICON_ID.rounded_plate, fill)
        set_rect(plate, x, y, w, h)
        vis(plate, true)
    end
    return plate
end

local function place_overlay_plate(ov, idx, x, y, w, h, label_node, fill, ink, prefix)
    local plate = render_overlay_plate(ov, idx, x, y, w, h, fill)
    if label_node then
        if prefix then common.set_overlay_button_plates(prefix, plate and {plate}) end
        pcall(function()
            label_node.bgColor = plate and C_CLEAR or fill
            label_node.fontColor = ink
        end)
    end
end

local function bind_modal_face(ov, prefix, label, rim, lip, face, fill, ink)
    local style = {rim = rim, lip = lip, bg = face, lbl = label, fill = fill, ink = ink, skip_icon = true}
    common.set_overlay_button_plates(prefix, {rim, lip, face, owner = ov, style = style})
    label.bgColor, label.fontColor = face and C_CLEAR or fill, ink
end

local function place_overlay_primary(ov, y, w, h, prefix, label)
    -- BEGIN SOLO SINGLE ROOT
    do
        -- Settings rows and die pips use plates 1–7; plate 8 and the shared action edges form the back button.
        local face = render_overlay_plate(ov, "OverlayPlate8", 0, y, w - 10, h - 10, C_ORANGE_FLAT, common.ICON_ID.rounded_plate_xs)
        local rim = render_overlay_plate(ov, "OverlayActionRim", 0, y, w + 2, h + 2, C_PLATE_NATIVE, common.ICON_ID.rounded_ring_lg)
        local lip = render_overlay_plate(ov, "OverlayActionLip", 0, y, w - 4, h - 4, NAME_BORDER_DARK, common.ICON_ID.rounded_ring_md)
        bind_modal_face(ov, prefix, label, rim, lip, face, C_ORANGE_FLAT, NAME_BATTLE_INK)
        return
    end
    -- END SOLO SINGLE ROOT
    -- BEGIN FRIEND DUEL
    local layers = {}
    local function layer(i, cy, width, height, fill, image)
        local plate = render_overlay_plate(ov, i, 0, cy, width, height, fill, image)
        if plate then layers[#layers + 1] = plate end
    end
    layer(4, y, w, h, C_PLATE_NATIVE)
    layer(5, y, w - 6, h - 6, common.hex(T.orange_bevel))
    layer(6, y + 2, w - 8, h - 13, C_ORANGE_BTN)
    layer(7, y + math.floor(h / 2) - 9, w - 34, 3, common.hex(T.orange_highlight), common.ICON_ID.rect)
    common.set_overlay_button_plates(prefix, layers)
    label.bgColor, label.fontColor = #layers > 0 and C_CLEAR or C_ORANGE_BTN, C_PRIMARY_INK
    -- END FRIEND DUEL
end

-- Two existing plates form the ink edge and paper. Standings keeps its navy scoreboard header.
local function style_modal_box(ov, w, h, header_h, standings)
    local plate = common.ICON_ID.rounded_plate_md
    render_overlay_plate(ov, "ModalPaper", 0, 0, w, h, standings and C_SETTLE_DRAWER or NAME_BORDER_DARK, plate)
    local hy = math.floor((h - header_h) / 2)
    if standings then
        render_overlay_plate(ov, "ModalHeaderBg", 0, hy, w, header_h, C_SETTLE_HEADER, plate)
    else
        render_overlay_plate(ov, "ModalHeaderBg", 0, 0, w - 8, h - 8, C_PARCHMENT, plate)
    end
    local title = opt(ov, "ModalTitle")
    if title then
        ivis(title, true)
        set_rect(title, 0, hy, w - 60, 52)
        title.fontColor = standings and C_TEXT_CREAM or C_TEXT_INK
    end
end

local function size_button(parent, key, w, h)
    local lbl = opt(parent, key .. "Label")
    local hit_n = opt(parent, key .. "Hit")
    if lbl and lbl.SetSizeDelta then lbl:SetSizeDelta(w, h) end
    if hit_n and hit_n.SetSizeDelta then hit_n:SetSizeDelta(w, h) end
end

local function reset_overlay_geometry(ov, naming)
    style_modal_box(ov, 640, 420, 62)
    local title = opt(ov, "ModalTitle")
    if title then
        pcall(function()
            title.fontSize = naming and 38 or 26
            title.enableOutline = false
        end)
    end
    local ptxt = opt(ov, "NamePreviewText")
    if ptxt then
        pcall(function() ptxt.fontSize = 24 end)
        local align = Enum and Enum.TextHorizontalAlignment
        if align then ptxt.horizontalAlignment = naming and align.Left or align.Middle end
        vis(ptxt, false)
    end
    local guide = opt(ov, "GuideBody")
    if guide then
        set_rect(guide, 0, 12, 560, 220)
        guide.bgColor, guide.fontColor = C_CLEAR, C_TEXT_INK
        local horizontal = Enum and Enum.TextHorizontalAlignment
        local vertical = Enum and Enum.TextVerticalAlignment
        if horizontal then guide.horizontalAlignment = horizontal.Left end
        if vertical then guide.verticalAlignment = vertical.Top end
    end
    size_button(ov, "BtnClose", 186, 48)
    size_button(ov, "BtnConfirm", 186, 48)
    common.set_btn_pos(ov, "BtnClose", 0, -164)
    common.set_btn_pos(ov, "BtnConfirm", 118, -164)
    local close_lbl = opt(ov, "BtnCloseLabel")
    if close_lbl then pcall(function() close_lbl.fontSize = 19 end) end
    local commit_lbl = opt(ov, "NameCommitLabel")
    if commit_lbl then pcall(function() commit_lbl.fontSize = naming and 40 or 21 end) end
    local sb = opt(ov, "SettingsBody")
    if sb then
        set_rect(sb, 0, naming and 0 or 10, naming and 1200 or 460, naming and 420 or 286)
        for _, keys in ipairs(NAME_WORDS) do
            for _, key in ipairs(keys) do
                common.set_btn_vis(sb, key, false)
                common.set_overlay_button_plates(key)
                local lbl = opt(sb, key .. "Label")
                if lbl then
                    pcall(function()
                        lbl.fontSize = naming and 32 or 17
                        lbl.enableOutline = false
                    end)
                end
            end
        end
    end
    common.set_overlay_button_plates("NameCommit")
    common.clear_flat_btn_state("NameCommit")
end

local function style_overlay_close(ov, x, y, label)
    common.set_btn_rect(ov, "BtnClose", x, y, 48, 48)
    common.set_overlay_button_plates("BtnClose")
    label.bgColor, label.fontColor = C_METRIC, C_TEXT_INK
    common.set_ui_text(label, "×", "button")
end

local function sync_backdrop(stage, ov, vm, open, show_scrim)
    local scrim = opt(ov, "Scrim")
    if scrim then
        if scrim.SetSizeDelta then scrim:SetSizeDelta(1760, 760) end
        ivis(scrim, show_scrim == true)
    end
    local scrim_hit = opt(ov, "ScrimHit")
    if scrim_hit then
        if open and scrim_hit.SetSizeDelta then scrim_hit:SetSizeDelta(1760, 760) end
        vis(scrim_hit, open == true)
    end
    local mscrim = opt(stage, "ModalScrim")
    if mscrim and vm and (vm.screen == "settlement" or vm.screen == "petpedia") then
        if open then
            vis(mscrim, false)
        else
            local scol = vm.screen == "settlement" and common.hex(T.settle_scrim, 212) or common.hex(T.dex_scrim, 160)
            common.set_plate_image(mscrim, common.ICON_ID.rect, scol)
            mscrim:SetAnchoredPosition(0, 0)
            if mscrim.SetSizeDelta then mscrim:SetSizeDelta(1760, 760) end
            vis(mscrim, true)
        end
    end
end

local function name_button(parent, key, rect, text, enabled)
    common.set_btn_vis(parent, key, true)
    common.set_btn_rect(parent, key, table.unpack(rect))
    local lbl = opt(parent, key .. "Label")
    set_rect(lbl, table.unpack(rect))
    common.set_ui_text(lbl, text, "button")
    local hit_n = opt(parent, key .. "Hit")
    if hit_n then hit_n:SetActive(enabled) end
    return lbl
end

local function place_naming_double_btn(ov, tbl, idx, x, y, w, h, lbl, fill, inner_border, ink, prefix)
    local plate = render_overlay_plate(ov, idx, x, y, w - 4, h - 6, fill, common.ICON_ID.rounded_plate_md)
    local layers = {}
    if plate then layers[#layers + 1] = plate end
    local outer, inner
    if tbl then
        outer = opt(tbl, "Row" .. idx .. "Heart")
        inner = opt(tbl, "Row" .. idx .. "Trophy")
        if outer then
            set_rect(outer, x, y, w + 4, h + 2)
            common.set_plate_image(outer, common.ICON_ID.rounded_ring_lg, C_PLATE_NATIVE)
            ivis(outer, true)
            layers[#layers + 1] = outer
        end
        if inner then
            set_rect(inner, x, y, w - 2, h - 4)
            common.set_plate_image(inner, common.ICON_ID.rounded_ring_md, inner_border)
            ivis(inner, true)
            layers[#layers + 1] = inner
        end
    end
    if lbl then
        if prefix then common.set_overlay_button_plates(prefix, #layers > 0 and layers or nil) end
        pcall(function()
            lbl.bgColor = plate and C_CLEAR or fill
            lbl.fontColor = ink
        end)
    end
    return plate, outer, inner
end

local function prepare_naming_border_holder(stage)
    local s2 = common.get_overlay_stage(stage)
    local tbl = opt(s2, "StandingsTable")
    if not tbl then return nil end
    vis(opt(s2, "StandingsCrown"), false)
    set_rect(tbl, 0, 0, 620, 580)
    vis(tbl, true)
    for i = 1, 8 do
        local p = "Row" .. i
        ivis(opt(tbl, p .. "Rank"), false)
        ivis(opt(tbl, p .. "Text"), false)
        ivis(opt(tbl, p .. "Life"), false)
        ivis(opt(tbl, p .. "Wins"), false)
        ivis(opt(tbl, p .. "Heart"), false)
        ivis(opt(tbl, p .. "Trophy"), false)
    end
    return tbl
end

local function render_team_name(stage, ov, picker, busy)
    reset_overlay_geometry(ov, true)
    hide_overlay_plates(ov)
    for _, name in ipairs({"ModalPaper", "ModalHeaderBg", "GuideBody"}) do ivis(opt(ov, name), false) end
    common.set_btn_vis(ov, "BtnClose", false)
    common.set_btn_vis(ov, "BtnConfirm", false)

    local g = common.COORDS.name_picker
    local title = ov:GetChild("ModalTitle")
    set_rect(title, table.unpack(g.title))
    common.set_ui_text(title, "为你的战队命名", "title")
    title.fontColor = common.hex(T.name_title_ink)

    local sb = ov:GetChild("SettingsBody")
    vis(sb, true)
    local can_edit = not busy and picker.submission == nil
    local tbl = prepare_naming_border_holder(stage)
    local bases = opt(stage, "UnitBases")
    if bases then vis(bases, true) end
    local choices = {picker.prefixes, picker.suffixes}
    local selection = {picker.prefixId, picker.suffixId}
    local width, height = table.unpack(g.word_size)
    local dx, dy, sw, sh = table.unpack(g.shadow)
    for row, keys in ipairs(NAME_WORDS) do
        local y = g.words_y[row]
        for column, key in ipairs(keys) do
            local index = (row - 1) * 3 + column
            local x, word = g.words_x[column], choices[row][column]
            local selected = word.id == selection[row]
            local fill = NAME_FILLS[row][selected and 2 or 1]
            local border = selected and NAME_BORDER_SEL or NAME_BORDER_DARK
            local lbl = name_button(sb, key, {x, y, width, height}, word.text, can_edit)
            place_naming_double_btn(ov, tbl, index, x, y, width, height, lbl, fill, border, NAME_WORD_INK[selected], key)
            -- The shop's oval pads sit below overlay chrome and are idle during naming.
            local shadow = opt(bases, index == 6 and "FoodFrame1" or "OfferFrame" .. index)
            if shadow then
                set_rect(shadow, x + dx, y + dy, sw, sh)
                shadow.imageColor = common.hex(T.name_shadow)
                ivis(shadow, true)
            end
        end
    end
    if bases then
        for _, name in ipairs({"TeamPad1", "TeamPad2", "TeamPad3", "TeamPad4", "TeamPad5", "FoodFrame2", "RewardFrame"}) do
            ivis(opt(bases, name), false)
        end
    end

    local ptxt = opt(ov, "NamePreviewText")
    if ptxt then
        set_rect(ptxt, table.unpack(g.preview))
        ptxt.fontSize, ptxt.bgColor, ptxt.fontColor = 42, C_CLEAR, C_PLATE_NATIVE
        common.set_ui_text(ptxt, team_name.preview(picker.prefixId, picker.suffixId), "title")
        vis(ptxt, true)
    end

    local available = picker.preview ~= nil and not busy
    local label = busy and "等待确认…" or ((picker.retry or picker.submission) and "重试" or "确认")
    local commit = name_button(ov, "NameCommit", g.commit, label, available)
    local x, y, w, h = table.unpack(g.commit)
    set_rect(commit, x, y, w - 16, h - 8)
    commit.fontSize = busy and 26 or 38
    local ink = available and NAME_BATTLE_INK or NAME_DISABLED_INK
    local plate, rim, lip = place_naming_double_btn(ov, tbl, 7, x, y, w, h, commit,
        available and C_ORANGE_FLAT or NAME_DISABLED,
        available and NAME_BORDER_DARK or NAME_BORDER_DIS, ink, "NameCommit")
    common.set_flat_btn_state("NameCommit", available and {
        fill = C_ORANGE_FLAT, ink = ink, bg = plate, rim = rim, lip = lip, lbl = commit, skip_icon = true,
    } or nil)
end

local function style_decision(ov, gb, close_lbl, confirm_lbl, danger)
    style_modal_box(ov, 620, 304, 72)
    render_overlay_plate(ov, 7, 0, 79, 558, 3, danger and C_BTN_DANGER or C_ORANGE_FLAT, common.ICON_ID.rect)
    local function decision_button(idx, x, prefix, label, fill, ink)
        common.set_btn_rect(ov, prefix, x, -103, 186, 48)
        local rim = render_overlay_plate(ov, idx, x, -103, 188, 50, C_PLATE_NATIVE, common.ICON_ID.rounded_plate_md)
        local lip = render_overlay_plate(ov, idx + 1, x, -103, 182, 44, NAME_BORDER_DARK, common.ICON_ID.small_rounded_square)
        local face = render_overlay_plate(ov, idx + 2, x, -103, 176, 38, fill, common.ICON_ID.rounded_plate_xs)
        bind_modal_face(ov, prefix, label, rim, lip, face, fill, ink)
    end
    decision_button(1, -118, "BtnClose", close_lbl, C_SEC_CREAM, C_TEXT_INK)
    decision_button(4, 118, "BtnConfirm", confirm_lbl, danger and C_BTN_DANGER or C_ORANGE_FLAT,
        danger and C_TEXT_CREAM or NAME_BATTLE_INK)
    set_rect(gb, 0, 4, 548, 128)
    if Enum and Enum.TextHorizontalAlignment then gb.horizontalAlignment = Enum.TextHorizontalAlignment.Middle end
    if Enum and Enum.TextVerticalAlignment then gb.verticalAlignment = Enum.TextVerticalAlignment.Middle end
end

function M.render_overlays(stage, vm, standings_open, online_lb)
    local s2 = common.get_overlay_stage(stage)
    local ov = s2 and opt(s2, "Overlays")
    if not ov then return end
    -- BEGIN SOLO SINGLE ROOT
    ivis(opt(ov, "CurtainTop"), false)
    ivis(opt(ov, "CurtainBottom"), false)
    -- END SOLO SINGLE ROOT
    local picker = vm.team_name_picker
    common.set_btn_vis(ov, "NameCommit", picker ~= nil)
    if picker then
        vis(ov, true)
        sync_backdrop(stage, ov, vm, true, false)
        if vm.screen ~= "battle" then common.set_battle_front_mode(stage, "off") end
        render_team_name(stage, ov, picker, vm.team_name_busy)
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
        if vm.screen ~= "settlement" then render_standings_table(stage, nil, {visible = false}) end
        sync_backdrop(stage, ov, vm, false, true)
        vis(ov, false)
        return
    end

    vis(ov, true)
    reset_overlay_geometry(ov)
    hide_overlay_plates(ov)
    sync_backdrop(stage, ov, vm, true, true)
    if vm.screen ~= "battle" then common.set_battle_front_mode(stage, "off") end

    if not show_standings then
        render_standings_table(stage, nil, {visible = false})
    end

    local sb, gb = ov:GetChild("SettingsBody"), ov:GetChild("GuideBody")
    vis(sb, show_settings)
    vis(gb, show_guide or show_exit or show_confirm)

    local close_lbl, confirm_lbl = ov:GetChild("BtnCloseLabel"), ov:GetChild("BtnConfirmLabel")
    local is_multi = online_lb and online_lb.connected and (online_lb.present or 0) > 1
    local show_solo_exit = show_exit and not is_multi
    common.set_btn_vis(ov, "BtnClose", true)
    common.set_btn_vis(ov, "BtnConfirm", show_confirm or show_solo_exit)
    if show_confirm or show_solo_exit then
        style_decision(ov, gb, close_lbl, confirm_lbl, show_abandon or show_solo_exit)
    end
    if show_abandon then
        local switching = abandon.target and vm.solo_presentation
        ov:GetChild("ModalTitle").text = switching and "切换模式" or "放弃本局"
        gb.text = "确认放弃后，就不能继续当前对局。"
        if switching then
            local lobby = vm.lobby
            local current = active_mode_title(lobby.active_mode)
            if lobby.active_round then current = string.format("%s第 %d 轮", current, lobby.active_round) end
            gb.text = string.format("切换到「%s」将放弃当前的%s。",
                active_mode_title(abandon.target), current)
        elseif abandon.target then gb.text = "放弃当前进度并开始新的一局？" end
        close_lbl.text = "保留本局"
        if confirm_lbl then confirm_lbl.text = switching and "确认切换" or "确认放弃" end
        return "abandon", abandon
    elseif show_confirm then
        local ended_settle = vm.screen == "settlement" and vm.settlement and vm.settlement.ended == true
        local final_replay = vm.solo_presentation and vm.screen == "battle" and vm.is_replaying_battle
            and vm.settlement and vm.settlement.ended == true and not vm.can_continue
        ov:GetChild("ModalTitle").text = "返回大厅"
        gb.text = ended_settle and CONFIRM_LOBBY_ENDED_TEXT
            or final_replay and CONFIRM_LOBBY_FINAL_REPLAY_TEXT or CONFIRM_LOBBY_TEXT
        close_lbl.text = ended_settle and "留在结算" or final_replay and "继续回看" or "继续游玩"
        if confirm_lbl then confirm_lbl.text = "返回大厅" end
        return "lobby"
    elseif show_solo_exit then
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
            local nav_plate = 2
            -- BEGIN SOLO SINGLE ROOT
            nav_plate = 5
            -- END SOLO SINGLE ROOT
            if vm.settings_more == true then
                -- Secondary "更多设置" layer: Audio 3-state, Shake, Reduced Flash, Beginner Tips + Back
                style_modal_box(ov, 500, 444, 62)
                common.set_ui_text(ov:GetChild("ModalTitle"), "更多设置", "title")
                style_overlay_close(ov, 213, 191, close_lbl)
                local am = cfg.audio_mode or (cfg.sound_enabled == false and "mute" or (cfg.bgm_enabled == false and "sfx" or "all"))
                local flash = cfg.reduce_flash
                -- BEGIN SOLO SINGLE ROOT
                if flash == nil then flash = cfg.screen_shake == false end
                place_overlay_plate(ov, 6, 213, 191, 48, 48, close_lbl, C_METRIC, C_TEXT_INK, "BtnClose")
                -- END SOLO SINGLE ROOT
                local texts = {
                    AUDIO_MODE_LABELS[am] or AUDIO_MODE_LABELS.all,
                    "战斗震屏：" .. (cfg.screen_shake and "开启" or "关闭"),
                    "护眼弱闪：" .. (flash and "开启" or "关闭"),
                    "新手引导：" .. (cfg.beginner_tips and "开启" or "关闭"),
                }
                local selected = {am ~= "mute", cfg.screen_shake, flash, cfg.beginner_tips}
                for i, key in ipairs(SETTINGS_MORE_KEYS) do
                    local ly = 112 - (i - 1) * 53
                    common.set_btn_vis(sb, key, true)
                    size_button(sb, key, 430, 48)
                    common.set_btn_pos(sb, key, 0, ly)
                    local lbl = opt(sb, key .. "Label")
                    common.set_ui_text(lbl, texts[i], "button")
                    local plate
                    -- BEGIN SOLO SINGLE ROOT
                    plate = i
                    -- END SOLO SINGLE ROOT
                    place_overlay_plate(ov, plate, 0, ly + 10, 430, 48, lbl,
                        selected[i] and C_SETTING_ON or C_CARD_IDLE, selected[i] and C_TEXT_INK or C_TEXT_MUTED, key)
                end
                common.set_btn_vis(sb, "ToggleExtra", true)
                size_button(sb, "ToggleExtra", 240, 48)
                common.set_btn_pos(sb, "ToggleExtra", 0, -101)
                local ex_lbl = opt(sb, "ToggleExtraLabel")
                if ex_lbl then ex_lbl.text = "‹ 返回基础设置" end
                place_overlay_plate(ov, nav_plate, 0, -91, 240, 48, ex_lbl, C_SEC_CREAM, C_ORANGE_INK, "ToggleExtra")

            else
                -- Primary Settings layer (settings.png): Default Battle Speed (1x/2x/3x) + "更多设置" + Close
                style_modal_box(ov, 440, 270, 58)
                common.set_ui_text(ov:GetChild("ModalTitle"), "设置", "title")
                style_overlay_close(ov, 183, 106, close_lbl)
                -- BEGIN SOLO SINGLE ROOT
                place_overlay_plate(ov, 6, 183, 106, 48, 48, close_lbl, C_METRIC, C_TEXT_INK, "BtnClose")
                -- END SOLO SINGLE ROOT
                place_overlay_plate(ov, 1, 0, 39, 396, 60, nil, C_CARD_IDLE)
                local ptxt = opt(ov, "NamePreviewText")
                if ptxt then
                    set_rect(ptxt, -97, 38, 177, 37)
                    common.set_ui_text(ptxt, "默认战斗倍速", "title")
                    ptxt.bgColor, ptxt.fontColor = C_CLEAR, C_TEXT_MUTED
                    vis(ptxt, true)
                end
                for i, key in ipairs(SETTINGS_SPEED_KEYS) do
                    local x = -37 + 63 * i
                    common.set_btn_vis(sb, key, true)
                    common.set_btn_rect(sb, key, x, 29, 56, 48)
                    local lbl = opt(sb, key .. "Label")
                    common.set_ui_text(lbl, i .. "x", "button")
                    local act = sp == i
                    local bg = act and C_ORANGE_BTN or C_SEC_CREAM
                    local ink = act and C_PRIMARY_INK or C_TEXT_INK
                    local plate
                    -- BEGIN SOLO SINGLE ROOT
                    plate = i + 1
                    -- END SOLO SINGLE ROOT
                    place_overlay_plate(ov, plate, x, 39, 56, 48, lbl, bg, ink, key)
                end
                common.set_btn_vis(sb, "ToggleExtra", true)
                size_button(sb, "ToggleExtra", 220, 48)
                common.set_btn_pos(sb, "ToggleExtra", 0, -46)
                local ex_lbl = opt(sb, "ToggleExtraLabel")
                if ex_lbl then ex_lbl.text = "更多设置 ›" end
                place_overlay_plate(ov, nav_plate, 0, -36, 220, 48, ex_lbl, C_SEC_CREAM, C_ORANGE_INK, "ToggleExtra")
            end
            local close_y = vm.settings_more and -173 or -94
            common.set_btn_vis(ov, "BtnConfirm", true)
            common.set_btn_rect(ov, "BtnConfirm", 0, close_y, 220, 48)
            common.set_ui_text(confirm_lbl, "返回", "button")
            place_overlay_primary(ov, close_y, 220, 48, "BtnConfirm", confirm_lbl)
            return "settings_close", vm.settings_more == true
        elseif show_exit then
            place_overlay_primary(ov, -164, 186, 48, "BtnClose", close_lbl)
            ov:GetChild("ModalTitle").text, gb.text, close_lbl.text = "退出游戏", EXIT_MULTI_TEXT, "知道了"
        elseif show_standings then
            style_modal_box(ov, 620, 600, 64, true)
            local rows = vm.standings or {}
            local alive = 0
            for i = 1, #rows do if rows[i].active or (rows[i].lives or 0) > 0 then alive = alive + 1 end end
            local title = ov:GetChild("ModalTitle")
            set_rect(title, -137, 268, 272, 44)
            common.set_ui_text(title, #rows > 2 and "八席房实时排行" or "本局实时榜单", "title")
            -- BEGIN SOLO SINGLE ROOT
            local result = vm.screen == "settlement" and vm.settlement
            local room_ended = result and result.room_ended == true
            if room_ended then common.set_ui_text(title, "八席房最终排行", "title") end
            -- END SOLO SINGLE ROOT
            local living = opt(ov, "NamePreviewText")
            if living and #rows > 0 then
                set_rect(living, 60, 268, 146, 36)
                living.bgColor, living.fontColor = C_ROW_ALIVE_SAP, C_TEXT_INK
                common.set_ui_text(living, string.format("存活 %d/%d", alive, #rows), "number")
                -- BEGIN SOLO SINGLE ROOT
                if room_ended then common.set_ui_text(living, "房间已结束", "number") end
                -- END SOLO SINGLE ROOT
                vis(living, true)
            end
            style_overlay_close(ov, 273, 268, close_lbl)
            close_lbl.bgColor, close_lbl.fontColor = C_SETTLE_BTN_SEC, C_PLATE_NATIVE
            local hud = vm.hud or {}
            render_standings_table(stage, rows, {
                visible = true,
                -- BEGIN SOLO SINGLE ROOT
                local_room = vm.mode == "solo_room" or hud.mode == "solo_room",
                room_ended = room_ended,
                -- END SOLO SINGLE ROOT
                wins_unknown = hud.wins_unknown == true or (hud.authority == "server" and hud.mode == "friend_duel"),
                empty_text = "当前为单人竞技场模式",
            })
        elseif show_guide then
            place_overlay_primary(ov, -164, 186, 48, "BtnClose", close_lbl)
            common.set_ui_text(ov:GetChild("ModalTitle"), "玩法指引", "title")
            common.set_ui_text(close_lbl, "返回", "button")
            -- Leave plates 4–8 available for the shared back button.
            render_overlay_plate(ov, 1, 0, 5, 574, 224, C_CARD_IDLE, common.ICON_ID.rounded_plate_md)
            render_overlay_plate(ov, 2, -94, 178, 26, 26, C_ORANGE_FLAT, 100005)
            render_overlay_plate(ov, 3, 94, 178, 26, 26, C_ORANGE_FLAT, 100005)
            set_rect(gb, 0, 3, 524, 196)
            if Enum and Enum.TextVerticalAlignment then gb.verticalAlignment = Enum.TextVerticalAlignment.Middle end
            gb.text = table.concat((vm.lobby and vm.lobby.guide_steps) or {}, "\n\n")
        end
    end
end

-- BEGIN SOLO SINGLE ROOT
local function show_phase_blocker(ov)
    vis(ov, true)
    local shield = opt(ov, "ScrimHit")
    set_rect(shield, 0, 0, 1760, 760)
    vis(shield, true)
end

local function open_phase_overlay(ov)
    hide_overlay_plates(ov)
    for _, name in ipairs({"Scrim", "ModalPaper", "ModalHeaderBg", "ModalTitle", "GuideBody",
        "SettingsBody", "NamePreviewText"}) do
        ivis(opt(ov, name), false)
    end
    for _, button in ipairs({"NameCommit", "BtnClose", "BtnConfirm"}) do
        common.set_btn_vis(ov, button, false)
    end
    show_phase_blocker(ov)
end

function M.render_curtain(overlay, coverage, first_paint, keep_page)
    local ov = opt(overlay, "Overlays")
    if not ov then return end
    if first_paint then
        if keep_page then show_phase_blocker(ov) else open_phase_overlay(ov) end
    end
    local h = 380 * math.max(0, math.min(1, coverage))
    for i, name in ipairs({"CurtainTop", "CurtainBottom"}) do
        local plate = opt(ov, name)
        local y = (380 - h / 2) * (i == 1 and 1 or -1)
        set_rect(plate, 0, y, 1760, math.max(1, h))
        vis(plate, h > 0)
    end
end

local PIP_X, PIP_Y = {-44, -44, -44, 0, 44, 44, 44}, {44, 0, -44, 0, 44, 0, -44}
local TIER_PIPS = {{4}, {1, 7}, {1, 4, 7}, {1, 3, 5, 7}, {1, 3, 4, 5, 7}, {1, 2, 3, 5, 6, 7}}

function M.render_tier_unlock(stage, pool, notice, pet_index, settings, elapsed, first_paint)
    local ov = opt(common.get_overlay_stage(stage), "Overlays")
    if not ov then return end
    local pets = pet_index.buckets["t" .. notice.tier]
    local count = math.min(11, #pets)
    local dim_flash = settings.reduce_flash == true or (settings.reduce_flash == nil and settings.screen_shake == false)
    local names
    if first_paint then
        open_phase_overlay(ov)
        local scrim = opt(stage, "ModalScrim")
        common.set_plate_image(scrim, common.ICON_ID.rect, common.hex(T.tier_unlock_scrim, 224))
        set_rect(scrim, 0, 0, 1760, 760)
        vis(scrim, true)
        local title = opt(ov, "ModalTitle")
        set_rect(title, 0, 252, 780, 64)
        pcall(function() title.fontSize = 36; title.enableOutline = true; title.fontColor = C_PLATE_NATIVE end)
        common.set_ui_text(title, string.format("到达第 %d 回合 · %d 阶宠物已解锁！", notice.round, notice.tier), "title")
        vis(title, true)
        local glow = opt(ov, "ModalPaper")
        if glow then
            if glow.SetImage and Enum and Enum.ImageSource then
                glow:SetImage(Enum.ImageSource.StaticReference, 106056)
            end
            if Enum and Enum.ImageType then pcall(function() glow.imageType = Enum.ImageType.Basic end) end
            glow.imageColor = common.hex(T.tier_unlock_glow, dim_flash and 70 or 132)
            set_rect(glow, 0, 32, 276, 276)
            ivis(glow, true)
        end
        local die_rim = opt(ov, "ModalHeaderBg")
        if die_rim then
            common.set_plate_image(die_rim, common.ICON_ID.rounded_plate_md, C_BORDER_BLACK)
            set_rect(die_rim, 0, 32, 180, 180)
            ivis(die_rim, true)
        end
        render_overlay_plate(ov, 1, 0, 32, 166, 166, C_PLATE_NATIVE, common.ICON_ID.small_rounded_square)
        for i, pip in ipairs(TIER_PIPS[notice.tier]) do
            render_overlay_plate(ov, i + 1, PIP_X[pip], 32 + PIP_Y[pip], 28, 28, C_BORDER_BLACK, common.ICON_ID.circle)
        end
        names = {}
        if pool.begin_frame then pool.begin_frame("tier_unlock") else pool.clear_all() end
    end
    local u = math.max(0, math.min(1, elapsed / 0.26))
    local remaining = (1 - u) ^ 2
    local scale = 1 - 0.26 * remaining
    for i = 1, count do
        local a = (i - 1) * 2 * math.pi / count
        local cos, sin, tag = math.cos(a), math.sin(a), "unlock_" .. i
        local pose = {dx = -cos * 48 * remaining, dy = -sin * 32 * remaining, scaleX = scale, scaleY = scale}
        if first_paint then
            local pet = pets[i]
            pose.scale = 1.14
            pool.place(tag, pet.art_id, pet.art_kind, cos * 228, 32 + sin * 146, pose)
            names[i] = pet.name
        elseif pool.pose then
            pool.pose(tag, pose)
        end
    end
    if first_paint then
        if pool.end_frame then pool.end_frame() end
        local caption = opt(ov, "GuideBody")
        set_rect(caption, 0, -168, 880, 56)
        caption.bgColor, caption.fontColor = C_CLEAR, C_TIER_CAPTION
        if Enum and Enum.TextHorizontalAlignment then caption.horizontalAlignment = Enum.TextHorizontalAlignment.Middle end
        common.set_ui_text(caption, table.concat(names, " · "), "title")
        vis(caption, true)
        local done = name_button(ov, "BtnClose", {0, -250, 232, 58}, "继续经营", true)
        pcall(function() done.fontSize = 24 end)
        place_overlay_primary(ov, -250, 232, 58, "BtnClose", done)
    end
end
-- END SOLO SINGLE ROOT

function M.render_battle_menu(stage, vm, single_root)
    local s2 = common.get_overlay_stage(stage)
    local menu = s2 and opt(s2, "BattleMenu")
    if not menu then return end
    local show = vm.battle_menu_open == true and vm.active_overlay == nil
    vis(menu, show)
    -- BEGIN SOLO SINGLE ROOT
    if show and single_root then
        local in_battle = vm.screen == "battle"
        local rows = in_battle and (vm.can_continue and 3 or 2) or 2
        opt(menu, "MenuBg"):SetSizeDelta(256, 24 + 56 * rows)
        common.set_btn_vis(menu, "BtnBattleReplay", in_battle)
        common.set_btn_vis(menu, "BtnMatchAbandon", vm.can_continue)
        if in_battle then
            common.set_btn_rect(menu, "BtnBattleReplay", 0, rows == 3 and 56 or 28, 224, 48)
            opt(menu, "BtnBattleReplayLabel"):SetAnchoredPosition(13, rows == 3 and 56 or 28)
            opt(menu, "BtnBattleReplayIcon"):SetAnchoredPosition(-55, rows == 3 and 56 or 28)
        end
        local lobby_y = not in_battle and 28 or rows == 3 and 0 or -28
        common.set_btn_rect(menu, "BtnBattleLobby", 0, lobby_y, 224, 48)
        opt(menu, "BtnBattleLobbyLabel"):SetAnchoredPosition(13, lobby_y)
        opt(menu, "BtnBattleLobbyIcon"):SetAnchoredPosition(-55, lobby_y)
        common.set_btn_rect(menu, "BtnMatchAbandon", 0, in_battle and -56 or -28, 224, 48)
    end
    -- END SOLO SINGLE ROOT
end

function M.wire_overlay_hits(stage, hooks)
    local s2 = common.get_overlay_stage(stage)
    if not s2 or not hooks then return nil end
    local on_node_click = hooks.on_node_click
    local function click(path, ...)
        on_node_click(common.find_overlay_child(stage, path), path, ...)
    end
    local bind_ev = hooks.bind_ev
    local CLICK = hooks.CLICK
    local DOWN = hooks.DOWN

    -- Settlement
    click("SettlementFront/BtnReplayHit", hooks.on_settlement_replay)
    click("SettlementFront/BtnNextRoundHit", hooks.on_settlement_next, nil, hooks.can_settlement_next)
    click("SettlementFront/BtnFastForwardHit", hooks.on_settlement_fast_forward, nil, hooks.can_settlement_next)
    click("SettlementFront/BtnToLobbyHit", hooks.on_settlement_menu or hooks.on_return_lobby)

    -- Battle Menu (Group 2)
    click("BattleMenu/BtnBattleReplayHit", hooks.on_battle_replay)
    click("BattleMenu/BtnBattleLobbyHit", hooks.on_return_lobby)
    -- BEGIN SOLO SINGLE ROOT
    if hooks.on_match_abandon then click("BattleMenu/BtnMatchAbandonHit", hooks.on_match_abandon) end
    -- END SOLO SINGLE ROOT

    -- Petpedia Codex
    local function codex_hit(group, name, callback)
        local path = "PetpediaFront/" .. group .. "/" .. name
        local node = common.find_overlay_child(stage, path)
        if not node and s2 == stage then node = common.find_overlay_child(stage, "PetpediaFront/" .. name) end
        on_node_click(node, path, callback)
    end
    codex_hit("CodexTabs", "BtnCloseHit", hooks.on_codex_close)
    -- BEGIN SOLO SINGLE ROOT
    if hooks.on_compendium_section then
        for i = 1, 7 do
            local section = i == 7 and "special" or ("tier_" .. i)
            codex_hit("CodexTabs", "Section" .. i .. "Hit", function() hooks.on_compendium_section(section) end)
        end
        for i = 1, 10 do
            codex_hit("CodexGrid", "CardHit" .. i, function() hooks.on_compendium_slot("pet", i) end)
        end
        for i = 1, 5 do
            codex_hit("CodexGrid", "FoodHit" .. i, function() hooks.on_compendium_slot("food", i) end)
        end
    else
    -- END SOLO SINGLE ROOT
    local codex_tabs = {
        {"All", "all"}, {"Pets", "pets"}, {"Rare", "rare"},
        {"Tokens", "tokens"}, {"Foods", "foods"}, {"Perks", "perks"},
    }
    for _, t in ipairs(codex_tabs) do
        codex_hit("CodexTabs", "Tab" .. t[1] .. "Hit", function()
            hooks.on_codex_tab(t[2])
        end)
    end
    for tier = 0, 6 do
        codex_hit("CodexTabs", "TierDie" .. tier .. "Hit", function()
            hooks.on_codex_tier(tier)
        end)
    end
    codex_hit("CodexGrid", "BtnPrevPageHit", hooks.on_codex_prev_page)
    codex_hit("CodexGrid", "BtnNextPageHit", hooks.on_codex_next_page)
    for i = 1, petpedia.PAGE_SIZE do
        codex_hit("CodexGrid", "CardHit" .. i, function()
            hooks.on_codex_card(i)
        end)
    end
    -- BEGIN SOLO SINGLE ROOT
    for i = petpedia.PAGE_SIZE + 1, petpedia.TIER_PAGE_SIZE do
        if common.find_overlay_child(stage, "PetpediaFront/CodexGrid/CardHit" .. i) then
            codex_hit("CodexGrid", "CardHit" .. i, function() hooks.on_codex_card(i) end)
        end
    end
    -- END SOLO SINGLE ROOT
    for i = 1, 3 do
        codex_hit("CodexGrid", "Lv" .. i .. "Hit", function()
            hooks.on_codex_level(i)
        end)
    end
    -- BEGIN SOLO SINGLE ROOT
    end
    -- END SOLO SINGLE ROOT

    -- Overlays (Scrim, Confirm/Close DOWN guards, NameCommit and 6 Word/Settings slots)
    for _, hit in ipairs({
        {"Overlays/ScrimHit", CLICK, hooks.on_scrim_click},
        {"Overlays/BtnConfirmHit", DOWN, hooks.on_confirm_down},
        {"Overlays/BtnCloseHit", DOWN, hooks.on_close_down},
    }) do
        bind_ev(common.find_overlay_child(stage, hit[1]), hit[2], hit[3], hit[1])
    end
    click("Overlays/NameCommitHit", nil, hooks.on_name_commit)
    click("Overlays/SettingsBody/ToggleSoundHit", hooks.on_toggle_sound, hooks.on_name_word("prefix", 1))
    click("Overlays/SettingsBody/ToggleShakeHit", hooks.on_toggle_shake, hooks.on_name_word("suffix", 1))
    click("Overlays/SettingsBody/ToggleFlashHit", hooks.on_toggle_flash, hooks.on_name_word("prefix", 3))
    click("Overlays/SettingsBody/ToggleSpeedHit", hooks.on_toggle_speed, hooks.on_name_word("prefix", 2))
    click("Overlays/SettingsBody/ToggleTipsHit", hooks.on_toggle_tips, hooks.on_name_word("suffix", 2))
    click("Overlays/SettingsBody/ToggleExtraHit", hooks.on_toggle_extra, hooks.on_name_word("suffix", 3))

    return s2
end

return M
