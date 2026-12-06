#!/usr/bin/env python3
"""
Lightweight Semantic Anchor loader & geometry helpers (`art_work/anchors/<id>.json`).

Anchor schema (all coordinates in normalized Y-up [-50, +50] portrait space):
{
  "animal_id": "zombie_cricket",
  "version": 1,
  "head_bbox": [x_min, y_min, x_max, y_max],
  "visible_eyes": 1,                     // int (1 or 2) or [min_eyes, max_eyes]
  "eye_style": "colored",                // "dark" | "colored"
  "eye_color_hex": "#A8E030",            // optional target hex for colored iris
  "eye_centers_hint": [[x, y], ...],     // optional approximate eye centers in [-50, 50]
  "max_eye_dy": 4.0,                     // optional max |y1 - y0| for 2-eye alignment
  "snout_or_beak_bbox": [x0, y0, x1, y1],// optional exclusion zone (never classify as eye!)
  "anatomy_hints": {
    "no_stray_arcs": true,               // optional: suppress Stage 3 smile-arc injection
    "connect_limbs": true,
    "key_parts": ["trunk", "ears", "legs"],
    "occlusion_order": ["far_legs", "body", "head", "near_legs"]
  }
}
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
from typing import Any

import numpy as np

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
DEFAULT_ANCHORS_DIR = REPO_ROOT / "art_work" / "anchors"


def parse_hex_rgb(hex_str: str) -> tuple[int, int, int]:
    s = hex_str.strip().lstrip("#")
    if len(s) != 6:
        raise ValueError(f"Invalid RGB hex color: {hex_str!r}")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


def world_to_px(wx: float, wy: float, size_px: int) -> tuple[float, float]:
    px = (wx / 100.0 + 0.5) * size_px
    py = (0.5 - wy / 100.0) * size_px
    return px, py


def bbox_world_to_mask(
    bbox: list[float] | tuple[float, float, float, float],
    size_px: int,
    margin_u: float = 0.0,
) -> np.ndarray:
    """Convert normalized Y-up [x_min, y_min, x_max, y_max] bbox into a bool (H, W) mask."""
    x0, y0, x1, y1 = (float(bbox[0]), float(bbox[1]), float(bbox[2]), float(bbox[3]))
    if x0 > x1:
        x0, x1 = x1, x0
    if y0 > y1:
        y0, y1 = y1, y0
    x0 -= margin_u
    x1 += margin_u
    y0 -= margin_u
    y1 += margin_u

    px0, py_bot = world_to_px(x0, y0, size_px)
    px1, py_top = world_to_px(x1, y1, size_px)
    ix0 = max(0, int(np.floor(min(px0, px1))))
    ix1 = min(size_px, int(np.ceil(max(px0, px1))))
    iy0 = max(0, int(np.floor(min(py_top, py_bot))))
    iy1 = min(size_px, int(np.ceil(max(py_top, py_bot))))
    mask = np.zeros((size_px, size_px), dtype=bool)
    if ix1 > ix0 and iy1 > iy0:
        mask[iy0:iy1, ix0:ix1] = True
    return mask


def point_in_bbox(
    wx: float,
    wy: float,
    bbox: list[float] | tuple[float, float, float, float] | None,
    margin_u: float = 0.0,
) -> bool:
    if bbox is None:
        return False
    x0, y0, x1, y1 = (float(bbox[0]), float(bbox[1]), float(bbox[2]), float(bbox[3]))
    if x0 > x1:
        x0, x1 = x1, x0
    if y0 > y1:
        y0, y1 = y1, y0
    return (x0 - margin_u <= wx <= x1 + margin_u) and (y0 - margin_u <= wy <= y1 + margin_u)


def visible_eye_bounds(anchor: dict[str, Any] | None) -> tuple[int | None, int | None]:
    """Return (min_eyes, max_eyes) from anchor `visible_eyes`, or (None, None) if unspecified."""
    if not anchor or "visible_eyes" not in anchor or anchor["visible_eyes"] is None:
        return None, None
    ve = anchor["visible_eyes"]
    if isinstance(ve, int):
        return ve, ve
    if isinstance(ve, (list, tuple)) and len(ve) == 2:
        return int(ve[0]), int(ve[1])
    raise ValueError(f"Invalid visible_eyes in anchor: {ve!r}")


def load_anchor(
    animal_id: str,
    anchors_dir: Path | None = DEFAULT_ANCHORS_DIR,
) -> tuple[dict[str, Any] | None, Path | None, str | None]:
    """Load optional semantic anchor JSON for `animal_id`. Returns (anchor_dict, path, sha256)."""
    if anchors_dir is None:
        return None, None, None
    path = Path(anchors_dir) / f"{animal_id}.json"
    if not path.is_file():
        return None, None, None
    raw = path.read_bytes()
    data = json.loads(raw.decode("utf-8"))
    if not isinstance(data, dict):
        raise ValueError(f"Anchor file {path} must contain a JSON object")
    if "head_bbox" in data and data["head_bbox"] is not None:
        if not (isinstance(data["head_bbox"], list) and len(data["head_bbox"]) == 4):
            raise ValueError(f"Anchor {path} head_bbox must be [x_min, y_min, x_max, y_max]")
    if "snout_or_beak_bbox" in data and data["snout_or_beak_bbox"] is not None:
        if not (isinstance(data["snout_or_beak_bbox"], list) and len(data["snout_or_beak_bbox"]) == 4):
            raise ValueError(f"Anchor {path} snout_or_beak_bbox must be [x_min, y_min, x_max, y_max]")
    sha = hashlib.sha256(raw).hexdigest()
    return data, path, sha
