"""
analyze_waves_zombies_fusions.py — Clean UTF-8 summaries of Goal 1 (fusion behaviors)
and Goal 2 (Adventure 1-5 waves, dynamic wave advancement, zombie stats/speed/DPS).
"""
import sys
import re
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

def disasm(t, m, max_bytes=32768):
    out = []
    for mid in a.type_methods.get(a.name_to_tids.get(t, [-1])[0], []):
        if a.methods[mid]["name"] == m:
            out.append(a.disassemble_method(mid, max_bytes=max_bytes))
    return "\n\n".join(out)

# 1. Summarize base & fusion plant behaviors cleanly (from disasm_fusion_and_plants + disasm_more_fusions + NutShooter)
fusion_specs = [
    ("WallNut", "ReplaceSprite"),
    ("PotatoMine", "Awake"), ("PotatoMine", "PotatoUpdate"), ("PotatoMine", "Explode"),
    ("CherryBomb", "Start"), ("CherryBomb", "Bomb"),
    ("PeaSunFlower", "Shoot1"), ("PeaSunFlower", "PeaSunProduceUpdate"), ("PeaSunFlower", "ProduceSun"),
    ("CherryShooter", "Shoot1"), ("SuperCherryShooter", "Shoot1"), ("DoubleCherry", "Shoot1"),
    ("CherryNut", "DieEvent"),
    ("PotatoNut", "Tick"), ("PotatoNut", "ReplaceSprite"), ("PotatoNut", "Explode"), ("PotatoNut", "DieEvent"),
    ("SunNut", "ReplaceSprite"), ("SunNut", "DieEvent"),
    ("PeaMine", "AnimShoot"), ("PeaMine", "SetInterval"), ("PeaMine", "DieEvent"), ("PeaMine", "BombEffect"),
    ("SunBomb", "Bomb"), ("SunMine", "Explode"), ("CherryMine", "Explode"),
    ("Bullet_cherry", "HitZombie"), ("Bullet_superCherry", "HitZombie"),
    ("Bullet_potato_explode", "HitZombie"), ("Bullet_smallSun", "HitZombie"),
    ("Mouse", "TryRepairPlant"),
]
lines_out = []
for t, m in fusion_specs:
    d = disasm(t, m, max_bytes=16384)
    if not d:
        lines_out.append(f"; NOT FOUND: {t}.{m}")
        continue
    dlines = d.splitlines()
    lines_out.append(dlines[0])
    for l in dlines[1:]:
        if any(k in l for k in ("CALL ", "f32=", "STR[", "0x708", "0x3e8", "0x12c", "0x278", "0x279", "0x288", "0x28c", "0x1f0", "0xfc", "0x100", "0x108", "0x154", "0x158", "0x3f000000", "0x41700000", "0x40a00000", "0x3f800000", "0x40000000", "0x40400000", "0x41200000", "0x41a00000", "0x41c80000", "0x42480000", "mov    DWORD PTR [rsp+0x20]", "mov    DWORD PTR [rsp+0x28]", "mov    edx,0x", "mov    r8d,0x", "mov    r9d,0x", "mov    ecx,0x", "imul   ")):
            if "UnityEngine.Object.op_" not in l and "WaitForUpdate" not in l:
                lines_out.append("  " + l.strip())
(OUT / "summary_fusions_clean.txt").write_text("\n".join(lines_out), encoding="utf-8")
print("Wrote summary_fusions_clean.txt")

# 2. Dump WaveManager, BoardConfig..ctor, Board.NewZombieUpdate, Board.UpdateZombieHealth, Board.HugeWaveEvent, Board.SunUpdate, Board.get_CanStartNextWave, Board.StartNextWave, Board.Start, Board.SetUniqueLevel
wave_specs = [
    ("WaveManager", "InitAdvWave"),
    ("WaveManager", "GetNewAdvantureMaxWave"),
    ("WaveManager", "GetMaxWave"),
    ("GameLevel.BoardConfig", ".ctor"),
    ("Board", "NewZombieUpdate"),
    ("Board", "UpdateZombieHealth"),
    ("Board", "HugeWaveEvent"),
    ("Board", "SunUpdate"),
    ("Board", "get_CanStartNextWave"),
    ("Board", "StartNextWave"),
    ("Board", "SetUniqueLevel"),
]
parts = [disasm(t, m, max_bytes=32768) for t, m in wave_specs]
(OUT / "disasm_board_waves.txt").write_text("\n\n".join(parts), encoding="utf-8")
print("Wrote disasm_board_waves.txt")

# 3. Dump InitZombieList methods for Adventure 1-5 & point system
izl_specs = [
    ("InitZombieList", "InitZombie"),
    ("InitZombieList", "AdvantureZombieTypeSpawn"),
    ("InitZombieList", "NewAdvSpawner"),
    ("InitZombieList", "GetPoint"),
    ("InitZombieList", "AddZombieToList"),
    ("InitZombieList", "PickZombie"),
    ("InitZombieList", "AllowNormal"),
    ("InitZombieList", "AllowDayNormal"),
    ("InitZombieList", "AllowDay"),
    ("BoardSpawner", "SummonZombies"),
]
parts = [disasm(t, m, max_bytes=49152) for t, m in izl_specs]
(OUT / "disasm_initzombielist.txt").write_text("\n\n".join(parts), encoding="utf-8")
print("Wrote disasm_initzombielist.txt")

# 4. Dump Zombie stats/speed/DPS/armor/flash methods
z_specs = [
    ("ZombieDataManager", "LoadData"),
    ("ZombieDataManager+ZombieData", "LoadData"),
    ("CreateZombie", "GetZombieData"),
    ("CreateZombie", "SetZombie"),
    ("Zombie", "Start"),
    ("Zombie", "InitArmor"),
    ("Zombie", "AttackUpdate"),
    ("Zombie", "AttackPlant"),
    ("Zombie", "MoveUpdate"),
    ("Zombie", "UpdateSpeed"),
    ("Zombie", "OnAnimatorMove"),
    ("Zombie", "ApplyDamageCore"),
    ("Zombie", "BodyTakeDamage"),
    ("Zombie", "FirstArmorTakeDamage"),
    ("Zombie", "SecondArmorTakeDamage"),
    ("TypeMgr", "GetZombieKind"),
]
parts = [disasm(t, m, max_bytes=32768) for t, m in z_specs]
(OUT / "disasm_zombie_core.txt").write_text("\n\n".join(parts), encoding="utf-8")
print("Wrote disasm_zombie_core.txt")
