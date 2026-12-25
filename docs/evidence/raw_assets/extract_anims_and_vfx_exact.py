"""Extract exact AnimatorController states, state speeds, AnimationClip durations/sampleRates/loops/events,
PeaNut prefab, Sun prefab, CanvasScaler settings, and Fusion/Explosion ParticleSystem parameters."""
import json
import os
import struct
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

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

    def unwrap(x):
        return x["data"] if isinstance(x, dict) and "data" in x else x

    def inspect_ctrl_full(ctrl_pid):
        obj = res_sf.objects.get(ctrl_pid)
        if not obj:
            return None
        t = obj.read_typetree()
        clips = []
        for idx, cp in enumerate(t.get("m_AnimationClips", [])):
            csf, cobj = get_obj(res_sf, cp)
            if cobj:
                c = summarize_clip(csf, cobj)
                c["clip_idx"] = idx
                clips.append(c)
        tos = {int(k): v for k, v in t.get("m_TOS", [])}
        layers = []
        ctrl_d = t.get("m_Controller", {})
        sm_arr = [unwrap(x) for x in ctrl_d.get("m_StateMachineArray", [])]
        layer_arr = [unwrap(x) for x in ctrl_d.get("m_LayerArray", [])]
        for l_idx, ly in enumerate(layer_arr):
            sm_idx = ly.get("m_StateMachineIndex", l_idx)
            ly_name = tos.get(ly.get("m_Binding"), f"Layer{l_idx}")
            sm = sm_arr[sm_idx] if sm_idx < len(sm_arr) else {}
            states = []
            for s_idx, st_raw in enumerate(sm.get("m_StateConstantArray", [])):
                st = unwrap(st_raw)
                st_name = tos.get(st.get("m_NameID")) or tos.get(st.get("m_PathID")) or tos.get(st.get("m_FullPathID")) or str(st.get("m_NameID"))
                clip_idxs = []
                for bt_raw in st.get("m_BlendTreeConstantArray", []):
                    bt = unwrap(bt_raw)
                    for nd_raw in bt.get("m_NodeArray", []):
                        nd = unwrap(nd_raw)
                        cid = nd.get("m_ClipID")
                        if cid is not None and cid != 4294967295 and cid >= 0:
                            clip_idxs.append(cid)
                spd = round(st.get("m_Speed", 1.0), 6)
                spd_param = tos.get(st.get("m_SpeedParamID")) if st.get("m_SpeedParamActive") else None
                mapped_clips = []
                for ci in clip_idxs:
                    if 0 <= ci < len(clips):
                        c = clips[ci]
                        eff_dur = round(c["duration_sec"] / spd, 6) if spd else None
                        eff_ev = [
                            {
                                "func": e["functionName"],
                                "clip_time": e["time"],
                                "eff_time": round(e["time"] / spd, 6) if spd else None,
                                "str": e["stringParam"],
                                "int": e["intParam"],
                            }
                            for e in c["events"]
                        ]
                        mapped_clips.append({
                            "clip_idx": ci,
                            "clip_name": c["name"],
                            "clip_pid": c["path_id"],
                            "raw_dur": c["duration_sec"],
                            "eff_dur": eff_dur,
                            "fps": c["sample_rate"],
                            "loop_time": c["loop_time"],
                            "events": eff_ev,
                        })
                states.append({
                    "state_idx": s_idx,
                    "is_default": (s_idx == sm.get("m_DefaultState", 0)),
                    "state_name": st_name,
                    "speed": spd,
                    "speed_param": spd_param,
                    "loop": st.get("m_Loop"),
                    "clips": mapped_clips,
                })
            layers.append({
                "layer_idx": l_idx,
                "layer_name": ly_name,
                "default_weight": ly.get("m_DefaultWeight"),
                "states": states,
            })
        return {
            "controller_name": t.get("m_Name"),
            "controller_pid": ctrl_pid,
            "layers": layers,
            "all_clips": clips,
        }

    # Find PeaNut prefab in RM (also check plants/_mixer/nut* or plants/peashooter/*nut* or plants/wallnut/*pea*)
    rm_obj = next(o for o in ggm_sf.objects.values() if o.type.name == "ResourceManager")
    rm_tree = rm_obj.read_typetree()
    rm_entries = [(i["first"], i["second"]) if isinstance(i, dict) else (i[0], i[1]) for i in rm_tree["m_Container"]]

    rm_go = {}
    for p, ptr in rm_entries:
        tsf, obj = get_obj(ggm_sf, ptr)
        if obj and obj.type.name == "GameObject":
            rm_go[p] = (tsf, obj.path_id)

    peanut_candidates = [p for p in sorted(rm_go) if ("peanut" in p or "peawallnut" in p or "nutpea" in p or "nutshooter" in p) and "zombie" not in p]
    print("\nPeaNut prefab candidates:", peanut_candidates)

    # Find AnimatorController PIDs of PeaNut and all key entities
    def find_anim_pids_in_go(sf, go_pid, depth=0):
        out = []
        if depth > 6:
            return out
        obj = sf.objects.get(go_pid)
        if not obj or obj.type.name != "GameObject":
            return out
        t = obj.read_typetree()
        for c in t.get("m_Component", []):
            csf, cobj = get_obj(sf, c.get("component") if isinstance(c, dict) else c)
            if not cobj:
                continue
            if cobj.type.name == "Animator":
                at = cobj.read_typetree()
                cp = at.get("m_Controller", {})
                if cp.get("m_PathID"):
                    out.append((t.get("m_Name"), cp.get("m_PathID")))
            elif cobj.type.name in ("Transform", "RectTransform"):
                tt = cobj.read_typetree()
                for ch in tt.get("m_Children", []):
                    chsf, chtr = get_obj(csf, ch)
                    if chtr:
                        gp = chtr.read_typetree().get("m_GameObject")
                        if gp:
                            out.extend(find_anim_pids_in_go(chsf, gp["m_PathID"], depth + 1))
        return out

    peanut_ctrl_pids = []
    for cand in peanut_candidates:
        tsf, pid = rm_go[cand]
        anims = find_anim_pids_in_go(tsf, pid)
        print(f"  {cand} (pid={pid}) -> animators={anims}")
        peanut_ctrl_pids.extend([a[1] for a in anims])

    target_controllers = {
        "Peashooter": 8139,
        "SunFlower": 8280,
        "WallNut": 8382,
        "PotatoMine": 8169,
        "CherryBomb": 8003,
        "PeaSunFlower": 8426,
        "CherryShooter": 8393,
        "SuperCherryShooter": 8439,
        "SunBomb": 8435,
        "CherryNut": 8392,
        "SunNut": 8438,
        "PeaMine": 8423,
        "SunMine": 8437,
        "PotatoNut": 8428,
        "CherryMine": 8159,
        "NormalZombie": 8571,
        "FlagZombie": 8573,
        "PeaShooterZombie": 8555,
        "WallNutZombie": 8554,
        "CherryNutZombie": 8549,
        "PolevaulterZombie": 8623,
        "PaperZombie": 8545,
    }
    if peanut_ctrl_pids:
        target_controllers["PeaNut"] = peanut_ctrl_pids[0]

    anim_report = {}
    for label, cpid in target_controllers.items():
        info = inspect_ctrl_full(cpid)
        anim_report[label] = info
        print(f"\n=== ANIMATOR: {label} (ctrl={info['controller_name']}, pid={cpid}) ===")
        for ly in info["layers"]:
            for st in ly["states"]:
                for cl in st["clips"]:
                    evs = ", ".join(f"{e['func']}@{e['clip_time']}s(eff={e['eff_time']}s)" for e in cl["events"])
                    print(f"  L{ly['layer_idx']} {st['state_name']:22s} {'[DEF]' if st['is_default'] else '     '} spd={st['speed']:4.2f} param={str(st['speed_param']):10s} | clip={cl['clip_name']:24s} (pid={cl['clip_pid']:5d}) raw={cl['raw_dur']:6.4f}s eff={cl['eff_dur']:6.4f}s fps={cl['fps']:4.1f} loop={cl['loop_time']} events=[{evs}]")

    with open(os.path.join(RAW, "exact_animations_report.json"), "w", encoding="utf-8") as fp:
        json.dump(anim_report, fp, indent=2, ensure_ascii=False)

    # Inspect Fusion / Explosion / Splat ParticleSystems!
    ps_targets = [
        "particle/prefabs/bombcloud",
        "particle/prefabs/bombcloud_white",
        "particle/prefabs/whitebombcloud",
        "particle/prefabs/bombcloud_sun",
        "particle/prefabs/sunbombcloud",
        "particle/prefabs/bombcloud_vision_glow",
        "particle/prefabs/bombcloud_vision_light",
        "particle/prefabs/potaoexplode",
        "particle/prefabs/potatorise",
        "particle/prefabs/peasplat",
        "particle/prefabs/cherrysplat",
        "particle/prefabs/splat_sun",
        "particle/prefabs/splat_white",
        "particle/prefabs/splat_white_big",
        "particle/prefabs/cherrynutpartical",
        "particle/prefabs/nutpartical",
        "particle/prefabs/star",
        "particle/prefabs/starsplat",
        "particle/prefabs/dirt",
        "particle/prefabs/dirtsplat",
        "particle/prefabs/health",
    ]
    vfx_report = {}
    print("\n=== KEY PARTICLE / VFX PREFABS ===")
    for p in ps_targets:
        if p not in rm_go:
            continue
        tsf, gpid = rm_go[p]
        # Walk GO and collect ParticleSystem + ParticleSystemRenderer + Animator
        ps_list = []
        mats = []
        anims = []
        def walk_ps(sf, pid, prefix="", depth=0):
            if depth > 6:
                return
            o = sf.objects.get(pid)
            if not o or o.type.name != "GameObject":
                return
            gt = o.read_typetree()
            nm = f"{prefix}/{gt['m_Name']}" if prefix else gt["m_Name"]
            for c in gt.get("m_Component", []):
                csf, co = get_obj(sf, c.get("component") if isinstance(c, dict) else c)
                if not co:
                    continue
                if co.type.name == "ParticleSystem":
                    pt = co.read_typetree()
                    im = pt.get("InitialModule", {})
                    em = pt.get("EmissionModule", {})
                    sh = pt.get("ShapeModule", {})
                    ps_list.append({
                        "node": nm,
                        "pid": co.path_id,
                        "length_sec": round(pt.get("lengthInSec", 0), 4),
                        "sim_speed": round(pt.get("simulationSpeed", 1), 4),
                        "looping": pt.get("looping"),
                        "max_particles": im.get("maxNumParticles"),
                        "start_lifetime_scalar": im.get("startLifetime", {}).get("scalar"),
                        "start_lifetime_min": im.get("startLifetime", {}).get("minScalar"),
                        "start_speed_scalar": im.get("startSpeed", {}).get("scalar"),
                        "start_size_scalar": im.get("startSize", {}).get("scalar"),
                        "rate_over_time": em.get("rateOverTime", {}).get("scalar"),
                        "burst_count": len(em.get("m_Bursts", [])),
                        "bursts_summary": [{"time": b.get("time"), "count": b.get("countCurve", {}).get("scalar")} for b in em.get("m_Bursts", [])],
                        "shape_type": sh.get("type"),
                        "shape_radius": sh.get("radius", {}).get("value") if isinstance(sh.get("radius"), dict) else sh.get("radius"),
                    })
                elif co.type.name == "ParticleSystemRenderer":
                    prt = co.read_typetree()
                    for mp in prt.get("m_Materials", []):
                        msf, mo = get_obj(csf, mp)
                        if mo:
                            mats.append(f"{mo.read_typetree().get('m_Name')} (pid={mo.path_id})")
                elif co.type.name == "Animator":
                    at = co.read_typetree()
                    cp = at.get("m_Controller", {})
                    if cp.get("m_PathID"):
                        anims.append(cp.get("m_PathID"))
                elif co.type.name == "Transform":
                    tt = co.read_typetree()
                    for ch in tt.get("m_Children", []):
                        chsf, chtr = get_obj(csf, ch)
                        if chtr:
                            gp = chtr.read_typetree().get("m_GameObject")
                            if gp:
                                walk_ps(chsf, gp["m_PathID"], nm, depth + 1)
        walk_ps(tsf, gpid)
        vfx_report[p] = {"root_pid": gpid, "particle_systems": ps_list, "materials": sorted(set(mats)), "animator_pids": anims}
        print(f"  [{p}] pid={gpid} ps_count={len(ps_list)} mats={sorted(set(mats))} anims={anims}")
        for ps in ps_list[:3]:
            print(f"    PS {ps['node']}: dur={ps['length_sec']}s loop={ps['looping']} life={ps['start_lifetime_scalar']} spd={ps['start_speed_scalar']} size={ps['start_size_scalar']} rate={ps['rate_over_time']} bursts={ps['bursts_summary']}")

    with open(os.path.join(RAW, "exact_vfx_particles_report.json"), "w", encoding="utf-8") as fp:
        json.dump(vfx_report, fp, indent=2, ensure_ascii=False)

    # Also inspect items/sun/sun & mower/lawn/lawnmowerprefab & gameentity/plant/_prefabs/peanut colliders & transforms
    extra_prefabs = {}
    for ep in ["items/sun/sun", "mower/lawn/lawnmowerprefab"] + peanut_candidates[:2]:
        if ep in rm_go:
            tsf, gpid = rm_go[ep]
            o = tsf.objects[gpid].read_typetree()
            cols = []
            tr_info = None
            for c in o.get("m_Component", []):
                csf, co = get_obj(tsf, c.get("component") if isinstance(c, dict) else c)
                if not co:
                    continue
                if co.type.name == "Transform":
                    tt = co.read_typetree()
                    tr_info = {"pos": tt.get("m_LocalPosition"), "scale": tt.get("m_LocalScale")}
                elif co.type.name in ("BoxCollider2D", "CircleCollider2D"):
                    bt = co.read_typetree()
                    cols.append({"type": co.type.name, "pid": co.path_id, "offset": bt.get("m_Offset"), "size": bt.get("m_Size"), "radius": bt.get("m_Radius"), "trig": bt.get("m_IsTrigger")})
            extra_prefabs[ep] = {"pid": gpid, "transform": tr_info, "colliders": cols}
            print(f"\nEXTRA PREFAB [{ep}] pid={gpid}: tr={tr_info} cols={cols}")

    # Inspect CanvasScaler bytes in level0 & level1 (UnityEngine.UI.CanvasScaler fields!)
    # Standard CanvasScaler fields: m_UiScaleMode (int), m_ReferencePixelsPerUnit (f32), m_ScaleFactor (f32),
    # m_ReferenceResolution (f32 x, f32 y), m_ScreenMatchMode (int), m_MatchWidthOrHeight (f32), m_PhysicalUnit (int), m_FallbackScreenDPI (f32), m_DefaultSpriteDPI (f32), m_DynamicPixelsPerUnit (f32), m_PresetInfoIsWorld (bool)
    print("\n=== CANVASSCALER IN LEVEL0 & LEVEL1 ===")
    cs_dump = {}
    for sname in ("level0", "level1"):
        sf = sf_map[sname]
        for pid, obj in sf.objects.items():
            if obj.type.name == "MonoBehaviour":
                raw = obj.get_raw_data()
                sc_fid, sc_pid = struct.unpack_from("<iq", raw, 16)
                sc_sf = resolve_ext(sf, sc_fid)
                if sc_sf and sc_pid in sc_sf.objects:
                    cl = sc_sf.objects[sc_pid].read_typetree().get("m_ClassName")
                    if cl == "CanvasScaler":
                        # Parse after m_Name
                        nlen = struct.unpack_from("<i", raw, 28)[0]
                        off = 32 + nlen
                        if off % 4:
                            off += 4 - (off % 4)
                        vals = struct.unpack_from("<iffffififff", raw, off)
                        cs_info = {
                            "scene": sname,
                            "pid": pid,
                            "uiScaleMode": vals[0],  # 0=ConstantPixelSize, 1=ScaleWithScreenSize, 2=ConstantPhysicalSize
                            "referencePixelsPerUnit": vals[1],
                            "scaleFactor": vals[2],
                            "referenceResolution": [vals[3], vals[4]],
                            "screenMatchMode": vals[5],
                            "matchWidthOrHeight": vals[6],
                        }
                        cs_dump[f"{sname}_pid{pid}"] = cs_info
                        print(" ", cs_info)
    with open(os.path.join(RAW, "extra_prefabs_and_canvas.json"), "w", encoding="utf-8") as fp:
        json.dump({"extra_prefabs": extra_prefabs, "canvas_scalers": cs_dump}, fp, indent=2, ensure_ascii=False)

if __name__ == "__main__":
    main()
