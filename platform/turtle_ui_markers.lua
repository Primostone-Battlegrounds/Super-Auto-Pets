-- Native shop tier and price markers, plus the handled HUD trophy shared with battle.
local common = require("turtle_ui_common")
local opt, ivis = common.opt_child, common.set_img_vis
local M = {}

function M.restore_count(node, size, align, ink)
    node.fontSize, node.minimumFontSize, node.enableOutline = size, 16, false
    node.fontColor = ink
    if Enum and Enum.TextHorizontalAlignment then node.horizontalAlignment = Enum.TextHorizontalAlignment[align] end
end

function M.canvas_half_size()
    if not game or not game.GetUICanvasSize then return 640, 360 end
    local width, height = game.GetUICanvasSize()
    if not width or not height or width <= 0 or height <= 0 then return 640, 360 end
    local scale = math.min(width / 1280, height / 720)
    return width / (2 * scale), height / (2 * scale)
end

function M.battle_extra_height(mode, solo)
    if not solo or mode ~= "battle" and mode ~= "settlement" then return 0 end
    local _, half_height = M.canvas_half_size()
    return half_height - 360
end

function M.menu_icon(hud, in_shop, solo)
    local icon = opt(hud, "BtnLobbyIcon")
    if not icon or not icon.SetImage or not Enum or not Enum.ImageSource then return end
    local sprite = in_shop and common.ICON_ID.return_arrow or common.ICON_ID.battle_menu
    if solo then
        local height = in_shop and 26 or 4
        icon:SetSizeDelta(in_shop and 26 or 24, height)
        local x, y = 598, -1
        if not in_shop then
            sprite = 100001
            local half_w, half_h = M.canvas_half_size()
            x, y = half_w - 42, half_h - 361
        end
        common.set_btn_pos(hud, "BtnLobby", x, y, 50)
    end
    if icon.imageId ~= sprite then icon:SetImage(Enum.ImageSource.StaticReference, sprite) end
end

function M.draw_win_cup(parent, name, x, y, visible, scale)
    local handles, foot, bowl = opt(parent, name .. "Handles"), opt(parent, name .. "Foot"), opt(parent, name)
    if not handles or not foot or not bowl then return end
    scale = scale or 1
    handles:SetAnchoredPosition(x, y + 3 * scale); handles:SetSizeDelta(28 * scale, 12 * scale)
    foot:SetAnchoredPosition(x, y - 7 * scale); foot:SetSizeDelta(15 * scale, 10 * scale)
    bowl:SetAnchoredPosition(x, y + 9 * scale)
    if bowl.SetImage and Enum and Enum.ImageSource then bowl:SetImage(Enum.ImageSource.StaticReference, 100002) end
    bowl:SetSizeDelta(20 * scale, 26 * scale); bowl.imageColor = common.hex("#EFA312")
    ivis(handles, visible); ivis(foot, visible); ivis(bowl, visible)
end

-- The native text renderer supports solid dots and ideographic space. Each row is
-- centred in the same white square; the narrow dot artwork is distinct from level/XP.
local SHELF_DICE = {"●", "●　　\n　\n　　●", "●　　\n●\n　　●", "●　●\n　\n●　●", "●　●\n●\n●　●", "●　●\n●　●\n●　●"}

local function paint_shelf_die(die, tier, colors)
    die:SetAnchoredPosition(-30, 54); die:SetSizeDelta(36, 36)
    die.fontSize, die.minimumFontSize, die.enableOutline = 8, 8, false
    die.bgColor, die.fontColor = colors.white, colors.ink
    die.text = SHELF_DICE[tonumber(tier)] or SHELF_DICE[1]
    ivis(die, true)
end

local function exception_price(cost)
    if cost == 3 then return "" end
    if cost <= 0 then return "免费" end
    return string.format("%d币", cost)
end

function M.price(lbl, coin_ico, cost, is_coach, die, tier, colors)
    local n = tonumber(cost) or 3
    if die then
        paint_shelf_die(die, tier, colors)
        if lbl then
            -- The exception label is also the die rim. Its left edge stays in
            -- place when the label extends right to display the actual price.
            local extension = n == 3 and 0 or 42
            lbl:SetAnchoredPosition(-30 + extension / 2, 54); lbl:SetSizeDelta(40 + extension, 40)
            lbl.bgColor, lbl.fontColor = colors.ink, colors.white
            lbl.text = exception_price(n)
            ivis(lbl, true)
        end
    elseif lbl then
        lbl.bgColor, lbl.fontColor = is_coach and colors.price_coach or colors.price_bg, colors.ink
        lbl.text = n <= 0 and "免费" or string.format("%d ", n)
        ivis(lbl, true)
    end
    ivis(coin_ico, not die and n > 0)
end

function M.pet_tags(card, offer, is_coach, shelf_sign, C)
    local tl, tr = card:GetChild("TopLeft"), card:GetChild("TopRight")
    if shelf_sign then M.price(tr, nil, offer.cost, is_coach, tl, offer.tier, C); return end
    tl:SetAnchoredPosition(-32, 58); tl:SetSizeDelta(36, 34)
    tr:SetAnchoredPosition(28, 58); tr:SetSizeDelta(48, 34)
    local t_txt, t_col = common.tier_badge_info(offer.tier)
    pcall(function() tl.bgColor = t_col; tl.fontColor = C.cream end)
    ivis(tl, true); tl.text = t_txt
    M.price(tr, opt(card, "CoinIcon"), offer.cost, is_coach, nil, nil, C)
end

return M
