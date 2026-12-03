"""Render engine-driven Game Juice GIFs, MP4s, and timestamped continuous frame strips."""

import argparse
from functools import lru_cache
import json
import math
from pathlib import Path
import random
import runpy
import shutil
import subprocess

from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageFont, ImageOps


ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "docs/evidence/golden-juice"
ATLAS = runpy.run_path(str(ROOT / "scripts/render-turtle-atlas.py"))

STAGE_W, STAGE_H = 880, 340
SHOP_W, SHOP_H = 880, 440
WORLD_SCALE, ORIGIN_Y, PORTRAIT = 0.88, 250, 74
INK, MUTED, PAPER = "#2E1C13", "#634737", "#FFF6DF"
WALNUT, WALNUT_DEEP, GOLD, EMERALD = "#5C351E", "#3A2112", "#FFC754", "#2E9E5B"
SIDES = {"player": ("#BDE9A1", "#285B32"), "enemy": ("#EBC9A6", "#7E3F21")}

LUA_DRIVER = r"""
assert(_VERSION == 'Lua 5.4', 'requires Lua 5.4')
package.path = 'src/?.lua;platform/?.lua;' .. package.path
local engine = require('autopets.turtle.engine')
local catalog = require('autopets.turtle.catalog')
local ok_art, art = pcall(require, 'autopets.art_turtle')
if not ok_art then
    -- Fallback to git HEAD art snapshot in-memory if working-tree art_turtle is mid-edit by a parallel task.
    local function load_git(rel)
        local p = assert(io.popen('git show HEAD:' .. rel, 'r'))
        local src = assert(p:read('*a'))
        p:close()
        return assert(load(src, '@' .. rel))()
    end
    package.loaded['autopets.art_palette'] = load_git('src/autopets/art_palette.lua')
    package.loaded['autopets.art_turtle_t1_t3'] = load_git('src/autopets/art_turtle_t1_t3.lua')
    package.loaded['autopets.art_turtle_t4_t6'] = load_git('src/autopets/art_turtle_t4_t6.lua')
    package.loaded['autopets.art_turtle_items'] = load_git('src/autopets/art_turtle_items.lua')
    art = load_git('src/autopets/art_turtle.lua')
    package.loaded['autopets.art_turtle'] = art
end
local juice = require('autopets.juice')
local shop_ctrl = require('turtle_shop_controller')
local shop_juice = require('turtle_shop_juice')

local function index_map(tbl)
    local out = {}
    for k, v in pairs(tbl or {}) do out[tostring(k)] = v end
    return out
end

local function sample_battle_clip(player_team, enemy_team, seed, start_ms, end_ms, fps, strip_times, pace)
    local battle = engine.resolve(player_team, enemy_team, seed, catalog)
    local plan = juice.compile(battle.events, nil, pace and {pace = pace} or nil)
    local replay = juice.player(plan)
    local clock, prev_snd, snd_at = 0, nil, -9999
    replay.update(0)

    local function sound_at(t_ms)
        while clock < t_ms do
            replay.update(0.001)
            clock = clock + 1
            local s = replay.active_sound()
            if s ~= prev_snd then prev_snd, snd_at = s, clock end
        end
        local s = replay.active_sound()
        if s and (clock - snd_at) < juice.SOUND_HOOKS[s.soundKey].occupancyMs + 80 then
            return {soundKey = s.soundKey, staticId = s.staticId, atMs = snd_at}
        end
        return nil
    end

    local all_t, seen = {}, {}
    local step = 1000 / fps
    local t = start_ms
    while t <= end_ms + 0.5 do
        local ti = math.floor(t + 0.5)
        if not seen[ti] then seen[ti] = true; all_t[#all_t + 1] = ti end
        t = t + step
    end
    for _, st in ipairs(strip_times) do
        local ti = math.floor(st + 0.5)
        if not seen[ti] then seen[ti] = true; all_t[#all_t + 1] = ti end
    end
    table.sort(all_t)

    local by_t = {}
    for _, ti in ipairs(all_t) do
        local snd = sound_at(ti)
        local f = juice.sample(plan, ti)
        f.poses = index_map(f.poses)
        f.ghosts = index_map(f.ghosts)
        by_t[tostring(ti)] = {t = ti, frame = f, sound = snd}
    end

    local gif_times = {}
    t = start_ms
    while t <= end_ms + 0.5 do
        gif_times[#gif_times + 1] = math.floor(t + 0.5)
        t = t + step
    end

    return {gifTimes = gif_times, stripTimes = strip_times, samples = by_t, endMs = plan.endMs}
end

-- Clip 1: Heavy Melee Clash (Bison 12/22 vs Hippo 10/20, non-lethal recoil bounce!)
local clip1 = sample_battle_clip(
    {{id='bison', level=2, attack=12, health=22}, {id='fish', level=1, attack=5, health=7}, {id='turtle', level=1, attack=3, health=6}},
    {{id='hippo', level=2, attack=10, health=20}, {id='pig', level=1, attack=4, health=6}, {id='beaver', level=1, attack=4, health=6}},
    11, 290, 760, 30,
    {310, 376, 456, 484, 502, 536, 568, 616}
)

-- Clip 2: Opening Snipe Parabolic Arc + Melon Shield Block + Chili Splash Fire Arc
local clip2 = sample_battle_clip(
    {{id='pig', level=2, attack=6, health=12, perk='chili'}, {id='mosquito', level=2, attack=5, health=7}, {id='fish', level=1, attack=4, health=6}},
    {{id='deer', level=2, attack=5, health=10, perk='garlic'}, {id='turtle', level=2, attack=4, health=10, perk='melon'}, {id='crab', level=1, attack=4, health=6}},
    19, 440, 2060, 25,
    {515, 570, 645, 920, 1185, 1790, 1868, 1925}
)

-- Clip 3: Deer Lethal Knockback Off-Screen (LEFT) -> Bus Clean Same-Slot Summon -> Turkey Buff (comfortable pace)
local clip3 = sample_battle_clip(
    {{id='deer', level=2, attack=4, health=4}, {id='turkey', level=2, attack=4, health=9}, {id='fish', level=1, attack=4, health=6}},
    {{id='badger', level=2, attack=7, health=10}, {id='mosquito', level=1, attack=3, health=5}},
    23, 1500, 3920, 25,
    {1785, 1910, 2060, 2240, 2380, 2810, 2970, 3620},
    'comfortable'
)

-- Clip 5: Mutual Lethal Knockback Off-Screen (Ant flies LEFT + Pig flies RIGHT simultaneously, comfortable pace)
local clip5 = sample_battle_clip(
    {{id='ant', level=2, attack=5, health=4}, {id='fish', level=1, attack=4, health=6}},
    {{id='pig', level=2, attack=5, health=4}, {id='beaver', level=1, attack=4, health=6}},
    17, 520, 1520, 30,
    {660, 790, 865, 945, 1050, 1170, 1300, 1410},
    'comfortable'
)

-- Clip 6: Simultaneous 4-Unit Hedgehog AoE Multi-Death (Ant+Duck LEFT, Pig+Beaver RIGHT, zero flicker/eviction)
local clip6 = sample_battle_clip(
    {{id='hedgehog', level=2, attack=4, health=3}, {id='ant', level=1, attack=2, health=2}, {id='duck', level=1, attack=2, health=2}},
    {{id='fish', level=1, attack=4, health=3}, {id='pig', level=1, attack=2, health=2}, {id='beaver', level=1, attack=2, health=2}},
    17, 3050, 3760, 30,
    {3140, 3210, 3270, 3340, 3420, 3500, 3580, 3660},
    'comfortable'
)

-- Clip 4: Shop Juice (real turtle_shop_controller + turtle_shop_juice)
local ctrl = shop_ctrl.new()
local sj = shop_juice.new({stagger_ms = 35})

local shop_states = {
    -- State snapshots keyed by stage index
    [1] = {gold = 10, team = {
        {slot=2, id='fish', atk=2, hp=3, lv=1, xp=0},
        {slot=3, id='pig', atk=4, hp=1, lv=1, xp=0},
    }, pets = {
        {slot=1, id='ant', atk=2, hp=2, price=3},
        {slot=2, id='deer', atk=2, hp=2, price=3},
        {slot=3, id='beaver', atk=3, hp=2, price=3},
        {slot=4, id='mosquito', atk=2, hp=2, price=3},
        {slot=5, id='duck', atk=2, hp=3, price=3},
    }, foods = {
        {slot=1, id='apple', price=3},
        {slot=2, id='honey', price=3},
    }},
    [2] = {gold = 7, team = {
        {slot=1, id='ant', atk=2, hp=2, lv=1, xp=0},
        {slot=2, id='fish', atk=2, hp=3, lv=1, xp=0},
        {slot=3, id='pig', atk=4, hp=1, lv=1, xp=0},
    }, pets = {
        {slot=2, id='deer', atk=2, hp=2, price=3},
        {slot=3, id='beaver', atk=3, hp=2, price=3},
        {slot=4, id='mosquito', atk=2, hp=2, price=3},
        {slot=5, id='duck', atk=2, hp=3, price=3},
    }, foods = {
        {slot=1, id='apple', price=3},
        {slot=2, id='honey', price=3},
    }},
    [3] = {gold = 4, team = {
        {slot=1, id='ant', atk=3, hp=3, lv=1, xp=0},
        {slot=2, id='fish', atk=2, hp=3, lv=1, xp=0},
        {slot=3, id='pig', atk=4, hp=1, lv=1, xp=0},
    }, pets = {
        {slot=2, id='deer', atk=2, hp=2, price=3},
        {slot=3, id='beaver', atk=3, hp=2, price=3},
        {slot=4, id='mosquito', atk=2, hp=2, price=3},
        {slot=5, id='duck', atk=2, hp=3, price=3},
    }, foods = {
        {slot=2, id='honey', price=3},
    }},
    [4] = {gold = 1, team = {
        {slot=1, id='ant', atk=4, hp=4, lv=2, xp=0},
        {slot=2, id='fish', atk=2, hp=3, lv=1, xp=0},
        {slot=3, id='pig', atk=4, hp=1, lv=1, xp=0},
    }, pets = {
        {slot=2, id='deer', atk=2, hp=2, price=3},
        {slot=3, id='beaver', atk=3, hp=2, price=3},
        {slot=4, id='mosquito', atk=2, hp=2, price=3},
        {slot=5, id='duck', atk=2, hp=3, price=3},
    }, foods = {
        {slot=2, id='honey', price=3},
    }},
    [5] = {gold = 1, team = {
        {slot=1, id='ant', atk=4, hp=4, lv=2, xp=0},
        {slot=2, id='fish', atk=2, hp=3, lv=1, xp=0},
        {slot=3, id='pig', atk=4, hp=1, lv=1, xp=0},
    }, pets = {
        {slot=2, id='deer', atk=2, hp=2, price=3, frozen=true},
        {slot=3, id='beaver', atk=3, hp=2, price=3},
        {slot=4, id='mosquito', atk=2, hp=2, price=3},
        {slot=5, id='duck', atk=2, hp=3, price=3},
    }, foods = {
        {slot=2, id='honey', price=3},
    }},
    [6] = {gold = 0, team = {
        {slot=1, id='ant', atk=4, hp=4, lv=2, xp=0},
        {slot=2, id='fish', atk=2, hp=3, lv=1, xp=0},
        {slot=3, id='pig', atk=4, hp=1, lv=1, xp=0},
    }, pets = {
        {slot=1, id='cricket', atk=1, hp=2, price=3},
        {slot=2, id='deer', atk=2, hp=2, price=3, frozen=true},
        {slot=3, id='horse', atk=2, hp=1, price=3},
        {slot=4, id='otter', atk=1, hp=3, price=3},
        {slot=5, id='swan', atk=1, hp=2, price=3},
    }, foods = {
        {slot=1, id='garlic', price=3},
        {slot=2, id='cupcake', price=3},
    }},
}

local script_events = {
    {at = 80,  state = 2, ev = {kind='buy', soundKey='buy', target_slot=1, gold_delta=-3, item_id='ant'}},
    {at = 480, state = 3, ev = {kind='feed', soundKey='feed', target_slot=1, gold_delta=-3, popupText='攻+1 命+1', item_id='apple'}},
    {at = 920, state = 4, ev = {kind='level_up', soundKey='level_up', slot=1, item_id='ant'}},
    {at = 1480, state = 5, ev = {kind='freeze', soundKey='freeze', offer_index=2, shelf='pet', item_id='deer'}},
    {at = 1820, state = 6, ev = {kind='reroll', soundKey='reroll', pet_slots=5, food_slots=2, frozen_pets={[2]=true}}},
}

local shop_strip_times = {178, 275, 565, 740, 1080, 1200, 1555, 1915}
local shop_frames, shop_by_t = {}, {}
local cur_state, next_ev = 1, 1
local step_ms = 40 -- 25 fps
local cur_ms = 0
local need_set = {}
for _, st in ipairs(shop_strip_times) do need_set[st] = true end
for ms = 0, 2240, step_ms do need_set[ms] = true end
local sorted_ms = {}
for ms in pairs(need_set) do sorted_ms[#sorted_ms + 1] = ms end
table.sort(sorted_ms)

local prev_ms = 0
for _, ms in ipairs(sorted_ms) do
    local dt = (ms - prev_ms) / 1000
    if dt > 0 then sj.update(dt) end
    while script_events[next_ev] and script_events[next_ev].at <= ms do
        local se = script_events[next_ev]
        cur_state = se.state
        ctrl:emit_feedback(se.ev)
        local drained = ctrl:drain_feedback()
        -- Preserve extra fields (popupText, shelf, frozen_pets)
        for k, v in pairs(se.ev) do if drained[1][k] == nil then drained[1][k] = v end end
        sj.push(drained)
        next_ev = next_ev + 1
    end
    local f = sj.sample()
    shop_by_t[tostring(ms)] = {t = ms, state = shop_states[cur_state], juice = f}
    prev_ms = ms
end

local shop_gif_times = {}
for ms = 0, 2240, step_ms do shop_gif_times[#shop_gif_times + 1] = ms end
local clip4 = {gifTimes = shop_gif_times, stripTimes = shop_strip_times, samples = shop_by_t}

-- Export all art needed
local portraits, foods, perks, names = {}, {}, {}, {}
for id, layers in pairs(art.pet) do portraits[id] = layers end
for id, layers in pairs(art.token) do portraits[id] = layers end
for id, layers in pairs(art.food) do foods[id] = layers end
for id, layers in pairs(art.perk) do perks[id] = layers end
for id, def in pairs(catalog.pet_by_id) do names[id] = def.name end
for id, def in pairs(catalog.token_by_id) do names[id] = def.name end
for id, def in pairs(catalog.food_by_id) do names[id] = def.name end

local escapes = {['"']='\\"', ['\\']='\\\\', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t'}
local function to_json(v)
    local t = type(v)
    if t == 'string' then
        return '"' .. v:gsub('[%z\1-\31\\"]', function(c) return escapes[c] or ('\\u%04x'):format(c:byte()) end) .. '"'
    elseif t == 'number' or t == 'boolean' then return tostring(v)
    elseif t == 'nil' then return 'null' end
    local parts, count = {}, 0
    for _ in pairs(v) do count = count + 1 end
    if count == #v then
        for i = 1, #v do parts[i] = to_json(v[i]) end
        return '[' .. table.concat(parts, ',') .. ']'
    end
    for k, val in pairs(v) do parts[#parts + 1] = to_json(tostring(k)) .. ':' .. to_json(val) end
    table.sort(parts)
    return '{' .. table.concat(parts, ',') .. '}'
end

io.write(to_json({
    clip1 = clip1, clip2 = clip2, clip3 = clip3, clip4 = clip4, clip5 = clip5, clip6 = clip6,
    portraits = portraits, foods = foods, perks = perks, names = names,
}))
"""


@lru_cache(maxsize=None)
def font(size, style="regular"):
    candidates = {
        "regular": ("C:/Windows/Fonts/msyh.ttc", "NotoSansCJK-Regular.ttc"),
        "bold": ("C:/Windows/Fonts/msyhbd.ttc", "NotoSansCJK-Bold.ttc"),
        "mono": ("C:/Windows/Fonts/consola.ttf", "DejaVuSansMono.ttf"),
    }
    for path in candidates[style]:
        try:
            return ImageFont.truetype(path, size, index=2 if path.startswith("NotoSansCJK") else 0)
        except OSError:
            pass
    return ATLAS["load_font"](size, bold=style == "bold")


def label(draw, xy, value, size, color=INK, style="regular", anchor="lm", **kwargs):
    draw.text(xy, str(value), font=font(size, style), fill=color, anchor=anchor, **kwargs)


def rgba(color, alpha=1.0):
    return (*ImageColor.getrgb(color), round(255 * max(0.0, min(1.0, alpha))))


def box(x, y, w, h):
    return x - w / 2, y - h / 2, x + w / 2, y + h / 2


def point(x, y):
    return STAGE_W / 2 + x * WORLD_SCALE, ORIGIN_Y - y * WORLD_SCALE


def slot_x(side, slot):
    return (50 + 100 * (slot - 1)) * (-1 if side == "player" else 1)


def star(draw, x, y, radius, color, inner=0.46, tips=5, outline=None):
    pts = []
    for i in range(2 * tips):
        ang = -math.pi / 2 + i * math.pi / tips
        r = radius if i % 2 == 0 else radius * inner
        pts.append((x + r * math.cos(ang), y + r * math.sin(ang)))
    draw.polygon(pts, fill=color, outline=outline)


def shield_poly(draw, x, y, w, h, fill, outline=None, width=2):
    pts = [
        (x - w / 2, y - h * 0.46), (x + w / 2, y - h * 0.46),
        (x + w / 2, y + h * 0.12), (x + w * 0.30, y + h * 0.34),
        (x, y + h * 0.52), (x - w * 0.30, y + h * 0.34), (x - w / 2, y + h * 0.12),
    ]
    draw.polygon(pts, fill=fill)
    if outline:
        draw.line(pts + pts[:1], fill=outline, width=width, joint="curve")


def heart_shape(draw, x, y, w, h, fill, outline=None):
    draw.ellipse((x - w * 0.48, y - h * 0.45, x + w * 0.04, y + h * 0.10), fill=fill, outline=outline, width=2 if outline else 0)
    draw.ellipse((x - w * 0.04, y - h * 0.45, x + w * 0.48, y + h * 0.10), fill=fill, outline=outline, width=2 if outline else 0)
    draw.polygon([(x - w * 0.47, y - h * 0.06), (x + w * 0.47, y - h * 0.06), (x, y + h * 0.52)], fill=fill)
    if outline:
        draw.line([(x - w * 0.46, y - h * 0.05), (x, y + h * 0.52), (x + w * 0.46, y - h * 0.05)], fill=outline, width=2)
    draw.ellipse((x - w * 0.42, y - h * 0.39, x + w * 0.01, y + h * 0.05), fill=fill)
    draw.ellipse((x - w * 0.01, y - h * 0.39, x + w * 0.42, y + h * 0.05), fill=fill)


def draw_snowflake(draw, x, y, r, color):
    for i in range(3):
        ang = i * math.pi / 3
        dx, dy = math.cos(ang) * r, math.sin(ang) * r
        draw.line((x - dx, y - dy, x + dx, y + dy), fill=color, width=2)
    draw.ellipse(box(x, y, r * 0.45, r * 0.45), fill=color)


def draw_trophy(draw, x, y, color, outline="#6B3A0E"):
    draw.polygon([(x - 6, y - 6), (x + 6, y - 6), (x + 4, y + 1), (x - 4, y + 1)], fill=color, outline=outline)
    draw.rectangle((x - 2, y + 1, x + 2, y + 5), fill=color)
    draw.rectangle((x - 5, y + 4, x + 5, y + 7), fill=color, outline=outline)


def pill(draw, x, y, value, bg, fg, size=13, align="left", style="bold", outline=None):
    w = math.ceil(draw.textlength(value, font=font(size, style))) + 20
    left = x - w if align == "right" else x
    draw.rounded_rectangle((left, y - 12, left + w, y + 12), 11, fill=bg, outline=outline, width=1 if outline else 0)
    label(draw, (left + w / 2, y), value, size, fg, style, "mm")


def render_v4_portrait(layers_tuple, out_size=136):
    """Render v4 extended 6-primitive + rotation + alpha portrait (44px Y-up canvas)."""
    ss = 3
    dim = out_size * ss
    scale = dim / 44.0
    canvas = Image.new("RGBA", (dim, dim), (0, 0, 0, 0))
    for layer in layers_tuple:
        img_id = layer[0]
        lx, ly, lw, lh = layer[1], layer[2], layer[3], layer[4]
        r, g, b = int(layer[5]), int(layer[6]), int(layer[7])
        rot = float(layer[8]) if len(layer) > 8 and layer[8] is not None else 0.0
        a = int(layer[9]) if len(layer) > 9 and layer[9] is not None else 255
        if lw <= 0 or lh <= 0 or a <= 0:
            continue
        pw, ph = max(2, round(lw * scale)), max(2, round(lh * scale))
        pad = 6
        tile = Image.new("RGBA", (pw + pad * 2, ph + pad * 2), (0, 0, 0, 0))
        td = ImageDraw.Draw(tile)
        col = (r, g, b, a)
        x0, y0, x1, y1 = pad, pad, pad + pw, pad + ph
        cx, cy = pad + pw / 2.0, pad + ph / 2.0
        if img_id == 100001:
            td.rectangle((x0, y0, x1, y1), fill=col)
        elif img_id in (100002, 106025):
            td.ellipse((x0, y0, x1, y1), fill=col)
        elif img_id == 100003:
            td.polygon([(cx, y0), (x1, y1), (x0, y1)], fill=col)
        elif img_id == 100004:
            pts = []
            for i in range(8):
                ang = -math.pi / 2 + i * math.pi / 4
                rx = (pw / 2.0) * (1.0 if i % 2 == 0 else 0.34)
                ry = (ph / 2.0) * (1.0 if i % 2 == 0 else 0.34)
                pts.append((cx + rx * math.cos(ang), cy + ry * math.sin(ang)))
            td.polygon(pts, fill=col)
        elif img_id == 100005:
            pts = []
            for i in range(10):
                ang = -math.pi / 2 + i * math.pi / 5
                rx = (pw / 2.0) * (1.0 if i % 2 == 0 else 0.44)
                ry = (ph / 2.0) * (1.0 if i % 2 == 0 else 0.44)
                pts.append((cx + rx * math.cos(ang), cy + ry * math.sin(ang)))
            td.polygon(pts, fill=col)
        elif img_id == 100006:
            stroke = max(2, round(min(pw, ph) * 0.14))
            td.ellipse((x0, y0, x1, y1), outline=col, width=stroke)
        else:
            td.ellipse((x0, y0, x1, y1), fill=col)
        if abs(rot) > 0.05:
            tile = tile.rotate(rot, resample=Image.Resampling.BICUBIC, expand=True)
        dest_x = round(dim / 2.0 + lx * scale - tile.width / 2.0)
        dest_y = round(dim / 2.0 - ly * scale - tile.height / 2.0)
        canvas.alpha_composite(tile, (dest_x, dest_y))
    return canvas.resize((out_size, out_size), Image.Resampling.LANCZOS)


@lru_cache(maxsize=160)
def sticker_portrait(layers_tuple, mirrored, outline_px=3):
    """Render portrait with Direction B/C warm-white sticker outline."""
    base = render_v4_portrait(layers_tuple, 136)
    if mirrored:
        base = ImageOps.mirror(base)
    if outline_px <= 0:
        return base
    pad = outline_px + 4
    w, h = base.width + pad * 2, base.height + pad * 2
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    canvas.alpha_composite(base, (pad, pad))
    alpha = canvas.getchannel("A")
    dilated = alpha.filter(ImageFilter.MaxFilter(outline_px * 2 + 1))
    sticker = Image.new("RGBA", (w, h), (255, 250, 238, 255))
    sticker.putalpha(dilated)
    sticker.alpha_composite(canvas)
    return sticker


def place_art(canvas, layers, x, y, w, h, mirrored=False, alpha=1.0, flash=0.0, rot_z=0.0, outline=True):
    """Draw portrait with scale, rotation (rot_z deg CW for +1), crisp silhouette-preserving flash, alpha."""
    if alpha <= 0.01 or w < 1 or h < 1:
        return
    base = sticker_portrait(tuple(map(tuple, layers)), mirrored, 3 if outline else 0)
    img = base.resize((max(1, round(w)), max(1, round(h))), Image.Resampling.LANCZOS)
    if flash > 0.01:
        mask = img.getchannel("A")
        img = Image.blend(img, Image.new("RGBA", img.size, "#FFFDF5"), min(0.72, flash * 0.72))
        img.putalpha(mask)
    if abs(rot_z) > 0.05:
        img = img.rotate(-rot_z, resample=Image.Resampling.BICUBIC, expand=True)
    if alpha < 0.999:
        mask = img.getchannel("A").point(lambda v: round(v * max(0.0, min(1.0, alpha))))
        img.putalpha(mask)
    canvas.alpha_composite(img, (round(x - img.width / 2), round(y - img.height / 2)))


@lru_cache(maxsize=1)
def battle_stage_bg():
    """Direction B warm storybook split stage: sunlit meadow left, muted terracotta canyon right."""
    img = Image.new("RGBA", (STAGE_W, STAGE_H), "#8ADCF7")
    draw = ImageDraw.Draw(img)
    # Sky gradient
    top_l, bot_l = ImageColor.getrgb("#78CEF2"), ImageColor.getrgb("#E4F7FF")
    top_r, bot_r = ImageColor.getrgb("#D8B898"), ImageColor.getrgb("#F4E1C6")
    for y in range(148):
        u = y / 147
        cl = tuple(round(a + (b - a) * u) for a, b in zip(top_l, bot_l))
        cr = tuple(round(a + (b - a) * u) for a, b in zip(top_r, bot_r))
        for seg in range(16):
            s = seg / 15
            x0, x1 = round(STAGE_W * seg / 16), round(STAGE_W * (seg + 1) / 16)
            mix = max(0.0, min(1.0, (s - 0.35) / 0.30))
            c = tuple(round(a + (b - a) * mix) for a, b in zip(cl, cr))
            draw.line((x0, y, x1, y), fill=c)

    # Sun & fluffy clouds
    light = Image.new("RGBA", img.size)
    sd = ImageDraw.Draw(light)
    sd.ellipse(box(130, 56, 128, 128), fill=rgba("#FFE27A", 0.22))
    sd.ellipse(box(130, 56, 86, 86), fill=rgba("#FFF2A8", 0.42))
    sd.ellipse(box(130, 56, 52, 52), fill="#FFF8CE")
    for cx, cy, sc in [(260, 48, 0.95), (565, 42, 0.78), (760, 58, 0.85)]:
        for dx, dy, cw, ch in [(-28, 4, 46, 16), (-10, -6, 44, 26), (16, -3, 44, 22), (38, 4, 36, 14)]:
            sd.ellipse(box(cx + dx * sc, cy + dy * sc, cw * sc, ch * sc), fill=rgba("#FFFDF2", 0.86))
    img.alpha_composite(light)

    # Rolling organic hills (left meadow, right muted canyon)
    draw.ellipse((-160, 96, STAGE_W * 0.60, 250), fill="#9CD97E")
    draw.ellipse((STAGE_W * 0.44, 102, STAGE_W + 170, 258), fill="#CFA279")
    draw.ellipse((-120, 134, STAGE_W * 0.58, 320), fill="#83C963")
    draw.ellipse((STAGE_W * 0.45, 138, STAGE_W + 140, 325), fill="#C9966E")

    # Playfield band split with soft organic seam
    draw.rectangle((0, 166, STAGE_W // 2, STAGE_H), fill="#9BE068")
    draw.rectangle((STAGE_W // 2, 166, STAGE_W, STAGE_H), fill="#DCAD82")
    draw.ellipse((STAGE_W // 2 - 42, 152, STAGE_W // 2 + 42, 345), fill="#C6C876")
    draw.rectangle((0, STAGE_H - 22, STAGE_W, STAGE_H), fill=WALNUT)
    draw.line((0, STAGE_H - 22, STAGE_W, STAGE_H - 22), fill="#D9A462", width=3)

    # Soft shrubs & grass tufts (organic Direction B detail)
    rng = random.Random(42)
    for bx, by, r, col in [(36, 152, 22, "#59A148"), (68, 156, 18, "#6AB554"), (820, 154, 20, "#B07C56"), (850, 158, 16, "#9A6947")]:
        draw.ellipse(box(bx, by, r * 2.1, r * 1.3), fill=col)
    for _ in range(44):
        gx, gy = rng.randrange(18, STAGE_W // 2 - 20), rng.randrange(176, STAGE_H - 30)
        draw.line((gx - 2, gy - 4, gx, gy, gx + 3, gy - 5), fill="#CBEF98", width=1)
    for _ in range(36):
        gx, gy = rng.randrange(STAGE_W // 2 + 20, STAGE_W - 18), rng.randrange(176, STAGE_H - 30)
        draw.ellipse((gx, gy, gx + 4, gy + 2), fill="#C18F67")

    # Ally & enemy lane mats + slot footing pads (no harsh yellow center circle!)
    for side, (bg, border) in [("player", ("#B6E595", "#68B454")), ("enemy", ("#E4BE96", "#B68057"))]:
        cx = point(slot_x(side, 3), 0)[0]
        draw.rounded_rectangle(box(cx, 224, 412, 84), 38, fill=bg, outline=border, width=2)
        for s in range(1, 6):
            sx = point(slot_x(side, s), 0)[0]
            draw.ellipse(box(sx, 234, 62, 14), fill=rgba(border, 0.25))

    # Subtle center clash divider line (no unwanted yellow spot)
    cx, _ = point(0, 44)
    draw.line((cx, 166, cx, 300), fill=rgba("#FFF5DA", 0.55), width=2)
    return img


def draw_battle_stats(canvas, draw, unit, data, x, y, shielded):
    # Pet name + stars
    name = data["names"].get(unit["id"], unit["id"])
    label(draw, (x - 6, y - 3), name, 12, INK, "bold", "mm", stroke_width=2, stroke_fill=PAPER)
    for i in range(unit.get("level", 1)):
        star(draw, x + 16 + 8 * i, y - 3, 4.4, "#824011")
        star(draw, x + 16 + 8 * i, y - 3, 3.0, GOLD)

    # Graphic Attack Shield (left) + Health Heart (right) — Gate 1 approved!
    ax, ay = x - 20, y + 19
    shield_poly(draw, ax, ay + 1, 32, 26, "#49200D")
    shield_poly(draw, ax, ay, 29, 23, "#FFC04A", "#6B3410", 2)
    label(draw, (ax, ay), unit["attack"], 13, "#49200D", "bold", "mm")

    hx, hy = x + 20, y + 19
    heart_shape(draw, hx, hy + 1, 32, 26, "#49200D")
    heart_shape(draw, hx, hy, 29, 23, "#D63354", "#6B1A2A")
    label(draw, (hx, hy - 1), unit["health"], 13, "#FFF9F0", "bold", "mm")

    # HP bar
    max_hp = max(1, unit.get("max_health", unit["health"]))
    draw.rounded_rectangle(box(x, y + 36, 54, 5), 2, fill="#4A252F")
    fill_w = max(0, min(50, 50 * unit["health"] / max_hp))
    if fill_w > 0:
        draw.rounded_rectangle((x - 25, y + 34, x - 25 + fill_w, y + 38), 2, fill="#EE4E6C")
    if shielded:
        draw.rounded_rectangle(box(x, y + 36, 58, 9), 3, outline="#2B7BB9", width=2)

    # Perk emblem
    perk = unit.get("perk")
    if perk and perk in data["perks"]:
        px, py = x + 26, y - 64
        draw.ellipse(box(px, py, 24, 24), fill="#FFF6DF", outline="#754021", width=2)
        place_art(canvas, data["perks"][perk], px, py, 18, 18, outline=False)


def render_battle_frame(sample, data):
    frame = sample["frame"]
    world = battle_stage_bg().copy()
    entries = []
    for uid_str, ghost in sorted((frame["ghosts"] or {}).items(), key=lambda kv: int(kv[0]) if kv[0].isdigit() else kv[0]):
        entries.append((ghost["unit"], ghost["x"], True))
    for side, team in frame["board"].items():
        for slot, unit in enumerate(team, 1):
            entries.append((unit, slot_x(side, slot), False))
    entries.sort(key=lambda e: (not e[2], -abs(e[1])))

    # Back layer: shadows, speed trails, buff swell halos, skill glows, soft impact smoke (behind silhouettes!)
    back = Image.new("RGBA", world.size)
    fx = ImageDraw.Draw(back)
    for unit, wx, _ in entries:
        p = frame["poses"].get(str(unit["uid"]))
        if not p or p.get("offscreen"):
            continue
        if not p.get("knockback"):
            sx, sy = point(wx + p["dx"], 16)
            fx.ellipse(box(sx, sy, 62 * p["scaleX"], 12), fill=rgba("#344D28", 0.34 * p["alpha"]))
        if trail := p.get("trail"):
            tx, ty = point(trail["x"], trail["y"])
            fx.ellipse(box(tx, ty, trail["w"] * 1.15, trail["h"] * 1.3), fill=rgba("#FFD76B", trail["alpha"] * 0.55))
            fx.ellipse(box(tx, ty, trail["w"] * 0.75, trail["h"] * 0.75), fill=rgba("#FFF6D1", trail["alpha"] * 0.85))
        if bg := p.get("buffGlow", 0):
            if bg > 0.02:
                bx, by = point(wx + p["dx"], 46 + p["dy"])
                bsz = PORTRAIT * (1.15 + 0.32 * bg)
                fx.ellipse(box(bx, by, bsz, bsz), fill=rgba("#B9F5A2", bg * 0.36), outline=rgba("#FFE27A", bg * 0.85), width=3)
    for glow in frame["glows"]:
        gx, gy = point(glow["x"], glow["y"])
        sz, a = PORTRAIT * glow["scale"], glow["alpha"]
        fx.ellipse(box(gx, gy, sz * 1.12, sz * 1.12), fill=rgba("#FFE08A", a * 0.55), outline=rgba("#FFF9D1", a), width=3)
        fx.ellipse(box(gx, gy, sz * 1.28, sz * 1.28), outline=rgba("#C77E28", a * 0.70), width=2)
        for i in range(8):
            ang = i * math.tau / 8 + 0.25
            star(fx, gx + math.cos(ang) * sz * 0.62, gy + math.sin(ang) * sz * 0.62, 5, rgba("#FFF4B9", a), tips=4)
    for imp in frame["impacts"]:
        ix, iy = point(imp["x"], imp["y"])
        for lay in imp["layers"]:
            fx.ellipse(box(ix, iy, lay["w"] * 1.25, lay["h"] * 1.15), fill=rgba(lay["color"], lay["alpha"] * 0.55))
    world.alpha_composite(back)

    # Portraits with full scale + rotZ + crisp flash + alpha + sticker outline!
    for unit, wx, _ in entries:
        p = frame["poses"].get(str(unit["uid"]))
        if not p or p.get("offscreen"):
            continue
        x, y = point(wx + p["dx"], 46 + p["dy"])
        layers = data["portraits"].get(unit["id"])
        if layers:
            place_art(world, layers, x, y, PORTRAIT * p["scaleX"], PORTRAIT * p["scaleY"],
                      mirrored=(unit["side"] == "enemy"), alpha=p["alpha"], flash=p["flashAlpha"], rot_z=p.get("rotZ", 0))
        if "shieldScale" in p:
            glass = Image.new("RGBA", world.size)
            s = p["shieldScale"]
            shield_poly(ImageDraw.Draw(glass), x, y, 70 * s, 68 * s, rgba("#BCEBFF", 0.30), rgba("#235C9F", 0.88), 3)
            shield_poly(ImageDraw.Draw(glass), x, y, 60 * s, 58 * s, None, rgba("#E9FCFF", 0.95), 2)
            world.alpha_composite(glass)

    # Front FX: projectiles, chili directional fire arcs, crisp impact sparks (no murky smoke!), summon dusts
    front = Image.new("RGBA", world.size)
    fd = ImageDraw.Draw(front)
    for shot in frame["projectiles"]:
        px, py = point(shot["x"], shot["y"])
        tx, ty = point(shot["trail"]["x"], shot["trail"]["y"])
        if tail := shot.get("tail"):
            t2x, t2y = point(tail["x"], tail["y"])
            fd.line((t2x, t2y, tx, ty), fill=rgba("#FF9E3D", 0.42), width=5)
        fd.line((tx, ty, px, py), fill=rgba("#FFAA48", 0.82), width=9)
        fd.line((tx, ty, px, py), fill="#FFF6C8", width=4)
        ang = math.radians(shot.get("rotZ", 0))
        ca, sa = math.cos(ang), -math.sin(ang)
        tip = (px + ca * 13, py + sa * 13)
        left_w = (px - ca * 7 - sa * 7, py - sa * 7 + ca * 7)
        right_w = (px - ca * 7 + sa * 7, py - sa * 7 - ca * 7)
        fd.ellipse(box(px, py, 24, 24), fill=rgba("#FFAA48", 0.35))
        fd.polygon([tip, left_w, (px - ca * 3, py - sa * 3), right_w], fill="#FF922B", outline="#7A2E0E")
        fd.ellipse(box(px + ca * 2, py + sa * 2, 7, 7), fill="#FFFDF5")

    for arc in frame.get("arcs") or []:
        a = arc["alpha"]
        if a <= 0.02:
            continue
        x0, x1, prog = arc["fromX"], arc["toX"], arc["progress"]
        pts = []
        steps = 14
        for i in range(steps + 1):
            u = (i / steps) * prog
            ax = x0 + (x1 - x0) * u
            ay = arc["y"] + 150 * u * (1 - u)
            pts.append(point(ax, ay))
        if len(pts) >= 2:
            fd.line(pts, fill=rgba(arc["color"], a * 0.48), width=14, joint="curve")
            fd.line(pts, fill=rgba(arc["color"], a * 0.92), width=7, joint="curve")
            fd.line(pts, fill=rgba(arc["core"], a * 0.95), width=3, joint="curve")
            hx, hy = pts[-1]
            star(fd, hx, hy, 14 * (0.7 + 0.4 * a), rgba("#FF5A36", a), inner=0.42, tips=6)
            star(fd, hx, hy, 8 * (0.7 + 0.4 * a), rgba("#FFF4B8", a), inner=0.45, tips=6)

    for imp in frame["impacts"]:
        ix, iy = point(imp["x"], imp["y"])
        outer = imp["layers"][0]
        strength = min(1.0, outer["alpha"] / 0.58)
        rad = outer["w"] * 0.56 + 4
        # Crisp narrow contact spark star + radial speed lines (leaves animal silhouettes sharp!)
        star(fd, ix, iy, rad + 3, rgba("#9D4B19", strength * 0.85), inner=0.28, tips=8)
        star(fd, ix, iy, rad - 1, rgba("#FFE07A", strength * 0.92), inner=0.30, tips=8)
        star(fd, ix, iy, rad * 0.52, rgba("#FFFDF5", strength * 0.95), inner=0.36, tips=8)
        for ang in (-2.75, -1.98, -1.05, -0.24, 0.62, 1.55, 2.22):
            dx, dy = math.cos(ang), math.sin(ang)
            fd.line((ix + dx * (rad + 8), iy + dy * (rad + 8), ix + dx * (rad + 22), iy + dy * (rad + 22)),
                    fill=rgba("#9A4216", strength * 0.88), width=3)

    for dust in frame["dusts"]:
        dx, dy = point(dust["x"], dust["y"])
        dw, dh, a = dust["w"] * 1.15, dust["h"] * 1.15, dust["alpha"]
        fd.ellipse(box(dx, dy + 2, dw + 5, dh + 5), fill=rgba("#B77842", a * 0.45))
        fd.ellipse(box(dx, dy, dw, dh), fill=rgba(dust["color"], a))
        fd.ellipse(box(dx - 2, dy - 2, dw * 0.55, dh * 0.55), fill=rgba("#FFFDF2", a * 0.85))
    world.alpha_composite(front)

    # Apply weighted screen shake to world layer (HUD stays locked!)
    canvas = battle_stage_bg().copy()
    sx_sh, sy_sh = round(frame["shake"]["x"]), round(-frame["shake"]["y"])
    canvas.alpha_composite(world, (sx_sh, sy_sh))
    draw = ImageDraw.Draw(canvas)

    # Stats & HUD pills (not shaken)
    for unit, wx, ghost in entries:
        if not ghost:
            p = frame["poses"].get(str(unit["uid"]), {})
            if not p.get("knockback") and not p.get("offscreen"):
                draw_battle_stats(canvas, draw, unit, data, *point(wx, 0), shielded=("shieldScale" in p))

    pill(draw, 16, 22, f"己方阵容  ·  {len(frame['board']['player'])}", "#285B32", "#E6F8D8", size=13, outline="#A9DF8A")
    pill(draw, STAGE_W - 16, 22, f"敌方阵容  ·  {len(frame['board']['enemy'])}", "#7E3F21", "#FFE6CC", size=13, align="right", outline="#EAB98B")

    # Popups with thick cartoon stroke, auto-fit width, and crisp upward floatY
    for pop in frame["popups"]:
        pl = Image.new("RGBA", canvas.size)
        pd = ImageDraw.Draw(pl)
        pop_y = pop["y"] + (pop.get("floatY", 0) if pop.get("lane") else 0)
        px, py = point(pop["x"], pop_y)
        txt = pop["text"]
        if pop["label"] == "shield":
            txt = str(pop["value"])
        text_w = math.ceil(pd.textlength(txt, font=font(pop["fontSize"], "bold"))) + (34 if pop["label"] == "shield" else 24)
        pw = max(pop["w"] * 0.86, text_w) * pop["scale"]
        ph = pop["h"] * 0.84 * pop["scale"]
        px = max(pw / 2 + 10, min(STAGE_W - pw / 2 - 10, px))
        col, a = pop["color"], pop["alpha"]
        pd.rounded_rectangle(box(px, py + 3, pw, ph), 10, fill=rgba("#492512", a * 0.38))
        pd.rounded_rectangle(box(px, py, pw, ph), 10, fill=rgba("#FFF7E0", a * 0.96), outline=rgba(col, a), width=3)
        if pop["label"] == "shield":
            shield_poly(pd, px - 14, py, 14, 15, rgba("#BCEBFF", a), rgba(col, a), 2)
        label(pd, (px + 8 if pop["label"] == "shield" else px, py), txt, pop["fontSize"], rgba(col, a), "bold", "mm")
        canvas.alpha_composite(pl)

    return canvas.convert("RGB")


@lru_cache(maxsize=1)
def shop_stage_bg():
    """Direction B Warm Wood Shop Stage (Meadow team row + Wood shelf + Walnut action bar)."""
    img = Image.new("RGBA", (SHOP_W, SHOP_H), "#8ADCF7")
    draw = ImageDraw.Draw(img)
    # Top HUD walnut bar
    draw.rectangle((0, 0, SHOP_W, 44), fill=WALNUT_DEEP)
    draw.line((0, 44, SHOP_W, 44), fill="#D8A35A", width=2)
    # Meadow upper zone (team row)
    draw.rectangle((0, 46, SHOP_W, 206), fill="#9BE068")
    draw.ellipse((-120, 40, SHOP_W + 120, 128), fill="#B9EB8D")
    for s in range(5):
        cx = 138 + s * 150
        draw.ellipse(box(cx, 166, 98, 22), fill="#77BE52", outline="#CCF0A2", width=2)
    # Warm wood shop shelf
    draw.rectangle((0, 206, SHOP_W, 382), fill="#D99B52")
    draw.rectangle((0, 206, SHOP_W, 214), fill="#754021")
    draw.rectangle((0, 214, SHOP_W, 219), fill="#FFD690")
    draw.rounded_rectangle((22, 226, 616, 370), 14, fill="#E9B26B", outline="#754021", width=3)
    draw.rounded_rectangle((632, 226, 858, 370), 14, fill="#E4A85F", outline="#754021", width=3)
    for s in range(5):
        cx = 84 + s * 116
        draw.rounded_rectangle(box(cx, 298, 102, 124), 11, fill="#F7DEB0", outline="#A86532", width=2)
    for s in range(2):
        cx = 692 + s * 106
        draw.rounded_rectangle(box(cx, 298, 94, 124), 11, fill="#F7DEB0", outline="#A86532", width=2)
    # Deep walnut bottom action bar
    draw.rectangle((0, 382, SHOP_W, SHOP_H), fill=WALNUT_DEEP)
    draw.line((0, 382, SHOP_W, 382), fill="#C98D49", width=2)
    # Action buttons (Direction B CTA hierarchy: Amber Reroll, Ice Freeze, Wood Sell, Emerald Battle!)
    btns = [
        (98, "刷新 · 1金", "#E59A28", "#3B1F0C"),
        (244, "冻结 / 解冻", "#3B8AC4", "#FFFDF8"),
        (390, "出售", "#8C5430", "#FFF5E0"),
        (760, "出战 !", EMERALD, "#FFFDF8"),
    ]
    for bx, txt, bg, fg in btns:
        bw = 166 if txt == "出战 !" else 128
        draw.rounded_rectangle(box(bx, 413, bw, 36), 11, fill="#221209")
        draw.rounded_rectangle(box(bx, 410, bw, 36), 11, fill=bg, outline="#FFF3D4" if bg == EMERALD else "#4A2713", width=2)
        label(draw, (bx, 410), txt, 15, fg, "bold", "mm")
    return img


def draw_shop_pose_unit(canvas, draw, cx, cy, layers, pose, data, stat_info=None, frozen=False, price=None):
    dx, dy = pose["dx"], -pose["dy"]
    sx, sy = pose["scaleX"], pose["scaleY"]
    rot_z, alpha, flash = pose["rotZ"], pose["alpha"], pose["flash"]

    # Glow / golden merge ring behind portrait
    if pose.get("glowAlpha", 0) > 0.02 and pose.get("glowColor"):
        gl = Image.new("RGBA", canvas.size)
        gd = ImageDraw.Draw(gl)
        r = 52 * max(sx, sy)
        gd.ellipse(box(cx + dx, cy + dy, r * 2, r * 2), fill=rgba(pose["glowColor"], pose["glowAlpha"] * 0.45))
        if pose.get("ringAlpha", 0) > 0.02 and pose.get("ringScale", 0) > 0:
            rr = 48 * pose["ringScale"]
            gd.ellipse(box(cx + dx, cy + dy, rr * 2, rr * 2), outline=rgba("#FFD24C", pose["ringAlpha"]), width=5)
            gd.ellipse(box(cx + dx, cy + dy, rr * 1.72, rr * 1.72), outline=rgba("#FFF8CE", pose["ringAlpha"] * 0.85), width=2)
            for i in range(6):
                ang = i * math.tau / 6 + pose["ringScale"]
                star(gd, cx + dx + math.cos(ang) * rr, cy + dy + math.sin(ang) * rr, 6, rgba("#FFE47A", pose["ringAlpha"]), tips=4)
        canvas.alpha_composite(gl)

    # Portrait
    place_art(canvas, layers, cx + dx, cy + dy, 74 * sx, 74 * sy, alpha=alpha, flash=flash, rot_z=rot_z)

    # Frozen crystal frame & non-overlapping vector snowflake badge (top-left, price top-right!)
    if frozen:
        fr = Image.new("RGBA", canvas.size)
        fd = ImageDraw.Draw(fr)
        fd.rounded_rectangle(box(cx, cy + 4, 98, 120), 10, fill=rgba("#7AD8FF", 0.24), outline="#4DBBFF", width=3)
        fd.ellipse(box(cx - 32, cy - 40, 22, 22), fill="#E4F8FF", outline="#2168A8", width=2)
        draw_snowflake(fd, cx - 32, cy - 40, 6.5, "#1D5E9A")
        canvas.alpha_composite(fr)

    if price is not None:
        draw.rounded_rectangle(box(cx + 28, cy - 41, 36, 20), 8, fill="#FFC746", outline="#6E3B10", width=2)
        label(draw, (cx + 28, cy - 41), f"{price}金", 11, "#49200D", "bold", "mm")

    if stat_info:
        # Graphic shield & heart badges
        ax, ay = cx - 20 + dx * 0.4, cy + 39 + dy * 0.3
        shield_poly(draw, ax, ay, 27, 21, "#FFC04A", "#6B3410", 2)
        label(draw, (ax, ay), stat_info["atk"], 12, "#49200D", "bold", "mm")
        hx, hy = cx + 20 + dx * 0.4, cy + 39 + dy * 0.3
        heart_shape(draw, hx, hy, 27, 21, "#D63354", "#6B1A2A")
        label(draw, (hx, hy - 1), stat_info["hp"], 12, "#FFF9F0", "bold", "mm")
        if stat_info.get("lv", 1) >= 1:
            for i in range(stat_info.get("lv", 1)):
                star(draw, cx - 8 + i * 11, cy - 44, 5.2, "#754021")
                star(draw, cx - 8 + i * 11, cy - 44, 3.6, GOLD)

    # Floating shop popup
    if pose.get("popupText") and pose.get("popupAlpha", 0) > 0.02:
        pl = Image.new("RGBA", canvas.size)
        pd = ImageDraw.Draw(pl)
        px, py = cx, cy - 44 - pose.get("popupY", 0)
        a, col = pose["popupAlpha"], pose.get("popupColor") or "#482D0B"
        tw = math.ceil(pd.textlength(pose["popupText"], font=font(16, "bold"))) + 22
        pd.rounded_rectangle(box(px, py + 2, tw, 28), 9, fill=rgba("#3A2112", a * 0.35))
        pd.rounded_rectangle(box(px, py, tw, 28), 9, fill=rgba("#FFF8E2", a * 0.96), outline=rgba(col, a), width=2)
        label(pd, (px, py), pose["popupText"], 16, rgba(col, a), "bold", "mm")
        canvas.alpha_composite(pl)


def render_shop_frame(sample, data):
    canvas = shop_stage_bg().copy()
    draw = ImageDraw.Draw(canvas)
    st = sample["state"]
    slots = sample["juice"].get("slots") or {}
    if isinstance(slots, list):
        slots = {}
    default_pose = {"dx": 0, "dy": 0, "scaleX": 1, "scaleY": 1, "rotZ": 0, "alpha": 1,
                    "flash": 0, "glowColor": None, "glowAlpha": 0, "ringScale": 0, "ringAlpha": 0,
                    "popupText": None, "popupColor": None, "popupY": 0, "popupAlpha": 0}

    # Top HUD capsules (with crisp vector heart & trophy — zero emoji tofu!)
    pill(draw, 18, 22, f"金币  {st['gold']} 金", "#FFC746", "#49200D", size=14, outline="#8A5216")
    pill(draw, 134, 22, "第 3 回合", "#4E2F1B", "#FFF4D9", size=14, outline="#A87444")
    draw.rounded_rectangle((236, 10, 392, 34), 11, fill="#4E2F1B", outline="#A87444", width=1)
    heart_shape(draw, 255, 22, 16, 14, "#E84863", "#701627")
    label(draw, (274, 22), "5", 14, "#FFE4A3", "bold", "mm")
    draw_trophy(draw, 314, 22, "#FFD14D", "#6B3A0E")
    label(draw, (352, 22), "2 / 10", 14, "#FFE4A3", "bold", "mm")
    pill(draw, SHOP_W - 18, 22, "商店经营 · 实时微动效", "#2F5E3F", "#E3F9D6", size=13, align="right", outline="#7CCB7C")

    # Team row
    for unit in st["team"]:
        cx = 138 + (unit["slot"] - 1) * 150
        p = slots.get(f"team:{unit['slot']}", default_pose)
        draw_shop_pose_unit(canvas, draw, cx, 134, data["portraits"][unit["id"]], p, data, stat_info=unit)

    # Pet shelf
    for pet in st["pets"]:
        cx = 84 + (pet["slot"] - 1) * 116
        p = slots.get(f"pet:{pet['slot']}", default_pose)
        draw_shop_pose_unit(canvas, draw, cx, 294, data["portraits"][pet["id"]], p, data,
                            stat_info={"atk": pet["atk"], "hp": pet["hp"], "lv": 0},
                            frozen=pet.get("frozen", False), price=pet["price"])

    # Food shelf
    for fd_item in st["foods"]:
        cx = 692 + (fd_item["slot"] - 1) * 106
        p = slots.get(f"food:{fd_item['slot']}", default_pose)
        draw_shop_pose_unit(canvas, draw, cx, 294, data["foods"][fd_item["id"]], p, data, price=fd_item["price"])

    return canvas.convert("RGB")


def save_gif(frames, path, fps):
    duration_ms = round(1000 / fps)
    # Pause slightly on last frame for clean visual loop cadence
    durations = [duration_ms] * len(frames)
    durations[-1] = duration_ms * 8
    pal_frames = [f.convert("P", palette=Image.Palette.ADAPTIVE, colors=256) for f in frames]
    pal_frames[0].save(
        path, format="GIF", save_all=True, append_images=pal_frames[1:],
        duration=durations, loop=0, optimize=True,
    )


def render_strip(title, subtitle, clip_frames, meta_rows, out_path):
    """Render an 8-frame 2x4 continuous timestamped contact sheet (1920px wide)."""
    W, M, GAP = 1920, 36, 20
    PW = (W - 2 * M - GAP) // 2
    img_w = PW - 20
    src_w, src_h = clip_frames[0].size
    img_h = round(img_w * src_h / src_w)
    PH = img_h + 94
    Y0 = 108
    H = Y0 + 4 * PH + 3 * GAP + 46

    sheet = Image.new("RGB", (W, H), "#F2E6CC")
    draw = ImageDraw.Draw(sheet)
    draw.rectangle((0, 0, W, 88), fill=WALNUT_DEEP)
    draw.rectangle((0, 88, W, 93), fill="#D9A358")
    label(draw, (M, 34), title, 34, "#FFF6DF", "bold")
    label(draw, (M, 67), subtitle, 15, "#E9D2A8")
    label(draw, (W - M, 46), "Gate 2 · 引擎实录连续帧证据", 20, GOLD, "bold", "rm")

    for i, (frame_img, meta) in enumerate(zip(clip_frames, meta_rows)):
        x = M + (i % 2) * (PW + GAP)
        y = Y0 + (i // 2) * (PH + GAP)
        draw.rounded_rectangle((x, y + 4, x + PW, y + PH + 4), 14, fill="#D5C19B")
        draw.rounded_rectangle((x, y, x + PW, y + PH), 14, fill="#FFFDF4", outline="#C6AA7D", width=2)
        draw.rounded_rectangle(box(x + 30, y + 24, 38, 26), 7, fill=WALNUT_DEEP)
        label(draw, (x + 30, y + 24), f"{i + 1:02d}", 17, GOLD, "mono", "mm")
        label(draw, (x + 58, y + 24), meta["phase"], 19, INK, "bold")
        pill(draw, x + PW - 14, y + 24, meta["time"], "#3A2112", "#FFE28A", size=13, align="right", style="mono")

        resized = frame_img.resize((img_w, img_h), Image.Resampling.LANCZOS)
        mask = Image.new("L", (img_w, img_h))
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, img_w - 1, img_h - 1), 9, fill=255)
        sheet.paste(resized, (x + 10, y + 44), mask)

        label(draw, (x + 16, y + 44 + img_h + 24), meta["telemetry"], 14, MUTED, "mono")
        if meta.get("audio"):
            pill(draw, x + PW - 14, y + 44 + img_h + 24, meta["audio"], "#DFECCD", "#255830", size=13, align="right", style="mono")

    label(draw, (M, H - 22), "真实 Lua 5.4 驱动 · engine.resolve → juice.compile → juice.sample / turtle_shop_juice · 100% 白名单音频", 14, WALNUT)
    sheet.save(out_path, format="PNG", optimize=True)


def battle_meta(sample, phase, t0, watch_uids=("1", "2", "3", "4", "5", "6", "7")):
    f = sample["frame"]
    sh = f["shake"]
    p_info = ""
    for uid in watch_uids:
        if uid in f["poses"]:
            p = f["poses"][uid]
            if p.get("knockback") or abs(p["dx"]) > 0.1 or abs(p["dy"]) > 0.1 or abs(p.get("rotZ", 0)) > 0.1 or p.get("hitstop"):
                tag = " [KB]" if p.get("knockback") else (" [HITSTOP]" if p.get("hitstop") else "")
                p_info = f"u{uid}: dx={p['dx']:+.0f} dy={p['dy']:+.0f} rot={p.get('rotZ', 0):+.0f}° a={p.get('alpha', 1):.2f}{tag}"
                break
    if not p_info and f["projectiles"]:
        pr = f["projectiles"][0]
        p_info = f"proj=({pr['x']:+.0f},{pr['y']:.0f}) rotZ={pr.get('rotZ', 0):+.1f}°"
    if not p_info:
        p_info = f"seq={f['cursorSeq']} ghosts={len(f['ghosts'])} popups={len(f['popups'])}"
    telem = f"{p_info}  |  shake=({sh['x']:+d},{sh['y']:+d})px"
    snd = sample.get("sound")
    audio = f"SFX {snd['soundKey']} ({snd['staticId']})" if snd else None
    return {"phase": phase, "time": f"t={sample['t']}ms (+{sample['t'] - t0}ms)", "telemetry": telem, "audio": audio}


def shop_meta(sample, phase, slot_key):
    j = sample["juice"]
    slots = j.get("slots") or {}
    if isinstance(slots, list):
        slots = {}
    p = slots.get(slot_key)
    if p:
        telem = f"{slot_key}: dy={p['dy']:+.1f} sc=({p['scaleX']:.2f},{p['scaleY']:.2f}) rotZ={p['rotZ']:+.1f}° ring={p.get('ringScale', 0):.2f}"
    else:
        telem = f"active_slots={len(slots)}"
    snd = j.get("lastSound")
    audio = f"SFX {snd['soundKey']} ({snd['staticId']})" if snd else None
    return {"phase": phase, "time": f"t={sample['t']}ms", "telemetry": telem, "audio": audio}


def save_mp4(gif_path, mp4_path):
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return
    subprocess.run(
        [
            ffmpeg, "-y", "-loglevel", "error", "-i", str(gif_path),
            "-movflags", "faststart", "-pix_fmt", "yuv420p",
            "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2", str(mp4_path),
        ],
        check=True,
    )


def main():
    parser = argparse.ArgumentParser(description="Render engine-driven Game Juice GIFs/MP4s and frame strips.")
    parser.add_argument("--out", type=Path, default=OUT_DIR, help="Output directory for GIFs, MP4s, and PNG strips.")
    parser.add_argument("--mp4", action="store_true", help="Also encode H.264 MP4 videos alongside GIFs using ffmpeg.")
    args = parser.parse_args()
    out_dir = args.out
    out_dir.mkdir(parents=True, exist_ok=True)

    lua_bin = str(ROOT.parent / ".tools/bin/lua5.4.exe")
    if not Path(lua_bin).exists():
        lua_bin = ATLAS["find_lua54"](ROOT, None)
    proc = subprocess.run([lua_bin, "-"], cwd=ROOT, input=LUA_DRIVER, encoding="utf-8", capture_output=True, check=False)
    if proc.returncode:
        raise RuntimeError(proc.stderr.strip())
    data = json.loads(proc.stdout)

    def emit_anim(frames, stem, fps):
        gif_path = out_dir / f"{stem}.gif"
        save_gif(frames, gif_path, fps)
        if args.mp4:
            save_mp4(gif_path, out_dir / f"{stem}.mp4")

    # Clip 1: Melee Clash (Non-lethal recoil bounce)
    c1 = data["clip1"]
    gif1 = [render_battle_frame(c1["samples"][str(t)], data) for t in c1["gifTimes"]]
    emit_anim(gif1, "clip-01-melee-clash", 30)
    phases1 = ["蓄力起手", "蓄力压身前倾", "冲锋加速拉伸", "Hitstop 顿帧定格 (0ms)", "Hitstop 末帧+重击震屏", "弹性过冲回弹", "回摆归位+飘字", "双侧结算落地"]
    s1_imgs = [render_battle_frame(c1["samples"][str(t)], data) for t in c1["stripTimes"]]
    s1_meta = [battle_meta(c1["samples"][str(t)], ph, 300) for t, ph in zip(c1["stripTimes"], phases1)]
    render_strip("Clip 01 · 近战重击交锋（非致死弹性回弹 · 蓄力 → 冲锋 → Hitstop → 震屏 → 归位）",
                 "野牛(12/22) vs 河马(10/20) · 真实引擎 30fps · rotZ 倾角 + 挤压拉伸 + 双层爆裂 + 加权震屏 + heavy_impact(51049)",
                 s1_imgs, s1_meta, out_dir / "strip-01-melee-clash.png")

    # Clip 2: Snipe & Perk
    c2 = data["clip2"]
    gif2 = [render_battle_frame(c2["samples"][str(t)], data) for t in c2["gifTimes"]]
    emit_anim(gif2, "clip-02-snipe-and-perk", 25)
    phases2 = ["开场狙击升弧", "弹道过顶切线", "俯冲命中鹿", "二发狙击龟西瓜甲", "西瓜甲护盾格挡脉冲", "近战撞击+大蒜格挡", "辣椒溅射后排龟", "双轨飘字清晰分轨"]
    s2_imgs = [render_battle_frame(c2["samples"][str(t)], data) for t in c2["stripTimes"]]
    s2_meta = [battle_meta(c2["samples"][str(t)], ph, 460) for t, ph in zip(c2["stripTimes"], phases2)]
    render_strip("Clip 02 · 远程抛物线狙击 & 护盾格挡 & 辣椒溅射",
                 "蚊子开场抛物线狙击(切线 rotZ + 彗尾) + 龟西瓜甲脉冲格挡 + 猪辣椒后排溅射 · snipe(40203) / guard(51044) / shield_break(40201)",
                 s2_imgs, s2_meta, out_dir / "strip-02-snipe-and-perk.png")

    # Clip 3: Deer Lethal Knockback Off-Screen -> Bus Same-Slot Summon -> Turkey Buff
    c3 = data["clip3"]
    gif3 = [render_battle_frame(c3["samples"][str(t)], data) for t in c3["gifTimes"]]
    emit_anim(gif3, "clip-03-summon-and-faint", 25)
    phases3 = ["致死撞击 Hitstop", "鹿击飞离位(向左抛物线)", "鹿翻滚飞越己方阵线", "鹿全包络飞出左边界", "鹿完整离场(獾已回弹)", "公交车同格独立召唤", "公交车落地零继承", "火鸡光环增益弹跳"]
    s3_imgs = [render_battle_frame(c3["samples"][str(t)], data) for t in c3["stripTimes"]]
    s3_meta = [battle_meta(c3["samples"][str(t)], ph, 1770, watch_uids=("1", "6", "4")) for t, ph in zip(c3["stripTimes"], phases3)]
    render_strip("Clip 03 · 致死击飞出屏（鹿向左翻滚飞出）→ 同格独立召唤公交车 → 火鸡增益",
                 "comfortable 节奏 · 鹿从撞击点连续向左抛物线翻滚出屏(alpha=1) · 獾非致死回弹归位 · 公交车新 UID 零继承",
                 s3_imgs, s3_meta, out_dir / "strip-03-summon-and-faint.png")

    # Clip 4: Shop Juice
    c4 = data["clip4"]
    gif4 = [render_shop_frame(c4["samples"][str(t)], data) for t in c4["gifTimes"]]
    emit_anim(gif4, "clip-04-shop-juice", 25)
    phases4 = [
        ("购买落地压扁 (-3金)", "team:1"), ("购买弹起拉伸", "team:1"),
        ("喂食苹果 · 第一次咀嚼", "team:1"), ("喂食苹果 · 二次咀嚼", "team:1"),
        ("合并升星 · 金光爆发", "team:1"), ("合并升星 · 光环扩散", "team:1"),
        ("冻结鹿 · 冰晶闪耀", "pet:2"), ("刷新货架 · 35ms 错峰弹入", "pet:3"),
    ]
    s4_imgs = [render_shop_frame(c4["samples"][str(t)], data) for t in c4["stripTimes"]]
    s4_meta = [shop_meta(c4["samples"][str(t)], ph, sk) for t, (ph, sk) in zip(c4["stripTimes"], phases4)]
    render_strip("Clip 04 · 商店经营微动效（购买落入 / 喂食咀嚼 / 升星金环 / 冻结冰晶 / 错峰刷新）",
                 "真实 turtle_shop_controller + turtle_shop_juice 驱动 · Direction B 暖木货架舞台 · 全量白名单音频映射",
                 s4_imgs, s4_meta, out_dir / "strip-04-shop-juice.png")

    # Clip 5: Mutual Lethal Knockback Off-Screen (Player Left + Enemy Right)
    c5 = data["clip5"]
    gif5 = [render_battle_frame(c5["samples"][str(t)], data) for t in c5["gifTimes"]]
    emit_anim(gif5, "clip-05-mutual-knockback", 30)
    phases5 = ["双方蓄力冲锋", "致死撞击 Hitstop", "双向同时起飞(左/右)", "抛物线上升翻滚", "全清晰度横越场地", "同时逼近左右边界", "完整飞出可见边界", "双侧干净退场补位"]
    s5_imgs = [render_battle_frame(c5["samples"][str(t)], data) for t in c5["stripTimes"]]
    s5_meta = [battle_meta(c5["samples"][str(t)], ph, 790, watch_uids=("1", "3", "2", "4")) for t, ph in zip(c5["stripTimes"], phases5)]
    render_strip("Clip 05 · 双向致死同归于尽（己方蚂蚁向左 + 敌方猪向右连续击飞出屏）",
                 "comfortable 节奏 30fps · 撞击顿帧后立即双向起飞 · 零消失重现 · 出屏前 alpha=1 保持主体清晰",
                 s5_imgs, s5_meta, out_dir / "strip-05-mutual-knockback.png")

    # Clip 6: Simultaneous 4-Unit Hedgehog AoE Multi-Death
    c6 = data["clip6"]
    gif6 = [render_battle_frame(c6["samples"][str(t)], data) for t in c6["gifTimes"]]
    emit_anim(gif6, "clip-06-aoe-multi-death", 30)
    phases6 = ["刺猬 AoE 结算前", "4 单位同步起飞!", "左2右2抛物线上升", "四体同屏翻滚无闪烁", "后排先行接近边界", "全员高速穿越边缘", "四单位全包络离场", "全部干净回收零残留"]
    s6_imgs = [render_battle_frame(c6["samples"][str(t)], data) for t in c6["stripTimes"]]
    s6_meta = [battle_meta(c6["samples"][str(t)], ph, 3200, watch_uids=("2", "3", "5", "6")) for t, ph in zip(c6["stripTimes"], phases6)]
    render_strip("Clip 06 · 刺猬 AoE 四单位同时阵亡击飞（左2右2并发离场 · 零驱逐 · 零闪烁）",
                 "comfortable 节奏 30fps · 蚂蚁/鸭向左飞出 + 猪/海狸向右飞出 · 独立显示生命周期 + 确定性槽位排序",
                 s6_imgs, s6_meta, out_dir / "strip-06-aoe-multi-death.png")

    for name in sorted(p.name for p in out_dir.iterdir()):
        p = out_dir / name
        if p.suffix.lower() in (".png", ".gif"):
            with Image.open(p) as im:
                n_frames = getattr(im, "n_frames", 1)
                print(f"OK {name:<34} {im.format:<4} {im.size[0]}x{im.size[1]}  frames={n_frames:<3}  {p.stat().st_size:>9,} B")
        else:
            print(f"OK {name:<34} {p.suffix.lstrip('.').upper():<4} {'':<11} {'':<10} {p.stat().st_size:>9,} B")


if __name__ == "__main__":
    main()
