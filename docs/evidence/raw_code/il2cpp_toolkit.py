"""
il2cpp_toolkit.py — Read-only IL2CPP v31 metadata & PE x64 analysis helper built on top of
morluto/rea (`rea_il2cpp_evidence.json`) + GameAssembly.dll + global-metadata.dat.
"""
import orjson
import struct
import subprocess
import re
from pathlib import Path

WORKSPACE = Path(r"c:\Users\Adria\Desktop\pvz-remake")
GAME_DLL = WORKSPACE / "PC_PVZ-Fusion-4.2" / "GameAssembly.dll"
META_DAT = WORKSPACE / "PC_PVZ-Fusion-4.2" / "PlantsVsZombiesRH_Data" / "il2cpp_data" / "Metadata" / "global-metadata.dat"
REA_EVIDENCE = WORKSPACE / "docs" / "evidence" / "raw_code" / "rea_il2cpp_evidence.json"
OBJDUMP = r"C:\Users\Adria\scoop\apps\tdm-gcc\current\bin\objdump.EXE"


class PEImage:
    def __init__(self, path: Path):
        self.path = path
        self.data = path.read_bytes()
        e_lfanew = struct.unpack_from("<I", self.data, 0x3C)[0]
        assert self.data[e_lfanew:e_lfanew+4] == b"PE\x00\x00"
        num_sections = struct.unpack_from("<H", self.data, e_lfanew + 6)[0]
        opt_size = struct.unpack_from("<H", self.data, e_lfanew + 20)[0]
        opt_off = e_lfanew + 24
        magic = struct.unpack_from("<H", self.data, opt_off)[0]
        assert magic == 0x20B  # PE32+
        self.image_base = struct.unpack_from("<Q", self.data, opt_off + 24)[0]
        sec_off = opt_off + opt_size
        self.sections = []
        for i in range(num_sections):
            off = sec_off + i * 40
            name = self.data[off:off+8].rstrip(b"\x00").decode("ascii", "replace")
            vsize, vaddr, raw_size, raw_ptr = struct.unpack_from("<IIII", self.data, off + 8)
            self.sections.append((name, vaddr, max(vsize, raw_size), raw_ptr, raw_size))
        # Parse .pdata (RUNTIME_FUNCTION: beginRva, endRva, unwindInfoRva)
        self.pdata = {}
        for name, vaddr, vsize, raw_ptr, raw_size in self.sections:
            if name == ".pdata":
                for p in range(raw_ptr, raw_ptr + raw_size, 12):
                    b, e, u = struct.unpack_from("<III", self.data, p)
                    if b == 0 and e == 0:
                        break
                    self.pdata[b] = e

    def va_to_offset(self, va: int):
        rva = va - self.image_base
        return self.rva_to_offset(rva)

    def rva_to_offset(self, rva: int):
        for name, vaddr, vsize, raw_ptr, raw_size in self.sections:
            if vaddr <= rva < vaddr + raw_size:
                return raw_ptr + (rva - vaddr)
        return None

    def read_va(self, va: int, size: int) -> bytes:
        off = self.va_to_offset(va)
        if off is None or off + size > len(self.data):
            return b""
        return self.data[off:off+size]

    def read_u32(self, va: int):
        b = self.read_va(va, 4)
        return struct.unpack("<I", b)[0] if len(b) == 4 else None

    def read_i32(self, va: int):
        b = self.read_va(va, 4)
        return struct.unpack("<i", b)[0] if len(b) == 4 else None

    def read_u64(self, va: int):
        b = self.read_va(va, 8)
        return struct.unpack("<Q", b)[0] if len(b) == 8 else None

    def read_f32(self, va: int):
        b = self.read_va(va, 4)
        return struct.unpack("<f", b)[0] if len(b) == 4 else None

    def read_f64(self, va: int):
        b = self.read_va(va, 8)
        return struct.unpack("<d", b)[0] if len(b) == 8 else None

    def read_cstr(self, va: int, maxlen=256):
        off = self.va_to_offset(va)
        if off is None:
            return None
        end = self.data.find(b"\x00", off, off + maxlen)
        if end < 0:
            end = off + maxlen
        return self.data[off:end].decode("utf-8", "replace")


class IL2CPPAnalyzer:
    def __init__(self):
        with open(REA_EVIDENCE, "rb") as f:
            ev = orjson.loads(f.read())
        self.nr = ev["records"][0]["normalized_result"]
        self.pe = PEImage(GAME_DLL)
        self.meta = META_DAT.read_bytes()

        self.images = self.nr["images"]
        self.types = self.nr["types"]
        self.fields = self.nr["fields"]
        self.field_types = self.nr["field_types"]
        self.methods = self.nr["methods"]
        self.method_addrs = self.nr["method_addresses"]
        self.return_types = self.nr["return_types"]
        self.params = self.nr["parameters"]
        self.param_types = self.nr["parameter_types"]
        self.strings = self.nr["string_literals"]
        self.sections = {s["name"]: s for s in self.nr["sections"]}

        # Build fast lookups
        self.va_to_methods = {}
        self.type_methods = {}
        self.type_fields = {}
        self.method_params = {}
        for idx, m in enumerate(self.methods):
            self.type_methods.setdefault(m["declaring_type"], []).append(idx)
            ma = self.method_addrs[idx]
            if ma["address"]:
                va = int(ma["address"], 16)
                self.va_to_methods.setdefault(va, []).append(idx)
        self.sorted_method_vas = sorted(self.va_to_methods.keys())
        self.sorted_pdata = sorted(self.pe.pdata.items())
        for idx, fl in enumerate(self.fields):
            self.type_fields.setdefault(fl["declaring_type"], []).append(idx)
        for idx, p in enumerate(self.params):
            self.method_params.setdefault(p["method"], []).append(idx)

        self.full_names = [self._compute_full_name(i) for i in range(len(self.types))]
        self.name_to_tids = {}
        for tid, fn in enumerate(self.full_names):
            self.name_to_tids.setdefault(fn, []).append(tid)

        # Parse fieldDefaultValues from global-metadata.dat
        self.field_defaults = self._parse_field_defaults()
        # Locate Il2CppMetadataRegistration to read fieldOffsets & metadataUsages
        self.field_offsets_table = None
        self.metadata_usages_va = None
        self._find_metadata_registration()

    def _compute_full_name(self, tid: int) -> str:
        t = self.types[tid]
        name = t["name"]
        decl = t["declaring_type"]
        if decl >= 0:
            return self._compute_full_name(decl) + "+" + name
        ns = t["namespace"]
        return f"{ns}.{name}" if ns else name

    def _parse_field_defaults(self):
        sec = self.sections["fieldDefaultValues"]
        data_sec = self.sections["fieldAndParameterDefaultValueData"]
        off = sec["offset"]
        count = sec["size"] // 12  # Il2CppFieldDefaultValue: fieldIndex(i32), typeIndex(i32), dataIndex(i32)
        base_data = data_sec["offset"]
        defaults = {}
        for i in range(count):
            field_idx, type_idx, data_idx = struct.unpack_from("<iii", self.meta, off + i * 12)
            defaults[field_idx] = (type_idx, base_data + data_idx if data_idx >= 0 else None)
        return defaults

    def decode_field_default(self, field_idx: int):
        if field_idx not in self.field_defaults:
            return None
        type_idx, doff = self.field_defaults[field_idx]
        if doff is None:
            return None
        ft_name = self.field_types[field_idx]["name"] or ""
        if ft_name in ("bool", "System.Boolean"):
            return bool(self.meta[doff])
        if ft_name in ("byte", "System.Byte"):
            return self.meta[doff]
        if ft_name in ("sbyte", "System.SByte"):
            return struct.unpack_from("<b", self.meta, doff)[0]
        if ft_name in ("short", "System.Int16"):
            return struct.unpack_from("<h", self.meta, doff)[0]
        if ft_name in ("ushort", "System.UInt16"):
            return struct.unpack_from("<H", self.meta, doff)[0]
        if ft_name in ("int", "System.Int32"):
            val, _ = self._read_compressed_i32(doff)
            return val
        if ft_name in ("uint", "System.UInt32"):
            val, _ = self._read_compressed_u32(doff)
            return val
        if ft_name in ("long", "System.Int64"):
            return struct.unpack_from("<q", self.meta, doff)[0]
        if ft_name in ("ulong", "System.UInt64"):
            return struct.unpack_from("<Q", self.meta, doff)[0]
        if ft_name in ("float", "System.Single"):
            return struct.unpack_from("<f", self.meta, doff)[0]
        if ft_name in ("double", "System.Double"):
            return struct.unpack_from("<d", self.meta, doff)[0]
        if ft_name in ("string", "System.String"):
            slen, nbytes = self._read_compressed_i32(doff)
            if slen < 0 or slen > 65536:
                return f"<str len={slen}>"
            return self.meta[doff + nbytes: doff + nbytes + slen].decode("utf-8", "replace")
        # Enum: check underlying value__ field type if available, default int32 compressed
        val, _ = self._read_compressed_i32(doff)
        return val

    def _read_compressed_u32(self, off: int):
        b0 = self.meta[off]
        if b0 < 0x80:
            return b0, 1
        if (b0 & 0xC0) == 0x80:
            return ((b0 & 0x3F) << 8) | self.meta[off+1], 2
        if (b0 & 0xE0) == 0xC0:
            return ((b0 & 0x1F) << 24) | (self.meta[off+1] << 16) | (self.meta[off+2] << 8) | self.meta[off+3], 4
        if b0 == 0xF0:
            return struct.unpack_from("<I", self.meta, off+1)[0], 5
        if b0 == 0xFE:
            return 0xFFFFFFFE, 1
        if b0 == 0xFF:
            return 0xFFFFFFFF, 1
        return 0, 1

    def _read_compressed_i32(self, off: int):
        encoded, nbytes = self._read_compressed_u32(off)
        if encoded == 0xFFFFFFFF:
            return -2147483648, nbytes
        is_neg = (encoded & 1) != 0
        encoded >>= 1
        if is_neg:
            return -(encoded + 1), nbytes
        return encoded, nbytes

    def _find_metadata_registration(self):
        # rea reports types_field as the VA of Il2CppMetadataRegistration.typesCount (0x183193270).
        # Layout relative to typesCount:
        #   -0x30: genericClassesCount, -0x28: genericClasses
        #   -0x20: genericInstsCount,   -0x18: genericInsts
        #   -0x10: genericMethodTableCount, -0x08: genericMethodTable
        #   +0x00: typesCount,          +0x08: types
        #   +0x10: methodSpecsCount,    +0x18: methodSpecs
        #   +0x20: fieldOffsetsCount,   +0x28: fieldOffsets
        #   +0x30: typeDefinitionsSizesCount, +0x38: typeDefinitionsSizes
        tf_va = int(self.nr["binary"]["types_field"], 16)
        reg_va = tf_va - 0x30
        vals = [self.pe.read_u64(reg_va + i * 8) for i in range(16)]
        if vals[6] == self.nr["binary"]["types_count"] and vals[10] == len(self.types):
            self.metadata_reg = {
                "va": hex(reg_va),
                "genericClassesCount": vals[0], "genericClasses": hex(vals[1]),
                "genericInstsCount": vals[2], "genericInsts": hex(vals[3]),
                "genericMethodTableCount": vals[4], "genericMethodTable": hex(vals[5]),
                "typesCount": vals[6], "types": hex(vals[7]),
                "methodSpecsCount": vals[8], "methodSpecs": hex(vals[9]),
                "fieldOffsetsCount": vals[10], "fieldOffsets": hex(vals[11]),
                "typeDefinitionsSizesCount": vals[12], "typeDefinitionsSizes": hex(vals[13]),
            }
            self.field_offsets_table = vals[11]
        else:
            self.metadata_reg = None

    def get_type_field_offsets(self, tid: int):
        if not self.field_offsets_table:
            return None
        ptr_va = self.pe.read_u64(self.field_offsets_table + tid * 8)
        if not ptr_va:
            return None
        fids = self.type_fields.get(tid, [])
        offsets = {}
        for i, fid in enumerate(fids):
            offsets[fid] = self.pe.read_i32(ptr_va + i * 4)
        return offsets

    def dump_type(self, name_or_tid):
        if isinstance(name_or_tid, int):
            tids = [name_or_tid]
        else:
            tids = self.name_to_tids.get(name_or_tid, [])
        out = []
        for tid in tids:
            fn = self.full_names[tid]
            out.append(f"=== TYPE [{tid}] {fn} ===")
            foffs = self.get_type_field_offsets(tid) or {}
            out.append("  -- FIELDS --")
            for fid in self.type_fields.get(tid, []):
                fname = self.fields[fid]["name"]
                ftype = self.field_types[fid]["name"]
                foff = foffs.get(fid)
                fdef = self.decode_field_default(fid)
                off_s = f"+0x{foff:X}" if foff is not None and foff >= 0 else f"({foff})"
                def_s = f" = {fdef!r}" if fdef is not None else ""
                out.append(f"    [{off_s:>7s}] {ftype} {fname}{def_s}")
            out.append("  -- METHODS --")
            for mid in self.type_methods.get(tid, []):
                mname = self.methods[mid]["name"]
                rtype = self.return_types[mid]["name"]
                ma = self.method_addrs[mid]
                rva = ma["rva"] or "no-body"
                plist = []
                for pid in self.method_params.get(mid, []):
                    plist.append(f"{self.param_types[pid]['name']} {self.params[pid]['name']}")
                out.append(f"    [{rva:>12s}] {rtype} {mname}({', '.join(plist)})  // mid={mid}")
        return "\n".join(out)

    def _method_end_rva(self, start_rva: int, max_bytes: int) -> int:
        import bisect
        start_va = self.pe.image_base + start_rva
        # Find next distinct method VA
        idx = bisect.bisect_right(self.sorted_method_vas, start_va)
        next_m_rva = (self.sorted_method_vas[idx] - self.pe.image_base) if idx < len(self.sorted_method_vas) else start_rva + max_bytes
        # Walk .pdata chunks belonging to this method (all chunks starting in [start_rva, next_m_rva))
        p_idx = bisect.bisect_left(self.sorted_pdata, (start_rva, 0))
        end_rva = self.pe.pdata.get(start_rva, start_rva + 0x200)
        while p_idx < len(self.sorted_pdata):
            b, e = self.sorted_pdata[p_idx]
            if b >= next_m_rva:
                break
            if e > end_rva:
                end_rva = e
            p_idx += 1
        end_rva = min(end_rva, next_m_rva, start_rva + max_bytes)
        return max(end_rva, start_rva + 16)

    def disassemble_method(self, mid: int, max_bytes: int = 16384):
        ma = self.method_addrs[mid]
        if not ma["address"]:
            return f"// {self.full_names[self.methods[mid]['declaring_type']]}.{self.methods[mid]['name']} has no body"
        start_va = int(ma["address"], 16)
        start_rva = int(ma["rva"], 16)
        end_rva = self._method_end_rva(start_rva, max_bytes)
        end_va = self.pe.image_base + end_rva
        cmd = [
            OBJDUMP, "-d", "-M", "intel",
            f"--start-address=0x{start_va:x}",
            f"--stop-address=0x{end_va:x}",
            str(GAME_DLL)
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, check=True)
        lines = []
        m = self.methods[mid]
        lines.append(f"; === {self.full_names[m['declaring_type']]}.{m['name']} (RVA 0x{start_rva:X}..0x{end_rva:X}, size {end_rva-start_rva} bytes) ===")
        for raw_line in res.stdout.splitlines():
            if not re.match(r"^\s*[0-9a-fA-F]+:", raw_line):
                continue
            ann = []
            cm = re.search(r"\b(?:call|jmp)\s+(?:0x)?([0-9a-fA-F]{9,16})\b", raw_line)
            if cm:
                tva = int(cm.group(1), 16)
                if tva in self.va_to_methods:
                    mnames = [f"{self.full_names[self.methods[x]['declaring_type']]}.{self.methods[x]['name']}" for x in self.va_to_methods[tva][:2]]
                    ann.append("CALL " + " | ".join(mnames))
            rm = re.search(r"#\s*(?:0x)?([0-9a-fA-F]{9,16})\b", raw_line)
            if rm:
                dva = int(rm.group(1), 16)
                if re.search(r"\b(?:movss|addss|subss|mulss|divss|comiss|ucomiss|minss|maxss)\b", raw_line):
                    fv = self.pe.read_f32(dva)
                    if fv is not None:
                        ann.append(f"f32={fv:.6g}")
                elif re.search(r"\b(?:movsd|addsd|subsd|mulsd|divsd|comisd|ucomisd)\b", raw_line):
                    dv = self.pe.read_f64(dva)
                    if dv is not None:
                        ann.append(f"f64={dv:.10g}")
                elif re.search(r"\b(?:movaps|movups|movdqa|movdqu|xorps|andps)\b", raw_line):
                    b16 = self.pe.read_va(dva, 16)
                    if len(b16) == 16:
                        f4 = struct.unpack("<4f", b16)
                        ann.append(f"v4f=({f4[0]:.4g},{f4[1]:.4g},{f4[2]:.4g},{f4[3]:.4g}) hex={b16.hex()}")
                else:
                    q = self.pe.read_u64(dva)
                    if q is not None:
                        if (q & 0xE0000001) == 0xA0000001 and (q >> 32) == 0:
                            sidx = (q & 0x1FFFFFFF) >> 1
                            if sidx < len(self.strings):
                                ann.append(f"STR[{sidx}]={self.strings[sidx]['value']!r}")
                            else:
                                ann.append(f"mem64=0x{q:X}")
                        else:
                            ann.append(f"mem64=0x{q:X}")
            if ann:
                lines.append(f"{raw_line}    ;; {' ; '.join(ann)}")
            else:
                lines.append(raw_line)
        return "\n".join(lines)


if __name__ == "__main__":
    a = IL2CPPAnalyzer()
    print("MetadataRegistration:", a.metadata_reg)
    if a.metadata_reg:
        print("Test PlantType dump:")
        print(a.dump_type("PlantType")[:2500])
