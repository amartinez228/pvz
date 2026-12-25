"""
inspect_plants_and_fusions.py — Disassembles remaining early fusion plant classes and
summarizes key mechanics from CreatePlant, Plant, Shooter, Producer, WallNut, PotatoMine, CherryBomb.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from il2cpp_toolkit import IL2CPPAnalyzer

OUT = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code")
a = IL2CPPAnalyzer()

# Find which classes handle PeaNut (1004), Cherryshooter (1001), SunBomb (1002), SunMine (1009), CherryMine (1162), SuperCherryShooter (1005), DoubleCherry (1008)
targets = [
    "CherryShooter", "SuperCherryShooter", "DoubleCherry", "SunBomb", "SunMine", "CherryMine",
    "Bullet_cherry", "Bullet_superCherry", "Bullet_potato_explode", "Bullet_smallSun",
    "PlantMixTreeManager", "MoveWay_peaNut", "DoubleShooter", "TwinFlower", "BigWallNut", "TallNut"
]
parts = []
for t in targets:
    if t not in a.name_to_tids:
        print(f"NOT FOUND TYPE: {t}")
        continue
    tid = a.name_to_tids[t][0]
    parts.append(a.dump_type(tid))
    for mid in a.type_methods.get(tid, []):
        mn = a.methods[mid]["name"]
        if mn != ".ctor":
            parts.append(a.disassemble_method(mid, max_bytes=16384))
(OUT / "disasm_more_fusions.txt").write_text("\n\n".join(parts), encoding="utf-8")
print("Wrote disasm_more_fusions.txt")

# Also search ALL Assembly-CSharp types for any class with "Nut" or "Pea" in name that inherits Shooter or WallNut
print("\n=== Classes mentioning Nut or Pea (tid < 4860) ===")
for tid in range(4860):
    fn = a.full_names[tid]
    if "<" not in fn and ("nut" in fn.lower() and "pea" in fn.lower() or fn in ("NutShooter", "PeaNut", "WallNutShooter", "SmallNut", "ShooterNut")):
        print(f"  tid={tid} {fn} methods={[a.methods[m]['name'] for m in a.type_methods.get(tid, [])]}")

# Check all overrides of Plant.OnMix across the entire binary!
print("\n=== All OnMix methods in Assembly-CSharp ===")
for mid, m in enumerate(a.methods):
    if m["name"] == "OnMix" and m["declaring_type"] < 4860:
        print(f"  {a.full_names[m['declaring_type']]}.OnMix  rva={a.method_addrs[mid]['rva']}")
