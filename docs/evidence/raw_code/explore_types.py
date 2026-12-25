import orjson
import re
import struct
from pathlib import Path

EVIDENCE_PATH = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code\rea_il2cpp_evidence.json")
META_PATH = Path(r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\il2cpp_data\Metadata\global-metadata.dat")
OUT_DIR = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code")

with open(EVIDENCE_PATH, "rb") as f:
    ev = orjson.loads(f.read())
nr = ev["records"][0]["normalized_result"]

images = nr["images"]
types = nr["types"]
fields = nr["fields"]
field_types = nr["field_types"]
methods = nr["methods"]
method_addrs = nr["method_addresses"]
return_types = nr["return_types"]
params = nr["parameters"]
param_types = nr["parameter_types"]
strings = nr["string_literals"]
sections = nr["sections"]

print("=== METADATA SECTIONS ===")
for s in sections:
    print(f"  {s['name']:36s} off=0x{s['offset']:08X} size=0x{s['size']:08X} ({s['size']})")

print("\n=== GAME IMAGES ===")
game_imgs = []
for idx, img in enumerate(images):
    if any(k in img["name"] for k in ("Assembly-CSharp", "NewPVZ", "Core")):
        print(f"  [{idx}] {img['name']}: type_start={img['type_start']}, type_count={img['type_count']}")
        game_imgs.append(img)

# Build type full name helper
def full_type_name(tid):
    t = types[tid]
    name = t["name"]
    decl = t["declaring_type"]
    if decl >= 0:
        return full_type_name(decl) + "+" + name
    ns = t["namespace"]
    return f"{ns}.{name}" if ns else name

# Search for relevant classes in Assembly-CSharp, NewPVZ, Core
keywords = [
    "Plant", "Mix", "TypeMgr", "CreatePlant", "Board", "Zombie", "InitZombie",
    "Level", "Wave", "Bullet", "Pea", "Sun", "Nut", "Potato", "Cherry",
    "Flash", "Lawn", "Grid", "Mouse", "Almanac", "Card", "Seed", "GameApp",
    "Data", "Config", "Rule", "Spawn", "Fusion", "Recipe", "Shooter", "Producer"
]
pat = re.compile("|".join(keywords), re.IGNORECASE)

matches = []
for img in game_imgs:
    start = img["type_start"]
    end = start + img["type_count"]
    for tid in range(start, end):
        fn = full_type_name(tid)
        if pat.search(fn):
            matches.append((img["name"], tid, fn, types[tid]["method_count"]))

with open(OUT_DIR / "type_inventory.txt", "w", encoding="utf-8") as f:
    for img_name, tid, fn, mc in matches:
        f.write(f"[{img_name}] tid={tid:5d} methods={mc:4d} {fn}\n")

print(f"\nWrote {len(matches)} matching types to type_inventory.txt")

# Print top core types (short names / no compiler generated '<>')
print("\n=== CORE TYPES (non-compiler-generated, exact/short matches) ===")
core_pats = re.compile(
    r"^(?:[\w.]*\.)?(?:Plant|PlantType|PlantData|MixData|TypeMgr|CreatePlant|CreateZombie|"
    r"Board|Zombie|ZombieType|ZombieData|InitZombieList|GameAPP|Mouse|Bullet|BulletType|"
    r"PeaShooter|Peashooter|SunFlower|Sunflower|WallNut|PotatoMine|CherryBomb|"
    r"Shooter|Producer|CardUI|Lawn|Grid|LevelData|Wave.*|TravelMgr|Almanac.*|"
    r"TypeConfiguration|PlaceManager|SunPea.*|PeaNut.*|CherryPea.*|.*Nut|.*Pea|"
    r"CustomLevelData|ZombieSpawner|PlantSpawner)$",
    re.IGNORECASE
)
for img_name, tid, fn, mc in matches:
    if "<" not in fn and core_pats.search(fn):
        print(f"  [{img_name}] tid={tid:5d} m={mc:4d} {fn}")

# Also dump all non-compiler-generated types in NewPVZ.dll and Core.dll
for img in game_imgs:
    if img["name"] != "Assembly-CSharp.dll":
        print(f"\n=== ALL NON-GENERATED TYPES IN {img['name']} (first 120) ===")
        cnt = 0
        for tid in range(img["type_start"], img["type_start"] + img["type_count"]):
            fn = full_type_name(tid)
            if "<" not in fn:
                cnt += 1
                if cnt <= 120:
                    print(f"  tid={tid:5d} m={types[tid]['method_count']:4d} {fn}")
        print(f"  Total non-generated in {img['name']}: {cnt}")
