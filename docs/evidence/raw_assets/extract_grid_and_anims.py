"""Deep extraction of Goal 2 (Lawn Grid, Camera, PPU, Colliders, Shoot Points) and Goal 3 (AnimationClips, State Speeds, Shaders, Materials, ParticleSystems)."""
import json
import os
import struct
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
OUT_DIR = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def read_mb_script_ptr(raw_bytes):
    sc_fid, sc_pid = struct.unpack_from("<iq", raw_bytes, 16)
    return sc_fid, sc_pid

def main():
    env = UnityPy.load(GAME_DATA)
    sf_map = {}
    for fname, fobj in env.files.items():
        if hasattr(fobj, "files"):
            for subname, subobj in fobj.files.items():
                if hasattr(subobj, "objects"):
                    sf_map[subname] = subobj

    res_sf = sf_map["resources.assets"]
    ggm_sf = sf_map["globalgamemanagers"]

    def resolve_ext(sf, fid):
        if fid == 0:
            return sf
        if fid - 1 < len(sf.externals):
            ep = sf.externals[fid - 1].path
            return sf_map.get(ep) or sf_map.get(os.path.basename(ep))
        return None

    def get_obj(sf, ptr):
        if not isinstance(ptr, dict):
            return None, None
        fid = ptr.get("m_FileID", 0)
        pid = ptr.get("m_PathID", 0)
        if pid == 0:
            return None, None
        tsf = resolve_ext(sf, fid)
        if not tsf:
            return None, None
        return tsf, tsf.objects.get(pid)

    def resolve_script_name(sf, raw_bytes):
        fid, pid = read_mb_script_ptr(raw_bytes)
        tsf = resolve_ext(sf, fid)
        if not tsf or pid not in tsf.objects:
            return None
        t = tsf.objects[pid].read_typetree()
        return f"{t.get('m_AssemblyName')}::{t.get('m_Namespace')}.{t.get('m_ClassName')}"

    # Build ResourceManager lookup
    rm_obj = next(o for o in ggm_sf.objects.values() if o.type.name == "ResourceManager")
    rm_tree = rm_obj.read_typetree()
    rm_entries = [(i["first"], i["second"]) if isinstance(i, dict) else (i[0], i[1]) for i in rm_tree["m_Container"]]

    # Helper to dump a GameObject prefab hierarchy completely!
    def dump_go_tree(sf, go_pid, depth=0, max_depth=8):
        if depth > max_depth:
            return {"truncated": True}
        go_obj = sf.objects.get(go_pid)
        if not go_obj or go_obj.type.name != "GameObject":
            return None
        go_t = go_obj.read_typetree()
        node = {
            "name": go_t.get("m_Name"),
            "path_id": go_pid,
            "layer": go_t.get("m_Layer"),
            "tag": go_t.get("m_Tag"),
            "active": go_t.get("m_IsActive"),
            "components": [],
            "children": [],
        }
        transform_children = []
        for c in go_t.get("m_Component", []):
            comp_ptr = c.get("component") if isinstance(c, dict) else c
            csf, cobj = get_obj(sf, comp_ptr)
            if not cobj:
                continue
            ct = cobj.type.name
            if ct in ("Transform", "RectTransform"):
                tt = cobj.read_typetree()
                node["transform"] = {
                    "type": ct,
                    "path_id": cobj.path_id,
                    "local_pos": tt.get("m_LocalPosition"),
                    "local_rot": tt.get("m_LocalRotation"),
                    "local_scale": tt.get("m_LocalScale"),
                }
                if ct == "RectTransform":
                    node["transform"]["anchored_pos"] = tt.get("m_AnchoredPosition")
                    node["transform"]["size_delta"] = tt.get("m_SizeDelta")
                for ch_ptr in tt.get("m_Children", []):
                    ch_sf, ch_tr = get_obj(csf, ch_ptr)
                    if ch_tr:
                        ch_tt = ch_tr.read_typetree()
                        go_ptr = ch_tt.get("m_GameObject")
                        if go_ptr:
                            transform_children.append((ch_sf, go_ptr["m_PathID"]))
            elif ct == "SpriteRenderer":
                st = cobj.read_typetree()
                sp_info = None
                sp_sf, sp_obj = get_obj(csf, st.get("m_Sprite"))
                if sp_obj and sp_obj.type.name == "Sprite":
                    spt = sp_obj.read_typetree()
                    rd = spt.get("m_RD", {})
                    tex_sf, tex_obj = get_obj(sp_sf, rd.get("texture"))
                    tex_dim = None
                    if tex_obj and tex_obj.type.name == "Texture2D":
                        ttex = tex_obj.read_typetree()
                        tex_dim = [ttex.get("m_Width"), ttex.get("m_Height")]
                    sp_info = {
                        "sprite_name": spt.get("m_Name"),
                        "sprite_pid": sp_obj.path_id,
                        "rect": spt.get("m_Rect"),
                        "ppu": spt.get("m_PixelsToUnits"),
                        "pivot": spt.get("m_Pivot"),
                        "tex_dim": tex_dim,
                    }
                mats = []
                for mp in st.get("m_Materials", []):
                    msf, mobj = get_obj(csf, mp)
                    if mobj:
                        mt = mobj.read_typetree()
                        mats.append({"mat_name": mt.get("m_Name"), "mat_pid": mobj.path_id, "file": msf.name})
                node["components"].append({
                    "type": "SpriteRenderer",
                    "path_id": cobj.path_id,
                    "color": st.get("m_Color"),
                    "sorting_layer_id": st.get("m_SortingLayerID"),
                    "sorting_order": st.get("m_SortingOrder"),
                    "sprite": sp_info,
                    "materials": mats,
                })
            elif ct in ("BoxCollider2D", "CircleCollider2D", "PolygonCollider2D"):
                bt = cobj.read_typetree()
                comp_d = {
                    "type": ct,
                    "path_id": cobj.path_id,
                    "is_trigger": bt.get("m_IsTrigger"),
                    "offset": bt.get("m_Offset"),
                }
                if ct == "BoxCollider2D":
                    comp_d["size"] = bt.get("m_Size")
                elif ct == "CircleCollider2D":
                    comp_d["radius"] = bt.get("m_Radius")
                node["components"].append(comp_d)
            elif ct == "Grid":
                gt = cobj.read_typetree()
                node["components"].append({
                    "type": "Grid",
                    "path_id": cobj.path_id,
                    "cell_size": gt.get("m_CellSize"),
                    "cell_gap": gt.get("m_CellGap"),
                    "cell_layout": gt.get("m_CellLayout"),
                    "cell_swizzle": gt.get("m_CellSwizzle"),
                })
            elif ct == "Animator":
                at = cobj.read_typetree()
                ctrl_sf, ctrl_obj = get_obj(csf, at.get("m_Controller"))
                ctrl_info = None
                if ctrl_obj:
                    ctrl_info = inspect_animator_controller(ctrl_sf, ctrl_obj)
                node["components"].append({
                    "type": "Animator",
                    "path_id": cobj.path_id,
                    "update_mode": at.get("m_UpdateMode"),
                    "culling_mode": at.get("m_CullingMode"),
                    "controller": ctrl_info,
                })
            elif ct == "ParticleSystem":
                pt = cobj.read_typetree()
                node["components"].append({
                    "type": "ParticleSystem",
                    "path_id": cobj.path_id,
                    "length_in_sec": pt.get("lengthInSec"),
                    "simulation_speed": pt.get("simulationSpeed"),
                    "looping": pt.get("looping"),
                    "play_on_awake": pt.get("playOnAwake"),
                    "initial_module": {
                        "start_lifetime": pt.get("InitialModule", {}).get("startLifetime"),
                        "start_speed": pt.get("InitialModule", {}).get("startSpeed"),
                        "start_size": pt.get("InitialModule", {}).get("startSize"),
                        "start_color": pt.get("InitialModule", {}).get("startColor"),
                        "max_num_particles": pt.get("InitialModule", {}).get("maxNumParticles"),
                    },
                    "emission": pt.get("EmissionModule"),
                })
            elif ct == "ParticleSystemRenderer":
                prt = cobj.read_typetree()
                mats = []
                for mp in prt.get("m_Materials", []):
                    msf, mobj = get_obj(csf, mp)
                    if mobj:
                        mt = mobj.read_typetree()
                        mats.append({"mat_name": mt.get("m_Name"), "mat_pid": mobj.path_id})
                node["components"].append({
                    "type": "ParticleSystemRenderer",
                    "path_id": cobj.path_id,
                    "sorting_order": prt.get("m_SortingOrder"),
                    "materials": mats,
                })
            elif ct == "MonoBehaviour":
                sc_name = resolve_script_name(csf, cobj.get_raw_data())
                node["components"].append({
                    "type": "MonoBehaviour",
                    "path_id": cobj.path_id,
                    "script": sc_name,
                })
            else:
                node["components"].append({"type": ct, "path_id": cobj.path_id})

        for ch_sf, ch_go_pid in transform_children:
            ch_node = dump_go_tree(ch_sf, ch_go_pid, depth + 1, max_depth)
            if ch_node:
                node["children"].append(ch_node)
        return node

    def inspect_animator_controller(sf, ctrl_obj):
        t = ctrl_obj.read_typetree()
        # Handle AnimatorOverrideController too
        if ctrl_obj.type.name == "AnimatorOverrideController":
            base_sf, base_obj = get_obj(sf, t.get("m_Controller"))
            overrides = []
            for cl in t.get("m_Clips", []):
                osf, oobj = get_obj(sf, cl.get("m_OriginalClip"))
                nsf, nobj = get_obj(sf, cl.get("m_OverrideClip"))
                overrides.append({
                    "original": oobj.read_typetree().get("m_Name") if oobj else None,
                    "override": summarize_clip(nsf, nobj) if nobj else None,
                })
            return {
                "type": "AnimatorOverrideController",
                "name": t.get("m_Name"),
                "path_id": ctrl_obj.path_id,
                "base_controller": inspect_animator_controller(base_sf, base_obj) if base_obj else None,
                "overrides": overrides,
            }

        clips = []
        for cp in t.get("m_AnimationClips", []):
            csf, cobj = get_obj(sf, cp)
            if cobj:
                clips.append(summarize_clip(csf, cobj))

        # Parse state speeds from m_Controller.m_StateMachineArray!
        tos = dict(t.get("m_TOS", []))
        states = []
        ctrl_data = t.get("m_Controller", {})
        for sm_idx, sm in enumerate(ctrl_data.get("m_StateMachineArray", [])):
            for st in sm.get("m_StateConstantArray", []):
                st_name = tos.get(st.get("m_NameID")) or tos.get(st.get("m_FullPathID")) or str(st.get("m_NameID"))
                # Find clip indices in blend tree nodes
                clip_idxs = []
                for bt in st.get("m_BlendTreeConstantArray", []):
                    for nd in bt.get("m_NodeArray", []):
                        if nd.get("m_ClipID", -1) >= 0:
                            clip_idxs.append(nd.get("m_ClipID"))
                states.append({
                    "layer_sm": sm_idx,
                    "state_name": st_name,
                    "speed": st.get("m_Speed"),
                    "speed_param": tos.get(st.get("m_SpeedParamID")) if st.get("m_SpeedParamActive") else None,
                    "cycle_offset": st.get("m_CycleOffset"),
                    "loop": st.get("m_Loop"),
                    "clip_indices": clip_idxs,
                })
        return {
            "type": "AnimatorController",
            "name": t.get("m_Name"),
            "path_id": ctrl_obj.path_id,
            "states": states,
            "clips": clips,
        }

    def summarize_clip(sf, clip_obj):
        t = clip_obj.read_typetree()
        mus = t.get("m_MuscleClip", {})
        dur = (mus.get("m_StopTime", 0) - mus.get("m_StartTime", 0))
        events = [
            {
                "time": ev.get("time"),
                "functionName": ev.get("functionName"),
                "intParam": ev.get("intParameter"),
                "floatParam": ev.get("floatParameter"),
                "stringParam": ev.get("data"),
            }
            for ev in t.get("m_Events", [])
        ]
        return {
            "name": t.get("m_Name"),
            "path_id": clip_obj.path_id,
            "sample_rate": t.get("m_SampleRate"),
            "start_time": mus.get("m_StartTime"),
            "stop_time": mus.get("m_StopTime"),
            "duration_sec": dur,
            "loop_time": mus.get("m_LoopTime"),
            "events": events,
        }

    # --- GOAL 2A: All Grid components & Background prefabs ---
    grids = []
    for sfn, sf in sf_map.items():
        for pid, obj in sf.objects.items():
            if obj.type.name == "Grid":
                gt = obj.read_typetree()
                go_sf, go_obj = get_obj(sf, gt.get("m_GameObject"))
                go_name = go_obj.read_typetree().get("m_Name") if go_obj else None
                grids.append({
                    "file": sfn,
                    "grid_pid": pid,
                    "go_name": go_name,
                    "go_pid": go_obj.path_id if go_obj else None,
                    "cell_size": gt.get("m_CellSize"),
                    "cell_gap": gt.get("m_CellGap"),
                    "cell_layout": gt.get("m_CellLayout"),
                })

    bg_targets = [
        "background/prefab/day",
        "background/prefab/day_6",
        "background/prefab/gridmap",
        "background/prefab/izday",
    ]
    rm_dict = {}
    for p, ptr in rm_entries:
        rm_dict.setdefault(p, []).append(ptr)

    bg_dumps = {}
    for bp in bg_targets:
        for ptr in rm_dict.get(bp, []):
            tsf, obj = get_obj(ggm_sf, ptr)
            if obj and obj.type.name == "GameObject":
                bg_dumps[bp] = dump_go_tree(tsf, obj.path_id)

    # Also find ALL prefabs under gameentity/plant, plants/peashooter, plants/sunflower, plants/wallnut, plants/potatomine, plants/cherrybomb, plants/_mixer
    # First list exact paths matching our priority plants, bullets, zombies, particles!
    def find_rm_gos(predicate):
        hits = []
        for p, ptr in rm_entries:
            if predicate(p):
                tsf, obj = get_obj(ggm_sf, ptr)
                if obj and obj.type.name == "GameObject":
                    hits.append((p, tsf, obj.path_id))
        return hits

    priority_plant_paths = find_rm_gos(lambda p: (
        p.startswith("plants/peashooter/") or
        p.startswith("plants/sunflower/") or
        p.startswith("plants/wallnut/") or
        p.startswith("plants/potatomine/") or
        p.startswith("plants/cherrybomb/") or
        (p.startswith("plants/_mixer/") and any(k in p for k in ["sunpea", "peanut", "cherrypea", "sunnut", "cherrynut", "potatonut", "peamine", "sunmine", "cherrymine", "sunbomb", "doublepea", "twinsun", "repeater", "explosivenut"]))
    ))
    print(f"Found {len(priority_plant_paths)} priority plant GOs:")
    for p, _, pid in priority_plant_paths[:50]:
        print(f"  {p} (pid={pid})")

    priority_bullet_paths = find_rm_gos(lambda p: p.startswith("bullet/prefabs/") and any(k in p for k in ["pea", "cherry", "sun", "nut", "potato", "normal", "bullet0", "bullet1"]))
    print(f"\nFound {len(priority_bullet_paths)} priority bullet GOs:")
    for p, _, pid in priority_bullet_paths[:40]:
        print(f"  {p} (pid={pid})")

    priority_zombie_paths = find_rm_gos(lambda p: (
        p.startswith("zombies/zombie/") or
        (p.startswith("zombies/_prefab/") and any(k in p for k in ["normal", "cone", "bucket", "flag", "pea", "nut", "cherry", "pole", "paper"]))
    ))
    print(f"\nFound {len(priority_zombie_paths)} priority zombie GOs:")
    for p, _, pid in priority_zombie_paths[:40]:
        print(f"  {p} (pid={pid})")

    priority_particle_paths = find_rm_gos(lambda p: p.startswith("particle/prefabs/") and any(k in p for k in ["mix", "fus", "bomb", "cherry", "potato", "mine", "pea", "sun", "flash", "glow", "plant", "smoke", "explo", "hit", "dirt", "soil"]))
    print(f"\nFound {len(priority_particle_paths)} priority particle GOs:")
    for p, _, pid in priority_particle_paths[:50]:
        print(f"  {p} (pid={pid})")

    # Save exact paths catalog first so we can inspect everything
    with open(os.path.join(OUT_DIR, "grid_and_backgrounds.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "grids": grids,
            "background_prefabs": bg_dumps,
        }, fp, indent=2, ensure_ascii=False)

    # Dump key prefabs (exact main prefabs — filter out small sub-prefabs if too many, or dump matching key names)
    def pick_key_prefabs(hits, limit=40):
        out = {}
        for p, tsf, pid in hits[:limit]:
            out[p] = dump_go_tree(tsf, pid, max_depth=6)
        return out

    # Prioritize exact base & fusion prefabs
    plant_dumps = {}
    for p, tsf, pid in priority_plant_paths:
        # Keep prefabs whose last path segment looks like a prefab root (not preview unless needed)
        plant_dumps[p] = dump_go_tree(tsf, pid, max_depth=6)

    with open(os.path.join(OUT_DIR, "priority_plant_prefabs.json"), "w", encoding="utf-8") as fp:
        json.dump(plant_dumps, fp, indent=2, ensure_ascii=False)

    bullet_dumps = pick_key_prefabs(priority_bullet_paths, 40)
    with open(os.path.join(OUT_DIR, "priority_bullet_prefabs.json"), "w", encoding="utf-8") as fp:
        json.dump(bullet_dumps, fp, indent=2, ensure_ascii=False)

    zombie_dumps = pick_key_prefabs(priority_zombie_paths, 40)
    with open(os.path.join(OUT_DIR, "priority_zombie_prefabs.json"), "w", encoding="utf-8") as fp:
        json.dump(zombie_dumps, fp, indent=2, ensure_ascii=False)

    particle_dumps = pick_key_prefabs(priority_particle_paths, 40)
    with open(os.path.join(OUT_DIR, "priority_particle_prefabs.json"), "w", encoding="utf-8") as fp:
        json.dump(particle_dumps, fp, indent=2, ensure_ascii=False)

    # --- GOAL 3B: Dump ALL custom Shaders' declared properties & ALL 134 Materials ---
    shader_props = []
    for sfn, sf in sf_map.items():
        if sfn == "Resources/unity_builtin_extra":
            continue
        for pid, obj in sf.objects.items():
            if obj.type.name == "Shader":
                try:
                    t = obj.read_typetree()
                    pf = t.get("m_ParsedForm", {})
                    sname = pf.get("m_Name", t.get("m_Name", ""))
                    if sname.startswith("Hidden/Universal") or sname.startswith("Hidden/Core") or sname.startswith("Hidden/Light2") or sname.startswith("Hidden/Shadow"):
                        continue
                    props_raw = pf.get("m_PropInfo", {}).get("m_Props", [])
                    props = [
                        {
                            "name": pr.get("m_Name"),
                            "desc": pr.get("m_Description"),
                            "type": pr.get("m_Type"),
                            "def_value": pr.get("m_DefValue"),
                            "def_tex": pr.get("m_DefTexture", {}).get("m_Name") if isinstance(pr.get("m_DefTexture"), dict) else None,
                        }
                        for pr in props_raw
                    ]
                    shader_props.append({
                        "file": sfn,
                        "path_id": pid,
                        "shader_name": sname,
                        "properties": props,
                    })
                except Exception as e:
                    shader_props.append({"file": sfn, "path_id": pid, "error": str(e)})

    all_materials = []
    # Map (sf_name, pid) -> rm_paths for materials
    mat_rm = {}
    for p, ptr in rm_entries:
        tsf, obj = get_obj(ggm_sf, ptr)
        if obj and obj.type.name == "Material":
            mat_rm.setdefault((tsf.name, obj.path_id), []).append(p)

    for sfn, sf in sf_map.items():
        for pid, obj in sf.objects.items():
            if obj.type.name == "Material":
                mt = obj.read_typetree()
                sh_sf, sh_obj = get_obj(sf, mt.get("m_Shader"))
                sh_name = None
                if sh_obj and sh_obj.type.name == "Shader":
                    sht = sh_obj.read_typetree()
                    sh_name = sht.get("m_ParsedForm", {}).get("m_Name") or sht.get("m_Name")
                sp = mt.get("m_SavedProperties", {})
                all_materials.append({
                    "file": sfn,
                    "path_id": pid,
                    "name": mt.get("m_Name"),
                    "rm_paths": mat_rm.get((sfn, pid), []),
                    "shader_name": sh_name,
                    "shader_pid": sh_obj.path_id if sh_obj else None,
                    "floats": sp.get("m_Floats", []),
                    "colors": sp.get("m_Colors", []),
                })

    with open(os.path.join(OUT_DIR, "shaders_and_materials_full.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "custom_shaders": shader_props,
            "all_materials": all_materials,
        }, fp, indent=2, ensure_ascii=False)
    print(f"\nSaved shaders_and_materials_full.json ({len(shader_props)} custom shaders, {len(all_materials)} materials)")

if __name__ == "__main__":
    main()
