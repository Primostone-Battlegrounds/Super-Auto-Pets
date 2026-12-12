-- Parent-container portrait renderer for Miliastra (Lua 5.3 / 5.4 / Beyond Simulator).
-- Gate 1 architecture contract:
--   1. Static geometry (Layer1..N) is written ONLY on species/slot change (never per frame).
--   2. Per-frame animation (anticipation, lunge, squash/stretch, tilt, recoil, idle bob)
--      and horizontal mirroring operate exclusively on the parent Portrait container via
--      SetAnchoredPosition / SetLocalScale / SetLocalRotation (<= 3 writes/frame/actor).
--   3. Hit-flash defaults to a 1-layer FlashOverlay control (<= 2 writes/frame) rather
--      than mutating imageColor on all 32-40 layers.
--   4. Opacity fade (faint/summon) uses quantized alpha stepping + diff deduplication
--      because ClientUIContainerControl has no container-level alpha property.
--   5. Guards `node.imageType` writes for primitive shapes 100002..100006 (circle,
--      triangle, 4-star, 5-star, ring) where Lua imageType is read-only or absent.

local M = {}

local EPS_POS = 0.05
local EPS_SCALE = 0.001
local EPS_ROT = 0.05

local function make_color(color_fn, r, g, b, a)
    if color_fn then
        return color_fn(r, g, b, a)
    end
    local ctor = _G and rawget(_G, "Color")
    if type(ctor) == "table" and type(ctor.FromRGBA) == "function" then
        return ctor.FromRGBA(r, g, b, a)
    elseif type(ctor) == "function" then
        return ctor(r, g, b, a)
    end
    return ((a & 0xFF) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)
end

local function get_enum(name, member, fallback)
    local enum_root = _G and rawget(_G, "Enum")
    if type(enum_root) == "table" then
        local group = enum_root[name]
        if type(group) == "table" and group[member] ~= nil then
            return group[member]
        end
    end
    return fallback
end

-- Sprites empirically verified to carry 9-slice m_Border metadata (Task 1 probe).
-- When rendered as v5 art without an explicit image_type, default to Basic so they stretch smoothly.
local BORDER_DEFAULT_BASIC = {
    [100182] = true,
    [106025] = true,
    [106026] = true,
    [106055] = true,
    [106056] = true,
    [106081] = true,
    [106084] = true,
}

-- Empirically verified against Beyond Simulator (catalog.js imageTypeAccess) and
-- real device IMGGEOM probe: 100001 and >100006 accept imageType writes ('rw');
-- 100002 is read-only ('ro') and 100003..100006 have no imageType field (throws).
function M.supports_image_type_write(image_id)
    if type(image_id) ~= "number" then return false end
    return image_id == 100001 or image_id > 100006
end

local function clamp(value, lo, hi)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

local function round_int(value)
    return math.floor(value + 0.5)
end

local function near(a, b, eps)
    if a == nil or b == nil then return false end
    local d = a - b
    if d < 0 then d = -d end
    return d <= eps
end

local function pack_rgba(r, g, b, a)
    return ((a & 0xFF) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)
end

local function unpack_layer(layer)
    -- Dense array format (backward compatible with v3/v4 8..13-element format):
    -- {image, x, y, w, h, r, g, b [, rz [, a [, sx [, sy [, image_type [, rx [, ry]]]]]]]}
    return layer[1], layer[2] or 0, layer[3] or 0, layer[4] or 0, layer[5] or 0,
        layer[6] or 255, layer[7] or 255, layer[8] or 255,
        layer[9] or 0, layer[10] or 255, layer[11] or 1, layer[12] or 1,
        layer[13], layer[14] or 0, layer[15] or 0
end

local function layer_canvas(defs)
    return (type(defs.canvas) == "number" and defs.canvas > 0) and defs.canvas or 44
end

-- Place several static portraits in one existing physical holder.
function M.append_layers(out, defs, x, y, scale)
    local canvas = layer_canvas(defs)
    local effective = scale * (44 / canvas)
    local v5 = defs.v5 == true or canvas ~= 44
    for _, layer in ipairs(defs) do
        local img, lx, ly, w, h, r, g, b, rot, a, sx, sy, kind, rx, ry = unpack_layer(layer)
        if not kind and v5 and BORDER_DEFAULT_BASIC[img] then kind = "basic" end
        out[#out + 1] = {img, x + lx * effective, y + ly * effective, w * effective, h * effective,
            r, g, b, rot, a, sx, sy, kind, rx, ry}
    end
end

local function resolve_layers(lookup, id, kind, explicit_layers)
    if explicit_layers ~= nil then return explicit_layers end
    if not id then return nil end
    if type(lookup) == "function" then
        local found = lookup(id, kind)
        if type(found) == "table" and type(found.layers) == "table" then
            return found.layers
        end
        return found
    end
    if type(lookup) == "table" then
        if type(lookup.get) == "function" then
            local found = lookup.get(id, kind)
            if type(found) == "table" and type(found.layers) == "table" then
                return found.layers
            end
            return found
        end
        if kind and type(lookup[kind]) == "table" then
            return lookup[kind][id]
        end
        return lookup[id]
    end
    return nil
end

-- Solo's eleventh holder reuses three page-bank controls for coat markings.
-- Legacy holders and every other actor still accept a complete base portrait.
local DETAIL_SLOT = 11
function M.bind_pool_slot(renderer, holder, index, capacity)
    local node = holder:GetChild("Slot" .. index)
    if index == DETAIL_SLOT then
        local ok, layer = pcall(node.GetChild, node, "Layer47")
        if ok and layer then capacity = 47 end
    end
    return renderer.bind_slot("Slot" .. index, node, {max_layers = capacity, scale = 2.15})
end

function M.preferred_capacity(layers, featured, capacities, used)
    local capacity = capacities[DETAIL_SLOT]
    if capacity == 47 and not used[DETAIL_SLOT] and (featured or layers.detail) and #layers <= capacity then
        return capacity
    end
    return #layers
end

local function fitting_detail(layers, capacity)
    if layers.detail and #layers.detail <= capacity then return layers.detail end
    return layers
end

local function new_stats()
    return {
        parent_pos = 0,
        parent_scale = 0,
        parent_rot = 0,
        parent_vis = 0,
        layer_setup = 0,
        layer_color = 0,
        overlay_writes = 0,
        total_writes = 0,
        skipped_writes = 0,
        capacity_errors = 0,
    }
end

local function bump(stats, field, amount)
    local delta = amount or 1
    stats[field] = stats[field] + delta
    if field ~= "skipped_writes" and field ~= "capacity_errors" then
        stats.total_writes = stats.total_writes + delta
    end
end

function M.new(opts)
    opts = opts or {}
    local self = {
        lookup = opts.lookup or opts.catalog,
        default_scale = opts.scale or 1.0,
        default_max_layers = opts.max_layers or 44,
        mirror_mode = opts.mirror_mode or "scale",        -- "scale" (recommended) | "rotation_y"
        flash_mode = opts.flash_mode or "overlay",        -- "overlay" (recommended) | "tint"
        fade_mode = opts.fade_mode or "quantized_alpha",  -- "quantized_alpha" | "veil" | "transform_only"
        alpha_step = opts.alpha_step or 32,               -- 8 discrete alpha levels over 0..255
        flash_color = opts.flash_color or {255, 253, 245},-- #FFFDF5
        veil_color = opts.veil_color or {245, 216, 163},  -- #F5D8A3
        color_fn = opts.color_fn,
        slots = {},
        stats_data = new_stats(),
        last_error = nil,
    }

    local img_source_static = get_enum("ImageSource", "StaticReference", "StaticReference")
    local img_type_stretch = get_enum("ImageType", "Stretch", "Stretch")
    local img_type_basic = get_enum("ImageType", "Basic", "Basic")

    local function apply_parent_pos(slot, x, y)
        if near(slot.cur_x, x, EPS_POS) and near(slot.cur_y, y, EPS_POS) then
            bump(self.stats_data, "skipped_writes")
            return
        end
        slot.holder:SetAnchoredPosition(x, y)
        slot.cur_x, slot.cur_y = x, y
        bump(self.stats_data, "parent_pos")
    end

    local function apply_parent_scale(slot, sx, sy)
        if near(slot.cur_sx, sx, EPS_SCALE) and near(slot.cur_sy, sy, EPS_SCALE) then
            bump(self.stats_data, "skipped_writes")
            return
        end
        slot.holder:SetLocalScale(sx, sy, 1)
        slot.cur_sx, slot.cur_sy = sx, sy
        bump(self.stats_data, "parent_scale")
    end

    local function apply_parent_rot(slot, rx, ry, rz)
        if near(slot.cur_rx, rx, EPS_ROT)
            and near(slot.cur_ry, ry, EPS_ROT)
            and near(slot.cur_rz, rz, EPS_ROT) then
            bump(self.stats_data, "skipped_writes")
            return
        end
        slot.holder:SetLocalRotation(rx, ry, rz)
        slot.cur_rx, slot.cur_ry, slot.cur_rz = rx, ry, rz
        bump(self.stats_data, "parent_rot")
    end

    local function apply_parent_visible(slot, vis)
        if slot.cur_vis == vis then
            bump(self.stats_data, "skipped_writes")
            return
        end
        slot.holder:SetVisible(vis)
        slot.cur_vis = vis
        bump(self.stats_data, "parent_vis")
    end

    local function set_overlay_state(overlay, cache, visible, r, g, b, a)
        if not overlay then return end
        if not visible then
            if cache.visible ~= false then
                overlay:SetVisible(false)
                cache.visible = false
                bump(self.stats_data, "overlay_writes")
            else
                bump(self.stats_data, "skipped_writes")
            end
            return
        end
        if cache.active ~= true then
            overlay:SetActive(true)
            cache.active = true
            bump(self.stats_data, "overlay_writes")
        end
        if cache.visible ~= true then
            overlay:SetVisible(true)
            cache.visible = true
            bump(self.stats_data, "overlay_writes")
        end
        local packed = pack_rgba(r, g, b, a)
        if cache.rgba ~= packed then
            overlay.imageColor = make_color(self.color_fn, r, g, b, a)
            cache.rgba = packed
            bump(self.stats_data, "overlay_writes")
        else
            bump(self.stats_data, "skipped_writes")
        end
    end

    local function parse_hex_rgb(fc, default_rgb)
        local fr, fg, fb = default_rgb[1], default_rgb[2], default_rgb[3]
        if type(fc) == "string" and #fc >= 7 then
            local hex_s = fc:sub(1, 1) == "#" and fc:sub(2, 7) or fc:sub(1, 6)
            local n = tonumber(hex_s, 16)
            if n then
                fr = math.floor(n / 65536) % 256
                fg = math.floor(n / 256) % 256
                fb = n % 256
            end
        end
        return fr, fg, fb
    end

    local function apply_layer_tint_alpha(slot, flash, opacity, fr, fg, fb)
        local step = self.alpha_step
        local q_flash = flash <= 0 and 0 or (flash >= 1 and 255 or round_int(flash * 255))
        if q_flash > 0 and q_flash < 255 and step > 1 then
            q_flash = clamp(round_int(q_flash / step) * step, 0, 255)
        end
        local q_alpha = opacity >= 1 and 255 or (opacity <= 0 and 0 or round_int(opacity * 255))
        if q_alpha > 0 and q_alpha < 255 and step > 1 then
            q_alpha = clamp(round_int(q_alpha / step) * step, 0, 255)
        end
        fr = fr or self.flash_color[1]
        fg = fg or self.flash_color[2]
        fb = fb or self.flash_color[3]
        local flash_rgb = q_flash == 0 and 0 or (((fr & 0xFF) << 16) | ((fg & 0xFF) << 8) | (fb & 0xFF))
        if slot.cur_layer_flash == q_flash and slot.cur_layer_alpha == q_alpha and slot.cur_layer_flash_rgb == flash_rgb then
            bump(self.stats_data, "skipped_writes")
            return
        end
        slot.cur_layer_flash = q_flash
        slot.cur_layer_alpha = q_alpha
        slot.cur_layer_flash_rgb = flash_rgb

        local f = q_flash / 255
        local op = q_alpha / 255
        for i = 1, slot.active_count do
            local lc = slot.layers[i]
            local r = f == 0 and lc.base_r or round_int(lc.base_r + (fr - lc.base_r) * f)
            local g = f == 0 and lc.base_g or round_int(lc.base_g + (fg - lc.base_g) * f)
            local b = f == 0 and lc.base_b or round_int(lc.base_b + (fb - lc.base_b) * f)
            local a = op == 1 and lc.base_a or round_int(lc.base_a * op)
            local packed = pack_rgba(r, g, b, a)
            if lc.rgba ~= packed then
                lc.node.imageColor = make_color(self.color_fn, r, g, b, a)
                lc.rgba = packed
                bump(self.stats_data, "layer_color")
            else
                bump(self.stats_data, "skipped_writes")
            end
        end
    end

    -- Supports both dot-call `r.set_pose(slot, pose)` (0 scene_check_client warnings
    -- across require() module boundaries) and colon-call `r:set_pose(slot, pose)`.
    local function dual(fn)
        return function(first, ...)
            if first == self then
                return fn(...)
            end
            return fn(first, ...)
        end
    end

    local function bind_slot_impl(slot_key, holder, slot_opts)
        assert(holder ~= nil, "bind_slot requires a Portrait holder container: " .. tostring(slot_key))
        slot_opts = slot_opts or {}
        local capacity = slot_opts.max_layers or self.default_max_layers
        local layers = {}
        local count = 0
        for i = 1, capacity do
            local node = holder:GetChild("Layer" .. i)
            if not node then break end
            count = i
            layers[i] = {
                node = node,
                active = nil,
                visible = nil,
                image = nil,
                image_type = nil,
                x = nil,
                y = nil,
                w = nil,
                h = nil,
                rx = nil,
                ry = nil,
                rot = nil,
                sx = nil,
                sy = nil,
                base_r = 255,
                base_g = 255,
                base_b = 255,
                base_a = 255,
                rgba = nil,
            }
        end

        local bx, by = slot_opts.base_x, slot_opts.base_y
        if bx == nil or by == nil then
            if type(holder.GetAnchoredPosition) == "function" then
                local hx, hy = holder:GetAnchoredPosition()
                bx = bx ~= nil and bx or (hx or 0)
                by = by ~= nil and by or (hy or 0)
            else
                bx, by = bx or 0, by or 0
            end
        end

        local flash_overlay = slot_opts.flash_overlay
        if flash_overlay == false then
            flash_overlay = nil
        elseif flash_overlay == nil and type(holder.GetChild) == "function" then
            local ok_f, child_f = pcall(holder.GetChild, holder, "FlashOverlay")
            flash_overlay = ok_f and child_f or nil
        end
        local veil_overlay = slot_opts.veil_overlay
        if veil_overlay == false then
            veil_overlay = nil
        elseif veil_overlay == nil and type(holder.GetChild) == "function" then
            local ok_v, child_v = pcall(holder.GetChild, holder, "VeilOverlay")
            veil_overlay = ok_v and child_v or nil
        end

        local slot = {
            key = slot_key,
            holder = holder,
            capacity = count,
            layers = layers,
            active_count = 0,
            scale = slot_opts.scale or self.default_scale,
            base_x = bx,
            base_y = by,
            cur_x = bx,
            cur_y = by,
            cur_sx = 1,
            cur_sy = 1,
            cur_rx = 0,
            cur_ry = 0,
            cur_rz = 0,
            cur_vis = true,
            mirrored = false,
            species_key = false,
            layers_ref = nil,
            cur_layer_flash = 0,
            cur_layer_alpha = 255,
            cur_layer_flash_rgb = 0,
            flash_overlay = flash_overlay,
            flash_cache = { active = nil, visible = nil, rgba = nil },
            veil_overlay = veil_overlay,
            veil_cache = { active = nil, visible = nil, rgba = nil },
        }

        if flash_overlay then
            flash_overlay:SetVisible(false)
            slot.flash_cache.visible = false
        end
        if veil_overlay then
            veil_overlay:SetVisible(false)
            slot.veil_cache.visible = false
        end

        self.slots[slot_key] = slot
        return slot
    end

    local function clear_slot_impl(slot_key)
        local slot = self.slots[slot_key]
        if not slot then return end
        for i = 1, slot.capacity do
            local lc = slot.layers[i]
            local node = lc.node
            if lc.visible ~= false then
                node:SetVisible(false)
                lc.visible = false
                bump(self.stats_data, "layer_setup")
            end
            if lc.active ~= false then
                node:SetActive(false)
                lc.active = false
                bump(self.stats_data, "layer_setup")
            end
        end
        set_overlay_state(slot.flash_overlay, slot.flash_cache, false)
        set_overlay_state(slot.veil_overlay, slot.veil_cache, false)
        slot.active_count = 0
        slot.species_key = false
        slot.layers_ref = nil
        slot.mirrored = false
        slot.cur_layer_flash = 0
        slot.cur_layer_alpha = 255
        slot.cur_layer_flash_rgb = 0
        apply_parent_pos(slot, slot.base_x, slot.base_y)
        apply_parent_scale(slot, 1, 1)
        apply_parent_rot(slot, 0, 0, 0)
        apply_parent_visible(slot, false)
    end

    local function flash_layers(slot, pose, flash)
        local fr, fg, fb = parse_hex_rgb(pose.flashColor or pose.flash_color, self.flash_color)
        if self.flash_mode ~= "overlay" or not slot.flash_overlay then return flash, fr, fg, fb end
        if pose.silhouette then
            set_overlay_state(slot.flash_overlay, slot.flash_cache, false)
            return flash, fr, fg, fb
        end
        if flash > 0.01 then
            local fa = round_int(clamp(flash * 0.88, 0, 1) * 255)
            set_overlay_state(slot.flash_overlay, slot.flash_cache, true, fr, fg, fb, fa)
        else
            set_overlay_state(slot.flash_overlay, slot.flash_cache, false)
        end
        return 0, fr, fg, fb
    end

    local function set_pose_impl(slot_key, pose)
        local slot = assert(self.slots[slot_key], "unknown portrait slot: " .. tostring(slot_key))
        pose = pose or {}

        local visible = pose.visible ~= false
        apply_parent_visible(slot, visible)
        if not visible then
            set_overlay_state(slot.flash_overlay, slot.flash_cache, false)
            set_overlay_state(slot.veil_overlay, slot.veil_cache, false)
            return
        end

        local mirrored = slot.mirrored
        if pose.mirrored ~= nil then
            mirrored = pose.mirrored == true
            slot.mirrored = mirrored
        end

        local dx = pose.dx or 0
        local dy = pose.dy or 0
        local sx = pose.scale_x or pose.scaleX or 1
        local sy = pose.scale_y or pose.scaleY or 1
        local rz = pose.rot_z or pose.rotZ or 0
        local flash = clamp(pose.flash or pose.flash_alpha or pose.flashAlpha or 0, 0, 1)
        local opacity = clamp(pose.opacity or pose.alpha or 1, 0, 1)

        apply_parent_pos(slot, slot.base_x + dx, slot.base_y + dy)

        if self.mirror_mode == "rotation_y" then
            apply_parent_scale(slot, sx, sy)
            apply_parent_rot(slot, 0, mirrored and 180 or 0, rz)
        else
            apply_parent_scale(slot, mirrored and -sx or sx, sy)
            apply_parent_rot(slot, 0, 0, rz)
        end

        local layer_flash, fr, fg, fb = flash_layers(slot, pose, flash)
        -- Miliastra Container has no alpha property.
        if self.fade_mode == "quantized_alpha" then
            set_overlay_state(slot.veil_overlay, slot.veil_cache, false)
            apply_layer_tint_alpha(slot, layer_flash, opacity, fr, fg, fb)
        elseif self.fade_mode == "veil" then
            if layer_flash > 0 or slot.cur_layer_flash > 0 then
                apply_layer_tint_alpha(slot, layer_flash, 1, fr, fg, fb)
            end
            if opacity < 0.99 and slot.veil_overlay then
                local va = round_int(clamp((1 - opacity) * 0.88, 0, 1) * 255)
                set_overlay_state(
                    slot.veil_overlay, slot.veil_cache, true,
                    self.veil_color[1], self.veil_color[2], self.veil_color[3], va
                )
            else
                set_overlay_state(slot.veil_overlay, slot.veil_cache, false)
            end
        else
            -- "transform_only": zero per-layer writes even on faint; caller drives collapse via scale/dy/rz.
            set_overlay_state(slot.veil_overlay, slot.veil_cache, false)
            if layer_flash > 0 or slot.cur_layer_flash > 0 then
                apply_layer_tint_alpha(slot, layer_flash, 1, fr, fg, fb)
            end
        end
    end

    local function set_portrait_impl(slot_key, id, p_opts)
        local slot = assert(self.slots[slot_key], "unknown portrait slot: " .. tostring(slot_key))
        p_opts = p_opts or {}
        local kind = p_opts.kind
        local mirrored = p_opts.mirrored == true
        local scale = p_opts.scale or slot.scale

        if not id and not p_opts.layers then
            return clear_slot_impl(slot_key)
        end

        local layers_ref = p_opts.layers
        local species_key = layers_ref
            and (tostring(layers_ref) .. ":" .. tostring(scale))
            or ((kind or "") .. ":" .. tostring(id) .. ":" .. tostring(scale))

        if slot.species_key ~= species_key or slot.layers_ref ~= layers_ref then
            local defs = assert(
                resolve_layers(self.lookup, id, kind, layers_ref),
                "missing portrait art: " .. tostring(kind or "default") .. ":" .. tostring(id)
            )
            defs = fitting_detail(defs, slot.capacity)
            local used = #defs
            if used > slot.capacity then
                bump(self.stats_data, "capacity_errors")
                local msg = string.format(
                    "portrait layer overflow: slot=%s capacity=%d required=%d art=%s:%s",
                    tostring(slot_key), slot.capacity, used, tostring(kind or "default"), tostring(id)
                )
                self.last_error = msg
                error(msg, 2)
            end
            local canvas = layer_canvas(defs)
            local eff_scale = scale * (44.0 / canvas)
            local is_v5 = defs.v5 == true or canvas ~= 44

            for i = 1, used do
                local lc = slot.layers[i]
                local node = lc.node
                local img, lx, ly, lw, lh, r, g, b, rot, a, lsx, lsy, itype, rx, ry = unpack_layer(defs[i])
                local px, py = lx * eff_scale, ly * eff_scale
                local pw, ph = lw * eff_scale, lh * eff_scale

                if lc.active ~= true then
                    node:SetActive(true)
                    lc.active = true
                    bump(self.stats_data, "layer_setup")
                end
                if lc.image ~= img then
                    node:SetImage(img_source_static, img)
                    lc.image = img
                    lc.image_type = nil -- SetImage resets imageType on runtime
                    bump(self.stats_data, "layer_setup")
                end
                if M.supports_image_type_write(img) then
                    local want_type
                    if itype == "basic" then
                        want_type = img_type_basic
                    elseif itype == "stretch" then
                        want_type = img_type_stretch
                    elseif is_v5 and BORDER_DEFAULT_BASIC[img] then
                        want_type = img_type_basic
                    else
                        want_type = img_type_stretch
                    end
                    if lc.image_type ~= want_type then
                        node.imageType = want_type
                        lc.image_type = want_type
                        bump(self.stats_data, "layer_setup")
                    end
                end
                if not near(lc.x, px, EPS_POS) or not near(lc.y, py, EPS_POS) then
                    node:SetAnchoredPosition(px, py)
                    lc.x, lc.y = px, py
                    bump(self.stats_data, "layer_setup")
                end
                if not near(lc.w, pw, EPS_POS) or not near(lc.h, ph, EPS_POS) then
                    node:SetSizeDelta(pw, ph)
                    lc.w, lc.h = pw, ph
                    bump(self.stats_data, "layer_setup")
                end
                if not near(lc.rx, rx, EPS_ROT) or not near(lc.ry, ry, EPS_ROT) or not near(lc.rot, rot, EPS_ROT) then
                    if type(node.SetLocalRotation) == "function" then
                        node:SetLocalRotation(rx, ry, rot)
                    end
                    lc.rx, lc.ry, lc.rot = rx, ry, rot
                    bump(self.stats_data, "layer_setup")
                end
                if not near(lc.sx, lsx, EPS_SCALE) or not near(lc.sy, lsy, EPS_SCALE) then
                    if type(node.SetLocalScale) == "function" then
                        node:SetLocalScale(lsx, lsy, 1)
                    end
                    lc.sx, lc.sy = lsx, lsy
                    bump(self.stats_data, "layer_setup")
                end

                lc.base_r, lc.base_g, lc.base_b, lc.base_a = r, g, b, a
                local packed = pack_rgba(r, g, b, a)
                if lc.rgba ~= packed then
                    node.imageColor = make_color(self.color_fn, r, g, b, a)
                    lc.rgba = packed
                    bump(self.stats_data, "layer_setup")
                end
                if lc.visible ~= true then
                    node:SetVisible(true)
                    lc.visible = true
                    bump(self.stats_data, "layer_setup")
                end
            end

            for i = used + 1, slot.capacity do
                local lc = slot.layers[i]
                local node = lc.node
                if lc.visible ~= false then
                    node:SetVisible(false)
                    lc.visible = false
                    bump(self.stats_data, "layer_setup")
                end
                if lc.active ~= false then
                    node:SetActive(false)
                    lc.active = false
                    bump(self.stats_data, "layer_setup")
                end
            end

            slot.active_count = used
            slot.species_key = species_key
            slot.layers_ref = layers_ref
            slot.cur_layer_flash = 0
            slot.cur_layer_alpha = 255
            slot.cur_layer_flash_rgb = 0
        end

        -- Mirroring is a 1-write parent container operation (never rewrites Layer1..N).
        slot.mirrored = mirrored
        if self.mirror_mode == "rotation_y" then
            apply_parent_scale(slot, math.abs(slot.cur_sx), slot.cur_sy)
            apply_parent_rot(slot, 0, mirrored and 180 or 0, slot.cur_rz)
        else
            local mag_x = math.abs(slot.cur_sx)
            if mag_x < EPS_SCALE then mag_x = 1 end
            apply_parent_scale(slot, mirrored and -mag_x or mag_x, slot.cur_sy)
            if slot.cur_ry ~= 0 then
                apply_parent_rot(slot, 0, 0, slot.cur_rz)
            end
        end
        apply_parent_visible(slot, true)
    end

    self.bind_slot = dual(bind_slot_impl)
    self.get_slot = dual(function(slot_key) return self.slots[slot_key] end)
    self.set_base_position = dual(function(slot_key, x, y)
        local slot = assert(self.slots[slot_key], "unknown portrait slot: " .. tostring(slot_key))
        slot.base_x, slot.base_y = x, y
    end)
    self.set_portrait = dual(set_portrait_impl)
    self.set_pose = dual(set_pose_impl)
    self.reset_pose = dual(function(slot_key)
        set_pose_impl(slot_key, {
            dx = 0, dy = 0, scale_x = 1, scale_y = 1, rot_z = 0,
            flash = 0, opacity = 1, visible = true,
        })
    end)
    self.clear_slot = dual(clear_slot_impl)
    self.clear_all = dual(function()
        for slot_key in pairs(self.slots) do
            clear_slot_impl(slot_key)
        end
    end)
    self.stats = dual(function()
        local out = {}
        for k, v in pairs(self.stats_data) do out[k] = v end
        return out
    end)
    self.get_last_error = dual(function() return self.last_error end)
    self.reset_stats = dual(function()
        self.stats_data = new_stats()
        self.last_error = nil
    end)

    return self
end

return M
