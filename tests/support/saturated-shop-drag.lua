return function(app, stage, pool, shop, common)
    local input = {raw = app, clear_shop_hover = function() app:clear_shop_hover() end}
    local vm = app:view_model()
    local src = vm.shop.pets[1]
    local drag = {kind = "pet", index = 1, tag = "pet_1", item = src, target_kind = "team", target_idx = 1,
        base_x = common.COORDS.shop_offer_x[1], base_y = common.COORDS.shop_shelf_y + 8,
        x = common.COORDS.shop_team_x[1], y = common.COORDS.shop_team_y}
    shop.begin_drag(input, drag, false)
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

    app:clear_selection()
    for _, index in ipairs({1, 4}) do
        assert(app:set_shop_hover("team", index))
        local inspected = app:view_model()
        local tip = assert(inspected.shop.tooltip)
        local related = tip.preview ~= nil
        assert(related == (index == 1), "exercise both portrait paths")
        local item = inspected.shop.team_slots[index]
        local tag = "team_" .. index
        local team_drag = {kind = "team", index = index, tag = tag, item = item,
            base_x = common.COORDS.shop_team_x[index], base_y = common.COORDS.shop_team_y + 8,
            x = 0, y = 110}
        local origin = pool.renderer.get_slot(pool.get_key(tag))
        local holder = pool.renderer.get_slot("ShopSubject")
        local team_card = stage:GetChild("TeamFront"):GetChild("Team" .. index)
        local badges = {"LvPill", "AtkFace", "AtkVal", "HpFace", "HpVal", "PerkIcon"}
        assert(origin.cur_vis and team_card:GetChild("LvPill").visible)
        assert(team_card:GetChild("PerkIcon").visible == (index == 1))
        shop.begin_drag(input, team_drag, false)
        shop.render_drag_preview(stage, pool, inspected, team_drag, false)
        for _, name in ipairs(badges) do assert(not team_card:GetChild(name).visible, name) end
        assert(team_card:GetChild("Hit").active)
        assert(not part.visible and not pool.get_key("drag_source_shadow"))
        assert(origin.cur_vis == related)
        local lifted = related and origin or holder
        assert(lifted.cur_vis and lifted.cur_x == team_drag.x and lifted.cur_layer_flash == 0)
        assert(card.visible and card:GetChild("Header").text == tip.name, "held card keeps the source animal")
        assert(app:view_model().shop.team_slots[index].id == item.id, "preview leaves the team intact")

        app:clear_shop_hover("team", index)
        shop.clear_drag_preview(stage, pool, app:view_model(), {drag = team_drag})
        assert(origin.cur_vis and origin.cur_x == team_drag.base_x)
        for _, name in ipairs(badges) do
            assert(team_card:GetChild(name).visible == (name ~= "PerkIcon" or index == 1), name)
        end
    end
    assert(app:select_shop_slot("pet", 1))
    shop.render(stage, pool, app:view_model())
end
