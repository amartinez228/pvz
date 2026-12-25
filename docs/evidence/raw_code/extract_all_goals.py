"""
extract_all_goals.py — Batch disassembles all target methods for Goals 1, 2, and 3
from GameAssembly.dll using rea-linked RVAs + full-method .pdata bounds + string/float annotations.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from il2cpp_toolkit import IL2CPPAnalyzer

OUT = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code")
a = IL2CPPAnalyzer()

def find_mids(tname, mname, param_count=None):
    res = []
    for tid in a.name_to_tids.get(tname, []):
        for mid in a.type_methods.get(tid, []):
            if a.methods[mid]["name"] == mname:
                if param_count is None or len(a.method_params.get(mid, [])) == param_count:
                    res.append(mid)
    return res

def dump_list(filename, specs, max_bytes=32768):
    parts = []
    for spec in specs:
        tname, mname = spec[0], spec[1]
        pc = spec[2] if len(spec) > 2 else None
        mids = find_mids(tname, mname, pc)
        if not mids:
            parts.append(f"; NOT FOUND: {tname}.{mname} (pc={pc})")
        else:
            for mid in mids:
                parts.append(a.disassemble_method(mid, max_bytes=max_bytes))
    (OUT / filename).write_text("\n\n".join(parts), encoding="utf-8")
    print(f"Wrote {filename} ({len(parts)} sections)")

# First locate fusion plant & bullet & level classes
print("=== Fusion & Bullet & Adventure Level Classes ===")
for kw in ("CherryShooter", "PeaNut", "SunBomb", "SunMine", "DoubleCherry", "CherryMine",
           "CreateBullet", "Bullet_cherry", "Bullet_superCherry", "Bullet_potato", "Bullet_smallSun",
           "Advanture", "NewAdv", "LevelManager", "Sun", "Cone", "Bucket"):
    hits = [fn for tid, fn in enumerate(a.full_names) if tid < 4860 and "<" not in fn and kw.lower() in fn.lower()]
    if hits:
        print(f"  {kw}: {hits[:12]}")

# Dump Group 1: Full CreatePlant.SetPlant + SetPlantAttributes + base/fusion plant classes
dump_list("disasm_fusion_and_plants.txt", [
    ("CreatePlant", "SetPlant"),
    ("CreatePlant", "SetPlantAttributes"),
    ("Mouse", "TryRepairPlant"),
    ("PeaShooter", "Shoot1"),
    ("Shooter", "FixedUpdate"),
    ("Shooter", "Tick"),
    ("Shooter", "AnimShoot"),
    ("Shooter", "OnShoot"),
    ("Shooter", "Shoot1"),
    ("Producer", "ProducerUpdate"),
    ("Producer", "ProduceSun"),
    ("WallNut", "TakeDamage"),
    ("WallNut", "ReplaceSprite"),
    ("PotatoMine", "Awake"),
    ("PotatoMine", "PotatoUpdate"),
    ("PotatoMine", "AnimStartRise"),
    ("PotatoMine", "Explode"),
    ("PotatoMine", "SetFlash"),
    ("CherryBomb", "Start"),
    ("CherryBomb", "Bomb"),
    ("PeaSunFlower", "Tick"),
    ("PeaSunFlower", "Shoot1"),
    ("PeaSunFlower", "PeaSunProduceUpdate"),
    ("PeaSunFlower", "ProduceSun"),
    ("CherryNut", "DieEvent"),
    ("PotatoNut", "Tick"),
    ("PotatoNut", "ReplaceSprite"),
    ("PotatoNut", "DieEvent"),
    ("PotatoNut", "Explode"),
    ("SunNut", "TakeDamage"),
    ("SunNut", "ReplaceSprite"),
    ("SunNut", "DieEvent"),
    ("PeaMine", "Tick"),
    ("PeaMine", "AnimShoot"),
    ("PeaMine", "SetInterval"),
    ("PeaMine", "DieEvent"),
    ("PeaMine", "BombEffect"),
    ("Plant", "PlantShootUpdate"),
    ("Plant", "UpdateAttackCountDown"),
    ("Plant", "get_WorkSpeed"),
    ("Plant", "Recover"),
    ("Plant", "TakeDamage"),
], max_bytes=40960)

# Dump Group 2: Waves, Board, InitZombieList, Zombie stats/combat/movement
dump_list("disasm_waves_and_zombies.txt", [
    ("WaveManager", "GetMaxWave"),
    ("WaveManager", "InitAdvWave"),
    ("WaveManager", "GetNewAdvantureMaxWave"),
    ("InitZombieList", "InitZombie"),
    ("InitZombieList", "AdvantureZombieTypeSpawn"),
    ("InitZombieList", "NewAdvSpawner"),
    ("InitZombieList", "GetPoint"),
    ("InitZombieList", "AddZombieToList"),
    ("InitZombieList", "PickZombie"),
    ("InitZombieList", "AllowDayNormal"),
    ("InitZombieList", "AllowDay"),
    ("InitZombieList", "AllowNormal"),
    ("GameLevel.BoardConfig", ".ctor"),
    ("Board", "Awake"),
    ("Board", "Start"),
    ("Board", "SetUniqueLevel"),
    ("Board", "NewZombieUpdate"),
    ("Board", "UpdateZombieHealth"),
    ("Board", "HugeWaveEvent"),
    ("Board", "SunUpdate"),
    ("Board", "get_CanStartNextWave"),
    ("Board", "StartNextWave"),
    ("BoardSpawner", "SummonZombies"),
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
    ("Zombie", "BodyTakeDamage"),
    ("Zombie", "FirstArmorTakeDamage"),
    ("Zombie", "SecondArmorTakeDamage"),
    ("TypeMgr", "GetZombieKind"),
], max_bytes=40960)

# Dump Group 3: Hit-flash, Grid geometry, Bullets
dump_list("disasm_flash_grid_bullets.txt", [
    ("Plant", "FlashOnce"),
    ("Plant", "FlashUpdate"),
    ("Plant", "SetBrightness"),
    ("Zombie", "OnTakeDamage"),
    ("Zombie", "FlashUpdate"),
    ("Zombie", "SetBrightness"),
    ("FlashEffect", "Main"),
    ("FlashEffect", "OnFixedUpdate"),
    ("FlashEffect", "SetBrightness"),
    ("Core.GameMaterial", ".cctor"),
    ("Core.GameMaterial", "SetBrightness"),
    ("Board", "SetBoundaries"),
    ("GridSystem", "get_ColumnCount"),
    ("GridSystem", "get_RowCount"),
    ("GridSystem", "get_ColumnWidth"),
    ("GridSystem", "get_GridMinX"),
    ("GridSystem", "get_GridMaxX"),
    ("GridSystem", "get_GridMinY"),
    ("GridSystem", "get_GridMaxY"),
    ("Mouse", "GetBoxXFromColumn"),
    ("Mouse", "GetBoxYFromRow"),
    ("Mouse", "GetColumnFromX"),
    ("Mouse", "GetRowFromY"),
    ("Lawnf", "GetBoxXFromColumn"),
    ("Lawnf", "GetBoxYFromRow"),
    ("Lawnf", "GetColumnFromX"),
    ("Lawnf", "GetRowFromY"),
    ("Lawnf", "GetPlantPosition"),
    ("CreateBullet", "SetBullet"),
    ("Bullet", "InitData"),
    ("Bullet", "RightUpdate"),
    ("Bullet", "Tick"),
    ("Bullet", ".ctor"),
    ("Bullet_pea", "HitZombie"),
    ("Bullet_nut", "HitZombie"),
], max_bytes=32768)
