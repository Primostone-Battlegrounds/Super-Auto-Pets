local semantic_text = require("tests.support.semantic_ui_text")

local SHOP = "Stage/ShopFront/"
local HUD = "Stage/TopHud/"
local LOBBY = "Stage/LobbyFront/"
local BATTLE = "Stage/BattleFront/"
local OVERLAY = "Stage2/Overlays/"
local SETTLEMENT = "Stage2/SettlementFront/"
local STANDINGS = "Stage2/StandingsTable/"
local CODEX_TABS = "Stage2/PetpediaFront/CodexTabs/"
local CODEX_GRID = "Stage2/PetpediaFront/CodexGrid/"

-- Read emitted ARGB, including dynamic fill/ink writes made after the page bank was projected.
local function luminance(argb)
    local function linear(shift)
        local channel = ((argb >> shift) & 255) / 255
        return channel <= 0.04045 and channel / 12.92 or ((channel + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
end

local function check_contrast(face, ink, minimum, label)
    assert((face >> 24 & 255) == 255 and (ink >> 24 & 255) == 255, label .. " must be opaque")
    local a, b = luminance(face), luminance(ink)
    local ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
    assert(ratio >= minimum, string.format("%s: %.2f:1", label, ratio))
end

local function lobby_contrast(visible)
    local function check(key, part, icon)
        local face = visible(LOBBY .. key .. "Bg").imageColor
        local node = visible(LOBBY .. part)
        local ink = icon and node.imageColor or node.fontColor
        check_contrast(face, ink, icon and 3 or 4.5, part .. " on " .. key)
    end
    for _, key in ipairs({"BtnArena", "BtnRoom", "BtnCodex", "BtnSettings", "BtnGuide", "BtnExit"}) do
        check(key, key .. "Label")
    end
    for _, key in ipairs({"BtnArena", "BtnSettings", "BtnExit"}) do check(key, key .. "Icon", true) end
    check("BtnRoom", "LobbyIcons/BtnRoomIcon", true)
    check("BtnCodex", "LobbyIcons/BtnCodexIcon", true)
end

-- Observe the real entry, including GIL readback, without replacing controller methods.
local function playback_frame(context, dt, budget)
    local model = context.client().battle_ctrl.view_model
    local calls = 0
    local hook, mask, count = debug.gethook()
    debug.sethook(function()
        if debug.getinfo(2, "f").func == model then calls = calls + 1 end
    end, "c")
    local ok, err = pcall(context.frame, context, dt)
    debug.sethook(hook, mask, count)
    assert(ok, err)
    assert(calls <= budget, ("battle frame built %d view models (budget %d)"):format(calls, budget))
end

local function play_mode(new_context, mode, lobby_hit)
    local context = new_context(7)
    context.env.OnStart()
    local root = context:assertSingleRoot()
    assert(root.rootCount == 1 and root.stageId ~= root.overlayChromeId)
    context:frame(0.3)

    local client = context.client()
    local function view() return client:view_model() end
    local checkpoints = {}
    local function checked(id) checkpoints[#checkpoints + 1] = id end
    local function physical(path)
        local _, authored_path = context:assertProjectedRole(view().screen, path)
        return assert(authored_path, "missing physical path: " .. path)
    end
    local function tap(path) context:tap(physical(path)) end
    local function visible(path) return context:assertVisible(physical(path)) end
    local function match_menu()
        tap(view().screen == "settlement" and SETTLEMENT .. "BtnToLobbyHit" or HUD .. "BtnLobbyHit")
    end
    local function return_prompt()
        match_menu()
        if client.battle_menu_open then tap("Stage2/BattleMenu/BtnBattleLobbyHit") end
        assert(client.confirm_lobby_open)
    end
    local function press_action(hit, plate)
        local face = visible(OVERLAY .. plate)
        local fill = face.imageColor
        local target, event = context:press(physical(OVERLAY .. hit))
        assert(face.imageColor ~= fill, hit .. " must darken its current face")
        context:frame(0.14)
        assert(face.imageColor == fill, hit .. " must restore its own semantic fill")
        context:emit(target, "up", event)
        context:emit(target, "click", event)
    end
    local function text(path)
        local value = semantic_text(visible(path))
        assert(type(value) == "string" and value ~= "", "empty projected text: " .. path)
        return value
    end
    local function hidden(path)
        local authored_path = context:rolePath(view().screen, path)
        assert(not authored_path or not context:isVisible(authored_path), "still visible: " .. path)
    end
    local function check_compound_hover()
        local target = context:target(physical(LOBBY .. "BtnExitHit"))
        local icon, label = visible(LOBBY .. "BtnExitIcon"), visible(LOBBY .. "BtnExitLabel")
        local x_icon, y_icon, x_label, y_label = icon.x, icon.y, label.x, label.y
        context:emit(target, "enter")
        assert(icon.y > y_icon and icon.y - y_icon == label.y - y_label,
            "the retained flat button must lift its icon and label together")
        assert(icon.x == x_icon and label.x == x_label, "flat hover must keep horizontal alignment")
        context:emit(target, "exit")
        assert(icon.y == y_icon and label.y == y_label, "hover exit must restore both positions")
    end
    check_compound_hover()
    local function initial_entry_pose()
        local battle = view().battle
        local left, right = battle.board.player[1], battle.board.enemy[1]
        assert(battle.elapsed_ms == 0 and battle.cursor_seq == 0)
        assert(battle.frame.poses[left.uid].dx < 0 and battle.frame.poses[right.uid].dx > 0,
            "the first paint must place both sides at their entry positions before the timeline advances")
    end
    local function wait_playback()
        for _ = 1, 100 do
            if context:find(physical(BATTLE .. "BtnPauseHit")).active then return end
            context:frame(0.05)
        end
        error("the five controls must enter after the opening")
    end
    local function reveal_battle(outgoing)
        assert(view().screen == "battle" and view().battle.elapsed_ms == 0,
            "matching commits immediately at the existing opening pose")
        visible(OVERLAY .. "ScrimHit")
        local pause_hit = physical(BATTLE .. "BtnPauseHit")
        assert(not pcall(context.target, context, pause_hit), "the previous page's hits cannot enter the opening")
        context:frame(0.05)
        local old_paint = context:rolePath("shop", outgoing)
        assert(context:isVisible(old_paint), "the previously painted page remains visible under the closing cloth")
        if outgoing ~= OVERLAY .. "ModalTitle" then
            hidden(OVERLAY .. "ModalTitle")
            hidden(OVERLAY .. "Scrim")
        end
        context:frame(0.10)
        context:frame(0.02)
        visible(OVERLAY .. "CurtainTop")
        assert(not pcall(context.target, context, pause_hit), "playback stays blocked while the curtain opens")
        context:frame(0.18)
        hidden(OVERLAY .. "ScrimHit")
        assert(view().battle.elapsed_ms == 0, "the curtain must not hide the real opening beat")
    end
    local function standings_contrast(inline)
        for i = 1, 8 do
            local prefix = STANDINGS .. "Row" .. i
            local backing = inline and visible("Stage/UnitBases/OfferFrame5").imageColor
                or visible(OVERLAY .. (i == 8 and "OverlayPlate8" or "OverlayPlate" .. i)).imageColor
            for _, field in ipairs({"Text", "Life", "Wins"}) do
                local label = visible(prefix .. field)
                local face = label.bgColor and (label.bgColor >> 24 & 255) == 255 and label.bgColor or backing
                check_contrast(face, label.fontColor, 4.5, prefix .. field)
            end
        end
    end
    local function standings_panel()
        visible(OVERLAY .. "ModalPaper")
        visible(OVERLAY .. "ModalHeaderBg")
        assert(text(OVERLAY .. "BtnCloseLabel") == "×")
        local living = visible(OVERLAY .. "NamePreviewText")
        check_contrast(living.bgColor, living.fontColor, 4.5, "standings header count")
        standings_contrast(false)
    end
    local function offer(index) return "Stage/OfferFront/Offer" .. index .. "/Hit" end
    local function slot(index) return "Stage/TeamFront/Team" .. index .. "/Hit" end
    local function exits()
        local sent = {}
        for _, signal in ipairs(context.requests) do
            if signal.signal == "AP_StageExit" then sent[#sent + 1] = signal end
            assert(not signal.signal:match("^AP_Room") and signal.signal ~= "AP_GameChooseMode")
        end
        return sent
    end

    lobby_contrast(visible)
    local lobby_buttons = {"BtnArena", "BtnRoom", "BtnCodex", "BtnSettings", "BtnExit", "BtnGuide"}
    local geometry = {}
    for _, key in ipairs(lobby_buttons) do
        local hit = visible(LOBBY .. key .. "Hit")
        geometry[key] = {hit.x, hit.y, hit.w, hit.h}
    end
    local neutral_fill = visible(LOBBY .. "BtnArenaBg").imageColor
    local function check_lobby_state(active)
        assert(view().lobby.active_mode == active)
        assert(text(LOBBY .. "BtnArenaLabel") == "单人竞技场" and text(LOBBY .. "BtnRoomLabel") == "本地八席吃鸡")
        for _, key in ipairs(lobby_buttons) do
            local hit, before = visible(LOBBY .. key .. "Hit"), geometry[key]
            assert(hit.x == before[1] and hit.y == before[2] and hit.w == before[3] and hit.h == before[4])
        end
        for key, expected_mode in pairs({BtnArena = "arena", BtnRoom = "solo_room"}) do
            assert((visible(LOBBY .. key .. "Bg").imageColor == neutral_fill) == (active == nil or active == expected_mode))
        end
    end
    check_lobby_state(nil)
    visible(LOBBY .. "BtnExitLabel")
    local function gold(amount)
        assert(tonumber(text(HUD .. "GoldVal")) == amount and view().shop.gold == amount,
            "shop currency must project the exact business balance")
    end
    local function round(number)
        assert(text(HUD .. "RoundVal"):find("第" .. number .. "轮", 1, true) and view().shop.round == number,
            "shop must project round " .. number)
        local tier = visible(HUD .. "TierVal")
        assert(tier.text == ("商店 %d 阶"):format(view().shop.tier))
        local plate = visible(HUD .. "RoundBg")
        assert(math.abs(tier.x - plate.x) + tier.w / 2 <= plate.w / 2,
            "the shop render must preserve the shared progress plate after a battle")
    end
    local function advance_round(expected)
        local next_hit = physical(SETTLEMENT .. "BtnNextRoundHit")
        tap(SETTLEMENT .. "BtnNextRoundHit")
        assert(view().screen == "settlement" and view().settlement.round == expected - 1)
        visible(OVERLAY .. "ScrimHit")
        assert(not pcall(context.target, context, next_hit), "curtain must revoke the old round action immediately")
        local covering_rank = mode == "solo_room" and expected == 3
        local rows = {"Row1Rank", "Row1Text", "Row1Heart", "Row1Trophy", "Row8Rank", "Row8Heart"}
        if covering_rank then
            context:frame(0.12)
            for _, leaf in ipairs({"CurtainTop", "CurtainBottom"}) do
                local curtain = visible(OVERLAY .. leaf)
                assert(curtain.h > 320 and curtain.h < 380, "the closing curtain should retain an opening over the old rows")
                for _, role in ipairs(rows) do
                    local rank = visible(STANDINGS .. role)
                    while rank and rank.parent ~= curtain.parent do rank = rank.parent end
                    assert(rank and rank:GetSiblingIndex() < curtain:GetSiblingIndex(),
                        "the outgoing ranking must remain painted below both curtain leaves")
                end
            end
            context:frame(0.03)
            assert(visible(OVERLAY .. "CurtainTop").h == 380 and visible(OVERLAY .. "CurtainBottom").h == 380,
                "the old result must be completely covered before the new round")
        else
            context:frame(0.15)
        end
        assert(view().screen == "settlement", "the old scene remains until the curtain is fully closed")
        context:frame(0.02)
        assert(view().screen == "shop" and view().shop.round == expected)
        if covering_rank then
            for _, role in ipairs(rows) do hidden(STANDINGS .. role) end
            checked("room_curtain_layer")
        end
        assert(not pcall(context.target, context, physical(SHOP .. "BtnRerollHit")), "the new shop stays blocked during reveal")
        context:frame(0.18)
        local unlocked = expected >= 3 and expected <= 11 and expected % 2 == 1
        if unlocked then
            assert(text(OVERLAY .. "ModalTitle"):find("解锁", 1, true))
            assert(text(OVERLAY .. "BtnCloseLabel") == "继续经营")
            local face = visible(OVERLAY .. "OverlayPlate8")
            local rim = visible(OVERLAY .. "OverlayActionRim")
            local lip = visible(OVERLAY .. "OverlayActionLip")
            assert(rim.imageId == 106008 and lip.imageId == 106006 and face.imageId == 106001)
            assert(rim.y == face.y and lip.y == face.y and rim.w > lip.w and lip.w > face.w,
                "tier CTA needs concentric edges on every unlocked die")
            assert(not pcall(context.target, context, physical(SHOP .. "BtnRerollHit")), "the tier notice owns input")
            press_action("BtnCloseHit", "OverlayPlate8")
            checked("tier_unlock_r" .. expected)
        end
        hidden(OVERLAY .. "ScrimHit")
        round(expected)
    end

    do
        local bg = visible(LOBBY .. "BtnGuideBg")
        local normal = bg.imageColor
        local hit = physical(LOBBY .. "BtnGuideHit")
        context:press(hit)
        assert(bg.imageColor ~= normal, "press should dim the guide")
        context:press(hit)
        context:frame(0.15)
        assert(bg.imageColor == normal, "repeated pointer down left lobby guide dimmed")
    end
    tap(LOBBY .. "BtnGuideHit")
    assert(text(OVERLAY .. "ModalTitle") == "玩法指引")
    local function back_action(hit)
        local face = visible(OVERLAY .. "OverlayPlate8")
        local rim = visible(OVERLAY .. "OverlayActionRim")
        local lip = visible(OVERLAY .. "OverlayActionLip")
        assert(rim.imageId == 106008 and lip.imageId == 106006 and face.imageId == 106001)
        assert(rim.w > lip.w and lip.w > face.w and rim.y == face.y and lip.y == face.y)
        press_action(hit, "OverlayPlate8")
        hidden(OVERLAY .. "ModalTitle")
    end
    assert(not pcall(context.target, context, physical(LOBBY .. lobby_hit)))
    back_action("BtnCloseHit")
    tap(LOBBY .. lobby_hit)
    assert(visible(HUD .. "BtnLobbyIcon").imageId == 100172, "shop returns to the lobby with a left-turn arrow")
    visible(SHOP .. "BtnRerollLabel")
    hidden(OVERLAY .. "ModalTitle")
    assert(view().screen == "shop" and view().mode == mode)
    round(1)
    gold(10)
    checked("lobby_shop")
    assert(text(SHOP .. "ToastBar"):find("引导 1/3", 1, true))

    if mode == "solo_room" then
        tap(HUD .. "BtnStandingsHit")
        assert(text(OVERLAY .. "NamePreviewText") == "存活 8/8")
        assert(text("Stage2/StandingsTable/Row1Text") == "我")
        standings_panel()
        tap(OVERLAY .. "BtnCloseHit")
        hidden("Stage2/StandingsTable/Row1Text")
        checked("standings")
    end

    local pet = view().shop.pets[1]
    tap(offer(1))
    assert(visible(SHOP .. "Tooltip/Header").text == pet.name)
    assert(visible(SHOP .. "Tooltip/TipCoinVal").text == tostring(pet.cost))
    local offer_body = text(SHOP .. "Tooltip/Body")
    assert(offer_body:find(view().shop.tooltip.trigger_label or "", 1, true) and not offer_body:find("<", 1, true))
    visible("Stage2/ShopDetail/Layer1")
    visible(SHOP .. "Tooltip/TipRim")
    visible(SHOP .. "Tooltip/TipDivider")
    tap(slot(1))
    gold(10 - pet.cost)
    local ally = view().shop.team_slots[1]
    assert(ally.id == pet.id and view().shop.team_size == 1)
    visible("Stage/TeamFront/Team1/AtkVal")
    checked("buy")
    assert(text(SHOP .. "ToastBar"):find("引导 2/3", 1, true))

    local food = view().shop.foods[1]
    local before_feed = view().shop.gold
    local food_hit = "Stage/OfferFront/Food1/Hit"
    tap(food_hit)
    assert(visible(SHOP .. "Tooltip/Header").text == food.name)
    text(SHOP .. "Tooltip/Body")
    if mode == "solo_room" then
        local aim = BATTLE .. "SkillGlow1"
        local reticle = visible(aim)
        local aim_x, aim_y = reticle:GetAnchoredPosition()
        assert(reticle.imageId == 106026)
        local old_target, old_contact = context:press(physical(slot(1)))
        tap(HUD .. "BtnStandingsHit")
        assert(text("Stage2/StandingsTable/Row1Text") == "我")
        assert(text(OVERLAY .. "NamePreviewText") == "存活 8/8")
        local heart = visible("Stage2/StandingsTable/Row1Heart")
        assert(heart.id == reticle.id and heart.imageId == 100186,
            "opening standings must repurpose the exact reticle slot as its first heart")
        assert(not pcall(context.target, context, physical(slot(1))), "standings must block aiming at the team")
        gold(before_feed)
        tap(OVERLAY .. "BtnCloseHit")
        hidden("Stage2/StandingsTable/Row1Text")
        local restored = visible(aim)
        local restored_x, restored_y = restored:GetAnchoredPosition()
        assert(restored.id == reticle.id and restored.imageId == 106026 and restored_x == aim_x and restored_y == aim_y,
            "closing standings must restore the same physical slot and reticle geometry")
        context:target(physical(slot(1)))
        context:emit(old_target, "up", old_contact)
        context:emit(old_target, "click", old_contact)
        gold(before_feed)
        checked("food_aim_standings_restore")
    end
    tap(slot(1))
    gold(before_feed - food.cost)
    local fed = view().shop.team_slots[1]
    assert(fed.uid == ally.uid and (fed.attack > ally.attack or fed.health > ally.health))
    assert(text(SHOP .. "ToastBar"):find("引导 3/3", 1, true))
    checked("feed")
    checked("coach")

    local before_drag = view().shop.gold
    local second_pet = view().shop.pets[2]
    do
        local action = SHOP .. "BtnCtxActionHit"
        tap(offer(2))
        local button, held = context:press(physical(action))
        tap(offer(3))
        context:emit(button, "up", held)
        context:emit(button, "click", held)
        local shop = view().shop
        assert(not shop.pets[2].frozen and not shop.pets[3].frozen and shop.selection.index == 3,
            "a held freeze cannot follow a replacement selection")
        tap(offer(3))

        tap(slot(1))
        local source, contact = context:press(physical(offer(2)))
        context:emit(source, "begin", contact)
        assert(text(SHOP .. "BtnCtxActionLabel") == "冻结")
        tap(action)
        assert(view().shop.team_slots[1].uid == ally.uid,
            "a second touch on the freeze drop target must never sell the selected ally")
        match_menu()
        assert(client.battle_menu_open)
        context:emit(source, "finish", contact)
        context:emit(source, "up", contact)
        context:emit(source, "click", contact)
        match_menu()
        assert(not client.battle_menu_open and view().shop.selection.kind == "team")
        gold(before_drag)
        tap(slot(1))
    end
    context:drag(physical(offer(2)), physical(slot(2)))
    gold(before_drag - second_pet.cost)
    assert(view().shop.team_slots[2].id == second_pet.id and view().shop.team_size == 2)
    visible("Stage/TeamFront/Team2/AtkVal")
    checked("drag")

    local sale = view().shop.team_slots[2]
    local before_sell = view().shop.gold
    tap(slot(2))
    assert(text(SHOP .. "BtnCtxActionLabel"):find("出售", 1, true))
    tap(SHOP .. "BtnCtxActionHit")
    assert(view().shop.team_slots[2].empty and view().shop.team_size == 1)
    hidden("Stage/TeamFront/Team2/AtkVal")
    gold(before_sell + sale.sell_value)
    checked("sell")

    tap(offer(3))
    local freeze_button, freeze_touch = context:press(physical(SHOP .. "BtnCtxActionHit"))
    assert(view().shop.selection.index == 3)
    context:emit(freeze_button, "up", freeze_touch)
    context:emit(freeze_button, "click", freeze_touch)
    assert(view().shop.pets[3].frozen, "refreshing the same selection must not cancel a held freeze")
    visible("Stage/OfferFront/Offer3/FreezeIcon")
    gold(before_sell + sale.sell_value)
    checked("freeze")
    local frozen_id = view().shop.pets[3].id
    tap(SHOP .. "BtnRerollHit")
    gold(before_sell + sale.sell_value - 1)
    assert(view().shop.pets[3].id == frozen_id and view().shop.pets[3].frozen)
    visible("Stage/OfferFront/Offer3/FreezeIcon")
    checked("reroll")

    local codex_gold = view().shop.gold
    local codex_ally = view().shop.team_slots[1].uid
    tap(HUD .. "BtnCodexHit")
    assert(text(CODEX_TABS .. "Heading") == "乌龟包图鉴" and view().lobby.petpedia_total == 106)
    local seen, count = {}, 0
    local function observe(entry)
        local key = entry.art_kind .. ":" .. entry.id
        assert(not seen[key], "duplicate catalogue entry: " .. key)
        seen[key], count = true, count + 1
        return key
    end
    local function selected(path, item)
        local key = observe(item)
        tap(CODEX_GRID .. path)
        local ped = view().petpedia
        assert(ped.selectedEntryId == key and text(CODEX_GRID .. "DetailHeader") == item.name,
            "catalogue hit must select the mapped entry: " .. key)
        return ped
    end
    local function deactivated(path)
        local node = context:find(physical(CODEX_GRID .. path))
        assert(not node.visible and not node.active, "stale catalogue hit: " .. path)
    end
    local function tier_die(path, tier)
        local die = visible(path)
        local pattern = die.text:gsub("<color=#FFFFFF>●</color>", "")
        local _, pips = pattern:gsub("●", "")
        assert(pips == tier, "catalogue die must show the correct number of pips: " .. path)
        check_contrast(die.bgColor, die.fontColor, 4.5, "catalogue tier die")
    end
    for _, key in ipairs({"TabAllHit", "CountBadge"}) do hidden(CODEX_TABS .. key) end
    for _, key in ipairs({"Lv1Hit", "Lv2Hit", "Lv3Hit", "BtnPrevPageHit", "BtnNextPageHit", "PageInfo"}) do
        hidden(CODEX_GRID .. key)
    end
    for tier, food_count in ipairs({2, 3, 3, 3, 4, 5}) do
        local section = CODEX_TABS .. "Section" .. tier
        local round = tier * 2 - 1
        assert(text(section .. "Label") == ("第" .. round .. "轮起解锁"))
        tier_die(section .. "Dice", tier)
        local face, rim = visible(section .. "Bg"), visible(section .. "Rim")
        local old_fill, old_rim = face.imageColor, rim.imageColor
        local target, event = context:press(physical(section .. "Hit"))
        context:frame(0.15)
        assert(face.imageColor == old_fill and rim.imageColor == old_rim, "rail press must restore the current selection")
        context:emit(target, "up", event)
        context:emit(target, "click", event)
        context:frame(0.15)
        assert(face.imageColor == 0xffff6900 and rim.imageColor == 0xffffd147, "rail selection must outlive the press")
        local ped = view().petpedia
        assert(ped.activeSection == "tier_" .. tier and ped.unlockRound == round)
        assert(#ped.pets == 10 and #ped.foods == food_count and ped.foodTotalPages == 1)
        tier_die(CODEX_GRID .. "TierHeadingDice", tier)
        assert(text(CODEX_GRID .. "PetHeading") == ("第" .. tier .. "阶商店池（第" .. round .. "轮起解锁）"))
        for i, item in ipairs(ped.pets) do
            assert(item.kind == "pet" and item.tier == tier)
            local selection = selected("CardHit" .. i, item)
            tier_die(CODEX_GRID .. "DetailTierVal", tier)
            assert(text(CODEX_GRID .. "DetailBaseStats") == "基础")
            assert(tonumber(text("Stage/TeamFront/Team1/AtkVal")) == item.attack)
            assert(tonumber(text("Stage/TeamFront/Team1/HpVal")) == item.health)
            local skills = text(CODEX_GRID .. "DetailSkills")
            assert(skills:find("等级 3：", 1, true) and not skills:find("★", 1, true))
            local trigger_bg = visible(CODEX_GRID .. "DetailStatsBg")
            local trigger = visible(CODEX_GRID .. "DetailStats")
            assert(trigger_bg.imageId == 106005 and not trigger.text:find("/", 1, true))
            check_contrast(trigger_bg.imageColor, trigger.fontColor, 4.5, "catalogue trigger pill")
            if item.id == "cow" then assert(trigger.text == "购买时或进食时") end
            if selection.linkedEntries then
                local related = text(CODEX_GRID .. "DetailRelated")
                for _, linked in ipairs(selection.linkedEntries) do
                    observe(linked)
                    assert(related:find(linked.name, 1, true))
                end
            end
        end
        for i, food in ipairs(ped.foods) do
            local selection = selected("FoodHit" .. i, food.entry)
            local effect = text(CODEX_GRID .. "DetailSkills")
            assert(selection.selectedFood.entry.id == food.entry.id and not effect:find("等级 1：", 1, true))
            hidden(CODEX_GRID .. "DetailBaseStats")
            hidden("Stage/TeamFront/Team1/AtkVal")
            hidden("Stage/TeamFront/Team1/HpVal")
            hidden(CODEX_GRID .. "DetailStatsBg")
            if food.entry.kind == "food" then
                tier_die(CODEX_GRID .. "DetailTierVal", tier)
                assert(effect:find("即时效果：", 1, true) == 1)
                visible(CODEX_GRID .. "DetailCoinVal")
                visible(CODEX_GRID .. "DetailCoinIcon")
            else
                assert(effect:find("装备效果：", 1, true) == 1)
                hidden(CODEX_GRID .. "DetailCoinVal")
            end
            if food.linkedPerk then
                observe(food.linkedPerk)
                local prefix = "装备效果（" .. food.linkedPerk.name .. "）："
                assert(text(CODEX_GRID .. "DetailRelated"):find(prefix, 1, true) == 1)
            elseif food.sourcePet then
                assert(text(CODEX_GRID .. "DetailRelated") == "来源：" .. food.sourcePet.name)
            else
                hidden(CODEX_GRID .. "DetailRelated")
            end
        end
        for i = food_count + 1, 5 do deactivated("FoodHit" .. i) end
    end
    tap(CODEX_TABS .. "Section7Hit")
    local special = view().petpedia
    assert(special.activeSection == "special" and #special.pets == 8 and #special.foods == 0)
    hidden(CODEX_TABS .. "Section7Dice")
    hidden(CODEX_GRID .. "TierHeadingDice")
    for i, item in ipairs(special.pets) do
        assert(item.kind == "token" or item.id == "sloth")
        selected("CardHit" .. i, item)
        visible(CODEX_GRID .. "DetailBaseStats")
        hidden(CODEX_GRID .. "DetailTierVal")
        hidden(CODEX_GRID .. "DetailCoinVal")
        hidden(CODEX_GRID .. "DetailStats")
        hidden(CODEX_GRID .. "DetailStatsBg")
        assert(not text(CODEX_GRID .. "DetailSkills"):find("等级 1：", 1, true))
    end
    for i = 9, 10 do deactivated("CardHit" .. i) end
    for i = 1, 5 do deactivated("FoodHit" .. i) end
    hidden(CODEX_GRID .. "FoodHeading")
    hidden("Stage/PetpediaBase/FoodsPanel")
    assert(count == 106, "all 106 raw catalogue entries must be reachable: " .. count)
    checked("codex_106")
    tap(CODEX_TABS .. "BtnCloseHit")
    hidden(CODEX_TABS .. "Heading")
    visible(SHOP .. "BtnBattleLabel")
    gold(codex_gold)
    assert(view().shop.team_slots[1].uid == codex_ally and view().shop.pets[3].id == frozen_id
        and view().shop.pets[3].frozen, "closing Petpedia must restore the same shop and team")
    context:target(physical(slot(1)))
    checked("petpedia")
    checked("shop_petpedia_return")

    tap(HUD .. "BtnSettingsHit")
    assert(text(OVERLAY .. "ModalTitle") == "设置")
    local prior_audio = view().settings.audio_mode
    local held_option, held_event = context:press(physical(OVERLAY .. "SettingsBody/ToggleSoundHit"))
    tap(OVERLAY .. "SettingsBody/ToggleExtraHit")
    context:emit(held_option, "up", held_event)
    context:emit(held_option, "click", held_event)
    assert(view().settings.audio_mode == prior_audio, "a held speed option cannot change audio after switching to advanced settings")
    assert(text(OVERLAY .. "ModalTitle") == "更多设置" and view().settings_more)
    local was_reduced = view().settings.reduce_flash
    tap(OVERLAY .. "SettingsBody/ToggleFlashHit")
    assert(view().settings.reduce_flash ~= was_reduced)
    text(OVERLAY .. "SettingsBody/ToggleFlashLabel")
    assert(not pcall(context.target, context, physical(SHOP .. "BtnRerollHit")))
    back_action("BtnConfirmHit")
    tap(HUD .. "BtnSettingsHit")
    back_action("BtnConfirmHit")
    checked("settings")

    tap(SHOP .. "BtnBattleHit")
    assert(text(OVERLAY .. "ModalTitle") == "为你的战队命名")
    for _, slot in ipairs({"ModalHeaderBg", "GuideBody", "BtnCloseHit", "BtnCloseLabel", "BtnConfirmLabel"}) do
        hidden(OVERLAY .. slot)
    end
    hidden(STANDINGS .. "Row8Heart")
    hidden(STANDINGS .. "Row8Trophy")
    for i = 1, 5 do visible("Stage/UnitBases/OfferFrame" .. i) end
    visible("Stage/UnitBases/FoodFrame1")
    assert(not pcall(context.target, context, physical(SHOP .. "BtnBattleHit")), "naming must intercept the shop battle hit")
    assert(not pcall(context.target, context, physical(OVERLAY .. "NameCommitHit")), "empty naming cannot submit")
    assert(text(OVERLAY .. "NamePreviewText") == "…的…")
    tap(OVERLAY .. "SettingsBody/ToggleSpeedHit")
    assert(text(OVERLAY .. "NamePreviewText") == text(OVERLAY .. "SettingsBody/ToggleSpeedLabel") .. "的…")
    assert(not pcall(context.target, context, physical(OVERLAY .. "NameCommitHit")), "a single word cannot submit")
    checked("name_selection_guard")
    local words = {"ToggleSound", "ToggleSpeed", "ToggleFlash", "ToggleShake", "ToggleTips", "ToggleExtra"}
    local function check_words()
        for i, key in ipairs(words) do
            local face = visible(OVERLAY .. "OverlayPlate" .. i).imageColor
            local ink = visible(OVERLAY .. "SettingsBody/" .. key .. "Label").fontColor
            check_contrast(face, ink, 4.5, "name picker " .. key)
        end
    end
    check_words()
    for _, index in ipairs({2, 3, 1, 5, 6, 4}) do
        tap(OVERLAY .. "SettingsBody/" .. words[index] .. "Hit")
        check_words()
    end
    local name = text(OVERLAY .. "NamePreviewText")
    local commit_path = OVERLAY .. "NameCommitHit"
    local commit_authored = physical(commit_path)
    local pressed, event = context:press(commit_authored)
    context.env.OnDisable()
    assert(context:listenerCount(commit_authored, "click") == 0, "suspending the client must revoke the old confirmation")
    context:emit(pressed, "up", event)
    context:emit(pressed, "click", event)
    assert(view().screen == "shop" and view().completed_battles == 0, "a touch delivered during suspension must not start battle")
    context.env.OnEnable()
    assert(text(OVERLAY .. "NamePreviewText") == name, "resuming must project the pending name")
    assert(context:listenerCount(commit_authored, "click") == 1, "resuming must restore one confirmation listener")
    press_action("NameCommitHit", "OverlayPlate7")
    hidden(commit_path)
    assert(not pcall(context.target, context, commit_authored), "a repeated confirmation must not hit after battle starts")
    reveal_battle(OVERLAY .. "ModalTitle")
    assert(text(BATTLE .. "PlayerTag"):match("^%s*(.-)%s*$") == name and view().team_name == name)
    assert(view().screen == "battle" and view().battle.active and view().battle.round == 1)
    initial_entry_pose()
    hidden(BATTLE .. "Pop4")
    hidden(BATTLE .. "EnemyTag")
    local left_anchor = visible(BATTLE .. "PlayerTag").x
    context:frame(0.18)
    assert(text(BATTLE .. "Pop4") == "VS" and visible(BATTLE .. "PlayerTag").x > left_anchor)
    hidden(BATTLE .. "EnemyTag")
    context:frame(0.22)
    assert(visible(BATTLE .. "PlayerTag").y == 106 and visible(BATTLE .. "EnemyTag").x > 0,
        "the opponent arrives after the centre mark")
    local road_path = "Stage/SceneBg/RoadLower"
    local enemy_seat = view().battle.opponent_seat
    local split_scene = mode == "solo_room" and enemy_seat and enemy_seat % 3 ~= 1 or false
    assert(context:isVisible(road_path) == split_scene, "opponent scenery must follow the matching seat")
    if split_scene then assert(context:find(road_path .. "/Rim").x == 450) end
    checked("name_commit_once")

    for _, key in ipairs({"Prev", "Pause", "Next", "Speed", "Skip"}) do
        hidden(BATTLE .. "Btn" .. key .. "Bg")
        assert(not pcall(context.target, context, physical(BATTLE .. "Btn" .. key .. "Hit")))
    end
    wait_playback()
    local initial_elapsed = view().battle.elapsed_ms
    playback_frame(context, 0.15, 1)
    assert(view().battle.elapsed_ms > initial_elapsed, "automatic playback must advance")
    tap(BATTLE .. "BtnPauseHit")
    local paused_elapsed = view().battle.elapsed_ms
    playback_frame(context, 0.2, 0)
    assert(view().battle.paused and view().battle.elapsed_ms == paused_elapsed)
    for _, speed in ipairs({2, 3, 1, 2}) do
        tap(BATTLE .. "BtnSpeedHit")
        assert(view().battle.speed == speed and text(BATTLE .. "BtnSpeedLabel"):find(speed .. "x", 1, true))
        assert(view().battle.elapsed_ms == paused_elapsed and view().battle.paused, "speed alone must not resume a paused battle")
    end
    tap(BATTLE .. "BtnNextHit")
    assert(not view().battle.auto_play and text(BATTLE .. "BtnNextLabel") == "自动关")
    assert(text(BATTLE .. "BtnPauseLabel") == "步进")
    local player = client.battle_ctrl.player
    local start_time = player.clock_ms()
    local next_event_end
    for _, event in ipairs(player.event_boundaries()) do
        if event.endMs > start_time + 1e-6 then
            next_event_end = event.endMs
            break
        end
    end
    assert(next_event_end, "manual playback needs a future event boundary")
    tap(BATTLE .. "BtnPauseHit")
    assert(view().battle.stop_at_ms == next_event_end and text(BATTLE .. "BtnPauseLabel") == "暂停",
        "manual playback must target the first future event and show the running control")
    for _ = 1, 120 do
        if player.is_paused() then break end
        context:frame(0.05)
    end
    assert(view().screen == "battle" and view().battle.paused and math.abs(player.clock_ms() - next_event_end) < 1e-6,
        string.format("manual playback must stop at %.3f (actual %.3f, screen %s, paused %s)", next_event_end, player.clock_ms(), view().screen, tostring(view().battle.paused)))
    assert(text(BATTLE .. "BtnPauseLabel") == "步进")
    context:target(physical(BATTLE .. "BtnPauseHit"))
    context:frame(0.2)
    assert(player.is_paused() and math.abs(player.clock_ms() - next_event_end) < 1e-6,
        "manual playback must stay paused until the player resumes")
    for _, bar in ipairs({"BtnLobbyIcon", "BtnLobbyIcon/UpperBar", "BtnLobbyIcon/LowerBar"}) do
        local stroke = visible(HUD .. bar)
        assert(stroke.imageId == 100001 and stroke.w == 24 and stroke.h == 4, "battle menu uses three horizontal strokes")
    end
    assert(visible(BATTLE .. "PlayerSide").text == "玩家" and visible(BATTLE .. "EnemySide").text == "对手")
    assert(text("Stage/Summary") == "5" and visible("Stage/Heart1").w == 32)
    hidden("Stage/Heart2")
    checked("battle_playback")

    -- A faint can leave an empty front slot until the next advance event.
    local current_ally = view().battle.board.player[1]
    assert(not view().battle.intro_alpha and current_ally, "inspect must target a real unit after the opening")
    tap(slot(current_ally.slot))
    assert(visible(SHOP .. "Tooltip/Header").text == current_ally.name)
    text(SHOP .. "Tooltip/Body")
    hidden(SHOP .. "Tooltip/TipCoinVal")
    tap(slot(current_ally.slot))
    local ability = view().battle.ability_card
    if ability then
        assert(text(SHOP .. "Tooltip/Header") == client.pet_index.by_id[ability.unit.id].name,
            "releasing manual inspection restores the current casting animal")
    else
        hidden(SHOP .. "Tooltip/Header")
    end
    local current_enemy = view().battle.board.enemy[1]
    tap(offer(current_enemy.slot))
    assert(text(SHOP .. "Tooltip/Header"):find(current_enemy.name, 1, true))
    checked("battle_inspect")

    tap(HUD .. "BtnLobbyHit")
    assert(visible("Stage2/BattleMenu/BtnBattleLobbyIcon").imageId == 100172)
    text("Stage2/BattleMenu/BtnBattleReplayLabel")
    hidden(SHOP .. "Tooltip/Header")
    tap("Stage2/BattleMenu/BtnBattleLobbyHit")
    assert(text(OVERLAY .. "ModalTitle") == "返回大厅")
    local paper, inset = visible(OVERLAY .. "ModalPaper"), visible(OVERLAY .. "ModalHeaderBg")
    assert(paper.w - inset.w == 8 and paper.h - inset.h == 8 and inset.y == 0)
    for i = 1, 6 do
        local plate = visible(OVERLAY .. "OverlayPlate" .. i)
        assert(plate.imageId == ({106005, 106003, 106001})[(i - 1) % 3 + 1],
            "confirmation action must keep its native rim, stroke and face")
    end
    tap(OVERLAY .. "BtnCloseHit")
    hidden(OVERLAY .. "ModalTitle")
    assert(view().screen == "battle" and not view().battle.auto_play)
    checked("battle_menu")

    local battle_session, cursor = client.session, view().battle.cursor_seq
    return_prompt()
    tap(OVERLAY .. "BtnConfirmHit")
    check_lobby_state(mode)
    tap(LOBBY .. lobby_hit)
    assert(client.session == battle_session and view().screen == "battle" and view().battle.cursor_seq == cursor)
    checked("lobby_resume_battle")

    tap(BATTLE .. "BtnSkipHit")
    assert(text(SETTLEMENT .. "ModeBadge"):find(mode == "arena" and "单人竞技场" or "本地八席吃鸡", 1, true))
    assert(text("Stage/Summary") == "第 1 轮" and view().completed_battles == 1 and view().settlement.round == 1)
    assert(visible(SETTLEMENT .. "BtnToLobbyIcon").imageId == 100172)
    if mode == "solo_room" then standings_contrast(true) end
    checked("settle")
    local function settlement_confirmation(ended)
        local session_before, round_before = client.session, view().settlement.round
        return_prompt()
        assert(text(OVERLAY .. "ModalTitle") == "返回大厅")
        assert(text(OVERLAY .. "BtnCloseLabel") == (ended and "留在结算" or "继续游玩"))
        assert(text(OVERLAY .. "GuideBody"):find(ended and "本局已结束" or "当前对局进度已自动保留", 1, true))
        assert(not pcall(context.target, context, physical(SETTLEMENT .. "BtnReplayHit")))
        tap(OVERLAY .. "BtnCloseHit")
        assert(view().screen == "settlement" and client.session == session_before and view().settlement.round == round_before)
    end
    settlement_confirmation(false)
    return_prompt()
    press_action("BtnConfirmHit", "OverlayPlate6")
    tap(LOBBY .. lobby_hit)
    assert(view().screen == "settlement" and view().settlement.round == 1 and view().completed_battles == 1,
        "returning via the lobby must preserve the round result")
    checked("lobby_resume_settlement")
    tap(SETTLEMENT .. "BtnReplayHit")
    assert(text(BATTLE .. "PlayerTag"):match("^%s*(.-)%s*$") == name and view().is_replaying_battle)
    initial_entry_pose()
    wait_playback()
    tap(BATTLE .. "BtnSkipHit")
    assert(text("Stage/Summary") == "第 1 轮" and view().completed_battles == 1,
        "round replay must not settle a second battle")
    checked("replay")
    advance_round(2)
    local shelf_rim = context:assertVisible(road_path .. "/Rim")
    assert(shelf_rim.x == 0 and shelf_rim.w == 1280 and shelf_rim.imageId == 100001,
        "the shop shelf must recover its authored road after the battle scene")
    assert(visible(HUD .. "BtnLobbyIcon").imageId == 100172, "returning to shop restores the return arrow")
    checked("next_round")

    local session = client.session
    return_prompt()
    assert(text(OVERLAY .. "ModalTitle") == "返回大厅")
    tap(OVERLAY .. "BtnCloseHit")
    round(2)
    return_prompt()
    press_action("BtnConfirmHit", "OverlayPlate6")
    lobby_contrast(visible)
    check_lobby_state(mode)
    tap(LOBBY .. "BtnCodexHit")
    tap(CODEX_TABS .. "BtnCloseHit")
    check_lobby_state(mode)
    tap(LOBBY .. "BtnSettingsHit")
    tap(OVERLAY .. "BtnCloseHit")
    check_lobby_state(mode)
    checked("lobby_stable_layout")
    local other_mode = mode == "arena" and "solo_room" or "arena"
    local other_hit = mode == "arena" and "BtnRoomHit" or "BtnArenaHit"
    tap(LOBBY .. other_hit)
    assert(text(OVERLAY .. "ModalTitle") == "切换模式")
    tap(OVERLAY .. "BtnCloseHit")
    tap(LOBBY .. lobby_hit)
    round(2)
    assert(client.session == session, "cancel and continue must preserve the current match")
    checked("lobby_resume_shop")
    checked("lobby_switch_cancel")

    -- Advance through actual shop and settlement controls until the match resolves.
    local resumed_final_battle
    for expected = 2, 50 do
        round(expected)
        local shop = view().shop
        if shop.team_size < 5 and shop.pets[1].affordable and not shop.pets[1].empty then
            tap(offer(1))
            tap(slot(shop.team_size + 1))
        end
        tap(SHOP .. "BtnBattleHit")
        if view().screen == "battle" then
            reveal_battle(SHOP .. "BtnBattleLabel")
            wait_playback()
            local post = view().battle.hud_snapshot.post.player
            local room = client.session.room and client.session.room:snapshot(client.player_id)
            local final_battle = room and (room.phase == "ended" or room.active == false)
                or mode == "arena" and (post.lives == 0 or post.wins == 10)
            local count = client.completed_battles
            if final_battle then
                local original, playback = client.session, client.battle_ctrl
                assert(not playback.finished and not client.last_settlement and not client.last_completed_run)
                tap(HUD .. "BtnLobbyHit")
                tap("Stage2/BattleMenu/BtnBattleReplayHit")
                wait_playback()
                tap(BATTLE .. "BtnPauseHit")
                local position = view().battle.elapsed_ms
                return_prompt()
                tap(OVERLAY .. "BtnConfirmHit")
                check_lobby_state(mode)
                assert(view().lobby.active_round == expected)
                tap(LOBBY .. lobby_hit)
                assert(client.session == original and client.battle_ctrl == playback and client.screen == "battle")
                assert(view().battle.elapsed_ms == position and playback.paused)
                tap(HUD .. "BtnLobbyHit")
                tap("Stage2/BattleMenu/BtnMatchAbandonHit")
                assert(text(OVERLAY .. "ModalTitle") == "放弃本局")
                tap(OVERLAY .. "BtnCloseHit")
                assert(client.session == original and client.battle_ctrl == playback and client.screen == "battle")
                assert(view().battle.elapsed_ms == position and playback.paused)
                resumed_final_battle = true
            end
            tap(BATTLE .. "BtnSkipHit")
            if final_battle then
                assert(view().settlement.ended and client.completed_battles == count + 1 and client.last_completed_run)
                checked("lobby_resume_final_battle")
            end
        else
            hidden(OVERLAY .. "ScrimHit")
        end
        assert(view().settlement.round == expected and text("Stage/Summary") == "第 " .. expected .. " 轮")
        if view().settlement.ended then break end
        advance_round(expected + 1)
    end
    assert(view().settlement.ended and client.last_completed_run and client.last_completed_run.mode == mode,
        "player inputs must reach a terminal match")
    assert(resumed_final_battle, "the native flow must resume the original playback before the final settlement")
    text(SETTLEMENT .. "ResultTitle")
    assert(text(SETTLEMENT .. "BtnNextRoundLabel") == "再来一局")
    if mode == "solo_room" then
        tap(SETTLEMENT .. "BtnFastForwardHit")
        assert(view().settlement.room_ended, "eliminated Solo Room player must reach the final standings")
        standings_panel()
        for r = 1, 8 do
            assert(text("Stage2/StandingsTable/Row" .. r .. "Rank") == "#" .. r)
            text("Stage2/StandingsTable/Row" .. r .. "Text")
        end
        checked("room_final_standings")
        tap(OVERLAY .. "BtnCloseHit")
    end
    settlement_confirmation(true)
    local terminal_count, final_run = client.completed_battles, client.last_completed_run
    tap(SETTLEMENT .. "BtnReplayHit")
    wait_playback()
    assert(view().is_replaying_battle and not view().can_continue)
    tap(HUD .. "BtnLobbyHit")
    hidden("Stage2/BattleMenu/BtnMatchAbandonHit")
    tap("Stage2/BattleMenu/BtnBattleLobbyHit")
    assert(text(OVERLAY .. "GuideBody"):find("本局已结束", 1, true))
    tap(OVERLAY .. "BtnCloseHit")
    tap(BATTLE .. "BtnSkipHit")
    assert(view().settlement.ended and client.completed_battles == terminal_count and client.last_completed_run == final_run)
    checked("terminal_replay_unresumable")
    if mode == "arena" then
        return_prompt()
        press_action("BtnConfirmHit", "OverlayPlate6")
        check_lobby_state(nil)
        tap(LOBBY .. lobby_hit)
    else
        tap(SETTLEMENT .. "BtnNextRoundHit")
    end
    round(1)
    gold(10)
    assert(client.session ~= session and view().mode == mode)
    checked("terminal_restart")

    return_prompt()
    press_action("BtnConfirmHit", "OverlayPlate6")
    check_lobby_state(mode)
    local restarted = client.session
    tap(LOBBY .. lobby_hit)
    assert(client.session == restarted and view().screen == "shop" and not view().confirm_abandon)
    return_prompt()
    press_action("BtnConfirmHit", "OverlayPlate6")
    tap(LOBBY .. other_hit)
    assert(text(OVERLAY .. "ModalTitle") == "切换模式")
    tap(OVERLAY .. "BtnConfirmHit")
    round(1)
    gold(10)
    assert(client.session ~= restarted and view().mode == other_mode)
    checked("lobby_switch_confirm")
    checked("lobby_reopen")

    for _, phase in ipairs({"shop", "battle", "settlement"}) do
        local before = client.session
        if phase ~= "shop" then
            local team_size = view().shop.team_size
            tap(offer(1)); tap(slot(team_size + 1))
            tap(SHOP .. "BtnBattleHit")
            if view().team_name_picker then
                tap(OVERLAY .. "SettingsBody/ToggleSoundHit")
                tap(OVERLAY .. "SettingsBody/ToggleTipsHit")
                tap(OVERLAY .. "NameCommitHit")
            end
            assert(view().screen == "battle")
            wait_playback()
            tap(BATTLE .. "BtnPauseHit")
            if phase == "settlement" then tap(BATTLE .. "BtnSkipHit") end
        end
        assert(view().screen == phase)
        local battle = view().battle and view().battle.cursor_seq
        local result = client.last_settlement
        local balance = view().shop and view().shop.gold
        match_menu()
        if phase == "shop" then
            tap(SHOP .. "BtnBattleHit")
            assert(view().screen == "shop" and not view().team_name_picker and client.battle_menu_open)
        elseif phase == "settlement" then
            tap(SETTLEMENT .. "BtnReplayHit")
            assert(view().screen == "settlement" and not view().is_replaying_battle and client.battle_menu_open)
        end
        tap("Stage2/BattleMenu/BtnMatchAbandonHit")
        assert(text(OVERLAY .. "ModalTitle") == "放弃本局")
        tap(OVERLAY .. "BtnCloseHit")
        assert(view().screen == phase and client.session == before and client.last_settlement == result)
        if phase == "shop" then
            gold(balance)
            tap(SHOP .. "BtnRerollHit")
            gold(balance - 1)
        elseif phase == "battle" then
            assert(view().battle.cursor_seq == battle)
            tap(BATTLE .. "BtnPauseHit")
            assert(not client.battle_ctrl.paused)
            tap(BATTLE .. "BtnPauseHit")
        else
            tap(SETTLEMENT .. "BtnReplayHit")
            wait_playback()
            tap(BATTLE .. "BtnSkipHit")
            assert(view().settlement.round == result.round)
        end
        match_menu()
        tap("Stage2/BattleMenu/BtnMatchAbandonHit")
        tap(OVERLAY .. "BtnConfirmHit")
        assert(client.session == nil and client.screen == "lobby")
        check_lobby_state(nil)
        tap(LOBBY .. other_hit)
        round(1)
        gold(10)
        assert(client.session ~= before and view().mode == other_mode)
        checked("match_abandon_" .. phase)
    end

    return_prompt()
    tap(OVERLAY .. "BtnConfirmHit")
    local exit_count = #exits()
    tap(LOBBY .. "BtnExitHit")
    assert(text(OVERLAY .. "BtnConfirmLabel") == "确认退出")
    tap(OVERLAY .. "BtnCloseHit")
    assert(#exits() == exit_count)
    tap(LOBBY .. "BtnExitHit")
    press_action("BtnConfirmHit", "OverlayPlate6")
    local signals = exits()
    assert(#signals == exit_count + 1 and #signals[#signals] == 5,
        "only confirming exit must emit one native AP_StageExit with five fields")
    checked("exit_signal")

    context.env.OnDestroy()
    local after_play = context:assertSingleRoot()
    assert(after_play.stageId == root.stageId and after_play.overlayChromeId == root.overlayChromeId,
        "the original in-group UI must survive every page switch and restart")
    return checkpoints
end

return function(new_context)
    return {
        arena = play_mode(new_context, "arena", "BtnArenaHit"),
        solo_room = play_mode(new_context, "solo_room", "BtnRoomHit"),
    }
end
