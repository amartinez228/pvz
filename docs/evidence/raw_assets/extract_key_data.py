"""Extract key TextAssets and inspect data/plants, data/zombies, leveldata, backgrounds, and scenes."""
import json
import os
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
OUT_DIR = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def main():
    env = UnityPy.load(GAME_DATA)

    # Index objects by (sf_name, path_id)
    sf_map = {}
    for fname, fobj in env.files.items():
        if hasattr(fobj, "files"):
            for subname, subobj in fobj.files.items():
                if hasattr(subobj, "objects"):
                    sf_map[subname] = subobj

    res_sf = sf_map["resources.assets"]
    ggm_sf = sf_map["globalgamemanagers"]
    ggma_sf = sf_map["globalgamemanagers.assets"]

    # 1. Dump key TextAssets
    target_text_pids = {
        4672: "LawnStrings.json",
        4720: "ZombieStrings.json",
        4690: "DetailStrings.json",
        4674: "PlantEvolutionData.json",
        4686: "ShootingAlmanacIndex.json",
        4797: "level1.json",
        4525: "DrawCards.json",
    }
    for pid, outname in target_text_pids.items():
        obj = res_sf.objects.get(pid)
        if obj:
            data = obj.read()
            raw = data.m_Script
            if isinstance(raw, bytes):
                raw = raw.decode("utf-8", errors="replace")
            with open(os.path.join(OUT_DIR, outname), "w", encoding="utf-8") as f:
                f.write(raw)
            print(f"Dumped {outname} (pid={pid}, chars={len(raw)})")

    # 2. Inspect ResourceManager for data/*, leveldata/*, background/*, plants/_mixer*, materials/*, particle/*
    rm_obj = None
    for obj in ggm_sf.objects.values():
        if obj.type.name == "ResourceManager":
            rm_obj = obj
            break
    rm_tree = rm_obj.read_typetree()
    rm_entries = []
    for item in rm_tree.get("m_Container", []):
        if isinstance(item, (list, tuple)):
            rm_entries.append((item[0], item[1]))
        elif isinstance(item, dict):
            rm_entries.append((item["first"], item["second"]))

    # Map externals of globalgamemanagers so we resolve m_FileID properly
    print("\nglobalgamemanagers externals:")
    for idx, ext in enumerate(ggm_sf.externals, start=1):
        print(f"  file_id={idx}: path={ext.path}")

    def resolve_rm_ptr(ptr):
        fid = ptr["m_FileID"]
        pid = ptr["m_PathID"]
        if fid == 0:
            sf = ggm_sf
        else:
            ext_path = ggm_sf.externals[fid - 1].path
            # match by basename or exact name
            sf = sf_map.get(ext_path)
            if sf is None:
                base = os.path.basename(ext_path)
                sf = sf_map.get(base)
        if sf is None:
            return None, None
        return sf, sf.objects.get(pid)

    # Check data/plants, data/zombies, leveldata/*, background/*
    categories = {
        "data_plants": [],
        "data_zombies": [],
        "data_other": [],
        "leveldata_non_explore": [],
        "background_all": [],
        "materials_all": [],
    }
    for path, ptr in rm_entries:
        if path.startswith("data/plants"):
            sf, obj = resolve_rm_ptr(ptr)
            categories["data_plants"].append((path, ptr, sf.name if sf else None, obj.type.name if obj else None))
        elif path.startswith("data/zombies"):
            sf, obj = resolve_rm_ptr(ptr)
            categories["data_zombies"].append((path, ptr, sf.name if sf else None, obj.type.name if obj else None))
        elif path.startswith("data/"):
            sf, obj = resolve_rm_ptr(ptr)
            categories["data_other"].append((path, ptr, sf.name if sf else None, obj.type.name if obj else None))
        elif path.startswith("leveldata/") and not path.startswith("leveldata/explore"):
            sf, obj = resolve_rm_ptr(ptr)
            categories["leveldata_non_explore"].append((path, ptr, sf.name if sf else None, obj.type.name if obj else None))
        elif path.startswith("background/"):
            sf, obj = resolve_rm_ptr(ptr)
            if obj and obj.type.name in ("GameObject", "Sprite", "Prefab", "Texture2D"):
                categories["background_all"].append((path, ptr, sf.name if sf else None, obj.type.name if obj else None))
        elif "material" in path or "shader" in path or "flash" in path or "bright" in path or "glow" in path or "mix" in path and path.startswith("particle"):
            sf, obj = resolve_rm_ptr(ptr)
            categories["materials_all"].append((path, ptr, sf.name if sf else None, obj.type.name if obj else None))

    for k, v in categories.items():
        print(f"\n=== {k} (total {len(v)}) ===")
        for item in v[:25]:
            print(" ", item)

    # Inspect first 5 data/plants and data/zombies MonoBehaviour objects + their MonoScript names!
    def inspect_mb(entries, label, limit=10):
        print(f"\n--- Detailed inspect {label} ---")
        for path, ptr, sfname, tname in entries[:limit]:
            sf, obj = resolve_rm_ptr(ptr)
            if not obj:
                continue
            info = {"path": path, "file": sfname, "path_id": obj.path_id, "type": tname}
            if tname == "MonoBehaviour":
                try:
                    raw_bytes = obj.get_raw_data()
                    info["raw_len"] = len(raw_bytes)
                    # Try reading header (m_GameObject, m_Enabled, m_Script, m_Name)
                    data = obj.read()
                    info["name"] = getattr(data, "m_Name", None)
                    script_ptr = getattr(data, "m_Script", None)
                    if script_ptr:
                        sc = script_ptr.read()
                        info["script_class"] = f"{sc.m_AssemblyName}::{sc.m_Namespace}.{sc.m_ClassName}"
                    # Also try typetree if embedded in serialized file
                    try:
                        tree = obj.read_typetree()
                        info["typetree"] = tree
                    except Exception as te:
                        info["typetree_err"] = str(te)[:120]
                        info["raw_hex_head"] = raw_bytes[:128].hex()
                except Exception as e:
                    info["err"] = str(e)
            print(" ", json.dumps(info, ensure_ascii=False)[:400])

    inspect_mb(categories["data_plants"], "data/plants", 8)
    inspect_mb(categories["data_zombies"], "data/zombies", 8)

    # 3. Inspect level0, level1, PlayerSettings, Physics2DSettings, TimeManager, TagManager
    settings_dump = {}
    for tname in ("PlayerSettings", "Physics2DSettings", "TimeManager", "TagManager", "QualitySettings", "BuildSettings"):
        for obj in ggm_sf.objects.values():
            if obj.type.name == tname:
                try:
                    settings_dump[tname] = obj.read_typetree()
                except Exception as e:
                    settings_dump[tname] = {"error": str(e)}
    with open(os.path.join(OUT_DIR, "unity_project_settings.json"), "w", encoding="utf-8") as f:
        json.dump(settings_dump, f, indent=2, ensure_ascii=False)
    print("\nSaved unity_project_settings.json; keys:", list(settings_dump.keys()))

    # Dump scene hierarchies of level0 and level1
    scenes_dump = {}
    for sname in ("level0", "level1"):
        sf = sf_map[sname]
        objs = []
        for pid, obj in sf.objects.items():
            t = obj.type.name
            entry = {"path_id": pid, "type": t}
            if t in ("GameObject", "Transform", "RectTransform", "Camera", "Grid", "Canvas", "SpriteRenderer", "BoxCollider2D"):
                try:
                    entry["tree"] = obj.read_typetree()
                except Exception as e:
                    entry["err"] = str(e)
            elif t == "MonoBehaviour":
                try:
                    d = obj.read()
                    sc = d.m_Script.read() if getattr(d, "m_Script", None) else None
                    entry["name"] = getattr(d, "m_Name", "")
                    entry["script"] = f"{sc.m_AssemblyName}::{sc.m_Namespace}.{sc.m_ClassName}" if sc else None
                    entry["go_pid"] = d.m_GameObject.path_id if getattr(d, "m_GameObject", None) else None
                except Exception as e:
                    entry["err"] = str(e)
            objs.append(entry)
        scenes_dump[sname] = objs
    with open(os.path.join(OUT_DIR, "scenes_level0_level1.json"), "w", encoding="utf-8") as f:
        json.dump(scenes_dump, f, indent=2, ensure_ascii=False)
    print("Saved scenes_level0_level1.json")

if __name__ == "__main__":
    main()
