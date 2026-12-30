"""Extract zero-halo straight-alpha PNG cutouts for all 8 Wave C Chomper-family plants
from the two generated PvZ2 2x2 magenta-backdrop sheets.

Outputs under blender_assets/source_parts/wave4/:
  - Sheet 1: chomper, pea_chomper, nut_chomper, super_chomper
  - Sheet 2: sun_chomper, potato_chomper, cherry_chomper, ultimate_chomper

Run:
  python tools/blender/extract_wave4_chomper_parts.py --source-dir <artifact_dir>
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

from extract_wave3_parts import _extract_region  # noqa: E402

REPO_ROOT = THIS_DIR.parents[1]
DEFAULT_SOURCE_DIR = Path(
    os.environ.get(
        "PVZ_ART_SHEETS_DIR",
        r"C:\Users\Adria\.gemini\antigravity\brain\f82252e7-5407-44bf-80ea-6b10d25182d9",
    )
)
OUT_DIR = REPO_ROOT / "blender_assets" / "source_parts" / "wave4"


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--source-dir", type=Path, default=DEFAULT_SOURCE_DIR)
    args = p.parse_args()
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    sheets: list[tuple[str, list[str]]] = [
        (
            "pvz2_chomper_fusions_sheet_1798620457776.jpg",
            ["chomper", "pea_chomper", "nut_chomper", "super_chomper"],
        ),
        (
            "chomper_fusions_2x2_sheet_1798619986141.jpg",
            ["sun_chomper", "potato_chomper", "cherry_chomper", "ultimate_chomper"],
        ),
    ]

    for filename, names in sheets:
        src_path = args.source_dir / filename
        im = Image.open(src_path).convert("RGBA")
        w, h = im.size
        hw, hh = w // 2, h // 2
        boxes = [
            (0, 0, hw, hh),
            (hw, 0, w, hh),
            (0, hh, hw, h),
            (hw, hh, w, h),
        ]
        for cid, box in zip(names, boxes):
            out_im = _extract_region(im, box, max_dim=360)
            out_im.save(OUT_DIR / f"{cid}.png")
            print(f"[EXTRACTED] {cid:24s} -> {out_im.size}")


if __name__ == "__main__":
    main()
