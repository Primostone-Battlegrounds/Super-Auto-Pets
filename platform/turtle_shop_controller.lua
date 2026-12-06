-- Shop interaction state machine, drag/click router, and UI feedback emitter.
local audio_catalog = require("autopets.audio_catalog")
local petpedia = require("turtle_petpedia")
local shop_vm = require("turtle_shop_viewmodel")

local ctrl = {}
ctrl.__index = ctrl
ctrl.error_message = shop_vm.error_message

function ctrl.new(opts)
    opts = opts or {}
    return setmetatable({
        catalog = opts.catalog,
        art = opts.art,
        pet_index = opts.pet_index,
        selection = nil,
        hovered = nil,
        feedback_seq = 0,
        feedback_queue = {},
        last_feedback = nil,
    }, ctrl)
end

function ctrl:reset() self.selection = nil; self.hovered = nil end
function ctrl:clear_last_feedback() self.last_feedback = nil end
function ctrl:reset_round() self.selection = nil; self.hovered = nil; self.last_feedback = nil end

function ctrl:emit_feedback(event)
    self.feedback_seq = self.feedback_seq + 1
    local key = event.soundKey or (event.kind == "error" and "error" or nil)
    local cue = key and audio_catalog.get(key) or nil
    local item = {
        seq = self.feedback_seq, kind = event.kind, soundKey = key,
        staticId = cue and cue.staticId or nil, slot = event.slot,
        target_slot = event.target_slot, offer_index = event.offer_index,
        item_id = event.item_id, text = event.text or "", reason = event.reason,
        gold_delta = event.gold_delta or 0,
    }
    self.feedback_queue[#self.feedback_queue + 1] = item
    self.last_feedback = item
    return item
end

function ctrl:drain_feedback()
    local out = self.feedback_queue
    self.feedback_queue = {}
    return out
end

function ctrl:peek_feedback()
    local out = {}
    for i, ev in ipairs(self.feedback_queue) do out[i] = ev end
    return out
end

local function item_name(self, id, kind)
    local entry = petpedia.get(id, kind, self.pet_index)
    return entry and entry.name or tostring(id)
end

local function emit_side_effects(self, before_snap, after_snap)
    if not before_snap or not after_snap then return end
    local prev_levels = {}
    for _, unit in ipairs(before_snap.team or {}) do
        if unit.uid then prev_levels[unit.uid] = unit.level end
    end
    for _, unit in ipairs(after_snap.team or {}) do
        local old_lv = unit.uid and prev_levels[unit.uid]
        if old_lv and unit.level > old_lv then
            self:emit_feedback({
                kind = "level_up", soundKey = "level_up", slot = unit.slot, item_id = unit.id,
                text = string.format("%s 升至 Lv%d！", item_name(self, unit.id), unit.level),
            })
        end
    end
    local next_rewards = after_snap.rewards or {}
    for i = #(before_snap.rewards or {}) + 1, #next_rewards do
        local rw = next_rewards[i]
        if rw then
            self:emit_feedback({
                kind = "reward", soundKey = "reward", offer_index = i, item_id = rw.id,
                text = string.format("获得升级奖励：%s！", item_name(self, rw.id, "pet")),
            })
        end
    end
end

local function emit_action_feedback(self, action, cmd, before_snap, after_snap, gold_delta, is_server)
    if action == "buy" or action == "combine" then
        local shelf = cmd.reward and before_snap.rewards or before_snap.pets
        local id = shelf and shelf[cmd.offer] and shelf[cmd.offer].id or ""
        local is_buy = action == "buy"
        self:emit_feedback({
            kind = is_buy and "buy" or "merge", soundKey = is_buy and "buy" or "merge",
            offer_index = cmd.offer, target_slot = cmd.target, item_id = id, gold_delta = gold_delta,
            text = string.format(is_buy and "购入 %s。" or "购买并合并 %s！", item_name(self, id, "pet")),
        })
    elseif action == "merge" then
        local id = (before_snap.team or {})[cmd.from] and before_snap.team[cmd.from].id or ""
        self:emit_feedback({
            kind = "merge", soundKey = "merge", slot = cmd.from, target_slot = cmd.to,
            item_id = id, gold_delta = gold_delta,
            text = string.format("队内合并 %s！", item_name(self, id)),
        })
    elseif action == "sell" then
        local id = (before_snap.team or {})[cmd.target] and before_snap.team[cmd.target].id or ""
        self:emit_feedback({
            kind = "sell", soundKey = "sell", slot = cmd.target, item_id = id, gold_delta = gold_delta,
            text = string.format("出售 %s，获得 +%d 金币。", item_name(self, id), math.max(0, gold_delta)),
        })
    elseif action == "move" then
        self:emit_feedback({
            kind = "swap", soundKey = "swap", slot = cmd.from, target_slot = cmd.to,
            text = string.format("已调整站位 %d ⇄ %d。", cmd.from, cmd.to),
        })
    elseif action == "reroll" then
        self:emit_feedback({
            kind = "reroll", soundKey = "reroll", gold_delta = gold_delta,
            text = "已刷新商店货架（保留冻结项）。",
        })
    elseif action == "freeze" then
        local b_shelf = ({pet = before_snap.pets, food = before_snap.foods, reward = before_snap.rewards})[cmd.kind]
        local b_item = b_shelf and b_shelf[cmd.offer]
        local shelf = ({pet = after_snap.pets, food = after_snap.foods, reward = after_snap.rewards})[cmd.kind]
        local item = shelf and shelf[cmd.offer]
        local id = (item and item.id) or (b_item and b_item.id) or ""
        local lbl = item_name(self, id, cmd.kind == "food" and "food" or "pet")
        if is_server and b_item and item and b_item.frozen == item.frozen then
            local want_freeze = cmd.frozen ~= nil and (cmd.frozen == true) or (not b_item.frozen)
            self:emit_feedback({
                kind = want_freeze and "freeze" or "unfreeze", soundKey = want_freeze and "freeze" or "unfreeze",
                offer_index = cmd.offer, item_id = id,
                text = string.format(want_freeze and "正在冻结 %s…" or "正在解冻 %s…", lbl),
            })
        else
            local frozen = item and item.frozen == true
            self:emit_feedback({
                kind = frozen and "freeze" or "unfreeze", soundKey = frozen and "freeze" or "unfreeze",
                offer_index = cmd.offer, item_id = id,
                text = string.format("%s %s。", frozen and "已冻结" or "已解冻", lbl),
            })
        end
    elseif action == "feed" then
        local offer = (before_snap.foods or {})[cmd.offer]
        local food_id = offer and offer.id or ""
        local unit = cmd.target and (before_snap.team or {})[cmd.target]
        self:emit_feedback({
            kind = "feed", soundKey = "feed", offer_index = cmd.offer, target_slot = cmd.target,
            item_id = food_id, gold_delta = gold_delta,
            text = unit and string.format("喂食 %s 给 %s。", item_name(self, food_id, "food"), item_name(self, unit.id))
                or string.format("使用了 %s。", item_name(self, food_id, "food")),
        })
        if food_id == "sleeping_pill" and unit then
            self:emit_feedback({
                kind = "faint", soundKey = "faint", slot = cmd.target, item_id = unit.id,
                text = string.format("%s 服用安眠药触发阵亡效果！", item_name(self, unit.id)),
            })
        end
    end
end

function ctrl:execute(backend, action, cmd)
    local before_snap = backend.get_shop_snapshot()
    if not before_snap then
        local msg = shop_vm.error_message("wrong_phase")
        self:emit_feedback({kind = "error", reason = "wrong_phase", text = msg})
        return nil, "wrong_phase", msg
    end
    local ok, reason = backend.apply_shop_action(action, cmd)
    if not ok then
        local ctx_hint = action
        if action == "buy" and #(before_snap.team or {}) >= 5 then ctx_hint = "buy_full"
        elseif action == "feed" then
            local offer = (before_snap.foods or {})[cmd.offer]
            if offer and shop_vm.RANDOM_FOODS[offer.id] and #(before_snap.team or {}) == 0 then
                ctx_hint = "feed_empty"
            elseif offer and not shop_vm.AUTO_FOODS[offer.id] then
                ctx_hint = "feed_target"
            end
        end
        local msg = shop_vm.error_message(reason, ctx_hint)
        self:emit_feedback({kind = "error", reason = reason, text = msg, slot = cmd.target, offer_index = cmd.offer})
        return nil, reason, msg
    end
    local after_snap = backend.get_shop_snapshot()
    local gold_delta = (after_snap and after_snap.gold or 0) - (before_snap.gold or 0)
    local is_server = type(backend.is_server_authoritative) == "function" and backend.is_server_authoritative() == true
    self.selection = nil
    self.hovered = nil
    emit_action_feedback(self, action, cmd, before_snap, after_snap, gold_delta, is_server)
    emit_side_effects(self, before_snap, after_snap)
    return true
end

function ctrl:select(snap, kind, index)
    if not snap then self.selection = nil; return nil, "wrong_phase" end
    local bucket = ({team = snap.team, pet = snap.pets, food = snap.foods, reward = snap.rewards})[kind]
    if not bucket or not bucket[index] then
        self.selection = nil
        return nil, kind == "team" and "empty_slot" or "missing_offer"
    end
    self.selection = {kind = kind, index = index}
    return true
end

function ctrl:set_hover(snap, kind, index)
    local prev = self.hovered
    if not snap or not kind then
        self.hovered = nil
        return prev ~= nil
    end
    local bucket = ({team = snap.team, pet = snap.pets, food = snap.foods, reward = snap.rewards})[kind]
    if not bucket or not bucket[index] then
        self.hovered = nil
        return prev ~= nil
    end
    if prev and prev.kind == kind and prev.index == index then return false end
    self.hovered = {kind = kind, index = index}
    return true
end

function ctrl:clear_hover(kind, index)
    local prev = self.hovered
    if not prev then return false end
    if kind ~= nil and (prev.kind ~= kind or (index ~= nil and prev.index ~= index)) then return false end
    self.hovered = nil
    return true
end

function ctrl:click_slot(backend, kind, index, opts)
    local snap = backend.get_shop_snapshot()
    if not snap then return nil, "wrong_phase", shop_vm.error_message("wrong_phase") end
    local sel = self.selection
    if not sel then
        local ok, reason = self:select(snap, kind, index)
        return ok, ok and "selected" or reason
    end
    if sel.kind == kind and sel.index == index then
        if kind == "food" and snap.foods[index] and shop_vm.AUTO_FOODS[snap.foods[index].id] then
            return self:execute(backend, "feed", {offer = index, target = nil})
        end
        self.selection = nil
        return true, "deselected"
    end
    if kind == "team" and (sel.kind == "pet" or sel.kind == "reward" or sel.kind == "team") then
        return self:drop(backend, sel.kind, sel.index, "team", index, opts)
    end
    if kind == "team" and sel.kind == "food" then
        -- BEGIN SOLO SINGLE ROOT
        if not backend.is_server_authoritative or not backend.is_server_authoritative() then
            return self:drop(backend, "food", sel.index, "team", index)
        end
        -- END SOLO SINGLE ROOT
        return self:execute(backend, "feed", {offer = sel.index, target = index})
    end
    local ok, reason = self:select(snap, kind, index)
    return ok, ok and "selected" or reason
end

function ctrl:drop(backend, src_kind, src_idx, dst_kind, dst_idx, opts)
    opts = opts or {}
    local snap = backend.get_shop_snapshot()
    if not snap then
        local msg = shop_vm.error_message("wrong_phase")
        self:emit_feedback({kind = "error", reason = "wrong_phase", text = msg})
        return nil, "wrong_phase", msg
    end
    local team = snap.team or {}
    -- BEGIN SOLO SINGLE ROOT
    if not backend.is_server_authoritative or not backend.is_server_authoritative() then
        if (src_kind == "pet" or src_kind == "reward") and dst_kind == "team" then
            local is_reward = src_kind == "reward"
            local offer = (is_reward and snap.rewards or snap.pets or {})[src_idx]
            local action, target = shop_vm.team_drop(src_kind, src_idx, offer, dst_idx, team[dst_idx], #team, opts)
            return self:execute(backend, action, {offer = src_idx, target = target, reward = is_reward})
        elseif src_kind == "team" and dst_kind == "team" then
            local action, target = shop_vm.team_drop(src_kind, src_idx, team[src_idx], dst_idx, team[dst_idx], #team, opts)
            if not action then self:reset(); return true, "deselected" end
            return self:execute(backend, action, {from = src_idx, to = target})
        elseif src_kind == "food" and (dst_kind == "team" or dst_kind == "board") then
            local offer = (snap.foods or {})[src_idx]
            local slot = dst_kind == "team" and dst_idx or nil
            local target, context = shop_vm.food_drop(offer, slot, team[slot] ~= nil, #team)
            if context then
                local msg = shop_vm.error_message("invalid_position", context)
                self:emit_feedback({kind = "error", reason = "invalid_position", text = msg, offer_index = src_idx})
                return nil, "invalid_position", msg
            end
            return self:execute(backend, "feed", {offer = src_idx, target = target})
        end
    end
    -- END SOLO SINGLE ROOT
    -- BEGIN LEGACY OVERLAY
    if (src_kind == "pet" or src_kind == "reward") and dst_kind == "team" then
        local is_reward = src_kind == "reward"
        local offer = (is_reward and snap.rewards or snap.pets or {})[src_idx]
        if not offer then return self:execute(backend, "buy", {offer = src_idx, target = dst_idx, reward = is_reward}) end
        if dst_idx and team[dst_idx] and team[dst_idx].id == offer.id and not opts.no_combine then
            return self:execute(backend, "combine", {offer = src_idx, target = dst_idx, reward = is_reward})
        end
        local pos = dst_idx and #team < 5 and math.min(dst_idx, #team + 1) or dst_idx
        return self:execute(backend, "buy", {offer = src_idx, target = pos, reward = is_reward})
    end
    if src_kind == "food" and (dst_kind == "team" or dst_kind == "board") then
        local target = dst_kind == "team" and dst_idx or nil
        local offer = (snap.foods or {})[src_idx]
        if offer then
            local is_auto = shop_vm.AUTO_FOODS[offer.id] == true
            if is_auto and (not target or not team[target]) then target = nil end
            if offer.id ~= "canned_food" and #team == 0 then
                local msg = shop_vm.error_message("invalid_position", "feed_empty")
                self:emit_feedback({kind = "error", reason = "invalid_position", text = msg, offer_index = src_idx})
                return nil, "invalid_position", msg
            end
            if not is_auto and (not target or not team[target]) then
                local msg = shop_vm.error_message("invalid_position", "feed_target")
                self:emit_feedback({kind = "error", reason = "invalid_position", text = msg, offer_index = src_idx})
                return nil, "invalid_position", msg
            end
        end
        return self:execute(backend, "feed", {offer = src_idx, target = target})
    end
    if src_kind == "team" and dst_kind == "team" then
        local src, dst = team[src_idx], dst_idx and team[dst_idx]
        if opts.merge or (opts.prefer_merge and src and dst and src.id == dst.id and src_idx ~= dst_idx and (dst.level or 1) < 3) then
            return self:execute(backend, "merge", {from = src_idx, to = dst_idx})
        end
        return self:execute(backend, "move", {from = src_idx, to = dst_idx and math.min(dst_idx, #team) or dst_idx})
    end
    -- END LEGACY OVERLAY
    if src_kind == "team" and dst_kind == "sell" then
        return self:execute(backend, "sell", {target = src_idx})
    end
    if (src_kind == "pet" or src_kind == "food" or src_kind == "reward") and dst_kind == "freeze" then
        return self:execute(backend, "freeze", {kind = src_kind, offer = src_idx, frozen = opts.frozen})
    end
    local msg = shop_vm.error_message("invalid_action")
    self:emit_feedback({kind = "error", reason = "invalid_action", text = msg})
    return nil, "invalid_action", msg
end

function ctrl:build_view_model(snap)
    local result, next_sel, next_hov = shop_vm.build(snap, self.selection, self.catalog, self.art, self.pet_index, self.hovered)
    self.selection, self.hovered = next_sel, next_hov
    return result
end

return ctrl
