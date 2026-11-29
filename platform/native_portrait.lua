local art = require("autopets.art")
local turtle_art

local function load_turtle_art()
    if turtle_art ~= nil then return turtle_art or nil end
    local loader = _G and rawget(_G, "require")
    if type(loader) == "function" then
        local ok, module = pcall(loader, "autopets.art_turtle")
        if ok and type(module) == "table" then
            turtle_art = module
            return turtle_art
        end
    end
    turtle_art = false
    return nil
end

local function lookup(id, kind, catalog)
    if catalog then
        if type(catalog.get) == "function" then return catalog.get(id, kind) end
        if kind and type(catalog[kind]) == "table" then return catalog[kind][id] end
        return catalog[id]
    end
    if kind ~= nil then
        local turtle = load_turtle_art()
        return turtle and turtle.get(id, kind) or nil
    end
    if art[id] then return art[id] end
    local turtle = load_turtle_art()
    return turtle and turtle.get(id) or nil
end

-- Both practice and multiplayer draw the same layered portraits. Bind the
-- control lookup and scale once per view, and repaint only when a slot changes.
return function(control, scale, catalog)
    local portraits = {}
    return function(path, id, mirrored, kind)
        local key = id and ((kind or "") .. ":" .. id .. (mirrored and ":left" or ":right")) or false
        if portraits[path] == key then return end
        portraits[path] = key
        local layers = id and assert(lookup(id, kind, catalog),
            kind and (tostring(kind) .. ":" .. tostring(id)) or tostring(id)) or {}
        for index = 1, portrait_layers or 16 do
            local node = control(path .. "/Layer" .. index)
            local layer = layers[index]
            if layer then
                local image, x, y, width, height, r, g, b = table.unpack(layer)
                node:SetActive(true)
                node:SetImage(Enum.ImageSource.StaticReference, image)
                node.imageType = Enum.ImageType.Stretch
                node:SetAnchoredPosition((mirrored and -x or x) * scale, y * scale)
                node:SetSizeDelta(width * scale, height * scale)
                node.imageColor = Color(r, g, b, 255)
            end
            node:SetVisible(layer ~= nil)
            if not layer then node:SetActive(false) end
        end
    end
end
