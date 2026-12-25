"""Final targeted verification: NutShooterPrefab (Pea-Nut), PotaoExplode anim, items/sun/sun, GridXY material, and TextAsset wave scan."""
import json
import os
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def unwrap(x):
    return x["data"] if isinstance(x, dict) and "data" in x else x

def main():
    env = UnityPy.load(GAME_DATA)
    sf_map = {}
    for fname, fobj in env.files.items():
        if hasattr(fobj, "files"):
            for subname, subobj in fobj.files.items():
                if hasattr(subobj, "objects"):
                    sf_map[subname] = subobj
    sf = sf_map["resources.assets"]

    def dump_ctrl(pid):
        t = sf.objects[pid].read_typetree()
        clips = []
        for cp in t.get("m_AnimationClips", []):
            co = sf.objects.get(cp["m_PathID"])
            ct = co.read_typetree()
            m = ct["m_MuscleClip"]
            evs = [{"func": e["functionName"], "time": round(e["time"], 6)} for e in ct.get("m_Events", [])]
            clips.append({
                "name": ct["m_Name"],
                "pid": co.path_id,
                "dur": round(m["m_StopTime"] - m["m_StartTime"], 6),
                "fps": ct["m_SampleRate"],
                "loop": m["m_LoopTime"],
                "events": evs,
            })
        tos = {int(k): v for k, v in t.get("m_TOS", [])}
        res = {"name": t["m_Name"], "pid": pid, "states": []}
        sm_arr = [unwrap(x) for x in t["m_Controller"]["m_StateMachineArray"]]
        for li, ly_r in enumerate(t["m_Controller"]["m_LayerArray"]):
            ly = unwrap(ly_r)
            sm = sm_arr[ly.get("m_StateMachineIndex", li)]
            for st_r in sm.get("m_StateConstantArray", []):
                st = unwrap(st_r)
                nm = tos.get(st["m_NameID"], str(st["m_NameID"]))
                spd = round(st["m_Speed"], 6)
                for bt_r in st.get("m_BlendTreeConstantArray", []):
                    for nd_r in unwrap(bt_r).get("m_NodeArray", []):
                        cid = unwrap(nd_r).get("m_ClipID", -1)
                        if 0 <= cid < len(clips):
                            c = clips[cid]
                            res["states"].append({
                                "layer": li,
                                "state": nm,
                                "speed": spd,
                                "clip": c["name"],
                                "clip_pid": c["pid"],
                                "raw_dur": c["dur"],
                                "eff_dur": round(c["dur"] / spd, 6) if spd else None,
                                "fps": c["fps"],
                                "loop": c["loop"],
                                "events": [{"func": e["func"], "raw_t": e["time"], "eff_t": round(e["time"] / spd, 6) if spd else None} for e in c["events"]],
                            })
        return res

    nut_ctrl = dump_ctrl(8420)
    pot_exp_ctrl = dump_ctrl(7936)
    print("NutShooterPrefab Animator (pid=8420):", json.dumps(nut_ctrl, indent=2))
    print("PotaoExplode Animator (pid=7936):", json.dumps(pot_exp_ctrl, indent=2))

    # NutShooterPrefab (pid=46931) colliders & Shoot point
    nut_info = {"pid": 46931, "colliders": [], "children": []}
    go = sf.objects[46931].read_typetree()
    for c in go["m_Component"]:
        co = sf.objects.get(c["component"]["m_PathID"])
        if not co:
            continue
        if co.type.name == "Transform":
            tt = co.read_typetree()
            nut_info["scale"] = tt["m_LocalScale"]
            for ch in tt["m_Children"]:
                ch_tr = sf.objects[ch["m_PathID"]].read_typetree()
                ch_go = sf.objects[ch_tr["m_GameObject"]["m_PathID"]].read_typetree()
                if any(k in ch_go["m_Name"].lower() for k in ["shoot", "shadow", "head"]):
                    nut_info["children"].append({"name": ch_go["m_Name"], "pid": ch_tr["m_GameObject"]["m_PathID"], "pos": ch_tr["m_LocalPosition"]})
        elif co.type.name == "BoxCollider2D":
            bt = co.read_typetree()
            nut_info["colliders"].append({"pid": co.path_id, "off": bt["m_Offset"], "size": bt["m_Size"], "trig": bt["m_IsTrigger"]})
    print("NutShooterPrefab geometry:", json.dumps(nut_info, indent=2))

    # items/sun/sun (pid=63028) hierarchy
    def walk_simple(pid, depth=0):
        o = sf.objects[pid].read_typetree()
        node = {"name": o["m_Name"], "pid": pid, "comps": [], "children": []}
        for c in o["m_Component"]:
            co = sf.objects.get(c["component"]["m_PathID"])
            if not co:
                continue
            if co.type.name == "Transform":
                tt = co.read_typetree()
                node["pos"] = tt["m_LocalPosition"]
                node["scale"] = tt["m_LocalScale"]
                if depth < 4:
                    for ch in tt["m_Children"]:
                        ch_tr = sf.objects[ch["m_PathID"]].read_typetree()
                        node["children"].append(walk_simple(ch_tr["m_GameObject"]["m_PathID"], depth + 1))
            elif co.type.name in ("CircleCollider2D", "BoxCollider2D"):
                bt = co.read_typetree()
                node["comps"].append({"type": co.type.name, "pid": co.path_id, "off": bt.get("m_Offset"), "size": bt.get("m_Size"), "r": bt.get("m_Radius")})
            elif co.type.name == "Animator":
                cp = co.read_typetree()["m_Controller"]["m_PathID"]
                node["comps"].append({"type": "Animator", "ctrl_pid": cp, "ctrl": dump_ctrl(cp) if cp else None})
            elif co.type.name == "SpriteRenderer":
                st = co.read_typetree()
                sp_pid = st["m_Sprite"]["m_PathID"]
                sp_ppu = sf.objects[sp_pid].read_typetree()["m_PixelsToUnits"] if sp_pid in sf.objects else None
                node["comps"].append({"type": "SpriteRenderer", "ppu": sp_ppu, "mats": [m["m_PathID"] for m in st.get("m_Materials", [])]})
        return node

    sun_tree = walk_simple(63028)
    print("items/sun/sun:", json.dumps(sun_tree, indent=2))

    # Check ALL Materials using NewPVZ/GridXY (shader pid=4481)
    gridxy_mats = []
    for pid, obj in sf.objects.items():
        if obj.type.name == "Material":
            mt = obj.read_typetree()
            if mt.get("m_Shader", {}).get("m_PathID") == 4481:
                gridxy_mats.append({"pid": pid, "name": mt.get("m_Name"), "saved_props": mt.get("m_SavedProperties")})
    print("GridXY materials:", json.dumps(gridxy_mats, indent=2))

    # Check ALL 323 TextAssets for any wave/adventure/level<20 entries
    ta = json.load(open(os.path.join(RAW, "text_assets_index.json"), encoding="utf-8"))
    adv_hits = [x for x in ta if any(k in x.get("name", "").lower() for k in ["adv", "wave", "mix", "recipe", "plant", "zombie", "lawn", "level1", "level2", "level3", "level4", "level5"]) and not x.get("name", "").startswith("level11") and not x.get("name", "").startswith("level12") and not x.get("name", "").startswith("level13") and not x.get("name", "").startswith("level14") and not x.get("name", "").startswith("level15")]
    print(f"Filtered TextAsset hits ({len(adv_hits)}):", [(x["name"], x["path_id"], x["size_bytes"]) for x in adv_hits])

    with open(os.path.join(RAW, "final_details_verification.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "nut_shooter_anim": nut_ctrl,
            "potao_explode_anim": pot_exp_ctrl,
            "nut_shooter_geom": nut_info,
            "sun_prefab": sun_tree,
            "gridxy_materials": gridxy_mats,
            "filtered_text_assets": [(x["name"], x["path_id"], x["size_bytes"]) for x in adv_hits],
        }, fp, indent=2, ensure_ascii=False)

if __name__ == "__main__":
    main()
