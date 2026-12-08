local rng = require("autopets.rng")
local M = {}

-- Add words without renumbering the existing IDs.
local prefixes = {"迷糊", "噗通", "歪头", "蹦跶", "慢吞吞", "圆滚滚", "亮晶晶", "乐呵呵"}
local suffixes = {"饭团", "松果", "纸飞机", "铃铛", "小板凳", "云朵", "茶壶", "风铃"}

function M.preview(prefixId, suffixId)
    return (prefixes[prefixId] or "…") .. "的" .. (suffixes[suffixId] or "…")
end

function M.label(prefixId, suffixId)
    if prefixes[prefixId] and suffixes[suffixId] then return M.preview(prefixId, suffixId) end
end

local function draw(stream, words)
    local available, result = {}, {}
    for id in ipairs(words) do available[id] = id end
    for i = 1, 3 do
        local id = table.remove(available, stream:int(1, #available))
        result[i] = {id = id, text = words[id]}
    end
    return result
end

function M.choices(seed)
    local stream = rng.salted(seed, 0x544e, 0x414d45)
    return {prefixes = draw(stream, prefixes), suffixes = draw(stream, suffixes)}
end

return M
