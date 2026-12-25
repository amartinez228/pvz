"""Final micro-check for:
1. Fusion VFX particle spawn (CreatePlant.CheckMix, SetPlant, DestoryParticle, MixFail) + MixData lookup argument order
2. Exact Board.theSun initialization (UIMgr.EnterGame, SceneManager..cctor, xrefs to Board.SetSun, Board prefab check in raw_assets)
3. WallNut repair check (WallNut.TakeDamage, Mouse.TryToSetPlantByCard, Plant.FlashOnce callers)
"""
import os
import re
import struct
import sys

ROOT = r"c:\Users\Adria\Desktop\pvz-remake"
RAW_CODE = os.path.join(ROOT, "docs", "evidence", "raw_code")
sys.path.insert(0, RAW_CODE)

from il2cpp_toolkit import IL2CPPAnalyzer

az = IL2CPPAnalyzer()
pe = az.pe
out = []

# 1. Scan .text for direct CALLs (E8 rel32) to Board.SetSun (0x48b240), ParticleManager.SetParticle (0x4df7a0),
#    ParticleManager.Spawn (0x4df880 / 0x4dfb00), and Plant.FlashOnce (0x4f0180)
def find_callers(target_rva, limit=30):
    target_va = pe.image_base + target_rva
    callers = []
    text_sec = [s for s in pe.sections if s[0] == ".text"][0]
    _, vaddr, vsize, raw_ptr, raw_size = text_sec
    buf = pe.data[raw_ptr : raw_ptr + raw_size]
    import bisect
    for i in range(len(buf) - 5):
        if buf[i] in (0xE8, 0xE9):
            rel = struct.unpack_from("<i", buf, i + 1)[0]
            cur_va = pe.image_base + vaddr + i
            dst = cur_va + 5 + rel
            if dst == target_va:
                # find owning method
                idx = bisect.bisect_right(az.sorted_method_vas, cur_va) - 1
                if idx >= 0:
                    mva = az.sorted_method_vas[idx]
                    mids = az.va_to_methods[mva]
                    mnames = [f"{az.full_names[az.methods[m]['declaring_type']]}.{az.methods[m]['name']}" for m in mids[:2]]
                else:
                    mnames = ["<unknown>"]
                callers.append((cur_va, mnames))
                if len(callers) >= limit:
                    break
    return callers

for label, rva in [
    ("Board.SetSun", 0x48B240),
    ("Plant.FlashOnce", 0x4F0180),
    ("MixData.GetMixData", None),
]:
    if rva is None:
        continue
    cs = find_callers(rva, limit=40)
    out.append(f"=== CALLERS OF {label} (RVA 0x{rva:X}): {len(cs)} ===")
    for va, names in cs:
        out.append(f"  0x{va:x} (RVA 0x{va-pe.image_base:X}) in {names}")

# Find MixData methods & CheckMix calls to ParticleManager
out.append("\n=== CreatePlant.CheckMix / SetPlant / DestoryParticle / MixFail particle & MixData calls ===")
for cls_nm, m_nm in [
    ("CreatePlant", "CheckMix"),
    ("CreatePlant", "SetPlant"),
    ("CreatePlant", "DestoryParticle"),
    ("CreatePlant", "MixFail"),
    ("CreatePlant", "UniqueEvent"),
    ("WallNut", "TakeDamage"),
    ("GameLevel.Scene.SceneManager", ".cctor"),
    ("UIMgr", "EnterGame"),
    ("UIMgr", "EnterGame2"),
]:
    for tid in az.name_to_tids.get(cls_nm, []):
        for mid in az.type_methods.get(tid, []):
            if az.methods[mid]["name"] == m_nm:
                d = az.disassemble_method(mid, max_bytes=16000)
                if cls_nm in ("CreatePlant",) and m_nm in ("CheckMix", "SetPlant"):
                    out.append(f"\n--- Filtered calls in {cls_nm}.{m_nm} ---")
                    lines = d.splitlines()
                    for idx, ln in enumerate(lines):
                        if any(k in ln for k in ["Particle", "MixData", "CreatePlantParticle", "SetParticle", "Spawn", "BombCloud", "RandomCloud", "White", "MixEvent", "OnMix"]):
                            s = max(0, idx - 6)
                            e = min(len(lines), idx + 3)
                            out.append(f"  [line {idx}]")
                            out.extend("    " + x for x in lines[s:e])
                else:
                    out.append("\n" + d)

# Also find all GameLevel.Scene.* classes to see DayScene / SceneSettings
out.append("\n=== GameLevel.Scene.* types ===")
for k in sorted(az.name_to_tids.keys()):
    if k.startswith("GameLevel.Scene"):
        out.append(az.dump_type(k))

# Also check Mouse.TryToSetPlantByCard for TryRepair / IsNut / Recover
out.append("\n=== Mouse.TryToSetPlantByCard repair / nut calls ===")
for tid in az.name_to_tids.get("Mouse", []):
    for mid in az.type_methods.get(tid, []):
        if az.methods[mid]["name"] == "TryToSetPlantByCard":
            d = az.disassemble_method(mid, max_bytes=12000)
            lines = d.splitlines()
            for idx, ln in enumerate(lines):
                if any(k in ln for k in ["Repair", "Nut", "Recover", "55555556", "Mix"]):
                    s = max(0, idx - 4)
                    e = min(len(lines), idx + 4)
                    out.append(f"  [line {idx}]")
                    out.extend("    " + x for x in lines[s:e])

# Also check if Board prefab / theSun appears in docs/evidence/raw_assets/
out.append("\n=== Check GameLevel.BoardConfig & Board.theSun writers in Board.* ===")
for tid in az.name_to_tids.get("Board", []):
    for mid in az.type_methods.get(tid, []):
        mn = az.methods[mid]["name"]
        if any(k in mn for k in ["Sun", "Init", "Start", "Awake", "Reset"]):
            d = az.disassemble_method(mid, max_bytes=6000)
            for ln in d.splitlines():
                if "110]" in ln or "theSun" in ln or "SetSun" in ln:
                    out.append(f"  Board.{mn}: {ln.strip()}")

out_path = os.path.join(RAW_CODE, "sun_and_vfx_verify.txt")
with open(out_path, "w", encoding="utf-8") as f:
    f.write("\n".join(out))
print(f"Wrote {out_path} ({len(out)} lines)")
