#!/usr/bin/env python3
"""
Step 1: Fit-Ready Preprocessing & Semantic Importance Map Generator.

For any Master Artwork JPG/PNG on white background:
1. Crisp foreground alpha matte via border flood-fill + anti-aliased edge un-premultiplication (zero white fringe).
2. Tight-crop to opaque alpha bbox and normalize into 256x256 with unified foot-baseline anchor:
   - bottom of opaque feet aligned to y_norm = -44.0 in [-50, +50] Y-up space
   - max(width, height) = 88.0 units
   - horizontally centered by visual mass (alpha centroid X), clamped safely within [-47, +47]
3. Edge-preserving color simplification (bilateral smoothing + rare-accent-preserving Lab palette quantization
   to crisp dark outline + 7-10 flat cel-shading/blush/white/species tones).
4. Automatic Semantic Importance Weight Map W(x, y) + Face ROI mask + detected eye catchlights
   (100% image-driven, zero per-species hardcoding).
"""

from __future__ import annotations

import argparse
import glob
import json
from pathlib import Path
from typing import Any

import cv2
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
MASTERS_DIR = REPO_ROOT / "art_work" / "masters"
FIT_READY_DIR = REPO_ROOT / "art_work" / "fit_ready"

GOLDEN_ANIMALS = ("beaver", "otter", "duck", "turtle", "cat", "giraffe")


def find_master_image(animal_id: str, masters_dir: Path = MASTERS_DIR) -> Path:
    matches = sorted(masters_dir.glob(f"master_{animal_id}_*"))
    if not matches:
        matches = sorted(masters_dir.glob(f"*{animal_id}*"))
    if not matches:
        raise FileNotFoundError(f"No master artwork found for '{animal_id}' in {masters_dir}")
    return matches[0]


def extract_foreground_rgba(rgb: np.ndarray) -> np.ndarray:
    """
    Border flood-fill background removal + anti-aliased white-fringe elimination.
    Input: rgb uint8 (H, W, 3) on white background.
    Output: rgba uint8 (H, W, 4) with clean un-premultiplied foreground colors.
    """
    h, w = rgb.shape[:2]
    rgb_f = rgb.astype(np.float32)

    # Identify near-white pixels eligible for exterior background flood-fill
    min_c = rgb_f.min(axis=-1)
    max_c = rgb_f.max(axis=-1)
    sat = max_c - min_c
    # Strict interior white (teeth, eye catchlights) is protected because flood-fill starts only on image border
    bg_candidate = ((min_c >= 232.0) & (sat <= 22.0)).astype(np.uint8)

    # Flood-fill from a 1-px padded border so even edges touching foreground are handled cleanly
    padded = np.pad(bg_candidate, ((1, 1), (1, 1)), mode="constant", constant_values=1)
    ff_mask = np.zeros((h + 4, w + 4), dtype=np.uint8)
    cv2.floodFill(padded, ff_mask, (0, 0), 2)
    exterior_bg = (padded[1:-1, 1:-1] == 2)

    # Also catch very soft exterior anti-aliasing pixels immediately touching exterior_bg
    # Any pixel adjacent (within 2px) to exterior_bg that is very light & low-sat is part of the AA transition band
    kernel3 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    kernel5 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    fg_raw = (~exterior_bg).astype(np.uint8)

    # Remove tiny isolated specks in background if any
    num_lbl, lbl, stats, _ = cv2.connectedComponentsWithStats(fg_raw, connectivity=8)
    if num_lbl > 2:
        areas = stats[1:, cv2.CC_STAT_AREA]
        max_area = int(areas.max())
        keep = np.zeros_like(fg_raw)
        for idx in range(1, num_lbl):
            if stats[idx, cv2.CC_STAT_AREA] >= max(64, int(max_area * 0.002)):
                keep[lbl == idx] = 1
        fg_raw = keep
        exterior_bg = (fg_raw == 0)

    # Core opaque foreground: eroded by 2px so guaranteed free of white background mixing
    core_fg = cv2.erode(fg_raw, kernel5, iterations=1)
    # Transition band: 2px inside + 1px outside fg_raw
    outer_dil = cv2.dilate(fg_raw, kernel3, iterations=1)
    transition = (outer_dil > 0) & (core_fg == 0)

    # Find nearest core_fg pixel color for every pixel (to un-premultiply white fringe cleanly)
    _, nearest_idx = cv2.distanceTransformWithLabels(
        (core_fg == 0).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL
    )
    # OpenCV distanceTransformWithLabels assigns 1-based labels to zero pixels in scanline order
    core_ys, core_xs = np.where(core_fg > 0)
    idx_clamped = np.clip(nearest_idx - 1, 0, len(core_ys) - 1)
    ny = core_ys[idx_clamped]
    nx = core_xs[idx_clamped]
    nearest_fg_rgb = rgb_f[ny, nx]

    # Solve C = alpha * F + (1 - alpha) * 255 for alpha on transition pixels
    # Project (255 - C) onto (255 - F)
    bg_vec = 255.0 - nearest_fg_rgb
    cur_vec = 255.0 - rgb_f
    denom = np.sum(bg_vec * bg_vec, axis=-1) + 1e-4
    est_alpha = np.sum(cur_vec * bg_vec, axis=-1) / denom
    est_alpha = np.clip(est_alpha, 0.0, 1.0)
    # Kill faint JPEG halo (< 0.08)
    est_alpha = np.where(est_alpha < 0.08, 0.0, est_alpha)

    alpha = np.zeros((h, w), dtype=np.float32)
    alpha[core_fg > 0] = 1.0
    alpha[transition] = est_alpha[transition]
    # Ensure pure exterior pixels away from transition are 0
    alpha[outer_dil == 0] = 0.0

    # De-fringe RGB in transition band: replace with clean foreground estimate
    clean_rgb = rgb_f.copy()
    safe_a = np.maximum(alpha[..., None], 0.15)
    unpremult = np.clip((rgb_f - (1.0 - alpha[..., None]) * 255.0) / safe_a, 0.0, 255.0)
    # Blend toward nearest interior foreground color as alpha gets smaller to prevent noise blowup
    trust = np.clip((alpha[..., None] - 0.15) / 0.65, 0.0, 1.0)
    defringed = trust * unpremult + (1.0 - trust) * nearest_fg_rgb
    clean_rgb = np.where(transition[..., None], defringed, clean_rgb)
    clean_rgb = np.where((alpha <= 0.01)[..., None], nearest_fg_rgb, clean_rgb)

    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[..., :3] = np.clip(np.round(clean_rgb), 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8)
    return rgba


def normalize_to_canvas(
    rgba: np.ndarray,
    out_size: int = 256,
    foot_y_norm: float = -44.0,
    max_span_norm: float = 88.0,
    x_margin_norm: float = 3.0,
) -> tuple[np.ndarray, dict[str, float]]:
    """
    Tight-crop to alpha>=128 bbox and place into out_size x out_size with:
      - bottom of opaque feet at y_norm = -44.0 in [-50, +50] Y-up
      - max(bbox_w, bbox_h) = 88.0 units
      - horizontally centered by alpha visual mass, clamped inside [-50+margin, +50-margin]
    """
    alpha = rgba[..., 3]
    ys, xs = np.where(alpha >= 128)
    if len(xs) == 0:
        raise ValueError("Empty foreground alpha matte")

    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    # Keep 2px pad around tight bbox for anti-aliased edge pixels
    pad = 2
    h_in, w_in = rgba.shape[:2]
    cx0, cy0 = max(0, x0 - pad), max(0, y0 - pad)
    cx1, cy1 = min(w_in, x1 + pad), min(h_in, y1 + pad)
    crop = rgba[cy0:cy1, cx0:cx1]

    bbox_w = float(x1 - x0)
    bbox_h = float(y1 - y0)
    # Visual mass horizontal centroid relative to tight bbox left (x0)
    crop_a = (rgba[y0:y1, x0:x1, 3].astype(np.float64) / 255.0)
    col_mass = crop_a.sum(axis=0)
    centroid_x_in_bbox = float(np.sum(np.arange(bbox_w) * col_mass) / max(col_mass.sum(), 1e-6))

    # Target pixel scale: out_size corresponds to 100.0 units
    px_per_unit = out_size / 100.0
    scale = (max_span_norm * px_per_unit) / max(bbox_w, bbox_h)

    # Check vertical fit: bottom at y_norm = -44 => top at y_norm = -44 + h_norm <= +47
    h_norm = (bbox_h * scale) / px_per_unit
    w_norm = (bbox_w * scale) / px_per_unit
    top_limit_norm = 47.0
    if foot_y_norm + h_norm > top_limit_norm:
        # Shrink slightly only if necessary (shouldn't happen when max_span=88 and foot=-44 -> top=+44)
        scale *= (top_limit_norm - foot_y_norm) / h_norm
        h_norm = (bbox_h * scale) / px_per_unit
        w_norm = (bbox_w * scale) / px_per_unit

    # Horizontal placement: put visual mass centroid at x_norm = 0, clamped so bbox stays in [-47, +47]
    left_norm = -(centroid_x_in_bbox * scale) / px_per_unit
    min_left = -50.0 + x_margin_norm
    max_left = 50.0 - x_margin_norm - w_norm
    if min_left <= max_left:
        left_norm = float(np.clip(left_norm, min_left, max_left))
    else:
        left_norm = -w_norm * 0.5

    # Convert target tight-bbox top-left to output pixel coordinates
    # Y-up to Y-down: y_px = (50 - y_norm) * px_per_unit
    dst_x0 = (left_norm + 50.0) * px_per_unit
    dst_y1 = (50.0 - foot_y_norm) * px_per_unit
    dst_y0 = dst_y1 - bbox_h * scale

    # Account for crop padding offset (x0 - cx0, y0 - cy0)
    paste_x = dst_x0 - (x0 - cx0) * scale
    paste_y = dst_y0 - (y0 - cy0) * scale

    # Premultiply RGB before high-quality resize to avoid dark/white edge bleeding
    crop_f = crop.astype(np.float32)
    a_f = crop_f[..., 3:4] / 255.0
    premult = np.concatenate([crop_f[..., :3] * a_f, crop_f[..., 3:4]], axis=-1)

    M = np.array([[scale, 0.0, paste_x], [0.0, scale, paste_y]], dtype=np.float32)
    warped = cv2.warpAffine(
        premult, M, (out_size, out_size),
        flags=cv2.INTER_AREA if scale < 1.0 else cv2.INTER_CUBIC,
        borderMode=cv2.BORDER_CONSTANT,
        borderValue=(0.0, 0.0, 0.0, 0.0),
    )
    out_a = np.clip(warped[..., 3], 0.0, 255.0)
    safe_a = np.maximum(out_a[..., None] / 255.0, 1e-4)
    out_rgb = np.where(out_a[..., None] > 2.0, warped[..., :3] / safe_a, 0.0)

    out = np.zeros((out_size, out_size, 4), dtype=np.uint8)
    out[..., :3] = np.clip(np.round(out_rgb), 0, 255).astype(np.uint8)
    out[..., 3] = np.clip(np.round(out_a), 0, 255).astype(np.uint8)

    norm_info = {
        "out_size": out_size,
        "foot_y_norm": foot_y_norm,
        "w_norm": round(w_norm, 2),
        "h_norm": round(h_norm, 2),
        "left_norm": round(left_norm, 2),
        "right_norm": round(left_norm + w_norm, 2),
        "top_norm": round(foot_y_norm + h_norm, 2),
        "scale": round(scale, 5),
    }
    return out, norm_info


def simplify_cel_colors(rgba: np.ndarray, n_body_clusters: int = 8) -> tuple[np.ndarray, list[list[int]], list[int]]:
    """
    Edge-preserving cel-shading color simplification.
    - Bilateral filtering inside foreground removes JPEG noise while keeping razor-sharp cel edges.
    - Preserves rare semantic accent colors (dark outline ink, crisp white catchlights/teeth,
      rosy blush / pink / coral accents) BEFORE clustering body tones in CIE Lab space.
    - Returns (simplified_rgba, palette_rgb_list, outline_ink_rgb).
    """
    h, w = rgba.shape[:2]
    alpha = rgba[..., 3]
    fg = alpha >= 64
    rgb = rgba[..., :3].copy()

    # Fill exterior with nearest foreground pixel before bilateral filter so filter never mixes black/white background
    fg_u8 = fg.astype(np.uint8)
    _, labels = cv2.distanceTransformWithLabels(
        (fg_u8 == 0).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL
    )
    fys, fxs = np.where(fg)
    idx = np.clip(labels - 1, 0, len(fys) - 1)
    filled_rgb = rgb[fys[idx], fxs[idx]]

    # Light edge-preserving bilateral denoise (removes JPEG block noise, keeps thin strokes sharp!)
    smooth = cv2.bilateralFilter(filled_rgb, d=5, sigmaColor=22, sigmaSpace=3)
    # Keep very thin high-contrast features (white catchlights, whiskers) unblurred from raw rgb!
    raw_gray = cv2.cvtColor(filled_rgb, cv2.COLOR_RGB2GRAY).astype(np.float32)
    lap = np.abs(cv2.Laplacian(raw_gray, cv2.CV_32F, ksize=3))
    preserve_sharp = (lap > 38.0) | ((raw_gray > 225.0) & fg)
    base_rgb = np.where(preserve_sharp[..., None], filled_rgb, smooth)

    # Convert to Lab & HSV for clean semantic bucketing
    hsv = cv2.cvtColor(base_rgb, cv2.COLOR_RGB2HSV)
    lab = cv2.cvtColor(base_rgb, cv2.COLOR_RGB2LAB).astype(np.float32)

    fg_rgb = base_rgb[fg]
    fg_hsv = hsv[fg]
    fg_lab = lab[fg]

    # 1. Detect outline ink color (dark pixels near the outer contour)
    eroded = cv2.erode(fg_u8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    border_band = fg & (eroded == 0)
    border_dark = border_band & (hsv[..., 2] < 95)
    if border_dark.sum() >= 30:
        ink_rgb = np.median(base_rgb[border_dark], axis=0)
    else:
        dark_all = fg & (hsv[..., 2] < 90)
        ink_rgb = np.median(base_rgb[dark_all], axis=0) if dark_all.sum() > 0 else np.array([35, 23, 18], dtype=np.float32)
    ink_rgb_list = [int(round(c)) for c in ink_rgb]

    # Build locked anchor colors + body Lab k-means clusters
    anchors_rgb: list[np.ndarray] = [ink_rgb.astype(np.float32)]

    # 2. Pure/bright white highlights (eye catchlights, buck teeth, sclera)
    white_mask = (fg_hsv[:, 2] >= 228) & (fg_hsv[:, 1] <= 38)
    if white_mask.sum() >= 6:
        anchors_rgb.append(np.percentile(fg_rgb[white_mask], 75, axis=0).astype(np.float32))

    # 3. Rosy blush / pink nose / pink ear accent
    r_f = fg_rgb[:, 0].astype(np.float32)
    g_f = fg_rgb[:, 1].astype(np.float32)
    b_f = fg_rgb[:, 2].astype(np.float32)
    blush_mask = (r_f > 180) & ((r_f - g_f) > 35) & (b_f > 75) & (b_f < 210) & (g_f < 185)
    if blush_mask.sum() >= 12:
        anchors_rgb.append(np.median(fg_rgb[blush_mask], axis=0).astype(np.float32))

    # 4. Cluster remaining interior pixels in CIE Lab space
    dark_mask = fg_hsv[:, 2] < 80
    body_mask = (~dark_mask) & (~white_mask)
    if body_mask.sum() >= 50:
        body_lab = fg_lab[body_mask]
        # Deterministic subsample for fast k-means
        step = max(1, len(body_lab) // 8000)
        sample = body_lab[::step].astype(np.float32)
        k = min(n_body_clusters, max(2, len(sample) // 20))
        criteria = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 40, 0.2)
        cv2.setRNGSeed(42)
        _, _, centers_lab = cv2.kmeans(sample, k, None, criteria, 4, cv2.KMEANS_PP_CENTERS)
        centers_rgb = cv2.cvtColor(
            np.clip(np.round(centers_lab), 0, 255).astype(np.uint8).reshape(1, -1, 3),
            cv2.COLOR_LAB2RGB,
        ).reshape(-1, 3).astype(np.float32)
        for c in centers_rgb:
            anchors_rgb.append(c)

    # Deduplicate palette entries that are too close in Lab (< 8.5 deltaE)
    palette_rgb: list[np.ndarray] = []
    palette_lab: list[np.ndarray] = []
    for c in anchors_rgb:
        c_u8 = np.clip(np.round(c), 0, 255).astype(np.uint8).reshape(1, 1, 3)
        c_lab = cv2.cvtColor(c_u8, cv2.COLOR_RGB2LAB).reshape(3).astype(np.float32)
        if all(float(np.linalg.norm(c_lab - pl)) > 8.5 for pl in palette_lab):
            palette_rgb.append(c.astype(np.float32))
            palette_lab.append(c_lab)

    pal_rgb_arr = np.stack(palette_rgb, axis=0)  # (P, 3)
    pal_lab_arr = np.stack(palette_lab, axis=0)  # (P, 3)

    # Assign each foreground pixel to nearest palette color in Lab space,
    # keeping gentle anti-aliasing on high-gradient transitions (blend 85% quantized + 15% clean base)
    # so fine thin lines and cel edges stay crisp without staircase aliasing!
    flat_lab = lab.reshape(-1, 3)
    dists = np.sum((flat_lab[:, None, :] - pal_lab_arr[None, :, :]) ** 2, axis=-1)
    nearest = np.argmin(dists, axis=-1).reshape(h, w)
    quant_rgb = pal_rgb_arr[nearest]

    # Keep crisp pure quantization on flat regions, soft 25% anti-alias blend on narrow edge transitions
    grad_mag = np.hypot(cv2.Sobel(raw_gray, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(raw_gray, cv2.CV_32F, 0, 1, ksize=3))
    aa_blend = np.clip((grad_mag - 45.0) / 140.0, 0.0, 0.30)[..., None]
    final_rgb = (1.0 - aa_blend) * quant_rgb + aa_blend * base_rgb.astype(np.float32)

    out = np.zeros_like(rgba)
    out[..., :3] = np.clip(np.round(final_rgb), 0, 255).astype(np.uint8)
    out[..., 3] = alpha
    palette_out = [[int(round(v)) for v in c] for c in pal_rgb_arr]
    return out, palette_out, ink_rgb_list


def build_semantic_weight_map(
    rgba: np.ndarray,
    anchor: dict[str, Any] | None = None,
) -> tuple[np.ndarray, dict[str, Any]]:
    """
    Build Semantic Importance Weight Map W(x, y) from image features (+ optional semantic anchor):
      - Outside alpha mask: 16.0 (strict zero-bleed penalty)
      - Outer silhouette boundary: 4.5
      - Interior flat body base: 1.0
      - High-contrast small facial/eye/catchlight/tooth/blush/whisker/feature details: 8.0 - 16.0
      - Fine internal dark strokes (smile, whiskers, crosshatch, shell scutes): 5.0 - 10.0
    Also returns detected eye catchlight coordinates and face ROI bounding circle.
    """
    from anchors import bbox_world_to_mask, point_in_bbox, world_to_px

    h, w = rgba.shape[:2]
    rgb = rgba[..., :3]
    alpha = rgba[..., 3].astype(np.float32) / 255.0
    fg = alpha >= 0.5
    fg_u8 = fg.astype(np.uint8)

    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB).astype(np.float32)
    val = hsv[..., 2].astype(np.float32)
    sat = hsv[..., 1].astype(np.float32)

    head_bbox = anchor.get("head_bbox") if anchor else None
    snout_bbox = anchor.get("snout_or_beak_bbox") if anchor else None

    W = np.ones((h, w), dtype=np.float32)
    # 1. Very high bleed penalty outside foreground
    W[alpha < 0.05] = 16.0

    # 2. Silhouette boundary pixels
    dist_in = cv2.distanceTransform(fg_u8, cv2.DIST_L2, 5)
    boundary = (fg & (dist_in <= 3.5)) | ((alpha >= 0.05) & (alpha < 0.95))
    W = np.where(boundary, np.maximum(W, 4.5), W)

    # 3. Detect dark pixels & fine internal dark strokes (eyes, nose, mouth, whiskers, crosshatch, scutes)
    dark = fg & (val < 78.0)
    internal_dark = dark & (dist_in > 3.5)
    # Thin internal dark strokes (distance to non-dark <= 4px)
    dist_dark = cv2.distanceTransform(dark.astype(np.uint8), cv2.DIST_L2, 5)
    thin_strokes = internal_dark & (dist_dark <= 4.5)
    W = np.where(thin_strokes, np.maximum(W, 5.5), W)

    # 4. Detect eye catchlights: small bright white blobs (area 2..160 px^2) surrounded by dark ink!
    white_fg = fg & (val >= 218.0) & (sat <= 45.0) & (dist_in > 3.0)

    num_w, lbl_w, stats_w, cent_w = cv2.connectedComponentsWithStats(white_fg.astype(np.uint8), connectivity=8)
    catchlights: list[dict[str, float]] = []
    white_features_mask = np.zeros((h, w), dtype=bool)
    catchlight_core_mask = np.zeros((h, w), dtype=bool)

    for i in range(1, num_w):
        area = int(stats_w[i, cv2.CC_STAT_AREA])
        comp = (lbl_w == i)
        # Check what fraction of a 3px ring around this white blob is dark ink
        ring = (cv2.dilate(comp.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0) & (~comp)
        dark_frac = float((ring & dark).sum()) / max(int(ring.sum()), 1)
        cx, cy = float(cent_w[i][0]), float(cent_w[i][1])
        wx = round((cx / w - 0.5) * 100.0, 2)
        wy = round((0.5 - cy / h) * 100.0, 2)
        in_snout = point_in_bbox(wx, wy, snout_bbox, margin_u=0.5)
        in_head = True if head_bbox is None else point_in_bbox(wx, wy, head_bbox, margin_u=3.0)
        if 2 <= area <= 180 and dark_frac >= 0.45 and (not in_snout) and in_head:
            # Classic eye catchlight / sclera crescent!
            catchlights.append({
                "x_px": round(cx, 2),
                "y_px": round(cy, 2),
                "x_norm": wx,
                "y_norm": wy,
                "area_px": area,
            })
            catchlight_core_mask |= comp
        elif 8 <= area <= 1400 and dark_frac >= 0.25:
            # Bright white signature feature (e.g., beaver buck teeth, boar tusks!)
            white_features_mask |= comp

    # Boost eye dark blobs connected to detected catchlights
    eye_region_mask = np.zeros((h, w), dtype=bool)
    if catchlight_core_mask.any():
        # Dilate catchlights into surrounding dark eye iris
        seed = cv2.dilate(catchlight_core_mask.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (17, 17))) > 0
        eye_region_mask = (seed & dark) | catchlight_core_mask
        eye_halo = cv2.dilate(eye_region_mask.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (11, 11))) > 0
        W = np.where(eye_halo & fg, np.maximum(W, 10.0), W)
        W = np.where(eye_region_mask & fg, np.maximum(W, 12.0), W)
        W = np.where(catchlight_core_mask, np.maximum(W, 16.0), W)

    # Boost white signature features (buck teeth, tusks, stripes, etc.)
    if white_features_mask.any():
        wf_halo = cv2.dilate(white_features_mask.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0
        W = np.where(wf_halo & fg, np.maximum(W, 11.0), W)

    # 5. Detect rosy cheek blush & pink accents (exclude warm orange/tan skin where g_f - b_f > 20!)
    r_f = rgb[..., 0].astype(np.float32)
    g_f = rgb[..., 1].astype(np.float32)
    b_f = rgb[..., 2].astype(np.float32)
    blush = (
        fg
        & (r_f > 185.0)
        & ((r_f - g_f) >= 36.0)
        & ((g_f - b_f) <= 20.0)
        & ((r_f - b_f) >= 20.0)
        & (b_f > 70.0)
        & (b_f < 215.0)
        & (g_f < 175.0)
    )
    num_b, lbl_b, stats_b, _ = cv2.connectedComponentsWithStats(blush.astype(np.uint8), connectivity=8)
    blush_mask = np.zeros((h, w), dtype=bool)
    for i in range(1, num_b):
        area = int(stats_b[i, cv2.CC_STAT_AREA])
        if 10 <= area <= 1800:
            blush_mask |= (lbl_b == i)
    if blush_mask.any():
        W = np.where(blush_mask, np.maximum(W, 9.0), W)

    # 6. Face ROI estimation: prefer semantic anchor head_bbox when provided;
    # otherwise bias toward upper-front catchlights (so body highlights never drag face_roi to rear/legs!).
    ys_fg, xs_fg = np.where(fg)
    x_min_fg, x_max_fg = float(xs_fg.min()), float(xs_fg.max())
    y_min_fg, y_max_fg = float(ys_fg.min()), float(ys_fg.max())
    fg_w = max(1.0, x_max_fg - x_min_fg)
    fg_h = max(1.0, y_max_fg - y_min_fg)

    if head_bbox is not None:
        hx0, hy0, hx1, hy1 = [float(v) for v in head_bbox]
        hcx_w = 0.5 * (hx0 + hx1)
        hcy_w = 0.5 * (hy0 + hy1)
        face_cx, face_cy = world_to_px(hcx_w, hcy_w, w)
        face_r = max(24.0, 0.58 * max(abs(hx1 - hx0), abs(hy1 - hy0)) * (w / 100.0))
        head_mask = bbox_world_to_mask(head_bbox, w, margin_u=1.5) & fg
        W = np.where(head_mask, np.maximum(W, 4.0), W)
    else:
        head_cls = [
            c for c in catchlights
            if c["x_px"] >= x_min_fg + 0.42 * fg_w and c["y_px"] <= y_min_fg + 0.62 * fg_h
        ]
        if head_cls:
            ecx = float(np.mean([c["x_px"] for c in head_cls]))
            ecy = float(np.mean([c["y_px"] for c in head_cls]))
            face_cx = ecx + 0.04 * fg_w
            face_cy = ecy + 0.07 * fg_h
            face_r = 0.28 * max(fg_w, fg_h)
        else:
            # Fallback: upper-right quadrant of foreground (all SAP pets face right)
            face_cx = x_min_fg + 0.68 * fg_w
            face_cy = y_min_fg + 0.32 * fg_h
            face_r = 0.28 * max(fg_w, fg_h)

    if anchor and anchor.get("eye_centers_hint"):
        for ex, ey in anchor["eye_centers_hint"]:
            epx, epy = world_to_px(float(ex), float(ey), w)
            ey_m = np.zeros((h, w), dtype=np.uint8)
            cv2.circle(ey_m, (int(round(epx)), int(round(epy))), max(8, int(round(w * 0.045))), 1, -1)
            W = np.where((ey_m > 0) & fg, np.maximum(W, 13.0), W)

    if snout_bbox is not None:
        snout_m = bbox_world_to_mask(snout_bbox, w, margin_u=1.0) & fg
        W = np.where(snout_m, np.maximum(W, 9.5), W)

    yy, xx = np.mgrid[0:h, 0:w]
    face_roi = (((xx - face_cx) ** 2 + (yy - face_cy) ** 2) <= face_r ** 2) & fg

    # 7. Local color gradient (Lab Sobel) for crisp internal features (nose, smile, whiskers, shell, crosshatch)
    grad_lab = np.zeros((h, w), dtype=np.float32)
    for ch in range(3):
        gx = cv2.Sobel(lab[..., ch], cv2.CV_32F, 1, 0, ksize=3)
        gy = cv2.Sobel(lab[..., ch], cv2.CV_32F, 0, 1, ksize=3)
        grad_lab += gx * gx + gy * gy
    grad_lab = np.sqrt(grad_lab)
    high_grad = fg & (dist_in > 3.5) & (grad_lab > 45.0)

    W = np.where(high_grad, np.maximum(W, 4.5), W)
    W = np.where(face_roi, np.maximum(W, 3.0), W)
    W = np.where(face_roi & (high_grad | internal_dark), np.maximum(W, 9.5), W)

    meta = {
        "catchlights": catchlights,
        "face_roi": {
            "cx_px": round(face_cx, 2),
            "cy_px": round(face_cy, 2),
            "r_px": round(face_r, 2),
            "cx_norm": round((face_cx / w - 0.5) * 100.0, 2),
            "cy_norm": round((0.5 - face_cy / h) * 100.0, 2),
            "r_norm": round(face_r / w * 100.0, 2),
        },
        "fg_coverage": round(float(fg.mean()), 4),
    }
    return W, meta


def preprocess_animal(
    animal_id: str,
    src_path: Path | None = None,
    out_dir: Path = FIT_READY_DIR,
    out_size: int = 256,
    anchor: dict[str, Any] | None = None,
) -> dict[str, Any]:
    out_dir.mkdir(parents=True, exist_ok=True)
    if src_path is None:
        src_path = find_master_image(animal_id)

    im = Image.open(src_path).convert("RGB")
    rgb = np.asarray(im, dtype=np.uint8)

    rgba_raw = extract_foreground_rgba(rgb)
    rgba_norm, norm_info = normalize_to_canvas(rgba_raw, out_size=out_size)
    rgba_cel, palette, ink_rgb = simplify_cel_colors(rgba_norm)
    weights, sem_meta = build_semantic_weight_map(rgba_cel, anchor=anchor)

    out_png = out_dir / f"{animal_id}.png"
    out_raw_png = out_dir / f"{animal_id}_norm_raw.png"
    out_w_npy = out_dir / f"{animal_id}_weights.npy"
    out_meta = out_dir / f"{animal_id}_meta.json"

    Image.fromarray(rgba_cel, mode="RGBA").save(out_png)
    Image.fromarray(rgba_norm, mode="RGBA").save(out_raw_png)
    np.save(out_w_npy, weights.astype(np.float32))

    full_meta = {
        "animal_id": animal_id,
        "source": str(src_path),
        "fit_ready_png": str(out_png),
        "weights_npy": str(out_w_npy),
        "normalization": norm_info,
        "outline_ink_rgb": ink_rgb,
        "palette_rgb": palette,
        "palette_count": len(palette),
        "semantic": sem_meta,
    }
    if anchor is not None:
        full_meta["anchor"] = anchor
    out_meta.write_text(json.dumps(full_meta, indent=2), encoding="utf-8")
    return full_meta


def save_diagnostic_sheet(animal_ids: tuple[str, ...] = GOLDEN_ANIMALS, out_dir: Path = FIT_READY_DIR) -> Path:
    """Create a visual diagnostic grid showing Raw Norm | Fit-Ready Cel | Weight Heatmap | On Grass."""
    cell = 160
    cols = 4
    rows = len(animal_ids)
    sheet = Image.new("RGB", (cols * cell, rows * cell), (32, 34, 42))
    grass = Image.new("RGBA", (cell, cell), (0x7A, 0xC4, 0x54, 255))

    for r, aid in enumerate(animal_ids):
        raw = Image.open(out_dir / f"{aid}_norm_raw.png").convert("RGBA").resize((cell, cell), Image.Resampling.LANCZOS)
        cel = Image.open(out_dir / f"{aid}.png").convert("RGBA").resize((cell, cell), Image.Resampling.LANCZOS)
        W = np.load(out_dir / f"{aid}_weights.npy")

        # Col 0: Raw norm on checker/white
        bg_w = Image.new("RGBA", (cell, cell), (245, 245, 245, 255))
        sheet.paste(Image.alpha_composite(bg_w, raw).convert("RGB"), (0, r * cell))

        # Col 1: Fit-ready cel on white
        sheet.paste(Image.alpha_composite(bg_w, cel).convert("RGB"), (cell, r * cell))

        # Col 2: Fit-ready cel on grass (verify ZERO white fringe!)
        sheet.paste(Image.alpha_composite(grass, cel).convert("RGB"), (2 * cell, r * cell))

        # Col 3: Semantic weight map visualization (log-scaled inferno colormap, mask outside to dark slate)
        a_mask = (np.asarray(Image.open(out_dir / f"{aid}.png"))[..., 3] >= 128)
        w_vis = np.where(a_mask, np.clip(W / 16.0, 0.0, 1.0), 0.0)
        w_u8 = np.clip(np.round(w_vis * 255.0), 0, 255).astype(np.uint8)
        heat = cv2.applyColorMap(w_u8, cv2.COLORMAP_INFERNO)
        heat = cv2.cvtColor(heat, cv2.COLOR_BGR2RGB)
        heat[~a_mask] = (28, 32, 46)
        heat_im = Image.fromarray(heat).resize((cell, cell), Image.Resampling.BILINEAR)
        sheet.paste(heat_im, (3 * cell, r * cell))

    out_path = out_dir / "preprocess_check.png"
    sheet.save(out_path)
    return out_path


def main() -> None:
    parser = argparse.ArgumentParser(description="Preprocess Master Artworks into fit-ready 256x256 PNGs + semantic weight maps")
    parser.add_argument("animals", nargs="*", default=list(GOLDEN_ANIMALS), help="Animal IDs to preprocess")
    parser.add_argument("--size", type=int, default=256)
    args = parser.parse_args()

    for aid in args.animals:
        meta = preprocess_animal(aid, out_size=args.size)
        sem = meta["semantic"]
        print(
            f"[OK] {aid:8s}: span=({meta['normalization']['w_norm']:.1f}x{meta['normalization']['h_norm']:.1f}), "
            f"palette={meta['palette_count']}, ink={meta['outline_ink_rgb']}, "
            f"catchlights={len(sem['catchlights'])}, face_roi=({sem['face_roi']['cx_norm']:.1f},{sem['face_roi']['cy_norm']:.1f},r={sem['face_roi']['r_norm']:.1f})"
        )

    if len(args.animals) >= 2:
        diag = save_diagnostic_sheet(tuple(args.animals))
        print(f"Diagnostic sheet saved: {diag}")


if __name__ == "__main__":
    main()
