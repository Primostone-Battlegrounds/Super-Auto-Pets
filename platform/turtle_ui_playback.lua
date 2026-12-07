-- Five native transport keys, measured against the 1280 × 720 Steam battle frames.
local common = require("turtle_ui_common")
local M = {}
local white, subdued = common.hex("#FFFFFF"), common.hex("#D5D8D8")
local plate = common.hex("#081320", 134)
local keys = {"Prev", "Pause", "Next", "Speed", "Skip"}
local x_positions = {-245, -123, 0, 123, 245}

-- Each mark uses one native geometric image and one matching image from the idle standings pool.
-- A tuple gives image, horizontal offset, width, height and rotation.
local left = {{100181, 5, 34, 43, 180}, {106003, -17, 8, 40, 0}}
local pause = {{106003, -13, 11, 40, 0}, {106003, 13, 11, 40, 0}}
local play = {{100181, 0, 42, 42, 0}}
local step = {{100181, -3, 35, 41, 0}, {106003, 16, 7, 40, 0}}
local repeat_mark = {{100006, -13, 34, 36, 0}, {100006, 13, 34, 36, 0}}
local fast = {{100181, -12, 33, 42, 0}, {100181, 11, 33, 42, 0}}

local function draw_part(node, x, shape, colour)
    common.set_img_vis(node, shape ~= nil)
    if not shape then return end
    node:SetImage(Enum.ImageSource.StaticReference, shape[1])
    node:SetAnchoredPosition(x + shape[2], 286)
    node:SetSizeDelta(shape[3], shape[4])
    node:SetLocalRotation(0, 0, shape[5])
    node.imageColor = colour
end

local function draw_key(bf, i, caption, shape, visible, colour)
    local prefix, x = "Btn" .. keys[i], x_positions[i]
    local bg, hit = bf:GetChild(prefix .. "Bg"), bf:GetChild(prefix .. "Hit")
    local label, icon, mark = bf:GetChild(prefix .. "Label"), bf:GetChild(prefix .. "Icon"), bf:GetChild(prefix .. "Mark")
    common.set_vis(hit, visible)
    common.set_img_vis(bg, visible)
    common.set_img_vis(label, visible)
    draw_part(icon, x, visible and shape[1] or nil, colour)
    draw_part(mark, x, visible and shape[2] or nil, colour)
    if not visible then return end
    bg:SetAnchoredPosition(x, 303); bg:SetSizeDelta(80, 94)
    bg.imageColor = plate
    hit:SetAnchoredPosition(x, 303); hit:SetSizeDelta(80, 94)
    label:SetAnchoredPosition(x, 332); label:SetSizeDelta(79, 32)
    label.fontSize, label.minimumFontSize, label.fontColor = 20, 18, colour
    common.set_ui_text(label, caption, "button")
end

function M.render(bf, bvm, blocked)
    local auto, stopped = bvm.auto_play ~= false, bvm.paused == true
    local visible = (bvm.intro_alpha == nil or stopped) and not blocked
    local middle, symbol = "暂停", pause
    if stopped then
        middle, symbol = auto and "继续" or "步进", auto and play or step
    end
    draw_key(bf, 1, "后退", left, visible, white)
    draw_key(bf, 2, middle, symbol, visible, white)
    draw_key(bf, 3, auto and "自动开" or "自动关", repeat_mark, visible, auto and white or subdued)
    draw_key(bf, 4, tostring(bvm.speed or 1) .. "x 速", fast, visible, white)
    draw_key(bf, 5, "跳过", step, visible, white)
end

return M
