"""Generate all 13 Wave 2 50/50 Fusion 2D Cutout Puppet Rigs in Blender 5.3.1.

Wave 2 Cast (13 new fusions -> 24 total Blender rigs with the 11 pilot rigs):
  - 9 New Plant Fusions:
      pea_nut, cherry_nut, sun_nut, super_sun_nut, potato_nut,
      pea_mine, twin_sun_pea, cherry_pea_nut, obsidian_wall_nut
  - 4 New Hybrid Zombies:
      cherry_shooter_zombie, wall_nut_zombie, bucket_nut_zombie, sun_nut_zombie

Outputs:
  - blender_assets/rigs/<character_id>.blend
  - blender_assets/manifests/<character_id>.json

Usage:
  blender --background --factory-startup --python tools/blender/build_wave2_rigs.py -- --force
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
PROPS_DIR = ART_ROOT / "props"
CUTOUTS_DIR = REPO_ROOT / "blender_assets" / "source_parts"
HYBRIDS_DIR = CUTOUTS_DIR / "hybrids"
WAVE2_DIR = CUTOUTS_DIR / "wave2"
RIGS_DIR = REPO_ROOT / "blender_assets" / "rigs"
MANIFESTS_DIR = REPO_ROOT / "blender_assets" / "manifests"

PLANT_CANVAS = (224, 224)
PLANT_PIVOT = (112, 194)
ZOMBIE_CANVAS = (256, 256)
ZOMBIE_PIVOT = (96, 212)


def _save_manifest(character_id: str, manifest: dict) -> None:
    MANIFESTS_DIR.mkdir(parents=True, exist_ok=True)
    (MANIFESTS_DIR / f"{character_id}.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


def _add_soft_shadow(coll: bpy.types.Collection, width_px: float = 104.0, y_px: float = -2.0) -> bpy.types.Object:
    return lib.create_cutout_plane(
        name="SoftShadow",
        image_path=PROPS_DIR / "soft_shadow.png",
        target_px=width_px,
        fit_height=False,
        center_px=(0.0, y_px),
        z_layer=-0.05,
        collection=coll,
        opacity=0.85,
    )


# ==============================================================================
# FAMILY A: WEIGHTED BENDABLE FORTRESS / NUT / MINE FUSION PLANTS (8 RIGS)
# ==============================================================================

WEIGHTED_PLANT_CONFIGS: dict[str, dict] = {
    "pea_nut": {
        "display_name": "Pea-Nut",
        "image": WAVE2_DIR / "pea_nut.png",
        "target_h": 124.0,
        "center_px": (4.0, 62.0),
        "muzzle_px": (56.0, 62.0),
        "shadow_w": 110.0,
        "actions": ["Idle", "PlantPop", "Shoot", "Hit"],
    },
    "cherry_nut": {
        "display_name": "Explosive Cherry-Nut",
        "image": WAVE2_DIR / "cherry_nut.png",
        "target_h": 134.0,
        "center_px": (0.0, 65.0),
        "muzzle_px": (42.0, 64.0),
        "shadow_w": 100.0,
        "actions": ["Idle", "PlantPop", "Hit", "DeathBlast"],
    },
    "sun_nut": {
        "display_name": "Sun-Nut",
        "image": WAVE2_DIR / "sun_nut.png",
        "target_h": 126.0,
        "center_px": (0.0, 63.0),
        "muzzle_px": (40.0, 64.0),
        "shadow_w": 102.0,
        "sun_halo": True,
        "halo_center": (0.0, 68.0),
        "halo_w": 132.0,
        "actions": ["Idle", "PlantPop", "ProduceSun", "Hit"],
    },
    "super_sun_nut": {
        "display_name": "Super Sun-Nut",
        "image": WAVE2_DIR / "super_sun_nut.png",
        "target_h": 144.0,
        "center_px": (0.0, 72.0),
        "muzzle_px": (48.0, 74.0),
        "shadow_w": 114.0,
        "sun_halo": True,
        "halo_center": (0.0, 78.0),
        "halo_w": 148.0,
        "actions": ["Idle", "PlantPop", "ProduceSun", "SolarPulse", "Hit"],
    },
    "potato_nut": {
        "display_name": "Potato-Nut",
        "image": WAVE2_DIR / "potato_nut.png",
        "target_h": 124.0,
        "center_px": (0.0, 61.0),
        "muzzle_px": (42.0, 64.0),
        "shadow_w": 116.0,
        "beacon_pos": (-2.0, 108.0),
        "actions": ["Idle", "PlantPop", "Hit", "BlastPulse"],
    },
    "pea_mine": {
        "display_name": "Pea-Mine",
        "image": WAVE2_DIR / "pea_mine.png",
        "target_h": 120.0,
        "center_px": (4.0, 58.0),
        "muzzle_px": (52.0, 52.0),
        "shadow_w": 112.0,
        "beacon_pos": (-16.0, 106.0),
        "actions": ["Idle", "PlantPop", "Shoot", "Explode"],
    },
    "cherry_pea_nut": {
        "display_name": "Explosive Pea-Nut",
        "image": WAVE2_DIR / "cherry_pea_nut.png",
        "target_h": 136.0,
        "center_px": (4.0, 66.0),
        "muzzle_px": (60.0, 56.0),
        "shadow_w": 116.0,
        "actions": ["Idle", "PlantPop", "Shoot", "Hit", "DeathBlast"],
    },
    "obsidian_wall_nut": {
        "display_name": "Obsidian Wall-nut",
        "image": WAVE2_DIR / "obsidian_wall_nut.png",
        "target_h": 154.0,
        "center_px": (0.0, 76.0),
        "muzzle_px": (48.0, 82.0),
        "shadow_w": 114.0,
        "ember_glow": True,
        "actions": ["Idle", "PlantPop", "Hit"],
    },
}


def build_weighted_plant(plant_id: str, cfg: dict, force: bool) -> dict:
    blend_path = RIGS_DIR / f"{plant_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=PLANT_CANVAS, pivot=PLANT_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{plant_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{plant_id}", parent=root_coll)

    top_y = cfg["target_h"]
    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 20), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_base", "head_px": (0, 4), "tail_px": (0, top_y * 0.34), "parent": "ROOT", "group": "Controls", "palette": "THEME04", "deform": True},
        {"name": "CTRL_mid", "head_px": (0, top_y * 0.34), "tail_px": (0, top_y * 0.68), "parent": "CTRL_base", "group": "Controls", "palette": "THEME04", "deform": True},
        {"name": "CTRL_top", "head_px": (0, top_y * 0.68), "tail_px": (0, top_y), "parent": "CTRL_mid", "group": "Controls", "palette": "THEME04", "deform": True},
        {"name": "SOCKET_muzzle", "head_px": cfg["muzzle_px"], "tail_px": (cfg["muzzle_px"][0], cfg["muzzle_px"][1] + 14), "parent": "CTRL_mid", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, top_y * 0.5), "tail_px": (0, top_y * 0.5 + 14), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    has_halo = bool(cfg.get("sun_halo", False))
    has_beacon = "beacon_pos" in cfg
    if has_halo:
        hc = cfg["halo_center"]
        bones.append({"name": "CTRL_halo", "head_px": hc, "tail_px": (hc[0], hc[1] + 24), "parent": "CTRL_mid", "group": "Controls", "palette": "THEME02"})
    if has_beacon:
        bp = cfg["beacon_pos"]
        bones.append({"name": "CTRL_beacon", "head_px": bp, "tail_px": (bp[0], bp[1] + 16), "parent": "CTRL_top", "group": "Controls", "palette": "THEME02"})

    arm = lib.create_armature(f"ARM_{plant_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=cfg["shadow_w"], y_px=-2.0)

    if has_halo:
        halo_obj = lib.create_cutout_plane(
            name=f"{plant_id}_SolarHalo",
            image_path=PARTS_PLANTS / "sun_petal_ring.png",
            target_px=cfg["halo_w"],
            fit_height=False,
            center_px=cfg["halo_center"],
            z_layer=0.015,
            collection=mesh_coll,
            tint=(1.0, 0.96, 0.58, 1.0),
            opacity=0.45,
        )
        lib.bind_rigid_to_bone(halo_obj, arm, "CTRL_halo")

    body_obj = lib.create_cutout_plane(
        name=f"{plant_id}_Body",
        image_path=cfg["image"],
        target_px=cfg["target_h"],
        fit_height=True,
        center_px=cfg["center_px"],
        z_layer=0.03,
        collection=mesh_coll,
        subdiv_x=8,
        subdiv_y=12,
    )

    def _spine_weights(_u: float, v: float) -> dict[str, float]:
        w_base = max(0.0, 1.0 - v * 2.0)
        w_mid = max(0.0, 1.0 - abs(v - 0.5) * 2.2)
        w_top = max(0.0, (v - 0.5) * 2.0)
        return {"CTRL_base": w_base, "CTRL_mid": w_mid, "CTRL_top": w_top}

    lib.bind_weighted_mesh(body_obj, arm, _spine_weights)

    if has_beacon:
        bp = cfg["beacon_pos"]
        glow_obj = lib.create_cutout_plane(
            name=f"{plant_id}_BeaconGlow",
            image_path=CUTOUTS_DIR / "potato_mine" / "potato_glow.png",
            target_px=42.0,
            fit_height=False,
            center_px=bp,
            z_layer=0.045,
            collection=mesh_coll,
            opacity=0.82,
        )
        lib.bind_rigid_to_bone(glow_obj, arm, "CTRL_beacon")

    ctrl_names = ["ROOT", "CTRL_base", "CTRL_mid", "CTRL_top"]
    if has_halo:
        ctrl_names.append("CTRL_halo")
    if has_beacon:
        ctrl_names.append("CTRL_beacon")

    action_meta: dict[str, dict] = {}

    # --- Action 1: Idle (48f sturdy rhythmic breath & gentle bend) ---
    act_name = f"{plant_id}__Idle"
    act, slot = lib.begin_action(arm, act_name)
    heavy_nut = plant_id in ("obsidian_wall_nut", "super_sun_nut", "cherry_nut", "cherry_pea_nut")
    sway_amp = 1.6 if heavy_nut else 2.6
    for f in range(1, 50, 4):
        phase = ((f - 1) / 48.0) * math.tau
        sway = math.sin(phase)
        bob = math.sin(phase * 2.0)
        lib.key_bone(arm, "ROOT", f, loc_px=(0.0, 0.0), scale=(1.0 + bob * 0.025, 1.0 - bob * 0.022))
        lib.key_bone(arm, "CTRL_base", f, rot_deg=sway * sway_amp)
        lib.key_bone(arm, "CTRL_mid", f, rot_deg=sway * (sway_amp * 1.15))
        lib.key_bone(arm, "CTRL_top", f, rot_deg=math.sin(phase - 0.5) * sway_amp)
        if has_halo:
            lib.key_bone(arm, "CTRL_halo", f, rot_deg=sway * 18.0, scale=(1.0 + bob * 0.05, 1.0 + bob * 0.05))
        if has_beacon:
            pulse = 0.45 + 0.80 * (0.5 + 0.5 * math.sin(phase * 3.0))
            lib.key_bone(arm, "CTRL_beacon", f, scale=(pulse, pulse))
    lib.finalize_action(act, slot)
    action_meta["Idle"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 48], "sample_step": 2, "events": []}

    # --- Action 2: PlantPop (12f heavy chunky squash-and-stretch drop!) ---
    act_name = f"{plant_id}__PlantPop"
    act, slot = lib.begin_action(arm, act_name)
    for f, sc in [(1, (1.28, 0.68)), (4, (0.90, 1.14)), (7, (1.05, 0.95)), (12, (1.0, 1.0))]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, scale=sc)
    lib.finalize_action(act, slot)
    action_meta["PlantPop"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 12], "sample_step": 1, "events": [{"frame": 0, "name": "plant_pop"}]}

    # --- Action 3: Shoot (for pea_nut, cherry_pea_nut, pea_mine!) ---
    if "Shoot" in cfg["actions"]:
        act_name = f"{plant_id}__Shoot"
        act, slot = lib.begin_action(arm, act_name)
        keys = [
            (1, (1.0, 1.0), 0.0, 0.0, 0.0),
            (5, (0.86, 1.16), 9.0, 7.0, 5.0),    # Heavy lean-back windup!
            (7, (1.18, 0.86), -9.5, -7.0, -5.0), # Punchy cannon launch!
            (11, (0.96, 1.04), 3.0, 2.0, 1.5),
            (16, (1.0, 1.0), 0.0, 0.0, 0.0),
        ]
        for f, rsc, b_r, m_r, t_r in keys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, scale=rsc)
            lib.key_bone(arm, "CTRL_base", f, rot_deg=b_r)
            lib.key_bone(arm, "CTRL_mid", f, rot_deg=m_r)
            lib.key_bone(arm, "CTRL_top", f, rot_deg=t_r)
        lib.finalize_action(act, slot)
        action_meta["Shoot"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 6, "name": "fire"}]}

    # --- Action 3b: BurstShoot (4-shot heavy recoil for Ultimate Gatling!) ---
    if "BurstShoot" in cfg["actions"]:
        act_name = f"{plant_id}__BurstShoot"
        act, slot = lib.begin_action(arm, act_name)
        bkeys = [
            (1, (1.0, 1.0), 0.0, 0.0),
            (3, (0.86, 1.15), 9.0, 7.0),
            (5, (1.18, 0.85), -9.0, -7.0),
            (8, (0.88, 1.13), 8.5, 6.5),
            (10, (1.18, 0.85), -9.5, -7.5),
            (13, (0.88, 1.13), 8.5, 6.5),
            (15, (1.18, 0.85), -9.5, -7.5),
            (19, (0.96, 1.04), 2.5, 2.0),
            (24, (1.0, 1.0), 0.0, 0.0),
        ]
        for f, rsc, b_r, m_r in bkeys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, scale=rsc)
            lib.key_bone(arm, "CTRL_base", f, rot_deg=b_r)
            lib.key_bone(arm, "CTRL_mid", f, rot_deg=m_r)
            lib.key_bone(arm, "CTRL_top", f, rot_deg=m_r * 0.8)
        lib.finalize_action(act, slot)
        action_meta["BurstShoot"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 24], "sample_step": 1, "events": [{"frame": 4, "name": "fire"}, {"frame": 9, "name": "fire"}, {"frame": 14, "name": "fire"}]}

    # --- Action 3c: Chomper Devour / Chew / Swallow / Spit actions (for Wave C!) ---
    if "Bite" in cfg["actions"]:
        act_name = f"{plant_id}__Bite"
        act, slot = lib.begin_action(arm, act_name)
        for f, rsc, b_r, m_r, t_r, dx in [
            (1, (1.0, 1.0), 0.0, 0.0, 0.0, 0.0),
            (4, (0.84, 1.18), 16.0, 14.0, 10.0, -8.0),
            (7, (1.24, 0.82), -18.0, -14.0, -10.0, 14.0),
            (11, (0.96, 1.06), 4.0, 3.0, 2.0, -2.0),
            (16, (1.0, 1.0), 0.0, 0.0, 0.0, 0.0),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, loc_px=(dx, 0.0), scale=rsc)
            lib.key_bone(arm, "CTRL_base", f, rot_deg=b_r)
            lib.key_bone(arm, "CTRL_mid", f, rot_deg=m_r)
            lib.key_bone(arm, "CTRL_top", f, rot_deg=t_r)
        lib.finalize_action(act, slot)
        action_meta["Bite"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 6, "name": "chomp"}]}

    if "Chew" in cfg["actions"]:
        act_name = f"{plant_id}__Chew"
        act, slot = lib.begin_action(arm, act_name)
        for f in range(1, 26, 3):
            p = ((f - 1) / 24.0) * math.tau
            ch = math.sin(p * 2.0)
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, scale=(1.08 + ch * 0.08, 0.94 - ch * 0.07))
            lib.key_bone(arm, "CTRL_mid", f, rot_deg=math.sin(p) * 5.0)
            lib.key_bone(arm, "CTRL_top", f, rot_deg=ch * 6.0)
        lib.finalize_action(act, slot)
        action_meta["Chew"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 24], "sample_step": 2, "events": []}

    if "Swallow" in cfg["actions"]:
        act_name = f"{plant_id}__Swallow"
        act, slot = lib.begin_action(arm, act_name)
        for f, rsc, m_r in [
            (1, (1.14, 0.88), -4.0),
            (5, (0.86, 1.18), 8.0),
            (10, (1.06, 0.94), -3.0),
            (14, (1.0, 1.0), 0.0),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, scale=rsc)
            lib.key_bone(arm, "CTRL_mid", f, rot_deg=m_r)
        lib.finalize_action(act, slot)
        action_meta["Swallow"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 14], "sample_step": 1, "events": []}

    # --- Action 4: ProduceSun (for sun_nut, super_sun_nut!) ---
    if "ProduceSun" in cfg["actions"]:
        act_name = f"{plant_id}__ProduceSun"
        act, slot = lib.begin_action(arm, act_name)
        skeys = [
            (1, (1.0, 1.0), 0.0, 1.0),
            (6, (1.12, 0.90), 30.0, 1.14),
            (11, (0.94, 1.10), 85.0, 1.20),
            (17, (1.04, 0.97), 140.0, 1.08),
            (24, (1.0, 1.0), 180.0, 1.0),
        ]
        for f, rsc, hrot, hsc in skeys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, scale=rsc)
            if has_halo:
                lib.key_bone(arm, "CTRL_halo", f, rot_deg=hrot, scale=(hsc, hsc))
        lib.finalize_action(act, slot)
        action_meta["ProduceSun"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 24], "sample_step": 1, "events": [{"frame": 10, "name": "spawn_sun"}]}

    # --- Action 5: SolarPulse (Super Sun-Nut radiant knockback shove!) ---
    if "SolarPulse" in cfg["actions"]:
        act_name = f"{plant_id}__SolarPulse"
        act, slot = lib.begin_action(arm, act_name)
        pkeys = [
            (1, (1.0, 1.0), 0.0, 1.0),
            (4, (0.88, 1.12), 10.0, 0.92),
            (7, (1.16, 0.90), -11.0, 1.22),
            (12, (0.98, 1.03), 3.0, 1.06),
            (16, (1.0, 1.0), 0.0, 1.0),
        ]
        for f, rsc, rot, hsc in pkeys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, scale=rsc)
            lib.key_bone(arm, "CTRL_mid", f, rot_deg=rot)
            if has_halo:
                lib.key_bone(arm, "CTRL_halo", f, rot_deg=rot * 6.0, scale=(hsc, hsc))
        lib.finalize_action(act, slot)
        action_meta["SolarPulse"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 6, "name": "solar_pulse"}]}

    # --- Action 6: Hit (10f heavy armor shudder) ---
    if "Hit" in cfg["actions"]:
        act_name = f"{plant_id}__Hit"
        act, slot = lib.begin_action(arm, act_name)
        hkeys = [
            (1, 0.0, 0.0, (1.0, 1.0)),
            (2, -4.5, 7.0, (0.93, 1.07)),
            (4, 3.8, -5.0, (1.06, 0.95)),
            (7, -2.0, 2.5, (0.98, 1.02)),
            (10, 0.0, 0.0, (1.0, 1.0)),
        ]
        for f, dx, rot, sc in hkeys:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "ROOT", f, loc_px=(dx, 0.0), scale=sc)
            lib.key_bone(arm, "CTRL_mid", f, rot_deg=rot)
            lib.key_bone(arm, "CTRL_top", f, rot_deg=rot * 0.7)
        lib.finalize_action(act, slot)
        action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 10], "sample_step": 1, "events": []}

    # --- Action 7: Explosive / Blast Swell (DeathBlast / BlastPulse / Explode / FuseSwell) ---
    for exp_name in ("DeathBlast", "BlastPulse", "Explode", "FuseSwell"):
        if exp_name in cfg["actions"]:
            act_name = f"{plant_id}__{exp_name}"
            act, slot = lib.begin_action(arm, act_name)
            max_sw = 0.24 if cfg["target_h"] >= 134.0 else 0.30
            for f in range(1, 17, 2):
                t = (f - 1) / 15.0
                sc_v = 1.0 + (t ** 1.3) * max_sw
                vib = math.sin(f * 3.0) * (4.0 * t)
                lib.key_all_rest(arm, ctrl_names, f)
                lib.key_bone(arm, "ROOT", f, loc_px=(vib, 0.0), scale=(sc_v, sc_v * (1.0 - 0.08 * math.sin(f * 2.1))))
                lib.key_bone(arm, "CTRL_mid", f, rot_deg=math.sin(f * 2.6) * (6.0 * t))
                if has_beacon:
                    lib.key_bone(arm, "CTRL_beacon", f, scale=(1.0 + t * 1.4, 1.0 + t * 1.4))
            lib.finalize_action(act, slot)
            action_meta[exp_name] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 14, "name": "explode"}]}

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
# FAMILY B: TWIN SUN-PEA (INDEPENDENT DUAL-STEM + DUAL-HEAD SYNCOPATED RIG!)
# ==============================================================================

def build_twin_sun_pea(force: bool) -> dict:
    plant_id = "twin_sun_pea"
    blend_path = RIGS_DIR / f"{plant_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=PLANT_CANVAS, pivot=PLANT_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{plant_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{plant_id}", parent=root_coll)

    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 18), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_leaves", "head_px": (0, 6), "tail_px": (0, 22), "parent": "ROOT", "group": "Controls", "palette": "THEME03"},
        # Left back stalk -> Sun-Pea Head
        {"name": "CTRL_stem_L", "head_px": (-10, 14), "tail_px": (-24, 72), "parent": "ROOT", "group": "Controls", "palette": "THEME03", "deform": True},
        {"name": "CTRL_head_L", "head_px": (-24, 74), "tail_px": (-24, 114), "parent": "CTRL_stem_L", "group": "Controls", "palette": "THEME04"},
        # Right front stalk -> Solar Sunflower-Cannon Head
        {"name": "CTRL_stem_R", "head_px": (10, 14), "tail_px": (22, 60), "parent": "ROOT", "group": "Controls", "palette": "THEME03", "deform": True},
        {"name": "CTRL_head_R", "head_px": (22, 62), "tail_px": (22, 100), "parent": "CTRL_stem_R", "group": "Controls", "palette": "THEME02"},
        {"name": "SOCKET_muzzle", "head_px": (62, 74), "tail_px": (62, 88), "parent": "CTRL_head_R", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 62), "tail_px": (0, 76), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    arm = lib.create_armature(f"ARM_{plant_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=112.0, y_px=-2.0)

    leaves_obj = lib.create_cutout_plane(
        name="twin_sun_pea_Leaves",
        image_path=HYBRIDS_DIR / "base_leaves_sun_pea.png",
        target_px=106.0,
        fit_height=False,
        center_px=(0.0, 14.0),
        z_layer=0.01,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(leaves_obj, arm, "CTRL_leaves")

    stem_l = lib.create_cutout_plane(
        name="twin_sun_pea_StemL",
        image_path=HYBRIDS_DIR / "stem_sun_pea.png",
        target_px=64.0,
        fit_height=True,
        center_px=(-18.0, 44.0),
        z_layer=0.02,
        collection=mesh_coll,
        rot_deg=14.0,
    )
    lib.bind_rigid_to_bone(stem_l, arm, "CTRL_stem_L")

    stem_r = lib.create_cutout_plane(
        name="twin_sun_pea_StemR",
        image_path=HYBRIDS_DIR / "stem_sun_pea.png",
        target_px=56.0,
        fit_height=True,
        center_px=(16.0, 38.0),
        z_layer=0.025,
        collection=mesh_coll,
        rot_deg=-15.0,
        flip_x=True,
    )
    lib.bind_rigid_to_bone(stem_r, arm, "CTRL_stem_R")

    head_l = lib.create_cutout_plane(
        name="twin_sun_pea_HeadLeft",
        image_path=HYBRIDS_DIR / "head_pea_sunflower.png",
        target_px=88.0,
        fit_height=False,
        center_px=(-22.0, 96.0),
        z_layer=0.035,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(head_l, arm, "CTRL_head_L")

    head_r = lib.create_cutout_plane(
        name="twin_sun_pea_HeadRight",
        image_path=WAVE2_DIR / "head_solar_sunflower_cannon.png",
        target_px=88.0,
        fit_height=False,
        center_px=(24.0, 80.0),
        z_layer=0.045,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(head_r, arm, "CTRL_head_R")

    ctrl_names = ["ROOT", "CTRL_leaves", "CTRL_stem_L", "CTRL_head_L", "CTRL_stem_R", "CTRL_head_R"]
    action_meta: dict[str, dict] = {}

    # --- Idle (48f joyful out-of-phase twin counterpoint sway!) ---
    act_name = f"{plant_id}__Idle"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 50, 4):
        p = ((f - 1) / 48.0) * math.tau
        s1, b1 = math.sin(p), math.sin(p * 2.0)
        s2, b2 = math.sin(p + 1.4), math.sin((p + 1.4) * 2.0)
        lib.key_bone(arm, "ROOT", f, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_leaves", f, scale=(1.0 + b1 * 0.024, 1.0 - b1 * 0.018))
        lib.key_bone(arm, "CTRL_stem_L", f, rot_deg=s1 * 6.0)
        lib.key_bone(arm, "CTRL_head_L", f, loc_px=(0.0, b1 * 2.2), rot_deg=math.sin(p - 0.5) * 6.0, scale=(1.0 + b1 * 0.03, 1.0 - b1 * 0.03))
        lib.key_bone(arm, "CTRL_stem_R", f, rot_deg=s2 * 6.0)
        lib.key_bone(arm, "CTRL_head_R", f, loc_px=(0.0, b2 * 2.2), rot_deg=math.sin(p + 0.9) * 6.0, scale=(1.0 + b2 * 0.03, 1.0 - b2 * 0.03))
    lib.finalize_action(act, slot)
    action_meta["Idle"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 48], "sample_step": 2, "events": []}

    # --- PlantPop (12f twin pop!) ---
    act_name = f"{plant_id}__PlantPop"
    act, slot = lib.begin_action(arm, act_name)
    for f, sc in [(1, (1.32, 0.64)), (4, (0.88, 1.16)), (7, (1.05, 0.95)), (12, (1.0, 1.0))]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, scale=sc)
    lib.finalize_action(act, slot)
    action_meta["PlantPop"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 12], "sample_step": 1, "events": []}

    # --- Shoot (20f alternating 1-2 twin Sun-Pea volley!) ---
    act_name = f"{plant_id}__Shoot"
    act, slot = lib.begin_action(arm, act_name)
    lib.key_all_rest(arm, ctrl_names, 1)
    # Shot 1: Left Sun-Pea puffs (f4) & spits (f6)
    lib.key_bone(arm, "CTRL_stem_L", 4, rot_deg=11.0)
    lib.key_bone(arm, "CTRL_head_L", 4, loc_px=(-3.0, 2.0), rot_deg=7.0, scale=(0.84, 1.18))
    lib.key_bone(arm, "CTRL_stem_L", 6, rot_deg=-11.0)
    lib.key_bone(arm, "CTRL_head_L", 6, loc_px=(4.0, -1.0), rot_deg=-7.0, scale=(1.20, 0.84))
    lib.key_bone(arm, "CTRL_stem_L", 11, rot_deg=0.0)
    lib.key_bone(arm, "CTRL_head_L", 11, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))
    # Shot 2: Right Solar Cannon puffs (f8) & spits (f10)
    lib.key_bone(arm, "CTRL_stem_R", 8, rot_deg=11.0)
    lib.key_bone(arm, "CTRL_head_R", 8, loc_px=(-3.0, 2.0), rot_deg=7.0, scale=(0.84, 1.18))
    lib.key_bone(arm, "CTRL_stem_R", 10, rot_deg=-11.0)
    lib.key_bone(arm, "CTRL_head_R", 10, loc_px=(4.0, -1.0), rot_deg=-7.0, scale=(1.20, 0.84))
    lib.key_bone(arm, "CTRL_stem_R", 15, rot_deg=0.0)
    lib.key_bone(arm, "CTRL_head_R", 15, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))
    lib.key_all_rest(arm, ctrl_names, 20)
    lib.finalize_action(act, slot)
    action_meta["Shoot"] = {
        "action_name": act_name,
        "fps": 24,
        "loop": False,
        "source_range": [1, 20],
        "sample_step": 1,
        "events": [{"frame": 5, "name": "fire"}, {"frame": 9, "name": "fire"}],
    }

    # --- ProduceSun (24f synchronized twin sun puff!) ---
    act_name = f"{plant_id}__ProduceSun"
    act, slot = lib.begin_action(arm, act_name)
    for f, rsc, hsc, rot in [
        (1, (1.0, 1.0), (1.0, 1.0), 0.0),
        (6, (1.14, 0.88), (1.12, 0.90), 8.0),
        (11, (0.92, 1.12), (1.14, 1.14), -6.0),
        (17, (1.04, 0.96), (1.04, 1.04), 3.0),
        (24, (1.0, 1.0), (1.0, 1.0), 0.0),
    ]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, scale=rsc)
        lib.key_bone(arm, "CTRL_head_L", f, rot_deg=rot, scale=hsc)
        lib.key_bone(arm, "CTRL_head_R", f, rot_deg=-rot, scale=hsc)
    lib.finalize_action(act, slot)
    action_meta["ProduceSun"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 24], "sample_step": 1, "events": [{"frame": 10, "name": "spawn_sun"}]}

    # --- Hit (8f flinch) ---
    act_name = f"{plant_id}__Hit"
    act, slot = lib.begin_action(arm, act_name)
    for f, rot in [(1, 0.0), (2, 10.0), (5, -6.0), (8, 0.0)]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_stem_L", f, rot_deg=rot)
        lib.key_bone(arm, "CTRL_stem_R", f, rot_deg=rot * 0.9)
    lib.finalize_action(act, slot)
    action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 8], "sample_step": 1, "events": []}

    lib.set_active_action(arm, f"{plant_id}__Idle", 1, 48)
    lib.pack_and_save(blend_path, arm)

    manifest = {
        "schema_version": 1,
        "character_id": plant_id,
        "display_name": "Twin Sun-Pea",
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
# FAMILY C: 4 NEW ARTICULATED 50/50 HYBRID ZOMBIES
# (cherry_shooter_zombie, wall_nut_zombie, bucket_nut_zombie, sun_nut_zombie)
# ==============================================================================

HYBRID_ZOMBIE_CONFIGS: dict[str, dict] = {
    "cherry_shooter_zombie": {
        "display_name": "Cherry-Pea Zombie",
        "torso_path": WAVE2_DIR / "torso_cherry_zombie.png",
        "head_path": WAVE2_DIR / "head_cherry_shooter_zombie.png",
        "head_h": 78.0,
        "head_center": (-12.0, 134.0),
        "muzzle_px": (-44.0, 118.0),
        "actions": ["Walk", "Eat", "Shoot", "Hit", "Death"],
    },
    "wall_nut_zombie": {
        "display_name": "Wall-nut Zombie",
        "torso_path": WAVE2_DIR / "torso_nut_zombie.png",
        "head_path": WAVE2_DIR / "head_wall_nut_zombie.png",
        "head_h": 68.0,
        "head_center": (-8.0, 128.0),
        "muzzle_px": (-36.0, 120.0),
        "actions": ["Walk", "Eat", "Hit", "Death"],
    },
    "bucket_nut_zombie": {
        "display_name": "Bucket-Nut Zombie",
        "torso_path": WAVE2_DIR / "torso_nut_zombie.png",
        "head_path": WAVE2_DIR / "head_bucket_nut_zombie.png",
        "head_h": 84.0,
        "head_center": (-8.0, 138.0),
        "muzzle_px": (-36.0, 124.0),
        "actions": ["Walk", "Eat", "Hit", "Death"],
    },
    "sun_nut_zombie": {
        "display_name": "Sun-Nut Zombie",
        "torso_path": WAVE2_DIR / "torso_sun_zombie.png",
        "head_path": WAVE2_DIR / "head_sun_nut_zombie.png",
        "head_h": 82.0,
        "head_center": (-8.0, 134.0),
        "muzzle_px": (-36.0, 126.0),
        "sun_halo": True,
        "actions": ["Walk", "Eat", "Hit", "Death"],
    },
}


def build_hybrid_zombie(zombie_id: str, cfg: dict, force: bool) -> dict:
    blend_path = RIGS_DIR / f"{zombie_id}.blend"
    if blend_path.exists() and (MANIFESTS_DIR / f"{blend_path.stem}.json").exists() and not force:
        print(f"[SKIP] {blend_path} already exists")
        return {}

    lib.reset_scene(canvas=ZOMBIE_CANVAS, pivot=ZOMBIE_PIVOT)
    root_coll = lib.ensure_collection(f"RIG_{zombie_id}")
    mesh_coll = lib.ensure_collection(f"MESH_{zombie_id}", parent=root_coll)

    bones = [
        {"name": "ROOT", "head_px": (0, 0), "tail_px": (0, 18), "parent": None, "group": "Controls", "palette": "THEME09"},
        {"name": "CTRL_pelvis", "head_px": (0, 52), "tail_px": (0, 68), "parent": "ROOT", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_leg_back", "head_px": (10, 52), "tail_px": (10, 74), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_leg_front", "head_px": (-5, 52), "tail_px": (-5, 74), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_torso", "head_px": (0, 48), "tail_px": (0, 96), "parent": "CTRL_pelvis", "group": "Controls", "palette": "THEME04"},
        {"name": "CTRL_arm_back", "head_px": (-12, 88), "tail_px": (-12, 108), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_arm_front", "head_px": (12, 86), "tail_px": (12, 106), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME03"},
        {"name": "CTRL_head", "head_px": (-4, 102), "tail_px": (-4, 140), "parent": "CTRL_torso", "group": "Controls", "palette": "THEME04"},
        {"name": "SOCKET_muzzle", "head_px": cfg["muzzle_px"], "tail_px": (cfg["muzzle_px"][0], cfg["muzzle_px"][1] + 14), "parent": "CTRL_head", "group": "Sockets", "palette": "THEME06"},
        {"name": "SOCKET_vfx", "head_px": (0, 82), "tail_px": (0, 96), "parent": "ROOT", "group": "Sockets", "palette": "THEME06"},
    ]
    arm = lib.create_armature(f"ARM_{zombie_id}", bones, root_coll)
    _add_soft_shadow(mesh_coll, width_px=98.0, y_px=-2.0)

    leg_back = lib.create_cutout_plane(
        name=f"{zombie_id}_BackLeg",
        image_path=PARTS_ZOMBIES / "leg.png",
        target_px=56.0,
        fit_height=True,
        center_px=(6.0, 26.0),
        z_layer=0.01,
        collection=mesh_coll,
        tint=(0.84, 0.84, 0.88, 1.0),
    )
    lib.bind_rigid_to_bone(leg_back, arm, "CTRL_leg_back")

    arm_back = lib.create_cutout_plane(
        name=f"{zombie_id}_BackArm",
        image_path=PARTS_ZOMBIES / "back_arm.png",
        target_px=56.0,
        fit_height=False,
        center_px=(-34.0, 80.0),
        z_layer=0.02,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(arm_back, arm, "CTRL_arm_back")

    leg_front = lib.create_cutout_plane(
        name=f"{zombie_id}_FrontLeg",
        image_path=PARTS_ZOMBIES / "leg.png",
        target_px=58.0,
        fit_height=True,
        center_px=(-9.0, 26.0),
        z_layer=0.03,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(leg_front, arm, "CTRL_leg_front")

    torso_obj = lib.create_cutout_plane(
        name=f"{zombie_id}_Torso",
        image_path=cfg["torso_path"],
        target_px=72.0,
        fit_height=True,
        center_px=(2.0, 74.0),
        z_layer=0.04,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(torso_obj, arm, "CTRL_torso")

    if cfg.get("sun_halo"):
        halo_obj = lib.create_cutout_plane(
            name=f"{zombie_id}_CorruptedHalo",
            image_path=PARTS_PLANTS / "sun_petal_ring.png",
            target_px=96.0,
            fit_height=False,
            center_px=cfg["head_center"],
            z_layer=0.05,
            collection=mesh_coll,
            tint=(1.0, 0.85, 0.35, 1.0),
            opacity=0.36,
        )
        lib.bind_rigid_to_bone(halo_obj, arm, "CTRL_head")

    head_obj = lib.create_cutout_plane(
        name=f"{zombie_id}_Head",
        image_path=cfg["head_path"],
        target_px=cfg["head_h"],
        fit_height=True,
        center_px=cfg["head_center"],
        z_layer=0.06,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(head_obj, arm, "CTRL_head")

    arm_front = lib.create_cutout_plane(
        name=f"{zombie_id}_FrontArm",
        image_path=PARTS_ZOMBIES / "front_arm.png",
        target_px=60.0,
        fit_height=False,
        center_px=(-12.0, 78.0),
        z_layer=0.08,
        collection=mesh_coll,
    )
    lib.bind_rigid_to_bone(arm_front, arm, "CTRL_arm_front")

    ctrl_names = ["ROOT", "CTRL_pelvis", "CTRL_leg_back", "CTRL_leg_front", "CTRL_torso", "CTRL_arm_back", "CTRL_arm_front", "CTRL_head"]
    action_meta: dict[str, dict] = {}

    # --- Walk (32f authentic asymmetric shambling limp) ---
    act_name = f"{zombie_id}__Walk"
    act, slot = lib.begin_action(arm, act_name)
    for f in range(1, 34, 4):
        phase = ((f - 1) / 32.0) * math.tau
        stride = math.sin(phase) + 0.24 * math.sin(phase * 2.0 + 0.5)
        limp_drop = abs(math.sin(phase)) * 4.2 + max(0.0, math.sin(phase + 0.8)) * 2.2
        torso_lean = 6.0 + math.sin(phase - 0.5) * 4.5
        head_bob = math.sin(phase - 1.0) * 5.8
        lib.key_bone(arm, "ROOT", f, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(0.0, -limp_drop), rot_deg=math.sin(phase) * 2.5)
        lib.key_bone(arm, "CTRL_leg_front", f, rot_deg=stride * 22.0)
        lib.key_bone(arm, "CTRL_leg_back", f, rot_deg=-stride * 20.0)
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=torso_lean)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=-8.0 - stride * 12.0)
        lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=-4.0 + stride * 10.0)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=-torso_lean * 0.45 + head_bob)
    lib.finalize_action(act, slot)
    action_meta["Walk"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 32], "sample_step": 2, "events": []}

    # --- Eat (20f vicious 2-beat lunge chomp) ---
    act_name = f"{zombie_id}__Eat"
    act, slot = lib.begin_action(arm, act_name)
    for f, px, trot, af, ab, hrot in [
        (1, 0.0, 8.0, -18.0, -10.0, -4.0),
        (5, -5.0, 18.0, 16.0, 12.0, 8.0),
        (10, 0.0, 9.0, -15.0, -8.0, -3.0),
        (15, -5.5, 19.0, 18.0, 14.0, 9.0),
        (21, 0.0, 8.0, -18.0, -10.0, -4.0),
    ]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(px, -2.5))
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=af)
        lib.key_bone(arm, "CTRL_arm_back", f, rot_deg=ab)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
    lib.finalize_action(act, slot)
    action_meta["Eat"] = {"action_name": act_name, "fps": 24, "loop": True, "source_range": [1, 20], "sample_step": 1, "events": [{"frame": 4, "name": "bite"}, {"frame": 14, "name": "bite"}]}

    # --- Shoot (for Cherry-Pea Zombie!) ---
    if "Shoot" in cfg["actions"]:
        act_name = f"{zombie_id}__Shoot"
        act, slot = lib.begin_action(arm, act_name)
        for f, trot, hdx, hrot, hsc in [
            (1, 5.0, 0.0, 0.0, (1.0, 1.0)),
            (5, -9.0, 3.0, -8.0, (0.84, 1.20)),
            (7, 10.0, -2.0, 9.0, (1.22, 0.82)),
            (11, 2.0, 1.0, -2.5, (0.95, 1.05)),
            (16, 5.0, 0.0, 0.0, (1.0, 1.0)),
        ]:
            lib.key_all_rest(arm, ctrl_names, f)
            lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
            lib.key_bone(arm, "CTRL_head", f, loc_px=(hdx, 0.0), rot_deg=hrot, scale=hsc)
        lib.finalize_action(act, slot)
        action_meta["Shoot"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 16], "sample_step": 1, "events": [{"frame": 6, "name": "fire"}]}

    # --- Hit (8f sharp knockback recoil) ---
    act_name = f"{zombie_id}__Hit"
    act, slot = lib.begin_action(arm, act_name)
    for f, dx, trot, hrot in [(1, 0.0, 0.0, 0.0), (2, 7.0, -11.0, -14.0), (5, -2.5, 4.0, 6.0), (8, 0.0, 0.0, 0.0)]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "CTRL_pelvis", f, loc_px=(dx, 0.0))
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_head", f, rot_deg=hrot)
    lib.finalize_action(act, slot)
    action_meta["Hit"] = {"action_name": act_name, "fps": 24, "loop": False, "source_range": [1, 8], "sample_step": 1, "events": []}

    # --- Death (24f dramatic topple inside safe 256x256 canvas) ---
    act_name = f"{zombie_id}__Death"
    act, slot = lib.begin_action(arm, act_name)
    for f, ploc, rrot, trot, afrot, lrot, hrot, hloc in [
        (1, (0.0, 0.0), 0.0, 6.0, 0.0, 0.0, 0.0, (0.0, 0.0)),
        (6, (-4.0, 6.0), -14.0, -10.0, -22.0, 26.0, -20.0, (4.0, 6.0)),
        (13, (-14.0, 18.0), -44.0, -18.0, -48.0, 34.0, -36.0, (6.0, 0.0)),
        (19, (-24.0, 30.0), -70.0, -20.0, -60.0, 28.0, -48.0, (8.0, -2.0)),
        (24, (-28.0, 34.0), -76.0, -20.0, -64.0, 26.0, -52.0, (8.0, -4.0)),
    ]:
        lib.key_all_rest(arm, ctrl_names, f)
        lib.key_bone(arm, "ROOT", f, loc_px=ploc, rot_deg=rrot)
        lib.key_bone(arm, "CTRL_torso", f, rot_deg=trot)
        lib.key_bone(arm, "CTRL_arm_front", f, rot_deg=afrot)
        lib.key_bone(arm, "CTRL_leg_front", f, rot_deg=lrot)
        lib.key_bone(arm, "CTRL_head", f, loc_px=hloc, rot_deg=hrot)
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

    for pid, cfg in WEIGHTED_PLANT_CONFIGS.items():
        if _want(pid):
            build_weighted_plant(pid, cfg, force=args.force)
    if _want("twin_sun_pea"):
        build_twin_sun_pea(force=args.force)
    for zid, cfg in HYBRID_ZOMBIE_CONFIGS.items():
        if _want(zid):
            build_hybrid_zombie(zid, cfg, force=args.force)
    print("Wave 2 fusion rig generation complete (13 rigs).")


if __name__ == "__main__":
    main()
