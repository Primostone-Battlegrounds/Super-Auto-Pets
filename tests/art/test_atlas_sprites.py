"""Exercise trimmed atlas layers using only synthetic local sprite caches."""

import json
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

ATLAS = runpy.run_path(str(Path(__file__).resolve().parents[2] / "scripts/render-turtle-atlas.py"))
restore = ATLAS["_restore_sprite"]
load = ATLAS["_load_sprite_mask"]


def metadata():
    return {
        "m_Rect": {"width": 10, "height": 9},
        "m_RD": {
            "textureRect": {"x": 400, "y": 500, "width": 3, "height": 2},
            "textureRectOffset": {"X": 2.5, "Y": 1.1},
        },
    }


class AtlasSprites(unittest.TestCase):
    def setUp(self):
        self.image = Image.new("RGBA", (3, 2), (200, 155, 95, 128))
        self.addCleanup(load.cache_clear)

    def test_bottom_offset_and_alpha_preserved(self):
        result = restore(self.image, metadata())
        self.assertEqual(result.size, (10, 9))
        self.assertEqual(result.getbbox(), (3, 6, 6, 8))
        self.assertEqual(result.getpixel((3, 6)), (200, 155, 95, 128))
        self.assertIs(restore(result, metadata()), result)

    def test_bad_dimensions_do_not_silently_crop(self):
        with self.assertRaises(ValueError):
            restore(Image.new("RGBA", (4, 2)), metadata())
        bad = metadata()
        bad["m_RD"]["textureRectOffset"]["X"] = 9
        with self.assertRaises(ValueError):
            restore(self.image, bad)

    def test_simulator_cache_pairs_stay_within_provider(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict("os.environ", {"MILIASTRA_SIM_SCRATCH": tmp}):
            root = Path(tmp) / "image-cache"
            for path in ("sprite-v1/one", "border-v1/two", "border-v1/one"):
                (root / path).mkdir(parents=True)
            self.image.save(root / "sprite-v1/one/999999.png")
            (root / "border-v1/two/999999.json").write_text(json.dumps(metadata()))
            with self.assertRaises(FileNotFoundError):
                load(999999)
            (root / "border-v1/one/999999.json").write_text(json.dumps(metadata()))
            self.assertEqual(load(999999).getbbox(), (3, 6, 6, 8))

    def test_rotated_and_mirrored_trim_matches_full_canvas(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict("os.environ", {"SAP_PRIM_CACHE_DIR": tmp}):
            root = Path(tmp)
            full = Image.new("RGBA", (10, 9))
            full.paste(self.image, (3, 6))
            for sprite_id, image in ((999998, self.image), (999999, full)):
                image.save(root / f"{sprite_id}.png")
                (root / f"{sprite_id}.json").write_text(json.dumps(metadata()))
            render = ATLAS["render_portrait"]
            layer = [0, 0, 40, 36, 128, 128, 255, 35]
            a = render([[999998, *layer]], 66, mirrored=True)
            b = render([[999999, *layer]], 66, mirrored=True)
            self.assertIsNotNone(a.getbbox())
            self.assertEqual(a.tobytes(), b.tobytes())


if __name__ == "__main__":
    unittest.main()
