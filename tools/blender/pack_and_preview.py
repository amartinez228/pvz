"""Pack rendered Blender PNG frames into iPhone/Godot-ready trimmed, extruded
PNG sprite-sheet atlases, emit animations.json metadata (with AtlasTexture margin
and scaled socket anchors), validate alpha margins/non-blankness, optionally sync
directly into pvz_fusion_godot/ with VRAM-compressed .import sidecars + portrait
icons, and build visual review contact sheets + animated preview GIFs!

Run:
  python tools/blender/pack_and_preview.py --sync-godot
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import sys
from pathlib import Path
from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[2]
ASSETS_DIR = REPO_ROOT / "blender_assets"
MANIFESTS_DIR = ASSETS_DIR / "manifests"
CACHE_FRAMES_DIR = ASSETS_DIR / "cache" / "frames"
EXPORTS_DIR = ASSETS_DIR / "exports"
CONTACT_DIR = ASSETS_DIR / "previews" / "contact_sheets"
GIFS_DIR = ASSETS_DIR / "previews" / "gifs"
GODOT_ROOT = REPO_ROOT / "pvz_fusion_godot"
GODOT_SPRITESHEETS_DIR = GODOT_ROOT / "assets" / "spritesheets"
GODOT_ART_PLANTS_DIR = GODOT_ROOT / "assets" / "art" / "plants"
GODOT_ART_ZOMBIES_DIR = GODOT_ROOT / "assets" / "art" / "zombies"

EXTRUDE_PX = 2
MAX_ATLAS_DIM = 2048
ICON_SIZE = 256


def _paste_extruded(atlas: Image.Image, frame: Image.Image, x: int, y: int, extrude: int = EXTRUDE_PX) -> None:
    """Paste trimmed frame at (x, y) and extrude its 1px border outward by `extrude`
    pixels (including corners) to prevent texture bleeding under linear filtering/mipmaps."""
    fw, fh = frame.size
    atlas.paste(frame, (x, y))
    if extrude <= 0 or fw <= 0 or fh <= 0:
        return
    top_row = frame.crop((0, 0, fw, 1))
    bot_row = frame.crop((0, fh - 1, fw, fh))
    left_col = frame.crop((0, 0, 1, fh))
    right_col = frame.crop((fw - 1, 0, fw, fh))
    tl = frame.getpixel((0, 0))
    tr = frame.getpixel((fw - 1, 0))
    bl = frame.getpixel((0, fh - 1))
    br = frame.getpixel((fw - 1, fh - 1))
    for i in range(1, extrude + 1):
        atlas.paste(top_row, (x, y - i))
        atlas.paste(bot_row, (x, y + fh - 1 + i))
        atlas.paste(left_col, (x - i, y))
        atlas.paste(right_col, (x + fw - 1 + i, y))
    for dy in range(1, extrude + 1):
        for dx in range(1, extrude + 1):
            atlas.putpixel((x - dx, y - dy), tl)
            atlas.putpixel((x + fw - 1 + dx, y - dy), tr)
            atlas.putpixel((x - dx, y + fh - 1 + dy), bl)
            atlas.putpixel((x + fw - 1 + dx, y + fh - 1 + dy), br)


def _check_alpha_bounds(img: Image.Image, cid: str, action: str, idx: int) -> tuple[bool, str, tuple[int, int, int, int] | None]:
    bbox = img.getbbox()
    if bbox is None:
        return False, f"{cid}:{action}[{idx}] is completely blank!", None
    w, h = img.size
    x0, y0, x1, y1 = bbox
    margin = min(x0, y0, w - x1, h - y1)
    if margin < 2:
        return False, f"{cid}:{action}[{idx}] clips edge (bbox={bbox}, canvas={(w, h)})", bbox
    return True, "", bbox


def _next_mult4(v: int) -> int:
    """Round atlas dimensions up to multiples of 4px (optimal for ASTC/BPTC blocks)."""
    return max(4, ((v + 3) // 4) * 4)


def _shelf_pack_items(items: list[tuple[int, Image.Image]], max_dim: int = MAX_ATLAS_DIM, extrude: int = EXTRUDE_PX) -> tuple[list[Image.Image], dict[int, tuple[int, list[int]]]]:
    """Shelf-pack variable-sized trimmed frames sorted by descending height onto minimal
    multi-page atlases <= max_dim x max_dim with `extrude` px gutters around every frame."""
    ordered = sorted(items, key=lambda kv: (-kv[1].height, -kv[1].width, kv[0]))
    total_area = sum((im.width + extrude * 2) * (im.height + extrude * 2) for _, im in ordered)
    max_item_w = max((im.width + extrude * 2 for _, im in ordered), default=64)
    # Choose a compact target page width near sqrt(total_area * 1.15), clamped to [max_item_w, max_dim]
    est_w = _next_mult4(int(math.ceil(math.sqrt(max(1, total_area) * 1.12))))
    target_w = min(max_dim, max(_next_mult4(max_item_w), est_w))

    pages_specs: list[list[tuple[int, Image.Image, int, int]]] = []
    page_dims: list[tuple[int, int]] = []

    cur_placements: list[tuple[int, Image.Image, int, int]] = []
    cur_x = 0
    cur_y = 0
    shelf_h = 0
    used_w = 0

    for uid, im in ordered:
        cw = im.width + extrude * 2
        ch = im.height + extrude * 2
        if cw > max_dim or ch > max_dim:
            raise ValueError(f"Trimmed frame ({cw}x{ch}) exceeds MAX_ATLAS_DIM ({max_dim})")
        if cur_x > 0 and cur_x + cw > target_w:
            cur_y += shelf_h
            cur_x = 0
            shelf_h = 0
        if cur_y + ch > max_dim:
            # Flush page
            pages_specs.append(cur_placements)
            page_dims.append((_next_mult4(max(used_w, 4)), _next_mult4(max(cur_y + shelf_h, 4))))
            cur_placements = []
            cur_x = 0
            cur_y = 0
            shelf_h = 0
            used_w = 0
        px = cur_x + extrude
        py = cur_y + extrude
        cur_placements.append((uid, im, px, py))
        cur_x += cw
        shelf_h = max(shelf_h, ch)
        used_w = max(used_w, cur_x)

    if cur_placements:
        pages_specs.append(cur_placements)
        page_dims.append((_next_mult4(max(used_w, 4)), _next_mult4(max(cur_y + shelf_h, 4))))

    pages: list[Image.Image] = []
    uid_placement: dict[int, tuple[int, list[int]]] = {}
    for p_idx, (placements, (pw, ph)) in enumerate(zip(pages_specs, page_dims)):
        atlas = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        for uid, im, px, py in placements:
            _paste_extruded(atlas, im, px, py, extrude)
            uid_placement[uid] = (p_idx, [px, py, im.width, im.height])
        pages.append(atlas)
    return pages, uid_placement


def _write_vram_import_sidecar(png_path: Path, res_rel_path: str, force_vram: bool = True) -> None:
    """Create or update a Godot 4.3 .png.import sidecar with VRAM compression enabled
    for sprite-sheet atlases while preserving existing uid/remap entries when present."""
    imp_path = png_path.with_suffix(png_path.suffix + ".import")
    compress_mode = 2 if force_vram else 0
    high_quality = "true" if force_vram else "false"
    if imp_path.exists():
        lines = imp_path.read_text(encoding="utf-8").splitlines()
        out_lines: list[str] = []
        seen_mode = False
        seen_hq = False
        seen_mip = False
        for ln in lines:
            if ln.startswith("compress/mode="):
                out_lines.append(f"compress/mode={compress_mode}")
                seen_mode = True
            elif ln.startswith("compress/high_quality="):
                out_lines.append(f"compress/high_quality={high_quality}")
                seen_hq = True
            elif ln.startswith("mipmaps/generate="):
                out_lines.append("mipmaps/generate=true")
                seen_mip = True
            else:
                out_lines.append(ln)
        if not seen_mode:
            out_lines.append(f"compress/mode={compress_mode}")
        if not seen_hq:
            out_lines.append(f"compress/high_quality={high_quality}")
        if not seen_mip:
            out_lines.append("mipmaps/generate=true")
        imp_path.write_text("\n".join(out_lines) + "\n", encoding="utf-8")
        return

    content = (
        "[remap]\n\n"
        'importer="texture"\n'
        'type="CompressedTexture2D"\n'
        'metadata={\n'
        f'"vram_texture": {"true" if force_vram else "false"}\n'
        "}\n\n"
        "[deps]\n\n"
        f'source_file="{res_rel_path}"\n\n'
        "[params]\n\n"
        f"compress/mode={compress_mode}\n"
        f"compress/high_quality={high_quality}\n"
        "compress/lossy_quality=0.7\n"
        "compress/hdr_compression=1\n"
        "compress/normal_map=0\n"
        "compress/channel_pack=0\n"
        "mipmaps/generate=true\n"
        "mipmaps/limit=-1\n"
        "roughness/mode=0\n"
        'roughness/src_normal=""\n'
        "process/fix_alpha_border=true\n"
        "process/premult_alpha=false\n"
        "process/normal_map_invert_y=false\n"
        "process/hdr_as_srgb=false\n"
        "process/hdr_clamp_exposure=false\n"
        "process/size_limit=0\n"
        "detect_3d/compress_to=1\n"
    )
    imp_path.write_text(content, encoding="utf-8")


def _export_portrait_icon(frame_full: Image.Image, dest_png: Path) -> None:
    """Create a crisp 256x256 straight-alpha centered portrait icon from Frame 0."""
    bbox = frame_full.getbbox()
    if bbox is None:
        return
    cropped = frame_full.crop(bbox)
    cw, ch = cropped.size
    pad = 16
    avail = ICON_SIZE - pad * 2
    scale = min(avail / float(max(1, cw)), avail / float(max(1, ch)))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (ICON_SIZE, ICON_SIZE), (0, 0, 0, 0))
    ox = (ICON_SIZE - nw) // 2
    oy = ICON_SIZE - pad - nh
    out.paste(resized, (ox, oy))
    dest_png.parent.mkdir(parents=True, exist_ok=True)
    out.save(dest_png, optimize=True)


def pack_character(
    raw_json_path: Path,
    runtime_scale: float = 0.75,
    sync_godot: bool = False,
    sync_icons: bool = False,
    skip_previews: bool = False,
) -> dict:
    raw = json.loads(raw_json_path.read_text(encoding="utf-8"))
    cid: str = raw["character_id"]
    src_w, src_h = int(raw["canvas"][0]), int(raw["canvas"][1])
    src_pivot = [int(raw["pivot"][0]), int(raw["pivot"][1])]
    fw = max(16, int(round(src_w * runtime_scale)))
    fh = max(16, int(round(src_h * runtime_scale)))
    scale_x = fw / float(src_w)
    scale_y = fh / float(src_h)
    scaled_pivot = [int(round(src_pivot[0] * scale_x)), int(round(src_pivot[1] * scale_y))]
    char_cache = raw_json_path.parent

    # 1. Load, validate full-res alpha bounds, scale to runtime canvas, trim tight bbox & deduplicate
    unique_items: list[tuple[int, Image.Image]] = []
    uid_trim_meta: dict[int, tuple[list[int], list[int]]] = {}  # uid -> (trim_origin, trimmed_size)
    digest_to_uid: dict[str, int] = {}
    frame_uids: dict[tuple[str, int], int] = {}
    warnings: list[str] = []
    total_frames = 0
    portrait_source: Image.Image | None = None
    default_action: str = raw.get("default_action", "Idle")

    for aname, adata in raw["actions"].items():
        for pos_i, finfo in enumerate(adata["frames"]):
            total_frames += 1
            fimg_full = Image.open(char_cache / finfo["file"]).convert("RGBA")
            ok, msg, _full_bbox = _check_alpha_bounds(fimg_full, cid, aname, finfo["index"])
            if not ok:
                warnings.append(msg)
            if portrait_source is None and aname == default_action and pos_i == 0:
                portrait_source = fimg_full

            if abs(runtime_scale - 1.0) > 1e-4:
                fimg = fimg_full.resize((fw, fh), Image.Resampling.LANCZOS)
            else:
                fimg = fimg_full

            tbbox = fimg.getbbox()
            if tbbox is None:
                tbbox = (0, 0, min(4, fw), min(4, fh))
            tx0, ty0, tx1, ty1 = tbbox
            trimmed = fimg.crop((tx0, ty0, tx1, ty1))
            # Include trim_origin in dedup digest so identical pixels at different offsets keep exact margin!
            h = hashlib.sha1()
            h.update(f"{tx0},{ty0},{trimmed.width},{trimmed.height}:".encode("ascii"))
            h.update(trimmed.tobytes())
            digest = h.hexdigest()

            uid = digest_to_uid.get(digest)
            if uid is None:
                uid = len(unique_items)
                digest_to_uid[digest] = uid
                unique_items.append((uid, trimmed))
                uid_trim_meta[uid] = ([tx0, ty0], [trimmed.width, trimmed.height])
            frame_uids[(aname, pos_i)] = uid

    # Never overwrite valid exports or Godot assets if any frame failed alpha/bounds validation!
    if warnings:
        return {
            "id": cid,
            "actions": len(raw["actions"]),
            "total_frames": total_frames,
            "unique_frames": len(unique_items),
            "atlas_dims": [],
            "vram_mib": 0.0,
            "astc_mib": 0.0,
            "warnings": warnings,
        }

    # 2. Shelf-pack variable-sized trimmed frames onto minimal ASTC-friendly (mult-4) pages <= 2048x2048
    pages, uid_placement = _shelf_pack_items(unique_items, MAX_ATLAS_DIM, EXTRUDE_PX)

    out_dir = EXPORTS_DIR / cid
    if out_dir.exists():
        for stale in out_dir.glob("atlas_*.png"):
            stale.unlink()
    out_dir.mkdir(parents=True, exist_ok=True)
    atlas_files: list[str] = []
    total_vram_bytes = 0
    for i, atlas in enumerate(pages):
        fname = f"atlas_{i:02d}.png"
        atlas.save(out_dir / fname, optimize=True)
        atlas_files.append(fname)
        total_vram_bytes += atlas.width * atlas.height * 4

    # Estimate ASTC 4x4 (1 byte/pixel) VRAM including mipmaps (~1.33x)
    astc_vram_mib = round((total_vram_bytes / 4.0) * 1.333 / (1024.0 * 1024.0), 3)
    rgba8_vram_mib = round(total_vram_bytes / (1024.0 * 1024.0), 3)

    # 3. Emit Godot 4.3 AtlasTexture-compatible animations.json (schema_version=2 with trim_origin + margin support)
    export_actions: dict[str, dict] = {}
    for aname, adata in raw["actions"].items():
        eframes = []
        for pos_i, finfo in enumerate(adata["frames"]):
            uid = frame_uids[(aname, pos_i)]
            page_num, rect = uid_placement[uid]
            trim_origin, trimmed_size = uid_trim_meta[uid]
            scaled_anchors: dict[str, list[int]] = {}
            for ak, aval in finfo.get("anchors", {}).items():
                scaled_anchors[ak] = [
                    int(round(aval[0] * scale_x)),
                    int(round(aval[1] * scale_y)),
                ]
            eframes.append({
                "page": page_num,
                "rect": rect,
                "trim_origin": trim_origin,
                "trimmed_size": trimmed_size,
                "duration": finfo.get("duration", 1),
                "anchors": scaled_anchors,
            })
        export_actions[aname] = {
            "fps": adata["fps"],
            "loop": adata["loop"],
            "source_range": adata["source_range"],
            "events": adata.get("events", []),
            "frames": eframes,
        }

    meta = {
        "schema_version": 2,
        "character_id": cid,
        "display_name": raw["display_name"],
        "category": raw["category"],
        "source_canvas": [src_w, src_h],
        "runtime_scale": round(runtime_scale, 4),
        "canvas": [fw, fh],
        "pivot": scaled_pivot,
        "ground_offset": raw["ground_offset"],
        "pixels_per_unit": round(float(raw["pixels_per_unit"]) * runtime_scale, 2),
        "default_action": default_action,
        "atlases": atlas_files,
        "stats": {
            "total_frames": total_frames,
            "unique_frames": len(unique_items),
            "uncompressed_rgba8_mib": rgba8_vram_mib,
            "estimated_astc_mip_mib": astc_vram_mib,
        },
        "actions": export_actions,
    }
    (out_dir / "animations.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")

    # 4. Optional Sync directly into pvz_fusion_godot/assets/spritesheets/<cid>/ + .png.import + icons
    if sync_godot:
        g_dir = GODOT_SPRITESHEETS_DIR / cid
        g_dir.mkdir(parents=True, exist_ok=True)
        # Clean stale extra pages if sheet count shrank
        expected_set = set(atlas_files)
        for stale in g_dir.glob("atlas_*.png"):
            if stale.name not in expected_set:
                stale.unlink()
                stale_imp = stale.with_suffix(".png.import")
                if stale_imp.exists():
                    stale_imp.unlink()
        for fname in atlas_files:
            dst_png = g_dir / fname
            shutil.copy2(out_dir / fname, dst_png)
            _write_vram_import_sidecar(dst_png, f"res://assets/spritesheets/{cid}/{fname}", force_vram=True)
        shutil.copy2(out_dir / "animations.json", g_dir / "animations.json")

        if sync_icons and portrait_source is not None:
            icon_dir = GODOT_ART_ZOMBIES_DIR if raw["category"] == "zombie" else GODOT_ART_PLANTS_DIR
            icon_path = icon_dir / f"{cid}.png"
            _export_portrait_icon(portrait_source, icon_path)

    # 5. Build visual review contact sheet & animated GIF (unless skipped)
    if not skip_previews:
        CONTACT_DIR.mkdir(parents=True, exist_ok=True)
        max_cols = 8
        thumb_w, thumb_h = 148, int(round(148 * (src_h / float(src_w))))
        header_h = 34
        row_h = thumb_h + 28
        actions_order = list(raw["actions"].keys())
        sheet_w = max_cols * thumb_w + 24
        sheet_h = header_h + len(actions_order) * row_h + 16
        sheet = Image.new("RGBA", (sheet_w, sheet_h), (28, 46, 26, 255))
        draw = ImageDraw.Draw(sheet)
        draw.text(
            (12, 10),
            f"{raw['display_name']} ({cid}) | {len(actions_order)} actions | {len(unique_items)}/{total_frames} unique | {rgba8_vram_mib:.2f} MiB raw / {astc_vram_mib:.2f} MiB ASTC",
            fill=(255, 240, 170, 255),
        )

        gif_frames: list[Image.Image] = []
        gif_durations: list[int] = []
        for r_idx, aname in enumerate(actions_order):
            y0 = header_h + r_idx * row_h
            adata = raw["actions"][aname]
            flist = adata["frames"]
            draw.text((12, y0 + 4), f"{aname} ({len(flist)}f @ {adata['fps']}fps, loop={adata['loop']})", fill=(215, 245, 200, 255))
            if len(flist) <= max_cols:
                picks = flist
            else:
                picks = [flist[int(round(i * (len(flist) - 1) / float(max_cols - 1)))] for i in range(max_cols)]
            for c_idx, finfo in enumerate(picks):
                x0 = 12 + c_idx * thumb_w
                tile_bg = (96, 152, 68, 255) if ((c_idx + r_idx) % 2 == 0) else (84, 138, 58, 255)
                draw.rectangle((x0 + 2, y0 + 22, x0 + thumb_w - 2, y0 + 22 + thumb_h), fill=tile_bg, outline=(48, 80, 36, 255))
                fimg = Image.open(char_cache / finfo["file"]).convert("RGBA")
                thumb = fimg.resize((thumb_w - 4, thumb_h), Image.Resampling.LANCZOS)
                sheet.alpha_composite(thumb, (x0 + 2, y0 + 22))
                draw.text((x0 + 6, y0 + 24), f"#{finfo['index']}", fill=(255, 255, 255, 220))

            if aname in (default_action, "Shoot", "BurstShoot", "ProduceSun", "SolarPulse", "PopUp", "FuseSwell", "DeathBlast", "BlastPulse", "Explode", "Eat", "Bite", "Chew"):
                afps = max(1.0, float(adata.get("fps", 12)))
                for finfo in flist:
                    fimg = Image.open(char_cache / finfo["file"]).convert("RGBA")
                    bg = Image.new("RGBA", (src_w, src_h), (94, 152, 66, 255))
                    bg.alpha_composite(fimg)
                    gdraw = ImageDraw.Draw(bg)
                    gdraw.text((8, 6), f"{raw['display_name']}: {aname}", fill=(255, 248, 195, 255))
                    gif_frames.append(bg.convert("P", palette=Image.Palette.ADAPTIVE))
                    gif_durations.append(max(20, int(round(1000.0 * float(finfo.get("duration", 1)) / afps))))

        sheet.save(CONTACT_DIR / f"{cid}_sheet.png")

        if gif_frames:
            GIFS_DIR.mkdir(parents=True, exist_ok=True)
            gif_frames[0].save(
                GIFS_DIR / f"{cid}_preview.gif",
                save_all=True,
                append_images=gif_frames[1:],
                duration=gif_durations,
                loop=0,
                optimize=True,
            )

    return {
        "id": cid,
        "actions": len(raw["actions"]),
        "total_frames": total_frames,
        "unique_frames": len(unique_items),
        "atlas_dims": [(p.width, p.height) for p in pages],
        "vram_mib": rgba8_vram_mib,
        "astc_mib": astc_vram_mib,
        "warnings": warnings,
    }


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Trimmed shelf-packer & Godot sync for Blender cutout spritesheets")
    p.add_argument("--runtime-scale", type=float, default=0.75, help="Export scale vs source canvas (default 0.75 = 168px plants / 192px zombies)")
    p.add_argument("--sync-godot", action="store_true", help="Copy atlases + animations.json + VRAM .import sidecars into pvz_fusion_godot/assets/spritesheets/")
    p.add_argument("--sync-icons", action="store_true", help="Also generate crisp 256x256 Frame-0 portraits into pvz_fusion_godot/assets/art/{plants,zombies}/")
    p.add_argument("--skip-previews", action="store_true", help="Skip contact sheet & GIF generation for faster packing")
    p.add_argument("--only", type=str, default="", help="Comma-separated character IDs to pack")
    return p.parse_args()


def main() -> None:
    args = parse_args()
    only = {s.strip() for s in args.only.split(",") if s.strip()}
    manifests = sorted(MANIFESTS_DIR.glob("*.json"))
    if only:
        manifests = [m for m in manifests if m.stem in only]
    if not manifests:
        raise RuntimeError(f"No matching rig manifests found in {MANIFESTS_DIR}")

    summaries: list[dict] = []
    all_warnings: list[str] = []
    for mpath in manifests:
        cid = mpath.stem
        raw_json = CACHE_FRAMES_DIR / cid / "raw_export.json"
        if not raw_json.exists():
            raise FileNotFoundError(f"Missing rendered export for manifest '{cid}': {raw_json}")
        info = pack_character(
            raw_json,
            runtime_scale=args.runtime_scale,
            sync_godot=args.sync_godot,
            sync_icons=args.sync_icons,
            skip_previews=args.skip_previews,
        )
        summaries.append(info)
        all_warnings.extend(info["warnings"])
        print(
            f"[PACKED] {info['id']:24s} | {info['actions']} act | "
            f"{info['unique_frames']:3d}/{info['total_frames']:3d} uniq | "
            f"atlas={info['atlas_dims']} | {info['vram_mib']:.2f} MiB raw / {info['astc_mib']:.2f} MiB ASTC"
        )

    total_vram = sum(s["vram_mib"] for s in summaries)
    total_astc = sum(s["astc_mib"] for s in summaries)
    print(
        f"\nTotal roster: {len(summaries)} characters | "
        f"Trimmed RGBA8: {total_vram:.2f} MiB | Estimated ASTC+mips VRAM: {total_astc:.2f} MiB"
    )
    if args.sync_godot:
        print(f"Synced Godot spritesheets into: {GODOT_SPRITESHEETS_DIR}")
    if all_warnings:
        print(f"VALIDATION WARNINGS ({len(all_warnings)}):")
        for w in all_warnings[:25]:
            print("  -", w)
        sys.exit(1)
    print("VALIDATION: 0 clipping / 0 blank frame issues across every exported frame!")


if __name__ == "__main__":
    main()
