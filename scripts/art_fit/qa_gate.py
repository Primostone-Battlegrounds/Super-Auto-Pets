#!/usr/bin/env python3
"""
Independent Semantic-Anchor-Aware Art QA Auditor & Hard Export Gate (A8).

Used by:
  - `scripts/art_fit/batch_fit.py` (post-fit audit; never marks failed assets as PASS)
  - `scripts/emit-v5-lua.py` (hard export gate refusing any asset with `qa_pass != true`)
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any

import cv2
import numpy as np

from anchors import parse_hex_rgb, point_in_bbox, visible_eye_bounds, world_to_px
from primitives import render_layers_rgba

VERIFIED_PRIMITIVES: frozenset[int] = frozenset({
    100001, 100002, 100003, 100004, 100005, 100006,
    100103, 100157, 100181, 100182, 100186,
    106025, 106026, 106055, 106056, 106081, 106084,
})

EYE_EXEMPT_IDS: frozenset[str] = frozenset({"bus"})


def _count_significant_components(fg_mask: np.ndarray, min_area: int = 16) -> int:
    num_c, _, stats_c, _ = cv2.connectedComponentsWithStats(fg_mask.astype(np.uint8), connectivity=8)
    count = 0
    for ci in range(1, num_c):
        if int(stats_c[ci, cv2.CC_STAT_AREA]) >= min_area:
            count += 1
    return count


def run_qa_audit(
    animal_id: str,
    kind: str,
    layers: list[dict[str, Any]],
    metrics: dict[str, Any],
    rgba_256: np.ndarray,
    meta: dict[str, Any],
    eye_groups: list[dict[str, Any]],
    anchor: dict[str, Any] | None = None,
    budget: int = 44,
) -> dict[str, Any]:
    """
    Independent QA audit validating rendered portrait against Master Artwork AND semantic anchors.
    """
    anchor = anchor if anchor is not None else meta.get("anchor")
    flags: list[str] = []

    # 0. Budget, Primitive Allowlist & Metric Consistency
    if not layers or len(layers) > budget:
        flags.append("LAYER_BUDGET_EXCEEDED")
    bad_prims = [int(l["image"]) for l in layers if int(l.get("image", -1)) not in VERIFIED_PRIMITIVES]
    if bad_prims:
        flags.append("INVALID_PRIMITIVE")
    if int(metrics.get("layers", -1)) != len(layers):
        flags.append("METRIC_CONSISTENCY")

    rendered_256 = np.asarray(
        render_layers_rgba(layers, 256, bg_rgba=(0, 0, 0, 0), coord_span=100.0, supersample=2),
        dtype=np.uint8,
    )
    t_rgb = rgba_256[..., :3]
    t_fg = rgba_256[..., 3] >= 128
    r_rgb = rendered_256[..., :3]
    r_fg = rendered_256[..., 3] >= 128

    t_hsv = cv2.cvtColor(t_rgb, cv2.COLOR_RGB2HSV)
    r_hsv = cv2.cvtColor(r_rgb, cv2.COLOR_RGB2HSV)
    t_lab = cv2.cvtColor(t_rgb, cv2.COLOR_RGB2LAB).astype(np.float32)
    r_lab = cv2.cvtColor(r_rgb, cv2.COLOR_RGB2LAB).astype(np.float32)

    dist_in = cv2.distanceTransform(t_fg.astype(np.uint8), cv2.DIST_L2, 5)
    eye_mask = np.zeros((256, 256), dtype=bool)
    for eg in eye_groups:
        eye_mask |= eg["iris_mask_256"]
    eye_dil = cv2.dilate(eye_mask.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0

    # 1. Independent Eye Audit (presence, head ROI, snout non-misclassification, colored style, alignment)
    rendered_eyes: list[dict[str, Any]] = list(metrics.get("rendered_eyes") or [])
    if not rendered_eyes and eye_groups:
        for eg in eye_groups:
            ecx, ecy, ew, eh, _ = eg["iris_rect"]
            rendered_eyes.append({
                "x": float(ecx),
                "y": float(ecy),
                "w": float(ew),
                "h": float(eh),
                "style": "colored" if eg.get("iris_rgb") is not None else "dark",
                "iris_rgb": [int(round(v)) for v in eg["iris_rgb"]] if eg.get("iris_rgb") is not None else None,
            })

    eyes_in_master = int(metrics.get("eyes_in_master", len(eye_groups)))
    eyes_rendered = int(metrics.get("eyes_rendered", len(rendered_eyes)))

    # Verify bright catchlights are actually visible on rendered_256 at each rendered eye
    eyes_visible_glints = 0
    for re_item in rendered_eyes:
        ecx, ecy = float(re_item["x"]), float(re_item["y"])
        ew, eh = float(re_item.get("w", 6.5)), float(re_item.get("h", 6.5))
        px_f, py_f = world_to_px(ecx, ecy, 256)
        px = int(np.clip(round(px_f), 0, 255))
        py = int(np.clip(round(py_f), 0, 255))
        rad = max(6, int(round(max(ew, eh) * 2.56 * 0.65)))
        y0, y1 = max(0, py - rad), min(256, py + rad + 1)
        x0, x1 = max(0, px - rad), min(256, px + rad + 1)
        patch_v = r_hsv[y0:y1, x0:x1, 2]
        patch_s = r_hsv[y0:y1, x0:x1, 1]
        if int(((patch_v >= 220) & (patch_s <= 50)).sum()) >= 4:
            eyes_visible_glints += 1

    eye_exempt = (kind not in ("pet", "token")) or (animal_id in EYE_EXEMPT_IDS)
    head_bbox = anchor.get("head_bbox") if anchor else None
    snout_bbox = anchor.get("snout_or_beak_bbox") if anchor else None
    min_eyes_cfg, max_eyes_cfg = visible_eye_bounds(anchor)
    eye_style_cfg = str(anchor.get("eye_style", "")).strip().lower() if anchor and anchor.get("eye_style") else None
    eye_color_hex = anchor.get("eye_color_hex") if anchor else None
    max_eye_dy = float(anchor.get("max_eye_dy", 6.5)) if anchor and anchor.get("max_eye_dy") is not None else 6.5

    if not eye_exempt:
        if min_eyes_cfg is not None:
            if eyes_rendered < min_eyes_cfg or eyes_visible_glints < min_eyes_cfg:
                flags.append("MISSING_EYE")
            if max_eyes_cfg is not None and eyes_rendered > max_eyes_cfg:
                flags.append("EYE_COUNT_MISMATCH")
        else:
            if eyes_rendered == 0 or eyes_rendered < eyes_in_master or eyes_visible_glints < eyes_in_master:
                flags.append("MISSING_EYE")

        # Check head ROI containment & snout non-misclassification
        ys_fg, xs_fg = np.where(t_fg)
        fg_x0 = float(xs_fg.min()) if len(xs_fg) else 0.0
        fg_w = max(1.0, float(xs_fg.max()) - fg_x0) if len(xs_fg) else 256.0
        fg_y0 = float(ys_fg.min()) if len(ys_fg) else 0.0
        fg_h = max(1.0, float(ys_fg.max()) - fg_y0) if len(ys_fg) else 256.0

        for re_item in rendered_eyes:
            ex, ey = float(re_item["x"]), float(re_item["y"])
            if head_bbox is not None:
                if not point_in_bbox(ex, ey, head_bbox, margin_u=3.0):
                    if "EYE_OUTSIDE_HEAD_ROI" not in flags:
                        flags.append("EYE_OUTSIDE_HEAD_ROI")
            else:
                px_e, py_e = world_to_px(ex, ey, 256)
                if px_e < fg_x0 + 0.30 * fg_w or py_e > fg_y0 + 0.80 * fg_h:
                    if "EYE_OUTSIDE_HEAD_ROI" not in flags:
                        flags.append("EYE_OUTSIDE_HEAD_ROI")
            if snout_bbox is not None and point_in_bbox(ex, ey, snout_bbox, margin_u=0.5):
                if "SNOUT_MISCLASSIFIED_AS_EYE" not in flags:
                    flags.append("SNOUT_MISCLASSIFIED_AS_EYE")

        # Check colored eye preservation directly in rendered_256 pixels
        if eye_style_cfg == "colored" and rendered_eyes:
            colored_verified = 0
            target_lab = None
            if eye_color_hex:
                tr, tg, tb = parse_hex_rgb(str(eye_color_hex))
                target_lab = cv2.cvtColor(np.array([[[tr, tg, tb]]], dtype=np.uint8), cv2.COLOR_RGB2LAB).reshape(3).astype(np.float32)
            for re_item in rendered_eyes:
                if re_item.get("style") != "colored":
                    continue
                ex, ey = float(re_item["x"]), float(re_item["y"])
                ew, eh = float(re_item.get("w", 7.0)), float(re_item.get("h", 7.0))
                px_f, py_f = world_to_px(ex, ey, 256)
                px = int(np.clip(round(px_f), 0, 255))
                py = int(np.clip(round(py_f), 0, 255))
                rad = max(6, int(round(max(ew, eh) * 2.56 * 0.65)))
                y0, y1 = max(0, py - rad), min(256, py + rad + 1)
                x0, x1 = max(0, px - rad), min(256, px + rad + 1)
                if target_lab is not None:
                    patch_lab = r_lab[y0:y1, x0:x1]
                    de = np.linalg.norm(patch_lab - target_lab[None, None, :], axis=-1)
                    if int((de <= 52.0).sum()) >= 12:
                        colored_verified += 1
                else:
                    patch_s = r_hsv[y0:y1, x0:x1, 1]
                    patch_v = r_hsv[y0:y1, x0:x1, 2]
                    if int(((patch_s >= 65) & (patch_v >= 85)).sum()) >= 12:
                        colored_verified += 1
            if colored_verified < max(1, min_eyes_cfg or 1):
                flags.append("EYE_STYLE_MISMATCH")

        # Check 2-eye vertical alignment
        if len(rendered_eyes) >= 2:
            dy_eyes = abs(float(rendered_eyes[0]["y"]) - float(rendered_eyes[1]["y"]))
            if dy_eyes > max_eye_dy + 0.5:
                flags.append("EYE_VERTICAL_MISALIGNMENT")

    # 2. Limb / Silhouette Connectivity Audit (catches floating detached paws/feet/tail tips!)
    master_cc = _count_significant_components(t_fg, min_area=16)
    rendered_cc = _count_significant_components(r_fg, min_area=16)
    if rendered_cc > max(1, master_cc):
        flags.append("DISCONNECTED_LIMB")

    # 2b. Independent Thin-Appendage Silhouette Recall Audit (catches potato-collapsed antennae/legs/tails!)
    k_thin = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25))
    t_core = cv2.morphologyEx(t_fg.astype(np.uint8), cv2.MORPH_OPEN, k_thin)
    thin_raw = t_fg & (t_core == 0)
    num_th, lbl_th, stats_th, _ = cv2.connectedComponentsWithStats(thin_raw.astype(np.uint8), connectivity=8)
    sig_thin = np.zeros((256, 256), dtype=bool)
    for thi in range(1, num_th):
        if int(stats_th[thi, cv2.CC_STAT_AREA]) >= 80:
            sig_thin |= (lbl_th == thi)
    sig_thin_px = int(sig_thin.sum())
    thin_appendage_recall = 1.0
    if sig_thin_px >= 800:
        r_fg_dil = cv2.dilate(r_fg.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
        thin_appendage_recall = float((sig_thin & r_fg_dil).sum()) / float(sig_thin_px)
        if thin_appendage_recall < 0.74:
            flags.append("THIN_APPENDAGE_COLLAPSE")

    # 3. Bright Feature Audit (white & warm-ivory teeth, tusks, stripes, paws, bellies: >=50px)
    bright_t = t_fg & (~eye_dil) & (dist_in > 3.0) & (t_hsv[..., 2] >= 210) & (t_hsv[..., 1] <= 55)
    num_b, lbl_b, stats_b, _ = cv2.connectedComponentsWithStats(bright_t.astype(np.uint8), connectivity=8)
    bright_sig = np.zeros((256, 256), dtype=bool)
    for bi in range(1, num_b):
        if int(stats_b[bi, cv2.CC_STAT_AREA]) >= 50:
            bright_sig |= (lbl_b == bi)
    bright_px = int(bright_sig.sum())
    bright_recall = 1.0
    if bright_px >= 50:
        bright_r = r_fg & (r_hsv[..., 2] >= 185) & (r_hsv[..., 1] <= 85)
        bright_r_dil = cv2.dilate(bright_r.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        bright_recall = float((bright_sig & bright_r_dil).sum()) / float(bright_px)
        if bright_recall < 0.40:
            flags.append("MISSING_BRIGHT_FEATURE")

    # 4. High-Contrast Signature Spots/Markings Audit (spots, stripes, beaks, shells)
    pal = np.array(meta["palette_rgb"], dtype=np.float32)
    ink = np.array(meta["outline_ink_rgb"], dtype=np.float32)
    ink_idx = int(np.argmin(np.sum((pal - ink[None, :]) ** 2, axis=-1)))
    t_rgb_f = t_rgb.astype(np.float32)
    dists = np.sum((t_rgb_f[..., None, :] - pal[None, None, :, :]) ** 2, axis=-1)
    lbl_map = np.argmin(dists, axis=-1)
    inner_fg = t_fg & (dist_in > 4.0) & (~eye_dil)
    non_ink_counts = [int((inner_fg & (lbl_map == p)).sum()) if p != ink_idx else 0 for p in range(len(pal))]
    dom_idx = int(np.argmax(non_ink_counts))
    pal_u8 = np.clip(np.round(pal), 0, 255).astype(np.uint8).reshape(1, -1, 3)
    pal_lab = cv2.cvtColor(pal_u8, cv2.COLOR_RGB2LAB).reshape(-1, 3).astype(np.float32)
    dom_lab = pal_lab[dom_idx]

    sig_mask = np.zeros((256, 256), dtype=bool)
    for p_idx in range(len(pal)):
        if p_idx == ink_idx or p_idx == dom_idx:
            continue
        if float(np.linalg.norm(pal_lab[p_idx] - dom_lab)) < 28.0:
            continue
        pm = inner_fg & (lbl_map == p_idx)
        num_p, lbl_p, stats_p, _ = cv2.connectedComponentsWithStats(pm.astype(np.uint8), connectivity=8)
        for ci in range(1, num_p):
            if int(stats_p[ci, cv2.CC_STAT_AREA]) >= 25:
                sig_mask |= (lbl_p == ci)

    sig_px = int(sig_mask.sum())
    sig_recall = 1.0
    if sig_px >= 40:
        de_to_target = np.linalg.norm(r_lab - t_lab, axis=-1)
        de_to_dom = np.linalg.norm(r_lab - dom_lab[None, None, :], axis=-1)
        matched = r_fg & ((de_to_target <= 36.0) | (de_to_target < de_to_dom * 0.85))
        sig_recall = float((sig_mask & matched).sum()) / float(sig_px)
        if sig_recall < 0.45:
            flags.append("MISSING_SIGNATURE_SPOTS")

    # 5. Thin Limbs / Silhouette / Face Fidelity Audit
    iou = float(metrics["silhouette_iou"])
    bleed = float(metrics["bleed_ratio"])
    face_psnr = float(metrics["face_roi_psnr"])
    if iou < 0.91 or bleed > 0.025 or face_psnr < 11.5:
        flags.append("BROKEN_THIN_LIMBS")

    return {
        "eyes_in_master": eyes_in_master,
        "eyes_rendered": eyes_rendered,
        "eyes_visible_glints": eyes_visible_glints,
        "rendered_components": rendered_cc,
        "master_components": master_cc,
        "thin_appendage_px": sig_thin_px,
        "thin_appendage_recall": round(thin_appendage_recall, 4),
        "bright_feature_px": bright_px,
        "bright_feature_recall": round(bright_recall, 4),
        "signature_spots_px": sig_px,
        "signature_spots_recall": round(sig_recall, 4),
        "anchor_checked": anchor is not None,
        "qa_flags": flags,
        "qa_pass": len(flags) == 0,
    }


def validate_export_gate(
    payload: dict[str, Any],
    manifest: dict[str, Any] | None = None,
    budget: int = 44,
) -> tuple[bool, list[str]]:
    """
    Hard export gate enforced by `scripts/emit-v5-lua.py`.
    Refuses any fitted JSON where QA failed, QA audit is missing, layers exceed budget,
    unverified primitives appear, or manifest explicitly marks the asset failed/rejected.
    """
    reasons: list[str] = []
    animal_id = str(payload.get("animal_id", "")).strip()
    if not animal_id:
        reasons.append("missing animal_id")
    layers = payload.get("layers")
    if not isinstance(layers, list) or len(layers) == 0:
        reasons.append("missing or empty layers")
    else:
        if len(layers) > budget:
            reasons.append(f"layer count {len(layers)} exceeds budget {budget}")
        for idx, l in enumerate(layers):
            img = int(l.get("image", -1))
            if img not in VERIFIED_PRIMITIVES:
                reasons.append(f"layer[{idx}] uses unverified primitive {img}")

    metrics = payload.get("metrics") if isinstance(payload.get("metrics"), dict) else {}
    qa_audit = metrics.get("qa_audit") if isinstance(metrics.get("qa_audit"), dict) else None
    if qa_audit is None:
        reasons.append("missing metrics.qa_audit (unverified asset cannot be exported)")
    else:
        if qa_audit.get("qa_pass") is not True:
            qflags = qa_audit.get("qa_flags") or ["unknown_qa_failure"]
            reasons.append(f"qa_audit.qa_pass is not true (flags={qflags})")
        elif qa_audit.get("qa_flags"):
            reasons.append(f"qa_audit.qa_flags non-empty despite qa_pass=true: {qa_audit['qa_flags']}")

    if "qa_pass" in payload and payload["qa_pass"] is not True:
        reasons.append("top-level qa_pass is not true")

    if manifest and isinstance(manifest.get("assets"), dict) and animal_id:
        assets = manifest["assets"]
        for key in (f"pet.{animal_id}", f"token.{animal_id}", animal_id):
            entry = assets.get(key)
            if isinstance(entry, dict):
                if entry.get("qa_pass") is False:
                    reasons.append(f"manifest[{key}].qa_pass is false")
                rev = str(entry.get("review_status", "")).strip().lower()
                if rev in ("rejected", "qa_failed", "failed"):
                    reasons.append(f"manifest[{key}].review_status is {rev!r}")
                break

    return (len(reasons) == 0), reasons


def load_manifest_if_exists(manifest_path: Path | None) -> dict[str, Any] | None:
    if manifest_path is None or not manifest_path.is_file():
        return None
    return json.loads(manifest_path.read_text(encoding="utf-8"))
