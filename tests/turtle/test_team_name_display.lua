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
local red, gray = common.hex("#E03A4A"), common.hex("#B5A594", 115)
local function left(control) return control.x - control.w / 2 end
local function right(control) return control.x + control.w / 2 end

local unnamed = client_state.new({seed = 10})
assert(unnamed:start_mode("arena") and unnamed:buy_pet(1) and unnamed:submit_turn())
battle_ui.render(stage, pool, unnamed:battle_frame_view_model(), unnamed.pet_index)
assert(tag.text == " 我方阵容 · 胜 0" and tag.w == 284 and heart1.x == -446)
assert(unnamed:skip_battle())
overlays.render_settlement(stage, pool, unnamed:view_model())
assert(summary.text == "第 1 轮 · 本轮阵容" and summary.w == 182)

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
    assert(tag.text == " " .. name .. " · 胜 10" and opponent.text == "对手 · 好友 2 号")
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
    assert(summary.text == string.format("第 %d 轮 · %s", round, name))
    assert(left(summary) == 145 and utf8.len(summary.text) * 17 < summary.w and right(summary) < 446)
    assert(heart1.imageColor == red and heart5.imageColor == gray and wins.visible)
    assert(stage:GetChild("SettlementFront"):GetChild("RanksLeft").text:find("★", 1, true))
    if round == 1 then assert(c:next_round() and c:request_battle() and not c:team_name_picker()) end
end

print("team name display tests passed (" .. _VERSION .. ")")
