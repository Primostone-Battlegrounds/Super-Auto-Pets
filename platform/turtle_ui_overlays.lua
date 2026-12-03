-- Lobby, Settlement, Petpedia Codex, and Settings/Standings/Guide/Exit/Confirm Overlay renderers.
local common = require("turtle_ui_common")
local petpedia = require("turtle_petpedia")

local M = {}

local LOBBY_MASCOTS = {"turtle", "otter", "penguin"}
local C_TAB_ACTIVE = common.hex("#6F4020")
local C_TAB_IDLE = common.hex("#F5DFB0")
local C_TEXT_WOOD = common.hex("#FFF6E0")
local C_TEXT_INK = common.hex("#3A2010")
local C_CARD_SEL = common.hex("#FFE084")
local C_CARD_IDLE = common.hex("#F5DFB0")
local C_BTN_PRIMARY = common.hex("#4C9346")
local C_BTN_HONEY = common.hex("#D89128")
local C_BTN_WALNUT = common.hex("#6F4020")
local C_BTN_WALNUT_LIGHT = common.hex("#7C4825")
local C_BTN_DANGER = common.hex("#A84436")
local C_BTN_DISABLED = common.hex("#8A7869")
local C_TEXT_MUTED = common.hex("#6A4B35")
local C_WIN = common.hex("#4C9346")
local C_LOSS = common.hex("#A84436")
local C_DRAW = common.hex("#B57424")

local EXIT_SOLO_TEXT = "确定要退出《小动物自走棋》并结束当前千星关卡吗？\n\n点击「确认退出」将直接触发千星官方退出结算流程；也可随时按 ESC 键退出。"
local EXIT_MULTI_TEXT = "当前为多人房间，直接结束关卡会影响其他玩家。\n\n"
    .. "• 电脑端：按左上角 ESC 键 → 选择「退出奇域」\n"
    .. "• 手机 / 平板端：点击左上角菜单图标 → 选择「退出奇域」"
local CONFIRM_LOBBY_TEXT = "当前对局进度已自动保留，随时可在大厅点击「继续对局」回到本轮。\n确定要返回大厅吗？"
local CONFIRM_LOBBY_ENDED_TEXT = "本局已结束，返回大厅后可开启新一局（返回前仍可点击「回看最后一战」）。\n确定要返回大厅吗？"
local MODE_INTROS = {
    arena = {title = "单人竞技场 · 玩法速览", cta = "开始配队",
        body = "• 目标：先赢下 10 场即夺冠！开局 5 颗心，输一轮扣 1 颗（平局不扣）。\n"
            .. "• 玩法：每轮 10 金币买宠买食，拖同种动物合体升至 3 级，点「出战!」自动交锋。\n"
            .. "• 进阶：每 2 轮解锁更高阶动物；点击动物可查看衍生物说明，设置中可关闭此提示。"},
    solo_room = {title = "八人吃鸡 · 玩法速览", cta = "加入混战",
        body = "• 目标：1 名玩家 + 7 名 AI 真实经营同场混战，存活到最后成为第 1 名即可吃鸡！\n"
            .. "• 玩法：每轮两两交锋，战败扣心归零淘汰；点顶栏「战况」随时看 8 人排名与血量。\n"
            .. "• 提示：完整 Turtle 图鉴 106 项全开放，点「出战!」即刻开战无需等待。"},
    friend_duel = {title = "好友 1v1 · 玩法速览", cta = "开始对决",
        body = "• 目标：与好友真人实时对决，把对方 5 颗心打空即获胜！\n"
            .. "• 玩法：倒计时内各自买宠配队，点「出战!」锁定后双方同步交锋（平局不扣心）。\n"
            .. "• 提示：双方均点击「好友 1v1」确认准备后开局，随时可针对对手阵容调整站位。"},
}

local AUDIO_MODE_LABELS = {
    all = "音频：全开（音乐+音效）",
    sfx = "音频：仅音效（关音乐）",
    mute = "音频：静音",
}

function M.render_lobby(stage, pool, vm, clock, online_lb, unavailable_message)
    local base, front = stage:GetChild("LobbyBase"), stage:GetChild("LobbyFront")
    common.set_vis(base, true); common.set_vis(front, true)

    local lb = vm.lobby or {}
    local has_friend = lb.friend_duel == true
    local ol = has_friend and online_lb and online_lb.connected and online_lb or nil
    front:GetChild("BtnCodexLabel").text = "动物图鉴"
    local sub = front:GetChild("Subtitle")
    if sub then
        sub.text = (ol and (ol.synced or (ol.feedback_text and ol.feedback_text ~= "")))
            and (ol.status_text or "正在连接千星关卡") or "轻松构筑你的动物梦之队"
    end
    -- Solo 8-seat room is always immediately playable locally.
    local room_lbl, room_bg = front:GetChild("BtnRoomLabel"), front:GetChild("BtnRoomBg")
    room_lbl.text = "开始对局 · 八人吃鸡"
    room_bg.imageColor = C_BTN_PRIMARY

    if has_friend then
        local duel_lbl = common.opt_child(front, "BtnDuelLabel")
        local duel_bg = common.opt_child(front, "BtnDuelBg")
        if duel_lbl then
            local duel_busy = ol and ((ol.start_pending and ol.pending_mode == "friend_duel")
                or ((ol.starting or ol.ending) and (ol.mode == "friend_duel" or ol.mode == nil)))
            local duel_col
            if ol and ol.friend_ready then
                duel_lbl.text, duel_col = "等待好友准备…", C_BTN_HONEY
            elseif duel_busy or (ol and (ol.start_pending or ol.starting or ol.ending)) then
                duel_lbl.text, duel_col = ol.ending and "正在清理对局…" or "正在进入 1v1…", C_BTN_WALNUT
            else
                duel_lbl.text, duel_col = "好友 1v1", C_BTN_WALNUT_LIGHT
            end
            if duel_bg then duel_bg.imageColor = duel_col else duel_lbl.bgColor = duel_col end
        end
    end

    -- Dynamic Continue button: hidden when no active match & not pending, symmetrically centering Arena & Duel
    local cancel_start = ol and not ol.cancel_pending and (
        (ol.friend_ready and not ol.pending)
        or (not lb.can_continue and (ol.can_cancel_start == true
            or (ol.can_cancel_start == nil and ((ol.starting and ol.participant == 1) or ol.start_pending))))
    )
    local show_cont = lb.can_continue == true or cancel_start or (ol and ol.can_resume == true)
    local show_leave = lb.can_continue == true or (ol and ol.phase == 2 and ol.participant == 1)
    common.set_btn_vis(front, "BtnContinue", show_cont)
    common.set_btn_vis(front, "BtnAbandon", show_leave and not (ol and (ol.pending or ol.ending)))
    if has_friend then
        common.set_btn_pos(front, "BtnArena", show_cont and -290 or -170, -202)
        common.set_btn_pos(front, "BtnDuel", show_cont and 0 or 170, -202)
    else
        common.set_btn_pos(front, "BtnArena", show_cont and -170 or 0, -202)
    end
    if show_cont then
        common.set_btn_pos(front, "BtnContinue", has_friend and 290 or 170, -202)
        if cancel_start then
            front:GetChild("BtnContinueBg").imageColor = C_BTN_DANGER
            front:GetChild("BtnContinueLabel").text = ol.friend_ready and "取消准备" or "取消开局"
        else
            front:GetChild("BtnContinueBg").imageColor = C_BTN_HONEY
            front:GetChild("BtnContinueLabel").text = "继续对局"
        end
    end

    local tip_text = (has_friend and not ol and unavailable_message) or lb.tip
        or "欢迎来到小动物自走棋，选择模式开启你的动物梦之队之旅！"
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
            tip_text = string.format("千星房间在线 %d 人 · 单人模式随时畅玩", ol.present or 0)
        end
    end
    front:GetChild("LobbyTip").text = tip_text

    if pool.begin_frame then pool.begin_frame("lobby") else pool.clear_all() end
    local t = clock or 0
    for i = 1, 3 do
        local x, y = common.COORDS.lobby_mascot_x[i], common.COORDS.lobby_mascot_y
        local phase = t * 3.2 + i * 1.4
        pool.place("mascot_" .. i, LOBBY_MASCOTS[i], "pet", x, y, {
            scale = 2.40, mirrored = i == 3, dy = 3.5 * math.sin(phase),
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

local function format_standings_pair(rows, _view)
    local left, right = {}, {}
    for i, r in ipairs(rows or {}) do
        local mark = r.is_self and "★ " or ""
        local wins = r.wins or 0
        local wins_text = string.format("%d胜", wins)
        local state = r.place == 1 and string.format("冠军 · %d命", r.lives or 0)
            or ((r.active or (r.lives or 0) > 0) and string.format("%d命·%s", r.lives or 0, wins_text) or "已淘汰")
        local line = string.format("#%d %s%s · %s", r.rank or i, mark, r.name or "", state)
        if i <= 4 then left[#left + 1] = line else right[#right + 1] = line end
    end
    return table.concat(left, "\n"), table.concat(right, "\n")
end

function M.render_settlement(stage, pool, vm)
    local base, front = stage:GetChild("SettlementBase"), stage:GetChild("SettlementFront")
    common.set_vis(base, true); common.set_vis(front, true)

    local s = vm.settlement
    if not s then return end
    local mode_lbl = s.mode == "arena" and "单人竞技场" or s.mode == "friend_duel" and "好友 1v1" or "八人吃鸡锦标赛"
    local place_lbl = s.place and string.format(" · 第 %d 名", s.place) or string.format(" · 第 %d 轮", s.round or 1)
    front:GetChild("ModeBadge").text = mode_lbl .. place_lbl

    local title_node = front:GetChild("ResultTitle")
    title_node.text = s.final_title or s.outcome_label or "对局结算"
    pcall(function()
        title_node.fontColor = (s.victory or s.outcome == "win") and C_WIN
            or (s.outcome == "loss" and C_LOSS or C_DRAW)
    end)

    -- Graphical Stats Ribbon: Trophy + Wins/Place | 5 Crimson/Grey Hearts | Hourglass + Dynamic Showcase Heading
    local win_val = stage:GetChild("WinVal")
    win_val:SetAnchoredPosition(-196, 122); win_val:SetSizeDelta(78, 39)
    win_val.fontColor = C_TEXT_INK
    if s.mode == "solo_room" and s.place and (s.ended or s.is_final or (not s.wins_unknown and (s.wins or 0) == 0)) then
        win_val.text = string.format("第 %d 名", s.place)
    elseif s.wins_unknown then
        win_val.text = "—"
    else
        win_val.text = s.max_wins and string.format("%d / %d", s.wins or 0, s.max_wins)
            or string.format("%d 胜", s.wins or 0)
    end
    common.set_img_vis(win_val, true)

    local lives = s.lives or 0
    for i = 1, common.LIFE_HEART_SLOTS do
        common.set_life_heart(stage, i, i <= lives, -64 + (i - 1) * 32, 122, 26)
    end
    local summary = stage:GetChild("Summary")
    local width = vm.team_name and 280 or 182
    summary:SetAnchoredPosition(145 + width / 2, 122); summary:SetSizeDelta(width, 36)
    summary.fontColor = C_TEXT_MUTED
    local showcase_lbl = vm.team_name or (s.victory and "夺冠阵容" or (s.ended and "淘汰阵容" or "本轮阵容"))
    summary.text = string.format("第 %d 轮 · %s", s.round or 1, showcase_lbl)
    common.set_img_vis(summary, true)

    local self_bg = front:GetChild("SelfRowBg")
    local rl, rr = front:GetChild("RanksLeft"), front:GetChild("RanksRight")
    if s.standings and #s.standings > 0 then
        rl:SetAnchoredPosition(-184, -112); rl:SetSizeDelta(344, 112)
        common.set_img_vis(rr, true)
        local r_left, r_right = format_standings_pair(s.standings, s)
        rl.text, rr.text = r_left, r_right
        local self_idx = nil
        for i, r in ipairs(s.standings) do if r.is_self then self_idx = i; break end end
        if self_idx and self_bg then
            local col_x = (self_idx <= 4 and -184 or 184) - 2
            local row_in_col = self_idx <= 4 and self_idx or (self_idx - 4)
            local total_in_col = self_idx <= 4 and math.min(4, #s.standings) or math.max(1, #s.standings - 4)
            local line_h = 19.2
            local top_y = -112 + ((total_in_col - 1) * line_h) / 2
            self_bg:SetAnchoredPosition(col_x, top_y - (row_in_col - 1) * line_h)
            common.set_img_vis(self_bg, true)
        elseif self_bg then
            common.set_img_vis(self_bg, false)
        end
    else
        -- Solo Arena: no plain-text stats dump; single concise encouragement line
        common.set_img_vis(self_bg, false); common.set_img_vis(rr, false)
        rl:SetAnchoredPosition(0, -112); rl:SetSizeDelta(680, 64)
        local remain = math.max(1, (s.max_wins or 10) - (s.wins or 0))
        rl.text = s.victory and "十胜封王！点击下方「再来一局」开启新一轮挑战！"
            or s.ended and "本轮征程已结束，点击「再来一局」重新组建动物梦之队！"
            or string.format("距离十胜夺冠还差 %d 场胜利，点击「进入下一轮」继续强化阵容！", remain)
        rr.text = ""
    end

    local next_lbl
    if s.authority == "server" then
        next_lbl = s.ended and "返回大厅" or (s.can_next_round and "确认下一轮" or "等待下一轮")
    else
        next_lbl = s.can_next_round and "进入下一轮" or (s.can_fast_forward and "快进终局" or "再来一局")
    end
    front:GetChild("BtnNextRoundLabel").text = next_lbl
    front:GetChild("BtnReplayBg").imageColor = s.can_replay_battle and C_BTN_WALNUT or C_BTN_DISABLED

    -- Prevent duplicate "返回大厅" buttons on ended server matches
    local hide_dup_lobby = (s.authority == "server" and s.ended == true)
    common.set_btn_vis(front, "BtnToLobby", not hide_dup_lobby)
    if hide_dup_lobby then
        common.set_btn_pos(front, "BtnReplay", -136, -220)
        common.set_btn_pos(front, "BtnNextRound", 136, -220)
    else
        common.set_btn_pos(front, "BtnReplay", -248, -220)
        common.set_btn_pos(front, "BtnNextRound", 0, -220)
        common.set_btn_pos(front, "BtnToLobby", 248, -220)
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
    {name = "TabPets", cat = "pets", label = "宠物"}, {name = "TabRare", cat = "rare", label = "树懒"},
    {name = "TabTokens", cat = "tokens", label = "召唤"}, {name = "TabFoods", cat = "foods", label = "食物"},
    {name = "TabPerks", cat = "perks", label = "装备"},
}

function M.render_petpedia(stage, pool, vm)
    local base, front = stage:GetChild("PetpediaBase"), stage:GetChild("PetpediaFront")
    common.set_vis(base, true); common.set_vis(front, true)

    local ped = vm.petpedia
    if not ped then return end
    local c = ped.counts or {}
    front:GetChild("Counts").text = string.format(
        "%d宠物 · %d树懒 · %d召唤 · %d食物 · %d装备",
        c.pets or 60, c.rare or 1, c.tokens or 7, c.foods or 27, c.perks or 11
    )
    for _, t in ipairs(TAB_META) do
        local lbl = common.opt_child(front, t.name .. "Label")
        if lbl then
            local active = ped.category == t.cat
            lbl.text = string.format("%s (%d)", t.label, c[t.cat] or 0)
            pcall(function()
                lbl.bgColor = active and C_TAB_ACTIVE or C_TAB_IDLE
                lbl.fontColor = active and C_TEXT_WOOD or C_TEXT_INK
            end)
        end
    end

    local tier_lbl, tier_hit = front:GetChild("BtnTierFilterLabel"), front:GetChild("BtnTierFilterHit")
    local show_tier = ped.category == "pets"
    common.set_img_vis(tier_lbl, show_tier)
    if tier_hit then tier_hit:SetActive(show_tier) end
    if show_tier then
        local tv = ped.tier or 0
        tier_lbl.text = tv == 0 and "全部阶位" or string.format("★%d", tv)
    end

    if pool.begin_frame then pool.begin_frame("petpedia") else pool.clear_all() end
    local items = ped.items or {}
    local sel = ped.selected or items[1]
    for i = 1, 6 do
        local it = items[i]
        local card, lbl, hit_area = base:GetChild("Card" .. i), front:GetChild("CardLabel" .. i), front:GetChild("CardHit" .. i)
        local on = it ~= nil
        common.set_img_vis(card, on); common.set_img_vis(lbl, on); hit_area:SetActive(on)
        if on then
            card.imageColor = (sel and sel.id == it.id) and C_CARD_SEL or C_CARD_IDLE
            local stat_str = it.attack and string.format(" %d/%d", it.attack, it.health) or ""
            lbl.text = (it.name or it.id) .. stat_str
            pool.place("codex_" .. i, it.art_id or it.id, it.art_kind,
                common.COORDS.codex_grid_x[i], common.COORDS.codex_grid_y[i] + 18, {scale = 1.95, mirrored = false})
        end
    end
    front:GetChild("PageInfo").text = string.format("第 %d / %d 页", ped.page or 1, ped.total_pages or 1)

    if sel then
        front:GetChild("DetailHeader").text = sel.name or ""
        local t_txt, t_col = common.tier_badge_info(sel.tier, sel.entry_kind or sel.kind, sel.generated, sel.rare)
        local has_cost = sel.cost ~= nil
        local tbg, tval = common.opt_child(front, "DetailTierBg"), common.opt_child(front, "DetailTierVal")
        local cico, cval = common.opt_child(front, "DetailCoinIcon"), common.opt_child(front, "DetailCoinVal")
        local tx = has_cost and 378 or 456
        if tbg then tbg:SetAnchoredPosition(tx, 208); tbg.imageColor = t_col; common.set_img_vis(tbg, true) end
        if tval then tval:SetAnchoredPosition(tx, 208); tval.text = t_txt; common.set_img_vis(tval, true) end
        if cico then common.set_img_vis(cico, has_cost) end
        if cval then common.set_img_vis(cval, has_cost); if has_cost then cval.text = tostring(sel.cost) end end
        local stat_part = sel.attack and string.format("攻 %d / 命 %d · ", sel.attack, sel.health) or ""
        front:GetChild("DetailStats").text = stat_part .. (sel.trigger_label or "")
        local d1 = sel.desc_lv1 or ""
        local d2, d3 = sel.desc_lv2 or d1, sel.desc_lv3 or sel.desc_lv2 or d1
        local body = (d1 == d2 and d2 == d3) and ("效果：" .. d1) or string.format("Lv1：%s\nLv2：%s\nLv3：%s", d1, d2, d3)
        local kw = sel.keyword_hint or petpedia.keyword_hint_for(sel)
        if kw and kw ~= "" then body = body .. "\n" .. kw end
        front:GetChild("DetailSkills").text = body
        pool.place("codex_preview", sel.art_id or sel.id, sel.art_kind,
            common.COORDS.codex_preview_x, common.COORDS.codex_preview_y, {scale = 2.85, mirrored = false})
    end
    if pool.end_frame then pool.end_frame() end
end

local NAME_WORDS = {
    {"ToggleSound", "ToggleShake"}, {"ToggleSpeed", "ToggleTips"},
}
local SETTINGS_BUTTONS = {"ToggleSound", "ToggleShake", "ToggleSpeed", "ToggleTips"}
local C_MODAL_TEXT = common.hex("#FFFDF5")

local function style_choice(parent, key, text, selected)
    local label = parent:GetChild(key .. "Label")
    label.text, label.fontColor = text, C_TEXT_INK
    label.bgColor = selected and C_CARD_SEL or C_CARD_IDLE
end

local function size_button(parent, key, w, h)
    parent:GetChild(key .. "Label"):SetSizeDelta(w, h)
    parent:GetChild(key .. "Hit"):SetSizeDelta(w, h)
end

local function render_team_name(ov, picker, busy)
    local sb = ov:GetChild("SettingsBody")
    common.set_vis(sb, true)
    common.set_vis(ov:GetChild("StandingsBody"), false)
    common.set_vis(ov:GetChild("GuideBody"), false)
    for row, buttons in ipairs(NAME_WORDS) do
        local y = 79 - (row - 1) * 58
        local prefix, suffix = picker.prefixes[row], picker.suffixes[row]
        size_button(sb, buttons[1], 186, 48)
        size_button(sb, buttons[2], 186, 48)
        common.set_btn_pos(sb, buttons[1], -118, y)
        common.set_btn_pos(sb, buttons[2], 118, y)
        style_choice(sb, buttons[1], prefix.text, picker.prefixId == prefix.id)
        style_choice(sb, buttons[2], suffix.text, picker.suffixId == suffix.id)
    end
    local prefix, suffix = picker.prefixes[3], picker.suffixes[3]
    common.set_btn_vis(ov, "BtnClose", true)
    common.set_btn_vis(ov, "BtnConfirm", true)
    common.set_btn_pos(ov, "BtnClose", -118, -25)
    common.set_btn_pos(ov, "BtnConfirm", 118, -25)
    style_choice(ov, "BtnClose", prefix.text, picker.prefixId == prefix.id)
    style_choice(ov, "BtnConfirm", suffix.text, picker.suffixId == suffix.id)
    ov:GetChild("ModalTitle").text = picker.preview
        or (picker.timed and "各选一个词 · 超时沿用席位名" or "给队伍起名")
    local commit = ov:GetChild("NameCommitLabel")
    local available = picker.preview ~= nil and not busy
    commit.text = busy and "等待就绪确认…" or ((picker.retry or picker.submission) and "重试出战" or "确认并出战")
    commit.bgColor = available and C_BTN_PRIMARY or C_BTN_DISABLED
    ov:GetChild("NameCommitHit"):SetActive(available)
end

function M.render_overlays(stage, vm, standings_open, online_lb)
    local ov = stage:GetChild("Overlays")
    local picker = vm.team_name_picker
    common.set_btn_vis(ov, "NameCommit", picker ~= nil)
    if picker then
        common.set_vis(ov, true)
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
    local mi_key = (vm.overlays and vm.overlays.mode_intro) or vm.mode_intro_open
    local mi = (not show_settings) and (not show_confirm) and (not show_exit) and (not show_guide) and (not show_standings) and mi_key and MODE_INTROS[mi_key] or nil
    local any = show_settings or show_confirm or show_exit or show_guide or show_standings or (mi ~= nil)
    common.set_vis(ov, any)
    if not any then return end

    local sb, st, gb = ov:GetChild("SettingsBody"), ov:GetChild("StandingsBody"), ov:GetChild("GuideBody")
    common.set_vis(sb, show_settings); common.set_vis(st, show_standings)
    common.set_vis(gb, show_guide or show_exit or show_confirm or (mi ~= nil))

    local close_lbl, confirm_lbl = ov:GetChild("BtnCloseLabel"), ov:GetChild("BtnConfirmLabel")
    close_lbl.bgColor, close_lbl.fontColor = C_BTN_PRIMARY, C_MODAL_TEXT
    confirm_lbl.bgColor, confirm_lbl.fontColor = C_BTN_DANGER, C_MODAL_TEXT
    local is_multi = online_lb and online_lb.connected and (online_lb.present or 0) > 1
    local show_solo_exit = show_exit and not is_multi
    common.set_btn_vis(ov, "BtnConfirm", show_confirm or show_solo_exit)
    if show_abandon then
        common.set_btn_pos(ov, "BtnClose", -118, -162); common.set_btn_pos(ov, "BtnConfirm", 118, -162)
        ov:GetChild("ModalTitle").text = "放弃本局"
        gb.text = abandon.target and "放弃当前进度并开始新的一局？" or "确认放弃后，就不能继续当前对局。"
        close_lbl.text = "保留本局"
        local cl = common.opt_child(ov, "BtnConfirmLabel")
        if cl then cl.text = "确认放弃" end
        return "abandon", abandon
    elseif show_confirm then
        local ended_settle = vm.screen == "settlement" and vm.settlement and vm.settlement.ended == true
        common.set_btn_pos(ov, "BtnClose", -118, -162); common.set_btn_pos(ov, "BtnConfirm", 118, -162)
        ov:GetChild("ModalTitle").text = "返回大厅"
        gb.text = ended_settle and CONFIRM_LOBBY_ENDED_TEXT or CONFIRM_LOBBY_TEXT
        close_lbl.text = ended_settle and "留在结算" or "继续游玩"
        local cl = common.opt_child(ov, "BtnConfirmLabel")
        if cl then cl.text = "返回大厅" end
        return "lobby"
    elseif show_solo_exit then
        common.set_btn_pos(ov, "BtnClose", -118, -162); common.set_btn_pos(ov, "BtnConfirm", 118, -162)
        local eq = vm.exit_qualification
        ov:GetChild("ModalTitle").text = (eq and eq.early_exit) and "提前退出提示" or "退出游戏"
        gb.text = (eq and eq.warning_text) or EXIT_SOLO_TEXT
        close_lbl.text = "留在这里"
        local cl = common.opt_child(ov, "BtnConfirmLabel")
        if cl then cl.text = "确认退出" end
        return "exit"
    else
        common.set_btn_pos(ov, "BtnClose", 0, -162)
        if show_settings then
            for i, key in ipairs(SETTINGS_BUTTONS) do
                size_button(sb, key, 420, 44)
                common.set_btn_pos(sb, key, 0, 150 - 60 * i)
                local label = sb:GetChild(key .. "Label")
                label.bgColor = i == 3 and C_CARD_IDLE or C_BTN_WALNUT
                label.fontColor = i == 3 and C_TEXT_INK or C_TEXT_WOOD
            end
            ov:GetChild("ModalTitle").text, close_lbl.text = "游戏设置", "返回"
            local cfg = vm.settings or {}
            local am = cfg.audio_mode or (cfg.sound_enabled == false and "mute" or (cfg.bgm_enabled == false and "sfx" or "all"))
            sb:GetChild("ToggleSoundLabel").text = AUDIO_MODE_LABELS[am] or AUDIO_MODE_LABELS.all
            sb:GetChild("ToggleShakeLabel").text = "战斗震屏：" .. (cfg.screen_shake and "开启" or "关闭")
            sb:GetChild("ToggleSpeedLabel").text = "默认战斗倍速：" .. tostring(cfg.default_speed or 1) .. "x"
            sb:GetChild("ToggleTipsLabel").text = "新手玩法提示：" .. (cfg.beginner_tips and "开启" or "关闭")
        elseif show_exit then
            ov:GetChild("ModalTitle").text, gb.text, close_lbl.text = "退出游戏", EXIT_MULTI_TEXT, "知道了"
        elseif show_standings then
            ov:GetChild("ModalTitle").text, close_lbl.text = "本局实时榜单", "返回"
            local left, right = format_standings_pair(vm.standings, vm.hud)
            st:GetChild("ColLeft").text, st:GetChild("ColRight").text = left ~= "" and left or "当前为单人竞技场模式", right
        elseif show_guide then
            ov:GetChild("ModalTitle").text, close_lbl.text = "《小动物自走棋》快速上手", "返回"
            gb.text = table.concat((vm.lobby and vm.lobby.guide_steps) or {}, "\n\n")
        elseif mi then
            ov:GetChild("ModalTitle").text, gb.text, close_lbl.text = mi.title, mi.body, mi.cta
        end
    end
end

return M
