-- Five native transport keys, measured against the 1280 × 720 Steam battle frames.
local common = require("turtle_ui_common")
local viewport = require("turtle_ui_viewport")
local M = {}
-- Keep the current action distinct from Skip, even when both use a step mark.
local function face(fill, alpha, ink)
    return {plate = common.hex(fill, alpha), ink = common.hex(ink)}
end
local disabled = face("#182330", 109, "#9CA8B5")
local normal = face("#081320", 134, "#FFFFFF")
local resume = face("#FFCB59", 255, "#382409")
local manual = face("#1A354B", 232, "#C6E4F7")
local accelerated = face("#084956", 226, "#A5FFF2")
local keys = {"Prev", "Pause", "Next", "Speed", "Skip"}
local x_positions = {-245, -123, 0, 123, 245}

-- Each mark uses one native geometric image and one matching image from the fixed page bank.
-- A tuple gives image, horizontal offset, width, height and rotation.
local left = {{100003, 5, 40, 33, 90}, {100001, -16, 8, 40, 0}}
local pause = {{100001, -13, 11, 40, 0}, {100001, 13, 11, 40, 0}}
local play = {{100003, 0, 40, 35, -90}}
local step = {{100003, -4, 40, 32, -90}, {100001, 16, 7, 40, 0}}
local fast = {{100003, -12, 40, 31, -90}, {100003, 12, 40, 31, -90}}

local function set_symbol(node, image)
    if node and node.imageId ~= image then node:SetImage(Enum.ImageSource.StaticReference, image) end
end

local function draw_part(node, x, top, shape, colour)
    common.set_img_vis(node, shape ~= nil)
    if not shape then return end
    set_symbol(node, shape[1])
    node:SetAnchoredPosition(x + shape[2], top - 74)
    node:SetSizeDelta(shape[3], shape[4])
    node:SetLocalRotation(0, 0, shape[5])
    node.imageColor = colour
end

local function draw_key(bf, top, i, caption, shape, visible, style, symbol)
    local colour = style.ink
    local prefix, x = "Btn" .. keys[i], x_positions[i]
    local bg, hit = bf:GetChild(prefix .. "Bg"), bf:GetChild(prefix .. "Hit")
    local label = bf:GetChild(prefix .. "Label")
    common.set_vis(hit, visible and style ~= disabled)
    common.set_img_vis(bg, visible)
    common.set_img_vis(label, visible)
    if shape then
        draw_part(bf:GetChild(prefix .. "Icon"), x, top, visible and shape[1] or nil, colour)
        draw_part(bf:GetChild(prefix .. "Mark"), x, top, visible and shape[2] or nil, colour)
    elseif symbol then
        common.set_img_vis(symbol, visible)
        if visible then
            symbol:SetAnchoredPosition(x, top - 70)
            symbol.fontColor = colour
        end
    end
    if not visible then return end
    bg:SetAnchoredPosition(x, top - 57); bg:SetSizeDelta(80, 94)
    bg.imageColor = style.plate
    hit:SetAnchoredPosition(x, top - 57); hit:SetSizeDelta(80, 94)
    label:SetAnchoredPosition(x, top - 28); label:SetSizeDelta(79, 32)
    label.fontSize, label.minimumFontSize, label.fontColor = 20, 18, colour
    common.set_ui_text(label, caption, "button")
end

local function formal(bf, bvm, blocked, auto_symbol)
    local _, top = viewport.half_size()
    local auto, stopped = bvm.auto_play ~= false, bvm.paused == true
    local visible = (bvm.intro_alpha == nil or stopped) and not blocked
    local speed = bvm.speed or 1
    local middle, symbol = "暂停", pause
    if stopped then
        middle, symbol = auto and "继续" or "步进", auto and play or step
    end
    -- A paused rewind can expose the keys at the very start of the intro.
    draw_key(bf, top, 1, "后退", left, visible, bvm.can_rewind == false and disabled or normal)
    draw_key(bf, top, 2, middle, symbol, visible, stopped and resume or normal)
    draw_key(bf, top, 3, auto and "自动开" or "自动关", nil, visible, auto and normal or manual, auto_symbol)
    draw_key(bf, top, 4, tostring(speed) .. "x 速", fast, visible, speed > 1 and accelerated or normal)
    draw_key(bf, top, 5, "跳过", step, visible, bvm.can_skip == false and disabled or normal)
end

local T, opt = common.THEME, common.opt_child
local C_CREAM, C_INK = common.hex(T.cream), common.hex(T.ink)
local C_KEY_IDLE = common.hex(T.float_dark, 184)
local C_KEY_ACTIVE = common.hex(T.orange_flat)
local C_KEY_MANUAL = common.hex(T.battle_chrome_manual, 235)
local C_KEY_YELLOW = common.hex("#FFE234", 255)

local function set_key_bg(bf, name, col)
    local n = opt(bf, name)
    if n then n.imageColor = col end
end

local function legacy_faces(battle_front, bvm)
    -- 4. 5-Key Playback Bar (REWIND / PAUSE-PLAY / AUTOPLAY / SPEED / SKIP)
    local is_paused = bvm.paused == true
    local auto_on = bvm.auto_play ~= false
    local sp = bvm.speed or 1
    set_key_bg(battle_front, "BtnPrevBg", C_KEY_IDLE)
    set_key_bg(battle_front, "BtnPauseBg", is_paused and C_KEY_ACTIVE or C_KEY_IDLE)
    set_key_bg(battle_front, "BtnNextBg", auto_on and C_KEY_IDLE or C_KEY_MANUAL)
    set_key_bg(battle_front, "BtnSpeedBg", sp > 1 and C_KEY_ACTIVE or C_KEY_IDLE)
    set_key_bg(battle_front, "BtnSkipBg", C_KEY_IDLE)
end

local function legacy_symbols(battle_front, is_paused, auto_on)
    local play_icon, manual_icon = common.ICON_ID.play, common.ICON_ID.battle_step
    local play_text, manual_text = "继续", "手动步"
    -- BEGIN SOLO SINGLE ROOT
    manual_icon, manual_text = common.ICON_ID.battle_repeat, "自动关"
    if not auto_on then play_icon, play_text = common.ICON_ID.battle_step, "步进" end
    -- END SOLO SINGLE ROOT
    local pause_ico = opt(battle_front, "BtnPauseIcon")
    set_symbol(pause_ico, is_paused and play_icon or common.ICON_ID.pause)
    local pause_lbl = opt(battle_front, "BtnPauseLabel")
    common.set_ui_text(pause_lbl, is_paused and play_text or "暂停", "button")
    local next_ico = opt(battle_front, "BtnNextIcon")
    if next_ico then
        set_symbol(next_ico, auto_on and common.ICON_ID.battle_repeat or manual_icon)
        next_ico.imageColor = auto_on and C_CREAM or C_KEY_YELLOW
    end
    local next_lbl = opt(battle_front, "BtnNextLabel")
    if next_lbl then
        common.set_ui_text(next_lbl, auto_on and "自动开" or manual_text, "button")
        pcall(function() next_lbl.fontColor = auto_on and C_CREAM or C_KEY_YELLOW end)
    end
    return pause_lbl
end

local function legacy(battle_front, bvm)
    legacy_faces(battle_front, bvm)
    local is_paused, auto_on, sp = bvm.paused == true, bvm.auto_play ~= false, bvm.speed or 1
    local pause_lbl = legacy_symbols(battle_front, is_paused, auto_on)
    local speed_lbl = battle_front:GetChild("BtnSpeedLabel")
    common.set_ui_text(speed_lbl, tostring(sp) .. "x 速", "button")
    -- BEGIN SOLO SINGLE ROOT
    if pause_lbl then pause_lbl.fontColor = is_paused and C_INK or C_CREAM end
    speed_lbl.fontColor = sp > 1 and C_INK or C_CREAM
    -- END SOLO SINGLE ROOT
end

function M.render(bf, bvm, vm)
    -- BEGIN SOLO SINGLE ROOT
    local auto_symbol = opt(bf, "BtnNextSymbol")
    if auto_symbol then return formal(bf, bvm, vm.battle_menu_open or vm.active_overlay, auto_symbol) end
    -- END SOLO SINGLE ROOT
    legacy(bf, bvm)
end

return M
