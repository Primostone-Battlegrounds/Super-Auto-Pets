"""Render the Turtle Pack 106-asset visual verification atlas from art_turtle.lua.

Uses local paired sprite PNGs and border JSON from SAP_PRIM_CACHE_DIR,
QXQY_IMAGE_CACHE_DIR or MILIASTRA_SIM_SCRATCH/image-cache to restore
trimmed sprite canvases before applying layer transforms.
"""

import argparse
from functools import lru_cache
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont


SUPERSAMPLE = 4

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

# ART_BIBLE.md §2 & Direction B palette tokens
BG_CANVAS = "#E9AE66"      # Warm wood backdrop
BG_PANEL = "#F5D9A6"       # Warm board surface
CARD_PAPER = "#FFF5DA"     # Card paper
CARD_BORDER = "#754021"    # Warm wood groove
INK = "#1E1512"            # Portrait & UI ink
TEXT_PRIMARY = "#33221A"   # Primary body text
TEXT_MUTED = "#634737"     # Secondary text
MEADOW_BG = "#BDE9A1"      # Sunny meadow / ally lawn (66px slot)
MEADOW_BORDER = "#56B64F"  # Grass edge
WOOD_SLOT_BG = "#F3CF93"   # Warm wood card slot (44px slot)
WOOD_SLOT_BORDER = "#A65327"
FOOT_SHADOW = (57, 88, 48, 86)  # #395830 @ 0.34 alpha

SECTION_ACCENTS = {
    "pet": ("#285B32", "#BDE9A1"),
    "rare": ("#7A4A10", "#FFE192"),
    "token": ("#235C9F", "#BCEBFF"),
    "food": ("#823D21", "#FFD29C"),
    "gen_food": ("#634012", "#FFE69D"),
    "perk": ("#1D4A82", "#C7E8FF"),
}

SECTIONS = [
    ("T1 Regular Pets (10)", "pet", "pet", [
        "ant", "beaver", "cricket", "duck", "fish",
        "horse", "mosquito", "otter", "pig", "pigeon",
    ]),
    ("T2 Regular Pets (10)", "pet", "pet", [
        "crab", "flamingo", "hedgehog", "kangaroo", "peacock",
        "rat", "snail", "spider", "swan", "worm",
    ]),
    ("T3 Regular Pets (10)", "pet", "pet", [
        "badger", "camel", "dodo", "dog", "dolphin",
        "elephant", "giraffe", "ox", "rabbit", "sheep",
    ]),
    ("T4 Regular Pets (10)", "pet", "pet", [
        "bison", "blowfish", "deer", "hippo", "parrot",
        "penguin", "skunk", "squirrel", "turtle", "whale",
    ]),
    ("T5 Regular Pets (10)", "pet", "pet", [
        "armadillo", "cow", "crocodile", "monkey", "rhino",
        "rooster", "scorpion", "seal", "shark", "turkey",
    ]),
    ("T6 Regular Pets (10)", "pet", "pet", [
        "boar", "cat", "dragon", "fly", "gorilla",
        "leopard", "mammoth", "snake", "tiger", "wolverine",
    ]),
    ("Rare Pet · Sloth (1)", "pet", "rare", ["sloth"]),
    ("Summon Tokens (7)", "token", "token", [
        "bee", "bus", "chick", "dirty_rat", "ram", "zombie_cricket", "zombie_fly",
    ]),
    ("Regular Foods (18)", "food", "food", [
        "apple", "honey", "cupcake", "meat_bone", "sleeping_pill",
        "cake", "garlic", "salad_bowl", "bread", "canned_food",
        "pear", "chili", "chocolate", "sushi", "melon",
        "mushroom", "pizza", "steak",
    ]),
    ("Generated Foods (9)", "food", "gen_food", [
        "bread_crumbs", "better_apple", "best_apple",
        "milk", "better_milk", "best_milk",
        "chocolate_milk", "better_chocolate_milk", "best_chocolate_milk",
    ]),
    ("Perks / Held Equipment (11)", "perk", "perk", [
        "honey", "meat_bone", "cake", "garlic", "bread",
        "chili", "melon", "mushroom", "steak", "peanut", "coconut",
    ]),
]

LUA_EXPORT_SCRIPT = r"""
package.path = "src/?.lua;" .. package.path
local art = require("autopets.art_turtle")

local function sorted_keys(tbl)
    local keys = {}
    for k in pairs(tbl) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
end

local function enc_val(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

local function encode_layers(layers)
    local parts = {}
    for i = 1, #layers do
        local l = layers[i]
        local fields = {}
        for j = 1, #l do
            fields[j] = enc_val(l[j])
        end
        parts[i] = "[" .. table.concat(fields, ",") .. "]"
    end
    local canvas = (type(layers.canvas) == "number" and layers.canvas > 0) and layers.canvas or 44
    return string.format('{"canvas":%s,"layers":[%s]}', tostring(canvas), table.concat(parts, ","))
end

local function encode_catalog(cat)
    local parts = {}
    for _, id in ipairs(sorted_keys(cat)) do
        parts[#parts + 1] = string.format("%q:%s", id, encode_layers(cat[id]))
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

local c = art.counts()
local counts_json = string.format(
    '{"pet":%d,"rare":%d,"token":%d,"food":%d,"generated_food":%d,"perk":%d,"total":%d}',
    c.pet, c.rare, c.token, c.food, c.generated_food, c.perk, c.total
)

io.write(string.format(
    '{"counts":%s,"pet":%s,"token":%s,"food":%s,"perk":%s}\n',
    counts_json,
    encode_catalog(art.pet),
    encode_catalog(art.token),
    encode_catalog(art.food),
    encode_catalog(art.perk)
))
"""


def find_lua54(repo_root: Path, override: str | None) -> str:
    if override:
        return override
    for candidate in (
        os.environ.get("LUA54"),
        shutil.which("lua5.4"),
        str(repo_root.parent / ".tools" / "bin" / "lua5.4.exe"),
        str(repo_root.parent / ".tools" / "bin" / "lua5.4"),
        str(repo_root / ".tools" / "bin" / "lua5.4.exe"),
        str(repo_root / ".tools" / "bin" / "lua5.4"),
        shutil.which("lua"),
    ):
        if candidate and Path(candidate).exists():
            return candidate
        if candidate and shutil.which(candidate):
            return candidate
    raise RuntimeError("Could not locate lua5.4 executable; pass --lua or add lua5.4 to PATH")


def load_art_data(repo_root: Path, lua_bin: str) -> dict:
    proc = subprocess.run(
        [lua_bin, "-e", LUA_EXPORT_SCRIPT],
        cwd=repo_root,
        check=True,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    data = json.loads(proc.stdout)
    total = data["counts"]["total"]
    if total != 106:
        raise RuntimeError(f"Expected 106 assets from art_turtle.lua, got {total}")

    seen = set()
    for _, catalog_key, _, ids in SECTIONS:
        catalog = data[catalog_key]
        for asset_id in ids:
            if asset_id not in catalog:
                raise RuntimeError(f"Missing {catalog_key}.{asset_id} in art_turtle.lua export")
            seen.add((catalog_key, asset_id))
    exported = {
        (cat, asset_id)
        for cat in ("pet", "token", "food", "perk")
        for asset_id in data[cat]
    }
    if seen != exported:
        missing = sorted(exported - seen)
        extra = sorted(seen - exported)
        raise RuntimeError(f"Atlas section mismatch: missing={missing}, extra={extra}")
    return data


def load_font(size: int, bold: bool = False, override: Path | None = None):
    candidates = []
    if override:
        candidates.append((str(override), 0))
    if bold:
        candidates.extend([
            ("C:/Windows/Fonts/msyhbd.ttc", 0),
            ("C:/Windows/Fonts/arialbd.ttf", 0),
            ("C:/Windows/Fonts/segoeuib.ttf", 0),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 0),
        ])
    else:
        candidates.extend([
            ("C:/Windows/Fonts/msyh.ttc", 0),
            ("C:/Windows/Fonts/arial.ttf", 0),
            ("C:/Windows/Fonts/segoeui.ttf", 0),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 0),
        ])
    for path, index in candidates:
        if Path(path).exists():
            return ImageFont.truetype(path, size, index=index)
    try:
        match = subprocess.check_output(
            ["fc-match", "-f", "%{file}\t%{index}", "Noto Sans CJK SC" if not bold else "Noto Sans CJK SC:bold"],
            text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
        if "\t" in match:
            fpath, idx = match.split("\t", 1)
            if Path(fpath).exists():
                return ImageFont.truetype(fpath, size, index=int(idx))
    except (OSError, subprocess.SubprocessError):
        pass
    return ImageFont.load_default()


_REPO_ROOT = Path(__file__).resolve().parent.parent


def _cache_roots():
    for name in ("SAP_PRIM_CACHE_DIR", "QXQY_IMAGE_CACHE_DIR"):
        if os.environ.get(name):
            yield Path(os.environ[name]).expanduser()
    if os.environ.get("MILIASTRA_SIM_SCRATCH"):
        yield Path(os.environ["MILIASTRA_SIM_SCRATCH"]).expanduser() / "image-cache"
    yield _REPO_ROOT.parent / ".tools" / "sim-scratch" / "image-cache"
    yield Path.home() / ".cache" / "beyond-simulator" / "images"


def _cache_pairs(root: Path):
    yield root / "sprite", root / "border"
    yield root, root
    yield root / "sap-prim-cache" / "sprite", root / "sap-prim-cache" / "border"
    yield root / "sprite-v1", root / "border-v1"
    # Different simulator providers may share an ID. Never mix their caches.
    for provider in sorted((root / "sprite-v1").glob("*")):
        if provider.is_dir():
            yield provider, root / "border-v1" / provider.name


def _restore_sprite(image: Image.Image, metadata: dict) -> Image.Image:
    """Follow studio/assets/raster.js, including JS rounding and bottom offsets."""
    def pixels(value):
        return math.floor(float(value) + 0.5)

    rect, rd = metadata["m_Rect"], metadata["m_RD"]
    trim, offset = rd["textureRect"], rd["textureRectOffset"]
    width, height = pixels(rect["width"]), pixels(rect["height"])
    tw, th = pixels(trim["width"]), pixels(trim["height"])
    x, bottom = pixels(offset["X"]), pixels(offset["Y"])
    if (not all(0 < v <= 8192 for v in (width, height, tw, th))
            or width * height > 16_777_216
            or not (0 <= x <= width - tw and 0 <= bottom <= height - th)):
        raise ValueError("Invalid sprite dimensions or trim offset")
    if rd.get("settingsRaw", {}).get("packingRotation") not in (None, "None", 0):
        raise ValueError("Unsupported sprite packing rotation")
    if image.size == (width, height):
        return image
    if image.size != (tw, th):
        raise ValueError("Sprite PNG size does not match its trim metadata")
    canvas = Image.new("RGBA", (width, height))
    canvas.paste(image, (x, height - bottom - th))
    return canvas


@lru_cache(maxsize=64)
def _load_sprite_mask(img_id: int) -> Image.Image:
    for root in _cache_roots():
        for sprites, borders in _cache_pairs(root):
            png, border = sprites / f"{img_id}.png", borders / f"{img_id}.json"
            if png.is_file() and border.is_file():
                with Image.open(png) as src:
                    return _restore_sprite(src.convert("RGBA"), json.loads(border.read_text(encoding="utf-8")))
    raise FileNotFoundError(
        f"Missing paired sprite/{img_id}.png and border/{img_id}.json. "
        "Set SAP_PRIM_CACHE_DIR or MILIASTRA_SIM_SCRATCH to a populated local cache."
    )


def _tint_sprite(src: Image.Image, r: int, g: int, b: int, a: int) -> Image.Image:
    sr, sg, sb, sa = src.split()
    return Image.merge("RGBA", (
        sr.point(lambda v: (v * r) // 255),
        sg.point(lambda v: (v * g) // 255),
        sb.point(lambda v: (v * b) // 255),
        sa.point(lambda v: (v * a) // 255),
    ))


def _rotation_matrix_2d(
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
    return (
        (cy * cos_z + sy * sx * sin_z) * sx_val,
        (cx * sin_z) * sx_val,
        (-cy * sin_z + sy * sx * cos_z) * sy_val,
        (cx * cos_z) * sy_val,
    )


def _unpack_asset(asset, default_canvas: float = 44.0):
    if isinstance(asset, dict):
        return asset["layers"], float(asset.get("canvas", default_canvas))
    return asset, float(default_canvas)


def _ellipse_polygon(w: float, h: float, steps: int = 64) -> list[tuple[float, float]]:
    rx, ry = w / 2.0, h / 2.0
    return [
        (rx * math.cos(2.0 * math.pi * i / steps), ry * math.sin(2.0 * math.pi * i / steps))
        for i in range(steps)
    ]


def _transform_points(
    pts: list[tuple[float, float]],
    cx: float,
    cy: float,
    rot_deg: float,
    scale: float,
    canvas_px: int,
    rx_deg: float = 0.0,
    ry_deg: float = 0.0,
    sx_val: float = 1.0,
    sy_val: float = 1.0,
    mirrored: bool = False,
) -> list[tuple[float, float]]:
    a, b, c, d = _rotation_matrix_2d(rot_deg, rx_deg, ry_deg, sx_val, sy_val)
    half = canvas_px / 2.0
    out: list[tuple[float, float]] = []
    for lx, ly in pts:
        wx = cx + a * lx + c * ly
        wy = cy + b * lx + d * ly
        if mirrored:
            wx = -wx
        out.append((half + wx * scale, half - wy * scale))
    return out


def _render_sprite_layer(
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
    mirrored: bool = False,
) -> Image.Image | None:
    a, b, c, d = _rotation_matrix_2d(rz, rx, ry, sx_val, sy_val)
    m = -1.0 if mirrored else 1.0
    half = hi / 2.0
    sw, sh = float(sprite.width), float(sprite.height)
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
    tinted = _tint_sprite(sprite, fill_rgba[0], fill_rgba[1], fill_rgba[2], fill_rgba[3])
    return tinted.transform((hi, hi), Image.Transform.AFFINE, inv, resample=Image.Resampling.BILINEAR)


def render_portrait(layers_or_asset, size: int, mirrored: bool = False, canvas_units: float | None = None) -> Image.Image:
    layers, detected_canvas = _unpack_asset(layers_or_asset, 44.0)
    c_units = float(canvas_units) if canvas_units is not None else detected_canvas
    hi = size * SUPERSAMPLE
    scale = hi / c_units
    canvas = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))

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

        fill = (r, g, b, alpha)
        if img_id > 100006:
            sprite = _load_sprite_mask(img_id)
            warped = _render_sprite_layer(sprite, x, y, w, h, fill, rot, rx, ry, sx_val, sy_val, scale, hi, mirrored)
            if warped is not None:
                canvas = Image.alpha_composite(canvas, warped)
            continue

        overlay = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
        draw = ImageDraw.Draw(overlay, "RGBA")

        if img_id == 100002:
            pts = _transform_points(_ellipse_polygon(w, h, 64), x, y, rot, scale, hi, rx, ry, sx_val, sy_val, mirrored)
            draw.polygon(pts, fill=fill)
        elif img_id == 100006:
            outer = _transform_points(_ellipse_polygon(w, h, 64), x, y, rot, scale, hi, rx, ry, sx_val, sy_val, mirrored)
            inner = _transform_points(_ellipse_polygon(w * 0.8, h * 0.8, 64), x, y, rot, scale, hi, rx, ry, sx_val, sy_val, mirrored)
            draw.polygon(outer, fill=fill)
            draw.polygon(inner, fill=(0, 0, 0, 0))
        elif img_id in PRIMITIVE_POLYS_YUP:
            unit = [(ux * w, uy * h) for ux, uy in PRIMITIVE_POLYS_YUP[img_id]]
            pts = _transform_points(unit, x, y, rot, scale, hi, rx, ry, sx_val, sy_val, mirrored)
            draw.polygon(pts, fill=fill)
        else:
            raise ValueError(f"Unsupported primitive image id: {img_id}")

        canvas = Image.alpha_composite(canvas, overlay)

    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def draw_card(
    atlas: Image.Image,
    draw: ImageDraw.ImageDraw,
    x: int,
    y: int,
    card_w: int,
    card_h: int,
    asset_id: str,
    catalog_key: str,
    accent_key: str,
    layers: list[list[int]],
    fonts: dict,
):
    # Card shell with warm wood outline & subtle drop shadow
    draw.rounded_rectangle(
        (x + 2, y + 3, x + card_w + 2, y + card_h + 3),
        radius=8,
        fill=(117, 64, 33, 60),
    )
    draw.rounded_rectangle(
        (x, y, x + card_w, y + card_h),
        radius=8,
        fill=CARD_PAPER,
        outline=CARD_BORDER,
        width=2,
    )

    # Top-left swatch: 66px on sunny meadow (#BDE9A1)
    box66_x, box66_y, box66_s = x + 10, y + 10, 76
    draw.rounded_rectangle(
        (box66_x, box66_y, box66_x + box66_s, box66_y + box66_s),
        radius=6,
        fill=MEADOW_BG,
        outline=MEADOW_BORDER,
        width=2,
    )
    if catalog_key in ("pet", "token"):
        sx0 = box66_x + (box66_s - 56) // 2
        sy0 = box66_y + box66_s - 15
        draw.ellipse((sx0, sy0, sx0 + 56, sy0 + 10), fill=FOOT_SHADOW)

    img66 = render_portrait(layers, 66)
    atlas.alpha_composite(img66, (box66_x + 5, box66_y + 5))

    # Top-right swatch: 44px on warm wood slot (#F3CF93)
    box44_x, box44_y, box44_s = x + 96, y + 32, 54
    draw.rounded_rectangle(
        (box44_x, box44_y, box44_x + box44_s, box44_y + box44_s),
        radius=6,
        fill=WOOD_SLOT_BG,
        outline=WOOD_SLOT_BORDER,
        width=2,
    )
    if catalog_key in ("pet", "token"):
        sx0 = box44_x + (box44_s - 38) // 2
        sy0 = box44_y + box44_s - 11
        draw.ellipse((sx0, sy0, sx0 + 38, sy0 + 7), fill=FOOT_SHADOW)

    img44 = render_portrait(layers, 44)
    atlas.alpha_composite(img44, (box44_x + 5, box44_y + 5))

    # Layer count pill above 44px swatch
    fg, bg = SECTION_ACCENTS[accent_key]
    pill_x, pill_y, pill_w, pill_h = box44_x, y + 10, box44_s, 17
    draw.rounded_rectangle(
        (pill_x, pill_y, pill_x + pill_w, pill_y + pill_h),
        radius=4,
        fill=bg,
        outline=fg,
        width=1,
    )
    raw_layers, _ = _unpack_asset(layers)
    draw.text(
        (pill_x + pill_w / 2, pill_y + pill_h / 2),
        f"{len(raw_layers)}L · 44",
        font=fonts["micro"],
        fill=fg,
        anchor="mm",
    )

    # Tiny "66" tag in top-left of 66px swatch
    draw.text(
        (box66_x + 4, box66_y + 3),
        "66",
        font=fonts["micro"],
        fill="#285B32",
        anchor="lt",
    )

    # Asset ID label along the bottom
    label_font = fonts["id_small"] if len(asset_id) > 16 else fonts["id"]
    draw.text(
        (x + card_w / 2, y + card_h - 15),
        asset_id,
        font=label_font,
        fill=TEXT_PRIMARY,
        anchor="mm",
    )


def compute_stats(data: dict) -> dict:
    all_layers = []
    by_cat = {}
    rot_assets = 0
    alpha_assets = 0
    rim_assets = 0
    prims_used = set()
    for cat in ("pet", "token", "food", "perk"):
        cat_counts = []
        for asset in data[cat].values():
            layers, _ = _unpack_asset(asset)
            n = len(layers)
            all_layers.append(n)
            cat_counts.append(n)
            if any(len(l) >= 9 and l[8] != 0 for l in layers):
                rot_assets += 1
            if any(len(l) >= 10 and l[9] != 255 for l in layers):
                alpha_assets += 1
            if any(l[5] == 0xFF and l[6] == 0xFD and l[7] == 0xF5 for l in layers):
                rim_assets += 1
            for l in layers:
                prims_used.add(int(l[0]))
        by_cat[cat] = {
            "count": len(cat_counts),
            "total": sum(cat_counts),
            "min": min(cat_counts),
            "max": max(cat_counts),
            "avg": sum(cat_counts) / len(cat_counts),
        }
    return {
        "total_assets": len(all_layers),
        "total_layers": sum(all_layers),
        "min_layers": min(all_layers),
        "max_layers": max(all_layers),
        "avg_layers": sum(all_layers) / len(all_layers),
        "rot_assets": rot_assets,
        "alpha_assets": alpha_assets,
        "rim_assets": rim_assets,
        "prims_used": sorted(prims_used),
        "by_cat": by_cat,
    }


def build_atlas(data: dict, font_override: Path | None = None) -> tuple[Image.Image, dict]:
    stats = compute_stats(data)
    cols = 10
    card_w, card_h = 160, 118
    gap_x, gap_y = 10, 10
    margin_x, margin_y = 26, 24
    header_h = 92
    section_hdr_h = 30
    section_gap = 16

    # Compute exact canvas height
    total_h = margin_y + header_h + 14
    for _, _, _, ids in SECTIONS:
        rows = (len(ids) + cols - 1) // cols
        total_h += section_hdr_h + 8 + rows * card_h + (rows - 1) * gap_y + section_gap
    total_h += margin_y - section_gap

    total_w = margin_x * 2 + cols * card_w + (cols - 1) * gap_x

    atlas = Image.new("RGBA", (total_w, total_h), BG_CANVAS)
    draw = ImageDraw.Draw(atlas, "RGBA")

    fonts = {
        "title": load_font(24, bold=True, override=font_override),
        "subtitle": load_font(13, bold=False, override=font_override),
        "section": load_font(15, bold=True, override=font_override),
        "id": load_font(12, bold=True, override=font_override),
        "id_small": load_font(10, bold=True, override=font_override),
        "micro": load_font(10, bold=True, override=font_override),
    }

    # Outer board frame
    draw.rounded_rectangle(
        (10, 10, total_w - 10, total_h - 10),
        radius=14,
        fill=BG_PANEL,
        outline=INK,
        width=3,
    )

    # Header banner
    hx0, hy0, hx1, hy1 = margin_x, margin_y, total_w - margin_x, margin_y + header_h
    draw.rounded_rectangle((hx0, hy0, hx1, hy1), radius=10, fill=CARD_PAPER, outline=INK, width=2)
    counts = data["counts"]
    draw.text(
        (hx0 + 18, hy0 + 24),
        f"Turtle Pack · Base Portrait Atlas · {counts['total']} assets · {len(stats['prims_used'])} primitives used",
        font=fonts["title"],
        fill=TEXT_PRIMARY,
        anchor="lm",
    )
    summary = (
        f"Total {counts['total']} assets ({stats['total_layers']:,} layers, avg {stats['avg_layers']:.1f}L, "
        f"range {stats['min_layers']}–{stats['max_layers']}L)  |  "
        f"{counts['pet']} Pets + {counts['rare']} Sloth + {counts['token']} Tokens + "
        f"{counts['food']}+{counts['generated_food']} Foods + {counts['perk']} Perks"
    )
    draw.text(
        (hx0 + 18, hy0 + 52),
        summary,
        font=fonts["subtitle"],
        fill=TEXT_MUTED,
        anchor="lm",
    )
    sub2 = (
        f"Left: 66px on Sunny Meadow (#BDE9A1)  ·  Right: 44px on Warm Wood (#F3CF93)  ·  "
        f"Sticker Rim (#FFFDF5): {stats['rim_assets']}/106  ·  rotZ: {stats['rot_assets']}/106  ·  alpha: {stats['alpha_assets']}/106"
    )
    draw.text(
        (hx0 + 18, hy0 + 74),
        sub2,
        font=fonts["subtitle"],
        fill="#285B32",
        anchor="lm",
    )

    cursor_y = hy1 + 14
    for title, catalog_key, accent_key, ids in SECTIONS:
        fg, bg = SECTION_ACCENTS[accent_key]
        catalog = data[catalog_key]
        sec_layers = [len(_unpack_asset(catalog[aid])[0]) for aid in ids]
        sec_title = f"{title}  —  {min(sec_layers)}–{max(sec_layers)}L (avg {sum(sec_layers)/len(sec_layers):.1f}L)"
        # Section bar
        draw.rounded_rectangle(
            (margin_x, cursor_y, total_w - margin_x, cursor_y + section_hdr_h),
            radius=6,
            fill=bg,
            outline=fg,
            width=2,
        )
        draw.text(
            (margin_x + 12, cursor_y + section_hdr_h / 2),
            sec_title,
            font=fonts["section"],
            fill=fg,
            anchor="lm",
        )
        cursor_y += section_hdr_h + 8

        for idx, asset_id in enumerate(ids):
            row = idx // cols
            col = idx % cols
            cx = margin_x + col * (card_w + gap_x)
            cy = cursor_y + row * (card_h + gap_y)
            draw_card(atlas, draw, cx, cy, card_w, card_h, asset_id, catalog_key, accent_key, catalog[asset_id], fonts)

        rows = (len(ids) + cols - 1) // cols
        cursor_y += rows * card_h + (rows - 1) * gap_y + section_gap

    return atlas.convert("RGB"), stats


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "output",
        nargs="?",
        default="docs/media/turtle-v4-atlas.png",
        type=Path,
        help="Destination PNG path (default: docs/media/turtle-v4-atlas.png)",
    )
    parser.add_argument("--lua", default=None, help="Path to lua5.4 executable")
    parser.add_argument("--font", type=Path, default=None, help="Optional TTF/TTC font override")
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    lua_bin = find_lua54(repo_root, args.lua)
    data = load_art_data(repo_root, lua_bin)
    atlas, stats = build_atlas(data, font_override=args.font)

    output_path = args.output if args.output.is_absolute() else (repo_root / args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(output_path, format="PNG", optimize=True)
    size_bytes = output_path.stat().st_size
    if size_bytes <= 0:
        raise RuntimeError(f"Generated PNG is empty: {output_path}")
    print(
        f"Rendered {data['counts']['total']} Turtle assets to {output_path} "
        f"({atlas.width}x{atlas.height}, {size_bytes:,} bytes)"
    )
    print("STATS_JSON:" + json.dumps(stats))
    return 0


if __name__ == "__main__":
    sys.exit(main())
