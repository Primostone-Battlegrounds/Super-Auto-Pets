-- Pure Shop ViewModel builder and friendly Chinese error message formatter.
local petpedia = require("turtle_petpedia")

local vm = {}

vm.AUTO_FOODS = {canned_food = true, salad_bowl = true, sushi = true, pizza = true}
vm.RANDOM_FOODS = {salad_bowl = true, sushi = true, pizza = true}

local ERROR_MESSAGES = {
    insufficient_gold = "金币不足，无法执行该操作。",
    missing_offer = "该货位已售罄或不存在。",
    invalid_position = "目标站位无效或阵容已满（最多 5 只）。",
    invalid_slot = "所选站位或货位无效。",
    empty_slot = "该站位当前没有小动物。",
    invalid_selection = "所选目标无效。",
    invalid_merge = "只能合并同种小动物。",
    invalid_freeze = "该货位无法冻结或解冻。",
    empty_team = "阵容为空，请先购买至少一只小动物再出战！",
    wrong_phase = "当前阶段无法执行该操作。",
    invalid_action = "当前不可执行该商店操作。",
    invalid_command = "无效的商店指令。",
    invalid_reward = "奖励货位参数无效。",
    trigger_limit = "技能触发次数已达上限，操作已安全回滚。",
    action_in_progress = "操作正在处理中，请稍候。",
    disconnected = "当前连接已断开，请先恢复连接。",
    not_disconnected = "当前处于正常连接状态，无需重连。",
    reconnect_expired = "断线重连已超时，席位已移交托管或判负。",
    stale_round = "回合状态已更新，请同步后再操作。",
    invalid_sequence = "操作序号不同步，请重试。",
    sequence_conflict = "操作序号冲突，已以最新状态为准。",
    invalid_request = "请求格式无效，请重试。",
    invalid_time = "房间时钟参数无效。",
    invalid_player = "玩家标识无效。",
    invalid_ghost = "镜像战队数据无效。",
    room_full = "房间已满，无法加入。",
    not_enough_players = "房间人数不足，暂时无法开局。",
    not_in_room = "当前不在联机房间内。",
    already_ready = "本回合已确认出战，请等待其他玩家。",
    seat_eliminated = "当前席位已被淘汰，无法继续操作。",
    inactive_player = "当前席位已淘汰或由托管接管。",
    unknown_player = "未找到当前玩家席位。",
    invalid_speed = "战斗倍速只能设为 1x、2x 或 3x。",
    invalid_mode = "不支持的游戏模式。",
    invalid_settings = "设置参数无效。",
    invalid_screen = "目标页面不存在。",
    invalid_snapshot = "远程对局快照无效。",
    no_battle = "当前没有可播放的战斗录像。",
    no_active_match = "当前没有可继续的对局。",
    match_ended = "本局游戏已结束，请再来一局或返回大厅。",
}

function vm.error_message(reason, context)
    if reason == "insufficient_gold" and context == "reroll" then
        return "金币不足，刷新商店需要 1 金币。"
    end
    if reason == "invalid_position" then
        if context == "buy_full" then
            return "阵容已满（5/5），可合并同名友军或先出售一名队员。"
        elseif context == "feed_empty" then
            return "场上还没有小动物，先买一只宠物上阵再喂食（未消耗金币）。"
        elseif context == "feed_target" then
            return "请点选或拖到一名友军身上喂食（未消耗金币）。"
        end
    end
    return ERROR_MESSAGES[reason] or "操作未能完成，请稍后重试。"
end

-- BEGIN SOLO SINGLE ROOT
-- Resolve the same board address for the pointer preview and the domain command.
-- The caller still submits failing commands so the backend can return its reason.
function vm.team_drop(kind, from, source, to, target, team_size, opts)
    if kind == "pet" or kind == "reward" then
        if source and target and source.id == target.id and not opts.no_combine then
            return "combine", to
        end
        local position = to and team_size < 5 and math.min(to, team_size + 1) or to
        return "buy", position, team_size >= 5 and "invalid_position" or nil
    elseif kind == "team" then
        if opts.merge or (opts.prefer_merge and source and target and source.id == target.id
            and from ~= to and (target.level or 1) < 3) then
            return "merge", to
        end
        local position = to and math.min(to, team_size) or to
        if source and position == from then return nil, position end
        return "move", position
    end
end

function vm.food_drop(source, target, occupied, team_size)
    if not source then return target end
    if source.id ~= "canned_food" and team_size == 0 then return nil, "feed_empty" end
    if vm.AUTO_FOODS[source.id] then return occupied and target or nil end
    if not occupied then return nil, "feed_target" end
    return target
end
-- END SOLO SINGLE ROOT

local function build_offer(snap, kind, index, offer, selection, pet_index)
    local selected = selection and selection.kind == kind and selection.index == index or false
    if not offer then
        return {index = index, kind = kind, empty = true, selected = false}
    end
    local art_kind = kind == "food" and "food" or "pet"
    local entry = petpedia.get(offer.id, art_kind, pet_index)
    local atk, hp
    if kind ~= "food" then
        atk = math.min(50, ((entry and entry.attack) or 1) + (snap.shop_buff_atk or 0))
        hp = math.min(50, ((entry and entry.health) or 1) + (snap.shop_buff_hp or 0) + (offer.health_bonus or 0))
    end
    local can_combine = false
    -- BEGIN SOLO SINGLE ROOT
    local quick_target
    if kind ~= "food" then
        local team = snap.team or {}
        for slot, ally in ipairs(team) do
            if ally.id == offer.id then
                quick_target = quick_target or slot
                if (ally.level or 1) < 3 then quick_target = slot; break end
            end
        end
        can_combine = quick_target ~= nil
        quick_target = #team < 5 and #team + 1 or quick_target
    end
    -- END SOLO SINGLE ROOT
    -- BEGIN LEGACY OVERLAY
    if kind ~= "food" then
        for _, ally in ipairs(snap.team or {}) do
            if ally.id == offer.id then can_combine = true; break end
        end
    end
    -- END LEGACY OVERLAY
    return {
        index = index, kind = kind, empty = false, id = offer.id,
        name = entry and entry.name or offer.id, en_name = entry and entry.en_name or offer.id,
        art_id = entry and entry.art_id or offer.id, art_kind = art_kind,
        tier = entry and entry.tier or 1, attack = atk, health = hp,
        cost = offer.cost, base_cost = offer.base_cost or offer.cost,
        offer_uid = offer.offer_uid,
        refreshing = snap.reroll_pending and kind ~= "reward" and not offer.frozen,
        discounted = offer.base_cost ~= nil and offer.cost < offer.base_cost,
        frozen = offer.frozen == true, affordable = (snap.gold or 0) >= offer.cost,
        can_combine = can_combine,
        -- BEGIN SOLO SINGLE ROOT
        quick_target = quick_target,
        -- END SOLO SINGLE ROOT
        auto_target = kind == "food" and vm.AUTO_FOODS[offer.id] == true or false,
        generated = entry and entry.generated == true or false,
        selected = selected,
    }
end

local function validate_target(snap, target)
    if not target then return nil end
    local k, i = target.kind, target.index
    if (k == "team" and snap.team[i]) or (k == "pet" and snap.pets[i])
        or (k == "reward" and snap.rewards[i]) or (k == "food" and snap.foods[i]) then
        return target
    end
    return nil
end

local function build_target_tooltip(snap, target, team_size, id_counts, catalog, art, pet_index)
    if not target then return nil end
    local sk, si = target.kind, target.index
    if sk == "team" and snap.team[si] then
        local unit = snap.team[si]
        local max_other_hp = 0
        for idx, other in ipairs(snap.team or {}) do
            if idx ~= si and (other.health or 0) > max_other_hp then
                max_other_hp = other.health or 0
            end
        end
        return petpedia.build_tooltip({
            kind = "team", unit = unit, slot = si, team_size = team_size,
            has_same_ally = (id_counts[unit.id] or 0) > 1,
            max_other_ally_hp = max_other_hp,
        }, catalog, art, pet_index)
    elseif (sk == "pet" and snap.pets[si]) or (sk == "reward" and snap.rewards[si]) then
        local offer = sk == "reward" and snap.rewards[si] or snap.pets[si]
        return petpedia.build_tooltip({
            kind = sk, offer = offer, index = si, gold = snap.gold, team_size = team_size,
            shop_buff_atk = snap.shop_buff_atk, shop_buff_hp = snap.shop_buff_hp,
            can_combine = (id_counts[offer.id] or 0) > 0,
        }, catalog, art, pet_index)
    elseif sk == "food" and snap.foods[si] then
        return petpedia.build_tooltip({
            kind = "food", offer = snap.foods[si], index = si, gold = snap.gold, team_size = team_size,
        }, catalog, art, pet_index)
    end
    return nil
end

function vm.build(snap, selection, catalog, art, pet_index, hovered)
    if not snap then return nil, selection, hovered end
    local next_sel = validate_target(snap, selection)
    local next_hov = validate_target(snap, hovered)
    local team, team_slots, id_counts = {}, {}, {}
    for _, unit in ipairs(snap.team or {}) do id_counts[unit.id] = (id_counts[unit.id] or 0) + 1 end
    for slot = 1, 5 do
        local unit = (snap.team or {})[slot]
        if unit then
            local entry = petpedia.get(unit.id, nil, pet_index)
            local perk_entry = unit.perk and petpedia.get(unit.perk, "perk", pet_index) or nil
            local selected = next_sel and next_sel.kind == "team" and next_sel.index == slot or false
            local item = {
                slot = slot, empty = false, uid = unit.uid, id = unit.id,
                name = entry and entry.name or unit.id, en_name = entry and entry.en_name or unit.id,
                art_id = entry and entry.art_id or unit.id, art_kind = entry and entry.art_kind or "pet",
                tier = entry and entry.tier or 1, attack = unit.attack, health = unit.health,
                base_atk = unit.base_atk, base_hp = unit.base_hp,
                temp_atk = unit.temp_atk or 0, temp_hp = unit.temp_hp or 0,
                level = unit.level, xp = unit.xp, perk = unit.perk,
                perk_name = perk_entry and perk_entry.name or nil,
                triggers_used = unit.triggers_used or 0,
                sell_value = petpedia.sell_value(unit, catalog),
                can_merge = (id_counts[unit.id] or 0) > 1, selected = selected,
            }
            team[#team + 1] = item
            team_slots[slot] = item
        else
            team_slots[slot] = {slot = slot, empty = true, selected = false}
        end
    end

    local round = snap.round or 1
    local pet_slots = round < 5 and 3 or round < 9 and 4 or 5
    local pets, foods, rewards = {}, {}, {}
    for i = 1, math.max(pet_slots, #(snap.pets or {})) do
        pets[i] = build_offer(snap, "pet", i, (snap.pets or {})[i], next_sel, pet_index)
    end
    local food_slots = math.max(snap.food_slots or (round < 3 and 1 or 2), #(snap.foods or {}))
    for i = 1, food_slots do
        foods[i] = build_offer(snap, "food", i, (snap.foods or {})[i], next_sel, pet_index)
    end
    for i = 1, #(snap.rewards or {}) do
        rewards[i] = build_offer(snap, "reward", i, snap.rewards[i], next_sel, pet_index)
    end

    local tip_target = next_hov or next_sel
    if next_sel and next_sel.kind == "food" and next_hov and next_hov.kind == "team" then
        local sel_food = (snap.foods or {})[next_sel.index]
        if sel_food and not vm.AUTO_FOODS[sel_food.id] then
            tip_target = next_sel
        end
    end
    local tooltip = build_target_tooltip(snap, tip_target, #team, id_counts, catalog, art, pet_index)

    return {
        round = round, tier = snap.tier or 1, gold = snap.gold or 0,
        shop_buff_atk = snap.shop_buff_atk or 0, shop_buff_hp = snap.shop_buff_hp or 0,
        pet_slots = pet_slots, food_slots = snap.food_slots or (round < 3 and 1 or 2),
        team = team, team_slots = team_slots, team_size = #team,
        pets = pets, foods = foods, rewards = rewards,
        selection = next_sel and {kind = next_sel.kind, index = next_sel.index} or nil,
        hovered = next_hov and {kind = next_hov.kind, index = next_hov.index} or nil,
        tooltip = tooltip, can_reroll = (snap.gold or 0) >= 1, can_battle = #team > 0,
    }, next_sel, next_hov
end

return vm
