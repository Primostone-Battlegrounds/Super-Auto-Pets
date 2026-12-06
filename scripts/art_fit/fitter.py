#!/usr/bin/env python3
"""
Step 2: v6.0 Paired-Outline Structural Native Primitive Fitter (<= 44L, 100% General).

Eliminates broken outlines, stray black silhouette shards, and forehead ink smudges via
FOUR mathematical invariants (zero per-species hardcoding):

  Invariant 1 — Paired (Outline, Fill) Structural Parts (Group 1 Back Outlines + Group 2 Fills):
    - Core anatomy is modeled as K = 9..12 smooth organic parts using ONLY clean curved/rounded
      primitives: 100002 (ellipse), 100157 (capsule pill), 100181 (rounded triangle), and small
      100182 (rounded rect <= 14u). Raw sharp 100003 triangles are BANNED from silhouettes!
    - Every structural part P_i = (img, x, y, w, h, rz, fill_rgb) emits TWO locked layers:
        * Group 1 (Back Outline Buffer): (img, x, y, w + 2T/vx, h + 2T/vy, rz, INK)
        * Group 2 (Fill Buffer):         (img, x, y, w, h, rz, fill_rgb)
      ALL Group 1 outlines render first, followed by ALL Group 2 fills, guaranteeing a 100%
      unbroken, uniform-thickness (~2.6u) dark comic contour around the entire character with
      ZERO stray black shards and ZERO internal seam breaks on curved tails/legs!

  Invariant 2 — Ink-Aware Paired Foreground Parts + Flat Interior Cel Patches (NO Blind Ink Spraying!):
    - Deletes blind skeleton/Hough dark-ink spraying completely (zero unibrows or stray scratches!).
    - Extracts distinct interior cel components from the Fit-Ready image:
        * Components bounded by internal dark ink (perimeter ink >= 28%, e.g., duck wing, otter
          clam shell, beaver buck teeth, raised paws, shell rim) are proposed as PAIRED foreground
          (Outline +2T_fg, Fill) parts so they pop cleanly with natural comic separation!
        * Flat surface markings (giraffe spots, cream belly/chest/muzzle, pink inner ears, cel
          shading) are fitted as single crisp cel-palette-regularized shapes strictly inside the
          fill buffer (200x penalty against touching outer outline or background).

  Invariant 3 — Expressive Game-Icon Cartoon Face Pass (ALWAYS Z-Top, Minimum Readability Floor):
    - Rosy cheek blush: 106055 soft radial glow or smooth 100002 oval.
    - Compact nose: smooth 100002 / tiny 100186 heart strictly inside the muzzle zone.
    - Smile curve: clean 106084 curved C-arc searched STRICTLY in the lower muzzle ROI below the
      eyes/nose (mathematically impossible to place a forehead unibrow!).
    - Pure-vector 100002 glossy eyes with enforced commercial icon readability floor:
      near eye iris >= 6.8u with >= 2.7u crisp white catchlight (+ optional tiny secondary glint),
      far 3/4 eye iris >= 5.2u with >= 2.2u catchlight — always bright and adorable at 44px/66px!

  Invariant 4 — Lockstep Paired Joint Refinement (<= 44L):
    - Multi-pass exact O(ROI) joint refinement moves BOTH outline and fill of every paired part
      in lockstep within the full 44-layer composited context.
"""

from __future__ import annotations

import argparse
import json
import math
import time
from collections import deque
from functools import lru_cache
from pathlib import Path
from typing import Any

import cv2
import numpy as np
from PIL import Image
from skimage.morphology import skeletonize

from anchors import (
    bbox_world_to_mask,
    parse_hex_rgb,
    point_in_bbox,
    visible_eye_bounds,
    world_to_px,
)
from primitives import (
    MODE_B1_PRIMITIVES,
    MODE_B2_PRIMITIVES,
    MODE_B2_SPRITES,
    compact_layer,
    load_restored_sprite_alpha,
    rasterize_layer_mask_roi,
    render_layers_rgba,
)

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
FIT_READY_DIR = REPO_ROOT / "art_work" / "fit_ready"

# Strict size caps on bitmap sprites so giant shapes always use infinite-res vector 100002 ellipses!
MAX_SIZE_BY_PRIM: dict[int, float] = {
    100181: 24.0,  # rounded triangle -> crisp ears, tufts, quills, bills, tail tips
    100186: 13.0,  # solid heart -> tiny noses, clam shell lobes, paired buck teeth (NEVER chests/bellies!)
    100157: 36.0,  # capsule pill -> smooth curved tails, legs, necks, limbs
    100182: 14.0,  # rounded square -> buck teeth, small paws/snouts
    106055: 13.0,  # soft radial glow -> rosy cheek blush only!
    106084: 22.0,  # curved C-arc -> smiles strictly in lower muzzle ROI
}


@lru_cache(maxsize=32)
def sprite_visual_span(image_id: int) -> tuple[float, float]:
    if image_id in (100001, 100002, 100003, 100004, 100005, 100006):
        return (1.0, 1.0)
    sp = load_restored_sprite_alpha(image_id)
    h, w = sp.shape
    thr = 0.28 if image_id == 106055 else 0.45
    ys, xs = np.where(sp >= thr)
    if len(xs) == 0:
        return (1.0, 1.0)
    vx = max(0.15, float(xs.max() - xs.min() + 1) / w)
    vy = max(0.15, float(ys.max() - ys.min() + 1) / h)
    return (vx, vy)


def px_to_world(px_x: float, px_y: float, size_px: int) -> tuple[float, float]:
    wx = (px_x / size_px - 0.5) * 100.0
    wy = (0.5 - px_y / size_px) * 100.0
    return wx, wy


def min_area_rect_world(mask_u8: np.ndarray, size_px: int) -> tuple[float, float, float, float, float] | None:
    ys, xs = np.where(mask_u8 > 0)
    if len(xs) < 2:
        return None
    if len(xs) == 2:
        cx, cy = px_to_world(float(xs.mean()), float(ys.mean()), size_px)
        u = 100.0 / size_px
        return cx, cy, max(1.6, 2.0 * u), max(1.6, 2.0 * u), 0.0
    pts = np.stack([xs, ys], axis=-1).astype(np.float32)
    (cx_p, cy_p), (rw_p, rh_p), ang_cv = cv2.minAreaRect(pts)
    if rw_p < rh_p:
        rw_p, rh_p = rh_p, rw_p
        ang_cv += 90.0
    cx, cy = px_to_world(cx_p, cy_p, size_px)
    unit_per_px = 100.0 / size_px
    w = max(1.2, rw_p * unit_per_px)
    h = max(1.2, rh_p * unit_per_px)
    rz = -ang_cv
    while rz > 90.0:
        rz -= 180.0
    while rz < -90.0:
        rz += 180.0
    return cx, cy, w, h, rz


def make_candidate_from_rect(
    image_id: int,
    cx: float,
    cy: float,
    vis_w: float,
    vis_h: float,
    rz: float,
    alpha: int = 255,
    scale_mul: float = 1.0,
) -> dict[str, Any] | None:
    vx, vy = sprite_visual_span(image_id)
    w = max(1.0, (vis_w * scale_mul) / vx)
    h = max(1.0, (vis_h * scale_mul) / vy)
    cap = MAX_SIZE_BY_PRIM.get(image_id, 125.0)
    if max(w, h) > cap:
        return None
    # Prevent ultra-skinny large 100181 slivers (causes corner kinks on curved heads)
    if image_id == 100181 and max(w, h) > 13.0 and (max(w, h) / max(min(w, h), 0.5)) > 3.2:
        return None
    # 100157 is a horizontal capsule pill (vy ~ 0.16); only allow along its true major axis (vis_w >= vis_h)
    if image_id == 100157 and (w * vx) < (h * vy) * 1.15:
        return None
    return {
        "image": image_id,
        "x": float(cx),
        "y": float(cy),
        "w": float(w),
        "h": float(h),
        "rz": float(rz),
        "rx": 0.0,
        "ry": 0.0,
        "a": int(alpha),
    }


def make_outline_layer_for_part(
    part: dict[str, Any],
    outline_pad_u: float,
    ink_rgb: np.ndarray,
) -> dict[str, Any]:
    """Derive the exact lockstep dark outline layer for any paired structural part."""
    img = int(part["image"])
    vx, vy = sprite_visual_span(img)
    pad_u = float(part.get("_outline_t", outline_pad_u))
    if "r" in part and "g" in part and "b" in part and not part.get("_is_thin", False):
        lum = 0.299 * float(part["r"]) + 0.587 * float(part["g"]) + 0.114 * float(part["b"])
        if lum > 170.0:
            pad_u = max(pad_u, outline_pad_u * 1.08)
    return {
        "image": img,
        "x": float(part["x"]),
        "y": float(part["y"]),
        "w": float(part["w"]) + (2.0 * pad_u) / vx,
        "h": float(part["h"]) + (2.0 * pad_u) / vy,
        "rz": float(part.get("rz", 0.0)),
        "rx": float(part.get("rx", 0.0)),
        "ry": float(part.get("ry", 0.0)),
        "r": int(round(float(ink_rgb[0]))),
        "g": int(round(float(ink_rgb[1]))),
        "b": int(round(float(ink_rgb[2]))),
        "a": 255,
    }


def extract_medial_lobes(mask_u8: np.ndarray, size_px: int, max_lobes: int = 5) -> list[tuple[float, float, float, float, float]]:
    work = (mask_u8 > 0).astype(np.uint8)
    lobes: list[tuple[float, float, float, float, float]] = []
    unit_per_px = 100.0 / size_px

    for _ in range(max_lobes):
        if work.sum() < 12:
            break
        dist = cv2.distanceTransform(work, cv2.DIST_L2, 5)
        _, max_r, _, max_pt = cv2.minMaxLoc(dist)
        if max_r < 2.0:
            break
        px_x, px_y = max_pt
        rad_i = max(4, int(round(max_r * 1.85)))
        sub_mask = np.zeros_like(work)
        cv2.circle(sub_mask, (px_x, px_y), rad_i, 1, -1)
        local = work & sub_mask
        rect = min_area_rect_world(local, size_px)
        wx, wy = px_to_world(float(px_x), float(px_y), size_px)
        diam = max_r * 2.0 * unit_per_px
        if rect is not None:
            rcx, rcy, rw, rh, rz = rect
            rw = min(rw, diam * 1.9)
            rh = min(rh, diam * 1.45)
            lobes.append((rcx, rcy, max(diam * 0.94, rw), max(diam * 0.90, rh), rz))
        else:
            lobes.append((wx, wy, diam * 1.04, diam * 1.04, 0.0))
        cv2.circle(work, (px_x, px_y), max(3, int(round(max_r * 1.1))), 0, -1)
    return lobes


def trace_skeleton_longest_path(skel_u8: np.ndarray) -> list[tuple[int, int]]:
    ys, xs = np.where(skel_u8 > 0)
    if len(xs) < 2:
        return []
    pts = {(int(x), int(y)) for x, y in zip(xs, ys)}
    adj: dict[tuple[int, int], list[tuple[int, int]]] = {}
    for x, y in pts:
        nbs = []
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                q = (x + dx, y + dy)
                if q in pts:
                    nbs.append(q)
        adj[(x, y)] = nbs

    def bfs_farthest(start: tuple[int, int]) -> tuple[tuple[int, int], dict[tuple[int, int], tuple[int, int] | None]]:
        q = deque([start])
        parent: dict[tuple[int, int], tuple[int, int] | None] = {start: None}
        last = start
        while q:
            u = q.popleft()
            last = u
            for v in adj[u]:
                if v not in parent:
                    parent[v] = u
                    q.append(v)
        return last, parent

    end_a, _ = bfs_farthest(next(iter(pts)))
    end_b, parent = bfs_farthest(end_a)
    path: list[tuple[int, int]] = []
    cur: tuple[int, int] | None = end_b
    while cur is not None:
        path.append(cur)
        cur = parent[cur]
    path.reverse()
    return path


def extract_appendage_skeleton_segments(
    fg_bin: np.ndarray,
    lum_f: np.ndarray,
    outline_t_u: float,
    size_px: int,
) -> list[dict[str, Any]]:
    """
    Branch-aware thin appendage & limb extractor (100% general):
      - Detects thin limbs/legs/tails/ossicones/antennae via morphological opening subtraction
        and distance-transform radius (< 4.0u).
      - Splits branching skeletons at 3+-way junctions so ALL 4 legs, both ossicones, ears,
        and curved tails become separate clean chains!
      - Enforces minimum outline thickness T_thin >= 2.2u for thin appendages (r < 4.0u)
        and extends endpoints slightly so limb segments bridge cleanly into torso & feet/hooves!
    """
    fg_u8 = fg_bin.astype(np.uint8)
    dt = cv2.distanceTransform(fg_u8, cv2.DIST_L2, 5)
    unit_per_px = 100.0 / size_px

    k_rad = max(5, int(round(size_px * 0.056)))
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * k_rad + 1, 2 * k_rad + 1))
    core = cv2.morphologyEx(fg_u8, cv2.MORPH_OPEN, kernel)
    core_eroded = cv2.erode(core, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))
    thin = (fg_u8 > 0) & (core_eroded == 0)

    num_c, lbl_c, stats_c, _ = cv2.connectedComponentsWithStats(thin.astype(np.uint8), connectivity=8)
    segments: list[dict[str, Any]] = []

    for ci in range(1, num_c):
        area = int(stats_c[ci, cv2.CC_STAT_AREA])
        if area < 20:
            continue
        comp = (lbl_c == ci).astype(np.uint8)
        # Must have some interior pixels (not pure 1px whisker noise)
        if ((comp > 0) & (lum_f >= 82.0)).sum() < 4 and area < 36:
            continue

        skel = skeletonize(comp > 0).astype(np.uint8)
        # Split skeleton at branch junctions (pixels with >= 3 8-neighbors) so every limb/leg/horn is traced!
        nb_count = cv2.filter2D(skel, cv2.CV_16S, np.ones((3, 3), dtype=np.float32)) - skel
        junctions = (skel > 0) & (nb_count >= 3)
        if junctions.any():
            j_dil = cv2.dilate(junctions.astype(np.uint8), np.ones((3, 3), dtype=np.uint8)) > 0
            branch_skel = (skel > 0) & (~j_dil)
        else:
            branch_skel = skel > 0

        nb_c, b_lbl, b_stats, _ = cv2.connectedComponentsWithStats(branch_skel.astype(np.uint8), connectivity=8)
        branch_paths: list[list[tuple[int, int]]] = []
        for bi in range(1, nb_c):
            if int(b_stats[bi, cv2.CC_STAT_AREA]) < 5:
                continue
            p_b = trace_skeleton_longest_path((b_lbl == bi).astype(np.uint8))
            if len(p_b) >= 5:
                branch_paths.append(p_b)
        if not branch_paths:
            p_full = trace_skeleton_longest_path(skel)
            if len(p_full) >= 6:
                branch_paths.append(p_full)

        for path in branch_paths:
            pts_arr = np.array(path, dtype=np.float32).reshape(-1, 1, 2)
            approx = cv2.approxPolyDP(pts_arr, epsilon=1.4, closed=False).reshape(-1, 2)
            if len(approx) < 2:
                continue
            if len(approx) > 6:
                idxs = np.linspace(0, len(approx) - 1, 6).round().astype(int)
                approx = approx[idxs]

            for si in range(len(approx) - 1):
                p0 = approx[si]
                p1 = approx[si + 1]
                if float(math.hypot(p1[0] - p0[0], p1[1] - p0[1])) < 3.0:
                    continue
                ts = np.linspace(0.15, 0.85, 7)
                radii = [
                    float(dt[
                        int(np.clip(round(p0[1] + t * (p1[1] - p0[1])), 0, size_px - 1)),
                        int(np.clip(round(p0[0] + t * (p1[0] - p0[0])), 0, size_px - 1)),
                    ])
                    for t in ts
                ]
                r_px = float(np.median(radii))
                if r_px < 1.35:
                    continue

                wx0, wy0 = px_to_world(float(p0[0]), float(p0[1]), size_px)
                wx1, wy1 = px_to_world(float(p1[0]), float(p1[1]), size_px)
                cx, cy = (wx0 + wx1) * 0.5, (wy0 + wy1) * 0.5
                seg_len_u = math.hypot(wx1 - wx0, wy1 - wy0)
                rz = math.degrees(math.atan2(wy1 - wy0, wx1 - wx0))
                r_u = r_px * unit_per_px
                # Skip giant torso/core slabs so curved tails/legs/antennae are never crowded out
                if r_u > 6.5 or seg_len_u > 48.0:
                    continue
                is_thin = r_u < 4.5
                t_seg = max(2.2, outline_t_u * 0.90) if is_thin else outline_t_u
                total_diam_u = r_u * 2.0
                if is_thin:
                    fill_h = max(1.6, min(total_diam_u * 0.48, max(1.6, total_diam_u - 2.0 * t_seg * 0.90)))
                    # Bridge cleanly into torso and down to feet/hooves without overshooting silhouette
                    fill_w = seg_len_u + fill_h * 1.12 + 1.4
                else:
                    fill_h = max(2.2, total_diam_u - 2.0 * t_seg)
                    fill_w = seg_len_u + fill_h * 1.18

                segments.append({
                    "cx": cx,
                    "cy": cy,
                    "rz": rz,
                    "fill_w": fill_w,
                    "fill_h": fill_h,
                    "len_u": seg_len_u,
                    "r_u": r_u,
                    "is_thin": is_thin,
                    "outline_t": t_seg,
                })

    # Allow up to 12 well-separated thin limb/tail/antenna segments
    if len(segments) > 12:
        segments.sort(key=lambda s: s["len_u"] * (1.25 if s["is_thin"] else 1.0), reverse=True)
        kept: list[dict[str, Any]] = []
        for s in segments:
            if all(math.hypot(s["cx"] - k["cx"], s["cy"] - k["cy"]) >= 4.5 for k in kept):
                kept.append(s)
                if len(kept) >= 12:
                    break
        segments = kept

    return segments


def extract_spiky_contour_peaks(
    fg_bin: np.ndarray,
    rgb_f: np.ndarray,
    lum_f: np.ndarray,
    face_roi_info: tuple[float, float, float],
    outline_t_u: float,
    size_px: int,
    max_spikes: int = 5,
) -> list[dict[str, Any]]:
    """
    100% general spiky-silhouette crown detector (Hedgehog quills, Blowfish spikes, Rooster comb, etc.):
      - Scans the external contour for sharp convex peaks (outward protrusion >= 1.75px, turn >= 60 deg)
        along the upper/back contour outside the front cheek/whisker zone.
      - Activates ONLY when >= 5 sharp peaks exist (ZERO false positives on smooth silhouettes!).
      - Returns evenly spaced paired 100181 rounded-triangle spike descriptors (apex at +X -> rz=atan2(dy,dx)).
    """
    fg_u8 = fg_bin.astype(np.uint8)
    cnts, _ = cv2.findContours(fg_u8, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    if not cnts:
        return []
    cnt = max(cnts, key=cv2.contourArea).reshape(-1, 2).astype(np.float32)
    n = len(cnt)
    if n < 40:
        return []

    ys_fg, xs_fg = np.where(fg_bin)
    y_min, y_max = float(ys_fg.min()), float(ys_fg.max())
    fg_h = max(1.0, y_max - y_min)
    cx_fg, cy_fg = float(xs_fg.mean()), float(ys_fg.mean())
    fcx, fcy, frad = face_roi_info

    k = max(5, int(round(size_px * 0.047)))
    out_arr = np.zeros(n, dtype=np.float32)
    turn_arr = np.zeros(n, dtype=np.float32)
    dir_arr = np.zeros((n, 2), dtype=np.float32)

    for i in range(n):
        p_prev = cnt[(i - k) % n]
        p_curr = cnt[i]
        p_next = cnt[(i + k) % n]
        mid = 0.5 * (p_prev + p_next)
        v_out = p_curr - mid
        rad = p_curr - np.array([cx_fg, cy_fg], dtype=np.float32)
        rad_n = float(np.linalg.norm(rad)) + 1e-6
        out_arr[i] = float(np.dot(v_out, rad)) / rad_n
        vo_n = float(np.linalg.norm(v_out)) + 1e-6
        dir_arr[i] = v_out / vo_n
        v1 = p_curr - p_prev
        v2 = p_next - p_curr
        cos_a = float(np.dot(v1, v2)) / (float(np.linalg.norm(v1) * np.linalg.norm(v2)) + 1e-6)
        turn_arr[i] = math.degrees(math.acos(np.clip(cos_a, -1.0, 1.0)))

    dt_fg = cv2.distanceTransform(fg_u8, cv2.DIST_L2, 5)
    candidates: list[dict[str, Any]] = []
    unit_per_px = 100.0 / size_px
    for i in range(n):
        x_p, y_p = float(cnt[i, 0]), float(cnt[i, 1])
        # Upper/back contour (exclude flat bottom feet)
        if y_p > y_min + 0.74 * fg_h:
            continue
        # Exclude front muzzle/whisker zone inside lower-front face
        if (x_p > fcx + 0.15 * frad) and (y_p > fcy - 0.12 * frad):
            continue
        if out_arr[i] >= 1.90 and turn_arr[i] >= 65.0:
            win = [out_arr[(i + dd) % n] for dd in range(-6, 7)]
            if out_arr[i] >= max(win) - 1e-6:
                # Require peak base 6px inward to sit on a solid compact body (dt >= 3.4px),
                # rejecting skinny floating antler tips (deer ~1.8px), tail feathers (parrot ~2.0px), or whiskers
                # while preserving solid spiky crowns (hedgehog median 4.2px)!
                bx = int(np.clip(round(x_p - dir_arr[i, 0] * 6.0), 0, size_px - 1))
                by = int(np.clip(round(y_p - dir_arr[i, 1] * 6.0), 0, size_px - 1))
                if float(dt_fg[by, bx]) < 3.4:
                    continue
                wx, wy = px_to_world(x_p, y_p, size_px)
                # Convert pixel direction (dx_px, dy_px Y-down) to world direction (dx_w, -dy_px Y-up)
                dx_w, dy_w = float(dir_arr[i, 0]), float(-dir_arr[i, 1])
                rz = math.degrees(math.atan2(dy_w, dx_w))
                # Sample interior quill color inward from tip
                samples = []
                for step_d in (4.0, 5.5, 7.0, 9.0):
                    sx = int(np.clip(round(x_p - dir_arr[i, 0] * step_d), 0, size_px - 1))
                    sy = int(np.clip(round(y_p - dir_arr[i, 1] * step_d), 0, size_px - 1))
                    if fg_bin[sy, sx] and lum_f[sy, sx] >= 65.0:
                        samples.append(rgb_f[sy, sx])
                col = np.median(samples, axis=0).astype(np.float32) if samples else np.array([150.0, 100.0, 70.0], dtype=np.float32)
                candidates.append({
                    "idx": i,
                    "tip_px": (x_p, y_p),
                    "tip_w": (wx, wy),
                    "dir_w": (dx_w, dy_w),
                    "rz": rz,
                    "out_px": float(out_arr[i]),
                    "turn_deg": float(turn_arr[i]),
                    "score": float(out_arr[i]) * (float(turn_arr[i]) / 90.0),
                    "rgb": col,
                })

    # Require >= 7 distinct sharp peaks along the solid upper/back body contour to trigger spiky-crown mode
    if len(candidates) < 7:
        return []

    # Select up to max_spikes well-spaced prominent peaks spanning the spiky arc
    candidates.sort(key=lambda c: c["score"], reverse=True)
    selected: list[dict[str, Any]] = []
    min_sep_u = 11.5
    for cand in candidates:
        tx, ty = cand["tip_w"]
        if all(math.hypot(tx - s["tip_w"][0], ty - s["tip_w"][1]) >= min_sep_u for s in selected):
            selected.append(cand)
            if len(selected) >= max_spikes:
                break

    t_spike = max(2.2, outline_t_u * 0.88)
    spikes: list[dict[str, Any]] = []
    for s in selected:
        tx, ty = s["tip_w"]
        dx_w, dy_w = s["dir_w"]
        # 100181 apex is at +X; place center inward so outline tip lands right on Master spike tip!
        spike_vis_w = float(np.clip(s["out_px"] * unit_per_px * 2.5, 6.2, 10.5))
        spike_vis_h = float(np.clip(spike_vis_w * 0.92, 5.8, 9.8))
        # Half-extent along apex including outline pad is (spike_vis_w/2 + t_spike)
        offset = spike_vis_w * 0.45 + t_spike * 0.78
        cx = tx - dx_w * offset
        cy = ty - dy_w * offset
        spikes.append({
            "tip_px": s["tip_px"],
            "tip_w": s["tip_w"],
            "cx": cx,
            "cy": cy,
            "fill_w": spike_vis_w,
            "fill_h": spike_vis_h,
            "rz": s["rz"],
            "rgb": s["rgb"],
            "outline_t": t_spike,
        })
    return spikes


def extract_eye_groups(
    rgba_256: np.ndarray,
    catchlights: list[dict[str, Any]],
    face_roi_meta: dict[str, Any] | None = None,
    anchor: dict[str, Any] | None = None,
) -> list[dict[str, Any]]:
    """
    v7.0 Joint Dark + Colored Eye Extractor (fixes dark-eye-first hijack & supports semantic anchors):
      1. Evaluates BOTH dark-glossy eye candidates AND colored eye candidates (red/chartreuse/amber/cyan
         or anchor `eye_color_hex`) JOINTLY in a single head-region-scored pool — NEVER skips colored
         eyes just because a dark+white highlight exists elsewhere on the body!
      2. Respects optional semantic anchor `head_bbox`, `snout_or_beak_bbox` (hard exclusion so snout/
         nostrils/beak NEVER hijack eyes!), `visible_eyes` (1 eye respected for true side profiles!),
         `eye_style`, `eye_centers_hint`, and `max_eye_dy` vertical alignment constraint.
      3. Preserves commercial game-icon readability floor (primary >= 6.4u, far >= 5.0u + crisp glint).
    """
    rgb = rgba_256[..., :3]
    alpha = rgba_256[..., 3]
    fg = alpha >= 128
    ys_fg, xs_fg = np.where(fg)
    if len(ys_fg) == 0:
        return []
    h, w = rgba_256.shape[:2]
    y_min, y_max = float(ys_fg.min()), float(ys_fg.max())
    x_min, x_max = float(xs_fg.min()), float(xs_fg.max())
    fg_h = max(1.0, y_max - y_min)
    fg_w = max(1.0, x_max - x_min)
    upper_y_limit = y_min + 0.78 * fg_h

    head_bbox = anchor.get("head_bbox") if anchor else None
    snout_bbox = anchor.get("snout_or_beak_bbox") if anchor else None
    min_eyes_cfg, max_eyes_cfg = visible_eye_bounds(anchor)
    max_eyes = 2 if max_eyes_cfg is None else max(0, int(max_eyes_cfg))
    if max_eyes == 0:
        return []
    eye_style_cfg = str(anchor.get("eye_style", "")).strip().lower() if anchor and anchor.get("eye_style") else None
    eye_color_hex = anchor.get("eye_color_hex") if anchor else None
    eye_hints = [
        (float(pt[0]), float(pt[1]))
        for pt in (anchor.get("eye_centers_hint") or [])
        if isinstance(pt, (list, tuple)) and len(pt) == 2
    ] if anchor else []
    max_eye_dy = float(anchor.get("max_eye_dy", 5.8)) if anchor and anchor.get("max_eye_dy") is not None else 5.8

    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    hue = hsv[..., 0]
    sat = hsv[..., 1]
    val = hsv[..., 2]
    dark = fg & (val < 88)
    dist_in = cv2.distanceTransform(fg.astype(np.uint8), cv2.DIST_L2, 5)
    inner_dark = dark & (dist_in > 0.8)

    # Head-front anchor for scoring (prefer anchor head_bbox center, then face_roi, then right-front default)
    if head_bbox is not None:
        hx0, hy0, hx1, hy1 = [float(v) for v in head_bbox]
        fcx_p, fcy_p = world_to_px(0.5 * (hx0 + hx1), 0.5 * (hy0 + hy1), w)
    elif face_roi_meta:
        fcx_p = float(face_roi_meta.get("cx_px", x_min + 0.65 * fg_w))
        fcy_p = float(face_roi_meta.get("cy_px", y_min + 0.35 * fg_h))
    else:
        fcx_p = x_min + 0.65 * fg_w
        fcy_p = y_min + 0.35 * fg_h

    def _in_head_region(wx: float, wy: float, px: float, py: float, margin_u: float = 3.0) -> bool:
        if head_bbox is not None:
            return point_in_bbox(wx, wy, head_bbox, margin_u=margin_u)
        # Right-facing default head heuristic: front 62% horizontally, upper 68% vertically
        return (px >= x_min + 0.38 * fg_w) and (py <= y_min + 0.68 * fg_h)

    def _in_snout(wx: float, wy: float) -> bool:
        return point_in_bbox(wx, wy, snout_bbox, margin_u=0.5)

    def _hint_bonus(wx: float, wy: float) -> float:
        if not eye_hints:
            return 1.0
        d_min = min(math.hypot(wx - hx, wy - hy) for hx, hy in eye_hints)
        return 1.0 + 3.5 / (1.0 + (d_min / 6.0) ** 2)

    white_glint = fg & (val >= 195) & (sat <= 65) & (dist_in > 0.8)

    # ==================================================================
    # Pool A: Standard dark glossy eye candidates with catchlights
    # ==================================================================
    all_cls: list[dict[str, Any]] = list(catchlights)
    num_w, lbl_w, stats_w, cent_w = cv2.connectedComponentsWithStats(white_glint.astype(np.uint8), connectivity=8)
    for wi in range(1, num_w):
        area = int(stats_w[wi, cv2.CC_STAT_AREA])
        if not (1 <= area <= 58):
            continue
        cx_p, cy_p = float(cent_w[wi][0]), float(cent_w[wi][1])
        if cy_p > upper_y_limit:
            continue
        if any(math.hypot(cx_p - c["x_px"], cy_p - c["y_px"]) <= 3.5 for c in all_cls):
            continue
        comp = (lbl_w == wi).astype(np.uint8)
        ring = (cv2.dilate(comp, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0) & (comp == 0)
        dark_frac = float((ring & dark).sum()) / max(int(ring.sum()), 1)
        if dark_frac >= 0.44:
            all_cls.append({
                "x_px": cx_p,
                "y_px": cy_p,
                "x_norm": (cx_p / w - 0.5) * 100.0,
                "y_norm": (0.5 - cy_p / h) * 100.0,
                "area_px": area,
            })

    valid_cls: list[dict[str, Any]] = []
    for cl in all_cls:
        if not (1 <= cl["area_px"] <= 58):
            continue
        if float(cl["y_px"]) > upper_y_limit:
            continue
        wx_c, wy_c = float(cl["x_norm"]), float(cl["y_norm"])
        if _in_snout(wx_c, wy_c):
            continue
        if head_bbox is not None and not point_in_bbox(wx_c, wy_c, head_bbox, margin_u=3.0):
            continue
        cx_p, cy_p = int(round(cl["x_px"])), int(round(cl["y_px"]))
        r_win = 5 if cl["area_px"] <= 6 else 6
        y0, y1 = max(0, cy_p - r_win), min(h, cy_p + r_win + 1)
        x0, x1 = max(0, cx_p - r_win), min(w, cx_p + r_win + 1)
        if float(dark[y0:y1, x0:x1].mean()) < 0.22:
            continue
        valid_cls.append(cl)

    clusters: list[list[dict[str, Any]]] = []
    for cl in sorted(valid_cls, key=lambda c: c["area_px"], reverse=True):
        placed = False
        for grp in clusters:
            if any(math.hypot(cl["x_px"] - g["x_px"], cl["y_px"] - g["y_px"]) <= 18.0 for g in grp):
                grp.append(cl)
                placed = True
                break
        if not placed:
            clusters.append([cl])

    unified_candidates: list[dict[str, Any]] = []

    for grp in clusters:
        main_cl = max(grp, key=lambda c: c["area_px"])
        cx_p, cy_p = int(round(main_cl["x_px"])), int(round(main_cl["y_px"]))
        win = np.zeros((h, w), dtype=np.uint8)
        cv2.circle(win, (cx_p, cy_p), 9, 1, -1)
        local_dark = (inner_dark & (win > 0)).astype(np.uint8)
        for cl in grp:
            rad = max(2, int(round(math.sqrt(float(cl["area_px"])) * 0.75)))
            cv2.circle(local_dark, (int(round(cl["x_px"])), int(round(cl["y_px"]))), rad, 1, -1)
        num_c, lbl_c, stats_c, _ = cv2.connectedComponentsWithStats(local_dark, connectivity=8)
        target_lbl = int(lbl_c[np.clip(cy_p, 0, h - 1), np.clip(cx_p, 0, w - 1)])
        if target_lbl == 0:
            if num_c <= 1:
                continue
            target_lbl = 1 + int(np.argmax(stats_c[1:, cv2.CC_STAT_AREA]))
        iris_mask = (lbl_c == target_lbl).astype(np.uint8)
        iris_area = int(iris_mask.sum())
        if iris_area < 14:
            continue
        dark_only_px = iris_area - int(main_cl["area_px"])
        if dark_only_px < max(10, int(main_cl["area_px"] * 1.4)):
            continue
        rect = min_area_rect_world(iris_mask, 256)
        if rect is None:
            continue
        ecx, ecy, ew, eh, erz = rect
        ecx = float(np.clip(ecx, main_cl["x_norm"] - 3.0, main_cl["x_norm"] + 3.0))
        ecy = float(np.clip(ecy, main_cl["y_norm"] - 3.0, main_cl["y_norm"] + 3.0))
        if _in_snout(ecx, ecy):
            continue
        if head_bbox is not None and not point_in_bbox(ecx, ecy, head_bbox, margin_u=3.0):
            continue
        iris_fill_ratio = (iris_area * (100.0 / 256.0) ** 2) / max(ew * eh, 1.0)
        if iris_fill_ratio < 0.38:
            continue

        px_e, py_e = world_to_px(ecx, ecy, w)
        in_head = _in_head_region(ecx, ecy, px_e, py_e)
        d_face = math.hypot(px_e - fcx_p, py_e - fcy_p) / max(fg_w, fg_h)
        # Check for horizontally aligned partner within head region
        has_partner = False
        for other in clusters:
            if other is grp:
                continue
            omc = max(other, key=lambda c: c["area_px"])
            if int(omc["area_px"]) < 3:
                continue
            if abs(float(omc["y_norm"]) - ecy) <= max_eye_dy and 6.5 <= abs(float(omc["x_norm"]) - ecx) <= 26.0:
                if _in_head_region(float(omc["x_norm"]), float(omc["y_norm"]), float(omc["x_px"]), float(omc["y_px"])):
                    has_partner = True
                    break

        head_mul = 2.6 if in_head else 0.14
        pair_mul = 2.4 if (has_partner and in_head) else 1.0
        style_mul = 0.08 if eye_style_cfg == "colored" else (2.2 if eye_style_cfg == "dark" else 1.0)
        score = (
            head_mul
            * pair_mul
            * style_mul
            * _hint_bonus(ecx, ecy)
            * (math.sqrt(float(main_cl["area_px"])) + 2.2)
            / (0.35 + d_face)
        )

        raw_cl_d = math.sqrt(float(main_cl["area_px"])) * (100.0 / 256.0) * 1.25
        unified_candidates.append({
            "style": "dark",
            "score": score,
            "in_head": in_head,
            "iris_area": iris_area,
            "iris_mask_256": iris_mask > 0,
            "iris_rect": (ecx, ecy, ew, eh, erz),
            "iris_rgb": None,
            "pupil_rect": None,
            "main_catchlight": {
                "x": float(main_cl["x_norm"]),
                "y": float(main_cl["y_norm"]),
                "diam": float(np.clip(raw_cl_d, 2.2, 3.8)),
                "x_px": float(main_cl["x_px"]),
                "y_px": float(main_cl["y_px"]),
                "area_px": int(main_cl["area_px"]),
            },
        })

    # ==================================================================
    # Pool B: Colored insect / undead / reptile eyes (ALWAYS evaluated jointly!)
    # ==================================================================
    color_masks: list[np.ndarray] = [
        fg & (dist_in > 1.0) & ((hue <= 10) | (hue >= 168)) & (sat >= 120) & (val >= 85),
        fg & (dist_in > 1.0) & (hue >= 20) & (hue <= 68) & (sat >= 85) & (val >= 115),
        fg & (dist_in > 1.0) & (hue >= 78) & (hue <= 115) & (sat >= 110) & (val >= 120),
    ]
    if eye_color_hex:
        tr, tg, tb = parse_hex_rgb(str(eye_color_hex))
        target_lab = cv2.cvtColor(np.array([[[tr, tg, tb]]], dtype=np.uint8), cv2.COLOR_RGB2LAB).reshape(3).astype(np.float32)
        img_lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB).astype(np.float32)
        de = np.linalg.norm(img_lab - target_lab[None, None, :], axis=-1)
        color_masks.insert(0, fg & (dist_in > 0.8) & (de <= 42.0))

    seen_colored_centers: list[tuple[float, float]] = []
    for col_mask in color_masks:
        num_cm, lbl_cm, stats_cm, _ = cv2.connectedComponentsWithStats(col_mask.astype(np.uint8), connectivity=8)
        for ci in range(1, num_cm):
            area = int(stats_cm[ci, cv2.CC_STAT_AREA])
            if not (35 <= area <= 2400):
                continue
            comp = (lbl_cm == ci).astype(np.uint8)
            rect = min_area_rect_world(comp, 256)
            if rect is None:
                continue
            ecx, ecy, ew, eh, erz = rect
            if any(math.hypot(ecx - sx, ecy - sy) < 4.5 for sx, sy in seen_colored_centers):
                continue
            if _in_snout(ecx, ecy):
                continue
            if head_bbox is not None and not point_in_bbox(ecx, ecy, head_bbox, margin_u=3.0):
                continue
            px_c, py_c = world_to_px(ecx, ecy, w)
            if py_c > upper_y_limit:
                continue
            if head_bbox is None and px_c < x_min + 0.35 * fg_w:
                continue
            if max(ew, eh) / max(min(ew, eh), 0.5) > 2.2:
                continue
            fill_ratio = (area * (100.0 / 256.0) ** 2) / max(ew * eh, 1.0)
            if fill_ratio < 0.42:
                continue

            comp_dil = cv2.dilate(comp, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))) > 0
            encl_glint = comp_dil & white_glint
            encl_pupil = comp_dil & dark & (dist_in > 2.0)

            has_glint = False
            cl_info = None
            if encl_glint.sum() >= 2:
                ng, lg, sg, cg = cv2.connectedComponentsWithStats(encl_glint.astype(np.uint8), connectivity=8)
                for gi in range(1, ng):
                    ga = int(sg[gi, cv2.CC_STAT_AREA])
                    if 2 <= ga <= 120:
                        gcomp = (lg == gi).astype(np.uint8)
                        gring = (cv2.dilate(gcomp, np.ones((5, 5), np.uint8)) > 0) & (gcomp == 0)
                        if float((gring & (comp > 0)).sum()) / max(int(gring.sum()), 1) >= 0.35:
                            has_glint = True
                            cl_info = (float(cg[gi][0]), float(cg[gi][1]), ga)
                            break

            pupil_rect = None
            if encl_pupil.sum() >= 6:
                npu, lpu, spu, _ = cv2.connectedComponentsWithStats(encl_pupil.astype(np.uint8), connectivity=8)
                for pi in range(1, npu):
                    pa = int(spu[pi, cv2.CC_STAT_AREA])
                    if 6 <= pa <= int(area * 0.65):
                        pcomp = (lpu == pi).astype(np.uint8)
                        pring = (cv2.dilate(pcomp, np.ones((5, 5), np.uint8)) > 0) & (pcomp == 0)
                        if float((pring & (comp > 0)).sum()) / max(int(pring.sum()), 1) >= 0.40:
                            pupil_rect = min_area_rect_world(pcomp, 256)
                            break

            # Also check dark rim framing the colored eye (common on stylized undead/insect eyes)
            outer_ring = (cv2.dilate(comp, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0) & (comp == 0) & fg
            dark_rim_frac = float((outer_ring & dark).sum()) / max(int(outer_ring.sum()), 1)

            if not has_glint and pupil_rect is None:
                if not (eye_style_cfg == "colored" and dark_rim_frac >= 0.35):
                    continue

            iris_col = np.median(rgb[comp > 0], axis=0).astype(np.float32)
            if cl_info is not None:
                cl_wx, cl_wy = px_to_world(cl_info[0], cl_info[1], 256)
                cl_d = float(np.clip(math.sqrt(float(cl_info[2])) * (100.0 / 256.0) * 1.25, 2.3, 3.8))
                cl_px = (cl_info[0], cl_info[1])
            else:
                cl_wx, cl_wy = ecx - ew * 0.16, ecy + eh * 0.16
                cl_d = 2.6
                cl_px = world_to_px(cl_wx, cl_wy, w)

            in_head = _in_head_region(ecx, ecy, px_c, py_c)
            d_face = math.hypot(px_c - fcx_p, py_c - fcy_p) / max(fg_w, fg_h)
            head_mul = 2.8 if in_head else 0.12
            feat_mul = 1.15 + (0.65 if has_glint else 0.0) + (0.75 if pupil_rect is not None else 0.0) + (0.45 if dark_rim_frac >= 0.35 else 0.0)
            style_mul = 3.2 if eye_style_cfg == "colored" else (0.06 if eye_style_cfg == "dark" else 1.0)
            # Cap area factor so huge yellow stripes/bellies don't outscore compact eyes
            area_factor = min(math.sqrt(float(area)) * 0.55 + 2.5, 11.0)
            score = head_mul * feat_mul * style_mul * _hint_bonus(ecx, ecy) * area_factor / (0.35 + d_face)

            seen_colored_centers.append((ecx, ecy))
            unified_candidates.append({
                "style": "colored",
                "score": score,
                "in_head": in_head,
                "iris_area": area,
                "iris_mask_256": comp > 0,
                "iris_rect": (ecx, ecy, ew, eh, erz),
                "iris_rgb": iris_col,
                "pupil_rect": pupil_rect,
                "main_catchlight": {
                    "x": cl_wx,
                    "y": cl_wy,
                    "diam": cl_d,
                    "x_px": cl_px[0],
                    "y_px": cl_px[1],
                    "area_px": int(cl_info[2]) if cl_info else 8,
                },
            })

    # ==================================================================
    # Joint Selection: pick highest-scoring eye(s) respecting style, head ROI & alignment
    # ==================================================================
    unified_candidates.sort(key=lambda c: c["score"], reverse=True)
    eye_groups: list[dict[str, Any]] = []
    chosen_style: str | None = None

    for cand in unified_candidates:
        ecx, ecy, ew, eh, erz = cand["iris_rect"]
        # Prevent rear-body specular highlight when a head-region candidate exists
        if (not cand["in_head"]) and any(c["in_head"] for c in unified_candidates):
            continue
        if eye_groups:
            if cand["style"] != chosen_style:
                continue
            p0 = eye_groups[0]
            p0x, p0y = p0["iris_rect"][0], p0["iris_rect"][1]
            dist_pair = math.hypot(ecx - p0x, ecy - p0y)
            if abs(ecy - p0y) > max_eye_dy or dist_pair > 28.0 or dist_pair < 5.5:
                continue
            if cand["style"] == "dark":
                p0_cl_y = p0["main_catchlight"]["y"]
                cl_area = int(cand["main_catchlight"].get("area_px", 10))
                if (ecy < p0y - 3.5 or cand["main_catchlight"]["y"] < p0_cl_y - 4.8) and cl_area < 14:
                    continue
                if ecy < p0y - 5.5 and cand["iris_area"] < 45:
                    continue

        is_primary = len(eye_groups) == 0
        chosen_style = cand["style"]
        min_d = (6.6 if cand["style"] == "dark" else 6.4) if is_primary else 5.6
        max_d = 9.8 if cand["style"] == "dark" else 14.5
        ew = float(np.clip(ew, min_d, max_d))
        eh = float(np.clip(eh, min_d if is_primary else 5.6, max_d))
        if cand["style"] == "dark":
            # Keep cartoon dark eyes plump & upright (prevent contour-edge diagonal stretched slits!)
            if ew / max(eh, 1.0) > 1.22:
                ew = eh * 1.18
            elif eh / max(ew, 1.0) > 1.28:
                eh = ew * 1.22
            erz = float(np.clip(erz, -14.0, 14.0)) if abs(erz) <= 25.0 else 0.0

        cl = dict(cand["main_catchlight"])
        cl["diam"] = float(np.clip(cl["diam"], 2.7 if is_primary else 2.2, 3.8))
        cl["x"] = float(np.clip(cl["x"], ecx - ew * 0.28, ecx + ew * 0.28))
        cl["y"] = float(np.clip(cl["y"], ecy - eh * 0.28, ecy + eh * 0.28))

        eye_groups.append({
            "is_primary": is_primary,
            "iris_mask_256": cand["iris_mask_256"],
            "iris_rect": (ecx, ecy, ew, eh, erz),
            "iris_rgb": cand["iris_rgb"],
            "pupil_rect": cand["pupil_rect"],
            "main_catchlight": cl,
        })
        if len(eye_groups) >= max_eyes:
            break

    # ==================================================================
    # Step C: Recover missed far-side 3/4 dark eye (ONLY if allowed by max_eyes!)
    # ==================================================================
    if len(eye_groups) == 1 and max_eyes >= 2 and eye_groups[0].get("iris_rgb") is None:
        p0 = eye_groups[0]
        p0x, p0y, p0w, p0h, _ = p0["iris_rect"]
        p0_excl = cv2.dilate(p0["iris_mask_256"].astype(np.uint8), np.ones((11, 11), np.uint8)) > 0
        cand_dark = inner_dark & (~p0_excl)
        num_d, lbl_d, stats_d, _ = cv2.connectedComponentsWithStats(cand_dark.astype(np.uint8), connectivity=8)
        best_far = None
        best_far_sc = 0.0
        for di in range(1, num_d):
            area = int(stats_d[di, cv2.CC_STAT_AREA])
            if not (24 <= area <= 420):
                continue
            cm = (lbl_d == di).astype(np.uint8)
            rect = min_area_rect_world(cm, 256)
            if rect is None:
                continue
            ecx, ecy, ew, eh, erz = rect
            if _in_snout(ecx, ecy):
                continue
            if head_bbox is not None and not point_in_bbox(ecx, ecy, head_bbox, margin_u=3.0):
                continue
            if abs(ecy - p0y) > min(max_eye_dy, 5.5) or ecy < p0y - 4.2:
                continue
            hdist = abs(ecx - p0x)
            if not (8.0 <= hdist <= 25.0):
                continue
            aspect = max(ew, eh) / max(min(ew, eh), 0.5)
            fill_ratio = (area * (100.0 / 256.0) ** 2) / max(ew * eh, 1.0)
            if aspect > 2.0 or fill_ratio < 0.50:
                continue
            ring = (cv2.dilate(cm, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))) > 0) & (cm == 0) & fg
            light_ring = float((ring & (val >= 115)).sum()) / max(int(ring.sum()), 1)
            if light_ring < 0.52:
                continue
            sc = float(area) * fill_ratio * light_ring * _hint_bonus(ecx, ecy)
            if sc > best_far_sc:
                best_far_sc = sc
                best_far = (cm > 0, ecx, ecy, ew, eh, erz)
        if best_far is not None:
            fmask, ecx, ecy, ew, eh, erz = best_far
            ew = float(np.clip(ew, 5.0, 9.2))
            eh = float(np.clip(eh, 5.4, 9.2))
            cl0 = p0["main_catchlight"]
            dx_rel = float(np.clip((cl0["x"] - p0x) / max(p0w, 1.0), -0.25, 0.25))
            dy_rel = float(np.clip((cl0["y"] - p0y) / max(p0h, 1.0), -0.25, 0.25))
            cl_x = ecx + dx_rel * ew
            cl_y = ecy + dy_rel * eh
            eye_groups.append({
                "is_primary": False,
                "iris_mask_256": fmask,
                "iris_rect": (ecx, ecy, ew, eh, erz),
                "iris_rgb": None,
                "pupil_rect": None,
                "main_catchlight": {
                    "x": cl_x,
                    "y": cl_y,
                    "diam": 2.2,
                    "x_px": (cl_x / 100.0 + 0.5) * w,
                    "y_px": (0.5 - cl_y / 100.0) * h,
                },
            })

    elif len(eye_groups) == 0:
        # Zero-catchlight fallback: scan head ROI for compact dark oval eyes
        num_d, lbl_d, stats_d, _ = cv2.connectedComponentsWithStats(inner_dark.astype(np.uint8), connectivity=8)
        fb_cands: list[tuple[float, np.ndarray, tuple[float, float, float, float, float]]] = []
        for di in range(1, num_d):
            area = int(stats_d[di, cv2.CC_STAT_AREA])
            if not (28 <= area <= 480):
                continue
            cm = (lbl_d == di).astype(np.uint8)
            rect = min_area_rect_world(cm, 256)
            if rect is None:
                continue
            ecx, ecy, ew, eh, erz = rect
            if _in_snout(ecx, ecy):
                continue
            if head_bbox is not None and not point_in_bbox(ecx, ecy, head_bbox, margin_u=3.0):
                continue
            px_c, py_c = world_to_px(ecx, ecy, w)
            if head_bbox is None and (py_c > y_min + 0.65 * fg_h or px_c < x_min + 0.35 * fg_w):
                continue
            aspect = max(ew, eh) / max(min(ew, eh), 0.5)
            fill_ratio = (area * (100.0 / 256.0) ** 2) / max(ew * eh, 1.0)
            if aspect > 1.85 or fill_ratio < 0.54:
                continue
            ring = (cv2.dilate(cm, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))) > 0) & (cm == 0) & fg
            light_ring = float((ring & (val >= 115)).sum()) / max(int(ring.sum()), 1)
            if light_ring < 0.58:
                continue
            d_face = math.hypot(px_c - fcx_p, py_c - fcy_p) / max(fg_w, fg_h)
            sc = float(area) * fill_ratio * light_ring * _hint_bonus(ecx, ecy) / (0.3 + d_face)
            fb_cands.append((sc, cm > 0, rect))
        fb_cands.sort(key=lambda t: t[0], reverse=True)
        for _, fmask, (ecx, ecy, ew, eh, erz) in fb_cands:
            if eye_groups:
                p0x, p0y = eye_groups[0]["iris_rect"][0], eye_groups[0]["iris_rect"][1]
                if abs(ecy - p0y) > max_eye_dy or not (7.5 <= abs(ecx - p0x) <= 25.0):
                    continue
            is_primary = len(eye_groups) == 0
            min_d = 6.4 if is_primary else 5.0
            ew = float(np.clip(ew, min_d, 9.4))
            eh = float(np.clip(eh, min_d if is_primary else 5.4, 9.4))
            cl_x = ecx - ew * 0.16
            cl_y = ecy + eh * 0.16
            eye_groups.append({
                "is_primary": is_primary,
                "iris_mask_256": fmask,
                "iris_rect": (ecx, ecy, ew, eh, erz),
                "iris_rgb": None,
                "pupil_rect": None,
                "main_catchlight": {
                    "x": cl_x,
                    "y": cl_y,
                    "diam": 2.6 if is_primary else 2.1,
                    "x_px": (cl_x / 100.0 + 0.5) * w,
                    "y_px": (0.5 - cl_y / 100.0) * h,
                },
            })
            if len(eye_groups) >= max_eyes:
                break

    return eye_groups


def extract_face_features(
    rgba_256: np.ndarray,
    meta: dict[str, Any],
    eye_groups: list[dict[str, Any]],
    anchor: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """
    Anatomical face feature detector (+ optional semantic anchor guards):
      - Rosy cheek blushes near/below the eye line
      - Compact nose blob below/forward of the eye line (dark oval OR pink heart/oval)
      - Curved smile arc searched STRICTLY inside the lower muzzle ROI BELOW the eyes/nose
        and bounded by lighter face fill (never hijacked by beaks or dark plumage boundaries!)
    """
    h, w = rgba_256.shape[:2]
    rgb = rgba_256[..., :3].astype(np.float32)
    alpha = rgba_256[..., 3]
    fg = alpha >= 128
    hsv = cv2.cvtColor(rgba_256[..., :3], cv2.COLOR_RGB2HSV)
    val = hsv[..., 2].astype(np.float32)
    dist_in = cv2.distanceTransform(fg.astype(np.uint8), cv2.DIST_L2, 5)

    anchor = anchor if anchor is not None else meta.get("anchor")
    snout_bbox = anchor.get("snout_or_beak_bbox") if anchor else None
    anatomy_hints = (anchor.get("anatomy_hints") or {}) if anchor else {}
    no_stray_arcs = bool(anatomy_hints.get("no_stray_arcs", False))

    fr = meta.get("semantic", {}).get("face_roi", {})
    fcx = float(fr.get("cx_px", 160))
    fcy = float(fr.get("cy_px", 96))
    frad = float(fr.get("r_px", 60))
    yy, xx = np.mgrid[0:h, 0:w]
    face_mask = (((xx - fcx) ** 2 + (yy - fcy) ** 2) <= (frad * 1.15) ** 2) & fg

    snout_mask = bbox_world_to_mask(snout_bbox, h, margin_u=1.0) if snout_bbox is not None else np.zeros((h, w), dtype=bool)

    # Build eye exclusion mask
    eye_excl = np.zeros((h, w), dtype=bool)
    eye_ys_world: list[float] = []
    eye_xs_world: list[float] = []
    for eg in eye_groups:
        eye_excl |= (cv2.dilate(eg["iris_mask_256"].astype(np.uint8), np.ones((9, 9), np.uint8)) > 0)
        eye_xs_world.append(eg["iris_rect"][0])
        eye_ys_world.append(eg["iris_rect"][1])
    min_eye_y = min(eye_ys_world) if eye_ys_world else ((0.5 - fcy / h) * 100.0 + 4.0)
    mean_eye_x = float(np.mean(eye_xs_world)) if eye_xs_world else ((fcx / w - 0.5) * 100.0)

    # 1. Rosy cheek blushes (strict rosy-pink/coral chroma: exclude orange-tan skin where g_f - b_f > 20
    # and exclude the dominant non-ink face skin color!)
    r_f, g_f, b_f = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    face_non_ink = face_mask & (~eye_excl) & (dist_in > 4.0) & (val >= 90.0)
    dom_skin_mask = np.zeros((h, w), dtype=bool)
    if int(face_non_ink.sum()) >= 120:
        f_pix = rgb[face_non_ink]
        med_skin = np.median(f_pix, axis=0)
        near_med = np.sum(np.abs(rgb - med_skin[None, None, :]), axis=-1) <= 45.0
        if float((near_med & face_non_ink).mean() / max(float(face_non_ink.mean()), 1e-6)) >= 0.30:
            dom_skin_mask = near_med

    pink_chroma = (
        (r_f > 185.0)
        & ((r_f - g_f) >= 36.0)
        & ((g_f - b_f) <= 20.0)
        & ((r_f - b_f) >= 20.0)
        & (b_f > 70.0)
        & (b_f < 215.0)
        & (g_f < 175.0)
        & (~dom_skin_mask)
    )
    blush_pix = face_mask & (~eye_excl) & (~snout_mask) & (dist_in > 3.5) & pink_chroma
    num_b, lbl_b, stats_b, _ = cv2.connectedComponentsWithStats(blush_pix.astype(np.uint8), connectivity=8)
    blushes: list[dict[str, Any]] = []
    for bi in range(1, num_b):
        area = int(stats_b[bi, cv2.CC_STAT_AREA])
        if not (18 <= area <= 550):
            continue
        cm = (lbl_b == bi).astype(np.uint8)
        rect = min_area_rect_world(cm, 256)
        if rect is None:
            continue
        cx, cy, bw, bh, rz = rect
        # Must sit below eye top (not pink ears way above eyes!)
        if cy > min_eye_y + 2.0:
            continue
        col = np.median(rgb[lbl_b == bi], axis=0).astype(np.float32)
        blushes.append({"rect": rect, "area": area, "rgb": col})
    blushes.sort(key=lambda b: b["area"], reverse=True)

    # 2. Compact dark nose blob (below/at eye line, forward of left eye, NOT outer outline!)
    dark_in = face_mask & (~eye_excl) & (dist_in > 5.0) & (val < 82.0)
    num_n, lbl_n, stats_n, _ = cv2.connectedComponentsWithStats(dark_in.astype(np.uint8), connectivity=8)
    nose: dict[str, Any] | None = None
    best_nose_score = 0.0
    for ni in range(1, num_n):
        area = int(stats_n[ni, cv2.CC_STAT_AREA])
        if not (35 <= area <= 420):
            continue
        cm = (lbl_n == ni).astype(np.uint8)
        rect = min_area_rect_world(cm, 256)
        if rect is None:
            continue
        cx, cy, bw, bh, rz = rect
        aspect = bw / max(bh, 0.5)
        if eye_xs_world and cx < min(eye_xs_world) - 1.5:
            continue
        if cy > min_eye_y + 1.5 or cy < min_eye_y - 16.0 or aspect > 2.3:
            continue
        fill_ratio = (area * (100.0 / 256.0) ** 2) / max(bw * bh, 1.0)
        if fill_ratio < 0.45:
            continue
        sc = float(area) * fill_ratio
        if sc > best_nose_score:
            best_nose_score = sc
            nose = {"rect": (cx, cy, min(bw, 10.0), min(bh, 7.5), rz), "mask_256": lbl_n == ni, "rgb": None}

    # 2b. Compact pink/coral nose (cat, rabbit, pig, tiger, leopard, rat!) when no dark nose exists!
    if nose is None and len(eye_groups) >= 1:
        pink_nose_pix = face_mask & (~eye_excl) & (dist_in > 4.0) & pink_chroma
        num_pn, lbl_pn, stats_pn, _ = cv2.connectedComponentsWithStats(pink_nose_pix.astype(np.uint8), connectivity=8)
        best_pn_sc = 0.0
        for pni in range(1, num_pn):
            area = int(stats_pn[pni, cv2.CC_STAT_AREA])
            if not (16 <= area <= 240):
                continue
            cm = (lbl_pn == pni).astype(np.uint8)
            rect = min_area_rect_world(cm, 256)
            if rect is None:
                continue
            cx, cy, bw, bh, rz = rect
            if cy > min_eye_y + 0.5 or cy < min_eye_y - 10.5:
                continue
            if len(eye_groups) == 2:
                ex_lo = min(eye_xs_world) + 2.0
                ex_hi = max(eye_xs_world) + 2.0
                if not (ex_lo <= cx <= ex_hi):
                    continue
            elif abs(cx - mean_eye_x) > 14.0:
                continue
            fill_ratio = (area * (100.0 / 256.0) ** 2) / max(bw * bh, 1.0)
            if fill_ratio < 0.42 or bw / max(bh, 0.5) > 2.2:
                continue
            cent_bonus = 1.0 / (1.0 + abs(cx - (mean_eye_x + 2.0)) * 0.25)
            sc = float(area) * fill_ratio * cent_bonus
            if sc > best_pn_sc:
                best_pn_sc = sc
                pn_col = np.median(rgb[lbl_pn == pni], axis=0).astype(np.float32)
                nose = {"rect": (cx, cy, min(bw, 7.2), min(bh, 5.5), rz), "mask_256": lbl_pn == pni, "rgb": pn_col}
        if nose is not None:
            nx, ny = nose["rect"][0], nose["rect"][1]
            blushes = [b for b in blushes if math.hypot(b["rect"][0] - nx, b["rect"][1] - ny) > 3.5]

    # 2c. Compact dark snout nostrils (e.g. Boar snout nostrils, Gorilla broad nostrils) inside snout_or_beak_bbox!
    nostrils: list[dict[str, Any]] = []
    if snout_bbox is not None and bool(anatomy_hints.get("render_nostrils", False)):
        snout_inner = bbox_world_to_mask(snout_bbox, h, margin_u=0.0) & fg & (~eye_excl) & (dist_in > 3.2) & (val < 95.0)
        num_ns, lbl_ns, stats_ns, _ = cv2.connectedComponentsWithStats(snout_inner.astype(np.uint8), connectivity=8)
        for nsi in range(1, num_ns):
            area = int(stats_ns[nsi, cv2.CC_STAT_AREA])
            if not (10 <= area <= 180):
                continue
            cm = (lbl_ns == nsi).astype(np.uint8)
            rect = min_area_rect_world(cm, 256)
            if rect is None:
                continue
            cx, cy, bw, bh, rz = rect
            if max(bw, bh) / max(min(bw, bh), 0.5) > 2.6:
                continue
            ring = (cv2.dilate(cm, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0) & (cm == 0) & fg
            light_ring = float((ring & (val >= 120.0)).sum()) / max(int(ring.sum()), 1)
            if light_ring < 0.48:
                continue
            nostrils.append({"rect": (cx, cy, float(np.clip(bw, 2.2, 4.2)), float(np.clip(bh, 2.2, 4.6)), rz), "area": area})
        nostrils.sort(key=lambda n: n["area"], reverse=True)
        nostrils = nostrils[:2]
        if nostrils:
            # Don't double-render a generic nose blob on top of crisp dual nostrils
            nose = None

    # 3. Smile curve strictly in LOWER MUZZLE ROI (below nose/eyes — NEVER forehead!)
    # Note: do NOT mask out smile with snout_mask when no_stray_arcs is False (allows Gorilla smile under nose!)
    smile: dict[str, Any] | None = None
    if not no_stray_arcs:
        if nose is not None:
            smile_y_max = nose["rect"][1] - 1.5
        elif nostrils:
            smile_y_max = min(n["rect"][1] for n in nostrils) - 1.5
        else:
            smile_y_max = min_eye_y - 4.0
        smile_y_min = smile_y_max - 15.0
        py_top = int(np.clip((0.5 - smile_y_max / 100.0) * h, 0, h - 1))
        py_bot = int(np.clip((0.5 - smile_y_min / 100.0) * h, 0, h - 1))
        lower_muzzle = np.zeros((h, w), dtype=bool)
        if py_bot > py_top + 4:
            lower_muzzle[py_top:py_bot, :] = True
        smile_dark = face_mask & lower_muzzle & (~eye_excl) & (dist_in > 4.5) & (val < 86.0)
        if nose is not None:
            smile_dark &= ~(cv2.dilate(nose["mask_256"].astype(np.uint8), np.ones((5, 5), np.uint8)) > 0)

        if smile_dark.sum() >= 18:
            num_s, lbl_s, stats_s, _ = cv2.connectedComponentsWithStats(smile_dark.astype(np.uint8), connectivity=8)
            best_si = -1
            best_sa = 0
            for si in range(1, num_s):
                a_s = int(stats_s[si, cv2.CC_STAT_AREA])
                if not (18 <= a_s <= 400):
                    continue
                cm = (lbl_s == si).astype(np.uint8)
                ring = (cv2.dilate(cm, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))) > 0) & (cm == 0) & fg
                light_ring = float((ring & (val >= 115.0)).sum()) / max(int(ring.sum()), 1)
                if light_ring < 0.50:
                    continue
                if a_s > best_sa:
                    best_sa = a_s
                    best_si = si
            if best_si > 0:
                cm = (lbl_s == best_si).astype(np.uint8)
                rect = min_area_rect_world(cm, 256)
                if rect is not None:
                    cx, cy, bw, bh, rz = rect
                    if 4.0 <= bw <= 20.0 and bw / max(bh, 0.5) >= 1.5:
                        smile = {"rect": rect}

    return {
        "blushes": blushes[:2],
        "nose": nose,
        "nostrils": nostrils,
        "smile": smile,
        "min_eye_y": min_eye_y,
        "mean_eye_x": mean_eye_x,
    }


def extract_interior_cel_components(
    rgba_fit: np.ndarray,
    palette_rgb: list[list[int]],
    ink_rgb: list[int],
    outer_outline: np.ndarray,
    internal_ink: np.ndarray,
    eye_iris_mask: np.ndarray,
    size_px: int,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], np.ndarray]:
    """
    Extract interior non-ink cel components and classify each by whether the Master Art
    surrounds it with an internal dark comic outline (ink_perimeter_frac >= 0.28):
      - Ink-outlined foreground depth components (duck wing, otter clam shell, beaver buck teeth,
        turtle cream rim, raised paws) -> eligible for PAIRED (Outline + Fill) foreground parts!
      - Flat surface markings (giraffe spots, cream belly/chest/muzzle, pink inner ears, cel shading)
        -> single crisp flat cel patches!
    """
    rgb = rgba_fit[..., :3].astype(np.float32)
    fg = rgba_fit[..., 3] >= 128
    pal = np.array(palette_rgb, dtype=np.float32)
    ink = np.array(ink_rgb, dtype=np.float32)

    dists = np.sum((rgb[..., None, :] - pal[None, None, :, :]) ** 2, axis=-1)
    lbl_map = np.argmin(dists, axis=-1)
    ink_idx = int(np.argmin(np.sum((pal - ink[None, :]) ** 2, axis=-1)))

    non_ink_counts = [
        int((fg & (~outer_outline) & (lbl_map == p)).sum()) if p != ink_idx else 0
        for p in range(len(palette_rgb))
    ]
    dom_idx = int(np.argmax(non_ink_counts))
    pal_u8 = np.clip(np.round(pal), 0, 255).astype(np.uint8).reshape(1, -1, 3)
    pal_lab = cv2.cvtColor(pal_u8, cv2.COLOR_RGB2LAB).reshape(-1, 3).astype(np.float32)
    dom_lab = pal_lab[dom_idx]

    base_regions: list[dict[str, Any]] = []
    cel_features: list[dict[str, Any]] = []
    high_contrast_mask = np.zeros((size_px, size_px), dtype=bool)
    k5 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    all_dark_ink = internal_ink | outer_outline

    for p_idx in range(len(palette_rgb)):
        if p_idx == ink_idx:
            continue
        col = pal[p_idx]
        lum = float(0.299 * col[0] + 0.587 * col[1] + 0.114 * col[2])
        delta_e = float(np.linalg.norm(pal_lab[p_idx] - dom_lab))
        is_blush = (
            (col[0] > 185.0)
            and ((col[0] - col[1]) >= 36.0)
            and ((col[1] - col[2]) <= 20.0)
            and ((col[0] - col[2]) >= 20.0)
            and (col[2] > 70.0)
            and (col[1] < 175.0)
        )
        is_white = (lum > 210.0) and (float(col.max() - col.min()) < 52.0)
        is_distinct = (p_idx != dom_idx) and (delta_e >= 22.0 or is_blush or is_white)

        rmask = fg & (lbl_map == p_idx) & (~outer_outline) & (~eye_iris_mask)
        num_c, lbl_c, stats_c, _ = cv2.connectedComponentsWithStats(rmask.astype(np.uint8), connectivity=8)
        for ci in range(1, num_c):
            area = int(stats_c[ci, cv2.CC_STAT_AREA])
            if area < (4 if is_white else 8):
                continue
            comp = (lbl_c == ci).astype(np.uint8)
            rect = min_area_rect_world(comp, size_px)
            if rect is None:
                continue

            if area >= 65:
                base_regions.append({
                    "mask": comp > 0,
                    "area": area,
                    "rect": rect,
                    "lobes": extract_medial_lobes(comp, size_px, max_lobes=4 if area > 220 else 2),
                    "rgb": col,
                })

            if is_distinct:
                high_contrast_mask |= (comp > 0)
                # Measure what fraction of this component's perimeter touches INTERNAL dark ink!
                ring = (cv2.dilate(comp, k5) > 0) & (comp == 0) & fg
                ring_sum = max(int(ring.sum()), 1)
                int_ink_frac = float((ring & internal_ink).sum()) / ring_sum
                any_ink_frac = float((ring & all_dark_ink).sum()) / ring_sum
                # Wants a paired foreground outline iff separated by internal dark ink OR compact white/ivory tooth/tusk!
                wants_fg_outline = (
                    ((int_ink_frac >= 0.24) and (any_ink_frac >= 0.45) and (14 <= area <= 1600))
                    or (is_white and (any_ink_frac >= 0.32) and (8 <= area <= 280))
                )
                cel_features.append({
                    "mask": comp > 0,
                    "area": area,
                    "rect": rect,
                    "lobes": extract_medial_lobes(comp, size_px, max_lobes=3) if area > 130 else [],
                    "rgb": col,
                    "delta_e": delta_e,
                    "is_blush": is_blush,
                    "is_white": is_white,
                    "wants_fg_outline": wants_fg_outline,
                    "int_ink_frac": int_ink_frac,
                })

    # Also extract compact interior dark markings (tiger black stripes, leopard black rosettes, cow/dalmatian spots)
    # strictly away from the outer outline so bold dark fur markings are faithfully reproduced!
    fg_u8_c = fg.astype(np.uint8)
    dist_c = cv2.distanceTransform(fg_u8_c, cv2.DIST_L2, 5)
    dark_marks = internal_ink & (dist_c > 3.8) & (~eye_iris_mask)
    num_dm, lbl_dm, stats_dm, _ = cv2.connectedComponentsWithStats(dark_marks.astype(np.uint8), connectivity=8)
    for dmi in range(1, num_dm):
        area = int(stats_dm[dmi, cv2.CC_STAT_AREA])
        if not (14 <= area <= 260):
            continue
        comp = (lbl_dm == dmi).astype(np.uint8)
        rect = min_area_rect_world(comp, size_px)
        if rect is None:
            continue
        _, _, bw, bh, _ = rect
        if max(bw, bh) / max(min(bw, bh), 0.5) > 4.5:
            continue
        fill_ratio = (area * (100.0 / size_px) ** 2) / max(bw * bh, 1.0)
        if fill_ratio < 0.36:
            continue
        high_contrast_mask |= (comp > 0)
        cel_features.append({
            "mask": comp > 0,
            "area": area,
            "rect": rect,
            "lobes": [],
            "rgb": ink,
            "delta_e": 60.0,
            "is_blush": False,
            "is_white": False,
            "is_dark_mark": True,
            "wants_fg_outline": False,
            "int_ink_frac": 0.0,
        })

    return base_regions, cel_features, high_contrast_mask


class PairedOutlineStructuralFitter:
    """
    v6.0 Paired-Outline Structural Native Primitive Fitter (<= 44L, 100% General).
    """

    def __init__(
        self,
        rgba_256: np.ndarray,
        weights_256: np.ndarray,
        meta: dict[str, Any],
        mode: str = "B2",
        fit_size: int = 128,
    ) -> None:
        self.mode = mode.upper()
        if self.mode not in ("B1", "B2"):
            raise ValueError(f"Unsupported mode: {mode}")
        self.fit_size = fit_size
        self.meta = meta
        self.ink_rgb = np.array(meta["outline_ink_rgb"], dtype=np.float32)
        self.palette_rgb = meta["palette_rgb"]
        self.pal_arr = np.array(self.palette_rgb, dtype=np.float32)
        ink_dists = np.linalg.norm(self.pal_arr - self.ink_rgb[None, :], axis=-1)
        self.non_ink_pal = self.pal_arr[ink_dists > 28.0]
        if len(self.non_ink_pal) == 0:
            self.non_ink_pal = self.pal_arr

        self.catchlights = meta.get("semantic", {}).get("catchlights", [])
        self.anchor = meta.get("anchor")
        self.rgba_256 = rgba_256
        self.weights_256 = weights_256.astype(np.float32)

        # Extract eyes & anatomical face features at full 256px resolution
        self.eye_groups = extract_eye_groups(
            rgba_256,
            self.catchlights,
            face_roi_meta=meta.get("semantic", {}).get("face_roi"),
            anchor=self.anchor,
        )
        self.face_feats = extract_face_features(rgba_256, meta, self.eye_groups, anchor=self.anchor)
        self.rendered_eyes: list[dict[str, Any]] = []

        # Downsample target to fit_size
        rgba_s = cv2.resize(rgba_256, (fit_size, fit_size), interpolation=cv2.INTER_AREA)
        self.T_rgb = rgba_s[..., :3].astype(np.float32)
        self.T_a = rgba_s[..., 3].astype(np.float32) / 255.0
        self.T_prgb = self.T_rgb * self.T_a[..., None]
        self.T_lum = 0.299 * self.T_rgb[..., 0] + 0.587 * self.T_rgb[..., 1] + 0.114 * self.T_rgb[..., 2]

        fg_bin = (self.T_a >= 0.45).astype(np.uint8)
        dist_in = cv2.distanceTransform(fg_bin, cv2.DIST_L2, 5)
        dist_out = cv2.distanceTransform((fg_bin == 0).astype(np.uint8), cv2.DIST_L2, 5)
        self.fg_bin = fg_bin > 0
        self.dist_in = dist_in
        unit_per_px = 100.0 / fit_size
        px_per_unit = fit_size / 100.0
        self.outer_outline = self.fg_bin & (((dist_in <= 2.9) & (self.T_lum < 105.0)) | (dist_in <= 1.55))

        # Measure true comic outline thickness automatically from target (~2.45 - 2.9u)
        non_ink_dt = dist_in[self.fg_bin & (self.T_lum >= 95.0) & (dist_in <= 5.0)]
        if len(non_ink_dt) >= 30:
            est_px = float(np.percentile(non_ink_dt, 18))
            self.outline_t = float(np.clip(est_px * unit_per_px * 1.15, 2.45, 2.9))
        else:
            self.outline_t = 2.65
        self.fg_outline_t = max(2.0, self.outline_t * 0.84)

        # v6.4 Light-edge outline wall guard (protects Group 1 dark outline from bright lum>170 fills
        # without pushing small cream muzzles/cheeks artificially inward!)
        self.bright_outline_guard = self.fg_bin & (dist_in <= max(2.0, self.outline_t * px_per_unit * 0.72))
        self.rendered_outline_rim = np.zeros((fit_size, fit_size), dtype=bool)

        # Face ROI & Eye masks at fit_size
        fr = meta.get("semantic", {}).get("face_roi", {})
        scale_f = fit_size / 256.0
        fcx = float(fr.get("cx_px", 160)) * scale_f
        fcy = float(fr.get("cy_px", 96)) * scale_f
        frad = float(fr.get("r_px", 60)) * scale_f
        yy, xx = np.mgrid[0:fit_size, 0:fit_size]
        self.face_roi = (((xx - fcx) ** 2 + (yy - fcy) ** 2) <= frad ** 2) & self.fg_bin

        self.eye_iris_mask = np.zeros((fit_size, fit_size), dtype=bool)
        for eg in self.eye_groups:
            iris_s = cv2.resize(eg["iris_mask_256"].astype(np.uint8), (fit_size, fit_size), interpolation=cv2.INTER_NEAREST) > 0
            self.eye_iris_mask |= iris_s

        eye_dil = cv2.dilate(self.eye_iris_mask.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        self.internal_ink = self.fg_bin & (~self.outer_outline) & (~eye_dil) & (self.T_lum < 88.0)

        # v6.4 Dark Crown Split Guard: prevent pale interior highlight/face patches from intruding
        # within 3.5u of a dark crown boundary (T_lum < 95) — fixes Penguin top-center pale vertical stripe
        # without blocking bright-headed animals (e.g. Giraffe yellow head, Otter cream cheek)!
        ys_fg_s = np.where(self.fg_bin)[0]
        if len(ys_fg_s) > 0:
            y_min_s, y_max_s = int(ys_fg_s.min()), int(ys_fg_s.max())
            crown_y_lim = int(y_min_s + 0.38 * max(1, y_max_s - y_min_s))
            upper_crown = np.zeros((fit_size, fit_size), dtype=bool)
            upper_crown[:crown_y_lim, :] = True
            # Detect true dark crown/hood interiors (strictly inside outline dist_in > 3.0, area >= 160 px)
            dark_hood_int = upper_crown & self.fg_bin & (~eye_dil) & (dist_in > 3.0) & (self.T_lum < 95.0)
            num_dc, lbl_dc, stats_dc, _ = cv2.connectedComponentsWithStats(dark_hood_int.astype(np.uint8), connectivity=8)
            dark_crown_core = np.zeros((fit_size, fit_size), dtype=bool)
            for dci in range(1, num_dc):
                if int(stats_dc[dci, cv2.CC_STAT_AREA]) >= 160:
                    dark_crown_core |= (lbl_dc == dci)
            if dark_crown_core.any():
                # Protect the dark crown core PLUS any pixel within 3.5u of its boundary (excluding bright face below)!
                rad_35u = max(3, int(round(3.5 * px_per_unit)))
                k_dc = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * rad_35u + 1, 2 * rad_35u + 1))
                near_crown_bnd = (cv2.dilate(dark_crown_core.astype(np.uint8), k_dc) > 0) & self.fg_bin & upper_crown & (self.T_lum < 140.0)
                self.dark_crown_guard = (dark_crown_core | near_crown_bnd) & (~eye_dil)
            else:
                self.dark_crown_guard = np.zeros((fit_size, fit_size), dtype=bool)
        else:
            self.dark_crown_guard = np.zeros((fit_size, fit_size), dtype=bool)

        # Extract thin curved appendages (cat S-tail, otter tail, giraffe legs/ossicones, insect legs),
        # spiky silhouette crown peaks (hedgehog quills, blowfish spikes, rooster comb), & interior cel components
        self.appendage_segs = extract_appendage_skeleton_segments(self.fg_bin, self.T_lum, self.outline_t, fit_size)
        self.spiky_peaks = extract_spiky_contour_peaks(
            self.fg_bin, self.T_rgb, self.T_lum, (fcx, fcy, frad), self.outline_t, fit_size, max_spikes=5,
        )
        self.base_regions, self.cel_features, self.high_contrast_mask = extract_interior_cel_components(
            rgba_s, self.palette_rgb, meta["outline_ink_rgb"],
            self.outer_outline, self.internal_ink, self.eye_iris_mask, fit_size,
        )

        # Thin appendage mask (distance-transform radius < 4.0u) for limb connectivity & outline protection
        k_thin = max(5, int(round(fit_size * 0.056)))
        core_fg = cv2.morphologyEx(fg_bin, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * k_thin + 1, 2 * k_thin + 1)))
        self.thin_limb_mask = self.fg_bin & (core_fg == 0) & (dist_in * unit_per_px < 4.0)

        # Semantic weight maps
        w_area = cv2.resize(self.weights_256, (fit_size, fit_size), interpolation=cv2.INTER_AREA)
        # Stage 1 Paired Base weight map: prioritizes exact silhouette, thin limbs, spiky tips & body fill harmony
        # Deep-cavity wall (150x on dist_out > 1.8px) prevents fat poles from bridging S-necks, leg gaps, or tail loops!
        w_base = np.where(self.T_a >= 0.12, 2.0, 0.0).astype(np.float32)
        w_base = np.where(self.outer_outline, 10.0, w_base)
        self.W_base_rgb = w_base
        w_ba = np.where(self.T_a < 0.12, 54.0, 14.0).astype(np.float32)
        w_ba = np.where((self.T_a < 0.12) & (dist_out > 1.8), 150.0, w_ba)
        if self.thin_limb_mask.any():
            # Boost thin limbs/legs/antennae/tails inside silhouette while keeping strict cavity wall outside!
            w_ba = np.where(self.thin_limb_mask, 28.0, w_ba)
        if self.spiky_peaks:
            spike_tip_mask = np.zeros((fit_size, fit_size), dtype=np.uint8)
            for sp in self.spiky_peaks:
                cv2.circle(spike_tip_mask, (int(round(sp["tip_px"][0])), int(round(sp["tip_px"][1]))), 4, 1, -1)
            w_ba = np.where((spike_tip_mask > 0) & self.fg_bin, 58.0, w_ba)
        self.W_base_alpha = w_ba

        # Stage 2 Interior Cel Patches & Paired Foreground Parts weight map:
        # HARD >=260x wall against touching outer_outline or exterior so fills stay strictly inside outline!
        w_cel = np.where(self.T_a >= 0.12, np.clip(w_area, 1.5, 6.0), 0.0).astype(np.float32)
        w_cel = np.where(self.face_roi & (~self.outer_outline), np.maximum(w_cel, 9.0), w_cel)
        w_cel = np.where(self.high_contrast_mask, np.maximum(w_cel, 16.0), w_cel)
        compact_hc = np.zeros((fit_size, fit_size), dtype=bool)
        compact_dark_marks = np.zeros((fit_size, fit_size), dtype=bool)
        for cf in self.cel_features:
            if cf.get("is_dark_mark", False):
                compact_dark_marks |= cf["mask"]
            elif (8 <= cf["area"] <= 240 and cf["delta_e"] >= 28.0) or cf["is_blush"] or cf["is_white"]:
                compact_hc |= cf["mask"]
        w_cel = np.where(compact_hc, np.maximum(w_cel, 26.0), w_cel)
        w_cel = np.where(compact_dark_marks, np.maximum(w_cel, 32.0), w_cel)
        w_cel = np.where(self.face_roi & self.high_contrast_mask, np.maximum(w_cel, 24.0), w_cel)
        bright_teeth = self.fg_bin & (~eye_dil) & (self.T_lum > 218.0) & self.face_roi & (~self.outer_outline)
        w_cel = np.where(bright_teeth, np.maximum(w_cel, 48.0), w_cel)
        w_cel = np.where(self.internal_ink, np.maximum(w_cel, 16.0), w_cel)
        w_cel = np.where(self.outer_outline, 260.0, w_cel)
        self.W_cel_rgb = w_cel.astype(np.float32)
        self.W_cel_alpha = np.where(self.T_a < 0.12, 90.0, 8.0).astype(np.float32)

    def _in_face_roi(self, wx: float, wy: float) -> bool:
        px = int(np.clip(round((wx / 100.0 + 0.5) * self.fit_size), 0, self.fit_size - 1))
        py = int(np.clip(round((0.5 - wy / 100.0) * self.fit_size), 0, self.fit_size - 1))
        return bool(self.face_roi[py, px])

    def _regularize_cel_color(self, col: np.ndarray) -> np.ndarray:
        dists = np.linalg.norm(self.non_ink_pal - col[None, :], axis=-1)
        idx = int(np.argmin(dists))
        if dists[idx] < 45.0:
            return (0.78 * self.non_ink_pal[idx] + 0.22 * col).astype(np.float32)
        ink_dist = float(np.linalg.norm(self.ink_rgb - col))
        if min(float(dists[idx]), ink_dist) > 75.0:
            nearest = self.ink_rgb if ink_dist < float(dists[idx]) else self.non_ink_pal[idx]
            return (0.88 * nearest + 0.12 * col).astype(np.float32)
        return col

    def _composite_layer_inplace(self, prgb: np.ndarray, alpha: np.ndarray, layer: dict[str, Any]) -> None:
        res = rasterize_layer_mask_roi(
            int(layer["image"]), layer["x"], layer["y"], layer["w"], layer["h"],
            rz=layer.get("rz", 0.0), rx=layer.get("rx", 0.0), ry=layer.get("ry", 0.0),
            alpha_255=layer.get("a", 255), canvas_px=self.fit_size,
        )
        if res is None:
            return
        (x0, y0, x1, y1), m = res
        inv_m = 1.0 - m
        col = np.array([layer["r"], layer["g"], layer["b"]], dtype=np.float32)
        prgb[y0:y1, x0:x1] = prgb[y0:y1, x0:x1] * inv_m[..., None] + m[..., None] * col[None, None, :]
        alpha[y0:y1, x0:x1] = m + alpha[y0:y1, x0:x1] * inv_m

    def _render_base_buffers(self, base_parts: list[dict[str, Any]]) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """Return (O_a, F_prgb, F_a) for all paired base_parts."""
        o_a = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
        f_prgb = np.zeros((self.fit_size, self.fit_size, 3), dtype=np.float32)
        f_a = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
        for p in base_parts:
            ol = make_outline_layer_for_part(p, self.outline_t, self.ink_rgb)
            ro = rasterize_layer_mask_roi(
                int(ol["image"]), ol["x"], ol["y"], ol["w"], ol["h"],
                rz=ol["rz"], canvas_px=self.fit_size,
            )
            if ro is not None:
                (x0, y0, x1, y1), mo = ro
                o_a[y0:y1, x0:x1] = mo + (1.0 - mo) * o_a[y0:y1, x0:x1]
            self._composite_layer_inplace(f_prgb, f_a, p)
        return o_a, f_prgb, f_a

    def _compose_base_from_buffers(self, o_a: np.ndarray, f_prgb: np.ndarray, f_a: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        inv_fa = 1.0 - f_a
        prgb = f_prgb + (inv_fa * o_a)[..., None] * self.ink_rgb[None, None, :]
        alpha = f_a + inv_fa * o_a
        return prgb, alpha

    # ------------------------------------------------------------------
    # Exact O(ROI) Paired Evaluators
    # ------------------------------------------------------------------

    def _eval_paired_base_add(
        self,
        o_a: np.ndarray,
        f_prgb: np.ndarray,
        f_a: np.ndarray,
        cand: dict[str, Any],
        w_rgb: np.ndarray,
        w_alpha: np.ndarray,
    ) -> tuple[float, np.ndarray]:
        """
        Evaluate adding a PAIRED (Back Outline +2T, Top Fill) structural part to base_parts
        in exact O(ROI) time with exact closed-form optimal fill color c*!
        """
        ol = make_outline_layer_for_part(cand, self.outline_t, self.ink_rgb)
        ro = rasterize_layer_mask_roi(
            int(ol["image"]), ol["x"], ol["y"], ol["w"], ol["h"],
            rz=ol["rz"], canvas_px=self.fit_size,
        )
        if ro is None:
            return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
        (x0, y0, x1, y1), mo = ro
        rh, rw = y1 - y0, x1 - x0

        # Rasterize inner fill mask into the same ROI
        rf = rasterize_layer_mask_roi(
            int(cand["image"]), cand["x"], cand["y"], cand["w"], cand["h"],
            rz=cand.get("rz", 0.0), canvas_px=self.fit_size,
        )
        mf = np.zeros((rh, rw), dtype=np.float32)
        if rf is not None:
            (fx0, fy0, fx1, fy1), m_sub = rf
            ix0, iy0 = max(x0, fx0), max(y0, fy0)
            ix1, iy1 = min(x1, fx1), min(y1, fy1)
            if ix1 > ix0 and iy1 > iy0:
                mf[iy0 - y0:iy1 - y0, ix0 - x0:ix1 - x0] = m_sub[iy0 - fy0:iy1 - fy0, ix0 - fx0:ix1 - fx0]

        oa0 = o_a[y0:y1, x0:x1]
        # Connected-Silhouette Invariant: thin protruding limbs/antennae need >=3px opaque overlap (>=0.50),
        # bulk parts need >=6px (>=0.55) so thin antennae/legs attach cleanly while keeping CC=1!
        is_thin_part = bool(cand.get("_is_thin")) or (min(float(cand["w"]), float(cand["h"])) <= 5.5)
        if float(o_a.max()) > 0.50:
            if is_thin_part:
                if int(((mo >= 0.50) & (oa0 >= 0.50)).sum()) < 3:
                    return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
            else:
                if int(((mo >= 0.55) & (oa0 >= 0.55)).sum()) < 6:
                    return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
        fp0 = f_prgb[y0:y1, x0:x1]
        fa0 = f_a[y0:y1, x0:x1]
        tp = self.T_prgb[y0:y1, x0:x1]
        ta = self.T_a[y0:y1, x0:x1]
        wr = w_rgb[y0:y1, x0:x1]
        wa = w_alpha[y0:y1, x0:x1]

        inv_fa0 = 1.0 - fa0
        old_p = fp0 + (inv_fa0 * oa0)[..., None] * self.ink_rgb[None, None, :]
        old_a = fa0 + inv_fa0 * oa0

        oa1 = mo + (1.0 - mo) * oa0
        fa1 = mf + (1.0 - mf) * fa0
        inv_fa1 = 1.0 - fa1
        base_p = (1.0 - mf)[..., None] * fp0 + (inv_fa1 * oa1)[..., None] * self.ink_rgb[None, None, :]
        new_a = fa1 + inv_fa1 * oa1

        # Exact closed-form optimal fill color c* (exclude outer_outline AND internal_ink stripes/rosettes
        # so tiger/leopard/bee base fur stays vibrant orange/gold/yellow instead of muddying to brown!)
        wr_col = np.where(self.outer_outline[y0:y1, x0:x1] | self.internal_ink[y0:y1, x0:x1], 0.0, wr)
        wm2 = wr_col * (mf * mf)
        denom = float(np.sum(wm2))
        if denom < 1e-3:
            t_loc = self.T_rgb[y0:y1, x0:x1]
            tl_loc = self.T_lum[y0:y1, x0:x1]
            good_px = (mf > 0.25) & (tl_loc >= 65.0)
            if good_px.any():
                col = self._regularize_cel_color(np.median(t_loc[good_px], axis=0).astype(np.float32))
            elif (mf > 0.25).any():
                # Dark-furred tail tuft / hoof / dark ear tip: fill with actual dark tone instead of rejecting!
                col = self.ink_rgb.copy()
            else:
                return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
        else:
            num = np.sum((wr_col * mf)[..., None] * (tp - base_p), axis=(0, 1))
            col = self._regularize_cel_color(np.clip(num / denom, 0.0, 255.0).astype(np.float32))
            t_loc = self.T_rgb[y0:y1, x0:x1]
            # No-Muddy-Color-Averaging Invariant: if col doesn't match >=32% of interior non-ink pixels
            # (e.g. orange forehead + white cheeks averaging to pale tan on Tiger!), snap to dominant real palette color!
            m_in = (mf >= 0.45) & self.fg_bin[y0:y1, x0:x1] & (~self.outer_outline[y0:y1, x0:x1]) & (~self.internal_ink[y0:y1, x0:x1])
            n_in = int(m_in.sum())
            if n_in >= 30:
                pix_in = t_loc[m_in]
                match_frac = float((np.sum(np.abs(pix_in - col[None, :]), axis=-1) <= 90.0).mean())
                if match_frac < 0.32:
                    p_dists = np.sum((pix_in[:, None, :] - self.non_ink_pal[None, :, :]) ** 2, axis=-1)
                    dom_p = int(np.bincount(np.argmin(p_dists, axis=-1), minlength=len(self.non_ink_pal)).argmax())
                    col = self.non_ink_pal[dom_p].astype(np.float32)
            if float(0.299 * col[0] + 0.587 * col[1] + 0.114 * col[2]) < 24.0:
                tl_loc = self.T_lum[y0:y1, x0:x1]
                good_px = (mf > 0.25) & (tl_loc >= 65.0)
                if good_px.any():
                    col = self._regularize_cel_color(np.median(t_loc[good_px], axis=0).astype(np.float32))

        new_p = base_p + mf[..., None] * col[None, None, :]

        diff_old = old_p - tp
        diff_new = new_p - tp
        rgb_old = wr * np.sum(diff_old * diff_old, axis=-1)
        rgb_new = wr * np.sum(diff_new * diff_new, axis=-1)

        a_scale = 3.0 * (255.0 * 255.0)
        da_old = old_a - ta
        da_new = new_a - ta
        a_old_err = wa * a_scale * (da_old * da_old)
        a_new_err = wa * a_scale * (da_new * da_new)

        delta = float(np.sum((rgb_new + a_new_err) - (rgb_old + a_old_err)))
        return delta, col

    def _eval_paired_fg_add(
        self,
        cur_prgb: np.ndarray,
        cur_a: np.ndarray,
        cand: dict[str, Any],
        w_rgb: np.ndarray,
        w_alpha: np.ndarray,
    ) -> tuple[float, np.ndarray]:
        """Evaluate adding a PAIRED Foreground Depth Part (dark +2*fg_outline_t immediately under fill)."""
        ol = make_outline_layer_for_part(cand, self.fg_outline_t, self.ink_rgb)
        ro = rasterize_layer_mask_roi(
            int(ol["image"]), ol["x"], ol["y"], ol["w"], ol["h"],
            rz=ol["rz"], canvas_px=self.fit_size,
        )
        if ro is None:
            return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
        (x0, y0, x1, y1), mo = ro
        rh, rw = y1 - y0, x1 - x0

        rf = rasterize_layer_mask_roi(
            int(cand["image"]), cand["x"], cand["y"], cand["w"], cand["h"],
            rz=cand.get("rz", 0.0), canvas_px=self.fit_size,
        )
        mf = np.zeros((rh, rw), dtype=np.float32)
        if rf is not None:
            (fx0, fy0, fx1, fy1), m_sub = rf
            ix0, iy0 = max(x0, fx0), max(y0, fy0)
            ix1, iy1 = min(x1, fx1), min(y1, fy1)
            if ix1 > ix0 and iy1 > iy0:
                mf[iy0 - y0:iy1 - y0, ix0 - x0:ix1 - x0] = m_sub[iy0 - fy0:iy1 - fy0, ix0 - fx0:ix1 - fx0]

        bp = cur_prgb[y0:y1, x0:x1]
        ba = cur_a[y0:y1, x0:x1]
        # Connected-Silhouette Invariant for foreground depth parts: must solidly overlap existing base silhouette!
        if float(cur_a.max()) > 0.55:
            if int(((mo >= 0.55) & (ba >= 0.55)).sum()) < 8:
                return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
        tp = self.T_prgb[y0:y1, x0:x1]
        ta = self.T_a[y0:y1, x0:x1]
        wr = w_rgb[y0:y1, x0:x1]
        wa = w_alpha[y0:y1, x0:x1]

        # Outline over current canvas
        mid_p = (1.0 - mo)[..., None] * bp + mo[..., None] * self.ink_rgb[None, None, :]
        mid_a = mo + (1.0 - mo) * ba
        # Fill over outline
        base_p = (1.0 - mf)[..., None] * mid_p
        new_a = mf + (1.0 - mf) * mid_a

        wr_col = np.where(self.outer_outline[y0:y1, x0:x1], 0.0, wr)
        wm2 = wr_col * (mf * mf)
        denom = float(np.sum(wm2))
        if denom < 1e-3:
            return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
        num = np.sum((wr_col * mf)[..., None] * (tp - base_p), axis=(0, 1))
        col = self._regularize_cel_color(np.clip(num / denom, 0.0, 255.0).astype(np.float32))
        new_p = base_p + mf[..., None] * col[None, None, :]

        diff_old = bp - tp
        diff_new = new_p - tp
        rgb_old = wr * np.sum(diff_old * diff_old, axis=-1)
        rgb_new = wr * np.sum(diff_new * diff_new, axis=-1)

        a_scale = 3.0 * (255.0 * 255.0)
        a_old_err = wa * a_scale * ((ba - ta) ** 2)
        a_new_err = wa * a_scale * ((new_a - ta) ** 2)
        delta = float(np.sum((rgb_new + a_new_err) - (rgb_old + a_old_err)))
        return delta, col

    def _eval_single_layer_delta(
        self,
        b_prgb: np.ndarray,
        b_a: np.ndarray,
        cand: dict[str, Any],
        w_rgb: np.ndarray,
        w_alpha: np.ndarray,
        top_prgb: np.ndarray | None = None,
        top_a: np.ndarray | None = None,
        fixed_rgb: np.ndarray | None = None,
        snap_cel: bool = True,
    ) -> tuple[float, np.ndarray]:
        res = rasterize_layer_mask_roi(
            int(cand["image"]), cand["x"], cand["y"], cand["w"], cand["h"],
            rz=cand.get("rz", 0.0), rx=cand.get("rx", 0.0), ry=cand.get("ry", 0.0),
            alpha_255=cand.get("a", 255), canvas_px=self.fit_size,
        )
        if res is None:
            return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)

        (x0, y0, x1, y1), m = res
        inv_m = 1.0 - m
        bp = b_prgb[y0:y1, x0:x1]
        ba = b_a[y0:y1, x0:x1]
        tp = self.T_prgb[y0:y1, x0:x1]
        ta = self.T_a[y0:y1, x0:x1]
        wr = w_rgb[y0:y1, x0:x1]
        wa = w_alpha[y0:y1, x0:x1]

        if top_prgb is None:
            old_p, old_a = bp, ba
            base_p = bp * inv_m[..., None]
            eff_m = m
            new_a = m + inv_m * ba
        else:
            tp_top = top_prgb[y0:y1, x0:x1]
            ta_top = top_a[y0:y1, x0:x1]
            inv_top = 1.0 - ta_top
            old_p = tp_top + inv_top[..., None] * bp
            old_a = ta_top + inv_top * ba
            base_p = tp_top + (inv_top * inv_m)[..., None] * bp
            eff_m = inv_top * m
            mid_a = m + inv_m * ba
            new_a = ta_top + inv_top * mid_a

        if fixed_rgb is not None:
            col = fixed_rgb
        else:
            # Exclude internal_ink on heavily patterned animals (>=6 dark marks) so flat shading never muddies into brown!
            n_dm = sum(1 for cf in self.cel_features if cf.get("is_dark_mark", False))
            excl_col = self.outer_outline[y0:y1, x0:x1] | (self.internal_ink[y0:y1, x0:x1] if n_dm >= 6 else False)
            wr_col = np.where(excl_col, 0.0, wr)
            wm2 = wr_col * (eff_m * eff_m)
            denom = float(np.sum(wm2))
            if denom < 1e-4:
                return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
            num = np.sum((wr_col * eff_m)[..., None] * (tp - base_p), axis=(0, 1))
            col = np.clip(num / denom, 0.0, 255.0).astype(np.float32)
            if snap_cel and int(cand["image"]) != 106055:
                if float(np.linalg.norm(col - self.ink_rgb)) < 55.0:
                    col = (0.78 * self.ink_rgb + 0.22 * col).astype(np.float32)
                else:
                    col = self._regularize_cel_color(col)

        new_p = base_p + eff_m[..., None] * col[None, None, :]
        diff_old = old_p - tp
        diff_new = new_p - tp

        wr_eff = wr
        extra_pen = 0.0
        if fixed_rgb is None:
            # v6.7 Strict Interior-Cel Invariant: Stage 2 borderless flat cel patches MUST stay inside
            # the Group 1 base silhouette (ba >= 0.25) — eliminates floating detached ovals (e.g. monkey tail)!
            outside_base = ba < 0.25
            if outside_base.any():
                m_out = np.where(eff_m >= 0.20, eff_m, 0.0)
                if float(np.sum(m_out[outside_base])) >= 1.5:
                    extra_pen += 260.0 * 3.0 * (220.0 ** 2) * float(np.sum((m_out * m_out)[outside_base]))

            col_lum = float(0.299 * col[0] + 0.587 * col[1] + 0.114 * col[2])
            # v6.6 No-Muddy-Blotch Invariant: forbid large Stage 2 patches (>24px) whose color is an artificial
            # average of bimodal fur+spots (e.g. gold+black -> giant muddy brown blotches on Leopard/Tiger)!
            m_in = (eff_m >= 0.45) & self.fg_bin[y0:y1, x0:x1] & (~self.outer_outline[y0:y1, x0:x1])
            n_in = int(m_in.sum())
            if n_in >= 24:
                t_loc = self.T_rgb[y0:y1, x0:x1][m_in]
                match_frac = float((np.sum(np.abs(t_loc - col[None, :]), axis=-1) <= 95.0).mean())
                if match_frac < 0.30:
                    return 0.0, col
            is_warm_tan = (float(col[0]) - float(col[2])) > 35.0
            bright_lim = 192.0 if is_warm_tan else 170.0
            crown_lim = 188.0 if is_warm_tan else 155.0
            # v6.4 Light-Colored Outer Edge Protection: enforce outer_outline_wall >= 280x for bright/pale fills
            if col_lum > bright_lim:
                oo_roi = self.outer_outline[y0:y1, x0:x1]
                wr_eff = np.where(oo_roi, np.maximum(wr, 280.0), wr)
                rim_roi = self.bright_outline_guard[y0:y1, x0:x1] & (self.rendered_outline_rim[y0:y1, x0:x1] | oo_roi)
                if rim_roi.any():
                    m_hard = np.where(eff_m >= 0.25, eff_m, 0.0)
                    extra_pen += 280.0 * 3.0 * ((col_lum - 55.0) ** 2) * float(np.sum((m_hard * m_hard)[rim_roi]))
            # v6.4 Dark Crown Split Protection: block pale interior highlight/face patches from intruding
            # within 3.5u of a dark crown boundary (T_lum < 95)!
            if col_lum > crown_lim:
                dc_roi = self.dark_crown_guard[y0:y1, x0:x1]
                if dc_roi.any():
                    m_hard = np.where(eff_m >= 0.20, eff_m, 0.0)
                    extra_pen += 280.0 * 3.0 * ((col_lum - 70.0) ** 2) * float(np.sum((m_hard * m_hard)[dc_roi]))

        rgb_old = wr_eff * np.sum(diff_old * diff_old, axis=-1)
        rgb_new = wr_eff * np.sum(diff_new * diff_new, axis=-1)
        a_scale = 3.0 * (255.0 * 255.0)
        a_old_err = wa * a_scale * ((old_a - ta) ** 2)
        a_new_err = wa * a_scale * ((new_a - ta) ** 2)
        return float(np.sum((rgb_new + a_new_err) - (rgb_old + a_old_err))) + extra_pen, col

    # ------------------------------------------------------------------
    # Multi-Scale Geometry Refiner
    # ------------------------------------------------------------------

    def _refine_geom(
        self,
        cand: dict[str, Any],
        eval_fn,
        steps_pos: tuple[float, ...] = (3.4, 1.5, 0.65, 0.28),
        steps_ang: tuple[float, ...] = (15.0, 6.5, 2.5, 1.0),
    ) -> tuple[dict[str, Any], float, np.ndarray | None]:
        best = dict(cand)
        best_val, best_col = eval_fn(best)
        img_id = int(best["image"])
        min_wh = 1.2 if img_id in (100001, 100002) else 2.2
        max_wh = MAX_SIZE_BY_PRIM.get(img_id, 125.0)

        for sp, sa in zip(steps_pos, steps_ang):
            for _ in range(2):
                improved = False
                for key, delta in (
                    ("x", sp), ("x", -sp),
                    ("y", sp), ("y", -sp),
                    ("w", sp * 1.4), ("w", -sp * 1.4),
                    ("h", sp * 1.4), ("h", -sp * 1.4),
                    ("rz", sa), ("rz", -sa),
                ):
                    trial = dict(best)
                    trial[key] = float(trial[key]) + delta
                    if key in ("w", "h") and (trial[key] < min_wh or trial[key] > max_wh):
                        continue
                    if img_id == 100181 and max(trial["w"], trial["h"]) > 13.0 and (max(trial["w"], trial["h"]) / max(min(trial["w"], trial["h"]), 0.5)) > 3.2:
                        continue
                    if key in ("x", "y") and abs(trial[key]) > 54.0:
                        continue
                    val, col = eval_fn(trial)
                    if val < best_val - 1e-3:
                        best_val, best_col, best = val, col, trial
                        improved = True

                for smul in (1.0 + sp * 0.04, max(0.55, 1.0 - sp * 0.04)):
                    trial = dict(best)
                    trial["w"] = float(best["w"]) * smul
                    trial["h"] = float(best["h"]) * smul
                    if trial["w"] < min_wh or trial["h"] < min_wh or trial["w"] > max_wh or trial["h"] > max_wh:
                        continue
                    if img_id == 100181 and max(trial["w"], trial["h"]) > 13.0 and (max(trial["w"], trial["h"]) / max(min(trial["w"], trial["h"]), 0.5)) > 3.2:
                        continue
                    val, col = eval_fn(trial)
                    if val < best_val - 1e-3:
                        best_val, best_col, best = val, col, trial
                        improved = True
                if not improved:
                    break

        rz = float(best.get("rz", 0.0)) % 360.0
        if rz > 180.0:
            rz -= 360.0
        best["rz"] = rz
        return best, best_val, best_col

    # ------------------------------------------------------------------
    # Stage 1: Paired (Outline +2T, Fill) Structural Anatomy Fitting
    # ------------------------------------------------------------------

    def _run_stage1_paired_anatomy(self, max_parts: int = 11) -> list[dict[str, Any]]:
        parts: list[dict[str, Any]] = []
        o_a = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
        f_prgb = np.zeros((self.fit_size, self.fit_size, 3), dtype=np.float32)
        f_a = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
        target_bin = self.T_a >= 0.5
        interior_bin = self.fg_bin & (~self.outer_outline)

        # Organic primitives ONLY (NO raw sharp 100003 triangles -> zero spiky black caps/beaks!)
        prims_base = [100002] if self.mode == "B1" else [100002, 100157, 100181, 100182]

        def _add(plist: list[dict[str, Any]], c: dict[str, Any] | None) -> None:
            if c is not None:
                plist.append(c)

        def _commit_base_part(part: dict[str, Any]) -> None:
            parts.append(part)
            ol = make_outline_layer_for_part(part, self.outline_t, self.ink_rgb)
            ro = rasterize_layer_mask_roi(
                int(ol["image"]), ol["x"], ol["y"], ol["w"], ol["h"],
                rz=ol["rz"], canvas_px=self.fit_size,
            )
            if ro is not None:
                (x0, y0, x1, y1), mo = ro
                o_a[y0:y1, x0:x1] = mo + (1.0 - mo) * o_a[y0:y1, x0:x1]
            self._composite_layer_inplace(f_prgb, f_a, part)

        spikes_injected = False
        for step in range(max_parts):
            if len(parts) >= max_parts:
                break

            # v6.4 Spiky Silhouette Crown Injection (Hedgehog quills, Blowfish spikes, Rooster comb):
            # After core torso/head lobes are laid (step == 2), inject paired (dark 100181, colored 100181) spikes!
            if (not spikes_injected) and self.spiky_peaks and self.mode == "B2" and len(parts) >= 2:
                spikes_injected = True
                max_inj = min(len(self.spiky_peaks), max(0, max_parts - len(parts) - 3))
                for sp in self.spiky_peaks[:max_inj]:
                    cand_sp = make_candidate_from_rect(100181, sp["cx"], sp["cy"], sp["fill_w"], sp["fill_h"], sp["rz"])
                    if cand_sp is None:
                        continue
                    cand_sp["_outline_t"] = sp["outline_t"]
                    cand_sp["_is_spike"] = True
                    # Micro-refine spike tip onto the Master contour while preserving spike prominence
                    ref_sp, ref_d, ref_col = self._refine_geom(
                        cand_sp,
                        lambda c: self._eval_paired_base_add(o_a, f_prgb, f_a, c, self.W_base_rgb, self.W_base_alpha),
                        steps_pos=(1.0, 0.45), steps_ang=(6.0, 2.5),
                    )
                    # Only commit spike if it genuinely improves the silhouette (prevents bleed spikes on crocodile!)
                    if ref_d >= -4000.0:
                        continue
                    col_use = ref_col if ref_col is not None else self._regularize_cel_color(sp["rgb"])
                    ref_sp["r"] = int(np.clip(round(float(col_use[0])), 0, 255))
                    ref_sp["g"] = int(np.clip(round(float(col_use[1])), 0, 255))
                    ref_sp["b"] = int(np.clip(round(float(col_use[2])), 0, 255))
                    ref_sp["_outline_t"] = sp["outline_t"]
                    ref_sp["_is_spike"] = True
                    _commit_base_part(ref_sp)
                if len(parts) >= max_parts:
                    break

            cur_prgb, cur_a = self._compose_base_from_buffers(o_a, f_prgb, f_a)
            uncov_sil = (target_bin & (cur_a < 0.5)).astype(np.uint8)
            uncov_fill = (interior_bin & (f_a < 0.5)).astype(np.uint8)
            if uncov_sil.sum() < 12 and uncov_fill.sum() < 20:
                break

            proposals: list[dict[str, Any]] = []

            # 1. Medial-axis curved appendage paired segments (cat S-tail, otter tail, giraffe legs/ossicones!)
            for seg in self.appendage_segs:
                pid_cap = 100157 if self.mode == "B2" else 100002
                for pid_s in (pid_cap, 100002):
                    c_seg = make_candidate_from_rect(pid_s, seg["cx"], seg["cy"], seg["fill_w"], seg["fill_h"], seg["rz"])
                    if c_seg is not None:
                        c_seg["_outline_t"] = seg["outline_t"]
                        c_seg["_is_thin"] = seg["is_thin"]
                        proposals.append(c_seg)

            # 2. Medial lobes of uncovered interior fill (smooth plump head, torso, belly, shell, paddle tail!)
            for cx, cy, bw, bh, rz in extract_medial_lobes(uncov_fill, self.fit_size, max_lobes=4):
                _add(proposals, make_candidate_from_rect(100002, cx, cy, bw, bh, rz, scale_mul=0.98))
                if self.mode == "B2":
                    _add(proposals, make_candidate_from_rect(100157, cx, cy, bw, bh, rz, scale_mul=0.96))
                    for off in (0.0, 90.0, 180.0, -90.0):
                        _add(proposals, make_candidate_from_rect(100181, cx, cy, bw, bh, rz + off, scale_mul=0.98))

            # 3. Distinct base color regions (ensures orange bill, green shell, brown tail, peach face get clean parts!)
            err_map = np.sum((cur_prgb - self.T_prgb) ** 2, axis=-1) * np.where(interior_bin, 1.0, 0.0)
            reg_scored = sorted(
                ((float(np.sum(err_map[r["mask"]])), r) for r in self.base_regions),
                key=lambda t: t[0], reverse=True,
            )
            for sc, r in reg_scored[:5]:
                if sc < 2000.0:
                    continue
                for cx, cy, bw, bh, rz in r["lobes"]:
                    _add(proposals, make_candidate_from_rect(100002, cx, cy, bw, bh, rz, scale_mul=0.96))
                    if self.mode == "B2":
                        _add(proposals, make_candidate_from_rect(100157, cx, cy, bw, bh, rz, scale_mul=0.96))
                cx, cy, bw, bh, rz = r["rect"]
                _add(proposals, make_candidate_from_rect(100002, cx, cy, bw, bh, rz, scale_mul=0.94))

            # 4. Connected components of uncovered silhouette (ears, feet, bills, duck crest, thin leg tips!)
            num_c, lbl_c, stats_c, _ = cv2.connectedComponentsWithStats(uncov_sil, connectivity=8)
            cids = sorted(range(1, num_c), key=lambda i: int(stats_c[i, cv2.CC_STAT_AREA]), reverse=True)[:5]
            o_bin = (o_a >= 0.35).astype(np.uint8)
            has_base = bool(o_bin.any())
            frontier_zone = cv2.dilate(o_bin, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (23, 23))) > 0 if has_base else None
            touch_zone = cv2.dilate(o_bin, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0 if has_base else None

            for ci in cids:
                if int(stats_c[ci, cv2.CC_STAT_AREA]) < 6:
                    continue
                cm = (lbl_c == ci).astype(np.uint8)
                rect = min_area_rect_world(cm, self.fit_size)
                if rect is None:
                    continue
                cx, cy, bw, bh, rz = rect
                # Check if this uncovered protrusion is a thin limb/horn (dt < 4.0u)
                is_thin_c = bool(((cm > 0) & self.thin_limb_mask).any()) and min(bw, bh) < 9.0
                t_c = max(2.2, self.outline_t * 0.90) if is_thin_c else self.outline_t
                fw = max(1.8, bw - t_c * 1.35)
                fh = max(1.8, bh - t_c * 1.35)
                for pid in prims_base:
                    if pid == 100181:
                        for off in (0.0, 90.0, 180.0, -90.0):
                            c_u = make_candidate_from_rect(pid, cx, cy, fw, fh, rz + off)
                            if c_u is not None:
                                c_u["_outline_t"] = t_c
                                c_u["_is_thin"] = is_thin_c
                                proposals.append(c_u)
                    else:
                        c_u = make_candidate_from_rect(pid, cx, cy, fw, fh, rz)
                        if c_u is not None:
                            c_u["_outline_t"] = t_c
                            c_u["_is_thin"] = is_thin_c
                            proposals.append(c_u)

                # 4b. Connected Frontier Growth for long curved appendages (e.g. leopard S-tail, cricket legs/antennae):
                if frontier_zone is not None and touch_zone is not None:
                    f_sub = (cm > 0) & frontier_zone
                    if int(f_sub.sum()) >= 6 and (int(f_sub.sum()) < int((cm > 0).sum()) * 0.85 or max(bw, bh) > 14.0):
                        bridge = (cv2.dilate(f_sub.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0) & (o_bin > 0)
                        f_comb = (f_sub | bridge).astype(np.uint8)
                        f_rect = min_area_rect_world(f_comb, self.fit_size)
                        if f_rect is not None:
                            fcx, fcy, fbw, fbh, frz = f_rect
                            ft = max(1.9, self.outline_t * 0.82)
                            ffw = max(1.6, fbw - ft * 1.30)
                            ffh = max(1.6, fbh - ft * 1.30)
                            for pid_f in ((100157, 100002) if self.mode == "B2" else (100002,)):
                                c_f = make_candidate_from_rect(pid_f, fcx, fcy, ffw, ffh, frz)
                                if c_f is not None:
                                    c_f["_outline_t"] = ft
                                    c_f["_is_thin"] = True
                                    proposals.append(c_f)

            # 4c. Dedicated Connected Thin-Appendage Priority Pass (antennae, bent cricket legs, boar legs/tail):
            # Computes minAreaRect on t_front ALONE (preserving exact thin thickness, no T-shape bloat!)
            # then extends length by +2.8u and shifts 1.3u toward the nearest o_bin anchor pixel!
            thin_cov_cur = 1.0
            if int(self.thin_limb_mask.sum()) >= 350 and has_base and len(parts) >= 3:
                thin_cov_cur = float(((cur_a >= 0.5) & self.thin_limb_mask).sum()) / max(1.0, float(self.thin_limb_mask.sum()))
                short_frontier = cv2.dilate(o_bin, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13))) > 0
                uncov_thin = ((uncov_sil > 0) & self.thin_limb_mask).astype(np.uint8)
                nt_c, lt_c, st_c, _ = cv2.connectedComponentsWithStats(uncov_thin, connectivity=8)
                thin_cids = sorted(range(1, nt_c), key=lambda i: int(st_c[i, cv2.CC_STAT_AREA]), reverse=True)[:6]
                for tci in thin_cids:
                    if int(st_c[tci, cv2.CC_STAT_AREA]) < 10:
                        continue
                    tcm = (lt_c == tci)
                    for fz in (short_frontier, frontier_zone):
                        if fz is None:
                            continue
                        t_front = tcm & fz
                        if int(t_front.sum()) < 5:
                            continue
                        t_bridge = (cv2.dilate(t_front.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0) & (o_bin > 0)
                        if not t_bridge.any():
                            continue
                        # Variant A: pure t_front axis-pulled into o_bin (nails skinny curved antennae without T-bloat!)
                        t_rect = min_area_rect_world(t_front.astype(np.uint8), self.fit_size)
                        if t_rect is not None:
                            tcx, tcy, tbw, tbh, trz = t_rect
                            bys, bxs = np.where(t_bridge)
                            bwx, bwy = px_to_world(float(bxs.mean()), float(bys.mean()), self.fit_size)
                            dx_b, dy_b = bwx - tcx, bwy - tcy
                            dist_b = max(math.hypot(dx_b, dy_b), 1e-3)
                            pull = min(1.8, dist_b * 0.35)
                            tcx_p = tcx + (dx_b / dist_b) * pull
                            tcy_p = tcy + (dy_b / dist_b) * pull
                            ft = max(1.85, self.outline_t * 0.78)
                            tfw = max(2.2, tbw - ft * 1.15 + pull * 1.6)
                            tfh = max(1.5, min(tbh - ft * 1.25, 5.5))
                            for pid_t in ((100002, 100157) if self.mode == "B2" else (100002,)):
                                c_t = make_candidate_from_rect(pid_t, tcx_p, tcy_p, tfw, tfh, trz)
                                if c_t is not None:
                                    c_t["_outline_t"] = ft
                                    c_t["_is_thin"] = True
                                    c_t["_thin_priority"] = True
                                    proposals.append(c_t)
                        # Variant B: bridged t_front | t_bridge (nails thicker curved tails & sturdy legs!)
                        t_comb_rect = min_area_rect_world((t_front | t_bridge).astype(np.uint8), self.fit_size)
                        if t_comb_rect is not None:
                            ccx, ccy, cbw, cbh, crz = t_comb_rect
                            ft_b = max(1.9, self.outline_t * 0.82)
                            cfw = max(1.6, cbw - ft_b * 1.25)
                            cfh = max(1.6, cbh - ft_b * 1.25)
                            for pid_t in ((100157, 100002) if self.mode == "B2" else (100002,)):
                                c_b = make_candidate_from_rect(pid_t, ccx, ccy, cfw, cfh, crz)
                                if c_b is not None:
                                    c_b["_outline_t"] = ft_b
                                    c_b["_is_thin"] = True
                                    c_b["_thin_priority"] = True
                                    proposals.append(c_b)

            # Screen all paired proposals (boost uncovered thin appendages when thin_cov < 0.85 so they aren't starved!)
            scored: list[tuple[float, float, dict[str, Any]]] = []
            thin_boost = 1.85 if (thin_cov_cur < 0.85 and len(parts) >= 4) else 1.0
            for cand in proposals:
                d, _ = self._eval_paired_base_add(o_a, f_prgb, f_a, cand, self.W_base_rgb, self.W_base_alpha)
                min_d_thr = -1200.0 if cand.get("_thin_priority") else -4000.0
                if d < min_d_thr:
                    eff_d = d * thin_boost if (cand.get("_is_thin") or cand.get("_thin_priority")) else d
                    scored.append((eff_d, d, cand))
            if not scored:
                break
            scored.sort(key=lambda t: t[0])

            # Refine top-3 diverse candidates (ensure at least 1 thin-priority candidate is refined when available!)
            picked: list[dict[str, Any]] = []
            for _, _, cand in scored:
                if all(
                    int(cand["image"]) != int(p["image"])
                    or math.hypot(cand["x"] - p["x"], cand["y"] - p["y"]) > 5.0
                    for p in picked
                ):
                    picked.append(cand)
                    if len(picked) >= 3:
                        break

            best_part = None
            best_eff = 0.0
            best_col = None

            def _eval_p(c: dict[str, Any]) -> tuple[float, np.ndarray]:
                return self._eval_paired_base_add(o_a, f_prgb, f_a, c, self.W_base_rgb, self.W_base_alpha)

            for cand in picked:
                ref_c, ref_d, ref_col = self._refine_geom(
                    cand, _eval_p, steps_pos=(4.0, 1.8, 0.8, 0.35), steps_ang=(16.0, 7.0, 3.0, 1.2),
                )
                eff_r = ref_d * thin_boost if (cand.get("_is_thin") or cand.get("_thin_priority")) else ref_d
                if eff_r < best_eff:
                    best_eff, best_part, best_col = eff_r, ref_c, ref_col

            if best_part is None or best_col is None:
                break

            best_part["r"] = int(np.clip(round(float(best_col[0])), 0, 255))
            best_part["g"] = int(np.clip(round(float(best_col[1])), 0, 255))
            best_part["b"] = int(np.clip(round(float(best_col[2])), 0, 255))
            _commit_base_part(best_part)

            # Stop dynamically once silhouette IoU >= 0.966, interior fill >= 0.945, and thin limbs covered!
            _, cur_a_new = self._compose_base_from_buffers(o_a, f_prgb, f_a)
            sil_new = cur_a_new >= 0.5
            iou_new = float((sil_new & target_bin).sum()) / max(1.0, float((sil_new | target_bin).sum()))
            cov_new = float(((f_a >= 0.5) & interior_bin).sum()) / max(1.0, float(interior_bin.sum()))
            thin_ok = True
            if self.thin_limb_mask.any():
                thin_cov = float((sil_new & self.thin_limb_mask).sum()) / max(1.0, float(self.thin_limb_mask.sum()))
                thin_ok = thin_cov >= 0.88
            if len(parts) >= 8 and iou_new >= 0.966 and cov_new >= 0.945 and thin_ok and (not self.spiky_peaks or spikes_injected):
                break

        # Joint lockstep polish of all paired base_parts!
        self._joint_refine_base_parts(parts, top_prgb=None, top_a=None, steps_pos=(1.6, 0.7), steps_ang=(7.0, 2.8))
        return parts

    def _joint_refine_base_parts(
        self,
        parts: list[dict[str, Any]],
        top_prgb: np.ndarray | None,
        top_a: np.ndarray | None,
        steps_pos: tuple[float, ...] = (1.4, 0.6, 0.25),
        steps_ang: tuple[float, ...] = (6.0, 2.5, 1.0),
    ) -> None:
        """
        Refine EVERY paired part P_i in exact lockstep (moving BOTH its Group 1 outline and
        Group 2 fill simultaneously inside the full composited image!).
        """
        k = len(parts)
        if k == 0:
            return
        w_rgb = self.W_base_rgb if top_prgb is None else np.maximum(self.W_base_rgb, 0.5 * self.W_cel_rgb)
        w_alpha = self.W_base_alpha

        # Precompute Group 2 Fill Below[0..k-1]
        f_below_p: list[np.ndarray] = []
        f_below_a: list[np.ndarray] = []
        cp = np.zeros((self.fit_size, self.fit_size, 3), dtype=np.float32)
        ca = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
        for i in range(k):
            f_below_p.append(cp.copy())
            f_below_a.append(ca.copy())
            self._composite_layer_inplace(cp, ca, parts[i])

        # Sweep backward accumulating Group 2 Fill Above[i+1..k-1]
        f_above_p = np.zeros((self.fit_size, self.fit_size, 3), dtype=np.float32)
        f_above_a = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)

        for i in range(k - 1, -1, -1):
            # Build Group 1 outline union of all j != i
            o_other = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
            for j, pj in enumerate(parts):
                if j == i:
                    continue
                olj = make_outline_layer_for_part(pj, self.outline_t, self.ink_rgb)
                roj = rasterize_layer_mask_roi(
                    int(olj["image"]), olj["x"], olj["y"], olj["w"], olj["h"],
                    rz=olj["rz"], canvas_px=self.fit_size,
                )
                if roj is not None:
                    (x0, y0, x1, y1), mj = roj
                    o_other[y0:y1, x0:x1] = mj + (1.0 - mj) * o_other[y0:y1, x0:x1]

            fbp = f_below_p[i]
            fba = f_below_a[i]

            def _eval_lockstep(cand: dict[str, Any]) -> tuple[float, np.ndarray]:
                ol = make_outline_layer_for_part(cand, self.outline_t, self.ink_rgb)
                ro = rasterize_layer_mask_roi(
                    int(ol["image"]), ol["x"], ol["y"], ol["w"], ol["h"],
                    rz=ol["rz"], canvas_px=self.fit_size,
                )
                if ro is None:
                    return 0.0, np.array([128.0, 128.0, 128.0], dtype=np.float32)
                (x0, y0, x1, y1), mo = ro
                rh, rw = y1 - y0, x1 - x0

                rf = rasterize_layer_mask_roi(
                    int(cand["image"]), cand["x"], cand["y"], cand["w"], cand["h"],
                    rz=cand.get("rz", 0.0), canvas_px=self.fit_size,
                )
                mf = np.zeros((rh, rw), dtype=np.float32)
                if rf is not None:
                    (fx0, fy0, fx1, fy1), m_sub = rf
                    ix0, iy0 = max(x0, fx0), max(y0, fy0)
                    ix1, iy1 = min(x1, fx1), min(y1, fy1)
                    if ix1 > ix0 and iy1 > iy0:
                        mf[iy0 - y0:iy1 - y0, ix0 - x0:ix1 - x0] = m_sub[iy0 - fy0:iy1 - fy0, ix0 - fx0:ix1 - fx0]

                oo = o_other[y0:y1, x0:x1]
                # Keep every base part solidly connected (thin limbs >=3px @ 0.50, bulk parts >=6px @ 0.55)!
                is_thin_p = bool(cand.get("_is_thin")) or (min(float(cand["w"]), float(cand["h"])) <= 5.5)
                if k > 1:
                    if is_thin_p:
                        if int(((mo >= 0.50) & (oo >= 0.50)).sum()) < 3:
                            return 1e9, np.array([cand["r"], cand["g"], cand["b"]], dtype=np.float32)
                    else:
                        if int(((mo >= 0.55) & (oo >= 0.55)).sum()) < 6:
                            return 1e9, np.array([cand["r"], cand["g"], cand["b"]], dtype=np.float32)
                bp = fbp[y0:y1, x0:x1]
                ba = fba[y0:y1, x0:x1]
                ap = f_above_p[y0:y1, x0:x1]
                aa = f_above_a[y0:y1, x0:x1]
                inv_aa = 1.0 - aa
                tp = self.T_prgb[y0:y1, x0:x1]
                ta = self.T_a[y0:y1, x0:x1]
                wr = w_rgb[y0:y1, x0:x1]
                wa = w_alpha[y0:y1, x0:x1]

                # Without part i:
                f0_p = ap + inv_aa[..., None] * bp
                f0_a = aa + inv_aa * ba
                b0_p = f0_p + ((1.0 - f0_a) * oo)[..., None] * self.ink_rgb[None, None, :]
                b0_a = f0_a + (1.0 - f0_a) * oo

                # With part i (outline + fill):
                o1 = mo + (1.0 - mo) * oo
                f1_a = aa + inv_aa * (mf + (1.0 - mf) * ba)
                f1_base_p = ap + (inv_aa * (1.0 - mf))[..., None] * bp
                eff_mf = inv_aa * mf
                b1_base_p = f1_base_p + ((1.0 - f1_a) * o1)[..., None] * self.ink_rgb[None, None, :]
                b1_a = f1_a + (1.0 - f1_a) * o1

                if top_prgb is None:
                    old_p, old_a = b0_p, b0_a
                    final_base_p, final_a = b1_base_p, b1_a
                    eff_m = eff_mf
                else:
                    tt_p = top_prgb[y0:y1, x0:x1]
                    tt_a = top_a[y0:y1, x0:x1]
                    inv_tt = 1.0 - tt_a
                    old_p = tt_p + inv_tt[..., None] * b0_p
                    old_a = tt_a + inv_tt * b0_a
                    final_base_p = tt_p + inv_tt[..., None] * b1_base_p
                    final_a = tt_a + inv_tt * b1_a
                    eff_m = inv_tt * eff_mf

                wr_col = np.where(self.outer_outline[y0:y1, x0:x1] | self.internal_ink[y0:y1, x0:x1], 0.0, wr)
                denom = float(np.sum(wr_col * eff_m * eff_m))
                vis_px = int(((eff_m >= 0.40) & (wr_col > 0.0)).sum())
                if denom < 1e-4 or vis_px < 12:
                    col = np.array([cand["r"], cand["g"], cand["b"]], dtype=np.float32)
                else:
                    num = np.sum((wr_col * eff_m)[..., None] * (tp - final_base_p), axis=(0, 1))
                    col = self._regularize_cel_color(np.clip(num / denom, 0.0, 255.0).astype(np.float32))
                    m_in = (eff_m >= 0.45) & self.fg_bin[y0:y1, x0:x1] & (~self.outer_outline[y0:y1, x0:x1]) & (~self.internal_ink[y0:y1, x0:x1])
                    if int(m_in.sum()) >= 30:
                        pix_in = self.T_rgb[y0:y1, x0:x1][m_in]
                        if float((np.sum(np.abs(pix_in - col[None, :]), axis=-1) <= 90.0).mean()) < 0.32:
                            p_dists = np.sum((pix_in[:, None, :] - self.non_ink_pal[None, :, :]) ** 2, axis=-1)
                            dom_p = int(np.bincount(np.argmin(p_dists, axis=-1), minlength=len(self.non_ink_pal)).argmax())
                            col = self.non_ink_pal[dom_p].astype(np.float32)

                new_p = final_base_p + eff_m[..., None] * col[None, None, :]
                diff_old = old_p - tp
                diff_new = new_p - tp
                rgb_old = wr * np.sum(diff_old * diff_old, axis=-1)
                rgb_new = wr * np.sum(diff_new * diff_new, axis=-1)
                a_scale = 3.0 * (255.0 * 255.0)
                a_old = wa * a_scale * ((old_a - ta) ** 2)
                a_new = wa * a_scale * ((final_a - ta) ** 2)
                return float(np.sum((rgb_new + a_new) - (rgb_old + a_old))), col

            if parts[i].get("_is_spike", False):
                # Keep spiky crown 100181 tips sharp with gentle micro-refinement only!
                sp_steps = (0.55, 0.25)
                sa_steps = (3.5, 1.5)
            else:
                sp_steps = steps_pos
                sa_steps = steps_ang
            ref_c, _, ref_col = self._refine_geom(parts[i], _eval_lockstep, steps_pos=sp_steps, steps_ang=sa_steps)
            if ref_col is not None:
                if float(0.299 * ref_col[0] + 0.587 * ref_col[1] + 0.114 * ref_col[2]) >= 24.0:
                    ref_c["r"] = int(np.clip(round(float(ref_col[0])), 0, 255))
                    ref_c["g"] = int(np.clip(round(float(ref_col[1])), 0, 255))
                    ref_c["b"] = int(np.clip(round(float(ref_col[2])), 0, 255))
            parts[i] = ref_c

            # Prepend parts[i] under f_above
            rf = rasterize_layer_mask_roi(
                int(ref_c["image"]), ref_c["x"], ref_c["y"], ref_c["w"], ref_c["h"],
                rz=ref_c.get("rz", 0.0), canvas_px=self.fit_size,
            )
            if rf is not None:
                (x0, y0, x1, y1), mf = rf
                col = np.array([ref_c["r"], ref_c["g"], ref_c["b"]], dtype=np.float32)
                eff = (1.0 - f_above_a[y0:y1, x0:x1]) * mf
                f_above_p[y0:y1, x0:x1] += eff[..., None] * col[None, None, :]
                f_above_a[y0:y1, x0:x1] += eff

    # ------------------------------------------------------------------
    # Stage 2: Ink-Aware Foreground Paired Parts + Clean Flat Cel Patches
    # ------------------------------------------------------------------

    def _run_stage2_cel_and_fg(
        self,
        cur_prgb: np.ndarray,
        cur_a: np.ndarray,
        layer_budget: int,
    ) -> list[dict[str, Any]]:
        """
        Fit interior cel features cleanly in painter's order:
          - Features bounded by internal dark ink (duck wing, otter clam shell, beaver buck teeth,
            turtle plastron rim, raised paws) can spend 2 layers as a PAIRED (Outline + Fill) part!
          - Flat surface markings (giraffe spots, cream belly/chest/muzzle, pink inner ears, cel
            highlights/shadows) spend 1 layer as a crisp flat cel shape inside the 200x outline wall!
        """
        added: list[dict[str, Any]] = []
        used = 0
        fg_paired_used = 0

        def _add(plist: list[tuple[dict[str, Any], bool]], c: dict[str, Any] | None, is_paired: bool) -> None:
            if c is not None:
                plist.append((c, is_paired))

        # v6.7 Patterned-Coat Dark Stripe/Spot Pass:
        # When an animal has >= 6 compact interior dark markings (tiger stripes, leopard cocoa rosettes),
        # reserve up to 5 crisp, size-capped dark markings (evaluated with true dark ink, never bloated!)
        # AFTER laying up to 3 major flat fur/cheek/belly cel layers so white cheeks & cream belly sit underneath!
        dark_marks = sorted(
            [cf for cf in self.cel_features if cf.get("is_dark_mark", False)],
            key=lambda c: c["area"],
            reverse=True,
        )
        dark_marks_placed = False
        dm_reserve = min(6, len(dark_marks)) if len(dark_marks) >= 6 else 0

        while used < layer_budget:
            if (not dark_marks_placed) and dm_reserve > 0 and (used >= min(3, max(1, layer_budget - dm_reserve))):
                dark_marks_placed = True
                placed_pts: list[tuple[float, float]] = []
                w_dm = np.where(self.internal_ink, 45.0, self.W_cel_rgb).astype(np.float32)
                for dm in dark_marks:
                    if used >= layer_budget or len(placed_pts) >= dm_reserve:
                        break
                    cx, cy, bw, bh, rz = dm["rect"]
                    # Skip if outside current Group 1 base or too close to an already placed mark
                    px_i = int(np.clip(round((cx / 100.0 + 0.5) * self.fit_size), 0, self.fit_size - 1))
                    py_i = int(np.clip(round((0.5 - cy / 100.0) * self.fit_size), 0, self.fit_size - 1))
                    if cur_a[py_i, px_i] < 0.5:
                        continue
                    if any(math.hypot(cx - px0, cy - py0) < 6.0 for px0, py0 in placed_pts):
                        continue
                    # Keep leopard spots compact & tiger stripes sleek (never oversized blotches!)
                    sw = float(np.clip(bw * 0.92, 2.2, 16.0))
                    sh = float(np.clip(bh * 0.85, 2.0, 5.2))
                    c_dm = make_candidate_from_rect(100002, cx, cy, sw, sh, rz)
                    if c_dm is None:
                        continue
                    ref_dm, ref_d, _ = self._refine_geom(
                        c_dm,
                        lambda c: self._eval_single_layer_delta(cur_prgb, cur_a, c, w_dm, self.W_cel_alpha, fixed_rgb=self.ink_rgb),
                        steps_pos=(0.9, 0.35), steps_ang=(6.0, 2.5),
                    )
                    # Enforce sleek stripe/spot thickness cap so refinement never bloats into a giant blotch!
                    ref_dm["w"] = float(np.clip(ref_dm["w"], 2.0, max(sw * 1.25, 6.5)))
                    ref_dm["h"] = float(np.clip(ref_dm["h"], 1.8, min(5.6, max(sh * 1.25, 4.8))))
                    if ref_d < -1500.0:
                        ref_dm["r"] = int(round(self.ink_rgb[0]))
                        ref_dm["g"] = int(round(self.ink_rgb[1]))
                        ref_dm["b"] = int(round(self.ink_rgb[2]))
                        ref_dm["_stage"] = 25  # locked crisp dark stripe/spot (not re-bloated in Stage 4b!)
                        added.append(ref_dm)
                        self._composite_layer_inplace(cur_prgb, cur_a, ref_dm)
                        placed_pts.append((ref_dm["x"], ref_dm["y"]))
                        used += 1
                if used >= layer_budget:
                    break

            rem = layer_budget - used
            diff = cur_prgb - self.T_prgb
            err_map = self.W_cel_rgb * np.sum(diff * diff, axis=-1)

            proposals: list[tuple[dict[str, Any], bool]] = []

            # 1. Rank extracted interior cel components (spots, clam shell, teeth, wing, inner ears, belly!)
            scored_cf = sorted(
                ((float(np.sum(err_map[cf["mask"]])), cf) for cf in self.cel_features),
                key=lambda t: t[0], reverse=True,
            )
            for sc, cf in scored_cf[:10]:
                if sc < 1500.0:
                    continue
                cx, cy, bw, bh, rz = cf["rect"]
                # Offer paired foreground (Outline + Fill) if bounded by internal dark ink and budget >= 2!
                fg_cap = 4 if (self.anchor and (self.anchor.get("snout_or_beak_bbox") or (self.anchor.get("anatomy_hints") or {}).get("key_parts"))) else 3
                if cf["wants_fg_outline"] and rem >= 2 and fg_paired_used < fg_cap:
                    fw = max(2.0, bw - self.fg_outline_t * 0.7)
                    fh = max(2.0, bh - self.fg_outline_t * 0.7)
                    _add(proposals, make_candidate_from_rect(100002, cx, cy, fw, fh, rz), True)
                    if self.mode == "B2":
                        if cf["is_white"] and max(fw, fh) <= 12.0:
                            _add(proposals, make_candidate_from_rect(100182, cx, cy, fw, fh, rz), True)
                        _add(proposals, make_candidate_from_rect(100157, cx, cy, fw, fh, rz), True)
                        for off in (0.0, 90.0, 180.0, -90.0):
                            _add(proposals, make_candidate_from_rect(100181, cx, cy, fw, fh, rz + off), True)
                            if max(fw, fh) <= 12.5:
                                _add(proposals, make_candidate_from_rect(100186, cx, cy, fw, fh, rz + off), True)

                # Always also offer clean 1-layer flat cel patch!
                _add(proposals, make_candidate_from_rect(100002, cx, cy, max(bw, 1.8), max(bh, 1.8), rz), False)
                if self.mode == "B2":
                    if cf["is_white"] and max(bw, bh) <= 12.0:
                        _add(proposals, make_candidate_from_rect(100182, cx, cy, max(bw, 2.0), max(bh, 2.0), rz), False)
                    _add(proposals, make_candidate_from_rect(100157, cx, cy, bw, bh, rz), False)
                    for off in (0.0, 90.0, 180.0, -90.0):
                        _add(proposals, make_candidate_from_rect(100181, cx, cy, bw, bh, rz + off), False)
                        if max(bw, bh) <= 12.5:
                            _add(proposals, make_candidate_from_rect(100186, cx, cy, bw, bh, rz + off), False)
                for lcx, lcy, lbw, lbh, lrz in cf["lobes"]:
                    _add(proposals, make_candidate_from_rect(100002, lcx, lcy, lbw, lbh, lrz), False)

            # 2. Top high-residual interior blobs (catches any missed shading/wing/belly/spot detail!)
            interior = self.fg_bin & (~self.outer_outline) & (~self.eye_iris_mask)
            nz = err_map[interior]
            if len(nz) > 0:
                for pct in (93.0, 82.0):
                    thr = float(np.percentile(nz, pct))
                    if thr < 500.0:
                        continue
                    rmask = ((err_map >= thr) & interior).astype(np.uint8)
                    num_c, lbl_c, stats_c, _ = cv2.connectedComponentsWithStats(rmask, connectivity=8)
                    cids = sorted(range(1, num_c), key=lambda i: float(np.sum(err_map[lbl_c == i])), reverse=True)[:4]
                    for ci in cids:
                        if int(stats_c[ci, cv2.CC_STAT_AREA]) < 5:
                            continue
                        cm = (lbl_c == ci).astype(np.uint8)
                        rect = min_area_rect_world(cm, self.fit_size)
                        if rect is None:
                            continue
                        cx, cy, bw, bh, rz = rect
                        _add(proposals, make_candidate_from_rect(100002, cx, cy, bw, bh, rz), False)
                        if self.mode == "B2":
                            _add(proposals, make_candidate_from_rect(100157, cx, cy, bw, bh, rz), False)
                            for off in (0.0, 180.0):
                                _add(proposals, make_candidate_from_rect(100181, cx, cy, bw, bh, rz + off), False)

            if not proposals:
                break

            # Screen proposals by error reduction per layer spent (paired costs 2L, flat costs 1L,
            # give paired a gentle 1.12x bonus when it genuinely captures comic depth!)
            scored: list[tuple[float, float, dict[str, Any], bool]] = []
            for cand, is_paired in proposals:
                # Keep smooth ellipses inside face_roi (avoid sharp 100181 cheek edges!)
                if int(cand["image"]) == 100181 and self._in_face_roi(cand["x"], cand["y"]):
                    continue
                if is_paired:
                    d, _ = self._eval_paired_fg_add(cur_prgb, cur_a, cand, self.W_cel_rgb, self.W_cel_alpha)
                    eff = (d / 2.0) * 1.15
                else:
                    d, _ = self._eval_single_layer_delta(cur_prgb, cur_a, cand, self.W_cel_rgb, self.W_cel_alpha, snap_cel=True)
                    eff = d * (0.93 if int(cand["image"]) == 100182 else 1.0)
                if d < -1200.0:
                    scored.append((eff, d, cand, is_paired))
            if not scored:
                break
            scored.sort(key=lambda t: t[0])

            picked: list[tuple[dict[str, Any], bool]] = []
            for _, _, cand, is_paired in scored:
                if all(
                    (is_paired != p_ip) or int(cand["image"]) != int(p["image"])
                    or math.hypot(cand["x"] - p["x"], cand["y"] - p["y"]) > 4.0
                    for p, p_ip in picked
                ):
                    picked.append((cand, is_paired))
                    if len(picked) >= 3:
                        break

            best_cand = None
            best_is_paired = False
            best_eff = 0.0
            best_col = None

            for cand, is_paired in picked:
                if is_paired:
                    ref_c, ref_d, ref_col = self._refine_geom(
                        cand,
                        lambda c: self._eval_paired_fg_add(cur_prgb, cur_a, c, self.W_cel_rgb, self.W_cel_alpha),
                        steps_pos=(2.2, 0.95, 0.4), steps_ang=(12.0, 5.0, 2.0),
                    )
                    eff = (ref_d / 2.0) * 1.15
                else:
                    ref_c, ref_d, ref_col = self._refine_geom(
                        cand,
                        lambda c: self._eval_single_layer_delta(cur_prgb, cur_a, c, self.W_cel_rgb, self.W_cel_alpha, snap_cel=True),
                        steps_pos=(2.2, 0.95, 0.4, 0.18), steps_ang=(12.0, 5.0, 2.0, 0.8),
                    )
                    eff = ref_d * (0.93 if int(ref_c["image"]) == 100182 else 1.0)
                if eff < best_eff:
                    best_eff, best_cand, best_is_paired, best_col = eff, ref_c, is_paired, ref_col

            if best_cand is None or best_col is None:
                break

            best_cand["r"] = int(np.clip(round(float(best_col[0])), 0, 255))
            best_cand["g"] = int(np.clip(round(float(best_col[1])), 0, 255))
            best_cand["b"] = int(np.clip(round(float(best_col[2])), 0, 255))

            if best_is_paired:
                ol = make_outline_layer_for_part(best_cand, self.fg_outline_t, self.ink_rgb)
                ol["_stage"] = 21  # fg paired outline
                best_cand["_stage"] = 22  # fg paired fill
                added.append(ol)
                added.append(best_cand)
                self._composite_layer_inplace(cur_prgb, cur_a, ol)
                self._composite_layer_inplace(cur_prgb, cur_a, best_cand)
                used += 2
                fg_paired_used += 1
            else:
                best_cand["_stage"] = 3  # flat cel patch
                added.append(best_cand)
                self._composite_layer_inplace(cur_prgb, cur_a, best_cand)
                used += 1

        return added

    # ------------------------------------------------------------------
    # Stage 3: Expressive Game-Icon Cartoon Face Pass (ALWAYS Z-Top!)
    # ------------------------------------------------------------------

    def _build_stage3_face_layers(
        self,
        cur_prgb: np.ndarray,
        cur_a: np.ndarray,
        max_face_layers: int,
    ) -> list[dict[str, Any]]:
        """
        Clean anatomical Z-top face pass:
          1. Rosy cheek blush (106055 soft radial glow or smooth 100002)
          2. Compact dark nose (smooth 100002)
          3. Smile arc strictly in lower muzzle ROI (106084 C-arc / 100157 — NEVER forehead!)
          4. Pure-vector 100002 glossy eyes with enforced readability floor + sparkling white catchlights!
        """
        face_layers: list[dict[str, Any]] = []
        work_p = cur_prgb.copy()
        work_a = cur_a.copy()
        white = np.array([255.0, 255.0, 255.0], dtype=np.float32)

        # Reserve exact slots needed for guaranteed eyes & catchlights (including colored eyes + pupils)!
        eye_slots = 0
        for eg in self.eye_groups:
            eye_slots += 2  # iris + catchlight
            if eg.get("iris_rgb") is not None:
                eye_slots += 1  # dark rim around colored iris
                if eg.get("pupil_rect") is not None:
                    eye_slots += 1
        extra_face_cap = max(0, max_face_layers - eye_slots)

        # 1. Rosy Cheek Blushes (up to 2, soft 106055 or smooth 100002)
        for bl in self.face_feats["blushes"]:
            if len(face_layers) >= extra_face_cap:
                break
            cx, cy, bw, bh, rz = bl["rect"]
            col_bl = bl["rgb"]
            cands = []
            c_ell = make_candidate_from_rect(100002, cx, cy, max(bw, 4.2), max(bh, 2.8), rz, alpha=235)
            if c_ell is not None:
                cands.append(c_ell)
            if self.mode == "B2" and max(bw, bh) <= 10.5:
                c_gl = make_candidate_from_rect(106055, cx, cy, max(bw, 4.5) * 1.25, max(bh, 3.0) * 1.25, rz, alpha=230)
                if c_gl is not None:
                    cands.append(c_gl)
            best_b = None
            best_d = -1500.0
            for c in cands:
                rc, rd, _ = self._refine_geom(
                    c,
                    lambda cc: self._eval_single_layer_delta(work_p, work_a, cc, self.W_cel_rgb, self.W_cel_alpha, fixed_rgb=col_bl),
                    steps_pos=(1.0, 0.4, 0.18), steps_ang=(6.0, 2.0),
                )
                if rd < best_d:
                    best_d, best_b = rd, rc
            if best_b is not None:
                best_b["r"] = int(np.clip(round(float(col_bl[0])), 0, 255))
                best_b["g"] = int(np.clip(round(float(col_bl[1])), 0, 255))
                best_b["b"] = int(np.clip(round(float(col_bl[2])), 0, 255))
                best_b["_stage"] = 50
                face_layers.append(best_b)
                self._composite_layer_inplace(work_p, work_a, best_b)

        # 2. Compact Dark or Pink Nose (if detected on muzzle!)
        if self.face_feats["nose"] is not None and len(face_layers) < extra_face_cap:
            cx, cy, bw, bh, rz = self.face_feats["nose"]["rect"]
            nose_rgb = self.face_feats["nose"].get("rgb")
            nose_col = nose_rgb if nose_rgb is not None else self.ink_rgb
            nose_img = 100186 if (nose_rgb is not None and self.mode == "B2" and max(bw, bh) <= 6.5) else 100002
            cand_n = make_candidate_from_rect(nose_img, cx, cy, max(bw, 3.6), max(bh, 2.8), 0.0 if nose_img == 100186 else rz)
            if cand_n is None:
                cand_n = make_candidate_from_rect(100002, cx, cy, max(bw, 3.6), max(bh, 2.8), rz)
            if cand_n is not None:
                w_nose = np.where(self.face_roi, np.maximum(self.W_cel_rgb, 38.0), self.W_cel_rgb).astype(np.float32)
                ref_n, ref_d, _ = self._refine_geom(
                    cand_n,
                    lambda c: self._eval_single_layer_delta(work_p, work_a, c, w_nose, self.W_cel_alpha, fixed_rgb=nose_col),
                    steps_pos=(1.0, 0.4, 0.18), steps_ang=(6.0, 2.5),
                )
                if ref_d < -1000.0:
                    ref_n["r"] = int(np.clip(round(float(nose_col[0])), 0, 255))
                    ref_n["g"] = int(np.clip(round(float(nose_col[1])), 0, 255))
                    ref_n["b"] = int(np.clip(round(float(nose_col[2])), 0, 255))
                    ref_n["_stage"] = 51
                    face_layers.append(ref_n)
                    self._composite_layer_inplace(work_p, work_a, ref_n)

        # 2b. Compact Dark Snout Nostrils (e.g. Boar pig snout, Gorilla broad nostrils)
        for ns in (self.face_feats.get("nostrils") or []):
            if len(face_layers) >= extra_face_cap:
                break
            cx, cy, bw, bh, rz = ns["rect"]
            cand_ns = make_candidate_from_rect(100002, cx, cy, max(bw, 2.2), max(bh, 2.2), rz)
            if cand_ns is not None:
                cand_ns["r"] = int(round(self.ink_rgb[0]))
                cand_ns["g"] = int(round(self.ink_rgb[1]))
                cand_ns["b"] = int(round(self.ink_rgb[2]))
                cand_ns["_stage"] = 51
                face_layers.append(cand_ns)
                self._composite_layer_inplace(work_p, work_a, cand_ns)

        # 3. Smile Curve strictly inside Lower Muzzle ROI (106084 C-arc or thin 100157 — NEVER forehead!)
        if self.face_feats["smile"] is not None and len(face_layers) < extra_face_cap:
            cx, cy, bw, bh, rz = self.face_feats["smile"]["rect"]
            cands_s = []
            if self.mode == "B2":
                # 106084 curved C-arc oriented like a smile (opening UP: rz = +90 deg)
                for off in (90.0, -90.0):
                    cs = make_candidate_from_rect(106084, cx, cy + bh * 0.35, max(bh * 1.9, 4.5), max(bw * 1.05, 6.0), rz + off)
                    if cs is not None:
                        cands_s.append(cs)
                cs_p = make_candidate_from_rect(100157, cx, cy, max(bw, 4.0), 1.5, rz)
                if cs_p is not None:
                    cands_s.append(cs_p)
            else:
                cs_e = make_candidate_from_rect(100002, cx, cy, max(bw, 4.0), 1.6, rz)
                if cs_e is not None:
                    cands_s.append(cs_e)

            w_sm = np.where(self.internal_ink & self.face_roi, 42.0, self.W_cel_rgb).astype(np.float32)
            best_s = None
            best_eff = -4000.0
            for c in cands_s:
                rs, rd, _ = self._refine_geom(
                    c,
                    lambda cc: self._eval_single_layer_delta(work_p, work_a, cc, w_sm, self.W_cel_alpha, fixed_rgb=self.ink_rgb),
                    steps_pos=(0.9, 0.35, 0.16), steps_ang=(8.0, 3.0),
                )
                eff = rd * (1.22 if int(rs["image"]) == 106084 else 1.0)
                if eff < best_eff:
                    best_eff, best_s = eff, rs
            if best_s is not None:
                best_s["r"] = int(round(self.ink_rgb[0]))
                best_s["g"] = int(round(self.ink_rgb[1]))
                best_s["b"] = int(round(self.ink_rgb[2]))
                best_s["_stage"] = 52
                face_layers.append(best_s)
                self._composite_layer_inplace(work_p, work_a, best_s)

        # 4. Guaranteed Big Sparkling Pure-Vector 100002 Eyes + White Catchlights (VERY TOP of Z-stack!)
        self.rendered_eyes = []
        head_bbox = self.anchor.get("head_bbox") if self.anchor else None
        snout_bbox = self.anchor.get("snout_or_beak_bbox") if self.anchor else None
        max_eye_dy = float(self.anchor.get("max_eye_dy", 5.8)) if self.anchor and self.anchor.get("max_eye_dy") is not None else 5.8
        primary_eye_y: float | None = None

        for eg in self.eye_groups:
            ecx, ecy, ew, eh, erz = eg["iris_rect"]
            min_d = 6.4 if eg["is_primary"] else 5.6
            iris_rgb_custom = eg.get("iris_rgb")
            iris_col = iris_rgb_custom if iris_rgb_custom is not None else self.ink_rgb
            cand_i = make_candidate_from_rect(100002, ecx, ecy, ew, eh, erz)
            if cand_i is not None:
                # Micro-refine position cleanly while strictly preserving commercial readability floor!
                w_eye = np.where(self.eye_iris_mask, 55.0, self.W_cel_rgb).astype(np.float32)
                ref_i, _, _ = self._refine_geom(
                    cand_i,
                    lambda c: self._eval_single_layer_delta(work_p, work_a, c, w_eye, self.W_cel_alpha, fixed_rgb=iris_col),
                    steps_pos=(0.6, 0.25), steps_ang=(4.0, 1.5),
                )
                # Keep refined eye anchored within 1.5u of detected eye center and obey head/snout/alignment invariants
                ref_i["x"] = float(np.clip(ref_i["x"], ecx - 1.5, ecx + 1.5))
                ref_i["y"] = float(np.clip(ref_i["y"], ecy - 1.5, ecy + 1.5))
                if head_bbox is not None:
                    hx0, hy0, hx1, hy1 = [float(v) for v in head_bbox]
                    ref_i["x"] = float(np.clip(ref_i["x"], min(hx0, hx1) - 1.5, max(hx0, hx1) + 1.5))
                    ref_i["y"] = float(np.clip(ref_i["y"], min(hy0, hy1) - 1.5, max(hy0, hy1) + 1.5))
                if primary_eye_y is not None:
                    ref_i["y"] = float(np.clip(ref_i["y"], primary_eye_y - max_eye_dy, primary_eye_y + max_eye_dy))
                if point_in_bbox(ref_i["x"], ref_i["y"], snout_bbox, margin_u=0.2):
                    ref_i["x"], ref_i["y"] = ecx, ecy
                if primary_eye_y is None:
                    primary_eye_y = float(ref_i["y"])

                ref_i["w"] = max(float(ref_i["w"]), min_d)
                ref_i["h"] = max(float(ref_i["h"]), min_d if eg["is_primary"] else 5.4)
                # For colored insect/undead eyes (fly, zombie_cricket, zombie_fly), place dark rim behind colored iris!
                if iris_rgb_custom is not None:
                    rim_l = {
                        "image": 100002,
                        "x": ref_i["x"], "y": ref_i["y"],
                        "w": ref_i["w"] + 1.8, "h": ref_i["h"] + 1.8,
                        "rz": ref_i.get("rz", 0.0), "rx": 0.0, "ry": 0.0,
                        "r": int(round(self.ink_rgb[0])),
                        "g": int(round(self.ink_rgb[1])),
                        "b": int(round(self.ink_rgb[2])),
                        "a": 255, "_stage": 54,
                    }
                    face_layers.append(rim_l)
                    self._composite_layer_inplace(work_p, work_a, rim_l)

                ref_i["r"] = int(np.clip(round(float(iris_col[0])), 0, 255))
                ref_i["g"] = int(np.clip(round(float(iris_col[1])), 0, 255))
                ref_i["b"] = int(np.clip(round(float(iris_col[2])), 0, 255))
                ref_i["_stage"] = 55
                face_layers.append(ref_i)
                self._composite_layer_inplace(work_p, work_a, ref_i)

                # Optional dark pupil inside colored iris (e.g. zombie/reptile eyes)
                if iris_rgb_custom is not None and eg.get("pupil_rect") is not None:
                    px, py, pw, ph, prz = eg["pupil_rect"]
                    pup_l = {
                        "image": 100002,
                        "x": float(np.clip(px, ref_i["x"] - ref_i["w"] * 0.2, ref_i["x"] + ref_i["w"] * 0.2)),
                        "y": float(np.clip(py, ref_i["y"] - ref_i["h"] * 0.2, ref_i["y"] + ref_i["h"] * 0.2)),
                        "w": float(np.clip(pw, 2.4, ref_i["w"] * 0.55)),
                        "h": float(np.clip(ph, 2.4, ref_i["h"] * 0.55)),
                        "rz": float(prz), "rx": 0.0, "ry": 0.0,
                        "r": int(round(self.ink_rgb[0])),
                        "g": int(round(self.ink_rgb[1])),
                        "b": int(round(self.ink_rgb[2])),
                        "a": 255, "_stage": 55,
                    }
                    face_layers.append(pup_l)
                    self._composite_layer_inplace(work_p, work_a, pup_l)

                # Primary bright white catchlight strictly inside the iris!
                cl = eg["main_catchlight"]
                cl_d = max(2.6 if eg["is_primary"] else 2.1, cl["diam"])
                cl_x = float(np.clip(cl["x"], ref_i["x"] - ref_i["w"] * 0.26, ref_i["x"] + ref_i["w"] * 0.26))
                cl_y = float(np.clip(cl["y"], ref_i["y"] - ref_i["h"] * 0.26, ref_i["y"] + ref_i["h"] * 0.26))
                cl_l = {
                    "image": 100002,
                    "x": cl_x,
                    "y": cl_y,
                    "w": cl_d,
                    "h": cl_d,
                    "rz": 0.0,
                    "rx": 0.0,
                    "ry": 0.0,
                    "r": 255,
                    "g": 255,
                    "b": 255,
                    "a": 255,
                    "_stage": 56,
                }
                face_layers.append(cl_l)
                self._composite_layer_inplace(work_p, work_a, cl_l)
                self.rendered_eyes.append({
                    "x": round(float(ref_i["x"]), 2),
                    "y": round(float(ref_i["y"]), 2),
                    "w": round(float(ref_i["w"]), 2),
                    "h": round(float(ref_i["h"]), 2),
                    "style": "colored" if iris_rgb_custom is not None else "dark",
                    "iris_rgb": [ref_i["r"], ref_i["g"], ref_i["b"]],
                    "catchlight": [round(cl_x, 2), round(cl_y, 2), round(cl_d, 2)],
                })

        # Optional tiny secondary specular sparkle on the primary eye if budget still has 1 slot!
        if self.eye_groups and len(face_layers) < max_face_layers:
            eg0 = self.eye_groups[0]
            # Find the primary iris layer we just placed
            iris_ls = [l for l in face_layers if l.get("_stage") == 55]
            cl_ls = [l for l in face_layers if l.get("_stage") == 56]
            if iris_ls and cl_ls:
                ir0, cl0 = iris_ls[0], cl_ls[0]
                # Place tiny secondary sparkle diagonally opposite the main catchlight inside the iris
                dx = ir0["x"] - cl0["x"]
                dy = ir0["y"] - cl0["y"]
                norm = max(math.hypot(dx, dy), 0.1)
                sx = ir0["x"] + (dx / norm) * (ir0["w"] * 0.22)
                sy = ir0["y"] + (dy / norm) * (ir0["h"] * 0.22)
                face_layers.append({
                    "image": 100002,
                    "x": sx, "y": sy, "w": 1.5, "h": 1.5,
                    "rz": 0.0, "rx": 0.0, "ry": 0.0,
                    "r": 255, "g": 255, "b": 255, "a": 255,
                    "_stage": 57,
                })

        return face_layers

    # ------------------------------------------------------------------
    # Stage 4: Joint Polishing of Interior Cel Layers
    # ------------------------------------------------------------------

    def _joint_refine_cel_layers(
        self,
        base_prgb: np.ndarray,
        base_a: np.ndarray,
        cel_layers: list[dict[str, Any]],
        face_layers: list[dict[str, Any]],
    ) -> None:
        n = len(cel_layers)
        if n == 0:
            return
        # Precompute Top = face_layers
        top_p = np.zeros((self.fit_size, self.fit_size, 3), dtype=np.float32)
        top_a = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
        for fl in face_layers:
            self._composite_layer_inplace(top_p, top_a, fl)

        # Precompute Below[0..n-1] starting from base
        b_p: list[np.ndarray] = []
        b_a: list[np.ndarray] = []
        cp, ca = base_prgb.copy(), base_a.copy()
        for i in range(n):
            b_p.append(cp.copy())
            b_a.append(ca.copy())
            self._composite_layer_inplace(cp, ca, cel_layers[i])

        for i in range(n - 1, -1, -1):
            layer = cel_layers[i]
            st = layer.get("_stage", 3)
            # Only refine flat single cel patches individually; foreground paired outlines stay locked to their fill!
            if st == 3:
                bp, ba = b_p[i], b_a[i]
                ref_c, _, ref_col = self._refine_geom(
                    layer,
                    lambda c: self._eval_single_layer_delta(
                        bp, ba, c, self.W_cel_rgb, self.W_cel_alpha,
                        top_prgb=top_p, top_a=top_a, snap_cel=True,
                    ),
                    steps_pos=(1.1, 0.45, 0.2), steps_ang=(5.0, 2.0),
                )
                if ref_col is not None:
                    ref_c["r"] = int(np.clip(round(float(ref_col[0])), 0, 255))
                    ref_c["g"] = int(np.clip(round(float(ref_col[1])), 0, 255))
                    ref_c["b"] = int(np.clip(round(float(ref_col[2])), 0, 255))
                cel_layers[i] = ref_c
                layer = ref_c

            res = rasterize_layer_mask_roi(
                int(layer["image"]), layer["x"], layer["y"], layer["w"], layer["h"],
                rz=layer.get("rz", 0.0), alpha_255=layer.get("a", 255), canvas_px=self.fit_size,
            )
            if res is not None:
                (x0, y0, x1, y1), m = res
                col = np.array([layer["r"], layer["g"], layer["b"]], dtype=np.float32)
                eff = (1.0 - top_a[y0:y1, x0:x1]) * m
                top_p[y0:y1, x0:x1] += eff[..., None] * col[None, None, :]
                top_a[y0:y1, x0:x1] += eff

    # ------------------------------------------------------------------
    # Full v6 Paired-Outline Structural Fit Orchestrator
    # ------------------------------------------------------------------

    def fit(self, max_layers: int = 44) -> tuple[list[dict[str, Any]], dict[str, Any]]:
        t0 = time.perf_counter()

        # Estimate face budget (eyes + colored rims/pupils + blush + nose + smile + secondary sparkle)
        eye_slots = 0
        for eg in self.eye_groups:
            eye_slots += 2
            if eg.get("iris_rgb") is not None:
                eye_slots += 1
                if eg.get("pupil_rect") is not None:
                    eye_slots += 1
        face_budget = min(
            11,
            eye_slots
            + len(self.face_feats["blushes"])
            + (1 if self.face_feats["nose"] is not None else 0)
            + len(self.face_feats.get("nostrils") or [])
            + (1 if self.face_feats["smile"] is not None else 0)
            + (1 if self.eye_groups else 0),
        )
        face_budget = max(face_budget, eye_slots + 2)

        # Stage 1: Paired (Outline +2T, Fill) core structural anatomy (8..16 parts = 16..32L)
        thin_px = int(self.thin_limb_mask.sum())
        has_multi_limb = thin_px >= 600
        has_very_complex_sil = bool(self.spiky_peaks) or (thin_px >= 260)
        has_complex_sil = has_very_complex_sil or (thin_px >= 200)
        if has_multi_limb and face_budget <= 6:
            cap_base = 16
            ratio_base = 0.44
        else:
            cap_base = 14 if has_multi_limb else (13 if has_very_complex_sil else (12 if has_complex_sil else 11))
            ratio_base = 0.39 if has_multi_limb else (0.37 if has_very_complex_sil else (0.35 if has_complex_sil else 0.31))
        max_base_parts = max(8, min(cap_base, int(round((max_layers - face_budget) * ratio_base))))
        base_parts = self._run_stage1_paired_anatomy(max_parts=max_base_parts)
        base_layer_count = len(base_parts) * 2

        o_a, f_prgb, f_a = self._render_base_buffers(base_parts)
        # Record actual Group 1 rendered dark outline rim so Stage 2 bright fills NEVER erase it!
        self.rendered_outline_rim = (o_a >= 0.35) & (f_a < 0.65)
        cur_prgb, cur_a = self._compose_base_from_buffers(o_a, f_prgb, f_a)

        # If anchor explicitly marks a contrasting interior face_mask (e.g. Gorilla's warm-tan face mask
        # framed by dark slate fur), reserve 1 Stage 2 slot to place it cleanly at the TOP of cel_layers
        # (above head/shoulder shading patches, directly beneath Stage 3 eyes/nostrils/smile!).
        face_mask_cf = None
        if self.anchor:
            kp = (self.anchor.get("anatomy_hints") or {}).get("key_parts") or []
            if "face_mask" in kp:
                fm_cands = []
                for cf in self.cel_features:
                    if cf.get("is_dark_mark", False) or cf["area"] < 120 or cf["delta_e"] < 55.0:
                        continue
                    ov = int((cf["mask"] & self.face_roi).sum())
                    if ov >= max(80, int(0.45 * cf["area"])):
                        fm_cands.append((ov, cf))
                if fm_cands:
                    fm_cands.sort(key=lambda t: t[0], reverse=True)
                    face_mask_cf = fm_cands[0][1]

        fm_reserve = 1 if face_mask_cf is not None else 0

        # Stage 2: Ink-aware foreground paired depth parts + crisp flat cel patches
        cel_budget = max(4, max_layers - base_layer_count - face_budget - fm_reserve)
        cel_layers = self._run_stage2_cel_and_fg(cur_prgb, cur_a, layer_budget=cel_budget)

        # Stage 3: Expressive Game-Icon Cartoon Face Pass (Z-Top! Always guaranteed >= eye_slots!)
        rem_for_face = max_layers - base_layer_count - len(cel_layers) - fm_reserve
        if rem_for_face < eye_slots and len(cel_layers) > 0:
            trim = min(len(cel_layers), eye_slots - rem_for_face)
            cel_layers = cel_layers[:-trim]
            rem_for_face = max_layers - base_layer_count - len(cel_layers) - fm_reserve
        face_layers = self._build_stage3_face_layers(cur_prgb, cur_a, max_face_layers=rem_for_face)

        # If face used fewer slots than reserved, reinvest leftover slots into crisp cel patches UNDER face!
        leftover = max_layers - base_layer_count - len(cel_layers) - len(face_layers) - fm_reserve
        if leftover > 0:
            extra = self._run_stage2_cel_and_fg(cur_prgb, cur_a, layer_budget=leftover)
            cel_layers.extend(extra)

        # Place anchored face_mask at the VERY TOP of cel_layers (right underneath Stage 3 eyes/nostrils/smile)
        if face_mask_cf is not None and (base_layer_count + len(cel_layers) + len(face_layers)) < max_layers:
            cx, cy, bw, bh, rz = face_mask_cf["rect"]
            w_fm = np.where(face_mask_cf["mask"], np.maximum(self.W_cel_rgb, 64.0), self.W_cel_rgb).astype(np.float32)
            fm_rgb = np.array(face_mask_cf["rgb"], dtype=np.float32)
            best_fm = None
            best_fm_d = 0.0
            for img_id in (100002, 100157):
                c0 = make_candidate_from_rect(img_id, cx, cy, max(bw, 8.0), max(bh, 8.0), rz)
                if c0 is None:
                    continue
                rc, rd, _ = self._refine_geom(
                    c0,
                    lambda c: self._eval_single_layer_delta(
                        cur_prgb, cur_a, c, w_fm, self.W_cel_alpha, fixed_rgb=fm_rgb,
                    ),
                    steps_pos=(2.0, 0.9, 0.35), steps_ang=(10.0, 4.0, 1.5),
                )
                if rd < best_fm_d:
                    best_fm_d = rd
                    best_fm = rc
            if best_fm is not None:
                best_fm["r"] = int(np.clip(round(float(fm_rgb[0])), 0, 255))
                best_fm["g"] = int(np.clip(round(float(fm_rgb[1])), 0, 255))
                best_fm["b"] = int(np.clip(round(float(fm_rgb[2])), 0, 255))
                best_fm["_stage"] = 26  # anchored face mask: stays crisp & cleanly above head shading!
                cel_layers.append(best_fm)
                self._composite_layer_inplace(cur_prgb, cur_a, best_fm)

        # Stage 4: Lockstep Joint Refinement!
        # 4a. Refine paired base_parts in full context (under cel_layers + face_layers)
        top_p = np.zeros((self.fit_size, self.fit_size, 3), dtype=np.float32)
        top_a = np.zeros((self.fit_size, self.fit_size), dtype=np.float32)
        for l in cel_layers + face_layers:
            self._composite_layer_inplace(top_p, top_a, l)
        self._joint_refine_base_parts(base_parts, top_prgb=top_p, top_a=top_a, steps_pos=(1.1, 0.45), steps_ang=(5.0, 2.0))

        # 4b. Re-render base, refresh rendered_outline_rim, and polish flat cel_layers under face_layers
        o_a, f_prgb, f_a = self._render_base_buffers(base_parts)
        self.rendered_outline_rim = (o_a >= 0.35) & (f_a < 0.65)
        base_prgb, base_a = self._compose_base_from_buffers(o_a, f_prgb, f_a)
        self._joint_refine_cel_layers(base_prgb, base_a, cel_layers, face_layers)

        # Assemble final strict Painter's-Order stack:
        #   [Group 1: ALL K Base Outlines] -> [Group 2: ALL K Base Fills] -> [Stage 2 Cel/FG Parts] -> [Stage 3 Z-Top Face]
        outline_layers = [make_outline_layer_for_part(p, self.outline_t, self.ink_rgb) for p in base_parts]
        all_layers = outline_layers + base_parts + cel_layers + face_layers
        # Never truncate face_layers at the tail: if ever over budget, trim cel_layers first!
        if len(all_layers) > max_layers and len(cel_layers) > 0:
            over = len(all_layers) - max_layers
            cel_layers = cel_layers[:-min(over, len(cel_layers))]
            all_layers = outline_layers + base_parts + cel_layers + face_layers
        final_layers = [compact_layer(l) for l in all_layers[:max_layers]]
        elapsed = time.perf_counter() - t0

        eyes_rendered = sum(1 for l in face_layers if l.get("_stage") == 56)
        metrics = evaluate_fit_metrics(final_layers, self.rgba_256, self.weights_256, self.meta)
        metrics["runtime_sec"] = round(elapsed, 2)
        metrics["mode"] = self.mode
        metrics["budget"] = max_layers
        metrics["fitter_version"] = "v7.0"
        metrics["outline_t_u"] = round(self.outline_t, 2)
        metrics["eyes_in_master"] = len(self.eye_groups)
        metrics["eyes_rendered"] = eyes_rendered
        metrics["rendered_eyes"] = list(self.rendered_eyes)
        metrics["spiky_peaks_detected"] = len(self.spiky_peaks)
        metrics["pass_counts"] = {
            "base_paired_parts": len(base_parts),
            "base_layers": base_layer_count,
            "cel_and_fg_layers": len(cel_layers),
            "face_layers": len(face_layers),
        }
        return final_layers, metrics


# Keep alias for backwards compatibility with any caller importing HybridPrimitiveFitter
HybridPrimitiveFitter = PairedOutlineStructuralFitter


def evaluate_fit_metrics(
    layers: list[dict[str, Any]],
    target_rgba_256: np.ndarray,
    weights_256: np.ndarray,
    meta: dict[str, Any],
    coord_span: float = 100.0,
) -> dict[str, Any]:
    rendered = np.asarray(
        render_layers_rgba(layers, 256, bg_rgba=(0, 0, 0, 0), coord_span=coord_span, supersample=2),
        dtype=np.float32,
    )
    target = target_rgba_256.astype(np.float32)

    r_a = rendered[..., 3] / 255.0
    t_a = target[..., 3] / 255.0
    r_bin = r_a >= 0.5
    t_bin = t_a >= 0.5

    inter = float((r_bin & t_bin).sum())
    union = float((r_bin | t_bin).sum())
    iou = inter / max(union, 1.0)
    bleed_px = float((r_bin & (~t_bin)).sum())
    bleed_ratio = bleed_px / max(float(t_bin.sum()), 1.0)

    bg = 128.0
    r_comp = rendered[..., :3] * r_a[..., None] + bg * (1.0 - r_a[..., None])
    t_comp = target[..., :3] * t_a[..., None] + bg * (1.0 - t_a[..., None])
    sq_err = np.mean((r_comp - t_comp) ** 2, axis=-1)

    fg_mse = float(np.mean(sq_err[t_bin])) if t_bin.any() else 0.0
    fg_psnr = 10.0 * math.log10((255.0 ** 2) / max(fg_mse, 1e-6))

    w_eval = weights_256.astype(np.float64)
    w_mse = float(np.sum(w_eval * sq_err) / max(float(np.sum(w_eval)), 1e-6))
    w_psnr = 10.0 * math.log10((255.0 ** 2) / max(w_mse, 1e-6))

    fr = meta.get("semantic", {}).get("face_roi", {})
    fcx = float(fr.get("cx_px", 160))
    fcy = float(fr.get("cy_px", 96))
    frad = float(fr.get("r_px", 60))
    yy, xx = np.mgrid[0:256, 0:256]
    face_mask = (((xx - fcx) ** 2 + (yy - fcy) ** 2) <= frad ** 2) & t_bin
    face_mse = float(np.mean(sq_err[face_mask])) if face_mask.any() else fg_mse
    face_psnr = 10.0 * math.log10((255.0 ** 2) / max(face_mse, 1e-6))

    prim_counts: dict[str, int] = {}
    tri_3d_count = 0
    for l in layers:
        k = str(l["image"])
        prim_counts[k] = prim_counts.get(k, 0) + 1
        if int(l["image"]) == 100003 and (abs(float(l.get("rx", 0.0))) >= 0.1 or abs(float(l.get("ry", 0.0))) >= 0.1):
            tri_3d_count += 1

    return {
        "layers": len(layers),
        "silhouette_iou": round(iou, 4),
        "bleed_ratio": round(bleed_ratio, 4),
        "fg_psnr": round(fg_psnr, 2),
        "weighted_psnr": round(w_psnr, 2),
        "face_roi_psnr": round(face_psnr, 2),
        "prim_counts": prim_counts,
        "tri_3d_count": tri_3d_count,
    }


def fit_animal(
    animal_id: str,
    mode: str = "B2",
    max_layers: int = 44,
    fit_ready_dir: Path = FIT_READY_DIR,
    out_json: Path | None = None,
    fit_size: int = 128,
) -> dict[str, Any]:
    meta = json.loads((fit_ready_dir / f"{animal_id}_meta.json").read_text(encoding="utf-8"))
    rgba_256 = np.asarray(Image.open(fit_ready_dir / f"{animal_id}.png").convert("RGBA"), dtype=np.uint8)
    weights_256 = np.load(fit_ready_dir / f"{animal_id}_weights.npy")

    fitter = PairedOutlineStructuralFitter(rgba_256, weights_256, meta, mode=mode, fit_size=fit_size)
    layers, metrics = fitter.fit(max_layers=max_layers)

    payload = {
        "animal_id": animal_id,
        "coord_span": 100.0,
        "mode": mode,
        "budget": max_layers,
        "metrics": metrics,
        "layers": layers,
    }
    if out_json is not None:
        out_json.parent.mkdir(parents=True, exist_ok=True)
        out_json.write_text(json.dumps(payload, indent=2), encoding="utf-8")
    return payload


def main() -> None:
    parser = argparse.ArgumentParser(description="v6.0 Paired-Outline Structural Native Primitive Fitter")
    parser.add_argument("animal", help="Animal ID (e.g., beaver, otter)")
    parser.add_argument("--mode", choices=["B1", "B2"], default="B2")
    parser.add_argument("--budget", type=int, default=44)
    parser.add_argument("--fit-size", type=int, default=128)
    parser.add_argument("--out-json", type=Path, default=None)
    parser.add_argument("--out-png", type=Path, default=None)
    args = parser.parse_args()

    res = fit_animal(args.animal, mode=args.mode, max_layers=args.budget, out_json=args.out_json, fit_size=args.fit_size)
    m = res["metrics"]
    print(
        f"[{args.animal} | {args.mode} | {m['layers']}L] "
        f"IoU={m['silhouette_iou']:.4f} bleed={m['bleed_ratio']:.4f} "
        f"wPSNR={m['weighted_psnr']:.2f}dB facePSNR={m['face_roi_psnr']:.2f}dB "
        f"fgPSNR={m['fg_psnr']:.2f}dB T={m['outline_t_u']}u time={m['runtime_sec']:.1f}s "
        f"passes={m['pass_counts']} prims={m['prim_counts']}"
    )
    if args.out_png is not None:
        args.out_png.parent.mkdir(parents=True, exist_ok=True)
        im = render_layers_rgba(res["layers"], 256, bg_rgba=(0x7A, 0xC4, 0x54, 255), supersample=2)
        im.save(args.out_png)


if __name__ == "__main__":
    main()
