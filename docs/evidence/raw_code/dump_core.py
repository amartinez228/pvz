import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import re
from il2cpp_toolkit import IL2CPPAnalyzer

OUT = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code")
a = IL2CPPAnalyzer()
print("MetadataReg:", a.metadata_reg)

# 1. Dump key enums in full
enums = ["PlantType", "ZombieType", "BulletType", "Core.MaterialType", "LevelType", "GameMode", "NewPVZ.PlantType", "NewPVZ.ZombieType", "NewPVZ.BulletType"]
with open(OUT / "enums_dump.txt", "w", encoding="utf-8") as f:
    for e in enums:
        if e in a.name_to_tids:
            f.write(a.dump_type(e) + "\n\n")
        else:
            f.write(f"// NOT FOUND: {e}\n\n")
print("Wrote enums_dump.txt")

# 2. Search for all classes containing PlantData, ZombieData, LevelData, SunPea, PeaNut, CherryPea, PeaSun, Nut, Mix, Spawn, Wave, Flash, Lawnf
search_terms = ["PlantData", "ZombieData", "SunPea", "PeaSun", "PeaNut", "CherryPea", "PotatoNut", "CherryNut", "SunNut", "PeaMine", "Explosive", "MixData", "TypeMgr", "InitZombieList", "WaveManager", "LevelData", "Lawnf", "Material", "Flash", "Almanac", "CreatePlant", "CreateZombie", "GameAPP"]
with open(OUT / "targeted_types.txt", "w", encoding="utf-8") as f:
    for term in search_terms:
        f.write(f"=== SEARCH: {term} ===\n")
        for tid, fn in enumerate(a.full_names):
            if "<" not in fn and term.lower() in fn.lower():
                # Only Assembly-CSharp, NewPVZ, Core
                if tid < 4860 or (14359 <= tid < 14359 + 247) or (15791 <= tid < 15791 + 24):
                    f.write(f"  tid={tid:5d} m={a.types[tid]['method_count']:4d} f={len(a.type_fields.get(tid,[])):3d} {fn}\n")
        f.write("\n")
print("Wrote targeted_types.txt")

# 3. Dump core gameplay classes (fields + method signatures + RVAs)
core_classes = [
    "Plant", "MixData", "CreatePlant", "TypeMgr", "Board", "Zombie", "CreateZombie",
    "InitZombieList", "WaveManager", "Bullet", "Bullet_pea", "Bullet_nut",
    "PeaShooter", "Shooter", "SunFlower", "Producer", "WallNut", "PotatoMine", "CherryBomb",
    "CherryNut", "PotatoNut", "SunNut",
    "Mouse", "Core.Lawnf", "Core.GameMaterial", "GameAPP", "LevelData", "GameLevel.LevelData",
    "AlmanacData.AlmanacDataLoader", "AlmanacData.PlantInfo", "AlmanacData.ZombieInfo",
    "TypeConfiguration", "CardUI"
]
with open(OUT / "core_classes_dump.txt", "w", encoding="utf-8") as f:
    for c in core_classes:
        if c in a.name_to_tids:
            f.write(a.dump_type(c) + "\n\n")
        else:
            f.write(f"// NOT FOUND: {c}\n\n")
print("Wrote core_classes_dump.txt")

# 4. Also search string literals for interesting asset paths / JSON / Almanac / Shader property names (_Flash, _Brightness, etc.)
with open(OUT / "interesting_strings.txt", "w", encoding="utf-8") as f:
    f.write("=== SHADER / MATERIAL / FLASH STRINGS ===\n")
    for idx, s in enumerate(a.strings):
        val = s["value"]
        if val and (val.startswith("_") and any(k in val.lower() for k in ("flash", "bright", "color", "hit", "glow", "white", "alpha", "tint", "red", "light", "hurt", "overlay"))
                    or any(k in val.lower() for k in ("almanac", "plantdata", "zombiedata", "mixdata", "leveldata", ".json", ".csv", "resources/", "streamingassets", "shader"))):
            f.write(f"  [{idx:5d}] {val!r}\n")
print("Wrote interesting_strings.txt")
