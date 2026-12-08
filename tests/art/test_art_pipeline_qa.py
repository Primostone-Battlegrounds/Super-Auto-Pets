#!/usr/bin/env python3
"""
Automated anti-example, QA gate, provenance, and clean-environment reproducibility tests
for the Super Auto Pets v7.0 native art pipeline (A4, A6, A8).
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import cv2
import numpy as np

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
ART_FIT_DIR = REPO_ROOT / "scripts" / "art_fit"
if str(ART_FIT_DIR) not in sys.path:
    sys.path.insert(0, str(ART_FIT_DIR))

import primitives
from fitter import extract_eye_groups, extract_face_features
from qa_gate import VERIFIED_PRIMITIVES, _count_significant_components, run_qa_audit, validate_export_gate
from render_utils import load_lua_portraits


def _draw_synthetic_colored_eye_with_body_highlight() -> np.ndarray:
    """
    Build a 256x256 synthetic RGBA character:
      - Olive-green body on left/center with a dark carapace patch containing a crisp bright white
        specular highlight (the exact trap that caused legacy Step A to hijack eyes & skip Step B!).
      - Rounded head on right with a vivid chartreuse colored compound eye (#B4F030) framed by a
        dark rim, enclosing a dark pupil and bright white catchlight.
    """
    rgba = np.zeros((256, 256, 4), dtype=np.uint8)
    # Torso (left-center)
    cv2.ellipse(rgba, (105, 145), (62, 46), 0, 0, 360, (42, 26, 18, 255), -1)
    cv2.ellipse(rgba, (105, 145), (56, 40), 0, 0, 360, (125, 148, 102, 255), -1)
    # Dark body carapace patch + bright white specular highlight on LEFT body (hijack trap!)
    cv2.circle(rgba, (80, 142), 11, (28, 18, 12, 255), -1)
    cv2.circle(rgba, (78, 139), 3, (255, 255, 255, 255), -1)
    # Head (upper-right)
    cv2.circle(rgba, (172, 118), 42, (42, 26, 18, 255), -1)
    cv2.circle(rgba, (172, 118), 36, (132, 156, 108, 255), -1)
    # Vivid chartreuse compound eye inside head (center px=(178, 116) -> world x=+19.5, y=+4.7)
    cv2.circle(rgba, (178, 116), 20, (35, 22, 15, 255), -1)      # dark rim
    cv2.circle(rgba, (178, 116), 16, (180, 240, 48, 255), -1)    # chartreuse iris
    cv2.circle(rgba, (182, 116), 6, (25, 16, 10, 255), -1)       # dark pupil
    cv2.circle(rgba, (174, 109), 3, (255, 255, 255, 255), -1)    # white catchlight
    return rgba


def _draw_synthetic_boar_snout_trap() -> np.ndarray:
    """
    Build a 256x256 synthetic RGBA boar-like creature with:
      - Two real dark eyes with white catchlights high on the forehead (y_norm ~ +10)
      - A protruding snout on the lower-right containing a dark nostril with a bright highlight trap
    """
    rgba = np.zeros((256, 256, 4), dtype=np.uint8)
    # Body + head
    cv2.ellipse(rgba, (118, 142), (72, 52), 0, 0, 360, (38, 22, 15, 255), -1)
    cv2.ellipse(rgba, (118, 142), (65, 45), 0, 0, 360, (168, 72, 42, 255), -1)
    cv2.circle(rgba, (168, 116), 44, (38, 22, 15, 255), -1)
    cv2.circle(rgba, (168, 116), 38, (174, 78, 46, 255), -1)
    # Real eyes high on forehead: px=(154, 102) & (186, 102) -> world (+10.2, +10.2) & (+22.7, +10.2)
    for ex in (154, 186):
        cv2.circle(rgba, (ex, 102), 8, (24, 15, 10, 255), -1)
        cv2.circle(rgba, (ex - 2, 99), 2, (255, 255, 255, 255), -1)
    # Snout on lower-right: px=(208, 140) -> world (+31.2, -4.7) with dark nostril + highlight trap
    cv2.ellipse(rgba, (206, 140), (20, 14), 0, 0, 360, (38, 22, 15, 255), -1)
    cv2.ellipse(rgba, (206, 140), (16, 10), 0, 0, 360, (226, 164, 118, 255), -1)
    cv2.circle(rgba, (206, 140), 7, (24, 15, 10, 255), -1)
    cv2.circle(rgba, (205, 138), 2, (255, 255, 255, 255), -1)
    return rgba


class ArtPipelineQATests(unittest.TestCase):
    def test_mirrored_asymmetric_sprite_matches_parent_reflection(self) -> None:
        # An asymmetric trimmed sprite with non-uniform scale and 3D rotation.
        alpha = np.zeros((21, 35), dtype=np.float32)
        alpha[2:19, 3:12] = 1.0
        alpha[13:18, 12:30] = 0.7
        layer = {"image": 100181, "x": 6.3, "y": -3.5, "w": 41.1, "h": 24.3,
                 "rz": 37, "rx": 17, "ry": 23, "r": 100, "g": 60, "b": 27}

        with patch.object(primitives, "load_restored_sprite_alpha", return_value=alpha):
            for size in (62, 95, 125):
                right = np.asarray(primitives.render_layers_rgba([layer], size))
                left = np.asarray(primitives.render_layers_rgba([layer], size, mirrored=True))
                np.testing.assert_array_equal(left, right[:, ::-1])

    @unittest.skipUnless(any(shutil.which(lua) for lua in ("lua5.4", "lua5.3", "lua")), "Lua not installed")
    def test_launch_portrait_head_coverage_and_dirty_rat_tail_island(self) -> None:
        portraits = load_lua_portraits(REPO_ROOT, ["otter", "dirty_rat"])
        for name, head_roi in (("otter", (270, 55, 290, 77)), ("dirty_rat", (317, 102, 332, 119))):
            with self.subTest(portrait=name):
                canvas, layers = portraits[name]
                rgba = primitives.render_layers_rgba(layers, 400, coord_span=canvas, supersample=4)
                solid = (np.asarray(rgba.getchannel("A")) >= 128).astype(np.uint8)
                exterior = np.pad(solid, 1)
                cv2.floodFill(exterior, None, (0, 0), 2, flags=4)
                x0, y0, x1, y1 = head_roi
                enclosed_gap = (exterior[1:-1, 1:-1] == 0)[y0:y1, x0:x1]
                self.assertEqual(_count_significant_components(enclosed_gap, min_area=8), 0)
                # The large open area between the tail and body remains exterior.
                self.assertEqual(exterior[260, 96], 2)
                if name == "dirty_rat":
                    self.assertEqual(_count_significant_components(solid, min_area=16), 1)

    def test_colored_eye_not_hijacked_by_body_highlight(self) -> None:
        """Anti-example 1: body dark+white highlight MUST NOT hijack eyes or skip colored-eye detection."""
        rgba = _draw_synthetic_colored_eye_with_body_highlight()
        # Inject the body specular highlight explicitly into catchlights (worst-case hijack trap!)
        body_trap_catchlights = [{
            "x_px": 78.0,
            "y_px": 139.0,
            "x_norm": (78.0 / 256.0 - 0.5) * 100.0,
            "y_norm": (0.5 - 139.0 / 256.0) * 100.0,
            "area_px": 28,
        }]

        # 1a. Even WITHOUT an anchor, joint head-region scoring must select the colored eye on the head!
        auto_eyes = extract_eye_groups(rgba, body_trap_catchlights, face_roi_meta=None, anchor=None)
        self.assertGreaterEqual(len(auto_eyes), 1, "Expected colored eye to be detected in automatic mode")
        primary = auto_eyes[0]
        self.assertIsNotNone(primary["iris_rgb"], "Colored eye must NOT be skipped due to body highlight")
        self.assertGreater(primary["iris_rect"][0], 5.0, "Eye must be on head (right), not hijacked by left body")

        # 1b. WITH semantic anchor, strictly returns 1 colored eye inside head_bbox
        anchor = {
            "animal_id": "synthetic_zombie_cricket",
            "head_bbox": [2.0, -15.0, 42.0, 25.0],
            "visible_eyes": 1,
            "eye_style": "colored",
            "eye_color_hex": "#B4F030",
        }
        anchored_eyes = extract_eye_groups(rgba, body_trap_catchlights, face_roi_meta=None, anchor=anchor)
        self.assertEqual(len(anchored_eyes), 1)
        self.assertIsNotNone(anchored_eyes[0]["iris_rgb"])
        self.assertGreater(anchored_eyes[0]["iris_rect"][0], 10.0)

    def test_snout_exclusion_and_qa_gate_catches_defects(self) -> None:
        """Anti-example 2: snout anchor blocks snout-as-eye AND QA gate flags broken eyes & floating limbs."""
        rgba = _draw_synthetic_boar_snout_trap()
        anchor = {
            "animal_id": "synthetic_boar",
            "head_bbox": [2.0, -16.0, 44.0, 26.0],
            "visible_eyes": 2,
            "eye_style": "dark",
            "max_eye_dy": 3.5,
            "snout_or_beak_bbox": [24.0, -14.0, 44.0, 2.0],
        }
        eyes = extract_eye_groups(rgba, [], face_roi_meta=None, anchor=anchor)
        self.assertEqual(len(eyes), 2)
        for eg in eyes:
            ex, ey = eg["iris_rect"][0], eg["iris_rect"][1]
            self.assertGreater(ey, 4.0, f"Detected eye ({ex:.1f}, {ey:.1f}) must be above snout")

        # Now verify QA gate rejects intentionally sabotaged outputs:
        meta = {
            "outline_ink_rgb": [38, 22, 15],
            "palette_rgb": [[38, 22, 15], [174, 78, 46], [226, 164, 118], [255, 255, 255]],
            "anchor": anchor,
        }
        # Sabotage A: eye misclassified onto snout + floating disconnected limb layer!
        bad_layers = [
            {"image": 100002, "x": 0.0, "y": -5.0, "w": 60.0, "h": 45.0, "r": 174, "g": 78, "b": 46, "rz": 0.0},
            {"image": 100002, "x": -42.0, "y": -42.0, "w": 8.0, "h": 8.0, "r": 38, "g": 22, "b": 15, "rz": 0.0},  # floating!
        ]
        bad_metrics = {
            "layers": len(bad_layers),
            "silhouette_iou": 0.95,
            "bleed_ratio": 0.01,
            "face_roi_psnr": 14.0,
            "eyes_in_master": 2,
            "eyes_rendered": 1,
            "rendered_eyes": [{"x": 31.0, "y": -5.0, "w": 6.5, "h": 6.5, "style": "dark"}],
        }
        audit = run_qa_audit("boar", "pet", bad_layers, bad_metrics, rgba, meta, [], anchor=anchor)
        self.assertFalse(audit["qa_pass"])
        self.assertIn("SNOUT_MISCLASSIFIED_AS_EYE", audit["qa_flags"])
        self.assertIn("DISCONNECTED_LIMB", audit["qa_flags"])
        self.assertIn("MISSING_EYE", audit["qa_flags"])

    def test_emit_v5_lua_hard_refuses_qa_failed_assets(self) -> None:
        """Anti-example 3: emit-v5-lua.py MUST refuse to export any asset with qa_pass != true."""
        with tempfile.TemporaryDirectory(prefix="sap-ws5-qa-gate-") as tmp:
            tmp_dir = Path(tmp)
            sample_layer = {"image": 100002, "x": 0.0, "y": 0.0, "w": 30.0, "h": 30.0, "r": 120, "g": 80, "b": 60, "rz": 0.0}

            # Case A: qa_pass explicitly false
            bad_json = tmp_dir / "boar_bad.json"
            bad_json.write_text(json.dumps({
                "animal_id": "boar",
                "coord_span": 100.0,
                "qa_pass": False,
                "metrics": {
                    "layers": 1,
                    "silhouette_iou": 0.94,
                    "weighted_psnr": 20.0,
                    "qa_audit": {"qa_pass": False, "qa_flags": ["SNOUT_MISCLASSIFIED_AS_EYE"]},
                },
                "layers": [sample_layer],
            }), encoding="utf-8")

            # Case B: missing qa_audit completely
            no_qa_json = tmp_dir / "boar_no_qa.json"
            no_qa_json.write_text(json.dumps({
                "animal_id": "boar",
                "coord_span": 100.0,
                "metrics": {"layers": 1},
                "layers": [sample_layer],
            }), encoding="utf-8")

            # Copy Lua file to verify it is NOT modified on rejection
            lua_copy = tmp_dir / "art_turtle_t4_t6.lua"
            orig_bytes = (REPO_ROOT / "src" / "autopets" / "art_turtle_t4_t6.lua").read_bytes()
            lua_copy.write_bytes(orig_bytes)

            for jp in (bad_json, no_qa_json):
                proc = subprocess.run(
                    [sys.executable, str(REPO_ROOT / "scripts" / "emit-v5-lua.py"), "--patch-file", str(lua_copy), str(jp)],
                    cwd=str(REPO_ROOT),
                    capture_output=True,
                    text=True,
                )
                self.assertNotEqual(proc.returncode, 0, f"emit-v5-lua.py must fail on {jp.name}")
                self.assertIn("EXPORT BLOCKED BY ART QA GATE", proc.stderr)
                self.assertEqual(lua_copy.read_bytes(), orig_bytes, "Target Lua file must remain untouched on QA block")

            # Case C: Manifest marks asset qa_pass=false even if JSON claims true
            ok_json = tmp_dir / "boar_ok.json"
            ok_json.write_text(json.dumps({
                "animal_id": "boar",
                "coord_span": 100.0,
                "qa_pass": True,
                "metrics": {
                    "layers": 1,
                    "qa_audit": {"qa_pass": True, "qa_flags": []},
                },
                "layers": [sample_layer],
            }), encoding="utf-8")
            bad_manifest = tmp_dir / "manifest.json"
            bad_manifest.write_text(json.dumps({
                "assets": {"pet.boar": {"id": "boar", "qa_pass": False, "review_status": "rejected"}}
            }), encoding="utf-8")
            proc_m = subprocess.run(
                [sys.executable, str(REPO_ROOT / "scripts" / "emit-v5-lua.py"), "--manifest", str(bad_manifest), str(ok_json)],
                cwd=str(REPO_ROOT),
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(proc_m.returncode, 0, "emit-v5-lua.py must refuse manifest-rejected asset")
            self.assertIn("EXPORT BLOCKED BY ART QA GATE", proc_m.stderr)

    def test_tan_skin_not_falsely_matched_as_pink_blush_or_nose(self) -> None:
        """Regression test: warm orange-tan skin (e.g. Gorilla rgb=(216,164,120)) MUST NOT match blush or pink_nose."""
        rgba = np.zeros((256, 256, 4), dtype=np.uint8)
        # Slate-grey gorilla head silhouette + warm tan face mask & chest
        cv2.circle(rgba, (128, 128), 70, (40, 32, 28, 255), -1)
        cv2.circle(rgba, (128, 128), 62, (98, 108, 118, 255), -1)
        # Warm tan face skin (216, 164, 120) — previously falsely matched pink blush/nose!
        cv2.ellipse(rgba, (132, 126), (34, 38), 0, 0, 360, (216, 164, 120, 255), -1)
        # Two level dark eyes with white catchlights
        for ex in (118, 146):
            cv2.circle(rgba, (ex, 114), 6, (28, 20, 16, 255), -1)
            cv2.circle(rgba, (ex - 2, 112), 2, (255, 255, 255, 255), -1)

        anchor = {
            "animal_id": "synthetic_gorilla",
            "head_bbox": [-25.0, -25.0, 28.0, 28.0],
            "visible_eyes": 2,
            "eye_style": "dark",
        }
        eyes = extract_eye_groups(rgba, [], face_roi_meta=None, anchor=anchor)
        self.assertEqual(len(eyes), 2)
        meta = {
            "outline_ink_rgb": [40, 32, 28],
            "palette_rgb": [[40, 32, 28], [98, 108, 118], [216, 164, 120]],
        }
        feats = extract_face_features(rgba, meta, eyes, anchor=anchor)
        self.assertEqual(feats["blushes"], [], "Warm tan skin must NOT be detected as pink cheek blush")
        self.assertIsNone(feats["nose"], "Warm tan skin must NOT be detected as a pink nose heart")

        # Positive control: adding actual rosy-pink cheeks (245, 145, 150) below the eyes MUST populate feats["blushes"]!
        rgba_rosy = rgba.copy()
        cv2.circle(rgba_rosy, (112, 128), 7, (245, 145, 150, 255), -1)
        cv2.circle(rgba_rosy, (152, 128), 7, (245, 145, 150, 255), -1)
        feats_rosy = extract_face_features(rgba_rosy, meta, eyes, anchor=anchor)
        self.assertGreaterEqual(
            len(feats_rosy["blushes"]), 1,
            "Actual rosy-pink cheek pixels (245, 145, 150) must still be detected in feats['blushes']",
        )

    def test_thin_appendage_collapse_fails_qa_gate(self) -> None:
        """Regression test: collapsing thin antennae/legs into a round blob MUST trigger THIN_APPENDAGE_COLLAPSE."""
        rgba = np.zeros((256, 256, 4), dtype=np.uint8)
        # Compact olive body + head
        cv2.ellipse(rgba, (124, 138), (64, 44), 0, 0, 360, (42, 26, 18, 255), -1)
        cv2.ellipse(rgba, (124, 138), (58, 38), 0, 0, 360, (132, 156, 108, 255), -1)
        # Vivid colored compound eye on right head
        cv2.circle(rgba, (164, 126), 16, (36, 22, 14, 255), -1)
        cv2.circle(rgba, (164, 126), 12, (180, 240, 48, 255), -1)
        cv2.circle(rgba, (166, 126), 5, (24, 16, 10, 255), -1)
        cv2.circle(rgba, (160, 121), 2, (255, 255, 255, 255), -1)
        # Two long thin protruding antennae (top-right) + 3 thin protruding legs (bottom)
        cv2.line(rgba, (158, 96), (176, 42), (42, 26, 18, 255), 8)
        cv2.line(rgba, (176, 42), (192, 46), (42, 26, 18, 255), 8)
        cv2.line(rgba, (144, 96), (156, 48), (42, 26, 18, 255), 8)
        for lx in (82, 118, 154):
            cv2.line(rgba, (lx, 174), (lx - 10, 224), (42, 26, 18, 255), 8)
            cv2.line(rgba, (lx - 10, 224), (lx + 6, 226), (42, 26, 18, 255), 8)

        anchor = {
            "animal_id": "synthetic_cricket",
            "head_bbox": [0.0, -18.0, 42.0, 22.0],
            "visible_eyes": 1,
            "eye_style": "colored",
            "eye_color_hex": "#B4F030",
        }
        meta = {
            "outline_ink_rgb": [42, 26, 18],
            "palette_rgb": [[42, 26, 18], [132, 156, 108], [180, 240, 48]],
            "anchor": anchor,
        }
        # Potato-collapsed render: covers ONLY the oval torso + eye, missing all thin antennae & legs!
        potato_layers = [
            {"image": 100002, "x": -1.5, "y": -4.0, "w": 52.0, "h": 36.0, "r": 42, "g": 26, "b": 18, "rz": 0.0},
            {"image": 100002, "x": -1.5, "y": -4.0, "w": 46.0, "h": 30.0, "r": 132, "g": 156, "b": 108, "rz": 0.0},
            {"image": 100002, "x": 14.0, "y": 0.8, "w": 12.0, "h": 12.0, "r": 180, "g": 240, "b": 48, "rz": 0.0},
        ]
        metrics = {
            "layers": len(potato_layers),
            "silhouette_iou": 0.92,
            "bleed_ratio": 0.01,
            "face_roi_psnr": 14.0,
            "eyes_in_master": 1,
            "eyes_rendered": 1,
            "rendered_eyes": [{"x": 14.0, "y": 0.8, "w": 12.0, "h": 12.0, "style": "colored"}],
        }
        audit = run_qa_audit("zombie_cricket", "token", potato_layers, metrics, rgba, meta, [], anchor=anchor)
        self.assertFalse(audit["qa_pass"], "Potato-collapsed thin appendages MUST fail QA gate")
        self.assertIn("THIN_APPENDAGE_COLLAPSE", audit["qa_flags"])
        self.assertLess(audit["thin_appendage_recall"], 0.74)

    def test_manifest_truthful_provenance_and_sha256_integrity(self) -> None:
        """Verify truthful provenance & exact SHA-256 integrity for the committed v7 assets and historical verified keeps (68/68 audited)."""
        manifest = json.loads((REPO_ROOT / "art_work" / "asset_manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest.get("feature_branch"), "work/reasons-canvas")
        self.assertEqual(manifest.get("fitter_version"), "v7.0_anchored_paired_outline")
        self.assertEqual(
            manifest.get("fitter_sha256"),
            hashlib.sha256((REPO_ROOT / "scripts" / "art_fit" / "fitter.py").read_bytes()).hexdigest(),
        )
        self.assertEqual(
            manifest.get("preprocess_sha256"),
            hashlib.sha256((REPO_ROOT / "scripts" / "art_fit" / "preprocess.py").read_bytes()).hexdigest(),
        )
        self.assertEqual(
            manifest.get("qa_gate_sha256"),
            hashlib.sha256((REPO_ROOT / "scripts" / "art_fit" / "qa_gate.py").read_bytes()).hexdigest(),
        )

        rep7 = {"skunk", "penguin", "zombie_cricket", "gorilla", "boar", "elephant", "leopard"}
        m2_expected = {
            "sheep", "ram", "camel", "dog", "rat", "dodo", "crab",
            "cricket", "snail", "zombie_fly", "fly", "shark", "whale",
            "bison", "cow", "hippo", "mammoth", "deer", "wolverine", "squirrel",
            "cat", "tiger", "monkey", "parrot", "turkey", "dragon",
        }
        keep35_expected = {
            "peacock", "sloth", "dolphin", "ant", "armadillo", "badger", "beaver", "bee",
            "blowfish", "bus", "chick", "crocodile", "dirty_rat", "duck", "fish", "flamingo",
            "giraffe", "hedgehog", "horse", "kangaroo", "mosquito", "ox", "pig",
            "pigeon", "rabbit", "rhino", "rooster", "scorpion", "seal", "snake", "spider",
            "swan", "turtle", "worm",
        }
        seen_rep7 = set()
        seen_m2 = set()
        seen_keep = set()
        seen_head_refit = set()

        for key, entry in manifest["assets"].items():
            aid = entry["id"]
            if aid in rep7 or aid in m2_expected or aid == "otter":
                self.assertNotIn("style_reference", entry, f"Stale style_reference must be removed from {aid}")
                self.assertEqual(entry.get("master_recovery_status"), "committed_in_repo")
                self.assertIs(entry.get("qa_pass"), True)
                if aid in rep7:
                    seen_rep7.add(aid)
                    self.assertEqual(entry.get("source"), "regenerated_m1_v7")
                    self.assertEqual(entry.get("review_status"), "m1_verified")
                elif aid == "otter":
                    seen_head_refit.add(aid)
                    self.assertEqual(entry.get("source"), "task79_owner_reference")
                    self.assertEqual(entry["calibration"]["method"], "v7_anchored_local_head_refit")
                    self.assertLessEqual(entry["layer_count"], 44)
                else:
                    seen_m2.add(aid)
                    self.assertEqual(entry.get("source"), "regenerated_m2_v7")
                    self.assertEqual(entry.get("review_status"), "m2_verified")
                    self.assertEqual(entry.get("status"), "m2_verified")

                mp = REPO_ROOT / entry["master_artwork"]
                ap = REPO_ROOT / entry["anchor_file"]
                fp = REPO_ROOT / entry["fitted_json"]
                self.assertTrue(mp.is_file(), f"Missing committed master: {mp}")
                self.assertTrue(ap.is_file(), f"Missing committed anchor: {ap}")
                self.assertTrue(fp.is_file(), f"Missing committed fitted JSON: {fp}")
                self.assertEqual(hashlib.sha256(mp.read_bytes()).hexdigest(), entry["master_sha256"])
                self.assertEqual(hashlib.sha256(ap.read_bytes()).hexdigest(), entry["anchor_sha256"])
                self.assertEqual(hashlib.sha256(fp.read_bytes()).hexdigest(), entry["fitted_json_sha256"])
            else:
                seen_keep.add(aid)
                self.assertIn(aid, keep35_expected, f"Unexpected non-v7 asset: {aid}")
                self.assertEqual(entry.get("master_recovery_status"), "unrecovered_historical_session")
                self.assertEqual(entry.get("review_status"), "m2_visual_verified_keep")
                self.assertIsNone(entry.get("fitted_json_sha256"))

        self.assertEqual(seen_rep7, rep7)
        self.assertEqual(seen_m2, m2_expected)
        self.assertEqual(seen_keep, keep35_expected)
        self.assertEqual(seen_head_refit, {"otter"})
        self.assertEqual(len(seen_rep7 | seen_m2 | seen_keep | seen_head_refit), 68)

    def test_clean_env_reproducibility_without_tmp_probe_dir(self) -> None:
        """
        Clean-environment reproducibility test:
          - Verifies primitives.py never relies on `/tmp/sap-prim-probe`.
          - Runs batch_fit.py + emit-v5-lua.py from committed art_work/ inputs into a fresh temp dir
            with a clean SAP_PRIM_CACHE_DIR, producing QA-passing <=44L verified-primitive Lua!
        """
        cache_dirs = [str(p) for p in primitives.resolve_primitive_cache_dirs()]
        self.assertNotIn("/tmp/sap-prim-probe", cache_dirs)

        with tempfile.TemporaryDirectory(prefix="sap-ws5-repro-") as tmp:
            tmp_root = Path(tmp)
            out_dir = tmp_root / "out"
            prim_cache = tmp_root / "prim_cache"
            env = dict(os.environ)
            env["SAP_PRIM_CACHE_DIR"] = str(prim_cache)

            fit_proc = subprocess.run(
                [
                    sys.executable,
                    str(REPO_ROOT / "scripts" / "art_fit" / "batch_fit.py"),
                    "--batch", "repro_test",
                    "--masters-dir", str(REPO_ROOT / "art_work" / "masters"),
                    "--anchors-dir", str(REPO_ROOT / "art_work" / "anchors"),
                    "--ids", "zombie_cricket",
                    "--out-dir", str(out_dir),
                    "--budget", "44",
                    "--workers", "1",
                ],
                cwd=str(REPO_ROOT),
                env=env,
                capture_output=True,
                text=True,
                timeout=120,
            )
            self.assertEqual(fit_proc.returncode, 0, f"batch_fit failed:\n{fit_proc.stdout}\n{fit_proc.stderr}")

            fitted_json = out_dir / "zombie_cricket.json"
            self.assertTrue(fitted_json.is_file())
            payload = json.loads(fitted_json.read_text(encoding="utf-8"))
            ok, reasons = validate_export_gate(payload)
            self.assertTrue(ok, f"Reproduced zombie_cricket failed export gate: {reasons}")
            self.assertLessEqual(len(payload["layers"]), 44)
            for layer in payload["layers"]:
                self.assertIn(int(layer["image"]), VERIFIED_PRIMITIVES)

            # Emit Lua to stdout and verify valid P({...}) output
            emit_proc = subprocess.run(
                [sys.executable, str(REPO_ROOT / "scripts" / "emit-v5-lua.py"), str(fitted_json)],
                cwd=str(REPO_ROOT),
                env=env,
                capture_output=True,
                text=True,
                timeout=30,
            )
            self.assertEqual(emit_proc.returncode, 0, f"emit-v5-lua.py failed:\n{emit_proc.stderr}")
            self.assertIn("zombie_cricket = P({", emit_proc.stdout)


if __name__ == "__main__":
    unittest.main()
