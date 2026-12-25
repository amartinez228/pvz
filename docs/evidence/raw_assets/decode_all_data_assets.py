"""Bit-exact binary decoder for all 782 PlantDataAsset and 244 ZombieDataAsset ScriptableObjects in data.unity3d."""
import json
import os
import struct
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
OUT_DIR = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

class BinReader:
    def __init__(self, buf):
        self.buf = buf
        self.pos = 0

    def align4(self):
        rem = self.pos % 4
        if rem:
            self.pos += 4 - rem

    def read_bool(self):
        val = self.buf[self.pos] != 0
        self.pos += 1
        return val

    def read_i32(self):
        val = struct.unpack_from("<i", self.buf, self.pos)[0]
        self.pos += 4
        return val

    def read_i64(self):
        val = struct.unpack_from("<q", self.buf, self.pos)[0]
        self.pos += 8
        return val

    def read_f32(self):
        val = struct.unpack_from("<f", self.buf, self.pos)[0]
        self.pos += 4
        return round(val, 6)

    def read_str(self):
        ln = self.read_i32()
        if ln < 0 or self.pos + ln > len(self.buf):
            raise ValueError(f"Invalid string len {ln} at pos {self.pos}/{len(self.buf)}")
        s = self.buf[self.pos:self.pos + ln].decode("utf-8", errors="replace")
        self.pos += ln
        self.align4()
        return s

    def read_str_list(self):
        cnt = self.read_i32()
        if cnt < 0 or cnt > 1000:
            raise ValueError(f"Invalid list count {cnt} at pos {self.pos}/{len(self.buf)}")
        return [self.read_str() for _ in range(cnt)]

def read_mb_header(r):
    go_fid = r.read_i32()
    go_pid = r.read_i64()
    enabled = r.read_bool()
    r.align4()
    sc_fid = r.read_i32()
    sc_pid = r.read_i64()
    name = r.read_str()
    return {"go_ptr": [go_fid, go_pid], "enabled": enabled, "script_ptr": [sc_fid, sc_pid], "m_Name": name}

def decode_plant_data(raw):
    r = BinReader(raw)
    hdr = read_mb_header(r)
    has_stats = r.read_bool()
    r.align4()
    the_plant_type = r.read_str()
    attack_interval = r.read_f32()
    produce_interval = r.read_f32()
    attack_damage = r.read_i32()
    max_health = r.read_i32()
    cd = r.read_f32()
    cost = r.read_i32()
    notes = r.read_str()
    layer = r.read_str()
    categories = r.read_str_list()
    remaining = len(raw) - r.pos
    return {
        "m_Name": hdr["m_Name"],
        "hasStats": has_stats,
        "data": {
            "thePlantType": the_plant_type,
            "attackInterval": attack_interval,
            "produceInterval": produce_interval,
            "attackDamage": attack_damage,
            "maxHealth": max_health,
            "cd": cd,
            "cost": cost,
        },
        "notes": notes,
        "layer": layer,
        "categories": categories,
        "unconsumed_bytes": remaining,
    }

def decode_zombie_data(raw):
    r = BinReader(raw)
    hdr = read_mb_header(r)
    has_stats = r.read_bool()
    r.align4()
    the_zombie_type = r.read_str()
    attack_damage = r.read_i32()
    max_health = r.read_i32()
    first_armor = r.read_i32()
    second_armor = r.read_i32()
    cost = r.read_i32()
    summon_level = r.read_i32()
    summon_weight = r.read_i32()
    armor = r.read_f32()
    cd = r.read_f32()
    notes = r.read_str()
    categories = r.read_str_list()
    water_form = r.read_str()
    remaining = len(raw) - r.pos
    return {
        "m_Name": hdr["m_Name"],
        "hasStats": has_stats,
        "data": {
            "theZombieType": the_zombie_type,
            "theAttackDamage": attack_damage,
            "theMaxHealth": max_health,
            "theFirstArmorMaxHealth": first_armor,
            "theSecondArmorMaxHealth": second_armor,
            "cost": cost,
            "summonLevel": summon_level,
            "summonWeight": summon_weight,
            "armor": armor,
            "cd": cd,
        },
        "notes": notes,
        "categories": categories,
        "waterForm": water_form,
        "unconsumed_bytes": remaining,
    }

def main():
    env = UnityPy.load(GAME_DATA)
    sf_map = {}
    for fname, fobj in env.files.items():
        if hasattr(fobj, "files"):
            for subname, subobj in fobj.files.items():
                if hasattr(subobj, "objects"):
                    sf_map[subname] = subobj
    res_sf = sf_map["resources.assets"]
    ggm_sf = sf_map["globalgamemanagers"]

    rm_obj = next(o for o in ggm_sf.objects.values() if o.type.name == "ResourceManager")
    rm_tree = rm_obj.read_typetree()
    rm_entries = [(i["first"], i["second"]) if isinstance(i, dict) else (i[0], i[1]) for i in rm_tree["m_Container"]]

    plants = []
    plant_errors = []
    zombies = []
    zombie_errors = []
    second_data = []

    for path, ptr in rm_entries:
        if path.startswith("data/plants/"):
            obj = res_sf.objects.get(ptr["m_PathID"])
            if obj and obj.type.name == "MonoBehaviour":
                try:
                    d = decode_plant_data(obj.get_raw_data())
                    d["rm_path"] = path
                    d["path_id"] = obj.path_id
                    plants.append(d)
                except Exception as e:
                    plant_errors.append({"rm_path": path, "path_id": obj.path_id, "err": str(e), "hex": obj.get_raw_data().hex()})
        elif path.startswith("data/zombies/"):
            obj = res_sf.objects.get(ptr["m_PathID"])
            if obj and obj.type.name == "MonoBehaviour":
                try:
                    d = decode_zombie_data(obj.get_raw_data())
                    d["rm_path"] = path
                    d["path_id"] = obj.path_id
                    zombies.append(d)
                except Exception as e:
                    zombie_errors.append({"rm_path": path, "path_id": obj.path_id, "err": str(e), "hex": obj.get_raw_data().hex()})
        elif "second/data" in path or "entitydata" in path or "mixdata" in path:
            second_data.append((path, ptr))

    p_nonzero = [p for p in plants if p["unconsumed_bytes"] != 0]
    z_nonzero = [z for z in zombies if z["unconsumed_bytes"] != 0]
    print(f"Decoded PlantDataAsset: {len(plants)} OK, {len(plant_errors)} errors, {len(p_nonzero)} nonzero trailing bytes")
    print(f"Decoded ZombieDataAsset: {len(zombies)} OK, {len(zombie_errors)} errors, {len(z_nonzero)} nonzero trailing bytes")
    if plant_errors:
        print("First plant error:", plant_errors[0])
    if p_nonzero:
        print("First plant nonzero:", p_nonzero[0])
    if zombie_errors:
        print("First zombie error:", zombie_errors[0])
    if z_nonzero:
        print("First zombie nonzero:", z_nonzero[0])
    print(f"second/data or entitydata or mixdata paths: {len(second_data)}", second_data[:10])

    with open(os.path.join(OUT_DIR, "decoded_plant_data_assets.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "source": "data.unity3d -> resources.assets -> MonoBehaviour (Assembly-CSharp::PlantDataAsset)",
            "count": len(plants),
            "errors": len(plant_errors),
            "nonzero_trailing": len(p_nonzero),
            "items": plants,
        }, fp, indent=2, ensure_ascii=False)

    with open(os.path.join(OUT_DIR, "decoded_zombie_data_assets.json"), "w", encoding="utf-8") as fp:
        json.dump({
            "source": "data.unity3d -> resources.assets -> MonoBehaviour (Assembly-CSharp::ZombieDataAsset)",
            "count": len(zombies),
            "errors": len(zombie_errors),
            "nonzero_trailing": len(z_nonzero),
            "items": zombies,
        }, fp, indent=2, ensure_ascii=False)

    # Print priority plants & zombies cleanly!
    prio_plant_keys = {
        "Peashooter", "SunFlower", "CherryBomb", "WallNut", "PotatoMine",
        "PeaSunFlower", "CherryPea", "SunBomb", "CherryNut", "PeaNut",
        "SuperCherryShooter", "SunNut", "PeaMine", "DoublePea", "SunMine",
        "PotatoNut", "CherryMine", "BigSunNut", "SmallSunNut", "Repeater",
        "PeaSun", "SunPea", "ExplosiveNut", "NutPea", "PeaWallNut"
    }
    print("\n=== PRIORITY DECODED PLANTDATAASSET ===")
    for p in plants:
        pt = p["data"]["thePlantType"]
        if pt in prio_plant_keys or p["rm_path"].split("/")[-1] in {k.lower() for k in prio_plant_keys} or any(
            x in p["rm_path"].split("/")[-1] for x in ["peashooter", "sunflower", "cherrybomb", "wallnut", "potatomine", "sunnut", "cherrynut", "peanut", "peamine", "sunmine", "potatonut", "cherrymine", "sunbomb", "supercherry", "peasun", "cherrypea"]
        ):
            d = p["data"]
            print(f"  pid={p['path_id']:6d} {p['rm_path']:32s} type={pt:20s} hp={d['maxHealth']:5d} dmg={d['attackDamage']:4d} atkInt={d['attackInterval']:5.2f} prodInt={d['produceInterval']:5.2f} cost={d['cost']:4d} cd={d['cd']:5.1f} hasStats={p['hasStats']} cats={p['categories']} layer={p['layer']!r}")

    prio_z_keys = {
        "NormalZombie", "FlagZombie", "ConeZombie", "PolevaulterZombie", "BucketZombie",
        "PaperZombie", "DoorZombie", "FootballZombie", "PeaShooterZombie", "CherryShooterZombie",
        "SuperCherryShooterZombie", "WallNutZombie", "BucketNutZombie", "CherryNutZombie",
        "Zombie", "ConeheadZombie", "BucketheadZombie"
    }
    print("\n=== PRIORITY DECODED ZOMBIEDATAASSET ===")
    for z in zombies:
        zt = z["data"]["theZombieType"]
        base = z["rm_path"].split("/")[-1]
        if zt in prio_z_keys or base in {
            "normalzombie", "flagzombie", "conezombie", "polevaulterzombie", "bucketzombie",
            "paperzombie", "doorzombie", "footballzombie", "peashooterzombie", "cherryshooterzombie",
            "supercherryshooterzombie", "wallnutzombie", "bucketnutzombie", "cherrynutzombie",
            "ironpeazombie", "cherrypaperzombie", "randomzombie"
        }:
            d = z["data"]
            print(f"  pid={z['path_id']:6d} {z['rm_path']:34s} type={zt:24s} hp={d['theMaxHealth']:5d} arm1={d['theFirstArmorMaxHealth']:4d} arm2={d['theSecondArmorMaxHealth']:4d} dmg={d['theAttackDamage']:4d} armor={d['armor']:4.1f} cost={d['cost']:4d} lvl={d['summonLevel']:2d} wt={d['summonWeight']:4d} cats={z['categories']}")

if __name__ == "__main__":
    main()
