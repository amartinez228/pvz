"""Generate all 20 Wave B (Base-5 Complete + Lv 6-7 Zombies) 2D Cutout Puppet Rigs in Blender 5.3.1.

Wave B Cast (20 new rigs -> 44 total Blender rigs):
  - 4 Remaining Authentic Base-5 Fusions:
      split_pea, cherry_split, ultimate_gatling, ultimate_sun_nut
  - 9 Existing Base-5 Plants Upgraded to Blender:
      double_shooter, gatling_pea, double_cherry, super_cherry_shooter,
      sun_bomb, sun_mine, cherry_mine, twin_sunflower, big_wall_nut
  - 7 Classic & Lv 6-7 Zombies Upgraded to Blender:
      flag_zombie, cone_zombie, polevaulter_zombie, bucket_polevaulter_zombie,
      cherry_nut_zombie, door_zombie, cherry_paper_zombie

Outputs:
  - blender_assets/rigs/<character_id>.blend
  - blender_assets/manifests/<character_id>.json

Usage:
  blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_wave3_rigs.py -- --force
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import bpy

THIS_DIR = Path(__file__).resolve().parent
if str(THIS_DIR) not in sys.path:
    sys.path.insert(0, str(THIS_DIR))

import blender_rig_lib as lib  # noqa: E402
from build_wave2_rigs import (  # noqa: E402
    PLANT_CANVAS,
    PLANT_PIVOT,
    ZOMBIE_CANVAS,
    ZOMBIE_PIVOT,
    _add_soft_shadow,
    _save_manifest,
    build_weighted_plant,
)

REPO_ROOT = THIS_DIR.parents[1]
ART_ROOT = REPO_ROOT / "pvz_fusion_godot" / "assets" / "art"
ART_PLANTS = ART_ROOT / "plants"
PARTS_PLANTS = ART_ROOT / "parts" / "plants"
PARTS_ZOMBIES = ART_ROOT / "parts" / "zombies"
CUTOUTS_DIR = REPO_ROOT / "blender_assets" / "source_parts"
HYBRIDS_DIR = CUTOUTS_DIR / "hybrids"
WAVE2_DIR = CUTOUTS_DIR / "wave2"
WAVE3_DIR = CUTOUTS_DIR / "wave3"
RIGS_DIR = REPO_ROOT / "blender_assets" / "rigs"
MANIFESTS_DIR = REPO_ROOT / "blender_assets" / "manifests"


# ==============================================================================
# FAMILY A: 9 WEIGHTED BENDABLE BASE-5 PLANTS
# (split_pea, cherry_split, ultimate_gatling, ultimate_sun_nut,
#  sun_bomb, sun_mine, cherry_mine, twin_sunflower, big_wall_nut)
# ==============================================================================

WAVE3_WEIGHTED_PLANTS: dict[str, dict] = {
    "split_pea": {
        "display_name": "Split Pea",
        "image": WAVE3_DIR / "split_pea.png",
        "target_h": 134.0,
        "center_px": (0.0, 66.0),
        "muzzle_px": (56.0, 84.0),
        "shadow_w": 112.0,
        "actions": ["Idle", "PlantPop", "Shoot", "Hit"],
    },
    "cherry_split": {
        "display_name": "Cherry Split",
        "image": WAVE3_DIR / "cherry_split.png",
        "target_h": 140.0,
        "center_px": (0.0, 69.0),
        "muzzle_px": (58.0, 82.0),
        "shadow_w": 114.0,
        "actions": ["Idle", "PlantPop", "Shoot", "Hit"],
    },
    "ultimate_gatling": {
        "display_name": "Ultimate Cherry Gatling",
        "image": WAVE3_DIR / "ultimate_gatling.png",
        "target_h": 148.0,
        "center_px": (4.0, 72.0),
        "muzzle_px": (64.0, 76.0),
        "shadow_w": 118.0,
        "ember_glow": True,
        "actions": ["Idle", "PlantPop", "BurstShoot", "Hit"],
    },
    "ultimate_sun_nut": {
        "display_name": "Ultimate Sun-Nut",
        "image": WAVE3_DIR / "ultimate_sun_nut.png",
        "target_h": 152.0,
        "center_px": (0.0, 74.0),
        "muzzle_px": (48.0, 78.0),
        "shadow_w": 118.0,
        "sun_halo": True,
        "halo_center": (0.0, 80.0),
        "halo_w": 156.0,
        "actions": ["Idle", "PlantPop", "ProduceSun", "SolarPulse", "Hit"],
    },
    "sun_bomb": {
        "display_name": "Sun-Bomb",
        "image": ART_PLANTS / "sun_bomb.png",
        "target_h": 134.0,
        "center_px": (0.0, 66.0),
        "muzzle_px": (42.0, 66.0),
        "shadow_w": 108.0,
        "sun_halo": True,
        "halo_center": (0.0, 66.0),
        "halo_w": 142.0,
        "actions": ["Idle", "PlantPop", "FuseSwell"],
    },
    "sun_mine": {
        "display_name": "Sun-Mine",
        "image": ART_PLANTS / "sun_mine.png",
        "target_h": 118.0,
        "center_px": (0.0, 56.0),
        "muzzle_px": (42.0, 56.0),
        "shadow_w": 110.0,
        "sun_halo": True,
        "halo_center": (0.0, 58.0),
        "halo_w": 124.0,
        "beacon_pos": (0.0, 102.0),
        "actions": ["Idle", "PlantPop", "ProduceSun", "Explode"],
    },
    "cherry_mine": {
        "display_name": "Cherry-Mine",
        "image": ART_PLANTS / "cherry_mine.png",
        "target_h": 120.0,
        "center_px": (0.0, 57.0),
        "muzzle_px": (42.0, 58.0),
        "shadow_w": 110.0,
        "beacon_pos": (0.0, 104.0),
        "actions": ["Idle", "PlantPop", "Explode"],
    },
    "twin_sunflower": {
        "display_name": "Twin Sunflower",
        "image": ART_PLANTS / "twin_sunflower.png",
        "target_h": 142.0,
        "center_px": (0.0, 70.0),
        "muzzle_px": (44.0, 76.0),
        "shadow_w": 112.0,
        "sun_halo": True,
        "halo_center": (0.0, 78.0),
        "halo_w": 144.0,
        "actions": ["Idle", "PlantPop", "ProduceSun", "Hit"],
    },
    "big_wall_nut": {
        "display_name": "Big Wall-nut",
        "image": ART_PLANTS / "big_wall_nut.png",
        "target_h": 152.0,
        "center_px": (0.0, 74.0),
        "muzzle_px": (48.0, 76.0),
        "shadow_w": 118.0,
        "actions": ["Idle", "PlantPop", "Hit"],
    },
}


# ==============================================================================
# FAMILY B: 4 ARTICULATED SHOOTER PLANTS
# (double_shooter, gatling_pea, double_cherry, super_cherry_shooter)
# ==============================================================================

ARTICULATED_SHOOTER_CONFIGS: dict[str, dict] = {
    "double_shooter": {
        "display_name": "Repeater",
        "leaves": PARTS_PLANTS / "base_leaves_green.png",
        "stem": PARTS_PLANTS / "stem_green.png",
        "head": PARTS_PLANTS / "head_double_shooter.png",
        "head_w": 98.0,
        "head_center": (12.0, 82.0),
        "muzzle_px": (58.0, 84.0),
        "rapid": False,
    },
    "gatling_pea": {
        "display_name": "Gatling Pea",
        "leaves": PARTS_PLANTS / "base_leaves_green.png",
        "stem": PARTS_PLANTS / "stem_green.png",
        "head": PARTS_PLANTS / "head_gatling_pea.png",
        "head_w": 110.0,
        "head_center": (14.0, 86.0),
        "muzzle_px": (64.0, 84.0),
        "rapid": True,
    },
    "double_cherry": {
        "display_name": "Double Cherry-Pea",
        "leaves": HYBRIDS_DIR / "base_leaves_cherry_fusion.png",
        "stem": PARTS_PLANTS / "stem_green.png",
        "head": PARTS_PLANTS / "head_double_cherry.png",
        "head_w": 100.0,
        "head_center": (12.0, 84.0),
        "muzzle_px": (60.0, 84.0),
        "rapid": False,
    },
    "super_cherry_shooter": {
        "display_name": "Super Cherry-Pea",
        "leaves": HYBRIDS_DIR / "base_leaves_cherry_fusion.png",
        "stem": PARTS_PLANTS / "stem_green.png",
        "head": PARTS_PLANTS / "head_super_cherry_shooter.png",
        "head_w": 116.0,
        "head_center": (14.0, 86.0),
        "muzzle_px": (64.0, 86.0),
        "rapid": False,
    },
}


def build_articulated_shooter(plant_id: str, cfg: dict, force: bool) -> dict:
    blend_path = RIGS_DIR / f"{plant_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=PLANT_CANVAS, pivot=PLANT_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{plant_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{plant_id}", parent=root_coll)

    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 18), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_leaves", "head_px": (0, 8), "tail_px": (0, 26), "parent": "ROOT", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_stem", "head_px": (0, 14), "tail_px": (0, 68), "parent": "ROOT", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_head", "head_px": (2, 68), "tail_px": (2, 114), "parent": "CTRL_stem", "group": "Controls", "palette": "THEME04"},
        {"name": "SOCKET_muzzle", "head_px": cfg["muzzle_px"], "tail_px": (cfg["muzzle_px"][0], cfg["muzzle_px"][1] + 14), "parent": "CTRL_head", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 62), "tail_px": (0, 76), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    arm = lib.create_armature(f"ARM_{plant_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=106.0, y_px=-2.0)

    leaves = lib.create_cutout_plane(
        name=f"{plant_id}_Leaves",
        image_path=cfg["leaves"],
        target_px=96.0,
        fit_height=False,
        center_px=(0.0, 15.0),
        z_layer=0.02,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(leaves, arm, "CTRL_leaves")

    stem = lib.create_cutout_plane(
        name=f"{plant_id}_Stem",
        image_path=cfg["stem"],
        target_px=56.0,
        fit_height=True,
        center_px=(-2.0, 42.0),
        z_layer=0.03,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(stem, arm, "CTRL_stem")

    head = lib.create_cutout_plane(
        name=f"{plant_id}_Head",
        image_path=cfg["head"],
        target_px=cfg["head_w"],
        fit_height=False,
        center_px=cfg["head_center"],
        z_layer=0.05,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(head, arm, "CTRL_head")

    ctrl_names = ["ROOT", "CTRL_leaves", "CTRL_stem", "CTRL_head"]
    action_meta: dict[str, dict] = {}

    # Idle (32f organic groove)
    act_name = f"{plant_id}__Idle"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 34, 4):
        p = ((f - 1) / 32.0) * math.tau
        sway = math.sin(p)
        bob = math.sin(p * 2.0 + 0.3)
        lag = math.sin(p - 0.55)
        lib.key_bone(arm, "ROOT", f, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_leaves", f, scale=(1.0 + bob * 0.03, 1.0 - bob * 0.02))
        lib.key_bone(arm, "CTRL_stem", f, rot_deg=sway * 5.8, scale=(1.0 - bob * 0.02, 1.0 + bob * 0.03))
        lib.key_bone(arm, "CTRL_head", f, rot_deg=lag * 5.4, scale=(1.0 + bob * 0.03, 1.0 - bob * 0.03))
    lib.finalize_action(act, slot)
    action_meta["Idle"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 32], "sample_step": 2, "events": []}

    # PlantPop (14f)
    act_name = f"{plant_id}__PlantPop"
    act, slot = lib.begin_action(arm, act_name)
    for f, sc in [(1, (1.28, 0.66)), (5, (0.88, 1.15)), (9, (1.05, 0.95)), (14, (1.0, 1.0))]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, scale=sc)
    lib.finalize_action(act, slot)
    action_meta["PlantPop"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 14], "sample_step": 1, "events": []}

    # Shoot / BurstShoot
    if cfg["rapid"]:
        act_name = f"{plant_id}__BurstShoot"
        act, slot = lib.begin_action(arm, act_name)
        for f, srot, hrot, hdx, hsc in [
            (1, 0.0, 0.0, 0.0, (1.0, 1.0)),
            (3, 12.0, 9.0, -7.0, (0.84, 1.18)),
            (5, -9.0, -7.0, 9.0, (1.20, 0.84)),
            (8, 11.0, 8.0, -6.0, (0.86, 1.16)),
            (10, -10.0, -8.0, 9.5, (1.22, 0.82)),
            (13, 9.0, 7.0, -5.0, (0.88, 1.14)),
            (15, -9.0, -7.0, 9.0, (1.20, 0.84)),
            (19, 3.0, 2.5, -2.0, (0.96, 1.04)),
            (24, 0.0, 0.0, 0.0, (1.0, 1.0)),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_stem", f, rot_deg=srot)
            lib.key_bone(arm, "CTRL_head", f, loc_px=(hdx, 0.0), rot_deg=hrot, scale=hsc)
        lib.finalize_action(act, slot)
        action_meta["BurstShoot"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 24], "sample_step": 1, "events": [{"frame": 4, "name": "fire"}, {"frame": 9, "name": "fire"}, {"frame": 14, "name": "fire"}]}
    else:
        act_name = f"{plant_id}__Shoot"
        act, slot = lib.begin_action(arm, act_name)
        for f, srot, hrot, hdx, hsc in [
            (1, 0.0, 0.0, 0.0, (1.0, 1.0)),
            (6, 14.0, 10.0, -8.5, (0.82, 1.20)),
            (8, -10.0, -8.0, 10.5, (1.22, 0.80)),
            (12, 3.5, 2.5, -2.5, (0.95, 1.06)),
            (18, 0.0, 0.0, 0.0, (1.0, 1.0)),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_stem", f, rot_deg=srot)
            lib.key_bone(arm, "CTRL_head", f, loc_px=(hdx, 0.0), rot_deg=hrot, scale=hsc)
        lib.finalize_action(act, slot)
        action_meta["Shoot"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 18], "sample_step": 1, "events": [{"frame": 7, "name": "fire"}]}

    # Hit (8f)
    act_name = f"{plant_id}__Hit"
    act, slot = lib.begin_action(arm, act_name)
    for f, srot, dx in [(1, 0.0, 0.0), (2, 11.0, -6.0), (5, -4.0, 2.0), (8, 0.0, 0.0)]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_stem", f, loc_px=(dx, 0.0), rot_deg=srot)
    lib.finalize_action(act, slot)
    action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 8], "sample_step": 1, "events": []}

    lib.set_active_action(arm, f"{plant_id}__Idle", 1, 32)
    lib.pack_and_save(blend_path, arm)

    manifest = {
        "schema_version": 1,
        "character_id": plant_id,
        "display_name": cfg["display_name"],
        "category": "plant",
        "blend_file": f"rigs/{plant_id}.blend",
        "armature_name": arm.name,
        "collection_name": root_coll.name,
        "canvas": list(PLANT_CANVAS),
        "pivot": list(PLANT_PIVOT),
        "ground_offset": [0, 42],
        "pixels_per_unit": int(lib.PIXELS_PER_UNIT),
        "default_action": "Idle",
        "sockets": {"muzzle": "SOCKET_muzzle", "vfx": "SOCKET_vfx"},
        "actions": action_meta,
    }
    _save_manifest(plant_id, manifest)
    print(f"[BUILT] {blend_path.name} ({len(action_meta)} actions)")
    return manifest


# ==============================================================================
# FAMILY C: 7 WAVE B CLASSIC & LV 6-7 ZOMBIES
# (flag_zombie, cone_zombie, polevaulter_zombie, bucket_polevaulter_zombie,
#  cherry_nut_zombie, door_zombie, cherry_paper_zombie)
# ==============================================================================

WAVE3_ZOMBIES: dict[str, dict] = {
    "flag_zombie": {
        "display_name": "Flag Zombie",
        "is_athlete": False,
        "torso_path": PARTS_ZOMBIES / "torso.png",
        "head_path": PARTS_ZOMBIES / "head_upper.png",
        "jaw_path": PARTS_ZOMBIES / "jaw.png",
        "head_h": 54.0,
        "head_center": (-6.0, 128.0),
        "prop_path": PARTS_ZOMBIES / "flag_prop.png",
        "prop_h": 76.0,
        "prop_center": (-12.0, 116.0),
        "prop_z": 0.055,
        "break_action": None,
    },
    "cone_zombie": {
        "display_name": "Conehead Zombie",
        "is_athlete": False,
        "torso_path": PARTS_ZOMBIES / "torso.png",
        "head_path": PARTS_ZOMBIES / "head_upper.png",
        "jaw_path": PARTS_ZOMBIES / "jaw.png",
        "head_h": 54.0,
        "head_center": (-6.0, 128.0),
        "hat_path": PARTS_ZOMBIES / "cone_hat.png",
        "hat_h": 54.0,
        "hat_center": (-4.0, 160.0),
        "break_action": "BucketBreak",
    },
    "polevaulter_zombie": {
        "display_name": "Pole Vaulting Zombie",
        "is_athlete": True,
        "torso_path": PARTS_ZOMBIES / "polevaulter_torso.png",
        "head_path": PARTS_ZOMBIES / "polevaulter_head.png",
        "jaw_path": None,
        "head_h": 58.0,
        "head_center": (-8.0, 130.0),
        "prop_path": PARTS_ZOMBIES / "vault_pole.png",
        "prop_h": 88.0,
        "prop_center": (-6.0, 82.0),
        "prop_z": 0.09,
        "prop_fit_height": False,
        "break_action": None,
        "has_vault": True,
    },
    "bucket_polevaulter_zombie": {
        "display_name": "Bucket Pole Vaulter",
        "is_athlete": True,
        "torso_path": PARTS_ZOMBIES / "polevaulter_torso.png",
        "head_path": PARTS_ZOMBIES / "polevaulter_head.png",
        "jaw_path": None,
        "head_h": 58.0,
        "head_center": (-8.0, 130.0),
        "hat_path": PARTS_ZOMBIES / "bucket_hat.png",
        "hat_h": 52.0,
        "hat_center": (0.0, 156.0),
        "prop_path": PARTS_ZOMBIES / "vault_pole.png",
        "prop_h": 84.0,
        "prop_center": (-2.0, 82.0),
        "prop_z": 0.09,
        "prop_fit_height": False,
        "break_action": "BucketBreak",
        "has_vault": True,
    },
    "cherry_nut_zombie": {
        "display_name": "Cherry-Nut Zombie",
        "is_athlete": False,
        "torso_path": WAVE2_DIR / "torso_cherry_zombie.png",
        "head_path": PARTS_ZOMBIES / "cherry_nut_head.png",
        "jaw_path": None,
        "head_h": 72.0,
        "head_center": (-8.0, 132.0),
        "break_action": None,
    },
    "door_zombie": {
        "display_name": "Screen Door Zombie",
        "is_athlete": False,
        "torso_path": PARTS_ZOMBIES / "torso.png",
        "head_path": PARTS_ZOMBIES / "head_upper.png",
        "jaw_path": PARTS_ZOMBIES / "jaw.png",
        "head_h": 54.0,
        "head_center": (-6.0, 128.0),
        "prop_path": WAVE3_DIR / "prop_screen_door.png",
        "prop_h": 110.0,
        "prop_center": (-20.0, 76.0),
        "prop_z": 0.095,
        "break_action": "ShieldBreak",
    },
    "cherry_paper_zombie": {
        "display_name": "Cherry Newspaper Zombie",
        "is_athlete": False,
        "torso_path": WAVE2_DIR / "torso_cherry_zombie.png",
        "head_path": WAVE3_DIR / "head_cherry_paper_zombie.png",
        "jaw_path": None,
        "head_h": 62.0,
        "head_center": (-6.0, 130.0),
        "prop_path": WAVE3_DIR / "prop_cherry_newspaper.png",
        "prop_h": 60.0,
        "prop_center": (-26.0, 86.0),
        "prop_z": 0.095,
        "break_action": "ShieldBreak",
    },
}


def build_wave3_zombie(zombie_id: str, cfg: dict, force: bool) -> dict:
    blend_path = RIGS_DIR / f"{zombie_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=ZOMBIE_CANVAS, pivot=ZOMBIE_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{zombie_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{zombie_id}", parent=root_coll)

    is_ath = bool(cfg.get("is_athlete", False))
    has_hat = "hat_path" in cfg and cfg["hat_path"] is not None
    has_prop = "prop_path" in cfg and cfg["prop_path"] is not None

    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 18), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_pelvis", "head_px": (0, 52), "tail_px": (0, 68), "parent": "ROOT", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_leg_back", "head_px": (10, 52), "tail_px": (10, 74), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_leg_front", "head_px": (-5, 52), "tail_px": (-5, 74), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_torso", "head_px": (0, 48), "tail_px": (0, 96), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_arm_back", "head_px": (-12, 88), "tail_px": (-12, 108), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_arm_front", "head_px": (12, 86), "tail_px": (12, 106), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_head", "head_px": (-4, 102), "tail_px": (-4, 140), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME04"},
        {"name": "SOCKET_muzzle", "head_px": (-40, 118), "tail_px": (-40, 132), "parent": "CTRL_head", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 82), "tail_px": (0, 96), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    if has_hat:
        hc = cfg["hat_center"]
        bones.append({"name": "CTRL_hat", "head_px": hc, "tail_px": (hc[0], hc[1] + 22), "parent": "CTRL_head", "group": "Controls", "palette": "THEME02"})
    if has_prop:
        pc = cfg["prop_center"]
        bones.append({"name": "CTRL_prop", "head_px": pc, "tail_px": (pc[0], pc[1] + 22), "parent": "CTRL_arm_front", "group": "Controls", "palette": "THEME02"})

    arm = lib.create_armature(f"ARM_{zombie_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=98.0, y_px=-2.0)

    leg_img = PARTS_ZOMBIES / ("polevaulter_leg.png" if is_ath else "leg.png")
    arm_b_img = PARTS_ZOMBIES / ("polevaulter_arm.png" if is_ath else "back_arm.png")
    arm_f_img = PARTS_ZOMBIES / ("polevaulter_arm.png" if is_ath else "front_arm.png")

    leg_back = lib.create_cutout_plane(f"{zombie_id}_BackLeg", leg_img, 56.0, True, (6.0, 26.0), 0.01, mesh_coll, tint=(0.84, 0.84, 0.88, 1.0))
    lib.bind_rigid_to_bone(leg_back, arm, "CTRL_leg_back")

    arm_back = lib.create_cutout_plane(f"{zombie_id}_BackArm", arm_b_img, 56.0, False, (-32.0, 80.0), 0.02, mesh_coll, tint=(0.86, 0.86, 0.90, 1.0))
    lib.bind_rigid_to_bone(arm_back, arm, "CTRL_arm_back")

    leg_front = lib.create_cutout_plane(f"{zombie_id}_FrontLeg", leg_img, 58.0, True, (-9.0, 26.0), 0.03, mesh_coll)
    lib.bind_rigid_to_bone(leg_front, arm, "CTRL_leg_front")

    torso_obj = lib.create_cutout_plane(f"{zombie_id}_Torso", cfg["torso_path"], 70.0, True, (2.0, 74.0), 0.04, mesh_coll)
    lib.bind_rigid_to_bone(torso_obj, arm, "CTRL_torso")

    if cfg.get("jaw_path") is not None:
        jaw_obj = lib.create_cutout_plane(f"{zombie_id}_Jaw", cfg["jaw_path"], 24.0, True, (-8.0, 108.0), 0.055, mesh_coll)
        lib.bind_rigid_to_bone(jaw_obj, arm, "CTRL_head")

    head_obj = lib.create_cutout_plane(f"{zombie_id}_Head", cfg["head_path"], cfg["head_h"], True, cfg["head_center"], 0.06, mesh_coll)
    lib.bind_rigid_to_bone(head_obj, arm, "CTRL_head")

    if has_hat:
        hat_obj = lib.create_cutout_plane(f"{zombie_id}_Hat", cfg["hat_path"], cfg["hat_h"], True, cfg["hat_center"], 0.075, mesh_coll)
        lib.bind_rigid_to_bone(hat_obj, arm, "CTRL_hat")

    arm_front = lib.create_cutout_plane(f"{zombie_id}_FrontArm", arm_f_img, 60.0, False, (-12.0, 78.0), 0.08, mesh_coll)
    lib.bind_rigid_to_bone(arm_front, arm, "CTRL_arm_front")

    if has_prop:
        prop_obj = lib.create_cutout_plane(
            f"{zombie_id}_Prop",
            cfg["prop_path"],
            cfg["prop_h"],
            bool(cfg.get("prop_fit_height", True)),
            cfg["prop_center"],
            float(cfg.get("prop_z", 0.09)),
            mesh_coll,
        )
        lib.bind_rigid_to_bone(prop_obj, arm, "CTRL_prop")

    ctrl_names = ["ROOT", "CTRL_pelvis", "CTRL_leg_back", "CTRL_leg_front", "CTRL_torso", "CTRL_arm_back", "CTRL_arm_front", "CTRL_head"]
    if has_hat:
        ctrl_names.append("CTRL_hat")
    if has_prop:
        ctrl_names.append("CTRL_prop")

    action_meta: dict[str, dict] = {}

    # Walk (32f; athletes have faster energetic lean!)
    act_name = f"{zombie_id}__Walk"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 34, 4):
        phase = ((f - 1) / 32.0) * math.tau
        stride = math.sin(phase) + (0.12 if is_ath else 0.24) * math.sin(phase * 2.0 + 0.5)
        limp_drop = abs(math.sin(phase)) * (5.2 if is_ath else 4.0)
        torso_lean = (11.0 if is_ath else 6.0) + math.sin(phase - 0.5) * 4.2
        head_bob = math.sin(phase - 1.0) * 5.2
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(0.0, -limp_drop), rot_deg=math.sin(phase) * 2.4)
        lib.key_bone(arm, "CTRL_leg_front", f, rot_deg=stride * (28.0 if is_ath else 22.0))
        lib.key_bone(arm, "CTRL_leg_back", f, rot_deg=-stride * (26.0 if is_ath else 20.0))
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=torso_lean)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=(-14.0 if is_ath else -8.0) - stride * 10.0)
        lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=-4.0 + stride * 10.0)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=-torso_lean * 0.45 + head_bob)
        if has_prop and zombie_id == "flag_zombie":
            lib.key_bone(arm, "CTRL_prop", f, rot_deg=math.sin(phase) * 7.5)
    lib.finalize_action(act, slot)
    action_meta["Walk"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 32], "sample_step": 2, "events": []}

    # Eat (20f)
    act_name = f"{zombie_id}__Eat"
    act, slot = lib.begin_action(arm, act_name)
    for f, px, trot, af, ab, hrot in [
        (1, 0.0, 8.0, -16.0, -10.0, -4.0),
        (5, -4.5, 17.0, 14.0, 12.0, 8.0),
        (10, 0.0, 9.0, -14.0, -8.0, -3.0),
        (15, -5.0, 18.0, 16.0, 14.0, 9.0),
        (21, 0.0, 8.0, -16.0, -10.0, -4.0),
    ]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(px, -2.5))
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=af)
        lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=ab)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
        if has_prop and zombie_id == "flag_zombie":
            lib.key_bone(arm, "CTRL_prop", f, rot_deg=-trot * 0.85)
    lib.finalize_action(act, slot)
    action_meta["Eat"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 20], "sample_step": 1, "events": [{"frame": 4, "name": "bite"}, {"frame": 14, "name": "bite"}]}

    # Hit (8f)
    act_name = f"{zombie_id}__Hit"
    act, slot = lib.begin_action(arm, act_name)
    for f, dx, trot, hrot in [(1, 0.0, 0.0, 0.0), (2, 7.0, -10.0, -12.0), (5, -2.0, 3.5, 5.0), (8, 0.0, 0.0, 0.0)]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(dx, 0.0))
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
        if has_prop and zombie_id == "flag_zombie":
            lib.key_bone(arm, "CTRL_prop", f, rot_deg=-trot * 0.85)
    lib.finalize_action(act, slot)
    action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 8], "sample_step": 1, "events": []}

    # Optional BucketBreak / ShieldBreak (12f)
    brk = cfg.get("break_action")
    if brk == "BucketBreak" and has_hat:
        act_name = f"{zombie_id}__BucketBreak"
        act, slot = lib.begin_action(arm, act_name)
        for f, hloc, hrot, hsc in [
            (1, (0.0, 0.0), 0.0, (1.0, 1.0)),
            (4, (12.0, 16.0), -28.0, (1.0, 1.0)),
            (8, (26.0, 12.0), -64.0, (0.8, 0.8)),
            (12, (34.0, -6.0), -95.0, (0.05, 0.05)),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_hat", f, loc_px=hloc, rot_deg=hrot, scale=hsc)
        lib.finalize_action(act, slot)
        action_meta["BucketBreak"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 12], "sample_step": 1, "events": [{"frame": 4, "name": "armor_pop"}]}
    elif brk == "ShieldBreak" and has_prop:
        act_name = f"{zombie_id}__ShieldBreak"
        act, slot = lib.begin_action(arm, act_name)
        for f, ploc, prot, psc, hrot in [
            (1, (0.0, 0.0), 0.0, (1.0, 1.0), 0.0),
            (4, (2.0, 16.0), 26.0, (1.0, 1.0), -12.0),
            (8, (10.0, 10.0), 62.0, (0.68, 0.68), 10.0),
            (12, (16.0, -8.0), 96.0, (0.05, 0.05), 0.0),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_prop", f, loc_px=ploc, rot_deg=prot, scale=psc)
            lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
        lib.finalize_action(act, slot)
        action_meta["ShieldBreak"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 12], "sample_step": 1, "events": [{"frame": 4, "name": "shield_pop"}]}

    # Optional Vault (16f athletic pole leap!)
    if cfg.get("has_vault"):
        act_name = f"{zombie_id}__Vault"
        act, slot = lib.begin_action(arm, act_name)
        for f, rloc, rrot, prot, psc in [
            (1, (0.0, 0.0), 0.0, 0.0, (1.0, 1.0)),
            (5, (14.0, 18.0), 20.0, -32.0, (1.0, 1.0)),
            (10, (16.0, 20.0), 24.0, -56.0, (0.5, 0.5)),
            (16, (0.0, 0.0), 0.0, -70.0, (0.05, 0.05)),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, loc_px=rloc, rot_deg=rrot)
            if has_prop:
                lib.key_bone(arm, "CTRL_prop", f, rot_deg=prot, scale=psc)
        lib.finalize_action(act, slot)
        action_meta["Vault"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": []}

    # Optional No-Prop Walk & Eat variants (post-vault poleless athletes & furious paperless Cherry Newspaper)
    if has_prop and zombie_id in ("polevaulter_zombie", "bucket_polevaulter_zombie", "cherry_paper_zombie"):
        is_enraged = (zombie_id == "cherry_paper_zombie")
        act_name = f"{zombie_id}__WalkNoProp"
        act, slot = lib.begin_action(arm, act_name)
        for f in range(1, 34, 4):
            phase = ((f - 1) / 32.0) * math.tau
            stride = math.sin(phase) + (0.14 if is_enraged else 0.22) * math.sin(phase * 2.0 + 0.5)
            limp_drop = abs(math.sin(phase)) * (5.6 if is_enraged else 3.8)
            torso_lean = (15.0 if is_enraged else 6.0) + math.sin(phase - 0.5) * (5.0 if is_enraged else 3.8)
            head_bob = math.sin(phase - 1.0) * (6.5 if is_enraged else 4.8)
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(0.0, -limp_drop), rot_deg=math.sin(phase) * 2.8)
            lib.key_bone(arm, "CTRL_leg_front", f, rot_deg=stride * (30.0 if is_enraged else 21.0))
            lib.key_bone(arm, "CTRL_leg_back", f, rot_deg=-stride * (28.0 if is_enraged else 19.0))
            lib.key_bone(arm, "CTRL_torso", f, rot_deg=torso_lean)
            lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=(-20.0 if is_enraged else -8.0) - stride * 12.0)
            lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=(-12.0 if is_enraged else -4.0) + stride * 12.0)
            lib.key_bone(arm, "CTRL_head", f, rot_deg=-torso_lean * 0.4 + head_bob)
            lib.key_bone(arm, "CTRL_prop", f, scale=(0.0, 0.0))
        lib.finalize_action(act, slot)
        action_meta["WalkNoProp"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 32], "sample_step": 2, "events": []}

        act_name = f"{zombie_id}__EatNoProp"
        act, slot = lib.begin_action(arm, act_name)
        for f, px, trot, af, ab, hrot in [
            (1, 0.0, 10.0 if is_enraged else 8.0, -18.0, -12.0, -4.0),
            (5, -5.0, 20.0 if is_enraged else 17.0, 16.0, 14.0, 10.0),
            (10, 0.0, 10.0 if is_enraged else 9.0, -16.0, -10.0, -3.0),
            (15, -5.5, 21.0 if is_enraged else 18.0, 18.0, 15.0, 11.0),
            (21, 0.0, 10.0 if is_enraged else 8.0, -18.0, -12.0, -4.0),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(px, -2.5))
            lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
            lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=af)
            lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=ab)
            lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
            lib.key_bone(arm, "CTRL_prop", f, scale=(0.0, 0.0))
        lib.finalize_action(act, slot)
        action_meta["EatNoProp"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 20], "sample_step": 1, "events": [{"frame": 4, "name": "bite"}, {"frame": 14, "name": "bite"}]}

    # Death (24f safe within 256x256 canvas)
    act_name = f"{zombie_id}__Death"
    act, slot = lib.begin_action(arm, act_name)
    for f, ploc, rrot, trot, afrot, lrot, hrot, hloc in [
        (1, (0.0, 0.0), 0.0, 6.0, 0.0, 0.0, 0.0, (0.0, 0.0)),
        (6, (-4.0, 6.0), -14.0, -10.0, -22.0, 26.0, -18.0, (4.0, 4.0)),
        (13, (-14.0, 18.0), -42.0, -18.0, -46.0, 34.0, -32.0, (6.0, 0.0)),
        (19, (-24.0, 28.0), -68.0, -20.0, -58.0, 28.0, -44.0, (8.0, -2.0)),
        (24, (-28.0, 32.0), -74.0, -20.0, -62.0, 26.0, -48.0, (8.0, -4.0)),
    ]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, loc_px=ploc, rot_deg=rrot)
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=afrot)
        lib.key_bone(arm, "CTRL_leg_front", f, rot_deg=lrot)
        lib.key_bone(arm, "CTRL_head", f, loc_px=hloc, rot_deg=hrot)
        if has_prop:
            lib.key_bone(arm, "CTRL_prop", f, scale=(0.45 if f >= 13 else 1.0, 0.45 if f >= 13 else 1.0))
    lib.finalize_action(act, slot)
    action_meta["Death"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 24], "sample_step": 1, "events": [{"frame": 18, "name": "fall_thud"}]}

    lib.set_active_action(arm, f"{zombie_id}__Walk", 1, 32)
    lib.pack_and_save(blend_path, arm)

    manifest = {
        "schema_version": 1,
        "character_id": zombie_id,
        "display_name": cfg["display_name"],
        "category": "zombie",
        "blend_file": f"rigs/{zombie_id}.blend",
        "armature_name": arm.name,
        "collection_name": root_coll.name,
        "canvas": list(ZOMBIE_CANVAS),
        "pivot": list(ZOMBIE_PIVOT),
        "ground_offset": [0, 46],
        "pixels_per_unit": int(lib.PIXELS_PER_UNIT),
        "default_action": "Walk",
        "sockets": {"muzzle": "SOCKET_muzzle", "vfx": "SOCKET_vfx"},
        "actions": action_meta,
    }
    _save_manifest(zombie_id, manifest)
    print(f"[BUILT] {blend_path.name} ({len(action_meta)} actions)")
    return manifest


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

    for pid, cfg in WAVE3_WEIGHTED_PLANTS.items():
        if _want(pid):
            build_weighted_plant(pid, cfg, force=args.force)
    for pid, cfg in ARTICULATED_SHOOTER_CONFIGS.items():
        if _want(pid):
            build_articulated_shooter(pid, cfg, force=args.force)
    for zid, cfg in WAVE3_ZOMBIES.items():
        if _want(zid):
            build_wave3_zombie(zid, cfg, force=args.force)
    print("Wave B (Wave 3) rig generation complete (20 rigs -> 44 total).")


if __name__ == "__main__":
    main()
