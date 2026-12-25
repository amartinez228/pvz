import re
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from il2cpp_toolkit import IL2CPPAnalyzer

RAW_DIR = Path(__file__).parent
OUT_SUMMARY = RAW_DIR / "final_code_summary.txt"
OUT_DISASM = RAW_DIR / "disasm_remaining_details.txt"


def get_enum(az, name):
    tids = az.name_to_tids.get(name, [])
    if not tids:
        return {}
    tid = tids[0]
    m = {}
    for fid in az.type_fields.get(tid, []):
        d = az.decode_field_default(fid)
        if d is not None:
            m[d] = az.fields[fid]["name"]
    return m


def find_methods(az, type_name, method_name=None):
    res = []
    for tid in az.name_to_tids.get(type_name, []):
        for mid in az.type_methods.get(tid, []):
            if method_name is None or az.methods[mid]["name"] == method_name:
                res.append((tid, mid))
    return res


def main():
    az = IL2CPPAnalyzer()
    s_out = []
    d_out = []

    def slog(x=""):
        s_out.append(x)

    def dlog(x=""):
        d_out.append(x)

    z_enum = get_enum(az, "ZombieType")
    p_enum = get_enum(az, "PlantType")
    b_enum = get_enum(az, "BulletType")
    l_enum = get_enum(az, "LevelType")
    s_enum = get_enum(az, "SceneType")
    die_enum = get_enum(az, "Plant+DieReason")
    zk_enum = get_enum(az, "ZombieKind") or get_enum(az, "TypeMgr+ZombieKind")

    slog("=== 0. ENUMS ===")
    for ename, em in [("Plant+DieReason", die_enum), ("LevelType", l_enum), ("SceneType", s_enum), ("ZombieKind", zk_enum)]:
        slog(f"-- {ename} --")
        for k in sorted(em):
            slog(f"  {k} = {em[k]}")

    # Check TypeMgr enums / nested types
    for fn, tids in az.name_to_tids.items():
        if "ZombieKind" in fn or "ZombieTag" in fn or "ArmorType" in fn or "Difficulty" in fn:
            em = get_enum(az, fn)
            if em:
                slog(f"-- {fn} --")
                for k in sorted(em):
                    slog(f"  {k} = {em[k]}")

    slog("\n=== 1. CLASS SCHEMAS ===")
    for cname in ["Board", "InitZombieList", "BoardSpawner", "GameLevel.BoardConfig", "BoardData", "GameAPP", "GameData", "Zombie", "Plant", "AdvantureConfig", "AdvantureManager"]:
        if cname in az.name_to_tids:
            slog(az.dump_type(cname))
            slog("")
        else:
            slog(f"NOT FOUND: {cname}")

    # 2. Decode AdvantureZombieTypeSpawn jump table (0x8AAD60, 45 entries for level 1..45)
    slog("\n=== 2. InitZombieList.AdvantureZombieTypeSpawn JUMP TABLE (Levels 1..20) ===")
    jt_off = az.pe.rva_to_offset(0x8AAD60)
    img_base = az.pe.image_base
    case_vas = []
    for i in range(45):
        rel = struct.unpack_from("<i", az.pe.data, jt_off + i * 4)[0]
        case_vas.append((i + 1, img_base + rel))

    initz_text = (RAW_DIR / "disasm_initzombielist.txt").read_text(encoding="utf-8")
    adv_start = initz_text.find("; === InitZombieList.AdvantureZombieTypeSpawn")
    adv_end = initz_text.find("; === ", adv_start + 10)
    adv_block = initz_text[adv_start:adv_end if adv_end != -1 else len(initz_text)]
    addr_to_idx = {}
    parsed = []
    for ln in adv_block.splitlines():
        m = re.match(r"\s*([0-9a-f]+):\s+((?:[0-9a-f]{2}\s)+)\s*(.*)", ln)
        if m:
            va = int(m.group(1), 16)
            ins = m.group(3).strip()
            addr_to_idx[va] = len(parsed)
            parsed.append((va, ins))

    def trace_case(start_va, max_steps=160):
        zombies = []
        seen = set()
        cur_idx = addr_to_idx.get(start_va)
        cur_edx = None
        steps = 0
        while cur_idx is not None and steps < max_steps:
            steps += 1
            va, ins = parsed[cur_idx]
            if va in seen:
                break
            seen.add(va)
            if re.match(r"xor\s+edx,edx", ins):
                cur_edx = 0
            else:
                m_mov = re.match(r"mov\s+edx,0x([0-9a-f]+)", ins)
                if m_mov:
                    cur_edx = int(m_mov.group(1), 16)
            if "0x1818495d0" in ins or "0x180002f80" in ins:
                if cur_edx is not None:
                    zombies.append(cur_edx)
                if ins.startswith("jmp"):
                    break
            elif "AllowZombies" in ins or "AllowDay" in ins or "AllowNormal" in ins:
                zombies.append("CALL:" + ins.split(";;")[-1].strip())
                if ins.startswith("jmp"):
                    break
            elif ins.startswith("jmp "):
                m_j = re.search(r"0x([0-9a-f]+)", ins)
                if m_j:
                    tgt = int(m_j.group(1), 16)
                    if tgt in addr_to_idx:
                        cur_idx = addr_to_idx[tgt]
                        continue
                break
            elif ins.startswith("ret"):
                break
            cur_idx += 1
        return zombies

    for lvl, va in case_vas[:20]:
        zs = trace_case(va)
        desc = [f"{z_enum.get(z, '?')}({z})" if isinstance(z, int) else z for z in zs]
        slog(f"  Adv Level {lvl:2d} (VA 0x{va:x}): {', '.join(desc)}")

    # 3. Filter extracted_recipes.txt for all recipes involving Peashooter(0), SunFlower(1), CherryBomb(2), WallNut(3), PotatoMine(4)
    slog("\n=== 3. ALL EXTRACTED RECIPES INVOLVING BASE 5 PLANTS (0..4) ===")
    rec_text = (RAW_DIR / "extracted_recipes.txt").read_text(encoding="utf-8")
    base5 = {0, 1, 2, 3, 4}
    base_both = []
    base_one = []
    for ln in rec_text.splitlines():
        m = re.search(r"\((\d+)\)\s*\+.*\((\d+)\)\s*(?:->|<->)\s*.*\((\d+)\)", ln)
        if m:
            a, b, c = int(m.group(1)), int(m.group(2)), int(m.group(3))
            if a in base5 and b in base5:
                base_both.append(ln)
            elif a in base5 or b in base5 or c in {1000, 1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008, 1009, 1010, 1027, 1030, 1033, 1108, 1162, 255, 905}:
                base_one.append(ln)
    slog(f"-- Both ingredients in {{0..4}} ({len(base_both)} recipes) --")
    for x in base_both:
        slog("  " + x)
    slog(f"\n-- Related Tier-2 / WallNut / TallNut / Early Fusion recipes (first 80 of {len(base_one)}) --")
    for x in base_one:
        # Show ordered recipes or ones involving early fusions (1000..1010, 1027, 1030, 1033, 1108, 1162, 255, 905)
        if any(k in x for k in ["(1000)", "(1001)", "(1002)", "(1003)", "(1004)", "(1005)", "(1006)", "(1007)", "(1008)", "(1009)", "(1010)", "(1027)", "(1030)", "(1033)", "(1108)", "(1162)", "(255)", "(905)", "Ordered"]):
            slog("  " + x)

    # 4. Disassemble remaining targeted methods
    targets = [
        ("InitZombieList", "SetAllowZombieTypeSpawn"),
        ("InitZombieList", "NewAdvSpawner"),
        ("InitZombieList", "PickZombie"),
        ("InitZombieList", "GetPoint"),
        ("InitZombieList", "AddZombieToList"),
        ("InitZombieList", "AllowZombies"),
        ("Board", ".ctor"),
        ("Board", "SunUpdate"),
        ("Board", "NewZombieUpdate"),
        ("BoardSpawner", "GetRandomRow"),
        ("BoardSpawner", "GetAvaliableRows"),
        ("MapData_cs", "SceneSettings"),
        ("AdvantureConfig", "Advanture2Setting"),
        ("AdvantureConfig", ".cctor"),
        ("AdvantureManager", "OnBoardStart"),
        ("Zombie", "get_CurrentFirstHealth"),
        ("Zombie", "InitHealth"),
        ("Zombie", "TakeDamage"),
        ("Zombie", "FirstArmorTakeDamage"),
        ("Zombie", "SecondArmorTakeDamage"),
        ("Zombie", "ApplyRootMotion"),
        ("Zombie", "HandleRootMotion"),
        ("Zombie", "Move"),
        ("Zombie", "Update"),
        ("Zombie", "Tick"),
        ("Zombie", "GetMoveSpeed"),
        ("Zombie", "AnimAttack"),
        ("Zombie", "EatPlant"),
        ("Zombie", "Attack"),
        ("Plant", "TakeDamage"),
        ("Mouse", "TryRepairPlant"),
        ("Lawnf", "IsBasicPlant"),
        ("Lawnf", "IsSecondPlant"),
        ("Lawnf", "IsSuperPlant"),
        ("Lawnf", "IsUltiPlant"),
        ("TypeMgr", "GetZombieKind"),
        ("TypeMgr", "IsHybridZombie"),
        ("TypeMgr", "IsPlantZombie"),
        ("TypeMgr", "IsLeaderZombie"),
        ("Bullet_cherry", "HitZombie"),
        ("Bullet_superCherry", "HitZombie"),
        ("Bullet_nut", "HitZombie"),
        ("Bullet_potato", "HitZombie"),
        ("Bullet_potato_explode", "HitZombie"),
        ("MoveWay_peaNut", "MoveUpdate"),
        ("CherryMine", "ExplodeOnContact"),
    ]

    # Also auto-discover Zombie methods matching RootMotion / Eat / Attack / Speed / TakeDamage
    for tid in az.name_to_tids.get("Zombie", []):
        for mid in az.type_methods.get(tid, []):
            nm = az.methods[mid]["name"]
            if any(k in nm for k in ["RootMotion", "Eat", "Bite", "Speed", "Flash", "FirstArmor", "SecondArmor", "TakeDamage", "Health"]):
                if ( "Zombie", nm ) not in targets:
                    targets.append(("Zombie", nm))

    seen_mids = set()
    for tname, mname in targets:
        matches = find_methods(az, tname, mname)
        if not matches:
            dlog(f"; [NOT FOUND] {tname}.{mname}")
            continue
        for tid, mid in matches:
            if mid in seen_mids:
                continue
            seen_mids.add(mid)
            dlog(az.disassemble_method(mid, max_bytes=8192))
            dlog("")

    # Also disassemble Board.SetUniqueLevel Adventure branch (0x48D8EA..0x48DB10) specifically!
    dlog("; === Board.SetUniqueLevel Adventure branch (RVA 0x48D8EA..0x48DB10) ===")
    import subprocess
    cmd = [
        r"C:\Users\Adria\scoop\apps\tdm-gcc\current\bin\objdump.EXE",
        "-d", "-M", "intel",
        f"--start-address=0x{img_base + 0x48D8EA:x}",
        f"--stop-address=0x{img_base + 0x48DB10:x}",
        str(az.pe.path),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    dlog(res.stdout)

    OUT_SUMMARY.write_text("\n".join(s_out), encoding="utf-8")
    OUT_DISASM.write_text("\n".join(d_out), encoding="utf-8")
    print(f"Wrote {len(s_out)} lines to {OUT_SUMMARY} and {len(d_out)} lines to {OUT_DISASM}")


if __name__ == "__main__":
    main()
