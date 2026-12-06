#!/usr/bin/env python3
"""
Render 3 high-distinction pure-2D visual design directions for Super Auto Pets (Miliastra Turtle Pack v4).
Directly parses the repo's real 44x44 native primitive definitions from src/autopets/art_turtle_*.lua
so every pet, food, and perk matches Miliastra 2D native vector rendering 1:1.
"""

from __future__ import annotations

import json
import os
import re
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[3]
OUT_DIR = Path(__file__).resolve().parent
SRC_AUTOPETS = ROOT / "src" / "autopets"

PALETTE_VARS = {
    "ink": "#1E1512",
    "light": "#FFF9E8",
    "glint": "#FFF9E8",
    "highlight": "#FFF9E8",
    "warm": "#FFE7C0",
}


def parse_color(token: str) -> str:
    token = token.strip()
    if token in PALETTE_VARS:
        return PALETTE_VARS[token]
    if token.startswith("0x") or token.startswith("0X"):
        return "#" + token[2:].zfill(6).upper()
    if token.startswith('"') or token.startswith("'"):
        return token.strip("\"'")
    raise ValueError(f"Unknown color token: {token}")


def parse_lua_portraits(lua_path: Path) -> dict[str, list[tuple[str, int, int, int, int, str]]]:
    text = lua_path.read_text(encoding="utf-8")
    # Remove single-line comments
    text = re.sub(r"--[^\n]*", "", text)
    results: dict[str, list[tuple[str, int, int, int, int, str]]] = {}
    # Match entries like `ant = portrait { ... }` or `apple = { ... }`
    entry_re = re.compile(r"\b([a-z0-9_]+)\s*=\s*(?:portrait\s*)?\{([^{}]*)\}", re.S)
    shape_re = re.compile(r"\b([ER])\s*\(\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*([0-9A-Za-z_#\"']+)\s*\)")
    for m in entry_re.finditer(text):
        name, body = m.group(1), m.group(2)
        shapes = []
        for sm in shape_re.finditer(body):
            kind = sm.group(1)
            x, y, w, h = int(sm.group(2)), int(sm.group(3)), int(sm.group(4)), int(sm.group(5))
            color = parse_color(sm.group(6))
            shapes.append((kind, x, y, w, h, color))
        if len(shapes) >= 6:
            results[name] = shapes
    return results


def load_all_art() -> dict[str, dict[str, list]]:
    pets = {}
    pets.update(parse_lua_portraits(SRC_AUTOPETS / "art_turtle_t1_t3.lua"))
    pets.update(parse_lua_portraits(SRC_AUTOPETS / "art_turtle_t4_t6.lua"))

    items_text = (SRC_AUTOPETS / "art_turtle_items.lua").read_text(encoding="utf-8")
    items_text = re.sub(r"--[^\n]*", "", items_text)
    perk_split = items_text.split("local perk =")
    food_block = perk_split[0]
    perk_block = perk_split[1] if len(perk_split) > 1 else ""

    def parse_block(block: str):
        out = {}
        entry_re = re.compile(r"\b([a-z0-9_]+)\s*=\s*\{([^{}]*)\}", re.S)
        shape_re = re.compile(r"\b([ER])\s*\(\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*([0-9A-Za-z_#\"']+)\s*\)")
        for m in entry_re.finditer(block):
            name, body = m.group(1), m.group(2)
            shapes = []
            for sm in shape_re.finditer(body):
                shapes.append((sm.group(1), int(sm.group(2)), int(sm.group(3)), int(sm.group(4)), int(sm.group(5)), parse_color(sm.group(6))))
            if len(shapes) >= 6:
                out[name] = shapes
        return out

    return {
        "pet": pets,
        "food": parse_block(food_block),
        "perk": parse_block(perk_block),
    }


def render_portrait_svg(
    shapes: list,
    size: int,
    flip_x: bool = False,
    sticker_outline: bool = False,
    shadow: bool = True,
) -> str:
    """Render a 44x44 Y-up native portrait as crisp inline SVG."""
    elems = []
    halo_elems = []
    for kind, x, y, w, h, color in shapes:
        cx = 22 + x
        cy = 22 - y
        if kind == "E":
            elems.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{w/2:.2f}" ry="{h/2:.2f}" fill="{color}"/>')
            if sticker_outline:
                halo_elems.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{w/2 + 2.4:.2f}" ry="{h/2 + 2.4:.2f}" fill="#FFFFFF"/>')
        else:
            rx = cx - w / 2
            ry = cy - h / 2
            elems.append(f'<rect x="{rx:.2f}" y="{ry:.2f}" width="{w}" height="{h}" rx="0.6" fill="{color}"/>')
            if sticker_outline:
                halo_elems.append(f'<rect x="{rx - 2.2:.2f}" y="{ry - 2.2:.2f}" width="{w + 4.4:.2f}" height="{h + 4.4:.2f}" rx="2.4" fill="#FFFFFF"/>')

    transform = 'transform="translate(44,0) scale(-1,1)"' if flip_x else ""
    filt = 'style="filter: drop-shadow(0 3px 0 rgba(30,21,18,0.22));"' if shadow else ""
    halo_group = f'<g {transform}>{"".join(halo_elems)}</g>' if sticker_outline else ""
    return (
        f'<svg width="{size}" height="{size}" viewBox="-4 -4 52 52" {filt} xmlns="http://www.w3.org/2000/svg">'
        f'{halo_group}'
        f'<g {transform}>{"".join(elems)}</g>'
        f'</svg>'
    )


# ─────────────────────────────────────────────────────────────────────────────
# ICON SVG HELPERS (Matching Miliastra 2D Native Icons: 102035, 102018, 102004, etc.)
# ─────────────────────────────────────────────────────────────────────────────

def icon_coin(size=26):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 32 32">
      <circle cx="16" cy="16" r="14" fill="#2A190E"/>
      <circle cx="16" cy="16" r="11.5" fill="#FFC93C"/>
      <circle cx="16" cy="16" r="8.2" fill="#F29E1E"/>
      <circle cx="14.5" cy="14" r="7.5" fill="#FFD95E"/>
      <text x="16" y="21.5" text-anchor="middle" font-size="14" font-weight="900" fill="#783F0A" font-family="Microsoft YaHei">¥</text>
    </svg>'''

def icon_heart(size=26, fill="#E8334A"):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 32 32">
      <path d="M16 28.5 C16 28.5 3 20 3 11.2 C3 6.2 7 3 11.4 3 C14 3 15.6 4.5 16 5.8 C16.4 4.5 18 3 20.6 3 C25 3 29 6.2 29 11.2 C29 20 16 28.5 16 28.5 Z" fill="{fill}" stroke="#231410" stroke-width="2.6" stroke-linejoin="round"/>
      <ellipse cx="10.5" cy="10" rx="2.6" ry="1.6" transform="rotate(-30 10.5 10)" fill="#FF9AA8" opacity="0.8"/>
    </svg>'''

def icon_trophy(size=26):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 32 32">
      <path d="M9 6 H23 V14 C23 18.5 19.8 21.5 16 21.5 C12.2 21.5 9 18.5 9 14 Z" fill="#FFC83D" stroke="#231410" stroke-width="2.4" stroke-linejoin="round"/>
      <path d="M9 9 H5 C5 14 7 16 9.5 16 M23 9 H27 C27 14 25 16 22.5 16" fill="none" stroke="#231410" stroke-width="2.4" stroke-linecap="round"/>
      <rect x="14" y="21" width="4" height="4.5" fill="#E3971E" stroke="#231410" stroke-width="2"/>
      <rect x="10" y="25" width="12" height="4" rx="1.5" fill="#FFC83D" stroke="#231410" stroke-width="2"/>
    </svg>'''

def icon_hourglass(size=26):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 32 32">
      <rect x="7" y="4" width="18" height="3.5" rx="1.5" fill="#9E6235" stroke="#231410" stroke-width="2"/>
      <rect x="7" y="24.5" width="18" height="3.5" rx="1.5" fill="#9E6235" stroke="#231410" stroke-width="2"/>
      <path d="M9.5 7.5 H22.5 L17.5 16 L22.5 24.5 H9.5 L14.5 16 Z" fill="#DDF5FF" stroke="#231410" stroke-width="2.2" stroke-linejoin="round"/>
      <path d="M12 10 H20 L16 14.5 Z" fill="#F6B93B"/>
      <path d="M12.5 23 H19.5 L16 19 Z" fill="#F6B93B"/>
    </svg>'''

def icon_snowflake(size=20):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 24 24">
      <g stroke="#E6FAFF" stroke-width="2.3" stroke-linecap="round">
        <line x1="12" y1="2.5" x2="12" y2="21.5"/>
        <line x1="3.8" y1="7.2" x2="20.2" y2="16.8"/>
        <line x1="20.2" y1="7.2" x2="3.8" y2="16.8"/>
      </g>
      <circle cx="12" cy="12" r="3" fill="#46B8F0" stroke="#E6FAFF" stroke-width="1.8"/>
    </svg>'''

def icon_die(tier: int, size=24):
    pips_map = {
        1: [(12, 12)],
        2: [(7.5, 7.5), (16.5, 16.5)],
        3: [(7.2, 7.2), (12, 12), (16.8, 16.8)],
        4: [(7.5, 7.5), (16.5, 7.5), (7.5, 16.5), (16.5, 16.5)],
        5: [(7.2, 7.2), (16.8, 7.2), (12, 12), (7.2, 16.8), (16.8, 16.8)],
        6: [(7.5, 6.8), (16.5, 6.8), (7.5, 12), (16.5, 12), (7.5, 17.2), (16.5, 17.2)],
    }
    pips = "".join(f'<circle cx="{cx}" cy="{cy}" r="2.1" fill="#231410"/>' for cx, cy in pips_map.get(tier, pips_map[1]))
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 24 24">
      <rect x="2" y="2" width="20" height="20" rx="5" fill="#FFFDF7" stroke="#231410" stroke-width="2.4"/>
      {pips}
    </svg>'''

def icon_book(size=24, color="#FFFFFF"):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none">
      <path d="M4 5.5 C4 4.4 4.9 3.5 6 3.5 H11 C12.1 3.5 13 4.4 13 5.5 V20 C13 19.2 12 18.5 10.5 18.5 H5.5 C4.7 18.5 4 17.8 4 17 Z" fill="{color}" opacity="0.92"/>
      <path d="M20 5.5 C20 4.4 19.1 3.5 18 3.5 H13 C11.9 3.5 11 4.4 11 5.5 V20 C11 19.2 12 18.5 13.5 18.5 H18.5 C19.3 18.5 20 17.8 20 17 Z" fill="{color}" opacity="0.72"/>
      <line x1="12" y1="4.5" x2="12" y2="19.5" stroke="#231410" stroke-width="1.8"/>
    </svg>'''

def icon_menu(size=24, color="#FFFFFF"):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 24 24">
      <rect x="4" y="5.5" width="16" height="3" rx="1.5" fill="{color}"/>
      <rect x="4" y="10.5" width="16" height="3" rx="1.5" fill="{color}"/>
      <rect x="4" y="15.5" width="16" height="3" rx="1.5" fill="{color}"/>
    </svg>'''

def icon_swords(size=22, color="#FFFFFF"):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none">
      <path d="M5 19 L17 7 M14 6 L18 6 L18 10 M19 19 L7 7 M10 6 L6 6 L6 10" stroke="{color}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>
    </svg>'''

def icon_dice_roll(size=22, color="#FFFFFF"):
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 24 24">
      <rect x="3" y="3" width="18" height="18" rx="4.5" fill="{color}" opacity="0.95"/>
      <circle cx="8.5" cy="8.5" r="1.9" fill="#231410"/>
      <circle cx="15.5" cy="8.5" r="1.9" fill="#231410"/>
      <circle cx="12" cy="12" r="1.9" fill="#231410"/>
      <circle cx="8.5" cy="15.5" r="1.9" fill="#231410"/>
      <circle cx="15.5" cy="15.5" r="1.9" fill="#231410"/>
    </svg>'''


# ─────────────────────────────────────────────────────────────────────────────
# STAT BADGES & LEVEL BARS (Customizable per Direction A / B / C)
# ─────────────────────────────────────────────────────────────────────────────

def render_stat_badges(atk: int, hp: int, direction: str, compact: bool = False) -> str:
    h = 34 if not compact else 30
    w = 46 if not compact else 41
    fs = 19 if not compact else 16
    if direction == "A":
        # Classic SAP-inspired bold golden sword-shield & vivid crimson heart with thick white-edged dark ink
        return f'''<div class="stat-row">
          <div class="badge-svg" style="width:{w}px;height:{h}px;">
            <svg width="{w}" height="{h}" viewBox="0 0 48 38">
              <path d="M24 3 L42 9 L39 26 L24 35 L9 26 L6 9 Z" fill="#FFB938" stroke="#22140E" stroke-width="3.2" stroke-linejoin="round"/>
              <path d="M11 11 L24 6.5 L37 11 L35.5 16 L12.5 16 Z" fill="#FFE084" opacity="0.65"/>
              <text x="24" y="25.5" text-anchor="middle" font-size="{fs}" font-weight="900" fill="#FFFFFF" stroke="#22140E" stroke-width="4.2" paint-order="stroke fill" font-family="Microsoft YaHei">{atk}</text>
            </svg>
          </div>
          <div class="badge-svg" style="width:{w}px;height:{h}px;">
            <svg width="{w}" height="{h}" viewBox="0 0 48 38">
              <path d="M24 35 C24 35 5 24 5 13 C5 6.8 10 3 15.8 3 C19.5 3 22.3 5 24 7.6 C25.7 5 28.5 3 32.2 3 C38 3 43 6.8 43 13 C43 24 24 35 24 35 Z" fill="#E3324C" stroke="#22140E" stroke-width="3.2" stroke-linejoin="round"/>
              <ellipse cx="14.5" cy="11" rx="4" ry="2.2" transform="rotate(-24 14.5 11)" fill="#FF92A4" opacity="0.6"/>
              <text x="24" y="24.5" text-anchor="middle" font-size="{fs}" font-weight="900" fill="#FFFFFF" stroke="#22140E" stroke-width="4.2" paint-order="stroke fill" font-family="Microsoft YaHei">{hp}</text>
            </svg>
          </div>
        </div>'''
    elif direction == "B":
        # Carved Brass-rimmed Shield & Ruby-Wax Heart Medallion (Cozy Tabletop Woodland)
        return f'''<div class="stat-row">
          <div class="badge-svg" style="width:{w}px;height:{h}px;">
            <svg width="{w}" height="{h}" viewBox="0 0 48 38">
              <rect x="3" y="3" width="42" height="32" rx="10" fill="#4B2814"/>
              <rect x="5" y="4.5" width="38" height="27" rx="8" fill="#EBA634"/>
              <rect x="7" y="6" width="34" height="9" rx="4" fill="#FFD97D" opacity="0.55"/>
              <text x="24" y="24.5" text-anchor="middle" font-size="{fs}" font-weight="900" fill="#3B1A08" font-family="Microsoft YaHei">{atk}</text>
            </svg>
          </div>
          <div class="badge-svg" style="width:{w}px;height:{h}px;">
            <svg width="{w}" height="{h}" viewBox="0 0 48 38">
              <rect x="3" y="3" width="42" height="32" rx="10" fill="#4B2814"/>
              <rect x="5" y="4.5" width="38" height="27" rx="8" fill="#C9334B"/>
              <rect x="7" y="6" width="34" height="9" rx="4" fill="#F27285" opacity="0.45"/>
              <text x="24" y="24.5" text-anchor="middle" font-size="{fs}" font-weight="900" fill="#FFF9EE" font-family="Microsoft YaHei">{hp}</text>
            </svg>
          </div>
        </div>'''
    else:
        # Direction C: Sticker-outlined Glossy Amber Star-Badge & Cherry Heart
        return f'''<div class="stat-row">
          <div class="badge-svg" style="width:{w+4}px;height:{h+2}px;">
            <svg width="{w+4}" height="{h+2}" viewBox="0 0 52 40">
              <path d="M26 2 L46 10 L42 29 L26 38 L10 29 L6 10 Z" fill="#FFFFFF"/>
              <path d="M26 5 L42.5 11.5 L39 27.5 L26 35 L13 27.5 L9.5 11.5 Z" fill="#FFA927" stroke="#24151C" stroke-width="2.6" stroke-linejoin="round"/>
              <ellipse cx="26" cy="11.5" rx="11" ry="3.2" fill="#FFE68C" opacity="0.7"/>
              <text x="26" y="26.5" text-anchor="middle" font-size="{fs}" font-weight="900" fill="#FFFFFF" stroke="#24151C" stroke-width="4" paint-order="stroke fill" font-family="Microsoft YaHei">{atk}</text>
            </svg>
          </div>
          <div class="badge-svg" style="width:{w+4}px;height:{h+2}px;">
            <svg width="{w+4}" height="{h+2}" viewBox="0 0 52 40">
              <path d="M26 38 C26 38 4 26 4 14 C4 6.5 10 2 16.8 2 C21 2 24 4.5 26 7.5 C28 4.5 31 2 35.2 2 C42 2 48 6.5 48 14 C48 26 26 38 26 38 Z" fill="#FFFFFF"/>
              <path d="M26 34.8 C26 34.8 7.5 24.4 7.5 14 C7.5 8.5 12 5 16.8 5 C20.2 5 23.2 7 26 10.2 C28.8 7 31.8 5 35.2 5 C40 5 44.5 8.5 44.5 14 C44.5 24.4 26 34.8 26 34.8 Z" fill="#FF3E6C" stroke="#24151C" stroke-width="2.6" stroke-linejoin="round"/>
              <ellipse cx="16.5" cy="12" rx="4.2" ry="2.2" transform="rotate(-24 16.5 12)" fill="#FFB3C6" opacity="0.75"/>
              <text x="26" y="25.5" text-anchor="middle" font-size="{fs}" font-weight="900" fill="#FFFFFF" stroke="#24151C" stroke-width="4" paint-order="stroke fill" font-family="Microsoft YaHei">{hp}</text>
            </svg>
          </div>
        </div>'''


def render_lv_bar(lv: int, xp: int, direction: str, compact: bool = False) -> str:
    """Crisp Lv + XP segments hovering above a pet (never colliding with portrait)."""
    max_seg = 2 if lv == 1 else (3 if lv == 2 else 3)
    filled = xp if lv < 3 else 3
    seg_w = 13 if not compact else 11
    seg_h = 7 if not compact else 6
    segs = []
    for i in range(max_seg):
        on = i < filled
        fill = "#FFC83D" if on else ("#523828" if direction != "C" else "#6E5573")
        segs.append(f'<span class="xp-seg" style="width:{seg_w}px;height:{seg_h}px;background:{fill};"></span>')
    cls = f"lv-badge lv-{direction.lower()}" + (" compact" if compact else "")
    return f'<div class="{cls}"><span class="lv-txt">Lv{lv}</span><div class="xp-track">{"".join(segs)}</div></div>'


# ─────────────────────────────────────────────────────────────────────────────
# SCENIC PURE-2D BACKGROUNDS (100% Miliastra-Feasible Geometric Layering)
# ─────────────────────────────────────────────────────────────────────────────

def bg_shop_svg(direction: str, w: int, h: int) -> str:
    if direction == "A":
        # Direction A: Sunlit Storybook Meadow (Cerulean sky, layered mountain ridges, lush hedges, dual warm sand paths)
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="skyA" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#4EBDF7"/>
              <stop offset="55%" stop-color="#9BE3FF"/>
              <stop offset="100%" stop-color="#DCF6FF"/>
            </linearGradient>
            <linearGradient id="grassA" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#69C441"/>
              <stop offset="100%" stop-color="#489E2E"/>
            </linearGradient>
          </defs>
          <rect width="{w}" height="{h}" fill="url(#skyA)"/>
          <!-- Soft Warm Sun -->
          <circle cx="{w*0.14}" cy="{h*0.17}" r="{h*0.13}" fill="#FFE88A" opacity="0.28"/>
          <circle cx="{w*0.14}" cy="{h*0.17}" r="{h*0.072}" fill="#FFF2A8" opacity="0.85"/>
          <!-- Puffy Clouds (106025 ellipses) -->
          <g fill="#FFFFFF" opacity="0.88">
            <ellipse cx="{w*0.24}" cy="{h*0.14}" rx="{w*0.055}" ry="{h*0.036}"/>
            <ellipse cx="{w*0.28}" cy="{h*0.13}" rx="{w*0.045}" ry="{h*0.045}"/>
            <ellipse cx="{w*0.32}" cy="{h*0.145}" rx="{w*0.04}" ry="{h*0.03}"/>
            <ellipse cx="{w*0.58}" cy="{h*0.11}" rx="{w*0.06}" ry="{h*0.035}"/>
            <ellipse cx="{w*0.62}" cy="{h*0.095}" rx="{w*0.045}" ry="{h*0.042}"/>
            <ellipse cx="{w*0.86}" cy="{h*0.15}" rx="{w*0.055}" ry="{h*0.035}"/>
          </g>
          <!-- Distant Blue-Teal Mountains -->
          <polygon points="0,{h*0.33} {w*0.12},{h*0.16} {w*0.25},{h*0.33}" fill="#62B7D9"/>
          <polygon points="{w*0.16},{h*0.33} {w*0.33},{h*0.13} {w*0.49},{h*0.33}" fill="#53A7CC"/>
          <polygon points="{w*0.41},{h*0.33} {w*0.58},{h*0.15} {w*0.74},{h*0.33}" fill="#62B7D9"/>
          <polygon points="{w*0.66},{h*0.33} {w*0.84},{h*0.14} {w},{h*0.33}" fill="#4E9FC4"/>
          <!-- Mid-distance Tree Canopy Hills -->
          <g fill="#3E9C6F" opacity="0.82">
            <ellipse cx="{w*0.07}" cy="{h*0.31}" rx="{w*0.12}" ry="{h*0.085}"/>
            <ellipse cx="{w*0.23}" cy="{h*0.29}" rx="{w*0.14}" ry="{h*0.095}"/>
            <ellipse cx="{w*0.44}" cy="{h*0.31}" rx="{w*0.15}" ry="{h*0.085}"/>
            <ellipse cx="{w*0.65}" cy="{h*0.28}" rx="{w*0.16}" ry="{h*0.095}"/>
            <ellipse cx="{w*0.89}" cy="{h*0.30}" rx="{w*0.16}" ry="{h*0.09}"/>
          </g>
          <!-- Foreground Lush Bush Line -->
          <g fill="#2C8C38">
            <ellipse cx="{w*0.05}" cy="{h*0.35}" rx="{w*0.09}" ry="{h*0.07}"/>
            <ellipse cx="{w*0.18}" cy="{h*0.34}" rx="{w*0.10}" ry="{h*0.075}"/>
            <ellipse cx="{w*0.34}" cy="{h*0.35}" rx="{w*0.11}" ry="{h*0.068}"/>
            <ellipse cx="{w*0.52}" cy="{h*0.34}" rx="{w*0.12}" ry="{h*0.072}"/>
            <ellipse cx="{w*0.71}" cy="{h*0.35}" rx="{w*0.12}" ry="{h*0.07}"/>
            <ellipse cx="{w*0.91}" cy="{h*0.34}" rx="{w*0.13}" ry="{h*0.075}"/>
          </g>
          <!-- Main Meadow Ground -->
          <rect x="0" y="{h*0.34}" width="{w}" height="{h*0.66}" fill="url(#grassA)"/>
          <!-- Soft Grass Tuft Highlights -->
          <g fill="#7AD450" opacity="0.6">
            <ellipse cx="{w*0.14}" cy="{h*0.53}" rx="{w*0.09}" ry="{h*0.018}"/>
            <ellipse cx="{w*0.52}" cy="{h*0.54}" rx="{w*0.11}" ry="{h*0.02}"/>
            <ellipse cx="{w*0.84}" cy="{h*0.53}" rx="{w*0.09}" ry="{h*0.018}"/>
          </g>
          <!-- Upper Sand Path (Team Row) -->
          <rect x="0" y="{h*0.395}" width="{w}" height="{h*0.115}" fill="#E6BC5A"/>
          <rect x="0" y="{h*0.395}" width="{w}" height="{h*0.014}" fill="#C89A3B"/>
          <rect x="0" y="{h*0.498}" width="{w}" height="{h*0.014}" fill="#F3D27C"/>
          <!-- Lower Sand Path (Shop Row) -->
          <rect x="0" y="{h*0.665}" width="{w}" height="{h*0.12}" fill="#E6BC5A"/>
          <rect x="0" y="{h*0.665}" width="{w}" height="{h*0.014}" fill="#C89A3B"/>
          <rect x="0" y="{h*0.772}" width="{w}" height="{h*0.014}" fill="#F3D27C"/>
          <!-- Bottom Dark Foliage Rim (grounds bottom buttons naturally) -->
          <rect x="0" y="{h*0.845}" width="{w}" height="{h*0.155}" fill="#2D752A"/>
          <g fill="#368831">
            <ellipse cx="{w*0.08}" cy="{h*0.85}" rx="{w*0.11}" ry="{h*0.042}"/>
            <ellipse cx="{w*0.26}" cy="{h*0.86}" rx="{w*0.12}" ry="{h*0.038}"/>
            <ellipse cx="{w*0.47}" cy="{h*0.85}" rx="{w*0.13}" ry="{h*0.042}"/>
            <ellipse cx="{w*0.69}" cy="{h*0.86}" rx="{w*0.13}" ry="{h*0.038}"/>
            <ellipse cx="{w*0.91}" cy="{h*0.85}" rx="{w*0.13}" ry="{h*0.044}"/>
          </g>
        </svg>'''
    elif direction == "B":
        # Direction B: Cozy Tabletop Woodland (Warm sunlit pine clearing above + sculpted Walnut & Honey-Oak Workbench Tray below)
        tray_y = int(h * 0.565)
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="skyB" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#8FD8EA"/>
              <stop offset="52%" stop-color="#D7F4F2"/>
              <stop offset="100%" stop-color="#FFF5D6"/>
            </linearGradient>
            <linearGradient id="lawnB" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#9BD66A"/>
              <stop offset="100%" stop-color="#6EB047"/>
            </linearGradient>
            <linearGradient id="oakB" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#D59252"/>
              <stop offset="45%" stop-color="#BE793C"/>
              <stop offset="100%" stop-color="#985927"/>
            </linearGradient>
          </defs>
          <rect width="{w}" height="{h}" fill="url(#skyB)"/>
          <!-- Golden Morning Sun & Warm Ray -->
          <circle cx="{w*0.21}" cy="{h*0.16}" r="{h*0.15}" fill="#FFE49E" opacity="0.34"/>
          <circle cx="{w*0.21}" cy="{h*0.16}" r="{h*0.068}" fill="#FFF6C9"/>
          <!-- Soft Warm Clouds -->
          <g fill="#FFFDF4" opacity="0.88">
            <ellipse cx="{w*0.42}" cy="{h*0.12}" rx="{w*0.065}" ry="{h*0.032}"/>
            <ellipse cx="{w*0.47}" cy="{h*0.105}" rx="{w*0.045}" ry="{h*0.038}"/>
            <ellipse cx="{w*0.77}" cy="{h*0.14}" rx="{w*0.055}" ry="{h*0.03}"/>
          </g>
          <!-- Soft Sage Woodland Hills -->
          <ellipse cx="{w*0.18}" cy="{h*0.35}" rx="{w*0.30}" ry="{h*0.14}" fill="#90CA83"/>
          <ellipse cx="{w*0.58}" cy="{h*0.36}" rx="{w*0.36}" ry="{h*0.15}" fill="#7EBD72"/>
          <ellipse cx="{w*0.92}" cy="{h*0.34}" rx="{w*0.26}" ry="{h*0.14}" fill="#8BC47D"/>
          <!-- Side Pine Silhouettes (framed gently at far wings so center stays super clean) -->
          <g fill="#3E7C4E">
            <polygon points="{w*0.02},{h*0.38} {w*0.055},{h*0.19} {w*0.09},{h*0.38}"/>
            <polygon points="{w*0.07},{h*0.38} {w*0.10},{h*0.24} {w*0.13},{h*0.38}"/>
            <polygon points="{w*0.91},{h*0.38} {w*0.945},{h*0.20} {w*0.98},{h*0.38}"/>
          </g>
          <!-- Sunlit Meadow Clearing for Player Team -->
          <rect x="0" y="{h*0.34}" width="{w}" height="{h*0.24}" fill="url(#lawnB)"/>
          <ellipse cx="{w*0.43}" cy="{h*0.455}" rx="{w*0.39}" ry="{h*0.088}" fill="#C2E88D" opacity="0.72"/>
          <!-- Sculpted Walnut & Honey-Oak Tabletop Shop Tray -->
          <!-- Top Walnut Shadow Lip -->
          <rect x="0" y="{tray_y - 8}" width="{w}" height="14" fill="#4E2813"/>
          <!-- Top Highlighted Oak Bevel -->
          <rect x="0" y="{tray_y}" width="{w}" height="10" fill="#F0BE78"/>
          <!-- Main Oak Tabletop Body -->
          <rect x="0" y="{tray_y + 10}" width="{w}" height="{h - tray_y - 10}" fill="url(#oakB)"/>
          <!-- Subtle Horizontal Wood Plank Seams (Miliastra 100001 lines) -->
          <rect x="0" y="{tray_y + int(h*0.13)}" width="{w}" height="3" fill="#8D5122" opacity="0.38"/>
          <rect x="0" y="{tray_y + int(h*0.26)}" width="{w}" height="3" fill="#8D5122" opacity="0.45"/>
          <!-- Dark Walnut Bottom Trim Bar -->
          <rect x="0" y="{h - int(h*0.145)}" width="{w}" height="{int(h*0.145)}" fill="#65361B"/>
          <rect x="0" y="{h - int(h*0.145)}" width="{w}" height="4" fill="#46220E"/>
          <rect x="0" y="{h - int(h*0.145) + 4}" width="{w}" height="3" fill="#8C522B" opacity="0.65"/>
        </svg>'''
    else:
        # Direction C: Vibrant Paper-Cut Storybook (Layered pastel-vivid paper hills with crisp paper-edge highlights & soft shadows)
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="skyC" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#66C2FF"/>
              <stop offset="60%" stop-color="#B8E9FF"/>
              <stop offset="100%" stop-color="#FFF5DE"/>
            </linearGradient>
            <filter id="paperShadow" x="-10%" y="-10%" width="120%" height="130%">
              <feDropShadow dx="0" dy="-5" stdDeviation="6" flood-color="#1E3548" flood-opacity="0.16"/>
            </filter>
          </defs>
          <rect width="{w}" height="{h}" fill="url(#skyC)"/>
          <!-- Concentric Butter-Yellow Paper Sun -->
          <circle cx="{w*0.12}" cy="{h*0.16}" r="{h*0.14}" fill="#FFE99B" opacity="0.32"/>
          <circle cx="{w*0.12}" cy="{h*0.16}" r="{h*0.095}" fill="#FFE073" opacity="0.55"/>
          <circle cx="{w*0.12}" cy="{h*0.16}" r="{h*0.058}" fill="#FFF5B8"/>
          <!-- Crisp Paper-Cut Clouds -->
          <g fill="#FFFFFF" filter="url(#paperShadow)">
            <rect x="{w*0.24}" y="{h*0.10}" width="{w*0.12}" height="{h*0.044}" rx="{h*0.022}"/>
            <circle cx="{w*0.28}" cy="{h*0.098}" r="{h*0.032}"/>
            <circle cx="{w*0.325}" cy="{h*0.104}" r="{h*0.026}"/>
            <rect x="{w*0.64}" y="{h*0.09}" width="{w*0.11}" height="{h*0.04}" rx="{h*0.02}"/>
            <circle cx="{w*0.68}" cy="{h*0.088}" r="{h*0.028}"/>
          </g>
          <!-- Layer 1: Distant Mint-Teal Paper Hill -->
          <path d="M0,{h*0.33} Q{w*0.25},{h*0.20} {w*0.52},{h*0.30} T{w},{h*0.25} L{w},{h} L0,{h} Z" fill="#77D4C5" filter="url(#paperShadow)"/>
          <path d="M0,{h*0.33} Q{w*0.25},{h*0.20} {w*0.52},{h*0.30} T{w},{h*0.25}" fill="none" stroke="#B7F2E8" stroke-width="4"/>
          <!-- Layer 2: Mid Spring-Lime Paper Hill (Team Meadow) -->
          <path d="M0,{h*0.36} Q{w*0.30},{h*0.31} {w*0.62},{h*0.36} T{w},{h*0.33} L{w},{h} L0,{h} Z" fill="#82DC64" filter="url(#paperShadow)"/>
          <path d="M0,{h*0.36} Q{w*0.30},{h*0.31} {w*0.62},{h*0.36} T{w},{h*0.33}" fill="none" stroke="#C4F6A6" stroke-width="5"/>
          <!-- Layer 3: Warm Cream-Apricot Paper Strip for Shop Shelf -->
          <path d="M0,{h*0.575} Q{w*0.5},{h*0.555} {w},{h*0.575} L{w},{h} L0,{h} Z" fill="#FFF1CE" filter="url(#paperShadow)"/>
          <path d="M0,{h*0.575} Q{w*0.5},{h*0.555} {w},{h*0.575}" fill="none" stroke="#FFFFFF" stroke-width="5"/>
          <!-- Subtle polka-dot paper craft texture on cream shelf -->
          <g fill="#F2D79B" opacity="0.45">
            <circle cx="{w*0.08}" cy="{h*0.65}" r="5"/><circle cx="{w*0.18}" cy="{h*0.79}" r="5"/>
            <circle cx="{w*0.36}" cy="{h*0.62}" r="4"/><circle cx="{w*0.54}" cy="{h*0.80}" r="5"/>
            <circle cx="{w*0.76}" cy="{h*0.63}" r="5"/><circle cx="{w*0.92}" cy="{h*0.76}" r="5"/>
          </g>
          <!-- Layer 4: Bottom Deep Berry-Plum Storybook Dock -->
          <rect x="0" y="{h*0.855}" width="{w}" height="{h*0.145}" fill="#352B4A"/>
          <rect x="0" y="{h*0.855}" width="{w}" height="5" fill="#524570"/>
        </svg>'''


def bg_battle_svg(direction: str, w: int, h: int) -> str:
    mid = w // 2
    if direction == "A":
        # Left: Sunny Emerald Meadow | Right: Misty Slate Alpine Canyon (homage to Steam SAP)
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="bSkyAL" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#3FB5F5"/><stop offset="100%" stop-color="#BBEBFF"/></linearGradient>
            <linearGradient id="bSkyAR" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#6F95B8"/><stop offset="100%" stop-color="#C8DAE8"/></linearGradient>
            <clipPath id="clipAL"><rect x="0" y="0" width="{mid}" height="{h}"/></clipPath>
            <clipPath id="clipAR"><rect x="{mid}" y="0" width="{mid}" height="{h}"/></clipPath>
          </defs>
          <!-- Left Half -->
          <g clip-path="url(#clipAL)">
            <rect x="0" y="0" width="{mid}" height="{h}" fill="url(#bSkyAL)"/>
            <circle cx="{w*0.12}" cy="{h*0.21}" r="{h*0.09}" fill="#FFE88A" opacity="0.28"/>
            <circle cx="{w*0.12}" cy="{h*0.21}" r="{h*0.052}" fill="#FFF2A8"/>
            <ellipse cx="{w*0.22}" cy="{h*0.23}" rx="{w*0.07}" ry="{h*0.04}" fill="#FFFFFF" opacity="0.88"/>
            <ellipse cx="{w*0.40}" cy="{h*0.19}" rx="{w*0.06}" ry="{h*0.036}" fill="#FFFFFF" opacity="0.82"/>
            <polygon points="0,{h*0.45} {w*0.14},{h*0.24} {w*0.30},{h*0.45}" fill="#5AB2D4"/>
            <polygon points="{w*0.20},{h*0.45} {w*0.39},{h*0.21} {w*0.54},{h*0.45}" fill="#4A9EC2"/>
            <ellipse cx="{w*0.12}" cy="{h*0.46}" rx="{w*0.15}" ry="{h*0.09}" fill="#2F9444"/>
            <ellipse cx="{w*0.35}" cy="{h*0.45}" rx="{w*0.17}" ry="{h*0.095}" fill="#28853D"/>
            <rect x="0" y="{h*0.46}" width="{mid}" height="{h*0.54}" fill="#5AB83A"/>
            <rect x="0" y="{h*0.55}" width="{mid}" height="{h*0.18}" fill="#E6BC5A"/>
            <rect x="0" y="{h*0.55}" width="{mid}" height="{h*0.014}" fill="#C79938"/>
            <rect x="0" y="{h*0.72}" width="{mid}" height="{h*0.014}" fill="#F3D27C"/>
            <rect x="0" y="{h*0.84}" width="{mid}" height="{h*0.16}" fill="#3D8E2B"/>
          </g>
          <!-- Right Half -->
          <g clip-path="url(#clipAR)">
            <rect x="{mid}" y="0" width="{mid}" height="{h}" fill="url(#bSkyAR)"/>
            <ellipse cx="{w*0.72}" cy="{h*0.22}" rx="{w*0.08}" ry="{h*0.042}" fill="#E6EFF7" opacity="0.78"/>
            <ellipse cx="{w*0.88}" cy="{h*0.17}" rx="{w*0.06}" ry="{h*0.034}" fill="#E6EFF7" opacity="0.65"/>
            <polygon points="{mid},{h*0.46} {w*0.64},{h*0.21} {w*0.79},{h*0.46}" fill="#647B92"/>
            <polygon points="{w*0.71},{h*0.46} {w*0.89},{h*0.19} {w*1.04},{h*0.46}" fill="#53687E"/>
            <polygon points="{w*0.56},{h*0.50} {w*0.65},{h*0.33} {w*0.74},{h*0.50}" fill="#565252"/>
            <polygon points="{w*0.77},{h*0.50} {w*0.87},{h*0.35} {w*0.97},{h*0.50}" fill="#4A4748"/>
            <rect x="{mid}" y="{h*0.46}" width="{mid}" height="{h*0.54}" fill="#858380"/>
            <rect x="{mid}" y="{h*0.55}" width="{mid}" height="{h*0.18}" fill="#ABA398"/>
            <rect x="{mid}" y="{h*0.55}" width="{mid}" height="{h*0.014}" fill="#6D6965"/>
            <rect x="{mid}" y="{h*0.72}" width="{mid}" height="{h*0.014}" fill="#C7BFB4"/>
            <rect x="{mid}" y="{h*0.84}" width="{mid}" height="{h*0.16}" fill="#676462"/>
          </g>
          <!-- Crisp Center Biome Divider -->
          <rect x="{mid-2}" y="0" width="4" height="{h}" fill="#231410" opacity="0.28"/>
        </svg>'''
    elif direction == "B":
        # Direction B: Daylight Woodland Clearing vs Golden Amber Sunset Mesa!
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="bSkyBL" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#7FD0E6"/><stop offset="65%" stop-color="#D7F4EE"/><stop offset="100%" stop-color="#FFF5D4"/></linearGradient>
            <linearGradient id="bSkyBR" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#B94B40"/><stop offset="52%" stop-color="#EC8B55"/><stop offset="100%" stop-color="#FFCF86"/></linearGradient>
          </defs>
          <!-- Left: Daylight Woodland -->
          <rect x="0" y="0" width="{mid}" height="{h}" fill="url(#bSkyBL)"/>
          <circle cx="{w*0.14}" cy="{h*0.21}" r="{h*0.065}" fill="#FFF5C0"/>
          <ellipse cx="{w*0.24}" cy="{h*0.44}" rx="{w*0.28}" ry="{h*0.13}" fill="#7DC16F"/>
          <polygon points="{w*0.03},{h*0.48} {w*0.07},{h*0.24} {w*0.11},{h*0.48}" fill="#3D7D4E"/>
          <polygon points="{w*0.10},{h*0.48} {w*0.135},{h*0.29} {w*0.17},{h*0.48}" fill="#2E683E"/>
          <rect x="0" y="{h*0.47}" width="{mid}" height="{h*0.53}" fill="#7DC456"/>
          <rect x="0" y="{h*0.56}" width="{mid}" height="{h*0.18}" fill="#BCE487"/>
          <rect x="0" y="{h*0.84}" width="{mid}" height="{h*0.16}" fill="#538D39"/>
          <!-- Right: Amber Sunset Mesa -->
          <rect x="{mid}" y="0" width="{mid}" height="{h}" fill="url(#bSkyBR)"/>
          <circle cx="{w*0.85}" cy="{h*0.26}" r="{h*0.075}" fill="#FFE49C" opacity="0.88"/>
          <path d="M{mid},{h*0.48} L{w*0.56},{h*0.33} L{w*0.66},{h*0.33} L{w*0.70},{h*0.48} Z" fill="#A64B37"/>
          <path d="M{w*0.73},{h*0.48} L{w*0.79},{h*0.28} L{w*0.92},{h*0.28} L{w*0.98},{h*0.48} Z" fill="#8C3B2B"/>
          <rect x="{mid}" y="{h*0.47}" width="{mid}" height="{h*0.53}" fill="#C97343"/>
          <rect x="{mid}" y="{h*0.56}" width="{mid}" height="{h*0.18}" fill="#F0B173"/>
          <rect x="{mid}" y="{h*0.84}" width="{mid}" height="{h*0.16}" fill="#8F4826"/>
          <!-- Subtle Wooden Battlefield Seam & Clash Spotlight -->
          <rect x="{mid-2}" y="0" width="4" height="{h}" fill="#4A2511" opacity="0.28"/>
          <ellipse cx="{mid}" cy="{h*0.64}" rx="{w*0.06}" ry="{h*0.09}" fill="#FFF5B8" opacity="0.24"/>
        </svg>'''
    else:
        # Direction C: Crisp Pastel Spring Hills vs Vibrant Lavender Starlight Valley!
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="bSkyCL" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#5EC0FF"/><stop offset="100%" stop-color="#DCF5FF"/></linearGradient>
            <linearGradient id="bSkyCR" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#5D4B9E"/><stop offset="65%" stop-color="#9B7ED6"/><stop offset="100%" stop-color="#FFD4CE"/></linearGradient>
          </defs>
          <!-- Left: Pastel Spring Paper Hills -->
          <rect x="0" y="0" width="{mid}" height="{h}" fill="url(#bSkyCL)"/>
          <circle cx="{w*0.13}" cy="{h*0.19}" r="{h*0.06}" fill="#FFF2A8"/>
          <path d="M0,{h*0.42} Q{w*0.25},{h*0.30} {mid},{h*0.40} L{mid},{h} L0,{h} Z" fill="#7AD9C7"/>
          <path d="M0,{h*0.48} Q{w*0.26},{h*0.42} {mid},{h*0.49} L{mid},{h} L0,{h} Z" fill="#82DC64"/>
          <rect x="0" y="{h*0.56}" width="{mid}" height="{h*0.18}" fill="#C4F299"/>
          <rect x="0" y="{h*0.84}" width="{mid}" height="{h*0.16}" fill="#5AB847"/>
          <!-- Right: Lavender Starlight Paper Hills -->
          <rect x="{mid}" y="0" width="{mid}" height="{h}" fill="url(#bSkyCR)"/>
          <circle cx="{w*0.85}" cy="{h*0.18}" r="{h*0.052}" fill="#FFF3C4"/>
          <g fill="#FFF7D6" opacity="0.85">
            <circle cx="{w*0.62}" cy="{h*0.14}" r="3.5"/><circle cx="{w*0.74}" cy="{h*0.11}" r="2.8"/>
            <circle cx="{w*0.92}" cy="{h*0.24}" r="3.2"/><circle cx="{w*0.69}" cy="{h*0.25}" r="2.4"/>
          </g>
          <path d="M{mid},{h*0.40} Q{w*0.76},{h*0.29} {w},{h*0.42} L{w},{h} L{mid},{h} Z" fill="#8A6BB8"/>
          <path d="M{mid},{h*0.49} Q{w*0.75},{h*0.43} {w},{h*0.48} L{w},{h} L{mid},{h} Z" fill="#6F5399"/>
          <rect x="{mid}" y="{h*0.56}" width="{mid}" height="{h*0.18}" fill="#B49AE0"/>
          <rect x="{mid}" y="{h*0.84}" width="{mid}" height="{h*0.16}" fill="#4A356E"/>
          <rect x="{mid-2}" y="0" width="4" height="{h}" fill="#FFFFFF" opacity="0.45"/>
        </svg>'''


def bg_lobby_svg(direction: str, w: int, h: int) -> str:
    if direction == "A":
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="lSkyA" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#3DB4F5"/><stop offset="55%" stop-color="#9BE3FF"/><stop offset="100%" stop-color="#E5F8FF"/></linearGradient>
            <linearGradient id="lGrassA" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#6BC843"/><stop offset="100%" stop-color="#3B8C28"/></linearGradient>
          </defs>
          <rect width="{w}" height="{h}" fill="url(#lSkyA)"/>
          <circle cx="{w*0.82}" cy="{h*0.19}" r="{h*0.16}" fill="#FFE88A" opacity="0.3"/>
          <circle cx="{w*0.82}" cy="{h*0.19}" r="{h*0.08}" fill="#FFF2A8"/>
          <g fill="#FFFFFF" opacity="0.9">
            <ellipse cx="{w*0.17}" cy="{h*0.18}" rx="{w*0.075}" ry="{h*0.042}"/>
            <ellipse cx="{w*0.22}" cy="{h*0.165}" rx="{w*0.055}" ry="{h*0.052}"/>
            <ellipse cx="{w*0.66}" cy="{h*0.15}" rx="{w*0.068}" ry="{h*0.038}"/>
          </g>
          <polygon points="0,{h*0.54} {w*0.18},{h*0.24} {w*0.38},{h*0.54}" fill="#5EB4D8"/>
          <polygon points="{w*0.26},{h*0.54} {w*0.49},{h*0.20} {w*0.72},{h*0.54}" fill="#4CA2C7"/>
          <polygon points="{w*0.60},{h*0.54} {w*0.83},{h*0.23} {w*1.04},{h*0.54}" fill="#5EB4D8"/>
          <ellipse cx="{w*0.15}" cy="{h*0.55}" rx="{w*0.26}" ry="{h*0.13}" fill="#3C9F5C"/>
          <ellipse cx="{w*0.52}" cy="{h*0.56}" rx="{w*0.30}" ry="{h*0.12}" fill="#328E4F"/>
          <ellipse cx="{w*0.88}" cy="{h*0.55}" rx="{w*0.26}" ry="{h*0.13}" fill="#3C9F5C"/>
          <rect x="0" y="{h*0.55}" width="{w}" height="{h*0.45}" fill="url(#lGrassA)"/>
          <!-- Winding Warm Sand Path across foreground -->
          <path d="M0,{h*0.74} Q{w*0.5},{h*0.68} {w},{h*0.74} L{w},{h*0.88} Q{w*0.5},{h*0.83} 0,{h*0.88} Z" fill="#E6BC5A"/>
          <rect x="0" y="{h*0.89}" width="{w}" height="{h*0.11}" fill="#2C7228"/>
        </svg>'''
    elif direction == "B":
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="lSkyB" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#7FD0E6"/><stop offset="55%" stop-color="#D8F4EE"/><stop offset="100%" stop-color="#FFF2CC"/></linearGradient>
            <linearGradient id="lOakB" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#CE8B4C"/><stop offset="100%" stop-color="#8C4F22"/></linearGradient>
          </defs>
          <rect width="{w}" height="{h}" fill="url(#lSkyB)"/>
          <circle cx="{w*0.18}" cy="{h*0.20}" r="{h*0.17}" fill="#FFE49A" opacity="0.34"/>
          <circle cx="{w*0.18}" cy="{h*0.20}" r="{h*0.075}" fill="#FFF5C4"/>
          <ellipse cx="{w*0.22}" cy="{h*0.52}" rx="{w*0.34}" ry="{h*0.17}" fill="#8AC77C"/>
          <ellipse cx="{w*0.76}" cy="{h*0.52}" rx="{w*0.36}" ry="{h*0.18}" fill="#76B668"/>
          <g fill="#367346">
            <polygon points="{w*0.03},{h*0.58} {w*0.08},{h*0.27} {w*0.13},{h*0.58}"/>
            <polygon points="{w*0.11},{h*0.58} {w*0.15},{h*0.34} {w*0.19},{h*0.58}"/>
            <polygon points="{w*0.84},{h*0.58} {w*0.89},{h*0.28} {w*0.94},{h*0.58}"/>
            <polygon points="{w*0.91},{h*0.58} {w*0.955},{h*0.34} {w},{h*0.58}"/>
          </g>
          <rect x="0" y="{h*0.54}" width="{w}" height="{h*0.22}" fill="#7AC053"/>
          <ellipse cx="{w*0.5}" cy="{h*0.66}" rx="{w*0.42}" ry="{h*0.08}" fill="#BEE68B" opacity="0.72"/>
          <!-- Warm Oak Tabletop Foreground Deck -->
          <rect x="0" y="{h*0.75}" width="{w}" height="10" fill="#4D2712"/>
          <rect x="0" y="{h*0.76}" width="{w}" height="8" fill="#F0BE78"/>
          <rect x="0" y="{h*0.768}" width="{w}" height="{h*0.232}" fill="url(#lOakB)"/>
        </svg>'''
    else:
        return f'''<svg class="bg-svg" viewBox="0 0 {w} {h}" preserveAspectRatio="none">
          <defs>
            <linearGradient id="lSkyC" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#5BBFFF"/><stop offset="60%" stop-color="#BAE9FF"/><stop offset="100%" stop-color="#FFF5DE"/></linearGradient>
          </defs>
          <rect width="{w}" height="{h}" fill="url(#lSkyC)"/>
          <circle cx="{w*0.84}" cy="{h*0.18}" r="{h*0.15}" fill="#FFE99B" opacity="0.34"/>
          <circle cx="{w*0.84}" cy="{h*0.18}" r="{h*0.095}" fill="#FFE073" opacity="0.58"/>
          <circle cx="{w*0.84}" cy="{h*0.18}" r="{h*0.056}" fill="#FFF5B8"/>
          <g fill="#FFFFFF">
            <rect x="{w*0.14}" y="{h*0.14}" width="{w*0.13}" height="{h*0.048}" rx="{h*0.024}"/>
            <circle cx="{w*0.19}" cy="{h*0.138}" r="{h*0.036}"/>
            <rect x="{w*0.56}" y="{h*0.12}" width="{w*0.11}" height="{h*0.04}" rx="{h*0.02}"/>
            <circle cx="{w*0.60}" cy="{h*0.118}" r="{h*0.029}"/>
          </g>
          <path d="M0,{h*0.50} Q{w*0.28},{h*0.34} {w*0.58},{h*0.46} T{w},{h*0.41} L{w},{h} L0,{h} Z" fill="#77D4C5"/>
          <path d="M0,{h*0.50} Q{w*0.28},{h*0.34} {w*0.58},{h*0.46} T{w},{h*0.41}" fill="none" stroke="#C5F7EE" stroke-width="5"/>
          <path d="M0,{h*0.58} Q{w*0.35},{h*0.50} {w*0.68},{h*0.58} T{w},{h*0.54} L{w},{h} L0,{h} Z" fill="#82DC64"/>
          <path d="M0,{h*0.58} Q{w*0.35},{h*0.50} {w*0.68},{h*0.58} T{w},{h*0.54}" fill="none" stroke="#CBFAAE" stroke-width="6"/>
          <path d="M0,{h*0.77} Q{w*0.5},{h*0.72} {w},{h*0.77} L{w},{h} L0,{h} Z" fill="#FFF1CE"/>
          <path d="M0,{h*0.77} Q{w*0.5},{h*0.72} {w},{h*0.77}" fill="none" stroke="#FFFFFF" stroke-width="6"/>
        </svg>'''


# ─────────────────────────────────────────────────────────────────────────────
# DIRECTION THEME CSS TOKENS
# ─────────────────────────────────────────────────────────────────────────────

BASE_CSS = '''
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body {
  width: 100%; height: 100%; overflow: hidden;
  font-family: "Microsoft YaHei", "Noto Sans JP", sans-serif;
  user-select: none;
  -webkit-font-smoothing: antialiased;
}
.stage { position: relative; width: 100%; height: 100%; overflow: hidden; }
.bg-svg { position: absolute; inset: 0; width: 100%; height: 100%; z-index: 0; }
.ui-layer { position: relative; z-index: 6; width: 100%; height: 100%; }

/* Common Top HUD */
.top-hud {
  position: absolute; top: 18px; left: 24px; right: 24px;
  display: flex; align-items: center; justify-content: space-between;
  z-index: 10;
}
.compact .top-hud { top: 12px; left: 18px; right: 18px; }
.hud-left, .hud-right { display: flex; align-items: center; gap: 12px; }
.compact .hud-left, .compact .hud-right { gap: 8px; }

.hud-pill {
  display: inline-flex; align-items: center; gap: 8px;
  height: 52px; padding: 0 18px 0 12px; border-radius: 16px;
  font-size: 24px; font-weight: 900; letter-spacing: 0.5px;
}
.compact .hud-pill { height: 44px; padding: 0 14px 0 10px; font-size: 20px; border-radius: 13px; gap: 6px; }
.hud-pill.standing-pill { font-size: 18px; padding: 0 16px; gap: 8px; }
.compact .hud-pill.standing-pill { font-size: 15px; padding: 0 12px; }

.icon-btn {
  width: 52px; height: 52px; border-radius: 15px;
  display: inline-flex; align-items: center; justify-content: center;
}
.compact .icon-btn { width: 44px; height: 44px; border-radius: 12px; }

/* Direction A HUD & Cards */
.dir-a .hud-pill {
  background: #FFFDF7; color: #26160F;
  border: 3.5px solid #26160F; box-shadow: 0 4px 0 #26160F;
}
.dir-a .hud-pill.standing-pill { background: #FFF5D8; color: #543018; }
.dir-a .icon-btn {
  background: #FF7D24; border: 3.5px solid #26160F; box-shadow: 0 4px 0 #26160F;
}

/* Direction B HUD & Cards (Warm Oak & Brass Parchment) */
.dir-b .hud-pill {
  background: linear-gradient(180deg, #FFF7E2 0%, #F7E4BA 100%);
  color: #3B2010; border: 3px solid #593017;
  box-shadow: 0 4px 0 #42210E, inset 0 2px 0 #FFFFFF;
}
.dir-b .hud-pill.standing-pill {
  background: linear-gradient(180deg, #6E3D1E 0%, #522B13 100%);
  color: #FFECC2; border-color: #381B0B;
}
.dir-b .icon-btn {
  background: linear-gradient(180deg, #8B512B 0%, #66381A 100%);
  border: 3px solid #3D1F0D; box-shadow: 0 4px 0 #3D1F0D, inset 0 2px 0 #B67647;
}

/* Direction C HUD & Cards (Vibrant Storybook Sticker Pills) */
.dir-c .hud-pill {
  background: #FFFFFF; color: #261730;
  border: 3.5px solid #2A1B38; border-radius: 999px;
  box-shadow: 0 5px 0 rgba(42,27,56,0.22), inset 0 -4px 0 #ECE4F5;
}
.dir-c .hud-pill.standing-pill {
  background: #FFE566; color: #361F07;
  box-shadow: 0 5px 0 rgba(42,27,56,0.22), inset 0 -4px 0 #EBB926;
}
.dir-c .icon-btn {
  background: #FF6B8B; border: 3.5px solid #2A1B38; border-radius: 18px;
  box-shadow: 0 5px 0 rgba(42,27,56,0.25), inset 0 -4px 0 #D94265;
}

/* Floating Inspector Card (Upper Right) */
.inspector-card {
  position: absolute; top: 88px; right: 28px; width: 496px;
  padding: 14px 18px 16px 18px; border-radius: 20px; z-index: 8;
}
.compact .inspector-card {
  top: 66px; right: 18px; width: 416px; padding: 10px 14px 12px 14px; border-radius: 16px;
}
.dir-a .inspector-card {
  background: #FFFDF8; border: 3.5px solid #26160F; box-shadow: 0 6px 0 rgba(38,22,15,0.22);
}
.dir-b .inspector-card {
  background: linear-gradient(180deg, #FFF8E6 0%, #F7E6BE 100%);
  border: 3.5px solid #593017; box-shadow: 0 7px 0 rgba(66,33,14,0.30), inset 0 2px 0 #FFFFFF;
}
.dir-c .inspector-card {
  background: #FFFFFF; border: 4px solid #2A1B38; border-radius: 24px;
  box-shadow: 0 8px 0 rgba(42,27,56,0.20), inset 0 -5px 0 #EFE7FA;
}
.insp-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
.insp-title-grp { display: flex; align-items: center; gap: 10px; }
.insp-name { font-size: 23px; font-weight: 900; color: #D9481A; }
.dir-b .insp-name { color: #8A3A14; }
.dir-c .insp-name { color: #E0386B; }
.compact .insp-name { font-size: 19px; }
.insp-trigger {
  display: inline-block; padding: 2px 9px; border-radius: 8px;
  font-size: 14px; font-weight: 800; background: #FFE8B0; color: #6B360E;
}
.dir-c .insp-trigger { background: #E3F6FF; color: #165B8C; }
.insp-cost {
  display: inline-flex; align-items: center; gap: 4px;
  padding: 3px 10px; border-radius: 999px;
  background: #FFE082; border: 2.5px solid #26160F;
  font-size: 16px; font-weight: 900; color: #542B08;
}
.insp-divider { height: 2px; background: rgba(66,33,14,0.14); margin: 6px 0 8px 0; border-radius: 2px; }
.insp-body { font-size: 17px; line-height: 1.48; font-weight: 700; color: #362218; }
.compact .insp-body { font-size: 15px; line-height: 1.38; }

/* Unit Slots & Pedestals */
.team-row {
  position: absolute; left: 96px; top: 266px;
  display: flex; align-items: flex-end; gap: 22px; z-index: 5;
}
.compact .team-row { left: 56px; top: 202px; gap: 14px; }

.shop-row {
  position: absolute; left: 96px; top: 516px;
  display: flex; align-items: flex-end; gap: 20px; z-index: 5;
}
.compact .shop-row { left: 56px; top: 404px; gap: 12px; }

.shop-divider {
  width: 4px; height: 144px; border-radius: 4px; margin: 0 12px 24px 12px;
  background: rgba(38,22,15,0.16);
}
.dir-b .shop-divider { background: #73401D; box-shadow: 2px 0 0 rgba(255,222,162,0.35); }
.compact .shop-divider { height: 112px; margin: 0 6px 18px 6px; }

.unit-slot {
  position: relative; width: 156px; display: flex; flex-direction: column; align-items: center;
}
.compact .unit-slot { width: 126px; }

.shop-slot {
  position: relative; width: 152px; display: flex; flex-direction: column; align-items: center;
}
.compact .shop-slot { width: 122px; }

/* Lv + XP Bar */
.lv-badge {
  display: inline-flex; align-items: center; gap: 5px;
  padding: 3px 9px; border-radius: 10px; margin-bottom: 4px;
  background: #2C1A11; border: 2px solid #FFF7DF;
  box-shadow: 0 3px 0 rgba(0,0,0,0.22);
}
.lv-badge.lv-c { background: #36224A; border: 2.5px solid #FFFFFF; border-radius: 999px; }
.lv-badge.compact { padding: 2px 7px; margin-bottom: 2px; }
.lv-txt { font-size: 14px; font-weight: 900; color: #FFD24C; letter-spacing: 0.2px; }
.compact .lv-txt { font-size: 12px; }
.xp-track { display: inline-flex; gap: 3px; }
.xp-seg { display: inline-block; border-radius: 3px; border: 1px solid rgba(255,255,255,0.35); }

/* Pet Stage Box */
.pet-stage {
  position: relative; width: 132px; height: 114px;
  display: flex; align-items: flex-end; justify-content: center;
}
.compact .pet-stage { width: 108px; height: 90px; }

.pedestal-a {
  position: absolute; bottom: 0; width: 124px; height: 42px;
  border-radius: 22px / 18px; background: #B8B29C;
  border: 3px solid #6E6A5A; box-shadow: inset 0 -6px 0 #9A9480, 0 4px 0 rgba(38,22,15,0.22);
}
.compact .pedestal-a { width: 102px; height: 34px; }

.pedestal-b-team {
  position: absolute; bottom: 0; width: 126px; height: 38px;
  border-radius: 24px / 16px; background: #D2CEB6;
  border: 3px solid #626C4A; box-shadow: inset 0 -5px 0 #ABA78E, 0 4px 0 rgba(53,88,36,0.3);
}
.compact .pedestal-b-team { width: 104px; height: 32px; }

.pedestal-b-shop {
  position: absolute; bottom: -16px; width: 142px; height: 134px;
  border-radius: 18px;
  background: linear-gradient(180deg, #7A4420 0%, #8F542A 100%);
  border: 3px solid #4A240E;
  box-shadow: inset 0 6px 10px rgba(34,15,5,0.45), 0 2px 0 rgba(255,220,158,0.45);
  z-index: 0;
}
.pedestal-b-shop::after {
  content: ""; position: absolute; inset: 7px; border-radius: 12px;
  background: linear-gradient(180deg, #FBE7BF 0%, #F0D298 100%);
  border: 2px solid #B57A42;
}
.compact .pedestal-b-shop { width: 114px; height: 108px; bottom: -12px; }

.pedestal-c {
  position: absolute; bottom: 0; width: 126px; height: 36px;
  border-radius: 999px; background: rgba(34, 84, 42, 0.20);
  border: 3px dashed rgba(255,255,255,0.68);
}
.shop-slot .pedestal-c {
  background: #FFE2A8; border: 3px solid #E5B96A;
  box-shadow: 0 4px 0 rgba(168,118,38,0.20);
}
.compact .pedestal-c { width: 104px; height: 30px; }

.pet-sprite-wrap { position: relative; z-index: 2; margin-bottom: 10px; }
.compact .pet-sprite-wrap { margin-bottom: 8px; }

/* Selected Highlight Ring */
.selected-glow {
  position: absolute; inset: -6px; border-radius: 22px;
  border: 4px solid #FFD23F; background: rgba(255, 224, 92, 0.18);
  box-shadow: 0 0 0 3px #26160F, 0 0 18px rgba(255,204,48,0.65);
  z-index: 1;
}

/* Frozen Frame */
.frozen-frame {
  position: absolute; inset: -6px; border-radius: 20px;
  border: 4px solid #59D2FF; background: rgba(114, 217, 255, 0.24);
  box-shadow: 0 0 0 3px #1D5E8C, inset 0 0 14px rgba(230,250,255,0.65);
  z-index: 3; pointer-events: none;
}
.frozen-badge {
  position: absolute; top: -11px; right: -10px; width: 30px; height: 30px;
  border-radius: 999px; background: #2690D9; border: 2.5px solid #E6FAFF;
  display: flex; align-items: center; justify-content: center;
  box-shadow: 0 3px 0 #144A73; z-index: 6;
}

/* Held Perk Badge on Pet Top-Right */
.perk-chip {
  position: absolute; top: 2px; right: 2px; width: 38px; height: 38px;
  border-radius: 999px; background: #FFFDF5; border: 2.5px solid #26160F;
  display: flex; align-items: center; justify-content: center;
  box-shadow: 0 3px 0 rgba(38,22,15,0.28); z-index: 6;
}
.compact .perk-chip { width: 32px; height: 32px; }

/* Shop Header (Tier Die + Cost Coin) */
.shop-meta {
  display: flex; align-items: center; justify-content: space-between;
  width: 122px; margin-bottom: 4px; z-index: 4;
}
.compact .shop-meta { width: 102px; margin-bottom: 2px; }
.price-tag {
  display: inline-flex; align-items: center; gap: 3px;
  padding: 2px 9px; border-radius: 999px;
  background: #FFE17D; border: 2.5px solid #26160F;
  font-size: 15px; font-weight: 900; color: #542B08;
  box-shadow: 0 2px 0 rgba(38,22,15,0.22);
}
.compact .price-tag { font-size: 13px; padding: 1px 7px; }

/* Stat Row & Name */
.stat-row {
  display: flex; align-items: center; justify-content: center; gap: 8px;
  margin-top: -6px; z-index: 5;
}
.compact .stat-row { gap: 5px; margin-top: -4px; }
.badge-svg { display: inline-flex; align-items: center; justify-content: center; }

.food-effect-pill {
  margin-top: -4px; padding: 4px 12px; border-radius: 10px; z-index: 5;
  font-size: 15px; font-weight: 900;
  background: #2D6E3E; color: #FFFDF5; border: 2.5px solid #20130E;
  box-shadow: 0 3px 0 rgba(32,19,14,0.28);
}
.food-effect-pill.perk-food { background: #2A649E; }
.compact .food-effect-pill { font-size: 13px; padding: 3px 9px; }

.pet-name {
  margin-top: 4px; padding: 2px 10px; border-radius: 8px; z-index: 5;
  font-size: 16px; font-weight: 900; letter-spacing: 0.4px;
}
.compact .pet-name { font-size: 14px; padding: 1px 8px; margin-top: 3px; }
.dir-a .pet-name { color: #26160F; background: rgba(255,252,240,0.86); }
.dir-b .unit-slot .pet-name { color: #263E18; background: rgba(255,251,234,0.85); }
.dir-b .shop-slot .pet-name { color: #FFF4DC; background: rgba(74,36,14,0.72); }
.dir-c .pet-name { color: #2A1B38; background: rgba(255,255,255,0.92); border-radius: 999px; }

/* Signpost */
.trail-sign {
  position: absolute; display: inline-flex; align-items: center; gap: 6px;
  padding: 6px 14px; border-radius: 10px; font-size: 15px; font-weight: 900; z-index: 4;
}
.dir-a .trail-sign { background: #D98A3A; color: #FFF8E6; border: 3px solid #26160F; box-shadow: 0 3px 0 #26160F; }
.dir-b .trail-sign { background: #6B3C1D; color: #FFE8B6; border: 2.5px solid #3B1E0C; box-shadow: 0 3px 0 #3B1E0C; }
.dir-c .trail-sign { background: #36224A; color: #FFE566; border: 3px solid #FFFFFF; border-radius: 999px; box-shadow: 0 4px 0 rgba(54,34,74,0.22); }

/* Bottom Action Bar */
.bottom-bar {
  position: absolute; left: 28px; right: 28px; bottom: 20px;
  display: flex; align-items: center; justify-content: space-between;
  z-index: 10;
}
.compact .bottom-bar { left: 18px; right: 18px; bottom: 14px; }
.action-group { display: flex; align-items: center; gap: 16px; }
.compact .action-group { gap: 10px; }

.game-btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 10px;
  height: 76px; padding: 0 28px; border-radius: 18px;
  font-size: 25px; font-weight: 900; letter-spacing: 0.6px;
}
.compact .game-btn { height: 64px; padding: 0 20px; border-radius: 15px; font-size: 20px; gap: 8px; }
.game-btn.primary { min-width: 248px; }
.compact .game-btn.primary { min-width: 196px; }

/* Direction A Buttons */
.dir-a .btn-roll { background: #FF8C24; color: #FFFFFF; border: 4px solid #26160F; box-shadow: 0 6px 0 #26160F, inset 0 -6px 0 #D9640C; }
.dir-a .btn-freeze { background: #37ACE6; color: #FFFFFF; border: 4px solid #26160F; box-shadow: 0 6px 0 #26160F, inset 0 -6px 0 #1B7DB3; }
.dir-a .btn-sell { background: #FFF2D2; color: #753916; border: 4px solid #26160F; box-shadow: 0 6px 0 #26160F, inset 0 -5px 0 #E0C58E; }
.dir-a .btn-battle { background: #FF671F; color: #FFFFFF; border: 4px solid #26160F; box-shadow: 0 6px 0 #26160F, inset 0 -7px 0 #C43D08; }

/* Direction B Buttons (Carved Wood & Emerald/Gold) */
.dir-b .btn-roll { background: linear-gradient(180deg, #F8C44D 0%, #DF9B24 100%); color: #3D1D08; border: 3.5px solid #3D1D08; box-shadow: 0 6px 0 #3D1D08, inset 0 2px 0 #FFF0B3; }
.dir-b .btn-freeze { background: linear-gradient(180deg, #52C1DE 0%, #2C8FAF 100%); color: #FFFFFF; border: 3.5px solid #1C4B5E; box-shadow: 0 6px 0 #1C4B5E, inset 0 2px 0 #B3EDFF; }
.dir-b .btn-sell { background: linear-gradient(180deg, #B56C3D 0%, #8A4A22 100%); color: #FFF3D8; border: 3.5px solid #3D1D08; box-shadow: 0 6px 0 #3D1D08, inset 0 2px 0 #DDA073; }
.dir-b .btn-battle { background: linear-gradient(180deg, #4DC45D 0%, #2E963D 100%); color: #FFFFFF; border: 3.5px solid #1A4F22; box-shadow: 0 6px 0 #1A4F22, inset 0 2px 0 #A7F2AE; }

/* Direction C Buttons (Vibrant Candy / Nintendo Color-Coded Pills) */
.dir-c .game-btn { border-radius: 999px; border: 4px solid #2A1B38; }
.dir-c .btn-roll { background: #36A9FA; color: #FFFFFF; box-shadow: 0 6px 0 #191024, inset 0 -7px 0 #1A7CC7; }
.dir-c .btn-freeze { background: #67D5FF; color: #163C5E; box-shadow: 0 6px 0 #191024, inset 0 -7px 0 #32A9DB; }
.dir-c .btn-sell { background: #FF6678; color: #FFFFFF; box-shadow: 0 6px 0 #191024, inset 0 -7px 0 #CC3B4E; }
.dir-c .btn-battle { background: #46CC58; color: #FFFFFF; box-shadow: 0 6px 0 #191024, inset 0 -8px 0 #269636; }

/* Battle Screen Specifics */
.playback-bar {
  position: absolute; top: 18px; left: 50%; transform: translateX(-50%);
  display: flex; align-items: center; gap: 10px;
  padding: 8px 14px; border-radius: 20px; z-index: 10;
}
.compact .playback-bar { top: 12px; padding: 6px 10px; gap: 6px; border-radius: 16px; }
.dir-a .playback-bar { background: rgba(34,20,14,0.68); border: 2.5px solid rgba(255,255,255,0.28); }
.dir-b .playback-bar { background: rgba(66,34,15,0.82); border: 3px solid #D99E5B; }
.dir-c .playback-bar { background: rgba(42,27,56,0.82); border: 3px solid #FFFFFF; border-radius: 999px; }

.pb-btn {
  height: 44px; min-width: 56px; padding: 0 14px; border-radius: 12px;
  display: inline-flex; align-items: center; justify-content: center; gap: 6px;
  font-size: 16px; font-weight: 900; color: #FFFFFF;
  background: rgba(255,255,255,0.16);
}
.pb-btn.active { background: #FFC83D; color: #26160F; }
.compact .pb-btn { height: 38px; min-width: 46px; padding: 0 10px; font-size: 14px; }

.battle-stage {
  position: absolute; left: 0; right: 0; top: 44%;
  display: flex; align-items: flex-end; justify-content: space-between;
  padding: 0 38px; z-index: 5;
}
.compact .battle-stage { padding: 0 22px; top: 42%; }
.battle-side { display: flex; align-items: flex-end; gap: 12px; }
.compact .battle-side { gap: 6px; }
.battle-unit { position: relative; width: 132px; display: flex; flex-direction: column; align-items: center; }
.compact .battle-unit { width: 108px; }
.battle-unit.lunging-right { transform: translateX(22px) translateY(-10px) rotate(6deg); }
.battle-unit.hurt-right { transform: translateX(10px) translateY(-4px) rotate(-5deg); }

.dmg-pop {
  position: absolute; top: -44px; right: 10px; z-index: 12;
  padding: 3px 12px; border-radius: 12px;
  font-size: 26px; font-weight: 900; color: #FFFFFF;
  background: #E02847; border: 3px solid #26160F;
  box-shadow: 0 4px 0 rgba(38,22,15,0.35);
}
.compact .dmg-pop { top: -38px; font-size: 22px; padding: 2px 10px; }
.buff-pop {
  position: absolute; top: -40px; left: 14px; z-index: 12;
  padding: 2px 10px; border-radius: 12px;
  font-size: 19px; font-weight: 900; color: #FFFFFF;
  background: #2CA84F; border: 3px solid #26160F;
  box-shadow: 0 4px 0 rgba(38,22,15,0.3);
}
.compact .buff-pop { top: -35px; font-size: 16px; padding: 2px 8px; }

.battle-toast {
  position: absolute; top: 96px; left: 32px; width: 420px;
  padding: 12px 16px; border-radius: 16px; z-index: 9;
  display: flex; align-items: center; gap: 12px;
}
.compact .battle-toast { top: 72px; left: 18px; width: 350px; padding: 8px 12px; }
.dir-a .battle-toast { background: #FFFDF8; border: 3px solid #26160F; box-shadow: 0 5px 0 rgba(38,22,15,0.22); }
.dir-b .battle-toast { background: #FFF6DF; border: 3px solid #593017; box-shadow: 0 5px 0 rgba(66,33,14,0.28); }
.dir-c .battle-toast { background: #FFFFFF; border: 3.5px solid #2A1B38; border-radius: 22px; box-shadow: 0 6px 0 rgba(42,27,56,0.2); }

.battle-footer {
  position: absolute; left: 28px; right: 28px; bottom: 20px;
  display: flex; align-items: center; justify-content: space-between; z-index: 10;
}
.compact .battle-footer { left: 18px; right: 18px; bottom: 14px; }
.nameplate {
  display: inline-flex; align-items: center; gap: 14px;
  padding: 10px 20px; border-radius: 16px; color: #FFFFFF;
  font-size: 19px; font-weight: 900;
}
.compact .nameplate { padding: 7px 14px; font-size: 16px; gap: 10px; }
.nameplate.ally { background: rgba(24, 66, 36, 0.86); border: 2.5px solid #A4EB8E; }
.nameplate.enemy { background: rgba(96, 30, 26, 0.86); border: 2.5px solid #FFB38A; }
.dir-c .nameplate.enemy { background: rgba(58, 36, 98, 0.88); border-color: #DFC7FF; }

/* Lobby Specifics */
.lobby-hero {
  position: absolute; top: 82px; left: 50%; transform: translateX(-50%);
  display: flex; flex-direction: column; align-items: center; z-index: 6;
}
.title-plaque {
  padding: 20px 56px; border-radius: 28px; text-align: center;
  position: relative;
}
.dir-a .title-plaque {
  background: #FFFDF6; border: 5px solid #26160F;
  box-shadow: 0 10px 0 #26160F;
}
.dir-b .title-plaque {
  background: linear-gradient(180deg, #9C5A2C 0%, #6E3A19 100%);
  border: 5px solid #3B1D0B;
  box-shadow: 0 10px 0 #3B1D0B, inset 0 3px 0 #D99B62;
}
.dir-c .title-plaque {
  background: #FFE55C; border: 5px solid #2A1B38; border-radius: 36px;
  box-shadow: 0 10px 0 #2A1B38, inset 0 -8px 0 #F0BD29;
}
.title-main {
  font-size: 62px; font-weight: 900; letter-spacing: 4px; line-height: 1.15;
}
.dir-a .title-main { color: #FF6E1F; -webkit-text-stroke: 3px #26160F; paint-order: stroke fill; }
.dir-b .title-main { color: #FFF5D8; text-shadow: 0 4px 0 #3B1D0B; }
.dir-c .title-main { color: #FFFFFF; -webkit-text-stroke: 5px #2A1B38; paint-order: stroke fill; }
.title-sub {
  margin-top: 8px; display: inline-block; padding: 4px 18px; border-radius: 999px;
  font-size: 18px; font-weight: 800;
}
.dir-a .title-sub { background: #E9F8E2; color: #266B30; }
.dir-b .title-sub { background: #4A230E; color: #FFD98A; }
.dir-c .title-sub { background: #35224A; color: #FFFFFF; }

.lobby-parade {
  position: absolute; left: 50%; transform: translateX(-50%); top: 432px;
  display: flex; align-items: flex-end; gap: 46px; z-index: 5;
}
.lobby-actions {
  position: absolute; left: 50%; transform: translateX(-50%); bottom: 72px;
  display: flex; flex-direction: column; align-items: center; gap: 16px; z-index: 8;
}
.lobby-sub-btns { display: flex; gap: 16px; }
.room-chip {
  padding: 6px 18px; border-radius: 999px; font-size: 16px; font-weight: 800;
  background: rgba(34,20,14,0.68); color: #FFF8E6;
}

/* Result Modal */
.result-card {
  position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%);
  width: 960px; padding: 34px 42px; border-radius: 30px; z-index: 10;
  display: flex; flex-direction: column; align-items: center;
}
.dir-a .result-card { background: #FFFDF7; border: 5px solid #26160F; box-shadow: 0 12px 0 rgba(38,22,15,0.3); }
.dir-b .result-card { background: linear-gradient(180deg, #FFF8E6 0%, #F5E0B4 100%); border: 5px solid #4A2510; box-shadow: 0 14px 0 rgba(56,28,11,0.38); }
.dir-c .result-card { background: #FFFFFF; border: 5px solid #2A1B38; border-radius: 36px; box-shadow: 0 12px 0 rgba(42,27,56,0.24); }
'''


# ─────────────────────────────────────────────────────────────────────────────
# SCREEN HTML GENERATORS
# ─────────────────────────────────────────────────────────────────────────────

def wrap_html(body: str, direction: str, w: int, h: int) -> str:
    compact = "compact" if w <= 1300 else ""
    return f'''<!DOCTYPE html>
<html lang="zh-CN">
<head><meta charset="utf-8"><style>{BASE_CSS}</style></head>
<body>
  <div class="stage dir-{direction.lower()} {compact}" style="width:{w}px;height:{h}px;">
    {body}
  </div>
</body>
</html>'''


def build_shop_html(art: dict, direction: str, w: int, h: int) -> str:
    compact = w <= 1300
    sticker = direction == "C"
    pet_sz = 104 if not compact else 82
    shop_sz = 92 if not compact else 74
    perk_sz = 26 if not compact else 22

    # Team: 4 pets + 1 open slot (front = right)
    team = [
        {"id": "penguin", "name": "企鹅", "lv": 2, "xp": 1, "atk": 5, "hp": 6, "perk": None},
        {"id": "dolphin", "name": "海豚", "lv": 2, "xp": 2, "atk": 6, "hp": 7, "perk": "honey"},
        {"id": "camel", "name": "骆驼", "lv": 1, "xp": 1, "atk": 4, "hp": 8, "perk": "garlic"},
        {"id": "turtle", "name": "乌龟", "lv": 2, "xp": 0, "atk": 5, "hp": 11, "perk": "melon"},
        None,
    ]
    # Shop: 4 pets + 2 foods (slot 1 selected, slot 4 frozen)
    shop_pets = [
        {"id": "otter", "name": "水獭", "tier": 1, "cost": 3, "atk": 2, "hp": 4, "selected": True, "frozen": False},
        {"id": "fish", "name": "鱼", "tier": 1, "cost": 3, "atk": 3, "hp": 4, "selected": False, "frozen": False},
        {"id": "rabbit", "name": "兔子", "tier": 3, "cost": 3, "atk": 2, "hp": 3, "selected": False, "frozen": False},
        {"id": "deer", "name": "鹿", "tier": 4, "cost": 3, "atk": 3, "hp": 3, "selected": False, "frozen": True},
    ]
    shop_foods = [
        {"id": "apple", "name": "苹果", "tier": 1, "cost": 3, "tag": "+1/+1", "is_perk": False, "frozen": False},
        {"id": "garlic", "name": "大蒜", "tier": 3, "cost": 3, "tag": "减伤2", "is_perk": True, "frozen": False},
    ]

    def pedestal_team():
        if direction == "A":
            return '<div class="pedestal-a"></div>'
        elif direction == "B":
            return '<div class="pedestal-b-team"></div>'
        return '<div class="pedestal-c"></div>'

    def pedestal_shop():
        if direction == "A":
            return '<div class="pedestal-a"></div>'
        elif direction == "B":
            return '<div class="pedestal-b-shop"></div>'
        return '<div class="pedestal-c"></div>'

    team_html = []
    for u in team:
        if u is None:
            team_html.append(f'''<div class="unit-slot" style="opacity:0.78;">
              <div style="height:{30 if not compact else 24}px;"></div>
              <div class="pet-stage">{pedestal_team()}
                <div style="position:relative;z-index:2;margin-bottom:20px;font-size:26px;font-weight:900;color:rgba(38,22,15,0.28);">＋</div>
              </div>
              <div style="height:{56 if not compact else 48}px;"></div>
            </div>''')
        else:
            perk_html = ""
            if u["perk"] and u["perk"] in art["perk"]:
                perk_html = f'<div class="perk-chip">{render_portrait_svg(art["perk"][u["perk"]], perk_sz, shadow=False)}</div>'
            team_html.append(f'''<div class="unit-slot">
              {render_lv_bar(u["lv"], u["xp"], direction, compact)}
              <div class="pet-stage">
                {pedestal_team()}
                {perk_html}
                <div class="pet-sprite-wrap">{render_portrait_svg(art["pet"][u["id"]], pet_sz, sticker_outline=sticker)}</div>
              </div>
              {render_stat_badges(u["atk"], u["hp"], direction, compact)}
              <div class="pet-name">{u["name"]}</div>
            </div>''')

    shop_html = []
    for s in shop_pets:
        sel = '<div class="selected-glow"></div>' if s["selected"] else ""
        frz = f'<div class="frozen-frame"></div><div class="frozen-badge">{icon_snowflake(18)}</div>' if s["frozen"] else ""
        shop_html.append(f'''<div class="shop-slot">
          <div class="shop-meta">
            {icon_die(s["tier"], 24 if not compact else 20)}
            <span class="price-tag">{s["cost"]}金</span>
          </div>
          <div class="pet-stage">
            {pedestal_shop()}
            {sel}{frz}
            <div class="pet-sprite-wrap">{render_portrait_svg(art["pet"][s["id"]], shop_sz, sticker_outline=sticker)}</div>
          </div>
          {render_stat_badges(s["atk"], s["hp"], direction, compact)}
          <div class="pet-name">{s["name"]}</div>
        </div>''')

    shop_html.append('<div class="shop-divider"></div>')

    for f in shop_foods:
        cls = "food-effect-pill perk-food" if f["is_perk"] else "food-effect-pill"
        shop_html.append(f'''<div class="shop-slot">
          <div class="shop-meta">
            {icon_die(f["tier"], 24 if not compact else 20)}
            <span class="price-tag">{f["cost"]}金</span>
          </div>
          <div class="pet-stage">
            {pedestal_shop()}
            <div class="pet-sprite-wrap">{render_portrait_svg(art["food"][f["id"]], shop_sz - 6, sticker_outline=sticker)}</div>
          </div>
          <div class="{cls}">{f["tag"]}</div>
          <div class="pet-name">{f["name"]}</div>
        </div>''')

    # Trail Signpost position (placed cleanly in open space with zero overlap!)
    sign_top = 342 if not compact else 264
    sign_left = 1004 if not compact else 774
    shop_sign_top = 594 if not compact else 468
    shop_sign_left = 1172 if not compact else 906

    body = f'''
      {bg_shop_svg(direction, w, h)}
      <div class="ui-layer">
        <!-- Top Floating HUD -->
        <div class="top-hud">
          <div class="hud-left">
            <div class="hud-pill">{icon_coin(28 if not compact else 23)}<span>10</span></div>
            <div class="hud-pill">{icon_heart(26 if not compact else 22)}<span>5</span></div>
            <div class="hud-pill">{icon_trophy(26 if not compact else 22)}<span>4/10</span></div>
            <div class="hud-pill">{icon_hourglass(26 if not compact else 22)}<span>第 5 轮</span></div>
          </div>
          <div class="hud-right">
            <div class="hud-pill standing-pill"><span>👑 八席 · 8存活 · 第1名 ▾</span></div>
            <div class="icon-btn">{icon_book(26 if not compact else 22)}</div>
            <div class="icon-btn">{icon_menu(26 if not compact else 22)}</div>
          </div>
        </div>

        <!-- Floating Skill Inspector Card (Selected Unit: Otter) -->
        <div class="inspector-card">
          <div class="insp-head">
            <div class="insp-title-grp">
              {render_portrait_svg(art["pet"]["otter"], 42 if not compact else 34, shadow=False)}
              <span class="insp-name">水獭</span>
              {icon_die(1, 22 if not compact else 19)}
              <span class="insp-trigger">购买触发</span>
            </div>
            <span class="insp-cost">3 金</span>
          </div>
          <div class="insp-divider"></div>
          <div class="insp-body">购买后：随机使 <b>1 名友军</b> 永久获得 <b>+1 攻击</b> 与 <b>+1 生命</b>。拖入阵容或点选空位即可上阵。</div>
        </div>

        <!-- Contextual Trail Signposts -->
        <div class="trail-sign" style="top:{sign_top}px;left:{sign_left}px;">出战前排 ➔</div>
        <div class="trail-sign" style="top:{shop_sign_top}px;left:{shop_sign_left}px;">⬅ 商店 · 4阶解锁</div>

        <!-- Row 1: Player 5-Slot Team -->
        <div class="team-row">
          {"".join(team_html)}
        </div>

        <!-- Row 2: Shop Pets & Foods -->
        <div class="shop-row">
          {"".join(shop_html)}
        </div>

        <!-- Bottom Minimalist Action Bar (Only 3-4 High-Signal Controls!) -->
        <div class="bottom-bar">
          <div class="action-group">
            <div class="game-btn btn-roll">{icon_dice_roll(26 if not compact else 22)}<span>刷新 · 1金</span></div>
            <div class="game-btn btn-freeze">{icon_snowflake(24 if not compact else 20)}<span>冻结</span></div>
            <div class="game-btn btn-sell"><span>出售 · +2金</span></div>
          </div>
          <div class="game-btn btn-battle primary">{icon_swords(26 if not compact else 22)}<span>出战！</span></div>
        </div>
      </div>
    '''
    return wrap_html(body, direction, w, h)


def build_battle_html(art: dict, direction: str, w: int, h: int) -> str:
    compact = w <= 1300
    sticker = direction == "C"
    pet_sz = 106 if not compact else 84
    perk_sz = 26 if not compact else 22

    allies = [
        {"id": "penguin", "name": "企鹅", "lv": 2, "xp": 1, "atk": 5, "hp": 6, "perk": None},
        {"id": "dolphin", "name": "海豚", "lv": 2, "xp": 2, "atk": 6, "hp": 7, "perk": "honey"},
        {"id": "camel", "name": "骆驼", "lv": 2, "xp": 0, "atk": 6, "hp": 10, "perk": "garlic", "buff": "+2/+2"},
        {"id": "kangaroo", "name": "袋鼠", "lv": 1, "xp": 1, "atk": 5, "hp": 6, "perk": None},
        {"id": "turtle", "name": "乌龟", "lv": 2, "xp": 1, "atk": 7, "hp": 12, "perk": "melon", "lunge": True},
    ]
    enemies = [
        {"id": "hippo", "name": "河马", "lv": 2, "xp": 0, "atk": 8, "hp": 7, "perk": "garlic", "hurt": "-7"},
        {"id": "flamingo", "name": "火烈鸟", "lv": 2, "xp": 2, "atk": 5, "hp": 5, "perk": None},
        {"id": "spider", "name": "蜘蛛", "lv": 1, "xp": 1, "atk": 4, "hp": 4, "perk": None},
        {"id": "deer", "name": "鹿", "lv": 2, "xp": 0, "atk": 4, "hp": 5, "perk": "chili"},
        {"id": "ox", "name": "公牛", "lv": 1, "xp": 2, "atk": 7, "hp": 6, "perk": "melon"},
    ]

    def render_side(units, flip: bool):
        out = []
        for u in units:
            cls = "battle-unit"
            if u.get("lunge"):
                cls += " lunging-right"
            if u.get("hurt"):
                cls += " hurt-right"
            perk_html = ""
            if u["perk"] and u["perk"] in art["perk"]:
                perk_html = f'<div class="perk-chip">{render_portrait_svg(art["perk"][u["perk"]], perk_sz, shadow=False)}</div>'
            pop = ""
            if u.get("hurt"):
                pop = f'<div class="dmg-pop">{u["hurt"]}</div>'
            elif u.get("buff"):
                pop = f'<div class="buff-pop">{u["buff"]}</div>'
            out.append(f'''<div class="{cls}">
              {pop}
              {render_lv_bar(u["lv"], u["xp"], direction, compact)}
              <div class="pet-stage">
                <div style="position:absolute;bottom:6px;width:{92 if not compact else 76}px;height:18px;border-radius:999px;background:rgba(30,21,18,0.28);"></div>
                {perk_html}
                <div class="pet-sprite-wrap">{render_portrait_svg(art["pet"][u["id"]], pet_sz, flip_x=flip, sticker_outline=sticker)}</div>
              </div>
              {render_stat_badges(u["atk"], u["hp"], direction, compact)}
            </div>''')
        return "".join(out)

    # Central Clash Starburst VFX (100% pure 2D geometric polygons)
    burst_sz = 110 if not compact else 88
    clash_svg = f'''<svg style="position:absolute;left:50%;top:{51 if not compact else 49}%;transform:translate(-50%,-50%);z-index:8;pointer-events:none;" width="{burst_sz}" height="{burst_sz}" viewBox="0 0 100 100">
      <polygon points="50,4 61,32 92,22 72,48 96,70 64,68 54,96 42,68 10,74 30,49 8,24 39,33" fill="#FFF18A" stroke="#FF7722" stroke-width="5" stroke-linejoin="round"/>
      <polygon points="50,20 57,39 76,34 63,50 76,64 57,61 50,80 43,61 24,64 37,50 24,34 43,39" fill="#FFFFFF"/>
    </svg>'''

    body = f'''
      {bg_battle_svg(direction, w, h)}
      <div class="ui-layer">
        <!-- Top Minimalist Bar -->
        <div class="top-hud">
          <div class="hud-left">
            <div class="hud-pill">{icon_hourglass(24 if not compact else 20)}<span>第 5 轮 · 战斗中</span></div>
          </div>
          <div class="hud-right">
            <div class="icon-btn">{icon_menu(24 if not compact else 20)}</div>
          </div>
        </div>

        <!-- Sleek Floating Playback Pill -->
        <div class="playback-bar">
          <div class="pb-btn">◀◀</div>
          <div class="pb-btn">⏸ 暂停</div>
          <div class="pb-btn active">2x</div>
          <div class="pb-btn">跳过 ⏭</div>
        </div>

        <!-- Compact Skill Trigger Callout -->
        <div class="battle-toast">
          {render_portrait_svg(art["pet"]["turtle"], 44 if not compact else 36, shadow=False)}
          <div>
            <div style="font-size:{17 if not compact else 15}px;font-weight:900;color:#C94518;">乌龟 冲锋交锋！</div>
            <div style="font-size:{15 if not compact else 13}px;font-weight:700;color:#3A2418;">对敌方 <b>河马</b> 造成 7 伤 · 西瓜盾抵挡 20 点</div>
          </div>
        </div>

        {clash_svg}

        <!-- 5v5 Full-Width Battlefield -->
        <div class="battle-stage">
          <div class="battle-side">{render_side(allies, flip=False)}</div>
          <div class="battle-side">{render_side(enemies, flip=True)}</div>
        </div>

        <!-- Bottom Player vs Opponent Nameplates -->
        <div class="battle-footer">
          <div class="nameplate ally">
            <span>我方 · 席位 1</span>
            <span style="opacity:0.55;">|</span>
            <span>🏆 4</span>
            <span>❤️ 5</span>
          </div>
          <div class="nameplate enemy">
            <span>🏆 3</span>
            <span>❤️ 4</span>
            <span style="opacity:0.55;">|</span>
            <span>对手 · 席位 2</span>
          </div>
        </div>
      </div>
    '''
    return wrap_html(body, direction, w, h)


def build_lobby_html(art: dict, direction: str, w: int, h: int) -> str:
    sticker = direction == "C"
    parade_ids = ["turtle", "dolphin", "otter", "penguin", "deer"]
    parade = []
    for idx, pid in enumerate(parade_ids):
        sz = 128 if idx == 2 else 112
        lift = -14 if idx == 2 else 0
        parade.append(f'''<div style="display:flex;flex-direction:column;align-items:center;transform:translateY({lift}px);">
          {render_portrait_svg(art["pet"][pid], sz, sticker_outline=sticker)}
          <div style="width:{sz-18}px;height:18px;border-radius:999px;background:rgba(30,21,18,0.24);margin-top:-10px;"></div>
        </div>''')

    body = f'''
      {bg_lobby_svg(direction, w, h)}
      <div class="ui-layer">
        <!-- Top Right Lightweight Icons -->
        <div class="top-hud">
          <div class="hud-left">
            <div class="hud-pill standing-pill"><span>🐢 龟龟经典包 · 60 物种</span></div>
          </div>
          <div class="hud-right">
            <div class="icon-btn">{icon_book(26)}</div>
            <div class="icon-btn">{icon_menu(26)}</div>
          </div>
        </div>

        <!-- Center Illustrated Hero Logo -->
        <div class="lobby-hero">
          <div class="title-plaque">
            <div class="title-main">小动物自走棋</div>
            <div class="title-sub">八人淘汰赛 · 轻松构筑你的动物梦之队</div>
          </div>
        </div>

        <!-- Lively Native Pet Parade -->
        <div class="lobby-parade">
          {"".join(parade)}
        </div>

        <!-- Clean Action Stack -->
        <div class="lobby-actions">
          <div class="game-btn btn-battle" style="min-width:340px;height:84px;font-size:30px;">
            {icon_swords(30)}<span>开始对局 · 八人吃鸡</span>
          </div>
          <div class="lobby-sub-btns">
            <div class="game-btn btn-roll" style="height:60px;font-size:21px;padding:0 28px;"><span>单人练习</span></div>
            <div class="game-btn btn-freeze" style="height:60px;font-size:21px;padding:0 28px;"><span>好友 1v1</span></div>
            <div class="game-btn btn-sell" style="height:60px;font-size:21px;padding:0 28px;"><span>动物图鉴</span></div>
          </div>
          <div class="room-chip">房间已进入 2 / 8 人 · 空位将由机器人自动补齐 · v0.6.0</div>
        </div>
      </div>
    '''
    return wrap_html(body, direction, w, h)


def build_result_html(art: dict, direction: str, w: int, h: int) -> str:
    sticker = direction == "C"
    champ_team = ["penguin", "dolphin", "camel", "kangaroo", "turtle"]
    pets_html = "".join(
        f'<div style="display:flex;flex-direction:column;align-items:center;">'
        f'{render_portrait_svg(art["pet"][pid], 96, sticker_outline=sticker)}'
        f'<div style="width:74px;height:14px;border-radius:999px;background:rgba(30,21,18,0.18);margin-top:-6px;"></div>'
        f'</div>'
        for pid in champ_team
    )
    ranks = [
        ("1", "我方 · 席位 1", "真人 · 冠军", True),
        ("2", "席位 2", "真人 · 8 轮", False),
        ("3", "席位 5", "机器人 · 7 轮", False),
        ("4", "席位 3", "机器人 · 6 轮", False),
    ]
    rank_rows = "".join(
        f'''<div style="display:flex;align-items:center;justify-content:space-between;padding:10px 18px;border-radius:14px;
            background:{'#FFE79A' if me else 'rgba(38,22,15,0.06)'};border:{'2.5px solid #26160F' if me else '1.5px solid rgba(38,22,15,0.12)'};">
            <div style="display:flex;align-items:center;gap:12px;">
              <span style="width:30px;height:30px;border-radius:999px;background:{'#FF7A22' if me else '#7A6355'};color:#FFF;display:inline-flex;align-items:center;justify-content:center;font-weight:900;font-size:16px;">{r}</span>
              <span style="font-size:18px;font-weight:900;color:#26160F;">{name}</span>
            </div>
            <span style="font-size:16px;font-weight:800;color:#6E4528;">{sub}</span>
        </div>'''
        for r, name, sub, me in ranks
    )

    body = f'''
      {bg_lobby_svg(direction, w, h)}
      <div style="position:absolute;inset:0;background:rgba(24,14,10,0.48);z-index:3;"></div>
      <div class="ui-layer">
        <div class="result-card">
          <div style="display:inline-flex;align-items:center;gap:12px;padding:6px 22px;border-radius:999px;background:#FFE17D;border:3px solid #26160F;font-size:18px;font-weight:900;color:#542B08;margin-bottom:10px;">
            {icon_trophy(24)}<span>八席淘汰赛 · 第 1 名</span>
          </div>
          <div style="font-size:52px;font-weight:900;color:#D9521A;letter-spacing:3px;margin-bottom:6px;">荣获冠军！</div>
          <div style="font-size:20px;font-weight:800;color:#5C3D28;margin-bottom:22px;">共战 8 轮 · 剩余 3 颗红心 · 最终夺冠阵容</div>

          <div style="display:flex;gap:24px;padding:18px 34px;border-radius:22px;background:rgba(130,210,95,0.22);border:2.5px solid rgba(62,126,48,0.28);margin-bottom:22px;">
            {pets_html}
          </div>

          <div style="width:100%;display:grid;grid-template-columns:1fr 1fr;gap:12px;margin-bottom:26px;">
            {rank_rows}
          </div>

          <div style="display:flex;gap:18px;">
            <div class="game-btn btn-battle primary" style="height:68px;font-size:24px;"><span>再来一局</span></div>
            <div class="game-btn btn-sell" style="height:68px;font-size:22px;"><span>查看完整榜单</span></div>
            <div class="game-btn btn-roll" style="height:68px;font-size:22px;"><span>返回主菜单</span></div>
          </div>
        </div>
      </div>
    '''
    return wrap_html(body, direction, w, h)


def build_codex_html(art: dict, direction: str, w: int, h: int) -> str:
    """Codex modal layout showcasing Turtle Pack Tier filtering + clean detail pane."""
    sticker = direction == "C"
    grid_pets = [
        ("ant", "蚂蚁", 1, 2, 2, False),
        ("beaver", "海狸", 1, 3, 2, False),
        ("cricket", "蟋蟀", 1, 1, 2, False),
        ("duck", "鸭子", 1, 2, 2, False),
        ("fish", "鱼", 1, 2, 3, False),
        ("horse", "马", 1, 2, 1, False),
        ("mosquito", "蚊子", 1, 2, 2, False),
        ("otter", "水獭", 1, 1, 4, True),
        ("pig", "猪", 1, 4, 1, False),
        ("pigeon", "鸽子", 1, 3, 2, False),
        ("crab", "螃蟹", 2, 4, 1, False),
        ("flamingo", "火烈鸟", 2, 3, 2, False),
    ]
    cards = []
    for pid, name, tier, atk, hp, active in grid_pets:
        border = "3.5px solid #D9640C" if active else "2px solid rgba(74,36,14,0.22)"
        bg = "#FFF0B8" if active else "#FFFBF0"
        cards.append(f'''<div style="display:flex;flex-direction:column;align-items:center;padding:12px 10px;border-radius:16px;background:{bg};border:{border};box-shadow:{'0 4px 0 #C45608' if active else '0 3px 0 rgba(74,36,14,0.12)'};">
          <div style="width:100%;display:flex;justify-content:space-between;align-items:center;margin-bottom:4px;">
            {icon_die(tier, 20)}
            <span style="font-size:13px;font-weight:900;color:#6E4528;">{atk}/{hp}</span>
          </div>
          {render_portrait_svg(art["pet"][pid], 74, sticker_outline=sticker, shadow=False)}
          <div style="margin-top:4px;font-size:16px;font-weight:900;color:#2E1A10;">{name}</div>
        </div>''')

    tabs = ["全部 (60)", "1阶", "2阶", "3阶", "4阶", "5阶", "6阶", "食物 (18)"]
    tabs_html = "".join(
        f'<div style="padding:8px 18px;border-radius:12px;font-size:16px;font-weight:900;background:{"#6E3A19" if i==1 else "rgba(74,36,14,0.10)"};color:{"#FFEBB8" if i==1 else "#4E2B14"};">{t}</div>'
        for i, t in enumerate(tabs)
    )

    body = f'''
      {bg_shop_svg(direction, w, h)}
      <div style="position:absolute;inset:0;background:rgba(24,14,10,0.54);z-index:3;"></div>
      <div class="ui-layer">
        <div class="result-card" style="width:1280px;height:740px;padding:28px 34px;align-items:stretch;">
          <!-- Header -->
          <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:16px;">
            <div style="display:flex;align-items:center;gap:14px;">
              <span style="font-size:32px;font-weight:900;color:#3B1F0F;">🐢 龟龟经典包 · 动物图鉴</span>
              <span style="padding:4px 14px;border-radius:999px;background:#FFE18A;border:2px solid #4A240E;font-size:15px;font-weight:900;color:#542B08;">60 动物 · 18 食物 · 11 装备</span>
            </div>
            <div style="width:46px;height:46px;border-radius:14px;background:#C93B4B;border:3px solid #3B1F0F;color:#FFF;display:flex;align-items:center;justify-content:center;font-size:24px;font-weight:900;">✕</div>
          </div>

          <!-- Tier Filter Tabs -->
          <div style="display:flex;gap:10px;margin-bottom:18px;">{tabs_html}</div>

          <!-- Split Grid + Inspector -->
          <div style="display:grid;grid-template-columns:1fr 370px;gap:24px;flex:1;min-height:0;">
            <div style="display:grid;grid-template-columns:repeat(4, 1fr);gap:14px;align-content:start;">
              {"".join(cards)}
            </div>
            <!-- Right Detail Sheet -->
            <div style="padding:22px;border-radius:22px;background:#FFFDF6;border:3px solid #593017;display:flex;flex-direction:column;justify-content:space-between;">
              <div>
                <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:14px;">
                  <div>
                    <div style="font-size:30px;font-weight:900;color:#8A3A14;">水獭</div>
                    <div style="font-size:15px;font-weight:800;color:#7A563C;">1 阶 · 购买触发 · 售价 3 金</div>
                  </div>
                  {icon_die(1, 30)}
                </div>
                <div style="display:flex;justify-content:center;padding:18px;border-radius:18px;background:linear-gradient(180deg,#BCE694 0%,#90CE66 100%);border:2.5px solid #5B9242;margin-bottom:14px;">
                  {render_portrait_svg(art["pet"]["otter"], 136, sticker_outline=sticker)}
                </div>
                <div style="display:flex;justify-content:center;margin-bottom:16px;">
                  {render_stat_badges(1, 4, direction, compact=False)}
                </div>
                <div style="display:flex;flex-direction:column;gap:8px;font-size:15px;line-height:1.45;color:#3B2214;font-weight:700;">
                  <div style="padding:8px 12px;border-radius:10px;background:#FFF3D4;"><b>Lv1：</b>随机使 1 名友军获得 +1 生命</div>
                  <div style="padding:8px 12px;border-radius:10px;background:#FFF3D4;"><b>Lv2：</b>随机使 2 名不同友军各 +1 生命</div>
                  <div style="padding:8px 12px;border-radius:10px;background:#FFF3D4;"><b>Lv3：</b>随机使 3 名不同友军各 +1 生命</div>
                </div>
              </div>
              <div style="text-align:center;font-size:14px;font-weight:800;color:#8A674C;">前期高性价比过渡与血量养成核心</div>
            </div>
          </div>
        </div>
      </div>
    '''
    return wrap_html(body, direction, w, h)


def main():
    art = load_all_art()
    print(f"Loaded real art_turtle primitives: {len(art['pet'])} pets, {len(art['food'])} foods, {len(art['perk'])} perks")

    jobs = []
    for d in ["A", "B", "C"]:
        dl = d.lower()
        jobs.append((f"dir-{dl}-shop-1600x900.png", build_shop_html(art, d, 1600, 900), 1600, 900))
        jobs.append((f"dir-{dl}-shop-1280x720.png", build_shop_html(art, d, 1280, 720), 1280, 720))
        jobs.append((f"dir-{dl}-battle-1600x900.png", build_battle_html(art, d, 1600, 900), 1600, 900))
        jobs.append((f"dir-{dl}-battle-1280x720.png", build_battle_html(art, d, 1280, 720), 1280, 720))
        jobs.append((f"dir-{dl}-lobby-1600x900.png", build_lobby_html(art, d, 1600, 900), 1600, 900))
        jobs.append((f"dir-{dl}-result-1600x900.png", build_result_html(art, d, 1600, 900), 1600, 900))
    jobs.append(("dir-b-codex-1600x900.png", build_codex_html(art, "B", 1600, 900), 1600, 900))

    with sync_playwright() as p:
        browser = p.chromium.launch()
        for filename, html, w, h in jobs:
            page = browser.new_page(viewport={"width": w, "height": h}, device_scale_factor=1)
            page.set_content(html, wait_until="load")
            out_path = OUT_DIR / filename
            page.screenshot(path=str(out_path))
            page.close()
            print(f"Rendered {out_path.name} ({w}x{h})")
        browser.close()


if __name__ == "__main__":
    main()
