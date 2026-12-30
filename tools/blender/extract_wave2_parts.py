"""Extract 16 zero-halo straight-alpha PNG cutouts for the Wave 2 Blender fusion batch.

Outputs under blender_assets/source_parts/wave2/:
  - Plants: pea_nut, cherry_nut, potato_nut, cherry_pea_nut, sun_nut,
            super_sun_nut, obsidian_wall_nut, pea_mine, head_solar_sunflower_cannon
  - Hybrid Zombies: head_cherry_shooter_zombie, head_wall_nut_zombie,
                    head_bucket_nut_zombie, head_sun_nut_zombie,
                    torso_cherry_zombie, torso_nut_zombie, torso_sun_zombie

Run:
  python tools/blender/extract_wave2_parts.py
"""

from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path
from PIL import Image

THIS_DIR = Path(__file__).resolve().parent
if str(THIS_DIR) not in sys.path:
    sys.path.insert(0, str(THIS_DIR))

from extract_hybrid_parts import _dilate_alpha_rgb, _remove_magenta_and_despill  # noqa: E402

REPO_ROOT = THIS_DIR.parents[1]
DEFAULT_SOURCE_DIR = Path(os.environ.get("PVZ_ART_SHEETS_DIR", str(REPO_ROOT / "blender_assets" / "raw_sheets")))
OUT_DIR = REPO_ROOT / "blender_assets" / "source_parts" / "wave2"

SHEETS: list[tuple[str, tuple[str, str, str, str], int]] = [
    ("hybrid_nuts_2x2_sheet_1798617397579.jpg", ("pea_nut", "cherry_nut", "potato_nut", "cherry_pea_nut"), 340),
    ("hybrid_plants_sheet_2x2_1798617414473.jpg", ("super_sun_nut", "obsidian_wall_nut", "pea_mine", "head_solar_sunflower_cannon"), 340),
    ("undead_hybrid_zombie_heads_sheet_1798617454670.jpg", ("head_cherry_shooter_zombie", "head_wall_nut_zombie", "head_bucket_nut_zombie", "head_sun_nut_zombie"), 340),
    ("pvz2_modular_sprites_sheet_1_1798617399066.jpg", ("torso_cherry_zombie", "torso_nut_zombie", "torso_sun_zombie", "sun_nut"), 340),
]


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--source-dir", type=Path, default=DEFAULT_SOURCE_DIR, help="Directory containing raw 2x2 art sheets")
    args = p.parse_args()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for sheet_name, names, max_dim in SHEETS:
        sheet_path = args.source_dir / sheet_name
        src = Image.open(sheet_path).convert("RGBA")
        w, h = src.size
        hw, hh = w // 2, h // 2
        quads = [
            (names[0], (0, 0, hw, hh)),
            (names[1], (hw, 0, w, hh)),
            (names[2], (0, hh, hw, h)),
            (names[3], (hw, hh, w, h)),
        ]
        for name, box in quads:
            clean = _remove_magenta_and_despill(src.crop(box))
            bbox = clean.getbbox()
            if bbox is None:
                raise RuntimeError(f"Empty cutout extracted for {name}")
            x0 = max(0, bbox[0] - 4)
            y0 = max(0, bbox[1] - 4)
            x1 = min(clean.width, bbox[2] + 4)
            y1 = min(clean.height, bbox[3] + 4)
            tight = clean.crop((x0, y0, x1, y1))
            scale = min(1.0, max_dim / float(max(tight.width, tight.height)))
            if scale < 1.0:
                nw = max(1, int(round(tight.width * scale)))
                nh = max(1, int(round(tight.height * scale)))
                tight = tight.resize((nw, nh), Image.Resampling.LANCZOS)
            tight = _dilate_alpha_rgb(tight, passes=4)
            tight.save(OUT_DIR / f"{name}.png")
            print(f"[EXTRACTED] {name:30s} -> {tight.size}")


if __name__ == "__main__":
    main()
