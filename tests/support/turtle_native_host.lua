-- A two-root platform adapter backed only by the built layout manifest.
local Host = {}
Host.__index = Host
local Node = {}
local WIDTH, HEIGHT = 1600, 900

local function active_in_hierarchy(node)
    while node do
        if not node.alive or not node.active then return false end
        node = node.parent
    end
    return true
end

function Node.__index(node, key)
    if key == "activeInHierarchy" then return active_in_hierarchy(node) end
    return Node[key]
end

function Node:GetChild(name)
    local child = self.alive and self.by_name[name]
    return child and child.alive and child or nil
end

function Node:FindChild(path)
    local node = self
    for name in path:gmatch("[^/]+") do
        node = node:GetChild(name)
        if not node then return nil end
    end
    return node.alive and node or nil
end

function Node:GetChildren() return self.children end
function Node:SetActive(value)
    self.host:intercept(self, "SetActive", value)
    self.active = value
end
function Node:SetVisible(value)
    self.host:intercept(self, "SetVisible", value)
    if value then
        local shows = self.host.projections
        shows[self.path] = (shows[self.path] or 0) + 1
    end
    self.visible = value
end
function Node:GetAnchoredPosition() return self.x, self.y end
function Node:GetSizeDelta() return self.w, self.h end
function Node:SetAnchoredPosition(x, y)
    self.host:intercept(self, "SetAnchoredPosition")
    self.x, self.y = x, y
end
function Node:SetSizeDelta(w, h) self.w, self.h = w, h end
function Node:GetLocalScale() return self.sx, self.sy, self.sz end
function Node:SetLocalScale(sx, sy, sz) self.sx, self.sy, self.sz = sx, sy, sz end
function Node:SetLocalRotation(rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end
function Node:GetSiblingIndex()
    for i, child in ipairs(self.parent.children) do
        if child == self then return i end
    end
end
function Node:SetSiblingIndex(index)
    local children = self.parent.children
    table.remove(children, self:GetSiblingIndex())
    table.insert(children, math.max(1, math.min(index, #children + 1)), self)
end
function Node:SetAsLastSibling() self:SetSiblingIndex(#self.parent.children) end
function Node:SetImage(_, image) self.image = image end
function Node:AddCursorEventListener(event, callback)
    assert(self.alive and self.kind == "cursorArea", "registration on invalid hit " .. self.path)
    self.host:intercept(self, "AddCursorEventListener", event)
    local callbacks = self.listeners[event] or {}
    self.listeners[event] = callbacks
    callbacks[#callbacks + 1] = callback
    self.host:intercept(self, "AfterAddCursorEventListener", event)
end
function Node:RemoveCursorEventListener(event, callback)
    self.host:intercept(self, "RemoveCursorEventListener", event)
    for i, candidate in ipairs(self.listeners[event] or {}) do
        if candidate == callback then
            table.remove(self.listeners[event], i)
            return
        end
    end
    error("removing an absent listener " .. self.path .. " " .. event)
end
function Node:AddKeyEventListener() end
function Node:RemoveKeyEventListener() end

local function mount(host, parent, spec, index, omit)
    local path = parent and (parent.path == "" and spec.name or parent.path .. "/" .. spec.name) or ""
    if omit and omit[path] then return end
    local pos, size, scale = spec.position or {0, 0}, spec.size or {WIDTH, HEIGHT}, spec.scale or {1, 1}
    local colour = spec.colour and tonumber(spec.colour:sub(2), 16)
    local node = setmetatable({
        host = host, parent = parent, path = path, name = spec.name, kind = spec.kind,
        alive = true, id = index,
        visible = spec.visible ~= false, active = spec.active ~= false,
        children = {}, by_name = {}, listeners = {},
        x = pos[1], y = pos[2], w = size[1], h = size[2], sx = scale[1], sy = scale[2], sz = 1,
        image = spec.image, imageColor = colour and (colour | 0xff000000) or 0xffffffff,
        text = spec.text and spec.text.content,
    }, Node)
    if parent then
        assert(not parent.by_name[spec.name], "duplicate layout node " .. path)
        parent.by_name[spec.name] = node
        parent.children[#parent.children + 1] = node
    end
    for i, child in ipairs(spec.controls or spec.children or {}) do
        mount(host, node, child, index * 64 + i, omit)
    end
    return node
end

local function destroy(node)
    node.alive = false
    for _, child in ipairs(node.children) do destroy(child) end
end

function Host.new(layouts)
    local self = setmetatable({
        layouts = layouts, roots = {}, faults = {}, touch = 0, logs = {}, projections = {}, rootReads = 0,
    }, Host)
    self.roots[1] = mount(self, nil, layouts[1], 1)
    return self
end

function Host:reportedRoots()
    self.rootReads = self.rootReads + 1
    return {table.unpack(self.roots)}
end

function Host:mountOverlay(omit)
    assert(not self.roots[2], "overlay already mounted")
    self.roots[2] = mount(self, nil, self.layouts[2], 2, omit)
    return self.roots[2]:GetChild("Stage2")
end

function Host:unmountOverlay()
    if self.roots[2] then destroy(self.roots[2]) end
    self.roots[2] = nil
end

function Host:find(path)
    for _, root in ipairs(self.roots) do
        local node = root:FindChild(path)
        if node then return node end
    end
end

function Host:intercept(node, operation, argument)
    local fault = self.faults[operation .. " " .. node.path]
    if fault then fault(argument, node) end
end

function Host:listenerCount(path, event)
    local node = self:find(path)
    return node and #(node.listeners[event] or {}) or 0
end

function Host:listenerMetrics()
    local total, max_per_event = 0, 0
    local function walk(node)
        for _, callbacks in pairs(node.listeners) do
            total = total + #callbacks
            max_per_event = math.max(max_per_event, #callbacks)
        end
        for _, child in ipairs(node.children) do walk(child) end
    end
    for _, root in ipairs(self.roots) do walk(root) end
    return total, max_per_event
end

local function hiddenAncestor(node)
    local ancestor = node
    while ancestor do
        if not (ancestor.alive and ancestor.active and ancestor.visible) then return ancestor end
        ancestor = ancestor.parent
    end
end

function Host:isVisible(path)
    local node = self:find(path)
    return node ~= nil and hiddenAncestor(node) == nil
end

function Host:assertVisible(path)
    local node = assert(self:find(path), "missing layout control " .. path)
    local hidden = hiddenAncestor(node)
    assert(not hidden, path .. " hidden at " .. (hidden and hidden.name or ""))
    return node
end

local function center(node)
    local x, y, sx, sy = node.x, node.y, node.sx, node.sy
    local parent = node.parent
    while parent do
        x, y = parent.x + x * parent.sx, parent.y + y * parent.sy
        sx, sy = sx * parent.sx, sy * parent.sy
        parent = parent.parent
    end
    return x, y, node.w * sx / 2, node.h * sy / 2
end

local function hit(node, x, y)
    if not node.alive or not node.active or not node.visible then return end
    for i = #node.children, 1, -1 do
        local child = hit(node.children[i], x, y)
        if child then return child end
    end
    if node.kind == "cursorArea" then
        local cx, cy, half_width, half_height = center(node)
        if math.abs(x - cx) <= half_width and math.abs(y - cy) <= half_height then return node end
    end
end

function Host:hitAt(x, y)
    if math.abs(x) > WIDTH / 2 or math.abs(y) > HEIGHT / 2 then return end
    for i = #self.roots, 1, -1 do
        local node = hit(self.roots[i], x, y)
        if node then return node end
    end
end

function Host:target(path)
    local node = self:assertVisible(path)
    local x, y = center(node)
    local target = self:hitAt(x, y)
    assert(target == node, "input occluded: " .. path .. ", hit=" .. (target and target.path or "nil"))
    assert(self:listenerCount(path, "click") > 0, "missing click listener " .. path)
    return node, x, y
end

function Host:pointerEvent(x, y)
    self.touch = self.touch + 1
    return {
        touchId = self.touch,
        GetUIPos = function() return x + WIDTH / 2, y + HEIGHT / 2 end,
    }
end

function Host:tap(path)
    local target, x, y = self:target(path)
    local event = self:pointerEvent(x, y)
    for _, kind in ipairs({"down", "up", "click"}) do self:emit(target, kind, event) end
end

function Host:press(path)
    local target, x, y = self:target(path)
    local event = self:pointerEvent(x, y)
    self:emit(target, "down", event)
    return target, event
end

function Host:drag(fromPath, toPath)
    local source, x, y = self:target(fromPath)
    local _, toX, toY = self:target(toPath)
    local event = self:pointerEvent(x, y)
    self:emit(source, "down", event)
    self:emit(source, "begin", event)
    event.GetUIPos = function() return toX + WIDTH / 2, toY + HEIGHT / 2 end
    for _, kind in ipairs({"drag", "finish", "up"}) do self:emit(source, kind, event) end
end

function Host:emit(node, kind, event)
    for _, callback in ipairs({table.unpack(node.listeners[kind] or {})}) do callback(event) end
end

function Host:frame(seconds)
    assert(self.isTicking(), "frame requested while runtime updates are disabled")
    self.env.OnUpdate(seconds)
end

function Host:canvasSize() return WIDTH, HEIGHT end

return Host
