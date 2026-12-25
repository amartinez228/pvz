"""Decode Unity AnimationClip baked StreamedClip/DenseClip/ConstantClip curves for root transform (path=0, attribute=1 -> m_LocalPosition.x/y/z)."""
import json
import os
import struct
import UnityPy

GAME_DATA = r"c:\Users\Adria\Desktop\pvz-remake\PC_PVZ-Fusion-4.2\PlantsVsZombiesRH_Data\data.unity3d"
RAW = r"c:\Users\Adria\Desktop\pvz-remake\docs\evidence\raw_assets"

CONST_X = 1.35

CLIPS = [
    ("NormalZombie/Cone/Bucket walk", 7161, 0.40, 0.31),
    ("NormalZombie/Cone/Bucket walk2", 7162, 0.50, 0.31),
    ("FlagZombie walk", 7168, 1.00, 0.31),
    ("PeaShooterZombie walk2", 7083, 0.50, 0.31),
    ("WallNutZombie walk2W", 7084, 0.50, 0.31),
    ("CherryNutZombie walk2W", 7062, 0.50, 0.31),
    ("PolevaulterZombie run", 7425, 2.50, 1.25),
    ("PolevaulterZombie walk", 7426, 0.50, 1.25),
    ("PaperZombie walk", 7048, 0.40, 0.26),
    ("PaperZombie walk2 enraged", 7049, 1.00, 0.26),
    ("NormalZombie die", 7156, 1.00, 0.31),
    ("PolevaulterZombie jump", 7424, 2.00, 1.25),
]

def binding_channel_count(attr, type_id):
    # Transform (typeID=4): 1=pos(3), 2=rot(4), 3=scale(3), 4=euler(3)
    if type_id == 4:
        if attr in (1, 3, 4):
            return 3
        if attr == 2:
            return 4
    return 1

def decode_streamed_frames(streamed_data):
    """Unity StreamedClip binary format: array of uint32 words.
    Each frame: float32 time, uint32 key_count, then key_count entries of:
      uint32 curve_index, float32 coeff0, coeff1, coeff2, coeff3 (cubic Hermite: c0*dt^3 + c1*dt^2 + c2*dt + c3)
    """
    frames = []
    n = len(streamed_data)
    i = 0
    while i + 2 <= n:
        t = struct.unpack("<f", struct.pack("<I", streamed_data[i]))[0]
        cnt = streamed_data[i + 1]
        i += 2
        keys = []
        for _ in range(cnt):
            if i + 5 > n:
                break
            cidx = streamed_data[i]
            c0, c1, c2, c3 = struct.unpack("<4f", struct.pack("<4I", *streamed_data[i + 1:i + 5]))
            keys.append((cidx, c0, c1, c2, c3))
            i += 5
        frames.append((t, keys))
    return frames

def eval_streamed_curve(frames, target_idx, eval_times):
    # Track last keyframe for target_idx before/at t
    # Unity StreamedClip keys start at frame t with polynomial valid until next keyframe!
    key_list = []
    for t, keys in frames:
        for cidx, c0, c1, c2, c3 in keys:
            if cidx == target_idx:
                key_list.append((t, c0, c1, c2, c3))
    if not key_list:
        return None
    out = []
    for et in eval_times:
        # find last key with kt <= et
        chosen = key_list[0]
        for k in key_list:
            if k[0] <= et + 1e-6:
                chosen = k
            else:
                break
        kt, c0, c1, c2, c3 = chosen
        dt = max(0.0, et - kt)
        val = ((c0 * dt + c1) * dt + c2) * dt + c3
        out.append((round(et, 5), round(val, 6)))
    return key_list, out

def main():
    env = UnityPy.load(GAME_DATA)
    sf = next(f for _, b in env.files.items() for n, f in b.files.items() if n == "resources.assets")

    # Also verify m_ApplyRootMotion on NormalZombie, FlagZombie, PolevaulterZombie, PaperZombie Animators!
    animator_checks = {}
    for name, go_pid in [("NormalZombie", 82459), ("FlagZombie", 82460), ("PolevaulterZombie", 55988), ("PaperZombie", 79817), ("PeaShooterZombie", 39813)]:
        go = sf.objects[go_pid].read_typetree()
        for c in go["m_Component"]:
            co = sf.objects.get(c["component"]["m_PathID"])
            if co and co.type.name == "Animator":
                at = co.read_typetree()
                animator_checks[name] = {
                    "animator_pid": co.path_id,
                    "m_ApplyRootMotion": at.get("m_ApplyRootMotion"),
                    "m_LinearVelocityBlending": at.get("m_LinearVelocityBlending"),
                    "m_UpdateMode": at.get("m_UpdateMode"),
                    "m_HasTransformHierarchy": at.get("m_HasTransformHierarchy"),
                }
    print("=== ZOMBIE ANIMATOR ROOT MOTION FLAGS ===")
    for k, v in animator_checks.items():
        print(f"  {k}: {v}")

    results = []
    for label, pid, state_spd, root_scale in CLIPS:
        t = sf.objects[pid].read_typetree()
        mc = t["m_MuscleClip"]
        t_start = mc["m_StartTime"]
        t_stop = mc["m_StopTime"]
        dur = t_stop - t_start
        clip_data = mc["m_Clip"]["data"]
        streamed = clip_data["m_StreamedClip"]
        dense = clip_data["m_DenseClip"]
        const_data = clip_data["m_ConstantClip"]["data"]

        s_cnt = streamed["curveCount"]
        d_cnt = dense["m_CurveCount"]
        c_cnt = len(const_data)

        # Map genericBindings -> sequential curve indices!
        gbc = t["m_ClipBindingConstant"]["genericBindings"]
        cur_idx = 0
        root_pos_idx = None
        for b in gbc:
            ch = binding_channel_count(b["attribute"], b["typeID"])
            if b["path"] == 0 and b["attribute"] == 1 and b["typeID"] == 4:
                root_pos_idx = cur_idx
                break
            cur_idx += ch

        info = {
            "label": label,
            "clip_pid": pid,
            "clip_name": t["m_Name"],
            "raw_dur_sec": round(dur, 6),
            "state_speed": state_spd,
            "eff_loop_sec": round(dur / state_spd, 6),
            "prefab_root_scale": root_scale,
            "m_HasGenericRootTransform": t.get("m_HasGenericRootTransform"),
            "root_pos_curve_idx": root_pos_idx,
            "curve_counts": {"streamed": s_cnt, "dense": d_cnt, "const": c_cnt},
        }

        if root_pos_idx is not None:
            eval_ts = [t_start, t_start + dur * 0.25, t_start + dur * 0.5, t_start + dur * 0.75, t_stop]
            if root_pos_idx < s_cnt:
                frames = decode_streamed_frames(streamed["data"])
                res_x = eval_streamed_curve(frames, root_pos_idx, eval_ts)
                res_y = eval_streamed_curve(frames, root_pos_idx + 1, eval_ts)
                if res_x:
                    keys_x, samples_x = res_x
                    x0 = samples_x[0][1]
                    x1 = samples_x[-1][1]
                    dx = x1 - x0
                    # Check keyframes too (handle wraparound/last keyframe before end)
                    raw_keys_x = [(round(k[0], 5), round(k[4], 6)) for k in keys_x if k[0] >= -1e-4 and k[0] <= dur + 1e-4]
                    info["source_storage"] = "StreamedClip"
                    info["x_samples"] = samples_x
                    info["x_keys_c3"] = raw_keys_x[:12]
                    info["y_samples"] = res_y[1] if res_y else None
                    info["dx_per_loop_local"] = round(dx, 6)
                    # Unity Generic Root Motion (m_ApplyRootMotion=True) on a root GameObject:
                    # deltaPosition = (pos(t1)-pos(t0)) * parentLossyScale (which is 1.0 when zombie is spawned at scene root or board root with scale 1!)
                    # Wait: check whether animation animates localPosition directly! Yes, Unity root motion multiplies localPosition delta by parent's lossyScale (1.0), NOT own localScale!
                    # Let's compute BOTH unscaled (parent scale=1.0) and *root_scale so we can verify against classic PvZ speed!
                    raw_u_s = abs(dx) / dur if dur > 0 else 0
                    eff_u_s = raw_u_s * state_spd
                    info["speed_if_parent_scale_1_u_per_s"] = round(eff_u_s, 6)
                    info["speed_if_parent_scale_1_cells_per_s"] = round(eff_u_s / CONST_X, 6)
                    info["speed_if_scaled_by_root_u_per_s"] = round(eff_u_s * root_scale, 6)
                    info["speed_if_scaled_by_root_cells_per_s"] = round(eff_u_s * root_scale / CONST_X, 6)
            elif root_pos_idx < s_cnt + d_cnt:
                di = root_pos_idx - s_cnt
                fc = dense["m_FrameCount"]
                arr = dense["m_SampleArray"]
                x0 = arr[0 * d_cnt + di]
                x1 = arr[(fc - 1) * d_cnt + di]
                dx = x1 - x0
                raw_u_s = abs(dx) / dur if dur > 0 else 0
                eff_u_s = raw_u_s * state_spd
                info["source_storage"] = "DenseClip"
                info["x0"] = round(x0, 6)
                info["x1"] = round(x1, 6)
                info["dx_per_loop_local"] = round(dx, 6)
                info["speed_if_parent_scale_1_u_per_s"] = round(eff_u_s, 6)
                info["speed_if_parent_scale_1_cells_per_s"] = round(eff_u_s / CONST_X, 6)
                info["speed_if_scaled_by_root_u_per_s"] = round(eff_u_s * root_scale, 6)
                info["speed_if_scaled_by_root_cells_per_s"] = round(eff_u_s * root_scale / CONST_X, 6)
            else:
                ci = root_pos_idx - s_cnt - d_cnt
                info["source_storage"] = "ConstantClip"
                info["const_x"] = round(const_data[ci], 6)

        results.append(info)
        print(f"\n[{label}] pid={pid} ({info.get('source_storage')}) dur={dur:.4f}s spd={state_spd} (eff={dur/state_spd:.4f}s) root_scale={root_scale}")
        if "dx_per_loop_local" in info:
            print(f"  dx={info['dx_per_loop_local']:+.5f} | @parentScale=1: {info['speed_if_parent_scale_1_u_per_s']:.5f} u/s ({info['speed_if_parent_scale_1_cells_per_s']:.5f} cells/s) | @*rootScale: {info['speed_if_scaled_by_root_u_per_s']:.5f} u/s ({info['speed_if_scaled_by_root_cells_per_s']:.5f} cells/s)")
            if "x_samples" in info:
                print(f"  samples={info['x_samples']}")

    with open(os.path.join(RAW, "zombie_root_motion_speeds.json"), "w", encoding="utf-8") as fp:
        json.dump({"animator_root_motion_flags": animator_checks, "clips": results}, fp, indent=2, ensure_ascii=False)

if __name__ == "__main__":
    main()
