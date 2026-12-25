"""Inspect extracted grid, backgrounds, cameras, project settings, prefabs, animations, and shaders/materials."""
import json
import os
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def main():
    # 1. Print Unity Project Settings summary (PlayerSettings, TimeManager, Physics2DSettings, TagManager)
    ps = json.load(open(os.path.join(RAW, "unity_project_settings.json"), encoding="utf-8"))
    pl = ps.get("PlayerSettings", {})
    tm = ps.get("TimeManager", {})
    p2 = ps.get("Physics2DSettings", {})
    tg = ps.get("TagManager", {})
    print("=== PROJECT SETTINGS ===")
    print("  companyName:", pl.get("companyName"), "productName:", pl.get("productName"), "bundleVersion:", pl.get("bundleVersion"))
    print("  defaultScreenWidth:", pl.get("defaultScreenWidth"), "defaultScreenHeight:", pl.get("defaultScreenHeight"))
    print("  Fixed Timestep:", tm.get("Fixed Timestep"), "Maximum Allowed Timestep:", tm.get("Maximum Allowed Timestep"))
    print("  Physics2D Gravity:", p2.get("m_Gravity"), "QueriesHitTriggers:", p2.get("m_QueriesHitTriggers"))
    print("  Tags:", tg.get("tags"))
    print("  Layers (non-empty):", [(i, l) for i, l in enumerate(tg.get("layers", [])) if l])
    print("  SortingLayers:", [(s.get("name"), s.get("uniqueID")) for s in tg.get("m_SortingLayers", [])])

    # 2. Print Grids and Background prefab transforms + sprite bounds
    gb = json.load(open(os.path.join(RAW, "grid_and_backgrounds.json"), encoding="utf-8"))
    print("\n=== ALL GRIDS IN DATA.UNITY3D ===")
    for g in gb["grids"]:
        print(" ", g)

    print("\n=== BACKGROUND PREFABS ===")
    def summarize_bg(node, indent=0):
        tr = node.get("transform", {})
        pos = tr.get("local_pos")
        scl = tr.get("local_scale")
        sr = next((c for c in node.get("components", []) if c["type"] == "SpriteRenderer"), None)
        bc = next((c for c in node.get("components", []) if "Collider" in c["type"]), None)
        sc = [c["script"] for c in node.get("components", []) if c["type"] == "MonoBehaviour"]
        sp_str = ""
        if sr and sr.get("sprite"):
            sp = sr["sprite"]
            r = sp["rect"]
            ppu = sp["ppu"]
            w_u = r["width"] / ppu if ppu else 0
            h_u = r["height"] / ppu if ppu else 0
            sp_str = f" sprite={sp['sprite_name']}(pid={sp['sprite_pid']}) rect={r['width']:.0f}x{r['height']:.0f} ppu={ppu} world={w_u:.3f}x{h_u:.3f} pivot={sp['pivot']}"
        bc_str = f" {bc['type']}(off={bc.get('offset')}, size={bc.get('size')})" if bc else ""
        sc_str = f" scripts={sc}" if sc else ""
        print("  " * indent + f"- {node['name']} (pid={node['path_id']}) pos={pos} scale={scl}{sp_str}{bc_str}{sc_str}")
        for ch in node.get("children", []):
            summarize_bg(ch, indent + 1)

    for bname, btree in gb["background_prefabs"].items():
        print(f"\n[{bname}]")
        summarize_bg(btree, 1)

    # 3. Also check ALL ResourceManager paths for our 5 base plants + 10 base-5 fusions + Board + Sun!
    rm = json.load(open(os.path.join(RAW, "resource_manager_paths.json"), encoding="utf-8"))
    print("\n=== SEARCHING EXACT BASE-5 & FUSION PREFAB PATHS ===")
    patterns = [
        "plants/peashooter/peashooter",
        "plants/sunflower/sunflower",
        "plants/wallnut/wallnut",
        "plants/potatomine/potatomine",
        "plants/cherrybomb/cherrybomb",
        "plants/_mixer/sunpea",
        "plants/_mixer/peasun",
        "plants/_mixer/peanut",
        "plants/_mixer/cherrypea",
        "plants/_mixer/sunbomb",
        "plants/_mixer/cherrynut",
        "plants/_mixer/sunnut",
        "plants/_mixer/peamine",
        "plants/_mixer/sunmine",
        "plants/_mixer/potatonut",
        "plants/_mixer/cherrymine",
        "plants/_mixer/supercherry",
        "board",
    ]
    for pat in patterns:
        matches = sorted({e["path"] for e in rm if pat in e["path"] and ("prefab" in e["path"] or e["path"].count("/") <= 2)})
        if matches:
            print(f"  [{pat}]: {matches[:8]}")

if __name__ == "__main__":
    main()
