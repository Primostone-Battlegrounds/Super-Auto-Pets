"""Render the Turtle Pack v3 106-asset visual verification atlas from art_turtle.lua."""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont


ELLIPSE_IMAGE = 106025
RECTANGLE_IMAGE = 100001
SUPERSAMPLE = 4

# ART_BIBLE.md §2 palette tokens
BG_CANVAS = "#E9AE66"      # Warm wood backdrop
BG_PANEL = "#F5D9A6"       # Warm board surface
CARD_PAPER = "#FFF5DA"     # Card paper
CARD_BORDER = "#754021"    # Warm wood groove
INK = "#1E1512"            # Portrait & UI ink
TEXT_PRIMARY = "#33221A"   # Primary body text
TEXT_MUTED = "#634737"     # Secondary text
MEADOW_BG = "#BDE9A1"      # Sunny meadow / ally lawn (66px slot)
MEADOW_BORDER = "#56B64F"  # Grass edge
WOOD_SLOT_BG = "#F9D08C"   # Warm wood card slot (44px slot)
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

local function encode_layers(layers)
    local parts = {}
    for i = 1, #layers do
        local l = layers[i]
        parts[i] = string.format("[%d,%d,%d,%d,%d,%d,%d,%d]",
            l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8])
    end
    return "[" .. table.concat(parts, ",") .. "]"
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


def render_portrait(layers: list[list[int]], size: int) -> Image.Image:
    hi = size * SUPERSAMPLE
    scale = (size / 44.0) * SUPERSAMPLE
    cx = hi / 2.0
    cy = hi / 2.0
    canvas = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas, "RGBA")
    for image, x, y, w, h, r, g, b in layers:
        px = cx + x * scale
        py = cy - y * scale  # Lua coordinates are Y-up; Pillow is Y-down
        pw = w * scale
        ph = h * scale
        x0 = px - pw / 2.0
        y0 = py - ph / 2.0
        x1 = px + pw / 2.0 - 1.0
        y1 = py + ph / 2.0 - 1.0
        if x1 < x0:
            x1 = x0
        if y1 < y0:
            y1 = y0
        fill = (r, g, b, 255)
        if image == ELLIPSE_IMAGE:
            draw.ellipse((x0, y0, x1, y1), fill=fill)
        elif image == RECTANGLE_IMAGE:
            draw.rectangle((x0, y0, x1, y1), fill=fill)
        else:
            raise ValueError(f"Unsupported primitive image id: {image}")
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
        # Foot shadow (ART_BIBLE.md §2: 60x12 at 66px, #395830 @ 0.34)
        sx0 = box66_x + (box66_s - 56) // 2
        sy0 = box66_y + box66_s - 15
        draw.ellipse((sx0, sy0, sx0 + 56, sy0 + 10), fill=FOOT_SHADOW)

    img66 = render_portrait(layers, 66)
    atlas.alpha_composite(img66, (box66_x + 5, box66_y + 5))

    # Top-right swatch: 44px on warm wood slot (#F9D08C)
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
    draw.text(
        (pill_x + pill_w / 2, pill_y + pill_h / 2),
        f"{len(layers)}L · 44",
        font=fonts["micro"],
        fill=fg,
        anchor="mm",
    )

    # Tiny "66px" tag in top-left of 66px swatch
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


def build_atlas(data: dict, font_override: Path | None = None) -> Image.Image:
    cols = 10
    card_w, card_h = 160, 118
    gap_x, gap_y = 10, 10
    margin_x, margin_y = 26, 24
    header_h = 84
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
        (hx0 + 18, hy0 + 26),
        "Turtle Pack v3 · 106-Asset Native Portrait Atlas (art_turtle.lua)",
        font=fonts["title"],
        fill=TEXT_PRIMARY,
        anchor="lm",
    )
    summary = (
        f"Total {counts['total']} assets: {counts['pet']} Regular Pets (T1–T6) + "
        f"{counts['rare']} Rare (Sloth) + {counts['token']} Summon Tokens + "
        f"{counts['food']} Regular Foods + {counts['generated_food']} Generated Foods + "
        f"{counts['perk']} Perks  |  Left: 66px on Sunny Meadow (#BDE9A1)  ·  Right: 44px on Warm Wood (#F9D08C)"
    )
    draw.text(
        (hx0 + 18, hy0 + 58),
        summary,
        font=fonts["subtitle"],
        fill=TEXT_MUTED,
        anchor="lm",
    )

    cursor_y = hy1 + 14
    for title, catalog_key, accent_key, ids in SECTIONS:
        fg, bg = SECTION_ACCENTS[accent_key]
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
            title,
            font=fonts["section"],
            fill=fg,
            anchor="lm",
        )
        cursor_y += section_hdr_h + 8

        catalog = data[catalog_key]
        for idx, asset_id in enumerate(ids):
            row = idx // cols
            col = idx % cols
            cx = margin_x + col * (card_w + gap_x)
            cy = cursor_y + row * (card_h + gap_y)
            draw_card(atlas, draw, cx, cy, card_w, card_h, asset_id, catalog_key, accent_key, catalog[asset_id], fonts)

        rows = (len(ids) + cols - 1) // cols
        cursor_y += rows * card_h + (rows - 1) * gap_y + section_gap

    return atlas.convert("RGB")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "output",
        nargs="?",
        default="docs/media/turtle-v3-atlas.png",
        type=Path,
        help="Destination PNG path (default: docs/media/turtle-v3-atlas.png)",
    )
    parser.add_argument("--lua", default=None, help="Path to lua5.4 executable")
    parser.add_argument("--font", type=Path, default=None, help="Optional TTF/TTC font override")
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    lua_bin = find_lua54(repo_root, args.lua)
    data = load_art_data(repo_root, lua_bin)
    atlas = build_atlas(data, font_override=args.font)

    output_path = args.output if args.output.is_absolute() else (repo_root / args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(output_path, format="PNG", optimize=True)
    size_bytes = output_path.stat().st_size
    if size_bytes <= 0:
        raise RuntimeError(f"Generated PNG is empty: {output_path}")
    print(
        f"Rendered {data['counts']['total']} Turtle v3 assets to {output_path} "
        f"({atlas.width}x{atlas.height}, {size_bytes:,} bytes)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
