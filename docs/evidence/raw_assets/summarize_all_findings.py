"""Print structured, exact verification tables from all extracted raw JSON dumps + grab PeaNut prefab and remaining fusion particles."""
import json
import os
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def main():
    # 1. Check CherryShooter in decoded_plant_data_assets.json & all 17 target plants
    pda = json.load(open(os.path.join(RAW, "decoded_plant_data_assets.json"), encoding="utf-8"))["items"]
    by_type = {p["data"]["thePlantType"]: p for p in pda}
    target_types = [
        "Peashooter", "SunFlower", "CherryBomb", "WallNut", "PotatoMine",
        "PeaSunFlower", "CherryShooter", "SunBomb", "CherryNut", "PeaNut",
        "SuperCherryShooter", "SunNut", "PeaMine", "SunMine", "PotatoNut",
        "CherryMine", "SuperSunNut", "BigSunNut", "DoubleCherry"
    ]
    print("=== EXACT DECODED PLANTDATAASSET TABLE (BASE-5 + BASE-5 FUSIONS) ===")
    for t in target_types:
        p = by_type.get(t)
        if not p:
            # try case-insensitive
            p = next((x for x in pda if x["data"]["thePlantType"].lower() == t.lower()), None)
        if p:
            d = p["data"]
            print(f"  {t:20s} pid={p['path_id']:6d} rm={p['rm_path']:32s} hp={d['maxHealth']:5d} dmg={d['attackDamage']:4d} atkInt={d['attackInterval']:4.2f} prodInt={d['produceInterval']:5.2f} cost={d['cost']:4d} cd={d['cd']:4.1f} cats={p['categories']}")
        else:
            print(f"  {t:20s} NOT FOUND")

    # 2. Summarize ALL deep_plants animations, colliders, shoot points, PPUs!
    dp = json.load(open(os.path.join(RAW, "deep_plants_anims_colliders.json"), encoding="utf-8"))
    print("\n=== PRIORITY PLANTS: ANIMATIONS, COLLIDERS, SHOOT POINTS, PPU ===")
    for rm_path, info in sorted(dp.items()):
        if "curse" in rm_path or "_towerplant" in rm_path or "jalapeashooter" in rm_path or "supersunnut/wallnut" in rm_path:
            continue
        print(f"\n[{rm_path}] root_pid={info['root_pid']} root_tr={info['root_transform']} ppus={info['sprite_ppus']} mats={info['materials']}")
        print(f"  scripts: {[s['script'] for s in info['scripts']]}")
        for col in info["colliders"]:
            print(f"  collider: {col['node']} ({col['type']} pid={col['pid']}) layer={col['layer']} trig={col['is_trigger']} off={col['offset']} size={col.get('size')} r={col.get('radius')} local_pos={col['node_local_pos']} scale={col['node_local_scale']}")
        for mk in info["shoot_or_marker_transforms"]:
            if any(k in mk["node"].lower() for k in ["shoot", "fire", "bullet", "axis", "shadow"]):
                print(f"  marker: {mk['node']} (pid={mk['pid']}) pos={mk['local_pos']} scale={mk['local_scale']}")
        for an in info["animators"]:
            ctrl = an["controller"]
            print(f"  animator: {an['node']} ctrl={ctrl['name']} (pid={ctrl['path_id']}, {ctrl['type']})")
            if ctrl["type"] == "AnimatorController":
                for st in ctrl["states"]:
                    if st["clips"]:
                        for cl in st["clips"]:
                            ev_s = ", ".join(f"{e['func']}@{e['clip_time']}s(eff={e['eff_time']}s)" for e in cl["events"])
                            print(f"    L{st['layer']} state={st['state_name']!r} spd={st['speed']} spdParam={st['speed_param']} loop={st['loop']} | clip={cl['clip_name']!r}(pid={cl['clip_pid']}) raw={cl['raw_dur']}s eff={cl['eff_dur']}s fps={cl['sample_rate']} loopTime={cl['loop_time']} events=[{ev_s}]")
            elif ctrl["type"] == "AnimatorOverrideController":
                for ov in ctrl["overrides"]:
                    oc = ov["override"]
                    if oc:
                        ev_s = ", ".join(f"{e['functionName']}@{e['time']}s" for e in oc["events"])
                        print(f"    OVERRIDE {ov['original']} -> {oc['name']}(pid={oc['path_id']}) dur={oc['duration_sec']}s fps={oc['sample_rate']} loop={oc['loop_time']} events=[{ev_s}]")

    # 3. Summarize Bullets
    db = json.load(open(os.path.join(RAW, "deep_bullets_colliders.json"), encoding="utf-8"))
    print("\n=== PRIORITY BULLETS: COLLIDERS, PPU, SCRIPTS, MATERIALS ===")
    for rm_path, info in sorted(db.items()):
        print(f"  [{rm_path}] root_pid={info['root_pid']} root_tr={info['root_transform']} ppus={info['sprite_ppus']} scripts={[s['script'] for s in info['scripts']]}")
        for col in info["colliders"]:
            print(f"    col: {col['node']} ({col['type']} pid={col['pid']}) layer={col['layer']} trig={col['is_trigger']} off={col['offset']} size={col.get('size')} r={col.get('radius')}")

    # 4. Summarize Zombies
    dz = json.load(open(os.path.join(RAW, "deep_zombies_anims_colliders.json"), encoding="utf-8"))
    print("\n=== PRIORITY ZOMBIES: ANIMATIONS, COLLIDERS, PPU ===")
    for rm_path, info in sorted(dz.items()):
        if not any(rm_path.endswith(x) for x in ["/normalzombie", "/flagzombie", "/conezombie", "/bucketzombie", "/polevaulterzombie", "/paperzombie", "/peashooterzombie", "/wallnutzombie", "/cherrynutzombie"]):
            continue
        print(f"\n[{rm_path}] root_pid={info['root_pid']} root_tr={info['root_transform']} ppus={info['sprite_ppus']} mats={info['materials']}")
        for col in info["colliders"]:
            print(f"  col: {col['node']} ({col['type']} pid={col['pid']}) layer={col['layer']} trig={col['is_trigger']} off={col['offset']} size={col.get('size')} local_pos={col['node_local_pos']} scale={col['node_local_scale']}")
        for an in info["animators"]:
            ctrl = an["controller"]
            print(f"  animator: {an['node']} ctrl={ctrl['name']} (pid={ctrl['path_id']}, {ctrl['type']})")
            if ctrl["type"] == "AnimatorController":
                for st in ctrl["states"]:
                    for cl in st["clips"]:
                        ev_s = ", ".join(f"{e['func']}@{e['clip_time']}s(eff={e['eff_time']}s)" for e in cl["events"])
                        print(f"    L{st['layer']} state={st['state_name']!r} spd={st['speed']} spdParam={st['speed_param']} loop={st['loop']} | clip={cl['clip_name']!r}(pid={cl['clip_pid']}) raw={cl['raw_dur']}s eff={cl['eff_dur']}s fps={cl['sample_rate']} loopTime={cl['loop_time']} events=[{ev_s}]")
            elif ctrl["type"] == "AnimatorOverrideController":
                print(f"    (Override over base {ctrl['base']['name'] if ctrl.get('base') else None}, {len(ctrl['overrides'])} overrides)")

    # 5. Summarize Scenes (level0, level1)
    sc = json.load(open(os.path.join(RAW, "scenes_readable.json"), encoding="utf-8"))
    print("\n=== SCENES (level0 & level1) ===")
    for sname, roots in sc.items():
        print(f"  [{sname}]")
        for r in roots:
            print(f"    root_pid={r['root_pid']} tr={r['root_transform']} scripts={[(s['node'], s['script']) for s in r['scripts']]}")

    # 6. Summarize Hit-Flash, Glow, Fusion Shaders & Materials!
    sm = json.load(open(os.path.join(RAW, "shaders_and_materials_full.json"), encoding="utf-8"))
    print("\n=== KEY CUSTOM SHADERS & PROPERTIES ===")
    for sh in sm["custom_shaders"]:
        sn = sh.get("shader_name", "")
        if any(k in sn.lower() for k in ["bright", "white", "glow", "mix", "light", "flash", "fade", "shield", "color", "highlight", "frame", "duopl", "grid", "ground", "ice", "fire", "doom"]):
            props = [(p["name"], p["type"], p["def_value"]) for p in sh.get("properties", []) if not (p["name"] or "").startswith("unity_")]
            print(f"  [{sh['file']} pid={sh['path_id']}] {sn}: {props}")

    print("\n=== KEY MATERIALS (ALL NON-CUSTOMMAP) ===")
    for m in sm["all_materials"]:
        sn = m.get("shader_name") or ""
        if any(k in sn.lower() or k in (m.get("name") or "").lower() for k in ["bright", "white", "glow", "mix", "light", "flash", "fade", "shield", "color", "highlight", "frame", "sprite", "particle", "sun", "plant", "zombie", "ice"]):
            fl = [(x[0], round(x[1], 4)) for x in m.get("floats", []) if not x[0].startswith("_Stencil")]
            print(f"  [{m['file']} pid={m['path_id']}] mat={m['name']!r} shader={sn!r} rm={m['rm_paths']} floats={fl[:8]}")

if __name__ == "__main__":
    main()
