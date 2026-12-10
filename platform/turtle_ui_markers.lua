-- Native shop tier and price markers, plus the handled HUD trophy shared with battle.
local common = require("turtle_ui_common")
local opt, ivis = common.opt_child, common.set_img_vis
local viewport = require("turtle_ui_viewport")
local shelf_price = require("autopets.data").rules.pet_cost
local M = {}

-- The drop target keeps its transaction hue from selection to drag-over to press.
local hex = common.hex
local transaction_plate = {
    freeze = {fill = hex("#9BE3FF"), hover = hex("#D2F4FF"), ink = hex("#103C54"), pressed = hex("#216481")},
    thaw = {fill = hex("#235C80"), hover = hex("#306F91"), ink = hex("#FFFFFF"), pressed = hex("#123D58")},
    sell = {fill = hex("#FFAC8D"), hover = hex("#FFD1B8"), ink = hex("#572A1F"), pressed = hex("#783A2B")},
}

function M.paint_transaction(parent, mode, opts)
    local palette = transaction_plate[mode == "freeze" and opts.is_frozen and "thaw" or mode]
    local face = opts.hovered and palette.hover or palette.fill
    common.apply_btn_style(parent, "BtnCtxAction", face, palette.ink, palette.pressed)
    return palette.ink
end

function M.restore_count(node, size, align, ink)
    node.fontSize, node.minimumFontSize, node.enableOutline = size, 16, false
    node.fontColor = ink
    if Enum and Enum.TextHorizontalAlignment then node.horizontalAlignment = Enum.TextHorizontalAlignment[align] end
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
            local half_w, half_h = viewport.half_size()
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

-- Keep three populated rows in a full-size native text box, then scale the
-- entire face to 36 px. Face-coloured pips give empty cells the same
-- advance as filled ones, including at the start and end of a row.
local face = "#FFFFFF"
local dot = "●"
local blank = "<color=" .. face .. ">" .. dot .. "</color>"
local function row(left, middle, right)
    return table.concat({left, middle, right}, " ")
end

local pair, empty = row(dot, blank, dot), row(blank, blank, blank)
local left, right, middle = row(dot, blank, blank), row(blank, blank, dot), row(blank, dot, blank)
local SHELF_DICE = {
    dot,
    table.concat({left, empty, right}, "\n"),
    table.concat({left, middle, right}, "\n"),
    table.concat({pair, empty, pair}, "\n"),
    table.concat({pair, middle, pair}, "\n"),
    table.concat({pair, pair, pair}, "\n"),
}

function M.paint_shelf_die(die, tier)
    die.text = SHELF_DICE[tonumber(tier)] or SHELF_DICE[1]
    ivis(die, true)
end

function M.shelf_sign_text()
    return string.format("<b>%d金币</b>", shelf_price)
end

local function exception_price(cost)
    if cost == shelf_price then return "" end
    if cost <= 0 then return "免费" end
    return string.format("%d金币", cost)
end

function M.price(lbl, coin_ico, cost, is_coach, die, tier, colors)
    local n = tonumber(cost) or shelf_price
    if die then
        M.paint_shelf_die(die, tier)
        if lbl then
            -- The exception label is also the die rim. Its left edge stays in
            -- place when the label extends right to display the actual price.
            local extension = n == shelf_price and 0 or 56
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
    local tr = card:GetChild("TopRight")
    local die = shelf_sign and opt(card, "TierDie")
    if die then M.price(tr, nil, offer.cost, is_coach, die, offer.tier, C); return end
    local tl = card:GetChild("TopLeft")
    tl:SetAnchoredPosition(-32, 58); tl:SetSizeDelta(36, 34)
    tr:SetAnchoredPosition(28, 58); tr:SetSizeDelta(48, 34)
    local t_txt, t_col = common.tier_badge_info(offer.tier)
    pcall(function() tl.bgColor = t_col; tl.fontColor = C.cream end)
    ivis(tl, true); tl.text = t_txt
    M.price(tr, opt(card, "CoinIcon"), offer.cost, is_coach, nil, nil, C)
end

return M
