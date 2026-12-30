"""Headless Blender 5.3.1 frame & socket exporter for all pilot rigs.

Iterates over blender_assets/manifests/*.json, opens each rig .blend cleanly,
renders every action's transparent RGBA frames into blender_assets/cache/frames/<id>/<action>/,
and records per-frame evaluated SOCKET_muzzle & SOCKET_vfx pixel coordinates into
blender_assets/cache/frames/<id>/raw_export.json for pack_and_preview.py.

Usage:
  blender --background --factory-startup --python tools/blender/export_spritesheets.py
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import bpy
from mathutils import Vector

THIS_DIR = Path(__file__).resolve().parent
if str(THIS_DIR) not in sys.path:
    sys.path.insert(0, str(THIS_DIR))

import blender_rig_lib as lib  # noqa: E402

REPO_ROOT = THIS_DIR.parents[1]
ASSETS_DIR = REPO_ROOT / "blender_assets"
MANIFESTS_DIR = ASSETS_DIR / "manifests"
CACHE_FRAMES_DIR = ASSETS_DIR / "cache" / "frames"


def _world_to_pixel(world_pos: Vector, pivot: list[int], ppu: float) -> list[int]:
    px = int(round(pivot[0] + world_pos.x * ppu))
    py = int(round(pivot[1] - world_pos.y * ppu))
    return [px, py]


def export_character(manifest_path: Path) -> None:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    cid: str = manifest["character_id"]
    blend_path = ASSETS_DIR / manifest["blend_file"]
    if not blend_path.exists():
        raise FileNotFoundError(f"Missing rig blend file for '{cid}': {blend_path}")

    bpy.ops.wm.open_mainfile(filepath=str(blend_path.resolve()))
    scene = bpy.context.scene
    canvas = manifest["canvas"]
    pivot = manifest["pivot"]
    ppu = float(manifest.get("pixels_per_unit", 100))

    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = int(canvas[0])
    scene.render.resolution_y = int(canvas[1])
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.use_motion_blur = False
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0

    arm_obj = bpy.data.objects.get(manifest["armature_name"])
    if arm_obj is None:
        raise RuntimeError(f"Armature {manifest['armature_name']} not found in {blend_path}")
    arm_obj.hide_render = True

    # Ensure NLA tracks never double-evaluate during direct Action export!
    if arm_obj.animation_data is not None:
        for tr in arm_obj.animation_data.nla_tracks:
            tr.mute = True

    out_root = CACHE_FRAMES_DIR / cid
    out_root.mkdir(parents=True, exist_ok=True)

    sockets_map: dict[str, str] = manifest.get("sockets", {})
    raw_actions: dict[str, dict] = {}

    for short_name, ameta in manifest["actions"].items():
        act_name = ameta["action_name"]
        act = bpy.data.actions.get(act_name)
        if act is None:
            raise RuntimeError(f"Missing declared action '{act_name}' in {blend_path.name}")

        # Reset unkeyed bones cleanly before binding action + Blender 5.3 slot!
        lib.reset_pose(arm_obj)
        arm_obj.animation_data.action = act
        if act.slots:
            arm_obj.animation_data.action_slot = act.slots[0]

        f_start, f_end = int(ameta["source_range"][0]), int(ameta["source_range"][1])
        step = max(1, int(ameta.get("sample_step", 1)))
        is_loop = bool(ameta.get("loop", False))
        effective_fps = max(1, int(round(int(ameta.get("fps", 24)) / float(step))))

        action_dir = out_root / short_name
        action_dir.mkdir(parents=True, exist_ok=True)

        frames_list: list[dict] = []
        # For looping clips, exclude duplicate closing pose (f_end+1) by iterating f_start..f_end inclusive
        frame_nums = list(range(f_start, f_end + 1, step))
        for idx, fnum in enumerate(frame_nums):
            scene.frame_set(fnum)
            bpy.context.view_layer.update()

            # Evaluate world positions of named socket bones
            anchors: dict[str, list[int]] = {}
            for sock_key, bone_name in sockets_map.items():
                pb = arm_obj.pose.bones.get(bone_name)
                if pb is not None:
                    wpos = arm_obj.matrix_world @ pb.head
                    anchors[sock_key] = _world_to_pixel(wpos, pivot, ppu)

            frame_png = action_dir / f"f_{idx:03d}.png"
            scene.render.filepath = str(frame_png.resolve())
            bpy.ops.render.render(write_still=True)

            frames_list.append({
                "index": idx,
                "source_frame": fnum,
                "file": f"{short_name}/f_{idx:03d}.png",
                "duration": 1,
                "anchors": anchors,
            })

        # Remap 0-based event frame indices if sampled at step > 1
        events = []
        for ev in ameta.get("events", []):
            events.append({
                "frame": int(ev["frame"]) // step,
                "name": ev["name"],
            })

        raw_actions[short_name] = {
            "fps": effective_fps,
            "loop": is_loop,
            "source_range": [f_start, f_end],
            "sample_step": step,
            "events": events,
            "frames": frames_list,
        }
        print(f"  [EXPORTED] {cid}:{short_name} -> {len(frames_list)} frames @ {effective_fps}fps")

    raw_meta = {
        "schema_version": 1,
        "character_id": cid,
        "display_name": manifest.get("display_name", cid),
        "category": manifest.get("category", "plant"),
        "canvas": canvas,
        "pivot": pivot,
        "ground_offset": manifest.get("ground_offset", [0, 42]),
        "pixels_per_unit": int(ppu),
        "default_action": manifest.get("default_action", "Idle"),
        "actions": raw_actions,
    }
    (out_root / "raw_export.json").write_text(json.dumps(raw_meta, indent=2) + "\n", encoding="utf-8")


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--only", type=str, default="", help="Comma-separated character IDs")
    return p.parse_args(argv)


def main() -> None:
    args = parse_args()
    only = {s.strip() for s in args.only.split(",") if s.strip()}
    for mpath in sorted(MANIFESTS_DIR.glob("*.json")):
        if only and mpath.stem not in only:
            continue
        export_character(mpath)
    print("Blender frame export complete.")


if __name__ == "__main__":
    main()
