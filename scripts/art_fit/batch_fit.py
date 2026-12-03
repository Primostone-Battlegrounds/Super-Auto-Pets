#!/usr/bin/env python3
"""
Fast Parallel Multi-Core v6.4 Batch Portrait Fitter & Visual QA Auditor.

Usage:
  python3 scripts/art_fit/batch_fit.py \
      --batch 0_verify \
      --masters art_work/masters \
      --ids beaver,otter,duck,turtle,cat,giraffe,hedgehog,penguin \
      --out art_work/rollout \
      [--budget 44] [--workers 0]

Outputs per batch:
  - <out>/<id>.json                 (id, animal_id, kind, canvas=100, layers, metrics, hashes)
  - <out>/batch_<name>_qa.png       (Master | Old v4 (9459f58) | v6.4 Grass 110 | Wood 110 | Canyon 66 | Mirrored 66)
  - <out>/batch_<name>_metrics.json (IoU, Bleed, wPSNR, Face-ROI PSNR, layers, time, systematic QA anomaly audit)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor, as_completed
from pathlib import Path
from typing import Any

import cv2
import numpy as np
from PIL import Image, ImageDraw

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from fitter import PairedOutlineStructuralFitter
from preprocess import preprocess_animal
from primitives import render_layers_rgba
from run_experiments import BACKGROUNDS, get_font, paste_tile

REPO_ROOT = SCRIPTS_DIR.parent.parent
FITTER_PATH = SCRIPTS_DIR / "fitter.py"
DEFAULT_MASTERS_DIR = REPO_ROOT / "art_work" / "masters"
FALLBACK_MASTER_DIRS = (
    REPO_ROOT / "art_work" / "holdout",
    REPO_ROOT / "art_work" / "holdout_v6",
    REPO_ROOT / "art_work" / "masters",
)


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def locate_master_image(animal_id: str, masters_dir: Path) -> Path:
    search_dirs: list[Path] = [masters_dir]
    for fb in FALLBACK_MASTER_DIRS:
        if fb.resolve() != masters_dir.resolve():
            search_dirs.append(fb)

    patterns = (
        f"master_{animal_id}_v1*.jpg",
        f"master_{animal_id}_v1*.png",
        f"master_{animal_id}_*.jpg",
        f"master_{animal_id}_*.png",
        f"{animal_id}.png",
        f"{animal_id}.jpg",
        f"{animal_id}.jpeg",
    )
    for d in search_dirs:
        if not d.exists():
            continue
        for pat in patterns:
            matches = sorted(d.glob(pat))
            if matches:
                return matches[-1]
    raise FileNotFoundError(
        f"Could not locate master image for '{animal_id}' in {[str(p) for p in search_dirs]}"
    )


TOKEN_IDS = frozenset({"bee", "bus", "chick", "dirty_rat", "ram", "zombie_cricket", "zombie_fly"})


def resolve_entity_kind(animal_id: str, requested_kind: str) -> str:
    if requested_kind == "auto":
        return "token" if animal_id in TOKEN_IDS else "pet"
    return requested_kind


def load_v4_batch_from_commit(
    animal_ids: list[str],
    kind_by_id: dict[str, str] | str = "pet",
    commit: str = "9459f58",
) -> dict[str, list[dict[str, Any]] | None]:
    """Load Old v4 portraits for all requested IDs in a single Lua invocation from git commit."""
    lua_bin = shutil.which("lua5.4") or shutil.which("lua5.3") or shutil.which("lua")
    if not lua_bin:
        return {aid: None for aid in animal_ids}

    kmap = {aid: kind_by_id for aid in animal_ids} if isinstance(kind_by_id, str) else kind_by_id

    with tempfile.TemporaryDirectory(prefix="sap-v4-batch-") as tmp:
        tmp_src = Path(tmp) / "autopets"
        tmp_src.mkdir(parents=True, exist_ok=True)
        for fname in (
            "art_palette.lua",
            "art_turtle.lua",
            "art_turtle_t1_t3.lua",
            "art_turtle_t4_t6.lua",
            "art_turtle_items.lua",
        ):
            git_proc = subprocess.run(
                ["git", "show", f"{commit}:src/autopets/{fname}"],
                cwd=str(REPO_ROOT),
                capture_output=True,
                check=True,
            )
            (tmp_src / fname).write_bytes(git_proc.stdout)

        src_dir = Path(tmp).as_posix()
        pairs_lua = ",".join(f'{{"{aid}","{kmap[aid]}"}}' for aid in animal_ids)
        script = f"""
package.path = "{src_dir}/?.lua;" .. package.path
local art = require("autopets.art_turtle")
local items = {{{pairs_lua}}}
local out = {{}}
for _, pair in ipairs(items) do
    local id, k = pair[1], pair[2]
    local ok, layers = pcall(art.get, id, k)
    if (not ok or type(layers) ~= "table" or #layers == 0) and k == "token" then
        ok, layers = pcall(art.get, id, "pet")
    elseif (not ok or type(layers) ~= "table" or #layers == 0) and k == "pet" then
        ok, layers = pcall(art.get, id, "token")
    end
    if ok and type(layers) == "table" and #layers > 0 then
        local rows = {{}}
        for _, l in ipairs(layers) do
            local parts = {{}}
            for i = 1, math.min(#l, 10) do
                parts[i] = type(l[i]) == "number" and tostring(l[i]) or "0"
            end
            rows[#rows + 1] = "[" .. table.concat(parts, ",") .. "]"
        end
        out[#out + 1] = string.format('"%s":[%s]', id, table.concat(rows, ","))
    else
        out[#out + 1] = string.format('"%s":null', id)
    end
end
io.write("{{" .. table.concat(out, ",") .. "}}")
"""
        proc = subprocess.run([lua_bin, "-e", script], capture_output=True, text=True, check=True)
    raw = json.loads(proc.stdout)
    scale = 100.0 / 44.0
    result: dict[str, list[dict[str, Any]] | None] = {}
    for aid in animal_ids:
        rows = raw.get(aid)
        if not rows:
            result[aid] = None
            continue
        result[aid] = [
            {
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
            }
            for l in rows
        ]
    return result


def run_systematic_qa_audit(
    animal_id: str,
    kind: str,
    layers: list[dict[str, Any]],
    metrics: dict[str, Any],
    rgba_256: np.ndarray,
    meta: dict[str, Any],
    eye_groups: list[dict[str, Any]],
) -> dict[str, Any]:
    """
    Systematic anomaly self-audit across all 68+ species:
      1. MISSING_EYE: non-bus pet renders 0 eyes OR drops any Master eye (also verifies catchlight visibility!)
      2. MISSING_BRIGHT_FEATURE: bright white non-eye teeth/tusks/bandages/paws lost >60% area in render
      3. MISSING_SIGNATURE_SPOTS: high-contrast secondary color markings (deltaE>=28) lost >55% recall
      4. BROKEN_THIN_LIMBS: silhouette_iou < 0.91 OR bleed_ratio > 2.0% OR face_roi_psnr < 11.5 dB
    """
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

    flags: list[str] = []

    # 1. Eye Audit
    eyes_in_master = int(metrics.get("eyes_in_master", len(eye_groups)))
    eyes_rendered = int(metrics.get("eyes_rendered", 0))
    # Also verify every rendered eye actually has visible bright catchlight pixels in rendered_256
    eyes_visible_glints = 0
    for eg in eye_groups:
        ecx, ecy, ew, eh, _ = eg["iris_rect"]
        px = int(np.clip(round((ecx / 100.0 + 0.5) * 256.0), 0, 255))
        py = int(np.clip(round((0.5 - ecy / 100.0) * 256.0), 0, 255))
        rad = max(6, int(round(max(ew, eh) * 2.56 * 0.65)))
        y0, y1 = max(0, py - rad), min(256, py + rad + 1)
        x0, x1 = max(0, px - rad), min(256, px + rad + 1)
        patch_v = r_hsv[y0:y1, x0:x1, 2]
        patch_s = r_hsv[y0:y1, x0:x1, 1]
        if int(((patch_v >= 225) & (patch_s <= 45)).sum()) >= 4:
            eyes_visible_glints += 1

    eye_exempt = (kind not in ("pet", "token")) or (animal_id in ("bus",))
    if not eye_exempt:
        if eyes_rendered == 0 or eyes_rendered < eyes_in_master or eyes_visible_glints < eyes_in_master:
            flags.append("MISSING_EYE")

    # 2. Bright Feature Audit (white teeth, tusks, bandages, paws, bellies: >=50px true white)
    bright_t = t_fg & (~eye_dil) & (dist_in > 3.0) & (t_hsv[..., 2] >= 228) & (t_hsv[..., 1] <= 38)
    num_b, lbl_b, stats_b, _ = cv2.connectedComponentsWithStats(bright_t.astype(np.uint8), connectivity=8)
    bright_sig = np.zeros((256, 256), dtype=bool)
    for bi in range(1, num_b):
        if int(stats_b[bi, cv2.CC_STAT_AREA]) >= 50:
            bright_sig |= (lbl_b == bi)
    bright_px = int(bright_sig.sum())
    bright_recall = 1.0
    if bright_px >= 50:
        bright_r = r_fg & (r_hsv[..., 2] >= 190) & (r_hsv[..., 1] <= 78)
        # Allow 2px spatial tolerance for crisp sub-unit alignment
        bright_r_dil = cv2.dilate(bright_r.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        bright_recall = float((bright_sig & bright_r_dil).sum()) / float(bright_px)
        if bright_recall < 0.40:
            flags.append("MISSING_BRIGHT_FEATURE")

    # 3. High-Contrast Signature Spots/Markings Audit (spots, stripes, beaks, shells)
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

    # 4. Thin Limbs / Silhouette / Face Fidelity Audit
    iou = float(metrics["silhouette_iou"])
    bleed = float(metrics["bleed_ratio"])
    face_psnr = float(metrics["face_roi_psnr"])
    if iou < 0.91 or bleed > 0.020 or face_psnr < 11.5:
        flags.append("BROKEN_THIN_LIMBS")

    return {
        "eyes_in_master": eyes_in_master,
        "eyes_rendered": eyes_rendered,
        "eyes_visible_glints": eyes_visible_glints,
        "bright_feature_px": bright_px,
        "bright_feature_recall": round(bright_recall, 4),
        "signature_spots_px": sig_px,
        "signature_spots_recall": round(sig_recall, 4),
        "qa_flags": flags,
        "qa_pass": len(flags) == 0,
    }


def _fit_one_worker(task: dict[str, Any]) -> dict[str, Any]:
    """Worker executed inside ProcessPoolExecutor for a single animal."""
    animal_id: str = task["animal_id"]
    kind: str = task["kind"]
    master_path = Path(task["master_path"])
    out_dir = Path(task["out_dir"])
    fit_ready_dir = Path(task["fit_ready_dir"])
    budget: int = int(task["budget"])
    fitter_sha: str = task["fitter_sha256"]

    t0 = time.perf_counter()
    meta = preprocess_animal(animal_id, src_path=master_path, out_dir=fit_ready_dir, out_size=256)
    rgba_256 = np.asarray(Image.open(fit_ready_dir / f"{animal_id}.png").convert("RGBA"), dtype=np.uint8)
    weights_256 = np.load(fit_ready_dir / f"{animal_id}_weights.npy")

    fitter = PairedOutlineStructuralFitter(rgba_256, weights_256, meta, mode="B2", fit_size=128)
    layers, metrics = fitter.fit(max_layers=budget)
    qa_audit = run_systematic_qa_audit(animal_id, kind, layers, metrics, rgba_256, meta, fitter.eye_groups)
    total_sec = round(time.perf_counter() - t0, 2)
    metrics["total_sec"] = total_sec
    metrics["qa_audit"] = qa_audit

    payload = {
        "id": animal_id,
        "animal_id": animal_id,
        "kind": kind,
        "canvas": 100,
        "coord_span": 100.0,
        "mode": "B2",
        "budget": budget,
        "master_path": str(master_path),
        "master_sha256": sha256_file(master_path),
        "fitter_sha256": fitter_sha,
        "metrics": metrics,
        "layers": layers,
    }
    out_json = out_dir / f"{animal_id}.json"
    out_json.write_text(json.dumps(payload, indent=2), encoding="utf-8")
    return {
        "id": animal_id,
        "master_path": str(master_path),
        "fit_ready_png": str(fit_ready_dir / f"{animal_id}.png"),
        "out_json": str(out_json),
        "layers": layers,
        "metrics": metrics,
        "qa_audit": qa_audit,
    }


BG_COLORS: dict[str, tuple[int, int, int]] = {
    "grass": (0x7A, 0xC4, 0x54),
    "wood": (0xF2, 0xDF, 0xB8),
    "canyon": (0xB8, 0x84, 0x5E),
}


def render_batch_qa_sheet(
    batch_name: str,
    ordered_ids: list[str],
    results_by_id: dict[str, dict[str, Any]],
    v4_by_id: dict[str, list[dict[str, Any]] | None],
    out_path: Path,
) -> None:
    """
    Crisp batch visual QA contact sheet:
      Species & Metrics | Master | Old v4 (git 9459f58) | v6.4 Grass 110 | Wood 110 | Canyon 66 | Mirrored 66
    """
    font_title = get_font(15)
    font_head = get_font(13)
    font_small = get_font(11)
    font_tiny = get_font(10)

    pad = 16
    header_h = 62
    row_h = 136
    info_w = 215
    col_ws = [info_w, 124, 124, 124, 124, 92, 92]
    total_w = pad * 2 + sum(col_ws)
    total_h = header_h + len(ordered_ids) * row_h + pad

    sheet = Image.new("RGBA", (total_w, total_h), (0x24, 0x20, 0x1D, 255))
    draw = ImageDraw.Draw(sheet)

    n_pass = sum(1 for aid in ordered_ids if results_by_id[aid]["qa_audit"]["qa_pass"])
    avg_iou = float(np.mean([results_by_id[aid]["metrics"]["silhouette_iou"] for aid in ordered_ids]))
    avg_wpsnr = float(np.mean([results_by_id[aid]["metrics"]["weighted_psnr"] for aid in ordered_ids]))
    draw.text(
        (pad, 12),
        f"Batch [{batch_name}] · v6.4 QA ({len(ordered_ids)} pets | PASS {n_pass}/{len(ordered_ids)} | IoU {avg_iou*100:.1f}% | wPSNR {avg_wpsnr:.2f}dB)",
        fill=(0xFF, 0xF5, 0xE1, 255),
        font=font_title,
    )

    headers = [
        "Species & Metrics",
        "Master",
        "Old v4 (9459f58)",
        "v6.4 Grass 110",
        "v6.4 Wood 110",
        "Canyon 66",
        "Mirrored 66",
    ]
    cx = pad
    for h_txt, cw in zip(headers, col_ws):
        draw.text((cx + 4, 40), h_txt, fill=(0xDE, 0xC4, 0x9C, 255), font=font_head)
        cx += cw

    for r_idx, aid in enumerate(ordered_ids):
        res = results_by_id[aid]
        m = res["metrics"]
        qa = res["qa_audit"]
        layers = res["layers"]
        v4_layers = v4_by_id.get(aid)
        ry = header_h + r_idx * row_h

        draw.rounded_rectangle(
            [pad - 4, ry + 2, total_w - pad + 4, ry + row_h - 4],
            radius=10,
            fill=(0x2E, 0x29, 0x24, 255),
            outline=(0x4A, 0x42, 0x3A, 255) if qa["qa_pass"] else (0xE0, 0x6C, 0x55, 255),
            width=1 if qa["qa_pass"] else 2,
        )

        # Col 0: Species & Metrics + QA badge
        x0 = pad + 6
        draw.text((x0, ry + 8), f"{aid.upper()} ({m['layers']}L)", fill=(0xFF, 0xF5, 0xE1, 255), font=font_head)
        qa_txt = "QA: PASS" if qa["qa_pass"] else "QA: " + ",".join(qa["qa_flags"])
        qa_col = (0x8D, 0xE3, 0x82, 255) if qa["qa_pass"] else (0xFF, 0x8A, 0x75, 255)
        draw.text((x0, ry + 26), qa_txt[:30], fill=qa_col, font=font_tiny)
        draw.text(
            (x0, ry + 44),
            f"IoU: {m['silhouette_iou']*100:.1f}%  Bleed: {m['bleed_ratio']*100:.2f}%",
            fill=(0x8D, 0xE3, 0x82, 255) if m["silhouette_iou"] >= 0.94 else (0xFF, 0xD1, 0x66, 255),
            font=font_small,
        )
        draw.text(
            (x0, ry + 62),
            f"wPSNR: {m['weighted_psnr']:.2f}dB  Face: {m['face_roi_psnr']:.2f}dB",
            fill=(0xF0, 0xE4, 0xD2, 255),
            font=font_small,
        )
        draw.text(
            (x0, ry + 80),
            f"Eyes: {qa['eyes_rendered']}/{qa['eyes_in_master']} (vis {qa['eyes_visible_glints']})  Spikes: {m.get('spiky_peaks_detected', 0)}",
            fill=(0xCF, 0xC1, 0xAE, 255),
            font=font_small,
        )
        draw.text(
            (x0, ry + 98),
            f"BrightRec: {qa['bright_feature_recall']*100:.0f}%  SpotRec: {qa['signature_spots_recall']*100:.0f}%",
            fill=(0xB8, 0xAA, 0x97, 255),
            font=font_tiny,
        )
        draw.text(
            (x0, ry + 114),
            f"Time: {m['runtime_sec']:.1f}s (tot {m.get('total_sec', m['runtime_sec']):.1f}s)",
            fill=(0x9E, 0x92, 0x82, 255),
            font=font_tiny,
        )

        # Col 1: Master (Fit-Ready zero-fringe on grass so visual comparison is 1:1 aligned!)
        col_x = pad + col_ws[0]
        fr_im = Image.open(res["fit_ready_png"]).convert("RGBA").resize((110, 110), Image.Resampling.LANCZOS)
        paste_tile(sheet, draw, col_x + 4, ry + 12, 110, BG_COLORS["grass"], fr_im)

        # Col 2: Old v4 (git 9459f58) on Wood
        col_x += col_ws[1]
        if v4_layers:
            v4_im = render_layers_rgba(v4_layers, 110, bg_rgba=(0, 0, 0, 0), supersample=2)
            paste_tile(sheet, draw, col_x + 4, ry + 12, 110, BG_COLORS["wood"], v4_im)
        else:
            blank = Image.new("RGBA", (110, 110), (0, 0, 0, 0))
            paste_tile(sheet, draw, col_x + 4, ry + 12, 110, BG_COLORS["wood"], blank)
            draw.text((col_x + 28, ry + 58), "N/A (new)", fill=(0x66, 0x58, 0x48, 255), font=font_small)

        # Col 3: v6.4 Grass 110
        col_x += col_ws[2]
        v6_110 = render_layers_rgba(layers, 110, bg_rgba=(0, 0, 0, 0), supersample=2)
        paste_tile(sheet, draw, col_x + 4, ry + 12, 110, BG_COLORS["grass"], v6_110)

        # Col 4: v6.4 Wood 110
        col_x += col_ws[3]
        paste_tile(sheet, draw, col_x + 4, ry + 12, 110, BG_COLORS["wood"], v6_110)

        # Col 5: v6.4 Canyon 66
        col_x += col_ws[4]
        v6_66 = render_layers_rgba(layers, 66, bg_rgba=(0, 0, 0, 0), supersample=2)
        paste_tile(sheet, draw, col_x + 10, ry + 34, 66, BG_COLORS["canyon"], v6_66)

        # Col 6: v6.4 Mirrored 66
        col_x += col_ws[5]
        v6_mir66 = render_layers_rgba(layers, 66, bg_rgba=(0, 0, 0, 0), mirrored=True, supersample=2)
        paste_tile(sheet, draw, col_x + 10, ry + 34, 66, BG_COLORS["canyon"], v6_mir66)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(out_path)


def main() -> int:
    parser = argparse.ArgumentParser(description="Fast parallel v6.4 batch native portrait fitter & QA auditor")
    parser.add_argument("--batch", required=True, help="Batch name (e.g. 0_verify, t1_pets)")
    parser.add_argument("--masters", type=Path, default=DEFAULT_MASTERS_DIR, help="Directory containing master artworks")
    parser.add_argument("--ids", required=True, help="Comma-separated list of animal IDs")
    parser.add_argument("--out", type=Path, required=True, help="Output directory for fitted JSONs, QA sheet, and metrics")
    parser.add_argument("--budget", type=int, default=44, help="Max native layers per portrait (default: 44)")
    parser.add_argument("--workers", type=int, default=0, help="Parallel worker count (0 = auto CPU count)")
    parser.add_argument("--kind", type=str, default="pet", help="Entity kind (pet, token, food, or auto)")
    parser.add_argument("--v4-commit", type=str, default="9459f58", help="Git commit for Old v4 comparison column")
    args = parser.parse_args()

    ordered_ids = [s.strip() for s in args.ids.split(",") if s.strip()]
    if not ordered_ids:
        raise ValueError("No valid IDs provided to --ids")

    args.out.mkdir(parents=True, exist_ok=True)
    fit_ready_dir = args.out / "_fit_ready"
    fit_ready_dir.mkdir(parents=True, exist_ok=True)

    fitter_sha = sha256_file(FITTER_PATH)
    n_workers = args.workers if args.workers > 0 else max(1, min(len(ordered_ids), os.cpu_count() or 2))

    kind_by_id: dict[str, str] = {}
    tasks: list[dict[str, Any]] = []
    for aid in ordered_ids:
        mp = locate_master_image(aid, args.masters)
        k_aid = resolve_entity_kind(aid, args.kind)
        kind_by_id[aid] = k_aid
        tasks.append({
            "animal_id": aid,
            "kind": k_aid,
            "master_path": str(mp),
            "out_dir": str(args.out),
            "fit_ready_dir": str(fit_ready_dir),
            "budget": args.budget,
            "fitter_sha256": fitter_sha,
        })

    print(
        f"[batch_fit] batch={args.batch} count={len(ordered_ids)} budget={args.budget}L "
        f"workers={n_workers} fitter_sha={fitter_sha[:12]}"
    )

    t_wall0 = time.perf_counter()
    results_by_id: dict[str, dict[str, Any]] = {}

    if n_workers == 1:
        for task in tasks:
            res = _fit_one_worker(task)
            results_by_id[res["id"]] = res
            m, qa = res["metrics"], res["qa_audit"]
            flag_str = "PASS" if qa["qa_pass"] else ",".join(qa["qa_flags"])
            print(
                f"  [OK] {res['id']:14s} | {m['layers']:2d}L | IoU={m['silhouette_iou']*100:5.1f}% "
                f"Bleed={m['bleed_ratio']*100:4.2f}% wPSNR={m['weighted_psnr']:5.2f}dB "
                f"Face={m['face_roi_psnr']:5.2f}dB Eyes={qa['eyes_rendered']}/{qa['eyes_in_master']} "
                f"Time={m['runtime_sec']:4.1f}s QA={flag_str}",
                flush=True,
            )
    else:
        with ProcessPoolExecutor(max_workers=n_workers) as pool:
            fut_map = {pool.submit(_fit_one_worker, t): t["animal_id"] for t in tasks}
            for fut in as_completed(fut_map):
                res = fut.result()
                results_by_id[res["id"]] = res
                m, qa = res["metrics"], res["qa_audit"]
                flag_str = "PASS" if qa["qa_pass"] else ",".join(qa["qa_flags"])
                print(
                    f"  [OK] {res['id']:14s} | {m['layers']:2d}L | IoU={m['silhouette_iou']*100:5.1f}% "
                    f"Bleed={m['bleed_ratio']*100:4.2f}% wPSNR={m['weighted_psnr']:5.2f}dB "
                    f"Face={m['face_roi_psnr']:5.2f}dB Eyes={qa['eyes_rendered']}/{qa['eyes_in_master']} "
                    f"Time={m['runtime_sec']:4.1f}s QA={flag_str}",
                    flush=True,
                )

    wall_sec = round(time.perf_counter() - t_wall0, 2)

    # Load Old v4 layers for visual QA contact sheet
    v4_by_id = load_v4_batch_from_commit(ordered_ids, kind_by_id=kind_by_id, commit=args.v4_commit)
    qa_png = args.out / f"batch_{args.batch}_qa.png"
    render_batch_qa_sheet(args.batch, ordered_ids, results_by_id, v4_by_id, qa_png)

    # Write batch summary metrics JSON
    per_animal: dict[str, Any] = {}
    flagged: dict[str, list[str]] = {}
    for aid in ordered_ids:
        r = results_by_id[aid]
        m = r["metrics"]
        qa = r["qa_audit"]
        per_animal[aid] = {
            "layers": m["layers"],
            "silhouette_iou": m["silhouette_iou"],
            "bleed_ratio": m["bleed_ratio"],
            "weighted_psnr": m["weighted_psnr"],
            "face_roi_psnr": m["face_roi_psnr"],
            "fg_psnr": m["fg_psnr"],
            "runtime_sec": m["runtime_sec"],
            "total_sec": m.get("total_sec", m["runtime_sec"]),
            "outline_t_u": m.get("outline_t_u"),
            "spiky_peaks_detected": m.get("spiky_peaks_detected", 0),
            "eyes_in_master": qa["eyes_in_master"],
            "eyes_rendered": qa["eyes_rendered"],
            "eyes_visible_glints": qa["eyes_visible_glints"],
            "bright_feature_recall": qa["bright_feature_recall"],
            "signature_spots_recall": qa["signature_spots_recall"],
            "qa_pass": qa["qa_pass"],
            "qa_flags": qa["qa_flags"],
            "json_path": r["out_json"],
            "master_path": r["master_path"],
        }
        if not qa["qa_pass"]:
            flagged[aid] = qa["qa_flags"]

    ious = [per_animal[a]["silhouette_iou"] for a in ordered_ids]
    bleeds = [per_animal[a]["bleed_ratio"] for a in ordered_ids]
    wpsnrs = [per_animal[a]["weighted_psnr"] for a in ordered_ids]
    fpsnrs = [per_animal[a]["face_roi_psnr"] for a in ordered_ids]

    summary = {
        "batch": args.batch,
        "kind": args.kind,
        "budget": args.budget,
        "fitter_version": "v6.4",
        "fitter_sha256": fitter_sha,
        "count": len(ordered_ids),
        "wall_time_sec": wall_sec,
        "workers": n_workers,
        "qa_pass_count": len(ordered_ids) - len(flagged),
        "flagged_animals": flagged,
        "averages": {
            "silhouette_iou": round(float(np.mean(ious)), 4),
            "bleed_ratio": round(float(np.mean(bleeds)), 4),
            "weighted_psnr": round(float(np.mean(wpsnrs)), 2),
            "face_roi_psnr": round(float(np.mean(fpsnrs)), 2),
        },
        "min_silhouette_iou": round(float(np.min(ious)), 4),
        "max_bleed_ratio": round(float(np.max(bleeds)), 4),
        "qa_sheet_png": str(qa_png),
        "animals": per_animal,
    }
    metrics_json = args.out / f"batch_{args.batch}_metrics.json"
    metrics_json.write_text(json.dumps(summary, indent=2), encoding="utf-8")

    print("\n=== BATCH QA SUMMARY ===")
    print(
        f"Batch '{args.batch}': {summary['qa_pass_count']}/{summary['count']} QA PASS | "
        f"avg IoU={summary['averages']['silhouette_iou']*100:.2f}% | "
        f"avg Bleed={summary['averages']['bleed_ratio']*100:.2f}% | "
        f"avg wPSNR={summary['averages']['weighted_psnr']:.2f}dB | "
        f"avg FacePSNR={summary['averages']['face_roi_psnr']:.2f}dB | "
        f"wall={wall_sec:.1f}s"
    )
    if flagged:
        print("FLAGGED ANIMALS REQUIRING ATTENTION:")
        for aid, fl in flagged.items():
            print(f"  - {aid}: {', '.join(fl)}")
    else:
        print("ZERO ANOMALIES FLAGGED! All eyes, bright features, signature markings, and silhouettes verified clean.")
    print(f"QA sheet:     {qa_png}")
    print(f"Metrics JSON: {metrics_json}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
