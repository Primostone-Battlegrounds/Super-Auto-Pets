package.path = "./src/?.lua;./platform/?.lua;" .. package.path

local client_state = require("turtle_client_state")
local battle_ui = require("turtle_ui_battle")
local overlays = require("turtle_ui_overlays")
local common = require("turtle_ui_common")

local function noop() end
local function node()
    local children = {}
    return {
        GetChild = function(_, name)
            if not children[name] then children[name] = node() end
            return children[name]
        end,
        SetActive = noop,
        SetImage = noop,
        SetVisible = function(self, value) self.visible = value end,
        SetAnchoredPosition = function(self, x) self.x = x end,
        SetSizeDelta = function(self, width) self.w = width end,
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
assert(tag.text == " 我方阵容  0 胜" and tag.w == 284 and heart1.x == -446)
assert(unnamed:skip_battle())
overlays.render_settlement(stage, pool, unnamed:view_model())
assert(summary.text == "第 1 轮 本轮阵容" and summary.w == 182)

local c = client_state.new({seed = 10})
assert(c:start_mode("arena") and c:buy_pet(1) and c:request_battle())
assert(c:select_team_name_word("prefix", 1) and c:select_team_name_word("suffix", 1) and c:confirm_team_name())
local name = "圆滚滚纸飞机"
assert(c:view_model().team_name == name)
c.session.run.lives = 4

for round = 1, 2 do
    local frame = c:battle_frame_view_model()
    assert(frame.team_name == name)
    frame.hud.wins, frame.battle.opponent_label = 10, "好友 2 号"
    battle_ui.render(stage, pool, frame, c.pet_index)
    assert(tag.text == " " .. name .. "  10 胜" and opponent.text == "对手 好友 2 号")
    assert(left(tag) + utf8.len(tag.text) * 16 < left(heart1) and right(heart5) < right(tag))
    assert(heart1.imageColor == red and heart5.imageColor == gray and not wins.visible)

    if round == 2 then
        frame.hud.lives, frame.hud.max_lives = 4, 9
        battle_ui.render(stage, pool, frame, c.pet_index)
        local heart2 = stage:GetChild("Heart2")
        assert(heart1.imageColor == red and heart2.imageColor == gray and not heart5.visible)
        assert(wins.text == "x4" and summary.text == "x5")
        assert(right(wins) < left(heart2) and right(summary) < right(tag))
    end

    assert(c:skip_battle())
    local vm = c:view_model()
    vm.settlement.standings = {{name = "我", rank = 1, active = true, lives = 4, wins = 0, is_self = true}}
    overlays.render_settlement(stage, pool, vm)
    assert(summary.text == string.format("第 %d 轮 %s", round, name))
    assert(left(summary) == 145 and utf8.len(summary.text) * 17 < summary.w and right(summary) < 446)
    assert(heart1.imageColor == red and heart5.imageColor == gray and wins.visible)
    assert(stage:GetChild("SettlementFront"):GetChild("RanksLeft").text:find("★", 1, true))
    if round == 1 then assert(c:next_round() and c:request_battle() and not c:team_name_picker()) end
end

local frame = c:battle_frame_view_model()
frame.hud.wins, frame.hud.wins_unknown = 3, true
battle_ui.render(stage, pool, frame, c.pet_index)
assert(tag.text == " " .. name .. "  —")
assert(heart1.imageColor == red and heart5.imageColor == gray)

local vm = c:view_model()
vm.settlement.mode, vm.settlement.max_wins = "solo_room", nil
vm.settlement.wins, vm.settlement.wins_unknown = 3, true
overlays.render_settlement(stage, pool, vm)
assert(wins.text == "—" and summary.text:find(name, 1, true))
vm.settlement.wins_unknown = nil
overlays.render_settlement(stage, pool, vm)
assert(wins.text == "3 胜" and heart1.imageColor == red and heart5.imageColor == gray)

-- Verify solo_room displays real wins & lives across all 8 seats in settlement and standings overlay
local solo = client_state.new({seed = 10, player_name = "本席"})
assert(solo:start_mode("solo_room"))
solo:close_mode_intro()
assert(solo:buy_pet(1) and solo:submit_turn())
if solo:view_model().screen == "battle" then assert(solo:skip_battle()) end
local solo_vm = solo:view_model()
assert(#solo_vm.standings == 8)
overlays.render_settlement(stage, pool, solo_vm)
local settlement_ranks = stage:GetChild("SettlementFront"):GetChild("RanksLeft").text
assert(settlement_ranks:find("★ 本席", 1, true) or stage:GetChild("SettlementFront"):GetChild("RanksRight").text:find("★ 本席", 1, true))
overlays.render_overlays(stage, solo_vm, true)
local shop_ranks = stage:GetChild("Overlays"):GetChild("StandingsBody"):GetChild("ColLeft").text
    .. "\n" .. stage:GetChild("Overlays"):GetChild("StandingsBody"):GetChild("ColRight").text
assert(shop_ranks:find("★ 本席", 1, true), shop_ranks)

overlays.render_overlays(stage, {
    hud = {mode = "friend_duel", authority = "server"},
    standings = {{rank = 1, name = "好友 1 号", lives = 5, wins = 0, active = true}},
}, true)
assert(stage:GetChild("Overlays"):GetChild("StandingsBody"):GetChild("ColLeft").text:find("5 命 0 胜", 1, true))

print("team name display tests passed (" .. _VERSION .. ")")
