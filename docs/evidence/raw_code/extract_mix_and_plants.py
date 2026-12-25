"""
extract_mix_and_plants.py — Disassembles MixData, CreatePlant fusion logic, PlantDataManager,
and core plant/fusion classes from GameAssembly.dll using rea-linked RVAs + objdump.
"""
import sys
import re
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from il2cpp_toolkit import IL2CPPAnalyzer

OUT = Path(r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_code")
a = IL2CPPAnalyzer()

# Build PlantType value -> name map
def get_enum_rev(ename):
    tid = a.name_to_tids[ename][0]
    rev = {}
    for fid in a.type_fields.get(tid, []):
        fn = a.fields[fid]["name"]
        if fn == "value__": continue
        v = a.decode_field_default(fid)
        rev[v] = fn
    return rev

pt_rev = get_enum_rev("PlantType")
zt_rev = get_enum_rev("ZombieType")
bt_rev = get_enum_rev("BulletType")

def find_mid(tname, mname, param_count=None):
    for tid in a.name_to_tids.get(tname, []):
        for mid in a.type_methods.get(tid, []):
            if a.methods[mid]["name"] == mname:
                if param_count is None or len(a.method_params.get(mid, [])) == param_count:
                    return mid
    return None

def dump_methods(filename, specs, max_bytes=32768):
    parts = []
    for spec in specs:
        tname, mname = spec[0], spec[1]
        pc = spec[2] if len(spec) > 2 else None
        mid = find_mid(tname, mname, pc)
        if mid is None:
            parts.append(f"; NOT FOUND: {tname}.{mname}")
        else:
            parts.append(a.disassemble_method(mid, max_bytes=max_bytes))
    (OUT / filename).write_text("\n\n".join(parts), encoding="utf-8")
    print(f"Wrote {filename}")

# 1. Disassemble ALL MixData methods to parse EVERY single AddRecipe / AddOrderedRecipe call!
mix_tid = a.name_to_tids["MixData"][0]
mix_specs = [("MixData", a.methods[mid]["name"], len(a.method_params.get(mid, []))) for mid in a.type_methods[mix_tid]]
dump_methods("disasm_MixData.txt", mix_specs, max_bytes=131072)

# Parse AddRecipe(ecx=a, edx=b, r8d=c) and AddOrderedRecipe(ecx=a, edx=b, r8d=c) from disasm_MixData.txt!
mix_asm = (OUT / "disasm_MixData.txt").read_text(encoding="utf-8")
recipes = []
cur_fn = None
regs = {}
for line in mix_asm.splitlines():
    if line.startswith("; ==="):
        cur_fn = line
        regs = {}
        continue
    # Track simple mov/xor reg, imm32 (eax, ecx, edx, r8d, ebx, esi, edi, ebp, r9d..r15d)
    # Note x64 Windows ABI: arg1=ecx, arg2=edx, arg3=r8d
    m_xor = re.search(r"\bxor\s+(e[abcd]x|e[sd]i|ebp|r\d+d?),\s*\1\b", line)
    if m_xor:
        regs[m_xor.group(1)] = 0
    m_mov_imm = re.search(r"\bmov\s+(e[abcd]x|e[sd]i|ebp|r\d+d?),\s*0x([0-9a-fA-F]+)\b", line)
    if m_mov_imm:
        r, v = m_mov_imm.group(1), int(m_mov_imm.group(2), 16)
        if v >= 0x80000000: v -= 0x100000000
        regs[r] = v
    m_mov_reg = re.search(r"\bmov\s+(e[abcd]x|e[sd]i|ebp|r\d+d?),\s*(e[abcd]x|e[sd]i|ebp|r\d+d?)\b", line)
    if m_mov_reg:
        dst, src = m_mov_reg.group(1), m_mov_reg.group(2)
        if src in regs:
            regs[dst] = regs[src]
    m_lea = re.search(r"\blea\s+(e[abcd]x|e[sd]i|ebp|r\d+d?),\s*\[(e[abcd]x|e[sd]i|ebp|r\d+d?)\+0x([0-9a-fA-F]+)\]", line)
    if m_lea:
        dst, src, off = m_lea.group(1), m_lea.group(2), int(m_lea.group(3), 16)
        if src in regs:
            regs[dst] = regs[src] + off
    if "CALL MixData.AddRecipe" in line or "CALL MixData.AddOrderedRecipe" in line:
        kind = "ORDERED" if "AddOrderedRecipe" in line else "SYMMETRIC"
        a_val = regs.get("ecx")
        b_val = regs.get("edx")
        c_val = regs.get("r8d")
        addr_m = re.match(r"^\s*([0-9a-fA-F]+):", line)
        va = addr_m.group(1) if addr_m else "?"
        recipes.append((cur_fn, va, kind, a_val, b_val, c_val))
        # Volatile regs cleared after call
        for vr in ("eax", "ecx", "edx", "r8d", "r9d", "r10d", "r11d"):
            regs.pop(vr, None)

with open(OUT / "extracted_recipes.txt", "w", encoding="utf-8") as f:
    f.write(f"Total MixData AddRecipe/AddOrderedRecipe calls parsed: {len(recipes)}\n\n")
    for cur_fn, va, kind, av, bv, cv in recipes:
        an = pt_rev.get(av, str(av))
        bn = pt_rev.get(bv, str(bv))
        cn = pt_rev.get(cv, str(cv))
        f.write(f"[{kind:9s}] 0x{va} | ({av}) {an} + ({bv}) {bn} -> ({cv}) {cn}   // {cur_fn}\n")

print(f"Parsed {len(recipes)} recipes! Priority base plants (0..4) recipes:")
for cur_fn, va, kind, av, bv, cv in recipes:
    if av in (0, 1, 2, 3, 4) and bv in (0, 1, 2, 3, 4):
        print(f"  [{kind:9s}] 0x{va} | {pt_rev.get(av)}({av}) + {pt_rev.get(bv)}({bv}) -> {pt_rev.get(cv)}({cv})")
print("\nRecipes involving base (0..4) + early fusion (1000..1010, 1162):")
early = {0, 1, 2, 3, 4, 1000, 1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008, 1009, 1010, 1162}
for cur_fn, va, kind, av, bv, cv in recipes:
    if (av in early and bv in early) and not (av in (0,1,2,3,4) and bv in (0,1,2,3,4)):
        print(f"  [{kind:9s}] 0x{va} | {pt_rev.get(av)}({av}) + {pt_rev.get(bv)}({bv}) -> {pt_rev.get(cv)}({cv})")

# 2. Disassemble CreatePlant fusion/HP inheritance & PlantDataManager
dump_methods("disasm_CreatePlant_PlantData.txt", [
    ("CreatePlant", "CheckMix"),
    ("CreatePlant", "SetPlant"),
    ("CreatePlant", "SetPlantAttributes"),
    ("CreatePlant", "MixEvent"),
    ("CreatePlant", "MixFail"),
    ("PlantDataManager", "Init"),
    ("PlantDataManager", "GetPlantData"),
    ("PlantDataAsset", "CreateRuntimeData"),
    ("Lawnf", "IsBasicPlant"),
    ("Lawnf", "IsSecondPlant"),
    ("Lawnf", "IsSuperPlant"),
    ("Lawnf", "IsUltiPlant"),
], max_bytes=32768)
