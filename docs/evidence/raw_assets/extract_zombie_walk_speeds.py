"""Extract exact root-motion / position curve walk speeds (u/s and cells/s) from Zombie AnimationClips in data.unity3d."""
import json
import os
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

CONST_X = 1.35  # verified by GridMap m_CellSize.x and Board.GetBoxX

CLIPS = [
    ("NormalZombie/Cone/Bucket walk (spd=0.40)", 7161, 0.40, 0.31),
    ("NormalZombie/Cone/Bucket walk2 (spd=0.50)", 7162, 0.50, 0.31),
    ("FlagZombie walk (spd=1.00)", 7168, 1.00, 0.31),
    ("PeaShooterZombie walk2 (spd=0.50)", 7083, 0.50, 0.31),
    ("WallNutZombie walk2W (spd=0.50)", 7084, 0.50, 0.31),
    ("CherryNutZombie walk2W (spd=0.50)", 7062, 0.50, 0.31),
    ("PolevaulterZombie run (spd=2.50)", 7425, 2.50, 1.25),
    ("PolevaulterZombie walk (spd=0.50)", 7426, 0.50, 1.25),
    ("PaperZombie walk (spd=0.40)", 7048, 0.40, 0.26),
    ("PaperZombie walk2 enraged (spd=1.00)", 7049, 1.00, 0.26),
]

def main():
    env = UnityPy.load(GAME_DATA)
    sf = next(f for _, b in env.files.items() for n, f in b.files.items() if n == "resources.assets")

    # First inspect structure of clip 7161 in detail!
    t0 = sf.objects[7161].read_typetree()
    mc0 = t0.get("m_MuscleClip", {})
    print("DEBUG 7161 top keys:", list(t0.keys()))
    print("DEBUG 7161 m_MuscleClip keys:", list(mc0.keys()))
    print("DEBUG 7161 m_StartX:", mc0.get("m_StartX"))
    print("DEBUG 7161 m_StopX:", mc0.get("m_StopX"))
    print("DEBUG 7161 m_AverageSpeed:", mc0.get("m_AverageSpeed"))
    print("DEBUG 7161 m_AverageAngularSpeed:", mc0.get("m_AverageAngularSpeed"))
    print("DEBUG 7161 m_ClipBindingConstant genericBindings count:", len(t0.get("m_ClipBindingConstant", {}).get("genericBindings", [])))

    # Inspect genericBindings and dense/streamed curves for root transform translation (attribute == 1, path == 0)
    gbc = t0.get("m_ClipBindingConstant", {}).get("genericBindings", [])
    for idx, b in enumerate(gbc[:15]):
        print(f"  binding[{idx}]: path={b.get('path')} attr={b.get('attribute')} typeID={b.get('typeID')} customType={b.get('customType')}")

    results = []
    for label, pid, state_spd, root_scale in CLIPS:
        t = sf.objects[pid].read_typetree()
        mc = t.get("m_MuscleClip", {})
        dur = mc.get("m_StopTime", 0.0) - mc.get("m_StartTime", 0.0)
        start_x = mc.get("m_StartX", {}).get("t", {})
        stop_x = mc.get("m_StopX", {}).get("t", {})
        avg_spd = mc.get("m_AverageSpeed", {})

        # Compute delta X from StartX -> StopX (and AverageSpeed)
        dx = (stop_x.get("x", 0.0) - start_x.get("x", 0.0)) if isinstance(start_x, dict) and isinstance(stop_x, dict) else 0.0
        raw_speed_x = abs(avg_spd.get("x", 0.0)) if isinstance(avg_spd, dict) else 0.0

        # Check also if root motion is scaled by root_scale OR unscaled in Unity!
        # In Unity Animator applyRootMotion, clip translation is in local space * parent scale (Wait: for root GO without parent, Unity applies deltaPosition = animationDelta * transform.localScale? Let's report BOTH raw clip curve and root_scale-multiplied so we check!)
        eff_clip_speed_x = raw_speed_x * state_spd
        eff_scaled_speed_x = eff_clip_speed_x * root_scale

        # Also inspect streamed/dense/constant curves for binding path=0, attr=1 (m_LocalPosition)
        clip_blob = mc.get("m_Clip", {}).get("data", {})
        const_vals = clip_blob.get("m_ConstantClip", {}).get("data", [])
        dense = clip_blob.get("m_DenseClip", {})
        streamed = clip_blob.get("m_StreamedClip", {})

        entry = {
            "label": label,
            "clip_pid": pid,
            "clip_name": t.get("m_Name"),
            "duration_sec": round(dur, 6),
            "state_speed": state_spd,
            "eff_loop_sec": round(dur / state_spd, 6),
            "prefab_root_scale": root_scale,
            "m_StartX_t": start_x,
            "m_StopX_t": stop_x,
            "delta_x_raw": round(dx, 6),
            "m_AverageSpeed": avg_spd,
            "raw_avg_speed_x": round(raw_speed_x, 6),
            "eff_speed_unscaled_u_per_s": round(eff_clip_speed_x, 6),
            "eff_speed_unscaled_cells_per_s": round(eff_clip_speed_x / CONST_X, 6),
            "eff_speed_x_root_scale_u_per_s": round(eff_scaled_speed_x, 6),
            "eff_speed_x_root_scale_cells_per_s": round(eff_scaled_speed_x / CONST_X, 6),
            "has_root_motion_curve": any(b.get("path") == 0 and b.get("attribute") == 1 for b in t.get("m_ClipBindingConstant", {}).get("genericBindings", [])),
            "dense_curve_count": dense.get("m_CurveCount"),
            "dense_frame_count": dense.get("m_FrameCount"),
            "streamed_curve_count": streamed.get("curveCount"),
            "const_clip_len": len(const_vals),
        }
        results.append(entry)
        print(f"\n[{label}] pid={pid} dur={dur:.4f}s state_spd={state_spd} root_scale={root_scale}")
        print(f"  StartX={start_x} StopX={stop_x} dx={dx:.4f} AvgSpd={avg_spd}")
        print(f"  has_root_pos_binding={entry['has_root_motion_curve']} | unscaled={eff_clip_speed_x:.4f} u/s ({eff_clip_speed_x/CONST_X:.4f} cells/s) | *root_scale={eff_scaled_speed_x:.4f} u/s ({eff_scaled_speed_x/CONST_X:.4f} cells/s)")

    with open(os.path.join(RAW, "zombie_root_motion_speeds.json"), "w", encoding="utf-8") as fp:
        json.dump(results, fp, indent=2, ensure_ascii=False)

if __name__ == "__main__":
    main()
