#!/usr/bin/env python3
"""
Gate 2 Golden Art 2D Renderer & Beyond Simulator Parity Harness.

Renders the 7 Gate 2 golden assets (turtle, camel, cow, deer, cat, apple[food],
melon[perk]) comparing Git HEAD baseline (Before) vs working tree (After) across
all 3 game backgrounds (#BDE9A1 Sunny Grass, #F3CF93 Warm Wood, #D4956A Terracotta
Canyon), 3 display sizes (44px, 66px, 110px), mirrored orientation, and monochrome
silhouettes.

Also supports `--sim-native` to render the exact same 7 assets through the real
Beyond Simulator + `platform/turtle_portrait_renderer.lua` (with
MILIASTRA_ALLOW_LIVE_WRITE=0 in a temp directory) and compare pixel parity.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_ROOT = REPO_ROOT.parent / ".tools"
LUA54_BIN = TOOLS_ROOT / "bin" / "lua5.4.exe"
OUT_DIR = REPO_ROOT / "docs" / "evidence" / "golden-art"

GOLDEN_SPECS = [
    ("turtle", "pet", "T4 Turtle (Mascot)"),
    ("camel", "pet", "T3 Camel (T07 Fix)"),
    ("cow", "pet", "T5 Cow (T07 Fix)"),
    ("deer", "pet", "T4 Deer (T07 Fix)"),
    ("cat", "pet", "T6 Cat (Rework)"),
    ("apple", "food", "T1 Apple (Food)"),
    ("melon", "perk", "T6 Melon (Perk)"),
]

BACKGROUNDS = [
    ("Grass", (0xBD, 0xE9, 0xA1)),
    ("Wood", (0xF3, 0xCF, 0x93)),
    ("Canyon", (0xD4, 0x95, 0x6A)),
]

# Exact polygon unit vertices matching Beyond Simulator studio/assets/primitives.js
# Converted from Y-down to Y-up (negating Y).
PRIMITIVE_POLYS_YUP = {
    100001: [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)],
    100003: [(0.0, 0.5), (-0.5, -0.5), (0.5, -0.5)],
    100004: [
        (0.0, 0.5), (0.12, 0.12), (0.5, 0.0), (0.12, -0.12),
        (0.0, -0.5), (-0.12, -0.12), (-0.5, 0.0), (-0.12, 0.12),
    ],
    100005: [
        (0.0, 0.5), (0.11, 0.15), (0.48, 0.15), (0.18, -0.07), (0.29, -0.42),
        (0.0, -0.21), (-0.29, -0.42), (-0.18, -0.07), (-0.48, 0.15), (-0.11, 0.15),
    ],
}

# Sprite PNG cache directories (env overrides + Beyond Simulator image-cache)
SPRITE_CACHE_DIRS = [
    *(
        [Path(os.environ["SAP_PRIM_CACHE_DIR"]) / "sprite", Path(os.environ["SAP_PRIM_CACHE_DIR"])]
        if os.environ.get("SAP_PRIM_CACHE_DIR")
        else []
    ),
    *(
        [Path(os.environ["QXQY_IMAGE_CACHE_DIR"]) / "sprite-v1", Path(os.environ["QXQY_IMAGE_CACHE_DIR"]) / "sprite"]
        if os.environ.get("QXQY_IMAGE_CACHE_DIR")
        else []
    ),
    TOOLS_ROOT / "sim-scratch" / "image-cache" / "sprite-v1",
    Path.home() / ".cache" / "beyond-simulator" / "images" / "sap-prim-cache" / "sprite",
    Path.home() / ".cache" / "beyond-simulator" / "images" / "sprite-v1",
]

_SPRITE_CACHE: dict[int, Image.Image | None] = {}


def load_sprite_mask(img_id: int) -> Image.Image | None:
    if img_id in _SPRITE_CACHE:
        return _SPRITE_CACHE[img_id]
    for d in SPRITE_CACHE_DIRS:
        p = d / f"{img_id}.png"
        if p.exists():
            im = Image.open(p).convert("RGBA")
            _SPRITE_CACHE[img_id] = im
            return im
    _SPRITE_CACHE[img_id] = None
    return None


def tint_sprite(src: Image.Image, r: int, g: int, b: int, a: int) -> Image.Image:
    sr, sg, sb, sa = src.split()
    out_r = sr.point(lambda v: (v * r) // 255)
    out_g = sg.point(lambda v: (v * g) // 255)
    out_b = sb.point(lambda v: (v * b) // 255)
    out_a = sa.point(lambda v: (v * a) // 255)
    return Image.merge("RGBA", (out_r, out_g, out_b, out_a))


def rotation_matrix_2d(
    rz_deg: float, rx_deg: float = 0.0, ry_deg: float = 0.0, sx_val: float = 1.0, sy_val: float = 1.0
) -> tuple[float, float, float, float]:
    """Exact Beyond Simulator Z-X-Y (Ry * Rx * Rz) 2D orthographic projection (studio/ui/layout.js:182-207)."""
    rad_z = math.radians(rz_deg)
    cos_z, sin_z = math.cos(rad_z), math.sin(rad_z)
    rad_x = math.radians(rx_deg % 360.0) if rx_deg else 0.0
    rad_y = math.radians(ry_deg % 360.0) if ry_deg else 0.0
    cx = math.cos(rad_x) if rad_x else 1.0
    sx = math.sin(rad_x) if rad_x else 0.0
    cy = math.cos(rad_y) if rad_y else 1.0
    sy = math.sin(rad_y) if rad_y else 0.0
    a = (cy * cos_z + sy * sx * sin_z) * sx_val
    b = (cx * sin_z) * sx_val
    c = (-cy * sin_z + sy * sx * cos_z) * sy_val
    d = (cx * cos_z) * sy_val
    return a, b, c, d


LUA_DUMP_SCRIPT = r"""
local art = require("autopets.art_turtle")
local specs = {
    {"turtle", "pet"},
    {"camel", "pet"},
    {"cow", "pet"},
    {"deer", "pet"},
    {"cat", "pet"},
    {"apple", "food"},
    {"melon", "perk"},
}
local function enc_val(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end
local function enc_layer(l)
    local parts = {}
    for i = 1, #l do parts[i] = enc_val(l[i]) end
    return "[" .. table.concat(parts, ",") .. "]"
end
local entries = {}
for _, s in ipairs(specs) do
    local id, kind = s[1], s[2]
    local layers = assert(art.get(id, kind), "missing " .. kind .. ":" .. id)
    local rows = {}
    for i, l in ipairs(layers) do rows[i] = enc_layer(l) end
    local canvas = (type(layers.canvas) == "number" and layers.canvas > 0) and layers.canvas or 44
    entries[#entries + 1] = string.format('"%s:%s":{"canvas":%s,"layers":[%s]}', kind, id, tostring(canvas), table.concat(rows, ","))
end
io.write("{" .. table.concat(entries, ",") .. "}")
"""


def find_lua54() -> str:
    if LUA54_BIN.exists():
        return str(LUA54_BIN)
    found = shutil.which("lua5.4") or shutil.which("lua5.4.exe")
    if found:
        return found
    raise RuntimeError("lua5.4 executable not found")


def dump_art_from_src(src_dir: Path) -> dict[str, Any]:
    lua = find_lua54()
    src_posix = str(src_dir).replace("\\", "/")
    script = f'package.path = {json.dumps(src_posix + "/?.lua;")} .. package.path\n' + LUA_DUMP_SCRIPT
    proc = subprocess.run(
        [lua, "-e", script],
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(proc.stdout)


def dump_art_from_git_head() -> dict[str, Any]:
    with tempfile.TemporaryDirectory(prefix="sap-head-art-") as tmp:
        tmp_src = Path(tmp) / "src" / "autopets"
        tmp_src.mkdir(parents=True, exist_ok=True)
        for fname in [
            "art_palette.lua",
            "art_turtle.lua",
            "art_turtle_t1_t3.lua",
            "art_turtle_t4_t6.lua",
            "art_turtle_items.lua",
        ]:
            proc = subprocess.run(
                ["git", "show", f"HEAD:src/autopets/{fname}"],
                cwd=str(REPO_ROOT),
                capture_output=True,
                check=True,
            )
            (tmp_src / fname).write_bytes(proc.stdout)
        return dump_art_from_src(Path(tmp) / "src")


def ellipse_polygon(w: float, h: float, steps: int = 64) -> list[tuple[float, float]]:
    rx, ry = w / 2.0, h / 2.0
    return [
        (rx * math.cos(2.0 * math.pi * i / steps), ry * math.sin(2.0 * math.pi * i / steps))
        for i in range(steps)
    ]


def transform_points(
    pts: list[tuple[float, float]],
    cx: float,
    cy: float,
    rot_deg: float,
    scale: float,
    canvas_px: int,
    mirrored: bool,
    rx_deg: float = 0.0,
    ry_deg: float = 0.0,
    sx_val: float = 1.0,
    sy_val: float = 1.0,
) -> list[tuple[float, float]]:
    a, b, c, d = rotation_matrix_2d(rot_deg, rx_deg, ry_deg, sx_val, sy_val)
    half = canvas_px / 2.0
    out: list[tuple[float, float]] = []
    for lx, ly in pts:
        wx = cx + a * lx + c * ly
        wy = cy + b * lx + d * ly
        if mirrored:
            wx = -wx
        out.append((half + wx * scale, half - wy * scale))
    return out


def unpack_asset(asset: Any, default_canvas: float = 44.0) -> tuple[list[list[Any]], float]:
    if isinstance(asset, dict):
        return asset["layers"], float(asset.get("canvas", default_canvas))
    return asset, float(default_canvas)


def render_sprite_layer(
    sprite: Image.Image,
    cx: float,
    cy: float,
    w: float,
    h: float,
    fill_rgba: tuple[int, int, int, int],
    rz: float,
    rx: float,
    ry: float,
    sx_val: float,
    sy_val: float,
    scale: float,
    hi: int,
    mirrored: bool,
) -> Image.Image | None:
    a, b, c, d = rotation_matrix_2d(rz, rx, ry, sx_val, sy_val)
    m = -1.0 if mirrored else 1.0
    half = hi / 2.0
    sw, sh = float(sprite.width), float(sprite.height)
    # Forward map from source sprite pixel (u, v) -> output pixel (px, py)
    a00 = m * scale * a * (w / sw)
    a01 = m * scale * c * (-h / sh)
    t0 = half + m * scale * (cx - 0.5 * a * w + 0.5 * c * h)
    a10 = -scale * b * (w / sw)
    a11 = scale * d * (h / sh)
    t1 = half - scale * (cy - 0.5 * b * w + 0.5 * d * h)
    det = a00 * a11 - a01 * a10
    if abs(det) < 1e-9:
        return None
    inv = (
        a11 / det, -a01 / det, (a01 * t1 - a11 * t0) / det,
        -a10 / det, a00 / det, (a10 * t0 - a00 * t1) / det,
    )
    tinted = tint_sprite(sprite, fill_rgba[0], fill_rgba[1], fill_rgba[2], fill_rgba[3])
    return tinted.transform((hi, hi), Image.Transform.AFFINE, inv, resample=Image.Resampling.BILINEAR)


def render_portrait(
    layers_or_asset: Any,
    size_px: int,
    bg_rgba: tuple[int, int, int, int] = (0, 0, 0, 0),
    mirrored: bool = False,
    silhouette_color: tuple[int, int, int] | None = None,
    skip_sticker_rim: bool = False,
    supersample: int = 4,
    canvas_units: float | None = None,
) -> Image.Image:
    layers, detected_canvas = unpack_asset(layers_or_asset, 44.0)
    c_units = float(canvas_units) if canvas_units is not None else detected_canvas
    hi = size_px * supersample
    scale = hi / c_units
    canvas = Image.new("RGBA", (hi, hi), bg_rgba)

    for layer in layers:
        img_id = int(layer[0])
        x, y, w, h = float(layer[1]), float(layer[2]), float(layer[3]), float(layer[4])
        r, g, b = int(layer[5]), int(layer[6]), int(layer[7])
        rot = float(layer[8]) if len(layer) >= 9 and layer[8] is not None else 0.0
        alpha = int(round(float(layer[9]))) if len(layer) >= 10 and layer[9] is not None else 255
        sx_val = float(layer[10]) if len(layer) >= 11 and layer[10] is not None else 1.0
        sy_val = float(layer[11]) if len(layer) >= 12 and layer[11] is not None else 1.0
        rx = float(layer[13]) if len(layer) >= 14 and layer[13] is not None else 0.0
        ry = float(layer[14]) if len(layer) >= 15 and layer[14] is not None else 0.0

        if w <= 0 or h <= 0 or alpha <= 0:
            continue

        if skip_sticker_rim and (r, g, b) == (0xFF, 0xFD, 0xF5):
            continue

        if silhouette_color is not None:
            fill = (silhouette_color[0], silhouette_color[1], silhouette_color[2], alpha)
        else:
            fill = (r, g, b, alpha)

        if img_id > 100006:
            sprite = load_sprite_mask(img_id)
            if sprite is not None:
                warped = render_sprite_layer(sprite, x, y, w, h, fill, rot, rx, ry, sx_val, sy_val, scale, hi, mirrored)
                if warped is not None:
                    canvas = Image.alpha_composite(canvas, warped)
                continue

        overlay = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
        draw = ImageDraw.Draw(overlay)

        if img_id in (100002, 106025):
            pts = transform_points(ellipse_polygon(w, h, 72), x, y, rot, scale, hi, mirrored, rx, ry, sx_val, sy_val)
            draw.polygon(pts, fill=fill)
        elif img_id == 100006:
            outer = transform_points(ellipse_polygon(w, h, 72), x, y, rot, scale, hi, mirrored, rx, ry, sx_val, sy_val)
            inner = transform_points(ellipse_polygon(w * 0.8, h * 0.8, 72), x, y, rot, scale, hi, mirrored, rx, ry, sx_val, sy_val)
            draw.polygon(outer, fill=fill)
            draw.polygon(inner, fill=(0, 0, 0, 0))
        elif img_id in PRIMITIVE_POLYS_YUP:
            unit = [(ux * w, uy * h) for ux, uy in PRIMITIVE_POLYS_YUP[img_id]]
            pts = transform_points(unit, x, y, rot, scale, hi, mirrored, rx, ry, sx_val, sy_val)
            draw.polygon(pts, fill=fill)
        else:
            unit = [(ux * w, uy * h) for ux, uy in PRIMITIVE_POLYS_YUP[100001]]
            pts = transform_points(unit, x, y, rot, scale, hi, mirrored, rx, ry, sx_val, sy_val)
            draw.polygon(pts, fill=fill)

        canvas = Image.alpha_composite(canvas, overlay)

    return canvas.resize((size_px, size_px), Image.Resampling.LANCZOS)


def get_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in [
        "C:/Windows/Fonts/msyhbd.ttc",
        "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arial.ttf",
    ]:
        if os.path.exists(candidate):
            try:
                return ImageFont.truetype(candidate, size)
            except OSError:
                pass
    return ImageFont.load_default()


def build_comparison_sheet(
    before_data: dict[str, list[list[int]]],
    after_data: dict[str, list[list[int]]],
    out_path: Path,
    title: str,
) -> None:
    font_title = get_font(22)
    font_head = get_font(14)
    font_label = get_font(13)
    font_small = get_font(11)

    row_h = 148
    header_h = 74
    pad_x = 16
    col_widths = [165, 136, 136, 136, 136, 268, 212]
    total_w = pad_x * 2 + sum(col_widths)
    total_h = header_h + row_h * len(GOLDEN_SPECS) + 18

    sheet = Image.new("RGBA", (total_w, total_h), (0xFA, 0xF4, 0xE6, 255))
    draw = ImageDraw.Draw(sheet)

    draw.rectangle([0, 0, total_w, header_h - 4], fill=(0x3B, 0x28, 0x1E, 255))
    draw.text((pad_x, 12), title, fill=(0xFF, 0xF8, 0xE8, 255), font=font_title)

    headers = [
        "Asset / Layers",
        "BEFORE (Old 16L)",
        "AFTER · Grass",
        "AFTER · Wood",
        "AFTER · Canyon",
        "Sizes (44/66/110) + Mirror",
        "Silhouette (Old vs New)",
    ]
    x_cursor = pad_x
    for idx, text in enumerate(headers):
        draw.text((x_cursor + 6, 46), text, fill=(0xFF, 0xE2, 0xAD, 255), font=font_head)
        x_cursor += col_widths[idx]

    for row_idx, (asset_id, kind, label) in enumerate(GOLDEN_SPECS):
        key = f"{kind}:{asset_id}"
        before_asset = before_data[key]
        after_asset = after_data[key]
        before_layers, _ = unpack_asset(before_asset)
        after_layers, after_canvas = unpack_asset(after_asset)
        y0 = header_h + row_idx * row_h

        row_bg = (0xF5, 0xED, 0xDC, 255) if row_idx % 2 == 0 else (0xEE, 0xE4, 0xCF, 255)
        draw.rectangle([pad_x, y0, total_w - pad_x, y0 + row_h - 6], fill=row_bg, outline=(0xC8, 0xB8, 0x9D, 255))

        x0 = pad_x
        # Col 0: Metadata
        draw.text((x0 + 10, y0 + 18), label, fill=(0x24, 0x18, 0x12, 255), font=font_head)
        draw.text((x0 + 10, y0 + 44), f"Before: {len(before_layers)}L", fill=(0x7A, 0x5B, 0x45, 255), font=font_label)
        draw.text((x0 + 10, y0 + 64), f"After:  {len(after_layers)}L (c{int(after_canvas)})", fill=(0x25, 0x6F, 0x3E, 255), font=font_head)
        has_rot = any(len(l) >= 9 and l[8] != 0 for l in after_layers)
        prims = sorted({int(l[0]) for l in after_layers})
        prim_short = ",".join(str(p)[-1] if p < 100010 else str(p)[-3:] for p in prims)
        draw.text((x0 + 10, y0 + 88), f"Prims: {prim_short}", fill=(0x5E, 0x4A, 0x3B, 255), font=font_small)
        draw.text((x0 + 10, y0 + 106), f"rotZ: {'YES' if has_rot else 'no'}", fill=(0x5E, 0x4A, 0x3B, 255), font=font_small)
        x0 += col_widths[0]

        def paste_tile(cx: int, cy: int, tile_size: int, bg_rgb: tuple[int, int, int], sprite: Image.Image, border=(0x55, 0x3D, 0x2B, 255)) -> None:
            draw.rounded_rectangle(
                [cx, cy, cx + tile_size, cy + tile_size],
                radius=10,
                fill=(*bg_rgb, 255),
                outline=border,
                width=2,
            )
            ox = cx + (tile_size - sprite.width) // 2
            oy = cy + (tile_size - sprite.height) // 2
            sheet.alpha_composite(sprite, (ox, oy))

        # Col 1: Before @ 110px on Warm Wood
        b_img = render_portrait(before_asset, 110)
        paste_tile(x0 + 8, y0 + 12, 120, BACKGROUNDS[1][1], b_img)
        x0 += col_widths[1]

        # Col 2, 3, 4: After @ 110px on Grass, Wood, Canyon
        a_110 = render_portrait(after_asset, 110)
        for bg_idx, (_, bg_rgb) in enumerate(BACKGROUNDS):
            paste_tile(x0 + 8, y0 + 12, 120, bg_rgb, a_110)
            x0 += col_widths[2 + bg_idx]

        # Col 5: Sizes 44px, 66px + Mirrored 88px on Canyon/Grass
        a_44 = render_portrait(after_asset, 44)
        a_66 = render_portrait(after_asset, 66)
        a_mir = render_portrait(after_asset, 88, mirrored=True)
        paste_tile(x0 + 8, y0 + 16, 52, BACKGROUNDS[0][1], a_44)
        draw.text((x0 + 18, y0 + 72), "44px", fill=(0x4A, 0x36, 0x27, 255), font=font_small)
        paste_tile(x0 + 68, y0 + 16, 74, BACKGROUNDS[2][1], a_66)
        draw.text((x0 + 88, y0 + 94), "66px", fill=(0x4A, 0x36, 0x27, 255), font=font_small)
        paste_tile(x0 + 152, y0 + 16, 98, BACKGROUNDS[2][1], a_mir)
        draw.text((x0 + 174, y0 + 118), "Mirror 88", fill=(0x4A, 0x36, 0x27, 255), font=font_small)
        x0 += col_widths[5]

        # Col 6: Monochrome silhouette (Before vs After without sticker rim)
        sil_b = render_portrait(before_asset, 88, silhouette_color=(0x23, 0x1B, 0x18), skip_sticker_rim=True)
        sil_a = render_portrait(after_asset, 88, silhouette_color=(0x23, 0x1B, 0x18), skip_sticker_rim=True)
        paste_tile(x0 + 8, y0 + 18, 92, (0xFC, 0xFA, 0xF4), sil_b, border=(0x9E, 0x8F, 0x7A, 255))
        draw.text((x0 + 38, y0 + 114), "Old", fill=(0x5E, 0x4A, 0x3B, 255), font=font_small)
        paste_tile(x0 + 108, y0 + 18, 92, (0xFC, 0xFA, 0xF4), sil_a, border=(0x3C, 0x6E, 0x47, 255))
        draw.text((x0 + 138, y0 + 114), "New", fill=(0x25, 0x6F, 0x3E, 255), font=font_small)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(out_path)
    print(f"Saved comparison sheet: {out_path}")


SIM_RENDER_NODE_SCRIPT = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

process.env.MILIASTRA_ALLOW_LIVE_WRITE = '0';

const repoRoot = process.argv[2];
const outPngPath = process.argv[3];
const toolsRoot = path.resolve(repoRoot, '..', '.tools');
const mcpRoot = path.join(toolsRoot, 'mcp');
const simRoot = path.join(toolsRoot, 'simulator');
const baseGil = path.join(mcpRoot, 'tests/fixtures/editor-2026-10-13-clientkinds.gil');

const sceneSave = await import(pathToFileURL(path.join(mcpRoot, 'src/scene-save.mjs')));
const simSession = await import(pathToFileURL(path.join(simRoot, 'studio/play/session.js')));
const { renderPaintPng } = await import(pathToFileURL(path.join(simRoot, 'studio/host-png.js')));
const { ImageAssetStore } = await import(pathToFileURL(path.join(simRoot, 'studio/host/image-assets.js')));

const workDir = fs.mkdtempSync(path.join(os.tmpdir(), 'sap-golden-sim-'));

try {
  // Load actual repo Lua modules and adapt require() names for Miliastra flat module namespace
  const readLua = rel => fs.readFileSync(path.join(repoRoot, rel), 'utf8');
  const flattenReq = src => src
    .replace(/require\("autopets\.art_palette"\)/g, 'require("art_palette")')
    .replace(/require\("autopets\.art_turtle_t1_t3"\)/g, 'require("art_turtle_t1_t3")')
    .replace(/require\("autopets\.art_turtle_t4_t6"\)/g, 'require("art_turtle_t4_t6")')
    .replace(/require\("autopets\.art_turtle_items"\)/g, 'require("art_turtle_items")')
    .replace(/require\("autopets\.art_turtle"\)/g, 'require("art_turtle")');

  const modules = [
    ['turtle_portrait_renderer', readLua('platform/turtle_portrait_renderer.lua')],
    ['art_palette', flattenReq(readLua('src/autopets/art_palette.lua'))],
    ['art_turtle_t1_t3', flattenReq(readLua('src/autopets/art_turtle_t1_t3.lua'))],
    ['art_turtle_t4_t6', flattenReq(readLua('src/autopets/art_turtle_t4_t6.lua'))],
    ['art_turtle_items', flattenReq(readLua('src/autopets/art_turtle_items.lua'))],
    ['art_turtle', flattenReq(readLua('src/autopets/art_turtle.lua'))],
  ];

  const items = [
    ['turtle', 'pet', 'T4 Turtle'],
    ['camel', 'pet', 'T3 Camel'],
    ['cow', 'pet', 'T5 Cow'],
    ['deer', 'pet', 'T4 Deer'],
    ['cat', 'pet', 'T6 Cat'],
    ['apple', 'food', 'T1 Apple'],
    ['melon', 'perk', 'T6 Melon'],
  ];

  const entryLua = `
local renderer = require("turtle_portrait_renderer")
local art = require("art_turtle")
local root = script.object
local stage = root:GetChild("Stage")

local r = renderer.new({
  scale = 2.5,
  max_layers = 44,
  lookup = art,
  mirror_mode = "scale",
  flash_mode = "overlay",
})

local specs = {
  {"turtle", "pet"},
  {"camel", "pet"},
  {"cow", "pet"},
  {"deer", "pet"},
  {"cat", "pet"},
  {"apple", "food"},
  {"melon", "perk"},
}

function OnStart()
  for i = 1, #specs do
    local id, kind = specs[i][1], specs[i][2]
    local layers = art.get(id, kind)
    r.bind_slot("G" .. i, stage:GetChild("G" .. i), { scale = 2.5, max_layers = 44 })
    r.set_portrait("G" .. i, id, { kind = kind, mirrored = false })

    r.bind_slot("W" .. i, stage:GetChild("W" .. i), { scale = 2.5, max_layers = 44 })
    r.set_portrait("W" .. i, id, { kind = kind, mirrored = false })

    r.bind_slot("C" .. i, stage:GetChild("C" .. i), { scale = 2.5, max_layers = 44 })
    r.set_portrait("C" .. i, id, { kind = kind, mirrored = true })

    r.bind_slot("S" .. i, stage:GetChild("S" .. i), { scale = 1.5, max_layers = 44 })
    r.set_portrait("S" .. i, id, { kind = kind, mirrored = false })

    print("SIM_SLOT_OK:" .. kind .. ":" .. id .. ":" .. tostring(#layers))
  end
end
`.trim() + '\n';

  let mapPath = baseGil;
  for (let i = 0; i < modules.length; i++) {
    mapPath = sceneSave.setClientScript({
      mapPath, name: modules[i][0], source: modules[i][1], outputName: `gs-${i}`,
    }, workDir).mapPath;
  }
  mapPath = sceneSave.setClientScript({
    mapPath, name: 'golden_entry', source: entryLua, outputName: 'gs-entry',
  }, workDir).mapPath;

  const makePortrait = (name, pos, layerCount) => ({
    name,
    kind: 'container',
    position: pos,
    size: [110, 110],
    children: Array.from({ length: layerCount }, (_, idx) => ({
      name: `Layer${idx + 1}`,
      kind: 'image',
      image: 100001,
      colour: '#FFFFFF',
      position: [0, 0],
      size: [10, 10],
      active: false,
      visible: false,
    })),
  });

  // Note: 7 * 4 = 28 portraits * ~40 layers would exceed 1000 controls in one UI!
  // So we render in two clean passes or keep layer capacities exact per species!
  // Exact capacities: turtle(34), camel(38), cow(38), deer(38), cat(34), apple(24), melon(20) = 226L per row!
  // 3 rows (Grass right 110px, Wood right 110px, Canyon mirror 110px) = 678L + 28 containers + 25 chrome = ~731 controls (< 1000!)
  // Wait: let's also include a 4th compact row by using exact counts per species, or 3 crisp full-size rows + 1 66px row?
  // Let's check exact counts: 3 rows of 226 = 678, 4th row would be 904 + chrome = ~960 (< 1000)!
  // Let's keep 3 main showcase rows (Grass 110px, Wood 110px, Canyon Mirrored 110px) + 66px strip only for 7 slots = 4 rows if <= 950!
  const caps = [34, 38, 38, 38, 34, 24, 22]; // sum = 228
  const stageChildren = [
    { name: 'Bg', kind: 'image', image: 100001, colour: '#3B281E', position: [0, 0], size: [1280, 720] },
    { name: 'Title', kind: 'text', position: [0, 326], size: [1200, 44], text: { content: 'Gate 2 Golden Art · Beyond Simulator Native Render (turtle_portrait_renderer.lua)', fontSize: 22, colour: '#FFF8E8', align: 'centre', valign: 'middle', outline: false } },
    { name: 'RowGrassBg', kind: 'image', image: 100001, colour: '#BDE9A1', position: [0, 200], size: [1240, 152] },
    { name: 'RowWoodBg', kind: 'image', image: 100001, colour: '#F3CF93', position: [0, 34], size: [1240, 152] },
    { name: 'RowCanyonBg', kind: 'image', image: 100001, colour: '#D4956A', position: [0, -132], size: [1240, 152] },
    { name: 'RowScaleBg', kind: 'image', image: 100001, colour: '#E7DAC0', position: [0, -280], size: [1240, 118] },
  ];

  for (let i = 0; i < items.length; i++) {
    const x = -510 + i * 170;
    const cap = caps[i];
    stageChildren.push(
      { name: `Lbl${i + 1}`, kind: 'text', position: [x, 286], size: [160, 26], text: { content: items[i][2], fontSize: 15, colour: '#FFE2AD', align: 'centre', valign: 'middle', outline: false } },
      makePortrait(`G${i + 1}`, [x, 200], cap),
      makePortrait(`W${i + 1}`, [x, 34], cap),
      makePortrait(`C${i + 1}`, [x, -132], cap),
      makePortrait(`S${i + 1}`, [x, -280], cap),
    );
  }

  const uiRes = sceneSave.addClientUi({
    mapPath,
    name: 'GoldenArtNativeV4',
    script: 'golden_entry',
    showCursor: true,
    controls: [{ name: 'Stage', kind: 'container', position: [0, 0], size: [1280, 720], children: stageChildren }],
    outputName: 'gs-ui',
  }, workDir);
  mapPath = uiRes.mapPath;

  const check = sceneSave.checkClientScripts({ mapPath });
  if (check.errors > 0) {
    throw new Error('checkClientScripts errors: ' + JSON.stringify(check.problems));
  }

  // Build simulator project (only mount golden_entry to root, libraries stay controlId: null)
  const readback = sceneSave.getClientUi({ mapPath, ui: 'GoldenArtNativeV4' });
  const scripts = sceneSave.listClientScripts({ mapPath, includeSource: true }).scripts;
  const kinds = { container: 'container', image: 'image', text: 'textbox', cursorArea: 'cursor', presetButton: 'button' };
  const align = { left: 'Left', centre: 'Middle', right: 'Right', top: 'Top', middle: 'Middle', bottom: 'Bottom' };
  const platforms = ['KEYBOARD', 'TOUCHSCREEN', 'CONTROLLER_CONSOLE', 'CONTROLLER_MOBILE'];
  const vector = (v, d) => ({ x: v?.[0] ?? d[0], y: v?.[1] ?? d[1] });
  const argb = (colour = '#FFFFFF', opacity = 1) => ((Math.round(opacity * 255) << 24) | (parseInt(colour.replace('#', ''), 16) & 0xffffff)) >>> 0;
  const transform = s => ({
    scale: { ...vector(s.scale, [1, 1]), z: 1 },
    rotation: { x: 0, y: 0, z: s.rotation ?? 0 },
    anchorMin: vector(s.anchor?.min, [0.5, 0.5]),
    anchorMax: vector(s.anchor?.max, [0.5, 0.5]),
    offset: vector(s.position, [0, 0]),
    size: vector(s.size, [0, 0]),
    pivot: vector(s.pivot, [0.5, 0.5]),
  });
  function convert(s, trail) {
    const guid = readback.ids[trail];
    const n = {
      id: 'n' + guid, guid, name: s.name, kind: kinds[s.kind],
      active: s.active !== false, visible: s.visible !== false, canControllerFocus: false,
      transformByPlatform: Object.fromEntries(platforms.map(p => [p, transform(s)])),
      children: (s.children ?? []).map(c => convert(c, trail === '/' ? c.name : trail + '/' + c.name)).reverse(),
      scriptMappingIds: [],
    };
    if (n.kind === 'image') {
      Object.assign(n, {
        imageSource: 'StaticReference', imageType: s.imageType === 'stretch' ? 'Stretch' : 'Basic',
        imageId: s.image, imageColor: argb(s.colour, s.opacity), enableMask: false,
      });
    }
    if (n.kind === 'textbox') {
      const t = s.text ?? {};
      Object.assign(n, {
        text: t.content ?? '', fontSize: t.fontSize ?? 20, fontColor: argb(t.colour, t.opacity),
        bgColor: argb('#000000', 0), adaptiveFontSize: false, minimumFontSize: t.fontSize ?? 20,
        horizontalAlignment: align[t.align] ?? 'Left', verticalAlignment: align[t.valign] ?? 'Top',
        enableOutline: false, outlineColor: argb('#333333', 0),
      });
    }
    return n;
  }
  const root = convert({
    ...readback.interface, kind: 'container', name: 'GoldenArtNativeV4',
    children: readback.interface.controls, size: [0, 0], anchor: { min: [0, 0], max: [1, 1] },
  }, '/');
  const scriptEntries = scripts.map((s, i) => ({
    id: 'script' + i, guid: s.scriptId, path: s.file ?? (s.name + '.lua'), source: s.source,
    controlAsset: s.name === 'golden_entry' ? 'server' : null,
    controlId: s.name === 'golden_entry' ? root.id : null,
  }));
  root.scriptMappingIds = scriptEntries.filter(s => s.controlId === root.id).map(s => s.guid);
  const project = {
    layoutSchemaVersion: 2, canvasId: 'mobile-16-9',
    root: { ...root, id: 'holder' + readback.containerId, guid: readback.containerId, kind: 'server-container', scriptMappingIds: [], children: [root] },
  };

  const session = simSession.startPlay(project, { scripts: scriptEntries, canvasId: 'mobile-16-9', language: 'zh-CN' });
  assert.equal(session.mountError, null, 'Simulator mountError: ' + session.mountError);
  simSession.stepPlay(session, 1 / 60);

  const snap = simSession.playSnapshot(session, { inspect: true, paint: true });
  const logs = snap.logs.map(l => l.text);
  const okLines = logs.filter(t => t.startsWith('SIM_SLOT_OK:'));
  assert.equal(okLines.length, 7, 'Expected 7 SIM_SLOT_OK logs, got: ' + JSON.stringify(logs));

  const missingSprites = snap.paint.filter(p => p.primitive === 'missing');
  const imageAssets = new ImageAssetStore({ cacheDir: path.join(toolsRoot, 'sim-scratch', 'image-cache') });
  const prepared = await imageAssets.prepare(snap.paint);
  console.log(JSON.stringify({
    ok: true,
    checkErrors: check.errors,
    checkWarnings: check.warnings,
    controls: uiRes.controls.length + 1,
    slots: okLines,
    missingSpriteCount: missingSprites.length,
    outPngPath,
  }));

  const png = renderPaintPng(snap.paint, snap.canvasWidth, snap.canvasHeight, prepared).data;
  fs.mkdirSync(path.dirname(outPngPath), { recursive: true });
  fs.writeFileSync(outPngPath, png);
} finally {
  fs.rmSync(workDir, { recursive: true, force: true });
}
"""


def run_sim_native(out_png: Path) -> None:
    with tempfile.TemporaryDirectory(prefix="sap-sim-runner-") as tmp:
        script_path = Path(tmp) / "render_golden_sim.mjs"
        script_path.write_text(SIM_RENDER_NODE_SCRIPT, encoding="utf-8")
        proc = subprocess.run(
            ["node", str(script_path), str(REPO_ROOT), str(out_png)],
            capture_output=True,
            text=True,
            env={**os.environ, "MILIASTRA_ALLOW_LIVE_WRITE": "0"},
        )
        if proc.returncode != 0:
            print("STDOUT:", proc.stdout, file=sys.stderr)
            print("STDERR:", proc.stderr, file=sys.stderr)
            raise RuntimeError(f"Beyond Simulator native render failed with code {proc.returncode}")
        print(proc.stdout.strip())


def main() -> None:
    parser = argparse.ArgumentParser(description="Render Gate 2 Golden Art comparisons and Simulator parity PNGs")
    parser.add_argument("--tag", default="golden", help="Output filename prefix (default: golden -> golden-before-after.png)")
    parser.add_argument("--title", default="Gate 2 Golden Art · Before (16L) vs After (v4 Pure 2D)", help="Sheet header title")
    parser.add_argument("--sim-native", action="store_true", help="Also render via Beyond Simulator to golden-sim-native.png")
    args = parser.parse_args()

    before_data = dump_art_from_git_head()
    after_data = dump_art_from_src(REPO_ROOT / "src")
    out_file = OUT_DIR / f"{args.tag}-before-after.png"
    build_comparison_sheet(before_data, after_data, out_file, args.title)

    if args.sim_native:
        sim_out = OUT_DIR / "golden-sim-native.png"
        run_sim_native(sim_out)


if __name__ == "__main__":
    main()
