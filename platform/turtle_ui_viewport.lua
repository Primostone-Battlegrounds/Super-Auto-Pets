-- Physical canvas expressed in the authored 1280 × 720 design units.
local M = {}

function M.half_size()
    if not game or not game.GetUICanvasSize then return 640, 360 end
    local width, height = game.GetUICanvasSize()
    if not width or not height or width <= 0 or height <= 0 then return 640, 360 end
    local scale = math.min(width / 1280, height / 720)
    return width / (2 * scale), height / (2 * scale)
end

function M.battle_extra_height(mode, solo)
    if not solo or mode ~= "battle" and mode ~= "settlement" then return 0 end
    local _, half_height = M.half_size()
    return half_height - 360
end

return M
