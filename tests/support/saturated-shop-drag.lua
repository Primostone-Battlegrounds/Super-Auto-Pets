return function(app, stage, pool, shop, common)
    local vm = app:view_model()
    local src = vm.shop.pets[1]
    local drag = {kind = "pet", index = 1, tag = "pet_1", item = src, target_kind = "team", target_idx = 1,
        base_x = common.COORDS.shop_offer_x[1], base_y = common.COORDS.shop_shelf_y + 8,
        x = common.COORDS.shop_team_x[1], y = common.COORDS.shop_team_y,
        inspection = {held = true, tooltip = vm.shop.tooltip}}
    shop.render_drag_preview(stage, pool, vm, drag, false)
    local card = stage:GetChild("ShopFront"):GetChild("Tooltip")
    assert(card.visible and card:GetChild("Header").text == "蟋蟀" and card:GetChild("PreviewName").text == "僵尸蟋蟀")
    assert(pool.renderer.get_slot("ShopSubject").active_count == 44)
    assert(pool.renderer.get_slot("TooltipPreview").active_count == 44)
    local source = pool.renderer.get_slot(pool.get_key("pet_1"))
    assert(source.active_count == 44 and math.abs(source.cur_x - drag.x) < 1)
    local part = stage:GetChild("BattleFront"):GetChild("ImpactOuter")
    assert(part.visible and part.imageColor == common.hex("#161716") and math.abs(part.x - drag.base_x) < 58)
    assert(pool.stats().capacity_rejections == 0 and not pool.get_key("drag_source_shadow"))
    shop.clear_drag_preview(stage, pool, vm)
    assert(not part.visible and source.cur_x == drag.base_x)
end
