"""Shared Blender 5.3.1 helper library for PvZ Fusion 2D Cutout Puppet Rigs.

Conventions (consistent across all rigs, showcase, and Godot sprite-sheet export):
- 2D Puppet Plane: XY plane (X = right, Y = up, Z = layer depth facing +Z Ortho Camera).
- Origin (0, 0, 0): Exact ground-contact foot anchor of the character.
- Scale: 100 source/export pixels = 1.0 Blender unit (1.0 m).
- Color Management: Standard / None / Exposure 0 / Gamma 1 + unlit Emission/Transparent
  BLENDED shader with sRGB Straight Alpha for 1:1 painted PvZ2 color fidelity.
- Actions: Blender 5.3 Slotted Actions (one OBJECT slot per action, fake user enabled,
  F-curves configured via strip.channelbag(slot).fcurves).
"""

from __future__ import annotations

import math
from pathlib import Path
from typing import Callable, Sequence

import bpy
from mathutils import Euler, Vector

PIXELS_PER_UNIT: float = 100.0
DEFAULT_FPS: int = 24


def reset_scene(
    fps: int = DEFAULT_FPS,
    canvas: tuple[int, int] = (224, 224),
    pivot: tuple[int, int] = (112, 196),
) -> tuple[bpy.types.Scene, bpy.types.Object]:
    """Reset Blender to a clean 2D orthographic sprite scene with exact pixel mapping."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.fps = fps
    scene.render.resolution_x = canvas[0]
    scene.render.resolution_y = canvas[1]
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.use_motion_blur = False
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 15

    # Exact sRGB passthrough — never AgX desaturation on 2D painted sprites!
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0

    # Neutral dark-sky world (transparent in render, clean contrast in viewport)
    world = bpy.data.worlds.new("PvZ2_World")
    scene.world = world
    if world.node_tree:
        bg = world.node_tree.nodes.get("Background")
        if bg:
            bg.inputs[0].default_value = (0.14, 0.24, 0.16, 1.0)
            bg.inputs[1].default_value = 1.0

    # Orthographic camera looking straight down -Z onto the XY 2D puppet plane.
    # For canvas (W, H) and pixel pivot (px, py) from top-left:
    #   pixel_x = px + blender_x * 100
    #   pixel_y = py - blender_y * 100
    # Camera center in pixels is (W/2, H/2):
    #   cam_x = (W/2 - px) / 100
    #   cam_y = (py - H/2) / 100
    cam_data = bpy.data.cameras.new("SpriteCamera")
    cam_data.type = "ORTHO"
    cam_data.sensor_fit = "HORIZONTAL"
    cam_data.ortho_scale = canvas[0] / PIXELS_PER_UNIT
    cam_data.clip_start = 0.1
    cam_data.clip_end = 100.0

    cam_obj = bpy.data.objects.new("SpriteCamera", cam_data)
    scene.collection.objects.link(cam_obj)
    cam_x = (canvas[0] * 0.5 - pivot[0]) / PIXELS_PER_UNIT
    cam_y = (pivot[1] - canvas[1] * 0.5) / PIXELS_PER_UNIT
    cam_obj.location = (cam_x, cam_y, 10.0)
    cam_obj.rotation_euler = (0.0, 0.0, 0.0)
    scene.camera = cam_obj
    return scene, cam_obj


def ensure_collection(
    name: str,
    parent: bpy.types.Collection | None = None,
) -> bpy.types.Collection:
    coll = bpy.data.collections.get(name)
    if coll is None:
        coll = bpy.data.collections.new(name)
        target = parent if parent is not None else bpy.context.scene.collection
        target.children.link(coll)
    return coll


def load_image_srgb(image_path: Path) -> bpy.types.Image:
    key = str(image_path.resolve())
    for img in bpy.data.images:
        if img.filepath and Path(bpy.path.abspath(img.filepath)).resolve() == Path(key):
            return img
    img = bpy.data.images.load(key, check_existing=True)
    img.colorspace_settings.name = "sRGB"
    img.alpha_mode = "STRAIGHT"
    return img


def create_cutout_material(
    name: str,
    image_path: Path,
    tint: tuple[float, float, float, float] = (1.0, 1.0, 1.0, 1.0),
    opacity: float = 1.0,
) -> tuple[bpy.types.Material, bpy.types.Image]:
    """Create an unlit 1:1 color-accurate alpha-blended 2D cutout material.

    Uses Object Info Color/Alpha so any cutout can be faded or tinted cleanly
    in animations without duplicating materials.
    """
    img = load_image_srgb(image_path)
    mat = bpy.data.materials.new(name=name)
    mat.surface_render_method = "BLENDED"
    mat.use_backface_culling = False
    nt = mat.node_tree
    nt.nodes.clear()

    n_out = nt.nodes.new("ShaderNodeOutputMaterial")
    n_out.location = (620, 0)

    n_mix = nt.nodes.new("ShaderNodeMixShader")
    n_mix.location = (420, 0)

    n_transp = nt.nodes.new("ShaderNodeBsdfTransparent")
    n_transp.location = (180, 140)

    n_emit = nt.nodes.new("ShaderNodeEmission")
    n_emit.location = (180, -40)
    n_emit.inputs["Strength"].default_value = 1.0

    n_tex = nt.nodes.new("ShaderNodeTexImage")
    n_tex.location = (-460, 40)
    n_tex.image = img
    n_tex.extension = "CLIP"
    n_tex.interpolation = "Linear"

    n_obj = nt.nodes.new("ShaderNodeObjectInfo")
    n_obj.location = (-460, -240)

    # Tint multiply (Texture Color * Object Color * Static Tint)
    n_col_tint = nt.nodes.new("ShaderNodeMix")
    n_col_tint.data_type = "RGBA"
    n_col_tint.blend_type = "MULTIPLY"
    n_col_tint.location = (-160, 40)
    n_col_tint.inputs["Factor"].default_value = 1.0
    n_col_tint.inputs["B"].default_value = (tint[0], tint[1], tint[2], 1.0)

    n_col_obj = nt.nodes.new("ShaderNodeMix")
    n_col_obj.data_type = "RGBA"
    n_col_obj.blend_type = "MULTIPLY"
    n_col_obj.location = (10, 40)
    n_col_obj.inputs["Factor"].default_value = 1.0

    # Alpha multiply (Texture Alpha * Static Opacity * Object Alpha)
    n_alpha1 = nt.nodes.new("ShaderNodeMath")
    n_alpha1.operation = "MULTIPLY"
    n_alpha1.location = (-160, -180)
    n_alpha1.inputs[1].default_value = opacity

    n_alpha2 = nt.nodes.new("ShaderNodeMath")
    n_alpha2.operation = "MULTIPLY"
    n_alpha2.location = (20, -180)

    nt.links.new(n_tex.outputs["Color"], n_col_tint.inputs["A"])
    nt.links.new(n_col_tint.outputs["Result"], n_col_obj.inputs["A"])
    nt.links.new(n_obj.outputs["Color"], n_col_obj.inputs["B"])
    nt.links.new(n_col_obj.outputs["Result"], n_emit.inputs["Color"])

    nt.links.new(n_tex.outputs["Alpha"], n_alpha1.inputs[0])
    nt.links.new(n_alpha1.outputs["Value"], n_alpha2.inputs[0])
    nt.links.new(n_obj.outputs["Alpha"], n_alpha2.inputs[1])

    nt.links.new(n_alpha2.outputs["Value"], n_mix.inputs["Fac"])
    nt.links.new(n_transp.outputs["BSDF"], n_mix.inputs[1])
    nt.links.new(n_emit.outputs["Emission"], n_mix.inputs[2])
    nt.links.new(n_mix.outputs["Shader"], n_out.inputs["Surface"])

    return mat, img


def create_cutout_plane(
    name: str,
    image_path: Path,
    target_px: float,
    fit_height: bool,
    center_px: tuple[float, float],
    z_layer: float,
    collection: bpy.types.Collection,
    subdiv_x: int = 1,
    subdiv_y: int = 1,
    tint: tuple[float, float, float, float] = (1.0, 1.0, 1.0, 1.0),
    opacity: float = 1.0,
    rot_deg: float = 0.0,
    flip_x: bool = False,
) -> bpy.types.Object:
    """Create a camera-facing (+Z normal) textured 2D cutout quad or subdivided grid.

    center_px is in pixels relative to the character's ground pivot (X right, Y up!).
    """
    mat, img = create_cutout_material(f"MAT_{name}", image_path, tint=tint, opacity=opacity)
    iw, ih = max(1, img.size[0]), max(1, img.size[1])
    scale = target_px / float(ih if fit_height else iw)
    w_bu = (iw * scale) / PIXELS_PER_UNIT
    h_bu = (ih * scale) / PIXELS_PER_UNIT

    nx = max(1, subdiv_x)
    ny = max(1, subdiv_y)
    verts: list[tuple[float, float, float]] = []
    faces: list[tuple[int, int, int, int]] = []
    uvs: list[tuple[float, float]] = []

    for iy in range(ny + 1):
        v = iy / float(ny)
        y = (v - 0.5) * h_bu
        for ix in range(nx + 1):
            u = ix / float(nx)
            x = (u - 0.5) * w_bu
            verts.append((x, y, 0.0))

    for iy in range(ny):
        for ix in range(nx):
            i0 = iy * (nx + 1) + ix
            i1 = i0 + 1
            i2 = i1 + (nx + 1)
            i3 = i0 + (nx + 1)
            faces.append((i0, i1, i2, i3))
            u0 = ix / float(nx)
            u1 = (ix + 1) / float(nx)
            if flip_x:
                u0, u1 = 1.0 - u0, 1.0 - u1
            v0 = iy / float(ny)
            v1 = (iy + 1) / float(ny)
            uvs.extend([(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    mesh = bpy.data.meshes.new(f"MESH_{name}")
    mesh.from_pydata(verts, [], faces)
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for idx, uv in enumerate(uvs):
        uv_layer.data[idx].uv = uv
    mesh.update()

    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    obj.location = (center_px[0] / PIXELS_PER_UNIT, center_px[1] / PIXELS_PER_UNIT, z_layer)
    if abs(rot_deg) > 1e-4:
        obj.rotation_euler = (0.0, 0.0, math.radians(rot_deg))
    obj.color = (1.0, 1.0, 1.0, 1.0)
    collection.objects.link(obj)
    return obj


def create_armature(
    name: str,
    bones_spec: Sequence[dict],
    collection: bpy.types.Collection,
) -> bpy.types.Object:
    """Create a cleanly organized 2D cutout Armature with bone collections & color themes.

    Each item in bones_spec:
      {
        "name": str,
        "head_px": (x, y),        # relative to ground pivot (X right, Y up)
        "tail_px": (x, y),
        "parent": str | None,
        "group": "Controls" | "Deform" | "Sockets",
        "palette": "THEME09" | "THEME04" | "THEME03" | "THEME02" | "THEME06",
        "deform": bool (optional, default False),
      }
    """
    arm_data = bpy.data.armatures.new(f"{name}_Data")
    arm_data.display_type = "OCTAHEDRAL"
    arm_obj = bpy.data.objects.new(name, arm_data)
    arm_obj.show_in_front = True
    collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    # Bone collections (Blender 4.0+ / 5.3)
    bcolls: dict[str, bpy.types.BoneCollection] = {}
    for gname in ("Controls", "Deform", "Sockets"):
        bc = arm_data.collections.new(gname)
        bc.is_visible = gname != "Deform"
        bcolls[gname] = bc

    ebones: dict[str, bpy.types.EditBone] = {}
    for spec in bones_spec:
        eb = arm_data.edit_bones.new(spec["name"])
        hx, hy = spec["head_px"]
        tx, ty = spec["tail_px"]
        z = spec.get("z", 0.25)
        eb.head = (hx / PIXELS_PER_UNIT, hy / PIXELS_PER_UNIT, z)
        eb.tail = (tx / PIXELS_PER_UNIT, ty / PIXELS_PER_UNIT, z)
        if (eb.tail - eb.head).length < 0.02:
            eb.tail = (eb.head.x, eb.head.y + 0.15, z)
        eb.use_deform = bool(spec.get("deform", spec.get("group", "Controls") != "Sockets"))
        ebones[spec["name"]] = eb

    for spec in bones_spec:
        parent_name = spec.get("parent")
        if parent_name and parent_name in ebones:
            ebones[spec["name"]].parent = ebones[parent_name]
            ebones[spec["name"]].use_connect = False

    bpy.ops.object.mode_set(mode="OBJECT")

    # Assign bone collections, color themes, and XYZ rotation mode on PoseBones
    for spec in bones_spec:
        bname = spec["name"]
        bone = arm_data.bones[bname]
        grp = spec.get("group", "Controls")
        if grp in bcolls:
            bcolls[grp].assign(bone)
        palette = spec.get("palette", "THEME04")
        bone.color.palette = palette

        pbone = arm_obj.pose.bones[bname]
        pbone.rotation_mode = "XYZ"
        pbone.color.palette = palette

    return arm_obj


def bind_rigid_to_bone(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    bone_name: str,
) -> None:
    """Bind a rigid 2D cutout plane to a bone via a clean 100%-weight Armature modifier.

    This preserves exact rest-pose world alignment with zero matrix_parent_inverse drift
    and pivots cleanly around the bone's head in 2D XY space.
    """
    arm_obj.data.bones[bone_name].use_deform = True
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True
    vg = mesh_obj.vertex_groups.get(bone_name)
    if vg is None:
        vg = mesh_obj.vertex_groups.new(name=bone_name)
    vg.add([v.index for v in mesh_obj.data.vertices], 1.0, "REPLACE")


def bind_weighted_mesh(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    weight_fn: Callable[[float, float], dict[str, float]],
) -> None:
    """Bind a subdivided cutout mesh to deform bones via normalized (u, v) weights (0..1)."""
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True

    verts = mesh_obj.data.vertices
    xs = [v.co.x for v in verts]
    ys = [v.co.y for v in verts]
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    dx = max(1e-6, max_x - min_x)
    dy = max(1e-6, max_y - min_y)

    vgroups: dict[str, bpy.types.VertexGroup] = {}
    for v in verts:
        u = (v.co.x - min_x) / dx
        vt = (v.co.y - min_y) / dy
        weights = weight_fn(u, vt)
        total = sum(max(0.0, w) for w in weights.values())
        if total <= 1e-6:
            continue
        for bname, w in weights.items():
            nw = max(0.0, w) / total
            if nw <= 1e-5:
                continue
            vg = vgroups.get(bname)
            if vg is None:
                vg = mesh_obj.vertex_groups.new(name=bname)
                vgroups[bname] = vg
            vg.add([v.index], nw, "REPLACE")


# ------------------------------------------------------------------------------
# Blender 5.3 Slotted Actions & Keyframe Authoring
# ------------------------------------------------------------------------------

def reset_pose(arm_obj: bpy.types.Object) -> None:
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def begin_action(
    arm_obj: bpy.types.Object,
    action_name: str,
) -> tuple[bpy.types.Action, object]:
    """Create a Blender 5.3 Slotted Action with Fake User and reset all pose bones."""
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    act = bpy.data.actions.new(name=action_name)
    act.use_fake_user = True
    slot = act.slots.new(id_type="OBJECT", name=arm_obj.name)
    arm_obj.animation_data.action = act
    arm_obj.animation_data.action_slot = slot
    reset_pose(arm_obj)
    return act, slot


def key_bone(
    arm_obj: bpy.types.Object,
    bone_name: str,
    frame: int,
    loc_px: tuple[float, float] | None = None,
    rot_deg: float | None = None,
    scale: tuple[float, float] | None = None,
) -> None:
    """Insert 2D pose keyframes cleanly in local bone space (or world-aligned bone space).

    NOTE: For intuitive 2D animation authoring, all control bones are oriented vertically
    along +Y (tail directly above head with roll=0), so bone-local +X = right, +Y = up,
    and bone-local Z rotation = counter-clockwise in the 2D XY plane!
    """
    pb = arm_obj.pose.bones[bone_name]
    if loc_px is not None:
        pb.location = (loc_px[0] / PIXELS_PER_UNIT, loc_px[1] / PIXELS_PER_UNIT, 0.0)
        pb.keyframe_insert("location", frame=frame)
    if rot_deg is not None:
        pb.rotation_euler = Euler((0.0, 0.0, math.radians(rot_deg)), "XYZ")
        pb.keyframe_insert("rotation_euler", frame=frame)
    if scale is not None:
        pb.scale = (scale[0], scale[1], 1.0)
        pb.keyframe_insert("scale", frame=frame)


def key_all_rest(arm_obj: bpy.types.Object, bone_names: Sequence[str], frame: int) -> None:
    for bn in bone_names:
        key_bone(arm_obj, bn, frame, loc_px=(0.0, 0.0), rot_deg=0.0, scale=(1.0, 1.0))


def key_obj_visibility(
    obj: bpy.types.Object,
    frame: int,
    visible: bool,
    alpha: float | None = None,
) -> None:
    """Keyframe mesh hide_viewport / hide_render (and optional object alpha) for swaps/blinks."""
    obj.hide_viewport = not visible
    obj.hide_render = not visible
    obj.keyframe_insert("hide_viewport", frame=frame)
    obj.keyframe_insert("hide_render", frame=frame)
    if alpha is not None:
        obj.color = (obj.color[0], obj.color[1], obj.color[2], alpha)
        obj.keyframe_insert("color", frame=frame)


def finalize_action(
    act: bpy.types.Action,
    slot: object,
    interpolation: str = "BEZIER",
    handle_type: str = "AUTO_CLAMPED",
) -> None:
    """Configure smooth interpolation handles on all F-curves in a Blender 5.3 slot channelbag."""
    if not act.layers:
        return
    for layer in act.layers:
        for strip in layer.strips:
            cb = strip.channelbag(slot)
            if cb is None:
                continue
            for fc in cb.fcurves:
                for kp in fc.keyframe_points:
                    kp.interpolation = interpolation
                    if interpolation == "BEZIER":
                        kp.handle_left_type = handle_type
                        kp.handle_right_type = handle_type
                fc.update()


def set_active_action(
    arm_obj: bpy.types.Object,
    action_name: str,
    start_frame: int,
    end_frame: int,
) -> None:
    act = bpy.data.actions.get(action_name)
    if act is None:
        return
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    reset_pose(arm_obj)
    arm_obj.animation_data.action = act
    if act.slots:
        arm_obj.animation_data.action_slot = act.slots[0]
    bpy.context.scene.frame_start = start_frame
    bpy.context.scene.frame_end = end_frame
    bpy.context.scene.frame_set(start_frame)


def configure_review_viewport() -> None:
    """Configure saved .blend viewport screens so opening in Blender 5.3 shows crisp
    colored 2D puppets in Camera View (Material Preview), ready to press Spacebar!"""
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                for space in area.spaces:
                    if space.type == "VIEW_3D":
                        space.shading.type = "MATERIAL"
                        space.shading.use_scene_lights = False
                        space.shading.use_scene_world = False
                        space.overlay.show_floor = False
                        space.overlay.show_axis_x = False
                        space.overlay.show_axis_y = False
                        space.overlay.show_relationship_lines = False
                        if space.region_3d is not None:
                            space.region_3d.view_perspective = "CAMERA"


def pack_and_save(blend_path: Path, arm_obj: bpy.types.Object | None = None) -> None:
    blend_path.parent.mkdir(parents=True, exist_ok=True)
    if arm_obj is not None:
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
    configure_review_viewport()
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path.resolve()), compress=True)
