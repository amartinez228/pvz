"""Quick targeted verification of the last 4 small facts:
1. Adventure Levels 1-5 starting sun (Board.SetUniqueLevel, AdvantureManager.OnBoardStart, Board.SetSun callers)
2. Fusion VFX ParticleType ID in CreatePlant.CheckMix / SetPlant
3. Hybrid zombie actual C# class names & key methods (PeaShooterZombie, CherryPaperZombie, BucketNutZombie, CherryNutZombie, IronPeaZombie)
4. BulletMoveWay.PeaNut (10) speed/movement & Bullet_nut.SetPenetrationTime + WallNut repair check
"""
import os
import re
import sys

ROOT = r"c:\Users\Adria\Desktop\pvz-remake"
RAW_CODE = os.path.join(ROOT, "docs", "evidence", "raw_code")
sys.path.insert(0, RAW_CODE)

from il2cpp_toolkit import IL2CPPAnalyzer

az = IL2CPPAnalyzer()

out = []

# 1. Search hybrid zombie class names
out.append("# 1. HYBRID ZOMBIE CLASS NAMES")
for kw in ["Pea", "Cherry", "Nut", "Iron", "Paper", "Doll"]:
    hits = [k for k in az.name_to_tids.keys() if "zombie" in k.lower() and kw.lower() in k.lower()]
    out.append(f"  *{kw}*Zombie*: {sorted(hits)[:20]}")

# Also check Bullet_nut.SetPenetrationTime and Bullet MoveWay==10 handlers
out.append("\n# 2. BULLET MOVEMENT CLASSES / METHODS")
bm_types = [k for k in az.name_to_tids.keys() if "bullet" in k.lower() and ("move" in k.lower() or "nut" in k.lower() or "potato" in k.lower())]
out.append(f"  Bullet move/nut/potato types: {sorted(bm_types)}")

# 3. Check ALL classes in GameLevel / Scene / Advanture related to starting sun
adv_types = [k for k in az.name_to_tids.keys() if "advanture" in k.lower() or "scene" in k.lower() or "leveldata" in k.lower() or "mapdata" in k.lower()]
out.append(f"  Advanture/Scene/LevelData/MapData types: {sorted(adv_types)[:50]}")

# 4. Dump specific methods to check exact constants
def dis_named(cls_name, method_name, max_bytes=8000):
    tids = az.name_to_tids.get(cls_name, [])
    res = []
    for tid in tids:
        for mid in az.type_methods.get(tid, []):
            if az.methods[mid]["name"] == method_name:
                res.append(az.disassemble_method(mid, max_bytes=max_bytes))
    return "\n".join(res) if res else f"; [NOT FOUND] {cls_name}.{method_name}"

dis_blocks = []
dis_blocks.append(dis_named("AdvantureManager", "OnBoardStart", 4000))
dis_blocks.append(dis_named("Board", "SetUniqueLevel", 14000))
dis_blocks.append(dis_named("Bullet_nut", "SetPenetrationTime", 1000))
dis_blocks.append(dis_named("Bullet", "FixedUpdate", 6000))
dis_blocks.append(dis_named("Bullet", "OnMoveWayChanged", 4000))
dis_blocks.append(dis_named("Zombie", "AttackPlant", 2000))
dis_blocks.append(dis_named("GameLevel.Scene.SceneManager", ".cctor", 4000))
dis_blocks.append(dis_named("CreatePlant", "MixParticle", 2000))

# Find any method on CreatePlant containing Particle or Mix
out.append("\n# 3. CreatePlant METHODS")
for tid in az.name_to_tids.get("CreatePlant", []):
    for mid in az.type_methods.get(tid, []):
        m = az.methods[mid]
        ma = az.method_addrs[mid]
        out.append(f"  CreatePlant.{m['name']} (RVA {ma['rva']})")

# Find Bullet movement methods (all methods on Bullet)
out.append("\n# 4. Bullet ALL METHODS")
for tid in az.name_to_tids.get("Bullet", []):
    for mid in az.type_methods.get(tid, []):
        m = az.methods[mid]
        ma = az.method_addrs[mid]
        out.append(f"  Bullet.{m['name']} (RVA {ma['rva']})")

# Also check actual hybrid zombie classes for Lv5..Lv9
for zcls in ["PeaZombie", "CherryPaper", "BucketNut", "CherryNut", "IronPeaZombie", "PlantZombie", "PeaShooterZ", "CherryPaperZ", "BucketNutZ", "CherryNutZ", "IronPeaZ", "NewPaperZombie", "NutZombie", "PeaHeadZombie"]:
    for k in az.name_to_tids.keys():
        if zcls.lower() in k.lower() and "bullet" not in k.lower() and "plant" not in k.lower():
            if len(k) < 40:
                out.append(f"  Candidate hybrid class: {k}")

# Disassemble top hybrid zombie classes we find dynamically
hybrids = []
for k in sorted(az.name_to_tids.keys()):
    kl = k.lower()
    if any(x in kl for x in ["peazombie", "peashooterz", "cherrypaper", "bucketnutz", "cherrynutz", "ironpeaz", "wallnutz", "nutzombie", "cherryshooterz"]):
        hybrids.append(k)
out.append(f"\n# 5. MATCHED HYBRID ZOMBIE CLASSES: {hybrids}")
for h in hybrids[:12]:
    out.append(az.dump_type(h))
    for tid in az.name_to_tids[h]:
        for mid in az.type_methods.get(tid, []):
            mn = az.methods[mid]["name"]
            if mn not in (".ctor", ".cctor"):
                dis_blocks.append(az.disassemble_method(mid, max_bytes=3000))

# Search disasm_CreatePlant_PlantData.txt for ParticleManager calls
cp_path = os.path.join(RAW_CODE, "disasm_CreatePlant_PlantData.txt")
out.append("\n# 6. ParticleManager / SetParticle / Spawn calls in disasm_CreatePlant_PlantData.txt")
with open(cp_path, "r", encoding="utf-8") as f:
    lines = f.readlines()
for i, ln in enumerate(lines):
    if "ParticleManager" in ln or "SetParticle" in ln:
        start = max(0, i - 15)
        end = min(len(lines), i + 5)
        out.append(f"--- Context around line {i+1} ---")
        out.extend(x.rstrip("\n") for x in lines[start:end])

# Check exact zombiePoint / 3 vs *= 2 order in disasm_initzombielist.txt
iz_path = os.path.join(RAW_CODE, "disasm_initzombielist.txt")
out.append("\n# 7. zombiePoint calculation in InitZombieList.InitZombie (lines around 0x1808b62..0x1808b66)")
with open(iz_path, "r", encoding="utf-8") as f:
    for ln in f:
        if any(a in ln for a in ["1808b62", "1808b63", "1808b64", "1808b65"]):
            out.append(ln.rstrip("\n"))

with open(os.path.join(RAW_CODE, "last_4_facts_summary.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(out))
with open(os.path.join(RAW_CODE, "disasm_last_4_facts.txt"), "w", encoding="utf-8") as f:
    f.write("\n\n".join(dis_blocks))

print(f"Done! summary={len(out)} lines, disasm={sum(x.count(chr(10)) for x in dis_blocks)} lines")
