"""Build 9 Wave C Blender 5.3.1 2D cutout rigs (bringing total studio roster to 53):
  - Base #6 + 7 Authentic Day Chomper Fusions (8 weighted spine + Bite/Chew/Swallow rigs):
      chomper, pea_chomper, nut_chomper, super_chomper,
      sun_chomper, potato_chomper, cherry_chomper, ultimate_chomper
  - Level 1-8 Iron Siege Hybrid Zombie (1 articulated shooter zombie rig):
      iron_pea_zombie

Run:
  blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_wave4_chomper_rigs.py -- --force
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

THIS_DIR = Path(__file__).resolve().parent
if str(THIS_DIR) not in sys.path:
    sys.path.insert(0, str(THIS_DIR))

from build_wave2_rigs import (  # noqa: E402
    build_hybrid_zombie,
    build_weighted_plant,
)

REPO_ROOT = THIS_DIR.parents[1]
ASSETS_DIR = REPO_ROOT / "blender_assets"
WAVE3_DIR = ASSETS_DIR / "source_parts" / "wave3"
WAVE4_DIR = ASSETS_DIR / "source_parts" / "wave4"


WAVE4_CHOMPERS: dict[str, dict] = {
    "chomper": {
        "display_name": "Chomper",
        "image": WAVE4_DIR / "chomper.png",
        "target_h": 144.0,
        "center_px": (-6.0, 72.0),
        "shadow_w": 116.0,
        "muzzle_px": (52.0, 92.0),
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "Hit"],
    },
    "pea_chomper": {
        "display_name": "Pea Chomper",
        "image": WAVE4_DIR / "pea_chomper.png",
        "target_h": 144.0,
        "center_px": (-6.0, 72.0),
        "shadow_w": 120.0,
        "muzzle_px": (58.0, 88.0),
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "Shoot", "Hit"],
    },
    "nut_chomper": {
        "display_name": "Nut Chomper",
        "image": WAVE4_DIR / "nut_chomper.png",
        "target_h": 142.0,
        "center_px": (-6.0, 71.0),
        "shadow_w": 126.0,
        "muzzle_px": (52.0, 74.0),
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "Hit"],
    },
    "super_chomper": {
        "display_name": "Super Chomper",
        "image": WAVE4_DIR / "super_chomper.png",
        "target_h": 146.0,
        "center_px": (-6.0, 73.0),
        "shadow_w": 128.0,
        "muzzle_px": (60.0, 84.0),
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "Shoot", "Hit"],
    },
    "sun_chomper": {
        "display_name": "Sun Chomper",
        "image": WAVE4_DIR / "sun_chomper.png",
        "target_h": 144.0,
        "center_px": (-6.0, 72.0),
        "shadow_w": 116.0,
        "muzzle_px": (50.0, 92.0),
        "sun_halo": True,
        "halo_center": (-10.0, 96.0),
        "halo_w": 106.0,
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "ProduceSun", "Hit"],
    },
    "potato_chomper": {
        "display_name": "Potato Chomper",
        "image": WAVE4_DIR / "potato_chomper.png",
        "target_h": 134.0,
        "center_px": (-6.0, 67.0),
        "shadow_w": 116.0,
        "muzzle_px": (50.0, 80.0),
        "beacon_pos": (2.0, 114.0),
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "DeathBlast", "Hit"],
    },
    "cherry_chomper": {
        "display_name": "Cherry Chomper",
        "image": WAVE4_DIR / "cherry_chomper.png",
        "target_h": 144.0,
        "center_px": (-6.0, 72.0),
        "shadow_w": 116.0,
        "muzzle_px": (52.0, 84.0),
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "DeathBlast", "Hit"],
    },
    "ultimate_chomper": {
        "display_name": "Ultimate Chomper",
        "image": WAVE4_DIR / "ultimate_chomper.png",
        "target_h": 148.0,
        "center_px": (-8.0, 74.0),
        "shadow_w": 134.0,
        "muzzle_px": (62.0, 90.0),
        "actions": ["Idle", "PlantPop", "Bite", "Chew", "Swallow", "Shoot", "Hit"],
    },
}


WAVE4_ZOMBIES: dict[str, dict] = {
    "iron_pea_zombie": {
        "display_name": "Iron Pea Zombie",
        "torso_path": WAVE3_DIR / "torso_iron_pea_zombie.png",
        "head_path": WAVE3_DIR / "head_iron_pea_zombie.png",
        "head_h": 66.0,
        "head_center": (-8.0, 130.0),
        "muzzle_px": (-44.0, 128.0),
        "actions": ["Walk", "Eat", "Shoot", "Hit", "Death"],
    },
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--force", action="store_true")
    p.add_argument("--only", type=str, default="")
    return p.parse_args(argv)


def main() -> None:
    args = parse_args()
    only = {s.strip() for s in args.only.split(",") if s.strip()}

    def _want(cid: str) -> bool:
        return not only or cid in only

    for pid, cfg in WAVE4_CHOMPERS.items():
        if _want(pid):
            build_weighted_plant(pid, cfg, force=args.force)
    for zid, cfg in WAVE4_ZOMBIES.items():
        if _want(zid):
            build_hybrid_zombie(zid, cfg, force=args.force)
    print("Wave C (Wave 4) Chomper & Iron Pea rig generation complete (9 rigs -> 53 total).")


if __name__ == "__main__":
    main()
