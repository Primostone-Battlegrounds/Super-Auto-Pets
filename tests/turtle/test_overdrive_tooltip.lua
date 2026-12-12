package.path = "src/?.lua;platform/?.lua;" .. package.path
local petpedia = require("turtle_petpedia")
local tooltip = require("turtle_ui_shop_tooltip")
local check = require("tests.support.tooltip-assertions")

local samples, rows = 0, 0
for _, entry in ipairs(petpedia.build_index().all) do
    local previous
    for level = 1, entry.kind == "pet" and 3 or 1 do
        local tip = {kind = entry.kind, level = level, trigger_label = entry.trigger_label, desc = entry.desc}
        local raw = tooltip.text(tip)[1]
        if raw and raw ~= previous then
            local wrapped, count = tooltip.wrap_text(raw)
            local tail = wrapped:match("\n([^\n]+)$")
            assert(not tail or utf8.len(tail) > 3, entry.id .. " has a short final line: " .. wrapped)
            assert(tooltip.wrap_text(wrapped) == wrapped)
            check.assert_text_fidelity(entry.id, wrapped, raw)
            check.assert_unity_fit(entry.id, wrapped, count * 23 + 10, check.BODY_MAX_COLS, check.BODY_LINE_H)
            samples, rows = samples + 1, rows + count
        end
        previous = raw
    end
end
assert(samples >= 224)
assert(tooltip.wrap_text("购买 → 随机一名友军获得 +1 生命。"):find("\n+1 生命。", 1, true))

-- Opaque name fields must clear the 3-unit edge while leaving a gap above the tier.
local function label()
    return {
        SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
        SetSizeDelta = function(self, w, h) self.w, self.h = w, h end,
        SetVisible = function() end,
    }
end
local header, tier = label(), label()
tooltip.render_heading(header, tier, {kind = "food", name = "苹果"}, "★1", nil, true, 0, 0, false, {})
assert(header.y + header.h / 2 <= -4)
assert(header.y - header.h / 2 > tier.y + tier.h / 2)
print(("Tooltip: %d descriptions, %d rows, no short final lines"):format(samples, rows))
