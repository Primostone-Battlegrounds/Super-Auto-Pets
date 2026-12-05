#!/usr/bin/env python3
"""
Miliastra Native Primitive & Sprite Rasterizer + STH 3D Single-Axis Triangle Solver.

Matches Beyond Simulator rendering math 1:1:
  - Rotation order: Ry * Rx * Rz (studio/ui/layout.js:182-207)
  - Coordinate space: 100x100 Y-up floating-point [-50, +50] (for v5) or 44x44 (for v4)
  - Official sprites restored via m_Rect + m_RD.textureRectOffset (studio/assets/raster.js)
  - Basic stretch mode for pure-white tintable sprites (100181, 100182, 100157, 100186, 106084, 106055)
  - Single-axis 3D arbitrary triangle solver from STH native-triangle-placement.py
"""

from __future__ import annotations

import json
import math
import os
import shutil
import subprocess
import urllib.error
import urllib.request
from functools import lru_cache
from pathlib import Path
from typing import Any

import cv2
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
OSS_SPRITE_BASE_URL = "https://oss.070077.xyz/images/sprite"
OSS_BORDER_BASE_URL = "https://oss.070077.xyz/images/border"
DEFAULT_SIM_CACHE_DIR = Path.home() / ".cache" / "beyond-simulator" / "images"

# Primitive sets for controlled A/B experiments
MODE_B1_PRIMITIVES = (100001, 100002, 100003)
MODE_B2_SPRITES = (100181, 100182, 100157, 100186, 106084, 106055)
MODE_B2_PRIMITIVES = MODE_B1_PRIMITIVES + MODE_B2_SPRITES

# Sprites that have non-zero m_Border and MUST use imageType="Basic"
SPRITES_NEEDING_BASIC = frozenset({100182, 106084, 106055, 106025, 106026, 106056, 106082})

# Exact unit polygons in Y-up coordinates (matching studio/assets/primitives.js with Y negated)
UNIT_POLYS_YUP: dict[int, np.ndarray] = {
    100001: np.array([[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]], dtype=np.float64),
    100003: np.array([[0.0, 0.5], [-0.5, -0.5], [0.5, -0.5]], dtype=np.float64),
    100004: np.array([
        [0.0, 0.5], [0.12, 0.12], [0.5, 0.0], [0.12, -0.12],
        [0.0, -0.5], [-0.12, -0.12], [-0.5, 0.0], [-0.12, 0.12],
    ], dtype=np.float64),
    100005: np.array([
        [0.0, 0.5], [0.11, 0.15], [0.48, 0.15], [0.18, -0.07], [0.29, -0.42],
        [0.0, -0.21], [-0.29, -0.42], [-0.18, -0.07], [-0.48, 0.15], [-0.11, 0.15],
    ], dtype=np.float64),
}


def rotation_matrix_2d(rx_deg: float, ry_deg: float, rz_deg: float) -> tuple[float, float, float, float]:
    """
    Exact 2D orthographic projection of Ry * Rx * Rz from Beyond Simulator studio/ui/layout.js:188-206.
    Maps local Y-up (lx, ly) to world Y-up:
      wx = a * lx + c * ly + tx
      wy = b * lx + d * ly + ty
    """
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


def solve_triangle_3d(
    p0: tuple[float, float] | np.ndarray,
    p1: tuple[float, float] | np.ndarray,
    p2: tuple[float, float] | np.ndarray,
    max_tilt_deg: float = 82.0,
) -> dict[str, float] | None:
    """
    Single-axis 3D arbitrary triangle solver (from STH native-triangle-placement.py),
    working directly in Y-up [-50, +50] coordinates.

    Returns dict(x, y, w, h, rz, rx, ry) or None if degenerate/unsolvable within max_tilt_deg.
    """
    pts = np.asarray([p0, p1, p2], dtype=np.float64)
    # Check non-degenerate area
    area2 = abs((pts[1, 0] - pts[0, 0]) * (pts[2, 1] - pts[0, 1]) - (pts[1, 1] - pts[0, 1]) * (pts[2, 0] - pts[0, 0]))
    if area2 < 0.25:
        return None

    best: tuple[float, dict[str, float]] | None = None

    for a_idx in range(3):
        for flip in (False, True):
            order = [a_idx, (a_idx + 1) % 3, (a_idx + 2) % 3]
            if flip:
                order[1], order[2] = order[2], order[1]
            P0, P1, P2 = pts[order[0]], pts[order[1]], pts[order[2]]
            M = (P1 + P2) * 0.5
            c1 = P2 - P1
            c2 = P0 - M
            C = (P0 + M) * 0.5
            p_, q_ = float(c1[0]), float(c1[1])
            r_, s_ = float(c2[0]), float(c2[1])

            for axis in ("x", "y"):
                if axis == "x":
                    num, den = -(q_ * s_), (p_ * r_)
                else:
                    num, den = -(p_ * r_), (q_ * s_)

                if abs(p_ * r_ + q_ * s_) < 1e-9:
                    k2 = 1.0
                elif abs(den) < 1e-12:
                    continue
                else:
                    k2 = num / den

                if not (0.0 < k2 <= 1.0000001):
                    continue

                k_abs = math.sqrt(min(k2, 1.0))
                # Try positive k first (angle < 90 deg, non-inverted)
                for k in (k_abs, -k_abs):
                    if abs(k) < 1e-4:
                        continue
                    if axis == "x":
                        b1x, b1y = p_, q_ / k
                        b2x, b2y = r_, s_ / k
                    else:
                        b1x, b1y = p_ / k, q_
                        b2x, b2y = r_ / k, s_
                    W = math.hypot(b1x, b1y)
                    if W < 0.3:
                        continue
                    th = math.atan2(b1y, b1x)
                    Hh = -b2x * math.sin(th) + b2y * math.cos(th)
                    if Hh <= 0.3:
                        continue
                    ang = math.degrees(math.acos(max(-1.0, min(1.0, k))))
                    # Effective foreshortening tilt away from 0 or 180
                    tilt = min(ang, 180.0 - ang)
                    if tilt > max_tilt_deg:
                        continue
                    # Prefer unflipped (ang < 90) and minimal foreshortening tilt
                    score = ang if ang <= 90.0 else (ang + 20.0)
                    cand = {
                        "x": float(C[0]),
                        "y": float(C[1]),
                        "w": float(W),
                        "h": float(Hh),
                        "rz": float(math.degrees(th)),
                        "rx": float(ang) if axis == "x" else 0.0,
                        "ry": float(ang) if axis == "y" else 0.0,
                    }
                    if best is None or score < best[0]:
                        best = (score, cand)

    return best[1] if best is not None else None


def triangle_vertices_from_layer(layer: dict[str, Any]) -> np.ndarray:
    """Forward-project a 100003 layer's unit triangle into world Y-up coordinates (3, 2)."""
    a, b, c, d = rotation_matrix_2d(
        float(layer.get("rx", 0.0)),
        float(layer.get("ry", 0.0)),
        float(layer.get("rz", 0.0)),
    )
    w, h = float(layer["w"]), float(layer["h"])
    cx, cy = float(layer["x"]), float(layer["y"])
    unit = UNIT_POLYS_YUP[100003]
    lx = unit[:, 0] * w
    ly = unit[:, 1] * h
    wx = a * lx + c * ly + cx
    wy = b * lx + d * ly + cy
    return np.stack([wx, wy], axis=-1)


def resolve_primitive_cache_dirs() -> list[Path]:
    """Return ordered list of candidate sprite/border cache roots (never hardcoding /tmp/sap-prim-probe)."""
    dirs: list[Path] = []
    for env_key in ("SAP_PRIM_CACHE_DIR", "QXQY_IMAGE_CACHE_DIR"):
        raw = os.environ.get(env_key, "").strip()
        if raw:
            dirs.append(Path(raw).expanduser())
    sim_scratch = os.environ.get("MILIASTRA_SIM_SCRATCH", "").strip()
    if sim_scratch:
        dirs.append(Path(sim_scratch).expanduser() / "image-cache")
    dirs.append(DEFAULT_SIM_CACHE_DIR)
    # Deduplicate while preserving priority order
    seen: set[str] = set()
    uniq: list[Path] = []
    for d in dirs:
        key = str(d)
        if key not in seen:
            seen.add(key)
            uniq.append(d)
    return uniq


def _writable_cache_dir() -> Path:
    for env_key in ("SAP_PRIM_CACHE_DIR", "QXQY_IMAGE_CACHE_DIR"):
        raw = os.environ.get(env_key, "").strip()
        if raw:
            p = Path(raw).expanduser()
            p.mkdir(parents=True, exist_ok=True)
            return p
    p = DEFAULT_SIM_CACHE_DIR / "sap-prim-cache"
    p.mkdir(parents=True, exist_ok=True)
    return p


def _find_cached_file(filename: str, kind: str) -> Path | None:
    """Search known cache roots for a sprite PNG or border JSON (flat or Beyond Simulator nested layout)."""
    sub_v1 = "sprite-v1" if kind == "sprite" else "border-v1"
    for root in resolve_primitive_cache_dirs():
        if not root.exists():
            continue
        direct_candidates = (
            root / filename,
            root / kind / filename,
            root / sub_v1 / filename,
            root / "sap-prim-cache" / kind / filename,
            root / "sap-prim-cache" / filename,
        )
        for cand in direct_candidates:
            if cand.is_file() and cand.stat().st_size > 0:
                return cand
        # Beyond Simulator nests hashed subdirs under sprite-v1/<hash>/<id>.png & border-v1/<hash>/<id>.json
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
        req = urllib.request.Request(url, headers={"User-Agent": "SuperAutoPets-ArtFit/1.0"})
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


def ensure_sprite_assets(image_id: int, auto_fetch: bool = True) -> tuple[Path, Path | None]:
    """
    Locate cached `<image_id>.png` and `<image_id>.json` across configured cache directories,
    auto-fetching any missing files from `https://oss.070077.xyz/images/{sprite,border}/<id>.{png,json}`.
    """
    png_name = f"{image_id}.png"
    json_name = f"{image_id}.json"
    png_path = _find_cached_file(png_name, "sprite")
    json_path = _find_cached_file(json_name, "border")

    if png_path is None and auto_fetch:
        cache_dir = _writable_cache_dir()
        dest_png = cache_dir / "sprite" / png_name
        ok = _download_atomic(f"{OSS_SPRITE_BASE_URL}/{png_name}", dest_png)
        if ok:
            png_path = dest_png

    if png_path is None:
        raise FileNotFoundError(
            f"Missing sprite PNG for primitive {image_id} (searched {[str(d) for d in resolve_primitive_cache_dirs()]})"
        )

    if json_path is None and auto_fetch:
        cache_dir = _writable_cache_dir()
        dest_json = cache_dir / "border" / json_name
        try:
            ok = _download_atomic(f"{OSS_BORDER_BASE_URL}/{json_name}", dest_json)
            if ok:
                json_path = dest_json
        except Exception:
            # Border metadata is optional for simple primitives if network fetch for JSON fails
            json_path = None

    return png_path, json_path


@lru_cache(maxsize=64)
def load_restored_sprite_alpha(image_id: int) -> np.ndarray:
    """
    Load an official Miliastra sprite PNG and restore it onto its full m_Rect transparent canvas,
    matching Beyond Simulator studio/assets/raster.js:5-28.
    Returns float32 alpha array in [0, 1] of shape (H, W) in Y-down image orientation.
    """
    png_path, json_path = ensure_sprite_assets(image_id, auto_fetch=True)
    img = Image.open(png_path).convert("RGBA")
    if json_path is not None and json_path.exists():
        meta = json.loads(json_path.read_text(encoding="utf-8"))
        rect = meta.get("m_Rect", {})
        off = meta.get("m_RD", {}).get("textureRectOffset", {})
        tex = meta.get("m_RD", {}).get("textureRect", {})
        width = round(float(rect.get("width", img.width)))
        height = round(float(rect.get("height", img.height)))
        x = round(float(off.get("X", 0)))
        bottom = round(float(off.get("Y", 0)))
        tw = round(float(tex.get("width", img.width)))
        th = round(float(tex.get("height", img.height)))
        if img.width == width and img.height == height:
            canvas = img
        else:
            canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
            canvas.paste(img, (x, height - bottom - th))
    else:
        canvas = img

    arr = np.asarray(canvas, dtype=np.float32)
    # All selected tintable sprites are pure white (RGB >= 254); modulate alpha by luminance just in case
    lum = (arr[..., 0] + arr[..., 1] + arr[..., 2]) / (3.0 * 255.0)
    alpha = (arr[..., 3] / 255.0) * lum
    return np.clip(alpha, 0.0, 1.0).astype(np.float32)


def layer_bbox_px(
    x: float,
    y: float,
    w: float,
    h: float,
    rx: float,
    ry: float,
    rz: float,
    canvas_px: int,
    coord_span: float = 100.0,
    pad: int = 2,
) -> tuple[int, int, int, int] | None:
    """Compute tight screen-space pixel bounding box (x0, y0, x1, y1) for a transformed rect."""
    if w <= 1e-4 or h <= 1e-4:
        return None
    a, b, c, d = rotation_matrix_2d(rx, ry, rz)
    scale = canvas_px / coord_span
    half_px = canvas_px * 0.5
    hw, hh = w * 0.5, h * 0.5
    # Extent along world X and Y
    ex = abs(a) * hw + abs(c) * hh
    ey = abs(b) * hw + abs(d) * hh
    sx0 = half_px + (x - ex) * scale
    sx1 = half_px + (x + ex) * scale
    sy0 = half_px - (y + ey) * scale
    sy1 = half_px - (y - ey) * scale

    ix0 = max(0, int(math.floor(sx0)) - pad)
    iy0 = max(0, int(math.floor(sy0)) - pad)
    ix1 = min(canvas_px, int(math.ceil(sx1)) + pad)
    iy1 = min(canvas_px, int(math.ceil(sy1)) + pad)
    if ix1 <= ix0 or iy1 <= iy0:
        return None
    return ix0, iy0, ix1, iy1


def rasterize_layer_mask_roi(
    image_id: int,
    x: float,
    y: float,
    w: float,
    h: float,
    rz: float = 0.0,
    rx: float = 0.0,
    ry: float = 0.0,
    alpha_255: float = 255.0,
    canvas_px: int = 128,
    coord_span: float = 100.0,
    mirrored: bool = False,
) -> tuple[tuple[int, int, int, int], np.ndarray] | None:
    """
    Ultra-fast anti-aliased alpha mask rasterizer returning ((x0, y0, x1, y1), mask_f32)
    where mask_f32 has shape (y1-y0, x1-x0) in [0, 1].
    Matches Beyond Simulator exact transforms (Ry * Rx * Rz, Y-up, restored sprites).
    """
    if w <= 0.15 or h <= 0.15 or alpha_255 <= 0.5:
        return None

    bbox = layer_bbox_px(x, y, w, h, rx, ry, rz, canvas_px, coord_span, pad=2)
    if bbox is None:
        return None
    x0, y0, x1, y1 = bbox

    a, b, c, d = rotation_matrix_2d(rx, ry, rz)
    if mirrored:
        # The parent negates world X after the child's rotation, including asymmetric sprite texels.
        x = -x
        a, c = -a, -c
        x0, x1 = canvas_px - x1, canvas_px - x0
        bbox = (x0, y0, x1, y1)
    det = a * d - b * c
    if abs(det) < 1e-6:
        return None

    scale = canvas_px / coord_span
    half_px = canvas_px * 0.5
    alpha_scale = min(1.0, max(0.0, alpha_255 / 255.0))

    # World coordinates of pixel centers in ROI
    xs_px = np.arange(x0, x1, dtype=np.float32) + 0.5
    ys_px = np.arange(y0, y1, dtype=np.float32) + 0.5
    wx = (xs_px - half_px) / scale - x  # shape (W_roi,)
    wy = (half_px - ys_px) / scale - y  # shape (H_roi,)

    # Inverse 2x2 matrix: [lx, ly]^T = inv(M) * [wx, wy]^T
    inv_det = 1.0 / det
    ia = d * inv_det
    ic = -c * inv_det
    ib = -b * inv_det
    id_ = a * inv_det

    # Normalized local coords u = lx / (w/2), v = ly / (h/2) in [-1, 1]
    hw = w * 0.5
    hh = h * 0.5

    if image_id == 100002:
        # Exact analytical anti-aliased ellipse
        lx = ia * wx[None, :] + ic * wy[:, None]
        ly = ib * wx[None, :] + id_ * wy[:, None]
        u = lx / hw
        v = ly / hh
        r2 = u * u + v * v
        # Approximate pixel-space SDF for clean 1px AA matching Canvas2D
        # Gradient magnitude of sqrt(u^2+v^2) wrt screen pixel
        r = np.sqrt(np.maximum(r2, 1e-12))
        # du/dpx = ia / (hw * scale), du/dpy = -ic / (hw * scale)
        du_dx = ia / (hw * scale)
        du_dy = -ic / (hw * scale)
        dv_dx = ib / (hh * scale)
        dv_dy = -id_ / (hh * scale)
        gx = (u * du_dx + v * dv_dx) / r
        gy = (u * du_dy + v * dv_dy) / r
        grad = np.sqrt(np.maximum(gx * gx + gy * gy, 1e-8))
        signed_px = (r - 1.0) / grad  # negative inside, positive outside
        mask = np.clip(0.5 - signed_px, 0.0, 1.0).astype(np.float32)

    elif image_id == 100001:
        # Exact analytical anti-aliased rectangle
        lx = ia * wx[None, :] + ic * wy[:, None]
        ly = ib * wx[None, :] + id_ * wy[:, None]
        # Pixel size in local x and y
        step_lx = math.hypot(ia, ic) / scale
        step_ly = math.hypot(ib, id_) / scale
        dx = (np.abs(lx) - hw) / max(step_lx, 1e-6)
        dy = (np.abs(ly) - hh) / max(step_ly, 1e-6)
        signed_px = np.maximum(dx, dy)
        mask = np.clip(0.5 - signed_px, 0.0, 1.0).astype(np.float32)

    elif image_id == 100003:
        # Exact analytical anti-aliased isosceles triangle:
        # V0=(0, +h/2), V1=(-w/2, -h/2), V2=(+w/2, -h/2)
        # In unit coords u=lx/w in [-0.5, 0.5], v=ly/h in [-0.5, 0.5]:
        # Inside iff: v >= -0.5, v <= 0.5 - 2*u, v <= 0.5 + 2*u
        lx = ia * wx[None, :] + ic * wy[:, None]
        ly = ib * wx[None, :] + id_ * wy[:, None]
        u = lx / w
        v = ly / h
        du_dx, du_dy = ia / (w * scale), -ic / (w * scale)
        dv_dx, dv_dy = ib / (h * scale), -id_ / (h * scale)

        # Edge 1 (bottom): f1 = -0.5 - v <= 0
        g1 = math.hypot(dv_dx, dv_dy)
        d1 = (-0.5 - v) / max(g1, 1e-6)
        # Edge 2 (right): f2 = v + 2*u - 0.5 <= 0
        g2 = math.hypot(dv_dx + 2.0 * du_dx, dv_dy + 2.0 * du_dy)
        d2 = (v + 2.0 * u - 0.5) / max(g2, 1e-6)
        # Edge 3 (left): f3 = v - 2*u - 0.5 <= 0
        g3 = math.hypot(dv_dx - 2.0 * du_dx, dv_dy - 2.0 * du_dy)
        d3 = (v - 2.0 * u - 0.5) / max(g3, 1e-6)

        signed_px = np.maximum(np.maximum(d1, d2), d3)
        mask = np.clip(0.5 - signed_px, 0.0, 1.0).astype(np.float32)

    elif image_id == 100006:
        # Ring primitive (outer r=1, inner r=0.8)
        lx = ia * wx[None, :] + ic * wy[:, None]
        ly = ib * wx[None, :] + id_ * wy[:, None]
        u = lx / hw
        v = ly / hh
        r = np.sqrt(np.maximum(u * u + v * v, 1e-12))
        du_dx, du_dy = ia / (hw * scale), -ic / (hw * scale)
        dv_dx, dv_dy = ib / (hh * scale), -id_ / (hh * scale)
        gx = (u * du_dx + v * dv_dx) / r
        gy = (u * du_dy + v * dv_dy) / r
        grad = np.sqrt(np.maximum(gx * gx + gy * gy, 1e-8))
        d_out = (r - 1.0) / grad
        d_in = (0.8 - r) / grad
        signed_px = np.maximum(d_out, d_in)
        mask = np.clip(0.5 - signed_px, 0.0, 1.0).astype(np.float32)

    elif image_id in UNIT_POLYS_YUP:
        # 4-star / 5-star via 4x supersampled cv2.fillPoly on ROI
        poly = UNIT_POLYS_YUP[image_id]
        lx_p = poly[:, 0] * w
        ly_p = poly[:, 1] * h
        wx_p = a * lx_p + c * ly_p + x
        wy_p = b * lx_p + d * ly_p + y
        sx_p = half_px + wx_p * scale - x0
        sy_p = half_px - wy_p * scale - y0
        ss = 4
        rw, rh = x1 - x0, y1 - y0
        buf = np.zeros((rh * ss, rw * ss), dtype=np.uint8)
        pts_i = np.round(np.stack([sx_p, sy_p], axis=-1) * ss).astype(np.int32)
        cv2.fillPoly(buf, [pts_i], 255)
        mask = cv2.resize(buf, (rw, rh), interpolation=cv2.INTER_AREA).astype(np.float32) / 255.0

    else:
        # Official sprite PNG (Basic stretch mode, restored to m_Rect canvas)
        sprite = load_restored_sprite_alpha(image_id)
        sh, sw = sprite.shape
        # Map ROI screen pixel -> sprite pixel (sx_src in [0, sw), sy_src in [0, sh))
        # In Canvas2D drawImage(sprite, -w/2, -h/2, w, h):
        #   local Y-down is (lx, -ly) in [-w/2, w/2] x [-h/2, h/2]
        #   u_tex = (lx + w/2) / w in [0, 1] -> sx_src = u_tex * sw - 0.5
        #   v_tex = (-ly + h/2) / h in [0, 1] -> sy_src = v_tex * sh - 0.5
        # Construct affine map from ROI coords (px_roi, py_roi) -> (sx_src, sy_src) directly for cv2.warpAffine!
        # Wait: cv2.warpAffine with WARP_INVERSE_MAP maps dst(dx, dy) -> src(M[0,0]*dx + M[0,1]*dy + M[0,2], ...)
        # At pixel center (dx, dy), screen px = (x0 + dx + 0.5, y0 + dy + 0.5)
        # wx = (x0 + dx + 0.5 - half_px)/scale - x
        # wy = (half_px - (y0 + dy + 0.5))/scale - y
        # Let's compute M directly!
        wx0 = (x0 + 0.5 - half_px) / scale - x
        wy0 = (half_px - (y0 + 0.5)) / scale - y
        dwx_ddx = 1.0 / scale
        dwy_ddy = -1.0 / scale

        # lx(dx, dy) = ia*(wx0 + dwx*dx) + ic*(wy0 + dwy*dy)
        # ly(dx, dy) = ib*(wx0 + dwx*dx) + id_*(wy0 + dwy*dy)
        lx0 = ia * wx0 + ic * wy0
        ly0 = ib * wx0 + id_ * wy0

        # sx_src = ((lx + hw) / w) * sw - 0.5
        # sy_src = ((-ly + hh) / h) * sh - 0.5
        M = np.array([
            [ia * dwx_ddx * (sw / w), ic * dwy_ddy * (sw / w), ((lx0 + hw) / w) * sw - 0.5],
            [-ib * dwx_ddx * (sh / h), -id_ * dwy_ddy * (sh / h), ((-ly0 + hh) / h) * sh - 0.5],
        ], dtype=np.float32)

        rw, rh = x1 - x0, y1 - y0
        mask = cv2.warpAffine(
            sprite,
            M,
            (rw, rh),
            flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP,
            borderMode=cv2.BORDER_CONSTANT,
            borderValue=0.0,
        )
        mask = np.clip(mask, 0.0, 1.0)

    if alpha_scale < 1.0:
        mask = mask * alpha_scale
    return bbox, mask


def render_layers_rgba(
    layers: list[dict[str, Any]],
    size_px: int,
    bg_rgba: tuple[int, int, int, int] = (0, 0, 0, 0),
    coord_span: float = 100.0,
    mirrored: bool = False,
    silhouette_color: tuple[int, int, int] | None = None,
    supersample: int = 2,
) -> Image.Image:
    """
    High-precision RGBA renderer matching Beyond Simulator (Ry*Rx*Rz, Y-up, restored sprites, Basic stretch).
    """
    hi = size_px * supersample
    # Premultiplied RGBA float32 buffer for exact Porter-Duff Over compositing
    bg_a = bg_rgba[3] / 255.0
    rgb = np.empty((hi, hi, 3), dtype=np.float32)
    rgb[..., 0] = bg_rgba[0] * bg_a
    rgb[..., 1] = bg_rgba[1] * bg_a
    rgb[..., 2] = bg_rgba[2] * bg_a
    alpha = np.full((hi, hi), bg_a, dtype=np.float32)

    for layer in layers:
        img_id = int(layer["image"])
        x = float(layer["x"])
        y = float(layer["y"])
        w = float(layer["w"])
        h = float(layer["h"])
        rz = float(layer.get("rz", 0.0))
        rx = float(layer.get("rx", 0.0))
        ry = float(layer.get("ry", 0.0))
        a_255 = float(layer.get("a", 255))
        if silhouette_color is not None:
            col = np.array(silhouette_color, dtype=np.float32)
        else:
            col = np.array([layer["r"], layer["g"], layer["b"]], dtype=np.float32)

        res = rasterize_layer_mask_roi(
            img_id, x, y, w, h, rz=rz, rx=rx, ry=ry,
            alpha_255=a_255, canvas_px=hi, coord_span=coord_span, mirrored=mirrored,
        )
        if res is None:
            continue
        (x0, y0, x1, y1), m = res
        inv_m = 1.0 - m
        # Premultiplied Over: out_rgb = src_rgb*m + dst_rgb*(1-m); out_a = m + dst_a*(1-m)
        rgb[y0:y1, x0:x1] = rgb[y0:y1, x0:x1] * inv_m[..., None] + m[..., None] * col[None, None, :]
        alpha[y0:y1, x0:x1] = m + alpha[y0:y1, x0:x1] * inv_m

    # Un-premultiply cleanly
    safe_a = np.maximum(alpha, 1e-6)
    out_rgb = np.where(alpha[..., None] > 1e-5, rgb / safe_a[..., None], 0.0)
    out = np.zeros((hi, hi, 4), dtype=np.uint8)
    out[..., :3] = np.clip(np.round(out_rgb), 0, 255).astype(np.uint8)
    out[..., 3] = np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8)
    im = Image.fromarray(out, mode="RGBA")
    if supersample > 1:
        im = im.resize((size_px, size_px), Image.Resampling.LANCZOS)
    return im


def load_v4_lua_layers(animal_ids: list[str]) -> dict[str, list[dict[str, Any]]]:
    """
    Dump historical Old v4 portraits from git HEAD:src/autopets/art_turtle*.lua
    and convert them to our standard 100x100 layer dict schema.
    """
    import tempfile

    lua_bin = shutil.which("lua5.4") or shutil.which("lua5.3") or shutil.which("lua")
    if not lua_bin:
        raise RuntimeError("No lua interpreter found")

    ids_lua = ",".join(f'"{aid}"' for aid in animal_ids)
    with tempfile.TemporaryDirectory(prefix="sap-v4-head-") as tmp:
        tmp_src = Path(tmp) / "autopets"
        tmp_src.mkdir(parents=True, exist_ok=True)
        for fname in ("art_palette.lua", "art_turtle.lua", "art_turtle_t1_t3.lua", "art_turtle_t4_t6.lua", "art_turtle_items.lua"):
            git_proc = subprocess.run(
                ["git", "show", f"HEAD:src/autopets/{fname}"],
                cwd=str(REPO_ROOT),
                capture_output=True,
                check=True,
            )
            (tmp_src / fname).write_bytes(git_proc.stdout)

        src_dir = Path(tmp).as_posix()
        script = f"""
package.path = "{src_dir}/?.lua;" .. package.path
local art = require("autopets.art_turtle")
local ids = {{{ids_lua}}}
local out = {{}}
for _, id in ipairs(ids) do
    local layers = assert(art.get(id, "pet"), "missing pet:" .. id)
    local rows = {{}}
    for _, l in ipairs(layers) do
        local parts = {{}}
        for i = 1, math.min(#l, 10) do
            parts[i] = type(l[i]) == "number" and tostring(l[i]) or "0"
        end
        rows[#rows + 1] = "[" .. table.concat(parts, ",") .. "]"
    end
    out[#out + 1] = string.format('"%s":[%s]', id, table.concat(rows, ","))
end
io.write("{{" .. table.concat(out, ",") .. "}}")
"""
        proc = subprocess.run([lua_bin, "-e", script], capture_output=True, text=True, check=True)
    raw = json.loads(proc.stdout)
    result: dict[str, list[dict[str, Any]]] = {}
    scale = 100.0 / 44.0
    for aid, rows in raw.items():
        converted: list[dict[str, Any]] = []
        for l in rows:
            converted.append({
                "image": int(l[0]),
                "x": round(float(l[1]) * scale, 2),
                "y": round(float(l[2]) * scale, 2),
                "w": round(float(l[3]) * scale, 2),
                "h": round(float(l[4]) * scale, 2),
                "r": int(l[5]),
                "g": int(l[6]),
                "b": int(l[7]),
                "rz": float(l[8]) if len(l) >= 9 else 0.0,
                "a": int(l[9]) if len(l) >= 10 else 255,
                "rx": 0.0,
                "ry": 0.0,
            })
        result[aid] = converted
    return result


def compact_layer(layer: dict[str, Any]) -> dict[str, Any]:
    """Round floats to 0.1u and omit default rx=0, ry=0, a=255 for clean JSON/Lua output."""
    img = int(layer["image"])
    out: dict[str, Any] = {
        "image": img,
        "x": round(float(layer["x"]), 1),
        "y": round(float(layer["y"]), 1),
        "w": round(max(0.2, float(layer["w"])), 1),
        "h": round(max(0.2, float(layer["h"])), 1),
        "r": int(np.clip(round(float(layer["r"])), 0, 255)),
        "g": int(np.clip(round(float(layer["g"])), 0, 255)),
        "b": int(np.clip(round(float(layer["b"])), 0, 255)),
        "rz": round(float(layer.get("rz", 0.0)), 1),
    }
    a = int(np.clip(round(float(layer.get("a", 255))), 0, 255))
    if a != 255:
        out["a"] = a
    rx = round(float(layer.get("rx", 0.0)), 1)
    ry = round(float(layer.get("ry", 0.0)), 1)
    if abs(rx) >= 0.1:
        out["rx"] = rx
    if abs(ry) >= 0.1:
        out["ry"] = ry
    if img in SPRITES_NEEDING_BASIC:
        out["image_type"] = "Basic"
    return out


if __name__ == "__main__":
    # Quick self-test of 3D triangle solver + restored sprites
    rng = np.random.default_rng(42)
    solved = 0
    max_err = 0.0
    for _ in range(100):
        pts = rng.uniform(-40, 40, size=(3, 2))
        sol = solve_triangle_3d(pts[0], pts[1], pts[2])
        if sol is not None:
            solved += 1
            proj = triangle_vertices_from_layer(sol)
            # Match each projected vertex to nearest target vertex
            err = max(min(float(np.linalg.norm(p - q)) for q in pts) for p in proj)
            max_err = max(max_err, err)
    print(f"3D tri solver test: {solved}/100 solved, max_vertex_err={max_err:.6f}")
    for sid in MODE_B2_SPRITES:
        sp = load_restored_sprite_alpha(sid)
        print(f"Sprite {sid}: restored={sp.shape}, coverage={float((sp > 0.5).mean()):.3f}")
