-- Shared strict Tooltip regression assertions (TASK-80 Step 3):
--   1. Authoritative catalog coverage & consistency (61 animals x Lv1-3 + 27 foods + 11 perks + 7 tokens x Lv1-3 = 106)
--   2. Zero-char-loss wrapping, zero ellipsis, Chinese kinsoku, and atomic token integrity
--   3. Conservative official Unity client space-word-wrap & vertical height margin guard
--   4. Safe viewport bounds [-632, 632] x [-249, 294], Coach Toast [-301, 301] / y > -198, and 300px fixed width
local catalog = require("autopets.turtle.catalog")
local petpedia = require("turtle_petpedia")
local common = require("turtle_ui_common")
local layout = require("turtle_ui_shop_tooltip")

local M = {}

-- Official Unity client conservative metrics (stricter than ~17.0 CJK cols / ~21-22px on device)
M.UNITY_CJK_W = 1.0
M.UNITY_ASCII_W = 0.62
M.UNITY_SPACE_W = 0.45
M.BODY_MAX_COLS = 16.5
M.BODY_LINE_H = 22.0
M.PREVIEW_MAX_COLS = 13.2
M.PREVIEW_LINE_H = 19.5

-- Safe viewport & Coach Toast geometry (1280x720 design stage)
local toast = common.COORDS.shop_toast
M.SAFE_LEFT = -632
M.SAFE_RIGHT = 632
M.SAFE_BOT = -249
M.SAFE_TOP = 294
M.CARD_W = common.COORDS.shop_tooltip_solo.w -- 300
M.CARD_RIM = 3
M.TOAST_HALF_W = toast.split_width / 2 + toast.rim_inset + 8 -- 301
M.TOAST_TOP = toast.y + toast.inner_height / 2 + toast.rim_inset + toast.max_lift -- -198

local NO_START = {
    ["，"] = true, ["。"] = true, ["、"] = true, ["："] = true, ["；"] = true,
    ["！"] = true, ["？"] = true, ["）"] = true, ["》"] = true, ["】"] = true,
}
local NO_END = { ["（"] = true, ["《"] = true, ["【"] = true }
local PREFIX_BIND = { ["★"] = true, ["攻"] = true, ["命"] = true, ["×"] = true }

local function is_atom_byte(b)
    return b ~= nil and ((b >= 48 and b <= 57) or (b >= 65 and b <= 90) or (b >= 97 and b <= 122)
        or b == 43 or b == 45 or b == 47 or b == 37 or b == 46)
end

local function is_stat_follow(b)
    return b ~= nil and ((b >= 48 and b <= 57) or b == 43 or b == 45)
end

local function first_utf8(s)
    if #s == 0 then return "" end
    local b = s:byte(1)
    if b < 128 then return s:sub(1, 1) end
    local len = b < 224 and 2 or (b < 240 and 3 or 4)
    return s:sub(1, len)
end

local function last_utf8(s)
    if #s == 0 then return "" end
    local i = #s
    while i > 1 and s:byte(i) >= 128 and s:byte(i) < 192 do i = i - 1 end
    return s:sub(i)
end

local function extract_atoms(s)
    local atoms, i, n = {}, 1, #s
    while i <= n do
        local b = s:byte(i)
        if is_atom_byte(b) then
            local j = i
            while j <= n and is_atom_byte(s:byte(j)) do j = j + 1 end
            if j - i >= 2 then atoms[#atoms + 1] = s:sub(i, j - 1) end
            i = j
        elseif b >= 128 then
            local len = b < 224 and 2 or (b < 240 and 3 or 4)
            local ch = s:sub(i, i + len - 1)
            local ni = i + len
            if PREFIX_BIND[ch] and ni <= n and is_stat_follow(s:byte(ni)) then
                local j = ni
                while j <= n and is_atom_byte(s:byte(j)) do j = j + 1 end
                atoms[#atoms + 1] = s:sub(i, j - 1)
                i = j
            else
                i = ni
            end
        else
            i = i + 1
        end
    end
    return atoms
end

function M.unity_line_width(line)
    local w, i, n = 0, 1, #line
    while i <= n do
        local b = line:byte(i)
        if b < 128 then
            w = w + (b == 32 and M.UNITY_SPACE_W or M.UNITY_ASCII_W)
            i = i + 1
        else
            local len = b < 224 and 2 or (b < 240 and 3 or 4)
            w = w + M.UNITY_CJK_W
            i = i + len
        end
    end
    return w
end

-- Conservative Unity space-priority word-wrap simulation for a single explicit line.
function M.unity_wrap_physical_lines(line, max_cols)
    if line == "" then return 1 end
    if M.unity_line_width(line) <= max_cols + 1e-6 then return 1 end
    local rows, cur, i, n = 1, 0, 1, #line
    while i <= n do
        if line:byte(i) == 32 then
            if cur + M.UNITY_SPACE_W <= max_cols + 1e-6 then
                cur = cur + M.UNITY_SPACE_W
            else
                rows, cur = rows + 1, 0
            end
            i = i + 1
        else
            local j = i
            while j <= n and line:byte(j) ~= 32 do j = j + 1 end
            local word = line:sub(i, j - 1)
            local ww = M.unity_line_width(word)
            if cur == 0 then
                if ww <= max_cols + 1e-6 then
                    cur = ww
                else
                    local k = 1
                    while k <= #word do
                        local wb = word:byte(k)
                        local cw, step
                        if wb < 128 then cw, step = M.UNITY_ASCII_W, 1
                        else cw, step = M.UNITY_CJK_W, wb < 224 and 2 or (wb < 240 and 3 or 4) end
                        if cur > 0 and cur + cw > max_cols + 1e-6 then
                            rows, cur = rows + 1, cw
                        else
                            cur = cur + cw
                        end
                        k = k + step
                    end
                end
                i = j
            elseif cur + ww <= max_cols + 1e-6 then
                cur = cur + ww
                i = j
            else
                rows, cur = rows + 1, 0
            end
        end
    end
    return rows
end

function M.assert_text_fidelity(label, wrapped, expected_raw)
    assert(type(wrapped) == "string" and wrapped ~= "", label .. ": empty text")
    assert(not wrapped:find("...", 1, true) and not wrapped:find("…", 1, true),
        label .. ": forbidden ellipsis/truncation in [" .. wrapped .. "]")
    assert(wrapped:gsub("%s+", "") == expected_raw:gsub("%s+", ""),
        string.format("%s: text mismatch wrapped=[%s] raw=[%s]", label, wrapped, expected_raw))

    local raw_counts, wrap_counts = {}, {}
    for _, atom in ipairs(extract_atoms(expected_raw)) do
        raw_counts[atom] = (raw_counts[atom] or 0) + 1
    end
    for line in (wrapped .. "\n"):gmatch("(.-)\n") do
        local fc, lc = first_utf8(line), last_utf8(line)
        assert(not NO_START[fc], string.format("%s: kinsoku leading [%s] in [%s]", label, fc, line))
        assert(not NO_END[lc], string.format("%s: kinsoku trailing [%s] in [%s]", label, lc, line))
        for _, atom in ipairs(extract_atoms(line)) do
            wrap_counts[atom] = (wrap_counts[atom] or 0) + 1
        end
    end
    for atom, cnt in pairs(raw_counts) do
        assert((wrap_counts[atom] or 0) == cnt,
            string.format("%s: atomic token [%s] split across lines (expected %d, got %d) in [%s]",
                label, atom, cnt, wrap_counts[atom] or 0, wrapped))
    end
end

function M.assert_unity_fit(label, text, field_h, max_cols, line_h)
    local explicit, total_phys = 0, 0
    for line in (text .. "\n"):gmatch("(.-)\n") do
        explicit = explicit + 1
        local phys = M.unity_wrap_physical_lines(line, max_cols)
        assert(phys == 1, string.format(
            "%s: Unity space-wrap rewrapped line %d into %d lines (w=%.2f > %.2f): [%s]",
            label, explicit, phys, M.unity_line_width(line), max_cols, line))
        total_phys = total_phys + phys
    end
    local needed_h = total_phys * line_h
    assert(needed_h < field_h, string.format(
        "%s: insufficient vertical margin (phys=%d * %.1f = %.1f >= h=%.1f): [%s]",
        label, total_phys, line_h, needed_h, field_h, text))
    return explicit, field_h - needed_h
end

function M.assert_body_and_preview(label, body_text, body_h, expected_lines, preview_text, preview_h, preview_obj)
    local raw_body = table.concat(expected_lines, "\n")
    M.assert_text_fidelity(label .. "/Body", body_text, raw_body)
    M.assert_unity_fit(label .. "/Body", body_text, body_h, M.BODY_MAX_COLS, M.BODY_LINE_H)
    if preview_obj then
        local raw_prev = common.normalize_stat_text(preview_obj.desc or "")
        M.assert_text_fidelity(label .. "/PreviewDesc", preview_text, raw_prev)
        M.assert_unity_fit(label .. "/PreviewDesc", preview_text, preview_h, M.PREVIEW_MAX_COLS, M.PREVIEW_LINE_H)
    end
end

function M.assert_card_bounds(label, x, y, w, h, opts)
    opts = opts or {}
    if opts.expect_fixed_width then
        assert(w == M.CARD_W, string.format("%s: expected fixed width %d, got %s", label, M.CARD_W, tostring(w)))
    end
    local rim = opts.rim ~= nil and opts.rim or M.CARD_RIM
    local left, right = x - w / 2 - rim, x + w / 2 + rim
    local bot, top = y - h / 2 - rim, y + h / 2 + rim
    local max_top = opts.max_top or M.SAFE_TOP
    assert(left >= M.SAFE_LEFT and right <= M.SAFE_RIGHT and top <= max_top and bot >= M.SAFE_BOT,
        string.format("%s: out of safe bounds [%.1f, %.1f]x[%.1f, %.1f] (limit [%d,%d]x[%d,%d])",
            label, left, right, bot, top, M.SAFE_LEFT, M.SAFE_RIGHT, M.SAFE_BOT, max_top))
    if opts.check_toast and left < M.TOAST_HALF_W and right > -M.TOAST_HALF_W then
        assert(bot > M.TOAST_TOP,
            string.format("%s: overlaps Coach Toast (bot=%.1f <= %.1f, x=[%.1f, %.1f])",
                label, bot, M.TOAST_TOP, left, right))
    end
    return left, right, bot, top
end

function M.build_authoritative_map()
    local auth = {}
    for _, def in ipairs(catalog.pets) do auth["pet:" .. def.id] = def end
    for _, def in ipairs(catalog.tokens) do auth["token:" .. def.id] = def end
    for _, def in ipairs(catalog.regular_foods) do auth["food:" .. def.id] = def end
    for _, def in ipairs(catalog.generated_foods) do auth["food:" .. def.id] = def end
    for _, def in ipairs(catalog.perks) do auth["perk:" .. def.id] = def end
    return auth
end

function M.assert_catalog_authority(index)
    assert(#catalog.pets == 61, "expected 61 catalog pets (60 regular + 1 rare), got " .. #catalog.pets)
    assert(#catalog.regular_foods + #catalog.generated_foods == 27, "expected 27 catalog foods")
    assert(#catalog.perks == 11, "expected 11 catalog perks, got " .. #catalog.perks)
    assert(#catalog.tokens == 7, "expected 7 catalog tokens, got " .. #catalog.tokens)
    assert(#index.all == 106, "expected 106 total index entries, got " .. #index.all)
    assert(#index.buckets.pets == 60 and #index.buckets.rare == 1, "expected 60 regular + 1 rare pet")
    assert(#index.buckets.foods == 27 and #index.buckets.perks == 11 and #index.buckets.tokens == 7)

    local auth = M.build_authoritative_map()
    local checked = 0
    for _, entry in ipairs(index.all) do
        local key = entry.art_kind .. ":" .. entry.id
        local def = assert(auth[key], "missing authoritative catalog def for " .. key)
        assert(entry.name == def.name, key .. ": name mismatch")
        local animal = entry.art_kind == "pet" or entry.art_kind == "token"
        local max_lv = animal and 3 or 1
        for lv = 1, max_lv do
            local raw_def_desc = type(def.desc) == "table" and (def.desc[lv] or def.desc[1]) or def.desc
            local norm_def = petpedia.normalize_stat_text(raw_def_desc or "")
            assert(entry.desc[lv] == norm_def,
                string.format("%s lv%d: petpedia desc mismatch [%s] vs catalog [%s]", key, lv, entry.desc[lv], norm_def))
            local tip = petpedia.build_tooltip({
                id = entry.id,
                kind = animal and "team" or entry.art_kind,
                entry_kind = entry.art_kind,
                unit = animal and { uid = 1, id = entry.id, level = lv, attack = def.attack or 1, health = def.health or 1 } or nil,
                offer = entry.art_kind == "food" and { id = entry.id, cost = entry.cost } or nil,
            }, nil, nil, index)
            local lines = layout.text(tip, tip.preview ~= nil)
            local bh, dh, _, btxt, ptxt = layout.measure(lines, tip.preview)
            local expected_core = entry.art_kind == "food" and norm_def
                or (tip.trigger_label .. " → " .. petpedia.strip_leading_trigger(norm_def, tip.trigger_label))
            assert(lines[1] == expected_core,
                string.format("%s lv%d: tooltip line1 [%s] ~= authoritative [%s]", key, lv, tostring(lines[1]), expected_core))
            M.assert_body_and_preview(key .. "/lv" .. lv, btxt, bh, lines, ptxt, dh, tip.preview)
            checked = checked + 1
        end
    end

    -- Explicit Snail Lv1/Lv2/Lv3 full-text regression check
    for lv = 1, 3 do
        local snail_tip = petpedia.build_tooltip({
            id = "snail", kind = "team",
            unit = { uid = 1, id = "snail", level = lv, attack = 2, health = 3 },
        }, nil, nil, index)
        local lines = layout.text(snail_tip, false)
        local bh, _, _, btxt = layout.measure(lines, nil)
        local expected = string.format("若上场战败，身前最近至多三名友军各获得 +%d 攻击。", lv)
        local unwrapped = btxt:gsub("\n", "")
        assert(unwrapped:find(expected, 1, true),
            string.format("Snail Lv%d missing expected copy [%s] in [%s]", lv, expected, unwrapped))
        M.assert_body_and_preview("snail/lv" .. lv, btxt, bh, lines)
    end
    return checked
end

return M
