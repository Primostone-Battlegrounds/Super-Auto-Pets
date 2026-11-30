-- Lobby, Settlement, Petpedia Codex, and Settings/Standings/Guide Overlay renderers.
local common = require("turtle_ui_common")

local M = {}

local LOBBY_MASCOTS = {"turtle", "otter", "penguin"}
local C_TAB_ACTIVE = common.hex("#4B2814")
local C_TAB_IDLE = common.hex("#FBE7BF")
local C_TEXT_CREAM = common.hex("#FFFDF5")
local C_TEXT_INK = common.hex("#331D10")
local C_CARD_SEL = common.hex("#FFE084")
local C_CARD_IDLE = common.hex("#FBE7BF")
local C_BTN_EMERALD = common.hex("#39AD4B")
local C_BTN_WALNUT = common.hex("#7A4624")
local C_BTN_DISABLED = common.hex("#7A685C")
local C_WIN = common.hex("#2F9B43")
local C_LOSS = common.hex("#C83B4B")
local C_DRAW = common.hex("#B57424")

function M.render_lobby(stage, pool, vm, clock, online_lb)
    local base = stage:GetChild("LobbyBase")
    local front = stage:GetChild("LobbyFront")
    common.set_vis(base, true)
    common.set_vis(front, true)

    local lb = vm.lobby or {}
    local ol = online_lb and online_lb.connected and online_lb or nil
    front:GetChild("PackTag").text = string.format("龟龟经典包 · %d 项", lb.petpedia_total or 106)
    front:GetChild("BtnCodexLabel").text = string.format("动物图鉴 · %d", lb.petpedia_total or 106)
    local sub = front:GetChild("Subtitle")
    if sub then
        sub.text = (ol and (ol.synced or (ol.feedback_text and ol.feedback_text ~= "")))
            and (ol.status_text or "正在连接千星关卡") or "Turtle Pack · 轻松构筑你的动物梦之队"
    end
    local room_lbl, room_bg = front:GetChild("BtnRoomLabel"), front:GetChild("BtnRoomBg")
    if ol and ol.pending then
        room_lbl.text = "正在请求开局…"
        room_bg.imageColor = C_BTN_WALNUT
    elseif ol and ol.confirm_fill then
        room_lbl.text = "确认机器人补位 · 开局"
        room_bg.imageColor = common.hex("#EBB036")
    else
        room_lbl.text = "开始对局 · 八人吃鸡"
        room_bg.imageColor = C_BTN_EMERALD
    end
    if ol and ol.pending then
        front:GetChild("BtnContinueBg").imageColor = C_BTN_WALNUT
        front:GetChild("BtnContinueLabel").text = "取消等待"
    else
        front:GetChild("BtnContinueBg").imageColor = lb.can_continue and C_BTN_EMERALD or C_BTN_DISABLED
        front:GetChild("BtnContinueLabel").text = lb.can_continue and "继续对局" or "暂无对局"
    end
    local tip_text = lb.tip or "推荐从单人竞技场熟悉 Turtle Pack，再挑战好友 1v1 或八人吃鸡！"
    if ol then
        if ol.feedback_text and ol.feedback_text ~= "" then
            tip_text = ol.feedback_text
        elseif ol.synced and ol.needs_fill_confirm then
            tip_text = string.format("在线 %d 人（%d 人加载中）· 点八人吃鸡可确认机器人补位", ol.present or 0, ol.waiting or 0)
        elseif ol.synced then
            tip_text = string.format("千星联机在线 %d 人 · 可开单人竞技场、好友 1v1 或八人吃鸡！", ol.present or 0)
        end
    end
    front:GetChild("LobbyTip").text = tip_text

    pool.clear_all()
    local t = clock or 0
    for i = 1, 3 do
        local x = common.COORDS.lobby_mascot_x[i]
        local y = common.COORDS.lobby_mascot_y
        local bob = 3.5 * math.sin(t * 3.2 + i * 1.4)
        pool.place("mascot_" .. i, LOBBY_MASCOTS[i], "pet", x, y, {
            scale = 2.05,
            mirrored = i == 3,
            dy = bob,
            scaleX = 1 - 0.02 * math.sin(t * 3.2 + i * 1.4),
            scaleY = 1 + 0.025 * math.sin(t * 3.2 + i * 1.4),
        })
    end
end

function M.animate_lobby(pool, clock)
    local t = clock or 0
    for i = 1, 3 do
        local phase = t * 3.2 + i * 1.4
        pool.pose("mascot_" .. i, {
            dy = 3.5 * math.sin(phase),
            scaleX = 1 - 0.02 * math.sin(phase),
            scaleY = 1 + 0.025 * math.sin(phase),
            mirrored = i == 3,
            visible = true,
        })
    end
end

local function format_standings_pair(rows)
    local left, right = {}, {}
    for i, r in ipairs(rows or {}) do
        local mark = r.is_self and "★ " or ""
        local state = r.place == 1 and string.format("冠军 · %d命", r.lives or 0)
            or ((r.active or (r.lives or 0) > 0) and string.format("%d命·%d胜", r.lives or 0, r.wins or 0) or "已淘汰")
        local line = string.format("#%d %s%s · %s", r.rank or i, mark, r.name or "", state)
        if i <= 4 then left[#left + 1] = line else right[#right + 1] = line end
    end
    return table.concat(left, "\n"), table.concat(right, "\n")
end

function M.render_settlement(stage, pool, vm)
    local base = stage:GetChild("SettlementBase")
    local front = stage:GetChild("SettlementFront")
    common.set_vis(base, true)
    common.set_vis(front, true)

    local s = vm.settlement
    if not s then return end
    local mode_lbl = s.mode == "arena" and "单人竞技场" or s.mode == "duel" and "好友 1v1" or "八人吃鸡锦标赛"
    local place_lbl = s.place and string.format(" · 第 %d 名", s.place) or string.format(" · 第 %d 轮", s.round or 1)
    front:GetChild("ModeBadge").text = mode_lbl .. place_lbl

    local title_node = front:GetChild("ResultTitle")
    title_node.text = s.final_title or s.outcome_label or "对局结算"
    pcall(function()
        title_node.fontColor = (s.victory or s.outcome == "win") and C_WIN
            or (s.outcome == "loss" and C_LOSS or C_DRAW)
    end)

    local max_w = s.max_wins and ("/" .. tostring(s.max_wins)) or ""
    front:GetChild("Summary").text = string.format(
        "第 %d 轮 · 胜场 %d%s · 剩余 %d 颗红心 · 幸存阵容",
        s.round or 1, s.wins or 0, max_w, s.lives or 0
    )

    local r_left, r_right = "", ""
    local self_bg = front:GetChild("SelfRowBg")
    if s.standings and #s.standings > 0 then
        r_left, r_right = format_standings_pair(s.standings)
        local self_idx = nil
        for i, r in ipairs(s.standings) do
            if r.is_self then self_idx = i; break end
        end
        if self_idx and self_bg then
            local col_x = self_idx <= 4 and -184 or 184
            local row_in_col = self_idx <= 4 and self_idx or (self_idx - 4)
            local total_in_col = self_idx <= 4 and math.min(4, #s.standings) or math.max(1, #s.standings - 4)
            local line_h = 22
            local top_y = -112 + ((total_in_col - 1) * line_h) / 2
            self_bg:SetAnchoredPosition(col_x, top_y - (row_in_col - 1) * line_h)
            common.set_img_vis(self_bg, true)
        elseif self_bg then
            common.set_img_vis(self_bg, false)
        end
    else
        r_left = string.format("模式：%s\n当前战绩：%d 胜 · 剩余 %d 命", mode_lbl, s.wins or 0, s.lives or 0)
        r_right = s.ended and "本局已结束，可点击下方按钮再来一局！"
            or "点击「进入下一轮」继续扩充你的动物梦之队！"
        common.set_img_vis(self_bg, false)
    end
    front:GetChild("RanksLeft").text = r_left
    front:GetChild("RanksRight").text = r_right

    local next_lbl
    if s.authority == "server" then
        next_lbl = s.ended and "返回大厅" or (s.can_next_round and "确认下一轮" or "同步下一轮")
    else
        next_lbl = s.can_next_round and "进入下一轮" or (s.can_fast_forward and "快进终局" or "再来一局")
    end
    front:GetChild("BtnNextRoundLabel").text = next_lbl
    front:GetChild("BtnReplayBg").imageColor = s.can_replay_battle and C_BTN_WALNUT or C_BTN_DISABLED

    pool.clear_all()
    local team = (s.surviving_team and #s.surviving_team > 0) and s.surviving_team or (vm.shop and vm.shop.team) or {}
    local n = math.min(5, #team)
    for i = 1, n do
        local u = team[i]
        local slot_x = (i - (n + 1) / 2) * 124
        pool.place("win_" .. i, u.art_id or u.id, u.art_kind or "pet", slot_x, common.COORDS.settlement_y, {
            scale = 1.85, mirrored = false,
        })
    end
end

local TAB_META = {
    {name = "TabPets", cat = "pets", label = "宠物"},
    {name = "TabRare", cat = "rare", label = "树懒"},
    {name = "TabTokens", cat = "tokens", label = "召唤"},
    {name = "TabFoods", cat = "foods", label = "食物"},
    {name = "TabPerks", cat = "perks", label = "装备"},
}

function M.render_petpedia(stage, pool, vm)
    local base = stage:GetChild("PetpediaBase")
    local front = stage:GetChild("PetpediaFront")
    common.set_vis(base, true)
    common.set_vis(front, true)

    local ped = vm.petpedia
    if not ped then return end
    local c = ped.counts or {}
    front:GetChild("Counts").text = string.format(
        "%d宠物 · %d树懒 · %d召唤 · %d食物 · %d装备",
        c.pets or 60, c.rare or 1, c.tokens or 7, c.foods or 27, c.perks or 11
    )

    for _, t in ipairs(TAB_META) do
        local lbl = front:GetChild(t.name .. "Label")
        local active = ped.category == t.cat
        lbl.text = string.format("%s (%d)", t.label, c[t.cat] or 0)
        pcall(function()
            lbl.bgColor = active and C_TAB_ACTIVE or C_TAB_IDLE
            lbl.fontColor = active and C_TEXT_CREAM or C_TEXT_INK
        end)
    end

    local tier_lbl = front:GetChild("BtnTierFilterLabel")
    local tier_hit = front:GetChild("BtnTierFilterHit")
    local show_tier = ped.category == "pets"
    common.set_img_vis(tier_lbl, show_tier)
    if tier_hit then tier_hit:SetActive(show_tier) end
    if show_tier then
        local tv = ped.tier or 0
        tier_lbl.text = tv == 0 and "全阶" or string.format("%d阶", tv)
    end

    pool.clear_all()
    local items = ped.items or {}
    local sel = ped.selected or (items[1] and {
        id = items[1].id, art_id = items[1].art_id, art_kind = items[1].art_kind,
        name = items[1].name, tier_label = items[1].tier_label, trigger_label = items[1].trigger_label,
        attack = items[1].attack, health = items[1].health, cost = items[1].cost,
        desc_lv1 = items[1].desc_lv1, desc_lv2 = items[1].desc_lv2, desc_lv3 = items[1].desc_lv3,
    }) or nil

    for i = 1, 6 do
        local it = items[i]
        local card = base:GetChild("Card" .. i)
        local lbl = front:GetChild("CardLabel" .. i)
        local hit_area = front:GetChild("CardHit" .. i)
        local on = it ~= nil
        common.set_img_vis(card, on)
        common.set_img_vis(lbl, on)
        hit_area:SetActive(on)
        if on then
            local is_sel = sel and sel.id == it.id
            card.imageColor = is_sel and C_CARD_SEL or C_CARD_IDLE
            local stat_str = it.attack and string.format(" %d/%d", it.attack, it.health) or ""
            lbl.text = (it.name or it.id) .. stat_str
            pool.place("codex_" .. i, it.art_id or it.id, it.art_kind,
                common.COORDS.codex_grid_x[i], common.COORDS.codex_grid_y[i] + 18,
                {scale = 1.55, mirrored = false})
        end
    end

    front:GetChild("PageInfo").text = string.format("第 %d / %d 页", ped.page or 1, ped.total_pages or 1)

    if sel then
        front:GetChild("DetailHeader").text = string.format("%s · %s", sel.name or "", sel.tier_label or "")
        local stat_part = sel.attack and string.format("攻 %d / 命 %d · ", sel.attack, sel.health) or ""
        local cost_part = sel.cost and string.format("%d金 · ", sel.cost) or ""
        front:GetChild("DetailStats").text = stat_part .. cost_part .. (sel.trigger_label or "")
        local d1 = sel.desc_lv1 or ""
        local d2 = sel.desc_lv2 or d1
        local d3 = sel.desc_lv3 or d2
        if d1 == d2 and d2 == d3 then
            front:GetChild("DetailSkills").text = "效果：" .. d1
        else
            front:GetChild("DetailSkills").text = string.format("Lv1：%s\nLv2：%s\nLv3：%s", d1, d2, d3)
        end
        pool.place("codex_preview", sel.art_id or sel.id, sel.art_kind,
            common.COORDS.codex_preview_x, common.COORDS.codex_preview_y,
            {scale = 2.35, mirrored = false})
    end
end

function M.render_overlays(stage, vm, standings_open)
    local ov = stage:GetChild("Overlays")
    local show_settings = vm.settings_open == true
    local show_guide = (not show_settings) and (vm.guide_open == true)
    local show_standings = (not show_settings) and (not show_guide) and (standings_open == true)
    local any = show_settings or show_guide or show_standings
    common.set_vis(ov, any)
    if not any then return end

    local sb = ov:GetChild("SettingsBody")
    local st = ov:GetChild("StandingsBody")
    local gb = ov:GetChild("GuideBody")
    common.set_vis(sb, show_settings)
    common.set_vis(st, show_standings)
    common.set_vis(gb, show_guide)

    if show_settings then
        ov:GetChild("ModalTitle").text = "游戏设置"
        local cfg = vm.settings or {}
        sb:GetChild("ToggleSoundLabel").text = "音效播放：" .. (cfg.sound_enabled and "开启" or "关闭")
        sb:GetChild("ToggleShakeLabel").text = "战斗震屏：" .. (cfg.screen_shake and "开启" or "关闭")
        sb:GetChild("ToggleSpeedLabel").text = "默认战斗倍速：" .. tostring(cfg.default_speed or 1) .. "x"
        sb:GetChild("ToggleTipsLabel").text = "新手玩法提示：" .. (cfg.beginner_tips and "开启" or "关闭")
    elseif show_standings then
        ov:GetChild("ModalTitle").text = "对局实时榜单"
        local left, right = format_standings_pair(vm.standings)
        st:GetChild("ColLeft").text = left ~= "" and left or "当前为单人竞技场模式"
        st:GetChild("ColRight").text = right
    elseif show_guide then
        ov:GetChild("ModalTitle").text = "《小动物自走棋》快速上手"
        local steps = (vm.lobby and vm.lobby.guide_steps) or {}
        gb.text = table.concat(steps, "\n\n")
    end
end

return M
