-- Solo UI paths describe roles. Only controls under script.object can own a role.
local M = {}
local unpack = table.unpack
local VIRTUAL_ROOTS = {Stage = true, Stage2 = true}
local BANK_KIND = {image = "Image", text = "Text", cursorArea = "Hit"}
local H_ALIGN = {left = "Left", centre = "Middle", right = "Right"}
local V_ALIGN = {top = "Top", middle = "Middle", bottom = "Bottom"}
local NO_TOUCH = {}

local function color(hex, opacity)
    if not hex then return nil end
    local value = assert(tonumber(hex:sub(2), 16), "invalid UI colour " .. hex)
    local r, g, b = (value >> 16) & 255, (value >> 8) & 255, value & 255
    local a = math.floor(255 * (opacity or 1) + 0.5)
    if type(Color) == "table" and Color.FromRGBA then return Color.FromRGBA(r, g, b, a) end
    if Color then return Color(r, g, b, a) end
    return (a << 24) | value
end

local function defaults(spec)
    local state = {
        pos = spec.position or {0, 0}, size = spec.size or {0, 0},
        scale = spec.scale or {1, 1}, rotation = {0, 0, spec.rotation or 0},
        visible = spec.visible ~= false, active = spec.active ~= false,
    }
    if spec.kind == "image" then
        state.image = {Enum.ImageSource.StaticReference, spec.image}
        state.imageColor = color(spec.colour, spec.opacity)
        state.imageType = Enum.ImageType and Enum.ImageType.Basic
    elseif spec.kind == "text" then
        local text = spec.text
        state.text, state.fontSize = text.content, text.fontSize
        state.fontColor = color(text.colour)
        state.bgColor = color(text.background or "#FFFFFF", text.background and text.backgroundOpacity or 0)
        state.enableOutline = text.outline == true
        state.outlineColor = color(text.outlineColour or "#000000", text.outlineOpacity)
        state.adaptiveFontSize, state.minimumFontSize = text.autoSize, text.minFontSize
        state.horizontalAlignment = Enum.TextHorizontalAlignment and Enum.TextHorizontalAlignment[H_ALIGN[text.align]]
        state.verticalAlignment = Enum.TextVerticalAlignment and Enum.TextVerticalAlignment[V_ALIGN[text.valign]]
    end
    return state
end

local function call(control, method, ...)
    local result = control[method](control, ...)
    if result == false then error("native UI rejected " .. method .. " on " .. control.name) end
    return result
end

function M.new(root, projection)
    local Cursor = Enum.CursorEventType
    local nodes, native_paths, managed = {}, {}, {}
    local selected, slots, active_listeners, dirty = {}, {}, {}, {}
    local masked = {}
    local contacts, contact_order, stale, stale_order = {}, {}, {}, {}
    local view, owner, naming_bound, scope, suspended, painting = nil, nil, nil, nil, true, false
    local ui, methods = {}, {}
    local get_node, sync

    local function native(path)
        local control = native_paths[path]
        if control and control.alive ~= false then return control end
        control = root
        for component in path:gmatch("[^/]+") do
            control = control:GetChild(component)
            if not control or control.alive == false then native_paths[path] = nil; return nil end
        end
        native_paths[path] = control
        return control
    end

    local function fixed_path(path)
        local cursor, suffix = path, ""
        while cursor do
            local mapped = projection.static[cursor]
            if mapped then return mapped .. suffix end
            local prefix, leaf = cursor:match("^(.+)/([^/]+)$")
            if not prefix then return nil end
            cursor, suffix = prefix, "/" .. leaf .. suffix
        end
    end

    local function property(node, key)
        local state = node.state
        if state[key] ~= nil then return state[key] end
        if node.fixed then return node.fixed[key] end
    end

    local function shown(node, key)
        while node do
            if property(node, key) == false then return false end
            node = node.parent
        end
        return true
    end

    local function slot_for(node)
        local path = selected[node.path]
        if path then return assert(native(path), "missing physical UI slot " .. path), path end
        if node.fixed and not (node.spec and node.spec.owner) then return node.fixed, node.physical_path end
    end

    local function transform(node)
        local own = node.state
        local pos = own.pos or {0, 0}
        local scale = own.scale or {1, 1, 1}
        local rot = own.rotation or {0, 0, 0}
        local x, y, sx, sy, sz, rz = pos[1], pos[2], scale[1], scale[2], scale[3] or 1, rot[3]
        local parent = node.parent
        while parent and not VIRTUAL_ROOTS[parent.path] do
            local p = parent.state
            local parent_pos, parent_scale, parent_rot = p.pos, p.scale, p.rotation
            if not parent_pos and parent.fixed then parent_pos = {parent.fixed:GetAnchoredPosition()} end
            if parent_scale then
                x, y = x * parent_scale[1], y * parent_scale[2]
                sx, sy = sx * parent_scale[1], sy * parent_scale[2]
                sz = sz * (parent_scale[3] or 1)
            end
            if parent_rot and parent_rot[3] ~= 0 then
                local rad = math.rad(parent_rot[3])
                local cos, sin = math.cos(rad), math.sin(rad)
                x, y = x * cos - y * sin, x * sin + y * cos
                rz = rz + parent_rot[3]
            end
            if parent_pos then x, y = x + parent_pos[1], y + parent_pos[2] end
            parent = parent.parent
        end
        return x, y, sx, sy, sz, rot[1], rot[2], rz
    end

    local function update(slot, key, value, fn)
        if slot.visual[key] ~= value then
            fn(value)
            slot.visual[key] = value
        end
    end

    local function tuple(slot, key, fn, ...)
        local values, changed = {...}, slot.visual[key] == nil
        if not changed then
            for i, value in ipairs(values) do
                if value ~= slot.visual[key][i] then changed = true; break end
            end
        end
        if changed then
            fn(unpack(values))
            slot.visual[key] = values
        end
    end

    local function detach(event, lease)
        lease.alive = false
        pcall(lease.control.RemoveCursorEventListener, lease.control, event, lease.callback)
    end

    local function remove_key(order, key)
        for i, value in ipairs(order) do
            if value == key then table.remove(order, i); return end
        end
    end

    local function clear_contact(key)
        local source = contacts[key]
        if source then
            contacts[key] = nil
            remove_key(contact_order, key)
        end
        return source
    end

    local function mark_stale(key)
        if not stale[key] then
            stale[key] = true
            stale_order[#stale_order + 1] = key
        end
        if #stale_order > 32 then stale[table.remove(stale_order, 1)] = nil end
    end

    local function stop_listening(node, listeners)
        for key, source in pairs(contacts) do
            if source == node then clear_contact(key); mark_stale(key) end
        end
        for event, lease in pairs(listeners) do detach(event, lease) end
        active_listeners[node] = nil
    end

    local function sync_events(node, control)
        local installed = active_listeners[node]
        if not installed then installed = {}; active_listeners[node] = installed end
        local events = node.events
        for event, lease in pairs(installed) do
            if not events[event] and not (event == Cursor.CursorDown and events[Cursor.CursorClick]) then
                detach(event, lease)
                installed[event] = nil
            end
        end
        local function listen(event)
            if not event or installed[event] then return end
            local lease = {alive = true, control = control}
            lease.callback = function(args, ...)
                if not lease.alive or suspended or painting or not shown(node, "visible") or not shown(node, "active") then return end
                local key = args and args.touchId or NO_TOUCH
                if event == Cursor.CursorDown then
                    clear_contact(key)
                    contacts[key], contact_order[#contact_order + 1] = node, key
                    if #contact_order > 32 then contacts[table.remove(contact_order, 1)] = nil end
                    if stale[key] then stale[key] = nil; remove_key(stale_order, key) end
                elseif event == Cursor.CursorClick then
                    local source = clear_contact(key)
                    if stale[key] or (source and source ~= node) then return end
                elseif stale[key] then
                    return
                end
                local callbacks = events[event]
                if not callbacks then return end
                local pending = {}
                for callback in pairs(callbacks) do pending[#pending + 1] = callback end
                for _, callback in ipairs(pending) do
                    if lease.alive and callbacks[callback] then callback(args, ...) end
                end
            end
            local ok, reason = pcall(call, control, "AddCursorEventListener", event, lease.callback)
            if not ok then
                detach(event, lease)
                error(reason)
            end
            installed[event] = lease
        end
        for event in pairs(events) do listen(event) end
        if events[Cursor.CursorClick] then listen(Cursor.CursorDown) end
    end

    local function invalidate_listeners(disable_input)
        for node, listeners in pairs(active_listeners) do
            local _, lease = next(listeners)
            stop_listening(node, listeners)
            if disable_input and lease and lease.control.alive ~= false then
                call(lease.control, "SetActive", false)
                local path = selected[node.path] or node.physical_path
                if slots[path] then slots[path].visual.active = nil end
            end
        end
    end

    -- A leased image must release its mask before another page uses that slot.
    local function sync_bottom_fill(control, spec)
        -- A battle cup becomes a full arc dot when the shop leases its logical role.
        local amount = spec and (spec.owner ~= "shop_aim" or view ~= "shop") and spec.bottomFill or nil
        if masked[control] == amount or not control.SetFillVertical then return end
        if amount then
            control.enableMask = true
            control:SetFillVertical(Enum.ImageFillVerticalType.Bottom, amount)
        else
            control:SetFillUnused()
            control.enableMask = false
        end
        masked[control] = amount
    end

    sync = function(node)
        local control, path = slot_for(node)
        if not control then return end
        local slot = slots[path]
        if not slot or slot.node ~= node or slot.control ~= control then
            slot = {node = node, control = control, visual = {}}
            slots[path] = slot
        end
        local state, spec = node.state, node.spec
        if spec or node.moved then
            tuple(slot, "position", function(x, y, sx, sy, sz, rx, ry, rz)
                call(control, "SetAnchoredPosition", x, y)
                call(control, "SetLocalScale", sx, sy, sz)
                call(control, "SetLocalRotation", rx, ry, rz)
            end, transform(node))
            if state.size then tuple(slot, "size", function(...) call(control, "SetSizeDelta", ...) end, unpack(state.size)) end
        end
        if state.image and state.image[2] then
            tuple(slot, "image", function(...)
                call(control, "SetImage", ...)
                slot.visual.imageType = nil
            end, unpack(state.image))
        end
        sync_bottom_fill(control, spec)
        if state.imageType then
            local id = state.image and state.image[2] or control.imageId
            -- The five non-rectangular primitives keep their own shape mode.
            if id and (id == 100001 or id > 100006) and control.imageType ~= nil then
                update(slot, "imageType", state.imageType, function(value) control.imageType = value end)
            end
        end
        for _, key in ipairs({"imageColor", "text", "fontSize", "fontColor", "bgColor", "enableOutline",
            "outlineColor", "adaptiveFontSize", "minimumFontSize", "horizontalAlignment", "verticalAlignment"}) do
            if state[key] ~= nil then update(slot, key, state[key], function(value) control[key] = value end) end
        end
        local keep_modal_parent = owner == "battle_menu" and node.path == "Stage2/Overlays"
        local visible = keep_modal_parent or shown(node, "visible")
        local active = keep_modal_parent or shown(node, "active")
        local phase = scope and scope[7]
        if phase and next(node.events) then
            active = active and (node.path == "Stage2/Overlays/ScrimHit"
                or phase.tier ~= nil and node.path == "Stage2/Overlays/BtnCloseHit")
        end
        if visible and active and next(node.events) then
            sync_events(node, control)
        elseif active_listeners[node] then
            stop_listening(node, active_listeners[node])
        end
        if node.moved or spec or state.visible ~= nil then
            update(slot, "visible", visible, function(v) call(control, "SetVisible", v) end)
        end
        if node.moved or spec or state.active ~= nil then
            update(slot, "active", active, function(v) call(control, "SetActive", v) end)
        end
    end

    local function changed(node, descendants)
        if painting or suspended then dirty[node] = true else sync(node) end
        if descendants then
            for _, child in pairs(node.children) do changed(child, true) end
        end
    end

    local function assign(node, key, value, inherited)
        node.state[key] = value
        changed(node, inherited)
    end

    function methods:GetChild(name) return get_node(self.path .. "/" .. name, self) end
    function methods:FindChild(path)
        local node = self
        for part in path:gmatch("[^/]+") do
            node = node:GetChild(part)
            if not node then return nil end
        end
        return node
    end
    function methods:GetAnchoredPosition()
        if self.state.pos then return unpack(self.state.pos) end
        if self.fixed then return self.fixed:GetAnchoredPosition() end
        return 0, 0
    end
    function methods:GetSizeDelta()
        if self.state.size then return unpack(self.state.size) end
        if self.fixed then return self.fixed:GetSizeDelta() end
        return 0, 0
    end
    function methods:SetActive(value) assign(self, "active", value, true) end
    function methods:SetVisible(value) assign(self, "visible", value, true) end
    function methods:SetAnchoredPosition(x, y)
        if self.fixed and not self.spec and not self.moved then return call(self.fixed, "SetAnchoredPosition", x, y) end
        assign(self, "pos", {x, y}, true)
    end
    function methods:SetSizeDelta(x, y)
        if self.fixed and not self.spec and not self.moved then return call(self.fixed, "SetSizeDelta", x, y) end
        assign(self, "size", {x, y})
    end
    function methods:SetLocalScale(x, y, z)
        if self.fixed and not self.spec and not self.moved then return call(self.fixed, "SetLocalScale", x, y, z or 1) end
        assign(self, "scale", {x, y, z or 1}, true)
    end
    function methods:SetLocalRotation(x, y, z)
        if self.fixed and not self.spec and not self.moved then return call(self.fixed, "SetLocalRotation", x, y, z or 0) end
        assign(self, "rotation", {x, y, z or 0}, true)
    end
    function methods:SetImage(source, image) assign(self, "image", {source, image}) end
    function methods:AddCursorEventListener(event, callback)
        local callbacks = self.events[event] or {}
        callbacks[callback] = true
        self.events[event] = callbacks
        if not painting and not suspended then sync(self) end
    end
    function methods:RemoveCursorEventListener(event, callback)
        local callbacks = self.events[event]
        if not callbacks then return end
        callbacks[callback] = nil
        if not next(callbacks) then self.events[event] = nil end
        changed(self)
    end

    local function raw_tree(path)
        return path == "Stage/SceneBg" or path == "Stage/PortraitPool"
            or path:match("^Stage/ShopFront/Tooltip/") ~= nil
            or path:match("^Stage2/ShopDetail/") ~= nil
    end

    get_node = function(path, parent)
        if nodes[path] then return nodes[path] end
        local spec, physical_path = projection.nodes[path], fixed_path(path)
        local fixed = physical_path and native(physical_path)
        if not fixed and (not spec or spec.owner and spec.kind == "cursorArea") then return nil end
        if not spec and raw_tree(path) then return fixed end
        local moved = parent and parent.spec and fixed and not spec
        local node = {
            id = path, name = path:match("[^/]+$"), path = path, parent = parent or false,
            spec = spec or false, physical_path = physical_path or false, fixed = fixed or false, moved = moved or false,
            state = spec and defaults(spec) or {}, children = {}, events = {},
        }
        if not spec and fixed then
            node.state.visible, node.state.active = fixed.visible ~= false, fixed.active ~= false
        end
        if moved then
            node.state.pos = {fixed:GetAnchoredPosition()}
            node.state.scale, node.state.rotation = {1, 1, 1}, {0, 0, 0}
        end
        setmetatable(node, {
            __index = function(self, key)
                if methods[key] then return methods[key] end
                if key == "alive" then return not self.fixed or self.fixed.alive ~= false end
                if key == "activeInHierarchy" then return shown(self, "active") end
                if key == "parent" then return nil end
                if key == "imageId" and self.state.image then return self.state.image[2] end
                return property(self, key)
            end,
            __newindex = function(self, key, value) assign(self, key, value) end,
        })
        nodes[path], managed[node] = node, true
        if parent then parent.children[path] = node end
        return node
    end

    ui.stage, ui.overlay = assert(get_node("Stage")), assert(get_node("Stage2"))

    -- The normal modal and battle menu use the same visual slots. Keep the
    -- physical modal holder available for the menu and gate its other leaves.
    local function visit_modal(node, control)
        for _, child in ipairs(control:GetChildren()) do
            local logical = assert(node:GetChild(child.name))
            if child.active ~= nil then visit_modal(logical, child) end
        end
    end
    local modal = ui.overlay:GetChild("Overlays")
    if modal then visit_modal(modal, modal.fixed) end

    local function role(path)
        local branch, relative = path:match("^(.-)/(.+)$")
        local base = branch == "Stage" and ui.stage or ui.overlay
        return assert(base:FindChild(relative), "missing UI role " .. path)
    end

    local function hide(control)
        call(control, "SetActive", false)
        call(control, "SetVisible", false)
    end

    local function build_selection(screen, mode, naming)
        local current = assert(projection.views[screen], "no UI projection for " .. tostring(screen))
        local next_paths = {}
        for index, bank in ipairs(current.banks) do
            local used = {}
            for position, path in ipairs(bank) do
                local kind = assert(BANK_KIND[projection.nodes[path].kind], "invalid bank role " .. path)
                used[kind] = (used[kind] or 0) + 1
                local slot_path = "Stage/PageChrome/PageBank" .. index .. "/" .. kind .. used[kind]
                local control = assert(native(slot_path), "missing physical UI slot " .. slot_path)
                call(control, "SetSiblingIndex", position - 1)
                next_paths[path] = slot_path
            end
        end
        for index, path in ipairs(current.underlays) do next_paths[path] = "Stage/PageUnderlays/Image" .. index end
        for path, spec in pairs(projection.nodes) do
            local show_modal = spec.owner == "modal" and mode ~= "battle_menu"
            local show_aim = spec.owner == "shop_aim" and screen == "shop" and mode ~= "standings" and not naming
            local show_inline_rank = spec.owner == "standings" and (screen == "settlement" or naming)
            if spec.owner == mode or show_modal or show_aim or show_inline_rank then
                local mapped = assert(fixed_path(path), "missing physical mapping for " .. path)
                -- A missing shared input is diagnosed by the overlay's listener preflight.
                if spec.kind ~= "cursorArea" or native(mapped) then next_paths[path] = mapped end
            end
        end
        local tooltip = native(fixed_path("Stage/ShopFront/Tooltip"))
        if current.tooltipAfter and tooltip then
            call(tooltip, "SetSiblingIndex", current.tooltipAfter)
        end
        return next_paths
    end

    local function detail_order(standings)
        if standings then return 2 end
        return 0
    end
    function ui.begin(vm, standings, session, phase)
        local mode = standings and "standings" or vm.battle_menu_open and "battle_menu" or "modal"
        local input = {vm.screen, mode, session, vm.active_overlay, vm.settings_more, vm.team_name_picker ~= nil, phase}
        local transition = suspended or not scope
        if scope then for i = 1, 7 do if scope[i] ~= input[i] then transition = true end end end
        painting = true
        if not transition then return end
        invalidate_listeners(true)
        for _, path in pairs(selected) do hide(assert(native(path), "lost physical UI slot " .. path)); slots[path] = nil end
        scope = input
        local naming = vm.team_name_picker ~= nil
        call(native("OverlayChrome/ShopDetail"), "SetSiblingIndex", detail_order(standings))
        local rank_and_aim = assert(native("OverlayChrome/RankAndAimIcons"), "missing rank and aim holder")
        local use_rank_and_aim = mode == "standings" or vm.screen == "shop" or vm.screen == "settlement" or naming
        call(rank_and_aim, "SetVisible", use_rank_and_aim)
        call(rank_and_aim, "SetActive", use_rank_and_aim)
        if view ~= vm.screen or owner ~= mode or naming_bound ~= naming or suspended then
            selected = build_selection(vm.screen, mode, naming)
            view, owner, naming_bound = vm.screen, mode, naming
            for path in pairs(selected) do
                local node = role(path)
                node.state.active, node.state.visible = node.spec.active ~= false, node.spec.visible ~= false
            end
        end
        for node in pairs(managed) do dirty[node] = true end
    end

    function ui.finish()
        for node in pairs(dirty) do sync(node) end
        dirty = {}
        painting, suspended = false, false
    end

    function ui.hold_inputs(phase)
        if not scope then return end
        scope[7] = phase
        for node in pairs(active_listeners) do sync(node) end
    end

    function ui.abort()
        painting, suspended = false, true
        invalidate_listeners()
        for _, slot in pairs(slots) do
            if selected[slot.node.path] then pcall(hide, slot.control) end
        end
        for _, path in ipairs({"Stage/PageChrome/Tooltip", "OverlayChrome/Overlays", "OverlayChrome/BattleMenu",
            "OverlayChrome/RankAndAimIcons", "OverlayChrome/ShopDetail", "OverlayChrome/CurtainTop", "OverlayChrome/CurtainBottom"}) do
            local control = native(path)
            if control then pcall(hide, control) end
        end
        slots = {}
    end

    return ui
end

return M
