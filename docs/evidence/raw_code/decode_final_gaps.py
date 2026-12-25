"""Final targeted extraction of remaining code gaps from GameAssembly.dll / global-metadata.dat.
Read-only against PC_PVZ-Fusion-4.2 and docs/evidence/raw_assets.
Outputs UTF-8 dumps to docs/evidence/raw_code/final_gaps_summary.txt and disasm_final_gaps.txt.
"""
import json
import os
import re
import struct
import sys

ROOT = r"c:\Users\Adria\Desktop\pvz-remake"
RAW_CODE = os.path.join(ROOT, "docs", "evidence", "raw_code")
RAW_ASSETS = os.path.join(ROOT, "docs", "evidence", "raw_assets")
sys.path.insert(0, RAW_CODE)

from il2cpp_toolkit import IL2CPPAnalyzer

az = IL2CPPAnalyzer()


def find_tids(name):
    return az.name_to_tids.get(name, [])


def find_method_ids(type_name, method_name):
    out = []
    for tid in find_tids(type_name):
        for mid in az.type_methods.get(tid, []):
            if az.methods[mid]["name"] == method_name:
                out.append((tid, mid, az.methods[mid], az.method_addrs[mid]))
    return out


summary_lines = []
disasm_lines = []

# 1. Key Enums & Data Class Layouts
summary_lines.append("# SECTION 1: KEY ENUMS & DATA SCHEMAS")
for nm in [
    "ParticleType",
    "ZombieKind",
    "DamageType",
    "BulletMoveWay",
    "BulletType",
    "SceneType",
    "GameConfig",
    "PlantDataManager+PlantData",
    "ZombieDataManager+ZombieData",
    "Board+BoardTag",
    "Bullet_nut",
    "Bullet_smallSun",
    "Bullet_potato",
    "Bullet_cherry",
    "Bullet_superCherry",
    "PeaShooterZombie",
    "CherryPaperZombie",
    "BucketNutZombie",
    "CherryNutZombie",
    "IronPeaZombie",
    "ConeZombie",
    "BucketZombie",
    "FlagZombie",
    "PolevaulterZombie",
    "PaperZombie",
    "GameLevel.Scene.SceneManager",
]:
    tids = find_tids(nm)
    if not tids:
        cands = [k for k in az.name_to_tids.keys() if k == nm or k.endswith("." + nm) or k.endswith("+" + nm)]
        summary_lines.append(f"\n[Lookup {nm} -> candidates: {cands[:10]}]")
        for c in cands[:3]:
            for tid in az.name_to_tids[c]:
                summary_lines.append(az.dump_type(tid))
    else:
        for tid in tids[:2]:
            summary_lines.append(az.dump_type(tid))

# Also search for any Scene / MapData / Particle enum types
summary_lines.append("\n[Extra enum/type search]")
for pat in ["ParticleType", "MapType", "SceneType", "ZombieKind", "PlantKind", "BulletMoveWay", "ZombieData", "PlantData"]:
    hits = [k for k in az.name_to_tids.keys() if pat.lower() in k.lower()]
    summary_lines.append(f"  *{pat}*: {hits[:15]}")
    for h in hits[:4]:
        if h in ("ParticleType", "ZombieKind", "BulletMoveWay") or "ParticleType" in h or "ZombieKind" in h or "SceneType" in h:
            for tid in az.name_to_tids[h]:
                summary_lines.append(az.dump_type(tid))

# 2. Decode Jump Tables: Board.SetUniqueLevel (0x48DD90) and MapData_cs.SceneSettings (0x8E7FEC)
summary_lines.append("\n# SECTION 2: JUMP TABLE DECODING")
def decode_rel32_jtable(rva_table, count, base_va=0x180000000, label=""):
    lines = [f"--- Jump table {label} @ RVA 0x{rva_table:X} (count={count}) ---"]
    off = az.pe.rva_to_offset(rva_table)
    if off is None:
        lines.append("  [ERROR: rva_to_offset returned None]")
        return "\n".join(lines)
    raw = az.pe.data[off : off + count * 4]
    vals = struct.unpack(f"<{count}i", raw)
    for i, rel in enumerate(vals):
        target = base_va + (rel & 0xFFFFFFFF)
        lines.append(f"  idx {i:2d}: 0x{target:x} (RVA 0x{target - base_va:x})")
    return "\n".join(lines)

summary_lines.append(decode_rel32_jtable(0x48DD90, 20, label="Board.SetUniqueLevel Advanture switch"))
summary_lines.append(decode_rel32_jtable(0x8E7FEC, 40, label="MapData_cs.SceneSettings switch (idx = sceneType - 1)"))

# 3. Exact Base-5 & Early Fusion Recipe Extraction from extracted_recipes.txt
summary_lines.append("\n# SECTION 3: VERIFIED BASE-5 & EARLY TIER-2 FUSION RECIPES (from extracted_recipes.txt)")
rec_path = os.path.join(RAW_CODE, "extracted_recipes.txt")
base5 = {0, 1, 2, 3, 4}
early_t1 = {255, 905, 1000, 1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008, 1009, 1010, 1027, 1030, 1033, 1108, 1162}
rec_re = re.compile(
    r"^\[(SYMMETRIC|ORDERED\s*)\]\s+(0x[0-9a-fA-F]+)\s+\|\s+\((-?\d+)\)\s+(\S+)\s+\+\s+\((-?\d+)\)\s+(\S+)\s+->\s+\((-?\d+)\)\s+(\S+)"
)
all_recs = []
with open(rec_path, "r", encoding="utf-8") as f:
    for line in f:
        m = rec_re.match(line.strip())
        if m:
            kind = m.group(1).strip()
            va = m.group(2)
            a_id, a_nm = int(m.group(3)), m.group(4)
            b_id, b_nm = int(m.group(5)), m.group(6)
            r_id, r_nm = int(m.group(7)), m.group(8)
            all_recs.append((kind, va, a_id, a_nm, b_id, b_nm, r_id, r_nm, line.strip()))

summary_lines.append(f"Total parsed recipes: {len(all_recs)}")
sym_count = sum(1 for r in all_recs if r[0] == "SYMMETRIC")
ord_count = sum(1 for r in all_recs if r[0] == "ORDERED")
summary_lines.append(f"  SYMMETRIC calls (AddRecipe): {sym_count}")
summary_lines.append(f"  ORDERED calls (AddOrderedRecipe): {ord_count}")

dir_map = {}
for kind, va, a, an, b, bn, res, rn, raw in all_recs:
    dir_map[(a, b)] = (res, rn, kind, va)
    if kind == "SYMMETRIC":
        dir_map[(b, a)] = (res, rn, kind, va)

one_way = []
for (a, b), (res, rn, kind, va) in dir_map.items():
    if (b, a) not in dir_map:
        one_way.append((a, b, res, rn, kind, va))
    elif dir_map[(b, a)][0] != res:
        one_way.append((a, b, res, rn, f"{kind}-DIFF_REV->{dir_map[(b,a)][0]}", va))

summary_lines.append(f"Truly asymmetric / one-way recipes across ALL {len(all_recs)} entries: {len(one_way)}")
for item in one_way[:40]:
    summary_lines.append(f"  ONE-WAY: ({item[0]}) + ({item[1]}) -> ({item[2]}) {item[3]} [{item[4]} @ {item[5]}]")

summary_lines.append("\n--- ALL Base-5 x Base-5 Recipes ---")
for r in all_recs:
    if r[2] in base5 and r[4] in base5:
        summary_lines.append("  " + r[8])

summary_lines.append("\n--- ALL Base-5 + Early-Tier-1 Recipes ---")
for r in all_recs:
    if (r[2] in base5 and r[4] in early_t1) or (r[4] in base5 and r[2] in early_t1):
        summary_lines.append("  " + r[8])

summary_lines.append("\n--- ALL Early-Tier-1 x Early-Tier-1 Recipes ---")
for r in all_recs:
    if r[2] in early_t1 and r[4] in early_t1:
        summary_lines.append("  " + r[8])

# 4. Method Discovery on core classes
summary_lines.append("\n# SECTION 4: METHOD DISCOVERY")
for cls_nm, kw in [
    ("Plant", ["Damage", "Flash", "Light", "Repair", "Health", "Recover"]),
    ("Mouse", ["Repair", "Nut", "Plant"]),
    ("Bullet", ["Move", "Nut", "Hit", "PeaNut"]),
    ("Zombie", ["Attack", "Eat", "Bite", "Move", "Armor", "Crack", "Flash", "Speed"]),
    ("Board", ["Sun", "Init", "Start", "Awake", "Scene", "Level", "Unique"]),
    ("WallNut", [""]),
    ("ParticleManager", ["SetParticle", "Spawn"]),
]:
    tids = find_tids(cls_nm)
    for tid in tids[:1]:
        ms = []
        for mid in az.type_methods.get(tid, []):
            m = az.methods[mid]
            ma = az.method_addrs[mid]
            if any(k.lower() in m["name"].lower() for k in kw):
                ms.append(f"{m['name']} (RVA {ma['rva'] or 'no-body'}) // mid={mid}")
        summary_lines.append(f"{cls_nm} matching {kw}:")
        for x in ms:
            summary_lines.append(f"  - {x}")

# 5. Disassemble targeted final gap methods
disasm_targets = [
    ("GameConfig", ".ctor"),
    ("Board", "Awake"),
    ("Board", "Start"),
    ("Board", "InitBoard"),
    ("Board", "SetSun"),
    ("GameLevel.Scene.SceneManager", "TryGetScene"),
    ("Zombie", "AttackEffect"),
    ("Zombie", "PlayEatSound"),
    ("Zombie", "PlayEatSound2"),
    ("Zombie", "EatEffect"),
    ("Zombie", "MoveXUpdate"),
    ("Zombie", "MoveYUpdate"),
    ("Zombie", "OnFixedUpdate"),
    ("Zombie", "get_AnimationSpeed"),
    ("Zombie", "OnAnimatorMove"),
    ("Zombie", "FirstArmorFall"),
    ("Zombie", "FirstArmorTakeDamage"),
    ("Zombie", "SecondArmorFall"),
    ("Zombie", "OnTakeDamage"),
    ("Plant", "FlashOnce"),
    ("Plant", "TakeDamageFirst"),
    ("Plant", "TakeDamageBody"),
    ("Plant", "TakeDamageShield"),
    ("Plant", "LightUpdate"),
    ("Bullet", "MoveUpdate"),
    ("Bullet", "NormalMove"),
    ("Bullet", "MoveWay_peaNut"),
    ("Bullet_smallSun", "HitZombie"),
    ("Bullet_nut", "MoveUpdate"),
    ("Bullet_nut", "Awake"),
    ("CreatePlant", "MixEvent"),
    ("WallNut", "TryRepair"),
    ("Mouse", "TryRepairPlant"),
]

# Auto-add Plant *Damage* / *Flash* methods and Bullet *Move*/*PeaNut* and Hybrid Zombie methods
for cls_nm in ["Plant"]:
    for tid in find_tids(cls_nm)[:1]:
        for mid in az.type_methods.get(tid, []):
            mn = az.methods[mid]["name"]
            if any(k in mn for k in ["Damage", "Flash", "Repair"]) and mn != "TakeDamage":
                disasm_targets.append((cls_nm, mn))

for cls_nm in ["Bullet"]:
    for tid in find_tids(cls_nm)[:1]:
        for mid in az.type_methods.get(tid, []):
            mn = az.methods[mid]["name"]
            if any(k in mn.lower() for k in ["peanut", "moveupdate", "moving"]):
                disasm_targets.append((cls_nm, mn))

for cls_nm in ["PeaShooterZombie", "CherryPaperZombie", "BucketNutZombie", "CherryNutZombie", "IronPeaZombie", "ConeZombie", "BucketZombie"]:
    for tid in find_tids(cls_nm)[:1]:
        for mid in az.type_methods.get(tid, []):
            mn = az.methods[mid]["name"]
            if mn not in (".ctor", ".cctor"):
                disasm_targets.append((cls_nm, mn))

seen = set()
for cls_nm, m_nm in disasm_targets:
    key = (cls_nm, m_nm)
    if key in seen:
        continue
    seen.add(key)
    hits = find_method_ids(cls_nm, m_nm)
    if not hits:
        continue
    for tid, mid, m, ma in hits:
        if not ma["address"]:
            disasm_lines.append(f"; [NO BODY] {cls_nm}.{m_nm}\n")
            continue
        disasm_lines.append(az.disassemble_method(mid, max_bytes=6000))
        disasm_lines.append("\n")

# 6. Cross-reference read-only summary from data.unity3d (@re-assets JSONs)
summary_lines.append("\n# SECTION 5: CROSS-REFERENCE FROM data.unity3d (@re-assets READ-ONLY)")
priority_pnames = {
    "Peashooter", "SunFlower", "CherryBomb", "WallNut", "PotatoMine", "Chomper",
    "BigWallNut", "TallNut", "DoubleShooter", "TwinFlower",
    "PeaSunFlower", "Cherryshooter", "SunBomb", "CherryNut", "PeaNut",
    "SuperCherryShooter", "SunNut", "PeaMine", "DoubleCherry", "SunMine",
    "PotatoNut", "CherrySplit", "CherryMine", "SuperSunNut",
}
with open(os.path.join(RAW_ASSETS, "decoded_plant_data_assets.json"), "r", encoding="utf-8") as f:
    pdata = json.load(f)
summary_lines.append("--- PlantDataAsset (data.unity3d) ---")
for it in pdata.get("items", []):
    d = it.get("data", {})
    pt = d.get("thePlantType")
    if pt in priority_pnames or it.get("m_Name") in priority_pnames:
        summary_lines.append(
            f"  {pt:20s} | cost={d.get('cost'):4} cd={d.get('cd'):5.1f} hp={d.get('maxHealth'):5} "
            f"atkInt={d.get('attackInterval'):5.2f} prodInt={d.get('produceInterval'):5.1f} "
            f"dmg={d.get('attackDamage'):5} | cats={it.get('categories')} pid={it.get('path_id')}"
        )

priority_znames = {
    "NormalZombie", "FlagZombie", "ConeZombie", "PolevaulterZombie", "BucketZombie",
    "PaperZombie", "DoorZombie", "DollDiamond",
    "PeaShooterZombie", "CherryShooterZombie", "WallNutZombie", "CherryPaperZombie",
    "BucketNutZombie", "CherryNutZombie", "IronPeaZombie",
}
with open(os.path.join(RAW_ASSETS, "decoded_zombie_data_assets.json"), "r", encoding="utf-8") as f:
    zdata = json.load(f)
summary_lines.append("\n--- ZombieDataAsset (data.unity3d) ---")
for it in zdata.get("items", []):
    d = it.get("data", {})
    zt = d.get("theZombieType")
    if zt in priority_znames or it.get("m_Name") in priority_znames:
        summary_lines.append(
            f"  {zt:20s} | hp={d.get('theMaxHealth'):5} arm1={d.get('theFirstArmorMaxHealth'):5} "
            f"arm2={d.get('theSecondArmorMaxHealth'):5} dmg={d.get('theAttackDamage'):4} "
            f"lvl={d.get('summonLevel'):2} wt={d.get('summonWeight'):4} armor={d.get('armor')} "
            f"| cats={it.get('categories')} pid={it.get('path_id')}"
        )

out_sum = os.path.join(RAW_CODE, "final_gaps_summary.txt")
out_dis = os.path.join(RAW_CODE, "disasm_final_gaps.txt")
with open(out_sum, "w", encoding="utf-8") as f:
    f.write("\n".join(summary_lines))
with open(out_dis, "w", encoding="utf-8") as f:
    f.write("\n".join(disasm_lines))

print(f"Wrote {out_sum} ({len(summary_lines)} lines) and {out_dis} ({sum(x.count(chr(10)) for x in disasm_lines)} lines)")
