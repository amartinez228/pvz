"""
decode_waves_and_zombies.py — Decodes exact WaveManager tables, Adventure 1-5 spawns,
Board dynamic wave thresholds, starting sun, and Zombie speed/DPS/HP/armor/flash mechanics.
"""
import sys
import struct
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from il2cpp_toolkit import IL2CPPAnalyzer

OUT = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code")
a = IL2CPPAnalyzer()

def get_enum_rev(ename):
    tid = a.name_to_tids[ename][0]
    return {a.decode_field_default(fid): a.fields[fid]["name"]
            for fid in a.type_fields.get(tid, []) if a.fields[fid]["name"] != "value__"}

pt_rev = get_enum_rev("PlantType")
zt_rev = get_enum_rev("ZombieType")

# 1. Decode WaveManager.InitAdvWave switch table (RVA 0x961520)
# idx = level - 1 (0..44), byte table at RVA 0x9615dc, dword target table at RVA 0x9615cc
# target RVAs: 0x961589 -> 10, 0x961576 -> 20, 0x96157d -> 30, 0x961584 -> 40
print("=== WaveManager.InitAdvWave (LevelType.Advanture, ZhouMu <= 1) ===")
case_rva_to_waves = {0x961589: 10, 0x961576: 20, 0x96157d: 30, 0x961584: 40}
for lvl in range(1, 16):
    idx = lvl - 1
    b = a.pe.read_va(a.pe.image_base + 0x9615dc + idx, 1)[0]
    target_rva = a.pe.read_u32(a.pe.image_base + 0x9615cc + b * 4)
    w = case_rva_to_waves.get(target_rva, f"unknown(0x{target_rva:x})")
    print(f"  Adv Level {lvl:2d}: case={b} target=0x{target_rva:x} -> maxWave={w}")

# 2. Decode WaveManager.GetNewAdvantureMaxWave switch table (RVA 0x9614b0)
print("\n=== WaveManager.GetNewAdvantureMaxWave (LevelType.NewAdvanture) ===")
na_map = {0x9614f4: 10, 0x9614e2: 20, 0x9614e8: 30, 0x9614ee: 40}
for lvl in range(1, 10):
    rem = (lvl - 1) % 9
    target_rva = a.pe.read_u32(a.pe.image_base + 0x9614fc + rem * 4)
    w = na_map.get(target_rva, f"unknown(0x{target_rva:x})")
    print(f"  NewAdv Level {lvl:2d} (rem={rem}): target=0x{target_rva:x} -> maxWave={w}")

# 3. Also check if GameLevel.LevelManager has registered LevelData classes for Advanture 1..5!
print("\n=== GameLevel subclasses in Assembly-CSharp ===")
for tid in range(4860):
    fn = a.full_names[tid]
    if fn.startswith("GameLevel.") and "<" not in fn and ("Adv" in fn or "Level" in fn or "Day" in fn or "1" in fn or "Manager" in fn):
        print(f"  tid={tid:4d} m={a.types[tid]['method_count']:3d} {fn}")

# 4. Also inspect Board.Start, Board.Awake, Board.UpdateZombieHealth, Board.SunUpdate, Board.NewZombieUpdate tail, BoardSpawner.SummonZombies
def disasm_m(t, m, max_bytes=32768):
    out = []
    for mid in a.type_methods.get(a.name_to_tids.get(t, [-1])[0], []):
        if a.methods[mid]["name"] == m:
            out.append(a.disassemble_method(mid, max_bytes=max_bytes))
    return "\n\n".join(out)

extra = [
    ("Board", "Awake"),
    ("Board", "Start"),
    ("Board", "UpdateZombieHealth"),
    ("Board", "SunUpdate"),
    ("Board", "get_CanStartNextWave"),
    ("Board", "StartNextWave"),
    ("Board", "SetUniqueLevel"),
    ("BoardSpawner", "SummonZombies"),
    ("AdvantureConfig", "GetMaxWave"),
    ("GameLevel.LevelManager", ".cctor"),
]
parts = []
for t, m in extra:
    d = disasm_m(t, m)
    if d:
        parts.append(d)
    else:
        parts.append(f"; NOT FOUND: {t}.{m}")
(OUT / "disasm_board_start_sun_health.txt").write_text("\n\n".join(parts), encoding="utf-8")
print("\nWrote disasm_board_start_sun_health.txt")
