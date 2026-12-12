package.path = "./src/?.lua;./platform/?.lua;" .. package.path

local client_state = require("turtle_client_state")
local battle_ui = require("turtle_ui_battle")
local overlays = require("turtle_ui_overlays")
local common = require("turtle_ui_common")
local semantic_text = require("tests.support.semantic_ui_text")

local function noop() end
local function node()
    local children = {}
    return {
        GetChild = function(_, name)
            if not children[name] then children[name] = node() end
            return children[name]
        end,
        SetActive = noop,
        SetImage = function(self, _, id) self.imageId = id end,
        SetVisible = function(self, value) self.visible = value end,
        SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
        SetLocalRotation = function(self, rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end,
        SetSizeDelta = function(self, width, height) self.w, self.h = width, height end,
    }
end

_G.Enum = {ImageSource = {StaticReference = 0}}
local stage, pool = node(), {clear_all = noop, place = noop}
local front = stage:GetChild("BattleFront")
local tag, opponent = front:GetChild("PlayerTag"), front:GetChild("EnemyTag")
local heart1, heart5 = stage:GetChild("Heart1"), stage:GetChild("Heart5")
local wins, summary = stage:GetChild("WinVal"), stage:GetChild("Summary")
local red, gray = common.hex(common.THEME.heart_on), common.hex(common.THEME.heart_off)
local function left(control) return control.x - control.w / 2 end
local function right(control) return control.x + control.w / 2 end

local unnamed = client_state.new({seed = 10})
assert(unnamed:start_mode("arena") and unnamed:buy_pet(1) and unnamed:submit_turn())
battle_ui.render(stage, pool, unnamed:battle_frame_view_model(), unnamed.pet_index)
assert(tag.text == "我方阵容" and opponent.text == "镜像战队")
assert(stage:GetChild("TopHud"):GetChild("WinsVal").text == "0/10")
assert(not front:GetChild("EnemyHeartIcon").visible and not front:GetChild("EnemyWinIcon").visible)
assert(front:GetChild("EnemyRoundIcon").visible and front:GetChild("EnemyRoundVal").visible
    and front:GetChild("EnemyRoundVal").text == "1")
assert(unnamed:skip_battle())
overlays.render_settlement(stage, pool, unnamed:view_model())
assert(summary.text == "第 1 轮" and summary.w == 104)

local shop_ui = require("turtle_ui_shop")
local c = client_state.new({seed = 10})
assert(c:start_mode("arena") and c:buy_pet(1))
shop_ui.render(stage, pool, c:view_model())
assert(stage:GetChild("ShopFront"):GetChild("FrontSign").text == "战斗")
assert(c:request_battle())
assert(c:select_team_name_word("prefix", 1) and c:select_team_name_word("suffix", 1) and c:confirm_team_name())
local name = "圆滚滚的纸飞机"
assert(c:view_model().team_name == name)

for round = 1, 2 do
    c.battle_ctrl:update(c.battle_ctrl.plan.beats[1].endMs / 1000)
    c.battle_ctrl.meta.hud_snapshot.pre.player.lives = 4
    c.battle_ctrl.meta.hud_snapshot.pre.player.wins = 10
    c.battle_ctrl.meta.hud_snapshot.pre.enemy.name = "好友 2 号"
    local frame = c:battle_frame_view_model()
    assert(frame.team_name == name)
    battle_ui.render(stage, pool, frame, c.pet_index)
    assert(tag.text == name and opponent.text == "好友 2 号")
    assert(stage:GetChild("TopHud"):GetChild("WinsVal").text == "10/10")
    assert(right(heart5) < left(tag))
    assert(heart1.imageColor == red and heart5.imageColor == gray and not wins.visible)

    if round == 2 then
        c.battle_ctrl.meta.hud_snapshot.pre.player.max_lives = 9
        frame = c:battle_frame_view_model()
        battle_ui.render(stage, pool, frame, c.pet_index)
        local heart2 = stage:GetChild("Heart2")
        assert(heart1.imageColor == red and heart2.imageColor == gray and not heart5.visible)
        assert(wins.text == "x4" and summary.text == "x5")
        assert(right(wins) < left(heart2))
    end

    assert(c:skip_battle())
    local vm = c:view_model()
    vm.settlement.lives = 4
    vm.settlement.standings = {{name = "我", rank = 1, active = true, lives = 4, wins = 0, is_self = true}}
    overlays.render_settlement(stage, pool, vm)
    assert(summary.text == string.format("第 %d 轮", round))
    assert(heart1.imageColor == red and not heart5.visible and wins.visible)
    assert(semantic_text(stage:GetChild("SettlementFront"):GetChild("LifeCount")) == "生命 4")
    local st = stage:GetChild("StandingsTable")
    assert(not st.visible and st:GetChild("Row1Rank").text == "#1" and semantic_text(st:GetChild("Row1Text")) == "我")
    assert(st:GetChild("Row1Heart").visible and semantic_text(st:GetChild("Row1Life")) == "4" and semantic_text(st:GetChild("Row1Wins")) == "0")
    assert(not st:GetChild("Row1Text").text:find("命", 1, true))
    -- Opening Leaderboard modal shows StandingsTable visible with aligned columns
    vm.standings = vm.settlement.standings
    overlays.render_overlays(stage, vm, true)
    assert(st.visible and semantic_text(stage:GetChild("Overlays"):GetChild("GuideBody")) == " 我方")
    assert(stage:GetChild("StandingsCrown").visible)
    if round == 1 then assert(c:next_round() and c:request_battle() and not c:team_name_picker()) end
end

for _, snap in ipairs({c.battle_ctrl.meta.hud_snapshot.pre, c.battle_ctrl.meta.hud_snapshot.post}) do
    snap.player.wins_unknown = true
    snap.player.max_lives = 5
end
local frame = c:battle_frame_view_model()
battle_ui.render(stage, pool, frame, c.pet_index)
assert(tag.text == name)
assert(not stage:GetChild("TopHud"):GetChild("WinsIcon").visible and not stage:GetChild("TopHud"):GetChild("WinsVal").visible)
assert(heart1.imageColor == red and heart5.imageColor == gray)

local vm = c:view_model()
vm.settlement.mode, vm.settlement.max_wins = "solo_room", nil
vm.settlement.wins, vm.settlement.wins_unknown = 3, true
overlays.render_settlement(stage, pool, vm)
assert(wins.text == "—" and summary.text == "第 2 轮")
vm.settlement.wins_unknown = nil
overlays.render_settlement(stage, pool, vm)
assert(wins.text == "3 胜" and heart1.imageColor == red and not heart5.visible)

-- Verify solo_room displays real graphical wins & lives across all 8 seats in settlement data and live standings overlay
local solo = client_state.new({seed = 10, player_name = "本席"})
assert(solo:start_mode("solo_room"))
solo:close_mode_intro()
assert(solo:buy_pet(1) and solo:submit_turn())
if solo:view_model().screen == "battle" then assert(solo:skip_battle()) end
local solo_vm = solo:view_model()
assert(#solo_vm.standings == 8)
overlays.render_settlement(stage, pool, solo_vm)
-- Drive one shared title through every ribbon, including a light-to-dark-to-light transition.
local result_title = stage:GetChild("SettlementFront"):GetChild("ResultTitle")
local result_ribbon = stage:GetChild("SettlementBase"):GetChild("HeaderRibbon")
for _, variant in ipairs({
    {"win", false, common.THEME.cta_champion, common.THEME.ink},
    {"loss", false, common.THEME.cta_danger, common.THEME.cream},
    {"draw", false, common.THEME.row_alive_sap, common.THEME.ink},
    {"draw", true, common.THEME.cta_honey, common.THEME.ink},
}) do
    local state = {}
    for k, v in pairs(solo_vm.settlement) do state[k] = v end
    state.outcome, state.bye = variant[1], variant[2]
    overlays.render_settlement(stage, pool, {settlement = state})
    local lower = stage:GetChild("UnitBases"):GetChild("OfferFrame4")
    local upper = stage:GetChild("SettlementBase"):GetChild("EmblemIcon")
    if state.outcome == "draw" and not state.bye then
        assert(upper.visible and lower.visible and upper.w == lower.w and upper.h == lower.h)
        assert(upper.x == lower.x and upper.y - lower.y > upper.h, "draw needs two separate horizontal strokes")
    elseif state.bye then
        assert(not lower.visible and upper.imageId == 103139, "bye restores the hourglass after a draw")
    end
    assert(result_ribbon.imageColor == common.hex(variant[3]))
    assert(result_title.fontColor == common.hex(variant[4]) and result_title.enableOutline == (variant[1] == "loss"))
end
overlays.render_settlement(stage, pool, solo_vm)
local st = stage:GetChild("StandingsTable")
assert(st.visible and st.x < 0, "Room result and eight-seat standings must be visible together")
assert(right(st) < left(stage:GetChild("SettlementBase"):GetChild("CardPaper")), "room cards must not overlap")
local found_self_settle = false
for i = 1, 8 do
    local row_txt = semantic_text(st:GetChild("Row" .. i .. "Text"))
    assert(not row_txt:find("命", 1, true) and not row_txt:find("胜", 1, true), "no log-style X命X胜 in standings: " .. row_txt)
    assert(st:GetChild("Row" .. i .. "Heart").visible and st:GetChild("Row" .. i .. "Trophy").visible)
    if row_txt == "本席" then found_self_settle = true end
end
assert(found_self_settle, "self row missing in settlement StandingsTable")

local recent = solo_vm.settlement.standings
recent[1].active, recent[1].lives, recent[1].outcome = true, 4, "loss"
recent[8].active, recent[8].lives, recent[8].outcome = false, 0, "loss"
recent[8].name = "均衡流机器人 #8"
overlays.render_settlement(stage, pool, solo_vm)
assert(semantic_text(st:GetChild("Row1Life")) == "4 · 负", "a recent loss does not eliminate a living seat")
assert(semantic_text(st:GetChild("Row8Life")) == "已淘汰 · 负", "actual elimination is shown separately from the outcome")
assert(semantic_text(st:GetChild("Row8Text")) == "均衡流 #8", "compact labels must retain the unique seat number")

local marker = stage:GetChild("StandingsCrown")
local self_index
for i, row in ipairs(recent) do if row.is_self then self_index = i end end
local me = recent[self_index]
me.active, me.lives, me.outcome = true, 4, "loss"
overlays.render_settlement(stage, pool, solo_vm)
assert(marker.visible and marker.imageId == common.ICON_ID.skull and marker.w == 14)
assert(marker.x == st.x + st:GetChild("Row" .. self_index .. "Heart").x)
assert(st:GetChild("Row" .. self_index .. "Heart").imageId ~= common.ICON_ID.skull)
me.outcome = "draw"
overlays.render_settlement(stage, pool, solo_vm)
assert(not marker.visible, "a previous loss must not mark the next result")
recent[1].outcome = "loss"
overlays.render_overlays(stage, solo_vm, true)
assert(marker.visible and marker.imageId == common.ICON_ID.crown and marker.w == 24)
assert(st.visible and st.x == 0, "Leaderboard modal must restore centered eight-row StandingsTable geometry")
local found_self_live = false
for i = 1, 8 do
    local row_txt = semantic_text(st:GetChild("Row" .. i .. "Text"))
    assert(not row_txt:find("命", 1, true) and not row_txt:find("胜", 1, true), "no log-style X命X胜 in live standings: " .. row_txt)
    if row_txt == "本席" then found_self_live = true end
end
assert(found_self_live and semantic_text(stage:GetChild("Overlays"):GetChild("GuideBody")) == " 我方", "self row missing in live StandingsTable")

solo_vm.settlement.room_ended, solo_vm.settlement.ended, solo_vm.settlement.victory = true, true, true
solo_vm.settlement.outcome = "loss"
recent[1].active, recent[1].place = false, 1
overlays.render_settlement(stage, pool, solo_vm)
assert(semantic_text(st:GetChild("Row1Life")) == "4 · 负", "a terminal champion remains distinct from a recently lost round")
local emblem = stage:GetChild("SettlementBase"):GetChild("EmblemIcon")
assert(emblem.imageId == common.ICON_ID.crown and emblem.imageColor == common.hex(common.THEME.cta_champion))
solo_vm.settlement.victory, solo_vm.settlement.reason, solo_vm.settlement.lives = false, "round_limit", 4
overlays.render_settlement(stage, pool, solo_vm)
assert(emblem.imageId == 103139 and emblem.imageColor == common.hex(common.THEME.ink),
    "a ranked survivor of the round limit must show the closing emblem rather than a skull")
solo_vm.settlement.lives = 0
overlays.render_settlement(stage, pool, solo_vm)
assert(emblem.imageId == common.ICON_ID.skull, "actual elimination must still show the skull")

-- Verify server friend_duel hides unknown wins cleanly instead of fabricating 0 wins
overlays.render_overlays(stage, {
    hud = {mode = "friend_duel", authority = "server", wins_unknown = true},
    standings = {{rank = 1, name = "好友 1 号", lives = 5, wins = 0, active = true}},
}, true)
assert(st:GetChild("Row1Rank").text == "#1" and semantic_text(st:GetChild("Row1Text")) == "好友 1 号")
assert(st:GetChild("Row1Heart").visible and semantic_text(st:GetChild("Row1Life")) == "5")
assert(not st:GetChild("Row1Trophy").visible)

print("team name display tests passed (" .. _VERSION .. ")")
