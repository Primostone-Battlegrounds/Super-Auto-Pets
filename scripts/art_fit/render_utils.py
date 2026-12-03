#!/usr/bin/env python3
"""
Shared UI/QA sheet rendering helpers for scripts/art_fit/.

Restores and replaces the missing `run_experiments` helpers (`BACKGROUNDS`,
`get_font`, `paste_tile`) and provides Lua-to-layer loading + multi-size /
multi-background Before-vs-After visual verification sheets.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

BACKGROUNDS: dict[str, tuple[int, int, int]] = {
    "grass": (0x7A, 0xC4, 0x54),
    "wood": (0xF2, 0xDF, 0xB8),
    "mesa": (0xB8, 0x84, 0x5E),
    "canyon": (0xB8, 0x84, 0x5E),
}

_FONT_CACHE: dict[tuple[int, bool], ImageFont.FreeTypeFont | ImageFont.ImageFont] = {}


def get_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    key = (int(size), bool(bold))
    if key in _FONT_CACHE:
        return _FONT_CACHE[key]

    candidates = (
        [
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
            "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
            "/usr/share/fonts/truetype/freefont/FreeSansBold.ttf",
        ]
        if bold
        else [
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
            "/usr/share/fonts/truetype/freefont/FreeSans.ttf",
        ]
    )
    for path in candidates:
        if Path(path).is_file():
            try:
                font = ImageFont.truetype(path, size)
                _FONT_CACHE[key] = font
                return font
            except OSError:
                continue

    font = ImageFont.load_default()
    _FONT_CACHE[key] = font
    return font


def paste_tile(
    sheet: Image.Image,
    draw: ImageDraw.ImageDraw,
    x: int,
    y: int,
    size: int,
    bg_rgb: tuple[int, int, int],
    fg_rgba: Image.Image,
    border_rgb: tuple[int, int, int] = (0x4D, 0x42, 0x38),
    radius: int = 8,
) -> None:
    """Paste an RGBA portrait cleanly onto a rounded backdrop tile on `sheet`."""
    tile = Image.new("RGBA", (size, size), (*bg_rgb[:3], 255))
    fg = fg_rgba.convert("RGBA")
    if fg.size != (size, size):
        fg = fg.resize((size, size), Image.Resampling.LANCZOS)
    comp = Image.alpha_composite(tile, fg)

    mask = Image.new("L", (size, size), 0)
    mdraw = ImageDraw.Draw(mask)
    mdraw.rounded_rectangle([0, 0, size - 1, size - 1], radius=min(radius, max(2, size // 6)), fill=255)
    sheet.paste(comp, (x, y), mask)
    draw.rounded_rectangle(
        [x, y, x + size - 1, y + size - 1],
        radius=min(radius, max(2, size // 6)),
        outline=(*border_rgb, 255),
        width=1,
    )


def load_lua_portraits(
    repo_root: Path,
    animal_ids: list[str],
    kind_by_id: dict[str, str] | None = None,
) -> dict[str, tuple[float, list[dict[str, Any]]]]:
    """
    Export current portraits from `src/autopets/art_turtle.lua` as `(canvas, layers)` dicts
    compatible with `primitives.render_layers_rgba`.
    """
    lua_bin = shutil.which("lua5.4") or shutil.which("lua5.3") or shutil.which("lua")
    if not lua_bin:
        raise RuntimeError("No Lua interpreter found on PATH")

    token_ids = {"bee", "bus", "chick", "dirty_rat", "ram", "zombie_cricket", "zombie_fly"}
    kmap = kind_by_id or {aid: ("token" if aid in token_ids else "pet") for aid in animal_ids}
    pairs_lua = ",".join(f'{{"{aid}","{kmap[aid]}"}}' for aid in animal_ids)
    script = f"""
package.path = "src/?.lua;" .. package.path
local art = require("autopets.art_turtle")
local items = {{{pairs_lua}}}
local out = {{}}
local function enc(v)
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) == "number" then return tostring(v) end
    return "null"
end
for _, pair in ipairs(items) do
    local id, k = pair[1], pair[2]
    local layers = art.get(id, k)
    if not layers then
        layers = art.get(id, k == "token" and "pet" or "token")
    end
    if layers then
        local canvas = (type(layers.canvas) == "number" and layers.canvas > 0) and layers.canvas or 44
        local rows = {{}}
        for i = 1, #layers do
            local l = layers[i]
            local cols = {{}}
            for j = 1, #l do cols[j] = enc(l[j]) end
            rows[i] = "[" .. table.concat(cols, ",") .. "]"
        end
        out[#out + 1] = string.format('%q:{{"canvas":%s,"layers":[%s]}}', id, tostring(canvas), table.concat(rows, ","))
    end
end
io.write("{{" .. table.concat(out, ",") .. "}}")
"""
    proc = subprocess.run(
        [lua_bin, "-e", script],
        cwd=str(repo_root),
        capture_output=True,
        text=True,
        check=True,
    )
    raw = json.loads(proc.stdout)
    result: dict[str, tuple[float, list[dict[str, Any]]]] = {}
    for aid, entry in raw.items():
        canvas = float(entry["canvas"])
        layers: list[dict[str, Any]] = []
        for l in entry["layers"]:
            layers.append({
                "image": int(l[0]),
                "x": float(l[1]),
                "y": float(l[2]),
                "w": float(l[3]),
                "h": float(l[4]),
                "r": int(l[5]),
                "g": int(l[6]),
                "b": int(l[7]),
                "rz": float(l[8]) if len(l) >= 9 and l[8] is not None else 0.0,
                "a": int(l[9]) if len(l) >= 10 and l[9] is not None else 255,
                "sx": float(l[10]) if len(l) >= 11 and l[10] is not None else 1.0,
                "sy": float(l[11]) if len(l) >= 12 and l[11] is not None else 1.0,
                "image_type": l[12] if len(l) >= 13 and isinstance(l[12], str) else None,
                "rx": float(l[13]) if len(l) >= 14 and l[13] is not None else 0.0,
                "ry": float(l[14]) if len(l) >= 15 and l[14] is not None else 0.0,
            })
        result[aid] = (canvas, layers)
    return result
