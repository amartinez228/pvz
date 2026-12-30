"""Generate all 11 Vertical Slice Pilot 2D Cutout Puppet Rigs in Blender 5.3.1.

Pilot Cast (11 characters):
  - 5 Base Plants: peashooter, sunflower, wall_nut, potato_mine, cherry_bomb
  - 3 Signature Fusions: pea_sunflower, cherry_shooter, cherry_gatling
  - 3 Core Zombies: normal_zombie, bucket_zombie, peashooter_zombie

Outputs:
  - blender_assets/rigs/<character_id>.blend   (packed, review-ready Blender 5.3 rigs)
  - blender_assets/manifests/<character_id>.json (action frame ranges, loop flags, anchors, canvas)

Safety:
  Will NOT overwrite existing .blend files unless `--force` is passed after `--`.

Usage:
  blender --background --factory-startup --python tools/blender/build_pilot_rigs.py -- --force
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

REPO_ROOT = THIS_DIR.parents[1]
ART_ROOT = REPO_ROOT / "pvz_fusion_godot" / "assets" / "art"
PARTS_PLANTS = ART_ROOT / "parts" / "plants"
PARTS_ZOMBIES = ART_ROOT / "parts" / "zombies"
PLANTS_DIR = ART_ROOT / "plants"
PROPS_DIR = ART_ROOT / "props"
CUTOUTS_DIR = REPO_ROOT / "blender_assets" / "source_parts"
HYBRIDS_DIR = CUTOUTS_DIR / "hybrids"
RIGS_DIR = REPO_ROOT / "blender_assets" / "rigs"
MANIFESTS_DIR = REPO_ROOT / "blender_assets" / "manifests"

PLANT_CANVAS = (224, 224)
PLANT_PIVOT = (112, 194)
ZOMBIE_CANVAS = (256, 256)
ZOMBIE_PIVOT = (96, 212)


def _save_manifest(character_id: str, manifest: dict) -> None:
    MANIFESTS_DIR.mkdir(parents=True, exist_ok=True)
    out = MANIFESTS_DIR / f"{character_id}.json"
    out.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


def _add_soft_shadow(coll: bpy.types.Collection, width_px: float = 96.0, y_px: float = -4.0) -> bpy.types.Object:
    shadow = lib.create_cutout_plane(
        name="SoftShadow",
        image_path=PROPS_DIR / "soft_shadow.png",
        target_px=width_px,
        fit_height=False,
        center_px=(0.0, y_px),
        z_layer=-0.05,
        collection=coll,
        opacity=0.85,
    )
    # Exclude ground contact shadow from sprite-sheet renders if needed? Keep it subtle & visible
    # in viewport; hide_render=False so sprites look grounded like PvZ2!
    return shadow


# ==============================================================================
# FAMILY 1: ARTICULATED STEM + HEAD PLANTS
# (peashooter, sunflower, pea_sunflower, cherry_shooter, cherry_gatling)
# ==============================================================================

STEM_PLANT_CONFIGS: dict[str, dict] = {
    "peashooter": {
        "display_name": "Peashooter",
        "head_file": "head_peashooter.png",
        "crimson_leaves": False,
        "sun_halo": False,
        "head_w": 92.0,
        "head_off": (10.0, 14.0),
        "leaves_w": 92.0,
        "muzzle_px": (54.0, 78.0),
        "actions": ["Idle", "PlantPop", "Shoot", "Hit"],
        "shoot_style": "standard",
    },
    "sunflower": {
        "display_name": "Sunflower",
        "head_file": "head_sunflower.png",
        "crimson_leaves": False,
        "sun_halo": True,
        "head_w": 96.0,
        "head_off": (0.0, 18.0),
        "leaves_w": 92.0,
        "muzzle_px": (0.0, 82.0),
        "actions": ["Idle", "PlantPop", "ProduceSun", "Hit"],
        "shoot_style": "none",
    },
    "pea_sunflower": {
        "display_name": "Sun-Pea",
        "head_path": HYBRIDS_DIR / "head_pea_sunflower.png",
        "leaves_path": HYBRIDS_DIR / "base_leaves_sun_pea.png",
        "stem_path": HYBRIDS_DIR / "stem_sun_pea.png",
        "crimson_leaves": False,
        "sun_halo": True,
        "sun_halo_opacity": 0.40,
        "head_w": 108.0,
        "head_off": (8.0, 20.0),
        "leaves_w": 98.0,
        "muzzle_px": (58.0, 82.0),
        "actions": ["Idle", "PlantPop", "Shoot", "ProduceSun", "Hit"],
        "shoot_style": "standard",
    },
    "cherry_shooter": {
        "display_name": "Cherry-Pea",
        "head_path": HYBRIDS_DIR / "head_cherry_shooter.png",
        "leaves_path": HYBRIDS_DIR / "base_leaves_cherry_fusion.png",
        "crimson_leaves": True,
        "sun_halo": False,
        "head_w": 110.0,
        "head_off": (4.0, 24.0),
        "leaves_w": 98.0,
        "muzzle_px": (58.0, 82.0),
        "actions": ["Idle", "PlantPop", "Shoot", "Hit"],
        "shoot_style": "heavy",
    },
    "cherry_gatling": {
        "display_name": "Cherry Gatling",
        "head_path": HYBRIDS_DIR / "head_cherry_gatling.png",
        "leaves_path": HYBRIDS_DIR / "base_leaves_cherry_fusion.png",
        "crimson_leaves": True,
        "sun_halo": False,
        "head_w": 122.0,
        "head_off": (6.0, 26.0),
        "leaves_w": 104.0,
        "muzzle_px": (68.0, 82.0),
        "actions": ["Idle", "PlantPop", "BurstShoot", "Hit"],
        "shoot_style": "gatling",
    },
}


def build_stem_plant(plant_id: str, cfg: dict, force: bool) -> dict:
    blend_path = RIGS_DIR / f"{plant_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists (pass --force to rebuild)")
        return {}

    lib.reset_scene(canvas=PLANT_CANVAS, pivot=PLANT_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{plant_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{plant_id}", parent=root_coll)

    # All bones point straight up (+Y) so local X=right, Y=up, rotZ=CCW!
    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 20), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_leaves", "head_px": (0, 6), "tail_px": (0, 24), "parent": "ROOT", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_stem_base", "head_px": (-2, 14), "tail_px": (-2, 42), "parent": "ROOT", "group": "Controls", "palette": "THEME03", "deform": True},
        {"name": "CTRL_stem_top", "head_px": (0, 42), "tail_px": (0, 68), "parent": "CTRL_stem_base", "group": "Controls", "palette": "THEME03", "deform": True},
        {"name": "CTRL_head", "head_px": (2, 66), "tail_px": (2, 108), "parent": "CTRL_stem_top", "group": "Controls", "palette": "THEME04"},
        {"name": "SOCKET_muzzle", "head_px": cfg["muzzle_px"], "tail_px": (cfg["muzzle_px"][0], cfg["muzzle_px"][1] + 14), "parent": "CTRL_head", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 56), "tail_px": (0, 70), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    if cfg["sun_halo"]:
        bones.append({
            "name": "CTRL_petal_halo",
            "head_px": (cfg["head_off"][0] - (4.0 if plant_id == "pea_sunflower" else 0.0), 66.0 + cfg["head_off"][1]),
            "tail_px": (cfg["head_off"][0] - (4.0 if plant_id == "pea_sunflower" else 0.0), 90.0 + cfg["head_off"][1]),
            "parent": "CTRL_head",
            "group": "Controls",
            "palette": "THEME02",
        })

    arm = lib.create_armature(f"ARM_{plant_id}", bones, root_coll)

    # 0. Contact shadow
    _add_soft_shadow(mesh_coll, width_px=cfg["leaves_w"] * 1.02, y_px=-2.0)

    # 1. Grounded base leaves
    leaves_path = cfg.get("leaves_path") or (PARTS_PLANTS / ("base_leaves_crimson.png" if cfg["crimson_leaves"] else "base_leaves_green.png"))
    leaves_obj = lib.create_cutout_plane(
        name=f"{plant_id}_BaseLeaves",
        image_path=leaves_path,
        target_px=cfg["leaves_w"],
        fit_height=False,
        center_px=(0.0, 14.0),
        z_layer=0.01,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(leaves_obj, arm, "CTRL_leaves")

    # 2. Flexible S-bend stem (2x8 subdivided quad weighted across stem_base -> stem_top!)
    stem_path = cfg.get("stem_path") or (PARTS_PLANTS / "stem_green.png")
    stem_obj = lib.create_cutout_plane(
        name=f"{plant_id}_Stem",
        image_path=stem_path,
        target_px=58.0,
        fit_height=True,
        center_px=(-4.0, 38.0),
        z_layer=0.02,
        collection=mesh_coll,
        subdiv_x=2,
        subdiv_y=8,
    )
    lib.bind_weighted_mesh(
        stem_obj,
        arm,
        lambda _u, v: {
            "CTRL_stem_base": max(0.0, 1.0 - v * 1.25),
            "CTRL_stem_top": min(1.0, max(0.0, (v - 0.15) * 1.25)),
        },
    )

    # 3. Optional rotating Sunflower petal halo
    if cfg["sun_halo"]:
        hx = cfg["head_off"][0] - (4.0 if plant_id == "pea_sunflower" else 0.0)
        hy = 66.0 + cfg["head_off"][1]
        halo_obj = lib.create_cutout_plane(
            name=f"{plant_id}_SunHalo",
            image_path=PARTS_PLANTS / "sun_petal_ring.png",
            target_px=cfg["head_w"] * 1.06,
            fit_height=False,
            center_px=(hx, hy),
            z_layer=0.03,
            collection=mesh_coll,
            tint=(1.0, 0.98, 0.72, 1.0),
            opacity=float(cfg.get("sun_halo_opacity", 0.62)),
        )
        lib.bind_rigid_to_bone(halo_obj, arm, "CTRL_petal_halo")

    # 4. Expressive articulated head
    head_path = cfg.get("head_path") or (PARTS_PLANTS / cfg["head_file"])
    head_obj = lib.create_cutout_plane(
        name=f"{plant_id}_Head",
        image_path=head_path,
        target_px=cfg["head_w"],
        fit_height=False,
        center_px=(2.0 + cfg["head_off"][0], 66.0 + cfg["head_off"][1]),
        z_layer=0.045,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(head_obj, arm, "CTRL_head")

    ctrl_names = ["ROOT", "CTRL_leaves", "CTRL_stem_base", "CTRL_stem_top", "CTRL_head"]
    if cfg["sun_halo"]:
        ctrl_names.append("CTRL_petal_halo")

    action_meta: dict[str, dict] = {}

    # --- Action 1: Idle (48f loop, authentic PvZ2 figure-8 groove + stem-to-head follow-through lag!) ---
    act_name = f"{plant_id}__Idle"
    act, slot = lib.begin_action(arm, act_name)
    sway_amp = 7.5 if plant_id == "sunflower" else (4.8 if plant_id == "cherry_gatling" else 6.2)
    for f in range(1, 50, 4):
        phase = ((f - 1) / 48.0) * math.tau
        s = math.sin(phase)
        bob = math.sin(phase * 2.0 + 0.35)
        lag = math.sin(phase - 0.65)
        lib.key_bone(arm, "ROOT", f, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_leaves", f, scale=(1.0 + bob * 0.025, 1.0 - bob * 0.018))
        lib.key_bone(arm, "CTRL_stem_base", f, rot_deg=s * sway_amp, scale=(1.0 - bob * 0.02, 1.0 + bob * 0.032))
        lib.key_bone(arm, "CTRL_stem_top", f, rot_deg=lag * (sway_amp * 0.7))
        lib.key_bone(arm, "CTRL_head", f, loc_px=(0.0, bob * 2.2), rot_deg=lag * 5.0, scale=(1.0 + bob * 0.03, 1.0 - bob * 0.03))
        if cfg["sun_halo"]:
            lib.key_bone(arm, "CTRL_petal_halo", f, rot_deg=s * 14.0, scale=(1.0 + bob * 0.06, 1.0 + bob * 0.06))
    lib.finalize_action(act, slot)
    action_meta["Idle"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 48], "sample_step": 2, "events": []}

    # --- Action 2: PlantPop (12f elastic squash-and-stretch planting bounce!) ---
    act_name = f"{plant_id}__PlantPop"
    act, slot = lib.begin_action(arm, act_name)
    pop_keys = [
        (1, (1.34, 0.62), -6.0),
        (4, (0.86, 1.18), 4.0),
        (7, (1.06, 0.94), -2.0),
        (10, (0.98, 1.02), 0.8),
        (12, (1.0, 1.0), 0.0),
    ]
    for f, sc, rot in pop_keys:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, scale=sc)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=rot)
    lib.finalize_action(act, slot)
    action_meta["PlantPop"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 12], "sample_step": 1, "events": [{"frame": 0, "name": "plant_pop"}]}

    # --- Action 3: Shoot / BurstShoot (3-phase PvZ2 cheek-puff anticipation -> explosive spit -> follow-through!) ---
    if "Shoot" in cfg["actions"]:
        act_name = f"{plant_id}__Shoot"
        act, slot = lib.begin_action(arm, act_name)
        heavy = cfg["shoot_style"] == "heavy"
        amp = 1.25 if heavy else 1.0
        # 16f @ 24fps = 0.667s; fire event at frame 6 (0.25s anticipation -> snappy spit!)
        frames_spec = [
            # (f, stem_b_rot, stem_t_rot, head_dx, head_dy, head_rot, head_sx, head_sy, leaf_sx)
            (1, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0),
            (5, 14.0 * amp, 10.0 * amp, -4.5 * amp, 2.0, 8.0 * amp, 0.82, 1.22, 0.96),    # Cheek puff pullback!
            (7, -14.0 * amp, -10.0 * amp, 5.0 * amp, -1.0, -7.0 * amp, 1.24, 0.80, 1.09), # Spit lunge (locked to stem!)
            (10, 5.0, 3.5, -1.8, 0.6, 3.0, 0.94, 1.07, 0.98),                             # Elastic rebound
            (13, -2.0, -1.2, 0.8, -0.2, -1.0, 1.02, 0.98, 1.01),
            (16, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0),
        ]
        for f, sb, st, hx, hy, hr, sx, sy, lsx in frames_spec:
            lib.key_bone(arm, "ROOT", f, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))
            lib.key_bone(arm, "CTRL_leaves", f, scale=(lsx, 2.0 - lsx))
            lib.key_bone(arm, "CTRL_stem_base", f, rot_deg=sb)
            lib.key_bone(arm, "CTRL_stem_top", f, rot_deg=st)
            lib.key_bone(arm, "CTRL_head", f, loc_px=(hx, hy), rot_deg=hr, scale=(sx, sy))
            if cfg["sun_halo"]:
                lib.key_bone(arm, "CTRL_petal_halo", f, rot_deg=hr * 1.4, scale=(sx, sy))
        lib.finalize_action(act, slot)
        action_meta["Shoot"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 6, "name": "fire"}]}

    if "BurstShoot" in cfg["actions"]:
        # Cherry Gatling 4-shot rapid rat-a-tat volley over 24 frames!
        act_name = f"{plant_id}__BurstShoot"
        act, slot = lib.begin_action(arm, act_name)
        lib.key_all_rest(arm, ctrl_names, 1)
        # Anticipation brace at frame 4
        lib.key_bone(arm, "CTRL_stem_base", 4, rot_deg=12.0)
        lib.key_bone(arm, "CTRL_stem_top", 4, rot_deg=8.0)
        lib.key_bone(arm, "CTRL_head", 4, loc_px=(-4.0, 1.5), rot_deg=6.5, scale=(0.86, 1.18))
        lib.key_bone(arm, "CTRL_leaves", 4, scale=(0.95, 1.05))
        fire_frames = [6, 10, 14, 18]
        for ff in fire_frames:
            # Kickback burst (tightly seated on stem tip!)
            lib.key_bone(arm, "CTRL_stem_base", ff, rot_deg=-10.5)
            lib.key_bone(arm, "CTRL_stem_top", ff, rot_deg=-7.0)
            lib.key_bone(arm, "CTRL_head", ff, loc_px=(4.5, -1.0), rot_deg=-6.0, scale=(1.20, 0.84))
            lib.key_bone(arm, "CTRL_leaves", ff, scale=(1.08, 0.92))
            # Rapid chamber recoil
            lib.key_bone(arm, "CTRL_stem_base", ff + 2, rot_deg=8.0)
            lib.key_bone(arm, "CTRL_stem_top", ff + 2, rot_deg=5.5)
            lib.key_bone(arm, "CTRL_head", ff + 2, loc_px=(-3.0, 1.0), rot_deg=5.0, scale=(0.89, 1.13))
            lib.key_bone(arm, "CTRL_leaves", ff + 2, scale=(0.97, 1.03))
        lib.key_all_rest(arm, ctrl_names, 24)
        lib.finalize_action(act, slot)
        action_meta["BurstShoot"] = {
            "action_name": act_name,
            "fps": 24,
            "loop": False,
            "source_range": [1, 24],
            "sample_step": 1,
            "events": [{"frame": ff - 1, "name": "fire"} for ff in fire_frames],
        }

    # --- Action 4: ProduceSun (24f cheerful puff-up + golden halo flare!) ---
    if "ProduceSun" in cfg["actions"]:
        act_name = f"{plant_id}__ProduceSun"
        act, slot = lib.begin_action(arm, act_name)
        sun_keys = [
            (1, (1.0, 1.0), 0.0, (1.0, 1.0), 0.0),
            (6, (1.14, 0.88), 5.0, (1.18, 1.18), 35.0),
            (11, (0.92, 1.12), -4.0, (1.22, 1.22), 85.0),
            (16, (1.05, 0.96), 2.5, (1.10, 1.10), 140.0),
            (24, (1.0, 1.0), 0.0, (1.0, 1.0), 180.0),
        ]
        for f, rsc, hrot, hsc, halo_rot in sun_keys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, scale=rsc)
            lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot, scale=(1.0 + (hsc[0] - 1.0) * 0.35, 1.0 + (hsc[1] - 1.0) * 0.35))
            if cfg["sun_halo"]:
                lib.key_bone(arm, "CTRL_petal_halo", f, rot_deg=halo_rot, scale=hsc)
        lib.finalize_action(act, slot)
        action_meta["ProduceSun"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 24], "sample_step": 1, "events": [{"frame": 10, "name": "spawn_sun"}]}

    # --- Action 5: Hit (8f sharp bite flinch & shudder) ---
    act_name = f"{plant_id}__Hit"
    act, slot = lib.begin_action(arm, act_name)
    hit_keys = [
        (1, 0.0, 0.0, (1.0, 1.0)),
        (2, -7.0, 10.0, (0.88, 1.12)),
        (4, 5.0, -7.0, (1.08, 0.93)),
        (6, -2.5, 3.0, (0.97, 1.03)),
        (8, 0.0, 0.0, (1.0, 1.0)),
    ]
    for f, dx, rot, sc in hit_keys:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_stem_base", f, rot_deg=rot)
        lib.key_bone(arm, "CTRL_head", f, loc_px=(dx, 0.0), rot_deg=rot * 0.8, scale=sc)
    lib.finalize_action(act, slot)
    action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 8], "sample_step": 1, "events": []}

    lib.set_active_action(arm, f"{plant_id}__Idle", 1, 48)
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
# FAMILY 2: WALL-NUT (BENDABLE WEIGHTED MESH + BLINK + CRACK VARIANTS)
# ==============================================================================

def build_wall_nut(force: bool) -> dict:
    plant_id = "wall_nut"
    blend_path = RIGS_DIR / f"{plant_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=PLANT_CANVAS, pivot=PLANT_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{plant_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{plant_id}", parent=root_coll)

    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 20), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_base", "head_px": (0, 4), "tail_px": (0, 38), "parent": "ROOT", "group": "Controls", "palette": "THEME04", "deform": True},
        {"name": "CTRL_mid", "head_px": (0, 38), "tail_px": (0, 74), "parent": "CTRL_base", "group": "Controls", "palette": "THEME04", "deform": True},
        {"name": "CTRL_top", "head_px": (0, 74), "tail_px": (0, 112), "parent": "CTRL_mid", "group": "Controls", "palette": "THEME04", "deform": True},
        {"name": "CTRL_blink", "head_px": (8, 72), "tail_px": (8, 86), "parent": "CTRL_top", "group": "Controls", "palette": "THEME02"},
        {"name": "SOCKET_muzzle", "head_px": (40, 62), "tail_px": (40, 76), "parent": "CTRL_mid", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 56), "tail_px": (0, 70), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    arm = lib.create_armature(f"ARM_{plant_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=96.0, y_px=-2.0)

    def _nut_weights(_u: float, v: float) -> dict[str, float]:
        # Smooth 3-bone spine gradient along vertical height (0=bottom, 1=top)
        w_base = max(0.0, 1.0 - v * 2.0)
        w_mid = max(0.0, 1.0 - abs(v - 0.5) * 2.2)
        w_top = max(0.0, (v - 0.5) * 2.0)
        return {"CTRL_base": w_base, "CTRL_mid": w_mid, "CTRL_top": w_top}

    # Main healthy mesh + Damage1 + Damage2 variants all bound to the SAME spine!
    # Note: wall_nut.png is 320x320 with content bbox y=[20..300] (bottom=300 -> 20px pad),
    # scaled to target height 124px -> center_y = 56px sits cleanly on ground y=0!
    body_healthy = lib.create_cutout_plane(
        name="wall_nut_Healthy",
        image_path=PLANTS_DIR / "wall_nut.png",
        target_px=126.0,
        fit_height=True,
        center_px=(0.0, 56.0),
        z_layer=0.02,
        collection=mesh_coll,
        subdiv_x=8,
        subdiv_y=12,
    )
    lib.bind_weighted_mesh(body_healthy, arm, _nut_weights)

    # Damage1 & Damage2 variants (kept hidden in healthy Idle/PlantPop/Hit, shown in Damage1/Damage2 preview!)
    body_dmg1 = lib.create_cutout_plane(
        name="wall_nut_Damage1",
        image_path=PLANTS_DIR / "wall_nut_dmg1.png",
        target_px=126.0,
        fit_height=True,
        center_px=(0.0, 56.0),
        z_layer=0.025,
        collection=mesh_coll,
        subdiv_x=8,
        subdiv_y=12,
    )
    lib.bind_weighted_mesh(body_dmg1, arm, _nut_weights)
    body_dmg1.hide_viewport = True
    body_dmg1.hide_render = True

    body_dmg2 = lib.create_cutout_plane(
        name="wall_nut_Damage2",
        image_path=PLANTS_DIR / "wall_nut_dmg2.png",
        target_px=126.0,
        fit_height=True,
        center_px=(0.0, 56.0),
        z_layer=0.03,
        collection=mesh_coll,
        subdiv_x=8,
        subdiv_y=12,
    )
    lib.bind_weighted_mesh(body_dmg2, arm, _nut_weights)
    body_dmg2.hide_viewport = True
    body_dmg2.hide_render = True

    # Painted closed eyelids aligned over wall_nut.png's detected eye box (119..255, 93..154 in 320x320)
    # Center of box in 320x320: x = 187 -> +27px from 160; y = 123.5 -> +36.5px above 160
    scale_wn = 126.0 / 320.0
    blink_w = (255 - 119) * scale_wn
    blink_cx = (187.0 - 160.0) * scale_wn
    blink_cy = 56.0 + (160.0 - 123.5) * scale_wn
    blink_obj = lib.create_cutout_plane(
        name="wall_nut_BlinkLids",
        image_path=CUTOUTS_DIR / "wall_nut" / "wall_nut_blink.png",
        target_px=blink_w,
        fit_height=False,
        center_px=(blink_cx, blink_cy),
        z_layer=0.045,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(blink_obj, arm, "CTRL_blink")

    ctrl_names = ["ROOT", "CTRL_base", "CTRL_mid", "CTRL_top", "CTRL_blink"]
    action_meta: dict[str, dict] = {}

    # --- Idle (48f slow sturdy breath + cute blink at frames 32..35!) ---
    act_name = f"{plant_id}__Idle"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 50, 4):
        phase = ((f - 1) / 48.0) * math.tau
        sway = math.sin(phase)
        bob = math.sin(phase * 2.0)
        lib.key_bone(arm, "ROOT", f, scale=(1.0 + bob * 0.024, 1.0 - bob * 0.024))
        lib.key_bone(arm, "CTRL_base", f, rot_deg=sway * 1.8)
        lib.key_bone(arm, "CTRL_mid", f, rot_deg=sway * 2.2)
        lib.key_bone(arm, "CTRL_top", f, rot_deg=sway * 1.6)
        lib.key_bone(arm, "CTRL_blink", f, scale=(0.001, 0.001))
    # Crisp blink at frames 31 -> 33 -> 36 (scale CTRL_blink from 0 to 1 and back!)
    lib.key_bone(arm, "CTRL_blink", 31, scale=(0.001, 0.001))
    lib.key_bone(arm, "CTRL_blink", 32, scale=(1.0, 1.0))
    lib.key_bone(arm, "CTRL_blink", 35, scale=(1.0, 1.0))
    lib.key_bone(arm, "CTRL_blink", 36, scale=(0.001, 0.001))
    lib.finalize_action(act, slot)
    action_meta["Idle"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 48], "sample_step": 2, "events": []}

    # --- PlantPop (12f heavy chunky thud-bounce!) ---
    act_name = f"{plant_id}__PlantPop"
    act, slot = lib.begin_action(arm, act_name)
    for f, sc in [(1, (1.30, 0.68)), (4, (0.90, 1.14)), (7, (1.05, 0.95)), (12, (1.0, 1.0))]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, scale=sc)
        lib.key_bone(arm, "CTRL_blink", f, scale=(0.001, 0.001))
    lib.finalize_action(act, slot)
    action_meta["PlantPop"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 12], "sample_step": 1, "events": []}

    # --- Hit / Chew Shudder (10f jitter + lean back + wince blink!) ---
    act_name = f"{plant_id}__Hit"
    act, slot = lib.begin_action(arm, act_name)
    shudder = [
        (1, 0.0, 0.0, (1.0, 1.0), 0.001),
        (2, -5.0, 7.5, (0.92, 1.08), 1.0),
        (4, 4.0, -5.5, (1.06, 0.94), 1.0),
        (6, -3.0, 3.8, (0.96, 1.04), 1.0),
        (8, 1.5, -1.8, (1.02, 0.98), 0.001),
        (10, 0.0, 0.0, (1.0, 1.0), 0.001),
    ]
    for f, dx, rot, sc, blk in shudder:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, loc_px=(dx, 0.0), scale=sc)
        lib.key_bone(arm, "CTRL_mid", f, rot_deg=rot)
        lib.key_bone(arm, "CTRL_top", f, rot_deg=rot * 0.7)
        lib.key_bone(arm, "CTRL_blink", f, scale=(blk, blk))
    lib.finalize_action(act, slot)
    action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 10], "sample_step": 1, "events": []}

    lib.set_active_action(arm, f"{plant_id}__Idle", 1, 48)
    lib.pack_and_save(blend_path, arm)

    manifest = {
        "schema_version": 1,
        "character_id": plant_id,
        "display_name": "Wall-nut",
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
    print(f"[BUILT] {blend_path.name} ({len(action_meta)} actions + Damage1/Damage2 variant meshes)")
    return manifest


# ==============================================================================
# FAMILY 3: POTATO MINE (DIRT COLLAR + POP-UP POTATO + PULSING ANTENNA BEACON)
# ==============================================================================

def build_potato_mine(force: bool) -> dict:
    plant_id = "potato_mine"
    blend_path = RIGS_DIR / f"{plant_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=PLANT_CANVAS, pivot=PLANT_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{plant_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{plant_id}", parent=root_coll)

    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 16), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_buried", "head_px": (0, 10), "tail_px": (0, 30), "parent": "ROOT", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_dirt", "head_px": (0, 8), "tail_px": (0, 26), "parent": "ROOT", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_body", "head_px": (0, 28), "tail_px": (0, 62), "parent": "ROOT", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_antenna", "head_px": (-2, 62), "tail_px": (-4, 96), "parent": "CTRL_body", "group": "Controls", "palette": "THEME02"},
        {"name": "CTRL_glow", "head_px": (-6, 84), "tail_px": (-6, 98), "parent": "CTRL_antenna", "group": "Controls", "palette": "THEME02"},
        {"name": "SOCKET_muzzle", "head_px": (0, 74), "tail_px": (0, 88), "parent": "CTRL_antenna", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 36), "tail_px": (0, 50), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    arm = lib.create_armature(f"ARM_{plant_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=106.0, y_px=-2.0)

    # All segmented parts came from 320x320 potato_mine.png -> scale = 114/320 = 0.35625
    # Ground bottom of potato_mine is y=300 in 320x320!
    sc = 114.0 / 320.0
    def _from_box(box: tuple[int, int, int, int]) -> tuple[float, tuple[float, float]]:
        x0, y0, x1, y1 = box
        cx = ((x0 + x1) * 0.5 - 160.0) * sc
        cy = (300.0 - (y0 + y1) * 0.5) * sc
        w = (x1 - x0) * sc
        return w, (cx, cy)

    # Exact bounding boxes saved by prepare_cutout_parts.py:
    w_dirt, c_dirt = _from_box((16, 196, 304, 304))
    w_body, c_body = _from_box((59, 133, 266, 296))
    w_ant, c_ant = _from_box((112, 55, 180, 156))

    buried_obj = lib.create_cutout_plane(
        name="potato_mine_BuriedMound",
        image_path=PROPS_DIR / "buried_mine.png",
        target_px=114.0,
        fit_height=True,
        center_px=(0.0, 50.0),
        z_layer=0.015,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(buried_obj, arm, "CTRL_buried")

    body_obj = lib.create_cutout_plane(
        name="potato_mine_Body",
        image_path=CUTOUTS_DIR / "potato_mine" / "potato_body.png",
        target_px=w_body,
        fit_height=False,
        center_px=c_body,
        z_layer=0.025,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(body_obj, arm, "CTRL_body")

    dirt_obj = lib.create_cutout_plane(
        name="potato_mine_DirtCollar",
        image_path=CUTOUTS_DIR / "potato_mine" / "potato_dirt.png",
        target_px=w_dirt,
        fit_height=False,
        center_px=c_dirt,
        z_layer=0.035,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(dirt_obj, arm, "CTRL_dirt")

    ant_obj = lib.create_cutout_plane(
        name="potato_mine_Antenna",
        image_path=CUTOUTS_DIR / "potato_mine" / "potato_antenna.png",
        target_px=w_ant,
        fit_height=False,
        center_px=c_ant,
        z_layer=0.03,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(ant_obj, arm, "CTRL_antenna")

    glow_obj = lib.create_cutout_plane(
        name="potato_mine_BeaconGlow",
        image_path=CUTOUTS_DIR / "potato_mine" / "potato_glow.png",
        target_px=46.0,
        fit_height=False,
        center_px=(c_ant[0] - 2.0, c_ant[1] + 9.0),
        z_layer=0.045,
        collection=mesh_coll,
        opacity=0.85,
    )
    lib.bind_rigid_to_bone(glow_obj, arm, "CTRL_glow")

    ctrl_names = ["ROOT", "CTRL_buried", "CTRL_dirt", "CTRL_body", "CTRL_antenna", "CTRL_glow"]
    action_meta: dict[str, dict] = {}

    # --- Action 1: ArmedIdle (36f loop — cute bouncy potato + wobbling antenna + pulsing red beacon!) ---
    act_name = f"{plant_id}__ArmedIdle"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 38, 3):
        phase = ((f - 1) / 36.0) * math.tau
        bob = math.sin(phase * 2.0)
        sway = math.sin(phase)
        pulse = 0.5 + 0.5 * math.sin(phase * 3.0)
        lib.key_bone(arm, "ROOT", f, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_buried", f, scale=(0.001, 0.001))
        lib.key_bone(arm, "CTRL_dirt", f, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_body", f, loc_px=(0.0, bob * 2.2), rot_deg=sway * 2.5, scale=(1.0 + bob * 0.035, 1.0 - bob * 0.035))
        lib.key_bone(arm, "CTRL_antenna", f, rot_deg=math.sin(phase - 0.5) * 10.0)
        gsc = 0.45 + pulse * 0.85
        lib.key_bone(arm, "CTRL_glow", f, scale=(gsc, gsc))
    lib.finalize_action(act, slot)
    action_meta["ArmedIdle"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 36], "sample_step": 2, "events": []}

    # --- Action 2: Buried (36f loop — dirt mound occasionally wiggles eagerly!) ---
    act_name = f"{plant_id}__Buried"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 38, 3):
        wiggle = 0.0
        if 15 <= f <= 25:
            wiggle = math.sin((f - 15) * 1.9) * 5.5
        lib.key_bone(arm, "ROOT", f, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_buried", f, rot_deg=wiggle, scale=(1.0 + abs(wiggle) * 0.008, 1.0 - abs(wiggle) * 0.006))
        lib.key_bone(arm, "CTRL_dirt", f, scale=(0.001, 0.001))
        lib.key_bone(arm, "CTRL_body", f, scale=(0.001, 0.001))
        lib.key_bone(arm, "CTRL_antenna", f, scale=(0.001, 0.001))
        lib.key_bone(arm, "CTRL_glow", f, scale=(0.001, 0.001))
    lib.finalize_action(act, slot)
    action_meta["Buried"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 36], "sample_step": 2, "events": []}

    # --- Action 3: PopUp (16f bursts triumphantly out of dirt collar!) ---
    act_name = f"{plant_id}__PopUp"
    act, slot = lib.begin_action(arm, act_name)
    popup_keys = [
        (1, 1.0, 0.001, (0.0, -4.0), (0.001, 0.001), 0.0, 0.001),
        (3, 1.06, 0.001, (0.0, -4.0), (0.001, 0.001), 0.0, 0.001),
        (5, 0.001, 1.14, (0.0, -4.0), (0.92, 0.42), -12.0, 0.2),
        (8, 0.001, 1.06, (0.0, 11.0), (0.86, 1.22), 14.0, 1.22),
        (11, 0.001, 1.02, (0.0, -1.5), (1.16, 0.86), -9.0, 0.9),
        (14, 0.001, 1.0, (0.0, 1.5), (0.96, 1.05), 4.0, 1.05),
        (16, 0.001, 1.0, (0.0, 0.0), (1.0, 1.0), 0.0, 0.9),
    ]
    for f, bsc, dsc, bloc, sc, arot, gsc in popup_keys:
        lib.key_bone(arm, "ROOT", f, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_buried", f, scale=(bsc, bsc))
        lib.key_bone(arm, "CTRL_dirt", f, scale=(dsc, dsc))
        lib.key_bone(arm, "CTRL_body", f, loc_px=bloc, scale=sc)
        lib.key_bone(arm, "CTRL_antenna", f, rot_deg=arot, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_glow", f, scale=(gsc, gsc))
    lib.finalize_action(act, slot)
    action_meta["PopUp"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 6, "name": "armed"}]}

    # --- Action 4: Explode (14f urgent swell & frantic beacon before SPUDOW!) ---
    act_name = f"{plant_id}__Explode"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 15, 2):
        t = (f - 1) / 13.0
        sc_v = 1.0 + t * 0.42
        jit = math.sin(f * 2.8) * (4.0 * t)
        lib.key_bone(arm, "ROOT", f, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_buried", f, scale=(0.001, 0.001))
        lib.key_bone(arm, "CTRL_dirt", f, scale=(1.0 + t * 0.15, 1.0))
        lib.key_bone(arm, "CTRL_body", f, loc_px=(jit, t * 8.0), scale=(sc_v, sc_v * (1.0 - 0.12 * math.sin(f * 2.0))))
        lib.key_bone(arm, "CTRL_antenna", f, rot_deg=math.sin(f * 3.1) * 22.0)
        lib.key_bone(arm, "CTRL_glow", f, scale=(1.0 + t * 1.5, 1.0 + t * 1.5))
    lib.finalize_action(act, slot)
    action_meta["Explode"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 14], "sample_step": 1, "events": [{"frame": 12, "name": "detonate"}]}

    lib.set_active_action(arm, f"{plant_id}__ArmedIdle", 1, 36)
    lib.pack_and_save(blend_path, arm)

    manifest = {
        "schema_version": 1,
        "character_id": plant_id,
        "display_name": "Potato Mine",
        "category": "plant",
        "blend_file": f"rigs/{plant_id}.blend",
        "armature_name": arm.name,
        "collection_name": root_coll.name,
        "canvas": list(PLANT_CANVAS),
        "pivot": list(PLANT_PIVOT),
        "ground_offset": [0, 42],
        "pixels_per_unit": int(lib.PIXELS_PER_UNIT),
        "default_action": "ArmedIdle",
        "sockets": {"muzzle": "SOCKET_muzzle", "vfx": "SOCKET_vfx"},
        "actions": action_meta,
    }
    _save_manifest(plant_id, manifest)
    print(f"[BUILT] {blend_path.name} ({len(action_meta)} actions)")
    return manifest


# ==============================================================================
# FAMILY 4: CHERRY BOMB (INDEPENDENT TWIN CHERRIES + CURVED STEMS + FUSE SWELL)
# ==============================================================================

def build_cherry_bomb(force: bool) -> dict:
    plant_id = "cherry_bomb"
    blend_path = RIGS_DIR / f"{plant_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=PLANT_CANVAS, pivot=PLANT_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{plant_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{plant_id}", parent=root_coll)

    sc = 114.0 / 320.0
    def _from_box(box: tuple[int, int, int, int]) -> tuple[float, tuple[float, float]]:
        x0, y0, x1, y1 = box
        cx = ((x0 + x1) * 0.5 - 160.0) * sc
        cy = (302.0 - (y0 + y1) * 0.5) * sc
        w = (x1 - x0) * sc
        return w, (cx, cy)

    w_stems, c_stems = _from_box((93, 16, 255, 190))
    w_left, c_left = _from_box((30, 162, 182, 304))
    w_right, c_right = _from_box((147, 142, 289, 280))

    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 20), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_stems", "head_px": (2, 74), "tail_px": (2, 108), "parent": "ROOT", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_cherry_left", "head_px": c_left, "tail_px": (c_left[0], c_left[1] + 28), "parent": "ROOT", "group": "Controls", "palette": "THEME02"},
        {"name": "CTRL_cherry_right", "head_px": c_right, "tail_px": (c_right[0], c_right[1] + 28), "parent": "ROOT", "group": "Controls", "palette": "THEME02"},
        {"name": "SOCKET_muzzle", "head_px": (0, 48), "tail_px": (0, 62), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 46), "tail_px": (0, 60), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    arm = lib.create_armature(f"ARM_{plant_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=96.0, y_px=-2.0)

    right_obj = lib.create_cutout_plane(
        name="cherry_bomb_Right",
        image_path=CUTOUTS_DIR / "cherry_bomb" / "cherry_right.png",
        target_px=w_right,
        fit_height=False,
        center_px=c_right,
        z_layer=0.02,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(right_obj, arm, "CTRL_cherry_right")

    left_obj = lib.create_cutout_plane(
        name="cherry_bomb_Left",
        image_path=CUTOUTS_DIR / "cherry_bomb" / "cherry_left.png",
        target_px=w_left,
        fit_height=False,
        center_px=c_left,
        z_layer=0.03,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(left_obj, arm, "CTRL_cherry_left")

    stems_obj = lib.create_cutout_plane(
        name="cherry_bomb_Stems",
        image_path=CUTOUTS_DIR / "cherry_bomb" / "cherry_stems.png",
        target_px=w_stems,
        fit_height=False,
        center_px=c_stems,
        z_layer=0.04,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(stems_obj, arm, "CTRL_stems")

    ctrl_names = ["ROOT", "CTRL_stems", "CTRL_cherry_left", "CTRL_cherry_right"]
    action_meta: dict[str, dict] = {}

    # --- Idle (36f feisty twin-cherry bounce) ---
    act_name = f"{plant_id}__Idle"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 38, 3):
        phase = ((f - 1) / 36.0) * math.tau
        s = math.sin(phase)
        b = math.sin(phase * 2.0)
        lib.key_bone(arm, "ROOT", f, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_stems", f, loc_px=(0.0, b * 2.0), rot_deg=s * 5.0)
        lib.key_bone(arm, "CTRL_cherry_left", f, loc_px=(-abs(b) * 1.2, b * 2.5), rot_deg=s * 6.0, scale=(1.0 + b * 0.03, 1.0 - b * 0.03))
        lib.key_bone(arm, "CTRL_cherry_right", f, loc_px=(abs(b) * 1.2, -b * 2.2), rot_deg=-s * 6.0, scale=(1.0 - b * 0.03, 1.0 + b * 0.03))
    lib.finalize_action(act, slot)
    action_meta["Idle"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 36], "sample_step": 2, "events": []}

    # --- PlantPop (12f punchy drop) ---
    act_name = f"{plant_id}__PlantPop"
    act, slot = lib.begin_action(arm, act_name)
    for f, sc_r in [(1, (1.32, 0.65)), (4, (0.88, 1.18)), (8, (1.05, 0.95)), (12, (1.0, 1.0))]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, scale=sc_r)
    lib.finalize_action(act, slot)
    action_meta["PlantPop"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 12], "sample_step": 1, "events": []}

    # --- FuseSwell (24f iconic PvZ2 inflation: cherries pull apart, swell 1.38x & vibrate furiously!) ---
    act_name = f"{plant_id}__FuseSwell"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 25, 2):
        t = (f - 1) / 23.0
        swell = 1.0 + (t ** 1.35) * 0.36
        vib = math.sin(f * 3.0) * (4.5 * t)
        lib.key_bone(arm, "ROOT", f, loc_px=(vib, 0.0), scale=(1.0 + t * 0.08, 1.0 + t * 0.08))
        lib.key_bone(arm, "CTRL_stems", f, loc_px=(0.0, t * 8.0), rot_deg=math.sin(f * 2.5) * (9.0 * t), scale=(1.0 + t * 0.14, 1.0 - t * 0.10))
        lib.key_bone(arm, "CTRL_cherry_left", f, loc_px=(-t * 10.0, t * 3.0), rot_deg=t * 16.0 + vib, scale=(swell, swell))
        lib.key_bone(arm, "CTRL_cherry_right", f, loc_px=(t * 10.0, t * 4.0), rot_deg=-t * 16.0 - vib, scale=(swell, swell))
    lib.finalize_action(act, slot)
    action_meta["FuseSwell"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 24], "sample_step": 1, "events": [{"frame": 22, "name": "explode"}]}

    lib.set_active_action(arm, f"{plant_id}__Idle", 1, 36)
    lib.pack_and_save(blend_path, arm)

    manifest = {
        "schema_version": 1,
        "character_id": plant_id,
        "display_name": "Cherry Bomb",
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
# FAMILY 5: ARTICULATED POPANIM ZOMBIES
# (normal_zombie, bucket_zombie, peashooter_zombie)
# ==============================================================================

ZOMBIE_CONFIGS: dict[str, dict] = {
    "normal_zombie": {
        "display_name": "Basic Zombie",
        "has_jaw": True,
        "has_bucket": False,
        "pea_head": False,
        "actions": ["Walk", "Eat", "Hit", "Death"],
    },
    "bucket_zombie": {
        "display_name": "Buckethead Zombie",
        "has_jaw": True,
        "has_bucket": True,
        "pea_head": False,
        "actions": ["Walk", "Eat", "Hit", "BucketBreak", "Death"],
    },
    "peashooter_zombie": {
        "display_name": "Peashooter Zombie",
        "has_jaw": False,
        "has_bucket": False,
        "pea_head": True,
        "actions": ["Walk", "Eat", "Shoot", "Hit", "Death"],
    },
}


def build_zombie(zombie_id: str, cfg: dict, force: bool) -> dict:
    blend_path = RIGS_DIR / f"{zombie_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=ZOMBIE_CANVAS, pivot=ZOMBIE_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{zombie_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{zombie_id}", parent=root_coll)

    # Exact PvZ2 ZombieRig proportions flipped to Y-up (feet at Y=0, hips Y=52, torso Y=48..102, head Y=106..158):
    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 18), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_pelvis", "head_px": (0, 52), "tail_px": (0, 68), "parent": "ROOT", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_leg_back", "head_px": (10, 52), "tail_px": (10, 74), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_leg_front", "head_px": (-5, 52), "tail_px": (-5, 74), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_torso", "head_px": (0, 48), "tail_px": (0, 96), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_arm_back", "head_px": (-12, 88), "tail_px": (-12, 108), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_arm_front", "head_px": (12, 86), "tail_px": (12, 106), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_head", "head_px": (-4, 102), "tail_px": (-4, 138), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME04"},
        {"name": "SOCKET_muzzle", "head_px": (-52, 124), "tail_px": (-52, 138), "parent": "CTRL_head", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 82), "tail_px": (0, 96), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    if cfg["has_jaw"]:
        bones.append({
            "name": "CTRL_jaw",
            "head_px": (6, 106),
            "tail_px": (6, 122),
            "parent": "CTRL_head",
            "group": "Controls",
            "palette": "THEME02",
        })
    if cfg["has_bucket"]:
        bones.append({
            "name": "CTRL_bucket",
            "head_px": (-8, 136),
            "tail_px": (-8, 168),
            "parent": "CTRL_head",
            "group": "Controls",
            "palette": "THEME02",
        })

    arm = lib.create_armature(f"ARM_{zombie_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=98.0, y_px=-2.0)

    # Layer order (back to front via unique Z depths -> zero z-fighting!):
    # BackLeg (0.01) -> BackArm (0.02) -> FrontLeg (0.03) -> Torso (0.04) -> Jaw (0.05) -> Head (0.06) -> Bucket (0.07) -> FrontArm (0.08)
    leg_back_obj = lib.create_cutout_plane(
        name=f"{zombie_id}_BackLeg",
        image_path=PARTS_ZOMBIES / "leg.png",
        target_px=56.0,
        fit_height=True,
        center_px=(6.0, 26.0),
        z_layer=0.01,
        collection=mesh_coll,
        tint=(0.84, 0.84, 0.88, 1.0),
    )
    lib.bind_rigid_to_bone(leg_back_obj, arm, "CTRL_leg_back")

    arm_back_obj = lib.create_cutout_plane(
        name=f"{zombie_id}_BackArm",
        image_path=PARTS_ZOMBIES / "back_arm.png",
        target_px=56.0,
        fit_height=False,
        center_px=(-34.0, 80.0),
        z_layer=0.02,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(arm_back_obj, arm, "CTRL_arm_back")

    leg_front_obj = lib.create_cutout_plane(
        name=f"{zombie_id}_FrontLeg",
        image_path=PARTS_ZOMBIES / "leg.png",
        target_px=58.0,
        fit_height=True,
        center_px=(-9.0, 26.0),
        z_layer=0.03,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(leg_front_obj, arm, "CTRL_leg_front")

    torso_path = (HYBRIDS_DIR / "torso_peashooter_zombie.png") if cfg["pea_head"] else (PARTS_ZOMBIES / "torso.png")
    torso_obj = lib.create_cutout_plane(
        name=f"{zombie_id}_Torso",
        image_path=torso_path,
        target_px=72.0 if cfg["pea_head"] else 64.0,
        fit_height=True,
        center_px=(2.0, 74.0 if cfg["pea_head"] else 72.0),
        z_layer=0.04,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(torso_obj, arm, "CTRL_torso")

    if cfg["has_jaw"]:
        jaw_obj = lib.create_cutout_plane(
            name=f"{zombie_id}_Jaw",
            image_path=PARTS_ZOMBIES / "jaw.png",
            target_px=42.0,
            fit_height=False,
            center_px=(-10.0, 100.0),
            z_layer=0.05,
            collection=mesh_coll,
        )
        lib.bind_rigid_to_bone(jaw_obj, arm, "CTRL_jaw")

    if cfg["pea_head"]:
        head_obj = lib.create_cutout_plane(
            name=f"{zombie_id}_PeashooterHead",
            image_path=HYBRIDS_DIR / "head_peashooter_zombie.png",
            target_px=64.0,
            fit_height=True,
            center_px=(-16.0, 126.0),
            z_layer=0.06,
            collection=mesh_coll,
        )
    else:
        head_obj = lib.create_cutout_plane(
            name=f"{zombie_id}_HeadUpper",
            image_path=PARTS_ZOMBIES / "head_upper.png",
            target_px=54.0,
            fit_height=True,
            center_px=(-9.0, 124.0),
            z_layer=0.06,
            collection=mesh_coll,
        )
    lib.bind_rigid_to_bone(head_obj, arm, "CTRL_head")

    if cfg["has_bucket"]:
        bucket_obj = lib.create_cutout_plane(
            name=f"{zombie_id}_BucketHat",
            image_path=PARTS_ZOMBIES / "bucket_hat.png",
            target_px=58.0,
            fit_height=True,
            center_px=(-6.0, 138.0),
            z_layer=0.07,
            collection=mesh_coll,
            rot_deg=-3.5,
        )
        lib.bind_rigid_to_bone(bucket_obj, arm, "CTRL_bucket")

    arm_front_obj = lib.create_cutout_plane(
        name=f"{zombie_id}_FrontArm",
        image_path=PARTS_ZOMBIES / "front_arm.png",
        target_px=60.0,
        fit_height=False,
        center_px=(-12.0, 78.0),
        z_layer=0.08,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(arm_front_obj, arm, "CTRL_arm_front")

    ctrl_names = ["ROOT", "CTRL_pelvis", "CTRL_leg_back", "CTRL_leg_front", "CTRL_torso", "CTRL_arm_back", "CTRL_arm_front", "CTRL_head"]
    if cfg["has_jaw"]:
        ctrl_names.append("CTRL_jaw")
    if cfg["has_bucket"]:
        ctrl_names.append("CTRL_bucket")

    action_meta: dict[str, dict] = {}

    # --- Action 1: Walk (32f loop — authentic PvZ2 asymmetric shambling limp gait!) ---
    act_name = f"{zombie_id}__Walk"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 34, 4):
        phase = ((f - 1) / 32.0) * math.tau
        # Asymmetric limp waveform (one strong drag step, one quick catch-up!)
        stride = math.sin(phase) + 0.24 * math.sin(phase * 2.0 + 0.5)
        limp_drop = abs(math.sin(phase)) * 4.5 + max(0.0, math.sin(phase + 0.8)) * 2.5
        torso_lean = 6.5 + math.sin(phase - 0.5) * 4.8  # Leaning forward (CCW = left!)
        head_bob = math.sin(phase - 1.0) * 6.5
        lib.key_bone(arm, "ROOT", f, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(0.0, -limp_drop), rot_deg=math.sin(phase) * 2.5)
        lib.key_bone(arm, "CTRL_leg_front", f, rot_deg=stride * 22.0)
        lib.key_bone(arm, "CTRL_leg_back", f, rot_deg=-stride * 20.0)
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=torso_lean)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=-8.0 - stride * 12.0)
        lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=-4.0 + stride * 10.0)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=-torso_lean * 0.45 + head_bob)
        if cfg["has_jaw"]:
            lib.key_bone(arm, "CTRL_jaw", f, rot_deg=6.0 + max(0.0, math.sin(phase * 2.0)) * 9.0)
        if cfg["has_bucket"]:
            lib.key_bone(arm, "CTRL_bucket", f, rot_deg=math.sin(phase - 1.3) * 3.5)
    lib.finalize_action(act, slot)
    action_meta["Walk"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 32], "sample_step": 2, "events": []}

    # --- Action 2: Eat (20f loop — vicious 2-beat PvZ2 forward lunge + wide chomp!) ---
    act_name = f"{zombie_id}__Eat"
    act, slot = lib.begin_action(arm, act_name)
    # Two bites per 20-frame loop (frames 5 & 15)!
    eat_keys = [
        (1, 0.0, 8.0, -18.0, -10.0, 22.0, -4.0),   # Open wide & wind up
        (5, -5.0, 18.0, 16.0, 12.0, 0.0, 7.0),     # CHOMP 1!
        (10, 0.0, 9.0, -15.0, -8.0, 20.0, -3.0),   # Open wide 2
        (15, -5.5, 19.0, 18.0, 14.0, 0.0, 8.0),    # CHOMP 2!
        (21, 0.0, 8.0, -18.0, -10.0, 22.0, -4.0),
    ]
    for f, px, trot, af, ab, jrot, hrot in eat_keys:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(px, -2.5))
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=af)
        lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=ab)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
        if cfg["has_jaw"]:
            lib.key_bone(arm, "CTRL_jaw", f, rot_deg=jrot)
        if cfg["has_bucket"]:
            lib.key_bone(arm, "CTRL_bucket", f, rot_deg=-hrot * 0.5)
    lib.finalize_action(act, slot)
    action_meta["Eat"] = {
        "action_name": act_name,
        "fps": 24,
        "loop": True,
        "source_range": [1, 20],
        "sample_step": 1,
        "events": [{"frame": 4, "name": "bite"}, {"frame": 14, "name": "bite"}],
    }

    # --- Action 3: Peashooter Zombie Shoot (16f sinister leftward pea spit!) ---
    if "Shoot" in cfg["actions"]:
        act_name = f"{zombie_id}__Shoot"
        act, slot = lib.begin_action(arm, act_name)
        shoot_keys = [
            (1, 5.0, 0.0, 0.0, (1.0, 1.0)),
            (5, -8.0, 3.0, -7.0, (0.84, 1.20)),   # Puff cheeks back right (seated on neck!)
            (7, 10.0, -2.0, 8.0, (1.20, 0.84)),   # Spit lunge left (tight on neck, safe margin!)
            (11, 2.0, 1.5, -2.5, (0.95, 1.05)),
            (16, 5.0, 0.0, 0.0, (1.0, 1.0)),
        ]
        for f, trot, hdx, hrot, hsc in shoot_keys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
            lib.key_bone(arm, "CTRL_head", f, loc_px=(hdx, 0.0), rot_deg=hrot, scale=hsc)
        lib.finalize_action(act, slot)
        action_meta["Shoot"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 6, "name": "fire"}]}

    # --- Action 4: Hit (8f sharp knockback recoil + bucket rattle!) ---
    act_name = f"{zombie_id}__Hit"
    act, slot = lib.begin_action(arm, act_name)
    hit_keys = [
        (1, 0.0, 0.0, 0.0, 0.0),
        (2, 7.0, -11.0, -14.0, -16.0),
        (5, -2.5, 4.0, 6.0, 10.0),
        (8, 0.0, 0.0, 0.0, 0.0),
    ]
    for f, dx, trot, hrot, brot in hit_keys:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(dx, 0.0))
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
        if cfg["has_bucket"]:
            lib.key_bone(arm, "CTRL_bucket", f, loc_px=(0.0, abs(brot) * 0.25), rot_deg=brot)
    lib.finalize_action(act, slot)
    action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 8], "sample_step": 1, "events": []}

    # --- Action 5: BucketBreak (16f bucket pops off & tumbles inside safe canvas!) ---
    if "BucketBreak" in cfg["actions"]:
        act_name = f"{zombie_id}__BucketBreak"
        act, slot = lib.begin_action(arm, act_name)
        b_keys = [
            (1, (0.0, 0.0), 0.0, (1.0, 1.0), 0.0),
            (4, (14.0, 22.0), -35.0, (1.0, 1.0), -10.0),
            (9, (36.0, 10.0), -110.0, (0.92, 0.92), -4.0),
            (13, (54.0, -58.0), -190.0, (0.72, 0.72), 0.0),
            (16, (66.0, -108.0), -250.0, (0.001, 0.001), 0.0),
        ]
        for f, bloc, brot, bsc, hrot in b_keys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
            lib.key_bone(arm, "CTRL_bucket", f, loc_px=bloc, rot_deg=brot, scale=bsc)
        lib.finalize_action(act, slot)
        action_meta["BucketBreak"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 3, "name": "armor_drop"}]}

    # --- Action 6: Death (24f classic PvZ2 slump & dramatic topple cleanly inside 256x256!) ---
    act_name = f"{zombie_id}__Death"
    act, slot = lib.begin_action(arm, act_name)
    death_keys = [
        (1, (0.0, 0.0), 0.0, 6.0, 0.0, 0.0, 0.0, (0.0, 0.0)),
        (6, (-4.0, 4.0), -14.0, -10.0, -22.0, 26.0, -22.0, (5.0, 6.0)),
        (13, (-14.0, 14.0), -44.0, -20.0, -48.0, 34.0, -44.0, (8.0, -6.0)),
        (19, (-24.0, 22.0), -72.0, -22.0, -62.0, 28.0, -62.0, (10.0, -14.0)),
        (24, (-28.0, 24.0), -78.0, -22.0, -66.0, 26.0, -68.0, (10.0, -16.0)),
    ]
    for f, ploc, rrot, trot, afrot, lrot, hrot, hloc in death_keys:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, loc_px=ploc, rot_deg=rrot)
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=afrot)
        lib.key_bone(arm, "CTRL_leg_front", f, rot_deg=lrot)
        lib.key_bone(arm, "CTRL_head", f, loc_px=hloc, rot_deg=hrot)
        if cfg["has_jaw"]:
            lib.key_bone(arm, "CTRL_jaw", f, rot_deg=24.0 if f >= 6 else 0.0)
        if cfg["has_bucket"]:
            lib.key_bone(arm, "CTRL_bucket", f, loc_px=(hloc[0] * 0.4, hloc[1] * 0.25), rot_deg=hrot * 0.45)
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
    p.add_argument("--force", action="store_true", help="Overwrite existing .blend files")
    p.add_argument("--only", type=str, default="", help="Comma-separated character IDs to build")
    return p.parse_args(argv)


def main() -> None:
    args = parse_args()
    only = {s.strip() for s in args.only.split(",") if s.strip()}

    def _want(cid: str) -> bool:
        return not only or cid in only

    for pid, cfg in STEM_PLANT_CONFIGS.items():
        if _want(pid):
            build_stem_plant(pid, cfg, force=args.force)
    if _want("wall_nut"):
        build_wall_nut(force=args.force)
    if _want("potato_mine"):
        build_potato_mine(force=args.force)
    if _want("cherry_bomb"):
        build_cherry_bomb(force=args.force)
    for zid, cfg in ZOMBIE_CONFIGS.items():
        if _want(zid):
            build_zombie(zid, cfg, force=args.force)
    print("Pilot rig generation complete.")


if __name__ == "__main__":
    main()
