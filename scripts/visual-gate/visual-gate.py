#!/usr/bin/env python3
"""
Stage 0 Dual-Axis Visual Gate for BtnBattle (结束回合).

Axis 1 — Target-Zone Anatomy, Color (CIEDE2000), Flatness, WCAG Contrast, Typography/Icon,
         States (Hover lift / Pressed dim), Mobile 720p parity, Click & Hitbox alignment, Resource Budget.
Axis 2 — Protected Non-Target Zone Regression (pixel-for-pixel diff vs Baseline rendered with
         identical scripts/visual-gate/sim-capture.mjs across all pixels outside BtnBattle ROI).

STRICT RULE: Never weaken tolerances from docs/specs/visual-targets/btn-battle-1080p.json.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw


def sha256_file(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def rgb_to_hex(rgb) -> str:
    return "#{:02X}{:02X}{:02X}".format(int(round(rgb[0])), int(round(rgb[1])), int(round(rgb[2])))


def srgb_to_lab(rgb):
    r, g, b = [c / 255.0 for c in rgb]

    def lin(u):
        return u / 12.92 if u <= 0.04045 else ((u + 0.055) / 1.055) ** 2.4

    rl, gl, bl = lin(r), lin(g), lin(b)
    x = (rl * 0.4124564 + gl * 0.3575761 + bl * 0.1804375) / 0.95047
    y = (rl * 0.2126729 + gl * 0.7151522 + bl * 0.0721750) / 1.00000
    z = (rl * 0.0193339 + gl * 0.1191920 + bl * 0.9503041) / 1.08883

    def f(t):
        return t ** (1.0 / 3.0) if t > 0.008856 else (7.787 * t) + (16.0 / 116.0)

    fx, fy, fz = f(x), f(y), f(z)
    return (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


def ciede2000(rgb1, rgb2) -> float:
    L1, a1, b1 = srgb_to_lab(rgb1)
    L2, a2, b2 = srgb_to_lab(rgb2)
    C1 = math.hypot(a1, b1)
    C2 = math.hypot(a2, b2)
    Cbar = 0.5 * (C1 + C2)
    G = 0.5 * (1.0 - math.sqrt((Cbar ** 7) / (Cbar ** 7 + 25.0 ** 7)))
    a1p = (1.0 + G) * a1
    a2p = (1.0 + G) * a2
    C1p = math.hypot(a1p, b1)
    C2p = math.hypot(a2p, b2)

    def hp(ap, b):
        if ap == 0 and b == 0:
            return 0.0
        h = math.degrees(math.atan2(b, ap))
        return h + 360.0 if h < 0 else h

    h1p = hp(a1p, b1)
    h2p = hp(a2p, b2)
    dLp = L2 - L1
    dCp = C2p - C1p
    if C1p * C2p == 0:
        dhp = 0.0
    elif abs(h2p - h1p) <= 180.0:
        dhp = h2p - h1p
    elif h2p - h1p > 180.0:
        dhp = (h2p - h1p) - 360.0
    else:
        dhp = (h2p - h1p) + 360.0
    dHp = 2.0 * math.sqrt(C1p * C2p) * math.sin(math.radians(dhp / 2.0))
    Lbarp = 0.5 * (L1 + L2)
    Cbarp = 0.5 * (C1p + C2p)
    if C1p * C2p == 0:
        Hbarp = h1p + h2p
    elif abs(h1p - h2p) <= 180.0:
        Hbarp = 0.5 * (h1p + h2p)
    elif h1p + h2p < 360.0:
        Hbarp = 0.5 * (h1p + h2p + 360.0)
    else:
        Hbarp = 0.5 * (h1p + h2p - 360.0)
    T = (
        1.0
        - 0.17 * math.cos(math.radians(Hbarp - 30.0))
        + 0.24 * math.cos(math.radians(2.0 * Hbarp))
        + 0.32 * math.cos(math.radians(3.0 * Hbarp + 6.0))
        - 0.20 * math.cos(math.radians(4.0 * Hbarp - 63.0))
    )
    dTheta = 30.0 * math.exp(-(((Hbarp - 275.0) / 25.0) ** 2))
    RC = 2.0 * math.sqrt((Cbarp ** 7) / (Cbarp ** 7 + 25.0 ** 7))
    SL = 1.0 + (0.015 * ((Lbarp - 50.0) ** 2)) / math.sqrt(20.0 + (Lbarp - 50.0) ** 2)
    SC = 1.0 + 0.045 * Cbarp
    SH = 1.0 + 0.015 * Cbarp * T
    RT = -math.sin(math.radians(2.0 * dTheta)) * RC
    return math.sqrt(
        (dLp / SL) ** 2 + (dCp / SC) ** 2 + (dHp / SH) ** 2 + RT * (dCp / SC) * (dHp / SH)
    )


def relative_luminance(rgb) -> float:
    def lin(c):
        u = c / 255.0
        return u / 12.92 if u <= 0.04045 else ((u + 0.055) / 1.055) ** 2.4

    return 0.2126 * lin(rgb[0]) + 0.7152 * lin(rgb[1]) + 0.0722 * lin(rgb[2])


def wcag_contrast(rgb1, rgb2) -> float:
    l1, l2 = relative_luminance(rgb1), relative_luminance(rgb2)
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def measure_corner_radius(mask, max_r=50):
    h, w = mask.shape
    r_estimates = []
    first_full_dy = None
    for dy in range(min(max_r, h)):
        xs = np.where(mask[dy, :min(max_r, w)])[0]
        if len(xs) == 0:
            continue
        dx = int(xs[0])
        if dx == 0:
            first_full_dy = dy
            break
    if first_full_dy is not None and first_full_dy > 2:
        for dy in range(1, first_full_dy):
            xs = np.where(mask[dy, :min(max_r, w)])[0]
            if len(xs) > 0:
                dx = int(xs[0])
                if dx > 0:
                    r_estimates.append((dx + dy) + math.sqrt(2.0 * dx * dy))
    if r_estimates:
        return round(float(np.median(r_estimates)), 1)
    return float(first_full_dy) if first_full_dy is not None else 0.0


def measure_button_in_roi(arr, roi, W, H, dimmed=False):
    rx0, ry0, rw, rh = roi["x"], roi["y"], roi["w"], roi["h"]
    rx1, ry1 = min(W - 1, rx0 + rw - 1), min(H - 1, ry0 + rh - 1)
    sub = arr[ry0:ry1 + 1, rx0:rx1 + 1].astype(np.int32)
    R, G, B = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]

    if dimmed:
        # Pressed/dimmed rim is neutral grey (~140..195, low chroma)
        ch_spread = np.max(sub, axis=2) - np.min(sub, axis=2)
        rim_mask = (R >= 115) & (G >= 115) & (B >= 115) & (ch_spread <= 30)
    else:
        rim_mask = (R >= 210) & (G >= 210) & (B >= 210)

    wy = np.where(rim_mask.sum(axis=1) >= 8)[0]
    wx = np.where(rim_mask.sum(axis=0) >= 8)[0]
    if len(wx) == 0 or len(wy) == 0:
        return None
    ox0, oy0, ox1, oy1 = int(wx[0] + rx0), int(wy[0] + ry0), int(wx[-1] + rx0), int(wy[-1] + ry0)
    bw, bh = ox1 - ox0 + 1, oy1 - oy0 + 1

    btn = arr[oy0:oy1 + 1, ox0:ox1 + 1].astype(np.int32)
    bR, bG, bB = btn[:, :, 0], btn[:, :, 1], btn[:, :, 2]
    if dimmed:
        ch_spread_b = np.max(btn, axis=2) - np.min(btn, axis=2)
        btn_rim_mask = (bR >= 110) & (bG >= 110) & (bB >= 110) & (ch_spread_b <= 32)
    else:
        btn_rim_mask = (bR >= 200) & (bG >= 200) & (bB >= 200)

    outer_r = measure_corner_radius(btn_rim_mask, max_r=45)

    mx0, mx1 = int(bw * 0.30), int(bw * 0.70)
    my0, my1 = int(bh * 0.30), int(bh * 0.70)
    top_prof = np.median(btn[:min(40, bh), mx0:mx1, :], axis=1)
    bot_prof = np.median(btn[-min(40, bh):, mx0:mx1, :][::-1, :, :], axis=1)
    left_prof = np.median(btn[my0:my1, :min(40, bw), :], axis=0)
    right_prof = np.median(btn[my0:my1, -min(40, bw):, :][:, ::-1, :], axis=0)

    def scan_edge(prof):
        L = prof.shape[0]
        if dimmed:
            sp = np.max(prof, axis=1) - np.min(prof, axis=1)
            is_w = (prof[:, 0] >= 110) & (prof[:, 1] >= 110) & (prof[:, 2] >= 110) & (sp <= 32)
        else:
            is_w = (prof[:, 0] >= 185) & (prof[:, 1] >= 185) & (prof[:, 2] >= 185)
        is_b = (prof[:, 0] <= 65) & (prof[:, 1] <= 65) & (prof[:, 2] <= 65)
        # Orange face predicate
        if dimmed:
            is_o = (prof[:, 0] >= 110) & (prof[:, 0] - prof[:, 2] >= 80)
        else:
            is_o = (prof[:, 0] >= 190) & (prof[:, 1] >= 60) & (prof[:, 2] <= 80)

        w_idx = np.where(is_w[:min(25, L)])[0]
        if len(w_idx) == 0:
            return {"white_px": 0, "black_px": 0, "total_px": 0, "rim_rgb": None}
        w_start = int(w_idx[0])
        w_end = w_start
        while w_end + 1 < min(25, L) and is_w[w_end + 1]:
            w_end += 1
        rim_rgb = np.median(prof[w_start:w_end + 1], axis=0)
        # Check for inner black band immediately after white (allowing 1px AA transition)
        b_idx = np.where(is_b[:min(25, L)])[0]
        b_idx = b_idx[(b_idx >= w_end + 1) & (b_idx <= w_end + 3)]
        if len(b_idx) > 0:
            b_start = int(b_idx[0])
            b_end = b_start
            while b_end + 1 < min(25, L) and is_b[b_end + 1]:
                b_end += 1
            return {
                "white_px": int(b_start - w_start),
                "black_px": int(b_end - b_start + 1),
                "total_px": int(b_end - w_start + 1),
                "rim_rgb": [float(v) for v in rim_rgb],
            }
        # No inner black border -> find where orange starts
        o_idx = np.where(is_o[:min(25, L)])[0]
        o_idx = o_idx[o_idx > w_start]
        w_px = int(o_idx[0] - w_start) if len(o_idx) > 0 else int(w_end - w_start + 1)
        return {
            "white_px": w_px,
            "black_px": 0,
            "total_px": w_px,
            "rim_rgb": [float(v) for v in rim_rgb],
        }

    edges = {
        "top": scan_edge(top_prof),
        "bottom": scan_edge(bot_prof),
        "left": scan_edge(left_prof),
        "right": scan_edge(right_prof),
    }
    white_med = float(np.median([e["white_px"] for e in edges.values()]))
    black_med = float(np.median([e["black_px"] for e in edges.values()]))
    all_4_black = all(e["black_px"] >= 1 for e in edges.values())
    rim_rgbs = [e["rim_rgb"] for e in edges.values() if e["rim_rgb"] is not None]
    rim_rgb_med = [float(v) for v in np.median(rim_rgbs, axis=0)] if rim_rgbs else [255.0, 255.0, 255.0]

    fx0 = ox0 + max(1, edges["left"]["total_px"])
    fy0 = oy0 + max(1, edges["top"]["total_px"])
    fx1 = ox1 - max(1, edges["right"]["total_px"])
    fy1 = oy1 - max(1, edges["bottom"]["total_px"])

    # Face color & flatness inside face box (exclude 4px inner margin near border)
    pad_f = 4
    face_sub = arr[fy0 + pad_f:max(fy0 + pad_f + 4, fy1 - pad_f + 1),
                   fx0 + pad_f:max(fx0 + pad_f + 4, fx1 - pad_f + 1)].astype(np.int32)
    if dimmed:
        fmask = (face_sub[:, :, 0] >= 120) & (face_sub[:, :, 1] >= 40) & (face_sub[:, :, 2] <= 35)
    else:
        fmask = (face_sub[:, :, 0] >= 220) & (face_sub[:, :, 1] >= 80) & (face_sub[:, :, 2] <= 55)
    face_pixels = face_sub[fmask] if fmask.sum() > 20 else face_sub.reshape(-1, 3)
    face_med = [float(v) for v in np.median(face_pixels, axis=0)]

    # Check vertical flatness (top 25% vs bottom 25% of full face box, avoiding border 2px)
    face_full = arr[fy0 + 2:max(fy0 + 6, fy1 - 1), fx0 + 6:max(fx0 + 10, fx1 - 5)].astype(np.int32)
    fh = face_full.shape[0]
    q = max(2, fh // 4)
    # Exclude dark ink pixels (dist from face_med > 55)
    dist_full = np.linalg.norm(face_full - np.array(face_med)[None, None, :], axis=2)
    non_ink = dist_full < 80.0
    top_q = face_full[:q][non_ink[:q]]
    bot_q = face_full[-q:][non_ink[-q:]]
    top_med = np.median(top_q, axis=0) if len(top_q) else np.array(face_med)
    bot_med = np.median(bot_q, axis=0) if len(bot_q) else np.array(face_med)
    vert_delta = float(np.max(np.abs(top_med - bot_med)))

    # Detect 3D bottom lip (darker band at bottom of face_full) & top specular shine (lighter band at top of face_full)
    row_meds = []
    for r_i in range(fh):
        row_px = face_full[r_i][non_ink[r_i]]
        if len(row_px) > 10:
            row_meds.append((r_i, np.median(row_px, axis=0)))
    has_3d_lip = False
    has_top_shine = False
    if row_meds:
        mid_rgb = np.array(face_med)
        for r_i, r_rgb in row_meds[-max(3, fh // 6):]:
            # Bottom lip is significantly darker/browner than face_med
            if float(mid_rgb[0] - r_rgb[0]) > 18 or float(mid_rgb[1] - r_rgb[1]) > 18:
                has_3d_lip = True
                break
        for r_i, r_rgb in row_meds[:max(3, fh // 6)]:
            # Top shine is significantly brighter in G/B than face_med
            if float(r_rgb[1] - mid_rgb[1]) > 18 or float(r_rgb[2] - mid_rgb[2]) > 18:
                has_top_shine = True
                break

    # Ink (label left, icon right) — exclude 3D bevel lip by requiring genuinely dark ink pixels
    pad_i = 5
    ink_sub = arr[fy0 + pad_i:max(fy0 + pad_i + 2, fy1 - pad_i + 1),
                  fx0 + pad_i:max(fx0 + pad_i + 2, fx1 - pad_i + 1)].astype(np.int32)
    dist_ink = np.linalg.norm(ink_sub - np.array(face_med)[None, None, :], axis=2)
    ink_r_cap = 115 if dimmed else 155
    ink_g_cap = 55 if dimmed else 75
    ink_mask = (dist_ink > 55.0) & (ink_sub[:, :, 0] <= ink_r_cap) & (ink_sub[:, :, 1] <= ink_g_cap)
    col_ink = ink_mask.sum(axis=0)
    ink_cols = np.where(col_ink > 0)[0]

    ink_rgb_med = None
    label_rel = None
    icon_rel = None
    if len(ink_cols) > 0:
        core_thresh = max(70.0, float(np.percentile(dist_ink[ink_mask], 65)))
        core_ink = ink_sub[(dist_ink >= core_thresh) & ink_mask]
        if len(core_ink) > 0:
            ink_rgb_med = [float(v) for v in np.median(core_ink, axis=0)]

        # Split label (left) and icon (right) at widest zero-column gap
        best_gap = (-1, -1, -1)
        in_gap = False
        gs = 0
        for c in range(int(ink_cols[0]), int(ink_cols[-1]) + 1):
            if col_ink[c] == 0:
                if not in_gap:
                    in_gap = True
                    gs = c
            else:
                if in_gap:
                    if c - gs > best_gap[0]:
                        best_gap = (c - gs, gs, c - 1)
                    in_gap = False
        span = int(ink_cols[-1]) - int(ink_cols[0])
        if best_gap[0] >= 10 and best_gap[1] > int(ink_cols[0]) + span * 0.20:
            split_x = (best_gap[1] + best_gap[2]) // 2
            left_m = ink_mask.copy()
            left_m[:, split_x:] = False
            right_m = ink_mask.copy()
            right_m[:, :split_x] = False

            def rel_bbox(m):
                ys, xs = np.where(m)
                if len(xs) == 0:
                    return None
                x0, y0, x1, y1 = int(xs.min() + fx0 + pad_i), int(ys.min() + fy0 + pad_i), int(xs.max() + fx0 + pad_i), int(ys.max() + fy0 + pad_i)
                return {
                    "px": {"x": x0, "y": y0, "w": x1 - x0 + 1, "h": y1 - y0 + 1},
                    "rel_to_button": {
                        "x": round((x0 - ox0) / bw, 4),
                        "y": round((y0 - oy0) / bh, 4),
                        "w": round((x1 - x0 + 1) / bw, 4),
                        "h": round((y1 - y0 + 1) / bh, 4),
                    },
                }

            label_rel = rel_bbox(left_m)
            icon_rel = rel_bbox(right_m)

    return {
        "outer_bounds": {
            "px": {"x": ox0, "y": oy0, "w": bw, "h": bh, "x1": ox1, "y1": oy1},
            "norm": {
                "x": round(ox0 / W, 6),
                "y": round(oy0 / H, 6),
                "w": round(bw / W, 6),
                "h": round(bh / H, 6),
            },
            "area_pct": round((bw * bh) / (W * H) * 100.0, 4),
            "aspect_ratio": round(bw / max(bh, 1), 4),
        },
        "borders": {
            "per_edge": {k: {ek: ev for ek, ev in v.items() if ek != "rim_rgb"} for k, v in edges.items()},
            "outer_white_px": round(white_med, 2),
            "outer_white_pct_vh": round(white_med / H * 100.0, 4),
            "outer_white_rgb": [round(v, 1) for v in rim_rgb_med],
            "outer_white_hex": rgb_to_hex(rim_rgb_med),
            "inner_black_px": round(black_med, 2),
            "inner_black_pct_vh": round(black_med / H * 100.0, 4),
            "all_4_edges_have_black": all_4_black,
        },
        "corner_radius": {
            "outer_white_px": outer_r,
            "outer_pct_btn_h": round(outer_r / max(bh, 1) * 100.0, 2),
        },
        "face_fill": {
            "median_rgb": [round(v, 1) for v in face_med],
            "hex": rgb_to_hex(face_med),
            "vertical_max_delta_rgb": round(vert_delta, 2),
            "has_3d_bottom_lip": has_3d_lip,
            "has_top_specular_shine": has_top_shine,
        },
        "ink": {
            "median_rgb": [round(v, 1) for v in ink_rgb_med] if ink_rgb_med else None,
            "hex": rgb_to_hex(ink_rgb_med) if ink_rgb_med else None,
            "wcag_contrast": round(wcag_contrast(face_med, ink_rgb_med), 2) if ink_rgb_med else 0.0,
            "label": label_rel,
            "icon": icon_rel,
        },
    }


def main():
    default_repo = Path(__file__).resolve().parents[2]
    ap = argparse.ArgumentParser(description="Stage 0 Dual-Axis Visual Gate")
    ap.add_argument("--frozen", required=True, help="Path to frozen target JSON spec")
    ap.add_argument("--capture-dir", required=True, help="Directory produced by scripts/visual-gate/sim-capture.mjs")
    ap.add_argument("--baseline-dir", default=None, help="Baseline capture directory for Axis 2 protected-zone diff")
    ap.add_argument("--is-baseline", action="store_true", help="Mark run as baseline capture (Axis 2 N/A)")
    ap.add_argument("--repo", default=str(default_repo), help="Repository root (default: auto-detected from script location)")
    ap.add_argument("--ref-image", default=None, help="Explicit path to 1080p reference frame PNG (overrides frozen provenance path)")
    ap.add_argument("--out", required=True, help="Output JSON report path")
    ap.add_argument("--debug-png", required=True, help="Output annotated debug overlay PNG path")
    args = ap.parse_args()

    frozen_path = Path(args.frozen)
    frozen = json.loads(frozen_path.read_text(encoding="utf-8"))
    cap_dir = Path(args.capture_dir)
    tel = json.loads((cap_dir / "capture_telemetry.json").read_text(encoding="utf-8"))

    repo_root = Path(args.repo).resolve()
    ref_img_path = Path(args.ref_image).resolve() if args.ref_image else (repo_root / frozen["provenance"]["normal_frame"]["path"])
    if not ref_img_path.is_file():
        raise FileNotFoundError(
            f"Reference image not found at {ref_img_path}. "
            "Reference PNGs are not committed to Git; pass --ref-image <path> pointing to the local 1080p reference frame."
        )
    ref_arr = np.array(Image.open(ref_img_path).convert("RGB"))
    gt = frozen["ground_truth_1080p"]
    tol_t = frozen["tolerances"]["target_zone"]
    tol_p = frozen["tolerances"]["protected_non_target_zones"]
    tol_r = frozen["tolerances"]["resource_budget"]

    img_1600 = np.array(Image.open(cap_dir / "shop_normal_1600x900.png").convert("RGB"))
    img_hover = np.array(Image.open(cap_dir / "shop_hover_1600x900.png").convert("RGB"))
    img_pressed = np.array(Image.open(cap_dir / "shop_pressed_1600x900.png").convert("RGB"))
    img_1280 = np.array(Image.open(cap_dir / "shop_normal_1280x720.png").convert("RGB"))

    roi_1600 = tol_p["target_roi_exclusion_1600x900"]
    roi_1280 = tol_p["target_roi_exclusion_1280x720"]

    m_norm = measure_button_in_roi(img_1600, roi_1600, 1600, 900, dimmed=False)
    m_hover = measure_button_in_roi(img_hover, roi_1600, 1600, 900, dimmed=False)
    m_pressed = measure_button_in_roi(img_pressed, roi_1600, 1600, 900, dimmed=True)
    m_mobile = measure_button_in_roi(img_1280, roi_1280, 1280, 720, dimmed=False)

    # Canonical ROI RGB MAE (1080p target crop vs candidate outer crop resized to 480x136)
    tb = gt["outer_bounds"]["px"]
    ref_crop = Image.fromarray(ref_arr[tb["y"]:tb["y1"] + 1, tb["x"]:tb["x1"] + 1]).resize((480, 136), Image.Resampling.LANCZOS)
    cb = m_norm["outer_bounds"]["px"]
    cand_crop = Image.fromarray(img_1600[cb["y"]:cb["y1"] + 1, cb["x"]:cb["x1"] + 1]).resize((480, 136), Image.Resampling.LANCZOS)
    roi_mae = float(np.mean(np.abs(np.array(ref_crop, dtype=np.float32) - np.array(cand_crop, dtype=np.float32))))

    checks = []

    def add_check(cid, axis, measured, target_desc, passed, detail=""):
        checks.append({
            "id": cid,
            "axis": axis,
            "status": "PASS" if passed else "FAIL",
            "measured": measured,
            "target": target_desc,
            "detail": detail,
        })

    # --- AXIS 1: TARGET ZONE CHECKS ---
    gt_ob = gt["outer_bounds"]
    c_ob = m_norm["outer_bounds"]
    dx_pp = (c_ob["norm"]["x"] - gt_ob["norm"]["x"]) * 100.0
    dy_pp = (c_ob["norm"]["y"] - gt_ob["norm"]["y"]) * 100.0
    dw_pp = (c_ob["norm"]["w"] - gt_ob["norm"]["w"]) * 100.0
    dh_pp = (c_ob["norm"]["h"] - gt_ob["norm"]["h"]) * 100.0
    da_pp = c_ob["area_pct"] - gt_ob["area_pct"]
    dar_pct = (c_ob["aspect_ratio"] - gt_ob["aspect_ratio"]) / gt_ob["aspect_ratio"] * 100.0

    add_check("T01_pos_x_pp", "target_zone", round(dx_pp, 3), f"abs <= {tol_t['position_x_pp_vs_1080p']} pp", abs(dx_pp) <= tol_t["position_x_pp_vs_1080p"], f"x={c_ob['norm']['x']:.4f} vs {gt_ob['norm']['x']:.4f}")
    add_check("T02_pos_y_pp", "target_zone", round(dy_pp, 3), f"abs <= {tol_t['position_y_pp_vs_1080p']} pp", abs(dy_pp) <= tol_t["position_y_pp_vs_1080p"], f"y={c_ob['norm']['y']:.4f} vs {gt_ob['norm']['y']:.4f}")
    add_check("T03_size_w_pp", "target_zone", round(dw_pp, 3), f"abs <= {tol_t['size_w_pp_vs_1080p']} pp", abs(dw_pp) <= tol_t["size_w_pp_vs_1080p"], f"w={c_ob['norm']['w']:.4f} vs {gt_ob['norm']['w']:.4f}")
    add_check("T04_size_h_pp", "target_zone", round(dh_pp, 3), f"abs <= {tol_t['size_h_pp_vs_1080p']} pp", abs(dh_pp) <= tol_t["size_h_pp_vs_1080p"], f"h={c_ob['norm']['h']:.4f} vs {gt_ob['norm']['h']:.4f}")
    add_check("T05_area_pp", "target_zone", round(da_pp, 3), f"abs <= {tol_t['area_pp_vs_1080p']} pp", abs(da_pp) <= tol_t["area_pp_vs_1080p"], f"area={c_ob['area_pct']:.3f}% vs {gt_ob['area_pct']:.3f}%")
    add_check("T06_aspect_ratio_rel", "target_zone", round(dar_pct, 2), f"abs <= {tol_t['aspect_ratio_rel_pct_vs_1080p']}%", abs(dar_pct) <= tol_t["aspect_ratio_rel_pct_vs_1080p"], f"AR={c_ob['aspect_ratio']:.3f} vs {gt_ob['aspect_ratio']:.3f}")

    # Double borders
    w_pct_err = (m_norm["borders"]["outer_white_pct_vh"] - gt["borders"]["outer_white_pct_vh"]) / gt["borders"]["outer_white_pct_vh"] * 100.0
    b_pct_err = (m_norm["borders"]["inner_black_pct_vh"] - gt["borders"]["inner_black_pct_vh"]) / gt["borders"]["inner_black_pct_vh"] * 100.0
    add_check("T07_outer_white_border", "target_zone", round(w_pct_err, 2), f"abs <= {tol_t['outer_white_border_rel_pct']}% rel", abs(w_pct_err) <= tol_t["outer_white_border_rel_pct"], f"{m_norm['borders']['outer_white_px']}px ({m_norm['borders']['outer_white_pct_vh']:.3f}% VH) vs {gt['borders']['outer_white_pct_vh']:.3f}% VH")
    add_check("T08_inner_black_border", "target_zone", round(b_pct_err, 2), f"all 4 edges & abs <= {tol_t['inner_black_border_rel_pct']}% rel", m_norm["borders"]["all_4_edges_have_black"] and abs(b_pct_err) <= tol_t["inner_black_border_rel_pct"], f"{m_norm['borders']['inner_black_px']}px ({m_norm['borders']['inner_black_pct_vh']:.3f}% VH), all4={m_norm['borders']['all_4_edges_have_black']}")

    # Corner radius
    cr_target = gt["corner_radius_px"]["outer_pct_btn_h"]
    cr_err = (m_norm["corner_radius"]["outer_pct_btn_h"] - cr_target) / cr_target * 100.0
    add_check("T09_corner_radius", "target_zone", round(cr_err, 2), f"abs <= {tol_t['corner_radius_rel_pct']}% rel", abs(cr_err) <= tol_t["corner_radius_rel_pct"], f"{m_norm['corner_radius']['outer_white_px']}px ({m_norm['corner_radius']['outer_pct_btn_h']}% H) vs {cr_target}% H")

    # Face color & flatness
    face_de = round(ciede2000(m_norm["face_fill"]["median_rgb"], gt["face_fill"]["median_rgb"]), 2)
    add_check("T10_face_fill_de2000", "target_zone", face_de, f"<= {tol_t['face_fill_delta_e2000_max']}", face_de <= tol_t["face_fill_delta_e2000_max"], f"{m_norm['face_fill']['hex']} vs {gt['face_fill']['hex']}")
    flat_ok = (m_norm["face_fill"]["vertical_max_delta_rgb"] <= tol_t["flatness_vertical_rgb_delta_max"]) and (not m_norm["face_fill"]["has_3d_bottom_lip"]) and (not m_norm["face_fill"]["has_top_specular_shine"])
    add_check("T11_face_flatness", "target_zone", m_norm["face_fill"]["vertical_max_delta_rgb"], f"<= {tol_t['flatness_vertical_rgb_delta_max']} & no lip/shine", flat_ok, f"lip={m_norm['face_fill']['has_3d_bottom_lip']}, shine={m_norm['face_fill']['has_top_specular_shine']}")

    # Ink contrast, label & icon layout
    wcag = m_norm["ink"]["wcag_contrast"]
    add_check("T12_ink_wcag_contrast", "target_zone", wcag, f">= {tol_t['ink_contrast_min_wcag_ratio']}", wcag >= tol_t["ink_contrast_min_wcag_ratio"], f"ink={m_norm['ink']['hex']} on {m_norm['face_fill']['hex']}")

    lbl = m_norm["ink"]["label"]
    ico = m_norm["ink"]["icon"]
    lbl_rel_x = lbl["rel_to_button"]["x"] if lbl else 1.0
    lbl_rel_h = lbl["rel_to_button"]["h"] if lbl else 0.0
    lbl_h_target = gt["ink"]["label_bounds"]["rel_to_button"]["h"]
    lbl_h_err = (lbl_rel_h - lbl_h_target) / lbl_h_target * 100.0
    add_check("T13_label_align_scale", "target_zone", {"rel_x": lbl_rel_x, "rel_h": lbl_rel_h, "h_err_pct": round(lbl_h_err, 2)}, f"rel_x <= {tol_t['label_left_aligned_rel_x_max']} & |h_err| <= {tol_t['label_height_to_btn_h_rel_pct']}%", (lbl is not None) and (lbl_rel_x <= tol_t["label_left_aligned_rel_x_max"]) and (abs(lbl_h_err) <= tol_t["label_height_to_btn_h_rel_pct"]))

    ico_rel_x = ico["rel_to_button"]["x"] if ico else 0.0
    ico_rel_h = ico["rel_to_button"]["h"] if ico else 0.0
    ico_h_target = gt["ink"]["icon_bounds"]["rel_to_button"]["h"]
    ico_h_err = (ico_rel_h - ico_h_target) / ico_h_target * 100.0
    add_check("T14_icon_align_scale", "target_zone", {"rel_x": ico_rel_x, "rel_h": ico_rel_h, "h_err_pct": round(ico_h_err, 2)}, f"rel_x >= {tol_t['icon_right_aligned_rel_x_min']} & |h_err| <= {tol_t['icon_height_to_btn_h_rel_pct']}%", (ico is not None) and (ico_rel_x >= tol_t["icon_right_aligned_rel_x_min"]) and (abs(ico_h_err) <= tol_t["icon_height_to_btn_h_rel_pct"]))

    # ROI MAE
    add_check("T15_roi_mae", "target_zone", round(roi_mae, 2), f"<= {tol_t['roi_mae_max_255']}", roi_mae <= tol_t["roi_mae_max_255"], "Canonical 480x136 button crop RGB MAE vs 1080p")

    # Hover state
    hover_dy_px = (m_hover["outer_bounds"]["px"]["y"] - m_norm["outer_bounds"]["px"]["y"]) if m_hover else 0
    hover_dy_pct_vh = hover_dy_px / 900.0 * 100.0
    hover_target_vh = gt["states"]["hover"]["hover_y_delta_pct_vh"]
    hover_scale_x = round(m_hover["outer_bounds"]["px"]["w"] / max(1, m_norm["outer_bounds"]["px"]["w"]), 4) if m_hover else 0.0
    hover_scale_y = round(m_hover["outer_bounds"]["px"]["h"] / max(1, m_norm["outer_bounds"]["px"]["h"]), 4) if m_hover else 0.0
    hit_norm = tel["pc_1600x900"]["normal"]["Hit"]["rect"]
    hit_hov = tel["pc_1600x900"]["hover"]["Hit"]["rect"]
    hit_shift = max(abs(hit_hov["png_x"] - hit_norm["png_x"]), abs(hit_hov["png_y"] - hit_norm["png_y"]))
    hover_ok = (
        abs(hover_dy_pct_vh - hover_target_vh) <= tol_t["hover_dy_pct_vh_tol_pp"]
        and abs(hover_scale_x - 1.0) <= tol_t["hover_scale_tol_abs"]
        and abs(hover_scale_y - 1.0) <= tol_t["hover_scale_tol_abs"]
        and hit_shift <= tol_t["hover_hitbox_stationary_px_max"]
    )
    add_check("T16_hover_lift_1x_scale", "target_zone", {"dy_px": hover_dy_px, "dy_pct_vh": round(hover_dy_pct_vh, 3), "sx": hover_scale_x, "sy": hover_scale_y, "hit_shift_px": round(hit_shift, 2)}, f"dy={hover_target_vh:.3f}%VH +/-{tol_t['hover_dy_pct_vh_tol_pp']}pp, scale=1.0+/-{tol_t['hover_scale_tol_abs']}", hover_ok)

    # Pressed state
    pr_face_de = round(ciede2000(m_pressed["face_fill"]["median_rgb"], gt["states"]["pressed_or_lockout"]["face_rgb"]), 2) if m_pressed else 999.0
    pr_rim_de = round(ciede2000(m_pressed["borders"]["outer_white_rgb"], gt["states"]["pressed_or_lockout"]["outer_rim_rgb"]), 2) if m_pressed else 999.0
    add_check("T17_pressed_dim", "target_zone", {"face_hex": m_pressed["face_fill"]["hex"] if m_pressed else None, "face_de": pr_face_de, "rim_hex": m_pressed["borders"]["outer_white_hex"] if m_pressed else None, "rim_de": pr_rim_de}, f"face dE<={tol_t['pressed_face_delta_e2000_max']}, rim dE<={tol_t['pressed_rim_delta_e2000_max']}", (pr_face_de <= tol_t["pressed_face_delta_e2000_max"]) and (pr_rim_de <= tol_t["pressed_rim_delta_e2000_max"]))

    # Mobile 1280x720 parity
    mob_hit = tel["mobile_1280x720"]["normal"]["Hit"]["rect"]
    mob_ok = (
        m_mobile is not None
        and m_mobile["borders"]["all_4_edges_have_black"]
        and abs((m_mobile["outer_bounds"]["norm"]["w"] - gt_ob["norm"]["w"]) * 100.0) <= tol_t["size_w_pp_vs_1080p"]
        and abs((m_mobile["outer_bounds"]["norm"]["h"] - gt_ob["norm"]["h"]) * 100.0) <= tol_t["size_h_pp_vs_1080p"]
        and min(mob_hit["w"], mob_hit["h"]) >= 48
    )
    add_check("T18_mobile_1280x720_parity", "target_zone", {"bounds": m_mobile["outer_bounds"]["px"] if m_mobile else None, "black_all4": m_mobile["borders"]["all_4_edges_have_black"] if m_mobile else False, "hit_min_edge": round(min(mob_hit["w"], mob_hit["h"]), 1)}, "double-border + geometry + >=48px hit", mob_ok)

    # Hitbox vs rendered visual alignment + Click transition proof
    vis_x0, vis_y0, vis_x1, vis_y1 = cb["x"], cb["y"], cb["x1"], cb["y1"]
    hit_err = max(
        abs(hit_norm["png_x"] - vis_x0),
        abs(hit_norm["png_y"] - vis_y0),
        abs((hit_norm["png_x"] + hit_norm["png_w"] - 1) - vis_x1),
        abs((hit_norm["png_y"] + hit_norm["png_h"] - 1) - vis_y1),
    )
    cp = tel["pc_1600x900"]["click_proof"]
    add_check("T19_hitbox_visual_align", "target_zone", round(hit_err, 2), f"<= {tol_t['hitbox_visual_alignment_px_max']} px", hit_err <= tol_t["hitbox_visual_alignment_px_max"], f"hit=({hit_norm['png_x']:.1f},{hit_norm['png_y']:.1f},{hit_norm['png_w']:.1f}x{hit_norm['png_h']:.1f}) vs vis=({vis_x0},{vis_y0},{cb['w']}x{cb['h']})")
    add_check("T20_real_click_transition", "target_zone", {"allHitProbesMatched": cp["allHitProbesMatched"], "overlaysVisible": cp["postClickOverlaysVisible"], "namingModalOpened": cp["postClickNamingModalOpened"], "resultLogMatched": cp["resultLogMatched"]}, "real pointer click transitions to Naming modal", cp["transitionOk"])

    # --- AXIS 2: PROTECTED NON-TARGET ZONE REGRESSION ---
    non_target_summary = {"status": "N/A_IS_BASELINE" if args.is_baseline else "UNCHECKED"}
    diff_map_1600 = np.zeros_like(img_1600)
    if args.baseline_dir and not args.is_baseline:
        bdir = Path(args.baseline_dir)
        base_1600 = np.array(Image.open(bdir / "shop_normal_1600x900.png").convert("RGB"))
        base_1280 = np.array(Image.open(bdir / "shop_normal_1280x720.png").convert("RGB"))

        def eval_protected(cand_im, base_im, excl, label, named_zones=None):
            diff = np.abs(cand_im.astype(np.int32) - base_im.astype(np.int32))
            H_, W_, _ = cand_im.shape
            prot_mask = np.ones((H_, W_), dtype=bool)
            prot_mask[excl["y"]:excl["y"] + excl["h"], excl["x"]:excl["x"] + excl["w"]] = False
            prot_diff = diff[prot_mask]
            mae = float(np.mean(prot_diff))
            max_d = int(np.max(prot_diff))
            changed_pct = float(np.mean(np.max(prot_diff, axis=1) > 0) * 100.0)
            zones_out = {}
            if named_zones:
                for zname, zb in named_zones.items():
                    zd = diff[zb["y"]:zb["y"] + zb["h"], zb["x"]:zb["x"] + zb["w"]]
                    zones_out[zname] = {
                        "mae": round(float(np.mean(zd)), 5),
                        "max_diff": int(np.max(zd)),
                        "changed_px_pct": round(float(np.mean(np.max(zd, axis=2) > 0) * 100.0), 5),
                    }
            ok = (mae <= tol_p["mae_max_255"]) and (changed_pct <= tol_p["changed_px_pct_max"]) and (max_d <= tol_p["max_abs_channel_diff"])
            return {"label": label, "mae": round(mae, 5), "max_abs_diff": max_d, "changed_px_pct": round(changed_pct, 5), "named_zones": zones_out, "ok": ok}, diff

        p1600, diff1600 = eval_protected(img_1600, base_1600, roi_1600, "1600x900", tol_p["named_protected_zones_1600x900"])
        p1280, _ = eval_protected(img_1280, base_1280, roi_1280, "1280x720")
        diff_map_1600 = np.clip(diff1600 * 6, 0, 255).astype(np.uint8)
        non_target_summary = {"pc_1600x900": p1600, "mobile_1280x720": p1280, "ok": p1600["ok"] and p1280["ok"]}
        add_check("P01_protected_1600x900", "protected_non_target", {"mae": p1600["mae"], "changed_px_pct": p1600["changed_px_pct"], "max_abs_diff": p1600["max_abs_diff"]}, f"MAE<={tol_p['mae_max_255']}, chg<={tol_p['changed_px_pct_max']}%, max<={tol_p['max_abs_channel_diff']}", p1600["ok"])
        add_check("P02_protected_1280x720", "protected_non_target", {"mae": p1280["mae"], "changed_px_pct": p1280["changed_px_pct"], "max_abs_diff": p1280["max_abs_diff"]}, f"MAE<={tol_p['mae_max_255']}, chg<={tol_p['changed_px_pct_max']}%, max<={tol_p['max_abs_channel_diff']}", p1280["ok"])

    # --- AXIS 3: RESOURCE BUDGET & RUNTIME AUDITS ---
    res_ok = (
        tel["controlCount"] <= tol_r["solo_target_controls_max"]
        and tel["maxChildren"] <= tol_r["max_direct_children_max"]
        and tel["btnBattleControlCount"] <= tol_r["btn_battle_controls_max"]
        and len(tel["audits"]["textDefects"]) <= tol_r["text_defects_max"]
        and len(tel["audits"]["hitboxOverlaps"]) == 0
        and tel["audits"]["totalAssetWarnings"] <= tol_r["asset_warnings_max"]
    )
    add_check("R01_resource_budget_reclaim", "resource_budget", {
        "controlCount": tel["controlCount"],
        "maxChildren": tel["maxChildren"],
        "btnBattleControlCount": tel["btnBattleControlCount"],
        "textDefects": len(tel["audits"]["textDefects"]),
        "hitboxOverlaps": len(tel["audits"]["hitboxOverlaps"]),
        "assetWarnings": tel["audits"]["totalAssetWarnings"],
    }, f"controls<={tol_r['solo_target_controls_max']}, maxCh<={tol_r['max_direct_children_max']}, btnBattle<={tol_r['btn_battle_controls_max']}, 0 defects", res_ok)

    # Build annotated debug overlay PNG
    W_p, H_p = 480, 136
    ref_np = np.array(ref_crop, dtype=np.float32)
    cand_np = np.array(cand_crop, dtype=np.float32)
    blend_np = (0.5 * ref_np + 0.5 * cand_np).astype(np.uint8)
    absdiff_np = np.clip(np.abs(ref_np - cand_np) * 3.0, 0, 255).astype(np.uint8)

    # Full-frame non-target diff thumbnail (800x450)
    full_diff_vis = Image.fromarray(diff_map_1600).resize((800, 450), Image.Resampling.BILINEAR)
    d_draw = ImageDraw.Draw(full_diff_vis)
    # Draw green box around BtnBattle ROI exclusion
    ex = roi_1600
    d_draw.rectangle([ex["x"] // 2, ex["y"] // 2, (ex["x"] + ex["w"]) // 2, (ex["y"] + ex["h"]) // 2], outline=(0, 255, 128), width=2)

    canvas = Image.new("RGB", (1020, 680), (18, 22, 28))
    draw = ImageDraw.Draw(canvas)
    draw.text((16, 10), f"STAGE 0 DUAL-AXIS VISUAL GATE | ROI MAE={roi_mae:.2f}/255 | controls={tel['controlCount']} (BtnBattle={tel['btnBattleControlCount']})", fill=(245, 248, 255))
    draw.text((16, 36), "1080p Target (Top-Left) | Candidate (Top-Right) | 50/50 Overlay (Mid-Left) | 3x Abs Diff (Mid-Right)", fill=(180, 200, 220))
    canvas.paste(ref_crop, (16, 56))
    canvas.paste(cand_crop, (520, 56))
    canvas.paste(Image.fromarray(blend_np), (16, 202))
    canvas.paste(Image.fromarray(absdiff_np), (520, 202))

    # Draw bottom protected-zone diff preview (scaled 600x300)
    prot_thumb = full_diff_vis.resize((520, 292), Image.Resampling.BILINEAR)
    canvas.paste(prot_thumb, (16, 368))
    p_status = non_target_summary.get("pc_1600x900", {})
    draw.text((16, 348), f"Protected Non-Target 6x Pixel Diff vs Baseline (Green = BtnBattle ROI) | MAE={p_status.get('mae', 'N/A')} chg={p_status.get('changed_px_pct', 'N/A')}%", fill=(160, 240, 180))

    # Summary check list on bottom-right
    y_txt = 352
    for c in checks:
        col = (90, 235, 130) if c["status"] == "PASS" else (255, 95, 95)
        draw.text((552, y_txt), f"[{c['status']}] {c['id']}: {str(c['measured'])[:44]}", fill=col)
        y_txt += 14
        if y_txt > 662:
            break

    Path(args.debug_png).parent.mkdir(parents=True, exist_ok=True)
    canvas.save(args.debug_png)

    target_checks = [c for c in checks if c["axis"] == "target_zone"]
    prot_checks = [c for c in checks if c["axis"] == "protected_non_target"]
    res_checks = [c for c in checks if c["axis"] == "resource_budget"]

    overall_pass = all(c["status"] == "PASS" for c in checks)
    report = {
        "schema_version": "stage0-poc-visual-gate-v1",
        "gate_scope": "STAGE0_POC_GATE",
        "is_baseline": args.is_baseline,
        "frozen_target_path": str(frozen_path),
        "frozen_target_sha256": sha256_file(frozen_path),
        "capture_dir": str(cap_dir),
        "gil_sha256": tel["gilSha256"],
        "build_id": tel["buildId"],
        "source_revision": tel["sourceRevision"],
        "verdict": "PASS" if overall_pass else "FAIL",
        "axis_summary": {
            "target_zone": f"{sum(c['status']=='PASS' for c in target_checks)}/{len(target_checks)} PASS",
            "protected_non_target": (f"{sum(c['status']=='PASS' for c in prot_checks)}/{len(prot_checks)} PASS" if prot_checks else "N/A_IS_BASELINE"),
            "resource_budget": f"{sum(c['status']=='PASS' for c in res_checks)}/{len(res_checks)} PASS",
        },
        "metrics": {
            "roi_mae_255": round(roi_mae, 2),
            "normal_1600x900": m_norm,
            "hover_1600x900": m_hover,
            "pressed_1600x900": m_pressed,
            "normal_1280x720": m_mobile,
            "protected_non_target": non_target_summary,
            "resources": {
                "controlCount": tel["controlCount"],
                "maxChildren": tel["maxChildren"],
                "btnBattleControlCount": tel["btnBattleControlCount"],
                "luaTotalBytes": tel["luaTotalBytes"],
                "gilBytes": tel["gilBytes"],
            },
        },
        "checks": checks,
        "debug_png": str(args.debug_png),
    }

    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({
        "verdict": report["verdict"],
        "axis_summary": report["axis_summary"],
        "roi_mae_255": report["metrics"]["roi_mae_255"],
        "failed_checks": [c["id"] for c in checks if c["status"] != "PASS"],
        "report": args.out,
        "debug_png": args.debug_png,
    }, indent=2))


if __name__ == "__main__":
    main()
