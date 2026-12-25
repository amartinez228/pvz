"""Read-only inventory of PC_PVZ-Fusion-4.2/PlantsVsZombiesRH_Data/data.unity3d via UnityPy."""
import json
import os
import sys
from collections import Counter
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
OUT_DIR = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

def main():
    print(f"Loading {GAME_DATA} with UnityPy {UnityPy.__version__}...")
    env = UnityPy.load(GAME_DATA)

    files_summary = []
    for fname, fobj in env.files.items():
        if hasattr(fobj, "files"):
            for subname, subobj in fobj.files.items():
                obj_count = len(subobj.objects) if hasattr(subobj, "objects") else 0
                files_summary.append({
                    "parent": fname,
                    "name": subname,
                    "type": type(subobj).__name__,
                    "unity_version": getattr(subobj.header, "version", None) if hasattr(subobj, "header") else None,
                    "unity_str": getattr(subobj, "unity_version", None),
                    "object_count": obj_count,
                })
        else:
            obj_count = len(fobj.objects) if hasattr(fobj, "objects") else 0
            files_summary.append({
                "parent": None,
                "name": fname,
                "type": type(fobj).__name__,
                "object_count": obj_count,
            })

    type_counts = Counter()
    text_assets = []
    shaders = []
    materials = []
    anim_clips_sample = []
    mono_scripts = []
    resource_manager_entries = []
    cameras = []
    build_settings = []

    for obj in env.objects:
        tname = obj.type.name
        type_counts[tname] += 1
        sf_name = getattr(obj.assets_file, "name", "unknown")

        if tname == "TextAsset":
            try:
                data = obj.read()
                raw = data.m_Script
                if isinstance(raw, str):
                    raw_bytes = raw.encode("utf-8", errors="replace")
                    preview = raw[:300]
                else:
                    raw_bytes = bytes(raw)
                    preview = raw_bytes[:300].decode("utf-8", errors="replace")
                text_assets.append({
                    "file": sf_name,
                    "path_id": obj.path_id,
                    "name": data.m_Name,
                    "container": obj.container,
                    "size_bytes": len(raw_bytes),
                    "preview": preview,
                })
            except Exception as e:
                text_assets.append({"file": sf_name, "path_id": obj.path_id, "error": str(e)})

        elif tname == "Shader":
            try:
                data = obj.read()
                parsed_name = getattr(data.m_ParsedForm, "m_Name", None) if hasattr(data, "m_ParsedForm") and data.m_ParsedForm else None
                shaders.append({
                    "file": sf_name,
                    "path_id": obj.path_id,
                    "name": data.m_Name,
                    "parsed_name": parsed_name,
                    "container": obj.container,
                })
            except Exception as e:
                shaders.append({"file": sf_name, "path_id": obj.path_id, "error": str(e)})

        elif tname == "Material":
            try:
                tree = obj.read_typetree()
                mname = tree.get("m_Name", "")
                low = mname.lower()
                if any(k in low for k in ["flash", "hit", "glow", "aura", "fusion", "mix", "outline", "white", "bright", "plant", "zombie", "sprite", "urp", "lit", "ice", "fire", "frozen", "red", "shine", "bloom", "dissolve", "gold", "particle", "lawn", "shadow"]):
                    props = tree.get("m_SavedProperties", {})
                    floats = props.get("m_Floats", [])
                    colors = props.get("m_Colors", [])
                    texs = props.get("m_TexEnvs", [])
                    materials.append({
                        "file": sf_name,
                        "path_id": obj.path_id,
                        "name": mname,
                        "shader_ptr": tree.get("m_Shader"),
                        "keywords": tree.get("m_ValidKeywords") or tree.get("m_ShaderKeywords"),
                        "floats": floats,
                        "colors": colors,
                        "tex_names": [t[0] if isinstance(t, (list, tuple)) else t.get("first") for t in texs] if isinstance(texs, list) else list(texs.keys()),
                    })
            except Exception as e:
                pass

        elif tname == "MonoScript":
            try:
                tree = obj.read_typetree()
                mono_scripts.append({
                    "file": sf_name,
                    "path_id": obj.path_id,
                    "name": tree.get("m_Name"),
                    "class": tree.get("m_ClassName"),
                    "namespace": tree.get("m_Namespace"),
                    "assembly": tree.get("m_AssemblyName"),
                })
            except Exception:
                pass

        elif tname == "ResourceManager":
            try:
                tree = obj.read_typetree()
                container = tree.get("m_Container", [])
                for item in container:
                    if isinstance(item, (list, tuple)) and len(item) == 2:
                        resource_manager_entries.append({"path": item[0], "ptr": item[1]})
                    elif isinstance(item, dict):
                        resource_manager_entries.append({"path": item.get("first"), "ptr": item.get("second")})
            except Exception as e:
                resource_manager_entries.append({"error": str(e)})

        elif tname == "Camera":
            try:
                tree = obj.read_typetree()
                go_ptr = tree.get("m_GameObject", {})
                cameras.append({
                    "file": sf_name,
                    "path_id": obj.path_id,
                    "go_path_id": go_ptr.get("m_PathID") if isinstance(go_ptr, dict) else None,
                    "orthographic": tree.get("orthographic"),
                    "orthographic_size": tree.get("orthographic size"),
                    "near_clip": tree.get("near clip plane"),
                    "far_clip": tree.get("far clip plane"),
                    "fov": tree.get("field of view"),
                    "viewport": tree.get("m_NormalizedViewPortRect"),
                })
            except Exception as e:
                cameras.append({"file": sf_name, "path_id": obj.path_id, "error": str(e)})

        elif tname == "BuildSettings":
            try:
                tree = obj.read_typetree()
                build_settings.append({"file": sf_name, "scenes": tree.get("scenes")})
            except Exception:
                pass

        elif tname == "AnimationClip":
            try:
                tree = obj.read_typetree()
                aname = tree.get("m_Name", "")
                mus = tree.get("m_MuscleClip", {})
                start_t = mus.get("m_StartTime")
                stop_t = mus.get("m_StopTime")
                events = tree.get("m_Events", [])
                anim_clips_sample.append({
                    "file": sf_name,
                    "path_id": obj.path_id,
                    "name": aname,
                    "sample_rate": tree.get("m_SampleRate"),
                    "start_time": start_t,
                    "stop_time": stop_t,
                    "loop_time": mus.get("m_LoopTime"),
                    "events": [{"time": ev.get("time"), "func": ev.get("functionName"), "int": ev.get("intParameter"), "float": ev.get("floatParameter"), "str": ev.get("data")} for ev in events],
                })
            except Exception as e:
                pass

    summary = {
        "unitypy_version": UnityPy.__version__,
        "bundle_path": GAME_DATA,
        "serialized_files": files_summary,
        "type_counts": dict(type_counts.most_common()),
        "build_settings": build_settings,
        "cameras": cameras,
        "text_asset_count": len(text_assets),
        "shader_count": len(shaders),
        "filtered_material_count": len(materials),
        "animation_clip_count": len(anim_clips_sample),
        "mono_script_count": len(mono_scripts),
        "resource_manager_entry_count": len(resource_manager_entries),
    }

    with open(os.path.join(OUT_DIR, "inventory_summary.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2, ensure_ascii=False)
    with open(os.path.join(OUT_DIR, "text_assets_index.json"), "w", encoding="utf-8") as f:
        json.dump(text_assets, f, indent=2, ensure_ascii=False)
    with open(os.path.join(OUT_DIR, "shaders_index.json"), "w", encoding="utf-8") as f:
        json.dump(shaders, f, indent=2, ensure_ascii=False)
    with open(os.path.join(OUT_DIR, "materials_filtered.json"), "w", encoding="utf-8") as f:
        json.dump(materials, f, indent=2, ensure_ascii=False)
    with open(os.path.join(OUT_DIR, "animation_clips_index.json"), "w", encoding="utf-8") as f:
        json.dump(anim_clips_sample, f, indent=2, ensure_ascii=False)
    with open(os.path.join(OUT_DIR, "resource_manager_paths.json"), "w", encoding="utf-8") as f:
        json.dump(resource_manager_entries, f, indent=2, ensure_ascii=False)

    # Save unique MonoScripts (Assembly-CSharp & NewPVZ)
    game_scripts = {}
    for ms in mono_scripts:
        if ms.get("assembly") in ("Assembly-CSharp.dll", "Assembly-CSharp", "NewPVZ.dll", "NewPVZ", "Core.dll", "Core"):
            key = f"{ms.get('assembly')}::{ms.get('namespace')}.{ms.get('class')}"
            game_scripts[key] = ms
    with open(os.path.join(OUT_DIR, "mono_scripts_game.json"), "w", encoding="utf-8") as f:
        json.dump(list(game_scripts.values()), f, indent=2, ensure_ascii=False)

    print("DONE!")
    print("Files:", len(files_summary))
    print("Top types:", type_counts.most_common(20))
    print("TextAssets:", len(text_assets))
    print("Shaders:", len(shaders))
    print("Filtered Materials:", len(materials))
    print("AnimationClips:", len(anim_clips_sample))
    print("ResourceManager paths:", len(resource_manager_entries))
    print("Cameras:", len(cameras))
    print("BuildSettings:", build_settings)

if __name__ == "__main__":
    main()
