"""Render eight 1x battle storyboards from the Turtle engine and juice.lua."""

import argparse
from functools import lru_cache
import json
import math
from pathlib import Path
import random
import runpy
import subprocess

from PIL import Image, ImageColor, ImageDraw, ImageFont, ImageOps


ROOT = Path(__file__).resolve().parents[1]
ATLAS = runpy.run_path(str(ROOT / "scripts/render-turtle-atlas.py"))
WIDTH, MARGIN, GAP = 1920, 44, 24
PANEL_W, PANEL_H = (WIDTH - 2 * MARGIN - GAP) // 2, 366
STAGE_W, STAGE_H = PANEL_W - 18, 246
WORLD_SCALE, ORIGIN_Y, PORTRAIT = 0.86, 179, 66
INK, MUTED, PAPER = "#33221A", "#634737", "#FFF5DA"
PINE, GOLD = "#203F34", "#FFC754"
SIDES = {"player": ("#BDE9A1", "#285B32"), "enemy": ("#FFD29C", "#823D21")}

LUA = r"""
assert(_VERSION == 'Lua 5.4', 'this renderer requires Lua 5.4')
package.path = 'src/?.lua;' .. package.path
local engine = require('autopets.turtle.engine')
local catalog = require('autopets.turtle.catalog')
local art = require('autopets.art_turtle')
local juice = require('autopets.juice')

local seed = 42
local player = {
    {id='deer', level=2, attack=4, health=5, perk='garlic'},
    {id='elephant', level=2, attack=6, health=15},
    {id='blowfish', level=2, attack=4, health=11, perk='melon'},
    {id='rooster', level=2, attack=8, health=5},
    {id='turkey', level=2, attack=4, health=8},
}
local enemy = {
    {id='mosquito', level=2, attack=6, health=7, perk='melon'},
    {id='badger', level=2, attack=7, health=9},
    {id='hedgehog', level=2, attack=5, health=6},
    {id='scorpion', level=1, attack=1, health=4},
    {id='tiger', level=2, attack=5, health=8},
}
local battle = engine.resolve(player, enemy, seed, catalog)
local plan = juice.compile(battle.events)
assert(battle.status == 'resolved')

local function find(rows, matches)
    for _, row in ipairs(rows) do
        if matches(row) then return row end
    end
    error('required storyboard beat is missing')
end
local function commit(kind, id, strike)
    return find(plan.commits, function(c)
        local e = c.event
        return e.type == kind and (not id or e.id == id) and (not strike or e.strike == strike)
    end)
end
local shot = commit('snipe', 'mosquito', 0)
local shot_beat = find(plan.beats, function(b) return b.startMs == shot.atMs end)
local shot_cue = find(shot_beat.cues, function(c) return c.kind == 'snipe' end)
local charge = commit('attack', nil, 1)
local guard = commit('damage', 'deer', 1)
local impact = find(plan.sounds, function(s) return s.soundKey == 'impact' and s.seq == charge.seq end)
local group = commit('skill', 'hedgehog')
local faint = commit('faint', 'rooster')
local bus = commit('summon', 'bus')
local second_chick = find(plan.commits, function(c)
    return c.event.type == 'summon' and c.event.id == 'chick' and c.event.slot == 4
end)
local result = commit('result')
assert(guard.atMs == impact.atMs and guard.event.absorbed > 0)

local moments = {
    {key='opening', t=0},
    {key='snipe', t=shot.atMs+84, cue=shot_cue},
    {key='charge', t=charge.atMs+72},
    {key='impact', t=impact.atMs+18},
    {key='guard', t=guard.atMs+66},
    {key='group', t=group.atMs+56},
    {key='summon', t=second_chick.atMs+75},
    {key='result', t=result.atMs+65},
}
local cutaways = {
    {key='bus', t=bus.atMs+54},
    {key='faint', t=faint.atMs+78},
}

-- Use the real 1x arbitration, including simultaneous priority and occupancy.
local ordered = {table.unpack(moments)}
for _, moment in ipairs(cutaways) do ordered[#ordered+1] = moment end
table.sort(ordered, function(a, b) return a.t < b.t end)
local replay, clock, previous, played_at = juice.player(plan), 0, nil, 0
replay.update(0)
for _, moment in ipairs(ordered) do
    while clock < moment.t do
        replay.update(.001)
        clock = clock+1
        local sound = replay.active_sound()
        if sound ~= previous then previous, played_at = sound, clock end
    end
    local sound = replay.active_sound()
    if sound and clock-played_at < juice.SOUND_HOOKS[sound.soundKey].occupancyMs then
        moment.sound = sound
    end
    local frame = juice.sample(plan, moment.t)
    -- Preserve UID keys even if Lua's integer map happens to be contiguous.
    for _, key in ipairs({'poses', 'ghosts'}) do
        local indexed = {}
        for uid, value in pairs(frame[key]) do indexed[tostring(uid)] = value end
        frame[key] = indexed
    end
    moment.frame = frame
end

local group_hits = {}
for _, c in ipairs(plan.commits) do
    local e = c.event
    if e.seq > group.seq and e.type == 'damage' and e.source_uid == group.event.uid then
        group_hits[#group_hits+1] = {atMs=c.atMs, event=e}
    end
end
assert(#moments[1].frame.board.player == 5 and #moments[1].frame.board.enemy == 5)
assert(#moments[2].frame.projectiles > 0)
assert(moments[3].frame.poses['1'].dx < 0 and moments[3].frame.poses['6'].dx > 0)
assert(moments[4].frame.poses['1'].flashAlpha == 1 and #moments[4].frame.impacts > 0
    and moments[4].frame.shake.x ~= 0)
assert(moments[5].frame.poses['1'].shieldScale > 1 and #moments[5].frame.popups == 2
    and moments[5].frame.popups[1].lane ~= moments[5].frame.popups[2].lane)
assert(#group_hits > 1 and #moments[6].frame.glows > 0)
assert(#cutaways[1].frame.dusts > 0 and next(cutaways[2].frame.ghosts))
assert(#moments[7].frame.dusts > 0 and moments[8].frame.result.outcome == battle.outcome)

local names, portraits, perks = {}, {}, {}
for _, event in ipairs(battle.events) do
    for _, side in pairs(event.board or {}) do
        for _, unit in ipairs(side) do
            local id = unit.id
            local def = catalog.pet_by_id[id] or catalog.token_by_id[id]
            names[id] = def.name
            portraits[id] = assert(art.get(id), id)
            assert(#portraits[id] >= 10 and #portraits[id] <= 16)
            if unit.perk then perks[unit.perk] = assert(art.get(unit.perk, 'perk')) end
        end
    end
end

local escapes = {['"']='\\"', ['\\']='\\\\', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t'}
local function json(value)
    local kind = type(value)
    if kind == 'string' then
        return '"' .. value:gsub('[%z\1-\31\\"]', function(c)
            return escapes[c] or ('\\u%04x'):format(c:byte())
        end) .. '"'
    end
    if kind == 'number' or kind == 'boolean' then return tostring(value) end
    assert(kind == 'table', kind)
    local parts, count = {}, 0
    for _ in pairs(value) do count = count+1 end
    if count == #value then
        for _, item in ipairs(value) do parts[#parts+1] = json(item) end
        return '[' .. table.concat(parts, ',') .. ']'
    end
    for key, item in pairs(value) do parts[#parts+1] = json(tostring(key)) .. ':' .. json(item) end
    table.sort(parts)
    return '{' .. table.concat(parts, ',') .. '}'
end
io.write(json({moments=moments, cutaways=cutaways, events=battle.events, strikes=battle.strikes,
    seed=seed, endMs=plan.endMs, portraits=portraits, perks=perks, names=names, groupHits=group_hits}))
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


def rgba(color, alpha=1):
    return (*ImageColor.getrgb(color), round(255 * max(0, min(1, alpha))))


def box(x, y, w, h):
    return x - w / 2, y - h / 2, x + w / 2, y + h / 2


def point(x, y):
    return STAGE_W / 2 + x * WORLD_SCALE, ORIGIN_Y - y * WORLD_SCALE


def slot_x(side, slot):
    return (50 + 100 * (slot - 1)) * (-1 if side == "player" else 1)


def pill(draw, x, y, value, bg, fg, size=13, align="left", style="bold"):
    w = math.ceil(draw.textlength(value, font=font(size, style))) + 20
    left = x - w if align == "right" else x
    draw.rounded_rectangle((left, y - 11, left + w, y + 11), 10, fill=bg)
    label(draw, (left + w / 2, y), value, size, fg, style, "mm")


def star(draw, x, y, radius, color, inner=0.46, tips=5):
    points = []
    for index in range(2 * tips):
        angle = -math.pi / 2 + index * math.pi / tips
        r = radius if index % 2 == 0 else radius * inner
        points.append((x + r * math.cos(angle), y + r * math.sin(angle)))
    draw.polygon(points, fill=color)


def shield(draw, x, y, w, h, fill, outline=None, width=1):
    points = [(x-w/2, y-h*.47), (x+w/2, y-h*.47), (x+w/2, y+h*.12),
              (x+w*.32, y+h*.32), (x, y+h*.51), (x-w*.32, y+h*.32), (x-w/2, y+h*.12)]
    draw.polygon(points, fill=fill)
    if outline:
        draw.line(points + points[:1], fill=outline, width=width, joint="curve")


def heart(draw, x, y, color):
    draw.ellipse(box(x-2.7, y-2, 6, 6), fill=color)
    draw.ellipse(box(x+2.7, y-2, 6, 6), fill=color)
    draw.polygon([(x-5.5, y-1.5), (x+5.5, y-1.5), (x, y+5)], fill=color)


def sword(draw, x, y):
    color = "#914010"
    draw.polygon([(x-4, y+2), (x+2, y-5), (x+5, y-6), (x+5, y-2),
                  (x-1, y+4)], fill=color)
    draw.line((x-5, y, x, y+5), fill=color, width=2)
    draw.line((x-2, y+2, x-6, y+6), fill=color, width=2)


@lru_cache(maxsize=1)
def meadow():
    image = Image.new("RGBA", (STAGE_W, STAGE_H), "#8ADCF7")
    draw = ImageDraw.Draw(image)
    top, horizon = ImageColor.getrgb("#8ADCF7"), ImageColor.getrgb("#DDF6FF")
    for y in range(106):
        u = y / 105
        color = tuple(round(a + (b-a)*u) for a, b in zip(top, horizon))
        draw.line((0, y, STAGE_W, y), fill=color)
    light = Image.new("RGBA", image.size)
    sun = ImageDraw.Draw(light)
    sun.ellipse(box(STAGE_W - 144, 55, 132, 132), fill=rgba("#FFD66B", .20))
    sun.ellipse(box(STAGE_W - 144, 55, 99, 99), fill=rgba("#FFD66B", .35))
    sun.ellipse(box(STAGE_W - 144, 55, 62, 62), fill="#FFF1A5")
    for x, y, size in [(122, 48, 1.0), (605, 37, .68)]:
        for dx, dy, w, h in [(-31, 2, 48, 14), (-11, -5, 44, 25), (16, -2, 45, 20), (41, 4, 39, 12)]:
            sun.ellipse(box(x+dx*size, y+dy*size, w*size, h*size), fill=rgba("#FFF9E8", .85))
    image.alpha_composite(light)
    draw.ellipse((-200, 72, STAGE_W*.79, 220), fill="#B3E695")
    draw.ellipse((STAGE_W*.23, 87, STAGE_W+241, 235), fill="#8DD566")
    draw.ellipse((-176, 113, STAGE_W+166, 320), fill="#A9E36C")
    draw.rectangle((0, STAGE_H-10, STAGE_W, STAGE_H), fill="#56B64F")
    draw.line((0, STAGE_H-11, STAGE_W, STAGE_H-11), fill="#D7F5A9", width=2)
    rng = random.Random(280)
    for _ in range(83):
        x, y = rng.randrange(STAGE_W), rng.randrange(115, STAGE_H-12)
        length = rng.randrange(2, 7)
        color = rng.choice(("#D7F5A9", "#C0ED8C", "#92D669"))
        draw.line((x-2, y-length//2, x, y, x+3, y-length), fill=color, width=1)
    for side, (bg, _) in SIDES.items():
        x = point(slot_x(side, 3), 0)[0]
        draw.rounded_rectangle(box(x, 159, 418, 80), 37, fill=bg,
                               outline="#D7F5A9" if side == "player" else "#FFE5BD", width=2)
        for slot in range(1, 6):
            sx = point(slot_x(side, slot), 0)[0]
            shade = "#A1D780" if side == "player" else "#F1B97E"
            draw.ellipse(box(sx, 165, 61, 12), outline=shade, width=1)
    x, _ = point(0, 44)
    draw.line((x, 106, x, 219), fill="#F0F7AB", width=2)
    draw.ellipse(box(x, 158, 28, 52), outline="#FFF1A5", width=2)
    return image


@lru_cache(maxsize=80)
def portrait(layers, mirrored):
    image = ATLAS["render_portrait"](layers, 132)
    return ImageOps.mirror(image) if mirrored else image


def place_art(canvas, layers, x, y, w, h, mirrored=False, alpha=1, flash=0):
    img = portrait(tuple(map(tuple, layers)), mirrored).resize(
        (max(1, round(w)), max(1, round(h))), Image.Resampling.LANCZOS
    )
    mask = img.getchannel("A")
    if flash:
        img = Image.blend(img, Image.new("RGBA", img.size, "#FFFDF5"), flash)
    img.putalpha(mask.point(lambda value: round(value * alpha)) if alpha < 1 else mask)
    canvas.alpha_composite(img, (round(x - img.width / 2), round(y - img.height / 2)))


def units(frame):
    for ghost in (frame["ghosts"] or {}).values():
        yield ghost["unit"], ghost["x"], True
    for side, team in frame["board"].items():
        for slot, unit in enumerate(team, 1):
            yield unit, slot_x(side, slot), False


def draw_units(canvas, frame, data, entries):
    # Draw back slots first so a front-slot summon stays visible during shifts.
    entries = sorted(entries, key=lambda entry: (not entry[2], -abs(entry[1])))
    # These layers sit behind portraits, so the sampled alpha blends into the lawn.
    back = Image.new("RGBA", canvas.size)
    fx = ImageDraw.Draw(back)
    for unit, world_x, _ in entries:
        p = frame["poses"][str(unit["uid"])]
        sx, sy = point(world_x+p["dx"], 16)
        fx.ellipse(box(sx, sy, 60*p["scaleX"], 11), fill=rgba("#395830", .34*p["alpha"]))
        if trail := p.get("trail"):
            tx, ty = point(trail["x"], trail["y"])
            fx.ellipse(box(tx, ty, trail["w"], trail["h"]), fill=rgba(trail["color"], trail["alpha"]))
    for glow in frame["glows"]:
        x, y = point(glow["x"], glow["y"])
        size, alpha = PORTRAIT*glow["scale"], glow["alpha"]
        fx.ellipse(box(x, y, size, size), fill=rgba(glow["color"], alpha*.66),
                   outline=rgba("#FFF9D1", alpha), width=3)
        fx.ellipse(box(x, y, size+12, size+12), outline=rgba("#B97024", alpha*.72), width=2)
        for i in range(8):
            angle = i * math.tau / 8 + .2
            star(fx, x + math.cos(angle)*size*.6, y + math.sin(angle)*size*.6,
                 4.5, rgba("#FFF4B9", alpha), tips=4)
    canvas.alpha_composite(back)

    for unit, world_x, _ in entries:
        p = frame["poses"][str(unit["uid"])]
        x, y = point(world_x+p["dx"], 44+p["dy"])
        place_art(canvas, data["portraits"][unit["id"]], x, y, PORTRAIT*p["scaleX"], PORTRAIT*p["scaleY"],
                  mirrored=unit["side"] == "enemy", alpha=p["alpha"], flash=p["flashAlpha"])
        if "shieldScale" in p:
            glass = Image.new("RGBA", canvas.size)
            s = p["shieldScale"]
            shield(ImageDraw.Draw(glass), x, y+1, 63*s, 61*s,
                   rgba(p["shieldColor"], .25), rgba("#235C9F", .84), 3)
            shield(ImageDraw.Draw(glass), x, y+1, 55*s, 53*s, None, rgba("#E5FBFF", .94), 2)
            canvas.alpha_composite(glass)

def draw_stats(canvas, draw, unit, data, x, y, shielded):
    label(draw, (x-7, y-7), data["names"][unit["id"]], 13, INK, "bold", "mm",
          stroke_width=2, stroke_fill=SIDES[unit["side"]][0])
    for i in range(unit["level"]):
        star(draw, x+13+8*i, y-7, 4.3, "#914010")
        star(draw, x+13+8*i, y-7, 3, GOLD)
    for offset, stat, bg, fg, icon in [(-19, "attack", "#FFC04A", "#49200D", sword),
                                       (19, "health", "#BE3151", "#FFF8EF", heart)]:
        bx, by = x+offset, y+13
        shield(draw, bx, by+1, 35, 24, "#493123")
        shield(draw, bx, by, 33, 21, bg)
        if icon is sword:
            sword(draw, bx-7, by)
        else:
            heart(draw, bx-7, by+1, fg)
        label(draw, (bx+6, by), unit[stat], 13, fg, "bold", "mm")
    draw.rounded_rectangle(box(x, y+29, 55, 4), 2, fill="#4B2733")
    draw.line((x-26, y+29, x-26+52*unit["health"]/unit["max_health"], y+29), fill="#E74B67", width=2)
    if shielded:
        draw.rounded_rectangle(box(x, y+29, 59, 8), 3, outline="#235C9F", width=2)
    if perk := unit.get("perk"):
        shield(draw, x, y+46, 22, 21, GOLD, "#754021")
        shield(draw, x, y+46, 17, 16, "#235C9F")
        place_art(canvas, data["perks"][perk], x, y+45, 17, 17)


def draw_effects(canvas, moment):
    frame = moment["frame"]
    fx = Image.new("RGBA", canvas.size)
    draw = ImageDraw.Draw(fx)
    for shot in frame["projectiles"]:
        x, y = point(shot["x"], shot["y"])
        tx, ty = point(shot["trail"]["x"], shot["trail"]["y"])
        if cue := moment.get("cue"):
            # Trace the parabola through its real endpoints and sampled center.
            start, end = cue["x"], cue["targetX"]
            progress = (shot["x"]-start)/(end-start)
            amplitude = (shot["y"]-44)/(progress*(1-progress))
            for i in range(1, 38):
                u = i / 38
                px, py = point(start+u*(end-start), 44+amplitude*u*(1-u))
                draw.ellipse(box(px, py, 4, 4), fill=rgba("#C36922", .65 if u < progress else .32))
            px, py = point(end, 44)
            draw.arc(box(px, py, 69, 69), 194, 340, fill="#AD5E26", width=3)
        draw.line((tx, ty, x, y), fill=rgba("#FFAA48", .74), width=7)
        draw.line((tx, ty, x, y), fill="#FFF3B3", width=3)
        draw.ellipse(box(x, y, shot["w"]+9, shot["h"]+9), fill=rgba(shot["color"], .4))
        draw.ellipse(box(x, y, shot["w"]+2, shot["h"]+2), fill=shot["color"], outline="#99431F", width=2)
        draw.ellipse(box(x-1, y-1, 6, 6), fill="#FFFDF5")
    for impact in frame["impacts"]:
        x, y = point(impact["x"], impact["y"])
        outer = impact["layers"][0]
        strength = outer["alpha"] / .75
        radius = outer["w"] + 3
        star(draw, x, y, radius, rgba("#9D4F1D", strength*.8), inner=.40, tips=9)
        star(draw, x, y, radius-4, rgba(outer["color"], strength), inner=.42, tips=9)
        for layer in impact["layers"]:
            draw.ellipse(box(x, y, layer["w"], layer["h"]), fill=rgba(layer["color"], layer["alpha"]))
        for angle in (-2.7, -1.92, -.98, -.25, .68, 2.12):
            dx, dy = math.cos(angle), math.sin(angle)
            draw.line((x+dx*(radius+4), y+dy*(radius+4), x+dx*(radius+14), y+dy*(radius+14)),
                      fill=rgba("#A24B20", strength*.85), width=3)
    for dust in frame["dusts"]:
        x, y = point(dust["x"], dust["y"])
        w, h, alpha = dust["w"], dust["h"], dust["alpha"]
        draw.ellipse(box(x, y+2, w+4, h+4), fill=rgba("#B77842", alpha*.48))
        draw.ellipse(box(x, y, w, h), fill=rgba(dust["color"], alpha))
        draw.ellipse(box(x-2, y-2, w*.56, h*.55), fill=rgba("#FFF9E8", alpha*.85))
        draw.ellipse(box(x-6, y+7, 4, 3), fill=rgba("#F5D8A3", alpha))
    canvas.alpha_composite(fx)


def draw_popups(canvas, frame):
    for popup in frame["popups"]:
        layer = Image.new("RGBA", canvas.size)
        draw = ImageDraw.Draw(layer)
        x, y = point(popup["x"], popup["y"])
        w, h = popup["w"]*.83*popup["scale"], popup["h"]*.82*popup["scale"]
        x = max(w/2+8, min(STAGE_W-w/2-8, x))
        color, alpha = popup["color"], popup["alpha"]
        draw.rounded_rectangle(box(x, y+2, w, h), 9, fill=rgba("#754021", alpha*.35))
        draw.rounded_rectangle(box(x, y, w, h), 9, fill=rgba(popup["plateColor"], alpha*popup["plateAlpha"]),
                               outline=rgba(color, alpha), width=2)
        content = popup["text"]
        if popup["label"] == "shield":
            shield(draw, x-13, y, 13, 15, rgba("#BCEBFF", alpha), rgba(color, alpha), 2)
            content = str(popup["value"])
        label(draw, (x+7 if popup["label"] == "shield" else x, y), content,
              popup["fontSize"], rgba(color, alpha), "bold", "mm")
        canvas.alpha_composite(layer)


def charge_marks(draw, frame):
    for side in SIDES:
        unit = frame["board"][side][0]
        dx = frame["poses"][str(unit["uid"])]["dx"]
        x, y = point(slot_x(side, 1)+dx, 44)
        direction = 1 if dx > 0 else -1
        for i in range(2):
            start = x+direction*(30+8*i)
            draw.line((start, y-6, start+direction*5, y, start, y+6),
                      fill=SIDES[side][1], width=2, joint="curve")


def group_note(canvas, moment, data):
    draw = ImageDraw.Draw(canvas)
    x, y = point(moment["frame"]["glows"][0]["x"], 44)
    draw.line((x, 94, x, y-49), fill="#825021", width=2)
    draw.rounded_rectangle((214, 35, 681, 94), 13, fill="#FFF5DA", outline="#D9A652", width=2)
    place_art(canvas, data["portraits"]["hedgehog"], 246, 64, 49, 49, mirrored=True)
    label(draw, (276, 55), "刺猬 · 阵亡技", 17, "#683416", "bold")
    label(draw, (276, 77), "后续群伤结算", 13, MUTED)
    for i, hit in enumerate(data["groupHits"]):
        event = hit["event"]
        tx = 412 + i*47
        color = SIDES[event["side"]][0]
        draw.ellipse(box(tx, 66, 36, 36), fill=color, outline=SIDES[event["side"]][1], width=1)
        place_art(canvas, data["portraits"][event["id"]], tx, 66, 34, 34, mirrored=event["side"] == "enemy")


def event_code(moment):
    frame = moment["frame"]
    return f"t {moment['t']:04d} ms  /  seq {frame['cursorSeq']:02d}  /  strike {frame['event']['strike']:02d}"


def draw_cutaways(canvas, data):
    draw = ImageDraw.Draw(canvas)
    for i, (moment, title) in enumerate(zip(data["cutaways"], ("Bus · 尘团入场", "公鸡 · 阵亡淡出"))):
        # Isolate each sampled actor so the adjacent slot's shift cannot occlude it.
        frame = moment["frame"]
        event = frame["event"]
        entry = next(entry for entry in units(frame) if entry[0]["uid"] == event["uid"])
        original = meadow().copy()
        draw_units(original, frame, data, [entry])
        draw_effects(original, moment)
        x, y = point(entry[1], 42)
        crop = original.crop(tuple(round(v) for v in box(x, y, 78, 70)))
        crop = crop.resize((58, 52), Image.Resampling.LANCZOS)
        mask = Image.new("L", crop.size)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, crop.width-1, crop.height-1), 7, fill=255)
        left, top = 502 + 183*i, 47
        draw.rounded_rectangle((left, top, left+176, top+64), 12, fill=PAPER, outline="#C79856", width=2)
        canvas.paste(crop, (left+6, top+6), mask)
        label(draw, (left+70, top+22), title, 14, INK, "bold")
        label(draw, (left+70, top+43), f"{moment['t']} ms / #{event['seq']}", 12, MUTED, "mono")


def result_card(canvas, frame):
    shade = Image.new("RGBA", canvas.size, rgba("#203F34", .18))
    canvas.alpha_composite(shade)
    draw = ImageDraw.Draw(canvas)
    result = frame["result"]
    x, y = STAGE_W/2, 64-result["dy"]
    w, h = 290*result["scale"], 86*result["scale"]
    draw.rounded_rectangle(box(x, y+6, w, h), 17, fill="#754021")
    draw.rounded_rectangle(box(x, y, w, h), 17, fill="#FFF5DA", outline="#A45F29", width=3)
    draw.rounded_rectangle(box(x, y, w-13, h-12), 12, outline="#EBC171", width=1)
    if result["outcome"] == "win":
        star(draw, x-90, y-2, 18, "#A45F29")
        star(draw, x-90, y-2, 14, GOLD)
        star(draw, x+90, y-2, 18, "#A45F29")
        star(draw, x+90, y-2, 14, GOLD)
    label(draw, (x, y-10), result["text"], 36, result["color"], "bold", "mm")
    left, right = (len(frame["board"][side]) for side in SIDES)
    label(draw, (x, y+24), f"幸存阵容   {left}  :  {right}", 14, MUTED, "bold", "mm")


def render_stage(moment, data):
    frame = moment["frame"]
    world = meadow().copy()
    entries = list(units(frame))
    draw_units(world, frame, data, entries)
    draw_effects(world, moment)
    canvas = meadow().copy()
    canvas.alpha_composite(world, (frame["shake"]["x"], -frame["shake"]["y"]))
    draw = ImageDraw.Draw(canvas)
    for unit, world_x, ghost in entries:
        if not ghost:
            draw_stats(canvas, draw, unit, data, *point(world_x, 0),
                       shielded="shieldScale" in frame["poses"][str(unit["uid"])])
    for side, x, name, align in [("player", 16, "己方  ›", "left"),
                                  ("enemy", STAGE_W-16, "‹  敌方", "right")]:
        bg, fg = SIDES[side]
        pill(draw, x, 20, f"{name}  {len(frame['board'][side])}", fg, bg, align=align)
    if frame["frontAlpha"] > 0:
        for side, (bg, fg) in SIDES.items():
            x, _ = point(slot_x(side, 1), 0)
            draw.rounded_rectangle(box(x, 98, 48, 22), 9, fill=bg, outline=fg, width=1)
            label(draw, (x, 98), "前排", 12, fg, "bold", "mm")
    match moment["key"]:
        case "charge":
            charge_marks(draw, frame)
        case "group":
            group_note(canvas, moment, data)
        case "summon":
            draw_cutaways(canvas, data)
        case "result":
            result_card(canvas, frame)
    draw_popups(canvas, frame)
    return canvas


def descriptions(data):
    moments = {m["key"]: m for m in data["moments"]}
    shot = moments["snipe"]["cue"]
    opening = moments["opening"]["frame"]["board"]
    target = next(u for team in opening.values() for u in team if u["uid"] == shot["targetUid"])
    hit = moments["impact"]["frame"]
    guard = moments["guard"]["frame"]
    loss = next(p["value"] for p in guard["popups"] if p["label"] == "loss")
    absorbed = next(p["value"] for p in guard["popups"] if p["label"] == "shield")
    shake = hit["shake"]
    return {
        "opening": ("开场阵型", "绿橙阵线各站五只动物，鹿与蚊子占据最前排。"),
        "snipe": ("开场狙击", f"蚊子的第一发弹道掠过中线，飞向{data['names'][target['id']]}。"),
        "charge": ("冲撞蓄力", "鹿与蚊子相向蓄力，同时后撤、拉伸。"),
        "impact": ("接触与闪白", f"鹿受击闪白，撞点爆开。舞台震屏 Δ ({shake['x']:+d}, {shake['y']:+d}) px。"),
        "guard": ("双轨飘字与护盾", f"大蒜吸收 {absorbed} 点伤害，鹿实扣 {loss} 点生命。两条浮字分轨显示。"),
        "group": ("群伤触发光环", f"刺猬退场后亮起光环，随后对双方共 {len(data['groupHits'])} 个目标结算群伤。"),
        "summon": ("阵亡与召唤", "鹿召来 Bus。公鸡随后淡出，两只 Chick 先后登场。"),
        "result": ("终局结算", f"完成 {data['strikes']} 轮交锋，己方还剩河豚、火鸡和两只 Chick。"),
    }


def timeline(draw, x, y, w, moment, data):
    def position(t):
        return x + w*t/data["endMs"]

    now = position(moment["t"])
    draw.line((x, y, x+w, y), fill="#DECCAA", width=3)
    draw.line((x, y, now, y), fill="#5B875A", width=3)
    for sample in data["moments"]:
        dot = position(sample["t"])
        draw.ellipse(box(dot, y, 5, 5), fill="#48764E" if dot <= now else "#BB9A68")
    draw.ellipse(box(now, y, 13, 13), fill="#264D3E")
    draw.ellipse(box(now, y, 7, 7), fill="#FFCC66")


def render_storyboard(data):
    y0 = 131
    height = y0 + 4*PANEL_H + 3*GAP + 59
    board = Image.new("RGB", (WIDTH, height), "#F1E6CB")
    draw = ImageDraw.Draw(board)
    draw.rectangle((0, 0, WIDTH, 112), fill=PINE)
    draw.rectangle((0, 112, WIDTH, 116), fill="#D7AC60")
    label(draw, (MARGIN, 44), "小动物自走棋", 46, "#FFF5DA", "bold")
    label(draw, (MARGIN+330, 47), "战斗分镜", 38, "#FFCE78", "bold")
    label(draw, (MARGIN+2, 85), "千星奇域   /   TURTLE PACK   /   V3", 17, "#CEE6BD")
    right = WIDTH-MARGIN
    label(draw, (right, 43), f"5 vs 5   /   SEED {data['seed']}", 32, "#FFF5DA", "mono", "rm")
    label(draw, (right, 84), f"{len(data['events'])} 条事件  ·  {data['strikes']} 轮交锋  ·  {data['endMs']} ms 时间轴",
          19, "#CEE6BD", anchor="rm")

    notes = descriptions(data)
    for i, moment in enumerate(data["moments"]):
        x = MARGIN + i%2*(PANEL_W+GAP)
        y = y0 + i//2*(PANEL_H+GAP)
        draw.rounded_rectangle((x, y+4, x+PANEL_W, y+PANEL_H+4), 17, fill="#D6C39D")
        draw.rounded_rectangle((x, y, x+PANEL_W, y+PANEL_H), 17, fill="#FFFCF0", outline="#C9AE83", width=2)
        title, caption = notes[moment["key"]]
        draw.rounded_rectangle(box(x+34, y+27, 42, 31), 8, fill=PINE)
        label(draw, (x+34, y+27), f"{i+1:02d}", 20, "#FFD182", "mono", "mm")
        label(draw, (x+68, y+26), title, 24, INK, "bold")
        label(draw, (x+PANEL_W-19, y+26), event_code(moment), 17, MUTED, "mono", "rm")

        stage = render_stage(moment, data).convert("RGB")
        mask = Image.new("L", stage.size)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, STAGE_W-1, STAGE_H-1), 10, fill=255)
        board.paste(stage, (x+9, y+52), mask)

        label(draw, (x+21, y+320), caption, 16, INK)
        sound = moment.get("sound")
        sound_key = sound["soundKey"] if sound else "—"
        sound_bg, sound_fg = ("#DFECCD", "#285B32") if sound else ("#EFE9D9", MUTED)
        pill(draw, x+PANEL_W-18, y+320, f"soundKey  {sound_key}", sound_bg, sound_fg,
             size=14, align="right", style="mono")
        label(draw, (x+20, y+347), "1×", 15, PINE, "mono")
        timeline(draw, x+51, y+346, PANEL_W-69, moment, data)

    footer_y = height-26
    label(draw, (MARGIN, footer_y), "引擎实录  /  engine.resolve → juice.compile → juice.sample  /  原生肖像 10–16 层",
          15, PINE)
    label(draw, (right, footer_y), "第 07 格右侧两处局部各有实采时间  ·  声音角标按 1× 钩子占用窗口显示",
          15, MUTED, anchor="rm")
    return board


def load_battle(lua):
    process = subprocess.run([ATLAS["find_lua54"](ROOT, lua), "-"], cwd=ROOT,
                             input=LUA, encoding="utf-8", capture_output=True, check=False)
    if process.returncode:
        raise RuntimeError(process.stderr.strip())
    return json.loads(process.stdout)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua", help="Path to a Lua 5.4 executable")
    args = parser.parse_args()
    data = load_battle(args.lua)
    storyboard = render_storyboard(data)
    output = ROOT / "docs/media/v3-battle-storyboard.png"
    storyboard.save(output, format="PNG", optimize=True)
    byte_count = output.stat().st_size
    with Image.open(output) as rendered:
        if byte_count <= 0 or rendered.format != "PNG" or rendered.size != storyboard.size:
            raise RuntimeError(f"Invalid rendered storyboard: {output}")
        rendered.verify()

    for i, moment in enumerate(data["moments"], 1):
        event = moment["frame"]["event"]
        sound = moment.get("sound", {}).get("soundKey", "-")
        print(f"{i:02d} {moment['key']:<8} {event_code(moment)}  /  "
              f"event={event['type']}{'/' + event['id'] if 'id' in event else ''}  /  soundKey={sound}")
    for moment in data["cutaways"]:
        print(f"   cutaway {moment['key']:<5} {event_code(moment)}")
    print(f"Verified {output.relative_to(ROOT)} ({storyboard.width}x{storyboard.height}, {byte_count:,} bytes)")


if __name__ == "__main__":
    main()
