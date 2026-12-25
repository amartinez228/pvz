"""Deep extraction of:
1. Missing base-5 & fusion plant prefabs (finding exact RM paths for all 5 base + 10 tier-1 + 2 tier-2 fusions).
2. Complete AnimatorController state speeds, AnimationClip durations/loops/events, colliders, shoot points, sprite PPUs for Base-5 plants, key fusions, key projectiles, and early zombies.
3. All 189 particle/prefabs/* names + deep inspect of fusion/mix/explode/hit particles.
4. Full level0 & level1 scene breakdown (cameras, transforms, canvas scalers, scripts).
5. Full summary of hit-flash/glow/fusion shaders & materials from shaders_and_materials_full.json.
"""
import json
import os
import struct
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def read_mb_script_ptr(raw_bytes):
    return struct.unpack_from("<iq", raw_bytes, 16)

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

    rm_obj = next(o for o in ggm_sf.objects.values() if o.type.name == "ResourceManager")
    rm_tree = rm_obj.read_typetree()
    rm_entries = [(i["first"], i["second"]) if isinstance(i, dict) else (i[0], i[1]) for i in rm_tree["m_Container"]]

    # 1. Find exact RM paths for ALL particle/prefabs/* and all plants/_mixer/* matching base-5 fusions
    all_particles = sorted({p for p, _ in rm_entries if p.startswith("particle/")})
    print(f"Total particle/* RM paths: {len(all_particles)}")
    print("All particle/prefabs/*:", [p for p in all_particles if p.startswith("particle/prefabs/")])

    # Search PlantDataAsset for CherryPea / CherryShooter (seedType 1001) & DoubleCherry etc.
    pda = json.load(open(os.path.join(RAW, "decoded_plant_data_assets.json"), encoding="utf-8"))["items"]
    print("\n=== CHECKING CHERRY / PEA / SUN / NUT / POTATO PLANTDATAASSETS ===")
    for p in pda:
        nm = p["data"]["thePlantType"]
        low = nm.lower()
        if any(exact == low for exact in [
            "peashooter", "sunflower", "cherrybomb", "wallnut", "potatomine",
            "peasunflower", "cherrypea", "cherryshooter", "doublecherry", "sunbomb",
            "cherrynut", "peanut", "supercherryshooter", "sunnut", "peamine",
            "sunmine", "potatonut", "cherrymine", "bigsunnut", "smallsunnut", "supersunnut",
            "doublepea", "twinsunflower", "repeater"
        ]):
            d = p["data"]
            print(f"  pid={p['path_id']:6d} {p['rm_path']:30s} type={nm:20s} hp={d['maxHealth']:5d} dmg={d['attackDamage']:4d} atkInt={d['attackInterval']:5.2f} prodInt={d['produceInterval']:5.2f} cost={d['cost']:4d} cd={d['cd']:5.1f} cats={p['categories']}")

    # Search RM paths for exact prefabs of base-5 + 10 tier-1 + 2 tier-2 fusions
    prefab_keywords = [
        "peashooterprefab", "sunflowerprefab", "cherrybombprefab", "wallnutprefab", "potatomineprefab",
        "peasunflowerprefab", "cherrypeaprefab", "cherryshooterprefab", "sunbombprefab",
        "cherrynutprefab", "peanutprefab", "supercherryshooterprefab", "sunnutprefab",
        "peamineprefab", "sunmineprefab", "potatonutprefab", "cherrymineprefab", "supersunnutprefab",
        "bigsunnutprefab", "smallsunnutprefab"
    ]
    rm_go_map = {}
    for p, ptr in rm_entries:
        tsf, obj = get_obj(ggm_sf, ptr)
        if obj and obj.type.name == "GameObject":
            rm_go_map[p] = (tsf, obj.path_id)

    matched_plant_prefabs = {}
    for kw in prefab_keywords:
        hits = [p for p in rm_go_map if p.endswith("/" + kw) or p == kw]
        matched_plant_prefabs[kw] = hits
        print(f"  PREFAB SEARCH [{kw}]: {hits}")

    # Also search for any prefab under plants/_mixer/ or plants/ containing "cherry" and "pea" or "peanut"
    extra_hits = [p for p in rm_go_map if ("cherrypea" in p or "cherryshooter" in p or "peanut" in p or "cherrymine" in p or "sunpea" in p) and "prefab" in p]
    print("  EXTRA FUSION PREFABS:", sorted(extra_hits))

    # Also find Sun item prefab & lawn mower & seed card & mix particle!
    misc_hits = [p for p in rm_go_map if any(k in p for k in ["items/sun", "sunprefab", "mix", "fusion", "lawnmower", "mower", "box", "tile", "grid", "plantmix"]) and ("prefab" in p or p.startswith("items/") or p.startswith("particle/"))]
    print("  MISC PREFABS (sun/mix/mower/box):", sorted(misc_hits)[:40])

    # Helper to extract Animator clips + state speeds + Transform/Collider/Sprite PPU + ShootPoint from any prefab
    def summarize_clip(sf, clip_obj):
        t = clip_obj.read_typetree()
        mus = t.get("m_MuscleClip", {})
        dur = round(mus.get("m_StopTime", 0) - mus.get("m_StartTime", 0), 6)
        events = [
            {
                "time": round(ev.get("time", 0), 6),
                "functionName": ev.get("functionName"),
                "intParam": ev.get("intParameter"),
                "floatParam": round(ev.get("floatParameter", 0), 6),
                "stringParam": ev.get("data"),
            }
            for ev in t.get("m_Events", [])
        ]
        return {
            "name": t.get("m_Name"),
            "path_id": clip_obj.path_id,
            "sample_rate": t.get("m_SampleRate"),
            "start_time": round(mus.get("m_StartTime", 0), 6),
            "stop_time": round(mus.get("m_StopTime", 0), 6),
            "duration_sec": dur,
            "loop_time": mus.get("m_LoopTime"),
            "events": events,
        }

    def inspect_controller(sf, ctrl_obj):
        t = ctrl_obj.read_typetree()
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
                "base": inspect_controller(base_sf, base_obj) if base_obj else None,
                "overrides": overrides,
            }
        clips = []
        for cp in t.get("m_AnimationClips", []):
            csf, cobj = get_obj(sf, cp)
            if cobj:
                clips.append(summarize_clip(csf, cobj))
        tos = {int(k): v for k, v in t.get("m_TOS", [])}
        states = []
        ctrl_data = t.get("m_Controller", {})
        for sm_idx, sm in enumerate(ctrl_data.get("m_StateMachineArray", [])):
            for st in sm.get("m_StateConstantArray", []):
                st_name = tos.get(st.get("m_NameID")) or tos.get(st.get("m_FullPathID")) or str(st.get("m_NameID"))
                clip_idxs = []
                for bt in st.get("m_BlendTreeConstantArray", []):
                    for nd in bt.get("m_NodeArray", []):
                        cid = nd.get("m_ClipID", -1)
                        if cid >= 0:
                            clip_idxs.append(cid)
                spd = round(st.get("m_Speed", 1.0), 6)
                eff_clips = []
                for ci in clip_idxs:
                    if 0 <= ci < len(clips):
                        c = clips[ci]
                        eff_dur = round(c["duration_sec"] / spd, 6) if spd else None
                        eff_ev = [{"func": e["functionName"], "clip_time": e["time"], "eff_time": round(e["time"] / spd, 6) if spd else None} for e in c["events"]]
                        eff_clips.append({
                            "clip_name": c["name"],
                            "clip_pid": c["path_id"],
                            "raw_dur": c["duration_sec"],
                            "eff_dur": eff_dur,
                            "sample_rate": c["sample_rate"],
                            "loop_time": c["loop_time"],
                            "events": eff_ev,
                        })
                states.append({
                    "layer": sm_idx,
                    "state_name": st_name,
                    "speed": spd,
                    "speed_param": tos.get(st.get("m_SpeedParamID")) if st.get("m_SpeedParamActive") else None,
                    "loop": st.get("m_Loop"),
                    "clips": eff_clips,
                })
        return {
            "type": "AnimatorController",
            "name": t.get("m_Name"),
            "path_id": ctrl_obj.path_id,
            "states": states,
            "all_clips": clips,
        }

    def analyze_prefab(sf, go_pid):
        """Extract compact, exact architectural summary of a prefab."""
        result = {
            "root_pid": go_pid,
            "scripts": [],
            "colliders": [],
            "shoot_or_marker_transforms": [],
            "animators": [],
            "sprite_ppus": {},
            "materials": set(),
            "particles": [],
            "root_transform": None,
        }

        def walk(cur_sf, pid, path_prefix="", depth=0):
            if depth > 8:
                return
            go_obj = cur_sf.objects.get(pid)
            if not go_obj or go_obj.type.name != "GameObject":
                return
            go_t = go_obj.read_typetree()
            gname = go_t.get("m_Name", "")
            full_path = f"{path_prefix}/{gname}" if path_prefix else gname
            tr_pos = None
            tr_scl = None
            children = []
            for c in go_t.get("m_Component", []):
                csf, cobj = get_obj(cur_sf, c.get("component") if isinstance(c, dict) else c)
                if not cobj:
                    continue
                ct = cobj.type.name
                if ct in ("Transform", "RectTransform"):
                    tt = cobj.read_typetree()
                    tr_pos = tt.get("m_LocalPosition")
                    tr_scl = tt.get("m_LocalScale")
                    if depth == 0:
                        result["root_transform"] = {"pos": tr_pos, "scale": tr_scl}
                    for chp in tt.get("m_Children", []):
                        ch_sf, ch_tr = get_obj(csf, chp)
                        if ch_tr:
                            ch_go = ch_tr.read_typetree().get("m_GameObject")
                            if ch_go:
                                children.append((ch_sf, ch_go["m_PathID"]))
                elif ct == "MonoBehaviour":
                    sc = resolve_script_name(csf, cobj.get_raw_data())
                    result["scripts"].append({"node": full_path, "pid": cobj.path_id, "script": sc})
                elif ct in ("BoxCollider2D", "CircleCollider2D"):
                    bt = cobj.read_typetree()
                    cd = {
                        "node": full_path,
                        "pid": cobj.path_id,
                        "type": ct,
                        "layer": go_t.get("m_Layer"),
                        "is_trigger": bt.get("m_IsTrigger"),
                        "offset": bt.get("m_Offset"),
                        "node_local_pos": tr_pos,
                        "node_local_scale": tr_scl,
                    }
                    if ct == "BoxCollider2D":
                        cd["size"] = bt.get("m_Size")
                    else:
                        cd["radius"] = bt.get("m_Radius")
                    result["colliders"].append(cd)
                elif ct == "Animator":
                    at = cobj.read_typetree()
                    csf2, cobj2 = get_obj(csf, at.get("m_Controller"))
                    if cobj2:
                        result["animators"].append({
                            "node": full_path,
                            "animator_pid": cobj.path_id,
                            "controller": inspect_controller(csf2, cobj2),
                        })
                elif ct == "SpriteRenderer":
                    st = cobj.read_typetree()
                    ssf, sobj = get_obj(csf, st.get("m_Sprite"))
                    if sobj and sobj.type.name == "Sprite":
                        spt = sobj.read_typetree()
                        ppu = spt.get("m_PixelsToUnits")
                        result["sprite_ppus"][str(ppu)] = result["sprite_ppus"].get(str(ppu), 0) + 1
                    for mp in st.get("m_Materials", []):
                        msf, mobj = get_obj(csf, mp)
                        if mobj:
                            result["materials"].add(f"{mobj.read_typetree().get('m_Name')} (pid={mobj.path_id})")
                elif ct == "ParticleSystem":
                    pt = cobj.read_typetree()
                    im = pt.get("InitialModule", {})
                    em = pt.get("EmissionModule", {})
                    result["particles"].append({
                        "node": full_path,
                        "pid": cobj.path_id,
                        "length_sec": pt.get("lengthInSec"),
                        "sim_speed": pt.get("simulationSpeed"),
                        "looping": pt.get("looping"),
                        "start_lifetime": im.get("startLifetime"),
                        "start_speed": im.get("startSpeed"),
                        "start_size": im.get("startSize"),
                        "max_particles": im.get("maxNumParticles"),
                        "rate_over_time": em.get("rateOverTime"),
                        "bursts": em.get("m_Bursts"),
                    })
                elif ct == "ParticleSystemRenderer":
                    prt = cobj.read_typetree()
                    for mp in prt.get("m_Materials", []):
                        msf, mobj = get_obj(csf, mp)
                        if mobj:
                            result["materials"].add(f"PS:{mobj.read_typetree().get('m_Name')} (pid={mobj.path_id})")

            low_n = gname.lower()
            if any(k in low_n for k in ["shoot", "fire", "mouth", "bullet", "axis", "shadow", "head", "body", "eat", "spawn", "point"]):
                result["shoot_or_marker_transforms"].append({
                    "node": full_path,
                    "pid": pid,
                    "local_pos": tr_pos,
                    "local_scale": tr_scl,
                })
            for ch_sf, ch_pid in children:
                walk(ch_sf, ch_pid, full_path, depth + 1)

        walk(sf, go_pid)
        result["materials"] = sorted(result["materials"])
        return result

    # Target prefabs to deeply analyze!
    target_plants = [
        "plants/peashooter/peashooterprefab",
        "plants/sunflower/sunflowerprefab",
        "plants/cherrybomb/cherrybombprefab",
        "plants/wallnut/wallnutprefab",
        "plants/potatomine/potatomineprefab",
        "plants/_mixer/peasunflower/peasunflowerprefab",
        "plants/_mixer/sunbomb/sunbombprefab",
        "plants/_mixer/cherrynut/cherrynutprefab",
        "plants/_mixer/sunnut/sunnutprefab",
        "plants/_mixer/peamine/peamineprefab",
        "plants/_mixer/sunmine/sunmineprefab",
        "plants/_mixer/potatonut/potatonutprefab",
        "plants/_mixer/supercherryshooter/supercherryshooterprefab",
    ]
    # Add any found paths for cherrypea/peanut/cherrymine/supersunnut
    for p in extra_hits:
        if any(p.endswith(x) for x in ["cherrypeaprefab", "cherryshooterprefab", "peanutprefab", "cherrymineprefab", "doublecherryprefab"]):
            target_plants.append(p)
    # Also check RM for exact cherrypea / peanut / cherrymine paths by substring
    for p in sorted(rm_go_map):
        if p.startswith("plants/") and any(p.endswith(s) for s in ["/peanutprefab", "/cherrypeaprefab", "/cherryshooterprefab", "/cherrymineprefab", "/doublecherryprefab", "/supersunnutprefab"]):
            if p not in target_plants:
                target_plants.append(p)

    target_bullets = [
        "bullet/prefabs/bullet_pea",
        "bullet/prefabs/bullet_pea2",
        "bullet/prefabs/bullet_cherry",
        "bullet/prefabs/bullet_pea_bombcherry",
        "bullet/prefabs/bullet_nut",
        "bullet/prefabs/bullet_normalsun",
    ]
    target_zombies = [
        "zombies/_prefab/normalzombie",
        "zombies/_prefab/flagzombie",
        "zombies/_prefab/conezombie",
        "zombies/_prefab/bucketzombie",
        "zombies/_prefab/polevaulterzombie",
        "zombies/_prefab/paperzombie",
        "zombies/_prefab/peashooterzombie",
        "zombies/_prefab/cherryshooterzombie",
        "zombies/_prefab/wallnutzombie",
        "zombies/_prefab/cherrynutzombie",
    ]
    # Also pick key particle prefabs!
    target_particles = [
        p for p in all_particles
        if p in rm_go_map and any(k in p for k in ["mix", "fus", "bombcloud", "potaoexplode", "peasplat", "cherrysplat", "cherrynutpartical", "potatorise", "dirt", "glow", "star", "flash"])
    ]
    # Limit bombcloud variants to the core ones
    core_particles = []
    for p in target_particles:
        base = p.split("/")[-1]
        if base in ("bombcloud", "bombcloud_sun", "bombcloud_white", "bombcloudsmall", "cherrynutpartical", "cherrysplat", "peasplat", "potaoexplode", "potatorise", "dirt", "dirtsplat", "protalglow") or "mix" in base or "fus" in base or "flash" in base or "glow" in base:
            core_particles.append(p)

    deep_plants = {}
    for p in target_plants:
        if p in rm_go_map:
            tsf, pid = rm_go_map[p]
            deep_plants[p] = analyze_prefab(tsf, pid)

    deep_bullets = {}
    for p in target_bullets:
        if p in rm_go_map:
            tsf, pid = rm_go_map[p]
            deep_bullets[p] = analyze_prefab(tsf, pid)

    deep_zombies = {}
    for p in target_zombies:
        if p in rm_go_map:
            tsf, pid = rm_go_map[p]
            deep_zombies[p] = analyze_prefab(tsf, pid)

    deep_particles = {}
    for p in sorted(set(core_particles)):
        tsf, pid = rm_go_map[p]
        deep_particles[p] = analyze_prefab(tsf, pid)

    # Also dump level0 & level1 full readable trees
    scenes_readable = {}
    for sname in ("level0", "level1"):
        sf = sf_map[sname]
        # Find root transforms (m_Father.m_PathID == 0)
        roots = []
        for pid, obj in sf.objects.items():
            if obj.type.name in ("Transform", "RectTransform"):
                tt = obj.read_typetree()
                if tt.get("m_Father", {}).get("m_PathID", 0) == 0:
                    go_pid = tt.get("m_GameObject", {}).get("m_PathID")
                    if go_pid:
                        roots.append(go_pid)
        scenes_readable[sname] = [analyze_prefab(sf, rpid) for rpid in roots]

    with open(os.path.join(RAW, "deep_plants_anims_colliders.json"), "w", encoding="utf-8") as fp:
        json.dump(deep_plants, fp, indent=2, ensure_ascii=False)
    with open(os.path.join(RAW, "deep_bullets_colliders.json"), "w", encoding="utf-8") as fp:
        json.dump(deep_bullets, fp, indent=2, ensure_ascii=False)
    with open(os.path.join(RAW, "deep_zombies_anims_colliders.json"), "w", encoding="utf-8") as fp:
        json.dump(deep_zombies, fp, indent=2, ensure_ascii=False)
    with open(os.path.join(RAW, "deep_particles_vfx.json"), "w", encoding="utf-8") as fp:
        json.dump(deep_particles, fp, indent=2, ensure_ascii=False)
    with open(os.path.join(RAW, "scenes_readable.json"), "w", encoding="utf-8") as fp:
        json.dump(scenes_readable, fp, indent=2, ensure_ascii=False)

    print(f"\nSaved deep_plants ({len(deep_plants)}), deep_bullets ({len(deep_bullets)}), deep_zombies ({len(deep_zombies)}), deep_particles ({len(deep_particles)})")

if __name__ == "__main__":
    main()
