"""Extract priority Almanac entries from LawnStrings/ZombieStrings and inspect data/plants & data/zombies MonoBehaviour headers."""
import json
import os
import struct
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
OUT_DIR = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def read_mb_header(raw_bytes):
    """Parse standard Unity 2022.3 MonoBehaviour header:
    PPtr<GameObject> (int32 fileID, int64 pathID) = 12 bytes
    uint8 m_Enabled + 3 pad = 4 bytes
    PPtr<MonoScript> (int32 fileID, int64 pathID) = 12 bytes
    string m_Name (int32 len, bytes, align4)
    """
    go_fid, go_pid = struct.unpack_from("<iq", raw_bytes, 0)
    enabled = raw_bytes[12]
    sc_fid, sc_pid = struct.unpack_from("<iq", raw_bytes, 16)
    name_len = struct.unpack_from("<i", raw_bytes, 28)[0]
    name_bytes = raw_bytes[32:32 + name_len]
    name = name_bytes.decode("utf-8", errors="replace")
    offset = 32 + name_len
    if offset % 4 != 0:
        offset += 4 - (offset % 4)
    payload = raw_bytes[offset:]
    return {
        "go_ptr": (go_fid, go_pid),
        "enabled": enabled,
        "script_ptr": (sc_fid, sc_pid),
        "name": name,
        "payload_offset": offset,
        "payload_len": len(payload),
        "payload_bytes": payload,
    }

def main():
    # 1. Parse LawnStrings.json
    lawn = json.load(open(os.path.join(OUT_DIR, "LawnStrings.json"), encoding="utf-8-sig"))
    plants_list = lawn.get("plants", [])
    print(f"LawnStrings total plant entries: {len(plants_list)}")

    # Print first 35 entries (seedType 0..35) to see exact base plant IDs!
    base_entries = [p for p in plants_list if isinstance(p.get("seedType"), int) and p["seedType"] < 40]
    print("\n=== BASE PLANTS (seedType < 40) ===")
    for p in sorted(base_entries, key=lambda x: x["seedType"]):
        intro_first = p.get("introduce", "").split("\n")[0][:100]
        print(f"  seedType={p['seedType']:4d} name={p.get('name')} | {intro_first}")

    # Find ALL fusion plants whose recipe line mentions combinations of our 5 priority base plants:
    # 豌豆射手 (0), 向日葵 (1), 樱桃炸弹 (2), 坚果 (3), 土豆雷 (4)
    base5_names = ["豌豆射手", "向日葵", "樱桃炸弹", "坚果", "土豆雷"]
    # Also collect all entries where 配方: contains ONLY items from base5_names (or any two of them)
    import re
    fusions_of_base5 = []
    for p in plants_list:
        intro = p.get("introduce", "")
        st = p.get("seedType")
        # Extract 配方 line
        m = re.search(r"配方[：:]([^\n]+)", intro)
        recipe_line = m.group(1).strip() if m else ""
        # Strip rich text tags
        recipe_clean = re.sub(r"<[^>]+>", "", recipe_line)
        if recipe_clean:
            parts = [x.strip() for x in re.split(r"[+＋]", recipe_clean) if x.strip()]
            # Exact 2-plant fusion where BOTH parts are in base5_names (allowing "坚果墙" or "坚果")
            def is_base5(tok):
                return tok in ("豌豆射手", "向日葵", "樱桃炸弹", "坚果", "坚果墙", "土豆雷")
            if len(parts) >= 2 and all(is_base5(tok) for tok in parts):
                fusions_of_base5.append({
                    "seedType": st,
                    "name": p.get("name"),
                    "recipe_raw": recipe_clean,
                    "parts": parts,
                    "introduce": intro,
                    "info": p.get("info"),
                    "cost": p.get("cost"),
                })

    print(f"\n=== PURE BASE-5 FUSIONS IN LAWNSTRINGS (count={len(fusions_of_base5)}) ===")
    for f in sorted(fusions_of_base5, key=lambda x: x["seedType"]):
        print(f"  seedType={f['seedType']:4d} name={f['name']} | recipe={f['recipe_raw']} | cost={f.get('cost')}")

    # Dump full details of base5 + all pure base-5 fusions
    priority_plants_dump = {
        "source": "data.unity3d -> resources.assets -> TextAsset 'LawnStrings' (path_id=4672)",
        "base_5": [p for p in plants_list if p.get("seedType") in (0, 1, 2, 3, 4)],
        "pure_base_5_fusions": fusions_of_base5,
        "base_0_to_35_index": [{"seedType": p.get("seedType"), "name": p.get("name")} for p in sorted(base_entries, key=lambda x: x["seedType"])],
    }
    with open(os.path.join(OUT_DIR, "almanac_priority_plants.json"), "w", encoding="utf-8") as fp:
        json.dump(priority_plants_dump, fp, indent=2, ensure_ascii=False)

    # 2. Parse ZombieStrings.json
    zdata = json.load(open(os.path.join(OUT_DIR, "ZombieStrings.json"), encoding="utf-8-sig"))
    zlist = zdata.get("zombies", [])
    print(f"\nZombieStrings total entries: {len(zlist)}")
    early_zombies = []
    for z in sorted(zlist, key=lambda x: x.get("theZombieType", 9999)):
        zt = z.get("theZombieType")
        if zt is not None and (zt <= 25 or any(k in z.get("name", "") for k in ["豌豆", "坚果", "樱桃", "向日葵", "土豆", "路障", "铁桶", "旗帜", "普通", "读报", "撑杆"])):
            early_zombies.append(z)
    print("\n=== EARLY / HYBRID ZOMBIES (first 40) ===")
    for z in early_zombies[:40]:
        intro_first = z.get("introduce", "").split("\n")[0][:100]
        print(f"  type={z.get('theZombieType'):4d} name={z.get('name')} | {intro_first}")
    with open(os.path.join(OUT_DIR, "almanac_priority_zombies.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "source": "data.unity3d -> resources.assets -> TextAsset 'ZombieStrings' (path_id=4720)",
            "total_zombies": len(zlist),
            "early_and_base5_hybrids": early_zombies,
        }, fp, indent=2, ensure_ascii=False)

    # 3. Inspect MonoBehaviour ScriptableObjects under data/plants and data/zombies
    env = UnityPy.load(GAME_DATA)
    sf_map = {}
    for fname, fobj in env.files.items():
        if hasattr(fobj, "files"):
            for subname, subobj in fobj.files.items():
                if hasattr(subobj, "objects"):
                    sf_map[subname] = subobj

    res_sf = sf_map["resources.assets"]
    ggm_sf = sf_map["globalgamemanagers"]

    def resolve_sf_ext(sf, fid):
        if fid == 0:
            return sf
        ext_path = sf.externals[fid - 1].path
        return sf_map.get(ext_path) or sf_map.get(os.path.basename(ext_path))

    def resolve_script(sf, sc_ptr):
        sc_sf = resolve_sf_ext(sf, sc_ptr[0])
        if sc_sf is None:
            return f"unresolved_fid={sc_ptr[0]}_pid={sc_ptr[1]}"
        sc_obj = sc_sf.objects.get(sc_ptr[1])
        if sc_obj is None:
            return f"missing_pid={sc_ptr[1]}"
        t = sc_obj.read_typetree()
        return f"{t.get('m_AssemblyName')}::{t.get('m_Namespace')}.{t.get('m_ClassName')}"

    rm_obj = next(o for o in ggm_sf.objects.values() if o.type.name == "ResourceManager")
    rm_tree = rm_obj.read_typetree()
    rm_entries = [(i["first"], i["second"]) if isinstance(i, dict) else (i[0], i[1]) for i in rm_tree["m_Container"]]

    plant_so_scripts = set()
    zombie_so_scripts = set()
    sample_plant_sos = []
    sample_zombie_sos = []

    target_plant_names = {
        "peashooter", "sunflower", "cherrybomb", "wallnut", "potatomine",
        "peanut", "sunpea", "cherrypea", "sunnut", "cherrynut", "potatonut",
        "doublepea", "twinsunflower", "sunbomb", "peamine", "sunmine", "cherrymine",
        "explosivenut", "peashootersun", "sunpeashooter", "peawalnut", "peawallnut",
        "smallcherry", "supercherryshooter", "doublecherry", "sunwallnut",
        "potatowallnut", "cherrywallnut", "peapotato", "sunpotato", "cherrypotato"
    }
    target_zombie_names = {
        "zombie", "normalzombie", "flagzombie", "coneheadzombie", "conezombie",
        "bucketzombie", "bucketheadzombie", "peazombie", "peashooterzombie",
        "wallnutzombie", "nutzombie", "cherrynutzombie", "bucketnutzombie",
        "polevaulterzombie", "paperzombie", "newspaperzombie"
    }

    all_plant_data_paths = []
    all_zombie_data_paths = []

    for path, ptr in rm_entries:
        if path.startswith("data/plants/"):
            base = path.split("/")[-1]
            all_plant_data_paths.append((base, ptr["m_PathID"]))
            obj = res_sf.objects.get(ptr["m_PathID"])
            if obj and obj.type.name == "MonoBehaviour":
                hdr = read_mb_header(obj.get_raw_data())
                sc = resolve_script(res_sf, hdr["script_ptr"])
                plant_so_scripts.add(sc)
                if base in target_plant_names or any(k in base for k in ["pea", "sun", "nut", "cherry", "potato"]) and len(base) <= 14:
                    sample_plant_sos.append({
                        "rm_path": path,
                        "path_id": obj.path_id,
                        "name": hdr["name"],
                        "script": sc,
                        "payload_len": hdr["payload_len"],
                        "payload_hex": hdr["payload_bytes"].hex(),
                    })
        elif path.startswith("data/zombies/"):
            base = path.split("/")[-1]
            all_zombie_data_paths.append((base, ptr["m_PathID"]))
            obj = res_sf.objects.get(ptr["m_PathID"])
            if obj and obj.type.name == "MonoBehaviour":
                hdr = read_mb_header(obj.get_raw_data())
                sc = resolve_script(res_sf, hdr["script_ptr"])
                zombie_so_scripts.add(sc)
                if base in target_zombie_names or any(k in base for k in ["zombie", "cone", "bucket", "flag", "nut", "pea", "paper", "pole"]) and len(base) <= 18:
                    sample_zombie_sos.append({
                        "rm_path": path,
                        "path_id": obj.path_id,
                        "name": hdr["name"],
                        "script": sc,
                        "payload_len": hdr["payload_len"],
                        "payload_hex": hdr["payload_bytes"].hex(),
                    })

    print("\nUnique MonoScript classes for data/plants/*:", plant_so_scripts)
    print("Unique MonoScript classes for data/zombies/*:", zombie_so_scripts)
    print(f"Matched sample plant SOs: {len(sample_plant_sos)}, zombie SOs: {len(sample_zombie_sos)}")
    for s in sample_plant_sos[:15]:
        print(f"  PLANT SO: {s['rm_path']} (pid={s['path_id']}) script={s['script']} payload_len={s['payload_len']}")
    for s in sample_zombie_sos[:15]:
        print(f"  ZOMBIE SO: {s['rm_path']} (pid={s['path_id']}) script={s['script']} payload_len={s['payload_len']}")

    with open(os.path.join(OUT_DIR, "scriptable_objects_raw.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "plant_so_scripts": sorted(plant_so_scripts),
            "zombie_so_scripts": sorted(zombie_so_scripts),
            "sample_plants": sample_plant_sos,
            "sample_zombies": sample_zombie_sos,
            "all_plant_data_count": len(all_plant_data_paths),
            "all_zombie_data_count": len(all_zombie_data_paths),
        }, fp, indent=2, ensure_ascii=False)

if __name__ == "__main__":
    main()
