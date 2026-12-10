#!/usr/bin/env python3
"""
Minimal mechanical regression guard and dual-background comparison renderer
for Super Auto Pets Turtle Pack native portraits (`src/autopets/art_turtle*.lua`).

Pure Python 3 standard library + Pillow (PIL) only (zero cv2 / numpy dependencies).

Features:
  1. Byte-exact non-allowlisted immutability guard across all `src/autopets/art_turtle*.lua`:
     every pet/token/food/perk entry outside `--allow` must match `--base <git-ref>`
     100% byte-for-byte, with no unexpected edits outside allowlisted entries.
  2. Strict schema & budget verification for allowlisted target entries:
     - layer count in 10..44
     - only the 17 verified Miliastra primitives:
       R, C, T, S4, S5, Ring, Chev, Cap, RT, RR, H, D, TR, G, Gm, HD, Arc
     - x, y in [-50, 50]; w, h in (0, 100]; valid 6-hex RGB, alpha in [0, 255],
       rz/rx/ry in [-360, 360]
  3. Binary foreground connected-component floating-island self-check on the real
     primitive + official sprite alpha rasterization (256x256, 8-connectivity,
     matches Beyond Simulator Ry*Rx*Rz + m_Rect sprite restoration 1:1).
  4. Dual-background Before-vs-After comparison sheet generator (`--render-out`):
     Compendium dark-blue (#002639) + In-Game sunlit meadow/ochre road/stone pad,
     including 1:1 (96px), 3x zoom (288px), and Lv/ATK/HP HUD badge mockup frames.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request
from collections import deque
from functools import lru_cache
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
ART_GLOB_DIR = Path("src/autopets")
OSS_SPRITE_BASE_URL = "https://oss.070077.xyz/images/sprite"
OSS_BORDER_BASE_URL = "https://oss.070077.xyz/images/border"
DEFAULT_SIM_CACHE_DIR = Path.home() / ".cache" / "beyond-simulator" / "images"

# The 17 verified Miliastra primitives (6 base + 11 pure-white tintable sprites)
PRIMITIVE_ALIAS_TO_ID: dict[str, int] = {
    "R": 100001,
    "C": 100002,
    "T": 100003,
    "S4": 100004,
    "S5": 100005,
    "Ring": 100006,
    "Chev": 100103,
    "Cap": 100157,
    "RT": 100181,
    "RR": 100182,
    "H": 100186,
    "D": 106025,
    "TR": 106026,
    "G": 106055,
    "Gm": 106056,
    "HD": 106081,
    "Arc": 106084,
}
VERIFIED_PRIMITIVE_IDS: frozenset[int] = frozenset(PRIMITIVE_ALIAS_TO_ID.values())

# Secondary v5 alias names defined in art_palette.lua (used when parsing header lines)
PALETTE_V5_HEADER_ATTRS: frozenset[str] = frozenset(
    set(PRIMITIVE_ALIAS_TO_ID.keys())
    | {"portrait", "food", "perk", "layer", "E", "Heart", "ThinRing", "Glow", "GlowMd", "HalfDisc"}
)

UNIT_POLYS_YUP: dict[int, list[tuple[float, float]]] = {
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

# Dual-background palette tokens (matching platform/turtle_theme.mjs & compendium)
COMPENDIUM_BG = (0x00, 0x26, 0x39)
COMPENDIUM_BORDER = (0x1B, 0x49, 0x70)
MEADOW_TOP = (0x44, 0x94, 0x0A)
MEADOW_LIGHT = (0x53, 0xA3, 0x0C)
DIRT_ROAD = (0xD5, 0xBA, 0x2F)
DIRT_EDGE = (0xBF, 0x9E, 0x24)
PAD_STONE = (0xBE, 0xB5, 0x9C)
PAD_SHADOW = (0x8C, 0x6B, 0x1A)


# ---------------------------------------------------------------------------
# Git & Lua source parsing helpers
# ---------------------------------------------------------------------------

def _git_list_art_files(repo_root: Path, ref: str) -> list[str]:
    proc = subprocess.run(
        ["git", "ls-tree", "-r", "--name-only", ref, "--", "src/autopets"],
        cwd=str(repo_root),
        capture_output=True,
        text=True,
        check=True,
    )
    return sorted(
        line.strip()
        for line in proc.stdout.splitlines()
        if re.fullmatch(r"src/autopets/art_turtle[^/]*\.lua", line.strip())
    )


def _wt_list_art_files(repo_root: Path) -> list[str]:
    base = repo_root / ART_GLOB_DIR
    return sorted(
        f"src/autopets/{p.name}"
        for p in base.glob("art_turtle*.lua")
        if p.is_file()
    )


def _git_show_bytes(repo_root: Path, ref: str, rel_path: str) -> bytes | None:
    proc = subprocess.run(
        ["git", "show", f"{ref}:{rel_path}"],
        cwd=str(repo_root),
        capture_output=True,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout


def _git_short_sha(repo_root: Path, ref: str) -> str:
    proc = subprocess.run(
        ["git", "rev-parse", "--short", ref],
        cwd=str(repo_root),
        capture_output=True,
        text=True,
    )
    return proc.stdout.strip() if proc.returncode == 0 else ref


def _strip_lua_comment(line: str) -> str:
    """Strip single-line `--` Lua comments while respecting quoted strings."""
    in_str: str | None = None
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if in_str is not None:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == in_str:
                in_str = None
            i += 1
            continue
        if ch in ('"', "'"):
            in_str = ch
            i += 1
            continue
        if ch == "-" and i + 1 < n and line[i + 1] == "-":
            return line[:i]
        i += 1
    return line


def _bracket_delta(code_line: str) -> int:
    """Count net change in `{}` + `()` outside strings on a comment-stripped line."""
    in_str: str | None = None
    delta = 0
    i = 0
    n = len(code_line)
    while i < n:
        ch = code_line[i]
        if in_str is not None:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == in_str:
                in_str = None
            i += 1
            continue
        if ch in ('"', "'"):
            in_str = ch
        elif ch in "{(":
            delta += 1
        elif ch in "})":
            delta -= 1
        i += 1
    return delta


ENTRY_START_RE = re.compile(r"^    ([a-z0-9_]+)\s*=\s*(P|food_def|perk_def)(?:\([^)]*\))?\s*(\(\{|\{)")
SECTION_RE = re.compile(r"^local\s+(food|perk)\s*=\s*\{")


def parse_art_file(raw_bytes: bytes, rel_path: str) -> dict[str, Any]:
    """
    Parse an `art_turtle*.lua` file into:
      - `blocks`: dict[(section, asset_id), exact_block_bytes]
      - `constructors`: dict[(section, asset_id), constructor_name]
      - `order`: list[(section, asset_id)]
      - `skeleton`: list[bytes] (all non-block lines, with placeholder markers for blocks)
    """
    lines = raw_bytes.splitlines(keepends=True)
    section = "pet"
    if rel_path.endswith("art_turtle.lua"):
        return {
            "blocks": {},
            "constructors": {},
            "order": [],
            "skeleton": lines,
            "is_index": True,
        }

    blocks: dict[tuple[str, str], bytes] = {}
    constructors: dict[tuple[str, str], str] = {}
    order: list[tuple[str, str]] = []
    skeleton: list[bytes] = []

    i = 0
    n = len(lines)
    while i < n:
        line_str = lines[i].decode("utf-8")
        m_sec = SECTION_RE.match(line_str)
        if m_sec:
            section = m_sec.group(1)
            skeleton.append(lines[i])
            i += 1
            continue

        m_entry = ENTRY_START_RE.match(line_str)
        if m_entry:
            asset_id = m_entry.group(1)
            ctor = m_entry.group(2)
            key = (section, asset_id)
            buf = [lines[i]]
            depth = _bracket_delta(_strip_lua_comment(line_str))
            i += 1
            while i < n and depth > 0:
                cur_str = lines[i].decode("utf-8")
                buf.append(lines[i])
                depth += _bracket_delta(_strip_lua_comment(cur_str))
                i += 1
            if depth != 0:
                raise ValueError(f"{rel_path}: unterminated asset block for {section}.{asset_id}")
            if key in blocks:
                raise ValueError(f"{rel_path}: duplicate asset block {section}.{asset_id}")
            blocks[key] = b"".join(buf)
            constructors[key] = ctor
            order.append(key)
            skeleton.append(f"__BLOCK__:{section}:{asset_id}\n".encode("utf-8"))
            continue

        skeleton.append(lines[i])
        i += 1

    return {
        "blocks": blocks,
        "constructors": constructors,
        "order": order,
        "skeleton": skeleton,
        "is_index": False,
    }


def _is_valid_v5_alias_line(line: str) -> bool:
    """Allow pure local alias bindings to verified `v5.*` constructors in header."""
    stripped = _strip_lua_comment(line).strip()
    m = re.fullmatch(r"local\s+([A-Za-z0-9_,\s]+)\s*=\s*([A-Za-z0-9_.,\s]+)", stripped)
    if not m:
        return False
    lhs = [tok.strip() for tok in m.group(1).split(",") if tok.strip()]
    rhs = [tok.strip() for tok in m.group(2).split(",") if tok.strip()]
    if not lhs or len(lhs) != len(rhs):
        return False
    for target, expr in zip(lhs, rhs):
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", target):
            return False
        m_rhs = re.fullmatch(r"v5\.([A-Za-z0-9_]+)", expr)
        if not m_rhs or m_rhs.group(1) not in PALETTE_V5_HEADER_ATTRS:
            return False
    return True


def _split_top_level_calls(body: str) -> list[tuple[str, str]]:
    """
    Extract top-level Lua constructor calls `Name(args)` or `v5.Name(args)` inside a `P({...})` body.
    Raises ValueError if stray unexpected tokens exist.
    """
    calls: list[tuple[str, str]] = []
    i = 0
    n = len(body)
    while i < n:
        ch = body[i]
        if ch in " \t\r\n,":
            i += 1
            continue
        m_name = re.match(r"(?:v5\.)?([A-Za-z_][A-Za-z0-9_]*)\s*\(", body[i:])
        if not m_name:
            snippet = body[i : i + 32].replace("\n", "\\n")
            raise ValueError(f"Unexpected token in portrait layer list near: {snippet!r}")
        name = m_name.group(1)
        arg_start = i + m_name.end()
        depth = 1
        j = arg_start
        in_str: str | None = None
        while j < n and depth > 0:
            c = body[j]
            if in_str is not None:
                if c == "\\" and j + 1 < n:
                    j += 2
                    continue
                if c == in_str:
                    in_str = None
                j += 1
                continue
            if c in ('"', "'"):
                in_str = c
            elif c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
            j += 1
        if depth != 0:
            raise ValueError(f"Unbalanced parentheses in call to {name}")
        calls.append((name, body[arg_start : j - 1]))
        i = j
    return calls


def _split_args(arg_str: str) -> list[str]:
    args: list[str] = []
    cur: list[str] = []
    in_str: str | None = None
    depth = 0
    i = 0
    n = len(arg_str)
    while i < n:
        ch = arg_str[i]
        if in_str is not None:
            cur.append(ch)
            if ch == "\\" and i + 1 < n:
                cur.append(arg_str[i + 1])
                i += 2
                continue
            if ch == in_str:
                in_str = None
            i += 1
            continue
        if ch in ('"', "'"):
            in_str = ch
            cur.append(ch)
        elif ch in "({":
            depth += 1
            cur.append(ch)
        elif ch in ")}":
            depth -= 1
            cur.append(ch)
        elif ch == "," and depth == 0:
            args.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
        i += 1
    tail = "".join(cur).strip()
    if tail or args:
        args.append(tail)
    return args


def _parse_num(token: str, field: str) -> float:
    if not re.fullmatch(r"[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?", token):
        raise ValueError(f"{field} is not a numeric literal: {token!r}")
    val = float(token)
    if not math.isfinite(val):
        raise ValueError(f"{field} is not finite: {token!r}")
    return val


def _parse_hex_rgb(token: str) -> tuple[int, int, int]:
    m_hex = re.fullmatch(r"0[xX]([0-9a-fA-F]{6})", token)
    if not m_hex:
        m_str = re.fullmatch(r"""["']#([0-9a-fA-F]{6})["']""", token)
        if not m_str:
            raise ValueError(f"invalid 6-digit hex RGB literal: {token!r}")
        hex_digits = m_str.group(1)
    else:
        hex_digits = m_hex.group(1)
    val = int(hex_digits, 16)
    return (val >> 16) & 0xFF, (val >> 8) & 0xFF, val & 0xFF


def parse_and_validate_v5_block(asset_id: str, block_bytes: bytes) -> tuple[list[dict[str, Any]], list[str]]:
    """
    Parse a v5 `P({ ... })` asset block strictly and validate every layer against:
      - 10..44 layer budget
      - 17 verified primitive whitelist (`R,C,T,S4,S5,Ring,Chev,Cap,RT,RR,H,D,TR,G,Gm,HD,Arc`)
      - x,y in [-50, 50], w,h in (0, 100], valid hex RGB, alpha in [0, 255], rz/rx/ry in [-360, 360]
    Returns `(layers, errors)`.
    """
    errors: list[str] = []
    text = block_bytes.decode("utf-8")
    stripped_lines = [_strip_lua_comment(line) for line in text.splitlines()]
    code = "\n".join(stripped_lines)

    m = re.match(
        r"^\s*" + re.escape(asset_id) + r"\s*=\s*P\s*\(\s*\{(.*)\}\s*\)\s*,?\s*$",
        code,
        re.S,
    )
    if not m:
        return [], [f"{asset_id}: block is not a valid v5 P({{...}}) portrait definition"]

    try:
        calls = _split_top_level_calls(m.group(1))
    except ValueError as exc:
        return [], [f"{asset_id}: {exc}"]

    if not (10 <= len(calls) <= 44):
        errors.append(f"{asset_id}: layer count {len(calls)} outside required range 10..44")

    layers: list[dict[str, Any]] = []
    for idx, (prim_name, arg_str) in enumerate(calls, start=1):
        where = f"{asset_id}[{idx}] ({prim_name})"
        if prim_name not in PRIMITIVE_ALIAS_TO_ID:
            errors.append(
                f"{where}: primitive {prim_name!r} not in 17-item verified whitelist "
                f"({','.join(PRIMITIVE_ALIAS_TO_ID.keys())})"
            )
            continue

        args = _split_args(arg_str)
        if not (5 <= len(args) <= 12):
            errors.append(f"{where}: expected 5..12 arguments, got {len(args)}")
            continue

        try:
            x = _parse_num(args[0], "x")
            y = _parse_num(args[1], "y")
            w = _parse_num(args[2], "w")
            h = _parse_num(args[3], "h")
            r, g, b = _parse_hex_rgb(args[4])
            rz = 0.0 if (len(args) < 6 or args[5] == "nil") else _parse_num(args[5], "rz")
            alpha = 255.0 if (len(args) < 7 or args[6] == "nil") else _parse_num(args[6], "alpha")
            sx = 1.0 if (len(args) < 8 or args[7] == "nil") else _parse_num(args[7], "sx")
            sy = 1.0 if (len(args) < 9 or args[8] == "nil") else _parse_num(args[8], "sy")
            itype: str | None = None
            if len(args) >= 10 and args[9] != "nil":
                m_it = re.fullmatch(r"""["'](basic|stretch|)["']""", args[9])
                if not m_it:
                    raise ValueError(f"invalid image_type literal: {args[9]!r}")
                itype = m_it.group(1)
            rx = 0.0 if (len(args) < 11 or args[10] == "nil") else _parse_num(args[10], "rx")
            ry = 0.0 if (len(args) < 12 or args[11] == "nil") else _parse_num(args[11], "ry")
        except ValueError as exc:
            errors.append(f"{where}: {exc}")
            continue

        if not (-50.0 <= x <= 50.0 and -50.0 <= y <= 50.0):
            errors.append(f"{where}: center ({x}, {y}) outside [-50, 50]")
        if not (0.0 < w <= 100.0 and 0.0 < h <= 100.0):
            errors.append(f"{where}: size ({w}, {h}) outside (0, 100]")
        if not (-360.0 <= rz <= 360.0 and -360.0 <= rx <= 360.0 and -360.0 <= ry <= 360.0):
            errors.append(f"{where}: rotation (rz={rz}, rx={rx}, ry={ry}) outside [-360, 360]")
        if not (0.0 <= alpha <= 255.0):
            errors.append(f"{where}: alpha {alpha} outside [0, 255]")
        if sx == 0.0 or sy == 0.0:
            errors.append(f"{where}: zero scale (sx={sx}, sy={sy})")

        layers.append({
            "image": PRIMITIVE_ALIAS_TO_ID[prim_name],
            "prim": prim_name,
            "x": x,
            "y": y,
            "w": w,
            "h": h,
            "r": r,
            "g": g,
            "b": b,
            "rz": rz,
            "a": alpha,
            "sx": sx,
            "sy": sy,
            "image_type": itype,
            "rx": rx,
            "ry": ry,
        })

    return layers, errors


# ---------------------------------------------------------------------------
# Pure Python + PIL Beyond-Simulator-accurate rasterizer (zero cv2/numpy)
# ---------------------------------------------------------------------------

def _resolve_cache_dirs() -> list[Path]:
    dirs: list[Path] = []
    for key in ("SAP_PRIM_CACHE_DIR", "QXQY_IMAGE_CACHE_DIR"):
        raw = os.environ.get(key, "").strip()
        if raw:
            dirs.append(Path(raw).expanduser())
    sim_scratch = os.environ.get("MILIASTRA_SIM_SCRATCH", "").strip()
    if sim_scratch:
        dirs.append(Path(sim_scratch).expanduser() / "image-cache")
    dirs.append(DEFAULT_SIM_CACHE_DIR)
    seen: set[str] = set()
    out: list[Path] = []
    for d in dirs:
        s = str(d)
        if s not in seen:
            seen.add(s)
            out.append(d)
    return out


def _writable_cache_dir() -> Path:
    for key in ("SAP_PRIM_CACHE_DIR", "QXQY_IMAGE_CACHE_DIR"):
        raw = os.environ.get(key, "").strip()
        if raw:
            p = Path(raw).expanduser()
            p.mkdir(parents=True, exist_ok=True)
            return p
    p = DEFAULT_SIM_CACHE_DIR / "sap-prim-cache"
    p.mkdir(parents=True, exist_ok=True)
    return p


def _find_cached_file(filename: str, kind: str) -> Path | None:
    sub_v1 = "sprite-v1" if kind == "sprite" else "border-v1"
    for root in _resolve_cache_dirs():
        if not root.exists():
            continue
        candidates = (
            root / filename,
            root / kind / filename,
            root / sub_v1 / filename,
            root / "sap-prim-cache" / kind / filename,
            root / "sap-prim-cache" / filename,
        )
        for cand in candidates:
            if cand.is_file() and cand.stat().st_size > 0:
                return cand
        v1_dir = root / sub_v1
        if v1_dir.is_dir():
            for nested in sorted(v1_dir.glob(f"*/{filename}")):
                if nested.is_file() and nested.stat().st_size > 0:
                    return nested
    return None


def _download_atomic(url: str, dest: Path, timeout: float = 15.0) -> bool:
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = dest.with_name(f".{dest.name}.tmp.{os.getpid()}")
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "SuperAutoPets-ArtGuard/1.0"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if getattr(resp, "status", 200) != 200:
                return False
            data = resp.read()
        if not data:
            return False
        tmp_path.write_bytes(data)
        os.replace(tmp_path, dest)
        return True
    except urllib.error.HTTPError as exc:
        if tmp_path.exists():
            tmp_path.unlink(missing_ok=True)
        if exc.code == 404:
            return False
        raise
    except Exception:
        if tmp_path.exists():
            tmp_path.unlink(missing_ok=True)
        raise


def _ensure_sprite_assets(image_id: int) -> tuple[Path, Path | None]:
    png_name = f"{image_id}.png"
    json_name = f"{image_id}.json"
    png_path = _find_cached_file(png_name, "sprite")
    json_path = _find_cached_file(json_name, "border")

    if png_path is None:
        dest_png = _writable_cache_dir() / "sprite" / png_name
        if _download_atomic(f"{OSS_SPRITE_BASE_URL}/{png_name}", dest_png):
            png_path = dest_png
    if png_path is None:
        raise FileNotFoundError(
            f"Missing sprite PNG for primitive {image_id} "
            f"(searched {[str(d) for d in _resolve_cache_dirs()]})"
        )

    if json_path is None:
        dest_json = _writable_cache_dir() / "border" / json_name
        try:
            if _download_atomic(f"{OSS_BORDER_BASE_URL}/{json_name}", dest_json):
                json_path = dest_json
        except Exception:
            json_path = None
    return png_path, json_path


@lru_cache(maxsize=64)
def _load_padded_alpha_template(image_id: int) -> tuple[Image.Image, int, int, int]:
    """
    Return `(padded_L_mask, active_w, active_h, pad)` for any of the 17 verified primitives.
    Base primitives (100001..100006) are generated analytically via 4x supersampled PIL draw;
    official sprites are restored to their full `m_Rect` canvas using `textureRectOffset`.
    """
    pad = 2
    if image_id in (100001, 100002, 100003, 100004, 100005, 100006):
        base_sz = 256
        hi = base_sz * 4
        hi_img = Image.new("L", (hi, hi), 0)
        draw = ImageDraw.Draw(hi_img)
        if image_id == 100001:
            draw.rectangle([0, 0, hi - 1, hi - 1], fill=255)
        elif image_id == 100002:
            draw.ellipse([0, 0, hi - 1, hi - 1], fill=255)
        elif image_id == 100006:
            draw.ellipse([0, 0, hi - 1, hi - 1], fill=255)
            inset = int(round(hi * 0.1))  # inner radius 0.8 -> 10% inset each side
            draw.ellipse([inset, inset, hi - 1 - inset, hi - 1 - inset], fill=0)
        else:
            poly = UNIT_POLYS_YUP[image_id]
            pts = [((vx + 0.5) * hi, (0.5 - vy) * hi) for vx, vy in poly]
            draw.polygon(pts, fill=255)
        core = hi_img.resize((base_sz, base_sz), Image.Resampling.LANCZOS)
        padded = Image.new("L", (base_sz + 2 * pad, base_sz + 2 * pad), 0)
        padded.paste(core, (pad, pad))
        return padded, base_sz, base_sz, pad

    png_path, json_path = _ensure_sprite_assets(image_id)
    img = Image.open(png_path).convert("RGBA")
    if json_path is not None and json_path.exists():
        meta = json.loads(json_path.read_text(encoding="utf-8"))
        rect = meta.get("m_Rect", {})
        off = meta.get("m_RD", {}).get("textureRectOffset", {})
        tex = meta.get("m_RD", {}).get("textureRect", {})
        width = round(float(rect.get("width", img.width)))
        height = round(float(rect.get("height", img.height)))
        ox = round(float(off.get("X", 0)))
        bottom = round(float(off.get("Y", 0)))
        th = round(float(tex.get("height", img.height)))
        if img.width == width and img.height == height:
            canvas = img
        else:
            canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
            canvas.paste(img, (ox, height - bottom - th))
    else:
        canvas = img

    raw = canvas.tobytes()
    cw, ch = canvas.size
    alpha_buf = bytearray(cw * ch)
    for idx in range(cw * ch):
        off4 = idx * 4
        lum = raw[off4] + raw[off4 + 1] + raw[off4 + 2]
        a = raw[off4 + 3]
        alpha_buf[idx] = (a * lum + 382) // 765
    core = Image.frombytes("L", (cw, ch), bytes(alpha_buf))
    padded = Image.new("L", (cw + 2 * pad, ch + 2 * pad), 0)
    padded.paste(core, (pad, pad))
    return padded, cw, ch, pad


def rotation_matrix_2d(rx_deg: float, ry_deg: float, rz_deg: float) -> tuple[float, float, float, float]:
    """Exact 2D orthographic projection of Ry * Rx * Rz matching Beyond Simulator."""
    rz = math.radians(rz_deg)
    cos_z = math.cos(rz)
    sin_z = math.sin(rz)
    rx = math.radians(rx_deg % 360.0) if rx_deg else 0.0
    ry = math.radians(ry_deg % 360.0) if ry_deg else 0.0
    cx = math.cos(rx) if rx else 1.0
    sx = math.sin(rx) if rx else 0.0
    cy = math.cos(ry) if ry else 1.0
    sy = math.sin(ry) if ry else 0.0

    a = cy * cos_z + sy * sx * sin_z
    b = cx * sin_z
    c = -cy * sin_z + sy * sx * cos_z
    d = cx * cos_z
    return a, b, c, d


def render_layers_rgba(
    layers: list[dict[str, Any]],
    size_px: int,
    bg_rgba: tuple[int, int, int, int] = (0, 0, 0, 0),
    coord_span: float = 100.0,
    mirrored: bool = False,
    supersample: int = 2,
) -> Image.Image:
    """Render v5 portrait layers to an RGBA PIL Image matching Beyond Simulator geometry."""
    hi = size_px * supersample
    canvas = Image.new("RGBA", (hi, hi), bg_rgba)
    scale = hi / coord_span
    half_px = hi * 0.5

    for layer in layers:
        img_id = int(layer["image"])
        x = float(layer["x"])
        y = float(layer["y"])
        w = float(layer["w"]) * abs(float(layer.get("sx", 1.0)))
        h = float(layer["h"]) * abs(float(layer.get("sy", 1.0)))
        rz = float(layer.get("rz", 0.0))
        rx = float(layer.get("rx", 0.0))
        ry = float(layer.get("ry", 0.0))
        a_255 = float(layer.get("a", 255.0))
        if w <= 0.15 or h <= 0.15 or a_255 <= 0.5:
            continue

        a, b, c, d = rotation_matrix_2d(rx, ry, rz)
        if float(layer.get("sx", 1.0)) < 0:
            a, b = -a, -b
        if float(layer.get("sy", 1.0)) < 0:
            c, d = -c, -d
        if mirrored:
            x = -x
            a, c = -a, -c

        det = a * d - b * c
        if abs(det) < 1e-6:
            continue

        hw, hh = w * 0.5, h * 0.5
        ex = abs(a) * hw + abs(c) * hh
        ey = abs(b) * hw + abs(d) * hh
        x0 = max(0, int(math.floor(half_px + (x - ex) * scale)) - 2)
        y0 = max(0, int(math.floor(half_px - (y + ey) * scale)) - 2)
        x1 = min(hi, int(math.ceil(half_px + (x + ex) * scale)) + 2)
        y1 = min(hi, int(math.ceil(half_px - (y - ey) * scale)) + 2)
        rw, rh = x1 - x0, y1 - y0
        if rw <= 0 or rh <= 0:
            continue

        tpl, sw, sh, pad = _load_padded_alpha_template(img_id)
        inv_det = 1.0 / det
        ia = d * inv_det
        ic = -c * inv_det
        ib = -b * inv_det
        id_ = a * inv_det

        # Continuous output ROI coords (px, py) -> continuous padded template coords
        wx0 = (x0 - half_px) / scale - x
        wy0 = (half_px - y0) / scale - y
        lx0 = ia * wx0 + ic * wy0
        ly0 = ib * wx0 + id_ * wy0

        dwx = 1.0 / scale
        dwy = -1.0 / scale
        sx_scale = sw / w
        sy_scale = sh / h

        matrix = (
            ia * dwx * sx_scale,
            ic * dwy * sx_scale,
            pad + ((lx0 + hw) / w) * sw,
            -ib * dwx * sy_scale,
            -id_ * dwy * sy_scale,
            pad + ((-ly0 + hh) / h) * sh,
        )
        mask = tpl.transform(
            (rw, rh),
            Image.Transform.AFFINE,
            matrix,
            resample=Image.Resampling.BILINEAR,
        )
        if a_255 < 254.5:
            af = max(0.0, min(1.0, a_255 / 255.0))
            mask = mask.point(lambda p, f=af: int(p * f + 0.5))

        layer_img = Image.new("RGBA", (rw, rh), (int(layer["r"]), int(layer["g"]), int(layer["b"]), 255))
        layer_img.putalpha(mask)
        canvas.alpha_composite(layer_img, (x0, y0))

    if supersample > 1:
        canvas = canvas.resize((size_px, size_px), Image.Resampling.LANCZOS)
    return canvas


# ---------------------------------------------------------------------------
# Pure-Python 8-connected foreground component analysis
# ---------------------------------------------------------------------------

def analyze_connected_components(
    layers: list[dict[str, Any]],
    size_px: int = 256,
    alpha_threshold: int = 128,
    min_area: int = 16,
) -> dict[str, Any]:
    """
    Rasterize `layers` at `size_px x size_px` (2x supersampled) and find all
    8-connected foreground components with pixel area >= `min_area`.
    """
    rgba = render_layers_rgba(layers, size_px, bg_rgba=(0, 0, 0, 0), supersample=2)
    alpha_bytes = rgba.getchannel("A").tobytes()
    fg = [b >= alpha_threshold for b in alpha_bytes]
    visited = bytearray(size_px * size_px)

    components: list[dict[str, Any]] = []
    neighbors = (
        (-1, -1), (0, -1), (1, -1),
        (-1, 0),           (1, 0),
        (-1, 1),  (0, 1),  (1, 1),
    )

    for y in range(size_px):
        row_off = y * size_px
        for x in range(size_px):
            idx = row_off + x
            if not fg[idx] or visited[idx]:
                continue
            visited[idx] = 1
            q: deque[tuple[int, int]] = deque([(x, y)])
            area = 0
            min_x = max_x = x
            min_y = max_y = y
            while q:
                cx, cy = q.popleft()
                area += 1
                if cx < min_x:
                    min_x = cx
                if cx > max_x:
                    max_x = cx
                if cy < min_y:
                    min_y = cy
                if cy > max_y:
                    max_y = cy
                for dx, dy in neighbors:
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < size_px and 0 <= ny < size_px:
                        nidx = ny * size_px + nx
                        if fg[nidx] and not visited[nidx]:
                            visited[nidx] = 1
                            q.append((nx, ny))
            if area >= min_area:
                wx0 = round((min_x / size_px - 0.5) * 100.0, 1)
                wx1 = round((max_x / size_px - 0.5) * 100.0, 1)
                wy1 = round((0.5 - min_y / size_px) * 100.0, 1)
                wy0 = round((0.5 - max_y / size_px) * 100.0, 1)
                components.append({
                    "area": area,
                    "bbox_px": (min_x, min_y, max_x, max_y),
                    "bbox_world": (wx0, wy0, wx1, wy1),
                })

    components.sort(key=lambda c: c["area"], reverse=True)
    return {
        "component_count": len(components),
        "main_area": components[0]["area"] if components else 0,
        "islands": components[1:],
        "components": components,
    }


# ---------------------------------------------------------------------------
# Dual-background Before-vs-After comparison renderer
# ---------------------------------------------------------------------------

_FONT_CACHE: dict[tuple[int, bool], ImageFont.FreeTypeFont | ImageFont.ImageFont] = {}


def _get_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    key = (size, bold)
    if key in _FONT_CACHE:
        return _FONT_CACHE[key]
    paths = (
        [
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
            "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
        ]
        if bold
        else [
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
        ]
    )
    for p in paths:
        if Path(p).is_file():
            try:
                f = ImageFont.truetype(p, size)
                _FONT_CACHE[key] = f
                return f
            except OSError:
                pass
    f = ImageFont.load_default()
    _FONT_CACHE[key] = f
    return f


def _make_compendium_tile(portrait: Image.Image, size: int) -> Image.Image:
    tile = Image.new("RGBA", (size, size), (*COMPENDIUM_BG, 255))
    draw = ImageDraw.Draw(tile)
    # Subtle compendium radial-like card bevel
    pad = max(2, size // 32)
    draw.rounded_rectangle(
        [pad, pad, size - 1 - pad, size - 1 - pad],
        radius=max(6, size // 12),
        fill=(*COMPENDIUM_BG, 255),
        outline=(*COMPENDIUM_BORDER, 255),
        width=max(2, size // 64),
    )
    pet = portrait if portrait.size == (size, size) else portrait.resize((size, size), Image.Resampling.LANCZOS)
    tile.alpha_composite(pet)
    return tile


def _make_ingame_tile(portrait: Image.Image, size: int, with_hud: bool = False) -> Image.Image:
    """In-game sunlit meadow + ochre dirt road + stone pedestal pad, optional Lv/ATK/HP HUD mockup."""
    tile = Image.new("RGBA", (size, size), (*MEADOW_LIGHT, 255))
    draw = ImageDraw.Draw(tile)

    # Top sunlit meadow band & subtle checkerboard grass stripes
    road_top = int(size * 0.42)
    road_bot = int(size * 0.88)
    draw.rectangle([0, 0, size, road_top], fill=(*MEADOW_TOP, 255))
    stripe_w = max(8, size // 8)
    for sx in range(0, size, stripe_w * 2):
        draw.rectangle([sx, 0, sx + stripe_w, road_top], fill=(*MEADOW_LIGHT, 255))
    # Ochre dirt road band
    draw.rectangle([0, road_top, size, road_bot], fill=(*DIRT_ROAD, 255))
    draw.rectangle([0, road_top, size, road_top + max(2, size // 48)], fill=(*DIRT_EDGE, 255))
    draw.rectangle([0, road_bot - max(2, size // 48), size, road_bot], fill=(*DIRT_EDGE, 255))
    # Lower grass lip
    draw.rectangle([0, road_bot, size, size], fill=(*MEADOW_TOP, 255))

    # Ground stone pedestal shadow & pad under pet feet
    pad_cx = size // 2
    pad_cy = int(size * 0.80)
    pad_rx = int(size * 0.36)
    pad_ry = int(size * 0.10)
    sh_off = max(2, size // 40)
    draw.ellipse(
        [pad_cx - pad_rx, pad_cy - pad_ry + sh_off, pad_cx + pad_rx, pad_cy + pad_ry + sh_off],
        fill=(*PAD_SHADOW, 255),
    )
    draw.ellipse(
        [pad_cx - pad_rx, pad_cy - pad_ry, pad_cx + pad_rx, pad_cy + pad_ry],
        fill=(*PAD_STONE, 255),
        outline=(0x7B, 0x6F, 0x58, 255),
        width=max(1, size // 96),
    )

    # Place pet slightly above pad center so feet sit naturally on the stone pad
    pet_sz = int(size * (0.80 if with_hud else 0.88))
    pet = portrait.resize((pet_sz, pet_sz), Image.Resampling.LANCZOS)
    px = (size - pet_sz) // 2
    py = int(size * (0.08 if with_hud else 0.05))
    tile.alpha_composite(pet, (px, py))

    if with_hud:
        # Top-left Lv pill (#1A1410 + #FFD34E)
        lv_w = int(size * 0.30)
        lv_h = int(size * 0.13)
        m = int(size * 0.04)
        draw.rounded_rectangle(
            [m, m, m + lv_w, m + lv_h],
            radius=max(6, lv_h // 2),
            fill=(0x1A, 0x14, 0x10, 240),
            outline=(0xFF, 0xD3, 0x4E, 255),
            width=2,
        )
        f_lv = _get_font(max(12, int(size * 0.068)), bold=True)
        draw.text((m + lv_w // 2, m + lv_h // 2), "Lv 1", fill=(0xFF, 0xD3, 0x4E, 255), font=f_lv, anchor="mm")

        # Bottom-left Attack badge & Bottom-right Health badge
        badge_r = int(size * 0.115)
        by = size - m - badge_r
        bx_atk = m + badge_r
        bx_hp = size - m - badge_r
        f_stat = _get_font(max(14, int(size * 0.095)), bold=True)

        # Attack badge (warm orange-gold disc with crisp dark border)
        draw.ellipse(
            [bx_atk - badge_r, by - badge_r, bx_atk + badge_r, by + badge_r],
            fill=(0xFF, 0x8C, 0x1A, 255),
            outline=(0x08, 0x00, 0x00, 255),
            width=3,
        )
        draw.text((bx_atk, by), "4", fill=(255, 255, 255, 255), font=f_stat, anchor="mm")

        # Health badge (crimson disc with crisp dark border)
        draw.ellipse(
            [bx_hp - badge_r, by - badge_r, bx_hp + badge_r, by + badge_r],
            fill=(0xE5, 0x35, 0x35, 255),
            outline=(0x08, 0x00, 0x00, 255),
            width=3,
        )
        draw.text((bx_hp, by), "4", fill=(255, 255, 255, 255), font=f_stat, anchor="mm")

    draw.rectangle([0, 0, size - 1, size - 1], outline=(0x2B, 0x24, 0x1E, 255), width=2)
    return tile


def render_comparison_sheet(
    asset_id: str,
    before_layers: list[dict[str, Any]],
    after_layers: list[dict[str, Any]],
    before_cc: dict[str, Any],
    after_cc: dict[str, Any],
    base_label: str,
    out_path: Path,
) -> Image.Image:
    """
    Render a high-clarity Before vs After dual-background sheet for `asset_id`:
      Columns:
        1. Compendium #002639 (1:1 96px)
        2. Compendium #002639 (3x 288px)
        3. In-Game Board/Stone Pad (1:1 96px)
        4. In-Game Board/Stone Pad (3x 288px)
        5. In-Game HUD Frame (Lv/ATK/HP 288px)
    """
    pad = 16
    gap = 14
    header_h = 46
    col_header_h = 26
    row_label_w = 132
    row_h = 288

    col_specs = [
        ("Compendium 1:1 (96px)", 96, "comp"),
        ("Compendium 3x (288px)", 288, "comp"),
        ("Board 1:1 (96px)", 96, "board"),
        ("Board 3x (288px)", 288, "board"),
        ("HUD Mockup (288px)", 288, "hud"),
    ]
    col_widths = [max(132, sz) for _, sz, _ in col_specs]
    total_w = pad * 2 + row_label_w + sum(col_widths) + gap * len(col_widths)
    total_h = pad * 2 + header_h + col_header_h + row_h * 2 + gap * 2

    sheet = Image.new("RGBA", (total_w, total_h), (0x16, 0x1B, 0x22, 255))
    draw = ImageDraw.Draw(sheet)

    f_title = _get_font(20, bold=True)
    f_col = _get_font(12, bold=True)
    f_row = _get_font(15, bold=True)
    f_sub = _get_font(12, bold=False)

    same_flag = "UNCHANGED" if before_layers == after_layers else "MODIFIED"
    title = (
        f"{asset_id.upper()}  |  Before ({base_label}): {len(before_layers)}L CC={before_cc['component_count']}  "
        f"->  After (working tree): {len(after_layers)}L CC={after_cc['component_count']}  [{same_flag}]"
    )
    draw.text((pad, pad + 10), title, fill=(0xF0, 0xF6, 0xFC, 255), font=f_title)

    # Column headers
    cx = pad + row_label_w + gap
    col_y = pad + header_h
    for (col_title, _, _), cw in zip(col_specs, col_widths):
        draw.text((cx + cw // 2, col_y + col_header_h // 2), col_title, fill=(0xB8, 0xD6, 0xEE, 255), font=f_col, anchor="mm")
        cx += cw + gap

    rows = [
        ("BEFORE", f"ref: {base_label}", f"{len(before_layers)}L | CC={before_cc['component_count']}", before_layers, before_cc),
        ("AFTER", "working tree", f"{len(after_layers)}L | CC={after_cc['component_count']}", after_layers, after_cc),
    ]

    for r_idx, (tag, sub1, sub2, layers, cc) in enumerate(rows):
        ry = pad + header_h + col_header_h + r_idx * (row_h + gap)
        # Row label card
        cc_ok = cc["component_count"] == 1
        accent = (0x3F, 0xB9, 0x50, 255) if cc_ok else (0xF8, 0x51, 0x49, 255)
        draw.rounded_rectangle(
            [pad, ry, pad + row_label_w, ry + row_h],
            radius=10,
            fill=(0x21, 0x26, 0x2D, 255),
            outline=accent,
            width=2,
        )
        draw.text((pad + row_label_w // 2, ry + row_h // 2 - 28), tag, fill=(255, 255, 255, 255), font=f_row, anchor="mm")
        draw.text((pad + row_label_w // 2, ry + row_h // 2), sub1, fill=(0x8B, 0x94, 0x9E, 255), font=f_sub, anchor="mm")
        draw.text((pad + row_label_w // 2, ry + row_h // 2 + 24), sub2, fill=accent, font=f_col, anchor="mm")
        status_txt = "CC=1 OK" if cc_ok else f"ISLANDS: {len(cc['islands'])}"
        draw.text((pad + row_label_w // 2, ry + row_h // 2 + 46), status_txt, fill=accent, font=f_col, anchor="mm")

        # Render portrait once at 288px (2x supersampled -> 576px internal) and 96px (2x -> 192px)
        pet_288 = render_layers_rgba(layers, 288, bg_rgba=(0, 0, 0, 0), supersample=2)
        pet_96 = render_layers_rgba(layers, 96, bg_rgba=(0, 0, 0, 0), supersample=2)

        cx = pad + row_label_w + gap
        for (_, sz, mode), cw in zip(col_specs, col_widths):
            pet_src = pet_96 if sz == 96 else pet_288
            if mode == "comp":
                tile = _make_compendium_tile(pet_src, sz)
            elif mode == "board":
                tile = _make_ingame_tile(pet_src, sz, with_hud=False)
            else:
                tile = _make_ingame_tile(pet_src, sz, with_hud=True)
            tx = cx + (cw - sz) // 2
            ty = ry + (row_h - sz) // 2
            sheet.paste(tile, (tx, ty))
            cx += cw + gap

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(out_path, format="PNG", optimize=True)
    return sheet


# ---------------------------------------------------------------------------
# Guard orchestration & CLI
# ---------------------------------------------------------------------------

def run_guard(
    repo_root: Path,
    base_ref: str,
    allow_ids: set[str],
    render_out: Path | None = None,
    render_ids: list[str] | None = None,
    cc_min_area: int = 16,
) -> tuple[int, dict[str, Any]]:
    base_files = _git_list_art_files(repo_root, base_ref)
    wt_files = _wt_list_art_files(repo_root)
    all_files = sorted(set(base_files) | set(wt_files))

    errors: list[str] = []
    stats: dict[str, Any] = {
        "base_ref": base_ref,
        "base_sha": _git_short_sha(repo_root, base_ref),
        "allow": sorted(allow_ids),
        "files_checked": len(all_files),
        "total_entries_checked": 0,
        "non_allow_entries_checked": 0,
        "non_allow_byte_identical": 0,
        "targets": {},
        "rendered_files": [],
    }

    base_blocks_by_id: dict[str, bytes] = {}
    wt_blocks_by_id: dict[str, bytes] = {}
    found_allow_ids: set[str] = set()

    for rel_path in all_files:
        base_bytes = _git_show_bytes(repo_root, base_ref, rel_path)
        wt_path = repo_root / rel_path
        wt_bytes = wt_path.read_bytes() if wt_path.is_file() else None

        if base_bytes is None:
            errors.append(f"Unexpected new art file not in {base_ref}: {rel_path}")
            continue
        if wt_bytes is None:
            errors.append(f"Art file deleted relative to {base_ref}: {rel_path}")
            continue

        base_parsed = parse_art_file(base_bytes, rel_path)
        wt_parsed = parse_art_file(wt_bytes, rel_path)

        if base_parsed["is_index"]:
            if base_bytes != wt_bytes:
                errors.append(f"{rel_path}: index file modified relative to {base_ref}")
            continue

        base_keys = set(base_parsed["blocks"].keys())
        wt_keys = set(wt_parsed["blocks"].keys())
        if base_keys != wt_keys:
            added = sorted(f"{s}.{aid}" for s, aid in (wt_keys - base_keys))
            removed = sorted(f"{s}.{aid}" for s, aid in (base_keys - wt_keys))
            errors.append(f"{rel_path}: asset key set changed (added={added}, removed={removed})")

        file_has_allowed = any(aid in allow_ids and sec == "pet" for sec, aid in wt_keys)

        # Verify non-block skeleton (headers/comments/structure)
        if base_parsed["skeleton"] != wt_parsed["skeleton"]:
            if not file_has_allowed or len(base_parsed["skeleton"]) != len(wt_parsed["skeleton"]):
                errors.append(f"{rel_path}: non-block lines modified outside allowlisted asset blocks")
            else:
                for ln_idx, (b_line, w_line) in enumerate(zip(base_parsed["skeleton"], wt_parsed["skeleton"]), start=1):
                    if b_line != w_line:
                        w_str = w_line.decode("utf-8", errors="replace")
                        if not _is_valid_v5_alias_line(w_str):
                            errors.append(
                                f"{rel_path}: disallowed non-block edit at skeleton entry #{ln_idx}: {w_str.strip()!r}"
                            )

        # Verify every asset block
        for key in sorted(base_keys & wt_keys):
            section, asset_id = key
            b_blk = base_parsed["blocks"][key]
            w_blk = wt_parsed["blocks"][key]
            stats["total_entries_checked"] += 1

            if section == "pet":
                base_blocks_by_id[asset_id] = b_blk
                wt_blocks_by_id[asset_id] = w_blk

            is_allowed = (section == "pet" and asset_id in allow_ids)
            if not is_allowed:
                stats["non_allow_entries_checked"] += 1
                if b_blk != w_blk:
                    errors.append(f"{rel_path}: non-allowlisted entry {section}.{asset_id} differs from {base_ref}")
                else:
                    stats["non_allow_byte_identical"] += 1
                continue

            found_allow_ids.add(asset_id)
            layers, v_errs = parse_and_validate_v5_block(asset_id, w_blk)
            errors.extend(v_errs)

            cc_info = (
                analyze_connected_components(layers, size_px=256, alpha_threshold=128, min_area=cc_min_area)
                if layers
                else {"component_count": 0, "main_area": 0, "islands": []}
            )
            if cc_info["component_count"] != 1:
                island_desc = [
                    f"area={isl['area']}px world={isl['bbox_world']}"
                    for isl in cc_info["islands"]
                ]
                errors.append(
                    f"{asset_id}: foreground connectivity failed "
                    f"(components={cc_info['component_count']}, main={cc_info['main_area']}px, islands={island_desc})"
                )

            stats["targets"][asset_id] = {
                "file": rel_path,
                "changed": b_blk != w_blk,
                "layers": len(layers),
                "component_count": cc_info["component_count"],
                "main_area": cc_info["main_area"],
                "island_count": len(cc_info["islands"]),
                "islands": cc_info["islands"],
                "schema_errors": len(v_errs),
            }

    missing_allow = sorted(allow_ids - found_allow_ids)
    if missing_allow:
        errors.append(f"Allowlisted pet IDs not found in src/autopets/art_turtle*.lua: {missing_allow}")

    # Optional Before-vs-After dual-background comparison sheets
    if render_out is not None:
        ids_to_render = render_ids if render_ids else sorted(allow_ids)
        rendered_sheets: list[Image.Image] = []
        for aid in ids_to_render:
            if aid not in base_blocks_by_id or aid not in wt_blocks_by_id:
                errors.append(f"--render-out: pet ID {aid!r} not found in art_turtle*.lua")
                continue
            b_layers, b_errs = parse_and_validate_v5_block(aid, base_blocks_by_id[aid])
            w_layers, w_errs = parse_and_validate_v5_block(aid, wt_blocks_by_id[aid])
            if b_errs or w_errs:
                errors.extend(b_errs + w_errs)
                continue
            b_cc = analyze_connected_components(b_layers, size_px=256, alpha_threshold=128, min_area=cc_min_area)
            w_cc = analyze_connected_components(w_layers, size_px=256, alpha_threshold=128, min_area=cc_min_area)
            out_file = render_out / f"{aid}_compare.png"
            sheet = render_comparison_sheet(
                aid, b_layers, w_layers, b_cc, w_cc, stats["base_sha"], out_file
            )
            rendered_sheets.append(sheet)
            stats["rendered_files"].append(str(out_file))

        if len(rendered_sheets) > 1:
            ov_w = max(im.width for im in rendered_sheets)
            ov_h = sum(im.height for im in rendered_sheets) + 12 * (len(rendered_sheets) - 1)
            overview = Image.new("RGB", (ov_w, ov_h), (0x0D, 0x11, 0x17))
            y_cur = 0
            for im in rendered_sheets:
                overview.paste(im.convert("RGB"), (0, y_cur))
                y_cur += im.height + 12
            ov_path = render_out / "comparison_overview.png"
            overview.save(ov_path, format="PNG", optimize=True)
            stats["rendered_files"].append(str(ov_path))

    stats["errors"] = errors
    stats["pass"] = len(errors) == 0
    return (0 if stats["pass"] else 1), stats


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Turtle Pack pet art mechanical regression guard & dual-background comparison renderer."
    )
    parser.add_argument("--base", default="HEAD", help="Git ref for byte-exact baseline comparison (default: HEAD)")
    parser.add_argument(
        "--allow",
        default="",
        help="Comma-separated pet IDs allowed to differ from --base (e.g. pig,gorilla)",
    )
    parser.add_argument(
        "--render-out",
        default=None,
        help="Optional output directory for Before-vs-After dual-background comparison PNGs",
    )
    parser.add_argument(
        "--ids",
        default=None,
        help="Comma-separated pet IDs to render when --render-out is set (defaults to --allow IDs)",
    )
    parser.add_argument(
        "--min-island-area",
        type=int,
        default=16,
        help="Minimum pixel area at 256x256 to count as a foreground component (default: 16)",
    )
    parser.add_argument("--json", action="store_true", help="Print full JSON report to stdout")
    args = parser.parse_args(argv)

    allow_ids = {s.strip() for s in args.allow.split(",") if s.strip()}
    render_ids = [s.strip() for s in args.ids.split(",") if s.strip()] if args.ids else None
    render_out = Path(args.render_out) if args.render_out else None

    code, stats = run_guard(
        repo_root=REPO_ROOT,
        base_ref=args.base,
        allow_ids=allow_ids,
        render_out=render_out,
        render_ids=render_ids,
        cc_min_area=args.min_island_area,
    )

    if args.json:
        print(json.dumps(stats, indent=2, ensure_ascii=False))
    else:
        status = "PASS" if stats["pass"] else "FAIL"
        print(
            f"[pet-art-guard] {status} | base={stats['base_ref']}({stats['base_sha']}) "
            f"| files={stats['files_checked']} | entries={stats['total_entries_checked']} "
            f"| non-allow byte-identical={stats['non_allow_byte_identical']}/{stats['non_allow_entries_checked']}"
        )
        for aid, tinfo in sorted(stats["targets"].items()):
            print(
                f"  target {aid}: layers={tinfo['layers']} changed={tinfo['changed']} "
                f"cc={tinfo['component_count']} main_area={tinfo['main_area']}px islands={tinfo['island_count']}"
            )
        if stats["rendered_files"]:
            print(f"  rendered ({len(stats['rendered_files'])}): {', '.join(stats['rendered_files'])}")
        for err in stats["errors"]:
            print(f"  ERROR: {err}", file=sys.stderr)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
