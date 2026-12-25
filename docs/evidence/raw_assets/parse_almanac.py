"""Parse LawnStrings.json and ZombieStrings.json for Base-5 plants, all Tier-1/Tier-2 Base-5 fusions, and early/hybrid zombies."""
import json
import os
import re

RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def main():
    lawn = json.load(open(os.path.join(RAW, "LawnStrings.json"), encoding="utf-8-sig"))["plants"]
    zomb = json.load(open(os.path.join(RAW, "ZombieStrings.json"), encoding="utf-8-sig"))["zombies"]

    # Show first 5 fusion plants to inspect exact format
    sample_fusions = [p for p in lawn if p.get("seedType", 0) >= 1000][:5]
    for p in sample_fusions:
        print("SAMPLE FUSION:", p["seedType"], p["name"])
        print("  INFO:", repr(p.get("info", "")[:220]))
        print("  COST:", repr(p.get("cost", "")))

    base5 = {"豌豆射手", "向日葵", "樱桃炸弹", "坚果", "坚果墙", "土豆雷"}
    fusions = []
    for p in lawn:
        text = p.get("info", "") + "\n" + p.get("cost", "")
        m = re.search(r"(?:融合配方|配方)[：:]\s*([^\n]+)", text)
        if not m:
            continue
        rec = re.sub(r"<[^>]+>", "", m.group(1)).strip()
        alts = [a.strip() for a in re.split(r"[或/]", rec)]
        matched = False
        for alt in alts:
            parts = [x.strip() for x in re.split(r"[+＋]", alt) if x.strip()]
            if len(parts) >= 2 and all(tok in base5 for tok in parts):
                matched = True
                break
        if matched:
            fusions.append({
                "seedType": p["seedType"],
                "name": p["name"],
                "recipe": rec,
                "info": p.get("info"),
                "cost": p.get("cost"),
                "introduce": p.get("introduce"),
            })

    fusions.sort(key=lambda x: x["seedType"])
    print(f"\n=== PURE BASE-5 FUSIONS ({len(fusions)}) ===")
    for f in fusions:
        st = f["seedType"]
        nm = f["name"]
        rc = f["recipe"]
        print(f"  [{st:4d}] {nm} | recipe={rc}")

    tier1_names = base5 | {f["name"] for f in fusions}
    tier1_ids = {f["seedType"] for f in fusions}
    tier2 = []
    for p in lawn:
        if p["seedType"] in tier1_ids or p["seedType"] < 40:
            continue
        text = p.get("info", "") + "\n" + p.get("cost", "")
        m = re.search(r"(?:融合配方|配方)[：:]\s*([^\n]+)", text)
        if not m:
            continue
        rec = re.sub(r"<[^>]+>", "", m.group(1)).strip()
        alts = [a.strip() for a in re.split(r"[或/]", rec)]
        matched = False
        for alt in alts:
            parts = [x.strip() for x in re.split(r"[+＋]", alt) if x.strip()]
            if len(parts) >= 2 and all(tok in tier1_names for tok in parts):
                matched = True
                break
        if matched:
            tier2.append({
                "seedType": p["seedType"],
                "name": p["name"],
                "recipe": rec,
                "info": p.get("info"),
                "cost": p.get("cost"),
            })
    tier2.sort(key=lambda x: x["seedType"])
    print(f"\n=== TIER-2 BASE-5 FUSIONS ({len(tier2)}) ===")
    for f in tier2:
        print(f"  [{f['seedType']:4d}] {f['name']} | recipe={f['recipe']}")

    out = {
        "source": "data.unity3d -> resources.assets -> TextAsset LawnStrings (path_id=4672)",
        "total_plants_in_almanac": len(lawn),
        "base_5": [p for p in lawn if p.get("seedType") in (0, 1, 2, 3, 4)],
        "tier1_base5_fusions": fusions,
        "tier2_base5_fusions": tier2,
    }
    with open(os.path.join(RAW, "almanac_priority_plants.json"), "w", encoding="utf-8") as fp:
        json.dump(out, fp, indent=2, ensure_ascii=False)

    print("\n=== PRIORITY ZOMBIES IN ZOMBIESTRINGS ===")
    target_z = {0, 1, 2, 3, 4, 5, 8, 9, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109}
    z_out = []
    for z in sorted(zomb, key=lambda x: x.get("theZombieType", 9999)):
        zt = z.get("theZombieType")
        if zt in target_z or any(k in z.get("name", "") for k in ["豌豆", "樱桃坚果", "坚果僵尸", "铁桶坚果", "向日葵", "土豆"]):
            z_out.append(z)
            if zt in target_z:
                print(f"  [{zt:3d}] {z['name']} | info={z.get('info', '').replace(chr(10), ' / ')}")

    with open(os.path.join(RAW, "almanac_priority_zombies.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "source": "data.unity3d -> resources.assets -> TextAsset ZombieStrings (path_id=4720)",
            "total_zombies_in_almanac": len(zomb),
            "priority_zombies": z_out,
        }, fp, indent=2, ensure_ascii=False)

if __name__ == "__main__":
    main()
