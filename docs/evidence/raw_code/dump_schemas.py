import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from il2cpp_toolkit import IL2CPPAnalyzer

OUT = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code")
a = IL2CPPAnalyzer()

# 1. Re-dump enums with fixed compressed int32 decoding
enums = [
    "PlantType", "ZombieType", "BulletType", "BulletMoveWay",
    "Core.MaterialType", "LevelType", "SceneType", "DamageType",
    "Zombie+FirstArmorType", "Zombie+SecondArmorType",
    "NewPVZ.PlantType", "NewPVZ.ZombieType", "NewPVZ.BulletType"
]
with open(OUT / "enums_fixed.txt", "w", encoding="utf-8") as f:
    for e in enums:
        if e in a.name_to_tids:
            f.write(a.dump_type(e) + "\n\n")
        else:
            f.write(f"// NOT FOUND: {e}\n\n")

# 2. Dump ScriptableObject & DataManager & Spawner & Grid schemas
extra_classes = [
    "PlantDataAsset", "PlantDataAsset+PlantValues",
    "PlantDataManager", "PlantDataManager+PlantData",
    "ZombieDataAsset", "ZombieDataAsset+ZombieValues",
    "ZombieDataManager", "ZombieDataManager+ZombieData",
    "NewPVZ.PlantDataAsset", "NewPVZ.ZombieDataAsset",
    "BoardSpawner", "BoardData", "GameLevel.BoardConfig",
    "GridSystem", "SpawnZombieConfig", "ZombieSpawnData",
    "FlashEffect", "Lawnf",
    "PeaSunFlower", "PeaMine", "MoveWay_peaNut",
]
with open(OUT / "schemas_dump.txt", "w", encoding="utf-8") as f:
    for c in extra_classes:
        if c in a.name_to_tids:
            f.write(a.dump_type(c) + "\n\n")
        else:
            f.write(f"// NOT FOUND: {c}\n\n")

# Print short summary of PlantType 0..25 and ZombieType 0..35 and key fusion PlantTypes
def get_enum_map(ename):
    tids = a.name_to_tids.get(ename, [])
    if not tids: return {}
    tid = tids[0]
    m = {}
    for fid in a.type_fields.get(tid, []):
        fn = a.fields[fid]["name"]
        if fn == "value__": continue
        m[fn] = a.decode_field_default(fid)
    return m

pmap = get_enum_map("PlantType")
zmap = get_enum_map("ZombieType")
bmap = get_enum_map("BulletType")
lmap = get_enum_map("LevelType")
smap = get_enum_map("SceneType")

print("=== PlantType (first 20 by value) ===")
for k, v in sorted(pmap.items(), key=lambda x: x[1])[:25]:
    print(f"  {v:5d} = {k}")

print("\n=== PlantType (early fusion candidates: Pea/Sun/Nut/Cherry/Potato/Mine) ===")
for k, v in sorted(pmap.items(), key=lambda x: x[1]):
    if 900 <= v <= 1250 and any(w in k.lower() for w in ("pea", "sun", "nut", "cherry", "potato", "mine")):
        print(f"  {v:5d} = {k}")

print("\n=== ZombieType (first 40 by value) ===")
for k, v in sorted(zmap.items(), key=lambda x: x[1])[:40]:
    print(f"  {v:5d} = {k}")

print("\n=== BulletType (first 30 by value) ===")
for k, v in sorted(bmap.items(), key=lambda x: x[1])[:30]:
    print(f"  {v:5d} = {k}")

print("\n=== LevelType ===")
for k, v in sorted(lmap.items(), key=lambda x: x[1]):
    print(f"  {v:5d} = {k}")

print("\n=== SceneType ===")
for k, v in sorted(smap.items(), key=lambda x: x[1]):
    print(f"  {v:5d} = {k}")
