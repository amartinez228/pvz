"""Build Blender 5.3.1 review showcases:
  1. blender_assets/wave2_fusions_showcase.blend   (13 brand-new Wave 2 plant & zombie fusions, large close-up!)
  2. blender_assets/master_review_showcase.blend   (Full 24-character cast: 17 plants + 7 zombies on Modern Day lawn!)

Both open directly in Camera Material Preview — just press Spacebar to play the 240-frame loop!

Usage:
  blender --background --factory-startup --python tools/blender/build_showcase.py -- --render-stills
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import bpy

THIS_DIR = Path(__file__).resolve().parent
if str(THIS_DIR) not in sys.path:
    sys.path.insert(0, str(THIS_DIR))

import blender_rig_lib as lib  # noqa: E402

REPO_ROOT = THIS_DIR.parents[1]
ASSETS_DIR = REPO_ROOT / "blender_assets"
RIGS_DIR = ASSETS_DIR / "rigs"
MANIFESTS_DIR = ASSETS_DIR / "manifests"
PREVIEWS_DIR = ASSETS_DIR / "previews" / "showcase_frames"
LAWN_BG_PATH = REPO_ROOT / "pvz_fusion_godot" / "assets" / "art" / "lawn" / "modern_day_lawn.png"


# 1) Focused Wave 2 Showcase (13 brand-new 50/50 fusions, large & easy to review!)
# Canvas: 1920x1080 (19.2 x 10.8 BU)
WAVE2_LAYOUT: list[dict] = [
    # Top Row (7 Plant Fusions across X = -7.8..+7.8, Y = +1.35)
    {"id": "pea_nut", "pos": (-7.8, 1.35), "seq": [("Idle", 1, 72), ("Shoot", 73, 120), ("Hit", 121, 150), ("PlantPop", 151, 174), ("Idle", 175, 240)]},
    {"id": "cherry_nut", "pos": (-5.2, 1.35), "seq": [("Idle", 1, 84), ("Hit", 85, 134), ("DeathBlast", 135, 182), ("Idle", 183, 240)]},
    {"id": "sun_nut", "pos": (-2.6, 1.35), "seq": [("Idle", 1, 72), ("ProduceSun", 73, 144), ("Hit", 145, 174), ("Idle", 175, 240)]},
    {"id": "super_sun_nut", "pos": (0.0, 1.35), "seq": [("Idle", 1, 60), ("ProduceSun", 61, 108), ("SolarPulse", 109, 156), ("Hit", 157, 186), ("Idle", 187, 240)]},
    {"id": "potato_nut", "pos": (2.6, 1.35), "seq": [("Idle", 1, 84), ("Hit", 85, 124), ("BlastPulse", 125, 172), ("Idle", 173, 240)]},
    {"id": "pea_mine", "pos": (5.2, 1.35), "seq": [("Idle", 1, 60), ("Shoot", 61, 124), ("Explode", 125, 172), ("Idle", 173, 240)]},
    {"id": "cherry_pea_nut", "pos": (7.8, 1.35), "seq": [("Idle", 1, 60), ("Shoot", 61, 124), ("DeathBlast", 125, 172), ("Idle", 173, 240)]},
    # Bottom Row (2 Ultimate Plants on left + 4 Hybrid Zombies facing left on right, Y = -3.35)
    {"id": "twin_sun_pea", "pos": (-7.4, -3.35), "seq": [("Idle", 1, 60), ("Shoot", 61, 120), ("ProduceSun", 121, 168), ("Hit", 169, 192), ("Idle", 193, 240)]},
    {"id": "obsidian_wall_nut", "pos": (-4.4, -3.35), "seq": [("Idle", 1, 96), ("Hit", 97, 156), ("PlantPop", 157, 180), ("Idle", 181, 240)]},
    {"id": "cherry_shooter_zombie", "pos": (-0.6, -3.55), "seq": [("Walk", 1, 64), ("Shoot", 65, 128), ("Eat", 129, 168), ("Death", 169, 212), ("Walk", 213, 240)]},
    {"id": "wall_nut_zombie", "pos": (2.2, -3.55), "seq": [("Walk", 1, 72), ("Eat", 73, 132), ("Hit", 133, 164), ("Death", 165, 208), ("Walk", 209, 240)]},
    {"id": "bucket_nut_zombie", "pos": (5.0, -3.55), "seq": [("Walk", 1, 72), ("Eat", 73, 132), ("Hit", 133, 164), ("Death", 165, 208), ("Walk", 209, 240)]},
    {"id": "sun_nut_zombie", "pos": (7.8, -3.55), "seq": [("Walk", 1, 72), ("Eat", 73, 132), ("Hit", 133, 164), ("Death", 165, 208), ("Walk", 209, 240)]},
]


# 2) Complete 24-Character Master Showcase (8 + 9 + 7 = 24 rigged Blender characters!)
MASTER_LAYOUT: list[dict] = [
    # Row 1 (Top, Y = +2.35): 5 Base Plants + 3 Wave-1 Fusions (8)
    {"id": "peashooter", "pos": (-8.2, 2.35), "seq": [("Idle", 1, 72), ("Shoot", 73, 136), ("Hit", 137, 160), ("Idle", 161, 240)]},
    {"id": "sunflower", "pos": (-5.9, 2.35), "seq": [("Idle", 1, 72), ("ProduceSun", 73, 144), ("Hit", 145, 168), ("Idle", 169, 240)]},
    {"id": "wall_nut", "pos": (-3.6, 2.35), "seq": [("Idle", 1, 96), ("Hit", 97, 156), ("Idle", 157, 240)]},
    {"id": "potato_mine", "pos": (-1.2, 2.35), "seq": [("Buried", 1, 48), ("PopUp", 49, 64), ("ArmedIdle", 65, 148), ("Explode", 149, 176), ("ArmedIdle", 177, 240)]},
    {"id": "cherry_bomb", "pos": (1.2, 2.35), "seq": [("Idle", 1, 96), ("FuseSwell", 97, 168), ("Idle", 169, 240)]},
    {"id": "pea_sunflower", "pos": (3.6, 2.35), "seq": [("Idle", 1, 72), ("Shoot", 73, 120), ("ProduceSun", 121, 168), ("Idle", 169, 240)]},
    {"id": "cherry_shooter", "pos": (5.9, 2.35), "seq": [("Idle", 1, 72), ("Shoot", 73, 136), ("Hit", 137, 160), ("Idle", 161, 240)]},
    {"id": "cherry_gatling", "pos": (8.2, 2.35), "seq": [("Idle", 1, 72), ("BurstShoot", 73, 168), ("Hit", 169, 192), ("Idle", 193, 240)]},
    # Row 2 (Mid, Y = -0.85): All 9 Wave-2 Plant Fusions (9)
    {"id": "pea_nut", "pos": (-8.4, -0.85), "seq": [("Idle", 1, 72), ("Shoot", 73, 136), ("Hit", 137, 166), ("Idle", 167, 240)]},
    {"id": "cherry_nut", "pos": (-6.3, -0.85), "seq": [("Idle", 1, 84), ("Hit", 85, 134), ("DeathBlast", 135, 182), ("Idle", 183, 240)]},
    {"id": "sun_nut", "pos": (-4.2, -0.85), "seq": [("Idle", 1, 72), ("ProduceSun", 73, 144), ("Hit", 145, 174), ("Idle", 175, 240)]},
    {"id": "super_sun_nut", "pos": (-2.1, -0.85), "seq": [("Idle", 1, 60), ("ProduceSun", 61, 108), ("SolarPulse", 109, 156), ("Idle", 157, 240)]},
    {"id": "potato_nut", "pos": (0.0, -0.85), "seq": [("Idle", 1, 84), ("Hit", 85, 124), ("BlastPulse", 125, 172), ("Idle", 173, 240)]},
    {"id": "pea_mine", "pos": (2.1, -0.85), "seq": [("Idle", 1, 60), ("Shoot", 61, 124), ("Explode", 125, 172), ("Idle", 173, 240)]},
    {"id": "twin_sun_pea", "pos": (4.2, -0.85), "seq": [("Idle", 1, 60), ("Shoot", 61, 120), ("ProduceSun", 121, 168), ("Idle", 169, 240)]},
    {"id": "cherry_pea_nut", "pos": (6.3, -0.85), "seq": [("Idle", 1, 60), ("Shoot", 61, 124), ("DeathBlast", 125, 172), ("Idle", 173, 240)]},
    {"id": "obsidian_wall_nut", "pos": (8.4, -0.85), "seq": [("Idle", 1, 96), ("Hit", 97, 156), ("PlantPop", 157, 180), ("Idle", 181, 240)]},
    # Row 3 (Bottom, Y = -4.55): All 7 Zombies facing left (3 core + 4 new hybrids!)
    {"id": "normal_zombie", "pos": (-7.8, -4.55), "seq": [("Walk", 1, 72), ("Eat", 73, 132), ("Hit", 133, 148), ("Death", 149, 196), ("Walk", 197, 240)]},
    {"id": "bucket_zombie", "pos": (-5.2, -4.55), "seq": [("Walk", 1, 72), ("Eat", 73, 120), ("BucketBreak", 121, 168), ("Death", 169, 208), ("Walk", 209, 240)]},
    {"id": "peashooter_zombie", "pos": (-2.6, -4.55), "seq": [("Walk", 1, 72), ("Shoot", 73, 120), ("Eat", 121, 160), ("Death", 161, 204), ("Walk", 205, 240)]},
    {"id": "cherry_shooter_zombie", "pos": (0.0, -4.55), "seq": [("Walk", 1, 64), ("Shoot", 65, 128), ("Eat", 129, 168), ("Death", 169, 212), ("Walk", 213, 240)]},
    {"id": "wall_nut_zombie", "pos": (2.6, -4.55), "seq": [("Walk", 1, 72), ("Eat", 73, 132), ("Hit", 133, 164), ("Death", 165, 208), ("Walk", 209, 240)]},
    {"id": "bucket_nut_zombie", "pos": (5.2, -4.55), "seq": [("Walk", 1, 72), ("Eat", 73, 132), ("Hit", 133, 164), ("Death", 165, 208), ("Walk", 209, 240)]},
    {"id": "sun_nut_zombie", "pos": (7.8, -4.55), "seq": [("Walk", 1, 72), ("Eat", 73, 132), ("Hit", 133, 164), ("Death", 165, 208), ("Walk", 209, 240)]},
]


def _make_label(text: str, pos_xy: tuple[float, float], coll: bpy.types.Collection, scale: float = 0.24) -> bpy.types.Object:
    font_curve = bpy.data.curves.new(name=f"LBL_{text}", type="FONT")
    font_curve.body = text
    font_curve.align_x = "CENTER"
    font_curve.align_y = "TOP"
    font_curve.size = scale
    mat = bpy.data.materials.get("MAT_ShowcaseLabel")
    if mat is None:
        mat = bpy.data.materials.new("MAT_ShowcaseLabel")
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        emit = nt.nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = (1.0, 0.98, 0.84, 1.0)
        emit.inputs["Strength"].default_value = 1.0
        nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    font_curve.materials.append(mat)
    obj = bpy.data.objects.new(f"Label_{text}", font_curve)
    obj.location = (pos_xy[0], pos_xy[1], 0.75)
    coll.objects.link(obj)

    sh_curve = font_curve.copy()
    sh_mat = bpy.data.materials.get("MAT_ShowcaseLabelShadow")
    if sh_mat is None:
        sh_mat = bpy.data.materials.new("MAT_ShowcaseLabelShadow")
        nt = sh_mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        emit = nt.nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = (0.05, 0.11, 0.04, 1.0)
        emit.inputs["Strength"].default_value = 1.0
        nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    sh_curve.materials.clear()
    sh_curve.materials.append(sh_mat)
    sh_obj = bpy.data.objects.new(f"LabelShadow_{text}", sh_curve)
    sh_obj.location = (pos_xy[0] + 0.028, pos_xy[1] - 0.028, 0.70)
    coll.objects.link(sh_obj)
    return obj


def _attach_nla_sequence(arm_obj: bpy.types.Object, char_id: str, seq: list[tuple[str, int, int]]) -> None:
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = None
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = f"{char_id}_Showcase"

    for short_name, f_start, f_end in seq:
        full_name = f"{char_id}__{short_name}"
        act = bpy.data.actions.get(full_name)
        if act is None:
            continue
        strip = track.strips.new(name=short_name, start=f_start, action=act)
        if hasattr(strip, "action_slot") and act.slots:
            strip.action_slot = act.slots[0]
        src_len = max(1.0, strip.action_frame_end - strip.action_frame_start)
        desired_len = float(max(1, f_end - f_start + 1))
        if short_name in ("Idle", "Walk", "Eat", "ArmedIdle", "Buried", "Shoot", "ProduceSun", "BurstShoot", "SolarPulse", "Hit"):
            strip.repeat = max(1.0, desired_len / src_len)
        else:
            strip.frame_end = f_end
        strip.extrapolation = "HOLD"


def _build_one_showcase(
    blend_name: str,
    title: str,
    section_headers: list[tuple[str, tuple[float, float]]],
    layout: list[dict],
    char_scale: float,
    label_scale: float,
    still_prefix: str,
    render_stills: bool,
) -> None:
    scene, cam = lib.reset_scene(fps=24, canvas=(1920, 1080), pivot=(960, 540))
    scene.render.film_transparent = False
    cam.data.ortho_scale = 19.2
    cam.location = (0.0, 0.0, 12.0)

    env_coll = lib.ensure_collection("ENV_Lawn")
    cast_coll = lib.ensure_collection("CAST_Showcase")
    lbl_coll = lib.ensure_collection("UI_Labels")

    if LAWN_BG_PATH.exists():
        lib.create_cutout_plane(
            name="SunnyLawnBackdrop",
            image_path=LAWN_BG_PATH,
            target_px=1120.0,
            fit_height=True,
            center_px=(0.0, 0.0),
            z_layer=-1.0,
            collection=env_coll,
            tint=(0.94, 0.96, 0.94, 1.0),
        )

    _make_label(title, (0.0, 5.18), lbl_coll, scale=0.35)
    for h_txt, h_pos in section_headers:
        _make_label(h_txt, h_pos, lbl_coll, scale=0.25)

    for idx, entry in enumerate(layout):
        cid = entry["id"]
        rig_blend = RIGS_DIR / f"{cid}.blend"
        manifest_path = MANIFESTS_DIR / f"{cid}.json"
        if not rig_blend.exists():
            print(f"[WARN] Missing rig blend: {rig_blend}")
            continue
        manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {}
        display_name = manifest.get("display_name", cid)
        coll_name = manifest.get("collection_name", f"RIG_{cid}")

        with bpy.data.libraries.load(str(rig_blend.resolve()), link=False) as (data_from, data_to):
            data_to.collections = [c for c in data_from.collections if c == coll_name]
            data_to.actions = [a for a in data_from.actions if a.startswith(f"{cid}__")]

        appended_coll = bpy.data.collections.get(coll_name)
        if appended_coll is None:
            continue
        cast_coll.children.link(appended_coll)

        arm_obj = None
        top_objs: list[bpy.types.Object] = []
        for obj in appended_coll.all_objects:
            if obj.type == "ARMATURE":
                arm_obj = obj
            if obj.parent is None:
                top_objs.append(obj)

        placer = bpy.data.objects.new(f"PLACE_{cid}", None)
        placer.empty_display_type = "PLAIN_AXES"
        placer.empty_display_size = 0.2
        placer.location = (entry["pos"][0], entry["pos"][1], idx * 0.015)
        placer.scale = (char_scale, char_scale, 1.0)
        cast_coll.objects.link(placer)

        for obj in top_objs:
            obj.parent = placer

        if arm_obj is not None:
            arm_obj.hide_viewport = True
            arm_obj.hide_render = True
            _attach_nla_sequence(arm_obj, cid, entry["seq"])

        _make_label(display_name, (entry["pos"][0], entry["pos"][1] - 0.24), lbl_coll, scale=label_scale)

    scene.frame_start = 1
    scene.frame_end = 240
    scene.frame_set(1)

    showcase_path = ASSETS_DIR / blend_name
    lib.pack_and_save(showcase_path, arm_obj=None)
    print(f"[BUILT] {showcase_path}")

    if render_stills:
        PREVIEWS_DIR.mkdir(parents=True, exist_ok=True)
        for frame_num, tag in ((1, "idle_walk"), (80, "action_burst"), (156, "reactions")):
            scene.frame_set(frame_num)
            out_png = PREVIEWS_DIR / f"{still_prefix}_f{frame_num:03d}_{tag}.png"
            scene.render.filepath = str(out_png.resolve())
            bpy.ops.render.render(write_still=True)
            print(f"[RENDERED] {out_png.name}")


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--render-stills", action="store_true")
    return p.parse_args(argv)


def main() -> None:
    args = parse_args()
    _build_one_showcase(
        blend_name="wave2_fusions_showcase.blend",
        title="PVZ FUSION — WAVE 2 EXPANSION: 13 NEW 50/50 PLANT & ZOMBIE FUSIONS (PRESS SPACEBAR)",
        section_headers=[
            ("NEW NUT, SOLAR & MINE PLANT FUSIONS (7)", (0.0, 3.88)),
            ("ULTIMATE FUSIONS (2)", (-5.9, -0.58)),
            ("NEW 50/50 HYBRID ZOMBIES (4)", (3.6, -0.58)),
        ],
        layout=WAVE2_LAYOUT,
        char_scale=1.32,
        label_scale=0.25,
        still_prefix="wave2",
        render_stills=args.render_stills,
    )
    _build_one_showcase(
        blend_name="master_review_showcase.blend",
        title="PVZ FUSION — FULL 24-CHARACTER BLENDER 5.3 ROSTER (17 PLANTS + 7 ZOMBIES • SPACEBAR TO PLAY)",
        section_headers=[
            ("BASE PLANTS (5) & CLASSIC FUSIONS (3)", (0.0, 4.48)),
            ("WAVE 2 EXPANSION PLANT FUSIONS (9)", (0.0, 1.32)),
            ("CORE ZOMBIES (2) & 50/50 HYBRID ZOMBIES (5)", (0.0, -1.78)),
        ],
        layout=MASTER_LAYOUT,
        char_scale=1.08,
        label_scale=0.20,
        still_prefix="showcase",
        render_stills=args.render_stills,
    )


if __name__ == "__main__":
    main()
