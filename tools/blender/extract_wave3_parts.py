"""Extract zero-halo straight-alpha PNG cutouts for Wave B (and Wave C/D zombie parts)
from the generated PvZ2 magenta-backdrop sheets.

Outputs under blender_assets/source_parts/wave3/:
  - Plants: split_pea, cherry_split, ultimate_gatling, ultimate_sun_nut
  - Zombies & Props: prop_screen_door, prop_cherry_newspaper, head_cherry_paper_zombie,
                     head_iron_pea_zombie, torso_iron_pea_zombie,
                     head_doll_diamond, prop_diamond_box

Run:
  python tools/blender/extract_wave3_parts.py --source-dir <artifact_dir>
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
DEFAULT_SOURCE_DIR = Path(
    os.environ.get(
        "PVZ_ART_SHEETS_DIR",
        r"C:\Users\Adria\.gemini\antigravity\brain\f82252e7-5407-44bf-80ea-6b10d25182d9",
    )
)
OUT_DIR = REPO_ROOT / "blender_assets" / "source_parts" / "wave3"


def _extract_region(img: Image.Image, box: tuple[int, int, int, int], max_dim: int = 340, crop_bottom_ratio: float = 0.0) -> Image.Image:
    clean = _remove_magenta_and_despill(img.crop(box))
    bbox = clean.getbbox()
    if bbox is None:
        raise RuntimeError(f"Empty cutout extracted for box {box}")
    x0 = max(0, bbox[0] - 4)
    y0 = max(0, bbox[1] - 4)
    x1 = min(clean.width, bbox[2] + 4)
    y1 = min(clean.height, bbox[3] + 4)
    if crop_bottom_ratio > 0.0:
        h_crop = y1 - y0
        y1 = y0 + max(16, int(round(h_crop * (1.0 - crop_bottom_ratio))))
    tight = clean.crop((x0, y0, x1, y1))
    # Re-tighten after optional bottom crop
    bbox2 = tight.getbbox()
    if bbox2 is not None:
        tight = tight.crop((max(0, bbox2[0] - 3), max(0, bbox2[1] - 3), min(tight.width, bbox2[2] + 3), min(tight.height, bbox2[3] + 3)))
    scale = min(1.0, max_dim / float(max(tight.width, tight.height)))
    if scale < 1.0:
        nw = max(1, int(round(tight.width * scale)))
        nh = max(1, int(round(tight.height * scale)))
        tight = tight.resize((nw, nh), Image.Resampling.LANCZOS)
    return _dilate_alpha_rgb(tight, passes=4)


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--source-dir", type=Path, default=DEFAULT_SOURCE_DIR)
    args = p.parse_args()
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Wave B Plants 2x2 sheet (Split Pea, Cherry Split, Ultimate Cherry Gatling, Ultimate Sun-Nut)
    plants_sheet = args.source_dir / "pvz2_hybrid_sprites_sheet_2_1798619941545.jpg"
    psrc = Image.open(plants_sheet).convert("RGBA")
    pw, ph = psrc.size
    phw, phh = pw // 2, ph // 2
    plant_quads = [
        ("split_pea", (0, 0, phw, phh)),
        ("cherry_split", (phw, 0, pw, phh)),
        ("ultimate_gatling", (0, phh, phw, ph)),
        ("ultimate_sun_nut", (phw, phh, pw, ph)),
    ]
    for name, box in plant_quads:
        out_im = _extract_region(psrc, box, max_dim=360)
        out_im.save(OUT_DIR / f"{name}.png")
        print(f"[EXTRACTED] {name:28s} -> {out_im.size}")

    # 2. Wave B-D Modular Zombie Assets sheet (each right/bottom quadrant has 2 clean side-by-side items!)
    z_sheet = args.source_dir / "pvz2_modular_zombie_assets_sheet_1798619897142.jpg"
    zsrc = Image.open(z_sheet).convert("RGBA")
    zw, zh = zsrc.size
    zhw, zhh = zw // 2, zh // 2

    zombie_cuts: list[tuple[str, tuple[int, int, int, int], float]] = [
        # Top-Left: Screen Door Shield
        ("prop_screen_door", (0, 0, zhw, zhh), 0.0),
        # Top-Right Left half: Explosive Cherry Newspaper; Right half: Furious Glasses Head
        ("prop_cherry_newspaper", (zhw, 0, int(zw * 0.745), zhh), 0.0),
        ("head_cherry_paper_zombie", (int(zw * 0.745), 0, zw, zhh), 0.0),
        # Bottom-Left Left half: Iron Pea Head (trim bottom leaf pedestal); Right half: Riveted Suit Torso
        ("head_iron_pea_zombie", (0, zhh, int(zw * 0.25), zh), 0.28),
        ("torso_iron_pea_zombie", (int(zw * 0.25), zhh, zhw, zh), 0.0),
        # Bottom-Right Left half: Diamond Crown Zombie Head; Right half: Crystal Jack-in-the-Box
        ("head_doll_diamond", (zhw, zhh, int(zw * 0.748), zh), 0.0),
        ("prop_diamond_box", (int(zw * 0.748), zhh, zw, zh), 0.0),
    ]
    for name, box, trim_bot in zombie_cuts:
        out_im = _extract_region(zsrc, box, max_dim=320, crop_bottom_ratio=trim_bot)
        out_im.save(OUT_DIR / f"{name}.png")
        print(f"[EXTRACTED] {name:28s} -> {out_im.size}")


if __name__ == "__main__":
    main()
